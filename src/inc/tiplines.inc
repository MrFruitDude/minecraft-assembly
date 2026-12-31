; What the components of a stack say in its tooltip, beside own_lines and last_lines of screens.s, which includes this.
; horizon-client/src/item_tooltip.rs and game/blocks/stations.rs build_stack_tooltip_lines
.zerofill __DATA,__bss,tl_depth,4,2         ; > 0 while a crossbow tells what it is loaded with
.set NW_BYTES, 32
.ifndef NV_COUNT
.set NV_COUNT, 20                   ; nbt.s: u32 bytes of a string, entries of a list or array
.endif
.set TL_DEEP, 4
; AR: an attribute modifier. item_data.rs ModifierRow
.set AR_ATTR, 0                     ; cstr without minecraft:
.set AR_GROUP, 8                    ; cstr
.set AR_AMOUNT, 16
.set AR_OP, 24                      ; 0 added, 1 and 2 multiplied
.set AR_BASE, 28                    ; 1 base_attack_damage, 2 base_attack_speed: told as the player's total
.set AR_SIZE, 32
.set AR_MAX, 64
.zerofill __DATA,__bss,ar_n,4,2
.zerofill __DATA,__bss,ar_rows,AR_MAX*AR_SIZE,3
.zerofill __DATA,__bss,adv_ids,MAX_LINES*8,3

; ---------------------------------------------------------------- styled text
; styled(const NV*, cstr color name or 0, w2 1 = slanted) -> cstr with codes: a text component whose own style goes before
; that color and slant. ItemStack.getStyledHoverName, item_tooltip.rs lore_texts
styled:
    ENTER 48
    ; [sp] NW
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #NV_TYPE]
    mov w22, #2                     ; what stands before NV_PTR: a string's length, a list's type and count
    cmp w9, #8
    b.eq 1f
    mov w22, #5
    cmp w9, #9
    b.eq 1f
    mov w22, #0
    cmp w9, #10
    b.ne 9f
1:  mov x0, sp
    bl _nbtw_init
    mov x0, sp
    ADR x1, compound_tag            ; the type stands in front, as in a packet
    mov x2, #1
    bl _nbtw_raw
    CSTR x1, "text"
    CSTR x2, ""
    mov x0, sp
    bl _nbtw_string
    cbz x20, 2f
    CSTR x1, "color"
    mov x2, x20
    mov x0, sp
    bl _nbtw_string
2:  cbz w21, 3f
    CSTR x1, "italic"
    mov w2, #1
    mov x0, sp
    bl _nbtw_byte
3:  CSTR x1, "extra"
    ldr w2, [x19, #NV_TYPE]
    mov w3, #1
    mov x0, sp
    bl _nbtw_list
    ldp x9, x10, [x19]
    sub x1, x9, w22, uxtw
    sub x2, x10, x1
    mov x0, sp
    bl _nbtw_raw
    mov x0, sp
    bl _nbtw_end
    mov x23, #0
    ldp x0, x1, [sp]
    cbz x0, 4f
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x23, x0
4:  mov x0, sp
    bl _nbtw_free
    cbz x23, 9f
    bl room
    mov x24, x0
    ldr x1, [x23, #CT_TEXT]
    mov x2, #2000
    bl _strlcpy
    mov x0, x24
    bl taken
    mov x0, x23
    bl _sb_comp_free
    mov x0, x24
    LEAVE
9:  mov x0, x19                     ; without score.s
    bl nvtext
    LEAVE
.section __TEXT,__const
compound_tag: .byte 10
.text
.p2align 2
; unstyled(const NV*) -> cstr: a text component without its styles
unstyled:
    ENTER
    mov x1, #0
    mov w2, #0
    bl styled
    mov x9, x0
    mov x10, x0
1:  ldrb w11, [x9], #1
    cmp w11, #0xc2
    b.ne 2f
    ldrb w12, [x9]
    cmp w12, #0xa7
    b.ne 2f
    ldrb w12, [x9, #1]
    cbz w12, 2f
    add x9, x9, #2
    b 1b
2:  strb w11, [x10], #1
    cbnz w11, 1b
    LEAVE
; short(cstr id) -> x0 behind minecraft:. Leaf
short:
    mov x9, x0
    CSTR x10, "minecraft:"
1:  ldrb w11, [x10], #1
    cbz w11, 2f
    ldrb w12, [x9], #1
    cmp w11, w12
    b.eq 1b
    ret
2:  mov x0, x9
    ret
; idof(cstr) -> cstr with minecraft: when it names no namespace
idof:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    mov w1, #':'
    bl _strchr
    mov x9, x0
    ldr x0, [sp, #16]
    cbnz x9, 1f
    mov x1, x0
    CSTR x0, "minecraft:"
    bl join
1:  ldp x29, x30, [sp], #32
    ret
; hidden(const SK*) -> w0 1 when its tooltip_display hides all of it
hidden:
    ENTER 96
    CSTR x1, "minecraft:tooltip_display"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 8f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "hide_tooltip"
    bl _nbtr_get
    cmp w0, #1
    b.ne 8f
    add x0, sp, #48
    bl _nbtr_int
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
; strof(const NV *compound, cstr key) -> x0 cstr of a string field, or 0
strof:
    ENTER 48
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    mov x0, sp
    bl nvtext
    LEAVE
8:  mov x0, #0
    LEAVE
; idtext(const SK*, cstr component, cstr otherwise) -> cstr of an id component without minecraft:
idtext:
    ENTER 48
    mov x19, x2
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.ne 1f
    mov x0, sp
    bl nvtext
    bl short
    LEAVE
1:  mov x0, x19
    LEAVE

; ---------------------------------------------------------------- lines
; fish_lines(const SK*). tropical_fish_lines
.section __DATA,__const
.p2align 3
.macro FISH p, b, c
    CSTRQ "\p"
    CSTRQ "\b"
    CSTRQ "\c"
.endm
.macro CSTRQ s
    .section __TEXT,__cstring,cstring_literals
    Lcq\@: .asciz "\s"
    .section __DATA,__const
    .quad Lcq\@
.endm
fish_names:                         ; COMMON_TROPICAL_FISH, in order
    FISH stripey, orange, gray
    FISH flopper, gray, gray
    FISH flopper, gray, blue
    FISH clayfish, white, gray
    FISH sunstreak, blue, gray
    FISH kob, orange, white
    FISH spotty, pink, light_blue
    FISH blockfish, purple, yellow
    FISH clayfish, white, red
    FISH spotty, white, yellow
    FISH glitter, white, gray
    FISH clayfish, white, orange
    FISH dasher, cyan, pink
    FISH brinely, lime, light_blue
    FISH betty, red, white
    FISH snooper, gray, red
    FISH blockfish, red, white
    FISH flopper, white, yellow
    FISH kob, red, white
    FISH sunstreak, gray, white
    FISH dasher, cyan, yellow
    FISH flopper, yellow, yellow
.set FISHES, 22
.text
.p2align 2
fish_lines:
    ENTER 48
    mov x19, x0
    CSTR x1, "minecraft:tropical_fish/pattern"
    mov x2, sp
    bl tip_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    bl nvtext
    bl short
    mov x20, x0
    mov x0, x19
    CSTR x1, "minecraft:tropical_fish/base_color"
    CSTR x2, "white"
    bl idtext
    mov x21, x0
    mov x0, x19
    CSTR x1, "minecraft:tropical_fish/pattern_color"
    CSTR x2, "white"
    bl idtext
    mov x22, x0
    mov w23, #0
    ADR x24, fish_names
1:  ldr x0, [x24]
    mov x1, x20
    bl _strcmp
    cbnz w0, 2f
    ldr x0, [x24, #8]
    mov x1, x21
    bl _strcmp
    cbnz w0, 2f
    ldr x0, [x24, #16]
    mov x1, x22
    bl _strcmp
    cbz w0, 5f
2:  add x24, x24, #24
    add w23, w23, #1
    cmp w23, #FISHES
    b.lo 1b
    CSTR x0, "entity.minecraft.tropical_fish.type."
    mov x1, x20
    bl keyof
    bl 6f
    CSTR x0, "color.minecraft."
    mov x1, x21
    bl keyof
    mov x23, x0
    mov x0, x21
    mov x1, x22
    bl _strcmp
    cbz w0, 3f
    CSTR x0, "color.minecraft."
    mov x1, x22
    bl keyof
    mov x2, x0
    CSTR x0, "%s, %s"
    mov x1, x23
    bl fmt2
    mov x23, x0
3:  mov x0, x23
    bl 6f
    LEAVE
5:  mov w0, w23
    bl num
    mov x1, x0
    CSTR x0, "entity.minecraft.tropical_fish.predefined."
    bl keyof
    bl 6f
9:  LEAVE
6:  mov x1, x0
slanted:                            ; (x1 cstr) a gray line in italics
    CSTR x0, "\302\2477\302\247o"
    b line2

; loot_line(const SK*). container_loot_line
loot_line:
    ENTER 48
    CSTR x1, "minecraft:container_loot"
    mov x2, sp
    bl tip_get
    cbz w0, 9f
    TR x0, "item.container.loot_table.unknown"
    bl line
9:  LEAVE

; charged_lines(const SK*): what a crossbow is loaded with, each run of the same once, with its own lines
charged_lines:
    ENTER 224
    ; [sp] NV, [sp,#48] NV, [sp,#96] NI, [sp,#128] SK, [sp,#176] SK
    LDV w9, tl_depth
    cmp w9, #TL_DEEP
    b.hs 9f
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, sp
    bl tip_get
    cmp w0, #9
    b.ne 9f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    stp xzr, xzr, [sp, #128]
    stp xzr, xzr, [sp, #144]
    stp xzr, xzr, [sp, #176]
    stp xzr, xzr, [sp, #192]
    mov w20, #0                     ; how many of the first
1:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    mov w21, w0
    cbz w0, 3f
    cmp w0, #10
    b.ne 1b
    add x0, sp, #176
    add x1, sp, #48
    bl _item_nbt_read
    cbz w0, 1b
    cbz w20, 2f
    add x0, sp, #128
    add x1, sp, #176
    bl _item_same
    cbz w0, 3f
    add w20, w20, #1
    b 1b
2:  ldp q0, q1, [sp, #176]          ; the next run begins
    stp q0, q1, [sp, #128]
    stp xzr, xzr, [sp, #176]
    stp xzr, xzr, [sp, #192]
    mov w20, #1
    b 1b
3:  cbz w20, 4f
    add x0, sp, #128
    mov w1, w20
    bl charged_run
    add x0, sp, #128
    bl _item_clear
    cbnz w21, 2b
4:  add x0, sp, #176
    bl _item_clear
9:  LEAVE
; charged_run(const SK*, w1 how many)
charged_run:
    ENTER
    mov x19, x0
    mov w20, w1
    cmp w20, #1
    b.ne 1f
    bl item_name                    ; [name] in the color of its rarity, slanted when a player gave it
    mov x21, x0
    CSTR x22, "["
    cbz w1, 11f
    CSTR x22, "\302\247o["
11: mov x0, x19
    bl rarity
    mov x1, x22
    bl join
    mov x1, x21
    bl join
    CSTR x1, "]"
    bl join
    mov x21, x0
    TR x0, "item.minecraft.crossbow.projectile.single"
    mov x1, x21
    bl fmt1
    bl line
    b 2f
1:  bl item_name
    mov x21, x0
    sxtw x0, w20
    bl num
    mov x22, x0
    TR x0, "item.minecraft.crossbow.projectile.multiple"
    mov x1, x22
    mov x2, x21
    bl fmt2
    bl line
2:  LDV w22, tl_n                   ; then what it says of itself, moved in
    LDV w9, tl_depth
    add w9, w9, #1
    STV w9, tl_depth
    LDV w23, tl_creative
    STV wzr, tl_creative
    mov x0, x19
    bl tip_body
    STV w23, tl_creative
    LDV w9, tl_depth
    sub w9, w9, #1
    STV w9, tl_depth
3:  LDV w9, tl_n
    cmp w22, w9
    b.hs 9f
    ADR x23, tl_ptr
    add x23, x23, w22, uxtw #3
    ldr x1, [x23]
    CSTR x0, "  \302\2477"
    bl join
    str x0, [x23]
    add w22, w22, #1
    b 3b
9:  LEAVE

; rocket_lines(const SK*), star. firework_lines
.section __TEXT,__const
.p2align 2
dye_rgb:                            ; DYE_FIREWORK_COLORS, by dye id
    .long 0xF0F0F0, 0xEB8844, 0xC354CD, 0x6689D3, 0xDECF2A, 0x41CD34, 0xD88198, 0x434343
    .long 0xABABAB, 0x287697, 0x7B2FBE, 0x253192, 0x51301A, 0x3B511A, 0xB3312C, 0x1E1B1B
VALS dye_ids, "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black"
VALS star_shapes, "large_ball", "star", "creeper", "burst"
.text
.p2align 2
rocket_lines:
    ENTER 224
    ; [sp] NV component, [sp,#48] NV, [sp,#96] NI, [sp,#128] NV of a run
    mov x19, x0
    mov w20, #1
    CSTR x1, "minecraft:fireworks"
    mov x2, sp
    bl _item_comp_get
    mov w21, w0
    cbz w0, 1f
    cmp w0, #10
    b.ne 6f
    mov w20, #0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "flight_duration"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #48
    bl _nbtr_int
    mov w20, w0
    b 2f
1:  mov x0, x19
    CSTR x1, "firework_rocket"
    bl is_item
    cbz w0, 6f
2:  mov x0, x19
    CSTR x1, "minecraft:fireworks"
    bl shows
    cbz w0, 6f
    cmp w20, #0
    b.le 3f
    mov w0, w20
    bl num
    mov x22, x0
    TR x0, "item.minecraft.firework_rocket.flight_duration"
    mov x1, x22
    bl fmt1
    mov x1, x0
    bl gray2
3:  cbz w21, 6f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "explosions"
    bl _nbtr_get
    cmp w0, #9
    b.ne 6f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
    mov w20, #0                     ; how many of the run
4:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    mov w21, w0
    cmp w0, #10
    b.ne 5f
    cbz w20, 45f
    add x0, sp, #48                 ; the same as the last one?
    add x1, sp, #128
    bl star_same
    cbz w0, 5f
    add w20, w20, #1
    b 4b
45: ldp q0, q1, [sp, #48]
    stp q0, q1, [sp, #128]
    ldr q0, [sp, #80]
    str q0, [sp, #160]
    mov w20, #1
    b 4b
5:  cbz w20, 6f
    add x0, sp, #128
    bl star_shape
    mov x22, x0
    cmp w20, #1
    b.ne 51f
    TR x0, "item.minecraft.firework_rocket.single_star"
    mov x1, x22
    bl fmt1
    b 52f
51: mov w0, w20
    bl num
    mov x23, x0
    TR x0, "item.minecraft.firework_rocket.multiple_stars"
    mov x1, x23
    mov x2, x22
    bl fmt2
52: mov x1, x0
    bl gray2
    add x0, sp, #128
    CSTR x1, "\302\2477  "
    bl star_lines
    cmp w21, #10
    b.eq 45b
6:  mov x0, x19
    CSTR x1, "minecraft:firework_explosion"
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 9f
    mov x0, sp
    bl star_shape
    mov x1, x0
    bl gray2
    mov x0, sp
    CSTR x1, "\302\2477"
    bl star_lines
9:  LEAVE
; star_same(const NV*, const NV*) -> w0 1 when both say the same
star_same:
    ENTER
    mov x19, x0
    mov x20, x1
    bl star_text
    mov x21, x0
    mov x0, x20
    bl star_text
    mov x1, x21
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
star_text:                          ; all of it in one text, colors as numbers
    ENTER
    mov x19, x0
    bl star_shape
    mov x20, x0
.irp k, "colors", "fade_colors"
    mov x0, x19
    CSTR x1, "\k"
    mov w2, #1
    bl star_colors
    mov x1, x0
    mov x0, x20
    bl join
    CSTR x1, "|"
    bl join
    mov x20, x0
.endr
.irp k, "has_trail", "has_twinkle"
    mov x0, x19
    CSTR x1, "\k"
    bl flag
    bl num
    mov x1, x0
    mov x0, x20
    bl join
    mov x20, x0
.endr
    LEAVE
flag:                               ; (const NV*, cstr key) -> w0 1 when that field is true
    ENTER 48
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w0, ne
1:  LEAVE
; star_shape(const NV*) -> cstr
star_shape:
    ENTER
    CSTR x1, "shape"
    bl strof
    CSTR x20, "small_ball"
    cbz x0, 2f
    bl short
    mov x19, x0
    mov w21, #0
1:  ADR x9, star_shapes
    ldr x22, [x9, w21, uxtw #3]
    mov x0, x22
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    csel x20, x22, x20, eq
    add w21, w21, #1
    cmp w21, #4
    b.lo 1b
2:  CSTR x0, "item.minecraft.firework_star.shape."
    mov x1, x20
    bl keyof
    LEAVE
; star_lines(const NV*, cstr before each)
star_lines:
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "colors"
    mov w2, #0
    bl star_colors
    ldrb w9, [x0]
    cbz w9, 1f
    mov x1, x0
    mov x0, x20
    bl line2
1:  mov x0, x19
    CSTR x1, "fade_colors"
    mov w2, #0
    bl star_colors
    ldrb w9, [x0]
    cbz w9, 2f
    mov x21, x0
    TR x22, "item.minecraft.firework_star.fade_to"
    CSTR x0, "%s %s"
    mov x1, x22
    mov x2, x21
    bl fmt2
    mov x1, x0
    mov x0, x20
    bl line2
2:  mov x0, x19
    CSTR x1, "has_trail"
    bl flag
    cbz w0, 3f
    TR x1, "item.minecraft.firework_star.trail"
    mov x0, x20
    bl line2
3:  mov x0, x19
    CSTR x1, "has_twinkle"
    bl flag
    cbz w0, 9f
    TR x1, "item.minecraft.firework_star.flicker"
    mov x0, x20
    bl line2
9:  LEAVE
; star_colors(const NV*, cstr key, w2 1 = as numbers) -> cstr, "" for none. A list or an array of ints
star_colors:
    ENTER 144
    ; [sp] NV, [sp,#48] NV, [sp,#96] NI
    mov w23, w2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    CSTR x20, ""
    mov w19, #0
    ldp x21, x24, [sp]
    ldr w22, [sp, #NV_COUNT]
    cmp w0, #11
    b.eq 3f
    cmp w0, #9
    b.ne 9f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #6
    b.hi 1b
    add x0, sp, #48
    bl _nbtr_int
    bl 5f
    cmp w19, #64
    b.lo 1b
    b 9f
3:  cbz w22, 9f
    add x9, x21, #4
    cmp x9, x24
    b.hi 9f
    ldr w0, [x21], #4
    rev w0, w0
    sub w22, w22, #1
    bl 5f
    cmp w19, #64
    b.lo 3b
9:  mov x0, x20
    LEAVE
5:  stp x29, x30, [sp, #-16]!       ; (w0 color): behind x20
    cbnz w23, 7f
    ADR x9, dye_rgb
    mov w10, #0
6:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w0
    b.eq 65f
    add w10, w10, #1
    cmp w10, #16
    b.lo 6b
    TR x0, "item.minecraft.firework_star.custom_color"
    b 8f
65: ADR x9, dye_ids
    ldr x1, [x9, w10, uxtw #3]
    CSTR x0, "item.minecraft.firework_star."
    bl keyof
    b 8f
7:  sxtw x0, w0
    bl num
8:  mov x2, x0
    cbz w19, 81f
    CSTR x0, "%s, %s"
    mov x1, x20
    bl fmt2
    mov x2, x0
81: mov x20, x2
    add w19, w19, #1
    ldp x29, x30, [sp], #16
    ret

; profile_line(const SK*): dynamic_profile_line
profile_line:
    ENTER 96
    CSTR x1, "minecraft:profile"
    mov x2, sp
    bl tip_get
    cmp w0, #8
    b.eq 5f
    cmp w0, #10
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "properties"
    bl _nbtr_get
    cbz w0, 2f
    cmp w0, #9
    b.ne 1f
    ldr w9, [sp, #48+NV_COUNT]
    cbnz w9, 9f
    b 2f
1:  cmp w0, #10
    b.ne 9f
    ldr x9, [sp, #48]
    ldrb w9, [x9]
    cbnz w9, 9f
2:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "name"
    bl _nbtr_get
    cmp w0, #0
    cset w20, ne
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #0
    cset w0, ne
    cmp w0, w20
    b.eq 9f
5:  TR x1, "component.profile.dynamic"
    bl gray2
9:  LEAVE

; cube_line(const SK*): sulfur_cube_line
cube_line:
    ENTER 96
    CSTR x1, "minecraft:sulfur_cube_content"
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 9f
    stp xzr, xzr, [sp, #48]
    stp xzr, xzr, [sp, #64]
    add x0, sp, #48
    mov x1, sp
    bl _item_nbt_read
    cbz w0, 8f
    add x0, sp, #48
    bl item_name
    mov x20, x0
    TR x0, "entity.minecraft.sulfur_cube.content"
    mov x1, x20
    bl fmt1
    mov x1, x0
    bl slanted
8:  add x0, sp, #48
    bl _item_clear
9:  LEAVE

; sign_lines(const SK*): both sides of a sign. sign_text_lines, block_entity_nbt.rs sign_side
sign_lines:
    ENTER
    mov x19, x0
    CSTR x1, "minecraft:sign_text_front"
    CSTR x2, "sign.front_text"
    bl sign_side
    mov x0, x19
    CSTR x1, "minecraft:sign_text_back"
    CSTR x2, "sign.back_text"
    bl sign_side
    LEAVE
sign_side:
    ENTER 176
    ; [sp] NV side, [sp,#48] NV messages, [sp,#96] NI, [sp,#128] NV
    mov x20, x2
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "messages"
    bl _nbtr_get
    cmp w0, #9
    b.ne 9f
    mov w21, #0                     ; good lines
    mov w22, #0                     ; 1 = one is not blank
    bl 7f
1:  bl 6f
    b.ne 2f
    add w21, w21, #1
    ldr w9, [sp, #128+NV_TYPE]
    ldr w10, [sp, #128+NV_COUNT]
    cmp w9, #8
    ccmp w10, #0, #0, eq
    csinc w22, w22, wzr, eq
    cmp w21, #4
    b.lo 1b
2:  cmp w21, #4                     ; fewer make an empty side
    b.lo 9f
    cbnz w22, 3f
    mov x0, sp
    CSTR x1, "has_glowing_text"
    bl flag
    cbnz w0, 3f
    mov x0, sp
    CSTR x1, "color"
    bl strof
    cbz x0, 9f
    CSTR x1, "black"
    bl _strcmp
    cbz w0, 9f
3:  mov x0, x20
    bl _gui_tr
    mov x1, x0
    bl gray2
    bl 7f
    mov w21, #0
4:  bl 6f
    b.ne 9f
    add x0, sp, #128
    mov x1, #0
    mov w2, #0
    bl styled
    mov x1, x0
    CSTR x0, "  "
    bl line2
    add w21, w21, #1
    cmp w21, #4
    b.lo 4b
9:  LEAVE
6:  ; the next message that is a text, eq when there is one
    mov x23, x30
61: add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 62f
    sub w9, w0, #8
    cmp w9, #2
    b.hi 61b
    cmp w0, w0
    ret x23
62: cmp w0, #1
    ret x23
7:  mov x23, x30
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
    ret x23

; spawner_lines(const SK*): Spawner.appendHoverText, block_entity_item.rs spawner_entity
spawner_lines:
    ENTER 96
    mov x19, x0
    CSTR x1, "spawner"
    bl is_item
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "trial_spawner"
    bl is_item
    cbz w0, 9f
1:  mov x0, x19
    CSTR x1, "minecraft:block_entity_data"
    bl shows
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "minecraft:block_entity_data"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "SpawnData"
    bl _nbtr_get
    cmp w0, #10
    b.ne 5f
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "entity"
    bl _nbtr_get
    cmp w0, #10
    b.ne 5f
    mov x0, sp
    CSTR x1, "id"
    bl strof
    cbz x0, 5f
    bl idof
    mov x20, x0
    mov x1, x0
    CSTR x0, "minecraft:entity_type"
    bl _reg_find
    tbnz w0, #31, 5f
    CSTR x0, "entity."
    mov x1, x20
    bl keyof
    mov x1, x0
    bl gray2
    LEAVE
5:  CSTR x0, ""
    bl line
    TR x1, "block.minecraft.spawner.desc1"
    bl gray2
    TR x1, "block.minecraft.spawner.desc2"
    CSTR x0, " \302\2479"
    bl line2
9:  LEAVE

; adventure_lines(const SK*): what it can break and be placed on in adventure mode
adventure_lines:
    ENTER
    mov x19, x0
    CSTR x1, "minecraft:can_break"
    CSTR x2, "item.canBreak"
    bl adventure
    mov x0, x19
    CSTR x1, "minecraft:can_place_on"
    CSTR x2, "item.canPlace"
    bl adventure
    LEAVE
adventure:
    ENTER 224
    ; [sp] NV, [sp,#48] NV predicate, [sp,#96] NI, [sp,#128] NV blocks, [sp,#176] NI
    mov x20, x2
    mov x2, sp
    bl tip_get
    sub w9, w0, #9
    cmp w9, #1
    b.hi 9f
    mov w21, w0
    CSTR x0, ""
    bl line
    mov x0, x20
    bl _gui_tr
    mov x1, x0
    bl gray2
    mov w22, #0                     ; first whether each names its blocks
    bl 8f
1:  bl 7f
    cbz w0, 2f
    bl 6f
    cbnz w0, 1b
    TR x1, "item.canUse.unknown"
    bl gray2
    b 9f
2:  bl 8f                           ; x22 stays 0: how many are told
3:  bl 7f
    cbz w0, 9f
    bl 6f
    cmp w0, #8
    b.ne 4f
    add x0, sp, #128
    bl nvtext
    ldrb w9, [x0]
    cmp w9, #'#'
    b.eq 35f
    bl block_told
    b 3b
35: add x0, x0, #1
    bl idof
    bl blocks_of
    b 3b
4:  cmp w0, #9
    b.ne 3b
    add x0, sp, #176
    add x1, sp, #128
    bl _nbtr_iter
5:  add x0, sp, #176
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 3b
    cmp w0, #8
    b.ne 5b
    add x0, sp, #128
    bl nvtext
    bl block_told
    b 5b
9:  LEAVE
6:  mov x23, x30                    ; the blocks of the predicate
    add x0, sp, #128
    add x1, sp, #48
    CSTR x2, "blocks"
    mov w9, #0
    ldr w10, [sp, #48+NV_TYPE]
    cmp w10, #10
    b.ne 61f
    bl _nbtr_get
    mov w9, w0
61: mov w0, w9
    ret x23
7:  mov x23, x30                    ; the next predicate: of a list, or the only one
    cmp w21, #9
    b.eq 71f
    mov w0, w24
    mov w24, #0
    ldp q0, q1, [sp]
    stp q0, q1, [sp, #48]
    ldr q0, [sp, #32]
    str q0, [sp, #80]
    ret x23
71: add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    ret x23
8:  mov x23, x30
    mov w24, #1
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    ret x23
; block_told(cstr id), w22 how many stand in adv_ids: a line with its name, once each. Changes w22
block_told:
    stp x29, x30, [sp, #-48]!
    stp x24, x25, [sp, #16]
    bl idof
    mov x24, x0
    mov w25, #0
1:  cmp w25, w22
    b.hs 2f
    ADR x9, adv_ids
    ldr x0, [x9, w25, uxtw #3]
    mov x1, x24
    add w25, w25, #1
    bl _strcmp
    cbnz w0, 1b
    b 3f
2:  cmp w22, #MAX_LINES
    b.hs 3f
    ADR x9, adv_ids
    str x24, [x9, w22, uxtw #3]
    add w22, w22, #1
    CSTR x0, "block."
    mov x1, x24
    bl keyof
    mov x1, x0
    CSTR x0, "\302\2478"
    bl line2
3:  ldp x24, x25, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; blocks_of(cstr tag): block_told for each block of it, by id. Changes w22 as well
blocks_of:
    stp x29, x30, [sp, #-80]!
    stp x24, x25, [sp, #16]
    stp x26, x27, [sp, #32]
    stp x28, x21, [sp, #48]
    mov x1, x0
    mov w0, #0                      ; tags of blocks
    bl _tag_find
    mov w24, w0
    CSTR x25, ""                    ; the last one told
1:  cmp w22, #MAX_LINES
    b.hs 9f
    mov x26, #0                     ; the next one by name
    mov w27, #0
2:  mov w0, w24
    mov w1, w27
    bl _tag_has
    mov w28, w0
    CSTR x0, "minecraft:block"
    mov w1, w27
    bl _reg_name
    cbz x0, 4f
    add w27, w27, #1
    cbz w28, 2b
    mov x21, x0
    mov x1, x25
    bl _strcmp
    cmp w0, #0
    b.le 2b
    cbz x26, 3f
    mov x0, x21
    mov x1, x26
    bl _strcmp
    tbz w0, #31, 2b
3:  mov x26, x21
    b 2b
4:  cbz x26, 9f
    mov x25, x26
    mov x0, x26
    bl block_told
    b 1b
9:  ldp x24, x25, [sp, #16]
    ldp x26, x27, [sp, #32]
    ldp x28, x21, [sp, #48]
    ldp x29, x30, [sp], #80
    ret

; ---------------------------------------------------------------- attributes
; attr_add(cstr attribute, cstr group, d0 amount, w2 operation, w3 base). Leaf
attr_add:
    LDV w9, ar_n
    cmp w9, #AR_MAX
    b.hs 1f
    ADR x10, ar_rows
    add x10, x10, x9, lsl #5
    stp x0, x1, [x10, #AR_ATTR]
    str d0, [x10, #AR_AMOUNT]
    stp w2, w3, [x10, #AR_OP]
    add w9, w9, #1
    STV w9, ar_n
1:  ret
; attr_lines(const SK*): the stack's own modifiers, or its item's, then those of its enchantments.
; attribute_lines_filtered, stack_attribute_tooltip.rs
attr_lines:
    ENTER 176
    ; [sp] NV, [sp,#48] NV, [sp,#96] NI, [sp,#128] NV
    mov x19, x0
    STV wzr, ar_n
    CSTR x1, "minecraft:attribute_modifiers"
    bl shows
    cbz w0, 99f
    mov x0, x19
    CSTR x1, "!minecraft:attribute_modifiers"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 5f
    mov x0, x19
    CSTR x1, "minecraft:attribute_modifiers"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 4f
    cmp w0, #9
    b.ne 5f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #10
    b.ne 1b
    add x0, sp, #48
    CSTR x1, "type"
    bl strof
    cbz x0, 1b
    bl short
    mov x20, x0
    add x0, sp, #48
    CSTR x1, "id"
    bl strof
    cbz x0, 1b
    bl short
    mov x21, x0
    CSTR x1, "base_attack_damage"
    bl _strcmp
    mov w23, #1
    cbz w0, 2f
    mov x0, x21
    CSTR x1, "base_attack_speed"
    bl _strcmp
    cmp w0, #0
    mov w9, #2
    csel w23, w9, wzr, eq
2:  add x0, sp, #48
    CSTR x1, "operation"
    bl strof
    cbz x0, 1b
    bl op_of
    mov w22, w0
    add x0, sp, #48
    CSTR x1, "slot"
    bl strof
    CSTR x9, "any"
    cmp x0, #0
    csel x21, x9, x0, eq
    add x0, sp, #128
    add x1, sp, #48
    CSTR x2, "amount"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 1b
    add x0, sp, #128
    bl _nbtr_num
    mov x0, x20
    mov x1, x21
    mov w2, w22
    mov w3, w23
    bl attr_add
    b 1b
4:  mov x0, x19
    bl attr_item
5:  mov x0, x19                     ; EnchantmentHelper.forEachModifier
    CSTR x1, "minecraft:enchantments"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 7f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
6:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #48
    bl nvkey
    bl _ench_find
    tbnz w0, #31, 6b
    mov w20, w0
    add x0, sp, #48
    bl _nbtr_int
    mov w1, w0
    mov w0, w20
    bl attr_ench
    b 6b
7:  LDV w9, ar_n
    cbz w9, 99f
    bl attr_tell
99: LEAVE
op_of:                              ; (cstr) -> w0
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    CSTR x1, "add_multiplied_base"
    bl _strcmp
    mov w9, #1
    cbz w0, 1f
    ldr x0, [sp, #16]
    CSTR x1, "add_multiplied_total"
    bl _strcmp
    cmp w0, #0
    mov w9, #2
    csel w9, w9, wzr, eq
1:  mov w0, w9
    ldp x29, x30, [sp], #32
    ret
; attr_item(const SK*): what the item adds by itself
attr_item:
    ENTER
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    mov x19, x0
    ldp s8, s9, [x19, #IT_ATKDMG]
    fcmp s8, #0.0
    b.ne 1f
    fcmp s9, #0.0
    b.ne 1f
    ldr w0, [x19, #IT_NAME]         ; the best hoes add nothing, and that is told
    bl _pack_str
    CSTR x1, "_hoe"
    bl _strstr
    cbz x0, 3f
1:  CSTR x0, "attack_damage"
    CSTR x1, "mainhand"
    fcvt d0, s8
    mov w2, #0
    mov w3, #1
    bl attr_add
    CSTR x0, "attack_speed"
    CSTR x1, "mainhand"
    fcvt d0, s9
    mov w2, #0
    mov w3, #2
    bl attr_add
3:  ldrb w9, [x19, #IT_EQSLOT]
    cmp w9, #7
    csel w9, wzr, w9, hi
    ADR x10, slot_groups
    ldr x20, [x10, w9, uxtw #3]
.macro ARMOR name, at
    ldr s0, [x19, #\at]
    fcmp s0, #0.0
    b.eq 5f
    fcvt d0, s0
    CSTR x0, "\name"
    mov x1, x20
    mov w2, #0
    mov w3, #0
    bl attr_add
5:
.endm
    ARMOR armor, IT_ARMOR
    ARMOR armor_toughness, IT_ARMOR+4
    ARMOR knockback_resistance, IT_KBRES
9:  LEAVE
VALS slot_groups, "any", "feet", "legs", "chest", "head", "body", "offhand", "saddle"
.text
.p2align 2
; attr_ench(w0 enchantment, w1 level): its effects minecraft:attributes, once for each of its slots. enchant.rs modifier_rows
attr_ench:
    ENTER 224
    ; [sp] u64, [sp,#16] JV, [sp,#64] path
    mov w19, w0
    mov w20, w1
    mov w0, #SEC_ENCHANTS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp]
    mov w10, #68
    udiv x9, x9, x10
    cmp w19, w9
    b.hs 9f
    add x10, x0, x9, lsl #2
    add x10, x10, x19, lsl #6
    ldr w0, [x10, #48]              ; its file. tools/pack/build.py enchantments
    bl strs
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x21, x0
    ldr x22, [sp]
    mov w23, #0                     ; effect
1:  CSTR x2, "effects|minecraft:attributes|%d|attribute"
    bl 7f
    bl js_text
    cbz x0, 9f
    bl short
    mov x24, x0
    CSTR x2, "effects|minecraft:attributes|%d|operation"
    bl 7f
    bl js_text
    mov w25, #0
    cbz x0, 2f
    bl op_of
    mov w25, w0
2:  CSTR x2, "effects|minecraft:attributes|%d|amount"
    bl 7f
    mov w3, w20
    bl level_value
    fcvt d8, s0
    mov w26, #0                     ; slot
3:  add x0, sp, #64
    mov x1, #100
    str x26, [sp, #-16]!
    CSTR x2, "slots|%d"
    bl _snprintf
    add sp, sp, #16
    mov x0, x21
    mov x1, x22
    add x2, sp, #64
    bl js_text
    cbz x0, 4f
    mov x1, x0
    mov x0, x24
    fmov d0, d8
    mov w2, w25
    mov w3, #0
    bl attr_add
    add w26, w26, #1
    cmp w26, #11
    b.lo 3b
4:  add w23, w23, #1
    cmp w23, #8
    b.lo 1b
9:  LEAVE
7:  mov x27, x30                    ; (x2 format) -> text, length and path for js_text
    add x0, sp, #64
    mov x1, #100
    str x23, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    mov x0, x21
    mov x1, x22
    add x2, sp, #64
    ret x27
; js_text(text, len, cstr path) -> cstr of a string there, or 0
js_text:
    ENTER 32
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    bl room
    mov x19, x0
    mov x1, x0
    mov x0, sp
    mov x2, #1000
    bl _json_str
    tbnz x0, #63, 8f
    mov x0, x19
    bl taken
    LEAVE
8:  mov x0, #0
    LEAVE
; js_num(text, len, cstr path) -> s0, w0 1 when a number is there
js_num:
    ENTER 80
    mov x3, sp
    bl _json_find
    movi d0, #0
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 8f
    ldp x1, x2, [sp, #JV_PTR]
    mov x9, #47
    cmp x2, x9
    csel x2, x2, x9, lo
    add x0, sp, #32
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #32
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; level_value(text, len, cstr path, w3 level) -> s0. LevelBasedValue: a number, linear, levels_squared, fraction, clamped, lookup
level_value:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    bl js_num
    cbnz w0, 9f
    CSTR x1, "|type"
    bl 7f
    bl js_text
    movi d0, #0
    cbz x0, 9f
    bl short
    ldrb w23, [x0]                  ; l, f, c
    ldrb w24, [x0, #1]
    cmp w23, #'f'
    b.eq 3f
    cmp w23, #'c'
    b.eq 4f
    cmp w23, #'l'
    b.ne 8f
    cmp w24, #'i'
    b.eq 1f
    cmp w24, #'e'
    b.eq 2f
    sub w0, w22, #1                 ; lookup: values, then fallback
    tbnz w0, #31, 5f
    bl num
    mov x1, x0
    CSTR x0, "|values|"
    bl join
    mov x1, x0
    bl 7f
    bl js_num
    cbnz w0, 9f
5:  CSTR x1, "|fallback"
    bl 6f
    b 9f
1:  CSTR x1, "|base"
    bl 7f
    bl js_num
    fmov s8, s0
    CSTR x1, "|per_level_above_first"
    bl 7f
    bl js_num
    sub w9, w22, #1
    scvtf s1, w9
    fmul s0, s0, s1
    fadd s0, s8, s0
    b 9f
2:  CSTR x1, "|added"
    bl 7f
    bl js_num
    mul w9, w22, w22
    scvtf s1, w9
    fadd s0, s1, s0
    b 9f
3:  CSTR x1, "|denominator"
    bl 6f
    fmov s8, s0
    fcmp s8, #0.0
    b.eq 8f
    CSTR x1, "|numerator"
    bl 6f
    fdiv s0, s0, s8
    b 9f
4:  CSTR x1, "|value"
    bl 6f
    fmov s8, s0
    CSTR x1, "|max"
    bl 7f
    bl js_num
    fmin s8, s8, s0
    CSTR x1, "|min"
    bl 7f
    bl js_num
    fmax s0, s8, s0
    b 9f
8:  movi d0, #0
9:  LEAVE
6:  stp x29, x30, [sp, #-16]!       ; (x1) a value below this one
    bl 7f
    mov w3, w22
    bl level_value
    ldp x29, x30, [sp], #16
    ret
7:  stp x29, x30, [sp, #-16]!       ; (x1) -> text, length and the path with it behind
    mov x0, x21
    bl join
    mov x2, x0
    mov x0, x19
    mov x1, x20
    ldp x29, x30, [sp], #16
    ret
; attr_tell(): the rows by slot group
VALS all_groups, "any", "mainhand", "offhand", "hand", "feet", "legs", "chest", "head", "armor", "body", "saddle"
.set ALL_GROUPS, 11
.text
.p2align 2
attr_tell:
    ENTER
    mov w19, #0
1:  mov w20, #0
    mov w21, #0                     ; 1 = its heading stands
2:  LDV w9, ar_n
    cmp w20, w9
    b.hs 4f
    ADR x22, ar_rows
    add x22, x22, x20, lsl #5
    add w20, w20, #1
    ADR x9, all_groups
    ldr x23, [x9, w19, uxtw #3]
    ldr x0, [x22, #AR_GROUP]
    mov x1, x23
    bl _strcmp
    cbnz w0, 2b
    ldr d0, [x22, #AR_AMOUNT]
    ldr w9, [x22, #AR_BASE]
    cbnz w9, 25f                    ; the player's total is told, with nothing added as well
    fcmp d0, #0.0
    b.eq 2b
25: cbnz w21, 3f
    mov w21, #1
    CSTR x0, ""
    bl line
    CSTR x0, "item.modifiers."
    mov x1, x23
    bl keyof
    mov x1, x0
    bl gray2
3:  mov x0, x22
    bl attr_line
    b 2b
4:  add w19, w19, #1
    cmp w19, #ALL_GROUPS
    b.lo 1b
    LEAVE
; attr_line(const AR*). modifier_line, attribute_color
attr_line:
    ENTER
    mov x19, x0
    ldr d8, [x19, #AR_AMOUNT]
    ldp w20, w21, [x19, #AR_OP]
    LDV w9, tl_depth                ; without a player: a crossbow's arrow, a search
    LDV w10, tl_search
    orr w9, w9, w10
    cmp w9, #0
    csel w21, w21, wzr, eq
    fmov d9, d8
    cbz w21, 1f
    fmov d0, #1.0                   ; Player: 1 damage and 4 of speed to begin with
    fmov d1, #4.0
    cmp w21, #1
    fcsel d0, d0, d1, eq
    fadd d9, d8, d0
1:  fcmp d9, #0.0
    b.ne 2f
    cbz w21, 9f
2:  fmov d0, #1.0
    mov w9, #100
    scvtf d1, w9
    cmp w20, #0
    fcsel d0, d0, d1, eq
    fmul d9, d9, d0
    cbnz w20, 3f
    ldr x0, [x19, #AR_ATTR]
    CSTR x1, "knockback_resistance"
    bl _strcmp
    cbnz w0, 3f
    fmov d0, #10.0                  ; shown ten times as large
    fmul d9, d9, d0
3:  CSTR x0, "attribute.name."
    ldr x1, [x19, #AR_ATTR]
    bl keyof
    mov x22, x0
    CSTR x23, "attribute.modifier.equals."
    cbnz w21, 4f
    CSTR x23, "attribute.modifier.plus."
    CSTR x9, "attribute.modifier.take."
    fcmp d9, #0.0
    csel x23, x23, x9, gt
    fabs d9, d9
4:  mov w0, w20
    bl num
    mov x1, x0
    mov x0, x23
    bl join
    bl _gui_trd
    mov x23, x0
    fmov d0, d9
    bl amount
    mov x1, x0
    mov x0, x23
    mov x2, x22
    bl fmt2
    mov x22, x0
    CSTR x23, " \302\2472"          ; dark green
    cbnz w21, 8f
    fcmp d8, #0.0
    cset w24, gt
    CSTR x23, "\302\2477"
.irp n, "gravity", "scale", "waypoint_transmit_range", "waypoint_receive_range"
    ldr x0, [x19, #AR_ATTR]
    CSTR x1, "\n"
    bl _strcmp
    cbz w0, 8f
.endr
.irp n, "burning_time", "fall_damage_multiplier"
    ldr x0, [x19, #AR_ATTR]
    CSTR x1, "\n"
    bl _strcmp
    cmp w0, #0
    cset w9, eq
    eor w24, w24, w9
.endr
    CSTR x23, "\302\2479"
    CSTR x9, "\302\247c"
    cmp w24, #0
    csel x23, x23, x9, ne
8:  mov x0, x23
    mov x1, x22
    bl line2
9:  LEAVE
; amount(d0) -> cstr. format_amount
amount:
    fcmp d0, d0
    b.vs 2f
    fabs d1, d0
    MOV64 x9, 0x7ff0000000000000
    fmov d2, x9
    fcmp d1, d2
    b.ne dec2
    CSTR x0, "\342\210\236"
    CSTR x9, "-\342\210\236"
    fcmp d0, #0.0
    csel x0, x0, x9, gt
    ret
2:  CSTR x0, "NaN"
    ret

; ---------------------------------------------------------------- the whole of it
; An item's tooltip on the screen: its lines, and what a bundle holds under its name: ClientBundleTooltip, blocks/stations.rs draw_bundle_tooltip, draw_bundle_selected_name,
; horizon-items/src/bundle.rs tooltip_layout. The contents come from bundle.s; the wheel and the mouse go there.
.include "bundle.inc"
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _bdl_view, _bdl_scroll, _bdl_hover, _bdl_unselect
    .globl \f
    .weak_definition \f
\f:                                 ; without bundle.s
    mov x0, #0
    ret
.endr
.text
.p2align 2
.zerofill __DATA,__bss,bdl_v,BV_SIZE,4      ; our own copy: a bundle in the bundle asks bundle.s again while it is drawn
.zerofill __DATA,__bss,bdl_h,4,2            ; height of what is above the bar
.zerofill __DATA,__bss,bdl_nl,4,2
.zerofill __DATA,__bss,bdl_tl,8*TL_SIZE,3   ; the empty one's description

; bdl_slot(MN* on screen, w1 slot) -> x0, w1 the same slot in the open menu, -1 for the picker's own
bdl_slot:
    ADR x9, cr_mn
    cmp x0, x9
    b.ne 1f
    UI x0, UI_MENU
    sub w1, w1, #9
    cmp w1, #36
    csinv w1, w1, wzr, ge
1:  ret
; bdl_at() -> x0 MN* or 0, w1 slot under the mouse or -1
bdl_at:
    ENTER
    bl hover_slot
    mov w19, w0
    bl menu_now
    mov w1, w19
    cbz x0, 1f
    bl bdl_slot
1:  LEAVE
; bdl_wheel(s8 lines) -> w0 1 when a bundle took it. AbstractContainerScreen.mouseScrolled
bdl_wheel:
    ENTER
    bl bdl_at
    cbz x0, 1f
    movi d0, #0
    fcvt d1, s8
    bl _bdl_scroll
1:  LEAVE
; bdl_tick(): tick_bundle_hover
bdl_tick:
    ENTER
    bl _ui_top
    cmp w0, #SC_CREATIVE
    ccmp w0, #SC_CONTAINER, #4, ne
    b.ne 1f
    bl bdl_at
    cbz x0, 1f
    bl _bdl_hover
1:  LEAVE
; bdl_shown(const SK*) -> x0 BV* when its tooltip shows what it holds, or 0. item_tooltip.rs bundle_tooltip
bdl_shown:
    ENTER
    mov x19, x0
    CSTR x1, "minecraft:bundle_contents"
    bl shows
    cbz w0, 1f
    mov x0, x19
    bl _bdl_view
    LEAVE
1:  mov x0, #0
    LEAVE
; tl_wrap(const SK*, w1) -> x0 the lines in tl_ptr, those over 170 in pieces, w1 how many, w2 how many of them are the name.
; Tooltip.createForItem, tooltip.rs gather_tooltip
.set TIP_WIDTH, 170
.zerofill __DATA,__bss,tw_ptr,MAX_LINES*8,3
.zerofill __DATA,__bss,tl_whole,4,2         ; 1 = the next one stays whole
tl_wrap:                            ; w1 = 1: they stay whole
    ENTER 16*TL_SIZE
    cbnz w1, 8f
    CSTR x1, "minecraft:tooltip_display"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 1f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "split_lines"
    bl _nbtr_get
    cmp w0, #1
    b.ne 1f
    add x0, sp, #48
    bl _nbtr_int
    cbz x0, 8f
1:  ADR x23, tw_ptr
    mov w19, #0                     ; line
    mov w20, #0                     ; pieces
    mov w21, #1
2:  LDV w9, tl_n
    cmp w19, w9
    b.hs 7f
    ADR x9, tl_ptr
    ldr x24, [x9, x19, lsl #3]
    mov x0, x24
    mov w1, #TIP_WIDTH
    MOV32 w2, 0x10010
    mov x3, sp
    bl _text_wrap
    mov w22, w0
    mov x25, sp
    cmp w22, #1                     ; in one piece: as it is
    csinc w22, w22, wzr, hi
    csel x24, xzr, x24, hi
3:  cmp w20, #MAX_LINES
    b.hs 7f
    mov x0, x24
    cbnz x24, 4f
    mov x0, x25
    bl tl_copy
4:  str x0, [x23, x20, lsl #3]
    add w20, w20, #1
    add x25, x25, #TL_SIZE
    subs w22, w22, #1
    b.ne 3b
    cmp w19, #0
    csel w21, w20, w21, eq
    add w19, w19, #1
    b 2b
7:  mov x0, x23
    mov w1, w20
    mov w2, w21
    LEAVE
8:  ADR x0, tl_ptr
    LDV w1, tl_n
    mov w2, #1
    LEAVE
; tip_of(const SK*): the lines in tl_ptr with the picture of that stack
tip_of:
    ENTER
    mov x19, x0
    mov w20, #0
    mov x21, #0
    LDV w1, tl_whole
    STV wzr, tl_whole
    LDV w9, tl_n
    cbz w9, 9f                      ; tooltip_display hides it
    bl tl_wrap
    mov x23, x0
    mov w24, w1
    mov w25, w2
    mov x0, x19
    bl bdl_shown
    cbz x0, 5f
    mov x19, x0
    ADR x20, bdl_v
    ldp q0, q1, [x19]
    stp q0, q1, [x20]
    mov w21, #0
1:  add x0, x20, #BV_ITEMS
    add x0, x0, x21, lsl #5
    add x1, x19, #BV_ITEMS
    add x1, x1, x21, lsl #5
    bl _item_copy
    add w21, w21, #1
    cmp w21, #12
    b.lo 1b
    ldp w9, w10, [x20, #BV_FULL]
    mov w11, #24
    mul w10, w10, w11
    ldr w9, [x20, #BV_N]
    cbnz w9, 2f
    TR x9, "item.minecraft.bundle.empty.description"
    mov x0, x9
    mov w1, #96
    mov w2, #8
    ADR x3, bdl_tl
    bl _text_wrap
    STV w0, bdl_nl
    add w10, w0, w0, lsl #3
2:  STV w10, bdl_h
    add w20, w10, #21
    ADR x21, bdl_draw
5:  mov x0, x23
    mov w1, w24
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    mov w4, w20
    mov x5, x21
    mov w6, w25
    bl _gui_tooltip_image
9:  LEAVE
; bdl_put(cstr sprite, w1 x, w2 y, w3 w, w4 h)
bdl_put:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
; bdl_draw(w0 x, w1 y, w2 width of the box)
bdl_draw:
    ENTER 16
    stp w0, w2, [sp]
    sub w9, w2, #96
    add w19, w0, w9, asr #1
    mov w20, w1
    ADR x22, bdl_v
    ldr w9, [x22, #BV_N]
    cbnz w9, 2f
    mov w23, #0                     ; empty: it says what it is for
1:  LDV w9, bdl_nl
    cmp w23, w9
    b.hs 6f
    ADR x0, bdl_tl
    mov w9, #TL_SIZE
    umaddl x0, w23, w9, x0
    mov w1, w19
    add w2, w23, w23, lsl #3
    add w2, w2, w20
    MOV32 w3, 0xffaaaaaa
    mov w4, #0
    bl _text_line
    add w23, w23, #1
    b 1b
2:  mov w23, #0                     ; cells from the lower right one on, to the left and up
    ldr w24, [x22, #BV_SHOWN]       ; the last one first
3:  ldr w9, [x22, #BV_ROWS]
    cmp w23, w9, lsl #2
    b.hs 6f
    and w10, w23, #3
    lsr w11, w23, #2
    mov w12, #24
    add w25, w19, #72
    msub w25, w10, w12, w25
    sub w9, w9, #1
    sub w9, w9, w11
    madd w26, w9, w12, w20
    ldr w0, [x22, #BV_HIDDEN]
    cbz w0, 4f
    cbnz w23, 4f
    bl num
    mov x1, x0
    CSTR x0, "+"
    bl join
    add w1, w25, #12
    add w2, w26, #10
    mov w3, #-1
    mov w4, #1
    bl _text_center
    b 5f
4:  cbz w24, 6f
    sub w24, w24, #1
    ldr w9, [x22, #BV_SEL]
    cmp w9, w24
    cset w27, eq
    CSTR x0, "gui/sprites/container/bundle/slot_background"
    CSTR x9, "gui/sprites/container/bundle/slot_highlight_back"
    cmp w27, #0
    csel x0, x0, x9, eq
    mov w1, w25
    mov w2, w26
    mov w3, #24
    mov w4, #24
    bl bdl_put
    add x0, x22, #BV_ITEMS
    add x0, x0, x24, lsl #5
    add w1, w25, #4
    add w2, w26, #4
    mov x3, #0
    bl draw_stack
    cbz w27, 5f
    CSTR x0, "gui/sprites/container/bundle/slot_highlight_front"
    mov w1, w25
    mov w2, w26
    mov w3, #24
    mov w4, #24
    bl bdl_put
5:  add w23, w23, #1
    b 3b
6:  LDV w9, bdl_h
    add w23, w20, w9
    add w23, w23, #4
    ldp w3, w24, [x22, #BV_FILL]
    cbz w3, 7f
    CSTR x0, "gui/sprites/container/bundle/bundle_progressbar_fill"
    CSTR x9, "gui/sprites/container/bundle/bundle_progressbar_full"
    cmp w24, #0
    csel x0, x0, x9, eq
    add w1, w19, #1
    mov w2, w23
    mov w4, #13
    bl bdl_put
7:  CSTR x0, "gui/sprites/container/bundle/bundle_progressbar_border"
    mov w1, w19
    mov w2, w23
    mov w3, #96
    mov w4, #13
    bl bdl_put
    TR x25, "item.minecraft.bundle.full"
    cbnz w24, 71f
    ldr w9, [x22, #BV_N]
    cbnz w9, 8f
    TR x25, "item.minecraft.bundle.empty"
71: mov x0, x25
    add w1, w19, #48
    add w2, w23, #3
    mov w3, #-1
    mov w4, #1
    bl _text_center
8:  ldp w9, w10, [x22, #BV_HIDDEN]  ; the chosen one's name in a box of its own above
    ldr w11, [x22, #BV_SHOWN]
    cmp w10, w11
    b.hs 9f
    add x0, x22, #BV_ITEMS
    add x0, x0, x10, lsl #5
    bl named
    mov x23, x0
    bl _text_width
    mov w24, w0
    ldp w9, w10, [sp]
    add w25, w9, w10, asr #1
    sub w25, w25, w24, lsr #1
    sub w26, w20, #27
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    add w12, w25, w24
    cmp w12, w10
    b.le 81f
    sub w25, w25, #24
    sub w25, w25, w24
    cmp w25, #4
    mov w12, #4
    csel w25, w25, w12, gt
81: add w12, w26, #11
    sub w13, w11, #11
    cmp w12, w11
    csel w26, w13, w26, gt
    mov w0, w25
    mov w1, w26
    mov w2, w24
    mov w3, #8
    bl _gui_tip_box
    mov x0, x23
    mov w1, w25
    mov w2, w26
    mov w3, #-1
    mov w4, #1
    bl _text_draw
9:  LEAVE
