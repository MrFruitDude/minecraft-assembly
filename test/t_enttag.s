; entmodel.s: name tags and entity shadows. The rows come from test/tag_ref.py, see build/t_entmodel/tag.sh
;   python3 -I test/tag_ref.py > build/t_entmodel/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=enttag tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,answer,24,3      ; name, NT flags, line below
.zerofill __DATA,__bss,states,8,2       ; stone, barrier
.zerofill __DATA,__bss,asked,8,3
.set FLAT, 400                          ; tag.patch's FP fields
.set FLATQ, 408
.set TAGS, 416
.set TAGQ, 424
.section __TEXT,__const
.p2align 2
eps: .float 0.0003
.section __TEXT,__cstring,cstring_literals
.irp n, item, pig, player, slime, zombie, pufferfish, oak_boat, villager, arrow
Lsn_\n: .asciz "minecraft:\n"
.endr
.section __DATA,__const
.p2align 3
.include "build/t_entmodel/rows.inc"
.text
; the world of tag_ref.py
FN _world_get_block
    ADR x9, states
    ldp w10, w11, [x9]
    cmp w1, #0
    b.ge 1f
    cmn w0, #3
    csel w0, w11, w10, eq
    ret
1:  cmp w1, #0
    ccmp w0, #2, #8, eq             ; N = V fails: not greater
    csel w0, w10, wzr, ge
    cmp w1, #0
    csel w0, w0, wzr, eq
    ret
FN _world_get_light
    mov w0, #0xF0
    mov w9, #0x20
    mov w10, #0x39
    cmp w2, #0
    csel w0, w9, w0, lt
    cmp w2, #20
    csel w0, w10, w0, ge
    ret
name_fn:
    ADR x9, asked
    str x0, [x9]
    ADR x9, answer
    ldr x0, [x9]
    ldr w1, [x9, #8]
    ldr x2, [x9, #16]
    ret
.zerofill __DATA,__bss,seen,4,2
sees_fn:                            ; only this very entity may be asked for
    ADR x9, ent
    cmp x0, x9
    ADR x9, seen
    ldr w0, [x9]
    csel w0, w0, wzr, eq
    ret
near: ; (x0 a, x1 b, w2 count) -> w0 1 when all are within eps
    ADR x9, eps
    ldr s4, [x9]
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fcmp s0, s4
    csel w10, w10, wzr, ls
    subs w2, w2, #1
    b.ne 1b
    mov w0, w10
    ret
; spawn(x0 cstr type, x1 f32 pos[3], s0 height)
spawn:
    ENTER
    fmov s8, s0
    mov x21, x0
    mov x20, x1
    ADR x19, ent
    mov x0, x19
    mov x1, #EN_SIZE
    bl _bzero
    mov x0, x21
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    ldp s0, s1, [x20]
    ldr s2, [x20, #8]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    str s8, [x19, #EN_HEIGHT]
    LEAVE
; draw() -> w0 quads in verts, w1 flat, w2 tags
draw:
    ENTER
    ADR x0, eo
    CKCALL _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build
    mov w19, w0
    ADR x0, frame
    CKCALL _entm_frame_end
    ADR x9, frame
    mov w0, w19
    ldr w1, [x9, #FLATQ]
    ldr w2, [x9, #TAGQ]
    LEAVE

.set ROW, 80
test_tags:
    ENTER
    ADR x0, name_fn
    bl _entm_set_names
    ADR x19, tag_rows
    mov w20, #0
1:  CSTR x0, "minecraft:zombie"
    CSTR x9, "minecraft:player"
    ldr w21, [x19, #24]             ; sneaking
    cmp w21, #0
    csel x0, x0, x9, eq
    add x1, x19, #8
    ldr s0, [x19, #20]
    bl spawn
    ADR x9, ent
    mov w10, #EF2_SNEAK
    cmp w21, #0
    csel w10, wzr, w10, eq
    str w10, [x9, #EN_FLAGS]
    ADR x9, emc
    ldr d0, [x19]
    str d0, [x9]
    ADR x9, eo
    mov w10, #63
    stp wzr, w10, [x9]
    ADR x9, answer
    str xzr, [x9]                   ; how many quads without a name?
    bl draw
    mov w22, w0
    ADR x9, asked
    ldr x9, [x9]
    ADR x10, ent
    cmp x9, x10
    cset x0, eq
    CHECK "tag: asks about the caller's entity", x20
    CSTR x10, "Hi"
    CSTR x11, "7 x"
    ADR x9, answer
    ldr w12, [x19, #28]
    cmp w12, #0
    csel x11, xzr, x11, eq
    mov w12, #1
    cmp w21, #0
    cinc w12, w12, eq               ; NT_PLAYER, NT_SHOWN
    str x10, [x9]
    str w12, [x9, #8]
    str x11, [x9, #16]
    bl draw
    sub w23, w0, w22                ; opaque letters
    mov w24, w1
    mov w25, w2
    ldr w9, [x19, #28]              ; "7 x" is two letters and the plate
    mov w10, #3
    madd w9, w9, w10, w10
    mov w11, #0
    cmp w21, #0
    csel w12, w9, wzr, ne           ; sneaking: all in the flat list
    csel w13, wzr, w9, ne
    ldr w10, [x19, #28]
    add w10, w10, #1
    sub w14, w9, w10                ; without the plates
    csel w14, wzr, w14, ne
    cmp w24, w12
    ccmp w25, w13, #0, eq
    ccmp w23, w14, #0, eq
    cset x0, eq
    CHECK "tag: quads of each pass", x20
    ADR x9, frame
    ldr x10, [x9, #FLAT]
    ldr x11, [x9, #TAGS]
    cmp w21, #0
    csel x26, x11, x10, eq
    csel w27, w25, w24, eq
    sub w27, w27, #3                ; the name comes after the score
    add x26, x26, x27, lsl #7
    mov x0, x26
    add x1, x19, #32
    mov w2, #3
    bl near
    mov w28, w0
    add x0, x26, #2*EV_SIZE
    add x1, x19, #44
    mov w2, #3
    bl near
    and w0, w0, w28
    CHECK "tag: plate", x20
    add x0, x26, #128
    add x1, x19, #56
    mov w2, #3
    bl near
    mov w28, w0
    add x0, x26, #256
    add x1, x19, #68
    mov w2, #3
    bl near
    and w0, w0, w28
    CHECK "tag: letters", x20
    ldp w9, w10, [x26, #EV_LAYER]
    ldp w11, w12, [x26, #128+EV_LAYER]
    mov w13, #1<<17
    mov w14, #1<<28
    mov w15, #1<<26
    cmp w21, #0
    csel w15, w15, wzr, eq
    orr w13, w13, w15
    orr w14, w14, w15
    MOV32 w15, 0x7FFFFFFF
    mov w16, #0x3F000000
    ldr w17, [x26, #EV_COLOR]
    and w17, w17, #0xff000000
    cmp w9, w13
    ccmp w17, w16, #0, eq
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    cset x0, eq
    CHECK "tag: colours and layers", x20
    cbnz w21, 2f
    ADR x9, verts                   ; the opaque ones, at the same place
    add x9, x9, x22, lsl #7
    sub w10, w23, #2
    add x9, x9, x10, lsl #7
    ldr w10, [x9, #EV_COLOR]
    ldr w11, [x9, #EV_LIGHT]
    cmn w10, #1
    cset w12, eq
    ldr d0, [x19, #16]              ; z of the row: < 0 dark, never under 2
    ldr s0, [x19, #16]
    mov w13, #0xF2
    mov w14, #0x22
    fcmp s0, #0.0
    csel w13, w14, w13, mi
    cmp w11, w13
    ccmp w12, #1, #0, eq
    cset w28, eq
    mov x0, x9
    add x1, x19, #56
    mov w2, #3
    bl near
    and w0, w0, w28
    CHECK "tag: in full where it can be seen", x20
2:  add w20, w20, #1
    add x19, x19, #ROW
    ADR x9, tag_rows_end
    cmp x19, x9
    b.lo 1b
    LEAVE

.set FROW, 72
test_frames:                        ; the name of the item in an item frame
    ENTER
    ADR x0, name_fn
    bl _entm_set_names
    ADR x19, frame_rows
    mov w20, #0
1:  CSTR x0, "minecraft:item_frame"
    CSTR x9, "minecraft:glow_item_frame"
    tst w20, #1
    csel x0, x0, x9, eq
    add x1, x19, #8
    fmov s0, #0.75                  ; its box: the plate does not ask
    bl spawn
    ADR x9, ent
    ldr w10, [x19, #20]
    str w10, [x9, #EN_DATA0+12]     ; HG_FACE
    ADR x9, emc
    ldr d0, [x19]
    str d0, [x9]
    ADR x9, eo
    mov w11, #63                    ; the plate's alpha
    stp wzr, w11, [x9]
    str xzr, [x9, #8]
    ADR x9, answer
    CSTR x10, "Hi"
    str x10, [x9]
    mov w10, #16                    ; NT_AIMED
    str w10, [x9, #8]
    str xzr, [x9, #16]
    bl draw
    mov w21, w0
    cmp w1, #0
    ccmp w2, #3, #0, eq
    cset x0, eq
    CHECK "frame: a plate and two letters", x20
    ADR x9, frame
    ldr x26, [x9, #TAGS]
.irp k, 0, 1, 2, 3
  .if \k == 0
    mov x0, x26
  .elseif \k == 1
    add x0, x26, #2*EV_SIZE
  .else
    add x0, x26, #128*(\k-1)
  .endif
    add x1, x19, #24+12*\k
    mov w2, #3
    bl near
    CHECK "frame: place \k", x20
.endr
    ADR x9, verts                   ; the last letter has the light of its middle: z < 0 is dark
    sub w10, w21, #1
    add x9, x9, x10, lsl #7
    ldr w10, [x9, #EV_LIGHT]
    ldr s0, [x19, #16]
    mov w11, #0xF2
    mov w12, #0x22
    fcmp s0, #0.0
    csel w11, w12, w11, mi
    cmp w10, w11
    cset x0, eq
    CHECK "frame: its light", x10
    add w20, w20, #1
    add x19, x19, #FROW
    ADR x9, frame_rows_end
    cmp x19, x9
    b.lo 1b
    LEAVE

; TAG name, type cstr, z, entity flags, EO flags, target 0/1, NT flags, plate, tags expected
.macro TAG what, type, z, ef, ef2, target, nt, back, want
    .section __TEXT,__const
    .p2align 2
Lp\@: .float 0, -1, \z
    .text
    CSTR x0, "minecraft:\type"
    ADR x1, Lp\@
    fmov s0, #1.75
    bl spawn
    ADR x9, ent
    MOV32 w10, \ef
    str w10, [x9, #EN_FLAGS]
    ADR x10, eo
    mov w11, #\ef2
    mov w12, #\back
    stp w11, w12, [x10]
    mov w13, #\target
    cmp w13, #0
    csel x9, xzr, x9, eq
    str x9, [x10, #8]
    ADR x9, answer
    CSTR x10, "Hi"
    str x10, [x9]
    mov w10, #\nt
    str w10, [x9, #8]
    str xzr, [x9, #16]
    bl draw
    add w9, w1, w2
    cmp w9, #\want
    cset x0, eq
    CHECK "\what", x9
.endm
test_rules:
    ENTER
    ADR x9, emc
    str xzr, [x9]
    TAG "64 blocks", player, 63, 0, 0, 0, 1, 63, 3
    TAG "65 blocks", player, 64, 0, 0, 0, 1, 63, 0
    TAG "behind", player, -5, 0, 0, 0, 1, 63, 0
    TAG "sneaking, 31 blocks", player, 31, EF2_SNEAK, 0, 0, 1, 63, 3
    TAG "sneaking, 32 blocks", player, 32, EF2_SNEAK, 0, 0, 1, 63, 0
    TAG "a sneaking zombie", zombie, 40, EF2_SNEAK, 0, 0, 2, 63, 3
    TAG "hidden HUD", player, 5, 0, 2, 0, 1, 63, 0
    TAG "ridden", player, 5, 0, 0, 0, 5, 63, 0
    TAG "invisible", player, 5, EF2_INVISIBLE, 0, 0, 1, 63, 0
    TAG "its team shows it", player, 5, EF2_INVISIBLE, 2, 0, 13, 63, 3
    TAG "a mob's name", zombie, 5, 0, 0, 0, 0, 63, 0
    TAG "a mob's name under the crosshair", zombie, 5, 0, 0, 1, 0, 63, 3
    TAG "armor stand", armor_stand, 5, EF2_INVISIBLE, 2, 0, 2, 63, 3
    TAG "armor stand under the crosshair", armor_stand, 5, 0, 0, 1, 0, 63, 0
    TAG "a mob's name, the callback says it is aimed at", zombie, 5, 0, 0, 0, 16, 63, 3
    TAG "armor stand, likewise", armor_stand, 5, 0, 0, 0, 16, 63, 0
    ADR x0, sees_fn                 ; a spectator, or a team that sees its invisible members
    bl _entm_set_sees
    ADR x9, seen
    mov w10, #1
    str w10, [x9]
    TAG "invisible but seen", player, 5, EF2_INVISIBLE, 0, 0, 1, 63, 3
    TAG "seen, ridden", player, 5, EF2_INVISIBLE, 0, 0, 5, 63, 0
    TAG "seen, hidden HUD", player, 5, EF2_INVISIBLE, 2, 0, 1, 63, 0
    ADR x9, seen
    str wzr, [x9]
    TAG "invisible, asked and not seen", player, 5, EF2_INVISIBLE, 0, 0, 1, 63, 0
    mov x0, #0
    bl _entm_set_sees
    TAG "a frame that is aimed at", item_frame, 5, 0, 0, 0, 16, 63, 3
    TAG "a glow frame, invisible", glow_item_frame, 5, EF2_INVISIBLE, 0, 0, 16, 63, 3
    TAG "a frame, not aimed at", item_frame, 5, 0, 0, 0, 2, 63, 0
    TAG "a frame, hidden HUD", item_frame, 5, 0, 2, 0, 16, 63, 0
    TAG "a frame 65 blocks away", item_frame, 64, 0, 0, 0, 16, 63, 0
    TAG "no plate", player, 5, 0, 0, 0, 1, 25, 2
    LEAVE

.set SR_HEAD, 40
test_shadows:
    ENTER 16
    mov x0, #0
    bl _entm_set_names
    ADR x9, frame
    fmov d0, #6.0
    str d0, [x9, #FP_CAMY]
    ADR x19, shade_rows
    mov w20, #0
1:  ldr x0, [x19]
    add x1, x19, #8
    fmov s0, #1.0
    bl spawn
    ADR x9, ent
    ldp w10, w11, [x19, #20]
    lsl w10, w10, #7                ; EF2_BABY
    str w10, [x9, #EN_FLAGS]
    str w11, [x9, #EN_DATA0]
    ADR x9, eo
    mov w10, #1
    str w10, [x9]
    ldr w10, [x19, #28]
    ldr w11, [x19, #32]
    stp w10, w11, [x9, #16]
    bl draw
    ldr w21, [x19, #36]
    cmp w1, w21
    cset x0, eq
    CHECK "shadow: quads", x20
    add x19, x19, #SR_HEAD
    ADR x9, frame
    ldr x22, [x9, #FLAT]
    mov w23, #1                     ; places
    mov w24, #1                     ; opacity within 1
    cbz w21, 3f
2:  mov x0, x22
    mov x1, x19
    mov w2, #3
    bl near
    and w23, w23, w0
    add x0, x22, #2*EV_SIZE
    add x1, x19, #20
    mov w2, #3
    bl near
    and w23, w23, w0
    ldr d0, [x22, #EV_U]            ; the texture is 64 wide and stands somewhere in a page of 2048
    ldr d1, [x22, #2*EV_SIZE+EV_U]
    fsub v0.2s, v0.2s, v1.2s
    movi v1.2s, #0x42, lsl #24      ; 32
    fmul v0.2s, v0.2s, v1.2s
    ldr d1, [x19, #12]
    ldr d2, [x19, #32]
    fsub v1.2s, v1.2s, v2.2s
    stp d0, d1, [sp]
    mov x0, sp
    add x1, sp, #8
    mov w2, #2
    bl near
    and w23, w23, w0
    ldrb w9, [x22, #EV_COLOR+3]
    ldr s0, [x19, #40]
    fcvtns w10, s0
    subs w9, w9, w10
    cneg w9, w9, mi
    cmp w9, #1
    csel w24, w24, wzr, ls
    add x19, x19, #44
    add x22, x22, #128
    subs w21, w21, #1
    b.ne 2b
3:  mov w0, w23
    CHECK "shadow: place", x20
    mov w0, w24
    CHECK "shadow: opacity", x20
    add w20, w20, #1
    add x19, x19, #7
    and x19, x19, #~7
    ADR x9, shade_rows_end
    cmp x19, x9
    b.lo 1b
    ; none: invisible, or the option is off
    CSTR x0, "minecraft:zombie"
    ADR x1, Lat
    fmov s0, #1.0
    bl spawn
    bl draw
    mov w21, w1
    ADR x9, ent
    mov w10, #EF2_INVISIBLE
    str w10, [x9, #EN_FLAGS]
    bl draw
    mov w22, w1
    ADR x9, ent
    str wzr, [x9, #EN_FLAGS]
    ADR x9, eo
    str wzr, [x9]
    bl draw
    cmp w21, #0
    ccmp w22, #0, #0, ne
    ccmp w1, #0, #0, eq
    cset x0, eq
    CHECK "shadow: invisible, option", x0
    LEAVE
.section __TEXT,__const
.p2align 2
Lat: .float 0.5, 0, 5.5
.text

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
    cbnz w0, 8f
    bl _gui_open
    bl _text_open
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w19, w0
    CSTR x0, "minecraft:barrier"
    bl _st_find
    ADR x9, states
    stp w19, w0, [x9]
    bl test_tags
    bl test_frames
    bl test_rules
    bl test_shadows
    CSTR x0, "enttag"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP enttag: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
