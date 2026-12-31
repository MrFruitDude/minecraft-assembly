; Runtime: memory, files, time, formatting. Everything else builds on this.
.include "macros.inc"

; _rt_alloc(size) -> zeroed memory. Never returns NULL.
FN _rt_alloc
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    mov x0, #1
    bl _calloc
    cbz x0, 1f
    ldp x29, x30, [sp], #16
    ret
1:  CSTR x0, "out of memory"
    b _rt_panic

; _rt_free(ptr or NULL)
FN _rt_free
    b _free

; _rt_panic(cstr): prints and exits with 134. Does not return.
FN _rt_panic
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x0, "panic: "
    bl _rt_log
    ldr x0, [sp, #16]
    bl _rt_log
    CSTR x0, "\n"
    bl _rt_log
    mov w0, #134
    bl _exit

; _rt_log(cstr): writes to stderr
FN _rt_log
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _strlen
    mov x2, x0
    mov x1, x19
    mov w0, #2
    bl _write
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _rt_time_ns() -> monotonic nanoseconds
FN _rt_time_ns
    mov w0, #8                      ; CLOCK_UPTIME_RAW
    b _clock_gettime_nsec_np

; _rt_hash64(ptr, len) -> FNV-1a
FN _rt_hash64
    MOV64 x2, 0xcbf29ce484222325
    MOV64 x3, 0x100000001b3
    cbz x1, 2f
1:  ldrb w4, [x0], #1
    eor x2, x2, x4
    mul x2, x2, x3
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x2
    ret

; _rt_read_file(path, u64 *size) -> malloc'd bytes, or NULL if it cannot be read in full
FN _rt_read_file
    GOT x9, _open
    ADR x10, _set_on
    ldr w10, [x10]
    cbz w10, 1f
    ADR x9, _fs_open
    b 1f
Lread_plain:
    GOT x9, _open
1:  stp x29, x30, [sp, #-208]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x1
    mov w1, #0
    str xzr, [sp, #-16]!            ; open is variadic
    blr x9
    add sp, sp, #16
    tbnz w0, #31, 8f
    mov w20, w0
    add x1, sp, #48                 ; struct stat, 144 bytes, st_size at 96
    bl _fstat
    cbnz w0, 7f
    ldr x21, [sp, #48+96]
    add x0, x21, #1                 ; +1 keeps text files NUL-terminated
    bl _rt_alloc
    mov x22, x0
    mov x4, #0
1:  subs x2, x21, x4
    b.eq 2f
    str x4, [sp, #200]
    mov w0, w20
    add x1, x22, x4
    bl _read
    ldr x4, [sp, #200]
    cmp x0, #0
    b.le 6f
    add x4, x4, x0
    b 1b
2:  mov w0, w20
    bl _close
    cbz x19, 3f
    str x21, [x19]
3:  mov x0, x22
    b 9f
6:  mov x0, x22
    bl _free
7:  mov w0, w20
    bl _close
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #208
    ret

; _rt_write_file(path, ptr, size) -> 0 or -1. Writes a temporary next to it, then renames.
FN _rt_write_file
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, Lset_write
Lwrite_plain:
    ENTER 1408
    mov x19, x0
    mov x20, x1
    mov x21, x2
    str x19, [sp]                   ; snprintf varargs
    add x0, sp, #16
    mov x1, #1392
    CSTR x2, "%s.tmp"
    bl _snprintf
    cmp w0, #1392
    b.ge 8f
    mov x9, #0644
    str x9, [sp]
    add x0, sp, #16
    mov w1, #0x601                  ; O_WRONLY|O_CREAT|O_TRUNC
    bl _open
    tbnz w0, #31, 8f
    mov w22, w0
1:  cbz x21, 2f
    mov w0, w22
    mov x1, x20
    mov x2, x21
    bl _write
    cmp x0, #0
    b.le 7f
    add x20, x20, x0
    sub x21, x21, x0
    b 1b
2:  mov w0, w22                     ; on disk before the rename, or a power cut leaves an empty file
    bl _fsync
    cbnz w0, 7f
    mov w0, w22
    bl _close
    cbnz w0, 6f
    add x0, sp, #16
    mov x1, x19
    bl _rename
    b 9f
7:  mov w0, w22
    bl _close
6:  add x0, sp, #16
    bl _unlink
8:  mov w0, #-1
9:  LEAVE

; _rt_mkdirs(path): creates every directory on the path. Existing ones are fine.
FN _rt_mkdirs
    ENTER
    mov x19, x0
    bl _set_later_mine
    cbz w0, 1f
    mov x0, x19
    mov w1, #2
    bl Lset_later_forget
    mov w0, #2
    mov x1, x19
    CSTR x2, ""
    mov x3, #1
    bl Lset_later_add
    b 9f
1:  mov x0, x19
    bl Lmkdirs_now
9:  LEAVE
Lmkdirs_now:
    ENTER 1024
    mov x1, x0
    mov x0, sp
    mov x2, #1024
    bl _strlcpy
    mov x19, sp
    add x20, sp, x0
1:  add x19, x19, #1
    cmp x19, x20
    b.hi 3f
    ldrb w9, [x19]
    cbz w9, 2f
    cmp w9, #'/'
    b.ne 1b
    strb wzr, [x19]
    mov x0, sp
    mov w1, #0755
    bl _mkdir
    mov w9, #'/'
    strb w9, [x19]
    b 1b
2:  mov x0, sp
    mov w1, #0755
    bl _mkdir
3:  LEAVE

; ---------------------------------------------------------------- a save as one set
; For worlds with two levels at once (docs/WORMHOLES.md, "Saving"). While _set_on is 1 no file of the open world is changed where it is:
; what is written goes to <world>/horizon_asm_set.new/, under its path with ! for /, a file that is changed in part as a clone of what was
; there, one that is deleted as an empty file. Who reads looks there first. _set_commit gives that folder the name horizon_asm_set: from then
; on the set counts, whole, and its files are renamed to their places, level.dat last. _set_open finishes that after a crash, as often as it
; takes, and throws away one that was never complete; _set_begin puts 1 into _set_on, _set_close 0. !was in it is the hash of the level.dat it follows and that of its own: another version of the game may
; have gone on without it, and then it is put aside (Lset_aside).
; _fs_open, _fs_access, _fs_stat, _fs_lstat, _fs_unlink, _fs_rename, _fs_link, _fs_copyfile: as those of the system, for files of the world.
; With _set_on 0 they are those. Any thread.
.set SET_ROOT, 1024
.set SET_NAME, 240                  ; the longest name in it; a longer path is written in its place at once
.set SET_CAP, SET_ROOT+SET_NAME+32
.globl _set_on, _set_hold, _set_err, _set_step_fn
.zerofill __DATA,__common,_set_on,4,2
.zerofill __DATA,__common,_set_hold,4,2     ; 1: no chunk is saved in the background, 2: nor is an entity (saveset.s)
.zerofill __DATA,__common,_set_err,4,2      ; 1: something could not be written since somebody put 0 here
.zerofill __DATA,__common,_set_step_fn,8,3  ; fn(w0 SS_*) or 0, before each step of writing, for tests
.zerofill __DATA,__bss,set_good,4,2         ; the last whole save went well: what comes until the world closes belongs to it
.zerofill __DATA,__bss,set_len,8,3
.zerofill __DATA,__bss,set_waits,4,2        ; 1: a set that others went on without is still in the folder. It is no part of this world, and none is made
.zerofill __DATA,__bss,set_root,SET_ROOT,3
.data
.p2align 3
set_lock: .quad 0x2DA8B3B4                  ; PTHREAD_RWLOCK_INITIALIZER. Shared: who writes; alone: the folder gets its other name
    .space 192
clone_lock: .quad 0x32AAABA7
    .space 56
commit_lock: .quad 0x32AAABA7
    .space 56
later_lock: .quad 0x32AAABA7
    .space 56
.text
.set SS_WRITE, 1                    ; a file of the open set is made or changed
.set SS_BEFORE, 2                   ; it is being made complete
.set SS_MARK, 3                     ; the next thing is its other name
.set SS_AFTER, 4                    ; it is complete, and a file goes to its place
.set SS_DROP, 5                     ; a file of one that does not count goes
.macro STEP kind
    mov w0, #\kind
    bl Lset_step
.endm
Lset_step:
    ADR x9, _set_step_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
Lset_shared:
    ADR x0, set_lock
    b _pthread_rwlock_rdlock
Lset_unlock:
    ADR x0, set_lock
    b _pthread_rwlock_unlock
; _set_fail() -> w0 -1
FN _set_fail
    ADR x9, _set_err
    mov w0, #1
    str w0, [x9]
    mov w0, #-1
    ret
; enoent() -> w0 -1, with errno ENOENT
Lset_none:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl ___error
    mov w9, #2
    str w9, [x0]
    mov w0, #-1
    ldp x29, x30, [sp], #16
    ret
; errno() -> w0
Lset_errno:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl ___error
    ldr w0, [x0]
    ldp x29, x30, [sp], #16
    ret

; set_dir(char buf[SET_CAP], w1 0 the open one, 1 the complete one) -> x0 its end, behind the /
Lset_dir:
    ENTER 32
    mov x19, x0
    ADR x9, set_root
    CSTR x10, ".new"
    CSTR x11, ""
    cmp w1, #0
    csel x10, x10, x11, eq
    stp x9, x10, [sp]
    mov x1, #SET_CAP
    CSTR x2, "%s/horizon_asm_set%s/"
    bl _snprintf
    add x0, x19, w0, sxtw
    LEAVE

; set_path(char buf[SET_CAP], cstr path, w2 as set_dir) -> w0 1, or 0: the set has nothing to do with that file
Lset_path:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x9, _set_on
    ldr w9, [x9]
    cbz w9, 8f
    ADR x9, set_len
    ldr x22, [x9]
    mov x0, x20
    ADR x1, set_root
    mov x2, x22
    bl _strncmp
    cbnz w0, 8f
    add x20, x20, x22
    ldrb w9, [x20]
    cmp w9, #'/'
    b.ne 8f
1:  ldrb w9, [x20, #1]!
    cmp w9, #'/'
    b.eq 1b
    cbz w9, 8f
    mov x0, x20
    mov x1, #SET_NAME
    bl _strnlen
    cmp x0, #SET_NAME
    b.hs 8f
    mov x0, x20
    mov w1, #'!'
    bl _strchr
    cbnz x0, 8f
    mov x0, x19
    mov w1, w21
    bl Lset_dir
2:  ldrb w9, [x20], #1
    cmp w9, #'/'
    mov w10, #'!'
    csel w9, w10, w9, eq
    strb w9, [x0], #1
    cbnz w9, 2b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; set_size(path) -> x0 the file's size, -1 without one
Lset_size:
    ENTER 144
    mov x1, sp
    bl _stat
    cmp w0, #0
    ldr x0, [sp, #96]
    csinv x0, x0, xzr, eq
    LEAVE

; below(path) -> w0 1 when there is such a file apart from the open set
Lset_below:
    ENTER SET_CAP
    mov x19, x0
    mov x0, sp
    mov x1, x19
    mov w2, #1
    bl Lset_path
    cbz w0, 1f
    mov x0, sp
    bl Lset_size
    tbz x0, #63, 2f
1:  mov x0, x19
    bl Lset_size
2:  cmp x0, #0
    cset w0, gt
    LEAVE

; clone(from, to) -> 0, 2 when there is nothing to clone, -1. to appears whole
Lset_clone:
    ENTER SET_CAP+16
    mov x19, x0
    mov x20, x1
    mov w2, #0
    bl _clonefile
    cbz w0, 9f
    bl Lset_errno
    cmp w0, #2                      ; ENOENT
    b.eq 9f
    cmp w0, #17                     ; EEXIST
    mov w0, #0
    b.eq 9f
    str x20, [sp]                   ; a disk that cannot clone: a copy
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s.tmp"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    mov x2, #0
    mov w3, #8                      ; COPYFILE_DATA
    bl _copyfile
    cbnz w0, 7f
    add x0, sp, #16
    mov x1, x20
    bl _rename
    cbz w0, 9f
7:  add x0, sp, #16
    bl _unlink
    mov w0, #-1
9:  LEAVE

; own(char buf[SET_CAP], path, w2 1 = with what the file has now) -> w0 1: buf is where to write; 0: in its place; -1. With set_lock
Lset_own:
    ENTER SET_CAP
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w2, #0
    bl Lset_path
    cbz w0, 9f
    STEP SS_WRITE
    mov x0, x19
    bl Lset_size
    tbz x0, #63, 8f
    mov x0, sp
    mov w1, #0
    bl Lset_dir
    mov x0, sp
    mov w1, #0755
    bl _mkdir
    cbz w0, 1f
    bl Lset_errno
    cmp w0, #17                     ; EEXIST
    b.ne 7f
1:  cbz w21, 8f
    ADR x0, clone_lock
    bl _pthread_mutex_lock
    mov w22, #0
    mov x0, x19                     ; somebody was faster
    bl Lset_size
    tbz x0, #63, 4f
    mov x0, sp
    mov x1, x20
    mov w2, #1
    bl Lset_path
    mov x0, sp
    bl Lset_size
    cbz x0, 4f                      ; it goes with the set before
    tbnz x0, #63, 2f
    mov x0, sp
    mov x1, x19
    bl Lset_clone
    mov w22, w0
    cmp w0, #2
    b.ne 4f                         ; else it is in its place since just now
2:  mov x0, x20
    bl Lset_size
    cmp x0, #0
    b.le 4f
    mov x0, x20
    mov x1, x19
    bl Lset_clone
    mov w22, w0
4:  ADR x0, clone_lock
    bl _pthread_mutex_unlock
    tbnz w22, #31, 7f
8:  mov w0, #1
    b 9f
7:  bl _set_fail
9:  LEAVE

FN _fs_open
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _open
1:  ldr x2, [sp]
    ENTER SET_CAP+16
    mov x19, x0
    mov w20, w1
    mov x21, x2
    bl Lset_waits
    tst w20, #3                     ; O_RDONLY is 0
    b.ne 5f
    mov w22, #0                     ; the open one, the complete one, its place: that way round a file on its way is always found
2:  add x0, sp, #16
    mov x1, x19
    mov w2, w22
    bl Lset_path
    cbz w0, 4f
    str xzr, [sp]
    add x0, sp, #16
    mov w1, w20
    bl _open
    tbz w0, #31, 3f
    bl Lset_errno
    cmp w0, #2
    b.ne 8f
    add w22, w22, #1
    cmp w22, #2
    b.lo 2b
4:  str x21, [sp]
    mov x0, x19
    mov w1, w20
    bl _open
    b 9f
3:  mov w23, w0
    mov w1, #0
    mov x1, #0
    mov w2, #2                      ; SEEK_END
    bl _lseek
    mov x24, x0
    mov w0, w23
    mov x1, #0
    mov w2, #0
    bl _lseek
    mov w0, w23
    cbnz x24, 9f
    bl _close
    bl Lset_none                    ; deleted
    b 9f
5:  bl Lset_shared
    add x0, sp, #16
    mov x1, x19
    mov w2, #1
    bl Lset_own
    tbnz w0, #31, 6f
    add x9, sp, #16
    cmp w0, #0
    csel x0, x9, x19, ne
    str x21, [sp]
    mov w1, w20
    bl _open
6:  mov w19, w0
    bl Lset_unlock
    mov w0, w19
    b 9f
8:  mov w0, #-1
9:  LEAVE

; ---- later: the small files of the moment (saveset.s)
; In the frame of the moment the main thread makes what goes into level.dat, the player's file and the like, but does not write: _rt_write_file,
; _set_old and _rt_mkdirs put it into a list, and a worker writes that in the same order. Who asks for such a file in between gets it written first
; (Lset_waits). What the disk refused stays in the list, before what the next moment adds; a newer write of the same file takes its place.
.set LN_NEXT, 0
.set LN_KIND, 8                     ; u32 0 a file, 1 its old one, 2 a folder and those it is in
.set LN_SIZE, 16
.set LN_DATA, 24                    ; bytes, or the old one's name
.set LN_PATH, 32
.set LR_QUEUED, 1
.set LR_RUNS, 2
.zerofill __DATA,__bss,later_head,8,3
.zerofill __DATA,__bss,later_tail,8,3
.zerofill __DATA,__bss,later_run,4,2        ; 0, LR_*
.zerofill __DATA,__bss,later_on,4,2         ; 1: the main thread is in the frame of the moment

; _set_later_mine() -> w0 1 when what this thread writes now goes into the list, and to no file
FN _set_later_mine
    ADR x9, later_on
    ldr w0, [x9]
    cbz w0, 1f
    b _pthread_main_np
1:  ret
; later_add(w0 kind, path, bytes or name, size)
Lset_later_add:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, x20
    bl _strlen
    add x23, x0, #LN_PATH+1
    add x0, x23, x22
    bl _rt_alloc
    mov x24, x0
    str xzr, [x24, #LN_NEXT]
    str w19, [x24, #LN_KIND]
    add x9, x24, x23
    stp x22, x9, [x24, #LN_SIZE]
    add x0, x24, #LN_PATH
    mov x1, x20
    bl _strcpy
    ldr x0, [x24, #LN_DATA]
    mov x1, x21
    mov x2, x22
    bl _memcpy
    ADR x0, later_lock
    bl _pthread_mutex_lock
    ADR x9, later_head
    ADR x10, later_tail
    ldr x11, [x10]
    cmp x11, #0
    csel x9, x11, x9, ne            ; LN_NEXT is 0
    str x24, [x9]
    str x24, [x10]
    ADR x0, later_lock
    bl _pthread_mutex_unlock
    LEAVE
; later_has(path) -> w0 1
Lset_later_has:
    ENTER
    mov x19, x0
    ADR x9, later_head
    ldr x9, [x9]
    mov w21, #0
    cbz x9, 9f
    ADR x0, later_lock
    bl _pthread_mutex_lock
    ADR x9, later_head
    ldr x20, [x9]
1:  cbz x20, 3f
    add x0, x20, #LN_PATH
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    ldr w9, [x20, #LN_KIND]
    cbz w9, 11f
    ldr x0, [x20, #LN_DATA]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
11: ldr x20, [x20, #LN_NEXT]
    b 1b
2:  mov w21, #1
3:  ADR x0, later_lock
    bl _pthread_mutex_unlock
9:  mov w0, w21
    LEAVE
; later_forget(path or 0 for all, w1 kind): what waits for that file is out of date. While nobody writes the list
Lset_later_forget:
    ENTER
    mov x19, x0
    mov w23, w1
    ADR x9, later_head
    ldr x9, [x9]
    cbz x9, 9f
    ADR x0, later_lock
    bl _pthread_mutex_lock
    ADR x20, later_head             ; where the next one hangs
    mov x22, #0                     ; the last that stays
1:  ldr x21, [x20]
    cbz x21, 4f
    cbz x19, 2f
    ldr w9, [x21, #LN_KIND]
    cmp w9, w23
    b.ne 3f
    add x0, x21, #LN_PATH
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
3:  mov x22, x21
    mov x20, x21
    b 1b
2:  ldr x9, [x21, #LN_NEXT]
    str x9, [x20]
    mov x0, x21
    bl _free
    b 1b
4:  ADR x9, later_tail
    str x22, [x9]
    ADR x0, later_lock
    bl _pthread_mutex_unlock
9:  LEAVE
; later_claim(w0 from) -> w0 1: later_run was that and is LR_RUNS now. later_turn: and is w11 now
Lset_later_claim:
    mov w11, #LR_RUNS
Lset_later_turn:
    ADR x9, later_run
1:  ldaxr w10, [x9]
    cmp w10, w0
    b.ne 2f
    stlxr w12, w11, [x9]
    cbnz w12, 1b
    mov w0, #1
    ret
2:  clrex
    mov w0, #0
    ret
; later_write(): the list, by who has claimed it
Lset_later_write:
    ENTER
1:  ADR x0, later_lock
    bl _pthread_mutex_lock
    ADR x9, later_head
    ldr x19, [x9]
    ADR x0, later_lock
    bl _pthread_mutex_unlock
    cbz x19, 9f
    add x0, x19, #LN_PATH
    ldp x2, x1, [x19, #LN_SIZE]
    ldr w9, [x19, #LN_KIND]
    cbz w9, 2f
    cmp w9, #2
    b.eq 21f
    bl Lset_old_now
    b 3f
21: bl Lmkdirs_now
    b 3f
2:  bl Lset_write_now
    cbnz w0, 9f                     ; it stays, and _set_err is 1
3:  ADR x0, later_lock
    bl _pthread_mutex_lock
    ADR x9, later_head
    ldr x10, [x19, #LN_NEXT]
    str x10, [x9]
    cbnz x10, 4f
    ADR x9, later_tail
    str xzr, [x9]
4:  ADR x0, later_lock
    bl _pthread_mutex_unlock
    mov x0, x19
    bl _free
    b 1b
9:  ADR x9, later_run
    stlr wzr, [x9]
    LEAVE
.p2align 2
Lset_later_job:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #LR_QUEUED
    bl Lset_later_claim
    cbz w0, 1f                      ; somebody could not wait
    bl Lset_later_write
1:  mov x0, #0
    ldp x29, x30, [sp], #16
    ret
; _set_later_begin(), _set_later_end(): around what the main thread makes in the frame of the moment
FN _set_later_begin
    ADR x9, _set_on
    ldr w9, [x9]
    ADR x10, later_on
    str w9, [x10]
    ret
FN _set_later_end
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, later_on
    str wzr, [x9]
    ADR x9, later_head
    ldr x9, [x9]
    cbz x9, 1f
2:  mov w0, #0
    mov w11, #LR_QUEUED
    bl Lset_later_turn
    cbnz w0, 3f
    bl _set_later_wait              ; w0 0: somebody is at the list already; what it left is for the job
    b 2b
3:  ADR x0, Lset_later_job
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov w4, #1
    bl _jobs_submit
    cbnz w0, 1f
    bl Lset_later_job               ; no workers
1:  ldp x29, x30, [sp], #16
    ret
; _set_later_busy() -> w0 not 0 while the list is being written
FN _set_later_busy
    ADR x9, later_run
    ldar w0, [x9]
    ret
; _set_later_wait(w0 1 = and what the disk refused is tried again): until it is written
FN _set_later_wait
    ENTER
    mov w19, w0
1:  bl _set_later_busy
    cbz w0, 3f
    cmp w0, #LR_QUEUED
    b.ne 2f
    bl Lset_later_job
    b 1b
2:  mov w0, #50
    bl _usleep
    b 1b
3:  cbz w19, 9f
    mov w19, #0
    ADR x9, later_head
    ldr x9, [x9]
    cbz x9, 9f
    mov w0, #0
    bl Lset_later_claim
    cbz w0, 1b
    bl Lset_later_write
9:  LEAVE
; waits(path): that file is not in the list any more, or the disk refuses it. x0 stays
Lset_waits:
    ADR x9, later_head
    ldr x9, [x9]
    cbnz x9, 1f
    ret
1:  ENTER
    mov x19, x0
    bl Lset_later_has
    cbz w0, 9f
    mov w0, #1
    bl _set_later_wait
9:  mov x0, x19
    LEAVE

; what _rt_write_file does with a set
Lset_write:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _set_later_mine
    mov w22, w0
    cbnz w0, 1f
    mov x0, x19
    bl Lset_waits
1:  mov w0, #0
    bl _set_later_wait              ; nobody is at the list; at once but for the moment after one
    mov x0, x19
    mov w1, #0
    bl Lset_later_forget
    mov x1, x19
    mov x2, x20
    mov x3, x21
    cbz w22, 2f
    mov w0, #0
    bl Lset_later_add
    mov w0, #0
    b 9f
2:  mov x0, x19
    mov x1, x20
    mov x2, x21
    bl Lset_write_now
9:  LEAVE
Lset_write_now:
    ENTER SET_CAP
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lset_shared
    mov x0, sp
    mov x1, x19
    mov w2, #0
    bl Lset_own
    mov w22, w0
    tbnz w0, #31, 1f
    mov x9, sp
    cmp w0, #0
    csel x0, x9, x19, ne
    mov x1, x20
    mov x2, x21
    bl Lwrite_plain
    mov w22, w0
    cbz w0, 1f
    bl _set_fail
1:  bl Lset_unlock
    mov w0, w22
    LEAVE

FN _fs_lstat
    GOT x2, _lstat
    b 1f
FN _fs_stat
    GOT x2, _stat
1:  ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 2f
    br x2
2:  ENTER SET_CAP
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lset_waits
    mov w22, #0
3:  mov x0, sp
    mov x1, x19
    mov w2, w22
    bl Lset_path
    cbz w0, 4f
    mov x0, sp
    mov x1, x20
    blr x21
    cbz w0, 5f
    add w22, w22, #1
    cmp w22, #2
    b.lo 3b
4:  mov x0, x19
    mov x1, x20
    blr x21
    b 9f
5:  ldr x9, [x20, #96]
    cbnz x9, 9f
    bl Lset_none
9:  LEAVE

FN _fs_access
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _access
1:  ENTER 144
    mov x1, sp
    bl _fs_stat
    LEAVE

FN _fs_unlink
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _unlink
1:  ENTER SET_CAP+16
    mov x19, x0
    bl Lset_waits
    bl Lset_shared
    add x0, sp, #16
    mov x1, x19
    mov w2, #0
    bl Lset_path
    cbz w0, 5f
    mov x0, x19
    bl Lset_below
    cbz w0, 4f
    add x0, sp, #16
    mov x1, x19
    bl Lset_gone
    b 8f
4:  add x0, sp, #16
    bl _unlink
    b 8f
5:  mov x0, x19
    bl _unlink
8:  mov w19, w0
    bl Lset_unlock
    mov w0, w19
    LEAVE
; gone(char buf[SET_CAP], path) -> 0/-1: the empty file that says so. With set_lock
Lset_gone:
    ENTER 16
    mov x19, x0
    mov w2, #0
    bl Lset_own
    tbnz w0, #31, 9f
    mov x9, #0644
    str x9, [sp]
    mov x0, x19
    mov w1, #0x601                  ; O_WRONLY|O_CREAT|O_TRUNC
    bl _open
    tbnz w0, #31, 8f
    bl _close
    b 9f
8:  bl _set_fail
9:  LEAVE

.set SN_B, SET_CAP
FN _fs_rename
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _rename
1:  ENTER 2*SET_CAP
    mov x19, x0
    mov x20, x1
    bl Lset_waits
    mov x0, x20
    bl Lset_waits
    bl Lset_shared
    add x0, sp, #SN_B
    mov x1, x20
    mov w2, #0
    bl Lset_own
    mov w21, w0
    tbnz w0, #31, 8f
    mov x0, sp
    mov x1, x19
    mov w2, #1
    bl Lset_own
    tbnz w0, #31, 8f
    ands w9, w0, w21
    b.eq 5f
    mov x0, sp
    add x1, sp, #SN_B
    bl _rename
    cbnz w0, 8f
    mov x0, x19
    bl Lset_below
    cbz w0, 8f
    mov x0, sp
    mov x1, x19
    bl Lset_gone
    b 8f
5:  mov x0, x19
    mov x1, x20
    bl _rename
8:  mov w19, w0
    bl Lset_unlock
    mov w0, w19
    LEAVE

FN _fs_link
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _link
1:  ENTER 2*SET_CAP
    mov x19, x0
    mov x20, x1
    bl Lset_waits
    mov x0, x20
    mov w1, #0
    bl _fs_access
    cbnz w0, 2f
    bl ___error
    mov w9, #17                     ; EEXIST
    str w9, [x0]
    mov w0, #-1
    b 9f
2:  bl Lset_shared
    add x0, sp, #SN_B
    mov x1, x20
    mov w2, #0
    bl Lset_own
    mov w21, w0
    tbnz w0, #31, 8f
    mov x0, sp
    mov x1, x19
    mov w2, #1
    bl Lset_own
    tbnz w0, #31, 8f
    ands w9, w0, w21
    b.eq 5f
    add x0, sp, #SN_B               ; an empty one may lie there
    bl _unlink
    mov x0, sp
    add x1, sp, #SN_B
    bl Lset_clone
    cmp w0, #0
    csetm w0, ne
    b 8f
5:  mov x0, x19
    mov x1, x20
    bl _link
8:  mov w19, w0
    bl Lset_unlock
    mov w0, w19
9:  LEAVE

; _fs_copyfile(from, to, 0, flags): only from is looked for in the set. For copies that are put aside at once
FN _fs_copyfile
    ADR x9, _set_on
    ldr w9, [x9]
    cbnz w9, 1f
    b _copyfile
1:  ENTER SET_CAP
    mov x19, x0
    mov x20, x1
    mov w21, w3
    bl Lset_waits
    mov w22, #0
2:  mov x0, sp
    mov x1, x19
    mov w2, w22
    bl Lset_path
    cbz w0, 4f
    mov x0, sp
    bl Lset_size
    cmp x0, #0
    b.le 3f
    mov x0, sp
    mov x1, x20
    mov x2, #0
    mov w3, w21
    bl _copyfile
    b 9f
3:  add w22, w22, #1
    cmp w22, #2
    b.lo 2b
4:  mov x0, x19
    mov x1, x20
    mov x2, #0
    mov w3, w21
    bl _copyfile
9:  LEAVE

; _set_old(path, its name for the one before) -> w0 1 done, 0: the set has nothing to do with it. The one before is that of the last
; whole save, however often it was written since
FN _set_old
    ENTER SET_CAP
    mov x19, x0
    mov x20, x1
    bl _set_later_mine
    cbz w0, 1f
    mov x0, sp
    mov x1, x20
    mov w2, #0
    bl Lset_path
    cbz w0, 9f
    mov w0, #0
    bl _set_later_wait
    mov x0, x19
    mov w1, #1
    bl Lset_later_forget
    mov x0, x20
    bl _strlen
    add x3, x0, #1
    mov w0, #1
    mov x1, x19
    mov x2, x20
    bl Lset_later_add
    mov w0, #1
    b 9f
1:  mov x0, x19
    bl Lset_waits
    mov x0, x20
    bl Lset_waits
    mov x0, x19
    mov x1, x20
    bl Lset_old_now
9:  LEAVE
Lset_old_now:
    ENTER SET_CAP+SET_CAP
    mov x19, x0
    mov x20, x1
    add x0, sp, #SN_B
    mov x1, x20
    mov w2, #0
    bl Lset_path
    cbz w0, 9f
    bl Lset_shared
    add x0, sp, #SN_B
    mov x1, x20
    mov w2, #0
    bl Lset_own
    tbnz w0, #31, 8f
    add x0, sp, #SN_B
    bl _unlink
    mov x0, sp
    mov x1, x19
    mov w2, #1
    bl Lset_path
    mov x0, sp
    bl Lset_size
    mov x21, sp
    cmp x0, #0
    b.gt 1f
    b.eq 8f
    mov x21, x19
1:  mov x0, x21
    add x1, sp, #SN_B
    bl _link
    cbz w0, 8f
    mov x0, x21
    add x1, sp, #SN_B
    bl Lset_clone
8:  bl Lset_unlock
    mov w0, #1
9:  LEAVE

.set SD_NAMLEN, 18                  ; struct dirent: u16 d_namlen, u8 d_type, d_name
.set SD_NAME, 21
; each(w0 as set_dir, x1 fn(name, folder) -> 0/-1) -> w0 0, -1 when fn said so or the folder cannot be read; w1 1 when there is one.
; Every file once at least, but for those whose names begin with ! or . and level.dat
Lset_each:
    ENTER SET_CAP
    mov x20, x1
    mov w1, w0
    mov x0, sp
    bl Lset_dir
    mov x0, sp
    bl _opendir
    mov x19, x0
    mov w22, #0
    mov w21, #0
    cbnz x0, 1f
    bl Lset_errno
    cmp w0, #2
    csetm w21, ne
    b 9f
1:  mov w22, #1
    mov w23, #0                     ; how many this time
2:  bl ___error
    str wzr, [x0]
    mov x0, x19
    bl _readdir
    cbz x0, 4f
    add x24, x0, #SD_NAME
    ldrb w9, [x24]
    cmp w9, #'!'
    b.eq 2b
    cmp w9, #'.'
    b.eq 2b
    mov x0, x24
    CSTR x1, "level.dat"
    bl _strcmp
    cbz w0, 2b
    mov x0, x24
    mov x1, sp
    blr x20
    cbz w0, 3f
    tbnz w0, #31, 7f
    b 2b                            ; 1: it stays there
3:  add w23, w23, #1
    b 2b
4:  bl Lset_errno                   ; a folder that cannot be read is not at its end
    cbnz w0, 7f
    cbz w23, 8f                     ; a folder that changes is read again
    mov x0, x19
    bl _rewinddir
    mov w23, #0
    b 2b
7:  mov w21, #-1
8:  mov x0, x19
    bl _closedir
9:  mov w0, w21
    mov w1, w22
    LEAVE

; put(name, folder) -> 0/-1: one file goes to its place. What is there already is not in the folder any more
Lset_put:
    ENTER 2*SET_CAP+16
    mov x19, x0
    stp x1, x0, [sp]
    STEP SS_AFTER
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s%s"
    bl _snprintf
    mov x0, x19
    bl _strlen
    cmp x0, #4
    b.lo 1f
    add x9, x19, x0
    ldur w9, [x9, #-4]
    MOV32 w10, 0x706d742e           ; ".tmp": of a write that was cut short
    cmp w9, w10
    b.eq 5f
1:  ADR x9, set_root
    str x9, [sp]
    add x20, sp, #16+SET_CAP
    mov x0, x20
    mov x1, #SET_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    ADR x9, set_len
    ldr x9, [x9]
    add x9, x20, x9
2:  ldrb w10, [x9, #1]!
    cmp w10, #'!'
    b.ne 3f
    mov w10, #'/'
    strb w10, [x9]
3:  cbnz w10, 2b
    add x0, sp, #16
    bl Lset_size
    cbz x0, 4f
    mov w21, #0
31: add x0, sp, #16
    mov x1, x20
    bl _rename
    cbz w0, 9f
    cbnz w21, 8f
    mov w21, #1                     ; somebody may have deleted its folder
    mov x0, x20
    mov w1, #'/'
    bl _strrchr
    mov x22, x0
    strb wzr, [x22]
    mov x0, x20
    bl _rt_mkdirs
    mov w9, #'/'
    strb w9, [x22]
    b 31b
4:  mov x0, x20
    bl _unlink
    cbz w0, 5f
    bl Lset_errno
    cmp w0, #2
    b.ne 8f
5:  add x0, sp, #16
    bl _unlink
    b 9f
8:  mov w0, #-1
9:  LEAVE

; drop(name, folder) -> 0/-1: one file of a set that does not count
Lset_drop:
    ENTER SET_CAP+16
    stp x1, x0, [sp]
    STEP SS_DROP
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s%s"
    bl _snprintf
    add x0, sp, #16
    bl _unlink
    LEAVE

; settle(name, folder) -> 1/-1: what was written to that file is on the disk before what comes
Lset_barrier:
    ENTER SET_CAP+16
    stp x1, x0, [sp]
    STEP SS_BEFORE
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s%s"
    bl _snprintf
    str xzr, [sp]
    add x0, sp, #16
    mov w1, #0
    bl _open
    tbnz w0, #31, 9f
    mov w19, w0
    str xzr, [sp]
    mov w1, #85                     ; F_BARRIERFSYNC
    bl _fcntl
    mov w20, w0
    tbz w0, #31, 1f
    mov w0, w19
    bl _fsync
    mov w20, w0
1:  mov w0, w19
    bl _close
    tst w20, #0x80000000
    mov w0, #1
    csinv w0, w0, wzr, eq
9:  LEAVE

; left(name, folder) -> -1
Lset_left:
    mov w0, #-1
    ret

; end(w0 as set_dir, x1 set_put or set_drop) -> 0/-1: all of that set goes there, and the folder
Lset_end:
    ENTER SET_CAP
    mov w19, w0
    mov x20, x1
    bl Lset_each
    cbnz w0, 9f
    cbz w1, 9f
    mov x0, sp
    mov w1, w19
    bl Lset_dir
    mov x21, x0
    CSTR x1, "level.dat"
    bl _strcpy
    mov x0, sp
    bl Lset_size
    strb wzr, [x21]
    tbnz x0, #63, 1f
    CSTR x0, "level.dat"
    mov x1, sp
    blr x20
    cbnz w0, 8f
1:  mov w0, w19                     ; !was goes when nothing else is left: without it nobody knows whether the rest counts
    ADR x1, Lset_left
    bl Lset_each
    cbnz w0, 8f
    mov w0, #SS_AFTER
    mov w9, #SS_DROP
    cmp w19, #0
    csel w0, w0, w9, ne
    bl Lset_step
    mov x0, x21
    CSTR x1, ".DS_Store"            ; somebody has looked into the folder
    bl _strcpy
    mov x0, sp
    bl _unlink
    mov x0, x21
    CSTR x1, "!was"
    bl _strcpy
    mov x0, sp
    bl _unlink                      ; an open one has none yet
    strb wzr, [x21]
    mov w0, #SS_AFTER
    mov w9, #SS_DROP
    cmp w19, #0
    csel w0, w0, w9, ne
    bl Lset_step
    mov x0, sp
    bl _rmdir
    cbz w0, 9f
8:  mov w0, #-1
9:  LEAVE

; was() -> x0 hash of the level.dat in its place, 0 without one
Lset_was:
    ENTER SET_CAP+16
    ADR x9, set_root
    str x9, [sp]
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s/level.dat"
    bl _snprintf
    add x0, sp, #16
    bl Lset_hash
    LEAVE
; hash(path) -> x0 of what is in that file, 0 without one
Lset_hash:
    ENTER 16
    add x1, sp, #8
    bl Lread_plain
    mov x19, x0
    cbz x0, 9f
    ldr x1, [sp, #8]
    bl _rt_hash64
    mov x20, x0
    mov x0, x19
    bl _free
    mov x0, x20
9:  LEAVE

; _set_commit(w0 1 = only with the player in it) -> 0, or -1: nothing of it counts yet, and it stays for the next try. All that was written
; since the last one counts from here on. Any thread; nobody may be writing what belongs to a later moment (_set_hold)
FN _set_commit
    ENTER 2*SET_CAP+16
    mov w20, w0
    mov w19, #0
    ADR x9, _set_on
    ldr w9, [x9]
    cbz w9, 9f
    ADR x0, commit_lock
    bl _pthread_mutex_lock
    mov w0, #1                      ; the one before first, if the disk refused then
    ADR x1, Lset_put
    bl Lset_end
    cbnz w0, 7f
    mov w0, #0
    ADR x1, Lset_barrier
    bl Lset_each
    cbnz w0, 7f
    cbz w1, 8f                      ; nothing was written
    mov x0, sp
    mov w1, #0
    bl Lset_dir
    mov x21, x0
    CSTR x1, "level.dat"
    bl _strcpy
    mov x0, sp
    bl Lset_size
    cmp x0, #0
    b.gt 1f
    cbnz w20, 7f
    b 2f
1:  strb wzr, [x21]
    CSTR x0, "level.dat"
    mov x1, sp
    bl Lset_barrier
    tbnz w0, #31, 7f
2:  STEP SS_BEFORE
    bl Lset_was
    str x0, [sp, #2*SET_CAP]
    mov x0, x21
    CSTR x1, "level.dat"
    bl _strcpy
    mov x0, sp
    bl Lset_hash
    ldr x9, [sp, #2*SET_CAP]
    cmp x0, #0
    csel x0, x0, x9, ne
    str x0, [sp, #2*SET_CAP+8]
    mov x0, x21
    CSTR x1, "!was"
    bl _strcpy
    mov x0, sp
    add x1, sp, #2*SET_CAP
    mov x2, #16
    bl Lwrite_plain
    cbnz w0, 7f
    strb wzr, [x21, #-1]
    add x0, sp, #SN_B
    mov w1, #1
    bl Lset_dir
    strb wzr, [x0, #-1]
    ADR x0, set_lock
    bl _pthread_rwlock_wrlock
    STEP SS_MARK
    mov x0, sp
    add x1, sp, #SN_B
    bl _rename                      ; now it counts
    mov w22, w0
    bl Lset_unlock
    cbnz w22, 7f
    mov w0, #1
    ADR x1, Lset_put
    bl Lset_end
    cbz w0, 8f
    CSTR x0, "save: a whole save waits for the disk to be put in its place\n"
    bl _rt_log
    b 8f
7:  mov w19, #-1
8:  ADR x9, set_good
    cmp w19, #0
    cset w10, eq
    str w10, [x9]
    ADR x0, commit_lock
    bl _pthread_mutex_unlock
9:  mov w0, w19
    LEAVE

; A complete set that the world went on without, as another version of the game played it, is put aside, and nobody decides for the player
; which of the two is right: horizon_asm_unplaced_save_<date>_<time>/ in the world's folder. The newest two of these are kept.
.set SA_TM, 16                      ; struct tm, 56 bytes
.set SA_DATE, 80                    ; char[32]
.set SA_TO, 112
.set SA_FROM, SA_TO+SET_CAP
.set SA_SAYS, SA_FROM+SET_CAP
.set SA_SIZE, SA_SAYS+SET_CAP+128
.set SA_DATELEN, 19
.set SA_KEPT, 2
; aside() -> 0/-1
Lset_aside:
    ENTER SA_SIZE
    mov x0, #0
    bl _time
    str x0, [sp]
    mov x0, sp
    add x1, sp, #SA_TM
    bl _localtime_r
    add x0, sp, #SA_DATE
    mov x1, #32
    CSTR x2, "%Y-%m-%d_%H-%M-%S"
    add x3, sp, #SA_TM
    bl _strftime
    cbz x0, 8f
    ADR x9, set_root
    add x10, sp, #SA_DATE
    stp x9, x10, [sp]
    add x0, sp, #SA_TO
    mov x1, #SET_CAP
    CSTR x2, "%s/horizon_asm_unplaced_save_%s"
    bl _snprintf
    add x0, sp, #SA_FROM
    mov w1, #1
    bl Lset_dir
    strb wzr, [x0, #-1]
    add x0, sp, #SA_FROM
    add x1, sp, #SA_TO
    bl _rename
    cbnz w0, 8f
    add x9, sp, #SA_TO
    str x9, [sp]
    add x0, sp, #SA_SAYS
    mov x1, #SET_CAP+128
    CSTR x2, "save: another version played this world on without its last whole save. That one lies in %s now\n"
    bl _snprintf
    add x0, sp, #SA_SAYS
    bl _rt_log
    bl Lset_aside_old
    mov w0, #0
    b 9f
8:  CSTR x0, "save: another version played this world on without its last whole save. That one could not be put aside and stays in horizon_asm_set\n"
    bl _rt_log
    mov w0, #-1
9:  LEAVE

; aside_old(): of those put aside all but the newest SA_KEPT go. Their names are in the order of time
Lset_aside_old:
    ENTER 16+2*SET_CAP
1:  ADR x0, set_root
    bl _opendir
    cbz x0, 9f
    mov x19, x0
    mov w20, #0
2:  mov x0, x19
    bl _readdir
    cbz x0, 4f
    add x21, x0, #SD_NAME
    mov x0, x21
    CSTR x1, "horizon_asm_unplaced_save_"
    mov x2, #26
    bl _strncmp
    cbnz w0, 2b
    mov x0, x21
    bl _strlen
    cmp x0, #26+SA_DATELEN          ; one that somebody gave another name is his
    b.ne 2b
    add w20, w20, #1
    cmp w20, #1
    b.eq 3f
    mov x0, x21
    add x1, sp, #16
    bl _strcmp
    tbz w0, #31, 2b
3:  add x0, sp, #16
    mov x1, x21
    bl _strcpy
    b 2b
4:  mov x0, x19
    bl _closedir
    cmp w20, #SA_KEPT
    b.ls 9f
    ADR x9, set_root
    add x10, sp, #16
    stp x9, x10, [sp]
    add x22, sp, #16+SET_CAP
    mov x0, x22
    mov x1, #SET_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    mov x0, x22
    bl Lset_empty
    mov x0, x22
    bl _rmdir
    cbz w0, 1b                      ; else it stays, too
9:  LEAVE

; empty(folder): the files in it go; it has no folders in it
Lset_empty:
    ENTER 16+SET_CAP
    mov x20, x0
    mov w22, #8                     ; a folder that changes is read again
1:  mov x0, x20
    bl _opendir
    cbz x0, 9f
    mov x19, x0
    mov w23, #0
2:  mov x0, x19
    bl _readdir
    cbz x0, 3f
    add x9, x0, #SD_NAME
    ldrb w10, [x0, #20]             ; d_type
    cmp w10, #4                     ; DT_DIR
    b.eq 2b
    stp x20, x9, [sp]
    add x0, sp, #16
    mov x1, #SET_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    add x0, sp, #16
    bl _unlink
    add w23, w23, #1
    b 2b
3:  mov x0, x19
    bl _closedir
    cbz w23, 9f
    subs w22, w22, #1
    b.ne 1b
9:  LEAVE

; _set_open(cstr the world's folder) -> 0; -3: the folder cannot be written; -5: a whole set waits there and cannot be put in its place, as
; the disk is full; -6: there is one that nobody can judge. Then nothing of it is lost: it stays, and the next start tries again. Before anything of the world is read, with its lock
FN _set_open
    ENTER SET_CAP+16
    mov x1, x0
    ADR x9, _set_on
    str wzr, [x9]
    ADR x9, _set_hold
    str wzr, [x9]
    ADR x9, _set_err
    str wzr, [x9]
    ADR x9, set_good
    str wzr, [x9]
    ADR x9, set_waits
    str wzr, [x9]
    ADR x0, set_root
    mov x2, #SET_ROOT
    bl _strlcpy
    ADR x9, set_len
    str x0, [x9]
    cmp x0, #SET_ROOT-SET_NAME-32   ; so that every path fits
    b.hs 8f
    mov w0, #0                      ; never complete
    ADR x1, Lset_drop
    bl Lset_end
    mov w23, #-3
    cbnz w0, 7f
    mov x0, sp
    mov w1, #1
    bl Lset_dir
    mov x21, x0
    mov x0, sp
    mov w1, #0
    bl _access
    cbnz w0, 5f
    mov x0, x21
    CSTR x1, "!was"
    bl _strcpy
    mov x0, sp
    add x1, sp, #SET_CAP
    bl Lread_plain
    ADR x22, Lset_left
    mov w23, #-6
    cbz x0, 2f                      ; that one goes last, so nothing else is left. If there is something, nobody touches it
    mov x20, x0
    ldr x9, [sp, #SET_CAP]
    cmp x9, #16
    b.ne 7f                         ; damaged: nobody knows, and nothing is thrown away
    ldp x24, x9, [x20]
    str x9, [sp, #SET_CAP+8]
    bl _free
    bl Lset_was
    ldr x9, [sp, #SET_CAP+8]
    cmp x0, x24
    ccmp x0, x9, #4, ne             ; its own is in its place already: the rest follows
    b.eq 1f
    bl Lset_aside
    cbz w0, 5f
    ADR x9, set_waits
    mov w10, #1
    str w10, [x9]
    b 5f
1:  mov w23, #-5
    ADR x22, Lset_put
2:  mov w0, #1
    mov x1, x22
    bl Lset_end
    cbnz w0, 7f
    cmn w23, #5
    b.ne 5f
    CSTR x0, "save: finished a whole save that was cut short\n"
    bl _rt_log
5:
8:  mov w0, #0
    b 9f
7:  mov w0, w23
9:  LEAVE

; _set_begin(): from here on the open world is saved so, if the mod is on (wormhole.s)
FN _set_begin
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "MCASM_WORMHOLES"
    bl _getenv
    cbz x0, 1f
    ldrb w9, [x0]
    cmp w9, #'1'
    cset w9, eq
    ADR x10, set_len                ; so long that not every path would fit: as without
    ldr x10, [x10]
    cmp x10, #SET_ROOT-SET_NAME-32
    csel w9, w9, wzr, lo
    ADR x10, set_waits              ; its files are not this world's, and there is room for one only
    ldr w10, [x10]
    cmp w10, #0
    csel w9, w9, wzr, eq
    ADR x10, _set_on
    str w9, [x10]
1:  ldp x29, x30, [sp], #16
    ret

; _set_close(): the world closes. What was written since the last whole save belongs to it if that went well; else the state before it stays
FN _set_close
    ENTER
    ADR x19, _set_on
    ldr w9, [x19]
    cbz w9, 9f
    ADR x9, set_good
    ldr w9, [x9]
    cbz w9, 1f
    mov w0, #0
    bl _set_commit
1:  str wzr, [x19]
    mov w0, #0
    ADR x1, Lset_drop
    bl Lset_end
9:  mov w0, #0
    bl _set_later_wait
    mov x0, #0                      ; what the disk never took
    bl Lset_later_forget
    ADR x9, _set_hold
    str wzr, [x9]
    LEAVE
; _set_bad(): the last whole save did not go well
FN _set_bad
    ADR x9, set_good
    str wzr, [x9]
    ret
; _set_first() -> w0 1 when the world has no level.dat in its place yet
FN _set_first
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _set_on
    ldr w9, [x9]
    mov w0, #0
    cbz w9, 1f
    bl Lset_was
    cmp x0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

; Which dimension is meant (0 overworld, 1 nether, 2 end), for all that finds files or sections by it. The main thread: _dim_place, the level in
; place. A worker: the one its job was submitted in, whatever is in place meanwhile (_jobs_submit, JB_DIM).
;   _dim_here() -> w0. Any thread. Keeps x1-x7 and x10-x15
;   _dim_as(w0 dimension, or -1: what it is without this) -> w0 what this thread had, to be given back: -1 or a dimension
.globl _dim_place
.zerofill __DATA,__common,_dim_place,4,2
.section __DATA,__thread_bss,thread_local_zerofill
.p2align 2
thr_dim$tlv$init: .space 4          ; dimension + 1, 0 none
.section __DATA,__thread_vars,thread_local_variables
.p2align 3
thr_dim:
    .quad __tlv_bootstrap
    .quad 0
    .quad thr_dim$tlv$init
.text
.macro THR_DIM                      ; x0 its address
    adrp x0, thr_dim@TLVPPAGE
    ldr x0, [x0, thr_dim@TLVPPAGEOFF]
    ldr x8, [x0]
    blr x8
.endm
FN _dim_here
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    THR_DIM
    ldr w0, [x0]
    subs w0, w0, #1
    b.ge 1f
    ADR x9, _dim_place
    ldr w0, [x9]
1:  ldp x29, x30, [sp], #16
    ret
FN _dim_as
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    THR_DIM
    ldr w9, [sp, #16]
    ldr w10, [x0]
    add w9, w9, #1
    str w9, [x0]
    sub w0, w10, #1
    ldp x29, x30, [sp], #32
    ret

; _rt_itoa(buf, i64) -> length. NUL-terminated, at most 21 bytes.
FN _rt_itoa
    mov x9, x0
    mov x10, x1
    tbz x10, #63, 1f
    mov w11, #'-'
    strb w11, [x9], #1
    neg x10, x10
1:  mov x12, #0                     ; count digits
    mov x13, x10
    mov x14, #10
2:  udiv x13, x13, x14
    add x12, x12, #1
    cbnz x13, 2b
    add x15, x9, x12
    strb wzr, [x15]
    mov x1, x15
3:  udiv x13, x10, x14
    msub x16, x13, x14, x10
    add w16, w16, #'0'
    strb w16, [x1, #-1]!
    mov x10, x13
    cbnz x10, 3b
    sub x0, x15, x0
    ret

; _rt_ftoa(buf, double d0, decimals w1) -> length
FN _rt_ftoa
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    sxtw x3, w1
    str x3, [sp]
    str d0, [sp, #8]
    mov x1, #32
    CSTR x2, "%.*f"
    bl _snprintf
    sxtw x0, w0
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
