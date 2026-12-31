; A level beside the player's (_dim_load in dimension.s) with every module of the game but main: sh test/lvljobs.sh OBJECTS lvlload
; The player builds a mark in each dimension and goes home. Then the Nether is loaded beside the overworld, changed, saved in the background,
; dropped and loaded again; the disk refuses; the world closes with it loaded. The player's level may not notice any of it.
; Writes to build/t_lvlload/w. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.include "portal.inc"
.set SE_REST, 40                            ; of _spawn_env
.zerofill __DATA,__bss,steps_left,4,2      ; until this process dies
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,to,DT_SIZE,4
.zerofill __DATA,__bss,marks,8,3            ; u16 the block of each dimension
.zerofill __DATA,__bss,mobs,12,2            ; u32 its animal
.zerofill __DATA,__bss,snap,64,3
.zerofill __DATA,__bss,used,8,3
.zerofill __DATA,__bss,count,4,2
.zerofill __DATA,__bss,lit,8,3              ; u32 how often guests would hear of light: in all, and of another level's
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
    fmov d0, #4.5
    mov x9, #80
    scvtf d1, x9
    stp d0, d1, [x20, #DT_POS]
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

tally:                                      ; the animals of mark() of kind x1
    ldr w11, [x0, #EN_TYPE]
    cmp w11, w1
    b.ne 1f
    ADR x9, count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ret

; in(w0 dim, w1 0 the block at 3, w2, 3; 1 how many of its animal; 2 is the chunk at w2, 0 loaded; 3 put the overworld's block at 3, w2, 3)
; -> w0, of a level that may be another than the player's
in:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl _dim_enter
    mov w22, w0
    cbz w20, 1f
    cmp w20, #2
    b.lo 2f
    b.eq 3f
    ADR x9, marks
    ldrh w3, [x9]
    mov w0, #3
    mov w1, w21
    mov w2, #3
    bl _world_set_block
    b 9f
1:  mov w0, #3
    mov w1, w21
    mov w2, #3
    bl _world_get_block
    b 9f
2:  ADR x9, count
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, tally
    ADR x9, mobs
    ldr w2, [x9, w19, uxtw #2]
    bl _ent_each
    ADR x9, count
    ldr w0, [x9]
    b 9f
3:  ADR x0, _lvl_main
    asr w1, w21, #0
    mov w2, #0
    bl _lvl_chunk
    cmp x0, #0
    cset w0, ne
9:  mov w20, w0
    mov w0, w22
    bl _dim_enter
    mov w0, w20
    LEAVE
.macro IN dim, what, y
    mov w0, #\dim
    mov w1, #\what
    mov w2, #\y
    bl in
.endm

; far(w0 dim): the player walks 64 chunks to the east and back; there he leaves a block and an animal too
far:
    ENTER
    mov w19, w0
    ADR x20, pl
    ldr d8, [x20, #PL_POS]
    mov w9, #64*16
    scvtf d0, w9
    fadd d0, d0, d8
    str d0, [x20, #PL_POS]
    bl settle
    ADR x9, marks
    ldrh w3, [x9, w19, uxtw #1]
    mov w0, #64*16 + 3
    mov w1, #200
    mov w2, #3
    bl _world_set_block
    mov w0, #40                             ; so that the chunk's own entities are loaded first
    bl frames
    ADR x9, mobs
    ldr w1, [x9, w19, uxtw #2]
    ADR x0, _lvl_main
    mov w9, #64*16 + 6
    scvtf d0, w9
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    bl _ent_spawn
    cmp x0, #0
    cset x0, ne
    CHECK "an animal far away", x19
    mov w0, #40
    bl frames
    str d8, [x20, #PL_POS]
    bl settle
    mov w0, #40
    bl frames
    LEAVE

; saved(): the Nether loses its generator, so that it has saved chunks alone
saved:
    ENTER
    mov w0, #1
    bl _dim_enter
    bl _gen_free
    mov w0, #0
    bl _dim_enter
    LEAVE

; both(w0 0 or 1 more on the blocks): the Nether around 0, 0 and around 64, 0: every chunk of one has its slot from one of the other
both:
    ENTER
    mov w20, #0
    mov w0, #1
    mov w1, #0
    mov w2, #64
    mov w3, #0
    mov w4, #1
    CKCALL _dim_area
    IS 0, "an area whose chunks share the slots of the first"
    mov w19, #400
1:  mov w0, #10
    bl frames
    IN 1, 1, 0
    cmp w0, #2
    b.eq 2f
    subs w19, w19, #1
    b.ne 1b
2:  IN 1, 1, 0
    IS 2, "the animals of both"
    IN 1, 2, 0
    IS 1, "the chunk at 0"
    IN 1, 2, 64
    IS 1, "and the one at 64"
    mov w0, #1
    bl _dim_enter
.irp x, 3, 64*16 + 3
    mov w0, #\x
    mov w1, #200
    mov w2, #3
    CKCALL _world_get_block
    ADR x9, marks
    ldrh w9, [x9, #2]
    cmp w0, w9
    cset x0, eq
    CHECK "each has its block", #\x
    mov w0, #\x                             ; lit, so that it can tick
    asr w0, w0, #4
    mov w1, #0
    bl _world_get_chunk
    ldr w0, [x0, #CH_STATE]
    IS CS_LIT, "and its light", #\x
.endr
    mov w0, #0
    bl _dim_enter
    LEAVE

light:                                      ; _stream_lit_fn
    ADR x9, lit
    ldp w10, w11, [x9]
    ADR x12, _dim_place
    ldr w12, [x12]
    ADR x13, _dim_player
    ldr w13, [x13]
    cmp w12, w13
    add w10, w10, #1
    cinc w11, w11, ne
    stp w10, w11, [x9]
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
    ADR x10, _ew_rest                       ; what was counted is not what the test is about
    mov w9, #777
    str w9, [x10]
    mov w0, #500
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    LEAVE

; near(w0 dim): that level beside the player's, with the chunks around 0, 0
near:
    ENTER
    mov w19, w0
    CKCALL _dim_load
    IS 0, "it is loaded beside the player's", x19
    mov w0, w19
    mov w1, #8
    mov w2, #0
    mov w3, #0
    mov w4, #1
    CKCALL _dim_area
    mov w20, #400
1:  mov w0, #10
    bl frames
    mov w0, w19
    mov w1, #1
    bl in
    cbnz w0, 2f
    subs w20, w20, #1
    b.ne 1b
2:  mov w0, w19
    mov w1, #0
    mov w2, #200
    bl in
    ADR x9, marks
    ldrh w9, [x9, w19, uxtw #1]
    cmp w0, w9
    cset x0, eq
    CHECK "its own block is there", x19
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

; dump(x0 file): all variables of the program, for who looks for what changed (LVLDUMP)
.section __DATA,__const
.p2align 3
secs: .quad "section$start$__DATA$__data", "section$end$__DATA$__data"
    .quad "section$start$__DATA$__bss", "section$end$__DATA$__bss"
    .quad "section$start$__DATA$__common", "section$end$__DATA$__common"
.text
dump:
    ENTER
    mov x19, x0
    CSTR x0, "LVLDUMP"
    bl _getenv
    cbz x0, 9f
    mov x0, x19
    CSTR x1, "w"
    bl _fopen
    mov x20, x0
    ADR x21, secs
    mov w22, #3
1:  ldp x23, x24, [x21], #16
    sub x24, x24, x23
    mov x0, x23
    mov x1, #1
    mov x2, x24
    mov x3, x20
    bl _fwrite
    subs w22, w22, #1
    b.ne 1b
    mov x0, x20
    bl _fclose
9:  LEAVE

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
    CSTR x0, "lvlload: SKIP, no build/pack\n"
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
    ADR x0, Lmode
    bl num
    ADR x9, mode
    str w0, [x9]
    cmp w0, #2
    b.hs reopen                             ; the world is there
    CSTR x0, "chmod -R u+w build/t_lvlload/w 2>/dev/null; rm -rf build/t_lvlload/w"
    bl _system
    CSTR x0, "build/t_lvlload/w"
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


    ADR x9, _stream_lit_fn
    ADR x10, light
    str x10, [x9]
    mov w0, #0
    bl mark
.irp d, 1, 2, 0
    mov w0, #\d
    bl go
.if \d
    mov w0, #\d
    bl mark
.endif
.if \d == 1
    mov w0, #1
    bl far
.endif
.endr
    ADR x9, mode
    ldr w9, [x9]
    cmp w9, #1
    b.eq leave
    mov w0, #100
    bl frames
    bl _stream_settle
    mov w0, #0
    bl shot
    bl memory
    ADR x9, used
    str x0, [x9]
    CSTR x0, "build/t_lvlload/a"
    bl dump

    mov w0, #0
    CKCALL _dim_load
    IS -1, "not the player's own"
    mov w0, #3
    CKCALL _dim_load
    IS -1, "nor a fourth"
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "nothing to drop"
    mov w0, #1
    CKCALL _dim_load
    IS 0, "the Nether is loaded"
    SAME "after loading"
    mov w0, #1
    bl near                                 ; asked for again
    IN 1, 1, 0
    IS 1, "with its one animal"
    IN 0, 0, 200
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "at home stands the block of home", #0
    SAME "with chunks there"

    ; without a generator nothing is made where nothing is saved, and it is asked for once
    bl saved
    mov w0, #1
    mov w1, #0
    mov w2, #40
    mov w3, #0
    mov w4, #1
    CKCALL _dim_area
    IS 0, "a second area, where nobody was"
    mov w0, #200
    bl frames
    ADR x9, _stream_load_jobs
    ldr w19, [x9]
    mov w0, #300
    bl frames
    ADR x9, _stream_load_jobs
    ldr w0, [x9]
    sub w0, w0, w19
    IS 0, "chunks that are not saved are not asked for again and again"
    IN 1, 2, 40
    IS 0, "and they are not there"
    IN 1, 2, 0
    IS 1, "those of the first area are"
    mov w0, #1
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _dim_area

    ; two areas in the same slots of the map: both are there, change, are saved and come back
    bl both
    mov w0, #1
    bl _dim_enter
.irp x, 4, 64*16 + 4
    ADR x9, marks
    ldrh w3, [x9]
    mov w0, #\x
    mov w1, #200
    mov w2, #3
    CKCALL _world_set_block
.endr
    mov w0, #0
    bl _dim_enter
    SAME "with two areas in the same slots"
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "dropped with both"
    mov w0, #1
    bl near
    bl both
    mov w0, #1
    bl _dim_enter
.irp x, 4, 64*16 + 4
    mov w0, #\x
    mov w1, #200
    mov w2, #3
    CKCALL _world_get_block
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "what was put into each is there again", #\x
.endr
    mov w0, #0
    bl _dim_enter
    mov w0, #1
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _dim_area
    mov w0, #100
    bl frames
    IN 1, 2, 64
    IS 0, "the second goes"
    IN 1, 2, 0
    IS 1, "and the first stays"
    IN 1, 1, 0
    IS 1, "with its animal"

    ; changed there, saved in the background from here, dropped without a save
    IN 1, 3, 201
    mov w0, #1
    bl _dim_enter
    mov w0, #1
    bl mark
    mov w0, #0
    bl _dim_enter
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w19, #2000
1:  mov w0, #1
    bl frames
    bl _ew_status
    mov w20, w0
    bl _stream_save_status
    cmp w0, #1
    ccmp w20, #1, #4, ne
    b.ne 2f
    subs w19, w19, #1
    b.ne 1b
2:  orr w0, w0, w20
    IS 0, "saved in the background, all of it"
    mov w0, #1
    mov w1, #1
    CKCALL _dim_drop
    IS 0, "dropped"
    SAME "after dropping"
    mov w0, #1
    bl _dim_enter
    IS -1, "it is gone"
    bl _stream_settle
    CSTR x0, "build/t_lvlload/b"
    bl dump
    bl memory
    ADR x9, used
    ldr x9, [x9]
    sub x19, x0, x9
    MOV32 x9, 300000
    cmp x19, x9
    cset x0, lt
    CHECK "and its memory", x19
    mov w0, #1
    bl near
    IN 1, 1, 0
    IS 2, "both animals are there"
    IN 1, 0, 201
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "and the new block", #0

    ; the disk refuses: first the chunks, then the entities
.irp n, 1, 2
.if \n - 2
    IN 1, 3, 202
    SH "chmod -R a-w build/t_lvlload/w/dimensions/minecraft/the_nether/region"
.else
    mov w0, #1
    bl _dim_enter
    mov w0, #1
    bl mark
    mov w0, #0
    bl _dim_enter
    SH "chmod -R a-w build/t_lvlload/w/dimensions/minecraft/the_nether/entities build/t_lvlload/w/dimensions/minecraft/the_nether/asm_chunks"
.endif
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS -1, "it cannot be saved, so it stays", #\n
    SAME "after that", #\n
    bl _stream_shutdown
    IS -1, "and the world does not close", #\n
    bl _stream_ready
    IS 1, "the player's level goes on", #\n
    IN 1, 0, 202
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "nothing there is lost", #\n
    SH "chmod -R u+w build/t_lvlload/w/dimensions/minecraft/the_nether"
.endr

    ; the player goes there while it is loaded
    mov w0, #1
    bl go
    mov w0, #1
    CKCALL _dim_load
    IS -1, "now it is the player's"
    mov w0, #100
    bl frames
    IN 1, 1, 0
    IS 3, "with all animals"
    IN 1, 0, 202
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "and all blocks", #0

    ; the End beside the Nether, and the overworld as well
    mov w0, #0
    bl shot
    mov w0, #2
    bl near
    SAME "with the End", #2
    mov w0, #0
    bl near
    SAME "with both", #0
    IN 2, 1, 0
    IS 1, "the End has its animal"
    bl save_all
    bl _stream_shutdown
    IS 0, "the end, with two others loaded"
    ADR x9, lit
    ldp w19, w0, [x9]
    IS 0, "guests hear of no light but that of the player's level"
    cmp w19, #0
    cset x0, ne
    CHECK "and of that", #0
    SAME "at the end"
    b closed

    ; LVLMODE=1: only makes the world with its marks. 2: opens it, changes the overworld and the Nether, has a chunk of the Nether unload while
    ; both are saved in the background, and dies after LVLKILL microseconds (test/lvlkill.py). 3: opens it and says what is there.
    ; 4: the animals go to the other dimension and back all the time, with a save each tick, and it dies on the way (LVLKILL, LVLSTEP).
    ; 5: opens it and says how many there are in the overworld, in the Nether and on the way
    ; 6 to 9: the player goes from one to the other without a loading screen (test/lvlcross.py). 6: both are explored first. 7: he stays, 8: he
    ; goes a hundred times there and back, while both change and are saved. 9: who ticks. Then what both levels have, and what the disk has
leave:
    bl save_all
    bl _stream_shutdown
    IS 0, "closed"
closed:
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    mov x0, #0
    bl _fflush
    CSTR x0, "lvlload"
    bl _t_done
9:  LEAVE
reopen:
    CSTR x0, "build/t_lvlload/w"
    bl _save_init
    IS 0, "the world opens"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, _lvl_main
    CKCALL _pe_open
    IS 0, "and who is on the way"
    ADR x0, _lvl_main
    bl _ew_open
    IS 0, "and its entities"
    ADR x0, ld
    bl _save_load_level
    IS 1, "and its player"
    ADR x0, pl
    ADR x1, ld
    add x1, x1, #LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
    ADR x9, mode
    ldr w9, [x9]
    cmp w9, #6
    b.hs swaps
    mov x0, #1234
    mov w1, #0
    bl _gen_init
    mov w0, #2
    bl _stream_init
    bl settle
    mov w0, #1
    bl near
    mov w0, #60
    bl frames
    ADR x9, mode
    ldr w9, [x9]
    cmp w9, #3
    b.eq say
    cmp w9, #5
    b.eq total
    cmp w9, #4
    b.eq 12f
    mov w0, #0                              ; both change: a block and an animal more
    bl mark
    IN 0, 3, 201
    mov w0, #1
    bl _dim_enter
    mov w0, #1
    bl mark
    mov w0, #0
    bl _dim_enter
    IN 1, 3, 201
12:
    ADR x0, Lkill
    bl num
    mov w1, #0
    cbz w0, 1f
    bl _ualarm                              ; the end, wherever it is then
1:  ADR x0, Lstepno                         ; or at the LVLSTEP-th step of writing (_entsave_step_fn)
    bl num
    ADR x9, steps_left
    str w0, [x9]
    cbz w0, 11f
    ADR x9, step
    ADR x10, _entsave_step_fn
    str x9, [x10]
11: ADR x9, mode
    ldr w9, [x9]
    cmp w9, #4
    b.eq cross
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w0, #2
    bl frames
    mov w0, #1                              ; its chunks go, and their entities into the queue
    mov w1, #8
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _dim_area
    mov w19, #0
2:  mov w0, #1
    bl frames
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    add w19, w19, #1
    cmp w19, #40
    b.lo 2b
    b leave
cross:
    mov w21, #30
1:  mov w0, #1                              ; first those of the Nether, so that nobody goes twice
    bl _dim_enter
    mov w0, #0
    bl away
    mov w0, #0
    bl _dim_enter
    mov w0, #1
    bl away
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save                             ; they are on the way
    mov w0, #1
    bl frames
    ADR x0, _lvl_main
    CKCALL _pe_tick
    CKCALL _dim_tick
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save                             ; they are there
    mov w0, #1
    bl frames
    subs w21, w21, #1
    b.ne 1b
    b leave
; away(w0 dim): all animals of the level in place leave for that one
away:
    ENTER
    mov w19, w0
1:  ADR x20, found
    str xzr, [x20]
    ADR x0, _lvl_main
    ADR x1, find
    mov x2, #0
    bl _ent_each
    ldr x0, [x20]
    cbz x0, 9f
    ADR x1, to
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    stp xzr, xzr, [x1, #32]
    str w19, [x1]
    fmov d0, #6.5
    mov x9, #80
    scvtf d1, x9
    stp d0, d1, [x1, #DT_POS]
    str d0, [x1, #DT_POS+16]
    CKCALL _dim_send
    IS 0, "one leaves", x19
    cbz w0, 9f
    b 1b
9:  LEAVE
.zerofill __DATA,__bss,found,8,3
find:                                       ; a pig or a strider that is not gone yet
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    ADR x9, mobs
    ldp w9, w10, [x9]
    ldr w11, [x0, #EN_TYPE]
    cmp w11, w9
    ccmp w11, w10, #4, ne
    b.ne 1f
    ADR x9, found
    str x0, [x9]
    ADR x9, count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ret
total:
    ADR x19, count
    str wzr, [x19]
    ADR x0, _lvl_main
    ADR x1, find
    mov x2, #0
    bl _ent_each
    ldr w20, [x19]
    str x20, [sp]
    mov w0, #1
    bl _dim_enter
    ADR x0, _lvl_main
    ADR x1, find
    mov x2, #0
    bl _ent_each
    ldr w9, [x19]
    sub w9, w9, w20
    str x9, [sp, #8]
    mov w0, #0
    bl _dim_enter
    CKCALL _pe_count
    str x0, [sp, #16]
    CSTR x0, "home %d nether %d way %d\n"
    bl _printf
    b leave
say:
    IN 0, 1, 0
    str x0, [sp]
    IN 1, 1, 0
    str x0, [sp, #8]
    IN 0, 0, 201
    str x0, [sp, #16]
    IN 1, 0, 201
    str x0, [sp, #24]
    CSTR x0, "pigs %d striders %d blocks %d %d\n"
    bl _printf
    b leave
; ---------------------------------------------------------------- _dim_look and _dim_swap
.set SEEN, 3                                ; chunks, less than was explored
swaps:
    mov x0, #1234
    mov w1, #0
    bl _dim_ground
    IS 0, "its ground"
    ADR x9, mode
    ldr w19, [x9]
    cmp w19, #6
    mov w9, #SEEN
    mov w20, #SEEN+4
    csel w20, w20, w9, eq
    mov w0, w20
    bl _stream_init
    bl settle
    mov w0, #1
    CKCALL _dim_look
    IS -1, "a level that is not there cannot be seen"
    mov w0, #1
    mov w1, w20
    CKCALL _dim_swap
    IS -1, "nor is it a place to go"
    bl memory
    mov x24, x0
    mov w0, #1
    CKCALL _dim_load
    IS 0, "the Nether is loaded"
    mov w0, #1
    mov w1, #0
    mov w2, #0
    mov w3, w20
    CKCALL _dim_look
    IS 0, "and seen"
    bl seen
    bl memory
    sub x24, x0, x24
    cmp w19, #6
    b.ne 10f
.rept 2                                     ; he has been in both, so that neither is new to him later
    ADR x9, _dim_player
    ldr w9, [x9]
    eor w0, w9, #1
    mov w1, w20
    CKCALL _dim_swap
    IS 0, "he goes"
    mov w0, #200
    bl frames
    bl seen
.endr
    b 90f
10: cmp w19, #9
    b.eq ticks
    ADR x9, _stream_load_jobs
    ldr w28, [x9]
    mov w21, #0                             ; how often he went
1:  mov w0, w21
    bl change
    ands w0, w21, #3                        ; nothing has come to rest when he goes
    b.eq 11f
    bl frames
11: tst w21, #15
    b.ne 12f
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
12: mov w9, #10
    udiv w10, w21, w9
    msub w22, w10, w9, w21
    cbnz w22, 13f
    bl seen                                 ; or everything has
13: cmp w19, #8
    b.ne 3f
    ADR x9, _dim_player
    ldr w23, [x9]
    eor w0, w23, #1
    mov w1, #SEEN
    bl _rt_time_ns_swap
    IS 0, "he goes", x21
    eor w23, w23, #1
    ADR x9, _dim_player
    ldr w10, [x9]
    ADR x9, _dim_place
    ldr w11, [x9]
    ADR x9, _lvl_main
    ldr w12, [x9, #LVL_DIM]
    cmp w10, w23
    ccmp w11, w23, #0, eq
    ccmp w12, w23, #0, eq
    cset x0, eq
    CHECK "and is there", x21
    cmp w22, #5
    b.ne 14f
    eor w0, w23, #1                         ; now and then less is seen of the one he left, until he is back
    mov w1, #0
    mov w2, #0
    mov w3, #SEEN-1
    CKCALL _dim_look
    IS 0, "from less far", x21
14: cbnz w22, 3f
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    bl _stream_update
    bl _stream_ready
    IS 1, "in the first frame all is there, with its meshes", x21
    eor w0, w23, #1
    bl ready_in
    IS 1, "and all he left", x21
3:  add w21, w21, #1
    cmp w21, #200
    b.lo 1b
    mov w0, #4
    bl frames
    bl seen
    ADR x9, _stream_load_jobs
    ldr w0, [x9]
    sub w0, w0, w28
    IS 0, "no chunk was loaded again"
    ADR x9, slowest
    ldp x9, x10, [x9]
    mov x11, #200
    udiv x10, x10, x11
    stp x9, x10, [sp, #-16]!
    CSTR x0, "slowest %lld ns, on average %lld\n"
    bl _printf
    add sp, sp, #16
    str x24, [sp, #8]
    ldr x9, [sp, #8]
    str x9, [sp]
    CSTR x0, "second level: %lld bytes\n"
    bl _printf
    bl say_all
    ; it is not needed any more: gone within some frames, with nothing asked of him
90: ADR x9, _dim_player
    ldr w0, [x9]
    eor w0, w0, #1
    mov w22, w0
    mov w3, #0
    CKCALL _dim_look
    IS 0, "not seen any more"
    mov w23, #2000
91: mov w0, #1
    bl frames
    mov w0, w22
    bl _dim_enter
    tbnz w0, #31, 92f
    bl _dim_enter
    subs w23, w23, #1
    b.ne 91b
92: cmp w23, #0
    cset x0, ne
    CHECK "and gone", x23
    cmp w19, #6
    b.eq leave
    ; and all of it is on the disk
    mov w0, w22
    CKCALL _dim_load
    IS 0, "loaded once more"
    mov w0, w22
    mov w1, #0
    mov w2, #0
    mov w3, #SEEN
    CKCALL _dim_look
    bl seen
    bl say_all
    b leave

_rt_time_ns_swap:                           ; _dim_swap, and how long the slowest took
    ENTER
    mov w19, w0
    mov w20, w1
    bl _rt_time_ns
    mov x21, x0
    mov w0, w19
    mov w1, w20
    CKCALL _dim_swap
    mov w22, w0
    bl _rt_time_ns
    sub x0, x0, x21
    ADR x9, slowest
    ldr x10, [x9]
    cmp x0, x10
    csel x10, x0, x10, hi
    ldr x11, [x9, #8]
    add x11, x11, x0
    stp x10, x11, [x9]
    mov w0, w22
    LEAVE
.zerofill __DATA,__bss,slowest,16,3         ; ns, and all together

; ready_in(w0 dim) -> _stream_ready there
ready_in:
    ENTER
    bl _dim_enter
    mov w19, w0
    bl _stream_ready
    mov w20, w0
    mov w0, w19
    bl _dim_enter
    mov w0, w20
    LEAVE

; seen(): until both levels are at rest with all their meshes
seen:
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
    b.ne 9f
    subs w19, w19, #1
    b.ne 1b
    mov w0, #0
    CHECK "both levels come to rest", #0
9:  LEAVE

; change(w0 n): a block in each level, wherever he is
change:
    ENTER
    mov w19, w0
    ADR x9, _dim_place
    ldr w20, [x9]
    mov w21, #0
1:  mov w0, w21
    bl _dim_enter
    ADR x9, marks
    ldrh w3, [x9, w21, uxtw #1]
    tst w19, #4
    csel w3, w3, wzr, ne
    mov w9, #13
    mul w0, w19, w9
    and w0, w0, #63
    sub w0, w0, #32
    mov w1, #90
    add w1, w1, w19, lsr #5
    mov w9, #29
    mul w2, w19, w9
    add w2, w2, w21
    and w2, w2, #63
    sub w2, w2, #32
    CKCALL _world_set_block
    add w21, w21, #1
    cmp w21, #2
    b.ne 1b
    mov w0, w20
    bl _dim_enter
    LEAVE

; say_all(): of each level what is in the chunks both runs have: blocks, light, meshes, everything that lives there
say_all:
    ENTER 64
    ADR x9, _dim_place
    ldr w19, [x9]
    mov w20, #0
1:  mov w0, w20
    bl _dim_enter
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w21, #-SEEN
2:  mov w22, #-SEEN
3:  mul w9, w21, w21
    madd w9, w22, w22, w9
    cmp w9, #SEEN*SEEN
    b.hi 6f
    mov w0, w21
    mov w1, w22
    bl _world_get_chunk
    cbz x0, 6f
    mov x23, x0
    add x0, x23, #CH_BLOCKS
    MOV32 x1, WORLD_H*512
    bl _rt_hash64
    ldr x9, [sp, #32]
    eor x9, x0, x9, ror #7
    str x9, [sp, #32]
    MOV32 x0, CH_LIGHT
    add x0, x0, x23
    MOV32 x1, WORLD_H*256
    bl _rt_hash64
    ldr x9, [sp, #40]
    eor x9, x0, x9, ror #7
    str x9, [sp, #40]
    add x9, x23, #CH_MESH
    mov w10, #NSECT
    ldr x11, [sp, #48]
4:  ldr w12, [x9, #MH_OQUADS]
    ldr w13, [x9, #MH_TQUADS]
    add x11, x11, x12
    add x11, x11, x13, lsl #32
    add x9, x9, #MH_SIZE
    subs w10, w10, #1
    b.ne 4b
    str x11, [sp, #48]
6:  add w22, w22, #1
    cmp w22, #SEEN
    b.le 3b
    add w21, w21, #1
    cmp w21, #SEEN
    b.le 2b
    ADR x9, count
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, everyone
    mov x2, #0
    bl _ent_each
    ldp x9, x10, [sp, #32]
    ldr x11, [sp, #48]
    str x20, [sp]
    stp x9, x10, [sp, #8]
    str x11, [sp, #24]
    ADR x9, count
    ldr w9, [x9]
    str x9, [sp, #32]
    CSTR x0, "level %d: blocks %016llx light %016llx quads %llx entities %d\n"
    bl _printf
    add w20, w20, #1
    cmp w20, #2
    b.ne 1b
    mov w0, w19
    bl _dim_enter
    ADR x0, pl                              ; and of him
    mov x1, #PL_SIZE
    bl _rt_hash64
    str x0, [sp]
    ADR x9, _dim_player
    ldr w9, [x9]
    str x9, [sp, #8]
    CSTR x0, "player %016llx in %d\n"
    bl _printf
    LEAVE
everyone:
    ADR x9, count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; only where he is time goes on: sand in the air falls there, and stays where it is in the other
ticks:
    CSTR x0, "minecraft:sand"
    bl _st_find
    mov w24, w0
    bl _st_rec
    ldrh w25, [x0, #ST_BLOCK]
    mov w20, #210                           ; its height, another one each time
2:  ADR x9, _dim_player
    ldr w21, [x9]
    mov w22, #0
3:  mov w0, w22
    bl _dim_enter
    mov w0, #3
    mov w1, w20
    mov w2, #5
    mov w3, w24
    bl _world_set_block
    ADR x0, _lvl_main
    mov w1, #3
    mov w2, w20
    mov w3, #5
    mov w4, w25
    mov w5, #2
    bl _lvl_schedule
    add w22, w22, #1
    cmp w22, #2
    b.ne 3b
    mov w0, w21                             ; the player's level in place again
    bl _dim_enter
    mov w22, #8
4:  mov w0, #1
    bl frames
    ADR x9, _lvl_sim                        ; as main.s in each tick
    stp wzr, wzr, [x9]
    mov w10, #5
    str w10, [x9, #8]
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _lvl_tick
    CKCALL _dim_tick
    subs w22, w22, #1
    b.ne 4b
    mov w22, #0
5:  mov w0, w22
    bl _dim_enter
    mov w0, #3
    mov w1, w20
    mov w2, #5
    bl _world_get_block
    cmp w0, w24
    cset w9, eq                             ; still there
    cmp w22, w21
    cset w10, ne
    cmp w9, w10
    cset x0, eq
    CHECK "time goes on where he is, and only there", x20
    add w22, w22, #1
    cmp w22, #2
    b.ne 5b
    mov w0, w21
    bl _dim_enter
    add w20, w20, #1
    cmp w20, #216
    b.eq leave
    eor w0, w21, #1
    mov w1, #SEEN
    CKCALL _dim_swap
    IS 0, "he goes", x20
    b 2b
step:                                       ; on the worker
    ADR x9, steps_left
    ldr w10, [x9]
    subs w10, w10, #1
    str w10, [x9]
    b.ne 1f
    bl _getpid
    mov w1, #9
    bl _kill
1:  ret
num:                                        ; (x0 name) -> w0 the number in the environment, or 0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _getenv
    cbz x0, 1f
    bl _atoi
1:  ldp x29, x30, [sp], #16
    ret
.section __TEXT,__cstring,cstring_literals
Lmode: .asciz "LVLMODE"
Lkill: .asciz "LVLKILL"
Lstepno: .asciz "LVLSTEP"
.zerofill __DATA,__bss,mode,4,2
.text
