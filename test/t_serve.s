; An open world with all modules of the game but main: chunks -6..6 (and dark ones around them) with stone at y 60..63 and some things on it, the
; host at 0.5 64 0.5 in creative mode. The script builds it, starts it, sends players and compares.
;   python3 -B test/e2e_serve.py
;   run [seconds]     prints "port N" and what the host reads as "host TEXT"; then a line on stdin each:
;   /command | say TEXT | put X Y Z YAW PITCH (the host) | mode N | chunk CX CZ FILE | look N (guest: position, flags)
;   guests N (closes, opens again: new players have mode N) | seats | use X Y Z (the host's right button) | menu | state X Y Z | mined BLOCK (by the host)
;   inv N, gear N (a guest's inventory; what his body has on), items (item entities): a line each, then "end" | id REGISTRY NAME
;   ents: every entity that is no player, as it is after the last tick: ent ID TYPE X Y Z YAW PITCH HEAD VX VY VZ HEALTH FLAGS, then "end"
;   fly X Y Z FLAGS POWER TYPE: a projectile of the host's, or a cloud of dragon's breath |
;   mount VEHICLE RIDER, by their numbers: the vehicle 0 = off it, the rider 0 = the host
;   cost: of the end of a tick, where guests are told what happened, since the last time it was asked
;   run N (ticks at once; prints what the host and the entities are like after each 20: test/split.py compares two builds)
;   time (of encoding chunk 0 0) | take, diff NAME (memdiff.s) | open | close | quit
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"
.set SERVE_DEFS_ONLY, 1
.include "../serve.s"
.set WR, 7                               ; the outermost ones are never lit, as in the game
.zerofill __DATA,__bss,ts_pl,PL_SIZE,4
.zerofill __DATA,__bss,ts_ho,HO_SIZE,4
.zerofill __DATA,__bss,ts_in,4096,4
.zerofill __DATA,__bss,ts_nin,8,3
.zerofill __DATA,__bss,ts_num,48,3
.zerofill __DATA,__bss,ts_sum,8,3
.zerofill __DATA,__bss,ts_word,512,3
.globl ts_pl
.text
.macro SAY text
    CSTR x0, "\text"
    bl say
.endm
.macro IF_WORD text, to                 ; the line begins with it: x19 = what comes after
    mov x0, x20
    CSTR x1, "\text"
    mov x2, #(77f - 76f)
    bl _strncmp
    cbz w0, \to
    .section __TEXT,__const
76: .ascii "\text"
77:
    .text
.endm

say: ; one line to stdout now
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _puts
    mov x0, #0
    bl _fflush
    ldp x29, x30, [sp], #16
    ret
host_reads: ; (cstr, rgb): _gc_say_fn
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    sub sp, sp, #16
    and w9, w1, #0xffffff
    stp x9, x0, [sp]
    CSTR x0, "host %06x %s\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    bl _fflush
    ldp x29, x30, [sp], #48
    ret

; numbers(x19 text) -> ts_num filled, x19 behind them
numbers:
    ENTER 16
    mov w20, #0
    ADR x21, ts_num
1:  mov x0, x19
    mov x1, sp
    bl _strtod
    ldr x9, [sp]
    cmp x9, x19
    b.eq 2f
    mov x19, x9
    str d0, [x21, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #5
    b.lo 1b
2:  ldr x9, [x29, #16]                  ; x19 goes back changed
    str x19, [x29, #16]
    LEAVE

world:
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w23, w0
    mov w19, #-WR
1:  mov w20, #-WR
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_GENERATED
    str w9, [x21, #CH_STATE]
    mov w22, #0
3:  ADR x0, _lvl_main
    and w9, w22, #15
    add w1, w9, w19, lsl #4
    lsr w2, w22, #8
    add w2, w2, #60
    ubfx w9, w22, #4, #4
    add w3, w9, w20, lsl #4
    mov w4, w23
    bl _lvl_raw_set
    add w22, w22, #1
    cmp w22, #1024
    b.ne 3b
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #WR
    b.le 2b
    add w19, w19, #1
    cmp w19, #WR
    b.le 1b
    LEAVE

; relight: what stream.s's light jobs do, at once: every chunk that needs it, and _sc_lit hears which sections changed
.zerofill __DATA,__bss,ts_old,WORLD_H*512,4
.zerofill __DATA,__bss,ts_cost,24,3     ; ticks of the clock at the end of the tick, how often, the longest
relight:
    ENTER 80
    mov w19, #-(WR - 1)
1:  mov w20, #-(WR - 1)
2:  mov w0, w19
    mov w1, w20
    mov x2, sp
    bl _world_neighbors
    ldr x21, [sp, #4*8]
    ldr w9, [x21, #CH_LDIRTY]
    ldr w22, [x21, #CH_STATE]
    cbz w9, 8f
    str wzr, [x21, #CH_LDIRTY]
    MOV32 x23, CH_LIGHT
    add x23, x23, x21
    ADR x0, ts_old
    mov x1, x23
    MOV32 x2, WORLD_H*256
    bl _memcpy
    mov x0, sp
    bl _light_chunk
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    cmp w22, #CS_LIT
    b.ne 8f
    mov w24, #0
    mov w25, #0
3:  ADR x0, ts_old
    add x0, x0, x25, lsl #12
    add x1, x23, x25, lsl #12
    mov x2, #4096
    bl _memcmp
    cmp w0, #0
    cset w9, ne
    lsl w9, w9, w25
    orr w24, w24, w9
    add w25, w25, #1
    cmp w25, #WORLD_H/16
    b.ne 3b
    cbz w24, 8f
    mov x0, x21
    mov w1, w24
    bl _sc_lit
8:  add w20, w20, #1
    cmp w20, #WR
    b.lt 2b
    add w19, w19, #1
    cmp w19, #WR
    b.lt 1b
    LEAVE

; tick: as in main.s
tick:
    ENTER
    bl _srv_tick_begin
    ADR x0, ts_pl
    bl _player_tick
    bl _sv_tick
    bl _gm_tick
    ADR x0, _sv_vit
    bl _sb_tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _gc_tick
    ADR x0, _lvl_main
    bl _lvl_tick
    ADR x0, _lvl_main
    bl _bg_tick
    bl relight
    bl _srv_live
    bl look_sum                              ; the host's entities are only looked at when guests are told about them
    mov x19, x0
    bl _mach_absolute_time
    mov x20, x0
    bl _srv_tell
    bl _mach_absolute_time
    sub x20, x0, x20
    ADR x9, ts_cost
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    add x10, x10, x20
    add x11, x11, #1
    cmp x12, x20
    csel x12, x12, x20, hi
    stp x10, x11, [x9]
    str x12, [x9, #16]
    bl look_sum
    cmp x0, x19
    b.eq 1f
    SAY "FAIL  an entity was changed by telling guests about it"
1:  LEAVE

look_sum: ; () -> x0: of all bytes of all entities but the players' bodies
    ENTER 16
    str xzr, [sp]
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:player"
    bl _reg_find
    str w0, [sp, #8]
    ADR x0, _lvl_main
    ADR x1, look_one
    mov x2, sp
    bl _ent_each
    ldr x0, [sp]
    LEAVE
look_one: ; (EN*, {u64 sum, i32 player})
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #8]
    cmp w9, w10
    b.eq 9f
    ldr x11, [x1]
    MOV64 x13, 0x9e3779b97f4a7c15
    add x12, x0, #1024               ; E_STRIDE of entity.s
1:  ldr x10, [x0], #8
    eor x11, x11, x10
    mul x11, x11, x13
    eor x11, x11, x11, lsr #29
    cmp x0, x12
    b.lo 1b
    str x11, [x1]
9:  ret

open:
    ENTER
    ADR x0, ts_ho
    bl _srv_open
    str w0, [sp, #-16]!
    ADR x9, _srv_error
    ldr x9, [x9]
    str x9, [sp, #8]
    CSTR x0, "port %d %s\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    bl _fflush
    LEAVE

; line(x20): one command
line:
    ENTER 32
    ldrb w9, [x20]
    cmp w9, #'/'
    b.ne 1f
    mov x0, x20
    bl _gc_line
    LEAVE
1:  IF_WORD "say ", 10f
    IF_WORD "put ", 11f
    IF_WORD "mode ", 12f
    IF_WORD "chunk ", 13f
    IF_WORD "look ", 14f
    IF_WORD "take", 15f
    IF_WORD "diff ", 16f
    IF_WORD "open", 17f
    IF_WORD "close", 18f
    IF_WORD "quit", 19f
    IF_WORD "time", 21f
    IF_WORD "guests ", 22f
    IF_WORD "seats", 23f
    IF_WORD "use ", 24f
    IF_WORD "menu", 25f
    IF_WORD "state ", 26f
    IF_WORD "mined ", 28f
    IF_WORD "inv ", 30f
    IF_WORD "gear ", 31f
    IF_WORD "items", 32f
    IF_WORD "ents", 35f
    IF_WORD "cost", 36f
    IF_WORD "fly ", 37f
    IF_WORD "mount ", 39f
    IF_WORD "run ", 34f
    IF_WORD "id ", 33f
    IF_WORD "again", 40f
    SAY "what?"
    LEAVE
10: add x0, x20, #4
    bl _srv_chat
    LEAVE
36: ADR x9, ts_cost
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    mov x13, #125                       ; 24 MHz: 125/3 ns
    mov x14, #3000
    mul x10, x10, x13
    udiv x10, x10, x14
    cmp x11, #0
    csinc x11, x11, xzr, ne
    udiv x10, x10, x11
    mul x12, x12, x13
    udiv x12, x12, x14
    stp x10, x12, [sp, #-32]!
    str x11, [sp, #16]
    CSTR x0, "cost %d us, at most %d us, %d ticks\n"
    bl _printf
    add sp, sp, #32
    mov x0, #0
    bl _fflush
    LEAVE
39: add x19, x20, #6
    bl numbers
    ADR x21, ts_num
    ldp d0, d1, [x21]
    fcvtzs w0, d0
    fcvtzs w1, d1
    MOV32 w9, 0x7fffffff
    cmp w1, #0
    csel w1, w9, w1, eq
    cbz w0, 391f
    bl _veh_link
    LEAVE
391: mov w0, w1
    bl _veh_unlink
    LEAVE
37: add x19, x20, #4                    ; as if the host had shot it
    bl numbers
    add x20, x19, #1
    ADR x21, ts_num
    mov x0, x20
    bl _ent_find
    mov w22, w0
    mov x0, x20
    CSTR x1, "minecraft:area_effect_cloud"
    bl _strcmp
    mov w23, w0
    ADR x0, _lvl_main
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    cbz w23, 371f
    mov w1, w22
    MOV32 w2, 0x7fffffff
    bl _proj_new
    cbz x0, 372f
    ldr d0, [x21, #24]
    fcvtzu w9, d0
    ldr w10, [x0, #EN_EXTRA]            ; PJ_FLAGS
    orr w9, w9, w10
    str w9, [x0, #EN_EXTRA]
    ldr d0, [x21, #32]
    str d0, [x0, #EN_EXTRA + 24]        ; PJ_ACCEL
    mov w9, #2000
    str w9, [x0, #EN_DATA0 + 4]         ; PR_LIFETIME
    mov x9, #0x3fb0000000000000         ; 1/16
    str x9, [x0, #EN_VEL + 8]
    LEAVE
371: MOV32 w1, 0x7fffffff
    mov x2, #0
    bl _cloud_spawn
    cbnz x0, 373f
372: SAY "FAIL  it does not fly"
373: LEAVE
35: ADR x0, _lvl_main
    ADR x1, ent_line
    mov x2, #0
    bl _ent_each
    SAY "end"
    LEAVE
11: add x19, x20, #4
    bl numbers
    ADR x9, ts_num
    ADR x10, ts_pl
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldr d4, [x9, #32]
    stp d0, d1, [x10, #PL_POS]
    str d2, [x10, #PL_POS + 16]
    stp d0, d1, [x10, #PL_PREV]
    str d2, [x10, #PL_PREV + 16]
    stp xzr, xzr, [x10, #PL_VEL]
    str xzr, [x10, #PL_VEL + 16]
    fcvt s3, d3
    fcvt s4, d4
    stp s3, s4, [x10, #PL_YAW]
    LEAVE
40: bl _sv_respawn                      ; the host lives again, where he is
    LEAVE
12: add x0, x20, #5
    bl _atoi
    ADR x9, ts_pl
    str w0, [x9, #PL_MODE]
    LEAVE
13: ; the chunk as it is here: states, then light
    add x19, x20, #6
    bl numbers
    ADR x9, ts_num
    ldp d0, d1, [x9]
    fcvtzs w0, d0
    fcvtzs w1, d1
    bl _world_get_chunk
    mov x21, x0
    ldrb w9, [x19], #1                  ; the space
    mov x0, x19
    CSTR x1, "wb"
    bl _fopen
    mov x22, x0
    add x0, x21, #CH_BLOCKS
    MOV32 x1, CH_SIZE - CH_BLOCKS
    mov x2, #1
    mov x3, x22
    bl _fwrite
    mov x0, x22
    bl _fclose
    SAY "written"
    LEAVE
14: add x0, x20, #5
    bl _atoi
    bl _srv_guest
    cbz x0, 20f
    mov x21, x0
    ldr x22, [x21, #SG_PL]
    ldr w0, [x21, #SG_ID]
    bl _ent_by_id
    mov x23, x0
    ldr w9, [x21, #SG_FLAGS]
    ldr w10, [x21, #SG_FLOAT]
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    ldp s3, s4, [x22, #PL_YAW]
    fcvt d3, s3
    fcvt d4, s4
    movi d5, #0
    cbz x23, 141f
    ldr d5, [x23, #EN_POS]
141: sub sp, sp, #64
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    stp x9, x10, [sp, #48]
    CSTR x0, "guest %.17g %.17g %.17g %.9g %.9g body %.17g flags %d float %d\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    bl _fflush
    LEAVE
20: SAY "no guest"
    LEAVE
21: mov x0, #5                          ; with a generator, whose biomes are part of it
    bl _gen_init
    mov w0, #0
    mov w1, #0
    bl _world_get_chunk
    mov x21, x0
    bl _mach_absolute_time
    mov x22, x0
    mov w23, #100
211: mov x0, x21
    bl _sc_encode
    subs w23, w23, #1
    b.ne 211b
    bl _mach_absolute_time
    sub x22, x0, x22
    ADR x2, ts_old
    mov w23, #100
    bl _mach_absolute_time
    mov x24, x0
212: lsl w0, w23, #3                     ; far from each other, so that nothing is known already
    neg w1, w0
    ADR x2, ts_old
    bl _gen_biomes
    subs w23, w23, #1
    b.ne 212b
    mov w25, w0
    bl _mach_absolute_time
    sub x24, x0, x24
    mov x9, #2400                       ; to microseconds each
    udiv x22, x22, x9
    udiv x24, x24, x9
    sub sp, sp, #32
    stp x22, x24, [sp]
    str x25, [sp, #16]
    CSTR x0, "us %d of which biomes %d (%d)\n"
    bl _printf
    add sp, sp, #32
    mov x0, #0
    bl _fflush
    LEAVE
15: ldrb w9, [x20, #4]                  ; "take!": the first time
    cbz w9, 151f
    CSTR x0, "build/t_serve/changed.txt"
    bl _md_open
151: bl _md_take
    SAY "taken"
    LEAVE
16: add x0, x20, #5
    bl _md_diff
    str w0, [sp, #-16]!
    CSTR x0, "different %d\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    bl _fflush
    LEAVE
17: bl open
    LEAVE
18: bl _srv_close
    SAY "closed"
    LEAVE
19: bl _srv_close
    mov w0, #0
    bl _exit
22: add x19, x20, #7
    bl numbers                          ; the world closes and opens again, new players have that mode
    bl _srv_close
    ADR x9, ts_num
    ldr d0, [x9]
    fcvtzs w9, d0
    ADR x10, ts_ho
    str w9, [x10, #HO_MODE]
    bl open
    LEAVE
23: mov w0, #0                          ; the parts of a seat as they are linked
    bl __dyld_get_image_vmaddr_slide
    mov x22, x0
    ADR x19, _srv_tabs
1:  ldr x20, [x19], #8
    cbz x20, 3f
2:  ldp x9, x10, [x20], #16
    cbz x9, 1b
    sub x9, x9, x22
    stp x9, x10, [sp, #-16]!
    CSTR x0, "part %llx %lld\n"
    bl _printf
    add sp, sp, #16
    b 2b
3:  SAY "all"
    LEAVE
24: add x19, x20, #4
    bl numbers                          ; the host clicks on top of that block
    sub sp, sp, #96
    ADR x9, ts_num
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    stp w10, w11, [sp, #HT_X]
    mov w13, #FACE_UP
    stp w12, w13, [sp, #HT_Z]
    stp d0, d1, [sp, #HT_POINT]
    str d2, [sp, #HT_POINT + 16]
    ADR x9, ts_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    stp d0, d1, [sp, #48]
    str d2, [sp, #64]
    stp xzr, xzr, [sp, #72]
    fmov d0, #-1.0
    str d0, [sp, #80]
    str xzr, [sp, #88]
    mov x0, sp
    add x1, sp, #48
    add x2, sp, #72
    bl _sv_use
    add sp, sp, #96
25: ADR x9, _sv_open
    ldr w9, [x9]
    CSTR x0, "open %d\n"
27: str x9, [sp, #-16]!
    bl _printf
    add sp, sp, #16
    mov x0, #0
    bl _fflush
    LEAVE
28: add x0, x20, #6                      ; how many of that block the host has mined
    bl _blk_find
    mov w1, w0
    mov w0, #SBT_MINED
    bl _stat_get
    mov w9, w0
    CSTR x0, "mined %d\n"
    b 27b
26: add x19, x20, #6
    bl numbers
    ADR x9, ts_num
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ADR x0, _lvl_main
    bl _lvl_get
    mov w9, w0
    CSTR x0, "state %d\n"
    b 27b

30: add x0, x20, #4
    bl _atoi
    bl _srv_guest
    cbz x0, 20b
    ldr x9, [x0, #SG_PL]
    ldr w21, [x9, #PL_SLOT]
    ldr x19, [x0, #SG_IV]
    mov w20, #0
301: mov x0, x19
    mov w1, w20
    fmov d0, xzr
    fmov d1, xzr
    fmov d2, xzr
    bl stack
    add x19, x19, #SK_SIZE
    add w20, w20, #1
    cmp w20, #IV_N
    b.lo 301b
    str x21, [sp, #-16]!
    CSTR x0, "held %d\n"
    bl _printf
    add sp, sp, #16
    b 39f
31: add x0, x20, #5
    bl _atoi
    bl _srv_guest
    cbz x0, 20b
    ldr w0, [x0, #SG_ID]
    bl _ent_by_id
    cbz x0, 39f
    add x19, x0, #EN_EQUIP
    mov w20, #0
311: mov x0, x19
    mov w1, w20
    fmov d0, xzr
    fmov d1, xzr
    fmov d2, xzr
    bl stack
    add x19, x19, #SK_SIZE
    add w20, w20, #1
    cmp w20, #6
    b.lo 311b
    b 39f
32: ADR x0, _lvl_main
    ADR x1, item_line
    mov x2, #0
    bl _ent_each
39: SAY "end"
    LEAVE
33: add x19, x20, #3
    mov x0, x19
    mov w1, #' '
    bl _strchr
    strb wzr, [x0], #1
    mov x1, x0
    mov x0, x19
    bl _reg_find
    str x0, [sp, #-16]!
    CSTR x0, "id %d\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    bl _fflush
    LEAVE
34: add x0, x20, #4
    bl _atoi
    mov w21, w0
    ADR x22, ts_sum
    str xzr, [x22]
341: bl tick
    ADR x0, ts_pl
    mov w1, #PL_SIZE
    bl summed
    ADR x0, _sv_vit
    mov w1, #VT_EFF
    bl summed
    ADR x0, _sv_inv
    mov w1, #16                         ; the first slots' items, counts and damage
    bl summed
    ADR x0, _ai_player
    mov w1, #136                        ; up to PV_LEVEL, a pointer
    bl summed
    ADR x0, _lvl_main
    ADR x1, sum_one
    mov x2, #0
    bl _ent_each
    subs w21, w21, #1
    mov w9, #20
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    cbnz w10, 342f
    ldr x9, [x22]
    ADR x10, ts_pl
    ldp d0, d1, [x10, #PL_POS]
    ADR x10, _sv_vit
    ldr s2, [x10, #VT_HEALTH]
    fcvt d2, s2
    ldr w10, [x10, #VT_FOOD]
    sub sp, sp, #48
    stp x21, x9, [sp]
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    str x10, [sp, #40]
    CSTR x0, "sum %d %llx %.17g %.17g health %.9g food %d\n"
    bl _printf
    add sp, sp, #48
342: cbnz w21, 341b
    b 39b
sum_one: ; (EN*, ctx)
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    mov w1, #4
    bl summed
    ldr x0, [sp, #16]
    add x0, x0, #EN_POS
    mov w1, #72                         ; to the end of its speed
    bl summed
    ldp x29, x30, [sp], #32
    ret
summed: ; (ptr, w1 bytes)
    ADR x9, ts_sum
    ldr x10, [x9]
    MOV64 x11, 0x9e3779b97f4a7c15
1:  ldrb w12, [x0], #1
    eor x10, x12, x10, ror #7
    mul x10, x10, x11
    subs w1, w1, #1
    b.ne 1b
    str x10, [x9]
    ret
ent_line: ; (EN*, ctx)
    ENTER 128
    mov x19, x0
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    mov x20, x0
    CSTR x1, "minecraft:player"
    bl _strcmp
    cbz w0, 9f
    ldr w9, [x19, #EN_ID]
    stp x9, x20, [sp]
    ldp q0, q1, [x19, #EN_POS]
    stp q0, q1, [sp, #16]               ; the last of the four is written over
.irp k, 0, 1, 2
    ldr s0, [x19, #EN_YAW + 4*\k]
    fcvt d0, s0
    str d0, [sp, #40 + 8*\k]
.endr
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    stp d0, d1, [sp, #64]
    str d2, [sp, #80]
    ldr s0, [x19, #EN_HEALTH]
    fcvt d0, s0
    str d0, [sp, #88]
    ldr w9, [x19, #EN_FLAGS]
    str x9, [sp, #96]
    CSTR x0, "ent %d %s %.17g %.17g %.17g %.9g %.9g %.9g %.17g %.17g %.17g %.9g %d\n"
    bl _printf
9:  LEAVE
item_line: ; (EN*, ctx)
    ldr x9, [x0, #EN_STACK]
    cbz x9, 1f
    ldr w1, [x0, #EN_ID]
    ldp d0, d1, [x0, #EN_VEL]
    ldr d1, [x0, #EN_POS + 8]
    ldr d2, [x0, #EN_VEL + 16]
    add x0, x0, #EN_STACK
    b stack
1:  ret
; stack(const SK*, w1 number, d0-d2): "stack number item count damage bytes-of-components hash d0 d1 d2", nothing for an empty one
stack:
    ENTER 80
    mov x19, x0
    mov w20, w1
    str d0, [sp, #48]
    stp d1, d2, [sp, #56]
    bl _item_empty
    cbnz w0, 9f
    CSTR x0, "minecraft:item"
    ldr w1, [x19, #SK_ITEM]
    bl _reg_name
    stp x20, x0, [sp]
    ldp w9, w10, [x19, #SK_COUNT]
    stp x9, x10, [sp, #16]
    mov x10, #0
    mov x11, #0
    ldr x9, [x19, #SK_COMP]
    cbz x9, 1f
    ldr w10, [x9, #4]                   ; CM_LEN
    ldr x11, [x9, #8]                   ; CM_HASH
1:  stp x10, x11, [sp, #32]
    CSTR x0, "stack %d %s %d %d %d %llx %.9g %.9g %.9g\n"
    bl _printf
9:  LEAVE

; input(): the whole lines on stdin
input:
    ENTER
    ADR x21, ts_in
    ADR x22, ts_nin
    ldr x23, [x22]
    mov w0, #0
    add x1, x21, x23
    mov x2, #4095
    sub x2, x2, x23
    bl _read
    cmp x0, #0
    b.eq 8f                             ; whoever started it is gone
    b.lt 1f
    add x23, x23, x0
1:  strb wzr, [x21, x23]
    mov x0, x21
    mov w1, #10
    bl _strchr
    cbz x0, 2f
    mov x24, x0
    strb wzr, [x24], #1
    mov x20, x21
    sub x25, x24, x21
    bl line
    mov x0, x21
    mov x1, x24
    sub x23, x23, x25
    mov x2, x23
    bl _memmove
    b 1b
2:  str x23, [x22]
    LEAVE
8:  mov w0, #0
    bl _exit

FN _main
    ENTER 32
    mov w20, #60
    cmp w0, #2
    b.lo 1f
    ldr x0, [x1, #8]
    bl _atoi
    mov w20, w0
1:  mov w0, w20
    bl _alarm
    mov w0, #0
    mov w1, #4                          ; F_SETFL
    mov x9, #4                          ; O_NONBLOCK
    str x9, [sp, #-16]!
    bl _fcntl
    add sp, sp, #16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    bl _sv_init
    bl _al_init
    bl _stand_init
    bl _display_init
    bl _hang_init
    bl _bolt_init
    bl _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    mov w10, #2
    str w10, [x9, #WS_DIFFICULTY]
    bl _book_init
    bl _sb_init
    bl _stat_init
    ADR x9, _ent_gone_fn
    ADR x10, _sb_gone
    str x10, [x9]
    ADR x9, _gc_say_fn
    ADR x10, host_reads
    str x10, [x9]
    ADR x0, _sb_me
    CSTR x1, "Host"
    mov x2, #17
    bl _strlcpy
    ADR x0, ts_pl
    ADR x1, _lvl_main
    bl _sv_enter
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, ts_pl
    bl _player_init
    ADR x9, ts_pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    bl world
    bl relight
    ADR x0, ts_pl
    ADR x1, _lvl_main
    bl _gc_enter
    bl _sb_open
    ADR x0, _sb_me
    bl _stat_open
    CSTR x0, "/gamerule spawn_mobs false"
    bl _gc_line
    CSTR x0, "/gamerule random_tick_speed 0"
    bl _gc_line
    ADR x19, ts_ho
    mov w9, #1
    str w9, [x19, #HO_FLAGS]            ; no online check here
    mov w9, #6
    mov w10, #12
    stp w9, w10, [x19, #HO_VIEW]
    ADR x9, L_motd
    ADR x10, _sb_me
    stp x9, x10, [x19, #HO_MOTD]
    ADR x9, L_uuid
    ldp x9, x10, [x9]
    stp x9, x10, [x19, #HO_UUID]
    ADR x9, ts_pl
    ADR x10, _lvl_main
    stp x9, x10, [x19, #HO_PL]
    ADR x9, L_spawn
    str x9, [x19, #HO_SPAWN]
    bl open
    bl _mach_absolute_time
    mov x21, x0
    ; 24 MHz: 1200000 to a tick
    MOV32 x22, 1200000
2:  bl input
    bl tick
    add x21, x21, x22
    mov x0, x21
    bl _mach_wait_until
    b 2b
.section __TEXT,__const
.p2align 3
L_spawn: .double 0.5, 64.0, 0.5
L_uuid: .byte 0xa5,0x31,0x6c,0x88,0x2c,0x08,0x37,0x63,0xa8,0x15,0xea,0x73,0x0b,0x4e,0x4b,0x7f
L_motd: .asciz "Host - mp"
