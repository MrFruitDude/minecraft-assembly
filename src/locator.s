; The locator bar: a dot over the hotbar for every place the server tracks, within 60 degrees of the view, with an
; arrow when it is above or below the screen. After Horizon's locator_bar.rs and game/interface/locator_bar.rs.
;
; Only a server tells of such places (packet 142), so in a world of one's own there is no bar, as in Horizon.
;
; For remote.s, all on the main thread:
;   _loc_on_waypoint(ctx, const u64 fields[], id)   the packet, decoded by play.s
;   _loc_clear()      a new connection, configuration again, leaving. Not when the player changes worlds or lives again
;   _loc_tick()       once a tick on a server
; For the frame:
;   _loc_camera(const f64 eye[3], s2 field of view in radians)   after _view_camera; the angles come from _view_pl
;   _loc_hud(w0 what)  behind _ui_loc of screens.s: 0 -> w0 1 there are places, | 2 experience changed a moment ago;
;                      1 the bar itself; 2 the dots and arrows
;   _loc_reload()      other resource packs: styles and pictures are read again when they are next drawn
; For tests: _loc_list, _loc_table, _loc_seen, _loc_paint, _loc_brightness, _loc_key.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAXWP, 4096                    ; MOST_WAYPOINTS
.set MAXST, MAXWP+2                 ; styles by name
.set MAXSI, 512                     ; pictures
.set MAXFRAMES, 65536
.set SLOTS, 16384                   ; of the table by UUID

; WP: a place
.set WP_HI, 0                       ; UUID, or the hash and length of its name
.set WP_LO, 8
.set WP_NAME, 16                    ; its name, from malloc, or 0: it has a UUID
.set WP_COLOR, 24                   ; u32 ARGB
.set WP_TYPE, 28                    ; u32 0 nowhere, 1 block, 2 chunk, 3 direction
.set WP_AT, 32                      ; i32[3], i32[2] or f32 radians
.set WP_STYLE, 44                   ; u32 index of ST
.set WP_STAMP, 48                   ; u32 frame in which the entity with this UUID was seen
.set WP_BLOCK, 52                   ; i32[3] where it stood
.set WP_EYES, 64                    ; f64[3]
.set WP_SIZE, 96

; ST: a waypoint style, read when it is first drawn
.set ST_ID, 0                       ; cstr with its namespace, from malloc
.set ST_HASH, 8
.set ST_REFS, 16                    ; u32 places that use it
.set ST_READ, 20                    ; u32
.set ST_NEAR, 24                    ; i32
.set ST_FAR, 28
.set ST_N, 32                       ; u32 pictures, 0: the missing style
.set ST_PICS, 40                    ; u16[] from malloc
.set ST_SIZE, 48

; SI: a picture in the GUI's atlas
.set SI_KEY, 0                      ; cstr from malloc
.set SI_SR, 8                       ; SR of gui.s: u16 x, y, w, h first
.set SI_FW, 40                      ; u32 one frame
.set SI_FH, 44
.set SI_COLS, 48
.set SI_NFR, 52                     ; u32 frames in turn, 0 = it stands still
.set SI_FRAMES, 56                  ; {u64 which, u64 when it ends}[], from malloc
.set SI_SIZE, 64
.set SR_W, 4

; LV: what a frame looks like. Locals of the list follow it
.set LV_W, 0                        ; i32 size of the GUI
.set LV_H, 4
.set LV_HI, 8                       ; UUID of who is looked through
.set LV_LO, 16
.set LV_EPOS, 24                    ; f64[3] where that one stands
.set LV_CPOS, 48                    ; f64[3] camera
.set LV_YAW, 72                     ; f32 degrees
.set LV_PITCH, 76
.set LV_FOV, 80
.set LV_STAMP, 84                   ; u32
.set LV_SIZE, 96

; LD: one thing to draw
.set LD_PIC, 0                      ; u32 index of SI
.set LD_X, 4
.set LD_Y, 8
.set LD_W, 12
.set LD_H, 16
.set LD_COLOR, 20
.set LD_SIZE, 24

.set UI_FLAGS, 64                   ; screens.s
.set UI_PART, 144
.set GU_W, 32                       ; gui.s
.set AT_SIZE, 2048
.set HS_UUID, 160                   ; entmodel.s

.comm _ui_loc,8,3
.zerofill __DATA,__bss,wps,MAXWP*WP_SIZE,4
.zerofill __DATA,__bss,sts,MAXST*ST_SIZE,4
.zerofill __DATA,__bss,sis,MAXSI*SI_SIZE,4
.zerofill __DATA,__bss,slots,SLOTS*2,4
.zerofill __DATA,__bss,keys,MAXWP*16,4      ; {u64 distance, u64 WP*}
.zerofill __DATA,__bss,lds,2*MAXWP*LD_SIZE,4
.zerofill __DATA,__bss,cam,40,3             ; f64[3], f32 field of view, u32 there is one
.globl _loc_n, _loc_ticks
.zerofill __DATA,__common,_loc_n,4,2
.zerofill __DATA,__common,_loc_ticks,8,3
.zerofill __DATA,__bss,n_st,4,2
.zerofill __DATA,__bss,n_si,4,2
.zerofill __DATA,__bss,stale,4,2
.zerofill __DATA,__bss,dirty,4,2            ; the table by UUID no longer fits
.zerofill __DATA,__bss,stamp,4,2
.zerofill __DATA,__bss,xp_last,4,2          ; f32
.zerofill __DATA,__bss,xp_seen,4,2
.zerofill __DATA,__bss,xp_start,8,3

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro FSB s, w, bits
    MOV32 \w, \bits
    fmov \s, \w
.endm
.macro PUSHX
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POPX
    ldp x29, x30, [sp], #16
    ret
.endm
; where the UUID a, b belongs in the table. Clobbers x16, x17
.macro SLOT w, a, b
    MOV64 x16, 0x9e3779b97f4a7c15
    eor x17, \a, \b, ror #29
    mul x17, x17, x16
    lsr x17, x17, #50
    mov \w, w17
.endm
.set RAD, 0x3c8efa35                ; pi / 180
.set DEG, 0x42652ee0                ; 180 / pi
.text
.p2align 2

; ---------------------------------------------------------------- the packet

; fields of "v{||}B{S|U}I?(bbb)v{|vvv|vv|f}"
.set F_OP, 0
.set F_ISID, 8
.set F_NAME, 16
.set F_UUID, 32
.set F_STYLE, 48
.set F_COLORED, 64
.set F_RGB, 72
.set F_TYPE, 96
.set F_BLOCK, 104
.set F_CHUNK, 128
.set F_ANGLE, 144

FN _loc_on_waypoint
    ENTER
    mov x19, x1
    ; who: x21, x22 the UUID or the hash and length of the name x23
    mov x23, #0
    ldp x21, x22, [x19, #F_UUID]
    ldr x9, [x19, #F_ISID]
    cbnz x9, 1f
    ldp x23, x22, [x19, #F_NAME]
    mov x0, x23
    mov x1, x22
    bl _rt_hash64
    mov x21, x0
1:  ADR x25, wps
    LDV w24, _loc_n
    ldr x28, [x19, #F_ISID]
    mov w20, #0
2:  cmp w20, w24
    b.hs 4f                         ; not there
    ldp x9, x10, [x25, #WP_HI]
    cmp x9, x21
    ccmp x10, x22, #0, eq
    b.ne 3f
    ldr x0, [x25, #WP_NAME]
    cmp x0, #0
    cset w9, eq
    cmp w9, w28
    b.ne 3f
    cbz x0, 5f
    mov x1, x23
    mov x2, x22
    bl _memcmp
    cbz w0, 5f
3:  add x25, x25, #WP_SIZE
    add w20, w20, #1
    b 2b
4:  ldr w9, [x19, #F_OP]
    cbnz w9, 9f
    cmp w24, #MAXWP
    b.hs 9f
    movi v0.2d, #0
.irp o, 0, 32, 64
    stp q0, q0, [x25, #\o]
.endr
    stp x21, x22, [x25, #WP_HI]
    cbnz w28, 41f
    add x0, x22, #1
    bl _malloc
    cbz x0, 9f
    str x0, [x25, #WP_NAME]
    mov x1, x23
    mov x2, x22
    bl _memcpy
41: add w24, w24, #1
    STV w24, _loc_n
    mov w9, #1
    STV w9, dirty
    b 6f
5:  ldr w9, [x19, #F_OP]
    cbz w9, 51f
    cmp w9, #1
    b.eq 8f
    ; update: only the same kind of place moves
    ldr w9, [x25, #WP_TYPE]
    ldr w10, [x19, #F_TYPE]
    cbz w9, 9f
    cmp w9, w10
    b.ne 9f
    bl target
    b 9f
51: ldr w0, [x25, #WP_STYLE]
    bl style_drop
    ; track
6:  ldp x0, x1, [x19, #F_STYLE]
    bl style_ref
    str w0, [x25, #WP_STYLE]
    ldr x9, [x19, #F_COLORED]
    cbz x9, 7f
    ldp x9, x10, [x19, #F_RGB]
    ldr x11, [x19, #F_RGB+16]
    mov w0, #0xff000000
    bfi w0, w9, #16, #8
    bfi w0, w10, #8, #8
    bfi w0, w11, #0, #8
    b 72f
7:  cbz w28, 71f
    eor x9, x21, x22                ; UUID.hashCode
    lsr x10, x9, #32
    eor w0, w9, w10
    b 73f
71: mov x0, x23
    mov x1, x22
    bl string_hash
73: orr w0, w0, #0xff000000
    FSB s0, w9, 0x3f666666          ; 0.9
    bl _loc_brightness
72: str w0, [x25, #WP_COLOR]
    bl target
    b 9f
    ; untrack: the others keep their order
8:  ldr w0, [x25, #WP_STYLE]
    bl style_drop
    ldr x0, [x25, #WP_NAME]
    bl _free
    sub w24, w24, #1
    STV w24, _loc_n
    mov w9, #1
    STV w9, dirty
    sub w9, w24, w20
    mov w10, #WP_SIZE
    umull x2, w9, w10
    mov x0, x25
    add x1, x25, #WP_SIZE
    bl _memmove
9:  LEAVE

; target(x19 fields, x25 WP*): where it is. Leaf
target:
    ldr w9, [x19, #F_TYPE]
    str w9, [x25, #WP_TYPE]
    ldr w10, [x19, #F_BLOCK]
    ldr w11, [x19, #F_BLOCK+8]
    ldr w12, [x19, #F_BLOCK+16]
    cmp w9, #1
    b.eq 1f
    ldr w10, [x19, #F_CHUNK]
    ldr w11, [x19, #F_CHUNK+8]
    cmp w9, #2
    b.eq 1f
    ldr w10, [x19, #F_ANGLE]
1:  stp w10, w11, [x25, #WP_AT]
    str w12, [x25, #WP_AT+8]
    ret

; _loc_clear(): no places
FN _loc_clear
    ENTER
    ADR x19, wps
    LDV w20, _loc_n
    cbz w20, 2f
1:  ldr x0, [x19, #WP_NAME]
    bl _free
    ldr w0, [x19, #WP_STYLE]
    bl style_drop
    add x19, x19, #WP_SIZE
    subs w20, w20, #1
    b.ne 1b
    STV wzr, _loc_n
    mov w9, #1
    STV w9, dirty
2:  LEAVE

; string_hash(x0 UTF-8, x1 length) -> w0 String.hashCode, over UTF-16. Leaf
string_hash:
    add x1, x0, x1
    mov w9, #0
    mov w15, #31
1:  cmp x0, x1
    b.hs 9f
    ldrb w10, [x0], #1
    cmp w10, #0x80
    b.lo 5f
    mov w11, #1                     ; bytes that follow
    and w12, w10, #0x1f
    cmp w10, #0xe0
    b.lo 2f
    mov w11, #2
    and w12, w10, #0xf
    cmp w10, #0xf0
    b.lo 2f
    mov w11, #3
    and w12, w10, #0x7
2:  mov w10, w12
3:  cmp x0, x1
    b.hs 4f
    ldrb w13, [x0], #1
    bfi w13, w10, #6, #26
    mov w10, w13
    subs w11, w11, #1
    b.ne 3b
4:  lsr w12, w10, #16
    cbz w12, 5f
    sub w10, w10, #0x10, lsl #12    ; two units
    lsr w12, w10, #10
    add w12, w12, #0xd, lsl #12
    add w12, w12, #0x800
    madd w9, w9, w15, w12
    and w10, w10, #0x3ff
    add w10, w10, #0xd, lsl #12
    add w10, w10, #0xc00
5:  madd w9, w9, w15, w10
    b 1b
9:  mov w0, w9
    ret

; w = (s * 255).round(), with s31 = 255
.macro ROUND8 w, s
    fmul \s, \s, s31
    fcvtas \w, \s
.endm
; _loc_brightness(w0 ARGB, s0 brightness) -> w0: ARGB.setBrightness. Leaf
FN _loc_brightness
    ubfx w1, w0, #16, #8
    ubfx w2, w0, #8, #8
    and w3, w0, #0xff
    and w4, w0, #0xff000000
    cmp w1, w2
    csel w5, w1, w2, gt
    csel w6, w1, w2, lt
    cmp w5, w3
    csel w5, w5, w3, gt             ; most
    cmp w6, w3
    csel w6, w6, w3, lt             ; least
    FSB s31, w9, 0x437f0000         ; 255
    fmov s30, #1.0
    sub w7, w5, w6
    cbnz w7, 1f
    ROUND8 w9, s0                   ; grey
    orr w0, w4, w9
    orr w0, w0, w9, lsl #8
    orr w0, w0, w9, lsl #16
    ret
1:  scvtf s1, w7                    ; range
    scvtf s2, w5
    fdiv s2, s1, s2                 ; saturation
    sub w9, w5, w1
    scvtf s3, w9
    fdiv s3, s3, s1                 ; cr
    sub w9, w5, w2
    scvtf s4, w9
    fdiv s4, s4, s1
    sub w9, w5, w3
    scvtf s5, w9
    fdiv s5, s5, s1
    fmov s6, #2.0
    cmp w1, w5
    b.ne 2f
    fsub s6, s5, s4
    b 4f
2:  cmp w2, w5
    b.ne 3f
    fadd s6, s6, s3
    fsub s6, s6, s5
    b 4f
3:  fmov s6, #4.0
    fadd s6, s6, s4
    fsub s6, s6, s3
4:  fmov s7, #6.0
    fdiv s6, s6, s7                 ; hue
    fcmp s6, #0.0
    b.pl 5f
    fadd s6, s6, s30
5:  frintm s16, s6
    fsub s6, s6, s16
    fmul s6, s6, s7                 ; segment
    frintm s16, s6
    fsub s16, s6, s16               ; how far into it
    fsub s17, s30, s2
    fmul s17, s0, s17               ; primary
    fmul s18, s2, s16
    fsub s18, s30, s18
    fmul s18, s0, s18               ; secondary
    fsub s19, s30, s16
    fmul s19, s2, s19
    fsub s19, s30, s19
    fmul s19, s0, s19               ; tertiary
    ROUND8 w10, s0
    ROUND8 w11, s17
    ROUND8 w12, s18
    ROUND8 w13, s19
    fcvtzs w9, s6
    cmp w9, #5
    b.hi 9f
    mov w1, w10                     ; 5
    mov w2, w11
    mov w3, w12
    b.eq 8f
    mov w2, w13                     ; 0
    mov w3, w11
    cbz w9, 8f
    mov w1, w12
    mov w2, w10
    cmp w9, #2
    b.lo 8f
    mov w1, w11
    mov w3, w13
    b.eq 8f
    mov w3, w10
    mov w2, w12
    cmp w9, #4
    b.lo 8f
    mov w1, w13
    mov w2, w11
8:  bfi w4, w1, #16, #8
    bfi w4, w2, #8, #8
    bfi w4, w3, #0, #8
    mov w0, w4
9:  ret

; ---------------------------------------------------------------- styles

; style_drop(w0 index): one place less uses it. Leaf
style_drop:
    ADR x9, sts
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w10, [x9, #ST_REFS]
    sub w10, w10, #1
    str w10, [x9, #ST_REFS]
    ret

; style_ref(x0 name, x1 length) -> w0 index: the style of that name, used once more
style_ref:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #12
    bl _malloc
    mov x21, x0
    strb wzr, [x21]
    mov x0, x19
    mov w1, #':'
    mov x2, x20
    bl _memchr
    cbz x0, 1f
    cmp x0, x19
    b.ne 2f
    add x19, x19, #1                ; ":name"
    sub x20, x20, #1
1:  mov x0, x21
    CSTR x1, "minecraft:"
    mov x2, #11
    bl _memcpy
2:  mov x0, x21
    bl _strlen
    add x22, x21, x0
    mov x0, x22
    mov x1, x19
    mov x2, x20
    bl _memcpy
    strb wzr, [x22, x20]
    add x1, x22, x20
    sub x1, x1, x21
    mov x0, x21
    bl _rt_hash64
    mov x23, x0
    ADR x24, sts
    LDV w25, n_st
    mov w26, #0
    mov w27, #-1                    ; one that nobody uses
3:  cmp w26, w25
    b.hs 5f
    ldr x9, [x24, #ST_HASH]
    cmp x9, x23
    b.ne 4f
    ldr x0, [x24, #ST_ID]
    mov x1, x21
    bl _strcmp
    cbnz w0, 4f
    mov x0, x21
    bl _free
    b 8f
4:  ldr w9, [x24, #ST_REFS]
    cmp w9, #0
    csel w27, w26, w27, eq
    add x24, x24, #ST_SIZE
    add w26, w26, #1
    b 3b
5:  mov w9, #MAXST
    cmp w25, w9
    b.lo 6f
    mov w26, w27                    ; full: takes the place of one
    ADR x24, sts
    mov w9, #ST_SIZE
    umaddl x24, w26, w9, x24
    ldr x0, [x24, #ST_ID]
    bl _free
    ldr x0, [x24, #ST_PICS]
    bl _free
    b 7f
6:  add w25, w25, #1
    STV w25, n_st
7:  stp x21, x23, [x24, #ST_ID]
    stp xzr, xzr, [x24, #ST_REFS]
    stp xzr, xzr, [x24, #ST_N]
8:  ldr w9, [x24, #ST_REFS]
    add w9, w9, #1
    str w9, [x24, #ST_REFS]
    mov w0, w26
    LEAVE

; count(x0 text, x1 length, x2 path, w3 when it is not there, w4 1 = null counts as not there) -> x0 the whole number
; there, or -1
count:
    ENTER 48
    mov w19, w3
    mov w20, w4
    add x3, sp, #0
    bl _json_find
    tbnz w0, #31, 9f
    cbz w0, 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'z'
    ccmp w20, #1, #0, eq
    b.eq 8f
    add x0, sp, #0
    add x1, sp, #32
    bl _json_u64
    cbz w0, 9f
    ldr x0, [sp, #32]
    tbz x0, #63, 7f
9:  mov x0, #-1
    b 7f
8:  sxtw x0, w19
7:  LEAVE

; safe(x0 cstr) -> w0 1: leads to no other folder
safe:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, ".."
    bl _strstr
    cmp x0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; style_read(x0 ST*): WaypointStyle::parse. What is not there or not right becomes the missing style
.set SX_ARG, 0                      ; for printf
.set SX_JV, 32
.set SX_LEN, 64
.set SX_PATH, 80
.set SX_ID, SX_PATH+512
.set SX_KEY, SX_ID+512
.set SX_SIZE, SX_KEY+640
style_read:
    ENTER SX_SIZE
    mov x19, x0
    mov w9, #1
    str w9, [x19, #ST_READ]
    str wzr, [x19, #ST_N]
    mov x9, #1
    lsl x9, x9, #32
    str x9, [x19, #ST_NEAR]         ; 0 and 1
    mov x20, #0
    mov x26, #0                     ; the pictures' numbers
    ldr x21, [x19, #ST_ID]
    mov x0, x21
    bl safe
    cbz w0, 9f
    mov x0, x21
    mov w1, #':'
    bl _strchr
    sub x9, x0, x21
    add x10, x0, #1
    stp x9, x21, [sp, #SX_ARG]
    str x10, [sp, #SX_ARG+16]
    add x0, sp, #SX_PATH
    mov x1, #512
    CSTR x2, "assets/%.*s/waypoint_style/%s.json"
    bl _snprintf
    cmp w0, #512
    b.ge 9f
    add x0, sp, #SX_PATH
    add x1, sp, #SX_LEN
    bl _assets_read
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp, #SX_LEN]
    mov x1, x21
    bl _json_valid
    cbz w0, 9f
    mov x0, x20
    mov x1, x21
    CSTR x2, "near_distance"
    mov w3, #128
    mov w4, #0
    bl count
    mov x22, x0
    mov x0, x20
    mov x1, x21
    CSTR x2, "far_distance"
    mov w3, #332
    mov w4, #0
    bl count
    mov x23, x0
    MOV32 w9, 60000000
    cmp x22, #0
    b.le 9f
    cmp x23, x9
    b.gt 9f
    cmp x22, x23
    b.ge 9f
    mov x0, x20
    mov x1, x21
    CSTR x2, "sprites"
    add x3, sp, #SX_JV
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr w9, [sp, #SX_JV+JV_TYPE]
    cmp w9, #'a'
    b.ne 9f
    mov w24, #0
1:  str x24, [sp, #SX_ARG]
    add x0, sp, #SX_PATH
    mov x1, #512
    CSTR x2, "sprites|%d"
    bl _snprintf
    mov x0, x20
    mov x1, x21
    add x2, sp, #SX_PATH
    add x3, sp, #SX_JV
    bl _json_find
    cmp w0, #1
    b.ne 5f
    add x0, sp, #SX_JV
    add x1, sp, #SX_ID
    mov x2, #512
    bl _json_str
    cmp x0, #0
    b.le 9f
    add x0, sp, #SX_ID
    mov w1, #':'
    bl _strchr
    CSTR x9, "minecraft"
    mov x10, #9
    add x11, sp, #SX_ID
    cbz x0, 2f
    mov x9, x11
    sub x10, x0, x9
    cbz x10, 9f
    add x11, x0, #1
    ldrb w12, [x11]
    cbz w12, 9f
2:  stp x10, x9, [sp, #SX_ARG]
    str x11, [sp, #SX_ARG+16]
    add x0, sp, #SX_KEY
    mov x1, #640
    CSTR x2, "%.*s:hud/locator_bar_dot/%s"
    bl _snprintf
    add w9, w24, #1                 ; room for one more
    mov x0, x26
    lsl x1, x9, #1
    bl _realloc
    mov x26, x0
    add x0, sp, #SX_KEY
    bl picture
    strh w0, [x26, w24, uxtw #1]
    add w24, w24, #1
    cmp w24, #1024
    b.lo 1b
5:  cbz w24, 9f
    stp w22, w23, [x19, #ST_NEAR]
    str w24, [x19, #ST_N]
    str x26, [x19, #ST_PICS]
    mov x26, #0
9:  mov x0, x26
    bl _free
    mov x0, x20
    bl _free
    LEAVE

; style_pic(w0 style, s0 distance) -> w0 the picture for it. WaypointStyle.sprite
style_pic:
    ENTER
    fmov s8, s0
    ADR x19, sts
    mov w9, #ST_SIZE
    umaddl x19, w0, w9, x19
    ldr w9, [x19, #ST_READ]
    cbnz w9, 1f
    mov x0, x19
    bl style_read
1:  bl first
    ldr w10, [x19, #ST_N]
    mov w0, #0
    cbz w10, 9f
    ldp w11, w12, [x19, #ST_NEAR]
    scvtf s1, w11
    scvtf s2, w12
    mov w9, #0
    fcmp s8, s1
    b.mi 5f
    sub w13, w10, #1
    fcmp s8, s2
    csel w9, w13, wzr, ge
    b.ge 5f
    cmp w10, #1
    b.eq 5f
    sub w13, w12, w11
    scvtf s2, w13
    fsub s1, s8, s1
    fdiv s1, s1, s2                 ; Mth.lerpInt(t, 1, n - 1)
    scvtf s2, w10
    fmov s3, #2.0
    fsub s2, s2, s3
    fmul s1, s1, s2
    fcvtms w9, s1
    add w9, w9, #1
5:  ldr x10, [x19, #ST_PICS]
    ldrh w0, [x10, w9, uxtw #1]
9:  LEAVE

; ---------------------------------------------------------------- pictures

; picture(x0 cstr "namespace:path") -> w0 its number. 0 is the pink and black one of what is missing
picture:
    ENTER
    mov x19, x0
    bl first
    LDV w20, n_si
    ADR x21, sis
    mov w22, #0
1:  ldr x0, [x21, #SI_KEY]
    cbz x0, 2f
    mov x1, x19
    bl _strcmp
    cbz w0, 8f
2:  add x21, x21, #SI_SIZE
    add w22, w22, #1
    cmp w22, w20
    b.lo 1b
    cmp w20, #MAXSI
    csel w22, w22, wzr, lo
    b.hs 7f
    mov x0, x19
    bl _strdup
    str x0, [x21, #SI_KEY]
    add w20, w20, #1
    mov x0, x21
    bl picture_read
7:  STV w20, n_si
8:  mov w0, w22
    LEAVE

; first(): the picture 0, MissingTextureAtlasSprite, 16 by 16
first:
    LDV w9, n_si
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    STV w9, n_si
    ADR x19, sis
    mov w9, #16
    stp w9, w9, [x19, #SI_FW]
    mov w9, #1
    stp w9, wzr, [x19, #SI_COLS]
    mov w0, #16
    mov w1, #16
    add x2, x19, #SI_SR
    bl _gui_blank
    cbz x0, 9f
    MOV32 w9, 0xfff800f8
    mov w10, #0xff000000
    mov w11, #0
1:  mov w12, #0
2:  eor w13, w11, w12
    tst w13, #8
    csel w13, w9, w10, ne
    str w13, [x0, w12, uxtw #2]
    add w12, w12, #1
    cmp w12, #16
    b.lo 2b
    add x0, x0, #AT_SIZE*4
    add w11, w11, #1
    cmp w11, #16
    b.lo 1b
    add x0, x19, #SI_SR
    bl _gui_touch
9:  LEAVE

; picture_read(x0 SI* with its key): the whole picture goes into the atlas, with every frame. gui.s keeps only a square
; of an animated one. SpriteFrames::load
.set PX_ARG, 0
.set PX_LEN, 32
.set PX_W, 40
.set PX_H, 44
.set PX_JV, 48
.set PX_PATH, 80
.set PX_SIZE, PX_PATH+1024
picture_read:
    ENTER PX_SIZE
    mov x19, x0
    mov x28, #0                     ; the text about its animation
    mov x27, #0                     ; the frames
    mov w9, #1
    stp w9, wzr, [x19, #SI_COLS]
    ldr x21, [x19, #SI_KEY]
    mov x0, x21
    bl safe
    cbz w0, 8f
    mov x0, x21
    mov w1, #':'
    bl _strchr
    sub x9, x0, x21
    add x10, x0, #1
    stp x9, x21, [sp, #PX_ARG]
    str x10, [sp, #PX_ARG+16]
    add x0, sp, #PX_PATH
    mov x1, #1000
    CSTR x2, "assets/%.*s/textures/gui/sprites/%s.png"
    bl _snprintf
    add x0, sp, #PX_PATH
    add x1, sp, #PX_LEN
    bl _assets_read
    cbz x0, 8f
    mov x22, x0
    ldr x1, [sp, #PX_LEN]
    add x2, sp, #PX_W
    add x3, sp, #PX_H
    bl _png_decode
    mov x23, x0
    mov x0, x22
    bl _free
    cbz x23, 8f
    ldp w24, w25, [sp, #PX_W]
    stp w24, w25, [x19, #SI_FW]
    mov w0, w24
    mov w1, w25
    add x2, x19, #SI_SR
    bl _gui_blank
    cbz x0, 2f                      ; no room: it is not drawn
    mov x20, x0
    mov x22, x23
    mov w26, w25
1:  mov x0, x20
    mov x1, x22
    lsl w2, w24, #2
    bl _memcpy
    add x20, x20, #AT_SIZE*4
    add x22, x22, w24, uxtw #2
    subs w26, w26, #1
    b.ne 1b
    add x0, x19, #SI_SR
    bl _gui_touch
2:  mov x0, x23
    bl _free
    add x0, sp, #PX_PATH
    CSTR x1, ".mcmeta"
    mov x2, #1024
    bl _strlcat
    add x0, sp, #PX_PATH
    add x1, sp, #PX_LEN
    bl _assets_read
    cbz x0, 9f
    mov x28, x0
    ldr x26, [sp, #PX_LEN]
    mov x1, x26
    CSTR x2, "animation"
    add x3, sp, #PX_JV
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr w9, [sp, #PX_JV+JV_TYPE]
    cmp w9, #'o'
    b.ne 9f
.macro NUM path, default
    mov x0, x28
    mov x1, x26
    CSTR x2, "\path"
    mov w3, #\default
    mov w4, #1
    bl count
.endm
    NUM "animation|width", 0
    mov x20, x0
    tbnz x0, #63, 9f
    NUM "animation|height", 0
    mov x21, x0
    tbnz x0, #63, 9f
    NUM "animation|frametime", 1
    mov x22, x0
    cmp x0, #0
    b.le 9f
    ; AnimationMetadata::frame_size: both, the one that is named, or a square
    orr x9, x20, x21
    cmp w24, w25
    csel w10, w24, w25, lt
    cmp x9, #0
    csel x20, x10, x20, eq
    csel x21, x10, x21, eq
    cmp x20, #0
    csel x20, x24, x20, eq
    cmp x21, #0
    csel x21, x25, x21, eq
    udiv x9, x24, x20
    msub x10, x9, x20, x24
    cbnz x10, 9f
    udiv x11, x25, x21
    msub x10, x11, x21, x25
    cbnz x10, 9f
    mul x23, x9, x11                ; frames in the picture
    str w9, [sp, #PX_W]             ; a row of them
    mov x24, #0                     ; frames in turn
    mov x25, #0                     ; ticks so far
    mov x0, x28
    mov x1, x26
    CSTR x2, "animation|frames"
    add x3, sp, #PX_JV
    bl _json_find
    cbz w0, 4f
    ldr w9, [sp, #PX_JV+JV_TYPE]
    cmp w9, #'z'
    b.eq 4f
    cmp w9, #'a'
    b.ne 9f
    str wzr, [sp, #PX_H]            ; which one
    ; the frames it names
3:  ldr w9, [sp, #PX_H]
    str x9, [sp, #PX_ARG]
    CSTR x2, "animation|frames|%d"
    bl 7f
    cmp w0, #1
    b.ne 5f
    ldr w9, [sp, #PX_JV+JV_TYPE]
    cmp w9, #'o'
    b.eq 31f
    mov x0, x28
    mov x1, x26
    add x2, sp, #PX_PATH
    mov w3, #-1
    mov w4, #0
    bl count
    mov x20, x0
    mov x21, x22
    b 32f
31: CSTR x2, "animation|frames|%d|time"
    bl 6f
    mov x0, x28
    mov x1, x26
    add x2, sp, #PX_PATH
    mov w3, w22
    mov w4, #1
    bl count
    mov x21, x0
    cmp x0, #0
    b.le 9f
    CSTR x2, "animation|frames|%d|index"
    bl 6f
    mov x0, x28
    mov x1, x26
    add x2, sp, #PX_PATH
    mov w3, #-1
    mov w4, #0
    bl count
    mov x20, x0
32: tbnz x20, #63, 9f               ; nothing of it is right then
    cmp x20, x23
    b.hs 33f                        ; not in the picture
    bl 65f
33: ldr w9, [sp, #PX_H]
    add w9, w9, #1
    str w9, [sp, #PX_H]
    cmp w9, #4096
    b.lo 3b
    b 5f
    ; or all, one after the other
4:  cmp x23, #MAXFRAMES>>12, lsl #12
    b.hi 9f
    mov x20, #0
    mov x21, x22
41: bl 65f
    add x20, x20, #1
    cmp x20, x23
    b.lo 41b
5:  cmp w24, #2
    b.lo 9f                         ; one frame: the whole picture stands still
    NUM "animation|width", 0
    mov x20, x0
    NUM "animation|height", 0
    mov x21, x0
    ldp w10, w11, [x19, #SI_FW]
    orr x9, x20, x21
    cmp w10, w11
    csel w12, w10, w11, lt
    cmp x9, #0
    csel x20, x12, x20, eq
    csel x21, x12, x21, eq
    cmp x20, #0
    csel x20, x10, x20, eq
    cmp x21, #0
    csel x21, x11, x21, eq
    stp w20, w21, [x19, #SI_FW]
    ldr w9, [sp, #PX_W]
    stp w9, w24, [x19, #SI_COLS]
    str x27, [x19, #SI_FRAMES]
    mov x27, #0
    b 9f
8:  ADR x9, sis                     ; not there: as the missing one
    ldr x10, [x9, #SI_SR]
    str x10, [x19, #SI_SR]
    ldr x10, [x9, #SI_FW]
    str x10, [x19, #SI_FW]
9:  mov x0, x27
    bl _free
    mov x0, x28
    bl _free
    LEAVE
; the path x2 with the number of the frame
6:  ldr w9, [sp, #PX_H]
    str x9, [sp, #PX_ARG]
    mov x20, x30
    add x0, sp, #PX_PATH
    mov x1, #1000
    bl _snprintf
    mov x30, x20
    ret
; the same, and what is there
7:  mov x20, x30
    add x0, sp, #PX_PATH
    mov x1, #1000
    bl _snprintf
    mov x0, x28
    mov x1, x26
    add x2, sp, #PX_PATH
    add x3, sp, #PX_JV
    bl _json_find
    mov x30, x20
    ret
; frame x20 for x21 ticks, one more in x27
65: str x30, [sp, #PX_LEN]
    add x1, x24, #1
    lsl x1, x1, #4
    mov x0, x27
    bl _realloc
    mov x27, x0
    add x25, x25, x21
    add x9, x27, x24, lsl #4
    stp x20, x25, [x9]
    add x24, x24, #1
    ldr x30, [sp, #PX_LEN]
    ret

; _loc_key(w0 picture) -> x0 its name, 0 for that of what is missing
FN _loc_key
    ADR x9, sis
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ldr x0, [x9]
    ret

; _loc_reload(): other resource packs. What was read is void, and so may be its places in the atlas
FN _loc_reload
    mov w9, #1
    STV w9, stale
    ret

; forget(): the work of _loc_reload, at the next frame
forget:
    ENTER
    STV wzr, stale
    ADR x19, sts
    LDV w20, n_st
    cbz w20, 2f
1:  ldr x0, [x19, #ST_PICS]
    bl _free
    str xzr, [x19, #ST_PICS]
    str wzr, [x19, #ST_READ]
    add x19, x19, #ST_SIZE
    subs w20, w20, #1
    b.ne 1b
2:  ADR x19, sis
    LDV w20, n_si
    STV wzr, n_si
    cbz w20, 9f
3:  ldr x0, [x19, #SI_KEY]
    bl _free
    ldr x0, [x19, #SI_FRAMES]
    bl _free
    movi v0.2d, #0
    stp q0, q0, [x19]
    stp q0, q0, [x19, #32]
    add x19, x19, #SI_SIZE
    subs w20, w20, #1
    b.ne 3b
9:  LEAVE

; ---------------------------------------------------------------- where the dots are

; _loc_table(): the places with a UUID, by it
FN _loc_table
    PUSHX
    STV wzr, dirty
    ADR x0, slots
    mov x1, #SLOTS*2
    bl _bzero
    ADR x9, slots
    ADR x10, wps
    LDV w11, _loc_n
    mov w12, #0
1:  cmp w12, w11
    b.hs 9f
    add w12, w12, #1
    ldr x13, [x10, #WP_NAME]
    cbnz x13, 3f
    ldp x13, x14, [x10, #WP_HI]
    SLOT w13, x13, x14
2:  ldrh w14, [x9, w13, uxtw #1]
    cbz w14, 4f
    add w13, w13, #1
    and w13, w13, #SLOTS-1
    b 2b
4:  strh w12, [x9, w13, uxtw #1]
3:  add x10, x10, #WP_SIZE
    b 1b
9:  POPX

; _loc_seen(x0 x1 UUID, const i32 block[3], const f64 eyes[3], w4 stamp): an entity in the world of this frame. Leaf
FN _loc_seen
    ADR x9, slots
    ADR x10, wps
    SLOT w13, x0, x1
1:  ldrh w14, [x9, w13, uxtw #1]
    cbz w14, 9f
    sub w14, w14, #1
    mov w15, #WP_SIZE
    umaddl x15, w14, w15, x10
    ldp x11, x12, [x15, #WP_HI]
    cmp x11, x0
    ccmp x12, x1, #0, eq
    b.ne 2f
    ldr w11, [x15, #WP_STAMP]
    cmp w11, w4
    b.eq 9f                         ; the first one counts
    str w4, [x15, #WP_STAMP]
    ldr x11, [x2]
    ldr w12, [x2, #8]
    str x11, [x15, #WP_BLOCK]
    str w12, [x15, #WP_BLOCK+8]
    ldp x11, x12, [x3]
    ldr x13, [x3, #16]
    stp x11, x12, [x15, #WP_EYES]
    str x13, [x15, #WP_EYES+16]
    ret
2:  add w13, w13, #1
    and w13, w13, #SLOTS-1
    b 1b
9:  ret

; farther(a, b): the greater distance first, for mergesort, which keeps the order of equals. Distances are not negative,
; so their bits compare as they do
farther:
    ldr x9, [x0]
    ldr x10, [x1]
    cmp x9, x10
    cset w0, lo
    csinv w0, w0, wzr, ls
    ret

; middle(x25 WP* of a chunk, w9 height) -> d0 d1 d2: ChunkPos.getMiddleBlockPosition, its centre. Leaf
.macro MIDDLE
    ldp w10, w11, [x25, #WP_AT]
    lsl w10, w10, #4
    add w10, w10, #8
    lsl w11, w11, #4
    add w11, w11, #8
    scvtf d0, w10
    scvtf d1, w9
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
.endm
.macro CENTRE
    ldp w10, w11, [x25, #WP_AT]
    ldr w12, [x25, #WP_AT+8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
.endm

; point(x19 LV*, x25 WP* of a block) -> d0 d1 d2: the eyes of its entity while that is within 3 blocks, else the middle
; of the block. Vec3iWaypoint.position. Leaf
point:
    ldr w9, [x25, #WP_STAMP]
    ldr w10, [x19, #LV_STAMP]
    cmp w9, w10
    b.ne 1f
    mov x13, #0
.irp o, 0, 4, 8
    ldrsw x10, [x25, #WP_BLOCK+\o]
    ldrsw x11, [x25, #WP_AT+\o]
    subs x10, x10, x11
    cneg x10, x10, mi
    add x13, x13, x10
.endr
    cmp x13, #3
    b.gt 1f
    ldp d0, d1, [x25, #WP_EYES]
    ldr d2, [x25, #WP_EYES+16]
    ret
1:  CENTRE
    ret

; _loc_list(const LV*, LD *out) -> w0 how many (at most two a place): LocatorBar.extractRenderState
.set LX_P, 0                        ; f64[3]
.set LX_OUT, 24                     ; where the list begins
.set LX_SIZE, 32
FN _loc_list
    ENTER LX_SIZE
    mov x19, x0
    mov x20, x1
    str x1, [sp, #LX_OUT]
    LDV w23, _loc_n
    cbz w23, 9f
    ; how far each is, farthest first
    ADR x25, wps
    ADR x22, keys
    mov w24, w23
1:  ldr w9, [x25, #WP_TYPE]
    cmp w9, #1
    b.eq 11f
    cmp w9, #2
    b.eq 12f
    mov x9, #0x7ff0000000000000
    b 14f
11: CENTRE
    b 13f
12: ldr d0, [x19, #LV_EPOS+8]
    fcvtms w9, d0
    MIDDLE
13: ldp d4, d5, [x19, #LV_EPOS]
    ldr d6, [x19, #LV_EPOS+16]
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov x9, d0
14: stp x9, x25, [x22], #16
    add x25, x25, #WP_SIZE
    subs w24, w24, #1
    b.ne 1b
    cmp w23, #1
    b.eq 2f
    ADR x0, keys
    mov x1, x23
    mov x2, #16
    ADR x3, farther
    bl _mergesort
2:  ; the view: forwards d8 d9 d10, up d11 d12 d13, 1 / tan of half the field of view d14
    FSB s1, w9, RAD
    ldr s0, [x19, #LV_YAW]
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _sin
    fmov d9, d0
    fmov d0, d8
    bl _cos
    fmov d8, d0                     ; cy, sy = d9
    FSB s1, w9, RAD
    ldr s0, [x19, #LV_PITCH]
    fmul s0, s0, s1
    fcvt d10, s0
    fmov d0, d10
    bl _sin
    fmov d11, d0
    fmov d0, d10
    bl _cos
    fmov d12, d0                    ; cp, sp = d11
    FSB s1, w9, RAD
    ldr s0, [x19, #LV_FOV]
    fmov s2, #0.5
    fmul s0, s0, s2
    fmul s0, s0, s1
    fcvt d0, s0
    bl _tan
    fmov d15, d0                    ; of half the field of view
    fmov d1, #1.0
    fdiv d14, d1, d0
    fneg d0, d9
    fmul d1, d0, d12                ; -sy cp
    fneg d2, d11                    ; -sp
    fmul d3, d8, d12                ; cy cp
    fmul d4, d0, d11                ; -sy sp
    fmul d13, d8, d11               ; cy sp
    fmov d8, d1
    fmov d9, d2
    fmov d10, d3
    fmov d11, d4                    ; and d12 = cp
    ; GameRenderer.projectHorizonToScreen
    ldr s0, [x19, #LV_PITCH]
    FSB s1, w9, 0x42b40000          ; 90
    mov w28, #2
    fcmp s0, s1
    b.ge 22f
    fneg s1, s1
    mov w28, #1
    fcmp s0, s1
    b.ls 22f
    FSB s1, w9, RAD
    fmul s0, s0, s1
    fcvt d0, s0
    bl _tan
    fdiv d0, d0, d15
    bl side
    mov w28, w0
22: ldr w9, [x19, #LV_W]
    sub w9, w9, #9
    scvtf s0, w9
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvtps w26, s0                  ; x of a dot straight ahead
    ldr w9, [x19, #LV_H]
    sub w27, w9, #29
    ADR x22, keys

3:  ldp x21, x25, [x22], #16
    ldr x9, [x25, #WP_NAME]
    cbnz x9, 31f
    ldp x9, x10, [x25, #WP_HI]
    ldp x11, x12, [x19, #LV_HI]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 8f                         ; one's own
31: ldr w9, [x25, #WP_TYPE]
    cbnz w9, 32f
    MOV64 x9, 0x7ff8000000000000
    fmov d15, x9
    b 5f
32: cmp w9, #3
    b.ne 33f
    ldr s0, [x25, #WP_AT]
    b 36f
33: cmp w9, #2
    b.eq 34f
    bl point
    b 35f
34: mov w9, #0
    MIDDLE
35: stp d0, d1, [sp, #LX_P]
    str d2, [sp, #LX_P+16]
    ldr d3, [x19, #LV_CPOS]
    ldr d4, [x19, #LV_CPOS+16]
    fsub d1, d4, d2
    fneg d1, d1                     ; x
    fsub d0, d3, d0                 ; z
    bl _proj_atan2
    fcvt s0, d0
36: FSB s1, w9, DEG
    fmul s0, s0, s1
    ldr s1, [x19, #LV_YAW]
    fsub s0, s0, s1
    FSB s1, w9, 0x43b40000          ; 360: Mth.wrapDegrees
    bl _fmodf
    FSB s1, w9, 0x43b40000
    FSB s2, w9, 0x43340000
    fcmp s0, s2
    b.lt 37f
    fsub s0, s0, s1
37: fneg s2, s2
    fcmp s0, s2
    b.pl 38f
    fadd s0, s0, s1
38: fcvt d15, s0
    ; 60 degrees to either side. No direction at all stands in the middle
    MOV64 x9, 0xc04e000000000000
    fmov d1, x9
    fcmp d15, d1
    b.ls 8f
    fneg d1, d1
    fcmp d15, d1
    b.gt 8f
5:  fmov d0, x21
    fcvt s0, d0
    fsqrt s0, s0
    ldr w0, [x25, #WP_STYLE]
    bl style_pic
    MOV64 x9, 0x4065a00000000000    ; 173
    fmov d1, x9
    fmul d0, d15, d1
    fmov d1, #0.5
    fmul d0, d0, d1
    MOV64 x9, 0x404e000000000000    ; 60
    fmov d1, x9
    fdiv d0, d0, d1
    fcvtms w24, d0
    add w24, w24, w26
    stp w0, w24, [x20, #LD_PIC]
    sub w9, w27, #2
    mov w10, #9
    stp w9, w10, [x20, #LD_Y]
    ldr w11, [x25, #WP_COLOR]
    stp w10, w11, [x20, #LD_H]
    add x20, x20, #LD_SIZE
    ; TrackedWaypoint.pitchDirectionToCamera
    ldr w9, [x25, #WP_TYPE]
    cbz w9, 8f
    mov w0, w28
    cmp w9, #1
    b.ne 6f
    ldp d0, d1, [sp, #LX_P]
    ldr d2, [sp, #LX_P+16]
    ldp d3, d4, [x19, #LV_CPOS]
    ldr d5, [x19, #LV_CPOS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d8, d0
    fmul d4, d9, d1
    fadd d3, d3, d4
    fmul d4, d10, d2
    fadd d3, d3, d4                 ; how deep
    fmul d4, d11, d0
    fmul d5, d12, d1
    fadd d4, d4, d5
    fmul d5, d13, d2
    fadd d4, d4, d5
    fmul d4, d4, d14
    fdiv d4, d4, d3                 ; how high on the screen
    fcmp d3, #0.0
    cset w24, mi                    ; behind the eyes
    fmov d16, d4
    fneg d0, d4
    fcsel d0, d0, d4, mi
    bl side
    cbnz w0, 6f
    cbz w24, 8f
    fcmp d16, #0.0
    cset w0, mi
    b.mi 6f
    b.le 8f
    b.vs 8f
    mov w0, #2
6:  cbz w0, 8f
    mov w24, w0
    cmp w24, #1
    CSTR x0, "minecraft:hud/locator_bar_arrow_down"
    CSTR x9, "minecraft:hud/locator_bar_arrow_up"
    csel x0, x0, x9, eq
    bl picture
    ldur w9, [x20, #LD_X-LD_SIZE]
    add w9, w9, #1
    stp w0, w9, [x20, #LD_PIC]
    add w9, w27, #6
    sub w10, w27, #6
    cmp w24, #1
    csel w9, w9, w10, eq
    mov w10, #7
    stp w9, w10, [x20, #LD_Y]
    mov w10, #5
    mov w11, #-1
    stp w10, w11, [x20, #LD_H]
    add x20, x20, #LD_SIZE
8:  subs w23, w23, #1
    b.ne 3b
9:  ldr x9, [sp, #LX_OUT]
    sub x0, x20, x9
    mov w9, #LD_SIZE
    udiv w0, w0, w9
    LEAVE

; side(d0 height on the screen) -> w0 1 below it, 2 above, 0 neither. Leaf: only d1
side:
    mov w0, #0
    fmov d1, #1.0
    fcmp d0, d1
    b.le 1f
    b.vs 1f
    mov w0, #2
    ret
1:  fmov d1, #-1.0
    fcmp d0, d1
    cset w0, mi
    ret

; _loc_paint(const LD*, w1 how many, x2 tick)
FN _loc_paint
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    cbz w20, 9f
1:  ldr w9, [x19, #LD_PIC]
    ADR x22, sis
    add x22, x22, x9, lsl #6
    mov x9, #0
    ldr w10, [x22, #SI_NFR]
    cbz w10, 4f
    ldr x11, [x22, #SI_FRAMES]
    add x12, x11, x10, lsl #4
    ldur x12, [x12, #-8]            ; all of them
    udiv x13, x21, x12
    msub x13, x13, x12, x21
2:  ldp x9, x12, [x11], #16
    cmp x12, x13
    b.ls 2b
4:  ldp w10, w11, [x22, #SI_FW]
    ldr w12, [x22, #SI_COLS]
    udiv w13, w9, w12
    msub w14, w13, w12, w9
    mul w14, w14, w10
    mul w13, w13, w11
    ucvtf s4, w14
    ucvtf s5, w13
    ucvtf s6, w10
    ucvtf s7, w11
    ldp w9, w10, [x19, #LD_X]
    ldp w11, w12, [x19, #LD_W]
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    scvtf s3, w12
    ldr w1, [x19, #LD_COLOR]        ; ARGB
    rev w1, w1
    ror w1, w1, #8                  ; gui.s takes ABGR
    add x0, x22, #SI_SR
    bl _gui_region
    add x19, x19, #LD_SIZE
    subs w20, w20, #1
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- the frame

FN _loc_camera
    ldp d0, d1, [x0]
    ldr d3, [x0, #16]
    ADR x9, cam
    stp d0, d1, [x9]
    str d3, [x9, #16]
    FSB s0, w10, DEG
    fmul s0, s2, s0
    str s0, [x9, #24]
    mov w10, #1
    str w10, [x9, #28]
    ret

; between(x0 const f64 now[3], x1 const f64 before[3], x2 f64 out[3]): as far as the frame is into the tick. Leaf
between:
    ADR x9, _ui
    ldr s3, [x9, #UI_PART]
    fcvt d3, s3
.irp o, 0, 8, 16
    ldr d0, [x0, #\o]
    ldr d1, [x1, #\o]
    fsub d0, d0, d1
    fmul d0, d0, d3
    fadd d0, d1, d0
    str d0, [x2, #\o]
.endr
    ret

; seen(EN*, w1 stamp): fn of _ent_each
seen:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x1, x0, #EN_PREV
    add x0, x0, #EN_POS
    add x2, sp, #48
    bl between
    ldr x0, [sp, #16]
    bl _ent_eye_y
    ldr x0, [sp, #16]
    ldp d1, d2, [x0, #EN_POS]
    ldr d3, [x0, #EN_POS+16]
    fsub d0, d0, d2
    ldr d4, [sp, #56]
    fadd d4, d4, d0
    str d4, [sp, #56]
    fcvtms w9, d1
    fcvtms w10, d2
    fcvtms w11, d3
    stp w9, w10, [sp, #32]
    str w11, [sp, #40]
    ldr w4, [sp, #24]
    ldp x0, x1, [x0, #EN_UUID]
    add x2, sp, #32
    add x3, sp, #48
    bl _loc_seen
    ldp x29, x30, [sp], #80
    ret

FN _loc_hud
    cbz w0, 1f
    cmp w0, #2
    b.lo 2f
    b dots
1:  LDV w9, _loc_n                  ; what stands over the hotbar
    cmp w9, #0
    cset w0, ne
    LDV x10, xp_start               ; Hud.willPrioritizeExperienceInfo
    cbz x10, 11f
    LDV x11, _loc_ticks
    add x10, x10, #100
    cmp x10, x11
    b.ls 11f
    orr w0, w0, #2
11: ret
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "gui/sprites/hud/locator_bar_background"
    bl _gui_tex
    ADR x9, _gui
    ldp w1, w2, [x9, #GU_W]
    add w1, w1, w1, lsr #31         ; / 2
    asr w1, w1, #1
    sub w1, w1, #91
    sub w2, w2, #29
    mov w3, #182
    mov w4, #5
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #16
    ret

dots:
    ENTER LV_SIZE+48
    LDV w9, _loc_n
    cbz w9, 9f
    ADR x20, cam
    ldr w9, [x20, #28]
    cbz w9, 9f
    LDV w9, stale
    cbz w9, 1f
    bl forget
1:  LDV w9, dirty
    cbz w9, 2f
    bl _loc_table
2:  LDV w21, stamp
    add w21, w21, #1
    cmp w21, #0
    csinc w21, w21, wzr, ne
    STV w21, stamp
    ADR x0, _lvl_main
    ADR x1, seen
    mov x2, x21
    bl _ent_each
    ; the player is no entity of the level
    ADR x19, _view_pl
    add x0, x19, #PL_POS
    add x1, x19, #PL_PREV
    add x2, sp, #LV_SIZE
    bl between
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    ldr d1, [sp, #LV_SIZE+8]
    fadd d0, d1, d0
    str d0, [sp, #LV_SIZE+8]
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #LV_SIZE+24]
    str w11, [sp, #LV_SIZE+32]
    ADR x22, _sv_hand
    ldp x23, x24, [x22, #HS_UUID]
    mov x0, x23
    mov x1, x24
    add x2, sp, #LV_SIZE+24
    add x3, sp, #LV_SIZE
    mov w4, w21
    bl _loc_seen
    ; who looks, from where
    stp x23, x24, [sp, #LV_HI]
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    stp x9, x10, [sp, #LV_EPOS]
    str x11, [sp, #LV_EPOS+16]
    LDV w0, _gm_cam
    cbz w0, 3f
    bl _ent_by_id
    cbz x0, 3f
    ldp x9, x10, [x0, #EN_UUID]
    stp x9, x10, [sp, #LV_HI]
    add x1, x0, #EN_PREV
    add x0, x0, #EN_POS
    add x2, sp, #LV_EPOS
    bl between
3:  ldp q0, q1, [x20]
    str q0, [sp, #LV_CPOS]
    str d1, [sp, #LV_CPOS+16]
    ldr s0, [x20, #24]
    str s0, [sp, #LV_FOV]
    str w21, [sp, #LV_STAMP]
    ldr x9, [x19, #PL_YAW]          ; and the pitch
    str x9, [sp, #LV_YAW]
    ADR x9, _gui
    ldr x9, [x9, #GU_W]
    str x9, [sp, #LV_W]
    mov x0, sp
    ADR x1, lds
    bl _loc_list
    mov w1, w0
    ADR x0, lds
    LDV x2, _loc_ticks
    bl _loc_paint
9:  LEAVE

; _loc_tick(): the clock of the arrows, and LocalPlayer.setExperienceValues: a change of progress shows the experience
; for 100 ticks, but for the first one
FN _loc_tick
    ADR x10, _loc_ticks
    ldr x9, [x10]
    add x9, x9, #1
    str x9, [x10]
    ADR x0, _loc_hud                ; screens.s draws from now on
    STV x0, _ui_loc
    ADR x11, _sv_vit
    ldr s0, [x11, #VT_XPPROG]
    ADR x11, xp_last
    ldr s1, [x11]
    fcmp s0, s1
    b.eq 2f
    str s0, [x11]
    ADR x11, xp_seen
    ldr w12, [x11]
    mov w13, #1
    str w13, [x11]
    cbz w12, 2f
    STV x9, xp_start
2:  LDV w10, _sv_open               ; an enchanting table and an anvil keep it up
    cbz w10, 3f
    ADR x10, _sv_menu
    ldr w10, [x10, #MN_KIND]
    cmp w10, #MK_ENCHANT
    ccmp w10, #MK_ANVIL, #4, ne
    b.ne 3f
    STV x9, xp_start
3:  ret
