; Entities from a file through the game's own load and save: test/entoracle.py makes the file from what Horizon's server wrote and
; compares. All real modules but main.s (built as test/t_creaking.s is).     usage: run IN OUT [1 = they live for a tick]
; IN: u32 length, then an NBT compound, again and again. OUT: the same, length 0 where no entity came of it.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set OUT_CAP, 16<<20
.set NV_ROOM, 64
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,nw,64,3
.zerofill __DATA,__bss,root,NV_ROOM,3
.zerofill __DATA,__bss,out,OUT_CAP,4
.text
.p2align 2
world:                                      ; chunks 2..9, lit, empty
    ENTER
    mov w19, #2
1:  mov w20, #2
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #9
    b.le 2b
    add w19, w19, #1
    cmp w19, #9
    b.le 1b
    LEAVE

FN _main
    ENTER 16
    mov w27, w0
    cmp w0, #3
    b.lo 99f
    ldp x25, x26, [x1, #8]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 99f
    bl _jm_init
    bl _sv_init
    cbnz w0, 99f
    mov x0, #0
    bl _bg_init
    bl _bd_reset
    bl _al_init
    bl _land_init
    bl _ui_open
    bl _book_init
    bl _sb_init
    bl _sb_reset
    ADR x0, pl
    mov w9, #104                            ; near those that shall live for a tick
    scvtf d0, w9
    mov w9, #64
    scvtf d1, w9
    fmov d2, d0
    bl _player_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl world
    bl _gc_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _gc_enter
    ADR x0, pl
    bl _gm_enter
    mov x0, x25
    mov x1, sp
    bl _rt_read_file
    cbz x0, 99f
    mov x19, x0                             ; what is left
    ldr x20, [sp]
    add x20, x20, x19
    ADR x21, out
1:  cmp x19, x20
    b.hs 9f
    ldr w22, [x19], #4
    mov x23, x19
    add x19, x19, x22
    str wzr, [x21], #4
    ADR x0, root
    mov x1, x23
    mov x2, x22
    bl _nbtr_root
    cbz w0, 1b
    ADR x0, _lvl_main
    ADR x1, root
    bl _entsave_summon
    cmp x0, #0
    b.le 1b
    mov x24, x0
    cmp w27, #3
    b.eq 2f
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _lvl_tick
    ADR x0, _lvl_main
    bl _bg_tick
    bl _sv_tick
2:  ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    mov x2, x24
    bl _entsave_put
    ADR x9, nw
    ldp x1, x2, [x9]                        ; NW_BUF, NW_LEN
    str w2, [x21, #-4]
    mov x0, x21
    add x21, x21, x2
    bl _memcpy
    ADR x0, nw
    bl _nbtw_free
    ADR x0, _lvl_main
    bl _ent_clear
    b 1b
9:  mov x0, x26
    ADR x1, out
    sub x2, x21, x1
    bl _rt_write_file
    b 98f
99: mov w0, #2
98: LEAVE
