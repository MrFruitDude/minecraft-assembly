; Renderer: Metal through objc_msgSend. One render pass per frame, shaders in shaders/world.metal.
;
; Units the vertex structs need (contract.inc gives only offsets):
;   *_COLOR        4 bytes R,G,B,A in memory, straight alpha
;   MV_SKY, MV_BLK 0..255, light level * 17
;   MV_AO          0 darkest .. 4 brightest
;   EV_LIGHT       u32, light byte as _world_get_light returns it (sky<<4|block)
;   MV, EV, HV u,v texels: 0..16 on tiles, font pixels with HL_FONT
;   FP_NLINES      LV vertices, two per line
; Main thread except Lacquire_next, which only obtains the next drawable.
;
; Lifetime: every frame retains its command buffer in one of three slots, and the command buffer
; retains whatever it uses. Reusing a slot waits for its old frame first, so at most 3 are in
; flight and the slot's dynamic buffer is free to overwrite. Meshes can be released at any time.
.include "macros.inc"
.include "contract.inc"
.include "sky.inc"
.include "ui.inc"
.include "beams.inc"

.set PF_RGBA8, 70
.set PF_BGRA8, 80
.set PF_R8, 10
.set PF_DEPTH, 252
.set USAGE_READ, 1
.set USAGE_TARGET, 4
.set STORE_SHARED, 0
.set STORE_PRIVATE, 2
.set STORE_MEMORYLESS, 3

.set UNIFORM_BYTES, 2048
.set U_SKY, 240                     ; SK_GPU bytes of FP_SKY
.if U_SKY+SK_GPU > UNIFORM_BYTES
    .error "UNIFORM_BYTES is too small"
.endif
.set IB_QUADS, 16383                 ; 4 vertices each. Keep 0xffff out of the u16 indices.

; Pipelines and depth states, in table order below
.set P_SKY, 0
.set P_TERRAIN, 1
.set P_ENTITY, 2
.set P_LINE, 3
.set P_CLOUD, 4
.set P_TRANS, 5
.set P_HUD, 6
.set P_PART, 7
.set P_FAN, 8
.set P_BODY, 9
.set P_STAR, 10
.set P_ENDSKY, 11
.set P_GLOW, 12                      ; the outline of what glows: silhouettes, edge, blurs, onto the frame
.set P_SOBEL, 13
.set P_BLURX, 14
.set P_BLURY, 15
.set P_BLIT, 16
.set P_MASK, 17                      ; the hulls of boats, before the water
.set P_VEIL, 18                      ; translucent terrain, depth alone
.set P_BOLT, 19
.set P_BEAM, 20
.set P_PORTAL, 21
.set P_SWIRL, 22                     ; the shells of charged creepers and weak withers
.set P_WEATHER, 23
.set P_PANO, 24
.set P_BLUR, 25
.set P_RAYS, 26                      ; the rays of a dying dragon
.set P_BORDER, 27                    ; the wall of the world border
.set NUM_PIPES, 28
.set D_OFF, 0
.set D_WRITE, 1
.set D_TEST, 2
.set NUM_DEPTHS, 3

; One frame in flight
.set SL_CMD, 0                      ; retained command buffer or NULL
.set SL_BUF, 8                      ; dynamic data
.set SL_PTR, 16                     ; its contents
.set SL_CAP, 24
.set SL_SIZE, 32
.set NUM_SLOTS, 3

; Module state
.set G_DEV, 0
.set G_QUEUE, 8
.set G_LAYER, 16                    ; NULL when offscreen
.set G_COLOR, 24                    ; offscreen target
.set G_DEPTH, 32
.set G_ATLAS, 40
.set G_FONT, 48
.set G_IB, 56                       ; fixed u16 quad indices 0,1,2,0,2,3
.set G_PASS, 72                     ; render pass descriptor, reused
.set G_CATT, 80                     ; its color attachment
.set G_DATT, 88                     ; its depth attachment
.set G_DEPTHS, 96
.set G_W, G_DEPTHS + NUM_DEPTHS*8   ; size given by the caller, the HUD's pixel space
.set G_H, G_W + 4
.set G_DW, G_W + 8                  ; size of the depth texture
.set G_DH, G_W + 12
.set G_FONTW, G_W + 16              ; f32
.set G_FONTH, G_W + 20
.set G_SLOT, G_W + 24               ; slot the next frame uses
.set G_LAST, G_W + 32               ; slot of the last frame, for capture
.set G_HAVE, G_W + 40               ; 1 once the offscreen target holds a frame
.set G_GW, G_W + 48                 ; i32 size of the pictures of the outline
.set G_GH, G_W + 52
.set G_SLOTS, G_W + 56
.set G_GUI, G_SLOTS + NUM_SLOTS*SL_SIZE ; GUI atlas
.set G_PARTS, G_GUI + 8             ; particle atlas
.set G_PICS, G_PARTS + 8              ; sky pictures: _gfx_set_sky
.set G_STARS, G_PICS + 8            ; f32[4][3] a star
.set G_NSTARS, G_PICS + 16
.set G_GPASS, G_PICS + 24           ; pass descriptor of the outline, made when something glows
.set G_GA, G_PICS + 32              ; its two pictures, as large as the frame; NULL while nothing glows
.set G_GB, G_PICS + 40
.set G_CLOUDS, G_PICS + 48          ; the clouds' faces, u32 each
.set G_CLOUDGEN, G_PICS + 56        ; CD_GEN they are from
.set G_WEATHER, G_PICS + 64         ; pictures of rain and snow
.set G_PIPES, G_PICS + 80           ; the last, for ldp reaches no further than 252
.set G_CUBE, G_PIPES + NUM_PIPES*8  ; the title's panorama or NULL
.set G_BLUR, G_CUBE + 8             ; two targets of the blur, or NULL
.set G_SIZE, G_CUBE + 32
.comm _gfx_back, GB_SIZE, 3        ; what the menus want behind them (ui.inc), written by screens.s
.comm _gfx_far_fn, 8, 3             ; fn(encoder, const FP*) draws distant terrain, 0 while there is none (lod.s)
.zerofill __DATA,__bss,gfx,G_SIZE,4
.zerofill __DATA,__bss,blank_tile,1024,4

; Milliseconds the GPU spent on the newest finished frame (f64). For statistics only.
.globl _gfx_gpu_ms
.zerofill __DATA,__bss,_gfx_gpu_ms,8,3

.section __TEXT,__const
shader_source:
    .incbin "src/shaders/world.metal"
    .byte 0

.section __TEXT,__cstring,cstring_literals
n_beam_vs:    .asciz "beam_vs"
n_beam_fs:    .asciz "beam_fs"
n_portal_vs:  .asciz "portal_vs"
n_portal_fs:  .asciz "portal_fs"
n_disc_vs:    .asciz "disc_vs"
n_disc_fs:    .asciz "disc_fs"
n_fan_vs:     .asciz "fan_vs"
n_glow_fs:    .asciz "glow_fs"
n_star_vs:    .asciz "star_vs"
n_body_vs:    .asciz "body_vs"
n_body_fs:    .asciz "body_fs"
n_endsky_vs:  .asciz "endsky_vs"
n_terrain_vs: .asciz "terrain_vs"
n_terrain_fs: .asciz "terrain_fs"
n_trans_fs:   .asciz "translucent_fs"
n_veil_fs:    .asciz "veil_fs"
n_bolt_vs:    .asciz "bolt_vs"
n_bolt_fs:    .asciz "bolt_fs"
n_entity_vs:  .asciz "entity_vs"
n_entity_fs:  .asciz "entity_fs"
n_line_vs:    .asciz "line_vs"
n_line_fs:    .asciz "line_fs"
n_cloud_vs:   .asciz "cloud_vs"
n_cloud_fs:   .asciz "cloud_fs"
n_hud_vs:     .asciz "hud_vs"
n_hud_fs:     .asciz "hud_fs"
n_part_vs:    .asciz "particle_vs"
n_part_fs:    .asciz "particle_fs"
n_pano_vs:    .asciz "pano_vs"
n_pano_fs:    .asciz "pano_fs"
n_blur_vs:    .asciz "blur_vs"
n_blur_fs:    .asciz "blur_fs"
n_wx_vs:      .asciz "weather_vs"
n_wx_fs:      .asciz "weather_fs"
n_outline_fs: .asciz "outline_fs"
n_post_vs:    .asciz "post_vs"
n_sobel_fs:   .asciz "sobel_fs"
n_blurx_fs:   .asciz "blurx_fs"
n_blury_fs:   .asciz "blury_fs"
n_blit_fs:    .asciz "blit_fs"
n_mask_fs:    .asciz "mask_fs"
n_swirl_fs:   .asciz "swirl_fs"
n_rays_fs:    .asciz "rays_fs"
n_border_vs:  .asciz "border_vs"
n_border_fs:  .asciz "border_fs"

.section __DATA,__const
.p2align 3
; vertex function, fragment function, 1 blended, 2 added times its alpha, 3 into a picture of the outline, 4 depth alone
pipe_table:
    .quad n_disc_vs, n_disc_fs, 0
    .quad n_terrain_vs, n_terrain_fs, 0
    .quad n_entity_vs, n_entity_fs, 1
    .quad n_line_vs, n_line_fs, 1
    .quad n_cloud_vs, n_cloud_fs, 1
    .quad n_terrain_vs, n_trans_fs, 1
    .quad n_hud_vs, n_hud_fs, 1
    .quad n_part_vs, n_part_fs, 1
    .quad n_fan_vs, n_glow_fs, 1
    .quad n_body_vs, n_body_fs, 2
    .quad n_star_vs, n_glow_fs, 2
    .quad n_endsky_vs, n_body_fs, 2
    .quad n_entity_vs, n_outline_fs, 3
    .quad n_post_vs, n_sobel_fs, 3
    .quad n_post_vs, n_blurx_fs, 3
    .quad n_post_vs, n_blury_fs, 3
    .quad n_post_vs, n_blit_fs, 1
    .quad n_entity_vs, n_mask_fs, 4
    .quad n_terrain_vs, n_veil_fs, 4
    .quad n_bolt_vs, n_bolt_fs, 2
    .quad n_beam_vs, n_beam_fs, 1
    .quad n_portal_vs, n_portal_fs, 1
    .quad n_entity_vs, n_swirl_fs, 2
    .quad n_wx_vs, n_wx_fs, 1
    .quad n_pano_vs, n_pano_fs, 0
    .quad n_blur_vs, n_blur_fs, 0
    .quad n_entity_vs, n_rays_fs, 2
    .quad n_border_vs, n_border_fs, 2
; compare function (7 always, 6 greater or equal), depth write
depth_table:
    .quad 7, 0
    .quad 6, 1
    .quad 6, 0
.text

; ---- helpers ----

; Lerror(cstr what, NSError* or NULL): prints "gfx: what: description"
Lerror:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    CSTR x0, "gfx: "
    bl _rt_log
    mov x0, x19
    bl _rt_log
    cbz x20, 1f
    CSTR x0, ": "
    bl _rt_log
    mov x0, x20
    MSG "localizedDescription"
    cbz x0, 1f
    MSG "UTF8String"
    cbz x0, 1f
    bl _rt_log
1:  CSTR x0, "\n"
    bl _rt_log
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfunction(library, cstr name) -> MTLFunction (+1) or NULL
Lfunction:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    mov x2, x1
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    mov x2, x0
    mov x0, x19
    MSG "newFunctionWithName:"
    cbnz x0, 1f
    mov x0, x20
    mov x1, #0
    bl Lerror
    mov x0, #0
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Ltexture(w0 format, w1 width, w2 height, w3 layers, 0 for a plain 2D texture or -1 for a cube, w4 mip levels,
; w5 usage, w6 storage mode) -> MTLTexture (+1). Needs a pool.
Ltexture:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
    CLS x0, MTLTextureDescriptor
    MSG "new"
    mov x26, x0
    mov w2, w19
    MSG "setPixelFormat:"
    mov x0, x26
    mov w2, w20
    MSG "setWidth:"
    mov x0, x26
    mov w2, w21
    MSG "setHeight:"
    cbz w22, 1f
    mov x0, x26
    cmp w22, #0
    mov x2, #3                      ; 2D array
    mov x9, #5                      ; cube
    csel x2, x9, x2, lt
    csinc w22, w22, wzr, ge
    MSG "setTextureType:"
    mov x0, x26
    mov w2, w22
    MSG "setArrayLength:"
1:  mov x0, x26
    mov w2, w23
    MSG "setMipmapLevelCount:"
    mov x0, x26
    mov w2, w24
    MSG "setUsage:"
    mov x0, x26
    mov w2, w25
    MSG "setStorageMode:"
    adrp x9, gfx@PAGE
    ldr x0, [x9, gfx@PAGEOFF + G_DEV]
    mov x2, x26
    MSG "newTextureWithDescriptor:"
    mov x19, x0
    cbnz x0, 2f
    CSTR x0, "cannot create a texture"
    mov x1, #0
    bl Lerror
2:  mov x0, x26
    bl _objc_release
    mov x0, x19
    LEAVE

; Ldepth(w0 width, w1 height): replaces the depth texture. It lives in tile memory only.
Ldepth:
    ENTER
    ADR x28, gfx
    stp w0, w1, [x28, #G_DW]
    mov w2, w1
    mov w1, w0
    mov w0, #PF_DEPTH
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_TARGET
    mov w6, #STORE_MEMORYLESS
    bl Ltexture
    ldr x19, [x28, #G_DEPTH]
    str x0, [x28, #G_DEPTH]
    mov x2, x0
    ldr x0, [x28, #G_DATT]
    MSG "setTexture:"
    mov x0, x19
    bl _objc_release
    LEAVE

; Lindices(): a single table for every list, even if the list takes more than one draw.
Lindices:
    ldr x9, [x28, #G_IB]
    cbnz x9, 9f
    ENTER
    MOV32 w2, IB_QUADS*12
    mov x3, #0
    ldr x0, [x28, #G_DEV]
    MSG "newBufferWithLength:options:"
    cbz x0, 8f
    str x0, [x28, #G_IB]
    MSG "contents"
    mov w9, #0
    mov w10, #IB_QUADS
1:  add w11, w9, #1
    add w12, w9, #2
    add w13, w9, #3
    strh w9, [x0], #2
    strh w11, [x0], #2
    strh w12, [x0], #2
    strh w9, [x0], #2
    strh w12, [x0], #2
    strh w13, [x0], #2
    add w9, w9, #4
    subs w10, w10, #1
    b.ne 1b
    LEAVE
8:  CSTR x0, "gfx: no memory for indices"
    bl _rt_panic
9:  ret

; ---- setup ----

; _gfx_init(CAMetalLayer* or NULL, w1 width, w2 height) -> 0, or 1 after printing why
FN _gfx_init
    ENTER 16
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    stp x0, xzr, [sp]               ; pool, NSError
    bl _MTLCreateSystemDefaultDevice
    str x0, [x28, #G_DEV]
    CSTR x9, "no Metal device"
    cbz x0, Linit_fail
    MSG "newCommandQueue"
    str x0, [x28, #G_QUEUE]
    CSTR x9, "no command queue"
    cbz x0, Linit_fail
    ldp x0, x1, [x28, #G_DEV]       ; and the queue
    GOT x16, _hr_init                     ; before the pipelines: the world's format
    blr x16

    cbz x19, 1f
    mov x0, x19
    bl _objc_retain
    str x19, [x28, #G_LAYER]
    ldr x2, [x28, #G_DEV]
    MSG "setDevice:"
    mov x0, x19
    mov x2, #PF_BGRA8
    MSG "setPixelFormat:"
    mov x0, x19
    mov w2, #1
    MSG "setFramebufferOnly:"
1:
    ; Compile the shaders
    CLS x0, NSString
    ADR x2, shader_source
    MSG "stringWithUTF8String:"
    mov x2, x0
    ldr x0, [x28, #G_DEV]
    mov x3, #0
    str xzr, [sp, #8]
    add x4, sp, #8
    MSG "newLibraryWithSource:options:error:"
    CSTR x9, "shader compilation failed"
    cbz x0, Linit_fail
    mov x22, x0

    ; Pipelines
    ADR x23, pipe_table
    mov x24, #0
2:  ldr x1, [x23]
    mov x0, x22
    bl Lfunction
    CSTR x9, "missing shader function"
    cbz x0, Linit_fail
    mov x25, x0
    ldr x1, [x23, #8]
    mov x0, x22
    bl Lfunction
    CSTR x9, "missing shader function"
    cbz x0, Linit_fail
    mov x26, x0
    CLS x0, MTLRenderPipelineDescriptor
    MSG "new"
    mov x27, x0
    mov x2, x25
    MSG "setVertexFunction:"
    mov x0, x27
    mov x2, x26
    MSG "setFragmentFunction:"
    mov x0, x27
    ldr x9, [x23, #16]
    mov x2, #PF_DEPTH
    cmp x9, #3
    csel x2, x2, xzr, ne
    MSG "setDepthAttachmentPixelFormat:"
    mov x0, x25
    bl _objc_release
    mov x0, x26
    bl _objc_release
    mov x0, x27
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x25, x0
    ldr x9, [x23, #16]
    mov x2, #PF_BGRA8
    ADR x10, _gfx_world_format      ; the world's may be another (rthw.s)
    ldr w10, [x10]
    cmp w10, #0
    ccmp x24, #P_HUD, #4, ne
    ccmp x24, #P_PANO, #4, ne
    ccmp x24, #P_BLUR, #4, ne
    csel x2, x10, x2, ne
    mov x10, #PF_RGBA8
    cmp x9, #3
    csel x2, x10, x2, eq
    MSG "setPixelFormat:"
    ldr x9, [x23, #16]
    cmp x9, #3
    ccmp x9, #0, #4, ne
    b.eq 3f
    cmp x9, #4
    b.ne 31f
    mov x0, x25
    mov x2, #0
    MSG "setWriteMask:"
    b 3f
31: ; color = src*a + dst*(1-a); the target's own alpha stays 1
    mov x0, x25
    mov w2, #1
    MSG "setBlendingEnabled:"
    mov x0, x25
    mov x2, #4                      ; source alpha
    MSG "setSourceRGBBlendFactor:"
    ldr x9, [x23, #16]
    cmp x9, #2
    mov x0, x25
    mov x2, #5                      ; one minus source alpha
    csinc x2, x2, xzr, ne           ; or one
    MSG "setDestinationRGBBlendFactor:"
    mov x0, x25
    mov x2, #14                     ; red, green, blue
    MSG "setWriteMask:"
3:  ldr x0, [x28, #G_DEV]
    mov x2, x27
    str xzr, [sp, #8]
    add x3, sp, #8
    MSG "newRenderPipelineStateWithDescriptor:error:"
    CSTR x9, "pipeline failed"
    cbz x0, Linit_fail
    add x9, x28, #G_PIPES
    str x0, [x9, x24, lsl #3]
    mov x0, x27
    bl _objc_release
    add x23, x23, #24
    add x24, x24, #1
    cmp x24, #NUM_PIPES
    b.lo 2b
    mov x0, x22
    bl _objc_release

    ; Depth states
    ADR x23, depth_table
    mov x24, #0
4:  CLS x0, MTLDepthStencilDescriptor
    MSG "new"
    mov x27, x0
    ldr x2, [x23]
    MSG "setDepthCompareFunction:"
    mov x0, x27
    ldr x2, [x23, #8]
    MSG "setDepthWriteEnabled:"
    ldr x0, [x28, #G_DEV]
    mov x2, x27
    MSG "newDepthStencilStateWithDescriptor:"
    add x9, x28, #G_DEPTHS
    str x0, [x9, x24, lsl #3]
    mov x0, x27
    bl _objc_release
    add x23, x23, #16
    add x24, x24, #1
    cmp x24, #NUM_DEPTHS
    b.lo 4b

    ; The pass. Color clears to the fog, which is all of the sky where nothing else is. Depth clears to 0 = far.
    CLS x0, MTLRenderPassDescriptor
    MSG "new"
    str x0, [x28, #G_PASS]
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    str x0, [x28, #G_CATT]
    mov x2, #2                      ; clear
    MSG "setLoadAction:"
    ldr x0, [x28, #G_CATT]
    mov x2, #1                      ; store
    MSG "setStoreAction:"
    ldr x0, [x28, #G_PASS]
    MSG "depthAttachment"
    str x0, [x28, #G_DATT]
    mov x2, #2                      ; clear
    MSG "setLoadAction:"
    ldr x0, [x28, #G_DATT]
    mov x2, #0                      ; don't care
    MSG "setStoreAction:"
    ldr x0, [x28, #G_DATT]
    fmov d0, xzr
    MSG "setClearDepth:"

    ; Blank textures until the caller sets real ones
    ADR x0, blank_tile
    mov w1, #1
    bl _gfx_set_atlas
    ADR x0, blank_tile
    mov w1, #1
    mov w2, #1
    bl _gfx_set_font
    ADR x0, blank_tile
    mov w1, #1
    mov w2, #1
    bl _gfx_set_gui
    bl Lindices
    mov w0, w20
    mov w1, w21
    bl _gfx_resize
    mov w19, #0
    b 9f
Linit_fail:
    mov x0, x9
    ldr x1, [sp, #8]
    bl Lerror
    mov w19, #1
9:  ldr x0, [sp]
    bl _objc_autoreleasePoolPop
    mov w0, w19
    LEAVE

; _gfx_resize(w0 width, w1 height): size in pixels of the drawable and of the HUD's space
FN _gfx_resize
    ENTER 16
    ADR x28, gfx
    cmp w0, #1
    csinc w19, w0, wzr, gt          ; at least 1
    cmp w1, #1
    csinc w20, w1, wzr, gt
    ldp w9, w10, [x28, #G_W]
    cmp w9, w19
    ccmp w10, w20, #0, eq
    b.eq 9f
    stp w19, w20, [x28, #G_W]
    bl _objc_autoreleasePoolPush
    str x0, [sp]
    ldr x0, [x28, #G_LAYER]
    cbz x0, 1f
    ucvtf d0, w19
    ucvtf d1, w20
    MSG "setDrawableSize:"
    b 2f
1:  mov w0, #PF_BGRA8
    mov w1, w19
    mov w2, w20
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_TARGET|USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    ldr x21, [x28, #G_COLOR]
    str x0, [x28, #G_COLOR]
    str wzr, [x28, #G_HAVE]
    mov x2, x0
    ldr x0, [x28, #G_CATT]
    MSG "setTexture:"
    mov x0, x21
    bl _objc_release
2:  mov w0, w19
    mov w1, w20
    bl Ldepth
    ldr x0, [sp]
    bl _objc_autoreleasePoolPop
9:  LEAVE

; ---- textures ----

; Averages one b*b block of RGBA texels, colors weighted by alpha so that transparent texels do
; not darken the edges. x0 = first texel, w1 = b, rows are 64 bytes apart. -> w0 = RGBA
Lblock_average:
    mov w2, #0                      ; plain sums, for blocks without any alpha
    mov w3, #0
    mov w4, #0
    mov w5, #0                      ; sum of alpha
    mov w6, #0                      ; sums times alpha
    mov w7, #0
    mov w8, #0
    mov w9, w1
1:  mov x10, x0
    mov w11, w1
2:  ldrb w12, [x10]
    ldrb w13, [x10, #1]
    ldrb w14, [x10, #2]
    ldrb w15, [x10, #3]
    add x10, x10, #4
    add w2, w2, w12
    add w3, w3, w13
    add w4, w4, w14
    add w5, w5, w15
    madd w6, w12, w15, w6
    madd w7, w13, w15, w7
    madd w8, w14, w15, w8
    subs w11, w11, #1
    b.ne 2b
    add x0, x0, #64
    subs w9, w9, #1
    b.ne 1b
    mul w1, w1, w1
    cmp w5, #0
    csel w2, w6, w2, ne
    csel w3, w7, w3, ne
    csel w4, w8, w4, ne
    csel w6, w5, w1, ne             ; what the colors are divided by
    lsr w7, w6, #1
    add w2, w2, w7
    add w3, w3, w7
    add w4, w4, w7
    udiv w2, w2, w6
    udiv w3, w3, w6
    udiv w4, w4, w6
    add w5, w5, w1, lsr #1
    udiv w5, w5, w1
    orr w0, w2, w3, lsl #8
    orr w0, w0, w4, lsl #16
    orr w0, w0, w5, lsl #24
    ret

; Lkeep_coverage(x0 texels, w1 count, w2 opaque texels of the full 256): scales the alphas of a
; mip level so that as large a part passes the 0.5 test as in the full tile, one texel at least.
Lkeep_coverage:
    mul w3, w1, w2
    add w3, w3, #128
    lsr w3, w3, #8
    cmp w3, #0
    csinc w3, w3, wzr, ne           ; texels that should pass
    mov w4, #255                    ; the highest threshold that lets enough pass
1:  mov w5, #0
    mov w6, #0
2:  add x7, x0, w5, uxtw #2
    ldrb w8, [x7, #3]
    cmp w8, w4
    cinc w6, w6, hs
    add w5, w5, #1
    cmp w5, w1
    b.lo 2b
    cmp w6, w3
    b.hs 3f
    subs w4, w4, #1
    b.ne 1b
    ret
3:  mov w9, #130                    ; threshold -> 130, just above one half
    mov w10, #255
4:  ldrb w8, [x0, #3]
    mul w8, w8, w9
    udiv w8, w8, w4
    cmp w8, w10
    csel w8, w8, w10, lo
    strb w8, [x0, #3]
    add x0, x0, #4
    subs w1, w1, #1
    b.ne 4b
    ret

; Ltile(x0 texture array, w1 layer, x2 const u8 *rgba): one 16x16 tile with its five mip levels
.set A_REGION, 0
.set A_LEVEL, 64                    ; 1024 bytes, the level being uploaded
.set A_TILE, 1088                   ; 1024 bytes, the tile with its holes filled
Ltile:
    ENTER 2112
    mov x21, x0
    mov w22, w1
    mov x19, x2
    stp xzr, xzr, [sp, #A_REGION]
    ; Count opaque and clear texels. A tile with only those two kinds is a cutout tile.
    mov w24, #0                     ; opaque
    mov w9, #0                      ; clear
    mov x10, #3
2:  ldrb w11, [x19, x10]
    cmp w11, #255
    cinc w24, w24, eq
    cmp w11, #0
    cinc w9, w9, eq
    add x10, x10, #4
    cmp x10, #1024
    b.lo 2b
    add w10, w24, w9
    cmp w10, #256
    ccmp w9, #0, #4, eq
    ccmp w24, #0, #4, ne
    csel w24, w24, wzr, ne          ; 0 when the tile is no cutout
    ; Clear texels take the tile's mean color, so filtering finds no black around leaves
    mov x0, x19
    mov w1, #16
    bl Lblock_average
    and w9, w0, #0xffffff
    mov x10, #0
    add x11, sp, #A_TILE
3:  ldr w12, [x19, x10]
    lsr w13, w12, #24
    cmp w13, #0
    csel w12, w9, w12, eq
    str w12, [x11, x10]
    add x10, x10, #4
    cmp x10, #1024
    b.lo 3b
    ; Levels 16, 8, 4, 2, 1, each averaged from the full tile
    mov w23, #0
4:  mov w9, #16
    lsr w25, w9, w23                ; side of this level
    mov w9, #1
    lsl w26, w9, w23                ; texels of the tile per texel here
    mov w27, #0
5:  udiv w9, w27, w25               ; row
    msub w10, w9, w25, w27          ; column
    mul w9, w9, w26
    mul w10, w10, w26
    add w9, w10, w9, lsl #4
    add x0, sp, #A_TILE
    add x0, x0, w9, uxtw #2
    mov w1, w26
    bl Lblock_average
    add x9, sp, #A_LEVEL
    str w0, [x9, w27, uxtw #2]
    add w27, w27, #1
    mul w9, w25, w25
    cmp w27, w9
    b.lo 5b
    cbz w24, 6f
    cbz w23, 6f
    add x0, sp, #A_LEVEL
    mov w1, w27
    mov w2, w24
    bl Lkeep_coverage
6:  mov w9, w25
    stp xzr, x9, [sp, #A_REGION + 16]
    mov x10, #1
    stp x9, x10, [sp, #A_REGION + 32]
    mov x0, x21
    add x2, sp, #A_REGION
    mov w3, w23
    mov x4, x22
    add x5, sp, #A_LEVEL
    lsl w6, w25, #2
    mul w7, w6, w25
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    add w23, w23, #1
    cmp w23, #5
    b.lo 4b
    LEAVE

; Latlas(const u8 *rgba, w1 layers) -> texture array of 16x16 tiles (+1), or 0. Needs a pool.
Latlas:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w0, #PF_RGBA8
    mov w1, #16
    mov w2, #16
    mov w3, w20
    mov w4, #5
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    mov x21, x0
    cbz x0, 9f
    mov w22, #0
1:  mov x0, x21
    mov w1, w22
    mov x2, x19
    bl Ltile
    add x19, x19, #1024
    add w22, w22, #1
    cmp w22, w20
    b.lo 1b
9:  mov x0, x21
    LEAVE

; _gfx_set_atlas(const u8 *rgba, w1 layers): 16x16 tiles one after another, five mip levels each
FN _gfx_set_atlas
    ENTER
    mov x19, x0
    mov w20, w1
    bl _objc_autoreleasePoolPush
    mov x23, x0
    mov x0, x19
    mov w1, w20
    bl Latlas
    cbz x0, 9f
    ADR x9, gfx
    mov x10, x0
    ldr x0, [x9, #G_ATLAS]
    str x10, [x9, #G_ATLAS]
    bl _objc_release
9:  mov x0, x23
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_set_sky(x0 const u8 *rgba, w1 side, w2 layers, x3 const f32 *stars, w4 count): the sky's pictures, side by side
; texels each: sun, the moon's eight phases, the End's. And the stars, four corners each. Again
; for other pictures, between two frames: frames on their way keep the old ones.
FN _gfx_set_sky
    ENTER 64
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x24, x3
    str w4, [x28, #G_NSTARS]
    mov w25, w4
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    ldr x0, [x28, #G_PICS]
    bl _objc_release
    ldr x0, [x28, #G_STARS]
    bl _objc_release
    str xzr, [x28, #G_STARS]
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w20
    mov w3, w21
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    str x0, [x28, #G_PICS]
    cbz x0, 2f
    mov x22, #0
1:  stp xzr, xzr, [sp]
    stp xzr, x20, [sp, #16]
    mov x9, #1
    stp x20, x9, [sp, #32]
    ldr x0, [x28, #G_PICS]
    mov x2, sp
    mov x3, #0
    mov x4, x22
    mov x5, x19
    lsl x6, x20, #2
    mul x7, x6, x20
    add x19, x19, x7
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    add x22, x22, #1
    cmp w22, w21
    b.lo 1b
2:  cbz w25, 3f
    ldr x0, [x28, #G_DEV]
    mov x2, x24
    mov w9, #48
    umull x3, w25, w9
    mov x4, #0
    MSG "newBufferWithBytes:length:options:"
    str x0, [x28, #G_STARS]
3:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

.zerofill __DATA,__bss,gfx_beams,40,3
; BorderWalls of world.metal, written by border.s once a frame: u32 quads (0: none is near), f32 how far the picture has moved,
; 8 bytes, f32[4] colour, then four vertices each of f32 x y z from the camera, u, v
.set BW_SIZE, 352
.globl _gfx_border
.zerofill __DATA,__common,_gfx_border,BW_SIZE,4
; _gfx_set_beam(w0 BT_* of beams.inc, x1 const u8 *rgba, w2 width, w3 height): a picture of the beams and portals. Frames in
; flight keep the old one. Without its picture nothing of it is seen
FN _gfx_set_beam
    ENTER 64
    ADR x28, gfx
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    ADR x23, gfx_beams
    ldr x0, [x23, w19, uxtw #3]
    bl _objc_release
    mov w0, #PF_RGBA8
    mov w1, w21
    mov w2, w22
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    str x0, [x23, w19, uxtw #3]
    cbz x0, 1f
    stp xzr, xzr, [sp]
    stp xzr, x21, [sp, #16]
    mov x9, #1
    stp x22, x9, [sp, #32]
    mov x2, sp
    mov x3, #0
    mov x4, x20
    lsl x5, x21, #2
    MSG "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
1:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

; entity skins (2048 x 2048 x 2), then model.s's three tile arrays for entities
.zerofill __DATA,__bss,gfx_skins,32,3
.zerofill __DATA,__bss,gfx_maps,8,3     ; the page of filled maps, made for the first one
; _gfx_skin_upload(w0 page, w1 x, w2 y, w3 w, w4 h, x5 const u8 *rgba): one entity texture into its
; page. That part of the page was never drawn from before, so frames in flight do not matter. Page 2 is that of filled
; maps (mapdraw.inc), which do change: a frame in flight may show a map half painted
FN _gfx_skin_upload
    ENTER 64
    ADR x28, gfx
    mov w19, w0
    mov w20, w3
    mov w21, w4
    mov x22, x5
    mov w9, w1
    mov w10, w2
    stp x9, x10, [sp]
    stp xzr, x20, [sp, #16]
    mov x9, #1
    stp x21, x9, [sp, #32]
    ADR x24, gfx_skins
    mov w25, #2                     ; pages
    cmp w19, #2
    b.lo 3f
    ADR x24, gfx_maps
    mov w25, #1
    mov w19, #0
3:  ldr x0, [x24]
    cbnz x0, 1f
    bl _objc_autoreleasePoolPush
    mov x23, x0
    mov w0, #PF_RGBA8
    mov w1, #2048
    mov w2, #2048
    mov w3, w25
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    str x0, [x24]
    mov x0, x23
    bl _objc_autoreleasePoolPop
    ldr x0, [x24]
    cbz x0, 2f
1:  mov x2, sp
    mov x3, #0
    mov x4, x19
    mov x5, x22
    lsl w6, w20, #2
    mul w7, w6, w21
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
2:  LEAVE

; _gfx_set_tiles(w0 array 0..2, x1 const u8 *rgba, w2 layers): model.s's tiles, for terrain and for items and
; blocks drawn as entities, from _model_tile_rgba. Five mip levels. Array 2 has 64 x 64 texels a layer, the
; others 16 x 16
FN _gfx_set_tiles
    ENTER 64
    cmp w0, #2
    b.hi 9f
    cbz w2, 9f
    ADR x28, gfx
    mov w19, w0
    mov x20, x1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    mov x23, x0
    cmp w19, #2
    b.eq 1f
    mov x0, x20
    mov w1, w21
    bl Latlas
    mov x24, x0
    cbz x0, 8f
    b 7f
1:  mov w0, #PF_RGBA8
    mov w1, #64
    mov w2, #64
    mov w3, w21
    mov w4, #5
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    mov x24, x0
    cbz x0, 8f
    mov x27, #0
2:  mov w0, w27
    mov x1, x20
    mov x2, x24
    bl Ltile64
    ; The smaller levels, 32 to 4, each from the one above, texel for texel what generateMipmapsForTexture: makes. That
    ; call costs 160 MB for a second
    mov x25, x20
    ADR x26, half64
    mov x22, #32
3:  mov x0, x25
    mov x1, x26
    mov w2, w22
    bl Lhalve
    stp xzr, xzr, [sp]
    stp xzr, x22, [sp, #16]
    mov x9, #1
    stp x22, x9, [sp, #32]
    mov x0, x24
    mov x2, sp
    clz w9, w22
    sub w3, w9, #25                 ; 32 is level 1
    mov x4, x27
    mov x5, x26
    lsl x6, x22, #2
    mul x7, x6, x22
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    mov x25, x26
    mul x9, x22, x22
    add x26, x26, x9, lsl #2
    lsr w22, w22, #1
    cmp w22, #4
    b.hs 3b
    add x20, x20, #0x4000
    add x27, x27, #1
    cmp w27, w21
    b.lo 2b
7:  ADR x9, gfx_skins+8
    ldr x0, [x9, x19, lsl #3]
    str x24, [x9, x19, lsl #3]
    bl _objc_release
8:  mov x0, x23
    bl _objc_autoreleasePoolPop
9:  LEAVE

; Lhalve(x0 rgba, x1 out, w2 side of out): the mean of every 2 x 2 texels, as Apple's GPU rounds it: to the nearest, halves
; up below 128 and down from there on
.zerofill __DATA,__bss,half64,4*(32*32+16*16+8*8+4*4),4
Lhalve:
    lsl w3, w2, #3
    mov w4, w2
1:  add x5, x0, x3                  ; the row below
    mov w6, w2
2:  ldr d0, [x0], #8
    ldr d1, [x5], #8
    uaddl v0.8h, v0.8b, v1.8b
    ext v1.16b, v0.16b, v0.16b, #8
    add v0.4h, v0.4h, v1.4h
    ushr v1.4h, v0.4h, #9
    sub v0.4h, v0.4h, v1.4h
    rshrn v0.8b, v0.8h, #2
    str s0, [x1], #4
    subs w6, w6, #1
    b.ne 2b
    mov x0, x5
    subs w4, w4, #1
    b.ne 1b
    ret

; Ltile64(w0 layer, x1 rgba, x2 texture): level 0 of a 64 x 64 tile
Ltile64:
    ENTER 64
    mov w9, w0
    mov x10, x1
    mov x0, x2
    stp xzr, xzr, [sp]
    mov x11, #64
    stp xzr, x11, [sp, #16]
    mov x12, #1
    stp x11, x12, [sp, #32]
    mov x2, sp
    mov x3, #0
    mov x4, x9
    mov x5, x10
    mov x6, #256
    mov x7, #0x4000
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    LEAVE

; _gfx_tile_update(ctx, w1 tile id, x2 const u8 *rgba, w3 side): a new picture of an animated tile, the
; function for _model_animate. Frames in flight may already show it, or half of it. Of 64 x 64 tiles only
; the full size changes.
FN _gfx_tile_update
    ENTER 16
    ubfx w9, w1, #14, #2
    and w20, w1, #0x3fff
    mov x21, x2
    mov w22, w3
    ADR x10, gfx_skins+8
    ldr x19, [x10, w9, uxtw #3]
    cbz x19, 9f
    cmp w22, #16
    b.ne 1f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Ltile
    b 9f
1:  mov w0, w20
    mov x1, x21
    mov x2, x19
    bl Ltile64
9:  LEAVE

; Tile arrays with sides of any size, for resource packs (tiles.s): _gfx_tiles_new for each array,
; _gfx_tile_put for each layer, _gfx_tiles_swap. The frames before still have the old ones
.zerofill __DATA,__bss,gfx_tnew,24,3
; _gfx_tiles_new(w0 array 0..2, w1 side, w2 layers, 0: no such array) -> w0 0, or -1 without memory for it
FN _gfx_tiles_new
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    mov x22, x0
    mov x23, #0
    cbz w21, 1f
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w20
    mov w3, w21
    clz w9, w20
    mov w4, #32
    sub w4, w4, w9                  ; levels down to 1 x 1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    mov x23, x0
1:  ADR x9, gfx_tnew
    ldr x0, [x9, w19, uxtw #3]
    str x23, [x9, w19, uxtw #3]
    bl _objc_release
    mov x0, x22
    bl _objc_autoreleasePoolPop
    cmp x23, #0
    ccmp w21, #0, #4, eq
    csetm w0, ne
    LEAVE

; _gfx_tiles_swap(): the new arrays from the next frame on, all three
FN _gfx_tiles_swap
    ENTER
    ADR x19, gfx_tnew
    ADR x20, gfx_skins+8
    mov w21, #3
1:  ldr x9, [x19]
    str xzr, [x19], #8
    ldr x0, [x20]
    str x9, [x20], #8
    bl _objc_release
    subs w21, w21, #1
    b.ne 1b
    LEAVE

; Lcuts(): samplers 0 to 2 of terrain_fs, for the cutout tiles of each array. Sharp texels up close, mipmaps far away down
; to 4 x 4 texels, where the holes still show: that is the third level from the end, for the game's own tiles of five levels
; as for larger ones of resource packs. (The own ones of 64 x 64 have five levels too and stop at 16 x 16.) x20 = encoder
.zerofill __DATA,__bss,gfx_cuts,40,3        ; the sampler that stops at level 2, 3, ... 6
Lcuts:
    ENTER
    mov w19, #0
1:  ADR x9, gfx_skins+8
    ldr x0, [x9, w19, uxtw #3]
    MSG "mipmapLevelCount"                  ; 0 without a texture
    mov w9, #9
    cmp w0, w9
    csel w0, w0, w9, lo
    subs w21, w0, #5
    csel w21, w21, wzr, hi
    ADR x22, gfx_cuts
    ldr x0, [x22, w21, uxtw #3]
    cbnz x0, 2f
    CLS x0, MTLSamplerDescriptor
    MSG "new"                               ; clamps to the edge and takes the nearest texel by itself
    mov x23, x0
    mov x2, #1
    MSG "setMinFilter:"
    mov x0, x23
    mov x2, #2
    MSG "setMipFilter:"
    add w9, w21, #2
    ucvtf s0, w9
    mov x0, x23
    MSG "setLodMaxClamp:"
    ADR x9, gfx
    ldr x0, [x9, #G_DEV]
    mov x2, x23
    MSG "newSamplerStateWithDescriptor:"
    str x0, [x22, w21, uxtw #3]
    mov x0, x23
    bl _objc_release
    ldr x0, [x22, w21, uxtw #3]
2:  mov x2, x0
    mov x0, x20
    mov w3, w19
    MSG "setFragmentSamplerState:atIndex:"
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    LEAVE

; _gfx_tile_put(w0 array, w1 layer, x2 const u8 *levels, w3 side): a tile with all its levels (_mip_chain), into the
; new array between _gfx_tiles_new and _gfx_tiles_swap, else into the one in use. One caller at a time, any thread
FN _gfx_tile_put
    ENTER 64
    mov w19, w1
    mov x20, x2
    mov w21, w3
    ADR x9, gfx_tnew
    ldr x22, [x9, w0, uxtw #3]
    cbnz x22, 1f
    ADR x9, gfx_skins+8
    ldr x22, [x9, w0, uxtw #3]
    cbz x22, 9f
1:  mov w23, #0
2:  stp xzr, xzr, [sp]
    stp xzr, x21, [sp, #16]
    mov x9, #1
    stp x21, x9, [sp, #32]
    mov x0, x22
    mov x2, sp
    mov x3, x23
    mov x4, x19
    mov x5, x20
    lsl x6, x21, #2
    mul x7, x6, x21
    add x20, x20, x7
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    add w23, w23, #1
    lsr w21, w21, #1
    cbnz w21, 2b
9:  LEAVE

; _gfx_set_font(const u8 *r8, w1 width, w2 height): coverage, one byte per pixel
FN _gfx_set_font
    ENTER 64
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    mov w0, #PF_R8
    mov w1, w20
    mov w2, w21
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    cbz x0, 9f
    mov x22, x0
    stp xzr, xzr, [sp]
    stp xzr, x20, [sp, #16]
    mov x9, #1
    stp x21, x9, [sp, #32]
    mov x2, sp
    mov x3, #0
    mov x4, x19
    mov x5, x20
    MSG "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
    ucvtf s0, w20
    ucvtf s1, w21
    stp s0, s1, [x28, #G_FONTW]
    ldr x0, [x28, #G_FONT]
    str x22, [x28, #G_FONT]
    bl _objc_release
9:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_share_gui(u8 *rgba, w1 width, w2 height) -> w0 0, or -1 and nothing has changed: the GUI atlas as _gfx_set_gui has it,
; but the graphics card reads the caller's own memory. No copy, and what is written there is in the next frame without
; _gfx_gui_rect. rgba begins a page, a row has 16-byte multiples, all rows end with a page. The memory stays until another
; atlas is set; the caller may put other pages at the same place before that, frames on their way keep the old ones
.zerofill __DATA,__bss,gui_shared,4,2
FN _gfx_share_gui
    ENTER 16
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    str x0, [sp]
    mov w23, #-1
    umull x3, w20, w21
    lsl x3, x3, #2
    mov x2, x19
    mov x4, #0                      ; shared storage
    mov x5, #0
    ldr x0, [x28, #G_DEV]
    MSG "newBufferWithBytesNoCopy:length:options:deallocator:"
    cbz x0, 9f
    mov x22, x0
    CLS x0, MTLTextureDescriptor
    mov x2, #PF_RGBA8
    mov w3, w20
    mov w4, w21
    mov w5, #0
    MSG "texture2DDescriptorWithPixelFormat:width:height:mipmapped:"
    mov x24, x0
    mov x2, #STORE_SHARED
    MSG "setStorageMode:"
    mov x0, x24
    mov x2, #USAGE_READ
    MSG "setUsage:"
    mov x0, x22
    mov x2, x24
    mov x3, #0
    lsl w4, w20, #2
    MSG "newTextureWithDescriptor:offset:bytesPerRow:"
    mov x24, x0
    mov x0, x22                     ; the texture holds on to it
    bl _objc_release
    cbz x24, 9f
    ldr x0, [x28, #G_GUI]
    str x24, [x28, #G_GUI]
    bl _objc_release
    ADR x9, gui_shared
    mov w10, #1
    str w10, [x9]
    mov w23, #0
9:  ldr x0, [sp]
    bl _objc_autoreleasePoolPop
    mov w0, w23
    LEAVE

; _gfx_set_gui(const u8 *rgba, w1 width, w2 height): the GUI atlas, texture 2 of hud_fs
FN _gfx_set_gui
    ENTER 16
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    str x0, [sp]
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w21
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    cbz x0, 9f
    ADR x9, gui_shared
    str wzr, [x9]
    ldr x22, [x28, #G_GUI]
    str x0, [x28, #G_GUI]
    mov x0, x22
    bl _objc_release
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, w20
    mov w4, w21
    bl _gfx_gui_rect
9:  ldr x0, [sp]
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_set_cube(const u8 *const rgba[6] or NULL, w1 side): the title's panorama, +X -X +Y -Y +Z -Z. NULL gives
; its memory back
FN _gfx_set_cube
    ENTER 64
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    ldr x0, [x28, #G_CUBE]
    str xzr, [x28, #G_CUBE]
    bl _objc_release
    cbz x19, 9f
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w20
    mov w3, #-1
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    str x0, [x28, #G_CUBE]
    cbz x0, 9f
    mov w22, #0
1:  stp xzr, xzr, [sp]              ; MTLRegion
    mov w9, w20
    stp xzr, x9, [sp, #16]
    mov x10, #1
    stp x9, x10, [sp, #32]
    ldr x0, [x28, #G_CUBE]
    mov x2, sp
    mov x3, #0
    mov x4, x22
    ldr x5, [x19, x22, lsl #3]
    lsl x6, x9, #2
    mul x7, x6, x9
    MSG "replaceRegion:mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:"
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
9:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_set_parts(const u8 *rgba, w1 width, w2 height): the particle atlas, texture 6 of particle_fs
FN _gfx_set_parts
    ENTER 64
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w21
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    bl Ltexture
    cbz x0, 9f
    mov x22, x0
    stp xzr, xzr, [sp]
    stp xzr, x20, [sp, #16]
    mov x9, #1
    stp x21, x9, [sp, #32]
    mov x2, sp
    mov x3, #0
    mov x4, x19
    lsl x5, x20, #2
    MSG "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
    ldr x0, [x28, #G_PARTS]
    str x22, [x28, #G_PARTS]
    bl _objc_release
9:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_set_weather(w0 0 rain 1 snow, const u8 *rgba, w2 width, w3 height): textures 6 and 7 of weather_fs
FN _gfx_set_weather
    ENTER 64
    ADR x28, gfx
    add x28, x28, w0, uxtw #3
    mov x19, x1
    mov w20, w2
    mov w21, w3
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    mov w0, #PF_RGBA8
    mov w1, w20
    mov w2, w21
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_READ
    mov w6, #STORE_SHARED
    str x28, [sp, #56]
    ADR x28, gfx
    bl Ltexture
    ldr x28, [sp, #56]
    cbz x0, 9f
    mov x22, x0
    stp xzr, xzr, [sp]
    stp xzr, x20, [sp, #16]
    mov x9, #1
    stp x21, x9, [sp, #32]
    mov x2, sp
    mov x3, #0
    mov x4, x19
    lsl x5, x20, #2
    MSG "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
    ldr x0, [x28, #G_WEATHER]
    str x22, [x28, #G_WEATHER]
    bl _objc_release
9:  ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
    LEAVE

; _gfx_gui_rect(const u8 *rgba (the whole atlas), w1 x, w2 y, w3 w, w4 h): sends one rectangle again. The
; atlas only ever adds pictures, so frames in flight never read what changes.
FN _gfx_gui_rect
    ADR x9, gui_shared
    ldr w9, [x9]
    cbz w9, 1f
    ret                             ; it is there already
1:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    ADR x9, gfx
    mov w1, w1
    mov w2, w2
    mov w3, w3
    mov w4, w4
    stp x1, x2, [sp, #16]
    stp xzr, x3, [sp, #32]
    mov x10, #1
    stp x4, x10, [sp, #48]
    ldr x11, [x9, #G_GUI]
    stp x0, x11, [sp, #-32]!
    stp x1, x2, [sp, #16]
    mov x0, x11
    MSG "width"
    lsl x5, x0, #2                  ; bytes per row
    ldp x1, x2, [sp, #16]
    ldp x4, x0, [sp], #32
    madd x4, x2, x5, x4
    add x4, x4, x1, lsl #2
    add x2, sp, #16
    mov x3, #0
    MSG "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
    ldp x29, x30, [sp], #64
    ret

; ---- meshes ----

; _gfx_mesh_upload(const MV*, w1 quads) -> handle for DR_BUF, NULL for 0 quads
FN _gfx_mesh_upload
    cbnz w1, 1f
    mov x0, #0
    ret
1:  ENTER
    ADR x28, gfx
    mov x19, x0
    mov w20, w1
    bl _objc_autoreleasePoolPush
    mov x21, x0
    ldr x0, [x28, #G_DEV]
    mov x2, x19
    lsl x3, x20, #6                 ; 4 vertices of 16 bytes
    mov x4, #0
    MSG "newBufferWithBytes:length:options:"
    mov x19, x0
    mov x0, x21
    bl _objc_autoreleasePoolPop
    ADR x9, _hr_gen                 ; rthw.s looks again
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x0, x19
    LEAVE

; _gfx_mesh_free(handle or NULL). Frames in flight hold their own reference.
FN _gfx_mesh_free
    ADR x9, _hr_live                ; rays reach meshes by address: rthw.s lets go of them later
    ldr w9, [x9]
    cbnz w9, 1f
    b _objc_release
1:  GOT x16, _hr_free
    br x16

; ---- lists of the quads that can face the camera: stream.s makes them, Ldraws draws from them ----
.set DR_LIST, 24                    ; u32 of a DR: 0 all quads, else 1 + where its u16 indices begin in _gfx_lists, in 16 bytes
.comm _gfx_lists,8,3                ; the ring they are all in, a buffer or NULL
.comm _gfx_submits,4,2              ; frames given to the GPU so far
.comm _gfx_pixels,8,3               ; u32 width and height of the last one

; _gfx_mesh_data(handle) -> what the buffer holds. The CPU can go on reading it.
FN _gfx_mesh_data
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MSG "contents"
    ldp x29, x30, [sp], #16
    ret

; _gfx_lists_new(w0 bytes) -> u16* or NULL: another ring in place of the last. Frames in flight hold the old one, but no
; DR listed before this call may be drawn after it.
FN _gfx_lists_new
    ENTER
    ADR x28, gfx
    mov w2, w0
    mov x3, #0
    ldr x0, [x28, #G_DEV]
    MSG "newBufferWithLength:options:"
    mov x20, x0
    ADR x9, _gfx_lists
    ldr x0, [x9]
    str x20, [x9]
    bl _objc_release
    mov x0, x20
    cbz x0, 1f
    MSG "contents"
1:  LEAVE

; ---- the frame ----

; Encoder calls for _gfx_frame: x20 = encoder, x28 = gfx
.macro PIPE n
    ldr x2, [x28, #G_PIPES + \n*8]
    mov x0, x20
    MSG "setRenderPipelineState:"
.endm
; Another pipeline in its place while rays are on (rthw.s)
.macro RAYS n
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, Lrays\@
    mov x0, x20
    mov w1, #\n
    GOT x16, _hr_bind
    blr x16
Lrays\@:
.endm
; The game's pipeline or, while rays are on, that of rthw.s
.macro PIPE_OR n, rays
    ADR x9, _hr_on
    ldr w9, [x9]
    cbnz w9, Lor\@
    PIPE \n
Lor\@:
    RAYS \rays
.endm
.macro DEPTH n
    ldr x2, [x28, #G_DEPTHS + \n*8]
    mov x0, x20
    MSG "setDepthStencilState:"
.endm
.macro CULL n
    mov x0, x20
    mov x2, #\n
    MSG "setCullMode:"
.endm

; n = w9 or w22. The common case stays one indexed triangle draw.
.macro DRAW_QUADS n
    cmp \n, #(IB_QUADS+1)
    b.hs Llarge\@
    mov x0, x20
    mov x2, #3
    add w3, \n, \n, lsl #1
    lsl x3, x3, #1
    mov x4, #0                      ; MTLIndexTypeUInt16
    ldr x5, [x28, #G_IB]
    mov x6, #0
    MSG "drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:"
    b Ldone\@
Llarge\@:
    mov w0, \n
    bl Llarge_quads
Ldone\@:
.endm

; w0 = quads. baseVertex advances by four per quad, so [[vertex_id]] still
; addresses the original vertex list, including generated particles and clouds.
; Preserve submission order for alpha blending. No buffer offsets change.
Llarge_quads:
    ENTER 16
    mov w19, w0
    mov x21, #0
1:  mov w9, #IB_QUADS
    cmp w19, w9
    csel w9, w19, w9, lo
    sub w19, w19, w9
    stp x21, xzr, [sp]              ; baseVertex, baseInstance
    add x21, x21, x9, lsl #2
    mov x0, x20
    mov x2, #3
    add w3, w9, w9, lsl #1
    lsl x3, x3, #1
    mov x4, #0
    ldr x5, [x28, #G_IB]
    mov x6, #0
    mov x7, #1                      ; instanceCount
    MSG "drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:instanceCount:baseVertex:baseInstance:"
    cbnz w19, 1b
    LEAVE

; The dynamic buffer holds one origin per draw, reused for the veil. All
; records keep their original index, including holes, and their draw order.
; Ldraws(x23 = DR*, w24 = count, x3 = byte offset of first origin).
Ldraws:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #16]
    mov x25, x3
    mov x0, x20
    mov x2, x27
    mov x4, #2
    MSG "setVertexBuffer:offset:atIndex:"
1:  ldr w9, [x23, #DR_QUADS]
    ldr x2, [x23, #DR_BUF]
    cbz w9, 2f
    cbz x2, 2f
    mov x0, x20
    mov x3, #0
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    mov x0, x20
    mov x2, x25
    mov x3, #2
    MSG "setVertexBufferOffset:atIndex:"
    ldr w9, [x23, #DR_QUADS]
    ldr w10, [x23, #DR_LIST]
    cbnz w10, 3f
    DRAW_QUADS w9
2:  add x23, x23, #DR_SIZE
    add x25, x25, #16
    subs w24, w24, #1
    b.ne 1b
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
    ; Indices of its own, in the order of the mesh: the same draw without quads that are culled anyway
3:  mov x0, x20
    mov x2, #3
    add w3, w9, w9, lsl #1
    lsl x3, x3, #1
    mov x4, #0
    ADR x5, _gfx_lists
    ldr x5, [x5]
    sub w10, w10, #1
    lsl x6, x10, #4
    MSG "drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:"
    b 2b

; Lquads(x0 offset into the dynamic buffer, w1 quads): draws quads from it. x27 = the buffer.
Lquads:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov x3, x0
    mov x0, x20
    mov x2, x27
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    ldr w9, [sp, #16]
    DRAW_QUADS w9
    ldp x29, x30, [sp], #32
    ret

; Linstances(x0 offset into the dynamic buffer, w1 indices each, w2 how many, w3 BT_* of the first of its two pictures)
Linstances:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str x3, [sp, #24]
    mov x3, x0
    mov x0, x20
    mov x2, x27
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    ldr w9, [sp, #24]
    ADR x10, gfx_beams
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    mov x3, #8
    MSG "setFragmentTexture:atIndex:"
    ldr w9, [sp, #24]
    ADR x10, gfx_beams+8
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    mov x3, #9
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    mov x2, #3
    ldr w3, [sp, #16]
    mov x4, #0                      ; u16, 36 or 48 indices per instance
    ldr x5, [x28, #G_IB]
    mov x6, #0
    ldr w7, [sp, #20]
    MSG "drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:instanceCount:"
    ldp x29, x30, [sp], #48
    ret

; Lparts(x0 offset into the dynamic buffer, w1 PQ records): four vertices of each are made in the shader
Lparts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    PIPE P_PART
    DEPTH D_WRITE
    ldr x2, [x28, #G_PARTS]
    mov x0, x20
    mov x3, #6
    MSG "setFragmentTexture:atIndex:"
    ldp x0, x1, [sp, #16]
    bl Lquads
    ldp x29, x30, [sp], #32
    ret

; Lhandview(x3 offset of the uniforms, d0 far end of the depth range): where the hands are drawn, 0.9 to 1,
; is nearer than all of the world, so they need no cleared depth. x3 = 0, d0 = 0: back to the world's.
Lhandview:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x3, [sp, #64]
    ldp w9, w10, [x28, #G_DW]
    ucvtf d1, w9
    ucvtf d2, w10
    fmov d3, #1.0
    stp xzr, xzr, [sp, #16]         ; MTLViewport: x y w h near far, by reference
    stp d1, d2, [sp, #32]
    stp d0, d3, [sp, #48]
    mov x0, x20
    add x2, sp, #16
    MSG "setViewport:"
    mov x0, x20
    ldr x2, [sp, #64]
    mov x3, #1
    MSG "setVertexBufferOffset:atIndex:"
    mov x0, x20
    ldr x2, [sp, #64]
    mov x3, #1
    MSG "setFragmentBufferOffset:atIndex:"
    ldp x29, x30, [sp], #80
    ret

; TRIS first, count: vertices the shader makes itself
.macro TRIS first, count
    mov x0, x20
    mov x2, #3
    mov x3, #\first
    mov x4, #\count
    MSG "drawPrimitives:vertexStart:vertexCount:"
.endm
; Lsky(): the sky where nothing solid is, before all that is blended over it. Each part tests against depth 0.
; Uses x23.
Lsky:
    ldr x9, [x19, #FP_SKY]
    cbz x9, 9f
    ldr w23, [x9, #SK_DRAW]
    tst w23, #DRAW_CLOUDS-1
    b.ne 1f
9:  ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    DEPTH D_TEST
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 11f
    mov x0, x20
    mov w1, w23
    GOT x16, _hr_sky
    blr x16
    mov w23, w0
11: mov w9, #DRAW_BODY|DRAW_END
    tst w23, w9
    b.eq 2f
    mov x0, x20
    ldr x2, [x28, #G_PICS]
    mov x3, #7
    MSG "setFragmentTexture:atIndex:"
2:  tst w23, #DRAW_DISC
    b.eq 3f
    PIPE P_SKY
    TRIS 0, 24
3:  tst w23, #DRAW_FAN
    b.eq 4f
    PIPE P_FAN
    TRIS 0, 48
4:  tst w23, #DRAW_BODY
    b.eq 5f
    PIPE P_BODY
    tbnz w23, #31, 41f              ; the moon alone
    TRIS 0, 12
    b 5f
41: TRIS 6, 6
5:  tst w23, #DRAW_STARS
    b.eq 6f
    ldr w9, [x28, #G_NSTARS]
    cbz w9, 6f
    PIPE P_STAR
    mov x0, x20
    ldr x2, [x28, #G_STARS]
    mov x3, #0
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    ldr w9, [x28, #G_NSTARS]
    DRAW_QUADS w9
6:  tst w23, #DRAW_DARK
    b.eq 7f
    PIPE P_SKY
    TRIS 24, 24
7:  tst w23, #DRAW_END
    b.eq 8f
    PIPE P_ENDSKY
    TRIS 0, 36
    tst w23, #DRAW_FLASH
    b.eq 8f
    PIPE P_BODY
    TRIS 12, 6
8:  ldp x29, x30, [sp], #16
    ret

; Lclouds(): the faces of clouds.s, nearest first with depth, so that none blends over another. A new list gets a new
; buffer: frames on their way keep the old one.
Lclouds:
    ENTER
    ldr x21, [x19, #FP_CLOUD]
    ldr w22, [x21, #CD_NQUADS]
    ldr x2, [x28, #G_CLOUDS]
    ldr w9, [x21, #CD_GEN]
    ldr w10, [x28, #G_CLOUDGEN]
    cmp w9, w10
    ccmp x2, #0, #4, eq
    b.ne 1f
    mov x0, x2
    bl _objc_release
    str xzr, [x28, #G_CLOUDS]
    ldr x0, [x28, #G_DEV]
    ldr x2, [x21, #CD_QUADS]
    lsl x3, x22, #2
    mov x4, #0
    MSG "newBufferWithBytes:length:options:"
    cbz x0, 9f                      ; no room: none this frame
    str x0, [x28, #G_CLOUDS]
    ldr w9, [x21, #CD_GEN]
    str w9, [x28, #G_CLOUDGEN]
1:  PIPE P_CLOUD
    DEPTH D_WRITE
    CULL 2
    mov x0, x20
    ldr x2, [x28, #G_CLOUDS]
    mov x3, #0
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    mov x0, x20
    mov x2, x21
    mov x3, #CD_GPU
    mov x4, #2
    MSG "setVertexBytes:length:atIndex:"
    DRAW_QUADS w22
    CULL 0
9:  LEAVE

; Lblurs(w0 1 = needed) -> w0 1 when both targets of the blur are there, as large as the frame. They are given back
; with the first frame that has no blur
Lblurs:
    ENTER
    mov w19, w0
    ldr x0, [x28, #G_BLUR]
    cbz x0, 2f
    cbz w19, 1f
    MSG "width"
    mov w20, w0
    ldr x0, [x28, #G_BLUR]
    MSG "height"
    ldp w9, w10, [x28, #G_DW]
    cmp w20, w9
    ccmp w0, w10, #0, eq
    b.eq 7f
1:  ldr x0, [x28, #G_BLUR]
    bl _objc_release
    ldr x0, [x28, #G_BLUR+8]
    bl _objc_release
    add x9, x28, #G_BLUR
    stp xzr, xzr, [x9]
2:  cbz w19, 8f
    mov w20, #0
3:  mov w0, #PF_BGRA8
    ldp w1, w2, [x28, #G_DW]
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_TARGET|USAGE_READ
    mov w6, #STORE_PRIVATE
    bl Ltexture
    add x9, x28, #G_BLUR
    str x0, [x9, w20, uxtw #3]
    cbz x0, 1b
    add w20, w20, #1
    cmp w20, #2
    b.lo 3b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lblur(x0 the frame's own target, w1 radius): what was drawn so far, into the first of the blur's targets, comes
; blurred into the frame's. Ends the encoder x20 and begins others -> x0 the last, which goes on with the HUD
Lblur:
    ENTER 32
    str x0, [sp, #16]
    scvtf s0, w1
    str s0, [sp, #8]
    str wzr, [sp, #12]
    mov w23, #0
1:  mov x0, x20
    MSG "endEncoding"
    eor w9, w23, #1
    and w9, w9, #1
    add x10, x28, #G_BLUR
    ldr x2, [x10, w9, uxtw #3]
    ldr x10, [sp, #16]
    cmp w23, #5
    csel x2, x10, x2, eq
    ldr x0, [x28, #G_CATT]
    MSG "setTexture:"
    mov x0, x22
    ldr x2, [x28, #G_PASS]
    MSG "renderCommandEncoderWithDescriptor:"
    mov x20, x0
    PIPE P_BLUR
    DEPTH D_OFF
    and w9, w23, #1
    add x10, x28, #G_BLUR
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    mov x3, #8
    MSG "setFragmentTexture:atIndex:"
    ldp w9, w10, [x28, #G_DW]       ; across, then down
    ucvtf s0, w9
    ucvtf s1, w10
    fmov s2, #1.0
    fdiv s0, s2, s0
    fdiv s1, s2, s1
    movi d2, #0
    tst w23, #1
    fcsel s0, s0, s2, eq
    fcsel s1, s2, s1, eq
    stp s0, s1, [sp]
    mov x0, x20
    mov x2, sp
    mov x3, #16
    mov x4, #2
    MSG "setFragmentBytes:length:atIndex:"
    TRIS 0, 3
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    mov x0, x20
    mov x2, x27
    mov x3, #0
    mov x4, #1
    MSG "setVertexBuffer:offset:atIndex:"
    mov x0, x20
    mov x2, x27
    mov x3, #0
    mov x4, #1
    MSG "setFragmentBuffer:offset:atIndex:"
    mov x0, x20
    ldr x2, [x28, #G_ATLAS]
    mov x3, #0
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    LEAVE

; w = the count at FP field c, or 0 when the pointer at field p is NULL. Clobbers x9.
.macro COUNT w, c, p
    ldr \w, [x19, #\c]
    ldr x9, [x19, #\p]
    cmp x9, #0
    csel \w, \w, wzr, ne
.endm

; Lentpass: what a pass with entities binds: uniforms and textures. x20 = encoder, x27 = dynamic buffer, x28 = gfx.
; Clobbers x23
Lentpass:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    mov x2, x27
    mov x3, #0
    mov x4, #1
    MSG "setVertexBuffer:offset:atIndex:"
    mov x0, x20
    mov x2, x27
    mov x3, #0
    mov x4, #1
    MSG "setFragmentBuffer:offset:atIndex:"
    mov x0, x20
    ldr x2, [x28, #G_ATLAS]
    mov x3, #0
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    mov x2, #1                      ; counter-clockwise
    MSG "setFrontFacingWinding:"

    mov x23, #0                     ; skins at 1, tile arrays at 2..4; the atlas stands in for a missing one
11: ADR x9, gfx_skins
    ldr x2, [x9, x23, lsl #3]
    ldr x9, [x28, #G_ATLAS]
    cmp x2, #0
    csel x2, x9, x2, eq
    add x23, x23, #1
    mov x3, x23
    mov x0, x20
    MSG "setFragmentTexture:atIndex:"
    cmp x23, #4
    b.lo 11b
    ldr x2, [x28, #G_GUI]           ; the GUI atlas at 5: glyphs of signs
    cbz x2, 12f
    mov x0, x20
    mov x3, #5
    MSG "setFragmentTexture:atIndex:"
12: ADR x9, gfx_maps               ; filled maps at 9
    ldr x2, [x9]
    ldr x9, [x28, #G_ATLAS]
    cmp x2, #0
    csel x2, x9, x2, eq
    mov x0, x20
    mov x3, #9
    MSG "setFragmentTexture:atIndex:"
    ldp x29, x30, [sp], #16
    ret

; _gfx_pictures(x0 compute encoder): the pictures of Lentpass for a kernel, in the same places
FN _gfx_pictures
    ENTER
    mov x20, x0
    ADR x28, gfx
    ADR x21, gfx_skins
    mov x23, #0
1:  ldr x9, [x28, #G_ATLAS]         ; 0 the atlas, 1 skins, 2 to 4 tiles, 5 the GUI atlas, 9 maps
    mov x2, x9
    cbz x23, 2f
    add x10, x21, x23, lsl #3
    ldur x2, [x10, #-8]
    cmp x23, #5
    b.lo 2f
    ldr x2, [x28, #G_GUI]
    b.eq 2f
    ADR x10, gfx_maps
    ldr x2, [x10]
2:  cmp x2, #0
    csel x2, x9, x2, eq
    mov x3, x23
    mov x0, x20
    MSG "setTexture:atIndex:"
    add x23, x23, #1
    cmp x23, #6
    mov x9, #9
    csel x23, x9, x23, eq
    cmp x23, #10
    b.lo 1b
    LEAVE

; Lpost(x2 picture to read, x3 picture to write, x4 pipeline): one step of the outline over the whole picture.
; x22 = command buffer, x28 = gfx
Lpost:
    ENTER
    mov x23, x2
    mov x24, x4
    mov x0, x3
    mov w1, #0                      ; every texel is written
    bl Lglowpass
    cbz x20, 9f
    mov x0, x20
    mov x2, x24
    MSG "setRenderPipelineState:"
    mov x0, x20
    mov x2, x23
    bl Lwhole
    mov x0, x20
    MSG "endEncoding"
9:  LEAVE
; Lwhole(x0 encoder, x2 picture): a triangle over all of the target, the picture at 6
Lwhole:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x3, #6
    MSG "setFragmentTexture:atIndex:"
    ldr x0, [sp, #16]
    mov x2, #3
    mov x3, #0
    mov x4, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    ldp x29, x30, [sp], #32
    ret
; Lglowpass(x0 picture, w1 load action: 0 don't care, 2 clear) -> x20 encoder. x22 = command buffer, x28 = gfx
Lglowpass:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x0, [x28, #G_GPASS]
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    str x0, [sp, #32]
    ldr x2, [sp, #16]
    MSG "setTexture:"
    ldr x0, [sp, #32]
    ldr w2, [sp, #24]
    MSG "setLoadAction:"
    ldr x0, [sp, #32]
    mov x2, #1
    MSG "setStoreAction:"
    ldr x0, [sp, #32]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    MSG "setClearColor:"
    mov x0, x22
    ldr x2, [x28, #G_GPASS]
    MSG "renderCommandEncoderWithDescriptor:"
    mov x20, x0
    ldp x29, x30, [sp], #48
    ret

; Lglow(x0 offset of the quads into the dynamic buffer, w1 quads): the outline of what glows into the picture G_GB.
; gfx/entity_outline.rs. Before the frame's own pass. x22 = command buffer, x27 = dynamic buffer, x28 = gfx
Lglow:
    ENTER
    mov x24, x0
    mov w25, w1
    cbz w25, 7f
    ldr x9, [x28, #G_GA]
    ldp w10, w11, [x28, #G_GW]
    ldp w12, w13, [x28, #G_DW]
    cmp w10, w12
    ccmp w11, w13, #0, eq
    ccmp x9, #0, #4, eq
    b.ne 2f
    bl Lglow_drop
    ldp w0, w1, [x28, #G_DW]
    stp w0, w1, [x28, #G_GW]
    add x26, x28, #G_GA
    mov w19, #2
1:  mov w0, #PF_RGBA8
    ldp w1, w2, [x28, #G_GW]
    mov w3, #0
    mov w4, #1
    mov w5, #USAGE_TARGET|USAGE_READ
    mov w6, #STORE_PRIVATE
    bl Ltexture
    str x0, [x26], #8
    subs w19, w19, #1
    b.ne 1b
    ldp x9, x10, [x28, #G_GA]
    cmp x9, #0
    ccmp x10, #0, #4, ne
    b.eq 7f                         ; no memory: no outline
2:  ldr x9, [x28, #G_GPASS]
    cbnz x9, 3f
    CLS x0, MTLRenderPassDescriptor
    MSG "new"
    str x0, [x28, #G_GPASS]
3:  ldr x0, [x28, #G_GA]
    mov w1, #2
    bl Lglowpass
    cbz x20, 7f
    bl Lentpass
    PIPE P_GLOW
    mov x0, x24
    mov w1, w25
    bl Lquads
    mov x0, x20
    MSG "endEncoding"
    ldp x2, x3, [x28, #G_GA]
    ldr x4, [x28, #G_PIPES + P_SOBEL*8]
    bl Lpost
    ldp x3, x2, [x28, #G_GA]
    ldr x4, [x28, #G_PIPES + P_BLURX*8]
    bl Lpost
    ldp x2, x3, [x28, #G_GA]
    ldr x4, [x28, #G_PIPES + P_BLURY*8]
    bl Lpost
    LEAVE
7:  bl Lglow_drop
    LEAVE
; Lglow_drop: the pictures are given back while nothing glows; frames in flight keep theirs
Lglow_drop:
    ldp x9, x10, [x28, #G_GA]
    orr x9, x9, x10
    cbnz x9, Lglow_detach
    ret                             ; already idle, keep the empty descriptor for next time
Lglow_detach:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ; The reusable descriptor strongly retains the last output texture.
    ; Encoded commands already hold the resources they still need.
    ldr x0, [x28, #G_GPASS]
    cbz x0, Lglow_release           ; allocation failed before the first pass
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x2, #0
    MSG "setTexture:"
Lglow_release:
    ldr x0, [x28, #G_GA]
    str xzr, [x28, #G_GA]
    bl _objc_release
    ldr x0, [x28, #G_GB]
    str xzr, [x28, #G_GB]
    bl _objc_release
    ldp x29, x30, [sp], #16
    ret

; Lborder(): the wall of the world border, after all else of the world. Nearer by a little than what stands in its place
Lborder:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _gfx_border
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, gfx_beams+8*BT_BORDER
    ldr x2, [x9]
    cbz x2, 9f
    mov x0, x20
    mov x3, #8
    MSG "setFragmentTexture:atIndex:"
    PIPE P_BORDER
    DEPTH D_WRITE
    mov x0, x20
    fmov s0, #3.0
    fmov s1, #3.0
    movi d2, #0
    MSG "setDepthBias:slopeScale:clamp:"
    mov x0, x20
    ADR x2, _gfx_border
    mov x3, #BW_SIZE
    mov x4, #2
    MSG "setVertexBytes:length:atIndex:"
    ADR x9, _gfx_border
    ldr w9, [x9]
    DRAW_QUADS w9
    mov x0, x20
    movi d0, #0
    movi d1, #0
    movi d2, #0
    MSG "setDepthBias:slopeScale:clamp:"
9:  ldp x29, x30, [sp], #16
    ret

; What is taken in here, by name, so that two changes do not pick the same place. Change this table with the code.
;   Pipelines (P_*, next to NUM_PIPES): 0-19 sky, world, glow, clouds, lightning; 20 beams, 21 portals,
;     22 shells of creepers, 23 rain and snow, 24 and 25 panorama and blur of the menus, 26 the rays of a dragon,
;     27 the wall of the world border. Next: 28
;   This frame's stack (F_*; ENTER is their end, a multiple of 16): 0-111 the frame, glow, clouds, shells, lightning;
;     112-127 rain and snow, 128-143 the blur, 144-159 beams and portals, 160-175 a dragon's rays,
;     176-191 terrain origins. Lmask_at reads them with the frame's sp.
;   The gfx block after G_PICS: up to +63 the sky and the clouds, +64 to +79 rain and snow. G_PIPES stays last
; In Unlimited mode a window compositor may still block nextDrawable for a
; refresh interval. Acquire at most one replacement on a worker. While it is
; pending, render the latest camera view into the same *unpresented* drawable.
; All writes use one ordered Metal queue. Once scheduled for presentation a
; drawable is never reused. The layer owns the pool, with no extra textures.
.comm _gfx_unlimited,4,2
.globl _gfx_presented
.zerofill __DATA,__bss,_gfx_presented,4,2
; next: 0 idle, 1 worker busy, 2 unavailable, else retained drawable.
; Only next crosses threads. The main thread owns the working drawable.
.zerofill __DATA,__bss,gfx_next,8,3
.zerofill __DATA,__bss,gfx_working,16,3  ; retained drawable, time acquired

Lacquire_next:
    ENTER
    mov x19, x0
    bl _objc_autoreleasePoolPush
    mov x20, x0
    mov x0, x19
    MSG "nextDrawable"
    bl _objc_retain
    mov x19, x0
    mov x0, x20
    bl _objc_autoreleasePoolPop
    mov x9, #2
    cmp x19, #0
    csel x19, x19, x9, ne
    ADR x9, gfx_next
    stlr x19, [x9]
    LEAVE

; x0 = layer, retained for the renderer lifetime. Return a borrowed target.
Lwindow_target:
    ENTER
    mov x19, x0
    ADR x20, gfx_working
    ldr x0, [x20]
    cbnz x0, Ltarget_done
    ADR x21, gfx_next
    ldar x22, [x21]
    cbz x22, Ltarget_first
    cmp x22, #1                     ; after a timeout or a mode change
    b.eq Ltarget_done
    str xzr, [x21]
    cmp x22, #2
    b.eq Ltarget_done
    b Ltarget_got
Ltarget_first:
    mov x0, x19
    MSG "nextDrawable"
    cbz x0, Ltarget_done
    bl _objc_retain
    mov x22, x0
Ltarget_got:
    str x22, [x20]
    ADR x9, _gfx_unlimited
    ldr w9, [x9]
    cbz w9, Ltarget_return
    bl _rt_time_ns
    str x0, [x20, #8]
    mov x9, #1
    str x9, [x21]
    mov x0, #25                     ; QOS_CLASS_USER_INITIATED
    mov x1, #0
    bl _dispatch_get_global_queue
    mov x1, x19
    ADR x2, Lacquire_next
    bl _dispatch_async_f
Ltarget_return:
    mov x0, x22
Ltarget_done:
    LEAVE

; x22 = command buffer, x26 = working drawable. Give a slow or occluded
; layer its current picture after 40 ms even if no replacement is ready.
Lwindow_finish:
    ENTER
    ADR x19, gfx_working
    ADR x9, _gfx_unlimited
    ldr w9, [x9]
    cbz w9, Lwindow_present
    ADR x9, gfx_next
    ldar x10, [x9]
    cmp x10, #1
    b.ne Lwindow_present
    bl _rt_time_ns
    ldr x10, [x19, #8]
    sub x0, x0, x10
    MOV32 x9, 40000000
    cmp x0, x9
    b.lo Lwindow_done
Lwindow_present:
    mov x0, x22
    mov x2, x26
    MSG "presentDrawable:"
    ADR x9, _gfx_presented
    mov w10, #1
    str w10, [x9]
    str xzr, [x19]
    mov x0, x26
    bl _objc_release
Lwindow_done:
    LEAVE

; _gfx_frame(const FP*) -> 0 drawn, 1 skipped because the window has no drawable now
.set F_POOL, 0
.set F_NENT, 8
.set F_NLINE, 12
.set F_NHUD, 16
.set F_LINES, 24                    ; offsets into the dynamic buffer; entities follow the uniforms
.set F_HUD, 32
.set F_HANDAT, 40                   ; the hands: uniforms of their own, then the quads
.set F_NHAND, 48
.set F_NFLAT, 52                    ; these two follow the entities
.set F_NTAG, 56
.set F_NPART, 60                    ; particles before the water, and after it
.set F_NGLASS, 64
.set F_NGLOW, 68                    ; silhouettes, behind the particles
.set F_PARTAT, 72
.set F_GLOWAT, 80
.set F_NMASK, 88                    ; the hulls of boats, behind the silhouettes
.set F_NCLOUD, 92
.set F_NBOLT, 96
.set F_NSWIRL, 100                  ; shells, behind the hulls
.set F_BOLTAT, 104
.set F_NBEAM, 144                   ; beams, then the portals behind them. 112 to 143 are for the blur and the weather
.set F_NPORTAL, 148
.set F_BEAMAT, 152
.set F_NWX, 112                    ; rain and snow
.set F_WXAT, 120
.set F_NRAYS, 160                   ; a dying dragon's
.set F_RAYAT, 168
.set F_ORIGINS, 176
.set F_TRA_ORIGINS, 184
; Lmask_at -> x0 where those are in the dynamic buffer. Keeps x2. The frame's sp
Lmask_at:
    ldr x0, [sp, #F_GLOWAT]
    ldr w9, [sp, #F_NGLOW]
    add x0, x0, x9, lsl #7
    ret
; Lswirl_at -> x0 likewise the shells
Lswirl_at:
    ldr x0, [sp, #F_GLOWAT]
    ldr w9, [sp, #F_NGLOW]
    ldr w10, [sp, #F_NMASK]
    add w9, w9, w10
    add x0, x0, x9, lsl #7
    ret
.set F_TARGET, 128                   ; where the frame ends up when it is blurred on the way
.set F_BLUR, 136                     ; radius or 0, and how many quads of the HUD come before
.set F_BLURAT, 140
FN _gfx_frame
    ENTER 192
    ADR x28, gfx
    mov x19, x0
    bl _objc_autoreleasePoolPush
    str x0, [sp, #F_POOL]

    ; Wait for the frame that used this slot three frames ago
    ldr x9, [x28, #G_SLOT]
    add x21, x28, #G_SLOTS
    add x21, x21, x9, lsl #5
    ldr x22, [x21, #SL_CMD]
    cbz x22, 2f
    mov x0, x22
    MSG "waitUntilCompleted"
    mov x0, x22
    MSG "status"
    cmp x0, #5                      ; error
    b.ne 1f
    mov x0, x22
    MSG "error"
    mov x1, x0
    CSTR x0, "frame failed on the GPU"
    bl Lerror
1:  mov x0, x22                     ; rtmend.s: what follows from that
    GOT x16, _mend_look
    blr x16
    mov x0, x22
    MSG "GPUStartTime"
    fmov d8, d0
    mov x0, x22
    MSG "GPUEndTime"
    fsub d0, d0, d8
    mov x9, #1000
    scvtf d1, x9
    fmul d0, d0, d1
    adrp x9, _gfx_gpu_ms@PAGE
    str d0, [x9, _gfx_gpu_ms@PAGEOFF]
    str xzr, [x21, #SL_CMD]
    mov x0, x22
    bl _objc_release
2:
    ; Target. win.s may resize the layer, so the depth texture follows the drawable.
    mov x26, #0
    ADR x9, _gfx_presented
    str wzr, [x9]
    ldr x0, [x28, #G_LAYER]
    cbz x0, 4f
    bl Lwindow_target
    cbz x0, Lframe_skip
    mov x26, x0
    MSG "texture"
    mov x25, x0
    mov x2, x0
    ldr x0, [x28, #G_CATT]
    MSG "setTexture:"
    mov x0, x25
    MSG "width"
    mov w23, w0
    mov x0, x25
    MSG "height"
    mov w1, w0
    mov w0, w23
    ldp w9, w10, [x28, #G_DW]
    cmp w0, w9
    ccmp w1, w10, #0, eq
    b.eq 4f
    bl Ldepth
4:  ; The blur behind a menu: the frame begins in a target of its own
    ADR x9, _gfx_back
    ldp w23, w24, [x9, #GB_BLUR]
    str wzr, [x9, #GB_BLUR]
    ldr x9, [x28, #G_COLOR]
    cmp x26, #0
    csel x9, x9, x25, eq
    str x9, [sp, #F_TARGET]
    cmp w23, #0
    cset w0, ne
    bl Lblurs
    cmp w0, #0
    csel w23, w23, wzr, ne
    csel w24, w24, wzr, ne
    COUNT w10, FP_HUDQUADS, FP_HUD
    cmp w24, w10
    csel w24, w24, w10, lo
    stp w23, w24, [sp, #F_BLUR]
    cbz w23, 42f
    ldr x2, [x28, #G_BLUR]
    ldr x0, [x28, #G_CATT]
    MSG "setTexture:"
42: ADR x9, _mend_calm              ; rtmend.s: rays pause, the world goes into another picture first
    ldr w9, [x9]
    cbz w9, 43f
    ldr x0, [x28, #G_CATT]
    GOT x16, _mend_begin
    blr x16
43:
    ; Lay out the dynamic data: uniforms, entities, lines, HUD
    COUNT w22, FP_ENTQUADS, FP_ENT
    COUNT w23, FP_NLINES, FP_LINES
    and w23, w23, #~1
    COUNT w24, FP_HUDQUADS, FP_HUD
    stp w22, w23, [sp, #F_NENT]
    str w24, [sp, #F_NHUD]
    COUNT w14, FP_FLATQUADS, FP_FLAT
    COUNT w15, FP_TAGQUADS, FP_TAGS
    stp w14, w15, [sp, #F_NFLAT]
    add w9, w14, w15
    add w9, w9, w22
    mov w10, w23
    mov w11, w24
    mov w12, #4*HV_SIZE
    mov x13, #UNIFORM_BYTES
    add x13, x13, x9, lsl #7        ; 4 * EV_SIZE
    str x13, [sp, #F_LINES]
    add x13, x13, x10, lsl #4       ; LV_SIZE
    str x13, [sp, #F_HUD]
    madd x25, x11, x12, x13
    COUNT w14, FP_HANDQUADS, FP_HAND
    str w14, [sp, #F_NHAND]
    add x25, x25, #255
    and x25, x25, #~255
    str x25, [sp, #F_HANDAT]
    add x25, x25, #UNIFORM_BYTES
    add x25, x25, x14, lsl #7
    str x25, [sp, #F_PARTAT]
    COUNT w10, FP_PARTQUADS, FP_PARTS
    COUNT w11, FP_GLASSQUADS, FP_PARTS
    stp w10, w11, [sp, #F_NPART]
    add w9, w10, w11
    add x25, x25, x9, lsl #6        ; PQ_SIZE
    COUNT w10, FP_GLOWQUADS, FP_GLOW
    str w10, [sp, #F_NGLOW]
    str x25, [sp, #F_GLOWAT]
    add x25, x25, x10, lsl #7
    COUNT w10, FP_MASKQUADS, FP_MASK
    str w10, [sp, #F_NMASK]
    add x25, x25, x10, lsl #7
    COUNT w10, FP_SWIRLQUADS, FP_SWIRL
    str w10, [sp, #F_NSWIRL]
    add x25, x25, x10, lsl #7
    COUNT w10, FP_BOLTQUADS, FP_BOLTS
    str w10, [sp, #F_NBOLT]
    str x25, [sp, #F_BOLTAT]
    mov w11, #48                    ; four corners of 12 bytes
    umaddl x25, w10, w11, x25
    COUNT w10, FP_RAYQUADS, FP_RAYS
    str w10, [sp, #F_NRAYS]
    str x25, [sp, #F_RAYAT]
    add x25, x25, x10, lsl #7
    COUNT w10, FP_NBEAM, FP_BEAMS
    COUNT w11, FP_NPORTAL, FP_PORTALS
    stp w10, w11, [sp, #F_NBEAM]
    str x25, [sp, #F_BEAMAT]
    mov w12, #BI_SIZE
    umaddl x25, w10, w12, x25
    add x25, x25, x11, lsl #5       ; PI_SIZE
    COUNT w10, FP_WXQUADS, FP_WX
    str w10, [sp, #F_NWX]
    str x25, [sp, #F_WXAT]
    add w9, w10, w10, lsl #1
    add x25, x25, x9, lsl #4        ; WQ_SIZE 48
    ldr x9, [x19, #FP_CLOUD]
    mov w10, #0
    cbz x9, 41f
    ldr w10, [x9, #CD_NQUADS]
41: str w10, [sp, #F_NCLOUD]
    COUNT w10, FP_NDRAWS, FP_DRAWS
    COUNT w11, FP_NTDRAWS, FP_TDRAWS
    add x25, x25, #15              ; a beam record is only 8-byte aligned
    and x25, x25, #~15
    str x25, [sp, #F_ORIGINS]
    add x25, x25, x10, lsl #4
    str x25, [sp, #F_TRA_ORIGINS]
    add x25, x25, x11, lsl #4
    ldr x9, [x21, #SL_CAP]
    cmp x25, x9
    b.ls 5f
    ; Grow with room to spare. The GPU is done with this slot.
    ldr x0, [x21, #SL_BUF]
    bl _objc_release
    add x2, x25, x25, lsr #1
    add x2, x2, #16, lsl #12
    and x2, x2, #~0x3fff
    str x2, [x21, #SL_CAP]
    ldr x0, [x28, #G_DEV]
    mov x3, #0
    MSG "newBufferWithLength:options:"
    str x0, [x21, #SL_BUF]
    CSTR x9, "gfx: no memory for a frame"
    cbz x0, Lframe_panic
    MSG "contents"
    str x0, [x21, #SL_PTR]
5:  ldr x27, [x21, #SL_BUF]
    ldr x25, [x21, #SL_PTR]
    ; Uniforms: the first 192 bytes of FP, then what only the renderer knows
    mov x0, x25
    mov x1, x19
    mov x2, #FP_CAMX
    bl _memcpy
    ldp w9, w10, [x28, #G_W]
    ucvtf s0, w9
    ucvtf s1, w10
    stp s0, s1, [x25, #192]
    ldr d0, [x28, #G_FONTW]
    str d0, [x25, #224]
    ldr w9, [x19, #FP_GLINT]
    str w9, [x25, #232]
    add x0, x25, #U_SKY
    ldr x1, [x19, #FP_SKY]
    mov x2, #SK_GPU
    cbz x1, 52f
    bl _memcpy
    b 54f
52: mov x1, x2                      ; no world: full light, one fog
    bl _bzero
    ldp s0, s1, [x19, #FP_FOGSTART]
    fsub s1, s1, s0
    MOV32 w9, 0x3a83126f            ; 0.001
    fmov s2, w9
    fmaxnm s1, s1, s2
    fmov s2, #1.0
    fdiv s1, s2, s1
    fnmul s2, s0, s1
    str s1, [x25, #U_SKY+SK_FOGK]
    str s2, [x25, #U_SKY+SK_FOGK+4]
    fmov s1, #0.5
    fmov s2, #1.0
    add x9, x25, #U_SKY+SK_FACES
    stp s1, s2, [x9]
    add x0, x25, #U_SKY+SK_LIGHTMAP
    mov w1, #255
    mov x2, #1024
    bl _memset
54: ADR x9, _hr_on                  ; rthw.s: each frame looks at another part of its pixels
    ldr w9, [x9]
    cbz w9, 541f
    mov x0, x19
    mov x1, x25
    ldr x2, [x28, #G_CATT]
    GOT x16, _hr_begin
    blr x16
541:
    ; Vertices
    add x0, x25, #UNIFORM_BYTES
    ldr x1, [x19, #FP_ENT]
    lsl x2, x22, #7
    cbz w22, 6f
    bl _memcpy
6:  add x0, x25, #UNIFORM_BYTES
    add x0, x0, x22, lsl #7
    ldr x1, [x19, #FP_FLAT]
    ldr w9, [sp, #F_NFLAT]
    lsl x2, x9, #7
    add x22, x0, x2
    cbz w9, 61f
    bl _memcpy
61: mov x0, x22
    ldr x1, [x19, #FP_TAGS]
    ldr w9, [sp, #F_NTAG]
    lsl x2, x9, #7
    cbz w9, 62f
    bl _memcpy
62: ldr x9, [sp, #F_LINES]
    add x0, x25, x9
    ldr x1, [x19, #FP_LINES]
    lsl x2, x23, #4
    cbz w23, 7f
    bl _memcpy
7:  ldr x9, [sp, #F_HUD]
    add x0, x25, x9
    ldr x1, [x19, #FP_HUD]
    mov x9, #4*HV_SIZE
    mul x2, x24, x9
    cbz w24, 8f
    bl _memcpy
8:  ldr w9, [sp, #F_NHAND]
    cbz w9, 88f
    ldr x24, [sp, #F_HANDAT]
    add x24, x25, x24
    mov x0, x24                     ; the frame's uniforms with another matrix
    mov x1, x25
    mov x2, #UNIFORM_BYTES
    bl _memcpy
    mov x0, x24
    add x1, x19, #FP_HANDVP
    mov x2, #64
    bl _memcpy
    add x0, x24, #UNIFORM_BYTES
    ldr x1, [x19, #FP_HAND]
    ldr w2, [sp, #F_NHAND]
    lsl x2, x2, #7
    bl _memcpy
88: ldp w9, w10, [sp, #F_NPART]
    adds w2, w9, w10
    b.eq 89f
    ldr x0, [sp, #F_PARTAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_PARTS]
    lsl x2, x2, #6
    bl _memcpy
89: ldr w9, [sp, #F_NGLOW]
    cbz w9, 87f
    ldr x0, [sp, #F_GLOWAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_GLOW]
    lsl x2, x9, #7
    bl _memcpy
87: ldr w2, [sp, #F_NMASK]
    cbz w2, 86f
    bl Lmask_at
    add x0, x25, x0
    ldr x1, [x19, #FP_MASK]
    lsl x2, x2, #7
    bl _memcpy
86: ldr w2, [sp, #F_NSWIRL]
    cbz w2, 84f
    bl Lswirl_at
    add x0, x25, x0
    ldr x1, [x19, #FP_SWIRL]
    lsl x2, x2, #7
    bl _memcpy
84: ldr w2, [sp, #F_NRAYS]
    cbz w2, 87f
    ldr x0, [sp, #F_RAYAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_RAYS]
    lsl x2, x2, #7
    bl _memcpy
87: ldr w9, [sp, #F_NBOLT]
    cbz w9, 85f
    ldr x0, [sp, #F_BOLTAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_BOLTS]
    mov w10, #48
    umull x2, w9, w10
    bl _memcpy
85: ldr w9, [sp, #F_NBEAM]
    ldr x0, [sp, #F_BEAMAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_BEAMS]
    mov w10, #BI_SIZE
    umull x2, w9, w10
    add x24, x0, x2
    cbz x2, 84f
    bl _memcpy
84: ldr w9, [sp, #F_NPORTAL]
    cbz w9, 83f
    mov x0, x24
    ldr x1, [x19, #FP_PORTALS]
    lsl x2, x9, #5
    bl _memcpy
83:
    ldr w9, [sp, #F_NWX]
    cbz w9, 85f
    ldr x0, [sp, #F_WXAT]
    add x0, x25, x0
    ldr x1, [x19, #FP_WX]
    add w2, w9, w9, lsl #1
    lsl x2, x2, #4
    bl _memcpy
85:
    ; Copy only the first 16 bytes per record, the same bytes previously
    ; passed to setVertexBytes. Every frame slot has independent storage.
    ldr x10, [sp, #F_ORIGINS]
    add x10, x25, x10
    COUNT w11, FP_NDRAWS, FP_DRAWS
    cbz w11, Lpack_trans
Lpack_opaque:
    ldr q0, [x9], #DR_SIZE
    str q0, [x10], #16
    subs w11, w11, #1
    b.ne Lpack_opaque
Lpack_trans:
    COUNT w11, FP_NTDRAWS, FP_TDRAWS
    cbz w11, Lpack_complete
Lpack_veil:
    ldr q0, [x9], #DR_SIZE
    str q0, [x10], #16
    subs w11, w11, #1
    b.ne Lpack_veil
Lpack_complete:
    ; What the frame starts from: the fog, or black behind the End's sky
    ldr x9, [x19, #FP_SKY]
    add x10, x19, #FP_FOG
    add x11, x9, #SK_CLEAR
    cmp x9, #0
    csel x9, x11, x10, ne
    ldr q0, [x9]
    fcvtl2 v2.2d, v0.4s
    fcvtl v0.2d, v0.2s
    mov d1, v0.d[1]
    fmov d3, #1.0
    ldr x0, [x28, #G_CATT]
    MSG "setClearColor:"
    ; Begin. The slot holds the command buffer until it is waited for.
    ldr x0, [x28, #G_QUEUE]
    MSG "commandBuffer"
    bl _objc_retain
    str x0, [x21, #SL_CMD]
    mov x22, x0
    ldr x0, [sp, #F_GLOWAT]
    ldr w1, [sp, #F_NGLOW]
    bl Lglow
    mov x0, x22                     ; wormhole.s: the other side of a portal
    mov x1, x19
    GOT x16, _wh_prepass
    blr x16
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 1f
    mov x0, x22                     ; rthw.s: what rays meet
    mov x1, x19
    mov x3, x27
    mov x4, #UNIFORM_BYTES
    ldr w5, [sp, #F_NENT]
    GOT x16, _hr_prepass
    blr x16
1:
    mov x0, x22
    ldr x2, [x28, #G_PASS]
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 11f
    GOT x16, _hr_open               ; into pictures of its own
    blr x16
    b 12f
11: MSG "renderCommandEncoderWithDescriptor:"
12: mov x20, x0
    CSTR x9, "gfx: no encoder"
    cbz x0, Lframe_panic
    bl Lentpass
    RAYS 2

    ; 1. Opaque and cutout terrain
    COUNT w24, FP_NDRAWS, FP_DRAWS
    cbz w24, 1f
    DEPTH D_WRITE
    ldr x23, [x19, #FP_DRAWS]
    PIPE_OR P_TERRAIN, 0
    CULL 2
    bl Lcuts
    ldr x3, [sp, #F_ORIGINS]
    bl Ldraws
    CULL 0
1:  ADR x9, _hr_on                  ; with rays all that is solid comes first, then its light, then the rest
    ldr w9, [x9]
    cbnz w9, Lframe_beings
Lframe_behind:
    ADR x9, _gfx_far_fn             ; distant terrain, behind them
    ldr x9, [x9]
    cbz x9, 1f
    DEPTH D_WRITE
    CULL 2
    mov x0, x20
    mov x1, x19
    ADR x9, _gfx_far_fn
    ldr x9, [x9]
    blr x9
    CULL 0
1:  ; 2. Sky
    bl Lsky
    ADR x9, _hr_on
    ldr w9, [x9]
    cbnz w9, 2f
    ; 3. Entities
Lframe_beings:
    ldr w9, [sp, #F_NENT]
    cbz w9, 26f
    DEPTH D_WRITE
    PIPE_OR P_ENTITY, 6
    mov x0, #UNIFORM_BYTES
    ldr w1, [sp, #F_NENT]
    ADR x9, _hr_self                ; the first ones are for rays alone
    ldr w9, [x9]
    add x0, x0, x9, lsl #7
    subs w1, w1, w9
    b.ls 26f
    bl Lquads
26: ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 2f
    COUNT w24, FP_NTDRAWS, FP_TDRAWS    ; how near the water is, then rthw.s's light
    cbz w24, 27f
    ldr x23, [x19, #FP_TDRAWS]
    DEPTH D_TEST
    RAYS 3
    CULL 2
    ldr x3, [sp, #F_TRA_ORIGINS]
    bl Ldraws
27: mov x0, x20
    mov x1, x22
    GOT x16, _hr_light
    blr x16
    mov x20, x0
    bl Lentpass
    RAYS 2
    b Lframe_behind
2:  ldp w9, w10, [sp, #F_NBEAM]     ; portals, then beams: block entities, then beacon_geometry
    orr w9, w9, w10
    cbz w9, 23f
    DEPTH D_WRITE
    CULL 2                          ; only their outer sides
    ldr w9, [sp, #F_NPORTAL]
    cbz w9, 24f
    PIPE P_PORTAL
    ldr w9, [sp, #F_NBEAM]
    ldr x0, [sp, #F_BEAMAT]
    mov w10, #BI_SIZE
    umaddl x0, w9, w10, x0
    mov w1, #36
    ldr w2, [sp, #F_NPORTAL]
    mov w3, #BT_SKY
    bl Linstances
24: ldr w9, [sp, #F_NBEAM]
    cbz w9, 25f
    PIPE P_BEAM
    ldr x0, [sp, #F_BEAMAT]
    mov w1, #48
    ldr w2, [sp, #F_NBEAM]
    mov w3, #BT_BEACON
    bl Linstances
25: CULL 0
23: DEPTH D_TEST
    ldr w9, [sp, #F_NBOLT]          ; lightning, added to what is there
    cbz w9, 20f
    PIPE P_BOLT
    ldr x0, [sp, #F_BOLTAT]
    ldr w1, [sp, #F_NBOLT]
    bl Lquads
20: ldr w1, [sp, #F_NFLAT]          ; shadows
    cbz w1, 21f
    PIPE P_ENTITY
    ldr w9, [sp, #F_NENT]
    mov x0, #UNIFORM_BYTES
    add x0, x0, x9, lsl #7
    ldr w1, [sp, #F_NFLAT]
    bl Lquads
21: ldr w1, [sp, #F_NPART]          ; particles
    cbz w1, 22f
    ldr x0, [sp, #F_PARTAT]
    bl Lparts
    DEPTH D_TEST
22: ; 4. Block outline: 6 vertices per line, made in the shader
    ldr w9, [sp, #F_NLINE]
    cbz w9, 3f
    PIPE P_LINE
    mov x0, x20
    mov x2, x27
    ldr x3, [sp, #F_LINES]
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    ldr w9, [sp, #F_NLINE]
    mov x0, x20
    mov x2, #3
    mov x3, #0
    add w4, w9, w9, lsl #1
    MSG "drawPrimitives:vertexStart:vertexCount:"
3:  ldr w1, [sp, #F_NMASK]          ; the hulls of boats: no water is drawn behind them
    cbz w1, 31f
    PIPE P_MASK
    DEPTH D_WRITE
    bl Lmask_at
    ldr w1, [sp, #F_NMASK]
    bl Lquads
    DEPTH D_TEST
31: ldr w1, [sp, #F_NSWIRL]
    cbz w1, 32f
    PIPE P_SWIRL
    bl Lswirl_at
    ldr w1, [sp, #F_NSWIRL]
    bl Lquads
32: ldr w1, [sp, #F_NRAYS]
    cbz w1, 33f
    PIPE P_RAYS
    DEPTH D_WRITE
    CULL 2
    ldr x0, [sp, #F_RAYAT]
    ldr w1, [sp, #F_NRAYS]
    bl Lquads
    CULL 0
    DEPTH D_TEST
33: mov x0, x20                     ; its mouth, which hides the portal's surface within it
    mov x1, x19
    mov x2, x22
    GOT x16, _wh_draw
    blr x16
    cbz x0, 34f
    cmp x0, x20
    mov x20, x0
    b.eq 35f
    bl Lentpass
    RAYS 2
35: DEPTH D_TEST
34: ; 5. Translucent terrain. The mesher adds back faces where water shows from inside.
    COUNT w24, FP_NTDRAWS, FP_TDRAWS
    cbz w24, 5f
    ldr x23, [x19, #FP_TDRAWS]
    PIPE_OR P_TRANS, 1
    CULL 2
    ldr x3, [sp, #F_TRA_ORIGINS]
    bl Ldraws
    CULL 0
5:  ; 6. See-through particles, then clouds, as gfx.rs has them: both write depth. They come behind the water that is
    ; there: its depth now, since its own faces are not sorted
    ldr w9, [sp, #F_NGLASS]
    ldr w10, [sp, #F_NCLOUD]
    orr w9, w9, w10
    cbz w9, 90f
    DEPTH D_WRITE
    COUNT w24, FP_NTDRAWS, FP_TDRAWS
    cbz w24, 52f
    ldr x23, [x19, #FP_TDRAWS]
    PIPE P_VEIL
    CULL 2
    ldr x3, [sp, #F_TRA_ORIGINS]
    bl Ldraws
    CULL 0
52: ldr w1, [sp, #F_NGLASS]
    cbz w1, 53f
    ldr x0, [sp, #F_PARTAT]
    ldr w9, [sp, #F_NPART]
    add x0, x0, x9, lsl #6
    bl Lparts
53: ldr w9, [sp, #F_NCLOUD]
    cbz w9, 9f
    bl Lclouds
9:  DEPTH D_TEST
.macro WEATHER done
    ldr w1, [sp, #F_NWX]
    cbz w1, \done
    PIPE_OR P_WEATHER, 9
    DEPTH D_TEST
    mov x0, x20
    ldr x2, [x28, #G_WEATHER]
    mov x3, #6
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    ldr x2, [x28, #G_WEATHER+8]
    mov x3, #7
    MSG "setFragmentTexture:atIndex:"
    ldr x0, [sp, #F_WXAT]
    ldr w1, [sp, #F_NWX]
    bl Lquads
.endm
90: WEATHER 92f                     ; rain and snow, over water and clouds
92: bl Lborder
    mov x0, x20                     ; wormhole.s: the finished world, bent around its mouth, into the frame's own target
    mov x1, x19
    mov x2, x22
    GOT x16, _wh_compose
    blr x16
    cbz x0, 93f
    mov x20, x0
    bl Lentpass
    RAYS 2
    DEPTH D_TEST                    ; the depth is such that only what is before the mouth is drawn: water, glass and rain
    COUNT w24, FP_NTDRAWS, FP_TDRAWS
    cbz w24, 89f
    ldr x23, [x19, #FP_TDRAWS]
    PIPE_OR P_TRANS, 1
    CULL 2
    ldr x3, [sp, #F_TRA_ORIGINS]
    bl Ldraws
    CULL 0
89: WEATHER 93f
93: ADR x9, _hr_on                  ; rthw.s: the world is done. What follows is drawn at the full size
    ldr w9, [x9]
    cbz w9, 97f
    mov x0, x20
    mov x1, x22
    ldr x2, [x28, #G_PASS]
    ldr x3, [x28, #G_CATT]
    GOT x16, _hr_finish
    blr x16
    mov x20, x0
    bl Lentpass
97:
    ldr w9, [sp, #F_NTAG]           ; names, over all of the world
    cbz w9, 91f
    PIPE_OR P_ENTITY, 7
    DEPTH D_OFF
    ldr w9, [sp, #F_NENT]
    ldr w10, [sp, #F_NFLAT]
    add w9, w9, w10
    mov x0, #UNIFORM_BYTES
    add x0, x0, x9, lsl #7
    ldr w1, [sp, #F_NTAG]
    bl Lquads
91: ; 7. The hands in first person
    ldr w9, [sp, #F_NHAND]
    cbz w9, 95f
    PIPE_OR P_ENTITY, 7
    DEPTH D_WRITE
    MOV64 x9, 0x3feccccccccccccd    ; 0.9
    fmov d0, x9
    ldr x3, [sp, #F_HANDAT]
    bl Lhandview
    ldr x0, [sp, #F_HANDAT]
    add x0, x0, #UNIFORM_BYTES
    ldr w1, [sp, #F_NHAND]
    bl Lquads
    movi d0, #0
    mov x3, #0
    bl Lhandview
95: ldr x9, [x28, #G_GB]            ; the outline of what glows, over the hands too
    cbz x9, 96f
    PIPE_OR P_BLIT, 8
    DEPTH D_OFF
    mov x0, x20
    ldr x2, [x28, #G_GB]
    bl Lwhole
96: ADR x9, _mend_calm              ; and from there to here
    ldr w9, [x9]
    cbz w9, 961f
    mov x0, x20
    mov x1, x22
    ldr x2, [x28, #G_PASS]
    ldr x3, [x28, #G_CATT]
    GOT x16, _mend_end
    blr x16
    mov x20, x0
    bl Lentpass
961: ; 8. The title's panorama
    ADR x23, _gfx_back
    ldr w9, [x23, #GB_PANO]
    ldr x2, [x28, #G_CUBE]
    cbz w9, 94f
    cbz x2, 94f
    mov x0, x20
    mov x3, #8
    MSG "setFragmentTexture:atIndex:"
    PIPE P_PANO
    DEPTH D_OFF
    mov x0, x20
    add x2, x23, #GB_YAW
    mov x3, #16
    mov x4, #2
    MSG "setVertexBytes:length:atIndex:"
    TRIS 0, 3
94: ; 9. What of the HUD lies behind the menu, the blur, the rest
    mov w24, #0
    ldr w9, [sp, #F_BLUR]
    cbz w9, 98f
    ldr w9, [sp, #F_BLURAT]
    str w9, [sp, #F_NHUD+4]
    cbnz w9, 971f
97: ldr x0, [sp, #F_TARGET]
    ldr w1, [sp, #F_BLUR]
    bl Lblur
    mov x20, x0
    str wzr, [sp, #F_BLUR]
    ldr w24, [sp, #F_BLURAT]
98: ldr w9, [sp, #F_NHUD]
    subs w9, w9, w24
    b.ls 6f
    str w9, [sp, #F_NHUD+4]
971:
    PIPE P_HUD
    DEPTH D_OFF
    mov x0, x20
    ldr x2, [x28, #G_FONT]
    mov x3, #1
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    ldr x2, [x28, #G_GUI]
    mov x3, #2
    MSG "setFragmentTexture:atIndex:"
    mov w9, #4*HV_SIZE
    ldr x0, [sp, #F_HUD]
    umaddl x0, w24, w9, x0
    ldr w1, [sp, #F_NHUD+4]
    bl Lquads
    ldr w9, [sp, #F_BLUR]
    cbnz w9, 97b
6:  mov x0, x20
    MSG "endEncoding"
    cbz x26, 7f
    bl Lwindow_finish
    ldr x0, [x28, #G_CATT]          ; do not hold on to the drawable
    mov x2, #0
    MSG "setTexture:"
7:  mov x0, x22
    MSG "commit"
    ADR x9, _gfx_submits
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldr x10, [x28, #G_DW]
    ADR x9, _gfx_pixels
    str x10, [x9]
    ldr x9, [x28, #G_SLOT]
    str x9, [x28, #G_LAST]
    mov w10, #1
    str w10, [x28, #G_HAVE]
    add x9, x9, #1
    cmp x9, #NUM_SLOTS
    csel x9, x9, xzr, lo
    str x9, [x28, #G_SLOT]
    mov w19, #0
    b 9f
Lframe_skip:
    mov w19, #1
9:  ldr x0, [sp, #F_POOL]
    bl _objc_autoreleasePoolPop
    mov w0, w19
    LEAVE
Lframe_panic:
    mov x0, x9
    bl _rt_panic

; ---- capture ----

; _gfx_capture(path) -> 0, or -1 when there is no offscreen frame or the file cannot be written
FN _gfx_capture
    ENTER 64
    ADR x28, gfx
    mov x19, x0
    mov w20, #-1
    ldr w9, [x28, #G_HAVE]
    ldr x10, [x28, #G_LAYER]
    cbz w9, 9f
    cbnz x10, 9f
    bl _objc_autoreleasePoolPush
    str x0, [sp, #48]
    ldr x9, [x28, #G_LAST]
    add x10, x28, #G_SLOTS
    add x10, x10, x9, lsl #5
    ldr x0, [x10, #SL_CMD]
    cbz x0, 1f
    MSG "waitUntilCompleted"
1:  ldp w21, w22, [x28, #G_W]
    lsl x23, x21, #2                ; bytes per row
    mul x24, x23, x22
    add x0, x24, #54
    bl _rt_alloc
    mov x25, x0
    ; BMP header: 54 bytes, 32 bits per pixel, negative height = top row first
    mov w9, #0x4d42
    strh w9, [x25]
    add w9, w24, #54
    str w9, [x25, #2]
    mov w9, #54
    str w9, [x25, #10]
    mov w9, #40
    str w9, [x25, #14]
    str w21, [x25, #18]
    neg w9, w22
    str w9, [x25, #22]
    mov w9, #1
    movk w9, #32, lsl #16
    str w9, [x25, #26]
    str w24, [x25, #34]
    stp xzr, xzr, [sp]
    stp xzr, x21, [sp, #16]
    mov x9, #1
    stp x22, x9, [sp, #32]
    ldr x0, [x28, #G_COLOR]
    add x2, x25, #54
    mov x3, x23
    mov x4, sp
    mov x5, #0
    MSG "getBytes:bytesPerRow:fromRegion:mipmapLevel:"
    mov x0, x19
    mov x1, x25
    add x2, x24, #54
    bl _rt_write_file
    mov w20, w0
    mov x0, x25
    bl _rt_free
    ldr x0, [sp, #48]
    bl _objc_autoreleasePoolPop
9:  mov w0, w20
    LEAVE

; _gfx_new_queue() -> x0 the queue the next frames go to, or NULL: it is the old one still; x1 the window's layer or NULL. Frames on their
; way hold theirs
FN _gfx_new_queue
    ENTER
    ADR x28, gfx
    ldr x0, [x28, #G_DEV]
    MSG "newCommandQueue"
    cbz x0, 1f
    ldr x9, [x28, #G_QUEUE]
    str x0, [x28, #G_QUEUE]
    mov x19, x0
    mov x0, x9
    bl _objc_release
    mov x0, x19
1:  ldr x1, [x28, #G_LAYER]
    LEAVE

; _gfx_drain(): waits for all frames that are on their way
FN _gfx_drain
    ENTER
    ADR x19, gfx
    add x19, x19, #G_SLOTS
    mov w20, #3                     ; NUM_SLOTS
1:  ldr x0, [x19, #SL_CMD]
    cbz x0, 2f
    MSG "waitUntilCompleted"
2:  add x19, x19, #32
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; ---- without rthw.s and rtmend.s ----
.comm _mend_calm,4,2
.globl _mend_look, _mend_begin, _mend_end
.weak_definition _mend_look
.weak_definition _mend_begin
.weak_definition _mend_end
.p2align 2
_mend_look:
_mend_begin:
_mend_end:
    ret
.comm _hr_live,4,2
.comm _hr_on,4,2
.comm _hr_self,4,2
.comm _hr_gen,4,2
.comm _gfx_world_format,4,2
.globl _hr_side, _hr_airs, _hr_exchange, _hr_init, _hr_begin, _hr_prepass, _hr_open, _hr_light, _hr_bind, _hr_free, _hr_sky, _hr_finish, _hr_pass
.weak_definition _hr_init
.weak_definition _hr_side
.weak_definition _hr_airs
.weak_definition _hr_exchange
.weak_definition _hr_begin
.weak_definition _hr_prepass
.weak_definition _hr_open
.weak_definition _hr_light
.weak_definition _hr_bind
.weak_definition _hr_free
.weak_definition _hr_sky
.weak_definition _hr_finish
.weak_definition _hr_pass
.p2align 2
    .long 0
_hr_init:
_hr_side:
_hr_airs:
_hr_exchange:
_hr_begin:
_hr_prepass:
_hr_open:
_hr_light:
_hr_bind:
_hr_sky:
_hr_finish:
_hr_pass:
    ret
_hr_free:
    b _objc_release

; ---- for wormhole.s, which draws terrain of another level into a cube map ----
; Without it: no picture before the frame's, none in it, none after it
.globl _wh_prepass, _wh_draw, _wh_compose
.weak_definition _wh_prepass
.weak_definition _wh_draw
.weak_definition _wh_compose
.p2align 2
_wh_prepass:
    ret
.p2align 2
_wh_draw:
    mov x0, #0
    ret
.p2align 2
_wh_compose:
    mov x0, #0
    ret
; _gfx_pass(x0 out u64[4]): the frame's pass, its colour and its depth attachment, the depth texture. -> w0, w1 its size. Leaf. Whoever puts
; other textures in puts the old ones back
FN _gfx_pass
    ADR x9, _hr_on                  ; with rays that of the world, which is not the frame's (rthw.s)
    ldr w9, [x9]
    cbz w9, 1f
    GOT x16, _hr_pass
    br x16
1:  ADR x9, gfx
    ldr x10, [x9, #G_PASS]
    ldp x11, x12, [x9, #G_CATT]
    ldr x13, [x9, #G_DEPTH]
    stp x10, x11, [x0]
    stp x12, x13, [x0, #16]
    ldp w0, w1, [x9, #G_DW]
    ret
; _gfx_handles(x0 out u64[2]): the device, the depth state that tests and writes. Leaf
FN _gfx_handles
    ADR x9, gfx
    ldr x10, [x9, #G_DEV]
    ldr x11, [x9, #G_DEPTHS+D_WRITE*8]
    stp x10, x11, [x0]
    ret
; _gfx_terrain(x0 render encoder, x1 uniforms, UNIFORM_BYTES, x2 DR[], w3 how many, x4 SK* or 0, x5 DR[], w6 how many, x7 CD* or 0): opaque and
; cutout terrain, the sky, the second list's translucent terrain and the clouds into another picture of the frame's formats, seen in a mirror: a face of a cube
; map is left-handed, so what is counter-clockwise comes out clockwise
; _gfx_more_fn: 0, or fn(x0 encoder), called between the opaque terrain and the sky, with depth writes and culling of the backs on
.zerofill __DATA,__common,_gfx_more_fn,8,3
.globl _gfx_more_fn
FN _gfx_terrain
    ENTER 512
.if FP_CLOUD != FP_SKY + 8 || FP_CLOUD + 8 > 512
    .error "FP_SKY"
.endif
    mov x20, x0
    mov x21, x1
    mov x24, x2
    mov w25, w3
    stp x4, x7, [sp, #FP_SKY]       ; FP_CLOUD: all that Lsky and Lclouds want of a frame
    mov x19, sp
    mov x26, x5
    mov w22, w6
    ADR x28, gfx
    mov x27, #0                     ; no dynamic buffer: the uniforms are bytes
    bl Lentpass
    mov x0, x20
    mov x2, #0                      ; clockwise
    MSG "setFrontFacingWinding:"
    RAYS 2                          ; the light of the side that _hr_side has put in place
    PIPE_OR P_TERRAIN, 10
    DEPTH D_WRITE
    CULL 2
    bl Lcuts
    mov x0, x20
    mov x2, x21
    mov x3, #UNIFORM_BYTES
    mov x4, #1
    MSG "setVertexBytes:length:atIndex:"
    mov x0, x20
    mov x2, x21
    mov x3, #UNIFORM_BYTES
    mov x4, #1
    MSG "setFragmentBytes:length:atIndex:"
    bl Lterrain_draws
    adrp x9, _gfx_more_fn@PAGE      ; what else is solid and far away (wormhole.s)
    ldr x9, [x9, _gfx_more_fn@PAGEOFF]
    cbz x9, 1f
    mov x0, x20
    blr x9
1:  CULL 0
    bl Lsky
    cbz w22, 2f
    PIPE_OR P_TRANS, 11
    DEPTH D_TEST
    CULL 2
    mov x24, x26
    mov w25, w22
    bl Lterrain_draws
2:  ldr x9, [sp, #FP_CLOUD]
    cbz x9, 9f
    ldr w9, [x9, #CD_NQUADS]
    cbz w9, 9f
    bl Lclouds
9:  LEAVE
Lterrain_draws:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  cbz w25, 9f
    mov x0, x20
    ldr x2, [x24, #DR_BUF]
    mov x3, #0
    mov x4, #0
    MSG "setVertexBuffer:offset:atIndex:"
    ldr q0, [x24]
    str q0, [sp, #-16]!
    mov x0, x20
    mov x2, sp
    mov x3, #16
    mov x4, #2
    MSG "setVertexBytes:length:atIndex:"
    add sp, sp, #16
    ldr w9, [x24, #DR_QUADS]
    DRAW_QUADS w9
    add x24, x24, #DR_SIZE
    sub w25, w25, #1
    b 1b
9:  ldp x29, x30, [sp], #16
    ret
