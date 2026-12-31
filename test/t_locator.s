; Test of locator.s against test/locator_ref.py, which writes the cases, works out the answers itself and compares:
;   sh test/locator.sh
; The packets go through play.s. Needs the player's install (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "../../test/stub_net.s"
.set CAP, 20000
.zerofill __DATA,__bss,fields,64*8,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,list,8192*24,4
.zerofill __DATA,__bss,view,96,4
.zerofill __DATA,__bss,pcb,1024,4
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,out,8,3
.zerofill __DATA,__bss,tmp,64,4
.zerofill __DATA,__bss,files,64*32,4        ; {name, bytes, size}
.zerofill __DATA,__bss,nfiles,4,2
.zerofill __DATA,__bss,ride,64,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,eye,24,3
.comm _view_pl,PL_SIZE,4
.comm _gm_cam,4,2
.comm _sv_hand,176,4
.comm _sv_vit,VT_SIZE,4
.comm _sv_open,4,2
.comm _sv_menu,4096,4
.comm _lvl_main,LVL_SIZE,4

; over(cstr entry, u64 *size): the files of the cases, then the game's own
over:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, files
    ADR x22, nfiles
    ldr w22, [x22]
1:  cbz w22, 3f
    ldr x0, [x21]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x21, x21, #32
    sub w22, w22, #1
    b 1b
2:  ldr x22, [x21, #16]
    str x22, [x20]
    add x0, x22, #1
    bl _malloc
    mov x19, x0
    strb wzr, [x19, x22]
    ldr x1, [x21, #8]
    mov x2, x22
    bl _memcpy
    mov x0, x19
    LEAVE
3:  mov x0, x19
    mov x1, x20
    bl _assets_read_jar
    LEAVE

; put(x0 bytes, x1 how many)
put:
    ADR x9, out
    ldr x3, [x9]
    mov x2, x1
    mov x1, #1
    b _fwrite
.macro FSET s, bits
    MOV32 w9, \bits
    fmov \s, w9
.endm
.macro PUT32 r
    ADR x9, tmp
    str \r, [x9]
    mov x0, x9
    mov x1, #4
    bl put
.endm

; has(cstr picture, x19 quads, w20 how many) -> w0 1 when one of them shows some of it
has:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _gui_tex
    ldrh w9, [x0]
    ldrh w10, [x0, #2]
    ldrh w11, [x0, #4]
    ldrh w12, [x0, #6]
    add w11, w11, w9
    add w12, w12, w10
    scvtf s4, w9
    scvtf s5, w10
    scvtf s6, w11
    scvtf s7, w12
    mov x13, x19
    mov w14, w20
    mov w0, #0
1:  cbz w14, 9f
    ldp s0, s1, [x13, #HV_U]
    ldp s2, s3, [x13, #2*HV_SIZE+HV_U]
    fcmp s0, s4
    b.lt 2f
    fcmp s1, s5
    b.lt 2f
    fcmp s2, s6
    b.gt 2f
    fcmp s3, s7
    b.gt 2f
    mov w0, #1
    b 9f
2:  add x13, x13, #4*HV_SIZE
    sub w14, w14, #1
    b 1b
9:  ldp x29, x30, [sp], #16
    ret

; quads(w1 how many of list, x2 tick): draws them and writes every quad with its texels
quads:
    ENTER
    mov w19, w1
    mov x20, x2
    ADR x0, verts
    mov w1, #CAP
    mov w2, #2000
    mov w3, #1200
    mov w4, #2
    mov w5, #0
    mov w6, #0
    mov x7, #1000
    bl _gui_begin
    ADR x0, list
    mov w1, w19
    mov x2, x20
    CKCALL _loc_paint
quads_out:
    bl _gui_end
    mov w19, w0
    PUT32 w19
    ADR x20, verts
    bl _gui_pixels
    mov x21, x0
1:  cbz w19, 9f
    mov x0, x20
    mov x1, #4*HV_SIZE
    bl put
    ; the least corner of the texels and the size
    ldp s0, s1, [x20, #HV_U]
    ldp s2, s3, [x20, #2*HV_SIZE+HV_U]
    fcvtzs w22, s0
    fcvtzs w23, s1
    fcvtzs w24, s2
    fcvtzs w25, s3
    sub w24, w24, w22
    sub w25, w25, w23
    PUT32 w24
    PUT32 w25
2:  cmp w25, #0
    b.le 3f
    lsl x9, x23, #11
    add x9, x9, x22
    add x0, x21, x9, lsl #2
    lsl w1, w24, #2
    bl put
    add w23, w23, #1
    sub w25, w25, #1
    b 2b
3:  add x20, x20, #4*HV_SIZE
    sub w19, w19, #1
    b 1b
9:  LEAVE

.globl _main
.p2align 2
_main:
    ENTER
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/t_locator/cases.bin"
    ADR x1, len
    bl _rt_read_file
    mov x19, x0
    cbnz x0, 11f
    CSTR x0, "SKIP: python3 test/locator_ref.py make"
    bl _puts
    b 99f
11: CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    ADR x9, len
    ldr x9, [x9]
    add x20, x19, x9
    CSTR x0, "build/t_locator/out.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, out
    str x0, [x9]
    ADR x9, _assets_over
    ADR x10, over
    str x10, [x9]
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    bl _gui_open
    bl _recipe_init
    bl _text_open
    bl _ui_open
    ADR x0, pcb
    bl _play_init
    bl _proj_init                   ; the arctangent's tables, as _al_init does
next:
    cmp x19, x20
    b.hs 90f
    ldr w9, [x19], #4
    cmp w9, #8
    b.hi 80f
    adr x10, 3f
    add x10, x10, w9, uxtw #2
    br x10
3:  b 80f
    b op_packet
    b op_clear
    b op_view
    b op_bright
    b op_tick
    b op_paint
    b op_file
    b op_hud
80: mov x0, #0
    CHECK "a known kind of case", x9
90: ADR x9, out
    ldr x0, [x9]
    bl _fclose
    CSTR x0, "locator"
    bl _t_done
    b 100f
99: mov w0, #0
100:
    LEAVE

op_packet:                          ; u32 length, bytes padded to 4
    ldr w21, [x19], #4
    mov x1, x19
    mov x2, x21
    add x19, x19, x21
    add x19, x19, #3
    and x19, x19, #~3
    ; from a copy that is gone afterwards
    mov x22, x1
    mov x0, x21
    bl _malloc
    mov x23, x0
    mov x1, x22
    mov x2, x21
    bl _memcpy
    mov w0, #142
    mov x1, x23
    mov x2, x21
    ADR x3, fields
    bl _play_decode
    mov x24, x0
    PUT32 w24
    tbnz x24, #63, 1f
    mov x0, #0
    ADR x1, fields
    mov w2, #142
    CKCALL _loc_on_waypoint
1:  mov x0, x23
    mov w1, #0xaa
    mov x2, x21
    bl _memset
    mov x0, x23
    bl _free
    ADR x9, _loc_n
    ldr w21, [x9]
    PUT32 w21
    b next
op_clear:
    CKCALL _loc_clear
    b next
op_view:                            ; LV, u32 entities, pad, {UUID, i32[3], pad, f64[3]}
    ADR x0, view
    mov x1, x19
    mov x2, #96
    bl _memcpy
    add x19, x19, #96
    CKCALL _loc_table
    ldr w21, [x19], #8
    ADR x9, view
    ldr w22, [x9, #84]
1:  cbz w21, 2f
    ldp x0, x1, [x19]
    add x2, x19, #16
    add x3, x19, #32
    mov w4, w22
    CKCALL _loc_seen
    add x19, x19, #56
    sub w21, w21, #1
    b 1b
2:  ADR x0, view
    ADR x1, list
    CKCALL _loc_list
    mov w21, w0
    PUT32 w21
    ADR x22, list
3:  cbz w21, next
    add x0, x22, #4
    mov x1, #20
    bl put
    ldr w0, [x22]
    bl _loc_key
    CSTR x9, "missing"
    cmp x0, #0
    csel x23, x9, x0, eq
    mov x0, x23
    bl _strlen
    mov x24, x0
    PUT32 w24
    mov x0, x23
    mov x1, x24
    bl put
    add x22, x22, #24
    sub w21, w21, #1
    b 3b
op_bright:                          ; u32 colour, f32
    ldr w0, [x19], #4
    ldr s0, [x19], #4
    CKCALL _loc_brightness
    mov w21, w0
    PUT32 w21
    b next
op_tick:                            ; f32 progress, u32 open, u32 kind
    ldp w9, w10, [x19], #8
    ldr w11, [x19], #4
    ADR x12, _sv_vit
    str w9, [x12, #VT_XPPROG]
    ADR x12, _sv_open
    str w10, [x12]
    ADR x12, _sv_menu
    str w11, [x12, #MN_KIND]
    CKCALL _loc_tick
    mov w0, #0
    ADR x9, _ui_loc
    ldr x9, [x9]
    blr x9
    mov w21, w0
    PUT32 w21
    b next
op_paint:                           ; u64 tick: what the last view gave, u32 how many, pad
    ldr x2, [x19], #8
    ldr w1, [x19], #8
    bl quads
    b next
op_file:                            ; u32 name length, u32 size, name with its NUL, bytes; padded to 4
    ldp w21, w22, [x19], #8
    ADR x23, nfiles
    ldr w9, [x23]
    add w10, w9, #1
    str w10, [x23]
    ADR x24, files
    add x24, x24, x9, lsl #5
    str x19, [x24]
    add x19, x19, x21
    stp x19, x22, [x24, #8]
    add x19, x19, x22
    add x19, x19, #3
    and x19, x19, #~3
    CKCALL _loc_reload
    b next
op_hud:                             ; u32 UF_*, u32 1 rides 2 it can jump, f32 how far, f32 progress, u32 level, u32 picture
    ldp w21, w22, [x19], #8
    ldp w23, w24, [x19], #8
    ldp w25, w26, [x19], #8
    ADR x9, _ui
    str w21, [x9, #UI_FLAGS]
    ADR x10, _sv_vit
    str x10, [x9, #UI_VIT]
    ADR x11, iv
    str x11, [x9, #UI_INV]
    str w24, [x10, #VT_XPPROG]
    str w25, [x10, #VT_XPLEVEL]
    MOV32 w11, 0x41a00000
    str w11, [x10, #VT_HEALTH]
    str w11, [x9, #UI_MAXHP]
    mov w11, #20
    str w11, [x10, #VT_FOOD]
    mov w11, #300
    str w11, [x10, #VT_AIR]
    ADR x12, ride
    str w23, [x12, #16]             ; VR_JUMP, VR_JUMPS of vehicle.s
    lsr w11, w22, #1
    str w11, [x12, #20]
    tst w22, #1
    csel x12, x12, xzr, ne
    ADR x9, _ui_ride
    str x12, [x9]
    ADR x0, eye                     ; the player looks along z
    FSET s2, 0x3f9c61aa             ; 70 degrees
    CKCALL _loc_camera
    ADR x9, _view_pl
    MOV32 w10, 0x3fcf5c29
    str w10, [x9, #PL_EYE]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    ADR x9, len
    ldr x7, [x9]
    MOV32 w10, 50000000
    add x7, x7, x10
    str x7, [x9]
    bl _gui_begin
    CKCALL _ui_hud
    bl _gui_end
    mov x27, x19
    mov x22, x20
    mov w20, w0
    ADR x19, verts
    mov w28, #0
.macro HAS bit, name
    CSTR x0, "gui/sprites/hud/\name"
    bl has
    orr w28, w28, w0, lsl #\bit
.endm
    HAS 0, experience_bar_background
    HAS 1, locator_bar_background
    HAS 2, jump_bar_background
    HAS 3, hotbar
    HAS 4, heart/full
    PUT32 w28
    mov x19, x27
    mov w21, w20
    mov x20, x22
    cbz w26, next
    bl _gui_upload
    ADR x0, fpar
    ADR x9, verts
    str x9, [x0, #FP_HUD]
    str w21, [x0, #FP_HUDQUADS]
    MOV32 w9, 0x3f800000
    str w9, [x0, #FP_DAY]
    MOV32 w9, 0x3ecccccd
    stp w9, w9, [x0, #FP_FOG]
    str w9, [x0, #FP_FOG+8]
    stp w9, w9, [x0, #FP_SKYTOP]
    str w9, [x0, #FP_SKYTOP+8]
    bl _gfx_frame
    CSTR x0, "build/t_locator/hud.bmp"
    bl _gfx_capture
    b next
