; snbt.s: every kind of value against bytes put together here by hand. Texts and values marked H are from the tests in
; crates/horizon-core/src/nbt_snbt.rs. No pack needed.
;   tools/t.sh snbt nbt
.include "test.inc"
.set NW_BUF, 0
.set NW_LEN, 8
.set IDS, 20                                ; rows of ids below

; ---- NBT by hand, big-endian
.macro B2 v
    .byte ((\v)>>8)&255, (\v)&255
.endm
.macro B4 v
    .byte ((\v)>>24)&255, ((\v)>>16)&255, ((\v)>>8)&255, (\v)&255
.endm
.macro B8 v
    B4 ((\v)>>32)
    B4 (\v)
.endm
.macro STR text                               ; u16 length and the text
    .byte 0, 78f-77f
77: .ascii "\text"
78:
.endm
.macro N type, name                           ; the start of a named tag
    .byte \type
    STR "\name"
.endm
; GOOD "text": that compound is what follows, up to END
.macro GOOD text
    .section __TEXT,__cstring,cstring_literals
79: .asciz "\text"
    .section __DATA,__const
    .quad 79b, 74f-73f
73: .byte 10, 0, 0
.endm
.macro END
    .byte 0
74: .p2align 3
.endm
.section __DATA,__const
.p2align 3
good:
    GOOD "{}"
    END
    GOOD " { } "
    END
    GOOD "{byte:0xffub,short:65535us,int:0xffffffff,long:0xffffffffffffffffL,signed:-0x80sb,binary:0b1111}"   ; H
    N 1, "byte"
    .byte 255
    N 2, "short"
    B2 0xffff
    N 3, "int"
    B4 0xffffffff
    N 4, "long"
    B4 0xffffffff
    B4 0xffffffff
    N 1, "signed"
    .byte 0x80
    N 3, "binary"
    B4 15
    END
    GOOD "{float:1 . 25 f,array:[I;1b,2s,3],flags:[TRUE,FALSE,bool(256)],uuid:uuid('1-1-1-1-1')}"              ; H
    N 5, "float"
    B4 0x3fa00000
    N 11, "array"
    B4 3
    B4 1
    B4 2
    B4 3
    N 9, "flags"
    .byte 1
    B4 3
    .byte 1, 0, 1
    N 11, "uuid"
    B4 4
    B4 1
    B4 65537
    B4 65536
    B4 1
    END
    GOOD "{text:'\\x41\\uD800\\U0001F600'}"                                                                 ; H, without \N
    N 8, "text"
    .byte 0, 10, 0x41, 0xed,0xa0,0x80, 0xed,0xa0,0xbd, 0xed,0xb8,0x80
    END
    GOOD "{v:[I;+1,-2,]}"                                                                                   ; H
    N 11, "v"
    B4 2
    B4 1
    B4 0xfffffffe
    END
    GOOD "{a:1b,b:-2s,c:3,d:-4L,e:0.5f,f:0.5,g:2d,h:1e2,i:.5,j:5.}"
    N 1, "a"
    .byte 1
    N 2, "b"
    B2 0xfffe
    N 3, "c"
    B4 3
    N 4, "d"
    B4 0xffffffff
    B4 0xfffffffc
    N 5, "e"
    B4 0x3f000000
    N 6, "f"
    B8 0x3fe0000000000000
    N 6, "g"
    B8 0x4000000000000000
    N 6, "h"
    B8 0x4059000000000000
    N 6, "i"
    B8 0x3fe0000000000000
    N 6, "j"
    B8 0x4014000000000000
    END
    GOOD "{a:1_000_000,'b c':\"x'y\",\"d\\\"\":plain,e:minecraft.stone}"
    N 3, "a"
    B4 1000000
    N 8, "b c"
    STR "x'y"
    N 8, "d\""
    STR "plain"
    N 8, "e"
    STR "minecraft.stone"
    END
    GOOD "{v:[B;1b,-1B,0x7f],w:[L;1L,2],x:[],y:[I;]}"
    N 7, "v"
    B4 3
    .byte 1, 255, 127
    N 12, "w"
    B4 2
    B8 1
    B8 2
    N 9, "x"
    .byte 0
    B4 0
    N 11, "y"
    B4 0
    END
    GOOD "{a:{b:{c:[[1],[2,3]]}},l:[{x:1b},{}]}"
    N 10, "a"
    N 10, "b"
    N 9, "c"
    .byte 9
    B4 2
    .byte 3
    B4 1
    B4 1
    .byte 3
    B4 2
    B4 2
    B4 3
    .byte 0, 0
    N 9, "l"
    .byte 10
    B4 2
    N 1, "x"
    .byte 1, 0
    .byte 0
    END
    GOOD "{v:[1b,'x',{y:2}]}"                 ; different types: each in {"": value}, a compound stays as it is
    N 9, "v"
    .byte 10
    B4 3
    N 1, ""
    .byte 1, 0
    N 8, ""
    STR "x"
    .byte 0
    N 3, "y"
    B4 2
    .byte 0
    END
    GOOD "{a:-0.0,b:- 5 s,c:0b,d:-128b,e:255ub,f:9223372036854775807L,g:-9223372036854775808L,h:0B101ul,i:0,j:1e-1f}"
    N 6, "a"
    B8 0
    N 2, "b"
    B2 0xfffb
    N 1, "c"
    .byte 0
    N 1, "d"
    .byte 128
    N 1, "e"
    .byte 255
    N 4, "f"
    B4 0x7fffffff
    B4 0xffffffff
    N 4, "g"
    B4 0x80000000
    B4 0
    N 4, "h"
    B8 5
    N 3, "i"
    B4 0
    N 5, "j"
    B4 0x3dcccccd
    END
    GOOD "{t:'a\\n\\t\\\\\\'\\s'}"
    N 8, "t"
    .byte 0, 6, 'a', 10, 9, '\\', '\'', ' '
    END
    .quad 0

.section __TEXT,__cstring,cstring_literals
bad:                                          ; H: all of the first five lines
    .asciz "{v:128b}", "{v:65536us}", "{v:0xffsb}", "{v:-0xff}", "{v:1e400}", "{v:01}", "{v:[B;1s]}", "{v:[I;1L]}"
    .asciz "{v:'\\U00110000'}", "{v:'\\u123'}", "{v:'\\q'}", "{v:bool('true')}", "{v:uuid('invalid')}"
    .asciz "{v:unknown(1)}", "{'':1}"
    .asciz "{v:[I;,]}", "{v:[I;1,,2]}", "{v:[I;foo]}", "{v:[I;.]}", "{v:[I;0x]}"
    .asciz "{v:[B;,]}", "{v:[L;,]}"
    .asciz "", "{", "{a}", "{a:}", "{a:1", "{a:1}}", "{a:1 b:2}", "{a:[1}", "{a:'x}", "[1]", "{a:2147483648}", "{,}", "{a:1_}", "{a:-_1}", "{a:1e}", "{a:.}", "{a:-129b}", "{a:9223372036854775808L}", "{a:18446744073709551616ul}", "{a:1e39f}", "{a:1,,}"
    .byte 0xff
.text
; hex(ptr, n): on a line
hex:
    ENTER 16
    mov x19, x0
    mov x20, x1
1:  cbz x20, 2f
    ldrb w9, [x19], #1
    str x9, [sp]
    CSTR x0, "%02x "
    bl _printf
    sub x20, x20, #1
    b 1b
2:  CSTR x0, "\n"
    bl _printf
    LEAVE

FN _main
    ENTER 224
    ; ---- what has to work
    ADR x19, good
    mov w20, #0
1:  ldr x21, [x19]
    cbz x21, 3f
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov x0, x21
    add x1, sp, #16
    CKCALL _snbt_compound
    mov w22, w0
    ldp x23, x24, [sp, #16]                    ; bytes, length
    ldr x25, [x19, #8]
    add x26, x19, #16
    mov w27, #0
    cbz w22, 2f
    cmp x24, x25
    b.ne 2f
    mov x0, x23
    mov x1, x26
    mov x2, x25
    bl _memcmp
    cmp w0, #0
    cset w27, eq
2:  cbnz w27, 21f
    str x21, [sp]
    CSTR x0, "%s\n"
    bl _printf
    mov x0, x23
    mov x1, x24
    bl hex
    mov x0, x26
    mov x1, x25
    bl hex
21: mov w0, w27
    CHECK "text to bytes", x20
    add x0, sp, #16
    bl _nbtw_free
    add x19, x26, x25
    add x19, x19, #7
    and x19, x19, #~7
    add w20, w20, #1
    b 1b
3:  cmp w20, #13
    cset w0, eq
    CHECK "every text was tried", x20
    ; ---- what has not
    ADR x19, bad
    mov w20, #0
4:  ldrb w9, [x19]
    cmp w9, #0xff
    b.eq 5f
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov x0, x19
    add x1, sp, #16
    CKCALL _snbt_compound
    cmp w0, #0
    cset w21, eq
    cbnz w21, 41f
    str x19, [sp]
    CSTR x0, "%s\n"
    bl _printf
41: mov w0, w21
    CHECK "bad text is refused", x20
    add x0, sp, #16
    bl _nbtw_free
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    add w20, w20, #1
    b 4b
5:  ; ---- components of an item
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    CSTR x0, "[damage=5, minecraft:custom_name=\"Bob\",!lore,a:b={c:1b}]"
    add x1, sp, #16
    CKCALL _snbt_comps
    CHECK "components", #0
    ldp x0, x24, [sp, #16]
    ADR x1, comps
    ADR x2, comps_end
    sub x2, x2, x1
    cmp x2, x24
    b.ne 6f
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    b 7f
6:  mov w0, #0
7:  CHECK "components: the bytes", #0
    add x0, sp, #16
    bl _nbtw_free
    CSTR x0, "[]"
    add x1, sp, #16
    CKCALL _snbt_comps
    CHECK "no components", #0
    ldr x0, [sp, #24]
    cmp x0, #4
    cset w0, eq
    CHECK "no components: an empty compound", #0
    add x0, sp, #16
    bl _nbtw_free
    ; ---- ids without minecraft:: each text becomes, byte for byte, what the one behind it says
    ADR x19, ids
    mov w20, #0
71: ldp x23, x24, [x19], #16
    cbz x23, 74f
    add x0, sp, #16
    bl _nbtw_init
    mov x0, x23
    add x1, sp, #16
    bl _snbt_comps
    mov w25, w0
    ldp x1, x2, [sp, #16]
    add x0, sp, #80
    bl _nbtr_root
    and w25, w25, w0
    add x0, sp, #48
    bl _nbtw_init
    add x0, sp, #80
    add x1, sp, #48
    CKCALL _comp_ids
    and w25, w25, w0
    ldp x26, x27, [sp, #48]
    add x0, sp, #128
    bl _nbtw_init
    mov x0, x24
    add x1, sp, #128
    bl _snbt_comps
    and w25, w25, w0
    ldp x0, x2, [sp, #128]
    cmp x2, x27
    b.ne 72f
    mov x1, x26
    bl _memcmp
    cmp w0, #0
    csel w25, w25, wzr, eq
    b 73f
72: mov w25, #0
73: ldp x0, x27, [sp, #16]                   ; _comp_full: the same when that differs from what was given, else 0
    ldp x26, x2, [sp, #48]
    mov w28, #1
    cmp x2, x27
    b.ne 76f
    mov x1, x26
    bl _memcmp
    cmp w0, #0
    cset w28, ne
76: add x0, sp, #80
    add x1, sp, #176
    CKCALL _comp_full
    cmp w0, w28
    csel w25, w25, wzr, eq
    cbz w0, 78f
    ldp x0, x1, [sp, #176]
    ldp x2, x3, [sp, #48]
    cmp x1, x3
    b.ne 77f
    mov x1, x2
    mov x2, x3
    bl _memcmp
    cmp w0, #0
    csel w25, w25, wzr, eq
    b 79f
77: mov w25, #0
79: add x0, sp, #176
    bl _nbtw_free
78: cbnz w25, 75f
    str x23, [sp]
    CSTR x0, "%s\n"
    bl _printf
75: mov w0, w25
    CHECK "ids in full", x20
    add x0, sp, #16
    bl _nbtw_free
    add x0, sp, #48
    bl _nbtw_free
    add x0, sp, #128
    bl _nbtw_free
    add w20, w20, #1
    b 71b
74: cmp w20, #IDS
    cset w0, eq
    CHECK "every one was tried", x20
    ; ---- what looking at a complete item costs. Printed, not checked
    add x0, sp, #16
    bl _nbtw_init
    CSTR x0, "[minecraft:enchantments={'minecraft:sharpness':5,'minecraft:unbreaking':3,'minecraft:mending':1,'minecraft:looting':3},minecraft:repair_cost=7,minecraft:custom_name='x']"
    add x1, sp, #16
    bl _snbt_comps
    ldp x1, x2, [sp, #16]
    add x0, sp, #80
    bl _nbtr_root
    bl _mach_absolute_time
    mov x26, x0
    mov w27, #10000
81: add x0, sp, #80
    add x1, sp, #176
    bl _comp_full
    cbnz w0, 82f
    subs w27, w27, #1
    b.ne 81b
82: cmp w27, #0
    cset w0, eq
    CHECK "a complete item stays as it is", #0
    bl _mach_absolute_time
    sub x0, x0, x26
    mov x9, #240                             ; ticks of 1/24 us, 10000 rounds: ns each
    udiv x0, x0, x9
    sub sp, sp, #16
    str x0, [sp]
    CSTR x0, "_comp_full of a complete item: %lld ns\n"
    bl _printf
    add sp, sp, #16
    add x0, sp, #16
    bl _nbtw_free
    ; ---- a single value in an open compound
    add x0, sp, #16
    CSTR x1, ""
    bl _nbtw_begin
    CSTR x0, "\"hi\""
    add x1, sp, #16
    CSTR x2, "k"
    CKCALL _snbt_value
    cmp w0, #8
    cset w0, eq
    CHECK "one value", #0
    add x0, sp, #16
    bl _nbtw_end
    ldp x0, x24, [sp, #16]
    ADR x1, one
    mov x2, #12
    bl _memcmp
    cmp x24, #12
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "one value: the bytes", #0
    add x0, sp, #16
    bl _nbtw_free
    CSTR x0, "snbt"
    bl _t_done
    LEAVE
.section __DATA,__const
.p2align 3
; H: what a test in crates/horizon-items/src/item_data.rs expects; else the function there that says so
.macro ID from, to
    .section __TEXT,__cstring,cstring_literals
78: .asciz "\from"
79: .asciz "\to"
    .section __DATA,__const
    .quad 78b, 79b
.endm
ids:
    ; H enchantment_ids_without_a_namespace_are_minecraft_ones
    ID "[enchantments={knockback:2,'minecraft:sharpness':1}]", "[enchantments={'minecraft:knockback':2,'minecraft:sharpness':1}]"
    ; H invalid_enchantment_levels_leave_the_other_entries_intact
    ID "[stored_enchantments={looting:-1,sharpness:3}]", "[stored_enchantments={'minecraft:sharpness':3}]"
    ID "[enchantments={looting:0,sharpness:3}]", "[enchantments={'minecraft:sharpness':3}]"
    ID "[enchantments={looting:256,sharpness:3}]", "[enchantments={'minecraft:sharpness':3}]"
    ID "[enchantments={looting:2147483647,sharpness:3}]", "[enchantments={'minecraft:sharpness':3}]"
    ; read_levels: the old form, other numbers
    ID "[enchantments={levels:{sharpness:-1b,':mending':1b,'my:own':2.9d}}]", "[enchantments={'minecraft:mending':1,'my:own':2}]"
    ; H cooldown_group_and_loot_table_save_namespaced
    ID "[use_cooldown={seconds:2.0f,cooldown_group:'group'}]", "[use_cooldown={seconds:2.0f,cooldown_group:'minecraft:group'}]"
    ID "[container_loot={loot_table:'chests/simple_dungeon'}]", "[container_loot={loot_table:'minecraft:chests/simple_dungeon'}]"
    ; name_field
    ID "[attribute_modifiers=[{type:armor,id:'my_own',amount:1.0d}]]", "[attribute_modifiers=[{type:'minecraft:armor',id:'minecraft:my_own',amount:1.0d}]]"
    ; canon_holder_set
    ID "[damage_resistant={types:'#is_fire'},tool={rules:[{blocks:[stone,'a:b'],speed:2f},{blocks:'#planks'}]}]", "[damage_resistant={types:'#minecraft:is_fire'},tool={rules:[{blocks:['minecraft:stone','a:b'],speed:2f},{blocks:'#minecraft:planks'}]}]"
    ; a text or a compound
    ID "[potion_contents=swiftness]", "[potion_contents='minecraft:swiftness']"
    ; canon_mob_effect
    ID "[potion_contents={potion:swiftness,custom_effects:[{id:speed,duration:9,hidden_effect:{id:luck}}]}]", "[potion_contents={potion:'minecraft:swiftness',custom_effects:[{id:'minecraft:speed',duration:9,hidden_effect:{id:'minecraft:luck'}}]}]"
    ; canon_consume_effect
    ID "[consumable={sound:'a.b',on_consume_effects:[{type:apply_effects,effects:[{id:speed}]},{type:remove_effects,effects:[speed,'#x']},{type:remove_effects,effects:luck}]}]", "[consumable={sound:'minecraft:a.b',on_consume_effects:[{type:'minecraft:apply_effects',effects:[{id:'minecraft:speed'}]},{type:'minecraft:remove_effects',effects:['minecraft:speed','#minecraft:x']},{type:'minecraft:remove_effects',effects:'minecraft:luck'}]}]"
    ; decode_template, decode_component_patch
    ID "[container=[{slot:3,item:{id:stone_sword,components:{enchantments:{sharpness:5},'!lore':{},custom_data:{id:stone}}}}]]", "[container=[{slot:3,item:{id:'minecraft:stone_sword',components:{'minecraft:enchantments':{'minecraft:sharpness':5},'!minecraft:lore':{},'minecraft:custom_data':{id:stone}}}}]]"
    ; a list of two types
    ID "[bundle_contents=[stone,{id:dirt,count:2}]]", "[bundle_contents=['minecraft:stone',{id:'minecraft:dirt',count:2}]]"
    ID "[tooltip_display={hide_tooltip:0b,hidden_components:[lore,damage]}]", "[tooltip_display={hide_tooltip:0b,hidden_components:['minecraft:lore','minecraft:damage']}]"
    ; nothing here is an id
    ID "[custom_data={enchantments:{sharpness:1},id:stone,l:[1b,2b],a:[I;1,2],s:'x'},lore=['a',{text:b}],!damage,rarity=epic,max_damage=7]", "[custom_data={enchantments:{sharpness:1},id:stone,l:[1b,2b],a:[I;1,2],s:'x'},lore=['a',{text:b}],!damage,rarity=epic,max_damage=7]"
    ; what cannot be an id stays
    ID "[item_model='Not An Id',tooltip_style='a:b:c']", "[item_model='Not An Id',tooltip_style='a:b:c']"
    ; no text at all is one: datafix::identifier has nothing against an empty path
    ID "[item_model='',tooltip_style=':b']", "[item_model='minecraft:',tooltip_style='minecraft:b']"
    ID "[]", "[]"
    .quad 0, 0
.section __TEXT,__const
one: .byte 10, 0, 0, 8, 0, 1, 'k', 0, 2, 'h', 'i', 0
comps:
    .byte 10, 0, 0
    N 3, "minecraft:damage"
    B4 5
    N 8, "minecraft:custom_name"
    STR "Bob"
    N 10, "!minecraft:lore"
    .byte 0
    N 10, "a:b"
    N 1, "c"
    .byte 1
    .byte 0
    .byte 0
comps_end:
