; A level beside the player's has its own generator (_dim_load in dimension.s): sh test/lvljobs.sh OBJECTS dimgen
; First a second process makes a world in the usual way: its player goes everywhere, and the blocks of each place are summed up. Then the
; same places in a new world with the same seed, but as levels beside the player's, while the player's own level makes chunks too. The
; sums have to be the same: each generator has its own seed, order and unfinished chunks. Then the same from the disk, and with a level
; dropped in the middle of the work.
; Writes to build/t_dimgen. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.set SE_REST, 40                            ; of _spawn_env
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,to,DT_SIZE,4
.zerofill __DATA,__bss,marks,8,3            ; u16 the block of each dimension
.zerofill __DATA,__bss,mobs,12,2            ; u32 its animal
.zerofill __DATA,__bss,snap,64,3
.zerofill __DATA,__bss,used,8,3
.zerofill __DATA,__bss,count,4,2
.zerofill __DATA,__bss,where,4,2            ; i32 x of the player after go()
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro SH text
    CSTR x0, "\text"
    bl _system
.endm
; settle(): until every chunk around the player is there
settle:
    ENTER
    mov w19, #20000
1:  ADR x9, pl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    bl _stream_update
    bl _stream_ready
    cbnz w0, 9f
    mov w0, #1000
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    mov w0, #0
    CHECK "the chunks come", #0
9:  LEAVE

; save_all(): as main.s saves
save_all:
    ENTER
    bl _stream_flush
    IS 0, "the chunks are saved"
    ADR x0, _lvl_main
    mov w1, #1
    bl _ew_save
    IS 0, "the entities are saved"
    ADR x0, ld
    add x0, x0, #LD_PLAYER
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    ADR x0, ld
    bl _save_level
    IS 0, "the player is saved"
    LEAVE

; go(w0 dim): the player goes there
go:
    ENTER
    mov w19, w0
    ADR x20, to
    stp w19, wzr, [x20]
    ADR x9, where
    ldr w9, [x9]
    scvtf d0, w9
    mov x9, #120
    scvtf d1, x9
    stp d0, d1, [x20, #DT_POS]
    fmov d0, #4.5
    str d0, [x20, #DT_POS+16]
    mov x0, x20
    bl _dim_go
    IS 0, "the way is open", x19
    bl save_all
    bl _stream_shutdown
    IS 0, "streaming ends", x19
    mov x0, #1234
    ADR x1, pl
    bl _dim_change
    IS 0, "the switch", x19
    mov w0, #2
    bl _stream_init
    bl settle
    bl _dim_arrive
    IS 2, "arrived", x19
    LEAVE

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
    ADR x10, _ew_rest                       ; what was counted is not what the test is about
    mov w9, #777
    str w9, [x10]
    mov w0, #500
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    LEAVE

; snapshot(w0 1 compare) of what is the player's
shot:
    ENTER 64
    mov w19, w0
    ADR x9, _dim_player
    ldr w10, [x9]
    ADR x9, _dim_place
    ldr w11, [x9]
    stp w10, w11, [sp]
    ADR x9, _ew_rest
    ldr w10, [x9]
    ADR x9, _lvl_main
    ldr w11, [x9, #LVL_DIM]
    stp w10, w11, [sp, #8]
    ldp q0, q1, [x9, #LVL_RNG]
    stp q0, q1, [sp, #16]
    ldr x10, [x9, #LVL_ENTS]
    ADR x9, _spawn_env
    ldr x11, [x9, #SE_REST]
    stp x10, x11, [sp, #48]
    ADR x0, snap
    mov x1, sp
    mov x2, #64
    cbnz w19, 1f
    bl _memcpy
    LEAVE
1:  bl _memcmp
    cbz w0, 3f
    mov x20, #0                             ; which 8 bytes: 0 player and place, 1 rest and LVL_DIM, 2-5 random, 6 entities, 7 SE_REST
2:  ADR x9, snap
    ldr x10, [x9, x20, lsl #3]
    ldr x11, [sp, x20, lsl #3]
    cmp x10, x11
    b.ne 4f
    add x20, x20, #1
    b 2b
4:  add w0, w20, #1
3:  LEAVE
.macro SAME name, idx=#0
    mov w0, #1
    bl shot
    mov w28, w0
    IS 0, "the player's level is as before: \name", x28
.endm

memory:                                     ; -> x0 bytes in use
    ENTER 32
    mov x0, #0
    mov x1, sp
    bl _malloc_zone_statistics
    ldr x0, [sp, #8]
    LEAVE


.set PLACES, 8
.set R, 2
.set SUMS, (2*R+1)*(2*R+1)
.zerofill __DATA,__bss,sums,PLACES*SUMS*8,3 ; u64 of each chunk, as this process made it
.zerofill __DATA,__bss,refs,PLACES*SUMS*8,3 ; as the other one did
.zerofill __DATA,__bss,enough,4,2           ; beside() stops when no more than so many are missing
.section __DATA,__const
.p2align 2
places: .long 0, 0                          ; dimension, chunk x; z is 0
    .long 0, 40
    .long 0, -90
    .long 1, 0
    .long 1, -45
    .long 2, 0
    .long 2, 70
    .long 1, 60
.text
; sum(w0 place) -> w0 chunks that are not there. Its level may be another than the player's
sum:
    ENTER
    mov w19, w0
    ADR x9, places
    add x9, x9, x19, lsl #3
    ldp w0, w20, [x9]
    bl _dim_enter
    mov w21, w0
    ADR x22, sums
    mov w9, #SUMS*8
    umaddl x22, w19, w9, x22
    mov w23, #0                             ; missing
    mov w24, #0
1:  mov w9, #2*R+1
    udiv w10, w24, w9
    msub w9, w10, w9, w24
    sub w1, w9, #R
    add w1, w1, w20
    sub w2, w10, #R
    ADR x0, _lvl_main
    bl _lvl_chunk
    mov x12, #0
    cbz x0, 3f
    add x9, x0, #CH_BLOCKS
    mov w10, #WORLD_H*512/16
    MOV64 x11, 0x100000001b3
    MOV64 x12, 0xcbf29ce484222325
2:  ldp x13, x14, [x9], #16
    eor x12, x12, x13
    mul x12, x12, x11
    ror x12, x12, #29
    eor x12, x12, x14
    mul x12, x12, x11
    subs w10, w10, #1
    b.ne 2b
    b 4f
3:  add w23, w23, #1
4:  str x12, [x22], #8
    add w24, w24, #1
    cmp w24, #SUMS
    b.ne 1b
    mov w0, w21
    bl _dim_enter
    mov w0, w23
    LEAVE
; same(w0 place): as the other process made it
same:
    ENTER
    mov w19, w0
    bl sum
    IS 0, "all its chunks are there", x19
    mov w9, #SUMS*8
    umull x9, w19, w9
    ADR x10, sums
    add x10, x10, x9
    ADR x11, refs
    add x11, x11, x9
    mov w20, #SUMS
    mov w21, #0
1:  ldr x12, [x10], #8
    ldr x13, [x11], #8
    cmp x12, x13
    cinc w21, w21, ne
    subs w20, w20, #1
    b.ne 1b
    cbz w21, 2f
    stp x19, x21, [sp, #-16]!
    CSTR x0, "place %d: %d chunks differ\n"
    bl _printf
    add sp, sp, #16
2:  mov w0, w21
    IS 0, "and block for block those of a player's level", x19
    LEAVE
; beside(w0 place, w1 most steps) -> w0 chunks that are missing: loads its level and has the chunks there made
beside:
    ENTER 16
    mov w19, w0
    mov w20, w1
    str w1, [sp]
    ADR x9, places
    add x9, x9, x19, lsl #3
    ldp w21, w22, [x9]
    mov w0, w21
    CKCALL _dim_load
    IS 0, "loaded beside the player's", x19
    mov w0, w21
    mov w1, #8
    mov w2, w22
    mov w3, #0
    mov w4, #R
    CKCALL _dim_area
    IS 0, "with its area", x19
1:  mov w0, #1
    bl frames
    mov w0, w19
    bl sum
    ADR x9, enough
    ldr w9, [x9]
    cmp w0, w9
    b.ls 2f
    subs w20, w20, #1
    b.ne 1b
    ldr w9, [sp]
    cmp w9, #1000
    b.lo 2f
    mov w0, #1
    IS 0, "the chunks come, or nothing below can be right", x19
    CSTR x0, "dimgen"
    bl _t_done
    mov w0, #1
    bl _exit
2:  LEAVE
; walk(w0 place): the player's own level goes there
walk:
    ENTER
    ADR x9, places
    add x9, x9, w0, uxtw #3
    ldr w9, [x9, #4]
    lsl w9, w9, #4
    scvtf d0, w9
    fmov d1, #4.5
    fadd d0, d0, d1
    ADR x9, pl
    str d0, [x9, #PL_POS]
    bl settle
    LEAVE
.macro HALF place
    ADR x9, enough
    mov w10, #SUMS*2/3
    str w10, [x9]
    mov w0, #\place
    mov w1, #6000
    bl beside
    ADR x9, enough
    str wzr, [x9]
    cmp w0, #0
    cset x0, ne
    CHECK "not yet all made", #\place
.endm
.macro GO dim, x
    ADR x9, where
    MOV32 w10, \x*16 + 4
    str w10, [x9]
    mov w0, #\dim
    bl go
.endm

FN _main
    .set M_DIR, 0
    .set M_REF, 8
    .set M_CMD, 16
    ENTER 1040
    ldr x20, [x1]
    CSTR x0, "DIM_OPEN"                     ; closed to players otherwise
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    CSTR x0, "DIMREF"
    bl _getenv
    str x0, [sp, #M_REF]
    CSTR x9, "build/t_dimgen/w"
    CSTR x10, "build/t_dimgen/r"
    cmp x0, #0
    csel x9, x9, x10, eq
    str x9, [sp, #M_DIR]
    mov w0, #110
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "dimgen: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _dm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    IS 0, "alive"
    bl _book_init
    mov x0, #0
    mov w1, #64
    mov w2, #64
    bl _gfx_init
    IS 0, "graphics"

    ldr x9, [sp, #M_REF]
    cbnz x9, 1f
    SH "chmod -R u+w build/t_dimgen 2>/dev/null; rm -rf build/t_dimgen; mkdir -p build/t_dimgen"
    str x20, [sp, #-16]!
    add x0, sp, #16 + M_CMD
    mov x1, #1024
    CSTR x2, "DIMREF=1 '%s'"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #M_CMD
    bl _system
    IS 0, "the world to compare with"
1:
    ldr x0, [sp, #M_DIR]
    bl _save_init
    IS 0, "the world opens"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, _lvl_main
    bl _ew_open
    IS 0, "and its entities"
    mov x0, #1234
    mov w1, #1
    bl _dim_ground
    IS 0, "the ground"
    ADR x0, pl
    fmov d0, #4.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #4.5
    bl _player_init
    ADR x0, pl
    mov x1, #0
    mov w2, #GM_CREATIVE
    mov w3, #0                              ; peaceful: nothing else appears
    mov w4, #0
    mov w5, #1
    bl _save_new
    mov w9, #1234
    ADR x10, ld
    str x9, [x10, #LD_SEED]
    mov w0, #2
    bl _stream_init
    bl settle



    ldr x9, [sp, #M_REF]
    cbz x9, beside_all
.irp p, 0, 1, 2
    mov w0, #\p
    bl walk
    mov w0, #\p
    bl sum
    IS 0, "a place of the overworld", #\p
.endr
    GO 1, 0
.irp p, 3, 4, 7
    mov w0, #\p
    bl walk
    mov w0, #\p
    bl sum
    IS 0, "a place of the Nether", #\p
.endr
    GO 2, 0
.irp p, 5, 6
    mov w0, #\p
    bl walk
    mov w0, #\p
    bl sum
    IS 0, "a place of the End", #\p
.endr
    CSTR x0, "build/t_dimgen/sums"
    CSTR x1, "w"
    bl _fopen
    mov x19, x0
    ADR x0, sums
    mov x1, #8
    mov x2, #PLACES*SUMS
    mov x3, x19
    bl _fwrite
    mov x0, x19
    bl _fclose
    b closing

beside_all:
    CSTR x0, "build/t_dimgen/sums"
    CSTR x1, "r"
    bl _fopen
    cmp x0, #0
    cset x0, ne
    CHECK "its sums", #0
    CSTR x0, "build/t_dimgen/sums"
    CSTR x1, "r"
    bl _fopen
    mov x19, x0
    ADR x0, refs
    mov x1, #8
    mov x2, #PLACES*SUMS
    mov x3, x19
    bl _fread
    IS PLACES*SUMS, "all of them"
    mov w0, #0
    bl same
    mov w0, #100
    bl frames
    bl _stream_settle
    mov w0, #0
    bl shot
    bl memory
    ADR x9, used
    str x0, [x9]

    ; the Nether is made while the player's own level makes chunks as well
    mov w0, #3
    mov w1, #3
    bl beside
    mov w0, #1
    bl walk
    mov w0, #1
    bl same
    mov w0, #0                              ; new chunks use the level's random numbers
    bl shot
    mov w0, #3
    mov w1, #6000
    bl beside
    mov w0, #3
    bl same
    SAME "with the Nether"
    ; the End as well, both at once
    mov w0, #4
    mov w1, #3
    bl beside
    mov w0, #5
    mov w1, #6000
    bl beside
    mov w0, #4
    mov w1, #6000
    bl beside
    mov w0, #4
    bl same
    mov w0, #5
    bl same
    SAME "with the End"
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "the Nether goes"
    ; and in the middle of the work: what is unfinished has to be there again
    HALF 6
    HALF 7
    mov w0, #2
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "the End goes too"
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "and the Nether again"
    bl _stream_settle
    bl memory
    ADR x9, used
    ldr x9, [x9]
    sub x19, x0, x9
    MOV32 x9, 4000000                       ; of about 1 GB that the two take. In 24 runs 0.35 to 1.57 million were left
    cmp x19, x9
    cset x0, lt
    CHECK "and the memory of both", x19
    mov w0, #6
    mov w1, #6000
    bl beside
    mov w0, #6
    bl same
    mov w0, #7
    mov w1, #6000
    bl beside
    mov w0, #7
    bl same
    mov w0, #3                              ; from the disk
    mov w1, #6000
    bl beside
    mov w0, #3
    bl same
    SAME "from the disk"
    ; the overworld beside the Nether
    GO 1, 0
    mov w0, #3
    bl same
    HALF 2                                  ; its trees reach from what is made into what is not
    mov w0, #0
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "the overworld goes half made"
    mov w0, #2
    mov w1, #6000
    bl beside
    mov w0, #2
    bl same
    mov w0, #0
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "the overworld goes"
closing:
    bl save_all
    bl _stream_shutdown
    IS 0, "closed"
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    mov x0, #0
    bl _fflush
    CSTR x0, "dimgen"
    bl _t_done
9:  LEAVE
