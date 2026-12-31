; mapdraw.inc (in entmodel.s) against test/mapdraw_ref.py: where every corner of a map, its markers and the arms that
; hold it lies, in the hand and in item frames; then its places on the page, the pictures handed over and the names of
; banners. The maps are made up here.
;   uv run --no-project --with numpy python3 test/mapdraw_ref.py
;   MCASM_MINECRAFT_DIR=... TN=mapdraw tools/t.sh entmodel assets font jmath rng pack model item nbt json gui text
; Without the game's files, the pack or the reference it skips.
.include "test.inc"
.include "parity.inc"
.include "maps.inc"
.set CAP, 4096
.set LAY_SKIN, 1<<30
.set MAP_PAGE, 2
.set MAP_SLOTS, 256                     ; crates/horizon-client-render/src/hud.rs
; HS and HG of docs/PARITY-entmodel.md
.set HS_SWHAND, 24
.set HS_SWON, 28
.set HS_SWOLD, 32
.set HS_XBOB, 40
.set HS_FLAGS, 72
.set HS_VIS, 80
.set HS_SIZE, 176
.set HG_POS, EN_DATA0
.set HG_FACE, EN_DATA0+12
.set HG_TURN, EN_DATA0+16
; a record of ref.bin: i32 kind, a, b, c, d, corners, f32[4], f32[16], f32[3] a corner
.set R_N, 20
.set R_F, 24
.set R_M, 40
.set R_V, 104
.macro FK s, v
.section __TEXT,__literal4,4byte_literals
.p2align 2
Lfk\@: .float \v
.text
    adrp x16, Lfk\@@PAGE
    ldr \s, [x16, Lfk\@@PAGEOFF]
.endm
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,hs,HS_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,nbt,48,4
.zerofill __DATA,__bss,md,MD_DECO+16,4
.zerofill __DATA,__bss,worst,4,2
.zerofill __DATA,__bss,nquads,4,2
.zerofill __DATA,__bss,seen,MAP_SLOTS,2
.zerofill __DATA,__bss,count,32,4       ; uploads, bad ones, pictures asked for, names made, names given back
.set C_UP, 0
.set C_BAD, 4
.set C_PIX, 8
.set C_MADE, 12
.set C_FREED, 16
.set C_X, 20
.set C_Y, 24
.section __TEXT,__const
.p2align 3
emc: .float 0, 0, 12, 7
     .long 0
eps: .float 0.00015                     ; the longest arm is a block long, and the game's sine has 65536 steps
eye: .double 3.25, 65.5, -4.75
hang: .long 5, 64, -3
.section __DATA,__data
.p2align 3
; a stack's components: {"minecraft:map_id": 7}
idnbt: .byte 10, 0, 0, 3, 0, 16
    .ascii "minecraft:map_id"
idval: .byte 0, 0, 0, 7, 0
.set IDLEN, . - idnbt
.p2align 3
deco:                                   ; DECO of mapdraw_ref.py
.irp t, 0, 1, 4, 7, 30
    .byte \t
    .if \t == 0
    .byte 10, -20, 5
    .elseif \t == 1
    .byte -127, 127, 8
    .elseif \t == 4
    .byte 0, 0, 0
    .elseif \t == 7
    .byte 60, -61, 15
    .else
    .byte 33, 77, 11
    .endif
    .space DC_SIZE-4
.endr
ct: .quad 0, 0, 0, 0
.text
; ---------------------------------------------------------------- the maps: 7 and from 1000 on are known
FN _maps_get
    cmp w0, #7
    mov w9, #1000
    ccmp w0, w9, #2, ne                 ; 7, or not below 1000
    b.lo 9f
1:  ADR x9, md
    str w0, [x9, #MD_ID]
    ADR x10, revadd
    ldr w10, [x10]
    add w10, w10, w0
    str w10, [x9, #MD_REV]
    ADR x10, deco
    str x10, [x9, #MD_DECO]
    ADR x10, ndeco
    ldr w10, [x10]
    str w10, [x9, #MD_NDECO]
    mov x0, x9
    ret
9:  mov x0, #0
    ret
.data
.p2align 2
revadd: .long 1
ndeco:  .long 5
.text
FN _maps_rgba                           ; the number of the map in every pixel
    ldr w9, [x0, #MD_ID]
    mov w10, #128*128
1:  str w9, [x1], #4
    subs w10, w10, #1
    b.ne 1b
    ADR x9, count
    ldr w10, [x9, #C_PIX]
    add w10, w10, #1
    str w10, [x9, #C_PIX]
    ret
FN _maps_sprite                         ; five pictures the game has
    CSTR x9, "player"
    CSTR x10, "frame"
    cmp w0, #1
    csel x9, x10, x9, eq
    CSTR x10, "red_marker"
    cmp w0, #4
    csel x9, x10, x9, eq
    CSTR x10, "target_x"
    cmp w0, #7
    csel x9, x10, x9, eq
    CSTR x10, "white_banner"
    cmp w0, #30
    csel x0, x10, x9, eq
    ret
FN _maps_onframe                        ; ONFRAME of mapdraw_ref.py
    cmp w0, #1
    ccmp w0, #4, #4, ne
    ccmp w0, #30, #4, ne
    cset w0, eq
    ret
FN _maps_name
    mov w0, #8
    ret
FN _name_comp
    ADR x9, count
    ldr w10, [x9, #C_MADE]
    add w10, w10, #1
    str w10, [x9, #C_MADE]
    ADR x0, ct
    ret
FN _sb_comp_free
    ADR x9, count
    ldr w10, [x9, #C_FREED]
    add w10, w10, #1
    str w10, [x9, #C_FREED]
    ret
FN _world_get_light
    mov w0, #0x21
    ret
upload:                                 ; w0 page, w1 x, w2 y, w3 w, w4 h, x5 rgba
    cmp w0, #MAP_PAGE
    b.ne 9f
    ADR x9, count
    ldr w10, [x9, #C_UP]
    add w10, w10, #1
    stp w1, w2, [x9, #C_X]
    str w10, [x9, #C_UP]
    orr w11, w1, w2                     ; in rows of 128, inside 2048
    and w11, w11, #127
    cmp w1, #2048
    cinc w11, w11, hs
    cmp w2, #2048
    cinc w11, w11, hs
    cmp w3, #128
    cinc w11, w11, ne
    cmp w4, #128
    cinc w11, w11, ne
    cbz w11, 9f
    ldr w10, [x9, #C_BAD]
    add w10, w10, #1
    str w10, [x9, #C_BAD]
9:  ret

; ---------------------------------------------------------------- helpers
near:                                   ; near(x0 a, x1 b, w2 count) -> w0 1 when all within eps
    ADR x9, eps
    ldr s4, [x9]
    ADR x9, worst
    ldr s5, [x9]
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fcmp s0, s4
    csel w10, w10, wzr, ls
    b.hi 2f
    fmax s5, s5, s0
2:  subs w2, w2, #1
    b.ne 1b
    str s5, [x9]
    mov w0, w10
    ret
; give(x0 SK*, w1 id): a filled map with that number
give:
    ENTER
    mov x19, x0
    rev w1, w1
    ADR x9, idval
    str w1, [x9]
    CSTR x0, "minecraft:filled_map"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19]
    ADR x0, nbt
    ADR x1, idnbt
    mov w2, #IDLEN
    bl _nbtr_root
    mov x0, x19
    ADR x1, nbt
    bl _item_comp_set
    LEAVE
; found(x19 record, w21 quads built) -> w0 1 when its corners are there, one quad after the other
found:
    ENTER
    mov w22, #0
1:  mov w23, #0                         ; corners that fit from quad w22 on
2:  ldr w9, [x19, #R_N]
    cmp w23, w9
    b.hs 8f
    add w10, w23, w22, lsl #2
    cmp w10, w21, lsl #2
    b.hs 7f
    ADR x0, verts
    add x0, x0, x10, lsl #5
    mov w11, #12
    umull x1, w23, w11
    add x1, x1, x19
    add x1, x1, #R_V
    mov w2, #3
    bl near
    cbz w0, 3f
    add w23, w23, #1
    b 2b
3:  add w22, w22, #1
    cmp w22, w21
    b.lo 1b
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
; pictures(w21 quads) -> w0 how many quads show a map, x1 the last of them
pictures:
    ADR x9, verts
    mov w0, #0
    mov x1, #0
    mov w10, w21
    MOV32 w12, (LAY_SKIN | MAP_PAGE)
1:  cbz w10, 2f
    ldr w11, [x9, #EV_LAYER]
    cmp w11, w12
    cinc w0, w0, eq
    csel x1, x9, x1, eq
    add x9, x9, #4*EV_SIZE
    sub w10, w10, #1
    b 1b
2:  ret
; slot_uv(x0 quad) -> w0 1 when its corners show one place of the page the right way up, w1 which
slot_uv:
    ldp s0, s1, [x0, #EV_U]             ; left, bottom
    ldp s2, s3, [x0, #2*EV_SIZE+EV_U]   ; right, top
    ldp s4, s5, [x0, #EV_SIZE+EV_U]
    ldp s6, s7, [x0, #3*EV_SIZE+EV_U]
    fcmp s4, s2
    fccmp s5, s1, #0, eq
    fccmp s6, s0, #0, eq
    fccmp s7, s3, #0, eq
    cset w0, eq
    fmov s16, #16.0
    fmul s0, s0, s16
    fmul s1, s1, s16
    fmul s2, s2, s16
    fmul s3, s3, s16
    fcvtms w9, s0
    fcvtms w10, s3
    add w1, w9, w10, lsl #4
    scvtf s4, w9
    scvtf s5, w10
    fsub s0, s0, s4                     ; about 0, 1, 1, 0
    fsub s2, s2, s4
    fsub s1, s1, s5
    fsub s3, s3, s5
    FK s6, 0.001
    FK s7, 0.999
    fcmp s0, s6
    cset w9, lt
    fcmp s3, s6
    csel w9, w9, wzr, lt
    fcmp s1, s7
    csel w9, w9, wzr, gt
    fcmp s2, s7
    csel w9, w9, wzr, gt
    and w0, w0, w9
    ret
newframe:
    ADR x0, eye
    b _entm_frame
; build_frame() -> w0 quads of ent
build_frame:
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    fmov s0, #1.0
    adrp x16, _entm_build@PAGE
    add x16, x16, _entm_build@PAGEOFF
    b _ck_call

; ---------------------------------------------------------------- the reference
hand:                                   ; x19 record, x28 its index
    ENTER
    ADR x20, hs
    mov x0, x20
    mov x1, #0
    mov x2, #0
    bl _hand_init
    ldp w22, w23, [x19, #4]             ; the hand, left-handed
    ldp w24, w25, [x19, #12]            ; the other one holds something, a known map
    str w23, [x20, #HS_FLAGS]
    ldp s0, s1, [x19, #R_F]
    ldr s2, [x19, #R_F+8]
    ADR x9, pl
    str s0, [x9, #PL_PITCH]
    str s0, [x20, #HS_XBOB]             ; no sway
    str s0, [x20, #HS_XBOB+8]
    fmov s3, #1.0
    fsub s1, s3, s1
    add x9, x20, x22, lsl #3
    stp s1, s1, [x9]
    stp s2, s2, [x20, #HS_SWOLD]
    mov w9, #1
    stp w22, w9, [x20, #HS_SWHAND]
    mov w1, #7
    mov w9, #99
    cmp w25, #0
    csel w1, w1, w9, ne
    add x26, x20, #HS_VIS
    add x0, x26, x22, lsl #5
    bl give
    cbz w24, 1f
    CSTR x0, "minecraft:stick"
    bl _item_find
    eor w9, w22, #1
    add x9, x26, x9, lsl #5
    mov w10, #1
    stp w0, w10, [x9]
1:  bl newframe
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x20
    ADR x4, emc
    ADR x5, pl
    ADR x6, vt
    fmov s0, #1.0
    CKCALL _entm_build_hand
    mov w21, w0
    bl found
    CHECK "map in the hand", x28
    bl pictures
    mov x27, x1
    cmp w0, w25
    cset x0, eq
    CHECK "one picture, none of an unknown map", x28
    cbz x27, 2f
    mov x0, x27
    bl slot_uv
    CHECK "the right way up", x28
2:  eor w9, w22, w23                    ; its arm. In both hands the left one comes last
    orr w10, w22, w24
    cmp w10, #0
    csinc w9, w9, wzr, ne
    CSTR x0, "right_arm"
    CSTR x10, "left_arm"
    cmp w9, #0
    csel x0, x0, x10, eq
    ADR x1, mtx
    bl _entm_part
    CHECK "an arm", x28
    ADR x0, mtx
    add x1, x19, #R_M
    mov w2, #16
    bl near
    CHECK "where the arm is", x28
    add x0, x26, x22, lsl #5
    ldr x0, [x0, #SK_COMP]
    bl _item_comp_release
    LEAVE
; hung(w0 side, w1 turn, w2 glow, w3 invisible, w4 map): ent is that frame
hung:
    ENTER
    mov w21, w0
    mov w22, w1
    mov w23, w3
    mov w24, w4
    ADR x20, ent
    ldr x0, [x20, #EN_STACK+SK_COMP]
    str xzr, [x20, #EN_STACK+SK_COMP]
    CSTR x25, "minecraft:item_frame"
    CSTR x9, "minecraft:glow_item_frame"
    cmp w2, #0
    csel x25, x9, x25, ne
    bl _item_comp_release
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x25
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    mov w9, #EF2_ALIVE
    mov w10, #(EF2_ALIVE | EF2_INVISIBLE)
    cmp w23, #0
    csel w9, w9, w10, eq
    str w9, [x20, #EN_FLAGS]
    fmov s0, #1.0
    str s0, [x20, #EN_HEIGHT]
    str s0, [x20, #EN_HEALTH]
    ADR x9, hang
    ldr d0, [x9]
    ldr w9, [x9, #8]
    add x10, x20, #HG_POS
    str d0, [x10]
    stp w9, w21, [x10, #8]
    str w22, [x20, #HG_TURN]
    add x0, x20, #EN_STACK
    mov w1, w24
    bl give
    LEAVE
framed:                                 ; x19 record, x28 its index
    ENTER
    ldp w0, w1, [x19, #4]
    ldp w2, w3, [x19, #12]
    mov w22, w2
    mov w4, #7
    bl hung
    bl newframe
    bl build_frame
    mov w21, w0
    bl found
    CHECK "map in a frame", x28
    bl pictures
    mov x27, x1
    cmp w0, #1
    cset x0, eq
    CHECK "one picture", x28
    cbz x27, 1f
    ldr w9, [x27, #EV_LIGHT]
    cmp w22, #0
    mov w11, #0xfd
    ADR x12, plain
    ldr w12, [x12]
    csel w10, w12, w11, eq
    cmp w9, w10
    cset x0, eq
    CHECK "its light", x9
1:  LEAVE
.data
.p2align 2
plain: .long 0xc7                       ; emc: sky 12, blocks 7
.text
reference:
    ENTER
    mov x19, x0
    mov w28, #0
1:  ldr w9, [x19]
    tbnz w9, #31, 9f
    cbnz w9, 2f
    bl hand
    b 3f
2:  bl framed
3:  ldr w9, [x19, #R_N]
    mov w10, #12
    umaddl x19, w9, w10, x19
    add x19, x19, #R_V
    add w28, w28, #1
    b 1b
9:  cmp w28, #592
    cset x0, eq
    CHECK "all of them", x28
    LEAVE

; ---------------------------------------------------------------- the page
; show(w0 map) -> w0 1 when it is drawn, w1 its place
show:
    ENTER
    mov w4, w0
    mov w0, #2
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl hung
    bl build_frame
    mov w21, w0
    ADR x9, nquads
    str w0, [x9]
    bl pictures
    cbz w0, 9f
    mov x0, x1
    bl slot_uv
9:  LEAVE
.macro UPLOADS n, what                  ; so many pictures are handed over
    ADR x9, count
    str wzr, [x9, #C_UP]
    ADR x0, upload
    CKCALL _entm_uploads
    ADR x9, count
    ldr w9, [x9, #C_UP]
    cmp w9, #\n
    cset x0, eq
    CHECK "\what", x9
.endm
page:
    ENTER
    UPLOADS 1, "the map of the reference"
    ADR x9, ndeco
    str wzr, [x9]
    bl newframe
    mov w19, #0
    ; as many maps as there are places, in one frame, each in its own
1:  add w0, w19, #1000
    bl show
    mov w20, w1
    CHECK "all places can be used", x19
    ADR x9, seen
    ldrb w10, [x9, x20]
    mov w11, #1
    strb w11, [x9, x20]
    cmp w10, #0
    cset x0, eq
    CHECK "each has its own", x20
    add w19, w19, #1
    cmp w19, #MAP_SLOTS
    b.lo 1b
    mov w0, #2000
    bl show
    cmp w0, #0
    cset x0, eq
    CHECK "no place is taken from a map on the screen", x0
    mov w0, #1100
    bl show
    mov w22, w1
    CHECK "one that has a place is still drawn", x0
    UPLOADS 256, "every picture once"
    ; the next frame shows two, so the third takes the place of one that rests the longest
    bl newframe
    mov w0, #1000
    bl show
    mov w23, w1
    mov w0, #1100
    bl show
    cmp w1, w22
    cset x0, eq
    CHECK "it keeps its place", x1
    UPLOADS 0, "nothing twice"
    mov w0, #2000
    bl show
    mov w24, w1
    CHECK "a new one finds a place", x1
    cmp w24, w22
    ccmp w24, w23, #4, ne
    cset x0, ne
    CHECK "not theirs", x24
    UPLOADS 1, "its picture"
    ADR x9, count
    ldp w10, w11, [x9, #C_X]
    lsr w10, w10, #7
    lsr w11, w11, #7
    add w10, w10, w11, lsl #4
    cmp w10, w24
    cset x0, eq
    CHECK "goes to its place", x10
    ADR x9, revadd                      ; the map has changed
    mov w10, #5000
    str w10, [x9]
    mov w0, #2000
    bl show
    cmp w1, w24
    cset x0, eq
    CHECK "a change does not move it", x1
    UPLOADS 1, "a change is handed over"
    ADR x9, count
    ldr w9, [x9, #C_BAD]
    cmp w9, #0
    cset x0, eq
    CHECK "every picture has a place of its own on the page", x9
    LEAVE

; ---------------------------------------------------------------- the name of a banner, by hand from map_vertices:
; at most 25 pixels wide or 2/3 of the font, its middle under the marker's, 4 pixels down
; label(x0 text) -> w0 quads more than without it, s0 left s1 right s2 top s3 bottom of its plate in pixels of the map
label:
    ENTER
    mov x22, x0
    ADR x9, ndeco
    mov w10, #1
    str w10, [x9]
    ADR x19, deco
    mov w9, #30                         ; white_banner at x 64 + 20, y 64 - 10
    strb w9, [x19, #DC_TYPE]
    mov w9, #40
    strb w9, [x19, #DC_X]
    mov w9, #-20
    strb w9, [x19, #DC_Z]
    strb wzr, [x19, #DC_ROT]
    str xzr, [x19, #DC_NAME]
    bl newframe
    mov w0, #1000
    bl show
    ADR x9, nquads
    ldr w23, [x9]
    ADR x9, ct
    str x22, [x9]
    str x9, [x19, #DC_NAME]
    mov w0, #1000
    bl show
    ADR x9, nquads
    ldr w24, [x9]
    str xzr, [x19, #DC_NAME]
    sub w0, w24, w23
    ; the frame looks north: x of the map goes west, y goes down
    ADR x9, verts
    add x9, x9, x23, lsl #7
    cmp w0, #0                          ; the plate: letters have empty columns on their right
    mov w10, #4
    csel w10, w10, wzr, ne
    MOV32 w11, 0x7f800000
    fmov s0, w11
    fneg s1, s0
    fmov s2, s0
    fmov s3, s1
    cbz w10, 9f
1:  ldp s4, s5, [x9], #EV_SIZE
    fmin s0, s0, s4
    fmax s1, s1, s4
    fmax s3, s3, s5
    fmin s2, s2, s5
    subs w10, w10, #1
    b.ne 1b
    ; world to pixels: the middle of the block is (2.25, -1, 2.25) from the eye
    FK s4, 2.25
    fmov s5, #-1.0
    mov w9, #0x43000000                 ; 128
    fmov s6, w9
    mov w9, #0x42800000                 ; 64
    fmov s7, w9
    fsub s0, s0, s4
    fsub s1, s1, s4
    fmsub s4, s1, s6, s7
    fmsub s1, s0, s6, s7
    fmov s0, s4
    fsub s2, s2, s5
    fsub s3, s3, s5
    fmsub s4, s3, s6, s7
    fmsub s3, s2, s6, s7
    fmov s2, s4
9:  LEAVE
.macro ABOUT s, v, tol, what
    FK s16, \v
    fabd s16, \s, s16
    FK s17, \tol
    fcmp s16, s17
    cset x0, ls
    fcvtns x9, \s
    CHECK "\what", x9
.endm
labels:
    ENTER
    CSTR x0, "A long name of a town"
    bl label
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    fmov s11, s3
    mov w20, w0
    cmp w0, #17                         ; the plate and 16 letters
    cset x0, eq
    CHECK "a name has its letters", x20
    fadd s12, s8, s9
    fsub s13, s9, s8
    ABOUT s12, 167.7, 0.3, "its middle is under the banner"
    ABOUT s13, 25.2, 0.3, "not wider than 25"
    ABOUT s10, 57.8, 0.2, "four pixels down"
    CSTR x0, "Hi"
    bl label
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    fmov s11, s3
    fadd s12, s8, s9
    fsub s13, s9, s8
    ABOUT s12, 167.333, 0.01, "a short one too"
    ABOUT s13, 6.0, 0.01, "at two thirds of the font"  ; H 6, i 2 and the plate one more on the left
    fsub s13, s11, s10
    ABOUT s13, 6.667, 0.01, "ten lines high"
    CSTR x0, ""
    bl label
    cmp w0, #0
    cset x0, eq
    CHECK "no plate without a name", x0
    ADR x9, count
    ldp w10, w11, [x9, #C_MADE]
    cmp w10, w11
    ccmp w10, #3, #0, eq
    cset x0, eq
    CHECK "names are given back", x11
    LEAVE

FN _main
    ENTER 16
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    bl _entm_init
    bl _gui_open
    bl _text_open
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    CSTR x0, "build/t_mapdraw/ref.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 8f
    ADR x9, eye
    ADR x10, frame
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    stp d0, d1, [x10, #FP_CAMX]
    str d2, [x10, #FP_CAMZ]
    bl reference
    bl page
    bl labels
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp, #-16]!
    CSTR x0, "worst difference %g blocks\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "mapdraw"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP mapdraw: needs the game's jar, build/pack/26.4.1.pack and build/t_mapdraw/ref.bin (test/mapdraw_ref.py)"
    bl _puts
    mov w0, #0
    LEAVE
