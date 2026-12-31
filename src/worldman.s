; worldman.s: what Edit World does with a world's folder: Reset Icon, Open World Folder, Make Backup, Open Backups Folder.
; Horizon (horizon-client/src/title): world_management.rs (reset_icon, open_folder, backup_with_session, write_tree_skipping),
; missing_mods.rs (poll_backup), draw.rs (Mode::Backup, Mode::Error), world_toast.rs; horizon-world/src/session_lock.rs. The zip
; is the one its zip crate writes: deflate, names in UTF-8, no time (1980-01-01), zip64 when it takes one.
; screens.s has the stack and the widgets; its rows for SC_WBACKUP and SC_WERROR name the functions here.
;   _wm_icon(WE* or 0) -> w0 1: the world has a picture of its own to reset
;   _wm_act(w0 id 20 to 23, x1 WE*): the button of Edit World
;   _wm_renamed() -> w0 1: the rename before failed, and the screen that says so is open
;   _wm_alert(cstr title, cstr text): opens the screen of an error with a title of its own (AlertScreen)
;   _wmb_build, _wmb_over: the screen of a backup that runs. _wme_build: the one of an error
; The backup runs on a thread of its own. It gets copies of the names and touches nothing of the screens; what came of it is
; there once WJ_STATE says so, and the lock on the world is gone by then: the list reads the world again.
; Not here yet: Optimize World. Re-Create is in recreate.s.
.include "macros.inc"
.include "ui.inc"
.include "toast.inc"
.ifndef SC_WBACKUP
.ifndef WM_TEST
.error "ui.inc has no SC_WBACKUP: its patch is not in"
.endif
.endif

.set WK_BUTTON, 1                   ; screens.s
.set WK_CTEXT, 3
.set WG_COLOR, 40
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_NOW, 48
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_SIZE, 24
.set GRAY, 0xff808080
.set LIGHT, 0xffaaaaaa

; Darwin: sys/fcntl.h, sys/stat.h, sys/dirent.h, sys/errno.h, time.h; zlib.h
.set OF_LOCK, 0x01000302            ; O_CLOEXEC | O_CREAT | O_NOFOLLOW | O_RDWR
.set OF_READ, 0x01000100            ; O_CLOEXEC | O_NOFOLLOW
.set OF_NEW, 0x01000a01             ; O_CLOEXEC | O_CREAT | O_EXCL | O_WRONLY
.set ENOENT, 2
.set EINTR, 4
.set EEXIST, 17
.set ENAMETOOLONG, 63
.set ST_MODE, 4                     ; u16
.set ST_SIZE, 144
.set S_DIR, 0x4000
.set S_REG, 0x8000
.set S_LNK, 0xa000
.set D_NAME, 21
.set TM_SIZE, 64
.set Z_IN, 0
.set Z_AVIN, 8
.set Z_OUT, 24
.set Z_AVOUT, 32
.set Z_SIZE, 112
.set Z_FINISH, 4
.set Z_END, 1

.set PATHS, 4096
.set BUF, 65536
.set ERRS, PATHS+256

.set WJ_STATE, 0                    ; u32 0 none, 1 it runs, 2 done, 3 failed
.set WJ_SHOWN, 4                    ; its screen was drawn once
.set WJ_BYTES, 8                    ; u64 of the zip
.set WJ_AT, 16                      ; u64 written so far
.set WJ_CD, 24                      ; the directory of the zip: its bytes, their number, the room
.set WJ_CDN, 32
.set WJ_CDCAP, 40
.set WJ_N, 48                       ; u64 files
.set WJ_FD, 56                      ; i32
.set WJ_LOCK, 60                    ; i32
.set WJ_ROOT, 64                    ; u32 bytes of WJ_PATH that are the world's folder
.set WJ_IN, 72                      ; two buffers
.set WJ_OUT, 80
.set WJ_Z, 88
.set WJ_FOLDER, WJ_Z+Z_SIZE
.set WJ_SAVES, WJ_FOLDER+1024
.set WJ_PATH, WJ_SAVES+1024
.set WJ_ZIP, WJ_PATH+PATHS
.set WJ_ERR, WJ_ZIP+PATHS
.set WJ_SIZE, WJ_ERR+ERRS

.zerofill __DATA,__bss,wj,WJ_SIZE,4
.zerofill __DATA,__bss,wm_error,ERRS,3          ; what the error screen says
.zerofill __DATA,__bss,wm_title,8,3       ; cstr, or 0: Failed to access world
.zerofill __DATA,__bss,wm_lines,32*512,3        ; the lines of a text, for the widgets
.zerofill __DATA,__bss,wm_text,2*512,3          ; the toast
.globl _wm_big, _wm_now                         ; for the test: from where on zip64 is taken, and a time that stands still
.section __DATA,__data
.p2align 3
_wm_big: .quad 0xffffffff
_wm_now: .quad 0

.macro TR r, key
    CSTR x0, "\key"
    bl _gui_tr
    mov \r, x0
.endm
.macro TELL code
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    mov w0, #\code
    blr x9
.endm

; ---------------------------------------------------------------- what went wrong. Always -> w0 -1

.text
.p2align 2
; bad_os(w0 errno): as Rust writes an io::Error
bad_os:
    ENTER 16+256
    mov w19, w0
    add x1, sp, #16
    mov x2, #256
    bl _strerror_r
    add x9, sp, #16
    stp x9, x19, [sp]
    ADR x0, wj+WJ_ERR
    mov x1, #ERRS
    CSTR x2, "%s (os error %d)"
    bl _snprintf
    mov w0, #-1
    LEAVE
; bad_errno(): the last call's
bad_errno:
    stp x29, x30, [sp, #-16]!
    bl ___error
    ldr w0, [x0]
    ldp x29, x30, [sp], #16
    b bad_os
; bad_text(cstr format with one %s, cstr)
bad_text:
    ENTER 16
    str x1, [sp]
    mov x2, x0
    ADR x0, wj+WJ_ERR
    mov x1, #ERRS
    bl _snprintf
    mov w0, #-1
    LEAVE
.macro BADTEXT text
    CSTR x0, "\text"
    bl bad_text
.endm

; ---------------------------------------------------------------- the world's folder. All of it on any thread, one at a time

; begin(cstr saves, cstr folder) -> w0 0, or -1: the names are in wj and the world is ours (world_path, SessionLock::acquire,
; require_no_conversion_journal)
begin:
    ENTER 16+ST_SIZE
    ADR x19, wj
    mov w9, #-1
    stp w9, w9, [x19, #WJ_FD]
    mov x20, x1
    mov x1, x0
    add x0, x19, #WJ_SAVES
    mov x2, #1024
    bl _strlcpy
    cmp x0, #1024
    b.hs 7f
    add x0, x19, #WJ_FOLDER
    mov x1, x20
    mov x2, #1024
    bl _strlcpy
    cmp x0, #1024
    b.hs 7f
    ldrb w9, [x20]                  ; one entry of the saves folder, and no other
    cbz w9, 71f
    mov x0, x20
    mov w1, #'/'
    bl _strchr
    cbnz x0, 71f
    mov x0, x20
    CSTR x1, "."
    bl _strcmp
    cbz w0, 71f
    mov x0, x20
    CSTR x1, ".."
    bl _strcmp
    cbz w0, 71f
    CSTR x2, "%s/%s"
    bl path
    str w0, [x19, #WJ_ROOT]
    add x0, x19, #WJ_PATH
    add x1, sp, #16
    bl _lstat
    cbnz w0, 6f
    ldrh w9, [sp, #16+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #S_DIR
    b.ne 72f
    CSTR x2, "%s/%s/session.lock"
    bl path
    add x0, x19, #WJ_PATH
    add x1, sp, #16
    bl _lstat
    cbnz w0, 1f
    ldrh w9, [sp, #16+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #S_REG
    b.ne 73f
1:  mov x9, #0666
    str x9, [sp]
    add x0, x19, #WJ_PATH
    MOV32 w1, OF_LOCK
    bl _open
    tbnz w0, #31, 6f
    str w0, [x19, #WJ_LOCK]
    mov w1, #6                      ; LOCK_EX | LOCK_NB
    bl _flock
    cbnz w0, 74f
    ldr w0, [x19, #WJ_LOCK]         ; the snowman, half of it as Horizon writes it
    mov x1, #0
    bl _ftruncate
    cbnz w0, 6f
    mov w9, #0x0326
    strh w9, [sp]
    ldr w0, [x19, #WJ_LOCK]
    mov x1, sp
    mov x2, #2
    bl _write
    cmp x0, #2
    b.ne 6f
    CSTR x2, "%s/%s/.chunk-convert-world"
    bl path
    add x0, x19, #WJ_PATH
    add x1, sp, #16
    bl _lstat
    cbz w0, 75f
    CSTR x2, "%s/%s"                ; and the path is the world's again
    bl path
    mov w0, #0
    b 9f
6:  bl bad_errno
    b 8f
7:  mov w0, #ENAMETOOLONG
    bl bad_os
    b 8f
71: BADTEXT "Invalid world folder"
    b 8f
72: BADTEXT "World folder is not a directory"
    b 8f
73: add x1, x19, #WJ_PATH
    BADTEXT "%s is not a regular session lock"
    b 8f
74: CSTR x2, "%s/%s"
    bl path
    add x1, x19, #WJ_PATH
    BADTEXT "%s is already open in another instance"
    b 8f
75: CSTR x2, "%s/%s"
    bl path
    add x1, x19, #WJ_PATH
    BADTEXT "%s: world has an unfinished chunk storage conversion; re-run the conversion to finish it"
8:  bl let_go
    mov w0, #-1
9:  LEAVE
; path(x2 format of the saves folder and the world's): -> WJ_PATH, w0 its length. Both names fit
path:
    ENTER 16
    ADR x19, wj
    add x9, x19, #WJ_SAVES
    add x10, x19, #WJ_FOLDER
    stp x9, x10, [sp]
    add x0, x19, #WJ_PATH
    mov x1, #PATHS
    bl _snprintf
    LEAVE
; let_go(): the lock. The file stays, as with every world that was open once
let_go:
    ENTER
    ADR x19, wj
    ldr w0, [x19, #WJ_LOCK]
    tbnz w0, #31, 9f
    bl _close                       ; nobody else has this descriptor: the lock goes with it
    mov w9, #-1
    str w9, [x19, #WJ_LOCK]
9:  LEAVE

; _wm_reset(cstr saves, cstr folder) -> w0 0, or -1 with the reason in wj
FN _wm_reset
    ENTER
    bl begin
    cbnz w0, 9f
    CSTR x2, "%s/%s/icon.png"
    bl path
    ADR x0, wj+WJ_PATH
    bl _unlink
    cbz w0, 1f
    bl bad_errno
1:  mov w19, w0
    bl let_go
    mov w0, w19
9:  LEAVE

; ---------------------------------------------------------------- the zip

; _wm_backup(cstr saves, cstr folder) -> w0 0 with WJ_ZIP and WJ_BYTES, or -1 with the reason in WJ_ERR and no zip left behind
FN _wm_backup
    ENTER 32+TM_SIZE+32+ST_SIZE
    ADR x19, wj
    str xzr, [x19, #WJ_BYTES]
    stp xzr, xzr, [x19, #WJ_AT]
    stp xzr, xzr, [x19, #WJ_CDN]
    str xzr, [x19, #WJ_N]
    stp xzr, xzr, [x19, #WJ_IN]
    bl begin
    cbnz w0, 9f
    ; the folder of the backups lies beside the saves
    add x20, x19, #WJ_SAVES
    mov x0, x20
    mov w1, #'/'
    bl _strrchr
    sub x21, x0, x20                ; bytes of the parent
    str x21, [sp]
    str x20, [sp, #8]
    ADR x0, wj+WJ_ZIP
    mov x1, #PATHS
    CSTR x2, "%.*s/backups"
    bl _snprintf
    mov w22, w0
    ADR x0, wj+WJ_ZIP
    bl make_dir
    cbnz w0, 7f
    ; its name: the local time, the folder, and a number when there is one already
    ADR x9, _wm_now
    ldr x9, [x9]
    cbnz x9, 1f
    mov x0, #0
    bl _time
    mov x9, x0
1:  str x9, [sp, #16]
    add x0, sp, #16
    add x1, sp, #32
    bl _localtime_r
    add x0, sp, #32+TM_SIZE
    mov x1, #32
    CSTR x2, "%Y-%m-%d_%H-%M-%S"
    add x3, sp, #32
    bl _strftime
    mov w23, #0
2:  add x9, sp, #32+TM_SIZE
    add x10, x19, #WJ_FOLDER
    stp x9, x10, [sp]
    str x23, [sp, #16]
    ADR x0, wj+WJ_ZIP
    add x0, x0, x22
    mov x1, #PATHS
    sub x1, x1, x22
    CSTR x2, "/%s_%s.zip"
    CSTR x9, "/%s_%s (%d).zip"
    cmp w23, #0
    csel x2, x2, x9, eq
    bl _snprintf
    mov x9, #0666
    str x9, [sp]
    ADR x0, wj+WJ_ZIP
    MOV32 w1, OF_NEW
    bl _open
    tbz w0, #31, 3f
    bl ___error
    ldr w0, [x0]
    cmp w0, #EEXIST
    cinc w23, w23, eq
    b.eq 2b
    bl bad_os
    b 7f
3:  str w0, [x19, #WJ_FD]
    mov x0, #BUF
    bl _rt_alloc
    str x0, [x19, #WJ_IN]
    mov x0, #BUF
    bl _rt_alloc
    str x0, [x19, #WJ_OUT]
    ldr w0, [x19, #WJ_ROOT]
    bl tree
    cbnz w0, 4f
    bl finish
4:  mov w24, w0
    ldr w0, [x19, #WJ_FD]
    bl _close
    cbz w0, 5f
    cbnz w24, 5f
    bl bad_errno
    mov w24, #-1
5:  cbz w24, 6f
    ADR x0, wj+WJ_ZIP
    bl _unlink
6:  ldr x0, [x19, #WJ_IN]
    bl _free
    ldr x0, [x19, #WJ_OUT]
    bl _free
    ldr x0, [x19, #WJ_CD]
    bl _free
    str xzr, [x19, #WJ_CD]
    bl let_go
    mov w0, w24
    b 9f
7:  bl let_go
    mov w0, #-1
9:  LEAVE

; make_dir(cstr) -> w0 0: it is a folder, or -1. create_dir_all; what it lies in is there
make_dir:
    ENTER 16+ST_SIZE
    mov x19, x0
    mov w1, #0777
    bl _mkdir
    cbz w0, 9f
    bl ___error
    ldr w20, [x0]
    mov x0, x19
    add x1, sp, #16
    bl _stat
    cbnz w0, 1f
    ldrh w9, [sp, #16+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #S_DIR
    b.eq 9f
1:  mov w0, w20
    bl bad_os
9:  LEAVE

; tree(w0 length of WJ_PATH): every file below that folder -> w0 0 or -1. WJ_PATH is as before afterwards
tree:
    ENTER ST_SIZE
    ADR x19, wj
    mov w20, w0
    add x21, x19, #WJ_PATH
    mov x0, x21
    bl _opendir
    mov x22, x0
    cbz x0, 7f
1:  mov x0, x22
    bl _readdir
    cbz x0, 6f
    add x23, x0, #D_NAME
    ldrb w9, [x23]                  ; . and ..
    cmp w9, #'.'
    b.ne 2f
    ldrb w9, [x23, #1]
    cbz w9, 1b
    cmp w9, #'.'
    b.ne 2f
    ldrb w9, [x23, #2]
    cbz w9, 1b
2:  mov x0, x23
    bl _strlen
    add w24, w20, w0
    add w24, w24, #1
    cmp w24, #PATHS-1
    b.hs 71f
    add x9, x21, x20
    mov w10, #'/'
    strb w10, [x9]
    add x0, x9, #1
    mov x1, x23
    bl _strcpy
    mov x0, x21
    mov x1, sp
    bl _lstat
    cbnz w0, 7f
    ldrh w25, [sp, #ST_MODE]
    and w25, w25, #0xf000
    cmp w25, #S_LNK
    b.eq 72f
    mov x0, x23
    CSTR x1, "session.lock"
    bl _strcmp
    cbz w0, 1b
    mov w0, w24
    cmp w25, #S_DIR
    b.ne 3f
    bl tree
    b 4f
3:  cmp w25, #S_REG
    b.ne 1b                         ; a pipe, a device: passed by
    bl file
4:  cbz w0, 1b
    b 8f
6:  mov w0, #0
    b 81f
7:  bl bad_errno
    b 8f
71: mov w0, #ENAMETOOLONG
    bl bad_os
    b 8f
72: mov x1, x21
    BADTEXT "Cannot back up symbolic link: %s"
8:  mov w0, #-1
81: mov w23, w0
    strb wzr, [x21, x20]
    cbz x22, 9f
    mov x0, x22
    bl _closedir
9:  mov w0, w23
    LEAVE

; What a file has in the zip. Its head is written twice: before its bytes, and once more when their number and sum are known
.set LH_SIZE, 30
.set CH_SIZE, 46
.set EX_SIZE, 12
; file(w0 length of WJ_PATH) -> w0 0 or -1
file:
    ENTER 48
    ADR x19, wj
    add x20, x19, #WJ_PATH
    ldr w9, [x19, #WJ_ROOT]
    add x21, x20, x9                ; "/region/r.0.0.mca"
    sub w22, w0, w9
    mov x0, x20
    MOV32 w1, OF_READ
    bl _open
    tbnz w0, #31, 90f
    mov w23, w0
    add x0, x19, #WJ_FOLDER
    bl _strlen
    mov x24, x0
    add w22, w22, w0                ; the length of its name
    ldr x25, [x19, #WJ_AT]
    ; Bit 11 of the flags when the name is not plain ASCII
    mov w26, #0
    add x0, x19, #WJ_FOLDER
    bl plain
    cbnz w0, 1f
    mov w26, #0x800
1:  mov x0, x21
    bl plain
    cbnz w0, 2f
    mov w26, #0x800
2:  ; the head
    MOV32 w9, 0x04034b50
    mov w10, #20
    str w9, [sp]
    strh w10, [sp, #4]
    strh w26, [sp, #6]
    mov w9, #8                      ; deflate
    strh w9, [sp, #8]
    strh wzr, [sp, #10]
    mov w9, #0x21                   ; 1980-01-01
    strh w9, [sp, #12]
    stur wzr, [sp, #14]
    stur wzr, [sp, #18]
    stur wzr, [sp, #22]
    strh w22, [sp, #26]
    strh wzr, [sp, #28]
    mov x0, sp
    mov x1, #LH_SIZE
    bl put
    cbnz w0, 80f
    add x0, x19, #WJ_FOLDER
    mov x1, x24
    bl put
    cbnz w0, 80f
    mov x0, x21
    sub w1, w22, w24
    bl put
    cbnz w0, 80f
    ; the bytes
    ldr x28, [x19, #WJ_AT]          ; where they start
    add x0, x19, #WJ_Z
    mov x1, #Z_SIZE
    bl _bzero
    add x0, x19, #WJ_Z
    mov w1, #6
    mov w2, #8
    mov w3, #-15                    ; no head of zlib's own
    mov w4, #8
    mov w5, #0
    CSTR x6, "1.2.11"
    mov w7, #Z_SIZE
    bl _deflateInit2_
    cbnz w0, 81f
    str xzr, [sp, #32]              ; the bytes of the file, and their sum
    str wzr, [sp, #40]
3:  mov w0, w23
    ldr x1, [x19, #WJ_IN]
    mov x2, #BUF
    bl _read
    mov x27, x0
    tbz x0, #63, 4f
    bl ___error
    ldr w0, [x0]
    cmp w0, #EINTR
    b.eq 3b
    bl bad_os
    b 79f
4:  ldr x9, [sp, #32]
    add x9, x9, x27
    str x9, [sp, #32]
    ldr w0, [sp, #40]
    ldr x1, [x19, #WJ_IN]
    mov w2, w27
    bl _crc32
    str w0, [sp, #40]
    add x9, x19, #WJ_Z
    ldr x10, [x19, #WJ_IN]
    str x10, [x9, #Z_IN]
    str w27, [x9, #Z_AVIN]
5:  add x0, x19, #WJ_Z
    ldr x10, [x19, #WJ_OUT]
    str x10, [x0, #Z_OUT]
    mov w10, #BUF
    str w10, [x0, #Z_AVOUT]
    mov w1, #Z_FINISH
    cmp x27, #0
    csel w1, w1, wzr, eq
    bl _deflate
    str w0, [sp, #44]
    ldr x0, [x19, #WJ_OUT]
    ldr w9, [x19, #WJ_Z+Z_AVOUT]
    mov w1, #BUF
    sub w1, w1, w9
    bl put
    cbnz w0, 79f
    ldr w9, [x19, #WJ_Z+Z_AVOUT]    ; a full buffer: there may be more
    cbz w9, 5b
    cbnz x27, 3b
    ldr w9, [sp, #44]
    cmp w9, #Z_END
    b.ne 78f
    add x0, x19, #WJ_Z
    bl _deflateEnd
    ; the head again, with the three numbers; no file of 4 GB
    ldr x9, [sp, #32]
    ldr x10, [x19, #WJ_AT]
    sub x10, x10, x28
    MOV32 w11, 0xffffffff
    cmp x9, x11
    ccmp x10, x11, #2, lo
    b.hs 82f
    ldr w12, [sp, #40]
    stur w12, [sp, #14]
    stur w10, [sp, #18]
    stur w9, [sp, #22]
    ldr w0, [x19, #WJ_FD]
    mov x1, sp
    mov x2, #LH_SIZE
    mov x3, x25
    bl _pwrite
    cmp x0, #LH_SIZE
    b.ne 83f
    ; and its entry in the directory
    add w0, w22, #CH_SIZE+EX_SIZE
    bl grow
    mov x20, x0
    MOV32 w9, 0x02014b50
    mov w10, #0x0314                ; made by a Unix
    str w9, [x20]
    strh w10, [x20, #4]
    ldr x9, [sp, #4]                ; needed, flags, method, time
    stur x9, [x20, #6]
    ldur x9, [sp, #12]              ; date, sum, half of the packed length
    stur x9, [x20, #14]
    ldur x9, [sp, #20]              ; the other half, the length, that of the name
    stur x9, [x20, #22]
    str xzr, [x20, #30]             ; none of the rest
    MOV32 w9, 0x81a40000            ; a file, rw-r--r--
    stur w9, [x20, #38]
    stur w25, [x20, #42]
    add x0, x20, #CH_SIZE
    add x1, x19, #WJ_FOLDER
    mov x2, x24
    bl _memcpy
    add x0, x20, #CH_SIZE
    add x0, x0, x24
    mov x1, x21
    sub w2, w22, w24
    bl _memcpy
    add w9, w22, #CH_SIZE
    ADR x10, _wm_big
    ldr x10, [x10]
    cmp x25, x10
    b.lo 6f
    mov w11, #-1                    ; too far in for 32 bits
    stur w11, [x20, #42]
    mov w11, #45
    strh w11, [x20, #6]
    mov w11, #EX_SIZE
    strh w11, [x20, #30]
    add x12, x20, x9
    mov w11, #1
    strh w11, [x12]
    mov w11, #8
    strh w11, [x12, #2]
    stur x25, [x12, #4]
    add w9, w9, #EX_SIZE
6:  ldr x10, [x19, #WJ_CDN]
    add x10, x10, x9
    str x10, [x19, #WJ_CDN]
    ldr x10, [x19, #WJ_N]
    add x10, x10, #1
    str x10, [x19, #WJ_N]
    mov w24, #0
    b 85f
78: BADTEXT "corrupt deflate stream"
79: add x0, x19, #WJ_Z
    bl _deflateEnd
80: mov w24, #-1
    b 85f
81: BADTEXT "deflate does not start"
    b 80b
82: BADTEXT "Large file option has not been set"
    b 80b
83: bl bad_errno
    b 80b
85: mov w0, w23
    bl _close
    mov w0, w24
    b 99f
90: bl bad_errno
99: LEAVE
; plain(cstr) -> w0 1: ASCII only. Leaf
plain:
1:  ldrb w9, [x0], #1
    tbnz w9, #7, 2f
    cbnz w9, 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
; put(x0 bytes, x1 number): behind what the zip has -> w0 0 or -1
put:
    ENTER
    ADR x19, wj
    mov x20, x0
    mov x21, x1
1:  cbz x21, 8f
    ldr w0, [x19, #WJ_FD]
    mov x1, x20
    mov x2, x21
    bl _write
    cmp x0, #0
    b.gt 2f
    b.eq 3f
    bl ___error
    ldr w0, [x0]
    cmp w0, #EINTR
    b.eq 1b
    bl bad_os
    b 9f
2:  add x20, x20, x0
    sub x21, x21, x0
    ldr x9, [x19, #WJ_AT]
    add x9, x9, x0
    str x9, [x19, #WJ_AT]
    b 1b
3:  BADTEXT "failed to write whole buffer"
    b 9f
8:  mov w0, #0
9:  LEAVE
; grow(w0 bytes) -> x0 room for so many behind the directory
grow:
    ENTER
    ADR x19, wj
    mov w20, w0
    ldp x21, x9, [x19, #WJ_CD]
    add x10, x9, x20
    ldr x11, [x19, #WJ_CDCAP]
    cmp x10, x11
    b.ls 1f
    lsl x22, x10, #1
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    mov x1, x21
    ldr x2, [x19, #WJ_CDN]
    cbz x21, 2f
    bl _memcpy
    mov x0, x21
    bl _free
2:  str x23, [x19, #WJ_CD]
    str x22, [x19, #WJ_CDCAP]
1:  ldp x0, x9, [x19, #WJ_CD]
    add x0, x0, x9
    LEAVE

; finish(): the directory and the end of the zip -> w0 0 or -1
finish:
    ENTER 112
    ADR x19, wj
    ldr x20, [x19, #WJ_AT]          ; where the directory starts
    ldp x0, x1, [x19, #WJ_CD]
    mov x21, x1
    bl put
    cbnz w0, 9f
    ldr x22, [x19, #WJ_N]
    ADR x23, _wm_big
    ldr x23, [x23]
    mov w24, #0xffff
    cmp x22, x24
    ccmp x21, x23, #2, lo
    ccmp x20, x23, #2, lo
    b.lo 1f
    ; zip64: a record with the long numbers, and where that is
    ldr x25, [x19, #WJ_AT]
    MOV32 w9, 0x06064b50
    str w9, [sp]
    mov x9, #44
    stur x9, [sp, #4]
    MOV32 w9, 0x002d002d            ; 4.5, twice
    str w9, [sp, #12]
    str xzr, [sp, #16]              ; one disk
    stp x22, x22, [sp, #24]
    stp x21, x20, [sp, #40]
    MOV32 w9, 0x07064b50
    stp w9, wzr, [sp, #56]
    str x25, [sp, #64]
    mov w9, #1
    str w9, [sp, #72]
    mov x0, sp
    mov x1, #76
    bl put
    cbnz w0, 9f
1:  cmp x22, x24
    csel x22, x22, x24, lo
    MOV32 w9, 0xffffffff
    cmp x21, x23
    csel x21, x21, x9, lo
    cmp x20, x23
    csel x20, x20, x9, lo
    MOV32 w9, 0x06054b50
    stp w9, wzr, [sp]
    strh w22, [sp, #8]
    strh w22, [sp, #10]
    stp w21, w20, [sp, #12]
    strh wzr, [sp, #20]
    mov x0, sp
    mov x1, #22
    bl put
    cbnz w0, 9f
    ldr x9, [x19, #WJ_AT]
    str x9, [x19, #WJ_BYTES]
9:  LEAVE

; ---------------------------------------------------------------- the worker

; worker(unused): the names are in wj already
worker:
    ENTER 2048
    ADR x19, wj
    mov x0, sp                      ; begin writes them there again
    add x1, x19, #WJ_SAVES
    mov x2, #1024
    bl _strlcpy
    add x0, sp, #1024
    add x1, x19, #WJ_FOLDER
    mov x2, #1024
    bl _strlcpy
    mov x0, sp
    add x1, sp, #1024
    bl _wm_backup
    cmp w0, #0
    mov w9, #2
    cinc w9, w9, ne
    stlr w9, [x19]                  ; WJ_STATE, after all the rest
    mov x0, #0
    LEAVE

; ---------------------------------------------------------------- the screens
.ifndef WM_TEST

FN _wm_icon
    ENTER 16+1024+ST_SIZE
    cbz x0, 8f
    ldr x19, [x0, #WE_FOLDER]
    bl _lists_saves
    stp x0, x19, [sp]
    add x0, sp, #16
    mov x1, #1024
    CSTR x2, "%s/%s/icon.png"
    bl _snprintf
    cmp w0, #1024
    b.hs 8f
    add x0, sp, #16
    add x1, sp, #1024+16
    bl _stat
    cbnz w0, 8f
    ldrh w9, [sp, #1024+16+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #S_REG
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE

FN _wm_act
    ENTER 1024
    mov w19, w0
    mov x0, sp                      ; the list may be read again: the row's own text goes
    ldr x1, [x1, #WE_FOLDER]
    mov x2, #1024
    bl _strlcpy
    bl _lists_saves
    mov x20, x0
    cmp w19, #21
    b.eq 2f
    cmp w19, #22
    b.eq 3f
    cmp w19, #23
    b.eq 4f
    ; Reset Icon
    mov x1, sp
    bl _wm_reset
    cbnz w0, 8f
    TELL UA_WORLDS                  ; the list has the picture still
    mov x0, sp
    bl _ui_world_pick
    b 9f
2:  CSTR x0, "%s/%s"
    mov x1, x20
    mov x2, sp
    bl open_folder
    cbnz w0, 8f
    b 9f
4:  mov x0, x20
    mov w1, #'/'
    bl _strrchr
    sub x1, x0, x20
    mov x2, x20
    CSTR x0, "%.*s/backups"
    bl open_folder
    cbnz w0, 8f
    b 9f
3:  mov x0, x20
    mov x1, sp
    bl start
    b 9f
8:  ADR x0, wj+WJ_ERR
    bl show_error
9:  LEAVE

; open_folder(cstr format, x1, x2 what goes in): makes it if it is not there and shows it in the Finder -> w0 0 or -1
open_folder:
    ENTER 16+PATHS
    stp x1, x2, [sp]
    mov x2, x0
    add x19, sp, #16
    mov x0, x19
    mov x1, #PATHS
    bl _snprintf
    mov x0, x19
    bl make_dir
    cbnz w0, 9f
.ifdef HARNESS
    str x19, [sp]                   ; a game under test only says what it would open
    CSTR x0, "folder %s\n"
    bl _printf
.else
    bl _objc_autoreleasePoolPush
    mov x20, x0
    CLS x0, NSString
    mov x2, x19
    MSG "stringWithUTF8String:"
    cbz x0, 3f
    mov x2, x0
    CLS x0, NSURL
    mov w3, #1
    MSG "fileURLWithPath:isDirectory:"
    cbz x0, 3f
    mov x21, x0
    CLS x0, NSWorkspace
    MSG "sharedWorkspace"
    mov x2, x21
    MSG "openURL:"
3:  mov x0, x20
    bl _objc_autoreleasePoolPop
.endif
    mov w0, #0
9:  LEAVE

; start(cstr saves, cstr folder): the backup
start:
    ENTER 16
    mov x20, x0
    mov x21, x1
    ADR x19, wj
    ldar w9, [x19]
    cbnz w9, 9f                     ; one at a time
    add x0, x19, #WJ_SAVES
    mov x1, x20
    mov x2, #1024
    bl _strlcpy
    add x0, x19, #WJ_FOLDER
    mov x1, x21
    mov x2, #1024
    bl _strlcpy
    mov w9, #1
    stp w9, wzr, [x19]
    mov x0, sp
    mov x1, #0
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbz w0, 1f
    bl bad_os
    mov w9, #3
    str w9, [x19]
    b 2f
1:  ldr x0, [sp]
    bl _pthread_detach
2:  mov w0, #SC_WBACKUP
    bl _ui_show
9:  LEAVE

FN _wmb_build
    ENTER
    ADR x9, _gui
    ldr w27, [x9, #GU_W]
    TR x2, "selectWorld.waitingForBackup.title"
    mov w4, #80
    mov w5, #-1
    bl centered
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]           ; the next picture every 300 ms
    MOV32 w10, 300000000
    udiv x9, x9, x10
    and x9, x9, #3
    ADR x2, dots
    add x2, x2, x9, lsl #3
    mov w4, #120
    MOV32 w5, GRAY
    bl centered
    TR x0, "selectWorld.waitingForBackup.message"
    mov w1, #360
    mov w2, #132
    MOV32 w3, LIGHT
    bl lines
    LEAVE
.section __TEXT,__const
.p2align 3
dots:   .ascii "O o o\0\0\0o O o\0\0\0o o O\0\0\0o O o\0\0\0"
.text
.p2align 2
; centered(x2 cstr, w4 y, w5 colour)
centered:
    ENTER
    mov w19, w5
    ADR x9, _gui
    ldr w3, [x9, #GU_W]
    lsr w3, w3, #1
    mov w0, #WK_CTEXT
    mov w1, #-1
    mov w5, #0
    mov w6, #9
    mov w7, #0
    bl _ui_wg
    str w19, [x0, #WG_COLOR]
    LEAVE
; lines(cstr, w1 width, w2 first y, w3 colour) -> w0 lines
lines:
    ENTER 32*TL_SIZE
    mov w21, w2
    mov w22, w3
    mov w2, #32
    mov x3, sp
    bl _text_wrap
    mov w20, w0
    mov w19, #0
1:  cmp w19, w20
    b.hs 9f
    mov w9, #TL_SIZE
    mov x10, sp
    umaddl x23, w19, w9, x10
    ADR x24, wm_lines
    add x24, x24, x19, lsl #9
    mov x0, x23
    mov x1, x24
    bl _text_codes                  ; a colour goes on in the next line
    ldr x1, [x23, #TL_PTR]
    ldr w2, [x23, #TL_LEN]
    mov w9, #480
    cmp w2, w9
    csel w2, w2, w9, lo
    strb wzr, [x0, x2]
    bl _memcpy
    mov x2, x24
    mov w4, w21
    mov w5, w22
    bl centered
    add w21, w21, #9
    add w19, w19, #1
    b 1b
9:  mov w0, w20
    LEAVE

; is it done? Only once the screen was there for a frame. poll_backup
FN _wmb_over
    ENTER 16+1024
    ADR x19, wj
    ldr w9, [x19, #WJ_SHOWN]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x19, #WJ_SHOWN]
    b 9f
1:  ldar w20, [x19]
    cmp w20, #2
    b.lo 9f
    str wzr, [x19]
    add x0, sp, #16
    add x1, x19, #WJ_FOLDER
    mov x2, #1024
    bl _strlcpy
    bl _ui_back                     ; and Edit World goes too, with a name that was not saved
    bl _ui_back
    TELL UA_WORLDS
    add x0, sp, #16
    bl _ui_world_pick
    cmp w20, #2
    b.ne 2f
    ADR x21, wm_text
    add x9, sp, #16
    str x9, [sp]
    TR x2, "selectWorld.edit.backupCreated"
    mov x0, x21
    mov x1, #512
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    ldr x1, [x19, #WJ_BYTES]        ; MB, a part counts whole
    MOV32 w9, 0xfffff
    add x1, x1, x9
    lsr x1, x1, #20
    add x0, sp, #16
    bl _rt_itoa
    add x9, sp, #16
    str x9, [sp]
    TR x2, "selectWorld.edit.backupSize"
    add x0, x21, #512
    mov x1, #512
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    mov x1, x21
    add x2, x21, #512
    b 3f
2:  TR x1, "selectWorld.edit.backupFailed"
    ADR x2, wj+WJ_ERR
3:  mov w0, #SY_WORLD
    mov w3, #SYT_SHORT
    MOV32 w4, SY_YELLOW
    bl _toast_system
9:  LEAVE

; ---- what failed
FN _wm_renamed
    ENTER
    ADR x19, _ui
    ldr x0, [x19, #UI_NOTE]
    cbz x0, 9f
    str xzr, [x19, #UI_NOTE]
    bl show_error
    mov w0, #1
9:  LEAVE
; show_error(cstr)
show_error:
    mov x1, x0
    mov x0, #0
FN _wm_alert
    stp x29, x30, [sp, #-16]!
    ADR x9, wm_title
    str x0, [x9]
    ADR x0, wm_error
    mov x2, #ERRS
    bl _strlcpy
    mov w0, #SC_WERROR
    bl _ui_show
    ldp x29, x30, [sp], #16
    ret
FN _wme_build
    ENTER 32*TL_SIZE
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    ADR x0, wm_error
    sub w1, w27, #50
    mov w2, #32
    mov x3, sp
    bl _text_wrap
    add w20, w0, w0, lsl #3
    ADR x9, wm_title
    ldr x2, [x9]
    cbnz x2, 1f
    sub w19, w28, #61               ; confirm_top
    sub w19, w19, w20
    asr w19, w19, #1
    TR x2, "selectWorld.access_failure"
    add w21, w19, #17               ; the text, then the button
    add w22, w19, w20
    add w22, w22, #41
    b 2f
1:  mov w19, #70                    ; AlertScreen: the button after the text, but not above or below its place
    mov w21, #90
    add w22, w20, #102
    mov w9, #6
    udiv w9, w28, w9
    add w9, w9, #96
    cmp w22, w9
    csel w22, w22, w9, gt
    sub w9, w28, #24
    cmp w22, w9
    csel w22, w22, w9, lt
2:  mov w4, w19
    mov w5, #-1
    bl centered
    ADR x0, wm_error
    sub w1, w27, #50
    mov w2, w21
    mov w3, #-1
    bl lines
    TR x2, "gui.back"
    mov w0, #WK_BUTTON
    mov w1, #2
    lsr w3, w27, #1
    sub w3, w3, #75
    mov w4, w22
    mov w5, #150
    mov w6, #20
    mov w7, #0
    bl _ui_wg
    LEAVE
.endif
