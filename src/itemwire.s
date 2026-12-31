; Item components between the network's form and the saved form our own items have.
; Ported from horizon-client item_sync.rs, item_sync/codec.rs, item_sync/kinetic.rs and
; item_sync/attribute_modifiers.rs (reference/horizon). One shape per component describes both sides, so a new
; component is a new line in the table, not code.
;
; A stack read by _nb_slot keeps the wire patch as a byte array "net", from which it is sent back unchanged.
; _iw_item puts the same components behind it under their saved names ("minecraft:custom_name", and
; "!minecraft:food" for a removed one), where _item_comp_get finds them. So tooltips, names, glint, tools and
; food read a server's stack as they read ours.
;
; Main thread only. What a component names in a registry the server sent comes from net.s, the rest from the pack.
.include "macros.inc"
.include "parity.inc"

.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_SIZE, 48
.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16
.set RB_SIZE, 32

.set IW_TYPES, 256              ; component types we can hold
.set IW_DEPTH, 96               ; shapes inside shapes
.set IW_MAX, 4 << 20            ; bytes one stack may become

; The shapes, one character each, with what follows it:
;   v VarInt -> int    B VarInt -> byte    b flag -> byte    f float    d double    i 4 bytes -> int
;   P packed position -> int array    u uuid -> int array    n NBT as it is    e nothing -> {}
;   s string    a identifier    w, W a string or NBT with its filtered form, {raw, filtered?}    c dye by name    t item template    T the same without a count of 1 and empty components
;   S container slots    k exact component matchers    j component predicates    z cannot be saved
;   r<reg> entry of a registry by id    h<reg>%X holder: an entry, or X written out    H<reg> holder set
;   y<reg> typed data: an entry's id, then a compound, saved as the compound with "id"
;   <a,b/7,c> name by number, counting on from the last number given; <*a,.. takes a for an unknown number
;   'x' a constant, nothing on the wire    @x a shape of the table Lsub
;   [X] list    4X four of them    ~X list, saved as X alone when it holds one    (K V) compound from pairs
;   !X|Y flag: X when set, else Y    ^X|Y|Z; by VarInt
;   {name:X name?X name:X=hex name:X-hex} compound: required, behind a flag, left out when its bytes on the wire are
;   these, and never left out but these when a saved form has done so
.macro CW name, prog
    .section __TEXT,__cstring,cstring_literals
Lcwn\@: .asciz "\name"
Lcwp\@: .asciz "\prog"
    .section __DATA,__const
    .quad Lcwn\@, Lcwp\@
.endm
.section __DATA,__const
.p2align 3
Ltable:
    CW "custom_data", "n"
    CW "max_stack_size", "v"
    CW "max_damage", "v"
    CW "damage", "v"
    CW "unbreakable", "e"
    CW "use_effects", "{can_sprint:b=00 interact_vibrations:b=01 speed_multiplier:f=3e4ccccd}"
    CW "custom_name", "n"
    CW "minimum_attack_charge", "f"
    CW "damage_type", "rdamage_type"
    CW "item_name", "n"
    CW "item_model", "a"
    CW "lore", "[n]"
    CW "rarity", "<*common,uncommon,rare,epic>"
    CW "enchantments", "(renchantment v)"
    CW "stored_enchantments", "(renchantment v)"
    CW "can_place_on", "@p"
    CW "can_break", "@p"
    CW "attribute_modifiers", "[{type:rattribute id:a amount:d operation:<add_value,add_multiplied_base,add_multiplied_total> slot:<any,mainhand,offhand,hand,feet,legs,chest,head,armor,body,saddle>=00 display:^{type:'default'}|{type:'hidden'}|{type:'override' value:n};=00}]"
    CW "custom_model_data", "{floats:[f]-00 flags:[b]-00 strings:[s]-00 colors:[i]-00}"
    CW "tooltip_display", "{split_lines:b=01 hide_tooltip:b=00 hidden_components:[rdata_component_type]-00}"
    CW "repair_cost", "v"
    CW "creative_slot_lock", "e"
    CW "enchantment_glint_override", "b"
    CW "intangible_projectile", "n"
    CW "food", "{nutrition:v saturation:f can_always_eat:b=00}"
    CW "consumable", "{consume_seconds:f-3fcccccd animation:<*none,eat,drink,block,bow,trident,crossbow,spyglass,toot_horn,brush,bundle,spear>-01 sound?@s has_consume_particles:b-01 on_consume_effects:[@c]=00}"
    CW "use_remainder", "T"
    CW "use_cooldown", "{seconds:f cooldown_group?a}"
    CW "damage_resistant", "{types:Hdamage_type}"
    CW "tool", "{rules:[{blocks:Hblock speed?f correct_for_drops?b}] default_mining_speed:f=3f800000 damage_per_block:v=01 can_destroy_blocks_in_creative:b=01}"
    CW "weapon", "{item_damage_per_attack:v=01 disable_blocking_for_seconds:f=00000000}"
    CW "attack_range", "{min_reach:f-00000000 max_reach:f-40400000 min_creative_reach:f-00000000 max_creative_reach:f-40a00000 hitbox_margin:f-3e99999a mob_factor:f-3f800000}"
    CW "enchantable", "{value:v}"
    CW "equippable", "{slot:<mainhand,feet,legs,chest,head,offhand,body,saddle> equip_sound?@s asset_id?a camera_overlay?a allowed_entities?Hentity_type dispensable:b-01 swappable:b-01 damage_on_hurt:b-01 equip_on_interact:b-00 can_be_sheared:b-00 shearing_sound?@s}"
    CW "repairable", "{items:Hitem}"
    CW "glider", "e"
    CW "tooltip_style", "a"
    CW "death_protection", "{death_effects:[@c]=00}"
    CW "blocks_attacks", "{block_delay_seconds:f=00000000 disable_cooldown_scale:f=3f800000 damage_reductions:[{horizontal_blocking_angle:f=42b40000 type?Hdamage_type base:f factor:f}]=01_42b40000_00_00000000_3f800000 item_damage:{threshold:f base:f factor:f}=3f800000_00000000_3f800000 bypassed_by?Hdamage_type block_sound?@s disabled_sound?@s}"
    CW "piercing_weapon", "{deals_knockback:b=01 dismounts:b=00 sound?@s hit_sound?@s}"
    CW "kinetic_weapon", "{contact_cooldown_ticks:v-0a delay_ticks:v-00 dismount_conditions?@k knockback_conditions?@k damage_conditions?@k forward_movement:f-00000000 damage_multiplier:f-3f800000 sound?@s hit_sound?@s}"
    CW "attack_animation", "{type:<none,whack,stab>=01 duration:v=06}"
    CW "interact_animation", "{type:<none,whack,stab>=01 duration:v=06}"
    CW "additional_trade_cost", "v"
    CW "villager_food", "{nutrition:v}"
    CW "block_transformer", "rblock_transformer"
    CW "dispense_behavior", "n"
    CW "dye", "c"
    CW "dyed_color", "i"
    CW "map_id", "v"
    CW "map_decorations", "n"
    CW "map_post_processing", "v"
    CW "charged_projectiles", "[t]"
    CW "bundle_contents", "[t]"
    CW "potion_contents", "{potion?rpotion custom_color?i custom_effects:[@e]=00 custom_name?s}"
    CW "potion_duration_scale", "f"
    CW "suspicious_stew_effects", "[{id:rmob_effect duration:v-a001}]"
    CW "writable_book_content", "{pages:[w]-00}"
    CW "written_book_content", "{title:w author:s generation:v-00 pages:[W]-00 resolved:b-00}"
    CW "trim", "{material:@m pattern:htrim_pattern%{asset_id:a description:n decal:b-00}}"
    CW "debug_stick_state", "n"
    CW "entity_data", "yentity_type"
    CW "bucket_entity_data", "n"
    CW "block_entity_data", "yblock_entity_type"
    CW "instrument", "hinstrument%z"
    CW "provides_trim_material", "@m"
    CW "ominous_bottle_amplifier", "v"
    CW "jukebox_playable", "hjukebox_song%{sound_event:@s description:n length_in_seconds:f comparator_output:v}"
    CW "provides_banner_patterns", "Hbanner_pattern"
    CW "recipes", "n"
    CW "lodestone_tracker", "{target?{dimension:a pos:P} tracked:b=01}"
    CW "firework_explosion", "@x"
    CW "fireworks", "{flight_duration:B-00 explosions:[@x]-00}"
    CW "profile", "!{id:u name:s properties:@r=00 texture?a cape?a elytra?a model?!'slim'|'wide'}|{name?s id?u properties:@r=00 texture?a cape?a elytra?a model?!'slim'|'wide'}"
    CW "note_block_sound", "a"
    CW "banner_patterns", "[{pattern:hbanner_pattern%{asset_id:a translation_key:s} color:c}]"
    CW "base_color", "c"
    CW "pot_decorations", "{back?T left?T right?T front?T}"
    CW "container", "S"
    CW "block_state", "(s s)"
    CW "bees", "[{entity_data:yentity_type ticks_in_hive:v min_ticks_in_hive:v}]"
    CW "sulfur_cube_content", "T"
    CW "lock", "n"
    CW "container_loot", "n"
    CW "break_sound", "@s"
    CW "compostable", "{layers:!i|a}"
    CW "cooking_fuel", "{burn_time:!i|a speed_multiplier:!f|a}"
    CW "brewing_fuel", "{uses:!i|a speed_multiplier:!f|a}"
    CW "mob_visibility", "{targeting_entity_types:Hentity_type visibility:f}"
    CW "villager/variant", "rvillager_type"
    CW "wolf/variant", "rwolf_variant"
    CW "wolf/sound_variant", "rwolf_sound_variant"
    CW "wolf/collar", "c"
    CW "fox/variant", "<red,snow>"
    CW "salmon/size", "<small,medium,large>"
    CW "parrot/variant", "<red_blue,blue,green,yellow_blue,gray>"
    CW "tropical_fish/pattern", "<kob/0,flopper,sunstreak/256,stripey,snooper/512,glitter,dasher/768,blockfish,brinely/1024,betty,spotty/1280,clayfish>"
    CW "tropical_fish/base_color", "c"
    CW "tropical_fish/pattern_color", "c"
    CW "mooshroom/variant", "<red,brown>"
    CW "rabbit/variant", "<brown,white,black,white_splotched,gold,salt,evil/99>"
    CW "pig/variant", "rpig_variant"
    CW "pig/sound_variant", "rpig_sound_variant"
    CW "cow/variant", "rcow_variant"
    CW "cow/sound_variant", "rcow_sound_variant"
    CW "chicken/variant", "rchicken_variant"
    CW "chicken/sound_variant", "rchicken_sound_variant"
    CW "zombie_nautilus/variant", "rzombie_nautilus_variant"
    CW "frog/variant", "rfrog_variant"
    CW "horse/variant", "<white,creamy,chestnut,brown,black,gray,dark_brown>"
    CW "painting/variant", "hpainting_variant%{width:v height:v asset_id:a title?n author?n}"
    CW "llama/variant", "<creamy,white,brown,gray>"
    CW "axolotl/variant", "<lucy,wild,gold,cyan,blue>"
    CW "cat/variant", "rcat_variant"
    CW "cat/sound_variant", "rcat_sound_variant"
    CW "cat/collar", "c"
    CW "sheep/color", "c"
    CW "shulker/color", "c"
    CW "provides_pottery_pattern", "rdecorated_pot_pattern"
    CW "sign_text_front", "@t"
    CW "sign_text_back", "@t"
    CW "waxed", "e"
    CW "cushion/color", "c"
    .quad 0

; Shapes used by name. SUB letter, shape
.macro SUB ch, prog
    .section __TEXT,__cstring,cstring_literals
Lsbp\@: .asciz "\prog"
    .section __DATA,__const
    .quad \ch, Lsbp\@
.endm
Lsub:
    SUB 's', "hsound_event%{sound_id:a range?f}"
    SUB 'e', "{id:rmob_effect amplifier:B=00 duration:v=00 ambient:b=00 show_particles:b=01 show_icon:b-01 hidden_effect?@d}"
    SUB 'd', "{amplifier:B=00 duration:v=00 ambient:b=00 show_particles:b=01 show_icon:b-01 hidden_effect?@d}"
    SUB 'c', "^{type:'minecraft:apply_effects' effects:[@e] probability:f=3f800000}|{type:'minecraft:remove_effects' effects:Hmob_effect}|{type:'minecraft:clear_all_effects'}|{type:'minecraft:teleport_randomly' diameter:f=41800000 directional_particles:b=01}|{type:'minecraft:play_sound' sound:@s};"
    SUB 'k', "{max_duration_ticks:v min_speed:f-00000000 min_relative_speed:f-00000000}"
    SUB 'm', "htrim_material%{palette_id:a description:n}"
    SUB 'p', "~{blocks?Hblock state?(s !s|{min?s max?s}) nbt?n components:k=00 predicates:j=00}"
    SUB 'r', "[{name:s value:s signature?s}]"
    SUB 't', "{messages:4n filtered_messages?4n color:c-0f has_glowing_text:b-00}"
    SUB 'w', "{raw:s filtered?s}"
    SUB 'W', "{raw:n filtered?n}"
    SUB 'x', "{shape:<*small_ball,large_ball,star,creeper,burst> colors:[i]-00 fade_colors:[i]-00 has_trail:b-00 has_twinkle:b-00}"
    .quad 0
.section __TEXT,__cstring,cstring_literals
Ldyes: .asciz "<*white,orange,magenta,light_blue,yellow,lime,pink,gray,light_gray,cyan,purple,blue,brown,green,red,black>"
.section __TEXT,__const
.p2align 3
Lhead: .byte 10, 0, 0, 7, 0, 3      ; how netbuf.s begins a server's blob
    .ascii "net"
    .long 0
.p2align 3

.zerofill __DATA,__bss,iw_keys,IW_TYPES*8,3     ; "minecraft:custom_name" by component type
.zerofill __DATA,__bss,iw_progs,IW_TYPES*8,3    ; its shape, 0 = not in the table
.zerofill __DATA,__bss,iw_damage,4,2            ; type of minecraft:damage + 1, 0 before the first use
.globl _iw_dropped
.zerofill __DATA,__common,_iw_dropped,4,2       ; components left out so far: unnamed entries, bytes left over
.text
.p2align 2

; ---------------------------------------------------------------- the table by type

setup:
    ENTER
    mov w19, #0
1:  CSTR x0, "minecraft:data_component_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 8f
    mov x20, x0
    ADR x9, iw_keys
    str x0, [x9, w19, uxtw #3]
    ADR x21, Ltable
2:  ldr x0, [x21]
    cbz x0, 4f
    add x1, x20, #10                ; past "minecraft:"
    bl _strcmp
    cbz w0, 3f
    add x21, x21, #16
    b 2b
3:  ldr x9, [x21, #8]
    ADR x10, iw_progs
    str x9, [x10, w19, uxtw #3]
    CSTR x0, "damage"
    ldr x1, [x21]
    bl _strcmp
    cbnz w0, 4f
    add w9, w19, #1
    adrp x10, iw_damage@PAGE
    str w9, [x10, iw_damage@PAGEOFF]
4:  add w19, w19, #1
    cmp w19, #IW_TYPES
    b.lo 1b
8:  LEAVE

; ---------------------------------------------------------------- writing NBT
; x19 the packet (RB), x20 the shape, read as it is used, x21 the NBT writer, w22 nesting. A mistake in the packet
; stays in RB_ERR and ends every loop.

.macro ERR label
    ldr x9, [x19, #RB_ERR]
    cbnz x9, \label
.endm
.macro ON ch, label
    cmp w9, #\ch
    b.eq \label
.endm

; p8(w0), p16(w0), p32(w0): a number, high byte first
p8: rev w0, w0
    lsr w0, w0, #24
    mov x2, #1
    b 1f
p16:
    rev16 w0, w0
    mov x2, #2
    b 1f
p32:
    rev w0, w0
    mov x2, #4
1:  stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    mov x0, x21
    add x1, sp, #16
    bl _nbtw_raw
    ldp x29, x30, [sp], #32
    ret

; pkey(x0 cstr): a name
pkey:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
; pspan(x0 ptr, x1 length): the same for bytes that need no change
pspan:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    mov w0, w1
    bl p16
    ldp x1, x2, [sp, #16]
    mov x0, x21
    bl _nbtw_raw
    ldp x29, x30, [sp], #32
    ret

; ptext(x0 ptr, x1 length, w2 flags): a string of the network, UTF-8, in the form NBT has: a character over U+FFFF
; as two surrogates, NUL as two bytes. Flags: 1 "minecraft:" in front when it has no namespace, 2 '#' in front.
ptext:
    ENTER 16
    mov x23, x0
    mov x24, x1
    mov w25, w2
    ldr x26, [x21, #NW_LEN]
    mov w0, #0
    bl p16
    tbz w25, #1, 1f
    mov w0, #'#'
    bl p8
1:  tbz w25, #0, 3f
    mov x0, x23
    mov w1, #':'
    mov x2, x24
    bl _memchr
    cbnz x0, 3f
    mov x0, x21
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _nbtw_raw
3:  mov x27, #0                     ; a run of bytes that stay
4:  cmp x27, x24
    b.hs 5f
    ldrb w9, [x23, x27]
    cbz w9, 5f
    cmp w9, #0xf0
    b.hs 5f
    add x27, x27, #1
    b 4b
5:  mov x0, x21
    mov x1, x23
    mov x2, x27
    bl _nbtw_raw
    add x23, x23, x27
    subs x24, x24, x27
    b.eq 8f
    ldrb w9, [x23]
    cbnz w9, 6f
    mov w0, #0xc080
    bl p16
    add x23, x23, #1
    subs x24, x24, #1
    b.ne 3b
    b 8f
6:  cmp x24, #4
    b.lo 8f
    ldrb w10, [x23, #1]
    ldrb w11, [x23, #2]
    ldrb w12, [x23, #3]
    and w9, w9, #7
    and w10, w10, #0x3f
    and w11, w11, #0x3f
    and w12, w12, #0x3f
    lsl w9, w9, #18
    orr w9, w9, w10, lsl #12
    orr w9, w9, w11, lsl #6
    orr w9, w9, w12
    sub w9, w9, #0x10, lsl #12
    ubfx w10, w9, #10, #10          ; high surrogate D800 + , low DC00 +
    and w11, w9, #0x3ff
    mov w12, #0xed
    strb w12, [sp]
    strb w12, [sp, #3]
    lsr w12, w10, #6
    add w12, w12, #0xa0
    strb w12, [sp, #1]
    and w12, w10, #0x3f
    orr w12, w12, #0x80
    strb w12, [sp, #2]
    lsr w12, w11, #6
    mov w13, #0xb0
    orr w12, w12, w13
    strb w12, [sp, #4]
    and w12, w11, #0x3f
    orr w12, w12, #0x80
    strb w12, [sp, #5]
    mov x0, x21
    mov x1, sp
    mov x2, #6
    bl _nbtw_raw
    add x23, x23, #4
    subs x24, x24, #4
    b.ne 3b
8:  ldp x9, x10, [x21]
    add x9, x9, x26
    sub x10, x10, x26
    sub x10, x10, #2
    mov w11, #65535
    cmp x10, x11
    b.ls 9f
    mov x0, x19
    CSTR x1, "item component text too long"
    bl _nb_fail
    b 10f
9:  rev16 w10, w10
    strh w10, [x9]
10: LEAVE

; ---------------------------------------------------------------- walking a shape

; named(w9 letter): x20 = that shape of Lsub, 0 without one
named:
    ADR x10, Lsub
1:  ldp x11, x20, [x10], #16
    cbz x11, 2f
    cmp x11, x9
    b.ne 1b
    ret
2:  mov x20, #0
    ret

; regspan: x20 at a registry's name -> x0 its start, x1 its length, x20 behind it
regspan:
    mov x0, x20
1:  ldrb w9, [x20]
    sub w11, w9, #'a'               ; w10 stays: put has a type in it
    cmp w11, #26
    b.lo 2f
    cmp w9, #'_'
    b.eq 2f
    cmp w9, #'/'
    b.ne 3f
2:  add x20, x20, #1
    b 1b
3:  sub x1, x20, x0
    ret

; skip: x20 past one shape
skip:
    stp x29, x30, [sp, #-16]!
    ldrb w9, [x20], #1
    ON '[', 1f
    ON '4', 2f
    ON '~', 2f
    ON '(', 3f
    ON '!', 3f
    ON '^', 5f
    ON '{', 6f
    ON '<', 7f
    ON '\'', 8f
    ON '@', 11f
    ON 'r', 9f
    ON 'y', 9f
    ON 'H', 9f
    ON 'h', 10f
    b 99f
1:  bl skip
    b 11f
2:  bl skip
    b 99f
3:  bl skip                         ; K, blank, V and ')'; or X, '|' and Y
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 2b
    b 1b
5:  bl skip
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 5b
    b 99f
6:  ldrb w9, [x20], #1
    cmp w9, #' '
    b.eq 6b
    cmp w9, #'}'
    b.eq 99f
61: ldrb w9, [x20], #1
    cmp w9, #':'
    b.eq 62f
    cmp w9, #'?'
    b.ne 61b
62:
    bl skip
    bl skiphex
    b 6b
7:  ldrb w9, [x20], #1
    cmp w9, #'>'
    b.ne 7b
    b 99f
8:  ldrb w9, [x20], #1
    cmp w9, #'\''
    b.ne 8b
    b 99f
9:  bl regspan
    b 99f
10: bl regspan
    ldrb w9, [x20]
    cmp w9, #'%'
    b.ne 99f
    add x20, x20, #1
    b 2b
11: add x20, x20, #1
99: ldp x29, x30, [sp], #16
    ret

; skiphex: x20 past "=hex" or "-hex", when it is there
skiphex:
    ldrb w9, [x20]
    cmp w9, #'='
    b.eq 1f
    cmp w9, #'-'
    b.ne 2f
1:  ldrb w9, [x20, #1]!
    cmp w9, #' '
    b.eq 2f
    cmp w9, #'}'
    b.ne 1b
2:  ret

; hexbyte: the next byte x20 spells, '_' passed over -> w9, -1 at the end. Uses x10, x11.
hexbyte:
    ldrb w9, [x20]
    cmp w9, #'_'
    b.ne 2f
    add x20, x20, #1
    b hexbyte
2:  cmp w9, #' '
    b.eq 7f
    cmp w9, #'}'
    b.eq 7f
    ldrb w10, [x20, #1]
    add x20, x20, #2
    sub w11, w9, #'0'
    sub w9, w9, #'a' - 10
    cmp w11, #10
    csel w9, w11, w9, lo
    sub w11, w10, #'0'
    sub w10, w10, #'a' - 10
    cmp w11, #10
    csel w10, w11, w10, lo
    orr w9, w10, w9, lsl #4
    ret
7:  mov w9, #-1
    ret

; samehex(x0 ptr, x1 length) -> 1 when x20 stands at "=hex" and these are the bytes. x20 behind it.
samehex:
    ldrb w9, [x20]
    cmp w9, #'-'
    cset w12, ne
    b.eq 0f
    cmp w9, #'='
    b.ne 8f
0:  add x20, x20, #1
1:  mov x13, x30
    bl hexbyte
    mov x30, x13
    tbnz w9, #31, 7f
    cbz x1, 3f
    ldrb w10, [x0], #1
    sub x1, x1, #1
    cmp w10, w9
    csel w12, w12, wzr, eq
    b 1b
3:  mov w12, #0
    b 1b
7:  cmp x1, #0
    csel w0, w12, wzr, eq
    ret
8:  mov w0, #0
    ret

; regname(x0, x1 the registry's name, w2 id) -> cstr or NULL: the server's registries before the pack's
regname:
    stp x29, x30, [sp, #-192]!
    stp x19, x20, [sp, #16]
    mov w19, w2
    cmp x1, #80
    b.hi 8f
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    str x10, [sp, #32]
    ldrh w10, [x9, #8]
    strh w10, [sp, #40]
    add x9, sp, #42
    strb wzr, [x9, x1]
    mov x2, x1
    mov x1, x0
    mov x0, x9
    bl _memcpy
    add x0, sp, #32
    bl _net_reg
    cbz x0, 2f
    mov w1, w19
    add x2, sp, #128
    bl _net_reg_entry
    b 9f
2:  add x0, sp, #32
    mov w1, w19
    bl _reg_name
    b 9f
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #192
    ret

; pentry(x0, x1 registry, w2 id) -> TAG_STRING, or 0 with nothing written when the entry has no name
pentry:
    stp x29, x30, [sp, #-32]!
    bl regname
    cbz x0, 9f
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    mov w2, #1
    bl ptext
    mov w0, #TAG_STRING
9:  ldp x29, x30, [sp], #32
    ret

; pstring(w0 flags as ptext) -> TAG_STRING: a string of the packet
pstring:
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    mov x0, x19
    mov w1, #32767
    add x2, sp, #24
    bl _nb_str
    cbz x0, 9f
    ldr x1, [sp, #24]
    ldr w2, [sp, #16]
    mov x9, x0                      ; nbt.s takes only sound UTF-8: lead bytes, their followers, no short cuts
    add x10, x0, x1
1:  cmp x9, x10
    b.hs 7f
    ldrb w11, [x9], #1
    tbz w11, #7, 1b
    sub x12, x10, x9
    mov w13, #0x80                  ; bounds of the first follower
    mov w14, #0xbf
    sub w15, w11, #0xc2
    cmp w15, #0xdf - 0xc2
    mov w15, #1                     ; followers
    b.ls 4f
    sub w15, w11, #0xe0
    cmp w15, #15
    mov w15, #2
    b.hi 3f
    cmp w11, #0xe0
    mov w16, #0xa0
    csel w13, w16, w13, eq
    cmp w11, #0xed
    mov w16, #0x9f
    csel w14, w16, w14, eq
    b 4f
3:  sub w15, w11, #0xf0
    cmp w15, #4
    mov w15, #3
    b.hi 6f
    cmp w11, #0xf0
    mov w16, #0x90
    csel w13, w16, w13, eq
    cmp w11, #0xf4
    mov w16, #0x8f
    csel w14, w16, w14, eq
4:  cmp x12, x15
    b.lo 6f
5:  ldrb w11, [x9], #1
    cmp w11, w13
    b.lo 6f
    cmp w11, w14
    b.hi 6f
    mov w13, #0x80
    mov w14, #0xbf
    subs w15, w15, #1
    b.ne 5b
    b 1b
6:  mov x0, x19
    CSTR x1, "item component text is no UTF-8"
    bl _nb_fail
    b 9f
7:  bl ptext
9:  mov w0, #TAG_STRING
    ldp x29, x30, [sp], #32
    ret

; settype(x0 mark, w1 type): the byte left open there
.macro SETTYPE mark, type
    ldr x9, [x21, #NW_BUF]
    strb \type, [x9, \mark]
.endm

; emit: one value of shape x20 from the packet, as NBT payload -> w0 its type, x20 behind the shape. 0: the value
; cannot be saved (an entry without a name); it was read all the same, and what is written then is the caller's to cut.
emit:
    stp x29, x30, [sp, #-128]!
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    stp x27, x28, [sp, #48]
    add w22, w22, #1
    cmp w22, #IW_DEPTH
    b.hi Lbig
    ldr x9, [x21, #NW_LEN]
    cmp x9, #IW_MAX >> 12, lsl #12
    b.hi Lbig
    ldrb w9, [x20], #1
    ON 'v', Lv
    ON '{', Lgroup
    ON 'b', Lb
    ON 'r', Lentry
    ON 'n', Ln
    ON 's', Ls
    ON 'a', La
    ON '@', Lat
    ON 'w', Lsubof
    ON 'W', Lsubof
    ON 'f', Lf
    ON '[', Llist
    ON '<', Lenum
    ON '(', Lmap
    ON 'h', Lh
    ON 'H', Lset
    ON 'c', Lc
    ON 'i', Li
    ON 'e', Le
    ON 't', Ltemplate
    ON 'T', Ltemplate
    ON 'S', Lslots
    ON '\'', Lconst
    ON '!', Leither
    ON '^', Lswitch
    ON 'y', Ltyped
    ON 'B', LB
    ON 'd', Ld
    ON '4', Lfour
    ON '~', Lcompact
    ON 'P', LP
    ON 'u', Lu
    ON 'k', Lexact
    ON 'j', Lpredicates
Lz: mov x0, x19                     ; 'z' and mistakes of the table
    CSTR x1, "item component without a saved form"
    bl _nb_fail
    b Lnone
Lbig:
    mov x0, x19
    CSTR x1, "item component too deep or too long"
    bl _nb_fail
Lnone:
    mov w0, #0
Lout:
    sub w22, w22, #1
    ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x27, x28, [sp, #48]
    ldp x29, x30, [sp], #128
    ret

Lv: mov x0, x19
    bl _nb_varint
    bl p32
    mov w0, #TAG_INT
    b Lout
LB: mov x0, x19
    bl _nb_varint
    and w0, w0, #0xff
    bl p8
    mov w0, #TAG_BYTE
    b Lout
Lb: mov x0, x19
    bl _nb_bool
    bl p8
    mov w0, #TAG_BYTE
    b Lout
Lf: mov w23, #TAG_FLOAT
    mov x1, #4
    b 1f
Li: mov w23, #TAG_INT
    mov x1, #4
    b 1f
Ld: mov w23, #TAG_DOUBLE
    mov x1, #8
    b 1f
Lu: mov w0, #4
    bl p32
    mov w23, #TAG_INTS
    mov x1, #16
1:  mov x24, x1
    mov x0, x19
    bl _nb_bytes
    cbz x0, Lnone
    mov x1, x0
    mov x2, x24
    mov x0, x21
    bl _nbtw_raw
    mov w0, w23
    b Lout
LP: mov x0, x19
    add x1, sp, #64
    bl _nb_pos
    mov w0, #3
    bl p32
    ldr w0, [sp, #64]
    bl p32
    ldr w0, [sp, #68]
    bl p32
    ldr w0, [sp, #72]
    bl p32
    mov w0, #TAG_INTS
    b Lout
Le: mov w0, #0
    bl p8
    mov w0, #TAG_COMPOUND
    b Lout
Ls: mov w0, #0
    bl pstring
    b Lout
La: mov w0, #1
    bl pstring
    b Lout

Ln: ldr x23, [x19, #RB_PTR]         ; type, then the payload
    mov x0, x19
    mov x1, #0
    bl _nb_nbt
    cbz w0, Lnone
    mov w24, w0
    ldr x2, [x19, #RB_PTR]
    add x1, x23, #1
    sub x2, x2, x1
    mov x0, x21
    bl _nbtw_raw
    mov w0, w24
    b Lout

Lentry:
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    bl regspan
    mov w2, w23
    bl pentry
    b Lout

Lh: mov x0, x19
    bl _nb_varint
    mov w23, w0
    bl regspan
    cbz w23, 1f
    sub w2, w23, #1
    bl pentry
    mov w23, w0
    ldrb w9, [x20]
    cmp w9, #'%'
    b.ne 2f
    add x20, x20, #1
    bl skip
2:  mov w0, w23
    b Lout
1:  add x20, x20, #1
    bl emit
    b Lout

Lset:
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    bl regspan
    cbnz w23, 1f
    mov w0, #3
    bl pstring
    b Lout
1:  stp x0, x1, [sp, #64]
    tbnz w23, #31, Lz
    sub w23, w23, #1
    mov x0, x19
    bl _nb_left
    cmp x0, x23
    b.lo Lz
    cmp w23, #1
    b.ne 3f
    mov x0, x19
    bl _nb_varint
    mov w2, w0
    ldp x0, x1, [sp, #64]
    bl pentry
    b Lout
3:  ldr x24, [x21, #NW_LEN]
    cmp w23, #0
    mov w9, #TAG_STRING
    csel w0, w9, wzr, ne
    bl p8
    mov w0, w23
    bl p32
    mov w25, #TAG_LIST
4:  cbz w23, 6f
    sub w23, w23, #1
    mov x0, x19
    bl _nb_varint
    ERR Lnone
    mov w2, w0
    ldp x0, x1, [sp, #64]
    bl pentry
    cbnz w0, 4b
    mov w25, #0                     ; one without a name: no set at all, but read on
    b 4b
6:  mov w0, w25
    b Lout

Lc: mov x23, x20                    ; a dye
    ADR x20, Ldyes
    bl emit
    mov x20, x23
    b Lout

Lat:                                ; @x
    ldrb w9, [x20], #1
Lsubof:
    mov x23, x20
    bl named
    cbz x20, Lz
    bl emit
    mov x20, x23
    b Lout

Lconst:
    mov x0, x20
1:  ldrb w9, [x20], #1
    cmp w9, #'\''
    b.ne 1b
    sub x1, x20, x0
    sub x1, x1, #1
    bl pspan
    mov w0, #TAG_STRING
    b Lout

Lenum:
    mov x0, x19
    bl _nb_varint
    mov x23, #0                     ; the name found, x24 its length
    mov w10, #0                     ; number of the next name
    ldrb w9, [x20]
    cmp w9, #'*'
    b.ne 1f
    add x20, x20, #1
    mov x23, x20                    ; the first one, unless another fits
    mov x24, #-1
1:  mov x11, x20
2:  ldrb w9, [x20], #1
    ON ',', 3f
    ON '>', 3f
    ON '/', 3f
    b 2b
3:  sub x12, x20, x11
    sub x12, x12, #1
    cmp x24, #-1
    csel x24, x12, x24, eq
    cmp w9, #'/'
    b.ne 5f
    mov w10, #0
4:  ldrb w9, [x20], #1
    sub w13, w9, #'0'
    cmp w13, #10
    b.hs 5f
    mov w14, #10
    madd w10, w10, w14, w13
    b 4b
5:  cmp w10, w0
    csel x23, x11, x23, eq
    csel x24, x12, x24, eq
    add w10, w10, #1
    cmp w9, #'>'
    b.ne 1b
    cbz x23, Lnone
    mov x0, x23
    mov x1, x24
    bl pspan
    mov w0, #TAG_STRING
    b Lout

Leither:
    mov x0, x19
    bl _nb_bool
    cbz w0, 1f
    bl emit
    mov w23, w0
    add x20, x20, #1
    bl skip
    mov w0, w23
    b Lout
1:  bl skip
    add x20, x20, #1
    bl emit
    b Lout

Lswitch:
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    mov w24, #0
1:  cbz w23, 2f
    bl skip
    b 3f
2:  bl emit
    mov w24, w0
3:  sub w23, w23, #1
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 1b
    tbz w23, #31, Lz                ; past the last one
    mov w0, w24
    b Lout

Ltyped:
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    bl regspan
    stp x0, x1, [sp, #64]
    ldr x24, [x19, #RB_PTR]
    mov x0, x19
    mov x1, #0
    bl _nb_nbt
    cmp w0, #TAG_COMPOUND
    b.ne Lnone
    ldr x2, [x19, #RB_PTR]
    add x1, x24, #1
    sub x2, x2, x1
    sub x2, x2, #1                  ; without its end: the id goes last, where it wins over one in the data
    mov x0, x21
    bl _nbtw_raw
    mov w0, #TAG_STRING
    bl p8
    CSTR x0, "id"
    bl pkey
    ldp x0, x1, [sp, #64]
    mov w2, w23
    bl pentry
    mov w23, w0
    mov w0, #0
    bl p8
    cmp w23, #0
    mov w0, #TAG_COMPOUND
    csel w0, w0, wzr, ne
    b Lout

; Lists. Elements of one type as they are; of several, as vanilla writes them: every one that is no compound
; becomes {"": value}. That shows only at the first odd one, so the list then starts again.
Lcompact:
    mov x0, x19
    bl _nb_list
    cmp w0, #1
    b.ne 1f
    bl emit
    b Lout
1:  mov w28, #0
    b Lelems
Lfour:
    mov w0, #4
    mov w28, #0
    b Lelems
Llist:
    mov x0, x19
    bl _nb_list
    mov w28, #1                     ; bit 0: a ']' follows, bit 1: wrapped
Lelems:
    ; x23 where the list begins, w24 elements to come, w25 their type, w26 how many are written, x27 their shape
    str w0, [sp, #64]
    ldr x9, [x19, #RB_PTR]
    str x9, [sp, #72]
    mov w24, w0
    mov w25, #0
    mov w26, #0
    mov x27, x20
    ldr x23, [x21, #NW_LEN]
    mov w0, #0
    bl p8
    mov w0, #0
    bl p32
1:  cbz w24, 8f
    sub w24, w24, #1
    mov x20, x27
    ldr x9, [x21, #NW_LEN]
    str x9, [sp, #80]
    tbz w28, #1, 2f
    mov w0, #0                      ; room for the type and the empty name
    bl p8
    mov w0, #0
    bl p16
2:  bl emit
    ERR Lnone
    ldr x10, [sp, #80]
    cbnz w0, 3f
    str x10, [x21, #NW_LEN]         ; no name for it: the list goes on without
    b 1b
3:  add w26, w26, #1
    tbnz w28, #1, 5f
    cbnz w25, 4f
    mov w25, w0
4:  cmp w25, w0
    b.eq 1b
    orr w28, w28, #2                ; the odd one
    ldr w24, [sp, #64]
    ldr x9, [sp, #72]
    str x9, [x19, #RB_PTR]
    add x9, x23, #5
    str x9, [x21, #NW_LEN]
    mov w25, #TAG_COMPOUND
    mov w26, #0
    b 1b
5:  cmp w0, #TAG_COMPOUND
    b.eq 6f
    SETTYPE x10, w0
    mov w0, #0
    bl p8
    b 1b
6:  ldp x9, x2, [x21]               ; a compound needs no wrapping
    add x0, x9, x10
    add x1, x0, #3
    sub x2, x2, x10
    sub x2, x2, #3
    add x9, x10, x2
    str x9, [x21, #NW_LEN]
    bl _memmove
    b 1b
8:  mov x20, x27
    bl skip
    and w9, w28, #1
    add x20, x20, x9
    ldr x9, [x21, #NW_BUF]
    add x9, x9, x23
    strb w25, [x9]
    rev w10, w26
    str w10, [x9, #1]
    mov w0, #TAG_LIST
    b Lout

Lmap:                               ; (K V)
    mov x0, x19
    bl _nb_list
    mov w24, w0
    mov x27, x20
1:  cbz w24, 8f
    sub w24, w24, #1
    mov x20, x27
    ldr x23, [x21, #NW_LEN]
    mov w0, #0
    bl p8
    bl emit
    mov w25, w0
    add x20, x20, #1
    bl emit
    ERR Lnone
    cmp w25, #0
    csel w0, w0, wzr, ne
    cbnz w0, 2f
    str x23, [x21, #NW_LEN]
    b 1b
2:  SETTYPE x23, w0
    b 1b
8:  mov x20, x27
    bl skip
    add x20, x20, #1
    bl skip
    add x20, x20, #1
    mov w0, #0
    bl p8
    mov w0, #TAG_COMPOUND
    b Lout

Lgroup:
    mov w28, #TAG_COMPOUND          ; what this gives: 0 once a field cannot be saved
1:  ldrb w9, [x20]
    ON ' ', 7f
    ON '}', 8f
    mov x25, x20                    ; the name
2:  ldrb w9, [x20], #1
    cmp w9, #':'
    b.eq 21f
    cmp w9, #'?'
    b.ne 2b
21:
    sub x26, x20, x25
    sub x26, x26, #1
    cmp w9, #':'
    b.eq 3f
    mov x0, x19
    bl _nb_bool
    cbnz w0, 3f
    bl skip
    b 1b
3:  ldr x23, [x21, #NW_LEN]
    ldr x24, [x19, #RB_PTR]
    mov w0, #0
    bl p8
    mov x0, x25
    mov x1, x26
    bl pspan
    bl emit
    ERR Lnone
    mov w27, w0
    mov x0, x24
    ldr x1, [x19, #RB_PTR]
    sub x1, x1, x24
    bl samehex
    cbz w0, 4f
    str x23, [x21, #NW_LEN]         ; as when it is not there
    b 1b
4:  cbz w27, 5f
    SETTYPE x23, w27
    b 1b
5:  mov w28, #0
    b 1b
7:  add x20, x20, #1
    b 1b
8:  add x20, x20, #1
    mov w0, #0
    bl p8
    mov w0, w28
    b Lout

; ---------------------------------------------------------------- stacks inside components

Ltemplate:                          ; w9 = 't' or 'T'
    mov w27, w9
    mov x28, x20
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    mov x0, x19
    bl _nb_varint
    mov w24, w0
    mov w0, #TAG_STRING
    bl p8
    CSTR x0, "id"
    bl pkey
    CSTR x0, "item"
    mov x1, #4
    mov w2, w23
    bl pentry
    cmp w23, #0                     ; air is no stack
    csel w25, w0, wzr, ne
    cmp w24, #1
    csel w25, w25, wzr, ge
    b.ne 1f
    cmp w27, #'T'
    b.eq 2f
1:  mov w0, #TAG_INT
    bl p8
    CSTR x0, "count"
    bl pkey
    mov w0, w24
    bl p32
2:  ldr x26, [x21, #NW_LEN]
    mov w0, #TAG_COMPOUND
    bl p8
    CSTR x0, "components"
    bl pkey
    ldr x24, [x21, #NW_LEN]
    mov w0, #0
    bl patch
    ERR Lnone
    ldr x9, [x21, #NW_LEN]
    cmp x9, x24
    b.ne 3f
    cmp w27, #'T'
    b.ne 3f
    str x26, [x21, #NW_LEN]
    b 4f
3:  mov w0, #0
    bl p8
4:  mov w0, #0
    bl p8
    mov x20, x28
    cmp w25, #0
    mov w0, #TAG_COMPOUND
    csel w0, w0, wzr, ne
    b Lout

Lslots:                             ; a stack or none by slot -> [{slot, item}]
    mov x28, x20
    mov x0, x19
    bl _nb_list
    mov w24, w0
    mov w25, #0                     ; the slot
    mov w26, #0                     ; how many hold something
    ldr x23, [x21, #NW_LEN]
    mov w0, #0
    bl p8
    mov w0, #0
    bl p32
1:  cmp w25, w24
    b.hs 8f
    mov x0, x19
    bl _nb_bool
    ERR Lnone
    cbz w0, 3f
    ldr x27, [x21, #NW_LEN]
    mov w0, #TAG_INT
    bl p8
    CSTR x0, "slot"
    bl pkey
    mov w0, w25
    bl p32
    mov w0, #TAG_COMPOUND
    bl p8
    CSTR x0, "item"
    bl pkey
    CSTR x20, "t"
    bl emit
    ERR Lnone
    cbnz w0, 2f
    str x27, [x21, #NW_LEN]
    b 3f
2:  mov w0, #0
    bl p8
    add w26, w26, #1
3:  add w25, w25, #1
    b 1b
8:  ldr x9, [x21, #NW_BUF]
    add x9, x9, x23
    cmp w26, #0
    mov w10, #TAG_COMPOUND
    csel w10, w10, wzr, ne
    strb w10, [x9]
    rev w10, w26
    str w10, [x9, #1]
    mov x20, x28
    mov w0, #TAG_LIST
    b Lout

Lexact:                             ; component values a block or item must have
    mov x28, x20
    mov x0, x19
    bl _nb_list
    mov w24, w0
1:  cbz w24, 2f
    sub w24, w24, #1
    mov x0, x19
    bl _nb_varint
    bl component
    ERR Lnone
    b 1b
2:  mov w0, #0
    bl p8
    mov x20, x28
    mov w0, #TAG_COMPOUND
    b Lout

Lpredicates:                        ; flag: a kind of predicate, else a component that must be there; then NBT
    mov x28, x20
    mov x0, x19
    bl _nb_list
    mov w24, w0
1:  cbz w24, 2b
    sub w24, w24, #1
    ldr x23, [x21, #NW_LEN]
    mov w0, #0
    bl p8
    mov x0, x19
    bl _nb_bool
    mov w25, w0
    mov x0, x19
    bl _nb_varint
    mov w2, w0
    CSTR x0, "data_component_predicate_type"
    CSTR x9, "data_component_type"
    mov x1, #29
    mov x10, #19
    cmp w25, #0
    csel x0, x0, x9, ne
    csel x1, x1, x10, ne
    bl pentry
    mov w25, w0
    CSTR x20, "n"
    bl emit
    ERR Lnone
    cmp w25, #0
    csel w0, w0, wzr, ne
    cbnz w0, 3f
    str x23, [x21, #NW_LEN]
    b 1b
3:  SETTYPE x23, w0
    b 1b

; component(w0 type): one component of the packet as an entry of the open compound. Without a saved form nothing is
; written. x20 is lost.
component:
    stp x29, x30, [sp, #-32]!
    str x23, [sp, #16]
    ldr x23, [x21, #NW_LEN]
    ADR x9, iw_progs
    cmp w0, #IW_TYPES
    b.hs 8f
    ldr x20, [x9, w0, uxtw #3]
    cbz x20, 8f
    ADR x9, iw_keys
    ldr x9, [x9, w0, uxtw #3]
    str x9, [sp, #24]
    mov w0, #0
    bl p8
    ldr x0, [sp, #24]
    bl pkey
    bl emit
    ERR 1f
    cbz w0, 1f
    SETTYPE x23, w0
    b 9f
8:  mov x0, x19                     ; how long it is, nobody knows
    CSTR x1, "unknown item component"
    bl _nb_fail
1:  str x23, [x21, #NW_LEN]
    adrp x9, _iw_dropped@PAGE
    ldr w10, [x9, _iw_dropped@PAGEOFF]
    add w10, w10, #1
    str w10, [x9, _iw_dropped@PAGEOFF]
9:  ldr x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; patch(w0 1: every value behind its length, as the blob keeps them): the components of a stack as entries of the
; open compound, then the removed ones. Of a stack itself damage stays out: it is SK_DAMAGE.
patch:
    stp x29, x30, [sp, #-96]!
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    str x27, [sp, #48]
    mov w25, w0
    mov x0, x19
    bl _nb_varint
    mov w23, w0
    mov x0, x19
    bl _nb_varint
    mov w24, w0
1:  cbz w23, 4f
    ERR 9f
    sub w23, w23, #1
    mov x0, x19
    bl _nb_varint
    mov w26, w0
    cbnz w25, 2f
    bl component
    b 1b
2:  mov x0, x19
    bl _nb_list
    mov w27, w0
    mov x0, x19
    mov x1, x27
    bl _nb_bytes
    cbz x0, 9f
    adrp x9, iw_damage@PAGE
    ldr w9, [x9, iw_damage@PAGEOFF]
    add w10, w26, #1
    cmp w9, w10
    b.eq 1b
    mov x1, x0
    mov x2, x27
    add x0, sp, #64                 ; its own reader: a mistake in it is its own
    bl _nb_init
    str x19, [sp, #56]
    add x19, sp, #64
    ldr x27, [x21, #NW_LEN]
    mov w0, w26
    bl component
    ldp x9, x10, [x19]
    ldr x11, [x19, #RB_ERR]
    ldr x19, [sp, #56]
    cbnz x11, 1b
    cmp x9, x10
    b.eq 1b
    str x27, [x21, #NW_LEN]         ; more than its shape says
    adrp x9, _iw_dropped@PAGE
    ldr w10, [x9, _iw_dropped@PAGEOFF]
    add w10, w10, #1
    str w10, [x9, _iw_dropped@PAGEOFF]
    b 1b
4:  str xzr, [sp, #56]              ; x23 and this: a bit for each that has been
41: cbz w24, 9f
    ERR 9f
    sub w24, w24, #1
    mov x0, x19
    bl _nb_varint
    cmp w0, #IW_TYPES
    b.hs 41b
    ADR x9, iw_keys
    ldr x27, [x9, w0, uxtw #3]
    cbz x27, 41b
    cmp w0, #128
    b.hs 42f
    mov x10, #1                     ; a server may name one twice (an item in a bundle)
    lsl x10, x10, x0
    ldr x11, [sp, #56]
    cmp w0, #64
    csel x12, x23, x11, lo
    tst x12, x10
    b.ne 41b
    orr x12, x12, x10
    cmp w0, #64
    csel x23, x12, x23, lo
    csel x11, x12, x11, hs
    str x11, [sp, #56]
42: mov w0, #TAG_COMPOUND
    bl p8
    mov x0, x27
    bl _strlen
    mov w26, w0
    add w0, w0, #1
    bl p16
    mov w0, #'!'
    bl p8
    mov x0, x21
    mov x1, x27
    mov x2, x26
    bl _nbtw_raw
    mov w0, #0
    bl p8
    b 41b
9:  ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldr x27, [sp, #48]
    ldp x29, x30, [sp], #96
    ret

; _iw_item(SK*): gives a stack as _nb_slot, _nb_slot_delim and _nb_template leave it the saved form of its
; components as well. Stacks of our own, plain ones and those already done stay as they are.
FN _iw_item
    ldr x9, [x0, #SK_COMP]
    cbz x9, 1f
    ldr w10, [x9, #CM_LEN]
    cmp w10, #14
    b.lo 1f
    ldr x11, [x9, #CM_BYTES]
    ADR x12, Lhead
    ldr x12, [x12]
    cmp x11, x12
    b.ne 1f
    ldr w11, [x9, #CM_BYTES+9]
    rev w11, w11
    sub w10, w10, #14
    cmp w10, w11
    b.eq 2f
1:  ret
2:  ENTER RB_SIZE + NW_SIZE
    mov x23, x0
    mov x24, x9
    mov w25, w11
    adrp x9, iw_damage@PAGE
    ldr w9, [x9, iw_damage@PAGEOFF]
    cbnz w9, 3f
    bl setup
3:  mov x19, sp
    add x21, sp, #RB_SIZE
    mov w22, #0
    mov x0, x19
    add x1, x24, #CM_BYTES+13
    mov x2, x25
    bl _nb_init
    mov x0, x21
    bl _nbtw_init
    mov x0, x21
    add x1, x24, #CM_BYTES
    add x2, x25, #13
    bl _nbtw_raw
    mov w0, #1
    bl patch
    ldr x9, [x21, #NW_LEN]
    add x10, x25, #13
    cmp x9, x10
    b.eq 8f
    mov w0, #0
    bl p8
    ldr x26, [x21, #NW_LEN]
    add x0, x26, #CM_BYTES
    bl _rt_alloc
    mov x27, x0
    mov w9, #1
    stp w9, w26, [x27, #CM_REFS]
    add x0, x27, #CM_BYTES
    ldr x1, [x21, #NW_BUF]
    mov x2, x26
    bl _memcpy
    add x0, x27, #CM_BYTES
    mov x1, x26
    bl _rt_hash64
    str x0, [x27, #CM_HASH]
    str x27, [x23, #SK_COMP]
    mov x0, x24
    bl _item_comp_release
8:  mov x0, x21
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- the saved form to the wire
; x19 the packet writer (WB), x20 the shape, x21 the value (NV), w22 nesting. put gives 1, or 0 when the value does not
; fit the shape: then x20 and what was written are the caller's to put right.

.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NI_SIZE, 32
.set WB_BUF, 0
.set WB_LEN, 8
.set WB_SIZE, 32

; id(x0, x1 registry's name, NV x21 a string) -> w0 the entry's id or -1
id:
    stp x29, x30, [sp, #-432]!
    stp x19, x20, [sp, #16]
    ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    cmp x1, #80
    b.hi 8f
    mov x19, x0
    mov x20, x1
    add x0, sp, #32
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcpy
    add x0, sp, #42
    strb wzr, [x0, x20]
    mov x1, x19
    mov x2, x20
    bl _memcpy
    mov x0, x21                     ; its name, with the namespace
    add x1, sp, #138
    mov x2, #256
    bl _nbtr_str
    cmp w0, #1
    b.lt 8f
    cmp w0, #255
    b.hs 8f
    add x19, sp, #138
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    sub x19, x19, #10
    mov x0, x19
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcpy
1:  add x0, sp, #32
    bl _net_reg
    cbz x0, 2f
    mov x1, x19
    bl _net_reg_index
    b 9f
2:  add x0, sp, #32
    mov x1, x19
    bl _reg_find
    b 9f
8:  mov w0, #-1
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #432
    ret

; wtext(x0 ptr, x1 length, w2 flags as ptext): a string of NBT as the network has it, its VarInt length first
wtext:
    ENTER
    mov x23, x0
    mov x24, x1
    mov w25, w2
    add x26, x23, x24
    mov x27, #0                     ; bytes it takes
    mov x9, x23
1:  cmp x9, x26
    b.hs 3f
    bl unpair
    add x27, x27, x11
    b 1b
3:  mov x28, #0
    tbz w25, #0, 4f
    mov x0, x23
    mov w1, #':'
    mov x2, x24
    bl _memchr
    cbnz x0, 4f
    mov x28, #10
4:  add w1, w27, w28
    ubfx w9, w25, #1, #1
    add w1, w1, w9
    mov x0, x19
    bl _nw_varint
    tbz w25, #1, 5f
    mov x0, x19
    mov w1, #'#'
    bl _nw_u8
5:  mov x0, x19
    CSTR x1, "minecraft:"
    mov x2, x28
    bl _nw_bytes
    mov x0, x19
    mov x1, x27
    bl _nw_room
    mov x12, x0
    mov x9, x23
6:  cmp x9, x26
    b.hs 9f
    bl unpair
    cmp x11, #4
    b.eq 7f
    strb w10, [x12], #1             ; a byte as it is, or the NUL
    b 6b
7:  lsr w13, w10, #18
    orr w13, w13, #0xf0
    strb w13, [x12], #1
    mov w14, #0x80
    ubfx w13, w10, #12, #6
    orr w13, w13, w14
    strb w13, [x12], #1
    ubfx w13, w10, #6, #6
    orr w13, w13, w14
    strb w13, [x12], #1
    ubfx w13, w10, #0, #6
    orr w13, w13, w14
    strb w13, [x12], #1
    b 6b
9:  LEAVE
; unpair: x9 at a byte of NBT text, x26 its end -> w10, x11: that byte and 1, or a character over U+FFFF and 4. x9
; behind it. Keeps x12; uses x13-x16.
unpair:
    ldrb w10, [x9], #1
    mov x11, #1
    cmp w10, #0xc0
    b.eq 2f
    cmp w10, #0xed
    b.ne 1f
    sub x13, x26, x9
    cmp x13, #5
    b.lo 1f
    ldrb w13, [x9]
    ldrb w14, [x9, #2]
    ldrb w15, [x9, #3]
    lsr w16, w13, #4
    cmp w16, #0xa
    b.ne 1f
    cmp w14, #0xed
    b.ne 1f
    lsr w16, w15, #4
    cmp w16, #0xb
    b.ne 1f
    and w13, w13, #15
    and w15, w15, #15
    ldrb w14, [x9, #1]
    and w14, w14, #0x3f
    orr w13, w14, w13, lsl #6
    ldrb w14, [x9, #4]
    and w14, w14, #0x3f
    orr w15, w14, w15, lsl #6
    orr w10, w15, w13, lsl #10
    add w10, w10, #0x10, lsl #12
    add x9, x9, #5
    mov x11, #4
1:  ret
2:  cmp x9, x26
    b.hs 1b
    ldrb w13, [x9]
    cmp w13, #0x80
    b.ne 1b
    add x9, x9, #1
    mov w10, #0
    ret

; payload(NV x21) -> x1 its first byte, x2 its length: what stands behind type and name
payload:
    ldp x1, x2, [x21, #NV_PTR]
    ldr w9, [x21, #NV_TYPE]
    mov x10, #0
    cmp w9, #TAG_STRING
    mov x11, #2
    csel x10, x11, x10, eq
    cmp w9, #TAG_LIST
    mov x11, #5
    csel x10, x11, x10, eq
    mov x11, #4
    cmp w9, #7
    csel x10, x11, x10, eq
    cmp w9, #TAG_INTS
    csel x10, x11, x10, hs
    sub x1, x1, x10
    sub x2, x2, x1
    ret

; field(x0 name, x1 its length, NV *out x2) -> its type in the compound x21, 0 without it
field:
    stp x29, x30, [sp, #-96]!
    str x2, [sp, #16]
    cmp x1, #63
    b.hi 8f
    add x9, sp, #24
    strb wzr, [x9, x1]
    mov x2, x1
    mov x1, x0
    mov x0, x9
    bl _memcpy
    ldr x0, [sp, #16]
    mov x1, x21
    add x2, sp, #24
    bl _nbtr_get
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #96
    ret

; Frame of put: 16-63 registers, 64 NV, 112 NI, 144 room
put:
    stp x29, x30, [sp, #-176]!
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    stp x27, x28, [sp, #48]
    add w22, w22, #1
    cmp w22, #IW_DEPTH
    b.hi Pno
    ldr x9, [x19, #WB_LEN]
    cmp x9, #IW_MAX >> 12, lsl #12
    b.hi Pno
    ldr w10, [x21, #NV_TYPE]
    ldrb w9, [x20], #1
    ON '{', Pgroup
    ON '@', Pat
    ON 'n', Pn
    ON 's', Ps
    ON 'a', Pa
    ON 'r', Preg
    ON '[', Plist
    ON '<', Penum
    ON '(', Pmap
    ON 'h', Ph
    ON 'H', Pset
    ON 'c', Pc
    ON 'e', Pe
    ON 't', Ptemplate
    ON 'T', Ptemplate
    ON 'S', Pslots
    ON '\'', Pconst
    ON '!', Peither
    ON '^', Pswitch
    ON 'y', Ptyped
    ON '4', Pfour
    ON '~', Pcompact
    ON 'w', Pw
    ON 'W', Pw
    ON 'P', Pp
    ON 'u', Pu
    ON 'k', Pexact
    ON 'j', Ppredicates
    sub w10, w10, #1                ; numbers, of whatever type
    cmp w10, #TAG_DOUBLE
    b.hs Pno
    ON 'f', Pf
    ON 'd', Pd
    ON 'v', Pv
    ON 'b', Pb
    ON 'B', PB
    ON 'i', Pi
Pno:
    mov w0, #0
    b Pout
Pyes:
    mov w0, #1
Pout:
    sub w22, w22, #1
    ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x27, x28, [sp, #48]
    ldp x29, x30, [sp], #176
    ret

Pv: mov x0, x21
    bl _nbtr_int
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    b Pyes
PB: mov x0, x21
    bl _nbtr_int
    and w1, w0, #0xff
    mov x0, x19
    bl _nw_varint
    b Pyes
Pb: mov x0, x21
    bl _nbtr_int
    cmp x0, #0
    cset w1, ne
    mov x0, x19
    bl _nw_u8
    b Pyes
Pi: mov x0, x21
    bl _nbtr_int
    mov w1, w0
    mov x0, x19
    bl _nw_i32
    b Pyes
Pf: ldr w9, [x21, #NV_TYPE]         ; a float as its bits, so NaNs live
    cmp w9, #TAG_FLOAT
    b.eq Praw
    mov x0, x21
    bl _nbtr_num
    fcvt s0, d0
    mov x0, x19
    bl _nw_f32
    b Pyes
Pd: mov x0, x21
    bl _nbtr_num
    mov x0, x19
    bl _nw_f64
    b Pyes
Praw:
    bl payload
    mov x0, x19
    bl _nw_bytes
    b Pyes
Pp: mov w23, #3
    b 1f
Pu: mov w23, #4
1:  cmp w10, #TAG_INTS
    b.ne Pno
    ldr w9, [x21, #NV_COUNT]
    cmp w9, w23
    b.ne Pno
    ldr x9, [x21, #NV_PTR]
    cmp w23, #4
    b.eq 2f
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [sp, #144]
    str w12, [sp, #152]
    mov x0, x19
    add x1, sp, #144
    bl _nw_pos
    b Pyes
2:  mov x0, x19
    mov x1, x9
    mov x2, #16
    bl _nw_bytes
    b Pyes
Pe: cmp w10, #TAG_COMPOUND
    b.ne Pno
    b Pyes
Pn: mov x0, x19
    mov w1, w10
    bl _nw_u8
    b Praw
Ps: mov w2, #0
    b 1f
Pa: mov w2, #1
1:  cmp w10, #TAG_STRING
    b.ne Pno
    ldr x0, [x21, #NV_PTR]
    ldr w1, [x21, #NV_COUNT]
    bl wtext
    b Pyes

Preg:
    bl regspan
    bl id
    tbnz w0, #31, Pno
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    b Pyes
Ph: bl regspan
    cmp w10, #TAG_STRING
    b.ne 1f
    bl id
    tbnz w0, #31, Pno
    add w1, w0, #1
    mov x0, x19
    bl _nw_varint
    ldrb w9, [x20]
    cmp w9, #'%'
    b.ne Pyes
    add x20, x20, #1
    bl skip
    b Pyes
1:  ldrb w9, [x20], #1
    cmp w9, #'%'
    b.ne Pno
    mov x0, x19
    mov w1, #0
    bl _nw_varint
    bl put
    b Pout

Pset:
    bl regspan
    mov x23, x0
    mov x24, x1
    cmp w10, #TAG_LIST
    b.eq 2f
    cmp w10, #TAG_STRING
    b.ne Pno
    ldr w9, [x21, #NV_COUNT]
    cbz w9, Pno
    ldr x9, [x21, #NV_PTR]
    ldrb w9, [x9]
    cmp w9, #'#'
    b.ne 1f
    mov x0, x19
    mov w1, #0
    bl _nw_varint
    ldr x0, [x21, #NV_PTR]
    add x0, x0, #1
    ldr w1, [x21, #NV_COUNT]
    sub w1, w1, #1
    mov w2, #1
    bl wtext
    b Pyes
1:  mov x0, x19
    mov w1, #2
    bl _nw_varint
    mov x0, x23
    mov x1, x24
    bl id
    tbnz w0, #31, Pno
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    b Pyes
2:  ldr w1, [x21, #NV_COUNT]
    add w1, w1, #1
    mov x0, x19
    bl _nw_varint
    add x0, sp, #112
    mov x1, x21
    bl _nbtr_iter
    mov x25, x21
3:  add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 4f
    add x21, sp, #64
    mov x0, x23
    mov x1, x24
    bl id
    mov x21, x25
    tbnz w0, #31, Pno
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    b 3b
4:  b Pyes

Pc: mov x23, x20
    ADR x20, Ldyes
    bl put
    mov x20, x23
    b Pout
Pat:
    ldrb w9, [x20], #1
Psub:
    mov x23, x20
    bl named
    cbz x20, Pno
    bl put
    mov x20, x23
    b Pout
Pw: mov w24, w9                     ; {raw, filtered?}, or the raw one alone
    cmp w10, #TAG_COMPOUND
    b.ne 1f
    CSTR x0, "raw"
    mov x1, #3
    add x2, sp, #64
    bl field
    mov w9, w24
    cbnz w0, Psub
1:  mov x23, x20
    CSTR x20, "s"
    CSTR x9, "n"
    cmp w24, #'w'
    csel x20, x20, x9, eq
    bl put
    mov x20, x23
    cbz w0, Pno
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    b Pyes

; same(x0 ptr, x1 length) -> 1 when the value is this string
same:
    ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 2f
    ldr w9, [x21, #NV_COUNT]
    cmp x9, x1
    b.ne 2f
    ldr x10, [x21, #NV_PTR]
1:  cbz x1, 3f
    sub x1, x1, #1
    ldrb w9, [x0, x1]
    ldrb w11, [x10, x1]
    cmp w9, w11
    b.eq 1b
2:  mov w0, #0
    ret
3:  mov w0, #1
    ret
Pconst:
    mov x0, x20
1:  ldrb w9, [x20], #1
    cmp w9, #'\''
    b.ne 1b
    sub x1, x20, x0
    sub x1, x1, #1
    bl same
    b Pout
Penum:
    mov w23, #0                     ; number of the next name
    mov w24, #-1                    ; the number found
    ldrb w9, [x20]
    cmp w9, #'*'
    cinc x20, x20, eq
1:  mov x25, x20
2:  ldrb w9, [x20], #1
    ON ',', 3f
    ON '>', 3f
    ON '/', 3f
    b 2b
3:  sub x26, x20, x25
    sub x26, x26, #1
    cmp w9, #'/'
    b.ne 5f
    mov w23, #0
4:  ldrb w9, [x20], #1
    sub w13, w9, #'0'
    cmp w13, #10
    b.hs 5f
    mov w14, #10
    madd w23, w23, w14, w13
    b 4b
5:  mov w27, w9
    mov x0, x25
    mov x1, x26
    bl same
    cmp w0, #0
    csel w24, w23, w24, ne
    add w23, w23, #1
    cmp w27, #'>'
    b.ne 1b
    cmn w24, #1
    b.eq Pno
    mov x0, x19
    mov w1, w24
    bl _nw_varint
    b Pyes

Peither:                            ; the first one that takes the value
    mov x23, x20
    ldr x24, [x19, #WB_LEN]
    mov x0, x19
    mov w1, #1
    bl _nw_u8
    bl put
    cbz w0, 1f
    add x20, x20, #1
    bl skip
    b Pyes
1:  mov x20, x23
    str x24, [x19, #WB_LEN]
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    bl skip
    add x20, x20, #1
    bl put
    b Pout
Pswitch:
    mov w23, #0
    ldr x24, [x19, #WB_LEN]
1:  mov x25, x20
    mov x0, x19
    mov w1, w23
    bl _nw_varint
    bl put
    cbnz w0, 2f
    str x24, [x19, #WB_LEN]
    mov x20, x25
    bl skip
    add w23, w23, #1
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 1b
    b Pno
2:  ldrb w9, [x20], #1              ; past the others
    cmp w9, #'|'
    b.ne Pyes
    bl skip
    b 2b

Ptyped:                             ; the id, then the compound without it
    bl regspan
    cmp w10, #TAG_COMPOUND
    b.ne Pno
    stp x0, x1, [sp, #144]
    CSTR x0, "id"
    mov x1, #2
    add x2, sp, #64
    bl field
    cbz w0, Pno
    ldp x0, x1, [sp, #144]
    mov x23, x21
    add x21, sp, #64
    bl id
    mov x21, x23
    tbnz w0, #31, Pno
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    mov x0, x19
    mov w1, #TAG_COMPOUND
    bl _nw_u8
    add x0, sp, #112
    mov x1, x21
    bl _nbtr_iter
1:  add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 2f
    ldr w9, [sp, #64+NV_KEYLEN]
    ldr x1, [sp, #64+NV_KEY]
    cmp w9, #2
    b.ne 11f
    ldrb w10, [x1]
    ldrb w11, [x1, #1]
    cmp w10, #'i'
    mov w12, #'d'
    ccmp w11, w12, #0, eq
    b.eq 1b
11: sub x1, x1, #3                  ; type and length stand before the name
    ldr x2, [sp, #64+NV_END]
    sub x2, x2, x1
    mov x0, x19
    bl _nw_bytes
    b 1b
2:  mov x0, x19
    mov w1, #0
    bl _nw_u8
    b Pyes

Pcompact:
    cmp w10, #TAG_LIST
    b.eq 1f
    mov x0, x19
    mov w1, #1
    bl _nw_varint
    bl put
    b Pout
1:  mov w28, #0
    b 2f
Pfour:
    ldr w9, [x21, #NV_COUNT]
    cmp w9, #4
    b.ne Pno
    mov w28, #2
    b 2f
Plist:
    mov w28, #1
2:  mov x27, x20                    ; w28 bit 0: a ']' follows, bit 1: no count
    cmp w10, #TAG_LIST
    b.eq 3f
    cmp w10, #TAG_INTS              ; [I; 1, 2] for numbers
    b.ne Pno
    ldrb w9, [x20]
    cmp w9, #'i'
    b.ne Pno
    ldr w1, [x21, #NV_COUNT]
    mov x0, x19
    bl _nw_varint
    bl payload
    add x1, x1, #4
    sub x2, x2, #4
    mov x0, x19
    bl _nw_bytes
    b 6f
3:  tbnz w28, #1, 4f
    ldr w1, [x21, #NV_COUNT]
    mov x0, x19
    bl _nw_varint
4:  add x0, sp, #112
    mov x1, x21
    bl _nbtr_iter
    mov x23, x21
5:  add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 6f
    mov x20, x27
    add x21, sp, #64
    bl put
    mov x21, x23
    cbz w0, Pno
    b 5b
6:  mov x20, x27
    bl skip
    and w9, w28, #1
    add x20, x20, x9
    b Pyes

; count(x21) -> w0 entries of a compound
count:
    stp x29, x30, [sp, #-112]!
    str x23, [sp, #96]
    mov w23, #0
    add x0, sp, #16
    mov x1, x21
    bl _nbtr_iter
1:  add x0, sp, #16
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 2f
    add w23, w23, #1
    b 1b
2:  mov w0, w23
    ldr x23, [sp, #96]
    ldp x29, x30, [sp], #112
    ret
Pmap:
    cmp w10, #TAG_COMPOUND
    b.ne Pno
    mov x27, x20
    bl count
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    add x0, sp, #112
    mov x1, x21
    bl _nbtr_iter
    mov x23, x21
1:  add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 2f
    ldp q0, q1, [sp, #64]           ; its name as a string of its own
    stp q0, q1, [sp, #-48]!
    ldr x9, [sp, #48+64+NV_KEY]
    ldr w10, [sp, #48+64+NV_KEYLEN]
    add x11, x9, x10
    stp x9, x11, [sp, #NV_PTR]
    mov w11, #TAG_STRING
    stp w11, w10, [sp, #NV_TYPE]
    mov x21, sp
    mov x20, x27
    bl put
    add sp, sp, #48
    cbz w0, 3f
    add x20, x20, #1
    add x21, sp, #64
    bl put
    cbz w0, 3f
    mov x21, x23
    b 1b
2:  mov x20, x27
    bl skip
    add x20, x20, #1
    bl skip
    add x20, x20, #1
    b Pyes
3:  mov x21, x23
    b Pno

Pgroup:
    cmp w10, #TAG_COMPOUND
    b.ne Pno
1:  ldrb w9, [x20]
    ON ' ', 7f
    ON '}', 8f
    mov x25, x20
2:  ldrb w9, [x20], #1
    cmp w9, #':'
    b.eq 21f
    cmp w9, #'?'
    b.ne 2b
21: mov w24, w9
    mov x0, x25
    sub x1, x20, x25
    sub x1, x1, #1
    add x2, sp, #64
    bl field
    mov w26, w0
    cmp w24, #'?'
    b.ne 3f
    cmp w0, #0
    cset w1, ne
    mov x0, x19
    bl _nw_u8
    cbnz w26, 4f
    bl skip
    b 1b
3:  cbz w26, 5f
4:  mov x23, x21
    add x21, sp, #64
    bl put
    mov x21, x23
    cbz w0, Pno
    bl skiphex
    b 1b
5:  bl skip                         ; left out: what that stands for
    ldrb w9, [x20]
    cmp w9, #'='
    b.eq 6f
    cmp w9, #'-'
    b.ne Pno
6:  add x20, x20, #1
61: bl hexbyte
    tbnz w9, #31, 1b
    mov w1, w9
    mov x0, x19
    bl _nw_u8
    b 61b
7:  add x20, x20, #1
    b 1b
8:  add x20, x20, #1
    b Pyes

Ptemplate:
    cmp w10, #TAG_COMPOUND
    b.ne Pno
    mov x23, x21
    CSTR x0, "id"
    mov x1, #2
    add x2, sp, #64
    bl field
    cbz w0, Pno
    add x21, sp, #64
    CSTR x0, "item"
    mov x1, #4
    bl id
    mov x21, x23
    cmp w0, #0
    b.le Pno
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    CSTR x0, "count"
    mov x1, #5
    add x2, sp, #64
    bl field
    mov w1, #1
    cbz w0, 1f
    add x0, sp, #64
    bl _nbtr_int
    mov w1, w0
    cmp w1, #1
    b.lt Pno
1:  mov x0, x19
    bl _nw_varint
    CSTR x0, "components"
    mov x1, #10
    add x2, sp, #64
    bl field
    str w0, [sp, #64+NV_TYPE]       ; without any: a type that has no entries
    add x21, sp, #64
    mov w0, #0
    bl wpatch
    mov x21, x23
    b Pyes

Pslots:                             ; [{slot, item}] -> a flag and a stack by slot
    cmp w10, #TAG_LIST
    b.ne Pno
    mov x23, x21
    mov w24, #0                     ; slots to write
    mov w25, #0
    b 5f
1:  add x0, sp, #112                ; the entry of slot w25, or the highest slot at first
    mov x1, x23
    bl _nbtr_iter
    mov w26, #0
2:  add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 4f
    add x21, sp, #64
    CSTR x0, "slot"
    mov x1, #4
    ldp q0, q1, [sp, #112]          ; what it finds goes over the walk, which is saved around it
    stp q0, q1, [sp, #-32]!
    add x2, sp, #32+112
    bl field
    mov w27, #0
    cbz w0, 3f
    add x0, sp, #32+112
    bl _nbtr_int
    mov w27, w0
3:  ldp q0, q1, [sp], #32
    stp q0, q1, [sp, #112]
    mov x21, x23
    cmp w27, #255
    b.hi Pno
    cbnz w28, 31f
    cmp w27, w24
    csinc w24, w24, w27, lo
    b 2b
31: cmp w27, w25
    b.ne 2b
    add x21, sp, #64
    CSTR x0, "item"
    mov x1, #4
    add x2, sp, #64
    bl field
    mov x21, x23
    mov w26, w0
4:  cbnz w28, 6f
    mov w28, #1
    mov x0, x19
    mov w1, w24
    bl _nw_varint
    b 7f
5:  mov w28, #0
    b 1b
6:  cmp w26, #0
    cset w1, ne
    mov x0, x19
    bl _nw_u8
    cbz w26, 61f
    mov x27, x20
    CSTR x20, "t"
    add x21, sp, #64
    bl put
    mov x21, x23
    mov x20, x27
    cbz w0, Pno
61: add w25, w25, #1
7:  cmp w25, w24
    b.lo 1b
    b Pyes

Pexact:
    cmp w10, #TAG_COMPOUND
    b.ne Pno
    mov w0, #1
    bl wpatch
    b Pyes
Ppredicates:
    cmp w10, #TAG_COMPOUND
    b.ne Pno
    bl count
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    add x0, sp, #112
    mov x1, x21
    bl _nbtr_iter
    mov x23, x21
1:  mov x21, x23
    add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, Pyes
    ldp q0, q1, [sp, #64]
    stp q0, q1, [sp, #-48]!
    ldr x9, [sp, #48+64+NV_KEY]
    ldr w10, [sp, #48+64+NV_KEYLEN]
    add x11, x9, x10
    stp x9, x11, [sp, #NV_PTR]
    mov w11, #TAG_STRING
    stp w11, w10, [sp, #NV_TYPE]
    mov x21, sp
    mov w24, #1
    CSTR x0, "data_component_predicate_type"
    mov x1, #29
    bl id
    tbz w0, #31, 2f
    mov w24, #0
    CSTR x0, "data_component_type"
    mov x1, #19
    bl id
2:  add sp, sp, #48
    mov w25, w0
    mov x21, x23
    tbnz w0, #31, Pno
    mov x0, x19
    mov w1, w24
    bl _nw_u8
    mov x0, x19
    mov w1, w25
    bl _nw_varint
    add x21, sp, #64
    mov x24, x20
    CSTR x20, "n"
    bl put
    mov x20, x24
    b 1b

; wpatch(w0 0 a patch, 1 the same without removed ones, 2 as the blob keeps it: every value behind its length, no
; damage): the components of compound x21, by type. One that does not fit its shape stays out.
.set WP_WB, 96
.set WP_SIZE, WP_WB + WB_SIZE
wpatch:
    stp x29, x30, [sp, #-WP_SIZE]!
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    stp x19, x20, [sp, #48]
    str x21, [sp, #64]
    ; [sp,#72] added, [sp,#76] removed. The values go to a buffer of their own first: their number stands before them
    str xzr, [sp, #72]
    mov w23, w0
    add x0, sp, #WP_WB
    bl _nw_init
    sub sp, sp, #NV_SIZE
    mov w24, #0
1:  ADR x9, iw_keys
    ldr x2, [x9, w24, uxtw #3]
    cbz x2, 4f
    ADR x9, iw_progs
    ldr x20, [x9, w24, uxtw #3]
    cbz x20, 3f
    cmp w23, #2
    b.ne 11f
    adrp x9, iw_damage@PAGE
    ldr w9, [x9, iw_damage@PAGEOFF]
    add w10, w24, #1
    cmp w9, w10
    b.eq 3f
11: mov x0, sp
    ldr x1, [sp, #NV_SIZE+64]
    bl _nbtr_get
    cbz w0, 3f
    add x19, sp, #NV_SIZE+WP_WB
    ldr x25, [x19, #WB_LEN]
    mov x0, x19
    mov w1, w24
    bl _nw_varint
    ldr x26, [x19, #WB_LEN]
    mov x21, sp
    bl put
    cbz w0, 2f
    ldr w9, [sp, #NV_SIZE+72]
    add w9, w9, #1
    str w9, [sp, #NV_SIZE+72]
    cmp w23, #2
    b.ne 3f
    bl lengthen
    b 3f
2:  str x25, [x19, #WB_LEN]
    adrp x9, _iw_dropped@PAGE
    ldr w10, [x9, _iw_dropped@PAGEOFF]
    add w10, w10, #1
    str w10, [x9, _iw_dropped@PAGEOFF]
3:  add w24, w24, #1
    cmp w24, #IW_TYPES
    b.lo 1b
4:  cmp w23, #1
    b.eq 7f
    mov w24, #0                     ; the removed ones: "!minecraft:name"
5:  ADR x9, iw_keys
    ldr x1, [x9, w24, uxtw #3]
    cbz x1, 7f
    sub sp, sp, #128
    mov w9, #'!'
    strb w9, [sp]
    add x0, sp, #1
    mov x2, #127
    bl _strlcpy
    add x0, sp, #128
    ldr x1, [sp, #128+NV_SIZE+64]
    mov x2, sp
    bl _nbtr_get
    add sp, sp, #128
    cbz w0, 6f
    add x0, sp, #NV_SIZE+WP_WB
    mov w1, w24
    bl _nw_varint
    ldr w9, [sp, #NV_SIZE+76]
    add w9, w9, #1
    str w9, [sp, #NV_SIZE+76]
6:  add w24, w24, #1
    cmp w24, #IW_TYPES
    b.lo 5b
7:  add sp, sp, #NV_SIZE
    ldp x19, x20, [sp, #48]
    mov x0, x19
    ldr w1, [sp, #72]
    bl _nw_varint
    cmp w23, #1
    b.eq 8f
    mov x0, x19
    ldr w1, [sp, #76]
    bl _nw_varint
8:  ldp x1, x2, [sp, #WP_WB]
    mov x0, x19
    bl _nw_bytes
    ldp w23, w24, [sp, #72]
    add x0, sp, #WP_WB
    bl _nw_free
    add w0, w23, w24
    ldr x21, [sp, #64]
    ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #WP_SIZE
    ret

; lengthen: puts the VarInt length of what stands behind x26 in WB x19 before it
lengthen:
    stp x29, x30, [sp, #-48]!
    stp x23, x24, [sp, #16]
    ldr x23, [x19, #WB_LEN]
    sub x24, x23, x26               ; the value's length
    mov x0, x19
    mov w1, w24
    bl _nw_varint
    mov x0, x19
    mov x1, #8                      ; room for what is read beyond it
    bl _nw_room
    ldp x9, x10, [x19]
    sub x10, x10, #8
    str x10, [x19, #WB_LEN]
    sub x11, x10, x23               ; and that of its length, now behind it
    str x11, [sp, #32]
    ldr x12, [x9, x23]
    str x12, [sp, #40]
    add x1, x9, x26
    add x0, x1, x11
    mov x2, x24
    bl _memmove
    ldr x9, [x19]
    add x0, x9, x26
    add x1, sp, #40
    ldr x2, [sp, #32]
    bl _memcpy
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _iw_net(SK*) -> 1 when there is something to send: gives a stack of our own (a creative tab's, a world's) the bytes of
; a server's as well, so that _nw_slot and _nw_slot_delim send its components. A stack that has them keeps them.
FN _iw_net
    ldr x9, [x0, #SK_COMP]
    cbz x9, 8f
    ldr w10, [x9, #CM_LEN]
    cmp w10, #4
    b.lo 8f
    cmp w10, #14
    b.lo 2f
    ldr x11, [x9, #CM_BYTES]
    ADR x12, Lhead
    ldr x12, [x12]
    cmp x11, x12
    b.eq 9f
2:  ENTER WB_SIZE + NV_SIZE
    mov x23, x0
    mov x24, x9
    adrp x9, iw_damage@PAGE
    ldr w9, [x9, iw_damage@PAGEOFF]
    cbnz w9, 3f
    bl setup
3:  mov w27, #0
    add x0, sp, #WB_SIZE
    add x1, x24, #CM_BYTES
    ldr w2, [x24, #CM_LEN]
    bl _nbtr_root
    mov w28, w0
    mov x0, sp
    bl _nw_init
    cbz w28, 7f
    mov x19, sp
    add x21, sp, #WB_SIZE
    mov w22, #0
    mov x0, sp
    ADR x1, Lhead
    mov x2, #13
    bl _nw_bytes
    mov w0, #2
    bl wpatch
    cbz w0, 7f
    ldp x9, x10, [sp]
    sub x10, x10, #13
    rev w10, w10
    str w10, [x9, #9]
    ldrh w9, [x24, #CM_BYTES+1]     ; then its own entries, behind the root's name
    rev16 w9, w9
    add w9, w9, #3
    add x1, x24, #CM_BYTES
    add x1, x1, x9
    ldr w2, [x24, #CM_LEN]
    sub x2, x2, x9
    mov x0, sp
    bl _nw_bytes
    ldr x26, [sp, #WB_LEN]
    add x0, x26, #CM_BYTES
    bl _rt_alloc
    mov x25, x0
    mov w9, #1
    stp w9, w26, [x25, #CM_REFS]
    add x0, x25, #CM_BYTES
    ldr x1, [sp]
    mov x2, x26
    bl _memcpy
    add x0, x25, #CM_BYTES
    mov x1, x26
    bl _rt_hash64
    str x0, [x25, #CM_HASH]
    str x25, [x23, #SK_COMP]
    mov x0, x24
    bl _item_comp_release
    mov w27, #1
7:  mov x0, sp
    bl _nw_free
    mov w0, w27
    LEAVE
8:  mov w0, #0
    ret
9:  mov w0, #1
    ret
