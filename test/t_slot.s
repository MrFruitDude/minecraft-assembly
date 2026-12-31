; gui.s: what a banner, a shield and a decorated pot carry shows in their slot pictures. sh build/t_entmodel/slot.sh
; The picture goes to build/t_slot/slots.bmp
.include "test.inc"
.include "parity.inc"
.set CAP, 40000
.set SR_X, 0
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,nv,64,4
.include "build/t_slot/nbt.inc"
.text
; stack(x0 cstr item, x1 components, x2 their end): sk
stack:
    ENTER
    mov x21, x1
    mov x22, x2
    ADR x20, sk
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    bl _item_find
    mov w9, #1
    stp w0, w9, [x20]
    cbz x21, 9f
    ADR x1, nv
    stp x21, x22, [x1, #NV_PTR]
    mov w9, #10
    stp w9, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    mov x0, x20
    CKCALL _item_comp_set
9:  LEAVE
begin:
    ENTER
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    mov x7, #1
    CKCALL _gui_begin
    LEAVE
; of(x0 cstr texture, w1 n) -> w0 quads with that picture, x1 the n-th of them or 0
of:
    ENTER
    mov w22, w1
    bl _gui_tex
    ldrh w9, [x0, #SR_X]
    ldrh w10, [x0, #SR_Y]
    ldrh w11, [x0, #SR_W]
    ldrh w12, [x0, #SR_H]
    mov w21, #0
    mov x23, #0
    cbz w11, 9f
    scvtf s4, w9
    scvtf s5, w10
    add w9, w9, w11
    add w10, w10, w12
    scvtf s6, w9
    scvtf s7, w10
    ADR x9, _gui
    ldr x9, [x9]                    ; GU_NEXT
    ADR x10, verts
1:  cmp x10, x9
    b.hs 9f
    ldp s0, s1, [x10, #HV_U]        ; the middle
    ldr s2, [x10, #2*HV_SIZE+HV_U]
    ldr s3, [x10, #2*HV_SIZE+HV_V]
    fadd s0, s0, s2
    fadd s1, s1, s3
    fmov s2, #0.5
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcmp s0, s4
    fccmp s1, s5, #8, gt
    fccmp s6, s0, #8, gt
    fccmp s7, s1, #8, gt
    b.le 2f
    cmp w21, w22
    csel x23, x10, x23, eq
    add w21, w21, #1
2:  add x10, x10, #4*HV_SIZE
    b 1b
9:  mov w0, w21
    mov x1, x23
    LEAVE
; draw(x0 item, x1, x2 components)
draw:
    ENTER
    bl stack
    bl begin
    ADR x0, sk
    mov w1, #10
    mov w2, #10
    CKCALL _gui_item
    LEAVE
.macro DRAW item, data
    CSTR x0, "minecraft:\item"
    mov x1, #0
    mov x2, #0
    .ifnb \data
    ADR x1, n_\data
    ADR x2, n_\data\()_end
    .endif
    bl draw
.endm
.macro COUNT what, tex, want
    CSTR x0, "entity/\tex"
    mov w1, #0
    bl of
    cmp w0, \want
    mov w9, w0
    cset x0, eq
    CHECK "\what: \tex", x9
.endm
; TINT: the first quad of tex is as bright as that of base, in the colour of dye instead of that of from
.macro TINT what, tex, base, dye, from
    CSTR x0, "entity/\base"
    mov w1, #0
    bl of
    mov x20, x1
    CSTR x0, "entity/\tex"
    mov w1, #0
    bl of
    mov x0, x1
    mov x1, x20
    MOV32 w2, \dye
    MOV32 w3, \from
    bl tinted
    CHECK "\what: colour of \tex", x0
.endm
; tinted(x0 HV*, x1 HV*, w2 rgb, w3 rgb) -> w0
tinted:
    cbz x0, 8f
    cbz x1, 8f
    ldr w9, [x0, #HV_COLOR]
    ldr w10, [x1, #HV_COLOR]
    rev w2, w2                      ; red lowest, as in HV_COLOR
    lsr w2, w2, #8
    rev w3, w3
    lsr w3, w3, #8
    mov w0, #1
.irp at, 0, 8, 16
    ubfx w11, w9, #\at, #8
    ubfx w12, w10, #\at, #8
    ubfx w13, w2, #\at, #8
    ubfx w14, w3, #\at, #8
    mul w11, w11, w14               ; pattern * from = base * dye
    mul w12, w12, w13
    subs w11, w11, w12
    cneg w11, w11, mi
    cmp w11, #400                   ; rounding of both, 1.5 of 255
    csel w0, w0, wzr, ls
.endr
    ret
8:  mov w0, #0
    ret
.set WHITE, 0xF9FFFE                ; DyeColor.textureDiffuseColor
.set RED, 0xB02E26
.set BLUE, 0x3C44AA
.set LIME, 0x80C71F
tests:
    ENTER
    DRAW white_banner
    CSTR x0, "entity/banner/base"
    mov w1, #0
    bl of
    mov w25, w0                     ; sides of the flag that show
    cmp w0, #0
    cset x0, gt
    CHECK "a flag", x25
    COUNT "plain banner", "banner/creeper", #0
    DRAW white_banner, banner
    COUNT "banner", "banner/base", w25
    COUNT "banner", "banner/creeper", w25
    COUNT "banner", "banner/border", w25
    TINT "banner", "banner/creeper", "banner/base", RED, WHITE
    TINT "banner", "banner/border", "banner/base", BLUE, WHITE
    CSTR x0, "entity/banner/creeper" ; the later one lies over the earlier one
    mov w1, #0
    bl of
    mov x20, x1
    CSTR x0, "entity/banner/border"
    mov w1, #0
    bl of
    cmp x1, x20
    cset x0, hi
    CHECK "banner: order", x0
    DRAW white_banner, inline
    COUNT "pattern written out", "banner/creeper", w25
    DRAW white_banner, many
    lsl w26, w25, #4
    COUNT "16 of 18", "banner/creeper", w26
    DRAW white_banner, odd
    COUNT "unknown patterns", "banner/creeper", #0
    COUNT "unknown patterns", "banner/base", w25
    DRAW shield
    CSTR x0, "entity/shield/shield_base_nopattern"
    mov w1, #0
    bl of
    mov w25, w0
    cmp w0, #0
    cset x0, gt
    CHECK "a shield", x25
    COUNT "plain shield", "shield/shield_base", #0
    DRAW shield, shield
    COUNT "shield", "shield/shield_base_nopattern", #0
    COUNT "shield", "shield/shield_base", w25
    COUNT "shield", "shield/base", w25
    COUNT "shield", "shield/creeper", w25
    COUNT "shield", "shield/border", w25
    TINT "shield", "shield/base", "shield/shield_base", LIME, 0xffffff
    TINT "shield", "shield/creeper", "shield/shield_base", RED, 0xffffff
    DRAW shield, based
    COUNT "shield with a colour alone", "shield/base", w25
    TINT "shield with a colour alone", "shield/base", "shield/shield_base", LIME, 0xffffff
    DRAW shield, banner
    TINT "shield without its colour", "shield/base", "shield/shield_base", WHITE, 0xffffff
    ; a pot has a quad for each side, from both sides: two of the four are of the front, two of the back
    DRAW decorated_pot
    COUNT "plain pot", "decorated_pot/decorated_pot_side", #4
    DRAW decorated_pot, pot
    COUNT "pot", "decorated_pot/decorated_pot_side", #1
    COUNT "pot", "decorated_pot/angler_pottery_pattern", #1
    COUNT "pot", "decorated_pot/prize_pottery_pattern", #1
    COUNT "pot", "decorated_pot/heart_pottery_pattern", #1
    DRAW decorated_pot, potkeys
    COUNT "pot by name", "decorated_pot/decorated_pot_side", #3
    COUNT "pot by name", "decorated_pot/heart_pottery_pattern", #1
    DRAW player_head
    COUNT "a player's head", "player/slim/steve", #12   ; head and hat, six sides each
    LEAVE

.macro PIC x, y, item, data
    CSTR x0, "minecraft:\item"
    mov x1, #0
    mov x2, #0
    .ifnb \data
    ADR x1, n_\data
    ADR x2, n_\data\()_end
    .endif
    bl stack
    ADR x0, sk
    mov w1, #\x
    mov w2, #\y
    CKCALL _gui_item
.endm
picture:
    ENTER
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    MOV32 w10, 0x3f19999a
    str w9, [x19, #FP_DAY]
    stp w10, w10, [x19, #FP_FOG]
    str w10, [x19, #FP_FOG+8]
    stp w10, w10, [x19, #FP_SKYTOP]
    str w10, [x19, #FP_SKYTOP+8]
    bl begin
    fmov s0, #4.0
    fmov s1, #4.0
    CKCALL _gui_stretch
    PIC 4, 4, white_banner
    PIC 24, 4, shield
    PIC 44, 4, decorated_pot
    PIC 64, 4, player_head
    PIC 4, 30, white_banner, banner
    PIC 24, 30, shield, shield
    PIC 44, 30, decorated_pot, pot
    PIC 64, 30, shield, based
    PIC 84, 30, decorated_pot, potkeys
    CKCALL _gui_end
    str w0, [x19, #FP_HUDQUADS]
    CKCALL _gui_upload
    ADR x9, verts
    str x9, [x19, #FP_HUD]
    mov x0, x19
    bl _gfx_frame
    CSTR x0, "build/t_slot/slots.bmp"
    bl _gfx_capture
    LEAVE
FN _main
    ENTER
    bl _assets_open
    cbnz w0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    CKCALL _gui_open
    CKCALL _text_open
    bl tests
    bl picture
    CSTR x0, "slot"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP slot: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
