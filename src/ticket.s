; Chunk tickets: a place where somebody came out of a portal goes on for a while, with nobody near it and also when the player is in another
; dimension. Every level has its own (_dim_enter); the calls mean those of the level in place. Main thread.
;   _tkt_add(w0 cx, w1 cz, w2 TKK_*) -> 0, or -1: no memory, or the level is a server's. One of the same kind and level on that chunk only
;       begins its time anew
;       TKK_WAIT is no ticket of the game's: nothing ticks for it, and it ends with the second _tkt_tick unless it is asked for again
;   _tkt_at(const f64 pos[3]), _tkt_rect(const RC*): one of a portal on the chunk of that position, or on each a portal's blocks are in
;   _tkt_tick(): the first step of _lvl_tick. Counts down where the chunks are there, and asks stream.s for them
;   _tkt_reach(w1 cx, w2 cz) -> w0 the level the tickets give a chunk, 255 none: one more for each chunk it is away. Up to TKL_ENTITY its
;       entities and random ticks run, up to TKL_BLOCK its scheduled ticks, block events and block entities, up to TKL_FULL it is loaded.
;       A leaf: keeps all but x0 and x9-x14
;   _tkt_over() -> w0 1: there were tickets here, and the last one is gone
;   _tkt_load(), _tkt_save() -> 0/-1: chunk_tickets.dat of the dimension. Only a portal's are kept. _tkt_save_all(): of all levels
;       An ender pearl's are kept in memory as well: when the player changes dimension every level is saved and loaded anew, and the one
;       with the pearl goes on. They end with the game, as Horizon does not write them for who owns the world
;   _tkt_saved(w0 dim) -> w0 1: that file has some, or the memory, so the dimension goes on when the player has changed theirs or the world is
;       opened
;   _tkt_clear(): the level goes. _tkt_left(): the world does
; _lvl_tkt (level.s) is how many there are: while it is 0, all of this costs one comparison.
; Rules, below reference/horizon/crates/horizon-client/src: ticket_levels.rs, save.rs load_portal_tickets and save_chunk_tickets, game.rs
; portal_ticket_can_expire, game/world/levels.rs needs_level_tick. There a ticket whose chunk cannot be loaded ends as well.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "portal.inc"

; TK: a ticket
.set TK_X, 0                    ; i32 chunk
.set TK_Z, 4
.set TK_LEVEL, 8                ; i32
.set TK_KIND, 12                ; u32 TKK_*, 0 a hole
.set TK_LEFT, 16                ; i64 ticks
.set TK_SIZE, 24
.set PORTAL_LEVEL, 30
.set PORTAL_TICKS, 300
.set PEARL_LEVEL, 31
.set PEARL_TICKS, 40
.set WAIT_LEVEL, 33             ; loaded, no more
.set WAIT_TICKS, 1
.set WAIT_AREA, 3               ; the two chunks around it that a new portal may reach have their light
.set SLOT0, 9                   ; of _stream_area: the first that is not a guest's or the arena's
.set MAX_AREA, 24
; nbt.s
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11

.section __DATA,__const
.p2align 3
.globl _tick_level
_tick_level:
    .quad tk_list, 8 + (1 << 32)        ; allocated, and goes with the level
    .quad tk_top, 4
    .quad tk_cap, 4
    .quad tk_file, 4
    .quad tk_had, 4
    .quad 0
.zerofill __DATA,__bss,tk_list,8,3      ; TK[]. A ticket keeps its place, which is its area's slot
.zerofill __DATA,__bss,tk_top,4,2       ; entries in use, with the holes
.zerofill __DATA,__bss,tk_cap,4,2
.zerofill __DATA,__bss,tk_file,4,2      ; 1: the file has some of a portal
.zerofill __DATA,__bss,tk_had,4,2       ; 1: there was one since the level was loaded
; the pearls' tickets of the levels as they were saved last
.set KP_DIM, TK_KIND            ; in a TK
.zerofill __DATA,__bss,kp_list,8,3      ; TK[]
.zerofill __DATA,__bss,kp_n,4,2
.zerofill __DATA,__bss,kp_cap,4,2
.text

FN _tkt_left
    ADR x9, kp_n
    str wzr, [x9]
    ret

; forget(w0 dim, w1 1 = place them in the level in place): the kept ones of that dimension are not kept any more
.p2align 2
forget:
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x21, kp_n
    ldr w22, [x21]
    str wzr, [x21]
    ADR x9, kp_list
    ldr x23, [x9]
    mov x24, x23
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr w9, [x23, #KP_DIM]
    cmp w9, w19
    b.eq 2f
    ldr q0, [x23]
    ldr x9, [x23, #TK_LEFT]
    str q0, [x24]
    str x9, [x24, #TK_LEFT]
    add x24, x24, #TK_SIZE
    ldr w9, [x21]
    add w9, w9, #1
    str w9, [x21]
    b 3f
2:  cbz w20, 3f
    ldp w0, w1, [x23]
    ldr x4, [x23, #TK_LEFT]
    mov x5, x4
    mov w2, #TKK_PEARL
    mov w3, #PEARL_LEVEL
    bl place
3:  add x23, x23, #TK_SIZE
    b 1b
9:  LEAVE

; keep(): the pearls' of the level in place, instead of those kept of it. Without memory some are not
.p2align 2
keep:
    ENTER
    ADR x9, _lvl_main
    ldr w19, [x9, #LVL_DIM]
    mov w0, w19
    mov w1, #0
    bl forget
    ADR x9, tk_list
    ldr x20, [x9]
    ADR x9, tk_top
    ldr w21, [x9]
    ADR x22, kp_n
    ADR x23, kp_list
    ADR x24, kp_cap
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr w9, [x20, #TK_KIND]
    cmp w9, #TKK_PEARL
    b.ne 3f
    ldr w25, [x22]
    ldr w9, [x24]
    cmp w25, w9
    b.lo 2f
    lsl w26, w9, #1
    cmp w9, #0
    mov w10, #16
    csel w26, w26, w10, ne
    mov w9, #TK_SIZE
    umull x1, w26, w9
    ldr x0, [x23]
    bl _realloc
    cbz x0, 9f
    str x0, [x23]
    str w26, [x24]
2:  ldr x9, [x23]
    mov w10, #TK_SIZE
    umaddl x9, w25, w10, x9
    ldr q0, [x20]
    ldr x10, [x20, #TK_LEFT]
    str q0, [x9]
    str x10, [x9, #TK_LEFT]
    str w19, [x9, #KP_DIM]
    add w25, w25, #1
    str w25, [x22]
3:  add x20, x20, #TK_SIZE
    b 1b
9:  LEAVE

FN _tkt_add
    mov w3, #PORTAL_LEVEL
    mov x4, #PORTAL_TICKS
    cmp w2, #TKK_PEARL
    b.ne 1f
    mov w3, #PEARL_LEVEL
    mov x4, #PEARL_TICKS
1:  cmp w2, #TKK_WAIT
    b.ne 1f
    mov w3, #WAIT_LEVEL
    mov x4, #WAIT_TICKS
1:  mov x5, x4
; place(w0 cx, w1 cz, w2 TKK_*, w3 level, x4 ticks left, x5 ticks when it is there already) -> 0/-1
place:
    ENTER 16
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_AUTH]
    cbz w9, 8f
    ADR x24, tk_list
    ldr x25, [x24]
    ADR x26, tk_top
    ldr w27, [x26]
    mov w28, #-1                        ; a hole
    mov w9, #0
    mov x10, x25
1:  cmp w9, w27
    b.hs 3f
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #TK_LEVEL]
    cbnz w14, 2f
    cmn w28, #1
    csel w28, w9, w28, eq
    b 21f
2:  cmp w11, w19
    ccmp w12, w20, #0, eq
    ccmp w13, w22, #0, eq
    ccmp w14, w21, #0, eq
    b.ne 21f
    str x5, [x10, #TK_LEFT]
    b 9f
21: add x10, x10, #TK_SIZE
    add w9, w9, #1
    b 1b
3:  tbz w28, #31, 5f
    mov w28, w27
    ADR x9, tk_cap
    ldr w9, [x9]
    cmp w27, w9
    b.lo 4f
    lsl w10, w9, #1
    cmp w9, #0
    mov w11, #16
    csel w10, w10, w11, ne
    str w10, [sp]
    mov w11, #TK_SIZE
    umull x1, w10, w11
    mov x0, x25
    bl _realloc
    cbz x0, 8f
    mov x25, x0
    str x0, [x24]
    ldr w10, [sp]
    ADR x9, tk_cap
    str w10, [x9]
4:  add w9, w27, #1
    str w9, [x26]
5:  mov w9, #TK_SIZE
    umaddl x9, w28, w9, x25
    stp w19, w20, [x9]
    stp w22, w21, [x9, #TK_LEVEL]
    str x23, [x9, #TK_LEFT]
    ADR x9, _lvl_tkt
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, tk_had
    mov w10, #1
    str w10, [x9]
    mov w0, w28
    bl ask
9:  mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; ask(w0 its number): its chunks are wanted. What is not to be had now is asked for again with the next tick. A ticket counts in squares and
; loads all up to TKL_FULL, n = TKL_FULL - level chunks away; _stream_area counts in circles, and has blocks where what is left of the way,
; one chunk nearer on both axes, is within its radius: the smallest one that has the corners is n - 1 times the square root of 2, rounded up
ask:
    ADR x9, tk_list
    ldr x9, [x9]
    mov w10, #TK_SIZE
    umaddl x9, w0, w10, x9
    ldp w1, w2, [x9]
    ldr w3, [x9, #TK_LEVEL]
    mov w10, #TKL_FULL - 1
    subs w3, w10, w3
    csel w3, w3, wzr, gt
    mul w3, w3, w3
    lsl w3, w3, #1
    ucvtf d0, w3
    fsqrt d0, d0
    fcvtpu w3, d0
    cmp w3, #1
    csinc w3, w3, wzr, hs
    ldr w10, [x9, #TK_KIND]
    cmp w10, #TKK_WAIT
    mov w10, #WAIT_AREA
    csel w3, w10, w3, eq
    cmp w3, #MAX_AREA
    mov w10, #MAX_AREA
    csel w3, w3, w10, lo
    add w0, w0, #SLOT0
    b _stream_area

FN _tkt_at
    ldr d0, [x0]
    ldr d1, [x0, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    asr w0, w0, #4
    asr w1, w1, #4
    mov w2, #TKK_PORTAL
    b _tkt_add

FN _tkt_rect
    ENTER
    ldr w19, [x0, #RC_POS]
    ldr w20, [x0, #RC_POS+8]
    ldr w9, [x0, #RC_W]
    ldr w10, [x0, #RC_AXIS]
    sub w9, w9, #1
    cmp w10, #0
    csel w11, w9, wzr, ne
    csel w12, wzr, w9, ne
    add w21, w19, w11
    add w22, w20, w12
    asr w19, w19, #4
    asr w20, w20, #4
    asr w21, w21, #4
    asr w22, w22, #4
1:  mov w23, w19
2:  mov w0, w23
    mov w1, w20
    mov w2, #TKK_PORTAL
    bl _tkt_add
    add w23, w23, #1
    cmp w23, w21
    b.le 2b
    add w20, w20, #1
    cmp w20, w22
    b.le 1b
    LEAVE

; ready(x0 TK*) -> w0 1 when its time runs: the chunk has its light, and those around it are there, 2 for one that ticks entities, 1 for one
; that ticks blocks (portal_ticket_can_expire)
ready:
    ENTER
    ldp w19, w20, [x0]
    ldr w9, [x0, #TK_LEVEL]
    mov w21, #2
    cmp w9, #TKL_ENTITY
    b.le 1f
    cmp w9, #TKL_BLOCK
    cset w21, eq
1:  ADR x24, _lvl_main
    mov x0, x24
    mov w1, w19
    mov w2, w20
    bl _lvl_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 8f
    neg w22, w21
2:  neg w23, w21
3:  mov x0, x24
    add w1, w19, w23
    add w2, w20, w22
    bl _lvl_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 8f
    add w23, w23, #1
    cmp w23, w21
    b.le 3b
    add w22, w22, #1
    cmp w22, w21
    b.le 2b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

FN _tkt_tick
    ENTER
    ADR x19, tk_list
    ldr x19, [x19]
    ADR x21, tk_top
    ADR x22, _lvl_tkt
    mov w20, #0
1:  ldr w9, [x21]
    cmp w20, w9
    b.hs 4f
    ldr w9, [x19, #TK_KIND]
    cbz w9, 3f
    mov x0, x19
    bl ready
    cbz w0, 2f
    ldr x9, [x19, #TK_LEFT]
    sub x9, x9, #1
    str x9, [x19, #TK_LEFT]
    tbz x9, #63, 2f
    str wzr, [x19, #TK_KIND]
    ldr w9, [x22]
    sub w9, w9, #1
    str w9, [x22]
    add w0, w20, #SLOT0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _stream_area
    b 3f
2:  mov w0, w20
    bl ask
3:  add x19, x19, #TK_SIZE
    add w20, w20, #1
    b 1b
4:  ldr w9, [x22]
    cbnz w9, 9f
    str wzr, [x21]                      ; nothing but holes
9:  LEAVE

FN _tkt_reach
    mov w0, #255
    ADR x9, _lvl_tkt
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, tk_list
    ldr x9, [x9]
    ADR x10, tk_top
    ldr w10, [x10]
1:  cbz w10, 9f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldp w13, w14, [x9, #TK_LEVEL]
    add x9, x9, #TK_SIZE
    cbz w14, 1b
    subs w11, w1, w11
    cneg w11, w11, mi
    subs w12, w2, w12
    cneg w12, w12, mi
    cmp w11, w12
    csel w11, w11, w12, hi
    add w13, w13, w11
    cmp w13, #TKL_FULL
    b.gt 1b                             ; too far away, or one that gives nothing, not even to its own chunk
    cmp w13, w0
    csel w0, w13, w0, lo
    b 1b
9:  ret

FN _tkt_over
    ADR x9, tk_had
    ldr w9, [x9]
    ADR x10, _lvl_tkt
    ldr w10, [x10]
    cmp w9, #0
    ccmp w10, #0, #0, ne
    cset w0, eq
    ret

FN _tkt_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, tk_list
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
.irp v, tk_top, tk_cap, tk_file, tk_had, _lvl_tkt
    ADR x9, \v
    str wzr, [x9]
.endr
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the file

; old(NV *list) -> x0 the bytes it points into, for _free, or 0: the tickets of the file. The type is 0 when it has none, or none we know
old:
    ENTER NV_SIZE
    mov x19, x0
    str wzr, [x19, #16]
    mov x0, sp
    CSTR x1, "chunk_tickets"
    bl _save_dimdat_read
    mov x20, x0
    cbz x0, 9f
    mov x0, x19
    mov x1, sp
    CSTR x2, "tickets"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 1f
    ldr w9, [x19, #NV_ELEM]
    cmp w9, #TAG_COMPOUND
    b.eq 9f
1:  str wzr, [x19, #16]
9:  mov x0, x20
    LEAVE

; ours(const NV *entry) -> w0 1: of a portal
ours:
    ENTER NV_SIZE
    mov x1, x0
    mov x0, sp
    CSTR x2, "type"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "minecraft:portal"
    bl _nbtr_is
9:  LEAVE

; walk(w0 1 = place them) -> w0 how many of a portal the file has that we can read, w1 1: it has some, readable or not
.set W_LIST, 0
.set W_NI, 48
.set W_E, 80
.set W_V, 128
.set W_SIZE, 176
walk:
    ENTER W_SIZE
    mov w19, w0
    mov w20, #0
    mov w21, #0
    add x0, sp, #W_LIST
    bl old
    mov x22, x0
    ldr w9, [sp, #W_LIST+16]
    cbz x0, 9f
    cbz w9, 9f
    add x0, sp, #W_NI
    add x1, sp, #W_LIST
    bl _nbtr_iter
1:  add x0, sp, #W_NI
    add x1, sp, #W_E
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #W_E
    bl ours
    cbz w0, 1b
    mov w21, #1
.macro TGET key
    add x0, sp, #W_V
    add x1, sp, #W_E
    CSTR x2, "\key"
    bl _nbtr_get
.endm
    TGET "chunk_pos"
    cmp w0, #TAG_INTS
    b.ne 1b
    ldr w9, [sp, #W_V+NV_COUNT]
    cmp w9, #2
    b.ne 1b
    ldr x9, [sp, #W_V+NV_PTR]
    ldp w23, w24, [x9]
    rev w23, w23
    rev w24, w24
    TGET "level"
    cmp w0, #TAG_INT
    b.ne 1b
    add x0, sp, #W_V
    bl _nbtr_int
    mov w25, w0
    tbnz w25, #31, 1b
    mov x26, #0
    TGET "ticks_left"
    cbz w0, 2f
    cmp w0, #TAG_LONG                   ; byte, short, int, long
    b.hi 1b
    add x0, sp, #W_V
    bl _nbtr_int
    mov x26, x0
2:  add w20, w20, #1
    cbz w19, 1b
    mov w0, w23
    mov w1, w24
    mov w2, #TKK_PORTAL
    mov w3, w25
    mov x4, x26
    mov x5, #PORTAL_TICKS               ; TicketStorage.addTicket: the second on a chunk begins the first's time anew
    bl place
    b 1b
9:  mov x0, x22
    bl _free
    mov w0, w20
    mov w1, w21
    LEAVE

FN _tkt_load
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_AUTH]
    cbz w9, 1f
    mov w0, #1
    bl walk
    ADR x9, tk_file
    str w1, [x9]
    ADR x9, _lvl_main
    ldr w0, [x9, #LVL_DIM]
    mov w1, #1
    bl forget
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

FN _tkt_saved
    ADR x9, kp_list
    ldr x9, [x9]
    ADR x10, kp_n
    ldr w10, [x10]
1:  cbz w10, 2f
    ldr w11, [x9, #KP_DIM]
    add x9, x9, #TK_SIZE
    sub w10, w10, #1
    cmp w11, w0
    b.ne 1b
    mov w0, #1
    ret
2:  ENTER
    bl _dim_as
    mov w19, w0
    mov w0, #0
    bl walk
    mov w20, w0
    mov w0, w19
    bl _dim_as
    cmp w20, #0
    cset w0, ne
    LEAVE

.set S_NW, W_SIZE
.set S_SIZE, W_SIZE+NW_SIZE
FN _tkt_save
    ENTER S_SIZE
    bl keep
    ADR x19, tk_list
    ldr x19, [x19]
    ADR x20, tk_top
    ldr w20, [x20]
    mov w21, #0                         ; of a portal
    mov x9, x19
    mov w10, w20
1:  cbz w10, 2f
    ldr w11, [x9, #TK_KIND]
    add x9, x9, #TK_SIZE
    sub w10, w10, #1
    cmp w11, #TKK_PORTAL
    cinc w21, w21, eq
    b 1b
2:  ADR x26, tk_file
    ldr w9, [x26]
    orr w9, w9, w21
    mov w25, #0
    cbz w9, 9f
    add x24, sp, #S_NW
    mov x0, x24
    bl _nbtw_init
    mov x0, x24
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #W_LIST
    bl old
    mov x22, x0
    mov w23, w21
    mov w27, #0                         ; 0 count what stays, 1 write it
3:  ldr w9, [sp, #W_LIST+16]
    cbz x22, 5f
    cbz w9, 5f
    add x0, sp, #W_NI
    add x1, sp, #W_LIST
    bl _nbtr_iter
4:  add x0, sp, #W_NI
    add x1, sp, #W_E
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_COMPOUND
    b.ne 4b
    add x0, sp, #W_E
    bl ours
    cbnz w0, 4b
    cbnz w27, 41f
    add w23, w23, #1
    b 4b
41: ldp x1, x2, [sp, #W_E+NV_PTR]
    sub x2, x2, x1
    mov x0, x24
    bl _nbtw_raw
    b 4b
5:  cbnz w27, 6f
    mov w27, #1
    mov x0, x24
    CSTR x1, "tickets"
    mov w2, #TAG_COMPOUND
    cmp w23, #0
    csel w2, w2, wzr, ne
    mov w3, w23
    bl _nbtw_list
    b 3b
6:  mov x0, x22
    bl _free
7:  cbz w20, 8f
    ldr w9, [x19, #TK_KIND]
    cmp w9, #TKK_PORTAL
    b.ne 72f
    mov x0, x24
    CSTR x1, "type"
    CSTR x2, "minecraft:portal"
    bl _nbtw_string
    mov x0, x24
    CSTR x1, "level"
    ldrsw x2, [x19, #TK_LEVEL]
    bl _nbtw_int
    mov x0, x24
    CSTR x1, "chunk_pos"
    add x2, x19, #TK_X
    mov w3, #2
    bl _nbtw_ints
    ldr x2, [x19, #TK_LEFT]
    cbz x2, 71f
    mov x0, x24
    CSTR x1, "ticks_left"
    bl _nbtw_long
71: mov x0, x24
    bl _nbtw_end
72: add x19, x19, #TK_SIZE
    sub w20, w20, #1
    b 7b
8:  mov x0, x24
    bl _nbtw_end
    CSTR x0, "chunk_tickets"
    mov x1, x24
    bl _save_dimdat_write
    mov w25, w0
    mov x0, x24
    bl _nbtw_free
    cbnz w25, 9f
    cmp w21, #0
    cset w9, ne
    str w9, [x26]
9:  mov w0, w25
    LEAVE

FN _tkt_save_all
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _tkt_save
    mov w2, w0
    ADR x0, _tkt_save
    mov w1, #0
    ldp x29, x30, [sp], #16
    b _dim_each
