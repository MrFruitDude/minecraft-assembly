; /dialog show <targets> <dialog> and /dialog clear <targets>. command.s parses them and gives them to KC_HOOK; gamecmd.s
; passes them on. The screen is dialogui.s, the dialogs themselves dialog.s. x28 is the CX of command.s, as in advcmd.s:
; _cx_ents and _cx_failm do not come back.
;   _dlgc_run(CX*, w1 C_*) -> x0 how many players, HOOK_NO for another command
; Horizon: horizon-client/src/game/administration/commands/extra.rs, cmd_dialog, show_dialog_to, clear_dialog_to
; A dialog that cannot be read opens nothing, and the command still says that it did, as there. Only the player of this window
; is shown one: guests of the world are not told (packets 143 and 144).
.include "macros.inc"
.include "contract.inc"
.include "command.inc"

.set NW_BUF, 0                      ; nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_SIZE, 48

.ifndef C_DLG_SHOW                  ; command.inc
.set C_DLG_SHOW, 129
.set C_DLG_CLEAR, 130
.endif

; this file also links without dialogui.s: then nothing opens
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _dlgui_show, _dlgui_ref, _dlgui_clear, _dlg_own
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text

FN _dlgc_run
    cmp w1, #C_DLG_SHOW
    b.eq 1f
    cmp w1, #C_DLG_CLEAR
    b.eq 1f
    MOV64 x0, HOOK_NO
    ret
1:  ENTER NW_SIZE + NV_SIZE
    mov x28, x0
    mov w20, w1
    CSTR x1, "targets"
    bl _cx_get
    mov w1, #1
    bl _cx_ents
    mov x21, x0                     ; {handle, _}[]
    mov w22, w1
    cmp w20, #C_DLG_CLEAR
    b.ne 2f
    bl _dlgui_clear
    b 5f
2:  CSTR x1, "dialog"
    bl _cx_get
    ldr x9, [x0, #AV_I]
    ldr x23, [x0, #AV_P]
    tbnz x9, #63, 3f
    mov x0, x23                     ; its name
    add x1, sp, #NW_SIZE
    bl _dlg_own
    cbz w0, 5f
    add x0, sp, #NW_SIZE
    bl _dlgui_show
    b 5f
3:  mov x0, sp                      ; the dialog itself
    bl _nw_init
    mov x0, x23
    mov x1, sp
    bl _snbt_compound
    cbz w0, 4f
    ldp x0, x1, [sp, #NW_BUF]
    ldrb w9, [x0], #2               ; without the root's empty name, as in a packet
    strb w9, [x0]
    sub x1, x1, #2
    bl _dlgui_ref
4:  mov x0, sp
    bl _nw_free
5:  cmp w20, #C_DLG_CLEAR
    CSTR x0, "commands.dialog.show.single"
    CSTR x9, "commands.dialog.clear.single"
    csel x0, x9, x0, eq
    CSTR x10, "commands.dialog.show.multiple"
    CSTR x11, "commands.dialog.clear.multiple"
    csel x10, x11, x10, eq
    cmp w22, #1
    csel x0, x0, x10, eq
    b.ne 6f
    bl _cx_msg
    ldr x0, [x21]
    bl _cx_name
    bl _cx_arg
    b 7f
6:  bl _cx_msg
    mov w1, w22
    bl _cx_arg_i
7:  bl _cx_ok
    mov w0, w22
    LEAVE
