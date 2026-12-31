; The clipboard for t_gui.s and t_screens.s: the player's own stays out of the tests.
.include "macros.inc"
.globl _stub_clip
.zerofill __DATA,__bss,_stub_clip,2048,4
FN _clip_set
    mov x1, x0
    ADR x0, _stub_clip
    mov x2, #2048
    b _strlcpy
FN _clip_get
    mov w2, w1
    ADR x1, _stub_clip
    b _strlcpy
; blkgame.s: nobody sleeps here
.globl _bg_sleep_timer
.zerofill __DATA,__common,_bg_sleep_timer,4,2
