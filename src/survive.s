; Survival play of the local world: ties items, menus, recipes, block entities, loot, mining, drops, vitals and
; block behaviour to the player. main.s only passes on input, the player and the target. Main thread.
;
; Owned here: the inventory, the vitals, the open menu, the ender chest and the world's random sequences.
; Order of a break: docs/PARITY-loot.md section 1. Order of a use: vanilla's ServerPlayerGameMode.useItemOn.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "blk.inc"
.include "score.inc"
.include "advance.inc"
.include "sculkweak.inc"

; loot.s
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_RNG, 32
.set LC_RNGKIND, 40
.set LC_STATE, 44
.set LC_TOOL, 48
.set LC_LUCK, 56
.set LC_RADIUS, 60
.set LC_BIOME, 64
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_BECOMPS, 104
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set LE_TYPE, 0
.set LE_FLAGS, 4
.set LE_MAIN, 24
.set LE_SIZE, 48
.set LEF_LIVING, 1
.set SQ_SIZE, 32
; menu.s
.set MF_CHANGED, 1
.set MF_FURNACE, 2
.set MF_EQUIP, 4
; nbt.s
.set NV_SIZE, 48
.set TAG_LIST, 9

.set MAXDROP, 128
.set KIND_ENDER, 100            ; sv_kind of an ender chest, else MK_* + 1, 0 = opens nothing

.globl _sv_hand
.zerofill __DATA,__common,_sv_hand,176,4         ; HS of entmodel.s
.globl _sv_inv, _sv_vit, _sv_menu, _sv_open, _sv_dead, _sv_use_block_fn, _sv_use_item_fn, _sv_menu_fn
.zerofill __DATA,__common,_sv_inv,IV_SIZE,4
.zerofill __DATA,__common,_sv_vit,VT_SIZE,4
.zerofill __DATA,__common,_sv_menu,MN_SIZE,4
.zerofill __DATA,__common,_sv_open,4,2          ; 1 while a menu is open
.zerofill __DATA,__common,_sv_dead,4,2          ; 1 from death to _sv_respawn
; fn(LVL*, const HT*, w2 hand) -> 1 when it handled the click: doors, levers and so on; hoes, buckets and so on
.zerofill __DATA,__common,_sv_use_block_fn,8,3
.zerofill __DATA,__common,_sv_use_item_fn,8,3
; fn(MN* or 0, cstr translation key of the title or 0): a menu opened, or the open one closed
.zerofill __DATA,__common,_sv_menu_fn,8,3
; The world's game rules: i32 each, in the order of options.s
.globl _sv_rules
.zerofill __DATA,__common,_sv_rules,4*64,3
.zerofill __DATA,__bss,sv_title,8,3
.zerofill __DATA,__bss,sv_pl,8,3
.zerofill __DATA,__bss,sv_lvl,8,3
.globl sv_be                                    ; serve.s asks who else looks into one that goes
.zerofill __DATA,__bss,sv_be,16,3               ; the block entities behind the open menu
.zerofill __DATA,__bss,sv_seqs,SQ_SIZE,3
.zerofill __DATA,__bss,sv_ender,27*SK_SIZE,3
.zerofill __DATA,__bss,sv_lbook,SK_SIZE,3        ; the book of the open lectern
.zerofill __DATA,__bss,sv_list,MAXDROP*SK_SIZE,3
.zerofill __DATA,__bss,sv_nlist,4,2
.zerofill __DATA,__bss,sv_nextid,4,2
.zerofill __DATA,__bss,sv_kind,65536,3          ; by block id
.zerofill __DATA,__bss,sv_menupos,16,3          ; i32[3] of the block the menu belongs to, u32 block id + 1 or 0
.zerofill __DATA,__bss,sv_vehicle,4,2           ; entity id of the vehicle the menu belongs to, or 0
.zerofill __DATA,__bss,sv_water,4,2
.zerofill __DATA,__bss,sv_player,4,2
.zerofill __DATA,__bss,sv_itemtype,4,2
.zerofill __DATA,__bss,sv_hopper,4,2            ; block id
.zerofill __DATA,__bss,sv_snd,64,2              ; i32 sound ids by S_*
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _sv_seat
_sv_seat:
    .quad _sv_inv, IV_SIZE
    .quad _sv_vit, VT_SIZE
    .quad _sv_menu, MN_SIZE
    .quad _sv_hand, 176
    .quad _sv_open, 4
    .quad _sv_dead, 4
    .quad sv_be, 16
    .quad sv_menupos, 16
    .quad sv_vehicle, 4
    .quad sv_title, 8
    .quad sv_nextid, 4
    .quad sv_ender, 27*SK_SIZE
    .quad sv_lbook, SK_SIZE
    .quad 0
.text
.set S_CHESTO, 0
.set S_CHESTC, 4
.set S_ENDERO, 8
.set S_ENDERC, 12
.set S_BARRELO, 16
.set S_BARRELC, 20
.set S_SHULKO, 24
.set S_SHULKC, 28
.set S_BREAK, 32
.set S_EQUIP, 36
.set S_CLICK, 40

.section __TEXT,__const
; block entity type or block -> MK_* + 1
sv_betypes:
.macro KD kind, name
    .byte \kind
    .asciz "minecraft:\name"
.endm
    KD MK_FURNACE+1, furnace
    KD MK_BLAST+1, blast_furnace
    KD MK_SMOKER+1, smoker
    KD MK_CHEST+1, chest
    KD MK_CHEST+1, trapped_chest
    KD MK_CHEST+1, barrel
    KD KIND_ENDER, ender_chest
    KD MK_DISPENSER+1, dispenser
    KD MK_DISPENSER+1, dropper
    KD MK_HOPPER+1, hopper
    KD MK_CRAFTER+1, crafter
    KD MK_LECTERN+1, lectern
    KD MK_SHULKER+1, shulker_box
    .byte 0
sv_sounds:
    .asciz "minecraft:block.chest.open"
    .asciz "minecraft:block.chest.close"
    .asciz "minecraft:block.ender_chest.open"
    .asciz "minecraft:block.ender_chest.close"
    .asciz "minecraft:block.barrel.open"
    .asciz "minecraft:block.barrel.close"
    .asciz "minecraft:block.shulker_box.open"
    .asciz "minecraft:block.shulker_box.close"
    .asciz "minecraft:entity.item.break"
    .asciz "minecraft:item.armor.equip_generic"
    .asciz "minecraft:ui.button.click"
    .byte 0
.text
.p2align 2

; x\r = *symbol, w\r = *symbol
.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm
; x\r = the selected hotbar stack
.macro HELD r
    ADR x\r, _sv_inv
    ldr w16, [x\r, #IV_SELECTED]
    ubfiz x16, x16, #5, #32
    add x\r, x\r, x16
.endm

; Lsync: the hotbar slot the player chose
Lsync:
    LDX 9, sv_pl
    cbz x9, 1f
    ldr w9, [x9, #PL_SLOT]
    ADR x10, _sv_inv
    str w9, [x10, #IV_SELECTED]
1:  ret

; Lcreative -> w0 1 for a creative player. Clobbers x0 only.
Lcreative:
    LDX 0, sv_pl
    ldr w0, [x0, #PL_MODE]
    cmp w0, #GM_CREATIVE
    cset w0, eq
    ret

; ---------------------------------------------------------------- start

; _sv_init() -> 0, or -1 when the pack does not have what is needed. After _pack_open, _jm_init and _blocks_init,
; before the first chunk is loaded.
FN _sv_init
    ENTER 32
    bl _recipe_init
    bl _be_init
    bl _ent_init
    cbz w0, Lbad
    bl _itement_init
    cbz w0, Lbad
    bl _loot_init
    cbnz w0, Lbad
    bl _mine_init
    cbnz w0, Lbad
    bl _blk_init
    cbnz w0, Lbad
    ADR x0, _sv_vit
    bl _vit_init
    ADR x0, _sv_hand
    mov x1, #0
    mov x2, #0
    bl _hand_init

    ; what a click on each block opens
    mov w0, #SEC_BLOCKS
    add x1, sp, #0
    bl _pack_sec
    cbz x0, Lbad
    mov x19, x0
    ldr x20, [sp]
    mov w9, #BK_SIZE
    udiv x20, x20, x9               ; blocks
    ADR x21, sv_kind
    ADR x22, sv_betypes
1:  ldrb w23, [x22], #1
    cbz w23, 4f
    CSTR x0, "minecraft:block_entity_type"
    mov x1, x22
    bl _reg_find
    mov w24, w0
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    tbnz w24, #31, 1b
    add w24, w24, #1                ; BK_BETYPE has one more
    mov x9, #0
    mov x10, x19
2:  ldrh w11, [x10, #BK_BETYPE]
    cmp w11, w24
    b.ne 3f
    strb w23, [x21, x9]
3:  add x10, x10, #BK_SIZE
    add x9, x9, #1
    cmp x9, x20
    b.lo 2b
    b 1b
4:  CSTR x0, "minecraft:crafting_table"
    bl _blk_find
    tbnz w0, #31, Lbad
    mov w9, #MK_CRAFTING+1
    strb w9, [x21, w0, uxtw]
    ADR x0, _sv_vit                 ; the workstations: work.s
    mov x1, x21
    bl _work_init
    cbnz w0, Lbad
    bl _maps_init
    bl _mf_init
    CSTR x0, "minecraft:hopper"
    bl _blk_find
    ADR x9, sv_hopper
    str w0, [x9]
    CSTR x0, "minecraft:water"
    bl _st_find
    ADR x9, sv_water
    str w0, [x9]
    CSTR x0, "minecraft:player"
    bl _ent_find
    ADR x9, sv_player
    str w0, [x9]
    CSTR x0, "minecraft:item"
    bl _ent_find
    ADR x9, sv_itemtype
    str w0, [x9]
    ADR x22, sv_sounds
    ADR x23, sv_snd
5:  ldrb w9, [x22]
    cbz w9, 6f
    mov x0, x22
    bl _snd_find
    str w0, [x23], #4
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    b 5b

6:  ; hooks
    ADR x20, _lvl_hooks
.macro HK n, f
    ADR x9, \f
    str x9, [x20, #8*(\n)]
.endm
    HK 0, _blk_set
    HK 1, _blk_tick
    HK 2, _blk_fluid
    HK 3, _blk_random
    HK 4, Lblk_event
    HK 5, _be_create
    HK 6, Lbe_gone
    ADR x20, _blk_fx
.macro FX f, h
    ADR x9, \h
    str x9, [x20, #8*FX_\f]
.endm
    FX DROP, Lfx_drop
    FX FALL, _fall_spawn
    FX POP, _item_pop
    FX UNOBSTRUCTED, Lfx_unobstructed
    FX ANALOG, Lfx_analog
    FX SPILL, Lfx_spill
    FX VIEWED, Lfx_viewed
    ADR x20, _save_hooks
    HK 0, _be_write
    HK 1, _be_read
    HK 2, _lvl_be_add
    HK 3, _lvl_ticks
    HK 4, _lvl_schedule_any
    HK 5, _sv_nbt_write
    HK 6, _sv_nbt_read
    ADR x9, _be_unpack_fn
    ADR x10, Lunpack
    str x10, [x9]
    ADR x9, _be_changed_fn
    ADR x10, Lbe_mark
    str x10, [x9]
    ADR x0, sv_seqs
    bl _bg_init
    ADR x9, _bg_boxes               ; Lroll asks _bg_kept, so a shulker box may keep its items
    mov w10, #1
    str w10, [x9]
    cbnz w0, Lbad
    ADR x9, _sv_use_block_fn
    ADR x10, _bg_use_block
    str x10, [x9]
    ADR x9, _sv_use_item_fn
    ADR x10, _bg_use_item
    str x10, [x9]
    mov w0, #0
    LEAVE
Lbad:
    mov w0, #-1
    LEAVE

; Lblk_event(LVL*, x, y, z, block, a, b): the level's own part, then lids and bells
Lblk_event:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    stp w5, w6, [sp, #32]
    str x0, [sp, #48]
    bl _blk_event
    str w0, [sp, #40]
    cbz w0, 1f
    ldr x0, [sp, #48]
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    ldr w5, [sp, #32]
    bl _rdr_block_event             ; a bell
1:
    add x0, sp, #16
    ldp w1, w2, [sp, #28]
    ldr w3, [sp, #36]
    bl _entm_block_event
    ldr w0, [sp, #40]
    ldp x29, x30, [sp], #64
    ret

; Lviewers(w0 0 or 1): so many players look into the open container. Both halves of a double chest hear of it.
Lviewers:
    LDW 9, sv_quiet
    cbz w9, 1f
    ret
1:  ENTER
    mov w19, w0
    ADR x9, sv_menupos
    ldp w1, w2, [x9]
    ldp w3, w10, [x9, #8]
    cbz w10, 9f
    ADR x20, sv_be
    ldp x20, x21, [x20]
    cbz x20, 3f
1:  ldr w0, [x20, #BE_STATE]
    bl _st_rec
    ldrh w4, [x0, #ST_BLOCK]
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    bl 4f
    mov x20, x21
    mov x21, #0
    cbnz x20, 1b
    b 9f
3:  sub w4, w10, #1
    bl 4f
9:  LEAVE
4:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    LDX 0, sv_lvl
    mov w5, #1
    mov w6, w19
    bl _lvl_block_event
    ldp w0, w1, [sp, #16]
    ldr w2, [sp, #24]
    mov w3, w19
    ldp x29, x30, [sp], #48
    b _bg_viewers                   ; trapped chests, barrels

; _sv_seed(i64): the world's seed, once it is known
FN _sv_seed
    LDX 9, sv_lvl
    str x0, [x9, #LVL_SEED]
    mov x1, x0
    ADR x0, sv_seqs
    b _loot_seq_init

; _sv_world_load(): rules, clock, weather, difficulty and loot sequences of the save. After _sv_seed.
FN _sv_world_load
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _sv_rules
    ADR x1, sv_seqs
    bl _ws_load
    LDX 0, sv_lvl
    ldp x29, x30, [sp], #16
    b _ws_to_level

; _sv_world_save() -> 0, or -1 when a file could not be written. Before _save_level.
FN _sv_world_save
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _maps_save
    str w0, [sp, #-16]!
    LDX 0, sv_lvl
    bl _ws_from_level
    ADR x0, _sv_rules
    ADR x1, sv_seqs
    bl _ws_save
    ldr w9, [sp], #16
    cmp w0, #0
    csel w0, w0, w9, ne
    ldp x29, x30, [sp], #16
    ret

; Luse_slow() -> w0 0 with no item in use, else bit 0, and bit 1 when it rules out starting a sprint; s0 the share of the
; speed it leaves. _player_use_fn. Horizon's item_data.rs use_slowdown: the stack's own use_effects, else a spear's
; (1.0, may sprint), else 0.2 and no sprint.
; Bit 2: no sprint is possible at all, blind or with 6 food or less (sprint.rs possible; may_fly does not go hungry).
Luse_slow:
    ENTER 2*NV_SIZE
    mov w21, #0
    ADR x9, sv_pl
    ldr x9, [x9]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 41f
    cmp w9, #3                      ; spectator
    b.eq 41f
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_FOOD]
    cmp w9, #6
    b.le 42f
41: CSTR x0, "minecraft:blindness"
    bl _eff_find
    mov w1, w0
    ADR x0, _sv_vit
    bl _vit_effect
    tbnz w0, #31, 43f
42: mov w21, #4
43: ADR x9, _sv_vit
    ldr w10, [x9, #VT_USETICKS]
    mov w0, #0
    cbz w10, 9f
    MOV32 w19, 0x3e4ccccd           ; 0.2
    mov w20, #3
    ldr w9, [x9, #VT_USEHAND]
    ADR x0, _sv_inv
    ldr w10, [x0, #IV_SELECTED]
    mov w11, #40
    cmp w9, #0
    csel w9, w10, w11, eq
    add x0, x0, w9, uxtw #4         ; 32 bytes each
    add x0, x0, w9, uxtw #4
    mov x22, x0
    bl _spear_of
    cbz x0, 44f
    MOV32 w19, 0x3f800000           ; 1.0
    mov w20, #1
44: mov x0, x22
    CSTR x1, "minecraft:use_effects"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10                     ; TAG_COMPOUND
    b.ne 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "speed_multiplier"
    bl _nbtr_get
    sub w0, w0, #1                  ; a byte to a double
    cmp w0, #6
    b.hs 1f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    fcvt s0, d0
    fmov w19, s0
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "can_sprint"
    bl _nbtr_get
    sub w0, w0, #1
    cmp w0, #6
    b.hs 8f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    fcmp d0, #0.0
    mov w9, #1
    mov w10, #3
    csel w20, w10, w9, eq
8:  mov w0, w20
    fmov s0, w19
9:  orr w0, w0, w21
    LEAVE

; _sv_enter(PL*, LVL*): a world is entered. The inventory and vitals start new; _sv_nbt_read fills them from a
; save. _sv_seed follows.
FN _sv_enter
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, sv_pl
    str x0, [x9]
    ADR x9, sv_lvl
    str x1, [x9]
    bl _adv_close                   ; the marks in the player's data are read before _adv_open
    ADR x9, _sv_inv                 ; leather boots walk on powder snow
    ADR x10, _player_inv
    str x9, [x10]
    ADR x9, Luse_slow
    ADR x10, _player_use_fn
    str x9, [x10]
    mov x0, x20
    mov x1, x19
    bl _glide_enter
    bl _land_shoulder_clear
    ; the level's random is not the world's seed: vanilla makes a new one each time
    add x0, x20, #LVL_RNG
    sub sp, sp, #16
    mov x0, sp
    mov x1, #8
    bl _arc4random_buf
    ldr x22, [sp]
    add sp, sp, #16
    add x0, x20, #LVL_RNG
    mov x1, x22
    bl _lr_seed
    eor x0, x22, #0x5555555555555555
    bl _vit_seed
    ADR x0, sv_seqs
    bl _loot_seq_free
    ADR x0, _sv_inv
    bl _inv_clear
    bl Lender_clear
    ADR x0, _sv_vit
    bl _vit_init
    bl _book_reset
    mov x0, x19
    mov x1, x20
    ADR x2, _sv_inv
    bl _vit_bind
    mov x0, x19
    bl _work_enter
    mov x0, x19
    mov x1, x20
    ADR x2, _sv_inv
    bl _maps_enter
    bl _mf_enter
    mov x0, x19
    ADR x1, _sv_vit
    ADR x2, _sv_inv
    mov x3, x20
    bl _ent_set_player
    ADR x9, _sv_dead
    str wzr, [x9]
    ADR x0, _sv_rules
    bl _rules_init
    bl Lsync
    mov x0, x19
    mov x1, x20
    bl _al_enter
    mov x0, x19
    mov x1, x20
    ADR x2, _sv_vit
    ADR x3, _sv_inv
    bl _iu_enter
    mov x0, x19
    bl _gm_enter
    LEAVE

Lender_clear:
    ENTER
    ADR x19, sv_ender
    mov w20, #27
1:  mov x0, x19
    bl _item_clear
    add x19, x19, #SK_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; _sv_leave(): the world is closed, after its last save
FN _sv_leave
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _sv_close
    bl _veh_reset
    ADR x0, _sv_hand
    bl _hand_clear
    bl _entm_be_clear
    bl _se_stop_all
    bl _boss_leave
    bl _maps_leave
    bl _rdr_leave
    LDX 0, sv_lvl
    bl _ew_close                    ; before the entities go: it forgets which chunks have theirs
    LDX 0, sv_lvl
    bl _ent_clear
    mov x0, #0
    mov x1, #0
    mov x2, #0
    mov x3, #0
    bl _ent_set_player
    mov x0, #0
    bl _gm_enter
    ADR x9, sv_pl
    str xzr, [x9]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- saving

; _sv_nbt_write(NW*): into the open player compound
FN _sv_nbt_write
    ENTER
    mov x19, x0
    ADR x1, _sv_inv
    bl _inv_nbt_write
    mov x0, x19
    ADR x1, _sv_vit
    bl _vit_nbt_write
    mov x0, x19
    bl _sculk_player_write
    mov x0, x19
    CSTR x1, "EnderItems"
    ADR x2, sv_ender
    mov w3, #27
    bl _items_nbt_write
    mov x0, x19
    bl _gm_nbt_write
    mov x0, x19
    bl _book_nbt_write
    mov x0, x19
    bl _adv_nbt_write
    mov x0, x19
    bl _ew_nbt_write
    mov x0, x19
    bl _veh_nbt_write
    mov x0, x19
    bl _land_player_write
    mov x0, x19
    bl _rdr_nbt_write
    LEAVE

; _sv_nbt_read(const NV *player compound, const PL*). After _sv_enter. A world from before there were items has no
; Inventory: the hotbar of blocks in that PL becomes one full stack each.
FN _sv_nbt_read
    ENTER NV_SIZE+16
    mov x19, x0
    mov x20, x1
    ADR x0, _sv_vit
    mov x1, x19
    bl _vit_nbt_read
    mov x0, x19
    bl _sculk_player_read
    mov x0, x19
    bl _gm_nbt_read
    mov x0, x19
    bl _ew_nbt_read
    mov x0, x19
    bl _book_nbt_read
    mov x0, x19
    bl _adv_nbt_read
    mov x0, x19
    bl _veh_nbt_read
    mov x0, x19
    bl _land_player_read
    mov x0, x19
    bl _rdr_nbt_read
    mov x0, sp
    mov x1, x19
    CSTR x2, "EnderItems"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 1f
    ADR x0, sv_ender
    mov w1, #27
    mov x2, sp
    bl _items_nbt_read
1:  mov x0, sp
    mov x1, x19
    CSTR x2, "Inventory"
    bl _nbtr_get
    cbz w0, 2f
    ADR x0, _sv_inv
    mov x1, x19
    bl _inv_nbt_read
    b 9f
2:  add x20, x20, #PL_HOTBAR
    ADR x21, _sv_inv
    mov w22, #9
3:  ldrh w0, [x20], #2
    cbz w0, 4f
    bl _st_rec
    ldrh w1, [x0, #ST_ITEM]
    cbz w1, 4f
    mov x0, x21
    mov w2, #64
    bl _item_set
4:  add x21, x21, #SK_SIZE
    subs w22, w22, #1
    b.ne 3b
9:  bl Lsync
    LEAVE

; ---------------------------------------------------------------- drops

; Lemit(ctx, const SK*): keeps a copy in sv_list. What does not fit into the list is lost (no table gives as much).
Lemit:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, sv_nlist
    ldr w10, [x9]
    cmp w10, #MAXDROP
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x0, sv_list
    ubfiz x10, x10, #5, #32
    add x0, x0, x10
    bl _item_copy
1:  ldp x29, x30, [sp], #16
    ret

; Lroll(w0 x, w1 y, w2 z, w3 state, x4 tool or 0, w5 1 = a player breaks it, 2 = a blast of radius s0): rolls the block's table, then
; spawns what came out
Lroll:
    ENTER LC_SIZE+LE_SIZE
    fmov s8, s0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    mov w24, w5
    LDX 25, sv_lvl
    mov x0, sp
    bl _loot_ctx_init
    str x25, [sp, #LC_LEVEL]
    str w22, [sp, #LC_STATE]
    str x23, [sp, #LC_TOOL]
    tbz w24, #1, 3f
    str s8, [sp, #LC_RADIUS]        ; an explosion
    mov w24, #0
3:  scvtf d0, w19
    scvtf d1, w20
    scvtf d2, w21
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    ADR x9, sv_seqs
    str x9, [sp, #LC_SEQS]
    mov x0, x25                     ; patterns, names, what a shulker box holds
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _bg_kept
    str x0, [sp, #LC_BECOMPS]
    cbz w24, 1f
    add x26, sp, #LC_SIZE
    stp xzr, xzr, [x26]
    stp xzr, xzr, [x26, #16]
    stp xzr, xzr, [x26, #32]
    LDW 9, sv_player
    mov w10, #LEF_LIVING
    stp w9, w10, [x26, #LE_TYPE]
    str x23, [x26, #LE_MAIN]
    str x26, [sp, #LC_THIS]
    ADR x0, _sv_vit
    mov w1, #6                      ; luck
    bl _vit_attr
    fcvt s0, d0
    str s0, [sp, #LC_LUCK]
1:  ADR x9, sv_nlist
    str wzr, [x9]
    mov x0, sp
    ADR x1, Lemit
    mov x2, #0
    bl _loot_block
    ADR x26, sv_list
    LDW 27, sv_nlist
2:  cbz w27, 9f
    mov x0, x25
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov x4, x26
    mov w5, #-1
    bl _item_pop_stack
    mov x0, x26
    bl _item_clear
    add x26, x26, #SK_SIZE
    sub w27, w27, #1
    b 2b
9:  LEAVE

; Lfx_drop(LVL*, x, y, z, w4 state): Block.dropResources without a tool
Lfx_drop:
    mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    mov x4, #0
    mov w5, #0
    b Lroll

; _sv_emit(ctx, w1 x, w2 y, w3 z, w4 state, s0 decay radius or 0): a blast breaks a block
FN _sv_emit
    mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    mov x4, #0
    mov w5, #2
    b Lroll

; _sv_loot_player(LE*): the player as the loot tables see them: type and what is in the hand. Leaf.
FN _sv_loot_player
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    stp xzr, xzr, [x0, #32]
    LDW 9, sv_player
    mov w10, #LEF_LIVING
    stp w9, w10, [x0, #LE_TYPE]
    HELD 9
    str x9, [x0, #LE_MAIN]
    ret

; _sv_roll_entity(LC*, const EN *dead): rolls the table of its type with the world's sequences and the player's
; luck; the stacks fall where it died
FN _sv_roll_entity
    ENTER 16
    mov x19, x0
    mov x20, x1
    ADR x9, sv_seqs
    str x9, [x19, #LC_SEQS]
    ldr w9, [x19, #LC_FLAGS]
    tbz w9, #1, 1f                  ; LCF_PLAYER
    ADR x0, _sv_vit
    mov w1, #6                      ; luck
    bl _vit_attr
    fcvt s0, d0
    str s0, [x19, #LC_LUCK]
1:  mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    ldr w9, [x20, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x0, w9, w10, x0
    ldrh w21, [x0, #ET_LOOT]
    cbz w21, 9f
    ADR x9, sv_nlist
    str wzr, [x9]
    mov x0, x19
    sub w1, w21, #1
    ADR x2, Lemit
    mov x3, #0
    bl _loot_run
    ADR x22, sv_list
    LDW 23, sv_nlist
2:  cbz w23, 9f
    LDX 0, sv_lvl
    mov x1, x22
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    bl _ent_drop
    mov x0, x22
    bl _item_clear
    add x22, x22, #SK_SIZE
    sub w23, w23, #1
    b 2b
9:  LEAVE

; Lthrow(const SK*, ctx): the player throws a stack
Lthrow:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _stat_dropped
    ldr x0, [sp, #16]
    bl Lspill
    cbz x0, 1f
    GOT x9, _passive_player_uuid        ; Player.drop(stack, true) names the thrower: item_entities.rs throw_from_eyes
    ldr q0, [x9]
    str q0, [x0, #EN_EXTRA]             ; IE_THROWER of itement.s
    ldr w9, [x0, #EN_DATA0+4]           ; IE_BITS
    orr w9, w9, #1
    str w9, [x0, #EN_DATA0+4]
1:  ldp x29, x30, [sp], #32
    ret
; _sv_toss(const SK*): Player.drop as an item in use does it: the main hand swings
FN _sv_toss
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, #0
    bl _sv_swing
    ldr x0, [sp, #16]
    mov x1, #0
    bl Lthrow
    ldp x29, x30, [sp], #32
    ret
; Lspill(const SK*, ctx): the same for what a closing menu gives back: no statistic
Lspill:
    mov x1, x0
    LDX 0, sv_lvl
    LDX 2, sv_pl
    mov w3, #0
    b _item_throw

; Lcenter(w1 x, w2 y, w3 z) -> d0-d2 the middle of the block. Leaf.
Lcenter:
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ret

; Lorbs(w0 points, d0-d2)
Lorbs:
    cmp w0, #0
    b.le 1f
    mov w1, w0
    LDX 0, sv_lvl
    b _xp_spawn
1:  ret

; Lsnd(w0 S_*, w1 x, w2 y, w3 z, s0 volume): in the middle of a block, pitch 0.9 to 1.0
Lsnd:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ADR x9, sv_snd
    ldr w9, [x9, w0, uxtw]
    tbnz w9, #31, 1f
    str w9, [sp, #16]
    stp w1, w2, [sp, #20]
    stp w3, wzr, [sp, #28]
    str s0, [sp, #36]
    LDX 0, sv_lvl
    add x0, x0, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s1, w9
    MOV32 w9, 0x3f666666            ; 0.9
    fmov s2, w9
    fmadd s4, s0, s1, s2
    ldp w1, w2, [sp, #20]
    ldr w3, [sp, #28]
    bl Lcenter
    ldr s3, [sp, #36]
    LDX 0, sv_lvl
    ldr w1, [sp, #16]
    bl _lvl_sound
1:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- block entities

; Lbe_mark(BE*): its chunk has to be saved, and comparators read it again (BlockEntity.setChanged)
Lbe_mark:
    cbz x0, 1f
    ldr x9, [x0, #BE_LEVEL]
    cbz x9, 1f                      ; a cart's
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lvl_be_changed
    ldr x9, [sp, #16]
    ldr x0, [x9, #BE_LEVEL]
    ldp w1, w2, [x9, #BE_POS]
    ldr w3, [x9, #BE_POS+8]
    ldp x29, x30, [sp], #32
    b _blk_contents
1:  ret

; Lmenu_has(x0 BE*) -> x0 BE*, flags eq when the open menu shows it. Leaf.
.macro MENUHAS be, no
    LDW 9, _sv_open
    cbz w9, \no
    ADR x9, sv_be
    ldp x9, x10, [x9]
    cmp \be, x9
    ccmp \be, x10, #4, ne
    b.ne \no
.endm

; Lbe_gone(BE*): slot 6. Its block went or its chunk is unloaded; level.s frees the record.
Lbe_gone:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    MENUHAS x0, 1f
    bl _sv_close
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _be_reset

; Lfx_spill(LVL*, x, y, z, w4 old state, w5 1 = drop what it holds) -> 0
; A shulker box loses its contents to the ground here: its item cannot hold them yet.
Lfx_spill:
    ENTER 128
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w5
    bl _lvl_be
    mov x19, x0
    cbz x0, 9f
    MENUHAS x19, 1f
    bl _sv_close
1:  cbz w23, 9f
    mov x0, x19
    LDX 1, sv_lvl
    add x1, x1, #LVL_RNG
    mov x2, sp
    mov w3, #32
    bl _be_furnace_xp
    mov w24, w1
    cmp w24, #32
    mov w9, #32
    csel w24, w24, w9, lo
    mov x25, sp
2:  cbz w24, 3f
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl Lcenter
    ldr w0, [x25], #4
    bl Lorbs
    sub w24, w24, #1
    b 2b
3:  mov x0, x19
    bl _be_spill
9:  mov w0, #0
    LEAVE

; Lfx_analog(LVL*, x, y, z, w4 state) -> comparator reading of a container
Lfx_analog:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_be
    cbz x0, 1f
    bl _be_signal
1:  ldp x29, x30, [sp], #16
    ret

; Lfx_viewed(LVL*, x, y, z) -> 1 while the player looks into the container there
Lfx_viewed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_be
    cbz x0, 1f
    MENUHAS x0, 2f
    mov w0, #1
    b 1f
2:  mov w0, #0
1:  ldp x29, x30, [sp], #16
    ret

; Lunpack(BE*): a chest from the world generator is opened, broken or emptied for the first time
Lunpack:
    ENTER 288
    mov x19, x0
    str xzr, [sp]                   ; i64 seed, f64[3] at 16, name at 48
    mov x1, sp
    add x2, sp, #48
    mov x3, #240
    bl _be_loot
    cbz w0, 9f
    mov x0, x19
    bl _be_loot_clear
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    bl Lcenter
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    add x0, sp, #48
    ldr x1, [sp]
    add x2, sp, #16
    add x3, x19, #BE_ITEMS
    ldr w4, [x19, #BE_NITEMS]
    mov w5, #1
    bl _sv_roll_loot
    cbz w0, 9f
    mov x0, x19
    bl Lbe_mark
9:  LEAVE

; _sv_roll_loot(cstr table, x1 seed or 0, const double at[3], SK*, w4 n, w5 1 = the player opens it) -> w0 1, 0 = there is
; no such table. What the world generator put into a container (RandomizableContainer.unpackLootTable)
FN _sv_roll_loot
    ENTER LC_SIZE+LE_SIZE+48
    mov x24, x1
    mov x25, x2
    mov x26, x3
    mov w27, w4
    mov w28, w5
    mov x20, sp                     ; LC
    add x21, sp, #LC_SIZE           ; LE
    add x22, x21, #LE_SIZE          ; LR 32
    bl _loot_find
    mov w23, w0
    tbnz w23, #31, 8f
    mov x0, x20
    bl _loot_ctx_init
    LDX 9, sv_lvl
    str x9, [x20, #LC_LEVEL]
    ldp d0, d1, [x25]
    ldr d2, [x25, #16]
    stp d0, d1, [x20, #LC_POS]
    str d2, [x20, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [x20, #LC_FLAGS]
    ADR x9, sv_seqs
    str x9, [x20, #LC_SEQS]
    cbz w28, 2f                     ; nobody opened it: no entity and no luck
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    stp xzr, xzr, [x21, #32]
    LDW 9, sv_player
    mov w10, #LEF_LIVING
    stp w9, w10, [x21, #LE_TYPE]
    str x21, [x20, #LC_THIS]
    ADR x0, _sv_vit
    mov w1, #6
    bl _vit_attr
    fcvt s0, d0
    str s0, [x20, #LC_LUCK]
2:  cbz x24, 1f
    mov x1, x24
    mov x0, x22
    str x0, [x20, #LC_RNG]
    str wzr, [x20, #LC_RNGKIND]
    bl _lr_seed
1:  mov x0, x20
    mov w1, w23
    mov x2, x26
    mov w3, w27
    bl _loot_fill
    cbz w28, 90f
    mov w0, w23
    bl _adv_loot
90:
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lfx_unobstructed(LVL*, x, y, z, w4 state) -> 1 when neither the player nor a living entity is in its way
; (EntityGetter.isUnobstructed). An overlap below 1e-7 does not count.
Lfx_unobstructed:
    ENTER 48+16*8
    mov x19, x0
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    mov w0, w4
    bl _st_rec
    ldrh w20, [x0, #ST_COLL]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    cbz x0, Lfree
    add x0, x0, w20, uxtw #3
    ldp w21, w22, [x0]              ; first box, count
    cbz w22, Lfree
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    cbz x0, Lfree
    mov w9, #48
    umaddl x23, w21, w9, x0
    MOV64 x9, 0x3e7ad7f29abcaf48    ; 1e-7
    fmov d11, x9
1:  ldp d0, d1, [x23]
    ldp d2, d3, [x23, #16]
    ldp d4, d5, [x23, #32]
    fadd d0, d0, d8
    fadd d3, d3, d8
    fadd d1, d1, d9
    fadd d4, d4, d9
    fadd d2, d2, d10
    fadd d5, d5, d10
    ; the box a little smaller
    fadd d0, d0, d11
    fadd d1, d1, d11
    fadd d2, d2, d11
    fsub d3, d3, d11
    fsub d4, d4, d11
    fsub d5, d5, d11
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    LDX 9, sv_pl
    cbz x9, 2f
    LDW 10, _sv_dead
    cbnz w10, 2f
    ldr w10, [x9, #PL_MODE]
    cmp w10, #GM_SPECTATOR          ; in nobody's way
    b.eq 2f
    ldp d16, d17, [x9, #PL_POS]
    ldr d18, [x9, #PL_POS+16]
    MOV64 x10, 0x3fd3333340000000   ; 0.3f
    fmov d19, x10
    ldr w10, [x9, #PL_FLAGS]
    MOV64 x11, 0x3ffccccccccccccd   ; 1.8
    MOV64 x12, 0x3ff8000000000000   ; 1.5
    tst w10, #PF_SNEAK
    csel x11, x11, x12, eq
    MOV64 x12, 0x3fe3333340000000   ; 0.6f lying
    tst w10, #PF_LOW
    csel x11, x11, x12, eq
    fmov d20, x11
    fsub d21, d16, d19
    fcmp d21, d3
    b.ge 2f
    fadd d21, d16, d19
    fcmp d21, d0
    b.le 2f
    fsub d21, d18, d19
    fcmp d21, d5
    b.ge 2f
    fadd d21, d18, d19
    fcmp d21, d2
    b.le 2f
    fcmp d17, d4
    b.ge 2f
    fadd d21, d17, d20
    fcmp d21, d1
    b.gt Lblocked
2:  mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #16
    bl _ent_in_box
    add x10, sp, #48
3:  cbz w0, 4f
    ldr x11, [x10], #8
    sub w0, w0, #1
    ldr s0, [x11, #EN_MAXHP]        ; items, orbs and arrows have none
    fcmp s0, #0.0
    b.gt Lblocked
    b 3b
4:  add x23, x23, #48
    subs w22, w22, #1
    b.ne 1b
Lfree:
    mov w0, #1
    LEAVE
Lblocked:
    mov w0, #0
    LEAVE

; ---------------------------------------------------------------- breaking

; _sv_dig(w0 state, w1 MF_SUBMERGED 1 | MF_GROUND 2) -> s0 progress of one tick with the held item; 1 for creative
FN _sv_dig
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    bl Lsync
    bl Lcreative
    cbnz w0, 1f
    ldp w0, w4, [sp, #16]
    HELD 1
    ADR x2, _sv_inv
    add x2, x2, #39*SK_SIZE         ; aqua affinity
    ADR x3, _sv_vit
    ldp x29, x30, [sp], #32
    b _mine_progress
1:  fmov s0, #1.0
    ldp x29, x30, [sp], #32
    ret

; _sv_break(w0 x, w1 y, w2 z) -> state the player broke, or 0
FN _sv_break
    adr x9, Lbreak_block
; as the player: what the blocks tell sculk sensors meanwhile came from them (Horizon's with_player_actor). x9 the function
Las_player:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x9, [sp, #32]
    mov x0, #1
    bl _ge_act
    ldp x0, x1, [sp, #16]
    ldp x2, x9, [sp, #32]
    blr x9
    str x0, [sp, #16]
    mov x0, #0
    bl _ge_act
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lbreak_block:
    ENTER SK_SIZE
    mov w19, w0
    mov w20, w1
    mov w21, w2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    LDX 22, sv_lvl
    bl Lsync
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    mov w23, w0
    bl _st_rec
    mov x24, x0                     ; ST*
    ldr w9, [x24, #ST_FLAGS]
    tbnz w9, #11, Lnobreak          ; SF_AIR
    mov w0, w23
    bl _gm_may_break
    cbz w0, Lnobreak
    bl Lcreative
    mov w25, w0
    cbnz w0, 1f
    ldr s0, [x24, #ST_HARD]
    fcmp s0, #0.0
    b.mi Lnobreak
1:  HELD 26
    mov x0, sp
    mov x1, x26
    bl _item_copy
    ; Both halves of a tall plant go at once, so its table has to look at the other one first
    mov w27, #0
    cbnz w25, 2f
    ldr w9, [x24, #ST_FLAGS]
    tbnz w9, #0, 2f                 ; SF_COLLIDES: a door
    mov w0, w23
    CSTR x1, "half"
    bl _st_get_str
    cbz x0, 2f
    ldrb w9, [x0]
    mov w10, #'l'
    cmp w9, #'u'                    ; upper, lower; not top, bottom
    ccmp w9, w10, #4, ne
    b.ne 2f
    mov w27, #1
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w23
    mov x4, sp
    mov w5, #1
    bl Lroll
2:  mov w28, #0                         ; the right tool
    cbnz w25, 21f
    mov x0, x26
    mov w1, w23
    bl _mine_harvest
    mov w28, w0
21: mov w0, w19                         ; the block goes, with what it does then
    mov w1, w20
    mov w2, w21
    orr w3, w25, w28, lsl #1
    bl _bg_break
    tbnz w0, #31, Lnobreak
    cbnz w25, 9f
    mov x0, x26
    bl _mine_tool
    cbz x0, 31f
    ldr w0, [sp, #SK_ITEM]          ; ItemStack.mineBlock: block_breaking.rs mine_block_with_held
    bl _stat_used
31: mov x0, x26
    mov w1, w23
    add x2, x22, #LVL_RNG
    mov w3, #0
    bl _mine_hurt
    cmp w0, #2
    b.ne 4f
    ldr w0, [sp, #SK_ITEM]
    bl _stat_broke
    mov w0, #S_BREAK
    mov w1, w19
    mov w2, w20
    mov w3, w21
    MOV32 w9, 0x3f4ccccd            ; 0.8
    fmov s0, w9
    bl Lsnd
4:  cbz w28, 9f
    mov w0, #SBT_MINED              ; Block.playerDestroy
    ldrh w1, [x24, #ST_BLOCK]
    mov w2, #1
    bl _stat_add
    ADR x0, _sv_vit
    MOV32 w9, 0x3ba3d70a            ; 0.005
    fmov s0, w9
    bl _vit_exhaust
    cbnz w27, 9f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w23
    mov x4, sp
    mov w5, #1
    bl Lroll
    mov w0, w23
    mov x1, sp
    add x2, x22, #LVL_RNG
    bl _mine_xp
    mov w26, w0
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl Lcenter
    mov w0, w26
    bl Lorbs
    mov x0, sp                      ; ice melts, the other turtle eggs stay, silverfish come out
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w23
    bl _bg_mined
9:  mov x0, sp
    bl _item_clear
    mov w0, w23
    LEAVE
Lnobreak:
    mov x0, sp
    bl _item_clear
    mov w0, #0
    LEAVE

; ---------------------------------------------------------------- using

; _sv_use(const HT* or NULL, const f64 eye[3], const f64 look[3]) -> 0 nothing, 1 placed a block, 2 used the block, 3 an item is in use or used up,
; 4 put something on
FN _sv_use
    adr x9, Luse_item
    b Las_player
Luse_item:
    ENTER
    mov x19, x0
    mov x25, x1
    mov x26, x2
    LDX 20, sv_lvl
    LDX 21, sv_pl
    bl Lsync
    bl _gm_spectator
    cbnz w0, Lspectator_use
    cbz x19, 3f
    ; A sneaking player with something in hand does not use the block
    ldr w9, [x21, #PL_FLAGS]
    tbz w9, #3, 1f                  ; PF_SNEAK
    HELD 0
    bl _item_empty
    mov w22, w0
    ADR x0, _sv_inv
    add x0, x0, #40*SK_SIZE
    bl _item_empty
    tst w0, w22
    b.eq 3f
1:  mov x0, x19
    bl Lopen
    cbnz w0, Lused
    mov x0, x20
    mov x1, x19
    bl _lead_fence                  ; FenceBlock.useWithoutItem: what the player leads is tied to it
    cbnz w0, Lused
    HELD 23
    bl Ladv_see
    LDX 9, _sv_use_block_fn
    cbz x9, 3f
    mov x0, x20
    mov x1, x19
    mov w2, #0
    blr x9
    GOT x9, _bg_by_hand             ; a door that opens is no use of the honeycomb in the hand
    ldr w9, [x9]
    cbnz w9, 21f
    bl Ladv_used
21: cmp w0, #1
    b.eq Lused
    b.hi Litem2                     ; done, the arm stays still
3:  mov w22, #0                     ; hand
4:  HELD 23
    cbz w22, 5f
    ADR x23, _sv_inv
    add x23, x23, #40*SK_SIZE
5:  mov x0, x23
    bl _item_empty
    cbnz w0, 8f
    ldr w27, [x23, #SK_ITEM]        ; for the statistic: the stack may be gone afterwards
    cbz x19, 6f
    bl _gm_mode
    cmp w0, #GM_ADVENTURE           ; ItemStack.useOn: only where can_place_on allows it
    b.ne 50f
    mov x0, x23
    ldp w1, w2, [x19, #HT_X]
    ldr w3, [x19, #HT_Z]
    bl _gm_can_use_on
    cbz w0, 6f
50: ldp w0, w1, [x19, #HT_X]
    ldr w2, [x19, #HT_Z]
    mov x3, x23
    bl _maps_use_on                 ; a map in hand notes a banner
    cmp w0, #1
    b.eq 52f
    b.hi 53f
    mov x0, x20
    mov x1, x19
    mov x2, x23
    bl _lead_fence_item             ; LeadItem.useOn
    cbnz w0, 52f
    mov x0, x20
    mov x1, x21
    mov x2, x23
    mov x3, x19
    bl _veh_use_on                  ; a minecart onto a rail
    cmp w0, #1
    b.eq 52f
    b.hi 53f
    mov x0, x20
    mov x1, x21
    mov x2, x23
    mov x3, x19
    bl _hang_use_on                 ; a frame or a painting onto a wall
    cmp w0, #1
    b.eq 52f
    b.hi 53f
    ; on the block: other uses first, then placing
    bl Ladv_see
    LDX 9, _sv_use_item_fn
    cbz x9, 51f
    mov x0, x20
    mov x1, x19
    mov w2, w22
    blr x9
    cbz w0, 51f
    bl Ladv_used
    cmp w0, #1
    b.eq 52f                        ; done with a swing
53: mov w0, #0                      ; no rail: the click ends, and the off hand has no turn
    b Litem2
52: cmp w0, #1
    b.hi Lstarted
    mov w0, w27
    bl _stat_used
    mov w0, w22
    bl Lhand_used
    b Litem
51: ldr w0, [x23, #SK_ITEM]
    bl _item_rec
    ldrh w9, [x0, #IT_BLOCK]
    cbz w9, 6f
    bl Lcreative
    mov w4, w0
    mov w24, w0
    mov x0, x20
    ldr w1, [x23, #SK_ITEM]
    mov x2, x19
    mov x3, x21
    bl _place_block
    tbnz w0, #31, 6f
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mov x0, x20
    mov x4, x23
    bl _bg_placed
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mov w0, #TR_PLACED_BLOCK
    mov x4, x23
    bl _adv_block
    mov w0, w27
    bl _stat_used
    mov w0, w22
    bl Lhand_used
    mov x0, x23
    mov w1, #1
    mov w2, w24
    bl _item_consume
    mov w0, #1
    LEAVE
6:  bl Lcreative                    ; an empty map
    mov w1, w0
    mov x0, x23
    bl _maps_use
    cbnz w0, 52b
    mov x0, x23                     ; a book opens on the screen
    ldr w1, [x21, #PL_SLOT]
    mov w9, #40
    cmp w22, #0
    csel w1, w1, w9, eq
    bl _ui_book_use
    cbnz w0, 52b
    mov x0, x20                     ; a boat goes where the look meets water or a block
    mov x1, x21
    mov x2, x23
    mov x3, x25
    mov x4, x26
    bl _veh_use
    cbnz w0, 52b
    ; in the air
    mov w0, w22                     ; before _bg_use_air: with a mob in front it looks for the block behind by itself
    mov x1, x19
    bl _iu_start
    cmp w0, #3
    b.eq 8f
    cbnz w0, 52b                    ; 1 swings, 2 is drawn
    cbnz x19, 61f
    mov x0, x20
    mov x1, x25
    mov x2, x26
    mov w3, w22
    bl _bg_use_air
    cbnz w0, 52b
61: ADR x0, _sv_vit
    mov w1, w22
    bl _vit_use_start
    cbnz w0, Lstarted
    mov x0, x23
    bl _item_eqslot
    cbz w1, 8f
    sub w9, w0, #1
    cmp w9, #3
    b.hi 8f
    ldr w10, [x23, #SK_COUNT]
    cmp w10, #1
    b.ne 8f
    mov w24, w9
    ldr w0, [x23, #SK_ITEM]
    bl _item_rec
    ldrh w9, [x0, #IT_BLOCK]        ; pumpkins and heads are put on in the inventory
    cbnz w9, 8f
    ADR x0, _sv_inv
    add w9, w24, #36
    ubfiz x9, x9, #5, #32
    add x0, x0, x9
    mov x1, x23
    bl _item_swap
    mov w0, w27
    bl _stat_used
    mov w0, w22
    bl Lhand_used
    bl Lequip_sound
    mov w0, #4
    LEAVE
8:  add w22, w22, #1
    cmp w22, #2
    b.lo 4b
    mov w0, #0
    LEAVE
Lused:
    mov w0, #0
    bl _sv_swing
    mov w0, #2
    LEAVE
Lspectator_use:                     ; looks into what has a menu, without a swing. gi/spectator_open_menu
    cbz x19, 1f
    mov x0, x20
    ldp w1, w2, [x19, #HT_X]
    ldr w3, [x19, #HT_Z]
    bl _lvl_get
    ldp w1, w2, [x19, #HT_X]
    ldr w3, [x19, #HT_Z]
    bl _gm_opens
    cmp w0, #1
    b.ne 1f
    mov x0, x19
    bl Lpending
    cbnz w0, 2f
    mov x0, x19
    bl Lopen
    mov w0, #2
    LEAVE
2:  CSTR x0, "container.spectatorCantOpen"
    bl _gm_refuse
1:  mov w0, #0
    LEAVE

; Lpending(const HT*) -> w0 1 when the container there still has to roll its loot, which a look must not do
Lpending:
    ENTER 16
    ldp w1, w2, [x0, #HT_X]
    ldr w3, [x0, #HT_Z]
    LDX 0, sv_lvl
    bl _lvl_be
    cbz x0, 8f
    mov x19, x0
    ldr w9, [x19, #BE_FLAGS]
    tbnz w9, #2, 7f
    ldr w0, [x19, #BE_STATE]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, sv_kind
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #MK_CHEST+1
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl _be_halves
    cmp w0, #2
    b.ne 8f
    ldp x9, x10, [sp]
    ldr w9, [x9, #BE_FLAGS]
    ldr w10, [x10, #BE_FLAGS]
    orr w9, w9, w10
    tbz w9, #2, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lstarted:                           ; eating and drawing do not swing
    ADR x0, _sv_hand
    mov w1, w22
    bl _hand_used
Litem:
Litem2:
    mov w0, #3
    LEAVE

; Ladv_see(x19 HT*, x23 SK*): what is clicked and with what, as it is before the click changes either: for Ladv_used
.zerofill __DATA,__bss,sv_click,SK_SIZE+16,3        ; SK without its components, i32[3] the block, its state
Ladv_see:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    ldp w1, w2, [x19, #HT_X]
    ldr w3, [x19, #HT_Z]
    ADR x9, sv_click
    ldp x10, x11, [x23]
    stp x10, x11, [x9]
    stp xzr, xzr, [x9, #16]
    stp w1, w2, [x9, #SK_SIZE]
    str w3, [x9, #SK_SIZE+8]
    bl _lvl_get
    ADR x9, sv_click
    str w0, [x9, #SK_SIZE+12]
    ldp x29, x30, [sp], #16
    ret
.comm _bg_by_hand,4,2           ; blkgame.s
; Ladv_used() keeps w0: item_used_on_block when the click did something (w0 not 0)
Ladv_used:
    cbz w0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    ADR x4, sv_click
    ldp w1, w2, [x4, #SK_SIZE]
    ldp w3, w5, [x4, #SK_SIZE+8]
    mov w0, #TR_ITEM_USED_ON_BLOCK
    bl _adv_block_was
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

; Lhand_used(w0 hand): that hand swings and shows its stack anew
Lhand_used:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl _sv_swing
    ADR x0, _sv_hand
    ldr w1, [sp, #16]
    bl _hand_used
    ldp x29, x30, [sp], #32
    ret

; _sv_swing(w0 hand): the arm of the player swings
FN _sv_swing
    mov w1, w0
    ADR x0, _sv_hand
    ADR x2, _sv_vit
    b _hand_swing

; _sv_miss(): a swing at nothing, or a block given up: the attack has to gather strength again
FN _sv_miss
    ADR x9, _sv_vit
    str wzr, [x9, #VT_ATKSTR]
    ADR x0, _sv_hand
    b _hand_reset

; _sv_hand_tick(): the end of a tick, after the clicks
FN _sv_hand_tick
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _sv_vit
    mov w1, #1
    bl _vit_attr
    bl _combat_delay
    ADR x0, _sv_hand
    LDX 1, sv_pl
    ADR x2, _sv_inv
    ADR x3, _sv_vit
    cbz x1, 1f
    bl _hand_tick
1:  ldp x29, x30, [sp], #16
    ret

Lequip_sound:
    LDX 9, sv_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    LDX 0, sv_lvl
    ADR x9, sv_snd
    ldr w1, [x9, #S_EQUIP]
    tbnz w1, #31, 1f
    b _lvl_sound
1:  ret

; ---------------------------------------------------------------- menus

; Lcontainer_sound(w0 0 open, 4 close): for the block the menu belongs to
Lcontainer_sound:
    LDW 9, sv_quiet
    cbz w9, 1f
    ret
.zerofill __DATA,__bss,sv_quiet,4,2 ; 1: a spectator opened it, no lid moves. ContainerOpenersCounter
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    ADR x9, sv_menupos
    ldp w1, w2, [x9]
    ldp w3, w10, [x9, #8]
    cbz w10, 9f
    sub w10, w10, #1
    ADR x11, sv_kind
    ldrb w11, [x11, w10, uxtw]
    mov w12, #S_ENDERO
    cmp w11, #KIND_ENDER
    b.eq 1f
    mov w12, #S_SHULKO
    cmp w11, #MK_SHULKER+1
    b.eq 1f
    cmp w11, #MK_CHEST+1
    b.ne 9f
    ; a barrel is a chest to the menu
    stp w1, w2, [sp, #20]
    str w3, [sp, #28]
    CSTR x0, "minecraft:barrel"
    str w10, [sp, #-16]!
    bl _blk_find
    ldr w10, [sp], #16
    cmp w0, w10
    mov w9, #S_BARRELO
    mov w12, #S_CHESTO
    csel w12, w9, w12, eq
    ldp w1, w2, [sp, #20]
    ldr w3, [sp, #28]
1:  ldr w0, [sp, #16]
    add w0, w0, w12
    fmov s0, #0.5
    bl Lsnd
9:  ldp x29, x30, [sp], #32
    ret

; Lopen(const HT*) -> 1 when the block there has a menu, even if something keeps it shut
Lopen:
    ENTER 16
    ldp w20, w21, [x0, #HT_X]
    ldr w22, [x0, #HT_Z]
    LDX 23, sv_lvl
    mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    mov w24, w0
    bl _st_rec
    ldrh w25, [x0, #ST_BLOCK]
    ADR x9, sv_kind
    ldrb w26, [x9, w25, uxtw]
    cbz w26, Lopen_no
    cmp w26, #MK_LECTERN+1          ; opens only with a book
    b.ne 13f
    mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be
    mov x27, x0
    bl Llectern_book
    mov w28, w0
    tbnz w0, #31, Lopen_no
13: bl _sv_close
    ADR x9, sv_menupos
    stp w20, w21, [x9]
    add w10, w25, #1
    stp w22, w10, [x9, #8]
    ADR x19, _sv_menu
    cmp w26, #MK_LECTERN+1
    b.ne 14f
    ADR x9, sv_be
    stp x27, xzr, [x9]
    mov x0, x19
    mov w1, #MK_LECTERN
    ADR x2, _sv_inv
    ADR x3, sv_lbook
    mov w4, #1
    mov x5, #0
    mov w6, #0
    mov x7, x23
    bl _menu_open_items
    str w28, [x19, #MN_DATA]
    b Lopened
14: cmp w26, #MK_CRAFTING+1
    b.eq 12f
    sub w9, w26, #MK_STONECUTTER+1  ; stations hold nothing while they are shut
    cmp w9, #MK_BEACON-MK_STONECUTTER
    b.hi 1f
    cmp w26, #MK_BREWING+1          ; but for these two
    ccmp w26, #MK_BEACON+1, #4, ne
    b.eq 2f
12: mov x0, x19
    sub w1, w26, #1
    ADR x2, _sv_inv
    mov x3, #0
    mov x4, x23
    bl _menu_open
    b Lopened
1:  cmp w26, #KIND_ENDER
    b.ne 2f
    mov x0, x19
    mov w1, #MK_CHEST
    ADR x2, _sv_inv
    ADR x3, sv_ender
    mov w4, #27
    CSTR x9, "container.enderchest"
    ADR x10, sv_title
    str x9, [x10]
    mov x5, #0
    mov w6, #0
    mov x7, x23
    bl _menu_open_items
    b Lopened
2:  mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be
    mov x27, x0
    cbnz x0, 3f
    ; a block from a world saved before block entities were
    mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w24
    bl _be_create
    mov x27, x0
    cbz x0, Lopen_yes
    mov x0, x23
    mov x1, x27
    bl _lvl_be_add
    cbz w0, Lopen_yes
3:  mov x0, x27
    bl _be_blocked
    cbnz w0, Lopen_yes
    mov x0, x27
    bl _bu_locked                   ; blkuse.s: a lock the hand does not fit, said and heard; it counts as opened
    cbz w0, 31f
    mov w0, w25
    bl _stat_opened
    b Lopen_yes
31:
    cmp w26, #MK_CHEST+1
    b.ne 4f
    mov x0, x27
    mov x1, sp
    bl _be_halves
    cmp w0, #2
    b.ne 4f
    ldp x0, x28, [sp]
    bl Lloot
    mov x0, x28
    bl Lloot
    ADR x9, sv_be
    ldp x2, x3, [sp]
    stp x2, x3, [x9]
    mov x0, x19
    ADR x1, _sv_inv
    mov x4, x23
    CSTR x9, "container.chestDouble"
    ADR x10, sv_title
    str x9, [x10]
    bl _menu_open_pair
    b Lopened
4:  mov x0, x27
    bl Lloot
    ADR x9, sv_be
    stp x27, xzr, [x9]
    ldr x9, [x27, #BE_NAME]
    cbnz x9, 41f                    ; its own name wins
    CSTR x0, "minecraft:barrel"
    bl _blk_find
    CSTR x9, "container.barrel"
    cmp w0, w25
    b.eq 42f
    CSTR x0, "minecraft:dropper"
    bl _blk_find
    CSTR x9, "container.dropper"
    cmp w0, w25
    b.ne 41f
42: ADR x10, sv_title
    str x9, [x10]
    b 43f
41: CSTR x9, "container.crafter"
    cmp w26, #MK_CRAFTER+1
    b.ne 43f
    ldr x10, [x27, #BE_NAME]
    cbz x10, 42b
43: mov x0, x19
    sub w1, w26, #1
    ADR x2, _sv_inv
    mov x3, x27
    mov x4, x23
    bl _menu_open
Lopened:
    cbz w0, Lopen_yes
    bl _gm_spectator
    ADR x9, sv_quiet
    str w0, [x9]
    mov w0, w25
    bl _stat_opened
    bl Lmenu_ready
    ADR x9, _sv_menu
    stp w20, w21, [x9, #MN_POS]
    str w22, [x9, #MN_POS+8]
    mov w0, #0
    bl Lcontainer_sound
    mov w0, #1
    bl Lviewers
Lopen_yes:
    mov w0, #1
    LEAVE
Lopen_no:
    mov w0, #0
    LEAVE

; Lloot(BE*): rolls loot that is still pending
Lloot:
    ldr w9, [x0, #BE_FLAGS]
    tbz w9, #2, 1f
    b Lunpack
1:  ret

; Lmenu_ready: what every new menu needs
Lmenu_ready:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _sv_menu
    ADR x1, Lthrow
    mov x2, #0
    bl _menu_set_drop
    bl Lcreative
    ADR x9, _sv_menu
    str w0, [x9, #MN_FLAGS]
    ADR x10, sv_nextid
    ldr w11, [x10]
    mov w12, #100
    udiv w13, w11, w12
    msub w11, w13, w12, w11
    add w11, w11, #1
    str w11, [x10]
    str w11, [x9, #MN_ID]
    ADR x10, _sv_open
    mov w11, #1
    str w11, [x10]
    ADR x0, _sv_menu
    bl _menu_changed
    LDX 9, _sv_menu_fn
    cbz x9, 1f
    ADR x0, _sv_menu
    LDX 1, sv_title
    blr x9
1:  ldp x29, x30, [sp], #16
    ret

; _sv_open_inventory() -> MN*: the player's own, with the 2x2 grid. NULL for the dead.
FN _sv_open_inventory
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0
    LDW 9, _sv_dead
    cbnz w9, 1f
    bl _gm_spectator                ; not for a spectator
    cmp w0, #0
    mov x0, #0
    b.ne 1f
    bl _sv_close
    bl Lsync
    ADR x9, sv_menupos
    str wzr, [x9, #12]
    ADR x0, _sv_menu
    mov w1, #MK_INVENTORY
    ADR x2, _sv_inv
    mov x3, #0
    LDX 4, sv_lvl
    bl _menu_open
    bl Lmenu_ready
    ADR x0, _sv_menu
1:  ldp x29, x30, [sp], #16
    ret

; _sv_seqs() -> SQ*: the world's random sequences
FN _sv_seqs
    ADR x0, sv_seqs
    ret

; _sv_open_merchant(cstr title key) -> w0 1: a menu of kind MK_MERCHANT for the trade in _vil_ts
FN _sv_open_merchant
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, #0
    LDW 9, _sv_dead
    cbnz w9, 1f
    bl _sv_close
    bl Lsync
    ADR x9, sv_menupos
    str wzr, [x9, #12]
    ADR x0, _sv_menu
    mov w1, #MK_MERCHANT
    ADR x2, _sv_inv
    mov x3, #0
    LDX 4, sv_lvl
    bl _menu_open
    ldr x9, [sp, #16]
    ADR x10, sv_title
    str x9, [x10]
    bl Lmenu_ready
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; _sv_open_vehicle(w0 entity id, SK*, w2 27 or 5, 0 = mountmenu.s' slots, cstr title key) -> w0 1: the menu of what a boat or a cart holds. The slots
; stay the vehicle's; _sv_vehicle_gone comes before they go
FN _sv_open_vehicle
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    LDW 9, _sv_dead
    cbnz w9, 8f
    bl _sv_close
    bl Lsync
    ADR x9, sv_vehicle
    str w19, [x9]
    ADR x9, sv_menupos
    str wzr, [x9, #12]
    ADR x9, sv_title
    str x22, [x9]
    ADR x0, _sv_menu
    mov w1, #MK_CHEST
    mov w9, #MK_HOPPER
    cmp w21, #5
    csel w1, w9, w1, eq
    mov w9, #MK_MOUNT
    cmp w21, #0
    csel w1, w9, w1, eq
    ADR x2, _sv_inv
    mov x3, x20
    mov w4, w21
    mov x5, #0
    mov w6, #0
    LDX 7, sv_lvl
    bl _menu_open_items
    cbz w0, 7f
    bl Lmenu_ready
    mov w0, #1
    LEAVE
7:  ADR x9, sv_vehicle
    str wzr, [x9]
    ADR x9, sv_title
    str xzr, [x9]
8:  mov w0, #0
    LEAVE


; without mountmenu.s and screens.s, in a module's own test
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _mmenu_valid, _ui_book_use
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.p2align 2

; _sv_vehicle_gone(w0 entity id): its menu closes, if that is the open one
FN _sv_vehicle_gone
    LDW 9, sv_vehicle
    cbz w9, 1f
    cmp w9, w0
    b.eq _sv_close
1:  ret

; _sv_close(): closes the open menu, if any. Carried and grid items return to the player.
FN _sv_close
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _sv_open
    ldr w10, [x9]
    cbz w10, 1f
    str wzr, [x9]
    ADR x0, _sv_menu
    ADR x1, Lspill
    mov x2, #0
    bl _menu_close
    mov w0, #0
    bl Lviewers
    ADR x9, sv_be
    stp xzr, xzr, [x9]
    ADR x9, sv_vehicle
    str wzr, [x9]
    mov w0, #4
    bl Lcontainer_sound
    ADR x9, sv_menupos
    str wzr, [x9, #12]
    ADR x9, sv_title
    str xzr, [x9]
    LDX 9, _sv_menu_fn
    cbz x9, 1f
    mov x0, #0
    mov x1, #0
    blr x9
1:  ldp x29, x30, [sp], #16
    ret

; _sv_crafter_click(w0 slot, w1 button, w2 CK_*) -> 0, or 1 when the click switched that slot of a crafter on, 2 off
; (with its sound). Before _menu_click, on a server too
FN _sv_crafter_click
    ENTER
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _sv_menu
    bl _menu_crafter_click
    mov w19, w0
    cbz w0, 9f
    ADR x9, sv_be
    ldr x0, [x9]
    bl Lbe_mark
    LDX 9, sv_pl
    LDX 0, sv_lvl
    cbz x9, 9f
    cbz x0, 9f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    MOV32 w10, 0x3ecccccd           ; 0.4
    fmov s3, w10
    fmov s4, #1.0
    fmov s5, #0.75
    cmp w19, #1
    fcsel s4, s4, s5, eq
    ADR x9, sv_snd
    ldr w1, [x9, #S_CLICK]
    tbnz w1, #31, 9f
    bl _lvl_sound
9:  mov w0, w19
    LEAVE

; _sv_click(w0 slot or -999, w1 button, w2 CK_*) -> what _menu_click returned, -1 without a menu
FN _sv_click
    ENTER 128
    LDW 9, _sv_open
    cbz w9, 8f
    mov w3, w2
    mov w2, w1
    mov w1, w0
    bl _gm_spectator                ; keeps the others. AbstractContainerMenu: a spectator only looks
    cbnz w0, 8f
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _sv_crafter_click
    ADR x0, _sv_menu
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _menu_click
    mov w19, w0
    tbnz w0, #31, 9f
    ADR x20, sv_be
    ldp x20, x21, [x20]
    tbz w19, #0, 1f
    mov x0, x20
    bl Lbe_mark
    mov x0, x21
    bl Lbe_mark
1:  tbz w19, #1, 2f
    cbz x20, 2f
    mov x0, x20
    mov x1, #0
    bl _be_input_changed
2:  tbz w19, #2, 3f
    bl Lequip_sound
3:  ; experience of what was taken out of a furnace
    ADR x0, _sv_menu
    bl _menu_taken
    cbz w0, 9f
    cbz x20, 9f
    mov x0, x20
    bl Ladv_smelted
    mov x0, x20
    LDX 1, sv_lvl
    add x1, x1, #LVL_RNG
    mov x2, sp
    mov w3, #32
    bl _be_furnace_xp
    mov w22, w1
    cmp w22, #32
    mov w9, #32
    csel w22, w22, w9, lo
    mov x23, sp
4:  cbz w22, 9f
    LDX 9, sv_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr w0, [x23], #4
    bl Lorbs
    sub w22, w22, #1
    b 4b
8:  mov w19, #-1
9:  mov w0, w19
    LEAVE

; Ladv_smelted(BE*): awardUsedRecipesAndPopExperience's other half: what was smelted since the last time is learned, then
; recipe_crafted for each with the three items as they are now. Before _be_furnace_xp, which forgets them
Ladv_smelted:
    ENTER 32*4
    mov x19, x0
    mov x1, sp
    mov w2, #32
    bl _be_furnace_used
    mov w20, w0
    mov x0, sp
    mov w1, w20
    bl _adv_teach
    mov x21, sp
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr w1, [x21], #4
    mov w0, #TR_RECIPE_CRAFTED
    add x2, x19, #BE_ITEMS
    mov w3, #3
    bl _adv_crafted
    b 1b
2:  LEAVE

; _sv_throw(w0 1 = the whole stack) -> 1: Q
FN _sv_throw
    ENTER SK_SIZE
    mov w20, w0
    bl _gm_spectator
    cbnz w0, 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    bl Lsync
    HELD 19
    mov x0, x19
    bl _item_empty
    cbnz w0, 9f
    ldr w9, [x19, #SK_COUNT]
    cmp w20, #0
    csinc w2, w9, wzr, ne
    mov x0, sp
    mov x1, x19
    bl _item_split
    mov x0, sp
    mov x1, #0
    bl Lthrow
    mov x0, sp
    bl _item_clear
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Llectern_book(BE* or 0) -> w0 the page it is open at, -1 without a book. The book goes to sv_lbook
Llectern_book:
    ENTER
    mov x19, x0
    ADR x0, sv_lbook
    bl _item_clear
    mov w0, #-1
    cbz x19, 9f
    mov x0, x19
    ADR x1, sv_lbook
    bl _work_lectern_book
9:  LEAVE
; Llectern_follow() -> the same for the lectern whose menu is open, which learns of it. books.rs follow_lectern
Llectern_follow:
    ENTER
    bl Llectern_be
    bl Llectern_book
    tbnz w0, #31, 9f
    ADR x9, _sv_menu
    str w0, [x9, #MN_DATA]
9:  LEAVE
Llectern_be:                        ; -> x0 BE* or 0
    ADR x9, sv_menupos
    LDX 0, sv_lvl
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    b _lvl_be
; _sv_lectern(w0 button) -> 1: a button of the open lectern: 1 page back, 2 forward, 100 + n to page n, 3 takes the book, which
; the inventory gets or the ground. books.rs lectern_button, menu.rs lectern_button
FN _sv_lectern
    ENTER SK_SIZE
    mov w19, w0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    bl Llectern_be
    cbz x0, 9f
    LDX 9, sv_pl
    ldr w20, [x9, #PL_MODE]
    mov w1, w19
    cmp w20, #GM_ADVENTURE          ; may_build
    cset w2, lt
    mov x3, sp
    bl _work_lectern
    mov x0, sp
    bl _item_empty
    cbnz w0, 8f
    ADR x0, _sv_inv
    mov x1, sp
    cmp w20, #GM_CREATIVE
    cset w2, eq
    bl _inv_give
    cbnz w0, 7f
    mov x0, sp
    bl Lspill
7:  mov x0, sp
    bl _item_clear
8:  bl Llectern_follow
9:  mov w0, #1
    LEAVE

; Lmenu_valid: the block of the open menu is still there and near (Container.stillValidBlockEntity,
; Player.isWithinBlockInteractionRange with 4 more blocks), else the menu closes
Lmenu_valid:
    ENTER
    LDW 9, _sv_open
    cbz w9, 9f
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.ne 1f
    ADR x9, _menu_merchant
    ldr x9, [x9, #40]               ; MM_VALID
    LDX 0, sv_pl
    cbz x9, 9f
    blr x9
    cbz w0, 5f
    b 9f
1:  LDW 0, sv_vehicle
    cbz w0, 11f
    LDW 9, _sv_menu+MN_KIND
    cmp w9, #MK_MOUNT
    b.ne 12f
    bl _mmenu_valid
    cbz w0, 5f
    b 9f
12: bl _veh_menu_valid
    cbz w0, 5f
    b 9f
11: ADR x19, sv_menupos
    ldr w20, [x19, #12]
    cbz w20, 9f
    LDX 0, sv_lvl
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    add w9, w9, #1
    cmp w9, w20
    b.eq 1f
    ADR x10, sv_kind                ; an anvil that chipped is one still
    add x10, x10, w9, uxtw
    ldurb w10, [x10, #-1]
    LDW 11, _sv_menu+MN_KIND
    cmp w10, #MK_ANVIL+1
    ccmp w11, #MK_ANVIL, #0, eq
    b.ne 5f
1:  LDX 21, sv_pl
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp w9, w10, [x19]
    ldr w11, [x19, #8]
    fmov d6, #1.0
    fmov d7, xzr
    fmov d16, xzr
.macro AXIS d, w                    ; distance to 0..1 around the block on one axis
    scvtf d4, \w
    fsub d5, d4, \d                 ; below
    fsub d4, \d, d4
    fsub d4, d4, d6                 ; above
    fmax d4, d4, d5
    fmax d4, d4, d7
    fmadd d16, d4, d4, d16
.endm
    AXIS d0, w9
    AXIS d1, w10
    AXIS d2, w11
    ldr w9, [x21, #PL_MODE]
    fmov d4, #8.5
    fmov d5, #9.0
    cmp w9, #GM_CREATIVE
    fcsel d4, d5, d4, eq
    fmul d4, d4, d4
    fcmp d16, d4
    b.ge 5f
    LDW 9, _sv_menu+MN_KIND
    cmp w9, #MK_LECTERN
    b.ne 9f
    bl Llectern_follow
    tbz w0, #31, 9f
5:  bl _sv_close
9:  LEAVE

; ---------------------------------------------------------------- the tick

; Lhop(EN*, ctx): an item entity in or over a hopper
Lhop:
    ldr w9, [x0, #EN_TYPE]
    LDW 10, sv_itemtype
    cmp w9, w10
    b.eq 1f
    ret
1:  ENTER
    mov x19, x0
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    LDX 23, sv_lvl
    mov w24, #2                     ; the block it is in, then the one below
2:  mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    LDW 10, sv_hopper
    cmp w9, w10
    b.ne 3f
    mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be
    cbz x0, 3f
    mov x1, x19
    bl _be_hopper_item
    b 4f
3:  sub w21, w21, #1
    subs w24, w24, #1
    b.ne 2b
4:  LEAVE

; Lblock_entities: one tick of every block entity in the chunks that are loaded with their blocks
Lblock_entities:
    ENTER
    ADR x19, _world_chunks
    mov w20, #MAP_DIM*MAP_DIM
1:  ldr x22, [x19], #8
11: cbz x22, 3f
    ldr w10, [x22, #CH_STATE]
    cmp w10, #CS_LIT
    b.lo 21f
    ldr x21, [x22, #CH_BE]
2:  cbz x21, 21f
    mov x0, x21
    ldr x21, [x21, #BE_NEXT]
    bl _be_tick
    b 2b
21: ldr x22, [x22, #CH_CHAIN]                ; another chunk in the same slot of the map
    b 11b
3:  subs w20, w20, #1
    b.ne 1b
    LEAVE

; Lown_tick() -> w0 1 when the player died in this tick: what is the player's own in _sv_tick, before the entities
Lown_tick:
    ENTER
    LDX 19, sv_pl
    LDX 20, sv_lvl
    ADR x21, _sv_vit
    bl Lsync
    ldr w0, [x19, #PL_MODE]
    bl _gm_pflags
    ADR x10, _ent_g
    str w0, [x10, #G_PFLAGS]
    bl _iu_tick
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl _vit_tick
    bl _iu_ate                      ; chorus fruit
    bl _maps_tick
    mov w22, #0
    LDW 9, _sv_dead
    cbnz w9, 1f
    ldr s0, [x21, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 1f
    bl Ldie
    mov w22, #1
1:  mov w0, w22
    LEAVE
; _sv_tick_guest() -> 1 when the player died in this tick: _sv_tick for a guest of the open world, in his turn (serve.s) and
; after the world's own tick: entities, blocks and advancements have had theirs
FN _sv_tick_guest
    ENTER
    bl Lown_tick
    mov w22, w0
    bl _al_player
    bl _al_after
    LDW 9, _sv_dead
    cbnz w9, 2f
    bl _gm_spectator
    cbnz w0, 2f
    LDX 0, sv_lvl
    bl _itement_pickups
2:  bl Lmenu_valid
    LDW 9, _sv_open
    cbz w9, 3f
    ADR x0, _sv_menu
    bl _menu_changed
3:  mov w0, w22
    LEAVE

; _sv_tick() -> 1 when the player died in this tick. Right after _player_tick, before _lvl_tick.
FN _sv_tick
    ENTER
    LDX 19, sv_pl
    LDX 20, sv_lvl
    bl Lown_tick
    mov w22, w0
    bl _al_before
    mov x0, x20
    bl _ent_tick_all
    bl _veh_after
    mov x0, x20
    bl _trap_tick
    bl _al_after
    LDW 9, _sv_dead
    cbnz w9, 2f
    bl _gm_spectator
    cbnz w0, 2f
    mov x0, x20
    bl _itement_pickups
2:  mov x0, x20
    ADR x1, Lhop
    mov x2, #0
    bl _ent_each
    mov x0, x20
    bl _sculk_tick
    bl Lblock_entities
    bl Lmenu_valid
    LDW 9, _sv_open
    cbz w9, 3f
    ADR x0, _sv_menu
    bl _menu_changed
3:  mov x0, x19                     ; advancements teach the recipes
    mov x1, x20
    ADR x2, _sv_inv
    ADR x3, _sv_vit
    bl _adv_tick
    cbnz w0, 90f
    ADR x0, _sv_inv                 ; without them what the player has does
    ldr w1, [x19, #PL_FLAGS]
    ubfx w1, w1, #4, #1             ; PF_INWATER
    bl _book_tick
90:
    mov w0, w22
    LEAVE

; _sv_tick_level(LVL*): what of _sv_tick is the level's, for one the player is not in (_dim_tick)
FN _sv_tick_level
    ENTER
    mov x20, x0
    bl _ent_tick_all
    bl _veh_after
    mov x0, x20
    bl _trap_tick
    mov x0, x20
    ADR x1, Lhop
    mov x2, #0
    bl _ent_each
    mov x0, x20
    bl _sculk_tick
    bl Lblock_entities
    LEAVE

; Ldie: once, right after the player's health reached 0. vitals.s has dropped the inventory; what an open menu
; gives back falls too.
Ldie:
    ENTER
    bl _ew_slept
    ADR x9, _sv_dead
    mov w10, #1
    str w10, [x9]
    LDW 9, _sv_open
    cbz w9, 2f
    ; With keepInventory something is left in the inventory and stays there
    ADR x19, _sv_inv
    mov w20, #IV_N
    mov w21, #0
1:  ldr w9, [x19, #SK_COUNT]
    orr w21, w21, w9
    add x19, x19, #SK_SIZE
    subs w20, w20, #1
    b.ne 1b
    bl _sv_close
    cbnz w21, 2f
    ADR x19, _sv_inv
    mov w20, #IV_N
3:  mov x0, x19
    bl _item_empty
    cbnz w0, 4f
    LDX 0, sv_lvl
    mov x1, x19
    LDX 2, sv_pl
    mov w3, #1
    bl _item_throw
    mov x0, x19
    bl _item_clear
4:  add x19, x19, #SK_SIZE
    subs w20, w20, #1
    b.ne 3b
2:  ADR x0, _sv_vit
    bl _vit_xp_reward
    mov w1, w0
    LDX 0, sv_lvl
    bl _sculk_player_died
    LDX 9, sv_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    bl Lorbs
    LDX 0, sv_lvl                   ; a wither that killed the player leaves its rose
    LDX 1, sv_pl
    add x1, x1, #PL_POS
    bl _boss_player_died
    LDX 0, sv_lvl                   ; and whom the player had angered lets it be
    LDX 1, sv_pl
    add x1, x1, #PL_POS
    bl _gc_player_died
    LEAVE

; _sv_respawn() -> 1 if VT_SPAWN holds the player's own respawn point. The caller moves the player.
FN _sv_respawn
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _sv_dead
    str wzr, [x9]
    ADR x0, _sv_vit
    LDX 1, sv_pl
    bl _vit_respawn
    ldp x29, x30, [sp], #16
    ret

; _sv_hotbar(): shows the hotbar's blocks in PL_HOTBAR for the old HUD
FN _sv_hotbar
    ENTER
    LDX 19, sv_pl
    add x19, x19, #PL_HOTBAR
    ADR x20, _sv_inv
    mov w21, #9
1:  mov x0, x20
    bl _item_empty
    mov w22, #0
    cbnz w0, 2f
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldrh w9, [x0, #IT_BLOCK]
    cbz w9, 2f
    sub w22, w9, #1
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov w9, #BK_SIZE
    umaddl x0, w22, w9, x0
    ldr w22, [x0, #BK_DEFAULT]
2:  strh w22, [x19], #2
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
    LEAVE

; _sv_give(w0 item, w1 count) -> 1 if all of it went into the inventory
FN _sv_give
    ENTER SK_SIZE
    mov w19, w0
    mov w20, w1
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov w1, w19
    mov w2, w20
    bl _item_set
    ADR x0, _sv_inv
    mov x1, sp
    bl _inv_add
    mov w19, w0
    mov x0, sp
    bl _item_clear
    mov w0, w19
    LEAVE

; _sv_pick(w0 state): the middle button. Selects the block's item; only a creative player gets a new one.
FN _sv_pick
    ENTER SK_SIZE
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w20, w0
    bl _gm_spectator
    cbnz w0, Lnopick
    mov w0, w20
    bl _st_rec
    ldrh w1, [x0, #ST_ITEM]
    cbz w1, Lnopick
    mov x0, sp
    mov w2, #1
    bl _item_set
    mov x0, sp
    bl Lpick_stack
Lnopick:
    LEAVE

; Lpick_stack(x0 SK*, let go afterwards): into the hand (ServerGamePacketListenerImpl.tryPickItem)
Lpick_stack:
    ENTER SK_SIZE
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    bl Lsync
    ADR x19, _sv_inv
    mov x0, x19
    mov x1, sp
    bl _inv_find
    mov w20, w0
    tbnz w0, #31, 2f
    cmp w0, #9
    b.hs 1f
    str w0, [x19, #IV_SELECTED]
    b 3f
1:  mov x0, x19
    mov w1, w20
    bl _inv_pick
    b 3f
2:  bl Lcreative
    cbz w0, 3f
    mov x0, x19
    mov x1, sp
    bl _inv_add_pick
3:  mov x0, sp
    bl _item_clear
    ldr w9, [x19, #IV_SELECTED]
    LDX 10, sv_pl
    str w9, [x10, #PL_SLOT]
    LEAVE

; _sv_pick_entity(const double eye[3], const double dir[3], d0 distance of the block in front) -> 1 when an entity was
; closer: the middle button takes that. pick_entity.rs pick_result_of: what a frame holds, a mob's egg, else the item with
; its name
FN _sv_pick_entity
    ENTER 128+SK_SIZE+16
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    add x21, sp, #128
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    bl _gm_spectator
    eor w0, w0, #1
    cbz w0, 9f
    LDX 0, sv_pl
    bl _combat_reach
    fmin d0, d0, d8
    LDX 0, sv_lvl
    mov x1, x19
    mov x2, x20
    add x3, sp, #128+SK_SIZE
    bl _combat_pick
    cbz w0, 9f
    ldr x22, [sp, #128+SK_SIZE]
    mov x0, x22
    mov x1, x21
    bl _hang_pick
    cbnz w0, 3f
    ldr w1, [x22, #EN_TYPE]
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 4f
    mov x23, x0
    CSTR x1, "minecraft:leash_knot"
    bl _strcmp
    CSTR x9, "minecraft:lead"
    cmp w0, #0
    csel x23, x9, x23, eq
    mov x0, x23
    CSTR x1, "minecraft:spawner_minecart"
    bl _strcmp
    CSTR x9, "minecraft:minecart"
    cmp w0, #0
    csel x23, x9, x23, eq
    mov x0, x23                     ; these two have an item, but do not give it
    CSTR x1, "minecraft:tnt"
    bl _strcmp
    cbz w0, 4f
    mov x0, x23
    CSTR x1, "minecraft:wind_charge"
    bl _strcmp
    cbz w0, 4f
    str x23, [sp, #-16]!
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "%s_spawn_egg"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    bl _item_find
    tbz w0, #31, 2f
    mov x0, x23
    bl _item_find
    tbnz w0, #31, 4f
2:  mov w1, w0
    mov x0, x21
    mov w2, #1
    bl _item_set
3:  mov x0, x21
    bl Lpick_stack
4:  mov w0, #1
9:  LEAVE

; _sv_hurt(w0 damage type id, s0 amount): from something that is no entity
FN _sv_hurt
    mov w1, w0
    ADR x0, _sv_vit
    mov x2, #0
    b _vit_hurt

; _sv_attack(const double eye[3], const double dir[3], d0 distance of the block in front, or a large number) -> 1 when
; an entity was closer and got the click
FN _sv_attack
    ENTER 16
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    bl _gm_spectator
    eor w9, w0, #1
    mov w0, #0
    cbz w9, 9f
    LDX 0, sv_pl
    bl _combat_reach
    fmin d0, d0, d8
    LDX 0, sv_lvl
    mov x1, x19
    mov x2, x20
    mov x3, sp
    bl _combat_pick
    cbz w0, 9f
    bl Lsync
    ldr x0, [sp]                    ; what hangs on a wall has no health and takes no damage
    LDX 1, sv_pl
    bl _hang_strike
    cbz w0, 2f
    cmp w0, #1
    b.eq 3f
    ADR x9, _sv_vit
    str wzr, [x9, #VT_ATKSTR]
3:  mov w0, #1
    LEAVE
2:  ADR x0, _sv_vit
    LDX 1, sv_pl
    ADR x2, _sv_inv
    LDX 3, sv_lvl
    ldr x4, [sp]
    bl _combat_attack
    cbz w0, 1f
    bl _combat_last
    mov w1, w0
    ldr x0, [sp]
    bl _pw_hit
1:  ldr x0, [sp]
    bl _al_hit
    mov w0, #1
9:  LEAVE

; _sv_use_end(): the use button is up: a shield goes down, eating stops. Bows are not here yet.
FN _sv_use_end
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _iu_stop
    ADR x0, _sv_vit
    ldp x29, x30, [sp], #16
    b _vit_use_stop

; _sv_swap(): the two hands change places
FN _sv_swap
    ENTER SK_SIZE
    LDW 9, _sv_dead
    cbnz w9, 9f
    bl _gm_spectator
    cbnz w0, 9f
    bl Lsync
    HELD 19
    ADR x20, _sv_inv+40*SK_SIZE
    ldp q0, q1, [x19]
    ldp q2, q3, [x20]
    stp q0, q1, [x20]
    stp q2, q3, [x19]
    bl _iu_cancel
    ADR x0, _sv_vit
    bl _vit_use_stop
    ADR x0, _sv_hand
    bl _hand_swapped
9:  LEAVE

.include "statweak.inc"
.include "leadweak.inc"
.include "advweak.inc"
