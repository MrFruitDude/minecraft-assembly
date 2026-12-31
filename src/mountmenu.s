; The inventory of an animal one rides: a saddle, what it wears, and the chest of donkeys, mules and llamas. Which slots
; there are, what goes in, quick moves, when it opens and closes. menu.s has the clicks, screens.s the picture.
; Ported from reference/horizon crates/horizon-client/src/game/interface/mount_menu.rs, mounts.rs, item_sync.rs.
;
; In our own world the slots point at the stacks where the animal has them, so nothing is copied and nothing can double.
; They go with the entity: mount.s tells _sv_vehicle_gone before it frees them. On a server they are remote.s's.
;   _mmenu_open(EN*) -> w0 1 when it opened: a tamed grown animal of our own world
;   _mmenu_remote(w0 server entity, w1 columns, w2 slots there is room for) -> w0 slots of the container, 0 = cannot show
;   _mmenu_lay(MN*, SK *a) -> w0 1: the slots of MK_MOUNT; a = a server's stacks, one after the other
;   _mmenu_place(MN*, const MS*, const SK*) -> w0 1 when that slot takes it
;   _mmenu_quick(MN*, w1 slot, SK *moving) -> as WM_QUICK in menu.s
;   _mmenu_changed(MN*, const MS*)
;   _mmenu_valid(w0 entity id) -> w0 1 while it may stay open
;   _mmenu_ridden() -> w0 1 when the server was asked for the inventory of what the player rides
;   _mmenu_title() -> x0 cstr
; MN_DATA for the screen: 0 columns, 1 MMF_*, 2 MMK_*, 3 entity id
; Main thread.
.set VEH_DEFS_ONLY, 1
.include "../vehicle.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.include "score.inc"

.ifndef MK_MOUNT
.set MK_MOUNT, 22
.endif
.set SLK_MOUNT, 9               ; menu.s: MS_ARG = IT_EQSLOT of what it takes
.set EQ_BODY, 5
.set EQ_SADDLE, 7
.set MMF_SADDLE, 1              ; that slot is there
.set MMF_BODY, 2
.set MMK_HORSE, 0               ; what it wears, and the background
.set MMK_LLAMA, 1
.set MMK_NAUTILUS, 2
.set MAXCOL, 17                 ; 2 + 3 * 17 + 36 slots fit in a menu

.ifndef NV_SIZE
.set NV_SIZE, 48
.set NI_SIZE, 32
.endif
.ifndef TAG_LIST
.set TAG_LIST, 9
.endif
.ifndef TAG_COMPOUND
.set TAG_COMPOUND, 10
.endif

; mm: the one that is open
.set MT_SADDLE, 0               ; SK*
.set MT_BODY, 8                 ; SK*
.set MT_CHEST, 16               ; SK*
.set MT_COLS, 24                ; u32
.set MT_FLAGS, 28               ; u32 MMF_*
.set MT_KIND, 32                ; u32 MMK_*
.set MT_ID, 36                  ; i32
.set MT_TYPE, 40                ; u32
.set MT_OWN, 44                 ; u32 1 = of our own world
.set MT_HAD, 48                 ; u32 MMF_* of the slots that are not empty
.set MT_SPEC, 56                ; its row
.set MT_SIZE, 64
.zerofill __DATA,__bss,mm,MT_SIZE,3
.zerofill __DATA,__bss,mm_none,SK_SIZE,3        ; for a slot that this animal does not have

; name, MMF_* | MMK_* << 8, key. has_mount_menu, shows_saddle, shows_body
.macro ROW name, flags
    .section __TEXT,__cstring,cstring_literals
Lmr\@: .asciz "minecraft:\name"
Lmk\@: .asciz "entity.minecraft.\name"
    .section __DATA,__const
    .quad Lmr\@, Lmk\@, \flags
.endm
.section __DATA,__const
.p2align 3
rows:
    ROW horse, MMF_SADDLE|MMF_BODY|MMK_HORSE<<8
    ROW zombie_horse, MMF_SADDLE|MMF_BODY|MMK_HORSE<<8
    ROW skeleton_horse, MMF_SADDLE|MMK_HORSE<<8
    ROW donkey, MMF_SADDLE|MMK_HORSE<<8
    ROW mule, MMF_SADDLE|MMK_HORSE<<8
    ROW camel, MMF_SADDLE|MMK_HORSE<<8
    ROW camel_husk, MMF_SADDLE|MMK_HORSE<<8
    ROW llama, MMF_BODY|MMK_LLAMA<<8
    ROW trader_llama, MMF_BODY|MMK_LLAMA<<8
    ROW nautilus, MMF_SADDLE|MMF_BODY|MMK_NAUTILUS<<8
    ROW zombie_nautilus, MMF_SADDLE|MMF_BODY|MMK_NAUTILUS<<8
    .quad 0
.text

; row(x0 EN*) -> x0 its row or 0
row:
    ENTER
    ldr w1, [x0, #EN_TYPE]
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 9f
    mov x19, x0
    ADR x20, rows
1:  ldr x1, [x20]
    cbz x1, 8f
    mov x0, x19
    bl _strcmp
    cbz w0, 2f
    add x20, x20, #24
    b 1b
2:  mov x0, x20
    b 9f
8:  mov x0, #0
9:  LEAVE

; tell(x19 EN*, x20 row, w21 columns, w22 1 = our own): fills mm
tell:
    ADR x9, mm
    ldr x10, [x20, #16]
    and w11, w10, #3
    ubfx w12, w10, #8, #8
    stp w21, w11, [x9, #MT_COLS]
    ldr w13, [x19, #EN_ID]
    stp w12, w13, [x9, #MT_KIND]
    ldr w13, [x19, #EN_TYPE]
    stp w13, w22, [x9, #MT_TYPE]
    str wzr, [x9, #MT_HAD]
    str x20, [x9, #MT_SPEC]
    ret

; open_mount_menu, open_ridden_mount_menu
FN _mmenu_open
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #256
    b.hs 8f
    ADR x10, _mount_kind
    ldr w10, [x10, w9, uxtw #2]
    tbz w10, #0, 8f                 ; mount.s MK_EQUINE
    tbz w10, #3, 8f                 ; MK_PASSIVE: P_BITS is there
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.eq 8f
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_REMOVED | EF2_BABY)
    tst w9, w10
    b.ne 8f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    mov x0, x19
    bl row
    cbz x0, 8f
    mov x20, x0
    mov w21, #0                     ; mount.s has none with a chest
    mov w22, #1
    bl tell
    mov x0, x19
    mov w1, #1
    bl _mount_saddle
    ADR x9, mm
    add x10, x19, #EN_EQUIP+4*SK_SIZE   ; mount.s: what it wears is in the chest slot
    stp x0, x10, [x9, #MT_SADDLE]
    str xzr, [x9, #MT_CHEST]
    bl had
    ldr w0, [x19, #EN_ID]
    ADR x1, mm_none
    mov w2, #0
    mov x3, #0
    bl _sv_open_vehicle
    LEAVE
8:  mov w0, #0
    LEAVE

; ClientPacketListener.handleMountScreenOpen: open_remote_mount_menu, remote_mount_columns
FN _mmenu_remote
    ENTER
    mov w21, w1
    mov w23, w2
    bl _play_ent
    cbz x0, 8f
    mov x19, x0
    bl row
    cbz x0, 8f
    mov x20, x0
    cmp w21, #0
    csel w21, w21, wzr, gt
    cmp w21, #MAXCOL
    b.hi 8f
    add w24, w21, w21, lsl #1
    add w24, w24, #2
    cmp w24, w23
    b.hi 8f
    mov w22, #0
    bl tell
    mov w0, w24
    LEAVE
8:  mov w0, #0
    LEAVE

; had(): MT_HAD as the slots are now. Leaf
had:
    ADR x9, mm
    ldp x10, x11, [x9, #MT_SADDLE]
    mov w14, #0
    ldp w12, w13, [x10, #SK_ITEM]
    cmp w13, #0
    ccmp w12, #0, #4, gt
    b.eq 1f
    orr w14, w14, #MMF_SADDLE
1:  ldp w12, w13, [x11, #SK_ITEM]
    cmp w13, #0
    ccmp w12, #0, #4, gt
    b.eq 2f
    orr w14, w14, #MMF_BODY
2:  str w14, [x9, #MT_HAD]
    ret

; HorseInventoryMenu's slots; places: mount_slot_position, inventory_slots.rs
FN _mmenu_lay
    ENTER
    mov x19, x0
    ADR x20, mm
    ldr w9, [x20, #MT_OWN]
    cbnz w9, 1f
    add x10, x1, #SK_SIZE
    stp x1, x10, [x20, #MT_SADDLE]
    add x10, x10, #SK_SIZE
    str x10, [x20, #MT_CHEST]
1:  ldp w21, w22, [x20, #MT_COLS]
    str w21, [x19, #MN_DATA]
    str w22, [x19, #MN_DATA+4]
    ldp w9, w10, [x20, #MT_KIND]
    stp w9, w10, [x19, #MN_DATA+8]
    ldr x1, [x20, #MT_SADDLE]
    mov w2, #(SLK_MOUNT | EQ_SADDLE << 8)
    mov w6, #18
    tst w22, #MMF_SADDLE
    bl 5f
    ldr x1, [x20, #MT_BODY]
    mov w2, #(SLK_MOUNT | EQ_BODY << 8)
    mov w6, #36
    tst w22, #MMF_BODY
    bl 5f
    cbz w21, 2f
    mov x0, x19
    ldr x1, [x20, #MT_CHEST]
    mov w2, #SLK_NORMAL
    mov w3, w21
    mov w4, #3
    mov w5, #80
    mov w6, #18
    bl _menu_grid
2:  mov x0, x19
    mov w1, #84
    bl _menu_player
    mov w0, #1
    LEAVE
5:  mov w5, #8                      ; one slot; eq: this animal has none there, a server counts it all the same
    b.ne 6f
    mov w2, #SLK_LOCKED
    mov w5, #-2000
    mov w6, #-2000
6:  mov x0, x19
    mov w3, #1
    mov w4, #1
    b _menu_grid

; mount_slot_rules, body_armor_fits_with
FN _mmenu_place
    ENTER
    mov x19, x2
    ldrb w9, [x1, #MS_ARG]
    ldr w0, [x19, #SK_ITEM]
    cmp w9, #EQ_SADDLE
    b.ne 1f
    bl itemname
    CSTR x1, "minecraft:saddle"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
1:  mov x0, x19
    bl _item_eqslot
    cmp w0, #EQ_BODY
    b.ne 8f
    mov x0, x19
    bl allowed
    LEAVE
8:  mov w0, #0
    LEAVE

; itemname(w0 item) -> x0 cstr
itemname:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    ldp x29, x30, [sp], #16
    ret

; wears(w0 item) -> w0 MMK_* of who wears it from the start, or -1. The defaults of the items: entity type tags
; can_wear_horse_armor, can_wear_nautilus_armor and the two llamas
wears:
    ENTER
    bl itemname
    mov x19, x0
    CSTR x1, "_horse_armor"
    bl _strstr
    cbnz x0, 1f
    mov x0, x19
    CSTR x1, "_carpet"
    bl _strstr
    cbnz x0, 2f
    mov x0, x19
    CSTR x1, "_nautilus_armor"
    bl _strstr
    cmp x0, #0
    mov w0, #MMK_NAUTILUS
    csinv w0, w0, wzr, ne
    LEAVE
1:  mov w0, #MMK_HORSE
    LEAVE
2:  mov w0, #MMK_LLAMA
    LEAVE

; allowed(x0 SK* for the body slot) -> w0 1 when the open animal may wear it: item_sync.rs equippable_allows
allowed:
    ENTER 2*NV_SIZE+NI_SIZE
    mov x19, x0
    ADR x9, mm
    ldr w20, [x9, #MT_TYPE]
    CSTR x1, "minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 5f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "allowed_entities"
    bl _nbtr_get
    cbz w0, 7f                      ; anybody
    cmp w0, #TAG_LIST
    b.eq 1f
    add x0, sp, #NV_SIZE
    bl means
    LEAVE
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_iter
2:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    bl means
    cbz w0, 2b
    LEAVE
5:  ldr w0, [x19, #SK_ITEM]
    bl wears
    ADR x9, mm
    ldr w10, [x9, #MT_KIND]
    cmp w0, w10
    cset w0, eq
    LEAVE
7:  mov w0, #1
9:  LEAVE

; means(const NV*, w20 entity type) -> w0 1: this id, or #tag, is that type. w20 is the caller's
means:
    ENTER 128
    add x19, sp, #16                ; room for the namespace
    mov x1, x19
    mov x2, #112
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    ldrb w22, [x19]
    cmp w22, #'#'
    cinc x19, x19, eq
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    sub x19, x19, #10
    MOV64 x9, 0x66617263656e696d    ; "minecraf"
    str x9, [x19]
    mov w9, #0x3a74                 ; "t:"
    strh w9, [x19, #8]
1:  cmp w22, #'#'
    b.ne 2f
    mov w0, #2                      ; entity types
    mov x1, x19
    bl _tag_find
    mov w1, w20
    bl _tag_has
    LEAVE
2:  mov x0, x19
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE

; AbstractMountInventoryMenu.quickMoveStack: mount_quick_move
FN _mmenu_quick
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ldr w22, [x19, #MN_NSLOTS]
    sub w23, w22, #36               ; the player's first
    cmp w20, w23
    b.hs 1f
    mov w0, #1                      ; from the animal: to the player, from the end
    mov w1, w23
    mov w2, w22
    mov w3, #1
    LEAVE
1:  mov w24, #1                     ; what it wears before the saddle
2:  add x25, x19, #MN_SLOTS
    add x25, x25, w24, uxtw #4
    ldrb w9, [x25, #MS_KIND]
    cmp w9, #SLK_MOUNT
    b.ne 3f
    ldr x9, [x25, #MS_STACK]
    ldp w10, w11, [x9, #SK_ITEM]
    cmp w11, #0
    ccmp w10, #0, #4, gt
    b.ne 3f
    mov x0, x19
    mov x1, x25
    mov x2, x21
    bl _mmenu_place
    cbz w0, 3f
    mov w0, #1
    mov w1, w24
    add w2, w24, #1
    mov w3, #0
    LEAVE
3:  subs w24, w24, #1
    b.pl 2b
    cmp w23, #2
    b.ls 4f
    mov x0, x19
    mov x1, x21
    mov w2, #2
    mov w3, w23
    mov w4, #0
    bl _menu_move_to
    cbz w0, 4f
    mov w0, #2
    LEAVE
4:  add w9, w23, #27                ; between the rows and the hotbar
    mov w1, w9
    mov w2, w22
    cmp w20, w9
    csel w1, w23, w1, hs
    csel w2, w9, w2, hs
    mov w0, #1
    mov w3, #0
    LEAVE

; mount_store: the sound of what was put on. A server plays its own
FN _mmenu_changed
    ENTER
    ADR x20, mm
    ldr w9, [x20, #MT_OWN]
    cbz w9, 9f
    ldrb w21, [x1, #MS_ARG]
    ldr x22, [x1, #MS_STACK]
    ldr w23, [x20, #MT_HAD]
    bl had
    ldr w9, [x20, #MT_HAD]
    bic w9, w9, w23
    cbz w9, 9f                      ; nothing, or one for another
    ldr w0, [x20, #MT_ID]
    bl _ent_by_id
    cbz x0, 9f
    mov x19, x0
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 9f
    mov x0, x22
    mov w1, w21
    bl sound
    tbnz w0, #31, 9f
    mov w1, w0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
9:  LEAVE

; sound(x0 SK*, w1 EQ_*) -> w0 sound or -1: item_sync.rs equip_sound, item.armor.equip_generic without one
sound:
    ENTER 2*NV_SIZE+128
    mov x19, x0
    mov w20, w1
    CSTR x1, "minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 3f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "equip_sound"
    bl _nbtr_get
    cbz w0, 6f
    cmp w0, #TAG_COMPOUND
    b.ne 1f
    mov x0, sp
    add x1, sp, #NV_SIZE
    CSTR x2, "sound_id"
    bl _nbtr_get
    cbz w0, 6f
    mov x0, sp
    b 2f
1:  add x0, sp, #NV_SIZE
2:  add x1, sp, #2*NV_SIZE
    mov x2, #128
    bl _nbtr_str
    cmp x0, #0
    b.le 6f
    add x0, sp, #2*NV_SIZE
    bl _snd_find
    LEAVE
3:  cmp w20, #EQ_SADDLE             ; the items' own
    b.eq 5f
    ldr w0, [x19, #SK_ITEM]
    bl wears
    cbz w0, 4f
    cmp w0, #MMK_LLAMA
    b.ne 6f
    CSTR x0, "minecraft:entity.llama.swag"
    b 7f
4:  CSTR x0, "minecraft:entity.horse.armor"
    b 7f
5:  CSTR x0, "minecraft:entity.horse.saddle"
    b 7f
6:  CSTR x0, "minecraft:item.armor.equip_generic"
7:  bl _snd_find
    LEAVE

; tick_mount_menu: it lives, and is no further away than one reaches and 4 blocks
FN _mmenu_valid
    ENTER
    mov w19, w0
    bl _ent_by_id
    cbz x0, 9f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    bl had                          ; a command may have changed them
    mov w0, w19
    bl _veh_menu_valid
    LEAVE
8:  mov w0, #0
9:  LEAVE

; Minecraft.handleKeybinds: isServerControlledInventory, sendOpenInventory (ServerboundPlayerCommandPacket OPEN_INVENTORY)
FN _mmenu_ridden
    ENTER
    ADR x9, _play_me
    ldr w0, [x9, #PM_VEHICLE]
    tbnz w0, #31, 8f
    bl _play_ent
    cbz x0, 8f
    mov x19, x0
    bl row
    cbnz x0, 1f
    ldr w1, [x19, #EN_TYPE]
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 8f
    mov x19, x0
    CSTR x1, "_chest_boat"
    bl _strstr
    cbnz x0, 1f
    mov x0, x19
    CSTR x1, "_chest_raft"
    bl _strstr
    cbz x0, 8f
1:  mov w0, #5                      ; OPEN_INVENTORY
    mov w1, #0
    bl _play_command
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; the animal's own name, or its kind's. draw_mount_background
FN _mmenu_title
    ENTER
    ADR x19, mm
    ldr w0, [x19, #MT_ID]
    ldr w9, [x19, #MT_OWN]
    cbz w9, 1f
    bl _ent_by_id
    cbz x0, 3f
    bl _name_get
    cbz x0, 3f
    ldr x0, [x0, #CT_TEXT]
    b 2f
1:  bl _play_ent
    cbz x0, 3f
    bl _rm_name
2:  cbnz x0, 9f
3:  ldr x9, [x19, #MT_SPEC]
    CSTR x0, ""
    cbz x9, 9f
    ldr x0, [x9, #8]
    bl _gui_tr
9:  LEAVE
