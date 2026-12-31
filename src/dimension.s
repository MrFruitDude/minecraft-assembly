; Overworld, Nether and End. Only the one the player is in is in memory, as _lvl_main; docs/PARITY-dimension.md has the plan.
; Main thread only.
;   _dim_set(LVL*, w1 0 overworld, 1 nether, 2 end) -> 0, or -1 and nothing changed: the pack has no such dimension, or one that does
;       not fit into the store. Fills LVL_DIM, LVL_FLAGS and LVL_DMINY to LVL_SCALE from the files in dimension_type. After _pack_open.
;   _dim_can(w0 dim) -> 1 when a player can be there: its bit in DIMS_OPEN, or in test builds DIM_OPEN (1, 0) in the environment, and
;       it has ground. Test builds (HARNESS) have a stand-in for the ground.
;   _dim_go(const DT*) -> 0, or -1: not possible, nothing will happen. Else the player goes there between this tick and the next.
;       Again before that: the last one counts.
;   _dim_wanted() -> w0 1 while a _dim_go waits. _dim_forget(): it does not happen.
;   _dim_change(i64 seed, PL*) -> 0 the level is the other one, the player at DT_POS; -1 it could not be opened, the old one is back; -2
;       that failed too, no level is open. Only when everything is saved and _stream_shutdown has said 0; _stream_init comes next.
;   _dim_arrive(PL*) -> 1 nothing to do; 2 the player has arrived just now, save him; 0 not yet. Once the chunk under him is lit.
;   _dim_leaving(PL*): the switch begins now, before anything is saved: calls _dim_leaving_fn(PL*) if that is set. _dim_arrived_fn(PL*,
;       w1 0 he is there and may live, -1 it came to nothing) follows once for each, whatever happens, but when the world is closed on
;       the way. _dim_busy() -> w0 1 between the two. The hooks may not call _dim_go.
;   _dim_hurt: u32, set to 1 after a _dim_go that said 0: an ender pearl takes the player there, which is heard and hurts them once they have
;       arrived. The next _dim_go makes it 0
;   _dim_pl: PL* of the player while _dim_tick runs, when nobody is in the level that ticks
;   _dim_to: the DT of the last _dim_go. _dim_left(): no world is open any more.
; Opening a world, in place of _ew_open and _gen_init: _dim_open(w0 dim) -> 0/-1 its folder, fields and entities; _dim_ground(i64 seed,
;       w1 1 for a new world) -> 0/-1 what makes the chunks of LVL_DIM, and its file of unfinished ones. The switch uses both.
; A second level. Everything that belongs to a level is in the same place for all: _dim_enter puts the contents of one there and those of
; the one that was there aside, as serve.s does with the players. {address, 8 + (1 << 32)} in a table: allocated, _dim_drop frees it.
; 8 + (1 << 33) + (n << 48): n times 64 KiB from mmap.
;   _dim_load(w0 dim) -> 0, or -1: it is the player's, or it cannot be. Beside the player's there is now that one, with its folder, fields
;       and entities, and a generator of its own for the seed of _dim_ground: it has the chunks _dim_area asks for, saved or new. Without
;       a generator, or before any _dim_ground, only the saved ones. Again is fine
;   _dim_area(w0 dim, w1 slot, w2 cx, w3 cz, w4 radius) -> as _stream_area, there
;   _dim_look(w0 dim, w1 cx, w2 cz, w3 radius) -> 0/-1: as _stream_look, there: it is loaded and has its meshes as if the player stood in that chunk.
;       Radius 0: nobody needs it any more. What it has goes, saved in the background, then the level itself, unless a ticket holds it
;   _dim_swap(w0 dim, w1 radius) -> 0, or -1 and nothing has changed: that level, loaded beside the player's, is the player's from now on, with that view
;       distance, and the one they were in stays loaded beside it with all it has, seen as before (_dim_look) but at rest. Nothing is saved, loaded or
;       waited for; jobs of both may run. The player's place, and what the screen knows of the level, are the caller's. Overworld and Nether alone,
;       each with its generator, not while a _dim_go waits. Between two ticks
;   _dim_tick(): once per game tick, after the player's own level and with its time: the others that are loaded tick, in the order Overworld,
;       Nether, End. No player is in them: nobody is seen, hurt, followed or pushed, nothing spawns or despawns by itself, and nothing is
;       heard or seen of it. The clock, the weather's timers and the like are the player's level's. Who goes from one to another that has
;       ticked already is there at the end
;   _dim_home(x0 fn, w1) -> what fn(LVL*, w1) says: it is called with the player's level in place, wherever we are
;   _dim_pump(): once per frame: loading, unloading and saves of all that are loaded so. _dim_wanted does it. A level that had tickets
;       (ticket.s) and has no more is emptied, saved and dropped here, and here one is loaded whose file has some, or for which somebody
;       is on the way (portalent.s), once the player is there
;   _dim_each(x0 fn, w1 arg, w2 r) -> r and what fn(LVL*, arg) says in each of them, with it in place: 1 if one is 1, else -1 if one is not 0,
;       else 0. In another level than the player's only r, so that what is called this way may do the same
;   _dim_drop(w0 dim, w1 1 = even if changes are lost) -> 0 saved and gone, -1 it could not be saved and stays, with all it has
;   _dim_drop_all(w0 the same) -> 0/-1: all of them. _stream_shutdown calls it first, so before a change of dimension and before the world
;       is closed only the player's is left
; All of them in the player's level, between two ticks. The parts of it:
;   _dim_park(w0 dim) -> 0, or -1 no memory, or it is the one in place: there is an empty level of that dimension, aside. Again is fine
;   _dim_enter(w0 dim) -> w0 the dimension that was in place, to come back to; -1 there is none aside of that dimension, nothing changed.
;       Sets _dim_place, so save.s and new jobs go by it. dim_player stays: the player is where they were. Between ticks or in them,
;       never while a loop over something in the tables runs
;   _dim_unpark(w0 dim): its memory goes. Whatever it holds has to be saved and freed before
; Rules, below reference/horizon/crates: horizon-world/src/dimension_type.rs.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "portal.inc"

.globl _dim_to
.zerofill __DATA,__common,_dim_to,DT_SIZE,3
.globl _dim_hurt, _dim_pl
.zerofill __DATA,__common,_dim_hurt,4,2
.zerofill __DATA,__common,_dim_pl,8,3
.globl _dim_leaving_fn, _dim_arrived_fn
.zerofill __DATA,__common,_dim_leaving_fn,8,3
.zerofill __DATA,__common,_dim_arrived_fn,8,3
.zerofill __DATA,__bss,away,8,3                ; PL* from _dim_leaving to the hook at the end, else 0
.zerofill __DATA,__bss,state,4,2               ; 0 nothing, 1 wanted, 2 on the way: the level is the new one
.section __TEXT,__cstring,cstring_literals
Ltype0: .asciz "dimension_type/overworld"
Ltype1: .asciz "dimension_type/the_nether"
Ltype2: .asciz "dimension_type/the_end"
.section __DATA,__const
.p2align 3
types: .quad Ltype0, Ltype1, Ltype2
; min_y and height save.s writes each with (its dim_sections)
heights: .long MIN_Y, WORLD_H, 0, 256, 0, 256
.text

; ---------------------------------------------------------------- a second level
.set SE_REST, 40                               ; of _spawn_env, spawn.s
.zerofill __DATA,__bss,aside,4*8,3             ; by dimension: the contents of the one that is not in place, 0 none
.section __DATA,__const
.p2align 3
dim_tabs: .quad _world_level, _lvl_level, _stream_level, _pg_level, _ew_level, _entsave_level, _blk_level, _bg_level, _sculk_level, _rdr_level, _dragon_level, _ef_level, _grow_level, _veh_level, _gen_level, _tick_level, 0
.section __DATA,__fallbackd                     ; without a module there is nothing of it to exchange
.p2align 3
    .quad 0                                     ; the first label of a section would not be weak
.irp f, _world_level, _lvl_level, _stream_level, _pg_level, _ew_level, _entsave_level, _blk_level, _bg_level, _sculk_level, _rdr_level, _dragon_level, _ef_level, _grow_level, _veh_level, _gen_level, _tick_level
.globl \f
.weak_definition \f
\f: .quad 0
.endr
.text
FN _dim_park
    ENTER
    mov w19, w0
    ADR x9, _dim_place
    ldr w9, [x9]
    cmp w0, w9
    b.eq 8f
    cmp w0, #2
    b.hi 8f
    ADR x20, aside
    ldr x9, [x20, x19, lsl #3]
    cbnz x9, 7f
    mov x1, #0                              ; each part begins at a multiple of 16
    ADR x10, dim_tabs
1:  ldr x11, [x10], #8
    cbz x11, 3f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr w13, [x11], #8                      ; without the flag
    add x13, x13, #15
    and x13, x13, #~15
    add x1, x1, x13
    b 2b
3:  mov x0, #1
    bl _calloc
    cbz x0, 8f
    str x0, [x20, x19, lsl #3]
7:  mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

FN _dim_unpark
    cmp w0, #2
    b.hi 1f
    ADR x9, aside
    add x9, x9, w0, uxtw #3
    ldr x0, [x9]
    str xzr, [x9]
    b _free
1:  ret

FN _dim_enter
    ADR x9, _dim_place
    ldr w1, [x9]
    cmp w0, w1
    b.eq 9f
    cmp w0, #2
    b.hi 8f
    ADR x10, aside
    ldr x2, [x10, w0, uxtw #3]
    cbz x2, 8f
    str xzr, [x10, w0, uxtw #3]             ; the same memory takes the other one
    str x2, [x10, w1, uxtw #3]
    str w0, [x9]
    ADR x10, dim_tabs
1:  ldr x11, [x10], #8
    cbz x11, 9f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr w13, [x11], #8                      ; without the flag
    add x14, x13, #15
    and x14, x14, #~15
    add x14, x2, x14                        ; the next part
3:  subs x13, x13, #64
    b.lo 4f
    ldp q0, q1, [x12]
    ldp q2, q3, [x12, #32]
    ldp q4, q5, [x2]
    ldp q6, q7, [x2, #32]
    stp q0, q1, [x2], #32
    stp q2, q3, [x2], #32
    stp q4, q5, [x12], #32
    stp q6, q7, [x12], #32
    b 3b
4:  adds x13, x13, #64
    b.eq 6f
5:  ldr w15, [x12]                          ; all are whole words
    ldr w16, [x2]
    str w15, [x2], #4
    str w16, [x12], #4
    subs x13, x13, #4
    b.hi 5b
6:  mov x2, x14
    b 2b
8:  mov w1, #-1
9:  mov w0, w1
    ret

.zerofill __DATA,__bss,loaded,4,2             ; bit d: _dim_load
.zerofill __DATA,__bss,look,4,2                ; bit d: whether dimension d has tickets in its file is still to be seen
.zerofill __DATA,__bss,over,4,0                ; u8 by dimension: its last ticket is gone and it is 1 being saved, 2 ready to be dropped
.zerofill __DATA,__bss,letgo,4,2               ; bit d: _dim_look has given it up
.zerofill __DATA,__bss,later,4,2               ; frames until that is tried again
.zerofill __DATA,__bss,refused,8,3             ; u32 bit d: dimension d did not open for who is on the way, and frames until it is tried again
.set DROP_AGAIN, 200
.zerofill __DATA,__bss,seed,16,3              ; i64 of the world, and u32 1 when it is known: _dim_ground
; PLACES o, d: w\o the player's dimension; to \to when another one is in place. Clobbers x9
.macro PLACES o, to
    ADR x9, _dim_player
    ldr w\o, [x9]
    ADR x9, _dim_place
    ldr w9, [x9]
    cmp w9, w\o
    b.ne \to
.endm
FN _dim_load
    ENTER
    mov w19, w0
    cmp w19, #2
    b.hi 8f
    PLACES 20, 8f
    cmp w19, w20
    b.eq 8f
    ADR x21, loaded
    ldr w9, [x21]
    lsr w9, w9, w19
    tbnz w9, #0, 7f
    ADR x22, _lvl_main
    ldr w9, [x22, #LVL_AUTH]
    cbz w9, 8f                              ; a server's
    mov w0, w19
    bl _save_dim_make                       ; not _save_dim: the player stays where they are
    cbnz w0, 8f
    mov w0, w19
    bl _dim_park
    cbnz w0, 8f
    mov w0, w19
    bl _dim_enter
    mov x0, x22
    mov w1, w19
    bl _dim_set
    cbnz w0, 6f
    bl _rt_time_ns                          ; its own random numbers, and none taken from the player's level
    eor x1, x0, x19
    add x0, x22, #LVL_RNG
    bl _lr_seed
    ADR x9, _lvl_sim                        ; nothing ticks but what a ticket or slot 8 says
    mov w10, #-1
    stp wzr, wzr, [x9]
    stp w10, wzr, [x9, #8]
    ADR x9, over
    strb wzr, [x9, w19, uxtw]
    ADR x9, letgo
    ldr w10, [x9]
    mov w11, #1
    lsl w11, w11, w19
    bic w10, w10, w11
    str w10, [x9]
    ADR x9, seed
    ldr x0, [x9]
    ldr w9, [x9, #8]
    cbz w9, 5f
    mov w1, #0
    bl ground
    cbz w0, 5f                              ; nothing new there
    mov w0, #0
    mov w1, #0
    mov w2, #-1                             ; no player in it: its areas alone count
    bl _gen_center
5:  ADR x23, _ew_rest                       ; the player's: _ew_open begins it anew
    ldr w24, [x23]
    mov x0, x22
    bl _ew_open
    str w24, [x23]
    cbnz w0, 6f
    cmp w19, #2
    b.ne 1f
    mov x0, x22
    GOT x16, _drg_enter
    blr x16
1:  bl _stream_begin
    GOT x16, _tkt_load
    blr x16
    mov w0, w20
    bl _dim_enter
    ldr w9, [x21]
    mov w10, #1
    lsl w10, w10, w19
    orr w9, w9, w10
    str w9, [x21]
7:  mov w0, #0
    LEAVE
6:  GOT x16, _gen_free
    blr x16
    bl Lown
    mov w0, w20
    bl _dim_enter
    mov w0, w19
    bl _dim_unpark
8:  mov w0, #-1
    LEAVE

FN _dim_look
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ADR x9, loaded
    ldr w9, [x9]
    lsr w9, w9, w19
    tbz w9, #0, 8f
    PLACES 23, 8f
    mov w0, w19
    bl _dim_enter
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl _stream_look
    mov w0, w23
    bl _dim_enter
    ADR x9, letgo
    ldr w10, [x9]
    mov w11, #1
    lsl w11, w11, w19
    bic w10, w10, w11
    orr w12, w10, w11
    cmp w22, #0
    csel w10, w10, w12, gt
    str w10, [x9]
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

FN _dim_swap
    ENTER
    mov w19, w0
    mov w20, w1
    cmp w19, #1
    b.hi 8f
    ADR x22, loaded
    ldr w9, [x22]
    lsr w9, w9, w19
    tbz w9, #0, 8f
    PLACES 21, 8f
    cmp w21, #1
    b.hi 8f
    ADR x9, state
    ldr w9, [x9]
    ADR x10, away
    ldr x10, [x10]
    ADR x11, _stream_fill_fn                ; gen_job asks where the player is only while there is one
    ldr x11, [x11]
    orr x9, x9, x10
    orr x9, x9, x11
    cbnz x9, 8f
    GOT x16, _gen_world
    blr x16
    cbz x0, 8f
    mov w0, w19
    bl _dim_enter
    GOT x16, _gen_world
    blr x16
    cbz x0, 7f
    mov w0, #0                              ; what it was held by until now
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _stream_area
    mov w0, w20
    bl _stream_radius                       ; and the next _stream_update knows the place
    mov w0, w21
    bl _dim_enter
    ADR x9, _lvl_sim                        ; as after _dim_load
    mov w10, #-1
    stp wzr, wzr, [x9]
    stp w10, wzr, [x9, #8]
    mov w0, w19
    bl _dim_enter
    ADR x9, _dim_player
    str w19, [x9]
    ldr w9, [x22]
    mov w10, #1
    lsl w11, w10, w19
    lsl w12, w10, w21
    bic w9, w9, w11
    orr w9, w9, w12
    str w9, [x22]
    ADR x9, letgo
    str wzr, [x9]
    ADR x9, over
    strb wzr, [x9, w19, uxtw]
    strb wzr, [x9, w21, uxtw]
    mov w0, #0
    LEAVE
7:  mov w0, w21
    bl _dim_enter
8:  mov w0, #-1
    LEAVE

; Lown(): frees what the tables say is allocated, of the level in place
Lown:
    ENTER
    ADR x19, dim_tabs
1:  ldr x20, [x19], #8
    cbz x20, 9f
2:  ldr x21, [x20], #8
    cbz x21, 1b
    ldr x9, [x20], #8
    tst x9, #(3 << 32)
    b.eq 2b
    ldr x0, [x21]
    str xzr, [x21]
    tbnz x9, #33, 3f
    bl _free
    b 2b
3:  lsr x1, x9, #48
    lsl x1, x1, #16
    cbz x0, 2b
    bl _munmap
    b 2b
9:  LEAVE

FN _dim_home
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, _dim_place
    ldr w21, [x9]
    ADR x9, _dim_player
    ldr w0, [x9]
    bl _dim_enter
    ADR x0, _lvl_main
    mov w1, w20
    blr x19
    mov w22, w0
    mov w0, w21
    bl _dim_enter
    mov w0, w22
    LEAVE

FN _dim_each
    ADR x9, loaded
    ldr w10, [x9]
    cbnz w10, 1f
    mov w0, w2
    ret
1:  ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w10
    PLACES 23, 9f
    mov w24, #0
2:  lsr w9, w22, w24
    tbz w9, #0, 4f
    mov w0, w24
    bl _dim_enter
    ADR x0, _lvl_main
    mov w1, w20
    blr x19
    cmp w0, #1
    ccmp w21, #1, #4, ne
    b.eq 3f
    orr w9, w0, w21
    cmp w9, #0
    csetm w21, ne
    b 31f
3:  mov w21, #1
31: mov w0, w23
    bl _dim_enter
4:  add w24, w24, #1
    cmp w24, #3
    b.ne 2b
9:  mov w0, w21
    LEAVE

; What a level's tick may know of the player, and where its sounds and particles go. TK_*: how it was
.set G_PLAYER, 240                              ; of _ent_g, entity.s: PL*, 0 nobody. The LVL* they are in
.set G_PLEVEL, 264
.set PV_FLAGS, 0                                ; of _ai_player, aicore.s
.set AW_FLAGS, 0                                ; of _ai_world: bit 0 AWF_BRIGHT
.set AW_DARKEN, 12
.set XC_PLAYER, 32                              ; of what _xpl_cb points to, explode.s
.set SE_DARKEN, 0                               ; of _spawn_env
.set TK_PLAYER, 0
.set TK_PLEVEL, 8
.set TK_XP, 16
.set TK_HOOKS, 24                               ; _lvl_sound and _lvl_event
.set TK_SEEN, 40
.set TK_DARKEN, 44
.set TK_BRIGHT, 48
.set TK_AWDARK, 52
.set TK_PTOFF, 56
.set TK_SIZE, 64
FN _dim_tick
    ADR x9, loaded
    ldr w9, [x9]
    cbz w9, 9f
    ENTER TK_SIZE
    ADR x19, _ent_g
    ADR x20, _ai_player
    ADR x21, _ai_world
    ADR x22, _spawn_env
    ADR x23, _lvl_hooks + 7*8
    ADR x9, _xpl_cb
    ldr x24, [x9]                               ; 0 before _al_init
    ADR x25, _pt_off
    ldr x9, [x19, #G_PLAYER]
    ldr x10, [x19, #G_PLEVEL]
    stp x9, x10, [sp, #TK_PLAYER]
    ADR x11, _dim_pl
    str x9, [x11]
    str xzr, [x19, #G_PLAYER]
    str xzr, [x19, #G_PLEVEL]
    cbz x24, 1f
    ldr x9, [x24, #XC_PLAYER]
    str x9, [sp, #TK_XP]
    str xzr, [x24, #XC_PLAYER]
1:  ldp x9, x10, [x23]
    stp x9, x10, [sp, #TK_HOOKS]
    stp xzr, xzr, [x23]
    ldr w9, [x20, #PV_FLAGS]
    ldr w10, [x22, #SE_DARKEN]
    stp w9, w10, [sp, #TK_SEEN]
    str wzr, [x20, #PV_FLAGS]
    ldr w9, [x21, #AW_FLAGS]
    ldr w10, [x21, #AW_DARKEN]
    stp w9, w10, [sp, #TK_BRIGHT]
    ldr w9, [x25]
    str w9, [sp, #TK_PTOFF]
    mov w9, #1
    str w9, [x25]
    ADR x0, tick
    mov w2, #0
    bl _dim_each
    GOT x0, _pe_late
    mov w2, #0
    bl _dim_each
    ldp x9, x10, [sp, #TK_PLAYER]
    str x9, [x19, #G_PLAYER]
    str x10, [x19, #G_PLEVEL]
    cbz x24, 2f
    ldr x9, [sp, #TK_XP]
    str x9, [x24, #XC_PLAYER]
2:  ldp x9, x10, [sp, #TK_HOOKS]
    stp x9, x10, [x23]
    ldp w9, w10, [sp, #TK_SEEN]
    str w9, [x20, #PV_FLAGS]
    str w10, [x22, #SE_DARKEN]
    ldp w9, w10, [sp, #TK_BRIGHT]
    str w9, [x21, #AW_FLAGS]
    str w10, [x21, #AW_DARKEN]
    ldr w9, [sp, #TK_PTOFF]
    str w9, [x25]
    ADR x0, _lvl_main
    GOT x16, _pe_late
    blr x16
    LEAVE
9:  ret

; tick(LVL*, -) -> w0 0: of _dim_each. The order is that of main.s Ltick
.p2align 2
tick:
    ENTER
    mov x19, x0
    ADR x9, _lvl_sim
    ldr w9, [x9, #8]
    ADR x10, _lvl_tkt
    ldr w10, [x10]
    cmp w9, #0
    ccmp w10, #0, #0, lt
    b.eq 9f                                     ; nothing holds it any more, or not yet (needs_level_tick)
    bl _al_darken                               ; as _al_before: what the mobs know of the light
    ADR x9, _spawn_env
    str w0, [x9, #SE_DARKEN]
    ADR x10, _ai_world
    str w0, [x10, #AW_DARKEN]
    ldr w11, [x10, #AW_FLAGS]
    and w11, w11, #~1
    ldr w12, [x19, #LVL_DIM]
    sub w12, w12, #1
    cmp w12, #1
    ccmp w0, #4, #0, hi
    cset w12, lt
    orr w11, w11, w12
    str w11, [x10, #AW_FLAGS]
    mov x0, x19
    GOT x16, _pe_tick
    blr x16
    mov x0, x19
    GOT x16, _sv_tick_level
    blr x16
    ldr w9, [x19, #LVL_DIM]
    cmp w9, #2
    b.ne 1f
    mov x0, x19
    GOT x16, _ef_tick
    blr x16
1:  mov x0, x19
    GOT x16, _gear_tick
    blr x16
    mov x0, x19
    bl _lvl_tick
    mov x0, x19
    GOT x16, _bg_tick
    blr x16
9:  mov w0, #0
    LEAVE

FN _dim_pump
    ADR x9, loaded
    ldr w9, [x9]
    ADR x10, look
    ldr w10, [x10]
    orr w9, w9, w10
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    GOT x16, _pe_want
    blr x16
    ldr w9, [sp, #16]
    ldp x29, x30, [sp], #32
    orr w9, w9, w0
    cbnz w9, 1f
    ret
1:  ENTER
    mov w24, w0                                 ; for whom somebody waits
    ADR x0, pump
    mov w2, #0
    bl _dim_each
    ADR x19, later
    ldr w9, [x19]
    subs w9, w9, #1
    b.lt 2f
    str w9, [x19]
    b 5f
2:  ADR x20, over
    mov w21, #0
3:  ldrb w9, [x20, w21, uxtw]
    cmp w9, #2
    b.ne 4f
    strb wzr, [x20, w21, uxtw]
    mov w0, w21
    mov w1, #0
    bl _dim_drop
    cbz w0, 4f
    mov w9, #DROP_AGAIN
    str w9, [x19]
4:  add w21, w21, #1
    cmp w21, #3
    b.ne 3b
5:  ADR x23, refused
    ldp w9, w10, [x23]
    cbz w9, 51f
    subs w10, w10, #1
    csel w9, w9, wzr, ne
    stp w9, w10, [x23]
51: bic w24, w24, w9
    ADR x9, loaded
    ldr w9, [x9]
    bic w24, w24, w9
    ADR x9, _dim_player
    ldr w9, [x9]
    mov w10, #1
    lsl w10, w10, w9
    bic w24, w24, w10
    ADR x19, look                               ; one a frame
    ldr w20, [x19]
    orr w25, w20, w24
    cbz w25, 9f
    ADR x9, state
    ldr w9, [x9]
    ADR x10, away
    ldr x10, [x10]
    orr x9, x9, x10
    cbnz x9, 9f
    rbit w21, w25
    clz w21, w21
    mov w25, #1
    lsl w25, w25, w21
    bic w20, w20, w25
    str w20, [x19]
    PLACES 22, 9f
    cmp w21, w22
    b.eq 9f
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_AUTH]
    cbz w9, 9f
    tst w24, w25
    b.ne 6f
    mov w0, w21
    GOT x16, _tkt_saved
    blr x16
    cbz w0, 9f
    mov w0, w21
    bl _dim_load
    b 9f
6:  mov w0, w21
    bl _dim_can
    cbz w0, 7f
    mov w0, w21
    bl _dim_load
    cbz w0, 9f
7:  ldr w9, [x23]                               ; not now: they wait on
    orr w9, w9, w25
    mov w10, #DROP_AGAIN
    stp w9, w10, [x23]
9:  LEAVE
.p2align 2
pump:
    ENTER 16
    mov x19, x0
    bl _stream_pump
    bl _stream_place
    mov w3, w0
    mov x0, x19
    bl _ew_pump
    ldr w20, [x19, #LVL_DIM]
    ADR x21, over
    add x21, x21, x20
    GOT x16, _tkt_over
    blr x16
    cbnz w0, 1f
    ADR x9, letgo                               ; no ticket ever, and _dim_look needs it no more
    ldr w9, [x9]
    lsr w9, w9, w20
    ADR x10, _lvl_tkt
    ldr w10, [x10]
    cmp w10, #0
    ccmp w9, #0, #4, eq
    b.eq 8f
    tbz w9, #0, 8f
1:  GOT x16, _pe_want
    blr x16
    lsr w9, w0, w20
    tbnz w9, #0, 8f                             ; somebody is on the way
    ADR x9, _lvl_sim
    ldr w9, [x9, #8]
    tbz w9, #31, 8f                             ; slot 8 holds it
    ldrb w22, [x21]
    cmp w22, #1
    b.eq 2f
    b.hi 9f
    mov x0, sp
    bl _stream_stats
    ldp w9, w10, [sp]                           ; chunks and jobs
    orr w9, w9, w10
    cbnz w9, 9f
    mov x0, x19                                 ; what lived in them, in the background
    mov w1, #0
    bl _ew_save
    mov w9, #1
    strb w9, [x21]
    b 9f
2:  bl _ew_status
    cmp w0, #1
    b.eq 9f
    mov w9, #2                                  ; also when that failed: _dim_drop tries once more, and says so
    strb w9, [x21]
    b 9f
8:  strb wzr, [x21]
9:  mov w0, #0
    LEAVE

FN _dim_area
    ENTER 16
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    ADR x9, loaded
    ldr w9, [x9]
    lsr w9, w9, w0
    tbz w9, #0, 8f
    PLACES 23, 8f
    bl _dim_enter
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _stream_area
    cmp w19, #8
    b.ne 1f
    ADR x9, _lvl_sim
    sub w10, w22, #1
    cmp w10, #1
    csinc w10, w10, wzr, ge
    cmp w22, #0
    csinv w10, w10, wzr, gt                 ; -1: nowhere
    stp w20, w21, [x9]
    stp w10, wzr, [x9, #8]
1:  mov w19, w0
    mov w0, w23
    bl _dim_enter
    mov w0, w19
    LEAVE
8:  mov w0, #-1
    LEAVE

FN _dim_drop
    ENTER
    mov w19, w0
    mov w20, w1
    cmp w19, #2
    b.hi 7f
    ADR x21, loaded
    ldr w9, [x21]
    lsr w9, w9, w19
    tbz w9, #0, 7f
    PLACES 22, 7f
    GOT x16, _sset_settle                   ; a save of one moment comes to its end first
    blr x16
    mov w0, w19
    bl _dim_enter
    ADR x23, _lvl_main
    cbnz w20, 1f
    bl _stream_flush                        ; both leave everything as it is when the disk refuses
    cbnz w0, 6f
    mov x0, x23
    mov w1, #1
    bl _ew_save
    cbnz w0, 6f
    GOT x16, _tkt_save
    blr x16
    cbnz w0, 6f
1:  bl _stream_shutdown
    cbz w0, 3f
    cbnz w20, 2f
    bl _stream_begin                        ; cannot be, after a flush that went well. Its areas have to be asked for again
    b 6f
2:  bl _stream_drop
3:  mov x0, x23
    bl _ew_close
    ADR x9, _spawn_env                      ; that has let go of the player's
    ADR x10, _ew_rest
    str x10, [x9, #SE_REST]
    mov x0, x23
    bl _ent_clear
    bl _lvl_reset
    GOT x16, _bg_level_end                  ; the tables of the blocks, with their memory
    blr x16
    GOT x16, _gen_free                      ; no job of this level is left, and nobody has one of its workers
    blr x16
    bl Lown
    mov w0, w22
    bl _dim_enter
    mov w0, w19
    bl _dim_unpark
    ldr w9, [x21]
    mov w10, #1
    lsl w10, w10, w19
    bic w9, w9, w10
    str w9, [x21]
7:  mov w0, #0
    LEAVE
6:  mov w0, w22
    bl _dim_enter
    mov w0, #-1
    LEAVE

FN _dim_drop_all
    ENTER
    mov w20, w0
    mov w21, #0
    mov w19, #0
1:  mov w0, w19
    mov w1, w20
    bl _dim_drop
    orr w21, w21, w0
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    mov w0, w21
    LEAVE

; num(x0 key) -> d0 its number, 1 or 0 for true or false; w0 1, or 0 when it is absent. x20, x21 the text
Lnum:
    ENTER JV_SIZE+56
    mov x2, x0
    mov x0, x20
    mov x1, x21
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    fmov d0, #1.0
    cmp w9, #'t'
    b.eq 7f
    movi d0, #0
    cmp w9, #'f'
    b.eq 7f
    cmp w9, #'n'
    b.ne 8f
    ldp x1, x2, [sp]                ; strtod wants an end
    cmp x2, #40
    b.hs 8f
    add x0, sp, #JV_SIZE
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #JV_SIZE
    mov x1, #0
    bl _strtod
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

.set S_LEN, 0
.set S_NEW, 16                  ; LVL_DMINY to the end of LVL_SCALE
FN _dim_set
    ENTER S_NEW+24+JV_SIZE
    mov x19, x0
    mov w22, w1
    mov w23, #-1
    cmp w22, #2
    b.hi 9f
    ADR x9, types
    ldr x0, [x9, x22, lsl #3]
    add x1, sp, #S_LEN
    bl _json_file                   ; in the pack, not ours to free
    mov x20, x0
    cbz x0, 9f
    ldr x21, [sp, #S_LEN]
.macro NUM key
    CSTR x0, "\key"
    bl Lnum
    cbz w0, 9f
.endm
    NUM "min_y"
    fcvtzs w24, d0
    str w24, [sp, #S_NEW]
    NUM "height"
    fcvtzs w25, d0
    str w25, [sp, #S_NEW+4]
    ADR x9, heights
    add x9, x9, x22, lsl #3
    ldp w9, w10, [x9]
    cmp w24, w9
    ccmp w25, w10, #0, eq
    b.ne 9f
    NUM "logical_height"
    fcvtzs w9, d0
    str w9, [sp, #S_NEW+8]
    NUM "ambient_light"
    fcvt s0, d0
    str s0, [sp, #S_NEW+12]
    NUM "coordinate_scale"
    str d0, [sp, #S_NEW+16]
    NUM "has_skylight"
    fcvtzs w24, d0
    NUM "has_ceiling"
    fcvtzs w9, d0
    orr w24, w24, w9, lsl #1
    CSTR x0, "attributes|minecraft:gameplay/water_evaporates"
    bl Lnum                         ; absent is no
    cbz w0, 1f
    fcvtzs w9, d0
    orr w24, w24, w9, lsl #2
1:  mov x0, x20
    mov x1, x21
    CSTR x2, "cardinal_light"
    add x3, sp, #S_NEW+24
    bl _json_find
    cmp w0, #1
    b.ne 2f
    ldr x9, [sp, #S_NEW+24+JV_PTR]
    ldrb w9, [x9]
    cmp w9, #'n'                    ; "nether", else "default"
    b.ne 2f
    orr w24, w24, #8
2:  str w22, [x19, #LVL_DIM]
    str w24, [x19, #LVL_FLAGS]
    ldr q0, [sp, #S_NEW]
    ldr d1, [sp, #S_NEW+16]
    str q0, [x19, #LVL_DMINY]
    str d1, [x19, #LVL_SCALE]
    mov w23, #0
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- ground

; stand in where the generator has no such thing: _gen_has(w0 dim 1 or 2) -> 1 when _gen_init_dim(seed, w1 dim) makes its ground,
; which says 1 then
.globl _gen_has, _gen_free, _gen_init_dim, _gen_store, _sset_settle     ; and saveset.s
.weak_definition _sset_settle
.weak_definition _gen_store
.weak_definition _gen_has
.weak_definition _gen_init_dim
.weak_definition _gen_free
.p2align 2
_gen_has:
_gen_init_dim:
    mov w0, #0
_gen_free:
_gen_store:
_sset_settle:
    ret

; Which dimensions are open to players, whatever the generator can do: 1 the Nether, 2 the End. The lead opens them
.ifndef DIMS_OPEN
.set DIMS_OPEN, 3
.endif
FN _dim_can
    cmp w0, #2
    b.hi 8f
    cbz w0, 7f
.ifdef HARNESS                              ; test builds: DIM_OPEN=1 opens both, 0 closes both
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x0, "DIM_OPEN"
    bl _getenv
    mov w9, #'2'                            ; not asked: as in the other builds
    cbz x0, 1f
    ldrb w9, [x0]
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cmp w9, #'1'
    b.eq 7f
    b.lo 8f
.endif
    sub w9, w0, #1
    mov w10, #DIMS_OPEN
    lsr w10, w10, w9
    tbz w10, #0, 8f
    GOT x16, _gen_has
    br x16
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

.ifdef HARNESS
; layers(x0 chunk, w1 lowest y, w2 how many, w3 state)
Llayers:
    add w1, w1, #-MIN_Y
    add x0, x0, #CH_BLOCKS
    add x0, x0, x1, lsl #9
    lsl w2, w2, #4
    dup v0.8h, w3
1:  stp q0, q0, [x0], #32
    subs w2, w2, #1
    b.ne 1b
    ret

; standin(chunk*): bedrock at 0 and 127 and netherrack from 1 to 31; or an island of end stone around 0, 0, from 48 to 63. Any thread.
standin:
    ENTER
    mov x19, x0
    ADR x21, stones
    ldr x9, [x19, #CH_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #2
    b.eq 2f
.macro LAYERS y, n, stone
    mov x0, x19
    mov w1, #\y
    mov w2, #\n
    ldrh w3, [x21, #\stone*2]
    bl Llayers
.endm
    LAYERS 0, 1, 0
    LAYERS 1, 31, 1
    LAYERS 127, 1, 0
    b 6f
2:  ldp w9, w10, [x19, #CH_X]
    add w9, w9, #4
    add w10, w10, #4
    cmp w9, #8
    ccmp w10, #8, #2, lo
    b.hs 6f
    LAYERS 48, 16, 2
6:  mov x0, x19
    bl _chunk_rescan
    LEAVE
.zerofill __DATA,__bss,stones,8,3
.endif

; ---------------------------------------------------------------- the switch

; Test builds only. DIM_DIE=n: the game is gone at that step, as if killed. DIM_FAIL=n: the next n levels do not open.
.zerofill __DATA,__bss,swaps,4,2
; DIM_CLOSE=1: the first level that is left says that its last changes are not on disk
; DIM_SECOND=d, with DIM_SECX, DIM_SECZ and DIM_SECR: dimension d is loaded beside the player's, with that area of chunks
; DIM_SWAP=n: before each step of the main loop an empty level of another dimension comes into place n times, for DIM_SWAPUS microseconds.
;   Nothing in the game may notice, whatever the workers do meanwhile
;   Says how often at each power of two: a script's end does not pass _dim_left
.ifdef HARNESS
.zerofill __DATA,__bss,failed,4,2
.zerofill __DATA,__bss,unclosed,4,2
Lenv:                                       ; (x0 name) -> w0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _getenv
    cbz x0, 1f
    bl _atoi
1:  ldp x29, x30, [sp], #16
    ret
.endif
.macro DIE n
.ifdef HARNESS
    str x0, [sp, #-16]!
    CSTR x0, "DIM_DIE"
    bl Lenv
    cmp w0, #\n
    ldr x0, [sp], #16
    b.ne 99f
    mov w0, #9
    bl __exit
99:
.endif
.endm

FN _dim_go
    ENTER
    mov x19, x0
    ADR x9, _rm_active                      ; a server says itself where the player is
    ldr w9, [x9]
    cbnz w9, 8f
    ldr w0, [x19, #DT_DIM]
    bl _dim_can
    cbz w0, 8f
    ADR x9, state
    ldr w10, [x9]
    cmp w10, #2
    b.eq 8f                                 ; on the way somewhere
    mov w10, #1
    str w10, [x9]
    ADR x9, _dim_hurt
    str wzr, [x9]
    ADR x9, _dim_to
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]                   ; DT_SIZE
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

FN _dim_wanted
    ENTER
    bl _dim_pump
.ifdef HARNESS
    CSTR x0, "DIM_SECOND"
    bl Lenv
    mov w20, w0
    cmp w20, #0
    b.le 6f
    ADR x9, state
    ldr w9, [x9]
    cbnz w9, 6f
    bl _dim_load
    cbnz w0, 6f
.irp n, X, Z, R
    CSTR x0, "DIM_SEC\n"
    bl Lenv
    mov w23, w22
    mov w22, w21
    mov w21, w0
.endr
    mov w0, w20
    mov w1, #8
    mov w2, w23
    mov w3, w22
    mov w4, w21
    bl _dim_area
6:
    CSTR x0, "DIM_SWAP"
    bl Lenv
    mov w20, w0
2:  cmp w20, #0
    b.le 3f
    sub w20, w20, #1
    ADR x9, _dim_place
    ldr w21, [x9]
    subs w22, w21, #1                       ; the End for the overworld
    mov w9, #2
    csel w22, w9, w22, lo
    mov w0, w22
    bl _dim_park
    cbnz w0, 3f
    mov w0, w22
    bl _dim_enter
    CSTR x0, "DIM_SWAPUS"
    bl Lenv
    cbz w0, 4f
    bl _usleep
4:  mov w0, w21
    bl _dim_enter
    mov w0, w22
    bl _dim_unpark
    ADR x9, swaps
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    sub w11, w10, #1
    tst w10, w11
    b.ne 2b
    str x10, [sp, #-16]!
    GOT x9, ___stderrp
    ldr x0, [x9]
    CSTR x1, "dimension: %d times another level was in place\n"
    bl _fprintf
    add sp, sp, #16
    b 2b
3:
.endif
    ADR x9, state
    ldr w19, [x9]
    cmp w19, #1
    cset w19, eq
    cbz w19, 1f
    DIE 1
1:  mov w0, w19
    LEAVE

FN _dim_forget
    ADR x9, state
    str wzr, [x9]
    mov w1, #-1
; back(w1 0 or -1): the end of the switch, if one has begun
Lback:
    ADR x9, away
    ldr x0, [x9]
    cbz x0, 1f
    str xzr, [x9]
    ADR x9, _dim_arrived_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

FN _dim_leaving
    ADR x9, away
    ldr x10, [x9]
    cbnz x10, 1f                            ; from one on to the next: it goes on
    str x0, [x9]
    ADR x9, _dim_leaving_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

FN _dim_busy
    ADR x9, away
    ldr x9, [x9]
    cmp x9, #0
    cset w0, ne
    ret

FN _dim_left
    ADR x9, state
    str wzr, [x9]
    ADR x9, away
    str xzr, [x9]
    ADR x9, _stream_fill_fn
    str xzr, [x9]
    ADR x9, seed
    str wzr, [x9, #8]
    ADR x9, look
    str wzr, [x9]
    ADR x9, refused
    str xzr, [x9]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GOT x16, _tkt_clear
    blr x16
    GOT x16, _tkt_left
    blr x16
    GOT x16, _pe_close
    blr x16
    ADR x0, _lvl_main
    GOT x16, _drg_leave
    blr x16
    ldp x29, x30, [sp], #16
    GOT x16, _port_forget
    br x16

.globl _gen_world
.weak_definition _gen_world
; Without portal.s nobody goes with DTK_PORTAL
.globl _port_centre, _port_arrive, _port_forget, _port_onward
.weak_definition _port_onward
.weak_definition _port_centre
.weak_definition _port_arrive
.weak_definition _port_forget
; Without portalent.s only the player goes
.globl _pe_open, _pe_close, _pe_want, _pe_tick, _pe_late
.weak_definition _pe_want
.weak_definition _pe_tick
.weak_definition _pe_late
.weak_definition _pe_open
.weak_definition _pe_close
; Without survive.s, endfight.s, mobgear.s and blkgame.s a level ticks without them
.globl _sv_tick_level, _ef_tick, _gear_tick, _bg_tick
.weak_definition _sv_tick_level
.weak_definition _ef_tick
.weak_definition _gear_tick
.weak_definition _bg_tick
; Without blkgame.s no block remembers anything
.globl _bg_level_end
.weak_definition _bg_level_end
; Without endfight.s nobody fights in the End: _drg_enter(LVL*) it is the level now, _drg_leave(LVL*) it is gone, or the world is.
; entworld.s saves the fight together with the entities
.globl _drg_enter, _drg_leave
; Without ticket.s nothing goes on where nobody is
.globl _tkt_load, _tkt_save, _tkt_saved, _tkt_over, _tkt_clear, _tkt_left, _sv_hurt
.weak_definition _tkt_left
.weak_definition _sv_hurt
.weak_definition _tkt_load
.weak_definition _tkt_save
.weak_definition _tkt_saved
.weak_definition _tkt_over
.weak_definition _tkt_clear
.weak_definition _drg_enter
.weak_definition _drg_leave
.p2align 2
_sv_tick_level:
_ef_tick:
_gear_tick:
_bg_tick:
_bg_level_end:
_pe_open:
_pe_close:
_pe_want:
_pe_tick:
_pe_late:
_drg_enter:
_drg_leave:
_tkt_load:
_tkt_save:
_tkt_saved:
_tkt_over:
_tkt_clear:
_tkt_left:
_sv_hurt:
_gen_world:
    mov x0, #0
    ret
_port_centre:
_port_arrive:
_port_forget:
_port_onward:
    mov w0, #1
    ret

; leave() -> w0 _ew_rest, w1 0, or -1 when the last changes of its entities are not on disk. Nothing of the level stays, but the player
; and what belongs to the world. The chunks are gone
Lleave:
    ENTER
    ADR x19, _lvl_main
    mov x0, x19
    bl _bg_leave
    bl _veh_reset
    bl _entm_be_clear
    bl _se_stop_all
    ADR x20, _ew_rest                       ; the player's: _ew_open begins it anew
    ldr w21, [x20]
    mov x0, x19
    bl _ew_close                            ; before the entities go
    mov w22, w0
    mov x0, x19
    bl _ent_clear
    bl _spawn_reset                         ; _ew_close has read it
    ADR x0, _lvl_main
    GOT x16, _drg_leave
    blr x16
    bl _lvl_reset
    GOT x16, _tkt_clear                     ; _save_level has written them
    blr x16
    GOT x16, _gen_free
    blr x16
    ADR x9, _stream_fill_fn
    str xzr, [x9]
    mov w0, w21
    mov w1, w22
    LEAVE

FN _dim_open
    ENTER
    mov w19, w0
    ADR x20, _lvl_main
    bl _save_dim
    cbnz w0, 8f
    mov x0, x20
    mov w1, w19
    bl _dim_set
    cbnz w0, 8f
    mov x0, x20                             ; who is on the way through a portal, once per world
    GOT x16, _pe_open
    blr x16
    cbnz w0, 8f
    ADR x9, _stream_fill_fn
    str xzr, [x9]
    ADR x21, _ew_rest                       ; the player's, not the level's: _ew_open begins it anew
    ldr w22, [x21]
    mov x0, x20
    bl _ew_open
    str w22, [x21]
    cbnz w0, 8f
    cmp w19, #2
    b.ne 1f
    mov x0, x20
    GOT x16, _drg_enter
    blr x16
1:  GOT x16, _tkt_load
    blr x16
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

FN _dim_ground
    ENTER
    ADR x9, seed
    str x0, [x9]
    mov w10, #1
    str w10, [x9, #8]
    ADR x9, look                            ; the others go on as well when they have tickets: _dim_pump
    mov w10, #7
    str w10, [x9]
    bl ground
    cbz w0, 5f
    b 7f
5:
.ifdef HARNESS
    ADR x20, stones
.irp n, bedrock, netherrack, end_stone
    CSTR x0, "minecraft:\n"
    bl _st_find
    strh w0, [x20], #2
.endr
    ADR x9, _stream_fill_fn
    ADR x10, standin
    str x10, [x9]
.else
    mov w0, #-1
    LEAVE
.endif
7:  mov w0, #0
    LEAVE

; ground(x0 seed, w1 1 for a new world) -> w0 1 the level in place has its generator and its file, 0 there is none for it
.p2align 2
ground:
    ENTER 1024
    mov w21, w1
    ADR x9, _lvl_main
    ldr w19, [x9, #LVL_DIM]
    cbnz w19, 1f
    bl _gen_init                            ; the overworld always has one
    b 2f
1:  mov w1, w19
    GOT x16, _gen_init_dim
    blr x16
    cbz w0, 5f
2:  mov x0, sp                              ; chunks at the rim of what was explored wait unfinished in it
    mov x1, #1024
    mov w2, #SP_ROOT
    cmp w19, #0
    csinc w2, w2, wzr, eq                   ; SP_DIM
    CSTR x3, "horizon_asm_unfinished.bin"
    bl _save_path
    tbnz x0, #63, 7f
    cbz w21, 3f
    mov x0, sp
    bl _unlink
3:  mov x0, sp
    GOT x16, _gen_store                     ; without the file only trees at that rim may be cut off
    blr x16
7:  mov w0, #1
    LEAVE
5:  mov w0, #0
    LEAVE

; enter(w0 dim, x1 seed, w2 _ew_rest) -> 0 or -1. Safe after a part of it, or after leave
Lenter:
    ENTER
    mov x20, x1
    mov w22, w2
.ifdef HARNESS
    mov w19, w0
    CSTR x0, "DIM_FAIL"
    bl Lenv
    ADR x9, failed
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cmp w10, w0
    mov w0, #-1
    b.lt 8f
    mov w0, w19
.endif
    bl _dim_open
    cbnz w0, 8f
    ADR x9, _ew_rest
    str w22, [x9]
    mov x0, x20
    mov w1, #0
    bl _dim_ground
8:  LEAVE

FN _dim_change
    ENTER
    mov x19, x1
    mov x20, x0
    ADR x21, _dim_to
    ADR x22, state
    ADR x9, _lvl_main
    ldr w23, [x9, #LVL_DIM]
    DIE 2
    bl Lleave
    mov w24, w0
    mov w25, w1
.ifdef HARNESS
    ADR x26, unclosed
    CSTR x0, "DIM_CLOSE"
    bl Lenv
    ldr w9, [x26]
    str w0, [x26]
    cmp w9, w0
    csinv w25, w25, wzr, hs
.endif
    DIE 3
    str wzr, [x22]
    cbnz w25, 5f                            ; no other level while this one's journal waits: opening it again finishes that
    ldr w0, [x21, #DT_DIM]
    mov x1, x20
    mov w2, w24
    bl Lenter
    cbnz w0, 5f
    ldr w9, [x21, #DT_KIND]
    cmp w9, #DTK_PORTAL
    b.ne 1f
    add x0, x21, #DT_POS                    ; the portal there says where
    GOT x16, _port_centre
    blr x16
1:  ldp x9, x10, [x21, #DT_POS]
    ldr x11, [x21, #DT_POS+16]
    ldr x12, [x21, #DT_YAW]                 ; and pitch
    stp x9, x10, [x19, #PL_POS]
    str x11, [x19, #PL_POS+16]
    stp x9, x10, [x19, #PL_PREV]
    str x11, [x19, #PL_PREV+16]
    str x12, [x19, #PL_YAW]
    ldur q0, [x21, #DT_VEL]
    ldr x9, [x21, #DT_VEL+16]
    str q0, [x19, #PL_VEL]
    str x9, [x19, #PL_VEL+16]
    str wzr, [x19, #PL_FALL]
    mov w9, #2
    str w9, [x22]
    DIE 4
    mov w0, #0
    LEAVE
5:  mov w0, w23
    mov x1, x20
    mov w2, w24
    bl Lenter
    cmp w0, #0
    mov w19, #-1
    b.eq 6f
    mov w19, #-2
6:  mov w1, #-1
    bl Lback
    mov w0, w19
    LEAVE

FN _dim_arrive
    ENTER
    mov x21, x0
    ADR x20, state
    ldr w10, [x20]
    mov w19, #1
    cmp w10, #2
    b.ne 1f
    ADR x9, _dim_to
    ldr w9, [x9, #DT_KIND]
    cmp w9, #DTK_PORTAL
    b.ne 2f
    GOT x16, _port_arrive
    blr x16
    mov w19, w0
    cbz w0, 1f
    cmp w0, #2                              ; nothing for him here: on to another one, he does not live yet
    b.ne 2f
    str wzr, [x20]
    mov x0, x21
    GOT x16, _port_onward
    blr x16
    mov w19, #0
    cbz w0, 1f
2:  str wzr, [x20]
    mov w19, #2
    DIE 5
    mov w1, #0
    bl Lback
    ADR x9, _dim_hurt
    ldr w10, [x9]
    cbz w10, 1f
    str wzr, [x9]                           ; pearl_takes_owner
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:ender_pearl"
    bl _reg_find
    fmov s0, #5.0
    GOT x16, _sv_hurt
    blr x16
    CSTR x0, "minecraft:entity.player.teleport"
    bl _snd_find
    mov w1, w0
    ADR x9, _dim_to
    ldp d0, d1, [x9, #DT_POS]
    ldr d2, [x9, #DT_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    ADR x0, _lvl_main
    bl _lvl_sound
1:  mov w0, w19
    LEAVE
