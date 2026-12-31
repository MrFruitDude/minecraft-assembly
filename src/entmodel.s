; entmodel.s: posed quads for entities and chests. Layouts and the renderer side: docs/PARITY-entmodel.md.
; Formulas: reference/horizon/crates/horizon-client/src/mobs (render.rs, anim.rs, body_anim.rs and one
; file per species). Trigonometry in poses is Mth's table (_jm_sin/_jm_cos), in matrices the libm one.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "needle.inc"
.set DISPLAY_DEFS_ONLY, 1
.include "../display.s"

; ---------------------------------------------------------------- pack section (tools/pack/entmodel.py)
.set EH_MODELS, 8       ; u32 count, u32 offset for each table
.set EH_PARTS, 16
.set EH_QUADS, 24
.set EH_NAMES, 32
.set EH_ANIMS, 40
.set EH_CHANS, 48
.set EH_KEYS, 56
.set EH_STRS, 64
.set PT_POSE, 0         ; part: f32[9] x y z xRot yRot zRot xScale yScale zScale
.set PT_NAME, 36        ; u16
.set PT_PARENT, 38      ; i16
.set PT_QUAD, 40        ; u32
.set PT_NQUADS, 44      ; u16
.set PT_SIZE, 48
.set QD_NORMAL, 80      ; quad: 4 x {x y z u v}, then the normal
.set QD_SIZE, 96
.set MAX_PARTS, 47      ; slot 47 takes the writes to parts a model lacks

; MR: a model at run time
.set MR_N, 0            ; u32 parts
.set MR_PARTS, 8        ; pointer
.set MR_MAP, 16         ; u8[384]: PN_* -> part
.set MR_QUADS, 400      ; pointer: the quads its parts count from
.set MR_SIZE, 416

; PO: a pose. The first 40 bytes of PT, with the last word replaced by flags
.set PO_FLAGS, 36       ; u32 1 hidden with children, 2 own cubes hidden
.set PO_SIZE, 48
.set F_X, 0
.set F_Y, 1
.set F_Z, 2
.set F_XR, 3
.set F_YR, 4
.set F_ZR, 5
.set F_XS, 6
.set F_YS, 7
.set F_ZS, 8

; em: this module's state, always in x20
.set V_ONE, 0           ; f32[32], the inputs of a pose table
.set V_POS, 1           ; walk position and speed
.set V_SPD, 2
.set V_AGE, 3
.set V_YR, 4            ; head yaw and pitch against the body, radians
.set V_XR, 5
.set V_SW, 6            ; swing 0..1
.set V_AS, 7            ; 0.5 for a baby, else 1
.set V_A, 8             ; scratch for the pose functions
.set V_B, 9
.set V_C, 10
.set V_D, 11
.set V_E, 12
.set V_F, 13
.set V_G, 14
.set V_PART, 24         ; partial tick
.set V_YD, 25           ; head yaw and pitch, degrees
.set V_XD, 26
.set V_BODY, 27         ; body yaw, degrees
.set E_MX, 128          ; f32[16] current matrix
.set E_BASE, 192        ; f32[16] the entity's matrix
.set E_MAP, 256
.set E_MODEL, 264
.set E_OUT, 272
.set E_LEFT, 280        ; u32 quads that still fit
.set E_COUNT, 284
.set E_LIGHT, 288       ; u32 EV_LIGHT of the body
.set E_PLAIN, 292       ; the same without overlay
.set E_SP, 296
.set E_FP, 304
.set E_EMC, 312
.set E_ITEMFN, 320
.set E_INFOFN, 328
.set E_BLOCKFN, 336
.set E_SEC, 344
.set E_READY, 352
.set E_BODYM, 360       ; cstr model and texture of the body
.set E_BODYT, 368
.set E_NPAGES, 376
.set E_NUP, 380
.set E_L0, 384          ; f32[4] diffuse lights
.set E_L1, 400
.set E_HRIGHT, 416      ; humanoid inputs: AP_*
.set E_HLEFT, 420
.set E_HZOMBIE, 424     ; 0 no, 1 zombie arms, 2 aggressive zombie arms
.set E_HOLDS, 428
.set E_HMELEE, 432      ; swings a weapon from above
.set E_HCHARGE, 436     ; f32 crossbow charge time
.set E_NMODELS, 440
.set E_FLAGS, 444       ; ED flags of this entity
.set E_BOW, 448         ; item ids
.set E_CROSSBOW, 452
.set E_TRIDENT, 456
.set E_TMP, 464         ; f32[16]
.set E_EN, 528
.set E_SAVE, 544         ; f32[16]
.set E_ARMPOSE, 608      ; PO of the arm being used
.set E_VAR, 656          ; variant row
.set E_SHOWN, 660        ; 0 = invisible
.set E_DEATH, 664        ; f32 degrees it falls over
.set E_TNT, 668          ; block state of TNT
.set E_POSEFN, 672      ; what Llayer_mr poses a model with, 0 = rest pose
.set E_COLOR, 680       ; u32 body colour
.set E_PUMPKIN, 684      ; block states of worn blocks
.set E_MUSHROOMS, 688    ; red, brown
.set E_POPPY, 696
.set E_POTION, 700       ; item id
.set E_SIZE, 704
.set LR_BYTES, 32

; SP: a species
.set SP_NAME, 0         ; cstr
.set SP_VARS, 8         ; rows of four cstr: adult model, baby model (0 = adult's), adult and baby texture
.set SP_POSE, 16        ; pose function
.set SP_LAYERS, 24      ; function or 0
.set SP_SCALE, 32       ; function or 0: the renderer's scale()
.set SP_ROT, 40         ; function or 0: replaces the turn to the body yaw
.set SP_ROT2, 48        ; function or 0: after the death fall
.set SP_NVARS, 56       ; u32
.set SP_FLAGS, 60       ; u32 SF1_*
.set SP_IN, 64          ; function or 0: turns the owner module's EN words into the ED words below
.set SP_HAND, 72        ; function(w0 1 = left) or 0: after the arm's own matrix
.set SP_SIZE, 80
.set SF1_HUMANOID, 1    ; wears armour
.set SF1_HOLDS, 2       ; holds items in its hands
.set SF1_FLIP, 4        ; falls on its back when it dies
.set SF1_SKELETON, 8
.set SF1_CROSSED, 16    ; holds items in crossed arms
.set SF1_PLAYER, 32
.set SF1_OBJECT, 64     ; SP_POSE draws all of it
.set SF1_HEAD, 128      ; shows blocks and items worn on its head
.set SF1_VILLAGER, 256  ; a little higher
.set SF1_NOWINGS, 1024  ; wears armour and things on its head, but no wings
.set SF1_LIT, 512       ; block light 15: mob_light.rs mob_packed_light
.set SF1_DIMS, 2048     ; less of it while it has dark ticks left, an i32 in ED_D1: a glow squid
.set SF1_PROBE, 4096    ; without a box it is lit by the brightest block it would fill: a marker

; ED: the species' own words. The renderer works on a copy of the EN record; for species of passive.s,
; hostile.s and explode.s, SP_IN fills these from their layout, for all others EN_DATA0 is this layout.
.set ED_D0, EN_DATA0
.set ED_D1, EN_DATA0+4
.set ED_D2, EN_DATA0+8
.set ED_D3, EN_DATA0+12
.set ED_D4, EN_DATA0+16
.set ED_D5, EN_DATA0+20
.set ED_D6, EN_DATA0+24
.set ED_D7, EN_DATA0+28
.set ED_USE, EN_DATA0+32
.set ED_FLAGS, EN_DATA0+36
.set AI_USING, 100      ; aicore.s: i32 ticks a mob has been using what it holds
.set EA_ID, 0           ; em_ease: i32 network id + 1
.set EA_AGE, 4
.set EA_V, 8            ; f32[6], now and a tick ago
.set EA_SIZE, 32
.set RD_WHO, 8          ; ridewire.s: i32 ids of the rider and of what it is on
.set DF_RIDING, 0       ; bit numbers
.set DF_LEFTY, 1
.set DF_USING, 2
.set DF_USEOFF, 3
.set DF_CHARGED, 4
.set DF_SHAKING, 5
.set DF_SPECTATOR, 6
.set DF_SITTING, 7
.set DF_SADDLE, 8
.set DF_TAME, 9
.set DF_CHEST, 10
.set DF_SHEARED, 11
.set DF_ANGRY, 12
.set DF_A, 13
.set DF_B, 14
.set DF_C, 15          ; players: gliding
.set DF_UPSIDE, 16
.set DF_RIDDEN, 17
.set DF_OWNSWING, 18    ; players: ED_D6, ED_D7 are the swing a tick ago and now (f32), ED_D1 what walking adds to the cape's flap
.set DF_SWOTHER, 19     ; the arm that swings is not the main one
.set DF_SLEEP, 20       ; 3 bits, players and villagers: 0 awake, asleep in a bed that faces 1 north, 2 south, 3 west, 4 east, 5 in none
.set DF_SWINGS, 23      ; with DF_OWNSWING: a swing goes on
.set DF_SPIN, 28        ; players: Riptide spins them (24-27: how they use an item)
.set DF_STAB, 29        ; the swing is a jab with a spear. E_FLAGS has it for everybody, ED_FLAGS with DF_OWNSWING

; EMC: light and camera
.set MC_YAW, 0
.set MC_PITCH, 4
.set MC_SKY, 8
.set MC_BLOCK, 12
.set MC_NETHER, 16

; EV_LIGHT above the 8 light bits, and EV_LAYER
.set OV_WHITE, 8        ; 4 bits: column of the white overlay
.set OV_RED, 1<<12
.set LAY_SKIN, 1<<30
; EV_LAYER of a quad with one of model.s's tiles: this flag and the tile id, uv in 0..1
.set LAY_TILE, 1<<29
.set LAY_GLINT, 1<<24   ; world.metal EL_GLINT: an enchanted item
.set LAY_GLINT_WORN, 1<<25 ; and EL_GLINT_WORN: enchanted armour
.set LAY_SOLID, 1<<17   ; world.metal HL_SOLID

; TR: a texture
.set XR_UV, 0           ; f32 u0 v0 du dv
.set XR_LAYER, 16
.set XR_SIZE, 32
.set PAGE_CELLS, 32     ; 2048 / 64
.set MAX_PAGES, 2
.set BIG_CELLS, 1536     ; pictures of more than a cell leave the rest to the others. The game's own need 1236 in all
.set MAX_TEX, 1024
.set SL_SIZE, 64        ; SL: a place for a skin, further down
.set TR_PAL, 96          ; trims, further down
.set TR_SIZE, 160
.set MAX_TR, 256
.set MAX_SL, 128        ; skins.rs SKIN_SLOTS
; UP: a texture waiting for the GPU
.set UP_PAGE, 0
.set UP_X, 4
.set UP_Y, 8
.set UP_W, 12
.set UP_H, 16
.set UP_PIX, 24
.set UP_SIZE, 32
.set CACHE_N, 4096

; model.s (docs/PARITY-model.md): displays, item layers, item quads, block quads
.set CTX_LEFT, 0
.set CTX_RIGHT, 1
.set CTX_GROUND, 6
.ifndef IL_SIZE
.set IL_QUADS, 0
.set IL_COUNT, 8
.set IL_KIND, 12
.set IL_MAT, 16
.set IL_TINTS, 80
.set IL_SPECIAL, 128
.set IL_SPARG, 136
.set IL_SPARG2, 144
.set IQ_FLAGS, 0
.set IQ_CHARGE, 4
.set IQ_USETICKS, 12
.set IQ_DAMAGE, 60
.set IQ_COUNT, 64
.set IL_SIZE, 160
.set IQD_POS, 0
.set IQD_UV, 48
.set IQD_TILE, 80
.set IQD_TINT, 84
.set IQD_SIZE, 96
.set MQ_BYTES, 272
.set BQ_POS, 0
.set BQ_UV, 24
.set BQ_TINT, 35
.set BQ_TILE, 36
.set BQ_SIZE, 48
.endif

.zerofill __DATA,__bss,em,E_SIZE,4
.zerofill __DATA,__bss,em_en,EN_SIZE,4
.zerofill __DATA,__bss,em_il,8*IL_SIZE,4
.zerofill __DATA,__bss,em_mq,MQ_BYTES,4
.zerofill __DATA,__bss,em_pose,(MAX_PARTS+1)*PO_SIZE,4
.zerofill __DATA,__bss,em_pm,(MAX_PARTS+1)*64,4
.zerofill __DATA,__bss,em_cache,CACHE_N*16,4
.zerofill __DATA,__bss,em_tex,MAX_TEX*XR_SIZE,4
.zerofill __DATA,__bss,em_up,MAX_TEX*UP_SIZE,4
.zerofill __DATA,__bss,em_cells,MAX_PAGES*PAGE_CELLS*4,4
.zerofill __DATA,__bss,em_species,1024,4
.zerofill __DATA,__bss,em_armor,8*4*4,4
.zerofill __DATA,__bss,em_models,8,3
.zerofill __DATA,__bss,em_name2pn,1024,4
.zerofill __DATA,__bss,em_ntex,8,3
.zerofill __DATA,__bss,em_used,4,2    ; cells taken
.zerofill __DATA,__bss,em_side,4,2    ; the picture being read has to have this width and height, or 0
.zerofill __DATA,__bss,em_str,128,4

; EO: what _entm_frame reads
.set EO_FLAGS, 0                    ; u32 1 entity shadows, 2 the HUD is hidden (F1)
.set EO_BACK, 4                     ; u32 opacity of the plate behind names, 0..255
.set EO_TARGET, 8                   ; EN* under the crosshair, or 0
.set EO_DARKEN, 16                  ; i32 how much the sky is darkened now
.set EO_AMBIENT, 20                 ; f32 the dimension's ambient light
.set EO_SIZE, 24
; what the callback says about a name, w1
.set NT_PLAYER, 1                   ; a player's name
.set NT_SHOWN, 2                    ; CustomNameVisible
.set NT_RIDDEN, 4                   ; something rides it
.set NT_AIMED, 16                   ; it is under the crosshair: as EO_TARGET, for a caller who looks only when asked
.set NT_TEAM, 8                     ; its team has decided that it shows
; what em_fr holds after the EO
.set FR_ON, 24
.set FR_NSHADOW, 28
.set FR_NDISC, 32                   ; tags of sneaking players
.set FR_NTAG, 36
.set FR_NAMES, 40                   ; the callback
.set FR_ORIG, 48                    ; EN* the caller gave _entm_build
.set FR_POS, 56                     ; f64[3] where it is drawn
.set FR_X0, 80                      ; i32 where Lshadow's rows and columns begin
.set FR_Y0, 84
.set FR_SIZE, 96
; GL: what glows, further down
.set GL_FN, 0                       ; the callback
.set GL_OUT, 8                      ; EV* where this entity's quads begin
.set GL_N, 16                       ; u32 quads in em_glow
.set GL_ON, 20                      ; u32 this entity glows
.set GL_COLOR, 24                   ; u32 EV_COLOR
.set GL_PUFF, 32                    ; the callback of _entm_set_puff
; TG: the tag being written
.set TG_AT, 0                       ; f32[4] relative to the camera
.set TG_AWAY, 16                    ; the camera's direction
.set TG_RIGHT, 32                   ; a text pixel to the right, up
.set TG_UP, 48

; ---------------------------------------------------------------- macros
; float constant
.macro FK r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
lfk\@: .float \v
    .text
    adrp x17, lfk\@@PAGE
    ldr \r, [x17, lfk\@@PAGEOFF]
.endm
.macro VLD r, v
    ldr \r, [x20, #V_\v*4]
.endm
.macro VST r, v
    str \r, [x20, #V_\v*4]
.endm
; x\r = pose of a part. Pose code keeps x21 = name map, x22 = em_pose.
.macro PP r, part
    ldrb w\r, [x21, #PN_\part]
    add x\r, x\r, x\r, lsl #1
    add x\r, x22, x\r, lsl #4
.endm
.macro PGET s, part, f
    PP 9, \part
    ldr \s, [x9, #F_\f*4]
.endm
.macro PSET part, f, s
    PP 9, \part
    str \s, [x9, #F_\f*4]
.endm
.macro PADD part, f, s
    PP 9, \part
    ldr s31, [x9, #F_\f*4]
    fadd s31, s31, \s
    str s31, [x9, #F_\f*4]
.endm
.macro PHIDE part
    PP 9, \part
    ldr w10, [x9, #PO_FLAGS]
    orr w10, w10, #1
    str w10, [x9, #PO_FLAGS]
.endm
; d = sin or cos of s, through Mth's table. Clobbers x0-x17, v0-v7 and v16-v31.
.macro MSIN d, s
    fcvt d0, \s
    bl _jm_sin
    fmov \d, s0
.endm
.macro MCOS d, s
    fcvt d0, \s
    bl _jm_cos
    fmov \d, s0
.endm
; bit \b of the entity's flags
.macro DFLAG b, to
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #DF_\b, \to
.endm
.macro NOFLAG b, to
    ldr w9, [x20, #E_FLAGS]
    tbz w9, #DF_\b, \to
.endm
; A pose function: x19 EN, x20 em, x21 map, x22 em_pose. May use x23-x28 and d8-d15.
.macro PFN name
    .p2align 2
\name:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro PRET
    ldp x29, x30, [sp], #16
    ret
.endm
.macro RUN t
    ADR x0, \t
    bl Lops
.endm
; ld pair beyond ldp's reach
.macro LDP2 a, b, off
    add x9, x19, #\off
    ldp \a, \b, [x9]
.endm
.macro MOVE x, y, z
    FK s0, \x
    FK s1, \y
    FK s2, \z
    bl Lmx_move
.endm
; rotation about x, y or z by a constant in radians
.macro SPIN ax, v
    FK s0, \v
    bl Lmx_r\ax
.endm
; Pose table row: field = base + amp * f(freq * source + phase) * factor
.set FN_COS, 0
.set FN_SIN, 0x10
.set FN_LIN, 0x20
.set MD_SET, 0
.set MD_ADD, 0x40
.macro O part, f, mode, fn, base, amp=0, src=ONE, freq=1, phase=0, mul=ONE
    .byte PN_\part, F_\f | MD_\mode | FN_\fn, V_\src, V_\mul
    .float \base, \amp, \freq, \phase
.endm
.macro OK part, f, v
    O \part, \f, SET, LIN, \v
.endm
.macro OA part, f, v
    O \part, \f, ADD, LIN, \v
.endm
; field = or += source * amp
.macro OS part, f, amp, src
    O \part, \f, SET, LIN, 0, \amp, \src
.endm
.macro OAS part, f, amp, src
    O \part, \f, ADD, LIN, 0, \amp, \src
.endm
.macro OEND
    .byte 255, 0, 0, 0
.endm
; pointer to a literal in a data table, 0 for ""
.macro QS text
    .ifc "\text",""
    .quad 0
    .else
    .section __TEXT,__cstring,cstring_literals
Lqs\@: .asciz "\text"
    .section __DATA,__const
    .quad Lqs\@
    .endif
.endm

; Part names the code refers to. Order is free; other names of the pack are numbered after these.
.set pn_n, 0
.macro PN name:vararg
    .irp n, \name
    .set PN_\n, pn_n
    .set pn_n, pn_n+1
    .asciz "\n"
    .endr
.endm
.section __TEXT,__const
pn_names:
    PN root, head, hat, body, right_arm, left_arm, right_leg, left_leg, jacket, left_sleeve, right_sleeve, left_pants, right_pants
    PN right_hind_leg, left_hind_leg, right_front_leg, left_front_leg, right_middle_hind_leg, left_middle_hind_leg
    PN right_middle_front_leg, left_middle_front_leg, right_wing, left_wing, nose, arms, tail, tail1, tail2, upper_body
    PN real_head, real_tail, right_ear, left_ear, right_horn, left_horn, neck, mouth, lid, eye, tail0, tail_fin, body_back
    PN right_fin, left_fin, right_blue_fin, left_blue_fin, ribcage, center_head, right_head, left_head, shoulders
    PN cube0, cube1, cube2, cube3, cube4, cube5, cube6, cube7, tentacle0, tentacle1, tentacle2, tentacle3, tentacle4
    PN tentacle5, tentacle6, tentacle7, tentacle8, part0, part1, part2, part3, part4, part5, part6, part7, part8, part9
    PN part10, part11, spike0, spike1, spike2, spike3, spike4, spike5, spike6, spike7, spike8, spike9, spike10, spike11
    PN segment0, segment1, segment2, segment3, segment4, segment5, segment6, layer0, layer1, layer2
    PN left_wing_base, left_wing_tip, right_wing_base, right_wing_tip, tail_base, tail_tip, head_parts, left_chest, right_chest
    PN left_saddle_line, right_saddle_line, mushrooms, egg_belly, bone, stinger, front_legs, middle_legs, back_legs
    PN left_antenna, right_antenna, croaking_body, cube, corals, left_tendril, right_tendril, goggles
    PN left_paddle, right_paddle, bottom, lock, left_top_bristle, left_middle_bristle, left_bottom_bristle
    PN right_top_bristle, right_middle_bristle, right_bottom_bristle, bristle0, bristle1, bristle2
    PN top_gills, left_gills, right_gills, rightItem
    PN shoulder_stick, right_body_stick, left_body_stick, base_plate, upper_jaw, lower_jaw, base, outer_glass, inner_glass
    PN wind_charge, wind, main, jaw, neck0, neck1, neck2, neck3, neck4, tail3, tail4, tail5, tail6, tail7, tail8, tail9
    PN tail10, tail11, left_hind_leg_tip, right_hind_leg_tip, left_hind_foot, right_hind_foot, left_front_leg_tip
    PN right_front_leg_tip, left_front_foot, right_front_foot, flag, bell_body
    PN back, left, right, front, left_lid, right_lid, left_pages, right_pages, flip_page1, flip_page2, cape, box0, box1
    .byte 0
.set PN_COUNT, pn_n

.section __TEXT,__const
.p2align 4
light0: .float 0.16169041, 0.8084521, -0.5659165, 0     ; normalize(0.2, 1, -0.7), lighting of the level
light1: .float -0.16169041, 0.8084521, 0.5659165, 0
; OverlayTexture's red is (255, 0, 0, 178); the shader holds both tables.
.text

; ---------------------------------------------------------------- lookups
; Lcache(x9 key) -> x10 slot {key, value}. Flags eq when the key is there. Keys are literal pointers.
Lcache:
    ADR x11, em_cache
    lsr x12, x9, #2
    eor x12, x12, x9, lsr #13
1:  and x12, x12, #(CACHE_N-1)
    add x10, x11, x12, lsl #4
    ldr x13, [x10]
    cmp x13, x9
    b.eq 2f
    add x12, x12, #1
    cbnz x13, 1b
    cmp x10, #0                     ; ne
2:  ret

; Lbsearch(x0 cstr, x1 records whose first word is a string offset, w2 count, w3 size) -> record or 0
Lbsearch:
    ENTER
    mov x19, x0
    mov x21, x1
    mov w22, w3
    mov w23, #0
    mov w24, w2
    ldr x25, [x20, #E_SEC]
    ldr w9, [x25, #EH_STRS+4]
    add x25, x25, x9
1:  cmp w23, w24
    b.hs 8f
    add w26, w23, w24
    lsr w26, w26, #1
    umaddl x27, w26, w22, x21
    ldr w1, [x27]
    add x1, x25, x1
    mov x0, x19
    bl _strcmp
    cbz w0, 7f
    tbnz w0, #31, 2f
    add w23, w26, #1
    b 1b
2:  mov w24, w26
    b 1b
7:  mov x0, x27
    b 9f
8:  mov x0, #0
9:  LEAVE

; Lmodel_str(x0 cstr) -> MR* or 0, for names put together at run time
Lmodel_str:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x20, #E_SEC]
    ldp w2, w1, [x9, #EH_MODELS]
    add x1, x9, x1
    mov w3, #16
    bl Lbsearch
    cbz x0, 1f
    ldr x9, [x20, #E_SEC]
    ldr w10, [x9, #EH_MODELS+4]
    add x9, x9, x10
    sub x0, x0, x9
    lsr x0, x0, #4
    ADR x9, em_models
    ldr x9, [x9]
    mov w10, #MR_SIZE
    madd x0, x0, x10, x9
1:  ldp x29, x30, [sp], #16
    ret

; Lmodel(x0 literal) -> MR* or 0
Lmodel:
    stp x29, x30, [sp, #-32]!
    mov x9, x0
    bl Lcache
    ldr x0, [x10, #8]
    b.eq 1f
    stp x9, x10, [sp, #16]
    mov x0, x9
    bl Lmodel_str
    ldp x9, x10, [sp, #16]
    stp x9, x0, [x10]
1:  ldp x29, x30, [sp], #32
    ret

; Lcells(w0 columns, w1 rows) -> w0 page<<16 | row<<8 | column of free 64-pixel cells, or -1
Lcells:
    mov w2, #1
    lsl w2, w2, w0
    sub w2, w2, #1                  ; w0 is at most 4 here
    ADR x3, em_cells
    mov w4, #0                      ; page
1:  mov w5, #0                      ; row
2:  add w9, w5, w1
    cmp w9, #PAGE_CELLS
    b.hi 6f
    mov w6, #0                      ; column
3:  add w9, w6, w0
    cmp w9, #PAGE_CELLS
    b.hi 5f
    lsl w10, w2, w6
    mov w7, #0
4:  add w9, w5, w7
    add w9, w9, w4, lsl #5
    ldr w11, [x3, w9, uxtw #2]
    tst w11, w10
    b.ne 7f
    add w7, w7, #1
    cmp w7, w1
    b.lo 4b
    mov w7, #0
8:  add w9, w5, w7                  ; take them
    add w9, w9, w4, lsl #5
    ldr w11, [x3, w9, uxtw #2]
    orr w11, w11, w10
    str w11, [x3, w9, uxtw #2]
    add w7, w7, #1
    cmp w7, w1
    b.lo 8b
    ADR x3, em_used
    ldr w9, [x3]
    madd w9, w0, w1, w9
    str w9, [x3]
    orr w0, w6, w5, lsl #8
    orr w0, w0, w4, lsl #16
    ret
7:  add w6, w6, #1
    b 3b
5:  add w5, w5, #1
    b 2b
6:  add w4, w4, #1
    cmp w4, #MAX_PAGES
    b.lo 1b
    mov w0, #-1
    ret

; Ltexture(x0 literal, path under textures/entity without .png, or under textures with a / first) -> XR*. Reads the jar the first time.
; A texture that is missing or does not fit is drawn in plain vertex colour.
; Instead of a name it takes a place in em_sl
Ltexture:
    ADR x9, em_sl
    sub x9, x0, x9
    cmp x9, #MAX_SL*SL_SIZE
    b.hs 1f
    ret
1:  mov x9, x0
    stp x29, x30, [sp, #-16]!
    bl Lcache
    ldr x0, [x10, #8]
    ldp x29, x30, [sp], #16
    b.ne 1f
    ret
1:  ENTER 304
    mov x19, x9
    mov x21, x10
    bl Lglint_ready                 ; those two lie at the start of the first page
    ADR x9, em_ntex
    ldr w22, [x9]
    cmp w22, #MAX_TEX
    b.lo 2f
    mov w22, #MAX_TEX-1             ; never with 746 textures: share the last record
2:  add w10, w22, #1
    str w10, [x9]
    ADR x23, em_tex
    add x23, x23, x22, lsl #5
    mov w9, #LAY_SOLID
    str w9, [x23, #XR_LAYER]
    stp xzr, xzr, [x23]
    stp x19, x23, [x21]
    sub sp, sp, #16
    str x19, [sp]
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "assets/minecraft/textures/entity/%s.png"
    CSTR x3, "assets/minecraft/textures%s.png"
    ldrb w9, [x19]
    cmp w9, #'/'
    csel x2, x3, x2, eq
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    mov x1, sp
    bl _assets_read
    cbz x0, 9f
    mov x24, x0
    ldr x1, [sp]
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    mov x25, x0
    mov x0, x24
    bl _free
    cbz x25, 9f
    ldp w26, w27, [sp, #8]          ; w, h
    cbz w26, 8f
    cbz w27, 8f
    ADR x9, em_tr
    sub x9, x19, x9
    cmp x9, #MAX_TR*TR_SIZE
    b.hs 21f
    mov x0, x25                     ; a trim: in the colours of its material
    mul w1, w26, w27
    add x2, x19, #TR_PAL
    bl Lrecolor
    cbz w0, 8f
21: ADR x9, em_side
    ldr w9, [x9]
    cmp w9, #0
    csel w26, w26, w9, eq
    csel w27, w27, w9, eq
    ; A resource pack's picture may have any size: half of it until there is room
3:  add w0, w26, #63
    lsr w0, w0, #6
    add w1, w27, #63
    lsr w1, w1, #6
    cmp w0, #4
    b.hi 4f
    cmp w1, #PAGE_CELLS
    b.hi 4f
    mul w9, w0, w1
    cmp w9, #1
    b.ls 31f
    ADR x10, em_used
    ldr w10, [x10]
    add w10, w10, w9
    cmp w10, #BIG_CELLS
    b.hi 4f
31: bl Lcells
    tbz w0, #31, 5f
    cmp w26, #64
    b.hi 4f
    cmp w27, #64
    b.ls 8f                         ; not even one cell is left
4:  lsr w26, w26, #1
    lsr w27, w27, #1
    cmp w26, #0
    cinc w26, w26, eq
    cmp w27, #0
    cinc w27, w27, eq
    b 3b
5:  mov w24, w0
    ldp w1, w2, [sp, #8]
    cmp w1, w26
    ccmp w2, w27, #0, eq
    b.eq 6f
    mov x0, x25
    mov w3, w26
    mov w4, w27
    bl Lresize
    mov x25, x0
    cbz x25, 9f
6:  mov w0, w24
    lsr w9, w0, #16                 ; page
    ubfx w10, w0, #8, #8
    and w11, w0, #0xff
    lsl w10, w10, #6                ; pixels
    lsl w11, w11, #6
    ldr w12, [x20, #E_NUP]
    ADR x13, em_up
    add x13, x13, x12, lsl #5
    add w12, w12, #1
    str w12, [x20, #E_NUP]
    stp w9, w11, [x13, #UP_PAGE]
    stp w10, w26, [x13, #UP_Y]
    str w27, [x13, #UP_H]
    str x25, [x13, #UP_PIX]
    add w12, w9, #1
    ldr w14, [x20, #E_NPAGES]
    cmp w12, w14
    csel w12, w12, w14, hi
    str w12, [x20, #E_NPAGES]
    orr w9, w9, #LAY_SKIN
    str w9, [x23, #XR_LAYER]
    MOV32 w12, 0x3A000000           ; 1/2048
    fmov s4, w12
    ucvtf s0, w11
    ucvtf s1, w10
    ucvtf s2, w26
    ucvtf s3, w27
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    fmul s3, s3, s4
    stp s0, s1, [x23]
    stp s2, s3, [x23, #8]
    b 9f
8:  mov x0, x25
    bl _free
9:  mov x0, x23
    LEAVE

; Lresize(x0 RGBA from malloc, w1 w, w2 h, w3 new w, w4 new h) -> x0 the same picture in that size, or 0. Frees the old one.
; Each new texel is the mean of those it covers, or the one it lies in; the clear ones do not count for the colour. A
; picture without half clear texels gets none
Lresize:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    umull x9, w1, w2                ; is every alpha 0 or 255?
    mov w24, #1
    mov x10, x0
1:  ldr w11, [x10], #4
    lsr w11, w11, #24
    sub w12, w11, #1
    cmp w12, #254
    csel w24, w24, wzr, hs
    subs x9, x9, #1
    b.ne 1b
    umull x0, w3, w4
    lsl x0, x0, #2
    bl _malloc
    mov x25, x0
    cbz x0, 9f
    mov x26, x0
    mov w27, #0                     ; y
2:  umull x9, w27, w21
    udiv x1, x9, x23                ; rows x1 to x2
    add x9, x9, x21
    udiv x2, x9, x23
    add x10, x1, #1
    cmp x2, x10
    csel x2, x2, x10, hi
    mov w28, #0                     ; x
3:  umull x9, w28, w20
    udiv x3, x9, x22
    add x9, x9, x20
    udiv x4, x9, x22
    add x10, x3, #1
    cmp x4, x10
    csel x4, x4, x10, hi
    movi v0.2d, #0                  ; colours times alpha, alphas
    movi v1.2d, #0                  ; colours alone
    mov x5, x1
4:  madd x6, x5, x20, x3
    add x6, x19, x6, lsl #2
    sub x7, x4, x3
5:  ldr s2, [x6], #4
    ushll v2.8h, v2.8b, #0
    ushll v2.4s, v2.4h, #0
    add v1.4s, v1.4s, v2.4s
    mov w8, v2.s[3]
    dup v3.4s, w8
    mov w9, #1
    mov v3.s[3], w9
    mla v0.4s, v2.4s, v3.4s
    subs x7, x7, #1
    b.ne 5b
    add x5, x5, #1
    cmp x5, x2
    b.lo 4b
    sub x5, x2, x1
    sub x7, x4, x3
    mul w5, w5, w7                  ; texels
    mov w6, v0.s[3]                 ; the sum of their alphas
    add w7, w6, w5, lsr #1
    udiv w7, w7, w5
    cmp w7, #128
    csetm w8, hs
    and w8, w8, #255
    cmp w24, #0
    csel w7, w7, w8, eq
    cmp w6, #0
    b.ne 6f
    mov v0.16b, v1.16b
    mov w6, w5
6:  lsr w9, w6, #1
    mov w10, v0.s[0]
    add w10, w10, w9
    udiv w10, w10, w6
    mov w11, v0.s[1]
    add w11, w11, w9
    udiv w11, w11, w6
    mov w12, v0.s[2]
    add w12, w12, w9
    udiv w12, w12, w6
    orr w10, w10, w11, lsl #8
    orr w10, w10, w12, lsl #16
    orr w10, w10, w7, lsl #24
    str w10, [x26], #4
    add w28, w28, #1
    cmp w28, w22
    b.lo 3b
    add w27, w27, #1
    cmp w27, w23
    b.lo 2b
9:  mov x0, x19
    bl _free
    mov x0, x25
    LEAVE

; ---------------------------------------------------------------- matrices
; Column-major affine f32[16] at E_MX, every call multiplies from the right (as PoseStack).
; Lmx_move(s0 x, s1 y, s2 z)
Lmx_move:
    add x9, x20, #E_MX
    ldp q16, q17, [x9]
    ldp q18, q19, [x9, #32]
    fmla v19.4s, v16.4s, v0.s[0]
    fmla v19.4s, v17.4s, v1.s[0]
    fmla v19.4s, v18.4s, v2.s[0]
    str q19, [x9, #48]
    ret
; Lmx_scale3(s0, s1, s2), Lmx_scale(s0)
Lmx_scale:
    fmov s1, s0
    fmov s2, s0
Lmx_scale3:
    add x9, x20, #E_MX
    ldp q16, q17, [x9]
    ldr q18, [x9, #32]
    fmul v16.4s, v16.4s, v0.s[0]
    fmul v17.4s, v17.4s, v1.s[0]
    fmul v18.4s, v18.4s, v2.s[0]
    stp q16, q17, [x9]
    str q18, [x9, #32]
    ret
; Lmx_rx/ry/rz(s0 radians), the _d forms take degrees
.macro ROTATE name, a, b
Lmx_\name\()_d:
    MOV32 w9, 0x3C8EFA35            ; pi / 180
    fmov s1, w9
    fmul s0, s0, s1
Lmx_\name:
    stp x29, x30, [sp, #-16]!
    bl ___sincosf_stret
    add x9, x20, #E_MX
    ldr q16, [x9, #\a*16]
    ldr q17, [x9, #\b*16]
    fmul v18.4s, v16.4s, v1.s[0]    ; a' = a cos + b sin
    fmla v18.4s, v17.4s, v0.s[0]
    fmul v19.4s, v17.4s, v1.s[0]    ; b' = b cos - a sin
    fmls v19.4s, v16.4s, v0.s[0]
    str q18, [x9, #\a*16]
    str q19, [x9, #\b*16]
    ldp x29, x30, [sp], #16
    ret
.endm
    ROTATE rx, 1, 2
    ROTATE ry, 2, 0
    ROTATE rz, 0, 1

; Lpart_mtx(x21 parent matrix, x24 pose, x25 out): parent T(p/16) Rz Ry Rx S (ModelPart.translateAndRotate).
; Clobbers v8-v13.
Lpart_mtx:
    stp x29, x30, [sp, #-16]!
.macro ANGLE f, s, c
    ldr s0, [x24, #F_\f*4]
    fmov \s, wzr
    fmov \c, #1.0
    fcmp s0, #0.0
    b.eq 1f
    bl ___sincosf_stret
    fmov \s, s0
    fmov \c, s1
1:
.endm
    ANGLE XR, s8, s9
    ANGLE YR, s10, s11
    ANGLE ZR, s12, s13
    fmul s0, s13, s11               ; column 0
    fmul s1, s12, s11
    fneg s2, s10
    fmul s6, s13, s10
    fmul s7, s12, s10
    fmul s3, s6, s8                 ; column 1
    fmul s4, s12, s9
    fsub s3, s3, s4
    fmul s4, s7, s8
    fmul s5, s13, s9
    fadd s4, s4, s5
    fmul s5, s11, s8
    fmul s6, s6, s9                 ; column 2
    fmul s16, s12, s8
    fadd s6, s6, s16
    fmul s7, s7, s9
    fmul s16, s13, s8
    fsub s7, s7, s16
    fmul s16, s11, s9
    ldp q20, q21, [x21]
    ldp q22, q23, [x21, #32]
    ldp s17, s18, [x24, #F_XS*4]
    ldr s19, [x24, #F_ZS*4]
    fmul v24.4s, v20.4s, v0.s[0]
    fmla v24.4s, v21.4s, v1.s[0]
    fmla v24.4s, v22.4s, v2.s[0]
    fmul v25.4s, v20.4s, v3.s[0]
    fmla v25.4s, v21.4s, v4.s[0]
    fmla v25.4s, v22.4s, v5.s[0]
    fmul v26.4s, v20.4s, v6.s[0]
    fmla v26.4s, v21.4s, v7.s[0]
    fmla v26.4s, v22.4s, v16.s[0]
    fmul v24.4s, v24.4s, v17.s[0]
    fmul v25.4s, v25.4s, v18.s[0]
    fmul v26.4s, v26.4s, v19.s[0]
    ldp s0, s1, [x24]
    ldr s2, [x24, #8]
    mov w9, #0x3D800000             ; 1/16
    fmov s3, w9
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    fmla v23.4s, v20.4s, v0.s[0]
    fmla v23.4s, v21.4s, v1.s[0]
    fmla v23.4s, v22.4s, v2.s[0]
    stp q24, q25, [x25]
    stp q26, q23, [x25, #32]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- drawing
; Lset_model(x0 MR*): makes it current with its rest pose
Lset_model:
    str x0, [x20, #E_MODEL]
    add x9, x0, #MR_MAP
    str x9, [x20, #E_MAP]
    ldr w10, [x0, #MR_N]
    ldr x11, [x0, #MR_PARTS]
    ADR x12, em_pose
1:  ldp q0, q1, [x11]
    ldr q2, [x11, #32]
    stp q0, q1, [x12]
    str q2, [x12, #32]
    str wzr, [x12, #PO_FLAGS]
    add x11, x11, #PT_SIZE
    add x12, x12, #PO_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; d = (a x b), w = 0. yzx order through ext, three temporaries
.macro CROSS d, a, b, t1, t2
    ext \t1\().16b, \b\().16b, \b\().16b, #4
    mov \t1\().s[2], \b\().s[0]
    ext \t2\().16b, \a\().16b, \a\().16b, #4
    mov \t2\().s[2], \a\().s[0]
    fmul \t1\().4s, \t1\().4s, \a\().4s
    fmls \t1\().4s, \t2\().4s, \b\().4s
    ext \d\().16b, \t1\().16b, \t1\().16b, #4
    mov \d\().s[2], \t1\().s[0]
    mov \d\().s[3], wzr
.endm

; Ldraw(w0 colour, x1 XR*, w2 light word, w3 1 = no diffuse light, 2 = only the front of each quad): the current model in its current
; pose at E_MX. Fills em_pm. A quad's shade is vanilla's: min(1, (max(0,l0.n) + max(0,l1.n)) * 0.6 + 0.4),
; with the normal turned towards the camera as for the back faces of uncullable models.
Ldraw:
    ENTER 32
    str w3, [sp, #16]
    mov w19, w2
    mov x28, x1
    fmov s0, w0
    ushll v0.8h, v0.8b, #0
    ushll v0.4s, v0.4h, #0
    ucvtf v0.4s, v0.4s
    str q0, [sp]
    ldr x9, [x20, #E_MODEL]
    ldr w26, [x9, #MR_N]
    ldr x23, [x9, #MR_PARTS]
    ADR x24, em_pose
    ADR x25, em_pm
1:  ldrsh w9, [x23, #PT_PARENT]
    ldr w12, [x24, #PO_FLAGS]
    add x21, x20, #E_MX
    tbnz w9, #31, 2f
    ADR x21, em_pm
    add x21, x21, x9, lsl #6
    ADR x10, em_pose
    mov w11, #PO_SIZE
    umaddl x10, w9, w11, x10
    ldr w11, [x10, #PO_FLAGS]
    and w11, w11, #1
    orr w12, w12, w11
2:  ldp w9, w10, [x24, #F_XS*4]     ; scale 0 on every axis: not drawn
    ldr w11, [x24, #F_ZS*4]
    orr w9, w9, w10
    orr w9, w9, w11
    lsl w9, w9, #1
    cbnz w9, 3f
    orr w12, w12, #1
3:  str w12, [x24, #PO_FLAGS]
    tbnz w12, #0, 9f
    bl Lpart_mtx
    ldr w12, [x24, #PO_FLAGS]
    cbnz w12, 9f
    ldrh w22, [x23, #PT_NQUADS]
    cbz w22, 9f
    ldr w9, [x23, #PT_QUAD]
    ldr x10, [x20, #E_MODEL]
    ldr x10, [x10, #MR_QUADS]
    mov w11, #QD_SIZE
    umaddl x21, w9, w11, x10
    ldp q16, q17, [x25]
    ldp q18, q19, [x25, #32]
    CROSS v20, v17, v18, v0, v1     ; the cofactors turn normals
    CROSS v21, v18, v16, v0, v1
    CROSS v22, v16, v17, v0, v1
    ldr q26, [x20, #E_L0]
    ldr q27, [x20, #E_L1]
    ldr q24, [sp]
    ldr q25, [x28, #XR_UV]
    ldr w13, [x28, #XR_LAYER]
    ldr w14, [sp, #16]
    ADR x9, em_glint
    ldr w9, [x9]
    cbz w9, 35f
    tbz w13, #30, 35f               ; the shader wants to know where the picture lies: cell, log2 of its size - 4
    orr w13, w13, w9
    mov s0, v25.s[1]
    mov s1, v25.s[2]
    mov s2, v25.s[3]
    fcvtzu w9, s25, #5
    fcvtzu w10, s0, #5
    orr w9, w9, w10, lsl #5
    fcvtzu w10, s1, #11
    fcvtzu w11, s2, #11
    clz w10, w10
    clz w11, w11
    mov w12, #27
    sub w10, w12, w10
    sub w11, w12, w11
    orr w9, w9, w10, lsl #10
    orr w9, w9, w11, lsl #13
    bfi w19, w9, #16, #16
35: ldr x27, [x20, #E_OUT]
    ldr w15, [x20, #E_LEFT]
    ldr w16, [x20, #E_COUNT]
    MOV32 w9, 0x37000000            ; 1/64 texel of a 2048 page: keeps samples off the neighbour texture
    dup v28.2s, w9
    fmov v29.2s, #1.0
4:  cbz w15, 8f
    ldp s0, s1, [x21, #QD_NORMAL]
    ldr s2, [x21, #QD_NORMAL+8]
    fmul v3.4s, v20.4s, v0.s[0]
    fmla v3.4s, v21.4s, v1.s[0]
    fmla v3.4s, v22.4s, v2.s[0]
    fmul v4.4s, v3.4s, v3.4s
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fmov s23, #1.0
    fcmp s4, #0.0
    b.eq 5f
    fsqrt s4, s4
    fdiv s4, s23, s4
    fmul v3.4s, v3.4s, v4.s[0]
5:
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x21, #\i*20]
    ldr s2, [x21, #\i*20+8]
    mov v5.16b, v19.16b
    fmla v5.4s, v16.4s, v0.s[0]
    fmla v5.4s, v17.4s, v1.s[0]
    fmla v5.4s, v18.4s, v2.s[0]
    str d5, [x27, #\i*EV_SIZE+EV_X]
    mov w9, v5.s[2]
    str w9, [x27, #\i*EV_SIZE+EV_Z]
.ifeq \i
    fmul v6.4s, v5.4s, v3.4s        ; the camera is at 0
    faddp v6.4s, v6.4s, v6.4s
    faddp s6, v6.2s
.endif
    ldr d5, [x21, #\i*20+12]
    movi v0.2s, #0
    fmax v5.2s, v5.2s, v0.2s
    fmin v5.2s, v5.2s, v29.2s
.if \i == 0
    mov v30.8b, v5.8b
.elseif \i == 1
    mov v31.8b, v5.8b
.elseif \i == 2
    mov v7.8b, v5.8b
.else
    mov v2.8b, v5.8b
.endif
.endr
    fcmp s6, #0.0
    b.le 6f
    tbnz w14, #1, 75f
    fneg v3.4s, v3.4s
6:  fmul v4.4s, v3.4s, v26.4s
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fmul v5.4s, v3.4s, v27.4s
    faddp v5.4s, v5.4s, v5.4s
    faddp s5, v5.2s
    movi d0, #0
    fmax s4, s4, s0
    fmax s5, s5, s0
    fadd s4, s4, s5
    MOV32 w9, 0x3F19999A            ; 0.6
    fmov s5, w9
    fmul s4, s4, s5
    MOV32 w9, 0x3ECCCCCD            ; 0.4
    fmov s5, w9
    fadd s4, s4, s5
    fmin s4, s4, s23
    tbz w14, #0, 7f
    fmov s4, #1.0
7:  dup v4.4s, v4.s[0]
    mov v4.s[3], v23.s[0]
    fmul v4.4s, v4.4s, v24.4s
    fcvtnu v4.4s, v4.4s
    xtn v4.4h, v4.4s
    xtn v4.8b, v4.8h
    fmov w10, s4
    ; page coordinates, a little towards the middle of the quad
    ext v6.16b, v25.16b, v25.16b, #8
    fadd v0.2s, v30.2s, v31.2s
    fadd v1.2s, v7.2s, v2.2s
    fadd v0.2s, v0.2s, v1.2s
    fmov v1.2s, #0.25
    fmul v0.2s, v0.2s, v1.2s
.macro UV src, i
    fsub v1.2s, v0.2s, \src\().2s
    fcmgt v4.2s, v1.2s, #0.0
    fcmlt v5.2s, v1.2s, #0.0
    and v4.8b, v4.8b, v28.8b
    and v5.8b, v5.8b, v28.8b
    mov v1.8b, v25.8b
    fmla v1.2s, \src\().2s, v6.2s
    fadd v1.2s, v1.2s, v4.2s
    fsub v1.2s, v1.2s, v5.2s
    stur d1, [x27, #\i*EV_SIZE+EV_U]
    stp w13, w10, [x27, #\i*EV_SIZE+EV_LAYER]
    str w19, [x27, #\i*EV_SIZE+EV_LIGHT]
.endm
    UV v30, 0
    UV v31, 1
    UV v7, 2
    UV v2, 3
    add x27, x27, #4*EV_SIZE
    sub w15, w15, #1
    add w16, w16, #1
75: add x21, x21, #QD_SIZE
    subs w22, w22, #1
    b.ne 4b
8:  str x27, [x20, #E_OUT]
    str w15, [x20, #E_LEFT]
    str w16, [x20, #E_COUNT]
9:  add x23, x23, #PT_SIZE
    add x24, x24, #PO_SIZE
    add x25, x25, #64
    subs w26, w26, #1
    b.ne 1b
    LEAVE

; Llayer(x0 model literal, x1 texture literal, w2 colour, w3 LF_*): poses the model with this
; entity's pose function and draws it. Nothing if the pack lacks the model.
.set LF_BRIGHT, 1       ; eyes: full light, no diffuse, no overlay
.set LF_PLAIN, 2        ; no overlay
.set LF_WORN, 4         ; equipment: a hair closer to the camera, no overlay
.set LF_RED, 8          ; overlay without the white part
.set LF_CULL, 32        ; only the front of each quad (entitySolid)
Llayer:
    stp x29, x30, [sp, #-48]!
    stp x1, x2, [sp, #16]
    str x3, [sp, #32]
    bl Lmodel
    ldp x1, x2, [sp, #16]
    ldr x3, [sp, #32]
    ldp x29, x30, [sp], #48
    cbnz x0, Llayer_mr
    ret
.zerofill __DATA,__bss,em_whole,4,2     ; 1 while Lbox measures: no side is left out, wherever the camera is
; Llayer_mr(x0 MR*, ...) likewise
Llayer_mr:
    ENTER 80
    mov x23, x1
    mov w24, w2
    mov w25, w3
    bl Lset_model
    ldr x19, [x20, #E_EN]
    ldr x21, [x20, #E_MAP]
    ADR x22, em_pose
    ldr x9, [x20, #E_POSEFN]
    cbz x9, 1f
    stp x23, x24, [sp]              ; pose functions use x23-x28
    str x25, [sp, #16]
    blr x9
    ldp x23, x24, [sp]
    ldr x25, [sp, #16]
1:  mov x0, x23
    bl Ltexture
    mov x1, x0
    mov w0, w24
    ldr w2, [x20, #E_LIGHT]
    mov w3, #0
    tst w25, #LF_PLAIN|LF_WORN
    b.eq 2f
    ldr w2, [x20, #E_PLAIN]
2:  tbz w25, #3, 3f
    and w2, w2, #~(15<<OV_WHITE)
3:  tbz w25, #0, 4f
    mov w2, #0xff
    mov w3, #1
4:  ubfx w9, w25, #5, #1
    ADR x10, em_whole
    ldr w10, [x10]
    bic w9, w9, w10
    orr w3, w3, w9, lsl #1
    tbz w25, #2, 6f
    add x9, x20, #E_MX
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [sp, #16]
    stp q2, q3, [sp, #48]
    MOV32 w10, 0x3F7FF000           ; 1 - 1/4096 (render.rs, VIEW_OFFSET_Z_LAYERING)
    dup v4.4s, w10
    fmul v0.4s, v0.4s, v4.4s
    fmul v1.4s, v1.4s, v4.4s
    fmul v2.4s, v2.4s, v4.4s
    fmul v3.4s, v3.4s, v4.4s
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    bl Ldraw
    ldp q0, q1, [sp, #16]
    ldp q2, q3, [sp, #48]
    add x9, x20, #E_MX
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    b 7f
6:  bl Ldraw
7:  LEAVE

; ---------------------------------------------------------------- pose tables and keyframes
; Lops(x0 table)
Lops:
    stp x29, x30, [sp, #-48]!
    stp x23, x24, [sp, #16]
    stp d8, d9, [sp, #32]
    mov x23, x0
1:  ldrb w9, [x23]
    cmp w9, #255
    b.eq 9f
    ldrb w10, [x21, x9]
    add x10, x10, x10, lsl #1
    ldrb w24, [x23, #1]
    and w11, w24, #15
    add x10, x22, x10, lsl #4
    add x24, x24, x10, lsl #8       ; pose pointer above the mode byte
    ldrb w9, [x23, #2]
    ldr s0, [x20, x9, lsl #2]
    ldp s1, s2, [x23, #12]
    fmul s0, s0, s1
    fadd s0, s0, s2
    tbnz x24, #5, 3f
    fcvt d0, s0
    tbnz x24, #4, 2f
    bl _jm_cos
    b 3f
2:  bl _jm_sin
3:  ldp s1, s2, [x23, #4]
    ldrb w9, [x23, #3]
    ldr s3, [x20, x9, lsl #2]
    fmul s0, s0, s2
    fmul s0, s0, s3
    fadd s0, s0, s1
    lsr x10, x24, #8
    and x11, x24, #15
    add x10, x10, x11, lsl #2
    tbz x24, #6, 4f
    ldr s1, [x10]
    fadd s0, s0, s1
4:  str s0, [x10]
    add x23, x23, #20
    b 1b
9:  ldp x23, x24, [sp, #16]
    ldp d8, d9, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lanimate(x0 animation literal, w1 milliseconds, s0 scale): KeyframeAnimation.apply over the pose
; (keyframes.rs, horizon-mod-vocab/src/client/keyframe_animation.rs)
.set AN_LENGTH, 4
.set AN_LOOP, 8
.set AN_CHAN, 12
.set AN_NCHANS, 16
.set CH_BONE, 0
.set CH_TARGET, 2
.set CH_KEY, 4
.set CH_NKEYS, 8
Lanimate:
    ENTER 16
    fmov s8, s0
    mov w23, w1
    mov x24, x0
    mov x9, x0
    bl Lcache
    ldr x0, [x10, #8]
    b.eq 1f
    str x10, [sp]
    mov x0, x24
    ldr x9, [x20, #E_SEC]
    ldp w2, w1, [x9, #EH_ANIMS]
    add x1, x9, x1
    mov w3, #32
    bl Lbsearch
    ldr x10, [sp]
    stp x24, x0, [x10]
1:  cbz x0, 9f
    mov x24, x0
    scvtf s9, w23                   ; seconds
    MOV32 w9, 0x447A0000
    fmov s0, w9
    fdiv s9, s9, s0
    ldr s0, [x24, #AN_LENGTH]
    ldr w9, [x24, #AN_LOOP]
    cbz w9, 2f
    fcmp s0, #0.0
    b.le 2f
    fdiv s1, s9, s0
    frintz s1, s1
    fmsub s9, s1, s0, s9
2:  ldp w9, w25, [x24, #AN_CHAN]
    ldr x10, [x20, #E_SEC]
    ldr w11, [x10, #EH_CHANS+4]
    ldr w26, [x10, #EH_KEYS+4]
    add x26, x10, x26
    add x10, x10, x11
    add x24, x10, x9, lsl #4
    ADR x27, em_name2pn
3:  cbz w25, 9f
    ldrh w9, [x24, #CH_BONE]
    ldrh w9, [x27, x9, lsl #1]
    ldrb w9, [x21, x9]
    add x9, x9, x9, lsl #1
    add x9, x22, x9, lsl #4
    ldrb w10, [x24, #CH_TARGET]
    mov w11, #12
    umaddl x9, w10, w11, x9         ; the three fields
    ldp w10, w11, [x24, #CH_KEY]
    cbz w11, 7f
    add x10, x26, x10, lsl #5
    mov w12, #0                     ; first key with seconds <= time
4:  lsl x13, x12, #5
    ldr s0, [x10, x13]
    fcmp s9, s0
    b.ls 5f
    add w12, w12, #1
    cmp w12, w11
    b.lo 4b
5:  subs w12, w12, #1
    csel w12, wzr, w12, lt          ; previous
    sub w14, w11, #1
    add w13, w12, #1
    cmp w13, w14
    csel w13, w14, w13, hi          ; next
    add x15, x10, x12, lsl #5
    add x16, x10, x13, lsl #5
    fmov s1, wzr
    cmp w12, w13
    b.eq 6f
    ldr s0, [x15]
    ldr s2, [x16]
    fsub s1, s9, s0
    fsub s2, s2, s0
    fdiv s1, s1, s2
    fmov s2, wzr
    fmaxnm s1, s1, s2
    fmov s2, #1.0
    fminnm s1, s1, s2
6:  ldr w17, [x16, #28]
    ldur q3, [x15, #16]             ; p1 = previous post (the 4th lane is not used)
    cbnz w17, 8f
    ldur q4, [x16, #4]              ; linear: next pre
    fsub v4.4s, v4.4s, v3.4s
    fmul v4.4s, v4.4s, v1.s[0]
    fadd v0.4s, v3.4s, v4.4s
    b 10f
8:  subs w12, w12, #1               ; Catmull-Rom over the posts
    csel w12, wzr, w12, lt
    add w13, w13, #1
    cmp w13, w14
    csel w13, w14, w13, hi
    add x15, x10, x12, lsl #5
    add x17, x10, x13, lsl #5
    ldur q2, [x15, #16]
    ldur q4, [x16, #16]
    ldur q5, [x17, #16]
    fmov v16.4s, #2.0
    fmov v17.4s, #5.0
    fmov v18.4s, #4.0
    fmov v19.4s, #3.0
    fsub v6.4s, v4.4s, v2.4s        ; (p2 - p0) t
    fmul v6.4s, v6.4s, v1.s[0]
    fmul v0.4s, v3.4s, v16.4s
    fadd v0.4s, v0.4s, v6.4s
    fmul v6.4s, v2.4s, v16.4s       ; (2p0 - 5p1 + 4p2 - p3) t t
    fmls v6.4s, v3.4s, v17.4s
    fmla v6.4s, v4.4s, v18.4s
    fsub v6.4s, v6.4s, v5.4s
    fmul v6.4s, v6.4s, v1.s[0]
    fmul v6.4s, v6.4s, v1.s[0]
    fadd v0.4s, v0.4s, v6.4s
    fmul v6.4s, v3.4s, v19.4s       ; (3p1 - p0 - 3p2 + p3) t t t
    fsub v6.4s, v6.4s, v2.4s
    fmls v6.4s, v4.4s, v19.4s
    fadd v6.4s, v6.4s, v5.4s
    fmul v6.4s, v6.4s, v1.s[0]
    fmul v6.4s, v6.4s, v1.s[0]
    fmul v6.4s, v6.4s, v1.s[0]
    fadd v0.4s, v0.4s, v6.4s
    fmov v16.4s, #0.5
    fmul v0.4s, v0.4s, v16.4s
10: fmul v0.4s, v0.4s, v8.s[0]
    ldr d1, [x9]
    fadd v1.2s, v1.2s, v0.2s
    str d1, [x9]
    ldr s1, [x9, #8]
    mov s2, v0.s[2]
    fadd s1, s1, s2
    str s1, [x9, #8]
7:  add x24, x24, #16
    sub w25, w25, #1
    b 3b
9:  LEAVE

; Lwalk_anim(x0 animation, s0 speed factor, s1 scale factor): KeyframeAnimation.applyWalk
Lwalk_anim:
    VLD s2, POS
    VLD s3, SPD
Lwalk_with:                         ; the same with position s2 and speed s3
    MOV32 w9, 0x42480000
    fmov s4, w9
    fmul s2, s2, s4
    fmul s2, s2, s0
    fcvtzs w1, s2
    fmul s0, s3, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    b Lanimate
; Lrun_anim(x0 animation, w1 byte offset of its start in EN): start is the age it began at + 1, 0 = off
Lrun_anim:
    ldr w9, [x19, w1, uxtw]
    cbz w9, 1f
    sub w9, w9, #1
    scvtf s0, w9
    VLD s1, AGE
    fsub s0, s1, s0
    MOV32 w9, 0x42480000
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzs w1, s0
    fmov s0, #1.0
    b Lanimate
1:  ret
.macro WALKANIM name, sf, scf
    FK s0, \sf
    FK s1, \scf
    CSTR x0, "\name"
    bl Lwalk_anim
.endm
.macro ANIM name, at
    mov w1, #\at
    CSTR x0, "\name"
    bl Lrun_anim
.endm

; ---------------------------------------------------------------- humanoids (anim.rs)
.set SR_DELAY, 0        ; i32 ticks: until it is raised, then how long a hit still dismounts, knocks back, hurts
.set SR_DISMOUNT, 4
.set SR_KNOCK, 8
.set SR_DAMAGE, 12
.set SR_ATTACK, 16      ; how long a jab lasts
.set SR_SIZE, 20
.set AP_EMPTY, 0
.set AP_ITEM, 1
.set AP_BLOCK, 2
.set AP_BRUSH, 3
.set AP_SPYGLASS, 4
.set AP_HORN, 5
.set AP_SPEAR, 6
.set AP_TRIDENT, 7      ; from here on the other arm gives way
.set AP_BOW, 8          ; from here on two-handed
.set AP_XHOLD, 9
.set AP_XCHARGE, 10

.section __TEXT,__const
.p2align 2
t_head:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    OEND
t_quadruped:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
t_legs4:
    O right_hind_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, SPD
    O left_hind_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    O right_front_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    O left_front_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, SPD
    OEND
t_creeper:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O left_hind_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, SPD
    O right_hind_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    O left_front_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    O right_front_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, SPD
    OEND
t_legs2:
    O right_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, SPD
    O left_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    OEND
t_human_walk:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O right_arm, XR, SET, COS, 0, 1, POS, 0.6662, 3.1415927, A
    O left_arm, XR, SET, COS, 0, 1, POS, 0.6662, 0, A
    O right_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 0, A
    O left_leg, XR, SET, COS, 0, 1.4, POS, 0.6662, 3.1415927, A
    OK right_leg, YR, 0.005
    OK left_leg, YR, -0.005
    OK right_leg, ZR, 0.005
    OK left_leg, ZR, -0.005
    OEND
t_riding:
    OA right_arm, XR, -0.62831855
    OA left_arm, XR, -0.62831855
t_riding_legs:
    OK right_leg, XR, -1.4137167
    OK right_leg, YR, 0.31415927
    OK right_leg, ZR, 0.07853982
    OK left_leg, XR, -1.4137167
    OK left_leg, YR, -0.31415927
    OK left_leg, ZR, -0.07853982
    OEND
t_crouch:
    OK body, XR, 0.5
    OA right_arm, XR, 0.4
    OA left_arm, XR, 0.4
    OA right_leg, Z, 4
    OA left_leg, Z, 4
    OA head, Y, 4.2
    OA body, Y, 3.2
    OA left_arm, Y, 3.2
    OA right_arm, Y, 3.2
    OEND
t_bob_right:
    O right_arm, ZR, ADD, COS, 0.05, 0.05, AGE, 0.09
    O right_arm, XR, ADD, SIN, 0, 0.05, AGE, 0.067
    OEND
t_bob_left:
    O left_arm, ZR, ADD, COS, -0.05, -0.05, AGE, 0.09
    O left_arm, XR, ADD, SIN, 0, -0.05, AGE, 0.067
    OEND
t_weapon:                           ; swing_weapon_down with A = sin(swing pi), B = the eased one
    OK right_arm, ZR, 0
    OK left_arm, ZR, 0
    OK right_arm, YR, 0.15707964
    OK left_arm, YR, -0.15707964
    OEND
t_weapon_r:
    O right_arm, XR, SET, COS, -1.8849558, 0.15, AGE, 0.09
    O left_arm, XR, SET, COS, 0, 0.5, AGE, 0.19
    OAS right_arm, XR, 2.2, A
    OAS right_arm, XR, -0.4, B
    OAS left_arm, XR, 1.2, A
    OAS left_arm, XR, -0.4, B
    OEND
t_weapon_l:
    O left_arm, XR, SET, COS, -1.8849558, 0.15, AGE, 0.09
    O right_arm, XR, SET, COS, 0, 0.5, AGE, 0.19
    OAS left_arm, XR, 2.2, A
    OAS left_arm, XR, -0.4, B
    OAS right_arm, XR, 1.2, A
    OAS right_arm, XR, -0.4, B
    OEND
t_melee_arms:                       ; animateZombieArms: A = x, B = y
    OK right_arm, ZR, 0
    OK left_arm, ZR, 0
    OS right_arm, YR, -1, B
    OS left_arm, YR, 1, B
    OS right_arm, XR, 1, A
    OS left_arm, XR, 1, A
    OEND
.text

; Lswing_ab: A = sin(swing pi), B = sin((1 - (1 - swing)^2) pi)
Lswing_ab:
    stp x29, x30, [sp, #-16]!
    FK s14, 3.1415927
    VLD s0, SW
    fmul s0, s0, s14
    MSIN s1, s0
    VST s1, A
    VLD s0, SW
    fmov s1, #1.0
    fsub s0, s1, s0
    fmul s0, s0, s0
    fsub s0, s1, s0
    fmul s0, s0, s14
    MSIN s1, s0
    VST s1, B
    ldp x29, x30, [sp], #16
    ret

; Lpose_arm(w23 AP_*, w24 1 = right): pose_arm. x25 = this arm's pose, x26 = the other's
Lpose_arm:
    stp x29, x30, [sp, #-16]!
    PP 25, left_arm
    PP 26, right_arm
    cmp w24, #0
    csel x9, x26, x25, ne
    csel x26, x25, x26, ne
    mov x25, x9
    fmov s15, #1.0                  ; -1 for the right arm
    fneg s14, s15
    fcsel s15, s14, s15, ne
    PGET s8, head, XR
    PGET s9, head, YR
    ldr s10, [x25, #F_XR*4]
    fmov s11, #0.5
    fmul s10, s10, s11              ; x * 0.5
    FK s12, 1.5707964
    cmp w23, #AP_BLOCK
    b.eq 3f
    cmp w23, #AP_SPYGLASS
    b.eq 4f
    cmp w23, #AP_HORN
    b.eq 5f
    cmp w23, #AP_BOW
    b.eq 6f
    cmp w23, #AP_XHOLD
    b.eq 7f
    cmp w23, #AP_XCHARGE
    b.eq 8f
    cmp w23, #AP_SPEAR
    b.eq 81f
    str wzr, [x25, #F_YR*4]
    cbz w23, 9f
    FK s0, 0.31415927               ; item
    FK s1, 0.62831855               ; brush
    FK s2, 3.1415927                ; trident
    cmp w23, #AP_BRUSH
    fcsel s0, s1, s0, eq
    cmp w23, #AP_TRIDENT
    fcsel s0, s2, s0, eq
    fsub s0, s10, s0
    str s0, [x25, #F_XR*4]
    b 9f
3:  FK s0, 0.9424779
    fsub s10, s10, s0
    FK s0, -1.3962634
    FK s1, 0.43633232
    fmax s2, s8, s0
    fmin s2, s2, s1
    fadd s10, s10, s2
    str s10, [x25, #F_XR*4]
    FK s0, 0.5235988
    fneg s1, s0
    fmax s2, s9, s1
    fmin s2, s2, s0
    fmul s0, s0, s15
    fadd s0, s0, s2
    str s0, [x25, #F_YR*4]
    b 9f
4:  FK s0, 1.9198622
    fsub s0, s8, s0
    ldr w9, [x19, #EN_FLAGS]
    FK s1, 0.2617994
    tbz w9, #11, 1f                 ; EF2_SNEAK
    fsub s0, s0, s1
1:  FK s2, -2.4
    FK s3, 3.3
    fmax s0, s0, s2
    fmin s0, s0, s3
    str s0, [x25, #F_XR*4]
    fmul s1, s1, s15
    fadd s1, s1, s9
    str s1, [x25, #F_YR*4]
    b 9f
5:  FK s0, 1.2
    fneg s1, s0
    fmax s2, s8, s1
    fmin s2, s2, s0
    FK s0, 1.4835298
    fsub s2, s2, s0
    str s2, [x25, #F_XR*4]
    FK s0, 0.5235988
    fmul s0, s0, s15
    fadd s0, s0, s9
    str s0, [x25, #F_YR*4]
    b 9f
6:  FK s0, 0.1                      ; bow: this arm straight ahead, the other 0.4 further in
    fmul s1, s0, s15
    fadd s1, s1, s9
    str s1, [x25, #F_YR*4]
    FK s2, 0.5
    fmul s1, s2, s15
    fsub s1, s9, s1
    str s1, [x26, #F_YR*4]
    fsub s0, s8, s12
    str s0, [x25, #F_XR*4]
    str s0, [x26, #F_XR*4]
    b 9f
7:  FK s0, 0.3                      ; crossbow_hold
    fmul s0, s0, s15
    fadd s0, s0, s9
    str s0, [x25, #F_YR*4]
    FK s0, 0.6
    fmul s0, s0, s15
    fsub s0, s9, s0
    str s0, [x26, #F_YR*4]
    fsub s0, s8, s12
    FK s1, 0.1
    fadd s0, s0, s1
    str s0, [x25, #F_XR*4]
    fmov s1, #1.5
    fsub s0, s8, s1
    str s0, [x26, #F_XR*4]
    b 9f
8:  FK s0, 0.8                      ; crossbow_charge
    fmul s0, s0, s15
    str s0, [x25, #F_YR*4]
    FK s1, -0.97079635
    str s1, [x25, #F_XR*4]
    ldr s2, [x20, #E_HCHARGE]
    ldr w9, [x19, #ED_USE]
    scvtf s3, w9
    ldr x9, [x20, #E_SP]
    ldr w9, [x9, #SP_FLAGS]
    tbnz w9, #5, 80f                ; anim.rs h.charge: whole ticks for a player, piglin.rs: in between too
    VLD s4, PART
    fadd s3, s3, s4
80:
    movi d4, #0
    fmax s3, s3, s4
    fmin s3, s3, s2
    fdiv s3, s3, s2                 ; pulled
    FK s4, 0.45
    fmul s4, s4, s3
    FK s5, 0.4
    fadd s4, s4, s5
    fmul s4, s4, s15
    fneg s4, s4
    str s4, [x26, #F_YR*4]
    fneg s5, s12
    fsub s5, s5, s1
    fmul s5, s5, s3
    fadd s5, s5, s1
    str s5, [x26, #F_XR*4]
    b 9f
81: bl Lspear_arm
9:  ldp x29, x30, [sp], #16
    ret

; Lhumanoid: HumanoidModel.setupAnim with E_HRIGHT, E_HLEFT, E_HZOMBIE, E_HMELEE
PFN Lhumanoid
    VLD s0, SPD
    VST s0, A
    RUN t_human_walk
    NOFLAG RIDING, 1f
    RUN t_riding
1:  ldr w27, [x20, #E_HRIGHT]
    ldr w28, [x20, #E_HLEFT]
    cmp w28, #AP_BOW                ; application_order
    b.hs 2f
    mov w23, w28
    mov w24, #0
    bl Lpose_arm
    cmp w28, #AP_TRIDENT
    b.eq 3f
    mov w23, w27
    mov w24, #1
    bl Lpose_arm
    b 3f
2:  mov w23, w27
    mov w24, #1
    bl Lpose_arm
    cmp w27, #AP_TRIDENT
    b.hs 3f
    mov w23, w28
    mov w24, #0
    bl Lpose_arm
3:  VLD s0, SW
    fcmp s0, #0.0
    b.le 5f
    ldr w9, [x20, #E_HMELEE]
    cbz w9, 4f
    bl Lweapon
    b 5f
4:  bl Lattack
5:  ldr w25, [x20, #E_HZOMBIE]
    cbz w25, 7f
    cmp w27, #AP_SPEAR              ; a spear keeps both arms
    ccmp w28, #AP_SPEAR, #4, ne
    b.eq 7f
    ; zombie arms: AbstractZombieModel / animateZombieArms
    bl Lswing_ab
    VLD s8, A
    VLD s9, B
    fmov s10, #1.0
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x20, #E_HOLDS]
    tst w9, #EF2_BABY
    ccmp w10, #0, #4, ne
    cset w26, eq                    ; raise = !baby || !holding
    fneg s11, s10
    fcsel s10, s10, s11, eq
    fmul s8, s8, s10                ; ym
    FK s0, -1.3962634               ; -pi / 2.25
    FK s1, -2.0943952               ; -pi / 1.5
    cmp w25, #2
    fcsel s0, s1, s0, eq
    movi d1, #0
    cmp w26, #0
    fcsel s0, s0, s1, ne
    FK s1, 1.2
    fmul s1, s1, s8
    fadd s0, s0, s1
    FK s1, 0.4
    fmul s1, s1, s9
    fsub s0, s0, s1                 ; x
    FK s1, 0.1
    FK s2, 0.6
    fmul s2, s2, s8
    fsub s1, s1, s2                 ; y
    fmul s1, s1, s10
    fneg s2, s1
    cmp w27, #AP_TRIDENT
    b.eq 6f
    PP 9, right_arm
    stp s0, s2, [x9, #F_XR*4]
    str wzr, [x9, #F_ZR*4]
6:  cmp w28, #AP_TRIDENT
    b.eq 7f
    PP 9, left_arm
    stp s0, s1, [x9, #F_XR*4]
    str wzr, [x9, #F_ZR*4]
7:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #11, 8f                 ; EF2_SNEAK
    RUN t_crouch
8:  cmp w27, #AP_SPYGLASS
    b.eq 9f
    RUN t_bob_right
9:  cmp w28, #AP_SPYGLASS
    b.eq 10f
    RUN t_bob_left
10: PRET

; Lweapon: swing_weapon_down
PFN Lweapon
    bl Lswing_ab
    RUN t_weapon
    ADR x0, t_weapon_r
    ADR x1, t_weapon_l
    ldr w9, [x20, #E_FLAGS]
    tst w9, #1<<DF_LEFTY
    csel x0, x0, x1, eq
    bl Lops
    RUN t_bob_right
    RUN t_bob_left
    PRET

; Lattack: HumanoidModel.setupAttackAnimation, the whack
PFN Lattack
    VLD s8, SW
    FK s12, 3.1415927
    fsqrt s0, s8
    fmul s0, s0, s12
    fadd s0, s0, s0
    MSIN s9, s0
    FK s0, 0.2
    fmul s9, s9, s0                 ; body yaw
    ldr w23, [x20, #E_FLAGS]
    eor w23, w23, w23, lsr #(DF_SWOTHER - DF_LEFTY)
    and w23, w23, #1<<DF_LEFTY      ; the left arm swings
    cbz w23, 1f
    fneg s9, s9
1:  PSET body, YR, s9
    MSIN s10, s9
    MCOS s11, s9
    VLD s1, AS
    fmov s0, #5.0
    fmul s10, s10, s0
    fmul s10, s10, s1
    fmul s11, s11, s0
    fmul s11, s11, s1
    PP 24, right_arm
    PP 25, left_arm
    str s10, [x24, #F_Z*4]
    fneg s0, s11
    str s0, [x24, #F_X*4]
    fneg s0, s10
    str s0, [x25, #F_Z*4]
    str s11, [x25, #F_X*4]
    DFLAG STAB, 2f
3:
.irp r, x24, x25
    ldr s0, [\r, #F_YR*4]
    fadd s0, s0, s9
    str s0, [\r, #F_YR*4]
.endr
    ldr s0, [x25, #F_XR*4]
    fadd s0, s0, s9
    str s0, [x25, #F_XR*4]
    cmp w23, #0
    csel x24, x24, x25, eq          ; the arm that hits
    fmov s0, #1.0                   ; Ease.outQuart
    fsub s1, s0, s8
    fmul s1, s1, s1
    fmul s1, s1, s1
    fsub s0, s0, s1
    fmul s0, s0, s12
    MSIN s13, s0
    fmul s0, s8, s12
    MSIN s14, s0
    PGET s0, head, XR
    FK s1, 0.7
    fsub s0, s1, s0                 ; -(head - 0.7)
    fmul s0, s0, s14
    fmov s1, #0.75
    fmul s0, s0, s1
    FK s1, 1.2
    fmul s1, s1, s13
    fadd s0, s0, s1
    ldr s1, [x24, #F_XR*4]
    fsub s1, s1, s0
    str s1, [x24, #F_XR*4]
    ldp s0, s1, [x24, #F_YR*4]
    fadd s2, s9, s9
    fadd s0, s0, s2
    FK s2, 0.4
    fmul s2, s2, s14
    fsub s1, s1, s2
    stp s0, s1, [x24, #F_YR*4]
    PRET
2:  ldr x9, [x20, #E_SP]            ; anim.rs: only players' arms (Hum.stab), the others strike with it
    ldr w9, [x9, #SP_FLAGS]
    tst w9, #SF1_PLAYER
    b.eq 3b
    cmp w23, #0
    csel x24, x24, x25, eq
    bl Lspear_swing
    ldr s1, [x24, #F_XR*4]
    fadd s1, s1, s0
    str s1, [x24, #F_XR*4]
    PRET

; Larm_poses: E_HRIGHT/E_HLEFT for a player (AvatarRenderer.getArmPose, anim.rs humanoid_arm_poses)
Larm_poses:
    mov x7, x30
    mov w0, #0
    bl Lspear_use
    cmp x0, #0
    cset w8, ne
    mov w0, #1
    bl Lspear_use
    cmp x0, #0
    cset w2, ne
    mov x30, x7
    ldr w9, [x20, #E_FLAGS]
    ldr w10, [x19, #EN_EQUIP+SK_ITEM]
    ldr w11, [x19, #EN_EQUIP+SK_SIZE+SK_ITEM]
    ldr w12, [x19, #ED_USE]
    ubfx w13, w9, #24, #4           ; use pose
    tst w9, #1<<DF_USING
    csel w13, wzr, w13, eq
    mov w1, #AP_ITEM
    tst w9, #1<<DF_USEOFF
    csel w14, w13, wzr, eq          ; main hand
    csel w15, wzr, w13, eq
    cmp w14, #0
    csel w14, w1, w14, eq
    cmp w15, #0
    csel w15, w1, w15, eq
    tbz w9, #DF_CHARGED, 1f
    VLD s0, SW
    fcmp s0, #0.0
    b.ne 1f
    ldr w16, [x20, #E_CROSSBOW]
    mov w1, #AP_XHOLD
    cmp w10, w16
    csel w14, w1, w14, eq
    cmp w11, w16
    csel w15, w1, w15, eq
1:  mov w1, #AP_SPEAR               ; a spear is held out, at rest too
    cmp w8, #0
    csel w14, w1, w14, ne
    cmp w2, #0
    csel w15, w1, w15, ne
    cmp w10, #0
    csel w14, wzr, w14, eq
    cmp w11, #0
    csel w15, wzr, w15, eq
    cmp w14, #AP_TRIDENT
    csel w15, wzr, w15, hs
    tst w9, #1<<DF_LEFTY
    csel w10, w14, w15, eq
    csel w11, w15, w14, eq
    str w10, [x20, #E_HRIGHT]
    str w11, [x20, #E_HLEFT]
    ret

; swim amount from ED_D4: swim() of anim.rs
.section __TEXT,__const
.p2align 2
t_spectator:
    OEND
.text
Llerp_field:                        ; x9 pose field pointer, s0 amount, s1 target
    ldr s2, [x9]
    fsub s3, s1, s2
    fmul s3, s3, s0
    fadd s2, s2, s3
    str s2, [x9]
    ret
; the same along the shorter way round (rot_lerp_rad)
Lrot_field:
    ldr s2, [x9]
    fsub s3, s1, s2
    FK s4, 3.1415927
    fneg s6, s4
    fadd s5, s4, s4
1:  fcmp s3, s6
    b.pl 2f
    fadd s3, s3, s5
    b 1b
2:  fcmp s3, s4
    b.mi 3f
    fsub s3, s3, s5
    b 2b
3:  fmul s3, s3, s0
    fadd s2, s2, s3
    str s2, [x9]
    ret
PFN Lswim
    ldr s8, [x19, #ED_D4]
    fcmp s8, #0.0
    b.le 9f
    DFLAG C, 1f                     ; gliding: the head stays up
    PP 9, head
    add x9, x9, #F_XR*4
    fmov s0, s8
    FK s1, -0.7853982
    bl Lrot_field
1:
    DFLAG USING, 6f
    VLD s0, POS
    fmov s1, #26.0
    fdiv s2, s0, s1
    frintz s2, s2
    fmsub s9, s2, s1, s0            ; pos % 26
    FK s10, 3.1415927
    FK s15, 1.8707964
    fmov s0, #14.0
    fcmp s9, s0
    b.pl 1f
    MOV32 w9, 0x42820000            ; 65
    fmov s1, w9
    fmul s2, s9, s9
    fmul s3, s9, s1
    fsub s2, s2, s3
    fmul s2, s2, s15
    MOV32 w9, 0xC4328000            ; 14 * 14 - 65 * 14 = -714
    fmov s3, w9
    fdiv s2, s2, s3
    movi d11, #0
    fadd s12, s10, s2               ; left z, right z
    fsub s13, s10, s2
    b 3f
1:  fmov s1, #22.0
    fcmp s9, s1
    b.pl 2f
    fsub s2, s9, s0
    fmov s3, #0.125
    fmul s2, s2, s3
    FK s11, 1.5707964
    fmul s11, s11, s2
    fmul s3, s15, s2
    FK s12, 5.012389
    fsub s12, s12, s3
    FK s13, 1.2707963
    fadd s13, s13, s3
    b 3f
2:  fsub s2, s9, s1
    fmov s3, #0.25
    fmul s2, s2, s3
    FK s11, 1.5707964
    fmul s3, s11, s2
    fsub s11, s11, s3
    fmov s12, s10
    fmov s13, s10
3:  fmov s14, s8                    ; a swinging arm does not stroke
    fmov s15, s8
    ldr w9, [x20, #E_FLAGS]
    ubfx w10, w9, #DF_SWINGS, #1
    ldr w11, [x19, #EN_SWING]
    cmp w11, #0
    cset w11, gt
    tst w9, #1<<DF_OWNSWING
    csel w10, w10, w11, ne
    cbz w10, 4f
    eor w9, w9, w9, lsr #(DF_SWOTHER - DF_LEFTY)
    movi d0, #0
    tst w9, #1<<DF_LEFTY
    fcsel s14, s0, s14, ne          ; left
    fcsel s15, s15, s0, ne          ; right
4:  PP 23, left_arm
.irp i, 0, 1, 2
    add x9, x23, #(F_XR+\i)*4
    fmov s0, s14
  .if \i == 0
    fmov s1, s11
  .elseif \i == 1
    fmov s1, s10
  .else
    fmov s1, s12
  .endif
    bl Lrot_field
.endr
    PP 23, right_arm
.irp i, 0, 1, 2
    add x9, x23, #(F_XR+\i)*4
    fmov s0, s15
  .if \i == 0
    fmov s1, s11
  .elseif \i == 1
    fmov s1, s10
  .else
    fmov s1, s13
  .endif
    bl Llerp_field
.endr
6:  VLD s9, POS
    FK s0, 0.33333334
    fmul s9, s9, s0
    FK s0, 3.1415927
    fadd s0, s0, s9
    MCOS s10, s0
    MCOS s11, s9
    FK s12, 0.3
    fmul s1, s10, s12
    fmov s0, s8
    PP 9, left_leg
    add x9, x9, #F_XR*4
    bl Llerp_field
    fmul s1, s11, s12
    fmov s0, s8
    PP 9, right_leg
    add x9, x9, #F_XR*4
    bl Llerp_field
9:  PRET

PFN Lpose_player
    str wzr, [x20, #E_HZOMBIE]
    str wzr, [x20, #E_HMELEE]
    bl Larm_poses
    MOV32 w9, 0x41C80000            ; 25 ticks unless the item says otherwise
    str w9, [x20, #E_HCHARGE]
    NOFLAG C, 1f
    bl Lfly_in
1:  bl Lhumanoid
    NOFLAG C, 1f
    bl Lfly_out
1:  bl Lswim
    ldr w23, [x19, #ED_D0]          ; hidden layers, vanilla's PlayerModelPart bits
.macro HIDEBIT b, part
    tbz w23, #\b, 1f
    PHIDE \part
1:
.endm
    HIDEBIT 1, jacket
    HIDEBIT 2, left_sleeve
    HIDEBIT 3, right_sleeve
    HIDEBIT 4, left_pants
    HIDEBIT 5, right_pants
    HIDEBIT 6, hat
    NOFLAG SPECTATOR, 9f
    PHIDE body
    PHIDE right_arm
    PHIDE left_arm
    PHIDE right_leg
    PHIDE left_leg
9:  PRET

; Lmob_arms: E_HRIGHT/E_HLEFT of a mob (HumanoidMobRenderer.getArmPose, anim.rs humanoid_arm_poses): empty, or the
; main one holds a spear out. Clobbers x0, x9-x14, d0, d1
Lmob_arms:
    mov x7, x30
    str xzr, [x20, #E_HRIGHT]
    mov w0, #0
    bl Lspear_use
    cbz x0, 1f
    ldr w9, [x20, #E_FLAGS]
    ubfx w9, w9, #DF_LEFTY, #1
    add x10, x20, #E_HRIGHT
    mov w11, #AP_SPEAR
    str w11, [x10, x9, lsl #2]
1:  ret x7
PFN Lpose_zombie
    bl Lmob_arms
    str wzr, [x20, #E_HMELEE]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_AGGRESSIVE
    mov w10, #1
    cinc w10, w10, ne
    str w10, [x20, #E_HZOMBIE]
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    str w9, [x20, #E_HOLDS]
    bl Lhumanoid
    PRET

PFN Lpose_drowned
    bl Lmob_arms
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #EN_EQUIP+SK_ITEM]
    ldr w11, [x20, #E_TRIDENT]
    str w10, [x20, #E_HOLDS]
    str wzr, [x20, #E_HMELEE]
    tst w9, #EF2_AGGRESSIVE
    mov w12, #1
    cinc w12, w12, ne
    str w12, [x20, #E_HZOMBIE]
    b.eq 1f
    cmp w10, w11
    b.ne 1f
    mov w9, #AP_TRIDENT
    ldr w10, [x20, #E_FLAGS]
    add x11, x20, #E_HRIGHT
    ubfx w10, w10, #DF_LEFTY, #1
    str w9, [x11, x10, lsl #2]
1:  bl Lhumanoid
    ldr s8, [x19, #ED_D4]           ; drowned_swim
    fcmp s8, #0.0
    b.le 9f
    VLD s0, AGE
    FK s1, 0.1
    fmul s0, s0, s1
    MSIN s9, s0
    fmul s9, s9, s8
.macro SWIMARM part, z, sg
    PP 23, \part
    add x9, x23, #F_XR*4
    fmov s0, s8
    FK s1, -2.5132742
    bl Lrot_field
    FK s0, 0.35
    fmul s0, s0, s9
    ldr s1, [x23, #F_XR*4]
    \sg s1, s1, s0
    str s1, [x23, #F_XR*4]
    add x9, x23, #F_ZR*4
    fmov s0, s8
    FK s1, \z
    bl Lrot_field
.endm
    SWIMARM right_arm, -0.15, fadd
    SWIMARM left_arm, 0.15, fsub
    FK s0, 0.55
    fmul s8, s9, s0
    PADD right_leg, XR, s8
    fneg s8, s8
    PADD left_leg, XR, s8
    PP 9, head
    str wzr, [x9, #F_XR*4]
9:  PRET

PFN Lpose_skeleton
    str xzr, [x20, #E_HRIGHT]
    str wzr, [x20, #E_HZOMBIE]
    str wzr, [x20, #E_HMELEE]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #EN_EQUIP+SK_ITEM]
    ldr w11, [x20, #E_BOW]
    cmp w10, w11
    cset w23, ne                    ; 1 = no bow
    tst w9, #EF2_AGGRESSIVE
    csel w23, wzr, w23, eq          ; 1 = melee arms
    ccmp w10, w11, #0, ne
    b.ne 1f
    mov w9, #AP_BOW
    ldr w10, [x20, #E_FLAGS]
    add x11, x20, #E_HRIGHT
    ubfx w10, w10, #DF_LEFTY, #1
    str w9, [x11, x10, lsl #2]
1:  str w23, [x20, #E_HOLDS]
    bl Lhumanoid
    ldr w23, [x20, #E_HOLDS]
    cbz w23, 2f
    FK s8, -1.5707964
    bl Lmelee_arms
2:  NOFLAG SHEARED, 9f
    PHIDE mushrooms
9:  PRET

; Lmelee_arms(s8 raised angle; adds the swing like SkeletonModel): x = s8 - (1.2 a - 0.4 b)
PFN Lmelee_arms
    bl Lswing_ab
    VLD s9, A
    VLD s10, B
    FK s0, 1.2
    fmul s0, s0, s9
    FK s1, 0.4
    fmul s1, s1, s10
    fsub s0, s0, s1
    fsub s0, s8, s0
    VST s0, A
    FK s0, 0.1
    FK s1, 0.6
    fmul s1, s1, s9
    fsub s0, s0, s1
    VST s0, B
    RUN t_melee_arms
    RUN t_bob_right
    RUN t_bob_left
    PRET

PFN Lpose_enderman
    ldr w9, [x20, #E_FLAGS]         ; enderman.rs asks for no main arm: it always strikes with the right one
    bic w9, w9, #1<<DF_LEFTY
    str w9, [x20, #E_FLAGS]
    str xzr, [x20, #E_HRIGHT]
    str wzr, [x20, #E_HZOMBIE]
    str wzr, [x20, #E_HMELEE]
    bl Lhumanoid
    FK s4, 0.4
    fneg s5, s4
    fmov s3, #0.5
.irp part, right_arm, left_arm, right_leg, left_leg
    PGET s0, \part, XR
    fmul s0, s0, s3
    fmax s0, s0, s5
    fmin s0, s0, s4
    str s0, [x9, #F_XR*4]
.endr
    ldr w9, [x19, #ED_D0]
    cbz w9, 1f
    RUN t_carry
1:  NOFLAG ANGRY, 2f
    RUN t_creepy
2:  PRET
.section __TEXT,__const
.p2align 2
t_carry:
    OK right_arm, XR, -0.5
    OK left_arm, XR, -0.5
    OK right_arm, ZR, 0.05
    OK left_arm, ZR, -0.05
    OEND
t_creepy:
    OA head, Y, -5
    OA hat, Y, 5
    OEND
.text

; ---------------------------------------------------------------- simple animals, slimes
PFN Lpose_quadruped
    RUN t_quadruped
    PRET
PFN Lpose_creeper
    RUN t_creeper
    PRET
PFN Lpose_head
    RUN t_head
    PRET
; anything without a pose of its own: whatever of head and legs it has
PFN Lpose_any
    RUN t_quadruped
    RUN t_legs2
    PRET

; SheepModel (anim.rs): D2 = eat ticks, 40 down to 0
PFN Lpose_sheep
    RUN t_quadruped
    ldr w23, [x19, #ED_D2]
    VLD s8, PART
    scvtf s9, w23
    fsub s9, s9, s8                 ; t - partial
    cmp w23, #0
    b.le 3f
    fmov s10, #1.0
    cmp w23, #4
    b.ge 1f
    fmov s0, #0.25
    fmul s10, s9, s0
    b 2f
1:  cmp w23, #36
    b.le 2f
    MOV32 w9, 0x42200000            ; 40
    fmov s0, w9
    fsub s0, s0, s9
    fmov s1, #0.25
    fmul s10, s0, s1
2:  fmov s0, #9.0
    fmul s0, s0, s10
    VLD s1, AS
    fmul s0, s0, s1
    PADD head, Y, s0
    FK s11, 0.62831855
    cmp w23, #4
    b.le 4f
    cmp w23, #36
    b.gt 4f
    fmov s0, #4.0
    fsub s0, s9, s0
    MOV32 w9, 0x3F65999A            ; 28.7 / 32
    fmov s1, w9
    fmul s0, s0, s1
    MSIN s0, s0
    FK s1, 0.21991149
    fmul s0, s0, s1
    fadd s11, s11, s0
4:  PSET head, XR, s11
3:  PRET

; ChickenModel: D4/D5 flap now and before, D6/D7 flap speed now and before
PFN Lpose_chicken
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 1f
    RUN t_head
1:  RUN t_legs2
    VLD s8, PART
    ldr s0, [x19, #ED_D4]
    ldr s1, [x19, #ED_D5]
    fsub s0, s0, s1
    fmadd s0, s0, s8, s1
    ldr s9, [x19, #ED_D6]
    ldr s1, [x19, #ED_D7]
    fsub s9, s9, s1
    fmadd s9, s9, s8, s1
    MSIN s0, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    fmul s0, s0, s9
    PSET right_wing, ZR, s0
    fneg s0, s0
    PSET left_wing, ZR, s0
    PRET

; SpiderModel: the four pairs, hind to front, with phases 0, pi, pi/2, 3pi/2
PFN Lpose_spider
    RUN t_head
    VLD s0, POS
    FK s1, 0.6662
    fmul s8, s0, s1
    VLD s9, SPD
    FK s0, 0.4
    fmul s9, s9, s0
.macro SPIDERPAIR phase, right, left
    FK s0, \phase
    fadd s1, s8, s8
    fadd s0, s0, s1
    MCOS s10, s0
    fneg s10, s10
    fmul s10, s10, s9               ; swing
    FK s0, \phase
    fadd s0, s0, s8
    MSIN s11, s0
    fmul s11, s11, s9
    fabs s11, s11                   ; step
    PADD \right, YR, s10
    PADD \right, ZR, s11
    fneg s10, s10
    fneg s11, s11
    PADD \left, YR, s10
    PADD \left, ZR, s11
.endm
    SPIDERPAIR 0.0, right_hind_leg, left_hind_leg
    SPIDERPAIR 3.1415927, right_middle_hind_leg, left_middle_hind_leg
    SPIDERPAIR 1.5707964, right_middle_front_leg, left_middle_front_leg
    SPIDERPAIR 4.712389, right_front_leg, left_front_leg
    PRET

PFN Lpose_none
    PRET
; LavaSlimeModel: D4/D5 squish now and before
PFN Lpose_magma
    VLD s2, PART
    ldr s0, [x19, #ED_D4]
    ldr s1, [x19, #ED_D5]
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    movi d1, #0
    fmax s0, s0, s1
    FK s1, 1.7
    fmul s0, s0, s1
    fmov s1, #-4.0
    fmov s3, #1.0
.irp i, 0, 1, 2, 3, 4, 5, 6, 7
    fmul s2, s0, s1
    PSET cube\i, Y, s2
    fadd s1, s1, s3
.endr
    PRET

; ---------------------------------------------------------------- the renderers' scale()
PFN Lscale_player
    FK s0, 0.9375
    bl Lmx_scale
    PRET
PFN Lscale_creeper
    bl Lswelling
    fmov s8, s0
    MOV32 w9, 0x42C80000
    fmov s1, w9
    fmul s0, s0, s1
    MSIN s0, s0
    fmul s0, s0, s8
    FK s1, 0.01
    fmov s2, #1.0
    fmadd s9, s0, s1, s2            ; wobble
    movi d0, #0
    fmax s8, s8, s0
    fmin s8, s8, s2
    fmul s8, s8, s8
    fmul s8, s8, s8
    FK s0, 0.4
    fmadd s0, s8, s0, s2
    fmul s0, s0, s9
    FK s1, 0.1
    fmadd s1, s8, s1, s2
    fdiv s1, s1, s9
    fmov s2, s0
    bl Lmx_scale3
    PRET
; Creeper.getSwelling -> s0. D0 now, D1 before, D2 fuse length
Lswelling:
    ldr w9, [x19, #ED_D0]
    ldr w10, [x19, #ED_D1]
    ldr w11, [x19, #ED_D2]
    cmp w11, #3
    mov w12, #30
    csel w11, w12, w11, lt
    sub w11, w11, #2
    sub w9, w9, w10
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    VLD s3, PART
    fmadd s0, s0, s3, s1
    fdiv s0, s0, s2
    ret
; cube.rs scale: D0 size
PFN Lscale_slime
    FK s0, 0.999
    bl Lmx_scale
    movi d0, #0
    FK s1, 0.001
    movi d2, #0
    bl Lmx_move
    bl Lscale_magma
    PRET
PFN Lscale_magma
    ldr w9, [x19, #ED_D0]
    cmp w9, #1
    csinc w9, w9, wzr, ge
    scvtf s4, w9                    ; size
    VLD s2, PART
    ldr s0, [x19, #ED_D4]
    ldr s1, [x19, #ED_D5]
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    fmov s3, #1.0
    fmov s1, #0.5
    fmadd s1, s4, s1, s3
    fdiv s0, s0, s1
    fadd s0, s0, s3
    fdiv s0, s3, s0                 ; w
    fdiv s1, s3, s0
    fmul s1, s1, s4
    fmul s0, s0, s4
    fmov s2, s0
    bl Lmx_scale3
    PRET

; ---------------------------------------------------------------- layers
.set LF_ALWAYS, 16      ; also on an invisible body
.macro LAYER model, tex, colour, flags
    CSTR x0, "\model"
    CSTR x1, "\tex"
    MOV32 w2, \colour
    mov w3, #\flags
    bl Llayer_seen
.endm
.macro EYES model, tex
    LAYER "\model", "\tex", 0xFFFFFFFF, LF_BRIGHT|LF_ALWAYS
.endm
Llayer_seen:
    ldr w9, [x20, #E_SHOWN]
    cbnz w9, Llayer
    tbnz w3, #4, Llayer
    ret
; Lbaby -> flags ne for a baby
Lbaby:
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    ret
.section __TEXT,__const
.p2align 2
; DyeColor's texture colours, red first in memory
t_dye:
    .long 0xF9FFFE, 0xF9801D, 0xC74EBD, 0x3AB3DA, 0xFED83D, 0x80C71F, 0xF38BAA, 0x474F52
    .long 0x9D9D97, 0x169C9C, 0x8932B8, 0x3C44AA, 0x835432, 0x5E7C16, 0xB02E26, 0x1D1D21
.text
; Lrgb(w0 0xRRGGBB) -> w0 bytes R G B FF
Lrgb:
    rev w0, w0
    lsr w0, w0, #8
    orr w0, w0, #0xff000000
    ret
; Ldye(w0 dye) -> w0 colour
Ldye:
    and w0, w0, #15
    ADR x9, t_dye
    ldr w0, [x9, w0, uxtw #2]
    b Lrgb
PFN Llayers_spider
    ldr x0, [x20, #E_BODYM]
    CSTR x1, "spider/spider_eyes"
    mov w2, #-1
    mov w3, #LF_BRIGHT|LF_ALWAYS
    bl Llayer_seen
    PRET
; CarriedBlockLayer (D0 = block state), EyesLayer
PFN Llayers_enderman
    ldr w9, [x19, #ED_D0]
    cbz w9, 1f
    MOVE 0, 0.6875, -0.75
    SPIN x, 0.34906584
    SPIN y, 0.7853982
    MOVE 0.25, 0.1875, 0.25
    fmov s0, #-0.5
    fmov s1, #-0.5
    fmov s2, #0.5
    bl Lmx_scale3
    SPIN y, 1.5707964
    ldr w0, [x19, #ED_D0]
    ldr w1, [x20, #E_PLAIN]         ; NO_OVERLAY: never red
    bl Lblock_front
    bl Lat_base
1:
    EYES "enderman#main", "enderman/enderman_eyes"
    PRET
PFN Llayers_slime
    LAYER "slime#outer", "slime/slime", 0xFFFFFFFF, 0
    PRET
; CreeperPowerLayer
PFN Llayers_creeper
    NOFLAG CHARGED, 1f
    ldr s0, [x20, #V_AGE*4]
    FK s1, 0.01
    fmul s0, s0, s1
    CSTR x0, "creeper#armor"
    CSTR x1, "creeper/creeper_armor"
    bl Lswirl
1:  PRET
; SheepWoolUndercoatLayer and SheepWoolLayer: D0 wool colour
PFN Llayers_sheep
    ldr w9, [x19, #ED_D0]
    and w9, w9, #15
    mov w23, w9
    ADR x10, em_jeb
    ldr w10, [x10]
    cbz w10, 1f
    mov w23, #1                     ; the wool below shows with every colour
    bl Ljeb
    b 2f
1:  bl Lwool
2:  bl Lrgb
    mov w24, w0
    bl Lbaby
    b.ne 3f
    cbz w23, 3f
    CSTR x0, "sheep#wool_undercoat"
    CSTR x1, "sheep/sheep_wool_undercoat"
    mov w2, w24
    mov w3, #0
    bl Llayer_seen
3:  DFLAG SHEARED, 9f
    bl Lbaby
    CSTR x0, "sheep#wool"
    CSTR x1, "sheep/sheep_wool"
    CSTR x2, "sheep_baby#wool"
    CSTR x3, "sheep/sheep_wool_baby"
    csel x0, x2, x0, ne
    csel x1, x3, x1, ne
    mov w2, w24
    mov w3, #0
    bl Llayer_seen
9:  PRET
PFN Llayers_stray
    LAYER "stray#outer", "skeleton/stray_overlay", 0xFFFFFFFF, 0
    PRET
PFN Llayers_bogged
    DFLAG SHEARED, 9f
    LAYER "bogged#outer", "skeleton/bogged_overlay", 0xFFFFFFFF, 0
9:  PRET
PFN Llayers_drowned
    bl Lbaby
    b.ne 1f
    LAYER "drowned#outer", "zombie/drowned_outer_layer", 0xFFFFFFFF, 0
    PRET
1:  LAYER "drowned_baby#outer", "zombie/drowned_outer_layer_baby", 0xFFFFFFFF, 0
    PRET
PFN Llayers_pig
    bl Lbaby
    b.ne 9f
    NOFLAG SADDLE, 9f
    LAYER "pig#saddle", "equipment/pig_saddle/saddle", 0xFFFFFFFF, LF_ALWAYS
9:  PRET

; HumanoidArmorLayer: helmet, chestplate, leggings, boots over the body's model name
.section __DATA,__const
.p2align 3
t_mats:                             ; humanoid, leggings, baby texture, item prefix
.macro MAT tex, item
    QS "equipment/humanoid/\tex"
    QS "equipment/humanoid_leggings/\tex"
    QS "equipment/humanoid_baby/\tex"
    QS "\item"
.endm
    MAT leather, leather
    MAT chainmail, chainmail
    MAT iron, iron
    MAT gold, golden
    MAT diamond, diamond
    MAT netherite, netherite
    MAT copper, copper
    MAT turtle_scute, turtle
t_overlay:
    QS "equipment/humanoid/leather_overlay"
    QS "equipment/humanoid_leggings/leather_overlay"
    QS "equipment/humanoid_baby/leather_overlay"
t_slots:                            ; index = equipment slot - 2: item suffix and model part
    QS "boots"
    QS "leggings"
    QS "chestplate"
    QS "helmet"
.text
.set N_MATS, 8
    .p2align 2
Larmor:
    ENTER 96
    ldr x19, [x20, #E_EN]
    mov w23, #3
1:  add x9, x19, #EN_EQUIP+2*SK_SIZE
    add x9, x9, x23, lsl #5
    ldr w10, [x9, #SK_ITEM]
    ldr w11, [x9, #SK_COUNT]
    cbz w10, 8f
    cmp w11, #0
    b.le 8f
    ADR x11, em_armor
    add x11, x11, x23, lsl #2
    mov w24, #0
2:  ldr w12, [x11], #16
    cmp w12, w10
    b.eq 3f
    add w24, w24, #1
    cmp w24, #N_MATS
    b.lo 2b
    b 8f
3:  ldr x21, [x20, #E_BODYM]        ; "zombie#main" -> "zombie#helmet"
    add x9, x21, x23
    add x9, x9, #1                  ; an address inside the literal is the cache key
    bl Lcache
    ldr x25, [x10, #8]
    b.eq 5f
    stp x9, x10, [sp]
    add x9, sp, #16
4:  ldrb w10, [x21], #1
    strb w10, [x9], #1
    cbz w10, 41f
    cmp w10, #'#'
    b.ne 4b
41: ADR x10, t_slots
    ldr x10, [x10, x23, lsl #3]
42: ldrb w11, [x10], #1
    strb w11, [x9], #1
    cbnz w11, 42b
    add x0, sp, #16
    bl Lmodel_str
    mov x25, x0
    ldp x9, x10, [sp]
    stp x9, x25, [x10]
5:  cbz x25, 8f
    cmp w23, #1
    cset w26, eq                    ; leggings texture
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #2
    tst w9, #EF2_BABY
    csel w26, w10, w26, ne
    ADR x9, t_mats
    add x9, x9, x24, lsl #5
    ldr x1, [x9, x26, lsl #3]
    mov w2, #-1
    mov x28, x1
    cbnz w24, 6f
    add x0, x19, #EN_EQUIP+2*SK_SIZE
    add x0, x0, x23, lsl #5
    bl Ldyed
    MOV32 w2, 0xFF4065A0            ; leather nobody dyed: equipment/leather.json color_when_undyed
    cmp w0, #0
    csel w2, w0, w2, ne
6:  mov w27, w2
    mov x0, #0
    cmp w26, #2                     ; the small armour shows no trim
    b.eq 61f
    add x0, x19, #EN_EQUIP+2*SK_SIZE
    add x0, x0, x23, lsl #5
    CSTR x1, "humanoid"
    CSTR x2, "humanoid_leggings"
    cmp w26, #1
    csel x1, x2, x1, eq
    ADR x9, t_mats
    add x9, x9, x24, lsl #5
    ldr x2, [x9]
    add x2, x2, #19                 ; what follows "equipment/humanoid/"
    bl Ltrim
61: str x0, [sp, #80]
    add x0, x19, #EN_EQUIP+2*SK_SIZE
    add x0, x0, x23, lsl #5
    bl Lfoil                        ; render.rs armor_glint_overlays: on the first layer, or on the trim
    cmp w0, #0
    mov w9, #LAY_GLINT_WORN
    csel w9, w9, wzr, ne
    str w9, [sp, #88]
    ldr x10, [sp, #80]
    cmp x10, #0
    csel w9, w9, wzr, eq
    ADR x10, em_glint
    str w9, [x10]
    mov x0, x25
    mov x1, x28
    mov w2, w27
    mov w3, #LF_WORN
    bl Llayer_mr
    ADR x10, em_glint
    str wzr, [x10]
    cbnz w24, 7f
    ADR x9, t_overlay
    ldr x1, [x9, x26, lsl #3]
    mov x0, x25
    mov w2, #-1
    mov w3, #LF_WORN
    bl Llayer_mr
7:  ldr x1, [sp, #80]
    cbz x1, 8f
    ldr w9, [sp, #88]
    ADR x10, em_glint
    str w9, [x10]
    mov x0, x25
    mov w2, #-1
    mov w3, #LF_WORN
    bl Llayer_mr
    ADR x10, em_glint
    str wzr, [x10]
8:  subs w23, w23, #1
    b.ge 1b
    LEAVE

; ---------------------------------------------------------------- items and blocks through model.s
; Lmx_mul(x0 matrix): E_MX = E_MX x matrix (affine)
Lmx_mul:
    add x9, x20, #E_MX
    ldp q16, q17, [x9]
    ldp q18, q19, [x9, #32]
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
.irp i, 0, 1, 2, 3
    fmul v4.4s, v16.4s, v\i\().s[0]
    fmla v4.4s, v17.4s, v\i\().s[1]
    fmla v4.4s, v18.4s, v\i\().s[2]
  .if \i == 3
    fadd v4.4s, v4.4s, v19.4s
  .endif
    str q4, [x9, #\i*16]
.endr
    ret
; Lmx_push(x0 64 bytes), Lmx_pop(x0)
Lmx_push:
    add x9, x20, #E_MX
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x0]
    stp q2, q3, [x0, #32]
    ret
Lmx_pop:
    add x9, x20, #E_MX
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    ret

; Lshade: v3 = normal of the quad v16-v19 (not towards the camera: items cull or have both sides)
; -> s4 = diffuse. Clobbers v0, v1, v5-v7
Lshade:
    fsub v6.4s, v17.4s, v16.4s
    fsub v7.4s, v18.4s, v16.4s
    CROSS v3, v6, v7, v0, v1
    fmul v4.4s, v3.4s, v3.4s
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fmov s5, #1.0
    fcmp s4, #0.0
    b.eq 1f
    fsqrt s4, s4
    fdiv s4, s5, s4
    fmul v3.4s, v3.4s, v4.s[0]
    ADR x9, em_nsign
    ldr s5, [x9]
    fmul v3.4s, v3.4s, v5.s[0]
    fmov s5, #1.0
1:  ldr q6, [x20, #E_L0]
    ldr q7, [x20, #E_L1]
    fmul v6.4s, v6.4s, v3.4s
    faddp v6.4s, v6.4s, v6.4s
    faddp s6, v6.2s
    fmul v7.4s, v7.4s, v3.4s
    faddp v7.4s, v7.4s, v7.4s
    faddp s7, v7.2s
    movi d0, #0
    fmax s6, s6, s0
    fmax s7, s7, s0
    fadd s6, s6, s7
    MOV32 w9, 0x3F19999A
    fmov s7, w9
    fmul s6, s6, s7
    MOV32 w9, 0x3ECCCCCD
    fmov s7, w9
    fadd s6, s6, s7
    fmin s4, s6, s5
    ret

; Lemit: writes the quad v16-v19 with uv v20-v23 (2s), colour bytes w12 scaled by s4, layer w13,
; light w14
Lemit:
    ldr w9, [x20, #E_LEFT]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x20, #E_LEFT]
    ldr w9, [x20, #E_COUNT]
    add w9, w9, #1
    str w9, [x20, #E_COUNT]
    fmov s0, w12
    ushll v0.8h, v0.8b, #0
    ushll v0.4s, v0.4h, #0
    ucvtf v0.4s, v0.4s
    dup v4.4s, v4.s[0]
    fmov s1, #1.0
    mov v4.s[3], v1.s[0]
    fmul v0.4s, v0.4s, v4.4s
    fcvtnu v0.4s, v0.4s
    xtn v0.4h, v0.4s
    xtn v0.8b, v0.8h
    fmov w10, s0
    ldr x11, [x20, #E_OUT]
.macro EMITV i, p, t
    str d\p, [x11, #EV_X]
    mov w9, v\p\().s[2]
    str w9, [x11, #EV_Z]
    stur d\t, [x11, #EV_U]
    stp w13, w10, [x11, #EV_LAYER]
    str w14, [x11, #EV_LIGHT]
    add x11, x11, #EV_SIZE
.endm
    EMITV 0, 16, 20
    EMITV 1, 17, 21
    EMITV 2, 18, 22
    EMITV 3, 19, 23
    str x11, [x20, #E_OUT]
1:  ret

.zerofill __DATA,__bss,em_ow,OW_SIZE,3
; Lowner(x19 EN*, s0 yaw): the needles of the item Litem_layers takes next are those of the entity, not the player's
; (item_draw.rs owner_at). Leaf, x9, x10, d1-d3
Lowner:
    ADR x9, em_ow
    ldp d1, d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    stp d1, d2, [x9, #OW_POS]
    str d3, [x9, #OW_POS+16]
    str s0, [x9, #OW_YAW]
    ADR x10, _gui_world
    str x9, [x10, #NE_OWNER]
    ret
; Litem_layers(x0 SK*, w1 display) -> w0 layers in em_il
Litem_layers:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, em_ilsk
    str x0, [x9]
    ldr w9, [x0, #SK_ITEM]
    stp w9, w1, [sp, #16]
    bl Lquery
    ADR x9, _gui_world
    str xzr, [x9, #NE_OWNER]
    ldp w9, w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x10, [x20, #E_ITEMFN]
    cbz x10, 1f
    mov w0, w9
    ADR x2, em_iq
    ADR x3, em_il
    mov w4, #8
    br x10
1:  mov w0, #0
    ret

; Lil_draw(w0 layers, w1 light): the layers of em_il at E_MX
Lil_draw:
    ENTER 80
    mov w23, w0
    mov w24, w1
    ADR x25, em_il
    mov x0, sp
    bl Lmx_push
1:  subs w23, w23, #1
    b.lt 9f
    mov x0, sp
    bl Lmx_pop
    add x0, x25, #IL_MAT
    bl Lmx_mul
    ADR x9, em_foil
    ldr w10, [x9]
    str w10, [x9, #4]                   ; em_glint
    ldr w9, [x25, #IL_KIND]
    cmp w9, #2
    b.ne 11f
    mov x0, x25
    mov w1, w24
    bl Lspecial
    b 8f
11:
    ldr x26, [x25, #IL_QUADS]
    ldr w27, [x25, #IL_COUNT]
    add x9, x20, #E_MX
    ldp q28, q29, [x9]
    ldp q30, q31, [x9, #32]
2:  cbz w27, 8f
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x26, #IQD_POS+\i*12]
    ldr s2, [x26, #IQD_POS+\i*12+8]
    fmul v4.4s, v28.4s, v0.s[0]
    fmla v4.4s, v29.4s, v1.s[0]
    fmla v4.4s, v30.4s, v2.s[0]
  .if \i == 0
    fadd v16.4s, v4.4s, v31.4s
  .elseif \i == 1
    fadd v17.4s, v4.4s, v31.4s
  .elseif \i == 2
    fadd v18.4s, v4.4s, v31.4s
  .else
    fadd v19.4s, v4.4s, v31.4s
  .endif
.endr
    ldp d20, d21, [x26, #IQD_UV]
    ldp d22, d23, [x26, #IQD_UV+16]
    bl Lshade
    mov w12, #-1
    ldrsb w9, [x26, #IQD_TINT]
    tbnz w9, #31, 3f
    and w9, w9, #7
    add x10, x25, #IL_TINTS
    ldr w12, [x10, w9, uxtw #2]     ; ARGB -> R first
    rev w12, w12
    ror w12, w12, #8
3:  ldrh w13, [x26, #IQD_TILE]
    orr w13, w13, #LAY_TILE
    ADR x9, em_glint
    ldr w9, [x9]
    orr w13, w13, w9
    mov w14, w24
    bl Lemit
    add x26, x26, #IQD_SIZE
    sub w27, w27, #1
    b 2b
8:  add x25, x25, #IL_SIZE
    b 1b
9:  ADR x9, em_glint
    str wzr, [x9]
    mov x0, sp
    bl Lmx_pop
    LEAVE

; Lblock(w0 state, w1 light): a block's quads at E_MX, its corner at the origin. With em_bcull as block_model_vertices
; does it for a mob or a display: model seed 42, no sides seen from behind, a quad's own light
Lblock:
    ENTER 16
    mov w24, w1
    ldr x10, [x20, #E_BLOCKFN]
    cbz x10, 9f
    mov w1, #0
    mov w2, #0
    mov w3, #0
    ADR x9, em_bcull
    ldr w9, [x9]
    cbz w9, 11f
    MOV32 w2, 1568412               ; the block position with Mth.getSeed 42
    MOV32 w3, 4649406
11: ADR x4, em_mq
    blr x10
    mov w23, w0
    ADR x25, em_mq
    add x25, x25, #16
1:  subs w23, w23, #1
    b.lt 9f
    ldp x26, x27, [x25], #16
2:  cbz w27, 1b
    mov w12, #-1
    ldrb w0, [x26, #BQ_TINT]
    cbz w0, 3f
    ldr x9, [x20, #E_INFOFN]
    cbz x9, 3f
    blr x9
    cmn w0, #1                      ; a biome's colour: that without a level
    b.eq 21f
    ldrb w9, [x26, #BQ_TINT]
    cmp w9, #TINT_LILYPAD
    b.ne 22f
21: ldrb w0, [x26, #BQ_TINT]
    bl Ltint_default
    mov w12, #-1
    cmn w0, #1
    b.eq 3f
22: bl Lrgb
    mov w12, w0
3:  bl Lbqcorners
    ADR x9, em_bcull
    ldr w9, [x9]
    cbz w9, 31f
    fsub v0.4s, v17.4s, v16.4s
    fsub v1.4s, v18.4s, v16.4s
    CROSS v2, v0, v1, v3, v4
    fmul v2.4s, v2.4s, v16.4s
    faddp v2.4s, v2.4s, v2.4s
    faddp s2, v2.2s
    fcmp s2, #0.0
    b.pl 4f                         ; seen from behind
31: bl Lshade
    ldrh w13, [x26, #BQ_TILE]
    orr w13, w13, #LAY_TILE
    mov w14, w24
    ADR x9, em_bcull
    ldr w9, [x9]
    cbz w9, 32f
    ldrb w9, [x26, #BQ_EMIT]        ; the brighter of its own light and the block light
    and w10, w14, #15
    cmp w9, w10
    csel w10, w9, w10, hi
    bfi w14, w10, #0, #4
32: bl Lemit
4:  add x26, x26, #BQ_SIZE
    sub w27, w27, #1
    b 2b
9:  LEAVE

; Lbqcorners(x26 BQ*): its corners at E_MX -> v16-v19, uv v20-v23. Leaf, keeps w12
Lbqcorners:
    add x9, x20, #E_MX
    ldp q28, q29, [x9]
    ldp q30, q31, [x9, #32]
    mov w9, #0x3B800000             ; 1/256
    fmov s3, w9
.irp i, 0, 1, 2, 3
    ldrsh w9, [x26, #BQ_POS+\i*6]
    ldrsh w10, [x26, #BQ_POS+\i*6+2]
    ldrsh w11, [x26, #BQ_POS+\i*6+4]
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    fmul v4.4s, v28.4s, v0.s[0]
    fmla v4.4s, v29.4s, v1.s[0]
    fmla v4.4s, v30.4s, v2.s[0]
    ldrb w9, [x26, #BQ_UV+\i*2]
    ldrb w10, [x26, #BQ_UV+\i*2+1]
    ucvtf s0, w9
    ucvtf s1, w10
    mov w9, #0x3C000000             ; 1/128
    fmov s2, w9
    fmul s0, s0, s2
    fmul s1, s1, s2
    mov v0.s[1], v1.s[0]
  .if \i == 0
    fadd v16.4s, v4.4s, v31.4s
    mov v20.8b, v0.8b
  .elseif \i == 1
    fadd v17.4s, v4.4s, v31.4s
    mov v21.8b, v0.8b
  .elseif \i == 2
    fadd v18.4s, v4.4s, v31.4s
    mov v22.8b, v0.8b
  .else
    fadd v19.4s, v4.4s, v31.4s
    mov v23.8b, v0.8b
  .endif
.endr
    ret

; Lhand_mtx(w0 1 = left): ArmedModel.translateToHand and ItemInHandLayer over the body just drawn
; (render.rs hand_base). Leaves it in E_MX. -> w0 0 when the model has no such arm
Lhand_mtx:
    ENTER
    mov w23, w0
    ldr x21, [x20, #E_MAP]
    ldrb w9, [x21, #PN_right_arm]
    ldrb w10, [x21, #PN_left_arm]
    cmp w23, #0
    csel w26, w9, w10, eq
    cmp w26, #MAX_PARTS
    b.eq 8f
    ADR x9, em_pose
    mov w10, #PO_SIZE
    umaddl x9, w26, w10, x9
    add x24, x20, #E_ARMPOSE
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x24]
    str q2, [x24, #32]
    ldr x9, [x20, #E_SP]
    ldr w9, [x9, #SP_FLAGS]
    movi d0, #0
    fmov s1, #1.0
    tst w9, #SF1_SKELETON
    fcsel s0, s1, s0, ne
    tbz w9, #5, 1f                  ; a slim player's arm: half a pixel
    ldr w9, [x20, #E_VAR]
    fmov s1, #0.5
    cmp w9, #9
    fcsel s0, s1, s0, lo
1:  fneg s1, s0
    cmp w23, #0
    fcsel s0, s0, s1, eq
    ldr s1, [x24]
    fadd s0, s0, s1
    str s0, [x24]
    ldr x9, [x20, #E_MODEL]
    ldr x9, [x9, #MR_PARTS]
    mov w10, #PT_SIZE
    umaddl x9, w26, w10, x9
    ldrsh w9, [x9, #PT_PARENT]
    add x21, x20, #E_BASE
    tbnz w9, #31, 2f
    ADR x21, em_pm
    add x21, x21, x9, lsl #6
2:  add x25, x20, #E_MX
    bl Lpart_mtx
    ldr x9, [x20, #E_SP]            ; what the species does to its hand
    ldr x9, [x9, #SP_HAND]
    cbz x9, 3f
    mov w0, w23
    blr x9
3:  FK s0, -1.5707964
    bl Lmx_rx
    FK s0, 3.1415927
    bl Lmx_ry
    ldr x19, [x20, #E_EN]
    bl Lbaby
    mov w9, #0x3D800000
    fmov s3, w9                     ; 1/16
    fmov s0, s3
    fmov s1, #0.125
    FK s2, -0.625
    FK s4, -0.28125
    movi d5, #0
    fcsel s0, s5, s0, ne
    fcsel s1, s3, s1, ne
    fcsel s2, s4, s2, ne
    fneg s3, s0
    cmp w23, #0
    fcsel s0, s0, s3, eq
    bl Lmx_move
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lhands: ItemInHandLayer
Lhands:
    ENTER
    ldr x19, [x20, #E_EN]
    mov w23, #0
1:  add x24, x19, #EN_EQUIP
    add x24, x24, x23, lsl #5
    ldr w9, [x24, #SK_ITEM]
    ldr w10, [x24, #SK_COUNT]
    cbz w9, 8f
    cmp w10, #0
    b.le 8f
    ldr w9, [x20, #E_FLAGS]
    ubfx w9, w9, #DF_LEFTY, #1
    eor w25, w9, w23                ; 1 = in the left hand
    mov w0, w25
    bl Lhand_mtx
    cbz w0, 8f
    bl Lspear_item
    ADR x0, em_hmx                  ; for _entm_hand_at
    add x0, x0, x23, lsl #6
    bl Lmx_push
    mov w0, w23
    bl Lthird_use
    mov w0, w23
    bl Lthird_cast
    ldr s0, [x19, #EN_BODYYAW]
    bl Lowner
    mov x0, x24
    mov w1, #CTX_RIGHT
    sub w1, w1, w25
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
8:  add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    add x0, x20, #E_BASE
    bl Lmx_pop
    LEAVE

; ---------------------------------------------------------------- the owner modules' words -> ED
; SP_IN functions: x0 the caller's EN, x19 the copy to fill in
; passive.s: P_VAR.. at EN_DATA0, P_U at EN_EXTRA+40
.set PSV_U, EN_EXTRA+40
Lin_passive:
    ldr w9, [x0, #EN_DATA0+8]       ; PB_*
    ubfx w10, w9, #12, #1           ; PB_SADDLE, remote.s: a pig's. A horse asks mount.s
    lsl w10, w10, #DF_SADDLE
    tst w9, #1
    cset w11, ne
    orr w10, w10, w11, lsl #DF_SHEARED
    ubfx w11, w9, #1, #1
    orr w10, w10, w11, lsl #DF_TAME
    ubfx w11, w9, #3, #1
    orr w10, w10, w11, lsl #DF_SITTING
    ubfx w11, w9, #5, #1
    orr w10, w10, w11, lsl #DF_LEFTY
    ldr w11, [x0, #EN_DATA0+36]     ; anger
    cmp w11, #0
    cset w11, gt
    orr w10, w10, w11, lsl #DF_ANGRY
    ldrb w12, [x0, #EN_DATA0+1]
    ldrb w13, [x0, #EN_DATA0+4]
    ldrb w14, [x0, #EN_DATA0+2]
    stp xzr, xzr, [x19, #EN_DATA0]
    stp xzr, xzr, [x19, #EN_DATA0+16]
    str xzr, [x19, #EN_DATA0+32]
    str w12, [x19, #ED_D0]
    str w13, [x19, #ED_D1]
    str w14, [x19, #ED_D3]
    str w10, [x19, #ED_FLAGS]
    ret
Lin_sheep:
    mov x15, x30
    bl Lin_passive
    str w13, [x19, #ED_D0]
    ldr w9, [x0, #PSV_U+4]
    str w9, [x19, #ED_D2]
    ret x15
Lin_chicken:
    mov x15, x30
    bl Lin_passive
    add x9, x0, #PSV_U+4
    ldr x9, [x9]          ; flap now and before, spread now and before
    ldr w10, [x0, #PSV_U+12]
    ldr w11, [x0, #PSV_U+16]
    str x9, [x19, #ED_D4]
    str w10, [x19, #ED_D6]
    str w11, [x19, #ED_D7]
    ret x15
; hostile.s: docs/PARITY-hostile.md
Lin_hostile:
    ldr w9, [x0, #EN_DATA0+8]       ; HDF_*
    ubfx w10, w9, #2, #1
    lsl w10, w10, #DF_LEFTY
    ubfx w11, w9, #0, #1
    orr w10, w10, w11, lsl #DF_CHARGED
    ubfx w11, w9, #5, #1
    orr w10, w10, w11, lsl #DF_ANGRY
    ubfx w11, w9, #7, #1
    orr w10, w10, w11, lsl #DF_SHEARED
    ldr w12, [x0, #EN_DATA0]
    ldr w13, [x0, #EN_DATA0+4]
    ldr w14, [x0, #EN_DATA0+12]
    ldr w16, [x0, #EN_DATA0+16]
    ldr w17, [x0, #EN_DATA0+24]
    stp xzr, xzr, [x19, #EN_DATA0]
    stp xzr, xzr, [x19, #EN_DATA0+16]
    str xzr, [x19, #EN_DATA0+32]
    str w12, [x19, #ED_D0]
    str w13, [x19, #ED_D1]
    str w17, [x19, #ED_D2]
    str w14, [x19, #ED_D4]
    str w16, [x19, #ED_D5]
    str w10, [x19, #ED_FLAGS]
    ldr x9, [x0, #EN_AI]            ; the spear it charges with
    ldr w11, [x0, #EN_DATA0+8]
    tbnz w11, #9, Lcb_ticks         ; HDF_CHARGING
    cbz x9, 1f
    ldr w9, [x9, #AI_USING]
    cmp w9, #0
    b.le 1f
    stp x0, x30, [sp, #-32]!
    stp w9, w12, [sp, #16]
    str w10, [sp, #24]
    ldr w0, [x0, #EN_EQUIP + SK_ITEM]
    bl Lspear_row
    mov x11, x0
    ldp w9, w12, [sp, #16]
    ldr w10, [sp, #24]
    ldp x0, x30, [sp], #32
    cbz x11, 1f
    str w9, [x19, #ED_USE]
    orr w10, w10, #1<<DF_USING
    str w10, [x19, #ED_FLAGS]
1:  ret
; how long a piglin or pillager has been loading its crossbow: aicore.s counts it, for a server's the ticks here.
; x0 stays, as do w12, w13, w14, w16, w17 for Lin_hostile's callers
Lcb_ticks:
    cbz x9, 1f
    ldr w9, [x9, #AI_USING]
    b 3f
1:  stp x30, x12, [sp, #-48]!
    stp x13, x14, [sp, #16]
    str x10, [sp, #32]
    bl Lease
    ldr w11, [x9, #EA_V]
    add w11, w11, w10
    cmp w10, #5                     ; not drawn for so long: another crossbow. Below 0: new here
    csel w11, w11, wzr, ls
    str w11, [x9, #EA_V]
    mov w9, w11
    ldr x10, [sp, #32]
    ldp x13, x14, [sp, #16]
    ldp x30, x12, [sp], #48
3:  str w9, [x19, #ED_USE]
    ret
; zombies and skeletons: the first word is a conversion running, HD_E another
Lin_undead:
    mov x15, x30
    bl Lin_hostile
    ldr w9, [x0, #EN_DATA0+20]      ; the one in powder snow
    cmp w12, #0
    ccmp w9, #0, #0, le
    cset w9, gt
    orr w10, w10, w9, lsl #DF_SHAKING
    and w10, w10, #~(1<<DF_ANGRY)
    str w10, [x19, #ED_FLAGS]
    str xzr, [x19, #ED_D0]
    ret x15
Lin_plain:                          ; one model, nothing in the words matters for the variant
    ret
; players
Lin_player:
    stp x29, x30, [sp, #-16]!
    add x0, x0, #EN_UUID
    mov w1, #0
    bl Lwear
    ldr w9, [x19, #ED_FLAGS]
    tbz w9, #DF_USING, 1f
    tst w9, #0xF<<24                ; how it uses it: by the item (item_use.rs item_use_state), unless somebody said so
    b.ne 1f
    add x0, x19, #EN_EQUIP
    tst w9, #1<<DF_USEOFF
    add x10, x0, #SK_SIZE
    csel x0, x10, x0, ne
    ldr w0, [x0, #SK_ITEM]
    bl Luse_pose
    ldr w9, [x19, #ED_FLAGS]
    orr w9, w9, w0, lsl #24
    str w9, [x19, #ED_FLAGS]
1:  ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    ldr w10, [x20, #E_CROSSBOW]
    cmp w9, w10
    b.ne 2f
    add x0, x19, #EN_EQUIP          ; perspective.rs charged: the one in the main hand
    bl Lcharged
    cbz w0, 2f
    ldr w9, [x19, #ED_FLAGS]
    orr w9, w9, #1<<DF_CHARGED
    str w9, [x19, #ED_FLAGS]
2:  ldp x29, x30, [sp], #16
    ret

; Luse_pose(w0 item) -> w0 AP_* of an arm that uses it, 0 = just holds it (food, drinks). anim.rs humanoid_arm_poses
Luse_pose:
    ADR x10, em_hitem
    mov w11, w0
    mov w0, #AP_BLOCK
    ldr w12, [x10, #HI_SHIELD*4]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_HORN
    ldr w12, [x10, #HI_HORN*4]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_SPYGLASS
    ldr w12, [x10, #HI_SPYGLASS*4]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_BRUSH
    ldr w12, [x10, #HI_BRUSH*4]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_TRIDENT
    ldr w12, [x20, #E_TRIDENT]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_BOW
    ldr w12, [x20, #E_BOW]
    cmp w11, w12
    b.eq 1f
    mov w0, #AP_XCHARGE
    ldr w12, [x20, #E_CROSSBOW]
    cmp w11, w12
    b.eq 1f
    mov w0, #0
1:  ret                             ; a spear is held out anyway (Larm_poses)

; ---------------------------------------------------------------- building an entity
; Lwrap(s0 degrees) -> s0 in -180..180. Clobbers s1-s3
Lwrap:
    MOV32 w9, 0x43B40000            ; 360
    fmov s1, w9
    fdiv s2, s0, s1
    frintz s2, s2
    fmsub s0, s2, s1, s0
    MOV32 w9, 0x43340000            ; 180
    fmov s2, w9
    fneg s3, s2
    fcmp s0, s2
    b.lt 1f
    fsub s0, s0, s1
1:  fcmp s0, s3
    b.ge 2f
    fadd s0, s0, s1
2:  ret
; Lrot_lerp(s0 before, s1 now) -> s0 = before + wrap(now - before) * partial
Lrot_lerp:
    mov x15, x30
    fmov s4, s0
    fsub s0, s1, s0
    bl Lwrap
    VLD s1, PART
    fmadd s0, s0, s1, s4
    ret x15

; Lbegin(x0 FP*, x1 out, w2 cap, s0 partial, x4 EMC*, d16-d18 position): the state every build shares,
; E_MX at the position relative to the camera
Lbegin:
    str x0, [x20, #E_FP]
    str x1, [x20, #E_OUT]
    str w2, [x20, #E_LEFT]
    str wzr, [x20, #E_COUNT]
    str x4, [x20, #E_EMC]
    VST s0, PART
    ADR x9, em_fr
    str x3, [x9, #FR_ORIG]
    ADR x10, em_ckp
    str xzr, [x10]
    stp d16, d17, [x9, #FR_POS]
    str d18, [x9, #FR_POS+16]
    ldp d1, d2, [x0, #FP_CAMX]
    ldr d3, [x0, #FP_CAMZ]
    fsub d16, d16, d1
    fsub d17, d17, d2
    fsub d18, d18, d3
    fcvt s16, d16
    fcvt s17, d17
    fcvt s18, d18
    fmov s0, #1.0
    VST s0, ONE
    add x9, x20, #E_MX
    movi v1.4s, #0
    mov v2.16b, v1.16b
    mov v3.16b, v1.16b
    mov v4.16b, v1.16b
    mov v1.s[0], v0.s[0]
    mov v2.s[1], v0.s[0]
    mov v3.s[2], v0.s[0]
    mov v4.s[3], v0.s[0]
    mov v4.s[0], v16.s[0]
    mov v4.s[1], v17.s[0]
    mov v4.s[2], v18.s[0]
    stp q1, q2, [x9]
    stp q3, q4, [x9, #32]
    ADR x10, em_at
    str q4, [x10]
    mov w10, #0xff
    ADR x11, light0
    ldp q0, q1, [x11]
    cbz x4, 1f
    ldp s2, s3, [x4, #MC_SKY]
    fcvtns w9, s2
    fcvtns w10, s3
    and w9, w9, #15
    and w10, w10, #15
    orr w10, w10, w9, lsl #4
    ldr w9, [x4, #MC_NETHER]
    cbz w9, 1f
    ADR x11, light0n
    ldp q0, q1, [x11]
1:  stp q0, q1, [x20, #E_L0]
    str w10, [x20, #E_LIGHT]
    str w10, [x20, #E_PLAIN]
    str xzr, [x20, #E_POSEFN]
    mov w9, #-1
    str w9, [x20, #E_COLOR]
    mov w9, #1
    str w9, [x20, #E_SHOWN]
    ret
.section __TEXT,__const
.p2align 4
light0n: .float 0.16169041, 0.8084521, -0.5659165, 0    ; Lighting's Nether pair
    .float -0.16169041, -0.8084521, 0.5659165, 0
.text

; _entm_build(x0 FP*, x1 EV *buf, w2 quads that fit, x3 const EN*, s0 partial tick, x4 const EMC* or 0)
; -> w0 quads. mobs/render.rs render, base_transform_at
FN _entm_build
    ENTER 80
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 8f
    ldr w9, [x3, #EN_TYPE]
    cmp w9, #1024
    b.hs 8f
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 8f
    sub w9, w9, #1
    ADR x10, t_species
    mov w11, #SP_SIZE
    umaddl x23, w9, w11, x10
    str x23, [x20, #E_SP]
    mov x24, x3
    ADR x9, em_src
    str x3, [x9]
    fcvt d4, s0
    ldp d16, d17, [x3, #EN_PREV]    ; prev + (pos - prev) * partial
    ldr d18, [x3, #EN_PREV+16]
    ldp d1, d2, [x3, #EN_POS]
    ldr d3, [x3, #EN_POS+16]
    fsub d1, d1, d16
    fsub d2, d2, d17
    fsub d3, d3, d18
    fmadd d16, d1, d4, d16
    fmadd d17, d2, d4, d17
    fmadd d18, d3, d4, d18
    bl Lbegin
    bl Lshine
    bl Lsetup
    bl Lglow_ask
    ldr w9, [x23, #SP_FLAGS]
    tbz w9, #6, 2f
    ldr x9, [x23, #SP_POSE]
    blr x9
    b 9f
2:  bl Lmirrors                     ; an invisible illusioner is its four images
    cbnz w0, 9f
    bl Lliving
    b 9f
8:  mov w0, #0
    LEAVE
9:  bl Lglow_mark
    bl Lbeam
    bl Lflames
    bl Lrope
    bl Lextra
    ldr w0, [x20, #E_COUNT]
    LEAVE

; Lsetup(x24 EN*, x23 its SP*, x20 em) -> x19 its copy: what the poses and layers read
Lsetup:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x19, em_en
    str x19, [x20, #E_EN]
    mov x0, x19
    mov x1, x24
    mov x2, #EN_SIZE
    bl _memcpy
    mov w9, #-1
    str w9, [x20, #E_VAR]
    ldr x9, [x23, #SP_IN]
    cbz x9, 1f
    mov x0, x24
    blr x9
1:  bl Lrides
    ldr w9, [x20, #E_VAR]
    ldr w10, [x19, #ED_D0]
    cmn w9, #1
    csel w9, w10, w9, eq
    ldr w10, [x23, #SP_NVARS]
    sub w10, w10, #1
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [x20, #E_VAR]
    ldr w9, [x19, #ED_FLAGS]
    str w9, [x20, #E_FLAGS]
    bl Lmagic
    bl Lstate
    ldp x29, x30, [sp], #16
    ret

; Lrides(x24 EN*, x19 its copy, x23 SP*, x20 em): a mob that rides says so in its copy, which is all the poses need.
; Players' owners do it for them. On something living its body stands as anim.rs body_rot and riders.rs
; solve_body_rot have it: as the vehicle's, 85 degrees off the head at most, and past 50 a fifth of the way back
Lrides:
    ldr w9, [x23, #SP_FLAGS]
    tst w9, #SF1_OBJECT|SF1_PLAYER
    b.ne 9f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    ldr w0, [x24, #EN_ID]
    bl _veh_of
    cbz w0, 1f
    bl _ent_by_id
    b 3f
1:  ldr w10, [x24, #EN_ID]
    GOT x9, _ride_list
2:  ldr x9, [x9]
    cbz x9, 8f
    ldp w11, w0, [x9, #RD_WHO]
    cmp w11, w10
    b.ne 2b
    bl _play_ent
3:  ldr w9, [x19, #ED_FLAGS]
    orr w9, w9, #1<<DF_RIDING
    str w9, [x19, #ED_FLAGS]
    cbz x0, 8f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    VLD s8, PART
    ldr s0, [x0, #EN_PBODYYAW]
    ldr s1, [x0, #EN_BODYYAW]
    bl Lrot_lerp
    fmov s9, s0
    ldr s0, [x24, #EN_PHEADYAW]
    ldr s1, [x24, #EN_HEADYAW]
    bl Lrot_lerp
    fmov s10, s0                    ; head
    fsub s0, s0, s9
    bl Lwrap
    MOV32 w9, 0x42AA0000            ; 85
    fmov s1, w9
    fneg s2, s1
    fmin s0, s0, s1
    fmax s0, s0, s2                 ; diff
    fsub s1, s10, s0
    MOV32 w9, 0x42480000            ; 50
    fmov s2, w9
    fabs s3, s0
    fcmp s3, s2
    b.le 4f
    FK s2, 0.2
    fmadd s1, s0, s2, s1
4:  str s1, [x19, #EN_BODYYAW]
    str s1, [x19, #EN_PBODYYAW]
8:  ldr d10, [sp, #32]
    ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #48
9:  ret

; Lliving: body and layers at E_MX. x19 = EN copy, x20 = em, x23 = SP*
Lliving:
    ENTER
    ldr x9, [x23, #SP_POSE]
    str x9, [x20, #E_POSEFN]
    ldr w9, [x23, #SP_FLAGS]
    tbz w9, #5, 1f                  ; SF1_PLAYER
    bl Lcloak
    ADR x9, em_ckp
    str x0, [x9]
1:  bl Lbase
    add x0, x20, #E_BASE
    bl Lmx_push
    ; the body
    ldr w9, [x20, #E_VAR]
    ldr x10, [x23, #SP_VARS]
    add x10, x10, x9, lsl #5
    ldp x11, x12, [x10]
    ldp x13, x14, [x10, #16]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 3f                  ; EF2_BABY
    cmp x12, #0
    csel x11, x12, x11, ne
    cmp x14, #0
    csel x13, x14, x13, ne
3:  ldr w9, [x23, #SP_FLAGS]
    tbz w9, #5, 31f
    ADR x9, em_wear
    ldr x9, [x9]
    cmp x9, #0
    csel x13, x9, x13, ne
31: ldr w9, [x19, #EN_FLAGS]
    stp x11, x13, [x20, #E_BODYM]
    tst w9, #EF2_INVISIBLE
    cset w9, eq
    ADR x10, em_mirror
    ldr w10, [x10]
    orr w9, w9, w10
    str w9, [x20, #E_SHOWN]
    ldr w10, [x20, #E_FLAGS]
    tbz w10, #DF_SPECTATOR, 4f
    MOV32 w9, 0x26FFFFFF            ; 654311423
    str w9, [x20, #E_COLOR]
    ; mobs/invisible_body.rs: its colour at alpha 38 for who sees it all the same, the layers as on any invisible
    ; body. Not armor stands (game/entities/armor_stands.rs)
4:  ADR x25, em_ghost
    str wzr, [x25]
    ldr w9, [x20, #E_SHOWN]
    cbnz w9, 41f
    bl Lseen
    cbz w0, 41f
    ldr x9, [x20, #E_SP]
    ldr x0, [x9, #SP_NAME]
    CSTR x1, "minecraft:armor_stand"
    bl _strcmp
    cbz w0, 41f
    ldr w9, [x20, #E_COLOR]
    mov w10, #1
    stp w10, w9, [x25]
    and w9, w9, #0xffffff
    MOV32 w10, 0x26000000
    orr w9, w9, w10
    str w9, [x20, #E_COLOR]
41: ldr x0, [x20, #E_BODYM]
    bl Lmodel
    cbz x0, 9f
    ldr w25, [x20, #E_LEFT]
    ldr w9, [x20, #E_SHOWN]
    ADR x10, em_ghost
    ldr w10, [x10]
    orr w9, w9, w10
    cbnz w9, 5f
    bl Lglow_body                   ; only the matrices, and the outline of one that glows
5:  ldr x1, [x20, #E_BODYT]
    ldr w2, [x20, #E_COLOR]
    mov w3, #0
    bl Llayer_mr
    ldr w9, [x20, #E_SHOWN]
    cbnz w9, 6f
    ADR x10, em_ghost
    ldp w10, w11, [x10]
    cbz w10, 51f
    str w11, [x20, #E_COLOR]
    b 6f
51: mov w0, w25
    bl Lglow_body_end
6:  ldr w9, [x20, #E_LIGHT]
    and w9, w9, #~(15<<OV_WHITE)
    str w9, [x20, #E_LIGHT]
    DFLAG SPECTATOR, 9f
    ldr w9, [x23, #SP_FLAGS]
    tbz w9, #1, 7f
    bl Lhands
7:  ldr x9, [x20, #E_SP]
    ldr w9, [x9, #SP_FLAGS]
    tbz w9, #7, 72f
    ubfx w23, w9, #8, #1
    bl Lhead_item
    ldr x23, [x20, #E_SP]
72: ldr x9, [x23, #SP_LAYERS]
    cbz x9, 71f
    ldr x21, [x20, #E_MAP]
    ADR x22, em_pose
    blr x9
71: ldr x23, [x20, #E_SP]           ; layer functions use x23-x28
    ldr w9, [x23, #SP_FLAGS]
    tbz w9, #5, 73f
    bl Lstuck                       ; first: the others pose their own models
    bl Lcape
    bl Lspin_boxes
    bl Lshoulders
73: ldr w9, [x23, #SP_FLAGS]
    mov w10, #SF1_HUMANOID|SF1_HEAD|SF1_NOWINGS
    and w9, w9, w10
    cmp w9, #SF1_HUMANOID|SF1_HEAD
    b.ne 74f
    bl Lwings
74: ldr w9, [x23, #SP_FLAGS]
    tbz w9, #0, 9f
    bl Larmor
9:  LEAVE

; Lstate: the inputs of the poses (anim.rs state) and the overlay
Lstate:
    ENTER
    VLD s8, PART
    ldr s0, [x19, #EN_PBODYYAW]
    ldr s1, [x19, #EN_BODYYAW]
    bl Lrot_lerp
    VST s0, BODY
    fmov s9, s0
    ldr s0, [x19, #EN_PHEADYAW]
    ldr s1, [x19, #EN_HEADYAW]
    bl Lrot_lerp
    fsub s0, s0, s9
    bl Lwrap
    VST s0, YD
    FK s10, 0.017453292
    fmul s0, s0, s10
    VST s0, YR
    ldr s0, [x19, #EN_PPITCH]
    ldr s1, [x19, #EN_PITCH]
    fsub s1, s1, s0
    fmadd s0, s1, s8, s0
    VST s0, XD
    fmul s0, s0, s10
    VST s0, XR
    ldr w9, [x19, #EN_AGE]
    scvtf s0, w9
    fadd s0, s0, s8
    VST s0, AGE
    movi d0, #0
    movi d1, #0
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.gt 1f
    DFLAG RIDING, 1f
    ldr s2, [x19, #EN_LIMB]
    ldr s3, [x19, #EN_LIMBSPD]
    ldr s4, [x19, #EN_LIMBPSPD]
    fmov s5, #1.0
    fsub s6, s5, s8
    fmsub s0, s3, s6, s2
    fsub s1, s3, s4
    fmadd s1, s1, s8, s4
    fmin s1, s1, s5
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 1f
    fmov s2, #3.0
    fmul s0, s0, s2
1:  VST s0, POS
    VST s1, SPD
    ldr w9, [x19, #EN_FLAGS]
    fmov s0, #1.0
    fmov s1, #0.5
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    VST s0, AS
    ldr w9, [x20, #E_FLAGS]
    tbz w9, #DF_OWNSWING, 11f
    ldr s0, [x19, #ED_D6]
    ldr s1, [x19, #ED_D7]       ; anim.rs state: a swing that began anew goes on over 1
    fsub s1, s1, s0
    fmov s2, #1.0
    fadd s2, s1, s2
    fcmp s1, #0.0
    fcsel s1, s2, s1, mi
    fmadd s0, s1, s8, s0
    b 2f
11: bic w9, w9, #1<<DF_STAB
    str w9, [x20, #E_FLAGS]
    movi d0, #0
    ldr w13, [x19, #EN_SWING]
    cmp w13, #0
    b.le 2f
    mov x0, x19
    bl _em_swing_ticks
    cmp w0, #6
    cset w14, ne                    ; a spear in the main hand jabs
    ubfx w15, w13, #8, #8           ; a server said how long, how and with which hand (play.s h_swing)
    cbz w15, 12f
    mov w0, w15
    ubfx w14, w13, #16, #2
    cmp w14, #2
    cset w14, eq
    ubfx w15, w13, #18, #1
    ldr w9, [x20, #E_FLAGS]
    bfi w9, w15, #DF_SWOTHER, #1
    str w9, [x20, #E_FLAGS]
12: ldr w9, [x20, #E_FLAGS]
    bfi w9, w14, #DF_STAB, #1
    str w9, [x20, #E_FLAGS]
    and w9, w13, #255
    sub w9, w9, #1
    scvtf s0, w9
    fadd s0, s0, s8
    scvtf s1, w0
    fdiv s0, s0, s1
    movi d1, #0                     ; a server's begins at 0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
2:  VST s0, SW
    ldr w9, [x20, #E_LIGHT]
    ldr w10, [x19, #EN_HURTTIME]
    ldr w11, [x19, #EN_DEATHTIME]
    cmp w10, #0
    ccmp w11, #0, #0, le
    b.le 3f
    orr w9, w9, #OV_RED
3:  str w9, [x20, #E_LIGHT]
    LEAVE

; Lbase_sleep(w24 how it lies): render.rs base_transform_at, villager.rs sleep_pose. Towards the pillow, then down. The
; dying are not laid down
.section __TEXT,__const
.p2align 2
Lsleepers:                          ; degrees, step x and z
    .float 270, 0, -1,  90, 0, 1,  0, -1, 0,  180, 1, 0
.text
Lbase_sleep:
    ENTER
    VLD s9, BODY
    movi d10, #0
    movi d11, #0
    cmp w24, #4
    b.hi 1f
    ADR x9, Lsleepers
    mov w10, #12
    sub w11, w24, #1
    umaddl x9, w11, w10, x9
    ldp s9, s10, [x9]
    ldr s11, [x9, #8]
1:  FK s1, 1.62                     ; the eyes of one who stands
    fmov s2, #0.5
    fmul s2, s1, s2
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne
    FK s2, 0.1
    fsub s1, s1, s2
    fnmul s0, s10, s1
    fnmul s2, s11, s1
    movi d1, #0
    bl Lmx_move
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #DF_SPIN, 9f
    fmov s0, s9
    bl Lmx_ry_d
    MOV32 w9, 0x42B40000            ; 90
    fmov s0, w9
    bl Lmx_rz_d
    MOV32 w9, 0x43870000            ; 270
    fmov s0, w9
    bl Lmx_ry_d
9:  LEAVE

; Lbase: base_transform_at
Lbase:
    ENTER 48
    ldr x23, [x20, #E_SP]
    VLD s8, PART
    VLD s9, BODY
    NOFLAG SHAKING, 1f
    VLD s0, AGE
    frintm s0, s0
    FK s1, 3.25
    fmul s0, s0, s1
    fcvt d0, s0
    bl _cos
    fcvt s0, d0
    FK s1, 1.2566371                ; pi * 0.4
    fmadd s9, s0, s1, s9
1:  VST s9, BODY
    ldr w9, [x20, #E_FLAGS]
    ubfx w24, w9, #DF_SLEEP, #3
    cbz w24, 10f
    bl Lbase_sleep
    b 3f
10: ldr w9, [x23, #SP_FLAGS]        ; AvatarRenderer.getRenderOffset
    ldr w10, [x19, #EN_FLAGS]
    tbz w9, #5, 11f
    tbz w10, #11, 11f
    movi d0, #0
    fmov s1, #-0.125
    movi d2, #0
    bl Lmx_move
11: ldr x9, [x23, #SP_ROT]
    cbz x9, 2f
    blr x9
    b 3f
2:  MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s9
    bl Lmx_ry_d
3:  ldr x23, [x20, #E_SP]           ; the species' functions use x23-x28 and d8-d15
    VLD s8, PART
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.le 5f
    scvtf s0, w9
    fmov s1, #1.0
    fadd s0, s0, s8
    fsub s0, s0, s1
    FK s2, 0.08                     ; 1.6 / 20
    fmul s0, s0, s2
    movi d3, #0
    fmax s0, s0, s3
    fsqrt s0, s0
    fmin s0, s0, s1
    ldr w9, [x23, #SP_FLAGS]
    MOV32 w10, 0x42B40000           ; 90, or 180
    MOV32 w11, 0x43340000
    tst w9, #SF1_FLIP
    csel w10, w10, w11, eq
    fmov s1, w10
    fmul s0, s0, s1
    bl Lmx_rz_d
    b 6f
5:  ldr w9, [x20, #E_FLAGS]
    tbz w9, #DF_SPIN, 51f
    ldr w10, [x23, #SP_FLAGS]
    tbz w10, #5, 51f                ; SF1_PLAYER: the bit is theirs
    bl Lspin_turn
    b 6f
51: tst w9, #7<<DF_SLEEP            ; sleepers never hang upside down
    b.ne 6f
    NOFLAG UPSIDE, 6f
    ldr x9, [x23, #SP_ROT]
    ADR x10, Lrot_villager
    cmp x9, x10
    b.ne 52f
    ldr w9, [x19, #ED_D4]           ; a villager in its bed
    cbnz w9, 6f
52:
    ldr s1, [x19, #EN_HEIGHT]
    FK s0, 0.1
    fadd s1, s1, s0
    movi d0, #0
    movi d2, #0
    bl Lmx_move
    FK s0, 3.1415927
    bl Lmx_rz
6:  ldr x9, [x23, #SP_ROT2]
    cbz x9, 7f
    blr x9
7:  ldr x23, [x20, #E_SP]
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #1.0
    bl Lmx_scale3
    ldr x9, [x23, #SP_SCALE]
    cbz x9, 8f
    blr x9
8:  movi d0, #0
    FK s1, -1.501
    movi d2, #0
    bl Lmx_move
    LEAVE

; AvatarRenderer.setupRotations: D4 swim amount, A = in the swimming pose; getRenderOffset for a crouch
PFN Lrot2_player
    NOFLAG C, 2f
    bl Lrot_glide
    b 9f
2:
    ldr s0, [x19, #ED_D4]
    fcmp s0, #0.0
    b.le 9f
    fmov s8, s0
    MOV32 w9, 0xC2B40000            ; -90
    fmov s1, w9
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 1f                  ; EF2_INWATER
    VLD s2, XD
    fsub s1, s1, s2
1:  fmul s0, s8, s1
    bl Lmx_rx_d
    NOFLAG A, 9f
    movi d0, #0
    fmov s1, #-1.0
    FK s2, 0.3
    bl Lmx_move
9:  PRET
; DrownedRenderer.setupRotations
PFN Lrot2_drowned
    ldr s8, [x19, #ED_D4]
    fcmp s8, #0.0
    b.le 9f
    ldr s9, [x19, #EN_HEIGHT]
    fmov s0, #0.5
    fmul s9, s9, s0
    movi d0, #0
    fmov s1, s9
    movi d2, #0
    bl Lmx_move
    fmov s0, #-10.0
    VLD s1, XD
    fsub s0, s0, s1
    fmul s0, s0, s8
    bl Lmx_rx_d
    movi d0, #0
    fneg s1, s9
    movi d2, #0
    bl Lmx_move
9:  PRET
; EndermanRenderer.getRenderOffset. Called in place of the body turn: the jitter is in world axes
PFN Lrot_enderman
    NOFLAG ANGRY, 1f
    ldr w9, [x19, #EN_ID]
    VLD s0, AGE
    fmov w10, s0
    lsl x1, x9, #32
    eor x1, x1, x10
    sub sp, sp, #48
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    bl _lr_gauss
    fmov d8, d0
    mov x0, sp
    bl _lr_gauss
    add sp, sp, #48
    fcvt s2, d0
    fcvt s0, d8
    FK s3, 0.02
    fmul s0, s0, s3
    fmul s2, s2, s3
    movi d1, #0
    bl Lmx_move
1:  bl Lturn
    PRET
; the usual turn: rotY(180 - body)
Lturn:
    VLD s1, BODY
    MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s1
    b Lmx_ry_d
; the creeper's flash goes into the light word before the body is drawn
PFN Lrot_creeper
    bl Lswelling                    ; overlay.rs creeper_progress
    fmov s1, #10.0
    fmul s1, s0, s1
    fcvtzs w9, s1
    tbz w9, #0, 1f
    fmov s1, #0.5
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    fmov s1, #15.0
    fmul s0, s0, s1
    fcvtzs w9, s0
    ldr w10, [x20, #E_LIGHT]
    orr w10, w10, w9, lsl #OV_WHITE
    str w10, [x20, #E_LIGHT]
1:  bl Lturn
    PRET

; ---------------------------------------------------------------- entities that are no mobs
; SP_POSE of an SF1_OBJECT species: E_MX is at its position, x19 its EN, x23 may be used
; Lobj(x0 model, x1 texture, w2 colour, w3 LF_*, x4 pose function or 0)
Lobj:
    str x4, [x20, #E_POSEFN]
    b Llayer

; ItemEntityRenderer. EN_STACK, D4 bobOffs (0: taken from the entity id)
PFN Lobj_item
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 9f
    movi d0, #0
    bl Lowner
    add x0, x19, #EN_STACK
    mov w1, #CTX_GROUND
    bl Litem_layers
    mov w23, w0
    cbz w0, 9f
    bl Litem_box                    ; s8 lowest y, s9 depth
    ldr s10, [x19, #ED_D4]
    fcmp s10, #0.0
    b.ne 1f
    ldr w9, [x19, #EN_ID]
    MOV32 w10, 0x9E3779B1
    mul w9, w9, w10
    lsr w9, w9, #8
    ucvtf s0, w9
    FK s1, 3.7450703e-7             ; 2 pi / 2^24
    fmul s10, s0, s1
1:  VLD s0, AGE
    fmov s1, #10.0
    fdiv s0, s0, s1
    fadd s0, s0, s10
    MSIN s1, s0
    FK s0, 0.1
    fmadd s1, s1, s0, s0
    fsub s1, s1, s8
    mov w9, #0x3D800000             ; 1/16
    fmov s0, w9
    fadd s1, s1, s0
    movi d0, #0
    movi d2, #0
    bl Lmx_move
    VLD s0, AGE
    fmov s1, #20.0
    fdiv s0, s0, s1
    fadd s0, s0, s10
    bl Lmx_ry
    mov w0, w23
    fmov s0, s9
    bl Lcluster
9:  PRET
; Lcluster(w0 layers in em_il, s0 how deep they are; x19 EN* with the stack): the copies a larger stack shows, at E_MX
; (item_render.rs cluster_poses, rendered_amount)
Lcluster:
    ENTER
    mov w23, w0
    fmov s9, s0
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    mov w24, #1                     ; copies
    cmp w9, #1
    cinc w24, w24, gt
    cmp w9, #16
    cinc w24, w24, gt
    cmp w9, #32
    cinc w24, w24, gt
    cmp w9, #48
    cinc w24, w24, gt
    sub sp, sp, #112                ; LR, saved matrix
    ldr w9, [x19, #EN_STACK+SK_ITEM]
    ldr w10, [x19, #EN_STACK+SK_DAMAGE]
    add w9, w9, w10
    sxtw x1, w9
    mov x0, sp
    bl _lr_seed
    mov w25, #0
    mov w9, #0x3D800000
    fmov s0, w9
    fcmp s9, s0
    cset w26, gt                    ; a block, not a flat item
    fmov s0, #1.5
    fmul s9, s9, s0                 ; step between flat copies
    FK s11, 0.15
    b.gt 2f
    fmov s0, #0.5
    fmul s11, s11, s0
    sub w9, w24, #1
    scvtf s1, w9
    fmul s1, s1, s9
    fmul s2, s1, s0
    fneg s2, s2
    movi d0, #0
    movi d1, #0
    bl Lmx_move
2:  add x0, sp, #48
    bl Lmx_push
    cbz w25, 3f
    bl Lnext_offset
    fmov s12, s0
    bl Lnext_offset
    fmov s13, s0
    movi d2, #0
    cbz w26, 21f
    bl Lnext_offset
    fmov s2, s0
21: fmov s0, s12
    fmov s1, s13
    bl Lmx_move
3:  mov w0, w23
    ldr w1, [x20, #E_LIGHT]
    bl Lil_draw
    add x0, sp, #48
    bl Lmx_pop
    cbnz w26, 4f
    movi d0, #0
    movi d1, #0
    fmov s2, s9
    bl Lmx_move
4:  add w25, w25, #1
    cmp w25, w24
    b.lo 2b
    add sp, sp, #112
    LEAVE
Lnext_offset:                       ; (nextFloat * 2 - 1) * s11. LR at the caller's sp
    mov x0, sp
    stp x29, x30, [sp, #-16]!
    bl _lr_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fmul s0, s0, s11
    ldp x29, x30, [sp], #16
    ret
; Litem_box(w0 layers) -> s8 lowest y, s9 extent in z, s10 highest y over the layers' own transforms (item_render.rs
; bounding_box). A special model is drawn at the origin, measured and taken back: its extents are its corners
Litem_box:
    stp x29, x30, [sp, #-16]!
    bl Lbox
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    ldp x29, x30, [sp], #16
    ret
Lbox:
    ENTER 64
    mov w21, w0
    ADR x22, em_il
    MOV32 w10, 0x7F800000
    fmov s8, w10                    ; lowest y, highest y, lowest z, highest z
    fneg s10, s8
    fmov s11, s8
    fneg s12, s8
    mov x0, sp
    bl Lmx_push
1:  ldr w11, [x22, #IL_KIND]
    cmp w11, #2
    b.eq 3f
    ldr x10, [x22, #IL_QUADS]
    ldr w11, [x22, #IL_COUNT]
2:  cbz w11, 5f
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x10, #IQD_POS+\i*12]
    ldr s2, [x10, #IQD_POS+\i*12+8]
    ldr s3, [x22, #IL_MAT+4]
    ldr s4, [x22, #IL_MAT+20]
    ldr s5, [x22, #IL_MAT+36]
    ldr s6, [x22, #IL_MAT+52]
    fmadd s6, s3, s0, s6
    fmadd s6, s4, s1, s6
    fmadd s6, s5, s2, s6
    fmin s8, s8, s6
    fmax s10, s10, s6
    ldr s3, [x22, #IL_MAT+8]
    ldr s4, [x22, #IL_MAT+24]
    ldr s5, [x22, #IL_MAT+40]
    ldr s6, [x22, #IL_MAT+56]
    fmadd s6, s3, s0, s6
    fmadd s6, s4, s1, s6
    fmadd s6, s5, s2, s6
    fmin s11, s11, s6
    fmax s12, s12, s6
.endr
    add x10, x10, #IQD_SIZE
    sub w11, w11, #1
    b 2b
3:  add x0, x22, #IL_MAT
    bl Lmx_pop
    ldr x23, [x20, #E_OUT]
    ldr w24, [x20, #E_COUNT]
    ldr w25, [x20, #E_LEFT]
    mov x0, x22
    ldr w1, [x20, #E_LIGHT]
    ADR x27, em_whole
    mov w9, #1
    str w9, [x27]
    bl Lspecial
    str wzr, [x27]
    ldr x9, [x20, #E_OUT]
    str x23, [x20, #E_OUT]
    str w24, [x20, #E_COUNT]
    str w25, [x20, #E_LEFT]
4:  cmp x23, x9
    b.hs 5f
    ldp s0, s1, [x23, #EV_X+4]      ; y, z
    fmin s8, s8, s0
    fmax s10, s10, s0
    fmin s11, s11, s1
    fmax s12, s12, s1
    add x23, x23, #EV_SIZE
    b 4b
5:  add x22, x22, #IL_SIZE
    subs w21, w21, #1
    b.ne 1b
    mov x0, sp
    bl Lmx_pop
    fsub s1, s12, s11
    fmov s0, s8
    fmov s2, s10
    fcmp s11, s12                   ; nothing at all: 0
    b.le 6f
    movi d0, #0
    movi d1, #0
    movi d2, #0
6:  LEAVE

; ArrowRenderer: D0 shake ticks, D1 0 plain, 1 spectral, 2 tipped
PFN Lpose_arrow
    ldr w9, [x19, #ED_D0]
    scvtf s8, w9
    VLD s0, PART
    fsub s8, s8, s0
    fcmp s8, #0.0
    b.le 9f
    fmov s0, #3.0
    fmul s0, s0, s8
    MSIN s0, s0
    fnmul s0, s0, s8
    FK s1, 0.017453292
    fmul s0, s0, s1
    PADD root, ZR, s0
9:  PRET
; rotY(yaw - 90) rotZ(pitch + s8)
Lprojectile_turn:
    stp x29, x30, [sp, #-16]!
    ldr s0, [x19, #EN_PYAW]
    ldr s1, [x19, #EN_YAW]
    bl Lrot_lerp
    MOV32 w9, 0x42B40000
    fmov s1, w9
    fsub s0, s0, s1
    bl Lmx_ry_d
    VLD s0, XD
    fadd s0, s0, s8
    bl Lmx_rz_d
    ldp x29, x30, [sp], #16
    ret
PFN Lobj_arrow
    movi d8, #0
    bl Lprojectile_turn
    CSTR x1, "projectiles/arrow"
    CSTR x9, "projectiles/arrow_spectral"
    CSTR x10, "projectiles/arrow_tipped"
    ldr w11, [x19, #ED_D1]
    cmp w11, #1
    csel x1, x9, x1, eq
    csel x1, x10, x1, hi
    CSTR x0, "arrow#main"
    mov w2, #-1
    mov w3, #0
    ADR x4, Lpose_arrow
    bl Lobj
    PRET
PFN Lobj_spectral
    mov w9, #1
    str w9, [x19, #ED_D1]
    bl Lobj_arrow
    PRET
PFN Lobj_trident
    MOV32 w9, 0x42B40000
    fmov s8, w9
    bl Lprojectile_turn
    CSTR x0, "trident#main"
    CSTR x1, "trident/trident"
    mov w2, #-1
    mov w3, #0
    mov x4, #0
    bl Lobj
    PRET

; Lquad(x0 f32[4][5] corners x y z u v, x1 XR*, w2 colour, w3 light word) at E_MX, no diffuse
Lquad:
    stp x29, x30, [sp, #-16]!
    add x9, x20, #E_MX
    ldp q28, q29, [x9]
    ldp q30, q31, [x9, #32]
    ldp d6, d7, [x1, #XR_UV]
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x0, #\i*20]
    ldr s2, [x0, #\i*20+8]
    ldur d3, [x0, #\i*20+12]
    fmul v4.4s, v28.4s, v0.s[0]
    fmla v4.4s, v29.4s, v1.s[0]
    fmla v4.4s, v30.4s, v2.s[0]
    fadd v4.4s, v4.4s, v31.4s
    mov v5.8b, v6.8b
    fmla v5.2s, v3.2s, v7.2s
  .if \i == 0
    mov v16.16b, v4.16b
    mov v20.8b, v5.8b
  .elseif \i == 1
    mov v17.16b, v4.16b
    mov v21.8b, v5.8b
  .elseif \i == 2
    mov v18.16b, v4.16b
    mov v22.8b, v5.8b
  .else
    mov v19.16b, v4.16b
    mov v23.8b, v5.8b
  .endif
.endr
    fmov s4, #1.0
    mov w12, w2
    ldr w13, [x1, #XR_LAYER]
    mov w14, w3
    bl Lemit
    ldp x29, x30, [sp], #16
    ret
; ExperienceOrbRenderer: D0 value
.section __TEXT,__const
.p2align 2
t_orb: .long 3, 7, 17, 37, 73, 149, 307, 617, 1237, 2477
.text
; Lface_camera: the camera's own rotation
Lface_camera:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x20, #E_EMC]
    cbz x9, 1f
    ldr s1, [x9, #MC_YAW]
    MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s1
    bl Lmx_ry_d
    ldr x9, [x20, #E_EMC]
    ldr s0, [x9, #MC_PITCH]
    fneg s0, s0
    bl Lmx_rx_d
1:  ldp x29, x30, [sp], #16
    ret
PFN Lobj_orb
    ldr w9, [x19, #ED_D0]
    ADR x10, t_orb
    mov w23, #0
1:  ldr w11, [x10], #4
    cmp w9, w11
    b.lt 2f
    add w23, w23, #1
    cmp w23, #10
    b.lo 1b
2:  VLD s0, AGE
    fmov s1, #0.5
    fmul s8, s0, s1
    MSIN s9, s8
    FK s0, 4.1887903
    fadd s0, s8, s0
    MSIN s10, s0
    movi d0, #0
    FK s1, 0.1
    movi d2, #0
    bl Lmx_move
    bl Lface_camera
    FK s0, 0.3
    bl Lmx_scale
    fmov s1, #1.0
    fmov s2, #0.5
    fadd s0, s9, s1
    fmul s0, s0, s2
    MOV32 w9, 0x437F0000            ; 255
    fmov s3, w9
    fmul s0, s0, s3
    fcvtzs w24, s0
    fadd s0, s10, s1
    FK s2, 0.1
    fmul s0, s0, s2
    fmul s0, s0, s3
    fcvtzs w9, s0
    bfi w24, w9, #16, #8
    mov w9, #255
    bfi w24, w9, #8, #8
    mov w9, #128
    bfi w24, w9, #24, #8
    sub sp, sp, #80
    and w9, w23, #3
    lsr w10, w23, #2
    scvtf s0, w9
    scvtf s1, w10
    fmov s2, #0.25
    fmul s0, s0, s2                 ; u0 v0
    fmul s1, s1, s2
    fadd s3, s0, s2                 ; u1 v1
    fadd s4, s1, s2
    fmov s5, #-0.5
    fmov s6, #0.5
    fmov s7, #-0.25
    fmov s16, #0.75
.macro CORNER i, x, y, u, v
    stp \x, \y, [sp, #\i*20]
    str wzr, [sp, #\i*20+8]
    stp \u, \v, [sp, #\i*20+12]
.endm
    CORNER 0, s5, s7, s0, s4
    CORNER 1, s6, s7, s3, s4
    CORNER 2, s6, s16, s3, s1
    CORNER 3, s5, s16, s0, s1
    CSTR x0, "experience/experience_orb"
    bl Ltexture
    mov x1, x0
    mov x0, sp
    mov w2, w24
    ldr w3, [x20, #E_LIGHT]
    and w9, w3, #15
    add w9, w9, #7
    mov w10, #15
    cmp w9, w10
    csel w9, w9, w10, lo
    bfi w3, w9, #0, #4
    bl Lquad
    add sp, sp, #80
    PRET

; TntRenderer: D0 fuse; D2 block state, 0 that of TNT
PFN Lobj_tnt
    ldr w9, [x19, #ED_D0]
    scvtf s8, w9
    VLD s0, PART
    fmov s9, #1.0
    fsub s8, s8, s0
    fadd s8, s8, s9
    movi d0, #0
    fmov s1, #0.5
    movi d2, #0
    bl Lmx_move
    fmov s10, #10.0
    fcmp s8, s10
    b.pl 1f
    fdiv s0, s8, s10
    fsub s0, s9, s0
    movi d1, #0
    fmax s0, s0, s1
    fmin s0, s0, s9
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s1, 0.3
    fmadd s0, s0, s1, s9
    bl Lmx_scale
1:  fmov s0, #-0.5
    fmov s1, #-0.5
    fmov s2, #-0.5
    bl Lmx_move
    ldr w1, [x20, #E_LIGHT]
    fmov s0, #5.0
    fdiv s0, s8, s0
    fcvtzs w9, s0
    tbnz w9, #0, 2f
    orr w1, w1, #15<<OV_WHITE
2:  ldr w0, [x20, #E_TNT]
    ldr w9, [x19, #ED_D2]
    cmp w9, #0
    csel w0, w9, w0, gt
    bl Lblock
    PRET

; ================================================================ the other species
; field = lerp of its value and v by the amount in \a (Llerp_field), or the shorter way round
.macro LERPF part, f, a, v
    PP 9, \part
    add x9, x9, #F_\f*4
    fmov s0, \a
    FK s1, \v
    bl Llerp_field
.endm
.macro ROTF part, f, a, v
    PP 9, \part
    add x9, x9, #F_\f*4
    fmov s0, \a
    FK s1, \v
    bl Lrot_field
.endm
; V_\v and s0 = the pair "now, a tick ago" at \off of EN, at the partial tick
.macro DLERP off, v
    mov w9, #\off
    bl Llerp_d
    VST s0, \v
.endm
Llerp_d:
    add x9, x19, x9
    ldp s0, s1, [x9]
    VLD s2, PART
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    ret
; Lclampd(s0, s1 low, s2 high) degrees -> s0 radians
Lclampd:
    fmax s0, s0, s1
    fmin s0, s0, s2
    FK s1, 0.017453292
    fmul s0, s0, s1
    ret

; ---------------------------------------------------------------- body_anim.rs
PFN Lpose_goat                      ; A, B: left, right horn lost; D4 head angle while ramming
    RUN t_quadruped
    NOFLAG A, 1f
    PHIDE left_horn
1:  NOFLAG B, 2f
    PHIDE right_horn
2:  ldr s8, [x19, #ED_D4]
    fcmp s8, #0.0
    b.ne 3f
    bl Lbaby
    b.eq 9f
    FK s8, 0.3926991
3:  PSET head, XR, s8
9:  PRET

.section __TEXT,__const
.p2align 2
t_bear:                             ; A = stand squared, B = A times the age scale
    OAS body, XR, -1.0995574, A
    OAS body, Y, 2, B
    OAS right_front_leg, Y, -20, B
    OAS right_front_leg, Z, 4, B
    OAS right_front_leg, XR, -1.4137167, A
    OAS left_front_leg, XR, -1.4137167, A
    OAS head, Y, -24, A
    OAS head, Z, 13, A
    OAS head, XR, 0.4712389, A
    OEND
.text
PFN Lpose_bear                      ; D4 standing scale now and before
    RUN t_quadruped
    DLERP ED_D4, A
    fmul s0, s0, s0
    VST s0, A
    VLD s1, AS
    fmul s0, s0, s1
    VST s0, B
    RUN t_bear
    PP 9, right_front_leg
    ldur d0, [x9, #F_Y*4]
    PP 9, left_front_leg
    stur d0, [x9, #F_Y*4]
    PRET

; panda: D1 sneeze ticks, D4 sit, D5 on its back, D6 roll amounts, D7 roll counter;
; A unhappy, B sneezes, C eats, ANGRY scared
.section __TEXT,__const
.p2align 2
t_pandasad:
    O head, YR, SET, SIN, 0, 0.35, AGE, 0.6
    O head, ZR, SET, SIN, 0, 0.35, AGE, 0.6
    O right_front_leg, XR, SET, SIN, 0, -0.75, AGE, 0.3
    O left_front_leg, XR, SET, SIN, 0, 0.75, AGE, 0.3
    OEND
t_pandasit:
    OK right_front_leg, ZR, -0.27079642
    OK left_front_leg, ZR, 0.27079642
    OK right_hind_leg, ZR, 0.5707964
    OK left_hind_leg, ZR, -0.5707964
    OEND
t_pandaeat:
    O head, XR, SET, SIN, 1.5707964, 0.2, AGE, 0.6
    O right_front_leg, XR, SET, SIN, -0.4, -0.2, AGE, 0.6
    O left_front_leg, XR, SET, SIN, -0.4, -0.2, AGE, 0.6
    OEND
t_pandascared:
    OK head, XR, 2.1707964
    OK right_front_leg, XR, -0.9
    OK left_front_leg, XR, -0.9
    OEND
t_pandaback:
    O right_hind_leg, XR, SET, SIN, 0, -0.6, AGE, 0.15
    O left_hind_leg, XR, SET, SIN, 0, 0.6, AGE, 0.15
    O right_front_leg, XR, SET, SIN, 0, 0.3, AGE, 0.25
    O left_front_leg, XR, SET, SIN, 0, -0.3, AGE, 0.25
    OEND
t_pandaroll:
    O right_hind_leg, XR, SET, SIN, 0, -0.5, AGE, 0.5
    O left_hind_leg, XR, SET, SIN, 0, 0.5, AGE, 0.5
    O right_front_leg, XR, SET, SIN, 0, 0.5, AGE, 0.5
    O left_front_leg, XR, SET, SIN, 0, -0.5, AGE, 0.5
    OEND
.text
PFN Lpose_panda
    RUN t_quadruped
    NOFLAG A, 1f
    RUN t_pandasad
1:  NOFLAG B, 2f
    ldr w9, [x19, #ED_D1]
    cmp w9, #20
    b.ge 2f
    mov w10, #14
    cmp w9, w10
    csel w9, w9, w10, lt
    scvtf s0, w9
    FK s1, -0.05609987              ; -pi / 4 / 14
    fmul s0, s0, s1
    PSET head, XR, s0
2:  ldr s8, [x19, #ED_D4]
    fcmp s8, #0.0
    b.le 5f
    bl Lbaby
    b.eq 3f
    ROTF body, XR, s8, 0.17453292
    LERPF body, Z, s8, -1.5
    LERPF head, Z, s8, -11.5
    LERPF head, Y, s8, 17.5
    LERPF right_front_leg, Z, s8, -5
    LERPF left_front_leg, Z, s8, -5
    LERPF right_hind_leg, Z, s8, 3
    LERPF left_hind_leg, Z, s8, 3
    b 4f
3:  ROTF body, XR, s8, 1.7407963
    ROTF head, XR, s8, 1.5707964
4:  RUN t_pandasit
    NOFLAG C, 41f
    RUN t_pandaeat
41: NOFLAG ANGRY, 5f
    RUN t_pandascared
5:  ldr s8, [x19, #ED_D5]
    fcmp s8, #0.0
    b.le 6f
    RUN t_pandaback
    ROTF head, XR, s8, 1.5707964
6:  ldr s8, [x19, #ED_D6]
    fcmp s8, #0.0
    b.le 9f
    ROTF head, XR, s8, 2.0561945
    RUN t_pandaroll
9:  PRET
.macro UP r
    fmov s1, \r
    movi d0, #0
    movi d2, #0
    bl Lmx_move
.endm
PFN Lrot2_panda                     ; panda.rs rotations
    ldr w9, [x19, #ED_D7]
    cmp w9, #0
    b.le 3f
    VLD s0, PART
    scvtf s8, w9
    fadd s8, s8, s0
    fcvtms w23, s8                  ; pos
    scvtf s1, w23
    fsub s8, s8, s1                 ; frac
    lsr w24, w23, #3                ; quarter
    cmp w24, #3
    b.hi 3f
    MOV32 w9, 0x42B40000
    fmov s9, w9                     ; 90
    scvtf s10, w24
    fmul s10, s10, s9               ; base
    and w10, w23, #7
    scvtf s1, w10
    fmov s2, #7.0
    fmul s1, s1, s9
    fdiv s1, s1, s2
    fdiv s3, s9, s2                 ; the step
    cmp w10, #7
    b.eq 1f
    fmadd s1, s3, s8, s1
1:  FK s11, 0.8
    FK s2, 0.3
    bl Lbaby
    fcsel s11, s2, s11, ne          ; y
    FK s4, 0.2
    fdiv s5, s1, s9                 ; part of the quarter
    fmov s6, #1.0
    fsub s6, s6, s5
    fadd s7, s11, s4
    cbnz w24, 11f
    fmul s0, s7, s5
    b 2f
11: cmp w24, #2
    b.hi 13f
    b.eq 12f
    fsub s0, s11, s4
    fmadd s0, s0, s5, s7
    b 2f
12: fmadd s0, s11, s6, s11
    b 2f
13: fmul s0, s11, s6
2:  fadd s10, s10, s1
    UP s0
    fneg s0, s10
    bl Lmx_rx_d
3:  ldr s8, [x19, #ED_D4]
    fcmp s8, #0.0
    b.le 5f
    FK s0, 0.8
    fmul s0, s0, s8
    UP s0
    VLD s0, XD
    MOV32 w9, 0x42B40000
    fmov s1, w9
    fmadd s0, s8, s1, s0            ; lerp(sit, x, x + 90)
    bl Lmx_rx_d
    fneg s0, s8
    UP s0
    NOFLAG ANGRY, 5f
    VLD s0, AGE
    fmov s1, #1.25
    fmul s0, s0, s1
    fcvt d0, s0
    bl _cos
    fcvt s0, d0
    FK s1, 0.15707964
    fmul s0, s0, s1
    bl Lmx_ry_d
    bl Lbaby
    b.eq 5f
    movi d0, #0
    FK s1, 0.8
    FK s2, 0.55
    bl Lmx_move
5:  ldr s8, [x19, #ED_D5]
    fcmp s8, #0.0
    b.le 9f
    FK s0, 1.3
    fmov s1, #0.5
    bl Lbaby
    fcsel s0, s1, s0, ne
    fmul s0, s0, s8
    UP s0
    VLD s0, XD
    MOV32 w9, 0x43340000
    fmov s1, w9
    fmadd s0, s8, s1, s0
    bl Lmx_rx_d
9:  PRET

PFN Lpose_llama
    RUN t_quadruped
    bl Lbaby
    b.ne 1f
    DFLAG CHEST, 9f
1:  PHIDE right_chest
    PHIDE left_chest
9:  PRET

.section __TEXT,__const
.p2align 2
t_turtle_land:                      ; A = speed times the egg layer's 2, B = the angle of the front legs
    O right_front_leg, YR, SET, COS, 0, -8, B, 1, 0, A
    O left_front_leg, YR, SET, COS, 0, 8, B, 1, 0, A
    O right_hind_leg, YR, SET, COS, 0, -3, POS, 5, 0, SPD
    O left_hind_leg, YR, SET, COS, 0, 3, POS, 5, 0, SPD
    OEND
t_turtle_water:
    O right_hind_leg, XR, SET, COS, 0, 0.5, POS, 0.39972, 0, SPD
    O left_hind_leg, XR, SET, COS, 0, -0.5, POS, 0.39972, 0, SPD
    O right_front_leg, ZR, SET, COS, 0, -0.5, POS, 0.39972, 0, SPD
    O left_front_leg, ZR, SET, COS, 0, 0.5, POS, 0.39972, 0, SPD
    OEND
.text
PFN Lpose_turtle                    ; A lays an egg, B carries one
    RUN t_quadruped
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 3f                  ; EF2_GROUND
    tbnz w9, #4, 3f
    VLD s0, SPD
    VLD s1, POS
    fmov s2, #5.0
    fmul s1, s1, s2
    NOFLAG A, 2f
    fadd s0, s0, s0
    fmov s2, #4.0
    fmul s1, s1, s2
2:  VST s0, A
    VST s1, B
    RUN t_turtle_land
    b 4f
3:  RUN t_turtle_water
4:  bl Lbaby
    b.ne 9f
    DFLAG B, 5f
    PHIDE egg_belly
    b 9f
5:  fmov s0, #-1.0
    PADD root, Y, s0
9:  PRET

.section __TEXT,__const
.p2align 2
t_strider:                          ; A = speed limited to a quarter, B = flow
    O body, ZR, SET, SIN, 0, 0.4, POS, 1.5, 0, A
    O left_leg, XR, SET, SIN, 0, 2, POS, 0.75, 0, A
    O right_leg, XR, SET, SIN, 0, 2, POS, 0.75, 3.1415927, A
    O left_leg, ZR, SET, COS, 0, 0.17453292, POS, 0.75, 0, A
    O right_leg, ZR, SET, COS, 0, 0.17453292, POS, 0.75, 3.1415927, A
    OEND
.macro BRISTLES f, a, b, c
    OAS \a, \f, 0.6, B
    OAS \b, \f, 1.2, B
    OAS \c, \f, 1.3, B
    O \a, \f, ADD, SIN, 0, 0.1, AGE, 0.4
    O \b, \f, ADD, SIN, 0, 0.1, AGE, 0.2
    O \c, \f, ADD, SIN, 0, 0.05, AGE, -0.4
.endm
t_strider_adult:
    OK right_bottom_bristle, ZR, -1.2217305
    OK right_middle_bristle, ZR, -1.134464
    OK right_top_bristle, ZR, -0.87266463
    OK left_top_bristle, ZR, 0.87266463
    OK left_middle_bristle, ZR, 1.134464
    OK left_bottom_bristle, ZR, 1.2217305
    BRISTLES ZR, right_top_bristle, right_middle_bristle, right_bottom_bristle
    BRISTLES ZR, left_top_bristle, left_middle_bristle, left_bottom_bristle
    O body, Y, SET, COS, 2, -4, POS, 1.5, 0, A
    O left_leg, Y, SET, SIN, 8, 4, POS, 0.75, 3.1415927, A
    O right_leg, Y, SET, SIN, 8, 4, POS, 0.75, 0, A
    OEND
t_strider_baby:
    O body, Y, SET, COS, 17.25, -2, POS, 1.5, 0, A
    O left_leg, Y, SET, SIN, 20, 4, POS, 0.75, 3.1415927, A
    O right_leg, Y, SET, SIN, 20, 4, POS, 0.75, 0, A
    BRISTLES XR, bristle2, bristle1, bristle0
    OEND
t_bodylook:
    OS body, XR, 1, XR
    OS body, YR, 1, YR
    OEND
.text
PFN Lpose_strider
    VLD s0, SPD
    fmov s1, #0.25
    fmin s8, s0, s1
    VST s8, A
    VLD s0, POS
    fmov s1, #1.5
    fmul s0, s0, s1
    FK s1, 3.1415927
    fadd s0, s0, s1
    MCOS s0, s0
    fmul s0, s0, s8
    VST s0, B
    DFLAG RIDDEN, 1f
    RUN t_bodylook
1:  RUN t_strider
    bl Lbaby
    b.ne 2f
    RUN t_strider_adult
    PRET
2:  RUN t_strider_baby
    PRET

.section __TEXT,__const
.p2align 2
t_snowgolem:                        ; A = the body's turn
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    OS upper_body, YR, 1, A
    OS left_arm, YR, 1, A
    O right_arm, YR, SET, LIN, 3.1415927, 1, A
    O left_arm, X, SET, COS, 0, 5, A
    O left_arm, Z, SET, SIN, 0, -5, A
    O right_arm, X, SET, COS, 0, -5, A
    O right_arm, Z, SET, SIN, 0, 5, A
    OEND
t_silverfish:                       ; pi 0.05 (1 + |i - 2|) and pi 0.2 |i - 2|, phases 0.15 pi i
.macro SEG part, amp, xamp, phase
    O \part, YR, SET, COS, 0, \amp, AGE, 0.9, \phase
    O \part, X, SET, SIN, 0, \xamp, AGE, 0.9, \phase
.endm
    SEG segment0, 0.47123892, 1.2566371, 0
    SEG segment1, 0.31415928, 0.62831855, 0.4712389
    SEG segment2, 0.15707964, 0, 0.9424778
    SEG segment3, 0.31415928, 0.62831855, 1.4137167
    SEG segment4, 0.47123892, 1.2566371, 1.8849556
    SEG segment5, 0.62831856, 1.88495565, 2.3561945
    SEG segment6, 0.7853982, 2.5132742, 2.8274334
    O layer0, YR, SET, COS, 0, 0.15707964, AGE, 0.9, 0.9424778
    SEG layer1, 0.47123892, 1.2566371, 1.8849556
    SEG layer2, 0.31415928, 0.62831855, 0.4712389
    OEND
t_endermite:
    SEG segment0, 0.094247781, 0.62831854, 0
    SEG segment1, 0.062831854, 0.31415927, 0.4712389
    SEG segment2, 0.031415927, 0, 0.9424778
    SEG segment3, 0.062831854, 0.31415927, 1.4137167
    OEND
.text
PFN Lpose_snowgolem
    VLD s0, YR
    fmov s1, #0.25
    fmul s0, s0, s1
    VST s0, A
    RUN t_snowgolem
    PRET
PFN Lpose_silverfish
    RUN t_silverfish
    PRET
PFN Lpose_endermite
    RUN t_endermite
    PRET

; parrot: D1 pose 0 stands, 1 flies, 2 on a shoulder, 3 sits, 4 dances; D4/D5 flap, D6/D7 flap speed
.section __TEXT,__const
.p2align 2
t_parrotfly:
    OA left_leg, XR, 0.6981317
    OA right_leg, XR, 0.6981317
    OEND
t_parrotsit:
.irp p, head, tail, body, left_wing, right_wing, left_leg, right_leg
    OA \p, Y, 1.9
.endr
    OA tail, XR, 0.5235988
    OK left_wing, ZR, -0.0873
    OK right_wing, ZR, 0.0873
    OA left_leg, XR, 1.5707964
    OA right_leg, XR, 1.5707964
    OEND
t_parrotwalk:
    O left_leg, XR, ADD, COS, 0, 1.4, POS, 0.6662, 0, SPD
    O right_leg, XR, ADD, COS, 0, 1.4, POS, 0.6662, 3.1415927, SPD
    OEND
t_parrotflap:                       ; A = flap angle
    O tail, XR, ADD, COS, 0, 0.3, POS, 0.6662, 0, SPD
.irp p, head, tail, body, left_wing, right_wing, left_leg, right_leg
    OAS \p, Y, 0.3, A
.endr
t_parrotwings:
    O left_wing, ZR, SET, LIN, -0.0873, -1, A
    O right_wing, ZR, SET, LIN, 0.0873, 1, A
    OEND
t_parrotparty:
    OK left_leg, ZR, -0.34906584
    OK right_leg, ZR, 0.34906584
.irp p, head, body, left_wing, right_wing, tail
    O \p, X, ADD, COS, 0, 1, AGE
    O \p, Y, ADD, SIN, 0, 1, AGE
.endr
    OK head, XR, 0
    OK head, YR, 0
    O head, ZR, SET, SIN, 0, 0.4, AGE
    OEND
.text
; A = (sin(flap) + 1) * flap speed
Lflap_angle:
    stp x29, x30, [sp, #-16]!
    DLERP ED_D6, B
    DLERP ED_D4, A
    MSIN s0, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    VLD s1, B
    fmul s0, s0, s1
    VST s0, A
    ldp x29, x30, [sp], #16
    ret
PFN Lpose_parrot
    bl Lflap_angle
    ldr w23, [x19, #ED_D1]
    RUN t_head
    cbz w23, 1f
    cmp w23, #2
    b.lo 2f
    b.eq 3f
    cmp w23, #3
    b.eq 4f
    RUN t_parrotparty
    RUN t_parrotwings
    b 9f
4:  RUN t_parrotsit
    b 9f
1:  RUN t_parrotwalk
    b 3f
2:  RUN t_parrotfly
3:  RUN t_parrotflap
9:  PRET

; bee: ANGRY, A nectar, B has stung, EF2_GROUND; D4/D5 roll amount
.section __TEXT,__const
.p2align 2
t_beefly:
    OK right_wing, YR, 0
    O right_wing, ZR, SET, COS, 0, 0.4712389, AGE, 2.1
    OK left_wing, YR, 0
    O left_wing, ZR, SET, COS, 0, -0.4712389, AGE, 2.1
    OK front_legs, XR, 0.7853982
    OK middle_legs, XR, 0.7853982
    OK back_legs, XR, 0.7853982
    OEND
t_beecalm:
    O bone, XR, SET, COS, 0.1, 0.07853982, AGE, 0.18
    O bone, Y, ADD, COS, 0, -0.9, AGE, 0.18
    O front_legs, XR, SET, COS, 0.3926991, -0.31415927, AGE, 0.18
    O back_legs, XR, SET, COS, 0.7853982, -0.15707964, AGE, 0.18
    OEND
t_beefeelers:
    O left_antenna, XR, SET, COS, 0, 0.09424778, AGE, 0.18
    O right_antenna, XR, SET, COS, 0, 0.09424778, AGE, 0.18
    OEND
.text
PFN Lpose_bee
    NOFLAG B, 1f
    PHIDE stinger
1:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #1, 3f
    PGET s8, right_wing, XR
    RUN t_beefly
    PSET left_wing, XR, s8
    DFLAG ANGRY, 3f
    RUN t_beecalm
    bl Lbaby
    b.ne 3f
    RUN t_beefeelers
3:  DLERP ED_D4, A
    fmov s8, s0
    fcmp s8, #0.0
    b.le 9f
    ROTF bone, XR, s8, 3.0915928
9:  PRET

; bat: A rests; D4 and D5 the starts of flying and resting
PFN Lpose_bat
    NOFLAG A, 1f
    VLD s0, YR
    PSET head, YR, s0
1:  ANIM "BatAnimation.BAT_FLYING", ED_D4
    ANIM "BatAnimation.BAT_RESTING", ED_D5
    PRET

; one of two animations by age
.macro ANIM2 adult, baby, at
    CSTR x0, "\adult"
    CSTR x9, "\baby"
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    csel x0, x9, x0, ne
    mov w1, #\at
    bl Lrun_anim
.endm
.macro WALKANIM2 adult, baby, sf, scf
    FK s0, \sf
    FK s1, \scf
    CSTR x0, "\adult"
    CSTR x9, "\baby"
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    csel x0, x9, x0, ne
    bl Lwalk_anim
.endm
; armadillo: A hides in its shell; D1 rolls out, D2 rolls up, D3 peeks
PFN Lpose_armadillo
    NOFLAG A, 1f
    PP 9, body
    mov w10, #2                     ; its own cubes only
    str w10, [x9, #PO_FLAGS]
    PHIDE left_hind_leg
    PHIDE right_hind_leg
    PHIDE tail
    b 2f
1:  PHIDE cube
    VLD s0, XD
    FK s1, -22.5
    fmov s2, #25.0
    bl Lclampd
    PSET head, XR, s0
    VLD s0, YD
    FK s2, 32.5
    fneg s1, s2
    bl Lclampd
    PSET head, YR, s0
    WALKANIM2 "ArmadilloAnimation.ARMADILLO_WALK", "BabyArmadilloAnimation.ARMADILLO_BABY_WALK", 16.5, 2.5
2:  ANIM2 "ArmadilloAnimation.ARMADILLO_ROLL_OUT", "BabyArmadilloAnimation.ARMADILLO_BABY_ROLL_OUT", ED_D1
    ANIM2 "ArmadilloAnimation.ARMADILLO_ROLL_UP", "BabyArmadilloAnimation.ARMADILLO_BABY_ROLL_UP", ED_D2
    ANIM2 "ArmadilloAnimation.ARMADILLO_PEEK", "BabyArmadilloAnimation.ARMADILLO_BABY_PEEK", ED_D3
    PRET

; axolotl: D1 plays dead, D2 in water, D3 on the ground, D4 moves (f32 0..1); a baby's animation
; D5 since D6, numbered as Animation.states in mobs/axolotl.rs: 0 walks, 1 swims, 2 walks under water
; (plays nothing: vanilla's model reads the walk state there), 3 idle on the ground, 4 idle in water,
; 5 idle on the ground under water, 6 plays dead
.section __TEXT,__const
.p2align 2
t_axswim:                           ; A = factor, B = pitch in radians times it. Phase age * 0.33
    OAS body, XR, 1, B
    O body, XR, ADD, SIN, 0, 0.13, AGE, 0.33, 0, A
    O head, XR, ADD, SIN, 0, -0.234, AGE, 0.33, 0, A
    O body, Y, ADD, COS, 0, -0.45, AGE, 0.33, 0, A
    OAS top_gills, XR, -0.8, A
    O top_gills, XR, ADD, SIN, 0, -0.5, AGE, 0.33, 0, A
    OAS left_gills, YR, 0.9, A
    O left_gills, YR, ADD, SIN, 0, 0.3, AGE, 0.33, 0, A
    OAS right_gills, YR, -0.9, A
    O right_gills, YR, ADD, SIN, 0, -0.3, AGE, 0.33, 0, A
    O tail, YR, ADD, COS, 0, 0.3, AGE, 0.297, 0, A
    OAS left_hind_leg, XR, 1.8849558, A
    O left_hind_leg, YR, ADD, SIN, 0, -0.4, AGE, 0.33, 0, A
    OAS left_hind_leg, ZR, 1.5707964, A
    OAS left_front_leg, XR, 1.8849558, A
    OAS left_front_leg, YR, -0.1, A
    O left_front_leg, YR, ADD, COS, 0, -0.2, AGE, 0.33, 0, A
    OAS left_front_leg, ZR, 1.5707964, A
    OEND
t_axhover:
    OAS body, XR, -0.15, A
    O body, XR, ADD, COS, 0, 0.075, AGE, 0.075, 0, A
    O body, Y, ADD, SIN, 0, -0.15, AGE, 0.075, 0, A
    OAS head, XR, 0.15, A
    O head, XR, ADD, COS, 0, -0.075, AGE, 0.075, 0, A
    O top_gills, XR, ADD, COS, 0, 0.2, AGE, 0.075, 0, A
    OAS left_gills, YR, -0.19, A
    O left_gills, YR, ADD, COS, 0, -0.3, AGE, 0.075, 0, A
    OAS right_gills, YR, 0.19, A
    O right_gills, YR, ADD, COS, 0, 0.3, AGE, 0.075, 0, A
    OAS left_hind_leg, XR, 2.3561945, A
    O left_hind_leg, XR, ADD, COS, 0, -0.11, AGE, 0.075, 0, A
    OAS left_hind_leg, YR, 0.47123894, A
    OAS left_hind_leg, ZR, 1.7278761, A
    OAS left_front_leg, XR, 0.7853982, A
    O left_front_leg, XR, ADD, COS, 0, -0.2, AGE, 0.075, 0, A
    OAS left_front_leg, YR, 2.042035, A
    O tail, YR, ADD, COS, 0, 0.5, AGE, 0.075, 0, A
    OEND
t_axcrawl:                          ; C = cosine, D = gills, E = hind legs, all times the factor A
    OAS head, YR, 0.09, C
    OAS tail, YR, 0.09, C
    OAS top_gills, XR, 1, D
    OAS left_gills, YR, -1, D
    OAS right_gills, YR, 1, D
    OAS left_hind_leg, XR, 0.9424779, A
    OAS left_hind_leg, YR, 1.5, A
    OAS left_hind_leg, YR, -1, E
    OAS left_hind_leg, ZR, -0.1, A
    OAS left_front_leg, XR, 1.0995574, A
    OAS left_front_leg, YR, 1.5707964, A
    OAS left_front_leg, YR, -0.7, C
    OAS right_hind_leg, XR, 0.9424779, A
    OAS right_hind_leg, YR, -1, A
    OAS right_hind_leg, YR, -1, E
    OAS right_front_leg, XR, 1.0995574, A
    OAS right_front_leg, YR, -1.5707964, A
    OAS right_front_leg, YR, -0.7, C
    OEND
t_axlay:                            ; C = movement, D = gills, times the factor A
    OAS head, XR, -0.09, C
    OAS head, ZR, -0.2, A
    OAS tail, YR, -0.1, A
    OAS tail, YR, 0.1, C
    OAS top_gills, XR, 1, D
    OAS left_gills, YR, -1, D
    OAS right_gills, YR, 1, D
    OAS left_hind_leg, XR, 1.1, A
    OAS left_hind_leg, YR, 1, A
    OAS left_front_leg, XR, 0.8, A
    OAS left_front_leg, YR, 2.3, A
    OAS left_front_leg, ZR, -0.5, A
    OEND
t_axdead:
    OAS left_hind_leg, XR, 1.4137167, A
    OAS left_hind_leg, YR, 1.0995574, A
    OAS left_hind_leg, ZR, 0.7853982, A
    OAS left_front_leg, XR, 0.7853982, A
    OAS left_front_leg, YR, 2.042035, A
    OAS body, XR, -0.15, A
    OAS body, ZR, 0.35, A
    OEND
.section __DATA,__const
.p2align 3
t_axbaby:
    QS "BabyAxolotlAnimation.WALK_FLOOR_UNDERWATER"
    QS "BabyAxolotlAnimation.BABY_AXOLOTL_SWIM"
    QS "BabyAxolotlAnimation.WALK_FLOOR_UNDERWATER"
    QS "BabyAxolotlAnimation.BABY_AXOLOTL_IDLE_FLOOR"
    QS "BabyAxolotlAnimation.IDLE_UNDERWATER"
    QS "BabyAxolotlAnimation.IDLE_FLOOR_UNDERWATER"
    QS "BabyAxolotlAnimation.BABY_AXOLOTL_PLAY_DEAD"
.text
; s0 = a factor. A = it; ne when it counts
.macro FACTOR to
    FK s1, 1.0e-5
    fcmp s0, s1
    b.ls \to
    VST s0, A
.endm
; s9 = sine, s10 = cosine of age * \f
.macro SWAY f
    FK s8, \f
    VLD s0, AGE
    fmul s8, s8, s0
    MSIN s9, s8
    MCOS s10, s8
    VLD s4, A
.endm
PFN Lpose_axolotl
    bl Lbaby
    b.eq 1f
    ldr w23, [x19, #ED_D5]
    cmp w23, #6
    b.hi 9f
    cmp w23, #2
    b.eq 9f
    cbnz w23, 11f
    WALKANIM "BabyAxolotlAnimation.AXOLOTL_WALK_FLOOR", 15, 30
11: ADR x9, t_axbaby
    ldr x0, [x9, x23, lsl #3]
    mov w1, #ED_D6
    bl Lrun_anim
    PRET
1:  add x9, x19, #ED_D2
    ldp s12, s13, [x9]     ; in water, on the ground
    ldr s14, [x19, #ED_D4]          ; moves
    fmov s0, #1.0
    fsub s15, s0, s14
    VLD s0, YR
    PADD body, YR, s0
    fmin s0, s14, s12
    FACTOR 2f
    VLD s1, XR
    fmul s0, s0, s1
    VST s0, B
    RUN t_axswim
2:  fmin s0, s15, s12
    FACTOR 3f
    RUN t_axhover
3:  fmin s0, s14, s13
    FACTOR 4f
    SWAY 0.11
    fmul s0, s10, s4
    VST s0, C
    fmul s0, s10, s10
    fadd s1, s9, s9
    fadd s1, s1, s0                 ; cos cos + 2 sin
    FK s2, 0.08
    fmul s1, s1, s2
    FK s2, 0.6
    fsub s1, s2, s1
    fmul s1, s1, s4
    VST s1, D
    fadd s1, s10, s10
    fsub s0, s0, s1
    fmov s1, #5.0
    fdiv s0, s0, s1
    fmul s0, s0, s4
    VST s0, E
    RUN t_axcrawl
4:  fmin s0, s15, s13
    FACTOR 5f
    SWAY 0.09
    fmul s0, s9, s9
    fadd s1, s9, s9
    fsub s0, s0, s1
    fmul s0, s0, s4
    VST s0, C
    fmul s0, s10, s10
    fmov s1, #3.0
    fmsub s0, s9, s1, s0
    FK s1, 0.05
    fmul s0, s0, s1
    FK s1, 0.6
    fadd s0, s0, s1
    fmul s0, s0, s4
    VST s0, D
    RUN t_axlay
5:  ldr s0, [x19, #ED_D1]
    FACTOR 6f
    RUN t_axdead
6:  fmin s0, s13, s14
    fmov s1, #1.0
    fsub s8, s1, s0                 ; how much the right legs mirror the left ones
    FK s1, 1.0e-5
    fcmp s8, s1
    b.ls 9f
.irp leg, hind, front
    PP 10, left_\leg\()_leg
    PP 11, right_\leg\()_leg
    ldp s0, s1, [x10, #F_XR*4]
    ldr s2, [x10, #F_ZR*4]
    ldp s3, s4, [x11, #F_XR*4]
    ldr s5, [x11, #F_ZR*4]
    fmadd s3, s0, s8, s3
    fmsub s4, s1, s8, s4
    fmsub s5, s2, s8, s5
    stp s3, s4, [x11, #F_XR*4]
    str s5, [x11, #F_ZR*4]
.endr
9:  PRET

; frog: D1 jumps, D2 croaks, D3 tongue, D4 idle in water
PFN Lpose_frog
    ANIM "FrogAnimation.FROG_JUMP", ED_D1
    ANIM "FrogAnimation.FROG_CROAK", ED_D2
    ANIM "FrogAnimation.FROG_TONGUE", ED_D3
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 1f                  ; EF2_INWATER
    WALKANIM "FrogAnimation.FROG_SWIM", 1, 2.5
    b 2f
1:  WALKANIM "FrogAnimation.FROG_WALK", 1.5, 2.5
2:  ANIM "FrogAnimation.FROG_IDLE_WATER", ED_D4
    ldr w9, [x19, #ED_D2]
    cbnz w9, 9f
    PHIDE croaking_body
9:  PRET

; rabbit: D1 hops, D2 tilts its head
PFN Lpose_rabbit
    ldr w9, [x19, #ED_D2]
    cbnz w9, 1f
    RUN t_head
1:  ANIM2 "RabbitAnimation.HOP", "BabyRabbitAnimation.HOP", ED_D1
    ANIM2 "RabbitAnimation.IDLE_HEAD_TILT", "BabyRabbitAnimation.IDLE_HEAD_TILT", ED_D2
    PRET

; fox: A crouches, B sleeps, C lies on its face, SITTING, ANGRY pounces; D4 head roll,
; D5 crouch amount, D6 leg motion
.section __TEXT,__const
.p2align 2
t_foxcrouch:                        ; A = crouch amount times age scale, C = crouch for the body
    OA body, XR, 0.10471976
    OAS head, Y, 1, A
    O body, YR, SET, COS, 0, 0.05, AGE
    O right_hind_leg, ZR, SET, COS, 0, 0.05, AGE
    O left_hind_leg, ZR, SET, COS, 0, 0.05, AGE
    O right_front_leg, ZR, SET, COS, 0, 0.025, AGE
    O left_front_leg, ZR, SET, COS, 0, 0.025, AGE
    OAS body, Y, 1, C
    OEND
t_foxsleep:
    OK body, ZR, -1.5707964
    OA body, Y, 5
    OK tail, XR, -2.6179938
    OA head, X, 2
    OA head, Y, 2.99
    OEND
t_foxsleepb:
    OK body, ZR, -1.5707964
    OK body, XR, -0.17453292
    OA body, X, -1.5
    OA body, Y, 1.5
    OA body, Z, -1.5
    OK tail, XR, -2.1816616
    OA tail, X, -0.7
    OA tail, Y, 0.9
    OA tail, Z, 0.6
    OA head, X, -2
    OA head, Y, 2.8
    OA head, Z, -4
    OEND
t_foxsit:
    OK body, XR, 0.5235988
    OA body, Y, -7
    OA body, Z, 3
    OK tail, XR, 0.7853982
    OA head, Y, -6.5
    OA head, Z, 2.75
    OK right_front_leg, XR, -0.2617994
    OK left_front_leg, XR, -0.2617994
    OK right_hind_leg, XR, -1.3089969
    OA right_hind_leg, Y, 4
    OA right_hind_leg, Z, -0.25
    OK left_hind_leg, XR, -1.3089969
    OA left_hind_leg, Y, 4
    OA left_hind_leg, Z, -0.25
    OA tail, Z, -1
    OEND
t_foxsitb:
    OK body, XR, -0.959931
    OA body, Z, -2.25
    OA body, Y, 1.5
    OA tail, Y, -0.6
    OA tail, Z, -1
    OK tail, XR, 0.95993114
    OA head, Y, -0.75
    OK right_front_leg, XR, -0.2617994
    OK left_front_leg, XR, -0.2617994
    OA right_front_leg, Z, -1.5
    OA left_front_leg, Z, -1.5
    OA right_front_leg, X, 0.01
    OA left_front_leg, X, -0.01
    OA right_hind_leg, Z, -3.75
    OA left_hind_leg, Z, -3.75
    OA right_hind_leg, X, 0.01
    OA left_hind_leg, X, -0.01
    OEND
t_foxasleep:
    OK head, XR, 0
    OK head, YR, -2.0943952
    O head, ZR, SET, COS, 0, 0.045454547, AGE, 0.027
    OEND
t_foxface:                          ; B = leg motion
    O right_hind_leg, XR, SET, COS, 0, 0.1, B, 0.4662
    O left_hind_leg, XR, SET, COS, 0, 0.1, B, 0.4662, 3.1415927
    O right_front_leg, XR, SET, COS, 0, 0.1, B, 0.4662, 3.1415927
    O left_front_leg, XR, SET, COS, 0, 0.1, B, 0.4662
    OEND
.text
; run one of two tables by age
.macro RUN2 adult, baby
    ADR x0, \adult
    ADR x9, \baby
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    csel x0, x9, x0, ne
    bl Lops
.endm
PFN Lpose_fox
    ldr s0, [x19, #ED_D4]
    PSET head, ZR, s0
    bl Lbaby
    b.eq 1f
    WALKANIM "FoxBabyAnimation.FOX_BABY_WALK", 1, 2.5
    b 2f
1:  RUN t_legs4
2:  add x9, x19, #ED_D5
    ldp s8, s0, [x9]
    VST s0, B
    NOFLAG A, 3f
    VLD s0, AS
    fmul s0, s0, s8
    VST s0, A
    fmov s1, #6.0
    fdiv s1, s8, s1
    bl Lbaby
    fcsel s0, s1, s8, ne
    VST s0, C
    RUN t_foxcrouch
    b 5f
3:  NOFLAG B, 4f
    PHIDE right_hind_leg
    PHIDE left_hind_leg
    PHIDE right_front_leg
    PHIDE left_front_leg
    RUN2 t_foxsleep, t_foxsleepb
    b 5f
4:  NOFLAG SITTING, 5f
    RUN2 t_foxsit, t_foxsitb
5:  NOFLAG ANGRY, 6f
    bl Lbaby
    b.ne 6f
    fmov s0, #-0.5
    fmul s8, s8, s0
    PADD body, Y, s8
    PADD head, Y, s8
6:  ldr w9, [x20, #E_FLAGS]
    tst w9, #1<<DF_A|1<<DF_B|1<<DF_C
    b.ne 7f
    RUN t_head
7:  NOFLAG B, 8f
    RUN t_foxasleep
8:  NOFLAG C, 9f
    RUN t_foxface
9:  PRET
PFN Lrot2_fox                       ; pounces or lies on its face
    ldr w9, [x20, #E_FLAGS]
    mov w10, #1<<DF_C|1<<DF_ANGRY
    tst w9, w10
    b.eq 9f
    VLD s0, XD
    fneg s0, s0
    bl Lmx_rx_d
9:  PRET

; ---------------------------------------------------------------- tame.rs
; wolf: D0 coat, D1 collar, D3 wet, D4/D5 shake, D6/D7 begging, SITTING, TAME, ANGRY
.section __TEXT,__const
.p2align 2
t_wolfsit:                          ; AS = the age scale
    OAS body, Y, 4, AS
    OAS body, Z, -2, AS
    OK body, XR, 0.7853982
    OAS tail, Y, 9, AS
    OAS tail, Z, -2, AS
    OAS right_hind_leg, Y, 6.7, AS
    OAS right_hind_leg, Z, -5, AS
    OK right_hind_leg, XR, 4.712389
    OAS left_hind_leg, Y, 6.7, AS
    OAS left_hind_leg, Z, -5, AS
    OK left_hind_leg, XR, 4.712389
    OK right_front_leg, XR, 5.811947
    OAS right_front_leg, X, 0.01, AS
    OAS right_front_leg, Y, 1, AS
    OK left_front_leg, XR, 5.811947
    OAS left_front_leg, X, -0.01, AS
    OAS left_front_leg, Y, 1, AS
    OEND
t_wolfsit2:
    OA upper_body, Y, 2
    OK upper_body, XR, 1.2566371
    OK upper_body, YR, 0
    OEND
.text
; Lbody_roll(s0 offset; V_A shake) -> s0: Wolf.getBodyRollAngle
Lbody_roll:
    stp x29, x30, [sp, #-32]!
    str d9, [sp, #16]
    VLD s1, A
    fadd s0, s0, s1
    FK s1, 1.8
    fdiv s0, s0, s1
    movi d1, #0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    FK s1, 3.1415927
    fmul s9, s0, s1
    MSIN s0, s9
    VST s0, G
    fmov s1, #11.0
    fmul s0, s9, s1
    MSIN s0, s0
    VLD s1, G
    fmul s0, s0, s1
    FK s1, 0.47123894               ; 0.15 pi
    fmul s0, s0, s1
    ldr d9, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro BROLL part, off, plus=0
    FK s0, \off
    bl Lbody_roll
  .if \plus
    fadd s0, s0, s8
  .endif
    PSET \part, ZR, s0
.endm
PFN Lpose_wolf
    NOFLAG SITTING, 2f
    RUN t_wolfsit
    bl Lbaby
    b.eq 1f
    FK s0, -1.5707964
    PADD body, XR, s0
    b 3f
1:  RUN t_wolfsit2
    b 3f
2:  RUN t_legs4
3:  DLERP ED_D6, B
    FK s1, 0.47123894
    fmul s8, s0, s1
    DLERP ED_D4, A
    BROLL body, -0.16
    bl Lbaby
    b.eq 4f
    BROLL head, 0.0, 1
    BROLL tail, -0.2
    b 5f
4:  BROLL real_head, 0.0, 1
    BROLL upper_body, -0.08
    BROLL real_tail, -0.2
5:  RUN t_head
    movi d8, #0
    FK s9, 1.5393804
    DFLAG ANGRY, 6f
    VLD s0, POS
    FK s1, 0.6662
    fmul s0, s0, s1
    MCOS s8, s0
    FK s1, 1.4
    fmul s8, s8, s1
    VLD s1, SPD
    fmul s8, s8, s1
    FK s9, 0.62831855
    NOFLAG TAME, 6f
    ldp s0, s1, [x19, #EN_HEALTH]
    movi d3, #0
    fsub s0, s1, s0
    fdiv s0, s0, s1
    fcmp s1, #0.0
    fcsel s0, s0, s3, gt            ; no health known: as if full
    FK s1, 0.4
    FK s2, 0.55
    fmsub s0, s0, s1, s2
    FK s1, 3.1415927
    fmul s9, s0, s1
6:  PSET tail, YR, s8
    PSET tail, XR, s9
    PRET

; feline: D2/D3 lying, D4/D5 tail, D6/D7 relaxed, SITTING; EF2_SNEAK crouches, EF2_SPRINT runs
.section __TEXT,__const
.p2align 2
t_catsneak:
    OAS body, Y, 1, AS
    OAS head, Y, 2, AS
    OAS tail1, Y, 1, AS
    OAS tail2, Y, -4, AS
    OAS tail2, Z, 2, AS
t_catflat:
    OK tail1, XR, 1.5707964
    OK tail2, XR, 1.5707964
    OEND
t_catwalk:
    O left_hind_leg, XR, SET, COS, 0, 1, POS, 0.6662, 0, SPD
    O right_hind_leg, XR, SET, COS, 0, 1, POS, 0.6662, 3.1415927, SPD
    O left_front_leg, XR, SET, COS, 0, 1, POS, 0.6662, 3.1415927, SPD
    O right_front_leg, XR, SET, COS, 0, 1, POS, 0.6662, 0, SPD
    O tail2, XR, SET, COS, 1.7278761, 0.7853982, POS, 1, 0, SPD
    OEND
t_catrun:
    O left_hind_leg, XR, SET, COS, 0, 1, POS, 0.6662, 0, SPD
    O right_hind_leg, XR, SET, COS, 0, 1, POS, 0.6662, 0.3, SPD
    O left_front_leg, XR, SET, COS, 0, 1, POS, 0.6662, 3.4415927, SPD
    O right_front_leg, XR, SET, COS, 0, 1, POS, 0.6662, 3.1415927, SPD
    O tail2, XR, SET, COS, 1.7278761, 0.31415927, POS, 1, 0, SPD
    OEND
t_catsneaktail:
    O tail2, XR, SET, COS, 1.7278761, 0.47123894, POS, 1, 0, SPD
    OEND
t_catsit:
    OK body, XR, 0.7853982
    OA body, Y, -4
    OA body, Z, 5
    OA head, Y, -3.3
    OA head, Z, 1
    OA tail1, Y, 8
    OA tail1, Z, -2
    OA tail2, Y, 2
    OA tail2, Z, -0.8
    OK tail1, XR, 1.7278761
    OK tail2, XR, 2.670354
    OK left_front_leg, XR, -0.15707964
    OA left_front_leg, Y, 2
    OA left_front_leg, Z, -2
    OK right_front_leg, XR, -0.15707964
    OA right_front_leg, Y, 2
    OA right_front_leg, Z, -2
    OK left_hind_leg, XR, -1.5707964
    OA left_hind_leg, Y, 3
    OA left_hind_leg, Z, -4
    OK right_hind_leg, XR, -1.5707964
    OA right_hind_leg, Y, 3
    OA right_hind_leg, Z, -4
    OEND
t_catsitb:
    OA body, XR, -0.43633232
    OA body, Y, 1.25
    OA head, Z, 0.75
    OA tail1, XR, 0.5454154
    OA tail1, Y, 4
    OA tail1, Z, -0.9
    OA left_hind_leg, Z, -0.9
    OA right_hind_leg, Z, -0.9
    OEND
t_catlie:
    OK left_front_leg, XR, -1.2707963
    OK right_front_leg, XR, -0.47079635
    OK right_front_leg, ZR, -0.2
    OA right_front_leg, X, 1
    OK left_hind_leg, XR, -0.4
    OK right_hind_leg, XR, 0.5
    OK right_hind_leg, ZR, -0.5
    OA right_hind_leg, X, 0.8
    OA right_hind_leg, Y, 2
    OEND
t_catlieb:
    OA body, X, 1
    OA head, X, 1.5
    OA head, Y, 0.75
    OA head, Z, -0.5
    OK right_front_leg, XR, -0.7853982
    OA right_front_leg, X, 3.5
    OA right_front_leg, Y, -0.5
    OK left_front_leg, XR, -1.5707964
    OA left_front_leg, X, 1.5
    OA left_front_leg, Y, -1
    OA left_front_leg, Z, -2
    OK right_hind_leg, XR, 0.6981317
    OK right_hind_leg, YR, 0.34906584
    OK right_hind_leg, ZR, -0.34906584
    OA right_hind_leg, X, 2.5
    OA right_hind_leg, Y, -0.25
    OA right_hind_leg, Z, 0.5
    OA left_hind_leg, X, 1.5
    OA left_hind_leg, Z, -1
    OA tail1, X, 1
    OA tail1, Y, 0.5
    OA tail1, Z, -0.25
    OEND
.text
PFN Lpose_feline
    ldr w23, [x19, #EN_FLAGS]
    tbz w23, #11, 1f                ; EF2_SNEAK
    RUN t_catsneak
    b 2f
1:  tbz w23, #12, 2f                ; EF2_SPRINT
    PGET s0, tail1, Y
    PSET tail2, Y, s0
    VLD s0, AS
    fadd s0, s0, s0
    PADD tail2, Z, s0
    RUN t_catflat
2:  RUN t_head
    DFLAG SITTING, 5f
    tbnz w23, #7, 3f
    FK s0, 1.5707964
    PSET body, XR, s0
3:  tbnz w23, #11, 31f
    tbnz w23, #12, 4f
31: RUN t_catwalk
    tbz w23, #11, 6f
    RUN t_catsneaktail
    b 6f
4:  RUN t_catrun
    b 6f
5:  RUN2 t_catsit, t_catsitb
6:  DLERP ED_D4, B
    fmov s9, s0
    DLERP ED_D2, A
    fmov s8, s0
    fcmp s8, #0.0
    b.le 8f
    tbnz w23, #7, 7f
    ROTF head, ZR, s8, -1.2707963
    ROTF head, YR, s8, 1.2707963
    RUN t_catlie
    ROTF tail1, XR, s9, 0.8
    ROTF tail2, XR, s9, -0.4
    b 8f
7:  ROTF head, XR, s8, 0.17453292
    ROTF head, ZR, s8, -1.3089969
    PP 24, tail1                    ; vanilla adds the angle to itself here
    ldr s10, [x24, #F_XR*4]
    ldp s11, s12, [x24, #F_YR*4]
    ROTF tail1, XR, s9, -0.5235988
    ROTF tail1, YR, s9, 0.0
    ROTF tail1, ZR, s9, -0.17453292
    PADD tail1, XR, s10
    PADD tail1, YR, s11
    PADD tail1, ZR, s12
    RUN t_catlieb
8:  DLERP ED_D6, A
    fmov s8, s0
    fcmp s8, #0.0
    b.le 9f
    ROTF head, XR, s8, -0.58177644
9:  PRET
PFN Lrot2_cat                       ; A: lies on top of a sleeper
    DLERP ED_D2, A
    fmov s8, s0
    fcmp s8, #0.0
    b.le 9f
    FK s0, 0.4
    FK s1, 0.15
    FK s2, 0.1
    fmul s0, s0, s8
    fmul s1, s1, s8
    fmul s2, s2, s8
    bl Lmx_move
    MOV32 w9, 0x42B40000
    fmov s0, w9
    fmul s0, s0, s8
    bl Lmx_rz_d
    NOFLAG A, 9f
    FK s0, 0.15
    fmul s0, s0, s8
    movi d1, #0
    movi d2, #0
    bl Lmx_move
9:  PRET

; ---------------------------------------------------------------- equine.rs
; D0 coat, D3 markings, D2 mouth (f32), D4/D5 eats, D6/D7 rears, A swishes its tail, SADDLE, RIDDEN, CHEST
PFN Lpose_horse
    mov w28, #0
    b Lpose_equine
PFN Lpose_donkey
    mov w28, #1
Lpose_equine:
    bl Lbaby
    cset w27, ne                    ; baby
    and w28, w28, w27               ; a baby donkey
    DLERP ED_D4, D
    fmov s8, s0                     ; eating
    DLERP ED_D6, E
    fmov s9, s0                     ; standing
    fmov s0, #1.0
    fsub s10, s0, s9                ; istand
    fmax s1, s8, s9
    fsub s11, s0, s1                ; neither
    VLD s12, XR                     ; head pitch
    VLD s0, SPD
    FK s1, 0.2
    fcmp s0, s1
    b.le 1f
    VLD s0, POS
    FK s1, 0.8
    fmul s0, s0, s1
    MCOS s0, s0
    FK s1, 0.15
    fmul s0, s0, s1
    VLD s1, SPD
    fmadd s12, s0, s1, s12
1:  FK s0, -0.5235988               ; -30 degrees
    cmp w28, #0
    fcsel s12, s0, s12, ne
    VLD s0, AGE
    MSIN s0, s0
    FK s1, 0.05
    fmul s13, s0, s1
    ldr s0, [x19, #ED_D2]
    fmul s0, s0, s13
    fadd s0, s0, s12
    FK s1, 0.5235988
    fadd s0, s0, s1
    fmul s0, s0, s11
    FK s1, 2.1816616
    FK s2, 1.5707964
    cmp w28, #0
    fcsel s1, s2, s1, ne
    fadd s1, s1, s13
    fmadd s0, s1, s8, s0
    FK s1, 0.2617994
    fadd s1, s1, s12
    fmadd s0, s1, s9, s0
    PSET head_parts, XR, s0
    VLD s0, YD
    fmov s2, #20.0
    fneg s1, s2
    bl Lclampd
    fadd s1, s9, s11
    fmul s0, s0, s1
    PSET head_parts, YR, s0
    PP 23, head_parts
    ldp s1, s2, [x23, #F_Y*4]
    fmov s3, #-8.0                  ; reared height, eating height, reared z
    fmov s4, #7.0
    fmov s5, #-4.0
    cbz w27, 2f
    fmov s3, #-2.0
    fmov s4, #2.0
    cbz w28, 2f
    FK s3, -1.2
    FK s5, -3.6
    fsub s3, s3, s1
    fmadd s1, s3, s8, s1
    b 3f
2:  fmul s3, s3, s9                 ; lerp(standing, 0, up), then to the grass
    fsub s4, s4, s3
    fmadd s3, s4, s8, s3
    fadd s1, s1, s3
3:  fsub s5, s5, s2
    fmadd s2, s5, s9, s2
    stp s1, s2, [x23, #F_Y*4]
    PGET s0, body, XR
    fmul s0, s0, s10
    FK s1, -0.7853982
    fmadd s0, s1, s9, s0
    str s0, [x9, #F_XR*4]
    fmov s3, #12.0                  ; front legs
    fmov s4, #4.0
    FK s14, 0.2617994               ; the hind legs' angle
    FK s15, -1.0471976
    cbz w27, 4f
    fmov s3, #4.0
    movi d4, #0
    cbz w28, 4f
    fmov s3, #1.0
    fmov s4, #0.5
    FK s14, 1.0471976
    movi d15, #0
4:  PP 9, left_front_leg
    ldp s0, s1, [x9, #F_Y*4]
    fmsub s0, s3, s9, s0
    fmadd s1, s4, s9, s1
    stp s0, s1, [x9, #F_Y*4]
    PP 9, right_front_leg
    stp s0, s1, [x9, #F_Y*4]
    fmul s14, s14, s9
    VLD s0, POS
    FK s1, 0.6662
    fmul s0, s0, s1
    ldr w9, [x19, #EN_FLAGS]
    FK s1, 0.2
    fmul s1, s1, s0
    tst w9, #EF2_INWATER
    fcsel s0, s1, s0, ne
    FK s1, 3.1415927
    fadd s0, s0, s1
    MCOS s12, s0                    ; leg1
    VLD s0, AGE
    FK s1, 0.6
    fmul s0, s0, s1
    FK s1, 3.1415927
    fadd s0, s0, s1
    MCOS s13, s0                    ; bob
    VLD s0, SPD
    fmul s12, s12, s0
    fmul s12, s12, s10              ; leg1 * speed * istand
    fmov s1, #0.5
    fmul s1, s1, s12
    fsub s2, s14, s1
    PSET left_hind_leg, XR, s2
    fadd s2, s14, s1
    PSET right_hind_leg, XR, s2
    FK s1, 0.8
    fmul s12, s12, s1
    fadd s0, s15, s13
    fmadd s0, s0, s9, s12
    PSET left_front_leg, XR, s0
    fsub s0, s15, s13
    fnmsub s0, s0, s9, s12
    PSET right_front_leg, XR, s0
    cbz w28, 5f
    FK s2, -0.3
    PGET s0, left_hind_leg, Y
    fsub s1, s2, s0
    fmadd s0, s1, s9, s0
    str s0, [x9, #F_Y*4]
    fsub s1, s2, s0
    fmadd s0, s1, s9, s0
    PSET right_hind_leg, Y, s0
5:  VLD s8, SPD                     ; the tail
    fmov s0, #0.75
    fmul s0, s0, s8
    FK s1, 0.5235988
    fadd s0, s0, s1
    cbz w27, 6f
    FK s1, -1.5707964
    FK s2, -0.7853982
    cmp w28, #0
    fcsel s1, s2, s1, ne
    fadd s0, s0, s1
6:  PSET tail, XR, s0
    VLD s1, AS
    fmul s0, s8, s1
    PADD tail, Y, s0
    fadd s0, s0, s0
    PADD tail, Z, s0
    movi d0, #0
    NOFLAG A, 7f
    VLD s0, AGE
    FK s1, 0.7
    fmul s0, s0, s1
    MCOS s0, s0
7:  PSET tail, YR, s0
    DFLAG RIDDEN, 8f
    PHIDE left_saddle_line
    PHIDE right_saddle_line
8:  DFLAG CHEST, 9f
    PHIDE left_chest
    PHIDE right_chest
9:  PRET

; ---------------------------------------------------------------- aquatic.rs
; squid: D2/D3 pitch, D4/D5 roll, D6/D7 tentacles
PFN Lpose_squid
    DLERP ED_D6, A
.irp i, 0, 1, 2, 3, 4, 5, 6, 7
    VLD s0, A
    PSET tentacle\i, XR, s0
.endr
    PRET
PFN Lrot_squid
    fmov s0, #0.5
    fmov s1, #0.25
    bl Lbaby
    fcsel s0, s1, s0, ne
    UP s0
    bl Lturn
    DLERP ED_D2, A
    bl Lmx_rx_d
    DLERP ED_D4, A
    bl Lmx_ry_d
    FK s0, -1.2
    FK s1, -0.6
    bl Lbaby
    fcsel s0, s1, s0, ne
    UP s0
    PRET
.section __TEXT,__const
.p2align 2
t_cod:                              ; A = the amplitude out of water
    O tail_fin, YR, SET, SIN, 0, -0.45, AGE, 0.6, 0, A
    OEND
t_tropical:
    O tail, YR, SET, SIN, 0, -0.45, AGE, 0.6, 0, A
    OEND
t_tadpole:
    O tail, YR, SET, SIN, 0, -0.25, AGE, 0.3, 0, A
    OEND
t_salmon:
    O body_back, YR, SET, SIN, 0, -0.25, AGE, 0.6, 0, A
    OEND
t_salmondry:
    O body_back, YR, SET, SIN, 0, -0.325, AGE, 1.02
    OEND
t_puffer:
    O right_blue_fin, ZR, SET, SIN, -0.2, 0.4, AGE, 0.2
    O left_blue_fin, ZR, SET, SIN, 0.2, -0.4, AGE, 0.2
    O right_fin, ZR, SET, SIN, -0.2, 0.4, AGE, 0.2
    O left_fin, ZR, SET, SIN, 0.2, -0.4, AGE, 0.2
    OEND
t_dolphin:
    O body, XR, ADD, COS, -0.05, -0.05, AGE, 0.3
    O tail, XR, SET, COS, 0, -0.1, AGE, 0.3
    O tail_fin, XR, SET, COS, 0, -0.2, AGE, 0.3
    OEND
.text
; A = 1 in water, 1.5 outside
Lfish_amp:
    ldr w9, [x19, #EN_FLAGS]
    fmov s0, #1.0
    fmov s1, #1.5
    tst w9, #EF2_INWATER
    fcsel s0, s0, s1, ne
    VST s0, A
    ret
.macro FISH name, t
PFN Lpose_\name
    bl Lfish_amp
    RUN \t
    PRET
.endm
    FISH cod, t_cod
    FISH tropical, t_tropical
    FISH tadpole, t_tadpole
PFN Lpose_salmon
    bl Lfish_amp
    ldr w9, [x19, #EN_FLAGS]
    ADR x0, t_salmon
    ADR x1, t_salmondry
    tst w9, #EF2_INWATER
    csel x0, x0, x1, ne
    bl Lops
    PRET
PFN Lpose_puffer
    RUN t_puffer
    PRET
PFN Lpose_dolphin
    RUN t_bodylook
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fcvt s0, d0
    FK s1, 1.0e-7
    fcmp s0, s1
    b.le 9f
    RUN t_dolphin
9:  PRET
PFN Lrot_cod
    FK s13, 0.1
    FK s14, -0.1
    bl Lfish_turn
    PRET
PFN Lrot_fish
    FK s13, 0.2
    movi d14, #0
    bl Lfish_turn
    PRET
PFN Lrot_salmon
    FK s13, 0.2
    movi d14, #0
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #4, 1f
    bl Lturn
    FK s8, 5.59                     ; 1.3 * 4.3 degrees, 1.7 * 0.6
    FK s9, 1.02
    bl Lfish_sway
    PRET
1:  bl Lfish_turn
    PRET
; turn, sway, and on its side out of water. s13, s14: the shift in x and z then
Lfish_turn:
    stp x29, x30, [sp, #-16]!
    bl Lturn
    FK s8, 4.3
    FK s9, 0.6
    bl Lfish_sway
    ldp x29, x30, [sp], #16
    ret
Lfish_sway:
    stp x29, x30, [sp, #-16]!
    VLD s0, AGE
    fmul s0, s0, s9
    MSIN s0, s0
    fmul s0, s0, s8
    bl Lmx_ry_d
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #4, 1f
    fmov s0, s13
    FK s1, 0.1
    fmov s2, s14
    bl Lmx_move
    FK s0, 1.5707964
    bl Lmx_rz
1:  ldp x29, x30, [sp], #16
    ret
PFN Lrot_puffer
    VLD s0, AGE
    FK s1, 0.05
    fmul s0, s0, s1
    MCOS s0, s0
    FK s1, 0.08
    fmul s0, s0, s1
    UP s0
    bl Lturn
    PRET

; ---------------------------------------------------------------- allay.rs
; D4/D5 holds something 0..5, D6/D7 spin 0..15, A dances, B spins
PFN Lpose_allay
    VLD s8, SPD
    VLD s9, AGE
    FK s0, 0.3
    fdiv s10, s8, s0
    fmov s0, #1.0
    fmin s10, s10, s0               ; flying
    fsub s11, s0, s10               ; idle
    DLERP ED_D4, A
    fmov s1, #5.0
    fdiv s12, s0, s1                ; hold
    NOFLAG A, 2f
    DLERP ED_D6, B
    fmov s1, #15.0
    fdiv s13, s0, s1                ; spin
    FK s1, 0.13962634
    fmadd s0, s9, s1, s8
    MCOS s14, s0                    ; dance
    NOFLAG B, 1f
    FK s0, 12.566371
    fmul s0, s0, s13
    PSET root, YR, s0
1:  fmov s0, #1.0
    fsub s0, s0, s13
    fmul s14, s14, s0
    FK s0, 0.27925268
    fmul s0, s0, s14
    PSET root, ZR, s0
    FK s0, 0.5235988
    fmul s0, s0, s14
    PSET head, YR, s0
    FK s0, 0.2443461
    fmul s0, s0, s14
    PSET head, ZR, s0
    b 3f
2:  RUN t_head
3:  VLD s0, POS
    FK s1, 0.34906584
    fmadd s0, s9, s1, s0
    MCOS s0, s0
    FK s1, 0.47123894
    fmadd s13, s0, s1, s8           ; flap
    FK s0, 0.43633232
    fmul s0, s0, s11
    PSET right_wing, XR, s0
    PSET left_wing, XR, s0
    FK s1, 0.7853982
    fsub s0, s13, s1
    PSET right_wing, YR, s0
    fneg s0, s0
    PSET left_wing, YR, s0
    fmul s0, s10, s1
    PSET body, XR, s0
    FK s0, -1.0471976
    FK s1, -0.08726645              ; -1.134464 + pi / 3
    fmadd s0, s1, s10, s0
    fmul s0, s0, s12
    PSET right_arm, XR, s0
    PSET left_arm, XR, s0
    FK s1, 0.15707964
    fmul s14, s9, s1                ; idle bob
    fcvt d0, s14
    bl _cos
    fcvt s0, d0
    fmov s1, #0.25
    fmul s0, s0, s1
    fmul s0, s0, s11
    PADD root, Y, s0
    FK s1, 4.712389
    fadd s0, s14, s1
    MCOS s0, s0
    FK s1, 0.23561946
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s1, s1, s12
    fmul s1, s1, s11
    fmul s0, s0, s1
    FK s1, 0.43633232
    fsub s0, s1, s0
    PSET right_arm, ZR, s0
    fneg s0, s0
    PSET left_arm, ZR, s0
    FK s1, 0.27925268
    fmul s0, s1, s12
    PSET right_arm, YR, s0
    fneg s0, s0
    PSET left_arm, YR, s0
    PRET

; ---------------------------------------------------------------- warden.rs
; D0 tendrils (f32), D1 attacks, D2 sonic boom, D3 digs, D4 emerges, D5 roars, D6 sniffs, D7 heart (f32)
.section __TEXT,__const
.p2align 2
t_warden:                           ; A = min(3 speed, 0.5), B = min(A, 0.35)
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O head, ZR, ADD, SIN, 0, 0.3, POS, 0.8662, 0, A
    O head, XR, ADD, COS, 0, 1.2, POS, 0.8662, 1.5707964, B
    O body, ZR, SET, SIN, 0, 0.1, POS, 0.8662, 0, A
    O body, XR, SET, COS, 0, 1, POS, 0.8662, 0, B
    O left_leg, XR, SET, COS, 0, 1, POS, 0.8662, 0, A
    O right_leg, XR, SET, COS, 0, 1, POS, 0.8662, 3.1415927, A
    O left_arm, XR, SET, COS, 0, -0.8, POS, 0.8662, 0, A
    O right_arm, XR, SET, SIN, 0, -0.8, POS, 0.8662, 0, A
.irp p, left_arm, right_arm
    OK \p, ZR, 0
    OK \p, YR, 0
    OK \p, Z, 1
    OK \p, Y, -13
.endr
    OK left_arm, X, 13
    OK right_arm, X, -13
    O head, ZR, ADD, COS, 0, 0.06, AGE, 0.1
    O head, XR, ADD, SIN, 0, 0.06, AGE, 0.1
    O body, ZR, ADD, SIN, 0, 0.025, AGE, 0.1
    O body, XR, ADD, COS, 0, 0.025, AGE, 0.1
    OEND
.text
PFN Lpose_warden
    VLD s0, SPD
    fmov s1, #3.0
    fmul s0, s0, s1
    fmov s1, #0.5
    fmin s0, s0, s1
    VST s0, A
    FK s1, 0.35
    fmin s0, s0, s1
    VST s0, B
    RUN t_warden
    VLD s0, AGE
    fmov s1, #2.25
    fmul s0, s0, s1
    fcvt d0, s0
    bl _cos
    fcvt s0, d0
    FK s1, 0.31415927
    fmul s0, s0, s1
    ldr s1, [x19, #ED_D0]
    fmul s0, s0, s1
    PSET left_tendril, XR, s0
    fneg s0, s0
    PSET right_tendril, XR, s0
    ANIM "WardenAnimation.WARDEN_ATTACK", ED_D1
    ANIM "WardenAnimation.WARDEN_SONIC_BOOM", ED_D2
    ANIM "WardenAnimation.WARDEN_DIG", ED_D3
    ANIM "WardenAnimation.WARDEN_EMERGE", ED_D4
    ANIM "WardenAnimation.WARDEN_ROAR", ED_D5
    ANIM "WardenAnimation.WARDEN_SNIFF", ED_D6
    PRET

; ---------------------------------------------------------------- ravager.rs
; D1 attack, D2 stunned, D3 roar ticks
.section __TEXT,__const
.p2align 2
t_ravager:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O right_hind_leg, XR, SET, COS, 0, 0.4, POS, 0.6662, 0, SPD
    O left_hind_leg, XR, SET, COS, 0, 0.4, POS, 0.6662, 3.1415927, SPD
    O right_front_leg, XR, SET, COS, 0, 0.4, POS, 0.6662, 3.1415927, SPD
    O left_front_leg, XR, SET, COS, 0, 0.4, POS, 0.6662, 0, SPD
    OEND
.text
; Lticks(w9 ticks) -> s0 = ticks - partial, 0 at the end
Lticks:
    movi d0, #0
    cmp w9, #0
    b.le 1f
    scvtf s0, w9
    VLD s1, PART
    fsub s0, s0, s1
1:  ret
PFN Lpose_ravager
    RUN t_ravager
    PP 23, neck
    ldr s8, [x23, #F_XR*4]
    MSIN s9, s8                     ; sin of the neck's own angle
    ldr w9, [x19, #ED_D1]
    bl Lticks
    fmov s8, s0
    fcmp s8, #0.0
    b.le 3f
    fmov s1, #10.0
    fdiv s0, s8, s1
    frintz s0, s0
    fmsub s0, s0, s1, s8
    fmov s1, #5.0
    fsub s0, s0, s1
    fabs s0, s0
    fmov s1, #2.5
    fsub s0, s0, s1
    fdiv s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    fmul s1, s0, s0
    fmul s0, s0, s1
    fmov s1, #12.0
    fmul s0, s0, s1                 ; head
    fmov s1, #-6.5
    fadd s1, s1, s0
    fmov s2, #-7.0
    fmsub s2, s0, s9, s2
    stp s2, s1, [x23, #F_Y*4]
    fmov s0, #5.0
    fcmp s8, s0
    b.le 1f
    fmov s1, #4.0
    fsub s0, s8, s1
    fdiv s0, s0, s1
    MSIN s0, s0
    FK s1, 1.2566371
    b 2f
1:  FK s1, 0.31415927
    fmul s0, s8, s1
    MSIN s0, s0
    FK s1, 0.15707964
2:  fmul s0, s0, s1
    PSET mouth, XR, s0
    PRET
3:  ldr w9, [x19, #ED_D2]
    bl Lticks
    fmov s8, s0
    fmov s0, #-7.0
    fadd s0, s0, s9
    fmov s1, #5.5
    movi d2, #0
    FK s3, 0.031415927
    fcmp s8, #0.0
    b.le 4f
    FK s2, 0.21991149
    FK s3, 0.15707964
4:  str wzr, [x23, #F_X*4]
    stp s0, s1, [x23, #F_Y*4]
    str s2, [x23, #F_XR*4]
    PSET mouth, XR, s3
    b.le 5f
    fmov s0, #0.25                  ; / 40 * 10
    fmul s0, s0, s8
    fcvt d0, s0
    bl _sin
    fcvt s0, d0
    fmov s1, #3.0
    fmul s0, s0, s1
    str s0, [x23, #F_X*4]
    PRET
5:  ldr w9, [x19, #ED_D3]
    cmp w9, #0
    b.le 9f
    bl Lticks
    fmov s1, #20.0
    fsub s0, s1, s0
    fdiv s0, s0, s1
    FK s1, 0.7853982
    fmul s0, s0, s1
    MSIN s0, s0
    FK s1, 1.5707964
    fmul s0, s0, s1
    PSET mouth, XR, s0
9:  PRET

; ---------------------------------------------------------------- shulker.rs
; D0 colour 0..15, 16 = undyed; D1 the face it sits on; D4/D5 peek 0..1
PFN Lpose_shulker
    DLERP ED_D4, A
    fmov s8, s0
    fmov s1, #0.5
    fadd s9, s0, s1
    FK s1, 3.1415927
    fmul s9, s9, s1
    MSIN s10, s9
    fmov s0, #8.0
    fmov s1, #16.0
    fmadd s11, s10, s0, s1
    FK s1, 3.1415927
    fcmp s9, s1
    b.le 1f
    VLD s0, AGE
    FK s1, 0.1
    fmul s0, s0, s1
    MSIN s0, s0
    FK s1, 0.7
    fmadd s11, s0, s1, s11
1:  PSET lid, Y, s11
    movi d0, #0
    FK s1, 0.3
    fcmp s8, s1
    b.le 2f
    fmov s0, #1.0
    fsub s0, s10, s0
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s1, 0.3926991
    fmul s0, s0, s1
2:  PSET lid, YR, s0
    VLD s0, XR
    PSET head, XR, s0
    VLD s0, YR
    FK s1, 3.1415927
    fsub s0, s0, s1
    PSET head, YR, s0
    PRET
.section __TEXT,__const
.p2align 2
t_faces:                            ; rotX, then rotZ
    .float 0, 0, 3.1415927, 0, 1.5707964, 0
    .float 1.5707964, 3.1415927, 1.5707964, -1.5707964, 1.5707964, 1.5707964
.text
; Shulker.setPos and getRenderPosition (mobs/shulker.rs client_set_pos, render_offset): for six ticks after its block
; changed the model comes from the one it left, ((ticks - partial) / 6)^2 of the way back. Nobody tells: its block is
; compared with the one it was last drawn in, by network id. Called in place of the body turn: the way is in world axes
.set SHU_ID, 0                       ; i32 network id + 1
.set SHU_AGE, 4                      ; when it was last drawn
.set SHU_FROM, 8                     ; EN_AGE at which the slide began
.set SHU_AT, 12                      ; i32[3] its block
.set SHU_LEFT, 24                    ; i32[3] the one it left
.set SHU_SIZE, 40
.zerofill __DATA,__bss,em_slide,256*SHU_SIZE,3
PFN Lrot_shulker
    ldr w9, [x19, #EN_ID]
    cbz w9, 9f                      ; not one of a world
    ldr w10, [x19, #EN_AGE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w23, d0
    fcvtms w24, d1
    fcvtms w25, d2
    ADR x26, em_slide
    and w11, w9, #255
    mov w12, #SHU_SIZE
    umaddl x26, w11, w12, x26
    add w9, w9, #1
    ldp w11, w12, [x26, #SHU_ID]
    ldr w13, [x26, #SHU_FROM]
    ldp w14, w15, [x26, #SHU_AT]
    ldr w16, [x26, #SHU_AT+8]
    sub w17, w10, #6                ; one that began then is over
    cmp w11, w9
    b.ne 1f
    subs w11, w10, w12
    b.lt 1f
    cmp w11, #6                     ; out of sight for longer than a slide takes
    b.gt 1f
    cmp w14, w23
    ccmp w15, w24, #0, eq
    ccmp w16, w25, #0, eq
    b.eq 3f
    cmp w11, #0                     ; it began in the tick after the last picture, or in this one
    cinc w11, w12, ne
    sub w12, w11, w13
    cmp w12, #6
    b.ge 2f
    ldp w12, w0, [x26, #SHU_LEFT]    ; back to the one it still comes from: no new slide
    ldr w1, [x26, #SHU_LEFT+8]
    cmp w12, w23
    ccmp w0, w24, #0, eq
    ccmp w1, w25, #0, eq
    b.eq 3f
2:  stp w14, w15, [x26, #SHU_LEFT]
    str w16, [x26, #SHU_LEFT+8]
    mov w13, w11
    cbnz w10, 3f                    ; setPos does nothing at age 0
1:  mov w13, w17
3:  ldr w11, [x20, #E_FLAGS]
    tst w11, #1<<DF_RIDING          ; a passenger is where its vehicle has it
    csel w13, w17, w13, ne
    stp w9, w10, [x26, #SHU_ID]
    str w13, [x26, #SHU_FROM]
    stp w23, w24, [x26, #SHU_AT]
    str w25, [x26, #SHU_AT+8]
    sub w13, w13, w17               ; ticks left
    cmp w13, #0
    b.le 9f
    VLD s3, PART
    scvtf d4, w13
    fcvt d3, s3
    fsub d4, d4, d3
    fmov d5, #6.0
    fdiv d4, d4, d5
    fmul d4, d4, d4
    fmov d5, #1.0
    fsub d3, d5, d3                 ; and it is not between two places: what Lbegin left out of the last tick
    ldp w12, w0, [x26, #SHU_LEFT]
    ldr w1, [x26, #SHU_LEFT+8]
    sub w12, w12, w23
    sub w0, w0, w24
    sub w1, w1, w25
    ldp d5, d6, [x19, #EN_PREV]
    ldr d7, [x19, #EN_PREV+16]
    fsub d0, d0, d5
    fsub d1, d1, d6
    fsub d2, d2, d7
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    scvtf d5, w12
    scvtf d6, w0
    scvtf d7, w1
    fmadd d0, d5, d4, d0
    fmadd d1, d6, d4, d1
    fmadd d2, d7, d4, d2
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    bl Lmx_move
9:  bl Lturn
    PRET
PFN Lrot2_shulker
    FK s0, 3.1415927
    bl Lmx_ry
    fmov s0, #0.5
    UP s0
    ldr w9, [x19, #ED_D1]
    cmp w9, #5
    mov w10, #5
    csel w9, w9, w10, lo
    ADR x10, t_faces
    add x23, x10, x9, lsl #3
    ldr s0, [x23]
    bl Lmx_rx
    ldr s0, [x23, #4]
    bl Lmx_rz
    fmov s0, #-0.5
    UP s0
    PRET

; ---------------------------------------------------------------- guardian.rs
; D2, D3 eye x and y, D4/D5 tail, D6/D7 spikes 0..1
.section __TEXT,__const
.p2align 2
.macro SPIKE i, x, y, z, x1, y1, z1            ; the last three are a hundredth of the others
    O spike\i, X, SET, LIN, 0, \x, A
    O spike\i, X, ADD, COS, 0, \x1, AGE, 1.5, \i
    O spike\i, Y, SET, LIN, 16, \y, A
    O spike\i, Y, ADD, COS, 0, \y1, AGE, 1.5, \i
    O spike\i, Z, SET, LIN, 0, \z, A
    O spike\i, Z, ADD, COS, 0, \z1, AGE, 1.5, \i
.endm
t_guardian:                         ; A = 1 - withdrawal, B = tail
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    SPIKE 0, 0, -8, 8, 0, -0.08, 0.08
    SPIKE 1, 0, -8, -8, 0, -0.08, -0.08
    SPIKE 2, 8, -8, 0, 0.08, -0.08, 0
    SPIKE 3, -8, -8, 0, -0.08, -0.08, 0
    SPIKE 4, -8, 0, -8, -0.08, 0, -0.08
    SPIKE 5, 8, 0, -8, 0.08, 0, -0.08
    SPIKE 6, 8, 0, 8, 0.08, 0, 0.08
    SPIKE 7, -8, 0, 8, -0.08, 0, 0.08
    SPIKE 8, 0, 8, 8, 0, 0.08, 0.08
    SPIKE 9, 0, 8, -8, 0, 0.08, -0.08
    SPIKE 10, 8, 8, 0, 0.08, 0.08, 0
    SPIKE 11, -8, 8, 0, -0.08, 0.08, 0
    O tail0, YR, SET, SIN, 0, 0.15707964, B
    O tail1, YR, SET, SIN, 0, 0.31415927, B
    O tail2, YR, SET, SIN, 0, 0.47123894, B
    OEND
.text
PFN Lpose_guardian
    DLERP ED_D6, A
    FK s1, 0.55
    fmov s2, #1.0
    fsub s0, s2, s0
    fmsub s0, s0, s1, s2
    VST s0, A
    DLERP ED_D4, B
    RUN t_guardian
    add x9, x19, #ED_D2
    ldp s0, s1, [x9]
    PSET eye, X, s0
    PSET eye, Y, s1
    PRET

; ---------------------------------------------------------------- witch.rs, vex.rs, villager.rs, golem.rs
.section __TEXT,__const
.p2align 2
t_legs2half:                        ; half the stride
    O right_leg, XR, SET, COS, 0, 0.7, POS, 0.6662, 0, SPD
    O left_leg, XR, SET, COS, 0, 0.7, POS, 0.6662, 3.1415927, SPD
    OK right_leg, YR, 0
    OK left_leg, YR, 0
    OEND
t_witch:                            ; A = age * 0.01 * (id mod 10)
    O nose, XR, SET, SIN, 0, 0.07853982, A
    O nose, ZR, SET, COS, 0, 0.043633234, A
    OEND
t_witchholds:
    OK nose, X, 0
    OK nose, Y, 1
    OK nose, Z, -1.5
    OK nose, XR, -0.9
    OEND
t_unhappy:
    O head, ZR, SET, SIN, 0, 0.3, AGE, 0.45
    OK head, XR, 0.4
    OEND
t_vex:                              ; phase of the bob: age * 5.5 degrees
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O right_arm, ZR, SET, COS, 0.62831855, 0.1, AGE, 0.09599311
    O left_arm, ZR, SET, COS, -0.62831855, -0.1, AGE, 0.09599311
    OK body, XR, 0.15707964
    O left_wing, YR, SET, COS, 1.0995574, 0.28274333, AGE, 0.8
    O right_wing, YR, SET, COS, -1.0995574, -0.28274333, AGE, 0.8
    OK left_wing, XR, 0.47123888
    OK left_wing, ZR, -0.47123888
    OK right_wing, XR, 0.47123888
    OK right_wing, ZR, 0.47123888
    OEND
t_vexright:                         ; A = the raised angle
    OK body, XR, 0
    OS right_arm, XR, 1, A
    OK right_arm, YR, 0.2617994
    O right_arm, ZR, SET, COS, -0.47123888, -0.1, AGE, 0.09599311
    OEND
t_vexleft:
    OK body, XR, 0
    OS left_arm, XR, 1, A
    OK left_arm, YR, -0.2617994
    O left_arm, ZR, SET, COS, 0.47123888, 0.1, AGE, 0.09599311
    OEND
.text
PFN Lpose_witch
    RUN t_head
    RUN t_legs2half
    ldr w9, [x19, #EN_ID]
    mov w10, #10
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    scvtf s0, w9
    FK s1, 0.01
    fmul s0, s0, s1
    VLD s1, AGE
    fmul s0, s0, s1
    VST s0, A
    RUN t_witch
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    cbz w9, 9f
    RUN t_witchholds
9:  PRET
PFN Lpose_villager                  ; D3 ticks it shakes its head, D4 lies in a bed
    ldr w9, [x19, #ED_D4]
    cbz w9, 1f
    movi d0, #0
    VST s0, XR
    VST s0, YR
1:
    RUN t_head
    RUN t_legs2half
    ldr w9, [x19, #ED_D3]
    cmp w9, #0
    b.le 9f
    RUN t_unhappy
9:  PRET
PFN Lpose_vex                       ; CHARGED = charges
    RUN t_vex
    NOFLAG CHARGED, 9f
    ldr w23, [x19, #EN_EQUIP+SK_ITEM]
    ldr w24, [x19, #EN_EQUIP+SK_SIZE+SK_ITEM]
    NOFLAG LEFTY, 1f
    mov w9, w23
    mov w23, w24
    mov w24, w9
1:  FK s0, -1.2217305
    FK s1, 3.6651914                ; 7 pi / 6
    orr w9, w23, w24
    cmp w9, #0
    fcsel s0, s0, s1, eq
    VST s0, A
    cset w9, eq
    orr w23, w23, w9
    orr w24, w24, w9
    cbz w23, 2f
    RUN t_vexright
2:  cbz w24, 9f
    RUN t_vexleft
9:  PRET

; Ltri(s0 x, s1 period) -> s0 = (|x % p - p / 2| - p / 4) / (p / 4)
Ltri:
    fdiv s2, s0, s1
    frintz s2, s2
    fmsub s0, s2, s1, s0
    fmov s2, #0.5
    fmul s3, s1, s2
    fsub s0, s0, s3
    fabs s0, s0
    fmul s3, s3, s2
    fsub s0, s0, s3
    fdiv s0, s0, s3
    ret
PFN Lpose_irongolem                 ; D1 attack ticks, D2 offers a flower
    RUN t_head
    VLD s0, POS
    fmov s1, #13.0
    bl Ltri
    fmov s1, #1.5
    fmul s8, s0, s1
    VLD s9, SPD
    fmul s0, s8, s9
    PSET left_leg, XR, s0
    fneg s0, s0
    PSET right_leg, XR, s0
    ldr w9, [x19, #ED_D1]
    bl Lticks
    fcmp s0, #0.0
    b.le 1f
    fmov s1, #10.0
    bl Ltri
    fmov s1, #1.5
    fmov s2, #-2.0
    fmadd s0, s0, s1, s2
    fmov s1, s0
    b 3f
1:  ldr w9, [x19, #ED_D2]
    cmp w9, #0
    b.le 2f
    scvtf s0, w9
    MOV32 w9, 0x428C0000            ; 70
    fmov s1, w9
    bl Ltri
    FK s1, 0.025
    FK s2, -0.8
    fmadd s0, s0, s1, s2
    movi d1, #0
    b 3f
2:  FK s2, -0.2
    fadd s0, s2, s8
    fsub s1, s2, s8
    fmul s0, s0, s9
    fmul s1, s1, s9
3:  PSET right_arm, XR, s0
    PSET left_arm, XR, s1
    PRET
PFN Lrot2_irongolem
    VLD s0, SPD
    FK s1, 0.01
    fcmp s0, s1
    b.lt 9f
    VLD s0, POS
    fmov s1, #6.0
    fadd s0, s0, s1
    fmov s1, #13.0
    bl Ltri
    fmov s1, #6.5
    fmul s0, s0, s1
    bl Lmx_rz_d
9:  PRET

; ---------------------------------------------------------------- illager.rs
; D1 = arms: 0 crossed, 1 attacks, 2 casts a spell, 3 bow, 4 holds a crossbow, 5 loads it, 6 celebrates,
; 7 let hang
.set IP_CROSSED, 0
.set IP_ATTACK, 1
.set IP_SPELL, 2
.set IP_BOW, 3
.set IP_XHOLD, 4
.set IP_XCHARGE, 5
.set IP_CHEER, 6
.set IP_NEUTRAL, 7
.section __TEXT,__const
.p2align 2
t_illager:
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    O right_arm, XR, SET, COS, 0, 1, POS, 0.6662, 3.1415927, SPD
    O left_arm, XR, SET, COS, 0, 1, POS, 0.6662, 0, SPD
.irp p, right_arm, left_arm
    OK \p, YR, 0
    OK \p, ZR, 0
.endr
    O right_leg, XR, SET, COS, 0, 0.7, POS, 0.6662, 0, SPD
    O left_leg, XR, SET, COS, 0, 0.7, POS, 0.6662, 3.1415927, SPD
.irp p, right_leg, left_leg
    OK \p, YR, 0
    OK \p, ZR, 0
.endr
    OEND
t_illagerrides:
    OK right_arm, XR, -0.62831855
    OK left_arm, XR, -0.62831855
    OEND
t_spell:
.irp p, right_arm, left_arm
    OK \p, Z, 0
    OK \p, YR, 0
    O \p, XR, SET, COS, 0, 0.25, AGE, 0.6662
.endr
    OK right_arm, X, -5
    OK left_arm, X, 5
    OK right_arm, ZR, 2.3561945
    OK left_arm, ZR, -2.3561945
    OEND
t_cheer:
    O right_arm, XR, SET, COS, 0, 0.05, AGE, 0.6662
    O left_arm, XR, SET, COS, 0, 0.05, AGE, 0.6662
    OK right_arm, ZR, 2.670354
    OEND
t_ibow:
    O right_arm, YR, SET, LIN, -0.1, 1, YR
    O right_arm, XR, SET, LIN, -1.5707964, 1, XR
    O left_arm, XR, SET, LIN, -0.9424779, 1, XR
    O left_arm, YR, SET, LIN, -0.4, 1, YR
    OK left_arm, ZR, 1.5707964
    OEND
t_ixhold:
    O right_arm, YR, SET, LIN, -0.3, 1, YR
    O left_arm, YR, SET, LIN, 0.6, 1, YR
    O right_arm, XR, SET, LIN, -1.4707963, 1, XR
    O left_arm, XR, SET, LIN, -1.5, 1, XR
    OEND
t_ixcharge:                         ; A = drawn 0..1
    OK right_arm, YR, -0.8
    OK right_arm, XR, -0.97079635
    O left_arm, YR, SET, LIN, 0.4, 0.45, A
    O left_arm, XR, SET, LIN, -0.97079635, -0.6, A
    OEND
.text
PFN Lpose_illusioner
    bl Lillager
    PRET
PFN Lpose_illager
    bl Lillager
    PHIDE hat
    PRET
PFN Lillager
    RUN t_illager
    NOFLAG RIDING, 1f
    RUN t_illagerrides
    RUN t_riding_legs
1:  ldr w23, [x19, #ED_D1]
    cmp w23, #IP_ATTACK
    b.eq 2f
    cmp w23, #IP_SPELL
    b.eq 3f
    cmp w23, #IP_BOW
    b.eq 4f
    cmp w23, #IP_XHOLD
    b.eq 5f
    cmp w23, #IP_XCHARGE
    b.eq 6f
    cmp w23, #IP_CHEER
    b.eq 7f
    b 8f
2:  ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    cbnz w9, 21f
    bl Lswing_ab                    ; empty hands: -pi / 1.5 + 1.2 a - 0.4 b
    VLD s0, A
    VLD s1, B
    FK s2, 1.2
    fmul s2, s2, s0
    FK s3, 0.4
    fmsub s2, s1, s3, s2
    FK s3, -2.0943952
    fadd s2, s2, s3
    VST s2, A
    FK s1, 0.6
    FK s2, 0.1
    fmsub s0, s0, s1, s2
    VST s0, B
    RUN t_melee_arms
    RUN t_bob_right
    RUN t_bob_left
    b 8f
21: bl Lweapon
    b 8f
3:  RUN t_spell
    b 8f
4:  RUN t_ibow
    b 8f
5:  RUN t_ixhold
    b 8f
6:  ldr w9, [x19, #ED_USE]
    scvtf s0, w9
    VLD s1, PART
    fadd s0, s0, s1
    fmov s1, #25.0
    fdiv s0, s0, s1
    movi d1, #0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    VST s0, A
    RUN t_ixcharge
    b 8f
7:  RUN t_spell
    RUN t_cheer
8:  cbz w23, 81f
    PHIDE arms
    PRET
81: PHIDE left_arm
    PHIDE right_arm
    PRET

; ---------------------------------------------------------------- piglin.rs
; D1 = 0 as a player, 1 melee weapon, 2 holds a crossbow, 3 loads it, 4 admires, 5 dances
.section __TEXT,__const
.p2align 2
t_dance:                            ; A = 30 d, B = 10 d, C = 40 d with d = age / 60
    O right_ear, ZR, SET, SIN, 0.5235988, 0.17453292, AGE, 0.5
    O left_ear, ZR, SET, COS, -0.5235988, -0.17453292, AGE, 0.5
    O head, X, ADD, SIN, 0, 1, AGE, 0.16666667
    O head, Y, ADD, SIN, 0.4, 1, AGE, 0.6666667
    O right_arm, ZR, SET, COS, 1.2217305, 0.17453292, AGE, 0.6666667
    O left_arm, ZR, SET, COS, -1.2217305, -0.17453292, AGE, 0.6666667
    O right_arm, Y, ADD, SIN, -0.5, 0.5, AGE, 0.6666667
    O left_arm, Y, ADD, SIN, 0.5, 0.5, AGE, 0.6666667
    O body, Y, ADD, SIN, 0, 0.35, AGE, 0.6666667
    OEND
t_admire:
    OK head, XR, 0.5
    OK head, YR, 0
    OEND
.text
Lears:                              ; PiglinModel.setupAnim
    stp x29, x30, [sp, #-16]!
    VLD s0, AGE
    FK s1, 0.1
    fmul s0, s0, s1
    VLD s1, POS
    fmov s2, #0.5
    fmadd s8, s1, s2, s0            ; f
    FK s9, 0.08
    FK s1, 0.4
    VLD s0, SPD
    fmadd s9, s0, s1, s9            ; amplitude
    FK s10, 0.5235988
    FK s1, 0.08726646
    bl Lbaby
    fcsel s10, s1, s10, ne
    FK s1, 1.2
    fmul s0, s8, s1
    MCOS s0, s0
    fmul s0, s0, s9
    fadd s0, s0, s10
    fneg s0, s0
    PSET left_ear, ZR, s0
    MCOS s0, s8
    fmadd s0, s0, s9, s10
    PSET right_ear, ZR, s0
    ldp x29, x30, [sp], #16
    ret
PFN Lpose_piglin
    str wzr, [x20, #E_HZOMBIE]
    bl Lmob_arms
    ldr w23, [x19, #ED_D1]
    MOV32 w9, 0x41C80000            ; 25
    str w9, [x20, #E_HCHARGE]
    cmp w23, #1
    cset w9, eq
    str w9, [x20, #E_HMELEE]
    bl Lhumanoid
    bl Lears
    ldr w23, [x19, #ED_D1]
    sub w13, w23, #2
    cmp w13, #1
    b.hi 1f
    mov w9, #AP_XHOLD               ; over what the arms do already, their swaying too
    mov w10, #AP_XCHARGE
    csel w23, w10, w9, eq
    ldr w24, [x20, #E_FLAGS]
    ubfx w24, w24, #DF_LEFTY, #1
    eor w24, w24, #1
    bl Lpose_arm
    PRET
1:  ldr w24, [x20, #E_FLAGS]
    and w24, w24, #1<<DF_LEFTY
    PP 25, right_arm
    PP 26, left_arm
    cmp w23, #1
    b.ne 2f
    VLD s0, SW
    fcmp s0, #0.0
    b.ne 9f
    cmp w24, #0
    csel x25, x25, x26, eq
    FK s0, -1.8
    str s0, [x25, #F_XR*4]
    PRET
2:  cmp w23, #4
    b.ne 3f
    RUN t_admire
    fmov s0, #0.5
    fneg s1, s0
    cmp w24, #0
    csel x25, x26, x25, eq
    fcsel s0, s0, s1, eq
    FK s1, -0.9
    stp s1, s0, [x25, #F_XR*4]
    PRET
3:  cmp w23, #5
    b.ne 9f
    RUN t_dance
9:  PRET
PFN Lpose_zpiglin
    bl Lpose_zombie
    bl Lears
    PRET

; hoglin, zoglin: D1 attack ticks left, 10 at the start
.section __TEXT,__const
.p2align 2
t_hoglin:
    O right_ear, ZR, SET, SIN, -0.69813174, -1, POS, 1, 0, SPD
    O left_ear, ZR, SET, SIN, 0.69813174, 1, POS, 1, 0, SPD
    OS head, YR, 1, YR
    O head, XR, SET, LIN, 0.87266463, -1.2217305, A
    O right_front_leg, XR, SET, COS, 0, 1.2, POS, 1, 0, SPD
    O left_front_leg, XR, SET, COS, 0, 1.2, POS, 1, 3.1415927, SPD
    O right_hind_leg, XR, SET, COS, 0, 1.2, POS, 1, 3.1415927, SPD
    O left_hind_leg, XR, SET, COS, 0, 1.2, POS, 1, 0, SPD
    OEND
.text
PFN Lpose_hoglin
    ldr w9, [x19, #ED_D1]
    scvtf s0, w9
    fadd s0, s0, s0
    fmov s1, #10.0
    fsub s0, s1, s0
    fabs s0, s0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s8, s1, s0
    VST s8, A
    RUN t_hoglin
    bl Lbaby
    b.eq 9f
    fmov s0, #2.5
    fmul s0, s0, s8
    PADD head, Y, s0
9:  PRET

; ---------------------------------------------------------------- nether.rs, phantom.rs, wither.rs
.section __TEXT,__const
.p2align 2
.macro ROD n, y, r, freq, phase, turn, angle      ; no sums in .float: the assembler gets them wrong
    O part\n, Y, SET, COS, \y, 1, AGE, \freq, \phase
    O part\n, X, SET, COS, 0, \r, AGE, \turn, \angle
    O part\n, Z, SET, SIN, 0, \r, AGE, \turn, \angle
.endm
t_blaze:
    ROD 0, -2, 9, 0.25, 0, -0.31415927, 0
    ROD 1, -2, 9, 0.25, 0.5, -0.31415927, 1.5707963
    ROD 2, -2, 9, 0.25, 1, -0.31415927, 3.1415927
    ROD 3, -2, 9, 0.25, 1.5, -0.31415927, 4.712389
    ROD 4, 2, 7, 0.25, 2, 0.09424778, 0.78539816
    ROD 5, 2, 7, 0.25, 2.5, 0.09424778, 2.3561945
    ROD 6, 2, 7, 0.25, 3, 0.09424778, 3.9269908
    ROD 7, 2, 7, 0.25, 3.5, 0.09424778, 5.4977871
    ROD 8, 11, 5, 0.5, 6, -0.15707963, 0.47123894
    ROD 9, 11, 5, 0.5, 6.75, -0.15707963, 2.0420353
    ROD 10, 11, 5, 0.5, 7.5, -0.15707963, 3.6128316
    ROD 11, 11, 5, 0.5, 8.25, -0.15707963, 5.1836279
    OS head, XR, 1, XR
    OS head, YR, 1, YR
    OEND
t_ghast:
.irp i, 0, 1, 2, 3, 4, 5, 6, 7, 8
    O tentacle\i, XR, SET, SIN, 0.4, 0.2, AGE, 0.3, \i
.endr
    OEND
t_phantom:                          ; A = the flap's phase
    O left_wing_base, ZR, SET, COS, 0, 0.27925268, A
    O left_wing_tip, ZR, SET, COS, 0, 0.27925268, A
    O right_wing_base, ZR, SET, COS, 0, -0.27925268, A
    O right_wing_tip, ZR, SET, COS, 0, -0.27925268, A
    O tail_base, XR, SET, COS, -0.08726646, -0.08726646, A, 2
    O tail_tip, XR, SET, COS, -0.08726646, -0.08726646, A, 2
    OEND
.text
PFN Lpose_blaze
    RUN t_blaze
    PRET
PFN Lpose_ghast
    RUN t_ghast
    PRET
PFN Lpose_happyghast                ; RIDDEN; a harness is in the chest slot
    fmov s0, #9.0
    FK s1, -0.7854
    NOFLAG RIDDEN, 1f
    fmov s0, #14.0
    movi d1, #0
1:  PP 9, goggles
    str s0, [x9, #F_Y*4]
    str s1, [x9, #F_XR*4]
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_ITEM]
    cbz w9, 2f
    FK s0, 0.9375
    PP 9, body
    stp s0, s0, [x9, #F_XS*4]
    str s0, [x9, #F_ZS*4]
2:  RUN t_ghast
    PRET
PFN Lpose_phantom
    ldr w9, [x19, #EN_ID]
    scvtf s0, w9
    fmov s1, #3.0
    VLD s2, AGE
    fmadd s0, s0, s1, s2
    FK s1, 0.13
    fmul s0, s0, s1
    VST s0, A
    RUN t_phantom
    PRET
PFN Lrot2_phantom
    VLD s0, XD
    bl Lmx_rx_d
    PRET
PFN Lscale_phantom                  ; D0 size
    ldr w9, [x19, #ED_D0]
    scvtf s0, w9
    FK s1, 0.15
    fmov s2, #1.0
    fmadd s0, s0, s1, s2
    bl Lmx_scale
    movi d0, #0
    fmov s1, #1.3125
    mov w9, #0x3E400000             ; 0.1875
    fmov s2, w9
    bl Lmx_move
    PRET
; wither: D1 ticks it is invulnerable, D2, D3 yaw of the right and left head, D4, D5 their pitch, degrees
PFN Lpose_wither
    VLD s8, BODY
    FK s9, 0.017453292
    add x9, x19, #ED_D2
    ldp s0, s1, [x9]
    add x9, x19, #ED_D4
    ldp s10, s11, [x9]
    fsub s0, s0, s8
    fsub s1, s1, s8
    fmul s0, s0, s9
    fmul s1, s1, s9
    PSET right_head, YR, s0
    PSET left_head, YR, s1
    fmul s10, s10, s9
    fmul s11, s11, s9
    PSET right_head, XR, s10
    PSET left_head, XR, s11
    VLD s0, AGE
    FK s1, 0.1
    fmul s0, s0, s1
    MCOS s8, s0
    FK s9, 3.1415927
    FK s0, 0.065
    FK s1, 0.05
    fmadd s0, s8, s1, s0
    fmul s10, s0, s9                ; ribs
    PSET ribcage, XR, s10
    MCOS s11, s10
    MSIN s12, s10
    PP 9, tail
    fmov s0, #-2.0
    fmov s3, #10.0
    FK s1, 6.9
    fmadd s1, s11, s3, s1
    fmov s2, #-0.5
    fmadd s2, s12, s3, s2
    stp s0, s1, [x9]
    str s2, [x9, #8]
    FK s0, 0.265
    FK s1, 0.1
    fmadd s0, s8, s1, s0
    fmul s0, s0, s9
    str s0, [x9, #F_XR*4]
    VLD s0, XR
    PSET center_head, XR, s0
    VLD s0, YR
    PSET center_head, YR, s0
    PRET
PFN Lscale_wither
    ldr w9, [x19, #ED_D1]
    bl Lticks
    MOV32 w9, 0x43DC0000            ; 220 / 0.5
    fmov s1, w9
    fdiv s0, s0, s1
    fmov s1, #2.0
    fsub s0, s1, s0
    bl Lmx_scale
    PRET

; ---------------------------------------------------------------- keyframed species
; camel: D1 sits down, D2 sits, D3 stands up, D4 idles, D5 dashes; D6 dash cooldown ticks
PFN Lpose_camel
    VLD s0, XD
    fmov s1, #-25.0
    MOV32 w9, 0x42340000            ; 45
    fmov s2, w9
    fmax s0, s0, s1
    fmin s0, s0, s2
    fmov s8, s0
    ldr w9, [x19, #ED_D6]
    bl Lticks
    fcmp s0, #0.0
    b.le 1f
    FK s1, 0.8181818                ; 45 / 55
    fmadd s8, s0, s1, s8
1:  fmov s0, s8
    fmov s1, #-25.0
    MOV32 w9, 0x428C0000
    fmov s2, w9
    bl Lclampd
    PSET head, XR, s0
    VLD s0, YD
    fmov s2, #30.0
    fneg s1, s2
    bl Lclampd
    PSET head, YR, s0
    WALKANIM2 "CamelAnimation.CAMEL_WALK", "CamelBabyAnimation.CAMEL_BABY_WALK", 2, 2.5
    ANIM2 "CamelAnimation.CAMEL_SIT", "CamelBabyAnimation.CAMEL_BABY_SIT", ED_D1
    ANIM2 "CamelAnimation.CAMEL_SIT_POSE", "CamelBabyAnimation.CAMEL_BABY_SIT_POSE", ED_D2
    ANIM2 "CamelAnimation.CAMEL_STANDUP", "CamelBabyAnimation.CAMEL_BABY_STANDUP", ED_D3
    ANIM2 "CamelAnimation.CAMEL_IDLE", "CamelBabyAnimation.CAMEL_BABY_IDLE", ED_D4
    ANIM2 "CamelAnimation.CAMEL_DASH", "CamelBabyAnimation.CAMEL_BABY_DASH", ED_D5
    PRET
; breeze: D1 idles, D2 shoots, D3 slides, D4 slides back, D5 inhales, D6 jumps
PFN Lpose_breeze
    ANIM "BreezeAnimation.IDLE", ED_D1
    ANIM "BreezeAnimation.SHOOT", ED_D2
    ANIM "BreezeAnimation.SLIDE", ED_D3
    ANIM "BreezeAnimation.SLIDE_BACK", ED_D4
    ANIM "BreezeAnimation.INHALE", ED_D5
    ANIM "BreezeAnimation.JUMP", ED_D6
    PRET
; sniffer: A searches; D1 digs, D2 long sniff, D3 stands up, D4 happy, D5 sniffs
PFN Lpose_sniffer
    RUN t_head
    NOFLAG A, 1f
    WALKANIM "SnifferAnimation.SNIFFER_SNIFF_SEARCH", 9, 100
    b 2f
1:  WALKANIM "SnifferAnimation.SNIFFER_WALK", 9, 100
2:  ANIM "SnifferAnimation.SNIFFER_DIG", ED_D1
    ANIM "SnifferAnimation.SNIFFER_LONGSNIFF", ED_D2
    ANIM "SnifferAnimation.SNIFFER_STAND_UP", ED_D3
    ANIM "SnifferAnimation.SNIFFER_HAPPY", ED_D4
    ANIM "SnifferAnimation.SNIFFER_SNIFFSNIFF", ED_D5
    PRET
; copper golem: D0 weathering, D1 idles, D2 takes, D3 finds nothing, D4 drops, D5 cannot drop
PFN Lpose_coppergolem
    RUN t_head
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    ldr w10, [x19, #EN_EQUIP+SK_SIZE+SK_ITEM]
    orr w9, w9, w10
    cbz w9, 1f
    WALKANIM "CopperGolemAnimation.COPPER_GOLEM_WALK_ITEM", 2, 2.5
    FK s3, -0.8726646
    FK s4, 0.1134464
    FK s5, 0.064577185
    PP 9, right_arm
    PP 10, left_arm
    ldp s0, s1, [x9, #F_XR*4]
    ldr s2, [x9, #F_ZR*4]
    fneg s6, s4
    fneg s7, s5
    fmin s0, s0, s3
    fmin s1, s1, s6
    fmin s2, s2, s7
    stp s0, s1, [x9, #F_XR*4]
    str s2, [x9, #F_ZR*4]
    ldp s0, s1, [x10, #F_XR*4]
    ldr s2, [x10, #F_ZR*4]
    fmin s0, s0, s3
    fmax s1, s1, s4
    fmax s2, s2, s5
    stp s0, s1, [x10, #F_XR*4]
    str s2, [x10, #F_ZR*4]
    b 2f
1:  WALKANIM "CopperGolemAnimation.COPPER_GOLEM_WALK", 2, 2.5
2:  ANIM "CopperGolemAnimation.COPPER_GOLEM_IDLE", ED_D1
    ANIM "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_NOITEM_GET", ED_D2
    ANIM "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_NOITEM_NOGET", ED_D3
    ANIM "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_ITEM_DROP", ED_D4
    ANIM "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_ITEM_NODROP", ED_D5
    PRET
; nautilus: SADDLE, armour in the chest slot
PFN Lpose_nautilus
    fmov s2, #10.0
    fneg s1, s2
    VLD s0, YD
    bl Lclampd
    PSET body, YR, s0
    fmov s2, #10.0
    fneg s1, s2
    VLD s0, XD
    bl Lclampd
    PSET body, XR, s0
    VLD s2, POS
    VLD s0, AGE
    fmov s1, #5.0
    fdiv s0, s0, s1
    fadd s2, s2, s0
    VLD s3, SPD
    FK s0, 0.2
    fadd s3, s3, s0
    fmov s0, #2.0
    fmov s1, #3.0
    CSTR x0, "NautilusAnimation.SWIMMING"
    bl Lwalk_with
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_ITEM]
    cbz w9, 9f
    PHIDE corals
9:  PRET
; creaking: A = frozen by a look, ANGRY = its eyes glow; D1 attacks, D2 shrugs a hit off, D3 dies
PFN Lpose_creaking
    RUN t_head
    DFLAG A, 1f
    WALKANIM "CreakingAnimation.CREAKING_WALK", 1, 1
1:  ANIM "CreakingAnimation.CREAKING_ATTACK", ED_D1
    ANIM "CreakingAnimation.CREAKING_INVULNERABLE", ED_D2
    ANIM "CreakingAnimation.CREAKING_DEATH", ED_D3
    PRET
; sulfur cube: D1 size, D2 fuse and one (0 = none), D4/D5 squish, the chest slot: what it has swallowed
PFN Lscale_sulfur
    FK s0, 0.999
    bl Lmx_scale
    FK s0, 0.001
    UP s0
    ldr w9, [x19, #ED_D1]
    cmp w9, #1
    csinc w9, w9, wzr, ge
    scvtf s8, w9
    DLERP ED_D4, A
    fmov s1, #1.0
    fmov s2, #0.5
    fmadd s2, s8, s2, s1
    fdiv s0, s0, s2
    movi d3, #0
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    cmp w9, #0
    fcsel s0, s3, s0, gt            ; stiff with something in it
    fadd s0, s0, s1
    fmul s4, s0, s8                 ; size / w
    fdiv s0, s8, s0
    fmov s1, s4
    fmov s2, s0
    bl Lmx_scale3
    ldr w9, [x19, #ED_D2]
    cmp w9, #0
    b.le 1f
    bl Lticks                       ; D2 is the fuse and one: sulfur_cube.rs scale adds one as well
    fmov s1, #1.0
    fmov s2, #10.0
    fcmp s0, s2
    b.pl 1f
    fdiv s0, s0, s2
    fsub s0, s1, s0
    movi d2, #0
    fmax s0, s0, s2
    fmin s0, s0, s1
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s2, 0.3
    fmadd s0, s0, s2, s1
    bl Lmx_scale
1:  bl Lbaby
    b.ne 2f
    fmov s0, #0.5
    bl Lmx_scale
    FK s0, 0.9175
    UP s0
    PRET
2:  FK s0, 1.1775
    UP s0
    PRET

; ================================================================ words of the other owner modules
; passive.s wolf: coat, collar, wet, shaking, begging. The coat's rows are wild, tame, angry
Lin_wolf:
    str x30, [sp, #-16]!
    bl Lin_passive
    ubfx w14, w10, #DF_ANGRY, #1
    lsl w14, w14, #1
    tst w10, #1<<DF_TAME
    csinc w14, w14, wzr, eq
    add w13, w12, w12, lsl #1
    add w13, w13, w14
    str w13, [x20, #E_VAR]
    ldr w14, [x0, #PSV_U+4]
    str w14, [x19, #ED_D3]
    add x9, x0, #PSV_U+12
    ldr x10, [x9]
    str x10, [x19, #ED_D4]
    ldr x10, [x9, #8]
    str x10, [x19, #ED_D6]
    cbz w14, 1f
    LDP2 s0, s1, ED_D4              ; Wolf.getWetShade
    fsub s0, s0, s1
    VLD s2, PART
    fmadd s0, s0, s2, s1
    FK s1, 0.125
    FK s2, 0.75
    fmadd s0, s0, s1, s2
    fmov s1, #1.0
    fmin s0, s0, s1
    MOV32 w9, 0x437F0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtms w9, s0
    orr w9, w9, w9, lsl #8
    orr w9, w9, w9, lsl #8
    orr w9, w9, #0xff000000
    str w9, [x20, #E_COLOR]
1:  ldr x30, [sp], #16
    ret
; passive.s cat: lies, tail, relaxed
Lin_cat:
    str x30, [sp, #-16]!
    bl Lin_passive
    add x9, x0, #PSV_U+8
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    str x10, [x19, #ED_D2]
    str x11, [x19, #ED_D4]
    str x12, [x19, #ED_D6]
    ldr s0, [x19, #ED_D2]           ; it lies as long as it does not get up
    ldr s1, [x19, #ED_D3]
    fcmp s0, #0.0
    b.le 1f
    fcmp s0, s1
    b.lt 1f
    bl Lcat_sleeper
    ldr w9, [x19, #ED_FLAGS]
    orr w9, w9, w0, lsl #DF_A
    str w9, [x19, #ED_FLAGS]
1:  ldr x30, [sp], #16
    ret
; Lcat_sleeper(x0 const EN*) -> w0 1: somebody sleeps where it lies. tame.rs cat_lying_on_sleeper: a sleeper's box and two
; blocks around the cat's. Horizon asks once a tick; here at every draw, but only for a cat that lies
.set CATNEAR, 32
Lcat_sleeper:
    ENTER 64 + CATNEAR*8
    mov x19, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d6, #2.0
    fmov d7, #3.0
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fsub d3, d0, d6
    fsub d4, d1, d6
    fsub d5, d2, d6
    fadd d0, d0, d7
    fadd d1, d1, d7
    fadd d2, d2, d7
    stp d3, d4, [sp]
    stp d5, d0, [sp, #16]
    stp d1, d2, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    cbz x0, 3f
    mov x1, sp
    add x2, sp, #64
    mov w3, #CATNEAR
    bl _ent_in_box
    add x20, sp, #64
    mov w21, w0
1:  subs w21, w21, #1
    b.lt 3f
    ldr x9, [x20], #8
    ldr w10, [x9, #EN_TYPE]
    cmp w10, #1024
    b.hs 1b
    ADR x11, em_species
    ldrb w10, [x11, w10, uxtw]
    cmp w10, #1                     ; the first row: a player
    b.ne 1b
    ldr w10, [x9, #EN_DATA0+36]
    tst w10, #7<<DF_SLEEP
    b.eq 1b
2:  mov w0, #1
    LEAVE
3:  movi d0, #0                     ; the own player is no entity
    bl _view_body
    cbz x0, 9f
    ldr w10, [x0, #EN_DATA0+36]
    tst w10, #7<<DF_SLEEP
    b.eq 9f
    MOV64 x9, 0x3fb99999a0000000    ; half of a sleeper's 0.2
    fmov d7, x9
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fsub d3, d0, d7
    fsub d4, d2, d7
    fadd d0, d0, d7
    fadd d2, d2, d7
    fadd d5, d1, d7
    fadd d5, d5, d7
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d16
    fccmp d3, d19, #0, gt           ; NZCV 0 is "gt": beside it
    b.pl 9f
    fcmp d5, d17
    fccmp d1, d20, #0, gt
    b.pl 9f
    fcmp d2, d18
    fccmp d4, d21, #0, gt
    b.mi 2b
9:  mov w0, #0
    LEAVE
; passive.s rabbit: 99 is the killer rabbit. IDLE_HEAD_TILT lasts 4 s
.set RABBIT_TILT, 80
Lin_rabbit:
    str x30, [sp, #-16]!
    bl Lin_passive
    mov w9, #6
    cmp w12, #99
    csel w9, w9, w12, eq
    str w9, [x20, #E_VAR]
    ldr w9, [x0, #PSV_U+28]         ; the hop's clock: the model starts a tick after it
    ldr w10, [x0, #EN_AGE]
    sub w11, w10, w9
    add w11, w11, #3
    cmp w9, #2
    csel w11, w11, wzr, ge
    str w11, [x19, #ED_D1]
    ldr w9, [x0, #PSV_U+36]         ; the age when it last tilted its head
    sub w10, w10, w9
    add w12, w9, #1
    cmp w11, #0
    ccmp w9, #0, #4, eq
    mov w13, #RABBIT_TILT
    ccmp w10, w13, #2, ne
    csel w12, w12, wzr, lo
    str w12, [x19, #ED_D2]
    ldr x30, [sp], #16
    ret
; passive.s squid: tentacles, pitch and roll
Lin_squid:
    str x30, [sp, #-16]!
    bl Lin_passive
    str wzr, [x20, #E_VAR]
    add x9, x0, #PSV_U+4
    ldr x10, [x9]
    ldr x11, [x9, #8]
    ldr x12, [x9, #16]
    str x10, [x19, #ED_D6]
    str x11, [x19, #ED_D2]
    str x12, [x19, #ED_D4]
    ldr x30, [sp], #16
    ret
; passive.s bat: hangs or flies. Both animations loop, so when they began does not matter
Lin_bat:
    str x30, [sp, #-16]!
    bl Lin_passive
    str wzr, [x20, #E_VAR]
    ldr w9, [x0, #PSV_U]
    cmp w9, #0
    cset w10, eq
    cset w11, ne
    add x9, x19, #ED_D4
    stp w10, w11, [x9]
    lsl w11, w11, #DF_A
    str w11, [x19, #ED_FLAGS]
    ldr x30, [sp], #16
    ret
; passive.s golem: arm swing, poppy
Lin_golem:
    str x30, [sp, #-16]!
    bl Lin_passive
    str wzr, [x20, #E_VAR]
    add x9, x0, #PSV_U
    ldr x9, [x9]
    add x10, x19, #ED_D1
    str x9, [x10]
    ldr x30, [sp], #16
    ret
; villager: passive.s has no word for the profession, so its owner puts the biome type into P_VAR, the
; profession into P_VAR2 and the level into P_COLOR; all 0 is a plains villager without work
Lin_villager:
    str x30, [sp, #-16]!
    bl Lin_passive
    str wzr, [x20, #E_VAR]
    str w14, [x19, #ED_D1]
    str w13, [x19, #ED_D2]
    ldr w9, [x0, #PSV_U+8]          ; villager.s P_SHAKE
    str w9, [x19, #ED_D3]
    ADR x9, _em_villager_fn
    ldr x9, [x9]
    cbz x9, 1f
    str x0, [sp, #8]
    blr x9
    str w0, [x19, #ED_D4]
    str s0, [x19, #ED_D5]
    ldr x0, [sp, #8]
1:  ldr x30, [sp], #16
    ret
; a villager in its bed (villager.rs sleep_pose, render.rs base_transform_at): D4 the way the bed faces, 1 north 2 south
; 3 west 4 east 5 not known, D5 its eyes when it stands
PFN Lrot_villager
    ldr w24, [x19, #ED_D4]
    cbnz w24, 1f
    MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s9
    bl Lmx_ry_d
    PRET
1:  cmp w24, #5
    b.hs 2f
    ldr s3, [x19, #ED_D5]
    FK s1, 0.1
    fsub s3, s3, s1
    ADR x9, Lbedturn
    sub w10, w24, #1
    mov w11, #12
    umaddl x9, w10, w11, x9
    ldp s0, s2, [x9]
    ldr s9, [x9, #8]
    fnmul s0, s0, s3
    fnmul s2, s2, s3
    movi d1, #0
    bl Lmx_move
2:  ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.gt 9f
    fmov s0, s9
    bl Lmx_ry_d
    MOV32 w9, 0x42B40000            ; 90
    fmov s0, w9
    bl Lmx_rz_d
    MOV32 w9, 0x43870000            ; 270
    fmov s0, w9
    bl Lmx_ry_d
9:  PRET
.section __TEXT,__const
.p2align 2
Lbedturn: .float 0, -1, 270,  0, 1, 90,  -1, 0, 0,  1, 0, 180   ; x, z towards the pillow, degrees
.globl _em_villager_fn
.zerofill __DATA,__common,_em_villager_fn,8,3   ; vilbrain.s: fn(EN*) -> w0 as D4, s0 as D5, or 0
.text
; passive.s horse: rearing and grazing are counters there, here on or off
Lin_horse:
    str x30, [sp, #-16]!
    bl Lin_passive
    str wzr, [x19, #ED_D2]
    fmov s0, #1.0
    movi d1, #0
    ldr w9, [x0, #PSV_U+12]
    cmp w9, #0
    fcsel s2, s0, s1, ne
    str s2, [x19, #ED_D4]
    str s2, [x19, #ED_D5]
    ldr w9, [x0, #PSV_U+4]
    cmp w9, #0
    fcsel s2, s0, s1, gt
    str s2, [x19, #ED_D6]
    str s2, [x19, #ED_D7]
    ldr w9, [x0, #PSV_U+32]         ; tail
    stp x9, x0, [sp, #-16]!
    bl _mount_draw                  ; saddle, rider, and how far it is up or down
    ldp x9, x16, [sp], #16
    ldr w10, [x19, #ED_FLAGS]
    bfi w10, w0, #DF_SADDLE, #1
    ubfx w11, w0, #1, #1
    bfi w10, w11, #DF_RIDDEN, #1
    cbz x1, 1f
    ldp s0, s1, [x1]
    str s0, [x19, #ED_D6]
    str s1, [x19, #ED_D7]
    ldp s0, s1, [x1, #8]
    str s0, [x19, #ED_D4]
    str s1, [x19, #ED_D5]
    ldr s0, [x1, #16]
    str s0, [x19, #ED_D2]
1:  mov x0, x16
    orr w11, w10, #1<<DF_A
    cmp w9, #0
    csel w10, w11, w10, gt
    str w10, [x19, #ED_FLAGS]
    ldr x30, [sp], #16
    ret
; hostile.s illagers: AbstractIllager.getArmPose
Lin_illager:
    str x30, [sp, #-16]!
    bl Lin_hostile
    ldr w9, [x0, #EN_DATA0+8]
    ldr w11, [x0, #EN_FLAGS]
    ldr w12, [x0, #EN_EQUIP+SK_ITEM]
    ldr w13, [x0, #EN_EQUIP+SK_COUNT]
    cmp w13, #0
    csel w12, w12, wzr, gt
    ldr w13, [x20, #E_CROSSBOW]
    mov w14, #IP_CROSSED
    ldr x10, [x20, #E_SP]           ; a pillager lets its arms hang
    ldr x10, [x10, #SP_VARS]
    ADR x17, v_pillager
    cmp x10, x17
    mov w16, #IP_NEUTRAL
    csel w14, w16, w14, eq
    tst w11, #EF2_AGGRESSIVE
    mov w16, #IP_ATTACK
    csel w14, w16, w14, ne
    cmp x10, x17
    b.ne 1f
    ldr w10, [x0, #EN_EQUIP+SK_SIZE+SK_COUNT]
    ldr w11, [x0, #EN_EQUIP+SK_SIZE+SK_ITEM]
    cmp w10, #0
    csel w11, w11, wzr, gt
    cmp w12, w13                    ; illager.rs holding_crossbow: in either hand
    ccmp w11, w13, #4, ne
    mov w16, #IP_XHOLD
    csel w14, w16, w14, eq
1:
    tst w9, #512                    ; HDF_CHARGING
    mov w16, #IP_XCHARGE
    csel w14, w16, w14, ne
    tst w9, #1<<25                  ; a vindicator that is not angry cheers: AbstractIllager.getArmPose
    mov w16, #IP_CHEER
    csel w16, w16, w14, ne
    cmp w14, #IP_CROSSED
    csel w14, w16, w14, eq
    str w14, [x19, #ED_D1]
    ldr x30, [sp], #16
    ret
; hostile.s phantom, silverfish, blaze, witch, ...: only the bits count
Lin_bits:
    str x30, [sp, #-16]!
    bl Lin_hostile
    str xzr, [x19, #ED_D0]
    str xzr, [x19, #ED_D2]
    str xzr, [x19, #ED_D4]
    ldr x30, [sp], #16
    ret
; Things the client eases by itself, kept here for 256 entities by network id. EA_*: part1.s
.zerofill __DATA,__bss,em_ease,256*EA_SIZE,4
; Lease(x0 EN*) -> x9 its entry, w10 ticks since it was last drawn, below 0 for a new one or a long gap
Lease:
    ldr w11, [x0, #EN_ID]
    ldr w12, [x0, #EN_AGE]
    ADR x9, em_ease
    and w10, w11, #255
    add x9, x9, x10, lsl #5
    add w11, w11, #1
    ldp w13, w14, [x9]
    stp w11, w12, [x9]
    sub w10, w12, w14
    cmp w13, w11
    ccmp w10, #0, #8, eq
    mov w13, #40
    ccmp w10, w13, #0, ge
    csinv w10, w10, wzr, le
    ret
; hostile.s drowned: HDF_SWIM eased by 0.09 a tick (mobs.rs SwimAnimation.tick)
Lin_drowned:
    str x30, [sp, #-16]!
    bl Lin_undead
    ldr w16, [x0, #EN_DATA0+8]
    ubfx w16, w16, #13, #1
    bl Lease
    scvtf s2, w16
    FK s3, 0.09
    fmov s4, #1.0
    movi d5, #0
    cmp w16, #0
    fneg s6, s3
    fcsel s3, s3, s6, ne
    tbz w10, #31, 1f
    stp s2, s2, [x9, #EA_V]
1:  ldp s0, s1, [x9, #EA_V]
2:  subs w10, w10, #1
    b.lt 3f
    fmov s1, s0
    fadd s0, s0, s3
    fmin s0, s0, s4
    fmax s0, s0, s5
    b 2b
3:  stp s0, s1, [x9, #EA_V]
    VLD s2, PART
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    str s0, [x19, #ED_D4]
    ldr x30, [sp], #16
    ret
; hostile.s guardian: HDF_MOVING, HDF_CHARGED. Tail and spikes as guardian.rs tail_and_spikes, the eye as
; look_at with the camera (also while the beam is on: its target is not in the entity). Out of water the
; spikes jump at random from the age instead of the mob's own random
Lin_guardian:
    stp x30, x0, [sp, #-32]!
    bl Lin_bits
    ldr w16, [x0, #EN_DATA0+8]
    tst w16, #1<<18
    cset w16, ne                    ; swims
    ldr w17, [x0, #EN_FLAGS]
    bl Lease
    add x11, x9, #EA_V              ; tail, spikes, each now and before, speed
    fmov s7, #1.0
    tbz w10, #31, 1f
    scvtf s1, w16
    fsub s1, s7, s1
    fmov s2, #0.125
    stp wzr, wzr, [x11]
    stp s1, s1, [x11, #8]
    str s2, [x11, #16]
    mov w10, #0
1:  tst w17, #EF2_INWATER
    cset w17, ne
    ldp s0, s1, [x11]
    ldp s2, s3, [x11, #8]
    ldr s4, [x11, #16]
    ldr w14, [x0, #EN_AGE]
2:  subs w10, w10, #1
    b.lt 6f
    fmov s1, s0
    fmov s3, s2
    cbnz w17, 3f
    fmov s4, #2.0
    fadd s0, s0, s4
    MOV32 w12, 0x9E3779B1
    add w13, w14, w10
    mul w12, w12, w13
    lsr w12, w12, #8
    ucvtf s2, w12, #24
    b 2b
3:  cbz w16, 5f
    fmov s5, #0.5
    fcmp s4, s5
    b.lt 4f
    fsub s5, s5, s4
    ADR x12, t_guard
    ldr s6, [x12]                   ; 0.1
    fmadd s4, s5, s6, s4
    b 41f
4:  fmov s4, #4.0
41: fadd s0, s0, s4
    fmov s5, #0.25
    fmsub s2, s2, s5, s2
    b 2b
5:  fmov s5, #0.125
    fsub s5, s5, s4
    ADR x12, t_guard
    ldp s6, s16, [x12, #4]          ; 0.2, 0.06
    fmadd s4, s5, s6, s4
    fadd s0, s0, s4
    fsub s5, s7, s2
    fmadd s2, s5, s16, s2
    b 2b
6:  stp s0, s1, [x11]
    stp s2, s3, [x11, #8]
    str s4, [x11, #16]
    add x9, x19, #ED_D4
    stp s0, s1, [x9]
    stp s2, s3, [x9, #8]
    ldr x9, [x20, #E_FP]
    ldr d0, [x9, #FP_CAMY]
    ldr d1, [x0, #EN_POS+8]
    ldr s2, [x0, #EN_HEIGHT]        ; the eyes are halfway up
    fmov s3, #0.5
    fmul s2, s2, s3
    fcvt d2, s2
    fadd d1, d1, d2
    fcmp d0, d1
    movi d2, #0
    fcsel s0, s2, s7, gt
    str s0, [x19, #ED_D3]
    ldr s0, [x0, #EN_HEADYAW]
    FK s1, 0.017453292
    fmul s0, s0, s1
    str s0, [sp, #16]
    MSIN s0, s0
    str s0, [sp, #20]
    ldr s0, [sp, #16]
    MCOS s0, s0
    str s0, [sp, #24]
    ldr x0, [sp, #8]
    ldr s0, [x0, #EN_PITCH]
    FK s1, 0.017453292
    fmul s0, s0, s1
    MCOS s0, s0
    ldp s1, s2, [sp, #20]
    fnmul s1, s1, s0                ; view
    fmul s2, s2, s0
    ldr x0, [sp, #8]
    ldr x9, [x20, #E_FP]
    ldr d3, [x0, #EN_POS]
    ldr d4, [x9, #FP_CAMX]
    fsub d3, d3, d4
    ldr d5, [x0, #EN_POS+16]
    ldr d4, [x9, #FP_CAMZ]
    fsub d5, d5, d4
    fmul d4, d3, d3
    fmadd d4, d5, d5, d4
    fsqrt d4, d4
    fcmp d4, #0.0
    b.eq 7f
    fdiv d3, d3, d4
    fdiv d5, d5, d4
    fcvt s3, d3
    fcvt s5, d5
    fmul s0, s1, s5                 ; view . (dz, -dx)
    fmsub s0, s2, s3, s0
    fabs s1, s0
    fsqrt s1, s1
    fadd s1, s1, s1
    fneg s2, s1
    fcmp s0, #0.0
    fcsel s1, s2, s1, lt
    str s1, [x19, #ED_D2]
7:  ldr x30, [sp], #32
    ret
.section __TEXT,__const
.p2align 2
t_guard: .float 0.1, 0.2, 0.06
.text
; hostile.s ghast: its mouth is open
Lin_ghast:
    str x30, [sp, #-16]!
    bl Lin_bits
    ldr w9, [x0, #EN_DATA0+8]
    and w9, w9, #1
    str w9, [x20, #E_VAR]
    ldr x30, [sp], #16
    ret
; hostile.s phantom: the size
Lin_phantom:
    str x30, [sp, #-16]!
    bl Lin_hostile
    str xzr, [x19, #ED_D4]
    str wzr, [x20, #E_VAR]
    ldr x30, [sp], #16
    ret
; hostile.s piglins, hoglins: D1 the arms or the attack
; piglins and hoglins outside the Nether shake while they turn (render.rs shaking); 1048576 = immune
Lin_zombifies:
    ldr w9, [x0, #EN_DATA0]
    ldr w11, [x0, #EN_DATA0+8]
    ldr w10, [x19, #ED_FLAGS]
    cmp w9, #0
    cset w9, gt
    bic w9, w9, w11, lsr #20
    orr w10, w10, w9, lsl #DF_SHAKING
    str w10, [x19, #ED_FLAGS]
    ret
Lin_piglin:
    str x30, [sp, #-16]!
    bl Lin_bits
    bl Lin_zombifies
    ldr w9, [x0, #EN_DATA0+8]
    ldr w11, [x0, #EN_FLAGS]
    ldr w12, [x0, #EN_EQUIP+SK_ITEM]
    ldr w13, [x20, #E_CROSSBOW]
    mov w14, #5                     ; piglin/arm_pose.rs: it dances, then admires what its off hand holds
    tbnz w9, #24, 5f
    ldr w15, [x0, #EN_EQUIP+SK_SIZE+SK_COUNT]
    cmp w15, #0
    b.le 11f
    stp x0, x9, [sp, #-48]!
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    ldr w1, [x0, #EN_EQUIP+SK_SIZE+SK_ITEM]
    ADR x9, em_loved
    ldr w0, [x9]
    bl _tag_has
    mov w15, w0
    ldr x13, [sp, #32]
    ldp x11, x12, [sp, #16]
    ldp x0, x9, [sp], #48
    mov w14, #4
    cbnz w15, 5f
11: mov w14, #0                     ; then angry with a tool, loading, a loaded crossbow
    tbz w11, #10, 2f                ; EF2_AGGRESSIVE
    ADR x15, em_tool
    mov w16, #N_TOOLS
1:  ldr w17, [x15], #4
    cmp w17, w12
    b.eq 4f
    subs w16, w16, #1
    b.ne 1b
2:  mov w14, #3
    tbnz w9, #9, 5f
    mov w14, #0
    add x15, x0, #EN_EQUIP          ; what it holds as its weapon: the off hand's only with nothing in the main one
    ldr w9, [x15, #SK_COUNT]
    add x16, x15, #SK_SIZE
    cmp w9, #0
    csel x15, x15, x16, gt
    ldr w12, [x15, #SK_ITEM]
    ldr w9, [x15, #SK_COUNT]
    cmp w9, #0
    ccmp w12, w13, #0, gt
    b.ne 5f
    str x0, [sp, #8]
    mov x0, x15
    bl Lcharged
    lsl w14, w0, #1
    ldr x0, [sp, #8]
    b 5f
4:  mov w14, #1
5:  str w14, [x19, #ED_D1]
    ldr x30, [sp], #16
    ret
Lin_hoglin:
    str x30, [sp, #-16]!
    bl Lin_bits
    bl Lin_zombifies
    ldr w9, [x0, #EN_DATA0+12]
    str w9, [x19, #ED_D1]
    ldr x30, [sp], #16
    ret
; hostile.s zombie villager: type 296, profession + 1 at 292, level 284; HD_A, the cure, shakes it
Lin_zvillager:
    str x30, [sp, #-16]!
    bl Lin_undead
    ldr w9, [x0, #EN_DATA0+16]
    ldr w10, [x0, #EN_DATA0+12]
    ldr w11, [x0, #EN_DATA0+4]
    sub w10, w10, #1
    bic w10, w10, w10, asr #31      ; not set yet: none
    str w9, [x19, #ED_D0]
    str w10, [x19, #ED_D1]
    str w11, [x19, #ED_D2]
    str wzr, [x20, #E_VAR]
    ldr x30, [sp], #16
    ret
; variant rows of species that keep their state in the flags
Lin_bee:                            ; angry, nectar
    ldr w9, [x0, #ED_FLAGS]
    ubfx w10, w9, #DF_A, #1
    ubfx w9, w9, #DF_ANGRY, #1
    orr w9, w10, w9, lsl #1
    str w9, [x20, #E_VAR]
    ret
Lin_fox:                            ; D0 red or snow, B asleep
    ldr w9, [x0, #ED_FLAGS]
    ubfx w10, w9, #DF_B, #1
    ldr w9, [x0, #ED_D0]
    and w9, w9, #1
    orr w9, w10, w9, lsl #1
    str w9, [x20, #E_VAR]
    ret
Lin_shaky:                          ; strider: cold, vex: charging, wither: below
    ldr w9, [x0, #ED_FLAGS]
    mov w10, #1<<DF_SHAKING|1<<DF_CHARGED
    tst w9, w10
    cset w9, ne
    str w9, [x20, #E_VAR]
    ret
Lin_wither:                         ; invulnerable, blinking at the end (WitherBossRenderer.getTextureLocation)
    ldr w9, [x0, #ED_D1]
    mov w10, #0
    cmp w9, #0
    b.le 1f
    cmp w9, #80
    cset w10, gt
    b.gt 1f
    mov w11, #5
    udiv w9, w9, w11
    and w9, w9, #1
    eor w10, w9, #1
1:  str w10, [x20, #E_VAR]
    ret
; hostile.s keeps its flags where the shot belongs and the shot in the last word; remote.s writes the ED words
Lin_breeze:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOTE
    b.ne 1f
    ldr w9, [x0, #EN_DATA0+28]
    str w9, [x19, #ED_D2]
1:  ret
Lin_first:                          ; the first word is no variant
    str wzr, [x20, #E_VAR]
    ret
; tropical fish: shape and pattern in D0 and D3
; tame llama, mooshroom, frog, parrot, axolotl, copper golem: D0 is the row

; ================================================================ things in hands and on backs
; Lat_part(w0 PN_*) -> E_MX at that part of the body just drawn; w0 0 when the model lacks it
Lat_part:
    ldr x9, [x20, #E_MAP]
    ldrb w9, [x9, w0, uxtw]
    cmp w9, #MAX_PARTS
    b.eq 8f
    ADR x0, em_pm
    add x0, x0, x9, lsl #6
    str x30, [sp, #-16]!
    bl Lmx_pop
    mov w0, #1
    ldr x30, [sp], #16
    ret
8:  mov w0, #0
    ret
; Lat_base: E_MX back at the body
Lat_base:
    add x0, x20, #E_BASE
    b Lmx_pop
; branch when the main hand is empty
.macro NOMAIN to
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    cbz w9, \to
    ldr w9, [x19, #EN_EQUIP+SK_COUNT]
    cmp w9, #0
    b.le \to
.endm
; Lheld(w1 display): the main hand's item at E_MX
Lheld:
    stp x29, x30, [sp, #-16]!
    str x1, [sp, #-16]!
    ADR x0, em_hmx                  ; for _entm_hand_at
    bl Lmx_push
    ldr x1, [sp], #16
    add x0, x19, #EN_EQUIP
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
    ldp x29, x30, [sp], #16
    ret
; w1 = third person display of the main arm
.macro MAINDISP
    ldr w9, [x20, #E_FLAGS]
    ubfx w9, w9, #DF_LEFTY, #1
    mov w1, #CTX_RIGHT
    sub w1, w1, w9
.endm
; CrossedArmsItemLayer, w23 = display
PFN Lcrossed
    mov w0, #PN_arms
    bl Lat_part
    cbz w0, 9f
    SPIN x, 0.75
    FK s0, 1.07
    bl Lmx_scale
    MOVE 0, 0.13, -0.34
    SPIN x, 3.1415927
    mov w1, w23
    bl Lheld
    bl Lat_base
9:  PRET
; CustomHeadLayer: runs before the layers, for SF1_HEAD species.
; w23 = 1 for villagers, whose head item sits higher
.set CTX_HEAD, 4
PFN Lhead_item
    add x24, x19, #EN_EQUIP+5*SK_SIZE
    bl Lhead_worn
    cbz w0, 9f
    mov w0, #PN_head
    bl Lat_part
    cbz w0, 9f
    bl Lhead_at
    bl Lat_base
9:  PRET
; Lhead_worn(x24 SK*) -> w0 1 if it is something, and no helmet: those are armour
Lhead_worn:
    mov w0, #0
    ldr w9, [x24, #SK_ITEM]
    ldr w10, [x24, #SK_COUNT]
    cbz w9, 9f
    cmp w10, #0
    b.le 9f
    ADR x10, em_armor+12            ; helmets are armour
    mov w11, #N_MATS
1:  ldr w12, [x10], #16
    cmp w12, w9
    b.eq 9f
    subs w11, w11, #1
    b.ne 1b
    mov w0, #1
9:  ret
; Lskull(w0 layers in em_il) -> w0 1: a skull, or a player's head: not drawn with its item transform
Lskull:
    cbz w0, 9f
    ADR x9, em_il
    ldr w10, [x9, #IL_KIND]
    ldr x0, [x9, #IL_SPECIAL]
    cmp w10, #2
    b.ne 8f
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    CSTR x1, "head"
    bl _strcmp
    cbz w0, 1f
    ldr x0, [sp, #16]
    CSTR x1, "player_head"
    bl _strcmp
1:  cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #32
9:  ret
8:  mov w0, #0
    ret
; Lhead_at(x24 SK*, w23 0 most, 1 villagers, 2 a sulfur cube): that at the head's place in E_MX
Lhead_at:
    ENTER
    mov x0, x24
    mov w1, #CTX_HEAD
    bl Litem_layers
    mov w25, w0
    cbz w0, 8f
    ADR x26, em_il
    bl Lskull
    cbz w0, 2f
    FK s1, -0.07421875
    movi d0, #0
    cmp w23, #1
    fcsel s1, s1, s0, eq
    fmov s2, #0.625
    cmp w23, #2
    fcsel s1, s2, s1, eq
    movi d2, #0
    bl Lmx_move
    FK s0, 1.1875
    bl Lmx_scale
    mov x0, x26
    ldr w1, [x20, #E_PLAIN]
    bl Lspecial
    b 8f
2:  movi d0, #0
    fmov s1, #-0.25
    FK s2, -0.3671875
    cmp w23, #1
    fcsel s1, s2, s1, eq
    movi d2, #0
    bl Lmx_move
    SPIN y, 3.1415927
    FK s0, 0.625
    fneg s1, s0
    fmov s2, s1
    bl Lmx_scale3
    mov w0, w25
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
8:  LEAVE
; the block model with its corner at -0.5, turned over as MushroomCowMushroomLayer does. w0 state
Lflipped:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #1.0
    bl Lmx_scale3
    ldr x0, [sp, #16]
    ldr w1, [x20, #E_LIGHT]
    bl Lcentred
    ldp x29, x30, [sp], #32
    ret
; Lcentred(w0 state, w1 light): a block around E_MX
Lcentred:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    fmov s0, #-0.5
    fmov s1, #-0.5
    fmov s2, #-0.5
    bl Lmx_move
    ldp x0, x1, [sp, #16]
    bl Lblock_front
    ldp x29, x30, [sp], #32
    ret

; ================================================================ body equipment
; the item in the chest slot of a mob that wears a body item (horse, wolf, llama, nautilus, happy ghast)
.set BI_HORSE, 1
.set BI_WOLF, 2
.set BI_LLAMA, 3
.set BI_NAUTILUS, 4
.set BI_HARNESS, 5
.section __DATA,__const
.p2align 3
.macro BODYITEM name, tex, group
    QS "minecraft:\name"
    QS "equipment/\tex"
    .quad \group
.endm
t_bodyitems:
    BODYITEM leather_horse_armor, "horse_body/leather", BI_HORSE    ; first: it has an overlay
.irp m, copper, iron, diamond, netherite
    BODYITEM \m\()_horse_armor, "horse_body/\m", BI_HORSE
    BODYITEM \m\()_nautilus_armor, "nautilus_body/\m", BI_NAUTILUS
.endr
    BODYITEM golden_horse_armor, "horse_body/gold", BI_HORSE
    BODYITEM golden_nautilus_armor, "nautilus_body/gold", BI_NAUTILUS
    BODYITEM wolf_armor, "wolf_body/armadillo_scute", BI_WOLF
.irp c, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    BODYITEM \c\()_carpet, "llama_body/\c", BI_LLAMA
    BODYITEM \c\()_harness, "happy_ghast_body/\c\()_harness", BI_HARNESS
.endr
t_bodyitems_end:
.text
.set N_BODYITEMS, 44
.zerofill __DATA,__bss,em_bodyid,N_BODYITEMS*4,4
; Lbody_item(w0 group) -> x0 texture or 0, w1 row
Lbody_item:
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_ITEM]
    ldr w10, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    cbz w9, 8f
    cmp w10, #0
    b.le 8f
    ADR x10, em_bodyid
    ADR x11, t_bodyitems
    mov w1, #0
1:  ldr w12, [x10, w1, uxtw #2]
    cmp w12, w9
    b.eq 2f
    add w1, w1, #1
    add x11, x11, #24
    cmp w1, #N_BODYITEMS
    b.lo 1b
8:  mov x0, #0
    ret
2:  ldr x12, [x11, #16]
    cmp w12, w0
    b.ne 8b
    ldr x0, [x11, #8]
    ret
; Lbody_worn(x0 model, w1 group): that equipment on that model
Lbody_worn:
    stp x29, x30, [sp, #-48]!
    str x0, [sp, #16]
    mov w0, w1
    bl Lbody_item
    cbz x0, 9f
    str x1, [sp, #24]
    str x0, [sp, #32]
    add x0, x19, #EN_EQUIP+4*SK_SIZE
    bl Ldyed
    str w0, [sp, #28]
    ldr x1, [sp, #32]
    mov w2, #-1
    ldr w9, [sp, #24]
    cbnz w9, 1f
    MOV32 w2, 0xFF4065A0            ; undyed leather
    cmp w0, #0
    csel w2, w0, w2, ne
1:  ldr x0, [sp, #16]
    mov w3, #LF_WORN|LF_ALWAYS
    bl Llayer_seen
    ldp w9, w2, [sp, #24]
    cbz w9, 2f
    ADR x11, t_bodyitems
    mov w12, #24
    umaddl x11, w9, w12, x11
    ldr x11, [x11, #16]
    cmp x11, #BI_WOLF
    b.ne 9f
    cbz w2, 9f                      ; armor_tint: that layer shows only when it is dyed
    ldr x0, [sp, #16]
    CSTR x1, "equipment/wolf_body/armadillo_scute_overlay"
    mov w3, #LF_WORN|LF_ALWAYS
    bl Llayer_seen
    b 9f
2:
    ldr x0, [sp, #16]
    CSTR x1, "equipment/horse_body/leather_overlay"
    mov w2, #-1
    mov w3, #LF_WORN|LF_ALWAYS
    bl Llayer_seen
9:  ldp x29, x30, [sp], #48
    ret
; the body's own model with another texture
.macro BODYLAYER tex, colour=0xFFFFFFFF, flags=0
    ldr x0, [x20, #E_BODYM]
    CSTR x1, "\tex"
    MOV32 w2, \colour
    mov w3, #\flags
    bl Llayer_seen
.endm

; ================================================================ layers of the other species
; WolfArmorLayer, WolfCollarLayer
PFN Llayers_wolf
    NOFLAG TAME, 9f
    bl Lbaby
    b.ne 1f
    CSTR x0, "wolf_armor#main"
    mov w1, #BI_WOLF
    bl Lbody_worn
    mov w0, #BI_WOLF                ; Crackiness.WOLF_ARMOR: what is left of its 64
    bl Lbody_item
    cbz x0, 1f
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_DAMAGE]
    mov w10, #64
    sub w9, w10, w9
    scvtf s0, w9
    scvtf s1, w10
    fdiv s0, s0, s1
    CSTR x1, "wolf/wolf_armor_crackiness_high"
    FK s1, 0.32
    fcmp s0, s1
    b.lt 2f
    CSTR x1, "wolf/wolf_armor_crackiness_medium"
    FK s1, 0.69
    fcmp s0, s1
    b.lt 2f
    CSTR x1, "wolf/wolf_armor_crackiness_low"
    FK s1, 0.95
    fcmp s0, s1
    b.ge 1f
2:  CSTR x0, "wolf_armor#main"
    mov w2, #-1
    mov w3, #LF_WORN|LF_ALWAYS
    bl Llayer_seen
1:  ldr w0, [x19, #ED_D1]
    bl Ldye
    mov w2, w0
    bl Lbaby
    CSTR x1, "wolf/wolf_collar"
    CSTR x3, "wolf/wolf_collar_baby"
    csel x1, x3, x1, ne
    ldr x0, [x20, #E_BODYM]
    mov w3, #0
    bl Llayer_seen
9:  PRET
PFN Llayers_cat
    NOFLAG TAME, 9f
    ldr w0, [x19, #ED_D1]
    bl Ldye
    mov w2, w0
    bl Lbaby
    CSTR x0, "cat#collar"
    CSTR x1, "cat/cat_collar"
    CSTR x3, "cat_baby#collar"
    CSTR x4, "cat/cat_collar_baby"
    csel x0, x3, x0, ne
    csel x1, x4, x1, ne
    mov w3, #0
    bl Llayer_seen
9:  PRET
.section __DATA,__const
.p2align 3
t_marks:
    QS "horse/horse_markings_white"
    QS "horse/horse_markings_whitefield"
    QS "horse/horse_markings_whitedots"
    QS "horse/horse_markings_blackdots"
    QS "horse/horse_markings_white_baby"
    QS "horse/horse_markings_whitefield_baby"
    QS "horse/horse_markings_whitedots_baby"
    QS "horse/horse_markings_blackdots_baby"
.text
; HorseMarkingLayer: D3 0 = none
PFN Llayers_horse
    ldr w9, [x19, #ED_D3]
    sub w9, w9, #1
    cmp w9, #4
    b.hs 1f
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #7, #1
    add w9, w9, w10, lsl #2
    ADR x10, t_marks
    ldr x1, [x10, w9, uxtw #3]
    ldr x0, [x20, #E_BODYM]
    mov w2, #-1
    mov w3, #0
    bl Llayer_seen
1:  bl Lbaby
    b.ne 9f
    NOFLAG SADDLE, 2f
    LAYER "horse#saddle", "equipment/horse_saddle/saddle", 0xFFFFFFFF, LF_ALWAYS
2:  CSTR x0, "horse_armor#main"
    mov w1, #BI_HORSE
    bl Lbody_worn
9:  PRET
.macro SADDLED name, armour=0
PFN Llayers_\name
    bl Lbaby
    b.ne 9f
    NOFLAG SADDLE, 2f
    LAYER "\name#saddle", "equipment/\name\()_saddle/saddle", 0xFFFFFFFF, LF_ALWAYS
2:
  .if \armour
    CSTR x0, "undead_horse_armor#main"
    mov w1, #BI_HORSE
    bl Lbody_worn
  .endif
9:  PRET
.endm
    SADDLED donkey
    SADDLED mule
    SADDLED skeleton_horse, 1
    SADDLED zombie_horse, 1
    SADDLED strider
    SADDLED camel
    SADDLED camel_husk
PFN Llayers_llama
    bl Lbaby
    b.ne 9f
    CSTR x0, "llama#decor"
    mov w1, #BI_LLAMA
    bl Lbody_worn
9:  PRET
PFN Llayers_trader
    bl Lbaby
    b.ne 2f
    mov w0, #BI_LLAMA
    bl Lbody_item
    cbz x0, 1f
    CSTR x0, "llama#decor"
    mov w1, #BI_LLAMA
    bl Lbody_worn
    PRET
1:  LAYER "llama#decor", "equipment/llama_body/trader_llama", 0xFFFFFFFF, LF_WORN|LF_ALWAYS
    PRET
2:  LAYER "llama_baby#decor", "equipment/llama_body/trader_llama_baby", 0xFFFFFFFF, LF_WORN|LF_ALWAYS
    PRET
PFN Llayers_nautilus
    bl Lbaby
    b.ne 9f
    CSTR x0, "nautilus_armor#main"
    mov w1, #BI_NAUTILUS
    bl Lbody_worn
    NOFLAG SADDLE, 9f
    LAYER "nautilus#saddle", "equipment/nautilus_saddle/saddle", 0xFFFFFFFF, LF_ALWAYS
9:  PRET
; SimpleEquipmentLayer, RopesLayer (render.rs S::HappyGhast): A = holds a quad lead, as a server says it
PFN Llayers_happyghast
    bl Lbaby
    b.ne 1f
    CSTR x0, "happy_ghast_harness#main"
    mov w1, #BI_HARNESS
    bl Lbody_worn
1:  mov w0, #BI_HARNESS
    bl Lbody_item
    cbz x0, 9f
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #13, 2f
    bl Lholds_quad
    cbz w0, 9f
2:  bl Lbaby
    b.ne 3f
    LAYER "happy_ghast_ropes#main", "ghast/happy_ghast_ropes", 0xFFFFFFFF, 0
    PRET
3:  LAYER "happy_ghast_baby_ropes#main", "ghast/happy_ghast_ropes", 0xFFFFFFFF, 0
9:  PRET
; MushroomCowMushroomLayer: on the back twice, on the head once
PFN Llayers_mooshroom
    bl Lbaby
    b.ne 9f
    ldr w9, [x20, #E_SHOWN]
    cbz w9, 9f
    ldr w9, [x20, #E_VAR]
    ldr w23, [x20, #E_MUSHROOMS]
    ldr w24, [x20, #E_MUSHROOMS+4]
    cmp w9, #0
    csel w23, w23, w24, eq
    MOVE 0.2, -0.35, 0.5
    SPIN y, -0.83775804
    mov w0, w23
    bl Lflipped
    bl Lat_base
    MOVE 0.2, -0.35, 0.5
    SPIN y, 0.7330383
    MOVE 0.1, 0, -0.6
    SPIN y, -0.83775804
    mov w0, w23
    bl Lflipped
    mov w0, #PN_head
    bl Lat_part
    cbz w0, 8f
    MOVE 0, -0.7, -0.2
    SPIN y, -1.3613569
    mov w0, w23
    bl Lflipped
8:  bl Lat_base
9:  PRET
; SnowGolemHeadLayer
PFN Llayers_snowgolem
    DFLAG SHEARED, 9f
    ldr w9, [x20, #E_SHOWN]
    cbz w9, 9f
    mov w0, #PN_head
    bl Lat_part
    cbz w0, 9f
    MOVE 0, -0.34375, 0
    SPIN y, 3.1415927
    FK s0, 0.625
    fneg s1, s0
    fmov s2, s1
    bl Lmx_scale3
    ldr w0, [x20, #E_PUMPKIN]
    ldr w1, [x20, #E_LIGHT]
    bl Lcentred
    bl Lat_base
9:  PRET
; IronGolemCrackinessLayer, IronGolemFlowerLayer
PFN Llayers_irongolem
    ldr w9, [x19, #ED_D2]
    cmp w9, #0
    b.le 1f
    mov w0, #PN_right_arm
    bl Lat_part
    cbz w0, 1f
    MOVE -0.6875, 1.5625, -0.4375
    fmov s0, #0.5
    bl Lmx_scale
    SPIN x, -1.5707964
    ldr w0, [x20, #E_POPPY]
    ldr w1, [x20, #E_PLAIN]         ; NO_OVERLAY: never red
    bl Lcentred
    bl Lat_base
1:  LDP2 s0, s1, EN_HEALTH
    fcmp s1, #0.0
    b.le 9f
    fdiv s0, s0, s1
    fmov s1, #0.25
    fcmp s0, s1
    b.lt 2f
    fmov s1, #0.5
    fcmp s0, s1
    b.lt 3f
    fmov s1, #0.75
    fcmp s0, s1
    b.lt 4f
    PRET
2:  BODYLAYER "iron_golem/iron_golem_crackiness_high"
    PRET
3:  BODYLAYER "iron_golem/iron_golem_crackiness_medium"
    PRET
4:  BODYLAYER "iron_golem/iron_golem_crackiness_low"
9:  PRET
PFN Llayers_breeze
    ldr w23, [x20, #E_COUNT]
    LAYER "breeze#wind", "breeze/breeze_wind", 0xFFFFFFFF, LF_ALWAYS
    CSTR x0, "breeze/breeze_wind"
    bl Ltexture
    mov w1, w23
    ldr s0, [x20, #V_AGE*4]
    FK s1, 0.02
    fmul s0, s0, s1
    bl Lscroll
    EYES "breeze#eyes", "breeze/breeze_eyes"
    PRET
PFN Llayers_phantom
    EYES "phantom#main", "phantom/phantom_eyes"
    PRET
PFN Llayers_creaking
    NOFLAG ANGRY, 9f
    EYES "creaking#eyes", "creaking/creaking_eyes"
9:  PRET
.section __DATA,__const
.p2align 3
t_coppereyes:
    QS "copper_golem/copper_golem_eyes"
    QS "copper_golem/copper_golem_eyes_exposed"
    QS "copper_golem/copper_golem_eyes_weathered"
    QS "copper_golem/copper_golem_eyes_oxidized"
.text
PFN Llayers_coppergolem
    bl Lantenna
    ldr w9, [x20, #E_VAR]
    ADR x10, t_coppereyes
    ldr x1, [x10, w9, uxtw #3]
    ldr x0, [x20, #E_BODYM]
    mov w2, #-1
    mov w3, #LF_BRIGHT
    bl Llayer_seen
    PRET
; WitherArmorLayer below half health
PFN Llayers_wither
    LDP2 s0, s1, EN_HEALTH
    fcmp s1, #0.0
    b.le 9f
    fmov s2, #0.5
    fmul s1, s1, s2
    fcmp s0, s1
    b.hi 9f
    ldr s0, [x20, #V_AGE*4]
    FK s1, 0.02
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_cos
    fmov s1, #3.0
    fmul s0, s0, s1
    CSTR x0, "wither#armor"
    CSTR x1, "wither/wither_armor"
    bl Lswirl
9:  PRET
; WardenEmissiveLayer: five, with their own alpha
.macro GLOW model, tex
    CSTR x0, "\model"
    CSTR x1, "\tex"
    bl Lglow
.endm
Lglow:                              ; s8 alpha
    movi d0, #0
    fmov s1, #1.0
    fmax s8, s8, s0
    fmin s8, s8, s1
    MOV32 w9, 0x437F0000
    fmov s0, w9
    fmul s0, s0, s8
    fcvtms w9, s0
    cbz w9, 1f
    mov w2, #0xffffff
    orr w2, w2, w9, lsl #24
    mov w3, #LF_BRIGHT
    b Llayer_seen
1:  ret
PFN Llayers_warden
    fmov s8, #1.0
    GLOW "warden#bioluminescent", "warden/warden_bioluminescent_layer"
    VLD s0, AGE
    FK s1, 0.045
    fmul s9, s0, s1
    MCOS s8, s9
    fmov s0, #0.25
    fmul s8, s8, s0
    GLOW "warden#pulsating_spots", "warden/warden_pulsating_spots_1"
    FK s0, 3.1415927
    fadd s0, s9, s0
    MCOS s8, s0
    fmov s0, #0.25
    fmul s8, s8, s0
    GLOW "warden#pulsating_spots", "warden/warden_pulsating_spots_2"
    ldr s8, [x19, #ED_D0]
    GLOW "warden#tendrils", "warden/warden"
    ldr s8, [x19, #ED_D7]
    GLOW "warden#heart", "warden/warden_heart"
    PRET
; TropicalFishPatternLayer: D2 dye, D3 pattern
.section __DATA,__const
.p2align 3
t_fishpattern:
.irp a, a, b
.irp n, 1, 2, 3, 4, 5, 6
    QS "fish/tropical_\a\()_pattern_\n"
.endr
.endr
.text
PFN Llayers_tropical
    ldr w0, [x19, #ED_D2]
    bl Ldye
    mov w2, w0
    ldr w9, [x19, #ED_D3]
    mov w10, #5
    cmp w9, w10
    csel w9, w9, w10, lo
    ldr w11, [x20, #E_VAR]
    mov w10, #6
    madd w9, w11, w10, w9
    ADR x10, t_fishpattern
    ldr x1, [x10, w9, uxtw #3]
    CSTR x0, "tropical_fish_small#pattern"
    CSTR x3, "tropical_fish_large#pattern"
    cmp w11, #0
    csel x0, x0, x3, eq
    mov w3, #0
    bl Llayer_seen
    PRET
Lin_tropical:                       ; the base dye tints the body
    str x30, [sp, #-16]!
    ldr w0, [x0, #ED_D1]
    bl Ldye
    str w0, [x20, #E_COLOR]
    ldr x30, [sp], #16
    ret
; VillagerProfessionLayer: D0 type, D1 profession, D2 level
.section __DATA,__const
.p2align 3
.macro PEOPLE dir
.irp t, plains, desert, jungle, savanna, snow, swamp, taiga
    QS "\dir/type/\t"
.endr
.irp t, plains, desert, jungle, savanna, snow, swamp, taiga
    QS "\dir/baby/\t"
.endr
    .quad 0
.irp t, armorer, butcher, cartographer, cleric, farmer, fisherman, fletcher, leatherworker, librarian, mason, nitwit, shepherd, toolsmith, weaponsmith
    QS "\dir/profession/\t"
.endr
.irp t, stone, iron, gold, emerald, diamond
    QS "\dir/profession_level/\t"
.endr
.endm
.set VT_BABY, 7*8
.set VT_JOB, 14*8
.set VT_LEVEL, 29*8
.set VT_SIZE, 34*8
t_people:
    PEOPLE villager
    PEOPLE zombie_villager
.text
.set JOB_NITWIT, 11
PFN Lvillager_layers                ; x23 table
    ldr w9, [x19, #ED_D0]
    mov w10, #7
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    bl Lbaby_keep
    add x10, x23, #VT_BABY
    csel x10, x10, x23, ne
    cset w24, ne
    ldr x1, [x10, w9, uxtw #3]
    ldr x0, [x20, #E_BODYM]
    mov w2, #-1
    mov w3, #0
    bl Llayer_seen
    cbnz w24, 9f
    ldr w25, [x19, #ED_D1]
    sub w9, w25, #1
    cmp w9, #14
    b.hs 9f
    add x10, x23, #VT_JOB
    ldr x1, [x10, w25, uxtw #3]
    ldr x0, [x20, #E_BODYM]
    mov w2, #-1
    mov w3, #0
    bl Llayer_seen
    cmp w25, #JOB_NITWIT
    b.eq 9f
    ldr w9, [x19, #ED_D2]
    mov w10, #1
    cmp w9, #1
    csel w9, w9, w10, gt
    sub w9, w9, #1
    mov w10, #4
    cmp w9, w10
    csel w9, w9, w10, lo
    add x10, x23, #VT_LEVEL
    ldr x1, [x10, w9, uxtw #3]
    ldr x0, [x20, #E_BODYM]
    mov w2, #-1
    mov w3, #0
    bl Llayer_seen
9:  PRET
Lbaby_keep:                         ; Lbaby without touching w9
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    ret
PFN Llayers_villager
    bl Lvillager_hold
    ADR x23, t_people
    bl Lvillager_layers
    PRET
PFN Llayers_zvillager
    ADR x23, t_people+VT_SIZE
    bl Lvillager_layers
    PRET
PFN Lvillager_hold
    NOMAIN 9f
    MAINDISP
    mov w23, w1
    bl Lcrossed
9:  PRET
; WitchItemLayer: a potion in front of the nose, anything else in the crossed arms
PFN Llayers_witch
    NOMAIN 9f
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    ldr w10, [x20, #E_POTION]
    mov w23, #CTX_GROUND
    cmp w9, w10
    b.eq 1f
    bl Lcrossed
    PRET
1:  mov w0, #PN_nose
    bl Lat_part
    cbz w0, 9f
    MOVE 0.0625, 0.25, 0
    SPIN z, 3.1415927
    SPIN x, 2.443461
    SPIN z, 0.17453292
    SPIN x, 3.1415927
    mov w1, #CTX_GROUND
    bl Lheld
    bl Lat_base
9:  PRET
; ItemInHandLayer of the illagers: not with crossed arms
PFN Llayers_illager
    ldr w9, [x19, #ED_D1]
    cbz w9, 9f
    bl Lhands
9:  PRET
; FoxHeldItemLayer. Its place is the head's pivot, not its matrix
PFN Llayers_fox
    NOMAIN 9f
    ldrb w9, [x21, #PN_head]
    add x9, x9, x9, lsl #1
    add x9, x22, x9, lsl #4
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    mov w9, #0x3D800000             ; 1/16
    fmov s3, w9
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    bl Lmx_move
    bl Lbaby
    b.eq 1f
    fmov s0, #0.75
    bl Lmx_scale
1:  ldr s0, [x19, #ED_D4]
    bl Lmx_rz
    VLD s0, YR
    bl Lmx_ry
    VLD s0, XR
    bl Lmx_rx
    ldr w23, [x20, #E_FLAGS]
    ubfx w23, w23, #DF_B, #1
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    orr w9, w23, w9, lsl #1
    ADR x10, t_foxitem
    mov w11, #12
    umaddl x9, w9, w11, x10
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    bl Lmx_move
    SPIN x, 1.5707964
    cbz w23, 2f
    SPIN z, 1.5707964
2:  mov w1, #CTX_GROUND
    bl Lheld
    bl Lat_base
9:  PRET
.section __TEXT,__const
.p2align 2
t_foxitem:                          ; + 1 asleep, + 2 baby
    .float 0.06, 0.27, -0.5, 0.46, 0.26, 0.22, 0.06, 0.26, -0.5, 0.4, 0.26, 0.15
.text
; DolphinCarryingItemLayer
PFN Llayers_dolphin
    NOMAIN 9f
    VLD s3, XD
    fabs s4, s3
    MOV32 w9, 0x42700000            ; 60
    fmov s5, w9
    fdiv s4, s4, s5
    fmov s5, #1.0
    fmov s6, #0.5
    fcmp s3, #0.0
    b.ge 1f
    fmsub s1, s4, s6, s5
    fneg s2, s1
    b 2f
1:  FK s6, 0.8
    fmadd s1, s4, s6, s5
    FK s6, 0.2
    fmul s2, s4, s6
    fsub s2, s2, s5
2:  movi d0, #0
    bl Lmx_move
    mov w1, #CTX_GROUND
    bl Lheld
    bl Lat_base
9:  PRET
; PandaHoldsItemLayer: SITTING, C = eats, ANGRY = scared
PFN Llayers_panda
    NOMAIN 9f
    NOFLAG SITTING, 9f
    DFLAG ANGRY, 9f
    FK s8, 1.4
    FK s9, -0.6
    NOFLAG C, 1f
    VLD s0, AGE
    FK s1, 0.6
    fmul s0, s0, s1
    MSIN s0, s0
    FK s1, 0.2
    fmsub s9, s0, s1, s9
    fsub s9, s9, s1
    FK s1, 0.09
    fmsub s8, s0, s1, s8
1:  FK s0, 0.1
    fmov s1, s8
    fmov s2, s9
    bl Lmx_move
    mov w1, #CTX_GROUND
    bl Lheld
    bl Lat_base
9:  PRET
; AllayModel.translateToHand, both hands
PFN Llayers_allay
    mov w23, #0
1:  add x24, x19, #EN_EQUIP
    add x24, x24, x23, lsl #5
    ldr w9, [x24, #SK_ITEM]
    ldr w10, [x24, #SK_COUNT]
    cbz w9, 8f
    cmp w10, #0
    b.le 8f
    mov w0, #PN_body
    bl Lat_part
    cbz w0, 8f
    MOVE 0, 0.0625, 0.1875
    ldrb w9, [x21, #PN_right_arm]
    add x9, x9, x9, lsl #1
    add x9, x22, x9, lsl #4
    ldr s0, [x9, #F_XR*4]
    bl Lmx_rx
    FK s0, 0.7
    bl Lmx_scale
    MOVE 0.0625, 0, 0
    SPIN x, -1.5707964
    SPIN y, 3.1415927
    ldr w9, [x20, #E_FLAGS]
    ubfx w9, w9, #DF_LEFTY, #1
    eor w25, w9, w23
    mov w9, #0x3D800000
    fmov s0, w9
    fneg s1, s0
    cmp w25, #0
    fcsel s0, s0, s1, eq
    fmov s1, #0.125
    FK s2, -0.625
    bl Lmx_move
    ADR x0, em_hmx                  ; for _entm_hand_at
    add x0, x0, x23, lsl #6
    bl Lmx_push
    mov x0, x24
    mov w1, #CTX_RIGHT
    sub w1, w1, w25
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
8:  add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    bl Lat_base
    PRET
; SP_HAND functions: w0 = left
PFN Lhand_vex
    mov w23, w0
    FK s0, 0.55
    bl Lmx_scale
    FK s0, 0.046875
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s0, s1, eq
    FK s1, -0.15625
    FK s2, 0.078125
    bl Lmx_move
    PRET
PFN Lhand_copper                    ; D6 0 = idle, else busy with a chest
    mov w23, w0
    ldr w9, [x19, #ED_D6]
    cbnz w9, 1f
    FK s0, -1.5707964
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s0, s1, eq
    bl Lmx_ry
    MOVE 0, 0, 0.125
    PRET
1:  FK s0, 0.55
    bl Lmx_scale
    MOVE -0.125, 0.3125, -0.1875
    PRET
PFN Llayers_frostbite
    bl Lbaby
    b.ne 9f
    LAYER "frostbite#outer", "zombie/frostbite_outer_layer", 0xFFFFFFFF, 0
9:  PRET

; ================================================================ boats and minecarts
; s0 = clamp((sin(s0) + 1) / 2) between s8 and s9
Lrow_lerp:
    stp x29, x30, [sp, #-16]!
    bl _sinf
    fmov s1, #1.0
    fmov s2, #0.5
    fadd s0, s0, s1
    fmul s0, s0, s2
    movi d3, #0
    fmax s0, s0, s3
    fmin s0, s0, s1
    fsub s1, s9, s8
    fmadd s0, s0, s1, s8
    ldp x29, x30, [sp], #16
    ret
; boat: D0 hurt ticks, D1 hurt direction, D4 damage (f32), D5, D6 left and right paddle time (f32),
; A, B: the left, right paddle is rowed. boats/mod.rs boat_geometry
PFN Lpose_boat
    mov w23, #0
1:  LDP2 s10, s11, ED_D5
    cmp w23, #0
    fcsel s10, s10, s11, eq
    ldr w9, [x20, #E_FLAGS]
    add w10, w23, #DF_A
    lsr w9, w9, w10
    tst w9, #1
    fmov s0, #1.0                   ; Boat.getRowingTime
    VLD s1, PART
    fsub s0, s0, s1
    FK s1, 0.3926991                ; pi / 8
    fmsub s10, s0, s1, s10
    movi d0, #0
    fcsel s10, s10, s0, ne
    FK s8, -1.0471976
    FK s9, -0.2617994
    fneg s0, s10
    bl Lrow_lerp
    fmov s12, s0
    FK s8, -0.7853982
    FK s9, 0.7853982
    fmov s0, #1.0
    fsub s0, s0, s10
    bl Lrow_lerp
    ldrb w9, [x21, #PN_left_paddle]
    ldrb w10, [x21, #PN_right_paddle]
    FK s1, 3.1415927
    fsub s1, s1, s0
    cmp w23, #0
    csel w9, w9, w10, eq
    fcsel s0, s0, s1, eq
    add x9, x9, x9, lsl #1
    add x9, x22, x9, lsl #4
    str s12, [x9, #F_XR*4]
    str s0, [x9, #F_YR*4]
    add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    PRET
; Lhurt_tilt: rotX(sin(hurt) hurt damage / 10 dir) with D0, D1, D4
Lhurt_tilt:
    stp x29, x30, [sp, #-32]!
    str d8, [sp, #16]
    ldr w9, [x19, #ED_D0]
    scvtf s8, w9
    VLD s1, PART
    fsub s8, s8, s1
    fcmp s8, #0.0
    b.le 1f
    fmov s0, s8
    bl _sinf
    fmul s0, s0, s8
    ldr s1, [x19, #ED_D4]
    VLD s2, PART
    fsub s1, s1, s2
    movi d2, #0
    fmax s1, s1, s2
    fmul s0, s0, s1
    fmov s1, #10.0
    fdiv s0, s0, s1
    ldr w9, [x19, #ED_D1]
    scvtf s1, w9
    fmul s0, s0, s1
    bl Lmx_rx_d
1:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lflip:                              ; scale(-1, -1, 1)
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #1.0
    b Lmx_scale3
; x0, x1 = model and texture of the species' only row
Lrow:
    ldr x9, [x20, #E_SP]
    ldr x9, [x9, #SP_VARS]
    ldr x0, [x9]
    ldr x1, [x9, #16]
    ret
PFN Lobj_raft
    MOVE 0, 0.375, 0
    ldr s0, [x19, #EN_PYAW]
    ldr s1, [x19, #EN_YAW]
    fsub s1, s1, s0
    VLD s2, PART
    fmadd s1, s1, s2, s0
    MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s1
    bl Lmx_ry_d
    bl Lhurt_tilt
    bl Lflip
    SPIN y, 1.5707964
    bl Lrow
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_boat
    bl Lobj
    PRET
PFN Lobj_boat
    bl Lobj_raft
    bl Lpatch
    PRET
; minecart: D0 hurt ticks, D1 direction, D4 damage (f32), D2 display state (0 = the type's own),
; D3 display offset (0 = the type's own), D5 fuse + 1 (0 = not lit). Yaw and pitch: the owner puts the
; rail's direction into EN_YAW and EN_PITCH. minecarts.rs cart_geometry
.section __DATA,__const
.p2align 3
t_carts:                            ; type, display state, offset
.macro CART name, state, off
    QS "minecraft:\name"
    QS "\state"
    .quad \off
.endm
    CART chest_minecart, "minecraft:chest[facing=north]", 8
    CART hopper_minecart, "minecraft:hopper", 1
    CART furnace_minecart, "minecraft:furnace[facing=north,lit=false]", 6
    CART tnt_minecart, "minecraft:tnt", 6
    CART command_block_minecart, "minecraft:command_block", 6
    CART spawner_minecart, "minecraft:spawner", 6
    .quad 0
.text
; Lstate_id(x0 literal) -> w0 state id or -1, remembered. Litem_id likewise for items
Lstate_id:
    adrp x10, _st_find@PAGE
    add x10, x10, _st_find@PAGEOFF
    b 1f
Litem_id:
    adrp x10, _item_find@PAGE
    add x10, x10, _item_find@PAGEOFF
1:  stp x29, x30, [sp, #-48]!
    str x10, [sp, #32]
    mov x9, x0
    bl Lcache
    ldr x0, [x10, #8]
    b.eq 2f
    stp x9, x10, [sp, #16]
    mov x0, x9
    ldr x11, [sp, #32]
    blr x11
    ldp x9, x10, [sp, #16]
    mov w0, w0
    stp x9, x0, [x10]
2:  ldp x29, x30, [sp], #48
    ret
PFN Lobj_cart
    ; on a rail it lies as the rail does (vehicle.s)
    sub sp, sp, #32
    mov x0, x19
    VLD s0, PART
    mov x1, sp
    bl _veh_cart_pose
    str w0, [sp, #12]
    stp s0, s1, [sp, #16]
    cbz w0, 11f
    ldp s0, s1, [sp]
    ldr s2, [sp, #8]
    bl Lmx_move
11: MOVE 0, 0.375, 0
    ldr w0, [sp, #12]
    cbz w0, 12f
    MOV32 w9, 0x43340000
    fmov s1, w9
    ldr s0, [sp, #16]
    fsub s0, s1, s0
    bl Lmx_ry_d
    ldr s0, [sp, #20]
    fneg s0, s0
    b 13f
12: ldr s0, [x19, #EN_PYAW]
    ldr s1, [x19, #EN_YAW]
    bl Lrot_lerp
    MOV32 w9, 0x43340000
    fmov s1, w9
    fsub s0, s1, s0
    bl Lmx_ry_d
    VLD s0, XD
    fneg s0, s0
13: add sp, sp, #32
    bl Lmx_rz_d
    bl Lhurt_tilt
    add x0, x20, #E_BASE
    bl Lmx_push
    ; the block inside
    ldr x9, [x20, #E_SP]
    ldr x25, [x9, #SP_NAME]
    ADR x24, t_carts
1:  ldr x0, [x24]
    cbz x0, 2f
    mov x1, x25
    bl _strcmp
    cbz w0, 2f
    add x24, x24, #24
    b 1b
2:  ldp x0, x26, [x24]              ; no default: x0 = 0, x26 is not read
    ldr w23, [x19, #ED_D2]
    mov w27, #6
    cbz x0, 3f
    ldr w27, [x24, #16]
    cbnz w23, 3f
    mov x0, x26
    bl Lstate_id
    mov w23, w0
3:  cmp w23, #0
    b.le 8f
    ldr w9, [x19, #ED_D3]
    cmp w9, #0
    csel w27, w9, w27, ne
    mov w10, #0x80000000            ; told to be 0
    cmp w9, w10
    csel w27, wzr, w27, eq
    fmov s0, #0.75
    bl Lmx_scale
    sub w9, w27, #8
    scvtf s1, w9
    mov w9, #0x3D800000
    fmov s0, w9
    fmul s1, s1, s0
    fmov s0, #-0.5
    fmov s2, #0.5
    bl Lmx_move
    SPIN y, 1.5707964
    ldr w25, [x20, #E_LIGHT]
    ldr w9, [x19, #ED_D5]
    cbz w9, 5f
    scvtf s8, w9
    VLD s0, PART
    fsub s8, s8, s0                 ; fuse - partial + 1
    fmov s0, #10.0
    fcmp s8, s0
    b.pl 4f
    fdiv s0, s8, s0
    fmov s1, #1.0
    fsub s0, s1, s0
    movi d2, #0
    fmax s0, s0, s2
    fmin s0, s0, s1
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s2, 0.3
    fmadd s8, s0, s2, s1
    fmov s0, #0.5
    fmov s1, s0
    fmov s2, s0
    bl Lmx_move
    fmov s0, s8
    bl Lmx_scale
    fmov s0, #-0.5
    fmov s1, s0
    fmov s2, s0
    bl Lmx_move
4:  ldr w9, [x19, #ED_D5]
    sub w9, w9, #1
    mov w10, #5
    udiv w9, w9, w10
    tbnz w9, #0, 5f
    orr w25, w25, #15<<OV_WHITE
5:  mov w0, w23
    movi d0, #0
    bl Lchest_state
    cbnz w0, 6f
    mov w0, w23
    mov w1, w25
    bl Lblock
6:  add x0, x20, #E_BASE
    bl Lmx_pop
8:  bl Lflip
    bl Lrow
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    PRET

; ================================================================ chests and shulker boxes
.section __DATA,__const
.p2align 3
.macro CHEST name, tex, pair=1
    QS "minecraft:\name"
    QS "chest/\tex"
  .if \pair
    QS "chest/\tex\()_left"
    QS "chest/\tex\()_right"
  .else
    .quad 0, 0
  .endif
.endm
t_chests:
    CHEST chest, normal
    CHEST trapped_chest, trapped
    CHEST ender_chest, ender, 0
    CHEST copper_chest, copper
    CHEST exposed_copper_chest, copper_exposed
    CHEST weathered_copper_chest, copper_weathered
    CHEST oxidized_copper_chest, copper_oxidized
    CHEST waxed_copper_chest, copper
    CHEST waxed_exposed_copper_chest, copper_exposed
    CHEST waxed_weathered_copper_chest, copper_weathered
    CHEST waxed_oxidized_copper_chest, copper_oxidized
.set N_CHESTS, 11
    QS "minecraft:shulker_box"
    QS "shulker/shulker"
    .quad 0, 0
.irp c, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    QS "minecraft:\c\()_shulker_box"
    QS "shulker/shulker_\c"
    .quad 0, 0
.endr
.set N_BOXES, 28
.text
.zerofill __DATA,__bss,em_boxid,N_BOXES*4,4
; w0 = Direction ordinal of the state w0's facing
Lfacing:
    stp x29, x30, [sp, #-16]!
    CSTR x1, "facing"
    bl _st_get_str
    mov w9, #2
    cbz x0, 1f
    ldrb w10, [x0]
    ADR x11, t_dir
    mov w9, #0
2:  ldrb w12, [x11, w9, uxtw]
    cmp w12, w10
    b.eq 1f
    add w9, w9, #1
    cmp w9, #6
    b.lo 2b
    mov w9, #2
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
t_dir: .ascii "dunswe"
.p2align 2
t_chestyaw: .float 0, 0, 3.1415927, 0, 1.5707964, 4.712389    ; block_entity_render.rs y_rot
.text
; V_A = how far it is open
PFN Lpose_chest                     ; block_entity_anim.rs chest_lid_x_rot
    VLD s0, A
    fmov s1, #1.0
    fsub s0, s1, s0
    fmul s2, s0, s0
    fmul s0, s2, s0
    fsub s0, s1, s0
    FK s1, -1.5707964
    fmul s0, s0, s1
    PSET lid, XR, s0
    PSET lock, XR, s0
    PRET
PFN Lpose_box
    VLD s0, A
    fmov s1, #8.0
    fmov s2, #24.0
    fmsub s1, s0, s1, s2
    PSET lid, Y, s1
    FK s1, 4.712389                 ; 270 degrees
    fmul s0, s0, s1
    PSET lid, YR, s0
    movi d0, #0
    PSET lid, X, s0
    PSET lid, Z, s0
    PRET
; Lchest_state(w0 state, s0 openness 0..1): the chest or shulker box of that state with its corner at
; E_MX -> w0 1 when it was one
Lchest_state:
    ENTER 16
    VST s0, A
    mov w23, w0
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, em_boxid
    mov w24, #0
1:  ldr w11, [x10, w24, uxtw #2]
    cmp w11, w9
    b.eq 2f
    add w24, w24, #1
    cmp w24, #N_BOXES
    b.lo 1b
    mov w0, #0
    LEAVE
2:  mov w0, w23
    bl Lfacing
    mov w25, w0
    ADR x9, t_chests
    add x26, x9, x24, lsl #5
    cmp w24, #N_CHESTS
    b.hs 5f
    mov w27, #1                     ; which texture
    CSTR x28, "chest#main"
    ldr x9, [x26, #16]
    cbz x9, 3f
    mov w0, w23
    CSTR x1, "type"
    bl _st_get_str
    cbz x0, 3f
    ldrb w9, [x0]
    CSTR x10, "double_chest_left#main"
    CSTR x11, "double_chest_right#main"
    cmp w9, #'l'
    csel x28, x10, x28, eq
    cinc w27, w27, eq
    mov w12, #3
    cmp w9, #'r'
    csel x28, x11, x28, eq
    csel w27, w12, w27, eq
3:  fmov s0, #0.5
    movi d1, #0
    fmov s2, #0.5
    bl Lmx_move
    ADR x9, t_chestyaw
    ldr s0, [x9, w25, uxtw #2]
    fneg s0, s0
    bl Lmx_ry
    fmov s0, #-0.5
    movi d1, #0
    fmov s2, #-0.5
    bl Lmx_move
    mov x0, x28
    ldr x1, [x26, w27, uxtw #3]
    ADR x4, Lpose_chest
    b 6f
5:  fmov s0, #0.5
    fmov s1, #0.5
    fmov s2, #0.5
    bl Lmx_move
    FK s0, 0.9995
    bl Lmx_scale
    ADR x9, t_faces                 ; the mob's table turns the other way
    eor w10, w25, #1
    add x27, x9, x10, lsl #3
    ldr s0, [x27]
    bl Lmx_rx
    ldr s0, [x27, #4]
    bl Lmx_rz
    fmov s0, #1.0
    fmov s1, #-1.0
    fmov s2, #-1.0
    bl Lmx_scale3
    movi d0, #0
    fmov s1, #-1.0
    movi d2, #0
    bl Lmx_move
    CSTR x0, "shulker_box#main"
    ldr x1, [x26, #8]
    ADR x4, Lpose_box
6:  mov w2, #-1
    mov w3, #LF_PLAIN
    bl Lobj
    mov w0, #1
    LEAVE
; _entm_build_chest(x0 FP*, x1 EV *buf, w2 quads that fit, w3 block state, x4 const int pos[3],
; s0 openness 0..1 (both halves' larger one, at the partial tick), x5 const EMC* or 0) -> w0 quads, 0
; for any state that is no chest or shulker box
FN _entm_build_chest
    ENTER 16
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 9f
    mov w23, w3
    fmov s8, s0
    ldp w9, w10, [x4]
    ldr w11, [x4, #8]
    scvtf d16, w9
    scvtf d17, w10
    scvtf d18, w11
    mov x4, x5
    movi d0, #0
    bl Lbegin
    ADR x19, em_en
    str x19, [x20, #E_EN]
    mov w0, w23
    fmov s0, s8
    bl Lchest_state
    ldr w0, [x20, #E_COUNT]
    LEAVE
9:  mov w0, #0
    LEAVE

; ================================================================ thrown things
; ThrownItemRenderer: EN_STACK, or the item the type stands for
.section __DATA,__const
.p2align 3
.macro THROWN name, item, scale=1.0
    QS "minecraft:\name"
    QS "minecraft:\item"
    .float \scale, 0
.endm
t_thrown:
    THROWN snowball, snowball
    THROWN ice_ball, ice_ball
    THROWN egg, egg
    THROWN ender_pearl, ender_pearl
    THROWN splash_potion, splash_potion
    THROWN lingering_potion, lingering_potion
    THROWN experience_bottle, experience_bottle
    THROWN eye_of_ender, ender_eye
    THROWN firework_rocket, firework_rocket
    THROWN fireball, fire_charge, 3.0
    THROWN small_fireball, fire_charge, 0.75
t_thrown_end:
.text
PFN Lobj_thrown
    ldr x9, [x20, #E_SP]
    ldr x23, [x9, #SP_NAME]
    ADR x24, t_thrown
1:  ldr x0, [x24]
    mov x1, x23
    bl _strcmp
    cbz w0, 2f
    add x24, x24, #24
    ADR x9, t_thrown_end
    cmp x24, x9
    b.lo 1b
    PRET
2:  ldr w9, [x19, #EN_STACK+SK_ITEM]
    ldr w10, [x19, #EN_STACK+SK_COUNT]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.ne 3f
    ldr x0, [x24, #8]
    bl Litem_id
    cmp w0, #0
    b.le 9f
    mov w10, #1
    str w0, [x19, #EN_STACK+SK_ITEM]
    str w10, [x19, #EN_STACK+SK_COUNT]
3:  bl Lface_camera
    NOFLAG A, 4f                    ; a rocket shot at an angle
    SPIN z, 3.1415927
    SPIN y, 3.1415927
    SPIN x, 1.5707964
4:  ldr s0, [x24, #16]
    bl Lmx_scale
    add x0, x19, #EN_STACK
    mov w1, #CTX_GROUND
    bl Litem_layers
    ldr w1, [x20, #E_LIGHT]
    bl Lil_draw
9:  PRET
; projectile.s: what the renderer reads of its words
.set PRJ_FLAGS, EN_EXTRA
Lin_arrow:                          ; D0 shake, D1 0 plain, 1 spectral, 2 tipped
    ldr w9, [x0, #EN_EXTRA+4]
    ldr w10, [x0, #EN_DATA0]        ; an effect: id + 1
    ldr w11, [x0, #PRJ_FLAGS]
    str w9, [x19, #ED_D0]
    cmp w10, #0
    cset w12, ne
    lsl w12, w12, #1
    tst w11, #32                    ; PJF_TIPPED
    mov w13, #2
    csel w12, w13, w12, ne
    str w12, [x19, #ED_D1]
    str wzr, [x19, #ED_FLAGS]
    ret
Lin_thrown:                         ; A: shot at an angle; D1: tied to somebody
    ldr w11, [x0, #PRJ_FLAGS]
    ubfx w11, w11, #9, #1           ; PJF_ANGLED
    lsl w11, w11, #DF_A
    str w11, [x19, #ED_FLAGS]
    ret
PFN Lobj_rocket
    ldr w9, [x19, #EN_DATA0+12]     ; PR_HOLDER: an elytra's boost is not seen
    cbnz w9, 9f
    bl Lobj_thrown
9:  PRET
Lin_skull:                          ; D0: a blue one
    ldr w11, [x0, #PRJ_FLAGS]
    ubfx w11, w11, #7, #1           ; PJF_DANGEROUS
    str w11, [x19, #ED_D0]
    str wzr, [x19, #ED_FLAGS]
    ret
; s8 = yaw, s9 = pitch, radians
Lyaw_pitch:
    ldr s0, [x19, #EN_YAW]
    ldr s1, [x19, #EN_PITCH]
    FK s2, 0.017453292
    fmul s8, s0, s2
    fmul s9, s1, s2
    ret
PFN Lpose_witherskull
    bl Lyaw_pitch
    PSET head, YR, s8
    PSET head, XR, s9
    PRET
PFN Lobj_witherskull
    bl Lflip
    CSTR x0, "wither_skull#main"
    CSTR x1, "wither/wither"
    CSTR x9, "wither/wither_invulnerable"
    ldr w10, [x19, #ED_D0]
    cmp w10, #0
    csel x1, x1, x9, eq
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_witherskull
    bl Lobj
    PRET
PFN Lpose_bullet
    bl Lyaw_pitch
    PSET main, YR, s8
    PSET main, XR, s9
    PRET
PFN Lobj_bullet                     ; creatures/mod.rs, ShulkerBullet
    MOVE 0, 0.15, 0
    VLD s0, AGE
    FK s1, 0.1
    fmul s12, s0, s1
    MSIN s0, s12
    FK s1, 3.1415927
    fmul s0, s0, s1
    bl Lmx_ry
    MCOS s0, s12
    FK s1, 3.1415927
    fmul s0, s0, s1
    bl Lmx_rx
    VLD s0, AGE
    FK s1, 0.15
    fmul s0, s0, s1
    MSIN s0, s0
    FK s1, 6.2831855
    fmul s0, s0, s1
    bl Lmx_rz
    fmov s0, #-0.5
    fmov s1, #-0.5
    fmov s2, #0.5
    bl Lmx_scale3
    ldr w9, [x20, #E_LIGHT]         ; block light 15
    orr w9, w9, #15
    str w9, [x20, #E_LIGHT]
    mov w23, #-1
1:  CSTR x0, "shulker_bullet#main"
    CSTR x1, "shulker/spark"
    mov w2, w23
    mov w3, #0
    ADR x4, Lpose_bullet
    bl Lobj
    cmn w23, #1
    b.ne 9f
    MOV32 w23, 0x26FFFFFF
    fmov s0, #1.5
    bl Lmx_scale
    b 1b
9:  PRET
PFN Lpose_windcharge
    VLD s0, AGE
    FK s1, 0.27925268               ; 16 degrees
    fmul s8, s0, s1
    fneg s0, s8
    PSET wind_charge, YR, s0
    PSET wind, YR, s8
    PRET
PFN Lobj_windcharge
    ldr w23, [x20, #E_COUNT]
    bl Lflip
    CSTR x0, "wind_charge#main"
    CSTR x1, "projectiles/wind_charge"
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_windcharge
    bl Lobj
    CSTR x0, "projectiles/wind_charge"
    bl Ltexture
    mov w1, w23
    ldr s0, [x20, #V_AGE*4]
    FK s1, 0.03
    fmul s0, s0, s1
    bl Lscroll
    PRET
PFN Lobj_spit                       ; turned like an arrow
    MOVE 0, 0.15, 0
    movi d8, #0
    bl Lprojectile_turn
    CSTR x0, "llama_spit#main"
    CSTR x1, "llama/llama_spit"
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    PRET
PFN Lobj_dragonfire                 ; two blocks wide, at full light
    bl Lface_camera
    CSTR x0, "enderdragon/dragon_fireball"
    bl Ltexture
    mov x1, x0
    ADR x0, t_dragonfire
    mov w2, #-1
    mov w3, #0xff
    bl Lquad
    PRET
.section __TEXT,__const
.p2align 2
t_dragonfire: .float -1, -1, 0, 0, 1, 1, -1, 0, 1, 1, 1, 1, 0, 1, 0, -1, 1, 0, 0, 0
.text
PFN Lobj_knot
    bl Lflip
    CSTR x0, "leash_knot#main"
    CSTR x1, "lead_knot/lead_knot"
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    PRET

; ================================================================ fangs, crystals, stands, cushions
; evoker fangs: D0 life ticks left, A = they have come up. fangs.rs fangs_geometry
Lbite:                              ; -> s0
    ldr w9, [x19, #ED_D0]
    sub w9, w9, #2
    fmov s0, #1.0
    cmp w9, #0
    b.le 1f
    scvtf s1, w9
    VLD s2, PART
    fsub s1, s1, s2
    fmov s2, #20.0
    fdiv s1, s1, s2
    fsub s0, s0, s1
1:  ret
PFN Lpose_fangs
    bl Lbite
    fmov s8, s0
    fmov s9, #1.0
    fadd s0, s0, s0
    fmin s0, s0, s9
    fmul s1, s0, s0
    fmul s0, s1, s0
    fsub s0, s9, s0
    FK s1, 1.0995574                ; 0.35 pi
    fmul s0, s0, s1
    FK s1, 3.1415927
    fsub s2, s1, s0
    fadd s3, s1, s0
    PSET upper_jaw, ZR, s2
    PSET lower_jaw, ZR, s3
    FK s0, 2.7
    fmul s0, s8, s0
    bl _sinf
    fadd s0, s0, s8
    FK s1, -7.2
    fmul s0, s0, s1
    PADD base, Y, s0
    fsub s0, s9, s8
    fmov s1, #10.0
    fmul s0, s0, s1
    FK s1, 0.9
    fcmp s8, s1
    fcsel s0, s0, s9, gt
    PSET root, XS, s0
    PSET root, YS, s0
    PSET root, ZS, s0
    fmov s1, #20.0
    fmov s2, #24.0
    fmsub s0, s0, s1, s2
    PSET root, Y, s0
    PRET
PFN Lobj_fangs
    NOFLAG A, 9f
    bl Lbite
    fcmp s0, #0.0
    b.eq 9f
    ldr s1, [x19, #EN_YAW]
    MOV32 w9, 0x42B40000
    fmov s0, w9
    fsub s0, s0, s1
    bl Lmx_ry_d
    bl Lflip
    MOVE 0, -1.501, 0
    CSTR x0, "evoker_fangs#main"
    CSTR x1, "illager/evoker_fangs"
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_fangs
    bl Lobj
9:  PRET
; Leuler(s0 r00, s1 r10, s2 r20, s3 r21, s4 r22, x25 pose): rotation matrix -> its xRot, yRot, zRot
Leuler:
    stp x29, x30, [sp, #-48]!
    stp s0, s1, [sp, #16]
    stp s2, s3, [sp, #24]
    str s4, [sp, #32]
    fneg s0, s2
    bl _asinf
    str s0, [x25, #F_YR*4]
    ldp s0, s1, [sp, #28]
    bl _atan2f
    str s0, [x25, #F_XR*4]
    ldp s1, s0, [sp, #16]
    bl _atan2f
    str s0, [x25, #F_ZR*4]
    ldp x29, x30, [sp], #48
    ret
; end crystal: A = stands on a base. end_crystal.rs. The glass turns by spin x tilt, what is in it by
; tilt x spin; the tilt is 60 degrees about (1, 0, 1)
PFN Lpose_crystal
    DFLAG A, 1f
    PHIDE base
1:  VLD s0, AGE
    FK s1, 0.2
    fmul s0, s0, s1
    MSIN s0, s0
    fmov s1, #0.5
    fmadd s0, s0, s1, s1
    fmadd s0, s0, s0, s0
    FK s1, 3.2                      ; 0.4 x 8
    FK s2, -11.2
    fmadd s0, s0, s1, s2
    PADD outer_glass, Y, s0
    VLD s0, AGE
    FK s1, 0.05235988               ; 3 degrees
    fmul s0, s0, s1
    bl ___sincosf_stret
    fmov s8, s0
    fmov s9, s1
    fmov s10, #0.75
    fmov s11, #0.25
    FK s12, 0.61237244
    PP 25, outer_glass
    fmul s0, s9, s10
    fmadd s0, s8, s11, s0
    fmov s1, s12
    fmul s2, s9, s11
    fmsub s2, s8, s10, s2
    fadd s3, s8, s9
    fmul s3, s3, s12
    fmul s4, s9, s10
    fmsub s4, s8, s11, s4
    bl Leuler
    mov w24, #0
2:  PP 25, inner_glass
    cbz w24, 3f
    PP 25, cube
3:  fmul s0, s9, s10
    fmsub s0, s8, s11, s0
    fadd s1, s8, s9
    fmul s1, s1, s12
    fmul s2, s9, s11
    fmsub s2, s8, s10, s2
    fmov s3, s12
    fmul s4, s9, s10
    fmadd s4, s8, s11, s4
    bl Leuler
    add w24, w24, #1
    cmp w24, #2
    b.lo 2b
    PRET
PFN Lobj_crystal
    fmov s0, #2.0
    bl Lmx_scale
    MOVE 0, -0.5, 0
    CSTR x0, "end_crystal#main"
    CSTR x1, "end_crystal/end_crystal"
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_crystal
    bl Lobj
    bl Lcrystal_target
    PRET
; armour stand: A shows arms, B hides the plate, C: EN_EXTRA holds f32[6][3] degrees for head, body,
; left arm, right arm, left leg, right leg (else the usual pose); D0 ticks since a hit + 1
.section __TEXT,__const
.p2align 2
t_standpose: .float 0,0,0, 0,0,0, -10,0,-10, -15,0,10, -1,0,-1, 1,0,1    ; armor_stands.rs
t_standpart: .byte PN_head, 0, PN_body, 1, PN_right_body_stick, 1, PN_left_body_stick, 1, PN_shoulder_stick, 1
    .byte PN_left_arm, 2, PN_right_arm, 3, PN_left_leg, 4, PN_right_leg, 5
.p2align 2
.text
PFN Lpose_stand
    ADR x23, t_standpose
    add x9, x19, #EN_EXTRA
    ldr w10, [x20, #E_FLAGS]
    tst w10, #1<<DF_C
    csel x23, x9, x23, ne
    ADR x24, t_standpart
    mov w25, #9
    FK s3, 0.017453292
1:  ldrb w9, [x24], #1
    ldrb w10, [x24], #1
    ldrb w9, [x21, x9]
    add x9, x9, x9, lsl #1
    add x9, x22, x9, lsl #4
    mov w11, #12
    umaddl x10, w10, w11, x23
    ldp s0, s1, [x10]
    ldr s2, [x10, #8]
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    stp s0, s1, [x9, #F_XR*4]
    str s2, [x9, #F_ZR*4]
    subs w25, w25, #1
    b.ne 1b
    DFLAG A, 2f
    PHIDE left_arm
    PHIDE right_arm
2:  NOFLAG B, 3f
    PHIDE base_plate
3:  PRET
PFN Lrot_stand
    movi d8, #0
    ldr w9, [x19, #ED_D0]
    cbz w9, 1f
    sub w9, w9, #1
    scvtf s0, w9
    VLD s1, PART
    fadd s0, s0, s1
    fmov s1, #5.0
    fcmp s0, s1
    b.ge 1f
    FK s1, 2.0943952                ; pi / 1.5
    fmul s0, s0, s1
    MSIN s0, s0
    fmov s1, #3.0
    fmul s8, s0, s1
1:  VLD s1, BODY
    MOV32 w9, 0x43340000
    fmov s0, w9
    fsub s0, s0, s1
    fadd s0, s0, s8
    bl Lmx_ry_d
    PRET
; cushion: D0 dye. cushions.rs
.section __DATA,__const
.p2align 3
t_cushion:
.irp c, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    QS "cushion/\c\()_cushion"
.endr
.text
PFN Lobj_cushion
    ldr s0, [x19, #EN_YAW]          ; quarter turns
    MOV32 w9, 0x42B40000
    fmov s1, w9
    fdiv s0, s0, s1
    fcvtas w9, s0
    scvtf s0, w9
    fmul s0, s0, s1
    fadd s1, s1, s1
    fsub s0, s1, s0
    bl Lmx_ry_d
    bl Lflip
    CSTR x0, "cushion#main"
    ldr w9, [x19, #ED_D0]
    and w9, w9, #15
    ADR x10, t_cushion
    ldr x1, [x10, w9, uxtw #3]
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    PRET

; ================================================================ ender dragon (dragon.rs dragon_geometry)
; D0 0 flies, 1 sits, 2 lands or takes off; D1 distance to the podium's top (f32); D4, D5 flap now and
; before (f32, turns). The 64 ticks of height and yaw it is drawn from are kept here, for one dragon
.set DH_HEAD, 0
.set DH_ID, 4
.set DH_AGE, 8
.set DH_FLAP, 12
.set DH_BOUNCE, 16
.set DH_LIST, 32        ; {f64 y, f32 yaw, 0}[64]
.zerofill __DATA,__bss,em_dragon,DH_LIST+64*16,4
; Lsample(w0 ticks ago) -> d0 height, s1 yaw at the partial tick. Clobbers s2-s6, d7, x9-x13, x15
Lsample:
    ADR x10, em_dragon
    ldr w11, [x10, #DH_HEAD]
    add x12, x10, #DH_LIST
    sub w11, w11, w0
    and w13, w11, #63
    sub w11, w11, #1
    and w11, w11, #63
    add x13, x12, x13, lsl #4
    add x12, x12, x11, lsl #4
    ldr d6, [x12]                   ; the older one
    ldr d7, [x13]
    ldr s4, [x12, #8]
    ldr s0, [x13, #8]
    VLD s5, PART
    ldr s1, [x19, #EN_HEALTH]
    movi d2, #0
    fcmp s1, #0.0
    fcsel s5, s5, s2, gt
    mov x15, x30
    fsub s0, s0, s4
    bl Lwrap
    fmadd s1, s0, s5, s4
    fcvt d5, s5
    fsub d7, d7, d6
    fmadd d0, d7, d5, d6
    ret x15
; Ldragon_off(w0 segment 0..6, d0 its height; d11 height of the first) -> s0
Ldragon_off:
    ldr w9, [x19, #ED_D0]
    scvtf s1, w0
    cmp w9, #1
    b.eq 1f
    b.hi 2f
    fsub d0, d0, d11
    fcvt s0, d0
    movi d1, #0
    cmp w0, #6
    fcsel s0, s1, s0, eq
    ret
1:  fmov s0, s1
    ret
2:  ldr s0, [x19, #ED_D1]
    fmov s2, #0.25
    fmul s0, s0, s2
    fmov s2, #1.0
    fmax s0, s0, s2
    fdiv s0, s1, s0
    ret
; the next segment starts where x25's ends: s12-s14
Ldragon_step:
    stp x29, x30, [sp, #-32]!
    ldr s0, [x25, #F_XR*4]
    bl ___sincosf_stret
    fmov s2, #10.0
    fmadd s13, s0, s2, s13
    fmul s1, s1, s2
    str s1, [sp, #16]
    ldr s0, [x25, #F_YR*4]
    bl ___sincosf_stret
    ldr s2, [sp, #16]
    fmsub s12, s0, s2, s12
    fmsub s14, s1, s2, s14
    ldp x29, x30, [sp], #32
    ret
; x25 = pose of the part named by the byte at x24 + w23
Ldragon_part:
    ldrb w9, [x24, w23, uxtw]
    ldrb w9, [x21, x9]
    add x9, x9, x9, lsl #1
    add x25, x22, x9, lsl #4
    ret
.section __TEXT,__const
t_neck: .byte PN_neck0, PN_neck1, PN_neck2, PN_neck3, PN_neck4
t_tail: .byte PN_tail0, PN_tail1, PN_tail2, PN_tail3, PN_tail4, PN_tail5, PN_tail6, PN_tail7, PN_tail8, PN_tail9, PN_tail10, PN_tail11
.p2align 2
t_dragonlegs:                       ; A = 0.1 bounce
.irp s, left, right
    O \s\()_hind_leg, XR, SET, LIN, 1, 1, A
    O \s\()_hind_leg_tip, XR, SET, LIN, 0.5, 1, A
    O \s\()_hind_foot, XR, SET, LIN, 0.75, 1, A
    O \s\()_front_leg, XR, SET, LIN, 1.3, 1, A
    O \s\()_front_leg_tip, XR, SET, LIN, -0.5, -1, A
    O \s\()_front_foot, XR, SET, LIN, 0.75, 1, A
.endr
    OEND
.text
PFN Lpose_dragon
    sub sp, sp, #32
    ADR x9, em_dragon
    ldr s8, [x9, #DH_FLAP]
    ldr s0, [x9, #DH_BOUNCE]
    FK s1, 0.1
    fmul s0, s0, s1
    VST s0, A
    fmov s0, s8
    bl ___sincosf_stret
    fmov s9, s0                     ; sin and cos of the flap
    fmov s10, s1
    fmov s2, #1.0
    fadd s0, s0, s2
    FK s2, 0.2
    fmul s0, s0, s2
    PSET jaw, XR, s0
    FK s0, 0.2
    fmov s1, #0.125
    fmsub s0, s10, s0, s1
    PSET left_wing, XR, s0
    PSET right_wing, XR, s0
    fmov s0, #-0.25
    PSET left_wing, YR, s0
    fneg s0, s0
    PSET right_wing, YR, s0
    fmov s1, #0.125
    fadd s0, s9, s1
    FK s1, 0.8
    fmul s0, s0, s1
    PSET right_wing, ZR, s0
    fneg s0, s0
    PSET left_wing, ZR, s0
    fmov s0, #2.0
    fadd s0, s8, s0
    bl _sinf
    fmov s1, #0.5
    fadd s0, s0, s1
    fmov s1, #0.75
    fmul s0, s0, s1
    PSET left_wing_tip, ZR, s0
    fneg s0, s0
    PSET right_wing_tip, ZR, s0
    RUN t_dragonlegs
    mov w0, #5
    bl Lsample
    fmov s9, s1
    mov w0, #10
    bl Lsample
    fsub s0, s9, s1
    bl Lwrap
    fmov s10, s0                    ; how much it turns
    fmov s1, #0.5
    fmadd s0, s0, s1, s9
    bl Lwrap
    fmov s9, s0                     ; direction of the middle
    FK s0, -0.02617994
    fmul s0, s10, s0
    PSET body, ZR, s0
    mov w0, #6
    bl Lsample
    fmov d11, d0
    fmov s10, s1
    movi d12, #0
    fmov s13, #20.0
    fmov s14, #-12.0
    FK s15, 0.02617994              ; 1.5 degrees
    ADR x24, t_neck
    mov w23, #0
1:  bl Ldragon_part
    mov w0, #5
    sub w0, w0, w23
    bl Lsample
    str s1, [sp]
    mov w0, w23
    bl Ldragon_off
    fmov s1, #5.0
    fmul s0, s0, s15
    fmul s0, s0, s1
    str s0, [sp, #4]
    scvtf s0, w23
    FK s1, 0.45
    fmadd s0, s0, s1, s8
    bl _cosf
    FK s1, 0.15
    ldr s2, [sp, #4]
    fmadd s0, s0, s1, s2
    str s0, [x25, #F_XR*4]
    ldr s0, [sp]
    fsub s0, s0, s10
    bl Lwrap
    fmul s0, s0, s15
    str s0, [x25, #F_YR*4]
    ldr s0, [sp]
    fsub s0, s0, s9
    bl Lwrap
    fnmul s0, s0, s15
    str s0, [x25, #F_ZR*4]
    stp s12, s13, [x25]
    str s14, [x25, #F_Z*4]
    bl Ldragon_step
    add w23, w23, #1
    cmp w23, #5
    b.lo 1b
    PP 25, head
    stp s12, s13, [x25]
    str s14, [x25, #F_Z*4]
    mov w0, #0
    bl Lsample
    str s1, [sp]
    mov w0, #6
    bl Ldragon_off
    bl Lwrap
    fmov s1, #5.0
    fmul s0, s0, s15
    fmul s0, s0, s1
    str s0, [x25, #F_XR*4]
    ldr s0, [sp]
    fsub s0, s0, s10
    bl Lwrap
    FK s1, 0.017453292
    fmul s0, s0, s1
    str s0, [x25, #F_YR*4]
    ldr s0, [sp]
    fsub s0, s0, s9
    bl Lwrap
    FK s1, 0.017453292
    fnmul s0, s0, s1
    str s0, [x25, #F_ZR*4]
    mov w0, #11
    bl Lsample
    fmov d11, d0
    fmov s10, s1
    movi d12, #0
    fmov s13, #10.0
    MOV32 w9, 0x42700000            ; 60
    fmov s14, w9
    str wzr, [sp, #8]
    ADR x24, t_tail
    mov w23, #0
2:  bl Ldragon_part
    add w0, w23, #12
    bl Lsample
    str s1, [sp]
    fsub d0, d0, d11
    fcvt s0, d0
    fmov s1, #5.0
    fmul s0, s0, s15
    fmul s0, s0, s1
    str s0, [sp, #4]
    scvtf s0, w23
    FK s1, 0.45
    fmadd s0, s0, s1, s8
    bl _sinf
    FK s1, 0.05
    ldr s2, [sp, #8]
    fmadd s2, s0, s1, s2
    str s2, [sp, #8]
    ldr s0, [sp, #4]
    fadd s0, s0, s2
    str s0, [x25, #F_XR*4]
    ldr s0, [sp]
    fsub s0, s0, s10
    bl Lwrap
    FK s1, 3.1415927
    fmadd s0, s0, s15, s1
    str s0, [x25, #F_YR*4]
    ldr s0, [sp]
    fsub s0, s0, s9
    bl Lwrap
    fmul s0, s0, s15
    str s0, [x25, #F_ZR*4]
    stp s12, s13, [x25]
    str s14, [x25, #F_Z*4]
    bl Ldragon_step
    add w23, w23, #1
    cmp w23, #12
    b.lo 2b
    add sp, sp, #32
    PRET
; Ldragon_death() -> s0 ticks since it died, 0..200
Ldragon_death:
    ldr w9, [x19, #EN_DEATHTIME]
    scvtf s0, w9
    VLD s1, PART
    fadd s0, s0, s1
    MOV32 w9, 0x43480000            ; 200
    fmov s1, w9
    fminnm s0, s0, s1
    ret
PFN Lobj_dragon
    ADR x23, em_dragon              ; remember this tick
    ldr w9, [x19, #EN_ID]
    ldr w10, [x23, #DH_ID]
    ldr w11, [x19, #EN_AGE]
    ldr w12, [x23, #DH_AGE]
    ldr w13, [x23, #DH_HEAD]
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_YAW]
    add x14, x23, #DH_LIST
    sub w15, w11, w12
    mov w16, #64
    cmp w9, w10
    ccmp w15, w16, #2, eq
    b.lo 1f
    mov w15, #64                    ; another one, or not seen for long
1:  cbz w15, 2f
    add w13, w13, #1
    and w13, w13, #63
    add x16, x14, x13, lsl #4
    str d0, [x16]
    str s1, [x16, #8]
    sub w15, w15, #1
    b 1b
2:  str w9, [x23, #DH_ID]
    str w11, [x23, #DH_AGE]
    str w13, [x23, #DH_HEAD]
    bl Ldragon_beam
    bl Lplace
    ldr w9, [x20, #E_LIGHT]         ; red only while hurt
    ldr w10, [x19, #EN_HURTTIME]
    and w9, w9, #~OV_RED
    orr w11, w9, #OV_RED
    cmp w10, #0
    csel w9, w11, w9, gt
    str w9, [x20, #E_LIGHT]
    mov w0, #7
    bl Lsample
    fneg s0, s1
    bl Lmx_ry_d
    mov w0, #5
    bl Lsample
    fmov d8, d0
    mov w0, #10
    bl Lsample
    fsub d0, d8, d0
    fcvt s0, d0
    fmov s1, #10.0
    fmul s0, s0, s1
    bl Lmx_rx_d
    MOVE 0, 0, 1
    bl Lflip
    MOVE 0, -1.501, 0
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.le 3f
    sub sp, sp, #64
    mov x0, sp
    bl Lmx_push
    MOVE 0, -1, -2
    bl Ldragon_death
    MOV32 w9, 0x43480000            ; 200
    fmov s1, w9
    fdiv s0, s0, s1
    bl Ldragon_rays
    mov x0, sp
    bl Lmx_pop
    add sp, sp, #64
3:  DLERP ED_D4, B
    FK s1, 6.2831855
    fmul s8, s0, s1
    str s8, [x23, #DH_FLAP]
    fmov s1, #1.0
    fsub s0, s8, s1
    bl _sinf
    fmov s1, #1.0
    fadd s0, s0, s1
    fmov s1, #2.0
    fmul s1, s0, s1
    fmadd s0, s0, s0, s1
    FK s1, 0.05
    fmul s9, s0, s1
    str s9, [x23, #DH_BOUNCE]
    fmov s1, #2.0
    fsub s1, s9, s1
    movi d0, #0
    fmov s2, #-3.0
    bl Lmx_move
    fadd s0, s9, s9
    bl Lmx_rx_d
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.le 4f
    CSTR x0, "enderdragon/dragon_exploding"
    bl Ltexture
    ldr w9, [x0, #XR_LAYER]
    tbz w9, #30, 4f                 ; without that picture it only vanishes
    ldr x9, [x20, #E_OUT]
    ldr w10, [x20, #E_COUNT]
    stp x0, x9, [sp, #-32]!
    str w10, [sp, #16]
    bl Ldragon_death                ; dissolve_color: 255 and less, rounded down
    MOV32 w9, 0x43480000            ; 200
    fmov s1, w9
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    MOV32 w9, 0x437F0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzu w9, s0
    mov w2, #0x00ffffff
    orr w2, w2, w9, lsl #24
    CSTR x0, "ender_dragon#main"
    CSTR x1, "enderdragon/dragon"
    mov w3, #LF_PLAIN
    ADR x4, Lpose_dragon
    bl Lobj
    CSTR x0, "enderdragon/dragon"
    bl Ltexture
    mov x2, x0
    ldr w10, [sp, #16]
    ldp x3, x0, [sp], #32
    ldr w1, [x20, #E_COUNT]
    sub w1, w1, w10
    bl Ldissolve
    b 5f
4:  CSTR x0, "ender_dragon#main"
    CSTR x1, "enderdragon/dragon"
    mov w2, #-1
    mov w3, #0
    ADR x4, Lpose_dragon
    bl Lobj
5:
    CSTR x0, "ender_dragon#main"
    CSTR x1, "enderdragon/dragon_eyes"
    mov w2, #-1
    mov w3, #LF_BRIGHT
    ADR x4, Lpose_dragon
    bl Lobj
    PRET
; ================================================================ items drawn as models (IL_KIND 2)
; item_render/special.rs submit. Without the skins of player heads.
.set DYN_BYTES, 80
.set DYN_N, 512
.set SPK_POSE, (MAX_PARTS+1)*PO_SIZE
.set SPK_PM, (MAX_PARTS+1)*64
.set SPKEEP, SPK_POSE+SPK_PM
.set N_HITEMS, 11
.zerofill __DATA,__bss,em_dyn,DYN_N*DYN_BYTES,4
.zerofill __DATA,__bss,em_ilsk,8,3          ; SK* whose layers are in em_il
.zerofill __DATA,__bss,em_keep,SPKEEP,4
.zerofill __DATA,__bss,em_iq,96,4
.zerofill __DATA,__bss,em_iqx,32,4
.zerofill __DATA,__bss,em_queryfn,8,3
.zerofill __DATA,__bss,em_hmx,128,4
.zerofill __DATA,__bss,em_hitem,N_HITEMS*4,4
.zerofill __DATA,__bss,em_heff,16,3
.set N_TOOLS, 38
.zerofill __DATA,__bss,em_tool,N_TOOLS*4,2
.zerofill __DATA,__bss,em_loved,4,2             ; the tag of what piglins admire

; Ldyn(x0 format with one %s, x1 cstr) -> x0 the string, the same pointer for the same text: texture and
; model caches go by address. Vanilla needs 18 chests and boxes, 43 patterns on banners and on shields, 23 sherds
Ldyn:
    ENTER 96
    str x1, [sp]
    mov x2, x0
    add x0, sp, #16
    mov x1, #DYN_BYTES
    bl _snprintf
    add x9, sp, #16
    MOV32 w10, 0x811C9DC5           ; FNV-1a
    MOV32 w12, 0x01000193
1:  ldrb w11, [x9], #1
    cbz w11, 2f
    eor w10, w10, w11
    mul w10, w10, w12
    b 1b
2:  eor w23, w10, w10, lsr #15
    ADR x21, em_dyn
    mov w22, #DYN_N
3:  and w23, w23, #(DYN_N-1)
    mov w9, #DYN_BYTES
    umaddl x19, w23, w9, x21
    ldrb w9, [x19]
    cbz w9, 4f
    mov x0, x19
    add x1, sp, #16
    bl _strcmp
    cbz w0, 9f
    add w23, w23, #1
    subs w22, w22, #1
    b.ne 3b
    b 9f                            ; full: some other text
4:  mov x0, x19
    add x1, sp, #16
    bl _strcpy
9:  mov x0, x19
    LEAVE

PFN Lpose_lid24                     ; shulker_pose(0)
    fmov s0, #24.0
    PSET lid, Y, s0
    movi d0, #0
    PSET lid, X, s0
    PSET lid, Z, s0
    PSET lid, YR, s0
    PRET
PFN Lpose_flag                      ; flag_pose
    FK s0, -0.007853982             ; (-0.0125 + 0.01) pi
    PSET flag, XR, s0
    PRET
PFN Lpose_dragonhead                ; skull_pose(0): (sin 0 + 1) * 0.2
    FK s0, 0.2
    PSET jaw, XR, s0
    PRET
PFN Lpose_piglinhead                ; (cos 0 + 2.5) * 0.2
    FK s0, -0.7
    PSET left_ear, ZR, s0
    FK s0, 0.7
    PSET right_ear, ZR, s0
    PRET
PFN Lpose_statue
    movi d0, #0
    PSET root, Y, s0
    FK s0, 3.1415927
    PSET root, ZR, s0
    PRET

.section __TEXT,__const
t_dyenames:
    .asciz "white"
    .asciz "orange"
    .asciz "magenta"
    .asciz "light_blue"
    .asciz "yellow"
    .asciz "lime"
    .asciz "pink"
    .asciz "gray"
    .asciz "light_gray"
    .asciz "cyan"
    .asciz "purple"
    .asciz "blue"
    .asciz "brown"
    .asciz "green"
    .asciz "red"
    .asciz "black"
.text
; Ldye_name(x0 cstr or 0) -> w0 colour, white when unknown
Ldye_name:
    ENTER
    mov x19, x0
    mov w21, #0
    cbz x19, 2f
    ADR x22, t_dyenames
1:  mov x0, x19
    mov x1, x22
    bl _strcmp
    cbz w0, 2f
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    add w21, w21, #1
    cmp w21, #16
    b.lo 1b
    mov w21, #0
2:  mov w0, w21
    bl Ldye
    LEAVE

.macro SPKIND name, to
    CSTR x1, "\name"
    mov x0, x21
    bl _strcmp
    cbz w0, \to
.endm
.macro SPDRAW model, tex, pose=0
    CSTR x0, "\model"
    CSTR x1, "\tex"
  .ifc \pose,0
    mov x4, #0
  .else
    ADR x4, \pose
  .endif
    mov w2, #-1
    mov w3, #LF_PLAIN
    bl Lobj
.endm
; Lspecial(x0 IL*, w1 light): the layer's model at E_MX. Keeps the state of the entity being drawn
Lspecial:
    ENTER 64
    mov x19, x0
    ldp x9, x10, [x20, #E_MAP]      ; E_MAP, E_MODEL
    stp x9, x10, [sp]
    ldr x9, [x20, #E_POSEFN]
    ldr w10, [x20, #E_PLAIN]
    stp x9, x10, [sp, #16]
    str w1, [x20, #E_PLAIN]
    ADR x0, em_keep
    ADR x1, em_pose
    mov x2, #SPK_POSE
    bl _memcpy
    ADR x0, em_keep
    add x0, x0, #SPK_POSE
    ADR x1, em_pm
    mov x2, #SPK_PM
    bl _memcpy
    ldp x21, x22, [x19, #IL_SPECIAL] ; type, argument
    cbz x21, 9f
    bl Lspecial_foil
    cbz x22, 1f
    mov x0, x22
    mov w1, #':'
    bl _strchr
    cbz x0, 1f
    add x22, x0, #1
1:  SPKIND shield, 14f
    SPKIND chest, 11f
    SPKIND shulker_box, 12f
    SPKIND banner, 13f
    SPKIND head, 15f
    SPKIND player_head, 16f
    SPKIND trident, 17f
    SPKIND conduit, 18f
    SPKIND decorated_pot, 19f
    SPKIND copper_golem_statue, 20f
    b 9f
11: cbz x22, 9f
    CSTR x0, "chest/%s"
    mov x1, x22
    bl Ldyn
    mov x1, x0
    CSTR x0, "chest#main"
    mov x4, #0
    b 7f
12: cbz x22, 9f
    CSTR x0, "shulker/%s"
    mov x1, x22
    bl Ldyn
    mov x1, x0
    CSTR x0, "shulker_box#main"
    ADR x4, Lpose_lid24
    b 7f
13: SPDRAW "standing_banner#main", "banner/banner_base"
    mov x0, x22
    bl Ldye_name
    mov w3, w0
    CSTR x0, "standing_banner#flag"
    ADR x1, Lpose_flag
    CSTR x2, "minecraft:banner_patterns"
    bl Lbanner_item
    b 9f
14: bl Lshield_item
    b 9f
15: cbz x22, 9f
    mov x21, x22
    SPKIND skeleton, 21f
    SPKIND wither_skeleton, 22f
    SPKIND zombie, 23f
    SPKIND creeper, 24f
    SPKIND dragon, 25f
    SPKIND piglin, 26f
    b 9f
21: SPDRAW "skeleton_skull#main", "skeleton/skeleton"
    b 9f
22: SPDRAW "wither_skeleton_skull#main", "skeleton/wither_skeleton"
    b 9f
23: SPDRAW "zombie_head#main", "zombie/zombie"
    b 9f
24: SPDRAW "creeper_head#main", "creeper/creeper"
    b 9f
25: SPDRAW "dragon_skull#main", "enderdragon/dragon", Lpose_dragonhead
    b 9f
26: SPDRAW "piglin_head#main", "piglin/piglin", Lpose_piglinhead
    b 9f
16: ADR x9, em_ilsk
    ldr x0, [x9]
    mov w1, #1
    bl Lhead_skin
    mov x1, x0
    CSTR x0, "player_head#main"
    mov x4, #0
    b 7f
    b 9f
17: SPDRAW "trident#main", "trident/trident"
    b 9f
18: SPDRAW "conduit#shell", "conduit/base"
    b 9f
19: bl Lpot_item
    b 9f
20: cbz x22, 9f
    ldr x9, [x19, #IL_SPARG]        ; textures/entity/... or a plain sprite id
    CSTR x23, "copper_golem/copper_golem"
    ldr x21, [x19, #IL_SPARG2]
    CSTR x24, "copper_golem#main"
    cbz x21, 5f
    CSTR x24, "copper_golem_running#main"
    SPKIND running, 5f
    CSTR x24, "copper_golem_sitting#main"
    SPKIND sitting, 5f
    CSTR x24, "copper_golem_star#main"
    SPKIND star, 5f
    CSTR x24, "copper_golem#main"
5:  mov x0, x24
    mov x1, x23
    ADR x4, Lpose_statue
7:  mov w2, #-1
    mov w3, #LF_PLAIN
    bl Lobj
9:  ADR x0, em_pose
    ADR x1, em_keep
    mov x2, #SPK_POSE
    bl _memcpy
    ADR x0, em_pm
    ADR x1, em_keep
    add x1, x1, #SPK_POSE
    mov x2, #SPK_PM
    bl _memcpy
    ldp x9, x10, [sp]
    stp x9, x10, [x20, #E_MAP]
    ldp x9, x10, [sp, #16]
    str x9, [x20, #E_POSEFN]
    str w10, [x20, #E_PLAIN]
    LEAVE

; ---------------------------------------------------------------- what an item model asks about its stack
; _entm_set_query(fn): fn(const SK*) -> x0 const IQ* (docs/PARITY-model.md) with count, damage, colours and
; trim, w1 1 = it has the glint; what only the holder knows is added here. 0: count and damage only.
FN _entm_set_query
    ADR x9, em_queryfn
    str x0, [x9]
    ret

; Lquery(x0 SK*): fills em_iq, adds em_iqx and clears that
Lquery:
    ENTER
    mov x19, x0
    ADR x21, em_iq
    ADR x9, em_queryfn
    ldr x9, [x9]
    ADR x22, em_foil
    str wzr, [x22]
    cbz x9, 1f
    blr x9
    cbz x0, 1f
    cmp w1, #1
    b.ne 3f
    mov x23, x0
    bl Lglint_ready
    str w0, [x22]
    mov x0, x23
3:  ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    ldp q4, q5, [x0, #64]
    b 2f
1:  movi v0.2d, #0
    movi v1.2d, #0
    movi v2.2d, #0
    movi v3.2d, #0
    movi v4.2d, #0
    movi v5.2d, #0
2:  stp q0, q1, [x21]
    stp q2, q3, [x21, #32]
    stp q4, q5, [x21, #64]
    ldp w9, w10, [x19, #SK_COUNT]
    scvtf s0, w9
    str s0, [x21, #IQ_COUNT]
    scvtf s0, w10
    str s0, [x21, #IQ_DAMAGE]
    ADR x22, em_iqx
    ldr w11, [x21, #IQ_FLAGS]
    ldr w12, [x22]
    orr w11, w11, w12
    orr w12, w11, #16
    cmp w10, #0
    csel w11, w12, w11, gt
    str w11, [x21, #IQ_FLAGS]
    ldp w9, w10, [x22, #4]
    stp w9, w10, [x21, #IQ_CHARGE]
    ldp w9, w10, [x22, #12]
    stp w9, w10, [x21, #IQ_USETICKS]
    stp xzr, xzr, [x22]
    str xzr, [x22, #16]
    LEAVE

; Lthird_use(w0 0 main hand, 1 off hand): em_iqx for a mob or player seen from outside
Lthird_use:
    ldr w9, [x20, #E_FLAGS]
    ADR x10, em_iqx
    ubfx w11, w9, #DF_CHARGED, #1
    str w11, [x10, #4]              ; which projectile is not known: an arrow
    tbz w9, #DF_USING, 1f
    ubfx w11, w9, #DF_USEOFF, #1
    cmp w11, w0
    b.ne 1f
    mov w11, #1
    str w11, [x10]
    ldr w11, [x19, #ED_USE]
    scvtf s0, w11
    str s0, [x10, #12]
    fmov s1, #25.0                  ; a crossbow without quick charge
    fdiv s0, s0, s1
    str s0, [x10, #8]
1:  ret

; ================================================================ the own hands in first person
; State of the hands: owned by the caller, HS_SIZE bytes. crates/horizon-client/src/first_person.rs
.set HS_MAIN, 0         ; f32 equip height and the one a tick ago
.set HS_OLDMAIN, 4
.set HS_OFF, 8
.set HS_OLDOFF, 12
.set HS_SWTICKS, 16     ; i32 swing: ticks, duration, hand, 1 = swinging
.set HS_SWDUR, 20
.set HS_SWHAND, 24
.set HS_SWON, 28
.set HS_SWOLD, 32       ; f32 animation a tick ago and now
.set HS_SWANIM, 36
.set HS_XBOB, 40        ; f32 the hands' own view angles
.set HS_YBOB, 44
.set HS_XBOBO, 48
.set HS_YBOBO, 52
.set HS_YROT, 56
.set HS_SWAP, 60        ; i32 itemSwapTicker
.set HS_USEDUR, 64      ; i32 length of the use going on
.set HS_LASTUSE, 68     ; i32
.set HS_FLAGS, 72       ; u32 HF_*: the caller sets it
.set HS_SLOT, 76        ; u32 slot of the visible main hand stack
.set HS_VIS, 80         ; SK[2] what the hands show
.set HS_REPL, 144       ; u32[2]
.set HS_LASTITEM, 152   ; u32
.set HS_SWKIND, 156     ; u8 of the swing: 0 the usual one, 2 a jab (SwingAnimationType)
.set HS_HIT, 158        ; u8 ticks left of the jolt after the charged spear hit something
.set HS_UUID, 160       ; as EN_UUID: the skin
.set HS_SIZE, 176
.set HF_LEFT, 1         ; main hand is the left one
.set HF_INVISIBLE, 2
.set HF_HIDDEN, 4       ; spectator, F1, asleep, dead: nothing is drawn
.set HF_BUSY, 8         ; rows a boat

.set HI_SHIELD, 0
.set HI_HORN, 1
.set HI_SPYGLASS, 2
.set HI_BRUSH, 3
.set HI_SPEAR, 4        ; seven
.section __DATA,__const
.p2align 3
t_hitems:
    QS "minecraft:shield"
    QS "minecraft:goat_horn"
    QS "minecraft:spyglass"
    QS "minecraft:brush"
    QS "minecraft:wooden_spear"
    QS "minecraft:stone_spear"
    QS "minecraft:copper_spear"
    QS "minecraft:iron_spear"
    QS "minecraft:golden_spear"
    QS "minecraft:diamond_spear"
    QS "minecraft:netherite_spear"
t_tools:                            ; piglin/arm_pose.rs is_vanilla_tool: a piglin swings these down
.macro TOOL tier, kind                  ; the outer .irp would eat the \() of a name made in the inner one
    QS "minecraft:\tier\()_\kind"
.endm
.irp k, sword, axe, pickaxe, shovel, hoe
  .irp t, wooden, stone, copper, iron, golden, diamond, netherite
    TOOL \t, \k
  .endr
.endr
    QS "minecraft:mace"
    QS "minecraft:shears"
    QS "minecraft:trident"
.text
; Lhand_init: ids, once
Lhand_init:
    ENTER
    ADR x19, t_hitems
    ADR x21, em_hitem
    mov w22, #N_HITEMS
1:  ldr x0, [x19], #8
    bl _item_find
    str w0, [x21], #4
    subs w22, w22, #1
    b.ne 1b
    ADR x21, em_tool                ; after t_hitems
    mov w22, #N_TOOLS
2:  ldr x0, [x19], #8
    bl _item_find
    str w0, [x21], #4
    subs w22, w22, #1
    b.ne 2b
    mov w0, #1                      ; item tags
    CSTR x1, "minecraft:piglin_loved"
    bl _tag_find
    ADR x9, em_loved
    str w0, [x9]
    ADR x21, em_heff
    CSTR x0, "minecraft:haste"
    bl _eff_find
    str w0, [x21]
    CSTR x0, "minecraft:conduit_power"
    bl _eff_find
    str w0, [x21, #4]
    CSTR x0, "minecraft:mining_fatigue"
    bl _eff_find
    str w0, [x21, #8]
    LEAVE

; _hand_init(HS*, x1 x2 uuid as in EN_UUID): empty hands, nothing moves. For a new HS only
FN _hand_init
    movi v0.2d, #0
.irp at, 0, 32, 64, 96, 128
    stp q0, q0, [x0, #\at]
.endr
    stp x1, x2, [x0, #HS_UUID]
    ret

; _hand_clear(HS*): lets go of the stacks (leaving the world). Usable again afterwards
FN _hand_clear
    ENTER
    mov x19, x0
    add x0, x19, #HS_VIS
    bl _item_clear
    add x0, x19, #HS_VIS+SK_SIZE
    bl _item_clear
    ldp x1, x2, [x19, #HS_UUID]
    ldr w21, [x19, #HS_FLAGS]
    mov x0, x19
    bl _hand_init
    str w21, [x19, #HS_FLAGS]
    LEAVE

; _hand_reset(HS*): resetAttackStrengthTicker: a swing at nothing, or breaking a block was given up. The
; hand dips. Not for a hit on an entity
FN _hand_reset
    str wzr, [x0, #HS_SWAP]
    ret

; _hand_used(HS*, w1 hand 0 main, 1 off): itemUsed: the item was placed, thrown or used up a little; the hand
; comes up from below
FN _hand_used
    and w1, w1, #1
    add x9, x0, x1, lsl #3
    str wzr, [x9, #HS_MAIN]
    ret

; _hand_swapped(HS*): the two hands changed their stacks (F)
FN _hand_swapped
    mov x9, #0x100000001
    str x9, [x0, #HS_REPL]
    ret

; Leff(x0 VT*, w1 effect) -> w0 amplifier or -1. Leaf, x9-x12
Leff:
    mov x9, x0
    mov w0, #-1
    ldr w10, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
1:  cbz w10, 2f
    ldp w11, w12, [x9], #EI_SIZE
    sub w10, w10, #1
    cmp w11, w1
    b.ne 1b
    mov w0, w12
2:  ret

; _hand_speared(HS*): the spear in use hit something: it jolts back for ten ticks. spear.rs hitFeedbackAmount
FN _hand_speared
    mov w9, #11
    strb w9, [x0, #HS_HIT]
    ret

; _hand_swing(HS*, w1 hand 0 main 1 off, 2 = the main hand attacks, x2 const VT* or 0) -> w0 1 when a swing starts, 0 when the last one
; is still in its first half. SwingState.start_if_able, swing_duration
FN _hand_swing
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    mov x19, x0
    and w21, w1, #1
    str w1, [sp, #52]
    ldr w9, [x19, #HS_SWON]
    cbz w9, 1f
    ldp w10, w11, [x19, #HS_SWTICKS]
    cmp w10, #0
    b.le 1f
    add w12, w11, w11, lsr #31
    cmp w10, w12, asr #1
    b.gt 1f
    mov w0, #0
    b 9f
1:  mov w22, #6                     ; SwingAnimation::DEFAULT
    str wzr, [sp, #56]
    ldr w9, [sp, #52]               ; attack_animation: only spears have one of their own
    tbz w9, #1, 11f
    mov w21, #0
    ldr w0, [x19, #HS_LASTITEM]
    bl Lspear_row
    cbz x0, 11f
    ldr w22, [x0, #SR_ATTACK]
    mov w9, #2
    str w9, [sp, #56]
11:
    cbz x2, 4f
    mov x23, x2
    ADR x9, em_heff
    ldr w1, [x9]
    mov x0, x23
    bl Leff
    str w0, [sp, #48]
    ADR x9, em_heff
    ldr w1, [x9, #4]
    mov x0, x23
    bl Leff
    ldr w9, [sp, #48]
    cmp w9, w0
    csel w0, w9, w0, gt
    tbnz w0, #31, 2f
    sub w22, w22, w0
    sub w22, w22, #1
    b 4f
2:  ADR x9, em_heff
    ldr w1, [x9, #8]
    mov x0, x23
    bl Leff
    tbnz w0, #31, 4f
    add w0, w0, #1
    add w22, w22, w0, lsl #1
4:  ldr w9, [x19, #HS_SWON]
    ldp w10, w11, [x19, #HS_SWDUR]  ; duration, hand
    cmp w9, #0
    ccmp w10, w22, #0, ne
    ccmp w11, w21, #0, eq
    ldrb w9, [x19, #HS_SWKIND]
    ldr w10, [sp, #56]
    strb w10, [x19, #HS_SWKIND]
    ccmp w9, w10, #0, eq
    b.eq 5f
    str xzr, [x19, #HS_SWOLD]       ; another swing: from the start
5:  stp wzr, w22, [x19, #HS_SWTICKS]
    mov w9, #1
    stp w21, w9, [x19, #HS_SWHAND]
    mov w0, #1
9:  ldp x19, x21, [sp, #16]
    ldp x22, x23, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; Lshows(x0 HS*, w1 hand, x2 SK* held, w3 slot) -> w0 1 when the hand already shows that stack.
; game/items/hand.rs shows_held_stack
Lshows:
    ENTER 64
    mov x19, x0
    mov x21, x2
    mov w1, w1
    add x22, x19, #HS_VIS
    add x22, x22, x1, lsl #5
    ldp w9, w10, [x22]              ; an empty stack is item 0
    cmp w10, #0
    csel w9, w9, wzr, gt
    ldp w11, w12, [x21]
    cmp w12, #0
    csel w11, w11, wzr, gt
    cmp w9, #0
    ccmp w11, #0, #4, ne
    b.eq 5f
    cmp w9, w11
    b.ne 8f
    add x13, x19, #HS_REPL
    ldr w13, [x13, w1, uxtw #2]
    cbnz w13, 1f
    cbnz w1, 7f
    ldr w13, [x19, #HS_SLOT]
    cmp w13, w3
    b.eq 7f
1:  cmp w10, w12
    b.ne 8f
    ldp q0, q1, [x22]               ; equal but for the damage
    stp q0, q1, [sp]
    ldp q0, q1, [x21]
    stp q0, q1, [sp, #32]
    str wzr, [sp, #SK_DAMAGE]
    str wzr, [sp, #32+SK_DAMAGE]
    mov x0, sp
    add x1, sp, #32
    bl _item_same
    b 9f
5:  orr w9, w9, w11
    cbnz w9, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _hand_tick(HS*, const PL*, const IV*, const VT*, s0 ticks the attack strength takes): once per tick, after
; clicks and _vit_tick. LocalPlayer.tick, game/items/hand.rs tick_hand, HandHeights.tick_with
FN _hand_tick
    ENTER 16
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    fmov s8, s0
    ADR x9, em_hands                ; Lrope_own
    str x19, [x9]
    ADR x9, em_handiv               ; Lfish_hand
    str x22, [x9]
    ; the hands follow the view by half
    ldr s9, [x19, #HS_YROT]
    ldr s0, [x21, #PL_YAW]
    fsub s0, s0, s9
    bl Lwrap
    fadd s9, s9, s0
    str s9, [x19, #HS_YROT]
    ldp s0, s1, [x19, #HS_XBOB]
    stp s0, s1, [x19, #HS_XBOBO]
    ldr s2, [x21, #PL_PITCH]
    fmov s4, #0.5
    fsub s2, s2, s0
    fmul s2, s2, s4
    fadd s0, s0, s2
    fsub s3, s9, s1
    fmul s3, s3, s4
    fadd s1, s1, s3
    stp s0, s1, [x19, #HS_XBOB]
    ldrb w9, [x19, #HS_HIT]
    cmp w9, #0
    cset w10, ne
    sub w9, w9, w10
    strb w9, [x19, #HS_HIT]
    ; the swing
    ldr s0, [x19, #HS_SWANIM]
    str s0, [x19, #HS_SWOLD]
    ldr w9, [x19, #HS_SWON]
    movi d0, #0
    cbz w9, 2f
    ldp w10, w11, [x19, #HS_SWTICKS]
    ldr s0, [x19, #HS_SWANIM]
    cmp w11, #0
    b.le 1f
    scvtf s0, w10
    scvtf s1, w11
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
1:  add w12, w10, #1
    str w12, [x19, #HS_SWTICKS]
    cmp w10, w11
    b.le 2f
    str wzr, [x19, #HS_SWON]
    movi d0, #0
2:  str s0, [x19, #HS_SWANIM]
    ; how long the use is: the ticks left when it is first seen, up to the next multiple of 4 (every
    ; vanilla use is one), so it does not matter whether a tick went by before
    ldr w9, [x23, #VT_USETICKS]
    ldr w10, [x19, #HS_LASTUSE]
    str w9, [x19, #HS_LASTUSE]
    cmp w9, w10
    b.le 3f
    add w9, w9, #3
    and w9, w9, #~3
    str w9, [x19, #HS_USEDUR]
3:  ; the stacks
    ldr w24, [x22, #IV_SELECTED]
    add x25, x22, x24, lsl #5      ; main
    ldp w9, w10, [x25]
    cmp w10, #0
    csel w9, w9, wzr, gt
    ldp w10, w11, [x19, #HS_LASTITEM-4]
    str w9, [x19, #HS_LASTITEM]
    ldr w10, [x19, #HS_SWAP]
    add w10, w10, #1
    cmp w9, w11
    csel w10, w10, wzr, eq
    str w10, [x19, #HS_SWAP]
    mov w26, #0                     ; bit per hand that shows something else
    mov w27, #0
4:  bl 8f
    mov x0, x19
    mov w1, w27
    mov x2, x28
    mov w3, w24
    bl Lshows
    cbz w0, 5f
    bl 7f
    b 6f
5:  mov w9, #1
    lsl w9, w9, w27
    orr w26, w26, w9
6:  add w27, w27, #1
    cmp w27, #2
    b.lo 4b
    ; the heights
    ldr s0, [x19, #HS_MAIN]
    ldr s1, [x19, #HS_OFF]
    str s0, [x19, #HS_OLDMAIN]
    str s1, [x19, #HS_OLDOFF]
    movi d7, #0
    fmov s6, #1.0
    FK s5, 0.4
    fneg s4, s5
    ldr w9, [x19, #HS_FLAGS]
    tbz w9, #3, 61f                 ; HF_BUSY
    fsub s0, s0, s5
    fsub s1, s1, s5
    fmax s0, s0, s7
    fmax s1, s1, s7
    fmin s0, s0, s6
    fmin s1, s1, s6
    b 62f
61: ldr w9, [x19, #HS_SWAP]
    add w9, w9, #1
    scvtf s2, w9
    fdiv s2, s2, s8
    fmax s2, s2, s7
    fmin s2, s2, s6
    fmul s3, s2, s2
    fmul s2, s3, s2
    tst w26, #1
    fcsel s2, s7, s2, ne
    tst w26, #2
    fcsel s3, s7, s6, ne
    fsub s2, s2, s0
    fsub s3, s3, s1
    fmax s2, s2, s4
    fmax s3, s3, s4
    fmin s2, s2, s5
    fmin s3, s3, s5
    fadd s0, s0, s2
    fadd s1, s1, s3
62: str s0, [x19, #HS_MAIN]
    str s1, [x19, #HS_OFF]
    mov w27, #0
63: add x9, x19, w27, uxtw #3
    ldr s0, [x9, #HS_MAIN]
    FK s1, 0.1
    fcmp s0, s1
    b.pl 64f
    bl 8f
    bl 7f
64: add w27, w27, #1
    cmp w27, #2
    b.lo 63b
    LEAVE
8:  add x28, x22, #40*SK_SIZE       ; x28 = held stack of hand w27
    cmp w27, #0
    csel x28, x25, x28, eq
    ret
7:  str x30, [sp]                   ; hand w27 shows x28 from now on
    add x0, x19, #HS_VIS
    add x0, x0, x27, lsl #5
    mov x1, x28
    bl _item_copy
    add x9, x19, #HS_REPL
    str wzr, [x9, w27, uxtw #2]
    cbnz w27, 71f
    str w24, [x19, #HS_SLOT]
71: ldr x30, [sp]
    ret

; Lcharged(x0 SK*) -> w0 0 none, 1 arrow, 2 rocket: minecraft:charged_projectiles
Lcharged:
    ENTER 176
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, sp
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    bl _item_comp_get
    cmp w0, #9
    b.ne 9f
    add x0, sp, #32
    mov x1, sp
    bl _nbtr_iter
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 9f
    mov w19, #1
    cmp w0, #10
    b.ne 8f
    add x0, sp, #64
    add x1, sp, #64
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    add x0, sp, #64
    add x1, sp, #96
    mov w2, #80
    bl _nbtr_str
    add x0, sp, #96
    CSTR x1, "minecraft:firework_rocket"
    bl _strcmp
    cmp w0, #0
    cinc w19, w19, eq
8:  mov w0, w19
    LEAVE
9:  mov w0, #0
    LEAVE

.macro FLIP d, s                    ; mirrored for the left hand
    fmul \d, \s, s12
.endm
; the arm: E_VAR is the skin, V_A 1 = the left one. frame_geometry.rs first_person_arm
PFN Lpose_ownarm
    PHIDE head
    PHIDE body
    PHIDE left_leg
    PHIDE right_leg
    PP 9, left_arm
    PP 11, right_arm
    FK s0, -0.1
    VLD s1, A
    fcmp s1, #0.0
    b.ne 1f
    mov x10, x9
    mov x9, x11
    mov x11, x10
    fneg s0, s0
1:  str wzr, [x9, #F_XR*4]
    str wzr, [x9, #F_YR*4]
    str s0, [x9, #F_ZR*4]
    mov w10, #1
    str w10, [x11, #PO_FLAGS]
    PRET
; Lown_arm(s10 swing, s11 inverse height, s12 -1 left or 1 right): player_arm_pose and the arm at E_MX
Lown_arm:
    ENTER
    FK s15, 3.1415927
    fsqrt s13, s10
    fmul s0, s13, s15
    MSIN s14, s0                    ; sin(root pi)
    FK s0, 6.2831855
    fmul s0, s13, s0
    MSIN s13, s0
    fmul s0, s10, s15
    MSIN s2, s0
    FK s0, -0.3
    fmul s0, s0, s14
    FK s1, 0.64000005
    fadd s0, s0, s1
    FLIP s0, s0
    FK s1, 0.4
    fmul s1, s1, s13
    FK s3, 0.6
    fsub s1, s1, s3
    fmsub s1, s11, s3, s1
    FK s3, -0.4
    fmul s2, s2, s3
    FK s3, -0.71999997
    fadd s2, s2, s3
    bl Lmx_move
    FK s0, 45.0
    FLIP s0, s0
    bl Lmx_ry_d
    FK s0, 70.0
    fmul s0, s0, s14
    FLIP s0, s0
    bl Lmx_ry_d
    fmul s0, s10, s10
    fmul s0, s0, s15
    MSIN s1, s0
    fmov s0, #-20.0
    fmul s0, s0, s1
    FLIP s0, s0
    bl Lmx_rz_d
    fneg s0, s12
    FK s1, 3.6
    fmov s2, #3.5
    bl Lmx_move
    FK s0, 120.0
    FLIP s0, s0
    bl Lmx_rz_d
    FK s0, 200.0
    bl Lmx_rx_d
    FK s0, -135.0
    FLIP s0, s0
    bl Lmx_ry_d
    FK s0, 5.6
    FLIP s0, s0
    movi d1, #0
    movi d2, #0
    bl Lmx_move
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

.section __TEXT,__const
.p2align 2
t_drawn:                            ; x y z pitch yaw, how far it is pulled back
    .float -0.2785682, 0.18344387, 0.15731531, -13.935, 35.3, 0.04
    .float -0.4785682, -0.094387, 0.05731531, -11.935, 65.3, 0.04
    .float -0.5, 0.7, 0.1, -55.0, 35.3, 0.2
.text
; Litem_base: T(f 0.56, -0.52 - inverse * 0.6, -0.72)
Litem_base:
    FK s0, 0.56
    FLIP s0, s0
    FK s1, -0.52
    FK s2, 0.6
    fmsub s1, s11, s2, s1
    FK s2, -0.72
    b Lmx_move
; Litem_swing: ItemPose::Swing after the base
Litem_swing:
    ENTER
    FK s15, 3.1415927
    fsqrt s13, s10
    fmul s0, s13, s15
    MSIN s14, s0
    FK s0, 6.2831855
    fmul s0, s13, s0
    MSIN s13, s0
    fmul s0, s10, s15
    MSIN s2, s0
    FK s0, -0.4
    FLIP s0, s0
    fmul s0, s0, s14
    FK s1, 0.2
    fmul s2, s2, s1
    fneg s2, s2
    fmul s1, s1, s13
    bl Lmx_move
    fmul s0, s10, s10
    fmul s0, s0, s15
    MSIN s1, s0
    FK s0, 45.0
    fmov s2, #20.0
    fmsub s0, s1, s2, s0
    FLIP s0, s0
    bl Lmx_ry_d
    fmov s0, #-20.0
    fmul s0, s0, s14
    FLIP s0, s0
    bl Lmx_rz_d
    FK s0, -80.0
    fmul s0, s0, s14
    bl Lmx_rx_d
    FK s0, -45.0
    FLIP s0, s0
    bl Lmx_ry_d
    LEAVE
; Litem_drawn(w0 row of t_drawn, s13 ticks in use, s14 power): bow, crossbow, trident
Litem_drawn:
    ENTER
    ADR x21, t_drawn
    mov w9, #24
    umaddl x21, w0, w9, x21
    ldp s0, s1, [x21]
    FLIP s0, s0
    ldr s2, [x21, #8]
    bl Lmx_move
    ldr s0, [x21, #12]
    bl Lmx_rx_d
    ldr s0, [x21, #16]
    FLIP s0, s0
    bl Lmx_ry_d
    FK s0, -9.785
    FLIP s0, s0
    bl Lmx_rz_d
    FK s15, 0.1
    fcmp s14, s15
    b.le 1f
    fsub s0, s13, s15
    FK s1, 1.3
    fmul s0, s0, s1
    MSIN s1, s0
    fsub s0, s14, s15
    fmul s1, s1, s0
    FK s0, 0.004
    fmul s1, s1, s0
    movi d0, #0
    movi d2, #0
    bl Lmx_move
1:  movi d0, #0
    movi d1, #0
    ldr s2, [x21, #20]
    fmul s2, s2, s14
    bl Lmx_move
    fmov s0, #1.0
    fmov s1, #1.0
    FK s2, 0.2
    fmadd s2, s14, s2, s0
    bl Lmx_scale3
    FK s0, -45.0
    FLIP s0, s0
    bl Lmx_ry_d
    LEAVE
; Litem_eat(s13 ticks left, s14 duration, s8 partial): before the base
Litem_eat:
    ENTER
    fmov s0, #1.0
    fsub s13, s13, s8
    fadd s13, s13, s0               ; time
    fdiv s14, s13, s14              ; fraction
    FK s0, 0.8
    fcmp s14, s0
    b.pl 1f
    fmov s0, #0.25
    fmul s0, s13, s0
    FK s1, 3.1415927
    fmul s0, s0, s1
    MCOS s1, s0
    FK s0, 0.1
    fmul s1, s1, s0
    fabs s1, s1
    movi d0, #0
    movi d2, #0
    bl Lmx_move
1:  fcvt d0, s14
    fmov d1, #27.0
    bl _pow
    fcvt s0, d0
    fmov s15, #1.0
    fsub s15, s15, s0               ; jiggle
    FK s0, 0.6
    fmul s0, s0, s15
    FLIP s0, s0
    fmov s1, #-0.5
    fmul s1, s1, s15
    movi d2, #0
    bl Lmx_move
    FK s0, 90.0
    fmul s0, s0, s15
    FLIP s0, s0
    bl Lmx_ry_d
    fmov s0, #10.0
    fmul s0, s0, s15
    bl Lmx_rx_d
    fmov s0, #30.0
    fmul s0, s0, s15
    FLIP s0, s0
    bl Lmx_rz_d
    LEAVE
; Litem_brush(s13 ticks left, s8 partial): brush_transform
Litem_brush:
    ENTER
    fmov s1, #10.0
    fdiv s0, s13, s1
    frintz s0, s0
    fmsub s0, s0, s1, s13           ; ticks left of this stroke
    fsub s0, s0, s8
    fmov s2, #1.0
    fadd s0, s0, s2
    fdiv s0, s0, s1
    fsub s0, s2, s0
    fadd s0, s0, s0
    FK s1, 3.1415927
    fmul s0, s0, s1
    MCOS s1, s0
    FK s0, 75.0
    fmul s1, s1, s0
    fmov s0, #-15.0
    fadd s15, s0, s1
    fcmp s12, #0.0
    b.mi 1f
    fmov s0, #-0.25
    FK s1, 0.22
    b 2f
1:  FK s0, 0.1
    FK s1, 0.83
2:  FK s2, 0.35
    bl Lmx_move
    FK s0, -80.0
    bl Lmx_rx_d
    FK s0, 90.0
    FLIP s0, s0
    bl Lmx_ry_d
    fmov s0, s15
    bl Lmx_rx_d
    fcmp s12, #0.0
    b.pl 9f
    FK s0, -0.3
    FK s1, 0.22
    FK s2, 0.35
    bl Lmx_move
9:  LEAVE

; Litem_spin(s12 side): first_person.rs ItemPose::SpinAttack
Litem_spin:
    ENTER
    FK s0, -0.4
    FLIP s0, s0
    FK s1, 0.8
    FK s2, 0.3
    bl Lmx_move
    FK s0, 65.0
    FLIP s0, s0
    bl Lmx_ry_d
    FK s0, -85.0
    FLIP s0, s0
    bl Lmx_rz_d
    LEAVE

; Lown_item(x19 HS*, x24 VT*, x26 SK*, w27 hand, s8 partial, s10 swing, s11 inverse height, s12 side):
; item_pose and the item's layers. Swords that block are held like other items
Lown_item:
    ENTER 16
    ADR x25, em_iqx
    ldr w23, [x26, #SK_ITEM]
    mov w9, #64                     ; carried
    mov w10, #32|64                 ; selected, only the main hand
    cmp w27, #0
    csel w9, w9, w10, ne
    csel w9, wzr, w9, ne
    orr w9, w9, #128                ; the camera's own
    str w9, [x25]
    mov w22, #0                     ; projectile in a crossbow
    ldr w9, [x20, #E_CROSSBOW]
    cmp w9, w23
    b.ne 1f
    mov x0, x26
    bl Lcharged
    mov w22, w0
    str w22, [x25, #4]
1:  bl Lfish_rod
    cmp w0, w23
    b.ne 11f
    add x0, x19, #HS_VIS
    mov w1, w27
    ADR x9, _xpl_player_id
    ldr w2, [x9]
    bl Lcast
11: ldr w9, [x24, #VT_USETICKS]
    ldr w10, [x24, #VT_USEHAND]
    cmp w9, #0
    ccmp w10, w27, #0, gt
    b.ne 5f
    ; in use
    ldr w10, [x25]
    orr w10, w10, #1
    str w10, [x25]
    scvtf s13, w9
    str s13, [x25, #16]
    ldr w10, [x19, #HS_USEDUR]
    cmp w10, w9                     ; before the first tick saw it
    csel w10, w10, w9, ge
    sub w9, w10, w9
    scvtf s14, w10
    scvtf s0, w9
    str s0, [x25, #12]
    str s0, [sp]
    ADR x9, em_hitem
    ldp w10, w11, [x9, #HI_SHIELD*4]
    ldp w12, w13, [x9, #HI_SPYGLASS*4]
    cmp w23, w10
    ccmp w23, w11, #4, ne
    ccmp w23, w12, #4, ne
    b.eq 7f                         ; ItemPose::Using
    cmp w23, w13
    b.eq 4f
    ldr w10, [x20, #E_BOW]
    ldr w11, [x20, #E_CROSSBOW]
    ldr w12, [x20, #E_TRIDENT]
    cmp w23, w10
    ccmp w23, w11, #4, ne
    ccmp w23, w12, #4, ne
    b.eq 2f
    mov w0, w23
    bl Lspear_row
    cbz x0, 21f
    mov x21, x0
    fmov s0, #1.0                   ; ticks used
    fsub s13, s13, s8
    fadd s13, s13, s0
    fsub s13, s14, s13
    movi d11, #0                    ; how far the hand has come up does not matter
    bl Litem_base
    movi d1, #0                     ; ticks since it hit
    ldrb w9, [x19, #HS_HIT]
    cbz w9, 22f
    mov w10, #11
    sub w9, w10, w9
    scvtf s1, w9
    fadd s1, s1, s8
22: mov x0, x21
    fmov s0, s13
    bl Lspear_held
    b 8f
21: bl Litem_eat
    b 7f
4:  bl Litem_base
    bl Litem_brush
    b 8f
2:  fsub s13, s13, s8               ; ticks used
    fmov s0, #1.0
    fadd s13, s13, s0
    fsub s13, s14, s13
    cmp w23, w11
    b.eq 3f
    mov w28, #2
    fmov s0, #10.0
    fdiv s14, s13, s0
    cmp w23, w12
    b.eq 31f
    mov w28, #0
    fmov s0, #20.0
    fdiv s0, s13, s0
    fmul s1, s0, s0
    fadd s0, s0, s0
    fadd s0, s1, s0
    fmov s1, #3.0
    fdiv s14, s0, s1
    b 31f
3:  cbnz w22, 5f
    mov w28, #1
    mov x0, x26                     ; 25 ticks, 5 less per level
    CSTR x1, "minecraft:quick_charge"
    bl _item_ench_level
    mov w9, #25
    sub w9, w9, w0
    sub w9, w9, w0, lsl #2
    mov w10, #1
    cmp w9, #1
    csel w9, w9, w10, gt
    scvtf s1, w9
    fdiv s14, s13, s1
    ldr s0, [sp]
    fdiv s0, s0, s1
    str s0, [x25, #8]
31: fmov s0, #1.0
    fmin s14, s14, s0
    bl Litem_base
    mov w0, w28
    bl Litem_drawn
    b 8f
5:  ldr w9, [x20, #E_CROSSBOW]
    cmp w9, w23
    b.eq 51f
    mov x0, sp                      ; itemuse.s: a Riptide spin holds it like a fork
    bl _iu_state
    ldr w9, [sp]
    cmp w9, #4
    b.ne 51f
    bl Litem_base
    bl Litem_spin
    b 8f
51: bl Litem_base
    ldrb w9, [x19, #HS_SWKIND]
    ldr w10, [x19, #HS_SWON]
    ldr w11, [x19, #HS_SWHAND]
    cmp w9, #2
    ccmp w10, #0, #4, eq
    ccmp w11, w27, #0, ne
    b.ne 52f
    bl Lspear_jab
    b 53f
52: bl Litem_swing
53:
    cbz w22, 8f                     ; a charged crossbow is held aside
    cbnz w27, 8f
    FK s0, 0.001
    fcmp s10, s0
    b.pl 8f
    FK s0, -0.641864
    FLIP s0, s0
    movi d1, #0
    movi d2, #0
    bl Lmx_move
    fmov s0, #10.0
    FLIP s0, s0
    bl Lmx_ry_d
    b 8f
7:  bl Litem_base
8:  ADR x0, em_hmx
    add x0, x0, x27, lsl #6
    bl Lmx_push
    fcmp s12, #0.0
    mov w1, #3                      ; first person, right
    mov w9, #2
    csel w1, w9, w1, mi
    mov x0, x26
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
    LEAVE

; _entm_build_hand(x0 FP*, x1 EV *buf, w2 quads that fit, x3 const HS*, x4 const EMC* or 0, x5 const PL*,
; x6 const VT*, s0 partial tick) -> w0 quads: both hands with what they hold, in the world's axes relative to
; the camera. For first person only, and not while a spyglass is used. The light is EMC's.
; frame_geometry.rs hand_geometry
FN _entm_build_hand
    ENTER 80
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 98f
    mov x19, x3
    mov x24, x6
    mov x25, x5
    fmov s8, s0
    ldr w9, [x19, #HS_FLAGS]
    tbnz w9, #2, 98f                ; HF_HIDDEN
    ldp d16, d17, [x0, #FP_CAMX]
    ldr d18, [x0, #FP_CAMZ]
    bl Lbegin
    ADR x21, em_en
    str x21, [x20, #E_EN]
    add x0, x19, #HS_UUID
    mov w1, #1
    bl Lwear
    ADR x9, em_hmx
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    stp q0, q0, [x9, #64]
    stp q0, q0, [x9, #96]
    ; HandSway.to_world: the view turned back, then a tenth of what the hands lag behind
    add x0, sp, #16
    ldr s0, [x25, #PL_PITCH]
    ldr s1, [x25, #PL_YAW]
    ADR x9, _whx_hand                   ; in a wormhole's throat the camera has turned and he has not (whcross.s)
    ldp s2, s3, [x9]
    fadd s0, s0, s2
    fadd s1, s1, s3
    bl _mat_view
    add x0, sp, #16
    ld4 {v0.4s-v3.4s}, [x0]
    add x9, x20, #E_MX
    st1 {v0.4s-v3.4s}, [x9]
    ldp s0, s1, [x19, #HS_XBOB]
    ldp s2, s3, [x19, #HS_XBOBO]
    fsub s0, s0, s2
    fsub s1, s1, s3
    fmadd s0, s0, s8, s2
    fmadd s13, s1, s8, s3
    ldr s1, [x25, #PL_PITCH]
    fsub s0, s1, s0
    FK s14, 0.1
    fmul s0, s0, s14
    bl Lmx_rx_d
    ldr s0, [x25, #PL_YAW]
    fsub s0, s0, s13
    bl Lwrap
    fmul s0, s0, s14
    bl Lmx_ry_d
    add x0, sp, #16
    bl Lmx_push
    ; SwingState.animation
    ldp s0, s1, [x19, #HS_SWOLD]
    fmov s2, #1.0
    fadd s2, s1, s2
    fcmp s1, s0
    fcsel s1, s1, s2, ge
    fsub s1, s1, s0
    fmadd s9, s1, s8, s0
    bl Lhands_shown
    str w0, [sp]
    mov w27, #0
1:  ldr w9, [sp]
    lsr w9, w9, w27
    tbz w9, #0, 8f
    add x26, x19, #HS_VIS
    add x26, x26, x27, lsl #5
    ldr w9, [x19, #HS_SWHAND]
    ldr w10, [x19, #HS_SWON]
    cmp w10, #0
    csel w9, w9, wzr, ne
    movi d0, #0
    cmp w9, w27
    fcsel s10, s9, s0, eq
    add x9, x19, w27, uxtw #3
    ldp s0, s1, [x9, #HS_MAIN]      ; now, before
    fsub s0, s0, s1
    fmadd s0, s0, s8, s1
    fmov s1, #1.0
    fsub s11, s1, s0
    ldr w9, [x19, #HS_FLAGS]
    and w9, w9, #HF_LEFT
    cmp w9, w27                     ; left = lefty != off hand
    fmov s12, #1.0
    fneg s0, s12
    fcsel s12, s12, s0, eq
    add x0, sp, #16
    bl Lmx_pop
    ldp w9, w10, [x26]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.eq 5f
    ADR x10, em_hitem
    add x10, x10, #HI_SPEAR*4
    mov w11, #N_HITEMS-HI_SPEAR
2:  ldr w12, [x10], #4
    cmp w12, w9
    b.eq 3f
    subs w11, w11, #1
    b.ne 2b
    b 4f
3:  FK s0, 1.95                     ; swap_animation_scale of the spears' item definitions
    fmul s11, s11, s0
4:  bl Lown_map                     ; mapdraw.inc
    cbnz w0, 8f
    bl Lown_item
    b 8f
5:  cbnz w27, 8f                    ; only the main hand shows its bare arm
    ldr w9, [x19, #HS_FLAGS]
    tbnz w9, #1, 8f
    bl Lown_arm
8:  add w27, w27, #1
    cmp w27, #2
    b.lo 1b
    ldr w0, [x20, #E_COUNT]
    LEAVE
98: mov w0, #0
    LEAVE

; Lhands_shown(x19 HS*, x24 VT*) -> w0 bit 0 main hand, bit 1 off hand. first_person.rs hands_to_render
Lhands_shown:
    ENTER
    ldr w21, [x20, #E_BOW]
    ldr w22, [x20, #E_CROSSBOW]
    ldr w25, [x19, #HS_VIS+SK_ITEM]
    ldr w26, [x19, #HS_VIS+SK_SIZE+SK_ITEM]
    cmp w25, w21
    ccmp w25, w22, #4, ne
    ccmp w26, w21, #4, ne
    ccmp w26, w22, #4, ne
    b.ne 7f
    ldr w9, [x24, #VT_USETICKS]
    ldr w27, [x24, #VT_USEHAND]
    cmp w9, #0
    b.gt 2f
    add x0, x19, #HS_VIS            ; nothing in use: a loaded crossbow hides the off hand
    mov w9, w25
    b 3f
2:  cmp w27, #0
    csel w9, w25, w26, eq
    cmp w9, w21
    ccmp w9, w22, #4, ne
    b.ne 4f
    mov w0, #1
    lsl w0, w0, w27
    LEAVE
4:  cbnz w27, 7f
    add x0, x19, #HS_VIS+SK_SIZE
    mov w9, w26
3:  cmp w9, w22
    b.ne 7f
    bl Lcharged
    cbz w0, 7f
    mov w0, #1
    LEAVE
7:  mov w0, #3
    LEAVE

; _entm_hand_at(w0 hand, float out[16]) -> w0 1: the matrix its item was last drawn with, before the item
; model's own transform; 0 when it held none
FN _entm_hand_at
    and w0, w0, #1
    ADR x9, em_hmx
    add x9, x9, x0, lsl #6
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x1]
    stp q2, q3, [x1, #32]
    ldr s0, [x9, #60]
    fcmp s0, #0.0
    cset w0, ne
    ret

; ---------------------------------------------------------------- the view of the hands
; _entm_bob(float out[16], x1 const VT* or 0, s0 s1 walked distance a tick ago and now, s2 s3 bob a tick ago and
; now, s4 partial tick, s5 direction of the last hit in degrees): what goes between projection and view, for
; the world and the hands alike. The distance grows by 0.6 per block. x1 0: no tilt from being hurt.
; horizon-client-render/src/camera.rs bob_matrix, bob_hurt, bob_view
FN _entm_bob
    ENTER 80
    ADR x20, em
    mov x19, x0
    mov x21, x1
    fmov s8, s4
    fmov s9, s5
    fsub s0, s1, s0
    fmadd s10, s0, s4, s1
    fneg s10, s10                   ; walk
    fsub s3, s3, s2
    fmadd s11, s3, s4, s2           ; bob
    mov x0, sp                      ; whoever is drawing keeps its matrix
    bl Lmx_push
    add x9, x20, #E_MX
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    fmov s0, #1.0
    str s0, [x9]
    str s0, [x9, #20]
    str s0, [x9, #40]
    str s0, [x9, #60]
    cbz x21, 3f
    ldr s0, [x21, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 1f
    ldr w9, [x21, #VT_DEATHTIME]
    scvtf s0, w9
    fadd s0, s0, s8
    fmov s1, #20.0
    fmin s0, s0, s1
    FK s1, 200.0
    fadd s0, s0, s1
    FK s1, 8000.0
    fdiv s0, s1, s0
    FK s1, 40.0
    fsub s0, s1, s0
    bl Lmx_rz_d
1:  ldr w9, [x21, #VT_HURTTIME]
    scvtf s0, w9
    fsub s0, s0, s8
    fcmp s0, #0.0
    b.lt 3f
    fmov s1, #10.0                  ; hurtDuration
    fdiv s0, s0, s1
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s1, 3.1415927
    fmul s0, s0, s1
    MSIN s12, s0
    fneg s0, s9
    bl Lmx_ry_d
    fmov s0, #-14.0
    fmul s0, s0, s12
    bl Lmx_rz_d
    fmov s0, s9
    bl Lmx_ry_d
3:  FK s0, 3.1415927
    fmul s12, s10, s0
    MSIN s13, s12
    fmul s13, s13, s11
    MCOS s14, s12
    fmul s14, s14, s11
    fmov s0, #0.5
    fmul s0, s13, s0
    fabs s1, s14
    fneg s1, s1
    movi d2, #0
    bl Lmx_move
    fmov s0, #3.0
    fmul s0, s13, s0
    bl Lmx_rz_d
    FK s0, 0.2
    fsub s0, s12, s0
    MCOS s1, s0
    fmul s0, s1, s11
    fabs s0, s0
    fmov s1, #5.0
    fmul s0, s0, s1
    bl Lmx_rx_d
    mov x0, x19
    bl Lmx_push
    mov x0, sp
    bl Lmx_pop
    LEAVE

; _entm_hand_view(float out[16], x1 bob matrix, x2 view matrix, s0 aspect, s1 far, s2 field of view in degrees:
; 70, 60 with the eyes in water or lava): FP_HANDVP. camera.rs hand_projection, gfx.rs hand_view_proj
FN _entm_hand_view
    ENTER 64
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ADR x9, em_viewasp
    str s0, [x9]
    stp s1, s2, [sp]
    ADR x0, em_handview
    bl _mat_mul
    ldp s1, s2, [sp]
    ADR x9, em_viewasp
    ldr s0, [x9]
    fmov s3, s1
    fmov s1, s0
    FK s0, 0.017453292
    fmul s0, s2, s0
    FK s2, 0.05
    mov x0, sp
    bl _mat_perspective
    mov x0, sp
    mov x1, sp
    mov x2, x21
    bl _mat_mul
    mov x0, x19
    mov x1, sp
    mov x2, x22
    bl _mat_mul
    LEAVE

.zerofill __DATA,__bss,em_handview,64,4       ; bob * view of this frame, no scale in it
.zerofill __DATA,__bss,em_viewasp,4,2
.section __TEXT,__const
.p2align 4
em_items3d: .float -0.93343929, -0.26269471, -0.24430018, 0, -0.10357137, -0.97660684, 0.18844643, 0  ; item_render/gui.rs items_3d_lights
.text
.p2align 2
; _entm_build_shown(x0 FP*, x1 EV *buf, w2 quads that fit, x3 const SK*, s0 how far 0..1, s1, s2 where it flies -1..1) -> w0 quads:
; the item that saved the player, in the hands' projection but without their bobbing, full light. After _entm_hand_view.
; item_activation.rs animation_pose, game/items/totem.rs item_activation_geometry
FN _entm_build_shown
    ENTER
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 98f
    mov x24, x3
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    ldp d16, d17, [x0, #FP_CAMX]
    ldr d18, [x0, #FP_CAMZ]
    ADR x19, em_en
    mov x3, x19
    mov x4, #0
    bl Lbegin
    str x19, [x20, #E_EN]
    ADR x9, em_handview             ; turned back: rows become columns
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    movi v6.4s, #0
    zip1 v4.4s, v0.4s, v2.4s
    zip2 v5.4s, v0.4s, v2.4s
    zip1 v7.4s, v1.4s, v6.4s
    zip2 v16.4s, v1.4s, v6.4s
    zip1 v20.4s, v4.4s, v7.4s
    zip2 v21.4s, v4.4s, v7.4s
    zip1 v22.4s, v5.4s, v16.4s
.macro BACK d, s
    fmul \d\().4s, v20.4s, \s\().s[0]
    fmla \d\().4s, v21.4s, \s\().s[1]
    fmla \d\().4s, v22.4s, \s\().s[2]
.endm
    BACK v23, v3
    fneg v23.4s, v23.4s
    fmov s0, #1.0
    mov v23.s[3], v0.s[0]
    ADR x10, em_items3d
    ldp q0, q1, [x10]
    BACK v24, v0
    BACK v25, v1
    stp q24, q25, [x20, #E_L0]
    stp q20, q21, [x20, #E_MX]
    stp q22, q23, [x20, #E_MX+32]
    fmul s1, s8, s8                 ; t2
    fmul s2, s8, s1                 ; t3
    FK s3, 10.25
    fmul s3, s3, s2
    fmul s3, s3, s1
    FK s4, 24.95
    fmul s4, s4, s1
    fmul s4, s4, s1
    fsub s3, s3, s4
    FK s4, 25.5
    fmul s4, s4, s2
    fadd s3, s3, s4
    FK s4, 13.8
    fmul s4, s4, s1
    fsub s3, s3, s4
    fmov s4, #4.0
    fmul s4, s4, s8
    fadd s3, s3, s4
    FK s4, 3.1415927
    fmul s11, s3, s4
    MSIN s12, s11
    fadd s1, s11, s11
    MSIN s2, s1
    fabs s2, s2                     ; swing
    FK s3, 0.3
    fmul s0, s9, s3
    ADR x9, em_viewasp
    ldr s4, [x9]
    fmul s0, s0, s4
    fmul s0, s0, s2
    fmul s1, s10, s3
    fmul s1, s1, s2
    fmov s3, #9.0
    fmov s4, #-10.0
    fmadd s2, s3, s12, s4
    bl Lmx_move
    FK s0, 0.8
    bl Lmx_scale
    FK s0, 900.0
    fabs s1, s12
    fmul s0, s0, s1
    bl Lmx_ry_d
    fmov s1, #8.0
    fmul s1, s8, s1
    MCOS s2, s1
    fmov s0, #6.0
    fmul s8, s2, s0
    fmov s0, s8
    bl Lmx_rx_d
    fmov s0, s8
    bl Lmx_rz_d
    mov x0, x24
    mov w1, #7                      ; fixed
    bl Litem_layers
    cbz w0, 98f
    mov w1, #0xff
    bl Lil_draw
    ldr w0, [x20, #E_COUNT]
    LEAVE
98: mov w0, #0
    LEAVE

; Where itemuse.s is not in the build nobody spins
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop                             ; the linker takes the first label of a section as a strong one
.globl _iu_state
.weak_definition _iu_state
_iu_state:
    stp xzr, xzr, [x0]
    ret
.text
.p2align 2
; ================================================================ block entities with a state of their own
; Signs' text, bells, lids of chests and shulker boxes. crates/horizon-client-render/src: signs.rs,
; block_entity_render.rs (Kind::Sign, sign_text_calls, emit_text, Kind::Bell), block_entity_anim.rs (ChestLid,
; Shulker, Bell). Boards of signs, frames of bells and beds are block models: the section mesh draws them.

; gui.s, text.s, blockent.s and model.s are asked by name. The fallbacks let a program without them link.
; Why another section: see WEAK in gui.s
.section __TEXT,__fallback,regular,pure_instructions
entm_weak:
    nop
.macro WEAKFN name, value
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
    mov x0, #\value
    mov w1, #0
    ret
.endm
    WEAKFN _gui_begin, 0
    WEAKFN _text_wrap, 0
    WEAKFN _text_line, 0
    WEAKFN _text_line_width, 0
    WEAKFN _be_sign_line, 0
    WEAKFN _be_sign_style, 0
    WEAKFN _model_tile_find, -1
    WEAKFN _veh_cart_pose, 0
    WEAKFN _mount_draw, 0
    WEAKFN _veh_of, 0
    WEAKFN _play_ent, 0
.text
.comm _ride_list, 8, 3               ; ridewire.s: RD*, who sits on what in a server's world
.set GU_KEPT, 112                   ; gui.s: GU up to its stack
.comm _gui, GU_KEPT, 4
.set LAY_GUI, 1<<28                 ; world.metal: the GUI atlas, uv 0..1
.set GUI_SIDE, 2048                 ; gui.s AT_SIZE
.set WL_SIZE, 24                    ; text.s TL
.set SG_CAP, 256                    ; quads of one line

.set BK2_NONE, 1                    ; what a block is, by its id
.set BK2_BELL, 2
.set BK2_CHEST, 3
.set BK2_BOX, 4
.set BK2_SIGN, 8                    ; + 1 on a wall, + 2 hanging
.set BK2_SKULL, 16                  ; argument: SKT_*, + 8 on a wall
.set BK2_BANNER, 17                 ; dye, + 16 on a wall
.set BK2_POT, 18
.set BK2_CONDUIT, 19
.set BK2_TABLE, 20
.set BK2_LECTERN, 21
.set BK2_STATUE, 22                 ; how oxidised
.set BK2_SPAWNER, 23                ; a trial spawner too
.set BK2_VAULT, 24
.set BK2_CAMP, 25
.set BK2_SHELF, 26
.set BK2_BRUSH, 27
.zerofill __DATA,__bss,em_bekind,4096,4
.zerofill __DATA,__bss,em_bearg,4096,4
.zerofill __DATA,__bss,em_guikeep,GU_KEPT,4
.zerofill __DATA,__bss,em_line,SG_CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,em_at,16,4   ; f32[3] where the thing being drawn is, relative to the camera
.zerofill __DATA,__bss,em_fire,8,2  ; tile ids + 1 of fire_0 and fire_1, 0 = not asked yet

; BA: a block entity that moves
.set BA_POS, 0                      ; i32[3]
.set BA_KIND, 12                    ; u32 BK2_*, 0 = free
.set BA_NOW, 16                     ; f32 how far it is open
.set BA_OLD, 20                     ; a tick ago
.set BA_STATE, 24                   ; chest: 1 should be open. box: 1 opening, 2 open, 3 closing. bell: direction
.set BA_TICKS, 28                   ; bell
.set BA_ROT, 32                     ; conduit: f32. The table's book:
.set BA_FLIP, 32                    ; f32 page now, before, wanted, speed
.set BA_OFLIP, 36
.set BA_FLIPT, 40
.set BA_FLIPA, 44
.set BA_TURN, 48                    ; f32 where it looks now, before, wanted
.set BA_OTURN, 52
.set BA_TTURN, 56
.set BA_SEEN, 60                    ; ticks since it was drawn, for BK2_SKULL and above
.set BA_SIZE, 64
.set BA_N, 128
.zerofill __DATA,__bss,em_ba,BA_N*BA_SIZE,4

.section __TEXT,__const
.p2align 2
; signs.rs DYE_TEXT: DyeColor.getTextColor
t_dyetext:
    .long 0xFFFFFF, 0xFF681F, 0xFF00FF, 0x9AC0CD, 0xFFFF00, 0xBFFF00, 0xFF69B4, 0x808080
    .long 0xD3D3D3, 0x00FFFF, 0xA020F0, 0x0000FF, 0x8B4513, 0x00FF00, 0xFF0000, 0x000000
.text

; Lbekind(w0 block id) -> w0 BK2_*. Its argument is in em_bearg
Lbekind:
    ENTER 16
    mov w19, w0
    mov w0, #BK2_NONE
    cmp w19, #4096
    b.hs 9f
    ADR x21, em_bekind
    ldrb w0, [x21, w19, uxtw]
    cbnz w0, 9f
    mov w22, #BK2_NONE
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    ldr x9, [sp]
    mov w10, #BK_SIZE
    umull x11, w19, w10
    add x12, x11, #BK_SIZE
    cmp x12, x9
    b.hi 8f
    ldr w0, [x0, x11]               ; BK_NAME
    bl _pack_str
    mov x23, x0
    CSTR x1, "minecraft:bell"
    bl _strcmp
    mov w22, #BK2_BELL
    cbz w0, 8f
    ADR x10, em_boxid
    mov w9, #0
1:  ldr w11, [x10, w9, uxtw #2]
    cmp w11, w19
    b.eq 2f
    add w9, w9, #1
    cmp w9, #N_BOXES
    b.lo 1b
    mov x0, x23
    bl Lbename
    mov w22, w0
    ADR x9, em_bearg
    strb w1, [x9, w19, uxtw]
    cmp w22, #BK2_NONE
    b.ne 8f
    mov x0, x23
    bl _strlen
    cmp x0, #5
    b.lo 8f
    add x0, x23, x0
    sub x0, x0, #5
    CSTR x1, "_sign"
    bl _strcmp
    cbnz w0, 8f
    mov w22, #BK2_SIGN
    mov x0, x23
    CSTR x1, "_wall_"
    bl _strstr
    cmp x0, #0
    cinc w22, w22, ne
    mov x0, x23
    CSTR x1, "_hanging_sign"
    bl _strstr
    cbz x0, 8f
    add w22, w22, #2
    b 8f
2:  cmp w9, #N_CHESTS
    mov w10, #BK2_CHEST
    mov w11, #BK2_BOX
    csel w22, w10, w11, lo
8:  strb w22, [x21, w19, uxtw]
    mov w0, w22
9:  LEAVE

; Lba(x0 const i32 pos[3], w1 1 = make one) -> x0 its BA or 0. Leaf
Lba:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    ADR x12, em_ba
    mov x13, #0                     ; a free one
    mov w14, #BA_N
1:  ldr w15, [x12, #BA_KIND]
    cbz w15, 2f
    ldp w16, w17, [x12, #BA_POS]
    cmp w16, w9
    ccmp w17, w10, #0, eq
    ldr w16, [x12, #BA_POS+8]
    ccmp w16, w11, #0, eq
    b.ne 3f
    mov x0, x12
    ret
2:  cmp x13, #0
    csel x13, x12, x13, eq
3:  add x12, x12, #BA_SIZE
    subs w14, w14, #1
    b.ne 1b
    cmp w1, #0
    csel x0, x13, xzr, ne
    cbz x0, 4f
    stp w9, w10, [x0, #BA_POS]
    str w11, [x0, #BA_POS+8]
    stp xzr, xzr, [x0, #BA_NOW]
    stp xzr, xzr, [x0, #BA_ROT]
    stp xzr, xzr, [x0, #BA_ROT+16]
4:  ret

; _entm_block_event(const i32 pos[3], w1 block id, w2 a, w3 b) -> w0 1 if it moves something here. The block
; events of chests and shulker boxes (1, how many look inside), bells (1, direction it was hit from) and
; decorated pots (1, 0 something went in, 1 it did not fit)
FN _entm_block_event
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    cmp w21, #1
    b.ne 8f
    mov w0, w20
    bl Lbekind
    mov w23, w0
    cmp w23, #BK2_BELL
    b.lo 8f
    cmp w23, #BK2_BOX
    b.ls 1f
    cmp w23, #BK2_POT
    b.ne 8f
    cmp w22, #1
    b.hi 8f
1:  mov x0, x19
    mov w1, #1
    bl Lba
    cbz x0, 8f
    str w23, [x0, #BA_KIND]
    str wzr, [x0, #BA_SEEN]
    cmp w23, #BK2_CHEST
    b.eq 2f
    cmp w23, #BK2_BOX
    b.eq 3f
    str w22, [x0, #BA_STATE]
    str wzr, [x0, #BA_TICKS]
    b 7f
2:  cmp w22, #0
    cset w9, gt
    str w9, [x0, #BA_STATE]
    b 7f
3:  cmp w22, #1                     ; a second player changes nothing
    b.hi 7f
    mov w9, #3
    csel w9, w9, w22, ne
    str w9, [x0, #BA_STATE]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _entm_be_tick(const PL* or 0): one game tick for everything _entm_block_event has set going and for what moves on
; its own. The book of an enchanting table looks at that player, and
; a guardian's beam on the local player ends there: the PL stays in use until _entm_be_clear
FN _entm_be_tick
    stp x29, x30, [sp, #-16]!
    ADR x9, em_player               ; a guardian's beam may end there
    str x0, [x9]
    bl Lbe_tick2
    bl Lfy_tick
    ldp x29, x30, [sp], #16
    ADR x9, em_ba
    mov w10, #BA_N
    FK s3, 0.1
    fmov s4, #1.0
    movi d5, #0
1:  ldr w11, [x9, #BA_KIND]
    cbz w11, 9f
    cmp w11, #BK2_BOX
    b.hi 9f
    ldr w12, [x9, #BA_STATE]
    ldr s0, [x9, #BA_NOW]
    cmp w11, #BK2_CHEST
    b.eq 3f
    b.hi 5f
    ldr w12, [x9, #BA_TICKS]
    add w12, w12, #1
    str w12, [x9, #BA_TICKS]
    cmp w12, #50
    b.hs 8f
    b 9f
3:  str s0, [x9, #BA_OLD]           ; chest
    cbnz w12, 4f
    fcmp s0, #0.0
    b.ls 8f
    fsub s0, s0, s3
    fmax s0, s0, s5
    str s0, [x9, #BA_NOW]
    b 9f
4:  fadd s0, s0, s3
    fmin s0, s0, s4
    str s0, [x9, #BA_NOW]
    b 9f
5:  str s0, [x9, #BA_OLD]           ; box
    cmp w12, #2
    b.eq 7f
    b.hi 6f
    cbz w12, 8f
    fadd s0, s0, s3
    fcmp s0, s4
    b.lt 65f
    fmov s0, s4
    mov w12, #2
    b 65f
6:  fsub s0, s0, s3
    fcmp s0, #0.0
    b.gt 65f
    movi d0, #0
    mov w12, #0
65: str s0, [x9, #BA_NOW]
    str w12, [x9, #BA_STATE]
    b 9f
7:  str s4, [x9, #BA_NOW]
    b 9f
8:  str wzr, [x9, #BA_KIND]         ; at rest
9:  add x9, x9, #BA_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; _entm_be_clear(): forgets them all, for leaving a world
FN _entm_be_clear
    stp x29, x30, [sp, #-16]!
    bl Lcg_clear
    bl Lfy_clear
    ldp x29, x30, [sp], #16
    ADR x0, em_lvl
    str xzr, [x0]
    ADR x0, em_player
    str xzr, [x0]
    ADR x0, em_ba
    mov w1, #0
    mov x2, #BA_N*BA_SIZE
    b _memset

; _entm_be_open(const i32 pos[3], s0 partial tick) -> s0 how far the chest or box there is open, 0..1
FN _entm_be_open
    stp x29, x30, [sp, #-16]!
    mov w1, #0
    bl Lba
    movi d1, #0
    cbz x0, 1f
    ldr w9, [x0, #BA_KIND]
    cmp w9, #BK2_CHEST
    b.lo 1f
    cmp w9, #BK2_BOX
    b.hi 1f
    ldp s2, s3, [x0, #BA_NOW]
    fsub s2, s2, s3
    fmadd s1, s0, s2, s3
1:  fmov s0, s1
    ldp x29, x30, [sp], #16
    ret

; _entm_build_be(x0 FP*, x1 EV *buf, w2 quads that fit, x3 const BE*, s0 partial tick, x4 const EMC* or 0) -> w0
; quads: the text of a sign, the bell in its frame, a chest or shulker box as far open as its block events say,
; skulls, banners, decorated pots, conduits, the books of enchanting tables and lecterns, copper golem statues. 0
; for all others, and beyond 64 blocks (block_entity_render.rs VIEW_DISTANCE)
FN _entm_build_be
    ENTER 32
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 8f
    mov x19, x3
    stp x0, x1, [sp]
    str x4, [sp, #16]
    str w2, [sp, #24]
    fmov s8, s0
    ldr w0, [x19, #BE_STATE]
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    mov w0, w24
    bl Lbekind
    mov w23, w0
    cmp w23, #BK2_NONE
    b.eq 8f
    ldp w9, w10, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS+8]
    scvtf d16, w9
    scvtf d17, w10
    scvtf d18, w11
    ldr x0, [sp]                    ; from its middle to the camera
    ldp d1, d2, [x0, #FP_CAMX]
    ldr d3, [x0, #FP_CAMZ]
    fmov d4, #0.5
    fadd d5, d16, d4
    fadd d6, d17, d4
    fadd d7, d18, d4
    fsub d5, d5, d1
    fsub d6, d6, d2
    fsub d7, d7, d3
    fmul d9, d5, d5
    fmadd d9, d6, d6, d9
    fmadd d9, d7, d7, d9
    mov w9, #4096
    scvtf d1, w9
    fcmp d9, d1
    b.gt 8f
    cmp w23, #BK2_SPAWNER
    b.lo 11f
    mov x0, sp
    cmp w23, #BK2_CAMP
    b.hs 12f
    bl Lcage_be
    LEAVE
12: bl Lfood_be
    LEAVE
11: ldr x1, [sp, #8]
    ldr w2, [sp, #24]
    ldr x4, [sp, #16]
    fmov s0, s8
    bl Lbegin
    cmp w23, #BK2_SKULL
    b.lo 1f
    ADR x9, em_bearg
    ldrb w1, [x9, w24, uxtw]
    mov w0, w23
    bl Lbe_more
    b 7f
1:  cmp w23, #BK2_SIGN
    b.lo 2f
    mov x0, x19
    mov w1, w23
    mov w9, #256
    scvtf d1, w9
    fcmp d9, d1
    cset w2, mi
    bl Lsign
    b 7f
2:  mov x24, x19
    ADR x19, em_en
    str x19, [x20, #E_EN]
    add x0, x24, #BE_POS
    cmp w23, #BK2_BELL
    b.eq 3f
    fmov s0, s8
    bl _entm_be_open
    ldr w0, [x24, #BE_STATE]
    bl Lchest_state
    b 7f
3:  mov w1, #0
    bl Lba
    movi d10, #0                    ; no swing
    mov w9, #-1
    cbz x0, 4f
    ldr w9, [x0, #BA_KIND]
    cmp w9, #BK2_BELL
    mov w9, #-1
    b.ne 4f
    ldr w10, [x0, #BA_TICKS]
    scvtf s10, w10
    fadd s10, s10, s8
    ldr w9, [x0, #BA_STATE]
4:  VST s10, A
    str w9, [x19, #ED_D0]
    CSTR x0, "bell#main"
    CSTR x1, "bell/bell_body"
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_bell
    bl Lobj
7:  ldr w0, [x20, #E_COUNT]
    LEAVE
8:  mov w0, #0
    LEAVE

; BellModel.setupAnim: A = ticks since it was hit, D0 the direction, -1 at rest
PFN Lpose_bell
    VLD s8, A
    FK s0, 3.1415927
    fdiv s0, s8, s0
    MSIN s0, s0
    fmov s1, #3.0
    fdiv s1, s8, s1
    fmov s2, #4.0
    fadd s1, s1, s2
    fdiv s0, s0, s1
    fneg s1, s0
    movi d2, #0                     ; x
    movi d3, #0                     ; z
    ldr w9, [x19, #ED_D0]
    cmp w9, #2                      ; north
    fcsel s2, s1, s2, eq
    cmp w9, #3
    fcsel s2, s0, s2, eq
    cmp w9, #4                      ; west
    fcsel s3, s0, s3, eq
    cmp w9, #5
    fcsel s3, s1, s3, eq
    PSET bell_body, XR, s2
    PSET bell_body, ZR, s3
    PRET

; Lsign(x0 BE*, w1 BK2_SIGN + 1 wall + 2 hanging, w2 1 = less than 16 blocks away): both sides at E_MX
.set LS_BASE, 0                     ; f32[16]
.set LS_TL, 64
.set LS_COLOR, 96                   ; 0xAABBGGRR
.set LS_OUTLINE, 100                ; 0 = none
.set LS_LIGHT, 104
.set LS_ANGLE, 108
Lsign:
    ENTER 112
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov x0, sp
    bl Lmx_push
    ldr w0, [x19, #BE_STATE]
    tbz w21, #0, 1f
    bl Lfacing                      ; on a wall: Direction.toYRot
    ADR x9, t_chestyaw
    ldr s8, [x9, w0, uxtw #2]
    b 3f
1:  CSTR x1, "rotation"
    bl _st_get_str
    mov w9, #0
    cbz x0, 2f
11: ldrb w10, [x0], #1
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 2f
    mov w11, #10
    madd w9, w9, w11, w10
    b 11b
2:  scvtf s8, w9
    FK s0, 0.3926991                ; 22.5 degrees
    fmul s8, s8, s0
3:  fneg s8, s8
    mov w23, #0                     ; 0 front, 1 back
4:  mov w24, #0
41: mov x0, x19                     ; a side without text is skipped
    mov w1, w23
    mov w2, w24
    bl _be_sign_line
    cbz x0, 42f
    ldrb w9, [x0]
    cbnz w9, 43f
42: add w24, w24, #1
    cmp w24, #4
    b.lo 41b
    b 8f
43: mov x0, sp
    bl Lmx_pop
    tbz w21, #1, 5f
    ; HangingSignRenderer.textTransformation
    MOVE 0.5, 0.9375, 0.5
    fmov s0, s8
    bl Lmx_ry
    MOVE 0, -0.3125, 0
    cbz w23, 44f
    SPIN y, 3.1415927
44: MOVE 0, -0.32, 0.073
    FK s0, 0.0140625
    b 6f
5:  ; StandingSignRenderer.textTransformation
    MOVE 0.5, 0.5, 0.5
    fmov s0, s8
    bl Lmx_ry
    tbz w21, #0, 51f
    MOVE 0, -0.3125, -0.4375
51: cbz w23, 52f
    SPIN y, 3.1415927
52: MOVE 0, 0.33333334, 0.046666667
    FK s0, 0.010416667
6:  fmov s2, s0
    fneg s1, s0
    bl Lmx_scale3
    ; colours: AbstractSignRenderer.getDarkColor and submitSignText
    mov x0, x19
    mov w1, w23
    bl _be_sign_style
    and w0, w0, #15
    ADR x9, t_dyetext
    ldr w25, [x9, w0, uxtw #2]
    ldr w26, [x20, #E_LIGHT]
    mov w27, w1
    mov w0, w25
    cbnz w25, 61f
    cbz w27, 61f
    MOV32 w0, 0xF0EBCC
    b 62f
61: bl Ldark
62: bl Lrgb
    mov w28, #0
    cbz w27, 63f
    cmp w25, #0                     ; glowing: seen from near it has an outline, black always
    ccmp w22, #0, #0, ne
    csel w28, w0, wzr, ne
    cbnz w25, 625f
    mov w28, w0
625:
    mov w0, w25
    bl Lrgb
    mov w26, #0xff
63: stp w0, w28, [sp, #LS_COLOR]
    str w26, [sp, #LS_LIGHT]
    mov w24, #0
7:  mov x0, x19
    mov w1, w23
    mov w2, w24
    bl _be_sign_line
    cbz x0, 75f
    ldrb w9, [x0]
    cbz w9, 75f
    tst w21, #2                     ; the room for a line and its height
    mov w9, #90
    mov w1, #60
    csel w1, w9, w1, eq
    mov w9, #10
    mov w25, #9
    csel w25, w9, w25, eq
    mov w2, #1
    add x3, sp, #LS_TL
    bl _text_wrap
    cbz w0, 75f
    add x0, sp, #LS_TL
    bl _text_line_width
    lsr w26, w0, #1                 ; x = -(w / 2)
    lsl w9, w25, #1                 ; y = i * height - 2 * height
    msub w27, w24, w25, w9
    ; text.s draws into our own buffer, moved so that nothing is cut off
    ADR x28, _gui
    ADR x0, em_guikeep
    mov x1, x28
    mov x2, #GU_KEPT
    bl _memcpy
    ADR x0, em_line
    mov w1, #SG_CAP
    mov w2, #1024
    mov w3, #256
    mov w4, #1
    mov w5, #0
    mov w6, #0
    mov x7, #1
    bl _gui_begin
    add x0, sp, #LS_TL
    mov w1, #256
    sub w1, w1, w26
    mov w2, #64
    sub w2, w2, w27
    ldr w3, [sp, #LS_COLOR]
    mov w4, #0
    bl _text_line
    ldr x25, [x28]                  ; GU_NEXT
    mov x0, x28
    ADR x1, em_guikeep
    mov x2, #GU_KEPT
    bl _memcpy
    ADR x9, em_line
    sub x25, x25, x9
    mov w10, #4*HV_SIZE
    udiv w25, w25, w10
    ldp w1, w3, [sp, #LS_COLOR]
    ldr w2, [sp, #LS_LIGHT]
    mov w0, w25
    bl Lsign_quads
75: add w24, w24, #1
    cmp w24, #4
    b.lo 7b
8:  add w23, w23, #1
    cmp w23, #2
    b.lo 4b
    LEAVE

; Ldark(w0 0xRRGGBB) -> each channel times 0.4, cut off. Leaf
Ldark:
    FK s1, 0.4
    mov w10, #0
.irp at, 16, 8, 0
    ubfx w9, w0, #\at, #8
    ucvtf s0, w9
    fmul s0, s0, s1
    fcvtzu w9, s0
    orr w10, w10, w9, lsl #\at
.endr
    mov w0, w10
    ret

; Lsign_quads(w0 quads in em_line, w1 -, w2 light, w3 outline or 0): Font.prepare8xTextOutline, then the text in
; front of it (TEXT_OVER_OUTLINE). Coordinates are GUI pixels, 256 and 64 to the right and down
Lsign_quads:
    ENTER 16
    mov w19, w0
    mov w22, w2
    mov w23, w3
    add x9, x20, #E_MX
    ldp q28, q29, [x9]
    ldp q30, q31, [x9, #32]
    movi d10, #0                    ; z of the text
    cbz w23, 3f
    FK s10, 0.05
    mov w24, #0                     ; the eight places around it
1:  cmp w24, #4
    b.eq 2f
    mov w9, #3
    udiv w10, w24, w9
    msub w11, w10, w9, w24
    sub w10, w10, #1                ; dx, the outer loop, and dy
    sub w11, w11, #1
    scvtf s8, w10
    scvtf s9, w11
    movi d11, #0
    mov w25, w23
    bl 5f
2:  add w24, w24, #1
    cmp w24, #9
    b.lo 1b
3:  movi d8, #0
    movi d9, #0
    fmov s11, s10
    mov w25, #0
    bl 5f
    LEAVE
; one pass: offset s8, s9 glyph offsets, z s11, colour w25 or 0 for the quad's own
5:  str x30, [sp]
    ADR x26, em_line
    mov w27, w19
    mov w9, #0x3A000000             ; 1 / GUI_SIDE
    fmov s15, w9
    mov w9, #256
    scvtf s13, w9
    mov w9, #64
    scvtf s14, w9
6:  subs w27, w27, #1
    b.lt 9f
    ldr w28, [x26, #HV_LAYER]
    tst w28, #HL_GUI
    b.ne 61f
    cbnz w25, 8f                    ; lines are not outlined
    mov w13, #LAY_SOLID
    b 62f
61: mov w13, #LAY_GUI
62: ; unifont has half pixels: its glyphs, and so their offset, are half as large as their texels
    ldr s0, [x26, #HV_SIZE+HV_Y]    ; BL - TL
    ldr s1, [x26, #HV_Y]
    ldr s2, [x26, #HV_SIZE+HV_V]
    ldr s3, [x26, #HV_V]
    fsub s0, s0, s1
    fsub s2, s2, s3
    fmov s3, #0.75
    fmul s2, s2, s3
    fmov s12, #1.0
    fmov s4, #0.5
    fcmp s0, s2
    fcsel s12, s4, s12, lt
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x26, #\i*HV_SIZE+HV_X]
    fsub s0, s0, s13
    fsub s1, s1, s14
    fmadd s0, s8, s12, s0
    fmadd s1, s9, s12, s1
    fmul v4.4s, v28.4s, v0.s[0]
    fmla v4.4s, v29.4s, v1.s[0]
    fmla v4.4s, v30.4s, v11.s[0]
    ldr d5, [x26, #\i*HV_SIZE+HV_U]
    fmul v5.2s, v5.2s, v15.s[0]
  .if \i == 0
    fadd v16.4s, v4.4s, v31.4s
    fmov d20, d5
  .elseif \i == 1
    fadd v17.4s, v4.4s, v31.4s
    fmov d21, d5
  .elseif \i == 2
    fadd v18.4s, v4.4s, v31.4s
    fmov d22, d5
  .else
    fadd v19.4s, v4.4s, v31.4s
    fmov d23, d5
  .endif
.endr
    ldr w12, [x26, #HV_COLOR]
    cmp w25, #0
    csel w12, w25, w12, ne
    mov w14, w22
    fmov s4, #1.0
    bl Lemit
8:  add x26, x26, #4*HV_SIZE
    b 6b
9:  ldr x30, [sp]
    ret

; ================================================================ flames
; Lflames: over whatever _entm_build has just drawn, if it burns. fire_render.rs flames, mobs.rs is_on_fire_by_type
; (a blaze by its flag), Entity.displayFireAnimation. x19 = EN copy, x20 = em
Lflames:
    ENTER 16
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #DF_SPECTATOR, 9f
    ldr w10, [x19, #EN_FIRE]
    cmp w10, #0
    b.gt 1f
    tbz w9, #DF_CHARGED, 9f
    ldr x9, [x20, #E_SP]
    ldr x0, [x9, #SP_NAME]
    CSTR x1, "minecraft:blaze"
    bl _strcmp
    cbnz w0, 9f
    b 2f
1:  mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    cbz x0, 2f
    ldr w9, [x19, #EN_TYPE]
    add x0, x0, x9, lsl #6          ; ET_SIZE
    ldrb w9, [x0, #ET_FLAGS]
    tbnz w9, #0, 9f                 ; fire immune
2:  ADR x21, em_fire
    ldp w23, w24, [x21]
    cbnz w23, 3f
    CSTR x0, "block/fire_0"
    bl _model_tile_find
    add w23, w0, #1
    CSTR x0, "block/fire_1"
    bl _model_tile_find
    add w24, w0, #1
    cmp w23, #0
    ccmp w24, #0, #4, ne
    b.eq 9f
    stp w23, w24, [x21]
3:  sub w23, w23, #1
    sub w24, w24, #1
    ldp s8, s9, [x19, #EN_WIDTH]    ; width, height
    FK s0, 1.4
    fmul s8, s8, s0                 ; scale
    fcmp s8, #0.0
    b.ls 9f
    b.vs 9f
    movi v0.4s, #0                  ; E_MX = its place
    fmov s1, #1.0
    mov v2.16b, v0.16b
    mov v3.16b, v0.16b
    mov v4.16b, v0.16b
    mov v2.s[0], v1.s[0]
    mov v3.s[1], v1.s[0]
    mov v4.s[2], v1.s[0]
    ADR x9, em_at
    ldr q5, [x9]
    mov v5.s[3], v1.s[0]
    add x9, x20, #E_MX
    stp q2, q3, [x9]
    stp q4, q5, [x9, #32]
    movi d0, #0
    ldr x9, [x20, #E_EMC]
    cbz x9, 4f
    ldr s0, [x9]                    ; the camera's yaw
4:  FK s1, 0.017453292
    fmul s0, s0, s1
    FK s1, 3.1415927
    fsub s0, s1, s0
    bl Lmx_ry
    fmov s0, s8
    bl Lmx_scale
    add x9, x20, #E_MX
    ldp q28, q29, [x9]
    ldp q30, q31, [x9, #32]
    fdiv s9, s9, s8                 ; what is left
    fmov s10, #0.5                  ; half the width
    movi d11, #0                    ; y
    fcvtzs w9, s9
    scvtf s0, w9
    FK s1, 0.02
    FK s12, 0.3
    fmsub s12, s0, s1, s12          ; z
    mov w25, #0
    ldr w26, [x20, #E_PLAIN]        ; block light 15, the sky's as it is
    and w26, w26, #0xf0
    orr w26, w26, #15
5:  fcmp s9, #0.0
    b.le 9f
    cmp w25, #64                    ; something very tall and thin
    b.hs 9f
    FK s0, 1.4
    fadd s13, s11, s0
    fmul v1.4s, v28.4s, v10.s[0]
    fmul v2.4s, v29.4s, v11.s[0]
    fmul v3.4s, v29.4s, v13.s[0]
    fmul v4.4s, v30.4s, v12.s[0]
    fadd v4.4s, v4.4s, v31.4s
    fadd v2.4s, v2.4s, v4.4s
    fadd v3.4s, v3.4s, v4.4s
    fsub v16.4s, v2.4s, v1.4s
    fadd v17.4s, v2.4s, v1.4s
    fadd v18.4s, v3.4s, v1.4s
    fsub v19.4s, v3.4s, v1.4s
    ubfx w9, w25, #1, #1            ; every other pair is mirrored
    eor w10, w9, #1
    ucvtf s0, w9                    ; u at the left, at the right
    ucvtf s1, w10
    fmov s2, #1.0
    movi d3, #0
    zip1 v20.2s, v0.2s, v2.2s
    zip1 v21.2s, v1.2s, v2.2s
    zip1 v22.2s, v1.2s, v3.2s
    zip1 v23.2s, v0.2s, v3.2s
    mov w12, #-1
    tst w25, #1
    csel w13, w23, w24, eq
    orr w13, w13, #LAY_TILE
    mov w14, w26
    fmov s4, #1.0
    bl Lemit
    FK s0, 0.45
    fsub s9, s9, s0
    fadd s11, s11, s0
    FK s0, 0.9
    fmul s10, s10, s0
    FK s0, 0.03
    fsub s12, s12, s0
    add w25, w25, #1
    b 5b
9:  LEAVE
; ================================================================ name tags and shadows
; Tags: game/interface/names.rs collect_name_tags, name_tag_geometry; horizon-client-core/src/scoreboard.rs
; name_shown; horizon-client-render/src/hud.rs name_tag. Shadows: horizon-client/src/shadows.rs.
; Both leave the caller's buffer alone but for the opaque text: they collect quads of their own, which
; _entm_frame_end hands to the renderer (build/patches/tag.patch).
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _text_draw, 0
    WEAKFN _world_get_block, 0
    WEAKFN _world_get_light, 0
.text
.ifndef FP_FLAT                     ; until tag.patch is in
.set FP_FLAT, 400
.set FP_FLATQUADS, 408
.set FP_TAGS, 416
.set FP_TAGQUADS, 424
.endif
.set LAY_SOFT, 1<<27                ; world.metal: no alpha test
.set LAY_BARE, 1<<26                ; world.metal: neither light nor fog

.set SHADOW_CAP, 4096                ; a display's may be 64 blocks wide
.set DQ_CAP, 16384                    ; quads of text displays that blend: p8a.s
.set DISC_CAP, 256
.set TAG_CAP, 2048
.zerofill __DATA,__bss,em_fr,FR_SIZE,4
.zerofill __DATA,__bss,em_flat,(SHADOW_CAP+DISC_CAP+DQ_CAP)*128,4
.zerofill __DATA,__bss,em_disc,DISC_CAP*128,4
.zerofill __DATA,__bss,em_tags,(TAG_CAP+DQ_CAP)*128,4
.zerofill __DATA,__bss,em_dq,DQ_CAP*128,4

; SH: the shadow of a species
.set SH_R, 0                        ; f32 radius, 0 = none
.set SH_BABY, 4                     ; f32 what a baby's is multiplied by
.set SH_POWER, 8                    ; f32 strength
.set SH_KIND, 12                    ; 1, 3: a quarter of the size in D0, D1; 2: 0.1 + 0.1 * D0
.zerofill __DATA,__bss,em_sh,256*16,4   ; by species + 1

.section __TEXT,__const
.p2align 3
.macro SHADE r, baby, power, kind, names:vararg
  .irp n, \names
    .float \r, \baby, \power
    .long \kind
    .asciz "minecraft:\n"
    .p2align 2
  .endr
.endm
; shadows.rs shadow_params, mob_shadow_radius
t_shade:
    SHADE 0.15, 1, 0.75, 0, item, experience_orb
    SHADE 0.15, 0.5, 1, 0, tropical_fish
    SHADE 0.14, 0.5, 1, 0, tadpole
    SHADE 0.2, 0.5, 1, 2, pufferfish
    SHADE 0.25, 0.5, 1, 1, slime, magma_cube
    SHADE 0.5, 0.5, 1, 3, sulfur_cube
    SHADE 0.25, 0.5, 1, 0, bat
    SHADE 0.3, 0.5, 1, 0, chicken, cod, parrot, rabbit, frog, silverfish, endermite, vex
    SHADE 0.4, 0.5, 1, 0, cat, ocelot, fox, bee, allay, salmon
    SHADE 0.4, 0.6, 1, 0, armadillo
    SHADE 0.5, 0.5, 1, 0, zombie, husk, drowned, zombie_villager, zombified_piglin, skeleton, stray, wither_skeleton
    SHADE 0.5, 0.5, 1, 0, bogged, creeper, enderman, wandering_trader, witch, pillager, vindicator, evoker, illusioner
    SHADE 0.5, 0.5, 1, 0, blaze, breeze, snow_golem, copper_golem, wolf, axolotl, tnt, falling_block, end_crystal
    SHADE 0.5, 0.5, 1, 0, ender_dragon, parched, frostbite, piglin, piglin_brute
    SHADE 0.5, 1, 1, 0, player, mannequin
    SHADE 0.5, 0.25, 1, 0, villager, strider
    SHADE 0.56, 0.5, 1, 0, cave_spider
    SHADE 0.6, 0.5, 1, 0, creaking
    SHADE 0.7, 0.5, 1, 0, pig, cow, mooshroom, sheep, llama, trader_llama, iron_golem, squid, glow_squid
    SHADE 0.7, 0.5, 1, 0, hoglin, zoglin, nautilus, zombie_nautilus
    SHADE 0.7, 0.55, 1, 0, goat
    SHADE 0.7, 0.6, 1, 0, camel, camel_husk
    SHADE 0.7, 0.65, 1, 0, dolphin
    SHADE 0.7, 0.249, 1, 0, turtle
    SHADE 0.7, 1, 1, 0, minecart, chest_minecart, hopper_minecart, furnace_minecart, tnt_minecart
    SHADE 0.7, 1, 1, 0, command_block_minecart, spawner_minecart
    SHADE 0.75, 0.5, 1, 0, horse, donkey, mule, skeleton_horse, zombie_horse, phantom
    SHADE 0.8, 0.5, 1, 0, spider
.irp w, oak, spruce, birch, jungle, acacia, cherry, dark_oak, pale_oak, mangrove, poplar
    SHADE 0.8, 1, 1, 0, \w\()_boat, \w\()_chest_boat
.endr
    SHADE 0.8, 1, 1, 0, bamboo_raft, bamboo_chest_raft
    SHADE 0.9, 0.5, 1, 0, polar_bear, panda, warden
    SHADE 1.0, 0.5, 1, 0, wither
    SHADE 1.1, 0.5, 1, 0, sniffer, ravager
    SHADE 1.2, 0.5, 1, 0, elder_guardian
    SHADE 0.5, 0.5, 1, 0, guardian
    SHADE 1.5, 0.5, 1, 0, ghast
    SHADE 2.0, 0.2375, 1, 0, happy_ghast
    SHADE 3.0, 0.5, 1, 0, giant
t_shade_end:
.text

; Lshade_init: em_sh from t_shade. x20 = em
Lshade_init:
    ENTER
    ADR x21, t_shade
    ADR x22, t_shade_end
1:  cmp x21, x22
    b.hs 9f
    mov x24, x21
    add x21, x21, #16
    mov x0, x21
    bl _ent_find
    mov w23, w0
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #4                ; the NUL and up to the next word
    and x21, x21, #~3
    cmp w23, #1024
    b.hs 1b
    ADR x9, em_species
    ldrb w9, [x9, w23, uxtw]
    ADR x10, em_sh
    ldr q0, [x24]
    str q0, [x10, x9, lsl #4]
    b 1b
9:  LEAVE

; _entm_set_names(fn or 0): fn(const EN*) -> x0 cstr name as it is shown, team prefix, suffix and colour in it as
; codes, 0 = none; w1 NT_*; x2 cstr the line below names (score, a space, the objective's name) or 0
FN _entm_set_names
    ADR x9, em_fr
    str x0, [x9, #FR_NAMES]
    ret

; _entm_set_sees(fn or 0): fn(const EN*) -> w0 1 when the viewer sees this entity although it is invisible: a
; spectator, or a team that sees its invisible members (Entity.isInvisibleTo). Asked only for invisible ones
.zerofill __DATA,__bss,em_sees,8,3
.zerofill __DATA,__bss,em_ghost,8,2     ; this body is one of those; its colour before
FN _entm_set_sees
    ADR x9, em_sees
    str x0, [x9]
    ret
; Lseen -> w0 what it says of the entity being drawn
Lseen:
    ADR x9, em_sees
    ldr x9, [x9]
    mov w0, #0
    cbz x9, 1f
    ADR x10, em_src
    ldr x0, [x10]
    br x9
1:  ret

; _entm_frame(const EO*): before the first _entm_build of a frame. Without it there are no tags and no shadows
FN _entm_frame
    ADR x9, em_fr
    ldp x10, x11, [x0]
    ldr x12, [x0, #16]
    stp x10, x11, [x9]
    str x12, [x9, #16]
    mov w10, #1
    stp w10, wzr, [x9, #FR_ON]
    str xzr, [x9, #FR_NDISC]
    ADR x9, em_slframe
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, em_slnew
    str wzr, [x9]
    ADR x9, em_gl
    str wzr, [x9, #GL_N]
    ADR x9, em_nmask
    str wzr, [x9]
    ADR x9, em_nswirl
    str wzr, [x9]
    ADR x9, em_nrays
    str wzr, [x9]
    ADR x9, em_ndr
    str xzr, [x9]
    ADR x9, em_nfl
    str wzr, [x9]
    ADR x9, em_dscale
    str wzr, [x9]
    ret

; _entm_aside(w0 0: remembers how many tags, outlines, swirls and rays there are; 1: goes back to that). For a body that only rays may
; meet (client.s Lself_rays): what it adds beside its quads would be seen. Leaf
.zerofill __DATA,__bss,em_aside,20,2
FN _entm_aside
    ADR x9, em_aside
.macro ASIDE sym, off
    ADR x10, \sym
    add x10, x10, #\off
    cmp w0, #0
    csel x11, x10, x9, eq           ; from
    csel x13, x9, x10, eq           ; to
    ldr w12, [x11]
    str w12, [x13]
    add x9, x9, #4
.endm
    ASIDE em_fr, FR_NDISC
    ASIDE em_fr, FR_NTAG
    ASIDE em_gl, GL_N
    ASIDE em_nswirl, 0
    ASIDE em_nrays, 0
    ret

; _entm_frame_end(FP*): after the last one, before _gui_end. Sets FP_FLAT, FP_TAGS and their counts
FN _entm_frame_end
    ENTER
    mov x19, x0
    bl Lglint_word
    ADR x21, em_fr
    str wzr, [x21, #FR_ON]
    ldp w22, w23, [x21, #FR_NSHADOW]
    ADR x24, em_flat
    str x24, [x19, #FP_FLAT]
    add w9, w22, w23
    str w9, [x19, #FP_FLATQUADS]
    cbz w23, 1f
    add x0, x24, x22, lsl #7        ; tags of sneaking players over the shadows
    ADR x1, em_disc
    lsl x2, x23, #7
    bl _memcpy
1:  add w25, w22, w23               ; then the text displays, those over everything after the names
    add x0, x24, x25, lsl #7
    mov w1, #0
    mov w2, #DQ_CAP
    bl Ldisp_put
    add w9, w25, w0
    str w9, [x19, #FP_FLATQUADS]
    ADR x9, em_tags
    str x9, [x19, #FP_TAGS]
    ldr w25, [x21, #FR_NTAG]
    add x0, x9, x25, lsl #7
    mov w1, #1
    mov w2, #DQ_CAP
    bl Ldisp_put
    add w9, w25, w0
    str w9, [x19, #FP_TAGQUADS]
    ADR x9, em_ndr
    str xzr, [x9]
.ifdef FP_GLOW                      ; contract.inc, with outline.patch
    ADR x9, em_glow
    str x9, [x19, #FP_GLOW]
    ADR x9, em_gl
    ldr w10, [x9, #GL_N]
    str w10, [x19, #FP_GLOWQUADS]
    str wzr, [x9, #GL_N]
.endif
.ifdef FP_SWIRL                     ; contract.inc, with swirl.patch
    ADR x9, em_swirl
    str x9, [x19, #FP_SWIRL]
    ADR x9, em_nswirl
    ldr w10, [x9]
    str w10, [x19, #FP_SWIRLQUADS]
    str wzr, [x9]
.endif
.ifdef FP_RAYS                      ; contract.inc, with rays.patch
    ADR x9, em_rays
    str x9, [x19, #FP_RAYS]
    ADR x9, em_nrays
    ldr w10, [x9]
    str w10, [x19, #FP_RAYQUADS]
    str wzr, [x9]
.endif
.ifdef FP_MASK                      ; contract.inc, with mask.patch
    ADR x9, em_mask
    str x9, [x19, #FP_MASK]
    ADR x9, em_nmask
    ldr w10, [x9]
    str w10, [x19, #FP_MASKQUADS]
    str wzr, [x9]
.endif
    LEAVE

; Lextra: shadow and name of what _entm_build has drawn. x19 = EN copy, x20 = em
Lextra:
    ENTER
    ADR x28, em_fr
    ldr w9, [x28, #FR_ON]
    cbz w9, 9f
    ldr w9, [x28, #EO_FLAGS]
    tbz w9, #0, 1f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    b.ne 1f
    bl Lshadow
1:  ldr x9, [x28, #FR_NAMES]
    cbz x9, 9f
    bl Lname
9:  LEAVE

; Ltarget(x9 buffer, w10 quads that fit) ... Luntarget -> w0 quads: Lemit writes there meanwhile. Clobbers x11-x13
Ltarget:
    ldr x11, [x20, #E_OUT]
    ldr x12, [x20, #E_LEFT]         ; and E_COUNT
    ADR x13, em_target
    stp x11, x12, [x13]
    str x9, [x20, #E_OUT]
    str w10, [x20, #E_LEFT]
    str wzr, [x20, #E_COUNT]
    ret
Luntarget:
    ldr w0, [x20, #E_COUNT]
    ADR x13, em_target
    ldp x11, x12, [x13]
    str x11, [x20, #E_OUT]
    str x12, [x20, #E_LEFT]
    ret
.zerofill __DATA,__bss,em_target,16,4

.comm _hr_on, 4, 2
; Lshadow: shadows.rs shadow. x19 = EN copy, x20 = em, x28 = em_fr
Lshadow:
    ENTER 32
    ADR x9, _hr_on                  ; rthw.s: it has a real one
    ldr w9, [x9]
    cbnz w9, 9f
    ADR x9, em_dspen                ; display_caster
    ldr x9, [x9]
    ldr x10, [x28, #FR_ORIG]
    cmp x9, x10
    b.ne 11f
    ADR x9, em_dsp
    ldp s8, s9, [x9, #DSH_SRAD]
    b 3f
11: ldr w9, [x19, #EN_TYPE]
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    ADR x10, em_sh
    add x10, x10, x9, lsl #4
    ldp s8, s1, [x10]               ; s8 radius
    ldr s9, [x10, #SH_POWER]
    ldr w11, [x10, #SH_KIND]
    ldr w12, [x19, #ED_D0]
    ldr w13, [x19, #ED_D1]
    cbz w11, 2f
    cmp w11, #3
    csel w12, w13, w12, eq
    cmp w12, #0
    csel w12, w12, wzr, gt
    scvtf s2, w12
    fmov s8, #0.25
    fmul s8, s8, s2
    cmp w11, #2
    b.ne 3f
    FK s3, 0.1
    fmadd s8, s2, s3, s3
    b 3f
2:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 3f                  ; EF2_BABY
    fmul s8, s8, s1
3:  fcmp s8, #0.0
    b.le 9f
    mov w9, #32                     ; MAX_SHADOW_RADIUS
    scvtf s0, w9
    fmin s8, s8, s0
    ; how strong: fades over 16 blocks
    ldr x9, [x20, #E_FP]
    ldp d13, d14, [x9, #FP_CAMX]
    ldr d15, [x9, #FP_CAMZ]
    ldp d10, d11, [x28, #FR_POS]
    ldr d12, [x28, #FR_POS+16]
    fsub d0, d10, d13
    fsub d1, d11, d14
    fsub d2, d12, d15
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    mov w9, #256
    scvtf d1, w9
    fdiv d0, d0, d1
    fmov d1, #1.0
    fsub d0, d1, d0
    fcvt d2, s9
    fmul d0, d0, d2
    fcvt s9, d0
    fcmp s9, #0.0
    b.le 9f
    CSTR x0, "/misc/shadow"
    bl Ltexture
    mov x27, x0
    ldr w9, [x28, #FR_NSHADOW]
    mov w10, #SHADOW_CAP
    sub w10, w10, w9
    ADR x11, em_flat
    add x9, x11, x9, lsl #7
    bl Ltarget
    fcvt d3, s8
    fsub d0, d10, d3                ; the square
    fadd d1, d10, d3
    fsub d2, d12, d3
    fadd d3, d12, d3
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    fcvtms w21, d0                  ; x
    fcvtms w22, d1
    fcvtms w23, d2                  ; z
    fcvtms w24, d3
    fadd s0, s9, s9                 ; how far down
    fmov s1, #1.0
    fsub s0, s0, s1
    fmin s0, s0, s8
    fcvt d0, s0
    fsub d0, d11, d0
    fcvtms w25, d0
    MOV64 x9, 0x3EB0C6F7A0B5ED8D    ; 1e-6
    fmov d1, x9
    fadd d0, d11, d1
    fcvtms w26, d0                  ; the highest top that is not above the feet
    str w21, [x28, #FR_X0]
    str w25, [x28, #FR_Y0]
4:  ldr w21, [x28, #FR_X0]
5:  ldr w25, [x28, #FR_Y0]
6:  cmp w25, w26
    b.gt 7f
    mov w0, w21
    sub w1, w25, #1
    mov w2, w23
    bl _world_get_block
    cbz w0, 65f
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #1, 65f                 ; SF_FULLCOLL
    ldrb w9, [x0, #ST_RENDER]
    cmp w9, #1                      ; barriers show none
    b.eq 65f
    mov w0, w21
    mov w1, w25
    mov w2, w23
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w10, w0, #15
    ldr w11, [x28, #EO_DARKEN]
    sub w9, w9, w11
    cmp w9, w10
    csel w9, w9, w10, gt
    cmp w9, #3
    b.le 65f
    scvtf s0, w9                    ; lightmap_brightness
    fmov s1, #15.0
    fdiv s0, s0, s1
    fmov s1, #4.0
    fmov s2, #3.0
    fmsub s1, s0, s2, s1
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s2, s1, s0
    ldr s3, [x28, #EO_AMBIENT]
    fmadd s0, s2, s3, s0
    scvtf d4, w25
    fsub d2, d11, d4
    fcvt s2, d2
    fmov s3, #0.5
    fmsub s2, s2, s3, s9            ; the power at that depth
    fmul s2, s2, s3
    fmul s0, s2, s0
    movi d2, #0
    fmax s0, s0, s2
    fmin s0, s0, s1
    MOV32 w9, 0x437F0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzu w12, s0
    cbz w12, 65f
    lsl w12, w12, #24
    orr w12, w12, #0xffffff
    scvtf d0, w21                   ; the block, cut off at the square
    fmov d7, #1.0
    fadd d1, d0, d7
    scvtf d2, w23
    fadd d3, d2, d7
    ldp d5, d6, [sp]
    fmax d0, d0, d5
    fmin d1, d1, d6
    ldp d5, d6, [sp, #16]
    fmax d2, d2, d5
    fmin d3, d3, d6
    fcmp d1, d0
    b.le 65f
    fcmp d3, d2
    b.le 65f
    fsub d4, d4, d14
    fcvt s4, d4                     ; y
.macro SHCOORD at, mid, cam, uv, out, base, len
    fsub d5, \at, \mid
    fcvt s5, d5
    fdiv s5, s5, s8
    fmov s6, #0.5
    fmsub s5, s5, s6, s6            ; -(d / 2 / r) + 0.5
    movi d6, #0
    fmax s5, s5, s6
    FK s6, 0.9999                   ; nearest texel: not the neighbour's
    fmin s5, s5, s6
    ldr s6, [x27, #XR_UV+\base]
    ldr s7, [x27, #XR_UV+\len]
    fmadd \uv, s5, s7, s6
    fsub d5, \at, \cam
    fcvt \out, d5
.endm
    SHCOORD d0, d10, d13, s24, s0, 0, 8
    SHCOORD d1, d10, d13, s25, s1, 0, 8
    SHCOORD d2, d12, d15, s26, s2, 4, 12
    SHCOORD d3, d12, d15, s27, s3, 4, 12
.irp c, 0, 1, 2, 3
  .if \c == 0
    zip1 v16.2s, v0.2s, v4.2s
    mov v16.s[2], v2.s[0]
    zip1 v20.2s, v24.2s, v26.2s
  .elseif \c == 1
    zip1 v17.2s, v0.2s, v4.2s
    mov v17.s[2], v3.s[0]
    zip1 v21.2s, v24.2s, v27.2s
  .elseif \c == 2
    zip1 v18.2s, v1.2s, v4.2s
    mov v18.s[2], v3.s[0]
    zip1 v22.2s, v25.2s, v27.2s
  .else
    zip1 v19.2s, v1.2s, v4.2s
    mov v19.s[2], v2.s[0]
    zip1 v23.2s, v25.2s, v26.2s
  .endif
.endr
    ldr w13, [x27, #XR_LAYER]
    orr w13, w13, #LAY_SOFT
    mov w14, #0xff
    fmov s4, #1.0
    bl Lemit
65: add w25, w25, #1
    b 6b
7:  add w21, w21, #1
    cmp w21, w22
    b.le 5b
    add w23, w23, #1
    cmp w23, w24
    b.le 4b
    bl Luntarget
    ldr w9, [x28, #FR_NSHADOW]
    add w9, w9, w0
    str w9, [x28, #FR_NSHADOW]
9:  LEAVE

.section __TEXT,__const
.p2align 4
Lframe_out: .float 0, 0, 0, 0,  0, 0, 0, 0,  0, 0, -0.3, 0,  0, 0, 0.3, 0,  -0.3, 0, 0, 0,  0.3, 0, 0, 0   ; 0.3 to where it looks, not up or down
.text

; Lname: asks for the name, decides whether it shows. x19 = EN copy, x20 = em, x28 = em_fr
Lname:
    ENTER
    ldr x9, [x20, #E_FP]            ; distance to where it is, not to where it is drawn
    ldp d1, d2, [x9, #FP_CAMX]
    ldr d3, [x9, #FP_CAMZ]
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fsub d4, d4, d1
    fsub d5, d5, d2
    fsub d6, d6, d3
    fmul d8, d4, d4
    fmadd d8, d5, d5, d8
    fmadd d8, d6, d6, d8
    mov w9, #4096                   ; 64 blocks
    scvtf d0, w9
    fcmp d8, d0
    b.ge 9f
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.gt 9f
    ldr x24, [x20, #E_SP]
    bl Lname_height                 ; EntityAttachment.NAME_TAG
    fmov s15, s0
    ldr x9, [x24, #SP_POSE]         ; an item frame: names.rs, ItemFrameRenderer.getNameTag, getRenderOffset
    ADR x10, Lobj_frame
    cmp x9, x10
    cset w27, eq
    b.ne 11f
    fmov s15, #0.25                 ; its height 0.5, less 0.25: from the middle of its box
11:
    ; the camera's axes
    ldr x9, [x20, #E_EMC]
    movi d10, #0
    movi d11, #0
    cbz x9, 1f
    ldp s10, s11, [x9]
1:  FK s1, 0.017453292
    fmul s10, s10, s1
    fmul s11, s11, s1
    fmov s0, s10
    bl ___sincosf_stret
    fmov s12, s0                    ; yaw
    fmov s13, s1
    fmov s0, s11
    bl ___sincosf_stret             ; s0 sin, s1 cos of the pitch
    fmov s5, s15
    fnmul s2, s12, s1               ; forward. No calls until all of it is stored
    fneg s3, s0
    fmul s4, s13, s1
    ins v9.s[0], v2.s[0]
    ins v9.s[1], v3.s[0]
    ins v9.s[2], v4.s[0]
    ins v9.s[3], wzr
    fneg s2, s13                    ; right
    movi d3, #0
    fneg s4, s12
    ins v14.s[0], v2.s[0]
    ins v14.s[1], wzr
    ins v14.s[2], v4.s[0]
    ins v14.s[3], wzr
    fnmul s2, s12, s0               ; up
    fmul s4, s13, s0
    ins v15.s[0], v2.s[0]
    ins v15.s[1], v1.s[0]
    ins v15.s[2], v4.s[0]
    ins v15.s[3], wzr
    fmov s10, s5
    ADR x9, em_at
    ldr q16, [x9]
    ins v16.s[3], wzr
    cbz w27, 12f
    movi d10, #0                    ; the light in the middle
    ldr w9, [x19, #EN_DATA0+12]     ; HG_FACE
    cmp w9, #5
    b.hi 12f
    ADR x10, Lframe_out
    ldr q1, [x10, w9, uxtw #4]
    fadd v16.4s, v16.4s, v1.4s
12: fmov s1, #0.5
    fadd s0, s5, s1
    movi v1.4s, #0
    ins v1.s[1], v0.s[0]
    fadd v16.4s, v16.4s, v1.4s
    ADR x9, em_tag
    str q16, [x9, #TG_AT]
    str q9, [x9, #TG_AWAY]
    FK s3, 0.025
    fmul v14.4s, v14.4s, v3.s[0]
    fmul v15.4s, v15.4s, v3.s[0]
    stp q14, q15, [x9, #TG_RIGHT]
    fmul v0.4s, v16.4s, v9.4s       ; all of the tag is behind the camera
    faddp v0.4s, v0.4s, v0.4s
    faddp s0, v0.2s
    fcmp s0, #0.0
    b.le 9f
    ldr x0, [x28, #FR_ORIG]
    ldr x9, [x28, #FR_NAMES]
    blr x9
    cbz x0, 9f
    mov x21, x0
    mov w22, w1
    mov x23, x2
    ldrb w9, [x0]
    cbz w9, 9f
    ; LivingEntityRenderer.shouldShowName, MobRenderer.shouldShowName
    ldr w9, [x19, #EN_FLAGS]
    mov w25, #0                     ; Entity.isDiscrete
    tst w9, #EF2_SNEAK
    b.eq 2f
    and w25, w22, #NT_PLAYER
    cbz w25, 2f
    mov w10, #1024
    scvtf d0, w10
    fcmp d8, d0
    b.ge 9f
2:  cbz w27, 21f                    ; ItemFrameRenderer.shouldShowName: looked at, with the HUD, invisible or not
    ldr w10, [x28, #EO_FLAGS]
    tbnz w10, #1, 9f
    tbz w22, #4, 9f
    b 5f
21: ldr x0, [x24, #SP_NAME]         ; ArmorStandRenderer.shouldShowName: CustomNameVisible alone
    CSTR x1, "minecraft:armor_stand"
    bl _strcmp
    cbnz w0, 3f
    tbz w22, #1, 9f
    b 5f
3:  tbnz w22, #3, 4f                ; NT_TEAM
    ldr w10, [x28, #EO_FLAGS]
    ldr w9, [x19, #EN_FLAGS]
    tbnz w10, #1, 9f
    tst w9, #EF2_INVISIBLE
    b.eq 31f
    bl Lseen
    cbz w0, 9f
31: tbnz w22, #2, 9f                ; NT_RIDDEN
4:  tst w22, #(NT_PLAYER | NT_SHOWN)
    b.ne 5f
    tbnz w22, #4, 5f                ; NT_AIMED
    ldr x9, [x28, #EO_TARGET]
    ldr x10, [x28, #FR_ORIG]
    cmp x9, x10
    b.ne 9f
5:  ; the light at its head
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvt d3, s10
    fadd d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_light
    and w26, w0, #0xff
    movi d0, #0
    cbz x23, 6f                     ; the score, less than 10 blocks away
    ldrb w9, [x23]
    cbz w9, 6f
    mov w9, #100
    scvtf d1, w9
    fcmp d8, d1
    b.ge 6f
    mov x0, x23
    mov w1, w25
    mov w2, w26
    bl Ltag
    FK s0, 0.25875                  ; 9 * 1.15 * 0.025
6:  mov x0, x21
    mov w1, w25
    mov w2, w26
    bl Ltag
9:  LEAVE

; Lname_height -> s0 above the feet: Mob::name_tag_height, Pose::dimensions. x19 = EN copy, x24 = SP*
Lname_height:
    stp x29, x30, [sp, #-16]!
    ldr w9, [x24, #SP_FLAGS]
    tbz w9, #5, 2f                  ; SF1_PLAYER
    ldr s0, [x19, #EN_HEIGHT]
    ldr w9, [x19, #EN_FLAGS]
    fmov s1, #1.5
    tst w9, #EF2_SNEAK
    fcsel s1, s1, s0, ne
    fmin s0, s0, s1
    ldr s1, [x19, #ED_D4]           ; swimming
    fmov s2, #0.5
    fcmp s1, s2
    b.lt 1f
    FK s1, 0.6
    fmin s0, s0, s1
1:  ldp x29, x30, [sp], #16
    ret
2:  ldr x0, [x24, #SP_NAME]
    CSTR x1, "minecraft:sniffer"
    bl _strcmp
    ldr s0, [x19, #EN_HEIGHT]
    cbnz w0, 1b
    FK s1, 1.1714286                ; nameTagOffset 2.05 over its 1.75
    fmul s0, s0, s1
    b 1b

; Ltag(x0 cstr, s0 lift, w1 1 = sneaking, w2 light sky << 4 | block): one line at em_tag, laid out once and
; drawn in each of its passes. x28 = em_fr
.zerofill __DATA,__bss,em_tag,64,4
.set TX0, 256                       ; where text.s draws, so that nothing is cut off
.set TY0, 64
Ltag:
    ENTER
    mov x21, x0
    fmov s8, s0
    mov w22, w1
    mov w23, w2
    ADR x24, _gui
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
    ADR x9, em_line
    sub x25, x25, x9
    mov w10, #4*HV_SIZE
    udiv w25, w25, w10
    scvtf s9, w26
    fmov s0, #0.5
    fmul s9, s9, s0                 ; half the width
    mov x0, x21
    CSTR x1, "deadmau5"
    bl _strcmp
    movi d10, #0
    cbnz w0, 1f
    fmov s10, #-10.0
1:  cbz w22, 2f
    ; sneaking: once, faint, on its plate, hidden by what is in front
    ldr w9, [x28, #FR_NDISC]
    mov w10, #DISC_CAP
    sub w10, w10, w9
    ADR x11, em_disc
    add x9, x11, x9, lsl #7
    bl Ltarget
    mov w0, w25
    mov w1, #0x7F
    mov w2, w23
    mov w3, #0
    bl Ltag_quads
    bl Luntarget
    ldr w9, [x28, #FR_NDISC]
    add w9, w9, w0
    str w9, [x28, #FR_NDISC]
    b 9f
2:  ; in full where it can be seen, never quite dark
    ubfx w9, w23, #4, #4
    and w10, w23, #15
    mov w11, #2
    cmp w9, w11
    csel w9, w9, w11, hi
    cmp w10, w11
    csel w10, w10, w11, hi
    orr w2, w10, w9, lsl #4
    mov w0, w25
    mov w1, #0xFF
    mov w3, #-1
    bl Ltag_quads
    ; and faint on its plate through everything
    ldr w9, [x28, #FR_NTAG]
    mov w10, #TAG_CAP
    sub w10, w10, w9
    ADR x11, em_tags
    add x9, x11, x9, lsl #7
    bl Ltarget
    mov w0, w25
    mov w1, #0x7F
    mov w2, #0
    mov w3, #LAY_BARE
    bl Ltag_quads
    bl Luntarget
    ldr w9, [x28, #FR_NTAG]
    add w9, w9, w0
    str w9, [x28, #FR_NTAG]
9:  LEAVE

; Ltag_quads(w0 quads in em_line, w1 opacity, w2 light, w3 more layer bits, -1 = no plate and none; s8 lift, s9 half
; the width, s10 y)
Ltag_quads:
    ENTER
    mov w21, w0
    lsl w22, w1, #24
    mov w23, w2
    mov w24, w3
    ADR x9, em_tag
    ldp q24, q25, [x9]
    ldp q26, q27, [x9, #TG_RIGHT]
    movi v0.4s, #0
    ins v0.s[1], v8.s[0]
    fadd v24.4s, v24.4s, v0.4s
    cmn w24, #1
    csel w24, wzr, w24, eq
    b.eq 2f
    ldr w9, [x28, #EO_BACK]         ; the text shader drops what is fainter than 0.1
    cmp w9, #26
    b.lo 2f
    lsl w12, w9, #24
    FK s0, 0.002
    fmla v24.4s, v25.4s, v0.s[0]    ; a hair behind
    fmov s4, #1.0                   ; -w / 2 - 1 .. w / 2, y - 1 .. y + 9
    fneg s0, s9
    fsub s0, s0, s4
    fmov s1, s9
    fsub s2, s10, s4
    fmov s3, #9.0
    fadd s3, s10, s3
.macro TAGAT v, x, y
    fmul v5.4s, v26.4s, \x
    fmla v5.4s, v27.4s, \y
    fadd \v\().4s, v24.4s, v5.4s
.endm
    fneg s2, s2
    fneg s3, s3
    TAGAT v16, v0.s[0], v2.s[0]
    TAGAT v17, v0.s[0], v3.s[0]
    TAGAT v18, v1.s[0], v3.s[0]
    TAGAT v19, v1.s[0], v2.s[0]
    movi d20, #0
    movi d21, #0
    movi d22, #0
    movi d23, #0
    mov w13, #LAY_SOLID
    orr w13, w13, w24
    mov w14, w23
    bl Lemit
    FK s0, 0.002
    fmls v24.4s, v25.4s, v0.s[0]
2:  ADR x26, em_line
    mov w9, #0x3A000000             ; 1 / GUI_SIDE
    fmov s15, w9
    mov w9, #TX0
    scvtf s13, w9
    fadd s13, s13, s9
    mov w9, #TY0
    scvtf s14, w9
    fsub s14, s14, s10
3:  subs w21, w21, #1
    b.lt 9f
    ldr w28, [x26, #HV_LAYER]
    mov w13, #LAY_SOLID
    tst w28, #HL_GUI
    b.eq 4f
    mov w13, #LAY_GUI
4:  orr w13, w13, w24
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x26, #\i*HV_SIZE+HV_X]
    fsub s0, s0, s13
    fsub s1, s14, s1                ; up
    ldr d5, [x26, #\i*HV_SIZE+HV_U]
    fmul v6.2s, v5.2s, v15.s[0]
  .if \i == 0
    TAGAT v16, v0.s[0], v1.s[0]
    fmov d20, d6
  .elseif \i == 1
    TAGAT v17, v0.s[0], v1.s[0]
    fmov d21, d6
  .elseif \i == 2
    TAGAT v18, v0.s[0], v1.s[0]
    fmov d22, d6
  .else
    TAGAT v19, v0.s[0], v1.s[0]
    fmov d23, d6
  .endif
.endr
    ldr w12, [x26, #HV_COLOR]
    and w12, w12, #0xffffff
    orr w12, w12, w22
    mov w14, w23
    fmov s4, #1.0
    bl Lemit
    add x26, x26, #4*HV_SIZE
    b 3b
9:  LEAVE
; ================================================================ skulls, banners, pots, conduits, books, statues
; Block entities without a block model. crates/horizon-client-render/src: block_entity_render.rs (classify,
; render_one, render_banner, book_pose), block_entity_anim.rs (EnchantingBook, Conduit, Skull, PotWobble),
; decorated_pot_patterns.rs; crates/horizon-client/src: banner.rs, item_render/special.rs (shields, banners and pots
; as items). What they carry is read from the NBT blockent.s keeps (BE_RAW) or from the stack's components.
.set BE_RAW, 120                    ; blockent.s: {u32 length, u32 0, bytes of a compound's payload} or 0
.set NV_PTR, 0                      ; nbt.s
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set BA_KEEP, 100                   ; ticks something not drawn goes on moving
.set PATTERNS, 16                   ; as many as vanilla draws
.set GM_SPECT, 3
.set SKT_SKELETON, 0                ; the order of t_skulls
.set SKT_DRAGON, 4
.set SKT_PIGLIN, 5
.set SKT_PLAYER, 6
.set SK_WALL, 8
.set BN_WALL, 16
.zerofill __DATA,__bss,em_lvl,8,3   ; LVL* of what was drawn last
.zerofill __DATA,__bss,em_rnd,LR_BYTES,3
.zerofill __DATA,__bss,em_frametag,8,3 ; tag conduit_effect_block + 1, 0 = not looked up yet
.zerofill __DATA,__bss,em_xr,XR_SIZE,4

.section __DATA,__const
.p2align 3
.macro BN name, kind, arg
    QS "minecraft:\name"
    .long \kind, \arg
.endm
t_benames:
    BN skeleton_skull, BK2_SKULL, 0
    BN wither_skeleton_skull, BK2_SKULL, 1
    BN zombie_head, BK2_SKULL, 2
    BN creeper_head, BK2_SKULL, 3
    BN dragon_head, BK2_SKULL, 4
    BN piglin_head, BK2_SKULL, 5
    BN player_head, BK2_SKULL, 6
    BN skeleton_wall_skull, BK2_SKULL, 8
    BN wither_skeleton_wall_skull, BK2_SKULL, 9
    BN zombie_wall_head, BK2_SKULL, 10
    BN creeper_wall_head, BK2_SKULL, 11
    BN dragon_wall_head, BK2_SKULL, 12
    BN piglin_wall_head, BK2_SKULL, 13
    BN player_wall_head, BK2_SKULL, 14
    BN decorated_pot, BK2_POT, 0
    BN conduit, BK2_CONDUIT, 0
    BN enchanting_table, BK2_TABLE, 0
    BN lectern, BK2_LECTERN, 0
    BN spawner, BK2_SPAWNER, 0
    BN trial_spawner, BK2_SPAWNER, 0
    BN vault, BK2_VAULT, 0
    BN campfire, BK2_CAMP, 0
    BN soul_campfire, BK2_CAMP, 0
    BN suspicious_sand, BK2_BRUSH, 0
    BN suspicious_gravel, BK2_BRUSH, 0
    BN acacia_shelf, BK2_SHELF, 0
    BN bamboo_shelf, BK2_SHELF, 0
    BN birch_shelf, BK2_SHELF, 0
    BN cherry_shelf, BK2_SHELF, 0
    BN crimson_shelf, BK2_SHELF, 0
    BN dark_oak_shelf, BK2_SHELF, 0
    BN jungle_shelf, BK2_SHELF, 0
    BN mangrove_shelf, BK2_SHELF, 0
    BN oak_shelf, BK2_SHELF, 0
    BN pale_oak_shelf, BK2_SHELF, 0
    BN poplar_shelf, BK2_SHELF, 0
    BN spruce_shelf, BK2_SHELF, 0
    BN warped_shelf, BK2_SHELF, 0
    BN copper_golem_statue, BK2_STATUE, 0
    BN exposed_copper_golem_statue, BK2_STATUE, 1
    BN weathered_copper_golem_statue, BK2_STATUE, 2
    BN oxidized_copper_golem_statue, BK2_STATUE, 3
    BN waxed_copper_golem_statue, BK2_STATUE, 0
    BN waxed_exposed_copper_golem_statue, BK2_STATUE, 1
    BN waxed_weathered_copper_golem_statue, BK2_STATUE, 2
    BN waxed_oxidized_copper_golem_statue, BK2_STATUE, 3
    .quad 0
t_skulls:                           ; model, texture, pose
    QS "skeleton_skull#main"
    QS "skeleton/skeleton"
    .quad 0
    QS "wither_skeleton_skull#main"
    QS "skeleton/wither_skeleton"
    .quad 0
    QS "zombie_head#main"
    QS "zombie/zombie"
    .quad 0
    QS "creeper_head#main"
    QS "creeper/creeper"
    .quad 0
    QS "dragon_skull#main"
    QS "enderdragon/dragon"
    .quad Lpose_dragonskull
    QS "piglin_head#main"
    QS "piglin/piglin"
    .quad Lpose_piglinskull
    QS "player_head#main"
    QS "player/slim/steve"
    .quad 0
t_statues:
    QS "copper_golem/copper_golem"
    QS "copper_golem/copper_golem_exposed"
    QS "copper_golem/copper_golem_weathered"
    QS "copper_golem/copper_golem_oxidized"
t_potkeys:
    QS "back"
    QS "left"
    QS "right"
    QS "front"
.section __TEXT,__const
t_potparts: .byte PN_back, PN_left, PN_right, PN_front
.p2align 2
t_stepx: .float 0, 0, 0, 0, -1, 1   ; by Direction
t_stepz: .float 0, 0, -1, 1, 0, 0
.text

; Lbename(x0 cstr block name) -> w0 BK2_*, w1 argument. Once per block
Lbename:
    ENTER
    mov x19, x0
    ADR x21, t_benames
1:  ldr x0, [x21]
    cbz x0, 3f
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x21, x21, #16
    b 1b
2:  ldp w0, w1, [x21, #8]
    LEAVE
3:  mov x0, x19                     ; <dye>_banner, <dye>_wall_banner
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 8f
    add x19, x19, #10
    ADR x21, t_dyenames
    mov w22, #0
4:  mov x0, x21
    bl _strlen
    mov x23, x0
    mov x0, x19
    mov x1, x21
    mov x2, x23
    bl _strncmp
    cbnz w0, 5f
    add x24, x19, x23
    mov x0, x24
    CSTR x1, "_banner"
    bl _strcmp
    mov w1, w22
    cbz w0, 7f
    mov x0, x24
    CSTR x1, "_wall_banner"
    bl _strcmp
    add w1, w22, #BN_WALL
    cbz w0, 7f
5:  add x21, x21, x23
    add x21, x21, #1
    add w22, w22, #1
    cmp w22, #16
    b.lo 4b
8:  mov w0, #BK2_NONE
    mov w1, #0
    LEAVE
7:  mov w0, #BK2_BANNER
    LEAVE

; Lsegment(w0 state) -> s0 its rotation, 22.5 degrees each, in radians
Lsegment:
    stp x29, x30, [sp, #-16]!
    CSTR x1, "rotation"
    bl _st_get_str
    mov w9, #0
    cbz x0, 2f
1:  ldrb w10, [x0], #1
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 2f
    mov w11, #10
    madd w9, w9, w11, w10
    b 1b
2:  scvtf s0, w9
    FK s1, 0.3926991
    fmul s0, s0, s1
    ldp x29, x30, [sp], #16
    ret
; Lis_true(w0 state, x1 property) -> w0 1 or 0
Lis_true:
    stp x29, x30, [sp, #-16]!
    bl _st_get_str
    cbz x0, 1f
    ldrb w9, [x0]
    cmp w9, #'t'
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret
; Lyaw(w0 Direction) -> s0 = -Direction.toYRot in radians. Leaf
Lyaw:
    ADR x9, t_chestyaw
    ldr s0, [x9, w0, uxtw #2]
    fneg s0, s0
    ret

; Lbe_raw(x0 const BE*, x1 NV *out) -> w0 1, or 0 when it has no NBT. Leaf
Lbe_raw:
    ldr x9, [x0, #BE_RAW]
    mov w0, #0
    cbz x9, 1f
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [x1, #NV_PTR]
    mov w11, #TAG_COMPOUND
    stp w11, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    mov w0, #1
1:  ret

; Lid(x0 const NV*, x1 key inside a compound, x2 buffer, w3 room) -> x0 the id in it without "minecraft:", or 0:
; a string, or a compound that has it under that key
Lid:
    ENTER NV_SIZE
    mov x19, x2
    mov w21, w3
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 1f
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 8f
    mov x0, sp
1:  ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    mov x1, x19
    mov w2, w21
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbz x0, 7f
    mov x22, x0
    sub x9, x0, x19
    cmp x9, #9
    b.ne 8f                         ; another namespace: not in the game's jar
    mov x0, x19
    CSTR x1, "minecraft"
    mov x2, #9
    bl _strncmp
    cbnz w0, 8f
    add x0, x22, #1
    b 9f
7:  mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE

; Lpaint(x0 texture, w1 colour, w2 0 = the model's own surface): the current model in its current pose once more.
; Nothing when the jar has no such texture
Lpaint:
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    bl Ltexture
    mov x1, x0
    ldr w9, [x1, #XR_LAYER]
    mov w10, #LAY_SOLID
    cmp w9, w10
    b.eq 1f
    ldr w0, [sp, #16]
    ldr w2, [x20, #E_PLAIN]
    mov w3, #0
    bl Ldraw
1:  ldp x29, x30, [sp], #32
    ret
; Lpose_model(x0 model, x1 pose function or 0) -> w0 1 when the pack has it: current, in its pose
Lpose_model:
    ENTER
    mov x23, x1
    bl Lmodel
    cbz x0, 9f
    bl Lset_model
    cbz x23, 1f
    ldr x19, [x20, #E_EN]
    ldr x21, [x20, #E_MAP]
    ADR x22, em_pose
    blr x23
1:  mov w0, #1
9:  LEAVE

; Lpatterns(x0 const NV *list or 0, x1 format of the textures): BannerRenderer.submitPatterns over the current model
.set LP_ENTRY, NI_SIZE
.set LP_VALUE, LP_ENTRY+NV_SIZE
.set LP_NAME, LP_VALUE+NV_SIZE
.set LP_SIZE, LP_NAME+128
Lpatterns:
    ENTER LP_SIZE
    cbz x0, 9f
    mov x19, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
    mov w21, #PATTERNS
1:  cbz w21, 9f
    mov x0, sp
    add x1, sp, #LP_ENTRY
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    sub w21, w21, #1
    add x0, sp, #LP_VALUE
    add x1, sp, #LP_ENTRY
    CSTR x2, "color"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 1b
    add x0, sp, #LP_VALUE
    add x1, sp, #LP_NAME
    mov x2, #64
    bl _nbtr_str
    add x9, sp, #LP_NAME
    cmp x0, #0
    csel x0, x9, xzr, gt
    bl Ldye_name
    mov w22, w0
    add x0, sp, #LP_VALUE
    add x1, sp, #LP_ENTRY
    CSTR x2, "pattern"
    bl _nbtr_get
    cbz w0, 1b
    add x0, sp, #LP_VALUE
    CSTR x1, "asset_id"
    add x2, sp, #LP_NAME
    mov w3, #64
    bl Lid
    cbz x0, 1b
    mov x1, x0
    mov x0, x19
    bl Ldyn
    mov w1, w22
    bl Lpaint
    b 1b
9:  LEAVE

; Lbanner_item(x0 model, x1 pose, x2 component, w3 colour): the flag of a banner in em_ilsk at E_MX
Lbanner_item:
    ENTER NV_SIZE
    mov x21, x2
    mov w22, w3
    bl Lpose_model
    cbz w0, 9f
    CSTR x0, "banner/banner_base"
    mov w1, #-1
    bl Lpaint
    CSTR x0, "banner/base"
    mov w1, w22
    bl Lpaint
    ADR x9, em_ilsk
    ldr x0, [x9]
    mov x1, x21
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "banner/%s"
    bl Lpatterns
9:  LEAVE

; Lshield_item: the shield in em_ilsk at E_MX, plain or with its banner on it
Lshield_item:
    ENTER 2*NV_SIZE+64
    ADR x9, em_ilsk
    ldr x21, [x9]
    CSTR x0, "shield#main"
    mov x1, #0
    bl Lpose_model
    cbz w0, 9f
    mov x0, x21
    CSTR x1, "minecraft:banner_patterns"
    mov x2, sp
    bl _item_comp_get
    mov w22, w0
    cbz w0, 1f
    ldr w9, [sp, #NV_COUNT]         ; an empty list is none
    cmp w9, #0
    csel w22, w22, wzr, ne
1:  mov x0, x21
    CSTR x1, "minecraft:base_color"
    add x2, sp, #NV_SIZE
    bl _item_comp_get
    mov w23, #0                     ; white
    cbz w0, 2f
    add x0, sp, #NV_SIZE
    add x1, sp, #2*NV_SIZE
    mov x2, #64
    bl _nbtr_str
    add x9, sp, #2*NV_SIZE
    cmp x0, #0
    csel x0, x9, xzr, gt
    bl Ldye_name
    mov w23, w0
    b 3f
2:  mov w0, #0
    bl Ldye
    mov w23, w0
    cbnz w22, 3f
    CSTR x0, "shield/shield_base_nopattern"
    mov w1, #-1
    bl Lpaint
    b 9f
3:  CSTR x0, "shield/shield_base"
    mov w1, #-1
    bl Lpaint
    CSTR x0, "shield/base"
    mov w1, w23
    bl Lpaint
    mov x0, sp
    cmp w22, #0
    csel x0, x0, xzr, ne
    CSTR x1, "shield/%s"
    bl Lpatterns
9:  LEAVE

; Lpot(x0 const NV* or 0): the pot at E_MX, corner at the origin. The NV has the item of each side, as a compound by
; name or a list in the order back, left, right, front
.set LO_VALUE, NI_SIZE
.set LO_NAME, LO_VALUE+NV_SIZE
Lpot:
    ENTER LO_NAME+80
    mov x19, x0
    CSTR x0, "decorated_pot_base#main"
    CSTR x1, "decorated_pot/decorated_pot_base"
    mov w2, #-1
    mov w3, #LF_PLAIN|LF_CULL
    mov x4, #0
    bl Lobj
    CSTR x0, "decorated_pot_sides#main"
    mov x1, #0
    bl Lpose_model
    cbz w0, 9f
    mov w22, #0                     ; the NV is 0 none, 1 a compound, 2 a list
    cbz x19, 1f
    ldr w9, [x19, #NV_TYPE]
    mov w22, #1
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    mov w22, #2
    mov x0, sp
    mov x1, x19
    bl _nbtr_iter
1:  mov w21, #0
2:  mov w0, #0
    cbz w22, 4f
    cmp w22, #1
    b.ne 3f
    add x0, sp, #LO_VALUE
    mov x1, x19
    ADR x9, t_potkeys
    ldr x2, [x9, w21, uxtw #3]
    bl _nbtr_get
    b 4f
3:  mov x0, sp
    add x1, sp, #LO_VALUE
    bl _nbtr_next
4:  CSTR x23, "decorated_pot/decorated_pot_side"
    cbz w0, 5f
    add x0, sp, #LO_VALUE
    CSTR x1, "id"
    add x2, sp, #LO_NAME
    mov w3, #72
    bl Lid
    cbz x0, 5f
    mov x24, x0
    bl _strlen
    subs x9, x0, #14
    b.ls 5f
    add x25, x24, x9
    mov x0, x25
    CSTR x1, "_pottery_sherd"
    bl _strcmp
    cbnz w0, 5f                     ; a brick
    strb wzr, [x25]
    CSTR x0, "decorated_pot/%s_pottery_pattern"
    mov x1, x24
    bl Ldyn
    mov x23, x0
5:  ldr x10, [x20, #E_MAP]          ; this side alone
    ADR x11, t_potparts
    ADR x12, em_pose
    mov w9, #0
6:  ldrb w13, [x11, w9, uxtw]
    ldrb w13, [x10, x13]
    mov w14, #PO_SIZE
    umaddl x13, w13, w14, x12
    cmp w9, w21
    cset w14, ne
    str w14, [x13, #PO_FLAGS]
    add w9, w9, #1
    cmp w9, #4
    b.lo 6b
    mov x0, x23
    bl Ltexture
    mov x1, x0
    mov w0, #-1
    ldr w2, [x20, #E_PLAIN]
    mov w3, #2
    bl Ldraw
    add w21, w21, #1
    cmp w21, #4
    b.lo 2b
9:  LEAVE
; Lpot_item: the pot in em_ilsk
Lpot_item:
    ENTER NV_SIZE
    ADR x9, em_ilsk
    ldr x0, [x9]
    CSTR x1, "minecraft:pot_decorations"
    mov x2, sp
    bl _item_comp_get
    mov x9, sp
    cmp w0, #0
    csel x0, x9, xzr, ne
    bl Lpot
    LEAVE

; Lba_for(x19 BE*, w0 BK2_*) -> x0 its BA, made if there is room, or 0
Lba_for:
    ADR x9, em_alone                ; a block display's: as if it had just been placed
    ldr w9, [x9]
    cbz w9, 3f
    ADR x0, em_dba
    movi v0.4s, #0
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    ret
3:  stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    add x0, x19, #BE_POS
    mov w1, #1
    bl Lba
    cbz x0, 2f
    ldr w9, [sp, #16]
    ldr w10, [x0, #BA_KIND]
    cmp w9, w10
    b.eq 1f
    stp xzr, xzr, [x0, #BA_NOW]     ; new, or another block stood here
    stp xzr, xzr, [x0, #BA_ROT]
    stp xzr, xzr, [x0, #BA_ROT+16]
    str w9, [x0, #BA_KIND]
1:  str wzr, [x0, #BA_SEEN]
2:  ldp x29, x30, [sp], #32
    ret

; Lbe_more(w0 BK2_SKULL.., w1 argument), x19 the BE: E_MX is at its corner
Lbe_more:
    ENTER 128
    mov w21, w0
    mov w22, w1
    ldr x9, [x19, #BE_LEVEL]
    ADR x10, em_lvl
    str x9, [x10]
    ADR x9, em_en
    str x9, [x20, #E_EN]
    ldr w23, [x19, #BE_STATE]
    cmp w21, #BK2_BANNER
    b.lo Lm_skull
    b.eq Lm_banner
    cmp w21, #BK2_CONDUIT
    b.lo Lm_pot
    b.eq Lm_conduit
    cmp w21, #BK2_LECTERN
    b.lo Lm_table
    b.eq Lm_lectern
    ; ---- copper golem statue
    MOVE 0.5, 0, 0.5
    mov w0, w23
    bl Lfacing
    eor w0, w0, #1                  ; the opposite
    bl Lyaw
    bl Lmx_ry
    mov w0, w23
    CSTR x1, "copper_golem_pose"
    bl _st_get_str
    CSTR x24, "copper_golem#main"
    cbz x0, 2f
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    CSTR x11, "copper_golem_running#main"
    cmp w9, #'r'
    csel x24, x11, x24, eq
    CSTR x11, "copper_golem_sitting#main"
    CSTR x12, "copper_golem_star#main"
    cmp w9, #'s'
    b.ne 2f
    cmp w10, #'i'
    csel x24, x11, x24, eq
    b.eq 2f
    ldrb w9, [x0, #3]               ; star, standing
    cmp w9, #'r'
    csel x24, x12, x24, eq
2:  mov x0, x24
    ADR x9, t_statues
    ldr x1, [x9, w22, uxtw #3]
    ADR x4, Lpose_statue
Lm_obj:
    mov w2, #-1
    mov w3, #LF_PLAIN
    bl Lobj
Lm_out:
    LEAVE

Lm_skull:
    tbz w22, #3, 1f
    mov w0, w23
    bl Lfacing
    mov w24, w0
    ADR x9, t_stepx
    ldr s0, [x9, w24, uxtw #2]
    ADR x9, t_stepz
    ldr s2, [x9, w24, uxtw #2]
    fmov s3, #0.5
    fmov s1, #0.25
    fmsub s0, s0, s1, s3
    fmsub s2, s2, s1, s3
    bl Lmx_move
    eor w0, w24, #1
    bl Lyaw
    b 2f
1:  MOVE 0.5, 0, 0.5
    mov w0, w23
    bl Lsegment
    fneg s0, s0
2:  bl Lmx_ry
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #1.0
    bl Lmx_scale3
    and w22, w22, #7
    movi d8, #0                     ; ticks it has been moving: SkullBlockEntity.getAnimation
    cmp w22, #SKT_DRAGON
    b.lo 5f
    cmp w22, #SKT_PIGLIN
    b.hi 5f
    mov w0, w23
    CSTR x1, "powered"
    bl Lis_true
    cbz w0, 3f
    mov w0, #BK2_SKULL
    bl Lba_for
    cbz x0, 5f
    mov w9, #1
    str w9, [x0, #BA_STATE]
    ldr w9, [x0, #BA_TICKS]
    scvtf s8, w9
    VLD s0, PART
    fadd s8, s8, s0
    b 5f
3:  add x0, x19, #BE_POS            ; it stays as it was when the power went
    mov w1, #0
    bl Lba
    cbz x0, 5f
    ldr w9, [x0, #BA_KIND]
    cmp w9, #BK2_SKULL
    b.ne 5f
    str wzr, [x0, #BA_SEEN]
    str wzr, [x0, #BA_STATE]
    ldr w9, [x0, #BA_TICKS]
    scvtf s8, w9
5:  VST s8, A
    ADR x9, t_skulls
    mov w10, #24
    umaddl x9, w22, w10, x9
    mov x24, x9
    cmp w22, #SKT_PLAYER
    b.ne 6f
    mov x0, x19
    add x1, sp, #NV_SIZE
    bl Lbe_raw
    cbz w0, 6f
    mov x0, sp
    add x1, sp, #NV_SIZE
    CSTR x2, "profile"
    bl _nbtr_get
    cbz w0, 6f
    mov x0, sp
    mov w1, #2
    bl Lhead_skin
    mov x1, x0
    ldr x0, [x24]
    mov x4, #0
    b Lm_obj
6:  ldp x0, x1, [x24]
    ldr x4, [x24, #16]
    b Lm_obj

Lm_banner:
    MOVE 0.5, 0, 0.5
    mov w0, w23
    tbz w22, #4, 1f
    bl Lfacing
    bl Lyaw
    b 2f
1:  bl Lsegment
    fneg s0, s0
2:  bl Lmx_ry
    FK s0, 0.6666667
    fneg s1, s0
    fmov s2, s1
    bl Lmx_scale3
    CSTR x0, "standing_banner#main"
    CSTR x24, "standing_banner#flag"
    tbz w22, #4, 3f
    CSTR x0, "wall_banner#main"
    CSTR x24, "wall_banner#flag"
3:  CSTR x1, "banner/banner_base"
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    ldp w9, w10, [x19, #BE_POS]     ; the wave: 100 ticks, not together with its neighbours
    ldr w11, [x19, #BE_POS+8]
    mov w12, #7
    smull x9, w9, w12
    mov w12, #9
    smaddl x9, w10, w12, x9
    mov w12, #13
    smaddl x9, w11, w12, x9
    ldr x10, [x19, #BE_LEVEL]
    cbz x10, 4f
    ldr x10, [x10, #LVL_TIME]
    add x9, x9, x10
4:  mov x10, #100
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    add x11, x9, x10
    cmp x9, #0
    csel x9, x11, x9, lt
    ADR x10, em_alone               ; none for a block display
    ldr w10, [x10]
    cmp w10, #0
    csel x9, x9, xzr, eq
    scvtf s0, x9
    VLD s1, PART
    fadd s0, s0, s1
    FK s1, 0.06283185               ; 2 pi / 100
    fmul s0, s0, s1
    VST s0, A
    mov x0, x24
    ADR x1, Lpose_wave
    bl Lpose_model
    cbz w0, Lm_out
    CSTR x0, "banner/banner_base"
    mov w1, #-1
    bl Lpaint
    and w0, w22, #15
    bl Ldye
    mov w1, w0
    CSTR x0, "banner/base"
    bl Lpaint
    mov x0, x19
    mov x1, sp
    bl Lbe_raw
    cbz w0, Lm_out
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "patterns"
    bl _nbtr_get
    cbz w0, Lm_out
    add x0, sp, #NV_SIZE
    CSTR x1, "banner/%s"
    bl Lpatterns
    b Lm_out

Lm_pot:
    MOVE 0.5, 0, 0.5
    mov w0, w23
    bl Lfacing
    eor w0, w0, #1                  ; 180 degrees - yRot
    cmp w0, #2
    b.lo 1f
    bl Lyaw                         ; -yRot of the opposite is the same turn
    bl Lmx_ry
1:  add x0, x19, #BE_POS
    mov w1, #0
    bl Lba
    cbz x0, 4f
    ldr w9, [x0, #BA_KIND]
    cmp w9, #BK2_POT
    b.ne 4f
    ldp w9, w10, [x0, #BA_STATE]    ; which, ticks
    scvtf s8, w10
    VLD s0, PART
    fadd s8, s8, s0
    fmov s1, #7.0
    fmov s2, #10.0
    cmp w9, #0
    fcsel s1, s1, s2, eq
    fdiv s8, s8, s1
    fmov s1, #1.0
    fcmp s8, s1
    b.gt 4f
    cbnz w9, 3f
    FK s1, 6.2831855                ; something went in: it nods and sways
    fmul s9, s8, s1
    MCOS s10, s9
    fmov s1, #0.5
    fadd s10, s10, s1
    fmul s0, s9, s1
    MSIN s0, s0
    fmul s0, s0, s10
    FK s1, 0.0234375                ; 1.5 / 64
    fmul s0, s0, s1
    bl Lmx_rx
    MSIN s0, s9
    FK s1, 0.015625
    fmul s0, s0, s1
    bl Lmx_rz
    b 4f
3:  FK s1, 9.424778                 ; it did not fit: it turns to and fro
    fmul s0, s8, s1
    MSIN s0, s0
    fmov s1, #0.125
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s1, s1, s8
    fmul s0, s0, s1
    bl Lmx_ry
4:  MOVE -0.5, 0, -0.5
    mov x0, x19
    mov x1, sp
    bl Lbe_raw
    cbz w0, 5f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "sherds"
    bl _nbtr_get
5:  add x9, sp, #NV_SIZE
    cmp w0, #0
    csel x0, x9, xzr, ne
    bl Lpot
    b Lm_out

Lm_conduit:
    movi d8, #0                     ; how far it has turned
    mov w24, #0                     ; active, hunting
    mov w25, #0
    mov w26, #0                     ; ticks
    mov w0, #BK2_CONDUIT
    bl Lba_for
    cbz x0, 1f
    ldr s8, [x0, #BA_NOW]
    ldp w24, w26, [x0, #BA_STATE]
    ldr w25, [x0, #BA_FLIPT]
1:  cbz w24, 2f
    VLD s0, PART
    fadd s8, s8, s0
2:  FK s0, -0.0375
    fmul s8, s8, s0
    cbnz w24, 3f
    MOVE 0.5, 0.5, 0.5              ; no water or no frame: a closed shell
    fmov s0, s8
    bl Lmx_ry_d
    CSTR x0, "conduit#shell"
    CSTR x1, "conduit/base"
    mov x4, #0
    b Lm_obj
3:  mov x0, sp
    bl Lmx_push
    scvtf s9, w26
    VLD s0, PART
    fadd s9, s9, s0
    FK s0, 0.1
    fmul s0, s9, s0
    MSIN s0, s0
    fmov s1, #0.5
    fmadd s0, s0, s1, s1
    fmadd s9, s0, s0, s0            ; hh
    FK s0, 0.2
    FK s1, 0.3
    fmadd s9, s9, s0, s1            ; lift
    fmov s0, #0.5
    fmov s1, s9
    fmov s2, #0.5
    bl Lmx_move
    fmov s0, s8
    bl Lcage_turn
    CSTR x0, "conduit#cage"
    CSTR x1, "conduit/cage"
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    mov x0, sp
    bl Lmx_pop
    MOVE 0.5, 0.5, 0.5              ; two shells of wind
    CSTR x9, "conduit/wind"
    CSTR x10, "conduit/wind_vertical"
    mov w11, #66
    udiv w27, w26, w11
    mov w11, #3
    udiv w12, w27, w11
    msub w27, w12, w11, w27
    cmp w27, #1
    csel x0, x10, x9, eq
    bl Lwind_frame
    add x0, sp, #64
    bl Lmx_push
    cbz w27, 5f
    cmp w27, #1
    b.ne 4f
    SPIN x, 1.5707964
    b 5f
4:  SPIN z, 1.5707964
5:  bl Lwind
    add x0, sp, #64
    bl Lmx_pop
    FK s0, 0.875
    bl Lmx_scale
    SPIN y, 3.1415927               ; rotationXYZ(pi, 0, pi)
    bl Lwind
    mov x0, sp
    bl Lmx_pop
    fmov s0, #0.5
    fmov s1, s9
    fmov s2, #0.5
    bl Lmx_move
    fmov s0, #0.5
    bl Lmx_scale
    bl Lface_camera
    SPIN z, 3.1415927
    SPIN y, 3.1415927
    FK s0, 1.3333334
    bl Lmx_scale
    CSTR x0, "conduit#eye"
    CSTR x1, "conduit/closed_eye"
    CSTR x9, "conduit/open_eye"
    cmp w25, #0
    csel x1, x9, x1, ne
    mov x4, #0
    b Lm_obj

Lm_table:
    mov w0, #BK2_TABLE
    bl Lba_for
    cbz x0, Lm_out
    mov x24, x0
    VLD s15, PART                   ; EnchantTableRenderer.extractRenderState
    ldp s0, s1, [x24, #BA_FLIP]     ; now, before
    fsub s0, s0, s1
    fmadd s8, s0, s15, s1
    ldp s0, s1, [x24, #BA_NOW]
    fsub s0, s0, s1
    fmadd s9, s0, s15, s1           ; open
    ldr w9, [x24, #BA_TICKS]
    scvtf s10, w9
    fadd s10, s10, s15              ; time
    ldp s0, s11, [x24, #BA_TURN]
    fsub s0, s0, s11
    bl Lwrap_pi
    fmadd s11, s0, s15, s11
    FK s0, 0.1
    fmul s0, s10, s0
    MSIN s0, s0
    FK s1, 0.01
    FK s2, 0.85
    fmadd s1, s0, s1, s2
    fmov s0, #0.5
    fmov s2, #0.5
    bl Lmx_move
    fneg s0, s11
    bl Lmx_ry
    SPIN z, 1.3962634               ; 80 degrees
    FK s0, 0.02
    fmul s0, s10, s0
    MSIN s0, s0
    FK s1, 0.1
    fmov s2, #1.25
    fmadd s0, s0, s1, s2
    fmul s0, s0, s9
    VST s0, A
    fmov s0, #0.25
    bl Lpage
    VST s0, B
    fmov s0, #0.75
    bl Lpage
    VST s0, C
1:  CSTR x0, "book#main"
    CSTR x1, "enchantment/enchanting_table_book"
    ADR x4, Lpose_book
    b Lm_obj

Lm_lectern:
    mov w0, w23
    CSTR x1, "has_book"
    bl Lis_true
    cbz w0, Lm_out
    MOVE 0.5, 1.0625, 0.5
    mov w0, w23
    bl Lfacing
    ADR x9, t_clockwise
    ldrb w0, [x9, w0, uxtw]
    bl Lyaw
    bl Lmx_ry
    SPIN z, 1.1780972               ; 67.5 degrees
    MOVE 0, -0.125, 0
    fmov s0, #1.5                   ; LecternRenderer.BOOK_STATE
    VST s0, A
    FK s0, 0.1
    VST s0, B
    FK s0, 0.9
    VST s0, C
    b 1b
.section __TEXT,__const
t_clockwise: .byte 0, 1, 5, 4, 2, 3 ; down up north south west east
.p2align 2
.text

; Lpage(s0 offset), s8 the page number -> s0 how far that page is turned, 0..1
Lpage:
    fadd s0, s0, s8
    frintm s1, s0
    fsub s0, s0, s1
    FK s1, 1.6
    FK s2, -0.3
    fmadd s0, s0, s1, s2
    movi d1, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    ret
; Lwrap_pi(s0) -> s0 in -pi..pi. Clobbers s1-s3
Lwrap_pi:
    FK s1, 3.1415927
    fneg s2, s1
    fadd s3, s1, s1
1:  fcmp s0, s1
    b.lt 2f
    fsub s0, s0, s3
    b 1b
2:  fcmp s0, s2
    b.pl 3f
    fadd s0, s0, s3
    b 2b
3:  ret
; Lcage_turn(s0 radians) about (0.5, 1, 0.5): E_MX times that rotation
Lcage_turn:
    ENTER 64
    fmov s8, s0
    MSIN s9, s8
    MCOS s10, s8
    fmov s11, #1.0
    fsub s11, s11, s10              ; 1 - cos
    FK s12, 0.40824829              ; x and z of the axis
    FK s13, 0.81649658              ; y
    movi v0.4s, #0
    stp q0, q0, [sp]
    stp q0, q0, [sp, #32]
    fmul s0, s12, s12               ; xx = zz = xz
    fmul s1, s13, s13               ; yy
    fmul s2, s12, s13               ; xy = yz
    fmul s0, s0, s11
    fmul s1, s1, s11
    fmul s2, s2, s11
    fmul s3, s12, s9                ; x sin
    fmul s4, s13, s9                ; y sin
    fadd s5, s0, s10
    str s5, [sp]                    ; column 0
    fadd s6, s2, s3
    str s6, [sp, #4]
    fsub s6, s0, s4
    str s6, [sp, #8]
    fsub s6, s2, s3                 ; column 1
    str s6, [sp, #16]
    fadd s6, s1, s10
    str s6, [sp, #20]
    fadd s6, s2, s3
    str s6, [sp, #24]
    fadd s6, s0, s4                 ; column 2
    str s6, [sp, #32]
    fsub s6, s2, s3
    str s6, [sp, #36]
    str s5, [sp, #40]
    fmov s6, #1.0
    str s6, [sp, #60]
    mov x0, sp
    bl Lmx_mul
    LEAVE
; Lwind_frame(x0 texture): em_xr = the picture of it that is due: half as high as wide, 3 ticks each
Lwind_frame:
    stp x29, x30, [sp, #-16]!
    bl Ltexture
    ldp q0, q1, [x0]
    ADR x9, em_xr
    stp q0, q1, [x9]
    ldr s0, [x0, #XR_UV+12]
    ldr s1, [x0, #XR_UV+8]
    fmov s2, #0.5
    fmul s1, s1, s2
    fcmp s1, #0.0
    b.eq 1f
    fdiv s2, s0, s1
    fcvtnu w10, s2
    cmp w10, #2
    b.lo 1f
    mov x11, #0
    ADR x12, em_lvl
    ldr x12, [x12]
    cbz x12, 0f
    ldr x11, [x12, #LVL_TIME]
0:  mov w12, #3
    udiv x11, x11, x12
    udiv x12, x11, x10
    msub x11, x12, x10, x11
    ucvtf s2, w11
    ldr s0, [x9, #XR_UV+4]
    fmadd s0, s2, s1, s0
    str s0, [x9, #XR_UV+4]
    str s1, [x9, #XR_UV+12]
1:  ldp x29, x30, [sp], #16
    ret
; Lwind: a shell of wind at E_MX in em_xr
Lwind:
    stp x29, x30, [sp, #-16]!
    CSTR x0, "conduit#wind"
    mov x1, #0
    bl Lpose_model
    cbz w0, 1f
    mov w0, #-1
    ADR x1, em_xr
    ldr w2, [x20, #E_PLAIN]
    mov w3, #0
    bl Ldraw
1:  ldp x29, x30, [sp], #16
    ret

; ---- poses
PFN Lpose_wave                      ; A: where in the wave, radians
    VLD s0, A
    MCOS s0, s0
    FK s1, 0.01
    FK s2, -0.0125
    fmadd s0, s0, s1, s2
    FK s1, 3.1415927
    fmul s0, s0, s1
    PSET flag, XR, s0
    PRET
PFN Lpose_dragonskull               ; A: ticks. DragonHeadModel, with Math.sin itself
    VLD s0, A
    FK s1, 0.62831855
    fmul s0, s0, s1
    fcvt d0, s0
    bl _sin
    fcvt s0, d0
    fmov s1, #1.0
    fadd s0, s0, s1
    FK s1, 0.2
    fmul s0, s0, s1
    PSET jaw, XR, s0
    PRET
PFN Lpose_piglinskull               ; PiglinHeadModel
    VLD s0, A
    FK s1, 0.62831855
    fmul s0, s0, s1
    fmov s8, s0
    fcvt d0, s0
    bl _cos
    fcvt s0, d0
    fmov s1, #2.5
    fadd s0, s0, s1
    FK s1, 0.2
    fmul s0, s0, s1
    PSET right_ear, ZR, s0
    FK s1, 1.2
    fmul s0, s8, s1
    fcvt d0, s0
    bl _cos
    fcvt s0, d0
    fmov s1, #2.5
    fadd s0, s0, s1
    FK s1, -0.2
    fmul s0, s0, s1
    PSET left_ear, ZR, s0
    PRET
PFN Lpose_book                      ; BookModel.setupAnim. A how far open, B and C the pages being turned
    VLD s8, A
    FK s0, 3.1415927
    fadd s0, s0, s8
    PSET left_lid, YR, s0
    fneg s0, s8
    PSET right_lid, YR, s0
    PSET right_pages, YR, s0
    PSET left_pages, YR, s8
    MSIN s9, s8
    PSET left_pages, X, s9
    PSET right_pages, X, s9
    PSET flip_page1, X, s9
    PSET flip_page2, X, s9
    fadd s1, s8, s8
    VLD s0, B
    fmsub s0, s1, s0, s8
    PSET flip_page1, YR, s0
    VLD s0, C
    fmsub s0, s1, s0, s8
    PSET flip_page2, YR, s0
    PRET

; ---- what moves on its own
; Lbe_tick2(x0 const PL* or 0): books, conduits, heads that are powered, pots that were touched
Lbe_tick2:
    ENTER 16
    mov x21, x0
    ADR x19, em_ba
    mov w22, #BA_N
1:  ldr w23, [x19, #BA_KIND]
    cmp w23, #BK2_SKULL
    b.lo 9f
    ldr w9, [x19, #BA_SEEN]
    add w9, w9, #1
    str w9, [x19, #BA_SEEN]
    cmp w9, #BA_KEEP
    b.hi 8f
    cmp w23, #BK2_CONDUIT
    b.eq 5f
    b.hi 6f
    ldp w9, w10, [x19, #BA_STATE]
    cmp w23, #BK2_POT
    b.eq 3f
    cbz w9, 9f                      ; a head without power stands still
    add w10, w10, #1
    str w10, [x19, #BA_TICKS]
    b 9f
3:  add w10, w10, #1
    str w10, [x19, #BA_TICKS]
    cmp w10, #10
    b.hi 8f
    b 9f
5:  bl Lconduit_tick
    b 9f
6:  mov x0, x21
    bl Lbook_tick
    b 9f
8:  str wzr, [x19, #BA_KIND]
9:  add x19, x19, #BA_SIZE
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; Lconduit_tick(x19 BA*): ConduitBlockEntity.clientTick without its particles
Lconduit_tick:
    ENTER 16
    ldr w9, [x19, #BA_TICKS]
    add w9, w9, #1
    str w9, [x19, #BA_TICKS]
    ADR x9, em_lvl
    ldr x9, [x9]
    cbz x9, 7f
    ldr x9, [x9, #LVL_TIME]
    mov x10, #40
    udiv x11, x9, x10
    msub x9, x11, x10, x9
    cbnz x9, 7f
    mov w26, #0                     ; blocks of the frame
    mov w27, #0                     ; active
    mov w21, #-1                    ; updateShape: water all around
1:  mov w22, #-1
2:  mov w23, #-1
3:  bl Lconduit_at
    cbz w0, 6f
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1
    b.ne 6f
    add w23, w23, #1
    cmp w23, #1
    b.le 3b
    add w22, w22, #1
    cmp w22, #1
    b.le 2b
    add w21, w21, #1
    cmp w21, #1
    b.le 1b
    ADR x24, em_frametag
    ldr w9, [x24]
    cbnz w9, 4f
    mov w0, #0                      ; block tags
    CSTR x1, "minecraft:conduit_effect_block"
    bl _tag_find
    add w9, w0, #1
    str w9, [x24]
4:  mov w21, #-2                    ; then three rings of 5 x 5
41: mov w22, #-2
42: mov w23, #-2
43: mul w9, w21, w21                ; 0, 1 or 4
    mul w10, w22, w22
    mul w11, w23, w23
    orr w12, w9, w10
    orr w12, w12, w11
    tbz w12, #2, 5f                 ; none is 2 away
    cbz w9, 44f
    cbz w10, 44f
    cbnz w11, 5f                    ; on none of the three planes
44: bl Lconduit_at
    cbz w0, 5f
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldr w0, [x24]
    sub w0, w0, #1
    bl _tag_has
    add w26, w26, w0
5:  add w23, w23, #1
    cmp w23, #2
    b.le 43b
    add w22, w22, #1
    cmp w22, #2
    b.le 42b
    add w21, w21, #1
    cmp w21, #2
    b.le 41b
    cmp w26, #16
    cset w27, hs
6:  str w27, [x19, #BA_STATE]
    cmp w26, #42
    cset w9, hs
    str w9, [x19, #BA_FLIPT]        ; it hunts
7:  ldr w9, [x19, #BA_STATE]
    cbz w9, 9f
    ldr s0, [x19, #BA_NOW]
    fmov s1, #1.0
    fadd s0, s0, s1
    str s0, [x19, #BA_NOW]
9:  LEAVE
; the block at x19's place + w21, w22, w23 -> w0 state
Lconduit_at:
    ldp w0, w1, [x19, #BA_POS]
    ldr w2, [x19, #BA_POS+8]
    add w0, w0, w21
    add w1, w1, w22
    add w2, w2, w23
    b _world_get_block

; Lbook_tick(x0 const PL* or 0), x19 BA*: EnchantingTableBlockEntity.bookAnimationTick
Lbook_tick:
    ENTER
    ldr s0, [x19, #BA_NOW]
    str s0, [x19, #BA_OLD]
    ldr s0, [x19, #BA_TURN]
    str s0, [x19, #BA_OTURN]
    ldr s8, [x19, #BA_NOW]
    ldr s9, [x19, #BA_TTURN]
    FK s10, 0.1
    cbz x0, 3f
    ldr w9, [x0, #PL_MODE]
    cmp w9, #GM_SPECT
    b.eq 3f
    ldp d0, d1, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS+16]
    ldp w9, w10, [x19, #BA_POS]
    ldr w11, [x19, #BA_POS+8]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fmov d6, #0.5
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d1, d1, d4
    fsub d3, d0, d3
    fsub d0, d2, d5                 ; atan2(z, x)
    fmul d4, d1, d1
    fmadd d4, d3, d3, d4
    fmadd d4, d0, d0, d4
    fmov d5, #9.0                   ; three blocks
    fcmp d4, d5
    b.pl 3f
    fmov d1, d3
    bl _atan2
    fcvt s9, d0
    fadd s8, s8, s10
    ADR x21, em_rnd
    fmov s0, #0.5
    fcmp s8, s0
    b.mi 1f
    mov x0, x21
    mov w1, #40
    bl _lr_bound
    cbnz w0, 4f
1:  mov x0, x21                     ; another page
    mov w1, #4
    bl _lr_bound
    mov w22, w0
    mov x0, x21
    mov w1, #4
    bl _lr_bound
    subs w22, w22, w0
    b.eq 1b
    scvtf s0, w22
    ldr s1, [x19, #BA_FLIPT]
    fadd s0, s0, s1
    str s0, [x19, #BA_FLIPT]
    b 4f
3:  FK s0, 0.02
    fadd s9, s9, s0
    fsub s8, s8, s10
4:  ldr s0, [x19, #BA_TURN]
    bl Lwrap_pi
    fmov s11, s0
    fmov s0, s9
    bl Lwrap_pi
    str s0, [x19, #BA_TTURN]
    fsub s0, s0, s11
    bl Lwrap_pi
    FK s1, 0.4
    fmadd s0, s0, s1, s11
    str s0, [x19, #BA_TURN]
    movi d0, #0
    fmov s2, #1.0
    fmax s8, s8, s0
    fmin s8, s8, s2
    str s8, [x19, #BA_NOW]
    ldr w9, [x19, #BA_TICKS]
    add w9, w9, #1
    str w9, [x19, #BA_TICKS]
    ldr s3, [x19, #BA_FLIP]
    str s3, [x19, #BA_OFLIP]
    ldr s0, [x19, #BA_FLIPT]
    fsub s0, s0, s3
    fmul s0, s0, s1
    FK s4, 0.2
    fneg s5, s4
    fmax s0, s0, s5
    fmin s0, s0, s4
    ldr s4, [x19, #BA_FLIPA]
    fsub s0, s0, s4
    FK s5, 0.9
    fmadd s4, s0, s5, s4
    str s4, [x19, #BA_FLIPA]
    fadd s3, s3, s4
    str s3, [x19, #BA_FLIP]
    LEAVE
; ================================================================ item frames and paintings
; crates/horizon-client/src/game/entities: frames.rs (bake_frame, frame_facing_rotation_for, frame_item_pose,
; frame_geometry), paintings.rs (painting_geometry); entities.rs (Painting::bounds, ItemFrame);
; crates/horizon-assets/src/bake.rs corners. The frame's shape and the sizes of the paintings are read from the
; player's jar when the first one is drawn.
; HG: what both keep in EN_DATA0
.set HG_POS, EN_DATA0       ; i32[3] the block it hangs in, for a painting as Horizon counts it (BlockAttachedEntity.pos)
.set HG_FACE, EN_DATA0+12   ; u32 Direction it looks to: down up north south west east. Paintings 2..5
.set HG_TURN, EN_DATA0+16   ; frame: i32 ItemRotation, 45 degrees each. The item is EN_STACK
.set HG_VARIANT, EN_DATA0+16 ; painting: const char* "minecraft:kebab"
.set FM_QUADS, 40           ; six cubes of six faces and some room
; FM: a baked frame
.set FM_MR, 0               ; MR[2], one per texture
.set FM_TEX, 2*MR_SIZE      ; their textures, 0 = none
.set FM_PT, FM_TEX+16       ; PT[2]
.set FM_USED, FM_PT+2*PT_SIZE ; u32 1 = tried
.set FM_SIZE, FM_USED+16
.set PV_N, 64
.set PV_SIZE, 32            ; const char* variant from Ldyn, texture, u32 w, h
.zerofill __DATA,__bss,em_fm,4*FM_SIZE,4
.zerofill __DATA,__bss,em_fq,4*FM_QUADS*QD_SIZE,4
.zerofill __DATA,__bss,em_pv,PV_N*PV_SIZE,4
.zerofill __DATA,__bss,em_hq,6*QD_SIZE,4    ; a painting's faces, and the model that has one of them
.zerofill __DATA,__bss,em_hmr,MR_SIZE,4
.zerofill __DATA,__bss,em_hpt,PT_SIZE,4
.section __DATA,__const
.p2align 3
t_frames:
    QS "item_frame"
    QS "glow_item_frame"
    QS "item_frame_map"
    QS "glow_item_frame_map"
t_hfaces:
    QS "down"
    QS "up"
    QS "north"
    QS "south"
    QS "west"
    QS "east"
.section __TEXT,__const
t_corners:                          ; bake.rs corners: bit 0 to.x, bit 1 to.y, bit 2 to.z
    .byte 4, 0, 1, 5
    .byte 2, 6, 7, 3
    .byte 3, 1, 0, 2
    .byte 6, 4, 5, 7
    .byte 2, 0, 4, 6
    .byte 7, 5, 1, 3
t_pshade: .byte 255, 204, 255, 127, 153, 153 ; painting_geometry: front, back, top, bottom, left, right
t_pcorners:                         ; the same bits: right, up, towards the viewer
    .byte 4, 5, 7, 6
    .byte 1, 0, 2, 3
    .byte 3, 2, 6, 7
    .byte 5, 4, 0, 1
    .byte 0, 4, 6, 2
    .byte 5, 1, 3, 7
.p2align 2
t_pnormals:
    .float 0, 0, 1
    .float 0, 0, -1
    .float 0, 1, 0
    .float 0, -1, 0
    .float -1, 0, 0
    .float 1, 0, 0
.text
; Lmr_one(x0 MR*, x1 PT*, x2 quads, w3 count): a model of one part
Lmr_one:
    mov w9, #1
    str w9, [x0, #MR_N]
    str x1, [x0, #MR_PARTS]
    str x2, [x0, #MR_QUADS]
    movi v0.16b, #MAX_PARTS
    add x9, x0, #MR_MAP
    mov w10, #384/16
1:  str q0, [x9], #16
    subs w10, w10, #1
    b.ne 1b
    movi v0.4s, #0
    stp q0, q0, [x1]
    str q0, [x1, #32]
    fmov s0, #1.0
    str s0, [x1, #F_XS*4]
    str s0, [x1, #F_YS*4]
    str s0, [x1, #F_ZS*4]
    mov w9, #-1
    strh w9, [x1, #PT_PARENT]
    strh w3, [x1, #PT_NQUADS]
    ret

; Ljfloat(x0 text, x1 len, x2 path) -> s0, w0 1 when there is a number
Ljfloat:
    stp x29, x30, [sp, #-48]!
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    movi d0, #0
    cset w0, eq
    b.ne 1f
    ldr x0, [sp, #16+JV_PTR]
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    mov w0, #1
1:  ldp x29, x30, [sp], #48
    ret

; Lframe_model(w0 0..3) -> x0 FM*
.set LB_JV, 0
.set LB_TEXT, 32                    ; the model, its length, the template, its length
.set LB_BOX, 64                     ; f32 from[3], to[3], uv[4]
.set LB_KEY, 104                    ; texture of the first group
.set LB_PATH, 144
.set LB_NAME, 272
.set LB_SIZE, 416
Lframe_model:
    ENTER LB_SIZE
    mov w21, w0
    ADR x19, em_fm
    MOV32 w9, FM_SIZE
    umaddl x19, w21, w9, x19
    ldr w9, [x19, #FM_USED]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19, #FM_USED]
    ADR x22, em_fq
    MOV32 w9, FM_QUADS*QD_SIZE
    umaddl x22, w21, w9, x22        ; next quad
    ADR x9, t_frames
    ldr x0, [x9, w21, uxtw #3]
    CSTR x1, "assets/minecraft/models/block/%s.json"
    add x2, sp, #LB_TEXT
    bl Lread_named
    cbz x0, 9f
    ldp x0, x1, [sp, #LB_TEXT]
    CSTR x2, "parent"
    bl Ljname
    cbz x0, 8f
    CSTR x1, "assets/minecraft/models/%s.json"
    add x2, sp, #LB_TEXT+16
    bl Lread_named
    cbz x0, 8f
    mov w23, #0                     ; the group: all faces with one texture
    str wzr, [sp, #LB_KEY]
1:  mov x24, x22                    ; its first quad
    mov w25, #0                     ; faces, 6 to an element
2:  mov w9, #6
    udiv w26, w25, w9
    msub w27, w26, w9, w25
    cbnz w27, 3f
    mov w28, #0                     ; from, to
21: mov w9, #3
    udiv w10, w28, w9
    msub w11, w10, w9, w28
    CSTR x12, "from"
    CSTR x13, "to"
    cmp w10, #0
    csel x12, x12, x13, eq
    stp x26, x12, [sp, #-32]!
    str x11, [sp, #16]
    CSTR x2, "elements|%d|%s|%d"
    add x0, sp, #32+LB_PATH
    mov x1, #128
    bl _snprintf
    add sp, sp, #32
    ldp x0, x1, [sp, #LB_TEXT+16]
    add x2, sp, #LB_PATH
    bl Ljfloat
    cbz w0, 6f                      ; no more elements
    mov w9, #0x3D800000
    fmov s1, w9
    fmul s0, s0, s1
    add x9, sp, #LB_BOX
    str s0, [x9, w28, uxtw #2]
    add w28, w28, #1
    cmp w28, #6
    b.lo 21b
3:  ADR x9, t_hfaces
    ldr x9, [x9, w27, uxtw #3]
    stp x26, x9, [sp, #-16]!
    CSTR x2, "elements|%d|faces|%s|texture"
    add x0, sp, #16+LB_PATH
    mov x1, #128
    bl _snprintf
    add sp, sp, #16
    ldp x0, x1, [sp, #LB_TEXT+16]
    add x2, sp, #LB_PATH
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 5f                         ; no such face
    mov x0, sp
    add x1, sp, #LB_NAME
    mov x2, #32
    bl _json_str
    cmp x0, #1
    b.le 5f
    ldrb w9, [sp, #LB_KEY]
    cbnz w9, 31f
    ldr x9, [sp, #LB_NAME]          ; the first face says what the first group is
    str x9, [sp, #LB_KEY]
    ldr x9, [sp, #LB_NAME+8]
    str x9, [sp, #LB_KEY+8]
31: add x0, sp, #LB_NAME
    add x1, sp, #LB_KEY
    bl _strcmp
    cmp w0, #0
    cset w9, ne
    cmp w9, w23
    b.ne 5f
    ldr x9, [x19, #FM_TEX]
    cbz w23, 32f
    ldr x9, [x19, #FM_TEX+8]
32: cbnz x9, 33f
    add x9, sp, #LB_NAME+1          ; what the frame has for "#back" and "#wood"
    str x9, [sp, #-16]!
    CSTR x2, "textures|%s"
    add x0, sp, #16+LB_PATH
    mov x1, #128
    bl _snprintf
    add sp, sp, #16
    ldp x0, x1, [sp, #LB_TEXT]
    add x2, sp, #LB_PATH
    bl Ljname
    cbz x0, 5f
    mov x1, x0
    CSTR x0, "/%s"
    bl Ldyn
    add x9, x19, #FM_TEX
    str x0, [x9, w23, uxtw #3]
33: mov w28, #0                     ; uv
34: ADR x9, t_hfaces
    ldr x9, [x9, w27, uxtw #3]
    stp x26, x9, [sp, #-32]!
    str x28, [sp, #16]
    CSTR x2, "elements|%d|faces|%s|uv|%d"
    add x0, sp, #32+LB_PATH
    mov x1, #128
    bl _snprintf
    add sp, sp, #32
    ldp x0, x1, [sp, #LB_TEXT+16]
    add x2, sp, #LB_PATH
    bl Ljfloat
    mov w9, #0x3D800000
    fmov s1, w9
    fmul s0, s0, s1
    add x9, sp, #LB_BOX+24
    str s0, [x9, w28, uxtw #2]
    add w28, w28, #1
    cmp w28, #4
    b.lo 34b
    ADR x9, t_corners
    add x9, x9, w27, uxtw #2
    add x10, sp, #LB_BOX
    mov x11, x22
    mov w12, #0
35: ldrb w13, [x9, x12]
    ubfx w14, w13, #0, #1
    ubfx w15, w13, #1, #1
    ubfx w16, w13, #2, #1
    mov w17, #3
    mul w14, w14, w17
    mul w15, w15, w17
    mul w16, w16, w17
    add w15, w15, #1
    add w16, w16, #2
    ldr s0, [x10, w14, uxtw #2]
    ldr s1, [x10, w15, uxtw #2]
    ldr s2, [x10, w16, uxtw #2]
    fmov s3, #0.5                   ; from the middle of the block
    fsub s0, s0, s3
    fsub s1, s1, s3
    fsub s2, s2, s3
    stp s0, s1, [x11]
    str s2, [x11, #8]
    cmp w12, #2                     ; u0 v0, u0 v1, u1 v1, u1 v0
    cset w14, hs
    sub w15, w12, #1
    cmp w15, #2
    cset w15, lo
    add x16, x10, #24
    lsl w14, w14, #1
    lsl w15, w15, #1
    add w15, w15, #1
    ldr s0, [x16, w14, uxtw #2]
    ldr s1, [x16, w15, uxtw #2]
    stp s0, s1, [x11, #12]
    add x11, x11, #20
    add w12, w12, #1
    cmp w12, #4
    b.lo 35b
    movi v0.4s, #0
    str q0, [x22, #QD_NORMAL]
    ADR x9, t_axis                  ; the normal of that side
    ldrb w9, [x9, w27, uxtw]
    fmov s0, #1.0
    fmov s1, #-1.0
    tst w27, #1
    fcsel s0, s0, s1, ne
    add x10, x22, #QD_NORMAL
    str s0, [x10, w9, uxtw #2]
    add x22, x22, #QD_SIZE
5:  add w25, w25, #1
    cmp w25, #6*8
    b.lo 2b
6:  sub x3, x22, x24
    mov x9, #QD_SIZE
    udiv x3, x3, x9
    mov w9, #MR_SIZE
    umaddl x0, w23, w9, x19
    mov w9, #PT_SIZE
    add x1, x19, #FM_PT
    umaddl x1, w23, w9, x1
    mov x2, x24
    bl Lmr_one
    add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    ldr x0, [sp, #LB_TEXT+16]
    bl _free
8:  ldr x0, [sp, #LB_TEXT]
    bl _free
9:  mov x0, x19
    LEAVE
.section __TEXT,__const
t_axis: .byte 1, 1, 2, 2, 0, 0
.text
; Lread_named(x0 name, x1 format, x2 u64 out[2]) -> x0 the file, also in out with its length, or 0
Lread_named:
    ENTER 208
    mov x19, x2
    mov x9, x0
    mov x2, x1
    str x9, [sp, #-16]!
    add x0, sp, #32
    mov x1, #192
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    add x1, x19, #8
    bl _assets_read
    str x0, [x19]
    LEAVE
; Ljname(x0 text, x1 len, x2 path) -> x0 the resource name there without "minecraft:", until the next call, or 0
.zerofill __DATA,__bss,em_jname,128,4
Ljname:
    ENTER 32
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    mov x0, sp
    ADR x1, em_jname
    mov x2, #128
    bl _json_str
    cmp x0, #0
    b.le 8f
    ADR x0, em_jname
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    ADR x9, em_jname
    add x10, x9, #10
    cmp w0, #0
    csel x0, x10, x9, eq
    LEAVE
8:  mov x0, #0
    LEAVE

; Lhang(x19 EN): E_MX from its position to the middle of the block in HG_POS
Lhang:
    ADR x9, em_fr
    ldp d3, d4, [x9, #FR_POS]
    ldr d5, [x9, #FR_POS+16]
    add x9, x19, #HG_POS
    ldr w11, [x9, #8]
    ldp w9, w10, [x9]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    b Lmx_move

.section __TEXT,__const
.p2align 1
em_frameyaw: .short 0, 180, 360, 180, 270, 450       ; 180 + 90 * (-1, -1, 2, 0, 1, 3) and -90, 90 for the flat ones
.text
.p2align 2
PFN Lobj_frame
    ldr x9, [x20, #E_SP]            ; a glow item frame?
    ldr x9, [x9, #SP_NAME]
    ldrb w9, [x9, #10]
    cmp w9, #'g'
    cset w24, eq
    bl Lhang
    ldr w23, [x19, #HG_FACE]
    cmp w23, #5
    b.hi 9f
    cmp w23, #2
    b.hs 1f
    FK s0, 1.5707964                ; on the floor or the ceiling
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s0, s1, eq
    bl Lmx_rx
    FK s0, 3.1415927
    b 2f
1:  mov w0, w23
    bl Lyaw                         ; 180 degrees - toYRot
    FK s1, 3.1415927
    fadd s0, s0, s1
2:  bl Lmx_ry
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    mov w25, #0                     ; it has something, 2 a map
    cmp w9, #0
    b.le 3f
    mov w25, #1
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:map_id"
    sub sp, sp, #NV_SIZE
    mov x2, sp
    bl _item_comp_get
    add sp, sp, #NV_SIZE
    cmp w0, #0
    cinc w25, w25, ne
3:  ldr w9, [x19, #EN_FLAGS]
    and w26, w9, #EF2_INVISIBLE
    cbnz w26, 5f
    cmp w25, #2
    cset w0, eq
    add w0, w24, w0, lsl #1
    bl Lframe_model
    mov x27, x0
    ldr w28, [x20, #E_PLAIN]        ; ItemFrameRenderer.getBlockLightLevel
    cbz w24, 31f
    and w9, w28, #15
    mov w10, #5
    cmp w9, w10
    csel w9, w9, w10, hi
    bfi w28, w9, #0, #4
31: mov w23, #0
4:  add x9, x27, #FM_TEX
    ldr x0, [x9, w23, uxtw #3]
    cbz x0, 41f
    bl Ltexture
    str x0, [sp, #-16]!
    mov w9, #MR_SIZE
    umaddl x0, w23, w9, x27
    bl Lset_model
    ldr x1, [sp], #16
    mov w0, #-1
    mov w2, w28
    mov w3, #2
    bl Ldraw
41: add w23, w23, #1
    cmp w23, #2
    b.lo 4b
5:  cmp w25, #2
    b.ne 6f
    bl Lmap_framed                  ; mapdraw.inc
    b 9f
6:  cbz w25, 9f
    movi d0, #0
    movi d1, #0
    fmov s2, #0.5
    FK s3, 0.4375
    cmp w26, #0
    fcsel s2, s2, s3, ne
    bl Lmx_move
    ldr w9, [x19, #HG_TURN]
    scvtf s0, w9
    FK s1, 0.7853982
    fmul s0, s0, s1
    bl Lmx_rz
    fmov s0, #0.5
    bl Lmx_scale
    ; frames.rs visual_rotation_y_degrees: down up north south west east
    ldr w9, [x19, #HG_FACE]
    ldr w10, [x19, #HG_TURN]
    ADR x11, em_frameyaw
    ldrsh w11, [x11, w9, uxtw #1]
    mov w12, #45
    madd w9, w10, w12, w11
    scvtf s0, w9
    bl Lowner
    add x0, x19, #EN_STACK
    mov w1, #7                      ; fixed
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    mov w9, #0xff
    cmp w24, #0
    csel w1, w9, w1, ne
    bl Lil_draw
9:  PRET

; Lvariant(x0 cstr) -> x0 PV* or 0: size and picture of a painting
Lvariant:
    ENTER 48
    mov x1, x0
    CSTR x0, "%s"
    bl Ldyn
    mov x21, x0
    ADR x19, em_pv
    mov w22, #PV_N
1:  ldr x9, [x19]
    cbz x9, 2f
    cmp x9, x21
    b.eq 7f
    add x19, x19, #PV_SIZE
    subs w22, w22, #1
    b.ne 1b
    b 8f
2:  str x21, [x19]
    mov x0, x21
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x21, #10
    cmp w0, #0
    csel x0, x9, x21, eq
    CSTR x1, "data/minecraft/painting_variant/%s.json"
    mov x2, sp
    bl Lread_named
    cbz x0, 8f
    ldp x0, x1, [sp]
    CSTR x2, "width"
    bl Ljfloat
    fcvtzu w23, s0
    ldp x0, x1, [sp]
    CSTR x2, "height"
    bl Ljfloat
    fcvtzu w24, s0
    ldp x0, x1, [sp]
    CSTR x2, "asset_id"
    bl Ljname
    cbz x0, 3f
    mov x1, x0
    CSTR x0, "/painting/%s"
    bl Ldyn
    str x0, [x19, #8]
    stp w23, w24, [x19, #16]
3:  ldr x0, [sp]
    bl _free
7:  ldr x9, [x19, #8]
    cmp x9, #0
    csel x0, x19, xzr, ne
    LEAVE
8:  mov x0, #0
    LEAVE

PFN Lobj_painting
    ldr x0, [x19, #HG_VARIANT]
    cbz x0, 9f
    bl Lvariant
    cbz x0, 9f
    mov x23, x0
    ldr w24, [x19, #HG_FACE]
    sub w9, w24, #2
    cmp w9, #3
    b.hi 9f
    bl Lhang
    mov w0, w24
    bl Lyaw
    bl Lmx_ry                       ; x to the viewer's right, z out of the wall
    ldp w9, w10, [x23, #16]
    movi d3, #0
    fmov s4, #0.5
    tst w9, #1
    fcsel s0, s3, s4, ne            ; an even size hangs half a block aside
    tst w10, #1
    fcsel s1, s3, s4, ne
    FK s2, -0.46875
    scvtf s8, w9
    scvtf s9, w10
    fmul s8, s8, s4
    fmul s9, s9, s4
    bl Lmx_move
    FK s10, 0.03125
    ADR x25, em_hq
    mov w26, #0
1:  ADR x9, t_pcorners
    add x9, x9, w26, uxtw #2
    mov w10, #0
    fmov s5, #1.0
    FK s6, 0.0625                   ; the edges show a strip of the back
    cmp w26, #2
    fcsel s5, s5, s6, lo
    movi d7, #0
2:  ldrb w11, [x9, x10]
    fneg s0, s8
    fneg s1, s9
    fneg s2, s10
    tst w11, #1
    fcsel s0, s8, s0, ne
    tst w11, #2
    fcsel s1, s9, s1, ne
    tst w11, #4
    fcsel s2, s10, s2, ne
    fmov s4, #1.0
    sub w12, w10, #1
    cmp w12, #2
    fcsel s3, s4, s7, lo            ; u 0 1 1 0
    cmp w10, #2
    fcsel s4, s5, s7, lo            ; v 1 1 0 0
    stp s0, s1, [x25]
    stp s2, s3, [x25, #8]
    str s4, [x25, #16]
    add x25, x25, #20
    add w10, w10, #1
    cmp w10, #4
    b.lo 2b
    ADR x9, t_pnormals
    mov w10, #12
    umaddl x9, w26, w10, x9
    ldr d0, [x9]
    ldr s1, [x9, #8]
    str d0, [x25]
    str s1, [x25, #8]
    str wzr, [x25, #12]
    add x25, x25, #16
    add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    mov w26, #0
3:  ADR x2, em_hq
    mov w9, #QD_SIZE
    umaddl x2, w26, w9, x2
    ADR x0, em_hmr
    ADR x1, em_hpt
    mov w3, #1
    bl Lmr_one
    ADR x0, em_hmr
    bl Lset_model
    CSTR x9, "/painting/back"
    ldr x0, [x23, #8]
    cmp w26, #0
    csel x0, x0, x9, eq
    bl Ltexture
    mov x1, x0
    ADR x9, t_pshade
    ldrb w9, [x9, w26, uxtw]
    MOV32 w10, 0x010101
    mul w0, w9, w10
    orr w0, w0, #0xff000000
    ldr w2, [x20, #E_PLAIN]
    mov w3, #3
    bl Ldraw
    add w26, w26, #1
    cmp w26, #6
    b.lo 3b
9:  PRET

; ================================================================ the guardian's beam
; crates/horizon-client/src/mobs/guardian.rs beam, beam_geometry, attack_duration; game/mobs/creatures/mod.rs
; beam_target and the call. HD_FLAGS and HD_B of hostile.s, the target from EN_TARGET
.set GB_ON, EN_DATA0+8              ; HD_FLAGS, bit 0 HDF_CHARGED
.set GB_TICKS, EN_DATA0+4           ; HD_B
.set GB_N, 128                      ; quads: 24 blocks of beam, more than a guardian can reach
.zerofill __DATA,__bss,em_player,8,3 ; const PL* of the last _entm_be_tick
.zerofill __DATA,__bss,em_src,8,3  ; const EN* being drawn: in the copy EN_DATA0 is the pose's
.zerofill __DATA,__bss,em_gq,GB_N*QD_SIZE,4
.section __TEXT,__const
.p2align 2
t_gb:                               ; angle in quarters of pi, radius: w e n s, then the cap wn en es ws
    .float 4, 0.2, 0, 0.2, 2, 0.2, 6, 0.2
    .float 3, 0.282, 1, 0.282, 7, 0.282, 5, 0.282
.text
; Lbeam: after the guardian itself. x19 = EN copy, x20 = em
Lbeam:
    ENTER 80
    ADR x9, em_src
    ldr x24, [x9]
    ldr w9, [x24, #GB_ON]
    tbz w9, #0, 9f
    ldr x21, [x19, #EN_TARGET]
    cbz x21, 9f
    ldr x9, [x20, #E_SP]
    ldr x22, [x9, #SP_NAME]
    mov x0, x22
    CSTR x1, "minecraft:guardian"
    bl _strcmp
    mov w23, #80                    ; attack_duration
    cbz w0, 1f
    mov x0, x22
    CSTR x1, "minecraft:elder_guardian"
    bl _strcmp
    mov w23, #60
    cbnz w0, 9f
1:  VLD s8, PART
    fcvt d6, s8
    fmov s3, #0.5
    cmp x21, #1
    b.eq 2f
    add x9, x21, #EN_PREV
    add x10, x21, #EN_POS
    ldr s7, [x21, #EN_HEIGHT]
    b 3f
2:  ADR x9, em_player
    ldr x10, [x9]                   ; PL_POS
    cbz x10, 9f
    add x9, x10, #PL_PREV
    PLHEIGHT s7, x10
3:  fmul s7, s7, s3                 ; to the middle of the target
    fcvt d7, s7
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x10]
    ldr d5, [x10, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmadd d0, d3, d6, d0
    fmadd d1, d4, d6, d1
    fmadd d2, d5, d6, d2
    fadd d1, d1, d7
    add x9, x19, #EN_PREV           ; the eye
    add x10, x19, #EN_POS
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    ldp d16, d17, [x10]
    ldr d18, [x10, #16]
    fsub d16, d16, d3
    fsub d17, d17, d4
    fsub d18, d18, d5
    fmadd d3, d16, d6, d3
    fmadd d4, d17, d6, d4
    fmadd d5, d18, d6, d5
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s9, d0
    fcvt s11, d2
    str d1, [sp]
    mov w0, #SEC_ENTTYPES
    add x1, sp, #8
    bl _pack_sec
    cbz x0, 9f
    ldr w9, [x19, #EN_TYPE]
    add x0, x0, x9, lsl #6          ; ET_SIZE
    ldr s15, [x0, #ET_EYE]
    ldr d1, [sp]
    fcvt d0, s15
    fsub d1, d1, d0
    fcvt s10, d1
    fmul s0, s9, s9                 ; s9 s10 s11 from the eye to the target, s12 its length
    fmadd s0, s10, s10, s0
    fmadd s0, s11, s11, s0
    fsqrt s12, s0
    ldr w9, [x24, #GB_TICKS]
    scvtf s13, w9
    fadd s13, s13, s8               ; time
    ; E_MX = the eye, turned along the beam
    bl Lplace
    movi d0, #0
    fmov s1, s15
    movi d2, #0
    bl Lmx_move
    fmov s0, s11
    fmov s1, s9
    bl _atan2f
    FK s1, 1.5707964
    fsub s0, s1, s0
    bl Lmx_ry
    movi d0, #0
    fcmp s12, #0.0
    b.eq 4f
    fdiv s0, s10, s12
    fmov s1, #1.0
    fmov s2, #-1.0
    fmin s0, s0, s1
    fmax s0, s0, s2
4:  bl _acosf
    bl Lmx_rx
    fmov s0, #1.0
    fadd s12, s12, s0               ; one block into the target
    ; the eight corners
    FK s0, 0.05
    fmul s0, s13, s0
    fmov s1, #-1.5
    fmul s14, s0, s1
    ADR x24, t_gb
    add x25, sp, #16
    mov w26, #8
5:  ldp s0, s9, [x24], #8
    FK s1, 0.7853982
    fmul s0, s0, s1
    fadd s10, s14, s0
    MCOS s0, s10
    fmul s0, s0, s9
    str s0, [x25], #4
    MSIN s0, s10
    fmul s0, s0, s9
    str s0, [x25], #4
    subs w26, w26, #1
    b.ne 5b
    ; the sides, cut wherever the picture starts again
    fmov s2, #0.5
    fmov s1, #1.0
    fmul s0, s13, s2
    frintz s3, s0
    fsub s0, s0, s3
    fsub s8, s0, s1                 ; min_v
    fmov s3, #2.5
    fmul s10, s12, s3
    fadd s9, s8, s10                ; max_v
    fsub s10, s9, s8
    ADR x24, em_gq
    mov w25, #0
    FK s16, 0.4999
    movi d17, #0
    frintm s4, s8                   ; k
6:  fcmp s4, s9
    b.pl 8f
    cmp w25, #GB_N-3
    b.hs 8f
    fadd s7, s4, s1
    fmax s5, s8, s4                 ; v0, v1
    fmin s6, s9, s7
    fsub s18, s5, s8
    fdiv s18, s18, s10
    fmul s18, s18, s12              ; y0
    fsub s19, s6, s8
    fdiv s19, s19, s10
    fmul s19, s19, s12              ; y1
    fsub s5, s5, s4                 ; t0, t1
    fsub s6, s6, s4
    add x9, sp, #16
    mov w10, #2
7:  ldp s20, s21, [x9], #8
    ldp s22, s23, [x9], #8
    stp s20, s19, [x24]
    stp s21, s16, [x24, #8]
    stp s6, s20, [x24, #16]
    stp s18, s21, [x24, #24]
    stp s16, s5, [x24, #32]
    stp s22, s18, [x24, #40]
    stp s23, s17, [x24, #48]
    stp s5, s22, [x24, #56]
    stp s19, s23, [x24, #64]
    stp s17, s6, [x24, #72]
    stp s17, s1, [x24, #QD_NORMAL]
    str s17, [x24, #QD_NORMAL+8]
    add x24, x24, #QD_SIZE
    add w25, w25, #1
    subs w10, w10, #1
    b.ne 7b
    fmov s4, s7
    b 6b
8:  fcvtms w9, s13                  ; the cap, one of two pictures each tick
    fmov s2, #0.5
    movi d3, #0
    tst w9, #1
    fcsel s3, s2, s3, eq            ; base
    fadd s4, s3, s2
    add x9, sp, #48
    ldp s20, s21, [x9]
    stp s20, s12, [x24]
    stp s21, s2, [x24, #8]
    ldp s20, s21, [x9, #8]
    stp s4, s20, [x24, #16]
    stp s12, s21, [x24, #24]
    stp s1, s4, [x24, #32]
    ldp s20, s21, [x9, #16]
    stp s20, s12, [x24, #40]
    stp s21, s1, [x24, #48]
    ldp s20, s21, [x9, #24]
    stp s3, s20, [x24, #56]
    stp s12, s21, [x24, #64]
    stp s2, s3, [x24, #72]
    stp s17, s1, [x24, #QD_NORMAL]
    str s17, [x24, #QD_NORMAL+8]
    add w3, w25, #1
    ADR x0, em_hmr
    ADR x1, em_hpt
    ADR x2, em_gq
    bl Lmr_one
    ADR x0, em_hmr
    bl Lset_model
    CSTR x0, "guardian/guardian_beam"
    bl Ltexture
    mov x1, x0
    ucvtf s0, w23
    fdiv s0, s13, s0
    fmul s0, s0, s0                 ; the square of the scale
    MOV32 w9, 0x433F0000            ; 191
    fmov s1, w9
    fmul s1, s0, s1
    fcvtzu w9, s1
    fmov s1, #16.0
    fmov s2, #4.0
    fmul s1, s1, s2
    fmul s1, s0, s1
    fcvtzu w10, s1
    mov w12, #255
    mov w13, #128
    subs w10, w13, w10
    csel w10, w10, wzr, hs
    add w11, w9, #32
    cmp w11, w12
    csel w11, w11, w12, lo
    add w9, w9, #64
    cmp w9, w12
    csel w9, w9, w12, lo
    orr w0, w9, w11, lsl #8
    orr w0, w0, w10, lsl #16
    orr w0, w0, #0xff000000
    mov w2, #0xff
    mov w3, #1
    bl Ldraw
9:  LEAVE

; Lplace: E_MX = where the entity is drawn, not turned
Lplace:
    ADR x9, em_cagep                ; in a spawner it has another one
    ldr x9, [x9]
    cbz x9, 1f
    ldp q2, q3, [x9]
    ldp q4, q5, [x9, #32]
    b 2f
1:
    movi v0.4s, #0
    fmov s1, #1.0
    mov v2.16b, v0.16b
    mov v3.16b, v0.16b
    mov v4.16b, v0.16b
    mov v2.s[0], v1.s[0]
    mov v3.s[1], v1.s[0]
    mov v4.s[2], v1.s[0]
    ADR x9, em_at
    ldr q5, [x9]
    mov v5.s[3], v1.s[0]
2:  add x9, x20, #E_MX
    stp q2, q3, [x9]
    stp q4, q5, [x9, #32]
    ret

; ================================================================ the glint
; crates/horizon-client/src/item_render.rs Glint, GlintFrame, Foil; mobs/render.rs armor_glint_overlays;
; horizon-client-render/src/entity.wgsl glint_over, armor_glint_uv. The shader does the work: it finds the two
; pictures at texels 0, 0 and 128, 0 of the first page of the skins, moves them by FP_GLINT and adds their square
.ifndef FP_GLINT
.set FP_GLINT, 428      ; u32 Glint::scroll_ticks | glintStrength * 255 << 24, 0 = no glint (_entm_frame_end)
.endif
.zerofill __DATA,__bss,em_glok,4,2   ; 0 not read yet, 1 there, 2 not where the shader looks
.section __DATA,__data
.p2align 2
em_foil: .long 0                    ; LAY_GLINT when the stack last asked about has it
em_glint: .long 0                   ; right after em_foil: what is being drawn has it
em_glopt: .float 0.5, 0.75          ; glintSpeed, glintStrength
.text
; _entm_set_glint(s0 glintSpeed, s1 glintStrength), 0..1 as in options.txt. Until then their defaults
FN _entm_set_glint
    ADR x9, em_glopt
    stp s0, s1, [x9]
    ret
; Lglint_ready() -> w0 LAY_GLINT when the pictures are there, else 0
Lglint_ready:
    ADR x9, em_glok
    ldr w10, [x9]
    cbz w10, 1f
    cmp w10, #1
    mov w0, #LAY_GLINT
    csel w0, w0, wzr, eq
    ret
1:  stp x29, x30, [sp, #-32]!
    mov w10, #2
    str w10, [x9]
    ADR x9, em_side                 ; the shader counts on 128 x 128
    mov w10, #128
    str w10, [x9]
    CSTR x0, "/misc/enchanted_glint_item"
    bl Ltexture
    str x0, [sp, #16]
    CSTR x0, "/misc/enchanted_glint_armor"
    bl Ltexture
    ADR x9, em_side
    str wzr, [x9]
    ldr x10, [sp, #16]
    ldr d0, [x10, #XR_UV]
    ldr d1, [x0, #XR_UV]
    fmov x11, d0
    fmov x12, d1
    MOV32 x13, 0x3D800000           ; 128 / 2048, 0
    ldr w14, [x10, #XR_LAYER]
    ldr w15, [x0, #XR_LAYER]
    cmp x11, #0
    ccmp x12, x13, #0, eq
    mov w13, #LAY_SKIN
    ccmp w14, w13, #0, eq
    ccmp w15, w13, #0, eq
    b.ne 2f
    ADR x9, em_glok
    mov w10, #1
    str w10, [x9]
2:  ldp x29, x30, [sp], #32
    b Lglint_ready
; Lfoil(x0 SK*) -> w0 0 or LAY_GLINT: a worn piece. Nothing without components has it
Lfoil:
    ldr x9, [x0, #SK_COMP]
    ADR x10, em_queryfn
    ldr x10, [x10]
    cbz x9, 1f
    cbz x10, 1f
    stp x29, x30, [sp, #-16]!
    blr x10
    ldp x29, x30, [sp], #16
    cmp w1, #1
    b.eq Lglint_ready
1:  mov w0, #0
    ret
; Lspecial_foil(x21 type): of the special models only shield and trident take it (item_render/special.rs)
Lspecial_foil:
    ADR x9, em_glint
    ldr w10, [x9]
    cbz w10, 1f
    stp x29, x30, [sp, #-16]!
    mov x0, x21
    CSTR x1, "shield"
    bl _strcmp
    cbz w0, 2f
    mov x0, x21
    CSTR x1, "trident"
    bl _strcmp
    cbz w0, 2f
    ADR x9, em_glint
    str wzr, [x9]
2:  ldp x29, x30, [sp], #16
1:  ret
; Lglint_word(x0 FP*): FP_GLINT from FP_TIME
Lglint_word:
    ldr s0, [x0, #FP_TIME]
    ADR x9, em_glopt
    ldp s1, s2, [x9]
    fcvt d0, s0
    fcvt d1, s1
    mov w9, #8000                   ; Util.getMillis() * glintSpeed * 8
    ucvtf d3, w9
    fmul d0, d0, d3
    fmul d0, d0, d1
    fcvtzu x9, d0
    MOV32 x10, 330000
    udiv x11, x9, x10
    msub x9, x11, x10, x9
    MOV32 w10, 0x437F0000           ; 255
    fmov s0, w10
    fmul s2, s2, s0
    fcvtnu w10, s2
    orr w9, w9, w10, lsl #24
    str w9, [x0, #FP_GLINT]
    ret

; ================================================================ fire over the player's own screen
; crates/horizon-client-render/src/screen_effects.rs hand_scale, ScreenEffects::build (on_fire)
.zerofill __DATA,__bss,em_fire1,4,2 ; tile id + 1 of block/fire_1
.section __TEXT,__const
.p2align 2
t_ownfire:                          ; the corners from the middle, then u, v
    .float -0.5, -0.5, 1, 1
    .float 0.5, -0.5, 0, 1
    .float 0.5, 0.5, 0, 0
    .float -0.5, 0.5, 1, 0
.text
; _entm_build_fire(x0 const FP*, x1 EV *buf, w2 quads that fit) -> w0 quads, 2 or 0: the flames in front of the eyes of
; a player who burns, to append to the quads of _entm_build_hand. In first person, not for a spectator. FP_HANDVP must
; be set: the quads are placed so that it puts them where they belong, whatever its bob and field of view are
FN _entm_build_fire
    ENTER 80
    mov x21, x1
    cmp w2, #2
    b.lo 8f
    mov x22, x0
    ADR x19, em_fire1
    ldr w23, [x19]
    cbnz w23, 1f
    CSTR x0, "block/fire_1"
    bl _model_tile_find
    adds w23, w0, #1
    b.eq 8f
    str w23, [x19]
1:  sub w23, w23, #1
    MOV32 w9, (LAY_TILE|1<<26)      ; EL_BARE: neither light nor fog
    orr w23, w23, w9
    add x9, x22, #FP_HANDVP
    ld4 {v0.4s-v3.4s}, [x9]         ; rows: x y z of the first are f / aspect long, of the second f
    mov v0.s[3], wzr
    mov v1.s[3], wzr
    fmul v0.4s, v0.4s, v0.4s
    fmul v1.4s, v1.4s, v1.4s
    faddp v0.4s, v0.4s, v1.4s
    faddp v0.4s, v0.4s, v0.4s
    mov s1, v0.s[1]
    fcmp s0, #0.0
    b.eq 8f
    fdiv s0, s1, s0
    fsqrt s8, s0                    ; aspect
    mov x0, sp
    add x1, x22, #FP_HANDVP
    bl _mat_inverse
    FK s9, 2.8562960                ; 1 / (0.5 tan 35 degrees)
    fdiv s8, s9, s8
    ldp q28, q29, [sp]
    ldp q30, q31, [sp, #32]
    FK s0, 0.9                      ; in front of the hands
    fmla v31.4s, v30.4s, v0.s[0]
    FK s10, 0.24
    FK s11, 0.17364818              ; sin and cos of 10 degrees
    FK s12, 0.98480775
    FK s13, 0.3
    fneg s14, s11                   ; the first by -10
    mov w9, #2
2:  ADR x10, t_ownfire
    mov w11, #4
    fmov s7, #0.5
    fnmul s6, s7, s14               ; -0.5 sin + dx
    fadd s6, s6, s10
3:  ldp s0, s1, [x10], #8
    ldr d5, [x10], #8
    fmadd s0, s0, s12, s6
    fsub s1, s1, s13
    fmul s0, s0, s8
    fmul s1, s1, s9
    fmul v4.4s, v28.4s, v0.s[0]
    fmla v4.4s, v29.4s, v1.s[0]
    fadd v4.4s, v4.4s, v31.4s
    dup v3.4s, v4.s[3]
    fdiv v4.4s, v4.4s, v3.4s
    str d4, [x21, #EV_X]
    mov s3, v4.s[2]
    str s3, [x21, #EV_Z]
    stur d5, [x21, #EV_U]
    MOV32 w12, 0xE5FFFFFF
    stp w23, w12, [x21, #EV_LAYER]
    mov w12, #0xff
    str w12, [x21, #EV_LIGHT]
    add x21, x21, #EV_SIZE
    subs w11, w11, #1
    b.ne 3b
    fmov s14, s11                   ; the second by 10, on the other side
    fneg s10, s10
    subs w9, w9, #1
    b.ne 2b
    mov w0, #2
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ skins and capes of players
; skin.s says who wears what and hands over 64 x 64 pixels; here they get a place in the entity textures. skins.rs
; SKIN_SLOTS: a place that is used goes to somebody else only after it has not been drawn for a while.
; SO: skin.s
.set SO_SKIN, 0
.set SO_SKINID, 8
.set SO_DEF, 12
.set SO_SLIM, 16
.set SO_CAPEID, 20
.set SO_CAPE, 24
.set SO_SIZE, 32
; SL: a place. Begins with the XR, whose address takes the place of a texture's name (Ltexture)
.set SL_ID, 32          ; u32 0 = free
.set SL_USED, 36        ; u32 frame
.set SL_PAGE, 40        ; u32 page, x, y in pixels
.set SL_X, 44
.set SL_Y, 48
.set SL_REST, 4         ; frames the GPU may still be reading it
.set SL_NEW, 8          ; at most in one frame
; CK: the point that trails a player (camera.rs AvatarBob)
.set CK_ID, 0           ; u32 EN_ID
.set CK_AGE, 4
.set CK_USED, 8         ; u32, 0 = free
.set CK_NOW, 16         ; f64[3]
.set CK_WAS, 40
.set CK_WING, 64        ; f32[3] the angles of the wings (LivingEntity.elytraAnimationState)
.set CK_WINGO, 76       ; those a tick before
.set CK_GLIDE, 88       ; i32 ticks of gliding
.set CK_VWAS, 96        ; f64[3] EN_VEL a tick before and now
.set CK_VNOW, 120
.set CK_SIZE, 144
.set MAX_CK, 128
.zerofill __DATA,__bss,em_sl,MAX_SL*SL_SIZE,4
.zerofill __DATA,__bss,em_ck,MAX_CK*CK_SIZE,4
.zerofill __DATA,__bss,em_cktick,4,2
.zerofill __DATA,__bss,em_ckp,8,3           ; CK* of the player being drawn, or 0
.zerofill __DATA,__bss,em_slframe,4,2
.zerofill __DATA,__bss,em_slnew,4,2
.zerofill __DATA,__bss,em_skinfn,24,3       ; the three functions
.zerofill __DATA,__bss,em_wear,16,3         ; XR* of the skin and the cape of the player being drawn, or 0
.zerofill __DATA,__bss,em_elytra,4,2
.zerofill __DATA,__bss,em_capeat,12,2       ; F_XR F_YR F_ZR of the cape
.text

; _entm_set_skins(x0 _skin_player, x1 _skin_head_item, x2 _skin_head_nbt), or zeros: everybody has a default skin then
FN _entm_set_skins
    ADR x9, em_skinfn
    stp x0, x1, [x9]
    str x2, [x9, #16]
    ret

; Lskin_place(w0 number of the picture, x1 its pixels) -> x0 its XR*, or 0: no place, the default does for now
Lskin_place:
    ENTER
    cbz x1, 9f
    mov w21, w0
    mov x22, x1
    ADR x19, em_sl
    ADR x9, em_slframe
    ldr w23, [x9]
    mov x24, #0                     ; the one that rests the longest
    mov w25, #SL_REST-1
    mov w26, #MAX_SL
1:  ldr w9, [x19, #SL_ID]
    cbz w9, 3f                      ; they fill up in order
    cmp w9, w21
    b.eq 8f
    ldr w9, [x19, #SL_USED]
    sub w9, w23, w9
    cmp w9, w25
    b.ls 2f
    mov w25, w9
    mov x24, x19
2:  add x19, x19, #SL_SIZE
    subs w26, w26, #1
    b.ne 1b
    mov x19, x24
    cbz x19, 9f
    mov w27, #0
    b 4f
3:  mov w27, #1
4:  ADR x28, em_slnew
    ldr w9, [x28]
    cmp w9, #SL_NEW
    b.hs 9f
    ldr w9, [x20, #E_NUP]
    cmp w9, #MAX_TEX
    b.hs 9f
    cbz w27, 5f
    bl Lglint_ready                 ; those two lie at the start of the first page
    mov w0, #1
    mov w1, #1
    bl Lcells
    tbnz w0, #31, 7f
    lsr w9, w0, #16
    and w10, w0, #0xff
    ubfx w11, w0, #8, #8
    lsl w10, w10, #6
    lsl w11, w11, #6
    stp w9, w10, [x19, #SL_PAGE]
    str w11, [x19, #SL_Y]
    add w12, w9, #1
    ldr w13, [x20, #E_NPAGES]
    cmp w12, w13
    csel w12, w12, w13, hi
    str w12, [x20, #E_NPAGES]
    orr w9, w9, #LAY_SKIN
    str w9, [x19, #XR_LAYER]
    MOV32 w12, 0x3A000000           ; 1/2048
    fmov s4, w12
    ucvtf s0, w10
    ucvtf s1, w11
    fmul s0, s0, s4
    fmul s1, s1, s4
    mov w12, #0x3D000000            ; 64/2048
    fmov s2, w12
    stp s0, s1, [x19]
    stp s2, s2, [x19, #8]
5:  ldr w9, [x28]
    add w9, w9, #1
    str w9, [x28]
    str w21, [x19, #SL_ID]
    mov w0, #64*64*4
    bl _rt_alloc
    mov x24, x0
    mov x1, x22
    mov w2, #64*64*4
    bl _memcpy
    ldr w9, [x20, #E_NUP]
    ADR x10, em_up
    add x10, x10, x9, lsl #5
    add w9, w9, #1
    str w9, [x20, #E_NUP]
    ldp w11, w12, [x19, #SL_PAGE]
    ldr w13, [x19, #SL_Y]
    MOV32 w14, 0x3D000000           ; 64/2048: a cape may have had the place
    str w14, [x19, #12]
    mov w14, #64
    stp w11, w12, [x10, #UP_PAGE]
    stp w13, w14, [x10, #UP_Y]
    str w14, [x10, #UP_H]
    str x24, [x10, #UP_PIX]
8:  str w23, [x19, #SL_USED]
    mov x0, x19
    LEAVE
7:  ADR x19, em_sl                  ; the pages are full: the ones there are must do
    mov x24, #0
    mov w25, #SL_REST-1
71: ldr w9, [x19, #SL_ID]
    cbz w9, 72f
    ldr w9, [x19, #SL_USED]
    sub w9, w23, w9
    cmp w9, w25
    b.ls 73f
    mov w25, w9
    mov x24, x19
73: add x19, x19, #SL_SIZE
    b 71b                           ; ends at the free one that brought us here
72: mov x19, x24
    cbnz x19, 5b
9:  mov x0, #0
    LEAVE

; Lwear(x0 u64 uuid[2], w1 1 = the one who plays here): E_VAR and em_wear
Lwear:
    ENTER SO_SIZE
    mov x19, x0
    ADR x21, em_wear
    stp xzr, xzr, [x21]
    ldp x9, x10, [x19]              ; DefaultPlayerSkin.get: hash mod 18
    eor x9, x9, x10
    lsr x10, x9, #32
    eor w9, w9, w10
    mov w10, #18
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    add w10, w9, #18
    cmp w9, #0
    csel w9, w10, w9, lt
    str w9, [x20, #E_VAR]
    ADR x9, em_skinfn
    ldr x9, [x9]
    cbz x9, 9f
    mov x2, sp
    blr x9
    ldr w0, [sp, #SO_SKINID]
    ldr x1, [sp, #SO_SKIN]
    bl Lskin_place
    cbz x0, 1f
    str x0, [x21]
    ldr w9, [sp, #SO_SLIM]
    cmp w9, #0
    mov w9, #9                      ; the rows' models: 0..8 slim, 9..17 wide
    csel w9, wzr, w9, ne
    str w9, [x20, #E_VAR]
1:  ldr w0, [sp, #SO_CAPEID]
    ldr x1, [sp, #SO_CAPE]
    bl Lskin_place
    str x0, [x21, #8]
    cbz x0, 9f
    mov w9, #0x3C800000             ; 32/2048: the models of cape and wings are made for 64 x 32
    str w9, [x0, #12]
9:  LEAVE

; Lhead_skin(x0 SK* or NV*, w1 number of its function) -> x0 what Ltexture takes: a player head's face
Lhead_skin:
    ENTER SO_SIZE
    CSTR x19, "player/slim/steve"
    ADR x9, em_skinfn
    ldr x9, [x9, w1, uxtw #3]
    cbz x9, 9f
    mov x1, sp
    blr x9
    ldr w9, [sp, #SO_DEF]
    ADR x10, v_player
    add x10, x10, x9, lsl #5
    ldr x19, [x10, #16]
    ldr w0, [sp, #SO_SKINID]
    ldr x1, [sp, #SO_SKIN]
    bl Lskin_place
    cmp x0, #0
    csel x19, x0, x19, ne
9:  mov x0, x19
    LEAVE

; Lcloak(x19 EN copy) -> x0 CK*, moved on to this tick. AvatarBob::tick, at the start of the player's tick, so with
; the position before it. Ticks nobody saw are made up for with that same position. Mob::tick_avatar_pose likewise:
; the wings and how long somebody glides. Who is new has the wings where they belong
Lcloak:
    ENTER 16
    mov x0, sp
    bl Lwing_aim
    ldr s16, [sp]
    ldr s17, [sp, #4]
    ldr s18, [sp, #8]
    ldr w9, [x19, #EN_ID]
    ldr w10, [x19, #EN_AGE]
    ADR x0, em_ck
    ADR x11, em_cktick
    ldr w12, [x11]
    add w12, w12, #1
    str w12, [x11]
    ldp d0, d1, [x19, #EN_PREV]
    ldr d2, [x19, #EN_PREV+16]
    mov x13, x0
    mov w14, #-1
    mov w15, #MAX_CK
1:  ldr w16, [x0, #CK_USED]
    cbz w16, 2f
    ldr w17, [x0, #CK_ID]
    cmp w17, w9
    b.eq 4f
2:  cmp w16, w14                    ; the one that was not needed the longest
    b.hs 3f
    mov w14, w16
    mov x13, x0
3:  add x0, x0, #CK_SIZE
    subs w15, w15, #1
    b.ne 1b
    mov x0, x13
    stp w9, w10, [x0, #CK_ID]
    stp d0, d1, [x0, #CK_NOW]
    str d2, [x0, #CK_NOW+16]
    stp d0, d1, [x0, #CK_WAS]
    str d2, [x0, #CK_WAS+16]
    str s16, [x0, #CK_WING]
    str s17, [x0, #CK_WING+4]
    str s18, [x0, #CK_WING+8]
    str s16, [x0, #CK_WINGO]
    str s17, [x0, #CK_WINGO+4]
    str s18, [x0, #CK_WINGO+8]
    str wzr, [x0, #CK_GLIDE]
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    stp d0, d1, [x0, #CK_VWAS]
    str d2, [x0, #CK_VWAS+16]
    stp d0, d1, [x0, #CK_VNOW]
    str d2, [x0, #CK_VNOW+16]
    b 9f
4:  ldr w11, [x0, #CK_AGE]
    str w10, [x0, #CK_AGE]
    subs w10, w10, w11
    b.eq 9f
    mov w11, #20
    cmp w10, w11
    csel w10, w10, w11, lo
    fmov d6, #10.0
    fmov d7, #0.25
    FK s19, 0.3
    ldr w16, [x20, #E_FLAGS]
5:
.irp i, 0, 1, 2
    ldr s3, [x0, #CK_WING+4*\i]
    str s3, [x0, #CK_WINGO+4*\i]
  .if \i == 0
    fsub s4, s16, s3
  .elseif \i == 1
    fsub s4, s17, s3
  .else
    fsub s4, s18, s3
  .endif
    fmadd s3, s4, s19, s3
    str s3, [x0, #CK_WING+4*\i]
    ldr d3, [x0, #CK_VNOW+8*\i]
    str d3, [x0, #CK_VWAS+8*\i]
    ldr d3, [x19, #EN_VEL+8*\i]
    str d3, [x0, #CK_VNOW+8*\i]
.endr
    ldr w17, [x0, #CK_GLIDE]
    tst w16, #1<<DF_C
    csinc w17, wzr, w17, eq
    str w17, [x0, #CK_GLIDE]
.irp i, 0, 1, 2
    ldr d3, [x0, #CK_NOW+8*\i]
    str d3, [x0, #CK_WAS+8*\i]
    fsub d4, d\i, d3
    fabs d5, d4
    fcmp d5, d6
    b.le 6f
    str d\i, [x0, #CK_WAS+8*\i]
    str d\i, [x0, #CK_NOW+8*\i]
    b 7f
6:  fmadd d3, d4, d7, d3
    str d3, [x0, #CK_NOW+8*\i]
7:
.endr
    subs w10, w10, #1
    b.ne 5b
9:  str w12, [x0, #CK_USED]
    LEAVE

.macro CLAMP s, lo, hi
    FK s30, \lo
    FK s31, \hi
    fmaxnm \s, \s, s30
    fminnm \s, \s, s31
.endm
; Lcape: CapeLayer over the body just drawn. render.rs cape, camera.rs AvatarBob::cape, perspective.rs
; player_cape_geometry
Lcape:
    ENTER
    ADR x9, em_wear
    ldr x23, [x9, #8]
    cbz x23, 9f
    ldr w9, [x20, #E_SHOWN]
    cbz w9, 9f
    ldr w9, [x19, #ED_D0]           ; PlayerModelPart.CAPE is hidden
    tbnz w9, #0, 9f
    mov w24, #0                     ; over a chestplate
    add x0, x19, #EN_EQUIP+4*SK_SIZE
    bl Lis_elytra
    b.eq 9f
    cbz w9, 3f
    ADR x10, em_armor+2*4
    mov w12, #N_MATS
2:  ldr w11, [x10], #16
    cmp w11, w9
    cinc w24, w24, eq
    subs w12, w12, #1
    b.ne 2b
3:  ADR x0, em_ckp
    ldr x0, [x0]
    ldr s0, [x20, #V_PART*4]
    fcvt d0, s0
    ldp d1, d2, [x0, #CK_WAS]
    ldr d3, [x0, #CK_WAS+16]
    ldp d4, d5, [x0, #CK_NOW]
    ldr d6, [x0, #CK_NOW+16]
    fsub d4, d4, d1
    fsub d5, d5, d2
    fsub d6, d6, d3
    fmadd d8, d4, d0, d1
    fmadd d9, d5, d0, d2
    fmadd d10, d6, d0, d3
    ADR x9, em_fr
    ldp d1, d2, [x9, #FR_POS]
    ldr d3, [x9, #FR_POS+16]
    fsub d8, d8, d1
    fsub d9, d9, d2
    fsub d10, d10, d3
    VLD s11, BODY
    FK s0, 0.017453292
    fmul s11, s11, s0
    MSIN s12, s11
    MCOS s13, s11
    fneg s13, s13
    fcvt d12, s12
    fcvt d13, s13
    FK s6, 100.0
    fmul d0, d8, d12                ; lean
    fmadd d0, d10, d13, d0
    fcvt s0, d0
    fmul s14, s0, s6
    bl Lglide                       ; somebody who lies in the air does not hold it up
    fmov s1, #1.0
    fsub s1, s1, s0
    fmul s14, s14, s1
    FK s6, 100.0
    CLAMP s14, 0.0, 150.0
    fmul d0, d8, d13                ; to the side
    fmsub d0, d10, d12, d0
    fcvt s0, d0
    fmul s15, s0, s6
    CLAMP s15, -20.0, 20.0
    fcvt s9, d9                     ; flap
    fmov s0, #10.0
    fmul s9, s9, s0
    CLAMP s9, -6.0, 32.0
    NOFLAG OWNSWING, 31f            ; the local player's walk (camera.rs cape); no other's is known
    ldr s0, [x19, #ED_D1]
    fadd s9, s9, s0
31: fmov s8, #0.5
    fmadd s9, s14, s8, s9
    fmov s0, #6.0
    fadd s9, s9, s0
    fmul s15, s15, s8
    FK s14, 180.0
    fsub s14, s14, s15
    ; Rx(a) Rz(b) Ry(c), a b c = s9 s15 s14: the cape hangs turned by pi, which rotateBy's first turn takes back
    FK s10, 0.017453292
    fmul s0, s9, s10
    bl ___sincosf_stret
    fmov s8, s0
    fmov s9, s1
    fmul s0, s15, s10
    bl ___sincosf_stret
    fmov s11, s0
    fmov s12, s1
    fmul s0, s14, s10
    bl ___sincosf_stret
    fmov s13, s0                    ; sa ca s8 s9, sb cb s11 s12, sc cc s13 s14
    fmov s14, s1
    ADR x25, em_capeat
    fmul s2, s11, s14               ; -r20
    fmul s3, s9, s13
    fnmsub s0, s8, s2, s3           ; sa sb cc - ca sc
    fneg s0, s0
    bl _asinf
    str s0, [x25, #4]
    fmul s0, s8, s12                ; r21, r22
    fmul s2, s8, s11
    fmul s1, s9, s14
    fmadd s1, s2, s13, s1
    bl _atan2f
    str s0, [x25]
    fmul s2, s9, s11                ; r10, r00
    fmul s0, s8, s13
    fmadd s0, s2, s14, s0
    fmul s1, s12, s14
    bl _atan2f
    str s0, [x25, #8]
    add x0, x20, #E_BASE
    bl Lmx_pop
    cbz w24, 4f
    MOVE 0, -0.053125, 0.06875
4:  ldr x26, [x20, #E_POSEFN]
    CSTR x0, "player#cape"
    mov x1, x23
    mov w2, #-1
    mov w3, #LF_CULL|LF_PLAIN
    ADR x4, Lpose_cape
    bl Lobj
    str x26, [x20, #E_POSEFN]
    add x0, x20, #E_BASE            ; the armour comes next
    bl Lmx_pop
9:  LEAVE

PFN Lpose_cape
    bl Lpose_player
    PP 9, cape
    ADR x10, em_capeat
    ldp s0, s1, [x10]
    ldr s2, [x10, #8]
    str s0, [x9, #F_XR*4]
    str s1, [x9, #F_YR*4]
    str s2, [x9, #F_ZR*4]
    PRET

; ================================================================ blocks a piston moves
; moving_pistons.rs. A block on its way is a block entity the section mesh leaves out: it is drawn here where it is
; between two ticks, lit and tinted as in the cell it comes from. When it has arrived it stays drawn until the mesh of
; its section shows it.
; MP: redstone.s
.set MP_LVL, 0
.set MP_P, 8                    ; x 26 | z 26 | y 12, each plus half its range but x
.set MP_MOVED, 16               ; u32 state, facing, extending, the piston's own head or base
.set MP_DIR, 20
.set MP_EXT, 24
.set MP_SRC, 28
.set MP_PROG, 32                ; f32 now, a tick ago
.set MP_PROGO, 36
.set MAX_PB, 256
.zerofill __DATA,__bss,em_pstfn,24,3        ; the three functions
.zerofill __DATA,__bss,em_pststate,16,2     ; blocks piston_head, sticky_piston, magma_block; state piston_head
.zerofill __DATA,__bss,em_pb,8*MAX_PB,3     ; MP_P of what moved in the last frame
.zerofill __DATA,__bss,em_npb,4,2
.text

; _entm_set_pistons(x0 _blk_piston_nth(w0) -> MP* or 0, x1 _stream_pending(w0 x, w1 y, w2 z) -> 1 while the mesh there is
; out of date or 0, x2 _bc_tint(w0 x, w1 y, w2 z, w3 TINT_*) -> rgb or 0)
FN _entm_set_pistons
    ADR x9, em_pstfn
    stp x0, x1, [x9]
    str x2, [x9, #16]
    ret

; Lmovedblock(w0 state, x1 const i32 cell[3], w2 light of all faces or -1): a block at E_MX, tinted as if it stood in
; that cell. Without w2 its faces have the light of the cell they look at. They have the fixed shades of blocks
; (mesher.rs flat_light, minecarts.rs emit_model_faces)
Lmovedblock:
    ENTER 32
    mov w22, w0
    mov x21, x1
    str w2, [sp, #20]
    ldr x24, [x20, #E_BLOCKFN]
    cbz x24, 9f
    bl _st_rec
    cbz x0, 9f
    ldr w23, [x0, #ST_FLAGS]
    tbnz w23, #11, 9f               ; SF_AIR
    ldrb w9, [x0, #ST_LIGHT]
    str w9, [sp, #12]               ; the least block light
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, em_pststate
    ldr w10, [x10, #8]
    cmp w9, w10
    cset w9, eq
    str w9, [sp, #16]               ; magma: always bright
    mov w0, w22
    ldp w1, w2, [x21]
    ldr w3, [x21, #8]
    ADR x4, em_mq
    blr x24
    mov w24, w0
    ADR x25, em_mq
    add x25, x25, #16
1:  subs w24, w24, #1
    b.lt 9f
    ldp x26, x27, [x25], #16
2:  cbz w27, 1b
    ldr w28, [sp, #20]
    tbz w28, #31, 5f
    ; which cell gives the light
    ldrb w9, [x26, #BQ_CULL]
    cmp w9, #5
    b.ls 4f
    ldrb w9, [x26, #BQ_FACE]        ; not next to a neighbour: yet its light when the quad is flat and on the edge, or
    lsr w10, w9, #1                 ; flat in a full block
    mov w12, #4                     ; bytes to the axis: y, z, x
    cmp w10, #1
    csel w11, w12, wzr, eq
    mov w12, #2
    csel w11, w12, w11, lo
    add x12, x26, #BQ_POS
    add x12, x12, x11
    ldrsh w13, [x12]
    ldrsh w14, [x12, #6]
    ldrsh w15, [x12, #12]
    ldrsh w16, [x12, #18]
    cmp w13, w14
    ccmp w13, w15, #0, eq
    ccmp w13, w16, #0, eq
    b.ne 3f
    tbnz w23, #1, 4f                ; SF_FULLCOLL
    tst w9, #1
    mov w14, #256
    csel w14, w14, wzr, ne
    b.eq 21f
    cmp w13, w14
    b.ge 4f
    b 3f
21: cmp w13, #0
    b.le 4f
3:  mov w9, #6
4:  ldp w0, w1, [x21]
    ldr w2, [x21, #8]
    ADR x10, Lpst_step
    add x10, x10, x9, lsl #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    add w0, w0, w11
    add w1, w1, w12
    add w2, w2, w13
    bl Lpst_light
    and w9, w0, #15
    ubfx w10, w0, #4, #4
    ldr w11, [sp, #12]
    cmp w9, w11
    csel w9, w9, w11, hi
    mov w12, #15
    ldr w11, [sp, #16]
    cmp w11, #0
    csel w9, w12, w9, ne
    csel w10, w12, w10, ne
    ldrb w11, [x26, #BQ_EMIT]       ; at least the light the model gives itself
    cmp w9, w11
    csel w9, w9, w11, hi
    cmp w10, w11
    csel w10, w10, w11, hi
    orr w28, w9, w10, lsl #4
5:  mov w12, #-1
    ldrb w3, [x26, #BQ_TINT]
    cbz w3, 6f
    ADR x9, em_pstfn
    ldr x9, [x9, #16]
    cbz x9, 6f
    ldp w0, w1, [x21]
    ldr w2, [x21, #8]
    blr x9
    cmn w0, #1
    mov w12, #-1
    b.eq 6f
    bl Lrgb
    mov w12, w0
6:  bl Lbqcorners
    ldrb w9, [x26, #BQ_FACE]
    ADR x10, Lpst_shade
    ldr s4, [x10, x9, lsl #2]
    ldrh w13, [x26, #BQ_TILE]
    orr w13, w13, #LAY_TILE
    mov w14, w28
    bl Lemit
    add x26, x26, #BQ_SIZE
    sub w27, w27, #1
    b 2b
9:  LEAVE
.section __TEXT,__const
.p2align 2
Lpst_shade: .float 0.49803922, 1, 0.8, 0.8, 0.6, 0.6    ; 127, 255, 204 and 153 of 255
Lpst_step: .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0, 0,0,0,0
.text
.p2align 2

; FallingBlockRenderer (entity_draw.rs falling_drawer): D0 block state. Light of the cell above its feet; not drawn in a
; cell that holds the same block
PFN Lobj_falling
.irp i, 0, 1, 2
    ldr d\i, [x19, #EN_POS+8*\i]
    fcvtms w\i, d\i
.endr
    stp w0, w1, [sp, #-16]!
    str w2, [sp, #8]
    bl _world_get_block
    ldr w9, [x19, #ED_D0]
    cmp w0, w9
    b.eq 9f
    fmov s0, #-0.5
    movi d1, #0
    fmov s2, #-0.5
    bl Lmx_move
    ldp w0, w1, [sp]
    add w1, w1, #1
    ldr w2, [sp, #8]
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w2, w0, #15
    orr w2, w2, w9, lsl #4
    ldr w0, [x19, #ED_D0]
    mov x1, sp
    bl Lmovedblock
9:  add sp, sp, #16
    PRET

; Lpst_light(w0 x, w1 y, w2 z) -> w0 sky<<4 | block. A cell that a block has just left is dark until a worker has lit it
; anew: one without any light has what its neighbours will give it
Lpst_light:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl _world_get_light
    ands w0, w0, #0xff
    b.ne 9f
    mov w22, #0                     ; block
    mov w23, #0                     ; sky
    mov w24, #0
1:  ADR x10, Lpst_step
    add x10, x10, x24, lsl #2
    ldrsb w0, [x10]
    ldrsb w1, [x10, #1]
    ldrsb w2, [x10, #2]
    add w0, w0, w19
    add w1, w1, w20
    add w2, w2, w21
    bl _world_get_light
    and w9, w0, #15
    ubfx w10, w0, #4, #4
    subs w9, w9, #1
    csel w9, wzr, w9, lo
    cmp w24, #FACE_UP               ; the sky's light comes down undimmed
    ccmp w10, #15, #0, eq
    cset w11, ne
    subs w10, w10, w11
    csel w10, wzr, w10, lo
    cmp w22, w9
    csel w22, w22, w9, hi
    cmp w23, w10
    csel w23, w23, w10, hi
    add w24, w24, #1
    cmp w24, #6
    b.lo 1b
    orr w0, w22, w23, lsl #4
9:  LEAVE

; Lpst_at(d0, d1, d2): E_MX for a corner there, without a turn
Lpst_at:
    ldr x9, [x20, #E_FP]
    ldp d3, d4, [x9, #FP_CAMX]
    ldr d5, [x9, #FP_CAMZ]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    add x9, x20, #E_MX
    stp s0, s1, [x9, #48]
    str s2, [x9, #56]
    ret

; _entm_build_pistons(x0 FP*, x1 EV *buf, w2 quads that fit, x3 LVL* of the camera, s0 partial tick) -> w0 quads: all that
; pistons move there. Call it every frame, also when nothing moves
.set PB_CELL, 0                     ; i32[3] where it goes, and where it comes from
.set PB_FROM, 16
.set PB_LVL, 32
.set PB_NEW, 48                     ; u64[MAX_PB]
FN _entm_build_pistons
    ENTER (PB_NEW+8*MAX_PB)
    ADR x20, em
    ldr w9, [x20, #E_READY]
    cbz w9, 8f
    ADR x9, em_pstfn
    ldr x9, [x9]
    cbz x9, 8f
    str x3, [sp, #PB_LVL]
    fmov s1, #1.0
    fminnm s8, s0, s1
    fmov s0, s8
    mov x4, #0
    ldp d16, d17, [x0, #FP_CAMX]
    ldr d18, [x0, #FP_CAMZ]
    mov x3, #0
    bl Lbegin
    mov w21, #0                     ; which
    mov w22, #0                     ; in PB_NEW
1:  ADR x9, em_pstfn
    ldr x9, [x9]
    mov w0, w21
    blr x9
    cbz x0, 5f
    add w21, w21, #1
    mov x19, x0
    ldr x9, [x19, #MP_LVL]
    ldr x10, [sp, #PB_LVL]
    cmp x9, x10
    b.ne 1b
    ldr x0, [x19, #MP_P]
    cmp w22, #MAX_PB
    b.hs 2f
    add x9, sp, #PB_NEW
    str x0, [x9, x22, lsl #3]
    add w22, w22, #1
2:  mov x1, sp
    bl Lpst_cell
    ; how far: offset() of piston_shape.rs
    ldp s0, s1, [x19, #MP_PROG]
    fsub s0, s0, s1
    fmadd s9, s0, s8, s1            ; s9 progress
    fmov s1, #1.0
    fsub s13, s9, s1                ; extending: that much short of its cell, along its direction
    ldp w24, w25, [x19, #MP_DIR]    ; w24 facing, w25 extending
    ldr w26, [x19, #MP_MOVED]
    ADR x9, Lpst_step
    add x9, x9, x24, lsl #2
    cmp w25, #0
    fneg s1, s13
    fcsel s13, s13, s1, ne
    cset w10, eq                    ; it comes from the cell against its movement
    lsl w10, w10, #1
    sub w10, w10, #1                ; 1 going back, -1 extending: from = to + that * facing
.irp i, 0, 1, 2
    ldrsb w11, [x9, #\i]
    ldr w12, [sp, #PB_CELL+4*\i]
    madd w13, w11, w10, w12
    str w13, [sp, #PB_FROM+4*\i]
    scvtf s1, w11
    fmul s1, s1, s13
    fcvt d1, s1
    scvtf d2, w12
    fadd d1\i, d1, d2
.endr
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    bl Lpst_at
    ; what: moving_piston_blocks
    mov w0, w26
    bl _st_rec
    cbz x0, 1b
    ldrh w23, [x0, #ST_BLOCK]
    ldr w9, [x0, #ST_FLAGS]
    tbnz w9, #11, 1b                ; SF_AIR
    fmov s1, #0.5
    fcmp s9, s1
    cset w27, ls                    ; <= 0.5
    cset w28, ge                    ; >= 0.5
    ADR x9, em_pststate
    ldr w9, [x9]
    cmp w23, w9
    b.ne 3f
    mov w0, w26                     ; a head on its way out: short in the first half
    mov w1, w27
    bl Lpst_short
    add x1, sp, #PB_FROM
    mov w2, #-1
    bl Lmovedblock
    b 1b
3:  ldr w9, [x19, #MP_SRC]
    cmp w9, #0
    ccmp w25, #0, #0, ne
    b.eq 4f
    mov w0, w26
    add x1, sp, #PB_FROM
    mov w2, #-1
    bl Lmovedblock
    b 1b
4:  mov w0, w26                     ; a piston going back: its head moves, its base stands
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 1b
    mov x2, x0
    ADR x9, em_pststate
    ldr w0, [x9, #12]
    CSTR x1, "facing"
    bl _st_with
    ADR x9, em_pststate
    ldr w9, [x9, #4]
    CSTR x2, "normal"
    CSTR x3, "sticky"
    cmp w23, w9
    csel x2, x3, x2, eq
    CSTR x1, "type"
    bl _st_with
    mov w1, w28
    bl Lpst_short
    add x1, sp, #PB_FROM
    mov w2, #-1
    bl Lmovedblock
.irp i, 0, 1, 2
    ldr w9, [sp, #PB_CELL+4*\i]
    scvtf d\i, w9
.endr
    bl Lpst_at
    mov w0, w26
    CSTR x1, "extended"
    CSTR x2, "true"
    bl _st_with
    mov x1, sp
    mov w2, #-1
    bl Lmovedblock
    b 1b
    ; What has arrived since: the block that stands there now, as long as the mesh does not have it
5:  mov w21, #0
    mov w24, w22                    ; those that move
6:  ADR x9, em_npb
    ldr w9, [x9]
    cmp w21, w9
    b.hs 7f
    ADR x9, em_pb
    ldr x23, [x9, x21, lsl #3]
    add w21, w21, #1
    add x10, sp, #PB_NEW
    mov w9, w24
61: cbz w9, 62f
    sub w9, w9, #1
    ldr x11, [x10, x9, lsl #3]
    cmp x11, x23
    b.eq 6b
    b 61b
62: mov x0, x23
    mov x1, sp
    bl Lpst_cell
    ADR x9, em_pstfn
    ldr x9, [x9, #8]
    cbz x9, 6b
    ldp w0, w1, [sp, #PB_CELL]
    ldr w2, [sp, #PB_CELL+8]
    blr x9
    cbz w0, 6b
    cmp w22, #MAX_PB
    b.hs 6b
    add x9, sp, #PB_NEW
    str x23, [x9, x22, lsl #3]
    add w22, w22, #1
    ldp w0, w1, [sp, #PB_CELL]
    ldr w2, [sp, #PB_CELL+8]
    bl _world_get_block
    mov w26, w0
.irp i, 0, 1, 2
    ldr w9, [sp, #PB_CELL+4*\i]
    scvtf d\i, w9
.endr
    bl Lpst_at
    mov w0, w26
    mov x1, sp
    mov w2, #-1
    bl Lmovedblock
    b 6b
7:  ADR x9, em_npb
    str w22, [x9]
    ADR x0, em_pb
    add x1, sp, #PB_NEW
    lsl x2, x22, #3
    bl _memcpy
    ldr w0, [x20, #E_COUNT]
    LEAVE
8:  mov w0, #0
    LEAVE
; Lpst_cell(x0 MP_P, x1 i32 out[3]). Leaf
Lpst_cell:
    asr x9, x0, #38
    and w10, w0, #0xfff
    sub w10, w10, #2048
    ubfx x11, x0, #12, #26
    mov w12, #0x2000000
    sub w11, w11, w12
    stp w9, w10, [x1]
    str w11, [x1, #8]
    ret
; Lpst_short(w0 piston_head state, w1 short) -> w0
Lpst_short:
    CSTR x2, "false"
    CSTR x9, "true"
    cmp w1, #0
    csel x2, x9, x2, ne
    CSTR x1, "short"
    b _st_with
; Lpst_init: ids by name
Lpst_init:
    ENTER
    ADR x21, em_pststate
.irp n, 0, 1, 2
  .if \n == 0
    CSTR x0, "minecraft:piston_head"
  .elseif \n == 1
    CSTR x0, "minecraft:sticky_piston"
  .else
    CSTR x0, "minecraft:magma_block"
  .endif
    bl _blk_find
    str w0, [x21, #4*\n]
.endr
    CSTR x0, "minecraft:piston_head"
    bl _st_find
    str w0, [x21, #12]
    ADR x9, em_npb
    str wzr, [x9]
    LEAVE

; ---------------------------------------------------------------- glowing entities and mirror images
; The outline of what glows: horizon-client/src/game/entities/glowing.rs mark_outline, entity_outline. The renderer
; draws em_glow as silhouettes, takes their edge and blurs it (gfx.s, world.metal; build/patches/outline.patch).

.set GLOW_CAP, 4096                 ; quads; what is over has no outline
.zerofill __DATA,__bss,em_glow,GLOW_CAP*128,4
.zerofill __DATA,__bss,em_gl,48,3

; _entm_set_glow(fn or 0): fn(const EN*) -> w0 0xRRGGBB, the colour it glows in, or -1. Asked for every entity that is
; drawn between _entm_frame and _entm_frame_end
FN _entm_set_glow
    ADR x9, em_gl
    str x0, [x9, #GL_FN]
    ret

; Lglow_ask: does this entity glow? Its quads begin here. x20 = em
Lglow_ask:
    ENTER
    ADR x21, em_gl
    str wzr, [x21, #GL_ON]
    ldr x9, [x20, #E_OUT]
    str x9, [x21, #GL_OUT]
    ADR x9, em_fr
    ldr w9, [x9, #FR_ON]
    ldr x10, [x21, #GL_FN]
    cbz w9, 9f
    cbz x10, 9f
    ADR x9, em_src
    ldr x0, [x9]
    blr x10
    tbnz w0, #31, 9f
    rev w0, w0                      ; render.rs abgr: red lowest
    lsr w0, w0, #8
    orr w0, w0, #0xff000000
    mov w9, #1
    str w9, [x21, #GL_ON]
    str w0, [x21, #GL_COLOR]
9:  LEAVE

; Lglow_body, Lglow_body_end(w0 E_LEFT as it was): around the body of an invisible entity. Its quads go into the
; outline when it glows (render.rs render_outline_body), else nowhere
Lglow_body:
    ADR x9, em_gl
    ldr w10, [x9, #GL_ON]
    cbz w10, 1f
    ldr w11, [x9, #GL_N]
    mov w10, #GLOW_CAP
    sub w10, w10, w11
    ADR x9, em_glow
    add x9, x9, x11, lsl #7
    b Ltarget
1:  str wzr, [x20, #E_LEFT]
    ret
Lglow_body_end:
    ENTER
    ADR x21, em_gl
    ldr w9, [x21, #GL_ON]
    cbnz w9, 1f
    str w0, [x20, #E_LEFT]
    b 9f
1:  bl Luntarget
    bl Lglow_paint
9:  LEAVE

; Lglow_mark: what this entity has drawn goes into the outline as well. x20 = em
Lglow_mark:
    ENTER
    ADR x21, em_gl
    ldr w9, [x21, #GL_ON]
    cbz w9, 9f
    ldr x1, [x21, #GL_OUT]
    ldr x22, [x20, #E_OUT]
    sub x22, x22, x1
    lsr x22, x22, #7
    ldr w9, [x21, #GL_N]
    mov w10, #GLOW_CAP
    sub w10, w10, w9
    cmp w22, w10
    csel w22, w22, w10, lo
    ADR x0, em_glow
    add x0, x0, x9, lsl #7
    lsl x2, x22, #7
    bl _memcpy
    mov w0, w22
    bl Lglow_paint
9:  LEAVE

; Lglow_paint(w0 quads): these after the first GL_N are in, in the entity's colour. x21 = em_gl
Lglow_paint:
    ldr w9, [x21, #GL_N]
    ADR x10, em_glow
    add x10, x10, x9, lsl #7
    add w9, w9, w0
    str w9, [x21, #GL_N]
    ldr w11, [x21, #GL_COLOR]
1:  cbz w0, 2f
    str w11, [x10, #EV_COLOR]
    str w11, [x10, #EV_SIZE+EV_COLOR]
    str w11, [x10, #2*EV_SIZE+EV_COLOR]
    str w11, [x10, #3*EV_SIZE+EV_COLOR]
    add x10, x10, #4*EV_SIZE
    sub w0, w0, #1
    b 1b
2:  ret

; The four images of an invisible illusioner: horizon-client/src/mobs/illusioner.rs step, offsets, wobble and
; mobs/render.rs render_with_hidden. Horizon steps them in the mob's tick; here the first frame of a tick does it.

; IL: the images of one illusioner
.set IM_EN, 0                       ; const EN*, 0 = free
.set IM_ID, 8                       ; i32 EN_ID
.set IM_AGE, 12                     ; i32 the last tick it was stepped in
.set IM_TICKS, 16                   ; i32 of the move that are left
.set IM_USED, 20                    ; u32 frame it was last drawn in
.set IM_OLD, 24                     ; f64[4][3]
.set IM_NEW, 120                    ; f64[4][3]
.set IM_SIZE, 216
.set IM_N, 16
.zerofill __DATA,__bss,em_im,IM_SIZE*IM_N,3
.zerofill __DATA,__bss,em_imrng,16,3
.zerofill __DATA,__bss,em_mirror,4,2    ; an image is being drawn: it shows although the entity does not

; _entm_set_puff(fn or 0): fn(const EN*) when the images of an illusioner jump: sixteen clouds and the sound
; (illusioner.rs client_tick)
FN _entm_set_puff
    ADR x9, em_gl
    str x0, [x9, #GL_PUFF]
    ret

; Lmirrors -> w0 1 when it was an invisible illusioner and its images are drawn. x19 = EN copy, x20 = em, x23 = SP*
Lmirrors:
    ENTER 80
    mov w0, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    b.eq 9f
    ldr x9, [x23, #SP_POSE]
    ADR x10, Lpose_illusioner
    cmp x9, x10
    b.ne 9f
    bl Limages
    mov x24, x0
    add x9, x20, #E_MX
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [sp]
    stp q2, q3, [sp, #32]
    fmov d8, #1.0                   ; share of the new places
    movi d9, #0                     ; and of the old ones
    ldr w9, [x24, #IM_TICKS]
    cmp w9, #0
    b.le 1f
    scvtf s0, w9
    VLD s1, PART
    fsub s0, s0, s1
    fcvt d0, s0
    fmov d1, #3.0
    fdiv d0, d0, d1
    fmov d1, #0.25
    bl _pow
    fmov d9, d0
1:  fsub d8, d8, d9
    ldr w9, [x19, #EN_AGE]
    scvtf s10, w9
    VLD s0, PART
    fadd s10, s10, s0
    ADR x9, em_mirror
    mov w10, #1
    str w10, [x9]
    mov w25, #0
2:  ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    add x9, x20, #E_MX
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    mov w9, #24
    umaddl x26, w25, w9, x24
    mov w27, #0
3:  ADR x9, im_speed
    ldr s1, [x9, w27, uxtw #2]
    scvtf s0, w25
    fmadd s0, s10, s1, s0
    bl _cosf
    fcvt d0, s0
    ADR x9, im_width
    ldr d1, [x9, w27, uxtw #3]
    fmul d0, d0, d1
    add x9, x26, w27, uxtw #3
    ldr d1, [x9, #IM_NEW]
    ldr d2, [x9, #IM_OLD]
    fmadd d0, d1, d8, d0
    fmadd d0, d2, d9, d0
    fcvt s0, d0
    add x9, x20, #E_MX+48
    ldr s1, [x9, w27, uxtw #2]
    fadd s0, s0, s1
    str s0, [x9, w27, uxtw #2]
    add w27, w27, #1
    cmp w27, #3
    b.lo 3b
    ldr x23, [x20, #E_SP]
    bl Lliving
    add w25, w25, #1
    cmp w25, #4
    b.lo 2b
    ADR x9, em_mirror
    str wzr, [x9]
    ldp q0, q1, [sp]                ; name and beam are where it really is
    ldp q2, q3, [sp, #32]
    add x9, x20, #E_MX
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    mov w0, #1
9:  LEAVE
.section __TEXT,__const
.p2align 3
im_width: .double 0.025, 0.0125, 0.025
im_speed: .float 0.5, 0.75, 0.7
.text

; Limages -> x0 IM* of this illusioner, stepped to its tick. x19 = EN copy
Limages:
    ENTER
    ADR x9, em_src
    ldr x21, [x9]
    ldr w22, [x19, #EN_ID]
    ldr w23, [x19, #EN_AGE]
    ADR x9, em_slframe
    ldr w24, [x9]
    ADR x25, em_im
    mov x26, x25                    ; the one that was not drawn for longest
    mov w27, #IM_N
    mov w28, #0
1:  ldr x9, [x25, #IM_EN]
    ldr w10, [x25, #IM_ID]
    ldr w11, [x25, #IM_AGE]
    cmp x9, x21
    ccmp w10, w22, #0, eq
    ccmp w11, w23, #0, eq
    b.le 4f                         ; the same, and it has not become younger
2:  ldr w11, [x25, #IM_USED]
    sub w11, w24, w11
    cbnz x9, 21f
    mov w11, #-1
21: cmp w11, w28
    csel x26, x25, x26, hi
    csel w28, w11, w28, hi
    add x25, x25, #IM_SIZE
    subs w27, w27, #1
    b.ne 1b
    mov x0, x26                     ; a new one: all images where it stands
    mov x1, #IM_SIZE
    bl _bzero
    mov x25, x26
    str x21, [x25, #IM_EN]
    sub w9, w23, #1
    stp w22, w9, [x25, #IM_ID]
    b 4f
4:  str w24, [x25, #IM_USED]
    ldr w9, [x25, #IM_AGE]
    subs w26, w23, w9               ; ticks since then
    b.eq 9f
    str w23, [x25, #IM_AGE]
    ldr w10, [x25, #IM_TICKS]
    subs w10, w10, w26
    csel w10, w10, wzr, gt
    str w10, [x25, #IM_TICKS]
    ldr w11, [x19, #EN_HURTTIME]
    mov w12, #1200
    sdiv w13, w23, w12              ; once a minute, also when that tick was not drawn
    sdiv w14, w9, w12
    cmp w13, w14
    b.ne 5f
    cmp w11, #1
    b.eq 5f
    cmp w11, #9
    b.ne 9f
    bl Limages_old
    add x0, x25, #IM_NEW
    mov x1, #96
    bl _bzero
    b 9f
5:  bl Limages_old
    ADR x27, em_imrng
    ldr x9, [x27]
    cbnz x9, 6f
    mov x0, x27
    mov x1, #4711
    bl _xr_seed
6:  add x26, x25, #IM_NEW
    mov w28, #4
7:  mov x0, x27
    mov w1, #13
    bl _xr_bound
    sub w0, w0, #6
    fmov d1, #0.5
    scvtf d0, w0
    fmul d0, d0, d1
    str d0, [x26]
    mov x0, x27
    mov w1, #6
    bl _xr_bound
    subs w0, w0, #4
    csel w0, w0, wzr, gt
    scvtf d0, w0
    str d0, [x26, #8]
    mov x0, x27
    mov w1, #13
    bl _xr_bound
    sub w0, w0, #6
    fmov d1, #0.5
    scvtf d0, w0
    fmul d0, d0, d1
    str d0, [x26, #16]
    add x26, x26, #24
    subs w28, w28, #1
    b.ne 7b
    ADR x9, em_gl
    ldr x9, [x9, #GL_PUFF]
    cbz x9, 9f
    mov x0, x21
    blr x9
9:  mov x0, x25
    LEAVE
; the images leave the places they have now. x25 = IM*
Limages_old:
    mov w9, #3
    str w9, [x25, #IM_TICKS]
    add x9, x25, #IM_NEW
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x9, #64]
    stur q0, [x25, #IM_OLD]
    stur q1, [x25, #IM_OLD+16]
    stur q2, [x25, #IM_OLD+32]
    stur q3, [x25, #IM_OLD+48]
    stur q4, [x25, #IM_OLD+64]
    stur q5, [x25, #IM_OLD+80]
    ret
; ================================================================ the shell of charged creepers and weak withers
; mobs/render.rs energy_swirl and entity.wgsl fs_energy_swirl: the shell's picture moves along and is added to what is
; there. The quads go to FP_SWIRL (build/patches/swirl.patch); EV_COLOR says how far the picture has moved
.set SWIRL_CAP, 2048                ; quads: 36 a creeper
.zerofill __DATA,__bss,em_swirl,SWIRL_CAP*128,4
.zerofill __DATA,__bss,em_nswirl,4,2

; Lswirl(x0 model, x1 texture, s0 how far to the side): x20 = em. Up it goes by a hundredth a tick. Only in a frame of
; the world; elsewhere, and without FP_SWIRL, a still, half transparent shell
Lswirl:
    ENTER 32
    stp x0, x1, [sp]
    mov w2, #0x00FFFFFF
    orr w2, w2, #0x80000000
    mov w3, #LF_BRIGHT                  ; both sides of it, on an invisible body too
.ifdef FP_SWIRL
    ADR x9, em_fr
    ldr w9, [x9, #FR_ON]
    cbz w9, 5f
    ldr s1, [x20, #V_AGE*4]
    FK s2, 0.01
    fmul s1, s1, s2
    frintm s2, s0
    fsub s0, s0, s2
    frintm s2, s1
    fsub s1, s1, s2
    fcvtzu w9, s0, #16
    fcvtzu w10, s1, #16
    and w23, w9, #0xffff
    bfi w23, w10, #16, #16
    ldr x9, [x20, #E_OUT]
    ldr x10, [x20, #E_LEFT]         ; and E_COUNT
    stp x9, x10, [sp, #16]
    ADR x21, em_nswirl
    ldr w22, [x21]
    ADR x9, em_swirl
    add x9, x9, x22, lsl #7
    mov w10, #SWIRL_CAP
    sub w10, w10, w22
    str x9, [x20, #E_OUT]
    str w10, [x20, #E_LEFT]
    str wzr, [x20, #E_COUNT]
    ADR x24, em_glint               ; the shader wants to know where the picture lies
    mov w9, #LAY_GLINT
    str w9, [x24]
    mov w2, w23
    ldp x0, x1, [sp]
    bl Llayer
    str wzr, [x24]
    ldr w9, [x20, #E_COUNT]
    add w22, w22, w9
    str w22, [x21]
    ldp x9, x10, [sp, #16]
    str x9, [x20, #E_OUT]
    str x10, [x20, #E_LEFT]
    b 9f
5:
.endif
    ldp x0, x1, [sp]
    bl Llayer
9:  LEAVE

; ================================================================ no water inside a boat
; game/entities/boats/mod.rs (BoatRenderer.submitTypeAdditions, boat_status) and horizon-client-render/src/gfx.rs
; water_mask_pipeline: the hull's opening is drawn into the depth alone, before the water, which then is not drawn
; behind it. The quads go to FP_MASK (build/patches/mask.patch).
.set MASK_CAP, 512                  ; quads: 6 a boat
.zerofill __DATA,__bss,em_mask,MASK_CAP*128,4
.zerofill __DATA,__bss,em_nmask,4,2

; Lpatch: x19 = EN copy, x20 = em, E_MX the boat's. Only in a frame of the world
Lpatch:
    ENTER 16
    ADR x9, em_fr
    ldr w9, [x9, #FR_ON]
    cbz w9, 9f
    bl Lboat_under
    cbnz w0, 9f
    ldr x9, [x20, #E_OUT]
    ldr x10, [x20, #E_LEFT]         ; and E_COUNT
    stp x9, x10, [sp]
    ADR x21, em_nmask
    ldr w22, [x21]
    ADR x9, em_mask
    add x9, x9, x22, lsl #7
    mov w10, #MASK_CAP
    sub w10, w10, w22
    str x9, [x20, #E_OUT]
    str w10, [x20, #E_LEFT]
    str wzr, [x20, #E_COUNT]
    bl Lrow                         ; its picture is never seen
    CSTR x0, "boat#water_patch"
    mov w2, #-1
    mov w3, #LF_PLAIN
    mov x4, #0
    bl Lobj
    ldr w9, [x20, #E_COUNT]
    add w22, w22, w9
    str w22, [x21]
    ldp x9, x10, [sp]
    str x9, [x20, #E_OUT]
    str x10, [x20, #E_LEFT]
9:  LEAVE

; Lboat_under(x19 EN) -> w0 1 when water stands over the top of its box (AbstractBoat.isUnderwater)
Lboat_under:
    ENTER
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]    ; and EN_HEIGHT
    fmov s5, #0.5
    fmul s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    fsub d5, d0, d3
    fadd d6, d0, d3
    fcvtms w21, d5
    fcvtps w22, d6
    fsub d5, d2, d3
    fadd d6, d2, d3
    fcvtms w23, d5
    fcvtps w24, d6
    fadd d8, d1, d4                 ; the top
    MOV64 x9, 0x3F50624DD2F1A9FC    ; 0.001
    fmov d5, x9
    fcvtms w25, d8
    fadd d8, d8, d5
    fcvtps w26, d8
1:  cmp w21, w22
    b.ge 8f
    mov w27, w25
2:  cmp w27, w26
    b.ge 5f
    mov w28, w23
3:  cmp w28, w24
    b.ge 4f
    mov w0, w21
    mov w1, w27
    mov w2, w28
    bl _world_get_block
    cbz w0, 35f
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1
    b.ne 35f
    ldrb w9, [x0, #ST_FLEVEL]
    and w9, w9, #15
    ucvtf s9, w9
    fmov s0, #9.0
    fdiv s9, s9, s0
    mov w0, w21
    add w1, w27, #1
    mov w2, w28
    bl _world_get_block             ; full under more water
    cbz w0, 31f
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    fmov s0, #1.0
    cmp w9, #1
    fcsel s9, s0, s9, eq
31: scvtf s0, w27
    fadd s0, s0, s9
    fcvt d0, s0
    fcmp d8, d0
    b.mi 7f
35: add w28, w28, #1
    b 3b
4:  add w27, w27, #1
    b 2b
5:  add w21, w21, #1
    b 1b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ filled maps
.include "mapdraw.inc"

; ================================================================ another resource pack
; _entm_reload(): forgets every picture and all that came from _model_*. Main thread, between two frames, after
; _model_init has read the new pack. The mobs and what moves on them stay; the next frames read what they need, and
; the skins of players get their places again. Pictures that wait for the GPU are dropped
FN _entm_reload
    ENTER
    ADR x20, em
    ldr w21, [x20, #E_NUP]
    ADR x22, em_up
1:  cbz w21, 2f
    ldr x0, [x22, #UP_PIX]
    bl _free
    str xzr, [x22, #UP_PIX]
    add x22, x22, #UP_SIZE
    sub w21, w21, #1
    b 1b
2:  str wzr, [x20, #E_NUP]
    str wzr, [x20, #E_NPAGES]
.macro ZERO name, bytes
    ADR x0, \name
    MOV32 x1, (\bytes)
    bl _bzero
.endm
    ZERO em_cache, CACHE_N*16
    ZERO em_tex, MAX_TEX*XR_SIZE
    ZERO em_ntex, 8
    ZERO em_cells, MAX_PAGES*PAGE_CELLS*4
    ZERO em_used, 4
    ZERO em_glok, 4
    ZERO em_sl, MAX_SL*SL_SIZE
    ZERO em_slnew, 4
    ZERO em_wear, 16
    ZERO em_fire, 8                 ; tiles
    ZERO em_fire1, 4
    ZERO em_grass, 4
    ZERO em_fm, 4*FM_SIZE           ; the frames' models are read here
    LEAVE


; ================================================================ elytra wings and gliding
.zerofill __DATA,__bss,em_wingat,16,3       ; f32 y of the wings, turns about x, y, z of the left one
.text
; Lis_elytra(x0 SK*) -> Z set: an elytra. Keeps nothing but x19-x28
Lis_elytra:
    ldr w9, [x0, #SK_ITEM]
    ldr w10, [x0, #SK_COUNT]
    cmp w10, #0
    csel w9, w9, wzr, gt
    cbz w9, 2f
    ADR x10, em_elytra
    ldr w11, [x10]
    cbnz w11, 1f
    stp x29, x30, [sp, #-32]!
    str x9, [sp, #16]
    CSTR x0, "minecraft:elytra"
    bl _item_find
    mov w11, w0
    ADR x10, em_elytra
    str w11, [x10]
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
1:  cmp w9, w11
    ret
2:  cmp w9, #1                      ; not equal
    ret

; Lwing_aim(x19 EN copy, x20 em, x0 f32 out[3]): what the wings of a player turn towards. mobs.rs ElytraAnimation::tick
Lwing_aim:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    ADR x9, c_wings
    ldr w10, [x20, #E_FLAGS]
    tbz w10, #DF_C, 3f
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmov s16, #1.0
    fcmp d1, #0.0
    b.pl 2f
    fmul d3, d0, d0
    fmadd d3, d1, d1, d3
    fmadd d3, d2, d2, d3
    fsqrt d3, d3
    fcmp d3, #0.0
    b.le 2f
    fneg d1, d1
    fdiv d0, d1, d3
    fmov d1, #1.5
    bl _pow
    fcvt s0, d0
    fmov s1, #1.0
    fsub s16, s1, s0
2:  ADR x9, c_wings
    ldr s0, [x9]
    ldr s1, [x9, #8]
    ldp s2, s3, [x9, #24]           ; how much further when level
    fmadd s0, s2, s16, s0
    fmadd s1, s3, s16, s1
    ldr x0, [sp, #16]
    str s0, [x0]
    str wzr, [x0, #4]
    str s1, [x0, #8]
    ldp x29, x30, [sp], #32
    ret
3:  ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_SNEAK
    add x10, x9, #12
    csel x9, x10, x9, ne
    ldr x10, [x9]
    ldr w11, [x9, #8]
    ldr x0, [sp, #16]
    str x10, [x0]
    str w11, [x0, #8]
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
.p2align 3
c_wings:
    .float 0.2617993878, 0, -0.2617993878           ; resting: pi / 12
    .float 0.6981317008, 0.08726646, -0.7853981634  ; crouching: 2 pi / 9, -pi / 4
    .float 0.0872664626, -1.308996939               ; gliding: pi / 9 - pi / 12, pi / 12 - pi / 2
.text

; Lglide() -> s0 how far somebody lies in the air, 0..1. mobs/render.rs, Avatar.fallFlyingScale. Keeps x19-x28
Lglide:
    movi d0, #0
    ldr w9, [x20, #E_FLAGS]
    tbz w9, #DF_C, 1f
    ADR x9, em_ckp
    ldr x9, [x9]
    cbz x9, 1f
    ldr w9, [x9, #CK_GLIDE]
    scvtf s0, w9
    VLD s1, PART
    fadd s0, s0, s1
    fmul s0, s0, s0
    MOV32 w9, 0x42C80000            ; 100
    fmov s1, w9
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
1:  ret

; Lrot_glide: AvatarRenderer.setupRotations for one who glides: along the look, rolled into the turn
PFN Lrot_glide
    bl Lglide
    VLD s8, XD
    MOV32 w9, 0xC2B40000            ; -90
    fmov s1, w9
    fsub s1, s1, s8
    fmul s0, s0, s1
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #DF_SPIN, 1f           ; the spin has laid it down
    bl Lmx_rx_d
1:  ldr s0, [x19, #EN_PHEADYAW]
    ldr s1, [x19, #EN_HEADYAW]
    bl Lrot_lerp
    FK s10, 0.017453292
    fmul s9, s0, s10
    fmul s8, s8, s10
    MSIN s11, s9
    MCOS s12, s9
    MCOS s13, s8
    fnmul s11, s11, s13             ; the look, flat
    fmul s12, s12, s13
    ADR x9, em_ckp
    ldr x9, [x9]
    cbz x9, 9f
    VLD s0, PART
    fcvt d0, s0
    ldr d1, [x9, #CK_VWAS]
    ldr d2, [x9, #CK_VWAS+16]
    ldr d3, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+16]
    fsub d3, d3, d1
    fsub d4, d4, d2
    fmadd d8, d3, d0, d1            ; the way
    fmadd d9, d4, d0, d2
    fmul s0, s11, s11
    fmadd s0, s12, s12, s0
    fcvt d3, s0
    fmul d4, d8, d8
    fmadd d4, d9, d9, d4
    FK s5, 1.0e-5
    fcvt d5, s5
    fcmp d4, d5
    b.le 9f
    fcmp d3, d5
    b.le 9f
    fcvt d11, s11
    fcvt d12, s12
    fmul d0, d8, d11
    fmadd d0, d9, d12, d0
    fmul d3, d3, d4
    fsqrt d3, d3
    fdiv d0, d0, d3
    fabs d0, d0
    fmov d1, #1.0
    fmin d0, d0, d1
    fmul d10, d8, d12
    fmsub d10, d9, d11, d10         ; its sign is the roll's
    bl _acos
    fmov x9, d10
    fneg d1, d0
    cmp x9, #0
    fcsel d0, d1, d0, lt
    fcvt s0, d0
    bl Lmx_ry
9:  PRET

; Lfly_in/out: the walk of one who glides gets slower the faster it goes, and the head looks up (anim.rs humanoid)
Lfly_in:
    VLD s0, SPD
    VLD s1, XR
    ADR x9, em_flysave
    stp s0, s1, [x9]
    ldp d2, d3, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+16]
    fmul d2, d2, d2
    fmadd d2, d3, d3, d2
    fmadd d2, d4, d4, d2
    fcvt s2, d2
    FK s3, 0.2
    fdiv s2, s2, s3
    fmul s3, s2, s2
    fmul s2, s3, s2
    fmov s3, #1.0
    fmax s2, s2, s3
    fdiv s0, s0, s2
    VST s0, SPD
    FK s1, -0.7853982
    VST s1, XR
    ret
Lfly_out:
    ADR x9, em_flysave
    ldp s0, s1, [x9]
    VST s0, SPD
    VST s1, XR
    ret
.zerofill __DATA,__bss,em_flysave,8,3

; Lwings: WingsLayer over the body just drawn. game/interface/perspective.rs worn_wings_geometry, wings_geometry
Lwings:
    ENTER 16
    add x0, x19, #EN_EQUIP+4*SK_SIZE
    bl Lis_elytra
    b.ne 9f
    ADR x24, em_wingat
    str wzr, [x24]
    ADR x9, c_wings
    ldr x10, [x9]
    ldr w11, [x9, #8]
    stur x10, [x24, #4]
    str w11, [x24, #12]
    CSTR x25, "equipment/wings/elytra"
    ldr x9, [x20, #E_SP]
    ldr w9, [x9, #SP_FLAGS]
    tbz w9, #5, 2f                  ; SF1_PLAYER: mobs neither glide nor crouch
    ADR x9, em_ckp
    ldr x9, [x9]
    cbz x9, 1f
    VLD s3, PART
.irp i, 0, 1, 2
    ldr s0, [x9, #CK_WINGO+4*\i]
    ldr s1, [x9, #CK_WING+4*\i]
    fsub s1, s1, s0
    fmadd s0, s1, s3, s0
    str s0, [x24, #4+4*\i]
.endr
1:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SNEAK
    fmov s0, #3.0
    movi d1, #0
    fcsel s0, s0, s1, ne
    str s0, [x24]
    ldr w9, [x19, #ED_D0]           ; a cape that shows gives its colours to the wings
    tbnz w9, #0, 2f
    ADR x9, em_wear
    ldr x9, [x9, #8]
    cmp x9, #0
    csel x25, x9, x25, ne
2:  add x0, x19, #EN_EQUIP+4*SK_SIZE
    bl Lfoil
    cmp w0, #0
    mov w9, #LAY_GLINT_WORN
    csel w9, w9, wzr, ne
    ADR x10, em_glint
    str w9, [x10]
    add x0, x20, #E_BASE
    bl Lmx_pop
    MOVE 0, 0, 0.125
    ldr x26, [x20, #E_POSEFN]
    CSTR x0, "elytra#main"
    CSTR x1, "elytra_baby#main"
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    csel x0, x1, x0, ne
    mov x1, x25
    mov w2, #-1
    mov w3, #LF_WORN
    ADR x4, Lpose_wings
    bl Lobj
    str x26, [x20, #E_POSEFN]
    ADR x10, em_glint
    str wzr, [x10]
    add x0, x20, #E_BASE
    bl Lmx_pop
9:  LEAVE

PFN Lpose_wings
    ADR x10, em_wingat
    ldp s0, s1, [x10]
    ldp s2, s3, [x10, #8]
    PP 9, left_wing
    str s0, [x9, #F_Y*4]
    str s1, [x9, #F_XR*4]
    str s2, [x9, #F_YR*4]
    str s3, [x9, #F_ZR*4]
    fneg s2, s2
    fneg s3, s3
    PP 9, right_wing
    str s0, [x9, #F_Y*4]
    str s1, [x9, #F_XR*4]
    str s2, [x9, #F_YR*4]
    str s3, [x9, #F_ZR*4]
    PRET

; ================================================================ Riptide's spin
; Lspin_turn: mobs/render.rs base_transform_at: along the look, 75 degrees a tick about itself
PFN Lspin_turn
    MOV32 w9, 0xC2B40000            ; -90
    fmov s0, w9
    VLD s1, XD
    fsub s0, s0, s1
    bl Lmx_rx_d
    VLD s0, AGE
    MOV32 w9, 0xC2960000            ; -75
    fmov s1, w9
    fmul s0, s0, s1
    bl Lmx_ry_d
    PRET
; Lspin_boxes: SpinAttackEffectLayer over the body just drawn. game/interface/perspective.rs spin_attack_geometry
Lspin_boxes:
    ldr w9, [x20, #E_FLAGS]
    tbnz w9, #DF_SPIN, 1f
    ret
1:  ENTER
    add x0, x20, #E_BASE
    bl Lmx_pop
    ldr x26, [x20, #E_POSEFN]
    CSTR x0, "spin_attack#main"
    CSTR x1, "trident/trident_riptide"
    mov w2, #-1
    mov w3, #LF_PLAIN|LF_ALWAYS
    ADR x4, Lpose_spin
    bl Lobj
    str x26, [x20, #E_POSEFN]
    add x0, x20, #E_BASE
    bl Lmx_pop
    LEAVE
; SpinAttackEffectModel.setupAnim
PFN Lpose_spin
.irp i, 0, 1
    VLD s0, AGE
    MOV32 w9, (0xC2480000 + 0x140000*\i)    ; -50, -55
    fmov s1, w9
    fmul s0, s0, s1
    bl Lwrap
    FK s1, 0.017453292
    fmul s0, s0, s1
    PSET box\i, YR, s0
.endr
    PRET

; ================================================================ armour trims and dyes
; A trim's picture is the pattern's with the colours of textures/palettes/trim_base exchanged for the material's. Each
; pair gets a TR, whose address takes the place of a texture's name (Ltexture), when somebody first wears it
.set TR_NAME, 0         ; "/trims/entity/humanoid/coast"
                        ; TR_PAL: "trim/iron_darker"
.zerofill __DATA,__bss,em_tr,MAX_TR*TR_SIZE,4
.zerofill __DATA,__bss,em_ntr,4,2
.text
; Lplain_id(x0 cstr or 0) -> x0 the path of a "minecraft:" id made of a-z 0-9 _ - /, or 0
Lplain_id:
    cbz x0, 9f
    MOV64 x9, 0x66617263656E696D    ; "minecraf"
    ldr x10, [x0]
    cmp x10, x9
    b.ne 9f
    ldrh w9, [x0, #8]
    mov w10, #0x3A74                ; "t:"
    cmp w9, w10
    b.ne 9f
    add x0, x0, #10
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 8f
    sub w11, w10, #'a'
    cmp w11, #26
    b.lo 1b
    sub w11, w10, #'/'              ; and the digits
    cmp w11, #11
    b.lo 1b
    cmp w10, #'_'
    b.eq 1b
    cmp w10, #'-'
    b.eq 1b
9:  mov x0, #0
8:  ret

; Ltrim(x0 const SK*, x1 cstr "humanoid" or "humanoid_leggings", x2 cstr the armour's material) -> x0 a texture for
; Ltexture, or 0. trims named by their registry's keys: game/entities/armor_stands.rs trim_texture,
; EquipmentLayerRenderer.TrimSpriteKey. The palette of the same material on itself is its darker one
; (trim_overrides in assets/minecraft/equipment)
Ltrim:
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    ENTER 432                       ; NV, NV, TR at 96, two names at 256 and 336
    mov x21, x1
    mov x22, x2
    CSTR x1, "minecraft:trim"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 8f
.macro TRIMKEY name, at
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "\name"
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    add x0, sp, #48
    add x1, sp, #\at
    mov w2, #58                     ; so that names and what goes before them fit
    bl _nbtr_str
    cmp w0, #10
    b.le 8f
    add x0, sp, #\at
    bl Lplain_id
    cbz x0, 8f
.endm
    TRIMKEY pattern, 256
    mov x23, x0
    TRIMKEY material, 336
    mov x24, x0
    movi v0.2d, #0
    add x25, sp, #96
.irp i, 0, 32, 64, 96, 128
    stp q0, q0, [x25, #\i]
.endr
    mov x9, x25
    CSTR x10, "/trims/entity/"
    bl 5f
    mov x10, x21
    bl 5f
    mov w11, #'/'
    strb w11, [x9], #1
    mov x10, x23
    bl 5f
    add x9, x25, #TR_PAL
    CSTR x10, "trim/"
    bl 5f
    mov x10, x24
    bl 5f
    mov x26, x9
    mov x0, x22
    mov x1, x24
    bl _strcmp
    cbnz w0, 1f
    mov x9, x26
    CSTR x10, "_darker"
    bl 5f
1:  ADR x19, em_tr
    ADR x26, em_ntr
    ldr w27, [x26]
    mov w28, #0
2:  cmp w28, w27
    b.hs 3f
    mov x0, x19
    mov x1, x25
    mov x2, #TR_SIZE
    bl _memcmp
    cbz w0, 4f
    add x19, x19, #TR_SIZE
    add w28, w28, #1
    b 2b
3:  cmp w27, #MAX_TR
    b.hs 8f
    add w27, w27, #1
    str w27, [x26]
    mov x0, x19
    mov x1, x25
    mov x2, #TR_SIZE
    bl _memcpy
4:  mov x0, x19
    bl Ltexture
    ldr w9, [x0, #XR_LAYER]
    cmp w9, #LAY_SOLID              ; no such picture
    csel x0, x19, xzr, ne
    LEAVE
8:  mov x0, #0
    LEAVE
9:  mov x0, #0
    ret
5:  ldrb w11, [x10], #1             ; x10 on to x9, which stays at the end
    cbz w11, 6f
    strb w11, [x9], #1
    b 5b
6:  ret

; Lpalette(x0 name under textures/palettes, x1 u32 *texels) -> x0 u32[] from malloc, or 0
Lpalette:
    ENTER 288
    mov x19, x1
    str x0, [sp, #-16]!
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "assets/minecraft/textures/palettes/%s.png"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    mov x1, sp
    bl _assets_read
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    mov x22, x0
    mov x0, x21
    bl _free
    ldp w9, w10, [sp, #8]
    mul w9, w9, w10
    str w9, [x19]
    mov x0, x22
9:  LEAVE

; Lrecolor(x0 RGBA, w1 texels, x2 the material's palette) -> w0 1, or 0: no such palettes. horizon-assets palette.rs
; apply_palette
Lrecolor:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w28, #0
    mov x23, #0
    CSTR x0, "trim_base"
    mov x1, sp
    bl Lpalette
    mov x22, x0
    cbz x0, 9f
    mov x0, x21
    add x1, sp, #4
    bl Lpalette
    mov x23, x0
    cbz x0, 9f
    ldp w24, w9, [sp]
    cmp w24, w9                     ; palettes of different sizes: no picture
    b.ne 9f
    mov w28, #1
    mov w17, #255
1:  cbz w20, 9f
    ldr w10, [x19]
    lsr w11, w10, #24
    cbz w11, 6f
    orr w13, w10, #0xff000000       ; no key: the colour itself
    mov w15, w24                    ; the last key of a colour wins, like a map
4:  cbz w15, 5f
    sub w15, w15, #1
    ldr w16, [x22, w15, uxtw #2]
    tst w16, #0xff000000
    b.eq 4b
    eor w16, w16, w10
    tst w16, #0xffffff
    b.ne 4b
    ldr w13, [x23, w15, uxtw #2]
5:  lsr w16, w13, #24
    mul w16, w16, w11
    udiv w16, w16, w17
    bfi w13, w16, #24, #8
    str w13, [x19]
6:  add x19, x19, #4
    sub w20, w20, #1
    b 1b
9:  mov x0, x22
    bl _free
    mov x0, x23
    bl _free
    mov w0, w28
    LEAVE

; Ldyed(x0 const SK*) -> w0 the colour somebody dyed it, ABGR, or 0
Ldyed:
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    ENTER 48
    CSTR x1, "minecraft:dyed_color"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    mov x0, sp
    bl _nbtr_int
    rev w0, w0                      ; 0xBBGGRR00
    lsr w0, w0, #8
    orr w0, w0, #0xff000000
8:  LEAVE
9:  mov w0, #0
    ret

; ---------------------------------------------------------------- the light a thing is drawn with

; Lshine(x20 em, x23 its species, x24 EN*): the block light of what burns or shines, the sky's stays. mob_light.rs
; mob_packed_light, aquatic.rs glow_squid_block_light, entities.rs ArmorStand::light_probe and render_light. After Lbegin
Lshine:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x23, #SP_FLAGS]
    tst w9, #SF1_PROBE
    b.eq 1f
    ldr w10, [x24, #EN_WIDTH]
    cbnz w10, 1f
    bl Lprobe
    ldr w9, [x23, #SP_FLAGS]
1:  ldr w10, [x20, #E_LIGHT]
    ldr w11, [x24, #EN_FIRE]
    orr w12, w10, #15
    cmp w11, #0
    csel w12, w12, w10, gt          ; with a fire on it
    tst w9, #SF1_LIT
    b.eq 3f
    mov w13, #15
    tst w9, #SF1_DIMS
    b.eq 2f
    ldr s0, [x24, #ED_D1]
    scvtf s0, s0
    fmov s1, #10.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    fmin s0, s0, s1
    fmov s1, #15.0
    fmul s0, s0, s1
    fcvtzu w13, s0                  ; less than nothing is 0
2:  and w14, w12, #15
    cmp w13, w14
    csel w13, w13, w14, hi
    bfi w12, w13, #0, #4
3:  str w12, [x20, #E_LIGHT]
    str w12, [x20, #E_PLAIN]
    ldp x29, x30, [sp], #16
    ret

; Lprobe(x20 em, x24 EN* a marker): E_LIGHT = the brightest cell of the box it would have without being one, the first with
; 15 at once; x runs fastest, then y, then z
Lprobe:
    ENTER
    ldp d3, d4, [x24, #EN_POS]
    ldr d5, [x24, #EN_POS+16]
    ldr w9, [x24, #EN_FLAGS]
    ADR x10, Lstandh
    fmov d0, #0.25                  ; half as wide, and its height
    ldr d1, [x10]
    fmov d2, #0.5
    fmul d6, d0, d2
    fmul d7, d1, d2
    tst w9, #EF2_BABY
    fcsel d0, d6, d0, ne
    fcsel d1, d7, d1, ne
    fsub d2, d3, d0
    fcvtms w21, d2
    fadd d2, d3, d0
    fcvtms w22, d2
    fcvtms w23, d4
    fadd d2, d4, d1
    fcvtms w25, d2
    fsub d2, d5, d0
    fcvtms w26, d2
    fadd d2, d5, d0
    fcvtms w27, d2
    str w21, [sp, #-16]!
    str w23, [sp, #4]
    mov w28, #-1                    ; the brightest so far
1:  ldr w23, [sp, #4]
2:  ldr w21, [sp]
3:  mov w0, w21
    mov w1, w23
    mov w2, w26
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w10, w0, #15
    cmp w9, w10
    csel w9, w9, w10, hi
    cmp w9, w28
    b.le 4f
    mov w28, w9
    ldr w10, [x20, #E_LIGHT]
    bfi w10, w0, #0, #8
    str w10, [x20, #E_LIGHT]
    cmp w9, #15
    b.eq 5f
4:  add w21, w21, #1
    cmp w21, w22
    b.le 3b
    add w23, w23, #1
    cmp w23, w25
    b.le 2b
    add w26, w26, #1
    cmp w26, w27
    b.le 1b
5:  add sp, sp, #16
    LEAVE
.section __TEXT,__const
.p2align 3
Lstandh: .double 1.975
.text

; ================================================================ spears
; crates/horizon-client/src/spear.rs (SpearAnimations): how an arm holds one, how it is charged and jabbed with
.set SU_RAISE, 0        ; f32: UseParams
.set SU_START, 4
.set SU_MID, 8
.set SU_END, 12
.set SU_SWAY, 16
.set SU_LOWER, 20
.set SU_BACK, 24
.set SU_INT, 28
.set SU_SLOW, 32
.set SU_FAST, 36
.zerofill __DATA,__bss,em_spu,48,4
.section __TEXT,__const
.p2align 2
Lspears:                            ; spear.rs Kinetic::of: seconds times 20 as f32, cut off. In the order of HI_SPEAR
    .long 15, 100, 200, 300, 13
    .long 14, 90, 180, 275, 15
    .long 13, 80, 165, 250, 17
    .long 12, 50, 135, 225, 19
    .long 14, 70, 170, 275, 19
    .long 10, 60, 130, 200, 21
    .long 8, 50, 110, 175, 23
.text
; Lspear_row(w0 item) -> x0 its row or 0. Leaf, x9-x12
Lspear_row:
    ADR x9, em_hitem
    add x9, x9, #HI_SPEAR*4
    ADR x10, Lspears
    cbz w0, 2f
    mov w11, #7
1:  ldr w12, [x9], #4
    cmp w12, w0
    b.eq 3f
    add x10, x10, #SR_SIZE
    subs w11, w11, #1
    b.ne 1b
2:  mov x0, #0
    ret
3:  mov x0, x10
    ret
; _em_swing_ticks(const EN*) -> w0 how long its swing at somebody lasts: 6, with a spear that one's jab. Leaf, x9-x12
FN _em_swing_ticks
    ldr w0, [x0, #EN_EQUIP+SK_ITEM]
    mov x8, x30
    bl Lspear_row
    mov x9, x0
    mov w0, #6
    cbz x9, 1f
    ldr w0, [x9, #SR_ATTACK]
1:  ret x8

; Lprog(s0 time, s1 start, s2 end) -> s0 0..1. Leaf, s0-s3
Lprog:
    fsub s0, s0, s1
    fsub s2, s2, s1
    fdiv s0, s0, s2
    movi d1, #0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    ret
.macro PROG s, a, b                 ; s0 = progress(\s, \a, \b)
    fmov s0, \s
    FK s1, \a
    FK s2, \b
    bl Lprog
.endm
; the easings, s0 -> s0
Lio_sine:                           ; Ease.inOutSine
    stp x29, x30, [sp, #-16]!
    FK s1, 3.1415927
    fmul s0, s0, s1
    MCOS s1, s0
    fmov s0, #1.0
    fsub s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    ldp x29, x30, [sp], #16
    ret
Lout_back:                          ; Ease.outBack
    fmov s1, #1.0
    fsub s2, s0, s1
    fmul s3, s2, s2
    FK s4, 2.70158
    FK s5, 1.70158
    fmadd s4, s4, s2, s5
    fmadd s0, s4, s3, s1
    ret
Lio_back:                           ; Ease.inOutBack
    fmov s1, #0.5
    fcmp s0, s1
    fmov s2, #2.0
    b.pl 1f
    fmul s1, s0, s0
    fmul s1, s1, s2
    FK s3, 7.189819
    FK s4, 2.5949094
    fnmsub s3, s3, s0, s4
    fmul s0, s1, s3
    ret
1:  fmsub s0, s0, s2, s2
    fneg s0, s0                     ; 2 x - 2
    fmul s1, s0, s0
    FK s3, 3.5949094
    FK s4, 2.5949094
    fmadd s3, s3, s0, s4
    fmadd s0, s1, s3, s2
    fmov s1, #0.5
    fmul s0, s0, s1
    ret
Lio_expo:                           ; Ease.inOutExpo
    mov w0, #0
    b Lio_pow
Lio_elastic:                        ; Ease.inOutElastic: the same with a wave in it
    mov w0, #1
Lio_pow:
    ENTER
    fcmp s0, #0.0
    b.eq 9f
    fmov s1, #1.0
    fcmp s0, s1
    b.eq 9f
    mov w19, w0
    fmov s8, s0
    fmov d9, #1.0
    cbz w19, 1f
    fmov s1, #20.0
    fmul s0, s8, s1
    FK s1, 11.125
    fsub s0, s0, s1
    fcvt d0, s0
    FK s1, 1.3962634                ; pi 4 / 9
    fcvt d1, s1
    fmul d0, d0, d1
    bl _sin
    fmov d9, d0
1:  fmov s1, #20.0
    fmul s1, s8, s1
    fmov s2, #10.0
    fsub s1, s1, s2
    fmov s2, #0.5
    fcmp s8, s2
    cset w20, pl
    b.mi 2f
    fneg s1, s1
2:  fcvt d1, s1
    fmov d0, #2.0
    bl _pow
    fmul d0, d0, d9
    fmov d1, #0.5
    fmul d0, d0, d1                 ; the curve's half, up to the sign
    fmov d1, #1.0
    cmp w19, #0
    fneg d2, d0
    b.eq 3f
    fadd d3, d0, d1                 ; elastic: -p / 2, then p / 2 + 1
    cmp w20, #0
    fcsel d0, d2, d3, eq
    b 4f
3:  fadd d3, d1, d2                 ; expo: p / 2, then 1 - p / 2
    cmp w20, #0
    fcsel d0, d0, d3, eq
4:  fcvt s0, d0
9:  LEAVE

; Lspear_params(x0 row, s0 ticks held): UseParams::of into em_spu
Lspear_params:
    ENTER
    mov x19, x0
    ADR x21, em_spu
    fmov s8, s0
    ldp w9, w10, [x19]
    ldp w11, w12, [x19, #SR_KNOCK]
    scvtf s9, w9                    ; raised
    add w10, w10, w9
    add w11, w11, w9
    add w12, w12, w9
    scvtf s10, w10                  ; done swaying, begun 20 before
    scvtf s11, w11                  ; lowered, begun 40 before
    scvtf s12, w12                  ; taken back, begun 5 before
    fmov s0, s8
    movi d1, #0
    fmov s2, s9
    bl Lprog
    fmov s13, s0
    str s0, [x21, #SU_RAISE]
    PROG s13, 0, 0.5
    str s0, [x21, #SU_START]
    PROG s13, 0.5, 0.8
    str s0, [x21, #SU_MID]
    PROG s13, 0.8, 1
    str s0, [x21, #SU_END]
    fmov s0, s8
    fmov s1, #20.0
    fsub s1, s10, s1
    fmov s2, s10
    bl Lprog
    fmov s14, s0
    str s0, [x21, #SU_SWAY]
    fmov s0, #20.0
    fsub s0, s8, s0
    FK s1, 40.0
    fsub s1, s11, s1
    fmov s2, s11
    bl Lprog
    bl Lio_elastic
    fmov s1, #1.0                   ; Ease.outCubic
    fsub s0, s1, s0
    fmul s2, s0, s0
    fmul s0, s2, s0
    fsub s0, s1, s0
    str s0, [x21, #SU_LOWER]
    fmov s0, s8
    fmov s1, #5.0
    fsub s1, s12, s1
    fmov s2, s12
    bl Lprog
    str s0, [x21, #SU_BACK]
    fmov s1, #1.0                   ; 2 outCirc(sway) - 2 inCirc(back)
    fsub s2, s14, s1
    fmsub s2, s2, s2, s1
    fsqrt s2, s2
    fmsub s0, s0, s0, s1
    fsqrt s0, s0
    fsub s0, s1, s0
    fsub s0, s2, s0
    fadd s13, s0, s0
    str s13, [x21, #SU_INT]
    FK s1, 0.33161256               ; 19 degrees a tick
    fmul s0, s8, s1
    MSIN s1, s0
    fmul s1, s1, s13
    str s1, [x21, #SU_SLOW]
    FK s1, 0.5235988                ; 30
    fmul s0, s8, s1
    MSIN s1, s0
    fmul s1, s1, s13
    str s1, [x21, #SU_FAST]
    LEAVE

; Lturn_x / Lturn_y(s0 degrees, s1 y or x, s2 z of the point it turns about): PoseStack.rotateAround
Lturn_x:
    ENTER
    mov w19, #0
    movi d8, #0
    fmov s9, s1
    b 1f
Lturn_y:
    ENTER
    mov w19, #1
    fmov s8, s1
    movi d9, #0
1:  fmov s10, s2
    fmov s11, s0
    fmov s0, s8
    fmov s1, s9
    bl Lmx_move
    fmov s0, s11
    cbnz w19, 2f
    bl Lmx_rx_d
    b 3f
2:  bl Lmx_ry_d
3:  fneg s0, s8
    fneg s1, s9
    fneg s2, s10
    bl Lmx_move
    LEAVE

; Lspear_held(x0 row, s0 ticks held, s1 ticks since it hit something, s12 side): first_person_use, after the hand's place
Lspear_held:
    ENTER
    fmov s8, s1
    bl Lspear_params
    ADR x21, em_spu
    ldp s9, s10, [x21]              ; raise, start
    ldp s11, s13, [x21, #SU_MID]    ; middle, end
    ldp s14, s15, [x21, #SU_SWAY]   ; sway, lower
    FK s3, 0.005
    ldr s4, [x21, #SU_SLOW]
    fmul s4, s4, s3
    FK s5, 0.05
    FK s0, 0.15
    fmadd s0, s9, s0, s4
    fmsub s0, s13, s5, s0
    FK s1, 0.1
    fmsub s0, s14, s1, s0
    FLIP s0, s0
    FK s2, 0.075
    fsub s1, s11, s9
    fmul s1, s1, s2
    ldr s2, [x21, #SU_FAST]
    FK s3, 0.01
    fmadd s1, s2, s3, s1
    fsub s2, s10, s13
    fmadd s2, s2, s5, s4
    bl Lmx_move
    fmov s0, s9
    bl Lio_back
    FK s1, -65.0
    fmul s0, s0, s1
    FK s1, 35.0
    fmsub s0, s15, s1, s0
    ldr s2, [x21, #SU_BACK]
    FK s1, 100.0
    fmadd s0, s2, s1, s0
    ldr s2, [x21, #SU_FAST]
    fmov s1, #0.5
    fmsub s0, s2, s1, s0
    FK s1, 0.1
    movi d2, #0
    bl Lturn_x
    PROG s9, 0.5, 0.55
    FK s1, 90.0
    fsub s0, s0, s14                ; Axis.YN: 90 (turned - sway) - 2 slow
    fmul s0, s0, s1
    ldr s1, [x21, #SU_SLOW]
    fadd s1, s1, s1
    fsub s0, s0, s1
    FLIP s0, s0
    FK s1, 0.15
    FLIP s1, s1
    movi d2, #0
    bl Lturn_y
    PROG s8, 1, 3                   ; hitFeedbackAmount: outQuart - inOutSine
    fmov s1, #1.0
    fsub s0, s1, s0
    fmul s0, s0, s0
    fmul s0, s0, s0
    fsub s9, s1, s0
    PROG s8, 3, 10
    bl Lio_sine
    fsub s0, s0, s9
    FK s1, 0.4
    fmul s1, s0, s1
    movi d0, #0
    movi d2, #0
    bl Lmx_move
    LEAVE

; Lspear_jab(s10 how far the swing is, s12 side): first_person_attack, after the hand's place
Lspear_jab:
    ENTER
    PROG s10, 0, 0.05
    bl Lio_sine
    fmov s8, s0                     ; start
    PROG s10, 0.05, 0.2
    bl Lout_back
    fmov s9, s0                     ; middle
    PROG s10, 0.4, 1
    bl Lio_expo
    fmov s11, s0                    ; end
    fsub s3, s8, s9
    FK s0, 0.1
    fmul s0, s0, s3
    FLIP s0, s0
    fsub s13, s8, s11
    FK s1, -0.075
    fmul s1, s1, s13
    FK s2, 0.65
    fmul s2, s2, s3
    bl Lmx_move
    FK s0, -70.0
    fmul s0, s0, s13
    bl Lmx_rx_d
    movi d0, #0
    movi d1, #0
    fsub s2, s9, s11
    fmov s3, #0.25
    fmul s2, s2, s3
    bl Lmx_move
    LEAVE

; Lspear_thrust(s8 swing) -> s0 attack, s1 retract
Lspear_thrust:
    ENTER
    PROG s8, 0.4, 1
    bl Lio_expo
    fmov s9, s0
    PROG s8, 0.05, 0.2
    fmul s0, s0, s0
    fmov s1, s9
    LEAVE
; Lspear_swing(s8 swing) -> s0 what a jab adds to the arm's pitch: third_person_attack_arm
Lspear_swing:
    ENTER
    bl Lspear_thrust
    fmov s9, s0
    fmov s10, s1
    PROG s8, 0, 0.05
    bl Lio_sine
    FK s1, 1.5707964                ; 90 prepare - 120 attack + 30 retract
    fmul s0, s0, s1
    FK s1, 2.0943952
    fmsub s0, s9, s1, s0
    FK s1, 0.5235988
    fmadd s0, s10, s1, s0
    LEAVE

; Lspear_use(w0 0 main hand, 1 off hand) -> x0 the spear's row or 0, s0 how long that hand has been using it, 0 not at all
Lspear_use:
    stp x29, x30, [sp, #-16]!
    mov w13, w0
    add x14, x19, #EN_EQUIP
    add x14, x14, x13, lsl #5
    ldp w0, w9, [x14]
    cmp w9, #0
    csel w0, w0, wzr, gt
    bl Lspear_row
    movi d0, #0
    ldr w9, [x20, #E_FLAGS]
    tbz w9, #DF_USING, 1f
    ubfx w10, w9, #DF_USEOFF, #1
    cmp w10, w13
    b.ne 1f
    ldr w9, [x19, #ED_USE]
    cmp w9, #0
    b.le 1f
    scvtf s0, w9
    VLD s1, PART
    fadd s0, s0, s1
1:  ldp x29, x30, [sp], #16
    ret

; Lspear_arm(w24 1 = the right arm, x25 its pose, s8 s9 the head's pitch and yaw): third_person_arm
Lspear_arm:
    ENTER
    ldr w0, [x20, #E_FLAGS]
    ubfx w0, w0, #DF_LEFTY, #1
    eor w0, w0, w24
    eor w0, w0, #1                  ; the hand: left = lefty != off hand
    bl Lspear_use
    cbz x0, 9f
    mov x26, x0
    fmov s10, s0                    ; ticks
    fmov s0, #1.0
    fneg s1, s0
    cmp w24, #0
    fcsel s12, s0, s1, ne           ; side
    FK s0, -0.1
    fmadd s9, s0, s12, s9           ; yaw
    FK s0, -0.77079635              ; 0.8 - pi / 2
    fadd s8, s8, s0
    ldr x9, [x20, #E_SP]
    ldr w9, [x9, #SP_FLAGS]
    tst w9, #SF1_PLAYER
    b.eq 2f
    DFLAG C, 1f                     ; gliding
    ldr s0, [x19, #ED_D4]           ; swimming
    fcmp s0, #0.0
    b.le 2f
1:  FK s0, 0.9599311
    fsub s8, s8, s0
2:  FK s0, 1.0471976
    fneg s1, s0
    fmax s9, s9, s1
    fmin s9, s9, s0
    FK s0, -2.0943952
    FK s1, 0.5235988
    fmax s8, s8, s0
    fmin s8, s8, s1
    fcmp s10, #0.0
    b.le 8f
    mov x0, x26
    fmov s0, s10
    bl Lspear_params
    ADR x21, em_spu
    ldp s2, s3, [x21, #SU_INT]      ; intensity, slow
    ldr s4, [x21, #SU_FAST]
    fmul s3, s3, s2
    fmul s4, s4, s2
    FK s5, 0.017453292
    fmul s0, s4, s5
    fmul s0, s0, s12
    fsub s9, s9, s0
    fmov s1, #0.5
    fmul s0, s3, s5
    fmul s0, s0, s1
    fmul s0, s0, s12
    ldr s1, [x25, #F_ZR*4]
    fsub s1, s1, s0
    str s1, [x25, #F_ZR*4]
    FK s0, 0.6
    fmul s0, s3, s0
    ldp s1, s2, [x21, #SU_START]
    FK s3, -40.0
    fmadd s0, s1, s3, s0
    fmov s3, #30.0
    fmadd s0, s2, s3, s0
    fmov s3, #20.0
    ldr s1, [x21, #SU_END]
    fmsub s0, s1, s3, s0
    ldp s1, s2, [x21, #SU_LOWER]
    fmadd s0, s1, s3, s0
    fmov s3, #10.0
    fmadd s0, s2, s3, s0
    fmadd s8, s0, s5, s8
8:  stp s8, s9, [x25, #F_XR*4]
9:  LEAVE

; Lspear_item(w23 0 main hand, 1 off hand, w25 1 = in the left hand): what a jab and a charge do to the item in the
; hand at E_MX. render.rs posed_hand
Lspear_item:
    ENTER
    VLD s8, SW
    ldr w26, [x20, #E_FLAGS]
    movi d14, #0                    ; attack, retract
    movi d15, #0
    fcmp s8, #0.0
    b.le 1f
    bl Lspear_thrust
    fmov s14, s0
    fmov s15, s1
1:  tbz w26, #DF_STAB, 3f
    fcmp s8, #0.0
    b.le 3f
    eor w9, w26, w26, lsr #(DF_SWOTHER - DF_LEFTY)
    ubfx w9, w9, #DF_LEFTY, #1
    cmp w9, w25
    b.ne 3f
    fsub s13, s14, s15
    FK s0, -70.0
    fmul s0, s0, s13
    fmov s1, #-0.125
    fmov s2, #0.125
    bl Lturn_x
    mov w0, #0                      ; the main hand's forward_movement, whichever hand jabs
    bl Lspear_use
    cbz x0, 3f
    FK s1, 0.38
    fmul s1, s1, s13
    movi d0, #0
    movi d2, #0
    bl Lmx_move
3:  mov w0, w23
    bl Lspear_use
    cbz x0, 9f
    fcmp s0, #0.0
    b.le 9f
    bl Lspear_params
    ADR x21, em_spu
    ldr s9, [x21, #SU_RAISE]
    ldr s10, [x21, #SU_BACK]
    fmov s1, #1.0
    fsub s0, s1, s9
    bl Lout_back
    fmov s1, #1.0
    fsub s0, s1, s0
    fsub s0, s0, s10
    FK s2, -0.38
    fmul s2, s0, s2
    movi d0, #0
    movi d1, #0
    bl Lmx_move
    fsub s0, s9, s10
    FK s1, -70.0
    fmul s0, s0, s1
    fsub s1, s14, s15
    FK s2, 40.0
    fmadd s0, s1, s2, s0
    FK s1, -0.03125
    fmov s2, #0.125
    bl Lturn_x
    ldr s0, [x21, #SU_SWAY]
    fsub s0, s9, s0
    fmov s1, #3.0
    fmadd s0, s15, s1, s0
    fadd s0, s0, s14
    FK s1, 90.0
    fmul s0, s0, s1
    cmp w25, #0
    fneg s1, s0
    fcsel s0, s0, s1, eq
    movi d1, #0
    fmov s2, #0.125
    bl Lturn_y
9:  LEAVE

; ================================================================ what hangs on a player's body
; The first data word of a player: bits 0-6 the hidden model parts, 8-15 arrows and 16-23 bee stingers stuck in the body,
; 24-26 the parrot on the left shoulder and 27-29 the one on the right: 0 none, or its variant and one
.set MAX_STUCK, 128             ; mobs/render.rs MAX_STUCK_DRAWN
.zerofill __DATA,__bss,em_stuckpm,6*64,4

.section __TEXT,__const
.p2align 2
; PlayerModel.bodyParts in getRandomBodyPart's order: the corners of their boxes, from the model's own quads
Lstuck_boxes:
    .float -4, -8, -4,  4, 0, 4     ; head
    .float -4, 0, -2,  4, 12, 2     ; body
    .float -1, -2, -2,  3, 10, 2    ; left arm, right arm
    .float -3, -2, -2,  1, 10, 2
    .float -2, 0, -2,  2, 12, 2     ; the legs
    .float -2, 0, -2,  2, 12, 2
    .float -1, -2, -2,  2, 10, 2    ; the arms of slim ones
    .float -2, -2, -2,  1, 10, 2
Lstuck_parts:
    .byte PN_head, PN_body, PN_left_arm, PN_right_arm, PN_left_leg, PN_right_leg
.text
; Lstuck: ArrowLayer and BeeStingerLayer over the body just drawn: mobs/render.rs stuck_in_body, stuck_placements. The
; same places every frame: a random source seeded with the entity's id
Lstuck:
    ldr w9, [x19, #ED_D0]
    tst w9, #0xFFFF00
    b.ne 1f
    ret
1:  ENTER 48                        ; LR, then the point in the box
    ldr x9, [x20, #E_MAP]
    ADR x10, em_pm
    ADR x11, em_stuckpm
    ADR x12, Lstuck_parts
    mov w13, #6
1:  ldrb w14, [x12], #1
    ldrb w14, [x9, x14]
    cmp w14, #MAX_PARTS
    b.eq 9f
    add x14, x10, x14, lsl #6
    ldp q0, q1, [x14]
    ldp q2, q3, [x14, #32]
    stp q0, q1, [x11], #32
    stp q2, q3, [x11], #32
    subs w13, w13, #1
    b.ne 1b
    ldr x28, [x20, #E_POSEFN]
    mov w23, #0                     ; 0 arrows, 1 stingers
2:  ldrb w24, [x19, #ED_D0+1]
    ldrb w9, [x19, #ED_D0+2]
    cmp w23, #0
    csel w24, w24, w9, eq
    cbz w24, 8f
    mov w9, #MAX_STUCK
    cmp w24, w9
    csel w24, w24, w9, lo
    mov x0, sp
    ldrsw x1, [x19, #EN_ID]
    bl _lr_seed
3:  mov x0, sp
    mov w1, #6
    bl _lr_bound
    mov w25, w0
    mov x0, sp                      ; the first of its one box
    mov w1, #1
    bl _lr_bound
    mov w26, #0
4:  mov x0, sp
    bl _lr_float
    add x9, sp, #32
    str s0, [x9, w26, uxtw #2]
    add w26, w26, #1
    cmp w26, #3
    b.lo 4b
    cbz w23, 5f
    mov x0, sp                      ; PlacementStyle.ON_SURFACE: snapToFace
    mov w1, #3
    bl _lr_bound
    add x9, sp, #32
    add x9, x9, w0, uxtw #2
    ldr s0, [x9]
    fmov s1, #0.5
    fmov s2, #1.0
    fcmp s0, s1
    fcsel s0, s2, s1, gt
    str s0, [x9]
5:  ADR x0, em_stuckpm
    add x0, x0, x25, lsl #6
    bl Lmx_pop
    and w9, w25, #~1
    cmp w9, #2
    b.ne 51f
    ldr w9, [x20, #E_VAR]
    cmp w9, #9                      ; the rows' models: 0..8 slim
    b.hs 51f
    add w25, w25, #4
51: ADR x9, Lstuck_boxes
    mov w10, #24
    umaddl x9, w25, w10, x9
    ldp s8, s9, [sp, #32]
    ldr s10, [sp, #40]
    ldp s0, s1, [x9]
    ldp s2, s3, [x9, #8]
    ldp s4, s5, [x9, #16]
    fsub s3, s3, s0
    fsub s4, s4, s1
    fsub s5, s5, s2
    fmadd s0, s8, s3, s0
    fmadd s1, s9, s4, s1
    fmadd s2, s10, s5, s2
    mov w9, #0x3D800000             ; 1/16
    fmov s3, w9
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    bl Lmx_move
    fmov s1, #1.0                   ; it points outwards
.irp r, 8, 9, 10
    fadd s0, s\r, s\r
    fsub s\r, s1, s0
.endr
    fcvt d0, s8
    fcvt d1, s10
    bl _atan2
    FK s1, 57.29577951
    fcvt s0, d0
    fmul s0, s0, s1
    MOV32 w9, 0x42B40000            ; 90
    fmov s1, w9
    fsub s0, s0, s1
    bl Lmx_ry_d
    fmul s1, s8, s8
    fmadd s1, s10, s10, s1
    fsqrt s1, s1
    fcvt d1, s1
    fcvt d0, s9
    bl _atan2
    FK s1, 57.29577951
    fcvt s0, d0
    fmul s0, s0, s1
    bl Lmx_rz_d
    CSTR x0, "arrow#main"
    CSTR x1, "projectiles/arrow"
    CSTR x9, "bee_stinger#main"
    CSTR x10, "bee/bee_stinger"
    cmp w23, #0
    csel x0, x0, x9, eq
    csel x1, x1, x10, eq
    mov w2, #-1
    mov w3, #LF_PLAIN|LF_ALWAYS
    ADR x4, Lpose_none
    bl Lobj
    subs w24, w24, #1
    b.ne 3b
8:  add w23, w23, #1
    cmp w23, #2
    b.lo 2b
    str x28, [x20, #E_POSEFN]
9:  add x0, x20, #E_BASE
    bl Lmx_pop
    LEAVE

; Lshoulders: ParrotOnShoulderLayer over the body just drawn: mobs/render.rs shoulder_parrot
Lshoulders:
    ldrb w9, [x19, #ED_D0+3]
    tst w9, #0x3F
    b.ne 1f
    ret
1:  ENTER
    ldr x26, [x20, #E_POSEFN]
    mov w23, #0                     ; 0 the left one
2:  ldrb w24, [x19, #ED_D0+3]
    add w9, w23, w23, lsl #1
    lsr w24, w24, w9
    ands w24, w24, #7
    b.eq 3f
    add x0, x20, #E_BASE
    bl Lmx_pop
    FK s0, 0.4
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s0, s1, eq
    FK s2, -1.3
    fmov s1, #-1.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SNEAK
    fcsel s1, s2, s1, ne
    movi d2, #0
    bl Lmx_move
    CSTR x1, "parrot/parrot_red_blue"
    CSTR x9, "parrot/parrot_blue"
    CSTR x10, "parrot/parrot_green"
    CSTR x11, "parrot/parrot_yellow_blue"
    CSTR x12, "parrot/parrot_grey"
    cmp w24, #2
    csel x1, x1, x9, lo
    csel x1, x10, x1, hi
    cmp w24, #4
    csel x1, x11, x1, eq
    csel x1, x12, x1, hi
    CSTR x0, "parrot#main"
    mov w2, #-1
    mov w3, #LF_PLAIN|LF_ALWAYS
    ADR x4, Lpose_shoulder
    bl Lobj
3:  add w23, w23, #1
    cmp w23, #2
    b.lo 2b
    str x26, [x20, #E_POSEFN]
    add x0, x20, #E_BASE
    bl Lmx_pop
    LEAVE
; body_anim.rs parrot, ParrotPose::OnShoulder, with the walk, age and look of who carries it. The wings do not flap
PFN Lpose_shoulder
    RUN t_head
    VLD s8, A
    movi d0, #0
    VST s0, A
    RUN t_parrotflap
    VST s8, A
    PRET

; ================================================================ names that do something
; _entm_set_magic(fn or 0): fn(const EN*) -> x0 cstr, the custom name alone, without team and colours, or 0. Asked for
; every entity that is drawn. Dinnerbone and Grumm stand on their heads, the wool of jeb_ goes through all colours
.zerofill __DATA,__bss,em_magicfn,8,3
.zerofill __DATA,__bss,em_jeb,4,2
FN _entm_set_magic
    ADR x9, em_magicfn
    str x0, [x9]
    ret
; Lmagic(x24 the caller's EN): anim.rs upside_down, render.rs checkMagicName
Lmagic:
    ADR x9, em_jeb
    str wzr, [x9]
    ADR x9, em_magicfn
    ldr x9, [x9]
    cbnz x9, 1f
    ret
1:  ENTER
    mov x0, x24
    blr x9
    cbz x0, 9f
    mov x21, x0
    CSTR x1, "jeb_"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ADR x9, em_jeb
    str w0, [x9]
    ldr x9, [x23, #SP_IN]           ; a rabbit's coat (render.rs texture)
    ADR x10, Lin_rabbit
    cmp x9, x10
    b.ne 1f
    mov x0, x21
    CSTR x1, "Toast"
    bl _strcmp
    cbnz w0, 1f
    mov w9, #7
    str w9, [x20, #E_VAR]
    b 9f
1:  mov x0, x21
    CSTR x1, "Dinnerbone"
    bl _strcmp
    cbz w0, 2f
    mov x0, x21
    CSTR x1, "Grumm"
    bl _strcmp
    cbnz w0, 9f
2:  ldr w9, [x20, #E_FLAGS]
    orr w9, w9, #1<<DF_UPSIDE
    str w9, [x20, #E_FLAGS]
9:  LEAVE
; Lwool(w9 dye) -> w0 0xRRGGBB, the colour of its wool: floor(0.75 * channel), white is its own. Clobbers w9, x10
Lwool:
    cbz w9, 1f
    ADR x10, t_dye
    ldr w0, [x10, w9, uxtw #2]
    and w9, w0, #0xff00ff
    and w10, w0, #0xff00
    add w9, w9, w9, lsl #1
    add w10, w10, w10, lsl #1
    lsr w9, w9, #2
    lsr w10, w10, #2
    and w9, w9, #0xff00ff
    and w10, w10, #0xff00
    orr w0, w9, w10
    ret
1:  MOV32 w0, 0xE6E6E6
    ret
; Ljeb -> w0 0xRRGGBB: render.rs jeb_wool_rgb: a colour every 25 ticks, and what lies between
Ljeb:
    mov x15, x30
    VLD s0, AGE
    fcvtmu w11, s0
    ucvtf s1, w11
    fsub s0, s0, s1
    mov w10, #25
    udiv w12, w11, w10
    msub w11, w12, w10, w11
    ucvtf s1, w11
    fadd s0, s1, s0
    fmov s1, #25.0
    fdiv s2, s0, s1
    and w9, w12, #15
    bl Lwool
    mov w13, w0
    add w9, w12, #1
    and w9, w9, #15
    bl Lwool
    fmov s0, w13
    fmov s1, w0
    ushll v0.8h, v0.8b, #0
    ushll v0.4s, v0.4h, #0
    ushll v1.8h, v1.8b, #0
    ushll v1.4s, v1.4h, #0
    ucvtf v0.4s, v0.4s
    ucvtf v1.4s, v1.4s
    fsub v1.4s, v1.4s, v0.4s
    fmul v1.4s, v1.4s, v2.s[0]
    fadd v0.4s, v0.4s, v1.4s
    fcvtzu v0.4s, v0.4s
    xtn v0.4h, v0.4s
    xtn v0.8b, v0.8h
    fmov w0, s0
    ret x15

; ================================================================ blocks that mobs carry (game/mobs/mob_blocks.rs, sulfur_cubes.rs)
.zerofill __DATA,__bss,em_bcull,4,2     ; Lblock leaves out the sides seen from behind
.zerofill __DATA,__bss,em_petals,8,2    ; blocks whose own display moves them: wildflowers, pink petals
.set MAX_SHELL, 16
.zerofill __DATA,__bss,em_shell,MAX_SHELL*4*EV_SIZE,4

; Lblock_front(w0 state, w1 light): Lblock without the sides seen from behind (cull_back_quads): both sides of a flower lie in
; one plane
Lblock_front:
    stp x29, x30, [sp, #-16]!
    ADR x9, em_bcull
    mov w10, #1
    str w10, [x9]
    bl Lblock
    ADR x9, em_bcull
    str wzr, [x9]
    ldp x29, x30, [sp], #16
    ret
Lcarry_init:
    stp x29, x30, [sp, #-16]!
    CSTR x0, "minecraft:wildflowers"
    bl _blk_find
    ADR x9, em_petals
    str w0, [x9]
    CSTR x0, "minecraft:pink_petals"
    bl _blk_find
    ADR x9, em_petals
    str w0, [x9, #4]
    ldp x29, x30, [sp], #16
    ret

; _entm_stack_state(const SK*) -> w0 the state of the block this item places, with its block_state component
; (BlockItemStateProperties.apply), 0 for none. What a copper golem's antenna shows goes into its EN_DATA0+28.
.set NV_KEYLEN, 28                ; nbt.s
.set SS_KV, NI_SIZE
.set SS_COMP, SS_KV+NV_SIZE
.set SS_NAME, SS_COMP+NV_SIZE
.set SS_VALUE, SS_NAME+64
FN _entm_stack_state
    ENTER SS_VALUE+64
    mov x19, x0
    mov w20, #0
    ldp w0, w9, [x19]               ; SK_ITEM, SK_COUNT
    cbz w0, 9f
    cmp w9, #0
    b.le 9f
    bl _item_rec
    cbz x0, 9f
    ldrh w21, [x0, #IT_BLOCK]
    cbz w21, 9f
    sub w21, w21, #1
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    add x0, x0, x21, lsl #6
    ldr w20, [x0, #BK_DEFAULT]
    mov x0, x19
    CSTR x1, "minecraft:block_state"
    add x2, sp, #SS_COMP
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov x0, sp
    add x1, sp, #SS_COMP
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #SS_KV
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_STRING
    b.ne 1b
    ldr w22, [sp, #SS_KV+NV_KEYLEN]
    cmp w22, #63
    b.hi 1b
    add x0, sp, #SS_NAME
    ldr x1, [sp, #SS_KV+NV_KEY]
    mov x2, x22
    bl _memcpy
    add x9, sp, #SS_NAME
    strb wzr, [x9, x22]
    add x0, sp, #SS_KV
    add x1, sp, #SS_VALUE
    mov w2, #64
    bl _nbtr_str
    cmp w0, #0
    b.lt 1b
    mov w0, w20
    add x1, sp, #SS_NAME
    add x2, sp, #SS_VALUE
    bl _st_with
    mov w20, w0
    b 1b
9:  mov w0, w20
    LEAVE

; Lantenna: BlockDecorationLayer: D7 = the block's state. On an invisible golem too, never red
Lantenna:
    ENTER
    ldr w23, [x19, #ED_D7]
    cbz w23, 9f
    mov w0, #PN_head
    bl Lat_part
    cbz w0, 9f
    MOVE 0, -1.25, 0
    SPIN z, 3.1415927
    MOVE -0.5, -0.5, -0.5
    mov w0, w23
    bl _st_rec
    cbz x0, 8f
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, em_petals
    ldp w10, w11, [x10]
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.ne 1f
    MOVE 0.25, 0, 0.25
1:  mov w0, w23
    ldr w1, [x20, #E_PLAIN]
    bl Lblock_front
8:  bl Lat_base
9:  LEAVE

; SulfurCubeRenderer: what fills the cube is in the chest slot: a block in place of its core, or a skull it wears. The shell
; is translucent and hides what is drawn behind it later: its quads go to the end
PFN Llayers_sulfur
    ldr w27, [x20, #E_COUNT]
    mov w26, #0                     ; 1: a skull
    ldr w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    cmp w9, #0
    b.gt 2f
    bl Lbaby
    b.ne 1f
    LAYER "sulfur_cube#inner", "sulfur_cube/sulfur_cube_inner", 0xFFFFFFFF, 0
    b 5f
1:  LAYER "sulfur_cube_small#inner", "sulfur_cube/sulfur_cube_inner_small", 0xFFFFFFFF, 0
    b 5f
2:  add x24, x19, #EN_EQUIP+4*SK_SIZE
    mov x0, x24
    mov w1, #CTX_HEAD
    bl Litem_layers
    bl Lskull
    mov w26, w0
    cbnz w0, 5f
    mov x0, x24
    bl _entm_stack_state
    cbz w0, 5f
    mov w28, w0
    bl _st_rec
    ldrb w24, [x0, #ST_LIGHT]
    ldr w25, [x20, #E_LIGHT]        ; as bright as the block shines
    and w9, w25, #15
    cmp w24, w9
    csel w9, w24, w9, hi
    bfi w25, w9, #0, #4
    ldr w9, [x19, #ED_D2]
    bl Lticks                       ; the fuse: white for five ticks of ten, and not red then
    fcmp s0, #0.0
    b.le 3f
    fmov s1, #5.0
    fdiv s0, s0, s1
    fcvtzs w9, s0
    tbnz w9, #0, 3f
    and w25, w25, #~OV_RED
    orr w25, w25, #15<<OV_WHITE
3:  fmov s0, #1.0
    fmov s1, #0.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    fneg s1, s0
    fmov s2, s1
    bl Lmx_scale3
    MOVE -0.5, -0.518, -0.5
    mov w0, w28
    mov w1, w25
    bl Lblock
    bl Lat_base
5:  ; CustomHeadLayer: the skull, else what is in the head slot
    add x24, x19, #EN_EQUIP+4*SK_SIZE
    cbnz w26, 6f
    add x24, x24, #SK_SIZE
    bl Lhead_worn
    cbz w0, 7f
6:  FK s0, 0.84210527
    bl Lmx_scale
    mov w23, #2
    bl Lhead_at
    bl Lat_base
7:  ldr w28, [x20, #E_COUNT]
    sub w28, w28, w27               ; quads behind the shell
    cmp w27, #0
    ccmp w28, #0, #4, ne
    b.eq 9f
    cmp w27, #MAX_SHELL
    b.hi 9f
    lsl x27, x27, #7
    lsl x28, x28, #7
    ldr x23, [x20, #E_OUT]
    sub x23, x23, x27
    sub x23, x23, x28
    ADR x0, em_shell
    mov x1, x23
    mov x2, x27
    bl _memcpy
    mov x0, x23
    add x1, x23, x27
    mov x2, x28
    bl _memmove
    add x0, x23, x28
    ADR x1, em_shell
    mov x2, x27
    bl _memcpy
9:  PRET
; ================================================================ crystal beams, the dying dragon
; game/mobs/dragon.rs crystal_beam, dragon_geometry; dragon/rays.rs; dragon/death_render.rs; game/world/end.rs
; end_crystal_geometry; end_crystal.rs y; entity.wgsl overlays 6, 37, 38
.set CB_ON, EN_EXTRA+4              ; dragon.s, of a crystal: u32 1 = it has a beam
.set CB_AT, EN_EXTRA+8              ; to the middle of this block, i32[3]
.set CB_PIECES, 16                  ; 32 blocks each: the picture starts again there
.set LAY_DISSOLVE, 1<<8             ; world.metal EL_DISSOLVE, only with LAY_SKIN
.set RAY_CAP, 360                   ; quads: 180 a dragon at the very end
.zerofill __DATA,__bss,em_rays,RAY_CAP*128,4
.zerofill __DATA,__bss,em_nrays,4,2
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _drg_healer, 0
    WEAKFN _ent_in_box, 0
    WEAKFN _ent_by_id, 0
.text

; Lcrystal_y(s0 age) -> s0: how high it hovers
Lcrystal_y:
    FK s1, 0.2
    fmul s0, s0, s1
    stp x29, x30, [sp, #-16]!
    MSIN s0, s0
    ldp x29, x30, [sp], #16
    fmov s1, #0.5
    fmadd s0, s0, s1, s1
    fmadd s0, s0, s0, s0
    FK s1, 0.4
    FK s2, -1.4
    fmadd s0, s0, s1, s2
    ret

; Lcrystal_beam(x0 const f32[6], s0 time): a tube of eight sides, dark and thin at one end. The first three floats say
; where it starts, from where the entity x19 is drawn and two blocks lower than it does, the others how far it goes
Lcrystal_beam:
    ENTER 224                       ; 0 ring f32[9][2], 80 {grey, grey}[CB_PIECES]
    mov x21, x0
    fmov s11, s0
    ldp s8, s9, [x21, #12]
    ldr s10, [x21, #20]
    fmul s0, s8, s8
    fmadd s13, s10, s10, s0         ; level
    fmadd s12, s9, s9, s13
    fsqrt s13, s13
    fsqrt s12, s12
    fcmp s12, #0.0
    b.le 9f
    bl Lplace
    ldp s0, s1, [x21]
    ldr s2, [x21, #8]
    fmov s3, #2.0
    fadd s1, s1, s3
    bl Lmx_move
    fmov s0, s10
    fmov s1, s8
    bl _atan2f
    FK s1, 1.5707964
    fadd s0, s0, s1
    fneg s0, s0
    bl Lmx_ry
    fmov s0, s13
    fmov s1, s9
    bl _atan2f
    FK s1, 1.5707964
    fadd s0, s0, s1
    fneg s0, s0
    bl Lmx_rx
    ; the ring
    movi d0, #0
    fmov s1, #0.75
    stp s0, s1, [sp]
    mov w22, #1
1:  scvtf s0, w22
    FK s1, 0.7853982
    fmul s0, s0, s1
    bl ___sincosf_stret
    fmov s2, #0.75
    fmul s0, s0, s2
    fmul s1, s1, s2
    add x9, sp, x22, lsl #3
    stp s0, s1, [x9]
    add w22, w22, #1
    cmp w22, #9
    b.lo 1b
    ; v runs from -time / 100 on, a picture is 32 blocks long
    FK s0, -0.01
    fmul s0, s11, s0
    frintm s1, s0
    fsub s14, s0, s1                ; v at the start, 0..1
    FK s1, 0.03125
    fmadd s15, s12, s1, s14         ; and at the end
    ADR x24, em_gq
    mov w22, #0                     ; piece
    add x23, sp, #80
2:  scvtf s16, w22
    fcmp s16, s15
    b.pl 5f
    fmov s17, #1.0
    fadd s17, s16, s17
    fmax s18, s14, s16              ; its two ends
    fmin s19, s15, s17
    fmov s7, #31.0
    fmov s6, #1.0
    fadd s7, s7, s6
    fsub s20, s18, s14
    fmul s20, s20, s7               ; z
    fsub s21, s19, s14
    fmul s21, s21, s7
    fmin s21, s21, s12
    fsub s18, s18, s16
    fsub s19, s19, s16
    FK s4, 0.8
    FK s5, 0.2
    MOV32 w9, 0x437F0000            ; 255
    fmov s3, w9
    fdiv s22, s20, s12
    fdiv s23, s21, s12
    fmul s0, s22, s3
    fmul s1, s23, s3
    fcvtas w9, s0
    fcvtas w10, s1
    stp w9, w10, [x23], #8
    fmadd s22, s22, s4, s5          ; radius
    fmadd s23, s23, s4, s5
    movi d24, #0
    mov x9, sp
    mov w10, #8
3:  ldp s0, s1, [x9], #8
    ldp s2, s3, [x9]
    fmov s4, #0.125
    fadd s25, s24, s4
    fmul s26, s0, s22
    fmul s27, s1, s22
    stp s26, s27, [x24]
    stp s20, s24, [x24, #8]
    fmul s26, s0, s23
    fmul s27, s1, s23
    stp s18, s26, [x24, #16]
    stp s27, s21, [x24, #24]
    stp s24, s19, [x24, #32]
    fmul s26, s2, s23
    fmul s27, s3, s23
    stp s26, s27, [x24, #40]
    stp s21, s25, [x24, #48]
    fmul s26, s2, s22
    fmul s27, s3, s22
    stp s19, s26, [x24, #56]
    stp s27, s20, [x24, #64]
    stp s25, s18, [x24, #72]
    stp wzr, w10, [x24, #QD_NORMAL]     ; not looked at
    str wzr, [x24, #QD_NORMAL+8]
    fmov s24, s25
    add x24, x24, #QD_SIZE
    subs w10, w10, #1
    b.ne 3b
    add w22, w22, #1
    cmp w22, #CB_PIECES
    b.lo 2b
5:  ADR x0, em_hmr
    ADR x1, em_hpt
    ADR x2, em_gq
    lsl w3, w22, #3
    bl Lmr_one
    ADR x0, em_hmr
    bl Lset_model
    CSTR x0, "end_crystal/end_crystal_beam"
    bl Ltexture
    mov x1, x0
    ldr x25, [x20, #E_OUT]
    ldr w26, [x20, #E_COUNT]
    mov w0, #-1
    mov w2, #0xff
    mov w3, #1
    bl Ldraw
    ldr w9, [x20, #E_COUNT]
    subs w26, w9, w26               ; from black to white
    b.eq 9f
    add x23, sp, #80
    mov w22, #0
6:  lsr w9, w22, #3
    add x9, x23, x9, lsl #3
    ldp w10, w11, [x9]
    mov w12, #0x0101
    movk w12, #1, lsl #16
    mul w10, w10, w12
    mul w11, w11, w12
    orr w10, w10, #0xff000000
    orr w11, w11, #0xff000000
    str w10, [x25, #EV_COLOR]
    str w11, [x25, #EV_SIZE+EV_COLOR]
    str w11, [x25, #2*EV_SIZE+EV_COLOR]
    str w10, [x25, #3*EV_SIZE+EV_COLOR]
    add x25, x25, #4*EV_SIZE
    add w22, w22, #1
    cmp w22, w26
    b.lo 6b
9:  LEAVE

; Lcrystal_target: the beam of a crystal x19 (EN copy) that points somewhere
Lcrystal_target:
    ENTER 32
    ADR x9, em_src
    ldr x24, [x9]
    ldr w9, [x24, #CB_ON]
    cbz w9, 9f
    VLD s0, AGE
    bl Lcrystal_y
    fmov s8, s0
.irp i, 0, 1, 2
    ldr w9, [x24, #CB_AT+4*\i]
    scvtf d0, w9
    fmov d1, #0.5
    fadd d0, d0, d1
    ldr d1, [x24, #EN_POS+8*\i]
    fsub d0, d0, d1
    fcvt s1, d0
    str s1, [sp, #4*\i]
  .if \i == 1
    fcvt d2, s8
    fsub d0, d0, d2
  .endif
    fneg d0, d0
    movi d1, #0
    fadd d0, d0, d1                 ; no -0: straight down it would turn the tube by half
    fcvt s0, d0
    str s0, [sp, #12+4*\i]
.endr
    VLD s0, AGE
    mov x0, sp
    bl Lcrystal_beam
9:  LEAVE

; Ldragon_beam: from the dragon x19 to the crystal that heals it
Ldragon_beam:
    ENTER 32
    ADR x9, em_src
    ldr x0, [x9]
    bl _drg_healer
    cbnz x0, 1f
    bl Lfar_healer
    cbz x0, 9f
1:  mov x24, x0
    VLD s9, PART
    ldr w9, [x24, #EN_AGE]
    scvtf s0, w9
    fadd s0, s0, s9
    bl Lcrystal_y
    fcvt d10, s0
    fcvt d9, s9
    stp xzr, xzr, [sp]
    add x9, x19, #EN_PREV
.irp i, 0, 1, 2
    ldr d0, [x9, #8*\i]
    ldr d1, [x19, #EN_POS+8*\i]
    fsub d1, d1, d0
    fmadd d0, d1, d9, d0
    ldr d1, [x24, #EN_POS+8*\i]
  .if \i == 1
    fadd d1, d1, d10
  .endif
    fsub d1, d1, d0
    fcvt s1, d1
    str s1, [sp, #12+4*\i]
.endr
    VLD s0, AGE
    mov x0, sp
    bl Lcrystal_beam
9:  LEAVE

; Lfar_healer(x19 EN copy) -> x0 EN* or 0: a server's dragon has no DR. The client looks for the nearest crystal within 32
; blocks of its box itself (nearest_crystal_to), here every ten ticks where Horizon draws one in ten
.set FH_CAP, 256
.zerofill __DATA,__bss,em_heal,16,3   ; i32 dragon, tick of the last look, crystal
Lfar_healer:
    ENTER 48+FH_CAP*8
    mov x0, #0
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    ADR x22, em_heal
    ldp w9, w10, [x22]
    ldr w11, [x19, #EN_ID]
    ldr w12, [x19, #EN_AGE]
    cmp w9, w11
    b.ne 1f
    sub w13, w12, w10
    cmp w13, #10
    b.lo 7f
1:  stp w11, w12, [x22]
    str wzr, [x22, #8]
    ldr x0, [x19, #EN_LEVEL]
    cbz x0, 9f
    MOV64 x9, 0x4044000000000000    ; 40: 8 and 32
    fmov d3, x9
    fmov d4, #31.0
    fmov d5, #1.0
    fadd d4, d4, d5
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d6, d0, d3
    fsub d7, d1, d4
    stp d6, d7, [sp]
    fsub d6, d2, d3
    fadd d7, d0, d3
    stp d6, d7, [sp, #16]
    fadd d6, d1, d3
    fadd d7, d2, d3
    stp d6, d7, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #FH_CAP
    bl _ent_in_box
    mov w23, w0
    cbz w23, 7f
    ADR x24, em_crystal
    ldr w9, [x24]
    cbnz w9, 2f
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    add w9, w0, #1
    str w9, [x24]
2:  sub w24, w9, #1
    add x9, sp, #48
    MOV64 x10, 0x7ff0000000000000
    fmov d7, x10
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
3:  ldr x10, [x9], #8
    ldr w11, [x10, #EN_TYPE]
    cmp w11, w24
    b.ne 4f
    ldp d3, d4, [x10, #EN_POS]
    ldr d5, [x10, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    fcmp d3, d7
    b.pl 4f
    fmov d7, d3
    ldr w11, [x10, #EN_ID]
    str w11, [x22, #8]
4:  subs w23, w23, #1
    b.ne 3b
7:  ldr w0, [x22, #8]
    cbz w0, 8f
    bl _ent_by_id
    b 9f
8:  mov x0, #0
9:  LEAVE
.zerofill __DATA,__bss,em_crystal,4,2  ; its entity type and one

; Ldragon_rays(s0 how far it is dying, 0..1): E_MX = where they come from. Added to the picture, only in a frame of the
; world. Each ray is a pyramid without a floor, white where it starts, magenta and gone where it ends
Ldragon_rays:
.ifdef FP_RAYS
    ENTER 64                        ; 0 LR, 32 angles f32[6]
    ADR x9, em_fr
    ldr w9, [x9, #FR_ON]
    cbz w9, 9f
    fmov s8, s0
    FK s1, 0.8
    movi d9, #0
    fcmp s8, s1
    b.le 1f
    fsub s0, s8, s1
    FK s1, 0.2
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s9, s0, s1
1:  fmov s1, #1.0
    fsub s0, s1, s9
    MOV32 w9, 0x437F0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzu w26, s0
    lsl w26, w26, #24
    orr w26, w26, #0x00ffffff
    fmadd s0, s8, s8, s8
    MOV32 w9, 0x41F00000            ; half of 60
    fmov s1, w9
    fmul s0, s0, s1
    fcvtms w22, s0
    cmp w22, #0
    b.le 9f
    mov x0, sp
    mov x1, #432
    bl _lr_seed
    ADR x9, em_nrays
    ldr w23, [x9]
    ADR x24, em_rays
    add x24, x24, x23, lsl #7
2:  cmp w23, #RAY_CAP-3
    b.hi 8f
    add x21, sp, #32
    mov w25, #6
3:  mov x0, sp
    bl _lr_float
    FK s1, 6.2831855
    fmul s0, s0, s1
    str s0, [x21], #4
    subs w25, w25, #1
    b.ne 3b
    add x21, sp, #32
    ldr s0, [x21]
    bl Lmx_rx
    ldr s0, [x21, #4]
    bl Lmx_ry
    ldr s0, [x21, #8]
    bl Lmx_rz
    ldr s0, [x21, #12]
    bl Lmx_rx
    ldr s0, [x21, #16]
    bl Lmx_ry
    ldr s0, [x21, #20]
    FK s1, 1.5707964
    fmadd s0, s8, s1, s0
    bl Lmx_rz
    mov x0, sp
    bl _lr_float
    fmov s1, #20.0
    fmov s2, #5.0
    fmadd s10, s0, s1, s2
    fmov s1, #10.0
    fmadd s10, s9, s1, s10          ; length
    mov x0, sp
    bl _lr_float
    fmov s1, #2.0
    fmov s2, #1.0
    fmadd s11, s0, s1, s2
    fmadd s11, s9, s1, s11          ; width
    add x9, x20, #E_MX
    ldp q16, q17, [x9]
    ldp q18, q19, [x9, #32]
    FK s0, 0.8660254
    fmul s0, s0, s11
    fmla v19.4s, v17.4s, v10.s[0]   ; at the far end: v20 left, v21 right, v22 bottom
    fmov s1, #0.5
    fmul s1, s1, s11
    mov v20.16b, v19.16b
    fmls v20.4s, v18.4s, v1.s[0]
    mov v21.16b, v20.16b
    fmls v20.4s, v16.4s, v0.s[0]
    fmla v21.4s, v16.4s, v0.s[0]
    mov v22.16b, v19.16b
    fmla v22.4s, v18.4s, v11.s[0]
    ldr q23, [x9, #48]
.macro RAYV i, v, col
    str d\v, [x24, #\i*EV_SIZE+EV_X]
    mov w9, v\v\().s[2]
    str w9, [x24, #\i*EV_SIZE+EV_Z]
    str xzr, [x24, #\i*EV_SIZE+EV_U]
    stp wzr, \col, [x24, #\i*EV_SIZE+EV_LAYER]
    str wzr, [x24, #\i*EV_SIZE+EV_LIGHT]
.endm
    MOV32 w10, 0x00FF00FF
.irp s, 0, 1, 2
    RAYV 0, 23, w26
  .if \s == 0
    RAYV 1, 20, w10
    RAYV 2, 21, w10
    RAYV 3, 21, w10
  .elseif \s == 1
    RAYV 1, 21, w10
    RAYV 2, 22, w10
    RAYV 3, 22, w10
  .else
    RAYV 1, 22, w10
    RAYV 2, 20, w10
    RAYV 3, 20, w10
  .endif
    add x24, x24, #4*EV_SIZE
.endr
    add w23, w23, #3
    subs w22, w22, #1
    b.ne 2b
8:  ADR x9, em_nrays
    str w23, [x9]
9:  LEAVE
.else
    ret
.endif

; Ldissolve(x0 EV* first, w1 quads, x2 XR* the skin, x3 XR* the mask): what was drawn is dropped where its alpha is below the
; mask's. EV_LIGHT from bit 16 on: how many cells of 64 texels the mask lies to the right and below, each and 32, its page
Ldissolve:
    cbz w1, 9f
    ldr d0, [x3, #XR_UV]
    ldr d1, [x2, #XR_UV]
    fsub v0.2s, v0.2s, v1.2s
    movi v1.2s, #0x42, lsl #24      ; 32
    fmul v0.2s, v0.2s, v1.2s
    fcvtas v0.2s, v0.2s
    fmov w9, s0
    mov w10, v0.s[1]
    add w9, w9, #32
    add w10, w10, #32
    orr w9, w9, w10, lsl #6
    ldrb w10, [x3, #XR_LAYER]
    orr w9, w9, w10, lsl #12
1:  mov w11, #4
2:  ldr w10, [x0, #EV_LAYER]
    orr w10, w10, #LAY_DISSOLVE
    str w10, [x0, #EV_LAYER]
    strh w9, [x0, #EV_LIGHT+2]
    add x0, x0, #EV_SIZE
    subs w11, w11, #1
    b.ne 2b
    subs w1, w1, #1
    b.ne 1b
9:  ret
; ================================================================ leads
; game/entities/leads.rs leash_ends, leash_geometry, player_rope_hold; mobs/leash.rs; mobs/camel.rs leash_offset;
; horizon-client-gameplay/src/leads.rs flight_offset
;   _entm_leash(EN*, w1 network id of who holds its lead, 0 nobody, -1 the own player)
;       told once, when it changes. The holder need not be there yet, and nothing has to be told when one of them goes
;   _entm_leashed(const EN*) -> w0 that id
; Knots are entities (Lobj_knot). Who ties, breaks, pulls and saves a lead is not here
.set LS_ID, 0
.set LS_BY, 4
.set LS_UUID, 8                     ; its first half: ids come again in another world
.set LS_SIZE, 16
.set LS_CAP, 1024
.set RK_YF, 0                       ; f32 how high it is tied: this much of its eye height
.set RK_ZF, 4                       ; f32 how far ahead: of its width
.set RK_QUAD, 8                     ; f32[4] createQuadLeashOffsets front, front_back, left_right, up. All 0: none
.set RK_FLAGS, 24                   ; 1 of its height, not of its eyes'; 2 turned as its yaw; 4 a camel
.set RK_NAMES, 32                   ; names, an empty one ends them
.set RK_SIZE, 40
.set LEADSTEPS, 24
.zerofill __DATA,__bss,em_leash,LS_CAP*LS_SIZE,4
.zerofill __DATA,__bss,em_nleash,4,2
.zerofill __DATA,__bss,em_rope0,24,3    ; f64[3] where the mob is: what follows is relative to it
.zerofill __DATA,__bss,em_hands,8,3     ; const HS* of the last _hand_tick
.zerofill __DATA,__bss,em_ropet,24,3    ; i32[5] type and one: player, happy_ghast, ghast, leash_knot, mannequin
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _view_body, 0
    .globl _ent_eye_y
    .weak_definition _ent_eye_y
    .p2align 2
_ent_eye_y:                         ; entity.s
    ldr d0, [x0, #EN_POS+8]
    ldr s1, [x0, #EN_HEIGHT]
    fcvt d1, s1
    fadd d0, d0, d1
    ret
.text

.macro ROPE yf, zf, a, b, c, d, flags, names:vararg
    .section __TEXT,__const
lrope\@:
    .irp n, \names
    .asciz "\n"
    .endr
    .byte 0
    .section __DATA,__const
    .float \yf, \zf, \a, \b, \c, \d
    .long \flags, 0
    .quad lrope\@
.endm
.section __DATA,__const
.p2align 3
t_rope:
    ROPE 0.75, 0.5, 0, 0, 0, 0, 0, llama, trader_llama
    ROPE 0.6, 0.4, 0, 0, 0, 0, 0, wolf, pig, rabbit, strider
    ROPE 0.6, 0.1, 0, 0, 0, 0, 0, allay
    ROPE 0.5, 0.2, 0, 0, 0, 0, 0, bee
    ROPE 0.5, 0.4, 0, 0, 0, 0, 0, parrot, ocelot
    ROPE 0.55, 0.4, 0, 0, 0, 0, 0, fox
    ROPE 0.875, 0.4, 0, 0, 0, 0, 0, iron_golem
    ROPE 0.75, 0.4, 0, 0, 0, 0, 0, snow_golem
    ROPE 0.75, 0, 0, 0, 0, 0, 0, copper_golem
    ROPE 0.5, 0, 0, 0, 0, 0, 1, sulfur_cube
    ROPE 0, 0, 0, 0, 0, 0, 0, happy_ghast
    ROPE 1, 0.4, 0.04, 0.41, 0.18, 0.73, 0, donkey, mule, zombie_horse
    ROPE 1, 0.4, 0.04, 0.52, 0.23, 0.87, 0, horse, skeleton_horse
    ROPE 1, 0.4, -0.01, 0.63, 0.38, 1.15, 0, sniffer
    ROPE 0, 0.56, 0.02, 0.48, 0.25, 0.82, 4, camel, camel_husk
t_ropeboat:                         ; names that end in _boat or _raft
    ROPE 0.88, 0.64, 0, 0.64, 0.382, 0.88, 3
t_ropeany:
    ROPE 1, 0.4, 0, 0, 0, 0, 0
.section __TEXT,__const
.p2align 2
t_ropeghast:                        ; getQuadLeashHolderOffsets: happy ghast, ghast
    .float -0.03125, 0.4375, 0.46875, 0.03125
    .float 0, 0.5, 0.5, 0
t_ropet:
    .asciz "minecraft:player"
    .asciz "minecraft:happy_ghast"
    .asciz "minecraft:ghast"
    .asciz "minecraft:leash_knot"
    .asciz "minecraft:mannequin"
.text
.p2align 2

; Lleash_row(x0 const EN*) -> x9 its LS or 0. Leaf, clobbers x9-x13
Lleash_row:
    ADR x9, em_nleash
    ldr w10, [x9]
    ADR x9, em_leash
    ldr w11, [x0, #EN_ID]
    ldr x12, [x0, #EN_UUID]
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w13, [x9, #LS_ID]
    add x9, x9, #LS_SIZE
    cmp w13, w11
    b.ne 1b
    ldur x13, [x9, #LS_UUID-LS_SIZE]
    cmp x13, x12
    b.ne 1b
    sub x9, x9, #LS_SIZE
    ret
2:  mov x9, #0
    ret

FN _entm_leashed
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lleash_row
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #LS_BY]
1:  ldp x29, x30, [sp], #16
    ret

FN _entm_leash
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, em_leash
    ADR x22, em_nleash
    bl Lleash_row
    cbz x9, 2f
    str w20, [x9, #LS_BY]
    cbnz w20, 9f
    ldr w10, [x22]                  ; the last one takes its place
    sub w10, w10, #1
    str w10, [x22]
    add x10, x21, x10, lsl #4
    ldr q0, [x10]
    str q0, [x9]
    b 9f
2:  cbz w20, 9f
    ldr w10, [x22]
    cmp w10, #LS_CAP
    b.lo 5f
    mov w23, #0                     ; full: those whose mob is gone make room
    mov w24, #0
3:  add x25, x21, x23, lsl #4
    ldr w0, [x25, #LS_ID]
    bl _ent_by_id
    cbz x0, 4f
    ldr x9, [x0, #EN_UUID]
    ldr x10, [x25, #LS_UUID]
    cmp x9, x10
    b.ne 4f
    ldr q0, [x25]
    add x9, x21, x24, lsl #4
    str q0, [x9]
    add w24, w24, #1
4:  add w23, w23, #1
    cmp w23, #LS_CAP
    b.lo 3b
    str w24, [x22]
    mov w10, w24
    cmp w10, #LS_CAP
    b.hs 9f
5:  add w11, w10, #1
    str w11, [x22]
    add x9, x21, x10, lsl #4
    ldr w11, [x19, #EN_ID]
    ldr x12, [x19, #EN_UUID]
    stp w11, w20, [x9]
    str x12, [x9, #LS_UUID]
9:  LEAVE

; Lrope_kind(x0 name with its namespace) -> x0 RK*
Lrope_kind:
    ENTER
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x19, x19, x0, eq
    ADR x20, t_rope
    ADR x21, t_ropeboat
1:  cmp x20, x21
    b.hs 4f
    ldr x22, [x20, #RK_NAMES]
2:  ldrb w9, [x22]
    cbz w9, 3f
    mov x0, x19
    mov x1, x22
    bl _strcmp
    cbz w0, 8f
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    b 2b
3:  add x20, x20, #RK_SIZE
    b 1b
4:  mov x0, x19
    bl _strlen
    ADR x20, t_ropeany
    cmp x0, #5
    b.lo 8f
    add x9, x19, x0
    ldur w9, [x9, #-4]
    MOV32 w10, 0x74616f62           ; "boat"
    MOV32 w11, 0x74666172           ; "raft"
    cmp w9, w10
    ccmp w9, w11, #4, ne
    csel x20, x21, x20, eq
8:  mov x0, x20
    LEAVE

; Lholds_quad(x19 const EN*) -> w0 one it holds hangs on four leads (HappyGhast.notifyLeashHolder)
Lholds_quad:
    ENTER
    ldr w21, [x19, #EN_ID]
    ADR x22, em_leash
    ADR x9, em_nleash
    ldr w23, [x9]
1:  cbz w23, 8f
    sub w23, w23, #1
    ldr w9, [x22, #LS_BY]
    add x22, x22, #LS_SIZE
    cmp w9, w21
    b.ne 1b
    ldur w0, [x22, #LS_ID-LS_SIZE]
    bl _ent_by_id
    cbz x0, 1b
    ldr x9, [x0, #EN_UUID]
    ldur x10, [x22, #LS_UUID-LS_SIZE]
    cmp x9, x10
    b.ne 1b
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #1024
    b.hs 1b
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 1b
    sub w9, w9, #1
    ADR x10, t_species
    mov w11, #SP_SIZE
    umaddl x9, w9, w11, x10
    ldr x0, [x9, #SP_NAME]
    bl Lrope_kind
    ldr w9, [x0, #RK_QUAD+4]        ; front_back: 0 only where there are none
    cbz w9, 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lrope_at(x0 const EN*) -> d0 d1 d2 where it is now, from em_rope0 on. Leaf, clobbers x9, d3-d7
Lrope_at:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    add x9, x0, #EN_PREV
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    VLD s6, PART
    fcvt d6, s6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmadd d0, d0, d6, d3
    fmadd d1, d1, d6, d4
    fmadd d2, d2, d6, d5
    ADR x9, em_rope0
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    ret

; Lrope_sc(s0 degrees) -> d0 the sine, d1 the cosine
Lrope_sc:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    fcvt d0, s0
    MOV64 x9, 0x3f91df46a2529d39    ; pi / 180
    fmov d1, x9
    fmul d0, d0, d1
    str d0, [sp, #16]
    bl _cos
    str d0, [sp, #24]
    ldr d0, [sp, #16]
    bl _sin
    ldr d1, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; Lrope_turn(x0 const EN*, w1 bit 1: by its yaw, not its body's) -> d0 d1 sine and cosine of how it is turned
Lrope_turn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr s0, [x0, #EN_PBODYYAW]
    ldr s1, [x0, #EN_BODYYAW]
    tbz w1, #1, 1f
    ldr s0, [x0, #EN_PYAW]
    ldr s1, [x0, #EN_YAW]
1:  bl Lrot_lerp
    bl Lrope_sc
    ldp x29, x30, [sp], #16
    ret

; TURN x, z, s, c: a point turned by a yaw, rot_y(v, -yaw). Clobbers d6, d7
.macro TURN x, z, s, c
    fmul d6, \x, \c
    fmsub d6, \z, \s, d6
    fmul d7, \z, \c
    fmadd d7, \x, \s, d7
    fmov \x, d6
    fmov \z, d7
.endm

; Lrope_corners(x0 const EN*, x1 const f32[4], x2 f64 out[4][3], w3 bit 1: by its yaw)
Lrope_corners:
    ENTER
    mov x19, x0
    mov x22, x1
    mov x21, x2
    mov w1, w3
    bl Lrope_turn
    fmov d8, d0
    fmov d9, d1
    mov x0, x19
    bl Lrope_at
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
    ldr s3, [x19, #EN_WIDTH]
    ldr s4, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fcvt d4, s4
    ldp s0, s1, [x22]
    ldp s2, s5, [x22, #8]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d5, s5
    fmul d13, d0, d3                ; front
    fmul d14, d1, d3                ; front_back
    fmul d15, d2, d3                ; left_right
    fmadd d11, d5, d4, d11
    fneg d16, d15
    fadd d17, d13, d14
    fsub d18, d13, d14
.irp n, 0, 1, 2, 3
.if \n < 2
    fmov d0, d16
.else
    fmov d0, d15
.endif
.if (\n == 0) || (\n == 3)
    fmov d2, d17
.else
    fmov d2, d18
.endif
    TURN d0, d2, d8, d9
    fadd d0, d0, d10
    fadd d2, d2, d12
    stp d0, d11, [x21, #\n*24]
    str d2, [x21, #\n*24+16]
.endr
    LEAVE

; Lrope_eye(x0 const EN*) -> d0 its eye height
Lrope_eye:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr d0, [x0, #EN_POS+8]
    str d0, [sp, #16]
    bl _ent_eye_y
    ldr d1, [sp, #16]
    fsub d0, d0, d1
    fcvt s0, d0                     ; it is a f32
    fcvt d0, s0
    ldp x29, x30, [sp], #32
    ret

; Lrope_camel(x0 const EN*) -> d0 how high a camel is tied: body_anchor_y in front, less 0.2 of its scale
; ED_D1, ED_D2, ED_D3: when it began to sit down, to sit, to stand up, its age then and one
Lrope_camel:
    ldr w9, [x0, #EN_FLAGS]
    fmov s1, #1.0
    FK s2, 0.6
    FK s3, 0.375
    FK s4, 0.09375
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne            ; its scale
    fcsel s3, s4, s3, ne
    ldr s0, [x0, #EN_HEIGHT]
    fcvt d0, s0
    fcvt d3, s3
    fsub d0, d0, d3
    FK s2, 1.43
    fmul s2, s1, s2                 ; standing
    FK s3, 0.2
    fmul s1, s1, s3
    fsub s3, s2, s1                 ; how far it goes down
    fsub s4, s2, s3                 ; sitting
    ldr w10, [x0, #EN_AGE]
    add w10, w10, #1
    ldr w9, [x0, #ED_D1]
    cbnz w9, 2f
    ldr w9, [x0, #ED_D3]
    cbnz w9, 3f
    ldr w9, [x0, #ED_D2]
    cbz w9, 9f
    fcvt d4, s4
    fadd d0, d0, d4
    b 9f
2:  sub w10, w10, w9                ; sits down: 28 ticks to the knees, 12 more
    fmov s5, #0.5
    fmsub s5, s5, s3, s2
    mov w11, #28
    mov w12, #12
    fmov s16, s2
    fmov s17, s5
    fmov s18, s4
    b 4f
3:  sub w10, w10, w9                ; stands up: 24, then 28
    FK s5, 0.6
    fmsub s5, s5, s3, s2
    mov w11, #24
    mov w12, #28
    fsub s16, s4, s2
    fsub s17, s4, s5
    movi d18, #0
4:  cmp w10, #0
    csel w10, w10, wzr, gt
    subs w9, w10, w11
    b.lt 5f
    cmp w9, w12
    csel w10, w9, w12, lt
    mov w11, w12
    fmov s16, s17
    fmov s17, s18
5:  scvtf s6, w10
    scvtf s7, w11
    fdiv s6, s6, s7
    fsub s17, s17, s16
    fmadd s16, s6, s17, s16
    fcvt d16, s16
    fadd d0, d0, d16
9:  fcvt d1, s1
    fsub d0, d0, d1
    ret

; Lrope_hand(x0 const EN* of a player) -> d0 d1 d2 where its hand holds a lead: Player.getRopeHoldPosition
Lrope_hand:
    ENTER
    mov x19, x0
    ldr w22, [x19, #ED_FLAGS]
    VLD s10, PART
    ldr s0, [x19, #EN_PITCH]        ; from the new one half way to the old one
    ldr s1, [x19, #EN_PPITCH]
    fsub s1, s1, s0
    fmov s2, #0.5
    fmul s2, s10, s2
    fmadd s0, s1, s2, s0
    bl Lrope_sc
    fmov d8, d0
    fmov d9, d1
    MOV64 x9, 0x3fcc28f5c28f5c29    ; 0.22
    fmov d11, x9
    tbnz w22, #DF_LEFTY, 1f
    fneg d11, d11                   ; the right hand
1:  tbnz w22, #DF_C, 2f              ; it glides
    tst w22, #1<<DF_SPIN
    b.ne 2f
    tbnz w22, #DF_A, 5f            ; it swims or crawls
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d12, s0
    fmov d1, #1.0
    fsub d12, d12, d1
    MOV64 x9, 0x3fb1eb851eb851ec    ; 0.07
    fmov d13, x9
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SNEAK
    b.eq 7f
    MOV64 x9, 0xbfc999999999999a    ; -0.2
    fmov d13, x9
    b 7f
    ; it flies: the hand hangs back from where it goes, flight_offset
2:  MOV64 x9, 0xbfbc28f5c28f5c29    ; -0.11
    fmov d12, x9
    MOV64 x9, 0x3feb333333333333    ; 0.85
    fmov d13, x9
    ldr s0, [x19, #EN_YAW]
    ldr s1, [x19, #EN_PYAW]
    fsub s0, s0, s1
    fmadd s0, s0, s10, s1
    bl Lrope_sc
    fneg d0, d0                     ; it looks to d0 d1
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fmul d4, d2, d2
    fmadd d4, d3, d3, d4
    fcmp d4, #0.0
    b.le 6f
    fsqrt d4, d4
    fmul d5, d2, d1
    fmsub d5, d3, d0, d5            ; the side
    fmul d6, d2, d0
    fmadd d6, d3, d1, d6
    fdiv d0, d6, d4
    fcmp d5, #0.0
    b.eq 6f
    fmov d1, #1.0
    fmov d2, #-1.0
    fcsel d14, d1, d2, gt
    fmin d0, d0, d1
    fmax d0, d0, d2
    bl _acos
    fcvt s0, d0
    fcvt d0, s0
    fmul d14, d0, d14
    fmov d0, d14
    bl _cos
    fmov d15, d0
    fmov d0, d14
    bl _sin                         ; zRot(-a): x c - y s, y c + x s
    fmul d1, d11, d15
    fmsub d1, d12, d0, d1
    fmul d2, d12, d15
    fmadd d12, d11, d0, d2
    fmov d11, d1
    b 6f
5:  MOV64 x9, 0x3fc999999999999a    ; it swims
    fmov d12, x9
    MOV64 x9, 0xbfc3333333333333    ; -0.15
    fmov d13, x9
6:  fmul d0, d12, d9                ; xRot(-pitch): y c - z s, z c + y s
    fmsub d0, d13, d8, d0
    fmul d1, d13, d9
    fmadd d13, d12, d8, d1
    fmov d12, d0
7:  ldr s0, [x19, #EN_PBODYYAW]
    ldr s1, [x19, #EN_BODYYAW]
    fsub s1, s1, s0
    fmadd s0, s1, s10, s0
    bl Lrope_sc
    fmov d2, d0
    fmov d3, d1
    TURN d11, d13, d2, d3
    mov x0, x19
    bl Lrope_at
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    LEAVE

; Lrope_own -> w0 1, d0 d1 d2 the own player's hand
Lrope_own:
    ENTER
    VLD s0, PART
    bl _view_body
    cbz x0, 1f
    bl Lrope_hand
    b 8f
1:  ADR x9, em_player               ; through its eyes: LocalPlayer.getRopeHoldPosition
    ldr x19, [x9]
    mov w0, #0
    cbz x19, 9f
    ldr s0, [x19, #PL_PITCH]        ; Entity.turn moves the old angles with the new ones
    bl Lrope_sc
    MOV64 x9, 0xbfe3333333333333    ; -0.6
    fmov d2, x9
    MOV64 x9, 0x3fd3333333333333    ; 0.3
    fmov d3, x9
    fmul d4, d2, d1
    fmsub d9, d3, d0, d4
    fmul d4, d3, d1
    fmadd d10, d2, d0, d4
    MOV64 x9, 0x3fd8f5c28f5c28f6    ; 0.39
    fmov d8, x9
    ADR x9, em_hands
    ldr x9, [x9]
    cbz x9, 2f
    ldr w9, [x9, #HS_FLAGS]
    tbnz w9, #0, 3f                 ; HF_LEFT
2:  fneg d8, d8
3:  ldr s0, [x19, #PL_YAW]
    bl Lrope_sc
    fmov d2, d0
    fmov d3, d1
    TURN d8, d10, d2, d3
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    fadd d9, d9, d0
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldp d3, d4, [x19, #PL_PREV]
    ldr d5, [x19, #PL_PREV+16]
    VLD s6, PART
    fcvt d6, s6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmadd d0, d0, d6, d3
    fmadd d1, d1, d6, d4
    fmadd d2, d2, d6, d5
    ADR x9, em_rope0
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
8:  mov w0, #1
9:  LEAVE

; Lrope: the lead of the mob or boat that was drawn. x19 = EN copy, x20 = em
.set RP_A, 0                        ; f64[4][3] where they begin, from em_rope0 on
.set RP_B, 96                       ; and end
.set RP_SIZE, 192
Lrope:
    ENTER RP_SIZE
    ADR x9, em_nleash
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, em_fr
    ldr w9, [x9, #FR_ON]
    cbz w9, 9f
    ADR x9, em_src
    ldr x19, [x9]                   ; as the game has it
    mov x0, x19
    bl Lleash_row
    cbz x9, 9f
    ldr w21, [x9, #LS_BY]
    ADR x22, em_ropet
    ldr w9, [x22]
    cbnz w9, 2f
    ADR x23, t_ropet
    mov w24, #0
1:  mov x0, x23
    bl _ent_find
    add w0, w0, #1
    str w0, [x22, x24, lsl #2]
    mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    add w24, w24, #1
    cmp w24, #5
    b.lo 1b
2:  ADR x9, em_rope0
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    mov x0, x19
    bl Lrope_at
    ADR x9, em_rope0
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ldr x9, [x20, #E_SP]
    ldr x0, [x9, #SP_NAME]
    bl Lrope_kind
    mov x23, x0
    mov w26, #1                     ; how many, and whether they sag
    ; who holds it
    cmn w21, #1
    b.eq 5f
    mov w0, w21
    bl _ent_by_id
    cbz x0, 9f
    mov x24, x0
    ldr w9, [x24, #EN_TYPE]
    add w9, w9, #1
    ldp w10, w11, [x22]
    ldp w12, w13, [x22, #8]
    ldr w14, [x22, #16]
    cmp w9, w10
    ccmp w9, w14, #4, ne
    b.eq 4f
    cmp w9, w13
    b.eq 3f
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.ne 6f
    ldr s0, [x23, #RK_QUAD+4]
    fcmp s0, #0.0
    b.eq 6f
    ; four straight ones to the corners of a ghast
    ADR x1, t_ropeghast
    add x10, x1, #16
    cmp w9, w11
    csel x1, x1, x10, eq
    mov x0, x24
    add x2, sp, #RP_B
    mov w3, #0
    bl Lrope_corners
    mov x0, x19
    add x1, x23, #RK_QUAD
    mov x2, sp
    ldr w3, [x23, #RK_FLAGS]
    bl Lrope_corners
    mov w26, #4
    b 8f
3:  ADR x9, em_rope0                ; a knot is in the middle of its block
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d2, d2, d6
    MOV64 x9, 0x3fe2666666666666    ; 0.375 + 0.2
    fmov d6, x9
    fadd d1, d1, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    b 7f
4:  mov x0, x24
    bl Lrope_hand
    b 7f
5:  bl Lrope_own
    cbz w0, 9f
    b 7f
6:  mov x0, x24                     ; Entity.getRopeHoldPosition
    bl Lrope_eye
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    fmov d1, x9
    fmul d8, d0, d1
    mov x0, x24
    bl Lrope_at
    fadd d1, d1, d8
7:  stp d0, d1, [sp, #RP_B]
    str d2, [sp, #RP_B+16]
    ; where the mob is tied
    ldr w24, [x23, #RK_FLAGS]
    mov x0, x19
    tbnz w24, #2, 71f
    bl Lrope_eye
    tbz w24, #0, 70f
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d0, s0
70: ldr s1, [x23, #RK_YF]
    fcvt d1, s1
    fmul d8, d0, d1
    b 72f
71: bl Lrope_camel
    fmov d8, d0
72: mov x0, x19
    mov w1, w24
    bl Lrope_turn
    ldr s2, [x23, #RK_ZF]
    ldr s3, [x19, #EN_WIDTH]
    fmul s2, s2, s3
    fcvt d2, s2
    movi d3, #0
    TURN d3, d2, d0, d1
    stp d3, d8, [sp, #RP_A]
    str d2, [sp, #RP_A+16]
8:  ; the light half way between that at both ends
    mov x0, sp
    bl Lrope_light
    mov w24, w0
    add x0, sp, #RP_B
    bl Lrope_light
    lsr w9, w0, #4
    add w9, w9, w24, lsr #4
    lsr w9, w9, #1
    and w10, w0, #15
    and w11, w24, #15
    add w10, w10, w11
    lsr w10, w10, #1
    orr w24, w10, w9, lsl #4
    mov w25, #0
81: mov w9, #24
    umull x9, w25, w9
    add x0, sp, x9
    add x1, x0, #RP_B
    cmp w26, #1
    cset w2, eq
    mov w3, w24
    bl Lrope_strip
    add w25, w25, #1
    cmp w25, w26
    b.lo 81b
9:  LEAVE

; Lrope_light(x0 const f64[3] from em_rope0 on) -> w0 sky << 4 | block
Lrope_light:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ADR x9, em_rope0
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_light
    and w0, w0, #255
    ldp x29, x30, [sp], #16
    ret

; Lrope_strip(x0 const f64[3] from, x1 to, w2 1: it sags, w3 light): two bands crossed, 24 pieces dark and light in turn.
; Seen from both sides without a second face: entities are not culled
Lrope_strip:
    ENTER
    mov w21, w2
    mov w14, w3
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fcvt s8, d3                     ; how far it goes
    fcvt s9, d4
    fcvt s10, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ADR x9, em_at
    ldp s3, s4, [x9]
    ldr s5, [x9, #8]
    fadd s11, s0, s3                ; from where, seen from the camera
    fadd s12, s1, s4
    fadd s13, s2, s5
    fmul s0, s8, s8
    fmadd s0, s10, s10, s0
    fsqrt s0, s0
    FK s1, 1e-6
    fmaxnm s0, s0, s1
    FK s1, 0.025
    fdiv s0, s1, s0
    fmul s14, s10, s0               ; across it
    fmul s15, s8, s0
    movi v20.2d, #0
    movi v21.2d, #0
    movi v22.2d, #0
    movi v23.2d, #0
    mov w13, #LAY_SOLID
    mov w22, #0                     ; the band
1:  FK s2, 0.05
    movi d3, #0
    cmp w22, #0
    fcsel s4, s2, s3, eq            ; one leans to one side, one to the other
    fcsel s5, s3, s2, eq
    fneg s6, s14
    movi v24.2d, #0
    mov v24.s[0], v6.s[0]
    mov v24.s[1], v4.s[0]
    mov v24.s[2], v15.s[0]
    fneg s6, s15
    movi v25.2d, #0
    mov v25.s[0], v14.s[0]
    mov v25.s[1], v5.s[0]
    mov v25.s[2], v6.s[0]
    mov w23, #0
2:  scvtf s0, w23
    fmov s1, #24.0
    fdiv s0, s0, s1                 ; how far along
    fmul s1, s9, s0
    cbz w21, 3f
    fmul s1, s1, s0
    fcmp s9, #0.0
    b.gt 3f
    fmov s2, #1.0
    fsub s2, s2, s0
    fmul s2, s2, s2
    fmsub s1, s9, s2, s9
3:  fmadd s2, s8, s0, s11
    fadd s3, s1, s12
    fmadd s4, s10, s0, s13
    movi v26.2d, #0
    mov v26.s[0], v2.s[0]
    mov v26.s[1], v3.s[0]
    mov v26.s[2], v4.s[0]
    mov v16.16b, v27.16b            ; what was the end
    mov v17.16b, v28.16b
    fadd v27.4s, v26.4s, v24.4s
    fadd v28.4s, v26.4s, v25.4s
    cbz w23, 4f
    mov v18.16b, v28.16b
    mov v19.16b, v27.16b
    sub w9, w23, #1                 ; (0.5, 0.4, 0.3), 0.7 of it every other time
    eor w9, w9, w22
    MOV32 w12, 0xff4c667f
    MOV32 w10, 0xff354759
    tst w9, #1
    csel w12, w10, w12, eq
    fmov s4, #1.0
    bl Lemit
4:  add w23, w23, #1
    cmp w23, #LEADSTEPS
    b.ls 2b
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    LEAVE
; ================================================================ the mob in a spawner, the item in a vault
; SpawnerRenderer, TrialSpawnerRenderer, VaultRenderer, OminousItemSpawnerRenderer. Horizon: horizon-client/src
; game/mobs/spawner.rs spawner_geometry, mobs/spawner.rs display_pose, display_mob; game/blocks/vault.rs vault_geometry;
; game/mobs/ominous_item_spawner/mod.rs ominous_item_spawner_geometry. What they show and how far it has turned comes
; from trial.s. The mob is a real entity, read from the spawner's data by entsave.s, in a level of its own where nothing
; ticks. It is made when its spawner is first drawn and again when the data is another.
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _trial_shown, -1
    WEAKFN _trial_vault_item, 0
    WEAKFN _entsave_summon, 0
    WEAKFN _entsave_forget, 0
.text

; CG: a spawner and its mob
.set CG_POS, 0                      ; i32[3]
.set CG_USED, 12                    ; u32 frame it was last drawn in
.set CG_LVL, 16                     ; LVL*
.set CG_DATA, 24                    ; a copy of its SpawnData, 0 = free
.set CG_LEN, 32                     ; u32
.set CG_ID, 36                      ; i32
.set CG_EN, 40                      ; EN* or 0: nothing can be made of it
.set CG_SIZE, 48
.set CG_N, 64                       ; as many in one frame, further ones are empty
.zerofill __DATA,__bss,em_cg,CG_SIZE*CG_N,3
.zerofill __DATA,__bss,em_cglvl,LVL_SIZE,4  ; the level they are in: the spawner's, with other entities
.zerofill __DATA,__bss,em_cagemx,64,4
.zerofill __DATA,__bss,em_cagep,8,3     ; f32[16] what stands for the entity's own place while it is drawn, or 0

; Lcg_drop(x0 CG*): its mob goes
Lcg_drop:
    ENTER
    mov x19, x0
    ldr x9, [x19, #CG_DATA]
    cbz x9, 2f
    ldr x21, [x19, #CG_EN]
    cbz x21, 1f
    ldr w0, [x19, #CG_ID]
    bl _ent_by_id
    cmp x0, x21
    b.ne 1f
    bl _entsave_forget
1:  ldr x0, [x19, #CG_DATA]
    bl _free
2:  stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    stp xzr, xzr, [x19, #32]
    LEAVE
; Lcg_clear: all of them
Lcg_clear:
    ENTER
    ADR x19, em_cg
    mov w20, #CG_N
1:  mov x0, x19
    bl Lcg_drop
    add x19, x19, #CG_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; Lkey_is(x0 const NV*, x1 cstr) -> w0 1 when the tag has that key
Lkey_is:
    ENTER
    mov x19, x0
    mov x21, x1
    mov x0, x1
    bl _strlen
    ldr w9, [x19, #NV_KEYLEN]
    cmp w0, w9
    mov w0, #0
    b.ne 9f
    mov x0, x21
    ldr x1, [x19, #NV_KEY]
    mov x2, x9
    bl _memcmp
    cmp w0, #0
    cset w0, eq
9:  LEAVE

; Lcaged(x0 const BE*, x1 its SpawnData, a compound's payload, w2 bytes) -> x0 EN* or 0
.set CD_NW, 0
.set CD_NV, 32
.set CD_ENT, CD_NV+NV_SIZE
.set CD_NI, CD_ENT+NV_SIZE
.set CD_SIZE, CD_NI+NI_SIZE
Lcaged:
    ENTER CD_SIZE
    mov x21, x0
    mov x22, x1
    mov w23, w2
    ADR x9, em_slframe
    ldr w27, [x9]
    ADR x24, em_cg
    mov x26, x24                    ; the one that was not drawn for the longest time
    mov w25, #CG_N
1:  ldr x9, [x24, #CG_DATA]
    cbz x9, 2f
    ldr x9, [x24, #CG_LVL]
    ldr x10, [x21, #BE_LEVEL]
    ldr x11, [x24, #CG_POS]
    ldr x12, [x21, #BE_POS]
    ldr w13, [x24, #CG_POS+8]
    ldr w14, [x21, #BE_POS+8]
    cmp x9, x10
    ccmp x11, x12, #0, eq
    ccmp w13, w14, #0, eq
    b.eq 3f
2:  ldr w9, [x24, #CG_USED]
    ldr w10, [x26, #CG_USED]
    cmp w9, w10
    csel x26, x24, x26, lo
    add x24, x24, #CG_SIZE
    subs w25, w25, #1
    b.ne 1b
    mov x24, x26
    ldr x9, [x24, #CG_DATA]
    cbz x9, 4f
    ldr w9, [x24, #CG_USED]
    mov x0, #0
    cmp w9, w27
    b.eq 9f
    b 4f
3:  ldr w9, [x24, #CG_LEN]
    cmp w9, w23
    b.ne 4f
    ldr x0, [x24, #CG_DATA]
    mov x1, x22
    mov x2, x23
    bl _memcmp
    cbz w0, 7f
4:  mov x0, x24
    bl Lcg_drop
    add x0, x23, #8
    bl _malloc
    cbz x0, 9f
    str x0, [x24, #CG_DATA]
    str w23, [x24, #CG_LEN]
    mov x1, x22
    mov x2, x23
    bl _memcpy
    ldr x9, [x21, #BE_LEVEL]
    ldr x10, [x21, #BE_POS]
    ldr w11, [x21, #BE_POS+8]
    str x9, [x24, #CG_LVL]
    str x10, [x24, #CG_POS]
    str w11, [x24, #CG_POS+8]
    ; its entity without a place, an id of its own and riders: they are not drawn
    add x10, x22, x23
    stp x22, x10, [sp, #CD_NV+NV_PTR]
    mov w9, #10
    str w9, [sp, #CD_NV+NV_TYPE]
    add x0, sp, #CD_ENT
    add x1, sp, #CD_NV
    CSTR x2, "entity"
    bl _nbtr_get
    cmp w0, #10
    b.ne 7f
    mov x0, sp
    bl _nbtw_init
    add x0, sp, #CD_NI
    add x1, sp, #CD_ENT
    bl _nbtr_iter
5:  add x0, sp, #CD_NI
    add x1, sp, #CD_NV
    bl _nbtr_next
    cbz w0, 6f
.irp k, Pos, UUID, Passengers
    add x0, sp, #CD_NV
    CSTR x1, "\k"
    bl Lkey_is
    cbnz w0, 5b
.endr
    ldr x1, [sp, #CD_NV+NV_KEY]
    sub x1, x1, #3                  ; its type and the key's length
    ldr x2, [sp, #CD_NV+NV_END]
    sub x2, x2, x1
    mov x0, sp
    bl _nbtw_raw
    b 5b
6:  mov x0, sp
    CSTR x1, "Pos"
    mov w2, #6
    mov w3, #3
    bl _nbtw_list
.rept 3
    mov x0, sp
    mov x1, #0
    movi d0, #0
    bl _nbtw_double
.endr
    mov x0, sp
    bl _nbtw_end
    ldp x9, x10, [sp, #CD_NW]       ; NW_BUF, NW_LEN
    add x10, x9, x10
    stp x9, x10, [sp, #CD_NV+NV_PTR]
    mov w9, #10
    str w9, [sp, #CD_NV+NV_TYPE]
    ldr x1, [x21, #BE_LEVEL]
    ADR x0, em_cglvl
    ldr x28, [x0, #LVL_ENTS]
    cbz x1, 61f
    mov x2, #LVL_SIZE
    bl _memcpy
61: ADR x0, em_cglvl
    str x28, [x0, #LVL_ENTS]
    add x1, sp, #CD_NV
    bl _entsave_summon
    cmn x0, #1
    csel x0, xzr, x0, eq
    str x0, [x24, #CG_EN]
    cbz x0, 62f
    ldr w9, [x0, #EN_ID]
    str w9, [x24, #CG_ID]
62: mov x0, sp
    bl _nbtw_free
7:  str w27, [x24, #CG_USED]
    ldr x22, [x24, #CG_EN]
    mov x0, #0
    cbz x22, 9f
    ldr w0, [x24, #CG_ID]           ; the entities of a world that was left are gone
    bl _ent_by_id
    cmp x0, x22
    b.eq 9f
    str xzr, [x24, #CG_EN]
    mov x0, x24
    bl Lcg_drop
    mov x0, #0
9:  LEAVE

; Lcage_be(x0 {FP*, EV *out, const EMC*, u32 quads that fit}), w23 BK2_SPAWNER or BK2_VAULT, x19 the BE, x20 = em,
; s8 the partial tick, d16-d18 its corner -> w0 quads
Lcage_be:
    ENTER 32
    mov x21, x0
    stp d16, d17, [sp]
    str d18, [sp, #16]
    mov x0, x19
    cmp w23, #BK2_VAULT
    b.eq 5f
    bl _trial_shown
    tbnz w0, #31, 8f
    fsub d2, d1, d0                 ; not the short way round, as there
    fcvt d3, s8
    fmadd d0, d2, d3, d0
    fcvt s9, d0
    mov x0, x19
    bl Lcaged
    cbz x0, 8f
    mov x24, x0
    ldr w9, [x24, #EN_TYPE]
    cmp w9, #1024
    b.hs 8f
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 8f
    sub w9, w9, #1
    ADR x10, t_species
    mov w11, #SP_SIZE
    umaddl x23, w9, w11, x10
    str x23, [x20, #E_SP]
    ADR x9, em_src
    str x24, [x9]
    bl 9f
    MOVE 0.5, 0.4, 0.5
    fmov s0, s9
    bl Lmx_ry_d
    MOVE 0, -0.2, 0
    SPIN x, -0.5235988              ; 30 degrees
    ldp s0, s1, [x24, #EN_WIDTH]    ; and height
    fmov s2, #1.0
    fmax s0, s0, s1
    fmax s0, s0, s2
    FK s1, 0.53125
    fdiv s0, s1, s0
    bl Lmx_scale
    ADR x0, em_cagemx
    bl Lmx_push
    ADR x0, em_cagemx
    ADR x9, em_cagep
    str x0, [x9]
    bl Lsetup
    ADR x9, em_gl                   ; neither an outline nor a name, a shadow, flames or a beam
    str wzr, [x9, #GL_ON]
    ldr w9, [x23, #SP_FLAGS]
    tbz w9, #6, 1f                  ; SF1_OBJECT
    ldr x9, [x23, #SP_POSE]
    blr x9
    b 2f
1:  bl Lliving
2:  ADR x9, em_cagep
    str xzr, [x9]
    ldr w0, [x20, #E_COUNT]
    LEAVE
5:  bl _trial_vault_item
    cbz x0, 8f
    mov x24, x0
    fmov s9, s0
    fmov s10, s1
    bl 9f
    ADR x19, em_en                  ; an entity that is nothing but this stack
    str x19, [x20, #E_EN]
    str wzr, [x20, #E_FLAGS]
    ADR x9, em_src
    str x19, [x9]
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    ldp q0, q1, [x24]
    stp q0, q1, [x19, #EN_STACK]
    MOVE 0.5, 0.4, 0.5
    fmov s0, s9
    fmov s1, s10
    bl Lrot_lerp
    bl Lmx_ry_d
    bl Lstack_shown
    ldr w0, [x20, #E_COUNT]
    LEAVE
8:  mov w0, #0
    LEAVE
9:  mov x3, x19                     ; Lbegin with what the caller got
    ldp x0, x1, [x21]
    ldr x4, [x21, #16]
    ldr w2, [x21, #24]
    fmov s0, s8
    ldp d16, d17, [sp]
    ldr d18, [sp, #16]
    b Lbegin

; Lstack_shown: the stack of x19, as many of it as an item on the ground shows, at E_MX
Lstack_shown:
    ENTER
    add x0, x19, #EN_STACK
    mov w1, #CTX_GROUND
    bl Litem_layers
    cbz w0, 9f
    mov w23, w0
    bl Litem_box
    mov w0, w23
    fmov s0, s9
    bl Lcluster
9:  LEAVE

; ominous_item_spawner: the item over an ominous trial. It grows for 50 ticks and turns by 40 degrees each. In a world of
; our own trial.s counts its ticks (OI_AGE), on a server play.s does
.set HANG_AGE, EN_EXTRA+8           ; i64, trial.s OI_AGE
PFN Lobj_hanging
    ldr x9, [x20, #E_FP]
    ldp d3, d4, [x9, #FP_CAMX]
    ldr d5, [x9, #FP_CAMZ]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    mov w9, #4096
    scvtf d1, w9
    fcmp d0, d1
    b.ge 9f
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 9f
    mov w9, #0xff
    str w9, [x20, #E_LIGHT]
    str w9, [x20, #E_PLAIN]
    ldr w9, [x19, #HANG_AGE]
    scvtf s8, w9
    VLD s0, AGE
    fadd s8, s8, s0
    FK s1, 50.0
    fmin s0, s8, s1
    fdiv s0, s0, s1
    bl Lmx_scale
    FK s0, 40.0
    fmul s0, s8, s0
    FK s1, 360.0
    fdiv s2, s0, s1
    frintm s2, s2
    fmsub s0, s2, s1, s0
    bl Lmx_ry_d
    bl Lstack_shown
9:  PRET

; ================================================================ text, block and item displays
; horizon-client/src/game/entities/text_displays.rs block_item_display_geometry, text_display_geometry, display_light,
; display_sight, has_special_model; text_display.rs Lines, draw; game/entities/minecarts.rs block_model_vertices,
; default_block_tint, special_block_model; horizon-client-render/src/mesher.rs default_color; horizon-client/src/shadows.rs
; display_caster; game/interface/entity_culling/mod.rs entity_view_scale. What a display is comes from display.s.
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _disp_shown, 0
    WEAKFN _cl_opt_i, 0
.p2align 2
.globl _cl_opt_d
.weak_definition _cl_opt_d
_cl_opt_d:
    movi d0, #0
    ret
.text
.set DL_LINES, 256                  ; lines of one text
.set DH_CAP, 1024                   ; quads of one line
.set DR_CAP, 512                    ; displays with something that blends
; DR: what one text display adds to the lists that blend
.set DR_ORDER, 0                    ; u64
.set DR_FIRST, 8                    ; u32 quad in em_dq
.set DR_COUNT, 12
.set DR_THROUGH, 16                 ; u32 1 = over everything
.set DR_SIZE, 24
.zerofill __DATA,__bss,em_dsp,DSH_SIZE,4        ; the display being drawn
.zerofill __DATA,__bss,em_dspen,8,3             ; the caller's EN* em_dsp is about, 0 = not in view
.zerofill __DATA,__bss,em_dbe,256,4             ; the block entity a special model believes in
.zerofill __DATA,__bss,em_dba,BA_SIZE,4
.zerofill __DATA,__bss,em_alone,4,2             ; 1 = there is none: BlockAnim::default
.zerofill __DATA,__bss,em_dscale,4,2            ; f32 view scale of this frame, 0 = not asked yet
.zerofill __DATA,__bss,em_grass,4,2             ; 0xFFRRGGBB, 0 = not read yet
.zerofill __DATA,__bss,em_dl,DL_LINES*WL_SIZE,3
.zerofill __DATA,__bss,em_dw,DL_LINES*4,2       ; u32 their widths
.zerofill __DATA,__bss,em_dhv,DH_CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,em_dr,DR_CAP*DR_SIZE,3
.zerofill __DATA,__bss,em_ndr,8,2               ; how many of them, quads in em_dq
.section __DATA,__data
.p2align 2
em_nsign: .float 1                  ; -1 under a mirrored matrix: Lshade's normal is that of the corners
.text

; Lobj_display: x19 EN copy, x20 em
Lobj_display:
    ENTER
    ADR x21, em_dsp
    ADR x22, em_src
    ldr x22, [x22]
    ADR x9, em_dspen
    str xzr, [x9]
    ADR x9, em_cagep                    ; in a spawner: Horizon shows only mobs there
    ldr x9, [x9]
    cbnz x9, 9f
    movi d1, #0
    movi d2, #0
    ldr x9, [x20, #E_EMC]
    cbz x9, 1f
    ldp s1, s2, [x9]
1:  VLD s0, PART
    mov x0, x22
    mov x1, x21
    bl _disp_shown
    cbz w0, 9f
    ldr w9, [x21, #DSH_FINITE]
    cbz w9, 9f
    ; Display.shouldRenderAtSqrDistance
    ldr x9, [x20, #E_FP]
    ldp d1, d2, [x9, #FP_CAMX]
    ldr d3, [x9, #FP_CAMZ]
    ldp d8, d9, [x21, #DSH_POS]
    ldr d10, [x21, #DSH_POS+16]
    fsub d11, d8, d1
    fsub d12, d9, d2
    fsub d13, d10, d3
    fmul d14, d11, d11
    fmadd d14, d12, d12, d14
    fmadd d14, d13, d13, d14
    bl Lview_scale
    fcvt d0, s0
    ldr s1, [x21, #DSH_RANGE]
    fcvt d1, s1
    mov w9, #64
    scvtf d2, w9
    fmul d1, d1, d2
    fmul d1, d1, d0
    fmul d1, d1, d1
    fcmp d14, d1
    b.pl 9f
    ADR x9, em_dspen
    str x22, [x9]
    ; where it is: Lbegin put the matrix where the entity belongs
    ADR x9, em_fr
    stp d8, d9, [x9, #FR_POS]
    str d10, [x9, #FR_POS+16]
    fcvt s0, d11
    fcvt s1, d12
    fcvt s2, d13
    movi v4.4s, #0
    mov v4.s[0], v0.s[0]
    mov v4.s[1], v1.s[0]
    mov v4.s[2], v2.s[0]
    ldp q0, q1, [x21, #DSH_MX]
    ldp q2, q3, [x21, #DSH_MX+32]
    fadd v3.4s, v3.4s, v4.4s
    add x9, x20, #E_MX
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    fmov s5, #1.0
    mov v4.s[3], v5.s[0]
    ADR x9, em_at
    str q4, [x9]
    CROSS v4, v1, v2, v5, v6            ; mirrored?
    fmul v4.4s, v4.4s, v0.4s
    mov v4.s[3], wzr
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fmov s5, #1.0
    fmov s6, #-1.0
    fcmp s4, #0.0
    fcsel s5, s6, s5, mi
    ADR x9, em_nsign
    str s5, [x9]
    ; display_light
    ldr w9, [x21, #DSH_BRIGHT]
    cmn w9, #1
    b.eq 2f
    ubfx w0, w9, #4, #4
    ubfx w10, w9, #20, #4
    orr w0, w0, w10, lsl #4
    b 3f
2:  fcvtms w0, d8
    fcvtms w1, d9
    fcvtms w2, d10
    bl _world_get_light
    and w0, w0, #0xff
3:  str w0, [x20, #E_LIGHT]
    str w0, [x20, #E_PLAIN]
    ; display_outline: glow_color_override before the team's colour, never around a text
    ldr w23, [x21, #DSH_KIND]
    ADR x9, em_gl
    cmp w23, #DK_TEXT
    b.ne 4f
    str wzr, [x9, #GL_ON]
    bl Ldisp_text
    b 8f
4:  ldr w0, [x21, #DSH_GLOW]
    cmn w0, #1
    b.eq 5f
    bl Lrgb
    str w0, [x9, #GL_COLOR]
5:  cmp w23, #DK_BLOCK
    b.ne 6f
    bl Ldisp_block
    b 8f
6:  ldp w9, w10, [x19, #EN_STACK]       ; an item, half a turn round
    cbz w9, 8f
    cmp w10, #0
    b.le 8f
    SPIN y, 3.1415927
    add x0, x19, #EN_STACK
    ldr w1, [x21, #DSH_CTX]
    sub w1, w1, #1                      ; 0: as it is, _model_item's 9
    mov w9, #9
    cmp w1, w9
    csel w1, w1, w9, lo
    bl Litem_layers
    ldr w1, [x20, #E_PLAIN]
    bl Lil_draw
8:  ADR x9, em_nsign
    fmov s0, #1.0
    str s0, [x9]
9:  LEAVE

; Lview_scale -> s0 entity_view_scale: render distance / 8, 1 to 2.5, times the option
Lview_scale:
    ENTER
    ADR x21, em_dscale
    ldr s0, [x21]
    fcmp s0, #0.0
    b.gt 9f
    CSTR x0, "entityDistanceScaling"
    bl _cl_opt_d
    fcvt s8, d0
    CSTR x0, "renderDistance"
    bl _cl_opt_i
    scvtf s1, w0
    fmov s2, #8.0
    fdiv s1, s1, s2
    fmov s2, #1.0
    fmaxnm s1, s1, s2
    fmov s3, #2.5
    fminnm s1, s1, s3
    fmul s0, s1, s8
    fcmp s0, #0.0
    fcsel s0, s0, s2, gt                ; nobody to ask
    str s0, [x21]
9:  LEAVE

; Ldisp_block: x21 em_dsp. The block's model, and what its block entity's renderer adds to it
Ldisp_block:
    ENTER 80
    ldr w22, [x21, #DSH_STATE]
    cmp w22, #0
    b.le 9f
    mov x0, sp
    bl Lmx_push
    mov w0, w22
    ldr w1, [x20, #E_PLAIN]
    bl Lblock_front
    mov w0, w22
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    mov w0, w24
    bl Lbekind
    mov w23, w0
    cmp w23, #BK2_NONE
    b.eq 9f
    cmp w23, #BK2_BELL
    b.eq 3f
    cmp w23, #BK2_SIGN
    b.lo 2f
    cmp w23, #BK2_SKULL
    b.lo 9f
    cmp w23, #BK2_LECTERN
    b.eq 9f
    cmp w23, #BK2_SPAWNER
    b.hs 9f
    ADR x19, em_dbe                     ; STANDALONE_POS, BlockAnim::default, no words of its own, partial 0
    mov w9, #0x7fffffff
    stp w9, w9, [x19, #BE_POS]
    str w9, [x19, #BE_POS+8]
    str w22, [x19, #BE_STATE]
    ADR x25, em_alone
    mov w9, #1
    str w9, [x25]
    ADR x26, em_lvl
    ldr x26, [x26]
    VLD s8, PART
    VST wzr, PART
    ADR x9, em_bearg
    ldrb w1, [x9, w24, uxtw]
    mov w0, w23
    bl Lbe_more
    VST s8, PART
    str wzr, [x25]
    ADR x9, em_lvl
    str x26, [x9]
    b 9f
2:  mov w0, w22                         ; a chest or shulker box, shut
    movi d0, #0
    bl Lchest_state
    b 9f
3:  VST wzr, A                          ; a bell at rest
    mov w9, #-1
    str w9, [x19, #ED_D0]
    CSTR x0, "bell#main"
    CSTR x1, "bell/bell_body"
    mov w2, #-1
    mov w3, #LF_PLAIN
    ADR x4, Lpose_bell
    bl Lobj
9:  mov x0, sp
    bl Lmx_pop
    LEAVE

; Ltint_default(w0 a biome's TINT_*) -> w0 0xRRGGBB: default_color without a level, -1 for water
Ltint_default:
    ENTER 32
    cmp w0, #TINT_FOLIAGE
    b.eq 1f
    cmp w0, #TINT_DRYFOLIAGE
    b.eq 2f
    cmp w0, #TINT_LILYPAD
    b.eq 3f
    cmp w0, #TINT_GRASS
    b.ne 8f
    ADR x21, em_grass                   ; grass_color(0.5, 1.0) of the packs' map
    ldr w0, [x21]
    cbnz w0, 7f
    MOV32 w22, 0xFFFF00FF               ; no map
    CSTR x0, "assets/minecraft/textures/colormap/grass.png"
    mov x1, sp
    bl _assets_read
    cbz x0, 5f
    mov x23, x0
    ldr x1, [sp]
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    mov x24, x0
    mov x0, x23
    bl _free
    cbz x24, 5f
    ldp w9, w10, [sp, #8]
    mul w9, w9, w10
    mov w10, #127 << 8 | 127            ; (1 - 0.5) * 255 across, (1 - 0.5 * 1.0) * 255 down
    cmp w10, w9
    b.hs 4f
    ldr w22, [x24, w10, uxtw #2]        ; red lowest
    rev w22, w22
    lsr w22, w22, #8
    orr w22, w22, #0xff000000
4:  mov x0, x24
    bl _free
5:  str w22, [x21]
    mov w0, w22
7:  and w0, w0, #0xffffff
    LEAVE
1:  MOV32 w0, 0x48B518
    LEAVE
2:  MOV32 w0, 0x5C3C32
    LEAVE
3:  MOV32 w0, 0x71C35C
    LEAVE
8:  mov w0, #-1
    LEAVE

; Ldisp_text: x21 em_dsp. Lines::split, Lines::pose, draw and what text_display_geometry does with it
Ldisp_text:
    ENTER
    ldr x22, [x21, #DSH_TEXT]
    cbz x22, 9f
    ldr x22, [x22]                      ; CT_TEXT
    cbz x22, 9f
    ldrb w9, [x22]
    cbz w9, 9f
    mov x0, x22
    ldr w1, [x21, #DSH_LINEW]
    cmp w1, #0
    csel w1, w1, wzr, gt
    mov w2, #DL_LINES
    ADR x3, em_dl
    bl _text_wrap
    mov w23, w0
    cbz w23, 9f
    mov w24, #0                         ; the widest
    mov w25, #0
    ADR x26, em_dl
    ADR x27, em_dw
1:  mov x0, x26
    bl _text_line_width
    str w0, [x27, w25, uxtw #2]
    cmp w0, w24
    csel w24, w0, w24, hi
    add x26, x26, #WL_SIZE
    add w25, w25, #1
    cmp w25, w23
    b.lo 1b
    scvtf s8, w24
    mov w9, #10
    mul w9, w9, w23
    sub w9, w9, #1
    scvtf s9, w9
    SPIN y, 3.1415927
    FK s0, -0.025
    bl Lmx_scale
    fmov s0, #0.5
    fmov s1, #1.0
    fmsub s0, s8, s0, s1
    fneg s1, s9
    movi d2, #0
    bl Lmx_move
    add x9, x20, #E_MX
    ldp q24, q25, [x9]
    ldp q26, q27, [x9, #32]
    CROSS v0, v25, v24, v1, v2          ; the way its corners go round: culled from behind
    fmul v0.4s, v0.4s, v27.4s
    mov v0.s[3], wzr
    faddp v0.4s, v0.4s, v0.4s
    faddp s0, v0.2s
    fcmp s0, #0.0
    b.pl 9f
    ldr w28, [x21, #DSH_FLAGS]
    mov w24, #LAY_BARE
    tbnz w28, #1, 2f                    ; DTF_THROUGH
    mov w24, #0
    MOV32 w10, 0x3F7FFF00               ; TEXT_POLYGON_OFFSET: 1 - 2^-16 of the way to the camera, the same place on
    dup v0.4s, w10                      ; the screen
.irp r, 24, 25, 26, 27
    fmul v\r\().4s, v\r\().4s, v0.4s
.endr
    stp q24, q25, [x9]
    stp q26, q27, [x9, #32]
2:  ldrb w22, [x21, #DSH_OPAC]
    ldr w9, [x21, #DSH_BACK]
    tbz w28, #2, 3f                     ; DTF_DEFBACK
    ADR x9, em_fr
    ldr w9, [x9, #EO_BACK]
    lsl w9, w9, #24
3:  mov w25, w9
    ; what blends: the background, and all of it when it is not solid or over everything
    ADR x26, em_ndr
    ldp w27, w9, [x26]
    mov w10, #DQ_CAP
    sub w10, w10, w9
    cmp w27, #DR_CAP
    csel w10, w10, wzr, lo
    ADR x11, em_fr
    ldr w11, [x11, #FR_ON]
    cmp w11, #0
    csel w10, w10, wzr, ne
    ADR x11, em_dq
    add x9, x11, x9, lsl #7
    bl Ltarget
    lsr w9, w25, #24
    cmp w9, #26                         ; the shader drops what is fainter than 0.1
    b.lo 4f
    mov w0, w25
    bl Ldisp_back
4:  cmp w22, #255
    cset w9, eq
    bic w9, w9, w28, lsr #1             ; solid
    str w9, [x21, #DSH_FINITE]          ; free by now
    cbnz w9, 5f
    bl Ldisp_lines
5:  bl Luntarget
    cbz w0, 6f
    bl Ldisp_keep
6:  ldr w9, [x21, #DSH_FINITE]
    cbz w9, 9f
    bl Ldisp_lines
9:  LEAVE

; Ldisp_keep(w0 quads): they lie at the end of em_dq. The records stay in the order the displays came. x21 em_dsp
Ldisp_keep:
    ADR x9, em_ndr
    ldp w10, w11, [x9]
    add w12, w10, #1
    add w13, w11, w0
    stp w12, w13, [x9]
    ldr x14, [x21, #DSH_ORDER]
    ldr w15, [x21, #DSH_FLAGS]
    ubfx w15, w15, #1, #1
    ADR x9, em_dr
    mov w12, #DR_SIZE
    umaddl x9, w10, w12, x9
1:  cbz w10, 2f
    ldr x12, [x9, #-DR_SIZE+DR_ORDER]
    cmp x12, x14
    b.ls 2f
    ldp x12, x13, [x9, #-DR_SIZE]
    stp x12, x13, [x9]
    ldr x12, [x9, #-DR_SIZE+16]
    str x12, [x9, #16]
    sub x9, x9, #DR_SIZE
    sub w10, w10, #1
    b 1b
2:  str x14, [x9, #DR_ORDER]
    stp w11, w0, [x9, #DR_FIRST]
    str w15, [x9, #DR_THROUGH]
    ret

; Ldisp_put(x0 EV *to, w1 DR_THROUGH, w2 quads that fit) -> w0 quads: those of the frame, first come first
Ldisp_put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
    ADR x23, em_dr
    ADR x9, em_ndr
    ldr w24, [x9]
1:  subs w24, w24, #1
    b.lt 9f
    ldr w9, [x23, #DR_THROUGH]
    cmp w9, w20
    b.ne 2f
    ldp w9, w10, [x23, #DR_FIRST]
    sub w11, w21, w22
    cmp w10, w11
    csel w25, w10, w11, lo
    ADR x1, em_dq
    add x1, x1, x9, lsl #7
    add x0, x19, x22, lsl #7
    ubfiz x2, x25, #7, #32
    bl _memcpy
    add w22, w22, w25
2:  add x23, x23, #DR_SIZE
    b 1b
9:  mov w0, w22
    LEAVE

; DAT v, x, y: that point of the text, v24-v27 its matrix, v3 its z times v26
.macro DAT v, x, y
    fmla \v\().4s, v24.4s, \x
    fmla \v\().4s, v25.4s, \y
.endm

; Ldisp_back(w0 ARGB; s8 width, s9 height, w24 more layer bits; v24-v27 its matrix)
Ldisp_back:
    stp x29, x30, [sp, #-16]!
    bl Lrgb_alpha
    mov w12, w0
    FK s0, -0.01
    mov v3.16b, v27.16b
    fmla v3.4s, v26.4s, v0.s[0]
    fmov s0, #-1.0                      ; submitTextBackground(-1, -1, width + 1, height + 1)
    fmov s2, #1.0
    fadd s1, s8, s2
    fadd s2, s9, s2
.irp r, 16, 17, 18, 19
    mov v\r\().16b, v3.16b
.endr
    DAT v16, v0.s[0], v0.s[0]
    DAT v17, v0.s[0], v2.s[0]
    DAT v18, v1.s[0], v2.s[0]
    DAT v19, v1.s[0], v0.s[0]
    movi d20, #0
    movi d21, #0
    movi d22, #0
    movi d23, #0
    mov w13, #LAY_SOLID
    orr w13, w13, w24
    ldr w14, [x20, #E_PLAIN]
    fmov s4, #1.0
    bl Lemit
    ldp x29, x30, [sp], #16
    ret
; Lrgb_alpha(w0 ARGB) -> w0 EV_COLOR
Lrgb_alpha:
    rev w0, w0
    ror w0, w0, #8
    ret

; Ldisp_lines: x21 em_dsp, x20 em, s8 width, w22 opacity, w23 lines, w24 more layer bits; E_MX its matrix
Ldisp_lines:
    ENTER
    cmp w22, #26
    b.lo 9f
    ADR x0, em_guikeep
    ADR x1, _gui
    mov x2, #GU_KEPT
    bl _memcpy
    lsl w22, w22, #24
    mov w25, #0
1:  ADR x0, em_dhv
    mov w1, #DH_CAP
    mov w2, #32768
    mov w3, #256
    mov w4, #1
    mov w5, #0
    mov w6, #0
    mov x7, #1
    bl _gui_begin
    ADR x0, em_dl
    mov w9, #WL_SIZE
    umaddl x0, w25, w9, x0
    mov w1, #TX0
    mov w2, #TY0
    orr w3, w22, #0xffffff
    ldr w4, [x21, #DSH_FLAGS]
    and w4, w4, #1                      ; DTF_SHADOW, TF_SHADOW
    bl _text_line
    ADR x9, _gui                        ; GU_NEXT
    ldr x27, [x9]
    ADR x26, em_dhv
    sub x27, x27, x26
    mov w9, #4*HV_SIZE
    udiv x27, x27, x9
    ldr w28, [x21, #DSH_FLAGS]
    and w28, w28, #1
    lsr w9, w27, #1                     ; the first half is the shadow
    cmp w28, #0
    csel w28, w9, wzr, ne
    ; Align
    ADR x9, em_dw
    ldr w9, [x9, w25, uxtw #2]
    scvtf s0, w9
    fsub s0, s8, s0
    fmov s1, #0.5
    fmul s1, s0, s1
    ldr w9, [x21, #DSH_FLAGS]
    tst w9, #DTF_RIGHT
    fcsel s1, s0, s1, ne
    movi d2, #0
    tst w9, #DTF_LEFT
    fcsel s1, s2, s1, ne
    mov w9, #TX0
    scvtf s0, w9
    fsub s13, s1, s0
    mov w9, #10
    mul w9, w9, w25
    sub w9, w9, #TY0
    scvtf s14, w9
    mov w9, #0x3A000000                 ; 1 / GUI_SIDE
    fmov s15, w9
    add x9, x20, #E_MX
    ldp q24, q25, [x9]
    ldp q26, q27, [x9, #32]
    ldr w9, [x21, #DSH_FLAGS]
    movi d12, #0
    tbz w9, #0, 2f
    FK s12, 0.03                        ; SHADOW_DEPTH: the text before its shadow
2:  subs w27, w27, #1
    b.lt 5f
    mov v3.16b, v27.16b
    cbz w28, 3f
    sub w28, w28, #1
    b 4f
3:  fmla v3.4s, v26.4s, v12.s[0]
4:  ldr w9, [x26, #HV_LAYER]
    mov w13, #LAY_SOLID
    mov w10, #LAY_GUI
    tst w9, #HL_GUI
    csel w13, w10, w13, ne
    orr w13, w13, w24
.irp i, 0, 1, 2, 3
    ldp s0, s1, [x26, #\i*HV_SIZE+HV_X]
    fadd s0, s0, s13
    fadd s1, s1, s14
    ldr d5, [x26, #\i*HV_SIZE+HV_U]
    fmul v6.2s, v5.2s, v15.s[0]
  .if \i == 0
    mov v16.16b, v3.16b
    DAT v16, v0.s[0], v1.s[0]
    fmov d20, d6
  .elseif \i == 1
    mov v17.16b, v3.16b
    DAT v17, v0.s[0], v1.s[0]
    fmov d21, d6
  .elseif \i == 2
    mov v18.16b, v3.16b
    DAT v18, v0.s[0], v1.s[0]
    fmov d22, d6
  .else
    mov v19.16b, v3.16b
    DAT v19, v0.s[0], v1.s[0]
    fmov d23, d6
  .endif
.endr
    ldr w12, [x26, #HV_COLOR]
    and w12, w12, #0xffffff
    orr w12, w12, w22
    ldr w14, [x20, #E_PLAIN]
    fmov s4, #1.0
    bl Lemit
    add x26, x26, #4*HV_SIZE
    b 2b
5:  add w25, w25, #1
    cmp w25, w23
    b.lo 1b
    ADR x0, _gui
    ADR x1, em_guikeep
    mov x2, #GU_KEPT
    bl _memcpy
9:  LEAVE

; ================================================================ fishing: the hook, its line, the cast rod
; horizon-client/src/game/items/fishing.rs fishing_geometry, fishing_line, rod_hand_position, rod_hand_offset,
; remote_hook_ends, cast_rod; game/mobs/mob_blocks.rs fishing_cast_item; src/gizmos.rs view_vector; first_person.rs animation
;   _entm_lines(FP*, s0 the option fov in degrees, s1 width / height of the picture)
;       the lines of the hooks that _entm_build drew since _entm_frame, behind what FP_LINES holds. After the block's outline
.set FL_POS, 0                      ; f64[3] the hook
.set FL_OWNER, 24                   ; u32 EN_OWNER
.set FL_PART, 28                    ; f32 partial tick
.set FL_SIZE, 32
.set FL_CAP, 64
.set FL_SEGS, 16
.set FL_OTHER, 4096                 ; LV of the caller there is room for
.zerofill __DATA,__bss,em_fl,FL_CAP*FL_SIZE,3
.zerofill __DATA,__bss,em_nfl,4,2
.zerofill __DATA,__bss,em_flv,(FL_OTHER+FL_CAP*FL_SEGS*2)*LV_SIZE,4
.zerofill __DATA,__bss,em_rod,4,2       ; the fishing rod's item id + 1
.zerofill __DATA,__bss,em_handiv,8,3    ; const IV* of the last _hand_tick
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _fish_of, 0
.section __DATA,__fallback
.globl _xpl_player_id
.weak_definition _xpl_player_id
.p2align 2
    .long 0                         ; the first label of a section is never weak
_xpl_player_id: .long 0x7fffffff    ; explode.s
.section __TEXT,__const
.p2align 2
t_bobber: .float -0.25, -0.25, 0, 0, 1, 0.25, -0.25, 0, 1, 1, 0.25, 0.25, 0, 1, 0, -0.25, 0.25, 0, 0, 0
.text

; Lfish_rod() -> w0 the item id of a fishing rod, -1 none
Lfish_rod:
    ADR x9, em_rod
    ldr w0, [x9]
    cbnz w0, 1f
    stp x29, x30, [sp, #-16]!
    CSTR x0, "minecraft:fishing_rod"
    bl Litem_id
    add w0, w0, #1
    ADR x9, em_rod
    str w0, [x9]
    ldp x29, x30, [sp], #16
1:  sub w0, w0, #1
    ret

; Lcast(x0 const SK* what the main hand holds, w1 hand, w2 id of the player): em_iqx knows that this hand's rod is out
Lcast:
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    bl Lfish_rod
    ldr w9, [x19, #SK_ITEM]
    ldr w10, [x19, #SK_COUNT]
    cmp w10, #0
    ccmp w9, w0, #0, gt
    cset w9, eq                     ; the main hand has the rod
    cmp w9, w21
    b.eq 9f
    mov w0, w22
    bl _fish_of
    cbz x0, 9f
    ADR x9, em_iqx
    ldr w10, [x9]
    orr w10, w10, #4
    str w10, [x9]
9:  LEAVE

; Lthird_cast(w0 hand, x19 EN, x20 em, x24 SK* what it holds): the same for somebody seen from outside
Lthird_cast:
    ENTER
    mov w21, w0
    bl Lfish_rod
    ldr w9, [x24, #SK_ITEM]
    cmp w9, w0
    b.ne 9f
    ldr w22, [x19, #EN_ID]
    VLD s0, PART
    bl _view_body
    cbz x0, 1f
    ADR x9, em_src                  ; the own body has another id than the owner of its hook
    ldr x9, [x9]
    cmp x0, x9
    b.ne 1f
    ADR x9, _xpl_player_id
    ldr w22, [x9]
1:  add x0, x19, #EN_EQUIP
    mov w1, w21
    mov w2, w22
    bl Lcast
9:  LEAVE

Lin_hook:                           ; its words are not flags
    str wzr, [x19, #ED_FLAGS]
    ret
PFN Lobj_bobber                     ; half a block wide, turned to the camera
    ADR x24, em_src
    ldr x24, [x24]
    ldr w23, [x24, #EN_OWNER]
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w9, w23
    b.eq 1f
    mov w0, w23
    bl _ent_by_id
    cbz x0, 9f                      ; nobody holds the rod
1:  ADR x10, em_nfl
    ldr w11, [x10]
    cmp w11, #FL_CAP
    b.hs 2f
    add w12, w11, #1
    str w12, [x10]
    ADR x10, em_fl
    add x10, x10, x11, lsl #5       ; FL_SIZE
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    add x9, x24, #EN_PREV
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    VLD s7, PART
    fcvt d6, s7
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmadd d0, d0, d6, d3
    fmadd d1, d1, d6, d4
    fmadd d2, d2, d6, d5
    stp d0, d1, [x10, #FL_POS]
    str d2, [x10, #FL_POS+16]
    str w23, [x10, #FL_OWNER]
    str s7, [x10, #FL_PART]
2:  bl Lface_camera
    CSTR x0, "fishing/fishing_hook"
    bl Ltexture
    mov x1, x0
    ADR x0, t_bobber
    mov w2, #-1
    ldr w3, [x20, #E_LIGHT]
    bl Lquad
9:  PRET

; Lfish_beside(x0 const EN* whose body, d0 1 the right arm or -1, s1 partial) -> d0 d1 d2 from its eyes to its hand
Lfish_beside:
    ENTER
    mov x19, x0
    fmov d8, d0
    ldr s2, [x19, #EN_PBODYYAW]
    ldr s3, [x19, #EN_BODYYAW]
    fsub s3, s3, s2
    fmadd s0, s3, s1, s2
    FK s1, 0.017453292
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fcvt d10, s0
    fmov d0, d9
    bl _jm_cos
    fcvt d11, s0
    MOV64 x9, 0x3fd6666666666666    ; 0.35
    fmov d1, x9
    fmul d8, d8, d1
    MOV64 x9, 0x3fe999999999999a    ; 0.8
    fmov d3, x9
    fmul d0, d11, d8
    fmadd d0, d10, d3, d0
    fneg d0, d0
    fmul d2, d11, d3
    fmsub d2, d10, d8, d2
    MOV64 x9, 0xbfdccccccccccccd    ; -0.45
    fmov d1, x9
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SNEAK
    b.eq 9f
    fmov d3, #-0.1875
    fadd d1, d1, d3
9:  LEAVE

; Lfish_near(x19 const PL*, x21 const HS* or 0, d8 1 or -1, d9 fov, d10 width / height, s11 partial) -> d0 d1 d2 from the
; eyes to the tip of the rod in the first person: a point of the near plane, turned as the arm swings
Lfish_near:
    ENTER 48
    ldr s0, [x19, #PL_PITCH]
    FK s1, 0.017453292
    fmul s0, s0, s1
    fcvt d12, s0
    ldr s0, [x19, #PL_YAW]
    fneg s0, s0
    fmul s0, s0, s1
    fcvt d13, s0
    fmov d0, d12
    bl _jm_sin
    fmov s14, s0                    ; xs
    fmov d0, d12
    bl _jm_cos
    fmov s15, s0                    ; xc
    fmov d0, d13
    bl _jm_sin
    fmul s0, s0, s15
    fcvt d12, s0                    ; ahead d12 d14 d13
    fmov d0, d13
    bl _jm_cos
    fmul s0, s0, s15
    fcvt d13, s0
    fneg s14, s14
    fcvt d14, s14
    fmul d0, d12, d12
    fmadd d0, d13, d13, d0
    fsqrt d0, d0
    movi d2, #0
    movi d3, #0
    fcmp d0, #0.0
    b.eq 1f
    fdiv d2, d13, d0                ; left d2 0 d3
    fdiv d3, d12, d0
    fneg d3, d3
1:  fmul d4, d14, d3                ; up d4 d5 d6
    fmul d5, d13, d2
    fmsub d5, d12, d3, d5
    fmul d6, d14, d2
    fneg d6, d6
    fmul d0, d4, d4
    fmadd d0, d5, d5, d0
    fmadd d0, d6, d6, d0
    fsqrt d0, d0
    fcmp d0, #0.0
    b.eq 2f
    fdiv d4, d4, d0
    fdiv d5, d5, d0
    fdiv d6, d6, d0
2:  stp d2, d3, [sp]
    stp d4, d5, [sp, #16]
    str d6, [sp, #32]
    fcvt s0, d9
    FK s1, 0.017453292
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    bl _tan
    MOV64 x9, 0x3fa999999999999a    ; 0.05
    fmov d7, x9
    fmul d0, d0, d7                 ; half the height of the near plane
    ldp d2, d3, [sp]
    ldp d4, d5, [sp, #16]
    ldr d6, [sp, #32]
    MOV64 x9, 0xbfb999999999999a    ; -0.1
    fmov d1, x9
    fmul d1, d0, d1
    fmul d0, d0, d10
    FK s16, 0.525
    fcvt d16, s16
    fmul d16, d16, d8
    fmul d0, d0, d16
    fmul d12, d12, d7
    fmul d14, d14, d7
    fmul d13, d13, d7
    fmadd d12, d4, d1, d12
    fmadd d14, d5, d1, d14
    fmadd d13, d6, d1, d13
    fmsub d12, d2, d0, d12
    fmsub d13, d3, d0, d13
    MOV64 x9, 0x408e000000000000    ; 960
    fmov d0, x9
    fdiv d0, d0, d9
    fmul d12, d12, d0
    fmul d14, d14, d0
    fmul d13, d13, d0
    movi d15, #0
    cbz x21, 3f
    ldr s0, [x21, #HS_SWOLD]
    ldr s1, [x21, #HS_SWANIM]
    fsub s1, s1, s0
    fcmp s1, #0.0
    fmov s2, #1.0
    fadd s2, s1, s2
    fcsel s1, s2, s1, mi
    fmadd s0, s1, s11, s0
    fsqrt s0, s0
    FK s1, 3.1415927
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmov s15, s0
3:  fmov s0, #0.5
    fmul s0, s15, s0
    bl 5f
    fmul d2, d12, d1                ; yRot
    fmadd d2, d13, d0, d2
    fmul d3, d13, d1
    fmsub d13, d12, d0, d3
    fmov d12, d2
    FK s0, -0.7
    fmul s0, s15, s0
    bl 5f
    fmul d2, d14, d1                ; xRot
    fmadd d2, d13, d0, d2
    fmul d3, d13, d1
    fmsub d13, d14, d0, d3
    fmov d0, d12
    fmov d1, d2
    fmov d2, d13
    LEAVE
5:  str x30, [sp, #40]              ; s0 -> d0 d1 its sine and cosine, a table's
    fcvt d0, s0
    str d0, [sp]
    bl _jm_sin
    fcvt d0, s0
    str d0, [sp, #8]
    ldr d0, [sp]
    bl _jm_cos
    fcvt d1, s0
    ldr d0, [sp, #8]
    ldr x30, [sp, #40]
    ret

; Lfish_hand(x0 FL*, d8 fov, d9 width / height) -> w0 1, d0 d1 d2 where the line ends
Lfish_hand:
    ENTER 32
    mov x20, x0
    fmov d10, d9
    fmov d9, d8
    ldr s11, [x20, #FL_PART]
    ldr w0, [x20, #FL_OWNER]
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w0, w9
    b.eq 1f
    bl _ent_by_id
    cbz x0, 9f
    mov x19, x0
    bl _ent_eye_y                   ; somebody else: always the right arm
    ldr d1, [x19, #EN_POS+8]
    fsub d12, d0, d1
    fmov d0, #1.0
    fmov s1, s11
    mov x0, x19
    bl Lfish_beside
    add x9, x19, #EN_POS
    add x10, x19, #EN_PREV
    b 6f
1:  ADR x9, em_player
    ldr x19, [x9]
    mov w0, #0
    cbz x19, 9f
    ADR x9, em_hands
    ldr x21, [x9]
    ADR x9, em_handiv
    ldr x22, [x9]
    bl Lfish_rod
    mov w23, #0                     ; 1: the main hand has it
    cbz x22, 2f
    ldr w9, [x22, #IV_SELECTED]
    add x9, x22, x9, lsl #5         ; SK_SIZE
    ldr w10, [x9, #SK_COUNT]
    ldr w9, [x9, #SK_ITEM]
    cmp w10, #0
    ccmp w9, w0, #0, gt
    cset w23, eq
2:  mov w9, #0
    cbz x21, 3f
    ldr w9, [x21, #HS_FLAGS]
    and w9, w9, #1                  ; HF_LEFT
3:  cmp w9, w23
    fmov d0, #1.0
    fmov d1, #-1.0
    fcsel d8, d0, d1, ne
    fmov s0, s11
    bl _view_body
    cbz x0, 4f
    fmov d0, d8
    fmov s1, s11
    bl Lfish_beside
    b 5f
4:  bl Lfish_near
5:  ldr s3, [x19, #PL_EYE]
    fcvt d12, s3
    add x9, x19, #PL_POS
    add x10, x19, #PL_PREV
6:  fcvt d11, s11
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    ldp d6, d7, [x10]
    ldr d16, [x10, #16]
    fsub d3, d3, d6
    fsub d4, d4, d7
    fsub d5, d5, d16
    fmadd d3, d3, d11, d6
    fmadd d4, d4, d11, d7
    fmadd d5, d5, d11, d16
    fadd d4, d4, d12
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    mov w0, #1
9:  LEAVE

FN _entm_lines
    ENTER
    mov x19, x0
    fcvt d8, s0
    fcvt d9, s1
    ADR x9, em_nfl
    ldr w20, [x9]
    str wzr, [x9]
    cbz w20, 9f
    ldr w22, [x19, #FP_NLINES]
    cmp w22, #FL_OTHER
    b.hi 9f                         ; cannot be: the outline first
    ADR x21, em_flv
    cbz w22, 1f
    mov x0, x21
    ldr x1, [x19, #FP_LINES]
    lsl x2, x22, #4                 ; LV_SIZE
    bl _memcpy
1:  str x21, [x19, #FP_LINES]
    add x23, x21, x22, lsl #4
    ADR x24, em_fl
2:  mov x0, x24
    bl Lfish_hand
    cbz w0, 7f
    ldp d3, d4, [x24, #FL_POS]
    ldr d5, [x24, #FL_POS+16]
    fmov d6, #0.25
    fadd d7, d4, d6
    fsub d0, d0, d3
    fsub d1, d1, d7
    fsub d2, d2, d5
    fcvt s0, d0                     ; from a quarter above the hook to the hand
    fcvt s1, d1
    fcvt s2, d2
    ldr d6, [x19, #FP_CAMX]
    ldr d7, [x19, #FP_CAMY]
    ldr d16, [x19, #FP_CAMZ]
    fsub d3, d3, d6
    fsub d4, d4, d7
    fsub d5, d5, d16
    MOV32 w12, 0xff000000
    FK s20, 0.0625
    fmov s21, #0.5
    fmov s22, #0.25
    mov w11, #0
3:  scvtf s6, w11
    fmul s6, s6, s20
    fmul s7, s0, s6
    fcvt d16, s7
    fmadd s7, s6, s6, s6
    fmul s7, s7, s1
    fmadd s7, s7, s21, s22
    fcvt d17, s7
    fmul s7, s2, s6
    fcvt d18, s7
    fadd d16, d16, d3
    fadd d17, d17, d4
    fadd d18, d18, d5
    fcvt s16, d16
    fcvt s17, d17
    fcvt s18, d18
    cbz w11, 4f                     ; it ends the last piece
    stp s16, s17, [x23]
    str s18, [x23, #LV_Z]
    str w12, [x23, #LV_COLOR]
    add x23, x23, #LV_SIZE
4:  cmp w11, #FL_SEGS
    b.hs 5f
    stp s16, s17, [x23]             ; and begins the next one
    str s18, [x23, #LV_Z]
    str w12, [x23, #LV_COLOR]
    add x23, x23, #LV_SIZE
    add w11, w11, #1
    b 3b
5:
7:  add x24, x24, #FL_SIZE
    subs w20, w20, #1
    b.ne 2b
    sub x9, x23, x21
    lsr x9, x9, #4
    str w9, [x19, #FP_NLINES]
9:  LEAVE
; ================================================================ the food on a campfire, the items on a shelf
; horizon-client/src/game/blocks/campfire.rs campfire_geometry, game/blocks/shelf.rs shelf_geometry, shelf_owner_yaw. Both
; keep their stacks in BE_ITEMS (blkgame.s, blkuse.s), a shelf from left to right as seen from the front.
.set CTX_FIXED, 7
.set CTX_SHELF, 8
.set FB_NV, 64
.set FB_SIZE, 64+2*NV_SIZE
.section __TEXT,__const
.p2align 2
t_shelfyaw: .float 0, 0, 0, 180, 270, 90    ; the opposite of its facing, toYRot
.text

; Lfood_be(x0 {FP*, EV *out, const EMC*, u32 quads that fit}), w23 BK2_CAMP, BK2_SHELF or BK2_BRUSH, x19 the BE, x20 = em, s8 the
; partial tick, d16-d18 its corner -> w0 quads
Lfood_be:
    cmp w23, #BK2_BRUSH
    b.eq Lbrush_be
    ENTER FB_SIZE
    mov x24, x19
    mov w27, #4                     ; four pieces of food, three items
    cmp w23, #BK2_SHELF
    cset w9, eq
    sub w27, w27, w9
    ldr w9, [x24, #BE_NITEMS]
    cmp w9, w27
    csel w27, w9, w27, lt
    mov w26, #0
1:  cmp w26, w27
    b.ge 8f                         ; nothing there
    bl Lfood_slot
    cbnz x25, 2f
    add w26, w26, #1
    b 1b
2:  mov x3, x24
    ldp x9, x1, [x0]
    ldr x4, [x0, #16]
    ldr w2, [x0, #24]
    mov x0, x9
    fmov s0, s8
    bl Lbegin
    ADR x19, em_en                  ; an entity that is nothing but the place, for compasses
    str x19, [x20, #E_EN]
    str wzr, [x20, #E_FLAGS]
    ADR x9, em_src
    str x19, [x9]
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    fmov d3, #0.5
    ldp w9, w10, [x24, #BE_POS]
    ldr w11, [x24, #BE_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    mov x0, sp
    bl Lmx_push
    ldr w0, [x24, #BE_STATE]
    bl Lfacing
    ADR x9, t_shelfyaw
    ldr s14, [x9, w0, uxtw #2]
    bl Lyaw
    fmov s13, s0
    mov w22, #0                     ; align_items_to_bottom
    cmp w23, #BK2_SHELF
    b.ne 3f
    mov x0, x24
    add x1, sp, #FB_NV
    bl Lbe_raw
    cbz w0, 3f
    add x0, sp, #FB_NV+NV_SIZE
    add x1, sp, #FB_NV
    CSTR x2, "align_items_to_bottom"
    bl _nbtr_get
    cbz w0, 3f
    add x0, sp, #FB_NV+NV_SIZE
    bl _nbtr_int
    cmp x0, #0
    cset w22, ne
3:  cmp w26, w27
    b.ge 7f
    bl Lfood_slot
    cbz x25, 6f
    mov x0, sp
    bl Lmx_pop
    cmp w23, #BK2_SHELF
    b.eq 4f
    ; lying flat in a corner, a quarter turn from one to the next
    MOVE 0.5, 0.44921875, 0.5
    FK s1, 1.5707964
    scvtf s0, w26
    fmsub s0, s0, s1, s13
    bl Lmx_ry
    SPIN x, 1.5707964
    MOVE -0.3125, -0.3125, 0
    FK s0, 0.375
    bl Lmx_scale
    mov x0, x25
    mov w1, #CTX_FIXED
    bl Litem_layers
    cbz w0, 6f
    b 5f
4:  MOVE 0.5, 0.5, 0.5
    fmov s0, s13
    bl Lmx_ry
    sub w9, w26, #1
    scvtf s0, w9
    FK s1, 0.3125
    fmul s0, s0, s1
    fmov s2, #-0.25
    movi d1, #0
    cmp w22, #0
    fcsel s1, s2, s1, ne
    bl Lmx_move
    fmov s0, #0.25
    bl Lmx_scale
    fmov s0, s14
    bl Lowner
    mov x0, x25
    mov w1, #CTX_SHELF
    bl Litem_layers
    cbz w0, 6f
    mov w21, w0
    bl Litem_box                    ; it stands on the board, or its middle is the shelf's
    fsub s1, s10, s8
    fmov s2, #0.5
    fmul s1, s1, s2
    movi d3, #0
    cmp w22, #0
    fcsel s1, s3, s1, ne
    fadd s1, s1, s8
    fneg s1, s1
    movi d0, #0
    movi d2, #0
    bl Lmx_move
    mov w0, w21
5:  ldr w1, [x20, #E_LIGHT]
    bl Lil_draw
6:  add w26, w26, #1
    b 3b
7:  ldr w0, [x20, #E_COUNT]
    LEAVE
8:  mov w0, #0
    LEAVE
; Lfood_slot: x25 = the stack w26 of the BE x24, 0 when there is none. Leaf, keeps x0
Lfood_slot:
    mov w9, #SK_SIZE
    umaddl x25, w26, w9, x24
    add x25, x25, #BE_ITEMS
    ldr w9, [x25, #SK_ITEM]
    ldr w10, [x25, #SK_COUNT]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    csel x25, x25, xzr, gt
    ret

; ================================================================ what sticks out of brushed suspicious sand and gravel
; horizon-client/src/game/blocks/brush.rs brushable_geometry: the item comes out of the side that is brushed, further with
; every step of `dusted`. The stack is "item" of the saved data, the side is known to blkgame.s.
.section __TEXT,__fallback,regular,pure_instructions
    WEAKFN _bg_hitdir, -1
.section __TEXT,__const
.p2align 2
t_brushat:                          ; by side: x, y, z, then what a step of `dusted` adds; y counts from the block's middle
    .float 0.5, -0.23, 0.5,  0, -0.075, 0
    .float 0.5, 0.25, 0.5,  0, 0.075, 0
    .float 0.5, 0, 0.25,  0, 0, -0.075
    .float 0.5, 0, 0.73,  0, 0, 0.075
    .float 0.25, 0, 0.5,  -0.075, 0, 0
    .float 0.73, 0, 0.5,  0.075, 0, 0
t_brushnb: .byte 0, -1, 0,  0, 1, 0,  0, 0, -1,  0, 0, 1,  -1, 0, 0,  1, 0, 0
.text

; Lbrush_be: as Lfood_be, for BK2_BRUSH
.set BU_NV, SK_SIZE
.set BU_SIZE, (SK_SIZE+2*NV_SIZE+15)&~15
Lbrush_be:
    ENTER BU_SIZE
    mov x24, x19
    mov x21, x0
    mov x0, x24
    bl _bg_hitdir
    mov w22, w0
    cmp w22, #5
    b.hi 8f                         ; nobody brushes it
    ldr w0, [x24, #BE_STATE]
    CSTR x1, "dusted"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    subs w26, w9, #'0'
    b.ls 8f
    mov x0, x24
    add x1, sp, #BU_NV
    bl Lbe_raw
    cbz w0, 8f
    add x0, sp, #BU_NV+NV_SIZE
    add x1, sp, #BU_NV
    CSTR x2, "item"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    stp xzr, xzr, [sp]              ; it lets go of what the stack held before
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    add x1, sp, #BU_NV+NV_SIZE
    bl _item_nbt_read
    cbz w0, 8f
    mov x3, x24
    ldp x0, x1, [x21]
    ldr x4, [x21, #16]
    ldr w2, [x21, #24]
    fmov s0, s8
    bl Lbegin
    ADR x19, em_en                  ; an entity that is nothing but the place, as in Lfood_be
    str x19, [x20, #E_EN]
    str wzr, [x20, #E_FLAGS]
    ADR x9, em_src
    str x19, [x9]
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    fmov d3, #0.5
    ldp w9, w10, [x24, #BE_POS]
    ldr w11, [x24, #BE_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    ADR x12, t_brushnb              ; the light is the neighbour's on that side
    add w13, w22, w22, lsl #1
    add x12, x12, w13, uxtw
    ldrsb w0, [x12]
    ldrsb w1, [x12, #1]
    ldrsb w2, [x12, #2]
    add w0, w0, w9
    add w1, w1, w10
    add w2, w2, w11
    bl _world_get_light
    ldr w9, [x20, #E_LIGHT]
    bfi w9, w0, #0, #8
    str w9, [x20, #E_LIGHT]
    ADR x9, t_brushat
    mov w10, #24
    umaddl x9, w22, w10, x9
    ldp s0, s1, [x9]
    ldp s2, s3, [x9, #8]
    ldp s4, s5, [x9, #16]
    scvtf s6, w26
    fmadd s0, s3, s6, s0
    fmadd s1, s4, s6, s1
    fmadd s2, s5, s6, s2
    fmov s7, #0.5
    fadd s1, s1, s7
    bl Lmx_move
    FK s0, 1.5009832                ; 86 degrees, a quarter turn more on the east and west side
    FK s1, 3.0717795
    cmp w22, #4
    fcsel s0, s1, s0, hs
    bl Lmx_ry
    fmov s0, #0.5
    bl Lmx_scale
    mov x0, sp
    mov w1, #CTX_FIXED
    bl Litem_layers
    cbz w0, 7f
    ldr w1, [x20, #E_LIGHT]
    bl Lil_draw
7:  mov x0, sp
    bl _item_clear
    ldr w0, [x20, #E_COUNT]
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ the wind of breezes and wind charges
; mobs/render.rs BREEZE_WIND_SCROLL, WIND_CHARGE_SCROLL, scroll_offset; RenderTypes.breezeWind: the picture moves along u and
; begins again at its edge. Horizon wraps corner by corner, which bends a face that lies across the edge; as in vanilla
; such a face is cut in two here.

; Lscroll(x0 XR* of the picture, w1 E_COUNT before, s0 how many pictures far): moves it on every quad drawn since then
Lscroll:
    ENTER 128
    ldr s8, [x0, #XR_UV]            ; u0, du
    ldr s9, [x0, #XR_UV+8]
    fadd s10, s8, s9                ; the edge
    frintm s1, s0
    fsub s0, s0, s1
    fmul s11, s0, s9
    ldr w21, [x20, #E_COUNT]
    sub w21, w21, w1
    ldr x22, [x20, #E_OUT]
    sub x22, x22, x21, lsl #7
1:  cbz w21, 9f
    add x9, x22, #EV_U
    mov x10, #EV_SIZE
    mov x11, x9
    ld1 {v0.s}[0], [x11], x10
    ld1 {v0.s}[1], [x11], x10
    ld1 {v0.s}[2], [x11], x10
    ld1 {v0.s}[3], [x11]
    dup v1.4s, v11.s[0]
    fadd v0.4s, v0.4s, v1.4s
    fminv s2, v0.4s
    fmaxv s3, v0.4s
    fcmp s2, s10
    b.ge 3f
    fcmp s3, s10
    b.gt 4f
2:  st1 {v0.s}[0], [x9], x10
    st1 {v0.s}[1], [x9], x10
    st1 {v0.s}[2], [x9], x10
    st1 {v0.s}[3], [x9]
    b 8f
3:  dup v1.4s, v9.s[0]              ; all of it is past the edge
    fsub v0.4s, v0.4s, v1.4s
    b 2b
4:  ldp q4, q5, [x22]               ; across it: the original, then its two halves
    ldp q6, q7, [x22, #32]
    stp q4, q5, [sp]
    stp q6, q7, [sp, #32]
    ldp q4, q5, [x22, #64]
    ldp q6, q7, [x22, #96]
    stp q4, q5, [sp, #64]
    stp q6, q7, [sp, #96]
    str s0, [sp, #EV_U]
    mov s1, v0.s[1]
    str s1, [sp, #EV_SIZE+EV_U]
    mov s2, v0.s[2]
    str s2, [sp, #2*EV_SIZE+EV_U]
    mov s3, v0.s[3]
    str s3, [sp, #3*EV_SIZE+EV_U]
    fcmp s0, s1                     ; u runs from corner i to i ^ 1, or to 3 - i
    mov w9, #3
    csinc w23, w9, wzr, eq
    mov x0, x22
    mov w1, #0
    bl Lscroll_half
    ldr w9, [x20, #E_LEFT]
    cbz w9, 8f
    sub w9, w9, #1
    str w9, [x20, #E_LEFT]
    ldr w9, [x20, #E_COUNT]
    add w9, w9, #1
    str w9, [x20, #E_COUNT]
    ldr x0, [x20, #E_OUT]
    add x9, x0, #4*EV_SIZE
    str x9, [x20, #E_OUT]
    mov w1, #1
    bl Lscroll_half
8:  add x22, x22, #4*EV_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE
; Lscroll_half(x0 EV[4] out, w1 0 the part before the edge s10, 1 the one behind it, moved back by s9): of the quad at the
; caller's sp. w23: corner i ^ w23 has the other u. Leaf
Lscroll_half:
    mov w9, #0
    mov x12, sp
1:  add x10, x12, x9, lsl #5
    eor w11, w9, w23
    add x11, x12, x11, lsl #5
    ldp q4, q5, [x10]
    ldr s16, [x10, #EV_U]
    ldr s17, [x11, #EV_U]
    fsub s18, s16, s10              ; > 0: behind the edge
    cbz w1, 2f
    fneg s18, s18
2:  fcmp s18, #0.0
    b.le 3f
    fsub s18, s10, s17              ; on the other side: to where the edge is
    fsub s19, s16, s17
    fdiv s18, s18, s19
    ldp s0, s1, [x10, #EV_X]
    ldr s2, [x10, #EV_Z]
    ldp s20, s21, [x11, #EV_X]
    ldr s22, [x11, #EV_Z]
    fsub s0, s0, s20
    fsub s1, s1, s21
    fsub s2, s2, s22
    fmadd s0, s0, s18, s20
    fmadd s1, s1, s18, s21
    fmadd s2, s2, s18, s22
    fmov s16, s10
    stp q4, q5, [x0]
    stp s0, s1, [x0, #EV_X]
    str s2, [x0, #EV_Z]
    b 4f
3:  stp q4, q5, [x0]
4:  cbz w1, 5f
    fsub s16, s16, s9
5:  str s16, [x0, #EV_U]
    add x0, x0, #EV_SIZE
    add w9, w9, #1
    cmp w9, #4
    b.lo 1b
    ret

; ================================================================ what somebody takes flies to them (ItemPickupParticle)
; horizon-client/src/game/entities/pickups.rs: position, collector_target, add_pickup, tick_pickups; interface/item_draw.rs
; pickup_item_geometry (no shadow, name, flames or glow; 64 blocks)
;   _take_fn      what a taker calls, 0 without this module: see _entm_take
;   _entm_take(const EN *taken, w1 the taker's network id, 0 = the player at the screen, const SK *stack or 0, w3 how many, not used)
;       see take.inc:
;       before the record changes or goes. stack: what it held, when its own is already changed
;   _entm_flights(FP*, EV *buf, w2 quads that fit, LVL* of the camera, s0 partial tick, const EMC*) -> w0 quads. Every frame
;   _entm_be_tick ages them, _entm_be_clear forgets them
.set FY_LIFE, 0                     ; i32 0 free, else ticks lived + 1; negative: joins at the next tick
.set FY_BY, 4                       ; u32 who takes it, 0 the own player
.set FY_FROM, 8                     ; f64[3] where it was taken
.set FY_TO, 32                      ; f64[3] halfway up to the taker's eyes
.set FY_TO0, 56                     ; f64[3] the same a tick ago
.set FY_EN, 80
.set FY_SIZE, FY_EN+EN_SIZE
.set FY_CAP, 128
.set FY_TICKS, 3                    ; ItemPickupParticle.LIFE_TIME
.comm _whx_hand, 8, 2                  ; whcross.s: f32 pitch and yaw of the camera less his own
.comm _take_fn, 8, 3
.zerofill __DATA,__bss,em_fy,FY_CAP*FY_SIZE,4
.zerofill __DATA,__bss,em_nfy,4,2   ; slots in use, with free ones between them
.text

; Lfy_to(w0 taker) -> w0 1 when known, d0-d2 its x and z, halfway up to its eyes
Lfy_to:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    cbz w0, 1f
    bl _ent_by_id
    cbz x0, 9f
    mov x19, x0
    bl _ent_eye_y
    ldp d3, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d1, d1, d0
    b 2f
1:  ADR x9, em_player
    ldr x0, [x9]
    cbz x0, 9f
    ldp d3, d1, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS+16]
    ldr s0, [x0, #PL_EYE]
    fcvt d0, s0
    fadd d0, d1, d0
    fadd d1, d1, d0
2:  fmov d4, #0.5
    fmul d1, d1, d4
    fmov d0, d3
    mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _entm_take
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #1024
    b.hs 9f
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 9f
    ADR x10, em_nfy
    ldr w22, [x10]
    ADR x23, em_fy
    mov w24, #0
1:  cmp w24, w22                    ; the first free slot
    b.hs 2f
    ldr w9, [x23, #FY_LIFE]
    cbz w9, 3f
    add x23, x23, #FY_SIZE
    add w24, w24, #1
    b 1b
2:  cmp w24, #FY_CAP
    b.hs 9f
3:  mov w0, w20
    bl Lfy_to
    cbz w0, 9f                      ; nobody it could fly to
    add w24, w24, #1
    cmp w24, w22
    csel w9, w24, w22, hi
    ADR x10, em_nfy
    str w9, [x10]
    stp d0, d1, [x23, #FY_TO]
    str d2, [x23, #FY_TO+16]
    stp d0, d1, [x23, #FY_TO0]
    str d2, [x23, #FY_TO0+16]
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    stp x9, x10, [x23, #FY_FROM]
    str x11, [x23, #FY_FROM+16]
    mov w9, #-1
    stp w9, w20, [x23, #FY_LIFE]
    add x0, x23, #FY_EN
    mov x1, x19
    mov x2, #EN_SIZE
    bl _memcpy
    add x24, x23, #FY_EN            ; the components belong to the entity: a hold of our own
    stp xzr, xzr, [x24, #EN_STACK]
    stp xzr, xzr, [x24, #EN_STACK+16]
    str xzr, [x24, #EN_AI]
    str xzr, [x24, #EN_NEXT]
    ldr w9, [x24, #EN_FLAGS]
    and w9, w9, #~EF2_REMOVED
    str w9, [x24, #EN_FLAGS]
    cmp x21, #0
    add x9, x19, #EN_STACK
    csel x1, x9, x21, eq
    add x0, x24, #EN_STACK
    bl _item_copy
9:  LEAVE

; Lfy_free(x0 its slot)
Lfy_free:
    str wzr, [x0, #FY_LIFE]
    add x0, x0, #FY_EN+EN_STACK
    b _item_clear

; Lfy_tick(): ParticleEngine.tick of their group: a tick older, gone after three, after the taker; then the new ones join
Lfy_tick:
    ENTER
    ADR x9, em_nfy
    ldr w21, [x9]
    cbz w21, 9f
    ADR x19, em_fy
    mov w20, #0
    mov w22, #0                     ; the last one in use
1:  ldr w9, [x19, #FY_LIFE]
    cbz w9, 5f
    tbnz w9, #31, 3f
    add w9, w9, #1
    cmp w9, #FY_TICKS
    b.hi 4f
    str w9, [x19, #FY_LIFE]
    ldp d0, d1, [x19, #FY_TO]
    ldr d2, [x19, #FY_TO+16]
    stp d0, d1, [x19, #FY_TO0]
    str d2, [x19, #FY_TO0+16]
    ldr w0, [x19, #FY_BY]
    bl Lfy_to
    cbz w0, 2f                      ; gone: to where it was
    stp d0, d1, [x19, #FY_TO]
    str d2, [x19, #FY_TO+16]
2:  add w22, w20, #1
    b 5f
3:  mov w9, #1
    str w9, [x19, #FY_LIFE]
    b 2b
4:  mov x0, x19
    bl Lfy_free
5:  add x19, x19, #FY_SIZE
    add w20, w20, #1
    cmp w20, w21
    b.lo 1b
    ADR x9, em_nfy
    str w22, [x9]
9:  LEAVE

; Lfy_clear()
Lfy_clear:
    ENTER
    ADR x9, em_nfy
    ldr w20, [x9]
    str wzr, [x9]
    ADR x19, em_fy
1:  cbz w20, 9f
    mov x0, x19
    bl Lfy_free
    add x19, x19, #FY_SIZE
    sub w20, w20, #1
    b 1b
9:  LEAVE

.set FV_EMC, 0                      ; the EMC of one of them: 5 words
.set FV_FP, 32
.set FV_BUF, 40
.set FV_LVL, 48
.set FV_CAP, 56
.set FV_N, 60                       ; the poses may use every register: quads so far, slots left, the slot, partial tick
.set FV_LEFT, 64
.set FV_PART, 68
.set FV_AT, 72
FN _entm_flights
    ENTER 80
    ADR x20, em
    mov w25, #0                     ; quads so far
    ldr w9, [x20, #E_READY]
    ADR x10, em_nfy
    ldr w26, [x10]
    cmp w9, #0
    ccmp w26, #0, #4, ne
    b.eq 9f
    stp x0, x1, [sp, #FV_FP]
    str x3, [sp, #FV_LVL]
    str w2, [sp, #FV_CAP]
    fmov s8, s0
    ldr q0, [x4]
    ldr w9, [x4, #16]
    str q0, [sp, #FV_EMC]
    str w9, [sp, #FV_EMC+16]
    ADR x27, em_fy
1:  ldr w9, [x27, #FY_LIFE]
    cbz w9, 8f
    add x24, x27, #FY_EN
    ldr x10, [x24, #EN_LEVEL]
    ldr x11, [sp, #FV_LVL]
    cmp x10, x11
    b.ne 8f
    movi d5, #0                     ; it waits: still where it was
    movi d4, #0
    tbnz w9, #31, 2f
    sub w9, w9, #1
    scvtf s1, w9
    fadd s1, s1, s8
    fmov s2, #3.0
    fdiv s1, s1, s2
    fmul s1, s1, s1
    fcvt d5, s1                     ; the way it has gone
    fcvt d4, s8
2:
.irp i, 0, 1, 2
    ldr d6, [x27, #FY_TO0+8*\i]
    ldr d7, [x27, #FY_TO+8*\i]
    fsub d7, d7, d6
    fmadd d7, d7, d4, d6
    ldr d6, [x27, #FY_FROM+8*\i]
    fsub d7, d7, d6
    fmadd d\i, d7, d5, d6
.endr
    ldr x9, [sp, #FV_FP]            ; 64 blocks
    ldp d3, d4, [x9, #FP_CAMX]
    ldr d5, [x9, #FP_CAMZ]
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    mov w9, #4096
    scvtf d4, w9
    fcmp d3, d4
    b.gt 8f
    stp d0, d1, [x24, #EN_POS]
    str d2, [x24, #EN_POS+16]
    stp d0, d1, [x24, #EN_PREV]
    str d2, [x24, #EN_PREV+16]
    ldp d0, d1, [x27, #FY_FROM]     ; as bright as where it was taken: ItemEntity.EYE_HEIGHT above
    ldr d2, [x27, #FY_FROM+16]
    FK s3, 0.2125
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w10, w0, #15
    scvtf s0, w9
    scvtf s1, w10
    stp s0, s1, [sp, #FV_EMC+MC_SKY]
    ldr w9, [x24, #EN_TYPE]
    ADR x10, em_species
    ldrb w9, [x10, w9, uxtw]
    sub w9, w9, #1
    ADR x10, t_species
    mov w11, #SP_SIZE
    umaddl x23, w9, w11, x10
    ldr w9, [x23, #SP_FLAGS]
    tst w9, #SF1_OBJECT
    b.eq 8f
    str x23, [x20, #E_SP]
    ADR x9, em_src
    str x24, [x9]
    ldp x0, x1, [sp, #FV_FP]
    add x1, x1, x25, lsl #7
    ldr w2, [sp, #FV_CAP]
    sub w2, w2, w25
    mov x3, x24
    add x4, sp, #FV_EMC
    ldp d16, d17, [x24, #EN_POS]
    ldr d18, [x24, #EN_POS+16]
    fmov s0, #1.0                   ; as it was at the end of the tick it was taken in
    bl Lbegin
    bl Lshine
    bl Lsetup
    ADR x9, em_gl
    str wzr, [x9, #GL_ON]
    stp w25, w26, [sp, #FV_N]
    str s8, [sp, #FV_PART]
    str x27, [sp, #FV_AT]
    ldr x9, [x23, #SP_POSE]
    blr x9
    ADR x20, em
    ldp w25, w26, [sp, #FV_N]
    ldr s8, [sp, #FV_PART]
    ldr x27, [sp, #FV_AT]
    ldr w9, [x20, #E_COUNT]
    add w25, w25, w9
8:  add x27, x27, #FY_SIZE
    subs w26, w26, #1
    b.ne 1b
9:  mov w0, w25
    LEAVE

; ---------------------------------------------------------------- species
.section __DATA,__const
.p2align 3
.macro VAR adult, baby, tex, babytex
    QS "\adult"
    QS "\baby"
    QS "\tex"
    QS "\babytex"
.endm
v_player:                           ; DefaultPlayerSkin's order: nine slim, nine wide
.irp n, alex, ari, efe, kai, makena, noor, steve, sunny, zuri
    VAR "player_slim#main", "", "player/slim/\n", ""
.endr
.irp n, alex, ari, efe, kai, makena, noor, steve, sunny, zuri
    VAR "player#main", "", "player/wide/\n", ""
.endr
v_zombie: VAR "zombie#main", "zombie_baby#main", "zombie/zombie", "zombie/zombie_baby"
v_husk: VAR "husk#main", "husk_baby#main", "zombie/husk", "zombie/husk_baby"
v_drowned: VAR "drowned#main", "drowned_baby#main", "zombie/drowned", "zombie/drowned_baby"
v_giant: VAR "giant#main", "", "zombie/zombie", ""
v_skeleton: VAR "skeleton#main", "", "skeleton/skeleton", ""
v_stray: VAR "stray#main", "", "skeleton/stray", ""
v_bogged: VAR "bogged#main", "", "skeleton/bogged", ""
v_parched: VAR "parched#main", "", "skeleton/parched", ""
v_wither_skeleton: VAR "wither_skeleton#main", "", "skeleton/wither_skeleton", ""
v_creeper: VAR "creeper#main", "", "creeper/creeper", ""
v_spider: VAR "spider#main", "", "spider/spider", ""
v_cave_spider: VAR "cave_spider#main", "", "spider/cave_spider", ""
v_pig:
    VAR "pig#main", "pig_baby#main", "pig/pig_temperate", "pig/pig_temperate_baby"
    VAR "pig#main", "pig_baby#main", "pig/pig_warm", "pig/pig_warm_baby"
    VAR "cold_pig#main", "pig_baby#main", "pig/pig_cold", "pig/pig_cold_baby"
v_cow:
    VAR "cow#main", "cow_baby#main", "cow/cow_temperate", "cow/cow_temperate_baby"
    VAR "warm_cow#main", "warm_cow_baby#main", "cow/cow_warm", "cow/cow_warm_baby"
    VAR "cold_cow#main", "cold_cow_baby#main", "cow/cow_cold", "cow/cow_cold_baby"
v_chicken:
    VAR "chicken#main", "chicken_baby#main", "chicken/chicken_temperate", "chicken/chicken_temperate_baby"
    VAR "chicken#main", "chicken_baby#main", "chicken/chicken_warm", "chicken/chicken_warm_baby"
    VAR "cold_chicken#main", "chicken_baby#main", "chicken/chicken_cold", "chicken/chicken_cold_baby"
v_sheep: VAR "sheep#main", "sheep_baby#main", "sheep/sheep", "sheep/sheep_baby"
v_enderman: VAR "enderman#main", "", "enderman/enderman", ""
v_slime: VAR "slime#main", "", "slime/slime", ""
v_magma: VAR "magma_cube#main", "", "slime/magmacube", ""
v_wolf:                             ; coats of passive.s, each wild, tame, angry
.macro COAT n
    VAR "wolf#main", "wolf_baby#main", "wolf/\n", "wolf/\n\()_baby"
    VAR "wolf#main", "wolf_baby#main", "wolf/\n\()_tame", "wolf/\n\()_tame_baby"
    VAR "wolf#main", "wolf_baby#main", "wolf/\n\()_angry", "wolf/\n\()_angry_baby"
.endm
.irp n, wolf, wolf_spotted, wolf_snowy, wolf_black, wolf_ashen, wolf_rusty, wolf_woods, wolf_chestnut, wolf_striped
    COAT \n
.endr
.macro ONE model, tex, baby=1
  .if \baby
    VAR "\model#main", "\model\()_baby#main", "\tex", "\tex\()_baby"
  .else
    VAR "\model#main", "", "\tex", ""
  .endif
.endm
v_cat:
.irp n, tabby, black, red, siamese, british_shorthair, calico, persian, ragdoll, white, jellie, all_black
    ONE cat, "cat/cat_\n"
.endr
v_ocelot: ONE ocelot, "cat/ocelot"
v_rabbit:
.irp n, brown, white, black, white_splotched, gold, salt, caerbannog, toast    ; the last is for a name alone
    ONE rabbit, "rabbit/rabbit_\n"
.endr
v_parrot:
.irp n, red_blue, blue, green, yellow_blue, grey
    ONE parrot, "parrot/parrot_\n", 0
.endr
v_axolotl:
.irp n, lucy, wild, gold, cyan, blue
    ONE axolotl, "axolotl/axolotl_\n"
.endr
v_llama:
.irp n, creamy, white, brown, gray
    ONE llama, "llama/llama_\n"
.endr
v_trader_llama:
.irp n, creamy, white, brown, gray
    ONE trader_llama, "llama/llama_\n"
.endr
v_horse:
.irp n, white, creamy, chestnut, brown, black, gray, darkbrown
    ONE horse, "horse/horse_\n"
.endr
v_donkey: ONE donkey, "horse/donkey"
v_mule: ONE mule, "horse/mule"
v_skeleton_horse: ONE skeleton_horse, "horse/horse_skeleton"
v_zombie_horse: ONE zombie_horse, "horse/horse_zombie"
v_camel: ONE camel, "camel/camel"
v_camel_husk: ONE camel, "camel/camel_husk", 0
v_panda:
    VAR "panda#main", "panda_baby#main", "panda/panda", "panda/panda_baby"
.irp n, lazy, worried, playful, brown, weak, aggressive
    VAR "panda#main", "panda_baby#main", "panda/panda_\n", "panda/\n\()_panda_baby"
.endr
v_frog:
.irp n, temperate, warm, cold
    ONE frog, "frog/frog_\n", 0
.endr
v_fox:                              ; + 1 asleep, + 2 snow
    VAR "fox#main", "fox_baby#main", "fox/fox", "fox/fox_baby"
    VAR "fox#main", "fox_baby#main", "fox/fox_sleep", "fox/fox_sleep_baby"
    VAR "fox#main", "fox_baby#main", "fox/fox_snow", "fox/fox_snow_baby"
    VAR "fox#main", "fox_baby#main", "fox/fox_snow_sleep", "fox/fox_snow_sleep_baby"
v_bee:                              ; + 1 nectar, + 2 angry
    ONE bee, "bee/bee"
    ONE bee, "bee/bee_nectar"
    ONE bee, "bee/bee_angry"
    ONE bee, "bee/bee_angry_nectar"
v_polar_bear: ONE polar_bear, "bear/polarbear"
v_goat: ONE goat, "goat/goat"
v_turtle: ONE turtle, "turtle/turtle"
v_armadillo: ONE armadillo, "armadillo/armadillo"
v_dolphin: ONE dolphin, "dolphin/dolphin"
v_strider:
    ONE strider, "strider/strider"
    ONE strider, "strider/strider_cold"
v_hoglin: ONE hoglin, "hoglin/hoglin"
v_zoglin: ONE zoglin, "hoglin/zoglin"
v_piglin: ONE piglin, "piglin/piglin"
v_zombified_piglin: ONE zombified_piglin, "piglin/zombified_piglin"
v_piglin_brute: ONE piglin_brute, "piglin/piglin_brute", 0
v_squid: ONE squid, "squid/squid"
v_glow_squid: ONE glow_squid, "squid/glow_squid"
v_cod: ONE cod, "fish/cod", 0
v_salmon:
    ONE salmon_small, "fish/salmon", 0
    ONE salmon, "fish/salmon", 0
    ONE salmon_large, "fish/salmon", 0
v_pufferfish:
    ONE pufferfish_small, "fish/pufferfish", 0
    ONE pufferfish_medium, "fish/pufferfish", 0
    ONE pufferfish_big, "fish/pufferfish", 0
v_tropical_fish:
    ONE tropical_fish_small, "fish/tropical_a", 0
    ONE tropical_fish_large, "fish/tropical_b", 0
v_tadpole: ONE tadpole, "tadpole/tadpole", 0
v_sniffer: VAR "sniffer#main", "sniffer_baby#main", "sniffer/sniffer", "sniffer/snifflet"
v_ghast:
    ONE ghast, "ghast/ghast", 0
    ONE ghast, "ghast/ghast_shooting", 0
v_happy_ghast: ONE happy_ghast, "ghast/happy_ghast"
v_nautilus: ONE nautilus, "nautilus/nautilus"
v_zombie_nautilus:
    ONE zombie_nautilus, "nautilus/zombie_nautilus", 0
    ONE zombie_nautilus_coral, "nautilus/zombie_nautilus_coral", 0
v_evoker: ONE evoker, "illager/evoker", 0
v_illusioner: ONE illusioner, "illager/illusioner", 0
v_pillager: ONE pillager, "illager/pillager", 0
v_vindicator: ONE vindicator, "illager/vindicator", 0
v_ravager: ONE ravager, "illager/ravager", 0
v_vex:
    ONE vex, "illager/vex", 0
    ONE vex, "illager/vex_charging", 0
v_villager: ONE villager, "villager/villager"
v_zombie_villager: ONE zombie_villager, "zombie_villager/zombie_villager"
v_wandering_trader: ONE wandering_trader, "wandering_trader/wandering_trader", 0
v_witch: ONE witch, "witch/witch", 0
v_iron_golem: ONE iron_golem, "iron_golem/iron_golem", 0
v_snow_golem: ONE snow_golem, "snow_golem/snow_golem", 0
v_warden: ONE warden, "warden/warden", 0
v_allay: ONE allay, "allay/allay", 0
v_blaze: ONE blaze, "blaze/blaze", 0
v_bat: ONE bat, "bat/bat", 0
v_breeze: ONE breeze, "breeze/breeze", 0
v_creaking: ONE creaking, "creaking/creaking", 0
v_silverfish: ONE silverfish, "silverfish/silverfish", 0
v_endermite: ONE endermite, "endermite/endermite", 0
v_phantom: ONE phantom, "phantom/phantom", 0
v_guardian: ONE guardian, "guardian/guardian", 0
v_elder_guardian: ONE elder_guardian, "guardian/guardian_elder", 0
v_shulker:
.irp n, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    ONE shulker, "shulker/shulker_\n", 0
.endr
    ONE shulker, "shulker/shulker", 0
v_wither:
    ONE wither, "wither/wither", 0
    ONE wither, "wither/wither_invulnerable", 0
v_copper_golem:
    ONE copper_golem, "copper_golem/copper_golem", 0
    ONE copper_golem, "copper_golem/copper_golem_exposed", 0
    ONE copper_golem, "copper_golem/copper_golem_weathered", 0
    ONE copper_golem, "copper_golem/copper_golem_oxidized", 0
v_mooshroom:
    ONE mooshroom, "cow/mooshroom_red"
    ONE mooshroom, "cow/mooshroom_brown"
v_sulfur_cube: VAR "sulfur_cube#main", "sulfur_cube_small#main", "sulfur_cube/sulfur_cube_outer", "sulfur_cube/sulfur_cube_outer_small"
v_frostbite: ONE frostbite, "zombie/frostbite"
v_armor_stand: VAR "armor_stand#main", "armor_stand_small#main", "armorstand/armorstand", ""
v_minecart: ONE minecart, "minecart/minecart", 0
.irp w, oak, spruce, birch, jungle, acacia, cherry, dark_oak, pale_oak, mangrove, poplar, bamboo
v_boat_\w: VAR "boat/\w\()#main", "", "boat/\w", ""
v_chest_boat_\w: VAR "chest_boat/\w\()#main", "", "chest_boat/\w", ""
.endr
.macro SPEC name, vars, nvars, pose, flags=0, layers=0, scale=0, rot=0, rot2=0, in=0, hand=0
    QS "minecraft:\name"
    .quad \vars, \pose, \layers, \scale, \rot, \rot2
    .long \nvars, \flags
    .quad \in, \hand
.endm
.macro OBJ name, draw
    SPEC \name, 0, 1, \draw, SF1_OBJECT
.endm
t_species:
    SPEC player, v_player, 18, Lpose_player, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_PLAYER, 0, Lscale_player, 0, Lrot2_player, Lin_player
    SPEC zombie, v_zombie, 1, Lpose_zombie, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD, in=Lin_undead
    SPEC husk, v_husk, 1, Lpose_zombie, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD, in=Lin_undead
    SPEC drowned, v_drowned, 1, Lpose_drowned, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD, Llayers_drowned, rot2=Lrot2_drowned, in=Lin_drowned
    SPEC giant, v_giant, 1, Lpose_zombie, SF1_HUMANOID|SF1_HOLDS
    SPEC skeleton, v_skeleton, 1, Lpose_skeleton, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_SKELETON, in=Lin_undead
    SPEC stray, v_stray, 1, Lpose_skeleton, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_SKELETON, Llayers_stray, in=Lin_undead
    SPEC bogged, v_bogged, 1, Lpose_skeleton, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_SKELETON, Llayers_bogged, in=Lin_undead
    SPEC parched, v_parched, 1, Lpose_skeleton, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_SKELETON, in=Lin_undead
    SPEC wither_skeleton, v_wither_skeleton, 1, Lpose_skeleton, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_SKELETON, in=Lin_undead
    SPEC creeper, v_creeper, 1, Lpose_creeper, 0, Llayers_creeper, Lscale_creeper, Lrot_creeper, in=Lin_hostile
    SPEC spider, v_spider, 1, Lpose_spider, SF1_FLIP, Llayers_spider, in=Lin_hostile
    SPEC cave_spider, v_cave_spider, 1, Lpose_spider, SF1_FLIP, Llayers_spider, in=Lin_hostile
    SPEC pig, v_pig, 3, Lpose_quadruped, 0, Llayers_pig, in=Lin_passive
    SPEC cow, v_cow, 3, Lpose_quadruped, in=Lin_passive
    SPEC sheep, v_sheep, 1, Lpose_sheep, 0, Llayers_sheep, in=Lin_sheep
    SPEC chicken, v_chicken, 3, Lpose_chicken, in=Lin_chicken
    OBJ item, Lobj_item
    OBJ item_frame, Lobj_frame
    OBJ glow_item_frame, Lobj_frame
    OBJ painting, Lobj_painting
    SPEC arrow, 0, 1, Lobj_arrow, SF1_OBJECT, in=Lin_arrow
    SPEC spectral_arrow, 0, 1, Lobj_spectral, SF1_OBJECT, in=Lin_arrow
    OBJ trident, Lobj_trident
    SPEC enderman, v_enderman, 1, Lpose_enderman, 0, Llayers_enderman, rot=Lrot_enderman, in=Lin_hostile
    SPEC slime, v_slime, 1, Lpose_none, 0, Llayers_slime, Lscale_slime, in=Lin_hostile
    SPEC magma_cube, v_magma, 1, Lpose_magma, SF1_LIT, 0, Lscale_magma, in=Lin_hostile
    OBJ experience_orb, Lobj_orb
    OBJ falling_block, Lobj_falling
    OBJ tnt, Lobj_tnt
    SPEC wolf, v_wolf, 27, Lpose_wolf, 0, Llayers_wolf, in=Lin_wolf
    SPEC cat, v_cat, 11, Lpose_feline, 0, Llayers_cat, rot2=Lrot2_cat, in=Lin_cat
    SPEC ocelot, v_ocelot, 1, Lpose_feline
    SPEC rabbit, v_rabbit, 7, Lpose_rabbit, in=Lin_rabbit
    SPEC horse, v_horse, 7, Lpose_horse, 0, Llayers_horse, in=Lin_horse
    SPEC donkey, v_donkey, 1, Lpose_donkey, 0, Llayers_donkey
    SPEC mule, v_mule, 1, Lpose_donkey, 0, Llayers_mule
    SPEC skeleton_horse, v_skeleton_horse, 1, Lpose_horse, 0, Llayers_skeleton_horse
    SPEC zombie_horse, v_zombie_horse, 1, Lpose_horse, 0, Llayers_zombie_horse
    SPEC llama, v_llama, 4, Lpose_llama, 0, Llayers_llama
    SPEC trader_llama, v_trader_llama, 4, Lpose_llama, 0, Llayers_trader
    SPEC camel, v_camel, 1, Lpose_camel, 0, Llayers_camel
    SPEC camel_husk, v_camel_husk, 1, Lpose_camel, 0, Llayers_camel_husk
    SPEC mooshroom, v_mooshroom, 2, Lpose_quadruped, 0, Llayers_mooshroom
    SPEC goat, v_goat, 1, Lpose_goat
    SPEC polar_bear, v_polar_bear, 1, Lpose_bear
    SPEC panda, v_panda, 7, Lpose_panda, 0, Llayers_panda, rot2=Lrot2_panda
    SPEC fox, v_fox, 4, Lpose_fox, 0, Llayers_fox, rot2=Lrot2_fox, in=Lin_fox
    SPEC turtle, v_turtle, 1, Lpose_turtle
    SPEC armadillo, v_armadillo, 1, Lpose_armadillo
    SPEC sniffer, v_sniffer, 1, Lpose_sniffer
    SPEC axolotl, v_axolotl, 5, Lpose_axolotl
    SPEC frog, v_frog, 3, Lpose_frog
    SPEC tadpole, v_tadpole, 1, Lpose_tadpole
    SPEC bee, v_bee, 4, Lpose_bee, in=Lin_bee
    SPEC bat, v_bat, 1, Lpose_bat, in=Lin_bat
    SPEC parrot, v_parrot, 5, Lpose_parrot
    SPEC allay, v_allay, 1, Lpose_allay, SF1_LIT, Llayers_allay
    SPEC vex, v_vex, 2, Lpose_vex, SF1_HOLDS|SF1_LIT, in=Lin_shaky, hand=Lhand_vex
    SPEC squid, v_squid, 1, Lpose_squid, rot=Lrot_squid, in=Lin_squid
    SPEC glow_squid, v_glow_squid, 1, Lpose_squid, SF1_LIT|SF1_DIMS, rot=Lrot_squid
    SPEC cod, v_cod, 1, Lpose_cod, rot=Lrot_cod, in=Lin_first
    SPEC salmon, v_salmon, 3, Lpose_salmon, rot=Lrot_salmon, in=Lin_passive
    SPEC pufferfish, v_pufferfish, 3, Lpose_puffer, rot=Lrot_puffer
    SPEC tropical_fish, v_tropical_fish, 2, Lpose_tropical, 0, Llayers_tropical, rot=Lrot_fish, in=Lin_tropical
    SPEC dolphin, v_dolphin, 1, Lpose_dolphin, 0, Llayers_dolphin
    SPEC nautilus, v_nautilus, 1, Lpose_nautilus, 0, Llayers_nautilus
    SPEC zombie_nautilus, v_zombie_nautilus, 2, Lpose_nautilus, 0, Llayers_nautilus
    SPEC guardian, v_guardian, 1, Lpose_guardian, in=Lin_guardian
    SPEC elder_guardian, v_elder_guardian, 1, Lpose_guardian, in=Lin_guardian
    SPEC villager, v_villager, 1, Lpose_villager, SF1_HEAD|SF1_VILLAGER, Llayers_villager, rot=Lrot_villager, in=Lin_villager
    SPEC wandering_trader, v_wandering_trader, 1, Lpose_villager, SF1_HEAD, Lvillager_hold, in=Lin_villager
    SPEC zombie_villager, v_zombie_villager, 1, Lpose_zombie, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_VILLAGER, Llayers_zvillager, in=Lin_zvillager
    SPEC witch, v_witch, 1, Lpose_witch, 0, Llayers_witch, in=Lin_bits
    SPEC evoker, v_evoker, 1, Lpose_illager, SF1_HEAD, Llayers_illager
    SPEC illusioner, v_illusioner, 1, Lpose_illusioner, SF1_HEAD, Llayers_illager
    SPEC pillager, v_pillager, 1, Lpose_illager, SF1_HEAD, Llayers_illager, in=Lin_illager
    SPEC vindicator, v_vindicator, 1, Lpose_illager, SF1_HEAD, Llayers_illager, in=Lin_illager
    SPEC ravager, v_ravager, 1, Lpose_ravager
    SPEC piglin, v_piglin, 1, Lpose_piglin, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD, in=Lin_piglin
    SPEC piglin_brute, v_piglin_brute, 1, Lpose_piglin, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD
    SPEC zombified_piglin, v_zombified_piglin, 1, Lpose_zpiglin, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD, in=Lin_bits
    SPEC hoglin, v_hoglin, 1, Lpose_hoglin, in=Lin_hoglin
    SPEC zoglin, v_zoglin, 1, Lpose_hoglin
    SPEC strider, v_strider, 2, Lpose_strider, 0, Llayers_strider, in=Lin_shaky
    SPEC blaze, v_blaze, 1, Lpose_blaze, SF1_LIT, in=Lin_bits
    SPEC ghast, v_ghast, 2, Lpose_ghast, in=Lin_ghast
    SPEC happy_ghast, v_happy_ghast, 1, Lpose_happyghast, 0, Llayers_happyghast
    SPEC phantom, v_phantom, 1, Lpose_phantom, 0, Llayers_phantom, Lscale_phantom, 0, Lrot2_phantom, Lin_phantom
    SPEC iron_golem, v_iron_golem, 1, Lpose_irongolem, 0, Llayers_irongolem, rot2=Lrot2_irongolem, in=Lin_golem
    SPEC snow_golem, v_snow_golem, 1, Lpose_snowgolem, 0, Llayers_snowgolem
    SPEC copper_golem, v_copper_golem, 4, Lpose_coppergolem, SF1_HOLDS|SF1_HEAD, Llayers_coppergolem, hand=Lhand_copper
    SPEC warden, v_warden, 1, Lpose_warden, 0, Llayers_warden, in=Lin_first
    SPEC breeze, v_breeze, 1, Lpose_breeze, 0, Llayers_breeze, in=Lin_breeze
    SPEC creaking, v_creaking, 1, Lpose_creaking, 0, Llayers_creaking
    SPEC silverfish, v_silverfish, 1, Lpose_silverfish, SF1_FLIP, in=Lin_bits
    SPEC endermite, v_endermite, 1, Lpose_endermite, SF1_FLIP
    SPEC shulker, v_shulker, 17, Lpose_shulker, rot=Lrot_shulker, rot2=Lrot2_shulker
    SPEC wither, v_wither, 2, Lpose_wither, SF1_LIT, Llayers_wither, Lscale_wither, in=Lin_wither
    SPEC sulfur_cube, v_sulfur_cube, 1, Lpose_none, 0, Llayers_sulfur, Lscale_sulfur
    SPEC frostbite, v_frostbite, 1, Lpose_zombie, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_NOWINGS, Llayers_frostbite, in=Lin_undead
    SPEC mannequin, v_player, 18, Lpose_player, SF1_HUMANOID|SF1_HOLDS|SF1_PLAYER|SF1_HEAD, 0, Lscale_player, 0, Lrot2_player, Lin_player
    SPEC armor_stand, v_armor_stand, 1, Lpose_stand, SF1_HUMANOID|SF1_HOLDS|SF1_HEAD|SF1_PROBE, rot=Lrot_stand
    OBJ ender_dragon, Lobj_dragon
    OBJ end_crystal, Lobj_crystal
    OBJ evoker_fangs, Lobj_fangs
    OBJ leash_knot, Lobj_knot
    OBJ cushion, Lobj_cushion
    SPEC shulker_bullet, 0, 1, Lobj_bullet, SF1_OBJECT|SF1_LIT
    OBJ wind_charge, Lobj_windcharge
    OBJ breeze_wind_charge, Lobj_windcharge
    OBJ llama_spit, Lobj_spit
    SPEC dragon_fireball, 0, 1, Lobj_dragonfire, SF1_OBJECT|SF1_LIT
    SPEC fishing_bobber, 0, 1, Lobj_bobber, SF1_OBJECT, in=Lin_hook
    SPEC wither_skull, 0, 1, Lobj_witherskull, SF1_OBJECT|SF1_LIT, in=Lin_skull
.irp n, snowball, ice_ball, egg, ender_pearl, splash_potion, lingering_potion, experience_bottle
    SPEC \n, 0, 1, Lobj_thrown, SF1_OBJECT, in=Lin_thrown
.endr
.irp n, fireball, small_fireball, eye_of_ender
    SPEC \n, 0, 1, Lobj_thrown, SF1_OBJECT|SF1_LIT, in=Lin_thrown
.endr
    SPEC firework_rocket, 0, 1, Lobj_rocket, SF1_OBJECT, in=Lin_thrown
.irp n, minecart, chest_minecart, hopper_minecart, furnace_minecart, tnt_minecart, command_block_minecart, spawner_minecart
    SPEC \n, v_minecart, 1, Lobj_cart, SF1_OBJECT
.endr
.irp w, oak, spruce, birch, jungle, acacia, cherry, dark_oak, pale_oak, mangrove, poplar
    SPEC \w\()_boat, v_boat_\w, 1, Lobj_boat, SF1_OBJECT
    SPEC \w\()_chest_boat, v_chest_boat_\w, 1, Lobj_boat, SF1_OBJECT
.endr
    SPEC bamboo_raft, v_boat_bamboo, 1, Lobj_raft, SF1_OBJECT
    SPEC bamboo_chest_raft, v_chest_boat_bamboo, 1, Lobj_raft, SF1_OBJECT
    OBJ ominous_item_spawner, Lobj_hanging
    OBJ text_display, Lobj_display
    OBJ block_display, Lobj_display
    OBJ item_display, Lobj_display
t_species_end:
.text

; ---------------------------------------------------------------- start and textures
; _entm_init() -> w0 0, or -1 when the pack has no entity models. Main thread, after _pack_open and
; _jm_init. The textures are read when something is drawn for the first time (_assets_open must have
; succeeded by then, otherwise entities are drawn in plain colour).
FN _entm_init
    ENTER 32
    ADR x20, em
    str wzr, [x20, #E_READY]
    mov w0, #SEC_ENTMODELS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp]
    cmp x9, #128
    b.lo 9f
    str x0, [x20, #E_SEC]
    mov x19, x0
    ldr w9, [x19]
    MOV32 w10, 0x4D544E45           ; "ENTM"
    cmp w9, w10
    b.ne 9f
    ldr w9, [x19, #4]
    cmp w9, #1
    b.ne 9f
    ; every name of the pack gets a PN number: the ones of pn_names first
    ldp w21, w22, [x19, #EH_NAMES]  ; count, offset
    add x22, x19, x22
    ldr w23, [x19, #EH_STRS+4]
    add x23, x19, x23
    mov w24, #0
    mov w25, #PN_COUNT
1:  cmp w24, w21
    b.hs 3f
    ldr w9, [x22, w24, uxtw #2]
    add x26, x23, x9
    ADR x27, pn_names
    mov w28, #0
2:  ldrb w9, [x27]
    cbz w9, 25f
    mov x0, x27
    mov x1, x26
    bl _strcmp
    cbz w0, 26f
    mov x0, x27
    bl _strlen
    add x27, x27, x0
    add x27, x27, #1
    add w28, w28, #1
    b 2b
25: mov w28, w25
    add w25, w25, #1
26: ADR x9, em_name2pn
    strh w28, [x9, w24, uxtw #1]
    add w24, w24, #1
    b 1b
3:  cmp w25, #384
    b.hi 9f
    ldp w21, w22, [x19, #EH_MODELS]
    str w21, [x20, #E_NMODELS]
    add x22, x19, x22
    mov w9, #MR_SIZE
    umull x0, w21, w9
    bl _malloc
    cbz x0, 9f
    ADR x9, em_models
    str x0, [x9]
    mov x23, x0
    ldr w24, [x19, #EH_PARTS+4]
    add x24, x19, x24
    ADR x25, em_name2pn
4:  cbz w21, 6f
    ldp w9, w10, [x22, #4]          ; parts, first
    str w9, [x23, #MR_N]
    mov w11, #PT_SIZE
    umaddl x10, w10, w11, x24
    str x10, [x23, #MR_PARTS]
    ldr x12, [x20, #E_SEC]
    ldr w13, [x12, #EH_QUADS+4]
    add x12, x12, x13
    str x12, [x23, #MR_QUADS]
    add x12, x23, #MR_MAP
    movi v0.16b, #MAX_PARTS
    mov w13, #384/16
41: str q0, [x12], #16
    subs w13, w13, #1
    b.ne 41b
    add x12, x23, #MR_MAP
    umaddl x10, w9, w11, x10        ; from the last part, so the first of a name wins
42: subs w9, w9, #1
    b.lt 43f
    sub x10, x10, #PT_SIZE
    ldrh w13, [x10, #PT_NAME]
    MOV32 w14, 0xFFFF
    cmp w13, w14
    b.eq 42b
    ldrh w13, [x25, x13, lsl #1]
    strb w9, [x12, x13]
    b 42b
43: add x22, x22, #16
    add x23, x23, #MR_SIZE
    sub w21, w21, #1
    b 4b
6:  ; species by entity type
    ADR x21, t_species
    ADR x22, t_species_end
    mov w23, #1
61: cmp x21, x22
    b.hs 7f
    ldr x0, [x21, #SP_NAME]
    bl _ent_find
    cmp w0, #1024
    b.hs 62f                        ; -1 as well
    ADR x9, em_species
    strb w23, [x9, w0, uxtw]
62: add w23, w23, #1
    add x21, x21, #SP_SIZE
    b 61b
7:  bl Lshade_init
.macro FIND f, name, at
    CSTR x0, "\name"
    bl \f
    str w0, [x20, #\at]
.endm
    FIND _item_find, "minecraft:bow", E_BOW
    FIND _item_find, "minecraft:crossbow", E_CROSSBOW
    FIND _item_find, "minecraft:trident", E_TRIDENT
    FIND _item_find, "minecraft:potion", E_POTION
    FIND _st_find, "minecraft:tnt", E_TNT
    FIND _st_find, "minecraft:carved_pumpkin", E_PUMPKIN
    FIND _st_find, "minecraft:red_mushroom", E_MUSHROOMS
    FIND _st_find, "minecraft:brown_mushroom", (E_MUSHROOMS+4)
    FIND _st_find, "minecraft:poppy", E_POPPY
    bl Lhand_init
    bl Lpst_init
    bl Lcarry_init
    ADR x21, t_bodyitems
    ADR x22, em_bodyid
    mov w23, #N_BODYITEMS
8:  ldr x0, [x21], #24
    bl _item_find
    str w0, [x22], #4
    subs w23, w23, #1
    b.ne 8b
    ADR x21, t_chests
    ADR x22, em_boxid
    mov w23, #N_BOXES
81: ldr x0, [x21], #32
    bl _blk_find
    str w0, [x22], #4
    subs w23, w23, #1
    b.ne 81b
    mov w21, #0                     ; armour items
71: mov w22, #0
72: ADR x9, t_mats
    add x9, x9, x21, lsl #5
    ldr x9, [x9, #24]
    ADR x10, t_slots
    ldr x10, [x10, x22, lsl #3]
    ADR x0, em_str
    mov x1, #128
    CSTR x2, "minecraft:%s_%s"
    stp x9, x10, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    ADR x0, em_str
    bl _item_find
    ADR x9, em_armor
    add x9, x9, x21, lsl #4
    str w0, [x9, x22, lsl #2]
    add w22, w22, #1
    cmp w22, #4
    b.lo 72b
    add w21, w21, #1
    cmp w21, #N_MATS
    b.lo 71b
    ADR x9, _take_fn                ; what somebody takes flies to them
    ADR x10, _entm_take
    str x10, [x9]
    mov w9, #1
    str w9, [x20, #E_READY]
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; _entm_set_models(x0 _model_item, x1 _model_quads, x2 _model_tint_rgb): what draws items and blocks.
; Any may be 0; then those entities stay invisible.
FN _entm_set_models
    ADR x9, em
    str x0, [x9, #E_ITEMFN]
    str x1, [x9, #E_BLOCKFN]
    str x2, [x9, #E_INFOFN]
    ret

; _entm_uploads(x0 fn) -> w0 textures. fn(w0 page, w1 x, w2 y, w3 w, w4 h, x5 const u8 *rgba) for every
; texture read since the last call; the pixels are freed after it. Call it after the frame's
; _entm_build calls and before the frame is encoded.
FN _entm_uploads
    ENTER
    ADR x20, em
    mov x19, x0
    ldr w22, [x20, #E_NUP]
    ADR x21, em_up
    mov w23, #0
1:  cmp w23, w22
    b.hs 2f
    ldp w0, w1, [x21, #UP_PAGE]
    ldp w2, w3, [x21, #UP_Y]
    ldr w4, [x21, #UP_H]
    ldr x5, [x21, #UP_PIX]
    blr x19
    ldr x0, [x21, #UP_PIX]
    bl _free
    add x21, x21, #UP_SIZE
    add w23, w23, #1
    b 1b
2:  str wzr, [x20, #E_NUP]
    mov w0, w22
    LEAVE

; _entm_pages() -> w0 pages of 2048 x 2048 that hold textures so far
FN _entm_pages
    ADR x9, em
    ldr w0, [x9, #E_NPAGES]
    ret

; _entm_part(cstr name, float out[16]) -> w0 1: the matrix that part was last drawn with, column-major,
; camera-relative. It knows the model drawn last: a layer with a model of its own (a slime's shell,
; armour) hides the body's. For tests and for things attached to a mob.
FN _entm_part
    ENTER
    ADR x20, em
    mov x19, x0
    mov x21, x1
    ldr x22, [x20, #E_MODEL]
    cbz x22, 8f
    ldr x23, [x20, #E_SEC]
    ldr w24, [x23, #EH_NAMES+4]
    add x24, x23, x24
    ldr w25, [x23, #EH_STRS+4]
    add x25, x23, x25
    ldr w26, [x22, #MR_N]
    ldr x27, [x22, #MR_PARTS]
    mov w28, #0
1:  cmp w28, w26
    b.hs 8f
    ldrh w9, [x27, #PT_NAME]
    MOV32 w10, 0xFFFF
    cmp w9, w10
    b.eq 2f
    ldr w9, [x24, x9, lsl #2]
    add x1, x25, x9
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
2:  add x27, x27, #PT_SIZE
    add w28, w28, #1
    b 1b
3:  ADR x9, em_pm
    add x9, x9, x28, lsl #6
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x21]
    stp q2, q3, [x21, #32]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
