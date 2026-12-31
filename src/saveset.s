; A whole save in the background, of one moment, for worlds whose files are written as one set (_set_on, rt.s; docs/WORMHOLES.md, "Saving").
; First the chunks are saved as ever, a few with each frame, and again those that changed meanwhile, until only a few are left. Then, between two
; ticks and in one frame, these few are copied, the entities of all levels go into one batch and the player is written: that is the moment. Until
; all of it is in the set nothing newer may be written (_set_hold); then a worker makes the set complete.
;   _sset_want()           from now on one is to be made. Again while one is under way: then another one after it
;   _sset_frame() -> w0 1  once a frame, between two ticks. 1: the player and what belongs to the whole world are to be written now, by the
;                          caller, who then says _sset_player(w0 0, or not 0 when that failed)
;   _sset_status() -> w0 1 while one is due or under way, else how the last one went: 0 or -1
;   _sset_settle()         one whose moment has been is brought to its end, now. For who has to write in between (_dim_drop)
;   _sset_sync()           before everything is saved at once, with the world standing still: what is under way does not matter any more
;   _sset_synced() -> w0   after it: 0 the set is complete, -1 not; the save before still counts then. Without sets 0
; All on the main thread.
.include "macros.inc"

.set FEW, 8                         ; chunks to copy in one frame. A copy takes about as long as taking down its block entities
.set PASSES, 8                      ; so often at most it goes through the chunks before
.set FRAMES, 3000                   ; and for so many frames
.set S_STATE, 0
.set S_WANT, 4
.set S_PASS, 8
.set S_FRAME, 12
.set S_RESULT, 16
.set S_BAD, 20
.set S_DONE, 24                     ; u32 the worker is done, and what it says
.set S_SAID, 28
.set ST_IDLE, 0
.set ST_PASS, 1
.set ST_HOLD, 2                     ; the last jobs of it end
.set ST_WRITE, 3                    ; the moment has been
.set ST_MARK, 4
.zerofill __DATA,__bss,ss,32,3
.globl _sset_copies                 ; u32[2] how many chunks were copied last, and at most; for tests
.zerofill __DATA,__common,_sset_copies,8,2

FN _sset_want
    ADR x9, ss
    mov w10, #1
    str w10, [x9, #S_WANT]
    ret

FN _sset_status
    ADR x9, ss
    ldp w10, w11, [x9, #S_STATE]    ; and S_WANT
    ldr w0, [x9, #S_RESULT]
    orr w10, w10, w11
    cmp w10, #0
    csinc w0, w0, wzr, eq
    ret

FN _sset_frame
    ADR x9, ss
    ldp w10, w11, [x9, #S_STATE]
    orr w10, w10, w11
    cbnz w10, 1f
    mov w0, #0
    ret
1:  ENTER
    ADR x19, ss
    ADR x20, _set_hold
    ldr w9, [x19, #S_STATE]
    cmp w9, #ST_HOLD
    b.eq 3f
    b.hi 5f
    cbnz w9, 2f
    str wzr, [x19, #S_WANT]
    mov w9, #ST_PASS
    str w9, [x19, #S_STATE]
    mov w9, #1
    stp w9, wzr, [x19, #S_PASS]     ; and S_FRAME
    ADR x9, _set_err                ; what could not be written is in memory still and comes again
    str wzr, [x9]
    bl _stream_save_async
    b 8f
2:  ldr w9, [x19, #S_FRAME]
    add w9, w9, #1
    str w9, [x19, #S_FRAME]
    mov w10, #FRAMES
    cmp w9, w10
    b.hs 21f
    bl _stream_save_status
    cmp w0, #1
    b.eq 8f
    ADR x9, _set_err
    ldr w9, [x9]
    cbnz w9, 7f
    bl _stream_tally
    cmp w0, #FEW
    b.ls 21f
    ldr w9, [x19, #S_PASS]
    add w9, w9, #1
    str w9, [x19, #S_PASS]
    cmp w9, #PASSES
    b.hi 21f
    bl _stream_save_async
    b 8f
21: mov w9, #1
    str w9, [x20]
    mov w9, #ST_HOLD
    str w9, [x19, #S_STATE]
3:  bl _stream_tally
    mov w21, w0
    cbnz w1, 8f
    bl _ew_status
    cmp w0, #1
    b.eq 8f
    ADR x9, _set_err
    ldr w9, [x9]
    cbnz w9, 7f
    ADR x9, _sset_copies            ; the moment
    ldr w10, [x9, #4]
    cmp w21, w10
    csel w10, w21, w10, hi
    stp w21, w10, [x9]
    bl _stream_freeze
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w9, #2
    str w9, [x20]
    mov w9, #ST_WRITE
    str w9, [x19, #S_STATE]
    bl _set_later_begin             ; what the caller writes now is written by a worker
    mov w0, #1
    LEAVE
5:  cmp w9, #ST_MARK
    b.eq 6f
    bl _set_later_busy
    cbnz w0, 8f
    bl _stream_tally
    cbnz w1, 8f
    bl _ew_status
    cmp w0, #1
    b.eq 8f
    ADR x9, _set_err
    ldr w9, [x9]
    cbnz w9, 7f
    str wzr, [x19, #S_DONE]
    mov w9, #ST_MARK
    str w9, [x19, #S_STATE]
    ADR x0, mark
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov w4, #1
    bl _jobs_submit
    cbnz w0, 8f
    bl mark                         ; no workers
6:  add x9, x19, #S_DONE
    ldar w9, [x9]
    cbz w9, 8f
    bl over
8:  mov w0, #0
    LEAVE
7:  mov w9, #-1
    str w9, [x19, #S_SAID]
    bl over
    b 8b

; _sset_player(w0)
FN _sset_player
    ADR x9, ss
    str w0, [x9, #S_BAD]
    b _set_later_end

.p2align 2
mark:                               ; on a worker
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #1
    bl _set_commit
    ADR x9, ss
    str w0, [x9, #S_SAID]
    add x9, x9, #S_DONE
    mov w10, #1
    stlr w10, [x9]
    mov x0, #0
    ldp x29, x30, [sp], #16
    ret

; over(): S_SAID is how it went. A chunk that may not be written, as its record cannot be read, is told but holds up nobody
.p2align 2
over:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, ss
    ldr w10, [x9, #S_SAID]
    cbz w10, 1f
    bl _set_bad
1:  bl _stream_save_status
    ADR x9, ss
    ldr w10, [x9, #S_SAID]
    ldr w11, [x9, #S_BAD]
    orr w10, w10, w11
    cmp w0, #0
    ccmp w10, #0, #0, ge
    csetm w10, ne
    str w10, [x9, #S_RESULT]
    str wzr, [x9, #S_BAD]
    str wzr, [x9, #S_STATE]
    ADR x9, _set_hold
    str wzr, [x9]
    ldp x29, x30, [sp], #16
    ret

FN _sset_settle
    ENTER
    ADR x19, ss
    ldr w9, [x19, #S_STATE]
    cmp w9, #ST_HOLD
    b.lo 9f
    b.hi 1f
    mov w9, #ST_PASS                ; not yet: it looks once more
    str w9, [x19, #S_STATE]
    ADR x9, _set_hold
    str wzr, [x9]
    b 9f
1:  cmp w9, #ST_MARK
    b.eq 4f
    mov w0, #0
    bl _set_later_wait
    bl _stream_saves_end
2:  bl _ew_status
    cmp w0, #1
    b.ne 3f
    mov w0, #50
    bl _usleep
    b 2b
3:  mov w9, #-1
    str w9, [x19, #S_SAID]
    ADR x9, _set_err
    ldr w9, [x9]
    cbnz w9, 5f
    bl mark
4:  add x9, x19, #S_DONE
    ldar w9, [x9]
    cbnz w9, 5f
    mov w0, #50
    bl _usleep
    b 4b
5:  bl over
9:  LEAVE

FN _sset_sync
    ENTER
    ADR x19, ss
    ldr w9, [x19, #S_STATE]
    cmp w9, #ST_MARK
    b.ne 1f
    bl _sset_settle
1:  str xzr, [x19, #S_STATE]        ; and S_WANT
    str wzr, [x19, #S_BAD]
    ADR x9, _set_hold
    str wzr, [x9]
    mov w0, #0
    bl _set_later_wait
    ADR x9, _set_err
    str wzr, [x9]
    mov w0, #1                      ; once more what the disk refused
    bl _set_later_wait
    LEAVE

FN _sset_synced
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _set_err
    ldr w9, [x9]
    cbnz w9, 1f
    mov w0, #1
    bl _set_commit
    cbz w0, 2f
1:  bl _set_bad
    mov w0, #-1
2:  ADR x9, ss
    str w0, [x9, #S_RESULT]
    ldp x29, x30, [sp], #16
    ret
