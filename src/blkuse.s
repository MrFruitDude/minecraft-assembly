; Blocks a player uses that need more than their state: shelves, conduits, containers with a lock, a compass on a lodestone, the
; debug stick. Ported from reference/horizon/crates: horizon-client/src/game/blocks/shelf.rs (S), .../blocks/debug_stick.rs (D),
; .../blocks/block_entity_anims.rs tick_conduit_servers with horizon-client-render/src/block_entity_anim.rs Conduit (C),
; .../world/storage.rs refuse_locked_container (L), .../blocks/maps/mod.rs use_lodestone_compass and .../items/inventory_tick.rs (M).
;
;   _bu_init()                                             names; from _bg_init. Again is fine
;   _bu_shelf(LVL*, const HT*, SK *hand, IV*, w4 creative) -> w0 0 not its turn, 2 done, swing, 3 done without
;   _bu_conduit(BE*)                                       every tick, from _bg_be_tick
;   _bu_locked(BE*) -> w0 1: its lock keeps the player out: said and heard already
;   _bu_lodestone(LVL*, const HT*, SK *hand, PL*, IV*, w5 creative) -> w0 1 done, swing
;   _bu_compasses(LVL*)                                    every tick: the player's compasses whose lodestone is gone
;   _bu_stick_use(LVL*, const HT*, SK *hand, w3 1 = creative and an operator, w4 sneaks) -> w0 1 that was the stick
;   _bu_stick_hit(LVL*, w1 x, w2 y, w3 z) -> w0 1: the main hand holds one: it chose the next property, nothing else happens
;   _bu_keeps() -> w0 1: the main hand holds a debug stick, which breaks nothing
;
; A shelf keeps its three stacks in BE_ITEMS, left to right as seen from the front; "align_items_to_bottom" stays in BE_RAW.
; Not here: other players than this game's own get no conduit power; compasses that mobs carry are not looked at.
; Main thread. x28 = _bx where blk.inc's macros are used.
.include "blk.inc"
.include "ge.inc"
.set TAG_BYTE, 1                    ; nbt.s
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NW_BUF, 0
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; of a conduit's block entity
.set CO_ACTIVE, 64                  ; u32
.set CO_NEXT, 72                    ; i64 next_ambient_sound
.set CO_RATE, 40                    ; C check: ticks between two looks at its frame
.set CO_FRAME, 16                   ; frame blocks it needs
.set CO_HUNT, 42                    ; and to attack
.set CO_POWER, 260                  ; ticks of conduit power
.set CO_NEAR, 128                   ; entities it looks at
.set LINE, 512                      ; bytes of a message
.set H_PLAYER_HI, 1                 ; gamecmd.s: the player's handle is this << 32
.set BOX_KIND, 1                    ; blockent.s K_BOX

.zerofill __DATA,__bss,bu,112,3
.set U_CHANGED, 0                   ; fn(BE*): the _be_changed_fn that was there before ours
.set U_FRAMES, 8                    ; tag conduit_effect_block
.set U_POWER, 12                    ; effect
.set U_MAGIC, 16                    ; damage type
.set U_COMPASS, 20                  ; items
.set U_STICK, 24
.set U_SPEARS, 28                   ; item tag: use_effects.interact_vibrations is false for them
.set U_SNDS, 32                     ; sounds, order of bu_sounds
.set U_LODE, 80                     ; block lodestone
.set U_PROPS, 88                    ; PR[] of the pack
.set U_PVALS, 96                    ; u32[] its property values
.zerofill __DATA,__bss,bu_enemy,256,3   ; u8 by entity type: 1 Enemy

.set BS_PLACE, 0
.set BS_TAKE, 1
.set BS_SWAP, 2
.set BS_MULTI, 3
.set BS_CON, 4
.set BS_COFF, 5
.set BS_CAMB, 6
.set BS_CSHORT, 7
.set BS_CATT, 8
.set BS_LOCKED, 9
.set BS_LODE, 10
.section __TEXT,__const
bu_sounds:
.irp n, shelf.place_item, shelf.take_item, shelf.single_swap, shelf.multi_swap, conduit.activate, conduit.deactivate, conduit.ambient, conduit.ambient.short, conduit.attack.target, chest.locked
    .asciz "minecraft:block.\n"
.endr
    .asciz "minecraft:item.lodestone_compass.lock"
    .byte 0
bu_friends:                         ; monsters by category that are no Enemy (hc/mobs.rs is_enemy)
.irp n, zombie_horse, camel_husk, zombie_nautilus, sulfur_cube
    .asciz "minecraft:\n"
.endr
    .byte 0
; what a lock calls the block (hr/containers.rs StockContainer), block names without "minecraft:"
bu_titles:
.macro BT n, key
    .asciz "\n"
    .asciz "container.\key"
.endm
    BT barrel, barrel
    BT dispenser, dispenser
    BT dropper, dropper
    BT hopper, hopper
    BT furnace, furnace
    BT smoker, smoker
    BT blast_furnace, blast_furnace
    BT brewing_stand, brewing
    BT crafter, crafter
    BT chest, chest
    BT trapped_chest, chest
    .byte 0
bu_target: .asciz "Target"
    .byte 0
.text

; Functions of modules that may be missing. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _pred_hand                   ; predicate.s. Without it every hand opens a lock
.weak_definition _pred_hand
.p2align 2
_pred_hand:
    mov w0, #1
    ret
.text
.p2align 2

; bu_snd(w0 BS_, x19 LVL*, d0-d2)
bu_snd:
    ADR x9, bu+U_SNDS
    ldr w1, [x9, w0, uxtw #2]
    tbnz w1, #31, 1f
    fmov s3, #1.0
    fmov s4, #1.0
    mov x0, x19
    b _lvl_sound
1:  ret
; bu_sndp(w0 BS_, x19 LVL*, x23 P): in the block's middle
bu_sndp:
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b bu_snd

FN _bu_init
    ENTER
    ADR x19, bu
    mov w0, #0
    CSTR x1, "minecraft:conduit_effect_block"
    bl _tag_find
    str w0, [x19, #U_FRAMES]
    mov w0, #1
    CSTR x1, "minecraft:spears"
    bl _tag_find
    str w0, [x19, #U_SPEARS]
    CSTR x0, "minecraft:conduit_power"
    bl _eff_find
    str w0, [x19, #U_POWER]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:magic"
    bl _reg_find
    str w0, [x19, #U_MAGIC]
    CSTR x0, "minecraft:compass"
    bl _item_find
    str w0, [x19, #U_COMPASS]
    CSTR x0, "minecraft:debug_stick"
    bl _item_find
    str w0, [x19, #U_STICK]
    CSTR x0, "minecraft:lodestone"
    bl _blk_find
    str w0, [x19, #U_LODE]
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #U_PROPS]
    mov w0, #SEC_PVALS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #U_PVALS]
    ADR x20, bu_sounds
    add x21, x19, #U_SNDS
1:  ldrb w9, [x20]
    cbz w9, 2f
    mov x0, x20
    bl _snd_find
    str w0, [x21], #4
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
2:  ; who is an Enemy: the monsters but four
    ADR x9, _ent_g
    ldr x20, [x9, #G_TYPES]
    ADR x21, bu_enemy
    cbz x20, 6f
    mov w22, #0
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    tbnz w0, #31, 6f
    ubfiz x9, x0, #6, #32
    add x9, x20, x9
    ldrb w23, [x9, #ET_CATEGORY]    ; MobCategory.MONSTER
    bl _ent_count
    mov w24, w0
3:  cmp w22, w24
    b.hs 4f
    add x9, x20, x22, lsl #6
    ldrb w9, [x9, #ET_CATEGORY]
    cmp w9, w23
    cset w9, eq
    strb w9, [x21, w22, uxtw]
    add w22, w22, #1
    b 3b
4:  ADR x20, bu_friends
5:  ldrb w9, [x20]
    cbz w9, 6f
    mov x0, x20
    bl _ent_find
    cmp w0, #255
    b.hi 51f                        ; also a name nobody knows
    strb wzr, [x21, w0, uxtw]
51: mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 5b
6:  ; a shelf that something else than a click changes is heard: behind the function survive.s has put there
    ADR x9, _be_changed_fn
    ldr x10, [x9]
    ADR x11, bu_changed
    cmp x10, x11
    b.eq 7f
    str x10, [x19, #U_CHANGED]
    str x11, [x9]
7:  LEAVE
; _ent_count() -> w0 how many entity types the registry has, 256 at most
_ent_count:
    ENTER
    mov w19, #0
1:  CSTR x0, "minecraft:entity_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 2f
    add w19, w19, #1
    cmp w19, #256
    b.lo 1b
2:  mov w0, w19
    LEAVE

; ================================================================ shelves

; bu_changed(BE*): _be_changed_fn. ShelfBlockEntity.setChanged without arguments: BLOCK_ACTIVATE (g/blocks/machines/mod.rs
; post_shelf_activation). Everything but a shelf costs two loads
bu_changed:
    ADR x9, bu
    ldr x16, [x9, #U_CHANGED]
    cbz x0, 2f
    ldr w10, [x0, #BE_NITEMS]
    cmp w10, #3
    b.eq 3f
1:  cbz x16, 2f
    br x16
2:  ret
3:  ENTER
    mov x20, x0
    cbz x16, 4f
    blr x16
4:  ldr x19, [x20, #BE_LEVEL]
    cbz x19, 9f
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    ldr w26, [x20, #BE_STATE]
    BNISA w26, Shelf, 9f
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    GEV0 x23, block_activate, w26
9:  LEAVE
; bu_quiet(x0 BE*): changed, but not that way
bu_quiet:
    ADR x9, bu
    ldr x16, [x9, #U_CHANGED]
    cbz x16, 1f
    br x16
1:  b _lvl_be_changed

; bu_felt(x0 SK*) -> w0 1 when using it is felt (UseEffects.interactVibrations): an empty hand and all but spears, if the stack
; does not say otherwise
bu_felt:
    ENTER NV_SIZE*2
    mov x19, x0
    bl _item_empty
    cbnz w0, 7f
    mov x0, x19
    CSTR x1, "!minecraft:use_effects"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 7f
    mov x0, x19
    CSTR x1, "minecraft:use_effects"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 5f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "interact_vibrations"
    bl _nbtr_get
    cbz w0, 7f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp w0, #0
    cset w0, ne
    LEAVE
5:  ADR x9, bu
    ldr w0, [x9, #U_SPEARS]
    ldr w1, [x19, #SK_ITEM]
    bl _tag_has
    eor w0, w0, #1
    LEAVE
7:  mov w0, #1
    LEAVE

; _bu_shelf: S use_shelf. Only for the main hand
.set SH_OUT, 0                      ; P[5] the shelves that hang together
.set SH_SIZE, 48
FN _bu_shelf
    BXENTER SH_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x25, x3
    mov w27, w4
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    PK x23, w9, w10, w11
    GET x23
    mov w26, w0
    BNISA w26, Shelf, 8f
    ; the slot: BlockHitResult against the front, three columns (hw/level/interact.rs hit_slot)
    GP w26, facing
    ldr w9, [x20, #HT_FACE]
    cmp w0, w9
    b.ne 8f
    cmp w9, #DU
    b.ls 8f
    UNP x23
    ldr d0, [x20, #HT_POINT]
    ldr d2, [x20, #HT_POINT+16]
    scvtf d3, w1
    scvtf d5, w3
    fsub d0, d0, d3
    fsub d2, d2, d5
    fmov d6, #1.0
    ldr w9, [x20, #HT_FACE]
    fsub d3, d6, d0                 ; north
    cmp w9, #DS
    fcsel d3, d0, d3, eq
    cmp w9, #DW
    fcsel d3, d2, d3, eq
    fsub d4, d6, d2
    cmp w9, #DE
    fcsel d3, d4, d3, eq
    fcvt s0, d3
    fmov s5, #16.0
    fmov s6, #3.0
    fdiv s6, s5, s6
    fmul s0, s0, s5
    fdiv s0, s0, s6
    fcvtms w22, s0
    cmp w22, #0
    csel w22, w22, wzr, gt
    mov w9, #2
    cmp w22, #2
    csel w22, w22, w9, lt
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 7f                      ; the server does it
    UNP x23
    mov x0, x19
    bl _lvl_be
    cbz x0, 8f
    mov x24, x0
    ldr w9, [x24, #BE_NITEMS]
    cmp w9, #3
    b.ne 8f
    GP w26, powered
    cmp w0, #1
    b.eq sh_chain
    ; one slot and the hand change places
    add x24, x24, x22, lsl #5
    add x24, x24, #BE_ITEMS
    mov x0, x21
    bl _item_empty
    mov w20, w0                     ; bit 0 the hand is empty, bit 1 the slot
    mov x0, x24
    bl _item_empty
    orr w20, w20, w0, lsl #1
    tbz w20, #1, 1f
    cbz w27, 1f
    tbnz w20, #0, 2f
    mov x0, x24                     ; creative mode keeps what it puts down
    mov x1, x21
    bl _item_copy
    b 2f
1:  mov x0, x21
    mov x1, x24
    bl _item_swap
2:  bl sh_inv
    sub x24, x24, x22, lsl #5
    sub x0, x24, #BE_ITEMS
    bl bu_quiet
    mov x0, x21
    bl bu_felt
    cbz w0, 3f
    GEV0 x23, item_interact_finish, w26
3:  cmp w20, #3
    b.eq 8f                         ; nothing here, nothing there: the click goes on
    mov w0, #BS_SWAP
    cbz w20, 4f
    mov w0, #BS_PLACE
    tbz w20, #0, 4f
    mov w0, #BS_TAKE
4:  bl bu_sndp
7:  mov w0, #2
    LEAVE
8:  mov w0, #0
    LEAVE
; with power the shelves that hang together change places with the hotbar, its right end first
sh_chain:
    mov x0, x23
    add x1, sp, #SH_OUT
    bl _blk_shelves
    mov w20, w0
    mov w24, #0                     ; which one
    mov w22, #0                     ; 1 when there was anything
1:  cmp w24, w20
    b.hs 6f
    add x9, sp, #SH_OUT
    ldr x21, [x9, w24, uxtw #3]
    UNP x21
    mov x0, x19
    bl _lvl_be
    cbz x0, 5f
    mov x26, x0
    ldr w9, [x26, #BE_NITEMS]
    cmp w9, #3
    b.ne 5f
    sub w9, w20, w24
    mov w10, #9
    mov w11, #3
    msub w27, w9, w11, w10          ; the hotbar slot of its first
    mov w9, #0
2:  add w10, w27, w9
    cmp w10, #9
    b.hs 3f                         ; more shelves than the hotbar has slots
    add x0, x25, x10, lsl #5
    add x1, x26, x9, lsl #5
    add x1, x1, #BE_ITEMS
    ldr w10, [x0, #SK_COUNT]
    ldr w11, [x1, #SK_COUNT]
    cmp w10, #0
    ccmp w11, #0, #0, le
    csinc w22, w22, wzr, le
    ldp q0, q1, [x0]
    ldp q2, q3, [x1]
    stp q2, q3, [x0]
    stp q0, q1, [x1]
3:  add w9, w9, #1
    cmp w9, #3
    b.lo 2b
    mov x0, x26
    bl bu_quiet
    GET x21
    mov w9, w0
    GEV0 x21, entity_interact, w9
5:  add w24, w24, #1
    b 1b
6:  bl sh_inv
    mov w0, #3
    cbz w22, 9f
    mov w0, #BS_MULTI
    bl bu_sndp
    mov w0, #2
9:  LEAVE
sh_inv:                             ; x25: the inventory is another one
    ldr w9, [x25, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x25, #IV_CHANGED]
    ret

; ================================================================ conduits (C tick_conduit_server)
; Registers: x19 LVL*, x20 BE*, x23 P, x28 _bx
.set CD_BOX, 0                      ; f64[6]
.set CD_NV, 48                      ; the saved Target, then its uuid
.set CD_UUID, 96                    ; u64[2]
.set CD_EN, 112                     ; EN* found
.set CD_EI, 120                     ; EI
.set CD_OUT, 144
FN _bu_conduit
    ldr x9, [x0, #BE_LEVEL]
    cbz x9, 1f
    ldr w10, [x9, #LVL_AUTH]
    cbz w10, 1f                     ; the server's
    ldr w10, [x0, #CO_ACTIVE]
    cbnz w10, 2f
    ldr x9, [x9, #LVL_TIME]
    mov x10, #CO_RATE
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cbz x11, 2f
1:  ret
2:  ENTER
    mov x20, x0
    ADR x28, _bx
    ldr x19, [x20, #BE_LEVEL]
    str x19, [x28, #BX_LVL]
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    asr w1, w9, #4
    asr w2, w11, #4
    bl _sculk_ticking
    cbz w0, 9f
    ldr w0, [x20, #BE_POS]
    ldr w1, [x20, #BE_POS+8]
    bl _bd_in
    cbz w0, 9f
    ldr x21, [x19, #LVL_TIME]
    mov x10, #CO_RATE
    sdiv x11, x21, x10
    msub x11, x11, x10, x21
    cbnz x11, 5f
    bl co_shape
    mov w22, w0                     ; frame blocks, 0 it does not work
    cmp w22, #0
    cset w24, ne
    ldr w9, [x20, #CO_ACTIVE]
    cmp w9, w24
    b.eq 3f
    str w24, [x20, #CO_ACTIVE]
    mov w0, #BS_COFF
    cmp w24, #0
    mov w9, #BS_CON
    csel w0, w9, w0, ne
    bl bu_sndp
3:  cbz w22, 5f
    bl co_power
    bl co_attack
5:  ldr w9, [x20, #CO_ACTIVE]
    cbz w9, 9f
    ; ConduitBlockEntity.serverTick: the short sound is drawn first, but heard after the other
    mov w24, #0
    ldr x9, [x20, #CO_NEXT]
    cmp x21, x9
    b.le 6f
    mov w24, #1
    add x0, x19, #LVL_RNG
    mov w1, #40
    bl _lr_bound
    add x9, x21, w0, uxtw
    add x9, x9, #60
    str x9, [x20, #CO_NEXT]
6:  mov x10, #80
    sdiv x11, x21, x10
    msub x11, x11, x10, x21
    cbnz x11, 7f
    mov w0, #BS_CAMB
    bl bu_sndp
7:  cbz w24, 9f
    mov w0, #BS_CSHORT
    bl bu_sndp
9:  LEAVE
; co_shape(x23 P) -> w0 blocks of its frame when it works, else 0: Conduit.update_shape
co_shape:
    PRO
    mov w20, #-1
1:  mov w21, #-1
2:  mov w22, #-1
3:  bl co_at                        ; water all round and in it
    FLU w9, w0
    and w9, w9, #0xff
    cmp w9, #1
    b.ne Lret0
    add w22, w22, #1
    cmp w22, #1
    b.le 3b
    add w21, w21, #1
    cmp w21, #1
    b.le 2b
    add w20, w20, #1
    cmp w20, #1
    b.le 1b
    mov w24, #0
    mov w20, #-2
4:  mov w21, #-2
5:  mov w22, #-2
6:  ; three rings of 5 by 5: one of the three is 0 and another of them 2 away
    cmp w20, #0
    cneg w9, w20, lt
    cmp w21, #0
    cneg w10, w21, lt
    cmp w22, #0
    cneg w11, w22, lt
    cmp w9, w10
    csel w12, w9, w10, gt
    cmp w12, w11
    csel w12, w12, w11, gt
    cmp w12, #2
    b.ne 7f                         ; none is 2 away
    mul w13, w9, w10
    mul w13, w13, w11
    cbnz w13, 7f                    ; none is 0
    bl co_at
    BLKOF w1, w0
    ADR x9, bu
    ldr w0, [x9, #U_FRAMES]
    bl _tag_has
    add w24, w24, w0
7:  add w22, w22, #1
    cmp w22, #2
    b.le 6b
    add w21, w21, #1
    cmp w21, #2
    b.le 5b
    add w20, w20, #1
    cmp w20, #2
    b.le 4b
    mov w0, w24
    cmp w0, #CO_FRAME
    b.lo Lret0
    b Lret
co_at:                              ; the state w20, w21, w22 away from x23
    UNP x23
    add w1, w1, w20
    add w2, w2, w21
    add w3, w3, w22
    ldr x0, [x28, #BX_LVL]
    b _lvl_get
; co_far(d0-d2 a place, x23 P) -> x0 the square of the blocks between (BlockPos.closerThan). Leaf
co_far:
    UNP x23
    fcvtms x9, d0
    fcvtms x10, d1
    fcvtms x11, d2
    sub x9, x9, w1, sxtw
    sub x10, x10, w2, sxtw
    sub x11, x11, w3, sxtw
    mul x0, x9, x9
    madd x0, x10, x10, x0
    madd x0, x11, x11, x0
    ret
; co_rain(x19 LVL*, d0-d2 feet, d3 y of the top) -> w0 1: Entity.isInRain: at the feet or at the top
co_rain:
    ENTER
    fmov d8, d0
    fmov d9, d2
    fmov d10, d3
    mov x0, x19
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl _wx_rain_at
    cbnz w0, 1f
    mov x0, x19
    fcvtms w1, d8
    fcvtms w2, d10
    fcvtms w3, d9
    bl _wx_rain_at
1:  LEAVE
; co_power(w22 frame blocks): applyEffects. In the frame of _bu_conduit
co_power:
    ENTER EI_SIZE
    ADR x24, _ent_g
    ldr x9, [x24, #G_PLEVEL]
    cmp x9, x19
    b.ne 9f
    ldr w9, [x24, #G_PFLAGS]
    tst w9, #EPF_SPECTATOR
    b.ne 9f
    ldp x25, x26, [x24, #G_PLAYER]
    cbz x25, 9f
    cbz x26, 9f
    ldr s0, [x26, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    ldp d0, d1, [x25, #PL_POS]
    ldr d2, [x25, #PL_POS+16]
    bl co_far
    mov w9, #7
    udiv w9, w22, w9
    lsl w9, w9, #4                  ; how far it reaches
    umull x9, w9, w9
    cmp x0, x9
    b.ge 9f
    ldr w9, [x25, #PL_FLAGS]
    tst w9, #PF_INWATER
    b.ne 1f
    ldp d0, d1, [x25, #PL_POS]
    ldr d2, [x25, #PL_POS+16]
    PLHEIGHT s3, x25
    fcvt d3, s3
    fadd d3, d1, d3
    bl co_rain
    cbz w0, 9f
1:  ADR x9, bu
    ldr w9, [x9, #U_POWER]
    stp w9, wzr, [sp]
    mov w9, #CO_POWER
    mov w10, #7                     ; ambient, with particles and an icon
    stp w9, w10, [sp, #EI_DUR]
    mov x0, x26
    mov x1, sp
    bl _vit_effect_add
9:  LEAVE
; co_attack(w22 frame blocks): updateAndAttackTarget. The target is what "Target" of the saved data says
co_attack:
    ENTER CD_OUT+8*CO_NEAR
    mov x24, #0                     ; EN* the target now
    str xzr, [sp, #CD_EN]
    add x0, sp, #CD_NV
    mov x1, x20
    CSTR x2, "Target"
    bl _bg_rawget
    mov w25, #0                     ; 1 when one is saved
    cmp w0, #TAG_INTS
    b.ne 1f
    ldr w9, [sp, #CD_NV+NV_COUNT]
    cmp w9, #4
    b.ne 1f
    mov w25, #1
    ldr x9, [sp, #CD_NV+NV_PTR]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    stp x10, x11, [sp, #CD_UUID]
1:  cmp w22, #CO_HUNT
    b.lo 5f
    cbz w25, 2f
    ; the one it has: until it is dead or 8 blocks away. One that is not here is none, and another is chosen next time
    mov x0, x19
    ADR x1, co_whose
    add x2, sp, #CD_UUID
    bl _ent_each
    ldr x24, [sp, #CD_EN]
    cbz x24, 5f
    ldr w9, [x24, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    csel x24, x24, xzr, ne
    b.eq 5f
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    bl co_far
    cmp x0, #64
    csel x24, x24, xzr, lt
    b 5f
2:  ; selectNewTarget: one of the enemies in water or rain within 8 blocks
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #8.0
    fmov d7, #9.0
    fadd d3, d0, d7
    fadd d4, d1, d7
    fadd d5, d2, d7
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    stp d0, d1, [sp, #CD_BOX]
    stp d2, d3, [sp, #CD_BOX+16]
    stp d4, d5, [sp, #CD_BOX+32]
    mov x0, x19
    add x1, sp, #CD_BOX
    add x2, sp, #CD_OUT
    mov w3, #CO_NEAR
    bl _ent_in_box
    mov w21, w0
    mov w26, #0                     ; how many of them stay
    mov w27, #0
3:  cmp w27, w21
    b.hs 4f
    add x9, sp, #CD_OUT
    ldr x24, [x9, w27, uxtw #3]
    add w27, w27, #1
    ldp w9, w10, [x24, #EN_TYPE]
    tst w10, #EF2_REMOVED
    b.ne 3b
    cmp w9, #256
    b.hs 3b
    ADR x11, bu_enemy
    ldrb w9, [x11, w9, uxtw]
    cbz w9, 3b
    tst w10, #EF2_INWATER
    b.ne 31f
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    ldr s3, [x24, #EN_HEIGHT]
    fcvt d3, s3
    fadd d3, d1, d3
    bl co_rain
    cbz w0, 3b
31: add x9, sp, #CD_OUT
    str x24, [x9, w26, uxtw #3]
    add w26, w26, #1
    b 3b
4:  mov x24, #0
    cbz w26, 5f
    add x0, x19, #LVL_RNG
    mov w1, w26
    bl _lr_bound
    add x9, sp, #CD_OUT
    ldr x24, [x9, w0, uxtw #3]
5:  ; another one than before is saved, for whoever draws it
    cbz x24, 6f
    ldp x9, x10, [x24, #EN_UUID]
    cbz w25, 7f
    ldp x11, x12, [sp, #CD_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 8f
    b 7f
6:  cbz w25, 9f
7:  mov x0, x20
    ADR x1, bu_target
    ADR x2, co_save
    mov x3, x24
    bl _bg_rawput
    mov x0, x20
    bl _lvl_be_changed
    cbz x24, 9f
8:  ldp d8, d9, [x24, #EN_POS]
    ldr d10, [x24, #EN_POS+16]
    mov x0, x24
    ADR x9, bu
    ldr w1, [x9, #U_MAGIC]
    fmov s0, #4.0
    mov x2, #0
    bl _ent_hurt
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w0, #BS_CATT
    bl bu_snd
9:  LEAVE
; co_whose(EN*, x1 {u64[2] uuid, EN *found}): one step of _ent_each
co_whose:
    ldp x9, x10, [x0, #EN_UUID]
    ldp x11, x12, [x1]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    str x0, [x1, #16]
1:  ret
; co_save(NW*, x1 EN* or 0): writer for _bg_rawput
co_save:
    cbz x1, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x1, #EN_UUID]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    ADR x1, bu_target
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
1:  ret

; ================================================================ containers with a lock (L refuse_locked_container)
.set LK_BE, 0                       ; BE*[2] both halves of a chest, the right one first
.set LK_ARG, 16                     ; cstr
.set LK_TEXT, 32
FN _bu_locked
    ENTER LK_TEXT+LINE
    mov x20, x0
    ldr x19, [x20, #BE_LEVEL]
    cbz x19, 8f
    bl _gm_spectator
    cbnz w0, 8f
    mov x1, sp
    stp x20, xzr, [sp]
    ldr w9, [x20, #BE_KIND]
    cmp w9, #BOX_KIND
    b.ne 1f
    mov x0, x20
    bl _be_halves
    cmp w0, #2
    b.eq 1f
    stp x20, xzr, [sp]
1:  ldr x0, [sp]
    bl lk_shut
    cbnz w0, 2f
    ldr x0, [sp, #8]
    cbz x0, 8f
    bl lk_shut
    cbz w0, 8f
2:  ldr w0, [x20, #BE_STATE]
    bl lk_title
    cbz x0, 8f                      ; not one of those that can be locked
    ; the name: its own, of a double chest that of the first half that has one
    ldp x9, x10, [sp]
    ldr x11, [x9, #BE_NAME]
    cbnz x11, 4f
    cbz x10, 3f
    ldr x11, [x10, #BE_NAME]
    cbnz x11, 4f
    CSTR x0, "container.chestDouble"
3:  bl bu_say
    mov x11, x0
4:  str x11, [sp, #LK_ARG]
    CSTR x0, "container.isLocked"
    add x1, sp, #LK_ARG
    mov w2, #1
    bl bu_tell
    ldp x9, x10, [sp]
    ldp w1, w2, [x9, #BE_POS]
    ldr w3, [x9, #BE_POS+8]
    cmp x10, #0
    csel x10, x10, x9, ne
    ldr w4, [x10, #BE_POS]
    ldr w5, [x10, #BE_POS+8]
    add w1, w1, w4
    add w3, w3, w5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fmul d0, d0, d3
    fmul d2, d2, d3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov w0, #BS_LOCKED
    bl bu_snd
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; lk_shut(x0 BE*) -> w0 1 when its lock does not take the main hand. LockCode.canUnlock
lk_shut:
    ENTER NV_SIZE*2
    ldr x10, [x0, #BE_RAW]          ; what it was loaded from. _bg_rawget reads only entities without a kind
    cbz x10, 8f
    ldr w9, [x10], #8
    add x11, x10, x9
    stp x10, x11, [sp, #NV_SIZE+NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [sp, #NV_SIZE+NV_TYPE]
    stp wzr, wzr, [sp, #NV_SIZE+NV_ELEM]
    str xzr, [sp, #NV_SIZE+NV_KEY]
    mov x0, sp
    add x1, sp, #NV_SIZE
    CSTR x2, "lock"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    ldr x9, [sp, #NV_PTR]
    ldrb w9, [x9]
    cbz w9, 8f                      ; asks for nothing: the empty hand fits too
    mov x0, sp
    mov x1, #H_PLAYER_HI
    lsl x1, x1, #32
    bl _pred_hand
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
; lk_title(w0 state) -> x0 the key of what the block is called, 0 for what has no lock
lk_title:
    ENTER
    mov w21, w0
    ADR x28, _bx
    BLKOF w9, w21
    ldr x10, [x28, #BX_BK]
    add x10, x10, x9, lsl #6
    ldr w0, [x10, #BK_NAME]
    bl _pack_str
    add x19, x0, #10                ; without "minecraft:"
    ADR x20, bu_titles
1:  ldrb w9, [x20]
    cbz w9, 3f
    mov x0, x20
    mov x1, x19
    bl _strcmp
    mov w22, w0
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    cbz w22, 2f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
2:  mov x0, x20
    LEAVE
3:  CSTR x0, "container.chest"
    BTAG w21, copper_chests, 4f
    CSTR x0, "container.shulkerBox"
    BTAG w21, shulker_boxes, 5f
    mov x0, #0
    LEAVE
4:  CSTR x0, "container.chest"
    LEAVE
5:  CSTR x0, "container.shulkerBox"
    LEAVE

; bu_say(x0 key) -> x0 its text, or the key
bu_say:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lang_get
    ldr x9, [sp, #16]
    cmp x0, #0
    csel x0, x0, x9, ne
    ldp x29, x30, [sp], #32
    ret
; bu_tell(x0 key, x1 cstr args[], w2 how many): the line above the hotbar
bu_tell:
    ENTER LINE
    mov x19, x1
    mov w20, w2
    bl bu_say
    mov x2, x0
    mov x0, sp
    mov x1, #LINE
    mov x3, x19
    mov w4, w20
    bl _gui_fmt
    mov x0, sp
    bl _bg_action                   ; blkgame.s: to whoever clicked
    LEAVE

; ================================================================ a compass on a lodestone (M)
; ld_name(x0 LVL*) -> x0 the dimension's id, 0 for one that is none of the three
ld_name:
    ldr w9, [x0, #LVL_DIM]
    mov x0, #0
    cmp w9, #2
    b.hi 1f
    CSTR x0, "minecraft:overworld"
    CSTR x10, "minecraft:the_nether"
    CSTR x11, "minecraft:the_end"
    cmp w9, #1
    csel x0, x10, x0, eq
    csel x0, x11, x0, hi
1:  ret
.section __TEXT,__cstring,cstring_literals
ld_key: .asciz "minecraft:lodestone_tracker"
.text
.p2align 2
.set LO_SK, 0
.set LO_CTX, 32                     ; {cstr dimension, i32[3] block}
FN _bu_lodestone
    BXENTER 64
    mov x19, x0
    mov x21, x2
    mov x24, x3
    mov x25, x4
    mov w27, w5
    mov x20, x1
    ldp w9, w10, [x21, #SK_ITEM]
    ADR x11, bu
    ldr w11, [x11, #U_COMPASS]
    cmp w9, w11
    ccmp w10, #0, #4, eq
    b.le 8f
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    PK x23, w9, w10, w11
    GET x23
    BLKOF w9, w0
    ADR x10, bu
    ldr w10, [x10, #U_LODE]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 7f                      ; the server does it
    mov x0, x19
    bl ld_name
    cbz x0, 8f
    str x0, [sp, #LO_CTX]
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    stp w9, w10, [sp, #LO_CTX+8]
    str w11, [sp, #LO_CTX+16]
    mov w0, #BS_LODE
    bl bu_sndp
    ldr w9, [x21, #SK_COUNT]
    cmp w9, #1
    b.ne 1f
    cbnz w27, 1f
    mov x0, x21                     ; the only one, in place
    bl ld_mark
    b 6f
1:  stp xzr, xzr, [sp, #LO_SK]
    stp xzr, xzr, [sp, #LO_SK+16]
    add x0, sp, #LO_SK
    mov x1, x21
    bl _item_copy
    mov w9, #1
    str w9, [sp, #LO_SK+SK_COUNT]
    add x0, sp, #LO_SK
    bl ld_mark
    mov x0, x21
    mov w1, #1
    mov w2, w27
    bl _item_consume
    mov x0, x25
    add x1, sp, #LO_SK
    bl _inv_add
    add x0, sp, #LO_SK
    bl _item_empty
    cbnz w0, 2f
    mov x0, x19
    add x1, sp, #LO_SK
    mov x2, x24
    mov w3, #0
    bl _item_throw
2:  add x0, sp, #LO_SK
    bl _item_clear
6:  bl sh_inv
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; ld_mark(x0 SK*): the component, from LO_CTX of the caller's frame
ld_mark:
    add x3, sp, #LO_CTX
    ADR x2, ld_write
    ADR x1, ld_key
    b _bg_compedit
ld_write:                           ; (NW*, {cstr, i32[3]}*)
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x1, ld_key
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "target"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "dimension"
    ldr x2, [x20]
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "pos"
    add x2, x20, #8
    mov w3, #3
    bl _nbtw_ints
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "tracked"
    mov w2, #1
    bl _nbtw_byte
    mov x0, x19
    bl _nbtw_end
    LEAVE
ld_empty:                           ; (NW*, -): one that has lost it
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x1, ld_key
    bl _nbtw_begin
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _nbtw_end

FN _bu_compasses
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLEVEL]
    cmp x10, x0
    b.ne 1f
    ldr x10, [x9, #G_INV]
    cbz x10, 1f
    ADR x9, bu
    ldr w11, [x9, #U_COMPASS]
    cbz w11, 1f
    mov w12, #IV_N
2:  ldr w13, [x10, #SK_ITEM]        ; all 41 slots every tick: one load for most
    cmp w13, w11
    b.eq 3f
4:  add x10, x10, #SK_SIZE
    subs w12, w12, #1
    b.ne 2b
1:  ret
3:  ldr x13, [x10, #SK_COMP]
    cbz x13, 4b
    ldr w13, [x10, #SK_COUNT]
    cmp w13, #0
    b.le 4b
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x10, [sp, #16]
    str x12, [sp, #32]
    mov x1, x10
    bl ld_check
    ldp x0, x10, [sp, #16]
    ldr x12, [sp, #32]
    ldp x29, x30, [sp], #48
    ADR x9, bu
    ldr w11, [x9, #U_COMPASS]
    b 4b
; ld_check(LVL*, x1 SK*): LodestoneTracker.tick
ld_check:
    ENTER NV_SIZE*3
    mov x19, x0
    mov x21, x1
    mov x0, x21
    ADR x1, ld_key
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "tracked"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cbz w0, 9f
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "target"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "dimension"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 9f
    mov x0, x19
    bl ld_name
    cbz x0, 9f
    mov x1, x0
    add x0, sp, #2*NV_SIZE
    bl _nbtr_is
    cbz w0, 9f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 9f
    ldr w9, [sp, #2*NV_SIZE+NV_COUNT]
    cmp w9, #3
    b.ne 9f
    ldr x9, [sp, #2*NV_SIZE+NV_PTR]
    ldp w22, w23, [x9]
    ldr w24, [x9, #8]
    rev w22, w22
    rev w23, w23
    rev w24, w24
    ; Level.isInWorldBounds
    MOV32 w9, 30000000
    add w10, w22, w9
    add w11, w24, w9
    lsl w9, w9, #1
    cmp w10, w9
    b.hs 8f
    cmp w11, w9
    b.hs 8f
    ldp w10, w11, [x19, #LVL_DMINY]
    sub w10, w23, w10
    cmp w10, w11
    b.hs 8f
    mov x0, x19
    mov w1, w22
    mov w2, w24
    bl _lvl_loaded
    cbz w0, 9f                      ; not here: it waits
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    ADR x28, _bx
    BLKOF w9, w0
    ADR x10, bu
    ldr w10, [x10, #U_LODE]
    cmp w9, w10
    b.ne 8f
    b 9f
8:  mov x0, x21
    ADR x1, ld_key
    ADR x2, ld_empty
    mov x3, #0
    bl _bg_compedit
9:  LEAVE

; ================================================================ the debug stick (D)
; Registers: x19 LVL*, x21 SK*, x23 P, w26 the state, x24 its BK*, x25 its first PR*, w27 1 = the other way round
.section __TEXT,__cstring,cstring_literals
st_key: .asciz "minecraft:debug_stick_state"
.text
.p2align 2
; st_held(x0 SK*) -> w0 1 when it is one. Leaf
st_held:
    ldp w9, w10, [x0, #SK_ITEM]
    ADR x11, bu
    ldr w11, [x11, #U_STICK]
    cmp w10, #0
    ccmp w9, w11, #0, gt
    cset w0, eq
    ret
; st_main() -> x0 SK* of the main hand, 0 without an inventory. Leaf
st_main:
    ADR x9, _ent_g
    ldr x0, [x9, #G_INV]
    cbz x0, 1f
    ldr w9, [x0, #IV_SELECTED]
    add x0, x0, x9, lsl #5
1:  ret
FN _bu_keeps
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl st_main
    cbz x0, 1f
    bl st_held
1:  ldp x29, x30, [sp], #16
    ret

FN _bu_stick_use
    BXENTER
    mov x19, x0
    mov x21, x2
    mov w22, w3
    mov w27, w4
    ldp w9, w10, [x1, #HT_X]
    ldr w11, [x1, #HT_Z]
    PK x23, w9, w10, w11
    mov x0, x21
    bl st_held
    cbz w0, 9f
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 1f                      ; the server does it
    cbz w22, 1f
    mov w0, #1
    bl st_act
1:  mov w0, #1
9:  LEAVE

FN _bu_stick_hit
    BXENTER
    mov x19, x0
    PK x23, w1, w2, w3
    bl st_main
    cbz x0, 9f
    mov x21, x0
    bl st_held
    cbz w0, 9f
    ADR x9, _ent_g                  ; Player.canUseGameMasterBlocks: creative mode and an operator
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 8f
    ldr w10, [x9, #PL_MODE]
    cmp w10, #GM_CREATIVE
    b.ne 8f
    ADR x10, _save_ws
    ldr w10, [x10, #WS_COMMANDS]
    cbz w10, 8f
    ldr w10, [x19, #LVL_AUTH]
    cbz w10, 8f
    ldr w10, [x9, #PL_FLAGS]
    tst w10, #PF_SNEAK
    cset w27, ne
    mov w0, #0
    bl st_act
8:  mov w0, #1
9:  LEAVE

; st_act(w0 1 = the next value, 0 = the next property): handleInteraction
.set ST_ARGS, 0                     ; cstr[2]
.set ST_NV, 16                      ; the component, then the property it has for this block
.set ST_CHOSEN, ST_NV+2*NV_SIZE     ; that name
.set ST_FRAME, ST_CHOSEN+64
st_act:
    ENTER ST_FRAME
    mov w20, w0
    GET x23
    mov w26, w0
    BLKOF w9, w26
    ldr x24, [x28, #BX_BK]
    ubfiz x9, x9, #6, #32
    add x24, x24, x9
    ldr w0, [x24, #BK_NAME]
    bl _pack_str
    mov x22, x0
    ldrh w9, [x24, #BK_NPROPS]
    cbnz w9, 1f
    str x22, [sp, #ST_ARGS]
    CSTR x0, "item.minecraft.debug_stick.empty"
    mov x1, sp
    mov w2, #1
    bl bu_tell
    LEAVE
1:  ; the property chosen for this block, -1 none. The list of a block is sorted by name
    mov x0, x21
    ADR x1, st_key
    add x2, sp, #ST_NV
    bl _item_comp_get
    mov w28, #-1
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #ST_NV+NV_SIZE
    add x1, sp, #ST_NV
    mov x2, x22
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f
    mov w28, #0
2:  mov w0, w28
    bl st_prop
    mov x1, x0
    add x0, sp, #ST_NV+NV_SIZE
    bl _nbtr_is
    cbnz w0, 3f
    add w28, w28, #1
    ldrh w9, [x24, #BK_NPROPS]
    cmp w28, w9
    b.lo 2b
    mov w28, #-1
3:  cbz w20, 5f
    ; its next value
    cmp w28, #0
    csel w28, w28, wzr, ge
    mov w0, w28
    bl st_prop
    str x0, [sp, #ST_ARGS]
    ldrh w9, [x25, #PR_NVALS]
    cbz w9, 9f
    ldrh w10, [x25, #PR_STRIDE]
    ldr w11, [x24, #BK_FIRST]
    sub w11, w26, w11
    udiv w11, w11, w10
    udiv w12, w11, w9
    msub w11, w12, w9, w11          ; the value it has
    mov w0, w11
    mov w1, w9
    bl st_step
    sub w12, w0, w11
    madd w4, w12, w10, w26
    ldr w9, [x25, #PR_VAL0]
    add w0, w0, w9
    str w4, [sp, #ST_NV]
    ADR x9, bu
    ldr x9, [x9, #U_PVALS]
    ldr w0, [x9, w0, uxtw #2]
    bl _pack_str
    str x0, [sp, #ST_ARGS+8]
    UNP x23
    mov x0, x19
    ldr w4, [sp, #ST_NV]
    mov w5, #UPD_CLIENTS|UPD_KNOWNSHAPE
    bl _lvl_set
    CSTR x0, "item.minecraft.debug_stick.update"
    b 8f
5:  ; the next property
    mov w0, w28
    ldrh w1, [x24, #BK_NPROPS]
    bl st_step
    bl st_prop
    str x0, [sp, #ST_ARGS]
    mov x1, x0
    mov w0, w26
    bl _st_get_str
    CSTR x9, ""
    cmp x0, #0
    csel x0, x0, x9, ne
    str x0, [sp, #ST_ARGS+8]
    ; and the stick keeps it: the other blocks' entries stay
    ldr x9, [sp, #ST_ARGS]
    stp x22, x9, [sp, #ST_CHOSEN]
    str x21, [sp, #ST_CHOSEN+16]
    mov x0, x21
    ADR x1, st_key
    ADR x2, st_write
    add x3, sp, #ST_CHOSEN
    bl _bg_compedit
    CSTR x0, "item.minecraft.debug_stick.select"
8:  mov x1, sp
    mov w2, #2
    bl bu_tell
9:  LEAVE
; st_step(w0 which or -1 none, w1 of how many, w27 backwards) -> w0: D relative_index. Leaf, x16
st_step:
    cbnz w27, 1f
    add w0, w0, #1
    cmp w0, w1
    csel w0, w0, wzr, lt
    ret
1:  cmp w0, #0
    csel w0, w0, w1, gt
    sub w0, w0, #1
    ret
; st_prop(w0 i, x24 BK*) -> x0 the name of that property, x25 its PR*
st_prop:
    ldr w9, [x24, #BK_PROP0]
    add w9, w9, w0
    ADR x25, bu
    ldr x25, [x25, #U_PROPS]
    add x25, x25, w9, uxtw #4
    ldr w0, [x25, #PR_NAME]
    b _pack_str
; st_write(NW*, x1 {cstr block, cstr property, SK*}): writer for _bg_compedit
st_write:
    ENTER NV_SIZE*2+NI_SIZE
    mov x19, x0
    mov x20, x1
    ADR x1, st_key
    bl _nbtw_begin
    ldr x0, [x20, #16]
    ADR x1, st_key
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    ldr x0, [x20]
    bl _strlen
    mov x21, x0
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 3f
    ldr w9, [sp, #NV_SIZE+NV_KEYLEN]
    cmp w9, w21
    b.ne 2f
    ldr x0, [sp, #NV_SIZE+NV_KEY]
    ldr x1, [x20]
    mov x2, x21
    bl _memcmp
    cbz w0, 1b
2:  mov x0, x19
    add x1, sp, #NV_SIZE
    bl _save_entry
    b 1b
3:  mov x0, x19
    ldp x1, x2, [x20]
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    LEAVE
EXITS
