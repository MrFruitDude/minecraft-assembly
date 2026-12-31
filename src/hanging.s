; Item frames, glow item frames and paintings of our own worlds: placing them, what a click and a hit do, how they hold on
; to their wall, break and drop, the comparator behind a frame, and their own tags in a save.
; Ported from reference/horizon crates/horizon-client/src/game/entities/{frames,paintings,melee,explosion}.rs, entities.rs
; (ItemFrame::bounds, Painting::bounds), entity_nbt.rs and entity_nbt/hanging.rs, game/blocks/{level_access,piston_push}.rs
; and crates/horizon-gameplay/src/paintings.rs. Tables: docs/PARITY-hanging.md
;
; Where it lives in the EN. entmodel.s draws from the first five, remote.s fills them for a server's:
;   HG_POS       i32[3]  the block it hangs in
;   HG_FACE      u32     Direction it looks to: down up north south west east. Paintings 2..5
;   HG_TURN      i32     frame: ItemRotation, 45 degrees each, -7..7. The item is EN_STACK, invisible EF2_INVISIBLE
;   HG_VARIANT   cstr    painting: "minecraft:kebab", from our table or the pack: stays valid
;   E_BOX        f64[6]  its box, by _ent_set_box; EN_POS is the middle of it
.set HG_POS, EN_DATA0
.set HG_FACE, EN_DATA0+12
.set HG_TURN, EN_DATA0+16
.set HG_VARIANT, EN_DATA0+16
.set HG_SIZE, EN_DATA0+24           ; painting: u32 width, height in blocks
.set HG_CHANCE, EN_EXTRA+48         ; f32 ItemDropChance
.set HG_FIXED, EN_EXTRA+52          ; u32 1 = Fixed
.set HG_CHECK, EN_EXTRA+56          ; u32 ticks
; Another file gets only the constants with  .set HANG_DEFS_ONLY, 1  and  .include "../hanging.s"

.ifndef HANG_DEFS_ONLY
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ge.inc"
.include "blk.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set OFFHAND, 40                    ; slots of IV
.set DMG_TAGS, 5                    ; the registry of damage types, as in entity.s
.set MAXVAR, 128

.set HK_FRAME, 1                    ; Lkind
.set HK_GLOW, 2
.set HK_PAINTING, 3
.set BF_WHOLE, 1                    ; Lframe_out: the frame too, not only what is in it
.set BF_PLAYER, 2                   ; the player's hand or shot did it
.set BF_CREATIVE, 4                 ; and they have everything
.set BF_DIE, 8                      ; killed, not let go by its wall

.section __TEXT,__const
.p2align 3
Lsteps: .double 0, -1, 0,  0, 1, 0,  0, 0, -1,  0, 0, 1,  -1, 0, 0,  1, 0, 0
Leps:   .double 1.0e-7              ; calculateSupportBox
Lout:   .double 0.15                ; hanging_drop_position
.p2align 2
Lyaw:   .float 0, 0, 180, 0, 90, 270
Lpitch: .float 90, -90, 0, 0, 0, 0
Lto3:   .byte 3, 4, 2, 5            ; a painting's facing: south west north east
Lto2:   .byte 0, 0, 2, 0, 1, 3
; one behind the other, so not among the cstrings, which the linker sorts and merges
Lnames: .asciz "minecraft:item_frame"
        .asciz "minecraft:glow_item_frame"
        .asciz "minecraft:painting"
Lsounds:
        .asciz "minecraft:entity.item_frame.place"
        .asciz "minecraft:entity.item_frame.break"
        .asciz "minecraft:entity.item_frame.add_item"
        .asciz "minecraft:entity.item_frame.remove_item"
        .asciz "minecraft:entity.item_frame.rotate_item"
        .asciz "minecraft:entity.glow_item_frame.place"
        .asciz "minecraft:entity.glow_item_frame.break"
        .asciz "minecraft:entity.glow_item_frame.add_item"
        .asciz "minecraft:entity.glow_item_frame.remove_item"
        .asciz "minecraft:entity.glow_item_frame.rotate_item"
        .asciz "minecraft:entity.painting.place"
        .asciz "minecraft:entity.painting.break"
.set SO_PLACE, 0
.set SO_BREAK, 1
.set SO_ADD, 2
.set SO_REMOVE, 3
.set SO_ROTATE, 4
.set NSOUNDS, 12

.zerofill __DATA,__bss,hg,96,3
.set H_TYPES, 0                     ; u32[3] entity types
.set H_ITEMS, 12                    ; u32[3] items
.set H_SOUNDS, 24                   ; u32[12]
.set H_REPEATER, 72                 ; blocks
.set H_COMPARATOR, 76
.set H_BLAST, 80                    ; tag is_explosion
.set H_NVAR, 84                     ; entries of hv
.set H_NORDER, 88                   ; of hv_order
.zerofill __DATA,__bss,hv,MAXVAR*16,3       ; {cstr name, u32 width, u32 height} by id in the registry
.zerofill __DATA,__bss,hv_order,MAXVAR*4,2  ; ids of #minecraft:placeable as the tag lists them
.text
.p2align 2

; two words of x19's fields, which are out of ldp's reach
.macro LDW2 a, b, at
    ldr \a, [x19, #\at]
    ldr \b, [x19, #\at+4]
.endm
.macro STW2 a, b, at
    str \a, [x19, #\at]
    str \b, [x19, #\at+4]
.endm

; ================================================================ start

; _hang_init() -> 0, or -1 when the pack knows none of them. After _entsave_init, _snd_init and _survive_init
FN _hang_init
    ENTER 32+JV_SIZE+8
    ADR x19, hg
    CSTR x0, "item_frame glow_item_frame painting"
    ADR x1, _hang_nbt_read
    ADR x2, _hang_nbt_write
    mov w3, #4                      ; ESF_CHECKED
    bl _entsave_register_named
    cbz w0, 8f
    ADR x20, Lnames
    mov x21, #0
1:  mov x0, x20
    bl _ent_find
    add x9, x19, #H_TYPES
    str w0, [x9, x21, lsl #2]
    tbnz w0, #31, 11f
    ADR x1, _hang_tick
    ADR x2, _hang_hurt
    mov x3, #0
    bl _ent_register
11: mov x0, x20
    bl _item_find
    add x9, x19, #H_ITEMS
    str w0, [x9, x21, lsl #2]
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add x21, x21, #1
    cmp x21, #3
    b.lo 1b
    ADR x20, Lsounds
    mov x21, #0
2:  mov x0, x20
    bl _snd_find
    add x9, x19, #H_SOUNDS
    str w0, [x9, x21, lsl #2]
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add x21, x21, #1
    cmp x21, #NSOUNDS
    b.lo 2b
    CSTR x0, "minecraft:repeater"
    bl _blk_find
    str w0, [x19, #H_REPEATER]
    CSTR x0, "minecraft:comparator"
    bl _blk_find
    str w0, [x19, #H_COMPARATOR]
    mov w0, #DMG_TAGS
    CSTR x1, "minecraft:is_explosion"
    bl _tag_find
    str w0, [x19, #H_BLAST]
    ADR x9, _blk_fx
    ADR x10, _hang_signal
    str x10, [x9, #8*FX_FRAME]
    ; the paintings there are, with their sizes
    ADR x20, hv
    mov w21, #0
3:  CSTR x0, "minecraft:painting_variant"
    mov w1, w21
    bl _reg_name
    cbz x0, 4f
    str x0, [x20]
    str xzr, [x20, #8]
    bl Lsized
    add x20, x20, #16
    add w21, w21, #1
    cmp w21, #MAXVAR
    b.lo 3b
4:  str w21, [x19, #H_NVAR]
    bl Lorder
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; Lsized(x0 cstr name, x20 its entry): width and height, 1..16 each, else it stays 0 by 0: skipped
Lsized:
    ENTER 128+JV_SIZE+8
    mov x3, x0
    str x3, [sp, #-16]!             ; "painting_variant/kebab"
    add x9, x3, #10                 ; after "minecraft:"
    str x9, [sp]
    add x0, sp, #16
    mov x1, #100
    CSTR x2, "painting_variant/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #104
    bl _json_file
    cbz x0, 9f
    mov x21, x0
.macro SIDE key, reg
    mov x0, x21
    ldr x1, [sp, #104]
    CSTR x2, "\key"
    add x3, sp, #128
    bl _json_find
    cmp w0, #1
    b.ne 9f
    add x0, sp, #128
    add x1, sp, #112
    bl _json_u64
    cbz w0, 9f
    ldr \reg, [sp, #112]
    sub x9, \reg, #1
    cmp x9, #16
    b.hs 9f
.endm
    SIDE "width", x22
    SIDE "height", x23
    stp w22, w23, [x20, #8]
9:  LEAVE

; Lorder(): the placeable ones in the order of the tag's file, or by id without one (SEC_RECDATA word 2: feat_eval.s)
Lorder:
    ENTER 16
    ADR x19, hg
    mov w0, #7
    CSTR x1, "minecraft:painting_variant#minecraft:placeable"
    bl _tag_find
    mov w20, w0
    tbnz w20, #31, 9f
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    mov x21, x0
    mov w23, #0                     ; how many the file lists, 0 ascending
    cbz x21, 1f
    ldr w9, [x21, #8]
    add x9, x21, x9, lsl #2
    ldr w10, [x9], #4
    cmp w20, w10
    b.hs 1f
    ldr w9, [x9, w20, uxtw #2]
    cbz w9, 1f
    add x22, x21, x9, lsl #2
    ldr w23, [x22], #4
1:  ADR x24, hv_order
    ldr w25, [x19, #H_NVAR]
    mov w26, #0                     ; found
    mov w27, #0                     ; looked at
2:  cbz w23, 3f
    cmp w27, w23
    b.hs 8f
    ldr w28, [x22, w27, uxtw #2]
    b 4f
3:  cmp w27, w25
    b.hs 8f
    mov w28, w27
    mov w0, w20
    mov w1, w28
    bl _tag_has
    cbz w0, 5f
4:  cmp w28, w25
    b.hs 5f
    cmp w26, #MAXVAR
    b.hs 8f
    ADR x9, hv
    add x9, x9, w28, uxtw #4
    ldr w9, [x9, #8]
    cbz w9, 5f
    str w28, [x24, w26, uxtw #2]
    add w26, w26, #1
5:  add w27, w27, #1
    b 2b
8:  str w26, [x19, #H_NORDER]
9:  LEAVE

; ================================================================ what and where

; Lkind(x0 const EN*) -> w0 HK_* or 0. Leaf, w9-w11
Lkind:
    ADR x9, hg
    ldr w10, [x0, #EN_TYPE]
    ldp w0, w11, [x9, #H_TYPES]
    cmp w10, w0
    b.eq 1f
    cmp w10, w11
    b.eq 2f
    ldr w11, [x9, #H_TYPES+8]
    cmp w10, w11
    mov w0, #HK_PAINTING
    csel w0, w0, wzr, eq
    ret
1:  mov w0, #HK_FRAME
    ret
2:  mov w0, #HK_GLOW
    ret

; _hang_framed(const EN*) -> w0 1 for an item frame or a glow item frame, a server's too. Leaf, w9-w11
FN _hang_framed
    mov x12, x30
    bl Lkind
    cmp w0, #HK_FRAME
    ccmp w0, #HK_GLOW, #4, ne
    cset w0, eq
    ret x12

; Lmapid(x0 const SK*) -> w0 1 and w1 the id when the stack has a map's
Lmapid:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #NV_SIZE
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    mov w9, #0
    b.le 1f
    CSTR x1, "minecraft:map_id"
    mov x2, sp
    bl _item_comp_get
    mov w9, #0
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w1, w0
    mov w9, #1
1:  mov w0, w9
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; Lbounds(x0 const EN*, x1 f64 out[6]): its box out of the HG words
Lbounds:
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lkind
    mov w21, w0
    fmov d8, #0.375                 ; half of its width and height
    cmp w21, #HK_PAINTING
    b.eq 1f
    add x0, x19, #EN_STACK
    bl Lmapid
    fmov d9, #0.5
    cmp w0, #0
    fcsel d8, d9, d8, ne            ; a map fills the block
1:  fmov d9, d8
    ldr w9, [x19, #HG_FACE]
    ADR x10, Lsteps
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldp d16, d17, [x10]
    ldr d18, [x10, #16]
    LDW2 w9, w10, HG_POS
    ldr w11, [x19, #HG_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #0.5
    fmov d7, #0.46875
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fmsub d0, d16, d7, d0
    fmsub d1, d17, d7, d1
    fmsub d2, d18, d7, d2
    cmp w21, #HK_PAINTING
    b.ne 3f
    LDW2 w9, w10, HG_SIZE
    tbnz w9, #0, 2f                 ; an even width: half a block to its left, which is (step z, -step x)
    fmadd d0, d18, d6, d0
    fmsub d2, d16, d6, d2
2:  tst w10, #1                     ; an even height: half a block up
    movi d7, #0
    fcsel d7, d7, d6, ne
    fadd d1, d1, d7
    scvtf d8, w9
    scvtf d9, w10
    fmul d8, d8, d6
    fmul d9, d9, d6
    ; thin along its step
3:  fmov d7, #0.125
    fmov d6, #0.25
    fmul d7, d7, d6                 ; 0.03125
    fcmp d16, #0.0
    fcsel d3, d8, d7, eq
    fcmp d17, #0.0
    fcsel d4, d9, d7, eq
    fcmp d18, #0.0
    fcsel d5, d8, d7, eq
    fsub d16, d0, d3
    fsub d17, d1, d4
    fsub d18, d2, d5
    fadd d3, d0, d3
    fadd d4, d1, d4
    fadd d5, d2, d5
    stp d16, d17, [x20]
    stp d18, d3, [x20, #16]
    stp d4, d5, [x20, #32]
    LEAVE

; _hang_refit(EN*): box, position and the way it looks, after HG_POS, HG_FACE, EN_STACK or HG_VARIANT changed. Also for a
; server's. A painting whose variant nobody knows counts as one by one
FN _hang_refit
    ENTER 48
    mov x19, x0
    bl Lkind
    cbz w0, 9f
    cmp w0, #HK_PAINTING
    b.ne 1f
    mov x9, #1
    movk x9, #1, lsl #32
    ldr x0, [x19, #HG_VARIANT]
    str x9, [x19, #HG_SIZE]
    cbz x0, 1f
    bl Lvariant
    cbz x0, 1f
    ldr x9, [x0, #8]
    str x9, [x19, #HG_SIZE]
1:  mov x0, x19
    mov x1, sp
    bl Lbounds
    fmov d6, #0.5
    ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    add x9, x19, #E_FROM
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ldr w9, [x19, #HG_FACE]
    ADR x10, Lyaw
    ldr s0, [x10, w9, uxtw #2]
    ADR x10, Lpitch
    ldr s1, [x10, w9, uxtw #2]
    stp s0, s1, [x19, #EN_YAW]
    stp s0, s0, [x19, #EN_HEADYAW]
    stp s0, s1, [x19, #EN_PYAW]
    stp s0, s0, [x19, #EN_PHEADYAW]
    mov x0, x19
    mov x1, sp
    bl _ent_set_box
9:  LEAVE

; Lvariant(x0 cstr, with or without "minecraft:") -> x0 its entry of hv or 0
Lvariant:
    ENTER
    mov x19, x0
    mov w1, #':'
    bl _strchr
    mov x20, #0
    mov w9, #10
    cmp x0, #0
    csel x20, x9, xzr, eq
    ADR x21, hv
    ADR x9, hg
    ldr w22, [x9, #H_NVAR]
1:  cbz w22, 8f
    ldr w9, [x21, #8]
    cbz w9, 2f
    ldr x0, [x21]
    add x0, x0, x20
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
2:  add x21, x21, #16
    sub w22, w22, #1
    b 1b
3:  mov x0, x21
    LEAVE
8:  mov x0, #0
    LEAVE
; Lvariant_nv(x0 const NV*, a string or not) -> the same
Lvariant_nv:
    ENTER 128
    mov x1, sp
    mov x2, #128
    bl _nbtr_str
    tbnz w0, #31, 8b
    mov x0, sp
    bl Lvariant
    LEAVE

; _hang_presets(w0 0 the placeable ones, 1 the others, u32 out[], w2 cap) -> w0 n: ids in the registry painting_variant for
; the creative inventory, small ones first: by area, then width, else as the registry has them. creative.rs
FN _hang_presets
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov w22, #0
    mov w23, #0
    ADR x24, hv
    ADR x9, hg
    ldr w25, [x9, #H_NVAR]
1:  cmp w23, w25
    b.hs 9f
    cmp w22, w21
    b.hs 9f
    add x26, x24, w23, uxtw #4
    ldp w9, w10, [x26, #8]
    cbz w9, 4f
    ADR x11, hg
    ldr w11, [x11, #H_NORDER]
    ADR x12, hv_order
    mov w13, #1
2:  cbz w11, 3f
    ldr w14, [x12], #4
    sub w11, w11, #1
    cmp w14, w23
    b.ne 2b
    mov w13, #0
3:  cmp w13, w19
    b.ne 4f
    mul w27, w9, w10                ; the key
    add w27, w9, w27, lsl #8
    mov w28, w22
31: cbz w28, 32f                    ; stays in order among equals
    sub w10, w28, #1
    ldr w11, [x20, w10, uxtw #2]
    add x12, x24, w11, uxtw #4
    ldp w13, w14, [x12, #8]
    mul w14, w13, w14
    add w14, w13, w14, lsl #8
    cmp w14, w27
    b.ls 32f
    str w11, [x20, w28, uxtw #2]
    mov w28, w10
    b 31b
32: str w23, [x20, w28, uxtw #2]
    add w22, w22, #1
4:  add w23, w23, #1
    b 1b
9:  mov w0, w22
    LEAVE

; _hang_variant(const SK*, u32 size[2]) -> x0 cstr name of the painting a stack is to become, or 0: for its tooltip
FN _hang_variant
    ENTER NV_SIZE
    mov x19, x1
    CSTR x1, "minecraft:painting/variant"
    mov x2, sp
    str wzr, [sp, #NV_TYPE]
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    bl Lvariant_nv
    cbz x0, 1f
    ldr x9, [x0, #8]
    str x9, [x19]
    ldr x0, [x0]
    LEAVE
1:  mov x0, #0
    LEAVE

; ================================================================ does it hold

; _hang_survives(const EN*) -> w0 1: HangingEntity.survives for its box as it is: no block in it, a solid block or a
; repeater or comparator behind all of it, nothing else hanging there. 1 as well while part of that is not loaded
.set SV_BOX, 0
.set SV_LO, 48                      ; i32[3] cells behind it
.set SV_HI, 60
.set SV_LIST, 80
.set SV_MAX, 64
FN _hang_survives
    ENTER SV_LIST+8*SV_MAX
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    bl Lkind
    mov w21, w0
    cmp w21, #HK_PAINTING
    b.eq 1f
    ldr w9, [x19, #HG_FIXED]
    cbnz w9, 8f
1:  ldr w9, [x19, #HG_FACE]
    ADR x10, Lsteps
    mov w11, #24
    umaddl x10, w9, w11, x10
    add x11, x19, #E_BOX
    mov x12, sp
    ADR x13, Leps
    ldr d7, [x13]
    fmov d6, #0.5
    mov x13, #0
2:  add x14, x11, x13, lsl #3
    ldr d0, [x14]
    ldr d1, [x14, #24]
    add x15, x12, x13, lsl #3
    str d0, [x15, #SV_BOX]
    str d1, [x15, #SV_BOX+24]
    ldr d2, [x10, x13, lsl #3]
    fmul d2, d2, d6
    fsub d0, d0, d2
    fsub d1, d1, d2
    fadd d0, d0, d7
    fsub d1, d1, d7
    fcvtms w9, d0
    add x15, x12, x13, lsl #2
    str w9, [x15, #SV_LO]
    fcvtms w9, d1
    str w9, [x15, #SV_HI]
    add x13, x13, #1
    cmp x13, #3
    b.lo 2b
    ; the columns behind it and the ones it is in
    ldr w9, [x19, #HG_FACE]
    mov w26, #0
    mov w27, #0
    cmp w9, #DW
    cneg w26, w26, eq
    ADR x10, Lsteps
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldr d0, [x10]
    fcvtzs w26, d0
    ldr d0, [x10, #16]
    fcvtzs w27, d0
    ldr w22, [sp, #SV_LO]
3:  ldr w23, [sp, #SV_LO+8]
4:  mov x0, x20
    mov w1, w22
    mov w2, w23
    bl _lvl_loaded
    cbz w0, 8f
    mov x0, x20
    add w1, w22, w26
    add w2, w23, w27
    bl _lvl_loaded
    cbz w0, 8f
    add w23, w23, #1
    ldr w9, [sp, #SV_HI+8]
    cmp w23, w9
    b.le 4b
    add w22, w22, #1
    ldr w9, [sp, #SV_HI]
    cmp w22, w9
    b.le 3b
    mov x0, x20
    mov x1, sp
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 9f
    ; every cell behind it
    ldr w22, [sp, #SV_LO]
5:  ldr w23, [sp, #SV_LO+4]
6:  ldr w24, [sp, #SV_LO+8]
7:  mov x0, x20
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    MOV32 w10, SF_LEGACYSOLID
    tst w9, w10
    b.ne 71f
    ldr w9, [x19, #HG_FACE]
    cmp w9, #DU
    b.ls 9f
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, hg
    ldp w11, w12, [x10, #H_REPEATER]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.ne 9f
71: add w24, w24, #1
    ldr w9, [sp, #SV_HI+8]
    cmp w24, w9
    b.le 7b
    add w23, w23, #1
    ldr w9, [sp, #SV_HI+4]
    cmp w23, w9
    b.le 6b
    add w22, w22, #1
    ldr w9, [sp, #SV_HI]
    cmp w22, w9
    b.le 5b
    ; canCoexist: a frame minds what looks the same way, a painting every painting and frames of its wall
    mov x0, x20
    mov x1, sp
    add x2, sp, #SV_LIST
    mov w3, #SV_MAX
    bl _ent_in_box
    mov w22, w0
    add x23, sp, #SV_LIST
10: cbz w22, 8f
    sub w22, w22, #1
    ldr x24, [x23], #8
    cmp x24, x19
    b.eq 10b
    ldr w9, [x24, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 10b
    mov x0, x24
    bl Lkind
    cbz w0, 10b
    cmp w0, #HK_PAINTING
    ccmp w21, #HK_PAINTING, #0, eq
    b.eq 9f
    ldr w9, [x24, #HG_FACE]
    ldr w10, [x19, #HG_FACE]
    cmp w9, w10
    b.ne 10b
9:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; ================================================================ placing

; Lsound(x19 EN*, w1 SO_*): at its middle. Lsound_of(x0 LVL*, w1 SO_*, w2 HK_*, d0-d2)
Lsound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov x0, x19
    bl Lkind
    mov w2, w0
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
Lsound_of:
    sub w2, w2, #1
    add w2, w2, w2, lsl #2
    add w1, w1, w2
    ADR x9, hg+H_SOUNDS
    ldr w1, [x9, w1, uxtw #2]
    tbnz w1, #31, 1f
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
1:  ret

; Lpick(x19 a new painting, x20 LVL*) -> w0 1: it has one of the largest variants that fit there (Painting.create)
Lpick:
    ENTER MAXVAR*4
    mov w21, #0                     ; fitting
    mov w22, #0                     ; the largest area
    mov w23, #0
    ADR x24, hv_order
1:  ADR x9, hg
    ldr w9, [x9, #H_NORDER]
    cmp w23, w9
    b.hs 3f
    ldr w25, [x24, w23, uxtw #2]
    add w23, w23, #1
    ADR x26, hv
    add x26, x26, w25, uxtw #4
    ldp w9, w10, [x26, #8]
    mul w27, w9, w10
    cmp w27, w22                    ; smaller than one that fits
    b.lo 1b
    ldr x9, [x26]
    str x9, [x19, #HG_VARIANT]
    mov x0, x19
    bl _hang_refit
    mov x0, x19
    bl _hang_survives
    cbz w0, 1b
    cmp w27, w22
    csel w21, wzr, w21, hi          ; a larger one: the others are out
    mov w22, w27
    mov x9, sp
    str w25, [x9, w21, uxtw #2]
    add w21, w21, #1
    b 1b
3:  mov w0, #0
    cbz w21, 9f
    add x0, x19, #EN_RNG
    mov w1, w21
    bl _lr_bound
    mov x9, sp
    ldr w25, [x9, w0, uxtw #2]
    ADR x9, hv
    add x9, x9, w25, uxtw #4
    ldr x9, [x9]
    str x9, [x19, #HG_VARIANT]
    mov x0, x19
    bl _hang_refit
    mov w0, #1
9:  LEAVE

; Lsays(x19 painting, x0 NV* a variant's name or nothing) -> w0 1, or 0 when that one does not fit there
Lsays:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lvariant_nv
    cbz x0, 1f
    ldr x9, [x0]
    str x9, [x19, #HG_VARIANT]
    mov x0, x19
    bl _hang_refit
    mov x0, x19
    ldp x29, x30, [sp], #16
    b _hang_survives
1:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret

; _hang_use_on(LVL*, PL*, SK*, const HT*) -> w0 0 the stack is none of ours; 1 it hangs there, one item is used up and the
; arm swings; 2 the click is over without that (HangingEntityItem.useOn, ItemFrameItem.mayPlace)
.set UO_NV, 0
.set UO_DATA, NV_SIZE
.set UO_POS, 2*NV_SIZE
FN _hang_use_on
    ENTER 2*NV_SIZE+16
    mov x20, x0
    mov x21, x1
    mov x22, x2
    ldr w9, [x22, #SK_COUNT]
    cmp w9, #0
    b.le 80f
    ldr w9, [x22, #SK_ITEM]
    ADR x10, hg+H_ITEMS
    mov x24, #0
1:  ldr w11, [x10, x24, lsl #2]
    cmp w9, w11
    b.eq 2f
    add x24, x24, #1
    cmp x24, #3
    b.lo 1b
80: mov w0, #0
    LEAVE
2:  ldr w25, [x3, #HT_FACE]
    ADR x10, Lsteps
    mov w11, #24
    umaddl x10, w25, w11, x10
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    fcvtzs w12, d0
    fcvtzs w13, d1
    fcvtzs w14, d2
    ldp w9, w10, [x3, #HT_X]
    ldr w11, [x3, #HT_Z]
    add w9, w9, w12
    add w10, w10, w13
    add w11, w11, w14
    stp w9, w10, [sp, #UO_POS]
    str w11, [sp, #UO_POS+8]
    cmp x24, #2
    b.eq 21f
    ldp w12, w13, [x20, #LVL_MINY]
    sub w12, w10, w12
    cmp w12, w13
    b.hs 82f                        ; outside the world's height
    b 22f
21: cmp w25, #DU
    b.ls 82f                        ; a painting on the floor
22: scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x20
    ADR x9, hg
    ldr w1, [x9, x24, lsl #2]
    bl _ent_spawn
    cbz x0, 82f
    mov x19, x0
    ldp w9, w10, [sp, #UO_POS]
    ldr w11, [sp, #UO_POS+8]
    STW2 w9, w10, HG_POS
    STW2 w11, w25, HG_POS+8
    fmov s0, #1.0
    str s0, [x19, #HG_CHANCE]
    cmp x24, #2
    b.ne 3f
    bl Lpick
    cbz w0, 81f
    mov x0, x22
    CSTR x1, "minecraft:painting/variant"
    add x2, sp, #UO_NV
    bl _item_comp_get
    cbz w0, 3f
    add x0, sp, #UO_NV
    bl Lsays
    cbz w0, 81f
3:  mov x0, x19
    mov x1, x22
    bl _name_from_item
    mov x0, x22
    CSTR x1, "minecraft:entity_data"
    add x2, sp, #UO_DATA
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 4f
    cmp x24, #2
    b.eq 31f
    mov x0, x19
    bl _hang_refit
    mov x0, x19
    add x1, sp, #UO_DATA
    bl Lread
    b 32f
31: add x0, sp, #UO_NV
    add x1, sp, #UO_DATA
    CSTR x2, "variant"
    bl _nbtr_get
    cbz w0, 32f
    add x0, sp, #UO_NV
    bl Lsays
    cbz w0, 81f
32: add x0, sp, #UO_DATA
    bl Lother_tags
4:  cmp x24, #2
    b.eq 5f
    mov x0, x19
    bl _hang_refit
    mov x0, x19
    bl _hang_survives
    cbz w0, 81f
5:  mov w1, #SO_PLACE
    bl Lsound
    mov w1, #GE_entity_place
    mov x2, #1
    bl Levent
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x22
    mov w1, #1
    bl _item_consume
    mov w0, #1
    LEAVE
    ; it does not hold: CONSUME, which ItemStack.useOn still counts as a use
81: mov x0, x19
    bl _ent_forget
    ldr w0, [x22, #SK_ITEM]
    bl _stat_used
82: mov w0, #2
    LEAVE

; Levent(x19 EN*, w1 GE_, x2 who: 0, 1 the player, EN*): at its middle
Levent:
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
Levent_at:
    mov x3, #0
    mov w4, #-1
    b _ge_post

; Lother_tags(x19 EN*, x0 const NV *entity_data): what no field here is for stays with the entity as it came (TypedEntityData.
; loadInto): Tags, data, CustomName, and the flags every entity has
.set OT_NI, 0
.set OT_NV, NI_SIZE
.set OT_KEY, NI_SIZE+NV_SIZE
Lother_tags:
    ENTER NI_SIZE+NV_SIZE+64
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #OT_NV
    bl _nbtr_next
    cbz w0, 9f
    ldr x10, [sp, #OT_NV+NV_KEY]    ; behind its length
    ldrh w11, [x10, #-2]
    rev16 w11, w11
    cmp w11, #63
    b.hi 1b
    add x12, sp, #OT_KEY
    strb wzr, [x12, w11, uxtw]
2:  cbz w11, 3f
    sub w11, w11, #1
    ldrb w13, [x10, w11, uxtw]
    strb w13, [x12, w11, uxtw]
    b 2b
.macro KEYIS text, to
    add x0, sp, #OT_KEY
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \to
.endm
3:  KEYIS "id", 1b
    KEYIS "UUID", 1b
    KEYIS "Item", 1b                ; EN_STACK
    KEYIS "CustomName", 4f
    KEYIS "Invulnerable", 5f
    KEYIS "Silent", 6f
    KEYIS "Glowing", 7f
    mov x0, x19
    add x1, sp, #OT_KEY
    add x2, sp, #OT_NV
    bl _entsave_tag
    b 1b
4:  mov x0, x19
    add x1, sp, #OT_NV
    bl _name_set
    b 1b
5:  bl Lflag_nv
    ldr w9, [x19, #E_PF]
    bfi w9, w0, #10, #1             ; PF_INVULN
    str w9, [x19, #E_PF]
    b 1b
6:  bl Lflag_nv
    ldr w9, [x19, #E_PF]
    bfi w9, w0, #15, #1             ; PF_SILENT
    str w9, [x19, #E_PF]
    b 1b
7:  bl Lflag_nv
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w0, #14, #1             ; EF2_GLOWING
    str w9, [x19, #EN_FLAGS]
    b 1b
9:  LEAVE
Lflag_nv:                           ; of Lother_tags' value
    add x0, sp, #OT_NV
    b Lbool

; ================================================================ a click on it

; _hang_use(EN*, IV*, const PL*) -> w0 -1 it does not hang; 0 nothing happened and the item has its own turn; 1 the click is
; used up (ItemFrame.interact). A painting takes no click
FN _hang_use
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lkind
    cbz w0, 8f
    cmp w0, #HK_PAINTING
    b.eq 9f
    ldr w9, [x19, #HG_FIXED]
    cbnz w9, 9f
    mov w23, #0                     ; the hand
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.gt 3f
    ldr w9, [x20, #IV_SELECTED]
    add x22, x20, x9, lsl #5
    mov x0, x22
    bl _item_empty
    cbz w0, 1f
    add x22, x20, #OFFHAND*SK_SIZE
    mov w23, #1
    mov x0, x22
    bl _item_empty
    cbnz w0, 9f
1:  mov x0, x22                     ; a map that follows more than 256 banners stays in the hand
    bl Lmapid
    cbz w0, 2f
    mov w0, w1
    bl _maps_crowded
    cbnz w0, 7f
2:  add x0, x19, #EN_STACK
    mov x1, x22
    bl _item_copy
    mov w9, #1
    str w9, [x19, #EN_STACK+SK_COUNT]
    mov x0, x19
    bl _hang_refit
    mov w1, #SO_ADD
    bl Lsound
    mov w24, #1
    b 4f
3:  mov w1, #SO_ROTATE
    bl Lsound
    ldr w9, [x19, #HG_TURN]
    add w9, w9, #1
    negs w10, w9                    ; remainder by 8 with its sign
    and w9, w9, #7
    and w10, w10, #7
    csneg w9, w9, w10, mi
    str w9, [x19, #HG_TURN]
    mov w24, #0
4:  bl Ltell
    mov w1, #GE_block_change
    mov x2, #1
    bl Levent
    cbz w24, 5f
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x22
    mov w1, #1
    bl _item_consume
5:  mov w0, w23
    bl _sv_swing
7:  mov w0, #1
    LEAVE
8:  mov w0, #-1
    LEAVE
9:  mov w0, #0
    LEAVE

; Ltell(x19 EN*): the comparators that read this frame look again (updateNeighbourForOutputSignal)
Ltell:
    ldr x0, [x19, #EN_LEVEL]
    LDW2 w1, w2, HG_POS
    ldr w3, [x19, #HG_POS+8]
    b _blk_contents

; _hang_signal(LVL*, w1 x, w2 y, w3 z, w4 facing) -> w0 0..8 of the one frame there that looks that way, -1 with none or
; more than one: FX_FRAME of _blk_fx. level_access.rs item_frame_analog_output
.set SG_MAX, 32
FN _hang_signal
    ENTER 64+8*SG_MAX
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x1, sp
    add x2, sp, #64
    mov w3, #SG_MAX
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #64
    mov w26, #-1
1:  cbz w24, 8f
    sub w24, w24, #1
    ldr x19, [x25], #8
    mov x0, x19
    bl Lkind
    sub w9, w0, #1
    cmp w9, #HK_GLOW
    b.hs 1b
    LDW2 w9, w10, HG_POS
    LDW2 w11, w12, HG_POS+8
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, w22, #0, eq
    ccmp w12, w23, #0, eq
    b.ne 1b
    tbz w26, #31, 7f                ; a second one
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    ldr w10, [x19, #HG_TURN]
    add w10, w10, #1
    cmp w9, #0
    csel w26, w10, wzr, gt
    bic w26, w26, w26, asr #31
    b 1b
7:  mov w26, #-1
8:  mov w0, w26
    LEAVE

; _hang_pick(const EN*, SK *out, empty) -> w0 1: pick block takes what a frame holds, else the frame with its name, or a
; painting without its variant (pick_entity.rs)
FN _hang_pick
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lkind
    cbz w0, 9f
    cmp w0, #HK_PAINTING
    b.eq 2f
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 1f
    mov x0, x20
    add x1, x19, #EN_STACK
    bl _item_copy
    b 8f
1:  mov x0, x20
    bl Litself
    b 8f
2:  mov x0, x20
    ADR x9, hg
    ldr w1, [x9, #H_ITEMS+8]
    mov w2, #1
    bl _item_set
8:  mov w0, #1
9:  LEAVE

; ================================================================ hits

; _hang_strike(EN*, const PL*) -> w0 0 it does not hang; 1 the hit was for it; 2 as well, and the attack's strength starts
; anew: it refused (melee.rs strike_painting, frames.rs strike_frame)
FN _hang_strike
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lkind
    cbz w0, 9f
    mov w21, w0
    ADR x9, _blk_fx                 ; BlockAttachedEntity.skipAttackInteraction: beyond the border nothing happens
    ldr x9, [x9, #8*FX_BORDER]
    cbz x9, 1f
    ldr x0, [x19, #EN_LEVEL]
    LDW2 w1, w2, HG_POS
    ldr w3, [x19, #HG_POS+8]
    blr x9
    cbz w0, 7f
1:  ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w22, eq
    cmp w21, #HK_PAINTING
    b.eq 2f
    ldr w9, [x19, #HG_FIXED]
    cbz w9, 2f
    cbz w22, 8f
    b 7f
2:  cbnz w22, 3f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.ne 8f
3:  mov x21, #1
    mov w20, #BF_PLAYER|BF_DIE
    orr w9, w20, #BF_CREATIVE
    cmp w22, #0
    csel w20, w9, w20, ne
    bl Lhit
7:  mov w0, #1
9:  LEAVE
8:  mov w0, #2
    LEAVE

; Lhit(x19 EN*, w20 BF_* without BF_WHOLE, x21 who): a frame gives its item first, then itself
Lhit:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl Lkind
    cmp w0, #HK_PAINTING
    b.eq 2f
    ldr w9, [x19, #HG_FIXED]
    cbnz w9, 1f
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.gt 3f
1:  orr w20, w20, #BF_WHOLE
3:  mov x22, x21
    ldp x29, x30, [sp], #16
    b Lframe_out
2:  ldp x29, x30, [sp], #16
    b Lpainting_out

; _hang_hurt(EN*, w1 damage type, s0, x2 who: EN*, 1 the player, 0) -> w0 1 it broke or gave its item: projectiles, blasts and
; /damage. hurtServer, projectile_hurts_frame_from, explosion_breaks_frames
FN _hang_hurt
    ENTER
    mov x19, x0
    mov w23, w1
    mov x21, x2
    bl Lkind
    mov w24, w0
    cbz w24, 9f
    mov w20, #BF_DIE
    ADR x25, _ent_g
    cmp x21, #1
    b.ne 1f
    ldr x9, [x25, #G_PLAYER]
    cbz x9, 1f
    orr w20, w20, #BF_PLAYER
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 1f
    orr w20, w20, #BF_CREATIVE
1:  mov w26, #0                     ; 1: a mob that may not grief
    cmp x21, #1
    b.ls 2f
    ldr x9, [x21, #EN_AI]
    cbz x9, 2f
    ldr w9, [x25, #G_GRIEF]
    cmp w9, #0
    cset w26, eq
2:  ADR x9, hg
    ldr w0, [x9, #H_BLAST]
    mov w1, w23
    bl _tag_has
    ldr w10, [x19, #HG_FIXED]
    cmp w24, #HK_PAINTING
    csel w10, wzr, w10, eq
    cbz w0, 4f
    ; a blast takes all of it, invulnerable or not. A fixed frame only gives way to a creative player's
    cbnz w26, 9f
    cmp w24, #HK_PAINTING
    b.eq 6f
    cbz w10, 3f
    tbz w20, #2, 9f
    orr w20, w20, #BF_WHOLE
    mov x22, x21
    bl Lframe_out
    b 8f
3:  mov w20, #BF_WHOLE|BF_DIE       ; its item falls whoever did it, and nobody is named for the change
    mov x22, #0
    bl Lframe_out
    b 8f
4:  ldr x9, [x25, #G_DMG]
    ldr w9, [x9, w23, uxtw #2]
    tbnz w9, #3, 5f                 ; DB_NOINVUL
    tbnz w20, #2, 5f
    cbnz w10, 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.ne 9f
5:  cbz w26, 7f
    cmp w24, #HK_PAINTING
    b.eq 9f
    cbnz w10, 9f                    ; mob_griefing is off: only what is in it may fall out
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 9f
7:  bl Lhit
    b 8f
6:  bl Lpainting_out
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _hang_lid(LVL*, const f64 box[6]): the lid of a shulker or its box opens through that box: what hangs there breaks, fixed
; frames stay (piston_push.rs lid_breaks_attached)
FN _hang_lid
    ENTER 8*SV_MAX
    mov x2, sp
    mov w3, #SV_MAX
    bl _ent_in_box
    mov w23, w0
    mov x24, sp
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr x19, [x24], #8
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED | EF2_REMOTE
    tst w9, w10
    b.ne 1b
    mov x0, x19
    bl Lkind
    cbz w0, 1b
    mov x21, #0
    mov x22, #0
    cmp w0, #HK_PAINTING
    mov w20, #BF_WHOLE|BF_DIE
    b.eq 2f
    ldr w9, [x19, #HG_FIXED]
    cbnz w9, 1b
    bl Lframe_out
    b 1b
2:  bl Lpainting_out
    b 1b
9:  LEAVE

; ================================================================ coming off

; Lframe_out(x19 EN*, w20 BF_*, x21 who killed it, x22 who changed it): what is in it, or all of it, comes off.
; After BF_WHOLE the entity is gone
.set FO_ITEM, 0
.set FO_SELF, SK_SIZE
.set FO_POS, 2*SK_SIZE
Lframe_out:
    ENTER 2*SK_SIZE+16
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    ldr x23, [x19, #EN_LEVEL]
    mov x0, x19
    bl Lkind
    mov w24, w0
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    LDW2 w9, w10, HG_POS
    LDW2 w11, w25, HG_POS+8
    stp w9, w10, [sp, #FO_POS]
    str w11, [sp, #FO_POS+8]
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    cset w26, gt                    ; it had something
    ldr w27, [x19, #HG_FIXED]
    ; ItemFrame.dropItem: a fixed one drops nothing
    cbnz w27, 3f
    ADR x9, _ie_nodrops
    ldr w28, [x9]                   ; entity_drops is off
    cbz w28, 1f
    tst w20, #BF_PLAYER
    b.ne 2f
1:  bl Lunframe
2:  cbnz w28, 3f
    and w9, w20, #BF_PLAYER|BF_CREATIVE
    cmp w9, #BF_PLAYER|BF_CREATIVE
    b.eq 3f
    tbz w20, #0, 21f
    add x0, sp, #FO_SELF
    bl Litself
21: cbz w26, 3f
    add x0, x19, #EN_RNG
    bl _lr_float
    ldr s1, [x19, #HG_CHANCE]
    fcmp s0, s1
    b.pl 3f
    add x0, sp, #FO_ITEM
    add x1, x19, #EN_STACK
    bl _item_copy
3:  tbz w20, #0, 5f
    tbz w20, #3, 4f                 ; BF_DIE
    mov w1, #GE_entity_die
    mov x2, x21
    bl Levent
4:  mov w1, #SO_BREAK
    bl Lsound
    mov x0, x19
    bl _ent_remove
    b 6f
5:  add x0, x19, #EN_STACK
    bl _item_clear
    mov x0, x19
    bl _hang_refit
6:  cbnz w27, 7f
    cbz w26, 7f
    mov x0, x23
    ldp w1, w2, [sp, #FO_POS]
    ldr w3, [sp, #FO_POS+8]
    bl _blk_contents
7:  add x0, sp, #FO_SELF
    bl Lfall
    add x0, sp, #FO_ITEM
    bl Lfall
    mov x0, x23
    mov w1, #GE_block_change
    mov x2, x22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Levent_at
    tbnz w20, #0, 9f
    mov x0, x23
    mov w1, #SO_REMOVE
    mov w2, w24
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound_of
9:  LEAVE

; Lpainting_out(x19 EN*, w20 BF_*, x21 who): Painting.dropItem after its end. Without entity_drops not even the sound
Lpainting_out:
    ENTER SK_SIZE
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr x23, [x19, #EN_LEVEL]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldr w25, [x19, #HG_FACE]
    tbnz w20, #2, 1f
    mov x0, sp
    bl Litself
1:  tbz w20, #3, 2f
    mov w1, #GE_entity_die
    mov x2, x21
    bl Levent
2:  mov x0, x19
    bl _ent_remove
    ADR x9, _ie_nodrops
    ldr w9, [x9]
    cbnz w9, 3f
    mov x0, x23
    mov w1, #SO_BREAK
    mov w2, #HK_PAINTING
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound_of
    mov x0, sp
    bl Lfall
3:  mov x0, sp
    bl _item_clear
    LEAVE

; Lfall(x0 SK*, x23 LVL*, d8-d10 the middle, w25 facing): HangingEntity.spawnAtLocation, and the stack is let go. A frame on
; the ceiling drops it a quarter lower
Lfall:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    ldr w9, [x1, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    ADR x10, Lsteps
    mov w11, #24
    umaddl x10, w25, w11, x10
    ldr d3, [x10]
    ldr d4, [x10, #16]
    ADR x9, Lout
    ldr d5, [x9]
    fmul d3, d3, d5
    fmul d4, d4, d5
    fadd d0, d8, d3
    fadd d2, d10, d4
    fmov d1, d9
    fmov d5, #0.25
    fsub d5, d9, d5
    cmp w25, #0
    fcsel d1, d5, d1, eq
    mov x0, x23
    bl _ent_drop
    ldr x0, [sp, #16]
    bl _item_clear
1:  ldp x29, x30, [sp], #32
    ret

; Litself(x19 EN*, x0 SK *out, empty): it as an item, with its name
Litself:
    ENTER NW_SIZE+NV_SIZE
    mov x20, x0
    mov x0, x19
    bl Lkind
    ADR x9, hg+H_ITEMS-4
    ldr w1, [x9, w0, uxtw #2]
    tbnz w1, #31, 9f
    mov x0, x20
    mov w2, #1
    bl _item_set
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NAMED
    b.eq 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:custom_name"
    mov x2, x19
    bl _name_put
    mov x0, sp
    bl _nbtw_end
    ldp x1, x2, [sp, #NW_BUF]
    add x0, sp, #NW_SIZE
    bl _nbtr_root
    cbz w0, 1f
    mov x0, x20
    add x1, sp, #NW_SIZE
    bl _item_comp_set
1:  mov x0, sp
    bl _nbtw_free
9:  LEAVE

; Lunframe(x19 EN*): the map in it forgets this frame (ItemFrame.removeFramedMap)
Lunframe:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_STACK
    bl Lmapid
    cbz w0, 1f
    mov w0, w1
    add x1, x19, #HG_POS
    ldr w2, [x19, #EN_ID]
    bl _maps_unframed
1:  ldp x29, x30, [sp], #16
    ret

; _hang_tick(EN*): BlockAttachedEntity.tick. It never moves; every hundredth tick it feels for its wall
FN _hang_tick
    ENTER
    mov x19, x0
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x20, #LVL_MINY]        ; Entity.checkBelowWorld
    sub w9, w9, #64
    scvtf d0, w9
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.mi 5f
    ldr w9, [x19, #HG_CHECK]
    add w9, w9, #1
    cmp w9, #100
    csel w9, wzr, w9, hs
    str w9, [x19, #HG_CHECK]
    cbnz w9, 9f
    mov x0, x19
    bl _hang_survives
    cbnz w0, 9f
    mov x21, #0
    mov x22, #0
    mov x0, x19
    bl Lkind
    cmp w0, #HK_PAINTING
    mov w20, #BF_WHOLE
    b.eq 1f
    bl Lframe_out
    LEAVE
1:  bl Lpainting_out
    LEAVE
5:  mov x0, x19                     ; below the world: gone, without a sound
    bl Lkind
    cmp w0, #HK_PAINTING
    cset w21, eq
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    cset w22, gt
    LDW2 w23, w24, HG_POS
    ldr w25, [x19, #HG_POS+8]
    mov x0, x19
    bl _ent_remove
    cbnz w21, 9f
    cbz w22, 9f
    mov x0, x20
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _blk_contents
9:  LEAVE

; _hang_moved(EN*): somebody gave it another EN_POS (/tp): it hangs in the block that is in, wall or not until it next feels
; for one (BlockAttachedEntity.setPos, target.rs teleport_hanging). Nothing for the others
FN _hang_moved
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lkind
    cbz w0, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    STW2 w9, w10, HG_POS
    str w11, [x19, #HG_POS+8]
    mov x0, x19
    bl _hang_refit
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hang_killed(EN*): before /kill takes it away: the map in a frame forgets it (ItemFrame.onKilled). Nothing falls
FN _hang_killed
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lkind
    sub w9, w0, #1
    cmp w9, #HK_GLOW
    b.hs 1f
    bl Lunframe
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ its own tags: entity_nbt.rs, entity_nbt/hanging.rs

; Lbool(x0 const NV*) -> w0 1 when the number's byte is not 0
Lbool:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lbyte
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; Lbyte(x0 const NV*) -> w0 the number as a signed byte, 0 when it is none
Lbyte:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x0, #NV_TYPE]
    sub w9, w9, #1
    cmp w9, #6
    mov w10, #0
    b.hs 1f
    bl _nbtr_int
    sxtb w10, w0
1:  mov w0, w10
    ldp x29, x30, [sp], #16
    ret
; Lget(x20 compound, x2 key) -> w0 type, the value is Lread's NV
Lget:
    add x0, sp, #0
    mov x1, x20
    b _nbtr_get

; _hang_nbt_read(EN*, const NV *compound) -> w0 1: what is missing is at its default. A frame with something in it is heard
FN _hang_nbt_read
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    fmov s0, #1.0
    str s0, [x19, #HG_CHANCE]
    bl Lread
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 1f
    mov w1, #SO_ADD
    bl Lsound
1:  mov w0, #1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lread(EN*, const NV *compound): the tags that are there go into its fields, then it is fitted. The block is block_pos when
; that is less than 16 away from the one Pos is in
Lread:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl Lkind
    mov w21, w0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    CSTR x2, "block_pos"
    bl Lget
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #TAG_INTS
    ccmp w9, #3, #0, eq
    b.ne 1f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    sxtw x13, w10
    sxtw x14, w11
    sxtw x15, w12
    sub x13, x13, w22, sxtw
    sub x14, x14, w23, sxtw
    sub x15, x15, w24, sxtw
    scvtf d0, x13
    scvtf d1, x14
    scvtf d2, x15
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    MOV64 x9, 0x4070000000000000    ; 256
    fmov d1, x9
    fcmp d0, d1
    b.pl 1f
    mov w22, w10
    mov w23, w11
    mov w24, w12
1:  STW2 w22, w23, HG_POS
    str w24, [x19, #HG_POS+8]
    cmp w21, #HK_PAINTING
    b.eq 5f

    CSTR x2, "Facing"
    bl Lget
    cbz w0, 2f
    mov x0, sp
    bl Lbyte
    cmp w0, #0                      ; abs(value % 6)
    cneg w0, w0, mi
    mov w9, #6
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    str w0, [x19, #HG_FACE]
2:  CSTR x2, "ItemRotation"
    bl Lget
    cbz w0, 3f
    mov x0, sp
    bl Lbyte
    negs w10, w0
    and w9, w0, #7
    and w10, w10, #7
    csneg w9, w9, w10, mi
    str w9, [x19, #HG_TURN]
3:  CSTR x2, "ItemDropChance"
    bl Lget
    sub w9, w0, #1
    cmp w9, #6
    b.hs 31f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #HG_CHANCE]
31: CSTR x2, "Fixed"
    bl Lget
    cbz w0, 32f
    mov x0, sp
    bl Lbool
    str w0, [x19, #HG_FIXED]
32: CSTR x2, "Invisible"
    bl Lget
    cbz w0, 33f
    mov x0, sp
    bl Lbool
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w0, #13, #1             ; EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
33: CSTR x2, "Item"
    bl Lget
    cbz w0, 8f
    add x0, x19, #EN_STACK
    mov x1, sp
    bl _item_nbt_read
    cbz w0, 8f
    mov w9, #1
    str w9, [x19, #EN_STACK+SK_COUNT]
    b 8f

5:  CSTR x2, "facing"
    bl Lget
    mov w9, #0
    cbz w0, 6f
    mov x0, sp
    bl Lbyte
    cmp w0, #0
    cneg w0, w0, mi
    and w9, w0, #3
6:  ADR x10, Lto3
    ldrb w9, [x10, w9, uxtw]
    str w9, [x19, #HG_FACE]
    str wzr, [sp, #NV_TYPE]
    CSTR x2, "variant"
    bl Lget
    cbz w0, 7f
    mov x0, sp
    bl Lvariant_nv
    cbnz x0, 71f
7:  ADR x0, hv                      ; VariantUtils.getAny: the first of the registry
71: ldr x9, [x0]
    str x9, [x19, #HG_VARIANT]
8:  mov x0, x19
    bl _hang_refit
    LEAVE

; _hang_nbt_write(const EN*, NW*)
FN _hang_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lkind
    mov w21, w0
    mov x0, x20
    CSTR x1, "block_pos"
    add x2, x19, #HG_POS
    mov w3, #3
    bl _nbtw_ints
    ldr w22, [x19, #HG_FACE]
    cmp w21, #HK_PAINTING
    b.eq 5f
.macro BYTE key, v
    mov x2, \v
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_byte
.endm
    BYTE "Facing", x22
    ldrsw x9, [x19, #HG_TURN]
    BYTE "ItemRotation", x9
    ldr s0, [x19, #HG_CHANCE]
    mov x0, x20
    CSTR x1, "ItemDropChance"
    bl _nbtw_float
    ldr w9, [x19, #EN_FLAGS]
    ubfx x9, x9, #13, #1            ; EF2_INVISIBLE
    BYTE "Invisible", x9
    ldr w9, [x19, #HG_FIXED]
    BYTE "Fixed", x9
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 1f
    mov x0, x20
    CSTR x1, "Item"
    add x2, x19, #EN_STACK
    bl _item_nbt_write
    b 9f
1:  mov x0, x19                     ; written only when there is one, so an old one must not come back
    CSTR x1, "Item"
    bl _entsave_untag
    b 9f
5:  ADR x9, Lto2
    ldrb w9, [x9, w22, uxtw]
    BYTE "facing", x9
    ldr x2, [x19, #HG_VARIANT]
    cbz x2, 9f
    mov x0, x20
    CSTR x1, "variant"
    bl _nbtw_string
9:  LEAVE

; ================================================================ modules that may not be there. In a section of their own,
; or the calls here would be bound to them at once
.section __TEXT,__fallback,regular,pure_instructions
    nop
.macro WEAK0 name
.globl \name
.weak_definition \name
.p2align 2
\name:
    mov w0, #0
    ret
.endm
    WEAK0 _maps_crowded             ; maps.s: (w0 map id) -> 1 when it follows more than 256 markers
    WEAK0 _maps_unframed            ; (w0 map id, const i32 pos[3], w2 network id of the frame): its marker goes
    WEAK0 _sv_swing
.text
.endif
