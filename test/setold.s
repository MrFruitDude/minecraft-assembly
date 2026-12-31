; What test/t_set.s needs of saveset.s, for objects from before it: a save in the background as main.s did it then (Lautosave, Lsaved).
; For comparison, and to see that test/set_kill.py notices what is lost or doubled
.include "macros.inc"
.globl _set_hold, _set_step_fn, _sset_copies
.zerofill __DATA,__common,_set_hold,4,2
.zerofill __DATA,__common,_set_step_fn,8,3
.zerofill __DATA,__common,_sset_copies,8,2
.zerofill __DATA,__bss,due,4,2
.text
FN _sset_want
    ADR x9, due
    mov w10, #1
    str w10, [x9]
    ret
FN _sset_player
    ret
FN _sset_sync
    ret
FN _sset_synced
    mov w0, #0
    ret
FN _sset_frame
    ADR x9, due
    ldr w0, [x9]
    cbz w0, 1f
    str wzr, [x9]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w0, #1
    ldp x29, x30, [sp], #16
1:  ret
FN _sset_status
    ENTER
    ADR x9, due
    ldr w19, [x9]
    bl _stream_save_status
    mov w20, w0
    bl _ew_status
    cmp w0, #1
    ccmp w20, #1, #4, ne
    ccmp w19, #1, #4, ne
    b.eq 1f
    orr w0, w0, w20
    LEAVE
1:  mov w0, #1
    LEAVE
