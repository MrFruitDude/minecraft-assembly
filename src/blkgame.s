; The running game around the block modules: clicks and what they do to the player, the functions blockplace.s,
; blocktick.s, fluidtick.s and redstone.s ask of the rest of the game (_blk_fx), plates and detectors every tick,
; dispensers, beds, and the blocks that hold an item only as saved data (jukebox, lectern, bookshelf, pot).
; Main thread only, one local player (_ent_set_player says who). docs/PARITY-blocks.md says who calls what.
; Ported from reference/horizon/crates; every function names its source.
;   g = horizon-client/src/game    hw = horizon-world/src    hc = horizon-client/src
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.include "sculkweak.inc"
.include "stats.inc"
.include "advance.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.set STAND_DEFS_ONLY, 1
.include "../stand.s"

; ---------------------------------------------------------------- layouts of other modules
.set TAG_INT, 3                     ; nbt.s
.set TAG_DOUBLE, 6
.set TAG_INTS, 11
.set TAG_BYTE, 1
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set LC_LEVEL, 0                    ; loot.s
.set LC_POS, 8
.set LC_STATE, 44
.set LC_TOOL, 48
.set LC_LUCK, 56
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set XK_BED, 3                      ; explode.s
.set XK_ANCHOR, 4
.set IT_COMPOST, 56                 ; u8 percent, tools/pack/build.py

; ---------------------------------------------------------------- state
.set VIEWS, 18                      ; blocks somebody looks into: the two halves of a chest for the host and eight guests
.set BG_SEQS, 0                     ; SQ* loot sequences of the world, 0 = the level's random
.set BG_DET, 8                      ; P* daylight detectors in loaded chunks
.set BG_NDET, 16                    ; u32
.set BG_CDET, 20                    ; u32 room
.set BG_JUK, 24                     ; {P, i64 game time its song ends}* jukeboxes that play
.set BG_NJUK, 32
.set BG_CJUK, 36
.set BG_TOUCH, 40                   ; u8* by block: bit 0 _blk_inside has something to do there, 1 nobody wakes up in it, 2 _bg_step
.set BG_BRUSH, BG_TOUCH+8           ; u64 hand + 1 that brushes, 0 none
.set BG_BRUSHN, BG_BRUSH+8          ; i32 ticks of the brush in use
.set BG_NT, BG_BRUSHN+4             ; u32 entity types
.set BG_TYPES, BG_NT+4              ; u8* by entity type: ET_ bits
.set BG_READY, BG_TYPES+8           ; u32 1 = the tables are filled
.set BG_SPILL, BG_READY+8           ; the SPILL hook that was there before ours
.set BG_DISP, BG_SPILL+8            ; P of the dispenser at work
.set BG_SUSGRAVEL, BG_DISP+8         ; u32 block suspicious_gravel
.set BG_SAND, BG_SUSGRAVEL+4        ; u32 default states of sand and gravel
.set BG_GRAVEL, BG_SAND+4
.set BG_PORTAL, BG_GRAVEL+4         ; u32 state of end_portal
.set BG_ANALOG, BG_PORTAL+4         ; the ANALOG hook that was there before ours
.set BG_BED, BG_ANALOG+8             ; P of the pillow the player sleeps on
.set BG_BEDYAW, BG_BED+8            ; f32 where they looked before
.set BG_HURT, BG_BEDYAW+4           ; i32 VT_HURTTIME a tick ago
.set BG_RTIME, BG_HURT+4            ; i32 indices of game rules: advance_time, advance_weather,
.set BG_RWEATHER, BG_RTIME+4        ; players_sleeping_percentage
.set BG_RSLEEPERS, BG_RWEATHER+4
.set BG_VIEW, BG_RSLEEPERS+4+4      ; {P, u32 viewers, u32 0}[VIEWS]
.set BG_SIZE, BG_VIEW+16*VIEWS
.zerofill __DATA,__bss,bg,BG_SIZE,4
; The words of VT behind VT_SPAWN. Its fourth word: 1 a place of /spawnpoint (forced), SPAWN_BLOCK a bed or an anchor
.set VT_SPAWNYAW, 372               ; f32 where the player looked
.set VT_SPAWNPITCH, 376             ; f32
.set VT_SPAWNDIM, 380               ; i32 LVL_DIM
.set SPAWN_BLOCK, 3
.set BED_EYE, 0x3eb33333            ; 0.35: eyes 0.2 above the feet, and Camera.align_with_entity's 0.15
; what counts for a pressure plate or a button
.set TY_IGNORES, 1                  ; does not touch blocks: bats
.set TY_ARROW, 2
.set TY_CART, 4
.set TY_ITEM, 8
.set TY_REST, 16                    ; a monster that keeps people out of bed (Monster.class)
.set TY_NOICE, 32                   ; tag does_not_break_brittle_ice
.set TY_TURTLE, 64
.set TY_STAY, 128                  ; pistons and rising blocks leave it alone (Entity.getPistonPushReaction IGNORE_ENTITY)

; ---------------------------------------------------------------- names, looked up once by _bg_init
; NM pfx, sym, "text" adds one; \pfx\()_\sym is its place in the list
.macro NM pfx, sym, text
    .asciz "\text"
.set \pfx\()_\sym, ncnt
.set ncnt, ncnt+1
.endm
.section __TEXT,__const
Ln_items:
.set ncnt, 0
    NM IX, bucket, "minecraft:bucket"
    NM IX, water_bucket, "minecraft:water_bucket"
    NM IX, lava_bucket, "minecraft:lava_bucket"
    NM IX, powder_snow_bucket, "minecraft:powder_snow_bucket"
    NM IX, lily_pad, "minecraft:lily_pad"
    NM IX, frogspawn, "minecraft:frogspawn"
    NM IX, shield, "minecraft:shield"
    NM IX, shears, "minecraft:shears"
    NM IX, potion, "minecraft:potion"
    NM IX, glass_bottle, "minecraft:glass_bottle"
    NM IX, honey_bottle, "minecraft:honey_bottle"
    NM IX, honeycomb, "minecraft:honeycomb"
    NM IX, glow_ink_sac, "minecraft:glow_ink_sac"
    NM IX, ink_sac, "minecraft:ink_sac"
    NM IX, ender_eye, "minecraft:ender_eye"
    NM IX, brush, "minecraft:brush"
    NM IX, enchanted_book, "minecraft:enchanted_book"
    NM IX, shulker_box, "minecraft:shulker_box"
    NM IX, arrow, "minecraft:arrow"
    NM IX, tipped_arrow, "minecraft:tipped_arrow"
    NM IX, spectral_arrow, "minecraft:spectral_arrow"
    NM IX, egg, "minecraft:egg"
    NM IX, blue_egg, "minecraft:blue_egg"
    NM IX, brown_egg, "minecraft:brown_egg"
    NM IX, snowball, "minecraft:snowball"
    NM IX, ice_ball, "minecraft:ice_ball"
    NM IX, experience_bottle, "minecraft:experience_bottle"
    NM IX, splash_potion, "minecraft:splash_potion"
    NM IX, lingering_potion, "minecraft:lingering_potion"
    NM IX, firework_rocket, "minecraft:firework_rocket"
    NM IX, fire_charge, "minecraft:fire_charge"
    NM IX, wind_charge, "minecraft:wind_charge"
    NM IX, flint_and_steel, "minecraft:flint_and_steel"
    NM IX, bone_meal, "minecraft:bone_meal"
    NM IX, tnt, "minecraft:tnt"
    NM IX, glowstone, "minecraft:glowstone"
    NM IX, wither_skull, "minecraft:wither_skeleton_skull"
    NM IX, carved_pumpkin, "minecraft:carved_pumpkin"
    NM IX, armor_stand, "minecraft:armor_stand"
    NM IX, chest, "minecraft:chest"
    .byte 0
.set NIX, ncnt
Ln_sounds:
.set ncnt, 0
    NM SX, break, "minecraft:entity.item.break"
    NM SX, tnt, "minecraft:entity.tnt.primed"
    NM SX, setspawn, "minecraft:block.respawn_anchor.set_spawn"
    NM SX, deplete, "minecraft:block.respawn_anchor.deplete"
    NM SX, charge, "minecraft:block.respawn_anchor.charge"
    NM SX, strawbed, "minecraft:block.straw_bed.break_leave"
    NM SX, empty, "minecraft:item.bucket.empty"
    NM SX, empty_lava, "minecraft:item.bucket.empty_lava"
    NM SX, empty_snow, "minecraft:item.bucket.empty_powder_snow"
    NM SX, fill, "minecraft:item.bucket.fill"
    NM SX, fill_lava, "minecraft:item.bucket.fill_lava"
    NM SX, fill_snow, "minecraft:item.bucket.fill_powder_snow"
    NM SX, bottle_fill, "minecraft:item.bottle.fill"
    NM SX, bottle_empty, "minecraft:item.bottle.empty"
    NM SX, carve, "minecraft:block.pumpkin.carve"
    NM SX, wax, "minecraft:item.honeycomb.wax_on"
    NM SX, dye, "minecraft:item.dye.use"
    NM SX, glow, "minecraft:item.glow_ink_sac.use"
    NM SX, ink, "minecraft:item.ink_sac.use"
    NM SX, waxed, "minecraft:block.sign.waxed_interact_fail"
    NM SX, waxedhang, "minecraft:block.hanging_sign.waxed_interact_fail"
    NM SX, bookput, "minecraft:item.book.put"
    NM SX, shelfin, "minecraft:block.chiseled_bookshelf.insert"
    NM SX, shelfine, "minecraft:block.chiseled_bookshelf.insert.enchanted"
    NM SX, shelfout, "minecraft:block.chiseled_bookshelf.pickup"
    NM SX, shelfoute, "minecraft:block.chiseled_bookshelf.pickup.enchanted"
    NM SX, potin, "minecraft:block.decorated_pot.insert"
    NM SX, potfail, "minecraft:block.decorated_pot.insert_fail"
    NM SX, hiveshear, "minecraft:block.beehive.shear"
    NM SX, hivein, "minecraft:block.beehive.enter"
    NM SX, hiveout, "minecraft:block.beehive.exit"
    NM SX, hivework, "minecraft:block.beehive.work"
    NM SX, brushsand, "minecraft:item.brush.brushing.sand"
    NM SX, brushgravel, "minecraft:item.brush.brushing.gravel"
    NM SX, brushany, "minecraft:item.brush.brushing.generic"
    NM SX, launch, "minecraft:block.dispenser.launch"
    NM SX, rocket, "minecraft:entity.firework_rocket.shoot"
    NM SX, blaze, "minecraft:entity.blaze.shoot"
    NM SX, wind, "minecraft:entity.wind_charge.throw"
    NM SX, flint, "minecraft:item.flintandsteel.use"
    NM SX, charge2, "minecraft:item.firecharge.use"
    NM SX, stand, "minecraft:entity.armor_stand.place"
    NM SX, equip, "minecraft:item.armor.equip_generic"
    NM SX, horsesaddle, "minecraft:entity.horse.saddle"
    NM SX, horsearmor, "minecraft:entity.horse.armor"
    NM SX, harness, "minecraft:entity.happy_ghast.equip"
    NM SX, frogs, "minecraft:block.frogspawn.hatch"
    .byte 0
.set NSX, ncnt
Ln_ents:
.set ncnt, 0
    NM EX, bat, "minecraft:bat"
    NM EX, arrow, "minecraft:arrow"
    NM EX, spectral, "minecraft:spectral_arrow"
    NM EX, trident, "minecraft:trident"
    NM EX, item, "minecraft:item"
    NM EX, player, "minecraft:player"
    NM EX, turtle, "minecraft:turtle"
    NM EX, tadpole, "minecraft:tadpole"
    NM EX, sniffer, "minecraft:sniffer"
    NM EX, piglin, "minecraft:zombified_piglin"
    NM EX, egg, "minecraft:egg"
    NM EX, snowball, "minecraft:snowball"
    NM EX, ice_ball, "minecraft:ice_ball"
    NM EX, xpbottle, "minecraft:experience_bottle"
    NM EX, splash, "minecraft:splash_potion"
    NM EX, lingering, "minecraft:lingering_potion"
    NM EX, rocket, "minecraft:firework_rocket"
    NM EX, fireball, "minecraft:small_fireball"
    NM EX, wind, "minecraft:wind_charge"
    NM EX, tnt, "minecraft:tnt"
    NM EX, silverfish, "minecraft:silverfish"
    NM EX, stand, "minecraft:armor_stand"
    NM EX, bee, "minecraft:bee"
    NM EX, villager, "minecraft:villager"
    NM EX, horse, "minecraft:horse"
    NM EX, happy_ghast, "minecraft:happy_ghast"
    .byte 0
.set NEX, ncnt
Ln_betypes:
.set ncnt, 0
    NM BX2, daylight, "minecraft:daylight_detector"
    NM BX2, jukebox, "minecraft:jukebox"
    NM BX2, hive, "minecraft:beehive"
    NM BX2, camp, "minecraft:campfire"
    NM BX2, conduit, "minecraft:conduit"
    .byte 0
.set NBX, ncnt
Ln_dyes:                            ; by colour
    .irp c, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    .asciz "minecraft:\c\()_dye"
    .endr
    .byte 0
.zerofill __DATA,__bss,bg_dyes,4*16,3
.zerofill __DATA,__bss,bg_items,4*NIX,3
.zerofill __DATA,__bss,bg_snds,4*NSX,3
.zerofill __DATA,__bss,bg_ents,4*NEX,3
.zerofill __DATA,__bss,bg_bet,4*NBX,3
.zerofill __DATA,__bss,bg_recs,8,3  ; RC* the pack's recipes
.text
; calls a function that has a weak stand-in in this file
.macro GCALL f
    adrp x16, \f@GOTPAGE
    ldr x16, [x16, \f@GOTPAGEOFF]
    blr x16
.endm
.macro ITEM wd, n                   ; the id of a named item. Clobbers x16
    ADR x16, bg_items
    ldr \wd, [x16, #4*IX_\n]
.endm
.macro ENTT wd, n                   ; of an entity type
    ADR x16, bg_ents
    ldr \wd, [x16, #4*EX_\n]
.endm
.macro BGA xd
    ADR \xd, bg
.endm
.macro GOTO3 xp                     ; w1-w3 = the block at P \xp, x0 = the level
    UNP \xp
    mov x0, x19
.endm

; ================================================================ clicks
; The functions of this part share registers: x19 LVL*, x20 HT*, x21 the stack in the acting hand, w22 the hand,
; x24 PL*, x25 IV*, x26 VT*, w27 UCF_ flags of the click, x28 _bx.

; bg_player(x19 LVL*, w22 hand) -> x21, x24-x28 of the local player, x24 0 when nobody is in this level
bg_player:
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    ADR x9, _ent_g
    ldp x24, x26, [x9, #G_PLAYER]
    ldp x25, x10, [x9, #G_INV]
    cmp x10, x19
    csel x24, x24, xzr, eq
    cbz x24, 9f
    cbz x25, 8f
    cbz x26, 8f
    ldr w10, [x25, #IV_SELECTED]
    mov w11, #40
    cmp w22, #0
    csel w10, w10, w11, eq
    add x21, x25, x10, lsl #5
    mov w27, #0                     ; adventure mode may not build (g/interface/game_mode.rs may_build)
    ldr w9, [x24, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.hi 1f
    mov w27, #1<<UCF_BUILD
    b.ne 1f
    mov w27, #(1<<UCF_BUILD | 1<<UCF_CREATIVE | 1<<UCF_EAT)
    ADR x9, _save_ws                ; Player.canUseGameMasterBlocks: creative mode and an operator
    ldr w9, [x9, #WS_COMMANDS]
    cbz w9, 1f
    orr w27, w27, #1<<UCF_MASTER
1:  ldr w9, [x26, #VT_FOOD]
    cmp w9, #20
    b.ge 2f
    orr w27, w27, #1<<UCF_EAT
2:  ldr w9, [x24, #PL_FLAGS]
    tst w9, #PF_SNEAK
    b.eq 3f
    orr w27, w27, #1<<UCF_SNEAK
3:  cbz w22, 9f
    orr w27, w27, #1<<UCF_OFFHAND
9:  ret
8:  mov x24, #0
    ret

; bg_mayuse(x20 HT*): UCF_BUILD of w27 for the stack x21 on that block: survival and creative always, adventure by the
; stack's can_place_on, spectators never
bg_mayuse:
    ldr w9, [x24, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.hi 1f
    orr w27, w27, #1<<UCF_BUILD
    ret
1:  str x30, [sp, #-16]!
    mov x0, x21
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    bl _gm_can_use_on
    bfi w27, w0, #UCF_BUILD, #1
    ldr x30, [sp], #16
    ret

; bg_hand() -> w0 the item in the acting hand, 0 when it is empty
bg_hand:
    ldp w0, w9, [x21, #SK_ITEM]
    cmp w9, #0
    csel w0, w0, wzr, gt
    ret
; bg_snd(w0 SX_, d0-d2, s3 volume, s4 pitch): a sound in the level x19
bg_snd:
    ADR x9, bg_snds
    ldr w1, [x9, w0, uxtw #2]
    tbnz w1, #31, 1f
    mov x0, x19
    b _lvl_sound
1:  ret
; bg_sndb(w0 SX_, w1-w3 block): at its middle, volume and pitch 1
bg_sndb:
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    fmov s4, #1.0
    b bg_snd
; bg_sndp(w0 SX_): at the player's feet
bg_sndp:
    ldp d0, d1, [x24, #PL_POS]
    ldr d2, [x24, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    b bg_snd
; bg_say(x0 translation key): the line above the hotbar
bg_say:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lang_get
    ldr x9, [sp, #16]
    cmp x0, #0
    csel x0, x0, x9, ne
    ldp x29, x30, [sp], #32
    b _bg_action
; bg_toohigh(w0 top y): scaffolding would pass the top of the world (use_hand.rs build_limit_overlay): red, the
; number where the translation has its %s
bg_toohigh:
    ENTER 32+256
    mov w19, w0
    CSTR x20, "build.tooHigh"
    mov x0, x20
    bl _lang_get
    cmp x0, #0
    csel x20, x0, x20, ne
    mov x0, x20
    CSTR x1, "%s"
    bl _strstr
    cbz x0, 1f
    sub x9, x0, x20
    add x10, x0, #2
    stp x9, x20, [sp]               ; %.*s, the text before
    stp x19, x10, [sp, #16]
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "\302\247c%.*s%d%s"
    bl _snprintf
    add x0, sp, #32
    bl _bg_action
    b 9f
1:  mov x0, x20
    bl _bg_action
9:  LEAVE
; What the player is told goes through these two: serve.s puts its own functions there while a guest has the turn. 0 = this screen
.section __DATA,__data
.p2align 3
.globl _bg_chat_fn, _bg_action_fn, _bg_sign_fn, _bg_opblock_fn
_bg_chat_fn: .quad 0                ; fn(cstr, w1 as _ui_chat)
_bg_action_fn: .quad 0              ; fn(cstr)
_bg_sign_fn: .quad 0                ; as _ui_sign
_bg_opblock_fn: .quad 0             ; as _ui_opblock
.text
.p2align 2
; _bg_chat(cstr, w1 as _ui_chat): a line in the player's chat. _bg_action(cstr): above their hotbar
FN _bg_chat
    ADR x9, _bg_chat_fn
    ldr x9, [x9]
    cbnz x9, 1f
    b _ui_chat
1:  br x9
; bg_uisign, bg_uiopblock: the editor of a sign or of an operator's block, on the same terms
.macro SCREEN name, fn, ui
\name:
    ADR x16, \fn
    ldr x16, [x16]
    cbnz x16, 1f
    adrp x16, \ui@GOTPAGE
    ldr x16, [x16, \ui@GOTPAGEOFF]
1:  br x16
.endm
SCREEN bg_uisign, _bg_sign_fn, _ui_sign
SCREEN bg_uiopblock, _bg_opblock_fn, _ui_opblock
FN _bg_action
    ADR x9, _bg_action_fn
    ldr x9, [x9]
    cbnz x9, 1f
    b _ui_action
1:  br x9

; bg_wear(w1 amount): the tool in the hand wears off, not in creative mode (ItemStack.hurtAndBreak)
bg_wear:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w1, 1f
    mov x0, x21
    add x2, x19, #LVL_RNG
    ubfx w3, w27, #UCF_CREATIVE, #1
    bl _combat_durability
    cbz w0, 1f
    ldp d0, d1, [x24, #PL_POS]
    ldr d2, [x24, #PL_POS+16]
    LF s3, 0.8
    fmov s4, #1.0
    mov w0, #SX_break
    bl bg_snd
1:  ldp x29, x30, [sp], #16
    ret
; bg_eatup(w1 n): items of the hand are used up, not in creative mode
bg_eatup:
    mov x0, x21
    ubfx w2, w27, #UCF_CREATIVE, #1
    b _item_consume

; bg_give(x0 SK*): into the inventory, what does not fit is thrown. The stack is empty afterwards
bg_give:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    mov x0, x25
    bl _inv_add
    ldr x0, [sp, #16]
    bl _item_empty
    cbnz w0, 1f
    mov x0, x19
    ldr x1, [sp, #16]
    mov x2, x24
    mov w3, #0
    bl _item_throw
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _item_clear

; bg_filled(x0 SK* new, w1 1 = a creative player gets only the first of a kind): one item of the hand turns into
; new, which is empty afterwards (ItemUtils.createFilledResult)
bg_filled:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    tbz w27, #UCF_CREATIVE, 2f
    cbz w1, 2f
    mov x1, x0
    mov x0, x25
    bl _inv_find
    tbz w0, #31, 1f
    mov x0, x25
    ldr x1, [sp, #16]
    bl _inv_add
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _item_clear
2:  mov w1, #1
    bl bg_eatup
    mov x0, x21
    bl _item_empty
    cbz w0, 3f
    mov x0, x21
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _item_move
3:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b bg_give
; bg_becomes(w0 item, w1 limit): the same with a plain item
bg_becomes:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str w1, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w1, w0
    add x0, sp, #32
    mov w2, #1
    bl _item_set
    add x0, sp, #32
    ldr w1, [sp, #16]
    bl bg_filled
    ldp x29, x30, [sp], #64
    ret

; _bg_use_block(LVL*, const HT*, w2 hand) -> 0 nothing, 1 done, swing, 2 done without: the block's own answer to a
; click, and what it does to the player. After the container screens, not for a sneaking player with something in
; a hand. The off hand never gets here: _bg_use_item asks the block for it.
FN _bg_use_block
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov w22, w2
    bl bg_player
    mov w0, #0
    cbz x24, 9f
    bl bg_block
9:  LEAVE

; bg_block() -> w0 0, 1, 2: BlockState.useItemOn and, for the main hand, useWithoutItem
; (g/items/use_hand.rs)
.comm _bg_by_hand,4,2           ; survive.s: 1 when the last click on a block was answered for the empty hand and not for the item
bg_block:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w23, [sp, #72]
    GOT x9, _bg_by_hand
    str wzr, [x9]
    bl bg_special                   ; blocks that hold an item, cauldrons, signs, ...
    cbz w0, 1f
    sub w0, w0, #1                  ; 1 = pass for good, 2 and 3 = done
    b 9f
1:  ; is this anchor where the player respawns already
    mov w3, w27
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    add x16, x26, #VT_SPAWN
    ldp w12, w13, [x16]
    ldp w14, w15, [x16, #8]
    cbz w15, 2f
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    b.ne 2f
    orr w3, w3, #1<<UCF_RESPAWN
2:  bl bg_hand
    mov w2, w0
    mov x0, x19
    mov x1, x20
    ldr s0, [x24, #PL_YAW]
    add x4, sp, #16
    bl _use_block
    mov w23, w0
    cbz w0, 9f
    ldr w9, [sp, #16+UR_BRANCH]
    GOT x10, _bg_by_hand
    str w9, [x10]
    add x0, sp, #16
    bl bg_carry
    mov w0, w23
    ldr w9, [sp, #16+UR_EFFECT]
    cbz w9, 8f
    add x1, sp, #16
    bl bg_effect
8:  cmp w0, #USE_FAIL
    mov w9, #2
    csel w0, w9, w0, eq
9:  ldr w23, [sp, #72]
    ldp x29, x30, [sp], #80
    ret

; bg_carry(x0 UR*): wear and use of the held item
bg_carry:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w1, [x0, #UR_DAMAGE]
    bl bg_wear
    ldr x0, [sp, #16]
    ldr w1, [x0, #UR_CONSUME]
    cbz w1, 1f
    bl bg_eatup
1:  ldp x29, x30, [sp], #32
    ret

; bg_effect(w0 USE_ result, x1 UR*) -> w0 the result: what a block does to the player who clicked it
bg_effect:
    ldr w9, [x1, #UR_EFFECT]
    cmp w9, #UE_CAKE
    b.eq bg_cake
    cmp w9, #UE_GIVE
    b.eq bg_potplant
    cmp w9, #UE_SLEEP
    b.eq bg_sleep
    cmp w9, #UE_ANCHOR
    b.eq bg_anchor
    cmp w9, #UE_MENU
    b.eq 1f
    ret
1:  stp x29, x30, [sp, #-32]!       ; an operator's block: the screen's owner has _ui_opblock. Without one the click is used up
    mov x29, sp
    stp w0, w21, [sp, #16]
    str x1, [sp, #24]
    ldr w21, [x1, #UR_STATE]
    bl bg_master
    mov w4, w21
    ldr w21, [sp, #20]
    cbz w0, 2f
    ldr x1, [sp, #24]
    ldp w9, w2, [x1, #UR_X]
    ldr w3, [x1, #UR_Z]
    mov w1, w9
    mov x0, x19
    bl bg_uiopblock
2:  ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
bg_cake:                            ; FoodData.eat(2, 0.1): hw/food.rs
    ldr w9, [x26, #VT_FOOD]
    add w9, w9, #2
    mov w10, #20
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x26, #VT_FOOD]
    ldr s0, [x26, #VT_SAT]
    MOV32 w10, 0x3ecccccd           ; 0.4
    fmov s1, w10
    fadd s0, s0, s1
    scvtf s1, w9
    fmin s0, s0, s1
    str s0, [x26, #VT_SAT]
    ret
bg_potplant:                        ; FlowerPotBlock.useWithoutItem
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str w0, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    ldr w1, [x1, #UR_ARG]
    add x0, sp, #32
    mov w2, #1
    bl _item_set
    add x0, sp, #32
    bl bg_give
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _bg_use_item(LVL*, const HT*, w2 hand 0 main, 1 off) -> 0 nothing (now the item's other uses, then _place_block),
; 1 done, swing, 2 done without: what the item in that hand does to the block in front (Item.useOn), buckets
; (BucketItem.use), and for the off hand first the block's answer to it. w2 bit 1: a guest's packet for the block alone,
; which leaves every bucket but the one with powder snow to _bg_use_air
FN _bg_use_item
    ENTER 96                        ; [sp] UR, [sp,#48] HT
    mov x19, x0
    mov x20, x1
    and w22, w2, #1
    lsr w26, w2, #1
    str w26, [sp, #88]
    bl bg_player
    cbz x24, 8f
    bl bg_hand
    cbz w0, 8f
    mov w23, w0
    cbz w22, 1f
    tbnz w27, #UCF_SNEAK, 1f
    bl bg_block
    cbnz w0, 9f
    bl bg_hand                      ; the block may have taken it
    cbz w0, 8f
1:  bl bg_mayuse                    ; ItemStack.useOn: in adventure mode only what can_place_on names (may_use_on).
    tbz w27, #UCF_BUILD, 3f         ; A bucket asks for the block its own ray meets
    bl bg_itemon
    cbnz w0, 9f
    ; a player who can raise a shield does that instead of stripping, tilling and waxing
    mov w3, w27
    cbnz w22, 2f
    tbnz w27, #UCF_SNEAK, 2f
    add x9, x25, #40*SK_SIZE
    ldp w9, w10, [x9]
    ITEM w11, shield
    cmp w10, #0
    ccmp w9, w11, #0, gt
    b.ne 2f
    orr w3, w3, #1<<UCF_SHIELD
2:  mov x0, x19
    mov x1, x20
    mov w2, w23
    ldr s0, [x24, #PL_YAW]
    mov x4, sp
    bl _use_tool
    cbz w0, 3f
    mov w23, w0
    mov x0, sp
    bl bg_carry
    cmp w23, #USE_SUCCESS
    mov w0, #1
    cinc w0, w0, ne
    b 9f
3:  ldr w9, [sp, #88]
    cbz w9, 4f
    ITEM w9, powder_snow_bucket
    cmp w23, w9
    b.ne 8f
4:  add x9, sp, #48                 ; eyes and view
    ldp d0, d1, [x24, #PL_POS]
    ldr d2, [x24, #PL_POS+16]
    ldr s3, [x24, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x9]
    str d2, [x9, #16]
    add x0, sp, #72
    ldr s0, [x24, #PL_PITCH]
    ldr s1, [x24, #PL_YAW]
    bl _jm_look
    add x0, sp, #48
    add x1, sp, #72
    bl bg_bucket
    b 9f
8:  mov w0, #0
9:  LEAVE

; _bg_use_air(LVL*, const double eye[3], const double dir[3] unit, w3 hand) -> 0 nothing, 1 done, swing, 2 done without:
; the item in that hand with no block in front: a bucket that reaches a fluid
FN _bg_use_air
    ENTER
    mov x19, x0
    mov x20, #0
    mov x23, x1
    mov w22, w3
    str x2, [sp, #-16]!
    bl bg_player
    ldr x1, [sp], #16
    mov w0, #0
    cbz x24, 9f
    mov x0, x23
    bl bg_bucket
9:  LEAVE

; bg_bucket(x0 eye, x1 dir): what an item does that aims by itself: buckets, lily pads, frogspawn. With x20 the block in front or 0 -> w0 0, 1, 2: BucketItem.use, SolidBucketItem.useOn
; (g/items/buckets.rs, game.rs use_tool)
bg_bucket:
    stp x29, x30, [sp, #-128]!      ; [16] x23, [24] HT, [64] UR
    mov x29, sp
    stp x20, x23, [sp, #16]
    mov x12, x0                     ; bg_hand only uses w9
    bl bg_hand
    cbz w0, 8f
    mov w23, w0
    ITEM w10, lily_pad
    cmp w0, w10
    b.eq 10f
    ITEM w10, frogspawn
    cmp w0, w10
    b.eq 10f
    ITEM w10, bucket
    cmp w0, w10
    b.ne 1f
    mov x0, x12
    add x2, sp, #32
    bl bg_fluidray
    cbz w0, 8f
    add x20, sp, #32
1:  cbz x20, 8f
    bl bg_mayuse                    ; without: _use_bucket refuses, powder snow just does nothing (bucket_use_refused)
    ITEM w10, powder_snow_bucket
    cmp w23, w10
    b.eq 5f
    mov x0, x19
    mov x1, x20
    mov w2, w23
    mov w3, w27
    ldr s0, [x24, #PL_YAW]
    add x4, sp, #80
    bl _use_bucket
    cbz w0, 8f
    cmp w0, #USE_FAIL
    b.eq 7f
    ldr w0, [sp, #80+UR_ITEM]
    ITEM w10, bucket
    cmp w23, w10
    b.ne 2f
    mov w1, #1
    bl bg_becomes
    b 6f
2:  mov w0, w23                     ; poured out: what swam in it comes along
    add x1, sp, #80+UR_X
    bl bg_bucketmob
3:  tbnz w27, #UCF_CREATIVE, 6f
    mov x0, x21
    ITEM w1, bucket
    mov w2, #1
    bl _item_set
    b 6f
5:  tbz w27, #UCF_BUILD, 8f
    mov x0, x19                     ; powder snow is placed like a block and leaves the bucket
    mov w1, w23
    mov x2, x20
    mov x3, x24
    ubfx w4, w27, #UCF_CREATIVE, #1
    bl _place_block
    tbz w0, #31, 3b
8:  mov w0, #0
    b 9f
6:  mov w0, #1
    b 9f
7:  mov w0, #2                      ; refused: nothing else happens, not even the other hand
9:  ldp x20, x23, [sp, #16]
    ldp x29, x30, [sp], #128
    ret
10: ; a lily pad or frogspawn goes above the water source or block that its own ray meets (PlaceOnFluidBlockItem.use,
    ; use_hand.rs water_placement)
    mov x0, x12
    add x2, sp, #32
    bl bg_fluidray
    cbz w0, 8b
    ldr w9, [sp, #32+HT_Y]
    add w9, w9, #1
    str w9, [sp, #32+HT_Y]
    add x20, sp, #32
    bl bg_mayuse
    tbz w27, #UCF_BUILD, 8b
    mov x0, x19
    mov w1, w23
    mov x2, x20
    mov x3, x24
    ubfx w4, w27, #UCF_CREATIVE, #1
    bl _place_block
    tbnz w0, #31, 7b
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mov x0, x19
    mov x4, x21
    bl _bg_placed
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mov w0, #TR_PLACED_BLOCK
    mov x4, x21
    bl _adv_block
    mov x0, x21
    mov w1, #1
    ubfx w2, w27, #UCF_CREATIVE, #1
    bl _item_consume
    b 6b

; bg_bucketmob(w0 item, x1 i32 at[3], x21 SK* the full bucket): the fish, axolotl or tadpole of a bucket
; (MobBucketItem.checkExtraContent), with what the bucket keeps of it
bg_bucketmob:
    ENTER 80
    mov x20, x1
    ldr x9, [x1]
    ldr w10, [x1, #8]
    str x9, [sp, #64]
    str w10, [sp, #72]
    bl _item_rec
    ldr w9, [x0, #IT_NAME]
    mov w0, w9
    bl _pack_str
    cbz x0, 9f
    mov x1, x0
    mov x0, sp
    mov x2, #64
    bl _strlcpy
    cmp x0, #64
    b.hs 9f
    sub x0, x0, #7                  ; without "_bucket"
    cmp x0, #0
    b.le 9f
    strb wzr, [sp, x0]
    mov x0, sp
    bl _ent_find
    tbnz w0, #31, 9f
    mov w1, w0
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov w2, #SPAWN_BUCKET
    bl bg_spawn
    cbz x0, 8f
    mov x20, x0
    ldr w0, [x0, #EN_TYPE]
    bl _animal_ops_of
    cbz x0, 8f
    ldr x9, [x0, #AO_BUCKET]
    cbz x9, 8f
    mov x0, x20
    mov x1, x21
    blr x9
8:  ldp w9, w10, [sp, #64]          ; MobBucketItem.checkExtraContent
    ldr w11, [sp, #72]
    PK x0, w9, w10, w11
    mov w1, #GE_entity_place
    mov w2, #-1
    bl _bx_ge
9:  LEAVE
; bg_spawn(w1 entity type, d0-d2, w2 reason) -> EN* or 0: a new mob of the level x19, facing anywhere
.set SPAWN_BUCKET, 16               ; EntitySpawnReason, as hostile.s numbers them
.set SPAWN_DISPENSER, 15
.set SPAWN_STRUCTURE, 6
.set SPAWN_VALID, 5                 ; SB_VALID of spawn.s
bg_spawn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #24]
    mov x0, x19
    bl _ent_spawn
    str x0, [sp, #16]
    cbz x0, 1f
    add x0, x19, #LVL_RNG
    bl _lr_float
    LF s1, 360.0
    fmul s0, s0, s1
    ldr x0, [sp, #16]
    str s0, [x0, #EN_YAW]
    str s0, [x0, #EN_PYAW]
    str s0, [x0, #EN_HEADYAW]
    str s0, [x0, #EN_PHEADYAW]
    str s0, [x0, #EN_BODYYAW]
    str s0, [x0, #EN_PBODYYAW]
    mov x1, x19
    ldr w2, [sp, #24]
    mov x3, #0
    bl _spawn_finalize_any
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; bg_fluidray(x0 eye, x1 dir, x2 HT* out) -> w0 1: the first fluid source or block outline within reach
; (game.rs pick_fluid, ClipContext SOURCE_ONLY)
.set FR_START, 0
.set FR_END, 24
.set FR_OUT, 48
.set FR_FIRST, 56                   ; u32 1 = the cell the eyes are in is still to come
bg_fluidray:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    stp d0, d1, [sp, #16+FR_START]
    str d2, [sp, #16+FR_START+16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fmov d6, #5.0                   ; block reach of a creative player
    fmov d7, #4.5
    tst w27, #1<<UCF_CREATIVE
    fcsel d6, d6, d7, ne
    fmadd d0, d3, d6, d0
    fmadd d1, d4, d6, d1
    fmadd d2, d5, d6, d2
    stp d0, d1, [sp, #16+FR_END]
    str d2, [sp, #16+FR_END+16]
    mov w9, #1
    str x2, [sp, #16+FR_OUT]
    str w9, [sp, #16+FR_FIRST]
    add x0, sp, #16+FR_START
    add x1, sp, #16+FR_END
    ADR x2, bg_fluidcell
    add x3, sp, #16
    bl _ray_traverse
    ldp x29, x30, [sp], #80
    ret
bg_fluidcell:                       ; (ctx, x, y, z) -> 1 stop
    ENTER 32+48*BOX_MAX
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr w26, [x20, #FR_FIRST]
    str wzr, [x20, #FR_FIRST]
    ADR x28, _bx
    ldr x0, [x28, #BX_LVL]
    mov x19, x0
    bl _lvl_get
    mov w24, w0
    FLU w9, w24
    and w10, w9, #0xff
    lsr w11, w9, #8
    cbz w10, 3f
    cmp w11, #8
    b.ne 8f                         ; flowing: looked through
    ; its shape: 8/9 high, or whole under more of the same
    mov w25, w10
    mov x0, x19
    mov w1, w21
    add w2, w22, #1
    mov w3, w23
    bl _lvl_get
    FLU w9, w0
    and w9, w9, #0xff
    LF s7, 0.8888889
    fmov s6, #1.0
    cmp w9, w25
    fcsel s7, s6, s7, eq
    fcvt d7, s7
    scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    add x9, sp, #32
    stp d0, d1, [x9]
    stp d2, d3, [x9, #16]
    stp d4, d5, [x9, #32]
    mov w25, #1
    cbz w26, 4f
    ; the eyes are in this cell: in the fluid itself they are the hit
    ldr d6, [x20, #FR_START+8]
    fcmp d6, d4
    b.pl 4f
    ldr x9, [x20, #FR_OUT]
    stp w21, w22, [x9, #HT_X]
    mov w10, #DU
    stp w23, w10, [x9, #HT_Z]
    ldp d0, d1, [x20, #FR_START]
    ldr d2, [x20, #FR_START+16]
    stp d0, d1, [x9, #HT_POINT]
    str d2, [x9, #HT_POINT+16]
    b 7f
3:  cbz w24, 8f
    BSF w24, SF_AIR, 8f
    cbnz w26, 8f
    mov w1, w24
    add x0, sp, #32
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _block_outline
    mov w25, w0
4:  ; the box that is entered first
    add x27, sp, #32
    mov w26, #0
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9
5:  cbz w25, 6f
    sub w25, w25, #1
    mov x0, x27
    add x27, x27, #48
    add x1, x20, #FR_START
    add x2, x20, #FR_END
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 5b
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    ldp d0, d1, [x20, #FR_START]
    ldr d2, [x20, #FR_START+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fcmp d0, d8
    b.pl 5b
    fmov d8, d0
    mov w26, #1
    ldr x9, [x20, #FR_OUT]
    stp w21, w22, [x9, #HT_X]
    stp w23, w0, [x9, #HT_Z]
    stp d3, d4, [x9, #HT_POINT]
    str d5, [x9, #HT_POINT+16]
    b 5b
6:  mov w0, w26
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ beds and respawn anchors
; bg_at(x1 UR*) -> x23 P of UR_X..
bg_at:
    ldp w9, w10, [x1, #UR_X]
    ldr w11, [x1, #UR_Z]
    PK x23, w9, w10, w11
    ret
; bg_point(w1-w3 block) -> w0 1 when it was not the respawn point yet: sets it and says so
; (ServerPlayer.setRespawnPosition; g/blocks/respawn_anchor.rs, beds.rs). s0 the yaw it is entered from
bg_point:
    add x13, x26, #VT_SPAWN
    ldp w9, w10, [x13]
    ldp w11, w12, [x13, #8]
    cbz w12, 1f
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    ldr w9, [x26, #VT_SPAWNDIM]
    ldr w10, [x19, #LVL_DIM]
    ccmp w9, w10, #0, eq
    b.ne 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w10, [x19, #LVL_DIM]
    add x9, x26, #VT_SPAWNPITCH
    stp wzr, w10, [x9]
    str s0, [x26, #VT_SPAWNYAW]
    mov w12, #SPAWN_BLOCK
    stp w1, w2, [x13]
    stp w3, w12, [x13, #8]
    CSTR x0, "block.minecraft.set_spawn"
    bl bg_tell
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
; bg_blast(x23 P, w1 XK_): "intentional game design", power 5 with fire at the block's middle
bg_blast:
    mov w4, w1
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x19
    mov w1, w4
    mov x2, #0
    mov x3, #0
    movi d3, #0
    b _explode_as

bg_anchor:                          ; (w0 result, x1 UR*): RespawnAnchorBlock.useWithoutItem
    ENTER
    mov w20, w0
    bl bg_at
    ldr w9, [x19, #LVL_DIM]
    cmp w9, #1
    b.eq 1f
    ; it only works in the Nether
    mov x0, x23
    mov w1, #0
    bl _bx_remove
    mov w1, #XK_ANCHOR
    bl bg_blast
    b 9f
1:  UNP x23
    movi d0, #0
    bl bg_point
    cbz w0, 9f
    UNP x23
    mov w0, #SX_setspawn
    bl bg_sndb
9:  mov w0, w20
    LEAVE

; bg_sleep(w0 result, x1 UR* with the bed's head): AbstractBedBlock.useWithoutItem and ServerPlayer.startSleepInBed
; (g/blocks/beds.rs, game.rs try_sleep)
bg_sleep:
    ENTER 64
    mov w20, w0
    ldr w21, [x1, #UR_STATE]
    bl bg_at                        ; the head
    GP w21, facing
    eor w9, w0, #1
    NB x22, x23, w9                 ; the foot
    ldr w9, [x19, #LVL_DIM]
    sub w9, w9, #1
    cmp w9, #1
    b.hi 2f
    ; the Nether and the End: both halves go and it blows up; a straw bed only falls apart
    BNISA w21, StrawBed, 1f
    UNP x23
    mov w0, #SX_strawbed
    bl bg_sndb
    mov x0, x23
    mov w1, #0
    bl _bx_remove
    b 9f
1:  mov x0, x23
    mov w1, #0
    bl _bx_remove
    GET x22
    SAMEB w0, w21
    b.ne 11f
    mov x0, x22
    mov w1, #0
    bl _bx_remove
11: mov w1, #XK_BED
    bl bg_blast
    b 9f
2:  GP w21, occupied
    cmp w0, #1
    b.ne 3f
    CSTR x0, "block.minecraft.bed.occupied"
    b 8f
3:  ; within 3 blocks of either half, 2 up or down
    mov x0, x23
    bl bg_bednear
    cbnz w0, 4f
    mov x0, x22
    bl bg_bednear
    cbnz w0, 4f
    CSTR x0, "block.minecraft.bed.too_far_away"
    b 8f
4:  GETI x23, DU
    STREC x9, w0
    ldrb w25, [x9, #ST_XBITS]
    GETI x22, DU
    STREC x9, w0
    ldrb w9, [x9, #ST_XBITS]
    orr w9, w9, w25
    tbz w9, #3, 5f
    CSTR x0, "block.minecraft.bed.obstructed"
    b 8f
5:  BISA w21, StrawBed, 51f
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 51f
    ldr s0, [x24, #PL_YAW]
    bl bg_wrap
    UNP x23
    bl bg_point
51: ldr w9, [x19, #LVL_DIM]
    cbnz w9, 6f                     ; no night there
    mov x0, x19
    bl _al_darken
    cmp w0, #4
    b.hs 7f
6:  CSTR x0, "block.minecraft.bed.no_sleep"
    b 8f
7:  tbnz w27, #UCF_CREATIVE, 71f
    mov x0, x23
    bl bg_bedsafe
    cbnz w0, 71f
    CSTR x0, "block.minecraft.bed.not_safe"
    b 8f
71: mov w0, #BG_RSLEEPERS           ; more than everybody would have to sleep
    bl bg_rule
    cmp w0, #100
    b.le 72f
    CSTR x0, "sleep.not_possible"
    b 8f
72: bl bg_liedown
    cbz w0, 9f
    BISA w21, StrawBed, 9f          ; only in one that sets the spawn
    mov w0, #TR_SLEPT_IN_BED
    bl _adv_player
    b 9f
8:  bl bg_say
9:  mov w0, w20
    LEAVE
; bg_bednear(x0 P) -> w0 1: the player stands at most 3, 2, 3 from its bottom's middle
bg_bednear:
    UNP x0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldp d3, d4, [x24, #PL_POS]
    ldr d5, [x24, #PL_POS+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmax d0, d0, d2
    fmov d3, #3.0
    fmov d4, #2.0
    fcmp d0, d3
    cset w0, ls
    fcmp d1, d4
    cset w1, ls
    and w0, w0, w1
    ret
; bg_bedsafe(x0 P) -> w0 1: no monster within 8, 5, 8 of the pillow
bg_bedsafe:
    ENTER 48+8*64
    UNP x0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    fmov d6, #8.0
    fmov d7, #5.0
    fsub d3, d0, d6
    fsub d4, d1, d7
    fsub d5, d2, d6
    fadd d0, d0, d6
    fadd d1, d1, d7
    fadd d2, d2, d6
    stp d3, d4, [sp]
    stp d5, d0, [sp, #16]
    stp d1, d2, [sp, #32]
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w20, w0
    add x21, sp, #48
1:  cbz w20, 8f
    sub w20, w20, #1
    ldr x22, [x21], #8
    ldr w11, [x22, #EN_TYPE]
    BGA x9
    ldr x9, [x9, #BG_TYPES]
    ldrb w9, [x9, w11, uxtw]
    tbz w9, #4, 1b                  ; TY_REST
    ldr s0, [x22, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 1b
    ENTT w9, piglin                 ; zombified piglins only when they are after somebody
    cmp w11, w9
    b.ne 7f
    ldr x9, [x22, #EN_TARGET]
    cbz x9, 1b
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; ================================================================ sleeping, waking and coming back beside a bed
; _bg_sleeping: 1 while the local player lies in a bed. _bg_sleep_timer: ticks asleep up to 100, then 101-109 while the
; screen clears after waking, 0 awake (game.rs tick_sleep_timer)
.globl _bg_sleeping, _bg_sleep_timer
.zerofill __DATA,__common,_bg_sleeping,4,2
.zerofill __DATA,__common,_bg_sleep_timer,4,2
; _bg_shared: u32 1 while guests can sleep in this world as well: then nobody's _bg_sleep_tick ends the night, serve.s asks
; _bg_morning once a tick
.globl _bg_shared
.zerofill __DATA,__common,_bg_shared,4,2
; _bg_seat: what belongs to one player here: {address, bytes}, ended by 0. Everything else is the world's or lives only
; within one call
.section __DATA,__const
.p2align 3
.globl _bg_seat
_bg_seat:
    .quad _bg_sleeping, 4
    .quad _bg_sleep_timer, 4
    .quad bg+BG_BRUSH, 12               ; and BG_BRUSHN
    .quad bg+BG_BED, 16                 ; BG_BED, BG_BEDYAW, BG_HURT
    .quad 0
.section __TEXT,__const
.p2align 2
bg_steps: .long 0, 0,  0, 0,  0, -1,  0, 1,  -1, 0,  1, 0     ; x, z by direction
; RespawnAnchorBlock's offsets around it, then a block lower, a block higher, and on top
bg_around: .byte 0, -1,  -1, 0,  0, 1,  1, 0,  -1, -1,  1, -1,  -1, 1,  1, 1
.text
.p2align 2

; bg_shapetop(w0 state, w1 ST_COLL or ST_OUTL) -> w0 1 and d0 the top of its boxes, 0 for an empty shape. Leaf, x9-x12
bg_shapetop:
    STREC x9, w0
    ldrh w9, [x9, w1, uxtw]
    ADR x10, _ent_g
    ldr x11, [x10, #G_SHAPES]
    ldr x10, [x10, #G_BOXES]
    add x11, x11, x9, lsl #3
    ldp w9, w11, [x11]
    mov w0, #0
    cbz w11, 2f
    mov w12, #48
    umaddl x10, w9, w12, x10
    ldr d0, [x10, #32]
1:  ldr d1, [x10, #32]
    fmax d0, d0, d1
    add x10, x10, #48
    subs w11, w11, #1
    b.ne 1b
    mov w0, #1
2:  ret

; bg_floor(x0 P) -> w0 1 and d0 the top of what a player could stand on there: its collision shape, nothing for what one
; climbs and for open trapdoors (stand_up.rs non_climbable_shape)
bg_floor:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _bx_get
    str w0, [sp, #16]
    BTAG w0, climbable, 1f
    ldr w0, [sp, #16]
    BTAG w0, trapdoors, 2f
3:  ldr w0, [sp, #16]
    mov w1, #ST_COLL
    ldp x29, x30, [sp], #32
    b bg_shapetop
2:  ldr w0, [sp, #16]
    GP w0, open
    cmp w0, #1
    b.ne 3b
1:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; bg_danger(x0 P) -> w0 1: a block that hurts a player in it (stand_up.rs dangerous)
bg_danger:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _bx_get
    str w0, [sp, #16]
    BTAG w0, fire, 1f
    ldr w0, [sp, #16]
    BTAG w0, campfires, 2f
    ldr w0, [sp, #16]
    BLKOF w2, w0
    BGA x9
    ldr x9, [x9, #BG_TOUCH]
    ldrb w9, [x9, w2, uxtw]
    ubfx w0, w9, #1, #1             ; TCH_HURTS
    b 9f
2:  ldr w0, [sp, #16]
    GP w0, lit
    cmp w0, #1
    cset w0, eq
    b 9f
1:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret

; bg_spot(w0 x, w1 y, w2 z, w3 1 = not in danger) -> w0 1 and d0-d2 where a player stands in that block: on its floor or
; the one below, with room for 0.6 by 1.8 (stand_up.rs safe_dismount_location). x19 LVL*
bg_spot:
    ENTER 48
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w24, w3
    PK x23, w0, w1, w2
    cbz w24, 1f
    mov x0, x23
    bl bg_danger
    cbnz w0, 8f
1:  mov x0, x23
    bl bg_floor
    cbnz w0, 2f
    NBI x0, x23, DD
    bl bg_floor
    cbz w0, 8f
    fmov d1, #1.0
    fsub d0, d0, d1
    fcmp d0, #0.0
    b.lt 8f
2:  fmov d1, #1.0
    fcmp d0, d1
    b.ge 8f
    fmov d8, d0
    cbz w24, 3f
    fcmp d8, #0.0
    b.gt 3f
    NBI x0, x23, DD
    bl bg_danger
    cbnz w0, 8f
3:  scvtf d9, w20
    scvtf d10, w21
    scvtf d11, w22
    fmov d3, #0.5
    fadd d9, d9, d3
    fadd d10, d10, d8
    fadd d11, d11, d3
    ldr d3, Lhalfwide
    ldr d4, Ltall
    ADR x9, bg_who
    ldr w9, [x9]
    cbz w9, 4f
    ldr d4, Lvtall
4:
    fsub d0, d9, d3
    fsub d2, d11, d3
    stp d0, d10, [sp]
    fadd d0, d9, d3
    stp d2, d0, [sp, #16]
    fadd d1, d10, d4
    fadd d2, d11, d3
    stp d1, d2, [sp, #32]
    mov x0, x19
    mov x1, sp
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 8f
    ADR x9, bg_who
    ldr w9, [x9]
    cbnz w9, 5f                     ; only for players
    GET x23
    BTAG w0, invalid_spawn_inside, 8f
    NBI x0, x23, DU
    bl _bx_get
    BTAG w0, invalid_spawn_inside, 8f
5:  fmov d0, d9
    fmov d1, d10
    fmov d2, d11
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.p2align 3
Lhalfwide: .double 0.30000001192092896      ; 0.6f / 2
Ltall: .double 1.7999999523162842           ; 1.8f
Lvtall: .double 1.9500000476837158          ; 1.95f, a villager
.zerofill __DATA,__bss,bg_who,4,2           ; 1 while a villager gets up

; bg_spots(x0 i32 {dx, dz}[], w1 how many, w2 y, w3 1 = not in danger, x23 P they are around) -> as bg_spot, the first
bg_spots:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w24, w3
    UNP x23
    mov w25, w1
    mov w26, w3
1:  cbz w21, 8f
    sub w21, w21, #1
    ldp w0, w2, [x20], #8
    add w0, w0, w25
    mov w1, w22
    add w2, w2, w26
    mov w3, w24
    bl bg_spot
    cbz w0, 1b
    LEAVE
8:  mov w0, #0
    LEAVE

; bg_bedside(x0 P of the pillow, w1 facing, s0 yaw) -> w0 1 and d0-d2 where one gets up: beside the bed, on the side
; turned away from first, around it, then on it; safe places first (stand_up.rs bed_stand_up). x19 LVL*
bg_bedside:
    ENTER 96
    mov x23, x0
    ADR x9, bg_steps
    add x9, x9, w1, uxtw #3
    ldp w20, w21, [x9]              ; f
    neg w22, w21                    ; clockwise of it
    mov w24, w20
    MOV32 w9, 0x3c8efa35            ; pi / 180
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fneg s9, s0
    fmov d0, d8
    bl _jm_cos
    scvtf s1, w22
    scvtf s2, w24
    fmul s1, s1, s9
    fmul s2, s2, s0
    fadd s1, s1, s2
    fcmp s1, #0.0
    b.le 1f
    neg w22, w22                    ; the other side
    neg w24, w24
1:  ; surround: s, s-f, s-2f, -2f, -s-2f, -s-f, -s, -s+f, f, s+f, and above: 0, -f
    ADR x9, Lbedoffs
    mov x10, sp
    mov w11, #12
2:  ldrsb w12, [x9], #1             ; times s
    ldrsb w13, [x9], #1             ; times f
    mul w14, w12, w22
    madd w14, w13, w20, w14
    mul w15, w12, w24
    madd w15, w13, w21, w15
    stp w14, w15, [x10], #8
    subs w11, w11, #1
    b.ne 2b
    UNP x23
    mov w25, w2
    NBI x0, x23, DD
    bl _bx_get
    mov w26, w0
    mov w24, #1                     ; safe first
    BISA w26, AbstractBed, 5f
3:  mov x0, sp
    mov w1, #12
    mov w2, w25
    mov w3, w24
    bl bg_spots
    cbnz w0, 9f
    cbz w24, 9f
    mov w24, #0
    b 3b
5:  mov x0, sp                      ; a bunk bed: around it, around the lower one, on it
    mov w1, #10
    mov w2, w25
    mov w3, w24
    bl bg_spots
    cbnz w0, 9f
    mov x0, sp
    mov w1, #10
    sub w2, w25, #1
    mov w3, w24
    bl bg_spots
    cbnz w0, 9f
    add x0, sp, #80
    mov w1, #2
    mov w2, w25
    mov w3, w24
    bl bg_spots
    cbnz w0, 9f
    cbz w24, 9f
    mov w24, #0
    b 5b
9:  LEAVE
; _bg_getup(LVL*, w1 x, w2 y, w3 z of the pillow, w4 the bed's facing, 2 to 5, s0 yaw) -> w0 1 and d0-d2 where a
; villager gets up, 0: no room anywhere. For vilbrain.s
FN _bg_getup
    ENTER
    mov x19, x0
    ADR x28, _bx
    ldr x27, [x28, #BX_LVL]
    str x19, [x28, #BX_LVL]
    PK x0, w1, w2, w3
    mov w1, w4
    ADR x20, bg_who
    mov w9, #1
    str w9, [x20]
    bl bg_bedside
    str wzr, [x20]
    str x27, [x28, #BX_LVL]
    LEAVE
.section __TEXT,__const
Lbedoffs: .byte 1, 0,  1, -1,  1, -2,  0, -2,  -1, -2,  -1, -1,  -1, 0,  -1, 1,  0, 1,  1, 1,  0, 0,  0, -1
.text
.p2align 2

; bg_lookat(d0-d2 place, x0 P) -> s0 the yaw from there to the bottom middle of the block (respawn_anchor.rs look_at_yaw).
; The C library's atan2 where Horizon has a table of it
bg_lookat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    UNP x0
    scvtf d3, w1
    scvtf d4, w3
    fmov d5, #0.5
    fadd d3, d3, d5
    fadd d4, d4, d5
    fsub d1, d3, d0                 ; x
    fsub d0, d4, d2                 ; z
    bl _atan2
    ldr d1, Ldeg
    fmul d0, d0, d1
    MOV32 w9, 90
    scvtf d1, w9
    fsub d0, d0, d1
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    b bg_wrap
.p2align 3
Ldeg: .double 57.2957763671875              ; 180 / pi as a float
; bg_wrap(s0) -> s0 in [-180, 180): Mth.wrapDegrees. Leaf, s1-s2
bg_wrap:
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fdiv s2, s0, s1
    frintz s2, s2
    fmsub s0, s2, s1, s0
    MOV32 w9, 0x43340000            ; 180
    fmov s2, w9
    fcmp s0, s2
    b.lt 1f
    fsub s0, s0, s1
1:  fneg s2, s2
    fcmp s0, s2
    b.ge 2f
    fadd s0, s0, s1
2:  ret

; bg_putat(d0-d2, s3 yaw; x24 PL*): stands there at once, looking level
bg_putat:
    stp d0, d1, [x24, #PL_POS]
    str d2, [x24, #PL_POS+16]
    stp d0, d1, [x24, #PL_PREV]
    str d2, [x24, #PL_PREV+16]
    stp xzr, xzr, [x24, #PL_VEL]
    str xzr, [x24, #PL_VEL+16]
    str s3, [x24, #PL_YAW]
    str wzr, [x24, #PL_PITCH]
    str wzr, [x24, #PL_FALL]
    ret

; bg_bedy(x0 P of the pillow) -> w0 1 and d0 the height at which one lies in it: 0.125 above its outline, a straw bed's
; above its foot's, 0 when that is gone (bed_geometry.rs)
bg_bedy:
    ENTER
    mov x23, x0
    GET x23
    mov w20, w0
    BNISA w20, StrawBed, 1f
    GP w20, part
    mov w22, w0                     ; the foot has the other value
    GP w20, facing
    eor w9, w0, #1
    NB x0, x23, w9
    bl _bx_get
    mov w20, w0
    BNISA w20, StrawBed, 8f
    GP w20, part
    cmp w0, w22
    b.eq 8f
1:  mov w0, w20
    mov w1, #ST_OUTL
    bl bg_shapetop
    cbz w0, 9f
    UNP x23
    scvtf d1, w2
    fadd d0, d0, d1
    LF s1, 0.125
    fcvt d1, s1
    fadd d0, d0, d1
    mov w0, #1
9:  LEAVE
8:  mov w0, #0
    LEAVE

; bg_liedown(x23 P of the pillow; x19, x24, x26) -> w0 1: the player sleeps now. 0: a bed without a shape
; (game.rs lie_in_bed)
bg_liedown:
    ENTER
    mov x0, x23
    bl bg_bedy
    cbz w0, 9f
    fmov d8, d0
    BGA x20
    str x23, [x20, #BG_BED]
    ldr w9, [x24, #PL_YAW]
    str w9, [x20, #BG_BEDYAW]
    ldr w9, [x26, #VT_HURTTIME]
    str w9, [x20, #BG_HURT]
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    ADR x9, _bg_sleep_timer
    str wzr, [x9]
    ; the camera looks along the bed whatever the player turned to (camera.rs align_with_entity)
    GET x23
    mov w21, w0
    GP w21, facing
    sub w9, w0, #DN
    ADR x10, Lbedyaw
    ldr s3, [x10, w9, uxtw #2]
    UNP x23
    scvtf d0, w1
    scvtf d2, w3
    fmov d4, #0.5
    fadd d0, d0, d4
    fadd d2, d2, d4
    fmov d1, d8
    bl bg_putat
    ldp s0, s1, [x24, #PL_EYE]
    LF s2, 0.15
    fadd s0, s0, s2
    fadd s1, s1, s2
    stp s0, s1, [x24, #PL_EYE]
    SP w21, occupied, #1
    mov x0, x23
    mov w1, w21
    bl _bx_set3                     ; the foot follows by its shape update
    mov w0, #1
9:  LEAVE
.section __TEXT,__const
.p2align 2
Lbedyaw: .float 0, -180, -90, 90                ; north, south, west, east: Direction.toYRot - 180
.text
.p2align 2

; _bg_wake(w0 1 = the dark is gone at once): the player gets up beside the bed, which is free again; a straw bed falls
; apart. Nothing when nobody sleeps. The Leave Bed button, Escape, and before the world is saved for the last time
; (game.rs wake_up, beds.rs free_left_beds)
FN _bg_wake
    ADR x9, _bg_sleeping
    ldr w10, [x9]
    cbnz w10, 1f
    ret
1:  ADR x10, _lvl_main              ; a server's world: only the client's own share, the block is the server's
    ldr w10, [x10, #LVL_AUTH]
    cbnz w10, 11f
    b bg_rwake
11:
    ENTER
    str wzr, [x9]
    cmp w0, #0
    mov w10, #100
    csel w10, wzr, w10, ne
    ADR x9, _bg_sleep_timer
    str w10, [x9]
    ADR x28, _bx
    ADR x9, _ent_g
    ldr x24, [x9, #G_PLAYER]
    ldr x19, [x9, #G_PLEVEL]
    cbz x24, 9f
    BGA x20
    ldp s0, s1, [x24, #PL_EYE]
    LF s2, 0.15
    fsub s0, s0, s2
    fsub s1, s1, s2
    stp s0, s1, [x24, #PL_EYE]
    ldr w9, [x20, #BG_BEDYAW]
    str w9, [x24, #PL_YAW]
    cbz x19, 9f
    str x19, [x28, #BX_LVL]
    ldr x23, [x20, #BG_BED]
    GET x23
    mov w21, w0
    BNISA w21, AbstractBed, 9f
    GP w21, facing
    mov w1, w0
    mov x0, x23
    ldr s0, [x20, #BG_BEDYAW]
    bl bg_bedside
    cbnz w0, 2f
    UNP x23                         ; nowhere: on top of it (stand_up_fallback)
    add w2, w2, #1
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr d3, Ltenth
    fadd d1, d1, d3
2:  fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x0, x23
    bl bg_lookat
    fmov s3, s0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl bg_putat
    GP w21, occupied
    cmp w0, #1
    b.ne 3f
    SP w21, occupied, #0
    mov x0, x23
    mov w1, w21
    bl _bx_set3
3:  BNISA w21, StrawBed, 9f
    UNP x23
    mov w0, #SX_strawbed
    bl bg_sndb
    mov x0, x23
    mov w1, #0
    bl _bx_remove
9:  LEAVE
.p2align 3
Ltenth: .double 0.1

; bg_rwake(): awake on a server; it says itself where to. x9 = &_bg_sleeping. Leaf
bg_rwake:
    str wzr, [x9]
    ADR x9, _bg_sleep_timer
    mov w10, #100
    str w10, [x9]
    BGA x9
    ldr w10, [x9, #BG_BEDYAW]
    ADR x9, bg_rpl
    ldr x9, [x9]
    cbz x9, 1f
    str w10, [x9, #PL_YAW]
    ldp s0, s1, [x9, #PL_EYE]
    LF s2, 0.15
    fsub s0, s0, s2
    fsub s1, s1, s2
    stp s0, s1, [x9, #PL_EYE]
1:  ret

; _bg_rbed(w0 1 lies down 0 gets up, w1-w3 the pillow, x4 PL* or 0): the server's word about the player itself (SLEEPING_POS_ID,
; g/network/remote/apply_packet.rs)
.zerofill __DATA,__bss,bg_rpl,8,3
FN _bg_rbed
    ADR x9, bg_rpl
    str x4, [x9]
    ADR x9, _bg_sleeping
    ldr w10, [x9]
    cbnz w0, 1f
    cbz w10, 2f
    b bg_rwake
1:  PK x0, w1, w2, w3
    BGA x11
    str x0, [x11, #BG_BED]
    cbnz w10, 2f
    mov w10, #1
    str w10, [x9]
    ADR x9, _bg_sleep_timer
    str wzr, [x9]
    mov x9, x4
    cbz x9, 2f
    ldr w10, [x9, #PL_YAW]
    str w10, [x11, #BG_BEDYAW]
    ldp s0, s1, [x9, #PL_EYE]
    LF s2, 0.15
    fadd s0, s0, s2
    fadd s1, s1, s2
    stp s0, s1, [x9, #PL_EYE]
2:  ret

; _bg_rsleep_tick(PL*) -> w0 1 while the server has the player lie: once a tick in place of its own movement. Nothing here
; wakes it (g/network/remote/tick.rs tick_local_player_body)
FN _bg_rsleep_tick
    ADR x9, _bg_sleeping
    ldr w9, [x9]
    cbnz w9, 1f
    b _bg_sleep_tick                ; the dark clears
1:  ENTER
    mov x24, x0
    ADR x19, _lvl_main
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    BGA x20
    ADR x9, _bg_sleep_timer
    ldr w10, [x9]
    cmp w10, #100
    cinc w10, w10, lt
    str w10, [x9]
    ldr x23, [x20, #BG_BED]
    stp xzr, xzr, [x24, #PL_VEL]
    str xzr, [x24, #PL_VEL+16]
    str wzr, [x24, #PL_PITCH]
    str wzr, [x24, #PL_FALL]
    ldp q0, q1, [x24, #PL_POS]
    str q0, [x24, #PL_PREV]
    str d1, [x24, #PL_PREV+16]
    GET x23
    mov w21, w0
    BNISA w21, AbstractBed, 3f      ; no bed here: lies where it is
    mov x0, x23
    bl bg_bedy
    cbz w0, 3f
    fmov d8, d0
    GP w21, facing
    sub w9, w0, #DN
    ADR x10, Lbedyaw
    ldr s3, [x10, w9, uxtw #2]
    UNP x23
    scvtf d0, w1
    scvtf d2, w3
    fmov d4, #0.5
    fadd d0, d0, d4
    fadd d2, d2, d4
    fmov d1, d8
    bl bg_putat
3:  ldr s0, [x24, #PL_EYE]
    MOV32 w9, BED_EYE
    fmov s1, w9
    fsub s1, s1, s0
    fmov s2, #0.5
    fmadd s1, s1, s2, s0
    stp s1, s0, [x24, #PL_EYE]
    mov w0, #1
    LEAVE

; _bg_sleep_tick() -> w0 1 while the player sleeps: once a tick in place of the player's own movement, and no hands then.
; 0: go on as always. Wakes for a hit, for sneaking (IN_SNEAK in PL_INPUT), without a bed, by day, and skips the night
; after 100 ticks (g/runtime/sleep.rs tick_sleep)
FN _bg_sleep_tick
    ADR x9, _bg_sleeping
    ldr w10, [x9]
    ADR x11, _bg_sleep_timer
    ldr w12, [x11]
    cbnz w10, 2f
    cbz w12, 1f                     ; the usual case
    add w12, w12, #1
    cmp w12, #110
    csel w12, w12, wzr, lo
    str w12, [x11]
1:  mov w0, #0
    ret
2:  ENTER
    ADR x9, _ent_g
    ldp x24, x26, [x9, #G_PLAYER]
    ldr x19, [x9, #G_PLEVEL]
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    BGA x20
    cmp w12, #100
    cinc w22, w12, lt
    str w22, [x11]
    ; a hit: its red time starts anew
    ldr w9, [x26, #VT_HURTTIME]
    ldr w10, [x20, #BG_HURT]
    str w9, [x20, #BG_HURT]
    cmp w9, w10
    b.gt 7f
    ldr s0, [x26, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 7f
    ldr x23, [x20, #BG_BED]
    GET x23
    mov w21, w0
    BNISA w21, AbstractBed, 7f
    bl bg_isnight
    cbz w0, 6f
    ldr w9, [x24, #PL_INPUT]
    tst w9, #IN_SNEAK
    b.ne 6f
    ; stays where the bed puts him, the eyes sink into it
    mov x0, x23
    bl bg_bedy
    cbz w0, 3f
    fmov d1, d0
    UNP x23
    scvtf d0, w1
    scvtf d2, w3
    fmov d4, #0.5
    fadd d0, d0, d4
    fadd d2, d2, d4
    ldr s3, [x24, #PL_YAW]
    bl bg_putat
3:  ldr s0, [x24, #PL_EYE]
    MOV32 w9, BED_EYE
    fmov s1, w9
    fsub s1, s1, s0
    fmov s2, #0.5
    fmadd s1, s1, s2, s0
    stp s1, s0, [x24, #PL_EYE]
    cmp w22, #100
    b.lt 8f
    ADR x9, _bg_shared
    ldr w9, [x9]
    cbnz w9, 8f                     ; the others have a say
    mov x0, x19
    mov w1, #1
    mov w2, #1
    mov w3, #1
    bl _bg_morning
    cbz w0, 8f
6:  mov w0, #0
    bl _bg_wake
    b 8f
7:  mov w0, #1
    bl _bg_wake
8:  mov w0, #1
    LEAVE

; _bg_needed(w0 players) -> w0 how many of them have to sleep (g/network/lan_actions/sleep.rs sleepers_needed)
FN _bg_needed
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #BG_RSLEEPERS
    bl bg_rule
    cmp w0, #0
    csel w0, w0, wzr, gt
    ldr w9, [sp, #16]
    mov w10, #99
    umaddl x0, w9, w0, x10
    mov x10, #100
    udiv x0, x0, x10
    cmp x0, #1
    csinc x0, x0, xzr, hi
    ldp x29, x30, [sp], #32
    ret
; _bg_morning(LVL*, w1 players that are no spectators, w2 of them in bed, w3 of those for 100 ticks) -> w0 1: enough have
; slept, the night is over and the sky clear: everybody gets up now (enough_slept, tick_sleep)
FN _bg_morning
    ENTER
    mov x19, x0
    cmp w2, w3
    csel w20, w2, w3, lo
    mov w0, w1
    bl _bg_needed
    cmp w20, w0
    mov w0, #0
    b.lo 9f
    mov w0, #BG_RTIME
    bl bg_rule
    cbz w0, 4f
    ldr x9, [x19, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cmp x11, #0
    add x12, x11, x10
    csel x11, x12, x11, lt
    sub x9, x9, x11
    add x9, x9, x10
    str x9, [x19, #LVL_DAYTIME]
4:  mov w0, #BG_RWEATHER
    bl bg_rule
    cbz w0, 6f
    ldr s0, [x19, #LVL_RAIN]
    LF s1, 0.2
    fcmp s0, s1
    b.le 6f
    ADR x9, _save_ws
    str wzr, [x9, #WS_RAINING]
    str wzr, [x9, #WS_THUNDERING]
    stp wzr, wzr, [x9, #WS_RAINTIME]
6:  mov w0, #1
9:  LEAVE

; bg_isnight() -> w0 1 when beds let one sleep in the level x19 (bed_rule: the Overworld in the dark)
bg_isnight:
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _al_darken
    cmp w0, #4
    cset w0, hs
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; bg_rule(w0 BG_R...) -> w0 the value of that game rule. Leaf, x9, x10
bg_rule:
    BGA x9
    ldr w9, [x9, w0, uxtw]
    ADR x10, _sv_rules
    ldr w0, [x10, w9, uxtw #2]
    ret

; bg_isfree(w0 state) -> w0 1: one can come back to life in it (respawn_anchor.rs possible_to_respawn_in)
bg_isfree:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    BISA w0, AbstractBanner, 1f
    ldr w0, [sp, #16]
    BISA w0, Sign, 1f
    ldr w0, [sp, #16]
    BISA w0, BasePressurePlate, 1f
    ldr w0, [sp, #16]
    BISA w0, Liquid, 2f
    ldr w0, [sp, #16]
    STREC x9, w0
    ldr w9, [x9, #ST_FLAGS]
    tst w9, #SF_LEGACYSOLID
    cset w0, eq
    b 3f
2:  mov w0, #0
    b 3f
1:  mov w0, #1
3:  ldp x29, x30, [sp], #32
    ret

; _bg_respawn(PL*, const f64 world[3]) -> w0: 0 the player has no place of their own in this level, 1 they stand beside
; their bed or anchor or on the forced place, 2 that is gone: they are at the world's spawn now, whose chunks may still
; be missing. Once the chunk of VT_SPAWN is there, after dying (respawn_anchor.rs find_respawn_and_use,
; server_travel.rs resolve_server_respawn). An anchor loses a charge
; _bg_respawn_keep(the same): for somebody who comes out of the End and did not die: the anchor keeps its charge, no sound
; (server_travel.rs trip_respawn, consume false)
FN _bg_respawn_keep
    mov w2, #1
    b Lrespawn
FN _bg_respawn
    mov w2, #0
Lrespawn:
    ENTER 32
    str w2, [sp, #24]
    mov x24, x0
    mov x20, x1
    ADR x28, _bx
    ADR x9, _ent_g
    ldr x26, [x9, #G_PLAYER+8]
    ldr x19, [x9, #G_PLEVEL]
    cbz x19, 90f
    str x19, [x28, #BX_LVL]
    add x9, x26, #VT_SPAWN
    ldp w10, w11, [x9]
    ldp w12, w25, [x9, #8]
    cbz w25, 90f
    ldr w9, [x26, #VT_SPAWNDIM]
    ldr w13, [x19, #LVL_DIM]
    cmp w9, w13
    b.ne 90f
    PK x23, w10, w11, w12
    GET x23
    mov w21, w0
    BNEB w21, respawn_anchor, 3f
    ; an anchor
    ldr w9, [x19, #LVL_DIM]
    cmp w9, #1                      ; works in the Nether
    b.ne 80f
    GP w21, charges
    mov w22, w0
    cmp w25, #SPAWN_BLOCK
    ccmp w22, #0, #0, eq
    b.eq 80f
    mov w27, #1
1:  mov w25, #0
2:  ADR x9, bg_around
    and w10, w25, #7
    add x9, x9, w10, uxtw #1
    ldrsb w0, [x9]
    ldrsb w2, [x9, #1]
    lsr w10, w25, #3                ; level, lower, higher, on top
    cmp w10, #3
    csel w0, wzr, w0, eq
    csel w2, wzr, w2, eq
    ADR x9, Lrows
    ldrsb w4, [x9, w10, uxtw]
    stp w0, w2, [sp]
    UNP x23
    ldp w0, w9, [sp]
    add w0, w0, w1
    add w1, w2, w4
    add w2, w3, w9
    mov w3, w27
    bl bg_spot
    cbnz w0, 21f
    add w25, w25, #1
    cmp w25, #25
    b.lo 2b
    cbz w27, 80f
    mov w27, #0
    b 1b
21: stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr w9, [sp, #24]
    cbnz w9, 70f
    ldr w9, [x26, #VT_SPAWN+12]
    cmp w9, #SPAWN_BLOCK
    b.ne 22f
    sub w22, w22, #1
    SP w21, charges, w22
    mov x0, x23
    mov w1, w21
    bl _bx_set3
22: UNP x23                         ; heard at the block's corner (PlayerList.respawn)
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov s3, #1.0
    fmov s4, #1.0
    mov w0, #SX_deplete
    bl bg_snd
    b 70f
3:  BNISA w21, AbstractBed, 5f
    BISA w21, StrawBed, 5f
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 5f
    GP w21, facing
    mov w1, w0
    mov x0, x23
    ldr s0, [x26, #VT_SPAWNYAW]
    bl bg_bedside
    cbz w0, 80f
    stp d0, d1, [sp]
    str d2, [sp, #16]
70: mov x0, x23                     ; looking at it
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl bg_lookat
    fmov s3, s0
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl bg_putat
    mov w0, #1
    LEAVE
5:  ; no block of that kind: only a forced place holds, when a player fits in
    cmp w25, #SPAWN_BLOCK
    b.eq 80f
    mov w0, w21
    bl bg_isfree
    cbz w0, 80f
    GETI x23, DU
    bl bg_isfree
    cbz w0, 80f
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr d3, Ltenth2
    fadd d1, d1, d3
    ldr s3, [x26, #VT_SPAWNYAW]
    bl bg_putat
    ldr w9, [x26, #VT_SPAWNPITCH]
    str w9, [x24, #PL_PITCH]
    mov w0, #1
    LEAVE
80: str wzr, [x26, #VT_SPAWN+12]    ; forgotten
    CSTR x0, "block.minecraft.spawn.not_valid"
    bl bg_tell
    mov x0, x20
    mov x1, sp
    bl _gc_respawn_point
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldr s3, [x24, #PL_YAW]
    bl bg_putat
    mov w0, #2
    LEAVE
90: mov w0, #0
    LEAVE
.p2align 3
Ltenth2: .double 0.1
.section __TEXT,__const
Lrows: .byte 0, -1, 1, 1
.text
.p2align 2
; bg_tell(x0 translation key): a line in the chat (sendSystemMessage)
bg_tell:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lang_get
    ldr x9, [sp, #16]
    cmp x0, #0
    csel x0, x0, x9, ne
    mov w1, #1
    ldp x29, x30, [sp], #32
    b _bg_chat

; ================================================================ once at the start
; monsters that keep a player from sleeping are Monster.class (hc/mobs/ai.rs is_monster): the category without these
.section __TEXT,__const
Lnorest: .asciz "minecraft:slime"
    .asciz "minecraft:magma_cube"
    .asciz "minecraft:ghast"
    .asciz "minecraft:phantom"
    .asciz "minecraft:shulker"
    .asciz "minecraft:hoglin"
    .asciz "minecraft:ender_dragon"
    .asciz "minecraft:sulfur_cube"
    .byte 0
; what no piston moves (hw/piston_push.rs ignores_push); a marker of an armor stand is known by its size
Lnopush: .asciz "minecraft:marker"
    .asciz "minecraft:interaction"
    .asciz "minecraft:block_display"
    .asciz "minecraft:item_display"
    .asciz "minecraft:text_display"
    .asciz "minecraft:area_effect_cloud"
    .asciz "minecraft:ominous_item_spawner"
    .byte 0
; blocks nobody gets up in or on (EntityType.isBlockDangerous, stand_up.rs dangerous); fires and campfires by their tags
Lnowake: .asciz "minecraft:lava"
    .asciz "minecraft:magma_block"
    .asciz "minecraft:lava_cauldron"
    .asciz "minecraft:wither_rose"
    .asciz "minecraft:sweet_berry_bush"
    .asciz "minecraft:cactus"
    .asciz "minecraft:powder_snow"
    .byte 0
.text
.p2align 2
; bg_names(x0 list, x1 i32 out[], x2 find function)
bg_names:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    blr x21
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
9:  LEAVE
bg_betfind:
    mov x1, x0
    CSTR x0, "minecraft:block_entity_type"
    b _reg_find

; _bg_init(x0 SQ* the world's loot sequences, or 0 for the level's random) -> 0, or -1 without memory. After _blk_init,
; _ent_init, _be_init and whoever else fills _lvl_hooks, _save_hooks and _blk_fx: this fills the empty ones and puts
; itself before slot 5 of _lvl_hooks, slot 2 of _save_hooks and SPILL. Safe to call again.
FN _bg_init
    ENTER 16
    BGA x19
    str x0, [x19, #BG_SEQS]
    ADR x28, _bx
    ldr w9, [x19, #BG_READY]
    cbnz w9, 7f
    ADR x9, _place_limit_fn
    ADR x10, bg_toohigh
    str x10, [x9]
    bl _ent_init
    ADR x0, Ln_items
    ADR x1, bg_items
    ADR x2, _item_find
    bl bg_names
    ADR x0, Ln_sounds
    ADR x1, bg_snds
    ADR x2, _snd_find
    bl bg_names
    ADR x0, Ln_ents
    ADR x1, bg_ents
    ADR x2, _ent_find
    bl bg_names
    ADR x0, Ln_betypes
    ADR x1, bg_bet
    ADR x2, bg_betfind
    bl bg_names
    mov w0, #SEC_RECIPES
    mov x1, #0
    bl _pack_sec
    ADR x9, bg_recs
    str x0, [x9]
    ; entity types
    ADR x20, _ent_g
    ldr w21, [x20, #G_NTYPES]
    str w21, [x19, #BG_NT]
    mov w0, #1
    add w1, w21, #1
    bl _calloc
    cbz x0, 8f
    str x0, [x19, #BG_TYPES]
    mov x22, x0
    mov w0, #2
    CSTR x1, "minecraft:does_not_break_brittle_ice"
    bl _tag_find
    str w0, [sp]
    ldr x23, [x20, #G_TYPES]
    mov w24, #0
1:  cmp w24, w21
    b.hs 2f
    ldrb w9, [x23, #ET_CATEGORY]
    cmp w9, #0                      ; monster
    mov w9, #TY_REST
    csel w9, w9, wzr, eq
    strb w9, [x22, w24, uxtw]
    ldr w0, [x23, #ET_NAME]
    bl _pack_str
    CSTR x1, "minecart"
    bl _strstr
    cbz x0, 11f
    mov w9, #TY_CART
    strb w9, [x22, w24, uxtw]
11: ldr w0, [sp]
    mov w1, w24
    bl _tag_has
    cbz w0, 12f
    ldrb w9, [x22, w24, uxtw]
    orr w9, w9, #TY_NOICE
    strb w9, [x22, w24, uxtw]
12: add x23, x23, #ET_SIZE
    add w24, w24, #1
    b 1b
2:  ADR x23, Lnorest
21: ldrb w9, [x23]
    cbz w9, 22f
    mov x0, x23
    bl _ent_find
    tbnz w0, #31, 23f
    strb wzr, [x22, w0, uxtw]
23: mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    b 21b
22:
.macro TYB n, bit
    ENTT w9, \n
    tbnz w9, #31, 1f
    ldrb w10, [x22, w9, uxtw]
    orr w10, w10, #\bit
    strb w10, [x22, w9, uxtw]
1:
.endm
    TYB turtle, TY_TURTLE
    TYB bat, TY_IGNORES
    TYB arrow, TY_ARROW
    TYB spectral, TY_ARROW
    TYB trident, TY_ARROW
    TYB item, TY_ITEM
    ADR x23, Lnopush
24: ldrb w9, [x23]
    cbz w9, 26f
    mov x0, x23
    bl _ent_find
    tbnz w0, #31, 25f
    ldrb w9, [x22, w0, uxtw]
    orr w9, w9, #TY_STAY
    strb w9, [x22, w0, uxtw]
25: mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    b 24b
26:
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:block"
    bl _reg_find
    ADR x9, bg_dusttype
    str w0, [x9]
    CSTR x0, "minecraft:suspicious_gravel"
    bl _blk_find
    str w0, [x19, #BG_SUSGRAVEL]
    CSTR x0, "minecraft:sand"
    bl _blk_find
    DEFB w9, w0
    str w9, [x19, #BG_SAND]
    CSTR x0, "minecraft:gravel"
    bl _blk_find
    DEFB w9, w0
    str w9, [x19, #BG_GRAVEL]
    CSTR x0, "minecraft:end_portal"
    bl _blk_find
    DEFB w9, w0
    str w9, [x19, #BG_PORTAL]
    ADR x0, Ln_dyes
    ADR x1, bg_dyes
    ADR x2, _item_find
    bl bg_names
    ; blocks that feel an entity
    ldr w21, [x28, #BX_NB]
    mov w0, #1
    mov w1, w21
    bl _calloc
    cbz x0, 8f
    str x0, [x19, #BG_TOUCH]
    mov x22, x0
    mov w24, #0
3:  cmp w24, w21
    b.hs 6f
    DEFB w23, w24
    BISA w23, BasePressurePlate, 4f
    BISA w23, DetectorRail, 4f
    BEQB w23, tripwire, 4f
    BNISA w23, Button, 5f
    BEH x9, w23
    ldrb w9, [x9, #BH_FLAGS]
    tbz w9, #BF_ARROW, 5f
4:  mov w9, #1
    strb w9, [x22, w24, uxtw]
5:  BISA w23, RedStoneOre, 51f
    BISA w23, BrittleIce, 51f
    BNISA w23, TurtleEgg, 52f
51: ldrb w9, [x22, w24, uxtw]
    orr w9, w9, #4
    strb w9, [x22, w24, uxtw]
52: add w24, w24, #1
    b 3b
6:  ADR x23, Lnowake
61: ldrb w9, [x23]
    cbz w9, 62f
    mov x0, x23
    bl _blk_find
    tbnz w0, #31, 63f
    ldrb w9, [x22, w0, uxtw]
    orr w9, w9, #2
    strb w9, [x22, w0, uxtw]
63: mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    b 61b
62: CSTR x0, "advance_time"
    bl _rule_find
    str w0, [x19, #BG_RTIME]
    CSTR x0, "advance_weather"
    bl _rule_find
    str w0, [x19, #BG_RWEATHER]
    CSTR x0, "players_sleeping_percentage"
    bl _rule_find
    str w0, [x19, #BG_RSLEEPERS]
    mov w9, #1
    str w9, [x19, #BG_READY]
7:  ; hooks
.macro HOOK tab, n, f
    ADR x9, \tab
    ADR x10, \f
    str x10, [x9, #8*(\n)]
.endm
.macro FXH n, f
    HOOK _blk_fx, FX_\n, \f
.endm
    ADR x9, _blk_fx
    ldr x10, [x9, #8*FX_SPILL]
    ADR x11, bg_fspill
    cmp x10, x11
    b.eq 71f
    str x10, [x19, #BG_SPILL]
    str x11, [x9, #8*FX_SPILL]
71: ldr x10, [x9, #8*FX_ANALOG]
    ADR x11, bg_fanalog
    cmp x10, x11
    b.eq 72f
    str x10, [x19, #BG_ANALOG]
    str x11, [x9, #8*FX_ANALOG]
72: FXH ENTCOUNT, bg_fcount
    FXH TNT, bg_ftnt
    FXH ILOOT, bg_floot
    FXH DISPENSE, bg_fdispense
    FXH RAINAT, _wx_rain_at         ; weather.s: with the biome, so no rain in deserts and snow
    FXH SKYDARKEN, _al_darken
    FXH SUNANGLE, bg_fsun
    FXH SHULKER, bg_fshulker
    ADR x9, _blk_fx
    ldr x10, [x9, #8*FX_NOTIFY]
    cbnz x10, 73f                   ; boss.s and others stand before it and pass on to it
    FXH NOTIFY, bg_fnotify
73:
    FXH BESIGNAL, bg_fsignal
    FXH RECHECK, bg_frecheck
    FXH LECTERN, bg_flectern
    FXH PUSHENT, bg_fpush
    FXH BORDER, bg_fborder
    HOOK _lvl_hooks, 5, bg_benew
    HOOK _save_hooks, 2, bg_beload
    GOT x16, _grow_init             ; weak below: a plain bl would stay in this file
    blr x16
    GOT x16, _sculk_init
    blr x16
    GCALL _bu_init
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; Without grow.s in the build (it needs the world generator's modules) nothing grows into a tree
.macro WEAKRET name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
    ret
.endm
WEAKRET _grow_init
WEAKRET _grow_leave
WEAKRET _sculk_init                 ; and without sculk.s nothing listens
WEAKRET _sculk_note
WEAKRET _sculk_drop
WEAKRET _sculk_be_tick
WEAKRET _sculk_respond
WEAKRET _pt_po_block                ; and without particle.s no dust flies
WEAKRET _pt_type
WEAKRET _pt_add
; Answers of modules that are not there yet: nothing done, 0. Call them through GCALL: a call inside this file would
; reach the stub even when the other module has the function
.macro WEAKNO name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
    mov x0, #0
    ret
.endm
WEAKNO _srv_sign_held              ; serve.s
WEAKNO _cb_player                   ; cmdblock.s
WEAKNO _dlg_own                     ; dialog.s
WEAKNO _dlgui_show                  ; dialogui.s
WEAKNO _cb_tick                     ; cmdblock.s
WEAKNO _sulfur_reset                 ; sulfur.s: (BE*)
WEAKNO _sulfur_erupts
WEAKNO _pt_pot                      ; particle.s: (w1 x, y, z) its dust
WEAKNO _hghast_hatch                ; animal_water_ghast.s: (LVL*, x, y, z, w4 facing) -> EN*
WEAKNO _cb_signal
WEAKNO _cb_placed
WEAKNO _creak_signal                 ; creaking.s: (LVL*, x, y, z) -> what a comparator reads from a creaking heart
WEAKNO _creak_gone                   ; (LVL*, x, y, z, w4 state): one is no more
WEAKNO _sbk_placed                  ; strblock.s
WEAKNO _sbk_signal
WEAKNO _tb_changed
WEAKNO _tb_reset
WEAKNO _tb_signal
WEAKNO _sbk_leave
WEAKNO _gc_player                   ; gamecmd.s
WEAKNO _ui_sign                     ; screens.s: (LVL*, w1 x, w2 y, w3 z, w4 1 = the back) -> 1 when a sign without wax is there
WEAKNO _ui_opblock                  ; (LVL*, w1 x, w2 y, w3 z, w4 state): opens the edit screen of a command, structure or jigsaw
                                    ; block; the player is an operator in creative mode
WEAKNO _veh_cart_new                ; vehicle.s: (LVL*, w1 type, d0, d1, d2) -> EN*
WEAKNO _gear_set_chance             ; mobgear.s: (EN*, w1 slot, s0 chance)
WEAKNO _veh_chest                   ; (EN*, LVL*) -> 1 when a donkey, mule or llama took a chest
WEAKNO _animal_brush                ; animal_land.s: (EN*, LVL*) -> 1 when an armadillo gave a scute
WEAKNO _animal_shear                ; (EN*, LVL*) -> 1 when it was shorn
WEAKNO _cube_ignite                 ; animal_land_cube.s: (EN*) -> 1 when it was a sulfur cube with TNT, now lit
WEAKNO _cube_takes                  ; (EN*, w1 item) -> 1 when it is a sulfur cube that would swallow that
WEAKNO _cube_feed                   ; (EN*, const SK*): it does
WEAKNO _boss_shear                  ; boss.s: (EN*, const SK *shears) -> 1 when a snow golem lost its pumpkin
WEAKNO _animal_bee_ask              ; animal_land_bee.s, what a hive needs of a bee: signatures there
WEAKNO _animal_bee_left
WEAKNO _animal_bee_angry
WEAKNO _animal_bee_sedate
WEAKNO _animal_bees_anger
WEAKNO _trial_use_vault                ; trial.s
WEAKNO _gm_allowed                  ; gamemode.s
WEAKNO _gc_ent_get                  ; gamecmd.s
.globl _iu_egg_type
.weak_definition _iu_egg_type
.p2align 2
_iu_egg_type:                       ; itemuse.s: -2 only means that this one stands in for it
    mov w0, #-2
    ret
WEAKNO _stat_custom                 ; stats.s
WEAKNO _be_scatter                  ; blockent.s
WEAKNO _bu_init                     ; blkuse.s: shelves, conduits, a compass on a lodestone, the debug stick
WEAKNO _bu_shelf
WEAKNO _bu_conduit
WEAKNO _bu_lodestone
WEAKNO _bu_compasses
WEAKNO _bu_stick_use
WEAKNO _bu_stick_hit

; ================================================================ hooks of _blk_fx. Signatures: blk.inc
; FX_BORDER(LVL*, w1 x, w2 y, w3 z) -> w0 1 inside the world's border (border.s)
bg_fborder:
    mov w0, w1
    mov w1, w3
    b _bd_in
; bg_playerbox() -> d0-d5 and flags ne when the local player is in the level x0 and touches blocks. Keeps x0-x7
bg_playerbox:
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLAYER]
    cbz x10, 9f
    ldr x11, [x9, #G_PLEVEL]
    cmp x11, x0
    b.ne 9f
    ldr w11, [x9, #G_PFLAGS]
    tbnz w11, #0, 9f                ; EPF_SPECTATOR
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    LF s6, 0.3
    PLHEIGHT s7, x10
    fcvt d6, s6
    fcvt d7, s7
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    fsub d0, d0, d6
    fsub d2, d2, d6
    cmp x10, #0
    ret
9:  cmp xzr, xzr
    ret

; ENTCOUNT: LevelReader.getEntities for plates, rails, hooks and buttons (g/blocks/level_access.rs count_entities).
; Only the first COUNTMAX entities in the box are looked at: no plate asks for more than 150.
.set COUNTMAX, 256
bg_fcount:
    ENTER 48+8*COUNTMAX
    mov x19, x0
    mov w20, w1
    mov w21, #0
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    cmp w20, #1
    b.hi 1f
    bl bg_playerbox
    b.eq 1f
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 1f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    cinc w21, w21, gt
1:  mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #COUNTMAX
    bl _ent_in_box
    add x9, sp, #48
    BGA x10
    ldr x10, [x10, #BG_TYPES]
2:  cbz w0, 9f
    sub w0, w0, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #EN_TYPE]
    ldrb w12, [x10, w12, uxtw]
    tbnz w12, #0, 2b                ; TY_IGNORES
    cmp w20, #1
    b.lo 4f
    b.eq 3f
    sub w13, w20, #1                ; 2 arrows, 3 carts, 4 items: bits 1, 2, 3
    lsr w12, w12, w13
    tbz w12, #0, 2b
    b 4f
3:  ldr s0, [x11, #EN_MAXHP]        ; the living
    fcmp s0, #0.0
    b.le 2b
4:  add w21, w21, #1
    b 2b
9:  mov w0, w21
    LEAVE

bg_ftnt:                            ; TNT: the fuse is 80 ticks
    mov w4, #80
    mov w5, #0
    b _tnt_prime

; SUNANGLE: visual/sun_angle of timeline/day.json: 0 to 360 degrees from tick 6000 on, eased by the cubic bezier
; 0.362, 0.241, 0.638, 0.759 (hw/environment_timeline.rs Curve, solve_t). Leaf.
.section __TEXT,__const
.p2align 2
Lsunx: .float 0.172, -0.258, 1.086      ; a = 3 v1 - 3 v2 + 1, b = 3 v2 - 6 v1, c = 3 v1
Lsuny: .float -0.554, 0.831, 0.723
.text
.p2align 2
.macro CUBIC d, t, a, b, c              ; ((a t + b) t + c) t. Clobbers s7
    fmul s7, \a, \t
    fadd s7, s7, \b
    fmul s7, s7, \t
    fadd s7, s7, \c
    fmul \d, s7, \t
.endm
bg_fsun:
    ldr x9, [x0, #LVL_DAYTIME]
    mov x10, #6000
    sub x9, x9, x10
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    add x11, x9, x10
    csel x9, x11, x9, lt
    scvtf s0, x9
    LF s1, 24000.0
    fdiv s0, s0, s1                 ; x
    ADR x9, Lsunx
    ldp s1, s2, [x9]
    ldr s3, [x9, #8]
    fmov s4, s0                     ; t
    LF s16, 0.00001
    fmov s17, #0.25
    fmov s18, #3.0
    mov w10, #4
1:  CUBIC s5, s4, s1, s2, s3
    fsub s5, s5, s0
    fabs s6, s5
    fcmp s6, s16
    b.mi 2f
    fmul s6, s1, s18                ; the slope: (3 a t + 2 b) t + c
    fmul s6, s6, s4
    fadd s7, s2, s2
    fadd s6, s6, s7
    fmul s6, s6, s4
    fadd s6, s6, s3
    fdiv s5, s5, s6
    fmin s5, s5, s17
    fneg s7, s17
    fmax s5, s5, s7
    fsub s4, s4, s5
    subs w10, w10, #1
    b.ne 1b
2:  ADR x9, Lsuny
    ldp s1, s2, [x9]
    ldr s3, [x9, #8]
    CUBIC s0, s4, s1, s2, s3
    LF s1, 360.0
    fmul s0, s0, s1
    ret

bg_fshulker:                        ; SHULKER: how far the lid is up
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    add x0, sp, #16
    fmov s0, #1.0
    bl _entm_be_open
    ldp x29, x30, [sp], #32
    ret

; bg_viewslot(x0 P) -> x0 its entry in BG_VIEW or 0. Leaf, x9-x11
bg_viewslot:
    BGA x9
    add x9, x9, #BG_VIEW
    mov w10, #VIEWS
1:  ldr x11, [x9]
    cmp x11, x0
    b.eq 2f
    add x9, x9, #16
    subs w10, w10, #1
    b.ne 1b
    mov x0, #0
    ret
2:  mov x0, x9
    ret
; bg_viewers(x0 P) -> w0 how many look into it. P is never 0: y + 2048 is not
bg_viewers:
    stp x29, x30, [sp, #-16]!
    bl bg_viewslot
    cbz x0, 1f
    ldr w0, [x0, #8]
1:  ldp x29, x30, [sp], #16
    ret
; RECHECK: ContainerOpenersCounter.recheckOpeners: _bg_viewers told everything already, so before = now
bg_frecheck:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    PK x9, w1, w2, w3
    str x9, [sp, #16]
    bl _lvl_be
    cbz x0, 1f
    ldr x0, [sp, #16]
    bl bg_viewers
    orr w0, w0, w0, lsl #16
    b 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #32
    ret
; BESIGNAL: a trapped chest gives as many as look into it, a jukebox 15 while it plays, a test block what strblock.s says
bg_fsignal:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x28, [sp, #16]
    ADR x28, _bx
    str w4, [sp, #32]
    PK x9, w1, w2, w3
    str x9, [sp, #24]
    BISA w4, TrappedChest, 1f
    ldr w9, [sp, #32]
    BISA w9, Jukebox, 2f
    ldr x0, [x28, #BX_LVL]
    ldr x1, [sp, #24]
    ldr w2, [sp, #32]
    GCALL _tb_signal
    b 9f
1:  ldr x0, [sp, #24]
    bl bg_viewers
    mov w9, #15
    cmp w0, #15
    csel w0, w0, w9, lo
    b 9f
2:  ldr x0, [sp, #24]
    bl bg_playing
    cmp x0, #0
    mov w9, #15
    csel w0, w9, wzr, ne
9:  ldr x28, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; bg_center(x0 P) -> d0-d2 the middle of the block. w1-w3 too
bg_center:
    UNP x0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ret
; bg_roll(x0 P, w1 state, x2 cstr table, x3 const SK *tool or 0, x4 emit(ctx, const SK*), x5 ctx): rolls a loot table
; at a block of the level in _bx
bg_roll:
    ENTER LC_SIZE
    ADR x28, _bx
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    mov x0, sp
    bl _loot_ctx_init
    mov x0, x19
    bl bg_center
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    ldr x9, [x28, #BX_LVL]
    str x9, [sp, #LC_LEVEL]
    str w20, [sp, #LC_STATE]
    str x22, [sp, #LC_TOOL]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    BGA x9
    ldr x9, [x9, #BG_SEQS]
    str x9, [sp, #LC_SEQS]
    mov x0, x21
    bl _loot_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, sp
    mov x2, x23
    mov x3, x24
    bl _loot_run
9:  LEAVE
; bg_emitpop({P, w dir}*, const SK*): Block.popResource, popResourceFromFace
bg_emitpop:
    mov x4, x1
    ldr w5, [x0, #8]
    ldr x9, [x0]
    UNP x9
    ADR x0, _bx
    ldr x0, [x0, #BX_LVL]
    b _item_pop_stack
; ILOOT
bg_floot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    PK x0, w1, w2, w3
    str x0, [sp, #16]
    str w6, [sp, #24]
    mov w1, w4
    mov x2, x5
    mov x3, #0
    ADR x4, bg_emitpop
    add x5, sp, #16
    bl bg_roll
    ldp x29, x30, [sp], #32
    ret

; NOTIFY
.set PU_MAX, 64                      ; targets of one push
.set PU2_BOX, 48+8*PU_MAX+16         ; the added room, the targets, one's box
.set PU2_SIZE, (PU2_BOX+48+15)&~15
bg_fnotify:
    ENTER
    mov x19, x0
    ADR x28, _bx
    mov w20, w4
    PK x23, w1, w2, w3
    cmp w5, #NF_HATCH_TURTLES       ; by name: bg_pushup has the same numbers in between
    b.eq bg_fnturtles
    cmp w5, #NF_HATCH_FROGS
    b.eq bg_fnfrogs
    cmp w5, #NF_HATCH_SNIFFER
    b.eq bg_fnsniffer
    cmp w5, #NF_GHASTLING
    b.eq bg_fnghast
    cmp w5, #NF_BRUSHABLE
    b.eq bg_fnbrush
    cmp w5, #NF_PORTAL_MOB
    b.eq bg_fnportal
    cmp w5, #NF_PUSH_UP
    b.eq bg_pushup
    cmp w5, #NF_COMMAND
    b.eq 10f
    cmp w5, #NF_STRUCTURE
    b.eq 11f
    cmp w5, #NF_STRUCTURE_GO
    b.eq 12f
    cmp w5, #NF_TEST
    b.eq 13f
    cmp w5, #NF_TEST_TICK
    b.eq 16f
    cmp w5, #NF_SULFUR_RESET
    b.eq 14f
    cmp w5, #NF_SULFUR_ERUPT
    b.eq 15f
    cmp w5, #NF_SHRIEK
    b.ne 9f
    mov x0, x19
    mov x1, x23
    mov w2, w20
    GCALL _sculk_respond
9:  LEAVE
13: mov x0, x19                     ; beside a test block something changed
    mov x1, x23
    GCALL _tb_changed
    LEAVE
16: mov x0, x19                     ; its scheduled tick
    mov x1, x23
    mov w2, w20
    GCALL _tb_reset
    LEAVE
14: bl bg_beat                      ; potent sulfur has become dormant by its surroundings, or erupts
    GCALL _sulfur_reset
    LEAVE
15: bl bg_beat
    GCALL _sulfur_erupts
    LEAVE
bg_beat:                            ; (x19 LVL*, x23 P) -> x0 BE* or 0
    mov x0, x19
    UNP x23
    b _lvl_be
10: mov x0, x19                     ; a command block's scheduled tick
    mov x1, x23
    mov w2, w20
    GCALL _cb_tick
    LEAVE
11: UNP x23                         ; beside a structure block something changed. What that starts changes blocks: not
    mov x0, x19                     ; between the updates of others but with the block events, once
    BLKOF w4, w20
    mov w5, #0
    mov w6, #0
    bl _lvl_block_event
    LEAVE
12: mov x0, x19
    mov x1, x23
    GCALL _sbk_signal
    LEAVE
; Block.pushEntitiesUp (block_entity_push.rs, g/blocks/piston_push.rs push_entities_up): farmland, a path, mud, snow or a
; block that sculk replaces is about to become higher: who stands in what is added is lifted onto it, whatever is above.
; All of these are as wide as the block and become a whole one, only snow grows by an eighth. The frame is bg_fnotify's
bg_pushup:
    UNP x23
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w20
    sub sp, sp, #PU2_SIZE
    mov x0, sp
    bl _block_boxes
    UNP x23
    scvtf d9, w2                    ; how high it was
    mov x9, sp
1:  cbz w0, 2f
    ldr d0, [x9, #32]
    fmaxnm d9, d9, d0
    add x9, x9, #48
    sub w0, w0, #1
    b 1b
2:  scvtf d8, w2
    fmov d0, #1.0
    fadd d8, d8, d0                 ; and will be
    BNEB w20, snow, 3f
    fmov d0, #0.125
    fadd d8, d9, d0
3:  fcmp d9, d8
    b.ge 8f
    scvtf d0, w1
    scvtf d2, w3
    fmov d3, #1.0
    fadd d4, d0, d3
    fadd d5, d2, d3
    stp d0, d9, [sp]
    stp d2, d4, [sp, #16]
    stp d8, d5, [sp, #32]
    mov x1, sp
    add x25, sp, #48
    bl bg_targets
4:  cbz w27, 8f
    sub w27, w27, #1
    ldr x24, [x25], #8
    add x9, sp, #PU2_BOX
    bl bg_targetbox
    cbz w0, 4b
    add x0, sp, #PU2_BOX
    mov x1, sp
    bl bg_meets
    cbz w0, 4b
    ldr d0, [sp, #PU2_BOX+8]
    fsub d0, d8, d0
    cbz x24, 5f
    ldr d1, [x24, #EN_POS+8]
    fadd d1, d1, d0
    str d1, [x24, #EN_POS+8]
    b 4b
5:  ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr d1, [x9, #PL_POS+8]
    fadd d1, d1, d0
    str d1, [x9, #PL_POS+8]
    b 4b
8:  LEAVE
bg_fnturtles:
1:  ; one young turtle per egg (g/mobs/creatures/mod.rs hatch_turtles). animal_land_turtle.s keeps where it appears as its home
    GP w20, eggs
    mov w21, w0
    mov w22, #0
2:  cmp w22, w21
    b.ge 9b
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    ldr d3, Lp3
    ldr d4, Lp2
    scvtf d5, w22
    fadd d0, d0, d3
    fmadd d0, d5, d4, d0
    fadd d2, d2, d3
    ENTT w1, turtle
    mov x0, x19
    bl _ent_spawn
    cbz x0, 9b
    mov w1, #-24000
    bl bg_baby
    add w22, w22, #1
    b 2b
bg_fnfrogs:
3:  ; frogspawn: two to five tadpoles (game.rs "hatch")
    UNP x23
    mov w0, #SX_frogs
    bl bg_sndb
    add x0, x19, #LVL_RNG
    mov w1, #4
    bl _lr_bound
    add w21, w0, #2
4:  cbz w21, 9b
    sub w21, w21, #1
    add x0, x19, #LVL_RNG
    bl _lr_float
    fcvt d8, s0
    add x0, x19, #LVL_RNG
    bl _lr_float
    fcvt d2, s0
    ldr d4, Lp6
    ldr d5, Lp2
    fmadd d8, d8, d4, d5
    fmadd d2, d2, d4, d5
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d3, w3
    fmov d4, #0.5
    fadd d0, d0, d8
    fsub d1, d1, d4
    fadd d2, d2, d3
    ENTT w1, tadpole
    mov x0, x19
    bl _ent_spawn
    b 4b
bg_fnsniffer:
5:  ; a snifflet (g/mobs/sniffers.rs hatch_sniffer)
    mov x0, x23
    bl bg_center
    ENTT w1, sniffer
    mov x0, x19
    bl _ent_spawn
    cbz x0, 9b
    mov x21, x0
    MOV32 w1, 0xffff4480            ; -48000: twice as long as others
    bl bg_baby
    mov x0, x21
    bl bg_turn
    b 9b
bg_fnghast:                     ; a dried ghast in water became a ghastling, which faces as it did
    GP w20, facing
    mov w4, w0
    GOTO3 x23
    GCALL _hghast_hatch
    b 9b
bg_fnbrush:
    mov x0, x23
    bl bg_brushtick
    b 9b
bg_fnportal:
    mov x0, x23
    bl bg_portalmob
    b 9b
.p2align 3
Lp3: .double 0.3
Lp2: .double 0.2
Lp6: .double 0.6
; bg_turn(x0 EN*): facing anywhere, drawn from the random of the level x19
bg_turn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x0, x19, #LVL_RNG
    bl _lr_float
    LF s1, 360.0
    LF s2, 180.0
    fmul s0, s0, s1
    fsub s0, s0, s2
    ldr x0, [sp, #16]
    str s0, [x0, #EN_YAW]
    str s0, [x0, #EN_PYAW]
    str s0, [x0, #EN_HEADYAW]
    str s0, [x0, #EN_PHEADYAW]
    str s0, [x0, #EN_BODYYAW]
    str s0, [x0, #EN_PBODYYAW]
    ldp x29, x30, [sp], #32
    ret

; bg_baby(x0 EN*, w1 age below 0): a young one. passive.s and the other animals' modules keep the age of their own; the
; rest only gets the flag and half the size (LivingEntity.getAgeScale) and stays young
bg_baby:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr w0, [x0, #EN_TYPE]
    bl _passive_owns
    mov w9, w0
    ldp x0, x1, [sp, #16]
    cbz w9, 1f
    ldp x29, x30, [sp], #32
    b _passive_set_age
1:  ldr w0, [x0, #EN_TYPE]
    GCALL _animal_ops_of
    mov x9, x0
    ldp x0, x1, [sp, #16]
    cbz x9, 2f
    ldr x9, [x9, #AO_SETAGE]
    cbz x9, 2f
    ldp x29, x30, [sp], #32
    br x9
2:  ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x0, #EN_FLAGS]
    ldp s0, s1, [x0, #EN_WIDTH]
    fmov s2, #0.5
    fmul s0, s0, s2
    fmul s1, s1, s2
    LF s3, 0.85                     ; eyes at 85 % of the height, EntityDimensions.scalable
    fmul s2, s1, s3
    ldp x29, x30, [sp], #32
    b _ent_set_size

; NF_PORTAL_MOB with x19 LVL*, x0 P: a zombified piglin steps out of a nether portal
; (g/blocks/nether_portal.rs portal_spawn). Its ambient sound and its own portal cooldown are missing.
bg_portalmob:
    ENTER
    mov x23, x0
    mov x0, x19
    bl bg_playerbox
    b.eq 9f
    ; the player at most 128 from the middle of the chunk
    UNP x23
    asr w1, w1, #4
    asr w3, w3, #4
    lsl w1, w1, #4
    lsl w3, w3, #4
    add w1, w1, #8
    add w3, w3, #8
    scvtf d3, w1
    scvtf d4, w3
    ldr d0, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    fsub d0, d0, d3
    fsub d2, d2, d4
    fmul d0, d0, d0
    fmadd d0, d2, d2, d0
    mov w9, #16384
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
1:  GET x23                         ; down to what the portal stands on
    mov w20, w0
    BNEB w20, nether_portal, 2f
    NBI x23, x23, DD
    b 1b
2:  bl _spawn_state_table
    cmp w20, w1
    b.hs 9f
    ldr x9, [x0, w20, uxtw #3]
    tbz x9, #SPAWN_VALID, 9f
    UNP x23
    add w2, w2, #1
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ENTT w1, piglin
    mov w2, #SPAWN_STRUCTURE
    bl bg_spawn
9:  LEAVE

; ================================================================ lists of places: {entries, u32 n, u32 room}, an entry
; is {P, u64 value}. Their order does not matter.
; bg_listfind(x0 list, x1 P) -> x0 entry or 0. Leaf, x9-x11
bg_listfind:
    ldr x9, [x0]
    ldr w10, [x0, #8]
1:  cbz w10, 2f
    ldr x11, [x9], #16
    sub w10, w10, #1
    cmp x11, x1
    b.ne 1b
    sub x0, x9, #16
    ret
2:  mov x0, #0
    ret
; bg_listadd(x0 list, x1 P, x2 value): the value of a P that is already there changes
bg_listadd:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    bl bg_listfind
    cbnz x0, 2f
    ldr x9, [sp, #16]
    ldp w10, w11, [x9, #8]
    cmp w10, w11
    b.lo 1f
    lsl w11, w11, #1
    mov w12, #16
    cmp w11, w12
    csel w11, w11, w12, hi
    str w11, [sp, #40]
    ldr x0, [x9]
    lsl x1, x11, #4
    bl _realloc
    cbz x0, 9f                      ; no memory: forgotten
    ldr x9, [sp, #16]
    ldr w11, [sp, #40]
    str x0, [x9]
    str w11, [x9, #12]
    ldr w10, [x9, #8]
1:  ldr x0, [x9]
    add x0, x0, x10, lsl #4
    add w10, w10, #1
    str w10, [x9, #8]
2:  ldp x1, x2, [sp, #24]
    stp x1, x2, [x0]
9:  ldp x29, x30, [sp], #48
    ret
; bg_listdel(x0 list, x1 P) -> w0 1 when it was there. The last entry takes its place
bg_listdel:
    str x30, [sp, #-16]!
    mov x12, x0
    bl bg_listfind
    cbz x0, 1f
    ldr x9, [x12]
    ldr w10, [x12, #8]
    sub w10, w10, #1
    str w10, [x12, #8]
    add x9, x9, x10, lsl #4
    ldp x10, x11, [x9]
    stp x10, x11, [x0]
    mov w0, #1
1:  ldr x30, [sp], #16
    ret
; bg_playing(x0 P) -> x0 its entry while the jukebox there plays, else 0. Leaf
bg_playing:
    mov x1, x0
    BGA x0
    add x0, x0, #BG_JUK
    b bg_listfind

; bg_note(x0 BE*, x1 LVL*, x2 P): the tick asks for daylight detectors by this list
bg_note:
    ldr w9, [x0, #BE_TYPE]
    ADR x10, bg_bet
    ldr w10, [x10, #4*BX2_daylight]
    cmp w9, w10
    b.ne 1f
    mov x9, x1
    BGA x0
    add x0, x0, #BG_DET
    mov x1, x2
    mov x2, x9
    b bg_listadd
1:  GOT x16, _sculk_note
    br x16
; slot 5 of _lvl_hooks: a new block entity
bg_benew:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    PK x9, w1, w2, w3
    stp x0, x9, [sp, #16]
    bl _be_create
    str x0, [sp, #32]
    cbz x0, 1f
    ldp x1, x2, [sp, #16]
    bl bg_note
1:  ldr x0, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; slot 2 of _save_hooks: one from a loaded chunk
bg_beload:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _lvl_be_add
    cbz w0, 1f
    ldp x1, x0, [sp, #16]
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    PK x2, w9, w10, w11
    bl bg_note
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ block entities that are only saved data (BE_KIND 0)
; bg_rawview(x0 NV *out, x1 const BE*) -> w0 1, 0 when it holds nothing. Leaf, x9-x11
bg_rawview:
    ldr w9, [x1, #BE_KIND]
    ldr x10, [x1, #BE_RAW]
    cmp w9, #0
    ccmp x10, #0, #4, eq
    b.eq 1f
    ldr w9, [x10], #8
    add x11, x10, x9
    stp x10, x11, [x0, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x0, #NV_TYPE]
    stp wzr, wzr, [x0, #NV_ELEM]
    str xzr, [x0, #NV_KEY]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; bg_rawget(x0 NV *out, x1 const BE*, x2 key) -> w0 type or 0
FN _bg_rawget
bg_rawget:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    add x0, sp, #32
    bl bg_rawview
    cbz w0, 1f
    ldp x0, x2, [sp, #16]
    add x1, sp, #32
    bl _nbtr_get
1:  ldp x29, x30, [sp], #80
    ret
; bg_rawedit(x0 BE*, x1 keys to leave out: strings after one another and an empty one, x2 fn(NW*, x1 ctx) that writes
; new entries or 0, x3 ctx): changes the saved data; everything else in it stays as it is. _bg_rawput does not mark the
; chunk as changed: for a chunk that is just being saved
bg_rawedit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _bg_rawput
    ldr x0, [sp, #16]
    bl _lvl_be_changed
    ldp x29, x30, [sp], #32
    ret
FN _bg_rawput
    ENTER 160                       ; NW, NI at 32, root at 64, entry at 112
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #64
    mov x1, x19
    bl bg_rawview
    cbz w0, 5f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_iter
1:  add x0, sp, #32
    add x1, sp, #112
    bl _nbtr_next
    cbz w0, 5f
    mov x23, x20
2:  ldrb w9, [x23]
    cbz w9, 4f
    mov x0, x23
    bl _strlen
    mov x24, x0
    ldr w9, [sp, #112+NV_KEYLEN]
    cmp w9, w24
    b.ne 3f
    ldr x0, [sp, #112+NV_KEY]
    mov x1, x23
    mov x2, x24
    bl _memcmp
    cbz w0, 1b
3:  add x23, x23, x24
    add x23, x23, #1
    b 2b
4:  mov x0, sp
    add x1, sp, #112
    bl _save_entry
    b 1b
5:  cbz x21, 6f
    mov x0, sp
    mov x1, x22
    blr x21
6:  mov x0, sp
    bl _nbtw_end
    ; without the root's type and empty name
    ldp x20, x21, [sp, #NW_BUF]
    sub x21, x21, #3
    add x0, x21, #8
    bl _rt_alloc
    mov x22, x0
    stp w21, wzr, [x0], #8
    add x1, x20, #3
    mov x2, x21
    bl _memcpy
    ldr x0, [x19, #BE_RAW]
    str x22, [x19, #BE_RAW]
    cbz x0, 7f
    bl _rt_free
7:  mov x0, sp
    bl _nbtw_free
    LEAVE
; bg_rawitem(x0 SK *out, x1 const BE*, x2 key) -> w0 1, 0 and an empty stack: an item stored under a key
bg_rawitem:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x0, [sp, #16]
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    add x0, sp, #32
    bl bg_rawget
    cmp w0, #TAG_COMPOUND
    mov w0, #0
    b.ne 1f
    ldr x0, [sp, #16]
    add x1, sp, #32
    bl _item_nbt_read
1:  ldp x29, x30, [sp], #80
    ret

; bg_rawdrop(x0 BE*, x1 {P, w -1}*): what is stored in it falls out
.section __TEXT,__const
Lheld: .asciz "RecordItem"
    .asciz "Book"
    .asciz "item"
    .byte 0
.text
.p2align 2
bg_rawdrop:
    ENTER 128                       ; SK, NV at 32, NI at 80
    mov x19, x0
    mov x20, x1
    ADR x21, Lheld
1:  ldrb w9, [x21]
    cbz w9, 3f
    mov x0, sp
    mov x1, x19
    mov x2, x21
    bl bg_rawitem
    cbz w0, 2f
    mov x0, x20
    mov x1, sp
    bl bg_emitpop
    mov x0, sp
    bl _item_clear
2:  mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 1b
3:  add x0, sp, #32
    mov x1, x19
    CSTR x2, "Items"
    bl bg_rawget
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #80
    add x1, sp, #32
    bl _nbtr_iter
4:  add x0, sp, #80
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 4b
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    add x1, sp, #32
    bl _item_nbt_read
    cbz w0, 4b
    mov x0, x20
    mov x1, sp
    bl bg_emitpop
    mov x0, sp
    bl _item_clear
    b 4b
9:  LEAVE

; SPILL: before the hook that was there (containers of blockent.s): the items of the others, and a song stops
bg_fspill:
    ENTER 16
    ADR x28, _bx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w24, w4
    mov w25, w5
    mov w26, #0
    PK x23, w1, w2, w3
    mov w9, #-1
    str x23, [sp]
    str w9, [sp, #8]
    bl _lvl_be
    cbz x0, 2f
    mov x27, x0
    mov x1, x23
    bl bg_keep
    BNISA w24, Beehive, 13f
    mov x0, x27
    mov w1, w24
    bl bg_hvspill
13: BNISA w24, SculkShrieker, 14f       ; one that goes while it shrieks answers now (SculkShriekerBlockEntity.preRemoveSideEffects)
    str x19, [x28, #BX_LVL]
    GP w24, shrieking
    cbz w0, 14f
    mov x0, x19
    mov x1, x23
    mov w2, w24
    GCALL _sculk_respond
14: BNISA w24, CreakingHeart, 15f       ; its creaking goes with it (CreakingHeartBlockEntity.preRemoveSideEffects, onExplosionHit)
    str x19, [x28, #BX_LVL]
    mov x0, x19
    UNP x23
    mov w4, w24
    GCALL _creak_gone
15: ; a shulker box keeps its items: they are in the component now
    ADR x9, _bg_boxes
    ldr w9, [x9]
    cbz w9, 12f
    BNISA w24, ShulkerBox, 12f
    ldr w9, [x27, #BE_NITEMS]
    str w9, [sp, #12]
11: ldr w9, [sp, #12]
    cbz w9, 12f
    sub w9, w9, #1
    str w9, [sp, #12]
    add x0, x27, #BE_ITEMS
    add x0, x0, x9, lsl #5
    bl _item_clear
    b 11b
12: cbz w25, 2f
    BISA w24, Brushable, 2f         ; what is buried is lost
    mov x0, x27
    mov x1, sp
    bl bg_rawdrop
2:  BGA x0
    add x0, x0, #BG_JUK
    mov x1, x23
    bl bg_listdel
    cbz w0, 3f
    mov w26, #1
    mov x0, x23
    mov w1, #1011
    mov w2, #0
    bl _bx_levent
3:  BGA x9
    ldr x9, [x9, #BG_SPILL]
    cbz x9, 4f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w24
    mov w5, w25
    blr x9
    orr w26, w26, w0
4:  mov w0, w26
    LEAVE

; LECTERN: LecternBlockEntity.getRedstoneSignal: 1 to 15 with the page
bg_flectern:
    ENTER 128                       ; SK, NV at 32, NV at 80
    mov w20, #0
    bl _lvl_be
    cbz x0, 9f
    mov x19, x0
    mov x0, sp
    mov x1, x19
    CSTR x2, "Book"
    bl bg_rawitem
    cbz w0, 9f
    mov w20, #15                    ; one page: the last one
    mov x0, sp
    bl bg_pages
    cmp w0, #1
    b.le 8f
    mov w21, w0
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "Page"
    bl bg_rawget
    cbz w0, 1f
    add x0, sp, #32
    bl _nbtr_int
1:  sub w9, w21, #1
    cmp w0, #0
    csel w0, w0, wzr, gt
    cmp w0, w9
    csel w0, w0, w9, lt
    scvtf s0, w0
    scvtf s1, w9
    fdiv s0, s0, s1
    fmov s1, #14.0
    fmul s0, s0, s1
    fcvtms w9, s0
    add w20, w9, #1
8:  mov x0, sp
    bl _item_clear
9:  mov w0, w20
    LEAVE
; bg_pages(x0 const SK *book) -> w0 its pages
bg_pages:
    ENTER 96                        ; NV, NV
    mov x19, x0
    mov x0, x19
    CSTR x1, "minecraft:written_book_content"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:writable_book_content"
    mov x2, sp
    bl _item_comp_get
1:  cmp w0, #TAG_COMPOUND
    mov w0, #0
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "pages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    mov w0, #0
    b.ne 9f
    ldr w0, [sp, #48+NV_COUNT]
9:  LEAVE

; ================================================================ beehives (hc/beehive.rs, g/mobs/beehives.rs)
; The bees of a hive stay in its saved data ("bees", "flower_pos"), so saving, pistons, items and generated nests need
; nothing of their own. The second word of BE_RAW is 0 when the data is new; once it was read it is 1 and the block
; entity's own bytes say where each bee's ticks are: they are counted up in place.
.set HV_MAX, 4                      ; bees that get older at the same time; a hive takes three, commands may put in more
.set HV_N, 64                       ; u32 bees
.set HV_TICK, 68                    ; u32[HV_MAX] offset of the big-endian ticks_in_hive from BE_RAW
.set HV_MIN, 96                     ; i32[HV_MAX] min_ticks_in_hive. 88 stays 0: _be_furnace_xp looks there without asking the kind
.set HV_FULL, 3
; HX: a hive that lets bees out
.set HX_P, 0
.set HX_BE, 8                       ; BE*, or a copy of one that is gone
.set HX_STATE, 16                   ; u32
.set HX_STATUS, 20                  ; u32 HX_*
.set HX_HONEY, 24                   ; i32 honey level as it began, -1 = leave it alone
.set HX_FRONT, 28                   ; i32 -1 not asked yet, 0 free, 1 a block with a collision shape in front
.set HX_HASFL, 32                   ; u32
.set HX_FL, 36                      ; i32[3] flower_pos
.set HX_SIZE, 48
.set HX_TIMEUP, 0                   ; honey is delivered when it has nectar, else just let out
.set HX_LETOUT, 1                   ; BEE_RELEASED
.set HX_EMERGENCY, 2                ; at night, in the rain and with a blocked front too
; HW: what bg_hvlist writes
.set HW_BE, 0
.set HW_GONE, 8                     ; u64 bits of the bees that are left out
.set HW_NEW, 16                     ; const NV* saved data of one that comes in, or 0
.set HW_FL, 24                      ; const i32[3] or 0: write flower_pos
.set HW_NECTAR, 32                  ; u32
.set HW_SIZE, 40
.set HV_LIST, 64                    ; bees let out at once
.zerofill __DATA,__bss,bg_hvon,4,2  ; u32 1 = _be_tick calls _bg_be_tick: before that no bee goes in, it would never come out
.zerofill __DATA,__bss,bg_hvtag,4,2 ; tag beehive_inhabitors + 1, 0 = not looked up
.zerofill __DATA,__bss,bg_hvgone,256,3  ; a BE with place, state, level and data of the last hive with bees that was removed
.set HG_TIME, 248                   ; i64 when
.comm _xpl_blast, 4, 2              ; explode.s: while a blast takes blocks away 1, | 2 when it lets bees out
.section __TEXT,__const
Lhvbees: .asciz "bees"
    .byte 0
Lhvboth: .asciz "bees"
    .asciz "flower_pos"
    .byte 0
Lhvignored:                         ; BeehiveBlockEntity.IGNORED_BEE_TAGS
    .irp k, Air, drop_chances, equipment, Brain, CanPickUpLoot, DeathTime, fall_distance, FallFlying, Fire, HurtTime, LeftHanded, Motion
    .asciz "\k"
    .endr
    .irp k, NoGravity, OnGround, PortalCooldown, Pos, Rotation, sleeping_pos, CannotEnterHiveTicks, TicksSincePollination
    .asciz "\k"
    .endr
    .irp k, CropsGrownSincePollination, hive_pos, Passengers, leash, UUID
    .asciz "\k"
    .endr
    .byte 0
.text
.p2align 2
; _bg_be_tick(BE*): from _be_tick for every block entity that is only saved data. Those that do nothing return at once
FN _bg_be_tick
    ADR x11, bg_hvon
    mov w12, #1
    str w12, [x11]
    ldr w9, [x0, #BE_TYPE]
    ADR x10, bg_bet+4*BX2_hive
    ldr w12, [x10]
    cmp w9, w12
    b.eq bg_hvtick
    ldr w10, [x10, #4*(BX2_camp-BX2_hive)]
    cmp w9, w10
    b.eq bg_camptick
    ADR x10, bg_bet
    ldr w10, [x10, #4*BX2_conduit]
    cmp w9, w10
    b.eq 1f
    GOT x16, _sculk_be_tick
    br x16
1:  GOT x16, _bu_conduit
    br x16
; ---------------------------------------------------------------- campfires (g/blocks/campfire.rs, hr/containers.rs Campfire)
.set BECF_DONE, 64                  ; i32[4] ticks cooked, as in blockent.s
.set BECF_TIME, 80                  ; i32[4] ticks it takes
; bg_camptick(x0 BE*): cookTick of a lit one, cooldownTick of another. An empty one that is lit and one that went cold return at once
bg_camptick:
    ldr w9, [x0, #BE_NITEMS]
    cmp w9, #4
    b.lo 1f
    ldr w9, [x0, #BE_ITEMS+SK_COUNT]
    ldr w10, [x0, #BE_ITEMS+SK_SIZE+SK_COUNT]
    ldr w11, [x0, #BE_ITEMS+2*SK_SIZE+SK_COUNT]
    ldr w12, [x0, #BE_ITEMS+3*SK_SIZE+SK_COUNT]
    orr w9, w9, w10
    orr w11, w11, w12
    orr w9, w9, w11
    ldp x10, x11, [x0, #BECF_DONE]
    orr x10, x10, x11
    orr x10, x10, x9                ; no food and nothing warm
    cbz x10, 1f
    ldr x10, [x0, #BE_LEVEL]
    ldr w10, [x10, #LVL_AUTH]
    cbnz w10, 2f
1:  ret
2:  ENTER SK_SIZE                   ; SK what comes off
    mov x20, x0
    mov w24, w9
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
    ldr w26, [x20, #BE_STATE]
    BNISA w26, Campfire, 9f
    GP w26, lit
    cmp w0, #1
    b.eq 4f
    ; cooldownTick: two back, not below 0 nor above the whole time
    mov w21, #0
    mov w22, #0
    add x9, x20, #BECF_DONE
3:  ldr w10, [x9]
    cmp w10, #0
    b.le 31f
    mov w22, #1
    ldr w11, [x9, #BECF_TIME-BECF_DONE]
    subs w10, w10, #2
    csel w10, w10, wzr, gt
    cmp w10, w11
    csel w10, w10, w11, lt
    str w10, [x9]
31: add x9, x9, #4
    add w21, w21, #1
    cmp w21, #4
    b.lo 3b
    cbz w22, 9f
    b 8f
    ; cookTick: all four go on, then what is done comes off
4:  cbz w24, 9f
    mov w21, #0
    mov w22, #0                     ; bits of what is done
5:  add x9, x20, x21, lsl #5
    ldr w10, [x9, #BE_ITEMS+SK_COUNT]
    cmp w10, #0
    b.le 51f
    add x9, x20, w21, uxtw #2
    ldr w10, [x9, #BECF_DONE]
    ldr w11, [x9, #BECF_TIME]
    add w10, w10, #1
    str w10, [x9, #BECF_DONE]
    cmp w10, w11
    cset w10, ge
    lsl w10, w10, w21
    orr w22, w22, w10
51: add w21, w21, #1
    cmp w21, #4
    b.lo 5b
    mov w21, #0
6:  lsr w9, w22, w21
    cbz w9, 8f
    tbz w9, #0, 7f
    add x25, x20, x21, lsl #5
    add x25, x25, #BE_ITEMS
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w0, #RT_CAMPFIRE
    mov x1, x25
    bl _recipe_cook
    tbnz w0, #31, 61f
    mov x1, sp
    bl _recipe_result
    cbnz w0, 62f
61: mov x0, sp                      ; no recipe takes it any more: it comes off as it is
    mov x1, x25
    bl _item_copy
62: mov x0, x25
    bl _item_clear
    GOTO3 x23
    mov x4, sp
    GCALL _be_scatter
    mov x0, sp
    bl _item_clear
    GEV0 x23, block_change, w26
7:  add w21, w21, #1
    b 6b
8:  mov x0, x20                     ; BlockEntity.setChanged
    bl _lvl_be_changed
9:  LEAVE
; bg_hvview(x0 BE*) -> w0 bees in it. One that cannot be read makes the whole list worth nothing (Beehive.from_nbt)
bg_hvview:
    ldr x9, [x0, #BE_RAW]
    cbz x9, 1f
    ldr w10, [x9, #4]
    cbz w10, 2f
    ldr w0, [x0, #HV_N]
    ret
1:  mov w0, #0
    ret
2:  ENTER 32+4*NV_SIZE              ; NI, list at 32, bee at 80, values at 128 and 176
    mov x19, x0
    mov x21, x9
    mov w9, #1
    str w9, [x21, #4]
    str wzr, [x19, #HV_N]
    add x0, sp, #32
    mov x1, x19
    ADR x2, Lhvbees
    bl bg_rawget
    cmp w0, #TAG_LIST
    b.ne 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
    mov w20, #0
3:  mov x0, sp
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "entity_data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #176
    add x1, sp, #128
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "ticks_in_hive"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 9f
    add x0, sp, #176
    add x1, sp, #80
    CSTR x2, "min_ticks_in_hive"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 9f
    cmp w20, #HV_MAX
    b.hs 4f
    add x0, sp, #176
    bl _nbtr_int
    add x22, x19, w20, uxtw #2
    str w0, [x22, #HV_MIN]
    ldr x9, [sp, #128+NV_PTR]
    sub x9, x9, x21
    str w9, [x22, #HV_TICK]
4:  add w20, w20, #1
    b 3b
8:  str w20, [x19, #HV_N]
9:  ldr w0, [x19, #HV_N]
    LEAVE
; bg_hvbee(x0 NV *out, x1 const BE*, w2 number) -> w0 1: that entry of its list
bg_hvbee:
    ENTER 32+NV_SIZE
    mov x19, x0
    mov w20, w2
    add x0, sp, #32
    ADR x2, Lhvbees
    bl bg_rawget
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    mov x1, x19
    bl _nbtr_next
    cbz w0, 2f
    subs w20, w20, #1
    b.ge 1b
    mov w0, #1
2:  LEAVE
; bg_hvcopy(x0 NW*, x1 const NV *compound): its entries without the ignored tags (strip_ignored)
bg_hvcopy:
    ENTER 32+NV_SIZE
    mov x19, x0
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #32
    ADR x1, Lhvignored
    bl bg_keyin
    cbnz w0, 1b
    mov x0, x19
    add x1, sp, #32
    bl _save_entry
    b 1b
9:  LEAVE
; bg_hvlist(x0 NW*, x1 const HW*): the new "bees", for bg_rawedit
bg_hvlist:
    ENTER 32+2*NV_SIZE
    mov x19, x0
    mov x20, x1
    ldr x0, [x20, #HW_BE]
    bl bg_hvview
    mov w21, w0
    ; how many stay
    ldr x22, [x20, #HW_GONE]
    fmov d0, x22
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w9, s0
    sub w3, w21, w9
    ldr x9, [x20, #HW_NEW]
    cmp x9, #0
    cinc w3, w3, ne
    cmp w3, #0
    mov w2, #TAG_COMPOUND
    csel w2, w2, wzr, ne
    mov x0, x19
    ADR x1, Lhvbees
    bl _nbtw_list
    add x0, sp, #32
    ldr x1, [x20, #HW_BE]
    ADR x2, Lhvbees
    bl bg_rawget
    cbz w21, 3f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    tst x22, #1
    lsr x22, x22, #1
    b.ne 1b
    mov x0, x19
    ldp x1, x2, [sp, #80+NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
    b 1b
3:  ldr x23, [x20, #HW_NEW]
    cbz x23, 4f
    mov x0, x19
    CSTR x1, "entity_data"
    bl _nbtw_begin
    mov x0, x19
    mov x1, x23
    bl bg_hvcopy
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "ticks_in_hive"
    mov w2, #0
    bl _nbtw_int
    ldr w9, [x20, #HW_NECTAR]
    cmp w9, #0
    mov w2, #2400
    mov w9, #600
    csel w2, w2, w9, ne
    mov x0, x19
    CSTR x1, "min_ticks_in_hive"
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
4:  ldr x2, [x20, #HW_FL]
    cbz x2, 9f
    mov x0, x19
    CSTR x1, "flower_pos"
    mov w3, #3
    bl _nbtw_ints
9:  LEAVE
; bg_hvflower(x0 const BE*, x1 i32 out[3]) -> w0 1 when it knows one
bg_hvflower:
    ENTER NV_SIZE
    mov x19, x1
    mov x1, x0
    mov x0, sp
    CSTR x2, "flower_pos"
    bl bg_rawget
    cmp w0, #TAG_INTS
    b.ne 8f
    ldp x9, x10, [sp, #NV_PTR]
    ldr w11, [sp, #NV_COUNT]
    cmp w11, #3
    b.ne 8f
    sub x9, x10, #12
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x19]
    str w12, [x19, #8]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; bg_hvstart(x0 HX *out, x1 BE*, x2 P, w3 state, w4 status). x28 _bx
bg_hvstart:
    ENTER
    mov x20, x0
    mov w22, w3
    stp x2, x1, [x20, #HX_P]
    stp w3, w4, [x20, #HX_STATE]
    mov w9, #-1
    str w9, [x20, #HX_FRONT]
    GP w22, honey_level
    str w0, [x20, #HX_HONEY]
    ldr x0, [x20, #HX_BE]
    add x1, x20, #HX_FL
    bl bg_hvflower
    str w0, [x20, #HX_HASFL]
    LEAVE
; bg_hvstay(x19 LVL*) -> w0 1: night in the overworld or rain, the bees stay in (hc/mobs/bee.rs bees_stay_in). Leaf
bg_hvstay:
    LF s1, 0.2
    ldr s0, [x19, #LVL_RAIN]
    fcmp s0, s1
    b.gt 1f
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 2f
    ldr x9, [x19, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    add x11, x9, x10
    cmp x9, #0
    csel x9, x11, x9, lt
    mov x10, #12542
    sub x9, x9, x10
    mov x10, #23460-12542
    cmp x9, x10
    b.hs 2f
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret
; bg_shapein(x19 LVL*, x0 P, d0 low, d1 high) -> w0 1 when a collision box of that block reaches into the column from low
; to high of its cell, in x and z
.set SI_CAP, 24
bg_shapein:
    ENTER 48+SI_CAP*64              ; bounds, boxes, cells
    mov x23, x0
    UNP x23
    mov w20, w1
    mov w21, w2
    mov w22, w3
    scvtf d2, w1
    scvtf d3, w2
    scvtf d4, w3
    fmov d7, #1.0
    fadd d5, d3, d7
    fadd d6, d2, d0
    fadd d7, d4, d0
    stp d6, d3, [sp]
    fadd d6, d2, d1
    stp d7, d6, [sp, #16]
    fadd d7, d4, d1
    stp d5, d7, [sp, #32]
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #SI_CAP
    add x4, sp, #48+SI_CAP*48
    bl _ent_boxes
    add x9, sp, #48+SI_CAP*48
1:  cbz w0, 9f
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    add x9, x9, #16
    sub w0, w0, #1
    cmp w10, w20
    ccmp w11, w21, #0, eq
    ccmp w12, w22, #0, eq
    b.ne 1b
    mov w0, #1
9:  LEAVE
; bg_smokey(x19 LVL*, x0 P) -> w0 1: a lit campfire up to five blocks below, with nothing in the way of its smoke
; (CampfireBlock.isSmokeyPos)
bg_smokey:
    ENTER
    mov x23, x0
    mov w20, #5
1:  sub x23, x23, #1                ; P: y in the low bits
    bl Lhvlit
    cbnz w0, 9f
    mov x0, x23
    fmov d0, #0.375
    fmov d1, #0.625
    bl bg_shapein
    cbnz w0, 2f
    subs w20, w20, #1
    b.ne 1b
    mov w0, #0
    LEAVE
2:  sub x23, x23, #1
    bl Lhvlit
9:  LEAVE
Lhvlit:                             ; (x23) -> w0. Uses x24
    str x30, [sp, #-16]!
    GET x23
    mov w24, w0
    BTAG w24, campfires, 1f
    mov w0, #0
    b 2f
1:  GP w24, lit
    cmp w0, #1
    cset w0, eq
2:  ldr x30, [sp], #16
    ret
; bg_hvout(x19 LVL*, x28 _bx, x0 HX*, w1 number) -> x0 EN* that came out, 0 it stays (BeehiveBlockEntity.releaseOccupant)
.set HO_BEE, 0                      ; NV
.set HO_DATA, 48                    ; NV
.set HO_V, 96                       ; NV
.set HO_NW, 144                     ; NW
.set HO_POS, 176                    ; f64[3]
.set HO_ID, 200                     ; cstr
.set HO_SIZE, 336
bg_hvout:
    ENTER HO_SIZE
    mov x20, x0
    mov w21, w1
    ldr w22, [x20, #HX_STATUS]
    cmp w22, #HX_EMERGENCY
    b.eq 1f
    bl bg_hvstay
    cbnz w0, 8f
1:  ldr w9, [x20, #HX_FRONT]
    tbz w9, #31, 2f
    ldr w23, [x20, #HX_STATE]
    GP w23, facing
    ldr x9, [x20, #HX_P]
    NB x10, x9, w0
    mov x0, x10
    movi d0, #0
    fmov d1, #1.0
    bl bg_shapein
    str w0, [x20, #HX_FRONT]
2:  ldr w9, [x20, #HX_FRONT]
    cmp w22, #HX_EMERGENCY
    ccmp w9, #0, #4, ne
    b.ne 8f
    ; Occupant.createEntity: only #beehive_inhabitors, and only when somebody runs them
    mov x0, sp
    ldr x1, [x20, #HX_BE]
    mov w2, w21
    bl bg_hvbee
    cbz w0, 8f
    add x0, sp, #HO_DATA
    mov x1, sp
    CSTR x2, "entity_data"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #HO_V
    add x1, sp, #HO_DATA
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #HO_V
    add x1, sp, #HO_ID
    mov x2, #128
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x0, sp, #HO_ID
    bl _ent_find
    tbnz w0, #31, 8f
    mov w23, w0
    ADR x24, bg_hvtag
    ldr w0, [x24]
    cbnz w0, 3f
    mov w0, #2
    CSTR x1, "minecraft:beehive_inhabitors"
    bl _tag_find
    add w0, w0, #1
    str w0, [x24]
3:  sub w0, w0, #1
    mov w1, w23
    bl _tag_has
    cbz w0, 8f
    mov w0, w23
    GCALL _animal_ops_of
    cbz x0, 8f
    add x0, sp, #HO_NW
    bl _nbtw_init
    add x0, sp, #HO_NW
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #HO_NW
    add x1, sp, #HO_DATA
    bl bg_hvcopy
    ldr x25, [x20, #HX_P]
    UNP x25
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fmov d0, #0.5
    fadd d8, d8, d0
    fadd d9, d9, d0
    fadd d10, d10, d0
    add x0, sp, #HO_NW
    CSTR x1, "Pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    fmov x9, d8
    fmov x10, d9
    fmov x11, d10
    rev x9, x9
    rev x10, x10
    rev x11, x11
    stp x9, x10, [sp, #HO_POS]
    str x11, [sp, #HO_POS+16]
    add x0, sp, #HO_NW
    add x1, sp, #HO_POS
    mov x2, #24
    bl _nbtw_raw
    add x0, sp, #HO_NW
    bl _nbtw_end
    mov x24, #0
    add x0, sp, #HO_V
    ldp x1, x2, [sp, #HO_NW+NW_BUF]
    bl _nbtr_root
    cbz w0, 4f
    mov x0, x19
    add x1, sp, #HO_V
    bl _entsave_summon
    cmp x0, #0
    csel x24, x0, xzr, gt
4:  add x0, sp, #HO_NW
    bl _nbtw_free
    cbz x24, 8f
    ldr w9, [x24, #EN_FLAGS]
    orr w9, w9, #EF2_NOGRAV
    str w9, [x24, #EN_FLAGS]
    ENTT w9, bee
    cmp w9, w23
    b.ne 7f
    ; setBeeReleaseData
    mov w26, #0                     ; honey delivered
    cbnz w22, 5f
    add x0, sp, #HO_V
    add x1, sp, #HO_DATA
    CSTR x2, "HasNectar"
    bl _nbtr_get
    cbz w0, 5f
    add x0, sp, #HO_V
    bl _nbtr_int
    tst w0, #0xff
    cset w26, ne
5:  add x0, sp, #HO_V
    mov x1, sp
    CSTR x2, "ticks_in_hive"
    bl _nbtr_get
    cbz w0, 6f                      ; not there: 0
    add x0, sp, #HO_V
    bl _nbtr_int
6:                                  ; UNP leaves w0 alone
    UNP x25
    str w1, [sp, #HO_POS]
    str w2, [sp, #HO_POS+4]
    str w3, [sp, #HO_POS+8]
    ldr w9, [x20, #HX_HASFL]
    add x10, x20, #HX_FL
    cmp w9, #0
    csel x3, x10, xzr, ne
    mov w2, w0
    add x1, sp, #HO_POS
    mov w4, w26
    mov x0, x24
    GCALL _animal_bee_left
    cbz w26, 6f
    ldr w26, [x20, #HX_HONEY]
    cmp w26, #5
    b.hs 6f
    add x0, x19, #LVL_RNG
    mov w1, #100
    bl _lr_bound
    cmp w0, #0
    mov w9, #1
    cinc w9, w9, eq
    add w26, w26, w9
    mov w9, #5
    cmp w26, w9
    csel w26, w26, w9, lt
    GET x25
    mov w23, w0
    BNISA w23, Beehive, 6f
    SP w23, honey_level, w26
    mov x0, x25
    mov w1, w23
    bl _bx_set3
6:  ; in front of the hive, or in the middle of it when the front is blocked
    ldp s3, s4, [x24, #EN_WIDTH]
    fmov s5, #0.5
    fmul s3, s3, s5
    fmul s4, s4, s5
    fcvt d3, s3
    fcvt d4, s4
    adrp x9, Lhvgap@PAGE
    ldr d5, [x9, Lhvgap@PAGEOFF]
    fadd d3, d3, d5
    ldr w9, [x20, #HX_FRONT]
    cmp w9, #0
    movi d5, #0
    fcsel d11, d5, d3, ne
    fsub d12, d9, d4
    ldr w23, [x20, #HX_STATE]
    GP w23, facing
    fneg d5, d11
    cmp w0, #DS
    fcsel d2, d11, d5, eq           ; z: south +, west and east 0, else north -
    movi d6, #0
    cmp w0, #DW
    fcsel d0, d5, d6, eq            ; x: west -, east +
    fcsel d2, d6, d2, eq
    cmp w0, #DE
    fcsel d0, d11, d0, eq
    fcsel d2, d6, d2, eq
    fadd d0, d8, d0
    fadd d2, d10, d2
    fmov d1, d12
    mov x0, x24
    stp d0, d1, [x24, #EN_PREV]
    str d2, [x24, #EN_PREV+16]
    bl _ent_set_pos
7:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    fmov s4, #1.0
    mov w0, #SX_hiveout
    bl bg_snd
    ldr x0, [x20, #HX_P]
    mov w1, #GE_block_change
    mov x3, x24
    bl bg_gewho
    mov x0, x24
    LEAVE
8:  mov x0, #0
    LEAVE
.p2align 3
Lhvgap: .double 0.55
; bg_hvedit(x0 BE*, x1 bits of the bees that left): takes them out of the saved data
bg_hvedit:
    ENTER HW_SIZE+8
    stp x0, x1, [sp, #HW_BE]
    stp xzr, xzr, [sp, #HW_NEW]
    str xzr, [sp, #HW_NECTAR]
    ADR x1, Lhvbees
    ADR x2, bg_hvlist
    mov x3, sp
    bl bg_rawedit
    LEAVE
; bg_hvall(x19 LVL*, x0 HX*, x1 EN *out[HV_LIST]) -> w0 how many came out (releaseAllOccupants). The saved data of a hive
; that is gone (bg_hvgone) stays as it is
bg_hvall:
    ENTER
    mov x20, x0
    mov x21, x1
    ldr x0, [x20, #HX_BE]
    bl bg_hvview
    mov w9, #HV_LIST
    cmp w0, w9
    csel w22, w0, w9, lo
    mov w23, #0
    mov x24, #0
    mov w25, #0
1:  cmp w23, w22
    b.hs 2f
    mov x0, x20
    mov w1, w23
    bl bg_hvout
    mov w9, w23
    add w23, w23, #1
    cbz x0, 1b
    str x0, [x21, w25, uxtw #3]
    add w25, w25, #1
    mov x10, #1
    lsl x10, x10, x9
    orr x24, x24, x10
    b 1b
2:  cbz x24, 3f
    ldr x0, [x20, #HX_BE]
    ADR x9, bg_hvgone
    cmp x0, x9
    b.eq 3f
    mov x1, x24
    bl bg_hvedit
3:  mov w0, w25
    LEAVE
; bg_hvtick(BE*): BeehiveBlockEntity.serverTick, after an exit in an emergency when fire is beside it (tick_beehive)
bg_hvtick:
    ldr x9, [x0, #BE_RAW]
    cbz x9, 1f
    ldr w10, [x9, #4]
    ldr w11, [x0, #HV_N]
    cmp w10, #0
    ccmp w11, #0, #0, ne
    b.ne 2f
    cbz w10, 2f
1:  ret
2:  ENTER HX_SIZE+8*HV_LIST
    mov x20, x0
    ADR x28, _bx
    ldr x19, [x20, #BE_LEVEL]
    str x19, [x28, #BX_LVL]
    bl bg_hvview
    cbz w0, 9f
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    PK x23, w1, w2, w3
    GET x23
    mov w26, w0
    BNISA w26, Beehive, 9f
    mov x0, sp
    mov x1, x20
    mov x2, x23
    mov w3, w26
    mov w4, #HX_EMERGENCY
    bl bg_hvstart
    mov w24, #DE
3:  NB x9, x23, w24
    GET x9
    mov w25, w0
    BEQB w25, fire, 4f
    subs w24, w24, #1
    b.pl 3b
    b 5f
4:  mov x0, sp
    add x1, sp, #HX_SIZE
    bl bg_hvall
5:  str wzr, [sp, #HX_STATUS]       ; HX_TIMEUP
    mov x0, x20
    bl bg_hvview
    mov w21, w0
    mov w9, #HV_MAX
    cmp w0, w9
    csel w25, w0, w9, lo
    mov w22, #0
    mov x24, #0
6:  cmp w22, w25
    b.hs 7f
    add x9, x20, w22, uxtw #2       ; ticksInHive++ > minTicksInHive
    ldr w10, [x9, #HV_TICK]
    ldr w11, [x9, #HV_MIN]
    ldr x9, [x20, #BE_RAW]
    add x9, x9, x10
    ldr w10, [x9]
    rev w10, w10
    add w12, w10, #1
    rev w12, w12
    str w12, [x9]
    add w22, w22, #1
    cmp w10, w11
    b.le 6b
    mov x0, sp
    sub w1, w22, #1
    bl bg_hvout
    cbz x0, 6b
    sub w9, w22, #1
    mov x10, #1
    lsl x10, x10, x9
    orr x24, x24, x10
    sub w21, w21, #1
    b 6b
7:  cbz x24, 8f
    mov x0, x20
    mov x1, x24
    bl bg_hvedit
8:  cbz w21, 9f
    add x0, x19, #LVL_RNG
    bl _lr_double
    adrp x9, Lhvhum@PAGE
    ldr d1, [x9, Lhvhum@PAGEOFF]
    fcmp d0, d1
    b.pl 9f
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    fmov s4, #1.0
    mov w0, #SX_hivework
    bl bg_snd
9:  LEAVE
.p2align 3
Lhvhum: .double 0.005
; bg_gewho(x0 P, w1 GE_, x3 EN*): that entity did something to the block at P
bg_gewho:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x3, [sp, #16]
    str w1, [sp, #32]
    bl _bx_get
    mov w4, w0
    ldr x0, [sp, #16]
    bl bg_center
    ldr w1, [sp, #32]
    ldr x2, [sp, #24]
    mov x3, #0
    ldr x0, [x28, #BX_LVL]
    ldp x29, x30, [sp], #48
    b _ge_post
; bg_gement(w1 GE_, x2 EN* or 0): something happened to it, or at the d0-d2 a caller of the second name gives
bg_gement:
    ldp d0, d1, [x2, #EN_POS]
    ldr d2, [x2, #EN_POS+16]
bg_geat:
    mov x0, x19
    mov x3, #0
    mov w4, #-1
    b _ge_post
; bg_hvat(x0 LVL*, w1 x, w2 y, w3 z) -> x0 the hive's BE* or 0
bg_hvat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, bg_bet
    ldr w10, [x10, #4*BX2_hive]
    cmp w9, w10
    csel x0, x0, xzr, eq
1:  ldp x29, x30, [sp], #16
    ret
; _bg_hive_free(LVL*, w1 x, w2 y, w3 z) -> w0 1 when a hive there has room for a bee
FN _bg_hive_free
    ADR x9, bg_hvon
    ldr w9, [x9]
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl bg_hvat
    cbz x0, 1f
    bl bg_hvview
    cmp w0, #HV_FULL
    cset w0, lo
1:  ldp x29, x30, [sp], #16
    ret
2:  mov w0, #0
    ret
; _bg_hive_enter(LVL*, w1 x, w2 y, w3 z, EN*) -> w0 1 when it is inside now: then the caller removes the entity
; (bee_enter_hive, BeehiveBlockEntity.addOccupant). There are no leads yet that would have to come off
FN _bg_hive_enter
    ENTER HW_SIZE+8+NW_SIZE+2*NV_SIZE+2*16    ; HW, NW at 48, NV at 80 and 128, the bee's flower at 176, the hive's at 192
    ADR x28, _bx
    str x0, [x28, #BX_LVL]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x24, x4
    bl _bg_hive_free
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl bg_hvat
    mov x25, x0
    mov w23, #0
    add x0, sp, #48
    bl _nbtw_init
    add x0, sp, #48
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #48
    CSTR x1, "bee"
    mov x2, x24
    bl _entsave_put
    add x0, sp, #48
    bl _nbtw_end
    add x0, sp, #80
    ldp x1, x2, [sp, #48+NW_BUF]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "bee"
    bl _nbtr_get
    cbz w0, 8f
    stp x25, xzr, [sp, #HW_BE]
    add x9, sp, #128
    stp x9, xzr, [sp, #HW_NEW]
    mov x0, x24
    add x1, sp, #176
    GCALL _animal_bee_ask
    and w9, w0, #1
    str w9, [sp, #HW_NECTAR]
    mov w26, w0
    mov x0, x25
    add x1, sp, #192
    bl bg_hvflower
    add x9, sp, #192
    cmp w0, #0
    csel x9, x9, xzr, ne
    str x9, [sp, #HW_FL]
    tbz w26, #1, 2f
    cbz w0, 1f                      ; now and then the hive takes the bee's flower for its own
    add x0, x19, #LVL_RNG
    bl _lr_bool
    cbz w0, 2f
1:  add x9, sp, #176
    str x9, [sp, #HW_FL]
2:  mov x0, x25
    ADR x1, Lhvboth
    ADR x2, bg_hvlist
    mov x3, sp
    bl bg_rawedit
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov s3, #1.0
    fmov s4, #1.0
    mov w0, #SX_hivein
    bl bg_snd
    PK x0, w20, w21, w22
    mov w1, #GE_block_change
    mov x3, x24
    bl bg_gewho
    mov w23, #1
8:  add x0, sp, #48
    bl _nbtw_free
    mov w0, w23
9:  LEAVE
; bg_hvnear(x0 EN *const *list, w1 count, w2 1 = smoke): those within four blocks of the player go for them, or are calm
bg_hvnear:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    ADR x9, _ent_g
    ldr x23, [x9, #G_PLAYER]
    cbz x23, 9f
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x19
    b.ne 9f
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x20], #8
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x23, #PL_POS]
    ldr d5, [x23, #PL_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fmov d1, #16.0
    fcmp d0, d1
    b.gt 1b
    cbz w22, 2f
    GCALL _animal_bee_sedate
    b 1b
2:  GCALL _animal_bee_angry
    b 1b
9:  LEAVE
; bg_hvuse(x19 LVL*, x23 P, w26 state): the player took the honey: releaseBeesAndResetHoneyLevel
bg_hvuse:
    ENTER HX_SIZE+8*HV_LIST
    mov x0, x23
    bl bg_smokey
    mov w20, w0
    GOTO3 x23
    bl bg_hvat
    mov x21, x0
    cbz x0, 1f
    bl bg_hvview
    cmp w0, #0
    csel x21, x21, xzr, ne
    cmp w20, #0
    csel x21, x21, xzr, eq
    cbz x21, 1f
    GOTO3 x23
    GCALL _animal_bees_anger
1:  mov x0, x23
    mov w1, w26
    bl bg_hiveempty
    cbz x21, 9f
    mov x0, sp
    mov x1, x21
    mov x2, x23
    mov w3, w26
    mov w4, #HX_EMERGENCY
    bl bg_hvstart
    mov x0, sp
    add x1, sp, #HX_SIZE
    bl bg_hvall
    mov w1, w0
    add x0, sp, #HX_SIZE
    mov w2, #0
    bl bg_hvnear
9:  LEAVE
; bg_hvdisp(x19 LVL*, x24 P, w26 state): a dispenser took it: the bees come out unless it is night or rains
; (dispenser_empty_hive)
bg_hvdisp:
    ENTER HX_SIZE+8*HV_LIST
    mov x0, x24
    mov w1, w26
    bl bg_hiveempty
    GOTO3 x24
    bl bg_hvat
    cbz x0, 9f
    mov x1, x0
    mov x0, sp
    mov x2, x24
    mov w3, w26
    mov w4, #HX_LETOUT
    bl bg_hvstart
    mov x0, sp
    add x1, sp, #HX_SIZE
    bl bg_hvall
9:  LEAVE
; bg_hvspill(x19 LVL*, x23 P, x0 BE*, w1 state): a hive is about to go. In a blast its bees come out and those about get
; angry (g/entities/explosion.rs); otherwise a copy waits for _bg_mined
bg_hvspill:
    ENTER HX_SIZE+8*HV_LIST
    mov x20, x0
    mov w21, w1
    adrp x9, _xpl_blast@GOTPAGE
    ldr x9, [x9, _xpl_blast@GOTPAGEOFF]
    ldr w22, [x9]
    bl bg_hvview
    mov w24, w0
    tbz w22, #0, 3f
    tbz w22, #1, 1f
    cbz w24, 1f
    mov x0, sp
    mov x1, x20
    mov x2, x23
    mov w3, w21
    mov w4, #HX_EMERGENCY
    bl bg_hvstart
    mov x0, sp
    add x1, sp, #HX_SIZE
    bl bg_hvall
1:  GOTO3 x23
    GCALL _animal_bees_anger
    LEAVE
3:  ADR x22, bg_hvgone
    ldr x0, [x22, #BE_RAW]
    str xzr, [x22, #BE_RAW]
    cbz x0, 4f
    bl _rt_free
4:  cbz w24, 9f
    ldp x9, x10, [x20, #BE_POS]     ; place and type
    stp x9, x10, [x22, #BE_POS]
    str w21, [x22, #BE_STATE]
    str x19, [x22, #BE_LEVEL]
    ldr x9, [x19, #LVL_TIME]
    str x9, [x22, #HG_TIME]
    ldr x23, [x20, #BE_RAW]
    ldr w24, [x23]
    add x0, x24, #8
    bl _rt_alloc
    str x0, [x22, #BE_RAW]
    str w24, [x0]
    add x0, x0, #8
    add x1, x23, #8
    mov x2, x24
    bl _memcpy
9:  LEAVE
; bg_hvleft(x19 LVL*, x23 P) -> w0 how many bees were in the hive that was broken there just now
bg_hvleft:
    ADR x0, bg_hvgone
    ldp w1, w2, [x0, #BE_POS]
    ldr w3, [x0, #BE_POS+8]
    PK x9, w1, w2, w3
    ldr x10, [x0, #BE_LEVEL]
    ldr x11, [x0, #HG_TIME]
    ldr x12, [x19, #LVL_TIME]
    cmp x9, x23
    ccmp x10, x19, #0, eq
    ccmp x11, x12, #0, eq
    b.eq bg_hvview
    mov w0, #0
    ret
; bg_hvbroken(x19 LVL*, x23 P): a player broke the hive and it did not keep its bees: they come out, angry at the player
; unless smoke calms them, and so do those about (hive_broken_by_player)
bg_hvbroken:
    ENTER HX_SIZE+8*HV_LIST
    ADR x20, bg_hvgone
    ldr x9, [x20, #BE_RAW]
    cbz x9, 2f
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    PK x9, w1, w2, w3
    ldr x10, [x20, #BE_LEVEL]
    ldr x11, [x20, #HG_TIME]
    ldr x12, [x19, #LVL_TIME]
    cmp x9, x23
    ccmp x10, x19, #0, eq
    ccmp x11, x12, #0, eq
    b.ne 2f
    mov x0, sp
    mov x1, x20
    mov x2, x23
    ldr w3, [x20, #BE_STATE]
    mov w4, #HX_EMERGENCY
    bl bg_hvstart
    mov x0, sp
    add x1, sp, #HX_SIZE
    bl bg_hvall
    mov w21, w0
    mov x0, x23
    bl bg_smokey
    mov w2, w0
    add x0, sp, #HX_SIZE
    mov w1, w21
    bl bg_hvnear
    ldr x0, [x20, #BE_RAW]
    str xzr, [x20, #BE_RAW]
    bl _rt_free
2:  GOTO3 x23
    GCALL _animal_bees_anger
    LEAVE
; bg_hvitem(x19 LVL*, x0 P, w1 state): a creative player breaks a hive with bees or honey: it still drops, with both
; (BeehiveBlock.playerWillDestroy). Other components of the hive (its name) are not on it
.set HI_NW, 0
.set HI_V, 32
.set HI_SK, 80
.set HI_TEXT, 112
bg_hvitem:
    ENTER 128
    mov x23, x0
    mov w22, w1
    UNP x23
    mov x0, x19
    bl bg_hvat
    cbz x0, 9f
    mov x20, x0
    bl bg_hvview
    mov w21, w0
    GP w22, honey_level
    add w9, w0, #'0'
    str w9, [sp, #HI_TEXT]          ; a digit and its end
    orr w9, w0, w21
    cbz w9, 9f
    mov w1, #GR_BLOCKDROPS
    bl _bx_rule
    cbz w0, 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    cbz w21, 1f
    add x0, sp, #HI_V
    mov x1, x20
    ADR x2, Lhvbees
    bl bg_rawget
    mov x0, sp
    add x1, sp, #HI_V
    CSTR x2, "minecraft:bees"
    bl bg_saveas
1:  mov x0, sp
    CSTR x1, "minecraft:block_state"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "honey_level"
    add x2, sp, #HI_TEXT
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #HI_V
    mov x1, x20
    CSTR x2, "flower_pos"
    bl bg_rawget
    cbz w0, 2f
    mov x0, sp
    CSTR x1, "minecraft:block_entity_data"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "id"
    CSTR x2, "minecraft:beehive"
    bl _nbtw_string
    mov x0, sp
    add x1, sp, #HI_V
    bl _save_entry
    mov x0, sp
    bl _nbtw_end
2:  mov x0, sp
    bl _nbtw_end
    stp xzr, xzr, [sp, #HI_SK]
    stp xzr, xzr, [sp, #HI_SK+16]
    mov w0, w22
    bl _st_rec
    ldrh w1, [x0, #ST_ITEM]
    add x0, sp, #HI_SK
    mov w2, #1
    bl _item_set
    add x0, sp, #HI_V
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 3f
    add x0, sp, #HI_SK
    add x1, sp, #HI_V
    bl _item_comp_set
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    mov x0, x19
    add x1, sp, #HI_SK
    bl _ent_drop
3:  add x0, sp, #HI_SK
    bl _item_clear
    mov x0, sp
    bl _nbtw_free
9:  LEAVE

; ================================================================ dispensers and droppers
; x19 LVL*, x20 BE*, x21 the stack it takes from, w22 facing, x23 P, x24 P in front, w25 item, w26 state in front,
; x28 _bx. On the stack: DS_ONE one of the item, DS_CTX for bg_emitpop. A behaviour returns the event it makes:
; CLICK, FAIL or 0. A crafter crafts instead (bg_craft).
; Not here: blocks for sulfur cubes.
.set CLICK, 1000
.set FAIL, 1001
.set DS_ONE, 0
.set DS_TMP, 32
.set DS_CTX, 64
.set DS_BYTES, 80
.section __TEXT,__const
.p2align 2
Ldirs: .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0   ; D U N S W E
.text
.p2align 2
; bg_step(w22 direction) -> d16-d18 its unit vector. Leaf, x9, x10
bg_step:
    ADR x9, Ldirs
    add x9, x9, w22, uxtw #2
    ldrsb w10, [x9]
    scvtf d16, w10
    ldrsb w10, [x9, #1]
    scvtf d17, w10
    ldrsb w10, [x9, #2]
    scvtf d18, w10
    ret
; bg_ahead(d3 distance, x23 P, w22) -> d0-d2 that far from the block's middle, d16-d18 the unit vector
bg_ahead:
    str x30, [sp, #-16]!
    mov x0, x23
    fmov d7, d3
    bl bg_center
    bl bg_step
    fmadd d0, d16, d7, d0
    fmadd d1, d17, d7, d1
    fmadd d2, d18, d7, d2
    ldr x30, [sp], #16
    ret
; bg_tri(d0 mode, d1 deviation) -> d0 level.random.triangle
bg_tri:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    add x0, x19, #LVL_RNG
    bl _lr_double
    str d0, [sp, #32]
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr d2, [sp, #32]
    fsub d2, d2, d0
    ldp d0, d1, [sp, #16]
    fmadd d0, d1, d2, d0
    ldp x29, x30, [sp], #48
    ret
; bg_event(w1 event, w2 data): at the dispenser
bg_event:
    mov x0, x23
    b _bx_levent
; bg_one(x0 SK *out): a copy of one item of the stack
bg_one:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x21
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    bl _item_copy
    ldr x0, [sp, #16]
    mov w9, #1
    str w9, [x0, #SK_COUNT]
    ldp x29, x30, [sp], #32
    ret
bg_useone:                          ; one item of the stack is gone
    mov x0, x21
    mov w1, #1
    mov w2, #0
    b _item_consume
; bg_spit(x0 SK*, emptied): DefaultDispenseItemBehavior.spawnItem at speed 6
bg_spit:
    ENTER 16
    mov x20, x0
    ldr d3, Ldsitem
    bl bg_ahead
    ldr d3, Ldsup
    ldr d4, Ldsside
    cmp w22, #DU
    fcsel d3, d3, d4, ls
    fsub d1, d1, d3
    mov x0, x19
    mov x1, x20
    bl _ent_drop
    mov x21, x0
    cbz x0, 1f
    str wzr, [x0, #EN_PICKUP]
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr d1, Lds01
    ldr d2, Lds02
    fmadd d8, d0, d1, d2            ; pow
    bl bg_step
    fmul d9, d16, d8
    fmul d10, d18, d8
    fmov d0, d9
    ldr d1, Ldsspread
    bl bg_tri
    str d0, [x21, #EN_VEL]
    ldr d0, Lds02
    ldr d1, Ldsspread
    bl bg_tri
    str d0, [x21, #EN_VEL+8]
    fmov d0, d10
    ldr d1, Ldsspread
    bl bg_tri
    str d0, [x21, #EN_VEL+16]
1:  mov x0, x20
    bl _item_clear
    LEAVE
.p2align 3
Ldsitem: .double 0.7
Ldsup: .double 0.125
Ldsside: .double 0.15625
Lds01: .double 0.1
Lds02: .double 0.2
Ldsspread: .double 0.103365         ; 0.0172275 * 6
; bg_default() -> w0 CLICK: one item flies out
bg_default:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x0, sp, #16
    bl bg_one
    bl bg_useone
    add x0, sp, #16
    bl bg_spit
    mov w0, #CLICK
    ldp x29, x30, [sp], #48
    ret
; bg_remainder(x0 SK *left, emptied): one of the stack is used up and leaves this behind
; (DefaultDispenseItemBehavior.consumeWithRemainder)
bg_remainder:
    ENTER
    mov x25, x0
    bl bg_useone
    mov x0, x21
    bl _item_empty
    cbz w0, 1f
    mov x0, x21
    mov x1, x25
    bl _item_move
    LEAVE
1:  mov w26, #0                     ; the first slot that is free or holds the same
11: ldr w9, [x20, #BE_NITEMS]
    cmp w26, w9
    b.hs 14f
    add x9, x20, #BE_ITEMS
    add x27, x9, x26, lsl #5
    add w26, w26, #1
    mov x0, x27
    bl _item_empty
    cbz w0, 12f
    mov x0, x27
    mov x1, x25
    bl _item_move
    b 2f
12: mov x0, x27
    mov x1, x25
    bl _item_same
    cbz w0, 11b
    mov x0, x25
    bl _item_max
    ldr w9, [x27, #SK_COUNT]
    cmp w9, w0
    b.ge 11b
    add w9, w9, #1
    str w9, [x27, #SK_COUNT]
    mov x0, x25
    bl _item_clear
    b 2f
14: mov x0, x25
    bl bg_spit
    mov w1, #CLICK
    mov w2, #0
    bl bg_event
    mov w1, #2000
    mov w2, w22
    bl bg_event
2:  LEAVE
; bg_leaves(w0 item): the same with a plain item
bg_leaves:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov w1, w0
    add x0, sp, #16
    mov w2, #1
    bl _item_set
    add x0, sp, #16
    bl bg_remainder
    ldp x29, x30, [sp], #48
    ret
; bg_wearout(): the stack loses a point (ItemStack.hurtAndBreak without a player)
bg_wearout:
    mov x0, x21
    mov w1, #1
    add x2, x19, #LVL_RNG
    mov w3, #0
    b _combat_durability

; DISPENSE (g/blocks/machines/mod.rs dispense_from)
bg_fdispense:
    ENTER DS_BYTES
    ADR x28, _bx
    mov x19, x0
    mov w27, w4
    PK x23, w1, w2, w3
    UNP x23
    mov x0, x19
    bl _lvl_be
    cbz x0, 9f
    mov x20, x0
    BNISA w27, Crafter, 10f
    bl bg_craft
    b 9f
10:
    ldr w9, [x20, #BE_NITEMS]
    cbz w9, 9f
    ldr w9, [x20, #BE_FLAGS]
    tbz w9, #2, 1f                  ; loot not rolled yet
    ADR x9, _be_unpack_fn
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  ; any filled slot, all as likely
    mov x21, #0
    mov w25, #0
    mov w26, #1
2:  ldr w9, [x20, #BE_NITEMS]
    cmp w25, w9
    b.hs 3f
    add x9, x20, #BE_ITEMS
    add x24, x9, x25, lsl #5
    add w25, w25, #1
    mov x0, x24
    bl _item_empty
    cbnz w0, 2b
    add x0, x19, #LVL_RNG
    mov w1, w26
    bl _lr_bound
    cmp w0, #0
    csel x21, x24, x21, eq
    add w26, w26, #1
    b 2b
3:  cbnz x21, 4f
    mov w1, #FAIL
    mov w2, #0
    bl bg_event
    GEV0 x23, block_activate, w27
    b 9f
4:  GP w27, facing
    mov w22, w0
    NB x24, x23, w22
    BNISA w27, Dropper, 6f
    ; a dropper: into the container in front
    bl bg_hold
    cbz x0, 5f
    mov x25, x0
    mov x0, sp
    bl bg_one
    mov x0, x25
    mov x1, sp
    eor w2, w22, #1
    bl _be_insert
    cbz w0, 41f
    bl bg_useone
    mov x0, x25
    bl _lvl_be_changed
    ldp w1, w2, [x25, #BE_POS]
    ldr w3, [x25, #BE_POS+8]
    mov x0, x19
    bl _blk_contents
    b 8f
41: mov x0, sp
    bl _item_clear
    b 9f
5:  bl bg_default
    b 7f
6:  bl bg_dispense
    cbz w0, 71f
7:  mov w1, w0
    mov w2, #0
    bl bg_event
71: mov w1, #2000
    mov w2, w22
    bl bg_event
8:  ; the block may have blown itself away
    UNP x23
    mov x0, x19
    bl _lvl_be
    cmp x0, x20
    b.ne 9f
    bl _lvl_be_changed
    UNP x23
    mov x0, x19
    bl _blk_contents
9:  LEAVE

; bg_craft(): x19 LVL*, x20 BE* of the crafter at x23, w27 its state: CrafterBlock.dispenseFrom (machines/crafter.rs
; crafter_dispense)
.set CR_OUT, 0                      ; SK what it makes
.set CR_REST, SK_SIZE               ; SK[9] what stays of the ingredients
.set CR_BYTES, 10*SK_SIZE
bg_craft:
    ENTER CR_BYTES
    ldr w9, [x20, #BE_NITEMS]
    cmp w9, #9
    b.ne 9f
    mov w26, #0                     ; the slots that give one: what goes out may come back into an empty one
    mov w25, #0
1:  add x0, x20, #BE_ITEMS
    add x0, x0, x25, lsl #5
    bl _item_empty
    eor w0, w0, #1
    lsl w0, w0, w25
    orr w26, w26, w0
    add w25, w25, #1
    cmp w25, #9
    b.lo 1b
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    add x0, x20, #BE_ITEMS
    mov w1, #3
    mov w2, #3
    mov x3, sp
    bl _recipe_match
    mov w25, w0
    tbnz w0, #31, 2f
    mov x0, sp
    bl _item_empty
    cbz w0, 3f
2:  mov w1, #1050
    mov w2, #0
    bl bg_event
    b 9f
3:  GP w27, orientation             ; its front is the first word of it
    ADR x9, Lcrfront
    ldrb w22, [x9, w0, uxtw]
    NB x24, x23, w22
    mov w9, #6
    str w9, [x20, #BEC_TICKS]
    SP w27, crafting, #1
    UNP x23
    mov x0, x19
    mov w4, w27
    mov w5, #2                      ; UPDATE_CLIENTS
    bl _lvl_set
    ADR x9, _recipe_map_made_fn     ; onCraftedBySystem
    ldr x9, [x9]
    cbz x9, 70f
    mov x0, sp
    blr x9
70: add x0, x20, #BE_ITEMS
    mov w1, #9
    mov w2, w25
    add x3, sp, #CR_REST
    bl _recipe_remainders
    mov w27, w25                    ; bg_crafted
    mov w25, #0
4:  mov x9, sp
    add x21, x9, x25, lsl #5
    mov x0, x21
    bl _item_empty
    cbnz w0, 5f
    bl bg_craftout
5:  add w25, w25, #1
    cmp w25, #10
    b.lo 4b
    UNP x23                         ; still the same block entity?
    mov x0, x19
    bl _lvl_be
    cmp x0, x20
    b.ne 9f
    mov w25, #0
6:  lsr w9, w26, w25
    tbz w9, #0, 7f
    add x0, x20, #BE_ITEMS
    add x0, x0, x25, lsl #5
    mov w1, #1
    mov w2, #0
    bl _item_consume
7:  add w25, w25, #1
    cmp w25, #9
    b.lo 6b
    mov x0, x20
    bl _lvl_be_changed
    UNP x23
    mov x0, x19
    bl _blk_contents
9:  LEAVE
.section __TEXT,__const
; by the values of `orientation`: down_ and up_ four times each, then west_up east_up north_up south_up
Lcrfront: .byte DD, DD, DD, DD, DU, DU, DU, DU, DW, DE, DN, DS
.text
.p2align 2
; bg_crafted(): the crafter x20 at x23 threw out something of recipe w27: the advancement of the player, unless they are a spectator or
; further than 8.5 from its middle (crafter.rs crafter_witnesses). What goes into a container tells nobody
bg_crafted:
    ENTER 96
    mov x0, x19
    bl bg_playerbox                 ; none of a spectator
    b.eq 9f
    mov x9, sp
    STBOX x9
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #8.0                   ; the block's box, 8 wider
    fmov d7, #9.0
    fadd d3, d0, d7
    fadd d4, d1, d7
    fadd d5, d2, d7
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    add x9, sp, #48
    STBOX x9
    mov x0, sp
    add x1, sp, #48
    bl bg_meets
    cbz w0, 9f
    mov w0, #TR_CRAFTER_RECIPE_CRAFTED
    mov w1, w27
    add x2, x20, #BE_ITEMS
    mov w3, #9
    bl _adv_crafted
9:  LEAVE
; bg_hold(x19 LVL*, x24 P) -> x0 BE* of the container in that block, else of a chest or hopper cart or chest boat there, or 0
; (HopperBlockEntity.getContainerAt). Composters and decorated pots are none here
bg_hold:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    GOTO3 x24
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_NITEMS]
    cbnz w9, 9f
1:  ADR x9, _be_hold_fn
    ldr x9, [x9]
    mov x0, #0
    cbz x9, 9f
    GOTO3 x24                       ; the whole block
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #1.0
    fadd d4, d1, d3
    fadd d5, d2, d3
    fadd d3, d0, d3
    add x1, sp, #16
    STBOX x1
    blr x9
9:  ldp x29, x30, [sp], #64
    ret
; bg_craftout(): the stack x21 goes into the container at x24, in front of the crafter at x23 looking to w22, and what
; does not fit flies out (crafter_eject). The stack is empty afterwards
bg_craftout:
    ENTER SK_SIZE
    bl bg_hold
    cbz x0, 3f
    mov x25, x0
    ldr w9, [x25, #BE_KIND]
    cmp w9, #6                      ; K_CRAFTER: one by one, so that they spread
    b.eq 1f
    mov x0, x21
    bl _item_max
    ldr w9, [x21, #SK_COUNT]
    cmp w9, w0
    b.gt 1f
    mov x0, x25
    mov x1, x21
    eor w2, w22, #1
    bl _be_insert
    b 3f
1:  mov x0, sp
    bl bg_one
    mov x0, x25
    mov x1, sp
    eor w2, w22, #1
    bl _be_insert
    cbz w0, 2f
    bl bg_useone
    mov x0, x21
    bl _item_empty
    cbz w0, 1b
    b 9f
2:  mov x0, sp
    bl _item_clear
3:  mov x0, x21
    bl _item_empty
    cbnz w0, 9f
    mov x0, x21
    bl bg_spit
    bl bg_crafted
    mov w1, #1049
    mov w2, #0
    bl bg_event
    mov w1, #2010
    mov w2, w22
    bl bg_event
9:  LEAVE

; bg_dispense() -> w0 the event: finds the behaviour of the item
.macro DSB item, f
    .long IX_\item, \f-Lds
.endm
bg_dispense:
    ENTER DS_BYTES
    ldr w25, [x21, #SK_ITEM]
    GET x24
    mov w26, w0
    adr x9, Lds
    ADR x10, bg_items
1:  ldp w11, w12, [x9], #8
    tbnz w11, #31, 2f
    ldr w13, [x10, w11, uxtw #2]
    cmp w13, w25
    b.ne 1b
    adr x9, Lds
    add x9, x9, w12, sxtw
    blr x9
    LEAVE
2:  mov w0, w25                     ; a bucket with something in it
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x27, x0
    CSTR x1, "_bucket"
    bl bg_ends
    cbz x0, 21f
    CSTR x1, "minecraft:milk_bucket"
    mov x0, x27
    bl _strcmp
    cbz w0, 4f
    bl ds_bucket
    LEAVE
21: mov x0, x27
    CSTR x1, "_spawn_egg"
    bl bg_ends
    cbz x0, 3f
    bl ds_egg
    LEAVE
3:  mov x0, x27
    CSTR x1, "shulker_box"
    bl bg_ends
    cbz x0, 31f
    bl ds_shulker
    LEAVE
31: mov x0, x27
    CSTR x1, "minecart"
    bl bg_ends
    cbz x0, 32f
    bl ds_cart
    LEAVE
32: mov x0, x27
    CSTR x1, "_boat"
    bl bg_ends
    cbnz x0, 33f
    mov x0, x27
    CSTR x1, "_raft"
    bl bg_ends
    cbz x0, 4f
33: bl ds_boat
    LEAVE
4:  bl ds_armour
    LEAVE
; bg_ends(x0 text, x1 end) -> x0 where that end begins, or 0
bg_ends:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _strlen
    str x0, [sp, #32]
    ldr x0, [sp, #24]
    bl _strlen
    ldr x9, [sp, #32]
    subs x9, x9, x0
    mov x0, #0
    b.lo 1f
    ldp x0, x1, [sp, #16]
    add x0, x0, x9
    str x0, [sp, #32]
    bl _strcmp
    ldr x9, [sp, #32]
    cmp w0, #0
    csel x0, x9, xzr, eq
1:  ldp x29, x30, [sp], #48
    ret
.p2align 2
Lds:
    DSB arrow, ds_arrow
    DSB tipped_arrow, ds_tipped
    DSB spectral_arrow, ds_spectral
    DSB egg, ds_eggs
    DSB blue_egg, ds_eggs
    DSB brown_egg, ds_eggs
    DSB snowball, ds_snow
    DSB ice_ball, ds_ice
    DSB experience_bottle, ds_xp
    DSB splash_potion, ds_splash
    DSB lingering_potion, ds_linger
    DSB firework_rocket, ds_rocket
    DSB fire_charge, ds_fire
    DSB wind_charge, ds_wind
    DSB bucket, ds_empty
    DSB flint_and_steel, ds_flint
    DSB bone_meal, ds_meal
    DSB tnt, ds_tnt
    DSB glass_bottle, ds_bottle
    DSB glowstone, ds_glow
    DSB shears, ds_shears
    DSB honeycomb, ds_wax
    DSB potion, ds_potion
    DSB wither_skull, ds_wither
    DSB carved_pumpkin, ds_golem
    DSB armor_stand, ds_stand
    DSB chest, ds_chest
    DSB brush, ds_brush
    .long -1, 0

; What flies: w0 entity type, w1 bits 0 an arrow, 1 its potion works, 2 thrown like a bottle
ds_arrow:
    ENTT w0, arrow
    mov w1, #1
    b ds_shoot
ds_tipped:
    ENTT w0, arrow
    mov w1, #3
    b ds_shoot
ds_spectral:
    ENTT w0, spectral
    mov w1, #1
    b ds_shoot
ds_eggs:
    ENTT w0, egg
    mov w1, #0
    b ds_shoot
ds_snow:
    ENTT w0, snowball
    mov w1, #0
    b ds_shoot
ds_ice:
    ENTT w0, ice_ball
    mov w1, #0
    b ds_shoot
ds_xp:
    ENTT w0, xpbottle
    mov w1, #4
    b ds_shoot
ds_splash:
    ENTT w0, splash
    mov w1, #4
    b ds_shoot
ds_linger:
    ENTT w0, lingering
    mov w1, #4
ds_shoot:
    ENTER
    mov w25, w0
    mov w26, w1
    ldr d3, Ldsshot
    bl bg_ahead
    ldr d3, Lds01
    fadd d1, d1, d3
    mov x0, x19
    mov w1, w25
    mov w2, #0
    bl _proj_new
    cbz x0, 2f
    mov x27, x0
    mov x1, x21
    ubfx w2, w26, #1, #1
    bl _proj_set_item
    tbz w26, #0, 1f
    mov x0, x27
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w6, #1                      ; PK_YES: anybody may pick it up
    bl _proj_set_arrow
1:  bl bg_step
    fmov d0, d16
    fmov d1, d17
    fmov d2, d18
    LF s3, 1.1
    fmov s4, #6.0
    LF s5, 1.375
    fmov s6, #3.0
    tst w26, #4
    fcsel s3, s5, s3, ne
    fcsel s4, s6, s4, ne
    mov x0, x27
    bl _proj_shoot
2:  mov w0, #SX_launch
    fmov s3, #1.0
    LF s4, 1.2
    bl ds_sound
    bl bg_useone
    mov w0, #0
    LEAVE
; ds_sound(w0 SX_, s3, s4): half a block in front of the middle
ds_sound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    stp s3, s4, [sp, #20]
    fmov d3, #0.5
    bl bg_ahead
    ldr w0, [sp, #16]
    ldp s3, s4, [sp, #20]
    ldp x29, x30, [sp], #32
    b bg_snd
.p2align 3
Ldsshot: .quad 0x3fe6666660000000    ; (double)0.7f
Ldsrocket: .double 0.5000099999997474
ds_rocket:
    ENTER
    ldr d3, Ldsrocket
    bl bg_ahead
    ENTT w1, rocket
    mov x0, x19
    mov w2, #0
    bl _proj_new
    cbz x0, 1f
    mov x27, x0
    mov x0, x21
    bl bg_fireworks
    mov w2, w1
    mov w1, w0
    mov w3, #0
    mov x0, x27
    bl _proj_rocket
    ldr w9, [x27, #EN_EXTRA]        ; PJ_FLAGS: PJF_ANGLED, it flies where it was shot
    orr w9, w9, #512
    str w9, [x27, #EN_EXTRA]
    mov x0, x27
    mov x1, x21
    mov w2, #0
    bl _proj_set_item
    bl bg_step
    fmov d0, d16
    fmov d1, d17
    fmov d2, d18
    fmov s3, #0.5
    fmov s4, #1.0
    mov x0, x27
    bl _proj_shoot
1:  mov w0, #SX_rocket
    fmov s3, #1.0
    LF s4, 1.2
    bl ds_sound
    bl bg_useone
    mov w0, #0
    LEAVE
; _bg_fireworks(const SK*) -> w0 flight duration, w1 stars. A plain rocket has 1 and none
FN _bg_fireworks
bg_fireworks:
    ENTER 96
    mov w19, #1
    mov w20, #0
    CSTR x1, "minecraft:fireworks"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov w19, #0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "flight_duration"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #48
    bl _nbtr_int
    and w19, w0, #255
1:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "explosions"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w20, [sp, #48+NV_COUNT]
9:  mov w0, w19
    mov w1, w20
    LEAVE
ds_fire:
    ENTT w0, fireball
    mov w1, #0
    b ds_hurl
ds_wind:
    ENTT w0, wind
    mov w1, #1
ds_hurl:
    ENTER
    mov w25, w0
    mov w26, w1
    ; the direction it is made with; the shot below replaces it, the draws stay
    mov w27, #3
1:  movi d0, #0
    movi d1, #0
    bl bg_tri
    subs w27, w27, #1
    b.ne 1b
    fmov d3, #1.0
    bl bg_ahead
    mov x0, x19
    mov w1, w25
    mov w2, #0
    bl _proj_new
    cbz x0, 2f
    mov x27, x0
    mov x1, x21
    mov w2, #0
    bl _proj_set_item
    bl bg_step
    fmov d0, d16
    fmov d1, d17
    fmov d2, d18
    fmov s3, #1.0
    LF s4, 6.6666665
    mov x0, x27
    bl _proj_shoot
2:  add x0, x19, #LVL_RNG
    bl _lr_float
    cbnz w26, 3f
    fmov s8, s0                     ; TrapezoidFloat 0.8 to 1.2 without a plateau: two halves added
    add x0, x19, #LVL_RNG
    bl _lr_float
    LF s1, 0.2
    LF s2, 0.8
    fmul s3, s8, s1
    fmul s0, s0, s1
    fadd s3, s2, s3
    fadd s4, s3, s0
    fmov s3, #2.0
    mov w0, #SX_blaze
    b 4f
3:  LF s1, 0.16666666
    LF s2, 0.33333334
    fmul s0, s0, s1
    fadd s4, s2, s0
    fmov s3, #0.5
    mov w0, #SX_wind
4:  bl ds_sound
    bl bg_useone
    mov w0, #0
    LEAVE

ds_bucket:                          ; full: poured out in front, with whatever swims in it
    ENTER 16
    UNP x24
    mov x0, x19
    mov w4, w25
    mov w5, #-1
    mov w6, #1<<UCF_BUILD
    bl _blk_bucket_empty
    cbz w0, 1f
    UNP x24
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w0, w25
    mov x1, sp
    bl bg_bucketmob
    ITEM w0, bucket
    bl bg_leaves
    mov w0, #CLICK
    LEAVE
1:  bl bg_default
    LEAVE
ds_empty:                           ; takes a fluid or powder snow
    ENTER
    UNP x24
    mov x0, x19
    mov w4, #0
    bl _blk_bucket_fill
    tbnz w0, #31, 1f
    mov w25, w0
    ITEM w9, lava_bucket
    ITEM w10, powder_snow_bucket
    cmp w0, w9
    mov w11, #SX_fill
    mov w12, #SX_fill_lava
    csel w11, w12, w11, eq
    cmp w0, w10
    mov w12, #SX_fill_snow
    csel w0, w12, w11, eq
    UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov s3, #1.0
    fmov s4, #1.0
    bl bg_snd
    GEV0 x24, fluid_pickup
    mov w0, w25
    bl bg_leaves
    mov w0, #CLICK
    LEAVE
1:  bl bg_default
    LEAVE
ds_flint:
    ENTER
    ADR x0, bg_cubeignite           ; sulfur cubes with TNT come before the block
    bl bg_front
    cbnz x0, 1f
    UNP x24
    mov x0, x19
    mov w4, w22
    bl _blk_ignite
    cbnz w0, 1f
    BNEB w26, tnt, 2f
    mov x0, x24
    bl _bx_tnt
    cbz w0, 2f
    mov x0, x24
    mov w1, #0
    bl _bx_remove
1:  bl bg_wearout
    add x0, x19, #LVL_RNG
    bl _lr_float
    LF s1, 0.4
    LF s2, 0.8
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, #1.0
    UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    mov w0, #SX_flint
    bl bg_snd
    mov w0, #0
    LEAVE
2:  mov w0, #FAIL
    LEAVE
ds_meal:
    ENTER
    UNP x24
    mov x0, x19
    mov w4, #-1
    bl _blk_bonemeal
    cbz w0, 1f
    bl bg_useone
    mov x0, x24
    mov w1, #1505
    mov w2, #15
    bl _bx_levent
    mov w0, #CLICK
    LEAVE
1:  mov w0, #FAIL
    LEAVE
ds_tnt:
    ENTER
    bl bg_cube
    cbz w0, 2f
    LEAVE
2:  ADR x9, _xpl_rules              ; without the rule tnt_explodes it stays in (tnt_prime_allowed); a cube swallows it all the same
    ldr w9, [x9]
    tst w9, #16                     ; XR_TNT of explode.s
    b.ne 3f
    mov w0, #FAIL
    LEAVE
3:  add x0, x19, #LVL_RNG
    bl _lr_double
    ldr d1, Ltau
    fmul d0, d0, d1
    UNP x24
    mov x0, x19
    mov w4, #80
    mov w5, #0
    bl _tnt_prime
    cbz x0, 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    mov w0, #SX_tnt
    bl bg_snd
1:  GEV0 x24, entity_place
    bl bg_useone
    mov w0, #CLICK
    LEAVE
.p2align 3
Ltau: .quad 0x401921fb60000000      ; (double)(float)(2 pi)
ds_glow:
    ENTER
    BNEB w26, respawn_anchor, 2f
    GP w26, charges
    cmp w0, #4
    b.ge 1f
    mov x0, x24
    mov w1, w26
    bl bg_charge
    bl bg_useone
    mov w0, #CLICK
    LEAVE
1:  mov w0, #FAIL
    LEAVE
2:  bl bg_default
    LEAVE
; bg_charge(x0 P, w1 anchor): RespawnAnchorBlock.charge
bg_charge:
    ENTER
    mov x23, x0
    mov w20, w1
    GP w20, charges
    add w21, w0, #1
    SP w20, charges, w21
    mov x0, x23
    mov w1, w20
    bl _bx_set3
    GEV0 x23, block_change, w20
    UNP x23
    mov w0, #SX_charge
    bl bg_sndb
    LEAVE
; bg_hivefull(w0 state) -> flags ge when it is a hive full of honey
bg_hivefull:
    str x30, [sp, #-16]!
    mov w1, #K_honey_level
    bl _bx_pget
    cmp w0, #5
    ldr x30, [sp], #16
    ret
; bg_hiveempty(x0 P, w1 state): the honey is gone (BeehiveBlock.resetHoneyLevel)
bg_hiveempty:
    ENTER
    mov x23, x0
    mov w20, w1
    SP w20, honey_level, #0
    mov x0, x23
    mov w1, w20
    bl _bx_set3
    LEAVE
; bg_shear(EN*, LVL*), x21 the shears -> w0 1 when it was shorn
bg_shear:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    GCALL _animal_shear
    cbnz w0, 1f
    ldr x0, [sp, #16]
    mov x1, x21
    GCALL _boss_shear
1:  ldp x29, x30, [sp], #32
    ret
ds_shears:
    ENTER DS_BYTES
    mov w0, w26
    bl bg_hivefull
    b.lt 1f
    mov w9, #-1
    str x24, [sp, #DS_CTX]
    str w9, [sp, #DS_CTX+8]
    mov x0, x24
    mov w1, w26
    CSTR x2, "minecraft:harvest/beehive"
    mov x3, x21
    ADR x4, bg_emitpop
    add x5, sp, #DS_CTX
    bl bg_roll
    UNP x24
    mov w0, #SX_hiveshear
    bl bg_sndb
    bl bg_hvdisp
    GEV0 x24, shear
    bl bg_wearout
    mov w0, #CLICK
    LEAVE
1:  UNP x24                         ; leads are cut off first (vanilla goes entity by entity: two in the block could differ)
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #1.0
    fadd d4, d1, d3
    fadd d5, d2, d3
    fadd d3, d0, d3
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, x19
    mov x1, sp
    GCALL _lead_shears
    cbnz w0, 3f
    ADR x0, bg_shear
    bl bg_front
    cbz x0, 2f
    GEV0 x24, shear
3:  bl bg_wearout
    mov w0, #CLICK
    LEAVE
2:  mov w0, #FAIL
    LEAVE
ds_bottle:
    ENTER 32
    mov w0, w26
    bl bg_hivefull
    b.lt 1f
    bl bg_hvdisp
    ITEM w0, honey_bottle
    bl bg_leaves
    b 2f
1:  FLU w9, w26
    and w9, w9, #0xff
    cmp w9, #1
    b.ne 3f
    mov x0, sp
    bl bg_mkwater
    mov x0, sp
    bl bg_remainder
2:  GEV0 x23, fluid_pickup
    mov w0, #SX_bottle_fill
    fmov s3, #1.0
    fmov s4, #1.0
    bl ds_sound
    mov w0, #0
    LEAVE
3:  bl bg_default
    LEAVE
ds_wax:
    ENTER
    mov x0, x24
    mov w1, w26
    bl bg_waxblock
    cbz w0, 1f
    mov w0, #SX_wax
    UNP x24
    bl bg_sndb
    bl bg_useone
    mov w0, #CLICK
    LEAVE
1:  bl bg_default
    LEAVE
; bg_waxblock(x0 P, w1 state) -> w0 1 when copper there got its wax (HoneycombItem.getWaxed)
bg_waxblock:
    ENTER
    mov x23, x0
    mov w20, w1
    BLKOF w9, w20
    ADR x10, _bx_wax
    ldrh w9, [x10, w9, uxtw #1]
    cbz w9, 9f
    sub w0, w9, #1
    mov w1, w20
    bl _bx_like
    mov w21, w0
    mov w1, w0
    mov x0, x23
    bl _bx_set3
    GEV0 x23, block_change, w21
    mov x0, x23
    mov w1, #3003
    mov w2, #0
    bl _bx_levent
    mov w9, #1
9:  mov w0, w9
    LEAVE
ds_potion:                          ; water makes mud
    ENTER
    mov x0, x21
    bl bg_iswater
    cbz w0, 1f
    BNTAG w26, convertible_to_mud, 1f
    mov w27, #10                    ; where five drops splash: only the draws
2:  add x0, x19, #LVL_RNG
    bl _lr_double
    subs w27, w27, #1
    b.ne 2b
    UNP x23
    mov w0, #SX_bottle_empty
    bl bg_sndb
    GEV0 x23, fluid_place
    DEFN w1, mud
    mov x0, x24
    bl _bx_set3
    ITEM w0, glass_bottle
    bl bg_leaves
    mov w0, #CLICK
    LEAVE
1:  bl bg_default
    LEAVE
ds_shulker:                         ; placed facing away, or up on a floor
    ENTER
    GETI x24, DD
    mov w9, w0
    mov w5, #DU
    cbz w9, 1f
    BSF w9, SF_AIR, 1f
    b 2f
1:  mov w5, w22
2:  UNP x24
    mov w6, w22
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w25
    mov x0, x19
    bl _place_dir
    tbnz w0, #31, 3f
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mov x0, x19
    mov x4, x21
    mov w5, #0
    bl bg_placed
    bl bg_useone
    mov w0, #CLICK
    LEAVE
3:  mov w0, #FAIL
    LEAVE
; ds_egg(x0 where "_spawn_egg" begins, x27 the item's name): SpawnEggItem
ds_egg:
    ENTER 64
    sub x2, x0, x27
    cmp x2, #60
    b.hi 8f
    mov x25, x2
    mov x0, sp
    mov x1, x27
    bl _memcpy
    strb wzr, [sp, x25]
    mov x0, x21
    GCALL _iu_egg_type              ; its entity data may name another one, or none: then it stays
    tbz w0, #31, 11f
    cmn w0, #2
    b.ne 91f
    mov x0, sp
    bl _ent_find
    tbnz w0, #31, 8f
11: mov w25, w0
    ; not a monster in a peaceful world
    ldr w9, [x19, #LVL_DIFFICULTY]
    cbnz w9, 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    mov w10, #ET_SIZE
    umaddl x9, w25, w10, x9
    ldrb w9, [x9, #ET_CATEGORY]
    cbz w9, 9f
1:  ; on top of what is in the cell
    movi d8, #0
    cmp w22, #DU
    b.eq 3f
    mov w0, w26
    bl _xpl_boxes
2:  cbz w1, 3f
    sub w1, w1, #1
    ldr d0, [x0, #32]
    add x0, x0, #48
    fmax d8, d8, d0
    b 2b
3:  UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d8
    fadd d2, d2, d3
    mov w1, w25
    mov w2, #SPAWN_DISPENSER
    bl bg_spawn
    cbz x0, 91f
    mov x1, x21
    bl _bg_eggdata
    GEV0 x23, entity_place
    bl bg_useone
9:  mov w0, #CLICK
    LEAVE
91: mov w0, #FAIL
    LEAVE
8:  bl bg_default
    LEAVE
; bg_front(x0 fn(EN*, LVL*) -> 1) -> x0 the first living entity in the block in front that fn says 1 for, or 0. In the
; order they joined the level (Horizon: by section, then that)
.set FRONTMAX, 32
bg_front:
    ENTER 48+8*FRONTMAX
    mov x25, x0
    UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #1.0
    fadd d4, d1, d3
    fadd d5, d2, d3
    fadd d3, d0, d3
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #FRONTMAX
    bl _ent_in_box
    mov w26, w0
    add x27, sp, #48
1:  cbz w26, 8f
    sub w26, w26, #1
    ldr x20, [x27], #8
    ldr w9, [x20, #EN_FLAGS]
    tbz w9, #0, 1b                  ; EF2_ALIVE
    ldr s0, [x20, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    mov x0, x20
    mov x1, x19
    blr x25
    cbz w0, 1b
    mov x0, x20
    LEAVE
8:  mov x0, #0
    LEAVE
; bg_yaw(w22 direction) -> s0 the yaw that looks there; up and down count as east (Direction.toYRot)
bg_yaw:
    ADR x9, Lyaws
    ldr s0, [x9, w22, uxtw #2]
    ret
.p2align 2
Lyaws: .float 270, 270, 180, 0, 90, 270     ; D U N S W E

ds_stand:                           ; dispense_armor_stand
    ENTER
    add x0, x19, #LVL_RNG           ; the yaw it is made with, which the dispenser's replaces
    bl _lr_float
    UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d8, d0, d3
    fmov d9, d1
    fadd d10, d2, d3
    fmov d0, d8
    fmov d2, d10
    ENTT w1, stand
    mov x0, x19
    bl _ent_spawn
    cbz x0, 9f
    mov x20, x0
    bl bg_yaw
    str s0, [x20, #EN_YAW]          ; its first tick turns the body too: done here, nothing ticks a stand
    str s0, [x20, #EN_PYAW]
    str s0, [x20, #EN_HEADYAW]
    str s0, [x20, #EN_PHEADYAW]
    str s0, [x20, #EN_BODYYAW]
    str s0, [x20, #EN_PBODYYAW]
    mov x0, x20
    mov x1, x21
    bl _iu_set_name
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #0.75
    LF s4, 0.8
    mov w0, #SX_stand
    bl bg_snd
9:  bl bg_useone
    mov w0, #CLICK
    LEAVE

ds_chest:                           ; dispense_chest
    ENTER
    adrp x0, _veh_chest@GOTPAGE
    ldr x0, [x0, _veh_chest@GOTPAGEOFF]
    bl bg_front
    cbz x0, 1f
    mov x20, x0
    add x0, x19, #LVL_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #LVL_RNG
    bl _lr_float
    fsub s0, s8, s0
    LF s1, 0.2
    fmov s2, #1.0
    fmul s0, s0, s1
    fadd s8, s0, s2
    ; entity.<donkey, mule, else llama>.chest: a rare event, so the name is looked up here
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    ldr w10, [x20, #EN_TYPE]
    mov w11, #ET_SIZE
    umaddl x9, w10, w11, x9
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    mov x25, x0
    CSTR x26, "minecraft:entity.donkey.chest"
    CSTR x1, "minecraft:donkey"
    bl _strcmp
    cbz w0, 2f
    CSTR x26, "minecraft:entity.mule.chest"
    mov x0, x25
    CSTR x1, "minecraft:mule"
    bl _strcmp
    cbz w0, 2f
    CSTR x26, "minecraft:entity.llama.chest"
2:  mov x0, x26
    bl _snd_find
    tbnz w0, #31, 3f
    mov w9, w0
    UNP x24
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov s3, #1.0
    fmov s4, s8
    mov w1, w9
    mov x0, x19
    bl _lvl_sound
3:  bl bg_useone
    mov w0, #CLICK
    LEAVE
1:  bl bg_default
    LEAVE

ds_brush:                           ; dispense_brush: a brush nobody can use stays in, unworn
    ENTER
    adrp x0, _animal_brush@GOTPAGE
    ldr x0, [x0, _animal_brush@GOTPAGEOFF]
    bl bg_front
    cbz x0, 1f
    mov x2, x0
    mov w1, #GE_entity_interact
    bl bg_gement
    mov x0, x21
    mov w1, #16
    add x2, x19, #LVL_RNG
    mov w3, #0
    bl _combat_durability
    mov w0, #CLICK
    LEAVE
1:  mov w0, #FAIL
    LEAVE

; ds_boat(x27 the item's name, which is the entity's too): dispense_boat. Only on water in front or below it
ds_boat:
    ENTER
    mov x0, x27
    bl _ent_find
    tbnz w0, #31, 8f
    mov w25, w0
    fmov d8, #1.0
    FLU w9, w26
    and w9, w9, #0xff
    cmp w9, #1                      ; water
    b.eq 1f
    BNSF w26, SF_AIR, 8f
    movi d8, #0
    GETI x24, DD
    FLU w9, w0
    and w9, w9, #0xff
    cmp w9, #1
    b.ne 8f
1:  mov x0, x23
    bl bg_center
    bl bg_step
    ldr d3, Lboatout
    fmadd d0, d16, d3, d0
    fmadd d2, d18, d3, d2
    ldr d3, Lvehout
    fmadd d1, d17, d3, d1
    fadd d1, d1, d8
    mov x0, x19
    mov w1, w25
    bl _ent_spawn
    cbz x0, 8f
    mov x20, x0
    bl _veh_boat_new
    mov x0, x20
    mov x1, x21
    bl _iu_set_name
    bl bg_yaw
    str s0, [x20, #EN_YAW]
    str s0, [x20, #EN_PYAW]
    bl bg_useone
    mov w0, #CLICK
    LEAVE
8:  bl bg_default
    LEAVE
.p2align 3
Lboatout: .double 1.25              ; 0.5625 + half a boat's width of 1.375
Lvehout: .double 1.125

; ds_cart(x27 the item's name, which is the entity's too): dispense_minecart. On a rail in front, or on one under the air
ds_cart:
    ENTER
    mov x0, x27
    bl _ent_find
    tbnz w0, #31, 8f
    mov w25, w0
    mov w0, w26
    bl bg_israil
    tbnz w0, #31, 1f
    ldr d8, Lcarton
    ldr d3, Lcartslope
    cmp w0, #1
    fcsel d8, d3, d8, eq
    b 2f
1:  BNSF w26, SF_AIR, 8f
    GETI x24, DD
    bl bg_israil
    tbnz w0, #31, 8f
    ldr d8, Lcartlow
    ldr d3, Lcartlows
    cmp w22, #DD
    ccmp w0, #1, #0, ne
    fcsel d8, d3, d8, eq
2:  mov x0, x23
    bl bg_center
    bl bg_step
    ldr d3, Lvehout
    fmadd d0, d16, d3, d0
    fmadd d2, d18, d3, d2
    frintm d1, d1
    fadd d1, d1, d17
    fadd d1, d1, d8
    mov x0, x19
    mov w1, w25
    GCALL _veh_cart_new
    cbz x0, 8f
    mov x1, x21
    bl _iu_set_name
    bl bg_useone
    mov w0, #CLICK
    LEAVE
8:  bl bg_default
    LEAVE
.p2align 3
Lcarton: .double 0.1
Lcartslope: .double 0.6
Lcartlow: .double -0.9
Lcartlows: .double -0.4
; bg_israil(w0 state) -> w0 -1 no rail, 0 level or a curve, 1 a slope
bg_israil:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w1, #C_BaseRail
    bl _bx_isa
    cbz w0, 1f
    ldr w0, [sp, #16]
    mov w1, #K_shape
    bl _bx_pget
    sub w0, w0, #RAIL_ASC_E         ; the four slopes follow each other
    cmp w0, #4
    cset w0, lo
    ldp x29, x30, [sp], #32
    ret
1:  mov w0, #-1
    ldp x29, x30, [sp], #32
    ret

ds_wither:                          ; dispense_wither_skull: completes a wither, or is worn
    ENTER
    BNSF w26, SF_AIR, 1f
    GOTO3 x24
    bl _boss_can_wither
    cbz w0, 1f
    DEFN w26, wither_skeleton_skull
    ADR x9, Lskullrot
    ldrb w9, [x9, w22, uxtw]
    SP w26, rotation, w9
    mov x0, x24
    mov w1, w26
    bl _bx_set3
    GEV0 x24, block_place
    mov x0, x24
    mov w1, w26
    mov w2, #NF_WITHER
    bl _bx_notify
    bl bg_useone
    mov w0, #CLICK
    LEAVE
1:  bl ds_head
    LEAVE
Lskullrot: .byte 0, 0, 8, 0, 4, 12  ; D U N S W E
.p2align 2
ds_golem:                           ; dispense_carved_pumpkin. The block's onPlace builds the golem
    ENTER
    BNSF w26, SF_AIR, 1f
    GOTO3 x24
    bl _boss_can_golem
    cbz w0, 1f
    DEFN w1, carved_pumpkin
    mov x0, x24
    bl _bx_set3
    GEV0 x24, block_place
    bl bg_useone
    mov w0, #CLICK
    LEAVE
1:  bl ds_head
    LEAVE

; ds_head: a wither skeleton skull or carved pumpkin that nobody can wear stays in
ds_head:
    str x30, [sp, #-16]!
    bl bg_wear1
    cmp w0, #0
    mov w9, #FAIL
    csel w0, w9, w0, eq
    ldr x30, [sp], #16
    ret
; ds_armour: onto the player or an armor stand in front whose slot is free, else the item flies out
ds_armour:
    str x30, [sp, #-16]!
    bl bg_wear1
    cbnz w0, 1f
    mov x0, x21
    bl _item_eqslot
    cbnz w0, 2f
    bl bg_cube
    cbnz w0, 1f
2:  bl bg_default
1:  ldr x30, [sp], #16
    ret
; bg_cube() -> w0 CLICK when a sulfur cube in front swallowed one of the stack, else 0 (sulfur_cube_swallow)
bg_cube:
    str x30, [sp, #-16]!
    ADR x0, bg_cubetakes
    bl bg_front
    cbz x0, 1f
    mov x1, x21
    GCALL _cube_feed
    bl bg_useone
    mov w0, #CLICK
1:  ldr x30, [sp], #16
    ret
bg_cubetakes:
    ldr w1, [x21, #SK_ITEM]
    adrp x16, _cube_takes@GOTPAGE
    ldr x16, [x16, _cube_takes@GOTPAGEOFF]
    br x16
bg_cubeignite:
    adrp x16, _cube_ignite@GOTPAGE
    ldr x16, [x16, _cube_ignite@GOTPAGEOFF]
    br x16
; bg_wear1() -> w0 CLICK, or 0 when nobody there can wear it (dispense_equipment): the player, then armor stands
; and mobs that pick things up, and those a saddle, horse armour or harness is for, in the order they joined. Armour always
; makes the generic sound. What a mob was given drops for certain
bg_wear1:
    ENTER 16
    mov x0, x21                     ; the stack's own component counts
    bl _item_eqslot
    mov w26, w0
    str w1, [sp]                    ; 0 = not for players
    str xzr, [sp, #8]
    cbz w26, 8f
    cmp w26, #7
    b.hi 8f
    b.eq 7f                         ; no player wears a saddle or
    cmp w26, #5
    b.eq 7f                         ; an animal's armour
    ldr w9, [sp]
    cbz w9, 7f
    mov x0, x19
    bl bg_playerbox
    b.eq 7f
    UNP x24
    scvtf d16, w1
    scvtf d17, w2
    scvtf d18, w3
    fmov d7, #1.0
    fadd d19, d16, d7
    fadd d20, d17, d7
    fadd d21, d18, d7
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 7f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 7f
    ADR x9, _ent_g
    ldr x27, [x9, #G_INV]
    cbz x27, 7f
    add w9, w26, #35                ; feet 36 to head 39, off hand 40
    mov w10, #40
    cmp w26, #6
    csel w9, w10, w9, eq
    add x25, x27, x9, lsl #5
    mov x0, x25
    bl _item_empty
    cbz w0, 7f
    mov x0, x25
    mov x1, x21
    mov w2, #1
    bl _item_split
    ldr w9, [x27, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x27, #IV_CHANGED]
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    mov w9, #SX_equip
    str w9, [sp, #4]
    b 6f
7:  mov w0, #SX_equip
    str w0, [sp, #4]
    cmp w26, #7                     ; the slot's number: feet 2 to head 5, off hand 1, body 6, saddle 7
    b.eq 71f
    add w9, w26, #1
    cmp w26, #6
    csinc w26, w9, wzr, ne
    cmp w26, #6
    b.ne 72f
71: bl bg_beastly
    cbz w0, 8f
    str w0, [sp, #4]
72:
    ADR x9, bg_wearslot
    str w26, [x9]
    ADR x0, bg_wearer
    bl bg_front
    cbz x0, 8f
    mov x25, x0
    mov w0, w26
    bl bg_wornat
    mov x1, x21
    mov w2, #1
    bl _item_split
    ENTT w9, stand
    ldr w10, [x25, #EN_TYPE]
    cmp w9, w10
    b.eq 1f
    ldr w9, [x25, #EN_FLAGS]        ; setPersistenceRequired
    orr w9, w9, #EF2_PERSIST
    str w9, [x25, #EN_FLAGS]
    str x25, [sp, #8]               ; only a mob is named as who put it on
    cmp w26, #6                     ; saddles and body armour always drop
    b.hs 1f
    mov x0, x25
    mov w1, w26
    fmov s0, #2.0                   ; Mob.setGuaranteedDrop
    GCALL _gear_set_chance
1:  ldp d0, d1, [x25, #EN_POS]
    ldr d2, [x25, #EN_POS+16]
6:  fmov s3, #1.0
    fmov s4, #1.0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ldr w0, [sp, #4]
    bl bg_snd
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #GE_equip
    ldr x2, [sp, #8]
    bl bg_geat
    mov w0, #CLICK
    LEAVE
8:  mov w0, #0
    LEAVE
.zerofill __DATA,__bss,bg_wearslot,4,2
.zerofill __DATA,__bss,bg_beast,8,2 ; what bg_beastly found: i32 the entity type, i32 the tag of those that may wear it
; bg_wornat(w0 slot, x25 EN*) -> x0 SK* where it wears that. Body armour is in the chest slot (mount.s)
bg_wornat:
    cmp w0, #7
    b.eq 1f
    mov w9, #4
    cmp w0, #6
    csel w9, w9, w0, eq
    add x0, x25, #EN_EQUIP
    add x0, x0, w9, uxtw #4
    add x0, x0, w9, uxtw #4
    ret
1:  mov x0, x25
    mov w1, #1
    b _mount_saddle
; bg_beastly(x21 stack, w26 slot 6 or 7) -> w0 the sound of a saddle, horse armour or harness, and bg_beast is set; 0 for
; what else goes onto an animal (nobody a dispenser could dress wears it). By the items' own tags, not the stack's
bg_beastly:
    ENTER
    ENTT w22, horse
    mov w20, #SX_horsesaddle
    CSTR x19, "minecraft:can_equip_saddle"
    cmp w26, #7
    b.eq 3f
    ldr w0, [x21, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x23, x0
    mov w20, #SX_horsearmor
    CSTR x19, "minecraft:can_wear_horse_armor"
    CSTR x1, "_horse_armor"
    bl bg_ends
    cbnz x0, 3f
    ENTT w22, happy_ghast
    mov w20, #SX_harness
    CSTR x19, "minecraft:can_equip_harness"
    mov x0, x23
    CSTR x1, "_harness"
    bl bg_ends
    cbnz x0, 3f
    mov w0, #0
    LEAVE
3:  mov w0, #2                      ; entity types
    mov x1, x19
    bl _tag_find
    ADR x9, bg_beast
    stp w22, w0, [x9]
    mov w0, w20
    LEAVE
; bg_wearer(EN*, LVL*) -> w0 1: a stand or mob that takes something into its free place bg_wearslot. ArmorStand.isDisabled,
; mob_can_dispenser_equip for the mobs that pick things up (villagers always do)
bg_wearer:
    ENTER
    mov x19, x0
    ADR x9, bg_wearslot
    ldr w20, [x9]
    ldr w10, [x19, #EN_TYPE]
    cmp w20, #6
    b.hs 6f
    ENTT w9, stand
    cmp w9, w10
    b.ne 2f
    ldr w9, [x19, #SD_SLOTS]        ; EquipmentSlot.getFilterBit: feet 1 to head 4, off hand 5
    sub w10, w20, #1
    mov w11, #5
    cmp w20, #1
    csel w10, w11, w10, eq
    lsr w9, w9, w10
    tbnz w9, #0, 8f
    b.ne 5f
    ldr w9, [x19, #SD_BITS]         ; a hand needs arms
    tbz w9, #SD_ARMS, 8f
    b 5f
2:  ENTT w9, villager
    cmp w9, w10
    b.eq 5f
    mov x0, x19
    bl _entsave_hostile
    cbz w0, 8f
    ldr w9, [x19, #EN_DATA0+8]
    tbz w9, #4, 8f               ; hostile.s HDF_LOOT
5:  mov w0, w20
    mov x25, x19
    bl bg_wornat
    bl _item_empty
    LEAVE
6:  ADR x9, bg_beast                ; mob_can_use_slot and mob_can_dispenser_equip of horses and happy ghasts
    ldp w11, w0, [x9]
    cmp w10, w11
    b.ne 8f
    mov w1, w10
    bl _tag_has
    cbz w0, 8f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1             ; EF2_BABY
    ENTT w10, happy_ghast
    ldr w11, [x19, #EN_TYPE]
    cmp w10, w11
    b.eq 7f
    ldr w10, [x19, #EN_DATA0+8]     ; passive.s P_BITS: a horse is tame, and for a saddle grown
    tbz w10, #1, 8f                 ; PB_TAME
    cmp w20, #7
    b.ne 5b
7:  cbz w9, 5b
8:  mov w0, #0
    LEAVE

; ================================================================ items that carry a block entity
; hc/block_entity_item.rs: what a type of block entity shares with its item. Placing gives it the stack's components, a
; drop or a copy gets them back. Everything goes through the saved form, so whatever loads a chunk reads this too.
; Per type: names, an empty one, then its parts {u8 PT_, key in the saved data, component}, and a 0.
.set PT_SAME, 1                     ; both hold the same value
.set PT_SIGN, 2                     ; the same, but without the component a new sign keeps its own text
.set PT_POT, 3                      ; a pot's one item: slot 0 of the container
.set PT_WAXED, 4
.set PT_LOOT, 5                     ; the table and its seed
.set PT_DROP, 6                     ; not for the item
.set PT_ITEMS, 0x40                 ; + slots
.macro PART code, key, comp=""
    .byte \code
    .asciz "\key"
    .asciz "\comp"
.endm
.macro PBOX slots
    PART PT_SAME, "CustomName", "minecraft:custom_name"
    PART PT_SAME, "lock", "minecraft:lock"
    PART PT_ITEMS+\slots, "Items", "minecraft:container"
.endm
.section __TEXT,__const
Lparts:
    .asciz "minecraft:chest"
    .asciz "minecraft:trapped_chest"
    .asciz "minecraft:barrel"
    .asciz "minecraft:shulker_box"
    .byte 0
    PBOX 27
    PART PT_LOOT, "LootTable", "minecraft:container_loot"
    .byte 0
    .asciz "minecraft:dispenser"
    .asciz "minecraft:dropper"
    .asciz "minecraft:crafter"
    .byte 0
    PBOX 9
    PART PT_LOOT, "LootTable", "minecraft:container_loot"
    .byte 0
    .asciz "minecraft:hopper"
    .byte 0
    PBOX 5
    PART PT_LOOT, "LootTable", "minecraft:container_loot"
    .byte 0
    .asciz "minecraft:furnace"
    .asciz "minecraft:smoker"
    .asciz "minecraft:blast_furnace"
    .byte 0
    PBOX 3
    .byte 0
    .asciz "minecraft:brewing_stand"
    .byte 0
    PBOX 5
    .byte 0
    .asciz "minecraft:beacon"
    .byte 0
    PART PT_SAME, "CustomName", "minecraft:custom_name"
    PART PT_SAME, "lock", "minecraft:lock"
    .byte 0
    .asciz "minecraft:enchanting_table"
    .byte 0
    PART PT_SAME, "CustomName", "minecraft:custom_name"
    .byte 0
    .asciz "minecraft:command_block"
    .byte 0
    PART PT_SAME, "CustomName", "minecraft:custom_name"
    PART PT_DROP, "conditionMet"
    PART PT_DROP, "powered"
    .byte 0
    .asciz "minecraft:campfire"
    .byte 0
    PART PT_ITEMS+4, "Items", "minecraft:container"
    .byte 0
    .asciz "minecraft:chiseled_bookshelf"
    .byte 0
    PART PT_ITEMS+6, "Items", "minecraft:container"
    .byte 0
    .asciz "minecraft:shelf"
    .byte 0
    PART PT_ITEMS+3, "Items", "minecraft:container"
    .byte 0
    .asciz "minecraft:beehive"
    .byte 0
    PART PT_SAME, "bees", "minecraft:bees"
    .byte 0
    .asciz "minecraft:banner"
    .byte 0
    PART PT_SAME, "patterns", "minecraft:banner_patterns"
    PART PT_SAME, "CustomName", "minecraft:custom_name"
    .byte 0
    .asciz "minecraft:decorated_pot"
    .byte 0
    PART PT_SAME, "sherds", "minecraft:pot_decorations"
    PART PT_POT, "item", "minecraft:container"
    .byte 0
    .asciz "minecraft:sign"
    .asciz "minecraft:hanging_sign"
    .byte 0
    PART PT_SIGN, "front_text", "minecraft:sign_text_front"
    PART PT_SIGN, "back_text", "minecraft:sign_text_back"
    PART PT_WAXED, "is_waxed", "minecraft:waxed"
    .byte 0
    .asciz "minecraft:skull"
    .byte 0
    PART PT_SAME, "profile", "minecraft:profile"
    PART PT_SAME, "note_block_sound", "minecraft:note_block_sound"
    PART PT_SAME, "custom_name", "minecraft:custom_name"
Lnoparts:
    .byte 0
    .byte 0
Loponly:                            ; types whose data only an operator places
    .asciz "minecraft:command_block"
    .asciz "minecraft:lectern"
    .asciz "minecraft:sign"
    .asciz "minecraft:hanging_sign"
    .asciz "minecraft:mob_spawner"
    .asciz "minecraft:trial_spawner"
    .byte 0
Lmeta:                              ; what a block entity's own data does not count (saveCustomOnly)
    .asciz "id"
    .asciz "x"
    .asciz "y"
    .asciz "z"
    .asciz "keepPacked"
    .asciz "components"
    .byte 0
Lpotsides:
    .asciz "back"
    .asciz "front"
    .asciz "left"
    .asciz "right"
    .byte 0
Lnotparts:                          ; components that never become the block entity's own
    .asciz "minecraft:block_entity_data"
    .asciz "minecraft:block_state"
    .byte 0
.text
.p2align 2
; bg_skipstr(x0 cstr) -> x0 behind its end. Leaf, w9
bg_skipstr:
1:  ldrb w9, [x0], #1
    cbnz w9, 1b
    ret
; bg_partnext(x0 part) -> x0 the next one, w1 its code, 0 at the end. Leaf, w9
bg_partnext:
    add x0, x0, #1
1:  ldrb w9, [x0], #1
    cbnz w9, 1b
2:  ldrb w9, [x0], #1
    cbnz w9, 2b
    ldrb w1, [x0]
    ret
; bg_parts(x0 type name) -> x0 its first part
bg_parts:
    ENTER
    mov x19, x0
    ADR x20, Lparts
1:  mov w21, #0                     ; 1 this group has it
2:  ldrb w9, [x20]
    cbz w9, 3f
    mov x0, x20
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    csinc w21, w21, wzr, ne
    mov x0, x20
    bl bg_skipstr
    mov x20, x0
    b 2b
3:  add x20, x20, #1
    cbnz w21, 8f
    ldrb w1, [x20]
    mov x0, x20
4:  cbz w1, 5f
    bl bg_partnext
    b 4b
5:  add x20, x0, #1
    ADR x9, Lnoparts
    cmp x20, x9
    b.ls 1b
    ADR x20, Lnoparts
8:  mov x0, x20
    LEAVE
; bg_keyis(x0 const NV *entry, x1 cstr) -> w0 1 when that is its key
bg_keyis:
    ldr x9, [x0, #NV_KEY]
    ldr w10, [x0, #NV_KEYLEN]
1:  ldrb w11, [x1], #1
    cbz w10, 2f
    ldrb w12, [x9], #1
    sub w10, w10, #1
    cmp w11, w12
    b.eq 1b
    mov w0, #0
    ret
2:  cmp w11, #0
    cset w0, eq
    ret
; bg_keyin(x0 const NV *entry, x1 strings and an empty one) -> w0 1 when its key is among them
bg_keyin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
1:  ldrb w9, [x1]
    cbz w9, 2f
    bl bg_keyis
    cbnz w0, 3f
    ldr x0, [sp, #24]
    bl bg_skipstr
    mov x1, x0
    str x1, [sp, #24]
    ldr x0, [sp, #16]
    b 1b
2:  mov w0, #0
3:  ldp x29, x30, [sp], #32
    ret
; bg_partof(x0 const NV *entry, x1 parts, w2 0 look at the keys, 1 at the components) -> w0 PT_ of the part that has it,
; 0 none
bg_partof:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldrb w22, [x20]
1:  cbz w22, 9f
    add x0, x20, #1
    cbz w21, 2f
    bl bg_skipstr
2:  mov x1, x0
    mov x0, x19
    bl bg_keyis
    cbnz w0, 9f
    ; the seed belongs to the loot table
    cmp w22, #PT_LOOT
    b.ne 3f
    cbnz w21, 3f
    mov x0, x19
    CSTR x1, "LootTableSeed"
    bl bg_keyis
    cbnz w0, 9f
3:  mov x0, x20
    bl bg_partnext
    mov x20, x0
    mov w22, w1
    b 1b
9:  mov w0, w22
    LEAVE
; bg_find(x0 NV *out, x1 const NV *compound, x2 const NV *entry) -> w0 type of the entry with the same key, or 0
bg_find:
    ENTER 32+NV_SIZE+80
    mov x19, x0
    mov x20, x1
    ldr w9, [x2, #NV_KEYLEN]
    cmp w9, #79
    b.hi 8f
    mov x21, x9
    add x0, sp, #80
    ldr x1, [x2, #NV_KEY]
    mov x2, x21
    bl _memcpy
    add x9, sp, #80
    strb wzr, [x9, x21]
    mov x0, x19
    mov x1, x20
    add x2, sp, #80
    bl _nbtr_get
    LEAVE
8:  mov w0, #0
    LEAVE
; bg_saveas(x0 NW*, x1 const NV *entry of a compound, x2 key): its value under another key
bg_saveas:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #NW_LEN]
    mov x1, x2
    mov w2, #0
    bl _nbtw_byte                   ; type, key, one byte: the type is put right, the byte goes
    ldp x9, x10, [x19, #NW_BUF]
    ldr w11, [x20, #NV_TYPE]
    strb w11, [x9, x21]
    sub x10, x10, #1
    str x10, [x19, #NW_LEN]
    ldr x1, [x20, #NV_KEY]
    ldr w9, [x20, #NV_KEYLEN]
    add x1, x1, x9
    ldr x2, [x20, #NV_END]
    sub x2, x2, x1
    mov x0, x19
    bl _nbtw_raw
    LEAVE
; _bg_merge(x0 NW*, x1 const NV *base, x2 const NV *more): the entries of both, more's win, compounds inside too
; (data_cmd.rs merge_compound)
FN _bg_merge
bg_merge:
    ENTER 32+2*NV_SIZE              ; NI, entry at 32, its fellow at 80
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 3f
    mov w22, w0
    add x0, sp, #80
    mov x1, x21
    add x2, sp, #32
    bl bg_find
    add x1, sp, #32
    cbz w0, 2f
    add x1, sp, #80
    cmp w0, #TAG_COMPOUND
    ccmp w22, #TAG_COMPOUND, #0, eq
    b.ne 2f
    mov x0, x19
    add x1, sp, #80
    bl bg_beginas
    mov x0, x19
    add x1, sp, #32
    add x2, sp, #80
    bl bg_merge
    mov x0, x19
    bl _nbtw_end
    b 1b
2:  mov x0, x19
    bl _save_entry
    b 1b
3:  mov x0, sp                      ; what only more has
    mov x1, x21
    bl _nbtr_iter
4:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #80
    mov x1, x20
    add x2, sp, #32
    bl bg_find
    cbnz w0, 4b
    mov x0, x19
    add x1, sp, #32
    bl _save_entry
    b 4b
9:  LEAVE
; _bg_op() -> w0 1 when the player whose turn it is may load any data (PlayerList.isOp, acting_player_is_op): the host with
; commands. Guests have level 0
FN _bg_op
    adrp x9, _srv_who@GOTPAGE
    ldr x9, [x9, _srv_who@GOTPAGEOFF]
    ldr w9, [x9]
    mov w0, #0
    cbnz w9, 1f
    adrp x16, _gm_allowed@GOTPAGE
    ldr x16, [x16, _gm_allowed@GOTPAGEOFF]
    br x16
1:  ret

; _bg_eggdata(EN*, x1 const SK* the egg it came from) -> x0 EN*, another one when it was read again: the egg's custom_name,
; custom_data and entity_data are the mob's now (g/mobs/creatures/mod.rs apply_spawn_egg_entity_data; block_entity_item.rs
; spawn_egg_entity_data: only for the type it names, some types only for an operator). For a mob that is new
.set EG_DATA, 0                     ; NV the entity data
.set EG_CUST, 48                    ; NV custom_data
.set EG_OWN, 96                     ; NV what the mob writes
.set EG_E, 144                      ; NV
.set EG_MORE, 192                   ; NW what is laid over that
.set EG_NW, 224                     ; NW
.set EG_OUT, 256                    ; NW
.set EG_IT, 288                     ; NI
.set EG_STR, 320
.set EG_CAP, 144
.set EG_SIZE, EG_STR+EG_CAP
FN _bg_eggdata
    ENTER EG_SIZE
    mov x19, x0
    mov x20, x1
    ldr x9, [x20, #SK_COMP]
    cbz x9, 9f
    ; does the data count?
    mov x0, x20
    CSTR x1, "minecraft:entity_data"
    add x2, sp, #EG_DATA
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    cset w21, eq
    b.ne 3f
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    mov x24, x0
    add x0, sp, #EG_E
    add x1, sp, #EG_DATA
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 2f                         ; without an id it is the egg's own
    add x0, sp, #EG_E
    add x1, sp, #EG_STR
    mov x2, #EG_CAP
    bl _nbtr_str
    add x0, sp, #EG_STR
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    add x9, x24, #10                ; "minecraft:"
    csel x0, x24, x9, ne
    add x1, sp, #EG_STR
    bl _strcmp
    cmp w0, #0
    csel w21, w21, wzr, eq
2:  cbz w21, 3f
    ADR x25, Leggop
21: ldrb w9, [x25]
    cbz w9, 3f
    mov x0, x25
    mov x1, x24
    bl _strcmp
    cbz w0, 22f
    mov x0, x25
    bl bg_skipstr
    mov x25, x0
    b 21b
22: bl _bg_op
    mov w21, w0
3:  mov x0, x20
    CSTR x1, "minecraft:custom_data"
    add x2, sp, #EG_CUST
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    cset w22, eq
    orr w9, w21, w22
    cbnz w9, 4f
    mov x0, x19                     ; only a name, or nothing
    mov x1, x20
    bl _name_from_item
    b 9f
    ; what the egg says, as one compound: name and data first, the entity data over them
4:  add x0, sp, #EG_NW
    bl _nbtw_init
    add x0, sp, #EG_NW
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    add x2, sp, #EG_E
    bl _item_comp_get
    cbz w0, 5f
    add x0, sp, #EG_NW
    add x1, sp, #EG_E
    CSTR x2, "CustomName"
    bl bg_saveas
5:  cbz w22, 6f
    add x0, sp, #EG_NW
    add x1, sp, #EG_CUST
    CSTR x2, "data"
    bl bg_saveas
6:  add x0, sp, #EG_NW
    bl _nbtw_end
    add x0, sp, #EG_E
    ldp x1, x2, [sp, #EG_NW+NW_BUF]
    bl _nbtr_root
    add x0, sp, #EG_MORE
    bl _nbtw_init
    add x0, sp, #EG_MORE
    CSTR x1, ""
    bl _nbtw_begin
    cbnz w21, 61f
    add x9, sp, #EG_DATA            ; an empty compound in place of data that does not count
    ADR x10, Lnoparts
    add x11, x10, #1
    stp x10, x11, [x9, #NV_PTR]
    mov w10, #TAG_COMPOUND
    stp w10, wzr, [x9, #NV_TYPE]
    stp wzr, wzr, [x9, #NV_ELEM]
61: add x0, sp, #EG_MORE
    add x1, sp, #EG_E
    add x2, sp, #EG_DATA
    bl bg_merge
    add x0, sp, #EG_MORE
    bl _nbtw_end
    add x0, sp, #EG_DATA
    ldp x1, x2, [sp, #EG_MORE+NW_BUF]
    bl _nbtr_root
    ; and the mob with that over it; its type, UUID and riders stay out of it
    add x0, sp, #EG_NW
    bl _nbtw_free
    add x0, sp, #EG_NW
    bl _nbtw_init
    add x0, sp, #EG_NW
    CSTR x1, ""
    mov x2, x19
    bl _entsave_put
    add x0, sp, #EG_OWN
    ldp x1, x2, [sp, #EG_NW+NW_BUF]
    bl _nbtr_root
    mov w23, w0
    cbz w23, 8f
    add x0, sp, #EG_OUT
    bl _nbtw_init
    add x0, sp, #EG_OUT
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #EG_IT
    add x1, sp, #EG_OWN
    bl _nbtr_iter
7:  add x0, sp, #EG_IT
    add x1, sp, #EG_E
    bl _nbtr_next
    cbz w0, 73f
    mov w24, w0
    add x0, sp, #EG_E
    ADR x1, Leggown
    bl bg_keyin
    cbnz w0, 71f                    ; id, UUID: as they are
    add x0, sp, #EG_E
    ADR x1, Leggnot
    bl bg_keyin
    cbnz w0, 7b
    add x0, sp, #EG_CUST            ; free by now
    add x1, sp, #EG_DATA
    add x2, sp, #EG_E
    bl bg_find
    cbz w0, 71f
    cmp w0, #TAG_COMPOUND
    ccmp w24, #TAG_COMPOUND, #0, eq
    b.ne 7b                         ; the egg's comes below
    add x0, sp, #EG_OUT
    add x1, sp, #EG_E
    bl bg_beginas
    add x0, sp, #EG_OUT
    add x1, sp, #EG_E
    add x2, sp, #EG_CUST
    bl bg_merge
    add x0, sp, #EG_OUT
    bl _nbtw_end
    b 7b
71: add x0, sp, #EG_OUT
    add x1, sp, #EG_E
    bl _save_entry
    b 7b
73: add x0, sp, #EG_IT              ; what only the egg has, or has as something else
    add x1, sp, #EG_DATA
    bl _nbtr_iter
74: add x0, sp, #EG_IT
    add x1, sp, #EG_E
    bl _nbtr_next
    cbz w0, 76f
    mov w24, w0
    add x0, sp, #EG_E
    ADR x1, Leggown
    bl bg_keyin
    cbnz w0, 74b
    add x0, sp, #EG_E
    ADR x1, Leggnot
    bl bg_keyin
    cbnz w0, 74b
    add x0, sp, #EG_CUST
    add x1, sp, #EG_OWN
    add x2, sp, #EG_E
    bl bg_find
    cmp w0, #TAG_COMPOUND
    ccmp w24, #TAG_COMPOUND, #0, eq
    b.eq 74b
    add x0, sp, #EG_OUT
    add x1, sp, #EG_E
    bl _save_entry
    b 74b
76: add x0, sp, #EG_OUT
    bl _nbtw_end
    add x0, sp, #EG_OWN
    ldp x1, x2, [sp, #EG_OUT+NW_BUF]
    bl _nbtr_root
    ldr w23, [x19, #EN_ID]
    mov w0, w23
    orr x0, x0, #1<<33              ; a handle of gamecmd.s
    add x1, sp, #EG_OWN
    GCALL _gc_ent_get
    mov w0, w23
    bl _ent_by_id
    mov x19, x0
    add x0, sp, #EG_OUT
    bl _nbtw_free
8:  add x0, sp, #EG_MORE
    bl _nbtw_free
    add x0, sp, #EG_NW
    bl _nbtw_free
9:  mov x0, x19
    LEAVE
.section __TEXT,__const
Leggop: .asciz "minecraft:falling_block" ; block_entity_item.rs egg_op_only
    .asciz "minecraft:command_block_minecart"
    .asciz "minecraft:spawner_minecart"
    .byte 0
Leggown: .asciz "id"
    .asciz "UUID"
    .byte 0
Leggnot: .asciz "Passengers"
    .byte 0
.section __DATA,__fallback
.p2align 3
    .quad 0                         ; the linker takes the first label of a section as a strong one
.globl _srv_who                     ; serve.s
.weak_definition _srv_who
_srv_who: .quad 0
.text
.p2align 2
; bg_beginas(x0 NW*, x1 const NV *entry): opens a compound of the same key
bg_beginas:
    ldr x9, [x1, #NV_KEY]
    ldr w2, [x1, #NV_KEYLEN]
    sub x1, x9, #3                  ; type, u16 length, key
    add x2, x2, #3
    b _nbtw_raw
; bg_slots(x0 const NV *list, w1 slots, x2 key of the slot number) -> w0 entries that name a slot below that
bg_slots:
    ENTER 32+2*NV_SIZE
    mov w19, w1
    mov x20, x2
    mov w21, #0
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #32
    mov w1, w19
    mov x2, x20
    bl bg_slot
    tbnz w0, #31, 1b
    add w21, w21, #1
    b 1b
9:  mov w0, w21
    LEAVE
; bg_slot(x0 const NV *entry, w1 slots, x2 key) -> w0 its slot, -1 none or too high
bg_slot:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #16]
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #32
    bl _nbtr_int
    ldr w9, [sp, #16]
    cmp x0, x9
    b.hs 8f
    ldp x29, x30, [sp], #80
    ret
8:  mov w0, #-1
    ldp x29, x30, [sp], #80
    ret
; bg_putslots(x0 NW*, x1 const NV *list of {slot, item}, w2 slots): as the Items of a block entity
bg_putslots:
    ENTER 32+2*NV_SIZE              ; NI, entry at 32, item at 80
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, x20
    mov w1, w21
    CSTR x2, "slot"
    bl bg_slots
    mov w3, w0
    mov x0, x19
    CSTR x1, "Items"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #32
    mov w1, w21
    CSTR x2, "slot"
    bl bg_slot
    tbnz w0, #31, 1b
    mov w22, w0
    mov x0, x19                     ; an element of a list has no head
    CSTR x1, "Slot"
    mov w2, w22
    bl _nbtw_byte
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "item"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    mov x0, x19
    add x1, sp, #80
    mov x2, #0
    bl bg_entries
2:  mov x0, x19
    bl _nbtw_end
    b 1b
9:  LEAVE
; bg_entries(x0 NW*, x1 const NV *compound, x2 0 or a key): all its entries. With a key: without that one and without a
; count of 1 (ItemStackTemplate)
bg_entries:
    ENTER 32+NV_SIZE
    mov x19, x0
    mov x20, x2
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    cbz x20, 2f
    add x0, sp, #32
    mov x1, x20
    bl bg_keyis
    cbnz w0, 1b
    add x0, sp, #32
    CSTR x1, "count"
    bl bg_keyis
    cbz w0, 2f
    add x0, sp, #32
    bl _nbtr_int
    cmp x0, #1
    b.eq 1b
2:  mov x0, x19
    add x1, sp, #32
    bl _save_entry
    b 1b
9:  LEAVE
; bg_putbox(x0 NW*, x1 const NV *Items, w2 slots): as the component minecraft:container
bg_putbox:
    ENTER 32+NV_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, x20
    mov w1, w21
    CSTR x2, "Slot"
    bl bg_slots
    cbz w0, 9f                      ; empty: what the item has anyway
    mov w3, w0
    mov x0, x19
    CSTR x1, "minecraft:container"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #32
    mov w1, w21
    CSTR x2, "Slot"
    bl bg_slot
    tbnz w0, #31, 1b
    mov w1, w0
    mov x0, x19
    add x2, sp, #32
    bl bg_putone
    b 1b
9:  LEAVE
; bg_putone(x0 NW*, w1 slot, x2 const NV *item): {slot, item} as an element of a list
bg_putone:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov w2, w1
    CSTR x1, "slot"
    bl _nbtw_int
    ldr x0, [sp, #16]
    CSTR x1, "item"
    bl _nbtw_begin
    ldp x0, x1, [sp, #16]
    CSTR x2, "Slot"
    bl bg_entries
    ldr x0, [sp, #16]
    bl _nbtw_end
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _nbtw_end
; bg_isbricks(x0 const NV *pot_decorations) -> w0 1: four bricks, what every pot has by itself
bg_isbricks:
    ENTER 2*NV_SIZE
    mov x19, x0
    ADR x20, Lpotsides
1:  ldrb w9, [x20]
    cbz w9, 8f
    mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _nbtr_get
    mov x21, sp
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "id"
    bl _nbtr_get
    add x21, sp, #NV_SIZE
2:  cmp w0, #TAG_STRING
    b.ne 9f
    mov x0, x21
    CSTR x1, "minecraft:brick"
    bl _nbtr_is
    cbz w0, 9f
    mov x0, x20
    bl bg_skipstr
    mov x20, x0
    b 1b
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _bg_placed(LVL*, w1 x, w2 y, w3 z, x4 const SK*): the block there was placed from this stack: its block entity takes
; the components (BlockItem.updateCustomBlockEntityTag, applyComponentsFromItemStack, updateBlockStateFromTag). After
; _place_block, before the item is used up. A creative player counts as an operator
FN _bg_placed
    mov w5, #0
    ADR x9, _ent_g
    ldp x9, x10, [x9, #G_PLAYER]
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w5, eq
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x4, [sp, #16]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    bl bg_placed
    ldp x0, x4, [sp, #16]
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    GCALL _cb_placed                ; CommandBlock.setPlacedBy
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    GCALL _sbk_placed               ; StructureBlock.setPlacedBy
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    ldr w9, [x0, #LVL_AUTH]
    cbz w9, 9f                      ; the server says when
    mov w4, #0
    bl bg_uisign                    ; a sign: its front is written at once (use_hand.rs open_text_edit)
9:
    ldp x29, x30, [sp], #48
    ret
; bg_placed: the same with w5 1 for somebody who may place operators' data
.set PLC_OUT, 32                    ; NW
.set PLC_ROOT, 64                   ; NV of the block entity as it is
.set PLC_DATA, 112                  ; NV minecraft:block_entity_data
.set PLC_COMP, 160                  ; NV the stack's components
.set PLC_E, 208                     ; NV
.set PLC_V, 256                     ; NV
.set PLC_IT, 304                    ; NI
.set PLC_SIZE, 336
; x19 BE*, x20 SK*, x21 parts, w22 1 = the stack has data for this type, w23 1 = it has components, x24 type name,
; x25 the part at work, x26 its component, w27 its code
bg_placed:
    ENTER PLC_SIZE
    mov x20, x4
    mov w22, w5
    ldr x23, [x20, #SK_COMP]
    mov x25, x0
    PK x26, w1, w2, w3
    bl _lvl_be
    mov x19, x0
    ADR x28, _bx
    str x25, [x28, #BX_LVL]
    cbz x23, 1f
    add x0, sp, #PLC_COMP
    add x1, x23, #CM_BYTES
    ldr w2, [x23, #CM_LEN]
    bl _nbtr_root
    mov w23, w0
    cbz w23, 1f
    mov x0, x26
    add x1, sp, #PLC_COMP
    bl bg_blockstate
1:  cbz x19, 99f
    CSTR x0, "minecraft:block_entity_type"
    ldr w1, [x19, #BE_TYPE]
    bl _reg_name
    mov x24, x0
    cbz x0, 99f
    bl bg_parts
    mov x21, x0
    cbnz w23, 2f
    mov x0, x24                     ; without components only a pot is not what it was made as
    CSTR x1, "minecraft:decorated_pot"
    bl _strcmp
    cbnz w0, 99f
2:  mov x0, sp
    bl _nbtw_init
    add x0, sp, #PLC_OUT
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #PLC_ROOT
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 98f
    ; the stack's data counts when it is for this type, and some types only for an operator
    mov w9, w22
    mov w22, #0
    cbz w23, 4f
    cbnz w9, 32f
    ADR x25, Loponly
3:  ldrb w9, [x25]
    cbz w9, 32f
    mov x0, x25
    mov x1, x24
    bl _strcmp
    cbz w0, 4f
    mov x0, x25
    bl bg_skipstr
    mov x25, x0
    b 3b
32: add x0, sp, #PLC_DATA
    add x1, sp, #PLC_COMP
    CSTR x2, "minecraft:block_entity_data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 4f
    add x0, sp, #PLC_V
    add x1, sp, #PLC_DATA
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #PLC_V
    mov x1, x24
    bl _nbtr_is
    mov w22, w0
4:  ; what stays: the rest of the old, and of the data
    add x0, sp, #PLC_OUT
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_ROOT
    bl _nbtr_iter
5:  add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 7f
    mov w27, w0
    add x0, sp, #PLC_E
    CSTR x1, "components"
    bl bg_keyis
    cbnz w0, 5b
    add x0, sp, #PLC_E
    bl bg_taken
    cbnz w0, 5b
    add x1, sp, #PLC_E
    cbz w22, 6f
    mov x0, x1
    ADR x1, Lmeta
    bl bg_keyin
    add x1, sp, #PLC_E
    cbnz w0, 6f
    mov x0, x1                      ; a sign's own text comes before the data's
    mov x1, x21
    mov w2, #0
    bl bg_partof
    add x1, sp, #PLC_E
    cmp w0, #PT_SIGN
    b.eq 6f
    add x0, sp, #PLC_V
    add x1, sp, #PLC_DATA
    add x2, sp, #PLC_E
    bl bg_find
    add x1, sp, #PLC_E
    cbz w0, 6f
    add x1, sp, #PLC_V
    cmp w0, #TAG_COMPOUND
    ccmp w27, #TAG_COMPOUND, #0, eq
    b.ne 6f
    add x0, sp, #PLC_OUT
    bl bg_beginas
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    add x2, sp, #PLC_V
    bl bg_merge
    add x0, sp, #PLC_OUT
    bl _nbtw_end
    b 5b
6:  add x0, sp, #PLC_OUT
    bl _save_entry
    b 5b
7:  cbz w22, 9f
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_DATA
    bl _nbtr_iter
8:  add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #PLC_E
    ADR x1, Lmeta
    bl bg_keyin
    cbnz w0, 8b
    add x0, sp, #PLC_E
    bl bg_taken
    cbnz w0, 8b
    add x0, sp, #PLC_V
    add x1, sp, #PLC_ROOT
    add x2, sp, #PLC_E
    bl bg_find
    cbnz w0, 8b
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    bl _save_entry
    b 8b
9:  ; the parts
    mov x25, x21
    ldrb w27, [x25]
10: cbz w27, 20f
    add x0, x25, #1
    bl bg_skipstr
    mov x26, x0
    bl bg_comp                      ; -> w0 type, PLC_V
    cmp w27, #PT_ITEMS
    b.hs 14f
    cmp w27, #PT_SAME
    b.eq 11f
    cmp w27, #PT_SIGN
    b.eq 11f
    cmp w27, #PT_POT
    b.eq 15f
    cmp w27, #PT_WAXED
    b.eq 16f
    cmp w27, #PT_LOOT
    b.eq 17f
    b 19f
11: cbz w0, 12f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    add x2, x25, #1
    bl bg_saveas
    b 19f
12: ; a pot of plain bricks says so, unless the component was taken off
    mov x0, x26
    CSTR x1, "minecraft:pot_decorations"
    bl _strcmp
    cbnz w0, 19f
    cbz w23, 13f
    add x0, sp, #PLC_V
    add x1, sp, #PLC_COMP
    CSTR x2, "!minecraft:pot_decorations"
    bl _nbtr_get
    cbnz w0, 19f
13: add x0, sp, #PLC_OUT
    add x1, x25, #1
    bl _nbtw_begin
    ADR x26, Lpotsides
131: ldrb w9, [x26]
    cbz w9, 132f
    add x0, sp, #PLC_OUT
    mov x1, x26
    bl _nbtw_begin
    add x0, sp, #PLC_OUT
    CSTR x1, "id"
    CSTR x2, "minecraft:brick"
    bl _nbtw_string
    add x0, sp, #PLC_OUT
    bl _nbtw_end
    mov x0, x26
    bl bg_skipstr
    mov x26, x0
    b 131b
132: add x0, sp, #PLC_OUT
    bl _nbtw_end
    b 19f
14: cmp w0, #TAG_LIST
    b.ne 19f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    and w2, w27, #0x3f
    bl bg_putslots
    b 19f
15: cmp w0, #TAG_LIST
    b.ne 19f
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_V
    bl _nbtr_iter
151: add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 19f
    add x0, sp, #PLC_E
    mov w1, #1
    CSTR x2, "slot"
    bl bg_slot
    cbnz w0, 151b
    add x0, sp, #PLC_V
    add x1, sp, #PLC_E
    CSTR x2, "item"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 19f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    add x2, x25, #1
    bl bg_saveas
    b 19f
16: cmp w0, #0
    cset w2, ne
    add x0, sp, #PLC_OUT
    add x1, x25, #1
    bl _nbtw_byte
    b 19f
17: cmp w0, #TAG_COMPOUND
    b.ne 19f
    ; what the stack holds goes before loot that is still to come
    add x0, sp, #PLC_E
    add x1, sp, #PLC_COMP
    CSTR x2, "minecraft:container"
    bl _nbtr_get
    cbz w0, 18f
    ldr w9, [sp, #PLC_E+NV_COUNT]
    cbnz w9, 19f
18: add x0, sp, #PLC_E
    add x1, sp, #PLC_V
    CSTR x2, "loot_table"
    bl _nbtr_get
    cbz w0, 19f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    add x2, x25, #1
    bl bg_saveas
    add x0, sp, #PLC_E
    add x1, sp, #PLC_V
    CSTR x2, "seed"
    bl _nbtr_get
    cbz w0, 19f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    CSTR x2, "LootTableSeed"
    bl bg_saveas
19: mov x0, x25
    bl bg_partnext
    mov x25, x0
    mov w27, w1
    b 10b
20: ; the other components stay with the block as its own
    add x0, sp, #PLC_OUT
    CSTR x1, "components"
    bl _nbtw_begin
    cbz w23, 23f
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_COMP
    bl _nbtr_iter
21: add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 23f
    ldr x9, [sp, #PLC_E+NV_KEY]
    ldrb w9, [x9]
    cmp w9, #'!'
    b.eq 21b
    add x0, sp, #PLC_E
    ADR x1, Lnotparts
    bl bg_keyin
    cbnz w0, 21b
    add x0, sp, #PLC_E
    mov x1, x21
    mov w2, #1
    bl bg_partof
    cbnz w0, 21b
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    bl _save_entry
    b 21b
23: add x0, sp, #PLC_OUT
    bl _nbtw_end
    add x0, sp, #PLC_OUT
    bl _nbtw_end
    add x0, sp, #PLC_ROOT
    ldp x1, x2, [sp, #PLC_OUT+NW_BUF]
    bl _nbtr_root
    cbz w0, 98f
    mov x0, x19
    add x1, sp, #PLC_ROOT
    bl _be_load
    mov x0, x19
    bl _lvl_be_changed
98: add x0, sp, #PLC_OUT
    bl _nbtw_free
    mov x0, sp
    bl _nbtw_free
99: LEAVE
; bg_taken(x0 const NV *entry of the old data or the stack's) -> w0 1 when a part decides about this key. x20, x21 and
; w23 as in bg_placed
bg_taken:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x21
    mov w2, #0
    bl bg_partof
    cbz w0, 9f
    cmp w0, #PT_DROP
    b.eq 8f
    cmp w0, #PT_LOOT
    b.eq 1f
    cmp w0, #PT_SIGN
    b.ne 7f
    ; a sign's side stays without the component. The old data's side, not the stack's: that one is no longer looked at
    cbz w23, 8f
    ldr x0, [sp, #16]
    CSTR x1, "front_text"
    bl bg_keyis
    CSTR x9, "minecraft:sign_text_front"
    CSTR x10, "minecraft:sign_text_back"
    cmp w0, #0
    csel x1, x9, x10, ne
    b 2f
1:  cbz w23, 8f
    CSTR x1, "minecraft:container_loot"
2:  mov x0, x20
    add x2, sp, #32
    bl _item_comp_get
    cmp w0, #0
    cset w0, ne
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #80
    ret
; bg_comp: in bg_placed: PLC_V = the stack's component x26 -> w0 type or 0. Called with bl from its frame
bg_comp:
    mov w0, #0
    cbz w23, 1f
    add x0, sp, #PLC_V
    add x1, sp, #PLC_COMP
    mov x2, x26
    b _nbtr_get
1:  ret

; bg_blockstate(x0 P, x1 const NV *components): BlockItem.updateBlockStateFromTag: a hive's honey, a statue's pose. And a
; jukebox or lectern whose item holds a record or a book says so (JukeboxBlock.setPlacedBy)
bg_blockstate:
    ENTER 32+2*NV_SIZE+128          ; NI, component at 32, entry at 80, name at 128, value at 192
    mov x23, x0
    mov x19, x1
    GET x23
    mov w20, w0
    mov w21, w0
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:block_state"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    cmp w0, #TAG_STRING
    b.ne 1b
    ldr w9, [sp, #80+NV_KEYLEN]
    cmp w9, #63
    b.hi 1b
    mov x22, x9
    add x0, sp, #128
    ldr x1, [sp, #80+NV_KEY]
    mov x2, x22
    bl _memcpy
    add x9, sp, #128
    strb wzr, [x9, x22]
    add x0, sp, #80
    add x1, sp, #192
    mov w2, #64
    bl _nbtr_str
    tbnz w0, #31, 1b
    mov w0, w20
    add x1, sp, #128
    add x2, sp, #192
    bl _st_with
    mov w20, w0
    b 1b
3:  CSTR x22, "RecordItem"
    BISA w20, Jukebox, 4f
    BNISA w20, Lectern, 6f
    CSTR x22, "Book"
4:  add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:block_entity_data"
    bl _nbtr_get
    cbz w0, 6f
    add x0, sp, #80
    add x1, sp, #32
    mov x2, x22
    bl _nbtr_get
    cbz w0, 6f
    BISA w20, Jukebox, 5f
    SP w20, has_book, #1
    b 6f
5:  SP w20, has_record, #1
6:  cmp w20, w21
    b.eq 9f
    mov x0, x23
    mov w1, w20
    mov w2, #2                      ; UPDATE_CLIENTS: the neighbours hear nothing
    bl _bx_set
9:  LEAVE

; bg_collect(x0 const BE*) -> CM* or 0: the components an item of this block gets (collectComponents): its own ones and
; the parts. Release it with _item_comp_release. What the item has by itself is left out
bg_collect:
    ENTER PLC_SIZE
    mov x19, x0
    stp xzr, xzr, [sp, #PLC_COMP]   ; an SK for item.s to make the CM of
    stp xzr, xzr, [sp, #PLC_COMP+16]
    CSTR x0, "minecraft:block_entity_type"
    ldr w1, [x19, #BE_TYPE]
    bl _reg_name
    cbz x0, 99f
    bl bg_parts
    mov x21, x0
    mov x0, sp
    bl _nbtw_init
    add x0, sp, #PLC_OUT
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #PLC_ROOT
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 98f
    add x0, sp, #PLC_OUT
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #PLC_V
    add x1, sp, #PLC_ROOT
    CSTR x2, "components"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_V
    bl _nbtr_iter
1:  add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 2f
    add x0, sp, #PLC_E
    mov x1, x21
    mov w2, #1
    bl bg_partof
    cbnz w0, 1b
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_E
    bl _save_entry
    b 1b
2:  mov x25, x21
    ldrb w27, [x25]
3:  cbz w27, 20f
    add x0, x25, #1
    bl bg_skipstr
    mov x26, x0
    add x0, sp, #PLC_V
    add x1, sp, #PLC_ROOT
    add x2, x25, #1
    bl _nbtr_get
    cmp w27, #PT_DROP
    b.eq 19f
    cbz w0, 12f
    cmp w27, #PT_ITEMS
    b.hs 14f
    cmp w27, #PT_POT
    b.eq 15f
    cmp w27, #PT_WAXED
    b.eq 16f
    cmp w27, #PT_LOOT
    b.eq 17f
    ; the same value, but not an open lock, plain bricks or an empty list
    cmp w0, #TAG_LIST
    b.ne 4f
    ldr w9, [sp, #PLC_V+NV_COUNT]
    cbz w9, 19f
4:  mov x0, x26
    CSTR x1, "minecraft:lock"
    bl _strcmp
    cbnz w0, 5f
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_V
    bl _nbtr_iter
    add x0, sp, #PLC_IT
    add x1, sp, #PLC_E
    bl _nbtr_next
    cbz w0, 19f
5:  mov x0, x26
    CSTR x1, "minecraft:pot_decorations"
    bl _strcmp
    cbnz w0, 6f
    add x0, sp, #PLC_V
    bl bg_isbricks
    cbnz w0, 19f
6:  add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    mov x2, x26
    bl bg_saveas
    b 19f
12: ; a pot that was never placed by hand has no sherds at all, not even bricks
    mov x0, x26
    CSTR x1, "minecraft:pot_decorations"
    bl _strcmp
    cbnz w0, 19f
    add x0, sp, #PLC_OUT
    mov x1, x26
    bl _nbtw_begin
    add x0, sp, #PLC_OUT
    bl _nbtw_end
    b 19f
14: cmp w0, #TAG_LIST
    b.ne 19f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    and w2, w27, #0x3f
    bl bg_putbox
    b 19f
15: cmp w0, #TAG_COMPOUND
    b.ne 19f
    add x0, sp, #PLC_OUT
    mov x1, x26
    mov w2, #TAG_COMPOUND
    mov w3, #1
    bl _nbtw_list
    add x0, sp, #PLC_OUT
    mov w1, #0
    add x2, sp, #PLC_V
    bl bg_putone
    b 19f
16: add x0, sp, #PLC_V
    bl _nbtr_int
    cbz x0, 19f
    add x0, sp, #PLC_OUT
    mov x1, x26
    bl _nbtw_begin
    add x0, sp, #PLC_OUT
    bl _nbtw_end
    b 19f
17: add x0, sp, #PLC_OUT
    mov x1, x26
    bl _nbtw_begin
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    CSTR x2, "loot_table"
    bl bg_saveas
    add x0, sp, #PLC_V
    add x1, sp, #PLC_ROOT
    CSTR x2, "LootTableSeed"
    bl _nbtr_get
    cbz w0, 18f
    add x0, sp, #PLC_OUT
    add x1, sp, #PLC_V
    CSTR x2, "seed"
    bl bg_saveas
18: add x0, sp, #PLC_OUT
    bl _nbtw_end
19: mov x0, x25
    bl bg_partnext
    mov x25, x0
    mov w27, w1
    b 3b
20: add x0, sp, #PLC_OUT
    bl _nbtw_end
    add x0, sp, #PLC_ROOT
    ldp x1, x2, [sp, #PLC_OUT+NW_BUF]
    bl _nbtr_root
    cbz w0, 98f
    ITEM w9, shulker_box
    str w9, [sp, #PLC_COMP+SK_ITEM]
    mov w9, #1
    str w9, [sp, #PLC_COMP+SK_COUNT]
    add x0, sp, #PLC_COMP
    add x1, sp, #PLC_ROOT
    bl _item_comp_set
98: add x0, sp, #PLC_OUT
    bl _nbtw_free
    mov x0, sp
    bl _nbtw_free
99: ldr x0, [sp, #PLC_COMP+SK_COMP]
    LEAVE

; What the last removed block entities had, for the loot table that is rolled after the block is gone (g/blocks/spill.rs)
.set KEEPS, 64                      ; as many in one tick
.set KP_P, 0                        ; P
.set KP_TIME, 8                     ; i64 game time
.set KP_CM, 16                      ; CM*
.set KP_SIZE, 24
.zerofill __DATA,__bss,bg_keeps,KP_SIZE*KEEPS,3
.zerofill __DATA,__bss,bg_nkeep,4,2 ; the next place
.globl _bg_boxes
.zerofill __DATA,__common,_bg_boxes,4,2 ; u32 1 = _bg_kept is asked by whoever rolls loot, so shulker boxes keep what they hold
.text
.p2align 2
; bg_keep(x0 const BE*, x1 P) -> CM* or 0, remembered
bg_keep:
    ENTER
    mov x20, x1
    ldr x21, [x0, #BE_LEVEL]
    bl bg_collect
    mov x22, x0
    ADR x19, bg_keeps
    ADR x9, bg_nkeep
    ldr w10, [x9]
    add w11, w10, #1
    and w11, w11, #KEEPS-1
    str w11, [x9]
    mov w11, #KP_SIZE
    umaddl x19, w10, w11, x19
    ldr x0, [x19, #KP_CM]
    ldr x9, [x21, #LVL_TIME]
    stp x20, x9, [x19]
    str x22, [x19, #KP_CM]
    bl _item_comp_release
    mov x0, x22
    LEAVE
; _bg_kept(LVL*, w1 x, w2 y, w3 z) -> CM* or 0: the components of the block entity there, or of the one that was removed there
; in this tick: LC_BECOMPS for the loot table of a broken block. On loan: good until the next blocks break
FN _bg_kept
    ENTER
    mov x19, x0
    PK x20, w1, w2, w3
    bl _lvl_be
    cbz x0, 1f
    mov x1, x20
    bl bg_keep
    LEAVE
1:  ldr x11, [x19, #LVL_TIME]
    ADR x9, bg_nkeep
    ldr w10, [x9]
    ADR x12, bg_keeps
    mov w13, #KEEPS
2:  sub w10, w10, #1                ; the newest first
    and w10, w10, #KEEPS-1
    mov w14, #KP_SIZE
    umaddl x14, w10, w14, x12
    ldp x15, x16, [x14]
    cmp x15, x20
    ccmp x16, x11, #0, eq
    b.eq 3f
    subs w13, w13, #1
    b.ne 2b
    mov x0, #0
    LEAVE
3:  ldr x0, [x14, #KP_CM]
    LEAVE
; bg_boxitem(x0 LVL*, x23 P): ShulkerBoxBlock.playerWillDestroy: a creative player's filled box becomes one item at its middle
bg_boxitem:
    ENTER 32
    mov x19, x0
    UNP x23
    bl _lvl_be
    cbz x0, 9f
    mov x20, x0
    ldr w9, [x20, #BE_FLAGS]        ; its loot is rolled now
    tbz w9, #2, 1f
    ADR x9, _be_unpack_fn
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  ldr w21, [x20, #BE_NITEMS]
    add x22, x20, #BE_ITEMS
2:  cbz w21, 9f
    sub w21, w21, #1
    mov x0, x22
    add x22, x22, #SK_SIZE
    bl _item_empty
    cbnz w0, 2b
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w0, [x20, #BE_STATE]
    bl _st_rec
    ldrh w1, [x0, #ST_ITEM]
    mov x0, sp
    mov w2, #1
    bl _item_set
    mov x0, x20
    bl bg_collect
    str x0, [sp, #SK_COMP]
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x19
    mov x1, sp
    bl _ent_drop
    mov x0, sp
    bl _item_clear
9:  LEAVE

; bg_iswater(const SK*) -> w0 1 for a bottle of plain water
bg_iswater:
    ENTER 160                       ; NV, NV at 48, text at 96
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    mov x19, sp
    cmp w0, #TAG_STRING
    b.eq 1f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_effects"
    bl _nbtr_get
    cbnz w0, 8f
    add x19, sp, #48
    mov x0, x19
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
1:  mov x0, x19
    add x1, sp, #96
    mov w2, #64
    bl _nbtr_str
    cmp w0, #0
    b.lt 8f
    add x0, sp, #96
    CSTR x1, "minecraft:water"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
; bg_mkwater(x0 SK *out): PotionContents.createItemStack(POTION, WATER)
bg_mkwater:
    ENTER 96                        ; NW, NV at 32
    mov x19, x0
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ITEM w1, potion
    mov w2, #1
    bl _item_set
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "potion"
    CSTR x2, "minecraft:water"
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #32
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 1f
    mov x0, x19
    add x1, sp, #32
    bl _item_comp_set
1:  mov x0, sp
    bl _nbtw_free
    LEAVE

; ================================================================ PUSHENT: what a moving piston runs into
; hw/piston_push.rs, g/blocks/piston_push.rs sweep_piston, over the entities near it and the local player.
; Not here: other entities and the world border do not stop what is pushed, shulker lids push nothing, primed TNT and
; falling blocks get no fall distance from a push, an arrow whose block goes away falls a tick later.
.set PU_SEARCH, 0                   ; f64[6] the boxes and the way ahead of them
.set PU_BOX, 48                     ; f64[6] of the target
.set PU_CUBE, 96                    ; f64[6] the piston's own block, honey's area
.set PU_N, 144                      ; u32 boxes
.set PU_TOP, 152                    ; f64 upper end of the moved block
.set PU_LIST, 160                   ; 0 for the player, then EN*[PU_MAX]
.set PU_SLAB, PU_LIST+8*(PU_MAX+1)+8 ; f64[6][BOX_MAX] the way ahead of each box
.set PU_SIZE, (PU_SLAB+48*BOX_MAX+15)&~15
; how far each target went by pistons in this tick, at most 0.51 along an axis (hw/piston_movement.rs)
.set PD_MAX, 64
.set PD_LIST, 16
.set PD_ONE, 32                     ; {EN* or 1 for the player, f64[3]}
.zerofill __DATA,__bss,bg_pushed,PD_LIST+PD_ONE*PD_MAX,4 ; i64 time, u32 n
; boats and carts that a cactus pricked on their way, once for each block of it. They are hurt when all pistons are done
.set PRICKMAX, 64
.zerofill __DATA,__bss,bg_pricks,8+8*PRICKMAX,3 ; u32 n, EN*[]
.text
.p2align 2
; Registers: x19 LVL*, w20 direction it moves, w21 moved state, w22 flags, x23 P, x24 target, x25 next target,
; w26 axis 0 x 1 y 2 z, w27 targets left, x28 _bx, d8 how far, d11-d13 where the block is
bg_fpush:
    ENTER PU_SIZE
    mov x19, x0
    mov w20, w4
    mov w21, w5
    mov w22, w6
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    PK x23, w1, w2, w3
    fsub s8, s1, s0
    fcvt d8, s8
    fcmp d8, #0.0
    b.le 99f
    ADR x9, _blk_pushdir            ; meanwhile what moves this way does not stop them
    add w10, w20, #1
    str w10, [x9]
    fmov s1, #1.0
    fsub s9, s0, s1
    fcvt d9, s9
    fmov s10, s0
    ; its shape: the piston's own part going back is a head
    mov w24, w21
    and w9, w22, #3
    cmp w9, #2
    b.ne 1f
    BNISA w21, PistonBase, 1f
    DEFN w24, piston_head
    GP w21, facing
    mov w25, w0
    SP w24, facing, w25
    BLKOF w9, w21
    NBLK w10, sticky_piston
    cmp w9, w10
    cset w25, eq
    SP w24, type, w25
    fmov s1, #0.25
    fcmp s10, s1
    cset w25, gt
    SP w24, short, w25
1:  mov w0, w24
    bl _xpl_boxes
    cbz w1, 99f
    mov x25, x0
    mov w9, #BOX_MAX
    cmp w1, w9
    csel w24, w1, w9, lo
    str w24, [sp, #PU_N]
    lsr w26, w20, #1                ; D U 1, N S 2, W E 0
    add w26, w26, #1
    cmp w26, #3
    csel w26, wzr, w26, eq
    UNP x23
    scvtf d11, w1
    scvtf d12, w2
    scvtf d13, w3
    fneg d0, d9
    tst w20, #1
    fcsel d0, d9, d0, ne
    cbnz w26, 2f
    fadd d11, d11, d0
2:  cmp w26, #1
    b.ne 3f
    fadd d12, d12, d0
3:  cmp w26, #2
    b.ne 4f
    fadd d13, d13, d0
4:  MOV64 x9, 0x7ff0000000000000
    fmov d16, x9
    fmov d17, d16
    fmov d18, d16
    fneg d19, d16
    fneg d20, d16
    fneg d21, d16
    add x9, sp, #PU_SLAB
    mov w10, w24
5:  LDBOX x25
    add x25, x25, #48
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    fadd d3, d3, d11
    fadd d4, d4, d12
    fadd d5, d5, d13
    fmin d16, d16, d0
    fmin d17, d17, d1
    fmin d18, d18, d2
    fmax d19, d19, d3
    fmax d20, d20, d4
    fmax d21, d21, d5
    STBOX x9
    add x11, x9, w26, uxtw #3
    tbz w20, #0, 6f
    ldr d0, [x11, #24]              ; the slab in front of its leading face
    fadd d1, d0, d8
    b 7f
6:  ldr d1, [x11]
    fsub d0, d1, d8
7:  str d0, [x11]
    str d1, [x11, #24]
    add x9, x9, #48
    subs w10, w10, #1
    b.ne 5b
    stp d16, d17, [sp, #PU_SEARCH]
    stp d18, d19, [sp, #PU_SEARCH+16]
    stp d20, d21, [sp, #PU_SEARCH+32]
    add x11, sp, w26, uxtw #3
    tbz w20, #0, 8f
    ldr d0, [x11, #24]
    fadd d0, d0, d8
    str d0, [x11, #24]
    b 9f
8:  ldr d0, [x11]
    fsub d0, d0, d8
    str d0, [x11]
9:  mov x1, sp
    add x25, sp, #PU_LIST
    bl bg_targets
10: ; every target
    cbz w27, 30f
    sub w27, w27, #1
    ldr x24, [x25], #8
    add x9, sp, #PU_BOX
    bl bg_targetbox
    cbz w0, 10b
    mov x0, sp
    add x1, sp, #PU_BOX
    bl bg_meets
    cbz w0, 10b
    ; how deep the boxes will be in it
    movi d10, #0
    add x12, sp, #PU_SLAB
    ldr w13, [sp, #PU_N]
11: mov x0, x12
    add x1, sp, #PU_BOX
    bl bg_meets
    cbz w0, 12f
    mov x0, x12
    mov w2, w20
    bl bg_deep
    fmaxnm d10, d10, d0
    fcmp d10, d8
    b.ge 13f
12: add x12, x12, #48
    subs w13, w13, #1
    b.ne 11b
13: BNEB w21, slime_block, 15f      ; a block a tick along its way
    fmov d0, #1.0
    fmov d1, #-1.0
    tst w20, #1
    fcsel d0, d0, d1, ne
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    add x9, x9, #PL_VEL
    add x10, x24, #EN_VEL
    cmp x24, #0
    csel x9, x9, x10, eq
    str d0, [x9, w26, uxtw #3]
    cbz x24, 15f
    mov x0, x24                     ; what is no mob is off the ground (piston_slime_bounce)
    bl bg_ismob
    cbnz w0, 15f
    ldr w9, [x24, #EN_FLAGS]
    bic w9, w9, #EF2_GROUND
    str w9, [x24, #EN_FLAGS]
    ldr w9, [x24, #E_PF]
    bic w9, w9, #PF_SUP
    str w9, [x24, #E_PF]
15: fcmp d10, #0.0
    b.le 10b
    fminnm d0, d10, d8
    ldr d1, Lpush
    fadd d0, d0, d1
    mov w0, w20
    bl bg_pushmove
    and w9, w22, #3
    cmp w9, #2
    b.ne 10b
    ; still within the piston's own block, as deep as that goes: out with the arm (fixEntityWithinPistonBase)
    add x9, sp, #PU_BOX
    bl bg_targetbox
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    STBOX sp, PU_CUBE
    add x0, sp, #PU_CUBE
    add x1, sp, #PU_BOX
    bl bg_meets
    cbz w0, 10b
    eor w2, w20, #1
    add x0, sp, #PU_CUBE
    add x1, sp, #PU_BOX
    bl bg_deep
    ldr d6, Lpush
    fadd d9, d0, d6                 ; by the whole of it
    add x9, sp, #PU_BOX             ; by the part inside
    ldp d0, d1, [sp, #PU_CUBE]
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fmax d0, d0, d16
    fmax d1, d1, d17
    ldp d2, d3, [sp, #PU_CUBE+16]
    ldp d4, d5, [sp, #PU_CUBE+32]
    fmax d2, d2, d18
    fmin d3, d3, d19
    fmin d4, d4, d20
    fmin d5, d5, d21
    STBOX sp, PU_BOX
    add x0, sp, #PU_CUBE
    add x1, sp, #PU_BOX
    eor w2, w20, #1
    bl bg_deep
    ldr d6, Lpush
    fadd d0, d0, d6
    fabd d0, d9, d0
    fcmp d0, d6
    b.pl 10b
    fminnm d0, d9, d8
    fadd d0, d0, d6
    eor w0, w20, #1
    bl bg_pushmove
    b 10b
30: ; honey takes along what stands on it (moveStuckEntities): with its middle over the block, or held up by it. Of the
    ; player only the middle counts
    BNEB w21, honey_block, 99f
    cmp w20, #DU
    b.ls 99f
    mov w0, w21
    bl _xpl_boxes
    movi d1, #0
31: cbz w1, 32f
    ldr d0, [x0, #32]
    fmax d1, d1, d0
    add x0, x0, #48
    sub w1, w1, #1
    b 31b
32: fadd d1, d1, d12
    fmov d6, #1.0
    ldr d7, Lhoney
    fmov d0, d11
    fmov d2, d13
    fadd d3, d11, d6
    fadd d4, d12, d7
    fadd d5, d13, d6
    STBOX sp, PU_CUBE
    add x1, sp, #PU_CUBE
    add x25, sp, #PU_LIST
    bl bg_targets
33: cbz w27, 99f
    sub w27, w27, #1
    ldr x24, [x25], #8
    add x9, sp, #PU_BOX
    bl bg_targetbox
    cbz w0, 33b
    add x0, sp, #PU_CUBE
    add x1, sp, #PU_BOX
    bl bg_meets
    cbz w0, 33b
    cbz x24, 34f
    ldr w9, [x24, #EN_FLAGS]
    tbz w9, #1, 33b                 ; EF2_GROUND
    ldr w9, [x24, #E_PF]            ; held up by this very block: wherever it stands on it
    tbz w9, #1, 341f                ; PF_SUP
    UNP x23
    add x11, x24, #E_SUP
    ldp w9, w10, [x11]
    ldr w11, [x11, #8]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    b.eq 36f
341: ldr d0, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    cmp x24, #0
    b 35f
34: ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr d0, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr w9, [x9, #PL_FLAGS]
    tst w9, #PF_GROUND
35: b.eq 33b
    ldp d3, d4, [sp, #PU_CUBE]
    fcmp d0, d3
    b.lt 33b
    ldp d5, d6, [sp, #PU_CUBE+16]
    fcmp d2, d5
    b.lt 33b
    fcmp d0, d6
    b.gt 33b
    ldr d6, [sp, #PU_CUBE+40]
    fcmp d2, d6
    b.gt 33b
36: fmov d0, d8
    mov w0, w20
    bl bg_pushmove
    b 33b
99: ADR x9, _blk_pushdir
    str wzr, [x9]
    LEAVE
.p2align 3
Lpush: .double 0.01
Lhoney: .double 1.5000010000000001
Lpushmax: .double 0.51

; bg_targets(x1 box, x25 list) -> w27 how many: the player (0) and the entities whose box is in it
bg_targets:
    stp x29, x30, [sp, #-16]!
    str xzr, [x25]
    mov x0, x19
    add x2, x25, #8
    mov w3, #PU_MAX
    bl _ent_in_box
    add w27, w0, #1
    ldp x29, x30, [sp], #16
    ret
; bg_targetbox(x24, x9 f64 out[6]) -> w0 0 when it is gone or dead, hangs on a wall or is of a kind that nothing pushes
bg_targetbox:
    cbz x24, 1f
    ldr w0, [x24, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_ALIVE)
    and w0, w0, w10
    cmp w0, #EF2_ALIVE
    b.ne 2f
    ldr w0, [x24, #E_PF]
    tbnz w0, #17, 2f                ; PF_BOXED
    BGA x10
    ldr x10, [x10, #BG_TYPES]
    ldr w0, [x24, #EN_TYPE]
    ldrb w0, [x10, w0, uxtw]
    tbnz w0, #7, 2f                 ; TY_STAY
    ldr w0, [x24, #EN_WIDTH]
    cbz w0, 2f                      ; a marker
    mov x10, x9
    BOXOF x24
    STBOX x10
    mov w0, #1
    ret
1:  stp x29, x30, [sp, #-32]!
    str x9, [sp, #16]
    mov x0, x19
    bl bg_playerbox
    cset w0, ne
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
    b.eq 2f
    STBOX x9
    ret
2:  mov w0, #0
    ret
; bg_meets(x0 const f64 a[6], x1 const f64 b[6]) -> w0 1 when they overlap by more than nothing. Leaf, d0-d5 d16-d21
bg_meets:
    LDBOX x0
    ldp d16, d17, [x1]
    ldp d18, d19, [x1, #16]
    ldp d20, d21, [x1, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 1f
    fcmp d16, d3
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    b.pl 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; bg_deep(x0 block box, x1 entity box, w2 direction, w26 axis) -> d0 how far the entity is from being out of it that
; way (getMovement). Leaf
bg_deep:
    add x9, x0, w26, uxtw #3
    add x10, x1, w26, uxtw #3
    tbz w2, #0, 1f
    ldr d0, [x9, #24]
    ldr d1, [x10]
    fsub d0, d0, d1
    ret
1:  ldr d0, [x10, #24]
    ldr d1, [x9]
    fsub d0, d0, d1
    ret
; bg_ismob(x0 EN*) -> w0 1 for a mob. An armor stand has health but moves like the lifeless. Leaf, x9, x10, x16, d16
bg_ismob:
    ldr s16, [x0, #EN_MAXHP]
    ldr w9, [x0, #EN_TYPE]
    ENTT w10, stand
    fcmp s16, #0.0
    ccmp w9, w10, #4, gt
    cset w0, ne
    ret
; bg_pushmove(d0 how far, w0 direction; x19, x24, w26): moveEntityByPiston: Entity.move with MoverType.PISTON, then the
; blocks on its way (hc/game/blocks/piston_push.rs move_pushed). What a wall takes of the push it takes of the speed too.
.set PM2_WANT, 0
.set PM2_MOVED, 24
.set PM2_BOX, 48                    ; f64[6] where it was
.set PM2_Q, 96
.set PM2_LIST, 144
.set PM2_MAX, 48
.set PM2_FREE, PM2_LIST+48*PM2_MAX  ; w: 1 without the pistons' limit
.set PM2_SIZE, PM2_FREE+16
; _bg_shove(LVL*, x1 EN* or 0 the player, w2 axis 0 x 1 y 2 z, d0 how far, with its sign): the same without the limit, for a
; shulker's lid (MoverType.SHULKER_BOX)
FN _bg_shove
    ENTER PM2_SIZE
    mov x19, x0
    mov x24, x1
    mov w26, w2
    fmov d8, d0
    ADR x28, _bx
    mov w9, #1
    b 10f
bg_pushmove:
    ENTER PM2_SIZE
    fneg d1, d0
    tst w0, #1
    fcsel d8, d0, d1, ne
    mov w9, #0
10: str w9, [sp, #PM2_FREE]
    stp xzr, xzr, [sp, #PM2_WANT]
    str xzr, [sp, #PM2_WANT+16]
    stp xzr, xzr, [sp, #PM2_MOVED]
    str xzr, [sp, #PM2_MOVED+16]
    mov x22, #0                     ; PL*
    mov w23, #0                     ; bit 0 stopped along x, 1 along z, 2 up or down, 3 by the ground, 4 a mob
    cbz x24, 11f
    BOXOF x24
    STBOX sp, PM2_BOX
    mov x0, x24
    bl bg_ismob
    lsl w23, w0, #4
    ldr w9, [x24, #E_PF]
    tbz w9, #9, 12f                 ; PF_NOPHYS: all the way, through everything
    ldr w9, [x24, #EN_FLAGS]
    bic w9, w9, #(EF2_HCOLLIDE | EF2_VCOLLIDE)
    str w9, [x24, #EN_FLAGS]
    add x9, sp, #PM2_MOVED
    str d8, [x9, w26, uxtw #3]
    add x9, x24, #EN_POS
    ldr d0, [x9, w26, uxtw #3]
    fadd d0, d0, d8
    str d0, [x9, w26, uxtw #3]
    mov x0, x24
    bl _ent_moved
    b 80f
11: mov x0, x19
    bl bg_playerbox
    b.eq 99f
    mov x22, x10
    STBOX sp, PM2_BOX
12: ldr w9, [sp, #PM2_FREE]
    cbnz w9, 4f
    ; not further than 0.51 in one tick (limitPistonMovement)
    fmul d1, d8, d8
    ldr d2, Ltiny
    fcmp d1, d2
    b.ls 4f
    ADR x9, bg_pushed
    ldr x10, [x19, #LVL_TIME]
    ldr x11, [x9]
    cmp x10, x11
    b.eq 1f
    str x10, [x9]
    str wzr, [x9, #8]
1:  mov w12, #1
    cmp x24, #0
    csel x12, x12, x24, eq
    ldr w10, [x9, #8]
    add x11, x9, #PD_LIST
    mov w13, w10
2:  cbz w13, 3f
    ldr x14, [x11]
    cmp x14, x12
    b.eq 32f
    add x11, x11, #PD_ONE
    sub w13, w13, #1
    b 2b
3:  cmp w10, #PD_MAX                ; more than that many at once: the rest without the limit
    b.hs 4f
    add w10, w10, #1
    str w10, [x9, #8]
    stp x12, xzr, [x11]
    stp xzr, xzr, [x11, #16]
32: add x11, x11, #8
    ldr d1, [x11, w26, uxtw #3]
    ldr d3, Lpushmax
    fneg d4, d3
    fadd d2, d8, d1
    fmin d2, d2, d3
    fmax d2, d2, d4
    str d2, [x11, w26, uxtw #3]
    fsub d8, d2, d1
    fabs d1, d8
    LF s2, 1.0e-5
    fcvt d2, s2
    fcmp d1, d2
    b.ls 80f                        ; it has had its share: only the blocks around it
4:  add x9, sp, #PM2_WANT
    str d8, [x9, w26, uxtw #3]
    cbz x24, 5f
    tbnz w23, #4, 42f
    ; a cobweb lets go of what is no mob, which stands still after that. The push is whole
    add x9, x24, #E_STUCK
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    ldr d1, Ltiny
    fcmp d0, d1
    b.le 42f
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    stp xzr, xzr, [x24, #EN_VEL]
    str xzr, [x24, #EN_VEL+16]
42: mov x0, x24
    mov x1, sp
    add x2, sp, #PM2_MOVED
    bl _ent_collide
    add x20, x24, #EN_POS
    b 6f
5:  LDBOX sp, PM2_BOX
    ldp d8, d9, [sp, #PM2_WANT]
    ldr d10, [sp, #PM2_WANT+16]
    EXPAND d0, d3, d8, d6
    EXPAND d1, d4, d9, d6
    EXPAND d2, d5, d10, d6
    LF s6, 0.6                      ; as high as it may step
    fcvt d6, s6
    fadd d4, d4, d6
    STBOX sp, PM2_Q
    mov x0, x19
    add x1, sp, #PM2_Q
    add x2, sp, #PM2_LIST
    mov w3, #PM2_MAX
    mov x4, #0
    bl _ent_boxes
    mov w4, w0
    add x0, sp, #PM2_MOVED
    add x1, sp, #PM2_BOX
    mov x2, sp
    add x3, sp, #PM2_LIST
    ldr w5, [x22, #PL_FLAGS]
    and w5, w5, #PF_GROUND
    bl _phys_step
    add x20, x22, #PL_POS
6:  ; what stopped it
    ldp d0, d1, [sp, #PM2_WANT]
    ldr d2, [sp, #PM2_WANT+16]
    ldp d3, d4, [sp, #PM2_MOVED]
    ldr d5, [sp, #PM2_MOVED+16]
    LF s6, 1.0e-5
    fcvt d6, s6
    fabd d7, d0, d3
    fcmp d7, d6
    cset w9, ge
    orr w23, w23, w9
    fabd d7, d2, d5
    fcmp d7, d6
    cset w9, ge
    orr w23, w23, w9, lsl #1
    fcmp d1, d4
    cset w9, ne
    orr w23, w23, w9, lsl #2
    fcmp d1, #0.0
    csel w9, w9, wzr, mi
    orr w23, w23, w9, lsl #3
    ; next to nothing of a push that was cut short does not count
    mov x0, sp
    add x1, sp, #PM2_MOVED
    bl _ent_applies
    cbnz w0, 61f
    stp xzr, xzr, [sp, #PM2_MOVED]
    str xzr, [sp, #PM2_MOVED+16]
61: ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    ldp d3, d4, [sp, #PM2_MOVED]
    ldr d5, [sp, #PM2_MOVED+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x20]
    str d2, [x20, #16]
    cbz x24, 7f
    mov x0, x24
    bl _ent_moved
    ; the ground: a mob with a mind finds it in its own next move
    ldr w9, [x24, #EN_FLAGS]
    bfi w9, w23, #2, #1             ; EF2_HCOLLIDE
    tst w23, #3
    orr w10, w9, #EF2_HCOLLIDE
    bic w9, w9, #EF2_HCOLLIDE
    csel w9, w10, w9, ne
    ubfx w10, w23, #2, #1
    bfi w9, w10, #3, #1             ; EF2_VCOLLIDE
    str w9, [x24, #EN_FLAGS]
    tbz w23, #4, 62f
    ldr w10, [x24, #E_PF]
    tbz w10, #11, 63f               ; PF_NOAI
62: ubfx w10, w23, #3, #1
    bfi w9, w10, #1, #1             ; EF2_GROUND
    str w9, [x24, #EN_FLAGS]
    mov x0, x24
    add x1, sp, #PM2_MOVED
    bl _ent_support
63: bl bg_restitute
    b 80f
7:  ; the player: Entity.move does the same, of the speed too
    ldr w9, [x22, #PL_FLAGS]
    mov w10, #(PF_GROUND | PF_HCOLLIDE)
    bic w9, w9, w10
    ubfx w10, w23, #3, #1
    orr w9, w9, w10                 ; PF_GROUND
    tst w23, #3
    orr w10, w9, #PF_HCOLLIDE
    csel w9, w10, w9, ne
    str w9, [x22, #PL_FLAGS]
    tbz w23, #0, 71f
    str xzr, [x22, #PL_VEL]
71: tbz w23, #1, 72f
    str xzr, [x22, #PL_VEL+16]
72: tbz w23, #2, 80f
    str xzr, [x22, #PL_VEL+8]
80: ; applyEffectsFromBlocks over the way it went: a plate a push brings somebody onto gives power before the next is pushed
    LDBOX sp, PM2_BOX
    ldp d16, d17, [sp, #PM2_MOVED]
    ldr d18, [sp, #PM2_MOVED+16]
    EXPAND d0, d3, d16, d6
    EXPAND d1, d4, d17, d6
    EXPAND d2, d5, d18, d6
    STBOX sp, PM2_Q
    str x19, [x28, #BX_LVL]
    cbz x24, 81f
    ldr w9, [x24, #EN_TYPE]
    ADR x10, _ent_g                 ; a boat or a cart: what _veh_hurt answers for
    ldr x10, [x10, #G_TYPEFN]
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldr x10, [x10, #8]
    GOT x11, _veh_hurt
    cmp x10, x11
    b.ne 82f
    bl bg_prickcount
82: BGA x10
    ldr x10, [x10, #BG_TYPES]
    ldr w9, [x24, #EN_TYPE]
    ldrb w9, [x10, w9, uxtw]
    tbnz w9, #0, 99f                ; TY_IGNORES
81: LDBOX sp, PM2_Q
    bl bg_touch
99: LEAVE
.p2align 3
Ltiny: .double 1.0e-7
Lgrav4: .double 0.04

; bg_restitute(x24 EN*, w23 what stopped it; the caller's PM2_MOVED at its sp): Entity.restituteMovementAfterCollisions:
; the speed into a wall is gone, and so is the one up or down, but for a fall faster than gravity onto what bounces:
; slime (0.8 of it for what is no mob), and for mobs beds and the like too. hc/entities.rs vertical_bounce_velocity
bg_restitute:
    ldr d2, [sp, #PM2_MOVED+8]
    ENTER
    fmov d8, d2
    tbz w23, #0, 1f
    str xzr, [x24, #EN_VEL]
1:  tbz w23, #1, 2f
    str xzr, [x24, #EN_VEL+16]
2:  tbz w23, #2, 9f
    ldr d9, [x24, #EN_VEL+8]
    str xzr, [x24, #EN_VEL+8]
    tbz w23, #3, 9f
    ldr d10, Lgrav4
    tbz w23, #4, 3f
    mov x0, x24
    bl _ent_gravity
    fmov d10, d0
3:  fneg d1, d9
    fcmp d1, d10
    b.le 9f
    mov x0, x24
    LF s0, 0.2
    mov x1, #0
    bl _ent_on_pos
    tbnz w23, #4, 4f
    tst w1, #CB_SLIME
    b.eq 9f
    LF s0, 0.8
    b 5f
4:  tst w1, #CB_NOBOUNCE
    b.ne 9f
    bl _ent_bounce
    fcmp s0, #0.0
    b.le 9f
5:  fcvt d4, s0
    fdiv d0, d8, d9                 ; the part of the fall that was free
    LF s2, 0.98
    fcvt d2, s2
    fmov d3, #1.0
    fsub d2, d2, d3
    fmul d2, d0, d2
    fadd d2, d3, d2
    fmul d0, d0, d10
    fsub d0, d0, d9
    fmul d0, d0, d2
    fmul d0, d0, d4
    str d0, [x24, #EN_VEL+8]
9:  LEAVE

; bg_prickcount(d0-d5 box, x19 LVL*, x24 a boat or cart): one entry in bg_pricks for each cactus in the box
bg_prickcount:
    ldr w9, [x19, #LVL_AUTH]        ; on a server it deals the damage
    cbnz w9, 1f
    ret
1:  ldr d6, Ldeflate
    DEFLATE
    ENTER 16
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    str w22, [sp]
    fcvtms w23, d3
    fcvtms w25, d4
    fcvtms w26, d5
    mov w27, w20
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    BNEB w0, cactus, 2f
    ADR x9, bg_pricks
    ldr w10, [x9]
    cmp w10, #PRICKMAX
    b.hs 9f
    add w11, w10, #1
    str w11, [x9], #8
    str x24, [x9, x10, lsl #3]
2:  add w20, w20, #1
    cmp w20, w23
    b.le 1b
    mov w20, w27
    add w22, w22, #1
    cmp w22, w26
    b.le 1b
    ldr w22, [sp]
    add w21, w21, #1
    cmp w21, w25
    b.le 1b
9:  LEAVE
; bg_prick(): Entity.hurt(cactus, 1) for each of them, in the order they were pushed (hurt_cactus_pricked_vehicles)
bg_prick:
    ADR x9, bg_pricks
    ldr w10, [x9]
    cbnz w10, 1f
    ret
1:  ENTER
    ADR x19, bg_pricks
    ldr w20, [x19]
    str wzr, [x19], #8
2:  ldr x0, [x19], #8
    ADR x9, _ent_g
    ldr w1, [x9, #G_DCACTUS]
    fmov s0, #1.0
    mov x2, #0
    bl _ent_hurt                    ; does nothing to one that is gone
    subs w20, w20, #1
    b.ne 2b
    LEAVE

; ================================================================ every tick
; _bg_tick(LVL*): once a tick for each level that is simulated here, right after _lvl_tick: moving pistons, blocks that
; feel who stands in them (Entity.checkInsideBlocks for plates, detector rails, tripwire and wooden buttons; everything
; else a block does to an entity is entity.s's), daylight detectors every 20 ticks, songs that end.
FN _bg_tick
    BXENTER
    mov x19, x0
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 99f
    BGA x20
    ldr w9, [x20, #BG_READY]
    cbz w9, 99f
    bl _blk_pistons
    bl bg_prick
    str x19, [x28, #BX_LVL]
    mov x0, x19
    bl bg_playerbox
    b.eq 1f
    bl bg_touch
    bl bg_stepplayer
    mov x0, x19
    bl _bg_brush
    mov x0, x19
    GCALL _bu_compasses
1:  mov x0, x19
    ADR x1, bg_touchent
    mov x2, x19
    bl _ent_each
    str x19, [x28, #BX_LVL]
    ; daylight detectors (DaylightDetectorBlock.tickEntity)
    ldr x21, [x19, #LVL_TIME]
    mov x9, #20
    sdiv x10, x21, x9
    msub x10, x10, x9, x21
    cbnz x10, 5f
    ldr w9, [x19, #LVL_FLAGS]
    tbz w9, #0, 5f
    ldr w22, [x20, #BG_NDET]
2:  cbz w22, 5f                     ; from the end: a gone one is replaced by one that is done
    sub w22, w22, #1
    ldr x9, [x20, #BG_DET]
    add x9, x9, x22, lsl #4
    ldp x23, x10, [x9]
    cmp x10, x19
    b.ne 2b
    GOTO3 x23
    bl _lvl_be
    cbz x0, 3f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, bg_bet
    ldr w10, [x10, #4*BX2_daylight]
    cmp w9, w10
    b.eq 4f
3:  add x0, x20, #BG_DET
    mov x1, x23
    bl bg_listdel
    b 2b
4:  GOTO3 x23
    bl _lvl_light
    lsr w4, w0, #4
    GOTO3 x23
    bl _blk_daylight
    b 2b
5:  ; jukeboxes (JukeboxSongPlayer.tick)
    ldr w22, [x20, #BG_NJUK]
6:  cbz w22, 99f
    sub w22, w22, #1
    ldr x9, [x20, #BG_JUK]
    add x9, x9, x22, lsl #4
    ldp x23, x10, [x9]
    cmp x21, x10
    b.ge 61f
    sub x10, x10, x21               ; every second it says that it plays: allays dance to that
    mov x11, #20
    udiv x12, x10, x11
    msub x12, x12, x11, x10
    cbnz x12, 6b
    GOTO3 x23
    bl _lvl_be
    cbz x0, 6b
    mov x0, x23
    mov w1, #GE_jukebox_play
    mov w2, #-1
    bl _bx_ge0
    b 6b
61: GOTO3 x23
    bl _lvl_be
    cbz x0, 7f                      ; another level's, or gone with its chunk
    mov x0, x23
    bl bg_songend
    b 6b
7:  add x0, x20, #BG_JUK
    mov x1, x23
    bl bg_listdel
    b 6b
99: LEAVE

; bg_songend(x0 P): the jukebox falls silent (JukeboxSongPlayer.stop)
bg_songend:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    BGA x0
    add x0, x0, #BG_JUK
    bl bg_listdel
    cbz w0, 1f
    ldr x0, [sp, #16]
    mov w1, #1011
    mov w2, #0
    bl _bx_levent
    ldr x0, [sp, #16]
    bl _bx_get
    str w0, [sp, #24]
    BLKOF w1, w0
    ldr x0, [sp, #16]
    bl _bx_upd
    ldr x0, [sp, #16]
    ldr w2, [sp, #24]
    mov w1, #GE_jukebox_stop_play
    bl _bx_ge0
    ldr x9, [sp, #16]
    GOTO3 x9                        ; the parrots stop dancing
    mov w4, #0
    bl _land_record
1:  ldp x29, x30, [sp], #32
    ret

; bg_touchent(EN*, LVL*)
bg_touchent:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    BGA x10
    ldr x10, [x10, #BG_TYPES]
    ldr w9, [x0, #EN_TYPE]
    ldrb w9, [x10, w9, uxtw]
    tbnz w9, #0, 1f                 ; TY_IGNORES
    ldr w10, [x0, #EN_FLAGS]
    mov w11, #EF2_GROUND | EF2_ALIVE | EF2_SNEAK
    and w10, w10, w11
    cmp w10, #EF2_GROUND | EF2_ALIVE
    b.ne 2f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl bg_stepent
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
2:  mov x9, x0
    BOXOF x9
    b bg_touch
1:  ret

; ---------------------------------------------------------------- Block.stepOn, every tick somebody stands there
; bg_stepent(EN*, w9 TY_ of it, x1 LVL*): a living entity on the ground that does not sneak. Magma and slime are entity.s's.
; Redstone ore lights up, brittle ice cracks, a turtle egg breaks one time in a hundred (mobs/ai.rs effects_from_blocks,
; game/blocks/sculk.rs step_on_redstone_ore)
bg_stepent:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, w9
    LF s0, 0.2
    mov x1, sp
    bl _ent_on_pos
    mov w22, w0
    BLKOF w9, w0
    BGA x10
    ldr x10, [x10, #BG_TOUCH]
    ldrb w9, [x10, w9, uxtw]
    tbz w9, #2, 9f
    ADR x28, _bx
    str x20, [x28, #BX_LVL]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    PK x23, w1, w2, w3
    BNISA w22, RedStoneOre, 1f
    UNP x23
    mov x0, x20
    bl _blk_attack
    b 9f
1:  ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 9f
    BNISA w22, BrittleIce, 2f
    tbnz w21, #5, 9f                ; TY_NOICE
    mov x0, x23
    bl _bx_brittlestep
    b 9f
2:  tbnz w21, #6, 9f                ; TY_TURTLE
    mov w1, #100
    bl _bx_rand
    cbnz w0, 9f
    mov x0, x23
    mov w1, w22
    bl _bx_eggless
    cmp w0, #1
    b.gt 9f
    mov x0, x23
    mov w1, #0
    bl _bx_destroy
9:  LEAVE

; bg_stepplayer(): the same for the player of bg_playerbox in the level of _bx. The dust of ore is for them alone, and
; brittle ice cracks under a sneaking player too (motion.rs); their magma and turtle eggs are vitals.s's
bg_stepplayer:
    ENTER
    ADR x28, _bx
    ldr x19, [x28, #BX_LVL]
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr w20, [x9, #PL_FLAGS]
    tst w20, #PF_GROUND
    b.eq 9f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr d3, Lp2
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    PK x23, w1, w2, w3
    GET x23
    mov w22, w0
    BLKOF w9, w0
    BGA x10
    ldr x10, [x10, #BG_TOUCH]
    ldrb w9, [x10, w9, uxtw]
    tbz w9, #2, 9f
    BNISA w22, BrittleIce, 1f
    mov x0, x23
    bl _bx_brittlestep
    b 9f
1:  BNISA w22, RedStoneOre, 9f
    tst w20, #PF_SNEAK
    b.ne 9f
    GOTO3 x23
    bl _blk_oredust
    GOTO3 x23
    bl _blk_attack
9:  LEAVE
; bg_touch(d0-d5 box): _blk_inside for the blocks of the level in _bx that ask for it
bg_touch:
    ldr d6, Ldeflate
    DEFLATE
    ENTER
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    fcvtms w23, d3
    fcvtms w24, d4
    fcvtms w25, d5
    ADR x28, _bx
    ldr x19, [x28, #BX_LVL]
    BGA x27
    ldr x27, [x27, #BG_TOUCH]
    str w20, [sp, #-16]!
    str w22, [sp, #4]
1:  ldr w22, [sp, #4]
2:  ldr w20, [sp]
3:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    BLKOF w9, w0
    ldrb w9, [x27, w9, uxtw]
    tbz w9, #0, 4f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _blk_inside
4:  add w20, w20, #1
    cmp w20, w23
    b.le 3b
    add w22, w22, #1
    cmp w22, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    LEAVE
.p2align 3
Ldeflate: .double 9.999999747378752e-6

; ================================================================ calls for mining, screens and leaving
; _bg_mine_start(w0 x, w1 y, w2 z): the local player hits a block: at the start of mining it, and once per block in
; creative mode before it breaks (note blocks, redstone ore, dragon eggs)
FN _bg_mine_start
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLEVEL]
    cbz x9, 1f
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x9
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    GCALL _bu_stick_hit
    cbnz w0, 2f                     ; the debug stick hits nothing
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    bl _blk_oredust
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    b _blk_attack
2:  ldp x29, x30, [sp], #48
1:  ret
; _bg_mined(const SK *tool, w1 x, w2 y, w3 z, w4 the state that was broken): Block.playerDestroy, after the drops of a
; block a survival player mined with a tool that is right for it: ice melts into water, the other turtle eggs stay,
; infested stone lets its silverfish out (game.rs after spawn_block_drops; level/hooks.rs ice_destroyed_by_player)
FN _bg_mined
    ENTER
    mov x19, x0
    PK x23, w1, w2, w3
    mov w20, w4
    ADR x28, _bx
    ADR x9, _ent_g
    ldr x21, [x9, #G_PLEVEL]
    cbz x21, 9f
    str x21, [x28, #BX_LVL]
    BISA w20, Ice, 1f
    BISA w20, TurtleEgg, 3f
    BISA w20, Infested, 4f
    BISA w20, InfestedRotatedPillar, 4f
    BISA w20, Beehive, 5f
9:  LEAVE
5:  mov x22, x19
    mov x19, x21
    bl bg_hvleft
    mov w24, w0
    mov x19, x22
    bl bg_silk                      ; #prevents_bee_spawns_when_mining: they stay in the item
    cbnz w0, 51f
    mov w24, #0                     ; they are out when the advancement counts them
    mov x19, x21
    bl bg_hvbroken
51: mov w0, w20
    mov x1, x22
    mov w2, w24
    bl _adv_bees
    LEAVE
1:  BISA w20, BrittleIce, 9b
    bl bg_silk
    cbnz w0, 9b
    bl _bx_evap
    cbnz w0, 9b
    GETI x23, DD
    mov w22, w0
    BTAG w22, blocks_motion, 2f
    BNISA w22, Liquid, 9b
2:  DEFN w1, water
    mov x0, x23
    bl _bx_set3
    b 9b
3:  mov x0, x23
    mov w1, w20
    bl _bx_eggless
    b 9b
4:  bl bg_silk
    cbnz w0, 9b
    mov w1, #GR_BLOCKDROPS
    bl _bx_rule
    cbz w0, 9b
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ENTT w1, silverfish
    mov x0, x21
    bl _ent_spawn
    cbz x0, 9b
    adrp x9, _passive_event_fn@PAGE
    ldr x9, [x9, _passive_event_fn@PAGEOFF]
    cbz x9, 9b
    mov w1, #20                     ; its puff of smoke (spawnAnim)
    blr x9
    b 9b
bg_silk:                            ; (x19 SK*) -> w0 its level of silk touch
    mov x0, x19
    CSTR x1, "minecraft:silk_touch"
    b _item_ench_level
; bg_master(w21 state) -> w0 1 for the blocks that only operators may use (GameMasterBlock)
bg_master:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BISA w21, Command, 1f
    BISA w21, Structure, 1f
    BISA w21, Jigsaw, 1f
    BISA w21, Test, 1f
    BISA w21, TestInstance, 1f
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret
; _bg_break(w0 x, w1 y, w2 z, w3 bit 0 creative, bit 1 the right tool) -> w0 the state that was broken, -1 none: takes
; the block away with its effects; its drops, the tool's wear and hunger stay with the caller
FN _bg_break
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLEVEL]
    cbz x9, 1f
    ENTER                           ; Block.playerWillDestroy
    mov x19, x9
    mov w20, w3
    PK x23, w0, w1, w2
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    GET x23
    mov w21, w0
    bl bg_master
    cbz w0, 6f
    ADR x9, _save_ws                ; ServerPlayerGameMode.destroyBlock: these only break for an operator in creative mode
    ldr w9, [x9, #WS_COMMANDS]
    cmp w9, #0
    ccmp w20, #0, #4, ne
    b.ne 6f
    mov w0, #-1
    LEAVE
6:  BNEB w21, tripwire, 5f          ; shears disarm it, so that no hook notices (player_destroy.rs)
    mov w22, #0
    bl bg_player
    cbz x24, 3f
    bl bg_hand
    ITEM w9, shears
    cmp w0, w9
    b.ne 3f
    SP w21, disarmed, #1
    mov x0, x23
    mov w1, w21
    mov w2, #260
    bl _bx_set
    GEV x23, shear
    b 3f
5:  tbz w20, #0, 3f                 ; a creative player's hive or shulker box keeps what is in it
    BNISA w21, Beehive, 4f
    mov x0, x23
    mov w1, w21
    bl bg_hvitem
    b 3f
4:  BNISA w21, ShulkerBox, 3f
    ADR x9, _bg_boxes
    ldr w9, [x9]
    cbz w9, 3f
    mov x0, x19
    bl bg_boxitem
3:  UNP x23
    mov x0, x19
    mov w4, w20
    bl _blk_break
    LEAVE
1:  mov w0, #-1
    ret
; _bg_landed(LVL*, w1 x, w2 y, w3 z, w4 state, w5 bit 0 stuck in water, bit 1 silent): _blk_landed
FN _bg_landed
    b _blk_landed

; _bg_viewers(w0 x, w1 y, w2 z, w3 n): how many look into this container now: when a screen opens (1), closes (0). For
; both halves of a double chest. Trapped chests give power, barrels open and close (BarrelBlockEntity.updateBlockState).
; The lids and their sounds are the caller's.
FN _bg_viewers
    ENTER
    ADR x28, _bx
    ADR x9, _ent_g
    ldr x19, [x9, #G_PLEVEL]
    cbz x19, 9f
    str x19, [x28, #BX_LVL]
    mov w20, w3
    PK x23, w0, w1, w2
    mov x0, x23
    bl bg_viewslot
    mov w22, #0                     ; before
    cbz x0, 1f
    ldr w22, [x0, #8]
    b 2f
1:  cbz w20, 9f
    mov x0, #0                      ; a free one
    bl bg_viewslot
    cbz x0, 9f
2:  cmp w20, #0
    csel x9, x23, xzr, ne
    stp x9, x20, [x0]
    cmp w20, w22
    b.eq 9f
    GET x23
    mov w21, w0
    ; container_open and container_close, once for a double chest (g/world/storage.rs container_edge)
    BISA w21, Barrel, 5f
    BISA w21, ShulkerBox, 5f
    BISA w21, EnderChest, 5f
    BNISA w21, Chest, 6f
    GP w21, type
    cmp w0, #CHEST_SINGLE
    b.eq 5f
    mov w0, w21
    bl _bx_chestdir
    NB x0, x23, w0
    bl bg_viewers
    cbnz w0, 6f
5:  mov x0, x23
    bl bg_center
    mov w1, #GE_container_open
    mov w9, #GE_container_close
    cmp w20, #0
    csel w1, w1, w9, ne
    mov x2, #1
    bl bg_geat
6:  BISA w21, TrappedChest, 3f
    BNISA w21, Barrel, 9f
    cmp w20, #0
    cset w24, ne
    SP w21, open, w24
    mov x0, x23
    mov w1, w21
    bl _bx_set3
    b 9f
3:  GOTO3 x23
    bl _blk_openers
9:  LEAVE

; _bg_level_end(): this level is closed, the one in place: nothing of it is kept, whoever plays where. The player's own
; things stay as they are
FN _bg_level_end
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    bl _blk_drop
    GOT x16, _grow_leave
    blr x16
    GOT x16, _sculk_drop
    blr x16
    BGA x19
    ldr x0, [x19, #BG_DET]
    stp xzr, xzr, [x19, #BG_DET]    ; with BG_NDET and BG_CDET
    bl _free
    ldr x0, [x19, #BG_JUK]
    stp xzr, xzr, [x19, #BG_JUK]    ; with BG_NJUK and BG_CJUK
    bl _free
    add x10, x19, #BG_VIEW
    mov w11, #VIEWS
1:  stp xzr, xzr, [x10], #16
    subs w11, w11, #1
    b.ne 1b
    ADR x9, bg_dusts
    mov w11, #DUSTS
2:  str xzr, [x9]
    add x9, x9, #32                 ; DU_SIZE
    subs w11, w11, #1
    b.ne 2b
    ADR x9, bg_pushed
    str wzr, [x9, #8]
    ADR x9, bg_hvgone
    ldr x0, [x9, #BE_RAW]
    str xzr, [x9, #BE_RAW]
    bl _rt_free
    ADR x19, bg_keeps
    mov w20, #KEEPS
3:  ldr x0, [x19, #KP_CM]
    stp xzr, xzr, [x19]             ; KP_P, KP_TIME
    str xzr, [x19, #KP_CM]
    bl _item_comp_release
    add x19, x19, #KP_SIZE
    subs w20, w20, #1
    b.ne 3b
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _bg_leave(LVL*): the player leaves this level, and it is closed: nothing of it is kept
FN _bg_leave
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _bg_level_end
    GCALL _gc_player                ; 0: the world is closed. In another dimension its templates are the same
    cbnz x0, 3f
    GCALL _sbk_leave
3:  BGA x9
    str xzr, [x9, #BG_BRUSH]
    str wzr, [x9, #BG_BRUSHN]
    ADR x10, _bg_sleeping
    str wzr, [x10]
    ADR x10, _bg_sleep_timer
    str wzr, [x10]
    ldp x29, x30, [sp], #16
    ret
; ================================================================ brushing (g/blocks/brush.rs)
; What a brushed block remembers; never saved
.set DUSTS, 8
.set DU_P, 0                        ; P, 0 free
.set DU_COOL, 8                     ; i64 game time from which a stroke counts again
.set DU_RESET, 16                   ; i64 game time from which it fills up again
.set DU_COUNT, 24                   ; u32 strokes
.set DU_FACE, 28                    ; u32 side of the first stroke: the item comes out there
.set DU_SIZE, 32
.zerofill __DATA,__bss,bg_dusts,DU_SIZE*DUSTS,3
; {address, bytes} of what belongs to the level in place, ended by 0: another loaded level's takes its place while that
; one ticks (dimension.s). Every other variable here is the same for all levels, or lives only within one call
.section __DATA,__const
.p2align 3
.globl _bg_level
_bg_level:
    .quad bg+BG_DET, 32                 ; the two lists: detectors, jukeboxes
    .quad bg+BG_VIEW, 16*VIEWS
    .quad bg_dusts, DU_SIZE*DUSTS
    .quad bg_pushed, PD_LIST+PD_ONE*PD_MAX ; these three count for one tick, but all levels have the same clock
    .quad bg_hvgone, 256
    .quad bg_keeps, KP_SIZE*KEEPS
    .quad bg_nkeep, 4
    .quad 0
.set BRUSH_TIME, 200                ; BrushItem.USE_DURATION
.text
.p2align 2
; _bg_brush(x0 LVL*): the brush of the player whose turn it is (BG_BRUSH is in _bg_seat), once a tick (tick_brush). bg_itemon begins it. Like any item in use it
; counts down in VT_USETICKS, so the main loop starts no other use and _vit_use_stop ends it when the button is let go
.set BR_EYE, 0
.set BR_DIR, 24
.set BR_HT, 48
.set BR_EN, BR_HT+HT_SIZE
FN _bg_brush
    BGA x9
    ldr x9, [x9, #BG_BRUSH]
    cbnz x9, 1f
    ret
1:  ENTER (BR_EN+8+15)&~15
    mov x19, x0
    sub w22, w9, #1                 ; the hand
    bl bg_player
    cbz x24, 9f
    ldr w23, [x26, #VT_USETICKS]
    cbz w23, 8f                     ; let go
    bl bg_hand
    ITEM w9, brush
    cmp w0, w9
    b.ne 8f
    ; the block aimed at, unless a mob is nearer
    ldp d0, d1, [x24, #PL_POS]
    ldr d2, [x24, #PL_POS+16]
    ldr s3, [x24, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp, #BR_EYE]
    str d2, [sp, #BR_EYE+16]
    add x0, sp, #BR_DIR
    ldr s0, [x24, #PL_PITCH]
    ldr s1, [x24, #PL_YAW]
    bl _jm_look
    fmov d8, #5.0
    fmov d0, #4.5
    tst w27, #1<<UCF_CREATIVE
    fcsel d8, d8, d0, ne
    fmov d0, d8
    add x0, sp, #BR_EYE
    add x1, sp, #BR_DIR
    add x2, sp, #BR_HT
    bl _ray_pick
    cbz w0, 8f
    fmov d0, d8
    mov x0, x19
    add x1, sp, #BR_EYE
    add x2, sp, #BR_DIR
    add x3, sp, #BR_EN
    bl _combat_pick
    cbz w0, 2f
    ldp d1, d2, [sp, #BR_EYE]
    ldr d3, [sp, #BR_EYE+16]
    ldp d4, d5, [sp, #BR_HT+HT_POINT]
    ldr d6, [sp, #BR_HT+HT_POINT+16]
    fsub d1, d4, d1
    fsub d2, d5, d2
    fsub d3, d6, d3
    fmul d1, d1, d1
    fmadd d1, d2, d2, d1
    fmadd d1, d3, d3, d1
    fsqrt d1, d1
    fcmp d0, d1
    b.ls 8f
2:  BGA x9
    ldr w10, [x9, #BG_BRUSHN]
    add w10, w10, #1
    str w10, [x9, #BG_BRUSHN]
    mov w11, #BRUSH_TIME
    subs w11, w11, w10
    b.ls 8f                         ; its time is over: the held button begins anew
    mov w12, #2                     ; never 1: that is the last bite for the crumbs of food (partwire.s Lchew)
    cmp w11, w12
    csel w11, w11, w12, hi
    str w11, [x26, #VT_USETICKS]
    mov w9, #10                     ; the last tick before the backswing
    udiv w11, w10, w9
    msub w11, w11, w9, w10
    cmp w11, #5
    b.ne 9f
    add x20, sp, #BR_HT
    bl bg_brushdust
    bl bg_stroke
9:  LEAVE
8:  str wzr, [x26, #VT_USETICKS]
    BGA x9
    str xzr, [x9, #BG_BRUSH]
    LEAVE

; bg_brushdust(x20 HT*, x24 PL*, w22 hand): crumbs of the block fly to the side the arm moves to
; (BrushItem.spawnDustParticles, DustParticlesDelta.fromDirection). For a right-handed player
.set BD_DX, 0
.set BD_DZ, 8
.set BD_AT, 16
.set BD_DIR, 40
.set BD_PO, 64
.set PO_ROOM, 112                   ; PO_SIZE of particle.s
bg_brushdust:
    ENTER BD_PO+PO_ROOM
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    mov x0, x19
    bl _lvl_get
    mov w1, w0
    ldp w2, w3, [x20, #HT_X]
    ldr w4, [x20, #HT_Z]
    add x0, sp, #BD_PO
    GOT x16, _pt_po_block           ; weak below, for a build without particles
    blr x16
    ADR x9, bg_dusttype
    ldr w0, [x9]
    tbnz w0, #31, 9f
    GOT x16, _pt_type               ; a table that is only full once the particles are set up
    blr x16
    mov w21, w0
    tbnz w0, #31, 9f
    ldr w23, [x20, #HT_FACE]
    MOV64 x9, 0x3fb999999999999a    ; 0.1
    fmov d4, x9
    fmov d5, #1.0
    fneg d6, d4
    fneg d7, d5
    cmp w23, #DU
    b.hi 1f
    add x0, sp, #BD_DIR             ; above and below: across the view
    ldr s0, [x24, #PL_PITCH]
    ldr s1, [x24, #PL_YAW]
    bl _jm_look
    ldr d0, [sp, #BD_DIR+16]
    ldr d1, [sp, #BD_DIR]
    fneg d1, d1
    b 2f
1:  fmov d0, d5
    fmov d1, d6
    cmp w23, #DN
    b.eq 2f
    fmov d0, d7
    fmov d1, d4
    cmp w23, #DS
    b.eq 2f
    fmov d0, d6
    fmov d1, d7
    cmp w23, #DW
    b.eq 2f
    fmov d0, d4
    fmov d1, d5
2:  fmov d2, #3.0
    cbz w22, 3f                     ; the other arm: mirrored
    fneg d2, d2
3:  fmul d8, d0, d2
    fmul d9, d1, d2
    ldp d10, d11, [x20, #HT_POINT]
    ldr d12, [x20, #HT_POINT+16]
    MOV64 x9, 0x3eb0c6f7a0b5ed8d    ; 1e-6 out of the block
    fmov d3, x9
    fsub d0, d10, d3
    cmp w23, #DW
    fcsel d10, d0, d10, eq
    fsub d0, d12, d3
    cmp w23, #DN
    fcsel d12, d0, d12, eq
    ADR x25, bg_dustrng
    ldr x9, [x25]
    cbnz x9, 4f
    ldr x1, [x19, #LVL_TIME]        ; only looks: its own random, so nothing in the world shifts
    mov x0, x25
    bl _lr_seed
4:  mov x0, x25
    mov w1, #5
    bl _lr_bound
    add w23, w0, #7
5:  mov x0, x25
    bl _lr_double
    fmul d13, d8, d0
    mov x0, x25
    bl _lr_double
    fmul d5, d9, d0
    fmov d3, d13
    movi d4, #0
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    mov w0, w21
    add x1, sp, #BD_PO
    GOT x16, _pt_add
    blr x16
    subs w23, w23, #1
    b.ne 5b
9:  LEAVE
.zerofill __DATA,__bss,bg_dustrng,LR_SIZE,3
.zerofill __DATA,__bss,bg_dusttype,4,2  ; the id of minecraft:block among the particle types

; bg_stroke(x19 LVL*, x20 HT*, w22 hand): BrushItem's sound and BrushableBlockEntity.brush
bg_stroke:
    ENTER
    bl bg_player
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    PK x23, w9, w10, w11
    GET x23
    mov w26, w0
    BNISA w26, Brushable, 1f
    mov w0, w26
    bl bg_plain
    mov w0, w1
    b 2f
1:  mov w0, #SX_brushany
2:  UNP x23
    bl bg_sndb
    BNISA w26, Brushable, 9f
    mov x0, x23
    ldr w1, [x20, #HT_FACE]
    bl bg_dust
    cbz w0, 9f
    mov w1, #1
    bl bg_wear
9:  LEAVE
; bg_plain(w0 suspicious state) -> w0 the state left when it is empty, w1 SX_ of a stroke
bg_plain:
    BLKOF w9, w0
    BGA x11
    ldr w10, [x11, #BG_SUSGRAVEL]
    ldp w0, w12, [x11, #BG_SAND]
    mov w1, #SX_brushsand
    cmp w9, w10
    b.ne 1f
    mov w0, w12
    mov w1, #SX_brushgravel
1:  ret

; bg_dustfind(x0 P) -> x0 its record or 0. Leaf, x9-x11
bg_dustfind:
    ADR x9, bg_dusts
    mov w10, #DUSTS
1:  ldr x11, [x9, #DU_P]
    cmp x11, x0
    b.eq 2f
    add x9, x9, #DU_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov x0, #0
    ret
2:  mov x0, x9
    ret
; bg_dusttold(x0 P): the brushed side is new or forgotten: whoever draws the block or tells others of it looks again. x19 LVL*
bg_dusttold:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GOTO3 x0
    bl _lvl_be
    cbz x0, 1f
    bl _lvl_be_changed
1:  ldp x29, x30, [sp], #16
    ret
; _bg_hitdir(BE*) -> w0 the side 0..5 (DD to DE) suspicious sand or gravel is brushed from, -1 when nobody does: hit_direction,
; where its item comes out (brush.rs brush_block, brushable_geometry). Never saved, as in Horizon; in a server's world it is
; what the server says (save.rs)
FN _bg_hitdir
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov x4, x0
    ldp w1, w2, [x4, #BE_POS]
    ldr w3, [x4, #BE_POS+8]
    PK x0, w1, w2, w3
    bl bg_dustfind                  ; leaves x4 alone
    cbz x0, 1f
    ldr w0, [x0, #DU_FACE]
    b 9f
1:  add x0, x29, #16
    mov x1, x4
    CSTR x2, "hit_direction"
    bl bg_rawget
    cbz w0, 8f
    add x0, x29, #16
    bl _nbtr_int
    cmp w0, #5
    b.ls 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #80
    ret
; bg_dustlevel(w0 strokes) -> w0 the dusted property. Leaf, w9
bg_dustlevel:
    cmp w0, #6
    b.hs 1f
    mov w9, #0b101010010100         ; two bits each: 0, 1 1, 2 2 2, then 3
    lsl w0, w0, #1
    lsr w0, w9, w0
    and w0, w0, #3
    ret
1:  mov w0, #3
    ret
; bg_dust(x0 P, w1 side) -> w0 1 when that was the last stroke. x19 LVL*
bg_dust:
    ENTER 32                        ; SK
    mov x23, x0
    mov w22, w1
    ldr x21, [x19, #LVL_TIME]
    bl bg_dustfind
    mov x20, x0
    cbnz x20, 2f
    ; a new record: a free one, else the one that would fill up first
    ADR x9, bg_dusts
    mov w10, #DUSTS
    MOV64 x12, 0x7fffffffffffffff
1:  ldr x11, [x9, #DU_P]
    ldr x13, [x9, #DU_RESET]
    cmp x11, #0
    csel x13, xzr, x13, eq
    cmp x13, x12
    csel x20, x9, x20, lt
    csel x12, x13, x12, lt
    add x9, x9, #DU_SIZE
    subs w10, w10, #1
    b.ne 1b
    stp x23, xzr, [x20, #DU_P]
    stp wzr, w22, [x20, #DU_COUNT]
    mov x0, x23
    bl bg_dusttold
2:  add x9, x21, #40
    str x9, [x20, #DU_RESET]
    ldr x9, [x20, #DU_COOL]
    cmp x21, x9
    b.lt 8f
    add x9, x21, #10
    str x9, [x20, #DU_COOL]
    mov x0, x23
    bl bg_unpack
    ldr w0, [x20, #DU_COUNT]
    add w9, w0, #1
    str w9, [x20, #DU_COUNT]
    cmp w9, #10
    b.hs 4f
    mov w1, w0
    mov w2, w9
    mov x0, x23
    bl bg_dusted
    GET x23
    mov w1, w0
    mov x0, x23
    mov w2, #2
    bl _bx_ltick
8:  mov w0, #0
    LEAVE
4:  ; done: the item falls out of the brushed side, sand or gravel is left (brushingCompleted)
    GET x23
    mov w24, w0
    str xzr, [x20, #DU_P]
    ldr w22, [x20, #DU_FACE]
    GOTO3 x23
    bl _lvl_be
    cbz x0, 6f
    mov x1, x0
    mov x0, sp
    CSTR x2, "item"
    bl bg_rawitem
    cbz w0, 6f
    add x0, x19, #LVL_RNG
    mov w1, #21
    bl _lr_bound
    add w9, w0, #10
    ldr w10, [sp, #SK_COUNT]
    cmp w10, w9
    csel w9, w9, w10, gt
    str w9, [sp, #SK_COUNT]
    NB x9, x23, w22
    UNP x9
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fmov d4, #0.625
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
    mov x0, x19
    mov x1, sp
    bl _ent_drop
    cbz x0, 5f
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
5:  mov x0, sp
    bl _item_clear
6:  mov x0, x23
    mov w1, #3008
    mov w2, w24
    bl _bx_levent
    mov w0, w24
    bl bg_plain
    mov w1, w0
    mov x0, x23
    bl _bx_set3
    mov w0, #1
    LEAVE
; bg_dusted(x0 P, w1 strokes before, w2 now): the look of the block, when it changes
bg_dusted:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x23, [sp, #24]
    str x0, [sp, #32]
    mov w0, w1
    bl bg_dustlevel
    mov w10, w0
    mov w0, w2
    bl bg_dustlevel
    cmp w0, w10
    b.eq 1f
    mov w23, w0
    ldr x0, [sp, #32]
    bl _bx_get
    str w0, [sp, #16]               ; BNISA leaves its answer in w0
    BNISA w0, Brushable, 1f
    ldr w0, [sp, #16]
    mov w2, w23
    mov w1, #K_dusted
    bl _bx_pset
    mov w1, w0
    ldr x0, [sp, #32]
    bl _bx_set3
1:  ldr x23, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
; NF_BRUSHABLE, x19 LVL*, x0 P: left alone it fills up by two strokes every four ticks (checkReset)
bg_brushtick:
    ENTER
    mov x23, x0
    bl bg_dustfind
    cbz x0, 9f
    mov x20, x0
    ldr x21, [x19, #LVL_TIME]
    ldr w22, [x20, #DU_COUNT]
    mov w24, w22
    cbz w22, 1f
    ldr x9, [x20, #DU_RESET]
    cmp x21, x9
    b.lt 1f
    subs w24, w22, #2
    csel w24, w24, wzr, gt
    str w24, [x20, #DU_COUNT]
    add x9, x21, #4
    str x9, [x20, #DU_RESET]
1:  cbz w24, 2f
    GET x23
    mov w1, w0
    mov x0, x23
    mov w2, #2
    bl _bx_ltick
    b 3f
2:  str xzr, [x20, #DU_P]
    mov x0, x23
    bl bg_dusttold
3:  mov x0, x23
    mov w1, w22
    mov w2, w24
    bl bg_dusted
9:  LEAVE

; bg_unpack(x0 P): the loot table saved in it becomes one item (unpackLootTable). x19 LVL*
.section __TEXT,__const
Lloots: .asciz "LootTable"
    .asciz "LootTableSeed"
    .asciz "item"
    .byte 0
.text
.p2align 2
bg_unpack:
    ENTER 32+48+128                 ; SK, NV, the name
    mov x23, x0
    GOTO3 x23
    bl _lvl_be
    cbz x0, 9f
    mov x20, x0
    mov x1, x0
    add x0, sp, #32
    CSTR x2, "LootTable"
    bl bg_rawget
    cmp w0, #TAG_STRING
    b.ne 9f
    add x0, sp, #32
    add x1, sp, #80
    mov w2, #128
    bl _nbtr_str
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    GET x23
    mov w1, w0
    mov x0, x23
    add x2, sp, #80
    mov x3, #0
    ADR x4, bg_emitone
    mov x5, sp
    bl bg_roll
    mov x0, x20
    ADR x1, Lloots
    ADR x2, bg_putitem
    mov x3, sp
    bl bg_rawedit
    mov x0, sp
    bl _item_clear
9:  LEAVE
; bg_emitone(SK *ctx, const SK*): keeps the first
bg_emitone:
    ldr w9, [x0, #SK_ITEM]
    cbnz w9, 1f
    b _item_copy
1:  ret
; bg_putitem(NW*, const SK*): writer for bg_rawedit: the stack as "item"
bg_putitem:
    mov x2, x1
    CSTR x1, "item"
; bg_put(NW*, x1 key, x2 const SK*): nothing for an empty stack
bg_put:
    ldp w9, w10, [x2]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    b _item_nbt_write
1:  ret

; ================================================================ blocks that take the item in the hand
; bg_special() -> w0 0 not one of these, or the empty hand's turn; 1 nothing, and nothing else of the block either;
; 2 done, swing; 3 done without. Registers of the click; here w26 is the state and x23 its P.
; UseBlock's order (g/items/use_hand.rs): useItemOn for either hand, useWithoutItem only for the main hand.
.set SP_ITEM, 0                     ; u32 item in the hand, 0 none
.set SP_NAME, 8                     ; cstr its name
.set SP_SK, 16                      ; SK one of it, or what comes out
.set SP_SIX, 48                     ; SK[6] a bookshelf
.set SP_UR, 48                      ; UR
.set SP_CTX, 240                    ; {P, w dir}, or {NV*, SK*}
.set SP_NV, 256                     ; NV
.set SP_NV2, 304
.set SP_SIZE, 352
bg_special:
    ENTER SP_SIZE
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    PK x23, w9, w10, w11
    GET x23
    mov w26, w0
    BNSF w26, SF_AIR, 1f
    b sp_none
1:  stp xzr, xzr, [sp, #SP_SK]
    stp xzr, xzr, [sp, #SP_SK+16]
    str xzr, [sp, #SP_NAME]
    bl bg_hand
    str w0, [sp, #SP_ITEM]
    cbz w0, 2f
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    str x0, [sp, #SP_NAME]
2:
.macro SPC cls, to
    BNISA w26, \cls, 3f
    b \to
3:
.endm
    SPC AbstractCauldron, sp_cauldron
    SPC Composter, sp_composter
    SPC Jukebox, sp_jukebox
    SPC Lectern, sp_lectern
    SPC ChiseledBookShelf, sp_shelf
    SPC DecoratedPot, sp_pot
    SPC Beehive, sp_hive
    SPC Vault, sp_vault
    SPC Campfire, sp_camp
    SPC Shelf, sp_hang
    SPC Sign, sp_sign
    BEQB w26, tnt, sp_tnt
    BNEB w26, pumpkin, sp_none
    b sp_pumpkin
; the key of a vault (g/blocks/vault.rs). What it does not care for goes on as with any block
sp_vault:
    GOTO3 x23
    mov x4, x21
    GCALL _trial_use_vault
    tbnz w0, #31, sp_none
    cbz w0, sp_swing
    mov w1, w0
    bl bg_eatup
    b sp_swing
; a shelf (blkuse.s): only for the main hand
sp_hang:
    cbnz w22, sp_none
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x25
    ubfx w4, w27, #UCF_CREATIVE, #1
    GCALL _bu_shelf
    LEAVE
; food on a campfire: into the first free place (CampfireBlock.useItemOn, placeFood). The click is used up on a full one too
sp_camp:
    ldr w9, [sp, #SP_ITEM]
    cbz w9, sp_none
    mov w0, #RT_CAMPFIRE
    mov x1, x21
    bl _recipe_cook
    tbnz w0, #31, sp_none           ; a shovel puts it out: blockplace.s
    str w0, [sp, #SP_CTX]
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, sp_swing                ; the server puts it there
    bl bg_be
    cbz x0, sp_none
    ldr w9, [x0, #BE_NITEMS]
    cmp w9, #4
    b.lo sp_none
    str x0, [sp, #SP_CTX+8]
    mov w9, #0
1:  add x10, x0, x9, lsl #5
    ldr w11, [x10, #BE_ITEMS+SK_COUNT]
    cmp w11, #0
    b.le 2f
    add w9, w9, #1
    cmp w9, #4
    b.lo 1b
    b sp_done
2:  ldr w12, [sp, #SP_CTX]
    ADR x11, bg_recs
    ldr x11, [x11]
    mov w13, #RC_SIZE
    umaddl x11, w12, w13, x11
    ldr w11, [x11, #RC_TIME]
    add x9, x0, w9, uxtw #2
    str wzr, [x9, #BECF_DONE]
    str w11, [x9, #BECF_TIME]
    add x0, x10, #BE_ITEMS
    bl bg_one1
    mov w1, #1
    bl bg_eatup
    mov w0, #STC_INTERACT_WITH_CAMPFIRE
    mov w1, #1
    GCALL _stat_custom
    GEV x23, block_change, w26
    ldr x0, [sp, #SP_CTX+8]
    bl _lvl_be_changed
    b sp_swing
sp_none:
    mov w0, #0
    LEAVE
sp_pass:
    mov w0, #1
    LEAVE
sp_swing:
    mov w0, #2
    LEAVE
sp_done:
    mov w0, #3
    LEAVE
; bg_be() -> x0 BE* at x23 or 0
bg_be:
    GOTO3 x23
    b _lvl_be
; bg_one1(x0 SK *out): one of the hand's stack
bg_one1:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x21
    bl _item_copy
    ldr x0, [sp, #16]
    mov w9, #1
    str w9, [x0, #SK_COUNT]
    ldp x29, x30, [sp], #32
    ret
; bg_intag(cstr item tag) -> w0 1 when the item in the hand has it
bg_intag:
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    mov w0, #1
    bl _tag_find
    tbnz w0, #31, 1f
    mov w9, w0
    ldr w1, [x21, #SK_ITEM]
    mov w0, w9
    ldp x29, x30, [sp], #16
    b _tag_has
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret
; bg_put1(w1 state): the block at x23 becomes that
bg_put1:
    mov x0, x23
    b _bx_set3
.macro ISITEM n, to                 ; branch when the hand holds that item
    ldr w9, [sp, #SP_ITEM]
    ITEM w10, \n
    cmp w9, w10
    b.eq \to
.endm
.macro BSOUND n                     ; at the block's middle
    UNP x23
    mov w0, #SX_\n
    bl bg_sndb
.endm

; ---------------------------------------------------------------- TNT (g/entities/tnt.rs ignite_tnt)
sp_tnt:
    ldr w9, [sp, #SP_ITEM]
    ITEM w10, flint_and_steel
    ITEM w11, fire_charge
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.ne sp_none
    cmp w9, w10
    cset w25, ne                    ; 1 = a fire charge
    mov x0, x21                     ; TntBlock.prime: an adventure player whose stack's can_break does not name it only swings
    mov w1, w26
    bl _gm_can_break
    cbz w0, sp_swing
    str w25, [sp, #SP_CTX]
    UNP x23
    ADR x9, _xpl_player_id
    ldr w4, [x9]
    mov x0, x19
    bl _tnt_light
    cbnz x0, 1f
    CSTR x0, "block.minecraft.tnt.disabled"
    bl bg_say                       ; the rule is off: the item may light a fire on it instead
    b sp_none
1:  GEV x23, prime_fuse
    ; the lighter's own sound (hc/items fire_starter_pitch)
    add x0, x19, #LVL_RNG
    bl _lr_float
    LF s1, 0.4
    LF s2, 0.8
    fmadd s4, s0, s1, s2
    mov w0, #SX_flint
    ldr w9, [sp, #SP_CTX]
    cbz w9, 2f
    str s0, [sp, #SP_CTX+4]
    add x0, x19, #LVL_RNG
    bl _lr_float
    ldr s1, [sp, #SP_CTX+4]
    fsub s0, s1, s0
    LF s1, 0.2
    fmov s2, #1.0
    fmadd s4, s0, s1, s2
    mov w0, #SX_charge2
2:  UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    bl bg_snd
    bl bg_inv
    mov w1, #1
    ldr w9, [sp, #SP_CTX]
    cbnz w9, 3f
    bl bg_wear
    b sp_swing
3:  bl bg_eatup
    b sp_swing

; ---------------------------------------------------------------- cauldrons (hc/cauldron.rs CauldronInteractions)
sp_cauldron:
    ldr w9, [sp, #SP_ITEM]
    cbz w9, sp_none
    BNEB w26, water_cauldron, 1f    ; washing dye off goes before everything else
    CSTR x0, "minecraft:cauldron_can_remove_dye"
    bl bg_intag
    cbz w0, 1f
    mov x0, x21
    CSTR x1, "minecraft:dyed_color"
    add x2, sp, #SP_NV
    bl _item_comp_get
    cbz w0, sp_none
    mov x0, x21
    CSTR x1, "minecraft:dyed_color"
    mov x2, #0
    bl bg_compedit
    b cd_lower
1:  ISITEM lava_bucket, cd_lava
    ISITEM water_bucket, cd_water
    ISITEM powder_snow_bucket, cd_snow
    BNEB w26, cauldron, 2f
    ISITEM potion, cd_potion
    b sp_none
2:  BNEB w26, water_cauldron, 3f
    ISITEM bucket, cd_getwater
    ISITEM glass_bottle, cd_bottle
    ISITEM potion, cd_topup
    ldr x0, [sp, #SP_NAME]
    CSTR x1, "_banner"
    bl bg_ends
    cbnz x0, cd_banner
    ldr x0, [sp, #SP_NAME]
    CSTR x1, "_shulker_box"
    bl bg_ends
    cbnz x0, cd_box
    b sp_none
3:  ISITEM bucket, 4f
    b sp_none
4:  BNEB w26, lava_cauldron, 5f
    ITEM w0, lava_bucket
    mov w25, #SX_fill_lava
    b cd_fill
5:  BNEB w26, powder_snow_cauldron, sp_none
    GP w26, level
    cmp w0, #3
    b.ne sp_none
    ITEM w0, powder_snow_bucket
    mov w25, #SX_fill_snow
    b cd_fill
cd_getwater:
    GP w26, level
    cmp w0, #3
    b.ne sp_none
    ITEM w0, water_bucket
    mov w25, #SX_fill
cd_fill:                            ; the bucket takes all of it. w25 is x25's, so it comes back first
    mov w9, #GE_fluid_pickup
    stp w25, w9, [sp, #SP_CTX]
    bl bg_inv
    mov w1, #1
    bl bg_becomes
    DEFN w1, cauldron
cd_set:                             ; w1 the new state, the sound and the game event in SP_CTX
    bl bg_put1
    UNP x23
    ldr w0, [sp, #SP_CTX]
    bl bg_sndb
    mov x0, x23
    ldr w1, [sp, #SP_CTX+4]
    mov w2, #-1
    bl _bx_ge0
    b sp_swing
cd_lava:
    bl cd_under
    cbnz w0, sp_done
    DEFN w26, lava_cauldron
    mov w9, #SX_empty_lava
    b cd_pour
cd_snow:
    bl cd_under
    cbnz w0, sp_done
    DEFN w26, powder_snow_cauldron
    SP w26, level, #3
    mov w9, #SX_empty_snow
    b cd_pour
cd_water:
    DEFN w26, water_cauldron
    SP w26, level, #3
    mov w9, #SX_empty
cd_pour:
    mov w10, #GE_fluid_place
    stp w9, w10, [sp, #SP_CTX]
    ITEM w0, bucket
    mov w1, #1
    bl bg_becomes
    mov w1, w26
    b cd_set
cd_potion:
    mov x0, x21
    bl bg_iswater
    cbz w0, sp_none
    DEFN w26, water_cauldron
    SP w26, level, #1
    b cd_empty
cd_topup:
    GP w26, level
    cmp w0, #3
    b.eq sp_none
    add w9, w0, #1
    str w9, [sp, #SP_CTX]
    mov x0, x21
    bl bg_iswater
    cbz w0, sp_none
    ldr w9, [sp, #SP_CTX]
    SP w26, level, w9
cd_empty:
    mov w9, #SX_bottle_empty
    mov w10, #GE_fluid_place
    stp w9, w10, [sp, #SP_CTX]
    ITEM w0, glass_bottle
    mov w1, #1
    bl bg_becomes
    mov w1, w26
    b cd_set
cd_bottle:
    add x0, sp, #SP_SK
    bl bg_mkwater
    add x0, sp, #SP_SK
    mov w1, #1
    bl bg_filled
    BSOUND bottle_fill
    b cd_lower
cd_box:                             ; what is in it stays in it
    ITEM w9, shulker_box
    ldr w10, [sp, #SP_ITEM]
    cmp w9, w10
    b.eq sp_none
    add x0, sp, #SP_SK
    bl bg_one1
    ITEM w9, shulker_box
    str w9, [sp, #SP_SK+SK_ITEM]
    b cd_washed
cd_banner:                          ; without its uppermost pattern
    mov x0, x21
    CSTR x1, "minecraft:banner_patterns"
    add x2, sp, #SP_NV
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.ne sp_none
    ldr w9, [sp, #SP_NV+NV_COUNT]
    cbz w9, sp_none
    add x0, sp, #SP_SK
    bl bg_one1
    ldr w9, [sp, #SP_NV+NV_COUNT]
    ADR x2, bg_fewer
    cmp w9, #1
    csel x2, x2, xzr, ne
    add x0, sp, #SP_SK
    CSTR x1, "minecraft:banner_patterns"
    add x3, sp, #SP_NV
    bl bg_compedit
cd_washed:
    add x0, sp, #SP_SK
    mov w1, #0
    bl bg_filled
cd_lower:                           ; LayeredCauldronBlock.lowerFillLevel
    GP w26, level
    sub w9, w0, #1
    cmp w9, #0
    b.gt 1f
    DEFN w26, cauldron
    b 2f
1:  SP w26, level, w9
2:  mov w1, w26
    bl bg_put1
    GEV0 x23, block_change, w26
    ISITEM glass_bottle, 3f
    b sp_swing
3:  GEV0 x23, fluid_pickup
    b sp_swing
; bg_inv(): x25 the inventory again
bg_inv:
    ADR x16, _ent_g
    ldr x25, [x16, #G_INV]
    ret
; cd_under() -> w0 1 when the fluid above is water: lava and powder snow stay in the bucket
cd_under:
    str x30, [sp, #-16]!
    GETI x23, DU
    FLU w9, w0
    and w9, w9, #0xff
    cmp w9, #1
    cset w0, eq
    ldr x30, [sp], #16
    ret
; bg_fewer(NW*, const NV *list): writer for bg_compedit: the patterns but the last
bg_fewer:
    ENTER 80                        ; NI, NV
    mov x19, x0
    mov x20, x1
    CSTR x1, "minecraft:banner_patterns"
    mov w2, #TAG_COMPOUND
    ldr w21, [x20, #NV_COUNT]
    sub w21, w21, #1
    mov w3, w21
    bl _nbtw_list
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
1:  cbz w21, 9f
    sub w21, w21, #1
    mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    ldp x1, x2, [sp, #NI_SIZE+NV_PTR]
    sub x2, x2, x1
    mov x0, x19
    bl _nbtw_raw
    b 1b
9:  LEAVE

; bg_compedit(SK*, cstr key, x2 fn(NW*, ctx) or 0, x3 ctx): the stack's components without key, then what fn writes.
; Damage and the rest stay
FN _bg_compedit
bg_compedit:
    ENTER 176                       ; NW, NI at 32, root at 64, entry at 112
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, x1
    bl _strlen
    mov x23, x0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ldr w2, [x19, #SK_DAMAGE]
    cbz w2, 1f
    mov x0, sp
    CSTR x1, "minecraft:damage"
    bl _nbtw_int
1:  ldr x9, [x19, #SK_COMP]
    cbz x9, 4f
    add x0, sp, #64
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 4f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_iter
2:  add x0, sp, #32
    add x1, sp, #112
    bl _nbtr_next
    cbz w0, 4f
    ldr w9, [sp, #112+NV_KEYLEN]
    cmp w9, w23
    b.ne 3f
    ldr x0, [sp, #112+NV_KEY]
    mov x1, x20
    mov x2, x23
    bl _memcmp
    cbz w0, 2b
3:  mov x0, sp
    add x1, sp, #112
    bl _save_entry
    b 2b
4:  cbz x21, 5f
    mov x0, sp
    mov x1, x22
    blr x21
5:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 6f
    mov x0, x19
    add x1, sp, #64
    bl _item_comp_set
6:  mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- composter (g/blocks/composter.rs use_composter)
; The chance is the pack's one number per item; a full one is emptied by _use_block.
sp_composter:
    ldr w0, [sp, #SP_ITEM]
    cbz w0, sp_none
    bl _item_rec
    ldrb w9, [x0, #IT_COMPOST]
    cbz w9, sp_none
    str w9, [sp, #SP_CTX]
    GP w26, level
    cmp w0, #8
    b.hs sp_none
    cmp w0, #7                      ; about to be ready: nothing goes in, but the click counts
    b.eq sp_swing
    mov w4, #1
    cbz w0, 1f
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr w9, [sp, #SP_CTX]
    ucvtf d1, w9
    mov w10, #100
    ucvtf d2, w10
    fdiv d1, d1, d2
    fcmp d0, d1
    cset w4, mi
1:  GOTO3 x23
    bl _blk_compost
    mov w1, #1
    bl bg_eatup
    b sp_swing

; ---------------------------------------------------------------- jukebox (g/blocks/jukebox.rs). No playlist mode
.section __TEXT,__const
Lrecord: .asciz "RecordItem"
    .asciz "ticks_since_song_started"
    .byte 0
Lbook: .asciz "Book"
    .asciz "Page"
    .byte 0
Lpotitem: .asciz "item"
    .byte 0
Lshelf: .asciz "Items"
    .asciz "last_interacted_slot"
    .byte 0
.text
.p2align 2
sp_jukebox:
    GP w26, has_record
    cbnz w0, jb_out
    ldr x0, [sp, #SP_NAME]
    cbz x0, sp_none
    bl bg_song
    cbz x0, sp_none
    str x0, [sp, #SP_CTX]
    bl bg_be
    cbz x0, sp_none
    str x0, [sp, #SP_NV]
    add x0, sp, #SP_SK
    bl bg_one1
    mov w1, #1
    bl bg_eatup
    ldr x0, [sp, #SP_NV]
    ADR x1, Lrecord
    ADR x2, bg_putrecord
    add x3, sp, #SP_SK
    bl bg_rawedit
    SP w26, has_record, #1
    mov x0, x23
    mov w1, w26
    mov w2, #2
    bl _bx_set
    GEV0 x23, block_change, w26
    ldr x0, [sp, #SP_CTX]
    bl bg_play
    BLKOF w1, w26
    mov x0, x23
    bl _bx_upd
    GEV x23, block_change, w26
    add x0, sp, #SP_SK
    bl _item_clear
    b sp_swing
jb_out:                             ; the record jumps out
    cbnz w22, sp_none
    SP w26, has_record, #0
    bl bg_be
    cbz x0, sp_pass
    str x0, [sp, #SP_NV]
    mov x1, x0
    add x0, sp, #SP_SK
    CSTR x2, "RecordItem"
    bl bg_rawitem
    ldr x0, [sp, #SP_NV]
    ADR x1, Lrecord
    mov x2, #0
    bl bg_rawedit
    mov x0, x23
    mov w1, w26
    mov w2, #2
    bl _bx_set
    GEV0 x23, block_change, w26
    mov x0, x23
    bl bg_songend
    ldr w9, [sp, #SP_SK+SK_ITEM]
    cbz w9, 1f
    add x0, x19, #LVL_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #LVL_RNG
    bl _lr_float
    fmov s1, #0.5
    LF s2, 0.7
    fsub s8, s8, s1
    fsub s0, s0, s1
    fmul s8, s8, s2
    fmul s0, s0, s2
    fcvt d8, s8
    fcvt d9, s0
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    ldr d4, Lpop
    fadd d0, d0, d3
    fadd d0, d0, d8
    fadd d1, d1, d4
    fadd d2, d2, d3
    fadd d2, d2, d9
    mov x0, x19
    add x1, sp, #SP_SK
    bl _ent_drop
    add x0, sp, #SP_SK
    bl _item_clear
1:  BLKOF w1, w26
    mov x0, x23
    bl _bx_upd
    b sp_swing
.p2align 3
Lpop: .double 1.01
bg_putrecord:                       ; writers for bg_rawedit
    mov x2, x1
    CSTR x1, "RecordItem"
    b bg_put
bg_putbook:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x2, x1
    CSTR x1, "Book"
    bl bg_put
    ldr x0, [sp, #16]
    CSTR x1, "Page"
    mov w2, #0
    ldp x29, x30, [sp], #32
    b _nbtw_int

; bg_song(x0 item name) -> x0 the name of its song, or 0: "minecraft:music_disc_13" plays jukebox_song/13
bg_song:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "minecraft:music_disc_"
    mov x2, #21
    bl _strncmp
    ldr x9, [sp, #16]
    add x9, x9, #21
    cmp w0, #0
    csel x0, x9, xzr, eq
    ldp x29, x30, [sp], #32
    ret
; bg_number(const JV*) -> d0 a number in the pack's own JSON
bg_number:
    ldr x0, [x0, #JV_PTR]
    mov x1, #0
    b _strtod
; bg_songfile(x0 song, x1 u64 *len) -> x0 its JSON or 0
bg_songfile:
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x0, sp, #32
    CSTR x1, "jukebox_song/"
    mov x2, #96
    bl _strlcpy
    add x0, sp, #32
    ldr x1, [sp, #16]
    mov x2, #96
    bl _strlcat
    add x0, sp, #32
    ldr x1, [sp, #24]
    bl _json_file
    ldp x29, x30, [sp], #128
    ret
; bg_play(x0 song): JukeboxSongPlayer.play at x23: event 1010 with the sound event's id as its data, the line above the
; hotbar, and the time it ends: its length and a second more (JukeboxSong.hasFinished)
.set JP_LEN, 0
.set JP_JV, 16
.set JP_TEXT, 48
.set JP_LINE, 304
bg_play:
    ENTER 624
    mov x20, x0
    mov x1, sp
    bl bg_songfile
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp, #JP_LEN]
    CSTR x2, "length_in_seconds"
    add x3, sp, #JP_JV
    bl _json_find
    cmp w0, #1
    b.ne 9f
    add x0, sp, #JP_JV
    bl bg_number
    fmov d1, #20.0
    fmul d0, d0, d1
    fcvtps x9, d0
    ldr x10, [x19, #LVL_TIME]
    add x9, x9, x10
    add x2, x9, #20
    BGA x0
    add x0, x0, #BG_JUK
    mov x1, x23
    bl bg_listadd
    ; which sound
    mov w24, #-1
    mov x0, x21
    ldr x1, [sp, #JP_LEN]
    CSTR x2, "sound_event"
    add x3, sp, #JP_JV
    bl _json_find
    cmp w0, #1
    b.ne 1f
    add x0, sp, #JP_JV
    add x1, sp, #JP_TEXT
    mov x2, #256
    bl _json_str
    add x0, sp, #JP_TEXT
    bl _snd_find
    mov w24, w0
1:  mov x0, x23
    mov w1, #1010
    mov w2, w24
    bl _bx_levent
    mov x0, x23
    mov w1, #GE_jukebox_play
    mov w2, #-1
    bl _bx_ge0
    GOTO3 x23                       ; the parrots nearby dance
    mov w4, #1
    bl _land_record
    ; now playing
    mov x0, x21
    ldr x1, [sp, #JP_LEN]
    CSTR x2, "description|translate"
    add x3, sp, #JP_JV
    bl _json_find
    cmp w0, #1
    b.ne 9f
    add x0, sp, #JP_JV
    add x1, sp, #JP_TEXT
    mov x2, #256
    bl _json_str
    add x0, sp, #JP_TEXT
    bl _lang_get
    cbz x0, 9f
    mov x22, x0
    CSTR x0, "record.nowPlaying"
    bl _lang_get
    cbz x0, 9f
    mov x24, x0
    CSTR x1, "%s"
    bl _strstr
    cbz x0, 9f
    mov x25, x0
    add x0, sp, #JP_LINE
    mov x1, x24
    mov x2, #320
    bl _strlcpy
    sub x9, x25, x24
    cmp x9, #319
    b.hs 9f
    add x10, sp, #JP_LINE
    strb wzr, [x10, x9]
    add x0, sp, #JP_LINE
    mov x1, x22
    mov x2, #320
    bl _strlcat
    add x0, sp, #JP_LINE
    add x1, x25, #2
    mov x2, #320
    bl _strlcat
    add x0, sp, #JP_LINE
    bl _bg_action
9:  LEAVE

; ---------------------------------------------------------------- lectern (g/interface/books.rs)
sp_lectern:
    GP w26, has_book
    cbnz w0, sp_none                ; its screen
    ldr w9, [sp, #SP_ITEM]
    cbz w9, 1f
    CSTR x0, "minecraft:lectern_books"
    bl bg_intag
    cbz w0, 1f
    bl bg_be
    cbz x0, 1f
    str x0, [sp, #SP_NV]
    add x0, sp, #SP_SK
    bl bg_one1
    mov w1, #1
    bl bg_eatup
    ldr x0, [sp, #SP_NV]
    ADR x1, Lbook
    ADR x2, bg_putbook
    add x3, sp, #SP_SK
    bl bg_rawedit
    add x0, sp, #SP_SK
    bl _item_clear
    GOTO3 x23
    mov w4, #1
    bl _blk_book
    BSOUND bookput
    b sp_swing
1:  cbnz w22, sp_none
    b sp_done

; ---------------------------------------------------------------- chiseled bookshelf (g/blocks/chiseled_bookshelf.rs)
sp_shelf:
    ; which slot: _use_block with an empty hand tells
    mov x0, x19
    mov x1, x20
    mov w2, #0
    mov w3, w27
    ldr s0, [x24, #PL_YAW]
    add x4, sp, #SP_UR
    bl _use_block
    str w0, [sp, #SP_NV2]           ; 0 not on its face, USE_SUCCESS a book there, else none
    ldr w9, [sp, #SP_UR+UR_ARG]
    str w9, [sp, #SP_NV2+4]
    ldr w9, [sp, #SP_ITEM]
    cbz w9, 1f
    CSTR x0, "minecraft:bookshelf_books"
    bl bg_intag
    cbnz w0, 2f
1:  cbnz w22, sp_none
    ldr w0, [sp, #SP_NV2]
    cbz w0, sp_pass
    cmp w0, #USE_SUCCESS
    b.ne sp_done
    b sh_take
2:  ldr w0, [sp, #SP_NV2]
    cbz w0, sp_pass
    cmp w0, #USE_SUCCESS
    b.ne 3f
    cbnz w22, sp_none
    b sh_take
3:  ; a book goes in
    bl sh_load
    cbz x0, sp_pass
    ldr w9, [sp, #SP_NV2+4]
    add x10, sp, #SP_SIX
    add x0, x10, x9, lsl #5
    bl bg_one1
    mov w1, #1
    bl bg_eatup
    ldr w9, [sp, #SP_ITEM]
    ITEM w10, enchanted_book
    cmp w9, w10
    mov w9, #SX_shelfin
    mov w10, #SX_shelfine
    csel w9, w10, w9, eq
    str w9, [sp, #SP_CTX]
    bl sh_store
    UNP x23
    ldr w0, [sp, #SP_CTX]
    bl bg_sndb
    GEV x23, block_change
    b sp_swing
sh_take:                            ; and out into the hand
    bl sh_load
    cbz x0, sp_pass
    ldr w9, [sp, #SP_NV2+4]
    add x10, sp, #SP_SIX
    add x1, x10, x9, lsl #5
    add x0, sp, #SP_SK
    bl _item_move
    ldr w9, [sp, #SP_SK+SK_ITEM]
    ITEM w10, enchanted_book
    cmp w9, w10
    mov w9, #SX_shelfout
    mov w10, #SX_shelfoute
    csel w9, w10, w9, eq
    str w9, [sp, #SP_CTX]
    bl sh_store
    UNP x23
    ldr w0, [sp, #SP_CTX]
    bl bg_sndb
    GEV x23, block_change
    ldr w9, [sp, #SP_SK+SK_ITEM]
    cbz w9, sp_swing
    add x0, sp, #SP_SK
    bl bg_give
    b sp_swing
; sh_load() -> x0 BE* or 0: its six stacks into the caller's SP_SIX. These two use the frame of bg_special.
sh_load:
    stp x29, x30, [sp, #-16]!
    bl bg_be
    cbz x0, 9f
    str x0, [sp, #16+SP_CTX+8]
    add x9, sp, #16+SP_SIX
    mov w10, #12
1:  stp xzr, xzr, [x9], #16
    subs w10, w10, #1
    b.ne 1b
    mov x1, x0
    add x0, sp, #16+SP_NV
    CSTR x2, "Items"
    bl bg_rawget
    cmp w0, #0
    add x2, sp, #16+SP_NV
    csel x2, x2, xzr, ne
    add x0, sp, #16+SP_SIX
    mov w1, #6
    bl _items_nbt_read
    ldr x0, [sp, #16+SP_CTX+8]
9:  ldp x29, x30, [sp], #16
    ret
; sh_store(): saves them with the slot touched, and the block shows which are there (updateState)
sh_store:
    stp x29, x30, [sp, #-16]!
    stp x20, x22, [sp, #-16]!
    ldr x0, [sp, #32+SP_CTX+8]
    ADR x1, Lshelf
    ADR x2, sh_write
    add x3, sp, #32+SP_SIX
    ldr w9, [sp, #32+SP_NV2+4]
    ADR x10, bg_lastslot
    str w9, [x10]
    bl bg_rawedit
    add x20, sp, #32+SP_SIX
    mov w22, #0
1:  mov x0, x20
    bl _item_empty
    eor w2, w0, #1
    mov w0, w26
    add w1, w22, #K_slot_0_occupied
    bl _bx_pset
    mov w26, w0
    add x0, x20, #0
    bl _item_clear
    add x20, x20, #SK_SIZE
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    mov w1, w26
    bl bg_put1
    bl bg_analogchanged
    ldp x20, x22, [sp], #16
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,bg_lastslot,4,2
.text
.p2align 2
sh_write:                           ; (NW*, const SK[6])
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x2, x1
    CSTR x1, "Items"
    mov w3, #6
    bl _items_nbt_write
    ldr x0, [sp, #16]
    CSTR x1, "last_interacted_slot"
    ADR x9, bg_lastslot
    ldr w2, [x9]
    ldp x29, x30, [sp], #32
    b _nbtw_int
; bg_analogchanged(): comparators read the block at x23 again (BlockEntity.setChanged)
bg_analogchanged:
    GOTO3 x23
    b _blk_contents

; ---------------------------------------------------------------- decorated pot (g/blocks/decorated_pot.rs)
; It wobbles by a block event (1, 0 something went in, 1 it did not fit): _entm_block_event
sp_pot:
    mov x0, x23
    bl bg_unpack
    ldr w9, [sp, #SP_ITEM]
    cbz w9, 8f
    bl bg_be
    cbz x0, sp_pass
    str x0, [sp, #SP_CTX+8]
    mov x1, x0
    add x0, sp, #SP_SK
    CSTR x2, "item"
    bl bg_rawitem
    cbz w0, 1f
    add x0, sp, #SP_SK
    mov x1, x21
    bl _item_same
    cbz w0, 7f
    add x0, sp, #SP_SK
    bl _item_max
    ldr w9, [sp, #SP_SK+SK_COUNT]
    cmp w9, w0
    b.ge 7f
    add w9, w9, #1
    str w9, [sp, #SP_SK+SK_COUNT]
    b 2f
1:  add x0, sp, #SP_SK
    bl bg_one1
2:  mov w3, #0                      ; WobbleStyle.POSITIVE
    bl bg_potwobble
    mov w1, #1
    bl bg_eatup
    ldr x0, [sp, #SP_CTX+8]
    ADR x1, Lpotitem
    ADR x2, bg_putitem
    add x3, sp, #SP_SK
    bl bg_rawedit
    add x0, sp, #SP_SK
    bl _item_max
    scvtf s1, w0
    ldr s0, [sp, #SP_SK+SK_COUNT]
    scvtf s0, s0
    fdiv s0, s0, s1
    fmov s1, #0.5
    LF s2, 0.7
    fmul s0, s0, s1
    fadd s8, s0, s2
    add x0, sp, #SP_SK
    bl _item_clear
    mov x0, x23
    bl bg_center
    fmov s3, #1.0
    fmov s4, s8
    mov w0, #SX_potin
    bl bg_snd
    UNP x23
    GCALL _pt_pot
    bl bg_analogchanged
    GEV x23, block_change
    b sp_swing
7:  add x0, sp, #SP_SK
    bl _item_clear
8:  cbnz w22, sp_none
    BSOUND potfail
    mov w3, #1                      ; NEGATIVE
    bl bg_potwobble
    GEV x23, block_change
    b sp_swing
; bg_potwobble(w3 0 or 1; x23 P, w26 the pot)
bg_potwobble:
    mov x0, x23
    mov w1, w26
    mov w2, #1
    b _bx_bevent

; ---------------------------------------------------------------- hives (BeehiveBlock.useItemOn)
sp_hive:
    mov w0, w26
    bl bg_hivefull
    b.lt sp_none
    ISITEM shears, 1f
    ISITEM glass_bottle, 2f
    b sp_none
1:  mov w9, #-1
    str x23, [sp, #SP_CTX]
    str w9, [sp, #SP_CTX+8]
    mov x0, x23
    mov w1, w26
    CSTR x2, "minecraft:harvest/beehive"
    mov x3, x21
    ADR x4, bg_emitpop
    add x5, sp, #SP_CTX
    bl bg_roll
    mov w0, #SX_hiveshear
    bl bg_sndp
    mov w1, #1
    bl bg_wear
    GEV x23, shear
    b 3f
2:  mov w0, #SX_bottle_fill
    bl bg_sndp
    ITEM w0, honey_bottle
    mov w1, #0
    bl bg_becomes
    GEV x23, fluid_pickup
3:  bl bg_hvuse
    b sp_swing

; ---------------------------------------------------------------- pumpkins (g/blocks/pumpkin.rs)
sp_pumpkin:
    ISITEM shears, 1f
    b sp_none
1:  ldr w9, [x20, #HT_FACE]
    cmp w9, #DU
    b.hi 2f
    ldr s0, [x24, #PL_YAW]          ; on top or below: the side towards the player
    LF s1, 90.0
    fdiv s0, s0, s1
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w9, s0
    and w9, w9, #3
    MOV32 w10, 0x04030502           ; looking south: north, west: east, north: south, east: west
    lsl w9, w9, #3
    lsr w9, w10, w9
    and w9, w9, #7
2:  str w9, [sp, #SP_CTX+8]
    str x23, [sp, #SP_CTX]
    mov x0, x23
    mov w1, w26
    CSTR x2, "minecraft:carve/pumpkin"
    mov x3, x21
    ADR x4, bg_emitseed
    add x5, sp, #SP_CTX
    bl bg_roll
    BSOUND carve
    DEFN w26, carved_pumpkin
    ldr w9, [sp, #SP_CTX+8]
    SP w26, facing, w9
    mov w1, w26
    bl bg_put1
    mov w1, #1
    bl bg_wear
    GEV x23, shear
    b sp_swing
; bg_emitseed({P, w dir}*, const SK*): out of the carved side
bg_emitseed:
    ENTER
    ADR x28, _bx
    ldr x19, [x28, #BX_LVL]
    mov x20, x1
    ldr x23, [x0]
    ldr w22, [x0, #8]
    bl bg_step                      ; d16-d18
    fmov d8, d16
    fmov d9, d18
    add x0, x19, #LVL_RNG
    bl _lr_double
    fmov d10, d0
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr d3, Lseed                   ; 0.05
    ldr d4, Lseed+8                 ; 0.02
    fmul d10, d10, d4
    fmadd d10, d3, d8, d10
    fmul d11, d0, d4
    fmadd d11, d3, d9, d11
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d5, #0.5
    ldr d6, Lseed+16                ; 0.65
    ldr d7, Lseed+24                ; 0.1
    fadd d0, d0, d5
    fmadd d0, d8, d6, d0
    fadd d1, d1, d7
    fadd d2, d2, d5
    fmadd d2, d9, d6, d2
    mov x0, x19
    mov x1, x20
    bl _ent_drop
    cbz x0, 9f
    ldr d3, Lseed
    stp d10, d3, [x0, #EN_VEL]
    str d11, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
9:  LEAVE
.p2align 3
Lseed: .double 0.05, 0.02, 0.65, 0.1

; ---------------------------------------------------------------- signs (g/interface/sign_edit.rs use_sign_applicator)
; what sg_click says
.set SGC_ACT, 0                     ; bits: a line acts
.set SGC_RUN, 1                     ; one of them runs a command
.set SGC_FIXED, 2                   ; a line is more than text
sp_sign:
    bl bg_be
    cbz x0, sp_none
    str x0, [sp, #SP_NV]
    bl bg_signfront
    eor w9, w0, #1
    str w9, [sp, #SP_CTX]           ; the back?
    ldr x0, [sp, #SP_NV]
    mov w1, w9
    bl _be_sign_style
    stp w0, w1, [sp, #SP_CTX+4]
    cbnz w2, sp_signopen
    bl sg_held
    cbnz w0, sp_signopen            ; no dye, ink or wax for it now
    ldr w9, [sp, #SP_ITEM]
    cbz w9, sp_signopen
    TBZ w27, #UCF_BUILD, sp_signopen
    ITEM w10, honeycomb
    cmp w9, w10
    b.ne 1f
    ldr x0, [sp, #SP_NV]
    mov w1, #1
    bl _be_sign_wax
    mov x0, x23
    mov w1, #3003
    mov w2, #0
    bl _bx_levent
    mov w25, #SX_wax
    b 5f
1:  ; colours and inks need text on that side
    mov w24, #0
2:  ldr x0, [sp, #SP_NV]
    ldr w1, [sp, #SP_CTX]
    mov w2, w24
    bl _be_sign_line
    ldrb w9, [x0]
    cbnz w9, 3f
    add w24, w24, #1
    cmp w24, #4
    b.lo 2b
    b sp_signopen
3:  mov w2, #-1
    mov w3, #1
    mov w25, #SX_glow
    ldr w9, [sp, #SP_CTX+8]         ; it glows
    ldr w10, [sp, #SP_ITEM]
    ITEM w11, glow_ink_sac
    cmp w10, w11
    b.ne 31f
    cbnz w9, sp_signopen
    b 4f
31: ITEM w11, ink_sac
    cmp w10, w11
    b.ne 32f
    cbz w9, sp_signopen
    mov w3, #0
    mov w25, #SX_ink
    b 4f
32: ADR x11, bg_dyes
    mov w2, #0
33: ldr w12, [x11, w2, uxtw #2]
    cmp w12, w10
    b.eq 34f
    add w2, w2, #1
    cmp w2, #16
    b.lo 33b
    b sp_signopen
34: ldr w9, [sp, #SP_CTX+4]
    cmp w9, w2
    b.eq sp_signopen
    mov w3, #-1
    mov w25, #SX_dye
4:  ldr x0, [sp, #SP_NV]
    ldr w1, [sp, #SP_CTX]
    bl _be_sign_paint
5:  UNP x23
    mov w0, w25
    bl bg_sndb
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 51f
    ldr x0, [sp, #SP_NV]            ; what is written there acts now too
    ldr w1, [sp, #SP_CTX]
    mov w2, #1
    bl sg_click
    GET x23
    mov w26, w0
51: GEV x23, block_change, w26
    mov w1, #1
    bl bg_eatup
    b sp_swing
; no item for it: a hanging sign goes below or beside another one (chains_hanging_sign), else SignBlock.useWithoutItem: what is
; written on the side one stands before acts, a waxed sign says no, any other opens the editor (use_sign_empty_hand)
sp_signopen:
    ldr x0, [sp, #SP_NV]
    ldr w1, [sp, #SP_CTX]
    mov w2, #0
    bl sg_click
    str w0, [sp, #SP_CTX+12]        ; SGC_
    bl sg_chains
    cbz w0, 1f
    ldr x0, [sp, #SP_NV]
    mov w1, #0
    bl _be_sign_style
    ldr w9, [sp, #SP_CTX+12]
    ubfx w9, w9, #SGC_RUN, #1
    tst w2, w9                      ; only a waxed sign with a command keeps the click
    b.eq sp_pass
1:  cbnz w22, sp_pass
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 2f                      ; else the server runs it
    ldr w9, [sp, #SP_CTX+12]
    tbz w9, #SGC_ACT, 2f
    ldr x0, [sp, #SP_NV]
    ldr w1, [sp, #SP_CTX]
    mov w2, #1
    bl sg_click
    GET x23                         ; a command may have changed the sign or taken it away
    mov w26, w0
    BNISA w26, Sign, sp_done
    bl bg_be
    cbz x0, sp_done
    str x0, [sp, #SP_NV]
2:  ldr x0, [sp, #SP_NV]
    mov w1, #0
    bl _be_sign_style
    cbz w2, 4f
    mov w0, #SX_waxedhang
    BISA w26, CeilingHangingSign, 3f
    BISA w26, WallHangingSign, 3f
    mov w0, #SX_waxed
3:  UNP x23
    bl bg_sndb
    b sp_done
4:  ldr w9, [sp, #SP_CTX+12]
    tbnz w9, #SGC_ACT, sp_done
    tbnz w9, #SGC_FIXED, sp_pass    ; the editor would lose what stands there (hasEditableText)
    TBZ w27, #UCF_BUILD, sp_pass
    bl sg_held
    cbnz w0, sp_pass
    GOT x9, _bg_by_hand
    mov w10, #1
    str w10, [x9]
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, sp_done                 ; the server says when
    UNP x23
    mov x0, x19
    ldr w4, [sp, #SP_CTX]
    bl bg_uisign
    b sp_done
; sg_held(x19 LVL*, x23 P) -> w0 1 while somebody else writes on that sign (serve.s; otherPlayerIsEditingSign)
sg_held:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    UNP x23
    mov x0, x19
    GCALL _srv_sign_held
    ldp x29, x30, [sp], #16
    ret
; sg_chains(x20 HT*, w26 state, bg_special's SP_ITEM in the hand) -> w0 1: a hanging sign in the hand, clicked on the free side of
; a hanging sign: below one that hangs from a ceiling, at the edges of one at a wall
sg_chains:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl bg_hand
    cbz w0, 8f
    bl _item_rec
    ldrh w9, [x0, #IT_BLOCK]
    cbz w9, 8f
    sub w9, w9, #1
    DEFB w10, w9
    BISA w10, CeilingHangingSign, 1f
    BNISA w10, WallHangingSign, 8f
1:  BNISA w26, CeilingHangingSign, 2f
    ldr w9, [x20, #HT_FACE]
    cmp w9, #DD
    cset w0, eq
    b 9f
2:  BNISA w26, WallHangingSign, 8f
    GP w26, facing
    ldr w9, [x20, #HT_FACE]
    eor w9, w9, w0
    cmp w9, #1                      ; the same axis: its written sides
    cset w0, hi
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret
; sg_click(BE*, w1 back, w2 1 = do it) -> w0 SGC_ bits: what a click on the lines of that side does (signs.rs click_action,
; plain_contents; sign_edit.rs execute_sign_click_commands). It reads the saved form, as a command may change the sign. x19 LVL*,
; x23 P
.set SG_NW, 0                       ; NW
.set SG_ROOT, 32                    ; NV
.set SG_SIDE, 80
.set SG_LINE, 128
.set SG_EV, 176
.set SG_V, 224
.set SG_IT, 272                     ; NI
.set SG_IT2, 304
.set SG_FRAME, 336
sg_click:
    ENTER SG_FRAME
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w24, #0
    mov w25, #0                     ; it may
    mov x0, sp
    bl _nbtw_init
    mov x0, x20
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #SG_ROOT
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 9f
    add x0, sp, #SG_V
    add x1, sp, #SG_ROOT
    CSTR x2, "allow_op_features"
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    b.ne 1f
    add x0, sp, #SG_V
    bl _nbtr_int
    cmp x0, #0
    cset w25, ne
1:  add x0, sp, #SG_SIDE
    add x1, sp, #SG_ROOT
    CSTR x2, "front_text"
    CSTR x9, "back_text"
    cmp w21, #0
    csel x2, x9, x2, ne
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #SG_V
    add x1, sp, #SG_SIDE
    CSTR x2, "messages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #SG_IT
    add x1, sp, #SG_V
    bl _nbtr_iter
2:  add x0, sp, #SG_IT
    add x1, sp, #SG_LINE
    bl _nbtr_next
    cbz w0, 8f
    bl 7f                           ; a list has the style of its first part
    cbz w0, 4f
    add x0, sp, #SG_EV
    add x1, sp, #SG_LINE
    CSTR x2, "click_event"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 4f
    add x0, sp, #SG_V
    add x1, sp, #SG_EV
    CSTR x2, "action"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4f
    add x0, sp, #SG_V
    CSTR x1, "run_command"
    bl _nbtr_is
    cbnz w0, 5f
    add x0, sp, #SG_V
    CSTR x1, "show_dialog"
    bl _nbtr_is
    cbnz w0, 6f
    add x0, sp, #SG_V
    CSTR x1, "custom"
    bl _nbtr_is
    cbz w0, 4f
    add x0, sp, #SG_V               ; nobody listens to these here, but the sign has answered
    add x1, sp, #SG_EV
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4f
    orr w24, w24, #1<<SGC_ACT
4:  ; plain: a string, {text}, or a list that begins with one
    ldr w0, [sp, #SG_LINE+NV_TYPE]
    cmp w0, #TAG_STRING
    b.eq 2b
    cmp w0, #TAG_LIST
    b.ne 41f
    bl 7f
    cbnz w0, 4b
    b 42f
41: cmp w0, #TAG_COMPOUND
    b.ne 42f
    add x0, sp, #SG_V
    add x1, sp, #SG_LINE
    CSTR x2, "text"
    bl _nbtr_get
    cbnz w0, 2b
42: orr w24, w24, #1<<SGC_FIXED
    b 2b
5:  add x0, sp, #SG_V
    add x1, sp, #SG_EV
    CSTR x2, "command"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4b
    orr w24, w24, #(1<<SGC_ACT | 1<<SGC_RUN)
    tst w22, w25
    b.eq 4b
    add x0, sp, #SG_V
    mov w1, #0
    bl sg_string
    cbz x0, 4b
    mov x26, x0
    mov x2, x0
    mov x0, x19
    mov x1, x23
    GCALL _cb_player
    mov x0, x26
    bl _free
    b 4b
6:  add x0, sp, #SG_V
    add x1, sp, #SG_EV
    CSTR x2, "dialog"
    bl _nbtr_get
    cbz w0, 4b
    orr w24, w24, #1<<SGC_ACT
    tst w22, w25
    b.eq 4b
    adrp x9, _srv_who@GOTPAGE       ; a guest is shown none, as with /dialog
    ldr x9, [x9, _srv_who@GOTPAGEOFF]
    ldr w9, [x9]
    cbnz w9, 4b
    cmp w0, #TAG_STRING
    b.ne 61f
    add x0, sp, #SG_V
    mov w1, #1
    bl sg_string
    cbz x0, 4b
    mov x26, x0
    add x1, sp, #SG_V
    GCALL _dlg_own
    mov w21, w0
    mov x0, x26
    bl _free
    cbz w21, 4b
61: add x0, sp, #SG_V
    GCALL _dlgui_show
    b 4b
; the line is a list: its first part instead -> w0 its type, 0 an empty one
7:  ldr w0, [sp, #SG_LINE+NV_TYPE]
    cmp w0, #TAG_LIST
    b.ne 71f
    str x30, [sp, #SG_IT2+NI_SIZE-8]
    add x0, sp, #SG_IT2
    add x1, sp, #SG_LINE
    bl _nbtr_iter
    add x0, sp, #SG_IT2
    add x1, sp, #SG_LINE
    bl _nbtr_next
    ldr x30, [sp, #SG_IT2+NI_SIZE-8]
71: ret
8:  tbz w24, #SGC_ACT, 9f
    cbz w22, 9f
    cbnz w25, 9f
    CSTR x0, "sign.click_actions_disabled"
    bl _lang_get
    CSTR x9, "sign.click_actions_disabled"
    cmp x0, #0
    csel x9, x0, x9, ne
    sub sp, sp, #272                ; in red
    str x9, [sp]
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "\302\247c%s"
    bl _snprintf
    add x0, sp, #16
    bl _bg_action
    add sp, sp, #272
9:  mov x0, sp
    bl _nbtw_free
    mov w0, w24
    LEAVE
; sg_string(const NV *string, w1 1 = a name: with its namespace) -> x0 the text in memory of its own for _free, or 0
sg_string:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr w0, [x19, #NV_COUNT]
    add x0, x0, #16
    bl _malloc
    mov x21, x0
    cbz x0, 9f
    mov x0, x19
    add x1, x21, #10
    ldr w2, [x19, #NV_COUNT]
    add x2, x2, #1
    bl _nbtr_str
    tbnz x0, #63, 8f
    cbz w20, 1f
    add x0, x21, #10
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    mov x0, x21
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcpy
    b 9f
1:  mov x0, x21
    add x1, x21, #10
    ldr w2, [x19, #NV_COUNT]
    add x2, x2, #1
    bl _memmove
    b 9f
8:  mov x0, x21
    bl _free
    mov x21, #0
9:  mov x0, x21
    LEAVE
; bg_signfront(w26 state, x23 P, x24 PL*) -> w0 1 when the player stands before its front (getSlotPlayerIsFacing)
bg_signfront:
    ENTER
    BISA w26, WallSign, 1f
    BISA w26, WallHangingSign, 1f
    GP w26, rotation
    ucvtf s0, w0
    LF s1, 0.39269908               ; a sixteenth of the circle
    fmul s0, s0, s1
    fmov s8, s0
    bl _sinf
    fneg s9, s0
    fmov s0, s8
    bl _cosf
    fcvt d8, s9
    fcvt d9, s0
    movi d10, #0
    b 2f
1:  GP w26, facing
    mov w22, w0
    bl bg_step
    fmov d8, d16
    fmov d9, d18
    movi d10, #0
    BNISA w26, WallSign, 2f
    ldr d10, Lboard                 ; its board hangs on the wall behind
2:  UNP x23
    scvtf d0, w1
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    fmsub d0, d8, d10, d0
    fmsub d2, d9, d10, d2
    ldr d3, [x24, #PL_POS]
    ldr d4, [x24, #PL_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d2
    fmul d3, d3, d8
    fmadd d3, d4, d9, d3
    fcmp d3, #0.0
    cset w0, ge
    LEAVE
.p2align 3
Lboard: .double 0.4375

; ---------------------------------------------------------------- comparators beside these blocks
; ANALOG: JukeboxSong.comparatorOutput, the last slot of a bookshelf, how full a pot is; else the hook that was there
bg_fanalog:
    ENTER 128                       ; SK, NV or JV at 32, length at 96
    ADR x28, _bx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w24, w4
    BISA w24, Jukebox, 1f
    BISA w24, CreakingHeart, 13f
    BISA w24, ChiseledBookShelf, 1f
    BISA w24, DecoratedPot, 1f
    BISA w24, Command, 11f
    BGA x9
    ldr x9, [x9, #BG_ANALOG]
    mov w0, #0
    cbz x9, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w24
    blr x9
9:  LEAVE
11: mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    GCALL _cb_signal
    LEAVE
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be
    cbz x0, 8f
    mov x23, x0
    BISA w24, Jukebox, 2f
    BISA w24, DecoratedPot, 3f
    add x0, sp, #32
    mov x1, x23
    CSTR x2, "last_interacted_slot"
    bl bg_rawget
    cbz w0, 8f
    add x0, sp, #32
    bl _nbtr_int
    add w0, w0, #1
    LEAVE
13: mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    GCALL _creak_signal
    LEAVE
2:  mov x0, sp
    mov x1, x23
    CSTR x2, "RecordItem"
    bl bg_rawitem
    cbz w0, 8f
    ldr w0, [sp, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    bl bg_song
    mov x25, x0
    mov x0, sp
    bl _item_clear
    cbz x25, 8f
    mov x0, x25
    add x1, sp, #96
    bl bg_songfile
    cbz x0, 8f
    ldr x1, [sp, #96]
    CSTR x2, "comparator_output"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 8f
    add x0, sp, #32
    bl bg_number
    fcvtzs w0, d0
    LEAVE
3:  mov x0, sp
    mov x1, x23
    CSTR x2, "item"
    bl bg_rawitem
    cbz w0, 8f
    mov x0, sp
    bl _item_max
    scvtf s1, w0
    ldr w9, [sp, #SK_COUNT]
    scvtf s0, w9
    fdiv s0, s0, s1
    fmov s1, #14.0
    fmul s0, s0, s1
    fcvtms w20, s0
    mov x0, sp
    bl _item_clear
    add w0, w20, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ items used on a block
; bg_itemon(x20 HT*, w23 item) -> w0 0 not one of these, 1 done, swing, 2 done without: ender eyes in portal frames
; (g/world/end.rs use_ender_eye) and the brush. An eye used elsewhere is thrown by itemuse.s.
bg_itemon:
    ENTER
    mov x0, x19
    mov x1, x20
    mov x2, x21
    ubfx w3, w27, #UCF_MASTER, #1
    ubfx w4, w27, #UCF_SNEAK, #1
    GCALL _bu_stick_use
    cbnz w0, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x24
    mov x4, x25
    ubfx w5, w27, #UCF_CREATIVE, #1
    GCALL _bu_lodestone
    cbz w0, 1f
9:  mov w0, #1
    LEAVE
1:
    ITEM w9, brush
    cmp w23, w9
    b.ne 1f
    BGA x9
    add w10, w22, #1
    str x10, [x9, #BG_BRUSH]
    str wzr, [x9, #BG_BRUSHN]
    ADR x9, _ent_g                  ; in use from now on: see bg_brush
    ldr x9, [x9, #G_PLAYER+8]
    mov w10, #BRUSH_TIME
    str w10, [x9, #VT_USETICKS]
    str w22, [x9, #VT_USEHAND]
8:  mov w0, #2
    LEAVE
1:  ITEM w9, ender_eye
    cmp w23, w9
    b.ne 7f
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    PK x23, w9, w10, w11
    GET x23
    mov w26, w0
    BNEB w26, end_portal_frame, 7f
    GP w26, eye
    cbnz w0, 8b
    SP w26, eye, #1
    mov w1, w26
    bl bg_put1
    ; the frame grew by three sixteenths: who stands on it goes up
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #1.0
    fadd d1, d1, d6                 ; its top
    LF s7, 0.3
    fcvt d7, s7
    ldp d3, d4, [x24, #PL_POS]
    ldr d5, [x24, #PL_POS+16]
    fsub d3, d3, d0                 ; -w < p - b < 1 + w
    fsub d5, d5, d2
    fadd d6, d6, d7
    fneg d7, d7
    fcmp d3, d7
    b.le 2f
    fcmp d5, d7
    b.le 2f
    fcmp d3, d6
    b.ge 2f
    fcmp d5, d6
    b.ge 2f
    fcmp d4, d1
    b.ge 2f
    fmov d3, #0.25
    fsub d3, d1, d3
    fcmp d4, d3
    b.lt 2f
    str d1, [x24, #PL_POS+8]
2:  mov w1, #1
    bl bg_eatup
    mov x0, x23
    mov w1, #1503
    mov w2, #0
    bl _bx_levent
    bl bg_ring
    cbz x0, 6f
    mov x23, x0                     ; the middle
    mov w20, #0
3:  mov w9, #3
    udiv w10, w20, w9
    msub w9, w10, w9, w20
    sub w9, w9, #1
    sub w10, w10, #1
    bl bg_beside
    mov x26, x0
    mov w1, #1
    bl _bx_destroy
    BGA x9
    ldr w1, [x9, #BG_PORTAL]
    mov x0, x26
    bl _bx_set3
    add w20, w20, #1
    cmp w20, #9
    b.lo 3b
    mov x0, x23
    mov w1, #1038
    mov w2, #0
    bl _bx_levent
6:  mov w0, #1
    LEAVE
7:  mov w0, #0
    LEAVE
; bg_beside(x23 P, w9 dx, w10 dz) -> x0 P. Leaf
bg_beside:
    ldr x0, [x28, #8*DE]
    ldr x1, [x28, #8*DS]
    sxtw x9, w9
    sxtw x10, w10
    madd x0, x0, x9, x23
    madd x0, x1, x10, x0
    ret
; bg_ring(x23 P of a frame) -> x0 the middle of the ring of twelve it completes, or 0
.section __TEXT,__const
Lring: ; dx, dz, the direction of a frame that faces the middle
    .byte -1,-2,DS, 0,-2,DS, 1,-2,DS, -1,2,DN, 0,2,DN, 1,2,DN
    .byte -2,-1,DE, -2,0,DE, -2,1,DE, 2,-1,DW, 2,0,DW, 2,1,DW
.text
.p2align 2
bg_ring:
    ENTER
    ADR x20, Lring
    mov w21, #0                     ; where in the ring this one is
1:  add w9, w21, w21, lsl #1
    add x11, x20, x9
    ldrsb w9, [x11]
    ldrsb w10, [x11, #1]
    neg w9, w9
    neg w10, w10
    mov x19, x23
    bl bg_beside
    mov x23, x0                     ; the middle then
    mov w24, #3                     ; bit 0 all face in, bit 1 all face out
    mov w22, #0
2:  add w9, w22, w22, lsl #1
    add x25, x20, x9
    ldrsb w9, [x25]
    ldrsb w10, [x25, #1]
    bl bg_beside
    bl _bx_get
    mov w26, w0
    BNEB w26, end_portal_frame, 3f
    GP w26, eye
    cbz w0, 3f
    GP w26, facing
    ldrb w9, [x25, #2]
    eor w10, w9, #1
    cmp w0, w9
    cset w9, eq
    cmp w0, w10
    cset w10, eq
    orr w9, w9, w10, lsl #1
    and w24, w24, w9
    cbz w24, 3f
    add w22, w22, #1
    cmp w22, #12
    b.lo 2b
    mov x0, x23
    LEAVE
3:  mov x23, x19
    add w21, w21, #1
    cmp w21, #12
    b.lo 1b
    mov x0, #0
    LEAVE

.include "leadweak.inc"
.include "advweak.inc"
