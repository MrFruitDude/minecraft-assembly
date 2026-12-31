; stream.s with the real jobs, light, mesher, save and gfx (offscreen), and a small world made here:
;   tools/t.sh stream world blocks jobs light mesher save nbt gfx jmath pack
; After every step the loaded world is compared with one worked out from nothing: blocks from the
; generator below plus a log of the edits, light from _light_chunk on a copy, meshes from
; _mesh_section against the bytes in the GPU buffers.
; Saves go to build/t_stream/world, which is emptied first.
.include "test.inc"
.include "testold.inc"

.set LIMIT_NS, 60000000000          ; longest wait for _stream_ready
.set WATCHDOG, 240                  ; seconds until the whole test is killed
.set MAX_LOG, 200000
.set LG_SIZE, 16                    ; i32 x, y, z, id
.set DR_LIST, 24                    ; as in stream.s

.zerofill __DATA,__bss,log,MAX_LOG*LG_SIZE,4
.zerofill __DATA,__bss,nlog,8,3
.zerofill __DATA,__bss,want,CH_SIZE,4       ; the chunk as it should be
.zerofill __DATA,__bss,relit,CH_SIZE,4
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,planes,96,4
.zerofill __DATA,__bss,mats,128,4
.zerofill __DATA,__bss,atlas,81*1024,4
.zerofill __DATA,__bss,stats,16,4
.zerofill __DATA,__bss,slow,8,3             ; 1: the generator takes a random time
.zerofill __DATA,__bss,generated,8,3
.zerofill __DATA,__bss,radius,8,3
.zerofill __DATA,__bss,t_max,8,3            ; ns spent in _stream_update
.zerofill __DATA,__bss,t_sum,8,3
.zerofill __DATA,__bss,t_num,8,3
.zerofill __DATA,__bss,before,9*NSECT*16,4
.zerofill __DATA,__bss,heap,64,3
.zerofill __DATA,__bss,times,8192,3
.set MANY, 40
.zerofill __DATA,__bss,tg,MANY*12,3         ; i32 x, z, radius: what the areas should have, 0 none
.zerofill __DATA,__bss,told,0x10001*12,3    ; the same as the generator was told: the player, then every slot
.zerofill __DATA,__bss,ntold,8,3
.zerofill __DATA,__bss,onlyrest,8,3
.zerofill __DATA,__bss,refused,8,3          ; chunks asked for that the generator knows nobody wants
.zerofill __DATA,__bss,gpu,8,3              ; bytes on the GPU before anything was loaded
.section __DATA,__data
.p2align 3
pos:    .double -5.5, 3.25                  ; the player, x and z
ntg:    .quad 9                             ; entries of tg in use
seed:   .quad 0x9e3779b97f4a7c15
.const
edit_ids:
    .byte B_AIR, B_AIR, B_AIR, B_STONE, B_GLOWSTONE, B_WATER, B_GLASS, B_TORCH
    .byte B_OAK_LEAVES, B_OAK_SLAB, B_SNOW, B_LAVA, B_AIR, B_STONE, B_CACTUS, B_ICE
corner: .byte 0, 1, 14, 15
heights:                                    ; surface, section borders, and the dark corridor
    .short 64, 65, 62, 79, 80, -20, -17, -18
radii:  .byte 7, 2, 1, 5, 9, 4
.text

.macro GET r, sym
    adrp \r, \sym@PAGE
    ldr \r, [\r, \sym@PAGEOFF]
.endm
; Stores x-register \r. Clobbers x17.
.macro PUT r, sym
    adrp x17, \sym@PAGE
    str \r, [x17, \sym@PAGEOFF]
.endm
.macro SAY text
    CSTR x0, "\text"
    bl _printf
    mov x0, #0
    bl _fflush
.endm

; rnd(w0 n) -> w0 0..n-1. Main thread.
rnd:
    adrp x9, seed@PAGE
    ldr x10, [x9, seed@PAGEOFF]
    eor x10, x10, x10, lsl #13
    eor x10, x10, x10, lsr #7
    eor x10, x10, x10, lsl #17
    str x10, [x9, seed@PAGEOFF]
    lsr x10, x10, #20
    mov w0, w0
    udiv x11, x10, x0
    msub x0, x11, x0, x10
    ret

; ---------------------------------------------------------------- the world

; hash(w0, w1) -> x0
hash:
    MOV64 x9, 0x9e3779b97f4a7c15
    MOV64 x10, 0xbf58476d1ce4e5b9
    mov w0, w0
    orr x0, x0, x1, lsl #32
    add x0, x0, x9
    eor x0, x0, x0, lsr #30
    mul x0, x0, x10
    eor x0, x0, x0, lsr #27
    mul x0, x0, x10
    eor x0, x0, x0, lsr #31
    ret

; box(x0 chunk, w1 x0, w2 x1, w3 z0, w4 z1, w5 y0, w6 y1, w7 id), all bounds inclusive
box:
    add x0, x0, #CH_BLOCKS
    add w5, w5, #64
    add w6, w6, #64
1:  mov w9, w3
2:  mov w10, w1
3:  lsl w11, w5, #8
    orr w11, w11, w9, lsl #4
    orr w11, w11, w10
    strb w7, [x0, x11]
    add w10, w10, #1
    cmp w10, w2
    b.le 3b
    add w9, w9, #1
    cmp w9, w4
    b.le 2b
    add w5, w5, #1
    cmp w5, w6
    b.le 1b
    ret
.macro BOX x0_, x1_, z0_, z1_, y0_, y1_, id
    mov x0, x19
    mov w1, \x0_
    mov w2, \x1_
    mov w3, \z0_
    mov w4, \z1_
    mov w5, \y0_
    mov w6, \y1_
    mov w7, \id
    bl box
.endm

; fill(chunk): flat land with pillars, ponds and a corridor, from CH_X and CH_Z alone
fill:
    ENTER
    mov x19, x0
    ldp w0, w1, [x19, #CH_X]
    bl hash
    mov x20, x0
    add x0, x19, #CH_BLOCKS
    mov w1, #B_STONE
    MOV32 x2, 128*256
    bl _memset
    BOX #0, #15, #0, #15, #-64, #-64, #B_BEDROCK
    BOX #0, #15, #0, #15, #60, #62, #B_DIRT
    BOX #0, #15, #0, #15, #63, #63, #B_GRASS_BLOCK
    BOX #0, #15, #7, #8, #-20, #-17, #B_AIR     ; goes on in the chunks west and east
    tst x20, #3
    b.ne 1f
    BOX #3, #3, #7, #7, #-20, #-20, #B_GLOWSTONE
1:  tst x20, #0x1c
    b.ne 2f
    BOX #4, #11, #0, #15, #62, #63, #B_WATER
2:  ; Three pillars, the first at a corner of the chunk
    mov w21, #0
3:  ubfx x22, x20, #8, #4
    ubfx x23, x20, #12, #4
    cbnz w21, 4f
    tst w22, #1
    csetm w22, ne
    and w22, w22, #15
    tst w23, #1
    csetm w23, ne
    and w23, w23, #15
4:  ubfx x24, x20, #16, #5
    add w24, w24, #64
    BOX w22, w22, w23, w23, #64, w24, #B_COBBLESTONE
    tbz x20, #22, 5f
    BOX w22, w22, w23, w23, w24, w24, #B_GLOWSTONE
5:  ror x20, x20, #16
    add w21, w21, #1
    cmp w21, #3
    b.ne 3b
    mov x0, x19
    bl _o_widen
    mov x0, x19
    bl _chunk_rescan
    LEAVE

; The generator that stream.s calls on worker threads
FN _gen_chunk
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldp w0, w1, [x19, #CH_X]
    ADR x11, told                           ; the player first
    GET x10, ntold
    add x10, x10, #1
11: ldp w2, w3, [x11]
    ldr w4, [x11, #8]
    cbz w4, 13f                             ; a free slot
    subs w2, w0, w2
    cneg w2, w2, mi
    subs w2, w2, #2
    csel w2, w2, wzr, pl
    subs w3, w1, w3
    cneg w3, w3, mi
    subs w3, w3, #2
    csel w3, w3, wzr, pl
    smull x2, w2, w2
    smaddl x2, w3, w3, x2
    mul w4, w4, w4
    cmp x2, x4
    b.ls 12f
13: add x11, x11, #12
    subs x10, x10, #1
    b.ne 11b
    ADR x9, refused
    mov x10, #1
    ldaddal x10, x10, [x9]
    mov w0, #0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
12:
    ADR x9, generated
    mov x10, #1
    ldaddal x10, x10, [x9]
    GET x9, slow
    cbz x9, 1f
    bl _rt_time_ns
    ldr w1, [x19, #CH_X]
    bl hash
    and w0, w0, #1023
    bl _usleep
1:  mov x0, x19
    bl fill
    mov w0, #1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; The order around the player is the real generator's business
FN _gen_center
    ADR x9, told
    stp w0, w1, [x9]
    str w2, [x9, #8]
    ret
FN _gen_areas
    ADR x9, told + 12
    ADR x10, ntold
    str xzr, [x10]
    mov w11, #12
    umull x11, w1, w11
1:  cbz x11, 2f
    subs x11, x11, #4
    ldr w12, [x0, x11]
    str w12, [x9, x11]
    b 1b
2:  dmb ish
    str x1, [x10]
    ret

; edit(w0 x, w1 y, w2 z, w3 id): sets a block and writes it to the log if it was possible
edit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    CKCALL _o_set
    tbnz w0, #31, 9f
    GET x9, nlog
    ADR x10, log
    add x10, x10, x9, lsl #4
    ldr q0, [sp, #16]
    str q0, [x10]
    add x9, x9, #1
    PUT x9, nlog
9:  ldp x29, x30, [sp], #32
    ret

; expected(w0 cx, w1 cz): makes `want`
expected:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, want
    stp w0, w1, [x19]
    add x0, x19, #CH_BLOCKS
    MOV32 x1, WORLD_H*256
    bl _bzero
    mov x0, x19
    bl fill
    ldp w0, w1, [x19]
    ADR x9, log
    GET x10, nlog
    add x11, x19, #CH_BLOCKS
1:  cbz x10, 2f
    sub x10, x10, #1
    ldp w12, w13, [x9]
    ldp w14, w15, [x9, #8]
    add x9, x9, #LG_SIZE
    cmp w0, w12, asr #4
    b.ne 1b
    cmp w1, w14, asr #4
    b.ne 1b
    and w12, w12, #15
    and w14, w14, #15
    add w13, w13, #64
    orr w12, w12, w14, lsl #4
    orr w12, w12, w13, lsl #8
    ADR x16, _old_state
    ldrh w15, [x16, w15, uxtw #1]
    strh w15, [x11, x12, lsl #1]
    b 1b
2:  mov x0, x19
    bl _chunk_rescan
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- comparing

; ring(w0 dx, w1 dz) -> w0 smallest k for which a chunk within k steps lies in the radius, up to 4.
; By trying all of them, unlike the formula in stream.s.
ring:
    GET x9, radius
    mul x9, x9, x9
    mov w2, #0
1:  neg w3, w2
2:  neg w4, w2
3:  add w5, w0, w3
    add w6, w1, w4
    smull x5, w5, w5
    smaddl x5, w6, w6, x5
    cmp x5, x9
    b.ls 9f
    add w4, w4, #1
    cmp w4, w2
    b.le 3b
    add w3, w3, #1
    cmp w3, w2
    b.le 2b
    add w2, w2, #1
    cmp w2, #4
    b.ne 1b
9:  mov w0, w2
    ret

; ring_any(w0 cx, w1 cz) -> w0 smallest ring around the player or, one further, around a guest; w1 the player's
ring_any:
    ENTER
    mov w19, w0
    mov w20, w1
    bl center
    sub w0, w19, w0
    sub w1, w20, w1
    bl ring
    mov w21, w0
    mov w22, w0
    GET x23, radius
    ADR x24, tg
    GET x25, ntg
1:  ldp w0, w1, [x24]
    ldr w9, [x24, #8]
    add x24, x24, #12
    cbz w9, 2f
    PUT x9, radius
    sub w0, w19, w0
    sub w1, w20, w1
    bl ring
    add w0, w0, #1
    cmp w0, w21
    csel w21, w0, w21, lo
2:  subs w25, w25, #1
    b.ne 1b
    PUT x23, radius
    mov w0, w21
    mov w1, w22
    LEAVE

; center() -> w0, w1 the player's chunk
center:
    ADR x9, pos
    ldp d0, d1, [x9]
    fcvtms w0, d0
    fcvtms w1, d1
    asr w0, w0, #4
    asr w1, w1, #4
    ret

; same_mesh(x0 {handle, quads}, x1 {buffer, quads}) -> 1 if equal
same_mesh:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #8]
    ldr w10, [x1, #8]
    ldr x0, [x0]
    ldr x1, [x1]
    cmp w9, w10
    b.ne 8f
    cbz w9, 1f
    cbz x0, 8f
    stp x1, x9, [sp, #16]
    MSG "contents"
    ldp x1, x2, [sp, #16]
    lsl x2, x2, #6
    bl _memcmp
    cbz w0, 7f
    b 8f
1:  cbnz x0, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; compare(w0 cx, w1 cz of the middle, w2 rings r) -> x0 number of differences between the loaded world
; and one made from nothing. Looks at the chunks of ring 0 up to w2 steps from the middle, and at the
; light and blocks around them. Prints the first ones.
compare:
    ENTER 176                       ; [sp] n[9], [sp,#80] n of the copy, [sp,#160] printf
    sub sp, sp, #MO_SIZE
    add x28, sp, #MO_SIZE
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov x22, #0
.macro DIFFERENT what, sect
    add x22, x22, #1
    cmp x22, #6
    b.hi 77f
    sub sp, sp, #32
    sxtw x9, w25
    sxtw x10, w26
    stp x9, x10, [sp]
    mov x11, \sect
    str x11, [sp, #16]
    CSTR x0, "  \what differs in chunk %ld %ld section %ld\n"
    bl _printf
    add sp, sp, #32
77:
.endm
    add w9, w21, #2
    neg w24, w9                     ; dz
1:  add w9, w21, #2
    neg w23, w9                     ; dx
2:  add w25, w19, w23
    add w26, w20, w24
    ; distance class: rings from the player, but no farther than asked for
    mov w0, w25
    mov w1, w26
    bl ring_any
    mov w27, w0
    cmp w23, #0
    cneg w9, w23, mi
    cmp w24, #0
    cneg w10, w24, mi
    cmp w9, w10
    csel w9, w9, w10, gt
    subs w9, w9, w21
    csel w9, w9, wzr, pl
    cmp w9, w27
    csel w27, w9, w27, gt
    cmp w27, #2
    b.gt Lnext

    mov w0, w25
    mov w1, w26
    bl _world_get_chunk
    cbnz x0, 3f
    DIFFERENT "presence", #-1
    b Lnext
3:  mov w0, w25
    mov w1, w26
    bl expected
    mov w0, w25
    mov w1, w26
    bl _world_get_chunk
    add x0, x0, #CH_BLOCKS
    ADR x1, want+CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcmp
    cbz w0, 4f
    DIFFERENT "block", #-1
4:  cmp w27, #1
    b.gt Lnext
    mov w0, w25
    mov w1, w26
    mov x2, x28
    bl _world_neighbors
    cbnz w0, 5f
    DIFFERENT "neighbourhood", #-1
    b Lnext
5:  ldp q0, q1, [x28]
    ldp q2, q3, [x28, #32]
    ldr x9, [x28, #64]
    stp q0, q1, [x28, #80]
    stp q2, q3, [x28, #112]
    str x9, [x28, #144]
    ADR x0, relit
    str x0, [x28, #80+4*8]
    ldr x1, [x28, #4*8]
    MOV32 x2, CH_LIGHT
    bl _memcpy
    add x0, x28, #80
    bl _light_chunk
    ldr x0, [x28, #4*8]
    MOV32 x9, CH_LIGHT
    add x0, x0, x9
    ADR x1, relit
    add x1, x1, x9
    MOV32 x2, WORLD_H*256
    bl _memcmp
    cbz w0, 6f
    DIFFERENT "light", #-1
6:  cbnz w27, Lnext
    mov w27, #0
7:  mov x0, x28
    mov w1, w27
    mov x2, sp
    bl _mesh_section
    ldr x9, [x28, #4*8]
    add x9, x9, #CH_MESH
    add x0, x9, x27, lsl #5
    mov x1, sp
    bl same_mesh
    cbnz w0, 8f
    DIFFERENT "opaque mesh", x27
8:  ldr x9, [x28, #4*8]
    add x9, x9, #CH_MESH
    add x9, x9, x27, lsl #5
    add x0, x9, #MH_TBUF
    add x1, sp, #MO_TBUF
    bl same_mesh
    cbnz w0, 9f
    DIFFERENT "translucent mesh", x27
9:  ldr x0, [sp, #MO_OBUF]
    bl _free
    ldr x0, [sp, #MO_TBUF]
    bl _free
    add w27, w27, #1
    cmp w27, #NSECT
    b.ne 7b
Lnext:
    add w9, w21, #2
    add w23, w23, #1
    cmp w23, w9
    b.le 2b
    add w9, w21, #2
    add w24, w24, #1
    cmp w24, w9
    b.le 1b
    mov x0, x22
    LEAVE

; compare_all() -> x0 differences within the whole radius
compare_all:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl center
    GET x2, radius
    bl compare
    ldp x29, x30, [sp], #16
    ret
.macro COMPARE_ALL name, idx=#0
    bl compare_all
    cmp x0, #0
    cset x0, eq
    CHECK "\name", \idx
.endm

; ---------------------------------------------------------------- running

; step(): one update, timed
step:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _rt_time_ns
    str x0, [sp, #16]
    ADR x9, pos
    ldp d0, d1, [x9]
    CKCALL _stream_update
    bl _rt_time_ns
    ldr x9, [sp, #16]
    sub x0, x0, x9
    GET x9, t_max
    cmp x0, x9
    csel x9, x0, x9, hi
    PUT x9, t_max
    GET x9, t_sum
    add x9, x9, x0
    PUT x9, t_sum
    GET x9, t_num
    add x9, x9, #1
    PUT x9, t_num
    ldp x29, x30, [sp], #32
    ret

clear_times:
    PUT xzr, t_max
    PUT xzr, t_sum
    PUT xzr, t_num
    ret

; settle(w0 pause between updates in us) -> x0 ns until _stream_ready, 0 if that took too long
settle:
    ENTER
    mov w20, w0
    bl _rt_time_ns
    mov x19, x0
1:  bl step
    CKCALL _stream_ready
    mov w21, w0
    bl _rt_time_ns
    sub x22, x0, x19
    cbnz w21, 2f
    MOV64 x9, LIMIT_NS
    cmp x22, x9
    b.hs 3f
    mov w0, w20
    bl _usleep
    b 1b
2:  mov x0, x22
    b 9f
3:  SAY "  timed out waiting for the world\n"
    mov x0, #0
9:  LEAVE
; settle_all() -> x0 as settle. Goes on until no job is left: _stream_ready does not wait for the
; outermost chunks when the ones inside are done already, but comparing needs them.
settle_all:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #24]
    mov w0, #200
    bl settle
    str x0, [sp, #16]
    mov w19, #0
1:  mov w0, #1
    bl steps
    mov w0, #1
    bl stat
    cbz w0, 2f
    add w19, w19, #1
    mov w9, #20000
    cmp w19, w9
    b.ne 1b
    str xzr, [sp, #16]
2:  ldr x0, [sp, #16]
    ldr x19, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
.macro SETTLE name, idx=#0
    bl settle_all
    CHECK "\name", \idx
.endm

; steps(w0 count): updates with short pauses
steps:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
1:  bl step
    mov w0, #300
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; go(w0 x, w1 z): moves the player to a block
go:
    scvtf d0, w0
    scvtf d1, w1
    fmov d2, #0.5
    fadd d0, d0, d2
    fadd d1, d1, d2
    ADR x9, pos
    stp d0, d1, [x9]
    ret

; set_radius(w0)
set_radius:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w0
    PUT x0, radius
    CKCALL _stream_radius
    ldp x29, x30, [sp], #16
    ret

; busy(x0 us): keeps a worker occupied
.p2align 2
busy:
    b _usleep

; crowd(): gives the workers other things to do, so that the jobs of stream.s start and end at any time
; and several updates pass meanwhile. Their results must not disturb it.
crowd:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    bl _jobs_pending
    cmp x0, #200
    b.hi 9f
    mov w0, #24
    bl rnd
    mov w19, w0
1:  cbz w19, 9f
    mov w0, #1500
    bl rnd
    mov x1, x0
    ADR x0, busy
    mov x2, #0
    mov x3, #0
    mov w4, #0
    bl _jobs_submit
    sub w19, w19, #1
    b 1b
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; near(w0 y range, w1 lowest y, w2 spread in blocks) edits a random block near the player
near:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x9, pos
    ldp d0, d1, [x9]
    fcvtms w22, d0
    fcvtms w23, d1
    lsl w0, w21, #1
    bl rnd
    sub w0, w0, w21
    add w22, w22, w0
    lsl w0, w21, #1
    bl rnd
    sub w0, w0, w21
    add w23, w23, w0
    mov w0, w19
    bl rnd
    add w24, w0, w20
    mov w0, #16
    bl rnd
    ADR x9, edit_ids
    ldrb w3, [x9, x0]
    mov w0, w22
    mov w1, w24
    mov w2, w23
    bl edit
    LEAVE

; random_edit(): above ground or in the corridor
random_edit:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #4
    bl rnd
    mov w9, w0
    mov w0, #30
    mov w1, #58
    mov w2, #40
    cbnz w9, 1f
    mov w0, #7
    mov w1, #-22
1:  bl near
    ldp x29, x30, [sp], #16
    ret

; stat(w0 index) -> w0
stat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x0, stats
    CKCALL _stream_stats
    ldr x9, [sp, #16]
    ADR x10, stats
    ldr w0, [x10, x9, lsl #2]
    ldp x29, x30, [sp], #32
    ret

; census(w0 1 if no job may hold a chunk) -> x0 number of chunks in the map. Checks that each is in its
; own slot, inside ring 3, and not pinned.
census:
    ENTER
    mov w23, w0
    ADR x19, _world_chunks
    mov w20, #0
    mov x21, #0
1:  ldr x22, [x19, x20, lsl #3]
    mov w25, #0                     ; how many were before it in the slot
    cbz x22, 3f
31: add x21, x21, #1
    ldp w9, w10, [x22, #CH_X]
    and w9, w9, #63
    and w10, w10, #63
    orr w9, w9, w10, lsl #6
    cmp w9, w20
    cset x0, eq
    CHECK "slot", x20
    cbz w23, 32f
    ldp w0, w1, [x22, #CH_X]
    bl ring_any
    mov w24, w1
    cmp w24, #2
    ccmp w25, #0, #4, ls
    cset x0, eq
    CHECK "the player's chunks are found first", x20
    ldp w0, w1, [x22, #CH_X]
    bl ring_any
    cmp w0, #3
    cset x0, le
    CHECK "unloaded outside ring 3", x20
    cmp w24, #1
    b.ls 6f
    add x9, x22, #CH_MESH
    mov w10, #2*NSECT
    mov x11, #0
5:  ldr x12, [x9], #16
    orr x11, x11, x12
    subs w10, w10, #1
    b.ne 5b
    cmp x11, #0
    cset x0, eq
    CHECK "no meshes but the player's", x20
6:
    ldr w9, [x22, #CH_PINS]
    cmp w9, #0
    cset x0, eq
    CHECK "no pins at rest", x20
32: ldr x22, [x22, #CH_CHAIN]
    add w25, w25, #1
    ADR x9, shared
    ldr w10, [x9]
    cmp x22, #0
    cinc w10, w10, ne
    str w10, [x9]
    cbnz x22, 31b
3:  add w20, w20, #1
    cmp w20, #4096
    b.ne 1b
    mov x0, x21
    LEAVE

; rest(): updates until no job is left and the sweep is over, then checks the census
rest:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #60
    bl steps
    mov w0, #1
    bl census
    mov x1, x0
    mov w0, #0
    str x1, [sp, #-16]!
    bl stat
    ldr x1, [sp], #16
    cmp w0, w1
    cset x0, eq
    CHECK "stats count the chunks of the map", x1
    mov w0, #1
    bl stat
    cmp w0, #0
    cset x0, eq
    CHECK "no jobs at rest", #0
    ldp x29, x30, [sp], #16
    ret

; heap_bytes() -> x0 bytes in use by malloc
heap_bytes:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0
    ADR x1, heap
    bl _malloc_zone_statistics
    ADR x9, heap
    ldr x0, [x9, #8]                ; size_in_use
    ldp x29, x30, [sp], #16
    ret

; gpu_bytes() -> x0 allocated on the GPU once no frame holds a mesh any more
gpu_bytes:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x0, frame
    str wzr, [x0, #FP_NDRAWS]
    str wzr, [x0, #FP_NTDRAWS]
    mov w19, #4
1:  ADR x0, frame
    bl _gfx_frame
    subs w19, w19, #1
    b.ne 1b
    bl _MTLCreateSystemDefaultDevice
    MSG "currentAllocatedSize"
    mov x19, x0                     ; without the ring of the lists, whose size follows the radius
    ADR x9, _gfx_lists
    ldr x0, [x9]
    MSG "length"
    sub x0, x19, x0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro GPU_CLEAN idx
    bl gpu_bytes
    GET x9, gpu
    subs x0, x0, x9
    csel x0, x0, xzr, pl
    mov x9, #0x100000                   ; the shared index buffer may have grown
    cmp x0, x9
    cset x0, lo
    CHECK "no mesh is left on the GPU", \idx
.endm

; ---------------------------------------------------------------- tests

; The nine middle chunks of the edited place: handles of all sections -> `before`
; handles(w0 cx, w1 cz, x2 out): 9*24 pairs
handles:
    ENTER
    mov w19, w0
    mov w20, w1
    mov x21, x2
    mov w22, #0
1:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w19, w11
    sub w0, w0, #1
    add w1, w20, w10
    sub w1, w1, #1
    bl _world_get_chunk
    add x0, x0, #CH_MESH
    mov w9, #NSECT
2:  ldr x10, [x0, #MH_OBUF]
    ldr x11, [x0, #MH_TBUF]
    stp x10, x11, [x21], #16
    add x0, x0, #MH_SIZE
    subs w9, w9, #1
    b.ne 2b
    add w22, w22, #1
    cmp w22, #9
    b.ne 1b
    LEAVE

; one_edit(w0 x, w1 y, w2 z, w3 id, w4 index): the edit must reach the screen in one piece: as soon as
; any mesh changes, everything has to be right. -> x0 updates it took
one_edit:
    ENTER 9*NSECT*16
    mov w19, w0
    mov w20, w2
    mov w21, w4
    asr w22, w0, #4
    asr w23, w2, #4
    stp w1, w3, [sp]
    mov w0, w22
    mov w1, w23
    ADR x2, before
    bl handles
    ldp w1, w3, [sp]
    mov w0, w19
    mov w2, w20
    bl edit
    CKCALL _stream_ready
    ADR x9, _block_props            ; an edit that changes nothing leaves the world ready
    mov w24, w0
    mov x25, #0
1:  add x25, x25, #1
    bl step
    mov w0, w22
    mov w1, w23
    mov x2, sp
    bl handles
    ADR x0, before
    mov x1, sp
    mov x2, #9*NSECT*16
    bl _memcmp
    cbnz w0, 2f
    CKCALL _stream_ready
    cbnz w0, 2f                     ; nothing visible changed
    cmp x25, #2000
    b.eq 3f
    mov w0, #100
    bl _usleep
    b 1b
2:  mov w0, w22
    mov w1, w23
    mov w2, #1
    bl compare
    cmp x0, #0
    cset x0, eq
    CHECK "an edit appears whole", x21
    mov x0, x25
    b 9f
3:  mov x0, #0
    CHECK "an edit appears", x21
    mov x0, x25
9:  LEAVE

; Edits at every corner and next to it, on the surface, at section borders and in the dark
test_corners:
    ENTER 32
    mov w19, #0                     ; index
    mov x20, #0                     ; updates used
    mov w22, #0                     ; most updates for one edit
    ; A chunk 3 away in the same place must keep its meshes
    mov w0, #2
    mov w1, #0
    bl _world_get_chunk
    ldr x9, [x0, #CH_MESH + 7*MH_SIZE]
    str x9, [sp]
1:  tbz w19, #0, 2f                 ; half of them while the workers are busy
    bl crowd
2:  and w9, w19, #3
    ubfx w10, w19, #2, #2
    ubfx w11, w19, #4, #3
    ADR x12, corner
    ldrb w23, [x12, x9]
    ldrb w24, [x12, x10]
    sub w23, w23, #32               ; chunk -2, -1
    sub w24, w24, #16
    ADR x12, heights
    ldrsh w25, [x12, x11, lsl #1]
    ; Put in a block, then light or air
    mov w0, w23
    mov w1, w25
    mov w2, w24
    mov w3, #B_COBBLESTONE
    mov w4, w19
    bl one_edit
    cmp w0, w22
    csel w22, w0, w22, hi
    add x20, x20, x0
    mov w0, w23
    mov w1, w25
    mov w2, w24
    tst w19, #1
    mov w3, #B_GLOWSTONE
    csel w3, w3, wzr, ne
    mov w4, w19
    bl one_edit
    cmp w0, w22
    csel w22, w0, w22, hi
    add x20, x20, x0
    add w19, w19, #1
    cmp w19, #128
    b.ne 1b
    mov w0, #2
    mov w1, #0
    bl _world_get_chunk
    ldr x9, [x0, #CH_MESH + 7*MH_SIZE]
    ldr x10, [sp]
    cmp x9, x10
    cset x0, eq
    CHECK "chunks far from an edit keep their meshes", #0
    SETTLE "ready after the corner edits"
    COMPARE_ALL "world after the corner edits"
    lsr w9, w19, #0
    lsl w9, w9, #1
    ucvtf d0, x20
    ucvtf d1, w9
    fdiv d0, d0, d1
    str d0, [sp]
    str x22, [sp, #8]
    CSTR x0, "  edits on screen after %.2f updates on average, %ld at most\n"
    bl _printf
    LEAVE

; every_chunk_meshed(): no chunk of ring 0 is without a mesh, whatever is going on
every_chunk_meshed:
    ENTER
    bl center
    mov w19, w0
    mov w20, w1
    GET x21, radius
    neg w23, w21
1:  neg w22, w21
2:  mov w0, w22
    mov w1, w23
    bl ring
    cbnz w0, 4f
    add w0, w19, w22
    add w1, w20, w23
    bl _world_get_chunk
    ldr x9, [x0, #CH_MESH + 7*MH_SIZE]  ; y 48..63 always shows some ground
    cmp x9, #0
    cset x0, ne
    CHECK "a mesh stays until the next is ready", x22
4:  add w22, w22, #1
    cmp w22, w21
    b.le 2b
    add w23, w23, #1
    cmp w23, w21
    b.le 1b
    LEAVE

; Edits in every update, faster than they can be shown
test_storm:
    ENTER
    mov w19, #0
1:  mov w0, #6
    bl rnd
    mov w20, w0
2:  cbz w20, 3f
    bl random_edit
    sub w20, w20, #1
    b 2b
3:  tst w19, #3
    b.ne 4f
    bl crowd
4:  bl step
    bl every_chunk_meshed
    mov w0, #400
    bl rnd
    bl _usleep
    add w19, w19, #1
    cmp w19, #1200
    b.ne 1b
    SETTLE "ready after the storm"
    COMPARE_ALL "world after the storm"
    LEAVE

; Short bursts of edits in a small place while the jobs for it run. Comparing after each burst catches
; an edit that got lost, which later edits nearby would hide.
test_bursts:
    ENTER
    mov w19, #0
1:  mov w20, #6
2:  bl crowd
    mov w0, #4
    bl rnd
    add w21, w0, #1
3:  mov w0, #10
    mov w1, #58
    mov w2, #10
    bl near
    mov w0, #60
    bl rnd
    bl _usleep
    subs w21, w21, #1
    b.ne 3b
    bl step
    mov w0, #300
    bl rnd
    bl _usleep
    subs w20, w20, #1
    b.ne 2b
    SETTLE "ready after a burst", x19
    bl center
    mov w2, #1
    bl compare
    cmp x0, #0
    cset x0, eq
    CHECK "world after a burst", x19
    add w19, w19, #1
    cmp w19, #200
    b.ne 1b
    LEAVE

; Shafts of 64 blocks at the edge of a chunk that end at a section border. Opening the top lets the sky
; in: far below, walls in the next chunk and the floor in the next section change although neither the
; blocks nor the light there do.
test_shafts:
    ENTER
    mov w19, #0
1:  mov w20, #-17                   ; local x 15, or z
    mov w21, #-24
    cmp w19, #2
    b.lo 2f
    mov w20, #-24
    mov w21, #-32                   ; local z 0
2:  mov w22, #0
3:  mov w0, w20
    mov w1, w22
    mov w2, w21
    mov w3, #B_AIR
    bl edit
    add w22, w22, #1
    cmp w22, #63
    b.ne 3b
    mov w0, w20                     ; a lid at the surface, and nothing on it
    mov w1, #63
    mov w2, w21
    mov w3, #B_COBBLESTONE
    bl edit
    SETTLE "ready with a shaft", x19
    mov w0, w20
    mov w1, #63
    mov w2, w21
    mov w3, #B_AIR
    mov w4, #1000
    bl one_edit
    mov w0, w20
    mov w1, #63
    mov w2, w21
    mov w3, #B_COBBLESTONE
    mov w4, #1001
    bl one_edit
    add w19, w19, #2
    cmp w19, #4
    b.ne 1b
    SETTLE "ready after the shafts"
    COMPARE_ALL "world after the shafts"
    LEAVE

; look(s0 pitch, s1 yaw, d2 camera y): camera at the player. Fills frame and planes and draws the lists.
look:
    ENTER 80
    fmov s8, s0
    fmov s9, s1
    ADR x19, frame
    ADR x20, mats
    ADR x9, pos
    ldp d0, d1, [x9]
    stp d0, d2, [x19, #FP_CAMX]
    str d1, [x19, #FP_CAMZ]
    mov x0, x20
    fmov s0, #1.25
    fmov s1, #1.5
    fmov s2, #0.125
    mov w9, #1000
    scvtf s3, w9
    bl _mat_perspective
    add x0, x20, #64
    fmov s0, s8
    fmov s1, s9
    bl _mat_view
    add x0, x19, #FP_VIEWPROJ
    mov x1, x20
    add x2, x20, #64
    bl _mat_mul
    add x0, x19, #FP_INVVP
    add x1, x19, #FP_VIEWPROJ
    bl _mat_inverse
    ADR x0, planes
    add x1, x19, #FP_VIEWPROJ
    bl _frustum_extract
    mov x0, x19
    ADR x1, planes
    CKCALL _stream_draws
    LEAVE

; visible_count(): sections of ring 0 whose box passes _frustum_box, tested one by one.
; -> w0 opaque ones, w1 translucent ones, x2 quads. Checks that each is listed, with its origin.
visible_count:
    ENTER 64                        ; min, max, then the counts
    stp xzr, xzr, [sp, #32]
    str xzr, [sp, #48]
    bl center
    mov w19, w0
    mov w20, w1
    GET x21, radius
    ADR x28, frame
    neg w23, w21
1:  neg w22, w21
2:  mov w0, w22
    mov w1, w23
    bl ring
    cbnz w0, 7f
    add w0, w19, w22
    add w1, w20, w23
    bl _world_get_chunk
    mov x24, x0
    mov w25, #0
3:  add w9, w19, w22
    add w10, w20, w23
    lsl w9, w9, #4
    lsl w10, w10, #4
    lsl w11, w25, #4
    sub w11, w11, #64
    mov w12, #16
    scvtf d4, w12
    ldp d5, d6, [x28, #FP_CAMX]
    ldr d7, [x28, #FP_CAMZ]
    scvtf d0, w9
    scvtf d1, w11
    scvtf d2, w10
    fsub d0, d0, d5
    fsub d1, d1, d6
    fsub d2, d2, d7
    fadd d3, d0, d4
    fcvt s0, d0
    fcvt s3, d3
    fadd d5, d1, d4
    fcvt s1, d1
    fcvt s5, d5
    fadd d6, d2, d4
    fcvt s2, d2
    fcvt s6, d6
    stp s0, s1, [sp]
    str s2, [sp, #8]
    stp s3, s5, [sp, #16]
    str s6, [sp, #24]
    ADR x0, planes
    mov x1, sp
    add x2, sp, #16
    bl _frustum_box
    cbz w0, 6f
    add x26, x24, #CH_MESH
    add x26, x26, x25, lsl #5
    mov w27, #0
4:  ldr x9, [x26]
    ldr w10, [x26, #8]
    cbz w10, 5f
    add x11, sp, #32
    ldr w12, [x11, x27, lsl #2]
    add w12, w12, #1
    str w12, [x11, x27, lsl #2]
    ldr x12, [sp, #40]
    add x12, x12, x10
    str x12, [sp, #40]
    ; Find it in its list
    ldr x13, [x28, #FP_DRAWS]
    ldr w14, [x28, #FP_NDRAWS]
    cbz w27, 8f
    ldr x13, [x28, #FP_TDRAWS]
    ldr w14, [x28, #FP_NTDRAWS]
8:  mov x0, #0
    cbz w14, 9f
    sub w14, w14, #1
    ldr x15, [x13, #DR_BUF]
    ldr w16, [x13, #DR_QUADS]
    ldr x17, [x13, #DR_X]
    ldr w0, [x13, #DR_Z]
    add x13, x13, #DR_SIZE
    cmp x15, x9
    b.ne 8b
    ldur w11, [x13, #DR_LIST-DR_SIZE] ; with a list it may have fewer quads
    cmp w11, #0
    ccmp w16, w10, #2, ne
    csel w16, w10, w16, ls
    ldr x11, [sp]
    ldr w12, [sp, #8]
    cmp w16, w10
    ccmp x17, x11, #0, eq
    ccmp w0, w12, #0, eq
    cset x0, eq
9:  CHECK "a visible section is listed", x25
5:  add x26, x26, #MH_TBUF
    add w27, w27, #1
    cmp w27, #2
    b.ne 4b
6:  add w25, w25, #1
    cmp w25, #NSECT
    b.ne 3b
7:  add w22, w22, #1
    cmp w22, w21
    b.le 2b
    add w23, w23, #1
    cmp w23, w21
    b.le 1b
    ldp w0, w1, [sp, #32]
    ldr x2, [sp, #40]
    LEAVE

; in_order(x0 DR*, w1 count, w2 step in bytes) -> 1 if no section comes after one that it can hide. A
; section can hide another if on every axis it is not farther from the camera, on the same side.
in_order:
    ENTER
    mov x19, x0
    mov w20, w1
    sxtw x21, w2
    fmov s16, #-16.0
    movi v17.2s, #0
1:  subs w20, w20, #1
    b.le 8f
    mov x9, x19
    mov w10, w20
2:  add x9, x9, x21
    ; For each axis: cell of the camera is where origin is in (-16, 0]
    mov w11, #0                     ; axes where the later one is nearer or level
    mov w12, #0                     ; whether they differ at all
.irp off, DR_X, DR_Y, DR_Z
    ldr s0, [x19, #\off]            ; earlier
    ldr s1, [x9, #\off]             ; later
    fdiv s0, s0, s16
    fdiv s1, s1, s16
    fcvtms w13, s0                  ; 0 in the camera's cell, positive on the low side
    fcvtms w14, s1
    cmp w13, w14
    cinc w12, w12, ne
    ; later between 0 and earlier
    cmp w13, #0
    cneg w15, w13, lt
    cneg w16, w14, lt
    cmp w16, #0
    ccmp w16, w15, #0, ge
    cinc w11, w11, le
.endr
    cmp w11, #3
    ccmp w12, #0, #4, eq
    b.ne 7f
    subs w10, w10, #1
    b.ne 2b
    add x19, x19, x21
    b 1b
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  LEAVE

; lists_right() -> x0 1 when every list in the last draws is its mesh in the same order, without some quads that are turned away
; from the camera, worked out from their vertices. x1 = how many draws have one
.macro VERTEX x, y, z, off
    ldrsh w9, [x23, #\off+MV_X]
    ldrsh w10, [x23, #\off+MV_Y]
    ldrsh w11, [x23, #\off+MV_Z]
    scvtf \x, w9
    scvtf \y, w10
    scvtf \z, w11
.endm
; a x b, times the way from the camera to the first vertex: more than 0 when it is turned away. Else to 9
.macro TURNED ax, ay, az, bx, by, bz
    fmul d20, \ay, \bz
    fmsub d20, \az, \by, d20
    fmul d21, \az, \bx
    fmsub d21, \ax, \bz, d21
    fmul d22, \ax, \by
    fmsub d22, \ay, \bx, d22
    fmul d20, d20, d16
    fmadd d20, d21, d17, d20
    fmadd d20, d22, d18, d20
    fcmp d20, #0.0
    b.le 9f
.endm
lists_right:
    ENTER
    mov x26, #0
    ADR x9, _gfx_lists
    ldr x0, [x9]
    cbz x0, 8f
    bl _gfx_mesh_data
    mov x25, x0
    ADR x9, frame
    ldr x19, [x9, #FP_DRAWS]
    ldr w20, [x9, #FP_NDRAWS]
1:  cbz w20, 8f
    sub w20, w20, #1
    ldr w21, [x19, #DR_LIST]
    cbz w21, 7f
    add x26, x26, #1
    sub w21, w21, #1
    add x21, x25, x21, lsl #4       ; its indices
    ldr w22, [x19, #DR_QUADS]       ; those left
    ldr x0, [x19, #DR_BUF]
    bl _gfx_mesh_data
    mov x23, x0
    ldr x0, [x19, #DR_BUF]
    MSG "length"
    lsr x24, x0, #6
    mov w27, #0                     ; quad of the mesh
2:  cmp w27, w24
    b.hs 6f
    cbz w22, 4f
    ldrh w9, [x21]
    cmp w9, w27, lsl #2
    b.ne 4f
    add w10, w9, #1
    ldrh w11, [x21, #2]
    cmp w11, w10
    b.ne 9f
    add w10, w9, #2
    ldrh w11, [x21, #4]
    ldrh w12, [x21, #8]
    cmp w11, w10
    ccmp w12, w10, #0, eq
    b.ne 9f
    add w10, w9, #3
    ldrh w11, [x21, #6]
    ldrh w12, [x21, #10]
    cmp w11, w9
    ccmp w12, w10, #0, eq
    b.ne 9f
    add x21, x21, #12
    sub w22, w22, #1
    b 5f
4:  VERTEX d0, d1, d2, 0
    VERTEX d3, d4, d5, MV_SIZE
    VERTEX d6, d7, d8, 2*MV_SIZE
    VERTEX d9, d10, d11, 3*MV_SIZE
.irp r, 3, 6, 9
    fsub d\r, d\r, d0
.endr
.irp r, 4, 7, 10
    fsub d\r, d\r, d1
.endr
.irp r, 5, 8, 11
    fsub d\r, d\r, d2
.endr
    mov w9, #256
    scvtf d19, w9
    ldp s16, s17, [x19, #DR_X]
    ldr s18, [x19, #DR_Z]
    fcvt d16, s16
    fcvt d17, s17
    fcvt d18, s18
    fmadd d16, d16, d19, d0
    fmadd d17, d17, d19, d1
    fmadd d18, d18, d19, d2
    TURNED d3, d4, d5, d6, d7, d8
    TURNED d6, d7, d8, d9, d10, d11
5:  add x23, x23, #4*MV_SIZE
    add w27, w27, #1
    b 2b
6:  cbnz w22, 9f
7:  add x19, x19, #DR_SIZE
    b 1b
8:  mov x0, #1
    mov x1, x26
    LEAVE
9:  mov x0, #0
    mov x1, x26
    LEAVE

; Lists for several views and heights against the sections tested one by one
test_draws:
    ENTER 32
    str xzr, [sp, #16]
    mov w19, #0
1:  mov w9, #5
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    mov w9, #40
    mul w9, w9, w11
    sub w9, w9, #80
    scvtf s0, w9                    ; pitch -80..80
    mov w9, #77
    mul w9, w9, w19
    scvtf s1, w9
    mov w9, #7
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    mov w9, #83
    mul w9, w9, w11
    sub w9, w9, #130
    scvtf d2, w9                    ; from below the world to above it
    fmov d3, #0.3125
    fadd d2, d2, d3
    bl look
    bl visible_count
    ADR x20, frame
    ldr w9, [x20, #FP_NDRAWS]
    ldr w10, [x20, #FP_NTDRAWS]
    stp w0, w1, [sp]
    str x2, [sp, #8]
    cmp w9, w0
    ccmp w10, w1, #0, eq
    cset x0, eq
    CHECK "as many as there are", x19
    mov w0, #2
    bl stat
    ldp w9, w10, [sp]
    add w9, w9, w10
    cmp w0, w9
    cset x0, eq
    CHECK "drawn sections in the stats", x19
    mov w0, #3
    bl stat
    ldr x9, [sp, #8]
    cmp x9, w0, uxtw
    cset x0, eq
    CHECK "quads in the stats", x19
    ldr x0, [x20, #FP_DRAWS]
    ldr w1, [x20, #FP_NDRAWS]
    mov w2, #DR_SIZE
    bl in_order
    CHECK "opaque front to back", x19
    ldr x0, [x20, #FP_TDRAWS]
    ldr w1, [x20, #FP_NTDRAWS]
    sub w9, w1, #1
    sxtw x9, w9
    add x0, x0, x9, lsl #5
    mov w2, #-DR_SIZE
    bl in_order
    CHECK "translucent back to front", x19
    ADR x0, frame
    bl _gfx_frame
    mov w21, #3                     ; the same view again: lists come one frame after they were asked for
2:  ADR x0, frame
    ADR x1, planes
    bl _stream_draws
    ADR x0, frame
    bl _gfx_frame
    subs w21, w21, #1
    b.ne 2b
    bl lists_right
    ldr x9, [sp, #16]
    add x9, x9, x1
    str x9, [sp, #16]
    CHECK "lists leave out only quads turned away", x19
    add w19, w19, #1
    cmp w19, #35
    b.ne 1b
    ldr x0, [sp, #16]
    cmp x0, #0
    cset x0, ne
    CHECK "some sections have lists", #0
    LEAVE

; A long walk with jumps, edits and frames in flight
; While another level is in place, results of this one's jobs wait: nothing is taken in, and nothing is lost
test_elsewhere:
    ENTER
    mov w19, #0
1:  add w0, w19, #1
    lsl w0, w0, #10
    mov w1, #0
    bl go                           ; everything there is new
    bl step
    mov w0, #0
    bl stat
    mov w20, w0
    mov w0, #1
    bl stat
    mov w21, w0
    cmp w0, #0
    cset x0, ne
    CHECK "jobs are under way", x19
    ADR x9, _dim_place
    mov w10, #1
    str w10, [x9]
    CKCALL _stream_settle           ; until the workers have nothing left
    CKCALL _jobs_pending
    cmp x0, #0
    cset x0, eq
    CHECK "they are done", x19
    mov w0, #0
    bl stat
    cmp w0, w20
    cset x0, eq
    CHECK "no chunk came in elsewhere", x19
    mov w0, #1
    bl stat
    cmp w0, w21
    cset x0, eq
    CHECK "their results wait", x19
    ADR x9, _dim_place
    str wzr, [x9]
    CKCALL _stream_settle
    mov w0, #1
    bl stat
    cmp w0, #0
    cset x0, eq
    CHECK "back here they are taken in", x19
    SETTLE "ready after that", x19
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    COMPARE_ALL "nothing was lost"
    LEAVE

test_walk:
    ENTER 16
    mov w19, #0
    mov w20, #0                     ; most chunks at once
1:  mov w0, #40
    bl rnd
    cbnz w0, 2f
    ; A jump: one of nine places 1024 blocks apart, which share all their slots
    mov w0, #3
    bl rnd
    mov w21, w0
    mov w0, #3
    bl rnd
    lsl w1, w0, #10
    lsl w0, w21, #10
    bl go
    b 3f
2:  mov w0, #49
    bl rnd
    sub w21, w0, #24
    mov w0, #49
    bl rnd
    sub w22, w0, #24
    ADR x9, pos
    ldp d0, d1, [x9]
    scvtf d2, w21
    scvtf d3, w22
    fadd d0, d0, d2
    fadd d1, d1, d3
    stp d0, d1, [x9]
3:  bl random_edit
    bl random_edit
    tst w19, #7
    b.ne 5f
    bl crowd
5:  bl step
    mov w0, #0
    bl stat
    cmp w0, w20
    csel w20, w0, w20, hi
    tst w19, #7
    b.ne 4f
    fmov s0, #10.0
    ucvtf s1, w19
    mov w9, #70
    scvtf d2, w9
    bl look
    ADR x0, frame
    bl _gfx_frame
    mov w0, #0
    bl census
4:  mov w0, #1500
    bl rnd
    bl _usleep
    add w19, w19, #1
    cmp w19, #3000
    b.ne 1b
    str x20, [sp]
    CSTR x0, "  walk: %ld chunks in memory at most\n"
    bl _printf
    ; Ring 3 at radius 4 has 177 chunks. What waits to be saved or freed comes on top.
    cmp w20, #1000
    cset x0, lo
    CHECK "a bounded number of chunks", x20
    SETTLE "ready after the walk"
    COMPARE_ALL "world after the walk"
    ; Everywhere it has been
    mov w19, #0
5:  and w9, w19, #3
    lsr w10, w19, #2
    lsl w0, w9, #10
    lsl w1, w10, #10
    bl go
    SETTLE "ready in a place seen before", x19
    COMPARE_ALL "edits are still there", x19
    add w19, w19, #1
    cmp w19, #11
    b.ne 5b
    bl rest
    LEAVE

test_radius:
    ENTER
    mov w19, #0
1:  ADR x9, radii
    ldrb w0, [x9, x19]
    bl set_radius
    CKCALL _stream_ready
    eor w0, w0, #1
    CHECK "not ready right after a change", x19
    SETTLE "ready with another radius", x19
    COMPARE_ALL "world with another radius", x19
    bl rest
    add w19, w19, #1
    cmp w19, #6
    b.ne 1b
    ; Changes in quick succession
    mov w19, #0
2:  mov w0, #9
    bl rnd
    add w0, w0, #1
    bl set_radius
    bl crowd
    bl step
    bl random_edit
    add w19, w19, #1
    cmp w19, #200
    b.ne 2b
    mov w0, #4
    bl set_radius
    SETTLE "ready after many changes"
    COMPARE_ALL "world after many changes"
    bl rest
    ; Out of range
    mov w0, #0
    CKCALL _stream_radius
    mov x9, #1
    PUT x9, radius
    SETTLE "ready with radius 0"
    bl rest
    mov w0, #4
    bl set_radius
    LEAVE

; modified() -> w0 chunks in the map that are modified
modified:
    ADR x9, _world_chunks
    mov w10, #NUM_MAP
    mov w0, #0
1:  ldr x11, [x9], #8
3:  cbz x11, 2f
    ldr w12, [x11, #CH_MODIFIED]
    cmp w12, #0
    cinc w0, w0, ne
    ldr x11, [x11, #CH_CHAIN]
    b 3b
2:  subs w10, w10, #1
    b.ne 1b
    ret
.set NUM_MAP, MAP_DIM*MAP_DIM

; async() -> w0 how a save in the background ended, after waiting for it
async:
    ENTER
    CKCALL _stream_save_async
    CKCALL _stream_save_status
    cmp w0, #1
    cset x0, eq
    CHECK "a save in the background is under way", #0
    mov w19, #0
1:  bl step
    CKCALL _stream_save_status
    cmp w0, #1
    b.ne 2f
    mov w0, #100
    bl _usleep
    add w19, w19, #1
    cmp w19, #4000
    b.ne 1b
2:  LEAVE

; modify_one(w0 0..24): marks one of the 5x5 chunks around the centre as modified
modify_one:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w9, #5
    udiv w20, w0, w9
    msub w19, w20, w9, w0
    bl center
    add w0, w0, w19
    add w1, w1, w20
    sub w0, w0, #2
    sub w1, w1, #2
    bl _world_get_chunk
    mov w9, #2
    str w9, [x0, #CH_MODIFIED]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Saves in the background, with edits going on
test_async:
    ENTER
    mov w0, #50000
    mov w1, #-50000
    bl go
    SETTLE "ready before saving in the background"
    mov w19, #0
1:  bl random_edit
    tst w19, #15
    b.ne 2f
    CKCALL _stream_save_async
2:  bl step
    mov w0, #200
    bl rnd
    bl _usleep
    add w19, w19, #1
    cmp w19, #600
    b.ne 1b
    SETTLE "ready while saving"
    COMPARE_ALL "world while saving"
    ; The last of those saves may have come round after the last edit, so nothing need be left. One chunk is, then
2:  CKCALL _stream_save_status
    cmp w0, #1
    b.ne 3f
    bl step
    mov w0, #200
    bl _usleep
    b 2b
3:  mov w0, #12
    bl modify_one
    bl modified
    cmp w0, #0
    cset x0, ne
    CHECK "something is left to save", #0
    bl async
    cmp w0, #0
    cset x0, eq
    CHECK "saved in the background", #0
    bl modified
    cmp w0, #0
    cset x0, eq
    CHECK "nothing is modified then", #0
    mov w0, #0
    mov w1, #0
    bl go
    SETTLE "ready elsewhere"
    bl rest
    mov w0, #50000
    mov w1, #-50000
    bl go
    SETTLE "ready with what was saved in the background"
    COMPARE_ALL "world saved in the background"
    bl rest
    LEAVE

; Saves that fail: nothing may be lost, and everything is saved once it works again
test_failing:
    ENTER
    mov w0, #30000
    mov w1, #-30000
    bl go
    SETTLE "ready before the disk fails"
    CKCALL _stream_flush
    cmp w0, #0
    cset x0, eq
    CHECK "flush", #0
    CSTR x0, "build/t_stream/world/dimensions/minecraft/overworld/region"
    CSTR x1, "build/t_stream/world/away"
    bl _rename
    mov w19, #40
1:  bl random_edit
    subs w19, w19, #1
    b.ne 1b
    SETTLE "ready with a failing disk"
    bl async
    cmn w0, #1
    cset x0, eq
    CHECK "a save in the background reports that it failed", #0
    bl modified
    cmp w0, #0
    cset x0, ne
    CHECK "and the chunks stay modified", #0
    CKCALL _stream_flush
    cmn w0, #1
    cset x0, eq
    CHECK "flush reports that it failed", #0
    COMPARE_ALL "nothing is lost by a failed flush"
    ; Away and back: the chunks wait in memory, and their slots are free for others
    mov w0, #30000
    add w0, w0, #1024
    mov w1, #-30000
    bl go
    SETTLE "ready although nothing can be saved"
    COMPARE_ALL "the other place"
    mov w0, #30000
    mov w1, #-30000
    bl go
    SETTLE "ready with chunks that were waiting"
    COMPARE_ALL "chunks that were waiting"
    mov w0, #30000
    add w0, w0, #1024
    mov w1, #-30000
    bl go
    SETTLE "ready again"
    mov w0, #100
    bl steps
    CKCALL _stream_flush
    cmn w0, #1
    cset x0, eq
    CHECK "flush also tries the waiting chunks", #0
    CSTR x0, "build/t_stream/world/away"
    CSTR x1, "build/t_stream/world/dimensions/minecraft/overworld/region"
    bl _rename
    ; The next try comes by itself
    mov w19, #0
2:  mov w0, #100
    bl steps
    mov w0, #0
    bl census
    mov x20, x0
    mov w0, #0
    bl stat
    cmp w0, w20
    b.eq 3f
    add w19, w19, #1
    cmp w19, #200
    b.ne 2b
3:  mov x9, #200
    cmp x19, x9
    cset x0, lo
    CHECK "waiting chunks are saved later", x19
    bl rest
    mov w0, #30000
    mov w1, #-30000
    bl go
    SETTLE "ready from the disk"
    COMPARE_ALL "edits of the time when saving failed"
    LEAVE

; A damaged save: the chunk is generated again
test_damage:
    ENTER 16
    mov w0, #-20000
    mov w1, #20000
    bl go
    SETTLE "ready before the damage"
    GET x19, nlog
    mov w0, #-20000
    mov w1, #70
    mov w2, #20000
    mov w3, #B_BRICKS
    bl edit
    mov w0, #0
    mov w1, #0
    bl go
    SETTLE "ready away from it"
    bl rest
    ; chunk -1250 1250 lies in region -40 39
    CSTR x0, "build/t_stream/world/dimensions/minecraft/overworld/region/r.-40.39.mca"
    mov x1, sp
    bl _rt_read_file
    CHECK "the region file", #0
    mov x20, x0
    cbz x0, 9f
    ldr x21, [sp]
    add x0, x20, #2, lsl #12
    mov w1, #0xff
    sub x2, x21, #2, lsl #12
    bl _memset
    CSTR x0, "build/t_stream/world/dimensions/minecraft/overworld/region/r.-40.39.mca"
    mov x1, x20
    mov x2, x21
    bl _rt_write_file
    mov x0, x20
    bl _free
    PUT x19, nlog                   ; the edit is lost
    mov w0, #-20000
    mov w1, #20000
    bl go
    SETTLE "ready with a damaged chunk"
    COMPARE_ALL "generated again"
9:  LEAVE

; on_disk(w0 cx, w1 cz) -> 1 if the saved chunk is as expected
on_disk:
    ENTER
    mov w19, w0
    mov w20, w1
    bl expected
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _save_load_chunk
    mov w22, w0
    add x0, x21, #CH_BLOCKS
    ADR x1, want+CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcmp
    cmp w0, #0
    ccmp w22, #1, #0, eq
    cset w22, eq
    mov x0, x21
    bl _chunk_free
    mov w0, w22
    LEAVE

; A world whose folder went away: its chunks cannot be saved. Given up, they must not reach the world opened next.
test_drop:
    ENTER 32
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown before the drop", #0
    bl heap_bytes
    str x0, [sp]
    mov w0, #2
    CKCALL _stream_init
    mov w0, #5000
    mov w1, #5000
    bl go
    SETTLE "ready before the drop"
    CKCALL _save_close                  ; from now on every save fails
    mov w0, #5000
    mov w1, #110
    mov w2, #5000
    mov w3, #B_BRICKS
    bl edit
    CKCALL _stream_shutdown
    cmn w0, #1
    cset x0, eq
    CHECK "a chunk cannot be saved", #0
    CSTR x0, "rm -rf build/t_stream/other"
    bl _system
    CSTR x0, "build/t_stream/other"
    CKCALL _save_init
    CKCALL _stream_drop
    CKCALL _stream_flush
    cmp w0, #0
    cset x0, eq
    CHECK "nothing is left to save", #0
    mov w0, #312
    mov w1, #312
    bl _chunk_new
    mov x19, x0
    CKCALL _save_load_chunk
    cmp w0, #0
    cset x0, eq
    CHECK "the chunk is not in the other world", #0
    mov x0, x19
    bl _chunk_free
    mov w0, #0
    bl census
    cmp x0, #0
    cset x0, eq
    CHECK "nothing is loaded after the drop", #0
    bl heap_bytes
    ldr x9, [sp]
    sub x0, x0, x9
    MOV32 x9, 65536                     ; a chunk has more
    cmp x0, x9
    cset x0, lt
    CHECK "the chunk was freed", #0
    CSTR x0, "build/t_stream/world"
    CKCALL _save_init
    mov w0, #4
    CKCALL _stream_init
    SETTLE "ready after the drop"
    ; The edit was given up, so the log must not have it either
    ADR x9, nlog
    ldr x10, [x9]
    sub x10, x10, #1
    str x10, [x9]
    COMPARE_ALL "the old world after the drop"
    LEAVE

; ---------------------------------------------------------------- areas around guests

; area(w0 slot, w1 cx, w2 cz, w3 radius, w4 what it should return): sets it, twice
area:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, #2
1:  mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    CKCALL _stream_area
    cmp w0, w23
    cset x0, eq
    CHECK "the answer for an area", x19
    subs w24, w24, #1
    b.ne 1b
    cbnz w23, 9f                    ; it keeps what it had
    ADR x9, tg
    mov w10, #12
    umaddl x9, w19, w10, x9
    stp w20, w21, [x9]
    str w22, [x9, #8]
9:  LEAVE
.macro AREA slot, x, z, r, want=0
    mov w0, #\slot
    mov w1, #\x
    mov w2, #\z
    mov w3, #\r
    mov w4, #\want
    bl area
.endm

; guests_right(w0 index): settles, and compares the world around each guest and around the player
guests_right:
    ENTER
    mov w19, w0
    SETTLE "ready with guests", x19
    mov w0, #4
    bl steps
    SETTLE "ready with guests", x19
    ADR x20, tg
    GET x21, ntg
1:  ldp w0, w1, [x20], #8
    ldr w2, [x20], #4
    cbz w2, 2f
    add w2, w2, #1
    bl compare
    cmp x0, #0
    cset x0, eq
    CHECK "world around a guest", x19
2:  subs w21, w21, #1
    b.ne 1b
    COMPARE_ALL "world around the player with guests", x19
    bl rest
    LEAVE
.macro RIGHT idx
    mov w0, #\idx
    bl guests_right
.endm

; area_count() -> x0 chunks that should be loaded from new ground: rings 0 to 2 of anyone, within 63 chunks of 0, 0
area_count:
    ENTER
    mov x21, #0
    mov w19, #-63
1:  mov w20, #-63
2:  mov w0, w20
    mov w1, w19
    bl ring_any
    cmp w0, #2
    cinc x21, x21, ls
    add w20, w20, #1
    cmp w20, #63
    b.le 2b
    add w19, w19, #1
    cmp w19, #63
    b.le 1b
    mov x0, x21
    LEAVE

test_areas:
    ENTER 16
    ; Start from ground that nobody has seen, far from the other tests
    CKCALL _stream_shutdown
    CKCALL _save_close
    CSTR x0, "rm -rf build/t_stream/areas"
    bl _system
    CSTR x0, "build/t_stream/areas"
    CKCALL _save_init
    PUT xzr, nlog
    AREA 0, 1, 1, 5, -1             ; nothing runs
    mov w0, #8
    mov w1, #8
    bl go
    PUT xzr, generated
    mov w0, #4
    bl set_radius
    mov w0, #4
    CKCALL _stream_init
    RIGHT 0
    PUT xzr, refused
    ; A larger radius than the player's, with a gap between them
    AREA 0, 20, -7, 9
    CKCALL _stream_ready
    CHECK "a guest does not make the player wait", #0
    RIGHT 1
    ; Overlapping with both
    AREA 5, 10, 2, 5
    RIGHT 2
    bl area_count
    GET x9, generated
    cmp x0, x9
    cset x0, eq
    CHECK "each chunk generated once", x9
    GET x9, refused
    cmp x9, #0
    cset x0, eq
    CHECK "the generator knows of every area in time", x9
    ; Edits where only the guest is: at the edge of a chunk
    mov w0, #20*16
    mov w1, #70
    mov w2, #-7*16
    mov w3, #B_GLOWSTONE
    bl edit
    mov w0, #20*16 + 15
    mov w1, #64
    mov w2, #-7*16 + 15
    mov w3, #B_AIR
    bl edit
    mov w0, #8                      ; in view: at once, although the guests' chunks change as well
    mov w1, #70
    mov w2, #8
    mov w3, #B_GLOWSTONE
    mov w4, #0
    bl one_edit
    RIGHT 3
    ; He leaves, and comes back to what was changed
    AREA 0, 0, 0, 0
    RIGHT 4
    AREA 0, 21, -6, 9
    RIGHT 5
    AREA 0, 0, 0, 0
    AREA 5, 0, 0, 0
    RIGHT 6
    ; The level's own slot, and none after it
    AREA 8, 0, 0, 9
    AREA 0x10000, 0, 0, 1, -1
    RIGHT 24
    AREA 8, 0, 0, 0
    ; Near and far, sharing slots or not
    AREA 1, 48, 48, 5
    RIGHT 7
    AREA 1, 49, 0, 5
    RIGHT 8
    AREA 1, 0, -49, 5
    AREA 1, -48, -48, 5
    RIGHT 9
    AREA 1, -49, -48, 5
    AREA 2, 0, -5, 6
    AREA 2, -2, -5, 6
    RIGHT 10
    AREA 0, 200, 0, 5
    AREA 3, 5, -5, 6
    AREA 3, -4, -4, 6
    RIGHT 11
    ; A larger radius of the player
    mov w0, #9
    bl set_radius
    bl step
    RIGHT 12
    mov w0, #4
    bl set_radius
    bl step
    AREA 1, -48, -48, 5
    RIGHT 13
.irp i, 0, 1, 2, 3
    AREA \i, 0, 0, 0
.endr
    ; The player walks away from a guest and back: light stays, meshes go
    AREA 7, 1, 0, 5
    RIGHT 14
    mov w19, #0
1:  mov w0, #16*20
    mul w0, w19, w0
    mov w1, #8
    bl go
    mov w0, #20
    bl steps
    add w0, w19, #15
    bl guests_right
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    mov w0, #8
    mov w1, #8
    bl go
    RIGHT 18
    ; Far away: the guest's ground stays
    mov w0, #60*16
    mov w1, #8
    bl go
    bl step
    AREA 7, 1, 0, 5
    RIGHT 19
    mov w0, #8
    mov w1, #8
    bl go
    bl step
    AREA 7, 1, 0, 5
    RIGHT 20

    ; Everything at once: three guests and the player wander, all of them build
    mov w19, #0
2:  ADR x24, tg
    mov w20, #0
3:  mov w0, #6
    bl rnd
    cbnz w0, 4f
    mov w0, #3
    bl rnd
    sub w21, w0, #1
    mov w0, #3
    bl rnd
    sub w22, w0, #1
    mov w9, #12
    umaddl x23, w20, w9, x24
    ldp w9, w10, [x23]
    add w21, w21, w9
    add w22, w22, w10
    mov w0, #7
    bl rnd
    mov w3, w0
    mov w0, w20
    mov w1, w21
    mov w2, w22
    stp w21, w22, [x23]
    str w3, [x23, #8]
    CKCALL _stream_area
    mov w0, #16
    bl rnd
    add w25, w0, w21, lsl #4
    mov w0, #16
    bl rnd
    add w2, w0, w22, lsl #4
    mov w0, w25
    add w1, w19, #40
    and w1, w1, #63
    mov w3, #B_GLOWSTONE
    tst w19, #1
    csel w3, w3, wzr, ne
    bl edit
4:  add w20, w20, #1
    cmp w20, #3
    b.ne 3b
    mov w0, #49
    bl rnd
    sub w21, w0, #24
    mov w0, #49
    bl rnd
    sub w22, w0, #24
    ADR x9, pos
    ldp d0, d1, [x9]
    scvtf d2, w21
    scvtf d3, w22
    fadd d0, d0, d2
    fadd d1, d1, d3
    stp d0, d1, [x9]
    bl random_edit
    tst w19, #7
    b.ne 5f
    bl crowd
5:  bl step
    tst w19, #15
    b.ne 6f
    mov w0, #0
    bl census
6:  mov w0, #1500
    bl rnd
    bl _usleep
    add w19, w19, #1
    cmp w19, #1500
    b.ne 2b
    bl center
    mov w19, w0
    mov w20, w1
.irp i, 7, 1, 2
    AREA \i, 0, 0, 0
.endr
    mov w0, #0
    add w1, w19, #15
    sub w2, w20, #3
    mov w3, #6
    mov w4, #0
    bl area
    mov w0, #1
    sub w1, w19, #12
    sub w2, w20, #13
    mov w3, #4
    mov w4, #0
    bl area
    RIGHT 21
    mov w0, #0
    mov w1, w19
    mov w2, w20
    mov w3, #8
    mov w4, #0
    bl area
    AREA 1, 0, 0, 0
    RIGHT 22

    ; An end while guests are there, in the middle of loading. Nothing of them is left in the next world
    mov w0, #0
    add w1, w19, #30
    mov w2, w20
    mov w3, #9
    mov w4, #0
    bl area
    mov w0, #3
    bl steps
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown with guests", #0
    ADR x0, tg
    mov x1, #9*12
    bl _bzero
    mov w0, #0
    bl census
    cmp x0, #0
    cset x0, eq
    CHECK "nothing is loaded after it", #0
    GET x9, ntold
    cmp x9, #0
    cset x0, eq
    CHECK "the generator was told", #0
    mov w0, #4
    CKCALL _stream_init
    RIGHT 23
    LEAVE

; Areas whose chunks share slots of the map with the player's and with each other. More than one slot in ten has two or more here.
.zerofill __DATA,__bss,shared,4,2           ; chunks behind another one that census has seen
test_shared:
    ENTER 16
    CKCALL _stream_shutdown
    ADR x0, tg
    mov x1, #9*12
    bl _bzero
    CKCALL _save_close
    CSTR x0, "rm -rf build/t_stream/shared"
    bl _system
    CSTR x0, "build/t_stream/shared"
    CKCALL _save_init
    PUT xzr, nlog
    mov w0, #8
    mov w1, #8
    bl go
    mov w0, #4
    bl set_radius
    mov w0, #4
    CKCALL _stream_init
    AREA 0, 64, 0, 5
    AREA 1, 0, -64, 4
    AREA 2, -64, 63, 5
    AREA 3, 130, 1, 3
    ADR x9, shared
    str wzr, [x9]
    RIGHT 30
    ADR x9, shared
    ldr w0, [x9]
    cmp w0, #200
    cset x0, hi
    CHECK "many slots have several chunks", #0
    ; the same block in four chunks of one slot, seen by the player at once
.irp n, 0, 1, 2, 3
    mov w1, #70
    mov w3, #B_GLOWSTONE
.if \n == 0
    mov w0, #64*16 + 15
    mov w2, #0
.elseif \n == 1
    mov w0, #15
    mov w2, #-64*16
.elseif \n == 2
    mov w0, #-64*16 + 15
    mov w2, #63*16
.else
    mov w0, #130*16 + 15
    mov w2, #16
.endif
    bl edit
.endr
    mov w0, #15
    mov w1, #70
    mov w2, #0
    mov w3, #B_GLOWSTONE
    mov w4, #0
    bl one_edit
    RIGHT 31
    ; The player jumps to where a guest is, and further to nobody: his old ground shares every slot with the new one
    mov w0, #64*16 + 8
    mov w1, #8
    bl go
    RIGHT 32
    mov w0, #8
    mov w1, #64*16 + 8
    bl go
    RIGHT 33
    mov w0, #8
    mov w1, #8
    bl go
    ; Everything at once: guests jump by 64 chunks or walk, everybody builds
    mov w19, #0
2:  ADR x24, tg
    mov w20, #0
3:  mov w0, #24
    bl rnd
    cbnz w0, 4f
    mov w0, #5
    bl rnd
    sub w21, w0, #2
    lsl w21, w21, #6
    mov w0, #5
    bl rnd
    add w21, w21, w0
    mov w0, #5
    bl rnd
    sub w22, w0, #2
    lsl w22, w22, #6
    mov w0, #7
    bl rnd
    mov w3, w0
    mov w9, #12
    umaddl x23, w20, w9, x24
    stp w21, w22, [x23]
    str w3, [x23, #8]
    mov w0, w20
    mov w1, w21
    mov w2, w22
    CKCALL _stream_area
    cmp w0, #0
    cset x0, eq
    CHECK "no area has to wait", x19
4:  mov w9, #12
    umaddl x23, w20, w9, x24
    ldp w21, w22, [x23]
    mov w0, #16
    bl rnd
    add w25, w0, w21, lsl #4
    mov w0, #16
    bl rnd
    add w2, w0, w22, lsl #4
    mov w0, w25
    add w1, w19, #40
    and w1, w1, #63
    mov w3, #B_GLOWSTONE
    tst w19, #1
    csel w3, w3, wzr, ne
    bl edit
    add w20, w20, #1
    cmp w20, #4
    b.ne 3b
    bl random_edit
    bl step
    and w9, w19, #15
    cbnz w9, 6f
    mov w0, #0
    bl census
    bl _stream_save_async
6:  mov w0, #1500
    bl rnd
    bl _usleep
    add w19, w19, #1
    cmp w19, #1000
    b.ne 2b
    RIGHT 34
    ; All on disk after a flush, whichever place in its slot a chunk has
    CKCALL _stream_flush
    cmp w0, #0
    cset x0, eq
    CHECK "a flush with several chunks in a slot", #0
    bl modified
    cmp w0, #0
    cset x0, eq
    CHECK "leaves none behind", #0
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown with several chunks in a slot", #0
    mov w0, #0
    bl census
    cmp x0, #0
    cset x0, eq
    CHECK "nothing is loaded after that", #0
    ; Everything comes back from disk
    mov w0, #4
    CKCALL _stream_init
    ADR x20, tg
    mov w19, #0
7:  ldp w1, w2, [x20], #8
    ldr w3, [x20], #4
    mov w0, w19
    CKCALL _stream_area
    add w19, w19, #1
    cmp w19, #4
    b.ne 7b
    RIGHT 35
    CKCALL _stream_shutdown
    ADR x0, tg
    mov x1, #9*12
    bl _bzero
    ADR x9, _stream_fill_fn
    str xzr, [x9]
    mov w0, #4
    CKCALL _stream_init
    RIGHT 36
    LEAVE

; spot(w0 index) -> w1, w2 a chunk for area \index of many, w3 its radius: eight in a row, 64 apart, so that they share slots
spot:
    and w1, w0, #7
    sub w1, w1, #4
    lsl w1, w1, #6
    lsr w2, w0, #3
    sub w2, w2, #4
    lsl w2, w2, #5
    add w2, w2, #20
    and w3, w0, #1
    add w3, w3, #1
    ret

; at_rest(w0 areas): prints what an update costs now
at_rest:
    ENTER
    mov w19, w0
    mov w0, #200
    bl steps
    mov w20, #0
1:  bl _rt_time_ns
    mov x21, x0
    ADR x9, pos
    ldp d0, d1, [x9]
    bl _stream_update
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #1000
    b.ne 1b
    mov w0, #0
    bl stat
    stp x19, x0, [sp, #-16]!
    CSTR x0, "  %ld areas: %ld chunks"
    bl _printf
    add sp, sp, #16
    mov w0, #1000
    CSTR x1, ", update at rest median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    LEAVE

; Far more areas than there are guests: the list grows, each has its ground, and it goes with the area
test_many:
    ENTER 16
    CKCALL _stream_shutdown
    ADR x0, tg
    mov x1, #MANY*12
    bl _bzero
    CKCALL _save_close
    CSTR x0, "rm -rf build/t_stream/many"
    bl _system
    CSTR x0, "build/t_stream/many"
    CKCALL _save_init
    PUT xzr, nlog
    mov w0, #8
    mov w1, #8
    bl go
    mov w0, #4
    bl set_radius
    mov w0, #4
    CKCALL _stream_init
    mov w9, #MANY
    PUT x9, ntg
    mov w0, #0
    bl at_rest
    ; the last slot first, which makes room for all others
    AREA 15, 200, 200, 1
    AREA 15, 0, 0, 0
    mov w19, #MANY
1:  sub w19, w19, #1
    mov w0, w19
    bl spot
    mov w4, #0
    bl area
    cbnz w19, 1b
    RIGHT 40
    mov w0, #MANY
    bl at_rest
    ; every third goes, every third moves by one chunk
    mov w19, #0
2:  mov w0, w19
    bl spot
    mov w9, #3
    udiv w10, w19, w9
    msub w10, w10, w9, w19
    cmp w10, #1
    csel w3, wzr, w3, eq
    cinc w1, w1, hi
    mov w0, w19
    mov w4, #0
    bl area
    add w19, w19, #1
    cmp w19, #MANY
    b.ne 2b
    RIGHT 41
    ; and all others, but for one
    mov w19, #0
3:  mov w0, w19
    bl spot
    cmp w19, #33                    ; behind the first 32, in the grown part
    csel w3, w3, wzr, eq
    mov w0, w19
    mov w4, #0
    bl area
    add w19, w19, #1
    cmp w19, #MANY
    b.ne 3b
    RIGHT 42
    ; The ends of the numbers
    mov w0, #0x10000
    mov w1, #1
    mov w2, #1
    mov w3, #1
    CKCALL _stream_area
    cmn w0, #1
    cset x0, eq
    CHECK "no slot after the last", #0
    mov w0, #0xFFFF
    mov w1, #0
    mov w2, #0
    mov w3, #0
    CKCALL _stream_area
    cmp w0, #0
    cset x0, eq
    CHECK "nothing to take away there", #0
    mov w0, #0xFFFF
    mov w1, #64
    mov w2, #-300
    mov w3, #1
    CKCALL _stream_area
    cmp w0, #0
    cset x0, eq
    CHECK "the last slot", #0
    mov w0, #100
    bl steps
    mov w0, #64
    mov w1, #-300
    CKCALL _stream_lit
    cmp w0, #1
    cset x0, eq
    CHECK "and what it holds is there", #0
    mov w0, #64
    mov w1, #-300
    bl _world_get_chunk
    cmp x0, #0
    cset x0, ne
    CHECK "and in the map", #0
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown with many areas", #0
    ADR x0, tg
    mov x1, #MANY*12
    bl _bzero
    mov w9, #9
    PUT x9, ntg
    mov w0, #0
    bl census
    cmp x0, #0
    cset x0, eq
    CHECK "nothing is loaded after it", #0
    ADR x9, _stream_fill_fn
    str xzr, [x9]
    mov w0, #4
    CKCALL _stream_init
    RIGHT 43
    LEAVE

; A thousand areas in a level without the player where nothing is saved: each place is asked for once, whoever comes first, and then it is quiet.
; No chunks, so the times are those of the lists alone
.set THOUSAND, 1000
.zerofill __DATA,__bss,asked,8,3
test_none:
    ENTER 16
    CKCALL _stream_shutdown
    CKCALL _save_close
    CSTR x0, "rm -rf build/t_stream/none"
    bl _system
    CSTR x0, "build/t_stream/none"
    CKCALL _save_init
    ADR x9, _dim_player
    mov w10, #1
    str w10, [x9]                   ; he is in the Nether, the overworld is in place
    CKCALL _stream_begin
    ADR x9, _stream_load_jobs
    str wzr, [x9]
    mov w0, #0
    bl place
    bl pumps
    ADR x9, _stream_load_jobs
    ldr w9, [x9]
    PUT x9, asked
    cmp w9, #20
    cset x0, hi
    CHECK "one area asks for its chunks", #0
    mov w19, #1
1:  mov w0, w19
    bl place
    add w19, w19, #1
    cmp w19, #64
    b.eq 2f
    cmp w19, #THOUSAND
    b.ne 1b
2:  bl pumps
    ADR x9, _stream_load_jobs
    ldr w9, [x9]
    GET x10, asked
    mul w10, w10, w19
    cmp w9, w10
    cset x0, eq
    CHECK "each area asks for its chunks once", x19
    mov w0, w19
    bl pump_times
    cmp w19, #THOUSAND
    b.ne 1b
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown with a thousand", #0
    ADR x9, _dim_player
    str wzr, [x9]
    mov w0, #4
    CKCALL _stream_init
    RIGHT 44
    LEAVE

; place(w0 index): one of the thousand, in a square, 40 chunks apart, with the radius of a portal's ticket
place:
    and w1, w0, #31
    lsr w2, w0, #5
    mov w9, #40
    mov w10, #-640
    madd w1, w1, w9, w10
    madd w2, w2, w9, w10
    mov w3, #3
    b _stream_area

; pumps(): until nothing has been under way for a while
pumps:
    ENTER
    mov w20, #0
1:  CKCALL _stream_pump
    mov w0, #20
    bl _usleep
    mov w0, #1
    bl stat
    add w20, w20, #1
    cmp w0, #0
    csel w20, w20, wzr, eq
    cmp w20, #400                   ; a thousand areas have their turn in 125
    b.ne 1b
    LEAVE

; pump_times(w0 areas)
pump_times:
    ENTER
    mov w19, w0
    mov x0, #0
    bl _fflush
    mov w20, #0
1:  bl _rt_time_ns
    mov x21, x0
    bl _stream_pump
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #1000
    b.ne 1b
    str x19, [sp, #-16]!
    CSTR x0, "  %ld areas without chunks"
    bl _printf
    add sp, sp, #16
    mov w0, #1000
    CSTR x1, ", update at rest median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    mov w20, #0                     ; one of them comes and goes
2:  bl _rt_time_ns
    mov x21, x0
    mov w0, #7
    bl place
    tst w20, #1
    b.ne 3f
    mov w0, #7
    mov w3, #0
    bl _stream_area
3:  bl _stream_pump
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #100
    b.ne 2b
    CSTR x0, "      one changes"
    bl _printf
    mov w0, #100
    CSTR x1, ": median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    bl pumps
    ADR x9, _stream_load_jobs
    ldr w9, [x9]
    GET x10, asked
    mul w11, w10, w19
    mov w12, #52                    ; 50 times back, and what was under way each time
    madd w12, w12, w10, w11
    cmp w9, w12
    ccmp w9, w11, #0, ls
    cset x0, hi
    CHECK "a change asks for the chunks of that area alone", x19
    ADR x9, _stream_load_jobs
    GET x10, asked
    mul w10, w10, w19
    str w10, [x9]
    LEAVE

; What an update costs at rest: T_COST=1
test_area_times:
    ENTER 16
    mov w0, #12
    bl set_radius
    SETTLE "ready to measure"
    mov w0, #200
    bl steps
    mov w19, #0
1:  cbz w19, 2f                     ; guests of radius 10 in a row, that share little
    bl center
    mov w9, #18
    sub w10, w19, #2
    madd w9, w10, w9, w0
    add w2, w1, #24
    mov w1, w9
    sub w0, w19, #1
    mov w3, #10
    mov w4, #0
    bl area
    SETTLE "ready to measure"
    mov w0, #400
    bl steps
2:  mov w20, #0
3:  bl _rt_time_ns
    mov x21, x0
    ADR x9, pos
    ldp d0, d1, [x9]
    bl _stream_update
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #1000
    b.ne 3b
    mov w0, #0
    bl stat
    stp x19, x0, [sp, #-16]!
    CSTR x0, "  %ld guests: %ld chunks"
    bl _printf
    add sp, sp, #16
    mov w0, #1000
    CSTR x1, ", update at rest median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    GET x9, onlyrest
    cbnz x9, 9f
    add w19, w19, #1
    cmp w19, #4
    b.ne 1b
.irp i, 0, 1, 2
    AREA \i, 0, 0, 0
.endr
9:  mov w0, #4
    bl set_radius
    LEAVE

; take(w0 ns): how long an update puts finished chunks into the map; 0 is one of them, so that others wait. -> w0 as it was
take:
    ADR x9, _stream_take
    mov w10, w0
    ldr w0, [x9]
    str w10, [x9]
    ret

; there(w0 steps) -> w0 chunks in the map up to so many steps from the player's
there:
    ENTER
    mov w19, w0
    bl center
    mov w20, w0
    mov w21, w1
    mov w24, #0
    neg w22, w19
1:  neg w23, w19
2:  add w0, w20, w22
    add w1, w21, w23
    bl _world_get_chunk
    cmp x0, #0
    cinc w24, w24, ne
    add w23, w23, #1
    cmp w23, w19
    b.le 2b
    add w22, w22, #1
    cmp w22, w19
    b.le 1b
    mov w0, w24
    LEAVE

; coming(w0 steps) -> w0 chunks that are being loaded, or loaded and waiting, up to so many steps from the player's
coming:
    ENTER
    mov w19, w0
    bl center
    mov w20, w0
    mov w21, w1
    mov w24, #0
    neg w22, w19
1:  neg w23, w19
2:  add w0, w20, w22
    add w1, w21, w23
    CKCALL _stream_where
    cmp w0, #1
    cinc w24, w24, eq
    add w23, w23, #1
    cmp w23, w19
    b.le 2b
    add w22, w22, #1
    cmp w22, w19
    b.le 1b
    mov w0, w24
    LEAVE

; Finished chunks wait for a later update when there is no time. Those next to the player never do
test_put_off:
    ENTER 16
    mov w0, #5
    bl set_radius
    SETTLE "ready before chunks are put off"
    bl rest
    mov w0, #0
    bl take
    str w0, [sp]
    mov w19, #0
    mov w26, #0                     ; block z apart: another try in a new place
1:  mov w9, #5000
    mul w0, w19, w9
    mov w9, #12000
    add w0, w0, w9
    mov w1, #-9000
    sub w1, w1, w26
    bl go
    bl step                         ; starts the first ones, for 1 ms: on a busy machine that may be very few
    mov w0, #0x20000                ; a chunk takes 1 ms at most, and there are several workers: all are finished
    bl _usleep
    mov w0, #2
    bl coming
    mov w20, w0
    mov w9, #8*600
    cmp w20, #10
    ccmp w26, w9, #2, lo
    b.hs 3f
    SETTLE "ready before another try"
    add w26, w26, #600
    b 1b
3:  mov w0, #8
    bl coming
    sub w25, w0, w20
    cmp w20, #10
    cset x0, hs
    CHECK "near ones have been loaded", x20
    mov w0, #8
    bl there
    cmp w0, #0
    cset x0, eq
    CHECK "nothing is there yet", x19
    bl step
    mov w0, #2
    bl there
    cmp w0, w20
    cset x0, eq
    CHECK "all that are near are there at once", x0
    mov w0, #8
    bl there
    sub w22, w0, w20
    cmp w25, #0                     ; the first update may have asked for near ones only
    cset w9, ne
    cmp w22, w9
    cset x0, eq
    CHECK "and one of the others", x22
    mov w23, #0                     ; then the rest of the near ones, and one with each update, though all are finished
2:  mov w0, #0x8000
    bl _usleep
    bl step
    mov w0, #2
    bl there
    mov w21, w0
    mov w0, #8
    bl there
    sub w0, w0, w21
    add w9, w22, #1
    mov w22, w0
    cmp w0, w9
    cset x0, eq
    CHECK "one with each update", x22
    add w23, w23, #1
    cmp w23, #6
    b.ne 2b
    cmp w21, #25
    cset x0, eq
    CHECK "none that is near is missing", x21
    mov w0, #0x20000
    bl _usleep
    mov w0, #8
    bl coming
    mov w24, w0
    cmp w0, #20
    cset x0, hs
    CHECK "many wait", x24
    cmp w19, #1
    b.eq 5f
    b.hi 6f
    CKCALL _stream_settle           ; who waits for all jobs gets them all
    mov w0, #1
    bl stat
    cmp w0, #0
    cset x0, eq
    CHECK "none waits after settling", x19
    mov w0, #8
    bl there
    add w9, w21, w22
    add w9, w9, w24
    cmp w0, w9
    cset x0, eq
    CHECK "and they are there", x0
    b 7f
5:  mov w0, #12000                  ; the same slots, 1024 blocks away
    mov w9, #5000+1024
    add w0, w0, w9
    mov w1, #-9000
    sub w1, w1, w26
    bl go
    add w25, w21, w22
    add w25, w25, w24               ; as many were asked for in the last place
    mov w23, #8                     ; one is taken with each update: too few to make room for them
8:  bl step
    mov w0, #0x8000
    bl _usleep
    mov w0, #8
    bl there
    mov w22, w0
    mov w0, #8
    bl coming
    add w22, w22, w0
    add w9, w22, #4
    cmp w9, w25
    b.hs 9f
    subs w23, w23, #1
    b.ne 8b
9:  cmp w9, w25
    cset x0, hs
    CHECK "those of another place do not hold up the slots", x22
    b 7f
6:  CKCALL _stream_flush
    cmp w0, #0
    cset x0, eq
    CHECK "saving while chunks wait", x19
7:  SETTLE "ready with one chunk an update", x19
    COMPARE_ALL "world with one chunk an update", x19
    bl rest
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    ldr w0, [sp]
    bl take
    mov w0, #4
    bl set_radius
    SETTLE "ready with the old radius"
    bl rest
    LEAVE

; Ends in the right and in the wrong order, and counts the memory
test_shutdown:
    ENTER 16
    CKCALL _stream_shutdown
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown", #0
    mov w0, #0
    bl census
    cmp x0, #0
    cset x0, eq
    CHECK "nothing is loaded", #0
    mov w0, #0
    bl stat
    cmp w0, #0
    cset x0, eq
    CHECK "nothing in the stats", #0
    CKCALL _stream_ready
    eor w0, w0, #1
    CHECK "not ready", #0
    GPU_CLEAN #0
    bl heap_bytes
    str x0, [sp]
    ; Again, with an edit that only the shutdown can save, in the middle of loading
    mov w19, #0
1:  mov w0, #4
    CKCALL _stream_init
    mov w0, #5000
    mov w1, #5000
    bl go
    SETTLE "ready after a second start", x19
    COMPARE_ALL "world after a second start", x19
    mov w0, #5000
    add w1, w19, #100
    mov w2, #5000
    mov w3, #B_BRICKS
    bl edit
    mov w0, #5100
    mov w1, #5000
    bl go
    bl step
    mov w20, #0
    cmp w19, #1
    b.ne 3f
    mov w0, #0                      ; the second time finished chunks still wait for their turn
    bl take
    mov w20, w0
    mov w0, #0x20000
    bl _usleep
    bl step
3:  cmp w19, #2
    b.ne 2f
    bl _jobs_shutdown               ; too early
2:  CKCALL _stream_shutdown
    cbz w20, 4f
    str w0, [sp, #8]
    mov w0, w20
    bl take
    ldr w0, [sp, #8]
4:
    cmp w0, #0
    cset x0, eq
    CHECK "shutdown while loading", x19
    mov w0, #312
    mov w1, #312
    bl on_disk
    CHECK "the last edit is on disk", x19
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    GPU_CLEAN #1
    ; The third time left job records behind, no chunks. A chunk has 198208 bytes.
    bl heap_bytes
    ldr x9, [sp]
    subs x0, x0, x9
    csel x0, x0, xzr, pl
    MOV32 x9, 150000
    cmp x0, x9
    cset x0, lo
    CHECK "no chunk leaked", #0
    LEAVE

; less(u64*, u64*) for qsort
less:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; percentiles(w0 count of `times`, x1 format): median, 99th percentile and maximum in us
percentiles:
    ENTER 32
    mov w19, w0
    mov x20, x1
    ADR x0, times
    uxtw x1, w19
    mov x2, #8
    ADR x3, less
    bl _qsort
    ADR x9, times
    lsr w10, w19, #1
    ldr d0, [x9, x10, lsl #3]
    mov w11, #99
    mul w10, w19, w11
    mov w11, #100
    udiv w10, w10, w11
    ldr d1, [x9, x10, lsl #3]
    sub w10, w19, #1
    ldr d2, [x9, x10, lsl #3]
    mov x9, #1000
    scvtf d3, x9
    ucvtf d0, d0
    ucvtf d1, d1
    ucvtf d2, d2
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x20
    bl _printf
    LEAVE

; say_times(cstr what, x1 ns): time to ready and update times since clear_times
say_times:
    ENTER 48
    mov x9, #1000
    scvtf d3, x9
    fmul d4, d3, d3
    ucvtf d0, x1
    fdiv d0, d0, d4
    GET x9, t_num
    GET x10, t_sum
    GET x11, t_max
    ucvtf d1, x10
    ucvtf d2, x9
    fdiv d1, d1, d2
    fdiv d1, d1, d3
    ucvtf d2, x11
    fdiv d2, d2, d3
    stp x0, x9, [sp]
    str d0, [sp, #16]
    stp d1, d2, [sp, #24]
    CSTR x0, "  %-34s %5ld updates, %7.0f ms, update %5.0f us on average, %5.0f at most\n"
    bl _printf
    LEAVE

; Updates every 16.7 ms as in the game. Prints times, checks little.
test_times:
    ENTER 16
    mov w0, #0
    CKCALL _stream_init
    mov w19, #12
1:  mov w0, w19
    bl set_radius
    mov w0, #0
    mov w1, #0
    bl go
    bl clear_times
    MOV32 w0, 15000
    bl settle
    CHECK "ready at 60 Hz", x19
    mov x1, x0
    CSTR x0, "from nothing"
    CSTR x9, "radius 24 from radius 12"
    cmp w19, #24
    csel x0, x9, x0, eq
    bl say_times
    ; All chunks change places
    mov w0, #20000
    mov w1, #1024
    bl go
    bl clear_times
    MOV32 w0, 15000
    bl settle
    CHECK "ready after a jump", x19
    mov x1, x0
    CSTR x0, "after a jump"
    bl say_times
    ; Flying at 40 blocks per second
    bl clear_times
    mov w20, #180
2:  ADR x9, pos
    ldr d0, [x9]
    fmov d1, #0.625
    fadd d0, d0, d1
    str d0, [x9]
    bl step
    MOV32 w0, 15000
    bl _usleep
    subs w20, w20, #1
    b.ne 2b
    ; The newest row takes a few updates: load, light, mesh
    mov w20, #0
9:  add w20, w20, #1
    bl step
    MOV32 w0, 15000
    bl _usleep
    CKCALL _stream_ready
    cbnz w0, 8f
    cmp w20, #100
    b.ne 9b
8:  cmp w20, #10
    cset x0, lo
    CHECK "keeps up with a fast player", x20
    MOV32 x1, 180*16667
    mov x9, #1000
    mul x1, x1, x9
    CSTR x0, "flying"
    bl say_times

    mov w20, #0
3:  bl _rt_time_ns
    mov x21, x0
    bl step
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #500
    b.ne 3b
    mov w0, w20
    CSTR x1, "  update at rest                     median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles

    mov w20, #0
4:  mov w9, #3
    mul w9, w9, w20
    ucvtf s1, w9
    movi d0, #0
    mov w9, #100
    scvtf d2, w9
    bl look
    bl _rt_time_ns
    mov x21, x0
    ADR x0, frame
    ADR x1, planes
    bl _stream_draws
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #500
    b.ne 4b
    mov w0, w20
    CSTR x1, "  _stream_draws                      median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    mov w0, #2
    bl stat
    mov w9, w0
    str x9, [sp]
    CSTR x0, "  %ld sections in the last list\n"
    bl _printf

    ; From the edit to the end of the update that shows it
    mov w20, #0
5:  bl _rt_time_ns
    mov x21, x0
    ADR x9, pos
    ldp d0, d1, [x9]
    fcvtms w0, d0
    fcvtms w2, d1
    add w0, w0, w20
    add w2, w2, w19                 ; not where the other radius did it
    mov w1, #64
    mov w3, #B_GLOWSTONE
    bl edit
6:  bl step
    CKCALL _stream_ready
    cbnz w0, 7f
    mov w0, #20
    bl _usleep
    b 6b
7:  bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    cmp w20, #64
    b.ne 5b
    mov w0, w20
    CSTR x1, "  a glowstone, edit to screen        median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    mov w20, #0                     ; the same edits saved in the background: the longest update
8:  mov w0, w20
    bl modify_one
    add w20, w20, #1
    cmp w20, #25
    b.ne 8b
    CKCALL _stream_save_async
    mov w20, #0
9:  bl _rt_time_ns
    mov x21, x0
    bl step
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9, x20, lsl #3]
    add w20, w20, #1
    mov w0, #2000
    bl _usleep
    CKCALL _stream_save_status
    cmp w0, #1
    b.eq 9b
    mov w0, w20
    CSTR x1, "  25 chunks saved in the background, update median %6.1f us, 99%% %6.1f, max %6.1f\n"
    bl percentiles
    mov w20, #0
8:  mov w0, w20
    bl modify_one
    add w20, w20, #1
    cmp w20, #25
    b.ne 8b
    bl _rt_time_ns
    mov x21, x0
    CKCALL _stream_flush
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, times
    str x0, [x9]
    mov w0, #1
    CSTR x1, "  flush of 25 chunks                 %8.1f us\n"
    bl percentiles
    add w19, w19, #12
    cmp w19, #24
    b.le 1b
    CKCALL _stream_shutdown
    LEAVE

.globl _main
.p2align 2
_main:
    ENTER 16
    bl _o_init
    mov w0, #WATCHDOG
    bl _alarm
    ; A new seed each run. T_SEED=n repeats the choices of a run, T_QUICK=1 leaves out the timings.
    CSTR x0, "T_SEED"
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #0
    bl _strtoull
    b 2f
1:  bl _rt_time_ns
2:  orr x0, x0, #1
    PUT x0, seed
    str x0, [sp]
    CSTR x0, "  T_SEED=%lu\n"
    bl _printf
    CSTR x0, "T_TAKE"                       ; T_TAKE=0: one finished chunk with each update, in all tests
    bl _getenv
    cbz x0, 4f
    bl _atoi
    bl take
4:  CSTR x0, "rm -rf build/t_stream/world"
    bl _system
    CSTR x0, "build/t_stream/world"
    bl _save_init
    bl _jm_init
    mov x0, #0
    mov w1, #64
    mov w2, #64
    bl _gfx_init
    cmp w0, #0
    cset x0, eq
    CHECK "gfx", #0
    ADR x0, atlas
    mov w1, #81
    bl _gfx_set_atlas
    bl gpu_bytes
    PUT x0, gpu

    CKCALL _stream_ready
    eor w0, w0, #1
    CHECK "not ready before the start", #0
    mov w0, #4
    PUT x0, radius
    CKCALL _stream_init
    mov x9, #1
    PUT x9, slow
    SETTLE "ready"
    COMPARE_ALL "first world"
    bl rest
    CSTR x0, "T_REST"                       ; T_REST=1: only what an update costs at rest, without guests
    bl _getenv
    cbz x0, 6f
    mov x9, #1
    PUT x9, onlyrest
    bl test_area_times
    CKCALL _stream_shutdown
    b 3f
6:  CSTR x0, "T_GUESTS"                     ; T_GUESTS=1: only the areas around guests
    bl _getenv
    cbz x0, 7f
    SETTLE "ready"
    bl test_areas
    bl test_shared
    bl test_many
    bl test_none
    bl test_area_times
    CKCALL _stream_shutdown
    b 3f
7:  SAY " corners\n"
    bl test_corners
    SAY " draws\n"
    bl test_draws
    SAY " shafts\n"
    bl test_shafts
    SAY " bursts\n"
    bl test_bursts
    SAY " storm\n"
    bl test_storm
    SAY " walk\n"
    bl test_walk
    SAY " elsewhere\n"
    bl test_elsewhere
    SAY " radius\n"
    bl test_radius
    SAY " saving in the background\n"
    bl test_async
    SAY " failing disk\n"
    bl test_failing
    SAY " damage\n"
    bl test_damage
    SAY " chunks put off\n"
    bl test_put_off
    SAY " shutdown\n"
    bl test_drop
    bl test_shutdown
    PUT xzr, slow
    CSTR x0, "T_QUICK"
    bl _getenv
    cbnz x0, 3f
    SAY " times\n"
    bl test_times
3:  bl _jobs_shutdown
    CSTR x0, "stream"
    bl _t_done
    LEAVE
