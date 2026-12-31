; A level beside the player's that ticks (_dim_tick in dimension.s): sh test/lvljobs.sh OBJECTS dimtick
; In the Nether sand falls, TNT goes off, an orb and a mob appear, all at the place where the player stands in the overworld. The Nether
; has to change, and the player and their level may not. Then the same blast in the player's level, which has to reach them.
; Writes to build/t_dimtick/w. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.set G_PLAYER, 240                          ; of _ent_g
.set G_PLEVEL, 264
.set PV_SIZE, 192                           ; of _ai_player
.set SE_REST, 40                            ; of _spawn_env
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,to,DT_SIZE,4
.zerofill __DATA,__bss,marks,8,3            ; u16 the block of each dimension
.zerofill __DATA,__bss,mobs,12,2            ; u32 its animal
.zerofill __DATA,__bss,snap,64,3
.zerofill __DATA,__bss,used,8,3
.zerofill __DATA,__bss,count,4,2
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
    mov w4, #2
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


.zerofill __DATA,__bss,before,1024,4
.zerofill __DATA,__bss,after,1024,4
.zerofill __DATA,__bss,types,16,2           ; u32 tnt, blaze, pig
.zerofill __DATA,__bss,sand,4,2
.zerofill __DATA,__bss,posum,8,3
.zerofill __DATA,__bss,heard,4,2
hear:                                       ; stands for the sounds and events of the client
    ADR x9, heard
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
sum:                                        ; the entities of a level: where they are
    ldp x9, x10, [x0, #EN_POS]
    ldr x11, [x0, #EN_POS+16]
    ADR x12, posum
    ldr x13, [x12]
    ror x10, x10, #13
    ror x11, x11, #29
    add x9, x9, x10
    add x9, x9, x11
    add x13, x13, x9
    str x13, [x12]
    ret
; player(x0 where to, 1024 bytes): all that is the player's
player:
    ENTER
    mov x19, x0
    mov x1, #1024
    bl _bzero
    mov x0, x19
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    add x0, x19, #160
    ADR x1, _sv_vit
    mov x2, #VT_SIZE
    bl _memcpy
    add x0, x19, #160+VT_SIZE
    ADR x1, _ai_player
    mov x2, #PV_SIZE
    bl _memcpy
    add x19, x19, #160+VT_SIZE+PV_SIZE
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLAYER]
    ldr x11, [x9, #G_PLEVEL]
    stp x10, x11, [x19], #16
    ADR x9, _lvl_hooks
    ldp x10, x11, [x9, #56]
    stp x10, x11, [x19], #16
    ADR x9, _ai_world
    ldp x10, x11, [x9]
    stp x10, x11, [x19], #16
    ADR x9, _pt_off
    ldr w10, [x9]
    ADR x9, heard
    ldr w11, [x9]
    stp w10, w11, [x19], #8
    ADR x9, posum
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, sum
    mov x2, #0
    bl _ent_each
    ADR x9, posum
    ldr x10, [x9]
    str x10, [x19], #8
    LEAVE
; ticks(w0 how many): of the level beside the player's alone. The time goes on
ticks:
    ENTER
    mov w19, w0
1:  mov w0, #1
    bl frames
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    CKCALL _dim_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; kind(w0 dim, w1 type) -> w0 how many of it are there
kind:
    ENTER
    mov w19, w1
    bl _dim_enter
    mov w20, w0
    ADR x9, count
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, tally
    mov w2, w19
    bl _ent_each
    mov w0, w20
    bl _dim_enter
    ADR x9, count
    ldr w0, [x9]
    LEAVE
; spawn(w0 dim, w1 type) -> x0: where the player stands
spawn:
    ENTER
    mov w19, w1
    bl _dim_enter
    mov w20, w0
    ADR x9, pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ADR x0, _lvl_main
    mov w1, w19
    bl _ent_spawn
    mov x21, x0
    mov w0, w20
    bl _dim_enter
    mov x0, x21
    LEAVE
.macro UNTOUCHED name
    ADR x0, after
    bl player
    ADR x0, before
    ADR x1, after
    mov x2, #1024
    bl _memcmp
    mov w20, w0
    IS 0, "the player is untouched: \name"
    SAME "\name"
.endm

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
    CSTR x0, "dimtick: SKIP, no build/pack\n"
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
    CSTR x0, "chmod -R u+w build/t_dimtick/w 2>/dev/null; rm -rf build/t_dimtick/w"
    bl _system
    CSTR x0, "build/t_dimtick/w"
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
    mov w2, #GM_SURVIVAL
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



    ADR x19, types
.irp n, tnt, blaze, pig
    CSTR x0, "minecraft:\n"
    bl _ent_find
    str w0, [x19], #4
.endr
    CSTR x0, "minecraft:sand"
    bl _st_find
    ADR x9, sand
    str w0, [x9]
    mov w0, #0
    bl mark
.irp d, 1, 0
    mov w0, #\d
    bl go
.if \d
    mov w0, #\d
    bl mark
.endif
.endr
    ADR x9, pl                              ; next to the marks, high above everything else
    mov x10, #201
    scvtf d1, x10
    str d1, [x9, #PL_POS+8]
    ADR x9, _lvl_main                       ; so that what hurts would hurt
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov w0, #100
    bl frames
    bl _stream_settle
    mov w0, #1
    bl near
    ADR x9, _lvl_hooks
    ADR x10, hear
    stp x10, x10, [x9, #56]
    bl _al_player
    mov w0, #0
    bl shot
    ADR x0, before
    bl player

    ; sand falls from 206 onto the mark at 200: a scheduled tick, then an entity that moves, lands and is a block again
    mov w0, #1
    bl _dim_enter
    ADR x0, _lvl_main
    mov w1, #3
    mov w2, #206
    mov w3, #3
    ADR x9, sand
    ldr w4, [x9]
    mov w5, #UPD_ALL
    bl _lvl_set
    mov w0, #0
    bl _dim_enter
    mov w0, #60
    bl ticks
    IN 1, 0, 206
    IS 0, "the sand is gone from where it was"
    IN 1, 0, 201
    ADR x9, sand
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "and lies on the mark", #0
    IN 0, 0, 201
    IS 0, "but not at home"
    UNTOUCHED "sand"

    ; an orb and a blaze where the player stands
    mov w0, #1
    bl _dim_enter
    ADR x9, pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ADR x0, _lvl_main
    mov w1, #7
    bl _xp_spawn
    mov w0, #0
    bl _dim_enter
    mov w0, #1
    ADR x9, types
    ldr w1, [x9, #4]
    bl spawn
    cmp x0, #0
    cset x0, ne
    CHECK "a blaze", #0
    mov w0, #60
    bl ticks
    mov w0, #1
    ADR x9, types
    ldr w1, [x9, #4]
    bl kind
    IS 1, "it is there after its ticks"
    UNTOUCHED "an orb and a blaze"

    ; a pig that carries a blaze there: at home nobody finds either, and they may not be parted for it
    mov w0, #1
    ADR x9, types
    ldr w1, [x9, #8]
    bl spawn
    ldr w21, [x0, #EN_ID]
    mov w0, #1
    ADR x9, types
    ldr w1, [x9, #4]
    bl spawn
    ldr w22, [x0, #EN_ID]
    mov w0, #1
    bl _dim_enter
    mov w0, w21
    mov w1, w22
    bl _veh_link
    IS 1, "the blaze sits on the pig"
    mov w0, #0
    bl _dim_enter
    mov w23, #20
1:  bl _veh_after
    mov w0, #1
    bl ticks
    subs w23, w23, #1
    b.ne 1b
    mov w0, #1
    bl _dim_enter
    mov w0, w22
    bl _veh_of
    mov w23, w0
    mov w0, #0
    bl _dim_enter
    cmp w23, w21
    cset x0, eq
    CHECK "and still does after 20 ticks of both levels", #0
    ; the pig goes three blocks further: its rider follows when its own level ticks, not when the player's does
    mov w0, w21
    bl _ent_by_id
    mov x24, x0
    mov w0, w22
    bl _ent_by_id
    mov x25, x0
    mov w0, #1
    bl _dim_enter
    ldr d0, [x24, #EN_POS]
    fmov d1, #3.0
    fadd d0, d0, d1
    str d0, [x24, #EN_POS]
    mov x0, x24
    bl _ent_moved
    mov w0, #0
    bl _dim_enter
    ldr x26, [x25, #EN_POS]
    bl _veh_after
    ldr x9, [x25, #EN_POS]
    cmp x9, x26
    cset x0, eq
    CHECK "the player's level leaves the rider alone", #0
    mov w0, #1
    bl ticks
    ldr x9, [x25, #EN_POS]
    cmp x9, x26
    cset x0, ne
    CHECK "its own takes it along", #0
    UNTOUCHED "riders"

    ; TNT there
    mov w0, #1
    ADR x9, types
    ldr w1, [x9]
    bl spawn
    mov w0, #100
    bl ticks
    mov w0, #1
    ADR x9, types
    ldr w1, [x9]
    bl kind
    IS 0, "the TNT is gone"
    IN 1, 0, 201
    IS 0, "and the sand with it"
    IN 0, 0, 200
    ADR x9, marks
    ldrh w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "the mark at home stands", #0
    UNTOUCHED "TNT"

    ; the same at home reaches the player: otherwise the above would prove nothing
    bl _al_player
    mov w0, #0
    ADR x9, types
    ldr w1, [x9]
    bl spawn
    mov w19, #100
1:  ADR x0, _lvl_main
    bl _ent_tick_all
    subs w19, w19, #1
    b.ne 1b
    ADR x0, after
    bl player
    ldr s0, [x0]
    ADR x9, before
    ADR x10, after
    ldr w11, [x9, #160+VT_HEALTH]
    ldr w12, [x10, #160+VT_HEALTH]
    cmp w11, w12
    cset x0, ne
    CHECK "TNT at home hurts the player", #0
    ADR x9, heard
    ldr w0, [x9]
    cmp w0, #0
    cset x0, ne
    CHECK "and is heard", #0

    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "dropped"
    mov x0, #0
    bl _fflush
    CSTR x0, "dimtick"
    bl _t_done
9:  LEAVE
