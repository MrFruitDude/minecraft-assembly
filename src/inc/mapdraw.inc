; mapdraw.inc: filled maps as they are seen: in both hands, in one hand, in an item frame. Included by entmodel.s, whose
; matrices and quads it uses; owner: sky.s. What a map shows comes from maps.s (maps.inc); without it no map is known.
; Sources, all in crates/: horizon-client/src/game/blocks/maps/mod.rs (map_vertices, held_map, decoration_pose_at),
; horizon-client/src/first_person.rs (map_arm_poses, one_handed_map_pose, two_handed_map_base), game/entities/frames.rs
; (framed_maps), horizon-client-render/src/hud.rs (MAP_SLOTS, name_tag).
; The pictures have a page of their own, 2048 x 2048, which gfx.s makes when the first one arrives.
.include "maps.inc"
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _maps_get, 0
    WEAKFN _maps_rgba, 0
    WEAKFN _maps_sprite, 0
    WEAKFN _maps_onframe, 0
    WEAKFN _maps_name, 0
    WEAKFN _name_comp, 0
    WEAKFN _sb_comp_free, 0
.text
.set MAP_PAGE, 2
.set MAP_SLOTS, 256             ; hud.rs
.set MAP_ICONS, 64
.set MAP_INT, 3                 ; the tag of map_id
.ifndef CT_TEXT
.set CT_TEXT, 0
.endif
; MS: a place on the page
.set MS_ID, 0
.set MS_REV, 4                  ; MD_REV of the picture there, 0 = none yet
.set MS_USED, 8                 ; em_slframe when it was last drawn
.set MS_ON, 12
.zerofill __DATA,__bss,em_maps,MAP_SLOTS*16,4
.zerofill __DATA,__bss,em_mapicon,MAP_ICONS*64,4   ; paths of the markers, by type

; Lmap_id(x0 SK*, x1 i32 *out) -> w0 1 when the stack carries a map's number, whatever item it is
Lmap_id:
    ENTER NV_SIZE
    mov x19, x1
    CSTR x1, "minecraft:map_id"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #MAP_INT
    cset w0, eq
    b.ne 9f
    ldr x9, [sp, #NV_PTR]
    ldr w9, [x9]
    rev w9, w9
    str w9, [x19]
9:  LEAVE

; Lmap_slot(w0 id, x1 MD*) -> w0 its place on the page, drawn there at the end of the frame if it has changed; -1: all
; places are on the screen
Lmap_slot:
    ENTER
    mov w21, w0
    mov x22, x1
    ADR x23, em_maps
    ADR x9, em_slframe
    ldr w24, [x9]
    mov x25, #0                     ; the one that rests the longest, and how long
    mov w26, #0
    mov x27, #0
1:  add x28, x23, x27, lsl #4
    ldr w9, [x28, #MS_ON]
    cbz w9, 3f                      ; they fill up in order
    ldr w9, [x28, #MS_ID]
    cmp w9, w21
    b.eq 4f
    ldr w9, [x28, #MS_USED]
    sub w9, w24, w9
    cmp w9, w26
    b.ls 2f
    mov w26, w9
    mov x25, x28
2:  add x27, x27, #1
    cmp x27, #MAP_SLOTS
    b.lo 1b
    mov x28, x25
    cbz x28, 8f
3:  mov w9, #1
    str w9, [x28, #MS_ON]
    stp w21, wzr, [x28, #MS_ID]
4:  str w24, [x28, #MS_USED]
    sub x27, x28, x23
    lsr x27, x27, #4
    ldr w9, [x22, #MD_REV]
    ldr w10, [x28, #MS_REV]
    cmp w9, w10
    b.eq 7f
    ldr w10, [x20, #E_NUP]
    cmp w10, #MAX_TEX
    b.hs 7f                         ; next frame
    str w9, [x28, #MS_REV]
    mov w0, #128*128*4
    bl _rt_alloc                    ; _entm_uploads frees it
    mov x25, x0
    mov x1, x0
    mov x0, x22
    bl _maps_rgba
    ldr w9, [x20, #E_NUP]
    ADR x10, em_up
    add x10, x10, x9, lsl #5
    add w9, w9, #1
    str w9, [x20, #E_NUP]
    mov w9, #MAP_PAGE
    ubfiz w11, w27, #7, #4          ; 16 in a row
    ubfx w12, w27, #4, #4
    lsl w12, w12, #7
    mov w13, #128
    stp w9, w11, [x10, #UP_PAGE]
    stp w12, w13, [x10, #UP_Y]
    str w13, [x10, #UP_H]
    str x25, [x10, #UP_PIX]
7:  mov w0, w27
    LEAVE
8:  mov w0, #-1
    LEAVE

; Lmap_rect(s0 x, s1 y, s2 x, s3 y, s4 z, d5 uv at the first corner, d6 uv at the second, w13 layer, w14 light): a white
; rectangle at E_MX
Lmap_rect:
    stp x29, x30, [sp, #-16]!
    add x9, x20, #E_MX
    ldp q24, q25, [x9]
    ldp q26, q27, [x9, #32]
    fmla v27.4s, v26.4s, v4.s[0]
.macro MAPV d, x, y
    mov \d\().16b, v27.16b
    fmla \d\().4s, v24.4s, \x\().s[0]
    fmla \d\().4s, v25.4s, \y\().s[0]
.endm
    MAPV v16, v0, v3
    MAPV v17, v2, v3
    MAPV v18, v2, v1
    MAPV v19, v0, v1
    fmov d20, d6
    ins v20.s[0], v5.s[0]
    fmov d21, d6
    fmov d22, d5
    ins v22.s[0], v6.s[0]
    fmov d23, d5
    mov w12, #-1
    fmov s4, #1.0
    bl Lemit
    ldp x29, x30, [sp], #16
    ret

; Lmap_tex(x0 path for Ltexture) -> w13 its layer, d5 d6 uv of its corners; w0 0 when there is no such picture
Lmap_tex:
    stp x29, x30, [sp, #-16]!
    bl Ltexture
    ldr w13, [x0, #XR_LAYER]
    ldp d5, d6, [x0, #XR_UV]
    fadd v6.2s, v5.2s, v6.2s
    ubfx w0, w13, #30, #1           ; LAY_SKIN
    ldp x29, x30, [sp], #16
    ret

; Lmap_draw(w0 id, w1 1 = in a frame, w2 light): the map and its markers at E_MX: 128 x 128, y down, towards the viewer
; is -z. map_vertices
Lmap_draw:
    ENTER 64+NV_SIZE
    mov w21, w0
    mov w22, w1
    mov w23, w2
    bl _maps_get
    cbz x0, 9f
    mov x24, x0
    mov w0, w21
    mov x1, x24
    bl Lmap_slot
    tbnz w0, #31, 9f
    and w9, w0, #15
    lsr w10, w0, #4
    scvtf s5, w9
    scvtf s6, w10
    ins v5.s[1], v6.s[0]
    movi v6.2s, #0x3D, lsl #24      ; 1/32
    fadd v6.2s, v6.2s, v6.2s        ; 128 / 2048
    fmul v5.2s, v5.2s, v6.2s
    fadd v6.2s, v5.2s, v6.2s
    movi v7.2s, #0x37, lsl #24      ; a hair inside its place, as in Ldraw
    fadd v5.2s, v5.2s, v7.2s
    fsub v6.2s, v6.2s, v7.2s
    movi d0, #0
    movi d1, #0
    mov w9, #0x43000000             ; 128
    fmov s2, w9
    fmov s3, w9
    FK s4, -0.01
    MOV32 w13, (LAY_SKIN | MAP_PAGE)
    mov w14, w23
    bl Lmap_rect
    mov x0, sp
    bl Lmx_push
    ldr w25, [x24, #MD_NDECO]
    ldr x26, [x24, #MD_DECO]
    mov w27, #0                     ; how many are drawn
1:  subs w25, w25, #1
    b.lt 8f
    ldrb w0, [x26, #DC_TYPE]
    cbz w22, 2f
    bl _maps_onframe
    cbz w0, 6f
    ldrb w0, [x26, #DC_TYPE]
2:  cmp w0, #MAP_ICONS
    b.hs 6f
    ADR x28, em_mapicon
    add x28, x28, x0, lsl #6
    ldrb w9, [x28]
    cbnz w9, 3f
    bl _maps_sprite
    cbz x0, 6f
    str x0, [sp, #-16]!
    mov x0, x28
    mov x1, #64
    CSTR x2, "/map/decorations/%s"
    bl _snprintf
    add sp, sp, #16
3:  ldrsb w9, [x26, #DC_X]          ; decoration_pose_at
    ldrsb w10, [x26, #DC_Z]
    scvtf s0, w9, #1
    scvtf s1, w10, #1
    mov w9, #0x42800000             ; 64
    fmov s2, w9
    fadd s0, s0, s2
    fadd s1, s1, s2
    fmov s8, s0
    fmov s9, s1
    scvtf s3, w27
    FK s2, 0.001
    fmul s3, s3, s2
    FK s2, -0.02
    fsub s2, s2, s3
    bl Lmx_move
    ldrb w9, [x26, #DC_ROT]
    scvtf s0, w9
    FK s1, 22.5
    fmul s0, s0, s1
    bl Lmx_rz_d
    fmov s0, #4.0
    bl Lmx_scale
    fmov s0, #-0.125
    fmov s1, #0.125
    movi d2, #0
    bl Lmx_move
    mov x0, x28
    bl Lmap_tex
    mov w28, w0
    cbz w0, 4f
    mov v7.8b, v5.8b                ; its top is at y 1
    ins v5.s[1], v6.s[1]
    ins v6.s[1], v7.s[1]
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #1.0
    fmov s3, #1.0
    movi d4, #0
    mov w14, w23
    bl Lmap_rect
    add w27, w27, #1
4:  mov x0, sp
    bl Lmx_pop
    cbz w28, 6f
    ldr x9, [x26, #DC_NAME]
    cbz x9, 6f
    mov x0, x26
    add x1, sp, #64
    bl _maps_name
    cbz w0, 6f
    add x0, sp, #64
    bl _name_comp
    cbz x0, 6f
    mov x28, x0
    ldr x0, [x0, #CT_TEXT]
    cbz x0, 5f
    mov w1, w23
    fmov s0, s8
    fmov s1, s9
    bl Lmap_label
5:  mov x0, x28
    bl _sb_comp_free
6:  add x26, x26, #DC_SIZE
    b 1b
8:  mov x0, sp
    bl Lmx_pop
9:  LEAVE

; Lmap_label(x0 cstr, w1 light, s0 x, s1 y of the marker): its name under it, at most 25 pixels wide, on a plate
Lmap_label:
    ENTER
    mov x21, x0
    mov w22, w1
    fmov s11, s0
    fmov s12, s1
    ldrb w9, [x0]
    cbz w9, 9f
    ADR x24, _gui                   ; laid out as in Ltag
    ADR x0, em_guikeep
    mov x1, x24
    mov x2, #GU_KEPT
    bl _memcpy
    ADR x0, em_line
    mov w1, #SG_CAP
    mov w2, #8192
    mov w3, #256
    mov w4, #1
    mov w5, #0
    mov w6, #0
    mov x7, #1
    bl _gui_begin
    mov x0, x21
    mov w1, #TX0
    mov w2, #TY0
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    mov w26, w0
    ldr x25, [x24]                  ; GU_NEXT
    mov x0, x24
    ADR x1, em_guikeep
    mov x2, #GU_KEPT
    bl _memcpy
    cmp w26, #0
    b.le 9f
    ADR x9, em_line
    sub x25, x25, x9
    mov w10, #4*HV_SIZE
    udiv w25, w25, w10
    scvtf s9, w26
    fmov s0, #25.0
    fdiv s0, s0, s9
    FK s1, 0.6666667                ; 6 / 9
    fmin s13, s0, s1
    fmov s0, #0.5
    fmul s9, s9, s0                 ; half the width
    movi d8, #0
    movi d10, #0
    ; em_tag: where the text begins, away from the viewer, right and up
    add x9, x20, #E_MX
    ldp q24, q25, [x9]
    ldp q26, q27, [x9, #32]
    fmov s0, #4.0
    fadd s12, s12, s0
    FK s1, -0.1255                  ; -0.125, the text 0.0005 before it and the plate as far behind
    fmla v27.4s, v24.4s, v11.s[0]
    fmla v27.4s, v25.4s, v12.s[0]
    fmla v27.4s, v26.4s, v1.s[0]
    fmov s0, #0.5                   ; Ltag_quads puts them 0.002 of this apart
    fmul v26.4s, v26.4s, v0.s[0]
    fmul v24.4s, v24.4s, v13.s[0]
    fmul v25.4s, v25.4s, v13.s[0]
    fneg v25.4s, v25.4s
    ADR x9, em_tag
    str q27, [x9, #TG_AT]
    str q26, [x9, #TG_AWAY]
    stp q24, q25, [x9, #TG_RIGHT]
    ADR x28, em_fr
    ldr w23, [x28, #EO_BACK]
    mov w9, #0x80                   ; this plate does not follow the option
    str w9, [x28, #EO_BACK]
    mov w0, w25
    mov w1, #0xFF
    mov w2, w22
    mov w3, #0
    bl Ltag_quads
    str w23, [x28, #EO_BACK]
9:  LEAVE

; Lmap_framed(x19 EN of the frame, w24 1 = a glow frame, w26 not 0 = invisible): its map, at E_MX in the middle of the block, turned to its
; side. framed_maps
Lmap_framed:
    ENTER 16
    add x0, x19, #EN_STACK
    mov x1, sp
    bl Lmap_id
    cbz w0, 9f
    movi d0, #0
    movi d1, #0
    fmov s2, #0.5
    FK s3, 0.4375
    cmp w26, #0
    fcsel s2, s2, s3, ne
    bl Lmx_move
    ldr w9, [x19, #HG_TURN]         ; in quarters
    and w9, w9, #3
    add w9, w9, #2
    mov w10, #90
    mul w9, w9, w10
    scvtf s0, w9
    bl Lmx_rz_d
    mov w9, #0x3C000000             ; 1/128
    fmov s0, w9
    bl Lmx_scale
    mov w9, #0xC2800000             ; -64
    fmov s0, w9
    fmov s1, w9
    fmov s2, #-1.0
    bl Lmx_move
    ldr w0, [sp]
    mov w1, #1
    ldr w2, [x20, #E_PLAIN]
    mov w9, #0xfd                   ; a glow frame: sky 240, block 210, which is 13 and a bit
    cmp w24, #0
    csel w2, w9, w2, ne
    bl Lmap_draw
9:  LEAVE

; Lmap_held(w0 id, w1 light): the sheet and the map on it, at the hand's E_MX. held_map
Lmap_held:
    ENTER
    mov w21, w0
    mov w22, w1
    mov w9, #180
    scvtf s0, w9
    bl Lmx_ry_d
    mov w9, #180
    scvtf s0, w9
    bl Lmx_rz_d
    FK s0, 0.38
    bl Lmx_scale
    fmov s0, #-0.5
    fmov s1, #-0.5
    movi d2, #0
    bl Lmx_move
    mov w9, #0x3C000000             ; 1/128
    fmov s0, w9
    bl Lmx_scale
    mov w0, w21
    bl _maps_get
    mov x23, x0
    CSTR x0, "/map/map_background"
    CSTR x9, "/map/map_background_checkerboard"
    cmp x23, #0
    csel x0, x9, x0, ne
    bl Lmap_tex
    cbz w0, 1f
    fmov s0, #-7.0
    fmov s1, #-7.0
    mov w9, #135
    scvtf s2, w9
    fmov s3, s2
    movi d4, #0
    mov w14, w22
    bl Lmap_rect
1:  cbz x23, 9f
    mov w0, w21
    mov w1, #0
    mov w2, w22
    bl Lmap_draw
9:  LEAVE

; Lmap_arm(s12 -1 left or 1 right): that arm at E_MX, as at the end of Lown_arm
Lmap_arm:
    ENTER
    fmov s0, #1.0
    movi d1, #0
    fcmp s12, #0.0
    fcsel s0, s0, s1, mi
    VST s0, A
    ldr w9, [x20, #E_VAR]
    ADR x10, v_player
    add x10, x10, x9, lsl #5
    ldr x0, [x10]
    ldr x1, [x10, #16]
    ADR x9, em_wear
    ldr x9, [x9]
    cmp x9, #0
    csel x1, x9, x1, ne
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_ownarm
    bl Lobj
    LEAVE

; Lown_map(x19 HS*, x25 PL*, x26 SK*, w27 hand, s10 swing, s11 inverse height, s12 side) -> w0 1 when the hand holds a
; map: it is drawn with the arms that hold it. Both hands take it when the other one is empty
Lown_map:
    ENTER 80
    mov x0, x26
    add x1, sp, #64
    bl Lmap_id
    cbz w0, 9f
    ldr w21, [sp, #64]
    mov x0, sp
    bl Lmx_push
    ldr w22, [x19, #HS_FLAGS]
    ubfx w22, w22, #1, #1           ; HF_INVISIBLE: no arms
    FK s15, 3.1415927
    fsqrt s13, s10
    fmul s0, s13, s15
    MSIN s14, s0                    ; sin(root pi)
    fmul s0, s10, s15
    MSIN s9, s0                     ; sin(attack pi)
    cbnz w27, 1f
    add x9, x19, #HS_VIS+SK_SIZE
    ldr w10, [x9, #SK_COUNT]
    ldr w9, [x9, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.eq 5f
1:  ; one hand
    cbnz w22, 2f
    bl Lmap_aside
    fmov s0, #10.0
    FLIP s0, s0
    bl Lmx_rz_d
    bl Lown_arm
    mov x0, sp
    bl Lmx_pop
2:  bl Lmap_aside
    FK s0, 0.51
    FLIP s0, s0
    FK s1, -0.08
    FK s2, 1.2
    fmsub s1, s11, s2, s1
    fmov s2, #-0.75
    bl Lmx_move
    FK s0, 6.2831855
    fmul s0, s13, s0
    MSIN s1, s0
    FK s0, 0.4
    fmul s1, s1, s0
    FK s0, 0.3
    fmsub s1, s14, s0, s1
    fnmul s2, s9, s0
    fmov s0, #-0.5
    fmul s0, s0, s14
    FLIP s0, s0
    bl Lmx_move
    FK s0, -45.0
    fmul s0, s0, s14
    bl Lmx_rx_d
    fmov s0, #-30.0
    fmul s0, s0, s14
    FLIP s0, s0
    bl Lmx_ry_d
    b 8f
5:  ; both: two_handed_map_base
    movi d0, #0
    FK s1, 0.1                      ; 0.2 / 2
    fmul s1, s1, s9
    FK s2, -0.4
    fmul s2, s2, s14
    bl Lmx_move
    ldr s0, [x25, #PL_PITCH]
    FK s1, 45.0
    fdiv s0, s0, s1
    fmov s2, #1.0
    fsub s0, s2, s0
    FK s1, 0.1
    fadd s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fmin s0, s0, s2
    fmul s0, s0, s15
    MCOS s1, s0
    fmov s0, #0.5
    fmsub s13, s1, s0, s0           ; how far it is tilted away
    FK s1, 0.04
    FK s2, 1.2
    fmsub s1, s11, s2, s1
    fmsub s1, s13, s0, s1
    movi d0, #0
    FK s2, -0.72
    bl Lmx_move
    FK s0, -85.0
    fmul s0, s0, s13
    bl Lmx_rx_d
    mov x0, sp
    bl Lmx_push
    cbnz w22, 7f
    fmov s12, #1.0                  ; right, then left
6:  FK s0, 182.0                    ; 90 and 92 about the same axis
    bl Lmx_ry_d
    FK s0, 45.0
    bl Lmx_rx_d
    FK s0, -41.0
    FLIP s0, s0
    bl Lmx_rz_d
    FK s0, 0.3
    FLIP s0, s0
    FK s1, -1.1
    FK s2, 0.45
    bl Lmx_move
    bl Lmap_arm
    mov x0, sp
    bl Lmx_pop
    fcmp s12, #0.0
    fneg s12, s12
    b.gt 6b
7:  fmov s0, #20.0
    fmul s0, s0, s14
    bl Lmx_rx_d
    fmov s0, #2.0
    bl Lmx_scale
8:  mov w0, w21
    ldr w1, [x20, #E_PLAIN]
    bl Lmap_held
    mov w0, #1
9:  LEAVE
; T(f 0.125, -0.125, 0)
Lmap_aside:
    fmov s0, #0.125
    FLIP s0, s0
    fmov s1, #-0.125
    movi d2, #0
    b Lmx_move
