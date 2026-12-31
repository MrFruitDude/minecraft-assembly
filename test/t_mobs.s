; Pigs and sheep on a hand-made world:
;   tools/t.sh mobs world blocks player ../test/stub_piston ray rng jmath gfx textures pack level
; Pictures to look at: build/t_mobs/{poses,pig,sheep,crowd}.bmp
; Defines _audio_play itself, to count sounds, so audio.s must not be linked.
.include "test.inc"
.include "testold.inc"

; Fields of a mob that the tests read or set, as in mobs.s
.set MB_STATE, 0
.set MB_KIND, 4
.set MB_POS, 8
.set MB_VEL, 32
.set MB_YAW, 80
.set MB_BODY, 84
.set MB_BODYO, 88
.set MB_HEAD, 92
.set MB_HEADO, 96
.set MB_PITCH, 100
.set MB_PITCHO, 104
.set MB_LIMB, 108
.set MB_LSPD, 112
.set MB_LSPDO, 116
.set MB_HEALTH, 120
.set MB_HURT, 128
.set MB_DEATH, 136
.set MB_PANIC, 144
.set MB_GROUND, 156
.set MB_SIZE, 288
.set MAX_MOBS, 48

.set R, 7                           ; chunks -R..R are loaded
.set TILES, 81
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,params,FP_SIZE,4
.zerofill __DATA,__bss,was,MAX_MOBS*4,4   ; states a tick ago
.zerofill __DATA,__bss,heard,32*4,4       ; plays per sound
.zerofill __DATA,__bss,heard_v,16,4       ; f32 lowest and highest volume, lowest and highest pitch
.zerofill __DATA,__bss,atlas,TILES*1024,4
.zerofill __DATA,__bss,font,128*48,4
.zerofill __DATA,__bss,mesh,0x10000,4
.zerofill __DATA,__bss,list,DR_SIZE*2,4
.zerofill __DATA,__bss,mats,192,4

.section __TEXT,__const
corners:                            ; upper side of a block: x | y<<1 | z<<2
    .byte 6,7,3,2
pig_boxes:   .byte 6,5,6, 4,5, 4,5, 4,5, 4,5
sheep_boxes: .byte 5,6,6, 6,5, 6,5, 6,5, 6,5
.text

.macro FLOAT r, v
    .section __TEXT,__const
    .p2align 2
Lf\@: .float \v
    .text
    adrp x9, Lf\@@PAGE
    ldr \r, [x9, Lf\@@PAGEOFF]
.endm
.macro DBL r, v
    .section __TEXT,__const
    .p2align 3
Ld\@: .double \v
    .text
    adrp x9, Ld\@@PAGE
    ldr \r, [x9, Ld\@@PAGEOFF]
.endm
.macro FSET off, v
    FLOAT s16, \v
    ADR x9, params
    str s16, [x9, #\off]
.endm
.macro PLAYER x, y, z
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
.endm
.macro SPAWN kind, x, y, z, yaw=0
    mov w0, #\kind
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    FLOAT s3, \yaw
    CKCALL _mobs_spawn
.endm
.macro TICK
    ADR x0, pl
    CKCALL _mobs_tick
.endm
.macro SEED n
    mov x0, #\n
    CKCALL _mobs_init
.endm
.macro COND name, cc, idx=#0
    cset x0, \cc
    CHECK "\name", \idx
.endm
; Attack along a direction: ATTACK eye, dir, reach
.macro ATTACK ex, ey, ez, dx, dy, dz, reach
    sub sp, sp, #48
    DBL d0, \ex
    DBL d1, \ey
    stp d0, d1, [sp]
    DBL d0, \ez
    DBL d1, \dx
    stp d0, d1, [sp, #16]
    DBL d0, \dy
    DBL d1, \dz
    stp d0, d1, [sp, #32]
    DBL d0, \reach
    mov x0, sp
    add x1, sp, #24
    CKCALL _mobs_attack
    add sp, sp, #48
.endm

; Stands in for audio.s
FN _audio_play
    ADR x9, heard
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, heard_v
    ldp s2, s3, [x9]
    ldp s4, s5, [x9, #8]
    fmin s2, s2, s0
    fmax s3, s3, s0
    fmin s4, s4, s1
    fmax s5, s5, s1
    stp s2, s3, [x9]
    stp s4, s5, [x9, #8]
    ret
Lquiet:                             ; forget the sounds
    ADR x9, heard
    mov w10, #16
1:  str xzr, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    FLOAT s0, 9.0
    ADR x9, heard_v
    fmov s1, wzr
    stp s0, s1, [x9]
    stp s0, s1, [x9, #8]
    ret

; ---- World

; Lworld(w0 rough, w1 light byte, w2 surface block, w3 chunk state): the ground is at 64
Lworld:
    ENTER
    mov w22, w0
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov w19, #-R
1:  mov w20, #-R
2:  mov w0, w19
    mov w1, w20
    bl _world_get_chunk
    cbnz x0, 3f
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov x0, x21
3:  mov x21, x0
    str w25, [x21, #CH_STATE]
    add x0, x21, #CH_BLOCKS
    mov w1, #0
    MOV32 x2, WORLD_H*512
    bl _memset
    mov x0, x21
    mov x1, #(50-MIN_Y)*256
    mov x2, #13*256
    mov w3, #B_STONE
    bl _o_fill
    mov x0, x21
    mov x1, #(63-MIN_Y)*256
    mov x2, #256
    mov w3, w24
    bl _o_fill
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, w23
    MOV32 x2, WORLD_H*256
    bl _memset
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #R
    b.le 2b
    add w19, w19, #1
    cmp w19, #R
    b.le 1b
    cbz w22, 9f
    ; Rough: every 4x4 patch is one of 16 things
    mov w19, #-R*16
4:  mov w20, #-R*16
5:  asr w0, w19, #2
    asr w1, w20, #2
    MOV32 w2, 0x9e3779b1
    MOV32 w3, 0x85ebca77
    mul w0, w0, w2
    madd w0, w1, w3, w0
    eor w0, w0, w0, lsr #15
    mul w0, w0, w3
    lsr w26, w0, #28
.macro SETB y, id
    mov w0, w19
    mov w1, #\y
    mov w2, w20
    mov w3, #\id
    bl _o_set
.endm
    cmp w26, #0
    b.ne 6f
    SETB 63, 0                      ; a pit 5 deep
    SETB 62, 0
    SETB 61, 0
    SETB 60, 0
    SETB 59, 0
    SETB 58, B_GRASS_BLOCK
    b 8f
6:  cmp w26, #1
    b.ne 6f
    SETB 63, B_WATER
    SETB 62, B_WATER
    SETB 61, B_WATER
    b 8f
6:  cmp w26, #2
    b.lo 6f
    cmp w26, #4
    b.hi 6f
    SETB 64, B_GRASS_BLOCK          ; one step up
    b 8f
6:  cmp w26, #5
    b.ne 6f
    SETB 64, B_STONE                ; a wall
    SETB 65, B_STONE
    SETB 66, B_STONE
    b 8f
6:  cmp w26, #6
    b.ne 6f
    SETB 64, B_OAK_SLAB
    b 8f
6:  cmp w26, #7
    b.ne 8f
    SETB 64, B_GRASS_BLOCK          ; two steps up
    SETB 65, B_GRASS_BLOCK
8:  add w20, w20, #1
    cmp w20, #(R+1)*16
    b.lt 5b
    add w19, w19, #1
    cmp w19, #(R+1)*16
    b.lt 4b
9:  LEAVE

; Linside(mob) -> w0 1 if its box, a hair smaller, overlaps a block. Not mobs.s's own query.
Linside:
    ENTER 48
    ldp d8, d9, [x0, #MB_POS]
    ldr d10, [x0, #MB_POS+16]
    ldr w9, [x0, #MB_KIND]
    cmp w9, #0
    DBL d0, 0.9
    DBL d1, 1.3
    fcsel d14, d0, d1, eq
    DBL d0, 0.449999
    DBL d1, 0.000001
    fadd d11, d8, d0
    fsub d8, d8, d0
    fadd d13, d10, d0
    fsub d10, d10, d0
    fadd d12, d9, d14
    fsub d12, d12, d1
    fadd d9, d9, d1
    fcvtms w19, d8
1:  fcvtms w20, d9
2:  fcvtms w21, d10
3:  mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _world_get_block
    cbz w0, 4f
    mov w1, w0
    mov x0, sp
    mov w2, w19
    mov w3, w20
    mov w4, w21
    bl _block_boxes
    cbz w0, 4f
    ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    fcmp d0, d11
    fccmp d8, d3, #0, mi
    fccmp d1, d12, #0, mi
    fccmp d9, d4, #0, mi
    fccmp d2, d13, #0, mi
    fccmp d10, d5, #0, mi
    b.pl 4f
    mov w0, #1
    LEAVE
4:  add w21, w21, #1
    fcvtms w9, d13
    cmp w21, w9
    b.le 3b
    add w20, w20, #1
    fcvtms w9, d12
    cmp w20, w9
    b.le 2b
    add w19, w19, #1
    fcvtms w9, d11
    cmp w19, w9
    b.le 1b
    mov w0, #0
    LEAVE

; Lwatch(w0 tick, w1 1 = nobody may be hurt) -> w0 mobs: checks every mob after a tick
Lwatch:
    ENTER
    mov w20, w0
    mov w26, w1
    ADR x19, _mobs_pool
    ADR x21, was
    ADR x22, pl
    mov w23, #MAX_MOBS
    mov w24, #0                     ; mobs
    mov w25, #0                     ; new ones
1:  ldr w9, [x19]
    ldr w10, [x21]
    str w9, [x21], #4
    cbz w9, 7f
    add w24, w24, #1
    cbnz w10, 2f
    add w25, w25, #1
    ; It appeared 24 to 64 blocks away. It has moved for one tick since.
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    ldr d2, [x22, #PL_POS]
    ldr d3, [x22, #PL_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    DBL d1, 23.9
    fcmp d0, d1
    COND "spawns not too near", ge, x20
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    ldr d2, [x22, #PL_POS]
    ldr d3, [x22, #PL_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    DBL d1, 64.1
    fcmp d0, d1
    COND "spawns not too far", ls, x20
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    ldr d2, [x22, #PL_POS]
    ldr d3, [x22, #PL_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d2, d0, d0
    fmadd d2, d1, d1, d2
    fsqrt d2, d2
    fdiv d1, d1, d2                 ; the player looks along +z
    DBL d3, 0.51
    fcmp d1, d3
    b.lt 2f
    DBL d3, 47.9
    fcmp d2, d3
    COND "not close in front", gt, x20
2:  mov x0, x19
    bl Linside
    cmp w0, #0
    COND "not inside a block", eq, x20
    ldr d0, [x19, #MB_POS+8]
    DBL d1, 57.9
    fcmp d0, d1
    COND "above the ground", ge, x20
    cbz w26, 7f
    ldr s0, [x19, #MB_HEALTH]
    ldr w9, [x19, #MB_KIND]
    cmp w9, #0
    FLOAT s1, 10.0
    FLOAT s2, 8.0
    fcsel s1, s1, s2, eq
    fcmp s0, s1
    COND "never falls far", eq, x20
7:  add x19, x19, #MB_SIZE
    subs w23, w23, #1
    b.ne 1b
    cmp w25, #4
    COND "group of at most 4", ls, x20
    mov w0, w24
    LEAVE

; Lrun(w0 ticks, w1 as Lwatch) -> w0 mobs at the end
Lrun:
    ENTER
    mov w19, w0
    mov w21, w1
    mov w20, #0
1:  TICK
    mov w0, w20
    mov w1, w21
    bl Lwatch
    add w20, w20, #1
    cmp w20, w19
    b.lo 1b
    LEAVE

; Lforget(): clears the states of the last tick
Lforget:
    ADR x9, was
    mov w10, #MAX_MOBS
1:  str wzr, [x9], #4
    subs w10, w10, #1
    b.ne 1b
    ret

; Lhash() -> x0 of the whole pool
Lhash:
    ADR x9, _mobs_pool
    mov w10, #MAX_MOBS*MB_SIZE/8
    MOV64 x0, 0xcbf29ce484222325
    MOV64 x11, 0x100000001b3
1:  ldr x12, [x9], #8
    eor x0, x0, x12
    mul x0, x0, x11
    eor x0, x0, x0, lsr #29
    subs w10, w10, #1
    b.ne 1b
    ret

.macro PRINT text, a
    sub sp, sp, #16
    str \a, [sp]
    CSTR x0, "\text"
    bl _printf
    add sp, sp, #16
.endm

; ---- Spawning, walking, determinism
t_spawn:
    ENTER
    PLAYER 8.5, 64.0, 8.5
    ; Nothing in the dark, on stone, or before a chunk is lit
    mov w0, #0
    mov w1, #0x88
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    SEED 1
    mov w0, #400
    mov w1, #1
    bl Lrun
    cmp w0, #0
    COND "too dark", eq
    mov w0, #0
    mov w1, #0xf0
    mov w2, #B_STONE
    mov w3, #CS_LIT
    bl Lworld
    mov w0, #400
    mov w1, #1
    bl Lrun
    cmp w0, #0
    COND "no grass", eq
    mov w0, #0
    mov w1, #0xf0
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_GENERATED
    bl Lworld
    mov w0, #400
    mov w1, #1
    bl Lrun
    cmp w0, #0
    COND "not lit yet", eq
    ; Block light 9 is enough
    mov w0, #0
    mov w1, #0x09
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    mov w0, #400
    mov w1, #1
    bl Lrun
    cmp w0, #8
    COND "lamp light", ge

    ; The check for blocks notices a mob in the ground
    SPAWN 0, 0.5, 62.5, 0.5
    bl Linside
    cmp w0, #1
    COND "check of the check", eq
    ; Flat world by day: fills up and stays below the limit
    mov w0, #0
    mov w1, #0xf0
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    SEED 1
    bl Lforget
    mov w0, #6000
    mov w1, #1
    bl Lrun
    mov w19, w0
    cmp w0, #40
    COND "fills up", ge
    PRINT "flat: %d mobs after 6000 ticks\n", x19

    ; The same seed gives the same animals
    mov w19, #0
1:  cmp w19, #2
    mov x0, #7
    cinc x0, x0, eq
    CKCALL _mobs_init
    bl Lforget
    mov w0, #1500
    mov w1, #1
    bl Lrun
    bl Lhash
    mov x20, x0
    cmp w19, #1
    b.hi 2f
    b.eq 3f
    mov x21, x20
    b 4f
3:  cmp x20, x21
    COND "same seed", eq
    b 4f
2:  cmp x20, x21
    COND "other seed", ne
4:  add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    LEAVE

; Rough ground for 100000 ticks, then the same with someone hitting them
t_rough:
    ENTER 64
    PLAYER 8.5, 64.0, 8.5
    mov w0, #1
    mov w1, #0xf0
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    SEED 3
    bl Lforget
    mov w19, #0
    mov w21, #0                     ; ticks at a height of 64.5 or 65
    movi d8, #0                     ; distance
1:  ; They only stroll within 32 blocks of the player, so it visits another one every 128 ticks
    cmp w19, #1000
    b.lo 4f
    tst w19, #127
    b.ne 4f
    lsr w9, w19, #7
    mov w10, #MAX_MOBS
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    ADR x12, _mobs_pool
    mov w10, #MB_SIZE
    umaddl x12, w9, w10, x12
    ldr w9, [x12]
    cbz w9, 4f
    ldp d0, d1, [x12, #MB_POS]
    ldr d2, [x12, #MB_POS+16]
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
4:  TICK
    mov w0, w19
    mov w1, #1
    bl Lwatch
    ADR x12, _mobs_pool
    mov w10, #MAX_MOBS
2:  ldr w11, [x12]
    cbz w11, 3f
    ldr d0, [x12, #MB_POS+8]
    DBL d1, 64.4
    fcmp d0, d1
    cinc w21, w21, gt
    ldr d0, [x12, #MB_VEL]
    ldr d1, [x12, #MB_VEL+16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    fadd d8, d8, d0
3:  add x12, x12, #MB_SIZE
    subs w10, w10, #1
    b.ne 2b
    add w19, w19, #1
    MOV32 w9, 100000
    cmp w19, w9
    b.lo 1b
    DBL d0, 1000.0
    fcmp d8, d0
    COND "they walk", gt
    cmp w21, #1000
    COND "they climb", gt
    fcvtzs x9, d8
    PRINT "rough: sum of speeds %ld\n", x9

    ; Hit a different one every 7 ticks from 1.5 blocks away
    mov w19, #0
4:  mov w9, #7
    udiv w10, w19, w9
    msub w9, w10, w9, w19
    cbnz w9, 6f
    mov w9, #MAX_MOBS
    udiv w11, w10, w9
    msub w10, w11, w9, w10
    ADR x20, _mobs_pool
    mov w9, #MB_SIZE
    umaddl x20, w10, w9, x20
    ldr w9, [x20]
    cbz w9, 6f
    ldp d0, d1, [x20, #MB_POS]
    ldr d2, [x20, #MB_POS+16]
    DBL d3, 1.5
    fadd d0, d0, d3
    DBL d3, 0.5
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fmov d0, #-1.0
    str d0, [sp, #24]
    stp xzr, xzr, [sp, #32]
    fmov d0, #3.0
    mov x0, sp
    add x1, sp, #24
    CKCALL _mobs_attack
6:  TICK
    mov w0, w19
    mov w1, #0
    bl Lwatch
    add w19, w19, #1
    mov w9, #4000
    cmp w19, w9
    b.lo 4b
    LEAVE

; Lalone(): a flat world too dark to spawn in, no mobs, the player at the origin column
Lalone:
    ENTER
    PLAYER 0.5, 64.0, 0.5
    mov w0, #0
    mov w1, #0x55
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    SEED 5
    bl Lquiet
    LEAVE

.macro HEALTH mob, v, name
    ldr s0, [\mob, #MB_HEALTH]
    FLOAT s1, \v
    fcmp s0, s1
    COND "\name", eq
.endm

; ---- Hits, death, despawning
t_attack:
    ENTER
    bl Lalone
    SPAWN 0, 0.5, 64.0, 4.5         ; the far one first, so order in the pool does not decide
    mov x19, x0
    SPAWN 1, 0.5, 64.0, 2.5
    mov x20, x0
    TICK
    TICK                            ; the second one finds the ground
    ATTACK 0.5, 64.6, 0.5, 1.0, 0.0, 0.0, 5.0
    cmp w0, #0
    COND "a miss", eq
    ATTACK 0.5, 64.6, 0.5, 0.0, 0.0, 1.0, 1.5
    cmp w0, #0
    COND "out of reach", eq
    ATTACK 0.5, 64.6, 0.5, 0.0, 0.0, 1.0, 5.0
    cmp w0, #1
    COND "a hit", eq
    HEALTH x20, 7.0, "nearest hurt"
    HEALTH x19, 10.0, "the one behind is not"
    ldr d0, [x20, #MB_VEL+16]
    DBL d1, 0.39
    fcmp d0, d1
    COND "pushed away", gt
    ldr d0, [x20, #MB_VEL+8]
    DBL d1, 0.35
    fcmp d0, d1
    COND "pushed up", gt
    ADR x9, heard
    ldr w9, [x9, #SND_HURT*4]
    cmp w9, #1
    COND "hurt sound", eq
    ATTACK 0.5, 64.6, 0.5, 0.0, 0.0, 1.0, 5.0
    HEALTH x20, 7.0, "safe right after a hit"
    str wzr, [x20]
    ; Through a wall
    mov w0, #0
    mov w1, #64
    mov w2, #2
    mov w3, #B_STONE
    bl _o_set
    ATTACK 0.5, 64.6, 0.5, 0.0, 0.0, 1.0, 5.0
    cmp w0, #0
    COND "a wall in front", eq
    mov w0, #0
    mov w1, #64
    mov w2, #2
    mov w3, #0
    bl _o_set
    ; From inside the box, facing away
    ATTACK 0.5, 64.5, 4.4, 0.0, 1.0, 0.0, 3.0
    cmp w0, #1
    COND "from inside", eq
    HEALTH x19, 9.0, "from inside, health"
    ; It runs
    mov w21, #30
1:  TICK
    subs w21, w21, #1
    b.ne 1b
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    fmov d2, #0.5
    DBL d3, 4.5
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmov d1, #4.0
    fcmp d0, d1
    COND "panics", gt
    ; Nine more hits, 11 ticks apart, kill it
    mov w21, #9
2:  ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    DBL d3, 0.3
    fadd d1, d1, d3
    sub sp, sp, #48
    stp d0, d1, [sp]
    fmov d3, #1.0
    stp d2, d3, [sp, #16]
    stp xzr, xzr, [sp, #32]
    fmov d0, #1.0
    mov x0, sp
    add x1, sp, #24
    CKCALL _mobs_attack
    add sp, sp, #48
    cmp w0, #1
    COND "hit again", eq, x21
    cmp w21, #1
    b.eq 4f
    mov w22, #11
3:  TICK
    subs w22, w22, #1
    b.ne 3b
4:  subs w21, w21, #1
    b.ne 2b
    ldr w9, [x19]
    cmp w9, #2
    COND "dying", eq
    ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    sub sp, sp, #48
    stp d0, d1, [sp]
    fmov d3, #1.0
    stp d2, d3, [sp, #16]
    stp xzr, xzr, [sp, #32]
    fmov d0, #1.0
    mov x0, sp
    add x1, sp, #24
    CKCALL _mobs_attack
    add sp, sp, #48
    cmp w0, #0
    COND "the dying are let alone", eq
    mov w21, #19
5:  TICK
    subs w21, w21, #1
    b.ne 5b
    ldr w9, [x19]
    cmp w9, #2
    COND "19 ticks later", eq
    TICK
    ldr w9, [x19]
    cmp w9, #0
    COND "gone after 20", eq

    ; Despawning by distance
    SPAWN 0, 95.5, 64.0, 0.5
    mov x19, x0
    SPAWN 0, 97.5, 64.0, 0.5
    mov x20, x0
    TICK
    ldr w9, [x19]
    cmp w9, #1
    COND "95 blocks away", eq
    ldr w9, [x20]
    cmp w9, #0
    COND "97 blocks away", eq
    ; At the edge of the loaded chunks it stays, also in panic. Without its own chunk it goes.
    SEED 6
    mov w0, #1
    mov w1, #0
    bl _world_remove
    mov x20, x0
    SPAWN 1, 14.5, 64.0, 8.5
    mov x19, x0
    mov w21, #3000
6:  mov w9, #40
    str w9, [x19, #MB_PANIC]
    TICK
    ldr w9, [x19]
    cmp w9, #1
    COND "stays at the edge", eq, x21
    subs w21, w21, #1
    b.ne 6b
    ldr d0, [x19, #MB_POS]
    ldr d1, [x19, #MB_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    asr w22, w22, #4
    asr w23, w23, #4
    mov w0, w22
    mov w1, w23
    bl _world_remove
    mov x21, x0
    TICK
    ldr w9, [x19]
    cmp w9, #0
    COND "gone with its chunk", eq
    mov x0, x21
    bl _world_insert
    mov x0, x20
    bl _world_insert
    LEAVE

; ---- Water, sounds, looking
t_senses:
    ENTER
    bl Lalone
    ; A pool of 6x6, 4 deep
    mov w19, #0
1:  mov w20, #0
2:  mov w21, #60
3:  mov w0, w19
    mov w1, w21
    mov w2, w20
    mov w3, #B_WATER
    bl _o_set
    add w21, w21, #1
    cmp w21, #64
    b.lo 3b
    add w20, w20, #1
    cmp w20, #6
    b.lo 2b
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    SPAWN 0, 3.0, 61.0, 3.0
    mov x19, x0
    mov w21, #60
4:  TICK
    subs w21, w21, #1
    b.ne 4b
    mov w21, #100
5:  TICK
    ldr d0, [x19, #MB_POS+8]
    DBL d1, 62.9
    fcmp d0, d1
    COND "floats", gt, x21
    subs w21, w21, #1
    b.ne 5b
    mov w21, #4000
6:  TICK
    ldr d0, [x19, #MB_POS+8]
    mov w9, #64
    scvtf d1, w9
    fcmp d0, d1
    b.eq 7f
    subs w21, w21, #1
    b.ne 6b
7:  cmp w21, #0
    COND "climbs out", ne
    mov w9, #4000
    sub w9, w9, w21
    PRINT "out of the pool after %d ticks\n", x9

    ; Idle sounds with the player always 8 blocks away: one in about 160 ticks
    bl Lalone
    SPAWN 0, 8.5, 64.0, 0.5
    mov x19, x0
    MOV32 w21, 20000
    ADR x20, pl
8:  ldp d0, d1, [x19, #MB_POS]
    ldr d2, [x19, #MB_POS+16]
    fcmp d0, #0.0
    fmov d3, #8.0
    fneg d4, d3
    fcsel d3, d4, d3, gt
    fadd d0, d0, d3
    stp d0, d1, [x20, #PL_POS]
    str d2, [x20, #PL_POS+16]
    TICK
    subs w21, w21, #1
    b.ne 8b
    ADR x9, heard
    ldr w22, [x9, #SND_PIG*4]
    PRINT "idle sounds in 20000 ticks: %d\n", x22
    cmp w22, #105
    COND "sounds often enough", ge
    cmp w22, #145
    COND "sounds not too often", ls
    ADR x9, heard_v
    ldp s0, s1, [x9]
    FLOAT s2, 0.45
    fcmp s0, s2
    COND "volume at 8 blocks", gt
    ADR x9, heard_v
    ldp s0, s1, [x9]
    FLOAT s2, 0.52
    fcmp s1, s2
    COND "volume at 8 blocks, top", mi
    ADR x9, heard_v
    ldp s0, s1, [x9, #8]
    FLOAT s2, 0.8
    fcmp s0, s2
    COND "voice", ge
    ADR x9, heard_v
    ldp s0, s1, [x9, #8]
    FLOAT s2, 1.2
    fcmp s1, s2
    COND "voice, top", ls
    ; Too far to hear
    bl Lquiet
    SEED 5
    SPAWN 1, 24.5, 64.0, 0.5
    PLAYER 0.5, 64.0, 0.5
    mov w21, #400
9:  TICK
    subs w21, w21, #1
    b.ne 9b
    ADR x9, heard
    ldr w9, [x9, #SND_SHEEP*4]
    cmp w9, #0
    COND "silent far away", eq

    ; Somebody 3 blocks away gets looked at
    SEED 9
    PLAYER 0.5, 64.0, 0.5
    SPAWN 1, 0.5, 64.0, 3.5, 90.0
    mov x19, x0
    mov w21, #3000
    mov w22, #0
10: ; Keep it from leaving
    DBL d0, 0.5
    DBL d1, 3.5
    str d0, [x19, #MB_POS]
    str d1, [x19, #MB_POS+16]
    TICK
    ldr s0, [x19, #MB_HEAD]         ; towards -z is 180 degrees
    fabs s0, s0
    FLOAT s1, 178.0
    FLOAT s2, 182.0
    fcmp s0, s1
    b.lt 11f
    fcmp s0, s2
    b.gt 11f
    ldr s0, [x19, #MB_PITCH]
    fmov s1, #-3.0
    fcmp s0, s1
    b.gt 11f
    add w22, w22, #1
11: subs w21, w21, #1
    b.ne 10b
    PRINT "looked at the player for %d of 3000 ticks\n", x22
    cmp w22, #300
    COND "looks at the player", ge
    LEAVE

; ---- Quads

; Cross and dot products of float vectors
.macro CROSS out, a, b
    ext v28.16b, \a\().16b, \a\().16b, #4
    ext v29.16b, \b\().16b, \b\().16b, #4
    mov v28.s[2], \a\().s[0]        ; y z x
    mov v29.s[2], \b\().s[0]
    fmul v30.4s, \a\().4s, v29.4s
    fmls v30.4s, v28.4s, \b\().4s   ; z x y
    ext \out\().16b, v30.16b, v30.16b, #4
    mov \out\().s[2], v30.s[0]
.endm
.macro DOT out, a, b
    fmul v28.4s, \a\().4s, \b\().4s
    mov v28.s[3], wzr
    faddp v28.4s, v28.4s, v28.4s
    faddp \out, v28.2s
.endm
; r = position of vertex i of the quad at x20, and its u
.macro VERT r, i
    ldr \r, [x20, #\i*EV_SIZE]
.endm

; Lcheck_quads(w0 index, w1 kind, w2 1 when all sides are upright): the first mob's quads. Convex
; boxes, so every face must look away from the mean of its box's vertices.
Lcheck_quads:
    ENTER
    mov w27, w0
    mov w28, w2
    ADR x20, _mobs_quads
    ADR x21, pig_boxes
    ADR x9, sheep_boxes
    cmp w1, #0
    csel x21, x21, x9, eq
    mov w22, #11
1:  ldrb w23, [x21], #1
    ; Mean
    movi v8.4s, #0
    lsl w9, w23, #2
    scvtf s1, w9
    mov x10, x20
2:  ldr q0, [x10], #EV_SIZE
    fadd v8.4s, v8.4s, v0.4s
    subs w9, w9, #1
    b.ne 2b
    fmov s2, #1.0
    fdiv s1, s2, s1
    fmul v8.4s, v8.4s, v1.s[0]
3:  VERT q0, 0
    VERT q1, 1
    VERT q2, 2
    VERT q3, 3
    mov v0.s[3], wzr
    mov v1.s[3], wzr
    mov v2.s[3], wzr
    mov v3.s[3], wzr
    fsub v4.4s, v1.4s, v0.4s
    fsub v5.4s, v2.4s, v0.4s
    CROSS v6, v4, v5                ; normal
    fsub v7.4s, v0.4s, v8.4s
    DOT s16, v6, v7
    fcmp s16, #0.0
    COND "counter-clockwise from outside", gt, x27
    VERT q0, 0
    VERT q1, 1
    VERT q2, 2
    VERT q3, 3
    fsub v4.4s, v1.4s, v0.4s        ; a parallelogram
    fsub v5.4s, v2.4s, v3.4s
    fsub v4.4s, v4.4s, v5.4s
    mov v4.s[3], wzr
    fabs v4.4s, v4.4s
    fmaxv s4, v4.4s
    FLOAT s5, 0.0001
    fcmp s4, s5
    COND "flat", mi, x27
    mov w24, #0
4:  add x25, x20, x24, lsl #5
    ldp s0, s1, [x25, #EV_U]
    fmov s2, #16.0
    fcmp s0, #0.0
    b.lt 6f
    fcmp s1, #0.0
    b.lt 6f
    fcmp s0, s2
    b.gt 6f
    fcmp s1, s2
    b.gt 6f
    ldp w9, w10, [x25, #EV_LAYER]
    sub w9, w9, #T_PIG_SKIN
    cmp w9, #T_HOOF-T_PIG_SKIN
    b.hi 6f
    lsr w10, w10, #24
    cmp w10, #255
    b.ne 6f
    mov x0, #1
    b 7f
6:  mov x0, #0
7:  CHECK "u, v, layer, alpha", x27
    ldr w9, [x25, #EV_LIGHT]
    cmp w9, #0xf0
    COND "light", eq, x27
    add w24, w24, #1
    cmp w24, #4
    b.lo 4b
    cbz w28, 8f
    ; On a side u grows to the right for someone who looks at it, and v down. The flanks of the hide
    ; are mirrored on purpose.
    ldr w9, [x20, #EV_LAYER]
    cmp w9, #T_PIG_SKIN
    b.eq 8f
    cmp w9, #T_SHEEP_WOOL
    b.eq 8f
    VERT q0, 0
    VERT q1, 1
    VERT q2, 2
    mov v0.s[3], wzr
    mov v1.s[3], wzr
    mov v2.s[3], wzr
    fsub v4.4s, v1.4s, v0.4s
    fsub v5.4s, v2.4s, v0.4s
    CROSS v6, v4, v5
    mov s7, v6.s[1]
    fabs s7, s7
    FLOAT s16, 0.0001
    fcmp s7, s16
    b.gt 8f
    movi v16.4s, #0
    fmov s17, #1.0
    mov v16.s[1], v17.s[0]
    CROSS v17, v16, v6              ; up x normal = the viewer's right
    ldr s18, [x20, #EV_U]
    ldr s20, [x20, #2*EV_SIZE+EV_U]
    ldr s21, [x20, #EV_V]
    ldr s22, [x20, #2*EV_SIZE+EV_V]
    DOT s23, v5, v17                ; diagonal: moves in both
    fsub s24, s20, s18
    fmul s23, s23, s24
    fcmp s23, #0.0
    COND "u to the right", gt, x27
    mov s23, v5.s[1]
    fsub s24, s22, s21
    fmul s23, s23, s24
    fcmp s23, #0.0
    COND "v down", mi, x27
8:  add x20, x20, #4*EV_SIZE
    subs w23, w23, #1
    b.ne 3b
    subs w22, w22, #1
    b.ne 1b
    LEAVE

.macro CAM x, y, z
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    ADR x9, params
    str d0, [x9, #FP_CAMX]
    str d1, [x9, #FP_CAMY]
    str d2, [x9, #FP_CAMZ]
.endm
.macro BUILD p
    ADR x0, params
    FLOAT s0, \p
    CKCALL _mobs_build
.endm

t_quads:
    ENTER 64
    SEED 1
    ADR x9, params
    str xzr, [x9, #FP_ENT]
    mov x10, #-1
    str x10, [x9, #FP_ENTQUADS]
    BUILD 0.5
    ADR x9, params
    ldp x10, x11, [x9, #FP_ENT]
    ADR x12, _mobs_quads
    cmp x10, x12
    ccmp x11, #0, #0, eq
    COND "nobody there", eq
    ADR x9, _mobs_cap
    ldr x9, [x9]
    mov w10, #48*16*6+64
    cmp x9, x10
    COND "capacity", ge

    ; Poses: angles from a small table of steps, both kinds. No chunk is there, so light is 0xf0.
    mov w19, #0
1:  SEED 1
    and w0, w19, #1
    DBL d0, 3000000.5
    DBL d1, 70.0
    DBL d2, -3000000.5
    fmov s3, wzr
    CKCALL _mobs_spawn
    mov x20, x0
    CAM 3000000.0, 69.0, -3000001.0
    scvtf s0, w19
    FLOAT s1, 37.0
    fmul s8, s0, s1                 ; body yaw
    and w9, w19, #7
    sub w9, w9, #3
    scvtf s1, w9
    FLOAT s2, 17.0
    fmadd s9, s1, s2, s8            ; head yaw, up to 68 degrees off
    fmov s2, #10.0
    fmul s10, s1, s2                ; pitch
    stp s8, s8, [x20, #MB_BODY]
    stp s9, s9, [x20, #MB_HEAD]
    stp s10, s10, [x20, #MB_PITCH]
    ucvtf s0, w19
    str s0, [x20, #MB_LIMB]
    fmov s1, #0.5
    tst w19, #2
    fmov s2, wzr
    fcsel s1, s1, s2, ne
    stp s1, s1, [x20, #MB_LSPD]
    BUILD 1.0
    ADR x9, params
    ldr x21, [x9, #FP_ENTQUADS]
    tst w19, #1
    mov w9, #53
    mov w10, #61
    csel w9, w9, w10, eq
    cmp x21, x9
    COND "quads of a mob", eq, x19
    and w1, w19, #1
    mov w0, w19
    mov w2, #0
    bl Lcheck_quads

    ; The face looks where the head does: quad 2
    ADR x20, _mobs_quads+2*4*EV_SIZE
    VERT q0, 0
    VERT q1, 1
    VERT q2, 2
    fsub v4.4s, v1.4s, v0.4s
    fsub v5.4s, v2.4s, v0.4s
    CROSS v6, v4, v5
    mov v6.s[3], wzr
    DOT s7, v6, v6
    fsqrt s7, s7
    fmov s16, #1.0
    fdiv s7, s16, s7
    fmul v6.4s, v6.4s, v7.s[0]
    str q6, [sp]
    add x0, sp, #16
    fmov s0, s10
    fmov s1, s9
    bl _jm_look
    ldr q6, [sp]
    ldp d1, d2, [sp, #16]
    ldr d3, [sp, #32]
    fcvt s1, d1
    fcvt s2, d2
    fcvt s3, d3
    mov v1.s[1], v2.s[0]
    mov v1.s[2], v3.s[0]
    DOT s4, v6, v1
    FLOAT s5, 0.999
    fcmp s4, s5
    COND "face along the look", gt, x19
    add w19, w19, #1
    cmp w19, #40
    b.lo 1b

    ; Standing still and straight: feet on the ground, body centred, textures the right way round
    mov w19, #0
2:  SEED 1
    mov w0, w19
    DBL d0, 3000000.5
    DBL d1, 70.0
    DBL d2, -3000000.5
    fmov s3, wzr
    CKCALL _mobs_spawn
    CAM 3000000.0, 69.0, -3000001.0
    BUILD 1.0
    mov w0, w19
    mov w1, w19
    mov w2, #1
    bl Lcheck_quads
    ADR x9, _mobs_quads
    ADR x10, params
    ldr x10, [x10, #FP_ENTQUADS]
    lsl w10, w10, #2
    ldr q0, [x9]
    mov v1.16b, v0.16b
3:  ldr q2, [x9], #EV_SIZE
    fmin v0.4s, v0.4s, v2.4s
    fmax v1.4s, v1.4s, v2.4s
    subs w10, w10, #1
    b.ne 3b
    fadd v2.4s, v0.4s, v1.4s        ; twice the middle
    mov s3, v0.s[1]
    fmov s4, #1.0
    fsub s8, s3, s4                 ; feet over the ground
    fmov s4, #1.0
    fsub s9, s2, s4
    fabs s9, s9
    FLOAT s5, 0.005
    fcmp s8, s5
    COND "feet on the ground", mi, x19
    fcmp s8, #0.0
    COND "feet not below", gt, x19
    FLOAT s5, 0.0001
    fcmp s9, s5
    COND "centred", mi, x19
    add w19, w19, #1
    cmp w19, #2
    b.lo 2b

    ; Interpolation: halfway between two ticks, and red while hurt
    SEED 1
    SPAWN 0, 10.0, 200.0, 10.0
    mov x20, x0
    fmov d0, #11.0
    str d0, [x20, #MB_POS]
    CAM 10.0, 200.0, 10.0
    FLOAT s0, 170.0                 ; body from 170 to -170 the short way
    FLOAT s1, -170.0
    stp s1, s0, [x20, #MB_BODY]
    stp s1, s0, [x20, #MB_HEAD]
    mov w9, #5
    str w9, [x20, #MB_HURT]
    BUILD 0.5
    ADR x9, params
    ldr x9, [x9, #FP_ENTQUADS]
    cmp x9, #106
    COND "red overlay", eq
    ADR x9, _mobs_quads+53*4*EV_SIZE
    ldp w10, w11, [x9, #EV_LAYER]
    MOV32 w12, HL_SOLID
    cmp w10, w12
    and w11, w11, #0xffffff
    mov w12, #255
    ccmp w11, w12, #0, eq
    COND "overlay is red", eq
    ; quad 2 is the face: x middle 0.5, facing -z
    ADR x9, _mobs_quads+2*4*EV_SIZE
    ldr s0, [x9]
    ldr s1, [x9, #2*EV_SIZE]
    fadd s0, s0, s1
    fmov s1, #1.0
    fabd s0, s0, s1
    FLOAT s1, 0.001
    fcmp s0, s1
    COND "halfway", mi
    ADR x9, _mobs_quads+2*4*EV_SIZE
    ldr s0, [x9, #EV_Z]
    fcmp s0, #0.0
    COND "turned the short way", mi
    LEAVE

; ---- Time with 48 mobs
t_time:
    ENTER
    PLAYER 8.5, 64.0, 8.5
    mov w0, #1
    mov w1, #0xf0
    mov w2, #B_GRASS_BLOCK
    mov w3, #CS_LIT
    bl Lworld
    SEED 11
    mov w19, #20000                 ; until all 48 are there
1:  TICK
    bl _mobs_count
    cmp w0, #MAX_MOBS
    b.eq 2f
    subs w19, w19, #1
    b.ne 1b
2:  bl _mobs_count
    cmp w0, #MAX_MOBS
    COND "48 mobs", eq
    mov x23, #0
5:  mov w19, #2000
    mov x20, #0
    mov x21, #0
3:  bl _rt_time_ns
    mov x22, x0
    cbz x23, 7f                     ; second round: everyone runs, near the player
    ADR x9, _mobs_pool
    mov w10, #MAX_MOBS
    mov w11, #40
6:  str w11, [x9, #MB_PANIC]
    add x9, x9, #MB_SIZE
    subs w10, w10, #1
    b.ne 6b
7:  ADR x0, pl
    bl _mobs_tick
    bl _rt_time_ns
    sub x0, x0, x22
    add x20, x20, x0
    cmp x0, x21
    csel x21, x0, x21, hi
    subs w19, w19, #1
    b.ne 3b
    mov x9, #2000
    udiv x20, x20, x9
    PRINT "tick with 48 mobs: %ld ns on average\n", x20
    PRINT "tick with 48 mobs: %ld ns at most\n", x21
    bl _mobs_count
    mov w24, w0
    PRINT "mobs left: %d\n", x24
    cbnz x23, 8f
    mov x23, #1
    ; All 48 around the player, 3 blocks apart
    SEED 12
    mov w19, #0
9:  mov w9, #7
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    add w11, w11, w11, lsl #1
    add w10, w10, w10, lsl #1
    scvtf d0, w11
    scvtf d2, w10
    mov w9, #68
    scvtf d1, w9
    and w0, w19, #1
    fmov s3, wzr
    bl _mobs_spawn
    add w19, w19, #1
    cmp w19, #MAX_MOBS
    b.lo 9b
    PRINT "all of them in panic (%d):\n", x19
    b 5b
8:
    CAM 8.5, 65.6, 8.5
    mov w19, #2000
    bl _rt_time_ns
    mov x22, x0
4:  ADR x0, params
    fmov s0, #0.5
    bl _mobs_build
    subs w19, w19, #1
    b.ne 4b
    bl _rt_time_ns
    sub x0, x0, x22
    mov x9, #2000
    udiv x20, x0, x9
    PRINT "build with 48 mobs: %ld ns\n", x20
    LEAVE

; ---- Pictures

; Lcamera(s0 fovy, s1 aspect, s2 pitch, s3 yaw)
Lcamera:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s2, s3, [sp, #16]
    ADR x0, mats
    FLOAT s2, 0.05
    FLOAT s3, 512.0
    bl _mat_perspective
    ADR x0, mats+64
    ldp s0, s1, [sp, #16]
    bl _mat_view
    ADR x0, params+FP_VIEWPROJ
    ADR x1, mats
    add x2, x1, #64
    bl _mat_mul
    ADR x0, params+FP_INVVP
    ADR x1, params+FP_VIEWPROJ
    bl _mat_inverse
    ldp x29, x30, [sp], #32
    ret

; Lground(): 16x16 blocks of grass around the origin, seen from the camera, in FP_DRAWS
Lground:
    ENTER
    ADR x0, mesh
    mov w1, #0
1:  mov w2, #0
2:  ADR x3, corners
    mov w4, #0
3:  ldrb w5, [x3, w4, uxtw]
    and w6, w5, #1
    add w6, w6, w1
    lsr w7, w5, #2
    add w7, w7, w2
    lsl w6, w6, #8
    lsl w7, w7, #8
    mov w8, #256
    strh w6, [x0]
    strh w8, [x0, #2]
    strh w7, [x0, #4]
    mov w8, #FACE_UP
    strb w8, [x0, #MV_FACE]
    mov w8, #3
    strb w8, [x0, #MV_AO]
    and w8, w5, #1
    lsl w8, w8, #4
    strb w8, [x0, #MV_U]
    lsr w8, w5, #2
    lsl w8, w8, #4
    strb w8, [x0, #MV_V]
    mov w8, #T_GRASS_TOP
    strh w8, [x0, #MV_LAYER]
    MOV32 w8, 0xff|(TINT_GRASS<<16)
    str w8, [x0, #MV_SKY]
    add x0, x0, #MV_SIZE
    add w4, w4, #1
    cmp w4, #4
    b.lo 3b
    add w2, w2, #1
    cmp w2, #16
    b.lo 2b
    add w1, w1, #1
    cmp w1, #16
    b.lo 1b
    ADR x0, mesh
    mov w1, #256
    bl _gfx_mesh_upload
    ADR x9, list
    str x0, [x9, #DR_BUF]
    mov w10, #256
    str w10, [x9, #DR_QUADS]
    ADR x10, params
    str x9, [x10, #FP_DRAWS]
    mov w11, #1
    str w11, [x10, #FP_NDRAWS]
    LEAVE

; Lshoot(x0 path): the mobs and the ground from FP_CAMX.., ground at y = 64
Lshoot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x9, params
    ldp d0, d1, [x9, #FP_CAMX]
    ldr d2, [x9, #FP_CAMZ]
    mov w10, #-8
    scvtf d3, w10
    fsub d0, d3, d0
    fsub d2, d3, d2
    mov w10, #63
    scvtf d3, w10
    fsub d1, d3, d1
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ADR x9, list
    stp s0, s1, [x9]
    str s2, [x9, #8]
    BUILD 1.0
    ADR x0, params
    bl _gfx_frame
    ldr x0, [sp, #16]
    bl _gfx_capture
    cmp w0, #0
    COND "capture", eq
    ldp x29, x30, [sp], #32
    ret

; One mob of the poses: walk strength, head turn, pitch, hurt, death ticks
.macro POSE x, z, yaw, limb, turn, pitch, hurt=0, death=0
    mov w0, w19
    DBL d0, \x
    DBL d1, 64.0
    DBL d2, \z
    cmp w19, #0
    DBL d3, 2.6
    movi d4, #0
    fcsel d3, d4, d3, eq
    fadd d2, d2, d3
    FLOAT s3, \yaw
    bl _mobs_spawn
    FLOAT s0, \limb
    stp s0, s0, [x0, #MB_LSPD]
    str s0, [x0, #MB_LIMB]
    FLOAT s0, \yaw
    FLOAT s1, \turn
    fadd s0, s0, s1
    stp s0, s0, [x0, #MB_HEAD]
    FLOAT s0, \pitch
    stp s0, s0, [x0, #MB_PITCH]
    mov w9, #\hurt
    str w9, [x0, #MB_HURT]
.if \death
    mov w9, #\death
    str w9, [x0, #MB_DEATH]
    mov w9, #2
    str w9, [x0]
.endif
.endm

t_pictures:
    ENTER
    mov x0, #0
    mov w1, #1200
    mov w2, #700
    bl _gfx_init
    cmp w0, #0
    COND "gfx", eq
    ADR x0, atlas
    bl _tex_build
    ADR x0, atlas
    mov w1, #TILES
    bl _gfx_set_atlas
    ADR x0, font
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font
    bl Lground
    FSET FP_FOG, 0.6
    FSET FP_FOG+4, 0.75
    FSET FP_FOG+8, 1.0
    FSET FP_SKYTOP, 0.4
    FSET FP_SKYTOP+4, 0.6
    FSET FP_SKYTOP+8, 1.0
    FSET FP_SUNDIR+4, 1.0
    FSET FP_DAY, 1.0
    FSET FP_FOGSTART, 1000.0
    FSET FP_FOGEND, 2000.0

    ; Pigs in front, sheep behind: standing, walking, looking aside and up, hurt, falling, from behind
    SEED 1
    mov w19, #0
1:  POSE 4.0, -1.0, 150.0, 0.0, 0.0, 0.0
    POSE 2.4, -1.0, 110.0, 0.8, 0.0, 0.0
    POSE 0.8, -1.0, 180.0, 0.0, 50.0, -30.0
    POSE -0.8, -1.0, 215.0, 0.3, 0.0, 20.0, 5
    POSE -2.4, -1.0, 150.0, 0.0, 0.0, 0.0, 0, 7
    POSE -4.0, -1.0, 330.0, 0.0, 0.0, 0.0
    add w19, w19, #1
    cmp w19, #2
    b.lo 1b
    CAM 0.0, 67.2, -6.5
    FLOAT s0, 0.9
    FLOAT s1, 1.7142857
    FLOAT s2, 25.0
    FLOAT s3, 0.0
    bl Lcamera
    CSTR x0, "build/t_mobs/poses.bmp"
    bl Lshoot

    ; Close, one each
    SEED 1
    SPAWN 0, 0.0, 64.0, 0.0, 145.0
    CAM 0.0, 65.3, -2.0
    FLOAT s0, 0.9
    FLOAT s1, 1.7142857
    FLOAT s2, 25.0
    FLOAT s3, 0.0
    bl Lcamera
    CSTR x0, "build/t_mobs/pig.bmp"
    bl Lshoot
    SEED 1
    SPAWN 1, 0.0, 64.0, 0.0, 145.0
    CAM 0.0, 65.6, -2.4
    CSTR x0, "build/t_mobs/sheep.bmp"
    bl Lshoot

    ; The most quads there can be: 48, all hurt
    SEED 1
    mov w19, #0
2:  and w9, w19, #7
    lsr w10, w19, #3
    sub w9, w9, #4
    lsl w9, w9, #1
    lsl w10, w10, #1
    scvtf d0, w9
    scvtf d2, w10
    mov w9, #64
    scvtf d1, w9
    mov w0, #1
    fmov s3, wzr
    bl _mobs_spawn
    mov w9, #5
    str w9, [x0, #MB_HURT]
    add w19, w19, #1
    cmp w19, #MAX_MOBS
    b.lo 2b
    CAM 0.0, 69.0, -7.0
    CSTR x0, "build/t_mobs/crowd.bmp"
    bl Lshoot
    ADR x9, params
    ldr x9, [x9, #FP_ENTQUADS]
    ADR x10, _mobs_cap
    ldr x10, [x10]
    sub x10, x10, #64
    cmp x9, x10
    COND "64 quads left for the caller", ls
    mov w10, #48*122
    cmp x9, x10
    COND "all of them drawn", eq
    LEAVE

FN _main
    ENTER
    bl _o_init
    CSTR x0, "build/t_mobs"
    bl _rt_mkdirs
    bl _jm_init
    FLOAT s0, 1.62
    ADR x9, pl
    str s0, [x9, #PL_EYE]
    fmov s0, #20.0
    str s0, [x9, #PL_HEALTH]
    bl Lquiet
    bl t_quads
    bl t_spawn
    bl t_attack
    bl t_senses
    bl t_rough
    bl t_time
    bl t_pictures
    CSTR x0, "mobs"
    bl _t_done
    LEAVE
