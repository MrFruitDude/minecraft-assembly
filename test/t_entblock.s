; entmodel.s: skulls, banners, decorated pots, conduits, books and golem statues as blocks, against test/block_ref.py
; (places, texels, colours and which texture, quad by quad).
;   python3 -I test/block_ref.py entity-models.json game.jar build/t_entmodel/blocks.bin
;   MCASM_MINECRAFT_DIR=... TN=entblock tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
; as in nbt.s
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_PTR, 0      ; payload: first element of strings, arrays and lists, first entry of a compound
.set NV_TYPE, 16
.set NV_COUNT, 20   ; bytes of a string, elements of an array or list
.set NV_KEY, 32     ; not NUL-terminated; NULL for list elements
.set NV_SIZE, 48
.set CA_NBT, 112
.set CA_QUADS, 116
.set CA_MODE, 120
.set CA_TICKS, 124
.set CA_POS, 128
.set CA_TIME, 144
.set CA_SIZE, 160
.set Q_UV, 48
.set Q_COLOR, 80
.set Q_TEX, 84
.set Q_SIZE, 88
.set TX_SIZE, 16                        ; f32 u, v of its corner in texels, u32 layer, u32 used
.set TX_N, 64
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,be,256,4
.zerofill __DATA,__bss,level,65536,4
.zerofill __DATA,__bss,player,65536,4
.zerofill __DATA,__bss,raw,65536,4
.zerofill __DATA,__bss,tex,TX_N*TX_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,prey,EN_SIZE,4
.zerofill __DATA,__bss,nv,NV_SIZE,3
.zerofill __DATA,__bss,now,8,3          ; the case
.zerofill __DATA,__bss,worst,4,2
.section __TEXT,__const
.p2align 3
cam: .double 0.3, 2.1, -0.4
near_by: .double 1.7, 0.5, -0.8         ; from the middle of the table
g_pos: .double 2.5, 1.25, 2.25          ; a guardian now, and the way it came
g_way: .double 0.5, -0.25, 0.25
p_way: .double 1, 0.5, -1               ; its target's
prey_h: .float 1.4
emc: .float 30, 20, 12, 7
     .long 0
eps: .float 0.0003
eps_uv: .float 0.04                       ; entmodel.s pulls each corner in by 1/64 texel
page: .float 2048
.text
; the level around a conduit: 5 water and a whole frame, 6 water and one ring of 16, else air
FN _world_get_block
    ENTER
    ADR x9, now
    ldr x9, [x9]
    ldr w10, [x9, #CA_MODE]
    ldp w11, w12, [x9, #CA_POS]
    ldr w13, [x9, #CA_POS+8]
    subs w0, w0, w11
    cneg w0, w0, mi
    subs w1, w1, w12
    cneg w1, w1, mi
    subs w14, w2, w13
    cneg w2, w14, mi
    cmp w0, w1
    csel w3, w0, w1, hi
    cmp w3, w2
    csel w4, w3, w2, hi
    CSTR x0, "minecraft:air"
    cmp w10, #5
    b.lo 1f
    CSTR x0, "minecraft:water"
    cmp w4, #1
    b.ls 1f
    CSTR x0, "minecraft:prismarine"
    cmp w10, #5
    b.eq 1f
    CSTR x9, "minecraft:stone"
    cmp w2, #0
    csel x0, x0, x9, eq
1:  bl _st_find
    LEAVE

; hang(x19 case): a frame or a painting in ent
hang:
    ENTER
    ADR x20, ent
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x19
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    mov w9, #EF2_ALIVE
    ldr w21, [x19, #CA_TIME]
    tst w21, #1<<10
    mov w10, #EF2_INVISIBLE
    csel w10, w10, wzr, ne
    orr w9, w9, w10
    str w9, [x20, #EN_FLAGS]
    fmov d0, #2.0                   ; not where it hangs: the block counts
    fmov d1, #1.5
    stp d0, d1, [x20, #EN_POS]
    str d0, [x20, #EN_POS+16]
    stp d0, d1, [x20, #EN_PREV]
    str d0, [x20, #EN_PREV+16]
    add x10, x20, #EN_DATA0
    ldr d0, [x19, #CA_POS]
    str d0, [x10]
    ldr w9, [x19, #CA_POS+8]
    ldr w11, [x19, #CA_TICKS]
    stp w9, w11, [x10, #8]
    add x9, x19, #CA_SIZE
    str x9, [x10, #16]              ; the painting's name
    ldr w9, [x19, #CA_MODE]
    cmp w9, #11
    b.eq 9f
    sxtb w9, w21
    str w9, [x10, #16]
    tbz w21, #8, 1f
    CSTR x0, "minecraft:oak_stairs"
    bl _item_find
    mov w9, #1
    add x10, x20, #EN_STACK
    stp w0, w9, [x10]
1:  tbz w21, #9, 9f
    CSTR x0, "minecraft:filled_map"
    bl _item_find
    mov w9, #1
    add x10, x20, #EN_STACK
    stp w0, w9, [x10]
    ADR x1, nv
    ADR x9, k_map
    ADR x10, k_map_end
    stp x9, x10, [x1, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    add x0, x20, #EN_STACK
    CKCALL _item_comp_set
9:  LEAVE

; aim(x19 case): a guardian that nobody sees with its beam on the player or on prey. HD_B and HD_FLAGS as in hostile.s
aim:
    ENTER
    ADR x20, ent
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x19
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    mov w9, #EF2_ALIVE|EF2_INVISIBLE
    str w9, [x20, #EN_FLAGS]
    ADR x9, g_pos
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    ext v3.16b, v1.16b, v2.16b, #8  ; the way
    ldr d4, [x9, #40]
    fsub v3.2d, v0.2d, v3.2d
    fsub d4, d1, d4
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    stur q3, [x20, #EN_PREV]
    str d4, [x20, #EN_PREV+16]
    ldr w9, [x19, #CA_TICKS]
    mov w10, #1
    add x11, x20, #EN_DATA0
    stp w9, w10, [x11, #4]
    ADR x21, prey
    ADR x22, player
    ldr w23, [x19, #CA_TIME]
    add x11, x21, #EN_POS
    add x12, x21, #EN_PREV
    add x13, x22, #PL_POS
    add x14, x22, #PL_PREV
    cmp w23, #0
    csel x11, x11, x13, eq
    csel x12, x12, x14, eq
    mov w9, #1
    csel x9, x21, x9, eq
    str x9, [x20, #EN_TARGET]
    ADR x9, prey_h
    ldr w9, [x9]
    str w9, [x21, #EN_HEIGHT]
    mov w9, #PF_SNEAK
    cmp w23, #2
    csel w9, w9, wzr, eq
    mov w10, #1<<25                 ; PF_LOW of player.s, see PLHEIGHT
    cmp w23, #3
    csel w9, w10, w9, eq
    str w9, [x22, #PL_FLAGS]
    ADR x15, p_way
    mov w9, #0
1:  add x10, x19, x9, lsl #2
    ldr s0, [x10, #CA_POS]
    sshll v0.2d, v0.2s, #0
    scvtf d0, d0
    ldr d1, [x15, x9, lsl #3]
    fsub d1, d0, d1
    str d0, [x11, x9, lsl #3]
    str d1, [x12, x9, lsl #3]
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
    mov x0, x22
    CKCALL _entm_be_tick
    LEAVE

; build() -> w0 quads, at partial tick 0.5
build:
    stp x29, x30, [sp, #-16]!
    ADR x9, now
    ldr x9, [x9]
    ldr w9, [x9, #CA_MODE]
    cmp w9, #9
    b.lo 1f
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build
    ldp x29, x30, [sp], #16
    ret
1:
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, be
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build_be
    ldp x29, x30, [sp], #16
    ret

; setup(x19 case): the block, its NBT, the clock, and its ticks
setup:
    ENTER
    ADR x9, now
    str x19, [x9]
    CKCALL _entm_be_clear
    ldr w9, [x19, #CA_MODE]
    cmp w9, #9
    b.lo 0f
    cmp w9, #12
    b.eq 1f
    bl hang
    LEAVE
1:  bl aim
    LEAVE
0:  ADR x20, be
    ADR x21, level
    mov x0, x19
    bl _st_find
    str w0, [x20, #BE_STATE]
    ldr d0, [x19, #CA_POS]
    str d0, [x20, #BE_POS]
    ldr w9, [x19, #CA_POS+8]
    str w9, [x20, #BE_POS+8]
    str x21, [x20, #BE_LEVEL]
    str xzr, [x20, #BE_RAW]
    ldr w2, [x19, #CA_NBT]
    cbz w2, 1f
    ADR x0, raw
    str x0, [x20, #BE_RAW]
    str x2, [x0], #8
    add x1, x19, #CA_SIZE
    bl _memcpy
1:  ldr x9, [x19, #CA_TIME]
    str x9, [x21, #LVL_TIME]
    ldr w22, [x19, #CA_MODE]
    sub w9, w22, #2
    cmp w9, #1
    b.hi 2f
    ldr w0, [x20, #BE_STATE]        ; a pot that was touched
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    add x0, x20, #BE_POS
    mov w2, #1
    sub w3, w22, #2
    CKCALL _entm_block_event
    CHECK "the pot takes its event", x22
2:  mov x23, #0
    cmp w22, #7
    b.ne 4f
    ADR x23, player
    ADR x9, near_by
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp w10, w11, [x19, #CA_POS]
    ldr w12, [x19, #CA_POS+8]
    fmov d6, #0.5
    scvtf d3, w10
    scvtf d4, w11
    scvtf d5, w12
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x23, #PL_POS]
    str d2, [x23, #PL_POS+16]
4:  ldr w24, [x19, #CA_TICKS]
5:  cbz w24, 6f
    bl build                        ; what is not looked at is forgotten
    ldr x9, [x21, #LVL_TIME]
    add x9, x9, #1
    str x9, [x21, #LVL_TIME]
    mov x0, x23
    CKCALL _entm_be_tick
    sub w24, w24, #1
    b 5b
6:  LEAVE

; quad(x0 expected, x1 EV[4]) -> w0 0 or what differs: 1 place, 2 texels, 4 colour, 8 layer
quad:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w0, #0
    ldr w9, [x19, #Q_TEX]
    mov w22, w9
    cmp w9, #255
    csel w9, w9, wzr, ne
    ADR x21, tex
    add x21, x21, x9, lsl #4
    ADR x9, eps
    ldp s16, s17, [x9]
    ldr s18, [x9, #8]
    ADR x10, worst
    ldr s19, [x10]
    cmp w22, #255
    b.eq anywhere
    ldr w9, [x21, #12]
    cbnz w9, 1f
    mov w9, #1                      ; the first with this texture says where it lies
    str w9, [x21, #12]
    ldp s0, s1, [x20, #EV_U]
    ldp s2, s3, [x19, #Q_UV]
    fnmsub s0, s0, s18, s2
    fnmsub s1, s1, s18, s3
    stp s0, s1, [x21]
    ldr w9, [x20, #EV_LAYER]
    str w9, [x21, #8]
1:  mov w11, #0
2:  mov w12, #12
    umaddl x13, w11, w12, x19
    ldp s0, s1, [x13]
    ldr s2, [x13, #8]
    add x14, x20, x11, lsl #5
    ldp s3, s4, [x14, #EV_X]
    ldr s5, [x14, #EV_Z]
    fabd s0, s0, s3
    fabd s1, s1, s4
    fabd s2, s2, s5
    fmax s0, s0, s1
    fmax s0, s0, s2
    fmax s19, s19, s0
    fcmp s0, s16
    orr w12, w0, #1
    csel w0, w0, w12, ls
    add x13, x19, x11, lsl #3
    ldp s0, s1, [x13, #Q_UV]
    ldp s2, s3, [x21]
    fadd s0, s0, s2
    fadd s1, s1, s3
    ldp s3, s4, [x14, #EV_U]
    fmul s3, s3, s18
    fmul s4, s4, s18
    fabd s0, s0, s3
    fabd s1, s1, s4
    fmax s0, s0, s1
    fcmp s0, s17
    orr w12, w0, #2
    csel w0, w0, w12, ls
    ldr w12, [x14, #EV_LAYER]
    ldr w13, [x21, #8]
    cmp w12, w13
    orr w12, w0, #8
    csel w0, w0, w12, eq
    ldr s0, [x14, #EV_COLOR]        ; one off is rounding
    ldr s1, [x19, #Q_COLOR]
    uabd v0.8b, v0.8b, v1.8b
    movi d1, #0
    ins v1.s[0], v0.s[0]
    umaxv b0, v1.8b
    umov w12, v0.b[0]
    cmp w12, #1
    orr w12, w0, #4
    csel w0, w0, w12, ls
3:  add w11, w11, #1
    cmp w11, #4
    b.lo 2b
    str s19, [x10]
    LEAVE

; in quad: a face of an item. One of those from x20 on or up to 16 before has these corners, from any of them on
anywhere:
    sub x20, x20, #16*4*EV_SIZE
    ADR x9, verts
    cmp x20, x9
    csel x20, x20, x9, hi
    mov w10, #0
1:  mov w11, #0                     ; the first corner
2:  mov w12, #0
3:  mov w13, #12
    umaddl x13, w12, w13, x19
    add w14, w11, w12
    and w14, w14, #3
    add x14, x20, x14, lsl #5
    ldp s0, s1, [x13]
    ldr s2, [x13, #8]
    ldp s3, s4, [x14]
    ldr s5, [x14, #8]
    fabd s0, s0, s3
    fabd s1, s1, s4
    fabd s2, s2, s5
    fmax s0, s0, s1
    fmax s0, s0, s2
    fcmp s0, s16
    b.hi 4f
    add w12, w12, #1
    cmp w12, #4
    b.lo 3b
    mov w0, #0
    LEAVE
4:  add w11, w11, #1
    cmp w11, #4
    b.lo 2b
    add x20, x20, #4*EV_SIZE
    add w10, w10, #1
    cmp w10, #32
    b.lo 1b
    mov w0, #1
    LEAVE

; apart() -> w0 1 when no two textures of this case lie at the same place
apart:
    ADR x9, tex
    mov w0, #1
    mov w10, #0
1:  add x11, x9, x10, lsl #4
    ldr w12, [x11, #12]
    cbz w12, 4f
    add w13, w10, #1
2:  cmp w13, #TX_N
    b.hs 4f
    add x14, x9, x13, lsl #4
    ldr w12, [x14, #12]
    cbz w12, 3f
    ldp s0, s1, [x11]
    ldp s2, s3, [x14]
    fabd s0, s0, s2
    fabd s1, s1, s3
    fmax s0, s0, s1
    fmov s1, #1.0
    fcmp s0, s1
    b.pl 3f
    ldr w15, [x11, #8]
    ldr w16, [x14, #8]
    cmp w15, w16
    csel w0, w0, wzr, ne
3:  add w13, w13, #1
    b 2b
4:  add w10, w10, #1
    cmp w10, #TX_N
    b.lo 1b
    ret

; ITEM name, components (0 none), layers: a stack dropped at 2, 1, 3. The quads are fixed + layers * each, and every
; layer has a texture of its own except for a pattern that is there twice
.macro NS t
    .byte 0, Ln2\@-Ln1\@
Ln1\@: .ascii "\t"
Ln2\@:
.endm
.macro PAT p, c
    .byte TAG_STRING
    NS "pattern"
    NS "minecraft:\p"
    .byte TAG_STRING
    NS "color"
    NS "\c"
    .byte 0
.endm
.section __TEXT,__const
k_two:  .byte TAG_LIST
    NS "minecraft:banner_patterns"
    .byte TAG_COMPOUND, 0, 0, 0, 2
    PAT creeper, black
    PAT border, red
    .byte 0
k_two_end:
k_base: .byte TAG_STRING
    NS "minecraft:base_color"
    NS "lime"
    .byte 0
k_base_end:
k_both: .byte TAG_STRING
    NS "minecraft:base_color"
    NS "lime"
    .byte TAG_LIST
    NS "minecraft:banner_patterns"
    .byte TAG_COMPOUND, 0, 0, 0, 1
    PAT globe, red
    .byte 0
k_both_end:
k_map:  .byte TAG_INT
    NS "minecraft:map_id"
    .byte 0, 0, 0, 5, 0
k_map_end:
k_pot:  .byte TAG_LIST
    NS "minecraft:pot_decorations"
    .byte TAG_STRING, 0, 0, 0, 4
    NS "minecraft:angler_pottery_sherd"
    NS "minecraft:brick"
    NS "minecraft:heart_pottery_sherd"
    NS "minecraft:skull_pottery_sherd"
    .byte 0
k_pot_end:
k_sharp: .byte TAG_COMPOUND
    NS "minecraft:enchantments"
    .byte TAG_INT
    NS "minecraft:unbreaking"
    .byte 0, 0, 0, 1, 0, 0
k_sharp_end:
.section __DATA,__const
.p2align 3
.macro GL name, equip, comp, some, all
    .section __TEXT,__cstring,cstring_literals
Li\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Li\@
.ifc \comp, none
    .quad 0, 0
.else
    .quad \comp, \comp\()_end
.endif
    .long \equip, \some, \all, 0
.endm
.set GL_ROW, 40
; what, EN_EQUIP slot of a zombie that wears it or -1 for a dropped stack, components, layer bit that some quads must
; have, 1 when all must
glints:
    GL diamond_sword, -1, none, 0, 0
    GL diamond_sword, -1, k_sharp, 1<<24, 1
    GL enchanted_golden_apple, -1, none, 1<<24, 1
    GL shield, -1, k_sharp, 1<<24, 1
    GL trident, -1, k_sharp, 1<<24, 1
    GL trident, 0, k_sharp, 1<<24, 0                ; in a hand it is a special model, dropped it is flat
    GL white_banner, -1, k_sharp, 0, 0              ; the special models but two never have it
    GL compass, -1, k_sharp, 1<<24, 1
    GL diamond_chestplate, 4, none, 0, 0
    GL diamond_chestplate, 4, k_sharp, 1<<25, 0
    GL leather_chestplate, 4, k_sharp, 1<<25, 0
glints_end:
.macro ITEM name, comp, fixed, each, layers, textures
    .section __TEXT,__cstring,cstring_literals
Li\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Li\@
.ifc \comp, none
    .quad 0, 0
.else
    .quad \comp, \comp\()_end
.endif
    .long \fixed, \each, \layers, \textures
.endm
.set IT_ROW, 40
items:
    ITEM shield, none, 0, 12, 1, 1          ; plate and handle
    ITEM shield, k_base, 0, 12, 2, 2        ; shield_base, base
    ITEM shield, k_two, 0, 12, 4, 4
    ITEM shield, k_both, 0, 12, 3, 3
    ITEM white_banner, none, 12, 6, 2, 2    ; pole and bar, the flag in banner_base and base
    ITEM white_banner, k_two, 12, 6, 4, 4
items_end:
.text
; drop(x0 cstr item, x1 components, x2 their end) -> w0 quads, x1 how many textures
drop:
    ENTER
    mov x21, x0
    mov x22, x1
    sub x23, x2, x1
    ADR x19, ent
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    fmov d0, #2.0
    fmov d1, #1.0
    fmov d2, #3.0
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov x0, x21
    bl _item_find
    mov w9, #1
    add x10, x19, #EN_STACK
    stp w0, w9, [x10]
    cbz x22, 1f
    ADR x1, nv
    add x9, x22, x23
    stp x22, x9, [x1, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    add x0, x19, #EN_STACK
    CKCALL _item_comp_set
1:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #0.5
    ADR x4, emc
    CKCALL _entm_build
    mov w24, w0
    ldr x0, [x19, #EN_STACK+SK_COMP]
    bl _item_comp_release
    ADR x9, verts                   ; textures lie on a grid of 64 texels: the cell of each quad's middle
    mov w10, #0
    mov w1, #0
    ADR x11, tex
    ADR x15, page
    ldr s7, [x15]
2:  cmp w10, w24
    b.hs 5f
    ldp s0, s1, [x9, #EV_U]
    ldp s2, s3, [x9, #2*EV_SIZE+EV_U]
    fadd s0, s0, s2
    fadd s1, s1, s3
    fmul s0, s0, s7
    fmul s1, s1, s7
    fcvtzu w12, s0
    fcvtzu w13, s1
    lsr w12, w12, #7
    lsr w13, w13, #7
    orr w12, w12, w13, lsl #8
    mov w14, #0
3:  cmp w14, w1
    b.hs 4f
    ldr w13, [x11, w14, uxtw #2]
    add w14, w14, #1
    cmp w13, w12
    b.ne 3b
    b 45f
4:  str w12, [x11, w1, uxtw #2]
    add w1, w1, #1
45: add x9, x9, #4*EV_SIZE
    add w10, w10, #1
    b 2b
5:  mov w0, w24
    LEAVE
test_items:
    ENTER 32
    ADR x19, items
    mov w20, #0
1:  ldp x0, x1, [x19]
    ldr x2, [x19, #16]
    bl drop
    mov w21, w0
    mov w22, w1
    ldp w9, w10, [x19, #24]
    ldp w11, w12, [x19, #32]
    madd w23, w10, w11, w9
    cmp w21, w23
    ccmp w22, w12, #0, eq
    b.eq 2f
    ldr x9, [x19]
    stp x9, x21, [sp]
    stp x23, x22, [sp, #16]
    CSTR x0, "  %s: %d quads, %d expected; %d textures\n"
    bl _printf
    ldr w12, [x19, #36]
2:  cmp w21, w23
    cset x0, eq
    CHECK "item: quads", x20
    ldr w12, [x19, #36]
    cmp w22, w12
    cset x0, eq
    CHECK "item: textures", x20
    add w20, w20, #1
    add x19, x19, #IT_ROW
    ADR x9, items_end
    cmp x19, x9
    b.lo 1b
    CSTR x0, "minecraft:decorated_pot"
    mov x1, #0
    mov x2, #0
    bl drop
    mov w21, w0
    mov w22, w1
    CSTR x0, "minecraft:decorated_pot"
    ADR x1, k_pot
    ADR x2, k_pot_end
    bl drop
    cmp w0, w21                     ; as many quads, but other pictures on the sides that are seen
    ccmp w21, #0, #4, eq
    cset w9, ne
    cmp w1, w22
    cset w0, hi
    and w0, w0, w9
    CHECK "item: pot with sherds", x0
    LEAVE

; wear(x0 cstr item, x1 components, x2 their end, w3 slot) -> w0 quads of a zombie with it
wear:
    ENTER
    mov x21, x0
    mov x22, x1
    sub x23, x2, x1
    mov w24, w3
    ADR x19, ent
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    fmov d0, #2.0
    fmov d1, #1.0
    stp d0, d1, [x19, #EN_POS]
    str d0, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d0, [x19, #EN_PREV+16]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov x0, x21
    bl _item_find
    mov w9, #1
    add x25, x19, #EN_EQUIP
    add x25, x25, x24, lsl #5
    stp w0, w9, [x25]
    cbz x22, 1f
    ADR x1, nv
    add x9, x22, x23
    stp x22, x9, [x1, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    mov x0, x25
    CKCALL _item_comp_set
1:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #0.5
    ADR x4, emc
    CKCALL _entm_build
    mov w24, w0
    ldr x0, [x25, #SK_COMP]
    bl _item_comp_release
    mov w0, w24
    LEAVE
; test_carried: a banner's patterns, a shield's and a pot's sherds are there on the item in a hand and on the ground: as
; many quads as the same surface has without them for each pattern
.macro CARRY what, fn, item, data, slot, more
    CSTR x0, "minecraft:\item"
    mov x1, #0
    mov x2, #0
    mov w3, #\slot
    bl \fn
    mov w19, w0
    CSTR x0, "minecraft:\item"
    ADR x1, \data
    ADR x2, \data\()_end
    mov w3, #\slot
    bl \fn
    sub w0, w0, w19
    cmp w0, #\more
    mov w9, w0
    cset x0, eq
    CHECK "\what", x9
.endm
test_carried:
    ENTER
    CARRY "a banner in the hand: two patterns on six sides", wear, white_banner, k_two, 0, 12
    CARRY "a banner in the other hand", wear, white_banner, k_two, 1, 12
    CARRY "a banner on the ground", drop, white_banner, k_two, 0, 12
    CARRY "a shield in the hand: its colour and one pattern", wear, shield, k_both, 0, 24
    CARRY "a shield on the ground", drop, shield, k_both, 0, 24
    CARRY "a pot in the hand: other pictures, as many quads", wear, decorated_pot, k_pot, 0, 0
    LEAVE
; test_glint: which quads the shader is told to let shine, and where it finds the picture of a skin
test_glint:
    ENTER 32
    ADR x0, _gui_item_query
    bl _entm_set_query
    ADR x19, glints
    mov w20, #0
1:  ldp x0, x1, [x19]
    ldr x2, [x19, #16]
    ldr w3, [x19, #24]
    tbnz w3, #31, 2f
    bl wear
    b 3f
2:  bl drop
3:  mov w21, w0
    CHECK "glint: drawn", x20
    ADR x9, verts
    mov w22, #0                     ; with either bit
    mov w23, #1                     ; those are right
    mov w10, #0
    ldr w15, [x19, #28]
4:  cmp w10, w21
    b.hs 6f
    ldr w11, [x9, #EV_LAYER]
    ldr w12, [x9, #EV_LIGHT]
    tst w11, #3<<24
    b.eq 5f
    add w22, w22, #1
    and w13, w11, #3<<24
    cmp w13, w15
    csel w23, w23, wzr, eq
    tbz w11, #30, 5f                ; a skin: each corner lies within the cell and size EV_LIGHT names
    ubfx w13, w12, #16, #5
    ubfx w14, w12, #21, #5
    lsl w13, w13, #6
    lsl w14, w14, #6
    scvtf s4, w13
    scvtf s5, w14
    ubfx w16, w12, #26, #3
    ubfx w17, w12, #29, #3
    mov w13, #16
    lsl w16, w13, w16
    lsl w17, w13, w17
    scvtf s6, w16
    scvtf s7, w17
    fadd s6, s6, s4
    fadd s7, s7, s5
    mov w14, #0
45: add x13, x9, x14, lsl #5
    ldp s0, s1, [x13, #EV_U]
    mov w16, #2048
    scvtf s2, w16
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcmp s0, s4
    fccmp s1, s5, #0, ge
    csel w23, w23, wzr, ge
    fcmp s0, s6
    fccmp s1, s7, #2, ls
    csel w23, w23, wzr, ls
    add w14, w14, #1
    cmp w14, #4
    b.lo 45b
5:  add x9, x9, #4*EV_SIZE
    add w10, w10, #1
    b 4b
6:  ldp w9, w10, [x19, #28]         ; bit, all
    cmp w22, #0
    cset w11, ne
    cmp w9, #0
    cset w12, ne
    cmp w11, w12
    cset w12, eq
    cmp w22, w21
    cset w13, eq
    eor w10, w10, #1
    orr w13, w13, w10
    and w12, w12, w13
    and w0, w12, w23
    cbnz w0, 7f
    ldr x9, [x19]
    stp x9, x21, [sp]
    stp x22, x23, [sp, #16]
    CSTR x0, "  %s: %d quads, %d shine, %d right\n"
    bl _printf
    mov w0, #0
7:  CHECK "glint: bits", x20
    add w20, w20, #1
    add x19, x19, #GL_ROW
    ADR x9, glints_end
    cmp x19, x9
    b.lo 1b
    mov x0, #0
    bl _entm_set_query
    ; the word for the shader: 110.25 s at the default speed are 441000 ticks, 111000 of 330000; 0.75 is 191
    ADR x0, frame
    ADR x9, g_time
    ldr s0, [x9]
    str s0, [x0, #FP_TIME]
    CKCALL _entm_frame_end
    ADR x0, frame
    ldr w0, [x0, #428]              ; FP_GLINT
    MOV32 w1, (191<<24|111000)
    cmp w0, w1
    cset x0, eq
    CHECK "glint: word", x0
    LEAVE
; test_fire: the flames before the eyes. Through FP_HANDVP, turned, bobbing and with another field of view, each corner
; must come out where screen_effects.rs has it: by hand with sin, cos of 10 degrees and 1 / (0.5 tan 35 degrees)
.section __TEXT,__const
.p2align 2
g_time: .float 110.25
f_view: .float 33, -127                 ; pitch, yaw
f_far: .float 512, 60, 1.7777778
f_want: .float -0.266032, -2.285037, 1.316226, -2.285037, 1.316226, 0.571259, -0.266032, 0.571259
    .float -1.316226, -2.285037, 0.266032, -2.285037, 0.266032, 0.571259, -1.316226, 0.571259
.zerofill __DATA,__bss,f_m,192,4
.text
test_fire:
    ENTER
    ADR x19, f_m
    ADR x9, f_view
    ldp s0, s1, [x9]
    mov x0, x19
    bl _mat_view
    add x0, x19, #64                ; a bob: any small turn and step
    fmov s0, #2.0
    fmov s1, #-3.0
    bl _mat_view
    fmov s0, #0.125
    str s0, [x19, #64+48]
    ADR x20, frame
    ADR x9, f_far
    ldp s1, s2, [x9]
    ldr s0, [x9, #8]
    add x0, x20, #FP_HANDVP
    add x1, x19, #64
    mov x2, x19
    bl _entm_hand_view
    mov x0, x20
    ADR x1, verts
    mov w2, #1
    CKCALL _entm_build_fire
    cmp w0, #0
    cset x0, eq
    CHECK "fire: no room", x0
    mov x0, x20
    ADR x1, verts
    mov w2, #2
    CKCALL _entm_build_fire
    cmp w0, #2
    cset x0, eq
    CHECK "fire: quads", x0
    ADR x21, verts
    ADR x22, f_want
    add x9, x20, #FP_HANDVP
    ldp q4, q5, [x9]
    ldp q6, q7, [x9, #32]
    movi d16, #0
    mov w10, #0
    mov w11, #1
1:  ldp s0, s1, [x21, #EV_X]
    ldr s2, [x21, #EV_Z]
    mov v3.16b, v7.16b
    fmla v3.4s, v4.4s, v0.s[0]
    fmla v3.4s, v5.4s, v1.s[0]
    fmla v3.4s, v6.4s, v2.s[0]
    dup v0.4s, v3.s[3]
    fcmp s0, #0.0
    csel w11, w11, wzr, gt          ; before the eyes
    fdiv v3.4s, v3.4s, v0.4s
    ldr d1, [x22], #8
    fabd v1.2s, v3.2s, v1.2s
    fmaxp s1, v1.2s
    fmax s16, s16, s1
    ldr w9, [x21, #EV_COLOR]
    MOV32 w12, 0xE5FFFFFF
    cmp w9, w12
    csel w11, w11, wzr, eq
    ldr s1, [x21, #EV_V]            ; the picture stands upright: v 1 below
    fcmp s1, #0.0
    cset w12, gt
    mov s2, v3.s[1]
    fcmp s2, #0.0
    cset w13, mi
    cmp w12, w13
    csel w11, w11, wzr, eq
    add x21, x21, #EV_SIZE
    add w10, w10, #1
    cmp w10, #8
    b.lo 1b
    mov w0, w11
    ADR x9, f_eps
    ldr s1, [x9]
    fcmp s16, s1
    csel w0, w0, wzr, ls
    fcvt d0, s16
    str w0, [sp, #-16]!
    str d0, [sp, #8]
    CHECK "fire: places", x0
    add sp, sp, #16
    LEAVE
.section __TEXT,__const
.p2align 2
f_eps: .float 0.0002
.text

FN _main
    ENTER 48
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    CSTR x0, "build/t_entmodel/blocks.bin"
    mov x1, #0
    bl _rt_read_file
    cbz x0, 8f
    mov x19, x0
    bl _model_init
    cbnz w0, 8f
    bl _entm_init
    cbnz w0, 8f
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    ADR x9, cam
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ADR x9, frame
    stp d0, d1, [x9, #FP_CAMX]
    str d2, [x9, #FP_CAMZ]
    mov w20, #0
1:  ldrb w9, [x19]
    cbz w9, 7f
    bl setup
    ADR x0, tex
    mov w1, #0
    mov x2, #TX_N*TX_SIZE
    bl _memset
    ADR x0, verts                   ; nothing of the last one
    mov w1, #0
    MOV32 w2, (CAP*4*EV_SIZE)
    bl _memset
    bl build
    mov w21, w0
    ldr w22, [x19, #CA_QUADS]
    cmp w21, w22
    b.eq 2f
    stp x19, x21, [sp]
    str x22, [sp, #16]
    CSTR x0, "  %s: %d quads, %d expected\n"
    bl _printf
2:  cmp w21, w22
    cset x0, eq
    CHECK "quads", x20
    ldr w9, [x19, #CA_NBT]
    add x9, x9, #CA_SIZE+7
    and x9, x9, #~7
    add x23, x19, x9                ; expected
    ADR x24, verts
    mov w25, #0
    mov w26, #0                     ; what differs
    cmp w21, w22
    csel w27, w21, w22, lo
3:  cmp w25, w27
    b.hs 5f
    mov x0, x23
    mov x1, x24
    bl quad
    cbz w0, 4f
    cbnz w26, 4f
    mov w26, w0
    stp x19, x25, [sp]
    str x26, [sp, #16]
    CSTR x0, "  %s: quad %d differs, %d\n"
    bl _printf
    ldp s0, s1, [x23]
    ldp s2, s3, [x24]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    ldr w9, [x23, #Q_COLOR]
    ldr w10, [x24, #EV_COLOR]
    stp x9, x10, [sp, #32]
    CSTR x0, "    want %.4f %.4f, got %.4f %.4f; colour %08x, got %08x\n"
    bl _printf
4:  add x23, x23, #Q_SIZE
    add x24, x24, #4*EV_SIZE
    add w25, w25, #1
    b 3b
5:  cmp w26, #0
    cset x0, eq
    CHECK "places, texels, colours", x20
    bl apart
    CHECK "each texture is another", x20
    ldr w9, [x19, #CA_NBT]
    add x9, x9, #CA_SIZE+7
    and x9, x9, #~7
    mov w10, #Q_SIZE
    umaddl x9, w22, w10, x9
    add x9, x9, #7
    and x9, x9, #~7
    add x19, x19, x9
    add w20, w20, #1
    b 1b
7:  bl test_items
    bl test_carried
    bl test_glint
    bl test_fire
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str x20, [sp]
    str d0, [sp, #8]
    CSTR x0, "%d blocks, worst difference %g blocks\n"
    bl _printf
    CSTR x0, "entblock"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP entblock: needs the game's jar, build/pack/26.4.1.pack and build/t_entmodel/blocks.bin"
    bl _puts
    mov w0, #0
    LEAVE
