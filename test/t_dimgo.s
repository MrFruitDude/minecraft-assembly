; The switch between the three dimensions with every module of the game but main (MODS in the Makefile), and the stand-in for the ground:
;   ASFLAGS="-Ibuild/gen -Wa,-defsym,HARNESS=1" TN=dimgo tools/t.sh dimension <MODS without main>
; A world with another block and another animal at the same place of each dimension; there and back, then many times; what the
; files say in the end is read by test/dimgo_check.py. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.set ROUNDS, 24
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,to,DT_SIZE,4
.zerofill __DATA,__bss,marks,8,3            ; u16 the block of each dimension
.zerofill __DATA,__bss,mobs,12,2            ; u32 its animal
.zerofill __DATA,__bss,used,8,3
.zerofill __DATA,__bss,slowest,8,3
.zerofill __DATA,__bss,busy,8,3             ; jobs _stream_settle had to wait for
.zerofill __DATA,__bss,found,16,3           ; animals: count, type of the last
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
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

; go(w0 dim)
go:
    ENTER
    mov w19, w0
    ADR x20, to
    stp w19, wzr, [x20]
    fmov d0, #4.5
    mov x9, #80
    scvtf d1, x9
    stp d0, d1, [x20, #DT_POS]
    str d0, [x20, #DT_POS+16]
    fmov s0, #30.0
    fmov s1, #-10.0
    stp s0, s1, [x20, #DT_YAW]
    mov x0, x20
    CKCALL _dim_go
    IS 0, "the way is open", x19
    CKCALL _dim_wanted
    IS 1, "it waits", x19
    bl _rt_time_ns
    mov x21, x0
    bl save_all
    bl _stream_shutdown
    IS 0, "streaming ends", x19
    mov x0, #1234
    ADR x1, pl
    CKCALL _dim_change
    IS 0, "the switch", x19
    CKCALL _dim_wanted
    IS 0, "it no longer waits", x19
    mov w0, #2
    bl _stream_init
    fmov d0, #4.5
    fmov d1, #4.5
    bl _stream_update                       ; every job of this moment comes to its end
    bl _jobs_pending
    ADR x9, busy
    ldr x10, [x9]
    add x10, x10, x0
    str x10, [x9]
    CKCALL _stream_settle
    bl _jobs_pending
    cmp x0, #0
    cset x0, eq
    CHECK "no job is left", x19
    bl settle
    CKCALL _dim_arrive
    IS 2, "arrived", x19
    CKCALL _dim_arrive
    IS 1, "only once", x19
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, slowest
    ldr x10, [x9]
    cmp x0, x10
    csel x0, x0, x10, hi
    str x0, [x9]
    ADR x9, _lvl_main
    ldr w0, [x9, #LVL_DIM]
    cmp w0, w19
    cset x0, eq
    CHECK "the level says so", x19
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    fmov d1, #4.5
    ldr s2, [x9, #PL_YAW]
    fmov s3, #30.0
    fcmp d0, d1
    fccmp s2, s3, #0, eq
    cset x0, eq
    CHECK "the player's place", x19
    LEAVE

; mark(w0 dim): a block of its own at 3, 200, 3 and an animal of its own
mark:
    ENTER
    mov w19, w0
    ADR x9, marks
    ldrh w3, [x9, w19, uxtw #1]
    mov w0, #3
    mov w1, #200
    mov w2, #3
    bl _world_set_block
    ADR x9, mobs
    ldr w1, [x9, w19, uxtw #2]
    ADR x0, _lvl_main
    fmov d0, #6.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    bl _ent_spawn
    cmp x0, #0
    cset x0, ne
    CHECK "an animal", x19
    LEAVE

tally:                                      ; only the kinds of mark(): the End has its crystals and its dragon
    ldr w11, [x0, #EN_TYPE]
    ADR x9, mobs
    ldp w10, w12, [x9]
    ldr w9, [x9, #8]
    cmp w11, w10
    ccmp w11, w12, #4, ne
    ccmp w11, w9, #4, ne
    b.ne 1f
    ADR x9, found
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w11, [x9]
1:  ret

; look(w0 dim): the marks of this dimension and of no other
look:
    ENTER
    mov w19, w0
    mov w0, #3
    mov w1, #200
    mov w2, #3
    bl _world_get_block
    ADR x9, marks
    ldrh w9, [x9, w19, uxtw #1]
    cmp w0, w9
    cset x0, eq
    CHECK "its own block", x19
    mov w20, #200                           ; its animals come from the disk in a few ticks
1:  ADR x9, found
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, pl
    bl _ew_tick
    ADR x0, _lvl_main
    ADR x1, tally
    bl _ent_each
    ADR x9, found
    ldr w9, [x9]
    cbnz w9, 2f
    mov w0, #1000
    bl _usleep
    subs w20, w20, #1
    b.ne 1b
2:  ADR x9, found
    ldp w0, w20, [x9]
    cbz w19, 3f                             ; the overworld has others too
    IS 1, "one animal", x19
    ADR x9, mobs
    ldr w9, [x9, w19, uxtw #2]
    cmp w20, w9
    cset x0, eq
    CHECK "its own animal", x19
3:  LEAVE

memory:                                     ; -> x0 bytes in use
    ENTER 32
    mov x0, #0
    mov x1, sp
    bl _malloc_zone_statistics
    ldr x0, [sp, #8]
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "DIM_OPEN"                     ; closed to players otherwise
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    mov w0, #110
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "dimgo: SKIP, no build/pack\n"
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
    ADR x19, marks
.irp n, gold_block, diamond_block, emerald_block
    CSTR x0, "minecraft:\n"
    bl _st_find
    strh w0, [x19], #2
.endr
    ADR x19, mobs
.irp n, pig, strider, endermite
    CSTR x0, "minecraft:\n"
    bl _ent_find
    str w0, [x19], #4
.endr
    CSTR x0, "rm -rf build/t_dimgo/w"
    bl _system
    CSTR x0, "build/t_dimgo/w"
    bl _save_init
    IS 0, "the world opens"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, _lvl_main
    bl _ew_open
    IS 0, "and its entities"
    mov x0, #1234
    mov w1, #0
    bl _gen_init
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

    ; Nowhere to go
    ADR x9, to
    mov w10, #3
    str w10, [x9]
    mov x0, x9
    CKCALL _dim_go
    IS -1, "there is no fourth"
    CKCALL _dim_wanted
    IS 0, "and nothing waits"
    CKCALL _dim_arrive
    IS 1, "and nobody is on the way"

    mov w0, #0
    bl mark
    mov w20, #1                             ; make the other two
2:  mov w0, w20
    bl go
    mov w0, #3
    mov w1, #200
    mov w2, #3
    bl _world_get_block
    IS 0, "nothing of the last level", x20
    ADR x9, found
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, tally
    bl _ent_each
    ADR x9, found
    ldr w0, [x9]
    IS 0, "no animal of the last level", x20
    mov w0, w20
    bl mark
    add w20, w20, #1
    cmp w20, #3
    b.lo 2b

    mov w20, #0                             ; round and round
3:  mov w9, #3
    udiv w10, w20, w9
    msub w21, w10, w9, w20
    mov w0, w21
    bl go
    mov w0, w21
    bl look
    cmp w20, #5
    b.ne 4f
    bl memory
    ADR x9, used
    str x0, [x9]
4:  add w20, w20, #1
    cmp w20, #ROUNDS
    b.lo 3b
    bl memory                               ; in the End, as after round 5
    ADR x9, used
    ldr x9, [x9]
    sub x20, x0, x9
    MOV32 x9, 300000
    cmp x20, x9
    cset x0, lt
    CHECK "the memory does not grow", x20
    bl save_all
    bl _stream_shutdown
    IS 0, "the end"
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    ADR x9, slowest
    ldr x9, [x9]
    stp x9, x20, [sp]
    ADR x9, used
    ldr x9, [x9]
    str x9, [sp, #16]
    CSTR x0, "dimgo: slowest switch %lld ns with a radius of 2; after 18 more of them %lld bytes more than %lld\n"
    bl _printf
    mov x0, #0
    bl _fflush
    ADR x9, busy
    ldr x0, [x9]
    cmp x0, #100
    cset x0, hi
    CHECK "there were jobs to wait for", #0
    CSTR x0, "exit $(python3 test/dimgo_check.py build/t_dimgo/w >&2; echo $?)"
    bl _system
    lsr w0, w0, #8
    IS 0, "what the files say"
    CSTR x0, "dimgo"
    bl _t_done
9:  LEAVE
