; Ties skin.s to those who draw: entmodel.s (players, heads, the own arm, capes), gui.s (the figure in the inventory,
; heads in slots) and tablist.s (faces). docs/PARITY-skin.md. Main thread only.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"

.set SO_SKIN, 0                 ; skin.s
.set SO_SKINID, 8
.set SO_DEF, 12
.set SO_SLIM, 16
.set SO_SIZE, 32
.set SR_SIZE, 32                ; gui.s
.set HS_UUID, 160               ; entmodel.s
.set AT_SIZE, 2048              ; gui.s
; GP: a place of 64 x 64 in the GUI's picture
.set GP_SR, 0
.set GP_ID, 32                  ; u32 0 = free
.set GP_USED, 36                ; u32 frame
.set GP_SIZE, 48
.set MAX_GP, 128                ; the tab list shows 80 at most
.set GP_REST, 4                 ; frames the GPU may still be reading it
.set WHO_EVERY, 64              ; frames
.zerofill __DATA,__bss,su_gp,MAX_GP*GP_SIZE,4
.zerofill __DATA,__bss,su_me,16,3           ; as EN_UUID
.zerofill __DATA,__bss,su_frame,4,2
.zerofill __DATA,__bss,su_owner,4,2         ; somebody is signed in

.section __DATA,__const
.p2align 3
su_def:                                     ; tab_list.rs default_skin
.irp kind, slim, wide
.irp who, alex, ari, efe, kai, makena, noor, steve, sunny, zuri
    .section __TEXT,__cstring,cstring_literals
Ldef_\kind\()_\who: .asciz "entity/player/\kind/\who"
    .section __DATA,__const
    .quad Ldef_\kind\()_\who
.endr
.endr
.text

; _skinui_init(): after _entm_init, _gui_open and _reg_find work
FN _skinui_init
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _skin_init
    ADR x0, _skin_player
    ADR x1, _skin_head_item
    ADR x2, _skin_head_nbt
    bl _entm_set_skins
    ADR x9, _gui_skinfn
    ADR x10, _skinui_tex
    str x10, [x9]
    ADR x9, _play_gone_fn
    ADR x10, _skin_keep
    str x10, [x9]
    ADR x9, _auth_profile_fn
    ADR x10, _skin_account_post
    str x10, [x9]
    ldp x29, x30, [sp], #16
    ret

; _skinui_frame(): once a frame before anything is drawn. Every 64th asks who plays: the account, or without one the
; name's offline UUID
FN _skinui_frame
    ENTER 16
    bl _skin_frame
    ADR x9, su_frame
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    tst w10, #WHO_EVERY-1
    b.ne 9f
    mov x0, sp
    bl _auth_uuid
    ADR x19, su_owner
    ldr w20, [x19]
    str w0, [x19]
    cbnz w0, 2f
    cbz w20, 1f
    mov x0, #0                      ; signed out: the look goes with the account
    mov x1, #0
    bl _skin_account
1:  ADR x9, _ui
    ldr x1, [x9, #UI_NAME]
    CSTR x9, "Player"
    cmp x1, #0
    csel x1, x9, x1, eq
    mov x0, sp
    bl _nc_offline_uuid
2:  ldp x9, x10, [sp]
    rev x9, x9
    rev x10, x10
    ADR x11, su_me
    stp x9, x10, [x11]
    ADR x11, _sv_hand
    add x11, x11, #HS_UUID
    stp x9, x10, [x11]
9:  LEAVE

; _skinui_reload(): the GUI's picture was made anew for another resource pack: the faces in it need places again, and heads
; with a picture of the game's own are read again. Main thread, between two frames, after the GUI's reload
FN _skinui_reload
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, su_gp
    MOV32 x1, (MAX_GP*GP_SIZE)
    bl _bzero
    ldp x29, x30, [sp], #16
    b _skin_reload

; _skinui_tex(w0 0 a player, 1 the one who plays here, 2 a head, x1 u64 uuid[2], nothing or SK*) -> x0 SR* of the whole
; 64 x 64 skin, w1 1 = slim. What _gui_skinfn points to
FN _skinui_tex
    ENTER SO_SIZE
    cmp w0, #2
    b.ne 1f
    mov x0, x1
    mov x1, sp
    bl _skin_head_item
    b 3f
1:  ADR x9, su_me
    cbnz w0, 2f
    ldp x10, x11, [x1]              ; one's own line in a server's list needs no signature either
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    csel x9, x9, x1, eq
2:  mov w1, w0
    mov x0, x9
    mov x2, sp
    bl _skin_player
3:  ldr x22, [sp, #SO_SKIN]
    cbz x22, 8f
    ldr w21, [sp, #SO_SKINID]
    ADR x19, su_gp
    ADR x9, su_frame
    ldr w23, [x9]
    mov x24, #0                     ; the one that rests the longest
    mov w25, #GP_REST-1
    mov w26, #MAX_GP
4:  ldr w9, [x19, #GP_ID]
    cbz w9, 6f
    cmp w9, w21
    b.eq 7f
    ldr w9, [x19, #GP_USED]
    sub w9, w23, w9
    cmp w9, w25
    b.ls 5f
    mov w25, w9
    mov x24, x19
5:  add x19, x19, #GP_SIZE
    subs w26, w26, #1
    b.ne 4b
    b 61f
6:  mov w0, #64
    mov w1, #64
    mov x2, x19
    bl _gui_blank
    cbnz x0, 62f
61: mov x19, x24                    ; every place is taken, or the GUI's picture is full
    cbz x19, 8f
    mov x0, x19
    bl _gui_at
    cbz x0, 8f
62: str w21, [x19, #GP_ID]
    mov w9, #64
63: mov w10, #16
64: ldp x11, x12, [x22], #16
    stp x11, x12, [x0], #16
    subs w10, w10, #1
    b.ne 64b
    add x0, x0, #AT_SIZE*4-4096
    add x0, x0, #4096-256
    subs w9, w9, #1
    b.ne 63b
    mov x0, x19
    bl _gui_touch
7:  str w23, [x19, #GP_USED]
    mov x0, x19
    ldr w1, [sp, #SO_SLIM]
    LEAVE
8:  ldr w9, [sp, #SO_DEF]
    ADR x10, su_def
    ldr x0, [x10, w9, uxtw #3]
    bl _gui_tex
    ldr w9, [sp, #SO_DEF]
    cmp w9, #9
    cset w1, lo
    LEAVE
