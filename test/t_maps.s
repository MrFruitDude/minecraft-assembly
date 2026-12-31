; Filled maps (src/maps.s) against test/maps_model.py, a model written from reference/horizon on its own: eleven maps in all
; scales and dimensions over a made-up world, read from .dat files, painted while a player walks, saved again. Then what
; players do with maps, worked out by hand from maps/mod.rs, cartography.rs and menu.rs map_crafted.
; Run:  python3 -B test/maps_model.py make && tools/t.sh maps blockent work menu recipe item nbt json pack rng &&
;       python3 -B test/maps_model.py check
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "maps.inc"
.set NV_SIZE, 48

.zerofill __DATA,__bss,level,LVL_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,chunks,32*32*8,4         ; by x & 31, z & 31
.zerofill __DATA,__bss,val,64,4
.zerofill __DATA,__bss,ban,8,3                  ; the banner's block entity, and its state
.zerofill __DATA,__bss,bstate,4,2
.zerofill __DATA,__bss,heard,16,4               ; sounds, the last one, thrown
.zerofill __DATA,__bss,nv,NV_SIZE,4
.zerofill __DATA,__bss,text,64,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,ids,16,4
.zerofill __DATA,__bss,rgba,65536,4
.comm _be_beacon_fn, 8, 3
.comm _recipe_map_made_fn, 8, 3                 ; recipe.s, once it has it

.set BANX, 40                                   ; where the only banner of the world is
.set BANY, 20
.set BANZ, 30
.text
.p2align 2
FN _lvl_chunk
    add w3, w1, #16
    add w4, w2, #16
    orr w5, w3, w4
    cmp w5, #32
    b.hs 1f
    add w3, w3, w4, lsl #5
    ADR x9, chunks
    ldr x0, [x9, w3, uxtw #3]
    ret
1:  mov x0, #0
    ret
FN _lvl_get
    mov w0, #0
    cmp w1, #BANX
    ccmp w2, #BANY, #0, eq
    ccmp w3, #BANZ, #0, eq
    b.ne 1f
    ADR x9, bstate
    ldr w0, [x9]
1:  ret
FN _lvl_be
    ADR x9, ban
    ldr x0, [x9]
    ret
FN _lvl_sound
    ADR x9, heard
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
FN _item_throw
    ADR x9, heard+8
    ldr w10, [x9]
    ldr w11, [x1, #SK_COUNT]
    add w10, w10, w11
    str w10, [x9]
    ret
FN _save_path                                   ; x0 out, x1 room, w2 SP_DATA, x3 name
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x3, [sp, #-16]!
    CSTR x2, "build/t_maps/files/%s"
    bl _snprintf
    sxtw x0, w0
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.irp f, _ent_in_box, _ent_remove, _xp_spawn, _lvl_event, _vit_xp_levels, _ent_drop, _lvl_set, _lvl_be_changed, _vit_effect_add
FN \f
    mov w0, #0
    ret
.endr
FN _vit_xpseed
    ADR x0, val
    ret
FN _vit_random
    ADR x0, val
    ret
.weak_definition _ent_find
FN _ent_find
    mov w0, #0
    ret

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

; build(): the chunks of world.bin
build:
    ENTER 16
    CSTR x0, "build/t_maps/world.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x19, x0
    ldr w20, [x19], #4
1:  cbz w20, 8f
    sub w20, w20, #1
    MOV32 x0, CH_SIZE
    bl _rt_alloc
    ldp w9, w10, [x19], #8
    ldr w11, [x19], #4
    stp w9, w10, [x0, #CH_X]
    str w11, [x0, #CH_STATE]
    mov w12, #-64
    str w12, [x0, #CH_MAXY]
    add w9, w9, #16
    add w10, w10, #16
    add w9, w9, w10, lsl #5
    ADR x10, chunks
    str x0, [x10, w9, uxtw #3]
    mov w21, #0                                 ; column
2:  ldrh w22, [x19], #2
3:  cbz w22, 6f
    sub w22, w22, #1
    ldrsh w9, [x19], #2
    ldrsh w10, [x19], #2
    ldrh w11, [x19], #2
4:  cmp w9, w10
    b.gt 5f
    add w12, w9, #64
    add w12, w21, w12, lsl #8
    add x13, x0, #CH_BLOCKS
    strh w11, [x13, w12, uxtw #1]
    add w9, w9, #1
    ldr w12, [x0, #CH_MAXY]
    cmp w9, w12
    csel w12, w9, w12, gt
    str w12, [x0, #CH_MAXY]
    b 4b
5:  b 3b
6:  add w21, w21, #1
    cmp w21, #256
    b.lo 2b
    b 1b
8:  mov w0, #1
9:  LEAVE

; give(SK*, w1 map id): a filled map
give:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, ids
    ldr w1, [x9]
    mov w2, #1
    bl _item_set
    mov x0, x19
    mov w1, w20
    CSTR x2, "minecraft:map_id"
    bl comp
    LEAVE
; comp(SK*, w1 int, x2 key)
comp:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    rev w1, w1
    str w1, [sp, #16]
    add x9, sp, #16
    stp x2, x9, [sp, #32]
    mov x9, #4
    mov x10, #3
    stp x9, x10, [sp, #48]
    add x1, sp, #32
    mov w2, #1
    bl _work_edit
    ldp x29, x30, [sp], #64
    ret
; mapid(SK*) -> its map id or -1
mapid:
    stp x29, x30, [sp, #-16]!
    CSTR x1, "minecraft:map_id"
    ADR x2, nv
    bl _item_comp_get
    cbz w0, 1f
    ADR x0, nv
    bl _nbtr_int
    b 2f
1:  mov x0, #-1
2:  ldp x29, x30, [sp], #16
    ret

; painted(x19 case, x20 what it must look like)
painted:
    ENTER
    ADR x21, level
    ldp w9, w10, [x19, #4]                      ; dimension, ceiling
    str w9, [x21, #LVL_DIM]
    lsl w10, w10, #1
    str w10, [x21, #LVL_FLAGS]
    ldr w9, [x19, #12]
    str w9, [x21, #LVL_DMINY]
    ADR x22, pl
    ldp d8, d9, [x19, #32]
    ldp d10, d11, [x19, #48]
    ldp s12, s13, [x19, #64]
    ldr x9, [x19, #72]
    str x9, [x21, #LVL_TIME]
    ADR x0, iv+3*SK_SIZE
    ldr w1, [x19]
    bl give
    ldr w23, [x19, #16]
1:  str d8, [x22, #PL_POS]
    str d9, [x22, #PL_POS+16]
    str s12, [x22, #PL_YAW]
    CKCALL _maps_tick
    fadd d8, d8, d10
    fadd d9, d9, d11
    fadd s12, s12, s13
    ldr x9, [x21, #LVL_TIME]
    add x9, x9, #1
    str x9, [x21, #LVL_TIME]
    subs w23, w23, #1
    b.ne 1b
    ldr w0, [x19]
    CKCALL _maps_get
    mov x24, x0
    cmp x0, #0
    cset w0, ne
    ldr w26, [x19]
    CHECK "the map is there", x26
    cbz x24, 9f
    ldr x25, [x24, #MD_COLORS]
    mov w9, #0
    mov w10, #0                                 ; wrong pixels
    mov w27, #-1                                ; the first of them
2:  ldrb w11, [x25, w9, uxtw]
    ldrb w12, [x20, w9, uxtw]
    cmp w11, w12
    b.eq 3f
    cmp w10, #0
    csel w27, w9, w27, eq
    add w10, w10, #1
3:  add w9, w9, #1
    cmp w9, #16384
    b.lo 2b
    cbz w10, 4f
    ldrb w11, [x25, w27, uxtw]
    ldrb w12, [x20, w27, uxtw]
    stp x26, x10, [sp, #-32]!
    str w27, [sp, #16]
    orr w11, w11, w12, lsl #8
    str x11, [sp, #24]
    CSTR x0, "map %ld: %ld pixels wrong, first %d (%lx)\n"
    bl _printf
    add sp, sp, #32
    mov w0, #0
    CHECK "painted as Horizon does", x26
4:  add x9, x20, #16384                         ; the player's arrow
    ldr w28, [x9]
    ldr w10, [x24, #MD_NDECO]
    ldr x11, [x24, #MD_DECO]
    mov w12, #-1
5:  cbz w10, 6f
    sub w10, w10, #1
    ldrb w13, [x11, #DC_KIND]
    ldr w14, [x11], #DC_SIZE
    cbnz w13, 5b
    mov w12, w14
6:  cmp w12, w28
    cset w0, eq
    CHECK "the arrow", x26
9:  LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 80f
    bl build
    cbz w0, 80f
    bl _recipe_init
    bl _be_init
    ADR x0, pl
    mov x1, #0
    bl _work_init
    CKCALL _maps_init
    ADR x9, ids
    CSTR x0, "minecraft:filled_map"
    bl _item_find
    ADR x19, ids
    str w0, [x19]
    CSTR x0, "minecraft:map"
    bl _item_find
    str w0, [x19, #4]
    CSTR x0, "minecraft:red_banner[rotation=3]"
    bl _st_find
    ADR x9, bstate
    str w0, [x9]
    ; colours as blocks.rs has them in its own test
    ADR x0, _maps_palette
    ldr w9, [x0, #1<<4]
    MOV32 w10, 0xff277d59                       ; 89, 125, 39
    IS "grass, low", w9, w10
    ldr w9, [x0, #(61<<2|3)<<2]
    MOV32 w10, 0xff4f5843                       ; 67, 88, 79
    IS "lichen, lowest", w9, w10
    ldr w9, [x0, #(62<<2)<<2]
    IS "nothing", w9, #0

    ADR x20, level
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x20, #LVL_MINY]
    mov w9, #1
    str w9, [x20, #LVL_AUTH]
    ADR x0, pl
    mov x1, x20
    ADR x2, iv
    mov w9, #3
    str w9, [x2, #IV_SELECTED]
    CKCALL _maps_enter
    ; the banner: red, called Home
    mov x0, #BE_ITEMS
    bl _rt_alloc
    ADR x9, ban
    str x0, [x9]
    CSTR x9, "Home"
    str x9, [x0, #BE_NAME]

    CSTR x0, "build/t_maps/cases.bin"
    ADR x1, val+32
    bl _rt_read_file
    mov x19, x0
    CSTR x0, "build/t_maps/expect.bin"
    ADR x1, val+32
    bl _rt_read_file
    mov x20, x0
    ldr w21, [x19], #4
1:  bl painted
    add x19, x19, #80
    mov x9, #16388
    add x20, x20, x9
    subs w21, w21, #1
    b.ne 1b

    ; banners and frames of map 1
    mov w0, #1
    bl _maps_get
    mov x22, x0
    ldr w9, [x22, #MD_NDECO]                    ; Home, the far one is off the map, the frame, the player
    IS "markers of map 1", w9, #3
    ldr x23, [x22, #MD_DECO]
    ldrb w0, [x23, #DC_TYPE]
    bl _maps_sprite
    CSTR x1, "red_banner"
    bl _strcmp
    IS "red banner", w0, #0
    ldrsb w9, [x23, #DC_X]                      ; (40 - 64) / 2 = -12 pixels, (30 + 64) / 2 = 47
    IS "banner x", w9, #-23
    ldrsb w9, [x23, #DC_Z]
    IS "banner z", w9, #94
    ldrb w9, [x23, #DC_ROT]
    IS "banner turned", w9, #8
    mov x0, x23
    ADR x1, nv
    CKCALL _maps_name
    IS "name is text", w0, #8
    ADR x0, nv
    CSTR x1, "Home"
    bl _nbtr_is
    IS "name is Home", w0, #1
    ldrb w9, [x23, #DC_SIZE+DC_TYPE]
    IS "frame", w9, #1
    ldrb w9, [x23, #DC_SIZE+DC_ROT]             ; 270 degrees
    IS "frame turned", w9, #12
    ; the banner is used: forgotten, used again: noted
    ADR x0, iv
    mov w1, #1
    bl give
    ldr w24, [x22, #MD_DREV]
    mov w0, #BANX
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    CKCALL _maps_use_on
    IS "banner used", w0, #1
    ldr w9, [x22, #MD_NDECO]
    IS "forgotten", w9, #2
    ldr w9, [x22, #MD_DREV]
    cmp w9, w24
    cset w0, ne
    CHECK "a new look", xzr
    mov w0, #BANX
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    CKCALL _maps_use_on
    IS "banner used again", w0, #1
    ldr w9, [x22, #MD_NDECO]
    IS "noted", w9, #3
    ldr x23, [x22, #MD_DECO]
    ldrsb w9, [x23, #2*DC_SIZE+DC_X]            ; 40.5: -11.75 pixels
    IS "banner x, from its middle", w9, #-23
    ldrsb w9, [x23, #2*DC_SIZE+DC_Z]
    IS "banner z, from its middle", w9, #95
    mov w0, #1
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    CKCALL _maps_use_on
    IS "no banner there", w0, #0
    ADR x0, iv
    mov w1, #0                                  ; map 0 ends at 63
    bl give
    mov w0, #BANX
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    CKCALL _maps_use_on
    IS "inside map 0", w0, #1
    ADR x0, iv
    mov w1, #3                                  ; 448 +- 512: 40 is inside, and unlimited
    bl give
    mov w0, #0
    bl _maps_get
    ldr w9, [x0, #MD_NDECO]                     ; the player and the banner
    IS "map 0 has both", w9, #2

    ; taken back as they were for the check of the files
    mov w0, #BANX
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    ADR x0, iv
    mov w1, #0
    bl give
    mov w0, #BANX
    mov w1, #BANY
    mov w2, #BANZ
    ADR x3, iv
    bl _maps_use_on
    CKCALL _maps_save
    IS "saved", w0, #0

    ; a new map: numbers go on from the file
    ADR x25, sk
    ADR x9, ids
    ldr w1, [x9, #4]
    mov x0, x25
    mov w2, #2
    bl _item_set
    ADR x9, pl
    MOV64 x10, 0x4056800000000000               ; 90.0
    str x10, [x9, #PL_POS]
    MOV64 x10, 0xc059000000000000               ; -100.0
    str x10, [x9, #PL_POS+16]
    ADR x9, level
    str wzr, [x9, #LVL_DIM]
    mov x0, x25
    mov w1, #0
    CKCALL _maps_use
    IS "an empty map is used", w0, #1
    ldr w9, [x25, #SK_COUNT]
    IS "one is gone", w9, #1
    ADR x0, iv+1*SK_SIZE                        ; 0 and 3 have maps
    bl mapid
    IS "number 11", w0, #11
    mov w0, #11
    bl _maps_get
    ldp w9, w10, [x0, #MD_CX]                   ; cells of 128 from -64: 64..191 and -192..-65
    IS "cell x", w9, #128
    IS "cell z", w10, #-128
    mov x0, x25
    mov w1, #0
    CKCALL _maps_use
    mov x0, x25
    bl mapid
    IS "the last one becomes number 12", w0, #12
    ldr w9, [x25, #SK_ITEM]
    ADR x10, ids
    ldr w10, [x10]
    IS "a filled map", w9, w10
    ldr w9, [x25, #SK_COUNT]
    IS "one of them", w9, #1
    ADR x9, heard
    ldr w9, [x9]
    IS "two sounds", w9, #2
    ADR x25, sk
    mov x0, x25
    mov w1, #0
    CKCALL _maps_use
    IS "a filled map is none", w0, #0

    ; scaled: taken from the crafting grid
    ADR x0, sk
    mov w1, #2                                  ; the old map 2: 192, 192, scale 2
    bl give
    ADR x0, sk
    mov w1, #1
    CSTR x2, "minecraft:map_post_processing"
    bl comp
    ADR x0, sk
    CKCALL _maps_made
    IS "made", w0, #1
    ADR x0, sk                                  ; Shift-click makes a second one of the same map
    bl mapid
    IS "scaled copy is number 13", w0, #13
    ADR x0, sk
    mov w1, #2
    bl give
    ADR x0, sk
    mov w1, #1
    CSTR x2, "minecraft:map_post_processing"
    bl comp
    ADR x0, sk
    CKCALL _maps_made
    ADR x0, sk
    bl mapid
    IS "and the next number 14", w0, #14
    ADR x0, sk
    CSTR x1, "minecraft:map_post_processing"
    ADR x2, nv
    bl _item_comp_get
    IS "nothing left to do", w0, #0
    mov w0, #14
    bl _maps_get
    mov x22, x0
    ldr w9, [x22, #MD_SCALE]
    IS "one scale up", w9, #3
    ldp w9, w10, [x22, #MD_CX]                  ; (192 + 64) div 1024 = 0: 448
    IS "its middle x", w9, #448
    IS "its middle z", w10, #448
    ldr x9, [x22, #MD_COLORS]
    mov w10, #0
    mov w11, #2048
2:  ldr x12, [x9], #8
    orr x10, x10, x12
    subs w11, w11, #1
    b.ne 2b
    IS "nothing on it yet", x10, #0
    ; locked
    ADR x0, sk
    mov w1, #12
    bl give                                     ; number 12 is new and empty: paint a little
    mov w0, #12
    bl _maps_get
    ldr x9, [x0, #MD_COLORS]
    mov w10, #77
    strb w10, [x9, #500]
    ADR x0, sk
    mov w1, #0
    CSTR x2, "minecraft:map_post_processing"
    bl comp
    ADR x0, sk
    CKCALL _maps_made
    ADR x0, sk
    bl mapid
    IS "a locked copy is number 15", w0, #15
    mov w0, #15
    bl _maps_get
    ldr w9, [x0, #MD_FLAGS]
    IS "locked and tracking", w9, #3
    ldr x9, [x0, #MD_COLORS]
    ldrb w9, [x9, #500]
    IS "with what was on it", w9, #77
    ; a map without a number only loses the order
    ADR x0, sk
    ADR x9, ids
    ldr w1, [x9]
    mov w2, #1
    bl _item_set
    ADR x0, sk
    mov w1, #1
    CSTR x2, "minecraft:map_post_processing"
    bl comp
    ADR x0, sk
    CKCALL _maps_made
    ADR x9, sk
    ldr x9, [x9, #SK_COMP]
    IS "no number out of nothing", x9, #0
    ; the cartography table asks
    mov w0, #15
    ADR x9, _work_map_fn
    ldr x9, [x9]
    blr x9
    IS "known", w0, #1
    IS "locked", w1, #1
    IS "scale 0", w2, #0
    mov w0, #1234
    ADR x9, _work_map_fn
    ldr x9, [x9]
    blr x9
    IS "not known", w0, #0
    mov w0, #1234
    ADR x9, _recipe_map_scale_fn
    ldr x9, [x9]
    blr x9
    IS "no scale", w0, #-1

    CKCALL _maps_save
    IS "saved again", w0, #0

    ; map 1 leaves its item frame: 12 70 -9, entity 77 (maps_model.py). Not saved, so the files stay as they are.
    mov w0, #1
    bl _maps_get
    mov x22, x0
    ldr w23, [x22, #MD_NDECO]
    ldr w9, [x22, #84]                          ; MD_NFRM of maps.s
    IS "one frame noted", w9, #1
    ADR x1, frpos
    mov w0, #1
    mov w2, #78
    str wzr, [x1]
    CKCALL _maps_unframed                       ; another frame at another place
    ldr w9, [x22, #MD_NDECO]
    IS "another frame's marker is not touched", w9, w23
    ldr w9, [x22, #84]
    IS "nor its note", w9, #1
    ADR x1, frpos
    mov w9, #12
    str w9, [x1]
    str wzr, [x22, #96]                         ; MD_DIRTY
    mov w0, #1
    mov w2, #77
    CKCALL _maps_unframed
    ldr w9, [x22, #MD_NDECO]
    sub w10, w23, #1
    IS "the marker is gone", w9, w10
    ldr x10, [x22, #MD_DECO]
    mov w11, #0
1:  cbz w9, 2f
    ldrb w12, [x10], #DC_SIZE
    sub w9, w9, #1
    cmp w12, #1
    cinc w11, w11, eq
    b 1b
2:  IS "no frame is left on it", w11, #0
    ldr w9, [x22, #84]
    IS "nor noted", w9, #0
    ldr w9, [x22, #96]
    IS "to be saved", w9, #1
    ADR x1, frpos
    mov w0, #1234
    mov w2, #77
    CKCALL _maps_unframed                       ; no such map
    mov w0, #1234
    CKCALL _maps_crowded
    IS "no such map is not crowded", w0, #0
    mov w0, #1
    CKCALL _maps_crowded
    IS "few markers", w0, #0
    ; 257 red banners and a red X, which does not count
    ldr x24, [x22, #MD_DECO]
    ldr w25, [x22, #MD_NDECO]
    ADR x26, crowd
    mov w9, #257
    mov w10, #24                                ; red_banner
    mov x11, x26
3:  strb w10, [x11], #DC_SIZE
    subs w9, w9, #1
    b.ne 3b
    mov w10, #26
    strb w10, [x11]
    str x26, [x22, #MD_DECO]
    mov w9, #256
    str w9, [x22, #MD_NDECO]
    mov w0, #1
    CKCALL _maps_crowded
    IS "256 are not too many", w0, #0
    mov w9, #258
    str w9, [x22, #MD_NDECO]
    mov w0, #1
    CKCALL _maps_crowded
    IS "257 are", w0, #1
    mov w10, #26
    strb w10, [x26]
    mov w0, #1
    CKCALL _maps_crowded
    IS "the red X does not count", w0, #0
    str x24, [x22, #MD_DECO]
    str w25, [x22, #MD_NDECO]

    ; what a server says
    ADR x9, level
    str wzr, [x9, #LVL_AUTH]
    ADR x0, pl
    ADR x1, level
    ADR x2, iv
    CKCALL _maps_enter
    mov w0, #1
    CKCALL _maps_get
    IS "a server's maps are not our files", x0, #0
    ADR x9, val
    mov w10, #126
    mov w11, #5
    stp w10, w11, [x9]
    mov w10, #3
    mov w11, #2
    stp w10, w11, [x9, #8]
    ADR x10, part
    str x10, [x9, #16]
    mov w0, #1
    mov w1, #2
    mov w2, #1
    ADR x3, decs
    mov w4, #2
    mov x5, x9
    CKCALL _maps_remote
    mov w0, #1
    CKCALL _maps_get
    mov x22, x0
    ldr w9, [x22, #MD_FLAGS]
    IS "locked there", w9, #3
    ldr w9, [x22, #MD_NDECO]
    IS "two markers", w9, #2
    ldr x9, [x22, #MD_COLORS]
    ldrh w10, [x9, #5*128+126]
    MOV32 w11, 0x0b0a
    IS "first row, its third pixel is outside", w10, w11
    ldrh w10, [x9, #6*128+126]
    MOV32 w11, 0x0e0d
    IS "second row", w10, w11
    ldrb w10, [x9, #6*128]
    IS "nothing beside it", w10, #0
    mov x0, x22
    ADR x1, rgba
    CKCALL _maps_rgba
    ldr w24, [x22, #MD_REV]
    mov w0, #1
    mov w1, #2
    mov w2, #1
    mov x3, #0
    mov w4, #-1
    ADR x5, val
    CKCALL _maps_remote
    ldr w9, [x22, #MD_REV]
    IS "the same again changes nothing", w9, w24
    ldr w9, [x22, #MD_NDECO]
    IS "markers stay", w9, #2
    ADR x0, sk                                  ; a server's result: its number stays
    mov w1, #1
    bl give
    ADR x0, sk
    mov w1, #1
    CSTR x2, "minecraft:map_post_processing"
    bl comp
    ADR x0, sk
    CKCALL _maps_made
    ADR x0, sk
    bl mapid
    IS "still number 1", w0, #1
    ADR x0, sk
    CSTR x1, "minecraft:map_post_processing"
    ADR x2, nv
    bl _item_comp_get
    IS "no order left", w0, #0
    ADR x9, level                               ; a number that _maps_get found no file for
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    MOV32 w0, 7777
    CKCALL _maps_get
    IS "no such map", x0, #0
    MOV32 w0, 7777
    mov w1, #2
    mov w2, #1
    mov x3, #0
    mov w4, #-1
    ADR x5, val
    CKCALL _maps_remote
    ADR x9, level
    str wzr, [x9, #LVL_AUTH]
    MOV32 w0, 7777
    CKCALL _maps_get
    mov x22, x0
    cmp x0, #0
    cset w9, ne
    IS "now there is one", w9, #1
    ldr x9, [x22, #MD_COLORS]
    ldrh w10, [x9, #5*128+126]
    MOV32 w11, 0x0b0a
    IS "with the pixels that were sent", w10, w11
    CKCALL _maps_leave
    CSTR x0, "maps"
    bl _t_done
    LEAVE
80: CSTR x0, "SKIP maps: no build/pack/26.4.1.pack or build/t_maps/world.bin"
    bl _puts
    mov w0, #0
    LEAVE
.zerofill __DATA,__bss,crowd,258*DC_SIZE,3
.data
.p2align 2
frpos: .long 12, 70, -9
.section __TEXT,__const
.p2align 3
part: .byte 10, 11, 12, 13, 14, 15
.p2align 3
decs: .byte 0, 5, 250, 3
    .space DC_SIZE-4
    .byte 26, 1, 2, 0
    .space DC_SIZE-4
