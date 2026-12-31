; Game modes: changing them, what each may do, the spectator's menu and camera, and the F3+F4 switcher.
;
; Rules: crates/horizon-client/src/game/interface/game_mode.rs, spectator.rs, crates/horizon-client/src/spectator_menu.rs,
; game_mode_switcher.rs, debug_keys.rs, game/items/hand.rs. "gi/" below is horizon-client/src/game/interface/.
;
; GameType: 0 survival, 1 creative, 2 adventure, 3 spectator. What a mode may do (gi/game_mode.rs):
;   invulnerable, may fly   1 and 3      no damage, hunger, falls or drowning
;   instabuild              1            blocks break at once, items are not used up
;   may build               0 and 1      adventure needs can_break and can_place_on of the item
; Everything here runs on the main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"

.ifndef GM_ADVENTURE
.set GM_ADVENTURE, 2
.set GM_SPECTATOR, 3
.endif
.ifndef UF_NOCROSS
.set UF_NOCROSS, 1024
.endif
.set G_PFLAGS, 272                      ; of _ent_g, entity.s
.set EPF_SPECTATOR, 1
.set EPF_CREATIVE, 4
.set NV_PTR, 0                          ; nbt.s
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set GU_W, 32                            ; _gui, gui.s: i32 size and mouse in GUI pixels, u64 ns
.set GU_MX, 40
.set GU_NOW, 48
.set TXT_SHADOW, 1                      ; _text_draw
.set ST_XBITS, 46                       ; blk.inc: 1 redstone conductor

; What a block shows a spectator, in gm_kind by block id
.set GK_PORTAL, 1                       ; interactable, no menu
.set GK_MENU, 2
.set GK_CHEST, 3                        ; a menu unless something sits on it
.set GK_LECTERN, 4                      ; a menu with a book

.globl _gm_prev, _gm_remote_fn, _gm_perm_fn, _gm_chat_fn, _gm_action_fn, _gm_item_fn
.section __DATA,__data
.p2align 3
_gm_remote_fn: .quad 0                  ; fn(w0 what, x1 value) while on a server: 0 ask for mode x1, 1 teleport to the
                                        ; player with the uuid at x1, 2 the spectator clicked EN* x1
_gm_perm_fn: .quad 0                    ; fn() -> w0 1 when the player may change modes. 0: _save_ws's cheats
_gm_item_fn: .quad 0                    ; fn(SK*) -> SK*: the item in the hand with can_break and can_place_on as NBT, on a server
; Set only while the seat of another player is in (docs/PARITY-serve.md); 0: this game's own player and screen.
_gm_chat_fn: .quad 0                    ; fn(cstr, w1 1) in place of _ui_chat. While set, a change of mode leaves the
                                        ; switcher and the spectator's menu on the screen alone.
_gm_action_fn: .quad 0                  ; fn(cstr) in place of _ui_action
_gm_prev: .long -1                      ; the mode before this one, -1 none: previousPlayerGameType
.p2align 3
.zerofill __DATA,__bss,gm_pl,8,3
.zerofill __DATA,__bss,gm_kind,65536,3
.zerofill __DATA,__bss,gm_ready,4,2

.section __TEXT,__const
gm_blocks:
.macro GB kind, name
    .byte \kind
    .asciz "minecraft:\name"
.endm
    GB GK_PORTAL, nether_portal
    GB GK_PORTAL, end_portal
    GB GK_PORTAL, end_gateway
    GB GK_MENU, crafting_table
    GB GK_MENU, enchanting_table
    GB GK_MENU, anvil
    GB GK_MENU, chipped_anvil
    GB GK_MENU, damaged_anvil
    GB GK_MENU, stonecutter
    GB GK_MENU, loom
    GB GK_MENU, cartography_table
    GB GK_MENU, grindstone
    GB GK_MENU, smithing_table
    GB GK_MENU, barrel
    GB GK_MENU, furnace
    GB GK_MENU, blast_furnace
    GB GK_MENU, smoker
    GB GK_MENU, brewing_stand
    GB GK_MENU, hopper
    GB GK_MENU, dispenser
    GB GK_MENU, dropper
    GB GK_MENU, crafter
    GB GK_MENU, beacon
    GB GK_LECTERN, lectern
    .byte 0
gm_types:                               ; by block entity type: every colour and every copper
    GB GK_CHEST, chest
    GB GK_CHEST, trapped_chest
    GB GK_MENU, shulker_box
    .byte 0
.text
.p2align 2

.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm

; ---------------------------------------------------------------- start

; Lnames(x19 list of kind and name, w20 1 = names are block entity types): fills gm_kind
Lnames:
    ENTER
1:  ldrb w21, [x19], #1
    cbz w21, 9f
    mov x22, x19
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    cbnz w20, 3f
    mov x0, x22
    bl _blk_find
    tbnz w0, #31, 1b
    ADR x9, gm_kind
    strb w21, [x9, w0, uxtw]
    b 1b
3:  CSTR x0, "minecraft:block_entity_type"
    mov x1, x22
    bl _reg_find
    tbnz w0, #31, 1b
    add w22, w0, #1                     ; BK_BETYPE has one more
    sub sp, sp, #16
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    ldr x23, [sp]
    add sp, sp, #16
    cbz x0, 9f
    mov x9, #BK_SIZE
    udiv x23, x23, x9
    ADR x9, gm_kind
4:  ldrh w10, [x0, #BK_BETYPE]
    cmp w10, w22
    b.ne 5f
    strb w21, [x9]
5:  add x0, x0, #BK_SIZE
    add x9, x9, #1
    subs x23, x23, #1
    b.ne 4b
    b 1b
9:  LEAVE

; _gm_enter(PL*): a world is entered, before its player is read. NULL: it is left.
FN _gm_enter
    ENTER
    ADR x9, gm_pl
    str x0, [x9]
    ADR x9, _gm_prev
    mov w10, #-1
    str w10, [x9]
    bl Lspeed
    bl Lreset
    ADR x9, mod_down
    str wzr, [x9]
    ADR x9, mod_used
    str wzr, [x9]
    ADR x21, gm_ready
    ldr w9, [x21]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x21]
    ADR x19, gm_blocks
    mov w20, #0
    bl Lnames
    ADR x19, gm_types
    mov w20, #1
    bl Lnames
    ADR x19, gm_lidnames
    ADR x20, gm_lids
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    bl _ent_find
    add w9, w0, #1
    cbz w9, 2f
    str w9, [x20], #4
2:  mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
9:  LEAVE

; Lspeed(): flying speed as at the start
Lspeed:
    MOV32 w9, 0x3d4ccccd                ; 0.05
    ADR x10, _player_fly_speed
    str w9, [x10]
    ret

; ---------------------------------------------------------------- the mode

; _gm_mode() -> w0 the player's mode, 0 without a player. Leaf, keeps all but x0.
FN _gm_mode
    LDX 0, gm_pl
    cbz x0, 1f
    ldr w0, [x0, #PL_MODE]
1:  ret

; _gm_spectator() -> w0 1 for a spectator. Leaf, keeps all but x0.
FN _gm_spectator
    LDX 0, gm_pl
    cbz x0, 1f
    ldr w0, [x0, #PL_MODE]
    cmp w0, #GM_SPECTATOR
    cset w0, eq
1:  ret

; _gm_pflags(w0 mode) -> w0 EPF_*: how entities see the player. Leaf, keeps all but x0.
FN _gm_pflags
    cmp w0, #GM_SPECTATOR
    b.eq 1f
    cmp w0, #GM_CREATIVE
    cset w0, eq
    lsl w0, w0, #2                      ; EPF_CREATIVE
    ret
1:  mov w0, #EPF_SPECTATOR
    ret

; Lflags(x19 PL, w20 mode): what the rest of the game reads at once
Lflags:
    PUSH
    str w20, [x19, #PL_MODE]
    mov w0, w20
    bl _gm_pflags
    ADR x9, _ent_g
    str w0, [x9, #G_PFLAGS]
    POP

; _gm_load(w0 mode, w1 the mode before or -1): the player comes with this mode, from a save or a server's login. That is
; no change: nothing moves on to _gm_prev. gi/spectator.rs; motion/player_init.rs: a spectator flies.
FN _gm_load
    ENTER
    LDX 19, gm_pl
    cbz x19, 9f
    cmp w0, #GM_SPECTATOR
    csel w20, w0, wzr, ls
    ADR x9, _gm_prev
    cmp w1, #GM_SPECTATOR
    csinv w1, w1, wzr, ls
    str w1, [x9]
    bl Lspeed
    bl Lreset
    bl Lflags
    ldr w9, [x19, #PL_FLAGS]
    and w10, w9, #~PF_FLY
    cmp w20, #GM_CREATIVE
    csel w9, w9, w10, eq                ; only a creative player may have landed or not
    orr w10, w9, #PF_FLY
    cmp w20, #GM_SPECTATOR
    csel w9, w10, w9, eq
    str w9, [x19, #PL_FLAGS]
9:  LEAVE

; _sv_set_mode(w0 mode) -> w0 1 if that was another one. An unknown id is survival. No message, no permission.
; Game::set_mode in gi/game_mode.rs (ServerPlayer.setGameMode, GameType.updatePlayerAbilities)
FN _sv_set_mode
    ENTER
    LDX 19, gm_pl
    cbz x19, 9f
    cmp w0, #GM_SPECTATOR
    csel w20, w0, wzr, ls
    ldr w21, [x19, #PL_MODE]
    cmp w20, w21
    cset w22, ne
    b.eq 1f
    ADR x9, _gm_prev
    str w21, [x9]
1:  bl Lflags
    ldr w23, [x19, #PL_FLAGS]
    cmp w20, #GM_SPECTATOR
    b.ne 3f
    ADR x0, _sv_vit
    bl _vit_use_stop
    mov w0, #0                          ; dismount_for_spectator: before the ground is asked for
    bl _veh_leave
    ldr w23, [x19, #PL_FLAGS]
    ; spectator_entry_velocity_y: what gravity left over on the ground would pull a spectator through it
    tbz w23, #0, 2f                     ; PF_GROUND
    ldr d0, [x19, #PL_VEL+8]
    fcmp d0, #0.0
    b.pl 2f
    str xzr, [x19, #PL_VEL+8]
2:  orr w23, w23, #PF_FLY
    str w23, [x19, #PL_FLAGS]
    b 6f
3:  cmp w21, #GM_SPECTATOR
    b.ne 4f
    bl Lspeed
    bl Lreset
    orr w23, w23, #PF_FLY               ; creative goes on flying
4:  and w9, w23, #~PF_FLY
    cmp w20, #GM_CREATIVE
    csel w23, w23, w9, eq
    str w23, [x19, #PL_FLAGS]
    cbz w22, 6f
    tbz w23, #1, 6f                     ; PF_FLY
    mov x0, x19
    bl _player_near_ground
    cbz w0, 6f
    and w23, w23, #~PF_FLY
    str w23, [x19, #PL_FLAGS]
6:  ; the open inventory follows the mode. On a server its own packets do that.
    cbz w22, 9f
    LDX 9, _gm_remote_fn
    cbnz x9, 8f
    LDW 9, _sv_open
    cbz w9, 8f
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_INVENTORY
    b.ne 8f
    cmp w20, #GM_CREATIVE
    ccmp w21, #GM_CREATIVE, #4, ne
    b.ne 8f
    bl _sv_open_inventory
8:  mov w0, w22
    LEAVE
9:  mov w0, #0
    LEAVE

; _gm_allowed() -> w0 1 if the player may change modes (PERMISSIONS: gamemaster): cheats, or what _gm_perm_fn says
FN _gm_allowed
    LDX 9, _gm_perm_fn
    cbz x9, 1f
    br x9
1:  ADR x9, _save_ws
    ldr w0, [x9, #WS_COMMANDS]
    cmp w0, #0
    cset w0, ne
    ret

; _gm_request(w0 mode): the player asks for a mode with a key: the server decides, or it changes and says so.
; request_mode in gi/game_mode.rs, command/gamemode.rs feedback
FN _gm_request
    ENTER 16+256
    mov w19, w0
    LDX 9, _gm_remote_fn
    cbz x9, 1f
    mov w1, w0
    mov w0, #0
    blr x9
    LEAVE
1:  bl _sv_set_mode
    cbz w0, 9f
    ADR x9, gm_names
    ldr x0, [x9, w19, uxtw #3]
    bl _gui_tr
    str x0, [sp]
    CSTR x0, "commands.gamemode.success.self"
    bl _gui_tr
    mov x2, x0
    add x0, sp, #16
    mov x1, #256
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    add x0, sp, #16
    mov w1, #1
    bl Lchat
9:  LEAVE

; Lchat(cstr, w1): _ui_chat, or where the messages of the player whose seat is in go
Lchat:
    LDX 9, _gm_chat_fn
    cbz x9, Lchat1
    br x9
Lchat1:
    b _ui_chat

.section __DATA,__const
.p2align 3
; What belongs to one player here: {address, bytes}, ended by 0. PL_MODE is in PL, the flags for entities in _ent_g.
.globl _gm_seat
_gm_seat:
    .quad _gm_prev, 4
    .quad _gm_cam, 4
    .quad cam_on, 4
    .quad cam_at, 24
    .quad _player_fly_speed, 4          ; the spectator's wheel
    .quad 0
gm_names:
    .quad Lgn0, Lgn1, Lgn2, Lgn3
.section __TEXT,__cstring,cstring_literals
Lgn0: .asciz "gameMode.survival"
Lgn1: .asciz "gameMode.creative"
Lgn2: .asciz "gameMode.adventure"
Lgn3: .asciz "gameMode.spectator"
.text
.p2align 2

; ---------------------------------------------------------------- saving

; _gm_nbt_write(NW*): into the open player compound. save.rs: only when there was another mode
FN _gm_nbt_write
    LDW 2, _gm_prev
    tbnz w2, #31, 1f
    CSTR x1, "previousPlayerGameType"
    b _nbtw_int
1:  ret

; _gm_nbt_read(const NV *player compound). After _gm_enter.
FN _gm_nbt_read
    PUSH
    sub sp, sp, #NV_SIZE
    mov x1, x0
    mov x0, sp
    CSTR x2, "previousPlayerGameType"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 1f
    mov x0, sp
    bl _nbtr_int
    cmp w0, #GM_SPECTATOR
    b.hi 1f
    ADR x9, _gm_prev
    str w0, [x9]
1:  mov sp, x29
    POP

; ---------------------------------------------------------------- what adventure allows

; Lin_set(x0 const NV *string, w1 block) -> w0 1: "id", "ns:id" or "#tag" names that block. block_in_holder_set
Lin_set:
    ENTER 272
    mov w19, w1
    add x20, sp, #10                    ; room for "minecraft:" in front
    mov x1, x20
    mov x2, #255
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov w21, #0
    ldrb w9, [x20]
    cmp w9, #'#'
    b.ne 1f
    mov w21, #1
    add x20, x20, #1
1:  mov x0, x20
    mov w1, #':'
    bl _strchr
    cbnz x0, 2f
    sub x20, x20, #10
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    str x10, [x20]
    strh w11, [x20, #8]
2:  cbnz w21, 3f
    mov x0, x20
    bl _blk_find
    cmp w0, w19
    cset w0, eq
    LEAVE
3:  mov w0, #0
    mov x1, x20
    bl _tag_find
    mov w1, w19
    bl _tag_has
    LEAVE
8:  mov w0, #0
    LEAVE

; Lnumber(cstr) -> x0, w1 1 if all of it is a decimal i64, as str::parse has it (a sign may lead)
Lnumber:
    ldrb w9, [x0]
    mov x10, #0
    mov w11, #0                         ; negative
    mov w1, #0
    cmp w9, #'-'
    cset w11, eq
    mov w12, #'+'
    ccmp w9, w12, #4, ne
    b.ne 1f
    ldrb w9, [x0, #1]!
1:  cbz w9, 9f
2:  sub w9, w9, #'0'
    cmp w9, #9
    b.hi 9f
    mov x12, #10
    smulh x13, x10, x12
    mul x10, x10, x12
    cmp x13, x10, asr #63
    b.ne 9f
    cbnz w11, 3f
    adds x10, x10, w9, uxtw
    b.vs 9f
    b 4f
3:  subs x10, x10, w9, uxtw
    b.vs 9f
4:  ldrb w9, [x0, #1]!
    cbnz w9, 2b
    mov w1, #1
9:  mov x0, x10
    ret

; Lbound(x19 const NV *compound, x20 cstr value of the state, x0 key, w1 1 = at least) -> w0 1 if it holds or is not there
Lbound:
    ENTER NV_SIZE+64
    mov w21, w1
    mov x2, x0
    mov x1, x19
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 7f
    add x0, sp, #NV_SIZE
    bl Lnumber
    cbz w1, 7f
    mov x22, x0
    mov x0, x20
    bl Lnumber
    cbz w1, 7f
    cmp x0, x22
    cset w9, ge
    cset w10, le
    cmp w21, #0
    csel w0, w9, w10, ne
    LEAVE
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; Lpredicate(x0 const NV *predicate, w1 state) -> w0 1 if it holds
Lpredicate:
    ENTER NV_SIZE*2+NI_SIZE+80
    .set P_V, 0
    .set P_E, NV_SIZE
    .set P_I, NV_SIZE*2
    .set P_K, NV_SIZE*2+NI_SIZE
    mov x23, x0
    mov w24, w1
    mov w0, w1
    bl _st_rec
    ldrh w25, [x0, #ST_BLOCK]
    ; blocks: one, a tag, or a list of them
    add x0, sp, #P_V
    mov x1, x23
    CSTR x2, "blocks"
    bl _nbtr_get
    cbz w0, 3f
    cmp w0, #TAG_LIST
    b.eq 1f
    cmp w0, #TAG_STRING
    b.ne 8f
    add x0, sp, #P_V
    mov w1, w25
    bl Lin_set
    cbz w0, 8f
    b 3f
1:  add x0, sp, #P_I
    add x1, sp, #P_V
    bl _nbtr_iter
2:  add x0, sp, #P_I
    add x1, sp, #P_E
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_STRING
    b.ne 2b
    add x0, sp, #P_E
    mov w1, w25
    bl Lin_set
    cbz w0, 2b
3:  ; state: every property named is there and has that value or lies between
    add x0, sp, #P_V
    mov x1, x23
    CSTR x2, "state"
    bl _nbtr_get
    cbz w0, 6f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #P_I
    add x1, sp, #P_V
    bl _nbtr_iter
4:  add x0, sp, #P_I
    add x1, sp, #P_E
    bl _nbtr_next
    cbz w0, 6f
    mov w26, w0
    ldr w2, [sp, #P_E+NV_KEYLEN]
    cmp w2, #79
    b.hi 8f
    add x0, sp, #P_K
    ldr x1, [sp, #P_E+NV_KEY]
    strb wzr, [x0, x2]
    bl _memcpy
    mov w0, w24
    add x1, sp, #P_K
    bl _st_get_str
    cbz x0, 8f
    mov x20, x0
    cmp w26, #TAG_STRING
    b.ne 5f
    add x0, sp, #P_E
    mov x1, x20
    bl _nbtr_is
    cbz w0, 8f
    b 4b
5:  cmp w26, #TAG_COMPOUND
    b.ne 8f
    add x19, sp, #P_E
    CSTR x0, "min"
    mov w1, #1
    bl Lbound
    cbz w0, 8f
    CSTR x0, "max"
    mov w1, #0
    bl Lbound
    cbnz w0, 4b
    b 8f
6:  ; nbt: not compared yet, so a predicate that asks for it never holds
    add x0, sp, #P_V
    mov x1, x23
    CSTR x2, "nbt"
    bl _nbtr_get
    cbnz w0, 8f
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lallows(const SK*, x1 component, w2 state) -> w0 1 if one predicate of the component holds. adventure_predicate_at
Lallows:
    ENTER NV_SIZE*2+NI_SIZE
    mov w19, w2
    mov x20, x1
    cbz x0, 8f
    mov x21, x0
    bl _item_empty
    cbnz w0, 8f
    mov x0, x21
    mov x1, x20
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    cmp w0, #TAG_LIST
    b.eq 1f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    mov w1, w19
    bl Lpredicate
    LEAVE
1:  add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_iter
2:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    add x0, sp, #NV_SIZE
    mov w1, w19
    bl Lpredicate
    cbz w0, 2b
    LEAVE
8:  mov w0, #0
    LEAVE

; _gm_can_break(const SK* in the main hand, w1 state) -> w0 1 if the player may break that block:
; !block_action_restricted, gi/game_mode.rs
FN _gm_can_break
    LDX 9, gm_pl
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_ADVENTURE
    b.lo 1f
    b.hi 2f
    mov w2, w1
    CSTR x1, "minecraft:can_break"
    b Lallows
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; _gm_can_use_state(const SK* used, w1 state clicked) -> w0 1 if that stack may be used on the block: may_use_on
FN _gm_can_use_state
    LDX 9, gm_pl
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_ADVENTURE
    b.lo 1f
    b.hi 2f
    mov w2, w1
    CSTR x1, "minecraft:can_place_on"
    b Lallows
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; _gm_can_use_on(const SK* used, w1 x, w2 y, w3 z of the clicked block) -> w0
FN _gm_can_use_on
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _world_get_block
    mov w1, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _gm_can_use_state

; Lheld() -> x0 SK* in the main hand, or what _gm_item_fn makes of it
Lheld:
    LDX 9, gm_pl
    ldr w9, [x9, #PL_SLOT]
    ADR x0, _sv_inv
    ubfiz x9, x9, #5, #32
    add x0, x0, x9
    LDX 9, _gm_item_fn
    cbz x9, 1f
    br x9
1:  ret

; ---------------------------------------------------------------- what is shown

; _gm_opens(w0 state, w1 x, w2 y, w3 z) -> w0 1 for a block with a menu, 2 for a portal, 0 for others.
; block_opens_menu_at and block_interactable_for_spectator in game/items/hand.rs
FN _gm_opens
    ENTER 16
    mov w20, w0
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, gm_kind
    ldrb w21, [x10, w9, uxtw]
    cbz w21, 8f
    cmp w21, #GK_MENU
    b.lo 7f
    b.eq 6f
    cmp w21, #GK_LECTERN
    b.eq 3f
    ; a chest: not with a redstone conductor on it or on its other half
    ADR x0, _lvl_main
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _lvl_be
    cbz x0, 6f
    bl _be_blocked
    cbnz w0, 8f
    b 6f
3:  mov w0, w20
    CSTR x1, "has_book"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    cmp w9, #'t'
    b.ne 8f
6:  mov w0, #1
    LEAVE
7:  mov w0, #2
    LEAVE
8:  mov w0, #0
    LEAVE

; _gm_may_break(w0 state) -> w0 1 if the player's mode and hand allow breaking it. blockActionRestricted
FN _gm_may_break
    ENTER
    mov w19, w0
    bl _gm_mode
    cmp w0, #GM_ADVENTURE
    b.lo 7f
    b.hi 8f
    bl Lheld
    mov w1, w19
    bl _gm_can_break
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _gm_outline(const HT*, w1 state) -> w0 1 if the block in front gets an outline. block_outline_allowed
FN _gm_outline
    ENTER
    mov x19, x0
    mov w20, w1
    bl _gm_mode
    cmp w0, #GM_ADVENTURE
    b.lo 7f
    b.hi 2f
    bl Lheld
    mov x21, x0
    mov w1, w20
    bl _gm_can_break
    cbnz w0, 7f
    mov x0, x21
    mov w1, w20
    bl _gm_can_use_state
    LEAVE
2:  mov w0, w20
    ldp w1, w2, [x19, #HT_X]
    ldr w3, [x19, #HT_Z]
    bl _gm_opens
    cmp w0, #0
    cset w0, ne
    LEAVE
7:  mov w0, #1
    LEAVE

;
; entities with a menu, by name: MenuProvider
.section __TEXT,__const
gm_lidnames:
    .asciz "minecraft:chest_minecart"
    .asciz "minecraft:hopper_minecart"
    .asciz "minecraft:oak_chest_boat"
    .asciz "minecraft:spruce_chest_boat"
    .asciz "minecraft:birch_chest_boat"
    .asciz "minecraft:jungle_chest_boat"
    .asciz "minecraft:acacia_chest_boat"
    .asciz "minecraft:cherry_chest_boat"
    .asciz "minecraft:dark_oak_chest_boat"
    .asciz "minecraft:pale_oak_chest_boat"
    .asciz "minecraft:mangrove_chest_boat"
    .asciz "minecraft:bamboo_chest_raft"
    .byte 0
.text
.p2align 2
.zerofill __DATA,__bss,gm_lids,16*4,3   ; type + 1, 0 ends

; _gm_crosshair(const f64 eye[3], const f64 dir[3], LVL*, HT* or NULL, w4 state in front, d0 how far away it is) -> w0 1
; to draw it. A spectator sees it over what opens only. canRenderCrosshairForSpectator
FN _gm_crosshair
    ENTER 16
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    bl _gm_spectator
    cbz w0, 7f
    LDX 0, gm_pl
    bl _combat_reach
    fmin d0, d0, d8
    mov x0, x21
    mov x1, x19
    mov x2, x20
    mov x3, sp
    bl _combat_pick
    cbz w0, 2f
    ldr x9, [sp]
    ldr w9, [x9, #EN_TYPE]
    add w9, w9, #1
    ADR x10, gm_lids
1:  ldr w11, [x10], #4
    cbz w11, 8f
    cmp w11, w9
    b.ne 1b
    b 7f
2:  cbz x22, 8f
    mov w0, w23
    ldp w1, w2, [x22, #HT_X]
    ldr w3, [x22, #HT_Z]
    bl _gm_opens
    cmp w0, #0
    cset w0, ne
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _gm_wheel(w0 steps, up positive): a spectator's flying speed. clamp(speed + steps*0.005, 0, 0.2),
; crates/horizon-client-input/src/mouse.rs spectator_flying_speed
FN _gm_wheel
    scvtf s0, w0
    MOV32 w9, 0x3ba3d70a                ; 0.005
    fmov s1, w9
    fmul s0, s0, s1
    ADR x9, _player_fly_speed
    ldr s1, [x9]
    fadd s0, s1, s0
    movi d1, #0
    fmax s0, s0, s1
    MOV32 w10, 0x3e4ccccd               ; 0.2
    fmov s1, w10
    fmin s0, s0, s1
    str s0, [x9]
    ret

; ---------------------------------------------------------------- keys and options

; Options are found by name once.
.set KO_MOD, 0
.set KO_OVERLAY, 1
.set KO_SPECTATE, 2
.set KO_SWITCH, 3
.set KO_MENU, 4
.set KO_HOTBAR, 5                       ; to 13
.set KO_N, 14
.section __DATA,__const
.p2align 3
gm_keynames:
    .quad Lko0, Lko1, Lko2, Lko3, Lko4, Lko5, Lko6, Lko7, Lko8, Lko9, Lko10, Lko11, Lko12, Lko13
.section __TEXT,__cstring,cstring_literals
Lko0: .asciz "key_key.debug.modifier"
Lko1: .asciz "key_key.debug.overlay"
Lko2: .asciz "key_key.debug.spectate"
Lko3: .asciz "key_key.debug.switchGameMode"
Lko4: .asciz "key_key.spectatorHotbar"
Lko5: .asciz "key_key.hotbar.1"
Lko6: .asciz "key_key.hotbar.2"
Lko7: .asciz "key_key.hotbar.3"
Lko8: .asciz "key_key.hotbar.4"
Lko9: .asciz "key_key.hotbar.5"
Lko10: .asciz "key_key.hotbar.6"
Lko11: .asciz "key_key.hotbar.7"
Lko12: .asciz "key_key.hotbar.8"
Lko13: .asciz "key_key.hotbar.9"
.text
.p2align 2
.zerofill __DATA,__bss,gm_keyidx,4*KO_N,3   ; option number + 1, 0 = not looked up yet

; Lopt(w0 KO_*) -> w1 its option number or -1, x0 OPT* or 0
Lopt:
    ENTER
    ADR x19, gm_keyidx
    add x19, x19, w0, uxtw #2
    ldr w1, [x19]
    cbnz w1, 1f
    ADR x9, gm_keynames
    ldr x0, [x9, w0, uxtw #3]
    bl _opt_find
    add w1, w0, #1
    cbz w1, 1f                          ; -1: asked again next time
    str w1, [x19]
1:  sub w1, w1, #1
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    LEAVE

; Lbind(x0 const IS*, w1 KO_*) -> w0 1 while it is held, w1 1 when it went down, w2 its code or -1. As _cl_bind
Lbind:
    ENTER
    mov x19, x0
    mov w0, w1
    bl Lopt
    cbz x0, 8f
    tbnz w1, #31, 8f
    bl _opt_key
    mov w9, w0
    tbnz w9, #31, 8f
    cmp w9, #256
    b.hs 1f
    lsr w10, w9, #3
    and w11, w9, #7
    add x12, x19, #IS_KEYS
    ldrb w0, [x12, w10, uxtw]
    add x12, x19, #IS_PRESSED
    ldrb w1, [x12, w10, uxtw]
    b 2f
1:  and w11, w9, #31
    ldp w0, w1, [x19, #IS_BUTTONS]
2:  lsr w0, w0, w11
    lsr w1, w1, w11
    and w0, w0, #1
    and w1, w1, #1
    mov w2, w9
    LEAVE
8:  mov w0, #0
    mov w1, #0
    mov w2, #-1
    LEAVE

; Ltake(x19 IS*, w2 a code of Lbind): its press goes no further, also when nothing came of it: with F3 held, F4 is never
; the key for a creeper's eyes. play_keys.rs, debug_keys.rs debug_key
Ltake:
    add x9, x19, #IS_PRESSED
    lsr w10, w2, #3
    and w11, w2, #7
    cmp w2, #256
    b.lo 1f
    add x9, x19, #IS_BUTTONS+4          ; a mouse button
    ubfx w10, w2, #3, #2
1:  ldrb w12, [x9, w10, uxtw]
    mov w13, #1
    lsl w13, w13, w11
    bic w12, w12, w13
    strb w12, [x9, w10, uxtw]
    ret

; Llabel(x0 out[64], w1 KO_*): what stands on the key. keybinds.rs display_name
Llabel:
    ENTER
    mov x19, x0
    strb wzr, [x19]
    mov w0, w1
    bl Lopt
    cbz x0, 9f
    tbnz w1, #31, 9f
    bl _opt_s
    mov x20, x0
    cbz x0, 9f
    bl _gui_tr_or0
    cbnz x0, 3f
    mov x0, x20
    mov w1, #'.'
    bl _strrchr
    cmp x0, #0
    csinc x0, x20, x0, eq
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    sub w11, w9, #'a'
    cmp w11, #26
    ccmp w10, #0, #0, lo
    b.ne 3f
    sub w9, w9, #32                     ; one letter: a capital
    strh w9, [x19]
    b 9f
3:  mov x1, x0
    mov x0, x19
    mov x2, #64
    bl _strlcpy
9:  LEAVE

; Ldebug(cstr key): "[Debug]: " and the translated line in the chat. debug_keys.rs debug_translated: yellow, bold prefix
Ldebug:
    ENTER 32+288
    bl _gui_tr
    mov x19, x0
    CSTR x0, "debug.prefix"
    bl _gui_tr
    stp x0, x19, [sp]
    add x0, sp, #32
    mov x1, #288
    CSTR x2, "\302\247e\302\247l%s\302\247r %s"
    bl _snprintf
    add x0, sp, #32
    mov w1, #1
    bl Lchat
    LEAVE

.globl _gm_switching
.zerofill __DATA,__common,_gm_switching,4,2 ; 1 while the switcher is open: no grabbed mouse, no moving. The world runs.
.zerofill __DATA,__bss,sw_mode,4,2      ; the picked one
.zerofill __DATA,__bss,sw_seen,4,2      ; frames drawn; from the second on the mouse's place is known
.zerofill __DATA,__bss,sw_first,16,3    ; i32 known, x, y
.zerofill __DATA,__bss,mod_down,4,2
.zerofill __DATA,__bss,mod_used,4,2

; _gm_keys(const IS*, w1 1 = a screen is open) -> w0 1: F3 turns the debug overlay on or off, w1 1: nothing else may
; read this frame's keys (a screen or the switcher is open, or was just closed).
; debug_keys.rs key_press; gi/debug_keys.rs debug_key, debug_action
FN _gm_keys
    ENTER
    mov x19, x0
    mov w20, w1                         ; a screen
    ADR x9, _gm_switching
    ldr w21, [x9]                       ; was it open
    mov w22, #0                         ; overlay
    ldr w9, [x19, #IS_FOCUS]
    cbnz w9, 1f
    ; without the window's focus nothing is held. The switcher stays, as any screen.
    ADR x9, mod_down
    str wzr, [x9]
    ADR x9, mod_used
    str wzr, [x9]
    b 8f
1:  mov x0, x19
    mov w1, #KO_MOD
    bl Lbind
    mov w23, w0                         ; held
    mov w24, w1                         ; went down
    mov w25, w2                         ; its key
    mov x0, x19
    mov w1, #KO_OVERLAY
    bl Lbind
    cmp w2, w25
    cset w26, eq                        ; one key for both
    cbnz w26, 2f
    mov w22, w1                         ; a key of its own works at once
2:  ADR x9, mod_down
    ldr w27, [x9]                       ; held before
    str w23, [x9]
    cbz w24, 3f
    ADR x9, mod_used
    str wzr, [x9]
3:  orr w28, w23, w24
    orr w28, w28, w27                   ; held at some time in this frame
    cbnz w21, 5f
    cbz w28, 6f
    cbnz w20, 6f                        ; screens keep their keys
    mov x0, x19
    mov w1, #KO_SPECTATE
    bl Lbind
    cbz w1, 4f
    bl Ltake
    bl Lused
    bl Lspectate
4:  mov x0, x19
    mov w1, #KO_SWITCH
    bl Lbind
    cbz w1, 6f
    bl Ltake
    bl Lused
    bl Lsw_open
    b 6f
5:  ; the open switcher takes every key
    mov x0, x19
    mov w1, #KO_SWITCH
    bl Lbind
    cbz w1, 51f
    bl Lsw_cycle
51: ldrb w9, [x19, #IS_PRESSED+(53 >> 3)]
    tbz w9, #(53 & 7), 6f               ; Escape
    bl Lsw_close
6:  ; let go
    cbnz w23, 8f
    orr w9, w27, w24
    cbz w9, 8f
    ADR x9, mod_used
    ldr w10, [x9]
    str wzr, [x9]
    cbz w26, 7f
    cbnz w10, 7f
    mov w22, #1
7:  LDW 9, _gm_switching
    cbz w9, 8f
    bl Lsw_apply
8:  LDW 9, _gm_switching
    orr w1, w20, w21
    orr w1, w1, w9
    mov w0, w22
    LEAVE

; Lused(): the modifier did something: letting it go does not toggle the overlay
Lused:
    ADR x9, mod_used
    mov w10, #1
    str w10, [x9]
    ret

; Lspectate(): F3+N. DebugAction::Spectate
Lspectate:
    PUSH
    bl _gm_allowed
    cbz w0, 8f
    bl _gm_mode
    cmp w0, #GM_SPECTATOR
    mov w0, #GM_SPECTATOR
    b.ne 1f
    LDW 9, _gm_prev
    cmp w9, #0
    mov w10, #GM_CREATIVE
    csel w0, w9, w10, ge
1:  bl _gm_request
    POP
8:  CSTR x0, "debug.creative_spectator.error"
    bl Ldebug
    POP

; _gm_refuse(cstr key): its line in red over the hotbar
FN _gm_refuse
    ENTER 16+256
    bl _gui_tr
    str x0, [sp]
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "\302\247c%s"
    bl _snprintf
    add x0, sp, #16
    LDX 9, _gm_action_fn
    cbz x9, 1f
    blr x9
    LEAVE
1:  bl _ui_action
    LEAVE

; ---------------------------------------------------------------- the F3+F4 switcher

; the order on the screen: creative, survival, adventure, spectator. game_mode_switcher.rs MODES, ICONS
.section __TEXT,__const
sw_order: .byte GM_CREATIVE, GM_SURVIVAL, GM_ADVENTURE, GM_SPECTATOR
.section __DATA,__const
.p2align 3
sw_icons: .quad Lsi0, Lsi1, Lsi2, Lsi3
.section __TEXT,__cstring,cstring_literals
Lsi0: .asciz "minecraft:grass_block"
Lsi1: .asciz "minecraft:iron_sword"
Lsi2: .asciz "minecraft:buried_treasure_map"
Lsi3: .asciz "minecraft:ender_eye"
.text
.p2align 2

; Lsw_open(): F3+F4. DebugAction::SwitchGameMode, GameModeSwitcher::new
Lsw_open:
    PUSH
    bl _gm_allowed
    cbz w0, 8f
    LDX 9, gm_pl
    cbz x9, 8f
    bl _gm_mode
    cmp w0, #GM_CREATIVE
    cset w10, ne                        ; survival for the creative, creative for the others
    LDW 9, _gm_prev
    cmp w9, #0
    csel w9, w9, w10, ge
    ADR x10, sw_mode
    str w9, [x10]
    ADR x10, _gm_switching
    mov w9, #1
    str w9, [x10]
    ADR x10, sw_seen
    str wzr, [x10]
    ADR x10, sw_first
    str wzr, [x10]
    POP
8:  CSTR x0, "debug.gamemodes.error"
    bl Ldebug
    POP

; Lsw_cycle(): the next one; the mouse counts again after it has moved
Lsw_cycle:
    ADR x9, sw_mode
    ldr w10, [x9]
    ADR x11, sw_order
    mov w12, #0
1:  ldrb w13, [x11, w12, uxtw]
    add w12, w12, #1
    cmp w13, w10
    b.ne 1b
    and w12, w12, #3
    ldrb w10, [x11, w12, uxtw]
    str w10, [x9]
    ADR x9, sw_first
    str wzr, [x9]
    ret

; Lsw_close(): away, without a change
Lsw_close:
    ADR x9, _gm_switching
    str wzr, [x9]
    ret

; Lsw_apply(): away, and the picked mode it is
Lsw_apply:
    PUSH
    bl Lsw_close
    bl _gm_allowed
    cbz w0, 9f
    bl _gm_mode
    LDW 9, sw_mode
    cmp w0, w9
    b.eq 9f
    mov w0, w9
    bl _gm_request
9:  POP

; _gm_sw_hover(w0 width, w1 height, w2 x, w3 y) -> w0 the picked mode. Slots of 26 pixels, 31 apart.
; GameModeSwitcher::hover
FN _gm_sw_hover
    ADR x9, sw_first
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cbnz w10, 1f
    mov w10, #1
    stp w10, w2, [x9]
    str w3, [x9, #8]
    b 9f
1:  cmp w11, w2
    ccmp w12, w3, #0, eq
    b.eq 9f
    lsr w10, w1, #1
    sub w10, w10, #31
    sub w10, w3, w10
    cmp w10, #26
    b.hs 9f
    lsr w10, w0, #1
    sub w10, w10, #59
    sub w10, w2, w10                    ; from the first slot's left edge
    tbnz w10, #31, 9f
    mov w11, #31
    udiv w12, w10, w11
    msub w10, w12, w11, w10
    cmp w12, #4
    b.hs 9f
    cmp w10, #26
    b.hs 9f
    ADR x11, sw_order
    ldrb w10, [x11, w12, uxtw]
    ADR x11, sw_mode
    str w10, [x11]
9:  LDW 0, sw_mode
    ret

; Lsw_text(cstr, w1 y): in the middle, white with a shadow
Lsw_text:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _text_width
    ADR x9, _gui
    ldr w10, [x9, #GU_W]
    lsr w10, w10, #1
    sub w1, w10, w0, lsr #1
    mov x0, x19
    mov w2, w20
    mov w3, #-1
    mov w4, #TXT_SHADOW
    bl _text_draw
    LEAVE

; Lsw_draw(): gi/gamemode_switcher.rs draw_gamemode_switcher
Lsw_draw:
    ENTER 64+256
    ADR x19, _gui
    ldp w20, w21, [x19, #GU_W]
    ADR x9, sw_seen
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cbz w10, 1f                         ; the mouse was let go in this frame: its place comes with the next
    mov w0, w20
    mov w1, w21
    ldp w2, w3, [x19, #GU_MX]
    bl _gm_sw_hover
1:  lsr w20, w20, #1                    ; the middle
    lsr w21, w21, #1
    CSTR x0, "gui/container/gamemode_switcher"
    bl _gui_tex
    sub w9, w20, #62
    scvtf s0, w9
    sub w9, w21, #58
    scvtf s1, w9
    mov w9, #125
    scvtf s2, w9
    mov w9, #75
    scvtf s3, w9
    movi d4, #0
    movi d5, #0
    fmov s6, s2
    fmov s7, s3
    mov w1, #-1
    bl _gui_part
    LDW 22, sw_mode
    ADR x9, gm_names
    ldr x0, [x9, w22, uxtw #3]
    bl _gui_tr
    sub w1, w21, #51
    bl Lsw_text
    ; "[ F4 ] Next", its key in aqua
    MOV32 w9, 0x0062a7c2                ; U+00A7 b
    str w9, [sp]
    add x0, sp, #3
    mov w1, #KO_SWITCH
    bl Llabel
    mov x0, sp
    bl _strlen
    add x9, sp, x0
    MOV32 w10, 0x0072a7c2               ; U+00A7 r
    str w10, [x9]
    ADR x9, sw_arg
    mov x10, sp
    str x10, [x9]
    CSTR x0, "debug.gamemodes.select_next"
    bl _gui_tr
    mov x2, x0
    add x0, sp, #72
    mov x1, #240
    ADR x3, sw_arg
    mov w4, #1
    bl _gui_fmt
    add x0, sp, #72
    add w1, w21, #5
    bl Lsw_text
    mov w23, #0
2:  mov w9, #31
    mul w24, w23, w9
    add w24, w24, w20
    sub w24, w24, #59                   ; x
    sub w25, w21, #31                   ; y
    CSTR x0, "gui/sprites/gamemode_switcher/slot"
    bl Lsw_box
    ADR x9, sw_order
    ldrb w9, [x9, w23, uxtw]
    cmp w9, w22
    b.ne 3f
    CSTR x0, "gui/sprites/gamemode_switcher/selection"
    bl Lsw_box
3:  ADR x9, sw_icons
    ldr x0, [x9, w23, uxtw #3]
    bl _item_find
    tbnz w0, #31, 4f
    ADR x9, sw_item
    mov w10, #1
    stp w0, w10, [x9]
    mov x0, x9
    add w1, w24, #5
    add w2, w25, #5
    bl _gui_item
4:  add w23, w23, #1
    cmp w23, #4
    b.lo 2b
    LEAVE
.zerofill __DATA,__bss,sw_arg,8,3
.zerofill __DATA,__bss,sw_item,SK_SIZE,4
; Lsw_box(cstr, w24 x, w25 y): a 26 x 26 sprite
Lsw_box:
    PUSH
    bl _gui_tex
    mov w1, w24
    mov w2, w25
    mov w3, #26
    mov w4, #26
    mov w5, #-1
    bl _gui_sprite
    POP

; ---------------------------------------------------------------- the spectator's menu

.set MOST, 1024                         ; players in the menu
.set MP_UUID, 0                         ; one of them, as when the menu opened: u64[2]
.set MP_NAME, 16                        ; cstr
.set MP_SIZE, 48
.set P_UUID, 8                          ; PI, play.s
.set P_NAME, 24
.set P_MODE, 80
.set P_LISTED, 88
; what is in a slot
.set MI_EMPTY, 0
.set MI_CLOSE, 1
.set MI_LEFT, 2
.set MI_RIGHT, 3
.set MI_PLAYERS, 4
.set MI_TEAMS, 5
.set MI_PLAYER, 6
; pages
.set MC_ROOT, 0
.set MC_PLAYERS, 1
.set MC_TEAMS, 2
.zerofill __DATA,__bss,menu,32,3
.set M_ON, 0
.set M_CAT, 4
.set M_SEL, 8                           ; slot or -1
.set M_PAGE, 12
.set M_LAST, 16                         ; i64 ms of the last use
.set M_N, 24                            ; players
.zerofill __DATA,__bss,menu_pl,MOST*MP_SIZE,4

; Lnow() -> x0 ms. Leaf
Lnow:
    ADR x9, _gui
    ldr x0, [x9, #GU_NOW]
    MOV32 w9, 1000000
    udiv x0, x0, x9
    ret

; Lcollect(ctx, PI*): a listed player who is no spectator, in the order of UUID.compareTo (signed halves). players_page
Lcollect:
    ldr w9, [x1, #P_LISTED]
    ldr w10, [x1, #P_MODE]
    cmp w9, #0
    ccmp w10, #GM_SPECTATOR, #4, ne
    b.eq 9f
    ENTER
    mov x19, x1
    ADR x20, menu
    ldr w21, [x20, #M_N]
    cmp w21, #MOST
    b.hs 8f
    ldp x10, x11, [x19, #P_UUID]
    ADR x22, menu_pl
    mov w9, #MP_SIZE
    umaddl x23, w21, w9, x22            ; the free place
1:  cmp x23, x22
    b.eq 2f
    ldp x12, x13, [x23, #-MP_SIZE]
    cmp x12, x10
    b.gt 3f
    b.lt 2f
    cmp x13, x11
    b.le 2f
3:  ldp q0, q1, [x23, #-MP_SIZE]
    ldr q2, [x23, #-MP_SIZE+32]
    stp q0, q1, [x23]
    str q2, [x23, #32]
    sub x23, x23, #MP_SIZE
    b 1b
2:  stp x10, x11, [x23]
    add w21, w21, #1
    str w21, [x20, #M_N]
    add x0, x23, #MP_NAME
    add x1, x19, #P_NAME
    mov x2, #MP_SIZE-MP_NAME
    bl _strlcpy
8:  LEAVE
9:  ret

; Lmenu_open(): the root page. In an own world there is nobody to go to.
Lmenu_open:
    PUSH
    ADR x9, menu
    mov w10, #1
    stp w10, wzr, [x9]                  ; M_ON, M_CAT
    mov w10, #-1
    stp w10, wzr, [x9, #M_SEL]
    str wzr, [x9, #M_N]
    LDX 9, _gm_remote_fn
    cbz x9, 1f
    ADR x0, Lcollect
    mov x1, #0
    bl _play_info_each
1:  POP

; Lmenu_close(): SpectatorMenu.exit
Lmenu_close:
    ADR x9, menu
    str wzr, [x9, #M_ON]
    str xzr, [x9, #M_LAST]
    ret

; _gm_item(w0 slot) -> w0 MI_*, w1 1 = usable, x2 its player. SpectatorMenu::item. Teams are not kept anywhere in this
; port, so their page has none.
FN _gm_item
    ENTER
    ADR x19, menu
    mov w20, w0
    ldp w21, w22, [x19, #M_SEL]
    mov w9, #6
    madd w23, w22, w9, w20              ; index
    ldr w9, [x19, #M_CAT]
    ldr w10, [x19, #M_N]
    mov w24, #2                         ; how many there are
    cmp w9, #MC_PLAYERS
    csel w24, w10, w24, eq
    cmp w9, #MC_TEAMS
    csel w24, wzr, w24, eq
    cmp w22, #0
    ccmp w20, #0, #0, gt
    b.eq 1f
    cmp w20, #7
    b.eq 2f
    cmp w20, #8
    b.eq 3f
    cmp w23, w24                        ; -1 is none, too
    b.hs 8f
    cmp w9, #MC_PLAYERS
    b.eq 5f
    cbz w23, 4f
    mov w0, #MI_TEAMS
    mov w1, #0
    LEAVE
4:  mov w0, #MI_PLAYERS
    cmp w10, #0
    cset w1, ne
    LEAVE
5:  ADR x9, menu_pl
    mov w10, #MP_SIZE
    umaddl x20, w23, w10, x9
    mov x0, x20
    bl _play_info
    mov w1, #1                          ; gone: as when the menu opened
    cbz x0, 6f
    ldr w9, [x0, #P_MODE]
    cmp w9, #GM_SPECTATOR
    cset w1, ne
6:  mov w0, #MI_PLAYER
    mov x2, x20
    LEAVE
1:  mov w0, #MI_LEFT
    mov w1, #1
    LEAVE
2:  mov w0, #MI_RIGHT
    cmp w23, w24
    cset w1, lo
    LEAVE
3:  mov w0, #MI_CLOSE
    mov w1, #1
    LEAVE
8:  mov w0, #MI_EMPTY
    mov w1, #0
    LEAVE

; Lselect(w0 slot): the first press picks, the second uses. SpectatorMenu::select_slot
Lselect:
    ENTER
    ADR x19, menu
    mov w20, w0
    bl _gm_item
    cbz w0, 9f
    ldr w9, [x19, #M_SEL]
    cmp w9, w20
    ccmp w1, #0, #4, eq
    b.ne 1f
    str w20, [x19, #M_SEL]
    b 9f
1:  ldr w10, [x19, #M_PAGE]
    cmp w0, #MI_CLOSE
    b.eq 2f
    cmp w0, #MI_LEFT
    b.eq 3f
    cmp w0, #MI_RIGHT
    b.eq 4f
    cmp w0, #MI_PLAYER
    b.eq 5f
    cmp w0, #MI_PLAYERS
    mov w9, #MC_PLAYERS
    mov w10, #MC_TEAMS
    csel w9, w9, w10, eq
    mov w10, #-1
    stp w9, w10, [x19, #M_CAT]
    str wzr, [x19, #M_PAGE]
    b 9f
2:  bl Lmenu_close
    b 9f
3:  sub w10, w10, #1
    str w10, [x19, #M_PAGE]
    b 9f
4:  add w10, w10, #1
    str w10, [x19, #M_PAGE]
    b 9f
5:  LDX 9, _gm_remote_fn
    cbz x9, 9f
    mov w0, #1
    mov x1, x2
    blr x9
9:  LEAVE

; _gm_hotbar(w0 slot 0-8, or -1 for the menu's own key): SpectatorGui::on_hotbar_selected, on_action_key
FN _gm_hotbar
    ENTER
    mov w20, w0
    ADR x19, menu
    bl Lnow
    str x0, [x19, #M_LAST]
    ldr w9, [x19, #M_ON]
    cbnz w9, 1f
    bl Lmenu_open
    b 9f
1:  ldr w9, [x19, #M_SEL]
    cmp w20, #0
    csel w0, w20, w9, ge
    tbnz w0, #31, 9f
    bl Lselect
9:  LEAVE

; _gm_scroll(w0 lines, up positive): in the menu the next usable slot, else the flying speed.
; play_input.rs on the wheel; SpectatorGui::on_mouse_scrolled
FN _gm_scroll
    ADR x9, menu
    ldr w10, [x9, #M_ON]
    cbz w10, _gm_wheel
    ENTER
    cbz w0, 9f
    mov x19, x9
    neg w20, w0
    ldr w21, [x19, #M_SEL]
1:  add w21, w21, w20
    cmp w21, #8
    b.hi 9f
    mov w0, w21
    bl _gm_item
    cbz w0, 1b
    cbz w1, 1b
    mov w0, w21
    bl Lselect
    bl Lnow
    str x0, [x19, #M_LAST]
9:  LEAVE

; _gm_menu_key(const IS*): the key of the menu (the middle button)
FN _gm_menu_key
    PUSH
    mov w1, #KO_MENU
    bl Lbind
    cbz w1, 1f
    mov w0, #-1
    bl _gm_hotbar
1:  POP

; _gm_alpha() -> s0 how much of the menu is there: 5 s, the last two of them fading. A faded one is closed.
; SpectatorGui::alpha, hotbar
FN _gm_alpha
    PUSH
    movi d0, #0
    ADR x10, menu
    ldr w9, [x10, #M_ON]
    cbz w9, 1f
    bl Lnow
    ldr x9, [x10, #M_LAST]
    sub x9, x9, x0
    mov w11, #5000
    add x9, x9, x11
    scvtf s0, x9
    mov w9, #2000
    scvtf s1, w9
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    fcmp s0, #0.0
    b.gt 1f
    movi d0, #0
    bl Lmenu_close
1:  POP

; Lmenu_sprite(cstr, w1 x, w2 y, w3 w, w4 h, w5 color)
Lmenu_sprite:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    mov w23, w5
    bl _gui_tex
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w22
    mov w5, w23
    bl _gui_sprite
    LEAVE

.section __DATA,__const
.p2align 3
menu_icons: .quad 0, Lmi1, Lmi2, Lmi3, Lmi4, Lmi5
menu_names: .quad 0, Lmn1, Lmn2, Lmn3, Lmn4, Lmn5
menu_prompts: .quad Lmp0, Lmp1, Lmp2
.section __TEXT,__cstring,cstring_literals
Lmi1: .asciz "gui/sprites/spectator/close"
Lmi2: .asciz "gui/sprites/spectator/scroll_left"
Lmi3: .asciz "gui/sprites/spectator/scroll_right"
Lmi4: .asciz "gui/sprites/spectator/teleport_to_player"
Lmi5: .asciz "gui/sprites/spectator/teleport_to_team"
Lmn1: .asciz "spectatorMenu.close"
Lmn2: .asciz "spectatorMenu.previous_page"
Lmn3: .asciz "spectatorMenu.next_page"
Lmn4: .asciz "spectatorMenu.teleport"
Lmn5: .asciz "spectatorMenu.team_teleport"
Lmp0: .asciz "spectatorMenu.root.prompt"
Lmp1: .asciz "spectatorMenu.teleport.prompt"
Lmp2: .asciz "spectatorMenu.team_teleport.prompt"
.text
.p2align 2

; Lmenu_draw(): SpectatorGui::hotbar and action
Lmenu_draw:
    ENTER 64
    bl _gm_alpha
    fcmp s0, #0.0
    b.le 9f
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_W]
    mov w9, #22
    scvtf s1, w9
    fmul s1, s1, s0
    scvtf s2, w20
    fsub s1, s2, s1
    fcvtms w21, s1                      ; y
    mov w9, #255
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtms w22, s0
    lsl w22, w22, #24                   ; alpha
    orr w23, w22, #0xffffff             ; white
    lsr w24, w19, #1                    ; the middle
    CSTR x0, "gui/sprites/hud/hotbar"
    sub w1, w24, #91
    mov w2, w21
    mov w3, #182
    mov w4, #22
    mov w5, w23
    bl Lmenu_sprite
    ADR x9, menu
    ldr w9, [x9, #M_SEL]
    tbnz w9, #31, 1f
    mov w10, #20
    mul w1, w9, w10
    add w1, w1, w24
    sub w1, w1, #92
    CSTR x0, "gui/sprites/hud/hotbar_selection"
    sub w2, w21, #1
    mov w3, #24
    mov w4, #23
    mov w5, w23
    bl Lmenu_sprite
1:  mov w25, #0
2:  mov w0, w25
    bl _gm_item
    cbz w0, 5f
    mov w26, w1
    mov w9, #20
    mul w27, w25, w9
    add w27, w27, w24
    sub w27, w27, #88                   ; x
    cmp w0, #MI_PLAYER
    b.eq 3f
    MOV32 w9, 0x3f3f3f                  ; 0.25
    MOV32 w10, 0xffffff
    cmp w26, #0
    csel w5, w10, w9, ne
    orr w5, w5, w22
    ADR x9, menu_icons
    ldr x0, [x9, w0, uxtw #3]
    mov w1, w27
    add w2, w21, #3
    mov w3, #16
    mov w4, #16
    bl Lmenu_sprite
    b 4f
3:  mov x0, x2                          ; a face, never dimmed
    add w1, w27, #2
    add w2, w21, #5
    mov w3, #12
    mov w4, w23
    mov w5, #1
    bl _tab_face
4:  cbz w26, 5f
    mov x0, sp
    add w1, w25, #KO_HOTBAR
    bl Llabel
    mov x0, sp
    bl _text_width
    add w1, w27, #17
    sub w1, w1, w0
    mov x0, sp
    add w2, w21, #12
    mov w3, w23
    mov w4, #TXT_SHADOW
    bl _text_draw
5:  add w25, w25, #1
    cmp w25, #9
    b.lo 2b
    ; what the picked one is, or what to do
    ADR x19, menu
    ldr w0, [x19, #M_SEL]
    bl _gm_item
    cmp w0, #MI_PLAYER
    b.eq 7f
    cbz w0, 6f
    ADR x9, menu_names
    ldr x0, [x9, w0, uxtw #3]
    b 61f
6:  ldr w9, [x19, #M_CAT]
    ADR x10, menu_prompts
    ldr x0, [x10, w9, uxtw #3]
61: bl _gui_tr
    b 71f
7:  add x0, x2, #MP_NAME
71: mov x25, x0
    bl _text_width
    mov w26, w0
    ADR x9, _gui
    ldr w10, [x9, #GU_W]
    sub w10, w10, w26
    add w10, w10, w10, lsr #31
    asr w27, w10, #1                    ; x
    sub w28, w20, #35                   ; y
    bl Lbackdrop
    lsr w9, w22, #24
    mul w0, w0, w9
    mov w9, #255
    udiv w0, w0, w9
    lsl w4, w0, #24
    cbz w4, 8f
    sub w0, w27, #2
    sub w1, w28, #2
    add w2, w26, #4
    mov w3, #13
    bl _gui_fill
8:  mov x0, x25
    mov w1, w27
    mov w2, w28
    mov w3, w23
    mov w4, #TXT_SHADOW
    bl _text_draw
9:  LEAVE

; Lbackdrop() -> w0 0-255: how dark it is behind text of the HUD. Options.getBackgroundColor(0)
Lbackdrop:
    ENTER
    ADR x9, _ui
    ldr x19, [x9, #UI_OPT]
    cbz x19, 8f
    CSTR x0, "backgroundForChatOnly"
    bl _opt_find
    tbnz w0, #31, 8f
    mov w1, w0
    mov x0, x19
    bl _opt_i
    cbnz x0, 8f
    CSTR x0, "textBackgroundOpacity"
    bl _opt_find
    tbnz w0, #31, 8f
    mov w1, w0
    mov x0, x19
    bl _opt_d
    fcvt s0, d0
    mov w9, #255
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtms w0, s0
    LEAVE
8:  mov w0, #0
    LEAVE

; _gm_draw(w0 1 = the HUD is shown): over the HUD, under the screens
FN _gm_draw
    PUSH
    cbz w0, 1f
    bl _gm_spectator
    cbz w0, 1f
    bl Lmenu_draw
1:  LDW 9, _gm_switching
    cbz w9, 2f
    bl Lsw_draw
2:  POP

; ---------------------------------------------------------------- the camera

; The view of another entity: the player is put where it is and looks as it looks, so everything that asks for the
; player's eyes sees through its eyes. ServerPlayer.setCamera and tick; game/network/lan_camera.rs, remote_camera.rs
.globl _gm_cam
.section __DATA,__data
.p2align 2
_gm_cam: .long 0                        ; network id of the watched entity, which is not drawn. 0 none
.text
.p2align 2
.zerofill __DATA,__bss,cam_on,4,2
.zerofill __DATA,__bss,cam_at,24,3      ; where the player was put

; Lcam() -> x0 the watched entity while it lives in the player's level, or 0
Lcam:
    PUSH
    LDW 9, cam_on
    mov x0, #0
    cbz w9, 9f
    LDW 0, _gm_cam
    bl _ent_by_id
    cbz x0, 9f
    ldr x9, [x0, #EN_LEVEL]
    ADR x10, _lvl_main
    cmp x9, x10
    b.ne 8f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f                             ; not of the living
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 9f
8:  mov x0, #0
9:  POP

; Lcam_off(): the player's own eyes again, where it is
Lcam_off:
    ADR x9, cam_on
    ldr w10, [x9]
    str wzr, [x9]
    ADR x9, _gm_cam
    str wzr, [x9]
    cbz w10, 1f
    LDX 9, gm_pl
    cbz x9, 1f
    MOV32 w10, 0x3fcf5c29               ; 1.62, player.s
    stp w10, w10, [x9, #PL_EYE]
1:  mov w0, #-1
    b _pfx_watch                        ; postfx.s: no colours of a creeper any more

; Lcam_put(x0 EN*): the player stands where it is
Lcam_put:
    LDX 9, gm_pl
    ldr d3, [x0, #EN_POS]
    ldp d4, d5, [x0, #EN_POS+8]
    stp d3, d4, [x9, #PL_POS]
    str d5, [x9, #PL_POS+16]
    ADR x10, cam_at
    stp d3, d4, [x10]
    str d5, [x10, #16]
    ldp d3, d4, [x0, #EN_PREV]
    ldr d5, [x0, #EN_PREV+16]
    stp d3, d4, [x9, #PL_PREV]
    str d5, [x9, #PL_PREV+16]
    stp xzr, xzr, [x9, #PL_VEL]
    str xzr, [x9, #PL_VEL+16]
    mov x11, x30
    mov x12, x9
    ldr d6, [x0, #EN_POS+8]
    bl _ent_eye_y
    mov x30, x11
    fsub d0, d0, d6
    fcvt s0, d0
    stp s0, s0, [x12, #PL_EYE]
    ret

; _gm_set_camera(EN* or 0): only for a spectator. On a server its packet decides; here a click.
FN _gm_set_camera
    ENTER
    mov x19, x0
    cbz x0, 8f
    bl _gm_spectator
    cbz w0, 9f
    ldr w9, [x19, #EN_ID]
    ADR x10, _gm_cam
    str w9, [x10]
    ADR x10, cam_on
    mov w9, #1
    str w9, [x10]
    bl Lcam
    cbz x0, 8f
    bl Lcam_put
    ldr w0, [x19, #EN_TYPE]
    bl _pfx_watch
    b 9f
8:  bl Lcam_off
9:  LEAVE

; _gm_click(const f64 eye[3], const f64 dir[3], LVL*, d0 how far away the block in front is): a spectator's left button.
; The entity in front, if near enough, is asked for or watched. play_input.rs; handleSpectatorAction
FN _gm_click
    ENTER 16
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    mov x21, x2
    LDX 0, gm_pl
    cbz x0, 9f
    bl _combat_reach
    fmin d0, d0, d8
    mov x0, x21
    mov x1, x19
    mov x2, x20
    mov x3, sp
    bl _combat_pick
    cbz w0, 9f
    ldr x1, [sp]
    LDX 9, _gm_remote_fn
    cbz x9, 1f
    mov w0, #2
    blr x9
    LEAVE
1:  mov x0, x1
    bl _gm_set_camera
9:  LEAVE

; _gm_tick(): after the entities' tick. camera_ends: it is gone or dead, the player sneaks, is no spectator or was moved
FN _gm_tick
    ENTER
    LDW 9, cam_on
    cbz w9, 9f
    LDX 19, gm_pl
    cbz x19, 8f
    bl _gm_spectator
    cbz w0, 8f
    LDX 9, _gm_remote_fn
    cbnz x9, 1f                         ; a server says itself when it ends
    ldr w9, [x19, #PL_INPUT]
    tst w9, #IN_SNEAK
    b.ne 8f
1:  ; _player_tick put the place before this tick into PL_PREV
    ADR x9, cam_at
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x19, #PL_PREV]
    ldr d5, [x19, #PL_PREV+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.ne 8f
    bl Lcam
    cbz x0, 8f
    bl Lcam_put
    b 9f
8:  bl Lcam_off
9:  LEAVE

; Lturn(s0 before, s1 now, s2 partial) -> s0: the short way round. Mth.rotLerp
Lturn:
    fsub s1, s1, s0
    mov w9, #360
    scvtf s3, w9
    fmov s4, s1
    fdiv s4, s4, s3
    frintn s4, s4
    fmul s4, s4, s3
    fsub s1, s1, s4
    fmul s1, s1, s2
    fadd s0, s0, s1
    ret

; _gm_frame(s0 partial tick): before the frame's camera is worked out: the player looks as the watched entity does.
; mob_camera_entity: the living look with their heads
FN _gm_frame
    ENTER
    fmov s8, s0
    bl _pfx_frame
    bl Lcam
    cbz x0, 9f
    LDX 19, gm_pl
    add x9, x0, #EN_YAW
    add x10, x0, #EN_PYAW
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1f
    add x9, x0, #EN_HEADYAW
    add x10, x0, #EN_PHEADYAW
1:  ldr s1, [x9]
    ldr s0, [x10]
    ldr s10, [x0, #EN_PITCH]
    ldr s9, [x0, #EN_PPITCH]
    fmov s2, s8
    bl Lturn
    str s0, [x19, #PL_YAW]
    fsub s1, s10, s9
    fmul s1, s1, s8
    fadd s1, s1, s9
    str s1, [x19, #PL_PITCH]
9:  LEAVE

; Lreset(): menu, switcher and camera away: another mode, world or life
Lreset:
    PUSH
    LDX 9, _gm_chat_fn                  ; another player's: the screen is not theirs
    cbnz x9, 1f
    bl Lmenu_close
    bl Lsw_close
1:  bl Lcam_off
    POP

; without postfx.s nothing changes the colours
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
.irp f, _pfx_watch, _pfx_frame
    .globl \f
    .weak_definition \f
\f:
    ret
.endr
.text
