; Pigs and sheep: spawning, behaviour, physics, hits and their quads.
; Follows Horizon's mobs (goals.rs, goals/stroll.rs, control.rs, living.rs, knockback.rs, anim.rs,
; render.rs). Simpler than there: instead of A* a mob only sets out along straight lines it has
; checked block by block. No babies, breeding, tempting, grazing, wool colours, drops or pushing.
;
; Main thread only. Every draw comes from one generator, so a seed and the same calls give the same
; animals. Mobs live in 48 fixed slots of _mobs_pool.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAX_MOBS, 48
.set BOX_QUADS, 132                 ; most quads of one mob: 11 boxes, twice while it flashes red
.set QUAD_CAP, MAX_MOBS*BOX_QUADS + 64  ; the last 64 stay free for quads that main appends
.set MAX_BOXES, 128                 ; blocks around one move: 4 * 4 * 8

.set SPAWN_MIN, 24                  ; blocks from the player
.set SPAWN_MAX, 64
.set SPAWN_SEEN, 48                 ; nearest spot in front of the player
.set DESPAWN, 96

; One mob
.set MB_STATE, 0                    ; u32 MS_*
.set MB_KIND, 4                     ; u32 0 pig, 1 sheep
.set MB_POS, 8                      ; f64[3], feet
.set MB_VEL, 32
.set MB_PREV, 56                    ; position a tick ago
.set MB_YAW, 80                     ; f32 degrees: walking direction, body, head, and a tick ago
.set MB_BODY, 84
.set MB_BODYO, 88
.set MB_HEAD, 92
.set MB_HEADO, 96
.set MB_PITCH, 100
.set MB_PITCHO, 104
.set MB_LIMB, 108                   ; f32 leg swing: phase, strength, strength a tick ago
.set MB_LSPD, 112
.set MB_LSPDO, 116
.set MB_HEALTH, 120                 ; f32
.set MB_LASTHURT, 124               ; f32 damage of the hit that started MB_INVUL
.set MB_HURT, 128                   ; i32 ticks of red flash left
.set MB_INVUL, 132                  ; i32 from 20 down, only stronger hits count above 10
.set MB_DEATH, 136                  ; i32 ticks since it died
.set MB_AMBIENT, 140                ; i32 rises from -120, the chance in 1000 of a sound
.set MB_PANIC, 144                  ; i32 ticks of panic left
.set MB_NOACT, 148                  ; i32 ticks without the player near
.set MB_JUMPDLY, 152                ; i32
.set MB_GROUND, 156                 ; u32 0 or 1
.set MB_WET, 160                    ; u32 bit 0 in water, bit 1 in lava
.set MB_HCOL, 164                   ; u32 1 when the last move hit a wall
.set MB_SPEED, 168                  ; f32 walking speed, and the forward input
.set MB_ZZA, 172
.set MB_JUMP, 176                   ; u32 wants to jump this tick
.set MB_STILL, 180                  ; i32 ticks the head has held still
.set MB_STILLHEAD, 184              ; f32 where
.set MB_WALK, 188                   ; u32 WK_*
.set MB_LOOK, 192                   ; u32 LK_*
.set MB_LOOKT, 196                  ; i32 time left for MB_LOOK
.set MB_LOOKCD, 200                 ; i32 ticks MB_LOOKAT still counts
.set MB_SMOD, 204                   ; f32 speed factor of the walk
.set MB_WALKT, 208                  ; i32 ticks until the walk is given up
.set MB_STUCK, 212                  ; i32 ticks without getting anywhere
.set MB_LOOKAT, 216                 ; f64[3]
.set MB_REL, 240                    ; f64[2] direction to look around in
.set MB_WANT, 256                   ; f64[2] x, z to walk to
.set MB_DEPTH, 272                  ; f64 liquid above the feet
.set MB_FALL, 280                   ; f32
.set MB_ID, 284                     ; u32
.set MB_SIZE, 288

.set MS_FREE, 0
.set MS_ALIVE, 1
.set MS_DYING, 2
.set WK_NONE, 0
.set WK_STROLL, 1
.set WK_PANIC, 2
.set LK_NONE, 0
.set LK_PLAYER, 1
.set LK_AROUND, 2

.globl _mobs_pool
.zerofill __DATA,__common,_mobs_pool,MAX_MOBS*MB_SIZE,4
.globl _mobs_quads
.zerofill __DATA,__common,_mobs_quads,QUAD_CAP*4*EV_SIZE,6

.set G_RNG, 0                       ; XR
.set G_EAR, 32                      ; f64[3] where the player listens
.set G_TICK, 56                     ; u32
.set G_DELAY, 60                    ; i32 ticks until the next group may come
.set G_NEXTID, 64                   ; u32
.set G_SIZE, 80
.zerofill __DATA,__bss,mobs_g,G_SIZE,4

.section __TEXT,__const
.p2align 3
.globl _mobs_cap
_mobs_cap: .quad QUAD_CAP           ; capacity of _mobs_quads

; Kinds
.set KD_HEIGHT, 0                   ; f64
.set KD_EYE, 8                      ; f64
.set KD_SPEED, 16                   ; f32
.set KD_HEALTH, 20                  ; f32
.set KD_SOUND, 24                   ; u32
.set KD_MODEL, 28                   ; i32 offset from kinds
.set KD_SIZE, 32
kinds:
    .double 0.9, 0.765
    .float 0.25, 10.0
    .long SND_PIG, m_pig - kinds
    .double 1.3, 1.235
    .float 0.23, 8.0
    .long SND_SHEEP, m_sheep - kinds

; Models in vanilla's space: 1/16 block, y down with the ground at 24, facing -z. Boxes hang on the
; pivot of their part. The body's quarter turn is worked into its box.
.set PT_PIVOT, 0                    ; f32[3]
.set PT_POSE, 12                    ; u32 PS_*
.set PT_BOXES, 16                   ; u32
.set PT_SIZE, 20
.set BX_MIN, 0                      ; f32[3]
.set BX_MAX, 12
.set BX_FACES, 24                   ; per face: tile, u0, v0, u1, v1 in texels. In contract order,
.set BX_SIZE, 56                    ; so FACE_DOWN is the upper side in the world
.set PS_BODY, 0
.set PS_HEAD, 1
.set PS_LEG0, 2                     ; swings with cos(phase)
.set PS_LEG1, 3                     ; and half a turn later
.set HIDDEN, 255                    ; tile of a face that another box covers

.macro PART x, y, z, pose, boxes
    .float \x, \y, \z
    .long \pose, \boxes
.endm
.macro CORNERS x0, y0, z0, x1, y1, z1
    .float \x0, \y0, \z0, \x1, \y1, \z1
.endm
.macro FACE tile, u0=0, v0=0, u1=16, v1=16
    .byte \tile, \u0, \v0, \u1, \v1
.endm
; All six sides from a hide tile. That is one flank of the body, 16 long, with the front at u 0 and the
; belly at v 16, its height stretched to the whole tile. So the west side runs backwards.
.macro SIDES tile, w, d
    FACE \tile, 8-\w/2, 0, 8+\w/2, 16
    FACE \tile, 8-\w/2, 0, 8+\w/2, 16
    FACE \tile, 8-\w/2, 0, 8+\w/2, 16
    FACE \tile, 8-\w/2, 0, 8+\w/2, 16
    FACE \tile, 8+\d/2, 0, 8-\d/2, 16
    FACE \tile, 8-\d/2, 0, 8+\d/2, 16
    .p2align 2
.endm
; The end of a leg. The hoof tile is the lowest 8 pixels of one, so it starts at row v0
.macro HOOF v0
    FACE HIDDEN
    FACE T_HOOF, 0, 14, 16, 16
    FACE T_HOOF, 0, \v0
    FACE T_HOOF, 0, \v0
    FACE T_HOOF, 0, \v0
    FACE T_HOOF, 0, \v0
    .p2align 2
.endm
.macro PIGLEG x, z, pose
    PART \x, 18, \z, \pose, 2
    CORNERS -2, 0, -2, 2, 4, 2
    FACE HIDDEN
    FACE HIDDEN
    FACE T_PIG_SKIN, 6, 8, 10, 16
    FACE T_PIG_SKIN, 6, 8, 10, 16
    FACE T_PIG_SKIN, 6, 8, 10, 16
    FACE T_PIG_SKIN, 6, 8, 10, 16
    .p2align 2
    CORNERS -2, 4, -2, 2, 6, 2
    HOOF 12
.endm
.macro SHEEPLEG x, z, pose
    PART \x, 12, \z, \pose, 2
    CORNERS -2.5, -0.5, -2.5, 2.5, 6.5, 2.5
    SIDES T_SHEEP_WOOL, 4, 4
    CORNERS -2, 6, -2, 2, 12, 2
    HOOF 4
.endm

.p2align 2
m_pig:
    .long 6
    PART 0, 12, -6, PS_HEAD, 2
    CORNERS -4, -4, -8, 4, 4, 0
    FACE T_PIG_SKIN, 4, 0, 12, 16
    FACE T_PIG_SKIN, 4, 0, 12, 16
    FACE T_PIG_FACE
    FACE T_PIG_SKIN, 4, 0, 12, 16
    FACE T_PIG_SKIN, 4, 0, 12, 16
    FACE T_PIG_SKIN, 4, 0, 12, 16
    .p2align 2
    CORNERS -2, 0, -9, 2, 3, -8     ; the snout shows the part of the face it covers
    FACE T_PIG_SKIN, 6, 7, 10, 8
    FACE T_PIG_SKIN, 6, 7, 10, 8
    FACE T_PIG_FACE, 4, 8, 12, 14
    FACE HIDDEN
    FACE T_PIG_SKIN, 7, 6, 8, 9
    FACE T_PIG_SKIN, 7, 6, 8, 9
    .p2align 2
    PART 0, 0, 0, PS_BODY, 1
    CORNERS -5, 10, -8, 5, 18, 8
    SIDES T_PIG_SKIN, 10, 16
    PIGLEG -3, 7, PS_LEG0
    PIGLEG 3, 7, PS_LEG1
    PIGLEG -3, -5, PS_LEG1
    PIGLEG 3, -5, PS_LEG0

m_sheep:
    .long 6
    PART 0, 6, -8, PS_HEAD, 2
    CORNERS -3, -4, -6, 3, 2, 2     ; bare skin comes from a corner of the face tile
    FACE T_SHEEP_FACE, 2, 0, 14, 2  ; and the wool on top from its first row
    FACE T_SHEEP_FACE, 2, 13, 4, 15
    FACE T_SHEEP_FACE
    FACE HIDDEN
    FACE T_SHEEP_FACE, 2, 13, 4, 15
    FACE T_SHEEP_FACE, 2, 13, 4, 15
    .p2align 2
    CORNERS -3.6, -4.6, -4.6, 3.6, 2.6, 2.6
    SIDES T_SHEEP_WOOL, 6, 6
    PART 0, 0, 0, PS_BODY, 1        ; the fleece covers the body itself
    CORNERS -5.75, 4.25, -9.75, 5.75, 13.75, 9.75
    SIDES T_SHEEP_WOOL, 8, 16
    SHEEPLEG -3, 7, PS_LEG0
    SHEEPLEG 3, 7, PS_LEG1
    SHEEPLEG -3, -5, PS_LEG1
    SHEEPLEG 3, -5, PS_LEG0

; Corners of each face, counter-clockwise from outside: x | y<<1 | z<<2. Then for the same vertices
; which end of the window they show: u | v<<1.
face_corners:
    .byte 0,1,5,4,  6,7,3,2,  1,0,2,3,  4,5,7,6,  0,4,6,2,  5,1,3,7
face_uv:
    .byte 0,1,3,2,  2,3,1,0,  1,0,2,3,  1,0,2,3,  1,0,2,3,  1,0,2,3
.text

; Register = a float or double constant. Clobbers x17.
.macro FL s, v
    .section __TEXT,__const
    .p2align 2
Lfl\@: .float \v
    .text
    adrp x17, Lfl\@@PAGE
    ldr \s, [x17, Lfl\@@PAGEOFF]
.endm
.macro DB d, v
    .section __TEXT,__const
    .p2align 3
Ldb\@: .double \v
    .text
    adrp x17, Ldb\@@PAGE
    ldr \d, [x17, Ldb\@@PAGEOFF]
.endm
.macro SAVELR
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETLR
    ldp x29, x30, [sp], #16
    ret
.endm
; \r = record of the mob's kind. Clobbers \t.
.macro KIND r, t
    ldr w\t, [x19, #MB_KIND]
    ADR \r, kinds
    add \r, \r, x\t, lsl #5         ; KD_SIZE
.endm
; Aabb::expand_towards on one axis
.macro EXPAND lo, hi, v, t
    fcmp \v, #0.0
    fadd \t, \lo, \v
    fcsel \lo, \t, \lo, mi
    fadd \t, \hi, \v
    fcsel \hi, \t, \hi, gt
.endm
; An angle to -180..180. Clobbers s16-s18, x17.
.macro WRAP r
    FL s16, 360.0
    FL s17, 180.0
    fadd \r, \r, s17
    fdiv s18, \r, s16
    frintm s18, s18
    fmul s18, s18, s16
    fsub \r, \r, s18
    fsub \r, \r, s17
.endm
.macro RNG
    ADR x0, mobs_g                  ; G_RNG is 0
.endm

; Lapproach(s0 from, s1 to, s2 max) -> s0: from turned towards to by at most max degrees. Leaf.
Lapproach:
    fsub s1, s1, s0
    WRAP s1
    fneg s3, s2
    fminnm s1, s1, s2
    fmaxnm s1, s1, s3
    fadd s0, s0, s1
    ret

; Lwithin(s0 angle, s1 center, s2 max) -> s0: the angle, held within max degrees of the center. Leaf.
Lwithin:
    fsub s0, s1, s0
    WRAP s0
    fneg s3, s2
    fminnm s0, s0, s2
    fmaxnm s0, s0, s3
    fsub s0, s1, s0
    ret

; Langle(d0 y, d1 x) -> s0 atan2 in degrees
Langle:
    SAVELR
    bl _atan2
    DB d1, 57.29577951308232
    fmul d0, d0, d1
    fcvt s0, d0
    RETLR

; ---------------------------------------------------------------------------------------------
; World queries. x19 = the mob whose size counts.
; ---------------------------------------------------------------------------------------------

; Lbody(x0 out[6]): the mob's box. Lbox_at takes the feet in d0-d2. Leaf. Keep x0.
Lbody:
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
Lbox_at:
    KIND x9, 10
    ldr d4, [x9, #KD_HEIGHT]
    DB d3, 0.45
    fsub d5, d0, d3
    stp d5, d1, [x0]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [x0, #16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [x0, #32]
    ret

; Lscan(x0 bounds[6], x1 out or NULL) -> w0 number of collision boxes that overlap the bounds, put
; into out (at most MAX_BOXES). Without out it stops at the first and returns 1.
Lscan:
    ENTER 48*BOX_MAX
    mov x20, x1
    ldp d8, d9, [x0]
    ldp d10, d11, [x0, #16]
    ldp d12, d13, [x0, #32]
    fcvtms w21, d8                  ; first cells, and one past the last
    fcvtms w22, d9
    fcvtms w23, d10
    fcvtps w24, d11
    fcvtps w25, d12
    fcvtps w26, d13
    sub w22, w22, #1                ; a fence reaches half a block above its cell
    mov w28, #0
1:  cmp w22, w25
    b.ge 9f
    mov w27, w23
2:  cmp w27, w26
    b.ge 7f
    mov w19, w21
3:  cmp w19, w24
    b.ge 6f
    mov w0, w19
    mov w1, w22
    mov w2, w27
    bl _world_get_block
    cbz w0, 5f
    mov w1, w0
    mov x0, sp
    mov w2, w19
    mov w3, w22
    mov w4, w27
    bl _block_boxes
    mov x9, sp
4:  cbz w0, 5f
    sub w0, w0, #1
    ldp d0, d1, [x9], #16
    ldp d2, d3, [x9], #16
    ldp d4, d5, [x9], #16
    fcmp d0, d11
    b.pl 4b
    fcmp d3, d8
    b.le 4b
    fcmp d1, d12
    b.pl 4b
    fcmp d4, d9
    b.le 4b
    fcmp d2, d13
    b.pl 4b
    fcmp d5, d10
    b.le 4b
    add w28, w28, #1
    cbz x20, 9f
    stp d0, d1, [x20], #16
    stp d2, d3, [x20], #16
    stp d4, d5, [x20], #16
    cmp w28, #MAX_BOXES
    b.ne 4b
    b 9f
5:  add w19, w19, #1
    b 3b
6:  add w27, w27, #1
    b 2b
7:  add w22, w22, #1
    b 1b
9:  mov w0, w28
    LEAVE

; Lfluid(x0 bounds[6]) -> w0 bit 0 water, bit 1 lava in the bounds shrunk by 0.001, d0 height of the
; highest surface above their lower edge
Lfluid:
    ENTER
    ldp d8, d9, [x0]
    ldp d10, d11, [x0, #16]
    ldp d12, d13, [x0, #32]
    DB d0, 0.001
    fadd d8, d8, d0
    fadd d14, d9, d0
    fadd d10, d10, d0
    fsub d11, d11, d0
    fsub d12, d12, d0
    fsub d13, d13, d0
    fcvtms w21, d8
    fcvtms w22, d14
    fcvtms w23, d10
    fcvtps w24, d11
    fcvtps w25, d12
    fcvtps w26, d13
    mov w28, #0
    movi d15, #0
1:  cmp w22, w25
    b.ge 9f
    mov w27, w23
2:  cmp w27, w26
    b.ge 7f
    mov w19, w21
3:  cmp w19, w24
    b.ge 6f
    mov w0, w19
    mov w1, w22
    mov w2, w27
    bl _world_get_block
    STATEREC 9, 0, 10
    ldrh w20, [x9, #ST_FLUID]       ; and ST_FLEVEL
    tst w20, #0xff
    b.eq 5f
    mov w0, w19
    add w1, w22, #1
    mov w2, w27
    bl _world_get_block
    ubfx w9, w20, #8, #4            ; amount / 9, a source is 8; full if there is more above it
    and w20, w20, #0xff
    scvtf d1, w9
    fmov d2, #9.0
    fdiv d1, d1, d2
    fmov d2, #1.0
    FLUIDOF 9, 0, 10
    cmp w9, w20
    fcsel d1, d2, d1, eq
    scvtf d0, w22
    fadd d0, d0, d1
    fcmp d0, d14
    b.mi 5f
    fsub d0, d0, d9
    fmax d15, d15, d0
    cmp w20, #1
    mov w9, #1
    cinc w9, w9, ne
    orr w28, w28, w9
5:  add w19, w19, #1
    b 3b
6:  add w27, w27, #1
    b 2b
7:  add w22, w22, #1
    b 1b
9:  mov w0, w28
    fmov d0, d15
    LEAVE

; Lloaded(d0 x, d1 z) -> w0 1 if the chunk there has its blocks
Lloaded:
    SAVELR
    fcvtms w0, d0
    fcvtms w1, d1
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    cbz x0, 1f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    cset w0, ge
1:  RETLR

; sees_block(ctx: start, end; w1 x, w2 y, w3 z) -> 1 if the block stops the line between them
sees_block:
    ENTER 48*BOX_MAX+32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _world_get_block
    cbz w0, 9f
    mov w1, w0
    add x0, sp, #32
    mov w2, w20
    mov w3, w21
    mov w4, w22
    bl _block_boxes
    mov w20, w0
    add x21, sp, #32
1:  cbz w20, 8f
    sub w20, w20, #1
    mov x0, x21
    add x21, x21, #48
    ldp x1, x2, [x19]
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------------------------------------
; Sound and damage
; ---------------------------------------------------------------------------------------------

; Lplay(w0 sound, s0 volume, s1 pitch or 0 for a voice): fades out over 16 blocks from the player.
; A voice's pitch is 1 +- 0.2.
Lplay:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str x0, [sp, #32]
    fmov s8, s0
    fmov s9, s1
    fcmp s1, #0.0
    b.ne 1f
    RNG
    bl _xr_float
    fmov s9, s0
    RNG
    bl _xr_float
    fsub s9, s9, s0
    FL s1, 0.2
    fmul s9, s9, s1
    fmov s1, #1.0
    fadd s9, s9, s1
1:  ADR x9, mobs_g
    ldp d0, d1, [x9, #G_EAR]
    ldr d2, [x9, #G_EAR+16]
    ldp d3, d4, [x19, #MB_POS]
    ldr d5, [x19, #MB_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #16.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    fcmp s0, #0.0
    b.le 9f
    fmul s0, s0, s8
    fmov s1, s9
    ldr w0, [sp, #32]
    bl _audio_play
9:  ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lhurt(s0 damage, w0 1 to push it away from the source, d1 x and d2 z from the mob to the source)
Lhurt:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str x20, [sp, #32]
    fmov d8, d1
    fmov d9, d2
    mov w20, w0
    ldr w9, [x19, #MB_STATE]
    cmp w9, #MS_ALIVE
    b.ne 9f
    ldr w9, [x19, #MB_INVUL]
    ldr s1, [x19, #MB_LASTHURT]
    ldr s2, [x19, #MB_HEALTH]
    cmp w9, #10
    b.le 1f
    fcmp s0, s1                     ; still hurt: only what is above the last hit counts
    b.le 9f
    fsub s1, s0, s1
    fsub s2, s2, s1
    stp s2, s0, [x19, #MB_HEALTH]
    fcmp s2, #0.0
    b.le 4f
    b 9f
1:  fsub s2, s2, s0
    stp s2, s0, [x19, #MB_HEALTH]
    mov w9, #10
    mov w10, #20
    stp w9, w10, [x19, #MB_HURT]
    mov w9, #40
    stp w9, wzr, [x19, #MB_PANIC]   ; and MB_NOACT
    mov w9, #-120
    str w9, [x19, #MB_AMBIENT]
    cbz w20, 3f
    ; knockback with 0.4
2:  fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    DB d1, 1.0e-5
    fcmp d0, d1
    b.pl 1f
    RNG                             ; right on top of it: any direction
    bl _xr_double
    fmov d1, #0.5
    fsub d8, d0, d1
    RNG
    bl _xr_double
    fmov d1, #0.5
    fsub d9, d0, d1
    b 2b
1:  fsqrt d0, d0
    DB d3, 0.4
    fdiv d0, d3, d0
    fmul d1, d8, d0
    fmul d2, d9, d0
    ldp d4, d5, [x19, #MB_VEL]
    ldr d6, [x19, #MB_VEL+16]
    fmov d7, #0.5
    fmul d4, d4, d7
    fsub d4, d4, d1
    fmul d6, d6, d7
    fsub d6, d6, d2
    fmul d0, d5, d7
    fadd d0, d0, d3
    fmin d0, d0, d3
    ldr w9, [x19, #MB_GROUND]
    cmp w9, #0
    fcsel d5, d0, d5, ne
    stp d4, d5, [x19, #MB_VEL]
    str d6, [x19, #MB_VEL+16]
3:  mov w0, #SND_HURT
    FL s0, 0.6
    fmov s1, #1.0
    bl Lplay
    ldr s0, [x19, #MB_HEALTH]
    fcmp s0, #0.0
    b.le 4f
    KIND x9, 10
    ldr w0, [x9, #KD_SOUND]
    fmov s0, #1.0
    movi d1, #0
    bl Lplay
    b 9f
4:  ; Dead: it falls over for 20 ticks
    str wzr, [x19, #MB_HEALTH]
    mov w9, #MS_DYING
    str w9, [x19, #MB_STATE]
    str wzr, [x19, #MB_DEATH]
    stp wzr, wzr, [x19, #MB_WALK]   ; and MB_LOOK
    KIND x9, 10
    ldr w0, [x9, #KD_SOUND]
    fmov s0, #1.0
    FL s1, 0.7
    bl Lplay
9:  ldp d8, d9, [sp, #16]
    ldr x20, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------------------------------------
; Where to walk
; ---------------------------------------------------------------------------------------------

; Ltrace(d0 x, d1 z, x0 end[3]) -> w0 half-block steps that work, w1 1 if that is all of them.
; Walks the mob's box along the line from where it is: up one block at a time, down at most three,
; never into liquid. A mob that swims may stay in it, and keeps its height.
.set TR_BOX, 0
.set TR_ALT, 48
Ltrace:
    ENTER 96
    mov x28, x0
    ldp d8, d9, [x19, #MB_POS]      ; d8-d10 the last good place
    ldr d10, [x19, #MB_POS+16]
    fsub d11, d0, d8
    fsub d12, d1, d10
    fmul d0, d11, d11
    fmul d1, d12, d12
    fadd d0, d0, d1
    fsqrt d0, d0
    fadd d0, d0, d0
    fcvtps w22, d0
    cmp w22, #1
    csinc w22, w22, wzr, ge
    scvtf d0, w22
    fdiv d11, d11, d0
    fdiv d12, d12, d0
    mov w23, #0
    ldr w24, [x19, #MB_WET]
    cbz w24, 1f
    frintm d9, d9
1:  cmp w23, w22
    b.eq 9f
    fadd d13, d8, d11               ; d13-d15 the next one
    fadd d14, d10, d12
    fmov d15, d9
    fmov d0, d13
    fmov d1, d14
    bl Lloaded
    cbz w0, 9f
    mov x0, sp
    fmov d0, d13
    fmov d1, d15
    fmov d2, d14
    bl Lbox_at
    mov x1, #0
    bl Lscan
    cbz w0, 2f
    ; Blocked: over it, with room to jump here as well
    fmov d0, #1.0
    fadd d15, d15, d0
    mov x0, sp
    fmov d0, d8
    fmov d1, d15
    fmov d2, d10
    bl Lbox_at
    mov x1, #0
    bl Lscan
    cbnz w0, 9f
    mov x0, sp
    fmov d0, d13
    fmov d1, d15
    fmov d2, d14
    bl Lbox_at
    mov x1, #0
    bl Lscan
    cbnz w0, 9f
2:  cbnz w24, 5f
    ; Down to the ground, half a block at a time
3:  mov x0, sp
    fmov d0, d13
    fmov d1, d15
    fmov d2, d14
    bl Lbox_at
    fmov d1, #0.5
    fsub d1, d15, d1
    str d15, [sp, #TR_BOX+32]
    str d1, [sp, #TR_BOX+8]
    mov x1, #0
    bl Lscan
    cbnz w0, 4f
    fmov d1, #0.5
    fsub d15, d15, d1
    fsub d0, d9, d15
    fmov d1, #3.0
    fcmp d0, d1
    b.gt 9f
    b 3b
4:  mov x0, sp
    fmov d0, d13
    fmov d1, d15
    fmov d2, d14
    bl Lbox_at
    bl Lfluid
    cbnz w0, 9f
5:  fmov d8, d13
    fmov d9, d15
    fmov d10, d14
    add w23, w23, #1
    b 1b
9:  stp d8, d9, [x28]
    str d10, [x28, #16]
    mov w0, w23
    cmp w23, w22
    cset w1, eq
    LEAVE

; Lpick(w0 radius) -> w0 1 and MB_WANT: the best of ten random spots. A line that works to its end
; beats one that does not, grass beats other ground, and land beats everything for a swimmer.
Lpick:
    ENTER 32
    mov w20, w0
    add w21, w20, w20
    add w21, w21, #1
    mov w22, #10
    movi d8, #0                     ; best score
1:  RNG
    mov w1, w21
    bl _xr_bound
    sub w23, w0, w20
    RNG
    mov w1, w21
    bl _xr_bound
    sub w24, w0, w20
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    frintm d0, d0
    frintm d1, d1
    scvtf d2, w23
    scvtf d3, w24
    fmov d4, #0.5
    fadd d0, d0, d2
    fadd d0, d0, d4
    fadd d1, d1, d3
    fadd d1, d1, d4
    mov x0, sp
    bl Ltrace
    cmp w0, #2
    b.lo 5f
    fmov s9, #8.0
    cbnz w1, 2f
    scvtf s9, w0
    FL s0, 0.1
    fmul s9, s9, s0
2:  ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w0, d0
    fmov d3, #0.5
    fsub d1, d1, d3
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    IS_GRASS 0, 9, 3f
    fmov s0, #2.0
    fadd s9, s9, s0
3:  ldr w9, [x19, #MB_WET]
    cbz w9, 4f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    sub sp, sp, #48
    mov x0, sp
    bl Lbox_at
    bl Lfluid
    add sp, sp, #48
    cbnz w0, 4f
    fmov s0, #20.0
    fadd s9, s9, s0
4:  fcmp s9, s8
    b.le 5f
    fmov s8, s9
    ldr d0, [sp]
    ldr d1, [sp, #16]
    stp d0, d1, [x19, #MB_WANT]
    fmov s0, #10.0
    fcmp s8, s0
    b.ge 6f
5:  subs w22, w22, #1
    b.ne 1b
6:  fcmp s8, #0.0
    cset w0, gt
    LEAVE

; Lset_out(w0 WK_*, s0 speed factor): starts walking to MB_WANT, instead of looking around
Lset_out:
    str w0, [x19, #MB_WALK]
    str s0, [x19, #MB_SMOD]
    ldr w9, [x19, #MB_WET]
    cmp w9, #0
    mov w10, #240
    mov w11, #800
    csel w10, w10, w11, eq
    stp w10, wzr, [x19, #MB_WALKT]
    ldr w9, [x19, #MB_LOOK]
    cmp w9, #LK_AROUND
    b.ne 1f
    str wzr, [x19, #MB_LOOK]
1:  ret

; ---------------------------------------------------------------------------------------------
; The tick. x19 = mob, x20 = PL, x21 = the frame below.
; ---------------------------------------------------------------------------------------------
.set FR_BOX, 0
.set FR_MOVE, 48
.set FR_RES, 72
.set FR_Q, 96
.set FR_IN, 144                     ; f64[3] movement input
.set FR_ACC, 168
.set FR_NEAR, 192                   ; f64 horizontal distance to the player, squared
.set FR_NEAR3, 200                  ; f64 with the height
.set FR_FRICTION, 208               ; f32
.set FR_BOXES, 224
.set FR_SIZE, FR_BOXES + MAX_BOXES*48

; Lgoals(): starts and stops what the mob does. Like Horizon's selector it decides every other tick.
; Panic beats strolling, which beats looking around; looking at the player goes with walking.
Lgoals:
    SAVELR
    ADR x9, mobs_g
    ldr w9, [x9, #G_TICK]
    ldr w10, [x19, #MB_ID]
    add w9, w9, w10
    tbnz w9, #0, Lgoals_run

    ; What ends
    ldp w9, w10, [x19, #MB_LOOK]
    cmp w9, #LK_AROUND
    b.eq 1f
    cmp w9, #LK_PLAYER
    b.ne 3f
    ldr s0, [x20, #PL_HEALTH]
    fcmp s0, #0.0
    b.le 2f
    ldr d0, [x21, #FR_NEAR3]
    DB d1, 36.0
    fcmp d0, d1
    b.gt 2f
    cmp w10, #0
    b.gt 3f
    b 2f
1:  tbz w10, #31, 3f
2:  str wzr, [x19, #MB_LOOK]
3:
    ; Walking starts from firm ground or from the water
    ldp w9, w10, [x19, #MB_GROUND]
    orr w9, w9, w10
    cbz w9, 6f
    ldr w9, [x19, #MB_WALK]
    ldr w10, [x19, #MB_PANIC]
    cmp w10, #0
    b.le 4f
    cmp w9, #WK_PANIC
    b.eq 6f
    mov w0, #5
    bl Lpick
    cbz w0, 6f
    mov w0, #WK_PANIC
    fmov s0, #1.25
    bl Lset_out
    b 6f
4:  cbnz w9, 6f
    ldr w10, [x19, #MB_NOACT]
    cmp w10, #100
    b.ge 6f
    RNG
    mov w1, #60
    bl _xr_bound
    cbnz w0, 6f
    ldr w9, [x19, #MB_WET]
    cmp w9, #0
    mov w0, #10
    mov w9, #15
    csel w0, w0, w9, eq
    bl Lpick
    cbz w0, 6f
    mov w0, #WK_STROLL
    fmov s0, #1.0
    bl Lset_out

6:  ; Look at a player within 6 blocks that it can see
    ldr w9, [x19, #MB_LOOK]
    cmp w9, #LK_PLAYER
    b.eq 8f
    RNG
    bl _xr_float
    FL s1, 0.02
    fcmp s0, s1
    b.pl 7f
    ldr s0, [x20, #PL_HEALTH]
    fcmp s0, #0.0
    b.le 7f
    ldr d0, [x21, #FR_NEAR3]
    DB d1, 36.0
    fcmp d0, d1
    b.gt 7f
    bl Lsees
    cbz w0, 7f
    RNG
    mov w1, #40
    bl _xr_bound
    add w0, w0, #41
    lsr w0, w0, #1
    mov w9, #LK_PLAYER
    stp w9, w0, [x19, #MB_LOOK]
    b 8f
7:  ; Look around, only when it stands idle
    ldr w9, [x19, #MB_LOOK]
    ldr w10, [x19, #MB_WALK]
    orr w9, w9, w10
    cbnz w9, 8f
    RNG
    bl _xr_float
    FL s1, 0.02
    fcmp s0, s1
    b.pl 8f
    RNG
    bl _xr_double
    DB d1, 6.283185307179586
    fmul d0, d0, d1
    str d0, [x21, #FR_Q]
    bl _jm_cos
    fcvt d0, s0
    str d0, [x19, #MB_REL]
    ldr d0, [x21, #FR_Q]
    bl _jm_sin
    fcvt d0, s0
    str d0, [x19, #MB_REL+8]
    RNG
    mov w1, #20
    bl _xr_bound
    add w0, w0, #20
    mov w9, #LK_AROUND
    stp w9, w0, [x19, #MB_LOOK]
8:  ldr w9, [x19, #MB_LOOK]
    cmp w9, #LK_PLAYER
    b.ne Lgoals_run
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    b 1f
Lgoals_run:
    ldr w9, [x19, #MB_LOOK]
    cmp w9, #LK_AROUND
    b.ne 9f
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    ldp d3, d4, [x19, #MB_REL]
    fadd d0, d0, d3
    fadd d2, d2, d4
    KIND x9, 10
    ldr d3, [x9, #KD_EYE]
    fadd d1, d1, d3
1:  stp d0, d1, [x19, #MB_LOOKAT]
    str d2, [x19, #MB_LOOKAT+16]
    ldr w9, [x19, #MB_LOOKT]
    sub w9, w9, #1
    mov w10, #2
    stp w9, w10, [x19, #MB_LOOKT]   ; and MB_LOOKCD
9:  RETLR

; Lsees() -> w0 1 if no block is between the mob's eyes and the player's
Lsees:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    KIND x9, 10
    ldr d3, [x9, #KD_EYE]
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    fadd d1, d1, d3
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp, #40]
    str d2, [sp, #56]
    add x0, sp, #16
    add x1, sp, #40
    stp x0, x1, [sp, #64]
    ADR x2, sees_block
    add x3, sp, #64
    bl _ray_traverse
    cmp x0, #0
    cset w0, eq
    ldp x29, x30, [sp], #80
    ret

; Lsteer(): MoveControl. Turns to MB_WANT and walks, jumps up a block, and gives up at the goal,
; before a danger that was not there when it set out, or when it gets nowhere.
Lsteer:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    ldr w9, [x19, #MB_WALK]
    cbz w9, 8f
    ldp w9, w10, [x19, #MB_WALKT]
    subs w9, w9, #1
    b.le 8f
    ldr d0, [x19, #MB_POS]          ; MB_PREV is the same by now, so measure by the velocity
    ldp d2, d3, [x19, #MB_VEL]
    ldr d3, [x19, #MB_VEL+16]
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d2, d2, d3
    DB d3, 1.0e-5
    fcmp d2, d3
    cinc w10, w10, mi
    csel w10, w10, wzr, mi
    stp w9, w10, [x19, #MB_WALKT]
    cmp w10, #30
    b.gt 8f
    ldr d1, [x19, #MB_POS+16]
    ldp d2, d3, [x19, #MB_WANT]
    fsub d1, d3, d1                 ; z
    fsub d0, d2, d0                 ; x
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    DB d3, 0.09
    fcmp d2, d3
    b.mi 8f
    fmov d3, d0
    fmov d0, d1
    fmov d1, d3
    bl Langle
    FL s1, 90.0
    fsub s1, s0, s1
    ldr s0, [x19, #MB_YAW]
    FL s2, 90.0
    bl Lapproach
    WRAP s0
    str s0, [x19, #MB_YAW]
    ; Heading, for looking ahead
    FL s1, 0.017453292
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d9, s0
    fmov d0, d8
    bl _jm_cos
    fcvt d10, s0
    bl Ldanger
    cbnz w0, 8f
    KIND x9, 10
    ldr s0, [x9, #KD_SPEED]
    ldr s1, [x19, #MB_SMOD]
    fmul s0, s0, s1
    stp s0, s0, [x19, #MB_SPEED]    ; and MB_ZZA
    ; A wall ahead that is one block high
    ldr w9, [x19, #MB_HCOL]
    ldr w10, [x19, #MB_GROUND]
    tst w9, w10
    b.eq 9f
    DB d3, 0.25
    fmul d4, d9, d3
    fmul d5, d10, d3
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    fadd d0, d0, d4
    fadd d2, d2, d5
    fmov d3, #1.0
    fadd d1, d1, d3
    add x0, x21, #FR_Q
    bl Lbox_at
    mov x1, #0
    bl Lscan
    cbnz w0, 9f
    mov w9, #1
    str w9, [x19, #MB_JUMP]
    b 9f
8:  str wzr, [x19, #MB_WALK]
    str wzr, [x19, #MB_ZZA]
9:  ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lground_near(d0 x, d2 z) -> w0 1 if a block is at most 3 below the mob's height there, or beside it
Lground_near:
    SAVELR
    add x0, x21, #FR_Q
    ldr d1, [x19, #MB_POS+8]
    bl Lbox_at
    ldr d1, [x19, #MB_POS+8]
    DB d2, 3.01
    fsub d2, d1, d2
    str d2, [x0, #8]
    fmov d2, #1.0
    fadd d2, d1, d2
    str d2, [x0, #32]
    mov x1, #0
    bl Lscan
    RETLR

; Ldanger(d9 x, d10 z heading) -> w0 1 if 0.7 blocks ahead there is a drop of more than 3, liquid,
; or no chunk. A swimmer only minds the last.
Ldanger:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d8, d11, [sp, #16]
    DB d2, 0.7
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    fmul d3, d9, d2
    fmul d4, d10, d2
    fadd d8, d0, d3
    fadd d11, d1, d4
    fmov d0, d8
    fmov d1, d11
    bl Lloaded
    cbz w0, 8f
    ldr w9, [x19, #MB_WET]
    cbnz w9, 7f
    fmov d0, d8
    fmov d2, d11
    bl Lground_near
    cbz w0, 8f
    fcvtms w0, d8
    ldr d1, [x19, #MB_POS+8]
    DB d2, 0.1
    fsub d1, d1, d2
    fcvtms w1, d1
    fcvtms w2, d11
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cbnz w9, 8f
    fcvtms w0, d8
    ldr d1, [x19, #MB_POS+8]
    DB d2, 0.1
    fadd d1, d1, d2
    fcvtms w1, d1
    fcvtms w2, d11
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cbnz w9, 8f
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  ldp d8, d11, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Llook(): LookControl. The head turns 10 degrees a tick, the pitch up to 40 at once.
Llook:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    str wzr, [x19, #MB_PITCH]
    ldr w9, [x19, #MB_LOOKCD]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x19, #MB_LOOKCD]
    KIND x9, 10
    ldr d3, [x9, #KD_EYE]
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    fadd d1, d1, d3
    ldp d4, d5, [x19, #MB_LOOKAT]
    ldr d6, [x19, #MB_LOOKAT+16]
    fsub d8, d4, d0
    fsub d9, d5, d1
    fsub d10, d6, d2
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d1, d0, d1
    fsqrt d1, d1
    fmov d0, d9
    bl Langle
    fneg s1, s0
    movi d0, #0
    FL s2, 40.0
    bl Lapproach
    str s0, [x19, #MB_PITCH]
    fmov d0, d10
    fmov d1, d8
    bl Langle
    FL s1, 90.0
    fsub s1, s0, s1
    b 2f
1:  ldr s1, [x19, #MB_BODY]
2:  ldr s0, [x19, #MB_HEAD]
    fmov s2, #10.0
    bl Lapproach
    ldr w9, [x19, #MB_WALK]
    cbz w9, 3f
    ldr s1, [x19, #MB_BODY]
    FL s2, 75.0
    bl Lwithin
3:  str s0, [x19, #MB_HEAD]
    ldp d8, d9, [sp, #16]
    ldr d10, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lturn_body(): BodyRotationControl. A walking body faces its way. A standing one follows the head
; when that turns far, or slowly once it has held still.
Lturn_body:
    SAVELR
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    ldr d2, [x19, #MB_PREV]
    ldr d3, [x19, #MB_PREV+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    DB d1, 2.5e-7
    fcmp d0, d1
    b.le 1f
    ldr s1, [x19, #MB_YAW]
    str s1, [x19, #MB_BODY]
    ldr s0, [x19, #MB_HEAD]
    FL s2, 75.0
    bl Lwithin
    str s0, [x19, #MB_HEAD]
    str wzr, [x19, #MB_STILL]
    str s0, [x19, #MB_STILLHEAD]
    b 9f
1:  ldr s1, [x19, #MB_HEAD]
    ldr s0, [x19, #MB_STILLHEAD]
    fabd s0, s1, s0
    fmov s2, #15.0
    fcmp s0, s2
    FL s2, 75.0
    b.le 2f
    str wzr, [x19, #MB_STILL]
    str s1, [x19, #MB_STILLHEAD]
    b 3f
2:  ldr w9, [x19, #MB_STILL]
    add w9, w9, #1
    str w9, [x19, #MB_STILL]
    subs w9, w9, #10
    b.le 9f
    mov w10, #10
    cmp w9, w10
    csel w9, w9, w10, lt
    sub w9, w10, w9
    scvtf s3, w9
    fmov s4, #10.0
    fdiv s3, s3, s4
    fmul s2, s2, s3
3:  ldr s0, [x19, #MB_BODY]
    bl Lwithin
    str s0, [x19, #MB_BODY]
9:  RETLR

; Laccelerate(s0 speed): adds the forward input, turned by the yaw, to the velocity
Laccelerate:
    SAVELR
    stp xzr, xzr, [x21, #FR_IN]
    ldr s1, [x19, #MB_ZZA]
    fcvt d1, s1
    str d1, [x21, #FR_IN+16]
    ldr s1, [x19, #MB_YAW]
    add x0, x21, #FR_ACC
    add x1, x21, #FR_IN
    bl _jm_input_vector
    ldr d0, [x21, #FR_ACC]
    ldr d1, [x21, #FR_ACC+16]
    ldr d2, [x19, #MB_VEL]
    ldr d3, [x19, #MB_VEL+16]
    fadd d2, d2, d0
    fadd d3, d3, d1
    str d2, [x19, #MB_VEL]
    str d3, [x19, #MB_VEL+16]
    RETLR

; Lmove(): Entity.move by the velocity, with steps of 0.6, and the damage of a fall
Lmove:
    SAVELR
    ; Within MAX_BOXES: at most 1 block sideways and 4 up or down
    ldp d0, d1, [x19, #MB_VEL]
    ldr d2, [x19, #MB_VEL+16]
    fmov d3, #1.0
    fmov d4, #-1.0
    fminnm d0, d0, d3
    fmaxnm d0, d0, d4
    fminnm d2, d2, d3
    fmaxnm d2, d2, d4
    fmov d3, #4.0
    fmov d4, #-4.0
    fminnm d1, d1, d3
    fmaxnm d1, d1, d4
    stp d0, d1, [x21, #FR_MOVE]
    str d2, [x21, #FR_MOVE+16]
    ; Not out of the loaded world, where the ground would be missing
    ldr d3, [x19, #MB_POS]
    ldr d4, [x19, #MB_POS+16]
    fadd d0, d3, d0
    fadd d1, d4, d2
    bl Lloaded
    cbnz w0, 1f
    b 2f
    ; Nor over an edge with more than 3 blocks below, as leftover speed or a turn could do past
    ; Ldanger. Only a hit throws a mob down there.
1:  ldr w9, [x19, #MB_GROUND]
    ldr w10, [x19, #MB_HURT]
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.ne 3f
    ldr d0, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    ldr d3, [x21, #FR_MOVE]
    ldr d4, [x21, #FR_MOVE+16]
    fcmp d3, #0.0
    fccmp d4, d3, #0, eq
    b.eq 3f                         ; stands still
    fadd d0, d0, d3
    fadd d2, d2, d4
    bl Lground_near
    cbnz w0, 3f
2:  str xzr, [x21, #FR_MOVE]
    str xzr, [x21, #FR_MOVE+16]
    str xzr, [x19, #MB_VEL]
    str xzr, [x19, #MB_VEL+16]
3:  add x0, x21, #FR_BOX
    bl Lbody
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    ldp d16, d17, [x21, #FR_MOVE]
    ldr d18, [x21, #FR_MOVE+16]
    EXPAND d0, d3, d16, d6
    EXPAND d1, d4, d17, d6
    EXPAND d2, d5, d18, d6
    DB d6, 0.6001
    fadd d4, d4, d6
    DB d6, 0.0001
    fsub d1, d1, d6
    stp d0, d1, [x21, #FR_Q]
    stp d2, d3, [x21, #FR_Q+16]
    stp d4, d5, [x21, #FR_Q+32]
    add x0, x21, #FR_Q
    add x1, x21, #FR_BOXES
    bl Lscan
    mov w4, w0
    add x0, x21, #FR_RES
    add x1, x21, #FR_BOX
    add x2, x21, #FR_MOVE
    add x3, x21, #FR_BOXES
    ldr w5, [x19, #MB_GROUND]
    bl _phys_step

    ldp d0, d1, [x21, #FR_MOVE]
    ldr d2, [x21, #FR_MOVE+16]
    ldp d3, d4, [x21, #FR_RES]
    ldr d5, [x21, #FR_RES+16]
    ldp d6, d7, [x19, #MB_POS]
    ldr d16, [x19, #MB_POS+16]
    fadd d6, d6, d3
    fadd d7, d7, d4
    fadd d16, d16, d5
    stp d6, d7, [x19, #MB_POS]
    str d16, [x19, #MB_POS+16]
    mov w9, #0                      ; wall
    mov w10, #0                     ; ground
    DB d16, 1.0e-5
    fabd d6, d3, d0
    fcmp d6, d16
    b.mi 2f
    mov w9, #1
    str xzr, [x19, #MB_VEL]
2:  fabd d6, d5, d2
    fcmp d6, d16
    b.mi 3f
    mov w9, #1
    str xzr, [x19, #MB_VEL+16]
3:  fcmp d1, d4
    b.eq 4f
    str xzr, [x19, #MB_VEL+8]
    fcmp d1, #0.0
    cset w10, mi
4:  str w9, [x19, #MB_HCOL]
    str w10, [x19, #MB_GROUND]
    ldr s0, [x19, #MB_FALL]
    fcvt s1, d4
    fsub s1, s0, s1
    fcmp s1, s0
    fcsel s0, s1, s0, gt
    ldr w9, [x19, #MB_WET]
    movi d2, #0
    cmp w9, #0
    fcsel s0, s0, s2, eq
    str s0, [x19, #MB_FALL]
    cbz w10, 9f
    str wzr, [x19, #MB_FALL]
    FL s1, 2.9999                   ; one point for each block past three
    fsub s0, s0, s1
    frintm s0, s0
    fcmp s0, #0.0
    b.le 9f
    mov w0, #0
    bl Lhurt
9:  RETLR

; Ltravel(): walking, falling and swimming
Ltravel:
    SAVELR
    ldr w9, [x19, #MB_WET]
    cbnz w9, 5f
    fmov s0, #1.0
    str s0, [x21, #FR_FRICTION]
    FL s0, 0.02
    ldr w9, [x19, #MB_GROUND]
    cbz w9, 2f
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    DB d3, 0.500001
    fsub d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    STATEREC 9, 0, 10
    ldr s1, [x9, #ST_FRICTION]
    str s1, [x21, #FR_FRICTION]
    ldr s0, [x19, #MB_SPEED]
    FL s2, 0.6
    fcmp s1, s2
    b.le 2f
    fmul s2, s1, s1
    fmul s2, s2, s1
    FL s3, 0.21600002
    fdiv s2, s3, s2
    fmul s0, s0, s2
2:  bl Laccelerate
    bl Lmove
    ldp d0, d1, [x19, #MB_VEL]
    ldr d2, [x19, #MB_VEL+16]
    DB d3, 0.08
    fsub d1, d1, d3
    ldr s3, [x21, #FR_FRICTION]
    FL s4, 0.91
    fmul s3, s3, s4
    fcvt d3, s3
    FL s4, 0.98
    fcvt d4, s4
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    stp d0, d1, [x19, #MB_VEL]
    str d2, [x19, #MB_VEL+16]
    b 9f

5:  FL s0, 0.02
    bl Laccelerate
    bl Lmove
    ldp d0, d1, [x19, #MB_VEL]
    ldr d2, [x19, #MB_VEL+16]
    FL s3, 0.8
    fcvt d3, s3
    fmov d4, #0.5
    ldr w9, [x19, #MB_WET]
    tst w9, #1
    fcsel d4, d3, d4, ne            ; lava is thicker
    fmul d0, d0, d4
    fmul d1, d1, d3
    fmul d2, d2, d4
    DB d3, 0.005                    ; a sixteenth of gravity
    fsub d1, d1, d3
    stp d0, d1, [x19, #MB_VEL]
    str d2, [x19, #MB_VEL+16]
    ; Against a bank with room 0.6 up: hop out
    ldr w9, [x19, #MB_HCOL]
    cbz w9, 9f
    ldp d3, d4, [x19, #MB_POS]
    ldr d5, [x19, #MB_POS+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    DB d3, 0.6
    fadd d1, d1, d3
    add x0, x21, #FR_Q
    bl Lbox_at
    mov x1, #0
    bl Lscan
    cbnz w0, 9f
    DB d0, 0.3
    str d0, [x19, #MB_VEL+8]
9:  RETLR

; Lmob_tick(): one mob
Lmob_tick:
    SAVELR
    ; What the renderer interpolates from
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    stp d0, d1, [x19, #MB_PREV]
    str d2, [x19, #MB_PREV+16]
    ldr s3, [x19, #MB_BODY]
    str s3, [x19, #MB_BODYO]
    ldr s3, [x19, #MB_HEAD]
    str s3, [x19, #MB_HEADO]
    ldr s3, [x19, #MB_PITCH]
    str s3, [x19, #MB_PITCHO]

    ; Gone: far away, below the world, or without a chunk
    ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d5
    fadd d4, d3, d4
    stp d3, d4, [x21, #FR_NEAR]
    MOV32 w9, DESPAWN*DESPAWN
    scvtf d5, w9
    fcmp d3, d5
    b.gt Lgone
    mov w9, #MIN_Y-16
    scvtf d5, w9
    fcmp d1, d5
    b.lt Lgone
    fmov d1, d2
    bl Lloaded
    cbz w0, Lgone

    ; Timers
    ldp w9, w10, [x19, #MB_HURT]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    cmp w10, #0
    cset w11, gt
    sub w10, w10, w11
    stp w9, w10, [x19, #MB_HURT]
    ldp w9, w10, [x19, #MB_PANIC]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    add w10, w10, #1
    ldr d0, [x21, #FR_NEAR]
    mov w11, #32*32
    scvtf d1, w11
    fcmp d0, d1
    csel w10, wzr, w10, mi
    stp w9, w10, [x19, #MB_PANIC]
    ldr w9, [x19, #MB_JUMPDLY]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    str w9, [x19, #MB_JUMPDLY]

    ldr w9, [x19, #MB_STATE]
    cmp w9, #MS_DYING
    b.ne 1f
    ldr w9, [x19, #MB_DEATH]
    add w9, w9, #1
    str w9, [x19, #MB_DEATH]
    cmp w9, #20
    b.ge Lgone
    b 2f
1:  ; The idle sound gets likelier with time
    RNG
    mov w1, #1000
    bl _xr_bound
    ldr w9, [x19, #MB_AMBIENT]
    add w10, w9, #1
    str w10, [x19, #MB_AMBIENT]
    cmp w0, w9
    b.ge 2f
    mov w10, #-120
    str w10, [x19, #MB_AMBIENT]
    KIND x9, 10
    ldr w0, [x9, #KD_SOUND]
    fmov s0, #1.0
    movi d1, #0
    bl Lplay

2:  add x0, x21, #FR_BOX
    bl Lbody
    bl Lfluid
    str w0, [x19, #MB_WET]
    str d0, [x19, #MB_DEPTH]
    tbz w0, #1, 3f
    fmov s0, #4.0                   ; lava
    mov w0, #0
    bl Lhurt
3:
    ; Speeds too small to matter stop
    ldp d0, d1, [x19, #MB_VEL]
    ldr d2, [x19, #MB_VEL+16]
    DB d3, 0.003
    movi d4, #0
    fabs d5, d0
    fcmp d5, d3
    fcsel d0, d4, d0, mi
    fabs d5, d1
    fcmp d5, d3
    fcsel d1, d4, d1, mi
    fabs d5, d2
    fcmp d5, d3
    fcsel d2, d4, d2, mi
    stp d0, d1, [x19, #MB_VEL]
    str d2, [x19, #MB_VEL+16]

    str wzr, [x19, #MB_ZZA]
    str wzr, [x19, #MB_JUMP]
    ldr w9, [x19, #MB_STATE]
    cmp w9, #MS_ALIVE
    b.ne 7f
    ; Float: swim up while deeper than 0.4
    ldr w9, [x19, #MB_WET]
    cbz w9, 4f
    ldr d0, [x19, #MB_DEPTH]
    DB d1, 0.4
    fcmp d0, d1
    ccmp w9, #1, #0, le             ; lava always counts
    b.le 4f
    RNG
    bl _xr_float
    FL s1, 0.8
    fcmp s0, s1
    cset w9, mi
    str w9, [x19, #MB_JUMP]
4:  bl Lgoals
    bl Lsteer
    bl Llook
    ; Jump: rise in deep liquid, else from the ground
    ldr w9, [x19, #MB_JUMP]
    cbz w9, 7f
    ldr d1, [x19, #MB_VEL+8]
    ldp w9, w10, [x19, #MB_GROUND]
    cbz w10, 5f
    cbz w9, 6f
    ldr d0, [x19, #MB_DEPTH]
    DB d2, 0.4
    fcmp d0, d2
    b.gt 6f
5:  cbz w9, 7f
    ldr w9, [x19, #MB_JUMPDLY]
    cbnz w9, 7f
    mov w9, #10
    str w9, [x19, #MB_JUMPDLY]
    DB d0, 0.42
    fmax d1, d0, d1
    str d1, [x19, #MB_VEL+8]
    b 7f
6:  DB d0, 0.04
    fadd d1, d1, d0
    str d1, [x19, #MB_VEL+8]
7:  bl Ltravel

    ; Leg swing by the distance covered. The dead stand still.
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    ldr d2, [x19, #MB_PREV]
    ldr d3, [x19, #MB_PREV+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #4.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    ldp s1, s2, [x19, #MB_LIMB]
    str s2, [x19, #MB_LSPDO]
    fsub s0, s0, s2
    FL s3, 0.4
    fmul s0, s0, s3
    fadd s2, s2, s0
    fadd s1, s1, s2
    stp s1, s2, [x19, #MB_LIMB]
    ldr w9, [x19, #MB_STATE]
    cmp w9, #MS_ALIVE
    b.ne 9f
    bl Lturn_body
9:  RETLR
Lgone:
    str wzr, [x19, #MB_STATE]
    RETLR

; ---------------------------------------------------------------------------------------------
; Spawning
; ---------------------------------------------------------------------------------------------

; Ltry_spawn(w0 kind, w1 x, w2 z) -> w0 1 if a mob now stands on the grass there
Ltry_spawn:
    ENTER 48
    mov w22, w0
    mov w23, w1
    mov w24, w2
    ; 24 to 64 blocks from the player
    fmov d2, #0.5
    scvtf d8, w23
    fadd d8, d8, d2
    scvtf d10, w24
    fadd d10, d10, d2
    ldr d0, [x20, #PL_POS]
    ldr d1, [x20, #PL_POS+16]
    fsub d0, d8, d0
    fsub d1, d10, d1
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    mov w9, #SPAWN_MIN*SPAWN_MIN
    scvtf d1, w9
    fcmp d0, d1
    b.lt 8f
    mov w9, #SPAWN_MAX*SPAWN_MAX
    scvtf d1, w9
    fcmp d0, d1
    b.gt 8f
    ; Nothing pops up within SPAWN_SEEN in front of the player, 60 degrees to either side
    fsqrt d9, d0
    mov w9, #SPAWN_SEEN
    scvtf d1, w9
    fcmp d9, d1
    b.ge 1f
    mov x0, sp
    movi d0, #0
    ldr s1, [x20, #PL_YAW]
    bl _jm_look
    ldr d0, [sp]
    ldr d1, [sp, #16]
    ldr d2, [x20, #PL_POS]
    ldr d3, [x20, #PL_POS+16]
    fsub d2, d8, d2
    fsub d3, d10, d3
    fmul d0, d0, d2
    fmadd d0, d1, d3, d0
    fmov d1, #0.5
    fmul d1, d1, d9
    fcmp d0, d1
    b.gt 8f
1:  ; A lit chunk whose highest block here is grass
    asr w0, w23, #4
    asr w1, w24, #4
    bl _world_get_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.ne 8f
    and w9, w23, #15
    bfi w9, w24, #4, #4
    add x0, x0, #CH_HEIGHT
    ldrsh w25, [x0, w9, uxtw #1]
    mov w0, w23
    sub w1, w25, #1
    mov w2, w24
    bl _world_get_block
    IS_GRASS 0, 9, 8f
    mov w0, w23
    mov w1, w25
    mov w2, w24
    bl _world_get_light
    lsr w9, w0, #4
    and w0, w0, #15
    cmp w0, w9
    csel w0, w0, w9, hi
    cmp w0, #9
    b.lo 8f
    scvtf d9, w25
    ; Not into another mob
    ADR x9, _mobs_pool
    mov w10, #MAX_MOBS
1:  ldr w11, [x9, #MB_STATE]
    cbz w11, 2f
    ldr d0, [x9, #MB_POS]
    ldr d1, [x9, #MB_POS+16]
    fmov d2, #1.0
    fabd d0, d0, d8
    fcmp d0, d2
    b.pl 2f
    fabd d1, d1, d10
    fcmp d1, d2
    b.mi 8f
2:  add x9, x9, #MB_SIZE
    subs w10, w10, #1
    b.ne 1b
    RNG
    bl _xr_float
    FL s3, 360.0
    fmul s3, s0, s3
    mov w0, w22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _mobs_spawn
    cbz x0, 8f
    ; Its whole box must be free of blocks and liquid
    mov x19, x0
    mov x0, sp
    bl Lbody
    mov x1, #0
    bl Lscan
    cbnz w0, 7f
    mov x0, sp
    bl Lfluid
    cbnz w0, 7f
    mov w0, #1
    b 9f
7:  str wzr, [x19, #MB_STATE]
8:  mov w0, #0
9:  LEAVE

; Lspawner(): one try per tick for a group of 2 to 4, until there are MAX_MOBS. The first few groups
; come quickly, then one every ten seconds at most.
Lspawner:
    ENTER
    ADR x28, mobs_g
    ldr w9, [x28, #G_DELAY]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x28, #G_DELAY]
    b 9f
1:  bl _mobs_count
    mov w27, w0
    cmp w27, #MAX_MOBS
    b.ge 9f
    ; Anywhere in the ring, evenly
    mov x0, x28
    bl _xr_double
    mov w9, #SPAWN_MAX*SPAWN_MAX - SPAWN_MIN*SPAWN_MIN
    scvtf d1, w9
    fmul d0, d0, d1
    mov w9, #SPAWN_MIN*SPAWN_MIN
    scvtf d1, w9
    fadd d0, d0, d1
    fsqrt d8, d0
    mov x0, x28
    bl _xr_double
    DB d1, 6.283185307179586
    fmul d9, d0, d1
    fmov d0, d9
    bl _jm_cos
    fcvt d10, s0
    fmov d0, d9
    bl _jm_sin
    fcvt d11, s0
    fmul d10, d10, d8
    fmul d11, d11, d8
    ldr d0, [x20, #PL_POS]
    ldr d1, [x20, #PL_POS+16]
    fadd d0, d0, d10
    fadd d1, d1, d11
    fcvtms w21, d0
    fcvtms w22, d1
    mov x0, x28
    mov w1, #22                     ; plains: sheep 12, pigs 10
    bl _xr_bound
    cmp w0, #12
    cset w23, lo
    mov x0, x28
    mov w1, #3
    bl _xr_bound
    add w24, w0, #2                 ; animals to place
    mov w25, #0                     ; placed
    mov w26, #12                    ; tries
3:  mov w0, w23
    mov w1, w21
    mov w2, w22
    bl Ltry_spawn
    add w25, w25, w0
    cbz w25, 9f                     ; the first spot must work
    cmp w25, w24
    b.eq 4f
    subs w26, w26, #1
    b.eq 4f
.macro STROLL r
    mov x0, x28
    mov w1, #6
    bl _xr_bound
    add \r, \r, w0
    mov x0, x28
    mov w1, #6
    bl _xr_bound
    sub \r, \r, w0
.endm
    STROLL w21
    STROLL w22
    b 3b
4:  cmp w27, #16
    mov w9, #20
    mov w10, #200
    csel w9, w9, w10, lt
    str w9, [x28, #G_DELAY]
9:  LEAVE

; ---------------------------------------------------------------------------------------------
; Exports
; ---------------------------------------------------------------------------------------------

; _mobs_init(i64 seed): no mobs, and a fresh generator
FN _mobs_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x0, _mobs_pool
    mov w1, #0
    MOV32 x2, MAX_MOBS*MB_SIZE
    bl _memset
    ADR x0, mobs_g
    mov w1, #0
    mov x2, #G_SIZE
    bl _memset
    RNG
    ldr x1, [sp, #16]
    bl _xr_seed
    ldp x29, x30, [sp], #32
    ret

; _mobs_count() -> w0 mobs in the world, dying ones included. Leaf.
FN _mobs_count
    ADR x9, _mobs_pool
    mov w10, #MAX_MOBS
    mov w0, #0
1:  ldr w11, [x9, #MB_STATE]
    add x9, x9, #MB_SIZE
    cmp w11, #MS_FREE
    cinc w0, w0, ne
    subs w10, w10, #1
    b.ne 1b
    ret

; _mobs_spawn(w0 kind: 0 pig or 1 sheep, d0 x, d1 y, d2 z of the feet, s3 yaw) -> the mob, or NULL
; when all slots are taken. Checks nothing else. Leaf.
FN _mobs_spawn
    ADR x9, _mobs_pool
    mov w10, #MAX_MOBS
1:  ldr w11, [x9, #MB_STATE]
    cbz w11, 2f
    add x9, x9, #MB_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov x0, #0
    ret
2:  mov x10, x9
    mov w11, #MB_SIZE/16
3:  stp xzr, xzr, [x10], #16
    subs w11, w11, #1
    b.ne 3b
    and w0, w0, #1
    mov w10, #MS_ALIVE
    stp w10, w0, [x9]
    stp d0, d1, [x9, #MB_POS]
    str d2, [x9, #MB_POS+16]
    stp d0, d1, [x9, #MB_PREV]
    str d2, [x9, #MB_PREV+16]
    stp s3, s3, [x9, #MB_YAW]
    stp s3, s3, [x9, #MB_BODYO]
    str s3, [x9, #MB_HEADO]
    str s3, [x9, #MB_STILLHEAD]
    ADR x10, kinds
    add x10, x10, x0, lsl #5
    ldr s4, [x10, #KD_HEALTH]
    str s4, [x9, #MB_HEALTH]
    ADR x10, mobs_g
    ldr w11, [x10, #G_NEXTID]
    str w11, [x9, #MB_ID]
    add w11, w11, #1
    str w11, [x10, #G_NEXTID]
    mov x0, x9
    ret

; _mobs_tick(PL*): one 20 Hz tick, after the player's
FN _mobs_tick
    ENTER FR_SIZE
    mov x20, x0
    mov x21, sp
    ADR x22, mobs_g
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x22, #G_EAR]
    str d2, [x22, #G_EAR+16]
    ldr w9, [x22, #G_TICK]
    add w9, w9, #1
    str w9, [x22, #G_TICK]
    bl Lspawner
    ADR x19, _mobs_pool
    mov w23, #MAX_MOBS
1:  ldr w9, [x19, #MB_STATE]
    cbz w9, 2f
    bl Lmob_tick
2:  add x19, x19, #MB_SIZE
    subs w23, w23, #1
    b.ne 1b
    LEAVE

; _mobs_attack(const double eye[3], const double dir[3] unit, d0 reach) -> w0 1 if the nearest thing
; along the ray is a living mob. It takes 1 damage, a bare hand's, and is knocked back. As in vanilla
; the outline of any block in front stops the hit.
.set AT_BOX, 0
.set AT_END, 48
.set AT_HIT, 80                     ; HT
.set AT_POINT, 128
FN _mobs_attack
    ENTER 160
    mov x22, x0
    mov x23, x1
    ldp d1, d2, [x22]
    ldr d3, [x22, #16]
    ADR x9, mobs_g
    stp d1, d2, [x9, #G_EAR]
    str d3, [x9, #G_EAR+16]
    ldp d4, d5, [x23]
    ldr d6, [x23, #16]
    fmul d4, d4, d0
    fmul d5, d5, d0
    fmul d6, d6, d0
    fadd d4, d1, d4
    fadd d5, d2, d5
    fadd d6, d3, d6
    stp d4, d5, [sp, #AT_END]
    str d6, [sp, #AT_END+16]
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9                     ; nearest so far, squared
    add x2, sp, #AT_HIT
    bl _ray_pick
    cbz w0, 1f
    add x0, sp, #AT_HIT+HT_POINT
    bl Lfar
    fmov d8, d0
1:  mov x24, #0
    ADR x19, _mobs_pool
    mov w25, #MAX_MOBS
2:  ldr w9, [x19, #MB_STATE]
    cmp w9, #MS_ALIVE
    b.ne 4f
    mov x0, sp
    bl Lbody
    ; _aabb_clip misses a box around the start
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    ldp d3, d4, [sp]
    ldp d5, d6, [sp, #16]
    ldp d7, d16, [sp, #32]
    fcmp d0, d3
    fccmp d1, d4, #8, ge
    fccmp d2, d5, #8, ge
    b.lt 3f
    fcmp d6, d0
    fccmp d7, d1, #8, ge
    fccmp d16, d2, #8, ge
    b.lt 3f
    movi d8, #0
    mov x24, x19
    b 5f
3:  mov x0, sp
    mov x1, x22
    add x2, sp, #AT_END
    add x3, sp, #AT_POINT
    bl _aabb_clip
    tbnz w0, #31, 4f
    add x0, sp, #AT_POINT
    bl Lfar
    fcmp d0, d8
    b.pl 4f
    fmov d8, d0
    mov x24, x19
4:  add x19, x19, #MB_SIZE
    subs w25, w25, #1
    b.ne 2b
5:  mov w0, #0
    cbz x24, 9f
    mov x19, x24
    ldr d1, [x22]
    ldr d2, [x22, #16]
    ldr d3, [x19, #MB_POS]
    ldr d4, [x19, #MB_POS+16]
    fsub d1, d1, d3
    fsub d2, d2, d4
    fmov s0, #1.0
    mov w0, #1
    bl Lhurt
    mov w0, #1
9:  LEAVE

; Lfar(x0 point[3]) -> d0 squared distance from the eye at x22. Leaf.
Lfar:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x22]
    ldr d5, [x22, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; ---------------------------------------------------------------------------------------------
; Quads
; ---------------------------------------------------------------------------------------------
.set BD_CORNER, 0                   ; 8 corners, 4 floats each
.set BD_ROOT, 128                   ; columns of the root rotation, then its origin: 4 q
.set BD_HEADX, 192                  ; f32 head pitch and yaw against the body, radians
.set BD_HEADY, 196
.set BD_SWING, 200                  ; f32 rotation of the PS_LEG0 legs. The others mirror it
.set BD_LIGHT, 204
.set BD_COLOR, 208                  ; u32[6] shade per face
.set BD_FIRST, 232                  ; first vertex of the mob
.set BD_SIZE, 240

; q<n> = columns \a q0-q2 combined by the vector in \x, \y, \z (s registers)
.macro COMBINE out, x, y, z
    fmul \out\().4s, v0.4s, \x\().s[0]
    fmla \out\().4s, v1.4s, \y\().s[0]
    fmla \out\().4s, v2.4s, \z\().s[0]
.endm
; Lsincos(s0 radians) -> s0 sin, s1 cos
Lsincos:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    fcvt d0, s0
    fmov d8, d0
    bl _jm_sin
    fmov s1, s8
    fmov d2, d8
    fmov s8, s0
    fmov d0, d2
    bl _jm_cos
    fmov s1, s0
    fmov s0, s8
    ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _mobs_build(FP*, s0 partial tick): fills _mobs_quads and points FP_ENT and FP_ENTQUADS at it, also
; without any mob. Needs only FP_CAMX..Z. The caller may append up to _mobs_cap quads in all.
FN _mobs_build
    ENTER BD_SIZE
    mov x20, x0
    fmov s8, s0
    ADR x22, _mobs_quads
    ADR x19, _mobs_pool
    mov w23, #MAX_MOBS
1:  ldr w9, [x19, #MB_STATE]
    cbz w9, 2f
    bl Lbuild_mob
2:  add x19, x19, #MB_SIZE
    subs w23, w23, #1
    b.ne 1b
    ADR x9, _mobs_quads
    str x9, [x20, #FP_ENT]
    sub x9, x22, x9
    lsr x9, x9, #7                  ; 4 * EV_SIZE
    str x9, [x20, #FP_ENTQUADS]
    LEAVE

; Lbuild_mob(): appends the quads of the mob x19 at x22. s8 = partial. The caller's frame is at x21
; after the first lines. Uses x21, x24-x28, d9-d15.
Lbuild_mob:
    SAVELR
    add x21, sp, #16
    str x22, [x21, #BD_FIRST]
    fcvt d7, s8
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    ldp d3, d4, [x19, #MB_PREV]
    ldr d5, [x19, #MB_PREV+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d7
    fmul d1, d1, d7
    fmul d2, d2, d7
    fadd d9, d3, d0
    fadd d10, d4, d1
    fadd d11, d5, d2
    ; Light where the eyes are
    KIND x9, 10
    ldr d3, [x9, #KD_EYE]
    fadd d1, d10, d3
    fcvtms w0, d9
    fcvtms w1, d1
    fcvtms w2, d11
    bl _world_get_light
    str w0, [x21, #BD_LIGHT]

    ; Angles in between. Body and head jump between -180 and 180, so by the short way.
    ldp s9, s0, [x19, #MB_BODY]     ; now, before
    fsub s1, s9, s0
    WRAP s1
    fmul s1, s1, s8
    fadd s12, s0, s1                ; body
    ldp s1, s0, [x19, #MB_HEAD]
    fsub s1, s1, s0
    WRAP s1
    fmul s1, s1, s8
    fadd s0, s0, s1
    fsub s0, s0, s12
    WRAP s0
    ldp s1, s2, [x19, #MB_PITCH]
    fsub s1, s1, s2
    fmul s1, s1, s8
    fadd s1, s2, s1
    FL s3, 0.017453292
    fmul s0, s0, s3
    fmul s1, s1, s3
    stp s1, s0, [x21, #BD_HEADX]

    ; cos(phase * 0.6662) * 1.4 * strength
    ldp s0, s1, [x19, #MB_LIMB]
    ldr s2, [x19, #MB_LSPDO]
    fmov s3, #1.0
    fsub s3, s3, s8
    fmul s3, s3, s1
    fsub s0, s0, s3
    fsub s1, s1, s2
    fmul s1, s1, s8
    fadd s13, s2, s1
    fmov s3, #1.0
    fmin s13, s13, s3
    ldr w9, [x19, #MB_STATE]
    movi d3, #0
    cmp w9, #MS_ALIVE
    fcsel s13, s13, s3, eq
    FL s1, 0.6662
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_cos
    FL s1, 1.4
    fmul s0, s0, s1
    fmul s0, s0, s13
    str s0, [x21, #BD_SWING]

    ; Root: turned by 180 - body, tipped over by up to 90 degrees when dying, then the model's
    ; axes (-x, -y, z) with its origin 1.501 blocks up
    ldr w9, [x19, #MB_STATE]
    movi d0, #0
    cmp w9, #MS_DYING
    b.ne 1f
    ldr w9, [x19, #MB_DEATH]
    scvtf s0, w9
    fadd s0, s0, s8
    fmov s1, #1.0
    fsub s0, s0, s1
    FL s2, 0.08
    fmul s0, s0, s2
    movi d2, #0
    fmaxnm s0, s0, s2
    fsqrt s0, s0
    fminnm s0, s0, s1
    FL s2, 1.5707964
    fmul s0, s0, s2
1:  bl Lsincos
    fmov s14, s0                    ; S
    fmov s15, s1                    ; C
    FL s0, 180.0
    fsub s0, s0, s12
    FL s1, 0.017453292
    fmul s0, s0, s1
    bl Lsincos                      ; s, c
    movi v2.4s, #0
    fnmul s3, s1, s15
    fneg s4, s14
    fmul s5, s0, s15
    stp s3, s4, [x21, #BD_ROOT]
    stp s5, s2, [x21, #BD_ROOT+8]
    fmul s3, s1, s14
    fneg s4, s15
    fnmul s5, s0, s14
    stp s3, s4, [x21, #BD_ROOT+16]
    stp s5, s2, [x21, #BD_ROOT+24]
    stp s0, s2, [x21, #BD_ROOT+32]
    stp s1, s2, [x21, #BD_ROOT+40]
    ldp d3, d4, [x20, #FP_CAMX]
    ldr d5, [x20, #FP_CAMZ]
    ldr d9, [x19, #MB_PREV]         ; d9 was reused above
    ldr d0, [x19, #MB_POS]
    fsub d0, d0, d9
    fcvt d1, s8
    fmul d0, d0, d1
    fadd d9, d9, d0
    fsub d0, d9, d3
    fsub d1, d10, d4
    fsub d2, d11, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    mov v0.s[1], v1.s[0]
    mov v0.s[2], v2.s[0]
    mov v0.s[3], wzr
    ldr q1, [x21, #BD_ROOT+16]
    FL s2, 1.501
    fmls v0.4s, v1.4s, v2.s[0]
    str q0, [x21, #BD_ROOT+48]

    ; Parts
    KIND x9, 10
    ldrsw x24, [x9, #KD_MODEL]
    ADR x9, kinds
    add x24, x9, x24
    ldr w25, [x24], #4
Lpart:
    ; Part rotation Ry(a) * Rx(b): s10, s11 sin and cos of a, s12, s13 of b
    movi d10, #0
    fmov s11, #1.0
    movi d12, #0
    fmov s13, #1.0
    ldr w9, [x24, #PT_POSE]
    cbz w9, 3f
    cmp w9, #PS_HEAD
    b.ne 1f
    ldr s0, [x21, #BD_HEADY]
    bl Lsincos
    fmov s10, s0
    fmov s11, s1
    ldr s0, [x21, #BD_HEADX]
    b 2f
1:  ldr s0, [x21, #BD_SWING]
    cmp w9, #PS_LEG1
    fneg s1, s0
    fcsel s0, s1, s0, eq
2:  bl Lsincos
    fmov s12, s0
    fmov s13, s1
3:  ldp q0, q1, [x21, #BD_ROOT]
    ldp q2, q3, [x21, #BD_ROOT+32]
    FL s16, 0.0625
    ; Origin: root + pivot / 16
    ldp s4, s5, [x24, #PT_PIVOT]
    ldr s6, [x24, #PT_PIVOT+8]
    COMBINE v7, v4, v5, v6
    fmla v3.4s, v7.4s, v16.s[0]     ; v3
    ; Columns of root * part
    fneg s6, s10
    movi v5.4s, #0
    COMBINE v20, v11, v5, v6        ; v20 x axis
    fmul s4, s10, s12
    fmul s6, s11, s12
    COMBINE v21, v4, v13, v6        ; v21 y axis
    fmul s4, s10, s13
    fneg s5, s12
    fmul s6, s11, s13
    COMBINE v22, v4, v5, v6         ; v22 z axis

    ; Shade of the six directions, blended from the terrain's: 0.6 along x, 0.8 along z, 1 up,
    ; 0.5 down
    add x10, x21, #BD_COLOR
.macro SHADE v
    fmul v4.4s, \v\().4s, \v\().4s
    FL s5, 0.6
    fmul s5, s5, s4
    FL s6, 0.8
    fmla s5, s6, v4.s[2]
    mov s6, v4.s[1]
    fmov s17, #0.5
    fmadd s17, s6, s17, s5          ; pointing down
    fadd s18, s6, s5                ; pointing up
    mov s6, \v\().s[1]
    fcmp s6, #0.0
    fcsel s4, s17, s18, gt          ; against the axis
    fcsel s5, s18, s17, gt          ; along it
    FL s6, 255.0
    fmul s4, s4, s6
    fmul s5, s5, s6
    fcvtnu w11, s4
    fcvtnu w12, s5
    mov w13, #255
    cmp w11, w13
    csel w11, w11, w13, lo
    cmp w12, w13
    csel w12, w12, w13, lo
    MOV32 w13, 0x010101
    MOV32 w14, 0xff000000
    madd w11, w11, w13, w14
    madd w12, w12, w13, w14
    stp w11, w12, [x10], #8
.endm
    SHADE v21
    SHADE v22
    SHADE v20
    fmul v20.4s, v20.4s, v16.s[0]
    fmul v21.4s, v21.4s, v16.s[0]
    fmul v22.4s, v22.4s, v16.s[0]

    ldr w26, [x24, #PT_BOXES]
    add x24, x24, #PT_SIZE
Lbox:
    ; Corners
    mov w9, #0
1:  and w10, w9, #1
    ubfx w11, w9, #1, #1
    ubfx w12, w9, #2, #1
    add w10, w10, w10, lsl #1       ; 3 floats from min to max
    add w11, w11, w11, lsl #1
    add w12, w12, w12, lsl #1
    ldr s4, [x24, w10, uxtw #2]
    add x13, x24, #4
    ldr s5, [x13, w11, uxtw #2]
    add x13, x24, #8
    ldr s6, [x13, w12, uxtw #2]
    mov v7.16b, v3.16b
    fmla v7.4s, v20.4s, v4.s[0]
    fmla v7.4s, v21.4s, v5.s[0]
    fmla v7.4s, v22.4s, v6.s[0]
    str q7, [x21, w9, uxtw #4]
    add w9, w9, #1
    cmp w9, #8
    b.ne 1b
    ; Faces
    add x9, x24, #BX_FACES
    ADR x10, face_corners
    ADR x11, face_uv
    add x12, x21, #BD_COLOR
    ldr w13, [x21, #BD_LIGHT]
    mov w14, #6
2:  ldrb w15, [x9]
    ldr w16, [x12], #4
    cmp w15, #HIDDEN
    b.eq 5f
    mov w17, #4
3:  ldrb w1, [x10], #1
    ldr q7, [x21, x1, lsl #4]
    ldrb w1, [x11], #1
    and w2, w1, #1
    and w3, w1, #2
    add x2, x9, w2, uxtw #1         ; u0 at 1, v0 at 2, u1 at 3, v1 at 4
    ldrb w2, [x2, #1]
    add x3, x9, w3, uxtw
    ldrb w3, [x3, #2]
    ucvtf s5, w2
    ucvtf s6, w3
    str d7, [x22]
    mov s4, v7.s[2]
    stp s4, s5, [x22, #EV_Z]
    str s6, [x22, #EV_V]
    stp w15, w16, [x22, #EV_LAYER]
    str w13, [x22, #EV_LIGHT]
    add x22, x22, #EV_SIZE
    subs w17, w17, #1
    b.ne 3b
    b 6f
5:  add x10, x10, #4
    add x11, x11, #4
6:  add x9, x9, #5
    subs w14, w14, #1
    b.ne 2b
    add x24, x24, #BX_SIZE
    subs w26, w26, #1
    b.ne Lbox
    subs w25, w25, #1
    b.ne Lpart

    ; Hurt or dying: the same quads again in red at 0.3. They pass the depth test where they equal
    ; the first ones, which mixes the red in exactly as vanilla's overlay does.
    ldr w9, [x19, #MB_HURT]
    ldr w10, [x19, #MB_STATE]
    cmp w9, #0
    ccmp w10, #MS_DYING, #4, le
    b.ne 9f
    ldr x9, [x21, #BD_FIRST]
    mov x10, x22
    MOV32 w11, HL_SOLID
    MOV32 w12, 0x4d0000ff
7:  cmp x9, x10
    b.eq 9f
    ldp q0, q1, [x9], #32
    stp q0, q1, [x22]
    stp w11, w12, [x22, #EV_LAYER]
    add x22, x22, #EV_SIZE
    b 7b
9:  RETLR
