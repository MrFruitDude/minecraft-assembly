; Vanilla's GUI drawing: one run-time atlas for sprites, container pictures, font sheets and item
; textures, the quad emitter every picture goes through, widgets, tooltips and item icons.
;
; Coordinates are GUI pixels (integers unless a name says otherwise), scaled to drawable pixels when a
; quad is written. Colors are 0xAABBGGRR like HV_COLOR. All of it is main thread only.
;
; A picture is named by its path under assets/minecraft/textures without ".png". It is read from the
; player's jar the first time it is drawn and stays in memory only; a missing one draws nothing.
; Rules: crates/horizon-client-render/src/{ui.rs,hud.rs} of reference/horizon.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "needle.inc"

.set HL_GUI, 0x40000                ; asked for in docs/PARITY-gui.md: u,v are atlas texels
.set HL_INVERT, 0x80000             ; with HL_GUI: vanilla's crosshair blend
.set HL_GLINT, 0x100000             ; with HL_GUI: the enchantment glint over that texel, see glint_word

.set AT_SIZE, 2048                  ; atlas width, and its height to begin with
.set AT_HMAX, 16384                 ; it grows this far down, for the large pictures of resource packs
.set MAX_KEEP, 256                  ; lists.s has 128, packui.s 48
.set MAX_TEX, 4096                  ; pictures; the hash table has twice as many places
.set MAX_DIRTY, 64

; SR: a picture in the atlas. W 0 = not there
.set SR_X, 0                        ; u16 texels
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.set SR_TYPE, 8                     ; u8 0 stretch, 1 nine slice, 2 tile
.set SR_INNER, 9                    ; u8 1 = stretch_inner
.set SR_SW, 10                      ; u16 size its mcmeta names
.set SR_SH, 12
.set SR_L, 14                       ; u8 borders
.set SR_T, 15
.set SR_R, 16
.set SR_B, 17
.set SR_LW, 18                      ; u16 the size it has for whoever draws parts of it: the game's own picture's, or what
.set SR_LH, 20                      ;     its mcmeta names. A resource pack's may have more texels. 0 = as SR_W, SR_H
.set SR_HASH, 24                    ; u64
.set SR_SIZE, 32

; GU: drawing state, exported as _gui. Saved by _gui_push: GU_M .. GU_CLIP_END
.set GU_NEXT, 0                     ; HV* to write next
.set GU_END, 8
.set GU_BASE, 16
.set GU_LOST, 24                    ; u32 quads that did not fit
.set GU_SCALE, 28                   ; f32 drawable pixels per GUI pixel
.set GU_W, 32                       ; i32 GUI size
.set GU_H, 36
.set GU_MX, 40                      ; i32 mouse in GUI pixels
.set GU_MY, 44
.set GU_NOW, 48                     ; u64 ns
.set GU_DEPTH, 56                   ; u32 pushes
.set GU_M, 64                       ; f32 a b c d tx ty: x' = a x + c y + tx, y' = b x + d y + ty
.set GU_ALPHA, 88                   ; f32
.set GU_TURNED, 92                  ; u32 1 when b or c is not 0: no clipping
.set GU_CLIP, 96                    ; f32 x0 y0 x1 y1 after the transform
.set GU_SAVED, 48                   ; bytes _gui_push keeps, from GU_M
.set GU_STACK, 112
.set MAX_PUSH, 16
.set GU_SIZE, GU_STACK + MAX_PUSH*GU_SAVED

; QV: a corner of an item quad before the pose: model space 0..16, 4 per quad
.set QV_X, 0
.set QV_Y, 4
.set QV_Z, 8
.set QV_U, 12                       ; texels
.set QV_V, 16
.set QV_COLOR, 20                   ; tint, 0xAABBGGRR
.set QV_LAYER, 24                   ; as HV_LAYER
.set QV_SIZE, 32
; GT: item transform and light of the stand-in icons
.set GT_ROT, 0                      ; f32[3] degrees
.set GT_TRANS, 12                   ; f32[3] in 1/16
.set GT_SCALE, 24                   ; f32[3]
.set GT_FRONT, 36                   ; u32 1 = gui_light front
.set GT_SIZE, 48
.set MAX_QV, 1024                   ; quads of one item or of the figure

; model.s's records, docs/PARITY-model.md
.ifndef QD_SIZE
.set QD_POS, 0
.set QD_UV, 48
.set QD_TILE, 80
.set QD_FACE, 83
.set QD_TINT, 84
.set QD_LAYER, 87
.set QD_SIZE, 96
.set TI_NAME, 0
.set TI_W, 20
.set TI_H, 22
.set IL_QUADS, 0
.set IL_COUNT, 8
.set IL_KIND, 12
.set IL_MAT, 16
.set IL_TINTS, 80
.set IL_LIGHT, 112
.set IL_SPECIAL, 128
.set IL_SPARG, 136
.set IL_SPARG2, 144
.set IL_SIZE, 160
.set IQ_FLAGS, 0
.set IQ_CHARGE, 4
.set IQ_PULL, 8
.set IQ_USETICKS, 12
.set IQ_USECYCLE, 16
.set IQ_COMPASS, 20
.set IQ_TRIM, 32
.set IQ_COLOR, 48
.set IQ_DAMAGE, 60
.set IQ_COUNT, 64
.set IQ_FULLNESS, 68                ; f32 of a bundle
.set IQ_SELITEM, 52
.set IQ_SIZE, 96
.endif

.globl _gui
.zerofill __DATA,__bss,_gui,GU_SIZE,4
.zerofill __DATA,__bss,at_pixels,8,3        ; RGBA8, AT_SIZE by AT_HMAX: only what is used costs memory
.zerofill __DATA,__bss,fit_side,4,2         ; load_tex: the longest side it may have, 0 = AT_SIZE. FIT_EXACT: this square
.set FIT_EXACT, 0x10000
.zerofill __DATA,__bss,at_nkept,4,2
.zerofill __DATA,__bss,at_kept,MAX_KEEP*8,3 ; SR* of _gui_keep
.section __DATA,__data
.p2align 2
at_h: .long AT_SIZE                 ; height now
.text
.zerofill __DATA,__bss,at_sent,4,2          ; 1 once the renderer has the whole atlas
.zerofill __DATA,__bss,at_used,AT_SIZE/8*2,3        ; u16 per column of 8 texels
.zerofill __DATA,__bss,at_ndirty,4,2
.zerofill __DATA,__bss,at_dirty,MAX_DIRTY*8,3       ; u16 x y w h
.zerofill __DATA,__bss,tex_n,4,2
.zerofill __DATA,__bss,tex_recs,MAX_TEX*SR_SIZE,4
.zerofill __DATA,__bss,tex_hash,MAX_TEX*2*4,3       ; u32 record + 1
.zerofill __DATA,__bss,tex_ptrs,1024*16,4           ; string pointer, SR*
.zerofill __DATA,__bss,tex_none,SR_SIZE,4
.zerofill __DATA,__bss,tr_ptrs,1024*16,4            ; key pointer, value
.zerofill __DATA,__bss,lang_tab,16384*16,4          ; key, value
.zerofill __DATA,__bss,lang_state,4,2               ; 0 not read, 1 read, 2 not there
.zerofill __DATA,__bss,path_buf,512,4

; ---------------------------------------------------------------- functions other modules replace

; In a section of their own: a call inside one section would be bound at once, and the first symbol of a
; section stands for all of it, so something else has to come first.
.macro WEAK name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
.endm
.section __TEXT,__fallback,regular,pure_instructions
gui_weak:
    nop
WEAK _gfx_set_gui
    ret
WEAK _rp_active
    mov w0, #0
    ret
WEAK _rp_jar_size
    mov w0, #0
    ret
WEAK _gfx_gui_rect
    ret
WEAK _gfx_share_gui                  ; without gfx.s: _gfx_set_gui is asked
    mov w0, #-1
    ret
WEAK _gfx_set_cube
    ret
WEAK _lang_get
    mov x0, #0
    ret
WEAK _model_item
    mov w0, #0
    ret
WEAK _model_tile_info
    mov x0, #0
    ret
WEAK _model_tiles
    stp xzr, xzr, [x0]
    ret
WEAK _model_tile_rgba
    ret
WEAK _model_tile_side
    cmp w0, #2
    mov w0, #16
    mov w9, #64
    csel w0, w9, w0, eq
    ret
WEAK _item_comp_get
    mov w0, #0
    ret
WEAK _bdl_is                         ; without bundle.s there are none
    mov w0, #0
    ret
WEAK _bdl_item
    mov w0, #0
    ret
WEAK _bdl_bar
    mov w0, #0
    ret
WEAK _item_enchanted
    mov w0, #0
    ret
WEAK _nbtr_get
    mov w0, #0
    ret
WEAK _nbtr_int
    mov x0, #0
    ret
WEAK _nbtr_str
    mov w0, #-1
    ret
WEAK _nbtr_iter
    ret
WEAK _nbtr_next
    mov w0, #0
    ret
WEAK _pack_sec
    mov x0, #0
    ret
WEAK _reg_find
    mov w0, #-1
    ret
WEAK _eff_find
    mov w0, #-1
    ret
WEAK _item_rec
    mov x0, #0
    ret
WEAK _pack_str
    mov x0, #0
    ret
.text

; ---------------------------------------------------------------- frame

; _gui_open() -> 0, or -1 when the jar has no GUI pictures. Safe to call again.
FN _gui_open
    ENTER 0
    ADR x19, at_pixels
    ldr x0, [x19]
    cbnz x0, 1f
    mov w3, #0x1002                 ; private, no file
    bl at_map
    cmn x0, #1
    b.eq 1f
    str x0, [x19]
    bl at_first
1:  CSTR x0, "gui/sprites/widget/button"
    bl _gui_tex
    ldrh w9, [x0, #SR_W]
    cmp w9, #0
    csetm w0, eq
    LEAVE

; at_map(x0 where, w3 flags) -> empty pixels, or -1
at_map:
    mov w1, #AT_SIZE*AT_HMAX*4
    mov w2, #3                      ; read, write
    mov w4, #-1
    mov x5, #0
    b _mmap

; at_first(): the pictures that need their place. The shader looks for the glint at texel 0, 0, 128 by 128, and what lies
; over the whole screen has to begin above line 2048 (cover in world.metal)
at_first:
    ENTER 0
    ADR x19, fit_side
    MOV32 w9, (FIT_EXACT+128)
    str w9, [x19]
    CSTR x0, "misc/enchanted_glint_item"
    bl _gui_tex
    str wzr, [x19]
    bl _rp_active
    cbz w0, 9f
    mov w9, #512
    str w9, [x19]
    CSTR x0, "misc/vignette"
    bl _gui_tex
    CSTR x0, "misc/pumpkinblur"
    bl _gui_tex
    CSTR x0, "misc/powder_snow_outline"
    bl _gui_tex
    CSTR x0, "misc/nausea"
    bl _gui_tex
    CSTR x0, "misc/underwater"
    bl _gui_tex
    str wzr, [x19]
9:  LEAVE

; _gui_reload(): other resource packs: every picture is read again when it is drawn the next time, those of _gui_keep come
; along. SR* from before are void. Main thread, between two frames, after the models
FN _gui_reload
    ENTER 0
    ADR x19, at_pixels
    ldr x19, [x19]
    cbz x19, 9f                     ; nothing was read yet
    ; what is kept, one behind the other
    ADR x20, at_kept
    ADR x21, at_nkept
    ldr w21, [x21]
    mov x22, #0
    mov x23, #0
1:  cmp w23, w21
    b.hs 2f
    ldr x9, [x20, x23, lsl #3]
    ldrh w10, [x9, #SR_W]
    ldrh w11, [x9, #SR_H]
    umaddl x22, w10, w11, x22
    add w23, w23, #1
    b 1b
2:  lsl x0, x22, #2
    add x0, x0, #16
    bl _rt_alloc
    mov x22, x0
    mov x24, x0
    mov x23, #0
3:  cmp w23, w21
    b.hs 4f
    ldr x0, [x20, x23, lsl #3]
    mov x1, x24
    mov w2, #0
    bl kept_rows
    mov x24, x0
    add w23, w23, #1
    b 3b
4:  mov x0, x19
    mov w3, #0x1012                 ; the same place, empty: the memory goes back
    bl at_map
    ADR x9, at_h
    mov w10, #AT_SIZE
    str w10, [x9]
    ADR x9, at_sent
    str wzr, [x9]
    ADR x9, at_ndirty
    str wzr, [x9]
    ADR x0, at_used
    mov x1, #AT_SIZE/8*2
    bl _bzero
    ADR x9, tex_n
    ldr w10, [x9]
    str wzr, [x9]
    ADR x0, tex_recs
    lsl x1, x10, #5
    bl _bzero
    ADR x0, tex_hash
    mov x1, #MAX_TEX*2*4
    bl _bzero
    ADR x0, tex_ptrs
    mov x1, #1024*16
    bl _bzero
    ADR x0, tile_sr
    MOV32 x1, (3*16384*4)
    bl _bzero
    ADR x0, ic_tab
    mov x1, #4096*64                ; MAX_IC*IC_SIZE
    bl _bzero
    ADR x23, tile_all
    mov w24, #3
5:  ldr x0, [x23]
    str xzr, [x23], #8
    bl _rt_free
    subs w24, w24, #1
    b.ne 5b
    bl at_first
    ; what was kept gets a place again
    mov x24, x22
    mov x23, #0
6:  cmp w23, w21
    b.hs 8f
    ldr x25, [x20, x23, lsl #3]
    ldrh w0, [x25, #SR_W]
    ldrh w1, [x25, #SR_H]
    mul w26, w0, w1
    cbz w26, 7f
    mov x2, x25
    bl _gui_blank
    cbnz x0, 61f
    strh wzr, [x25, #SR_W]          ; no room: not drawn
    b 7f
61: mov x0, x25
    mov x1, x24
    mov w2, #1
    bl kept_rows
    mov x0, x25
    bl _gui_touch
7:  add x24, x24, w26, uxtw #2
    add w23, w23, #1
    b 6b
8:  mov x0, x22
    bl _rt_free
9:  LEAVE

; kept_rows(x0 SR*, x1 pixels without gaps, w2 1 = into the atlas) -> x0 behind the pixels
kept_rows:
    ENTER 0
    mov x19, x1
    mov w20, w2
    ldrh w21, [x0, #SR_W]
    ldrh w22, [x0, #SR_H]
    bl _gui_at
    mov x23, x0
1:  cbz w22, 9f
    cmp w20, #0
    csel x0, x23, x19, ne
    csel x1, x19, x23, ne
    lsl w2, w21, #2
    bl _memcpy
    add x23, x23, #AT_SIZE*4
    add x19, x19, w21, uxtw #2
    sub w22, w22, #1
    b 1b
9:  mov x0, x19
    LEAVE

; _gui_keep(SR*) -> w0 1, or 0 when MAX_KEEP others are kept: this picture of _gui_blank comes along when the packs change.
; Its SR has another place then, so ask _gui_at where to write. Twice for the same SR is once
FN _gui_keep
    ADR x9, at_nkept
    ldr w10, [x9]
    ADR x11, at_kept
    mov w12, w10
1:  cbz w12, 2f
    ldr x13, [x11], #8
    sub w12, w12, #1
    cmp x13, x0
    b.ne 1b
    b 3f
2:  cmp w10, #MAX_KEEP
    b.hs 4f
    str x0, [x11]
    add w10, w10, #1
    str w10, [x9]
3:  mov w0, #1
    ret
4:  CSTR x0, "gui: too many pictures to keep\n"
    stp x29, x30, [sp, #-16]!
    bl _rt_log
    ldp x29, x30, [sp], #16
    mov w0, #0
    ret

; _gui_pixels() -> the atlas, RGBA8, 2048 wide
FN _gui_pixels
    ADR x0, at_pixels
    ldr x0, [x0]
    ret

; _gui_scale(w0 px width, w1 px height, w2 setting (0 auto), w3 unicode font) -> w0 scale.
; horizon-client-input/src/window.rs calculate_scale
FN _gui_scale
    mov w4, #1
    mov w7, #320
    mov w8, #240
1:  cmp w4, w2
    b.eq 2f
    cmp w4, w0
    b.ge 2f
    cmp w4, w1
    b.ge 2f
    add w5, w4, #1
    sdiv w6, w0, w5
    cmp w6, w7
    b.lt 2f
    sdiv w6, w1, w5
    cmp w6, w8
    b.lt 2f
    mov w4, w5
    b 1b
2:  cbz w3, 3f
    and w5, w4, #1
    add w4, w4, w5
3:  mov w0, w4
    ret

; _gui_begin(HV *out, w1 cap quads, w2 px width, w3 px height, w4 scale, w5 mouse x px, w6 mouse y px,
;            x7 now ns)
FN _gui_begin
    ADR x9, _gui
    str x0, [x9, #GU_NEXT]
    str x0, [x9, #GU_BASE]
    mov w10, #4*HV_SIZE
    umaddl x10, w1, w10, x0
    str x10, [x9, #GU_END]
    str wzr, [x9, #GU_LOST]
    cmp w4, #1
    csinc w4, w4, wzr, ge
    scvtf s0, w4
    str s0, [x9, #GU_SCALE]
    sub w10, w4, #1                 ; the GUI size rounds up
    add w2, w2, w10
    add w3, w3, w10
    udiv w2, w2, w4
    udiv w3, w3, w4
    stp w2, w3, [x9, #GU_W]
    sdiv w5, w5, w4
    sdiv w6, w6, w4
    stp w5, w6, [x9, #GU_MX]
    str x7, [x9, #GU_NOW]
    str wzr, [x9, #GU_DEPTH]
    fmov s0, #1.0
    movi d1, #0
    stp s0, s1, [x9, #GU_M]
    stp s1, s0, [x9, #GU_M+8]
    stp s1, s1, [x9, #GU_M+16]
    str s0, [x9, #GU_ALPHA]
    str wzr, [x9, #GU_TURNED]
    scvtf s2, w2
    scvtf s3, w3
    stp s1, s1, [x9, #GU_CLIP]
    stp s2, s3, [x9, #GU_CLIP+8]
    ret

; _gui_end() -> w0 quads. Sends pictures read since the last frame to the renderer.
FN _gui_end
    stp x29, x30, [sp, #-16]!
    bl _gui_upload
    ADR x9, _gui
    ldr x0, [x9, #GU_NEXT]
    ldr x1, [x9, #GU_BASE]
    sub x0, x0, x1
    mov w1, #4*HV_SIZE
    udiv x0, x0, x1
    ldp x29, x30, [sp], #16
    ret

; _gui_upload(): the whole atlas once, then only what changed
FN _gui_upload
    ENTER 0
    ADR x19, at_pixels
    ldr x19, [x19]
    cbz x19, 9f
    ADR x20, at_ndirty
    ldr w21, [x20]
    cbz w21, 9f
    ADR x22, at_sent
    ldr w9, [x22]
    cbz w9, 1f
    cmp w21, #MAX_DIRTY
    b.ls 2f
1:  mov w9, #1
    str w9, [x22]
    mov x0, x19
    mov w1, #AT_SIZE
    ADR x2, at_h
    ldr w2, [x2]
    bl _gfx_share_gui
    cbz w0, 4f
    mov x0, x19
    mov w1, #AT_SIZE
    ADR x2, at_h
    ldr w2, [x2]
    bl _gfx_set_gui
    b 4f
2:  ADR x23, at_dirty
3:  ldrh w1, [x23]
    ldrh w2, [x23, #2]
    ldrh w3, [x23, #4]
    ldrh w4, [x23, #6]
    mov x0, x19
    bl _gfx_gui_rect
    add x23, x23, #8
    subs w21, w21, #1
    b.ne 3b
4:  str wzr, [x20]
9:  LEAVE

; ---------------------------------------------------------------- transform, clip, alpha

; _gui_push() / _gui_pop(): transform, alpha and clip
FN _gui_push
    ADR x9, _gui
    ldr w10, [x9, #GU_DEPTH]
    cmp w10, #MAX_PUSH
    b.hs 1f
    mov w11, #GU_SAVED
    umaddl x11, w10, w11, x9
    ldp q0, q1, [x9, #GU_M]
    ldr q2, [x9, #GU_M+32]
    add x11, x11, #GU_STACK
    stp q0, q1, [x11]
    str q2, [x11, #32]
    add w10, w10, #1
    str w10, [x9, #GU_DEPTH]
    ret
1:  CSTR x0, "gui: too many pushes"
    bl _rt_panic
FN _gui_pop
    ADR x9, _gui
    ldr w10, [x9, #GU_DEPTH]
    cbz w10, 1f
    sub w10, w10, #1
    str w10, [x9, #GU_DEPTH]
    mov w11, #GU_SAVED
    umaddl x11, w10, w11, x9
    add x11, x11, #GU_STACK
    ldp q0, q1, [x11]
    ldr q2, [x11, #32]
    stp q0, q1, [x9, #GU_M]
    str q2, [x9, #GU_M+32]
1:  ret

; _gui_move(s0 x, s1 y): translate, in the current space
FN _gui_move
    ADR x9, _gui
    ldp s2, s3, [x9, #GU_M]
    ldp s4, s5, [x9, #GU_M+8]
    ldp s6, s7, [x9, #GU_M+16]
    fmadd s6, s2, s0, s6
    fmadd s6, s4, s1, s6
    fmadd s7, s3, s0, s7
    fmadd s7, s5, s1, s7
    stp s6, s7, [x9, #GU_M+16]
    ret
; _gui_stretch(s0 x, s1 y): scale
FN _gui_stretch
    ADR x9, _gui
    ldp s2, s3, [x9, #GU_M]
    ldp s4, s5, [x9, #GU_M+8]
    fmul s2, s2, s0
    fmul s3, s3, s0
    fmul s4, s4, s1
    fmul s5, s5, s1
    stp s2, s3, [x9, #GU_M]
    stp s4, s5, [x9, #GU_M+8]
    ret
; _gui_turn(s0 radians), clockwise on screen
FN _gui_turn
    stp x29, x30, [sp, #-16]!
    bl ___sincosf_stret
    ldp x29, x30, [sp], #16
    ; s0 = sin, s1 = cos. M * [cos -sin; sin cos]
    ADR x9, _gui
    ldp s2, s3, [x9, #GU_M]
    ldp s4, s5, [x9, #GU_M+8]
    fmul s6, s2, s1
    fmadd s6, s4, s0, s6
    fmul s7, s3, s1
    fmadd s7, s5, s0, s7
    fmul s16, s4, s1
    fmsub s16, s2, s0, s16
    fmul s17, s5, s1
    fmsub s17, s3, s0, s17
    stp s6, s7, [x9, #GU_M]
    stp s16, s17, [x9, #GU_M+8]
    mov w10, #1
    str w10, [x9, #GU_TURNED]
    ret
; _gui_fade(s0): multiplies the alpha of what follows
FN _gui_fade
    ADR x9, _gui
    ldr s1, [x9, #GU_ALPHA]
    fmul s0, s0, s1
    str s0, [x9, #GU_ALPHA]
    ret
; _gui_clip(w0 x, w1 y, w2 w, w3 h): narrows the clip rectangle
FN _gui_clip
    ADR x9, _gui
    add w2, w2, w0
    add w3, w3, w1
    scvtf s0, w0
    scvtf s1, w1
    scvtf s2, w2
    scvtf s3, w3
    ldp s4, s5, [x9, #GU_M]
    ldp s5, s6, [x9, #GU_M+12]      ; d, tx
    ldr s7, [x9, #GU_M+20]
    fmadd s0, s0, s4, s6
    fmadd s2, s2, s4, s6
    fmadd s1, s1, s5, s7
    fmadd s3, s3, s5, s7
    ldp s4, s5, [x9, #GU_CLIP]
    ldp s6, s7, [x9, #GU_CLIP+8]
    fmax s0, s0, s4
    fmax s1, s1, s5
    fmin s2, s2, s6
    fmin s3, s3, s7
    stp s0, s1, [x9, #GU_CLIP]
    stp s2, s3, [x9, #GU_CLIP+8]
    ret

; ---------------------------------------------------------------- quads

; _gui_quad(s0 x0, s1 y0, s2 x1, s3 y1, s4 u0, s5 v0, s6 u1, s7 v1, w0 color, w1 layer)
; _gui_quad_slant: the same with s16, s17 = how far the top and bottom edges lean right.
; Leaf, keeps x2-x8. Clobbers x9-x15, v0-v7, v16-v31.
FN _gui_quad
    movi d16, #0
    movi d17, #0
FN _gui_quad_slant
    ADR x9, _gui
    ldr s18, [x9, #GU_ALPHA]
    fmov s19, #1.0
    fcmp s18, s19
    b.eq 1f
    lsr w10, w0, #24
    ucvtf s20, w10
    fmul s20, s20, s18
    fcvtnu w10, s20
    bfi w0, w10, #24, #8
1:  lsr w10, w0, #24
    cbz w10, Lquad_none
    ldr w10, [x9, #GU_TURNED]
    cbnz w10, Lquad_turned
    ldr s20, [x9, #GU_M]            ; a
    ldp s21, s22, [x9, #GU_M+12]    ; d, tx
    ldr s23, [x9, #GU_M+20]         ; ty
    fmadd s0, s0, s20, s22
    fmadd s2, s2, s20, s22
    fmadd s1, s1, s21, s23
    fmadd s3, s3, s21, s23
    fmul s16, s16, s20
    fmul s17, s17, s20
    ldp s24, s25, [x9, #GU_CLIP]
    ldp s26, s27, [x9, #GU_CLIP+8]
    ; top
    fcmp s1, s25
    b.pl 2f
    fcmp s3, s25
    b.ls Lquad_none
    fsub s28, s25, s1
    fsub s29, s3, s1
    fdiv s28, s28, s29
    fsub s29, s7, s5
    fmadd s5, s28, s29, s5
    fsub s29, s17, s16
    fmadd s16, s28, s29, s16
    fmov s1, s25
2:  fcmp s3, s27
    b.ls 3f
    fcmp s1, s27
    b.pl Lquad_none
    fsub s28, s27, s1
    fsub s29, s3, s1
    fdiv s28, s28, s29
    fsub s29, s7, s5
    fmadd s7, s28, s29, s5
    fsub s29, s17, s16
    fmadd s17, s28, s29, s16
    fmov s3, s27
3:  fcmp s2, s24                    ; wholly outside
    b.ls Lquad_none
    fcmp s0, s26
    b.pl Lquad_none
    fcmp s16, s17                   ; a slanted glyph is not cut at the sides
    b.ne 5f
    fcmp s0, s24
    b.pl 4f
    fsub s28, s24, s0
    fsub s29, s2, s0
    fdiv s28, s28, s29
    fsub s29, s6, s4
    fmadd s4, s28, s29, s4
    fmov s0, s24
4:  fcmp s2, s26
    b.ls 5f
    fsub s28, s26, s0
    fsub s29, s2, s0
    fdiv s28, s28, s29
    fsub s29, s6, s4
    fmadd s6, s28, s29, s4
    fmov s2, s26
5:  ldp x10, x11, [x9]
    cmp x10, x11
    b.hs Lquad_full
    ldr s18, [x9, #GU_SCALE]
    fadd s20, s0, s16               ; TL
    fadd s21, s0, s17               ; BL
    fadd s22, s2, s17               ; BR
    fadd s23, s2, s16               ; TR
    fmul s20, s20, s18
    fmul s21, s21, s18
    fmul s22, s22, s18
    fmul s23, s23, s18
    fmul s1, s1, s18
    fmul s3, s3, s18
Lquad_write:                        ; TL s20,s1  BL s21,s3  BR s22,s3  TR s23,s1
    stp s20, s1, [x10]
    stp s4, s5, [x10, #8]
    stp w0, w1, [x10, #16]
    stp s21, s3, [x10, #24]
    stp s4, s7, [x10, #32]
    stp w0, w1, [x10, #40]
    stp s22, s3, [x10, #48]
    stp s6, s7, [x10, #56]
    stp w0, w1, [x10, #64]
    stp s23, s1, [x10, #72]
    stp s6, s5, [x10, #80]
    stp w0, w1, [x10, #88]
    add x10, x10, #96
    str x10, [x9]
Lquad_none:
    ret
Lquad_full:
    ldr w10, [x9, #GU_LOST]
    add w10, w10, #1
    str w10, [x9, #GU_LOST]
    ret
Lquad_turned:
    ldp x10, x11, [x9]
    cmp x10, x11
    b.hs Lquad_full
    ldp s20, s21, [x9, #GU_M]       ; a b
    ldp s22, s23, [x9, #GU_M+8]     ; c d
    ldp s24, s25, [x9, #GU_M+16]    ; tx ty
    ldr s18, [x9, #GU_SCALE]
.macro CORNER x, lean, y, u, v, at
    fadd s28, \x, \lean
    fmadd s29, s20, s28, s24
    fmadd s29, s22, \y, s29
    fmadd s30, s21, s28, s25
    fmadd s30, s23, \y, s30
    fmul s29, s29, s18
    fmul s30, s30, s18
    stp s29, s30, [x10, #\at]
    stp \u, \v, [x10, #\at+8]
    stp w0, w1, [x10, #\at+16]
.endm
    CORNER s0, s16, s1, s4, s5, 0
    CORNER s0, s17, s3, s4, s7, 24
    CORNER s2, s17, s3, s6, s7, 48
    CORNER s2, s16, s1, s6, s5, 72
    add x10, x10, #96
    str x10, [x9]
    ret

; _gui_fill(w0 x, w1 y, w2 w, w3 h, w4 color)
FN _gui_fill
    scvtf s0, w0
    scvtf s1, w1
    add w2, w2, w0
    add w3, w3, w1
    scvtf s2, w2
    scvtf s3, w3
    movi v4.2s, #0
    movi v5.2s, #0
    movi v6.2s, #0
    movi v7.2s, #0
    mov w0, w4
    mov w1, #HL_SOLID
    b _gui_quad

; _gui_frame(w0 x, w1 y, w2 w, w3 h, w4 color): a 1 pixel outline
FN _gui_frame
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w3, #1
    bl _gui_fill
    mov w0, w19
    add w1, w20, w22
    sub w1, w1, #1
    mov w2, w21
    mov w3, #1
    mov w4, w23
    bl _gui_fill
    mov w0, w19
    add w1, w20, #1
    mov w2, #1
    sub w3, w22, #2
    mov w4, w23
    bl _gui_fill
    add w0, w19, w21
    sub w0, w0, #1
    add w1, w20, #1
    mov w2, #1
    sub w3, w22, #2
    mov w4, w23
    bl _gui_fill
    LEAVE

; ---------------------------------------------------------------- pictures

; _gui_tex(cstr name) -> SR*, never NULL. The string must not change: its address is remembered.
; _gui_texd(cstr name): for names built in a buffer.
FN _gui_tex
    MOV64 x9, 0x9e3779b97f4a7c15
    mul x9, x0, x9
    lsr x9, x9, #54
    ADR x10, tex_ptrs
    add x10, x10, x9, lsl #4
    ldp x11, x12, [x10]
    cmp x11, x0
    b.ne 1f
    mov x0, x12
    ret
1:  stp x29, x30, [sp, #-32]!
    stp x0, x10, [sp, #16]
    bl _gui_texd
    ldp x11, x10, [sp, #16]
    stp x11, x0, [x10]
    ldp x29, x30, [sp], #32
    ret

FN _gui_texd
    ENTER 32
    mov x19, x0
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl _rt_hash64
    mov x20, x0
    ADR x21, tex_hash
    ADR x22, tex_recs
    and w23, w20, #MAX_TEX*2-1
1:  ldr w9, [x21, w23, uxtw #2]
    cbz w9, 2f
    sub w9, w9, #1
    add x0, x22, x9, lsl #5
    ldr x10, [x0, #SR_HASH]
    cmp x10, x20
    b.eq 9f
    add w23, w23, #1
    and w23, w23, #MAX_TEX*2-1
    b 1b
2:  ADR x24, tex_n
    ldr w9, [x24]
    cmp w9, #MAX_TEX
    b.lo 3f
    ADR x0, tex_none
    b 9f
3:  add w10, w9, #1
    str w10, [x24]
    str w10, [x21, w23, uxtw #2]
    add x25, x22, x9, lsl #5
    str x20, [x25, #SR_HASH]
    mov x0, x19
    mov x1, x25
    bl load_tex
    mov x0, x25
9:  LEAVE

; new_rec() -> SR* without a name, or 0
new_rec:
    ADR x9, tex_n
    ldr w10, [x9]
    mov x0, #0
    cmp w10, #MAX_TEX
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x0, tex_recs
    add x0, x0, x10, lsl #5
1:  ret

; load_tex(x0 name, x1 SR*): reads the picture and its mcmeta
load_tex:
    ENTER 64
    mov x19, x0
    mov x20, x1
    str wzr, [sp, #56]              ; 1 = animated
    ADR x9, at_pixels
    ldr x9, [x9]
    cbz x9, 9f
    ADR x21, path_buf
    str x19, [sp]
    CSTR x2, "assets/minecraft/textures/%s.png"
    mov x0, x21
    mov x1, #500
    bl _snprintf
    mov x0, x21
    add x1, sp, #16
    bl _assets_read
    cbz x0, 9f
    mov x22, x0
    ldr x1, [sp, #16]
    add x2, sp, #24
    add x3, sp, #28
    bl _png_decode
    mov x23, x0
    mov x0, x22
    bl _free
    cbz x23, 9f
    ldp w24, w25, [sp, #24]
    ; mcmeta
    str x19, [sp]
    CSTR x2, "assets/minecraft/textures/%s.png.mcmeta"
    mov x0, x21
    mov x1, #500
    bl _snprintf
    mov x0, x21
    add x1, sp, #16
    bl _assets_read
    mov x26, x0
    cbz x0, 2f
    mov x0, x26
    ldr x1, [sp, #16]
    CSTR x2, "animation"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 1f
    cmp w25, w24                    ; an animation shows its first frame
    csel w25, w25, w24, ls
    mov w9, #1
    str w9, [sp, #56]
1:  mov x0, x26
    ldr x1, [sp, #16]
    mov x2, x20
    bl read_scaling
    mov x0, x26
    bl _free
2:  ; larger than it may be: fewer texels
    ADR x9, fit_side
    ldr w9, [x9]
    cmp w9, #0
    mov w10, #AT_SIZE
    csel w9, w10, w9, eq
    mov w26, w24
    mov w27, w25
    tbz w9, #16, 21f
    and w26, w9, #0xffff
    mov w27, w26
    b 22f
21: cmp w26, w9
    ccmp w27, w9, #2, ls
    b.ls 22f
    lsr w26, w26, #1
    lsr w27, w27, #1
    b 21b
22: cmp w26, w24
    ccmp w27, w25, #0, eq
    b.eq 23f
    cmp w26, #1
    csinc w26, w26, wzr, hs
    cmp w27, #1
    csinc w27, w27, wzr, hs
    mov x0, x23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, w27
    bl resized
    mov x28, x0
    mov x0, x23
    bl _free
    mov x23, x28
    mov w24, w26
    mov w25, w27
23: mov w0, w24
    mov w1, w25
    bl place
    cmp w0, #-1
    b.eq 8f
    mov w21, w0
    mov w22, w1
    strh w0, [x20, #SR_X]
    strh w1, [x20, #SR_Y]
    strh w24, [x20, #SR_W]
    strh w25, [x20, #SR_H]
    ldrb w9, [x20, #SR_TYPE]
    cbz w9, 24f
    ldr w9, [x20, #SR_SW]           ; both
    stur w9, [x20, #SR_LW]
    b 26f
24: bl _rp_active
    cbz w0, 26f
    str x19, [sp]                   ; the size of the game's own
    CSTR x2, "assets/minecraft/textures/%s.png"
    ADR x0, path_buf
    mov x1, #500
    bl _snprintf
    ADR x0, path_buf
    add x1, sp, #48
    add x2, sp, #52
    bl _rp_jar_size
    cbz w0, 26f
    ldp w9, w10, [sp, #48]
    ldr w12, [sp, #56]              ; one frame of an animation
    cmp w12, #0
    csel w10, w9, w10, ne
    strh w9, [x20, #SR_LW]
    strh w10, [x20, #SR_LH]
26: ldrh w0, [x20, #SR_X]
    ldrh w1, [x20, #SR_Y]
    ADR x9, at_ndirty
    ldr w10, [x9]
    cmp w10, #MAX_DIRTY
    b.hs 3f
    ADR x11, at_dirty
    add x11, x11, x10, lsl #3
    strh w0, [x11]
    strh w1, [x11, #2]
    strh w24, [x11, #4]
    strh w25, [x11, #6]
3:  add w10, w10, #1
    str w10, [x9]
    ADR x26, at_pixels
    ldr x26, [x26]
    mov w9, #AT_SIZE
    madd w9, w22, w9, w21
    add x26, x26, w9, uxtw #2
    mov x27, x23
4:  mov x0, x26
    mov x1, x27
    lsl w2, w24, #2
    bl _memcpy
    add x26, x26, #AT_SIZE*4
    add x27, x27, w24, uxtw #2
    subs w25, w25, #1
    b.ne 4b
8:  mov x0, x23
    bl _free
9:  LEAVE

; resized(x0 RGBA, w1 w, w2 h, w3 new w, w4 new h) -> malloc'd RGBA, each the texel in the middle of its part
resized:
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    umull x0, w3, w4
    lsl x0, x0, #2
    bl _rt_alloc
    mov x9, x0
    mov w10, #0
1:  lsl w11, w10, #1                ; (2 y + 1) h / (2 new h)
    add w11, w11, #1
    mul w11, w11, w21
    udiv w11, w11, w23
    lsr w11, w11, #1
    umull x11, w11, w20
    add x11, x19, x11, lsl #2
    mov w12, #0
2:  lsl w13, w12, #1
    add w13, w13, #1
    mul w13, w13, w20
    udiv w13, w13, w22
    lsr w13, w13, #1
    ldr w13, [x11, w13, uxtw #2]
    str w13, [x9], #4
    add w12, w12, #1
    cmp w12, w22
    b.lo 2b
    add w10, w10, #1
    cmp w10, w23
    b.lo 1b
    LEAVE

; place(w0 w, w1 h) -> w0 x, w1 y in the atlas, or w0 = -1. at_used has how far down each column of 8
; texels is taken; the picture goes where it ends up highest, then furthest left. Leaf.
place:
    cbz w0, 9f
    cbz w1, 9f
    mov w2, #AT_SIZE
    cmp w0, w2
    b.hi 9f
    cmp w1, w2
    b.hi 9f
    add w3, w0, #7
    lsr w3, w3, #3                  ; columns wide
    mov w4, #AT_SIZE/8
    sub w4, w4, w3                  ; last start
    ADR x5, at_used
    mov w6, #0
    mov w7, #AT_HMAX                ; best y
    mov w8, #0                      ; best column
1:  add x9, x5, w6, uxtw #1
    mov w10, w3
    mov w11, #0
2:  ldrh w12, [x9], #2
    cmp w12, w11
    csel w11, w12, w11, hi
    cmp w11, w7
    b.hs 3f                         ; no better than the best
    subs w10, w10, #1
    b.ne 2b
    mov w7, w11
    mov w8, w6
3:  add w6, w6, #1
    cmp w6, w4
    b.ls 1b
    add w9, w7, w1
    cmp w9, #AT_HMAX
    b.hi 9f
    ADR x10, at_h
    ldr w11, [x10]
    cmp w9, w11
    b.ls 6f
5:  lsl w11, w11, #1                ; full: twice as high, sent as a whole
    cmp w9, w11
    b.hi 5b
    str w11, [x10]
    ADR x10, at_sent
    str wzr, [x10]
6:  add x10, x5, w8, uxtw #1
4:  strh w9, [x10], #2
    subs w3, w3, #1
    b.ne 4b
    lsl w0, w8, #3
    mov w1, w7
    ret
9:  mov w0, #-1
    ret

; _gui_blank(w0 w, w1 h, x2 SR *out) -> pixels to write (AT_SIZE*4 bytes per row), or NULL. For pictures
; that do not come from the jar (server and world icons). Call _gui_touch(SR*) after writing.
FN _gui_blank
    ENTER 0
    mov x19, x2
    mov w20, w0
    mov w21, w1
    bl place
    cmp w0, #-1
    b.eq 1f
    strh w0, [x19, #SR_X]
    strh w1, [x19, #SR_Y]
    strh w20, [x19, #SR_W]
    strh w21, [x19, #SR_H]
    strb wzr, [x19, #SR_TYPE]
    mov w9, #AT_SIZE
    madd w9, w1, w9, w0
    ADR x10, at_pixels
    ldr x10, [x10]
    cbz x10, 1f
    add x0, x10, w9, uxtw #2
    b 2f
1:  mov x0, #0
2:  LEAVE
; _gui_at(const SR*) -> where its pixels are, to write it anew, or NULL. _gui_touch afterwards, and not while a frame
; that shows the old picture may still be drawn
FN _gui_at
    ldrh w9, [x0, #SR_X]
    ldrh w10, [x0, #SR_Y]
    mov w11, #AT_SIZE
    madd w9, w10, w11, w9
    ADR x10, at_pixels
    ldr x10, [x10]
    add x0, x10, w9, uxtw #2
    cmp x10, #0
    csel x0, x0, xzr, ne
    ret
FN _gui_touch
    ADR x9, at_ndirty
    ldr w10, [x9]
    cmp w10, #MAX_DIRTY
    b.hs 1f
    ADR x11, at_dirty
    ldr x12, [x0]
    str x12, [x11, x10, lsl #3]
1:  add w10, w10, #1
    str w10, [x9]
    ret

; read_scaling(x0 text, x1 len, x2 SR*): GuiSpriteScaling. Borders that meet count as no metadata.
read_scaling:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x2, "gui|scaling|type"
    add x3, sp, #0
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr x9, [sp, #JV_PTR]
    ldrb w22, [x9]                  ; stretch, nine_slice, tile
    cmp w22, #'s'
    b.eq 9f
    CSTR x2, "gui|scaling|width"
    bl 7f
    mov w23, w0
    CSTR x2, "gui|scaling|height"
    bl 7f
    mov w24, w0
    cbz w23, 9f
    cbz w24, 9f
    strh w23, [x21, #SR_SW]
    strh w24, [x21, #SR_SH]
    cmp w22, #'t'
    b.ne 1f
    mov w9, #2
    strb w9, [x21, #SR_TYPE]
    b 9f
1:  CSTR x2, "gui|scaling|border"
    mov x0, x19
    mov x1, x20
    add x3, sp, #0
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 2f
    add x0, sp, #0
    add x1, sp, #32
    bl _json_u64
    ldr w25, [sp, #32]
    mov w26, w25
    mov w27, w25
    mov w28, w25
    b 3f
2:  CSTR x2, "gui|scaling|border|left"
    bl 7f
    mov w25, w0
    CSTR x2, "gui|scaling|border|top"
    bl 7f
    mov w26, w0
    CSTR x2, "gui|scaling|border|right"
    bl 7f
    mov w27, w0
    CSTR x2, "gui|scaling|border|bottom"
    bl 7f
    mov w28, w0
3:  add w9, w25, w27
    cmp w9, w23
    b.hs 9f
    add w9, w26, w28
    cmp w9, w24
    b.hs 9f
    strb w25, [x21, #SR_L]
    strb w26, [x21, #SR_T]
    strb w27, [x21, #SR_R]
    strb w28, [x21, #SR_B]
    CSTR x2, "gui|scaling|stretch_inner"
    mov x0, x19
    mov x1, x20
    add x3, sp, #0
    bl _json_find
    ldr w9, [sp, #JV_TYPE]
    cmp w0, #1
    mov w10, #'t'
    ccmp w9, w10, #0, eq
    cset w9, eq
    strb w9, [x21, #SR_INNER]
    mov w9, #1
    strb w9, [x21, #SR_TYPE]
9:  LEAVE
7:  mov x28, x28                    ; number at path x2 -> w0, 0 if absent
    str x30, [sp, #40]
    mov x0, x19
    mov x1, x20
    add x3, sp, #0
    bl _json_find
    cmp w0, #1
    b.ne 8f
    str xzr, [sp, #32]
    add x0, sp, #0
    add x1, sp, #32
    bl _json_u64
    ldr w0, [sp, #32]
    ldr x30, [sp, #40]
    ret
8:  mov w0, #0
    ldr x30, [sp, #40]
    ret

; _gui_uv(SR*, s4 u, s5 v, s6 uw, s7 vh of the game's own picture) -> s4-s7 in texels of this one. Leaf: w9, w10, s16-s19
FN _gui_uv
    ldrh w9, [x0, #SR_LW]
    ldrh w10, [x0, #SR_W]
    cbz w9, 2f
    cmp w9, w10
    b.eq 1f
    ucvtf s16, w9
    ucvtf s17, w10
    fmul s4, s4, s17
    fmul s6, s6, s17
    fdiv s4, s4, s16
    fdiv s6, s6, s16
1:  ldrh w9, [x0, #SR_LH]
    ldrh w10, [x0, #SR_H]
    cbz w9, 2f
    cmp w9, w10
    b.eq 2f
    ucvtf s16, w9
    ucvtf s17, w10
    fmul s5, s5, s17
    fmul s7, s7, s17
    fdiv s5, s5, s16
    fdiv s7, s7, s16
2:  ret

; _gui_part(as _gui_region): with u, v, uw, vh as they are in the game's own picture, whatever a resource pack's has
FN _gui_part
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _gui_uv
    ldp x29, x30, [sp], #16
    b _gui_region

; _gui_region(SR*, s0 x, s1 y, s2 w, s3 h, s4 u, s5 v, s6 uw, s7 vh (texels), w1 color)
FN _gui_region
    ldrh w9, [x0, #SR_W]
    cbz w9, 1f
    ldrh w9, [x0, #SR_X]
    ldrh w10, [x0, #SR_Y]
    ucvtf s16, w9
    ucvtf s17, w10
    fadd s4, s4, s16
    fadd s5, s5, s17
    fadd s6, s6, s4
    fadd s7, s7, s5
    fadd s2, s2, s0
    fadd s3, s3, s1
    mov w0, w1
    MOV32 w1, HL_GUI
    b _gui_quad
1:  ret

; _gui_blit(SR*, w1 x, w2 y, w3 w, w4 h, w5 u, w6 v, w7 color): one texel per GUI pixel
FN _gui_blit
    scvtf s0, w1
    scvtf s1, w2
    scvtf s2, w3
    scvtf s3, w4
    scvtf s4, w5
    scvtf s5, w6
    fmov s6, s2
    fmov s7, s3
    mov w1, w7
    b _gui_part

; _gui_picture(SR*, w1 x, w2 y, w3 w, w4 h, w5 color): the whole picture over a rectangle, ignoring mcmeta
FN _gui_picture
    scvtf s0, w1
    scvtf s1, w2
    scvtf s2, w3
    scvtf s3, w4
    movi d4, #0
    movi d5, #0
    ldrh w9, [x0, #SR_W]
    ldrh w10, [x0, #SR_H]
    ucvtf s6, w9
    ucvtf s7, w10
    mov w1, w5
    b _gui_region

; _gui_icon(SR*, w1 x, w2 y): at its own size, white
FN _gui_icon
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, w1
    mov w10, w2
    bl _gui_size
    mov w3, w1
    mov w4, w2
    mov w1, w9
    mov w2, w10
    ldp x29, x30, [sp], #16
    mov w5, #-1
    b _gui_picture

; _gui_size(SR*) -> w1, w2: the size it is drawn at when nobody says another. Leaf: only w1, w2, w11
FN _gui_size
    ldrh w1, [x0, #SR_LW]
    ldrh w2, [x0, #SR_LH]
    cmp w1, #0
    ldrh w11, [x0, #SR_W]
    csel w1, w11, w1, eq
    cmp w2, #0
    ldrh w11, [x0, #SR_H]
    csel w2, w11, w2, eq
    ret

; tile_area(x0 SR*, x1 f32[8] {x y w h  u v uw vh}, w2 color): repeats the source over the target from its
; top left, cut at the right and bottom
tile_area:
    ENTER 0
    mov x19, x0
    mov w20, w2
    ldp s8, s9, [x1]
    ldp s10, s11, [x1, #8]
    ldp s12, s13, [x1, #16]
    ldp s14, s15, [x1, #24]
    fcmp s14, #0.0
    b.le 9f
    fcmp s15, #0.0
    b.le 9f
    fcmp s10, #0.0
    b.le 9f
    movi d0, #0
    fmov w21, s0                    ; y done
1:  fmov s1, w21
    fcmp s1, s11
    b.pl 9f
    mov w22, #0                     ; x done
2:  fmov s0, w22
    fcmp s0, s10
    b.pl 3f
    fsub s2, s10, s0
    fmin s2, s2, s14
    fmov s1, w21
    fsub s3, s11, s1
    fmin s3, s3, s15
    fmov s6, s2
    fmov s7, s3
    fmov s4, s12
    fmov s5, s13
    fadd s0, s0, s8
    fadd s1, s1, s9
    mov x0, x19
    mov w1, w20
    bl _gui_part
    fmov s0, w22
    fadd s0, s0, s14
    fmov w22, s0
    b 2b
3:  fmov s1, w21
    fadd s1, s1, s15
    fmov w21, s1
    b 1b
9:  LEAVE

; _gui_tile(SR*, w1 x, w2 y, w3 w, w4 h, w5 tile w, w6 tile h, w7 color): the whole picture as tiles
FN _gui_tile
    ENTER 32
    mov x19, x0
    mov w20, w7
    mov w21, w5
    mov w22, w6
    ; tiles may be larger or smaller than the picture, so draw in picture space
    ldrh w9, [x0, #SR_W]
    cbz w9, 9f
    ldrh w9, [x0, #SR_LW]
    ldrh w10, [x0, #SR_LH]
    cmp w9, #0
    ldrh w11, [x0, #SR_W]
    csel w9, w11, w9, eq
    cmp w10, #0
    ldrh w11, [x0, #SR_H]
    csel w10, w11, w10, eq
    cmp w9, w5
    ccmp w10, w6, #0, eq
    b.ne 1f
    scvtf s0, w1
    scvtf s1, w2
    scvtf s2, w3
    scvtf s3, w4
    movi d4, #0
    ucvtf s6, w9
    ucvtf s7, w10
    stp s0, s1, [sp]
    stp s2, s3, [sp, #8]
    stp s4, s4, [sp, #16]
    stp s6, s7, [sp, #24]
    mov x1, sp
    mov w2, w20
    bl tile_area
    b 9f
1:  mov w23, w9
    mov w24, w10
    mov w25, w3
    mov w26, w4
    scvtf s8, w1
    scvtf s9, w2
    bl _gui_push
    fmov s0, s8
    fmov s1, s9
    bl _gui_move
    ucvtf s10, w23
    ucvtf s11, w24
    scvtf s0, w21
    scvtf s1, w22
    fdiv s12, s0, s10
    fdiv s13, s1, s11
    fmov s0, s12
    fmov s1, s13
    bl _gui_stretch
    scvtf s2, w25
    scvtf s3, w26
    fdiv s2, s2, s12
    fdiv s3, s3, s13
    movi d4, #0
    stp s4, s4, [sp]
    stp s2, s3, [sp, #8]
    stp s4, s4, [sp, #16]
    stp s10, s11, [sp, #24]
    mov x0, x19
    mov x1, sp
    mov w2, w20
    bl tile_area
    bl _gui_pop
9:  LEAVE

; _gui_sprite(SR*, w1 x, w2 y, w3 w, w4 h, w5 color): as its mcmeta says. ui.rs nine_slice
FN _gui_sprite
    ldrb w9, [x0, #SR_TYPE]
    cbz w9, _gui_picture
    ENTER 128
    mov x19, x0
    mov w20, w5
    ldrh w21, [x19, #SR_SW]
    ldrh w22, [x19, #SR_SH]
    cmp w9, #2
    b.ne 1f
    mov w5, w21
    mov w6, w22
    mov w7, w20
    bl _gui_tile
    b 9f
1:  cmp w3, #0
    b.le 9f
    cmp w4, #0
    b.le 9f
    ; columns: up to 3 of {start, size, source start, source size} at sp, rows at sp+48
    mov w0, w1
    mov w1, w3
    mov w24, w2
    mov w25, w4
    mov w2, w21
    ldrb w3, [x19, #SR_L]
    ldrb w4, [x19, #SR_R]
    mov x5, sp
    bl 7f
    mov w23, w0
    mov w0, w24
    mov w1, w25
    mov w2, w22
    ldrb w3, [x19, #SR_T]
    ldrb w4, [x19, #SR_B]
    add x5, sp, #48
    bl 7f
    mov w24, w0
    ldrb w28, [x19, #SR_INNER]
    mov w25, #0
2:  mov w26, #0
3:  mov x9, sp
    add x9, x9, x26, lsl #4
    add x10, sp, #48
    add x10, x10, x25, lsl #4
    ldp w1, w3, [x9]
    ldp w5, w11, [x9, #8]
    ldp w2, w4, [x10]
    ldp w6, w12, [x10, #8]
    cmp w3, #0
    b.le 5f
    cmp w4, #0
    b.le 5f
    scvtf s0, w1
    scvtf s1, w2
    scvtf s2, w3
    scvtf s3, w4
    scvtf s4, w5
    scvtf s5, w6
    scvtf s6, w11
    scvtf s7, w12
    cmp w3, w11
    ccmp w4, w12, #0, eq
    ccmp w28, #0, #0, ne
    b.eq 4f                         ; differs and does not stretch: tile
    mov x0, x19
    mov w1, w20
    bl _gui_part
    b 5f
4:  stp s0, s1, [sp, #96]
    stp s2, s3, [sp, #104]
    stp s4, s5, [sp, #112]
    stp s6, s7, [sp, #120]
    mov x0, x19
    add x1, sp, #96
    mov w2, w20
    bl tile_area
5:  add w26, w26, #1
    cmp w26, w23
    b.lo 3b
    add w25, w25, #1
    cmp w25, w24
    b.lo 2b
9:  LEAVE
; one axis: w0 start, w1 size, w2 source size, w3 near border, w4 far border, x5 out -> w0 parts
7:  cmp w1, w2
    b.ne 8f
    stp w0, w1, [x5]
    stp wzr, w2, [x5, #8]
    mov w0, #1
    ret
8:  lsr w6, w1, #1                  ; borders never pass the middle
    cmp w3, w6
    csel w3, w3, w6, ls
    cmp w4, w6
    csel w4, w4, w6, ls
    stp w0, w3, [x5]
    stp wzr, w3, [x5, #8]
    add w7, w0, w3
    sub w8, w1, w3
    sub w8, w8, w4
    stp w7, w8, [x5, #16]
    sub w9, w2, w3
    sub w9, w9, w4
    stp w3, w9, [x5, #24]
    add w7, w7, w8
    stp w7, w4, [x5, #32]
    sub w9, w2, w4
    stp w9, w4, [x5, #40]
    mov w0, #3
    ret

; ---------------------------------------------------------------- language

; _gui_tr(cstr key) -> the player's language for it: the pack, then en_us from the jar, then the key
; itself. The key's address is remembered; _gui_trd is for keys built in a buffer.
FN _gui_tr
    MOV64 x9, 0x9e3779b97f4a7c15
    mul x9, x0, x9
    lsr x9, x9, #54
    ADR x10, tr_ptrs
    add x10, x10, x9, lsl #4
    ldp x11, x12, [x10]
    cmp x11, x0
    b.ne 1f
    mov x0, x12
    ret
1:  stp x29, x30, [sp, #-32]!
    stp x0, x10, [sp, #16]
    bl _gui_trd
    ldp x11, x10, [sp, #16]
    stp x11, x0, [x10]
    ldp x29, x30, [sp], #32
    ret
; _gui_tr_reset(): another language counts now: what was remembered is asked again
FN _gui_tr_reset
    ADR x0, tr_ptrs
    mov x1, #1024*16
    b _bzero
FN _gui_trd
    ENTER 0
    mov x19, x0
    bl _gui_tr_or0
    cmp x0, #0
    csel x0, x19, x0, eq
    LEAVE
; _gui_tr_or0(cstr key) -> cstr, or NULL when no language has it
FN _gui_tr_or0
    ENTER 0
    mov x19, x0
    bl _lang_get
    cbnz x0, 9f
    ADR x20, lang_state
    ldr w9, [x20]
    cbnz w9, 1f
    bl read_lang
1:  mov x0, x19
    bl lang_slot
    ldr x0, [x0, #8]
9:  LEAVE

; lang_slot(x0 key) -> the entry with that key, or the free one where it belongs
lang_slot:
    ENTER 0
    mov x19, x0
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl _rt_hash64
    eor x0, x0, x0, lsr #17
    and w20, w0, #16383
    ADR x21, lang_tab
1:  add x22, x21, w20, uxtw #4
    ldr x0, [x22]
    cbz x0, 2f
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add w20, w20, #1
    and w20, w20, #16383
    b 1b
2:  mov x0, x22
    LEAVE

; read_lang(): the jar's flat {"key": "value"} file. The text stays in memory, unescaped in place.
read_lang:
    ENTER 48
    ADR x19, lang_state
    mov w9, #2
    str w9, [x19]
    CSTR x0, "assets/minecraft/lang/en_us.json"
    add x1, sp, #0
    bl _assets_read
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp]
    mov x1, x21
    bl _json_valid                  ; after this the walk below can trust the syntax
    cbz w0, 9f
    mov w9, #1
    str w9, [x19]
    add x21, x20, x21
    mov w22, #0                     ; entries
1:  bl 5f                           ; key
    cbz x0, 9f
    mov x23, x0
    bl 5f                           ; value
    cbz x0, 9f
    mov x24, x0
    cmp w22, #12288                 ; keeps the table from filling up
    b.hs 9f
    mov x0, x23
    bl lang_slot
    ldr x9, [x0]
    cbnz x9, 1b
    stp x23, x24, [x0]
    add w22, w22, #1
    b 1b
9:  LEAVE
; next string from x20 -> x0 start or 0. Ends it with NUL.
5:  str x30, [sp, #16]
6:  cmp x20, x21
    b.hs 8f
    ldrb w9, [x20], #1
    cmp w9, #'"'
    b.ne 6b
    mov x25, x20
    str x20, [sp, #24]
    sub x20, x20, #1
    mov x26, x25                    ; find the closing quote
7:  ldrb w9, [x26], #1
    cmp w9, #'\\'
    b.ne 2f
    add x26, x26, #1
    b 7b
2:  cmp w9, #'"'
    b.ne 7b
    mov x20, x26                    ; after the quote
    sub x26, x26, #1
    sub x9, x26, x25
    stp x25, x9, [sp, #24]          ; a JV on the stack
    mov w9, #'s'
    str w9, [sp, #40]
    add x0, sp, #24
    ADR x1, lang_text
    mov x2, #4096
    bl _json_str
    cmp w0, #0
    b.lt 3f
    mov w27, w0
    sub x9, x26, x25                ; never longer than it was with escapes
    cmp x27, x9
    b.hi 3f
    mov x0, x25
    ADR x1, lang_text
    mov x2, x27
    bl _memcpy
    strb wzr, [x25, x27]
    mov x0, x25
    ldr x30, [sp, #16]
    ret
3:  strb wzr, [x26]
    mov x0, x25
    ldr x30, [sp, #16]
    ret
8:  mov x0, #0
    ldr x30, [sp, #16]
    ret
.zerofill __DATA,__bss,lang_text,4096,4

; _gui_fmt(out, x1 cap, cstr format, x3 cstr args[], w4 count) -> length. %s, %d, %1$s, %%
FN _gui_fmt
    sub x1, x1, #1
    mov x5, x0                      ; next
    add x6, x0, x1                  ; end
    mov w7, #0                      ; next argument
1:  ldrb w9, [x2], #1
    cbz w9, 9f
    cmp w9, #'%'
    b.eq 3f
2:  cmp x5, x6
    b.hs 9f
    strb w9, [x5], #1
    b 1b
3:  ldrb w9, [x2]
    cmp w9, #'%'
    b.ne 4f
    add x2, x2, #1
    b 2b
4:  mov w10, w7
    sub w11, w9, #'1'
    cmp w11, #9
    b.hs 5f
    ldrb w12, [x2, #1]
    cmp w12, #'$'
    b.ne 5f
    mov w10, w11
    add x2, x2, #2
    ldrb w9, [x2]
    b 6f
5:  add w7, w7, #1
6:  cmp w9, #'s'
    mov w12, #'d'
    ccmp w9, w12, #4, ne
    b.eq 7f
    mov w9, #'%'                    ; not a directive
    b 2b
7:  add x2, x2, #1
    cmp w10, w4
    b.hs 1b
    ldr x11, [x3, w10, uxtw #3]
    cbz x11, 1b
8:  ldrb w9, [x11], #1
    cbz w9, 1b
    cmp x5, x6
    b.hs 9f
    strb w9, [x5], #1
    b 8b
9:  strb wzr, [x5]
    sub x0, x5, x0
    ret

; ---------------------------------------------------------------- widgets

; _gui_hover(w0 x, w1 y, w2 w, w3 h) -> 1 when the mouse is inside
FN _gui_hover
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    sub w11, w11, w1
    cmp w10, w2
    ccmp w11, w3, #2, lo
    cset w0, lo
    ret

; _gui_label(cstr, w1 x, w2 y, w3 w, w4 h, w5 color): a widget's caption, centred; one that is too wide
; slides back and forth. ui.rs scrolling_text
FN _gui_label
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    bl _text_width
    mov w25, w0
    sub w26, w23, #8                ; y + floor((h - 8) / 2)
    add w26, w21, w26, asr #1
    cmp w25, w22
    b.gt 1f
    add w1, w20, w22, lsr #1
    sub w1, w1, w25, lsr #1
    mov x0, x19
    mov w2, w26
    mov w3, w24
    mov w4, #1
    bl _text_draw
    LEAVE
1:  bl _gui_push
    mov w0, w20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _gui_clip
    sub w27, w25, w22               ; overflow
    ucvtf d8, w27
    fmov d0, #0.5
    fmul d1, d8, d0
    fmov d2, #3.0
    fmax d9, d1, d2                 ; period, seconds
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ucvtf d0, x9
    MOV64 x10, 0x41cdcd6500000000   ; 1e9
    fmov d1, x10
    fdiv d0, d0, d1
    fdiv d0, d0, d9
    MOV64 x10, 0x401921fb54442d18   ; 2 pi
    fmov d1, x10
    fmul d0, d0, d1
    bl _cos
    MOV64 x10, 0x3ff921fb54442d18   ; pi / 2
    fmov d1, x10
    fmul d0, d0, d1
    bl _sin
    fmov d1, #0.5
    fmadd d0, d0, d1, d1
    fmul d0, d0, d8
    fcvtzs w9, d0
    sub w1, w20, w9
    mov x0, x19
    mov w2, w26
    mov w3, w24
    mov w4, #1
    bl _text_draw
    bl _gui_pop
    LEAVE

; _gui_button(cstr label, w1 x, w2 y, w3 w, w4 h, w5 state): state 0 off, 1 on, 2 hovered or focused
FN _gui_button
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    CSTR x0, "gui/sprites/widget/button_disabled"
    cbz w24, 1f
    CSTR x0, "gui/sprites/widget/button"
    cmp w24, #1
    b.eq 1f
    CSTR x0, "gui/sprites/widget/button_highlighted"
1:  bl _gui_tex
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov w5, #-1
    bl _gui_sprite
    cbz x19, 9f
    MOV32 w5, 0xffa0a0a0
    cmp w24, #0
    csinv w5, w5, wzr, eq
    mov x0, x19
    add w1, w20, #2
    mov w2, w21
    sub w3, w22, #4
    mov w4, w23
    bl _gui_label
9:  LEAVE

; _gui_slider(cstr label, w1 x, w2 y, w3 w, s0 value 0..1, w5 state as for buttons)
FN _gui_slider
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w24, w5
    fmov s8, s0
    CSTR x0, "gui/sprites/widget/slider"
    bl _gui_tex
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, #20
    mov w5, #-1
    bl _gui_sprite
    CSTR x0, "gui/sprites/widget/slider_handle"
    cmp w24, #2
    b.ne 1f
    CSTR x0, "gui/sprites/widget/slider_handle_highlighted"
1:  bl _gui_tex
    sub w9, w22, #8
    scvtf s0, w9
    fmul s0, s0, s8
    fcvtms w9, s0
    add w1, w20, w9
    mov w2, w21
    mov w3, #8
    mov w4, #20
    mov w5, #-1
    bl _gui_sprite
    MOV32 w5, 0xffa0a0a0
    cmp w24, #0
    csinv w5, w5, wzr, eq
    mov x0, x19
    add w1, w20, #2
    mov w2, w21
    sub w3, w22, #4
    mov w4, #20
    bl _gui_label
    LEAVE

; Both menu backgrounds repeat a whole picture every 32 GUI pixels. At 6016x3384
; just one background would need 19,928 of the client's 8,192 HUD quads.
; For large rectangles use world.metal's cover() with nearest sampling.
menu_tiles:
    cmp w3, #0
    ccmp w4, #0, #4, gt
    b.le 9f
    umull x9, w3, w4
    cmp x9, #512, lsl #12           ; 2,048 full tiles
    b.lo 8f
    ldrh w9, [x0, #SR_W]
    cbz w9, 9f
    ldrh w10, [x0, #SR_H]
    cmp w9, w10
    b.ne 8f                         ; cover requires a square power of two
    sub w10, w9, #1
    tst w9, w10
    b.ne 8f
    ldrh w10, [x0, #SR_X]           ; place() aligns x to 8 in the 2048-wide atlas
    ldrh w11, [x0, #SR_Y]
    cmp w11, #2048                  ; only 11 bits for y in the layer
    b.hs 8f
    clz w12, w9
    mov w13, #31
    sub w12, w13, w12
    MOV32 w13, HL_GUI|HL_SOLID|0x4000
    orr w13, w13, w10, lsr #3
    orr w13, w13, w12, lsl #10
    orr w13, w13, w11, lsl #21
    scvtf s0, w1
    scvtf s1, w2
    scvtf s2, w3
    scvtf s3, w4
    ucvtf s4, w9, #5                ; actual texels per GUI pixel
    fmul s6, s2, s4
    fmul s7, s3, s4
    fadd s2, s0, s2
    fadd s3, s1, s3
    movi d4, #0
    movi d5, #0
    mov w0, #-1
    mov w1, w13
    b _gui_quad
8:  mov w5, #32
    mov w6, #32
    mov w7, #-1
    b _gui_tile
9:  ret

; _gui_background(w0 x, w1 y, w2 w, w3 h, w4 1 = over a world): Screen.extractMenuBackground
FN _gui_background
    ENTER 0
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    CSTR x0, "gui/menu_background"
    cbz w4, 1f
    CSTR x0, "gui/inworld_menu_background"
1:  bl _gui_tex
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl menu_tiles
    LEAVE

; _gui_list(w0 top, w1 bottom, w2 1 = over a world): a list's background; _gui_list_edges after its rows
FN _gui_list
    ENTER 0
    mov w20, w0
    mov w21, w1
    CSTR x0, "gui/menu_list_background"
    cbz w2, 1f
    CSTR x0, "gui/inworld_menu_list_background"
1:  bl _gui_tex
    ADR x9, _gui
    ldr w3, [x9, #GU_W]
    mov w1, #0
    mov w2, w20
    sub w4, w21, w20
    bl menu_tiles
    LEAVE
FN _gui_list_edges
    ENTER 0
    mov w20, w0
    mov w21, w1
    mov w22, w2
    ADR x9, _gui
    ldr w23, [x9, #GU_W]
    CSTR x0, "gui/header_separator"
    cbz w22, 1f
    CSTR x0, "gui/inworld_header_separator"
1:  bl _gui_tex
    mov w1, #0
    sub w2, w20, #2
    mov w3, w23
    mov w4, #2
    mov w5, #32
    mov w6, #2
    mov w7, #-1
    bl _gui_tile
    CSTR x0, "gui/footer_separator"
    cbz w22, 2f
    CSTR x0, "gui/inworld_footer_separator"
2:  bl _gui_tex
    mov w1, #0
    mov w2, w21
    mov w3, w23
    mov w4, #2
    mov w5, #32
    mov w6, #2
    mov w7, #-1
    bl _gui_tile
    LEAVE

; _gui_bar(w0 height, w1 content) -> w0 scrollbar handle height, 0 when all of it fits
FN _gui_bar
    cmp w1, w0
    b.le 1f
    mul w2, w0, w0
    sdiv w2, w2, w1
    mov w3, #32
    cmp w2, w3
    csel w2, w2, w3, gt
    sub w3, w0, #8
    cmp w2, w3
    csel w0, w2, w3, lt
    ret
1:  mov w0, #0
    ret

; _gui_scrollbar(w0 x, w1 top, w2 bottom, w3 content, w4 scroll)
FN _gui_scrollbar
    ENTER 0
    mov w20, w0
    mov w21, w1
    sub w22, w2, w1
    mov w23, w3
    mov w24, w4
    mov w0, w22
    mov w1, w23
    bl _gui_bar
    cbz w0, 9f
    mov w25, w0
    CSTR x0, "gui/sprites/widget/scroller_background"
    bl _gui_tex
    mov w1, w20
    mov w2, w21
    mov w3, #6
    mov w4, w22
    mov w5, #-1
    bl _gui_sprite
    CSTR x0, "gui/sprites/widget/scroller"
    bl _gui_tex
    sub w9, w22, w25                ; travel
    mul w9, w9, w24
    sub w10, w23, w22
    sdiv w9, w9, w10
    mov w1, w20
    add w2, w21, w9
    mov w3, #6
    mov w4, w25
    mov w5, #-1
    bl _gui_sprite
9:  LEAVE

; _gui_tooltip(x0 cstr lines[], w1 count, w2 mouse x, w3 mouse y). Lines may hold color codes.
; ui.rs tooltip, tooltip_box
FN _gui_tooltip
    mov w4, #0
    mov x5, #0
    mov w6, #1
    b _gui_tooltip_image
; _gui_tooltip_image(as _gui_tooltip, w4 height, x5 fn(w0 x, w1 y, w2 width of the box), w6 lines of the title): with a picture
; 96 wide behind the title, drawn after the text; 0 = none. blocks/stations/tooltip.rs layout, passes
FN _gui_tooltip_image
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    str x5, [sp]
    str w4, [sp, #8]
    sub w28, w6, #1                 ; its last line
    cbz w20, 9f
    cmp w4, #0
    mov w23, #96
    csel w23, w23, wzr, ne          ; width
    mov w24, #0
1:  ldr x0, [x19, w24, uxtw #3]
    bl _text_width
    cmp w0, w23
    csel w23, w0, w23, gt
    add w24, w24, #1
    cmp w24, w20
    b.lo 1b
    mov w9, #10
    ldr w10, [sp, #8]
    madd w24, w20, w9, w10          ; height
    sub w11, w20, #1
    cmp w10, #0
    ccmp w11, w28, #0, eq
    sub w9, w24, #2                 ; nothing behind the title
    csel w24, w9, w24, eq
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    add w25, w21, #12
    sub w26, w22, #12
    add w12, w25, w23
    cmp w12, w10
    b.le 2f
    sub w25, w21, #24
    sub w25, w25, w23
    mov w12, #4
    cmp w25, w12
    csel w25, w25, w12, gt
2:  add w12, w26, w24
    add w12, w12, #3
    cmp w12, w11
    b.le 3f
    sub w26, w11, w24
    sub w26, w26, #3
3:  mov w0, w25
    mov w1, w26
    mov w2, w23
    mov w3, w24
    bl _gui_tip_box
    mov w27, #0
4:  ldr x0, [x19, w27, uxtw #3]
    mov w1, w25
    mov w2, w26
    mov w3, #-1
    mov w4, #1
    bl _text_draw
    add w26, w26, #10
    cmp w27, w28
    b.ne 5f
    add w26, w26, #2
    ldr w9, [sp, #8]
    str w26, [sp, #12]              ; the picture's place
    add w26, w26, w9
5:  add w27, w27, #1
    cmp w27, w20
    b.lo 4b
    ldr x9, [sp]
    cbz x9, 9f
    mov w0, w25
    ldr w1, [sp, #12]
    mov w2, w23
    blr x9
9:  LEAVE
; _gui_tip_box(w0 x, w1 y, w2 w, w3 h): the box around a tooltip whose contents are there
FN _gui_tip_box
    ENTER 0
    sub w25, w0, #12
    sub w26, w1, #12
    add w23, w2, #24
    add w24, w3, #24
    CSTR x0, "gui/sprites/tooltip/background"
    bl 7f
    CSTR x0, "gui/sprites/tooltip/frame"
    bl 7f
    LEAVE
7:  mov x28, x30
    bl _gui_tex
    mov w1, w25
    mov w2, w26
    mov w3, w23
    mov w4, w24
    mov w5, #-1
    bl _gui_sprite
    ret x28

; ---------------------------------------------------------------- item icons

.section __TEXT,__const
.p2align 2
; Normals of FACE_*: down, up, north, south, west, east
face_normal:
    .float 0, -1, 0,  0, 1, 0,  0, 0, -1,  0, 0, 1,  -1, 0, 0,  1, 0, 0
; Lighting.Entry ITEMS_3D and ITEMS_FLAT, worked out from item_render/gui.rs
lights_3d:
    .float -0.93343929, -0.26269471, -0.24430018,  -0.10357137, -0.97660684, 0.18844643
lights_flat:
    .float -0.22251898, -0.17149859, 0.95972576,  -0.21501213, -0.97182532, 0.09656779
; block/block.json's gui pose, for the stand-in below
block_pose:
    .float 30, 225, 0,  0, 0, 0,  0.625, 0.625, 0.625
    .long 0
flat_pose:
    .float 0, 0, 0,  0, 0, 0,  1, 1, 1
    .long 1
.text
; PM: model space (0..16) to GUI pixels, y down. Three rows of x y z offset
.set PM_SIZE, 48
.set MAX_LAYER, 8
.zerofill __DATA,__bss,qv_buf,MAX_QV*4*QV_SIZE,4
.zerofill __DATA,__bss,qn_buf,MAX_QV*16,4          ; normal, u32 1 = both sides
.zerofill __DATA,__bss,qv_pos,MAX_QV*4*16,4         ; posed x, y, z
.zerofill __DATA,__bss,qv_order,MAX_QV*8,4          ; f32 depth, u32 quad
.zerofill __DATA,__bss,gt_buf,GT_SIZE,4
.zerofill __DATA,__bss,il_buf,MAX_LAYER*IL_SIZE,4
.zerofill __DATA,__bss,iq_buf,IQ_SIZE,4
.zerofill __DATA,__bss,pm_buf,PM_SIZE,4
.zerofill __DATA,__bss,tile_sr,3*16384*4,4          ; SR index + 1 of a model.s tile
.zerofill __DATA,__bss,tile_all,3*8,3               ; model.s's pictures of an array, read when a tile has no file
.zerofill __DATA,__bss,trim_name,64,4
; Set by whoever knows the world: seconds of the glint, its strength
.globl _gui_glint
.section __DATA,__data
.p2align 2
_gui_glint: .float 0.5, 0.75        ; glintSpeed, glintStrength (options.txt defaults)
.text


; _gui_item(const SK*, w1 x, w2 y): the item's picture in a 16x16 slot. item_render/gui.rs
FN _gui_item
    cbz x0, 1f
    ldp w9, w10, [x0]
    cbz w9, 1f
    cmp w10, #0
    b.gt 2f
1:  ret
2:  ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl item_query
    mov w25, w0                     ; glint
    ldr w0, [x19, #SK_ITEM]
    mov w1, #5                      ; display: gui
    ADR x2, iq_buf
    ADR x3, il_buf
    mov w4, #MAX_LAYER
    bl _model_item
    cmp w0, #0
    b.gt 3f
    mov x0, x19
    ADR x1, qv_buf
    ADR x2, gt_buf
    bl stand_in
    cbz w0, 9f
    mov w22, w0
    mov w0, w20
    mov w1, w21
    bl pose_of_gt
    mov w0, w22
    ADR x9, gt_buf
    ldr w1, [x9, #GT_FRONT]
    mov w2, w20
    mov w3, w21
    mov w4, w25
    bl draw_quads
    b 9f
3:  mov w22, w0
    ADR x23, il_buf
4:  mov x0, x23
    ldr w9, [x23, #IL_KIND]
    cmp w9, #2
    b.ne 5f
    ADR x9, sp_stack
    str x19, [x9]
    bl special
    b 6f
5:  bl layer_quads
6:  cbz w0, 7f
    mov w24, w0
    add x0, x23, #IL_MAT
    mov w1, w20
    mov w2, w21
    bl pose_of_il
    mov w0, w24
    ldrb w1, [x23, #IL_LIGHT]
    eor w1, w1, #1
    mov w2, w20
    mov w3, w21
    mov w4, w25
    bl draw_quads
7:  add x23, x23, #IL_SIZE
    subs w22, w22, #1
    b.ne 4b
9:  LEAVE

; ---------------------------------------------------------------- needles
; compass, recovery_compass, clock: hr of item_model.rs NeedleDirectionHelper, CompassAngleState, Time; what it knows of
; the world: game/interface/item_draw.rs level_state_now, player_owner. WB: a needle that swings
.set IQ_TIME, 24
.set IQ_DIM, 28
.set NV_PTR, 0
.set NV_COUNT, 20
.set WB_ROT, 0                      ; f32 0..1
.set WB_DELTA, 4                    ; f32
.set WB_TICK, 8                     ; i64 game time it moved at
.set WB_SIZE, 16
.set W_SPAWN, 0                     ; with a target, without one
.set W_LODE, 2*WB_SIZE
.set W_DEATH, 4*WB_SIZE
.set W_CLOCK, 6*WB_SIZE             ; by the sun, by chance
.zerofill __DATA,__bss,ne_wob,8*WB_SIZE,3
.zerofill __DATA,__bss,ne_ids,16,2  ; item ids: compass, recovery_compass, clock; 1 they are known
.zerofill __DATA,__bss,ne_name,128,3
.globl _gui_random
.zerofill __DATA,__common,_gui_random,8,3   ; fn() -> w0 32 random bits, 0: arc4random's. For tests
DIMKEY_FN

; Lmod1: s0 = positive_modulo(s0, 1). Leaf, s16, s17
Lmod1:
    fmov s17, #1.0
    frintz s16, s0
    fsub s0, s0, s16
    fadd s0, s0, s17
    frintz s16, s0
    fsub s0, s0, s16
    ret
; Lchance() -> s0 0..1
Lchance:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _gui_random
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
    b 2f
1:  bl _arc4random
2:  lsr w0, w0, #8
    ucvtf s0, w0, #24
    ldp x29, x30, [sp], #16
    ret
; Lswing(x0 WB*, x1 game time, s0 target, s1 factor) -> s0 rotation: Wobbler.update, once a tick. x30 only through Lmod1
Lswing:
    ldr x9, [x0, #WB_TICK]
    cmp x9, x1
    b.eq 1f
    mov x10, x30
    str x1, [x0, #WB_TICK]
    ldp s2, s3, [x0]
    fmov s4, #0.5
    fsub s0, s0, s2
    fadd s0, s0, s4
    bl Lmod1
    fsub s0, s0, s4
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s4, w9
    fmul s0, s0, s4
    fadd s3, s3, s0
    fmul s3, s3, s1
    fadd s0, s2, s3
    bl Lmod1
    stp s0, s3, [x0]
    mov x30, x10
1:  ldr s0, [x0]
    ret

; needle(x19 SK*, x21 IQ*): the dimension, and where the needle of a compass or clock points
needle:
    ENTER 80
    ADR x20, _gui_world
    ldr x22, [x20, #NE_PL]
    ldr x23, [x20, #NE_LVL]
    cbz x22, 9f
    cbz x23, 9f
    ldr w24, [x23, #LVL_DIM]
    str w24, [x21, #IQ_DIM]
    ADR x25, ne_ids
    ldr w9, [x25, #12]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x25, #12]
    CSTR x0, "minecraft:compass"
    bl _item_find
    str w0, [x25]
    CSTR x0, "minecraft:recovery_compass"
    bl _item_find
    str w0, [x25, #4]
    CSTR x0, "minecraft:clock"
    bl _item_find
    str w0, [x25, #8]
1:  ldr w9, [x19, #SK_ITEM]
    ldp w10, w11, [x25]
    ldr w12, [x25, #8]
    ADR x26, ne_wob
    cmp w9, w12
    b.eq 7f
    cmp w9, w11
    b.eq 3f
    cmp w9, w10
    b.ne 9f
    ; a compass: the lodestone it knows, else the world spawn
    ldr x9, [x19, #SK_COMP]
    cbz x9, 2f
    mov x0, x19
    CSTR x1, "minecraft:lodestone_tracker"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 2f
    ldr w9, [x21, #IQ_FLAGS]
    orr w9, w9, #8                  ; the model asks for the component
    str w9, [x21, #IQ_FLAGS]
    add x26, x26, #W_LODE
    bl lodestone                    ; [sp, #64] key and block
    add x27, sp, #64
    b 4f
2:  add x27, x20, #NE_SPAWN
    b 4f
3:  add x27, x20, #NE_DEATH
    add x26, x26, #W_DEATH
4:  ldr w9, [x27]
    ldr w10, [x20, #NE_CUR]
    cbz w9, 6f
    cmp w9, w10
    b.ne 6f
    add x9, x22, #PL_POS
    ldr s11, [x22, #PL_YAW]
    ldr x28, [x20, #NE_OWNER]
    cbz x28, 41f
    add x9, x28, #OW_POS
    ldr s11, [x28, #OW_YAW]
41: ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp w10, w11, [x27, #4]
    ldr w12, [x27, #12]
    fmov d6, #0.5
    scvtf d3, w10
    scvtf d4, w11
    scvtf d5, w12
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmadd d6, d4, d4, d6
    fmadd d6, d5, d5, d6
    MOV32 w9, 0x3727c5ac            ; 1.0E-5f
    fmov s7, w9
    fcvt d7, s7
    fcmp d6, d7
    b.mi 6f
    fmov d0, d5
    fmov d1, d3
    bl _atan2
    MOV32 w9, 0x40c90fdb            ; 2 pi
    fmov s1, w9
    fcvt d1, s1
    fdiv d0, d0, d1
    fcvt s8, d0                     ; angle to the target
    fmov s0, s11
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fdiv s0, s0, s1
    bl Lmod1
    fmov s1, #0.25
    fsub s9, s0, s1
    fmov s10, #0.5
    cbnz x28, 5f
    fsub s0, s10, s9
    MOV32 w9, 0x3f4ccccd            ; 0.8
    fmov s1, w9
    mov x0, x26
    ldr x1, [x23, #LVL_TIME]
    bl Lswing
    fadd s0, s8, s0
    b 51f
5:  fsub s0, s9, s8                 ; not the player's own: it does not swing
    fsub s0, s10, s0
51: bl Lmod1
    str s0, [x21, #IQ_COMPASS]
    b 9f
6:  bl Lchance                      ; nowhere to point: getRandomlySpinningRotation with seed 0
    MOV32 w9, 0x3f4ccccd
    fmov s1, w9
    add x0, x26, #WB_SIZE
    ldr x1, [x23, #LVL_TIME]
    bl Lswing
    b 51b
7:  add x26, x26, #W_CLOCK
    cbnz w24, 71f
    ldr x9, [x20, #NE_SUN]
    cbz x9, 9f
    mov x0, x23
    blr x9
    MOV32 w9, 0x43b40000
    fmov s1, w9
    fdiv s0, s0, s1
    b 72f
71: add x26, x26, #WB_SIZE
    bl Lchance
72: MOV32 w9, 0x3f666666            ; 0.9
    fmov s1, w9
    mov x0, x26
    ldr x1, [x23, #LVL_TIME]
    bl Lswing
    str s0, [x21, #IQ_TIME]
9:  LEAVE

; lodestone(): only inside needle: NV of the component at its sp -> [its sp + 64] key and block, key 0 without a target
lodestone:
    add x9, sp, #64
    str wzr, [x9]
    mov x28, x30
    mov x0, sp
    mov x1, sp
    CSTR x2, "target"
    bl _nbtr_get
    cmp w0, #10
    b.ne 9f
    ldp q0, q1, [sp]                ; the target is asked twice
    ldr q2, [sp, #32]
    ADR x25, ne_name
    stp q0, q1, [x25, #64]
    mov x0, sp
    mov x1, sp
    CSTR x2, "pos"
    bl _nbtr_get
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #11
    ccmp w9, #3, #0, eq
    b.ne 9f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [sp, #68]
    str w12, [sp, #76]
    mov x0, sp
    add x1, x25, #64
    CSTR x2, "dimension"
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    mov x1, x25
    mov w2, #64
    bl _nbtr_str
    cmp w0, #0
    b.le 9f
    mov w1, w0
    mov x0, x25
    bl dimkey
    str w0, [sp, #64]
9:  ret x28

; what the player does with a stack of their own: which one is held, whose rod is out, which one is used. screens.s writes it
; before each frame (own_items); a stack is known by its address, so copies and other people's are not meant
; _gui_own, as in ui.inc
.set GO_HELD, 0
.set GO_CAST, 8
.set GO_USED, 16
.set GO_LEFT, 24
.set GO_DUR, 28
.set GO_SIZE, 32
.comm _gui_own, GO_SIZE, 3
; own(): inside item_query, x19 SK*, x21 IQ*. game/interface/item_draw.rs player_owner, horizon-assets/src/item_model.rs
; CrossbowPull, ChargeType
own:
    ENTER 208                       ; NV, NI at 48, NV at 80, 80 characters at 128
    ldr x9, [x19, #SK_COMP]
    cbz x9, 3f
    mov x0, x19
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #9
    b.ne 3f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    ldr w9, [x21, #IQ_CHARGE]
    cbnz w9, 2f
    mov w9, #1                      ; an arrow
    str w9, [x21, #IQ_CHARGE]
2:  cmp w0, #10
    b.ne 1b
    add x0, sp, #80
    add x1, sp, #80
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 1b
    add x0, sp, #80
    add x1, sp, #128
    mov w2, #80
    bl _nbtr_str
    add x0, sp, #128
    CSTR x1, "minecraft:firework_rocket"
    bl _strcmp
    cbnz w0, 1b
    mov w9, #2                      ; one of them is enough
    str w9, [x21, #IQ_CHARGE]
3:  ADR x20, _gui_own
    ldp x9, x10, [x20, #GO_HELD]
    ldr w11, [x21, #IQ_FLAGS]
    orr w12, w11, #32|64            ; selected, carried
    cmp x9, x19
    csel w11, w12, w11, eq
    orr w12, w11, #4                ; fishing_rod/cast
    cmp x10, x19
    csel w11, w12, w11, eq
    ldr x9, [x20, #GO_USED]
    cmp x9, x19
    b.ne 9f
    orr w11, w11, #1                ; using_item
    str w11, [x21, #IQ_FLAGS]
    ldp w22, w23, [x20, #GO_LEFT]
    scvtf s0, w22
    str s0, [x21, #IQ_USECYCLE]
    sub w23, w23, w22
    scvtf s8, w23
    str s8, [x21, #IQ_USETICKS]
    ldr w9, [x21, #IQ_CHARGE]
    cbnz w9, 8f
    mov x0, x19                     ; 25 ticks, 5 less per level
    CSTR x1, "minecraft:quick_charge"
    bl _item_ench_level
    mov w9, #25
    sub w9, w9, w0
    sub w9, w9, w0, lsl #2
    cmp w9, #1
    csinc w9, w9, wzr, gt
    scvtf s1, w9
    fdiv s0, s8, s1
    str s0, [x21, #IQ_PULL]
8:  LEAVE
9:  str w11, [x21, #IQ_FLAGS]
    LEAVE

; item_query(x0 SK*) -> w0 1 if the stack has the glint; fills iq_buf. item_render.rs stack_properties
item_query:
    ENTER 64
    mov x19, x0
    ADR x21, iq_buf
    movi v0.2d, #0
.irp at, 0, 16, 32, 48, 64, 80
    str q0, [x21, #\at]
.endr
    ldr w0, [x19, #SK_ITEM]
    bl _bdl_is
    cbz w0, 1f
    mov x0, x19
    bl _bdl_item
    str w0, [x21, #IQ_SELITEM]
    mov x0, x19
    bl _bdl_bar
    str s0, [x21, #IQ_FULLNESS]
1:  ldp w9, w10, [x19, #SK_COUNT]
    scvtf s0, w9
    str s0, [x21, #IQ_COUNT]
    cmp w10, #0
    b.le 1f
    scvtf s0, w10
    str s0, [x21, #IQ_DAMAGE]
    mov w9, #16
    str w9, [x21, #IQ_FLAGS]
1:  bl own
    bl needle
    mov w22, #0
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 2f
    ldr w9, [x0, #IT_FLAGS]
    ubfx w22, w9, #1, #1            ; IF_GLINT
2:  ldr x9, [x19, #SK_COMP]
    cbz x9, 9f
    mov x0, x19
    bl _item_enchanted
    orr w22, w22, w0
    CSTR x1, "minecraft:enchantment_glint_override"
    bl 8f
    cbz w0, 3f
    mov x0, sp
    bl _nbtr_int
    cmp w0, #0
    cset w22, ne
3:  CSTR x1, "minecraft:dyed_color"
    bl 8f
    cbz w0, 4f
    mov x0, sp
    bl _nbtr_int
    orr w0, w0, #0xff000000
    b 5f
4:  mov x0, x19
    bl potion_color
5:  str w0, [x21, #IQ_COLOR]
    CSTR x1, "minecraft:trim"
    bl 8f
    cmp w0, #10
    b.ne 9f
    mov x0, sp
    mov x1, sp
    CSTR x2, "material"
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    ADR x1, trim_name
    mov w2, #64
    bl _nbtr_str
    cmp w0, #0
    b.le 9f
    ADR x1, trim_name
    str x1, [x21, #IQ_TRIM]
9:  mov w0, w22
    LEAVE
8:  mov x28, x30                    ; component x1 -> [sp], its type
    mov x0, x19
    mov x2, sp
    bl _item_comp_get
    ret x28

; _gui_item_query(const SK*) -> x0 IQ* until the next call, w1 1 if it has the glint. For _entm_set_query
FN _gui_item_query
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl item_query
    mov w1, w0
    ADR x0, iq_buf
    ldp x29, x30, [sp], #16
    ret

; potion_color(x0 SK*) -> w0 ARGB, or 0: the default. horizon-world/src/potions.rs effects_color,
; game/interface/item_draw.rs potion_effect_color. Potion lists: docs/PARITY-pack.md SEC_RECDATA
potion_color:
    ENTER 256
    mov x19, x0
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    movi d8, #0                     ; red, green sums
    mov x20, #0
    mov x21, #0
    mov x22, #0
    mov w23, #0                     ; weight
    cmp w0, #8
    b.eq 2f
    cmp w0, #10
    b.ne 8f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_color"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #48
    bl _nbtr_int
    orr w0, w0, #0xff000000
    LEAVE
1:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_effects"
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #96                 ; iterator
    add x1, sp, #48
    bl _nbtr_iter
3:  add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 4f
    cmp w0, #10
    b.ne 3b
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "show_particles"
    bl _nbtr_get
    cbz w0, 6f
    add x0, sp, #48
    bl _nbtr_int
    cbz x0, 3b
6:  mov w24, #0
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "amplifier"
    bl _nbtr_get
    cbz w0, 5f
    add x0, sp, #48
    bl _nbtr_int
    and w24, w0, #0xff
5:  add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 3b
    add x0, sp, #48
    add x1, sp, #176
    mov w2, #80
    bl _nbtr_str
    add x0, sp, #176
    bl _eff_find
    mov w1, w24
    bl 7f
    b 3b
4:  mov x0, sp
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #8
    b.ne 6f
2:  mov x0, sp                      ; the potion's own effects
    add x1, sp, #176
    mov w2, #80
    bl _nbtr_str
    CSTR x0, "minecraft:potion"
    add x1, sp, #176
    bl _reg_find
    tbnz w0, #31, 6f
    mov w24, w0
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    cbz x0, 6f
    mov x25, x0
    ldr w9, [x25, #4]
    cbz w9, 6f
    add x9, x25, w9, uxtw #2
    ldr w10, [x9], #4
    cmp w24, w10
    b.hs 6f
    ldr w9, [x9, w24, uxtw #2]
    cbz w9, 6f
    add x25, x25, w9, uxtw #2
    ldr w26, [x25], #4
3:  cbz w26, 6f
    ldr w0, [x25]
    ldr w1, [x25, #8]
    bl 7f
    add x25, x25, #16
    sub w26, w26, #1
    b 3b
6:  cbz w23, 8f
    udiv w20, w20, w23
    udiv w21, w21, w23
    udiv w22, w22, w23
    mov w0, #0xff000000
    bfi w0, w20, #16, #8
    bfi w0, w21, #8, #8
    bfi w0, w22, #0, #8
    LEAVE
8:  mov w0, #0
    LEAVE
7:  mov x28, x30                    ; adds effect w0 with amplifier w1
    tbnz w0, #31, 9f
    mov w27, w1
    bl effect_rec
    cbz x0, 9f
    ldr w9, [x0, #EF_COLOR]
    add w10, w27, #1
    ubfx w11, w9, #16, #8
    madd w20, w11, w10, w20
    ubfx w11, w9, #8, #8
    madd w21, w11, w10, w21
    and w11, w9, #0xff
    madd w22, w11, w10, w22
    add w23, w23, w10
9:  ret x28

; effect_rec(w0 id) -> EF* or 0
effect_rec:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_EFFECTS
    add x1, sp, #24
    bl _pack_sec
    cbz x0, 1f
    ldr w9, [sp, #16]
    lsl x10, x9, #4
    ldr x11, [sp, #24]
    add x12, x10, #EF_SIZE
    cmp x12, x11
    add x0, x0, x10
    csel x0, x0, xzr, ls
1:  ldp x29, x30, [sp], #32
    ret

; pose_of_gt(w0 x, w1 y) fills pm_buf from gt_buf: translation, rotation XYZ, scale about the middle
pose_of_gt:
    ENTER 32
    scvtf s8, w0
    scvtf s9, w1
    ADR x21, gt_buf
    mov w23, #0
1:  ldr s0, [x21, w23, uxtw #2]
    MOV32 w9, 0x3c8efa35            ; pi / 180
    fmov s1, w9
    fmul s0, s0, s1
    bl ___sincosf_stret
    add x9, sp, x23, lsl #3
    stp s0, s1, [x9]
    add w23, w23, #1
    cmp w23, #3
    b.lo 1b
    ldp s0, s1, [sp]                ; sx cx
    ldp s2, s3, [sp, #8]            ; sy cy
    ldp s4, s5, [sp, #16]           ; sz cz
    fmul s16, s3, s5                ; row 0: cy cz, -cy sz, sy
    fnmul s17, s3, s4
    fmov s18, s2
    fmul s6, s0, s2                 ; row 1: cx sz + sx sy cz, cx cz - sx sy sz, -sx cy
    fmul s19, s1, s4
    fmadd s19, s6, s5, s19
    fmul s20, s1, s5
    fmsub s20, s6, s4, s20
    fnmul s21, s0, s3
    fmul s6, s1, s2                 ; row 2: sx sz - cx sy cz, sx cz + cx sy sz, cx cy
    fmul s22, s0, s4
    fmsub s22, s6, s5, s22
    fmul s23, s0, s5
    fmadd s23, s6, s4, s23
    fmul s24, s1, s3
    ldp s25, s26, [x21, #GT_SCALE]
    ldr s27, [x21, #GT_SCALE+8]
    ldp s28, s29, [x21, #GT_TRANS]
.irp r, 16, 19, 22
    fmul s\r, s\r, s25
.endr
.irp r, 17, 20, 23
    fmul s\r, s\r, s26
.endr
.irp r, 18, 21, 24
    fmul s\r, s\r, s27
.endr
    fmov s7, #8.0                   ; about (8, 8, 8)
    fadd s0, s16, s17
    fadd s0, s0, s18
    fmsub s28, s0, s7, s28
    fadd s0, s19, s20
    fadd s0, s0, s21
    fmsub s29, s0, s7, s29
    fadd s28, s28, s8
    fadd s28, s28, s7
    fsub s29, s9, s29
    fadd s29, s29, s7
    b pose_put

; pose_of_il(x0 f32[16] column-major, blocks; w1 x, w2 y) fills pm_buf
pose_of_il:
    ENTER 0
    scvtf s8, w1
    scvtf s9, w2
    ldp s16, s19, [x0]
    ldr s22, [x0, #8]
    ldp s17, s20, [x0, #16]
    ldr s23, [x0, #24]
    ldp s18, s21, [x0, #32]
    ldr s24, [x0, #40]
    ldp s0, s1, [x0, #48]
    fmov s7, #16.0
    fmov s6, #8.0
    fadd s8, s8, s6
    fadd s9, s9, s6
    fmadd s28, s0, s7, s8
    fmsub s29, s1, s7, s9
pose_put:
    fneg s19, s19                   ; y goes down
    fneg s20, s20
    fneg s21, s21
    ADR x9, pm_buf
    stp s16, s17, [x9]
    stp s18, s28, [x9, #8]
    stp s19, s20, [x9, #16]
    stp s21, s29, [x9, #24]
    stp s22, s23, [x9, #32]
    str s24, [x9, #40]
    LEAVE

; draw_quads(w0 count, w1 light: 0 block, 1 flat, 2 entity in a GUI, w2 slot x, w3 slot y, w4 1 = glint): poses qv_buf and qn_buf by
; pm_buf, drops back faces, draws far to near with vanilla's two lights
draw_quads:
    ENTER 16
    mov w22, w0
    stp w2, w3, [sp]
    str w4, [sp, #8]
    ADR x10, lights_3d
    ADR x11, lights_flat
    cmp w1, #0
    csel x21, x10, x11, eq
    ADR x10, lights_ui
    cmp w1, #2
    csel x21, x10, x21, eq
    ADR x9, pm_buf
    ldp s16, s17, [x9]
    ldp s18, s28, [x9, #8]
    ldp s19, s20, [x9, #16]
    ldp s21, s29, [x9, #24]
    ldp s22, s23, [x9, #32]
    ldr s24, [x9, #40]
    ADR x20, qv_buf
    ADR x27, qn_buf
    ADR x23, qv_pos
    ADR x24, qv_order
    mov w25, #0                     ; kept
    mov w26, #0
1:  add x28, x27, x26, lsl #4       ; normal
    ldp s0, s1, [x28]
    ldp s2, s3, [x28, #8]
    fmul s4, s22, s0
    fmadd s4, s23, s1, s4
    fmadd s4, s24, s2, s4           ; z
    fmov w9, s3
    cbnz w9, 2f
    fcmp s4, #0.0
    b.le 8f
2:  fmul s5, s16, s0
    fmadd s5, s17, s1, s5
    fmadd s5, s18, s2, s5
    fmul s6, s19, s0
    fmadd s6, s20, s1, s6
    fmadd s6, s21, s2, s6
    fmul s0, s4, s4
    fmadd s0, s5, s5, s0
    fmadd s0, s6, s6, s0
    fsqrt s0, s0
    fcmp s0, #0.0
    b.le 8f
    ; light: min(1, 0.4 + 0.6 (max(0, n.a) + max(0, n.b)))
    movi d3, #0
    ldp s1, s2, [x21]
    ldp s7, s30, [x21, #8]
    ldp s31, s27, [x21, #16]
    fmul s1, s1, s5
    fmadd s1, s2, s6, s1
    fmadd s1, s7, s4, s1
    fmax s1, s1, s3
    fmul s2, s30, s5
    fmadd s2, s31, s6, s2
    fmadd s2, s27, s4, s2
    fmax s2, s2, s3
    fadd s1, s1, s2
    fdiv s1, s1, s0
    MOV32 w12, 0x3f19999a           ; 0.6
    fmov s0, w12
    MOV32 w12, 0x3ecccccd           ; 0.4
    fmov s2, w12
    fmadd s1, s1, s0, s2
    fmov s0, #1.0
    fmin s1, s1, s0
    add x9, x20, x26, lsl #7
    add x10, x23, x26, lsl #6
    str s1, [x28, #12]              ; the shade replaces the flag
    movi d30, #0
    mov w11, #4
6:  ldp s0, s1, [x9, #QV_X]
    ldr s2, [x9, #QV_Z]
    fmadd s3, s16, s0, s28
    fmadd s3, s17, s1, s3
    fmadd s3, s18, s2, s3
    fmadd s4, s19, s0, s29
    fmadd s4, s20, s1, s4
    fmadd s4, s21, s2, s4
    fmul s5, s22, s0
    fmadd s5, s23, s1, s5
    fmadd s5, s24, s2, s5
    stp s3, s4, [x10]
    str s5, [x10, #8]
    fadd s30, s30, s5
    add x9, x9, #QV_SIZE
    add x10, x10, #16
    subs w11, w11, #1
    b.ne 6b
    mov w11, w25                    ; insertion sort, stable
7:  cbz w11, 3f
    sub w12, w11, #1
    ldr x13, [x24, w12, uxtw #3]
    fmov s1, w13
    MOV32 w14, 0x3a800000           ; layers of one flat item share a plane
    fmov s2, w14
    fadd s2, s30, s2
    fcmp s1, s2
    b.ls 3f
    str x13, [x24, w11, uxtw #3]
    mov w11, w12
    b 7b
3:  fmov w12, s30
    orr x12, x12, x26, lsl #32
    str x12, [x24, w11, uxtw #3]
    add w25, w25, #1
8:  add w26, w26, #1
    cmp w26, w22
    b.lo 1b
    cbz w25, 9f
    mov w5, #0
    ldr w9, [sp, #8]
    cbz w9, 4f
    bl glint_word
    mov w5, w0
4:  mov w28, w5
    mov w26, #0
5:  ldr x9, [x24, w26, uxtw #3]
    lsr x9, x9, #32
    add x1, x20, x9, lsl #7
    add x0, x23, x9, lsl #6
    add x10, x27, x9, lsl #4
    ldr s6, [x10, #12]
    ldr w12, [x1, #QV_COLOR]
    and w2, w12, #0xff000000
.irp at, 0, 8, 16
    ubfx w14, w12, #\at, #8
    ucvtf s0, w14
    fmul s0, s0, s6
    fcvtzu w14, s0
    orr w2, w2, w14, lsl #\at
.endr
    ldp w3, w4, [sp]
    mov w5, w28
    bl item_quad
    add w26, w26, #1
    cmp w26, w25
    b.lo 5b
9:  LEAVE

; glint_word() -> w0: how far the glint has moved (12 bits each way) and its strength, what HL_GLINT wants
; as a color. item_render.rs Glint::uv, scale 8
glint_word:
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    MOV32 w10, 1000000
    udiv x9, x9, x10
    ucvtf d0, x9
    ADR x10, _gui_glint
    ldp s1, s2, [x10]
    fcvt d1, s1
    fmul d0, d0, d1
    fmov d1, #8.0
    fmul d0, d0, d1
    fcvtzu x9, d0
    MOV32 w10, 110000
    udiv x11, x9, x10
    msub x11, x11, x10, x9
    lsl x11, x11, #12
    udiv x11, x11, x10
    MOV32 w10, 30000
    udiv x12, x9, x10
    msub x12, x12, x10, x9
    lsl x12, x12, #12
    udiv x12, x12, x10
    orr w0, w11, w12, lsl #12
    MOV32 w10, 0x437f0000           ; 255
    fmov s0, w10
    fmul s2, s2, s0
    fcvtnu w10, s2
    orr w0, w0, w10, lsl #24
    ret

; item_quad(x0 four posed corners, x1 their QV, w2 color, w3 slot x, w4 slot y, w5 glint word or 0). Dropped when the slot is
; wholly outside the clip rectangle, cut when a part of it is.
item_quad:
    ADR x9, _gui
    lsr w10, w2, #24
    ldr s0, [x9, #GU_ALPHA]
    ucvtf s1, w10
    fmul s1, s1, s0
    fcvtnu w10, s1
    cbz w10, 9f
    bfi w2, w10, #24, #8
    ldp x10, x11, [x9]
    add x12, x10, #8*HV_SIZE
    cmp x12, x11
    b.hi 8f
    ldp s0, s1, [x9, #GU_CLIP]
    ldp s2, s3, [x9, #GU_CLIP+8]
    scvtf s4, w3
    scvtf s5, w4
    ldr s6, [x9, #GU_M]
    ldr s7, [x9, #GU_M+16]
    fmadd s4, s4, s6, s7
    ldr s6, [x9, #GU_M+12]
    ldr s7, [x9, #GU_M+20]
    fmadd s5, s5, s6, s7
    fcmp s4, s2
    b.pl 9f
    fcmp s5, s3
    b.pl 9f
    fcmp s4, s0
    cset w15, mi                    ; 1 = it is cut
    fcmp s5, s1
    csinc w15, w15, wzr, pl
    fmov s6, #16.0
    fadd s5, s5, s6
    fadd s4, s4, s6
    fcmp s5, s1
    b.ls 9f
    fcmp s4, s0
    b.ls 9f
    fcmp s4, s2
    csinc w15, w15, wzr, le
    fcmp s5, s3
    csinc w15, w15, wzr, le
    ldr w12, [x1, #QV_LAYER]
    mov w13, #4
    ldp s0, s1, [x9, #GU_M]
    ldp s2, s3, [x9, #GU_M+8]
    ldp s4, s5, [x9, #GU_M+16]
    ldr s6, [x9, #GU_SCALE]
1:  ldp s7, s30, [x0], #16
    fmadd s31, s0, s7, s4
    fmadd s31, s2, s30, s31
    fmul s31, s31, s6
    str s31, [x10, #HV_X]
    fmadd s31, s1, s7, s5
    fmadd s31, s3, s30, s31
    fmul s31, s31, s6
    str s31, [x10, #HV_Y]
    ldr x14, [x1, #QV_U]
    str x14, [x10, #HV_U]
    stp w2, w12, [x10, #HV_COLOR]
    add x1, x1, #QV_SIZE
    add x10, x10, #HV_SIZE
    subs w13, w13, #1
    b.ne 1b
    cbz w5, 3f
    MOV32 w12, HL_GUI|HL_GLINT
    mov w13, #4
2:  sub x11, x10, #4*HV_SIZE
    ldr q0, [x11]
    str q0, [x10]
    stp w5, w12, [x10, #HV_COLOR]
    add x10, x10, #HV_SIZE
    subs w13, w13, #1
    b.ne 2b
3:  cbnz w15, cut_quads
    str x10, [x9]
9:  ret
8:  ldr w10, [x9, #GU_LOST]
    add w10, w10, #1
    str w10, [x9, #GU_LOST]
    ret
; cut_quads(x10 behind the quads written from GU_NEXT on, at most two): cuts each at the clip rectangle. What is left of one has
; up to eight corners, that is three quads
.set CQ_FROM, 0                     ; the quads
.set CQ_A, 2*4*HV_SIZE              ; corners {x, y, u, v} before and after an edge
.set CQ_B, CQ_A+9*16
.set CQ_SIZE, CQ_B+9*16
cut_quads:
    ENTER CQ_SIZE
    ADR x19, _gui
    ldr x20, [x19, #GU_NEXT]        ; where they are written again
    sub x21, x10, x20
    mov x0, sp
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr s8, [x19, #GU_SCALE]
    ldr q9, [x19, #GU_CLIP]
    fmul v9.4s, v9.4s, v8.s[0]      ; x0 y0 x1 y1 in pixels, as the corners are
    mov x22, sp
    add x21, sp, x21
1:  add x0, sp, #CQ_A
    add x1, sp, #CQ_B
    ldp w23, w24, [x22, #HV_COLOR]
.irp c, 0, 1, 2, 3
    ldr q0, [x22, #\c*HV_SIZE]
    str q0, [x0, #\c*16]
.endr
    mov w2, #4                      ; corners
    mov w3, #0                      ; edge
2:  mov w4, #0                      ; corners behind it
    mov w5, #0
    mov v6.16b, v9.16b
    and w6, w3, #1                  ; 0 x, 1 y
    ADR x7, cq_side
    ldr s7, [x7, w3, uxtw #2]       ; 1 = more is inside, -1 = less
    str q6, [sp, #CQ_FROM]          ; the first quad has been read
    mov x8, sp
    ldr s6, [x8, w3, uxtw #2]       ; its bound
3:  add w7, w5, #1
    cmp w7, w2
    csel w7, w7, wzr, lo
    add x9, x0, w5, uxtw #4
    add x10, x0, w7, uxtw #4
    ldr q0, [x9]
    ldr q1, [x10]
    ldr s2, [x9, w6, uxtw #2]
    ldr s3, [x10, w6, uxtw #2]
    fsub s2, s2, s6
    fsub s3, s3, s6
    fmul s2, s2, s7
    fmul s3, s3, s7
    fcmp s2, #0.0
    cset w9, ge
    b.lt 4f
    str q0, [x1, w4, uxtw #4]
    add w4, w4, #1
4:  fcmp s3, #0.0
    cset w10, ge
    cmp w9, w10
    b.eq 5f
    fsub s3, s2, s3
    fdiv s2, s2, s3
    fsub v1.4s, v1.4s, v0.4s
    fmla v0.4s, v1.4s, v2.s[0]
    str q0, [x1, w4, uxtw #4]
    add w4, w4, #1
5:  add w5, w5, #1
    cmp w5, w2
    b.lo 3b
    mov w2, w4
    mov x9, x0
    mov x0, x1
    mov x1, x9
    cmp w2, #3
    b.lo 8f
    add w3, w3, #1
    cmp w3, #4
    b.lo 2b
    ; a fan from the first corner
    mov w3, #1
6:  add w9, w3, #1
    cmp w9, w2
    b.hs 8f
    ldr x10, [x19, #GU_END]
    cmp x20, x10
    b.hs 7f
    add w10, w3, #2
    sub w11, w2, #1
    cmp w10, w11
    csel w10, w10, w11, lo
    ldr q0, [x0]
    ldr q1, [x0, w3, uxtw #4]
    ldr q2, [x0, w9, uxtw #4]
    ldr q3, [x0, w10, uxtw #4]
.irp c, 0, 1, 2, 3
    str q\c, [x20, #\c*HV_SIZE]
    stp w23, w24, [x20, #\c*HV_SIZE+HV_COLOR]
.endr
    add x20, x20, #4*HV_SIZE
    add w3, w3, #2
    b 6b
7:  ldr w10, [x19, #GU_LOST]
    add w10, w10, #1
    str w10, [x19, #GU_LOST]
8:  add x22, x22, #4*HV_SIZE
    cmp x22, x21
    b.lo 1b
    str x20, [x19, #GU_NEXT]
    LEAVE
.section __TEXT,__const
.p2align 2
cq_side: .float 1, 1, -1, -1
.text

; _gui_tile_of(w0 tile id of model.s) -> SR* of its picture, never NULL. An animated one moves with _gui_anim
FN _gui_tile_of
tile_of:
    ENTER 0
    mov w19, w0
    ubfx w9, w19, #14, #2
    cmp w9, #3
    b.eq 8f
    ADR x20, tile_sr
    add x20, x20, w19, uxtw #2
    ldr w9, [x20]
    ADR x21, tex_recs
    cbz w9, 1f
    sub w9, w9, #1
    add x0, x21, x9, lsl #5
    LEAVE
1:  mov w0, w19
    bl _model_tile_info
    cbz x0, 8f
    mov x22, x0
    ldr x0, [x22, #TI_NAME]
    bl _gui_texd
    mov x23, x0
    ldrh w9, [x23, #SR_W]
    cbnz w9, 3f
    ; no file of that name (armour trims are mixed at start): take model.s's picture
    ubfx w24, w19, #14, #2
    ADR x25, tile_all
    add x25, x25, w24, uxtw #3
    ldr x26, [x25]
    cbnz x26, 2f
    sub sp, sp, #16
    mov x0, sp
    bl _model_tiles
    ldr w9, [sp, w24, uxtw #2]
    add sp, sp, #16
    cbz w9, 8f
    mov w26, w9
    mov w0, w24
    bl _model_tile_side             ; 16, 16 and 64, larger with resource packs
    mul w10, w0, w0
    lsl w10, w10, #2
    umull x0, w26, w10
    bl _rt_alloc
    mov x26, x0
    str x26, [x25]
    mov w0, w24
    mov x1, x26
    bl _model_tile_rgba
2:  bl new_rec
    cbz x0, 8f
    mov x23, x0
    mov w0, w24
    bl _model_tile_side
    mov w27, w0
    mov w0, w27
    mov w1, w27
    mov x2, x23
    bl _gui_blank
    cbz x0, 8f
    mul w9, w27, w27
    lsl w9, w9, #2
    and w10, w19, #0x3fff
    umaddl x1, w9, w10, x26
    mov w2, w27
    mov x3, x23
    bl put_square
    b 4f
3:  ldrh w9, [x22, #TI_W]           ; the first frame of a strip
    ldrh w10, [x22, #TI_H]
    ldrh w11, [x23, #SR_H]
    cbz w10, 4f
    cmp w10, w11
    b.hs 4f
    bl new_rec
    cbz x0, 8f
    ldr x9, [x23]
    str x9, [x0]
    ldrh w10, [x22, #TI_H]
    strh w10, [x0, #SR_H]
    mov x23, x0
4:  sub x9, x23, x21
    lsr x9, x9, #5
    add w9, w9, #1
    str w9, [x20]
    mov x0, x23
    LEAVE
8:  ADR x0, tex_none
    LEAVE

; put_square(x0 atlas pixels, x1 RGBA, w2 side, x3 SR*): copies it there
put_square:
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w2
1:  mov x0, x19
    mov x1, x20
    lsl w2, w21, #2
    bl _memcpy
    add x19, x19, #AT_SIZE*4
    add x20, x20, w21, uxtw #2
    subs w23, w23, #1
    b.ne 1b
    mov x0, x22
    bl _gui_touch
    LEAVE

; _gui_anim(ctx, w1 tile id, x2 rgba, w3 side): a callback for _model_animate. Changes the tiles this
; atlas holds. Call it on the main thread.
FN _gui_anim
    ENTER 0
    cmp w1, #3*16384
    b.hs 9f
    ADR x9, tile_sr
    ldr w9, [x9, w1, uxtw #2]
    cbz w9, 9f
    sub w9, w9, #1
    ADR x10, tex_recs
    add x19, x10, x9, lsl #5
    mov x20, x2
    mov w21, w3
    ldrh w22, [x19, #SR_W]
    ldrh w23, [x19, #SR_H]
    ldrh w9, [x19, #SR_X]
    ldrh w10, [x19, #SR_Y]
    mov w11, #AT_SIZE
    madd w9, w10, w11, w9
    ADR x10, at_pixels
    ldr x10, [x10]
    cbz x10, 9f
    add x24, x10, w9, uxtw #2
    mov w9, #0
1:  mul w10, w9, w21                ; nearest texel of a 64 square that was stretched
    udiv w10, w10, w23
    mul w10, w10, w21
    add x10, x20, w10, uxtw #2
    mov w11, #0
2:  mul w12, w11, w21
    udiv w12, w12, w22
    ldr w12, [x10, w12, uxtw #2]
    str w12, [x24, w11, uxtw #2]
    add w11, w11, #1
    cmp w11, w22
    b.lo 2b
    add x24, x24, #AT_SIZE*4
    add w9, w9, #1
    cmp w9, w23
    b.lo 1b
    mov x0, x19
    bl _gui_touch
9:  LEAVE

; layer_quads(x0 IL*) -> w0 quads in qv_buf, qn_buf
layer_quads:
    ENTER 0
    mov x19, x0
    ldr x20, [x19, #IL_QUADS]
    ldr w21, [x19, #IL_COUNT]
    mov w9, #MAX_QV
    cmp w21, w9
    csel w21, w21, w9, lo
    mov w22, #0
    ADR x23, qv_buf
    ADR x24, qn_buf
    fmov s8, #16.0
1:  cbz w21, 9f
    ldrh w0, [x20, #QD_TILE]
    bl tile_of
    ldrh w9, [x0, #SR_W]
    cbz w9, 7f
    ldrh w10, [x0, #SR_H]
    ldrh w11, [x0, #SR_X]
    ldrh w12, [x0, #SR_Y]
    ucvtf s4, w9
    ucvtf s5, w10
    ucvtf s6, w11
    ucvtf s7, w12
    ldrsb w9, [x20, #QD_TINT]
    mov w13, #-1
    tbnz w9, #31, 2f
    cmp w9, #8
    b.hs 2f
    add x10, x19, #IL_TINTS
    ldr w13, [x10, w9, uxtw #2]
    rev w13, w13                    ; ARGB to RGBA in memory order
    ror w13, w13, #8
2:  ldrb w9, [x20, #QD_LAYER]
    cmp w9, #RL_TRANS
    b.eq 3f
    orr w13, w13, #0xff000000
3:  MOV32 w14, HL_GUI
    mov x9, x20
    add x10, x20, #QD_UV
    mov w15, #4
4:  ldp s0, s1, [x9], #8
    ldr s2, [x9], #4
    fmul s0, s0, s8
    fmul s1, s1, s8
    fmul s2, s2, s8
    stp s0, s1, [x23, #QV_X]
    str s2, [x23, #QV_Z]
    ldp s0, s1, [x10], #8
    fmadd s0, s0, s4, s6
    fmadd s1, s1, s5, s7
    stp s0, s1, [x23, #QV_U]
    stp w13, w14, [x23, #QV_COLOR]
    add x23, x23, #QV_SIZE
    subs w15, w15, #1
    b.ne 4b
    ldrb w9, [x20, #QD_FACE]
    bl face_of
    str q0, [x24], #16
    add w22, w22, #1
7:  add x20, x20, #QD_SIZE
    sub w21, w21, #1
    b 1b
9:  mov w0, w22
    LEAVE
face_of:                            ; w9 FACE_* -> q0 its normal, w 0. Clobbers x9, x10
    ADR x10, face_normal
    cmp w9, #6
    csel w9, w9, wzr, lo
    add w9, w9, w9, lsl #1
    add x10, x10, w9, uxtw #2
    ldr d0, [x10]
    ldr s1, [x10, #8]
    mov v0.d[1], v1.d[0]
    ret

; ---- cuboid models from the pack (SEC_ENTMODELS, docs/PARITY-entmodel.md): the items a block entity
; renderer draws, and the player's figure. item_render/special.rs, mobs/render.rs

.set EH_MODELS, 8                   ; u32 count, offset; then parts, quads, names; strings at 64
.set EH_PARTS, 16
.set EH_QUADS, 24
.set EH_NAMES, 32
.set EH_STRS, 64
.set EP_PARENT, 38
.set EP_NAME, 36
.set EP_QUAD, 40
.set EP_NQUADS, 44
.set EP_SIZE, 48
.set EQ_SIZE, 96
.set MAX_EPART, 48
.set MAX_OV, 16
; OV: part name (cstr), field of its pose (x y z xRot yRot zRot xs ys zs), value
.set OV_SIZE, 16
.zerofill __DATA,__bss,ov_n,4,2
.zerofill __DATA,__bss,ov_buf,MAX_OV*OV_SIZE,3
.zerofill __DATA,__bss,ep_mx,MAX_EPART*48,4         ; affine, 3 rows of 4, in 1/16 block

.section __TEXT,__const
.p2align 4
aff_one:
    .float 1, 0, 0, 0,  0, 1, 0, 0,  0, 0, 1, 0
; Lighting.Entry ENTITY_IN_UI with y down and z to the viewer: perspective.rs entity_in_ui_shade
lights_ui:
    .float 0.14002801, -0.70014004, 0.70014004,  -0.19611613, -0.98058068, 0
; DyeColor.getTextureDiffuseColor: horizon-client-render/src/block_entity_render.rs DYES
dyes:
.irp d, white,orange,magenta,light_blue,yellow,lime,pink,gray,light_gray,cyan,purple,blue,brown,green,red,black
1:  .asciz "\d"
    .space 12 - (. - 1b)
.endr
.p2align 2
dye_rgb:
    .long 0xF9FFFE, 0xF9801D, 0xC74EBD, 0x3AB3DA, 0xFED83D, 0x80C71F, 0xF38BAA, 0x474F52
    .long 0x9D9D97, 0x169C9C, 0x8932B8, 0x3C44AA, 0x835432, 0x5E7C16, 0xB02E26, 0x1D1D21
.text

.macro OV part, field, reg          ; one more pose change. Clobbers x9-x12
    CSTR x11, "\part"
    mov w12, #\field
    fmov s0, \reg
    bl ov_add
.endm
ov_add:
    ADR x9, ov_n
    ldr w10, [x9]
    cmp w10, #MAX_OV
    b.hs 1f
    add w13, w10, #1
    str w13, [x9]
    ADR x9, ov_buf
    add x9, x9, w10, uxtw #4
    str x11, [x9]
    str w12, [x9, #8]
    str s0, [x9, #12]
1:  ret

; aff_pose(x0 f32[12] parent, x1 f32[9] pose, x2 f32[12] out): parent T Rz Ry Rx S
aff_pose:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr s0, [x20, #12]
    bl ___sincosf_stret
    fmov s8, s0                     ; sx cx
    fmov s9, s1
    ldr s0, [x20, #16]
    bl ___sincosf_stret
    fmov s10, s0                    ; sy cy
    fmov s11, s1
    ldr s0, [x20, #20]
    bl ___sincosf_stret
    fmov s12, s0                    ; sz cz
    fmov s13, s1
    ldp s16, s17, [x20, #24]
    ldr s18, [x20, #32]
    ldp s19, s20, [x20]
    ldr s21, [x20, #8]
    fmul s22, s10, s8               ; sy sx
    fmul s23, s10, s9               ; sy cx
    fmul s0, s13, s11
    fmul s1, s13, s22
    fmsub s1, s12, s9, s1
    fmul s2, s13, s23
    fmadd s2, s12, s8, s2
    fmul s3, s12, s11
    fmul s4, s12, s22
    fmadd s4, s13, s9, s4
    fmul s5, s12, s23
    fmsub s5, s13, s8, s5
    fneg s6, s10
    fmul s7, s11, s8
    fmul s24, s11, s9
    fmul s0, s0, s16
    fmul s3, s3, s16
    fmul s6, s6, s16
    fmul s1, s1, s17
    fmul s4, s4, s17
    fmul s7, s7, s17
    fmul s2, s2, s18
    fmul s5, s5, s18
    fmul s24, s24, s18
    ins v0.s[1], v1.s[0]
    ins v0.s[2], v2.s[0]
    ins v0.s[3], v19.s[0]
    ins v3.s[1], v4.s[0]
    ins v3.s[2], v5.s[0]
    ins v3.s[3], v20.s[0]
    ins v6.s[1], v7.s[0]
    ins v6.s[2], v24.s[0]
    ins v6.s[3], v21.s[0]
    b aff_put
; aff_mul(x0 a, x1 b, x2 out): out = a b
aff_mul:
    ENTER 32
    mov x19, x0
    mov x21, x2
    ldp q0, q3, [x1]
    ldr q6, [x1, #32]
aff_put:
    mov w9, #3
1:  ldr q16, [x19], #16
    fmul v17.4s, v0.4s, v16.s[0]
    fmla v17.4s, v3.4s, v16.s[1]
    fmla v17.4s, v6.4s, v16.s[2]
    movi v18.2d, #0
    ins v18.s[3], v16.s[3]
    fadd v17.4s, v17.4s, v18.4s
    str q17, [x21], #16
    subs w9, w9, #1
    b.ne 1b
    LEAVE

.zerofill __DATA,__bss,sp_stack,8,3             ; const SK* whose special model is drawn
.zerofill __DATA,__bss,only_part,8,3            ; cstr: add_model takes the quads of this part alone. 0 = all
; add_model(x0 cstr "chest#main", x1 SR*, w2 color, w3 quads so far, x4 f32[12] root or NULL) -> w0 quads.
; Uses the pose changes of ov_buf.
add_model:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    ADR x9, aff_one
    cmp x4, #0
    csel x23, x4, x9, ne
    ldrh w9, [x20, #SR_W]
    cbz w9, 9f
    mov w0, #SEC_ENTMODELS
    add x1, sp, #0
    bl _pack_sec
    cbz x0, 9f
    mov x24, x0
    ldr x9, [sp]
    cmp x9, #128
    b.lo 9f
    ldr w9, [x24]
    MOV32 w10, 0x4d544e45
    cmp w9, w10
    b.ne 9f
    ldp w26, w25, [x24, #EH_MODELS] ; sorted by name bytes
    add x25, x24, x25
    mov w27, #0
1:  cmp w27, w26
    b.hs 9f
    add w28, w27, w26
    lsr w28, w28, #1
    add x9, x25, w28, uxtw #4
    ldr w1, [x9]
    ldr w10, [x24, #EH_STRS+4]
    add x1, x1, x10
    add x1, x1, x24
    mov x0, x19
    bl _strcmp
    cbz w0, 2f
    cmp w0, #0
    csinc w27, w27, w28, lt
    csel w26, w28, w26, lt
    b 1b
2:  add x9, x25, w28, uxtw #4
    ldp w26, w27, [x9, #4]          ; parts, first part
    cmp w26, #MAX_EPART
    b.hi 9f
    ldr w9, [x24, #EH_PARTS+4]
    add x9, x9, x24
    mov w10, #EP_SIZE
    umaddl x25, w27, w10, x9
    mov w28, #0
3:  cmp w28, w26
    b.hs 9f
    ; pose with the changes
    ldp q0, q1, [x25]
    ldr s2, [x25, #32]
    stp q0, q1, [sp, #16]
    str s2, [sp, #48]
    str xzr, [sp, #56]              ; its name
    ldrh w9, [x25, #EP_NAME]
    ldr w10, [x24, #EH_NAMES]
    cmp w9, w10
    b.hs 5f
    ldr w10, [x24, #EH_NAMES+4]
    add x10, x10, x24
    ldr w27, [x10, x9, lsl #2]
    ldr w10, [x24, #EH_STRS+4]
    add x27, x27, x10
    add x27, x27, x24
    str x27, [sp, #56]
    str wzr, [sp, #8]
4:  ldr w9, [sp, #8]
    ADR x10, ov_n
    ldr w10, [x10]
    cmp w9, w10
    b.hs 5f
    add w10, w9, #1
    str w10, [sp, #8]
    ADR x10, ov_buf
    add x10, x10, w9, uxtw #4
    str x10, [sp]
    ldr x0, [x10]
    mov x1, x27
    bl _strcmp
    cbnz w0, 4b
    ldr x10, [sp]
    ldp w11, w12, [x10, #8]
    add x10, sp, #16
    str w12, [x10, w11, uxtw #2]
    b 4b
5:  ldrsh w9, [x25, #EP_PARENT]
    mov x0, x23
    tbnz w9, #31, 6f
    cmp w9, w28
    b.hs 9f
    ADR x0, ep_mx
    mov w10, #48
    umaddl x0, w9, w10, x0
6:  add x1, sp, #16
    ADR x2, ep_mx
    mov w10, #48
    umaddl x2, w28, w10, x2
    mov x27, x2
    bl aff_pose
    ADR x9, only_part
    ldr x0, [x9]
    cbz x0, 10f
    ldr x1, [sp, #56]
    cbz x1, 1f
    bl _strcmp
    cbnz w0, 1f
10: ; its quads
    ldrh w14, [x25, #EP_NQUADS]
    ldr w15, [x25, #EP_QUAD]
    ldr w9, [x24, #EH_QUADS+4]
    add x9, x9, x24
    mov w10, #EQ_SIZE
    umaddl x15, w15, w10, x9
    ldp q16, q17, [x27]
    ldr q18, [x27, #32]
    ldrh w9, [x20, #SR_X]
    ldrh w10, [x20, #SR_Y]
    ldrh w11, [x20, #SR_W]
    ldrh w12, [x20, #SR_H]
    ucvtf s20, w9
    ucvtf s21, w10
    ucvtf s22, w11
    ucvtf s23, w12
    fmov s24, #16.0
    ADR x9, qv_buf
    add x9, x9, x22, lsl #7
    ADR x10, qn_buf
    add x10, x10, w22, uxtw #4
7:  cbz w14, 1f
    cmp w22, #MAX_QV
    b.hs 9f
    ldp s0, s1, [x15, #80]
    ldr s2, [x15, #88]
.macro ROW out, m, w
    fmul \out, s0, \m\().s[0]
    fmla \out, s1, \m\().s[1]
    fmla \out, s2, \m\().s[2]
    .if \w
    mov s26, \m\().s[3]
    fadd \out, \out, s26
    .endif
.endm
    ROW s3, v16, 0
    ROW s4, v17, 0
    ROW s5, v18, 0
    stp s3, s4, [x10]
    mov w12, #1                     ; both sides show, as RenderType.entityCutoutNoCull
    str s5, [x10, #8]
    str w12, [x10, #12]
    add x10, x10, #16
    mov w13, #4
    MOV32 w12, HL_GUI
8:  ldp s0, s1, [x15]
    ldp s2, s6, [x15, #8]
    ldr s7, [x15, #16]
    fmul s0, s0, s24
    fmul s1, s1, s24
    fmul s2, s2, s24
    ROW s3, v16, 1
    ROW s4, v17, 1
    ROW s5, v18, 1
    stp s3, s4, [x9, #QV_X]
    str s5, [x9, #QV_Z]
    fmadd s6, s6, s22, s20
    fmadd s7, s7, s23, s21
    stp s6, s7, [x9, #QV_U]
    stp w21, w12, [x9, #QV_COLOR]
    add x15, x15, #20
    add x9, x9, #QV_SIZE
    subs w13, w13, #1
    b.ne 8b
    add x15, x15, #EQ_SIZE-80
    add w22, w22, #1
    sub w14, w14, #1
    b 7b
1:  add x25, x25, #EP_SIZE
    add w28, w28, #1
    b 3b
9:  mov w0, w22
    LEAVE

; name_in(x0 const NV*, x1 key inside a compound, x2 buffer, w3 room) -> x0 the id in it without "minecraft:", or 0:
; a string, or a compound that has it under that key
name_in:
    ENTER 48
    mov x19, x2
    mov w21, w3
    ldr w9, [x0, #16]
    cmp w9, #10
    b.ne 1f
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 8f
    mov x0, sp
1:  ldr w9, [x0, #16]
    cmp w9, #8
    b.ne 8f
    mov x1, x19
    mov w2, w21
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    mov x0, x19
    mov w1, #':'
    bl _strchr
    mov x22, x0
    mov x0, x19
    cbz x22, 9f
    strb wzr, [x22]
    CSTR x1, "minecraft"            ; another namespace is not in the game's jar
    bl _strcmp
    cbnz w0, 8f
    add x0, x22, #1
    b 9f
8:  mov x0, #0
9:  LEAVE

; add_over(x0 cstr model, x1 cstr texture kept for good or 0, x2 format, x3 its argument, w4 color, w5 quads so far)
; -> w0 quads: the model once more, over what is there
add_over:
    ENTER 224
    mov x19, x0
    mov w20, w4
    mov w21, w5
    mov x0, x1
    cbz x1, 1f
    bl _gui_tex
    b 2f
1:  str x3, [sp]
    add x0, sp, #16
    mov x1, #200
    bl _snprintf
    add x0, sp, #16
    bl _gui_texd
2:  mov x1, x0
    mov x0, x19
    mov w2, w20
    mov w3, w21
    mov x4, #0
    bl add_model
    LEAVE

; patterns(x0 cstr model, x1 cstr format, w2 quads so far) -> w0 quads: the banner_patterns of sp_stack, at most 16.
; special.rs pattern_layers, pattern_texture
patterns:
    ENTER 32+48+48+128
    mov x19, x0
    mov x20, x1
    mov w22, w2
    ADR x9, sp_stack
    ldr x0, [x9]
    CSTR x1, "minecraft:banner_patterns"
    add x2, sp, #32
    bl _item_comp_get
    cmp w0, #9
    b.ne 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
    mov w21, #16
1:  cbz w21, 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #10
    b.ne 1b
    sub w21, w21, #1
    add x0, sp, #32
    CSTR x1, "color"
    add x2, sp, #128
    mov w3, #64
    bl name_in
    cbz x0, 1b
    bl dye_color
    mov w23, w0
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "pattern"
    bl _nbtr_get
    cbz w0, 1b
    add x0, sp, #80
    CSTR x1, "asset_id"
    add x2, sp, #128
    mov w3, #128
    bl name_in
    cbz x0, 1b
    mov x3, x0
    mov x0, x19
    mov x1, #0
    mov x2, x20
    mov w4, w23
    mov w5, w22
    bl add_over
    mov w22, w0
    b 1b
9:  mov w0, w22
    LEAVE

; pot_sides(w0 quads so far) -> w0 quads: each side with the sherd it is made of. special.rs pot_sides, pot_side
pot_sides:
    ENTER 32+48+48+96
    mov w22, w0
    ADR x9, sp_stack
    ldr x0, [x9]
    CSTR x1, "minecraft:pot_decorations"
    add x2, sp, #32
    bl _item_comp_get
    mov w23, w0                     ; 9 a list: back, left, right, front. 10 a compound with these keys
    cmp w0, #9
    b.ne 1f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov w21, #0
2:  ADR x24, pot_names
    ldr x24, [x24, w21, uxtw #3]
    mov w0, #0
    cmp w23, #9
    b.eq 3f
    cmp w23, #10
    b.ne 4f
    add x0, sp, #80
    add x1, sp, #32
    mov x2, x24
    bl _nbtr_get
    b 4f
3:  mov x0, sp
    add x1, sp, #80
    bl _nbtr_next
4:  mov x25, #0                     ; the sherd
    cbz w0, 5f
    add x0, sp, #80
    CSTR x1, "id"
    add x2, sp, #128
    mov w3, #96
    bl name_in
    cbz x0, 5f
    mov x26, x0
    bl _strlen
    subs x9, x0, #14
    b.ls 5f
    add x27, x26, x9
    mov x0, x27
    CSTR x1, "_pottery_sherd"
    bl _strcmp
    cbnz w0, 5f                     ; a brick
    strb wzr, [x27]
    mov x25, x26
5:  ADR x9, only_part
    str x24, [x9]
    CSTR x0, "decorated_pot_sides#main"
    CSTR x1, "entity/decorated_pot/decorated_pot_side"
    cmp x25, #0
    csel x1, x1, xzr, eq
    CSTR x2, "entity/decorated_pot/%s_pottery_pattern"
    mov x3, x25
    mov w4, #-1
    mov w5, w22
    bl add_over
    mov w22, w0
    add w21, w21, #1
    cmp w21, #4
    b.lo 2b
    ADR x9, only_part
    str xzr, [x9]
    mov w0, w22
    LEAVE
.section __TEXT,__cstring,cstring_literals
pn_back: .asciz "back"
pn_left: .asciz "left"
pn_right: .asciz "right"
pn_front: .asciz "front"
.section __DATA,__const
.p2align 3
pot_names: .quad pn_back, pn_left, pn_right, pn_front
.text

; special(x0 IL*) -> w0 quads. item_render/special.rs submit, with what the stack sp_stack carries
special:
    ENTER 256
    mov x19, x0
    ADR x9, ov_n
    str wzr, [x9]
    ldr x20, [x19, #IL_SPECIAL]
    cbz x20, 9f
    ldr x21, [x19, #IL_SPARG]
    cbz x21, 1f
    ldrb w9, [x21]
    cbz w9, 1f
    mov x0, x21
    mov w1, #':'
    bl _strchr
    cbz x0, 1f
    add x21, x0, #1
1:  mov w22, #0
.macro KIND name, to
    CSTR x1, "\name"
    mov x0, x20
    bl _strcmp
    cbz w0, \to
.endm
.macro MODEL model, tex, color=-1
    CSTR x0, "\tex"
    bl _gui_tex
    mov x1, x0
    CSTR x0, "\model"
    mov w2, #\color
    mov w3, w22
    mov x4, #0
    bl add_model
    mov w22, w0
.endm
    KIND chest, 11f
    KIND shulker_box, 12f
    KIND banner, 13f
    KIND shield, 14f
    KIND head, 15f
    KIND player_head, 16f
    KIND trident, 17f
    KIND conduit, 18f
    KIND decorated_pot, 19f
    KIND copper_golem_statue, 20f
    b 9f
11: CSTR x2, "entity/chest/%s"
    bl 8f
    CSTR x0, "chest#main"
    b 7f
12: CSTR x2, "entity/shulker/%s"
    bl 8f
    mov x23, x0
    fmov s1, #24.0
    OV lid, 1, s1
    mov x0, x23
    mov x1, x0
    CSTR x0, "shulker_box#main"
    b 7f
13: movi d1, #0
    MOV32 w9, 0xbc00adfd            ; (-0.0125 + 0.01) pi
    fmov s1, w9
    OV flag, 3, s1
    MODEL "standing_banner#main", "entity/banner/banner_base"
    MODEL "standing_banner#flag", "entity/banner/banner_base"
    mov x0, x21
    bl dye_color
    mov w23, w0
    CSTR x0, "entity/banner/base"
    bl _gui_tex
    mov x1, x0
    CSTR x0, "standing_banner#flag"
    mov w2, w23
    mov w3, w22
    mov x4, #0
    bl add_model
    mov w2, w0
    CSTR x0, "standing_banner#flag"
    CSTR x1, "entity/banner/%s"
    bl patterns
    mov w22, w0
    b 9f
14: ADR x24, sp_stack
    ldr x24, [x24]
    mov x0, x24
    CSTR x1, "minecraft:banner_patterns"
    add x2, sp, #16
    bl _item_comp_get
    mov w23, #0
    cmp w0, #9
    b.ne 141f
    ldr w23, [sp, #16+20]           ; how many
141: mov x0, x24
    CSTR x1, "minecraft:base_color"
    add x2, sp, #16
    bl _item_comp_get
    cbz w0, 142f
    add x0, sp, #16
    mov x1, #0
    add x2, sp, #64
    mov w3, #64
    bl name_in
    mov w23, #1
    b 143f
142: mov x0, #0
    cbnz w23, 143f
    MODEL "shield#main", "entity/shield/shield_base_nopattern"
    b 9f
143: bl dye_color
    mov w23, w0
    MODEL "shield#main", "entity/shield/shield_base"
    CSTR x0, "shield#main"
    CSTR x1, "entity/shield/base"
    mov w4, w23
    mov w5, w22
    bl add_over
    mov w2, w0
    CSTR x0, "shield#main"
    CSTR x1, "entity/shield/%s"
    bl patterns
    mov w22, w0
    b 9f
15: cbz x21, 9f
    mov x20, x21
    KIND skeleton, 21f
    KIND wither_skeleton, 22f
    KIND zombie, 23f
    KIND creeper, 24f
    KIND dragon, 25f
    KIND piglin, 26f
    b 9f
21: MODEL "skeleton_skull#main", "entity/skeleton/skeleton"
    b 9f
22: MODEL "wither_skeleton_skull#main", "entity/skeleton/wither_skeleton"
    b 9f
23: MODEL "zombie_head#main", "entity/zombie/zombie"
    b 9f
24: MODEL "creeper_head#main", "entity/creeper/creeper"
    b 9f
25: MOV32 w9, 0x3e4ccccd            ; (sin 0 + 1) * 0.2
    fmov s1, w9
    OV jaw, 3, s1
    MODEL "dragon_skull#main", "entity/enderdragon/dragon"
    b 9f
26: MOV32 w9, 0xbf333333            ; -(1 + 2.5) * 0.2
    fmov s1, w9
    OV left_ear, 5, s1
    MOV32 w9, 0x3f333333
    fmov s1, w9
    OV right_ear, 5, s1
    MODEL "piglin_head#main", "entity/piglin/piglin"
    b 9f
16: ADR x9, _gui_skinfn
    ldr x9, [x9]
    cbz x9, 161f
    mov w0, #2
    ADR x1, sp_stack
    ldr x1, [x1]
    cbz x1, 161f
    blr x9
    mov x1, x0
    CSTR x0, "player_head#main"
    mov w2, #-1
    mov w3, w22
    mov x4, #0
    bl add_model
    mov w22, w0
    b 9f
161: MODEL "player_head#main", "entity/player/slim/steve"
    b 9f
17: MODEL "trident#main", "entity/trident/trident"
    b 9f
18: MODEL "conduit#shell", "entity/conduit/base"
    b 9f
19: MODEL "decorated_pot_base#main", "entity/decorated_pot/decorated_pot_base"
    mov w0, w22
    bl pot_sides
    mov w22, w0
    b 9f
20: movi d1, #0
    OV root, 1, s1
    MOV32 w9, 0x40490fdb            ; pi
    fmov s1, w9
    OV root, 5, s1
    CSTR x0, "entity/copper_golem/copper_golem"
    bl _gui_tex
    mov x23, x0
    ldr x20, [x19, #IL_SPARG2]
    cbz x20, 5f
    CSTR x24, "copper_golem_running#main"
    KIND running, 4f
    CSTR x24, "copper_golem_sitting#main"
    KIND sitting, 4f
    CSTR x24, "copper_golem_star#main"
    KIND star, 4f
5:  CSTR x24, "copper_golem#main"
4:  mov x0, x24
    mov x1, x23
7:  mov w2, #-1
6:  mov w3, w22
    mov x4, #0
    bl add_model
    mov w22, w0
9:  mov w0, w22
    LEAVE
8:  mov x28, x30                    ; format x2 with the argument -> x0 = x1 = SR*
    cmp x21, #0
    b.ne 1f
    CSTR x21, ""
1:  sub sp, sp, #16
    str x21, [sp]
    add x0, sp, #32
    mov x1, #200
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    bl _gui_texd
    mov x1, x0
    ret x28

; dye_color(x0 cstr) -> w0 0xffBBGGRR
dye_color:
    ENTER 0
    mov x19, x0
    mov w20, #0
    cbz x19, 2f
    ADR x21, dyes
1:  mov x0, x19
    mov x1, x21
    bl _strcmp
    cbz w0, 2f
    add x21, x21, #12
    add w20, w20, #1
    cmp w20, #16
    b.lo 1b
    mov w20, #0
2:  ADR x9, dye_rgb
    ldr w0, [x9, w20, uxtw #2]
    rev w0, w0
    lsr w0, w0, #8
    orr w0, w0, #0xff000000
    LEAVE

; The player's own look: texture path of the skin, 1 = slim arms. Set by whoever knows the profile. _gui_skinfn, when it
; is set, comes first (skinui.s): fn(w0 0 a player, 1 the one who plays here, 2 a head, x1 UUID, nothing or SK*) -> x0
; SR*, w1 1 = slim
.globl _gui_skin, _gui_slim, _gui_skinfn
.section __DATA,__data
.p2align 3
_gui_skinfn: .quad 0
_gui_skin: .quad skin_default
_gui_slim: .long 0
.section __TEXT,__cstring,cstring_literals
skin_default: .asciz "entity/player/wide/steve"
.text

; _gui_figure(const IV* or NULL, w1 x0, w2 y0, w3 x1, w4 y1, s0 size): the player in that box, looking at the
; mouse, with its armor. s0 is GUI pixels per block. game/interface/perspective.rs draw_player_preview,
; mobs/anim.rs. Nothing without the pack's models. No held items, cape or trims. -> w0 1 if drawn
FN _gui_figure
    ENTER 176
    mov x19, x0
    fmov s8, s0
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    add w9, w1, w3
    add w10, w2, w4
    scvtf s9, w9
    scvtf s10, w10
    fmov s0, #0.5
    fmul s9, s9, s0                 ; middle
    fmul s10, s10, s0
    ADR x20, _gui
    ldp w9, w10, [x20, #GU_MX]
    scvtf s0, w9
    scvtf s1, w10
    MOV32 w9, 0x42200000            ; 40
    fmov s14, w9
    fsub s0, s9, s0
    fdiv s0, s0, s14
    fsub s11, s10, s1
    bl _atanf
    fmov s12, s0                    ; x angle
    fdiv s0, s11, s14
    bl _atanf
    MOV32 w9, 0x3eb2b8c2            ; 20 degrees
    fmov s1, w9
    fmul s11, s0, s1                ; tilt, radians
    fmul s12, s12, s1               ; yaw of the body, and of the head against it
    ADR x9, ov_n
    str wzr, [x9]
    fneg s1, s11
    OV head, 3, s1
    OV head, 4, s12
    ; arms: AnimationUtils.bobArms at rest
    ldr x9, [x20, #GU_NOW]
    ucvtf d0, x9
    MOV32 w9, 50000000              ; a tick
    ucvtf d1, w9
    fdiv d0, d0, d1
    fcvt s13, d0
    MOV32 w9, 0x3db851ec            ; 0.09
    fmov s0, w9
    fmul s0, s13, s0
    bl _cosf
    MOV32 w9, 0x3d4ccccd            ; 0.05
    fmov s15, w9
    fmadd s1, s0, s15, s15
    str s1, [sp, #160]
    OV right_arm, 5, s1
    ldr s1, [sp, #160]
    fneg s1, s1
    OV left_arm, 5, s1
    MOV32 w9, 0x3d89374c            ; 0.067
    fmov s0, w9
    fmul s0, s13, s0
    bl _sinf
    fmul s1, s0, s15
    str s1, [sp, #160]
    OV right_arm, 3, s1
    ldr s1, [sp, #160]
    fneg s1, s1
    OV left_arm, 3, s1

    ; root = T(0, 0.9 + 0.0625, 0) Rz(pi) Rx(tilt) Ry(-body) S(-1, -1, 1) S(0.9375) T(0, -1.501, 0)
    add x21, sp, #16
    bl 8f
    MOV32 w9, 0x41766666            ; 16 * 0.9625
    str w9, [x21, #4]
    str s11, [x21, #12]
    MOV32 w9, 0x40490fdb
    str w9, [x21, #20]
    ADR x0, aff_one
    mov x1, x21
    add x2, sp, #64
    bl aff_pose
    bl 8f
    fneg s0, s12
    str s0, [x21, #16]
    MOV32 w9, 0xbf700000            ; -0.9375
    stp w9, w9, [x21, #24]
    MOV32 w9, 0x3f700000
    str w9, [x21, #32]
    add x0, sp, #64
    mov x1, x21
    add x2, sp, #112
    bl aff_pose
    bl 8f
    MOV32 w9, 0xc1c020c5            ; 16 * -1.501
    str w9, [x21, #4]
    add x0, sp, #112
    mov x1, x21
    add x2, sp, #64
    bl aff_pose

    ADR x9, _gui_skinfn
    ldr x9, [x9]
    cbz x9, 31f
    mov w0, #1
    mov x1, #0
    blr x9
    mov w9, w1
    mov x1, x0
    b 32f
31: ADR x9, _gui_skin
    ldr x0, [x9]
    bl _gui_texd
    mov x1, x0
    ADR x9, _gui_slim
    ldr w9, [x9]
32:
    CSTR x0, "player#main"
    CSTR x10, "player_slim#main"
    cmp w9, #0
    csel x0, x0, x10, eq
    mov w2, #-1
    mov w3, #0
    add x4, sp, #64
    bl add_model
    mov w22, w0
    cbz w22, 7f
    cbz x19, 5f
    mov w23, #0                     ; boots, leggings, chestplate, helmet
3:  mov x0, x19
    mov w1, w23
    mov w2, w22
    add x3, sp, #64
    bl armor_layer
    mov w22, w0
    add w23, w23, #1
    cmp w23, #4
    b.lo 3b
    ; pixels: x = middle + size x, y the same, z turned to the viewer
5:  ADR x9, pm_buf
    movi v0.2d, #0
    stp q0, q0, [x9]
    str q0, [x9, #32]
    fmov s0, #16.0
    fdiv s0, s8, s0
    str s0, [x9]
    str s9, [x9, #12]
    str s0, [x9, #20]
    str s10, [x9, #28]
    fneg s0, s0
    str s0, [x9, #40]
    mov w0, w22
    mov w1, #2
    ldp w2, w3, [sp]
    mov w4, #0
    bl draw_quads
    mov w0, #1
    LEAVE
7:  mov w0, #0
    LEAVE
8:  movi v0.2d, #0                  ; a pose that does nothing at x21
    stp q0, q0, [x21]
    fmov s0, #1.0
    stp s0, s0, [x21, #24]
    str s0, [x21, #32]
    ret

; armor_layer(x0 IV*, w1 0 feet .. 3 head, w2 quads, x3 root) -> w0 quads. The equipment asset is the item's
; name without the piece, as every armor item of the game has it (equipment folder); gold and turtle differ
armor_layer:
    ENTER 176
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w9, #36
    add w9, w9, w1
    add x19, x0, x9, lsl #5
    ldp w0, w9, [x19]
    cbz w0, 9f
    cmp w9, #0
    b.le 9f
    bl _item_rec
    cbz x0, 9f
    ldr w9, [x0, #IT_EQSLOT]
    and w9, w9, #0xff
    sub w9, w9, #1
    cmp w9, w20
    b.ne 9f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    bl bare_name
    mov x23, x0
    mov w1, #'_'
    bl _strrchr
    cbz x0, 9f
    sub x24, x0, x23
    cmp x24, #40
    b.hi 9f
    CSTR x2, "golden"
    CSTR x25, "gold"
    bl 7f
    CSTR x2, "turtle"
    CSTR x25, "turtle_scute"
    bl 7f
    ADR x9, armor_models
    ADR x10, armor_set
    ldr x10, [x10]
    cmp x10, #0
    csel x9, x10, x9, ne
    ldr x26, [x9, w20, uxtw #3]
    ; leather is dyed, with a plain layer over it
    mov w27, #-1
    CSTR x0, "leather"
    mov x1, x23
    mov x2, x24
    bl _strncmp
    cbnz w0, 1f
    MOV32 w27, 0xff4065a0           ; DyedItemColor.LEATHER_COLOR, mobs/render.rs
    mov x0, x19
    CSTR x1, "minecraft:dyed_color"
    add x2, sp, #112
    bl _item_comp_get
    cbz w0, 2f
    add x0, sp, #112
    bl _nbtr_int
    rev w0, w0
    lsr w0, w0, #8
    orr w27, w0, #0xff000000
2:  mov w2, w27
    CSTR x3, ""
    bl 8f
    mov w27, #-1
    CSTR x3, "_overlay"
    b 3f
1:  CSTR x3, ""
3:  mov w2, w27
    bl 8f
9:  mov w0, w21
    LEAVE
7:  mov x28, x30                    ; name x23/x24 is x2: x25 instead
    mov x0, x2
    mov x1, x23
    mov x2, x24
    bl _strncmp
    cbnz w0, 1f
    mov x23, x25
    mov x0, x25
    bl _strlen
    mov x24, x0
1:  ret x28
8:  mov x28, x30                    ; one layer: color w2, suffix x3
    str w2, [sp, #168]
    CSTR x9, "humanoid"
    CSTR x10, "humanoid_leggings"
    cmp w20, #1
    csel x9, x10, x9, eq
    sub sp, sp, #32
    stp x9, x24, [sp]
    stp x23, x3, [sp, #16]
    add x0, sp, #32
    mov x1, #110
    CSTR x2, "entity/equipment/%s/%.*s%s"
    bl _snprintf
    add sp, sp, #32
    mov x0, sp
    bl _gui_texd
    mov x1, x0
    mov x0, x26
    ldr w2, [sp, #168]
    mov w3, w21
    mov x4, x22
    bl add_model
    mov w21, w0
    ret x28
.section __TEXT,__cstring,cstring_literals
arm_0: .asciz "player#boots"
arm_1: .asciz "player#leggings"
arm_2: .asciz "player#chestplate"
arm_3: .asciz "player#helmet"
.section __DATA,__const
.p2align 3
armor_models: .quad arm_0, arm_1, arm_2, arm_3
.text
.zerofill __DATA,__bss,armor_set,8,3     ; other models for armor_layer, 0 = the player's

; ---- figures of the workstation screens. item_render/gui.rs, game/entities/armor_stands.rs

; same(x21 f32[9]): a pose that changes nothing. Leaf
same:
    movi v0.2d, #0
    stp q0, q0, [x21]
    fmov s0, #1.0
    stp s0, s0, [x21, #24]
    str s0, [x21, #32]
    ret
; pm_box(s0 GUI pixels per block, w0 x, w1 y): model space to the screen, that point its origin, z to the viewer. Leaf
pm_box:
    ADR x9, pm_buf
    movi v1.2d, #0
    stp q1, q1, [x9]
    str q1, [x9, #32]
    fmov s1, #16.0
    fdiv s0, s0, s1
    scvtf s1, w0
    scvtf s2, w1
    str s0, [x9]
    str s1, [x9, #12]
    str s0, [x9, #20]
    str s2, [x9, #28]
    fneg s0, s0
    str s0, [x9, #40]
    ret

; _gui_book(w0 x, w1 y, s0 open 0..1, s1 flip): the enchanting table's book in its 38x31 box.
; enchanting_book_pose, enchanting_book_pages; BookModel.setupAnim: special.rs book_pose
FN _gui_book
    ENTER 144
    mov w19, w0
    mov w20, w1
    fmov s8, s0
    fmov s9, s1
    ADR x9, ov_n
    str wzr, [x9]
    fmov s0, #1.25
    fmul s10, s8, s0                ; how far the covers are apart, radians
    fmov s0, s10
    bl _sinf
    fmov s11, s0
    OV left_pages, 0, s11
    OV right_pages, 0, s11
    OV flip_page1, 0, s11
    OV flip_page2, 0, s11
    MOV32 w9, 0x40490fdb            ; pi
    fmov s1, w9
    fadd s1, s1, s10
    OV left_lid, 4, s1
    fneg s1, s10
    OV right_lid, 4, s1
    fneg s1, s10
    OV right_pages, 4, s1
    OV left_pages, 4, s10
    fmov s0, #0.25
    bl 7f
    OV flip_page1, 4, s1
    fmov s0, #0.75
    bl 7f
    OV flip_page2, 4, s1
    ; root = Ry(pi) Rx(25) T((1 - open) (0.2, 0.1, 0.25)) Ry(-90 (1 - open) - 90) Rx(pi)
    mov x21, sp
    bl same
    MOV32 w9, 0x3edf66f3            ; 25 degrees
    MOV32 w10, 0x40490fdb
    stp w9, w10, [x21, #12]
    ADR x0, aff_one
    mov x1, x21
    add x2, sp, #48
    bl aff_pose
    bl same
    fmov s0, #1.0
    fsub s12, s0, s8
    MOV32 w9, 0x404ccccd            ; 16 * 0.2, 0.1, 0.25
    fmov s1, w9
    fmul s1, s12, s1
    MOV32 w9, 0x3fcccccd
    fmov s2, w9
    fmul s2, s12, s2
    fmov s3, #4.0
    fmul s3, s12, s3
    stp s1, s2, [x21]
    str s3, [x21, #8]
    MOV32 w9, 0xbfc90fdb            ; -pi / 2
    fmov s1, w9
    fmadd s1, s12, s1, s1
    MOV32 w9, 0x40490fdb
    str w9, [x21, #12]
    str s1, [x21, #16]
    add x0, sp, #48
    mov x1, x21
    add x2, sp, #96
    bl aff_pose
    CSTR x0, "entity/enchantment/enchanting_table_book"
    bl _gui_tex
    mov x1, x0
    CSTR x0, "book#main"
    mov w2, #-1
    mov w3, #0
    add x4, sp, #96
    bl add_model
    cbz w0, 9f
    mov w22, w0
    MOV32 w9, 0x42200000            ; 40
    fmov s0, w9
    add w0, w19, #19
    add w1, w20, #17
    bl pm_box
    mov w0, w22
    mov w1, #2
    mov w2, w19
    mov w3, w20
    mov w4, #0
    bl draw_quads
9:  LEAVE
7:  fadd s0, s0, s9                 ; a page: s1 = its angle. clamp(frac(flip + s0) * 1.6 - 0.3, 0, 1)
    frintm s1, s0
    fsub s0, s0, s1
    MOV32 w9, 0x3fcccccd
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3e99999a
    fmov s1, w9
    fsub s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    fadd s1, s10, s10
    fmsub s1, s1, s0, s10
    ret

; _gui_banner(const SK*, w1 x, w2 y): a banner's flag with its patterns in a 20x40 box, the loom's result.
; banner_result_pose, special.rs submit_banner_result
FN _gui_banner
    ENTER 96
    mov x19, x0
    mov w20, w1
    mov w23, w2
    ADR x9, sp_stack
    str x19, [x9]
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    cbz x0, 9f
    bl bare_name
    mov x1, x0                      ; light_blue_banner
    add x0, sp, #48
    mov x2, #40
    bl _strlcpy
    add x0, sp, #48
    CSTR x1, "_banner"
    bl _strstr
    cbz x0, 9f
    strb wzr, [x0]
    ADR x9, ov_n
    str wzr, [x9]
    MOV32 w9, 0xbc00adfd            ; (-0.0125 + 0.01) pi
    fmov s1, w9
    OV flag, 3, s1
    CSTR x0, "standing_banner#flag"
    CSTR x1, "entity/banner/banner_base"
    mov w4, #-1
    mov w5, #0
    bl add_over
    mov w22, w0
    add x0, sp, #48
    bl dye_color
    mov w4, w0
    CSTR x0, "standing_banner#flag"
    CSTR x1, "entity/banner/base"
    mov w5, w22
    bl add_over
    mov w2, w0
    CSTR x0, "standing_banner#flag"
    CSTR x1, "entity/banner/%s"
    bl patterns
    cbz w0, 9f
    mov w22, w0
    fmov s0, #16.0
    add w0, w20, #10
    add w1, w23, #44                ; 40 + 0.25 block
    bl pm_box
    mov w0, w22
    mov w1, #1
    mov w2, w20
    mov w3, w23
    mov w4, #0
    bl draw_quads
9:  LEAVE

.section __TEXT,__cstring,cstring_literals
std_0: .asciz "armor_stand#boots"
std_1: .asciz "armor_stand#leggings"
std_2: .asciz "armor_stand#chestplate"
std_3: .asciz "armor_stand#helmet"
.section __DATA,__const
.p2align 3
stand_models: .quad std_0, std_1, std_2, std_3
.text
; _gui_stand(const SK* or 0, w1 x0, w2 y0, w3 x1, w4 y1): an armor stand with arms and without its plate that wears
; the stack, the smithing table's preview. draw_smithing_armor_stand. What is not armor is not shown
FN _gui_stand
    ENTER 144
    mov x19, x0
    mov w20, w1
    mov w23, w2
    add w24, w1, w3
    add w25, w2, w4
    ADR x9, ov_n
    str wzr, [x9]
.macro STAND part, field, bits
    MOV32 w9, \bits
    fmov s1, w9
    OV \part, \field, s1
.endm
    STAND left_arm, 3, 0xbe32b8c2   ; -10 degrees
    STAND left_arm, 5, 0xbe32b8c2
    STAND right_arm, 3, 0xbe860a92  ; -15
    STAND right_arm, 5, 0x3e32b8c2
    STAND left_leg, 3, 0xbc8efa35   ; -1
    STAND left_leg, 5, 0xbc8efa35
    STAND right_leg, 3, 0x3c8efa35
    STAND right_leg, 5, 0x3c8efa35
    STAND base_plate, 6, 0
    STAND base_plate, 7, 0
    STAND base_plate, 8, 0
    ; root = T(0, 1, 0) Rx(0.436) Rz(pi) Ry(-30) S(-1, -1, 1) T(0, -1.501, 0)
    mov x21, sp
    bl same
    MOV32 w9, 0x41800000
    MOV32 w10, 0x3edf66f3
    str w9, [x21, #4]
    str w10, [x21, #12]
    ADR x0, aff_one
    mov x1, x21
    add x2, sp, #48
    bl aff_pose
    bl same
    MOV32 w9, 0xbf060a92            ; -30 degrees
    MOV32 w10, 0x40490fdb
    stp w9, w10, [x21, #16]
    fmov s0, #-1.0
    stp s0, s0, [x21, #24]
    add x0, sp, #48
    mov x1, x21
    add x2, sp, #96
    bl aff_pose
    bl same
    MOV32 w9, 0xc1c020c5            ; 16 * -1.501
    str w9, [x21, #4]
    add x0, sp, #96
    mov x1, x21
    add x2, sp, #48
    bl aff_pose
    CSTR x0, "entity/armorstand/armorstand"
    bl _gui_tex
    mov x1, x0
    CSTR x0, "armor_stand#main"
    mov w2, #-1
    mov w3, #0
    add x4, sp, #48
    bl add_model
    cbz w0, 9f
    mov w22, w0
    cbz x19, 5f
    ldp w0, w9, [x19]
    cbz w0, 5f
    cmp w9, #0
    b.le 5f
    bl _item_rec
    cbz x0, 5f
    ldrb w26, [x0, #IT_EQSLOT]
    sub w26, w26, #1
    cmp w26, #4
    b.hs 5f
    ADR x9, armor_set
    ADR x10, stand_models
    str x10, [x9]
    add w9, w26, #36
    sub x0, x19, x9, lsl #5         ; as if it lay in the armor slots of an inventory
    mov w1, w26
    mov w2, w22
    add x3, sp, #48
    bl armor_layer
    mov w22, w0
    ADR x9, armor_set
    str xzr, [x9]
5:  MOV32 w9, 0x41c80000            ; 25
    fmov s0, w9
    asr w0, w24, #1
    asr w1, w25, #1
    bl pm_box
    mov w0, w22
    mov w1, #2
    mov w2, w20
    mov w3, w23
    mov w4, #0
    bl draw_quads
9:  LEAVE

; _gui_runes(cstr, w1 x, w2 y, w3 room, w4 color): words in the enchanting table's letters, as many as fit.
; game/blocks/stations.rs galactic; a letter is as wide as its picture. The strings hold a-z and blanks
FN _gui_runes
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    add w22, w1, w3
    mov w23, w4
    CSTR x0, "font/ascii_sga"
    bl _gui_tex
    mov x24, x0
    ldrh w9, [x24, #SR_W]
    lsr w25, w9, #4                 ; a cell
    cbz w25, 9f
    bl _gui_pixels
    ldrh w9, [x24, #SR_X]
    ldrh w10, [x24, #SR_Y]
    mov w11, #AT_SIZE
    madd w9, w10, w11, w9
    add x26, x0, w9, uxtw #2        ; its first pixel
1:  ldrb w27, [x19], #1
    cbz w27, 9f
    mov w28, #4
    cmp w27, #' '
    b.eq 5f
    and w9, w27, #15
    lsr w10, w27, #4
    mul w9, w9, w25
    mul w10, w10, w25
    mov w12, #AT_SIZE
    madd w10, w10, w12, w9
    add x10, x26, w10, uxtw #2
    mov w11, w25                    ; the last column with something in it
2:  sub w13, w11, #1
    add x14, x10, w13, uxtw #2
    mov w15, w25
3:  ldrb w16, [x14, #3]
    cbnz w16, 4f
    add x14, x14, #AT_SIZE*4
    subs w15, w15, #1
    b.ne 3b
    subs w11, w11, #1
    b.ne 2b
4:  lsl w28, w11, #3                ; floor(columns * 8 / cell + 0.5) + 1
    add w28, w28, w25, lsr #1
    udiv w28, w28, w25
    add w28, w28, #1
    add w9, w20, w28
    cmp w9, w22
    b.gt 9f
    and w9, w27, #15
    lsr w10, w27, #4
    mul w9, w9, w25
    mul w10, w10, w25
    scvtf s0, w20
    scvtf s1, w21
    fmov s2, #8.0
    fmov s3, #8.0
    ucvtf s4, w9
    ucvtf s5, w10
    ucvtf s6, w25
    ucvtf s7, w25
    mov x0, x24
    mov w1, w23
    bl _gui_region
5:  add w20, w20, w28
    cmp w20, w22
    b.le 1b
9:  LEAVE

; ---- stand-in icons, for a build without model.s: the item's flat layers, or a full cube with the block
; model's six textures. No tints, no other shapes.
.set IC_KIND, 0                     ; u32 0 not read, 1 flat, 2 cube, 3 nothing
.set IC_TEX, 8                      ; SR*[6]: layers, or faces in face_normal order
.set IC_SIZE, 64
.set MAX_IC, 4096
.set MAX_CHAIN, 8
.zerofill __DATA,__bss,ic_tab,MAX_IC*IC_SIZE,4
.section __DATA,__const
.p2align 3
face_keys:
    .quad fk0, fk1, fk2, fk3, fk4, fk5
layer_keys:
    .quad lk0, lk1, lk2, lk3
.section __TEXT,__cstring,cstring_literals
fk0: .asciz "down"
fk1: .asciz "up"
fk2: .asciz "north"
fk3: .asciz "south"
fk4: .asciz "west"
fk5: .asciz "east"
lk0: .asciz "layer0"
lk1: .asciz "layer1"
lk2: .asciz "layer2"
lk3: .asciz "layer3"
.section __TEXT,__const
.p2align 2
; Corners of a cube face from outside, counter-clockwise from the top left, x y z in 0..16
cube_faces:
    .byte 0,0,16, 0,0,0, 16,0,0, 16,0,16            ; down
    .byte 0,16,0, 0,16,16, 16,16,16, 16,16,0        ; up
    .byte 16,16,0, 16,0,0, 0,0,0, 0,16,0            ; north
    .byte 0,16,16, 0,0,16, 16,0,16, 16,16,16        ; south
    .byte 0,16,0, 0,0,0, 0,0,16, 0,16,16            ; west
    .byte 16,16,16, 16,0,16, 16,0,0, 16,16,0        ; east
quad_uv:
    .byte 0,0, 0,16, 16,16, 16,0
.text

; stand_in(x0 SK*, x1 IQ *out, x2 GT *out) -> w0 quads
stand_in:
    ENTER 0
    mov x20, x1
    mov x21, x2
    ldr w19, [x0, #SK_ITEM]
    cmp w19, #MAX_IC
    b.hs 8f
    ADR x22, ic_tab
    add x22, x22, x19, lsl #6
    ldr w9, [x22]
    cbnz w9, 1f
    mov w0, w19
    mov x1, x22
    bl read_item
1:  ldr w23, [x22]
    cmp w23, #3
    b.eq 8f
    ADR x9, block_pose
    ADR x10, flat_pose
    cmp w23, #2
    csel x9, x9, x10, eq
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x21]
    str q2, [x21, #32]
    mov w24, #0                     ; quads
    mov w25, #0                     ; texture
2:  add x9, x22, #IC_TEX
    ldr x26, [x9, w25, uxtw #3]
    cbz x26, 5f
    ldrh w9, [x26, #SR_W]
    cbz w9, 5f
    mov w10, #3                     ; flat layers face south
    cmp w23, #2
    csel w10, w25, w10, eq
    ADR x11, cube_faces
    mov w12, #12
    umaddl x11, w10, w12, x11
    ADR x12, quad_uv
    ldrh w13, [x26, #SR_X]
    ldrh w14, [x26, #SR_Y]
    ucvtf s4, w13
    ucvtf s5, w14
    ucvtf s6, w9
    ldrh w9, [x26, #SR_H]
    ucvtf s7, w9
    fmov s3, #16.0
    fdiv s6, s6, s3
    fdiv s7, s7, s3
    mov w15, #4
3:  ldrb w13, [x11], #1
    ldrb w14, [x11], #1
    ldrb w16, [x11], #1
    ucvtf s0, w13
    ucvtf s1, w14
    ucvtf s2, w16
    cmp w23, #2                     ; item/generated is a sheet at z 7.5 .. 8.5
    b.eq 4f
    fmov s2, #8.5
4:  stp s0, s1, [x20]
    str s2, [x20, #QV_Z]
    ldrb w13, [x12], #1
    ldrb w14, [x12], #1
    ucvtf s0, w13
    ucvtf s1, w14
    fmadd s0, s0, s6, s4
    fmadd s1, s1, s7, s5
    stp s0, s1, [x20, #QV_U]
    mov w13, #-1
    MOV32 w14, HL_GUI
    stp w13, w14, [x20, #QV_COLOR]
    add x20, x20, #QV_SIZE
    subs w15, w15, #1
    b.ne 3b
    mov w9, w10
    bl face_of
    ADR x9, qn_buf
    str q0, [x9, w24, uxtw #4]
    add w24, w24, #1
5:  add w25, w25, #1
    cmp w25, #6
    b.lo 2b
    mov w0, w24
    LEAVE
8:  mov w0, #0
    LEAVE

; read_item(w0 item, x1 IC*): follows assets/minecraft/items/<name>.json to a model and its parents
.set R_TEXT, 0                      ; the chain: text pointers, then lengths
.set R_LEN, 64
.set R_JV, 128
.set R_NAME, 160                    ; 256 bytes
.set R_KEY, 416                     ; 128 bytes
.set R_SIZE, 560
read_item:
    ENTER R_SIZE
    mov x19, x1
    mov w9, #3
    str w9, [x19]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    cbz x0, 9f
    bl bare_name
    mov x20, x0
    mov w21, #0                     ; models in the chain
    ; items/<name>.json, plain models only
    ADR x0, path_buf
    str x20, [sp, #-16]!
    mov x1, #500
    CSTR x2, "assets/minecraft/items/%s.json"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path_buf
    add x1, sp, #R_JV
    bl _assets_read
    cbz x0, 9f
    mov x22, x0
    ldr x1, [sp, #R_JV]
    CSTR x2, "model|model"
    add x3, sp, #R_JV
    bl _json_find
    mov w23, w0
    cmp w0, #1
    b.ne 1f
    add x0, sp, #R_JV
    add x1, sp, #R_NAME
    mov x2, #200
    bl _json_str
    cmp w0, #0
    cset w23, gt
1:  mov x0, x22
    bl _free
    cmp w23, #1
    b.eq 2f
    add x0, sp, #R_NAME             ; a choice between models: try the item's own
    str x20, [sp, #-16]!
    mov x1, #200
    CSTR x2, "item/%s"
    bl _snprintf
    add sp, sp, #16
2:  ; load R_NAME and its parents
    cmp w21, #MAX_CHAIN
    b.hs 4f
    add x0, sp, #R_NAME
    bl bare_name
    mov x9, x0
    ADR x0, path_buf
    str x9, [sp, #-16]!
    mov x1, #500
    CSTR x2, "assets/minecraft/models/%s.json"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path_buf
    add x1, sp, #R_LEN
    add x1, x1, x21, lsl #3
    bl _assets_read
    cbz x0, 4f
    mov x9, sp
    str x0, [x9, x21, lsl #3]
    add x10, x9, #R_LEN
    ldr x1, [x10, x21, lsl #3]
    add w21, w21, #1
    CSTR x2, "parent"
    add x3, sp, #R_JV
    bl _json_find
    cmp w0, #1
    b.ne 4f
    add x0, sp, #R_JV
    add x1, sp, #R_NAME
    mov x2, #200
    bl _json_str
    cmp w0, #0
    b.gt 2b
4:  cbz w21, 9f
    ; flat when it has layer0
    mov w24, #0
    ADR x25, layer_keys
5:  ldr x0, [x25, w24, uxtw #3]
    bl 7f
    add x9, x19, #IC_TEX
    str x0, [x9, w24, uxtw #3]
    cbz x0, 6f
    add w24, w24, #1
    cmp w24, #4
    b.lo 5b
6:  mov w9, #1
    str w9, [x19]
    cbnz w24, 8f
    mov w9, #2
    str w9, [x19]
    ADR x25, face_keys
1:  ldr x0, [x25, w24, uxtw #3]
    bl 7f
    cbnz x0, 2f
    CSTR x0, "texture"
    bl 7f
    cbnz x0, 2f
    CSTR x0, "particle"
    bl 7f
2:  add x9, x19, #IC_TEX
    str x0, [x9, w24, uxtw #3]
    add w24, w24, #1
    cmp w24, #6
    b.lo 1b
8:  mov w24, #0
3:  ldr x0, [sp, w24, uxtw #3]
    bl _free
    add w24, w24, #1
    cmp w24, w21
    b.lo 3b
9:  LEAVE
; texture x0 = key of the chain -> SR* or 0. '#name' points at another key. Uses x26-x28.
7:  str x30, [sp, #R_SIZE-8]
    mov x26, x0
    mov w28, #0                     ; steps, against circles
1:  add w28, w28, #1
    cmp w28, #16
    b.hi 6f
    mov w27, #0
2:  cmp w27, w21
    b.hs 6f
    add x0, sp, #R_KEY
    str x26, [sp, #-16]!
    mov x1, #128
    CSTR x2, "textures|%s"
    bl _snprintf
    add sp, sp, #16
    ldr x0, [sp, w27, uxtw #3]
    add x9, sp, #R_LEN
    ldr x1, [x9, w27, uxtw #3]
    add x2, sp, #R_KEY
    add x3, sp, #R_JV
    bl _json_find
    cmp w0, #1
    b.ne 5f
    ldr w9, [sp, #R_JV+JV_TYPE]
    cmp w9, #'o'                    ; {"sprite": name}
    b.ne 3f
    ldp x0, x1, [sp, #R_JV]
    CSTR x2, "sprite"
    add x3, sp, #R_JV
    bl _json_find
    cmp w0, #1
    b.ne 5f
3:  add x0, sp, #R_JV
    add x1, sp, #R_NAME
    mov x2, #200
    bl _json_str
    cmp w0, #0
    b.le 5f
    ldrb w9, [sp, #R_NAME]
    cmp w9, #'#'
    b.ne 4f
    add x26, sp, #R_NAME+1
    b 1b
4:  add x0, sp, #R_NAME
    bl bare_name
    bl _gui_texd
    b 6f+4
5:  add w27, w27, #1
    b 2b
6:  mov x0, #0
    ldr x30, [sp, #R_SIZE-8]
    ret

; bare_name(x0 cstr) -> after "minecraft:"
bare_name:
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov x0, x9
2:  ret

; hue(s0 0..1) -> w0 color with full saturation and value. horizon-items hsv_to_argb
FN _gui_hue
    fmov s1, #6.0
    fmul s0, s0, s1
    fcvtms w9, s0
    scvtf s1, w9
    fsub s1, s0, s1                 ; fraction
    mov w10, #6
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    fmov s2, #1.0
    fsub s3, s2, s1                 ; falling
    mov w12, #255
    ucvtf s4, w12
    fmul s1, s1, s4
    fmul s3, s3, s4
    fcvtzu w13, s1                  ; rising
    fcvtzu w14, s3
    mov w0, #0xff000000
    cmp w9, #1
    b.lo 1f
    b.eq 2f
    cmp w9, #3
    b.lo 3f
    b.eq 4f
    cmp w9, #4
    b.eq 5f
    orr w0, w0, #0xff               ; red, blue falls
    orr w0, w0, w14, lsl #16
    ret
1:  orr w0, w0, #0xff
    orr w0, w0, w13, lsl #8
    ret
2:  orr w0, w0, w14
    orr w0, w0, #0xff00
    ret
3:  orr w0, w0, #0xff00
    orr w0, w0, w13, lsl #16
    ret
4:  orr w0, w0, w14, lsl #8
    orr w0, w0, #0xff0000
    ret
5:  orr w0, w0, w13
    orr w0, w0, #0xff0000
    ret

; _gui_item_marks(const SK*, w1 x, w2 y, s0 cooldown 0..1, x3 cstr count text or NULL): durability bar,
; cooldown, stack count. horizon-items properties.rs damage_bar; hud.rs item decorations
FN _gui_item_marks
    cbz x0, 1f
    ldp w9, w10, [x0]
    cbz w9, 1f
    cmp w10, #0
    b.gt 2f
1:  ret
2:  ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    fmov s8, s0
    ldr w0, [x19, #SK_ITEM]         ; BundleItem.isBarVisible, getBarWidth, getBarColor
    bl _bdl_is
    cbz w0, 3f
    mov x0, x19
    bl _bdl_bar
    cbz w0, 4f
    mov w25, w0
    rev w1, w1                      ; ARGB -> what _gui_fill takes
    ror w23, w1, #8
    add w0, w20, #2
    add w1, w21, #13
    mov w2, #13
    mov w3, #2
    mov w4, #0xff000000
    bl _gui_fill
    add w0, w20, #2
    add w1, w21, #13
    mov w2, w25
    mov w3, #1
    mov w4, w23
    bl _gui_fill
    b 4f
3:  ldr w23, [x19, #SK_DAMAGE]
    cmp w23, #0
    b.le 4f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 4f
    ldr w24, [x0, #IT_MAXDMG]
    cbz w24, 4f
    cmp w23, w24
    csel w23, w23, w24, lt
    add w0, w20, #2
    add w1, w21, #13
    mov w2, #13
    mov w3, #2
    mov w4, #0xff000000
    bl _gui_fill
    ucvtf s0, w23
    ucvtf s1, w24
    fmov s2, #13.0
    fmul s3, s0, s2
    fdiv s3, s3, s1
    fsub s3, s2, s3
    fcvtas w25, s3
    fsub s0, s1, s0
    fdiv s0, s0, s1
    fmov s2, #3.0
    fdiv s0, s0, s2
    bl _gui_hue
    mov w4, w0
    add w0, w20, #2
    add w1, w21, #13
    mov w2, w25
    mov w3, #1
    bl _gui_fill
4:  fcmp s8, #0.0
    b.le 5f
    fmov s0, #1.0
    fsub s0, s0, s8
    fmov s1, #16.0
    fmul s0, s0, s1
    fcvtms w9, s0
    fmul s1, s8, s1
    fcvtps w3, s1
    mov w0, w20
    add w1, w21, w9
    mov w2, #16
    mov w4, #0x7fffffff
    bl _gui_fill
5:  cbnz x22, 6f
    ldr w1, [x19, #SK_COUNT]
    cmp w1, #1
    b.eq 9f
    mov x22, sp
    sxtw x1, w1
    mov x0, x22
    bl _rt_itoa
6:  mov x0, x22
    bl _text_width
    add w1, w20, #17
    sub w1, w1, w0
    mov x0, x22
    add w2, w21, #9
    mov w3, #-1
    mov w4, #1
    bl _text_draw
9:  LEAVE
