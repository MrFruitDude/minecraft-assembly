; Chunk tickets (ticket.s): sh test/lvljobs.sh OBJECTS ticket
; How far one reaches, how long it lasts and what starts it anew, what ticks around it, its file, and a level that goes on because of one
; while the player is elsewhere, and is dropped when the last one ends. Then who goes to another dimension while the player stays: there at once.
; The numbers are those of Horizon's ticket_levels/tests.rs.
; Writes to build/t_ticket/w. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.include "portal.inc"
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

.zerofill __DATA,__bss,sand,4,2
.zerofill __DATA,__bss,falling,4,2
.zerofill __DATA,__bss,height,8,3
; reach(w0 cx, w1 cz, w2 what it has to be)
reach:
    ENTER
    mov w19, w0
    mov w20, w2
    mov w2, w1
    mov w1, w0
    CKCALL _tkt_reach
    cmp w0, w20
    cset x0, eq
    CHECK "the level of a chunk", x19
    LEAVE
.macro REACH x, z, v
    mov w0, #\x
    mov w1, #\z
    mov w2, #\v
    bl reach
.endm
.macro ADD x, z, k
    mov w0, #\x
    mov w1, #\z
    mov w2, #\k
    CKCALL _tkt_add
    IS 0, "a ticket", #\x
.endm
; pass(w0 how many): the time of the tickets in place
pass:
    ENTER
    mov w19, w0
1:  CKCALL _tkt_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
.macro PASS n
    mov w0, #\n
    bl pass
.endm
; there(w0 dim, w1 cx, w2 cz, w3 r) -> w0 1: that chunk is lit and those up to r around it are in memory
there:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    bl _dim_enter
    mov w25, w0
    tbnz w25, #31, 7f
    ADR x24, _lvl_main
    mov w26, #0
    mov x0, x24
    mov w1, w19
    mov w2, w20
    bl _lvl_chunk
    cbz x0, 5f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 5f
    neg w22, w21
1:  neg w23, w21
2:  mov x0, x24
    add w1, w19, w23
    add w2, w20, w22
    bl _lvl_chunk
    cbz x0, 5f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 5f
    add w23, w23, #1
    cmp w23, w21
    b.le 2b
    add w22, w22, #1
    cmp w22, w21
    b.le 1b
    mov w26, #1
5:  mov w0, w25
    bl _dim_enter
    mov w0, w26
    LEAVE
7:  mov w0, #0
    LEAVE
; await(w0 dim, w1 cx, w2 cz, w3 r): frames until it is so
await:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, #800
1:  mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl there
    cbnz w0, 2f
    mov w0, #5
    bl frames
    subs w23, w23, #1
    b.ne 1b
2:  cmp w23, #0
    cset x0, ne
    CHECK "the chunks around a ticket come", x20
    cbnz w23, 9f
    CSTR x0, "ticket"                       ; all that follows would wait as long
    bl _t_done
    bl _exit
9:  LEAVE
.macro AWAIT d, x, z, r
    mov w0, #\d
    mov w1, #\x
    mov w2, #\z
    mov w3, #\r
    bl await
.endm
one:
    mov w0, #1
    ret
; beside() -> w0 1: another level than the player's is loaded
beside:
    ADR x0, one
    mov w1, #0
    mov w2, #0
    b _dim_each
; gone(): frames until none is
gone:
    ENTER
    mov w19, #400
1:  mov w0, #5
    bl frames
    bl beside
    cbz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  bl beside
    IS 0, "the level is dropped when its last ticket is gone"
    LEAVE
fall:                                       ; the falling block in chunk w1 of x
    ADR x9, falling
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w10, w9
    b.ne 1f
    ldr d0, [x0, #EN_POS]
    fcvtms w9, d0
    asr w9, w9, #4
    cmp w9, w1
    b.ne 1f
    ldr x10, [x0, #EN_POS+8]
    ADR x9, height
    str x10, [x9]
1:  ret
; sandy(w0 cx) -> w0 2 the sand at 206 there is a block, 1 it is an entity that has not moved, 0 it fell
sandy:
    ENTER
    mov w19, w0
    lsl w0, w19, #4
    add w0, w0, #3
    mov w1, #206
    mov w2, #3
    bl _world_get_block
    ADR x9, sand
    ldr w9, [x9]
    cmp w0, w9
    mov w0, #2
    b.eq 9f
    ADR x20, height
    str xzr, [x20]
    ADR x0, _lvl_main
    ADR x1, fall
    mov x2, x19
    mov w2, w19
    bl _ent_each
    ldr d0, [x20]
    mov x9, #206
    scvtf d1, x9
    fcmp d0, d1
    cset w0, eq
9:  LEAVE
; put(w0 cx): sand at 206 there, in the level in place
put:
    ENTER
    lsl w1, w0, #4
    add w1, w1, #3
    ADR x0, _lvl_main
    mov w2, #206
    mov w3, #3
    ADR x9, sand
    ldr w4, [x9]
    mov w5, #UPD_ALL
    bl _lvl_set
    LEAVE
; time(w0 how many): ticks of the player's level
time:
    ENTER
    mov w19, w0
1:  ADR x0, _lvl_main
    ldr x10, [x0, #LVL_TIME]
    add x10, x10, #1
    str x10, [x0, #LVL_TIME]
    bl _ent_tick_all
    ADR x0, _lvl_main
    bl _lvl_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; ticks(w0 how many): of the other levels alone. The time goes on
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
.macro TICKS n
    mov w0, #\n
    bl ticks
.endm
; at(w0 dim, x1 fn(w0), w2 arg) -> what fn says with that level in place
at:
    ENTER
    mov x19, x1
    mov w20, w2
    bl _dim_enter
    mov w21, w0
    mov w0, w20
    blr x19
    mov w22, w0
    mov w0, w21
    bl _dim_enter
    mov w0, w22
    LEAVE
.macro AT d, fn, a=0
    mov w0, #\d
    ADR x1, \fn
    mov w2, #\a
    bl at
.endm
level00:                                    ; -> w0 that of the chunk 0, 0
    mov w1, #0
    mov w2, #0
    b _tkt_reach

.set E_PCOOL, 1016              ; entity.s
; enters(): the pig there stands in a portal now, as if it had just come in
enters:
    ENTER
    ADR x0, _lvl_main
    ADR x1, note
    mov x2, #0
    bl _ent_each
    ADR x9, noted
    ldr x19, [x9]
    str wzr, [x19, #E_PCOOL]
    CSTR x0, "minecraft:nether_portal"
    bl _st_find
    mov w3, w0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_set_block
    LEAVE
; stay30(): the chunk 30, 0 of the level in place ticks for 300 ticks
stay30:
    mov w0, #30
    mov w1, #0
    mov w2, #TKK_PORTAL
    b _tkt_add
; shot30(w0 its place in shots): one of the player's in the level in place, falling onto the ground there
shot30:
    ENTER
    mov w19, w0
    ADR x9, shots
    ldr w1, [x9, w19, uxtw #2]
    ADR x0, _lvl_main
    mov w9, #30*16 + 8
    scvtf d0, w9
    mov w9, #100
    scvtf d1, w9
    fmov d2, #8.5
    bl _ent_spawn
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    str w9, [x0, #EN_OWNER]
    fmov d0, #-1.0
    str d0, [x0, #EN_VEL+8]
    ADR x9, noted
    str x0, [x9]
    mov w0, #0
    LEAVE
; hangs50(): a pearl of the player's in chunk 50, 0 that does not move
hangs50:
    ENTER
    mov w0, #0
    bl shot30
    ADR x9, noted
    ldr x0, [x9]
    mov w9, #50*16 + 8
    scvtf d0, w9
    str d0, [x0, #EN_POS]
    str d0, [x0, #EN_PREV]
    str xzr, [x0, #EN_VEL+8]
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_NOGRAV
    str w9, [x0, #EN_FLAGS]
    bl _ent_moved
    LEAVE
far:                                        ; counts the pearls beyond the chunk 64, 0, and has them gone
    ldr w9, [x0, #EN_TYPE]
    ADR x10, shots
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    ldr d0, [x0, #EN_POS]
    mov w9, #65*16
    scvtf d1, w9
    fcmp d0, d1
    b.lt 1f
    ADR x9, count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b _ent_remove
1:  ret
level50:
    mov w1, #50
    mov w2, #0
    b _tkt_reach
disown:                                     ; the pearls are nobody's
    ldr w9, [x0, #EN_TYPE]
    ADR x10, shots
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    str wzr, [x0, #EN_OWNER]
1:  ret
; shotpig(): an arrow of the player's falls onto a pig there. pighurt() -> w0 1: it hurt one
shotpig:
    ENTER
    mov w0, #30*16 + 8
    bl pig
    mov x19, x0
    mov w9, #100
    scvtf d0, w9
    str d0, [x0, #EN_POS+8]
    str d0, [x0, #EN_PREV+8]
    bl _ent_moved
    mov w0, #1
    bl shot30
    ADR x9, noted
    ldr x0, [x9]
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    fmov d0, x10
    fmov d1, #3.0
    fadd d0, d0, d1
    fmov d1, #2.0
    str d1, [x0, #EN_EXTRA+16]              ; PJ_BASE
    str x9, [x0, #EN_POS]
    str d0, [x0, #EN_POS+8]
    str x11, [x0, #EN_POS+16]
    bl _ent_moved
    LEAVE
hurt:
    ADR x9, mobs
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ldp s0, s1, [x0, #EN_HEALTH]            ; and EN_MAXHP
    fcmp s0, s1
    b.pl 1f
    ADR x9, count
    mov w10, #1
    str w10, [x9]
1:  ret
pighurt:
    ENTER
    ADR x19, count
    str wzr, [x19]
    ADR x0, _lvl_main
    ADR x1, hurt
    mov x2, #0
    bl _ent_each
    ldr w0, [x19]
    LEAVE
; shots30(w0 its place in shots) -> w0 how many of them are in the level in place
shots30:
    ENTER
    ADR x9, shots
    ldr w2, [x9, w0, uxtw #2]
    ADR x19, count
    str wzr, [x19]
    ADR x0, _lvl_main
    ADR x1, tally
    bl _ent_each
    ldr w0, [x19]
    LEAVE
.zerofill __DATA,__bss,shots,8,2        ; types: ender_pearl, arrow
; listed_on_disk() -> w0 1: the list of those on their way has somebody. Without anybody it is some 50 bytes
listed_on_disk:
    ENTER
    CSTR x0, "build/t_ticket/w/data/horizon_portal_arrivals.dat"
    mov w1, #0
    bl _open
    mov w19, w0
    mov x1, #0
    mov w2, #2
    bl _lseek
    mov x20, x0
    mov w0, w19
    bl _close
    cmp x20, #100
    cset w0, gt
    LEAVE
; pigs() -> w0 how many are in the level in place
pigs:
    ENTER
    ADR x19, count
    str wzr, [x19]
    ADR x0, _lvl_main
    ADR x1, tally
    ADR x9, mobs
    ldr w2, [x9]
    bl _ent_each
    ldr w0, [x19]
    LEAVE
; pig(w0 x): one more there at 80, 6
pig:
    ENTER
    scvtf d0, w0
    ADR x9, mobs
    ldr w1, [x9]
    ADR x0, _lvl_main
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    bl _ent_spawn
    LEAVE
; send(x0 EN*, w1 dim, w2 x): _dim_send to x, 80, 6
send:
    ENTER
    mov x21, x0
    ADR x20, to
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    stp xzr, xzr, [x20, #32]
    stp w1, wzr, [x20]
    scvtf d0, w2
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    stp d0, d1, [x20, #DT_POS]
    str d2, [x20, #DT_POS+16]
    mov x0, x21
    mov x1, x20
    CKCALL _dim_send
    IS 0, "somebody leaves", #0
    LEAVE
; whole(w0 how many): whole ticks, of all levels
whole:
    ENTER
    mov w19, w0
1:  mov w0, #1
    bl frames
    ADR x0, _lvl_main
    ldr x10, [x0, #LVL_TIME]
    add x10, x10, #1
    str x10, [x0, #LVL_TIME]
    CKCALL _pe_tick
    ADR x0, _lvl_main
    bl _ent_tick_all
    ADR x0, _lvl_main
    bl _lvl_tick
    CKCALL _dim_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
.zerofill __DATA,__bss,noted,8,3
note:                                       ; a pig
    ADR x9, mobs
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ADR x9, noted
    str x0, [x9]
1:  ret
ticketed:                                   ; -> w0 the level of the chunk where the pig stands, or one beside it
    ENTER
    ADR x0, _lvl_main
    ADR x1, note
    mov x2, #0
    bl _ent_each
    ADR x9, noted
    ldr x9, [x9]
    ldr d0, [x9, #EN_POS]
    ldr d1, [x9, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    asr w1, w1, #4
    asr w2, w2, #4
    bl _tkt_reach
    and w0, w0, #~1                         ; 30, and 31 where the pig has gone into the next chunk
    LEAVE
; landed(): ticks until nobody is on the way
landed:
    ENTER
    mov w19, #600
1:  mov w0, #1
    bl whole
    CKCALL _pe_want
    cbz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  cmp w19, #0
    cset x0, ne
    CHECK "they are there without the player", x19
    LEAVE
; empty(): ticks until no other level is loaded, and it stays so
empty:
    ENTER
    mov w19, #600
1:  mov w0, #1
    bl whole
    bl beside
    cbz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  mov w0, #30
    bl whole
    bl beside
    IS 0, "the level is dropped once everybody is there"
    LEAVE
; stranger(): the list of those on the way has one of a kind that nobody knows
stranger:
    ENTER 64
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "arrivals"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    mov x0, x19
    CSTR x1, "dimension"
    CSTR x2, "minecraft:the_nether"
    bl _nbtw_string
.irp k, x, y, z, end
    mov x0, x19
    CSTR x1, "\k"
    mov x2, #1
    bl _nbtw_int
.endr
    mov x0, x19
    CSTR x1, "entity"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "id"
    CSTR x2, "somebody:else"
    bl _nbtw_string
.rept 3
    mov x0, x19
    bl _nbtw_end
.endr
    ldp x0, x1, [x19]
    add x2, sp, #48
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x20, x0
    CSTR x0, "build/t_ticket/w/data/horizon_portal_arrivals.dat"
    CSTR x1, "w"
    bl _fopen
    mov x21, x0
    mov x0, x20
    mov x1, #1
    ldr x2, [sp, #48]
    mov x3, x21
    bl _fwrite
    mov x0, x21
    bl _fclose
    LEAVE

; foreign(): the file of the dimension in place gets two tickets that are not ours
.macro ENTRY type, lv, x, z
    mov x0, x19
    CSTR x1, "type"
    CSTR x2, "\type"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "level"
    mov x2, #\lv
    bl _nbtw_int
    mov w9, #\x
    mov w10, #\z
    stp w9, w10, [sp, #32]
    mov x0, x19
    CSTR x1, "chunk_pos"
    add x2, sp, #32
    mov w3, #2
    bl _nbtw_ints
    mov x0, x19
    bl _nbtw_end
.endm
foreign:
    ENTER 48
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "tickets"
    mov w2, #10
    mov w3, #2
    bl _nbtw_list
    ENTRY "minecraft:forced", 31, 5, -6
    ENTRY "somebody:else", 20, 7, 8
    mov x0, x19
    bl _nbtw_end
    CSTR x0, "chunk_tickets"
    mov x1, x19
    CKCALL _save_dimdat_write
    IS 0, "a file with the tickets of others"
    mov x0, x19
    bl _nbtw_free
    LEAVE
; listed(w0 n) -> w0 how many tickets are in the file of the dimension in place; the first one's x + 100 * how many ints in w0's upper half
listed:
    ENTER 208
    mov x0, sp
    CSTR x1, "chunk_tickets"
    CKCALL _save_dimdat_read
    mov x19, x0
    mov w20, #-1
    cbz x0, 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "tickets"
    bl _nbtr_get
    cmp w0, #9
    b.ne 8f
    ldr w20, [sp, #48+20]
    cbz w20, 8f
    add x0, sp, #96                         ; the first is still the forced one
    add x1, sp, #48
    bl _nbtr_iter
    add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "chunk_pos"
    bl _nbtr_get
    cmp w0, #11
    b.ne 7f
    ldr x9, [sp, #48]
    ldp w9, w10, [x9]
    rev w9, w9
    rev w10, w10
    cmp w9, #5
    b.ne 7f
    cmn w10, #6
    b.eq 8f
7:  mov w20, #-2
8:  mov x0, x19
    bl _free
9:  mov w0, w20
    LEAVE
arrivals:                                   ; -> w0 1: the list of those on their way is on disk
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "build/t_ticket/w/data/horizon_portal_arrivals.dat"
    mov w1, #0
    bl _access
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
save_here:
    ADR x0, _lvl_main
    mov w1, #1
    b _ew_save

FN _main
    ENTER 32
    CSTR x0, "DIM_OPEN"                     ; closed to players otherwise
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    mov w0, #160
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "ticket: SKIP, no build/pack\n"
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
    CSTR x0, "chmod -R u+w build/t_ticket/w 2>/dev/null; rm -rf build/t_ticket/w"
    bl _system
    CSTR x0, "build/t_ticket/w"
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



    CSTR x0, "minecraft:sand"
    bl _st_find
    ADR x9, sand
    str w0, [x9]
    CSTR x0, "minecraft:falling_block"
    bl _ent_find
    ADR x9, falling
    str w0, [x9]
    mov w0, #0
    bl mark

    ; an ender pearl's: its chunk ticks entities, the ones around it blocks, the next are loaded. 40 ticks and one more, and only those
    ; with its chunks there
    REACH 100, -7, 255
    ADD 100, -7, TKK_PEARL
    REACH 100, -7, 31
    REACH 101, -6, 32
    REACH 102, -7, 33
    REACH 103, -7, 255
    PASS 50
    REACH 100, -7, 31
    AWAIT 0, 100, -7, 2
    PASS 40
    REACH 100, -7, 31
    PASS 1
    REACH 100, -7, 255
    ADD 100, -7, TKK_PEARL                  ; the time begins anew
    AWAIT 0, 100, -7, 2
    PASS 20
    ADD 100, -7, TKK_PEARL
    PASS 40
    REACH 100, -7, 31
    PASS 1
    REACH 100, -7, 255
    mov w19, #400                           ; and its chunks go
1:  mov w0, #5
    bl frames
    mov w0, #0
    mov w1, #100
    mov w2, #-7
    mov w3, #0
    bl there
    cbz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  IS 0, "the chunks of a ticket that ended are gone"

    ; a portal's, with a pearl's on the same chunk: each has its own time
    ADD 40, 0, TKK_PORTAL
    ADD 40, 0, TKK_PEARL
    REACH 40, 0, 30
    REACH 41, -1, 31
    REACH 42, 2, 32
    REACH 43, 0, 33
    REACH 44, 0, 255
    AWAIT 0, 40, 0, 3
    PASS 41
    REACH 40, 0, 30
    PASS 259
    REACH 43, 0, 33
    PASS 1
    REACH 40, 0, 255

    ; more than fit into the first piece of memory, on two sides; the last ones first
    mov w19, #40
3:  add w0, w19, #1000
    mov w1, w19
    mov w2, #TKK_PEARL
    CKCALL _tkt_add
    subs w19, w19, #1
    b.ne 3b
    REACH 1040, 40, 31
    REACH 1001, 1, 31
    REACH 1041, 41, 32
    CKCALL _tkt_clear
    REACH 1040, 40, 255
    mov w0, #0                              ; clear is for a level that goes: here its areas have to be given back
4:  mov w20, w0
    add w0, w0, #9
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _stream_area
    add w0, w20, #1
    cmp w0, #40
    b.lo 4b

    ; what happens around one, far from the player: sand hangs in the air in its own chunk and in the next three. A scheduled tick lets it
    ; go in the first three, and it falls only where entities tick
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w9, w9, #4
    asr w10, w10, #4
    ADR x11, _lvl_sim                       ; as main.s
    stp w9, w10, [x11]
    mov w9, #10
    str w9, [x11, #8]
    ADD 40, 0, TKK_PORTAL
    AWAIT 0, 40, 0, 3
.irp c, 40, 41, 42, 43
    mov w0, #\c
    bl put
.endr
    mov w0, #0
    bl put
    mov w0, #5
    bl time
    mov w0, #20
    bl frames
    mov w0, #5
    bl time
    mov w0, #0
    bl sandy
    IS 0, "sand falls where the player is"
    mov w0, #40
    bl sandy
    IS 0, "and in the chunk of the ticket"
    mov w0, #41
    bl sandy
    IS 0, "and in the next"
    mov w0, #42
    bl sandy
    IS 1, "two away the block goes, but the entity rests"
    mov w0, #43
    bl sandy
    IS 2, "three away nothing happens"
    mov w0, #42
    lsl w1, w0, #4
    mov w2, #3
    CKCALL _lvl_rests
    IS 1, "an entity two away rests"
    mov w1, #20
    mov w2, #3
    CKCALL _lvl_rests
    IS 0, "but none near the player"

    ; another dimension goes on because of one, and only as long as that. Its file keeps what others wrote
    mov w0, #1
    bl go
    mov w0, #1
    bl mark
    bl foreign
    ADD 0, 0, TKK_PORTAL
    AWAIT 1, 0, 0, 3
    PASS 10                                 ; 290 left
    mov w0, #0
    bl go
    mov w0, #0
    bl shot
    mov w0, #20
    bl frames
    bl beside
    IS 1, "the Nether is there again, for its ticket"
    AT 1, listed
    IS 3, "its ticket was saved, and the others with it"
    AT 1, level00
    IS 30, "it has its level"
    AWAIT 1, 0, 0, 3
    AT 1, put, 0
    AT 1, put, 2
    TICKS 60
    IN 1, 0, 201
    ADR x9, sand
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "sand falls there while the player is at home", #0
    AT 1, sandy, 2
    IS 1, "but not at the rim"
    IN 1, 1, 0
    IS 1, "its animal is there"
    TICKS 230
    AT 1, level00
    IS 30, "after 300 ticks in all it still goes on"
    TICKS 1
    AT 1, level00
    IS 255, "after one more it does not"
    bl gone
    SAME "a level that went on beside it"
    mov w0, #1
    CKCALL _tkt_saved
    IS 0, "its file has no ticket of ours left"
    mov w0, #1
    bl _dim_as
    mov w19, w0
    bl listed
    mov w20, w0
    mov w0, w19
    bl _dim_as
    mov w0, w20
    IS 2, "but those of others"
    mov w0, #50
    bl frames
    bl beside
    IS 0, "and it stays away"

    ; a ticket stays with its level on the player's way there and back, with the time it has left. Who is on the way to a third dimension
    ; is on disk only together with the level that was left
    ADD 0, 0, TKK_PORTAL
    AWAIT 0, 0, 0, 3
    PASS 100                                ; 200 left
    mov w0, #1
    bl go
    mov w1, #0
    mov w2, #0
    CKCALL _tkt_reach
    IS 255, "it does not come along"
    IN 1, 0, 201
    ADR x9, sand
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "the sand that fell was saved", #0
    mov w0, #20
    bl frames
    AWAIT 0, 0, 0, 3
    TICKS 50                                ; 150 left
    mov w0, #1
    ADR x9, mobs
    ldr w1, [x9, #4]
    ADR x0, _lvl_main
    fmov d0, #6.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    bl _ent_spawn
    ADR x20, to
    mov w9, #2
    stp w9, wzr, [x20]
    mov x1, x20
    CKCALL _dim_send
    IS 0, "somebody leaves for the End"
    bl arrivals
    IS 0, "the list is not on disk"
    AT 0, save_here
    IS 0, "the other level is saved"
    bl arrivals
    IS 1, "and with it the player's, which somebody left, and the list"
    mov w0, #0
    bl go
    REACH 0, 0, 30
    AWAIT 0, 0, 0, 3
    PASS 150
    REACH 0, 0, 30
    PASS 1
    REACH 0, 0, 255
    mov w0, #60                             ; the End was wanted for who left for it
    bl whole
    bl empty

    ; the player stays at home. A pig goes to where nobody was yet in the Nether: that is loaded for it, and only for as long
    bl pigs
    mov w28, w0
    mov w0, #7
    bl pig
    mov w1, #1
    mov w2, #30*16 + 6
    bl send
    bl pigs
    cmp w0, w28
    cset x0, eq
    CHECK "it has left", #0
    CKCALL _pe_want
    IS 2, "somebody is on the way to the Nether"
    bl landed
    bl beside
    IS 1, "the Nether is loaded for it"
    AT 1, pigs
    IS 1, "there it is"
    bl empty
    mov w0, #1
    CKCALL _dim_load
    mov w0, #1
    mov w1, #8
    mov w2, #30
    mov w3, #0
    mov w4, #1
    CKCALL _dim_area
    AWAIT 1, 30, 0, 1
    mov w0, #60
    bl frames
    AT 1, pigs
    IS 1, "it was saved there, once"

    ; from there back home: the player's level has ticked already, and has it at the end of the same tick
    mov w0, #1
    bl _dim_enter
    ADR x0, _lvl_main
    ADR x1, note
    mov x2, #0
    bl _ent_each
    ADR x9, noted
    ldr x0, [x9]
    mov w1, #0
    mov w2, #8
    bl send
    mov w0, #0
    bl _dim_enter
    CKCALL _dim_tick
    bl pigs
    add w9, w28, #1
    cmp w0, w9
    cset x0, eq
    CHECK "back home within the tick", #0
    AT 1, pigs
    IS 0, "and no longer there"
    mov w0, #1
    mov w1, #8
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _dim_area
    mov w0, #1
    mov w1, #0
    CKCALL _dim_drop
    IS 0, "dropped"

    ; the dimension does not open: they wait, and it is tried again
    mov w0, #7
    bl pig
    mov w1, #1
    mov w2, #30*16 + 6
    bl send
    CSTR x0, "DIM_OPEN"
    CSTR x1, "0"
    mov w2, #1
    bl _setenv
    mov w0, #30
    bl whole
    bl beside
    IS 0, "a dimension that is closed is not loaded"
    CKCALL _pe_want
    IS 2, "they wait"
    AT 0, save_here
    bl listed_on_disk
    IS 1, "on disk as well"
    CSTR x0, "DIM_OPEN"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    bl landed
    AT 1, pigs
    IS 1, "tried again"
    AT 0, save_here
    bl listed_on_disk
    IS 0, "who has landed is not on the list on disk any more"
    bl empty

    ; what the player shot lands there
    CSTR x0, "minecraft:ender_pearl"
    bl _ent_find
    ADR x9, shots
    str w0, [x9]
    CSTR x0, "minecraft:arrow"
    bl _ent_find
    ADR x9, shots
    str w0, [x9, #4]
    mov w0, #1
    CKCALL _dim_load
    AT 1, stay30
    AWAIT 1, 30, 0, 2
    mov w19, #60                            ; one in twenty makes an endermite
1:  AT 1, shot30, 0
    mov w0, #1
    bl whole
    subs w19, w19, #1
    b.ne 1b
    mov w0, #60
    bl whole
    AT 1, shots30, 0
    IS 0, "the pearls have landed"
    ADR x9, _dim_to
    ldr w0, [x9]
    IS 1, "they take the player to the Nether"
    ADR x9, _dim_to
    ldr d0, [x9, #DT_POS]
    fcvtms w0, d0
    asr w0, w0, #4
    IS 30, "to where the last one was"
    ADR x9, _dim_hurt
    ldr w0, [x9]
    IS 1, "which will hurt"
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    fcvtms w0, d0
    IS 4, "until then he is where he was"
    ADR x9, _port_cool
    ldr w0, [x9]
    IS 0, "a portal takes him at once"
    AT 1, shot30, 0
    ADR x9, noted
    ldr x9, [x9]
    mov w10, #200
    str w10, [x9, #E_PCOOL]
    mov w0, #60
    bl whole
    ADR x9, _port_cool
    ldr w0, [x9]
    str wzr, [x9]
    IS 10, "but not when the pearl has just come out of one"
    CKCALL _dim_forget
    ADR x9, _dim_to
    str wzr, [x9]
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    AT 1, shot30, 0
    mov w0, #60
    bl whole
    ADR x9, _bg_sleeping
    str wzr, [x9]
    AT 1, shots30, 0
    IS 0, "one lands while he sleeps"
    ADR x9, _dim_to
    ldr w0, [x9]
    IS 0, "and lets him sleep"
    AT 1, shotpig
    mov w0, #20
    bl whole
    AT 1, pighurt
    IS 1, "his arrow hurts a pig there"
    mov w0, #300
    bl whole
    bl empty

    ; one that flies takes its ticket along from chunk to chunk
    ADD 60, 0, TKK_PORTAL
    AWAIT 0, 60, 0, 2
    bl hangs50
    ADR x9, noted
    ldr x19, [x9]
    mov w9, #60*16 + 8
    scvtf d0, w9
    str d0, [x19, #EN_POS]
    str d0, [x19, #EN_PREV]
    fmov d0, #2.0
    str d0, [x19, #EN_VEL]
    mov w9, #200
    scvtf d0, w9
    str d0, [x19, #EN_POS+8]
    str d0, [x19, #EN_PREV+8]
    mov x0, x19
    bl _ent_moved
    ADR x9, count
    str wzr, [x9]
    mov w19, #600                           ; it waits where the next chunk is not there yet
1:  mov w0, #1
    bl whole
    ADR x0, _lvl_main
    ADR x1, far
    mov x2, #0
    bl _ent_each
    ADR x9, count
    ldr w0, [x9]
    cbnz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  IS 1, "a pearl flies on through chunks nobody is near"

    ; a pearl that hangs in the air keeps its chunk going, also when the player goes elsewhere
    ADD 50, 0, TKK_PORTAL
    AWAIT 0, 50, 0, 2
    bl hangs50
    mov w0, #2
    bl whole
    REACH 50, 0, 30
    mov w0, #320
    bl whole
    REACH 50, 0, 31
    mov w0, #1
    bl go
    mov w0, #20
    bl frames
    bl beside
    IS 1, "the overworld goes on for the pearl"
    AWAIT 0, 50, 0, 1
    mov w0, #100
    bl whole
    AT 0, level50
    IS 31, "and its chunk ticks there"
    mov w0, #0
    bl go
    mov w0, #2                              ; it is asked for with a tick
    bl whole
    AWAIT 0, 50, 0, 1
    mov w0, #60
    bl whole
    REACH 50, 0, 31
    AT 0, shots30, 0
    IS 1, "it is still there, once"
    CKCALL _tkt_save
    mov w0, #0
    CKCALL _tkt_saved
    IS 1, "it is remembered while the world is open"
    CKCALL _tkt_left
    mov w0, #0
    CKCALL _tkt_saved
    IS 0, "and not after it"
    ; somebody else's gets no ticket
    CKCALL _tkt_clear
    bl hangs50
    mov w0, #9
    bl pig
    ldr w19, [x0, #EN_ID]
    ADR x9, noted
    ldr x0, [x9]
    str w19, [x0, #EN_OWNER]
    CKCALL _pe_flew
    REACH 50, 0, 255
    ADR x9, noted
    ldr x0, [x9]
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    str w9, [x0, #EN_OWNER]
    CKCALL _pe_flew
    REACH 50, 0, 31
    ADR x0, _lvl_main
    ADR x1, disown
    mov x2, #0
    bl _ent_each
    mov w0, #41
    bl whole
    REACH 50, 0, 255

    ; a real portal, far from the player where only a ticket ticks: who stands in one where nothing ticks does not go
    ADD 40, 0, TKK_PORTAL
    AWAIT 0, 40, 0, 3
    CSTR x0, "minecraft:nether_portal"
    bl _st_find
    mov w20, w0
.irp c, 40, 42
.irp y, 80, 81, 82
.irp x, 6, 7
    mov w0, #\c*16 + \x
    mov w1, #\y
    mov w2, #6
    mov w3, w20
    bl _world_set_block
.endr
.endr
    mov w0, #\c*16 + 7
    bl pig
.endr
    mov w0, #20
    bl whole
    CKCALL _pe_count
    mov w21, w0
    bl beside
    orr w0, w0, w21
    IS 1, "one of the two goes"
    bl landed
    AT 1, pigs
    IS 1, "and comes out of a portal that was not there before"
    mov w0, #100
    bl whole
    AT 1, pigs
    IS 1, "where it stays, though it may stand in it"
    AT 1, ticketed
    IS 30, "with a ticket of its own"
    AT 1, enters
    bl pigs
    mov w28, w0
    CKCALL _dim_tick
    AT 1, pigs
    IS 0, "who stands in a portal there goes too"
    bl landed
    bl pigs
    add w9, w28, #1
    cmp w0, w9
    cset x0, eq
    CHECK "and is at home", #0

    ; somebody of a kind that nobody knows waits in the file for good, and holds no level
    bl _stream_shutdown
    IS 0, "closed, with the Nether loaded"
    ADR x0, _lvl_main
    bl _ew_close
    ADR x0, _lvl_main
    bl _ent_clear
    bl _lvl_reset
    CKCALL _tkt_clear
    CKCALL _pe_close
    bl stranger
    mov w0, #0
    CKCALL _dim_open
    IS 0, "open again"
    mov x0, #1234
    mov w1, #0
    CKCALL _dim_ground
    mov w0, #2
    bl _stream_init
    bl settle
    CKCALL _pe_count
    IS 1, "somebody waits"
    CKCALL _pe_want
    IS 2, "and it is seen whether they can come"
    bl landed
    CKCALL _pe_count
    IS 1, "they stay in the file"
    mov w19, #400                           ; the ticket of before runs on
1:  mov w0, #1
    bl whole
    subs w19, w19, #1
    b.ne 1b
    bl empty
    bl _stream_shutdown
    IS 0, "the end"
    mov x0, #0
    bl _fflush
    CSTR x0, "ticket"
    bl _t_done
9:  LEAVE
