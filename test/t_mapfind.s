; Treasure and explorer maps (src/mapfind.s). The picture against test/mapdraw_model.py, a model of its own; the search, the
; stack and the list of what maps pointed at over made-up answers of the world generator. Expected values by hand from
; reference/horizon: maps/mod.rs (materialize_exploration_map, target_decoration), vanillagen.rs (locate_for_map).
; Run:  python3 -B test/mapdraw_model.py build/t_mapfind/model.bin &&
;       tools/t.sh mapfind blockent work menu recipe item nbt json pack rng jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "structure.inc"
.include "maps.inc"
.set NV_PTR, 0
.set LC_POS, 8
.set LC_FLAGS, 72

.zerofill __DATA,__bss,wg,WG_SIZE,4
.zerofill __DATA,__bss,sg,512,4
.zerofill __DATA,__bss,md,64,4
.zerofill __DATA,__bss,colors,16384,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,lc,160,4
.zerofill __DATA,__bss,lm,32,4
.zerofill __DATA,__bss,jv,JV_SIZE,4
.zerofill __DATA,__bss,nv,64,4
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,biomes,8,3                ; one that is no water on such maps, one that is
.zerofill __DATA,__bss,asked,64,4               ; want sum, x, z, radius, skip there; fresh: x, z, zoom, dim; lends
.zerofill __DATA,__bss,fake,16,4                ; how many starts the locator knows
.globl _loot_map_fn, _vil_env
.zerofill __DATA,__common,_loot_map_fn,8,3
.zerofill __DATA,__common,_vil_env,64,3
.comm _be_beacon_fn, 8, 3
.comm _recipe_map_made_fn, 8, 3
.macro IS what, reg, value                       ; keeps x0..x2 and x9..x12
    stp x0, x1, [sp, #-64]!
    stp x2, x9, [sp, #16]
    stp x10, x11, [sp, #32]
    str x12, [sp, #48]
    cmp \reg, \value
    cset w0, eq
    CHECK "\what", xzr
    ldp x2, x9, [sp, #16]
    ldp x10, x11, [sp, #32]
    ldr x12, [sp, #48]
    ldp x0, x1, [sp], #64
.endm
.text
.p2align 2
FN _gen_world
    ADR x0, wg
    ret
FN _gen_lend
    ADR x9, asked
    ldr w10, [x9, #40]
    add w10, w10, #1
    str w10, [x9, #40]
    mov x0, #64
    mov x1, #77
    ret
FN _gen_return
    ADR x9, asked
    ldr w10, [x9, #40]
    cmp x0, #77
    csinv w10, w10, wzr, eq
    sub w10, w10, #1
    str w10, [x9, #40]
    ret
FN _sg_worker
    mov x0, #128
    ret
FN _sg_want                                     ; "#x:y" two structures, "x:none" none
    ldrb w9, [x1]
    mov w0, #0
    cmp w9, #'#'
    b.ne 1f
    mov w9, #1
    strb w9, [x2, #3]
    strb w9, [x2, #200]
    mov w0, #2
1:  ret
; three starts of structure 3, nearest first: chunks 62,-132 then 70,-120 then -5,-6
FN _sg_locate
    ENTER 16
    mov x19, x5
    mov x20, x7
    ADR x9, asked
    ldrb w10, [x1, #3]
    ldrb w11, [x1, #200]
    add w10, w10, w11
    stp w10, w2, [x9]
    stp w3, w4, [x9, #8]
    cmp x5, #0
    cset w10, ne
    str w10, [x9, #16]
    ADR x21, Lstarts
    ADR x9, fake
    ldr w22, [x9]
1:  cbz w22, 8f
    sub w22, w22, #1
    ldp w2, w3, [x21], #8
    cbz x19, 2f
    mov x0, #0
    mov w1, #3
    blr x19
    cbnz w0, 1b
2:  ldp w2, w3, [x21, #-8]
    mov w9, #3
    lsl w2, w2, #4
    add w2, w2, #9
    lsl w3, w3, #4
    add w3, w3, #9
    mov w10, #50
    stp w9, w2, [x20]
    stp w10, w3, [x20, #8]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.section __TEXT,__const
.p2align 2
Lstarts: .long 62, -132, 70, -120, -5, -6
.text
.p2align 2
FN _sg_name
    CSTR x0, "minecraft:monument"
    ret
FN _sg_find
    mov w0, #3
    ret
FN _sg_biome                                    ; the block's own place comes through _cl_zoom
    asr w1, w1, #5
    eor w0, w1, w3, asr #6
    and w0, w0, #1
    ADR x9, biomes
    ldr w0, [x9, w0, uxtw #2]
    ret
FN _cl_zoom
    stp w1, w2, [x4]
    str w3, [x4, #8]
    ret
FN _maps_fresh
    ADR x9, asked
    stp w0, w1, [x9, #20]
    stp w2, w3, [x9, #28]
    ADR x0, md
    mov w9, #21
    str w9, [x0, #MD_ID]
    mov w9, #1088
    MOV32 w10, -2112
    stp w9, w10, [x0, #MD_CX]
    str w2, [x0, #MD_SCALE]
    str wzr, [x0, #MD_FLAGS]
    ADR x9, colors
    str x9, [x0, #MD_COLORS]
    mov x10, #16384
1:  subs x10, x10, #16
    stp xzr, xzr, [x9], #16
    b.ne 1b
    ret
FN _save_path
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x3, [sp, #-16]!
    CSTR x2, "build/t_mapfind/files/%s"
    bl _snprintf
    sxtw x0, w0
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.irp f, _lvl_chunk, _lvl_get, _lvl_set, _lvl_be, _lvl_be_changed, _lvl_event, _lvl_sound, _item_throw, _vit_xpseed, _vit_random, _vit_effect_add, _vit_xp_levels, _ent_drop, _ent_in_box, _ent_remove, _xp_spawn
FN \f
    mov x0, #0
    ret
.endr

; same(x0 a, x1 b, x2 n) -> w0 the first byte that differs, or n
same:
    mov x9, #0
1:  cmp x9, x2
    b.hs 2f
    ldrb w10, [x0, x9]
    ldrb w11, [x1, x9]
    cmp w10, w11
    b.ne 2f
    add x9, x9, #1
    b 1b
2:  mov x0, x9
    ret

; marked(x1 expected NBT payload, w2 its length): the stack's decorations are these bytes, and its number is 21
marked:
    ENTER 16
    mov x20, x1
    mov w21, w2
    ADR x0, sk
    CSTR x1, "minecraft:map_id"
    ADR x2, nv
    bl _item_comp_get
    ADR x9, nv
    ldr x10, [x9, #NV_PTR]
    mov w22, #0
    cmp w0, #3
    b.ne 1f
    ldr w22, [x10]
    rev w22, w22
1:  IS "map_id", w22, #21
    ADR x0, sk
    CSTR x1, "minecraft:map_decorations"
    ADR x2, nv
    bl _item_comp_get
    IS "map_decorations is a compound", w0, #10
    cmp w0, #10
    b.ne 9f
    ADR x9, nv
    ldr x0, [x9, #NV_PTR]
    mov x1, x20
    mov w2, w21
    bl same
    mov x10, x0
    cmp w0, w21
    cset w0, eq
    CHECK "map_decorations", x10
9:  LEAVE

.section __TEXT,__const
; {"+": {rotation: 180.0f, type: "minecraft:monument", x: 1001.0, z: -2103.0}}, sorted as item.s keeps every compound
Lred: .byte 10, 0, 1, '+'
    .byte 5, 0, 8, 'r', 'o', 't', 'a', 't', 'i', 'o', 'n', 0x43, 0x34, 0, 0
    .byte 8, 0, 4, 't', 'y', 'p', 'e', 0, 18
    .ascii "minecraft:monument"
    .byte 6, 0, 1, 'x', 0x40, 0x8f, 0x48, 0, 0, 0, 0, 0
    .byte 6, 0, 1, 'z', 0xc0, 0xa0, 0x6e, 0, 0, 0, 0, 0
    .byte 0, 0
.set LREDN, . - Lred
; the second start, 1129 and -1911, for the trader's mark
Lsecond: .byte 10, 0, 1, '+'
    .byte 5, 0, 8, 'r', 'o', 't', 'a', 't', 'i', 'o', 'n', 0x43, 0x34, 0, 0
    .byte 8, 0, 4, 't', 'y', 'p', 'e', 0, 16
    .ascii "minecraft:red_x_"
    .byte 6, 0, 1, 'x', 0x40, 0x91, 0xa4, 0, 0, 0, 0, 0
    .byte 6, 0, 1, 'z', 0xc0, 0x9d, 0xdc, 0, 0, 0, 0, 0
    .byte 0, 0
.set LSECONDN, . - Lsecond
.section __DATA,__const
.p2align 3
Lpos: .double 100.5, 64.0, -0.25
.text
.p2align 2

FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 80f
    CSTR x0, "build/t_mapfind/model.bin"
    ADR x1, file
    bl _rt_read_file
    cbz x0, 80f
    mov x19, x0
    bl _recipe_init
    bl _be_init
    ADR x0, pl
    mov x1, #0
    bl _work_init
    mov w0, #4
    CSTR x1, "minecraft:water_on_map_outlines"
    bl _tag_find
    mov w21, w0
    mov w20, #0
2:  mov w0, w21
    mov w1, w20
    bl _tag_has
    ADR x9, biomes
    str w20, [x9, w0, uxtw #2]
    add w20, w20, #1
    cmp w20, #40
    b.lo 2b
    ldp w20, w22, [x9]
    cmp w20, #0
    cset w0, ne
    CHECK "there is land", x20
    cmp w22, #0
    cset w0, ne
    CHECK "and there is water", x22
    CSTR x0, "build/t_mapfind/files/data/horizon_structure_references_minecraft_overworld.json"
    bl _unlink                      ; of the last run: what it notes would be passed over
    CSTR x0, "build/t_mapfind/files/data/horizon_structure_references_minecraft_the_nether.json"
    bl _unlink
    bl _jm_init
    CKCALL _mf_init
    CKCALL _mf_enter

    mov w20, #0                     ; the three coasts
1:  ADR x0, colors
    mov x1, #16384
    bl _bzero
    ADR x0, colors
    mov x1, x19
    CKCALL _mf_draw
    ADR x0, colors
    add x1, x19, #16384
    mov x2, #16384
    bl same
    mov w9, #16384
    mov x10, x0
    cmp w0, w9
    cset w0, eq
    CHECK "a coast as the model draws it", x10
    add x19, x19, #32768
    add w20, w20, #1
    cmp w20, #3
    b.lo 1b

    ADR x9, wg
    ADR x10, sg
    str x10, [x9, #WG_STRUCT]
    mov w11, #63
    str w11, [x9, #WG_SEA]
    str wzr, [x9, #WG_DIM]
    mov w11, #210
    str w11, [x10, #SG_NSD]
    CSTR x0, "minecraft:map"
    bl _item_find
    ADR x21, sk
    mov w9, #3
    stp w0, w9, [x21, #SK_ITEM]
    mov w22, w0
    ADR x20, lm
    CSTR x9, "#minecraft:on_ocean_monument_maps"
    CSTR x10, "minecraft:monument"
    stp x9, x10, [x20]
    mov w9, #2
    mov w10, #50
    stp w9, w10, [x20, #16]
    mov w9, #1
    str w9, [x20, #24]
    ADR x23, lc
    ADR x9, Lpos
    ldp q0, q1, [x9]
    str q0, [x23, #LC_POS]
    ldr x9, [x9, #16]
    str x9, [x23, #LC_POS+16]
    ADR x24, asked

    ; a roll without a place, then a world without the structure: the stack stays as it is
.macro LOOT
    mov x0, x23
    mov x1, x20
    mov x2, x21
    ADR x9, _loot_map_fn
    ldr x9, [x9]
    blr x9
.endm
    ADR x9, fake
    mov w10, #3
    str w10, [x9]
    LOOT
    IS "no place, no map", w0, #0
    mov w9, #1
    str w9, [x23, #LC_FLAGS]
    ADR x9, fake
    str wzr, [x9]
    LOOT
    IS "nothing found", w0, #0
    ldr x9, [x21, #SK_COMP]
    IS "and the stack untouched", x9, #0
    ldr w9, [x24, #40]
    IS "the generator given back", w9, #0
    ldr w9, [x24, #28]
    IS "no map made", w9, #0

    ; found
    ADR x9, fake
    mov w10, #3
    str w10, [x9]
    LOOT
    IS "found", w0, #1
    ldp w9, w10, [x24]
    IS "both structures of the tag wanted", w9, #2
    IS "from x", w10, #100
    ldp w9, w10, [x24, #8]
    cmn w9, #1
    cset w0, eq
    CHECK "from z, rounded down", x9
    IS "radius", w10, #50
    ldr w9, [x24, #16]
    IS "known ones passed over", w9, #1
    ldp w9, w10, [x24, #20]
    MOV32 w11, 1001
    IS "map around x", w9, w11
    MOV32 w11, -2103
    IS "map around z", w10, w11
    ldp w9, w10, [x24, #28]
    IS "zoom", w9, #2
    IS "dimension", w10, #0
    ldr w9, [x24, #40]
    IS "given back", w9, #0
    ADR x9, md
    ldr w9, [x9, #MD_FLAGS]
    IS "shows players from far away", w9, #MDF_UNLIMITED
    ldp w9, w10, [x21, #SK_ITEM]
    IS "the item stays", w9, w22
    IS "its count too", w10, #3
    ADR x1, Lred
    mov w2, #LREDN
    bl marked
    ADR x0, colors
    add x1, x19, #16384
    mov x2, #16384
    bl same
    mov w9, #16384
    mov x10, x0
    cmp w0, w9
    cset w0, eq
    CHECK "the picture of the place", x10

    ; a trader's map without its settings but one: the next start, for the first was shown
    CSTR x0, "{\"function\":\"minecraft:exploration_map\",\"decoration\":\"minecraft:red_x_\",\"zoom\":9}"
    ADR x9, jv
    stp x0, xzr, [x9]
    bl _strlen
    ADR x1, jv
    str x0, [x1, #JV_LEN]
    mov x0, x21
    ADR x2, Lpos
    ADR x9, _vil_env
    ldr x9, [x9, #24]
    blr x9
    IS "a trader's map", w0, #1
    ldr w9, [x24, #28]
    IS "zoom no more than 4", w9, #4
    ldr w9, [x24, #12]
    IS "radius 50 unless given", w9, #50
    ADR x1, Lsecond
    mov w2, #LSECONDN
    bl marked

    ; the list on file, as Horizon writes it, read again after the world was left
    CSTR x0, "build/t_mapfind/files/data/horizon_structure_references_minecraft_overworld.json"
    ADR x1, file
    bl _rt_read_file
    cbz x0, 81f
    CSTR x1, "[[\"minecraft:monument\",62,-132],[\"minecraft:monument\",70,-120]]"
    ADR x9, file
    ldr x2, [x9]
    IS "length of the list", x2, #63
    mov x2, #63
    bl same
    IS "the list", w0, #63
    CKCALL _mf_enter
    LOOT
    IS "the third", w0, #1
    ldr w9, [x24, #20]
    cmn w9, #71                     ; -5 * 16 + 9
    cset w0, eq
    CHECK "the third's x", x9
    LOOT
    IS "none left", w0, #0
    str wzr, [x20, #24]
    LOOT
    IS "but the first for who takes any", w0, #1
    ldr w9, [x24, #20]
    MOV32 w11, 1001
    IS "the first again", w9, w11
    ; another dimension knows nothing of these
    mov w9, #1
    str w9, [x20, #24]
    ADR x9, wg
    mov w10, #1
    str w10, [x9, #WG_DIM]
    LOOT
    ldr w9, [x24, #20]
    MOV32 w11, 1001
    IS "the nether starts anew", w9, w11
    ; no such structure
    CSTR x9, "minecraft:none"
    str x9, [x20]
    LOOT
    IS "an unknown destination", w0, #0
    b 90f
81: mov w0, #0
    CHECK "the list is on file", xzr
90: CSTR x0, "mapfind"
    bl _t_done
    LEAVE
80: CSTR x0, "SKIP mapfind: needs build/pack and build/t_mapfind/model.bin"
    bl _puts
    mov w0, #0
    LEAVE
