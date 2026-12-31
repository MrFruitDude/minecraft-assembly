; Guests' player files (save.s _save_player_load, _save_player_as, _save_player_drop) with all modules of the game but main. test/guestfile.py
; builds it, writes the files and compares them:
;   t_guestfile make <folder>              a new world whose player is Host
;   t_guestfile go <folder> <uuid>...      opens it, writes what the host's file would be to a.nbt, then each guest in his turn: loads,
;       saves and prints both results with where he stands; then the host's again to b.nbt
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set NW_BUF, 0                   ; nbt.s
.set NW_SIZE, 32
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.text
.macro IS v, name
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", #0
.endm

; dump(cstr folder, cstr format of the path): the player's file as it would be now
dump:
    ENTER NW_SIZE+16+1024+16
    mov x19, x0
    mov x20, x1
    add x0, sp, #16
    bl _nbtw_init
    add x0, sp, #16
    ADR x1, pl
    bl _save_player_put
    str x19, [sp]
    add x0, sp, #16+NW_SIZE
    mov x1, #1024
    mov x2, x20
    bl _snprintf
    add x0, sp, #16+NW_SIZE
    ldp x1, x2, [sp, #16+NW_BUF]
    bl _rt_write_file
    IS 0, "written"
    add x0, sp, #16
    bl _nbtw_free
    LEAVE

; fresh(): a new player in pl, bound as a guest's seat is (serve.s seat_new)
fresh:
    ENTER
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, pl
    bl _player_init
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_inv
    bl _vit_bind
    ADR x0, _sv_hand
    mov x1, #1
    mov x2, #2
    bl _hand_init
    LEAVE

FN _main
    ENTER 64
    mov w19, w0
    mov x20, x1
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    bl _gc_init
    bl _book_init
    bl _sb_init
    bl _stat_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    bl fresh
    ADR x0, pl
    ADR x1, _lvl_main
    bl _gc_enter
    mov x0, #0
    CSTR x1, "Host"
    bl _save_owner
    ldr x0, [x20, #16]
    bl _save_init
    IS 0, "the world opens"
    ADR x21, ld
    ldr x9, [x20, #8]
    ldrb w9, [x9]
    cmp w9, #'m'
    b.ne 1f
    add x0, x21, #LD_PLAYER
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    mov x9, #4711
    str x9, [x21, #LD_SEED]
    mov x0, x21
    bl _save_level
    IS 0, "a new world"
    b 9f
1:  mov x0, x21
    bl _save_load_level
    IS 1, "the host is loaded"
    ADR x0, pl
    add x1, x21, #LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
    ldr x0, [x20, #16]
    CSTR x1, "%s/a.nbt"
    bl dump
    mov x22, #3
2:  cmp w22, w19
    b.hs 4f
    ldr x0, [x20, x22, lsl #3]
    CSTR x1, "%16llx%16llx"
    add x9, sp, #32
    add x10, sp, #40
    stp x9, x10, [sp]
    bl _sscanf
    ldp x9, x10, [sp, #32]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [sp, #32]
    bl _srv_seat_bytes
    add x1, x0, #16
    mov x0, #1
    bl _calloc
    mov x23, x0
    mov x0, x23                     ; pl is not in the list: _srv_open puts it there
    bl _srv_seat_swap
    mov w0, #1                      ; as serve.s turn_in does
    bl _adv_hold
.ifdef GC_TURN
    mov w0, #1000
    bl _gc_turn
.endif
    bl fresh
    ADR x9, _port_cool
    mov w10, #5
    str w10, [x9]
    add x0, sp, #32
    ADR x1, pl
    bl _save_player_load
    mov w24, w0
    add x0, sp, #32
    ADR x1, pl
    bl _save_player_as
    mov w25, w0
    ADR x9, pl
    ldp x10, x11, [x9, #PL_POS]
    ldr x12, [x9, #PL_POS+16]
    ADR x9, _port_cool
    ldr w13, [x9]
    sub sp, sp, #64
    stp x24, x25, [sp]
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    CSTR x0, "guest load %d save %d at %g %g %g cooldown %d\n"
    bl _printf
    add sp, sp, #64
    bl _save_player_drop
    mov w0, #0
    bl _adv_hold
.ifdef GC_TURN
    bl _gc_none
    mov w0, #1000
    bl _gc_turn
.endif
    mov x0, x23
    bl _srv_seat_swap
    mov x0, x23
    bl _free
    ADR x0, pl
    add x1, x21, #LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
    add x22, x22, #1
    b 2b
4:  bl _save_player_drop            ; in the host's turn: nothing happens
    add x0, sp, #32                 ; and no guest is loaded in it
    ADR x1, pl
    bl _save_player_load
    add w0, w0, #1
    IS 0, "not in the host's turn"
    ldr x0, [x20, #16]
    CSTR x1, "%s/b.nbt"
    bl dump
9:  CSTR x0, "guestfile"
    bl _t_done
    LEAVE
