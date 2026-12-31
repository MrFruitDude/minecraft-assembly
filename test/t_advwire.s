; Test of advwire.s with play.s, score.s and the screen (advui.s): the packets of test/advwire_ref.py, whose results it writes for that
; script to compare; those of the recorded server sessions, with pictures build/t_advwire/<session>.bmp; damaged ones; what goes out.
;   python3 test/advwire_ref.py make
;   TN=advwire tools/t.sh advwire advui score book screens gui text assets font json pack item menu recipe options nbt rng model gfx play netbuf entity chunkwire jmath ../test/stub_piston ../test/stub_gui ../test/stub_level
;   python3 test/advwire_ref.py
; needs the player's install, build/pack/26.4.1.pack and build/fixtures2 (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "../../test/stub_net.s"
.set CAP, 60000
.zerofill __DATA,__bss,fields,128*8,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,toasts,8,3
.zerofill __DATA,__bss,pcb,1024,4          ; room for play.s's PCB, all empty

.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.macro ASK what, x1=xzr
    adrp x16, _av_srv@GOTPAGE
    ldr x16, [x16, _av_srv@GOTPAGEOFF]
    ldr x16, [x16]
    mov x1, \x1
    mov w0, #\what
    blr x16
.endm

.text
.p2align 2
; what the linked modules would call and this test never does
.globl _save_dat_read, _save_dat_write, _vit_attr, _phys_collide, _proj_atan2, _iw_item, _iw_net
_iw_item:                           ; itemwire.s: leaves its mark
    mov w9, #0x77
    str w9, [x0, #SK_AUX]
_iw_net:
_phys_collide:
_proj_atan2:
_save_dat_read:
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
; feed(x0 bytes, x1 length) -> x0 1 when that is a packet 134: play.s's decoder, then the listener
feed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    mov x1, x0
    mov w0, #134
    ADR x3, fields
    bl _play_decode
    tbnz x0, #63, 1f
    mov x0, #0
    ADR x1, fields
    mov w2, #134
    CKCALL _aw_on_update
    mov x0, #1
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #16
    ret
; toast(w0 frame, SK*, cstr title), as _toast_advancement
toast:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    sub sp, sp, #16
    mov w9, w0
    stp x9, x2, [sp]
    ADR x0, toasts
    ldr x0, [x0]
    CSTR x1, "%d %s\n"
    bl _fprintf
    add sp, sp, #16
    ldr x9, [sp, #16]
    ldr w9, [x9]
    IS "the toast has the advancement's icon", w9, #1
    ldr x9, [sp, #16]
    ldr w9, [x9, #SK_AUX]
    IS "its components under their saved names", w9, #0x77
    ldp x29, x30, [sp], #32
    ret
; made(): the packets of the script, and what is there after each
made:
    ENTER 32
    CSTR x0, "build/t_advwire/packets.bin"
    ADR x1, len
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP: python3 test/advwire_ref.py make"
    bl _puts
    b 9f
1:  mov x19, x0
    mov x20, x0
    ADR x9, len
    ldr x9, [x9]
    add x21, x20, x9
    CSTR x0, "build/t_advwire/states.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x22, x0
    CSTR x0, "build/t_advwire/toasts.txt"
    CSTR x1, "w"
    bl _fopen
    ADR x9, toasts
    str x0, [x9]
    ADR x10, toast
    adrp x9, _aw_toast@GOTPAGE
    ldr x9, [x9, _aw_toast@GOTPAGEOFF]
    str x10, [x9]
2:  cmp x20, x21
    b.hs 8f
    ldr w1, [x20], #4
    mov x0, x20
    add x20, x20, x1
    bl feed
    CHECK "a packet of the script", x20
    CSTR x0, "-\n"
    ADR x1, toasts
    ldr x1, [x1]
    bl _fputs
    ASK AS_LIST
    mov x23, x0
    mov w24, w1
    str w1, [sp]
    mov x0, sp
    mov x1, #4
    mov x2, #1
    mov x3, x22
    bl _fwrite
3:  cbz w24, 2b
    sub w24, w24, #1
    ldr w9, [x23, #AV_PARENT]
    ldp w10, w11, [x23, #AV_X]
    stp w9, w10, [sp]
    ldp w12, w13, [x23, #AV_FRAME]
    stp w11, w12, [sp, #8]
    ldp w9, w10, [x23, #AV_GOT]
    stp w13, w9, [sp, #16]
    str w10, [sp, #24]
    mov x0, sp
    mov x1, #28
    mov x2, #1
    mov x3, x22
    bl _fwrite
.irp at, AV_ID, AV_TITLE, AV_DESC, AV_BACK
    ldr x0, [x23, #\at]
    bl word
.endr
    add x23, x23, #AV_SIZE
    b 3b
8:  mov x0, x22
    bl _fclose
    ADR x0, toasts
    ldr x0, [x0]
    bl _fclose
    adrp x9, _aw_toast@GOTPAGE
    ldr x9, [x9, _aw_toast@GOTPAGEOFF]
    str xzr, [x9]
    mov x0, x19
    bl _rt_free
9:  LEAVE
word: ; (cstr or 0): into the file x22
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x9, ""
    cmp x0, #0
    csel x0, x9, x0, eq
    str x0, [sp, #16]
    bl _strlen
    add x1, x0, #1
    ldr x0, [sp, #16]
    mov x2, #1
    mov x3, x22
    bl _fwrite
    ldp x29, x30, [sp], #32
    ret

begin:
    ENTER
    ADR x9, now
    ldr x7, [x9]
    MOV32 w10, 300000000
    add x7, x7, x10
    str x7, [x9]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
; shot(cstr name)
shot:
    ENTER 16
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_advwire/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; session(cstr name): its packets, and the screen after them; the last one again, damaged everywhere
session:
    ENTER 32
    mov x19, x0
    CKCALL _aw_clear
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/fixtures2/session_%s.bin"
    bl _snprintf
    ADR x0, path
    ADR x1, len
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP: no recorded session"
    bl _puts
    b 9f
1:  mov x20, x0
    mov x21, x0
    ADR x9, len
    ldr x9, [x9]
    add x22, x20, x9
    mov w25, #0
2:  cmp x21, x22
    b.hs 3f
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    add x0, x21, #12
    add x21, x0, x11
    cmp w9, #4
    b.ne 2b
    cmp w10, #134
    b.ne 2b
    mov x1, x11
    mov x23, x0
    mov x24, x11
    bl feed
    CHECK "a session's packet", x25
    add w25, w25, #1
    b 2b
3:  ASK AS_LIST
    mov x26, x0
    mov w27, w1
    mov w28, #0                     ; done
    mov w9, w27
4:  cbz w9, 5f
    sub w9, w9, #1
    ldr w10, [x26, #AV_FLAGS]
    ubfx w10, w10, #2, #1
    add w28, w28, w10
    add x26, x26, #AV_SIZE
    b 4b
5:  stp x19, x25, [sp]
    stp x27, x28, [sp, #16]
    CSTR x0, "advwire: session %s: %ld packets, %ld advancements, %ld done\n"
    bl _printf
    CKCALL _ui_advancements
    mov x0, x19
    bl shot
    CKCALL _ui_back
    ; each byte in turn is another one: whatever comes of it, nothing breaks
    cbz w25, 8f
    lsr x26, x24, #9                ; at most 512 places
    add x26, x26, #1
    mov x25, #0
6:  ldrb w27, [x23, x25]
    eor w9, w27, #0x3
    strb w9, [x23, x25]
    mov x0, x23
    mov x1, x24
    bl feed
    strb w27, [x23, x25]
    bl begin
    CKCALL _ui_advancements
    CKCALL _ui_draw
    CKCALL _ui_back
    add x25, x25, x26
    cmp x25, x24
    b.lo 6b
    mov x0, #1
    CHECK "damaged packets", x24
8:  mov x0, x20
    bl _rt_free
9:  LEAVE

FN _main
    ENTER 32
    mov w0, #120
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    CKCALL _av_open
    CKCALL _aw_open
    ADR x0, pcb                     ; play.s learns how to read layouts
    bl _play_init
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    stp w9, w9, [x19, #FP_SKYTOP]
    MOV64 x9, 100000000000
    ADR x10, now
    str x9, [x10]
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    mov w9, #UF_WORLD|UF_SERVER
    UIW w9, UI_FLAGS
    bl made
    CSTR x0, "stand"
    bl session
    CSTR x0, "death"
    bl session
    CSTR x0, "other_player_by_other"
    bl session
    ; what goes out
    CKCALL _stub_clear
    CSTR x19, "minecraft:end/root"
    ASK AS_TAB, x19
    ASK AS_CLOSED
    ADR x9, _stub_nout
    ldr x9, [x9]
    IS "two answers", w9, #2
    ADR x0, _stub_out
    ADR x1, outs
    mov x2, #37
    bl _memcmp
    IS "a tab, then closed", w0, #0
    CKCALL _aw_clear
    ASK AS_LIST
    IS "forgotten", w1, #0
99: CSTR x0, "advwire"
    bl _t_done
    LEAVE
.section __TEXT,__const
.p2align 2
outs:                               ; {id, length, bytes padded to 4}
    .long 51, 20
    .byte 0, 18
    .ascii "minecraft:end/root"
    .long 51, 1
    .byte 1
