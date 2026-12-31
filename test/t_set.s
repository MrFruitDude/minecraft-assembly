; A whole save as one set (saveset.s, rt.s): two levels with a player who carries things between them while it is saved, killed at any moment.
; test/set_kill.py runs it. Without graphics: test/setjobs.sh leaves the buffers of the meshes out. The world is SETDIR, from the folder with build/pack.
; SETMODE 1: makes the world: four chests in each level and 200 diamonds and 64 blocks of gold with the player. 2: opens it, moves some of them every
; frame between player, chests, ground and wall, and goes to the other level now and then, while it is saved again and again; SETSETS whole
; saves, then it closes. 3: opens it and says what is there, and closes without saving.
; SETMOVES: after so many moves it closes, however many saves that were.
; SETKILL: microseconds until it dies. SETKIND, SETSTEP: it dies at the n-th step of that kind: SS_* of rt.s, 6 a write after the moment.
.include "test.inc"
.include "parity.inc"
.include "portal.inc"
.set SEEN, 3
.set CHESTS, 4
.set WALL, 16
.set KINDS, 7
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,has,64,3             ; u32: diamonds of the player, in chests of each level, on the ground of each; gold of the player, in each wall
.zerofill __DATA,__bss,rng,8,3
.zerofill __DATA,__bss,seq,4,2
.zerofill __DATA,__bss,found,8,3
.zerofill __DATA,__bss,steps,KINDS*4,2
.zerofill __DATA,__bss,at_kind,8,2          ; and at which
.zerofill __DATA,__bss,ids,16,2             ; diamond, gold_block, the block's state, chest's state
.zerofill __DATA,__bss,dirt,4,2
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
; the buffers of the meshes
FN _gfx_mesh_upload
    cbnz w1, 1f
    mov x0, #0
    ret
1:  mov x0, #16
    b _malloc
FN _gfx_mesh_free
    b _free
num:                                        ; (x0 name) -> w0 the number in the environment, or 0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _getenv
    cbz x0, 1f
    bl _atoi
1:  ldp x29, x30, [sp], #16
    ret
random:                                     ; (w0 n) -> w0 0..n-1
    ADR x9, rng
    ldr x10, [x9]
    MOV64 x11, 6364136223846793005
    MOV64 x12, 1442695040888963407
    madd x10, x10, x11, x12
    str x10, [x9]
    lsr x10, x10, #33
    udiv w11, w10, w0
    msub w0, w11, w0, w10
    ret
step:                                       ; (w0 kind), on any thread
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cmp w0, #1
    b.ne 1f
    ADR x9, _set_hold
    ldr w9, [x9]
    cmp w9, #2
    mov w10, #6
    csel w0, w10, w0, eq
1:  ADR x9, steps
    add x9, x9, x0, lsl #2
    mov w10, #1
    ldaddal w10, w10, [x9]
    add w10, w10, #1
    ADR x9, at_kind
    ldp w11, w12, [x9]
    cmp w11, w0
    ccmp w12, w10, #0, eq
    b.ne 2f
    stp x0, x10, [sp, #-16]!
    mov w0, #1
    CSTR x1, "died kind %lld step %lld\n"
    bl _dprintf
    bl _getpid
    mov w1, #9
    bl _kill
    mov w0, #1000
1:  bl _usleep
    b 1b
2:  ldp x29, x30, [sp], #32
    ret
frames:                                     ; (w0 how many): steps of the main loop
    ENTER
    mov w19, w0
1:  ADR x9, pl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    bl _stream_update
    CKCALL _dim_pump
    ADR x0, _lvl_main
    ADR x1, pl
    bl _ew_tick
    mov w0, #500
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    LEAVE
ready_in:                                   ; (w0 dim) -> _stream_ready there
    ENTER
    bl _dim_enter
    mov w19, w0
    bl _stream_ready
    mov w20, w0
    mov w0, w19
    bl _dim_enter
    mov w0, w20
    LEAVE
seen:                                       ; until both levels are at rest
    ENTER
    mov w19, #20000
1:  mov w0, #1
    bl frames
    mov w0, #0
    bl ready_in
    mov w20, w0
    mov w0, #1
    bl ready_in
    tst w0, w20
    b.ne 2f
    subs w19, w19, #1
    b.ne 1b
    mov w0, #0
    CHECK "both levels come to rest", #0
2:  mov w0, #150                            ; and their entities
    bl frames
    LEAVE
; chest_at(w0 n) -> w1 x, w2 y, w3 z
chest_at:
    lsl w1, w0, #4
    sub w1, w1, #29
    mov w2, #200
    mov w3, #3
    ret
; chest(w0 n) of the level in place -> x0 BE*
chest:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl chest_at
    ADR x0, _lvl_main
    bl _lvl_be
    ldp x29, x30, [sp], #16
    ret
; wall(w0 n) -> w0 x, w1 y, w2 z
wall_at:
    lsl w0, w0, #2
    sub w0, w0, #30
    mov w1, #205
    mov w2, #7
    ret
thing:                                      ; (EN*, x1 u32 *sum): diamonds on the ground
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    ADR x9, ids
    ldr w9, [x9]
    ldp w10, w11, [x0, #EN_STACK]
    cmp w10, w9
    b.ne 1f
    ADR x9, found
    str x0, [x9]
    ldr w10, [x1]
    add w10, w10, w11
    str w10, [x1]
1:  ret
; count(): has is what is there now
count:
    ENTER
    ADR x19, has
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    ADR x20, ids
    ADR x0, _sv_inv
    ldr w1, [x20]
    bl _inv_count
    str w0, [x19]
    ADR x0, _sv_inv
    ldr w1, [x20, #4]
    bl _inv_count
    str w0, [x19, #20]
    ADR x9, _dim_place
    ldr w24, [x9]
    mov w21, #0
1:  mov w0, w21
    bl _dim_enter
    mov w22, #0
2:  mov w0, w22
    bl chest
    cbz x0, 3f
    ldr w10, [x0, #BE_NITEMS]
    add x11, x0, #BE_ITEMS
    ldr w12, [x20]
    mov w13, #0
21: cbz w10, 22f
    ldp w14, w15, [x11], #SK_SIZE
    cmp w14, w12
    csel w15, w15, wzr, eq
    add w13, w13, w15
    sub w10, w10, #1
    b 21b
22: add x9, x19, #4
    ldr w10, [x9, x21, lsl #2]
    add w10, w10, w13
    str w10, [x9, x21, lsl #2]
3:  add w22, w22, #1
    cmp w22, #CHESTS
    b.ne 2b
    ADR x0, _lvl_main
    ADR x1, thing
    add x2, x19, #12
    add x2, x2, x21, lsl #2
    bl _ent_each
    mov w22, #0
4:  mov w0, w22
    bl wall_at
    bl _world_get_block
    ldr w9, [x20, #8]
    cmp w0, w9
    add x9, x19, #24
    ldr w10, [x9, x21, lsl #2]
    cinc w10, w10, eq
    str w10, [x9, x21, lsl #2]
    add w22, w22, #1
    cmp w22, #WALL
    b.ne 4b
    add w21, w21, #1
    cmp w21, #2
    b.ne 1b
    mov w0, w24
    bl _dim_enter
    LEAVE
; say(x0 word)
say:
    ENTER 80
    str x0, [sp]
    bl count
    ADR x9, pl                              ; which moment it is, from where he stands
    ldr d0, [x9, #PL_POS]
    fmov d1, #4.5
    fsub d0, d0, d1
    mov x10, #1024
    scvtf d1, x10
    fmul d0, d0, d1
    fcvtns x10, d0
    ADR x9, _dim_player
    ldr w11, [x9]
    stp x10, x11, [sp, #8]
    ADR x9, has
    mov w10, #0
    add x11, sp, #24
1:  ldr w12, [x9], #4
    str x12, [x11], #8
    add w10, w10, #1
    cmp w10, #7
    b.ne 1b
    mov w0, #1
    CSTR x1, "%s %lld in %lld: diamonds %lld chests %lld %lld ground %lld %lld gold %lld walls %lld"
    bl _dprintf
    ADR x9, has
    ldr w10, [x9, #28]
    str x10, [sp]
    mov w0, #1
    CSTR x1, " %lld\n"
    bl _dprintf
    LEAVE
; level(): the player and level.dat -> w0
level:
    ENTER
    ADR x0, ld
    add x0, x0, #LD_PLAYER
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    ADR x0, ld
    bl _save_level
    LEAVE
; give(w0 item, w1 n)
; move(): something changes its place
move:
    ENTER 32
    ADR x20, ids
    ADR x9, seq                             ; and he takes a step
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    scvtf d0, w10
    mov x10, #1024
    scvtf d1, x10
    fdiv d0, d0, d1
    fmov d1, #4.5
    fadd d0, d0, d1
    ADR x9, pl
    str d0, [x9, #PL_POS]
    ADR x9, _dim_place
    ldr w24, [x9]
    mov w0, #2
    bl random
    mov w21, w0                             ; the level
    mov w0, #7
    bl random
    mov w22, w0
    mov w0, #5
    bl random
    add w23, w0, #1                         ; how many
    mov w0, w21
    bl _dim_enter
    cmp w22, #1
    b.lo 1f
    b.eq 2f
    cmp w22, #3
    b.lo 3f
    b.eq 4f
    cmp w22, #5
    b.lo 5f
    b.eq 6f
    ; just a block, so that chunks change
    mov w0, #64
    bl random
    sub w25, w0, #32
    mov w0, #64
    bl random
    sub w2, w0, #32
    mov w0, w25
    mov w1, #90
    ADR x9, dirt
    ldr w3, [x9]
    ldr w9, [x9]
    ADR x10, seq
    ldr w10, [x10]
    tst w10, #64
    csel w3, w3, wzr, eq
    bl _world_set_block
    b 9f
1:  bl take                                 ; onto the ground
    cbz w0, 9f
    mov w5, w0
    mov w0, #40
    bl random_keep
    sub w1, w0, #20
    ADR x0, _lvl_main
    mov w2, #202
    mov w3, #9
    ldr w4, [x20]
    mov w6, #-1
    bl _item_pop
    b 9f
2:  ADR x9, found                           ; and up again
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, thing
    str wzr, [sp]
    mov x2, sp
    bl _ent_each
    ADR x9, found
    ldr x25, [x9]
    cbz x25, 9f
    ldr w1, [x25, #EN_STACK+4]
    ldr w0, [x20]
    bl _sv_give
    mov x0, x25
    bl _ent_remove
    b 9f
3:  mov w0, #CHESTS                         ; into a chest
    bl random
    bl chest
    mov x25, x0
    cbz x25, 9f
    bl take
    cbz w0, 9f
    ldp w9, w10, [x25, #BE_ITEMS]
    add w2, w10, w0
    ldr w1, [x20]
    stp w1, w2, [x25, #BE_ITEMS]
    mov x0, x25
    bl _lvl_be_changed
    b 9f
4:  mov w0, #CHESTS                         ; out of one
    bl random
    bl chest
    mov x25, x0
    cbz x25, 9f
    ldp w9, w10, [x25, #BE_ITEMS]
    cmp w10, w23
    b.lo 9f
    subs w10, w10, w23
    csel w9, w9, wzr, ne
    stp w9, w10, [x25, #BE_ITEMS]
    mov x0, x25
    bl _lvl_be_changed
    ldr w0, [x20]
    mov w1, w23
    bl _sv_give
    b 9f
5:  mov w0, #WALL                           ; a block of gold into the wall
    bl random
    bl wall_at
    stp w0, w1, [sp]
    str w2, [sp, #8]
    bl _world_get_block
    cbnz w0, 9f
    ldr w0, [x20, #4]
    mov w1, #1
    bl take_of
    cbz w0, 9f
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    ldr w3, [x20, #8]
    bl _world_set_block
    b 9f
6:  mov w0, #WALL                           ; and out of it
    bl random
    bl wall_at
    stp w0, w1, [sp]
    str w2, [sp, #8]
    bl _world_get_block
    ldr w9, [x20, #8]
    cmp w0, w9
    b.ne 9f
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    mov w3, #0
    bl _world_set_block
    ldr w0, [x20, #4]
    mov w1, #1
    bl _sv_give
9:  mov w0, w24
    bl _dim_enter
    LEAVE
random_keep:                                ; random, w5 stays
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x5, [sp, #16]
    bl random
    ldr x5, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
take:                                       ; w23 diamonds from the player -> w0 how many he had of them
    ldr w0, [x20]
    mov w1, w23
take_of:                                    ; (w0 item, w1 n) -> w0
    ENTER 48
    mov w19, w0
    mov w20, w1
    mov w21, #0                             ; the slot
    mov w22, #0
1:  add x0, sp, #16
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ADR x9, _sv_inv
    add x9, x9, x21, lsl #5
    ldr w10, [x9]
    cmp w10, w19
    b.ne 2f
    ADR x0, _sv_inv
    mov w1, w21
    sub w2, w20, w22
    add x3, sp, #16
    bl _inv_remove
    ldr w9, [sp, #20]
    add w22, w22, w9
    add x0, sp, #16
    bl _item_clear
    cmp w22, w20
    b.eq 9f
2:  add w21, w21, #1
    cmp w21, #36
    b.ne 1b
9:  mov w0, w22
    LEAVE
.if SK_SIZE-32
    .error "take_of"
.endif

swap:                                       ; he goes to the other level
    ENTER
    ADR x9, _dim_player
    ldr w0, [x9]
    eor w0, w0, #1
    mov w1, #SEEN
    CKCALL _dim_swap
    IS 0, "he goes"
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "DIM_OPEN"                     ; closed to players otherwise
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    mov w0, #100
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _dm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    IS 0, "alive"
    bl _book_init
    ADR x19, ids
    CSTR x0, "minecraft:diamond"
    bl _item_find
    str w0, [x19]
    CSTR x0, "minecraft:gold_block"
    bl _item_find
    str w0, [x19, #4]
    CSTR x0, "minecraft:gold_block"
    bl _st_find
    str w0, [x19, #8]
    CSTR x0, "minecraft:chest"
    bl _st_find
    str w0, [x19, #12]
    CSTR x0, "minecraft:dirt"
    bl _st_find
    ADR x9, dirt
    str w0, [x9]
    ADR x0, Lkind
    bl num
    mov w20, w0
    ADR x0, Lstepno
    bl num
    ADR x9, at_kind
    stp w20, w0, [x9]
    ADR x9, step
    ADR x10, _set_step_fn
    str x9, [x10]
    ADR x0, Lseed
    bl num
    ADR x9, rng
    str x0, [x9]
    ADR x0, Lmode
    bl num
    mov w28, w0
    CSTR x0, "SETDIR"
    bl _getenv
    bl _save_init
    cbz w0, 1f
    sxtw x0, w0
    str x0, [sp, #-16]!
    mov w0, #1
    CSTR x1, "refused %lld\n"
    bl _dprintf
    add sp, sp, #16
    mov w0, #3
    LEAVE
1:  ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    mov w20, #0
    cmp w28, #1
    b.eq 2f
    ADR x0, ld
    bl _save_load_level
    IS 1, "its player"
    ADR x9, _save_pldim
    ldr w20, [x9]
2:  mov w0, w20
    CKCALL _dim_open
    IS 0, "the level"
    ADR x0, pl
    cmp w28, #1
    b.eq 3f
    ADR x1, ld
    add x1, x1, #LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
    b 4f
3:  fmov d0, #4.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #4.5
    bl _player_init
    ADR x0, pl
    mov x1, #0
    mov w2, #GM_SURVIVAL
    mov w3, #0                              ; peaceful: nothing else appears
    mov w4, #0
    mov w5, #1
    bl _save_new
    mov w9, #1234
    ADR x10, ld
    str x9, [x10, #LD_SEED]
4:  mov x0, #1234
    cmp w28, #1
    cset w1, eq
    CKCALL _dim_ground
    IS 0, "its ground"
    mov w0, #SEEN
    bl _stream_init
    eor w0, w20, #1
    CKCALL _dim_load
    IS 0, "the other level"
    eor w0, w20, #1
    mov w1, #0
    mov w2, #0
    mov w3, #SEEN
    CKCALL _dim_look
    IS 0, "and seen"
    bl seen
    cmp w28, #2
    b.eq run
    b.hi tell
    mov w21, #0                             ; the chests
1:  mov w0, w21
    bl _dim_enter
    mov w22, #0
2:  mov w0, w22
    bl chest_at
    ADR x0, _lvl_main
    ADR x9, ids
    ldr w4, [x9, #12]
    mov w5, #2
    bl _lvl_set
    mov w0, w22
    bl chest
    cbnz x0, 3f
    mov w0, w22
    bl chest_at
    ADR x0, _lvl_main
    ADR x9, ids
    ldr w4, [x9, #12]
    bl _be_create
    mov x1, x0
    cbz x0, 3f
    ADR x0, _lvl_main
    bl _lvl_be_add
3:  mov w0, w22
    bl chest
    cmp x0, #0
    cset x0, ne
    CHECK "a chest", x22
    add w22, w22, #1
    cmp w22, #CHESTS
    b.ne 2b
    add w21, w21, #1
    cmp w21, #2
    b.ne 1b
    mov w0, #0
    bl _dim_enter
    ADR x9, ids
    ldr w0, [x9]
    mov w1, #200
    bl _sv_give
    ADR x9, ids
    ldr w0, [x9, #4]
    mov w1, #64
    bl _sv_give
    CSTR x0, "made"
    bl say
all:                                        ; as main.s closes
    bl _sset_sync
    bl _stream_flush
    IS 0, "the chunks are saved"
    ADR x0, _lvl_main
    mov w1, #1
    bl _ew_save
    IS 0, "the entities are saved"
    CSTR x0, "moment"
    bl say
    bl level
    IS 0, "the player is saved"
    bl _sset_synced
    IS 0, "as a whole"
    CSTR x0, "whole"
    bl say
close:
    bl _stream_shutdown
    IS 0, "closed"
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    ADR x9, steps
    ldp w10, w11, [x9, #4]
    ldp w12, w13, [x9, #12]
    ldp w14, w15, [x9, #20]
    stp x10, x11, [sp, #-48]!
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    mov w0, #1
    CSTR x1, "steps %lld %lld %lld %lld %lld %lld\n"
    bl _dprintf
    add sp, sp, #48
    ADR x9, _sset_copies
    ldr w9, [x9, #4]
    str x9, [sp, #-16]!
    mov w0, #1
    CSTR x1, "copies %lld\n"
    bl _dprintf
    add sp, sp, #16
    CSTR x0, "set"
    bl _t_done
    LEAVE
tell:
    CSTR x0, "there"
    bl say
    b close

run:
    ADR x0, Lkill
    bl num
    cbz w0, 1f
    bl _ualarm
1:  ADR x0, Lsets
    bl num
    mov w26, w0
    ADR x9, pl                              ; goes on from there
    ldr d0, [x9, #PL_POS]
    fmov d1, #4.5
    fsub d0, d0, d1
    mov x10, #1024
    scvtf d1, x10
    fmul d0, d0, d1
    fcvtns w10, d0
    ADR x9, seq
    str w10, [x9]
    CSTR x0, "whole"
    bl say
    mov w25, #0
    mov x21, #0
    mov w27, #0                             ; u32 one is under way
2:  add w25, w25, #1
    ADR x0, Lmoves
    bl num
    cmp w0, #0
    ccmp w25, w0, #0, ne
    b.hi all
    mov w0, #1
    bl frames
    bl move
    mov w9, #37
    udiv w10, w25, w9
    msub w9, w10, w9, w25
    cbnz w9, 3f
    bl swap
3:  mov w0, #8                          ; CLOCK_UPTIME_RAW: what saving takes of a frame of the main thread
    bl _clock_gettime_nsec_np
    mov x22, x0
    bl _sset_frame
    mov w23, w0
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x22, x0, x22
    cbz w23, 4f
    CSTR x0, "moment"
    bl say
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x22, x22, x0
    bl level
    bl _sset_player
    mov w0, #8
    bl _clock_gettime_nsec_np
    add x22, x22, x0
    str x22, [sp, #-16]!
    mov w0, #1
    CSTR x1, "frame of the moment %lld ns\n"
    bl _dprintf
    add sp, sp, #16
    b 41f
4:  cmp x22, x21
    csel x21, x22, x21, hi
41: bl _sset_status
    cmp w0, #1
    b.eq 2b
    cbz w27, 6f
    mov w22, w0
    CSTR x9, "whole save\n"
    CSTR x10, "failed save\n"
    cmp w22, #0
    csel x1, x9, x10, eq
    mov w0, #1
    bl _dprintf
    str x21, [sp, #-16]!
    mov w0, #1
    CSTR x1, "longest other frame %lld ns\n"
    bl _dprintf
    add sp, sp, #16
    mov x21, #0
    cbz w26, all
    sub w26, w26, #1
6:  mov w27, #1
    bl _sset_want
    b 2b
.section __TEXT,__cstring,cstring_literals
Lmode: .asciz "SETMODE"
Lkill: .asciz "SETKILL"
Lkind: .asciz "SETKIND"
Lstepno: .asciz "SETSTEP"
Lsets: .asciz "SETSETS"
Lseed: .asciz "SETSEED"
Lmoves: .asciz "SETMOVES"
.text
