; lightning.s on the real modules of the game, without a window. Shapes and lives bit for bit against test/lightning_ref.py;
; what a strike does is written at each check and comes from Horizon's game/entities/lightning.rs.
; Links every module of the game but main. Needs build/pack, prints SKIP without it. 3x3 lit chunks, stone at y 60..63.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.include "sky.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set LB_LIFE, EN_DATA0+4
.set LB_FLASHES, EN_DATA0+8
.set LB_VISUAL, EN_DATA0+12
.set LB_SEED, EN_DATA0+16
.set LB_FIRES, EN_DATA0+28
.set MESH_BYTES, BOLT_QUADS*48

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mesh,MESH_BYTES,4
.zerofill __DATA,__bss,frm,FP_SIZE,4
.zerofill __DATA,__bss,tgt,16,3
.zerofill __DATA,__bss,cnt,4,2
.zerofill __DATA,__bss,cntype,4,2
.zerofill __DATA,__bss,lastent,8,3
.zerofill __DATA,__bss,bertout,32,3
.section __DATA,__data
.p2align 3
bertnv: .quad bert+2, bertend           ; NV of nbt.s: the text behind its length, its end, the type of a string
    .long 8, 0
    .quad 0, 0, 0
bert: .byte 0, 4
    .ascii "Bert"
bertend:
.p2align 3
channv: .quad chan, chanend             ; the components of a stack: a compound
    .long 10, 0
    .quad 0, 0, 0
chan: .byte 10, 0, 22
    .ascii "minecraft:enchantments"
    .byte 3, 0, 20
    .ascii "minecraft:channeling"
    .byte 0, 0, 0, 1, 0, 0
chanend:
.zerofill __DATA,__bss,traps,4,2
.zerofill __DATA,__bss,heard,264,3          ; how many, then 32 each: sound, volume, pitch, place
.text
.macro IS v, name, idx=x26
    mov w26, w0
    MOV32 w9, \v
    cmp w0, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro COND cc, name, idx=#0
    cset x0, \cc
    CHECK "\name", \idx
.endm
.macro SET x, y, z, name                    ; a state, placed with all updates
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    MOV32 w1, \x
    MOV32 w2, \y
    MOV32 w3, \z
    mov w5, #UPD_ALL
    bl _lvl_set
.endm
.macro THERE x, y, z, name, what            ; exactly that state is there
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w27, w0
    ADR x0, _lvl_main
    MOV32 w1, \x
    MOV32 w2, \y
    MOV32 w3, \z
    bl _lvl_get
    mov w26, w0
    cmp w0, w27
    COND eq, "\what", x26
.endm
.macro POSD x, y, z                         ; d0-d2, in halves of a block
    MOV32 w9, \x
    MOV32 w10, \y
    MOV32 w11, \z
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
.endm
.macro SPAWN r, name, x, y, z               ; halves of a block
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    POSD \x, \y, \z
    bl _ent_spawn
    mov \r, x0
.endm
.macro BOLT r, visual, x, y, z
    ADR x0, _lvl_main
    mov w1, #\visual
    POSD \x, \y, \z
    CKCALL _bolt_spawn
    mov \r, x0
.endm
.macro TICK r
    mov x0, \r
    CKCALL _ent_tick
.endm
.macro COUNT name, n, what                  ; entities of a type; lastent = the last one
    CSTR x0, "minecraft:\name"
    bl howmany
    IS \n, "\what"
.endm
.macro DIFF n
    ADR x9, _lvl_main
    mov w10, #\n
    str w10, [x9, #LVL_DIFFICULTY]
.endm
.macro CLEAR
    ADR x0, _lvl_main
    bl _ent_clear
.endm
.macro TARGET x, z, tx, ty, tz, what
    ADR x0, _lvl_main
    MOV32 w1, \x
    MOV32 w2, \z
    ADR x3, tgt
    CKCALL _bolt_target
    IS 1, "\what: there is one"
    ADR x9, tgt
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    MOV32 w10, \tx
    MOV32 w11, \ty
    MOV32 w12, \tz
    cmp w0, w10
    ccmp w1, w11, #0, eq
    ccmp w2, w12, #0, eq
    cset x0, eq
    and x9, x1, #0xffff
    lsl x9, x9, #16
    orr x9, x9, x2, lsl #32
    bfi x9, x10, #0, #0+16
    CHECK "\what", x9
.endm
.macro HP r, want, what                     ; whole health points
    ldr s0, [\r, #EN_HEALTH]
    fcvtzs w0, s0
    IS \want, "\what"
.endm

howmany:
    ENTER
    bl _ent_find
    ADR x9, cntype
    str w0, [x9]
    ADR x9, cnt
    str wzr, [x9]
    ADR x9, lastent
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, count1
    mov x2, #0
    bl _ent_each
    ADR x9, cnt
    ldr w0, [x9]
    LEAVE
count1:
    ADR x9, cntype
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    b.ne 1f
    ADR x9, cnt
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, lastent
    str x0, [x9]
1:  ret
ticks:                                      ; (w0 n) the level's, without the entities
    ENTER
    mov w19, w0
1:  ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _lvl_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; fires(w0 1 = put them out) -> w0 how many blocks of fire are within 3 of 0 64 0
fires:
    ENTER
    ADR x28, _bx                            ; BLKOF's
    mov w23, w0
    CSTR x0, "minecraft:fire"
    bl _blk_find
    mov w24, w0
    mov w25, #0
    mov w19, #-3
1:  mov w20, #61
2:  mov w21, #-3
3:  ADR x0, _lvl_main
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    BLKOF w9, w0
    cmp w9, w24
    b.ne 4f
    add w25, w25, #1
    cbz w23, 4f
    ADR x0, _lvl_main
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, #0
    bl _lvl_raw_set
4:  add w21, w21, #1
    cmp w21, #3
    b.le 3b
    add w20, w20, #1
    cmp w20, #67
    b.le 2b
    add w19, w19, #1
    cmp w19, #3
    b.le 1b
    mov w0, w25
    LEAVE
stand:                                      ; (d0-d2): where the player is, as _al_before says it
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    b _al_before
.macro STAND x, y, z
    POSD \x, \y, \z
    bl stand
.endm
.macro HEAL                                 ; the player whole again
    ADR x9, _sv_vit
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    str wzr, [x9, #VT_INVUL]
    str wzr, [x9, #VT_FIRE]
.endm

world:
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w23, w0
    mov w19, #-1
1:  mov w20, #-1
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, #0xf0
    MOV32 x2, WORLD_H*256
    bl _memset
    mov w22, #0
3:  ADR x0, _lvl_main
    and w9, w22, #15
    add w1, w9, w19, lsl #4
    lsr w2, w22, #8
    add w2, w2, #60
    ubfx w9, w22, #4, #4
    add w3, w9, w20, lsl #4
    mov w4, w23
    bl _lvl_raw_set
    add w22, w22, #1
    cmp w22, #1024
    b.ne 3b
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #1
    b.le 2b
    add w19, w19, #1
    cmp w19, #1
    b.le 1b
    LEAVE

shapes:                                     ; x19 = the reference
    ENTER
    mov x19, x0
    ldr w20, [x19], #8
    mov w21, #0
1:  ldr x0, [x19], #8
    ADR x1, mesh
    CKCALL _bolt_mesh
    ADR x0, mesh
    mov x1, x19
    MOV32 x2, MESH_BYTES
    bl _memcmp
    cmp w0, #0
    COND eq, "a bolt's shape, bit for bit", x21
    MOV32 x9, MESH_BYTES
    add x19, x19, x9
    add w21, w21, #1
    cmp w21, w20
    b.ne 1b
    mov x0, x19
    LEAVE

lives:                                      ; (x0 the reference's bolts, w1 how many)
    ENTER
    ADR x28, _bx                            ; BLKOF's
    mov x19, x0
    mov w20, w1
    mov w21, #0                             ; bolt
1:  ldr w9, [x19, #12]
    ADR x10, _lvl_main
    str w9, [x10, #LVL_DIFFICULTY]
    ADR x0, _lvl_main
    ldr w1, [x19, #8]
    POSD 1, 128, 1
    bl _bolt_spawn
    mov x22, x0
    ldr w27, [x0, #EN_ID]
    ldr x1, [x19]
    add x0, x0, #EN_RNG
    bl _lr_seed
    ldp w23, w24, [x19, #16]                ; ticks, fires
    add x19, x19, #24
    mov w25, #0
2:  ADR x9, _sky_flash
    str wzr, [x9]
    TICK x22
    ldp w9, w10, [x19]
    ldr w11, [x22, #LB_LIFE]
    ldr w12, [x22, #LB_FLASHES]
    ldr x13, [x19, #8]
    ldr x14, [x22, #LB_SEED]
    ldp w15, w16, [x19, #16]
    ldr w17, [x22, #LB_FIRES]
    ADR x0, _sky_flash
    ldr w1, [x0]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    ccmp x13, x14, #0, eq
    ccmp w15, w17, #0, eq
    ccmp w16, w1, #0, eq
    cset x0, eq
    orr w9, w25, w21, lsl #16
    CHECK "a bolt's life, tick by tick (index: bolt << 16 | tick)", x9
    add x19, x19, #24
    add w25, w25, #1
    cmp w25, w23
    b.ne 2b
    TICK x22                                ; and then it is gone
    mov w0, w27
    bl _ent_by_id
    cbz x0, 3f
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    cset x0, ne
    eor x0, x0, #1
3:  cmp x0, #0
    COND eq, "a bolt goes when its last flash is over", x21
    mov w26, w24                            ; its fires are where they should be
    CSTR x0, "minecraft:fire"
    bl _blk_find
    mov w23, w0
4:  cbz w26, 5f
    ADR x0, _lvl_main
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    add x19, x19, #12
    bl _lvl_get
    BLKOF w9, w0
    cmp w9, w23
    COND eq, "fire where the bolt drew it", x21
    sub w26, w26, #1
    b 4b
5:  add x19, x19, #7
    and x19, x19, #~7
    mov w0, #1
    bl fires
    cmp w0, w24
    COND eq, "and nowhere else", x21
    CLEAR
    add w21, w21, #1
    cmp w21, w20
    b.ne 1b
    LEAVE

rods:
    ENTER
    DIFF 1
    SET 0, 64, 0, "lightning_rod"
    BOLT x19, 1, 1, 130, 1
    TICK x19
    THERE 0, 64, 0, "lightning_rod", "a bolt only to be seen leaves the rod alone"
    BOLT x19, 0, 1, 130, 1
    TICK x19
    THERE 0, 64, 0, "lightning_rod[powered=true]", "a struck rod is powered"
    mov w0, #7
    bl ticks
    THERE 0, 64, 0, "lightning_rod[powered=true]", "for 7 ticks at least"
    mov w0, #1
    bl ticks
    THERE 0, 64, 0, "lightning_rod", "and off after 8"
    SET 0, 64, 0, "oxidized_copper"
    BOLT x19, 1, 1, 130, 1                  ; clearCopperOnLightningStrike: every server bolt
    TICK x19
    THERE 0, 64, 0, "copper_block", "struck copper is new again"
    SET 0, 64, 0, "air"
    CLEAR
    ; where a bolt goes
    STAND 80, 128, 80
    TARGET 3, 5, 3, 64, 5, "the top of the column"
    SET 10, 64, -5, "lightning_rod"
    TARGET 3, 5, 10, 65, -5, "a rod draws it"
    SET 6, 64, 5, "exposed_lightning_rod"
    TARGET 3, 5, 6, 65, 5, "the nearest one"
    SET 6, 66, 5, "stone"
    TARGET 3, 5, 10, 65, -5, "but not one under a roof"
    SET 6, 66, 5, "air"
    SET 10, 64, -5, "air"
    SET 0, 64, 5, "lightning_rod[facing=down]"
    TARGET 3, 5, 0, 65, 5, "of two as near the one of the first column"
    SET -1, 64, 5, "lightning_rod"          ; 4 away in chunk -1, against 3
    TARGET 3, 5, 0, 65, 5, "distance before chunk order"
    SET 0, 64, 5, "air"
    SET -1, 64, 5, "air"
    SET 6, 64, 5, "air"
    ADR x0, _lvl_main
    mov w1, #100
    mov w2, #100
    ADR x3, tgt
    CKCALL _bolt_target
    IS 0, "nothing where nothing is loaded"
    SPAWN x19, "pig", 3, 128, 5
    TARGET 3, 5, 1, 64, 2, "someone alive under the open sky draws it"
    mov w0, #0xe0                           ; the light engine does not run here
    bl light
    TARGET 3, 5, 3, 64, 5, "but not in the shade"
    mov w0, #0xf0
    bl light
    CLEAR
    STAND 9, 128, 13
    TARGET 3, 5, 4, 64, 6, "the player as well"
    STAND 15, 128, 11
    TARGET 3, 5, 3, 64, 5, "but not from 4.5 away"
    STAND 80, 128, 80
    LEAVE
light:                                      ; (w0 sky << 4 | block) at 1 64 2
    ENTER
    mov w19, w0
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    bl _lvl_chunk
    MOV32 x9, CH_LIGHT
    add x0, x0, x9
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_MINY]
    mov w10, #64
    sub w9, w10, w9
    lsl w9, w9, #8
    orr w9, w9, #1
    orr w9, w9, #2<<4
    strb w19, [x0, w9, uxtw]
    LEAVE

.macro STRIKE visual=0                      ; the first tick of a bolt at 0 64 0. x19 = the bolt
    BOLT x19, \visual, 1, 128, 1
    TICK x19
.endm
.macro BURN r, n
    mov w9, #\n
    str w9, [\r, #EN_FIRE]
.endm
.macro GONE id, what
    mov w0, \id
    bl gone
    IS 1, "\what"
.endm
gone:                                       ; (w0 id) -> 1
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_by_id
    mov x9, x0
    mov w0, #1
    cbz x9, 1f
    ldr w9, [x9, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    cset w0, ne
1:  ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,stack,SK_SIZE,3

strikes:
    ENTER
    STAND 80, 128, 80
    DIFF 1                                  ; no fire on the ground in the way
    SPAWN x20, "pig", 3, 128, 3
    STRIKE 1
    HP x20, 10, "a bolt only to be seen hurts nobody"
    CLEAR
    SPAWN x20, "pig", 3, 128, 3
    SPAWN x21, "pig", 9, 128, 1             ; 4 away, 0.45 of it pig: out of reach
    SPAWN x22, "pig", 1, 145, 1             ; 8.5 up
    SPAWN x23, "pig", 1, 120, 1             ; 4 down, 0.9 high: its head is 3.1 below
    STRIKE
    COUNT "zombified_piglin", 2, "pigs become zombified piglins, 3 around and 9 up"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w20, [x9, #EN_EQUIP]
    CSTR x0, "minecraft:golden_sword"
    bl _item_find
    mov w21, w0
    CSTR x0, "minecraft:golden_spear"
    bl _item_find
    cmp w20, w0
    ccmp w20, w21, #4, ne
    COND eq, "with a golden sword or spear", x20
    COUNT "pig", 2, "and no others"
    CLEAR
    SPAWN x20, "villager", 3, 128, 3
    mov w9, #15
    str w9, [x20, #EN_INVUL]
    mov x0, x20
    ADR x1, bertnv
    CKCALL _name_set
    mov x0, x20
    mov w1, #1
    CKCALL _name_show
    STRIKE
    COUNT "witch", 1, "a villager becomes a witch"
    ADR x9, lastent
    ldr x20, [x9]
    ldr w0, [x20, #EN_INVUL]
    IS 0, "without the damage cooldown"
    mov x0, x20
    CKCALL _name_shown
    IS 1, "its name is shown as before"
    mov x0, x20
    ADR x1, bertout
    mov x2, #32
    CKCALL _name_plain
    IS 4, "and is as long"
    ADR x9, bertout
    ldr w20, [x9]
    MOV32 w9, 0x74726542                    ; "Bert"
    cmp w20, w9
    COND eq, "and says Bert", x20
    COUNT "villager", 0, "and is one no more"
    CLEAR
    DIFF 0
    SPAWN x20, "pig", 3, 128, 3
    BURN x20, -1
    SPAWN x21, "villager", -1, 128, 3
    BURN x21, 5
    STRIKE
    HP x20, 5, "in peace a pig is hurt instead"
    ldr w0, [x20, #EN_FIRE]
    IS 160, "and burns for 8 seconds"
    HP x21, 15, "and a villager"
    ldr w0, [x21, #EN_FIRE]
    IS 6, "what burns already does so a tick longer"
    CLEAR
    DIFF 1
    SPAWN x20, "creeper", 3, 128, 3
    STRIKE
    HP x20, 15, "a creeper is hurt"
    ldr w0, [x20, #288]                     ; hostile.s HD_FLAGS
    and w0, w0, #1
    IS 1, "and charged"
    CLEAR
    SPAWN x20, "turtle", 3, 128, 3
    STRIKE
    HP x20, 0, "a turtle dies"
    CLEAR
    SPAWN x20, "mooshroom", 3, 128, 3
    ldrh w21, [x20, #EN_DATA0]
    STRIKE
    ldrh w22, [x20, #EN_DATA0]
    eor w0, w21, w22
    cmp w0, #1
    mov w9, #0x100
    ccmp w0, w9, #4, ne
    COND eq, "a mooshroom changes its colour", x0
    TICK x19
    ldrh w0, [x20, #EN_DATA0]
    cmp w0, w22
    COND eq, "once for each bolt", x0
    HP x20, 10, "unhurt"
    CLEAR
    CSTR x0, "minecraft:stone"
    bl _item_find
    ADR x19, stack
    mov x1, x19
    mov w9, w0
    mov x0, x19
    mov w1, w9
    mov w2, #3
    bl _item_set
    ADR x0, _lvl_main
    mov x1, x19
    POSD 3, 128, 3
    bl _ent_drop
    ldr w20, [x0, #EN_ID]
    ADR x0, _lvl_main
    mov w1, #7
    POSD 3, 128, 1
    bl _xp_one
    ldr w21, [x0, #EN_ID]
    SPAWN x22, "oak_boat", 3, 128, -1
    ldr w22, [x22, #EN_ID]
    STRIKE
    GONE w20, "an item is destroyed"
    GONE w21, "an orb is"
    GONE w22, "and a boat"
    CLEAR
    ; the player
    HEAL
    STAND 3, 128, 3
    STRIKE 1
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcvtzs w0, s0
    IS 20, "a bolt only to be seen spares the player"
    ADR x9, _sv_vit
    mov w10, #-1
    str w10, [x9, #VT_FIRE]
    STRIKE
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcvtzs w0, s0
    IS 15, "a real one takes 5"
    ADR x9, _sv_vit
    ldr w0, [x9, #VT_FIRE]
    IS 160, "and the player burns"
    HEAL
    STAND 9, 128, 3
    STRIKE
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcvtzs w0, s0
    IS 20, "not from 4 away"
    CLEAR
    ; rule fire_spread_radius_around_player: 128 blocks as it comes
    DIFF 2
    STAND 1, 640, 1
    STRIKE
    mov w0, #1
    bl fires
    IS 0, "no fire far from every player"
    STAND 80, 128, 80
    STRIKE
    mov w0, #1
    bl fires
    cmp w0, #0
    COND ne, "fire near one"
    CLEAR
    LEAVE

; _bolt_viewers: lightning.rs in_viewer_box, 15 around, 15 down and 21 up, edges too, by the feet; living mobs, items, the player
.zerofill __DATA,__bss,view,513*8,3
.macro VIEWERS n, what
    mov x0, x19
    ADR x1, view
    CKCALL _bolt_viewers
    IS \n, "\what"
.endm
viewers:
    ENTER
    DIFF 1
    STAND 80, 128, 80
    BOLT x19, 1, 1, 128, 1
    VIEWERS 0, "nobody near, not even the bolt"
    SPAWN x20, "pig", 31, 128, 1
    VIEWERS 1, "a pig 15 away"
    ADR x9, view
    ldr x9, [x9]
    cmp x9, x20
    COND eq, "that pig"
    SPAWN x21, "pig", 32, 128, 1
    SPAWN x21, "pig", 1, 128, -30
    VIEWERS 1, "none 15.5 away, though its box reaches in"
    SPAWN x21, "pig", 1, 170, -29
    VIEWERS 2, "one 21 up and 15 away"
    SPAWN x21, "pig", 1, 171, 1
    VIEWERS 2, "none 21.5 up"
    SPAWN x21, "pig", 1, 98, 1
    VIEWERS 3, "one 15 down"
    SPAWN x21, "pig", 1, 97, 1
    VIEWERS 3, "none 15.5 down"
    str wzr, [x20, #EN_HEALTH]
    VIEWERS 2, "a dead one does not look on"
    SPAWN x21, "oak_boat", 9, 128, 9
    VIEWERS 2, "nor does a boat"
    SPAWN x21, "armor_stand", 9, 128, 9
    VIEWERS 2, "nor an armor stand"
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w1, w0
    ADR x0, stack
    mov w2, #3
    bl _item_set
    ADR x0, _lvl_main
    ADR x1, stack
    POSD 9, 128, 9
    bl _ent_drop
    VIEWERS 3, "an item does"
    STAND 31, 128, 31
    VIEWERS 4, "so does the player"
    ADR x9, view
    ldr x0, [x9, #24]
    IS 1, "who is a 1"
    STAND 7, 128, 7
    VIEWERS 3, "but not 3 away, where the bolt strikes"
    STAND 8, 128, 7
    VIEWERS 4, "3.5 away again"
    STAND 80, 128, 80
    CLEAR
    ; Channeling asks who was hit: a mob, no stand
    ADR x9, _lvl_main
    fmov s0, #1.0
    str s0, [x9, #LVL_THUNDER]
    SPAWN x19, "trident", 9, 128, 9
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    str w9, [x19, #EN_OWNER]
    CSTR x0, "minecraft:trident"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_STACK
    mov w2, #1
    bl _item_set
    add x0, x19, #EN_STACK
    ADR x1, channv
    bl _item_comp_set
    SPAWN x20, "armor_stand", 3, 128, 3
    SPAWN x21, "pig", 3, 128, 3
    mov x0, x19
    mov x1, x20
    CKCALL _bolt_channel
    COUNT "lightning_bolt", 0, "no bolt from an armor stand"
    mov x0, x19
    mov x1, #1
    CKCALL _bolt_channel
    COUNT "lightning_bolt", 0, "nor from the player"
    mov x0, x19
    mov x1, x21
    CKCALL _bolt_channel
    COUNT "lightning_bolt", 1, "one from a pig"
    str wzr, [x19, #EN_OWNER]
    mov x0, x19
    mov x1, x21
    CKCALL _bolt_channel
    COUNT "lightning_bolt", 1, "none when nobody threw it"
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_THUNDER]
    CLEAR
    ; whom it struck, it does not have as an onlooker
    DIFF 0
    BOLT x19, 0, 1, 128, 1
    SPAWN x20, "villager", 3, 128, 3
    SPAWN x21, "villager", 9, 128, 9
    VIEWERS 2, "two villagers before it strikes"
    TICK x19
    VIEWERS 1, "one afterwards"
    ADR x9, view
    ldr x9, [x9]
    cmp x9, x21
    COND eq, "the one further away"
    BOLT x19, 1, 1, 128, 1
    VIEWERS 2, "for another bolt both"
    CLEAR
    LEAVE

trap:                                       ; _bolt_trap_fn
    ADR x9, traps
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.macro RAIN v
    ADR x9, _lvl_main
    fmov s0, \v
    str s0, [x9, #LVL_RAIN]
.endm
weather:
    ENTER
    STAND 80, 128, 80
    DIFF 3
    ADR x9, _spawn_strike_fn
    ldr x20, [x9]
    ADR x9, _bolt_trap_fn
    ADR x10, trap
    str x10, [x9]
    RAIN wzr
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    mov x16, x20
    bl _ck_call
    COUNT "lightning_bolt", 0, "no bolt without rain"
    RAIN #1.0
    MOV32 w21, 2000
    mov x22, #0                             ; columns seen: x, z
    mov w23, #0                             ; only to be seen
1:  ADR x0, _lvl_main
    mov w1, #-1
    mov w2, #0
    mov x16, x20
    bl _ck_call
    CSTR x0, "minecraft:lightning_bolt"
    bl howmany
    cmp w0, #1
    COND eq, "one bolt a strike", x21
    ADR x9, lastent
    ldr x24, [x9]
    cbz x24, 2f
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    asr w13, w10, #4
    asr w14, w12, #4
    cmn w13, #1
    ccmp w14, #0, #0, eq
    mov w9, #64
    ccmp w11, w9, #0, eq
    cset x0, eq
    and w10, w10, #15
    and w12, w12, #15
    mov x13, #1
    lsl x10, x13, x10
    add w12, w12, #16
    lsl x12, x13, x12
    orr x22, x22, x10
    orr x22, x22, x12
    ldr w9, [x24, #LB_VISUAL]
    add w23, w23, w9
    CHECK "on the ground of its chunk", x21
2:  CLEAR
    subs w21, w21, #1
    b.ne 1b
    MOV32 w9, 0xffffffff
    cmp x22, x9
    COND eq, "in every column", x22
    ADR x9, traps
    ldr w0, [x9]
    cmp w0, w23
    COND eq, "a trap's bolt is only to be seen", x23
    ; hard, day 0, nobody was here: 3 * 0.75 = 2.25 in 100 (difficulty * 0.01): 45 of 2000, spread 6.6
    sub w0, w23, #12
    cmp w0, #66
    COND ls, "traps in 2.25 of 100 strikes", x23
    ADR x9, _bolt_trap_fn
    str xzr, [x9]
    RAIN wzr
    LEAVE

.macro FRAME tick, rd
    ADR x0, frm
    ADR x1, _lvl_main
    mov w2, #\tick
    mov w3, #\rd
    CKCALL _bolt_frame
.endm
.macro QUADS n, what
    ADR x9, frm
    ldr w0, [x9, #FP_BOLTQUADS]
    IS \n, "\what"
.endm
frame:
    ENTER
    ADR x19, frm
    POSD 1, 140, 1
    stp d0, d1, [x19, #FP_CAMX]
    str d2, [x19, #FP_CAMX+16]
    FRAME 100, 8
    QUADS 0, "no bolts, nothing to draw"
    BOLT x20, 1, 41, 128, 1
    FRAME 101, 8
    QUADS 0, "no shape before the first tick"
    TICK x20
    FRAME 102, 8
    QUADS BOLT_QUADS, "then all its faces"
    ldr x0, [x20, #LB_SEED]
    ADR x1, mesh
    bl _bolt_mesh
    ADR x9, mesh
    ldr x10, [x19, #FP_BOLTS]
    mov w11, #BOLT_QUADS*4
    mov w12, #0
    fmov s4, #20.0                          ; 20.5 64 0.5 from 0.5 70 0.5
    fmov s5, #-6.0
1:  ldp s0, s1, [x9], #12
    ldp s2, s3, [x10], #12
    fadd s0, s0, s4
    fadd s1, s1, s5
    fcmp s0, s2
    cinc w12, w12, ne
    fcmp s1, s3
    cinc w12, w12, ne
    ldur s0, [x9, #-4]
    ldur s2, [x10, #-4]
    fcmp s0, s2
    cinc w12, w12, ne
    subs w11, w11, #1
    b.ne 1b
    mov w0, w12
    IS 0, "seen from the camera"
    CLEAR
    BOLT x20, 1, 201, 128, 1                ; 100 away
    TICK x20
    FRAME 103, 8
    QUADS 0, "at 8 chunks bolts end at 64 blocks"
    FRAME 103, 16
    QUADS BOLT_QUADS, "at 16 at 128"
    CLEAR
    SPAWN x20, "lightning_bolt", 41, 128, 1 ; one a server sent
    ldr w9, [x20, #EN_FLAGS]
    MOV32 w10, EF2_REMOTE
    orr w9, w9, w10
    str w9, [x20, #EN_FLAGS]
    ldr w21, [x20, #EN_ID]
    DIFF 3
    STAND 80, 128, 80
    FRAME 104, 8
    QUADS BOLT_QUADS, "a server's bolt is ticked by the frame"
    FRAME 104, 8
    ldr w0, [x20, #LB_LIFE]
    IS 1, "once for each tick"
    mov w22, #105
2:  ADR x0, frm
    ADR x1, _lvl_main
    mov w2, w22
    mov w3, #8
    bl _bolt_frame
    mov w0, w21
    bl gone
    cbnz w0, 3f
    add w22, w22, #1
    cmp w22, #205
    b.ne 2b
3:  cmp w22, #205
    COND ne, "until it is over", x22
    mov w0, #1
    bl fires
    IS 0, "and lights no fire"
    CLEAR
    LEAVE

hear:                                       ; the level's sound hook
    ADR x9, heard
    ldr w10, [x9]
    cmp w10, #8
    b.hs 1f
    add w11, w10, #1
    str w11, [x9], #8
    add x9, x9, x10, lsl #5
    stp s3, s4, [x9, #4]
    str w1, [x9]
    str d0, [x9, #16]
    str d1, [x9, #24]
1:  ret

; Horizon's tick_one_bolt: thunder at 10000 with a pitch of 0.8 to 1, then the impact at 2 with 0.5 to 0.7, once a bolt,
; also for one only to be seen (x26 1) and one a server sent (x26 2)
thunder:
    ENTER
    ADR x19, _lvl_hooks
    ldr x24, [x19, #56]
    ADR x9, hear
    str x9, [x19, #56]
    CSTR x0, "minecraft:entity.lightning_bolt.thunder"
    bl _snd_find
    mov w22, w0
    CSTR x0, "minecraft:entity.lightning_bolt.impact"
    bl _snd_find
    mov w23, w0
    cmp w22, #0
    ccmp w23, #0, #8, ge
    COND ge, "the sounds are known"
    mov w21, #0
1:  ADR x0, heard
    mov x1, #264
    bl _bzero
    BOLT x20, 1, 41, 128, 1
    cmp w21, #1
    cset w9, eq
    str w9, [x20, #LB_VISUAL]
    cmp w21, #2
    b.ne 2f
    ldr w9, [x20, #EN_FLAGS]
    MOV32 w10, EF2_REMOTE
    orr w9, w9, w10
    str w9, [x20, #EN_FLAGS]
    mov w26, #300                           ; that one is ticked by the frame
3:  ADR x0, frm
    ADR x1, _lvl_main
    mov w2, w26
    mov w3, #8
    bl _bolt_frame
    add w26, w26, #1
    cmp w26, #302
    b.ne 3b
    b 4f
2:  TICK x20
    TICK x20
4:  ADR x25, heard
    ldr w0, [x25], #8
    cmp w0, #2
    COND eq, "two sounds a bolt, not again a tick later", x21
    ldr w9, [x25]
    cmp w9, w22
    COND eq, "thunder first", x21
    ldr w9, [x25, #32]
    cmp w9, w23
    COND eq, "then the impact", x21
    ldr s0, [x25, #4]
    ldr s2, [x25, #36]
    MOV32 w9, 0x461c4000
    fmov s4, w9
    fcmp s0, s4
    fmov s5, #2.0
    fccmp s2, s5, #0, eq
    COND eq, "10000 and 2 loud", x21
    ldr s1, [x25, #8]
    ldr s3, [x25, #40]
    MOV32 w9, 0x3f4ccccd                    ; 0.8
    fmov s4, w9
    fmov s5, #1.0
    fcmp s1, s4
    fccmp s5, s1, #0, ge
    COND ge, "thunder's pitch 0.8 to 1", x21
    fmov s4, #0.5
    MOV32 w9, 0x3f333333                    ; 0.7
    fmov s5, w9
    fcmp s3, s4
    fccmp s5, s3, #0, ge
    COND ge, "the impact's 0.5 to 0.7", x21
    ldp d0, d1, [x25, #16]
    ldp d2, d3, [x20, #EN_POS]
    fcmp d0, d2
    fccmp d1, d3, #0, eq
    COND eq, "where it struck", x21
    CLEAR
    add w21, w21, #1
    cmp w21, #3
    b.ne 1b
    str x24, [x19, #56]
    LEAVE

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "lightning: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/t_lightning/ref.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "lightning: SKIP, no build/t_lightning/ref.bin (test/lightning_ref.py makes it)\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  mov x19, x0
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    mov x0, #0
    bl _wx_reload                       ; the biomes of weather.s; no assets are open, so no pictures
    bl _bg_init
    bl _al_init
    CKCALL _bolt_init
    CKCALL _bolt_init
    ADR x9, _al_spawning
    str wzr, [x9]
    bl _ui_open
    bl _book_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, pl
    bl _player_init
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl world
    ADR x9, pl
    str wzr, [x9, #PL_MODE]                 ; GM_SURVIVAL
    STAND 80, 128, 80
    mov x0, x19
    bl shapes
    ldr w1, [x19, #4]
    bl lives
    bl rods
    bl strikes
    bl viewers
    bl weather
    bl frame
    bl thunder
    CSTR x0, "lightning"
    bl _t_done
    LEAVE
