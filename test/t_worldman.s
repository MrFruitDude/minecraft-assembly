; One operation of worldman.s on a folder, for test/worldman.py, which makes the folders and reads the zip.
; environment: WM_DO backup or reset, WM_SAVES, WM_FOLDER, WM_BIG from where on zip64 is taken, WM_NOW seconds since 1970
; prints "ok <bytes> <zip>" or "failed <reason>"
.set WM_TEST, 1
.include "test.inc"
.include "../worldman.s"
.macro ENV r, name
    CSTR x0, "\name"
    bl _getenv
    mov \r, x0
.endm
.macro ENVN name, to
    ENV x0, "\name"
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoull
    ADR x9, \to
    str x0, [x9]
1:
.endm
FN _t_worldman
    ENTER 16
    ENVN "WM_BIG", _wm_big
    ENVN "WM_NOW", _wm_now
    ENV x19, "WM_SAVES"
    ENV x20, "WM_FOLDER"
    ENV x21, "WM_DO"
    ldrb w9, [x21]
    mov x0, x19
    mov x1, x20
    cmp w9, #'r'
    b.eq 1f
    CKCALL _wm_backup
    b 2f
1:  CKCALL _wm_reset
2:  ADR x19, wj
    ADR x9, wj+WJ_ZIP
    ldr x10, [x19, #WJ_BYTES]
    cbnz w0, 3f
    stp x10, x9, [sp]
    CSTR x0, "ok %llu %s\n"
    bl _printf
    b 4f
3:  ADR x9, wj+WJ_ERR
    str x9, [sp]
    CSTR x0, "failed %s\n"
    bl _printf
4:  ldp w9, w10, [x19, #WJ_FD]      ; the lock is gone whatever happened
    cmn w10, #1
    cset w0, eq
    CHECK "the lock is let go", 0
    CSTR x0, "worldman"
    bl _t_done
    LEAVE
