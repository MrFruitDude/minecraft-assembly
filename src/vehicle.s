; Vehicles and riding in our own worlds: boats and rafts first.
; Ported from reference/horizon crates/horizon-gameplay/src/boats.rs and
; crates/horizon-client/src/game/entities/{boats/mod.rs,boat_passengers.rs}, game/mobs/mounts.rs.
; What is missing or simpler than there: docs/PARITY-vehicle.md.
;
; Another file gets only the constants with
;     .set VEH_DEFS_ONLY, 1
;     .include "../vehicle.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.ifndef VEH_INC
.set VEH_INC, 1
.ifndef PLAYER_ID
.set PLAYER_ID, 0x7fffffff       ; the local player among the riders, as in alive.s
.endif
; ---------------------------------------------------------------- the state of a vehicle in its EN record
; EN_DATA0 is what entmodel.s draws from (its ED_D0..ED_FLAGS)
.set V_HURT, EN_DATA0           ; i32 ticks it still wobbles
.set V_HDIR, EN_DATA0+4         ; i32 1 or -1
.set V_DMG, EN_DATA0+16         ; f32
.set V_PAD, EN_DATA0+20         ; f32[2] left and right paddle
.set V_BITS, EN_DATA0+36        ; u32, bit 13 and 14: the left and right paddle is rowed
.set VB_ROWL, 13
; EN_EXTRA of a boat
.set B_DROT, EN_EXTRA           ; f32 delta_rotation
.set B_STATUS, EN_EXTRA+4       ; u32 BS_*
.set B_OLD, EN_EXTRA+8          ; u32
.set B_KNOWN, EN_EXTRA+12       ; u32 it has had a status
.set B_WLEVEL, EN_EXTRA+16      ; f64 water level
.set B_LASTYD, EN_EXTRA+24      ; f64
.set B_LANDF, EN_EXTRA+32       ; f32 friction of the ground
.set B_OOC, EN_EXTRA+36         ; f32 ticks out of control
.set B_BTIME, EN_EXTRA+40       ; i32 bubble time
.set B_BFLAGS, EN_EXTRA+44      ; u32 1 above a bubble column, 2 it drags down
.set B_BMULT, EN_EXTRA+48       ; f32 wobble over bubbles: strength, angle, angle before
.set B_BANG, EN_EXTRA+52
.set B_BANGO, EN_EXTRA+56
.set B_BTICK, EN_EXTRA+60       ; i32
.set B_INPUT, EN_EXTRA+64       ; u32 BI_* of the last tick
; EN_EXTRA of a minecart
.set C_FLAGS, EN_EXTRA          ; u32 CF_*
.set C_FUEL, EN_EXTRA+4         ; i32
.set C_PUSH, EN_EXTRA+8         ; f64[3] where the furnace drives it
.set C_POWER, EN_EXTRA+32       ; f32[2] TNT: explosion_power, explosion_speed_factor
.set C_SPEEDF, EN_EXTRA+36
.set C_BLAST, EN_EXTRA+40       ; f64 with CF_BLAST: it goes off this strong after its fall
.set CF_MADE, 1                 ; these fields are set
.set CF_FLIP, 2                 ; it faces the other way
.set CF_RAILS, 4
.set CF_WATER, 16
.set CF_FIRST, 32               ; it has not had a tick yet
.set CF_OFF, 64                 ; hopper: switched off
.set CF_BLAST, 128
.set CF_SHOWN, 256              ; V_SHOW is its own, not the type's
.set V_SHOW, EN_DATA0+8         ; i32 state of the block in it, 0 = the type's, -1 = none
.set V_SHOWOFF, EN_DATA0+12     ; i32 how high it is, 0 = the type's
.set V_FUSE, EN_DATA0+20        ; i32 TNT: ticks left + 1, 0 = not lit
.set V_PTR, EN_EXTRA+72         ; what does not fit here (chest), 0 = none
.set BS_WATER, 0
.set BS_UNDER, 1
.set BS_UNDERFLOW, 2
.set BS_LAND, 3
.set BS_AIR, 4
.set BI_LEFT, 1
.set BI_RIGHT, 2
.set BI_UP, 4
.set BI_DOWN, 8
; _veh_kind: u32 per entity type
.set VK_CLASS, 255              ; VC_*
.set VC_BOAT, 1
.set VC_CART, 2
.set VK_CHEST, 1 << 8
.set VK_RAFT, 1 << 9
.set VK_HOPPER, 1 << 10
.set VK_FURNACE, 1 << 11
.set VK_TNT, 1 << 12
.set VK_SEAT, 1 << 13           ; a plain minecart
; HO: what a chest boat or a cart holds, malloc'd, at V_PTR
; What it carries: a block entity's record that is in no chunk, so that hoppers and comparators can use it
.set HO_N, BE_NITEMS            ; u32 slots
.set HO_LOOT, 100               ; (64..79 are a hopper's) u32 1 = the loot table of its loaded compound is still to be rolled
.set HO_SK, BE_ITEMS            ; SK[27]
.set HO_SIZE, HO_SK+27*32
; the part of an EN record that belongs to this file
.set E_RTRAV, 992               ; the E_TRAVEL it had before it sat down
.set E_RREADY, 1000             ; u32 veh_ticks from which on it may get in again
; _veh_ride: what the local player rides in a world of our own; all 0 on foot. For the HUD, sounds and hands
.set VR_ID, 0                   ; i32 entity id
.set VR_KIND, 4                 ; u32 its _veh_kind, 0 = a mob
.set VR_HEALTH, 8               ; f32 hearts to draw: health and most; most 0 = none
.set VR_MAXHP, 12
.set VR_JUMP, 16                ; f32 how far the jump bar is filled
.set VR_JUMPS, 20               ; u32 1 = there is a jump bar in place of the experience bar
.set VR_COOLDOWN, 24            ; i32
.set VR_TURN, 28                ; f32 degrees the vehicle turned the player's look in the last tick
.set VR_BUSY, 32                ; u32 1 = the hands are at the oars
.set VR_POSED, 36               ; i32 the vehicle that has seated the player before
.set VR_SEAT, 40                ; f64[3] where it put the player
.set VR_SIZE, 64
.endif

.ifndef VEH_DEFS_ONLY
.set AI_DEFS_ONLY, 1
.include "stats.inc"
.include "../aicore.s"
; Layouts from nbt.s
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_LONG, 4
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set XR_TNT, 16                 ; explode.s
.set XK_TNT, 0
.set XK_TNT_MINECART, 12
; cart_ids (cart.inc)
.set CI_PRIMED, 0                       ; i32 sound entity.tnt.primed
.set CI_FUEL, 4                         ; i32 tag furnace_minecart_fuel
.set CI_BLAST, 8                        ; i32 tag is_explosion
.set CI_LIT, 12                         ; i32 state of a lit furnace
.set CI_SMOKE, 16                       ; i32 particles large_smoke and smoke
.set CI_PUFF, 20
.set CI_PLAIN, 24                       ; i32 the item of a plain cart
.set CI_VILLAGER, 28                    ; i32 entity types that sit lower
.set CI_TRADER, 32
.set CI_SHULKER, 36
.set CI_GOLEM, 40
DCONSTS
.section __TEXT,__const
.p2align 3
Lbuoy:      .double 0.061538461538461535        ; 0.04 / 0.65
Lflowdown:  .double -7.0e-4
Lp101:      .double 0.101
Lnegmax:    .double -1.7976931348623157e308
Lpoint2:    .double 0.2
Lspread:    .double 0.11485000171139836
.text

.set MAX_VBOX, 768                              ; boxes one move looks at: blocks, then entities
.set MAX_NEAR, 64
.zerofill __DATA,__bss,veh_boxes,MAX_VBOX*48,4
.zerofill __DATA,__bss,veh_near,MAX_NEAR*8,3
.zerofill __DATA,__common,_veh_kind,1024,2
.globl _veh_kind
.zerofill __DATA,__bss,veh_ready,4,2
.zerofill __DATA,__bss,veh_oldfree,8,3
.zerofill __DATA,__bss,veh_ticks,4,2            ; u32 _veh_after calls
.zerofill __DATA,__bss,veh_pending,4,2          ; u32 1 = the player file has a RootVehicle that is not in the world yet
.zerofill __DATA,__bss,veh_noboard,4,2          ; tags: cannot_be_pushed_onto_boats, can_turn_in_boats
.zerofill __DATA,__bss,veh_noturn,4,2
; by entity type: how far a rider's feet hang below its seat (f32, adults and babies), and RF_*
.zerofill __DATA,__bss,veh_hang,1024,2
.zerofill __DATA,__bss,veh_hangbaby,1024,2
.zerofill __DATA,__bss,veh_rider,1024,2
.set RF_ANIMAL, 1
.set RF_NEVER, 2                ; rides nothing
.set RF_SPIDER, 4               ; sits higher on what is no wider than itself
.set RF_CAVE, 8

; what a rider's type is: names, table, value
.section __DATA,__const
.p2align 3
.macro RIDER table, value, names
    .section __TEXT,__cstring,cstring_literals
Lrn\@: .asciz "\names"
    .section __DATA,__const
    .quad Lrn\@, \table
    .long \value, 0
.endm
.set F_07, 0x3f333333
veh_types:
    RIDER veh_hang, F_07, "zombie husk drowned frostbite zombie_villager zombified_piglin piglin piglin_brute skeleton stray bogged parched"
    RIDER veh_hang, 0x3f600000, "wither_skeleton"                       ; 0.875
    RIDER veh_hang, 0xbf000000, "ghast happy_ghast"                     ; -0.5
    RIDER veh_hang, 0xbd23d70a, "allay vex"                             ; -0.04
    RIDER veh_hang, 0x3e000000, "phantom"                               ; 0.125
    RIDER veh_hang, 0x40700000, "giant"                                 ; 3.75
    RIDER veh_hang, 0x3f19999a, "pillager vindicator evoker illusioner" ; 0.6
    RIDER veh_hangbaby, 0x3e400000, "zombie husk drowned frostbite zombified_piglin piglin" ; 0.1875
    RIDER veh_hangbaby, 0x3e000000, "zombie_villager"
    RIDER veh_rider, RF_ANIMAL, "armadillo axolotl bee camel camel_husk cat chicken cow donkey fox frog happy_ghast goat hoglin horse llama mooshroom mule nautilus ocelot panda parrot pig polar_bear rabbit sheep skeleton_horse sniffer strider trader_llama turtle wolf zombie_horse zombie_nautilus"
    RIDER veh_rider, RF_NEVER, "warden wither"
    RIDER veh_rider, RF_SPIDER, "spider"
    RIDER veh_rider, RF_CAVE, "cave_spider"
    .quad 0
.text
.zerofill __DATA,__bss,veh_lily,4,2             ; block id
.zerofill __DATA,__bss,veh_snd,16,2             ; paddle_water, paddle_land, burn, splash

; x\r = STATE* of state w\s. Clobbers x16, x17
.macro STATE r, s
    ADR x16, _ent_g
    ldr x16, [x16, #G_STATES]
    mov w17, #ST_SIZE
    umaddl \r, \s, w17, x16
.endm

; _veh_init() -> 0. After _pack_open; safe to repeat
FN _veh_init
    ENTER
    bl _mount_deaths                ; each time: the hook it goes behind may not have been there before
    ADR x9, veh_ready
    ldr w10, [x9]
    cbnz w10, 9f
    mov w10, #1
    str w10, [x9]
    bl _ent_init
    bl _mount_init
    ADR x9, _be_hold_fn             ; for the hoppers
    ADR x10, _veh_container
    str x10, [x9]
    CSTR x0, "minecraft:lily_pad"
    bl _blk_find
    ADR x9, veh_lily
    str w0, [x9]
    ADR x20, veh_snd
    CSTR x0, "minecraft:entity.boat.paddle_water"
    bl _snd_find
    str w0, [x20]
    CSTR x0, "minecraft:entity.boat.paddle_land"
    bl _snd_find
    str w0, [x20, #4]
    CSTR x0, "minecraft:entity.generic.burn"
    bl _snd_find
    str w0, [x20, #8]
    CSTR x0, "minecraft:entity.generic.splash"
    bl _snd_find
    str w0, [x20, #12]
    ADR x21, _veh_kind
    mov w19, #0
1:  CSTR x0, "minecraft:entity_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 5f
    mov x22, x0
    mov w23, #0
    CSTR x1, "_boat"
    bl _strstr
    cbnz x0, 2f
    mov x0, x22
    CSTR x1, "_raft"
    bl _strstr
    cbz x0, 3f
    mov w23, #VK_RAFT
2:  orr w23, w23, #VC_BOAT
    b 4f
3:  mov x0, x22
    CSTR x1, "minecart"
    bl _strstr
    cbz x0, 5f
    mov w23, #VC_CART
.irp i, 0,1,2,3
    mov x0, x22
.if \i == 0
    CSTR x1, "hopper_"
.elseif \i == 1
    CSTR x1, "furnace_"
.elseif \i == 2
    CSTR x1, "tnt_"
.else
    CSTR x1, ":minecart"
.endif
    bl _strstr
    mov w9, #VK_HOPPER << \i
    orr w9, w9, w23
    cmp x0, #0
    csel w23, w9, w23, ne
.endr
4:  mov x0, x22
    CSTR x1, "chest"
    bl _strstr
    cbz x0, 41f
    orr w23, w23, #VK_CHEST
41: str w23, [x21, w19, uxtw #2]
    and w9, w23, #VK_CLASS
    cmp w9, #VC_BOAT
    b.eq 42f
    mov w0, w19
    ADR x1, _veh_cart_tick
    ADR x2, _veh_hurt
    mov x3, #0
    bl _ent_register
    mov w0, w19
    ADR x1, Lcart_read
    ADR x2, Lcart_write
    mov w3, #0
    bl _entsave_register
    b 5f
42: mov w0, w19
    ADR x1, _veh_tick
    ADR x2, _veh_hurt
    mov x3, #0
    bl _ent_register
    mov w0, w19
    ADR x1, Lboat_read              ; what else a boat has is in the common tags, or stays as NBT
    ADR x2, Lhold_write
    mov w3, #0
    bl _entsave_register
5:  add w19, w19, #1
    cmp w19, #256
    b.lo 1b
    mov w0, #2
    CSTR x1, "minecraft:cannot_be_pushed_onto_boats"
    bl _tag_find
    ADR x9, veh_noboard
    str w0, [x9]
    mov w0, #2
    CSTR x1, "minecraft:can_turn_in_boats"
    bl _tag_find
    ADR x9, veh_noturn
    str w0, [x9]
    bl Lcart_init
    ADR x20, veh_types
7:  ldr x19, [x20]
    cbz x19, 8f
    ldp x21, x22, [x20, #8]
    add x20, x20, #24
    mov x0, x19
    mov x1, x21
    mov w2, w22
    bl Leach_name
    b 7b
8:  ADR x9, _entsave_inside_fn
    ADR x10, _veh_inside
    ADR x11, _veh_riders
    stp x10, x11, [x9]
    ADR x10, _veh_link_loaded
    str x10, [x9, #16]
    ADR x9, _ent_g
    ldr x10, [x9, #G_FREEHOOK]
    ADR x11, Lfreed
    str x11, [x9, #G_FREEHOOK]
    ADR x9, veh_oldfree
    str x10, [x9]
    ADR x9, _player_boxes_fn
    ADR x10, _veh_boxes
    str x10, [x9]
    ADR x9, _combat_skip_fn
    ADR x10, _veh_aboard
    str x10, [x9]
    ADR x9, _stat_ride_fn
    ADR x10, _veh_stat
    str x10, [x9]
9:  mov w0, #0
    LEAVE

; Leach_name(cstr "zombie husk", u32 *table, w2 value): the value for each of these entity types
Leach_name:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov w21, w2
1:  ADR x1, Lmc
    mov x0, sp
    mov x2, #10
    bl _memcpy
    add x9, sp, #10
    add x10, sp, #62
2:  ldrb w11, [x19]
    cbz w11, 3f
    add x19, x19, #1
    cmp w11, #' '
    b.eq 3f
    cmp x9, x10
    b.hs 2b
    strb w11, [x9], #1
    b 2b
3:  strb wzr, [x9]
    mov x0, sp
    bl _ent_find
    cmp w0, #256
    b.hs 4f                         ; a type this version does not have
    str w21, [x20, w0, uxtw #2]
4:  ldrb w9, [x19]
    cbnz w9, 1b
    LEAVE
.section __TEXT,__cstring,cstring_literals
Lmc: .asciz "minecraft:"
.text

; Lkind(x0 EN*) -> w0 its _veh_kind. Leaf, clobbers x16, x17
Lkind:
    ldr w16, [x0, #EN_TYPE]
    mov w0, #0
    cmp w16, #256
    b.hs 1f
    ADR x17, _veh_kind
    ldr w0, [x17, w16, uxtw #2]
1:  ret

; _veh_boat_new(EN*): the constructor's values
FN _veh_boat_new
    mov w9, #1
    str w9, [x0, #V_HDIR]
    mov w9, #BS_AIR
    str w9, [x0, #B_STATUS]
    str w9, [x0, #B_OLD]
    ret

; ---------------------------------------------------------------- the chest in a boat or a cart

; Lfreed(EN*): a record is about to be used again
Lfreed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lkind
    cbz w0, 3f
    ldr x20, [x19, #V_PTR]
    cbz x20, 3f
    str xzr, [x19, #V_PTR]
1:  ldr w9, [x20, #HO_N]
    cbz w9, 2f
    sub w9, w9, #1
    str w9, [x20, #HO_N]
    add x0, x20, #HO_SK
    add x0, x0, x9, lsl #5
    bl _item_clear
    b 1b
2:  mov x0, x20
    bl _free
3:  ADR x9, veh_oldfree
    ldr x9, [x9]
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x9, 4f
    br x9
4:  ret

; _veh_slots(EN*) -> x0 SK*, w1 how many, 0 when it holds nothing at all. The loot of a structure's cart may still be
; missing: _veh_unpack
FN _veh_slots
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lkind
    mov w20, #27
    tbnz w0, #8, 1f                 ; VK_CHEST
    mov w20, #5
    tbnz w0, #10, 1f                ; VK_HOPPER
    mov x0, #0
    mov w1, #0
    b 9f
1:  ldr x0, [x19, #V_PTR]
    cbnz x0, 2f
    mov x0, #1
    mov x1, #HO_SIZE
    bl _calloc
    cbz x0, 8f
    str w20, [x0, #HO_N]
    str x0, [x19, #V_PTR]
    mov w9, #1                      ; blockent.s: K_BOX, K_HOPPER
    mov w10, #3
    cmp w20, #27
    csel w9, w9, w10, eq
    str w9, [x0, #BE_KIND]
2:  ldr w1, [x0, #HO_N]
    add x0, x0, #HO_SK
    b 9f
8:  mov w1, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lboat_read(EN*, const NV*): a boat out of its compound
Lboat_read:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _veh_boat_new
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
; Lhold_read(EN*, const NV*): ContainerEntity.readChestVehicleSaveData: a loot table, else the items
Lhold_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl _veh_slots
    cbz w1, 9f
    mov x21, x0
    mov w22, w1
    mov x0, sp
    mov x1, x20
    CSTR x2, "LootTable"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 1f
    ldr x9, [x19, #V_PTR]
    mov w10, #1
    str w10, [x9, #HO_LOOT]
    b 9f
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "Items"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    mov x0, x21
    mov w1, w22
    mov x2, sp
    bl _items_nbt_read
9:  LEAVE

; Lhold_write(EN*, NW*): addChestVehicleSaveData. A table that has not been rolled is still in the loaded compound
Lhold_write:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    bl _veh_slots
    cbz w1, 9f
    ldr x9, [x19, #V_PTR]
    ldr w9, [x9, #HO_LOOT]
    cbnz w9, 9f
    mov x2, x0
    mov w3, w1
    mov x0, x20
    CSTR x1, "Items"
    bl _items_nbt_write
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _veh_unpack(EN*, w1 1 when the player opens it) -> as _veh_slots, with the loot in it (unpackChestVehicleLootTable)
FN _veh_unpack
    ENTER 256+NV_SIZE
    mov x19, x0
    mov w23, w1
    bl _veh_slots
    mov x21, x0
    mov w22, w1
    cbz w22, 9f
    ldr x20, [x19, #V_PTR]
    ldr w9, [x20, #HO_LOOT]
    cbz w9, 9f
    mov x0, x19
    CSTR x1, "LootTable"
    add x2, sp, #256
    bl _entsave_nbt
    cmp w0, #TAG_STRING
    b.ne 8f
    add x0, sp, #256
    mov x1, sp
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 8f
    mov x24, #0
    mov x0, x19
    CSTR x1, "LootTableSeed"
    add x2, sp, #256
    bl _entsave_nbt
    cmp w0, #TAG_LONG
    b.ne 1f
    ldr x9, [sp, #256+NV_PTR]
    ldr x24, [x9]
    rev x24, x24
1:  mov x0, sp
    mov x1, x24
    add x2, x19, #EN_POS
    mov x3, x21
    mov w4, w22
    mov w5, w23
    bl _sv_roll_loot
    cbz w0, 9f                      ; no such table: it stays as it is
8:  str wzr, [x20, #HO_LOOT]
    mov x0, x19
    CSTR x1, "LootTable"
    bl _entsave_untag
    mov x0, x19
    CSTR x1, "LootTableSeed"
    bl _entsave_untag
9:  mov x0, x21
    mov w1, w22
    LEAVE

; Lopen_hold(x19 EN*, w22 its _veh_kind) -> w0 1: its menu opens
Lopen_hold:
    ENTER 64
    mov x0, x19
    mov w1, #1
    bl _veh_unpack
    cbz w1, 9f
    mov x21, x0
    mov w23, w1
    ; its key, entity.minecraft.oak_chest_boat: one for each type that stays, _gui_tr knows them by their place
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #256
    b.hs 9f
    ADR x24, veh_titles
    add x24, x24, w9, uxtw #3
    ldr x9, [x24]
    cbnz x9, 3f
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    cbz x0, 9f
    mov x25, x0
    bl _strlen
    add x0, x0, #8
    bl _malloc
    cbz x0, 9f
    str x0, [x24]
    MOV64 x10, 0x6d2e797469746e65   ; "entity.m"
    str x10, [x0], #7
2:  ldrb w10, [x25], #1
    cmp w10, #':'
    mov w11, #'.'
    csel w10, w11, w10, eq
    strb w10, [x0], #1
    cbnz w10, 2b
3:  ldr w0, [x19, #EN_ID]
    mov x1, x21
    mov w2, w23
    ldr x3, [x24]
    bl _sv_open_vehicle
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
.zerofill __DATA,__bss,veh_titles,256*8,3

; _veh_open_own() -> w0 1 when the inventory key was for the chest of what the player rides
; (HasCustomInventoryScreen)
FN _veh_open_own
    ENTER
    ADR x9, _veh_ride
    ldp w0, w22, [x9, #VR_ID]
    cbz w0, 9f
    tst w22, #VK_CHEST
    b.ne 1f
    bl _ent_by_id
    cbz x0, 9f
    bl _mmenu_open                  ; an animal's; an untamed one leaves the player's own
    LEAVE
1:  bl _ent_by_id
    cbz x0, 9f
    mov x19, x0
    bl Lopen_hold
    LEAVE
9:  mov w0, #0
    LEAVE

; d18 += the square of how far \at is outside of \lo..\hi
.macro AWAY lo, hi, at
    fsub \lo, \lo, \at
    fsub \hi, \at, \hi
    fmaxnm \lo, \lo, \hi
    movi d19, #0
    fmaxnm \lo, \lo, d19
    fmul \lo, \lo, \lo
    fadd d18, d18, \lo
.endm
; _veh_menu_valid(w0 entity id) -> w0 1 while its menu may stay open: it is there, and no further from the player's eyes
; than they reach, and 4 blocks (isChestVehicleStillValid)
FN _veh_menu_valid
    ENTER
    bl _ent_by_id
    cbz x0, 9f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLEVEL]
    ldr x11, [x0, #EN_LEVEL]
    cmp x10, x11
    b.ne 9f
    ldr x20, [x9, #G_PLAYER]
    cbz x20, 9f
    BOXOF x0
    ldp d6, d7, [x20, #PL_POS]
    ldr d16, [x20, #PL_POS+16]
    ldr s17, [x20, #PL_EYE]
    fcvt d17, s17
    fadd d7, d7, d17
    movi d18, #0
    AWAY d0, d3, d6
    AWAY d1, d4, d7
    AWAY d2, d5, d16
    fmov d0, #7.0                   ; 3 blocks and 4
    fmov d1, #9.0
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_CREATIVE
    fcsel d0, d1, d0, eq
    fmul d0, d0, d0
    fcmp d18, d0
    cset w0, mi
    LEAVE
9:  mov w0, #0
    LEAVE

; Lspill(x19 EN*, w0 1 = only the draws, for a chest that is empty by now): Containers.dropContents at its position:
; every slot, an empty one too, picks a spot in the block; then pieces of 10 to 30 with a motion each
Lspill:
    ENTER SK_SIZE
    mov w28, w0
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    cbnz w9, 9f
    mov x0, x19
    bl _veh_slots
    mov x21, x0
    mov w22, w1
    ldr x20, [x19, #EN_LEVEL]
    add x23, x20, #LVL_RNG
1:  cbz w22, 9f
    sub w22, w22, #1
.irp i, 0,1,2
    mov x0, x23
    bl _lr_double
    fmov d1, #0.75
    fmul d0, d0, d1
    ldr d1, [x19, #EN_POS+\i*8]
    frintm d1, d1
    fadd d0, d1, d0
.if \i != 1
    fmov d1, #0.125
    fadd d0, d0, d1
.endif
    str d0, [sp, #\i*8]
.endr
    ldp d8, d9, [sp]
    ldr d10, [sp, #16]
    cbnz w28, 4f
    mov x0, x21
    bl _item_empty
    cbnz w0, 4f
    ldr w24, [x21, #SK_COUNT]
2:  cbz w24, 3f
    mov x0, x23
    mov w1, #21
    bl _lr_bound
    add w25, w0, #10
    cmp w25, w24
    csel w25, w25, w24, lo
    sub w24, w24, w25
    bl Ltriangle
    fmov d11, d0
    bl Ltriangle
    LITD d1, Lpoint2
    fadd d12, d1, d0
    bl Ltriangle
    fmov d13, d0
    ldp q0, q1, [x21]               ; a borrowed copy: _ent_drop takes its own reference
    stp q0, q1, [sp]
    str w25, [sp, #SK_COUNT]
    mov x0, x20
    mov x1, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_drop
    cbz x0, 2b
    stp d11, d12, [x0, #EN_VEL]
    str d13, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
    b 2b
3:  mov x0, x21
    bl _item_clear
4:  add x21, x21, #SK_SIZE
    b 1b
9:  LEAVE
; Ltriangle(x23 LR*) -> d0 the deviation of nextTriangle(mean, 0.1148500017...)
Ltriangle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x23
    bl _lr_double
    str d0, [sp, #16]
    mov x0, x23
    bl _lr_double
    ldr d1, [sp, #16]
    fsub d0, d1, d0
    LITD d1, Lspread
    fmul d0, d1, d0
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- boats: where it floats

; Lwater(x20 LVL*, w1 x, w2 y, w3 z) -> w0 1 water, s0 y + its height summed as f32, s1 the height,
; w1 1 for a source
Lwater:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    mov x0, x20
    bl _ent_fluid_at
    cmp w0, #1
    b.ne 8f
    LITS s2, F_8_9
    fcmp s1, s2
    cset w9, pl
    cmp w1, #0
    csel w1, w9, wzr, eq
    fmov s1, s0
    ldr w9, [sp, #16]
    scvtf s2, w9
    fadd s0, s2, s0
    mov w0, #1
    ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; Lcols(d0-d5 box): w21, w22 = x from, to; w23, w24 = z from, to (floor to ceil, the end not included). Leaf
Lcols:
    fcvtms w21, d0
    fcvtps w22, d3
    fcvtms w23, d2
    fcvtps w24, d5
    ret

; Lstatus(x19 boat, x20 LVL*) -> w0 BS_*: AbstractBoat.getStatus. Sets B_WLEVEL and B_LANDF
Lstatus:
    ENTER 64
    BOXOF x19
    STBOX sp
    bl Lcols
    ; isUnderwater
    LITD d9, Lp001
    fadd d8, d4, d9                 ; max_y
    fcvtms w27, d4
    fcvtps w28, d8
    mov w26, #0
1:  cmp w21, w22
    b.ge 5f
    mov w25, w27
2:  cmp w25, w28
    b.ge 4f
    str w23, [sp, #48]
3:  ldr w3, [sp, #48]
    cmp w3, w24
    b.ge 31f
    mov w1, w21
    mov w2, w25
    bl Lwater
    cbz w0, 32f
    fcvt d0, s0
    fcmp d8, d0
    b.pl 32f
    cbnz w1, 33f
    ldr d0, [sp, #32]
    str d0, [x19, #B_WLEVEL]
    mov w0, #BS_UNDERFLOW
    LEAVE
33: mov w26, #1
32: ldr w3, [sp, #48]
    add w3, w3, #1
    str w3, [sp, #48]
    b 3b
31: add w25, w25, #1
    b 2b
4:  add w21, w21, #1
    b 1b
5:  cbz w26, 6f
    ldr d0, [sp, #32]
    str d0, [x19, #B_WLEVEL]
    mov w0, #BS_UNDER
    LEAVE
6:  ; checkInWater
    LDBOX sp
    bl Lcols
    fmov d8, d1                     ; lo.y
    fadd d2, d1, d9
    fcvtms w27, d1
    fcvtps w28, d2
    LITD d10, Lnegmax
    mov w26, #0
1:  cmp w21, w22
    b.ge 5f
    mov w25, w27
2:  cmp w25, w28
    b.ge 4f
    str w23, [sp, #48]
3:  ldr w3, [sp, #48]
    cmp w3, w24
    b.ge 31f
    mov w1, w21
    mov w2, w25
    bl Lwater
    cbz w0, 32f
    fcvt d0, s0
    fmaxnm d10, d10, d0
    fcmp d8, d0
    csinc w26, w26, wzr, pl
32: ldr w3, [sp, #48]
    add w3, w3, #1
    str w3, [sp, #48]
    b 3b
31: add w25, w25, #1
    b 2b
4:  add w21, w21, #1
    b 1b
5:  str d10, [x19, #B_WLEVEL]
    cbz w26, 6f
    mov w0, #BS_WATER
    LEAVE
6:  bl Lground
    fcmp s0, #0.0
    b.le 7f
    str s0, [x19, #B_LANDF]
    mov w0, #BS_LAND
    LEAVE
7:  mov w0, #BS_AIR
    LEAVE

; Lground(x19 boat, x20 LVL*) -> s0: getGroundFriction, the mean friction of the blocks whose shape meets a
; slab 0.001 high under the hull. Summed in x, z, y order.
.set GR_SLAB, 0
.set GR_X, 48                   ; i32 x0 x1 y0 y1 z0 z1
Lground:
    ENTER 80
    BOXOF x19
    fmov d4, d1
    LITD d6, Lp001
    fsub d1, d1, d6
    STBOX sp, GR_SLAB
    fmov d7, #1.0
    frintm d16, d0
    fsub d16, d16, d7
    fcvtzs w9, d16
    frintp d16, d3
    fadd d16, d16, d7
    fcvtzs w10, d16
    frintm d16, d1
    fsub d16, d16, d7
    fcvtzs w11, d16
    frintp d16, d4
    fadd d16, d16, d7
    fcvtzs w12, d16
    frintm d16, d2
    fsub d16, d16, d7
    fcvtzs w13, d16
    frintp d16, d5
    fadd d16, d16, d7
    fcvtzs w14, d16
    stp w9, w10, [sp, #GR_X]
    stp w11, w12, [sp, #GR_X+8]
    stp w13, w14, [sp, #GR_X+16]
    movi d8, #0                     ; s8 the sum
    mov w28, #0                     ; how many
    mov w21, w9
1:  ldp w9, w10, [sp, #GR_X]
    cmp w21, w10
    b.ge 8f
    sub w10, w10, #1
    cmp w21, w9
    ccmp w21, w10, #4, ne
    cset w24, eq                    ; on an x edge
    ldr w22, [sp, #GR_X+16]
2:  ldp w9, w10, [sp, #GR_X+16]
    cmp w22, w10
    b.ge 7f
    sub w10, w10, #1
    cmp w22, w9
    ccmp w22, w10, #4, ne
    cinc w25, w24, eq               ; edges
    cmp w25, #2
    b.eq 6f
    ldr w23, [sp, #GR_X+8]
3:  ldp w9, w10, [sp, #GR_X+8]
    cmp w23, w10
    b.ge 6f
    cbz w25, 31f
    sub w10, w10, #1
    cmp w23, w9
    ccmp w23, w10, #4, ne
    b.eq 5f
31: mov x0, x20
    mov w1, w21
    mov w2, w23
    mov w3, w22
    bl _lvl_get
    cbz w0, 5f
    STATE x26, w0
    ldr w9, [x26, #ST_FLAGS]
    tbz w9, #0, 5f                  ; SF_COLLIDES
    ldrh w9, [x26, #ST_BLOCK]
    ADR x10, veh_lily
    ldr w10, [x10]
    cmp w9, w10
    b.eq 5f
    mov w0, w21
    mov w1, w23
    mov w2, w22
    mov x3, sp
    bl Lshape_meets
    cbz w0, 5f
    ldr s0, [x26, #ST_FRICTION]
    fadd s8, s8, s0
    add w28, w28, #1
5:  add w23, w23, #1
    b 3b
6:  add w22, w22, #1
    b 2b
7:  add w21, w21, #1
    b 1b
8:  movi d0, #0
    cbz w28, 9f
    scvtf s1, w28
    fdiv s0, s8, s1
9:  LEAVE

; Lshape_meets(x26 ST*, w0 x, w1 y, w2 z, x3 box) -> w0 1 when the collision shape shares more than 1e-7 of
; every axis with the box. Leaf
Lshape_meets:
    ADR x9, _ent_g
    ldp x12, x11, [x9, #G_SHAPES]
    ldrh w13, [x26, #ST_COLL]
    add x12, x12, w13, uxtw #3
    ldp w13, w14, [x12]
    mov w15, #48
    umaddl x11, w13, w15, x11
    scvtf d30, w0
    scvtf d31, w1
    scvtf d29, w2
    LITD d28, Leps
    mov w0, #0
    ldp d16, d17, [x3]
    ldp d18, d19, [x3, #16]
    ldp d20, d21, [x3, #32]
1:  cbz w14, 9f
    sub w14, w14, #1
    ldp d0, d1, [x11]
    ldp d2, d3, [x11, #16]
    ldp d4, d5, [x11, #32]
    add x11, x11, #48
.irp ax, 0,1,2
    .if \ax == 0
    fadd d6, d0, d30
    fadd d7, d3, d30
    fmaxnm d6, d6, d16
    fminnm d7, d7, d19
    .elseif \ax == 1
    fadd d6, d1, d31
    fadd d7, d4, d31
    fmaxnm d6, d6, d17
    fminnm d7, d7, d20
    .else
    fadd d6, d2, d29
    fadd d7, d5, d29
    fmaxnm d6, d6, d18
    fminnm d7, d7, d21
    .endif
    fsub d7, d7, d6
    fcmp d7, d28
    b.le 1b
.endr
    mov w0, #1
9:  ret

; Labove(x19 boat, x20 LVL*) -> s0: getWaterLevelAbove
Labove:
    ENTER
    BOXOF x19
    bl Lcols
    fcvtms w25, d4
    ldr d6, [x19, #B_LASTYD]
    fsub d6, d4, d6
    fcvtps w26, d6
    mov w28, w21
1:  cmp w25, w26
    b.ge 8f
    movi d8, #0
    mov w21, w28
2:  cmp w21, w22
    b.ge 5f
    mov w27, w23
3:  cmp w27, w24
    b.ge 4f
    mov w1, w21
    mov w2, w25
    mov w3, w27
    bl Lwater
    cbz w0, 31f
    fmaxnm s8, s8, s1
31: fmov s1, #1.0
    fcmp s8, s1
    b.ge 6f                         ; the row is full: the next one
    add w27, w27, #1
    b 3b
4:  add w21, w21, #1
    b 2b
5:  scvtf s0, w25
    fadd s0, s0, s8
    LEAVE
6:  add w25, w25, #1
    b 1b
8:  sxtw x9, w26
    add x9, x9, #1
    scvtf s0, x9
    LEAVE

; ---------------------------------------------------------------- what stops a boat

; Lobstacles(x19 vehicle, x20 LVL*, x0 double *out, w1 cap, x2 area[6]) -> w0 n boxes: other boats and carts,
; living things that can be pushed and the player, but nobody who sits in it (boat_obstacles)
Lobstacles:
    ENTER
    mov x21, x0
    mov w22, w1
    mov x23, x2
    mov w24, #0
    mov x0, x20
    mov x1, x23
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    mov w25, w0
    ADR x26, veh_near
1:  cbz w25, 5f
    cmp w24, w22
    b.hs 9f
    sub w25, w25, #1
    ldr x27, [x26], #8
    cmp x27, x19
    b.eq 1b
    ldr w9, [x27, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    mov x0, x27
    bl Lkind
    cbnz w0, 2f
    mov x0, x27
    bl Lpushable
    cbz w0, 1b
2:  mov x0, x27
    bl _veh_root
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 1b
    BOXOF x27
    STBOX x21
    add x21, x21, #48
    add w24, w24, #1
    b 1b
5:  cmp w24, w22
    b.hs 9f
    mov w0, #0
    bl Lplayer_out
    cbz w0, 9f
    STBOX x21
    MISS x21, x23, 9f
    add w24, w24, #1
9:  mov w0, w24
    LEAVE

; Lpushable(EN*) -> w0: LivingEntity.isPushable. Leaf
Lpushable:
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    ldr w9, [x0, #E_PF]
    tst w9, #PF_ONCLIMB
    b.ne 8f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x0, #EN_TYPE]
    ldr w9, [x9, w10, uxtw #2]
    tst w9, #TB_BAT
    b.ne 8f
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- the move of a boat

; _veh_boat_move(EN*, w1 1 when the local player steers it): AbstractBoat.tick without what only a server
; does. B_INPUT holds the keys of the last tick. remote.s may call it for the boat it drives.
.set BM_WANT, 0
.set BM_MOVED, 24
.set BM_BOX, 48
.set BM_Q, 96
.set BM_FROMY, 144
FN _veh_boat_move
    ENTER 160
    mov x19, x0
    mov w28, w1
    ldr x20, [x19, #EN_LEVEL]
    bl _ent_prev
    ldr w27, [x19, #B_KNOWN]
    mov w9, #1
    str w9, [x19, #B_KNOWN]
    ldr w9, [x19, #B_STATUS]
    str w9, [x19, #B_OLD]
    bl Lstatus
    str w0, [x19, #B_STATUS]
    ; under water too long and nobody steers any more
    sub w9, w0, #BS_UNDER
    ldr s0, [x19, #B_OOC]
    fmov s1, #1.0
    fadd s0, s0, s1
    movi d1, #0
    cmp w9, #1
    fcsel s0, s0, s1, ls
    str s0, [x19, #B_OOC]
    cbz w28, 1f
    mov x0, x19
    bl _veh_wear_off
    b 2f
1:  str wzr, [x19, #B_INPUT]
    ldr w9, [x19, #V_BITS]
    and w9, w9, #~(3 << VB_ROWL)
    str w9, [x19, #V_BITS]
2:  mov x0, x19
    bl _ent_fluids
    ldr d0, [x19, #E_WATERH]
    fcmp d0, #0.0
    b.le 3f
    str xzr, [x19, #EN_FALL]

3:  ; floatBoat
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    LITD d11, Lp04
    movi d0, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    fcsel d11, d11, d0, eq
    fsub d11, d0, d11               ; vspeed
    movi d12, #0                    ; buoyancy
    ldr w21, [x19, #B_STATUS]
    cbz w27, 4f
    ldr w9, [x19, #B_OLD]
    cmp w9, #BS_AIR
    b.ne 4f
    cmp w21, #BS_LAND
    b.hs 4f
    ; it fell into water: straight up to the surface if there is room
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_HEIGHT]
    fcvt d1, s1
    fadd d0, d0, d1
    str d0, [x19, #B_WLEVEL]
    bl Labove
    ldr s1, [x19, #EN_HEIGHT]
    fsub s0, s0, s1
    fcvt d13, s0
    LITD d1, Lp101
    fadd d13, d13, d1
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    BOXAT x19, d0, d13, d2
    STBOX sp, BM_BOX
    mov x0, x20
    add x1, sp, #BM_BOX
    bl Lfree
    cbz w0, 31f
    str d13, [x19, #EN_POS+8]
    movi d9, #0
31: str wzr, [x19, #B_STATUS]       ; BS_WATER
    b 6f
4:  LITS s13, F_0_9                 ; inv_friction
    cbz w21, 41f
    cmp w21, #BS_UNDERFLOW
    b.lo 42f
    b.eq 43f
    cmp w21, #BS_LAND
    b.ne 5f
    ldr s13, [x19, #B_LANDF]
    cbz w28, 5f
    fmov s0, #0.5
    fmul s0, s13, s0
    str s0, [x19, #B_LANDF]
    b 5f
41: ldr d0, [x19, #B_WLEVEL]
    ldr d1, [x19, #EN_POS+8]
    fsub d0, d0, d1
    ldr s1, [x19, #EN_HEIGHT]
    fcvt d1, s1
    fdiv d12, d0, d1
    b 5f
42: LITSD 12, 0x3c23d70a            ; 0.01
    LITS s13, 0x3ee66666            ; 0.45
    b 5f
43: LITD d11, Lflowdown
5:  fcvt d0, s13
    fmul d8, d8, d0
    fadd d9, d9, d11
    fmul d10, d10, d0
    ldr s1, [x19, #B_DROT]
    fmul s1, s1, s13
    str s1, [x19, #B_DROT]
    fcmp d12, #0.0
    b.le 6f
    LITD d0, Lbuoy
    fmul d0, d12, d0
    fadd d9, d9, d0
    fmov d0, #0.75
    fmul d9, d9, d0

6:  ; controlBoat
    cbz w28, 7f
    ldr w22, [x19, #B_INPUT]
    ldr s14, [x19, #B_DROT]
    movi d15, #0                    ; acceleration
    fmov s1, #1.0
    tbz w22, #0, 61f
    fsub s14, s14, s1
61: tbz w22, #1, 62f
    fadd s14, s14, s1
62: str s14, [x19, #B_DROT]
    tst w22, #(BI_UP | BI_DOWN)
    b.ne 63f
    eor w9, w22, w22, lsr #1        ; just one of left and right
    tbz w9, #0, 63f
    LITS s0, F_0_005
    fadd s15, s15, s0
63: ldr s0, [x19, #EN_YAW]
    fadd s14, s0, s14
    str s14, [x19, #EN_YAW]
    tbz w22, #2, 64f
    LITS s0, F_0_04
    fadd s15, s15, s0
64: tbz w22, #3, 65f
    LITS s0, F_0_005
    fsub s15, s15, s0
65: LITS s1, F_RAD
    fneg s0, s14
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s0, s15
    fcvt d0, s0
    fadd d8, d8, d0
    LITS s1, F_RAD
    fmul s0, s14, s1
    fcvt d0, s0
    bl _jm_cos
    fmul s0, s0, s15
    fcvt d0, s0
    fadd d10, d10, d0
    ; the left paddle rows for a turn to the right
    ubfx w9, w22, #1, #1
    bic w9, w9, w22
    ubfx w10, w22, #2, #1
    orr w9, w9, w10                 ; right && !left || up
    ubfx w11, w22, #1, #1
    bic w11, w22, w11
    and w11, w11, #1
    orr w11, w11, w10               ; left && !right || up
    bfi w9, w11, #1, #1
    ldr w10, [x19, #V_BITS]
    bfi w10, w9, #VB_ROWL, #2
    str w10, [x19, #V_BITS]

7:  ; Entity.move
    stp d8, d9, [x19, #EN_VEL]
    str d10, [x19, #EN_VEL+16]
    mov x0, x19
    mov x1, sp
    bl Ltake
    mov x0, x19                     ; how far to look for others: |v| + 1
    mov x1, sp
    add x2, sp, #BM_MOVED
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fmov d1, #1.0
    fadd d0, d0, d1
    bl Lcollide
    ldr d15, [x19, #EN_POS+8]       ; from
    mov x0, sp
    add x1, sp, #BM_MOVED
    bl _ent_applies
    cbz w0, 71f
    ldp d0, d1, [sp, #BM_MOVED]
    ldr d2, [sp, #BM_MOVED+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    stp d3, d4, [sp, #BM_Q]
    str d5, [sp, #BM_Q+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #EN_POS]
    str d5, [x19, #EN_POS+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fcmp d0, d1
    b.lt 71f
    mov x0, x19
    add x1, sp, #BM_Q
    bl _ent_break_fall
71: ldr d0, [sp, #BM_WANT+8]
    ldr d1, [sp, #BM_MOVED+8]
    fcmp d1, d0
    cset w23, ne                    ; vertical_collision
    fcmp d0, #0.0
    csel w24, w23, wzr, mi          ; on_ground
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w24, #1, #1
    bfi w9, w23, #3, #1
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    add x1, sp, #BM_MOVED
    bl _ent_support
    ldr d0, [x19, #EN_VEL+8]
    str d0, [x19, #B_LASTYD]
    ; checkFallDamage
    ldr d8, [x19, #EN_FALL]
    ldr d0, [x19, #EN_POS+8]
    fsub d0, d0, d15
    fsub d1, d8, d0
    fcmp d0, #0.0
    fcsel d8, d1, d8, mi
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov x0, x20
    fcvtms w1, d0
    fcvtms w2, d1
    sub w2, w2, #1
    fcvtms w3, d2
    bl _lvl_get
    STATE x9, w0
    ldrb w9, [x9, #ST_FLUID]
    movi d1, #0
    fmov d2, #0.5
    fmul d2, d8, d2
    cmp w9, #1
    fcsel d8, d1, d8, eq
    cmp w9, #2
    fcsel d8, d2, d8, eq
    cmp w24, #0
    fcsel d8, d1, d8, ne
    str d8, [x19, #EN_FALL]
    ; blocked axes stop
    mov x0, x19
    mov x1, sp
    add x2, sp, #BM_MOVED
    bl Lblocked
    cbz w23, 72f
    str xzr, [x19, #EN_VEL+8]
72: bl Lsticky
    mov x0, x19
    bl _ent_speed_factor
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    bl Lpaddles
    LEAVE

; _veh_wear_off(EN*): the wobble and the damage of a boat or cart fade. Leaf
FN _veh_wear_off
    ldr w9, [x0, #V_HURT]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    str w9, [x0, #V_HURT]
    ldr s0, [x0, #V_DMG]
    fmov s1, #1.0
    fsub s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x0, #V_DMG]
    ret

; Lfree(x0 LVL*, x1 box[6]) -> w0 1 when no block is in the box
Lfree:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    LDBOX x1
    LITD d6, Leps
    DEFLATE
    STBOX sp, 16
    add x1, sp, #16
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #64
    ret

; Ltake(EN*, double out[3]): the start of Entity.move: cobwebs and powder snow spend the speed. Leaf
Ltake:
    ldp d0, d1, [x0, #EN_VEL]
    ldr d2, [x0, #EN_VEL+16]
    add x9, x0, #E_STUCK
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fmul d6, d3, d3
    fmul d7, d4, d4
    fmul d16, d5, d5
    fadd d6, d6, d7
    fadd d6, d6, d16
    LITD d7, Leps
    fcmp d6, d7
    b.le 1f
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
1:  stp d0, d1, [x1]
    str d2, [x1, #16]
    ret

; Lcollide(EN*, want[3], moved[3], d0 how far around it others are looked for): Entity.collide without a step,
; against blocks and other entities
Lcollide:
    ENTER 96
    mov x19, x0
    mov x21, x1
    mov x22, x2
    fmov d15, d0
    ldr x20, [x19, #EN_LEVEL]
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    stp d8, d9, [x22]
    str d10, [x22, #16]
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.eq 9f
    BOXOF x19
    STBOX sp
    EXPAND d0, d3, d8, d6
    EXPAND d1, d4, d9, d6
    EXPAND d2, d5, d10, d6
    STBOX sp, 48
    mov x0, x20
    add x1, sp, #48
    ADR x2, veh_boxes
    mov w3, #MAX_VBOX-MAX_NEAR
    mov x4, #0
    bl _ent_boxes
    mov w23, w0
    LDBOX sp
    fneg d6, d15
    DEFLATE
    STBOX sp, 48
    ADR x0, veh_boxes
    mov w9, #48
    umaddl x0, w23, w9, x0
    mov w1, #MAX_NEAR
    add x2, sp, #48
    bl Lobstacles
    add w4, w23, w0
    mov x0, x22
    mov x1, sp
    mov x2, x21
    ADR x3, veh_boxes
    bl _phys_collide
9:  LEAVE

; Lblocked(EN*, want[3], moved[3]): a horizontal axis that lost 1e-5 or more stops. Leaf
Lblocked:
    LITSD 6, F_1EM5
.irp off, 0, 16
    ldr d0, [x1, #\off]
    ldr d1, [x2, #\off]
    fsub d0, d1, d0
    fabs d0, d0
    fcmp d0, d6
    b.lt 1f
    str xzr, [x0, #EN_VEL+\off]
1:
.endr
    ret

; Lsticky(x19 vehicle): powder snow and cobwebs in the boxes before and after the move, the later one counts
Lsticky:
    ENTER 64
    ldr x20, [x19, #EN_LEVEL]
    mov w28, #0
1:  add x9, x19, #EN_PREV
    add x10, x19, #EN_POS
    cmp w28, #0
    csel x9, x9, x10, eq
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    BOXAT x19, d0, d1, d2
    LITSD 6, F_1EM5
    DEFLATE
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtms w24, d3
    fcvtms w25, d4
    fcvtms w26, d5
    cbnz w28, 2f
    stp w21, w22, [sp]
    stp w23, w24, [sp, #8]
    stp w25, w26, [sp, #16]
2:  stp w22, w23, [sp, #24]
3:  cmp w21, w24
    b.gt 8f
    ldr w22, [sp, #24]
4:  cmp w22, w25
    b.gt 7f
    ldr w23, [sp, #28]
5:  cmp w23, w26
    b.gt 6f
    cbz w28, 51f                    ; the second time only the cells that are new
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    ldp w13, w14, [sp, #16]
    cmp w21, w9
    b.lt 51f
    cmp w21, w12
    b.gt 51f
    cmp w22, w10
    b.lt 51f
    cmp w22, w13
    b.gt 51f
    cmp w23, w11
    b.lt 51f
    cmp w23, w14
    b.le 55f
51: mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _ent_block
    tst w1, #(CB_COBWEB | CB_POWDER)
    b.eq 55f
    tst w1, #CB_POWDER
    b.eq 52f
    LITSD 0, F_0_9
    fmov d1, #1.5
    b 53f
52: fmov d0, #0.25
    LITSD 1, F_0_05
53: fmov d2, d0
    mov x0, x19
    bl _ent_stuck
55: add w23, w23, #1
    b 5b
6:  add w22, w22, #1
    b 4b
7:  add w21, w21, #1
    b 3b
8:  cbnz w28, 9f
    mov w28, #1
    ldp x9, x10, [x19, #EN_PREV]
    ldp x11, x12, [x19, #EN_POS]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x19, #EN_PREV+16]
    ldr x11, [x19, #EN_POS+16]
    ccmp x9, x11, #0, eq
    b.ne 1b
9:  LEAVE

; Lpaddles(x19 boat, x20 LVL*): the oars go round, with a sound at the top of each stroke
Lpaddles:
    ENTER
    mov w21, #0
1:  add x22, x19, w21, uxtw #2
    ldr w9, [x19, #V_BITS]
    add w10, w21, #VB_ROWL
    lsr w9, w9, w10
    tbnz w9, #0, 2f
    str wzr, [x22, #V_PAD]
    b 8f
2:  ldr s8, [x22, #V_PAD]
    fmov s0, s8
    LITS s1, F_TAU
    bl _fmodf
    LITS s9, 0x3f490fdb             ; pi / 4
    fcmp s0, s9
    b.hi 7f
    LITS s0, 0x3ec90fdb             ; pi / 8
    fadd s0, s8, s0
    LITS s1, F_TAU
    bl _fmodf
    fcmp s0, s9
    b.lt 7f
    ldr w9, [x19, #B_STATUS]
    cmp w9, #BS_AIR
    b.eq 7f
    cmp w9, #BS_LAND
    cset w9, eq
    ADR x10, veh_snd
    ldr w23, [x10, w9, uxtw #2]
    ; beside the hull: the view vector turned a quarter
    LITS s1, F_RAD
    ldr s0, [x19, #EN_YAW]
    fneg s0, s0
    fmul s0, s0, s1
    fcvt d10, s0
    fmov d0, d10
    bl _jm_cos
    fcvt d11, s0                    ; pitch 0: its cosine is 1
    fmov d0, d10
    bl _jm_sin
    fcvt d12, s0
    fneg d0, d11
    fneg d1, d12
    cmp w21, #1
    fcsel d11, d0, d11, eq          ; dx: -vz for the right one, else vz
    fcsel d12, d12, d1, eq          ; dz: vx, else -vx
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, F_0_4
    fmul s0, s0, s1
    LITS s1, F_0_8
    fadd s4, s1, s0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d11
    fadd d2, d2, d12
    fmov s3, #1.0
    mov x0, x20
    mov w1, w23
    tbnz w1, #31, 7f
    bl _lvl_sound
7:  LITS s0, 0x3ec90fdb
    fadd s8, s8, s0
    str s8, [x22, #V_PAD]
8:  add w21, w21, #1
    cmp w21, #2
    b.lo 1b
    LEAVE

; ---------------------------------------------------------------- who rides what

.set MAX_LINKS, 256
.set LK_VEH, 0                  ; i32 ids, in the order they got on
.set LK_RIDER, 4
.zerofill __DATA,__bss,veh_links,MAX_LINKS*8,3
.zerofill __DATA,__bss,veh_nlinks,4,2
; A level's own (dimension.s, _dim_enter): {address, bytes}, ended by 0. _veh_after lets go of whom it does not find in the level in place
.section __DATA,__const
.p2align 3
.globl _veh_level
_veh_level:
    .quad veh_links, MAX_LINKS*8
    .quad veh_nlinks, 4
    .quad veh_ticks, 4
    .quad 0
.text

; _veh_of(w0 id) -> w0 the id of what it rides, 0 nothing. Leaf
FN _veh_of
    ADR x9, veh_links
    ADR x10, veh_nlinks
    ldr w10, [x10]
1:  cbz w10, 2f
    ldp w11, w12, [x9], #8
    sub w10, w10, #1
    cmp w12, w0
    b.ne 1b
    mov w0, w11
    ret
2:  mov w0, #0
    ret

; _veh_root(EN*) -> w0 the id of the lowest vehicle under it, its own id when it rides nothing
FN _veh_root
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ldr w19, [x0, #EN_ID]
    mov w13, #8
1:  mov w0, w19
    bl _veh_of
    cbz w0, 2f
    mov w19, w0
    subs w13, w13, #1
    b.ne 1b
2:  mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _veh_count(w0 vehicle) -> w0 how many ride it, w1 1 when the player is one of them. Leaf
FN _veh_count
    ADR x9, veh_links
    ADR x10, veh_nlinks
    ldr w10, [x10]
    MOV32 w14, PLAYER_ID
    mov w13, #0
    mov w1, #0
1:  cbz w10, 2f
    ldp w11, w12, [x9], #8
    sub w10, w10, #1
    cmp w11, w0
    b.ne 1b
    add w13, w13, #1
    cmp w12, w14
    csinc w1, w1, wzr, ne
    b 1b
2:  mov w0, w13
    ret

; _veh_crowd(EN **, w1 how many, x2 the player or 0, w3 all of them) -> w0 how many of them ride nothing
FN _veh_crowd
    ENTER
    mov x19, x0
    mov w20, w1
    mov w22, w3
    cbz x2, 1f
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cmp w0, #0
    cset w9, ne
    sub w22, w22, w9
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x9, [x19, w20, uxtw #3]
    ldr w0, [x9, #EN_ID]
    bl _veh_of
    cmp w0, #0
    cset w9, ne
    sub w22, w22, w9
    b 1b
2:  mov w0, w22
    LEAVE

; _veh_link(w0 vehicle, w1 rider) -> w0 1, 0 when the table is full. The rider leaves what it rode. A player
; sits in front of everybody else.
FN _veh_link
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    mov w0, w1
    bl _veh_unlink
    ldp w0, w1, [sp, #16]
    ADR x9, veh_links
    ADR x10, veh_nlinks
    ldr w11, [x10]
    cmp w11, #MAX_LINKS
    b.hs 8f
    add w12, w11, #1
    str w12, [x10]
    MOV32 w14, PLAYER_ID
    cmp w1, w14
    b.ne 2f
    ; everything moves up by one
1:  cbz w11, 2f
    sub w11, w11, #1
    ldr x13, [x9, w11, uxtw #3]
    add w12, w11, #1
    str x13, [x9, w12, uxtw #3]
    b 1b
2:  add x9, x9, w11, uxtw #3
    stp w0, w1, [x9]
    mov w0, #1
    ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; _veh_unlink(w0 rider) -> w0 what it rode, 0 nothing. Moves nobody. Leaf
FN _veh_unlink
    ADR x9, veh_links
    ADR x10, veh_nlinks
    ldr w11, [x10]
    mov w12, #0
1:  cmp w12, w11
    b.hs 8f
    add x13, x9, w12, uxtw #3
    ldp w14, w15, [x13]
    add w12, w12, #1
    cmp w15, w0
    b.ne 1b
2:  cmp w12, w11
    b.hs 3f
    ldr x16, [x9, w12, uxtw #3]
    sub w17, w12, #1
    str x16, [x9, w17, uxtw #3]
    add w12, w12, #1
    b 2b
3:  sub w11, w11, #1
    str w11, [x10]
    mov w0, w14
    ret
8:  mov w0, #0
    ret

; Lplayer_out(w0 vehicle id or 0) -> w0 1 and d0-d5 the player's box, 0 when there is no player, it is dead, a
; spectator or rides anything. Clobbers d6, d7, d16-d18
Lplayer_out:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MOV32 w0, PLAYER_ID
    bl _veh_of
    ldp x29, x30, [sp], #16
    cbz w0, Lplayer_box
    mov w0, #0
    ret
; Lplayer_box(): the same, for one that rides too. Leaf
Lplayer_box:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLAYER]
    cbz x10, 8f
    ldr w11, [x9, #G_PFLAGS]
    tbnz w11, #0, 8f                ; EPF_SPECTATOR
    ldr x11, [x9, #G_VIT]
    cbz x11, 1f
    ldr s0, [x11, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
1:  ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    LITSD 6, F_0_6
    PLHEIGHT s7, x10
    fcvt d7, s7
    fmov d16, #0.5
    fmul d6, d6, d16
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    fsub d0, d0, d6
    fsub d2, d2, d6
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; _veh_boat_seat(EN*, w1 index, w2 count, w3 1 for an animal, d0 the rider's own offset) -> d0-d2
FN _veh_boat_seat
    mov w4, #0
; Lboat_seat: the same; w4 1 = where that was a tick ago
Lboat_seat:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    stp d10, d11, [sp, #48]
    mov x19, x0
    mov w20, w4
    fmov d8, d0
    bl Lkind
    movi d1, #0
    LITS s2, F_0_15
    tst w0, #VK_CHEST
    fcsel s1, s2, s1, ne
    cmp w2, #1
    b.ls 1f
    LITS s1, F_0_2
    LITS s2, 0xbf19999a             ; -0.6
    cmp w1, #0
    fcsel s1, s1, s2, eq
    cbz w3, 1f
    LITS s2, F_0_2
    fadd s1, s1, s2
1:  fcvt d9, s1
    ldr s0, [x19, #EN_HEIGHT]
    LITS s1, F_8_9
    fmul s1, s0, s1
    fmov s2, #3.0
    fdiv s2, s0, s2
    tst w0, #VK_RAFT
    fcsel s0, s1, s2, ne
    fcvt d10, s0
    ldr s0, [x19, #EN_YAW]
    ldr s1, [x19, #EN_PYAW]
    cmp w20, #0
    fcsel s0, s0, s1, eq
    fneg s0, s0
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d11, s0
    fmov d0, d11
    bl _jm_cos
    fcvt d0, s0
    fmul d2, d9, d0                 ; z * cos - 0 * sin
    str d2, [sp, #64]
    fmov d0, d11
    bl _jm_sin
    fcvt d0, s0
    fmul d0, d9, d0                 ; 0 * cos + z * sin
    ldr d2, [sp, #64]
    mov w9, #EN_POS
    mov w10, #EN_PREV
    cmp w20, #0
    csel w9, w9, w10, eq
    add x9, x19, x9
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fadd d0, d3, d0
    fadd d1, d4, d10
    fsub d1, d1, d8
    fadd d2, d5, d2
    ldp x19, x20, [sp, #16]
    ldp d8, d9, [sp, #32]
    ldp d10, d11, [sp, #48]
    ldp x29, x30, [sp], #80
    ret

; ---------------------------------------------------------------- mobs in a vehicle

; Lrides(w0 rider id) -> x0 EN* of a mob that is still there, or 0
Lrides:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_by_id
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    csel x0, xzr, x0, ne
1:  ldp x29, x30, [sp], #16
    ret

; Lboard(x19 vehicle, x0 mob) -> w0 1: Mob.startRiding
Lboard:
    ENTER
    mov x21, x0
    ldr w0, [x19, #EN_ID]
    ldr w1, [x21, #EN_ID]
    bl _veh_link
    cbz w0, 9f
    mov x0, x21                     ; Mob.startRiding
    mov w1, #1
    bl _lead_drop
    bl Lseat_one
    mov w0, #1
9:  LEAVE

; Lseated_travel(EN*): LivingEntity.travel of a passenger: it goes nowhere by itself. Leaf
Lseated_travel:
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    ret

; Lstands(x21 mob): it sits no longer. Leaf
Lstands:
    ldr x9, [x21, #E_TRAVEL]
    ADR x10, Lseated_travel
    cmp x9, x10
    b.ne 1f
    ldr x9, [x21, #E_RTRAV]
    str x9, [x21, #E_TRAVEL]
1:  ADR x9, veh_ticks
    ldr w9, [x9]
    add w9, w9, #60                 ; boardingCooldown
    str w9, [x21, #E_RREADY]
    ldr x9, [x21, #EN_AI]
    cbz x9, 2f
    ldr w10, [x9, #AI_FLAGS]
    bic w10, w10, #AIF_SEATED
    str w10, [x9, #AI_FLAGS]
2:  ret

; Lhang(x21 mob, x19 vehicle) -> d0 how far its feet are below the seat (riders.rs vehicle_attachment). Leaf
Lhang:
    ldr w9, [x21, #EN_TYPE]
    and w9, w9, #255
    ADR x10, veh_rider
    ldr w10, [x10, w9, uxtw #2]
    tst w10, #(RF_SPIDER | RF_CAVE)
    b.eq 2f
    ldr s1, [x19, #EN_WIDTH]
    ldr s2, [x21, #EN_WIDTH]
    fcmp s1, s2
    b.gt 2f
    LITSD 0, 0x3ea00000             ; 0.3125
    LITSD 1, 0x3e600000             ; 0.21875
    tst w10, #RF_CAVE
    fcsel d0, d1, d0, ne
    ret
2:  ldr w11, [x21, #EN_FLAGS]
    tst w11, #EF2_BABY
    ADR x10, veh_hang
    ADR x11, veh_hangbaby
    csel x10, x11, x10, ne
    ldr s0, [x10, w9, uxtw #2]
    fcvt d0, s0
    ret

; For the riders of a server (ridewire.s):
; _veh_hang(EN *mob, EN *vehicle) -> d0 as Lhang, w0 its RF_*
FN _veh_hang
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x21, [sp, #16]
    mov x21, x0
    mov x19, x1
    bl Lhang
    ldr w9, [x21, #EN_TYPE]
    and w9, w9, #255
    ADR x10, veh_rider
    ldr w0, [x10, w9, uxtw #2]
    ldp x19, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _veh_cart_seat(EN *cart, EN *mob) -> d0 how far above the cart its feet are
FN _veh_cart_seat
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x21, [sp, #16]
    mov x19, x0
    mov x21, x1
    bl Lcart_seat
    ldp x19, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lseat_one(x21 mob): positionRider and clampRotation: it is where its seat is. Nothing for the dead
Lseat_one:
    ENTER 16
    ldr w0, [x21, #EN_ID]
    bl _veh_of
    cbz w0, 9f
    mov w22, w0
    bl Lrides
    cbz x0, 9f
    mov x19, x0
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    ; its own travel rests
    ldr x9, [x21, #E_TRAVEL]
    ADR x10, Lseated_travel
    cmp x9, x10
    b.eq 1f
    str x9, [x21, #E_RTRAV]
    str x10, [x21, #E_TRAVEL]
1:  stp xzr, xzr, [x21, #EN_VEL]
    str xzr, [x21, #EN_VEL+16]
    str xzr, [x21, #EN_FALL]
    ldr w9, [x21, #EN_FLAGS]
    bic w9, w9, #EF2_GROUND
    str w9, [x21, #EN_FLAGS]
    ldr x9, [x21, #EN_AI]
    cbz x9, 2f
    ldr w10, [x9, #AI_FLAGS]
    orr w10, w10, #AIF_SEATED
    str w10, [x9, #AI_FLAGS]
    mov x0, x21
    bl _nav_stop
2:  ; which seat
    ldr w10, [x21, #EN_ID]
    ADR x9, veh_links
    mov w23, #0
3:  ldp w11, w12, [x9], #8
    cmp w12, w10
    b.eq 4f
    cmp w11, w22
    cinc w23, w23, eq
    b 3b
4:  mov w0, w22
    bl _veh_count
    mov w24, w0
    mov x0, x19
    bl Lkind
    mov w25, w0
    and w9, w0, #VK_CLASS
    cmp w9, #VC_CART
    b.ne 41f
    bl Lcart_seat                   ; nobody turns with a cart
.irp at, EN_PREV, EN_POS
    ldp d1, d2, [x19, #\at]
    ldr d3, [x19, #\at+16]
    fadd d2, d2, d0
    stp d1, d2, [x21, #\at]
    str d3, [x21, #\at+16]
.endr
    b 6f
41: cmp w9, #VC_BOAT
    b.ne 42f
    ldr w9, [x21, #EN_TYPE]
    and w9, w9, #255
    ADR x10, veh_rider
    ldr w9, [x10, w9, uxtw #2]
    and w26, w9, #RF_ANIMAL
    bl Lhang
    fmov d8, d0
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w26
    mov w4, #1
    bl Lboat_seat
    stp d0, d1, [x21, #EN_PREV]
    str d2, [x21, #EN_PREV+16]
    fmov d0, d8
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w26
    mov w4, #0
    bl Lboat_seat
    stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS+16]
    ADR x0, veh_noturn
    ldr w0, [x0]
    ldr w1, [x21, #EN_TYPE]
    bl _tag_has
    cbnz w0, 6f
    ; an animal in a full boat sits across it
    mov w9, #2
    tst w25, #VK_CHEST
    csinc w9, w9, wzr, eq
    movi d0, #0
    cmp w24, w9
    b.ne 5f
    cbz w26, 5f
    LITS s0, 0x42b40000             ; 90
    LITS s1, 0x43870000             ; 270
    ldr w9, [x21, #EN_ID]
    tst w9, #1
    fcsel s0, s1, s0, ne
5:  ldr s1, [x19, #EN_YAW]
    fadd s8, s1, s0
    ldr s1, [x19, #EN_PYAW]
    fadd s1, s1, s0
    str s8, [x21, #EN_YAW]
    str s8, [x21, #EN_BODYYAW]
    str s1, [x21, #EN_PYAW]
    str s1, [x21, #EN_PBODYYAW]
    ldr s0, [x21, #EN_HEADYAW]
    ldr s1, [x19, #B_DROT]
    fadd s9, s0, s1
    fsub s0, s8, s9                 ; Mob.clampHeadRotationToBody
    bl Lwrap
    LITS s1, 0x42960000             ; 75
    ldr x9, [x21, #EN_AI]
    cbz x9, 51f
    ldr s1, [x9, #AI_HEADY]
51: fneg s2, s1
    fminnm s1, s0, s1
    fmaxnm s1, s1, s2
    fsub s0, s0, s1
    fadd s9, s9, s0
    str s9, [x21, #EN_HEADYAW]
6:  mov x0, x21
    bl _ent_moved
9:  LEAVE
42: bl Lhang                        ; a mob carries it: mobride.s has the seats
    mov x0, x19
    mov x1, x21
    bl _mob_seat
    cbnz w0, 6b
    b 9b

; _veh_off(EN*): a mob gets off what it rides
FN _veh_off
    ENTER
    mov x21, x0
    ldr w0, [x21, #EN_ID]
    bl _veh_of
    cbz w0, 9f
    bl _ent_by_id
    cbz x0, 9f
    mov x19, x0
    mov w0, #0
    bl Lgets_off
9:  LEAVE

; Lgets_off(x19 vehicle, x21 mob, w0 1 when the vehicle is going away): stopRiding, and where that puts it
Lgets_off:
    ENTER 32
    mov w22, w0
    ldr w0, [x21, #EN_ID]
    bl _veh_unlink
    bl Lstands
    cbnz w22, 5f
    mov x0, x19
    bl Lkind
    and w9, w0, #VK_CLASS
    mov x0, x19
    ldr s0, [x21, #EN_YAW]
    mov x1, sp
    ldp s1, s2, [x21, #EN_WIDTH]
    movi d3, #0
    cmp w9, #VC_CART
    b.eq 4f
    bl Lboat_exit
    b 41f
4:  bl Lcart_exit
41:
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    b 6f
5:  ldp d0, d1, [x21, #EN_POS]      ; Horizon also looks for a free spot around it (removed_vehicle_dismount_point)
    ldr d2, [x21, #EN_POS+16]
    ldr d3, [x19, #EN_POS+8]
    fmaxnm d1, d1, d3
6:  stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS+16]
    stp d0, d1, [x21, #EN_PREV]
    str d2, [x21, #EN_PREV+16]
    mov x0, x21
    bl _ent_moved
    LEAVE

; _veh_after(): once a tick when every entity had its turn: the mobs that ride are put into their seats
FN _veh_after
    ENTER
    ADR x9, veh_ticks
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    MOV32 w25, PLAYER_ID
    mov w20, #0
1:  ADR x9, veh_nlinks
    ldr w9, [x9]
    cmp w20, w9
    b.hs 9f
    ADR x9, veh_links
    ldr x22, [x9, w20, uxtw #3]
    lsr x23, x22, #32               ; the rider
    cmp w23, w25
    b.eq 5f
    mov w0, w23
    bl Lrides
    cbz x0, 7f
    mov x21, x0
    mov w0, w22
    bl Lrides
    cbz x0, 6f
    bl Lseat_one
    b 51f
5:  mov w0, w22
    bl Lseat_player
51: add w20, w20, #1
    b 1b
6:  bl Lstands                      ; what it rode is gone
7:  mov w0, w23
    bl _veh_unlink
    b 1b
9:  LEAVE

; Lseat_player(w0 what the player rides): on a mob the player's place follows when the mob has moved (position_rider).
; Boats and carts have seated the player already
Lseat_player:
    ENTER 32
    mov w26, w0
    ADR x27, _veh_ride
    ldr w9, [x27, #VR_ID]
    cmp w9, w26
    b.ne 9f
    bl Lrides
    cbz x0, 9f
    mov x19, x0
    ADR x9, _ent_g
    ldr x20, [x9, #G_PLAYER]
    cbz x20, 9f
    ldr x9, [x9, #G_VIT]
    cbz x9, 1f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 9f
1:  mov x1, sp
    bl _mount_seat
    cbz w0, 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    ldr w9, [x27, #VR_POSED]
    str w26, [x27, #VR_POSED]
    cmp w9, w26
    fcsel d3, d3, d0, eq            ; the first time the camera does not travel there
    fcsel d4, d4, d1, eq
    fcsel d5, d5, d2, eq
    stp d3, d4, [x20, #PL_PREV]
    str d5, [x20, #PL_PREV+16]
    stp d0, d1, [x20, #PL_POS]
    str d2, [x20, #PL_POS+16]
    stp d0, d1, [x27, #VR_SEAT]
    str d2, [x27, #VR_SEAT+16]
    str wzr, [x20, #PL_FALL]
9:  LEAVE

; _veh_riders_fall(EN*, d0 distance, s1 multiplier, w1 damage type): Entity.propagateFallToPassengers
FN _veh_riders_fall
    ENTER
    mov x19, x0
    fmov d8, d0
    fmov s9, s1
    mov w22, w1
    mov w23, #0
1:  ADR x9, veh_nlinks
    ldr w9, [x9]
    cmp w23, w9
    b.hs 9f
    ADR x9, veh_links
    ldr x24, [x9, w23, uxtw #3]
    add w23, w23, #1
    ldr w9, [x19, #EN_ID]
    cmp w9, w24
    b.ne 1b
    lsr x24, x24, #32
    MOV32 w9, PLAYER_ID
    cmp w24, w9
    b.eq 2f
    mov w0, w24
    bl Lrides
    cbz x0, 1b
    fmov d0, d8
    fmov s1, s9
    mov w1, w22
    bl _ent_fall_damage
    b 1b
2:  ADR x9, _ent_g
    ldr x25, [x9, #G_VIT]
    cbz x25, 1b
    fmov d0, d8
    fmov s1, s9
    fmov d2, #3.0
    bl _vit_fall_calc
    cmp w0, #0
    b.le 1b
    scvtf s0, w0
    mov x0, x25
    mov w1, w22
    mov x2, #0
    bl _vit_hurt
    b 1b
9:  LEAVE

; _veh_get_on(EN *mob) -> w0 1: the player sits down on it
FN _veh_get_on
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x22, [sp, #16]
    mov x19, x0
    mov w22, #0
    bl Lget_in
    ldp x19, x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- riders in a save
; A rider is saved inside of what it rides ("Passengers"), and what the player rides in the player's file ("RootVehicle")

; _veh_inside(EN*) -> w0 1 when it is saved with something else than its chunk (entsave.s asks)
FN _veh_inside
    ENTER
    mov x19, x0
    ADR x9, veh_nlinks
    ldr w9, [x9]
    cbz w9, 9f
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 1f
    bl Lrides                       ; one whose vehicle is gone stands by itself
    cbnz x0, 8f
1:  MOV32 w0, PLAYER_ID
    bl _veh_of
    cbz w0, 9f
    bl Lrides
    cbz x0, 9f
    bl _veh_root
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.ne 9f
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _veh_riders(EN*, EN **out, w2 cap) -> w0 how many mobs ride it, in their order
FN _veh_riders
    ENTER
    mov x19, x1
    mov w20, w2
    ldr w21, [x0, #EN_ID]
    mov w22, #0
    ADR x23, veh_links
    ADR x9, veh_nlinks
    ldr w24, [x9]
    MOV32 w25, PLAYER_ID
1:  cbz w24, 9f
    cmp w22, w20
    b.hs 9f
    sub w24, w24, #1
    ldp w9, w0, [x23], #8
    cmp w9, w21
    ccmp w0, w25, #4, eq
    b.eq 1b
    cmp w9, w21
    b.ne 1b
    bl Lrides
    cbz x0, 1b
    str x0, [x19], #8
    add w22, w22, #1
    b 1b
9:  mov w0, w22
    LEAVE

; _veh_link_loaded(EN* vehicle, EN* rider): they were saved that way
FN _veh_link_loaded
    ldr w0, [x0, #EN_ID]
    ldr w1, [x1, #EN_ID]
    b _veh_link

; _veh_nbt_write(NW*): RootVehicle into the open player compound (ServerPlayer.saveParentVehicle)
FN _veh_nbt_write
    ENTER NV_SIZE*2
    mov x19, x0
    ADR x9, veh_pending
    ldr w9, [x9]
    cbnz w9, 5f
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cbz w0, 9f
    bl Lrides
    cbz x0, 9f
    mov x20, x0
    bl _veh_root
    bl Lrides
    cbz x0, 9f
    mov x21, x0
    mov x0, x19
    CSTR x1, "RootVehicle"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "Attach"
    add x2, x20, #EN_UUID
    bl _entsave_put_uuid
    mov x0, x19
    CSTR x1, "Entity"
    mov x2, x21
    bl _entsave_put
    mov x0, x19
    bl _nbtw_end
    LEAVE
5:  mov x0, sp                      ; saved before it was put into the world: as it was
    bl _save_player_nbt
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "RootVehicle"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, x19
    add x1, sp, #NV_SIZE
    bl _save_entry
9:  LEAVE

; _veh_nbt_read(const NV *player compound): remembers whether there is a RootVehicle; the first tick puts it into the
; world, when the chunks around the player are there
FN _veh_nbt_read
    ENTER NV_SIZE
    mov x1, x0
    mov x0, sp
    CSTR x2, "RootVehicle"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    cset w0, eq
    ADR x9, veh_pending
    str w0, [x9]
    LEAVE

; Lrestore(): PlayerList.placeNewPlayer: the vehicle of the player file, and the player on it again
Lrestore:
    ENTER NV_SIZE*3+16
    ADR x9, veh_pending
    str wzr, [x9]
    ADR x9, _ent_g
    ldr x20, [x9, #G_PLEVEL]
    cbz x20, 9f
    mov x0, sp
    bl _save_player_nbt
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "RootVehicle"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    CSTR x2, "Entity"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov x0, x20
    add x1, sp, #NV_SIZE*2
    bl _entsave_summon
    add x0, sp, #NV_SIZE
    CSTR x1, "Attach"
    add x2, sp, #NV_SIZE*3
    bl _entsave_get_uuid
    cbz w0, 9f
    ADR x9, veh_found
    str xzr, [x9]
    mov x0, x20
    adr x1, Lsame_uuid
    add x2, sp, #NV_SIZE*3
    bl _ent_each
    ADR x9, veh_found
    ldr x0, [x9]
    cbz x0, 9f
    ldr w0, [x0, #EN_ID]
    MOV32 w1, PLAYER_ID
    bl _veh_link
9:  LEAVE
.zerofill __DATA,__bss,veh_found,8,3
Lsame_uuid:                         ; (EN*, const u64 uuid[2])
    ldp x9, x10, [x0, #EN_UUID]
    ldp x11, x12, [x1]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 1f
    ADR x9, veh_found
    str x0, [x9]
1:  ret

; ---------------------------------------------------------------- the player in a vehicle
.zerofill __DATA,__common,_veh_ride,VR_SIZE,3
.globl _veh_ride
.zerofill __DATA,__bss,veh_none,E_STRIDE,3      ; stands for a boat that is not there yet
.set F_1_62, 0x3fcf5c29
.set F_SQRT2, 0x3fb504f3
.set F_105, 0x42d20000
.set F_180, 0x43340000
.set F_360, 0x43b40000

; _veh_reset(): nobody rides anything. When a level is left. Leaf
FN _veh_reset
    ADR x9, veh_nlinks
    str wzr, [x9]
    ADR x9, veh_pending
    str wzr, [x9]
Lride_clear:
    ADR x9, _veh_ride
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
    ret

; _veh_aboard(EN*) -> w0 1 when the player rides it or rides with it: neither a click nor a blow reaches it
FN _veh_aboard
    ADR x9, _veh_ride
    ldr w13, [x9, #VR_ID]
    cbz w13, 1f
    ldr w0, [x0, #EN_ID]
    cmp w0, w13
    b.eq 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _veh_of                      ; leaves x13
    cmp w0, w13
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
2:  mov w0, #1
    ret

; _veh_busy() -> w0 1 while the hands are at the oars (LocalPlayer.isHandsBusy). Leaf
FN _veh_busy
    ADR x9, _veh_ride
    ldr w0, [x9, #VR_BUSY]
    ret

; _veh_look(s0 the player's yaw, s1 how far into the tick) -> s0 the yaw to draw with: what the vehicle turned the
; look by in the last tick comes bit by bit (Entity.getViewYRot of a passenger). Leaf, clobbers x9, s2, s3
FN _veh_look
    ADR x9, _veh_ride
    ldr s2, [x9, #VR_TURN]
    fmov s3, #1.0
    fsub s3, s3, s1
    fmul s2, s2, s3
    fsub s0, s0, s2
    ret

; _veh_boxes(const double bounds[6], double *out or NULL, w2 cap) -> w0 n: the boats the local player bumps into
; (Entity.canCollideWith), for the player's own move. Without out the first is enough
FN _veh_boxes
    ENTER
    mov x19, x1
    mov w20, w2
    mov w21, #0
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLEVEL]
    cbz x9, 9f
    mov x1, x0
    mov x0, x9
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    mov w22, w0
    ADR x23, veh_near
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr x24, [x23], #8
    mov x0, x24
    bl Lkind
    and w0, w0, #VK_CLASS
    cmp w0, #VC_BOAT
    b.ne 1b
    ldr w9, [x24, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    mov x0, x24
    bl _veh_aboard
    cbnz w0, 1b
    cmp w21, w20
    b.hs 9f
    add w21, w21, #1
    cbz x19, 9f
    BOXOF x24
    STBOX x19
    add x19, x19, #48
    b 1b
9:  mov w0, w21
    LEAVE

; Lwrap(s0) -> s0: Mth.wrapDegrees
Lwrap:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LITS s1, F_360
    bl _fmodf
    LITS s1, F_180
    LITS s2, F_360
    fcmp s0, s1
    b.lt 1f
    fsub s0, s0, s2
1:  fneg s1, s1
    fcmp s0, s1
    b.pl 2f
    fadd s0, s0, s2
2:  ldp x29, x30, [sp], #16
    ret

; _veh_clamp_yaw(s0 the rider's yaw, s1 the boat's) -> s0 the yaw it may have, s1 what that turned it by
FN _veh_clamp_yaw
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    fsub s0, s0, s1
    bl Lwrap                        ; delta
    LITS s1, F_105
    fneg s2, s1
    fminnm s1, s0, s1
    fmaxnm s1, s1, s2               ; target
    ldr s2, [sp, #16]
    fadd s2, s2, s1
    fsub s2, s2, s0
    fsub s1, s1, s0
    fmov s0, s2
    ldp x29, x30, [sp], #32
    ret

; _veh_stat(w0 cm the player came this tick) -> w0 1 when that was on something it rides: checkRidingStatistics
FN _veh_stat
    ADR x9, _veh_ride
    ldp w10, w11, [x9, #VR_ID]
    cbz w10, 9f
    mov w1, w0
    and w11, w11, #VK_CLASS
    mov w0, #STC_BOAT_ONE_CM
    cmp w11, #VC_BOAT
    b.eq 1f
    mov w0, #STC_MINECART_ONE_CM
    cmp w11, #VC_CART
    b.ne 3f
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _stat_custom
    ldp x29, x30, [sp], #16
2:  mov w0, #1
    ret
3:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov w0, w10
    bl _ent_by_id
    cbz x0, 4f
    ldr w0, [x0, #EN_TYPE]
    bl _mount_stat
    tbnz w0, #31, 4f
    ldr w1, [sp, #16]
    bl _stat_custom
4:  mov w0, #1
    ldp x29, x30, [sp], #32
    ret
9:  mov w0, #0
    ret

; _veh_ride_tick() -> w0 1 while the player rides: once a tick in place of the player's own movement
; (game/network/remote_vehicles.rs remote_ride, which Horizon uses for its own worlds too)
FN _veh_ride_tick
    ENTER 64
    ADR x27, _veh_ride
    str wzr, [x27, #VR_TURN]
    str wzr, [x27, #VR_BUSY]
    ADR x9, veh_pending
    ldr w9, [x9]
    cbz w9, 10f
    bl Lrestore
10: MOV32 w0, PLAYER_ID
    bl _veh_of
    cbz w0, 8f
    mov w26, w0
    ADR x28, _ent_g
    ldr x20, [x28, #G_PLAYER]
    cbz x20, 7f
    bl _ent_by_id
    cbz x0, 7f
    mov x19, x0
    ldr x9, [x19, #EN_LEVEL]
    ldr x10, [x28, #G_PLEVEL]
    cmp x9, x10
    b.ne 7f
    ldr w9, [x27, #VR_POSED]
    cmp w9, w26
    b.ne 1f
    ; somebody else moved the player since: a teleport, a new life
.irp i, 0,8,16
    ldr x9, [x20, #PL_POS+\i]
    ldr x10, [x27, #VR_SEAT+\i]
    cmp x9, x10
    b.ne 7f
.endr
1:  ldr x9, [x28, #G_VIT]
    cbz x9, 2f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 6f                         ; the dead stay where they are
2:  ldr w9, [x28, #G_PFLAGS]
    tbnz w9, #0, 5f                 ; a spectator rides nothing
    ldr w9, [x20, #PL_INPUT]
    tst w9, #IN_SNEAK
    b.ne 5f
    str w26, [x27, #VR_ID]
    mov x0, x19
    bl Lkind
    str w0, [x27, #VR_KIND]
    and w9, w0, #VK_CLASS
    cmp w9, #VC_CART
    b.eq 3f
    cmp w9, #VC_BOAT
    b.ne 11f
    ; the boat goes by the keys of the last tick
    mov x0, x19
    mov w1, #1
    bl _veh_boat_move
    mov x0, x19
    bl _ent_moved
    ldr w9, [x20, #PL_INPUT]
    ubfx w10, w9, #2, #2            ; left, right
    and w11, w9, #(IN_FWD | IN_BACK)
    orr w10, w10, w11, lsl #2
    str w10, [x19, #B_INPUT]
    cmp w10, #0
    cset w9, ne
    str w9, [x27, #VR_BUSY]
    ; the look turns with it
    ldr s0, [x20, #PL_YAW]
    ldr s8, [x19, #B_DROT]
    fadd s0, s0, s8
    ldr s1, [x19, #EN_YAW]
    bl _veh_clamp_yaw
    str s0, [x20, #PL_YAW]
    fadd s8, s8, s1
    str s8, [x27, #VR_TURN]
    mov w0, w26
    bl _veh_count
    mov w2, w0
    mov x0, x19
    mov w1, #0
    mov w3, #0
    LITD d0, Lp6
    bl _veh_boat_seat
    b 4f
3:  ; a cart: the player leans the way the keys point
    ldr w9, [x20, #PL_INPUT]
    ubfx w10, w9, #2, #1            ; IN_LEFT
    ubfx w11, w9, #3, #1
    sub w10, w10, w11
    scvtf d0, w10
    ands w10, w9, #IN_FWD
    cset w10, ne
    ands w11, w9, #IN_BACK
    cset w11, ne
    sub w10, w10, w11
    scvtf d2, w10
    str d0, [sp]
    str xzr, [sp, #8]
    str d2, [sp, #16]
    add x0, sp, #32
    mov x1, sp
    fmov s0, #1.0
    ldr s1, [x20, #PL_YAW]
    bl _jm_input_vector
    ldr d0, [sp, #32]
    ldr d1, [sp, #48]
    bl Lcart_tick
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cmp w0, w26
    b.ne 6f                         ; it blew up, broke, or threw the player out
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    LITSD 3, 0x3e400000             ; 0.1875
    fadd d1, d1, d3
    LITD d3, Lp6
    fsub d1, d1, d3
4:  ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    ldr w9, [x27, #VR_POSED]
    str w26, [x27, #VR_POSED]
    cmp w9, w26
    fcsel d3, d3, d0, eq            ; the first time the camera does not travel there
    fcsel d4, d4, d1, eq
    fcsel d5, d5, d2, eq
    stp d3, d4, [x20, #PL_PREV]
    str d5, [x20, #PL_PREV+16]
    stp d0, d1, [x20, #PL_POS]
    str d2, [x20, #PL_POS+16]
    stp d0, d1, [x27, #VR_SEAT]
    str d2, [x27, #VR_SEAT+16]
    bl Lrider
    mov w0, #1
    LEAVE
11: ; a mob: it moves in its own turn, and _veh_after seats the player
    cbnz w9, 7f
    bl Lrider
    mov x0, x19
    mov x1, x20
    bl _mount_ride_tick
    cmp w0, #1
    b.lo 7f
    b.hi 5f
    LEAVE
5:  mov w0, #0
    bl _veh_leave
6:  ldp x9, x10, [x20, #PL_POS]     ; no motion left between the ticks
    ldr x11, [x20, #PL_POS+16]
    stp x9, x10, [x20, #PL_PREV]
    str x11, [x20, #PL_PREV+16]
    ldr w9, [x20, #PL_EYE]
    str w9, [x20, #PL_EYEPREV]
    mov w0, #1
    LEAVE
7:  MOV32 w0, PLAYER_ID
    bl _veh_unlink
8:  bl Lride_clear
    mov w0, #0
    LEAVE

; _veh_rider(EN *vehicle, PL*): the same for a server's (ridewire.s)
FN _veh_rider
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    bl Lrider
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lrider(x19 boat, x20 PL*): what the player's own tick would leave of a passenger: at rest, not on the ground,
; standing, and dry unless the boat is under water
Lrider:
    ENTER
    stp xzr, xzr, [x20, #PL_VEL]
    str xzr, [x20, #PL_VEL+16]
    str wzr, [x20, #PL_FALL]
    ldr w21, [x20, #PL_FLAGS]
    MOV32 w9, (PF_GROUND | PF_SPRINT | PF_SNEAK | PF_INWATER | PF_HCOLLIDE | PF_EYEWATER | PF_INLAVA | PF_LOW | PF_SWIM | PF_GLIDE)
    bic w21, w21, w9
    str wzr, [x20, #PL_POSE]        ; and the ticks of gliding. pose.rs passenger_pose_tick
    ldr s0, [x20, #PL_EYE]
    str s0, [x20, #PL_EYEPREV]
    LITS s1, F_1_62
    fsub s1, s1, s0
    fmov s2, #0.5
    fmul s1, s1, s2
    fadd s8, s0, s1
    str s8, [x20, #PL_EYE]
    ldr s0, [x20, #PL_BOB]
    str s0, [x20, #PL_BOBPREV]
    fneg s1, s0
    LITS s2, F_0_4
    fmul s1, s1, s2
    fadd s0, s0, s1
    str s0, [x20, #PL_BOB]
    mov x0, x19
    bl Lkind
    and w0, w0, #VK_CLASS
    cmp w0, #VC_BOAT
    b.eq 1f
    bl Lcart_wet
    mov w21, w0
    b 8f
1:  ldr w9, [x19, #B_STATUS]
    sub w9, w9, #BS_UNDER
    cmp w9, #1
    b.hi 8f
    orr w21, w21, #PF_INWATER
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fcvt d3, s8
    fadd d8, d1, d3
    ldr x0, [x19, #EN_LEVEL]
    fcvtms w1, d0
    fcvtms w2, d8
    fcvtms w3, d2
    bl _ent_fluid_at
    cmp w0, #1
    b.ne 8f
    fcvtms w9, d8
    scvtf d1, w9
    fcvt d0, s0
    fadd d0, d1, d0
    fcmp d0, d8
    b.le 8f
    orr w21, w21, #PF_EYEWATER
8:  str w21, [x20, #PL_FLAGS]
    LEAVE

; Llefty() -> w0 1 when the player's main hand is the left one
Llefty:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "mainHand"
    bl _cl_opt_i
    cmp w0, #0                      ; left, right
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; _veh_leave(w0 1 when the vehicle is going away) -> w0 1 if the player rode something: gets off
FN _veh_leave
    ENTER 32
    mov w21, w0
    MOV32 w0, PLAYER_ID
    bl _veh_unlink
    mov w22, w0
    bl Lride_clear
    cbz w22, 9f
    ADR x9, _ent_g
    ldr x20, [x9, #G_PLAYER]
    cbz x20, 8f
    mov w0, w22
    bl _ent_by_id
    cbz x0, 8f
    mov x19, x0
    cbnz w21, 5f
    bl Lkind
    and w0, w0, #VK_CLASS
    cmp w0, #VC_CART
    b.ne 1f
    mov x0, x19
    mov x1, sp
    LITS s1, F_0_6
    LITS s2, 0x3fe66666             ; 1.8
    fmov s3, #1.5
    bl Lcart_exit
    b 2f
11: mov x0, x19                     ; a mob
    bl _mount_left
    bl Llefty
    mov w2, w0
    mov x0, x19
    mov x1, sp
    LITS s0, F_0_6
    LITS s1, 0x3fe66666             ; 1.8
    fmov s2, #1.5
    bl _mount_exit
    b 2f
1:  cbz w0, 11b
    ; a boat nobody steers any more stands still
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    str wzr, [x19, #B_DROT]
    str wzr, [x19, #B_INPUT]
    mov x0, x19
    ldr s0, [x20, #PL_YAW]
    mov x1, sp
    bl _veh_boat_dismount
2:  ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    stp x9, x10, [x20, #PL_POS]
    str x11, [x20, #PL_POS+16]
    cmp w0, #3
    b.eq 3f
    cmp w0, #1
    b.ne 6f
    ldr w9, [x20, #PL_FLAGS]
    orr w9, w9, #PF_SNEAK
    str w9, [x20, #PL_FLAGS]
    b 6f
3:  ldr w9, [x20, #PL_FLAGS]        ; there is room for one who lies
    orr w9, w9, #PF_LOW
    str w9, [x20, #PL_FLAGS]
    mov w9, #3
    strb w9, [x20, #PL_POSE]
    b 6f
5:  ldr d0, [x20, #PL_POS+8]        ; LivingEntity.dismountVehicle of one that is removed
    ldr d1, [x19, #EN_POS+8]
    fmaxnm d0, d0, d1
    str d0, [x20, #PL_POS+8]
6:  stp xzr, xzr, [x20, #PL_VEL]
    str xzr, [x20, #PL_VEL+16]
    str wzr, [x20, #PL_FALL]
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Ltop(x20 LVL*, w1 x, w2 y, w3 z) -> w0 how many boxes the block collides with, d0 the highest top of them
Ltop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    bl _lvl_get
    STATE x9, w0
    ADR x10, _ent_g
    ldp x11, x12, [x10, #G_SHAPES]
    ldrh w9, [x9, #ST_COLL]
    add x11, x11, x9, lsl #3
    ldp w9, w0, [x11]
    mov w10, #48
    umaddl x12, w9, w10, x12
    movi d0, #0
    mov w9, w0
1:  cbz w9, 2f
    sub w9, w9, #1
    ldr d1, [x12, #32]
    add x12, x12, #48
    fmaxnm d0, d0, d1
    b 1b
2:  ldp x29, x30, [sp], #16
    ret

; Lfloor(x20 LVL*, w1 x, w2 y, w3 z) -> w0 1 when one can stand in this block: d0 how high (getBlockFloorHeight,
; DismountHelper.isBlockFloorValid)
Lfloor:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl Ltop
    fmov d1, #1.0
    cbnz w0, 1f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    sub w2, w2, #1
    bl Ltop
    fmov d1, #1.0
    cbz w0, 2f
    fcmp d0, d1
    b.lt 8f
    fsub d0, d0, d1
1:  fcmp d0, d1
    cset w0, mi
    ldp x29, x30, [sp], #32
    ret
2:  mov w0, #0
8:  mov w0, #0
    MOV64 x9, 0xfff0000000000000    ; -infinity
    fmov d0, x9
    ldp x29, x30, [sp], #32
    ret

; _veh_floor(LVL*, w1 x, w2 y, w3 z) -> w0, d0 as Lfloor
FN _veh_floor
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x20, x0
    bl Lfloor
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _veh_fits(LVL*, d0, d1, d2 the middle of the feet, s3 width, s4 height) -> w0 1 when nothing is in the way
FN _veh_fits
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    fmov s5, #0.5
    fmul s3, s3, s5
    fcvt d6, s3
    fcvt d7, s4
    fmov d16, d0
    fmov d17, d1
    fmov d18, d2
    fsub d0, d16, d6
    fsub d2, d18, d6
    fadd d3, d16, d6
    fadd d4, d17, d7
    fadd d5, d18, d6
    STBOX sp, 16
    add x1, sp, #16
    bl Lfree
    ldp x29, x30, [sp], #64
    ret

; _veh_boat_dismount(EN*, s0 the rider's yaw, double out[3]) -> w0 0 standing, 1 crouching, 3 lying, 2 on top of the
; boat: AbstractBoat.getDismountLocationForPassenger
.set BD_AT, 0                       ; f64 y of up to two floors
.set BD_BOX, 16
.set BD_CROUCH, 64
FN _veh_boat_dismount
    LITS s1, F_0_6
    LITS s2, 0x3fe66666             ; 1.8
    fmov s3, #1.5
; Lboat_exit: the same for a rider s1 wide, s2 high, s3 high when it crouches (0 = it can do neither that nor lie)
Lboat_exit:
    ENTER 80
    mov x19, x0
    mov x21, x1
    fmov s14, s1
    fmov s15, s2
    str s3, [sp, #BD_CROUCH]
    ldr x20, [x19, #EN_LEVEL]
    ; Entity.getCollisionHorizontalEscapeVector
    ldr s1, [x19, #EN_WIDTH]
    LITS s2, F_SQRT2
    fmul s1, s1, s2
    fcvt d1, s1
    fcvt d2, s14
    fadd d1, d1, d2
    LITSD 2, F_1EM5
    fadd d1, d1, d2
    fmov d2, #2.0
    fdiv d8, d1, d2
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fneg s0, s0
    fcvt d10, s0
    fmov d0, d9
    bl _jm_cos
    fcvt d11, s0
    fabs d0, d10
    fabs d1, d11
    fmaxnm d0, d0, d1
    fmul d10, d10, d8
    fdiv d10, d10, d0
    fmul d11, d11, d8
    fdiv d11, d11, d0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d10, d0, d10
    fadd d11, d2, d11
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fadd d12, d1, d3
    fcvtms w22, d10
    fcvtms w23, d12
    fcvtms w24, d11
    mov x0, x20
    mov w1, w22
    sub w2, w23, #1
    mov w3, w24
    bl _lvl_get
    STATE x9, w0
    ldrb w9, [x9, #ST_FLUID]
    cmp w9, #1
    b.eq 7f
    mov w25, #0
    mov w26, #0
1:  mov w1, w22
    sub w2, w23, w26
    mov w3, w24
    bl Lfloor
    cbz w0, 2f
    sub w9, w23, w26
    scvtf d1, w9
    fadd d0, d1, d0
    str d0, [sp, w25, uxtw #3]
    add w25, w25, #1
2:  add w26, w26, #1
    cmp w26, #2
    b.lo 1b
    mov w27, #0                     ; the pose
3:  mov w26, #0
4:  cmp w26, w25
    b.hs 5f
    ldr d13, [sp, w26, uxtw #3]
    fmov s1, #0.5
    fmul s0, s14, s1
    fcvt d6, s0
    ldr s4, [sp, #BD_CROUCH]
    LITS s5, F_0_6
    cmp w27, #1
    fcsel s4, s5, s4, hi
    fcsel s4, s15, s4, lo
    fcvt d7, s4
    fsub d0, d10, d6
    fmov d1, d13
    fsub d2, d11, d6
    fadd d3, d10, d6
    fadd d4, d13, d7
    fadd d5, d11, d6
    STBOX sp, BD_BOX
    mov x0, x20
    add x1, sp, #BD_BOX
    bl Lfree
    cbnz w0, 6f
    add w26, w26, #1
    b 4b
5:  add w27, w27, #1
    cmp w27, #3
    b.hs 7f
    ldr s0, [sp, #BD_CROUCH]
    fcmp s0, #0.0
    b.gt 3b
    b 7f
6:  stp d10, d13, [x21]
    str d11, [x21, #16]
    cmp w27, #2                     ; lying is 3
    cinc w0, w27, eq
    LEAVE
7:  ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d12, [x21]
    str d2, [x21, #16]
    mov w0, #2
    LEAVE

; ---------------------------------------------------------------- putting a boat down

.set UB_END, 0
.set UB_POINT, 24
.set UB_NUDGE, 48
.set UB_BOX, 80
.set UB_AREA, 128
.set UB_EYE, 176
.set UB_LVL, 184
.set UB_SIZE, 192

; _veh_use(LVL*, PL*, SK*, const double eye[3], const double dir[3]) -> w0 1 when the stack was a boat and it lies
; there now: one item is used up. 0: something else, nothing in reach, or no room (BoatItem.use)
FN _veh_use
    mov w5, #0
    b 1f

; _veh_aims(the same) -> w0 1 when it would lie there now, or the stack is no boat: only asked, nothing changes
FN _veh_aims
    mov w5, #1
1:  ENTER UB_SIZE
    mov w27, w5
    mov x20, x0
    mov x21, x1
    mov x26, x2
    mov x22, x3
    mov x23, x4
    mov x0, x26
    bl _item_empty
    cbnz w0, 8f
    CSTR x0, "minecraft:item"
    ldr w1, [x26, #SK_ITEM]
    bl _reg_name
    cbz x0, 8f
    bl _ent_find                    ; a boat's item has the name of its entity
    cmp w0, #256
    b.hs 8f
    mov w25, w0
    ADR x9, _veh_kind
    ldr w9, [x9, w25, uxtw #2]
    and w9, w9, #VK_CLASS
    cmp w9, #VC_BOAT
    b.ne 8f
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    fmov d6, #4.5
    fmov d7, #5.0
    fcsel d6, d7, d6, eq
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    ldp d3, d4, [x23]
    ldr d5, [x23, #16]
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d3, d0, d3
    fadd d4, d1, d4
    fadd d5, d2, d5
    stp d3, d4, [sp, #UB_END]
    str d5, [sp, #UB_END+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    LITD d6, Lp001
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d3, d0, d3
    fadd d4, d1, d4
    fadd d5, d2, d5
    stp d3, d4, [sp, #UB_NUDGE]
    str d5, [sp, #UB_NUDGE+16]
    stp x22, x20, [sp, #UB_EYE]
    mov x0, x22
    mov x1, sp
    ADR x2, Lboat_cell
    mov x3, sp
    bl _ray_traverse
    cbz x0, 9f
    bl Leye_inside
    cbnz w0, 9f
    ; room for it
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    ubfiz x10, x25, #6, #32
    add x9, x9, x10
    ldp s6, s7, [x9, #ET_WIDTH]
    fmov s0, #0.5
    fmul s6, s6, s0
    fcvt d6, s6
    fcvt d7, s7
    ldp d0, d1, [sp, #UB_POINT]
    ldr d2, [sp, #UB_POINT+16]
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    fsub d0, d0, d6
    fsub d2, d2, d6
    STBOX sp, UB_BOX
    LITD d6, Leps
    fneg d6, d6
    DEFLATE
    STBOX sp, UB_AREA
    mov x0, x20
    add x1, sp, #UB_BOX
    bl Lfree
    cbz w0, 9f
    ADR x19, veh_none
    ADR x0, veh_boxes
    mov w1, #MAX_NEAR
    add x2, sp, #UB_AREA
    bl Lobstacles
    cbnz w0, 9f
    mov w0, #1
    cbnz w27, 91f
    mov x0, x20
    mov w1, w25
    ldp d0, d1, [sp, #UB_POINT]
    ldr d2, [sp, #UB_POINT+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x19, x0
    bl _veh_boat_new
    ldr w9, [x21, #PL_YAW]
    str w9, [x19, #EN_YAW]
    str w9, [x19, #EN_PYAW]
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x26
    mov w1, #1
    bl _item_consume
    mov w0, #1
    LEAVE
8:  mov w0, w27
91: LEAVE
9:  mov w0, #0
    LEAVE

; Lboat_cell(UB*, x, y, z) -> 1 and UB_POINT when the ray meets the outline or any fluid of this block
.set BC_BOXES, 64
Lboat_cell:
    ENTER BC_BOXES + 48*BOX_MAX
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x0, [x19, #UB_LVL]
    bl _lvl_get
    cbz w0, 9f
    mov w1, w0
    add x0, sp, #BC_BOXES
    mov w2, w20
    mov w3, w21
    mov w4, w22
    bl _block_outline
    mov w1, w0
    add x0, sp, #BC_BOXES
    mov x2, sp
    bl Lclip
    mov w23, w0
    fmov d8, d0
    ldr x0, [x19, #UB_LVL]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _ent_fluid_at
    mov w24, #0
    cbz w0, 1f
    fcvt d4, s0
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d4
    fadd d5, d2, d6
    add x0, sp, #BC_BOXES
    STBOX x0
    mov w1, #1
    add x2, sp, #24
    bl Lclip
    mov w24, w0
    fmov d9, d0
1:  orr w0, w23, w24
    cbz w0, 9f
    mov x9, sp
    cbz w24, 2f
    cbz w23, 3f
    fcmp d8, d9
    b.ls 2f
3:  add x9, sp, #24
2:  ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [x19, #UB_POINT]
    str x12, [x19, #UB_POINT+16]
    mov w0, #1
9:  LEAVE

; Lclip(boxes, w1 n, double out[3], x19 UB*) -> w0 1, d0 squared distance: VoxelShape.clip. From inside, the hit is
; a thousandth of the way along
Lclip:
    ENTER 32
    mov x20, x0
    mov w21, w1
    mov x22, x2
    mov w23, #0
    MOV64 x9, 0x7fefffffffffffff
    fmov d8, x9
    ldp d0, d1, [x19, #UB_NUDGE]
    ldr d2, [x19, #UB_NUDGE+16]
    mov x9, x20
    mov w10, w21
1:  cbz w10, 3f
    sub w10, w10, #1
    ldp d3, d4, [x9]
    ldp d5, d6, [x9, #16]
    ldp d7, d16, [x9, #32]
    add x9, x9, #48
    fcmp d0, d3
    b.lt 1b
    fcmp d0, d6
    b.ge 1b
    fcmp d1, d4
    b.lt 1b
    fcmp d1, d7
    b.ge 1b
    fcmp d2, d5
    b.lt 1b
    fcmp d2, d16
    b.ge 1b
    stp d0, d1, [x22]
    str d2, [x22, #16]
    mov w23, #1
    bl Ldist
    fmov d8, d0
    b 9f
3:  cbz w21, 9f
    sub w21, w21, #1
    mov x0, x20
    add x20, x20, #48
    ldr x1, [x19, #UB_EYE]
    add x2, x19, #UB_END
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 3b
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl Ldist
    fcmp d0, d8
    b.pl 3b
    fmov d8, d0
    ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    stp x9, x10, [x22]
    str x11, [x22, #16]
    mov w23, #1
    b 3b
9:  mov w0, w23
    fmov d0, d8
    LEAVE
; Ldist(d0-d2, x19 UB*) -> d0 squared distance from the eyes. Leaf
Ldist:
    ldr x9, [x19, #UB_EYE]
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; Leye_inside(x20 LVL*, x22 eye) -> w0 1 when the eyes are inside something that can be clicked
Leye_inside:
    ENTER 48
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    fmov d3, d0
    fmov d4, d1
    fmov d5, d2
    LITD d6, Lp001
    fneg d6, d6
    DEFLATE
    STBOX sp
    mov x0, x20
    mov x1, sp
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    mov w25, w0
    ADR x26, veh_near
1:  cbz w25, 8f
    sub w25, w25, #1
    ldr x19, [x26], #8
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 2f
    mov x0, x19
    bl Lkind
    cbz w0, 1b
2:  BOXOF x19
    ldp d16, d17, [x22]
    ldr d18, [x22, #16]
    fcmp d16, d0
    b.lt 1b
    fcmp d16, d3
    b.ge 1b
    fcmp d17, d1
    b.lt 1b
    fcmp d17, d4
    b.ge 1b
    fcmp d18, d2
    b.lt 1b
    fcmp d18, d5
    b.ge 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _veh_interact(EN*, w1 1 when the player sneaks) -> w0 1 when the right click was for it: the player gets in, or
; its chest opens (AbstractBoat.interact, AbstractChestBoat.interact)
FN _veh_interact
    ENTER
    mov x19, x0
    mov w21, w1
    bl Lkind
    mov w22, w0
    and w9, w0, #VK_CLASS
    cmp w9, #VC_CART
    b.ne 2f
    bl Lcart_click
    LEAVE
2:  cmp w9, #VC_BOAT
    b.eq 3f
    cbnz w9, 9f
    mov x0, x19
    mov w1, w21
    bl _mount_interact
    LEAVE
3:  bl Lroom
    mov w23, w0
    tst w22, #VK_CHEST
    b.eq 1f
    cbnz w21, 5f
    cbz w23, 5f
1:  cbnz w21, 9f
    cbz w23, 9f
    ldr s0, [x19, #B_OOC]
    LITS s1, 0x42700000             ; 60
    fcmp s0, s1
    b.ge 9f
    bl Lget_in
    LEAVE
5:  bl Lopen_hold
    mov w0, #0
    bl _sv_swing
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lget_in(x19 EN*, w22 its _veh_kind) -> w0 1: the player sits down in it
Lget_in:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lride_clear
    ldr w0, [x19, #EN_ID]
    MOV32 w1, PLAYER_ID
    bl _veh_link
    cbz w0, 1f
    ADR x9, _veh_ride
    ldr w10, [x19, #EN_ID]
    stp w10, w22, [x9, #VR_ID]
    mov w0, #TR_STARTED_RIDING      ; no mob gets in while the player sits in it, so this is the only place
    bl _adv_player
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; Lroom(x19 EN*, w22 its _veh_kind) -> w0 1 when one more fits in (AbstractBoat.canAddPassenger)
Lroom:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #B_STATUS]
    sub w9, w9, #BS_UNDER
    cmp w9, #1
    mov w0, #0
    b.ls 1f
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    mov w9, #2
    tst w22, #VK_CHEST
    csinc w9, w9, wzr, eq           ; 2, with a chest 1
    cmp w0, w9
    cset w0, lo
1:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- blows

; _veh_hurt(EN*, w1 damage type, s0 amount, x2 attacker: EN*, 1 the player, 0) -> w0 1: VehicleEntity.hurtServer
FN _veh_hurt
    ENTER 16
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ADR x21, _ent_g
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.eq 1f
    cmp w1, #256
    b.hs 9f
    ldr x9, [x21, #G_DMG]
    ldr w9, [x9, w1, uxtw #2]
    tst w9, #DB_NOINVUL
    b.eq 9f
1:  mov w22, #0                     ; 1 = a creative player's
    cmp x2, #1
    b.ne 2f
    ldr x9, [x21, #G_PLAYER]
    cbz x9, 2f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w22, eq
2:  ; TNT in a cart does not break by fire and blasts, it is lit
    mov w23, #0
    mov x24, x2
    str s0, [sp]
    bl Lcartkind
    and w25, w0, #VK_TNT
    cbz w25, 21f
    cmp w1, #256
    b.hs 21f
    ldr x9, [x21, #G_DMG]
    ldr w9, [x9, w1, uxtw #2]
    and w23, w9, #DB_FIRE
    ADR x9, cart_ids
    ldr w0, [x9, #CI_BLAST]
    bl _tag_has
    orr w23, w23, w0
21: ldr s0, [sp]
    ldr w9, [x19, #V_HDIR]
    neg w9, w9
    str w9, [x19, #V_HDIR]
    mov w9, #10
    str w9, [x19, #V_HURT]
    fmov s1, #10.0
    fmul s0, s0, s1
    ldr s1, [x19, #V_DMG]
    fadd s0, s1, s0
    str s0, [x19, #V_DMG]
    LITS s1, 0x42200000             ; 40
    fcmp s0, s1
    cset w9, gt
    orr w9, w9, w22
    orr w9, w9, w23
    cbz w9, 3f
    cbz w25, 25f
    cbnz w23, 22f
    bl Lspeed2
    LITSD 1, 0x3c23d70a             ; 0.01
    fcmp d0, d1
    b.lt 25f
22: ldr w9, [x19, #V_FUSE]
    cbnz w9, 3f
    mov w0, #0
    cbz x24, 24f
    MOV32 w0, PLAYER_ID
    cmp x24, #1
    b.eq 24f
    ldr w0, [x24, #EN_ID]
24: bl Lcart_prime
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    mov w22, w0
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    add w9, w0, w22
    add w9, w9, #1
    str w9, [x19, #V_FUSE]
    b 3f
25: mov w0, w22
    bl Ldestroy
3:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Ldestroy(x19 EN*, w0 1 = without its item): it breaks
Ldestroy:
    ENTER SK_SIZE
    mov w21, w0
    mov x0, x19
    mov w1, #1 | 4                  ; its lead falls, also one that still waits for its holder
    bl _lead_drop
    mov w0, #1
    bl Leject
    ldr w0, [x19, #EN_ID]
    bl _sv_vehicle_gone             ; its menu
    mov x0, x19
    mov w1, #0
    bl _veh_unpack
    mov w22, w1
    mov w0, #0
    bl Lspill
    ADR x20, _ent_g
    cbnz w21, 5f
    ldr w9, [x20, #G_LUTRULE]
    cbnz w9, 5f
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    cbz x0, 5f
    bl _item_find
    tbz w0, #31, 1f
    ADR x9, cart_ids                ; a spawner's cart leaves a plain one
    ldr w0, [x9, #CI_PLAIN]
    tbnz w0, #31, 5f
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    stp w0, w9, [sp, #SK_ITEM]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    cbz w22, 5f
    mov w0, #1
    bl Lspill                       ; chestVehicleDestroyed goes over the empty slots once more
5:  mov x0, x19
    bl _ent_remove
    LEAVE

; Leject(x19 EN*, w0 1 when it is going away): everybody gets off, who got on last first
Leject:
    ENTER
    mov w20, w0
    ldr w22, [x19, #EN_ID]
1:  ADR x9, veh_links
    ADR x10, veh_nlinks
    ldr w10, [x10]
2:  cbz w10, 9f
    sub w10, w10, #1
    ldr x11, [x9, w10, uxtw #3]
    cmp w11, w22
    b.ne 2b
    lsr x23, x11, #32
    MOV32 w13, PLAYER_ID
    cmp w23, w13
    b.eq 3f
    mov w0, w23
    bl _ent_by_id
    cbz x0, 4f
    mov x21, x0
    mov w0, w20
    bl Lgets_off
    b 1b
4:  mov w0, w23
    bl _veh_unlink
    b 1b
3:  mov w0, w20
    bl _veh_leave
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- the tick of a boat

; _veh_tick(EN*): what the entity list calls: the boat moves unless the player steers it (then _veh_ride_tick moved it),
; and what a server does to every boat (tick_boats, boat_server_passes)
FN _veh_tick
    ENTER 64
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ADR x28, _ent_g
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    mov w22, w1                     ; the player is aboard
    mov w23, w1                     ; and steers
    cbz w22, 1f
    ldr x9, [x28, #G_VIT]
    cbz x9, 1f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w23, gt
1:  cbnz w23, 2f
    mov x0, x19
    bl _veh_wear_off
2:  ldr w9, [x19, #EN_FIRE]         ; Entity.baseTick
    cmp w9, #0
    b.le 3f
    sub w10, w9, #1
    str w10, [x19, #EN_FIRE]
    mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 3f
    mov x0, x19
    ldr w1, [x28, #G_DONFIRE]
    fmov s0, #1.0
    mov x2, #0
    bl _veh_hurt
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
3:  bl Lvoid
    cbnz w0, 9f
4:  mov x0, x19                     ; the end of baseTick
    bl _lead_tick
    cbnz w23, 5f
    mov x0, x19
    mov w1, #0
    bl _veh_boat_move
    mov x0, x19
    bl _ent_moved
5:  cbnz w22, 6f
    bl Linlava
    cbz w0, 6f
    mov w0, #2
    bl Lburn
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
6:  ldr s0, [x19, #B_OOC]
    LITS s1, 0x42700000             ; 60
    fcmp s0, s1
    b.lt 7f
    mov w0, #0
    bl Leject
7:  bl Lcolumns
    bl Lcontacts
9:  LEAVE

; Linlava(x19 EN*, x20 LVL*) -> w0 1 when its box is in lava
Linlava:
    ENTER 48
    BOXOF x19
    LITD d6, L1em5
    DEFLATE
    STBOX sp
    fcvtms w21, d0
    fcvtms w24, d3
    fcvtms w22, d1
    fcvtms w25, d4
    fcvtms w23, d2
    fcvtms w26, d5
1:  mov w27, w22
2:  ldr d0, [sp, #16]
    fcvtms w23, d0
3:  mov x0, x20
    mov w1, w21
    mov w2, w27
    mov w3, w23
    bl _ent_fluid_at
    cmp w0, #2
    b.ne 4f
    scvtf d1, w27
    fcvt d0, s0
    fadd d0, d1, d0
    ldr d1, [sp, #8]
    fcmp d1, d0
    b.mi 5f
4:  add w23, w23, #1
    cmp w23, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    mov w0, #0
    LEAVE
5:  mov w0, #1
    LEAVE

; Lburn(x19 EN*, x20 LVL*, w0 n): lava burns it n times
Lburn:
    ENTER
    ADR x28, _ent_g
    mov w21, w0
6:  mov x0, x19
    ldr w1, [x28, #G_DLAVA]
    fmov s0, #4.0
    mov x2, #0
    bl _veh_hurt
    cbz w0, 7f
    add x0, x20, #LVL_RNG
    bl _lr_float
    LITS s1, F_0_4
    fmul s0, s0, s1
    fmov s1, #2.0
    fadd s4, s1, s0
    LITS s3, F_0_4
    ADR x9, veh_snd
    ldr w1, [x9, #8]
    tbnz w1, #31, 7f
    mov x0, x20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _lvl_sound
7:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    subs w21, w21, #1
    b.ne 6b
8:  LEAVE

; Lcolumns(x19 EN*, x20 LVL*): bubble columns: inside one it is pushed, on top of one it wobbles for 60 ticks and is
; then thrown up or pulled down (boat_bubble_tick)
.set CL_LO, 0
.set CL_HI, 12
Lcolumns:
    ENTER 32
    BOXOF x19
    LITSD 6, F_1EM5
    DEFLATE
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #CL_LO]
    str w11, [sp, #CL_LO+8]
    fcvtms w9, d3
    fcvtms w10, d4
    fcvtms w11, d5
    stp w9, w10, [sp, #CL_HI]
    str w11, [sp, #CL_HI+8]
    mov w28, #2                     ; applyEffectsFromBlocks comes twice
1:  ldr w21, [sp, #CL_LO]
2:  ldr w22, [sp, #CL_LO+4]
3:  ldr w23, [sp, #CL_LO+8]
4:  mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _ent_block
    tst w1, #CB_BUBBLE
    b.eq 6f
    ubfx w24, w1, #5, #1            ; CB_BUBDOWN
    mov x0, x20
    mov w1, w21
    add w2, w22, #1
    mov w3, w23
    bl _lvl_get
    STATE x9, w0
    ldrb w10, [x9, #ST_FLUID]
    ldr w9, [x9, #ST_FLAGS]
    and w9, w9, #SF_COLLIDES
    orr w9, w9, w10
    cbz w9, 5f
    ldr d0, [x19, #EN_VEL+8]
    cbz w24, 41f
    LITD d1, Lp03
    fsub d0, d0, d1
    LITD d1, Lp3
    fneg d1, d1
    fmaxnm d0, d1, d0
    b 42f
41: LITD d1, Lp06
    fadd d0, d0, d1
    LITD d1, Lp7
    fminnm d0, d1, d0
42: str d0, [x19, #EN_VEL+8]
    b 6f
5:  ; on top of it
    lsl w9, w24, #1
    orr w9, w9, #1
    str w9, [x19, #B_BFLAGS]
    ldr w9, [x19, #B_BTIME]
    mov w10, #60
    cmp w9, #0
    csel w9, w10, w9, eq
    str w9, [x19, #B_BTIME]
    ldr w9, [x19, #B_STATUS]
    sub w9, w9, #BS_UNDER
    cmp w9, #1
    b.ls 6f
    add x0, x20, #LVL_RNG
    mov w1, #100
    bl _lr_bound
    cbnz w0, 6f
    add x0, x20, #LVL_RNG
    bl _lr_float
    LITS s1, F_0_4
    fmul s0, s1, s0
    LITS s1, F_0_8
    fadd s4, s1, s0
    fmov s3, #1.0
    ADR x9, veh_snd
    ldr w1, [x9, #12]
    tbnz w1, #31, 6f
    mov x0, x20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _lvl_sound
6:  add w23, w23, #1
    ldr w9, [sp, #CL_HI+8]
    cmp w23, w9
    b.le 4b
    add w22, w22, #1
    ldr w9, [sp, #CL_HI+4]
    cmp w22, w9
    b.le 3b
    add w21, w21, #1
    ldr w9, [sp, #CL_HI]
    cmp w21, w9
    b.le 2b
    subs w28, w28, #1
    b.ne 1b
    ; tickBubbleColumn
    ldr w9, [x19, #B_BFLAGS]
    ldr w10, [x19, #B_BTIME]
    tst w9, #1
    csel w10, w10, wzr, ne
    str w10, [x19, #B_BTIME]
    cmp w10, #0
    b.le 8f
    sub w10, w10, #1
    str w10, [x19, #B_BTIME]
    and w11, w9, #2
    str w11, [x19, #B_BFLAGS]
    cbnz w10, 8f
    cbz w11, 7f
    mov w0, #0
    bl Leject
    ldr d0, [x19, #EN_VEL+8]
    LITD d1, Lp7
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
    b 8f
7:  LITD d0, Lp6
    str d0, [x19, #EN_VEL+8]
8:  ; the wobble a client shows
    ldr w9, [x19, #B_BTICK]
    add w9, w9, #1
    str w9, [x19, #B_BTICK]
    ldr w10, [x19, #B_BTIME]
    ldr s8, [x19, #B_BMULT]
    LITS s0, F_0_05
    LITS s1, 0xbdcccccd             ; -0.1
    cmp w10, #0
    fcsel s0, s0, s1, gt
    fadd s8, s8, s0
    movi d0, #0
    fmov s1, #1.0
    fmaxnm s8, s8, s0
    fminnm s8, s8, s1
    str s8, [x19, #B_BMULT]
    ldr w10, [x19, #B_BANG]
    str w10, [x19, #B_BANGO]
    scvtf d0, w9
    fmov d1, #0.5
    fmul d0, d1, d0
    bl _sin
    fcvt s0, d0
    fmov s1, #10.0
    fmul s0, s1, s0
    fmul s0, s0, s8
    str s0, [x19, #B_BANG]
    LEAVE

; Lcontacts(x19 EN*, x20 LVL*): what the boat touches is pushed away, and an empty boat the other way
; (boat_contacts). A mob it touches gets in while no player is aboard.
.set CT_AREA, 0
.set CT_BOX, 48
.set CT_ALL, 96
.set CT_OTHER, 144
.set CT_PLAYER, 192
.set CT_MAX, 196
.set CT_UNDER, 200
Lcontacts:
    ENTER 208
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    mov w28, w0
    str w1, [sp, #CT_PLAYER]
    mov x0, x19
    bl Lkind
    mov w9, #2
    tst w0, #VK_CHEST
    csinc w9, w9, wzr, eq
    ldr w10, [x19, #B_STATUS]
    sub w10, w10, #BS_UNDER
    cmp w10, #1
    cset w10, ls
    stp w9, w10, [sp, #CT_MAX]
    BOXOF x19
    STBOX sp, CT_BOX
    fmov d16, d1
    fmov d17, d4
    LITSD 6, F_0_2
    LITSD 7, 0xbc23d70a             ; -0.01
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d6
    STBOX sp, CT_AREA
    fmov d1, d16
    fmov d4, d17
    STBOX sp, CT_ALL
    mov x0, x20
    add x1, sp, #CT_ALL
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    mov w25, w0
    ADR x26, veh_near
    mov w1, w25
    bl Lby_join
1:  cbz w25, 6f
    sub w25, w25, #1
    ldr x27, [x26], #8
    cmp x27, x19
    b.eq 1b
    ldr w9, [x27, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    BOXOF x27
    STBOX sp, CT_OTHER
    mov x0, x27
    bl Lkind
    and w21, w0, #VK_CLASS
    cbnz w21, 2f
    mov x0, x27
    bl Lpushable
    cbz w0, 1b
    mov x0, x27
    bl _veh_root
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 1b
2:  add x9, sp, #CT_OTHER
    mov x10, sp
    mov w22, #0                     ; how many pushes
    MISS x9, x10, 3f
    mov w22, #1
    cbnz w21, 4f
    ; does it get in? One that could, but may not yet, is not pushed either
    ldr w9, [sp, #CT_PLAYER]
    cbnz w9, 3f
    ldr w9, [sp, #CT_MAX]
    cmp w28, w9
    b.hs 3f
    ldr w0, [x27, #EN_ID]
    bl _veh_of
    cbnz w0, 3f
    ldr s0, [x27, #EN_WIDTH]
    LITS s1, 0x3fb00000             ; 1.375
    fcmp s0, s1
    b.pl 3f
    ADR x0, veh_noboard
    ldr w0, [x0]
    ldr w1, [x27, #EN_TYPE]
    bl _tag_has
    cbnz w0, 3f
    ldr w9, [sp, #CT_UNDER]
    cbnz w9, 1b
    ldr w9, [x27, #EN_TYPE]
    and w9, w9, #255
    ADR x10, veh_rider
    ldr w9, [x10, w9, uxtw #2]
    tst w9, #RF_NEVER
    b.ne 1b
    ADR x9, veh_ticks
    ldr w9, [x9]
    ldr w10, [x27, #E_RREADY]
    cmp w9, w10
    b.lt 1b
    mov x0, x27
    bl Lboard
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    mov w28, w0
    b 1b
3:  cbnz w21, 4f                    ; vehicles only by the wider box
    add x9, sp, #CT_OTHER
    add x10, sp, #CT_BOX
    MISS x9, x10, 4f
    add w22, w22, #1
4:  ; AbstractBoat.push: another boat while it is below this one's top, else what stands no higher
    ldr d0, [sp, #CT_OTHER+8]
    ldr d1, [sp, #CT_BOX+8]
    ldr d2, [sp, #CT_BOX+32]
    cmp w21, #VC_BOAT
    b.eq 41f
    fcmp d0, d1
    b.gt 1b
    b 5f
41: fcmp d0, d2
    b.pl 1b
5:  cbz w22, 1b
    sub w22, w22, #1
    ldr d0, [x27, #EN_POS]
    ldr d1, [x27, #EN_POS+16]
    bl Limpulse
    cbz w0, 1b
    bl Lrecoil
    ldr w0, [x27, #EN_ID]           ; who carries somebody stays
    stp d0, d1, [sp, #CT_OTHER+16]
    bl _veh_count
    ldp d0, d1, [sp, #CT_OTHER+16]
    cbnz w0, 5b
    ldr d2, [x27, #EN_VEL]
    ldr d3, [x27, #EN_VEL+16]
    fadd d2, d2, d0
    fadd d3, d3, d1
    str d2, [x27, #EN_VEL]
    str d3, [x27, #EN_VEL+16]
    b 5b
6:  ; the player beside it
    mov w0, #0
    bl Lplayer_out
    cbz w0, 9f
    STBOX sp, CT_OTHER
    ldr d6, [sp, #CT_BOX+8]
    fcmp d1, d6
    b.gt 9f
    add x9, sp, #CT_OTHER
    mov x10, sp
    mov w22, #0
    MISS x9, x10, 7f
    mov w22, #1
7:  add x9, sp, #CT_OTHER
    add x10, sp, #CT_BOX
    MISS x9, x10, 8f
    add w22, w22, #1
8:  cbz w22, 9f
    sub w22, w22, #1
    ldp d0, d1, [sp, #CT_OTHER]     ; the middle of the box
    ldp d1, d2, [sp, #CT_OTHER+16]
    ldr d3, [sp, #CT_OTHER+40]
    fadd d0, d0, d2
    fadd d1, d1, d3
    fmov d4, #0.5
    fmul d0, d0, d4
    fmul d1, d1, d4
    bl Limpulse
    cbz w0, 9f
    bl Lrecoil
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr d2, [x9, #PL_VEL]
    ldr d3, [x9, #PL_VEL+16]
    fadd d2, d2, d0
    fadd d3, d3, d1
    str d2, [x9, #PL_VEL]
    str d3, [x9, #PL_VEL+16]
    b 8b
9:  LEAVE

; Lby_join(w1 n): veh_near in the order in which they joined the level. Leaf
Lby_join:
    ADR x9, veh_near
    mov w10, #1
1:  cmp w10, w1
    b.hs 9f
    ldr x11, [x9, w10, uxtw #3]
    ldr x12, [x11, #E_SEQ]
    mov w13, w10
2:  sub w14, w13, #1
    ldr x15, [x9, w14, uxtw #3]
    ldr x16, [x15, #E_SEQ]
    cmp x16, x12
    b.ls 3f
    str x15, [x9, w13, uxtw #3]
    mov w13, w14
    cbnz w13, 2b
3:  str x11, [x9, w13, uxtw #3]
    add w10, w10, #1
    b 1b
9:  ret

; Lrecoil(x19 EN*, d0 x, d1 z, w28 passengers): an empty boat goes the other way. Leaf, keeps d0 and d1
Lrecoil:
    cbnz w28, 1f
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fsub d2, d2, d0
    fsub d3, d3, d1
    str d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
1:  ret

; Limpulse(x19 EN*, d0 x, d1 z of the other) -> w0 1, d0 x, d1 z: Entity.push. Leaf
Limpulse:
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fabs d2, d0
    fabs d3, d1
    fmaxnm d2, d2, d3
    LITSD 3, 0x3c23d70a             ; 0.01
    mov w0, #0
    fcmp d2, d3
    b.lt 1f
    fsqrt d2, d2
    fdiv d0, d0, d2
    fdiv d1, d1, d2
    fmov d4, #1.0
    fdiv d3, d4, d2
    fminnm d3, d3, d4
    LITSD 5, F_0_05
    fmul d0, d0, d3
    fmul d0, d0, d5
    fmul d1, d1, d3
    fmul d1, d1, d5
    mov w0, #1
1:  ret
.include "advance.inc"
.include "cart.inc"

; without mount.s nobody rides a mob
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                     ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _mmenu_open, _mount_init, _mount_deaths, _mount_seat, _mount_ride_tick, _mount_left, _mount_interact, _mob_seat
.globl \f
.weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.globl _mount_stat
.weak_definition _mount_stat
_mount_stat:
    mov w0, #-1
    ret
.globl _mount_exit
.weak_definition _mount_exit
_mount_exit:                    ; on top of it
    mov w0, #2
    ret
.text
.include "leadweak.inc"
.endif
