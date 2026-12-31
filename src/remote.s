; Playing on a server: the counterpart of survive.s for a world that somebody else simulates. Ties net.s, play.s and
; chunkwire.s to the chunk store, the entities, the inventory, the menus and the screens. Main thread.
; The interface and what main.s has to do: docs/PARITY-remote.md.
;
; Sources in reference/horizon/crates/horizon-client/src: game/network/remote/.. (joining, chunks, the order of a
; tick), game/network/remote_*.rs, mining.rs, menu.rs; the fallback of missing skylight is horizon-world's.
;
; Nothing here reads or writes a file. In a server's world stream.s neither loads, generates nor saves.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "fish.inc"
.include "maps.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"

; chunkwire.s
.set CWC_CTX, 0
.set CWC_BEGIN, 8
.set CWC_SECTION, 16
.set CWC_BIOME, 24
.set CWC_LIGHT, 32
.set CWC_BLOCKENT, 48
.set CWC_END, 56
.set CWC_FORGET, 72
.set CWC_NSTATES, 80
.set CWC_NBIOMES, 84
.set CWC_NSECT, 88
.set CWC_SIZE, 96
; net.s
.set NRG_COUNT, 16              ; RG_COUNT there; parity.inc has another record of that name
; nbt.s
.set NV_PTR, 0
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_LIST, 9

.set MAXSLOT, 90                ; MS records in an MN
.set BIOCAP, 1024
.set CHATCAP, 128
.set BLKCAP, 4096
.set DEFAULT_PORT, 25565
.set MAXBOSS, 16
.set BO_ID, 0
.set BO_PROGRESS, 8             ; f32
.set BO_COLOR, 12               ; and the overlay
.set BO_FLAGS, 20              ; 1 dark sky, 2 music, 4 fog
.set BO_SIZE, 24

.globl _rm_active, _rm_error, _rm_view, _rm_swings
; The server's answer to _play_client_command(2): fn(const {cstr name, cstr value}[], w1 how many), or 0. They last for the call
.globl _rm_rules_fn
.zerofill __DATA,__common,_rm_rules_fn,8,3
.zerofill __DATA,__common,_rm_active,4,2        ; 0 no, 1 connecting, 2 configuring or loading, 3 playing
.zerofill __DATA,__common,_rm_error,512,3       ; why the last connection ended, "" while it has not
.zerofill __DATA,__common,_rm_view,4,2          ; chunks drawn around the player, for the fog
.comm _view_stuck,16,3             ; view.s: i32 arrows and stingers in the own body, ticks
.comm _view_shoulders,4,2         ; and the parrots on it
.zerofill __DATA,__common,_rm_swings,4,2        ; counts the swings of the player's own arm
.zerofill __DATA,__bss,rm_pcb,PCB_SIZE,3
.zerofill __DATA,__bss,rm_cwc,CWC_SIZE,3
.zerofill __DATA,__bss,rm_on,145*8,3
.zerofill __DATA,__bss,rm_pl,8,3
.zerofill __DATA,__bss,rm_lvlkeep,64,3          ; _lvl_main's fields before the connection
.zerofill __DATA,__bss,rm_host,256,3
.zerofill __DATA,__bss,rm_title,256,3           ; of the menu that opens
.zerofill __DATA,__bss,rm_cause,512,3
.zerofill __DATA,__bss,rm_chunk,8,3             ; the chunk whose packet is read
.zerofill __DATA,__bss,rm_above,256,4           ; its sky light above the store, sky << 4
.zerofill __DATA,__bss,rm_cellbio,NSECT*64,4    ; its biomes per 4x4x4 cell, bottom up, y z x
.zerofill __DATA,__bss,rm_clue,3*128,3     ; names of the enchantments a table offers
.zerofill __DATA,__bss,rm_biomes,BIOCAP,3       ; the server's biome id -> BIOME_*
.zerofill __DATA,__bss,rm_chatkeys,CHATCAP*64,3
.zerofill __DATA,__bss,rm_inter,BLKCAP,3        ; by block id: 1 = a click on it does something
.zerofill __DATA,__bss,rm_box,54*SK_SIZE,4      ; the slots of a container of the server
.zerofill __DATA,__bss,rm_snap,MAXSLOT*SK_SIZE,4
.zerofill __DATA,__bss,rm_changed,MAXSLOT*16,3
.zerofill __DATA,__bss,rm_boss,MAXBOSS*BO_SIZE,3   ; what _ui_boss has to be told again
.zerofill __DATA,__bss,rm_eye,48,4              ; f64 eye[3], direction[3]
; everything else
.zerofill __DATA,__bss,rm,128,4
.set M_ENTERED, 0               ; _sv_enter was called
.set M_FAIL, 4                  ; _rm_error says why the game itself has to end the connection
.set M_QUIET, 8                 ; we change the screens ourselves: UA_CANCEL and UA_CLOSED mean nothing
.set M_RADIUS, 12               ; what the player asked for
.set M_RUNNING, 16              ; the stream runs
.set M_SECOFF, 20               ; i32 store section of the dimension's lowest one
.set M_PLACED, 24               ; the chunk being read is in the store
.set M_SKYMASK, 28              ; its sections that came with sky light
.set M_KIND, 32                 ; 0 chunk, 1 light
.set M_SEL, 36                  ; i32 hotbar slot both sides knew last
.set M_SWALLOW, 40              ; the left button went into an entity: nothing until it is up
.set M_DAYRATE, 44              ; 1 while the server's clock runs
.set M_WATER, 48                ; state
.set M_NBLK, 52
.set M_LASTDAY, 56              ; i64
.set M_HIT, 64                  ; EN* in front of the player
.set M_HITDIST, 72              ; f64
.set M_ZOMBIFIES, 80            ; piglins turn into zombies in this dimension
.set M_PERM, 84                 ; the player's operator level, 0 to 4
.set M_CHARGED, 88              ; id of minecraft:charged_projectiles
.set M_GATE, 92                 ; block id of the End gateway
.set M_CONDUCT, 96              ; 1 while the player reads the server's rules
.set M_USESLOT, 112             ; slot and item id of what the player began to use
.set M_USEITEM, 116
.set M_FELT, 104                ; i64 1 + game time the player's charged spear hit something, 0 never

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
; field of rm. Clobbers x17
.macro LDM r, f
    ADR x17, rm
    ldr \r, [x17, #\f]
.endm
.macro STM r, f
    ADR x17, rm
    str \r, [x17, #\f]
.endm
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm
; The code between changes the screens without the game hearing of it
.macro QUIET
    mov w17, #1
    ADR x16, rm
    str w17, [x16, #M_QUIET]
.endm
.macro LOUD
    ADR x16, rm
    str wzr, [x16, #M_QUIET]
.endm
.macro FAILTEXT text
    CSTR x0, "\text"
    bl Lfailtext
.endm
Lfailtext: ; (x0 cstr): the first reason stays
    ADR x9, _rm_error
    ldrb w10, [x9]
    mov w11, #1
    STM w11, M_FAIL
    cbnz w10, 1f
    mov x1, x0
    mov x0, x9
    mov x2, #512
    b _strlcpy
1:  ret

; _rm_fail(cstr): the game itself ends the connection with the next frame, for that reason
FN _rm_fail
    PUSH
    bl Lfailtext
    POP

; ---------------------------------------------------------------- start

.section __TEXT,__const
; Block classes whose blocks take the click (useWithoutItem). Iron doors and trapdoors are taken out by name.
classes:
.macro CL n
    .asciz "\n"
.endm
    CL ChestBlock
    CL TrappedChestBlock
    CL CopperChestBlock
    CL WeatheringCopperChestBlock
    CL EnderChestBlock
    CL BarrelBlock
    CL ShulkerBoxBlock
    CL FurnaceBlock
    CL BlastFurnaceBlock
    CL SmokerBlock
    CL CraftingTableBlock
    CL CrafterBlock
    CL HopperBlock
    CL DispenserBlock
    CL DropperBlock
    CL DoorBlock
    CL WeatheringCopperDoorBlock
    CL TrapDoorBlock
    CL WeatheringCopperTrapDoorBlock
    CL FenceGateBlock
    CL LeverBlock
    CL ButtonBlock
    CL StandingSignBlock
    CL WallSignBlock
    CL CeilingHangingSignBlock
    CL WallHangingSignBlock
    CL BedBlock
    CL AnvilBlock
    CL EnchantingTableBlock
    CL GrindstoneBlock
    CL StonecutterBlock
    CL LoomBlock
    CL CartographyTableBlock
    CL SmithingTableBlock
    CL BrewingStandBlock
    CL BeaconBlock
    CL NoteBlock
    CL RepeaterBlock
    CL ComparatorBlock
    CL DaylightDetectorBlock
    CL DragonEggBlock
    CL CommandBlock
    .byte 0
.set BIOME_PACK, 10             ; CH_BIOME from here on: biome id of the pack + 10 (biomecol.s)
; for a biome the pack does not have: part of its name -> BIOME_*, the first that fits
biomewords:
.macro BW id, w
    .byte \id
    .asciz "\w"
.endm
    BW BIOME_OCEAN, ocean
    BW BIOME_OCEAN, river
    BW BIOME_BEACH, beach
    BW BIOME_BEACH, shore
    BW BIOME_SNOWY, snowy
    BW BIOME_SNOWY, frozen
    BW BIOME_SNOWY, ice
    BW BIOME_BIRCH_FOREST, birch
    BW BIOME_TAIGA, taiga
    BW BIOME_SWAMP, swamp
    BW BIOME_DESERT, desert
    BW BIOME_DESERT, badlands
    BW BIOME_MOUNTAINS, peaks
    BW BIOME_MOUNTAINS, windswept
    BW BIOME_MOUNTAINS, slopes
    BW BIOME_FOREST, forest
    BW BIOME_FOREST, grove
    BW BIOME_FOREST, jungle
    .byte 255
; menu type -> MK_*, stacks of its own
menutypes:
.macro MT kind, n, name
    .byte \kind, \n
    .asciz "minecraft:\name"
.endm
    MT MK_CHEST, 9, generic_9x1
    MT MK_CHEST, 18, generic_9x2
    MT MK_CHEST, 27, generic_9x3
    MT MK_CHEST, 36, generic_9x4
    MT MK_CHEST, 45, generic_9x5
    MT MK_CHEST, 54, generic_9x6
    MT MK_DISPENSER, 9, generic_3x3
    MT MK_CRAFTING, 0, crafting
    MT MK_FURNACE, 3, furnace
    MT MK_BLAST, 3, blast_furnace
    MT MK_SMOKER, 3, smoker
    MT MK_HOPPER, 5, hopper
    MT MK_SHULKER, 27, shulker_box
    MT MK_CRAFTER, 9, crafter_3x3
    MT MK_LECTERN, 1, lectern
    MT MK_STONECUTTER, 2, stonecutter
    MT MK_ANVIL, 3, anvil
    MT MK_ENCHANT, 2, enchantment
    MT MK_BREWING, 5, brewing_stand
    MT MK_GRINDSTONE, 3, grindstone
    MT MK_SMITHING, 4, smithing
    MT MK_LOOM, 4, loom
    MT MK_CARTOGRAPHY, 3, cartography_table
    MT MK_BEACON, 1, beacon
    MT MK_MERCHANT, 3, merchant
    .byte 255
.text
.p2align 2

; _rm_init() -> 0: the callbacks for play.s. Once, after _pack_open, _blocks_init and _sv_init.
FN _rm_init
    ENTER 16
    ADR x19, rm_pcb
.macro CB s, f
    ADR x9, \f
    str x9, [x19, #\s]
.endm
    ADR x9, _lvl_main
    str x9, [x19, #PCB_CTX]
    CB PCB_ENTER, Lenter
    CB PCB_GET, _lvl_get
    CB PCB_SET, Lset
    CB PCB_HITS, Lhits
    CB PCB_BROKEN, Lbroken
    CB PCB_HAVE, Lhave
    CB PCB_CHAT, Lchat
    CB PCB_TEXT, Ltext
    CB PCB_SLOT, Lslot
    CB PCB_MOVED, Lmoved
    CB PCB_STATE, Lstate
    CB PCB_META, Lmeta
    CB PCB_SPAWN, Lspawned
    CB PCB_REMOVE, Lgone
    CB PCB_CWC, rm_cwc
    CB PCB_VT, _sv_vit
    CB PCB_IV, _sv_inv
    CB PCB_ON, rm_on
    ADR x19, rm_cwc
    ADR x9, _lvl_main
    str x9, [x19, #CWC_CTX]
    CB CWC_BEGIN, Lcw_begin
    CB CWC_SECTION, Lcw_section
    CB CWC_BIOME, Lcw_biome
    CB CWC_LIGHT, Lcw_light
    CB CWC_BLOCKENT, Lcw_blockent
    CB CWC_END, Lcw_end
    CB CWC_FORGET, Lcw_forget
    LDW 9, _st_count
    str w9, [x19, #CWC_NSTATES]
    mov w9, #NSECT
    str w9, [x19, #CWC_NSECT]
    ADR x19, rm_on
    CB 3*8, Lon_animate
    CB 7*8, Lon_blockent
    CB 8*8, Lon_blockevent
    CB 10*8, Lon_boss
    CB 15*8, Lon_cleartitles
    CB 20*8, Lon_data
    CB 23*8, Lon_cooldown
    CB 35*8, Lon_entevent
    CB 37*8, _pt_on_explode
    CB 43*8, Lon_mount
    CB 44*8, Lon_hurt
    CB 48*8, Lon_event
    CB 49*8, _pt_on_particles
    CB 51*8, _tab_login
    CB 54*8, Lon_offers
    CB 60*8, Lon_book
    CB 61*8, Lon_open
    CB 62*8, Lon_sign
    CB 65*8, _bw_on_ghost
    CB 66*8, Lon_abilities
    CB 76*8, _bw_on_add
    CB 77*8, _bw_on_remove
    CB 78*8, _bw_on_settings
    CB 81*8, Lon_unscore
    CB 96*8, Lon_camera
    CB 98*8, Lon_radius
    CB 101*8, Lon_display
    CB 85*8, _at_on_respawn
    CB 135*8, _at_on_attributes
    CB 142*8, _loc_on_waypoint
    CB 53*8, Lon_map
    CB 41*8, Lon_rules
    CB 6*8, _crk_on_packet
    CB 45*8, _bd_on_packet
    CB 91*8, _bd_on_packet
    CB 92*8, _bd_on_packet
    CB 93*8, _bd_on_packet
    CB 94*8, _bd_on_packet
    CB 95*8, _bd_on_packet
    CB 103*8, Lon_leash
    CB 105*8, Lon_equipment
    CB 109*8, Lon_objective
    CB 110*8, _ride_on_passengers
    CB 112*8, Lon_team
    CB 113*8, Lon_score
    CB 116*8, Lon_time
    CB 118*8, Lon_times
    CB 119*8, Lon_sound_ent
    CB 120*8, Lon_sound
    CB 133*8, Lon_transfer
    CB 134*8, _aw_on_update
    ADR x0, rm_pcb
    bl _play_init
    bl Ltypes
    CSTR x0, "minecraft:water"
    bl _st_find
    STM w0, M_WATER
    CSTR x0, "minecraft:data_component_type"
    CSTR x1, "minecraft:charged_projectiles"
    bl _reg_find
    STM w0, M_CHARGED
    CSTR x0, "minecraft:end_gateway"
    bl _blk_find
    STM w0, M_GATE
    mov w9, #12
    STM w9, M_RADIUS

    ; which blocks take a click
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    mov x19, x0
    ldr x9, [sp]
    lsr x20, x9, #6                 ; BK_SIZE
    mov w9, #BLKCAP
    cmp w20, w9
    csel w20, w20, w9, lo
    STM w20, M_NBLK
    ADR x21, rm_inter
    mov w22, #0
1:  cmp w22, w20
    b.hs 8f
    ldr w0, [x19, #BK_CLASS]
    bl _pack_str
    mov x23, x0
    ADR x24, classes
2:  ldrb w9, [x24]
    cbz w9, 4f
    mov x0, x23
    mov x1, x24
    bl _strcmp
    cbz w0, 3f
    mov x0, x24
    bl _strlen
    add x24, x24, x0
    add x24, x24, #1
    b 2b
3:  ldr w0, [x19, #BK_NAME]
    bl _pack_str
    mov x23, x0
    CSTR x1, "minecraft:iron_door"
    bl _strcmp
    cbz w0, 4f
    mov x0, x23
    CSTR x1, "minecraft:iron_trapdoor"
    bl _strcmp
    cbz w0, 4f
    mov w9, #1
    strb w9, [x21, w22, uxtw]
4:  add x19, x19, #BK_SIZE
    add w22, w22, #1
    b 1b
8:  mov w0, #0
    LEAVE
.if BK_SIZE != 64
    .error "BK_SIZE changed"
.endif

; ---------------------------------------------------------------- joining and leaving

; _rm_connect(cstr address, cstr player name) -> 0, or -1 with the reason in _rm_error. The address is host, host:port,
; an IPv6 address or [IPv6]:port. A local world must have been saved and left before.
FN _rm_connect
    ENTER
    mov x19, x0
    mov x20, x1
    bl _rm_leave
    ADR x9, _rm_error
    strb wzr, [x9]
    STM wzr, M_FAIL
1:  ldrb w9, [x19]                  ; spaces around it come from pasting
    cmp w9, #' '
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  ADR x0, rm_host
    mov x1, x19
    mov x2, #256
    bl _strlcpy
    cmp x0, #256
    b.hs Lbadaddr
    ADR x19, rm_host
    add x9, x19, x0
3:  cmp x9, x19
    b.eq Lbadaddr
    ldrb w10, [x9, #-1]!
    cmp w10, #' '
    b.ne 4f
    strb wzr, [x9]
    b 3b
4:  mov w21, #DEFAULT_PORT
    mov x22, #0                     ; where the port starts
    ldrb w9, [x19]
    cmp w9, #'['
    b.ne 5f
    add x19, x19, #1
    mov x0, x19
    mov w1, #']'
    bl _strchr
    cbz x0, Lbadaddr
    strb wzr, [x0]
    ldrb w9, [x0, #1]
    cbz w9, 7f
    cmp w9, #':'
    b.ne Lbadaddr
    add x22, x0, #2
    b 6f
5:  mov x0, x19
    mov w1, #':'
    bl _strchr
    cbz x0, 7f
    mov x23, x0
    add x0, x0, #1
    mov w1, #':'
    bl _strchr
    cbnz x0, 7f                     ; more than one: an IPv6 address without a port
    strb wzr, [x23]
    add x22, x23, #1
6:  mov w21, #0
    ldrb w9, [x22]
    cbz w9, Lbadaddr
61: ldrb w9, [x22], #1
    cbz w9, 62f
    sub w9, w9, #'0'
    cmp w9, #9
    b.hi Lbadaddr
    mov w10, #10
    madd w21, w21, w10, w9
    mov w10, #65535
    cmp w21, w10
    b.hi Lbadaddr
    b 61b
62: cbz w21, Lbadaddr
7:  ldrb w9, [x19]
    cbz w9, Lbadaddr
    bl _stream_shutdown
    cbz w0, 8f
    FAILTEXT "The open world could not be saved, so it stays open."
    b Lbadconnect
8:  ADR x0, rm_me
    ADR x1, _sb_me
    mov x2, #128
    bl _strlcpy
    ADR x0, _sb_me
    mov x1, x20
    mov x2, #128
    bl _strlcpy
    bl _sb_reset
    bl _aw_clear
    mov w0, #1
    bl _stream_remote
    ADR x9, _lvl_main
    ADR x10, rm_lvlkeep
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    STM wzr, M_ENTERED
    STM wzr, M_RUNNING
    STM wzr, M_SWALLOW
    STM wzr, M_CONDUCT
    bl _play_reset
    LDM w9, M_RADIUS
    add w9, w9, #1                  ; the outermost ring is only there for the meshes of the one before
    ADR x10, _net_view_distance
    str w9, [x10]
    mov w9, #1
    ADR x10, _rm_active
    str w9, [x10]
    mov x0, x19
    mov w1, w21
    mov x2, x20
    bl _net_connect
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    orr w10, w10, #UF_SERVER
    str w10, [x9, #UI_FLAGS]
    ADR x10, rm_cause
    str x10, [x9, #UI_CAUSE]
    QUIET
    mov x0, #0
    bl _ui_connecting
    LOUD
    mov w0, #0
    LEAVE
Lbadaddr:
    FAILTEXT "That is not a server address."
Lbadconnect:
    STM wzr, M_FAIL
    mov w0, #-1
    LEAVE

; _rm_leave(): disconnects and forgets the server's world. _lvl_main is as it was before. Safe at any time.
FN _rm_leave
    PUSH
    ADR x9, _rm_active
    ldr w10, [x9]
    cbz w10, 9f
    str wzr, [x9]
    bl _play_reset                  ; its entities go first
    bl Lents_clear
    ADR x0, _sb_me
    ADR x1, rm_me
    mov x2, #128
    bl _strlcpy
    bl _sb_reset
    bl _aw_clear
    bl _at_reset
    bl _bd_reset
    bl _crk_reset
    ADR x0, _lvl_main
    bl _blk_forget                  ; blocks that pistons still move
    bl _loc_clear                   ; the places of the locator bar
    bl _maps_leave
    bl _net_close
    bl Lmenu_gone
    bl _stream_shutdown
    mov w0, #0
    bl _stream_remote
    STM wzr, M_RUNNING
    ADR x9, _gm_remote_fn
    str xzr, [x9]
    ADR x9, _gm_perm_fn
    str xzr, [x9]
    STM wzr, M_PERM
    LDM w9, M_ENTERED
    cbz w9, 1f
    STM wzr, M_ENTERED
    bl _sv_leave
1:  ADR x9, rm_lvlkeep
    ADR x10, _lvl_main
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    ADR x9, _sv_dead
    str wzr, [x9]
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    bic w10, w10, #UF_SERVER
    str w10, [x9, #UI_FLAGS]
    bl _ui_boss_clear
    ADR x0, rm_boss
    mov x1, #MAXBOSS*BO_SIZE
    bl _bzero
    mov w0, #1
    bl _ui_title_clear
    bl _ui_chat_clear
    bl _tab_clear
    bl _book_reset
    bl _tut_reset                   ; at the next world's first tick
9:  POP

; _rm_cancel(): for UA_CANCEL, the connecting screen was closed by the player
FN _rm_cancel
    LDM w9, M_QUIET
    cbnz w9, 1f
    b _rm_leave
1:  ret

; Lend: the connection is over: leaves and says why
Lend:
    PUSH
    ADR x9, _rm_error
    ldrb w10, [x9]
    cbnz w10, 1f
    bl _net_error
    mov x1, x0
    ADR x0, _rm_error
    mov x2, #512
    bl _strlcpy
1:  bl _rm_leave
    STM wzr, M_FAIL
    QUIET
    mov x0, #0
    ADR x1, _rm_error
    bl _ui_lost
    LOUD
    POP

; _rm_radius(w0 chunks): the view distance from the options, 2 to 24
FN _rm_radius
    PUSH
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, gt
    mov w9, #24
    cmp w0, w9
    csel w0, w0, w9, lt
    LDM w9, M_RADIUS
    cmp w9, w0
    b.eq 9f
    STM w0, M_RADIUS
    LDW 9, _rm_active
    cmp w9, #2
    b.lo 9f
    add w1, w0, #1
    CSTR x0, "en_us"
    mov w2, #0
    mov w3, #127
    mov w4, #1
    mov w5, #0
    bl _play_settings
    bl Lview
9:  POP

; Lview: how far the stream draws: what the player wants, as far as the server sends
Lview:
    PUSH
    LDM w0, M_RADIUS
    ADR x9, _play_me
    ldr w10, [x9, #PM_RADIUS]
    sub w10, w10, #1
    cmp w0, w10
    csel w0, w0, w10, lt
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, gt
    ADR x9, _rm_view
    str w0, [x9]
    LDM w9, M_RUNNING
    cbz w9, 1f
    bl _stream_radius
1:  POP

; ---------------------------------------------------------------- every frame, every tick

; _rm_frame(PL*, w1 most packets) -> packets handled, or -1 when the connection has ended: then everything is left
; and the screen says why. Before _stream_update.
FN _rm_frame
    ENTER
    mov x19, x0
    mov w20, w1
    LDW 21, _rm_active
    cbz w21, 8f
    ADR x9, rm_pl
    str x19, [x9]
    ADR x9, _play_me
    ldp w10, w11, [x19, #PL_YAW]    ; the player has turned since the last tick
    stp w10, w11, [x9, #PM_YAW]
    mov w0, w20
    bl _play_poll
    mov w20, w0
    LDM w9, M_FAIL
    cbnz w9, 7f
    tbnz w20, #31, 7f
    LDW 9, _rm_active
    cbz w9, 9f
    bl _net_state
    cmp w0, #3
    b.ne 9f
    bl _net_conduct                 ; handleCodeOfConduct: the server waits until the player has accepted its rules
    cbz x0, 1f
    LDM w9, M_CONDUCT
    cbnz w9, 9f                     ; they are being read
    QUIET
    bl _ui_conduct
    LOUD
    STM w0, M_CONDUCT
    cmp w0, #1
    b.eq 9f
    b.lo 2f
    mov w0, #1                      ; accepted for good before
    bl _rm_conduct
    b 9f
2:  FAILTEXT "This server wants its code of conduct accepted, which this client cannot show yet."
    b 7f
1:  STM wzr, M_CONDUCT
    LDW 9, _rm_active
    cmp w9, #1
    b.ne 9f
    ADR x9, _rm_active
    mov w10, #2
    str w10, [x9]
    QUIET
    mov x0, #0
    bl _ui_loading
    LOUD
    b 9f
7:  bl Lend
8:  mov w20, #-1
9:  mov w0, w20
    LEAVE

; _rm_conduct(w0 1 = accepted): the answer to _ui_conduct, which has closed. CodeOfConductScreen.onResult
FN _rm_conduct
    PUSH
    STM wzr, M_CONDUCT
    cbz w0, 1f
    bl _net_conduct_accept
    b 2f
1:  LDW 9, _rm_active
    cbz w9, 2f
    CSTR x0, "multiplayer.disconnect.code_of_conduct"
    bl _lang_get
    bl Lfailtext                    ; the next frame leaves
2:  POP

; _rm_tick(PL*) -> 1 while the player is in the world, 0 while it loads. In place of _player_tick, _sv_tick and
; _lvl_tick, 20 times a second. PL_INPUT is set by the caller.
FN _rm_tick
    ENTER
    mov x19, x0
    ADR x20, _play_me
    ADR x21, _sv_vit
    ADR x22, _lvl_main
    mov w23, #0
    LDW 9, _rm_active
    cbz w9, 9f
    ADR x9, rm_pl
    str x19, [x9]
    ; the server's clock, once a second, and our own in between
    ldr x9, [x22, #LVL_TIME]
    add x9, x9, #1
    str x9, [x22, #LVL_TIME]
    ldr x9, [x22, #LVL_DAYTIME]
    LDM w10, M_DAYRATE
    add x9, x9, x10
    str x9, [x22, #LVL_DAYTIME]
    ldr w9, [x20, #PM_RAIN]
    ldr w10, [x20, #PM_THUNDER]
    stp w9, w10, [x22, #LVL_RAIN]
    ldr w9, [x20, #PM_DIFF]
    str w9, [x22, #LVL_DIFFICULTY]
    mov x0, #0
    bl _bd_tick                     ; before the player moves, as the level's own tick is
    bl Lhotbar
    bl _iu_cooldown_tick
    bl _play_tick_start
    mov w23, w0
    cbz w23, 8f
    bl _loc_tick

    ; moving
    mov x0, x19
    bl _ride_tick
    cbnz w0, 3f
1:  LDW 9, _sv_dead
    cbnz w9, 2f
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk             ; nobody falls through a chunk that has not come
    cbz x0, 2f
    mov x0, x19
    bl _bg_rsleep_tick              ; asleep: the bed says where
    cbnz w0, 3f
    mov x0, x19
    bl _player_tick
    b 3f
2:  ldp q0, q1, [x19, #PL_POS]      ; stands still
    str q0, [x19, #PL_PREV]
    str d1, [x19, #PL_PREV+16]
    stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
3:  ldr w9, [x21, #VT_HEALTH]       ; the server decides about falls
    str w9, [x19, #PL_HEALTH]
    mov x0, x21
    ADR x1, _sv_inv
    bl _combat_tick
    ldr w9, [x21, #VT_HURTTIME]
    cmp w9, #0
    b.le 4f
    sub w9, w9, #1
    str w9, [x21, #VT_HURTTIME]
4:  ldr w9, [x21, #VT_NEFF]
    add x10, x21, #VT_EFF
5:  cbz w9, 6f
    ldr w11, [x10, #EI_DUR]
    cmp w11, #0
    cset w12, gt
    sub w11, w11, w12
    str w11, [x10, #EI_DUR]
    add x10, x10, #EI_SIZE
    sub w9, w9, #1
    b 5b
6:  bl Luse_tick
    bl Lto_me
8:  bl _play_send_state
    bl _play_tick_entities
    ldr w9, [x20, #PM_FROZEN]
    cbnz w9, 82f
    mov x0, x22
    bl _trial_client_tick           ; spawners and vaults turn and burn
82:
    LDW 9, _sv_dead
    cbnz w9, 81f
    mov x0, x19
    bl _ride_seat
81: bl Lposes
    ADR x0, _lvl_main
    bl _blk_client_pistons
    bl _play_tick_end
9:  mov w0, w23
    LEAVE

; Lto_me: what play.s sends about the player. x19 PL, x20 PM
Lto_me:
    ldp q0, q1, [x19, #PL_POS]      ; x y z, vx
    str q0, [x20, #PM_POS]
    str d1, [x20, #PM_POS+16]
    ldp d2, d3, [x19, #PL_VEL]
    ldr d4, [x19, #PL_VEL+16]
    stp d2, d3, [x20, #PM_VEL]
    str d4, [x20, #PM_VEL+16]
    ldp d2, d3, [x19, #PL_PREV]
    ldr d4, [x19, #PL_PREV+16]
    str d2, [x20, #PM_PREV]
    str d3, [x20, #PM_PREV+8]
    str d4, [x20, #PM_PREV+16]
    ldp w9, w10, [x19, #PL_YAW]
    stp w9, w10, [x20, #PM_YAW]
    ldp w9, w10, [x19, #PL_FLAGS]   ; and PL_INPUT
    and w11, w9, #PF_GROUND
    ubfx w12, w9, #5, #1            ; PF_HCOLLIDE
    orr w11, w11, w12, lsl #1
    and w12, w10, #0x7f
    stp w11, w12, [x20, #PM_GROUND] ; and PM_INPUT
    ubfx w11, w9, #2, #1            ; PF_SPRINT
    ubfx w12, w9, #1, #1            ; PF_FLY
    stp w11, w12, [x20, #PM_SPRINT] ; and PM_FLYING
    ubfx w11, w9, #27, #1           ; PF_GLIDE
    str w11, [x20, #PM_GLIDING]
    ldr w9, [x19, #PL_EYE]
    str w9, [x20, #PM_EYE]
    ret

; Lhotbar: the slot the player chose goes to the server, the one the server chose to the player. x19 PL, x20 PM
Lhotbar:
    PUSH
    ldr w0, [x19, #PL_SLOT]
    LDM w9, M_SEL
    cmp w0, w9
    b.eq 1f
    bl _play_select
1:  ldr w9, [x20, #PM_SEL]
    str w9, [x19, #PL_SLOT]
    STM w9, M_SEL
    ADR x10, _sv_inv
    str w9, [x10, #IV_SELECTED]
    POP

; ---------------------------------------------------------------- what play.s tells

; Ltravel(w20 0 at a login, x23 cstr the level to go to, w24 dead) -> w25 for _ui_travel. Remembers the level.
; level_loading.rs reason_for_respawn
Ltravel:
    PUSH
    mov w25, #0
    cbz w20, 9f
    cbnz w24, 9f
    mov w25, #1
    CSTR x1, "minecraft:the_nether"
    bl Lway
    cbnz w0, 9f
    mov w25, #2
    CSTR x1, "minecraft:the_end"
    bl Lway
    cbnz w0, 9f
    mov w25, #0
9:  ADR x0, rm_level
    mov x1, x23
    mov x2, #256
    bl _strlcpy
    POP
; Lway(x1 cstr) -> w0 1: from there or to there
Lway:
    PUSH
    str x1, [sp, #-16]!
    mov x0, x23
    bl _strcmp
    cbz w0, 1f
    ldr x1, [sp]
    ADR x0, rm_level
    bl _strcmp
1:  add sp, sp, #16
    cmp w0, #0
    cset w0, eq
    POP
.zerofill __DATA,__bss,rm_level,256,3

; Luse_slot(w0 hand) -> w0 its slot, x1 SK*. Leaf
Luse_slot:
    LDX 9, rm_pl
    ldr w9, [x9, #PL_SLOT]
    mov w10, #40
    cmp w0, #0
    csel w0, w9, w10, eq
    ADR x1, _sv_inv
    add x1, x1, x0, lsl #5          ; SK_SIZE
    ret

; Luse_tick(): what is in use, for one tick. Another slot or another item in the hand ends it, without a word to the server
; (LivingEntity.updatingUsingItem). A bundle's ends with the server's event 9 and not here (use_prediction.rs)
Luse_tick:
    PUSH
    ADR x0, _sv_vit
    bl _vit_using
    cbz w0, 9f
    ADR x9, _sv_vit
    ldr w0, [x9, #VT_USEHAND]
    bl Luse_slot
    LDM w9, M_USESLOT
    cmp w0, w9
    b.ne 8f
    ldp w9, w10, [x1]               ; SK_ITEM, SK_COUNT
    LDM w11, M_USEITEM
    cmp w10, #0
    ccmp w9, w11, #0, gt
    b.ne 8f
    ADR x10, _sv_vit
    ldr w9, [x10, #VT_USETICKS]
    cmp w9, #0
    b.le 9f
    subs w9, w9, #1
    b.eq 1f
    str w9, [x10, #VT_USETICKS]
    b 9f
1:  mov w0, w11
    bl _bdl_is
    cbnz w0, 9f
8:  ADR x0, _sv_vit
    bl _vit_use_stop
9:  POP

; Lenter(ctx, cstr level, w2 dimension type, w3 0 login, 1 other world, 2 same world) -> LVL*
Lenter:
    ENTER
    mov w19, w2
    mov w20, w3
    mov x23, x1
    ADR x21, _lvl_main
    LDX 22, rm_pl
    bl Lmenu_gone
    LDW 24, _sv_dead
    bl Ltravel
    ADR x9, _sv_dead
    str wzr, [x9]
    ADR x0, _sv_vit
    bl _vit_use_stop
    bl _iu_cooldowns_clear          ; a new life has none
    str wzr, [x22, #PL_FALL]
    ldr w9, [x22, #PL_FLAGS]        ; a new body does not glide
    and w9, w9, #~PF_GLIDE
    str w9, [x22, #PL_FLAGS]
    stp xzr, xzr, [x22, #PL_VEL]
    str xzr, [x22, #PL_VEL+16]
    ADR x9, _rm_active
    mov w10, #2
    str w10, [x9]
    cmp w20, #2
    b.ne 6f
    bl Lgm_load
    b 8f
6:  bl Lents_clear
    cbnz w20, 7f
    bl _sb_reset
    bl _at_reset
    bl _bd_reset
    bl _crk_reset
    ADR x0, _lvl_main
    bl _blk_forget                  ; blocks that pistons still move
    bl _aw_clear
7:  bl _stream_shutdown
    STM wzr, M_RUNNING
    mov w0, #1
    bl _stream_remote
    cbnz w20, 1f
    mov x0, x22                     ; everything zero: another server, another player
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _player_init
    mov x0, x22
    mov x1, x21
    bl _sv_enter
    mov w9, #1
    STM w9, M_ENTERED
    STM wzr, M_SEL
    STM wzr, M_PERM                 ; the server tells it after the login
    ADR x9, _gm_remote_fn           ; gamemode.s asks the server from now on
    ADR x10, Lgm_ask
    str x10, [x9]
    ADR x9, _gm_perm_fn
    ADR x10, Lgm_perm
    str x10, [x9]
1:  bl Lgm_load
    mov x0, x21
    bl _ent_clear
    str wzr, [x21, #LVL_AUTH]
    mov w0, w19
    bl Ldimension
    LDM w9, M_FAIL
    cbnz w9, 9f
    bl Lview
    LDW 0, _rm_view
    bl _stream_init
    mov w9, #1
    STM w9, M_RUNNING
8:  QUIET
    mov w0, w25
    bl _ui_travel
    LOUD
9:  mov x0, x21
    LEAVE

; Lgm_load: the mode of the login or the respawn, and the one before it, which is -1 for none
Lgm_load:
    ADR x9, _play_me
    ldp w0, w1, [x9, #PM_MODE]
    b _gm_load

; Ldimension(w0 dimension type id): height, light and kind of the world into _lvl_main. Only without chunks.
Ldimension:
    ENTER 256+NV_SIZE*2+JV_SIZE+8
    mov w19, w0
    ADR x20, _lvl_main
    add x21, sp, #256               ; NV of the type
    add x22, x21, #NV_SIZE          ; NV of a value
    add x23, x22, #NV_SIZE          ; JV
    CSTR x0, "dimension_type"
    bl _net_reg
    mov w1, w19
    mov x2, x21
    bl _net_reg_entry
    cbz x0, Ldim_unknown
    mov x24, x0                     ; name
    mov w25, w1                     ; 1 = the server sent it
    mov x26, #0
    cbnz w25, 1f
    mov x0, x24
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, Ldim_unknown
    add x9, x24, #10
    str x9, [sp, #-16]!
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "dimension_type/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #248
    bl _json_file
    cbz x0, Ldim_unknown
    mov x26, x0
    ldr x27, [sp, #248]
; w0 = number or bool \key of the type; to Ldim_unknown when it is not there
1:
.macro DIMVAL key
    CSTR x0, "\key"
    bl Ldimval
.endm
    DIMVAL "min_y"
    mov w19, w0
    DIMVAL "height"
    mov w28, w0
    ; the store holds -64 to 319
    adds w9, w19, #64
    b.mi Ldim_height
    tst w9, #15
    b.ne Ldim_height
    cmp w28, #16
    b.lt Ldim_height
    tst w28, #15
    b.ne Ldim_height
    add w10, w9, w28
    cmp w10, #WORLD_H
    b.gt Ldim_height
    asr w9, w9, #4
    STM w9, M_SECOFF
    lsr w9, w28, #4
    ADR x10, rm_cwc
    str w9, [x10, #CWC_NSECT]
    mov w9, #MIN_Y
    mov w10, #WORLD_H
    stp w9, w10, [x20, #LVL_MINY]
    stp w19, w28, [x20, #LVL_DMINY] ; the type's own limits: what may be built, and where a block is refused
    DIMVAL "has_skylight"
    cmp w0, #0
    cset w19, ne
    DIMVAL "has_ceiling"
    cmp w0, #0
    cset w9, ne
    orr w19, w19, w9, lsl #1
    mov w28, #0
    mov x0, x24
    CSTR x1, "minecraft:overworld"
    bl _strcmp
    cbz w0, 3f
    mov w28, #1
    mov x0, x24
    CSTR x1, "minecraft:the_nether"
    bl _strcmp
    cbnz w0, 2f
    orr w19, w19, #4                ; water evaporates
    b 3f
2:  mov w28, #2
    mov x0, x24
    CSTR x1, "minecraft:the_end"
    bl _strcmp
    cmp w0, #0
    cinc w28, w28, ne
3:  bl Lnethershades
    orr w19, w19, w0, lsl #3
    str w28, [x20, #LVL_DIM]
    str w19, [x20, #LVL_FLAGS]
    bl Lzombifies
    LEAVE
Ldim_height:
    mov w9, w28
    sxtw x10, w19
    stp x10, x9, [sp, #-16]!
    ADR x0, _rm_error
    mov x1, #512
    CSTR x2, "This world starts at y %ld and is %ld blocks high. This client can only show worlds between y -64 and 320."
    bl _snprintf
    add sp, sp, #16
    mov w9, #1
    STM w9, M_FAIL
    LEAVE
Ldim_unknown:
    FAILTEXT "The server uses a kind of world that this client does not know."
    LEAVE

; Ldimval(x0 key) -> w0. Shares the frame of Ldimension
Ldimval:
    PUSH
    mov x2, x0
    cbz w25, 1f
    mov x0, x22
    mov x1, x21
    bl _nbtr_get
    cbz w0, 3f
    mov x0, x22
    bl _nbtr_int
    b 9f
1:  mov x0, x26
    mov x1, x27
    mov x3, x23
    bl _json_find
    cmp w0, #1
    b.ne 3f
    ldr w9, [x23, #JV_TYPE]
    mov w0, #1
    cmp w9, #'t'
    b.eq 9f
    mov w0, #0
    cmp w9, #'n'
    b.ne 9f
    ldr x0, [x23, #JV_PTR]
    mov x1, #0
    mov w2, #10
    bl _strtol
    b 9f
3:  mov w0, #0                      ; a height of 0 is refused
9:  POP

; Lzombifies: the attribute that zombifies piglins, true unless the type says otherwise. Has the registers of Ldimension
Lzombifies:
    ENTER NV_SIZE*2 + JV_SIZE*2
    mov w28, #1
    cbz w25, 2f
    mov x0, sp
    mov x1, x21
    CSTR x2, "attributes"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "minecraft:gameplay/piglins_zombify"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp w0, #0
    cset w28, ne
    b 9f
2:  mov x0, x26
    mov x1, x27
    CSTR x2, "attributes"
    add x3, sp, #NV_SIZE*2
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr x0, [sp, #NV_SIZE*2 + JV_PTR]
    ldr x1, [sp, #NV_SIZE*2 + JV_LEN]
    CSTR x2, "minecraft:gameplay/piglins_zombify"
    add x3, sp, #NV_SIZE*2 + JV_SIZE
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr w9, [sp, #NV_SIZE*2 + JV_SIZE + JV_TYPE]
    cmp w9, #'f'
    cset w28, ne
9:  STM w28, M_ZOMBIFIES
    LEAVE

; Lnethershades -> w0 1 when the type's cardinal_light is "nether". Has the registers of Ldimension
Lnethershades:
    PUSH
    cbz w25, 1f
    mov x0, x22
    mov x1, x21
    CSTR x2, "cardinal_light"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, x22
    CSTR x1, "nether"
    bl _nbtr_is
    b 9f
1:  mov x0, x26
    mov x1, x27
    CSTR x2, "cardinal_light"
    mov x3, x23
    bl _json_find
    cmp w0, #1
    cset w0, eq
    b.ne 9f
    ldr x9, [x23, #JV_PTR]
    ldrb w9, [x9]
    cmp w9, #'n'
    cset w0, eq
9:  POP

; Lset(ctx, x, y, z, w4 state, w5 why)
Lset:
    mov w5, #UPD_CLIENTS
    b _lvl_raw_set

; Lbroken(ctx, x, y, z, w4 state) -> what is left: the water it held
Lbroken:
    mov w9, w4
    FLUIDOF 10, 9, 11
    LDM w0, M_WATER
    cmp w10, #1
    csel w0, w0, wzr, eq
    ret

; Lhave(ctx, cx, cz) -> 1 when that chunk is there
Lhave:
    PUSH
    mov w0, w1
    mov w1, w2
    bl _world_get_chunk
    cmp x0, #0
    cset w0, ne
    POP

; Lhits(ctx, x, y, z, w4 state) -> 1 when the state's collision there would be inside of the player
Lhits:
    ENTER
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    mov w0, w4
    bl _st_rec
    ldrh w20, [x0, #ST_COLL]
    LDX 19, rm_pl
    ldp d11, d12, [x19, #PL_POS]
    ldr d13, [x19, #PL_POS+16]
    fsub d11, d11, d8               ; the player, as seen from the block
    fsub d12, d12, d9
    fsub d13, d13, d10
    MOV64 x9, 0x3fd3333340000000    ; 0.3f
    fmov d14, x9
    mov x0, x19
    bl _player_height
    fcvt d15, s0
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    cbz x0, 8f
    add x0, x0, w20, uxtw #3
    ldp w21, w22, [x0]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    cbz x0, 8f
    mov w9, #48
    umaddl x23, w21, w9, x0
1:  cbz w22, 8f
    sub w22, w22, #1
    ldp d0, d1, [x23]
    ldp d2, d3, [x23, #16]
    ldp d4, d5, [x23, #32]
    add x23, x23, #48
    fsub d6, d11, d14
    fcmp d6, d3
    b.ge 1b
    fadd d6, d11, d14
    fcmp d6, d0
    b.le 1b
    fcmp d12, d4
    b.ge 1b
    fadd d6, d12, d15
    fcmp d6, d1
    b.le 1b
    fsub d6, d13, d14
    fcmp d6, d5
    b.ge 1b
    fadd d6, d13, d14
    fcmp d6, d2
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lchat(ctx, w1 PC_*, x2 utf8, x3 len, x4 uuid)
Lchat:
    mov x0, x2
    cmp w1, #PC_PLAYER
    cset w1, ne
    .comm _ui_link, 8, 3            ; chatlink.s, 0 without it
    .comm _play_parts, 104, 3
    ADR x9, _ui_link
    ldr x9, [x9]
    cbz x9, 1f
    mov w2, w1
    mov x1, x0
    mov w0, #2                      ; LQ_SAY, with what play.s made the message of
    ADR x3, _play_parts
    br x9
1:  b _ui_chat

; Ltext(ctx, w1 PT_*, x2 utf8, x3 len)
Ltext:
    mov x0, x2
    sub w9, w1, #PT_HEADER          ; and PT_FOOTER
    cmp w9, #1
    b.hi 9f
    b _tab_text
9:
    cmp w1, #PT_ACTIONBAR
    b.ne 0f
    b _ui_action
0:  cmp w1, #PT_TITLE
    b.ne 1f
    mov x1, #0
    b _ui_title
1:  cmp w1, #PT_SUBTITLE
    b.ne 2f
    mov x1, x0
    mov x0, #0
    b _ui_title
2:  mov x9, x0
    ADR x0, _rm_error
    mov w10, #512
    cmp w1, #PT_DISCONNECT
    b.eq 3f
    ADR x0, rm_cause
    cmp w1, #PT_DEATH
    b.eq 3f
    ADR x0, rm_title
    mov w10, #256
    cmp w1, #PT_MENU
    b.eq 3f
    ret
3:  mov x1, x9
    uxtw x2, w10
    b _strlcpy

; Lmoved(ctx, w1 PV_*): the server put the player somewhere
Lmoved:
    cmp w1, #PV_VEHICLE             ; the vehicle, and play.s has put it there
    b.eq 1f
    LDX 9, rm_pl
    ADR x10, _play_me
    ldp d0, d1, [x10, #PM_POS]
    ldr d2, [x10, #PM_POS+16]
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    ldr d0, [x10, #PM_PREV]
    ldr d1, [x10, #PM_PREV+8]
    ldr d2, [x10, #PM_PREV+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    ldp d0, d1, [x10, #PM_VEL]
    ldr d2, [x10, #PM_VEL+16]
    stp d0, d1, [x9, #PL_VEL]
    str d2, [x9, #PL_VEL+16]
    ldp w11, w12, [x10, #PM_YAW]
    stp w11, w12, [x9, #PL_YAW]
    cbnz w1, 1f
    str wzr, [x9, #PL_FALL]
1:  ret

; Lstate(ctx, w1 PS_*, x2 value)
Lstate:
    ENTER
    mov x19, x2
    LDX 20, rm_pl
    ADR x21, _rm_active
    cmp w1, #PS_MODE
    b.eq Lst_mode
    cmp w1, #PS_LOADED
    b.eq Lst_loaded
    cmp w1, #PS_DEAD
    b.eq Lst_dead
    cmp w1, #PS_CONFIGURE
    b.eq Lst_configure
    cmp w1, #PS_REGISTRIES
    b.eq Lst_registries
    cmp w1, #PS_MENU
    b.ne 9f
    cbnz x19, 9f                    ; one that opens comes with its packet
    bl Lmenu_gone
9:  LEAVE
Lst_mode:                           ; game event 3. After a login it is the mode that _gm_load has set
    mov w0, w19
    bl _sv_set_mode
    LEAVE
Lst_loaded:
    mov w9, #3
    str w9, [x21]
    LDW 9, _sv_dead
    cbnz w9, 9b
    QUIET
    mov w0, #0
    bl _ui_only
    LOUD
    LEAVE
Lst_dead:
    LDW 9, _sv_dead
    cbnz w9, 9b
    ADR x9, _sv_dead
    mov w10, #1
    str w10, [x9]
    ADR x0, _sv_vit
    bl _vit_use_stop
    bl Lmenu_gone
    QUIET
    mov w0, #0
    bl _ui_only
    mov w0, #SC_DEATH
    bl _ui_show
    LOUD
    LEAVE
Lst_configure:
    bl Lmenu_gone
    bl _loc_clear                   ; they belong to the connection: a new life or another world keeps them
    bl _maps_leave                  ; as these
    bl _stream_shutdown
    STM wzr, M_RUNNING
    mov w0, #1
    bl _stream_remote
    mov w9, #2
    str w9, [x21]
    QUIET
    mov x0, #0
    bl _ui_loading
    LOUD
    LEAVE
Lst_registries:
    bl Lbiomes
    bl Lchattypes
    LEAVE

; Lbiomes: the server's biome ids -> CH_BIOME, the pack's biome of that name
Lbiomes:
    ENTER NV_SIZE
    CSTR x0, "worldgen/biome"
    bl _net_reg
    mov x19, x0
    cbz x0, 9f
    ldr w20, [x19, #NRG_COUNT]
    ADR x9, rm_cwc
    str w20, [x9, #CWC_NBIOMES]
    mov w9, #BIOCAP
    cmp w20, w9
    csel w20, w20, w9, lo
    ADR x21, rm_biomes
    mov w22, #0
1:  cmp w22, w20
    b.hs 9f
    mov x0, x19
    mov w1, w22
    mov x2, sp
    bl _net_reg_entry
    mov w23, #BIOME_PLAINS
    cbz x0, 4f
    mov x24, x0
    bl _biome_find
    tbnz w0, #31, 21f
    add w9, w0, #BIOME_PACK
    cmp w9, #255
    b.hi 21f
    mov w23, w9
    b 4f
21: ADR x25, biomewords
2:  ldrb w26, [x25], #1
    cmp w26, #255
    b.eq 4f
    mov x0, x24
    mov x1, x25
    bl _strstr
    cbz x0, 3f
    mov w23, w26
    b 4f
3:  mov x0, x25
    bl _strlen
    add x25, x25, x0
    add x25, x25, #1
    b 2b
4:  strb w23, [x21, w22, uxtw]
    add w22, w22, #1
    b 1b
9:  LEAVE

; Lchattypes: how player messages are decorated: translation key and the order of its parameters
Lchattypes:
    ENTER 256+NV_SIZE*2+NI_SIZE+JV_SIZE+8
    add x21, sp, #256               ; NV of the type
    add x22, x21, #NV_SIZE          ; NV of a value
    add x23, x22, #NV_SIZE          ; NI
    add x24, x23, #NI_SIZE          ; JV
    CSTR x0, "chat_type"
    bl _net_reg
    mov x19, x0
    cbz x0, 9f
    ldr w20, [x19, #NRG_COUNT]
    cmp w20, #CHATCAP
    mov w9, #CHATCAP
    csel w20, w20, w9, lo
    mov w25, #0
1:  cmp w25, w20
    b.hs 9f
    ADR x26, rm_chatkeys
    add x26, x26, x25, lsl #6
    strb wzr, [x26]
    mov w27, #0                     ; parameters read
    mov w28, #0xff                  ; two bits each, 3 = no more
    mov x0, x19
    mov w1, w25
    mov x2, x21
    bl _net_reg_entry
    cbz x0, 8f
    cbz w1, 5f
    ; sent by the server
    mov x0, x22
    mov x1, x21
    CSTR x2, "chat"
    bl _nbtr_get
    cbz w0, 8f
    mov x0, x21
    mov x1, x22
    CSTR x2, "parameters"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 4f
    mov x0, x23
    mov x1, x21
    bl _nbtr_iter
3:  mov x0, x23
    mov x1, x21
    bl _nbtr_next
    cbz w0, 4f
    mov x0, x21
    mov x1, sp
    mov w2, #64
    bl _nbtr_str
    cmp w0, #0
    b.le 4f
    ldrb w0, [sp]
    bl Lparam
    b 3b
4:  mov x0, x21
    mov x1, x22
    CSTR x2, "translation_key"
    bl _nbtr_get
    cbz w0, 8f
    mov x0, x21
    mov x1, x26
    mov w2, #64
    bl _nbtr_str
    tbz w0, #31, 7f
    strb wzr, [x26]
    b 8f
5:  ; from our own data pack
    mov x9, x0
    CSTR x1, "minecraft:"
    str x9, [sp, #240]
    mov x2, #10
    bl _strncmp
    cbnz w0, 8f
    ldr x9, [sp, #240]
    add x9, x9, #10
    str x9, [sp, #-16]!
    add x0, sp, #16
    mov x1, #240
    CSTR x2, "chat_type/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #248
    bl _json_file
    cbz x0, 8f
    str x0, [sp, #240]
    ldr x1, [sp, #248]
    CSTR x2, "chat|translation_key"
    mov x3, x24
    bl _json_find
    cmp w0, #1
    b.ne 8f
    mov x0, x24
    mov x1, x26
    mov w2, #64
    bl _json_str
    tbnz w0, #31, 8f
    ldp x0, x1, [sp, #240]
    CSTR x2, "chat|parameters"
    mov x3, x24
    bl _json_find
    cmp w0, #1
    b.ne 7f
    ; ["sender", "content"]: the letter after every other quote
    ldp x9, x10, [x24, #JV_PTR]
    add x10, x9, x10
    mov w11, #0
6:  cmp x9, x10
    b.hs 7f
    ldrb w12, [x9], #1
    cmp w12, #'"'
    b.ne 6b
    eor w11, w11, #1
    cbz w11, 6b
    cmp x9, x10
    b.hs 7f
    ldrb w0, [x9]
    bl Lparam
    b 6b
7:  mov w0, w25
    mov x1, x26
    mov w2, w28
    bl _play_chat_type
8:  add w25, w25, #1
    b 1b
9:  LEAVE
; Lparam(w0 first letter): one more parameter into w28, w27 of them so far. Leaf, keeps x9-x12
Lparam:
    cmp w27, #3
    b.hs 1f
    mov w13, #0                     ; sender
    cmp w0, #'t'
    cinc w13, w13, eq               ; target
    mov w14, #2
    cmp w0, #'c'
    csel w13, w14, w13, eq          ; content
    lsl w14, w27, #1
    mov w15, #3
    lsl w15, w15, w14
    bic w28, w28, w15
    lsl w13, w13, w14
    orr w28, w28, w13
    add w27, w27, #1
1:  ret

; ---------------------------------------------------------------- chunks

; Lcw_begin(ctx, cx, cz, w3 0 chunk, 1 light, 2 biomes) -> 0 to take it
Lcw_begin:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    LDM w9, M_RUNNING
    cbz w9, 8f
    cmp w21, #2
    b.hi 8f
    STM w21, M_KIND
    STM wzr, M_PLACED
    STM wzr, M_SKYMASK
    mov w0, w19
    mov w1, w20
    cbz w21, 1f
    bl _stream_hold
    b 2f
1:  bl _chunk_new
2:  ADR x9, rm_chunk
    str x0, [x9]
    cbz x0, 8f
    movi v0.16b, #0xf0
    ADR x9, rm_above
    mov w10, #8
3:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 3b
    movi v0.16b, #BIOME_PLAINS
    ADR x9, rm_cellbio
    mov w10, #NSECT*2
4:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 4b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; Lcw_section(ctx, w1 section, const u16 states[4096])
Lcw_section:
    LDM w9, M_SECOFF
    add w9, w9, w1
    cmp w9, #NSECT
    b.hs 1f
    LDX 0, rm_chunk
    add x0, x0, #CH_BLOCKS
    add x0, x0, x9, lsl #13
    mov x1, x2
    mov x2, #8192
    b _memcpy
1:  ret

; Lcw_biome(ctx, w1 section, const u16 biomes[4096]): one per 4x4x4 cell is enough. Leaf
Lcw_biome:
    LDM w9, M_SECOFF
    add w9, w9, w1
    cmp w9, #NSECT
    b.hs 9f
    ADR x10, rm_cellbio
    add x10, x10, x9, lsl #6
    ADR x11, rm_biomes
    mov w12, #0
1:  ubfx w13, w12, #4, #2           ; y
    ubfx w14, w12, #2, #2           ; z
    and w15, w12, #3                ; x
    lsl w13, w13, #10
    orr w13, w13, w14, lsl #6
    orr w13, w13, w15, lsl #2
    ldrh w13, [x2, w13, uxtw #1]
    cmp w13, #BIOCAP
    csel w13, w13, wzr, lo
    ldrb w13, [x11, w13, uxtw]
    strb w13, [x10, w12, uxtw]
    add w12, w12, #1
    cmp w12, #64
    b.lo 1b
9:  ret

; Lcw_light(ctx, w1 section -1..n, sky or 0, block or 0): 2048 bytes each, the low nibble first
Lcw_light:
    LDM w9, M_SECOFF
    add w9, w9, w1
    cmp w9, #NSECT
    b.lo 2f
    b.ne 1f
    cbz x2, 9f
    ; right above the store: its lowest layer shines down
    ADR x10, rm_above
    mov w11, #8
    movi v5.16b, #0xf0
11: ldr q0, [x2], #16
    shl v1.16b, v0.16b, #4
    and v2.16b, v0.16b, v5.16b
    zip1 v3.16b, v1.16b, v2.16b
    zip2 v4.16b, v1.16b, v2.16b
    stp q3, q4, [x10], #32
    subs w11, w11, #1
    b.ne 11b
1:  ret
2:  LDX 10, rm_chunk
    MOV32 w11, CH_LIGHT
    add x10, x10, x11
    add x10, x10, x9, lsl #12
    movi v5.16b, #0xf0
    movi v6.16b, #0x0f
    cbz x2, 4f
    LDM w11, M_SKYMASK
    mov w12, #1
    lsl w12, w12, w9
    orr w11, w11, w12
    STM w11, M_SKYMASK
    mov x12, x10
    mov w11, #128
3:  ldr q0, [x2], #16
    shl v1.16b, v0.16b, #4
    and v2.16b, v0.16b, v5.16b
    zip1 v3.16b, v1.16b, v2.16b
    zip2 v4.16b, v1.16b, v2.16b
    ldp q1, q2, [x12]
    and v1.16b, v1.16b, v6.16b
    and v2.16b, v2.16b, v6.16b
    orr v1.16b, v1.16b, v3.16b
    orr v2.16b, v2.16b, v4.16b
    stp q1, q2, [x12], #32
    subs w11, w11, #1
    b.ne 3b
4:  cbz x3, 9f
    mov w11, #128
5:  ldr q0, [x3], #16
    and v1.16b, v0.16b, v6.16b
    ushr v2.16b, v0.16b, #4
    zip1 v3.16b, v1.16b, v2.16b
    zip2 v4.16b, v1.16b, v2.16b
    ldp q1, q2, [x10]
    and v1.16b, v1.16b, v5.16b
    and v2.16b, v2.16b, v5.16b
    orr v1.16b, v1.16b, v3.16b
    orr v2.16b, v2.16b, v4.16b
    stp q1, q2, [x10], #32
    subs w11, w11, #1
    b.ne 5b
9:  ret

; Lplace: the chunk with its blocks goes into the store. Its light may still follow: no job runs before the next
; _stream_update.
Lplace:
    LDM w9, M_PLACED
    cbnz w9, 9f
    ENTER
    mov w9, #1
    STM w9, M_PLACED
    LDX 19, rm_chunk
    mov x0, x19
    bl _chunk_rescan
    mov x0, x19
    bl Lcolbiomes
    mov x0, x19
    bl _stream_put
    LEAVE
9:  ret

; Lcolbiomes(chunk): CH_BIOME of its columns, from the cell at each one's surface in rm_cellbio. An empty column takes the
; lowest cell of the dimension, not of the store: the server sends none below that. Leaf
Lcolbiomes:
    add x9, x0, #CH_HEIGHT
    add x10, x0, #CH_BIOME
    ADR x11, rm_cwc
    ldr w15, [x11, #CWC_NSECT]
    LDM w16, M_SECOFF
    add w15, w15, w16
    lsl w16, w16, #4                ; the dimension's lowest and highest block, from the bottom of the store
    lsl w15, w15, #4
    sub w15, w15, #1
    mov w14, #WORLD_H-1
    cmp w15, w14
    csel w7, w15, w14, lt
    ADR x11, rm_cellbio
    mov w12, #0
1:  ldrsh w13, [x9], #2
    sub w13, w13, #MIN_Y
    cmp w13, w16
    csel w13, w13, w16, gt
    cmp w13, w7
    csel w13, w13, w7, lt
    lsr w13, w13, #2                ; cell from the bottom
    lsl w13, w13, #4
    ubfx w14, w12, #6, #2           ; z / 4
    ubfx w15, w12, #2, #2           ; x / 4
    orr w13, w13, w14, lsl #2
    orr w13, w13, w15
    ldrb w13, [x11, w13, uxtw]
    strb w13, [x10], #1
    add w12, w12, #1
    cmp w12, #256
    b.lo 1b
    ret

; Lcw_blockent(ctx, x, y, z, w4 type, network NBT, x6 bytes)
Lcw_blockent:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    mov x23, x5
    mov x24, x6
    LDM w9, M_KIND
    cbnz w9, 9f
    bl Lplace
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov x4, x23
    mov x5, x24
    bl Lblockent
9:  LEAVE

; Lblockent(x, y, z, w3 type, network NBT, x5 bytes): makes the block entity there, or gives it new data
Lblockent:
    ENTER NV_SIZE
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    mov x24, x5
    ADR x25, _lvl_main
    mov x0, x25
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    mov w26, w0
    mov x0, x25
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_be
    mov x27, x0
    mov w28, #0                     ; 1 = a new one
    cbz x0, 1f
    ldr w9, [x27, #BE_TYPE]
    cmp w9, w22
    b.eq 2f
1:  mov x0, x25
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w26
    mov w5, w22
    bl _be_new
    mov x27, x0
    mov w28, #1
    cbz x0, 9f
2:  cmp x24, #2                     ; TAG_End alone: no data
    b.lo 3f
    ldrb w9, [x23]
    cmp w9, #10
    b.ne 3f
    ; nbt.s reads the form with a name
    add x0, x24, #2
    bl _rt_alloc
    mov x26, x0
    mov w9, #10
    strb w9, [x26]
    add x0, x26, #3
    strb wzr, [x26, #1]
    strb wzr, [x26, #2]
    add x1, x23, #1
    sub x2, x24, #1
    bl _memcpy
    mov x0, sp
    mov x1, x26
    add x2, x24, #2
    bl _nbtr_root
    cbz w0, 21f
    mov x0, x27
    mov x1, sp
    bl _be_load
21: mov x0, x26
    bl _rt_free
3:  cbz w28, 4f
    mov x0, x25
    mov x1, x27
    bl _lvl_be_add
    cbnz w0, 4f
    mov x0, x27
    bl _be_free
    b 9f
4:  mov x0, x27
    bl _trial_client_be
9:  LEAVE

; Lcw_end(ctx, cx, cz, w3 0 chunk, 1 light, 2 biomes)
Lcw_end:
    ENTER
    mov w19, w1
    mov w20, w2
    LDX 21, rm_chunk
    cbz x21, 9f
    LDM w9, M_KIND
    cbz w9, 1f
    cmp w9, #2
    b.ne 11f
    mov x0, x21
    bl Lcolbiomes
11: mov w0, w19
    mov w1, w20
    bl _stream_remesh
    b 8f
1:  bl Lplace
    ; Sections without sky light have what shines into them from above
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_FLAGS]
    tbz w9, #0, 8f
    LDM w9, M_SKYMASK
    ADR x10, rm_above               ; the layer above
    MOV32 w11, CH_LIGHT + (NSECT-1)*4096
    add x11, x21, x11
    mov w12, #NSECT-1
    movi v6.16b, #0x0f
2:  lsr w13, w9, w12
    tbnz w13, #0, 5f
    mov x14, x11
    mov w15, #16
3:  mov x16, x10
    mov w17, #16
4:  ldr q0, [x16], #16
    ldr q1, [x14]
    and v1.16b, v1.16b, v6.16b
    movi v2.16b, #0xf0
    and v0.16b, v0.16b, v2.16b
    orr v0.16b, v0.16b, v1.16b
    str q0, [x14], #16
    subs w17, w17, #1
    b.ne 4b
    subs w15, w15, #1
    b.ne 3b
5:  mov x10, x11                    ; its lowest layer
    sub x11, x11, #4096
    subs w12, w12, #1
    b.pl 2b
8:  ADR x9, rm_chunk
    str xzr, [x9]
9:  LEAVE

; Lcw_forget(ctx, cx, cz)
Lcw_forget:
    LDM w9, M_RUNNING
    cbz w9, 1f
    mov w0, w1
    mov w1, w2
    b _stream_forget
1:  ret

; ---------------------------------------------------------------- packets we listen to: (ctx, const u64 fields[], w2 id)

Lon_blockent: ; x y z, type, nbt, len
    mov x9, x1
    ldr w0, [x9]
    ldr w1, [x9, #8]
    ldr w2, [x9, #16]
    ldr w3, [x9, #24]
    ldp x4, x5, [x9, #32]
    b Lblockent
Lon_event: ; event, x y z, data, everywhere
    ldr w9, [x1]
    cmp w9, #3015                   ; a vault wakes: sparks to those it sees
    b.ne 1f
    stp x1, x30, [sp, #-16]!
    ADR x0, _lvl_main
    ldr w2, [x1, #16]
    ldr w3, [x1, #24]
    ldr w1, [x1, #8]
    mov w4, #1
    mov w5, #0
    bl _trial_client_event
    ldp x1, x30, [sp], #16
1:  ADR x0, _lvl_main
    mov x9, x1
    ldr w1, [x9]
    ldr w2, [x9, #8]
    ldr w3, [x9, #16]
    ldr w4, [x9, #24]
    ldr w5, [x9, #32]
    sub w10, w1, #1010              ; music begins, ends
    cmp w10, #1
    b.ls 1f
    b _lvl_event
1:  ENTER 16
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    bl _lvl_event
    mov x0, sp
    bl Lparty
    LEAVE
Lon_radius:
    b Lview
Lon_transfer:
    PUSH
    FAILTEXT "The server sent the player on to another server, which this client cannot follow yet."
    POP
Lon_cleartitles: ; reset the times too
    ldr w0, [x1]
    b _ui_title_clear
Lon_times: ; fade in, stay, fade out
    mov x9, x1
    ldr w0, [x9]
    ldr w1, [x9, #8]
    ldr w2, [x9, #16]
    b _ui_title_times
Lon_abilities: ; play.s has read them: only flying is ours
    LDX 9, rm_pl
    ADR x10, _play_me
    ldr w10, [x10, #PM_FLYING]
    ldr w11, [x9, #PL_FLAGS]
    bfi w11, w10, #1, #1            ; PF_FLY
    str w11, [x9, #PL_FLAGS]
    ret
Lon_time: ; play.s has written LVL_TIME and LVL_DAYTIME. A clock that shows the same twice stands still
    ADR x9, _play_me
    ldr x9, [x9, #PM_DAYTIME]
    ADR x10, rm
    ldr x11, [x10, #M_LASTDAY]
    str x9, [x10, #M_LASTDAY]
    cmp x9, x11
    cset w9, ne
    str w9, [x10, #M_DAYRATE]
    ret
Lon_data: ; container, property, value: furnaces and workstations show them
    ADR x9, _sv_menu
    LDW 10, _sv_open
    cbz w10, 1f
    ldp w11, w12, [x9, #MN_KIND]    ; and MN_ID
    ldr w13, [x1]
    cmp w12, w13
    b.ne 1f
    ldr w13, [x1, #8]
    ldr w14, [x1, #16]
    sub w12, w11, #MK_STONECUTTER
    cmp w12, #MK_BEACON-MK_STONECUTTER
    b.ls 2f
    cmp w11, #MK_CRAFTER            ; 0..8 a slot is off, 9 it is powered
    ccmp w11, #MK_LECTERN, #4, ne   ; 0 the page
    b.eq 2f
    sub w11, w11, #MK_FURNACE
    cmp w11, #MK_SMOKER-MK_FURNACE
    b.hi 1f
    cmp w13, #3
    b.hi 1f
    add x9, x9, #MN_DATA
    str w14, [x9, w13, uxtw #2]
1:  ret
2:  cmp w13, #9                     ; the enchanting table has the most
    b.hi 1b
    add x9, x9, #MN_DATA
    str w14, [x9, w13, uxtw #2]
    cmp w11, #MK_ENCHANT
    b.ne 3f
    sub w13, w13, #4                ; 4..6: the enchantment an offer names, by the server's numbers
    cmp w13, #2
    b.hi 1b
    PUSH
    str w13, [sp, #-16]!
    mov x0, #0
    tbnz w14, #31, 21f
    mov w1, w14
    sub sp, sp, #NV_SIZE+16
    str w1, [sp, #NV_SIZE]
    CSTR x0, "enchantment"
    bl _net_reg
    ldr w1, [sp, #NV_SIZE]
    mov x2, sp
    bl _net_reg_entry
    add sp, sp, #NV_SIZE+16
    cbz x0, 21f
    ldr w9, [sp]
    ADR x10, rm_clue                ; the server can replace its registries while the name is shown
    add x10, x10, x9, lsl #7
    mov x1, x0
    mov x0, x10
    mov x2, #128
    str x10, [sp, #8]
    bl _strlcpy
    ldr x0, [sp, #8]
21: ldr w13, [sp], #16
    ADR x9, _work_wv+WV_CLUE
    str x0, [x9, w13, uxtw #3]
    POP
3:  cbnz w13, 1b                    ; stonecutter and loom: the choice
    cmp w11, #MK_LOOM
    ccmp w11, #MK_STONECUTTER, #4, ne
    b.ne 1b
    ADR x9, _work_wv
    str w14, [x9, #WV_SEL]
    ret

; Lon_offers: container, offers {costs, result, stock}, level, experience, has levels, restocks.
; remote/menus.rs remote_merchant_offers_body
.set WO_SIZE, 128                   ; OF in villager.s: SK first cost, second, result, then
.set WO_USES, 96                    ; i32 uses, most
.set WO_XP, 104                     ; i32 experience, added to the first price
.set WO_DEMAND, 112                 ; i32, f32 multiplier
.set WO_REWARD, 120
.set WO_RB, 32                     ; RB and WB of netbuf.s
Lon_offers:
    ENTER
    mov x19, x1
    LDW 9, _sv_open
    cbz w9, 9f
    ADR x20, _sv_menu
    ldp w9, w10, [x20, #MN_KIND]
    ldr w11, [x19]
    cmp w9, #MK_MERCHANT
    ccmp w10, w11, #0, eq
    b.ne 9f
    ldr w0, [x19, #8]
    bl _vil_client_begin
    cbz x0, 1f
    mov x5, x0
    CSTR x0, "vvkK1?(vvk)Biiiifi"   ; one of play.s' packet 54
    ldp x1, x2, [x19, #2*8]
    ldr w3, [x19, #8]
    ADR x4, Loffer
    mov x6, #0
    bl _play_each
1:  ldr w0, [x19, #4*8]
    ldr w1, [x19, #5*8]
    ldr w2, [x19, #6*8]
    ldr w9, [x19, #7*8]
    and w2, w2, #1                  ; TSF_PROGRESS, TSF_RESTOCK
    and w9, w9, #1
    orr w2, w2, w9, lsl #2
    bl _vil_client_end
    mov x0, x20
    bl _vil_update
9:  LEAVE
; Loffer(OF*, const u64 *fields, w2 index)
Loffer:
    ENTER WO_RB
    add x19, x0, x2, lsl #7
    mov x20, x1
    mov x0, x19
    ldr w1, [x20]
    ldr w2, [x20, #8]
    ldp x3, x4, [x20, #2*8]
    bl Lcost
    mov x0, sp
    ldp x1, x2, [x20, #4*8]
    bl _nb_init
    mov x0, sp
    add x1, x19, #2*SK_SIZE
    bl _nb_slot
    add x0, x19, #2*SK_SIZE
    bl _iw_item
    ldr w9, [x20, #6*8]
    cbz w9, 1f
    add x0, x19, #SK_SIZE
    ldr w1, [x20, #7*8]
    ldr w2, [x20, #8*8]
    ldp x3, x4, [x20, #9*8]
    bl Lcost
1:  ldr w9, [x20, #12*8]
    ldr w10, [x20, #13*8]
    ldr w11, [x20, #11*8]           ; setToOutOfStock
    cmp w11, #0
    csel w9, w9, w10, eq
    stp w9, w10, [x19, #WO_USES]
    ldr w9, [x20, #14*8]
    ldr w10, [x20, #15*8]
    stp w9, w10, [x19, #WO_XP]
    ldr w9, [x20, #17*8]
    ldr w10, [x20, #16*8]
    stp w9, w10, [x19, #WO_DEMAND]
    mov w9, #1
    str w9, [x19, #WO_REWARD]
    LEAVE
; Lcost(SK *out, w1 item, w2 count, const u8 *components, x4 bytes): ItemCost. netbuf.s reads components only
; in a stack, so a stack is written around them. Their count comes first
Lcost:
    ENTER WO_RB + 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    mov x0, sp
    mov x1, x22
    mov x2, x23
    bl _nb_init
    mov x0, sp
    bl _nb_varint
    mov w24, w0
    ldr x9, [sp]
    sub x25, x9, x22                ; bytes of the count
    add x0, sp, #WO_RB
    bl _nw_init
    add x0, sp, #WO_RB
    mov w1, w21
    bl _nw_varint
    add x0, sp, #WO_RB
    mov w1, w20
    bl _nw_varint
    add x0, sp, #WO_RB
    mov w1, w24
    bl _nw_varint
    add x0, sp, #WO_RB
    mov w1, #0                      ; nothing taken away
    bl _nw_varint
    add x0, sp, #WO_RB
    add x1, x22, x25
    sub x2, x23, x25
    bl _nw_bytes
    mov x0, sp
    ldp x1, x2, [sp, #WO_RB]
    bl _nb_init
    mov x0, sp
    mov x1, x19
    bl _nb_slot
    mov x0, x19
    bl _iw_item
    add x0, sp, #WO_RB
    bl _nw_free
    LEAVE

Lon_boss: ; uuid, op {0 name, progress, color, overlay, flags | 1 | 2 progress | 3 name | 4 color, overlay | 5 flags}
    ENTER 512
    mov x19, x1
    ldp x9, x10, [x19]
    eor x20, x9, x10                ; its id here
    ldr w21, [x19, #2*8]
    cmp w21, #1
    b.ne 1f
    mov x0, x20
    bl _ui_boss_remove
1:  ; its record, or the first free one
    ADR x22, rm_boss
    mov w9, #MAXBOSS
    mov x23, #0
2:  ldr x10, [x22]
    cmp x10, x20
    b.eq 4f
    cbnz x10, 3f
    cmp x23, #0
    csel x23, x22, x23, eq
3:  add x22, x22, #BO_SIZE
    subs w9, w9, #1
    b.ne 2b
    cbnz w21, 9f                    ; a change of one that is not there
    mov x22, x23
    cbz x22, 9f
4:  cmp w21, #1
    b.eq 7f
    str x20, [x22]
    mov x24, #0                     ; name: as before
    cbz w21, 5f
    cmp w21, #2
    b.eq 51f
    cmp w21, #3
    b.eq 52f
    cmp w21, #4
    b.ne 54f
    ldr w9, [x19, #12*8]
    ldr w10, [x19, #13*8]
    stp w9, w10, [x22, #BO_COLOR]
    b 6f
5:  ldr w9, [x19, #5*8]
    ldr w10, [x19, #6*8]
    ldr w11, [x19, #7*8]
    stp w9, w10, [x22, #BO_PROGRESS]
    ldr w12, [x19, #8*8]
    stp w11, w12, [x22, #BO_COLOR+4]
    add x9, x19, #3*8
    b 53f
54: ldr w9, [x19, #14*8]
    str w9, [x22, #BO_FLAGS]
    b 9f
51: ldr w9, [x19, #9*8]
    str w9, [x22, #BO_PROGRESS]
    b 6f
52: add x9, x19, #10*8
53: ldp x2, x3, [x9]
    mov x24, sp
    mov x0, x24
    mov x1, #512
    bl _play_text
6:  mov x0, x20
    mov x1, x24
    ldr s0, [x22, #BO_PROGRESS]
    ldp w2, w3, [x22, #BO_COLOR]
    bl _ui_boss
    LEAVE
7:  str xzr, [x22]
9:  LEAVE

; _rm_boss_flags() -> w0 what any of the boss bars asks for: 1 dark sky, 2 music, 4 fog
FN _rm_boss_flags
    ADR x9, rm_boss
    mov w10, #MAXBOSS
    mov w0, #0
1:  ldr x11, [x9]
    ldr w12, [x9, #BO_FLAGS]
    cmp x11, #0
    csel w12, w12, wzr, ne
    orr w0, w0, w12
    add x9, x9, #BO_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; Lsoundid(x0 fields of a holder) -> w0 sound event or -1
; soundev.s has the real one; this is for programs without it. In a section of its own: where the linker drops it,
; it drops all local code behind it as well
.section __TEXT,__fallback,regular,pure_instructions
rm_weak:
    nop
.globl _se_find
.weak_definition _se_find
.p2align 2
_se_find:
    b _snd_find
.text
.p2align 2
Lsoundid:
    ENTER 256
    mov x9, x0
    ldr w0, [x9]
    tbz w0, #31, 9f
    ldp x1, x2, [x9, #8]
    cmp x2, #255
    b.hi 9f
    mov x19, x2
    mov x0, sp
    bl _memcpy
    strb wzr, [sp, x19]
    mov x0, sp
    bl _se_find                     ; also what resource packs bring
9:  LEAVE
Lon_sound: ; holder (5), source, x y z in eighths, volume, pitch, seed
    ENTER
    mov x19, x1
    mov x0, x1
    bl Lsoundid
    tbnz w0, #31, 9f
    mov w1, w0
    ldrsw x9, [x19, #6*8]
    ldrsw x10, [x19, #7*8]
    ldrsw x11, [x19, #8*8]
    scvtf d0, x9, #3
    scvtf d1, x10, #3
    scvtf d2, x11, #3
    ldr s3, [x19, #9*8]
    ldr s4, [x19, #10*8]
    ADR x0, _lvl_main
    bl _lvl_sound
9:  LEAVE
Lon_sound_ent: ; holder (5), source, entity, volume, pitch, seed
    ENTER
    mov x19, x1
    mov x0, x1
    bl Lsoundid
    tbnz w0, #31, 9f
    mov w20, w0
    ldr w0, [x19, #6*8]
    LDX 21, rm_pl
    add x21, x21, #PL_POS
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w0, w9
    b.eq 1f
    bl _play_ent
    cbz x0, 9f
    add x21, x0, #EN_POS
1:  ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldr s3, [x19, #7*8]
    ldr s4, [x19, #8*8]
    mov w1, w20
    ADR x0, _lvl_main
    bl _lvl_sound
9:  LEAVE

; ---------------------------------------------------------------- menus

; Lcreative_own -> w0 1 when the open menu is a creative player's own inventory. Clobbers x9
Lcreative_own:
    LDX 9, rm_pl
    mov w0, #0
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 1f
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_INVENTORY
    cset w0, eq
1:  ret

; Lthrown(const SK*, ctx): a click threw a stack out. The server does it itself, but not for creative players
Lthrown:
    PUSH
    mov x1, x0
    bl Lcreative_own
    cbz w0, 1f
    mov w0, #-1
    bl _play_creative
1:  POP

; Lmenu_ready(x0 title or 0): the menu in _sv_menu is shown
Lmenu_ready:
    ENTER
    mov x19, x0
    ADR x20, _sv_menu
    mov x0, x20
    ADR x1, Lthrown
    mov x2, #0
    bl _menu_set_drop
    LDX 9, rm_pl
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w9, eq
    str w9, [x20, #MN_FLAGS]
    ADR x9, _sv_open
    mov w10, #1
    str w10, [x9]
    cbnz x19, 1f
    mov x0, x20
    mov x1, #0
    bl _cl_menu
    LEAVE
1:  mov x0, x20
    mov x1, x19
    bl _ui_container
    LEAVE

; Lmenu_gone: the open menu goes without a word to the server. What it held is the server's business.
Lmenu_gone:
    ENTER
    ADR x9, _sv_open
    ldr w10, [x9]
    cbz w10, 9f
    str wzr, [x9]
    ADR x19, _sv_menu
    add x0, x19, #MN_CARRIED
    bl _item_clear
    add x20, x19, #MN_CRAFT
    mov w21, #10
1:  mov x0, x20
    bl _item_clear
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
    ADR x20, rm_box
    mov w21, #54
2:  mov x0, x20
    bl _item_clear
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 2b
    QUIET
    mov x0, #0
    mov x1, #0
    bl _cl_menu
    LOUD
9:  LEAVE

; _rm_open_inventory() -> MN*, or NULL for the dead. The server is not told.
FN _rm_open_inventory
    PUSH
    mov x0, #0
    LDW 9, _sv_dead
    cbnz w9, 9f
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 9f
    bl _rm_close
    ADR x0, _sv_menu
    mov w1, #MK_INVENTORY
    ADR x2, _sv_inv
    mov x3, #0
    ADR x4, _lvl_main
    bl _menu_open
    mov x0, #0
    bl Lmenu_ready
    ADR x0, _sv_menu
9:  POP

; _rm_close(): for UA_CLOSED: the player closed the menu
FN _rm_close
    PUSH
    LDW 9, _sv_open
    cbz w9, 9f
    LDM w9, M_QUIET
    cbnz w9, 9f
    bl _play_close
    bl Lmenu_gone
9:  POP

; _rm_click(w0 slot or -999, w1 button, w2 CK_*) -> what _menu_click returned, -1 without a menu
FN _rm_click
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w28, #-1
    LDW 9, _sv_open
    cbz w9, 9f
    ADR x22, _sv_menu
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _sv_crafter_click
    cbz w0, 1f
    cmp w0, #1
    cset w2, eq
    mov w0, w19
    ldr w1, [x22, #MN_ID]
    bl _play_slot_state
1:  bl Lsnapshot
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _menu_click
    mov w28, w0
    ; what is different now
    ADR x23, rm_snap
    ADR x24, rm_changed
    mov w25, #0                     ; how many
    mov w26, #0
1:  ldr w9, [x22, #MN_NSLOTS]
    cmp w26, w9
    b.hs 4f
    add x27, x22, #MN_SLOTS
    add x27, x27, w26, uxtw #4
    ldr x27, [x27, #MS_STACK]
    mov x0, x27
    mov x1, x23
    bl _item_same
    cbz w0, 2f
    ldr w9, [x27, #SK_COUNT]
    ldr w10, [x23, #SK_COUNT]
    cmp w9, w10
    b.eq 3f
2:  mov x0, x27                     ; two empty ones are the same
    bl _item_empty
    mov w9, w0
    str w9, [sp, #-16]!
    mov x0, x23
    bl _item_empty
    ldr w9, [sp], #16
    tst w0, w9
    b.ne 3f
    add x9, x24, w25, uxtw #4
    uxtw x10, w26
    stp x10, x27, [x9]
    add w25, w25, #1
3:  mov x0, x23
    bl _item_clear
    add x23, x23, #SK_SIZE
    add w26, w26, #1
    b 1b
4:  tbnz w28, #31, 9f
    bl Lcreative_own
    cbnz w0, 5f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov x3, x24
    mov w4, w25
    add x5, x22, #MN_CARRIED
    ldr w6, [x22, #MN_ID]
    bl _play_click
    b 9f
5:  ; a creative player says what is in the slots; the crafting grid stays at home
    cbz w25, 9f
    ldp x0, x1, [x24], #16
    sub w25, w25, #1
    cmp w0, #5
    b.lo 5b
    bl _play_creative
    b 5b
9:  mov w0, w28
    LEAVE

; Lsnapshot: copies of the menu's stacks. x22 MN
Lsnapshot:
    ENTER
    ADR x23, rm_snap
    mov w24, #0
1:  ldr w9, [x22, #MN_NSLOTS]
    cmp w24, w9
    b.hs 2f
    add x9, x22, #MN_SLOTS
    add x9, x9, w24, uxtw #4
    ldr x1, [x9, #MS_STACK]
    mov x0, x23
    bl _item_copy
    add x23, x23, #SK_SIZE
    add w24, w24, #1
    b 1b
2:  LEAVE

; _rm_station(w0 UA_BUTTON, UA_NAME, UA_BEACON or UA_TRADE, x1, x2) -> w0 1 when it was sent. What the
; client may not do is not even asked for: AbstractContainerScreen's subclasses, MultiPlayerGameMode
FN _rm_station
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    LDW 9, _sv_open
    cbz w9, 8f
    ADR x0, _sv_menu
    cmp w19, #UA_TRADE
    b.eq 3f
    cmp w19, #UA_BEACON             ; BeaconScreen's button always sends
    b.eq 2f
    ldr w9, [x0, #MN_KIND]
    cmp w19, #UA_NAME
    b.eq 1f
    cmp w9, #MK_ENCHANT             ; clickMenuButton says no to an offer one cannot pay
    b.ne 4f
    mov w1, w19
    mov x2, x20
    bl _work_action
    cbz w0, 8f
    b 5f
4:  mov w1, w20                     ; stonecutter, loom: the choice shows at once. One that is no choice is not sent
    bl _work_pick
    cbz w0, 8f
5:  mov w0, w20
    bl _play_button
    b 7f
1:  mov w1, w19                     ; AnvilMenu.setItemName: not the same name twice, none that is too long
    mov x2, x20
    bl _work_action
    cbz w0, 8f
    mov x0, x20
    bl _play_rename
    b 7f
2:  mov w0, w20
    mov w1, w21
    bl _play_beacon
    b 7f
3:  mov w1, w20
    bl _vil_select
    mov w0, w20
    bl _play_trade
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _rm_bundle(w0 slot of the open menu, w1 index or -1): the player chose a stack in a bundle, bundle.s asks. bundles.rs select_bundle
FN _rm_bundle
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 1f
    b _play_bundle
1:  ret

; _rm_picked(w0 inventory slot 0..40, const SK*): for UA_PICK, a creative player filled that slot from the picker
FN _rm_picked
    cmp w0, #8
    b.hi 1f
    add w0, w0, #36
    b _play_creative
1:  cmp w0, #36
    b.hs 2f
    b _play_creative
2:
    mov w9, #44                     ; 36 feet .. 39 head are slots 8 .. 5
    sub w9, w9, w0
    cmp w0, #40
    mov w10, #45
    csel w0, w10, w9, eq
    b _play_creative

; Lslot(ctx, w1 container, w2 slot, const SK*, w4 state): the server filled a slot. play.s has written the inventory.
Lslot:
    LDW 9, _sv_open
    cbz w9, 9f
    ADR x9, _sv_menu
    cmn w1, #1
    b.ne 1f
    add x0, x9, #MN_CARRIED
    mov x1, x3
    b _item_copy
1:  ldr w10, [x9, #MN_ID]
    cmp w1, w10
    b.ne 9f
    cbnz w1, 2f
    cmp w2, #4                      ; of the own window only the grid is not in the inventory
    b.hi 9f
2:  ldr w10, [x9, #MN_NSLOTS]
    cmp w2, w10
    b.hs 9f
    add x9, x9, #MN_SLOTS
    add x9, x9, w2, uxtw #4
    ldr x0, [x9, #MS_STACK]
    cbz x0, 9f
    mov x1, x3
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_SHULKER
    b.hi 3f
    b _item_copy
3:  PUSH                            ; stations and merchants look at what they got: Slot.set, setChanged
    str x2, [sp, #-16]!
    bl _item_copy
    ldr x1, [sp], #16
    ADR x0, _sv_menu
    bl _menu_touched
    POP
9:  ret

; Lon_open: container id, menu type, title (rm_title has it as text)
Lon_open:
    ENTER
    ldr w19, [x1]
    ldr w1, [x1, #8]
    bl Lmenu_gone_keep
    CSTR x0, "minecraft:menu"
    bl _reg_name
    cbz x0, 7f
    mov x20, x0
    ADR x21, menutypes
1:  ldrb w22, [x21], #1
    cmp w22, #255
    b.eq 7f
    ldrb w23, [x21], #1
    mov x0, x20
    mov x1, x21
    bl _strcmp
    cbz w0, 2f
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 1b
2:  ADR x24, _sv_menu
    mov x0, x24
    mov w1, w22
    ADR x2, _sv_inv
    ADR x3, rm_box
    mov w4, w23
    mov x5, #0
    mov w6, #0
    ADR x7, _lvl_main
    bl _menu_open_items
    cbz w0, 7f
    str w19, [x24, #MN_ID]
    ADR x0, rm_title
    bl Lmenu_ready
    LEAVE
7:  bl Lnomenu
    LEAVE
; Lon_mount: container id, columns, entity
Lon_mount:
    ENTER
    ldr w19, [x1]
    ldr w20, [x1, #8]
    ldr w21, [x1, #16]
    bl Lmenu_gone
    mov w0, w21
    mov w1, w20
    mov w2, #54                     ; rm_box
    bl _mmenu_remote
    cbz w0, 8f
    mov w4, w0
    ADR x24, _sv_menu
    mov x0, x24
    mov w1, #MK_MOUNT
    ADR x2, _sv_inv
    ADR x3, rm_box
    mov x5, #0
    mov w6, #0
    ADR x7, _lvl_main
    bl _menu_open_items
    cbz w0, 8f
    str w19, [x24, #MN_ID]
    CSTR x0, ""                     ; the screen asks for the title
    bl Lmenu_ready
    LEAVE
8:  bl _play_close
    LEAVE

; without mountmenu.s, in a module's own test; and until fishing.s has them: _fish_client_tick(EN*), a server's hook that
; holds nothing moves on between two packets; _fish_client_bite(EN*), a fish pulls it down
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _mmenu_remote, _ui_sign, _ui_book_read, _ui_book_edit, _ui_conduct, _spear_of, _fish_born, _fish_client_tick, _fish_client_bite, _loc_on_waypoint, _loc_clear, _loc_tick, _tut_reset
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.p2align 2

Lnomenu:
    PUSH
    bl _play_close
    CSTR x0, "This screen is not there yet."
    bl _ui_action
    POP
; Lmenu_gone, keeps w1
Lmenu_gone_keep:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl Lmenu_gone
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- hands

; Lbusy -> flags ne when the player cannot act: not in the world, dead or a spectator. x19 = PL
.macro ACTIVE no
    LDW 9, _rm_active
    cmp w9, #3
    b.ne \no
    LDW 9, _sv_dead
    cbnz w9, \no
    ADR x9, _play_me
    ldr w9, [x9, #PM_MODE]
    cmp w9, #3
    b.eq \no
    LDX 19, rm_pl
.endm

; Lwatching -> w0 1 for a spectator in the world, x19 = PL. ACTIVE is for the others
Lwatching:
    LDX 19, rm_pl
    LDW 9, _rm_active
    LDW 10, _sv_dead
    ADR x11, _play_me
    ldr w11, [x11, #PM_MODE]
    cmp w9, #3
    ccmp w10, #0, #0, eq
    ccmp w11, #3, #0, eq
    cset w0, eq
    ret
; the click on the block x20 goes to the server
.macro USE_ON hand
    ldp d0, d1, [x20, #HT_POINT]
    ldr d2, [x20, #HT_POINT+16]
    ldp w9, w10, [x20, #HT_X]
    ldr w11, [x20, #HT_Z]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    mov w0, \hand
    mov x1, x20
    ldr w2, [x20, #HT_FACE]
    mov w3, #0
    bl _play_use_on
.endm

; Lswing: the arm
Lswing:
    ADR x9, _rm_swings
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b _play_swing

; Laim(x0 HT* or 0) -> w0 1 when an entity is in front, nearer than that block: M_HIT, M_HITDIST. rm_eye is set
Laim:
    ENTER 16
    mov x20, x0
    LDX 19, rm_pl
    ADR x21, rm_eye
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x21]
    str d2, [x21, #16]
    add x0, x21, #24
    ldr s0, [x19, #PL_PITCH]
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    mov w9, #64
    scvtf d8, w9
    cbz x20, 1f
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldp d4, d5, [x20, #HT_POINT]
    ldr d6, [x20, #HT_POINT+16]
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d4
    fmadd d4, d5, d5, d4
    fmadd d4, d6, d6, d4
    fsqrt d8, d4
1:  mov x0, x19
    bl _combat_reach
    fmin d0, d0, d8
    ADR x0, _lvl_main
    mov x1, x21
    add x2, x21, #24
    mov x3, sp
    str xzr, [sp]
    bl _combat_pick
    ldr x9, [sp]
    ADR x10, rm
    str x9, [x10, #M_HIT]
    str d0, [x10, #M_HITDIST]
    LEAVE

; _rm_attack(const HT* or 0) -> 1 when an entity was in front and got the click
FN _rm_attack
    ENTER
    mov x20, x0
    ACTIVE 9f
    mov x0, x20
    bl Laim
    cbz w0, 9f
    LDM x9, M_HIT
    ldr w0, [x9, #EN_ID]
    bl _play_attack                 ; swings too
    ADR x9, _rm_swings
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, _sv_vit
    str wzr, [x9, #VT_ATKSTR]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Spears on a server, spear.rs and remote_start_attack: what one hits is the server's to say
; Lspear_held() -> x0 KN* of spear.s or 0: the main hand holds one
Lspear_held:
    LDX 9, rm_pl
    ldr w9, [x9, #PL_SLOT]
    ADR x0, _sv_inv
    add x0, x0, x9, lsl #5
    b _spear_of

; Ljab: the left button with a spear: Action.STAB, once the attack has gathered its strength. The swing has no packet of its own
Ljab:
    ENTER
    ADR x0, _sv_vit
    movi d0, #0
    bl _combat_scale
    fmov s1, #1.0
    fcmp s0, s1
    b.lt 9f
    mov w0, #9
    bl _play_hand
    ADR x9, _sv_vit
    str wzr, [x9, #VT_ATKSTR]
    ADR x9, _rm_swings
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    LDX 9, rm_pl
    ldr w10, [x9, #PL_SLOT]
    ADR x11, _sv_inv
    add x11, x11, x10, lsl #5
    ldr w1, [x11, #SK_ITEM]
    mov w0, #2
    bl Lspear_own
9:  LEAVE

; Lspear_own(w0 0 the charge begins, 1 a hit, 2 a jab, w1 item): the sound at the player's feet. The server spares who makes it
Lspear_own:
    LDX 9, rm_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
; Lspear_sound(w0, w1 as above, d0-d2 where)
Lspear_sound:
    ENTER 32
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov w19, w0
    mov w20, w1
    CSTR x0, "minecraft:wooden_spear"
    bl _item_find
    cmp w0, w20
    cset w9, eq
    add w9, w9, w19, lsl #1
    ADR x0, spear_sounds
    add x0, x0, x9, lsl #5
    bl _snd_find
    tbnz w0, #31, 9f
    mov w1, w0
    ADR x0, _lvl_main
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
9:  LEAVE
.section __TEXT,__const
.p2align 5
spear_sounds:                       ; 32 bytes each, the wooden one's second
.irp what, use, hit, attack
    .asciz "minecraft:item.spear.\what"
    .p2align 5
    .asciz "minecraft:item.spear_wood.\what"
    .p2align 5
.endr
.text
.p2align 2

; _rm_mine(w0 left button held, w1 just pressed, const HT* or 0) -> s0 how far the block in front is broken, 0..1.
; Once per tick, after _rm_tick, also with both 0. Attacking an entity, waiting between blocks and the sound of the
; broken block are all in here.
FN _rm_mine
    ENTER
    mov w21, w0
    mov w22, w1
    mov x20, x2
    bl Lwatching
    cbz w0, 11f
    cbz w22, 8f                     ; a spectator's click asks for the eyes of what is in front, or for nobody's
    mov x0, x20
    bl Laim
    mov w9, w0
    mov w0, #-1
    cbz w9, 1f
    LDM x9, M_HIT
    ldr w0, [x9, #EN_ID]
1:  bl _play_spectate
    b 8f
11: ACTIVE 8f
    bl _veh_busy                    ; at the oars the hands do nothing else
    cbnz w0, 8f
    orr w9, w21, w22
    cbnz w9, 1f
    STM wzr, M_SWALLOW
    b 8f
1:  ADR x0, _sv_vit
    bl _vit_using
    cbnz w0, 8f
    bl Lspear_held                  ; a spear jabs, whatever is in front, and breaks nothing
    cbz x0, Lmine_plain
    cbz w22, 8f
    bl Ljab
    b 8f
Lmine_plain:
    cbz w22, 2f
    mov x0, x20
    bl _rm_attack
    STM w0, M_SWALLOW
    cbnz w0, 8f
    cbnz x20, 2f
    bl Lswing                       ; at nothing
    ADR x9, _sv_vit
    str wzr, [x9, #VT_ATKSTR]
    b 8f
2:  LDM w9, M_SWALLOW
    cbnz w9, 8f
    cbz x20, 8f
    ldr w0, [x20, #HT_X]
    ldr w1, [x20, #HT_Z]
    bl _bd_in                       ; nothing is broken beyond the world's border
    cbz w0, 8f
    ADR x0, _lvl_main
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    bl _lvl_get
    mov w23, w0
    ldr w9, [x19, #PL_SLOT]         ; adventure: only with can_break
    ADR x0, _sv_inv
    add x0, x0, x9, lsl #5
    mov w1, w23
    bl _gm_can_break
    cbz w0, 8f
    STATEREC 9, 23, 10
    ldr w9, [x9, #ST_FLAGS]
    tbnz w9, #11, 8f                ; SF_AIR
    ldr w9, [x19, #PL_FLAGS]
    ubfx w1, w9, #6, #1             ; PF_EYEWATER
    bfi w1, w9, #1, #1              ; PF_GROUND
    mov w0, w23
    bl _sv_dig
    mov w0, w22
    mov x1, x20
    ldr w2, [x20, #HT_FACE]
    bl _play_dig
    mov w24, w0
    tbz w24, #0, 3f
    bl Lswing
3:  tbz w24, #1, 4f
    ADR x0, _lvl_main
    mov w1, #2001
    ldp w2, w3, [x20, #HT_X]
    ldr w4, [x20, #HT_Z]
    mov w5, w23
    bl _lvl_event
4:  bl _play_dig_progress
    LEAVE
8:  LDW 9, _rm_active
    cmp w9, #3
    b.ne 81f
    bl _play_dig_stop
81: movi d0, #0
    LEAVE

; _rm_use(const HT* or 0) -> 0 nothing, 1 placed a block, 2 used the block, 3 an item is in use, 4 used an entity.
; The right button, with _sv_use's timing.
FN _rm_use
    ENTER 16
    mov x20, x0
    bl Lwatching                    ; a spectator looks into what it clicks: the server opens it
    cbz w0, 11f
    cbz x20, Luse_none
    mov x0, x20
    bl Laim                         ; nor through an entity
    cbnz w0, Luse_none
    USE_ON #0
    b Luse_none
11: ACTIVE Luse_none
    bl _veh_busy
    cbnz w0, Luse_none
    ADR x0, _sv_vit
    bl _vit_using
    cbnz w0, Luse_none
    mov x0, x20
    bl Laim
    cbz w0, 1f
    ; where on it: eye + direction * distance - its feet
    ADR x9, rm
    ldr x10, [x9, #M_HIT]
    ldr d3, [x9, #M_HITDIST]
    ADR x9, rm_eye
    ldp d0, d1, [x9]
    ldp d2, d4, [x9, #16]
    ldp d5, d6, [x9, #32]
    fmadd d0, d4, d3, d0
    fmadd d1, d5, d3, d1
    fmadd d2, d6, d3, d2
    ldp d4, d5, [x10, #EN_POS]
    ldr d6, [x10, #EN_POS+16]
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    ldr w0, [x10, #EN_ID]
    mov w1, #0
    bl _play_interact
    bl Lswing
    mov w0, #4
    LEAVE
1:  cbz x20, 12f
    ldr w0, [x20, #HT_X]
    ldr w1, [x20, #HT_Z]
    bl _bd_in                       ; nor used beyond the world's border
    cbz w0, Luse_none
12: ; with something in a hand a sneaking player does not use the block
    ADR x21, _sv_inv
    ldr w9, [x19, #PL_SLOT]
    str w9, [x21, #IV_SELECTED]
    add x22, x21, x9, lsl #5       ; main hand
    add x23, x21, #40*SK_SIZE       ; the other
    mov w24, #0                     ; 1 = leave the block alone
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #3, 2f                  ; PF_SNEAK
    mov x0, x22
    bl _item_empty
    mov w25, w0
    mov x0, x23
    bl _item_empty
    and w0, w0, w25
    eor w24, w0, #1
2:  mov w26, #0                     ; hand
Luse_hand:
    cmp w26, #0
    csel x25, x22, x23, eq
    cbz x20, 6f
    USE_ON w26
    cbnz w24, 3f
    ADR x0, _lvl_main
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    LDM w10, M_NBLK
    cmp w9, w10
    b.hs 3f
    ADR x10, rm_inter
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 3f
    bl Lswing
    mov w0, #2
    LEAVE
3:  mov x0, x25
    bl _item_empty
    cbnz w0, 8f
    mov x0, x25                     ; on cooldown it does nothing to the block
    movi d0, #0
    bl _iu_cooldown
    fcmp s0, #0.0
    b.gt 6f
    ldr w0, [x25, #SK_ITEM]
    bl _item_rec
    mov x27, x0
    ldrh w9, [x27, #IT_BLOCK]
    cbz w9, 6f
    mov x0, x25                     ; adventure: only where can_place_on allows it
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    bl _gm_can_use_on
    cbz w0, 8f
    ; a block: put there at once, the server confirms it or takes it back
    ADR x0, _lvl_main
    ldr w1, [x25, #SK_ITEM]
    mov x2, x20
    mov x3, x19
    mov w4, #0
    bl _place_state
    mov w28, w0
    tbnz w0, #31, 5f
    ADR x9, _place_pos
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    mov w3, w28
    bl _play_predict
    mov w0, w28
    bl Lplacesound
    bl Lswing
    mov w0, #1
    LEAVE
5:  ldrh w9, [x27, #IT_FOOD]        ; berries can be eaten where they cannot be planted
    cbz w9, Luse_none
6:  mov x0, x25
    bl _item_empty
    cbnz w0, 8f
    mov w0, w26
    bl _play_use
    mov x0, x25                     ; the packet goes, but nothing happens here and the other hand has its turn
    movi d0, #0
    bl _iu_cooldown
    fcmp s0, #0.0
    b.gt 8f
    ADR x0, _sv_vit
    mov w1, w26
    bl _vit_use_start
    cbz w0, 7f
    mov x0, x25                     ; a goat horn: use_prediction.rs remote_use_instrument
    mov x1, x19
    ADR x2, _lvl_main
    bl _iu_horn
    mov w0, w26
    bl Luse_slot
    STM w0, M_USESLOT
    ldr w0, [x1, #SK_ITEM]
    STM w0, M_USEITEM
    bl _bdl_is                      ; BundleItem.use: SUCCESS, so the arm swings
    cbz w0, 70f
    bl Lswing
70: mov x0, x25
    bl _spear_of
    cbz x0, 71f
    ldr w1, [x25, #SK_ITEM]
    mov w0, #0
    bl Lspear_own
71: mov w0, #3
    LEAVE
7:  ldr w0, [x25, #SK_ITEM]
    bl _item_rec
    bl Lconsumed                    ; no room for it (Consumable.startConsuming fails): the other hand has its turn
    cbnz w0, 8f
    ldr w0, [x25, #SK_ITEM]
    ldr w1, [x19, #PL_FLAGS]
    bl _rm_ends_click
    cbz w0, 8f
    mov x0, x25                     ; a bucket, a bottle or a boat with nothing to use: the other hand (use_finds_no_target)
    bl _iu_aims
    cbz w0, 8f
    ADR x0, _lvl_main
    mov x1, x19
    mov x2, x25
    ADR x3, rm_eye
    add x4, x3, #24
    bl _veh_aims
    cbz w0, 8f
    mov x0, x25                     ; it is used here too: its cooldown begins, the server confirms it
    bl _iu_cooldown_start
    ldr w0, [x25, #SK_ITEM]
    bl Lswings
    cbz w0, 72f
    bl Lswing
72: mov x0, x25                     ; LocalPlayer.openItemGui: a player writes in a book of their own at once
    CSTR x1, "minecraft:writable_book"
    bl Lis_item
    cbz w0, Luse_none
    ldr w1, [x19, #PL_SLOT]
    mov w9, #40
    cmp w26, #0
    csel w1, w1, w9, eq
    mov x0, x25
    bl _ui_book_edit
    b Luse_none
8:  add w26, w26, #1
    cmp w26, #2
    b.lo Luse_hand
Luse_none:
    mov w0, #0
    LEAVE

; packet 23: identifier of the group, ticks
Lon_cooldown:
    ENTER 272
    ldp x20, x21, [x1]
    ldr w19, [x1, #16]
    cmp x21, #240                   ; longer ones name no item, and nothing here shows them
    b.hi 9f
    mov x0, x20
    mov w1, #':'
    mov x2, x21
    bl _memchr
    mov x22, sp
    cbnz x0, 1f
    MOV64 x9, 0x66617263656e696d       ; "minecraft:"
    mov w10, #0x3a74
    str x9, [sp]
    strh w10, [sp, #8]
    add x22, sp, #10
1:  mov x0, x22
    mov x1, x20
    mov x2, x21
    bl _memcpy
    strb wzr, [x22, x21]
    mov x0, sp
    mov w1, w19
    bl _iu_cooldown_set
9:  LEAVE

; _rm_ends_click(w0 item, w1 PL_FLAGS) -> w0 1: using this item does something as a rule, so the other hand gets no turn.
; use_ends_click and item_has_use in game/network/remote/mod.rs. What can be worn: any slot of a player, unless it is a
; block (a pumpkin, a head: not swappable)
FN _rm_ends_click
    ENTER
    mov w20, w1
    bl _item_rec
    cbz x0, 8f
    mov x19, x0
    bl Lconsumed
    cbnz w0, 7f
    ldrb w9, [x19, #IT_EQSLOT]
    sub w9, w9, #1
    ldrh w10, [x19, #IT_BLOCK]
    cmp w9, #4
    ccmp w10, #0, #0, lo
    b.eq 7f
    ldr w0, [x19, #IT_NAME]
    ADR x1, uses
    mov w2, w20
    bl Llisted
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lconsumed(x0 IT*) -> w0 1 when it is eaten or drunk. A bucket with a fish in it has food, too, and is not (Lfd of vitals.s)
Lconsumed:
    ENTER
    ldrh w9, [x0, #IT_FOOD]
    mov w0, #0
    cbz w9, 1f
    mov w19, w9
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x19, lsl #5
    ldr w9, [x0, #FD_TICKS]
    ldr w10, [x0, #20]              ; its sound
    orr w9, w9, w10
    cmp w9, #0
    cset w0, ne
1:  LEAVE

; Lswings(w0 item) -> w0 1: a use that is over at once moves the arm (remote_use_swings)
Lswings:
    PUSH
    bl _item_rec
    cbz x0, 1f
    ldr w0, [x0, #IT_NAME]
    ADR x1, still
    mov w2, #0
    bl Llisted
    eor w0, w0, #1
1:  POP

; Llisted(w0 offset of an item's name, x1 list, w2 PL_FLAGS) -> w0 1 when the list has it
Llisted:
    ENTER
    mov x23, x1
    mov w20, w2
    bl _pack_str
    add x21, x0, #10                ; behind "minecraft:"
    mov x0, x21
    bl _strlen
    mov x22, x0
1:  ldrb w24, [x23], #1             ; * the end of the name, = all of it, ^ all of it while gliding
    cbz w24, 8f
    mov x0, x23
    bl _strlen
    mov x25, x0
    subs x9, x22, x25
    b.lo 2f
    cmp w24, #'*'
    ccmp x9, #0, #4, ne
    b.ne 2f
    add x0, x21, x9
    mov x1, x23
    bl _strcmp
    cbnz w0, 2f
    cmp w24, #'^'
    b.ne 7f
    tst w20, #PF_GLIDE
    b.ne 7f
2:  add x23, x23, x25
    add x23, x23, #1
    b 1b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.section __TEXT,__const
uses:
    .asciz "*_spear", "*_boat", "*_raft", "*_bundle", "*_bucket", "=bucket", "=fishing_rod", "=bow", "=crossbow", "=trident"
    .asciz "=spyglass", "=snowball", "=egg", "=blue_egg", "=brown_egg", "=ender_pearl", "=ender_eye", "=wind_charge"
    .asciz "=potion", "=splash_potion", "=lingering_potion", "=ominous_bottle", "=experience_bottle", "=glass_bottle", "=map"
    .asciz "=writable_book", "=written_book", "=goat_horn", "=bundle", "=brush", "=knowledge_book", "=shield", "^firework_rocket"
    .byte 0
still:
    .asciz "=bow", "=crossbow", "=trident", "=spyglass", "=goat_horn", "=ender_eye", "=brush", "=shield", "*_spear"
    .byte 0
.text
.p2align 2

; Lplacesound(w0 state): at _place_pos. The server does not send it to the one who placed it.
Lplacesound:
    ENTER
    STATEREC 9, 0, 10
    ldrh w19, [x9, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    add x19, x0, x19, lsl #6       ; BK_SIZE
    ldrh w1, [x19, #BK_SNDPLACE]
    ldr s3, [x19, #BK_VOLUME]
    ldr s4, [x19, #BK_PITCH]
    fmov s0, #1.0
    fadd s3, s3, s0
    fmov s0, #0.5
    fmul s3, s3, s0
    MOV32 w9, 0x3f4ccccd            ; 0.8
    fmov s0, w9
    fmul s4, s4, s0
    ADR x9, _place_pos
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    ADR x0, _lvl_main
    bl _lvl_sound
9:  LEAVE

; _rm_use_end(): the right button is up
FN _rm_use_end
    PUSH
    ADR x0, _sv_vit
    bl _vit_using
    cbz w0, 9f
    mov w0, #6
    bl _play_hand
    ADR x0, _sv_vit
    bl _vit_use_stop
9:  POP

; _rm_select(w0 hotbar slot): for scripts; PL_SLOT set by the caller does the same with the next tick
FN _rm_select
    cmp w0, #8
    b.hi 1f
    LDX 9, rm_pl
    cbz x9, 1f
    str w0, [x9, #PL_SLOT]
1:  ret

; _rm_drop(w0 1 = the whole stack) -> 1: Q
FN _rm_drop
    ENTER
    mov w21, w0
    ACTIVE 9f
    ADR x20, _play_me
    bl Lhotbar
    ADR x9, _sv_inv
    ldr w10, [x9, #IV_SELECTED]
    add x22, x9, x10, lsl #5
    mov x0, x22
    bl _item_empty
    cbnz w0, 9f
    cmp w21, #0
    mov w0, #4
    cinc w0, w0, eq                 ; 5 = one of them
    bl _play_hand
    ; the server takes it for granted that it is gone here too
    ldr w9, [x22, #SK_COUNT]
    sub w9, w9, #1
    cmp w21, #0
    csel w9, w9, wzr, eq
    str w9, [x22, #SK_COUNT]
    cbnz w9, 1f
    mov x0, x22
    bl _item_clear
1:  bl Lswing
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _rm_swap(): the hands change places. The server sends both.
FN _rm_swap
    ENTER
    ACTIVE 9f
    mov w0, #8
    bl _play_hand
    ADR x0, _sv_vit
    bl _vit_use_stop
9:  LEAVE

; _rm_pick(const HT*): the middle button. The server chooses the slot.
FN _rm_pick
    ENTER
    mov x20, x0
    ACTIVE 9f
    cbz x20, 9f
    mov x0, x20
    mov w1, #0
    bl _play_pick_block
9:  LEAVE

; _rm_chat(cstr): a message, or a command with its slash. The server sends it back.
FN _rm_chat
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 1f
    b _play_chat
1:  ret

; _rm_respawn(): the button of the death screen
FN _rm_respawn
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 1f
    b _play_respawn
1:  ret

; ---------------------------------------------------------------- names over heads, teams, scores, poses
; names.rs of Horizon. Names are kept as plain UTF-8 with section-sign codes. Teams and scores: score.s

; NM: what entity data says that no EN keeps
.set NM_NEXT, 0
.set NM_ID, 8                   ; i32 entity id
.set NM_SHOWN, 12               ; CustomNameVisible
.set NM_NAME, 16                ; cstr or 0
.set SER_OPTUINT, 19            ; entity_data.rs OPTIONAL_UNSIGNED_INT
.set NM_EN, 24
.set NM_POSE, 32
.set NM_SHARED, 36              ; the shared flags
.set NM_AVATAR, 40              ; 1 a player, 2 a mannequin
.set NM_SIZED, 44               ; its size is not the type's
; and of what hangs or aims (remote_objects.rs, remote_mob_data.rs of Horizon)
.set NM_KIND, 48                ; 0 none of them, 1 an item frame, 2 a painting, 3 a guardian
.set NM_AIM, 52                 ; guardian: i32 entity id of its target, 0 = none
.set NM_CHARGE, 56              ; guardian: ticks its beam takes
.set NM_VARIANT, 60             ; painting: char[68], its variant's name
.set NM_BABY, 128               ; YG* of what it is while small, 0 = grown
.set NM_ANGER, 136              ; i64 game time its anger ends
.set NM_MAD, 144                ; whose anger: 0 none, 1 a bee, 2 a wolf
.set NM_STATE, 148              ; sniffer: the state whose animation runs
; and of the kinds of the table at the end of this file
.set NM_SCALE, 160              ; f32 factor for its size
.set NM_TALL, 164               ; f32 another one for its height
.set NM_FL, 168                 ; u32 bits, by kind
.set NM_N, 172                  ; i32[5], by kind
.set NM_F, 192                  ; f32[6], by kind
.set NM_TICK, 216               ; i64
.set NM_USES, 224                ; u32 LivingEntity.DATA_LIVING_ENTITY_FLAGS: 1 uses an item, 2 the one in the off hand
.set NM_FELT, 232                ; i64 as M_FELT
.set NM_SIZE, 240
; what entmodel.s reads of them (docs/PARITY-entmodel.md)
.set HG_POS, EN_DATA0           ; i32[3]
.set HG_FACE, EN_DATA0+12       ; u32 Direction
.set HG_TURN, EN_DATA0+16       ; i32
.set HG_VARIANT, EN_DATA0+16    ; cstr
.set HD_B, EN_DATA0+4           ; i32 ticks of the beam
.set HD_FLAGS, EN_DATA0+8       ; bit 0: it aims
; RD: who sits on what. _ride_list of ridewire.s
.set RD_WHO, 8
.set RD_ON, 12
.set NAMEBUCKET, 256
.set ED_SWIM, EN_DATA0+16       ; f32, entmodel.s
.set ED_BITS, EN_DATA0+36       ; bit 13: in the swimming pose, 15: gliding

.zerofill __DATA,__bss,rm_names,NAMEBUCKET*8,3
.zerofill __DATA,__bss,rm_types,17*4,2          ; the TY_* types' ids
.zerofill __DATA,__bss,rm_me,128,3              ; what _sb_me was before we joined
.set TY_PLAYER, 0
.set TY_MANNEQUIN, 4
.set TY_GOAT, 8
.set TY_CAMEL, 12
.set TY_HUSK, 16
.set TY_WARDEN, 20
.set TY_SNIFFER, 24
.set TY_FRAME, 28              ; and the glowing one
.set TY_PAINTING, 36
.set TY_GUARDIAN, 40            ; and the elder
.set TY_BEE, 48
.set TY_WOLF, 52
.set TY_ENDERMAN, 56
.set TY_CREAKING, 60
.set TY_STAND, 64

; what can be small: species.rs can_be_a_baby and its Baby sizes
.set YG_NAME, 0
.set YG_SIZE, 8                 ; f32 width, height, eye height; or a factor, -, eye height
.set YG_HOW, 20                 ; 0 its size stays, 1 these sizes, 2 the factor for all, 3 the factor and this eye height
.set YG_BYTES, 24
.macro YG name, how, a, b, c
    .section __TEXT,__cstring,cstring_literals
Lyg\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lyg\@
    .float \a, \b, \c
    .long \how
.endm
.section __DATA,__const
.p2align 3
young:
YG pig, 1, 0.45, 0.45, 0.40625
YG cow, 1, 0.45, 0.7, 0.69
YG mooshroom, 1, 0.45, 0.7, 0.69
YG sheep, 1, 0.45, 0.65, 0.65625
YG chicken, 1, 0.3, 0.4, 0.28125
YG rabbit, 1, 0.24, 0.4, 0.39
YG zombie_horse, 2, 0.7, 0, 0
YG skeleton_horse, 2, 0.7, 0, 0
YG horse, 2, 0.7, 0, 0
YG donkey, 2, 0.5, 0, 0
YG mule, 2, 0.5, 0, 0
YG llama, 2, 0.5, 0, 0
YG trader_llama, 2, 0.5, 0, 0
YG goat, 1, 0.45, 0.65, 0.59375
YG panda, 3, 0.5, 0, 0.28125
YG polar_bear, 1, 0.7, 0.7, 0.34375
YG fox, 3, 0.6, 0, 0.34375
YG wolf, 1, 0.3, 0.425, 0.34375
YG cat, 1, 0.3, 0.35, 0.34375
YG ocelot, 1, 0.3, 0.35, 0.34375
YG bee, 2, 0.5, 0, 0
YG turtle, 2, 0.3, 0, 0
YG armadillo, 3, 0.6, 0, 0.21875
YG axolotl, 1, 0.375, 0.21, 0.09375
YG squid, 1, 0.5, 0.5, 0.37
YG glow_squid, 1, 0.5, 0.5, 0.37
YG dolphin, 3, 0.65, 0, 0.09375
YG villager, 1, 0.49, 0.98, 0.63
YG wandering_trader, 0, 0, 0, 0
YG zombie, 1, 0.49, 0.98, 0.775
YG husk, 1, 0.49, 0.98, 0.825
YG drowned, 1, 0.49, 0.98, 0.775
YG frostbite, 1, 0.49, 0.98, 0.775
YG zombie_villager, 1, 0.49, 0.98, 0.67
YG camel, 1, 0.95, 1.4, 1.38
YG happy_ghast, 3, 0.2375, 0, 0.46875
YG sniffer, 2, 0.5, 0, 0
YG piglin, 1, 0.49, 0.98, 0.78
YG zombified_piglin, 1, 0.49, 0.98, 0.78
YG hoglin, 1, 0.75, 0.85, 0.625
YG zoglin, 1, 0.75, 0.85, 0.625
YG strider, 1, 0.45, 0.85, 0.4375
YG nautilus, 2, 0.5, 0, 0
YG sulfur_cube, 0, 0, 0, 0
young_end:
YG armor_stand, 1, 0.25, 0.9875, 0.9875
YG armor_stand, 1, 0, 0, 0              ; a marker
.set YOUNGS, 44                 ; rows before young_end
.if (. - young) - (YOUNGS + 2) * YG_BYTES
    .error "YOUNGS"
.endif
.zerofill __DATA,__bss,rm_young,YOUNGS*4,2      ; their ids

.section __TEXT,__const
.p2align 2
code_rgb:                       ; horizon-client-core/src/text.rs COLORS, codes 0 to f
    .long 0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xFFAA00, 0xAAAAAA
    .long 0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
code_char: .ascii "0123456789abcdef"
; width, height, eye height
.p2align 2
size_low:   .float 0.6, 0.6, 0.4
size_crouch: .float 0.6, 1.5, 1.27
size_sleep: .float 0.2, 0.2, 0.2
size_dying: .float 0.2, 0.2, 1.62
size_camel: .float 1.7, 0.945, 0.845
size_calf:  .float 0.95, 0.425, 0.41
c_goat:     .float 0.7
c_sniffer:  .float 0.4, 0.81
c_warden:   .float 1.0, 0.85
c_swim:     .float 0.09
sniffer_word: .byte 0, 16, 20, 8, 0, 4, 12     ; by its state, from EN_DATA0: happy, scents, sniffs, searches, digs, rises
.p2align 2
.text
.p2align 2

; Ltypes: the types that change their size with the pose. Once
Ltypes:
    ENTER
    ADR x19, rm_types
.irp n, player, mannequin, goat, camel, camel_husk, warden, sniffer, item_frame, glow_item_frame, painting, guardian, elder_guardian, bee, wolf, enderman, creaking, armor_stand
    CSTR x0, "minecraft:\n"
    bl _ent_find
    str w0, [x19], #4
.endr
    ADR x19, rm_young
    ADR x20, young
    mov w21, #YOUNGS
1:  ldr x0, [x20], #YG_BYTES
    bl _ent_find
    str w0, [x19], #4
    subs w21, w21, #1
    b.ne 1b
    bl Lkinds
    LEAVE

; Lput(ptr or 0)
Lput:
    cbz x0, 1f
    b _rt_free
1:  ret
; Lents_clear: what is known of entities
Lents_clear:
    ENTER
    ADR x19, rm_names
    mov w20, #NAMEBUCKET
1:  ldr x21, [x19]
    cbz x21, 2f
    ldr x9, [x21]
    str x9, [x19]
    ldr x0, [x21, #NM_NAME]
    bl Lput
    mov x0, x21
    bl Lput
    b 1b
2:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 1b
    bl _ride_reset
    LEAVE
; Lcodes(x0 text component as NBT, x1 len) -> cstr with codes for its styles. A color that is none of the 16
; becomes the nearest
.set LC_NV, 32
.set LC_TEXT, 80
.set LC_TEXTCAP, 1024
.set LC_SPANS, LC_TEXT + LC_TEXTCAP
.set LC_MAXSPAN, 64
Lcodes:
    ENTER LC_SPANS + LC_MAXSPAN*16
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    strb wzr, [sp, #LC_TEXT]
    mov x19, #0                     ; bytes
    mov w20, #0                     ; spans
    mov x0, sp
    add x1, sp, #LC_NV
    bl _nb_nbt_trusted
    cbz w0, 1f
    add x0, sp, #LC_TEXT
    mov x1, #LC_TEXTCAP
    add x2, sp, #LC_NV
    add x3, sp, #LC_SPANS
    mov w4, #LC_MAXSPAN
    bl _nb_text
    mov x19, x0
    mov w20, w1
1:  mov w9, #24
    umaddl x0, w20, w9, x19
    add x0, x0, #1
    bl _rt_alloc
    mov x21, x0
    mov x22, x0                     ; write here
    add x23, sp, #LC_SPANS
    add x24, sp, #LC_TEXT
    mov x25, #0                     ; read there
2:  cbz w20, 8f
    ldp w10, w11, [x23]             ; TS_START, TS_LEN
    ldp w12, w13, [x23, #8]         ; TS_COLOR, TS_FLAGS
    add x23, x23, #16
    sub w20, w20, #1
    cmp x10, x25
    b.lo 2b
    add x11, x10, x11
    cmp x11, x19
    b.hi 8f
    bl 7f
    cmn w12, #1                     ; plain text has a span as well
    ccmp w13, #0, #0, eq
    b.eq 5f
    cmn w12, #1
    b.eq 3f
    mov w0, w12
    bl Lnearest
    bl 6f
3:
.irp c, 'l', 'o', 'n', 'm', 'k'     ; bold, italic, underlined, strikethrough, obfuscated
    tbz w13, #0, 31f
    mov w9, #\c
    bl 6f
31: lsr w13, w13, #1
.endr
    mov x10, x11
    bl 7f
    mov w9, #'r'
    bl 6f
    b 2b
5:  mov x10, x11
    bl 7f
    b 2b
6:  mov w16, #0xa7c2                ; w9: a code
    strh w16, [x22], #2
    strb w9, [x22], #1
    ret
7:  cmp x25, x10                    ; the text up to x10
    b.hs 71f
    ldrb w16, [x24, x25]
    strb w16, [x22], #1
    add x25, x25, #1
    b 7b
71: ret
8:  mov x10, x19
    bl 7b
    strb wzr, [x22]
    mov x0, x21
    LEAVE
; Lnearest(w0 RGB) -> w9 the code's character. Clobbers x0, x14-x17, x2-x4
Lnearest:
    ADR x14, code_rgb
    mov w15, #0
    mov w16, #-1
    mov w17, #0
1:  ldr w2, [x14, w15, uxtw #2]
    mov w9, #0
.irp lo, 0, 8, 16
    ubfx w3, w2, #\lo, #8
    ubfx w4, w0, #\lo, #8
    sub w3, w3, w4
    madd w9, w3, w3, w9
.endr
    cmp w9, w16
    csel w16, w9, w16, lo
    csel w17, w15, w17, lo
    add w15, w15, #1
    cmp w15, #16
    b.lo 1b
    ADR x14, code_char
    ldrb w9, [x14, w17, uxtw]
    ret

; ---- packets

; score.s reads the fields. 0 = more than Horizon keeps: the server is left
.irp n, team, objective, score
Lon_\n:
    PUSH
    mov x0, x1
    bl _sb_on_\n
    cbz w0, Lboard_full
    POP
.endr
Lboard_full:
    FAILTEXT "The server sent more teams and scores than this client takes."
    POP
Lon_unscore:
    mov x0, x1
    b _sb_on_unscore
Lon_display:
    mov x0, x1
    b _sb_on_display

Lon_blockevent: ; x y z, a, b, block: lids, bells and pots; 1 of an End gateway: something went through
    ENTER 16
    ldr w9, [x1, #40]
    LDM w10, M_GATE
    cmp w9, w10
    b.ne 1f
    ldrb w9, [x1, #24]
    cmp w9, #1
    b.ne 2f
    ldr w2, [x1, #8]
    ldr w3, [x1, #16]
    ldr w1, [x1]
    ADR x0, _lvl_main
    bl _lvl_be
    cbz x0, 2f
    bl _beam_gate_used
2:  LEAVE
1:  mov x19, x1
    ldr w4, [x1, #24]
    ldr w5, [x1, #32]
    and w4, w4, #0xff
    and w5, w5, #0xff
    ldr w2, [x1, #8]
    ldr w3, [x1, #16]
    ldr w1, [x1]
    ADR x0, _lvl_main
    bl _blk_client_event            ; notes and pistons
    ldrb w5, [x19, #24]
    ldr w2, [x19, #8]
    ldr w3, [x19, #16]
    ldr w1, [x19]
    ADR x0, _lvl_main
    mov w4, #0
    bl _trial_client_event          ; a spawner's delay starts over
    mov x1, x19
    ldr w9, [x1]
    ldr w10, [x1, #8]
    ldr w11, [x1, #16]
    stp w9, w10, [sp]
    str w11, [sp, #8]
    ldr w2, [x1, #24]
    ldr w3, [x1, #32]
    ldr w1, [x1, #40]
    and w2, w2, #0xff
    and w3, w3, #0xff
    mov x0, sp
    bl _entm_block_event
    LEAVE

; ---- entity data

; Lnm(EN*, w1 1 = make it) -> NM* or 0
Lnm:
    ENTER
    mov x19, x0
    ldr w20, [x19, #EN_ID]
    and w9, w20, #(NAMEBUCKET - 1)
    ADR x21, rm_names
    add x21, x21, w9, uxtw #3
    ldr x0, [x21]
1:  cbz x0, 2f
    ldr w9, [x0, #NM_ID]
    cmp w9, w20
    b.eq 9f
    ldr x0, [x0]
    b 1b
2:  cbz w1, 9f
    mov x0, #NM_SIZE
    bl _rt_alloc
    str w20, [x0, #NM_ID]
    str x19, [x0, #NM_EN]
    fmov s0, #1.0
    stp s0, s0, [x0, #NM_SCALE]
    ldr w9, [x19, #EN_TYPE]
    ADR x10, rm_types
    ldp w11, w12, [x10]             ; TY_PLAYER, TY_MANNEQUIN
    cmp w9, w11
    cset w13, eq
    mov w14, #2
    cmp w9, w12
    csel w13, w14, w13, eq
    str w13, [x0, #NM_AVATAR]
    mov w13, #1
    ldp w11, w12, [x10, #TY_FRAME]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.eq 3f
    mov w13, #2
    ldr w11, [x10, #TY_PAINTING]
    cmp w9, w11
    b.eq 3f
    mov w13, #3
    ldp w11, w12, [x10, #TY_GUARDIAN]
    mov w14, #80
    cmp w9, w11
    b.eq 31f
    mov w14, #60
    cmp w9, w12
    b.eq 31f
    mov w13, #0
    b 3f
31: str w14, [x0, #NM_CHARGE]
3:  str w13, [x0, #NM_KIND]
    ldr x9, [x21]
    str x9, [x0]
    str x0, [x21]
9:  LEAVE

; the own player's data: the server says when a glide begins and ends (apply_packet.rs), and only it counts the burning
; (Entity.DATA_SHARED_FLAGS_ID), the air (DATA_AIR_SUPPLY_ID) and the freezing (DATA_TICKS_FROZEN)
Lmeta_me:
    orr w9, w2, w3
    cbnz w9, 2f                     ; shared flags, a byte
    ldr w10, [x4]
    and w10, w10, #1
    ADR x9, _sv_vit
    str w10, [x9, #VT_FIRE]
    LDX 9, rm_pl
    cbz x9, 1f
    ldr w10, [x4]
    lsr w10, w10, #7
    ldr w11, [x9, #PL_FLAGS]
    bfi w11, w10, #27, #1           ; PF_GLIDE
    str w11, [x9, #PL_FLAGS]
1:  ret
2:  cmp w2, #1
    ccmp w2, #7, #4, ne
    b.ne 4f
    cmp w3, #1
    b.ne 1b
    ldr w10, [x4]
    ADR x9, _sv_vit
    cmp w2, #7
    b.eq 5f
    str w10, [x9, #VT_AIR]
    ret
5:  str w10, [x9, #VT_FROZEN]
    ret
4:  cmp w2, #14                     ; SLEEPING_POS_ID: lies down in that bed or gets up
    b.ne 41f
    cmp w3, #11
    b.ne 1b
    ldr w0, [x4]
    ldr w1, [x4, #8]
    ldr w2, [x4, #16]
    ldr w3, [x4, #24]
    LDX 4, rm_pl
    b _bg_rbed
41: sub w9, w2, #12                 ; perspective.rs own_arrows, own_stingers, own_shoulders: view.s has them
    cmp w9, #1
    b.hi 3f
    cmp w3, #1
    b.ne 1b
    ldr w10, [x4]
    ADR x11, _view_stuck
    str w10, [x11, w9, uxtw #2]
    ret
3:  sub w10, w2, #19
    cmp w10, #1
    b.hi 1b
    cmp w3, #SER_OPTUINT
    b.ne 1b
    str x30, [sp, #-16]!
    ldr w0, [x4]
    bl Lparrot
    ldr x30, [sp], #16
    add w10, w10, w10, lsl #1
    mov w11, #7
    lsl w11, w11, w10
    lsl w0, w0, w10
    ADR x9, _view_shoulders
    ldr w12, [x9]
    bic w12, w12, w11
    orr w12, w12, w0
    str w12, [x9]
    ret

; Lmeta(ctx, EN* or 0, w2 index, w3 serializer, const u64 fields[])
Lmeta:
    cbz x1, Lmeta_me
    PUSH
    stp x0, x1, [sp, #-48]!
    stp x2, x3, [sp, #16]
    str x4, [sp, #32]
    mov x0, x1
    mov w1, w2
    mov w2, w3
    mov x3, x4
    bl Lvalue
    ldp x2, x3, [sp, #16]
    ldr x4, [sp, #32]
    ldp x0, x1, [sp], #48
    ldp x29, x30, [sp], #16
    cmp w2, #15
    b.hs Lmeta_mob
    sub w9, w2, #12
    cmp w9, #1
    b.ls Lstuck
    cmp w2, #4
    b.eq 7f
    cmp w2, #6
    b.hi Lmeta_object
    mov w9, #0b1001101              ; 0 shared flags, 2 name, 3 name visible, 6 pose
    lsr w9, w9, w2
    tbnz w9, #0, 2f
1:  ret
7:  cmp w3, #8                      ; Entity.DATA_SILENT, what soundev.s and ambient.s ask
    b.ne 1b
    ldr w9, [x4]
    ldr w10, [x1, #E_PF]
    bfi w10, w9, #15, #1            ; PF_SILENT
    str w10, [x1, #E_PF]
    ret
2:  ENTER
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov x22, x4
    ldr w23, [x22]
    ; nothing is kept for what is as usual
    mov x0, x19
    cmp w23, #0
    cset w1, ne
    bl Lnm
    cbz x0, 9f
    mov x24, x0
    cbz w20, 3f
    cmp w20, #2
    b.eq 4f
    cmp w20, #3
    b.eq 5f
    cmp w21, #20                    ; the pose
    b.ne 9f
    ldr w9, [x24, #NM_POSE]
    str w23, [x24, #NM_POSE]
    cmp w9, w23
    b.eq 6f
    mov x0, x19
    add w1, w23, #256
    bl Lkind_event
    b 6f
3:  cbnz w21, 9f
    str w23, [x24, #NM_SHARED]
    b 6f
4:  cmp w21, #6
    b.ne 9f
    ldr x0, [x24, #NM_NAME]
    str xzr, [x24, #NM_NAME]
    bl Lput
    cbz w23, 9f
    ldp x0, x1, [x22, #8]
    bl Lcodes
    str x0, [x24, #NM_NAME]
    b 9f
5:  cmp w21, #8
    b.ne 9f
    str w23, [x24, #NM_SHOWN]
    b 9f
6:  mov x0, x24
    bl Lpose
9:  LEAVE

; Lspawned(ctx, EN*, w2 data): what its kind starts with, and where what hangs hangs
Lspawned:
    ENTER
    mov x19, x1
    mov w20, w2
    mov x0, x19
    mov w1, w20
    bl Lborn
    mov x0, x19                     ; what is seen as it comes: a llama's spit
    bl _pw_spawned
    ldr w9, [x19, #EN_TYPE]
    ADR x10, rm_types + TY_FRAME
    mov w11, #5
1:  ldr w12, [x10], #4
    cmp w9, w12
    b.eq 2f
    subs w11, w11, #1
    b.ne 1b
    LEAVE
2:  mov x0, x19
    mov w1, #1
    bl Lnm
    mov x21, x0
    ldr w9, [x21, #NM_KIND]
    cmp w9, #3
    b.eq 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    str w10, [x19, #HG_POS]
    str w11, [x19, #HG_POS+4]
    str w12, [x19, #HG_POS+8]
    cmp w9, #2
    b.eq 3f
    bl Lface
    str wzr, [x19, #HG_TURN]
    mov x0, x19
    bl _hang_refit                  ; its box at the wall, and EN_POS in the middle of it: what the crosshair finds
    LEAVE
3:  mov w9, #3                      ; a painting: north, west, east, all else south
    cmp w20, #2
    ccmp w20, #4, #4, ne
    ccmp w20, #5, #4, ne
    csel w9, w20, w9, eq
    str w9, [x19, #HG_FACE]
    CSTR x0, "minecraft:kebab"
    bl Lvariant
    mov w0, #0                      ; VariantUtils.getAny
    bl Lvariant_id
    mov x0, x19
    bl _hang_refit
9:  LEAVE
Lface: ; w20 -> the frame x19 looks there, 0..5
    cmp w20, #0
    csel w9, w20, wzr, gt
    mov w10, #5
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #HG_FACE]
    ret
; Lvariant_id(w0 id in the server's registry): the painting x19 with NM x21 shows it. Stays when there is none
Lvariant_id:
    ENTER NV_SIZE
    mov w22, w0
    CSTR x0, "painting_variant"
    bl _net_reg
    mov w1, w22
    mov x2, sp
    bl _net_reg_entry
    cbz x0, 9f
    bl Lvariant
9:  LEAVE
Lvariant: ; (x0 cstr). The registries go with a new configuration, so it is copied
    PUSH
    stp x0, xzr, [sp, #-16]!
    bl _strlen
    mov x2, x0
    ldr x1, [sp], #16
    cmp x2, #67                     ; none that the game has is as long
    b.hi 1f
    add x2, x2, #1
    add x0, x21, #NM_VARIANT
    bl _memcpy
    add x9, x21, #NM_VARIANT
    str x9, [x19, #HG_VARIANT]
1:  POP

; Lparrot(w0 value of an optional unsigned int) -> w0 0 none, else the variant, 0 to 4, and one. Clobbers w9
Lparrot:
    cbz w0, 1f
    sub w0, w0, #1
    cmp w0, #0
    csel w0, w0, wzr, ge
    mov w9, #4
    cmp w0, w9
    csel w0, w0, w9, le
    add w0, w0, #1
1:  ret
; Lstuck(x1 EN*, w2 12 or 13, w3 serializer, x4 fields): LivingEntity.DATA_ARROW_COUNT_ID and DATA_STINGER_COUNT_ID.
; entmodel.s draws them on players only, 128 at most
Lstuck:
    cmp w3, #1
    b.ne 9f
    ldr w9, [x1, #EN_TYPE]
    ADR x10, rm_types
    ldp w10, w11, [x10]             ; TY_PLAYER, TY_MANNEQUIN
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.ne 9f
    ldr w9, [x4]
    cmp w9, #0
    csel w9, w9, wzr, gt
    mov w10, #255
    cmp w9, w10
    csel w9, w9, w10, lo
    add x10, x1, #(EN_DATA0+1-12)
    strb w9, [x10, w2, uxtw]
9:  ret
; Lmeta for what mobs have from 15 on, remote_mob_data.rs: small, angry, a sniffer's state. The words are the ones
; that entmodel.s reads for the type. All else goes on to Lmeta_object
Lmeta_mob:
    ENTER 16
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov x22, x4
    str x0, [sp]
    ldr x23, [x4]
    ldr w24, [x19, #EN_TYPE]
    ADR x25, rm_types
    ldp w9, w10, [x25]              ; TY_PLAYER, TY_MANNEQUIN. apply_packet.rs, Avatar's two
    cmp w24, w9
    ccmp w20, #19, #0, eq
    b.hs 03f
    cmp w24, w9
    ccmp w24, w10, #4, ne
    b.ne 02f
    cmp w20, #16
    b.ne 01f
    cbnz w21, 02f
    mvn w9, w23                     ; DATA_PLAYER_MODE_CUSTOMISATION: entmodel.s wants the layers that are hidden
    and w9, w9, #0x7f
    strb w9, [x19, #EN_DATA0]       ; what hangs on the body lies behind it
    b 9f
01: cmp w20, #15
    b.ne 02f
    cbz w21, 02f
    ldr w9, [x19, #ED_BITS]         ; DATA_PLAYER_MAIN_HAND: 0 the left one
    cmp w23, #0
    cset w10, eq
    bfi w9, w10, #1, #1
    str w9, [x19, #ED_BITS]
    b 9f
03: cmp w20, #20                    ; Player.DATA_SHOULDER_PARROT_LEFT and _RIGHT: remote_mob_data.rs avatar_poses
    b.hi 9f
    cmp w21, #SER_OPTUINT
    b.ne 9f
    mov w0, w23
    bl Lparrot
    ldrb w9, [x19, #EN_DATA0+3]
    sub w10, w20, #19
    add w10, w10, w10, lsl #1       ; bits 0 to 2 or 3 to 5
    mov w11, #7
    lsl w11, w11, w10
    lsl w0, w0, w10
    bic w9, w9, w11
    orr w9, w9, w0
    strb w9, [x19, #EN_DATA0+3]
    b 9f
02: cmp w20, #15
    b.ne 2f
    cbnz w21, 9f
    ldr w9, [x25, #TY_STAND]
    cmp w24, w9
    b.eq 1f
    ldr s0, [x19, #EN_MAXHP]        ; Mob.DATA_MOB_FLAGS_ID; displays have something else there
    fcmp s0, #0.0
    b.le 9f
    ldr w9, [x19, #EN_FLAGS]
    lsr w10, w23, #2
    bfi w9, w10, #10, #1            ; EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
    b 9f
1:  ldr w9, [x19, #ED_BITS]         ; ArmorStand: 1 small, 4 arms, 8 no plate, 16 a marker
    lsr w10, w23, #2
    bfi w9, w10, #13, #2
    str w9, [x19, #ED_BITS]
    ADR x26, young_end
    add x9, x26, #YG_BYTES
    tst w23, #1
    csel x26, x26, xzr, ne
    tst w23, #16
    csel x26, x9, x26, ne
    b 4f
2:  cmp w21, #8                     ; a bool
    b.ne 5f
    ldr w9, [x25, #TY_ENDERMAN]
    cmp w24, w9
    b.eq 6f
    ldr w9, [x25, #TY_CREAKING]
    cmp w24, w9
    b.eq 7f
    cmp w20, #17
    b.hi 8f
    ADR x26, young
    ADR x9, rm_young
    mov w10, #YOUNGS
3:  ldr w11, [x9], #4
    cmp w11, w24
    b.eq 31f
    add x26, x26, #YG_BYTES
    subs w10, w10, #1
    b.ne 3b
    b 8f
31: ldr x0, [x26, #YG_NAME]         ; lan/mod.rs baby_index: 17 for a piglin, 16 for the others
    CSTR x1, "minecraft:piglin"
    bl _strcmp
    cmp w0, #0
    mov w9, #16
    cinc w9, w9, eq
    cmp w20, w9
    b.ne 9f
    tst w23, #1
    csel x26, x26, xzr, ne
4:  mov x0, x19                     ; x26 = YG* or 0
    cmp x26, #0
    cset w1, ne
    bl Lnm
    cbz x0, 9f
    str x26, [x0, #NM_BABY]
    ldr w9, [x19, #EN_FLAGS]
    cmp x26, #0
    cset w10, ne
    bfi w9, w10, #7, #1             ; EF2_BABY
    str w9, [x19, #EN_FLAGS]
    bl Lpose
    b 9f
6:  cmp w20, #17                    ; Enderman.DATA_CREEPY: hostile.s's word
    b.ne 9f
    ldr w9, [x19, #HD_FLAGS]
    bfi w9, w23, #5, #1
    str w9, [x19, #HD_FLAGS]
    b 9f
7:  cmp w20, #17                    ; Creaking.IS_ACTIVE
    b.ne 9f
    ldr w9, [x19, #ED_BITS]
    bfi w9, w23, #12, #1
    str w9, [x19, #ED_BITS]
    b 9f
5:  cmp w21, #2                     ; a long: when the anger ends
    b.ne 51f
    ldp w9, w10, [x25, #TY_BEE]     ; and TY_WOLF
    mov w26, #1
    cmp w24, w9
    ccmp w20, #19, #0, eq
    b.eq 52f
    mov w26, #2
    cmp w24, w10
    ccmp w20, #22, #0, eq
    b.ne 9f
52: mov x0, x19
    mov w1, #1
    bl Lnm
    str x23, [x0, #NM_ANGER]
    str w26, [x0, #NM_MAD]
    bl Langer
    b 9f
51: ldr w9, [x25, #TY_SNIFFER]
    cmp w24, w9
    ccmp w20, #18, #0, eq
    b.ne 8f
    mov x0, x19
    mov w1, #1
    bl Lnm
    cmp w23, #0                     ; clamp(0, 6)
    csel w23, w23, wzr, gt
    mov w9, #6
    cmp w23, w9
    csel w23, w23, w9, lt
    ldr w9, [x0, #NM_STATE]         ; Sniffer.animate: a state that is still the same goes on
    cmp w9, w23
    b.eq 9f
    str w23, [x0, #NM_STATE]
    ADR x9, sniffer_word
    ldrb w9, [x9, w23, uxtw]
    ldr w10, [x19, #EN_AGE]
    add w10, w10, #1
    add x11, x19, #EN_DATA0
    stp wzr, wzr, [x11, #4]
    stp wzr, wzr, [x11, #12]
    str wzr, [x11, #20]
    cbz w9, 53f
    str w10, [x11, w9, uxtw]
53: cmp w23, #4
    cset w10, eq
    ldr w9, [x19, #ED_BITS]
    bfi w9, w10, #13, #1            ; it searches
    str w9, [x19, #ED_BITS]
    bl Lpose
    b 9f
8:  ldr x0, [sp]
    mov x1, x19
    mov w2, w20
    mov w3, w21
    mov x4, x22
    bl Lmeta_object
9:  LEAVE

; Langer(NM*): a bee's or wolf's anger lasts until the server's clock says so (bee.rs angry). Leaf, keeps x0
Langer:
    ldr x9, [x0, #NM_ANGER]
    ldr x10, [x0, #NM_EN]
    ADR x11, _lvl_main
    ldr x11, [x11, #LVL_TIME]
    subs x11, x9, x11
    ccmp x9, #0, #4, gt             ; both above 0
    cset w9, gt
    ldr w11, [x0, #NM_MAD]
    cmp w11, #1
    b.eq 1f
    str w9, [x10, #EN_DATA0+36]     ; passive.s's word: ticks left, only above 0 counts
    ret
1:  ldr w11, [x10, #ED_BITS]
    bfi w11, w9, #12, #1
    str w11, [x10, #ED_BITS]
    ret

; the rest of Lmeta: directions, turns, variants, targets. The frame's item is in EN_STACK already
Lmeta_object:
    cmp w2, #17
    b.ls 8f
    ret
8:  ENTER
    mov x19, x1
    mov w22, w2
    mov w23, w3
    ldr w20, [x4]
    mov x0, x19
    mov w1, #0
    bl Lnm
    cbz x0, 9f
    mov x21, x0
    ldr w9, [x21, #NM_KIND]
    cmp w9, #2
    b.lo 1f
    b.eq 3f
    cmp w22, #17                    ; a guardian: Guardian.onSyncedDataUpdated
    ccmp w23, #1, #0, eq
    b.ne 9f
    str w20, [x21, #NM_AIM]
    str wzr, [x19, #HD_B]
    bl Ltarget
    b 9f
1:  cbz w9, 9f                      ; a frame
    cmp w22, #8
    b.ne 2f
    cmp w23, #12
    b.ne 9f
    bl Lface
    b 5f
2:  cmp w22, #9                     ; a map needs the whole block
    b.eq 5f
    cmp w22, #10
    ccmp w23, #1, #0, eq
    b.ne 9f
    and w20, w20, #7                ; rem_euclid(8)
    str w20, [x19, #HG_TURN]
    b 9f
3:  cmp w22, #8                     ; a painting
    b.ne 4f
    sub w9, w20, #2
    cmp w23, #12
    ccmp w9, #3, #2, eq
    b.hi 9f
    str w20, [x19, #HG_FACE]
    b 5f
4:  cmp w22, #9
    mov w9, #34                     ; a holder of one
    ccmp w23, w9, #0, eq
    b.ne 9f
    subs w0, w20, #1
    b.lo 9f
    bl Lvariant_id
5:  mov x0, x19
    bl _hang_refit
9:  LEAVE
; Ltarget: the guardian x19 with NM x21 aims at the entity with that id, once it is there. Keeps the number, as
; Horizon does: a target may come after the word of it
Ltarget:
    PUSH
    ldr w0, [x21, #NM_AIM]
    ldr w9, [x19, #HD_FLAGS]
    cmp w0, #0
    cset w10, ne
    bfi w9, w10, #0, #1
    str w9, [x19, #HD_FLAGS]
    cbz w0, 2f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w0, w9
    b.eq 1f
    bl _play_ent
    b 2f
1:  mov w0, #1                      ; us
2:  str x0, [x19, #EN_TARGET]
    POP

; Lgone(ctx, EN*): it leaves the world
Lgone:
    ENTER
    mov x19, x1
    ldr w0, [x19, #EN_ID]
    bl _ride_gone
    ADR x9, rm_names
    mov w10, #NAMEBUCKET
4:  ldr x11, [x9], #8
5:  cbz x11, 6f
    ldr x12, [x11, #NM_EN]
    ldr x11, [x11]
    ldr x13, [x12, #EN_TARGET]
    cmp x13, x19
    b.ne 5b
    str xzr, [x12, #EN_TARGET]
    b 5b
6:  subs w10, w10, #1
    b.ne 4b
    ldr w20, [x19, #EN_ID]
    and w9, w20, #(NAMEBUCKET - 1)
    ADR x21, rm_names
    add x21, x21, w9, uxtw #3
1:  ldr x22, [x21]
    cbz x22, 9f
    ldr w9, [x22, #NM_ID]
    cmp w9, w20
    b.eq 2f
    mov x21, x22
    b 1b
2:  ldr x9, [x22]
    str x9, [x21]
    ldr x0, [x22, #NM_NAME]
    bl Lput
    mov x0, x22
    bl Lput
9:  LEAVE

; Lpose(NM*): Mob::dims_in_pose: the size its pose and youth give it. What else its data makes of it is in NM_SCALE and NM_TALL
Lpose:
    ENTER
    mov x19, x0
    ldr x20, [x19, #NM_EN]
    ldr w21, [x19, #NM_POSE]
    ldr w9, [x19, #NM_AVATAR]
    cmp w9, #2
    b.ne 1f
    ldr w10, [x20, #EN_FLAGS]       ; a mannequin has no key to sneak with
    cmp w21, #5
    cset w11, eq
    bfi w10, w11, #11, #1           ; EF2_SNEAK
    str w10, [x20, #EN_FLAGS]
1:  mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w22, [x20, #EN_TYPE]
    add x9, x0, x22, lsl #6         ; ET_SIZE
    ldp s0, s1, [x9, #ET_WIDTH]
    ldr s2, [x9, #ET_EYE]
    mov w23, #1
    ADR x10, size_sleep
    cmp w21, #2
    b.eq 5f
    ldr w9, [x19, #NM_AVATAR]
    cbz w9, 2f
    ADR x10, size_low
    cmp w21, #1                     ; gliding, swimming, spinning
    b.eq 5f
    cmp w21, #3
    b.eq 5f
    cmp w21, #4
    b.eq 5f
    ADR x10, size_crouch
    cmp w21, #5
    b.eq 5f
    ADR x10, size_dying
    cmp w21, #7
    b.eq 5f
    b 4f
2:  mov w23, #0
    ADR x11, rm_types
    ldr w12, [x11, #TY_SNIFFER]
    ldr w9, [x19, #NM_STATE]
    cmp w22, w12
    ccmp w9, #5, #0, eq             ; it digs
    b.ne 21f
    mov w23, #1
    ADR x10, c_sniffer
    ldp s3, s2, [x10]
    fsub s1, s1, s3
21: ldr x9, [x19, #NM_BABY]
    cbz x9, 23f
    ldr w10, [x9, #YG_HOW]
    cbz w10, 23f
    mov w23, #1
    ldp s3, s4, [x9, #YG_SIZE]
    ldr s5, [x9, #YG_SIZE+8]
    cmp w10, #1
    b.ne 22f
    fmov s0, s3
    fmov s1, s4
    fmov s2, s5
    b 23f
22: fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    cmp w10, #3
    fcsel s2, s5, s2, eq
23: ldr w12, [x11, #TY_GOAT]
    cmp w22, w12
    ccmp w21, #6, #0, eq            ; a long jump
    b.ne 24f
    mov w23, #1
    ADR x10, c_goat
    ldr s3, [x10]
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
24: ldp w12, w13, [x11, #TY_CAMEL]  ; and TY_HUSK
    cmp w22, w12
    ccmp w22, w13, #4, ne
    ccmp w21, #10, #0, eq           ; sitting
    b.ne 25f
    mov w23, #1
    ldr x9, [x19, #NM_BABY]
    ADR x10, size_camel
    ADR x12, size_calf
    cmp x9, #0
    csel x10, x12, x10, ne
    b 5f
25: ldr w12, [x11, #TY_WARDEN]
    sub w9, w21, #13                ; emerging, digging
    cmp w22, w12
    ccmp w9, #1, #2, eq
    b.hi 26f
    mov w23, #1
    ADR x10, c_warden
    ldp s1, s2, [x10]
26: ldp s3, s4, [x19, #NM_SCALE]    ; and NM_TALL
    fmov s5, #1.0
    fcmp s3, s5
    fccmp s4, s5, #0, eq
    b.eq 27f
    mov w23, #1
    fmul s4, s3, s4
    fmul s0, s0, s3
    fmul s1, s1, s4
    fmul s2, s2, s4
27: cbnz w23, 6f
4:  mov w23, #0                     ; the type's own, if it had another
    ldr w9, [x19, #NM_SIZED]
    cbz w9, 9f
    b 6f
5:  ldp s0, s1, [x10]
    ldr s2, [x10, #8]
6:  str w23, [x19, #NM_SIZED]
    mov x0, x20
    bl _ent_set_size
9:  LEAVE

; Lposes: every tick: Mob::tick_avatar_pose: how far players lie in the water
Lposes:
    ENTER
    ADR x19, rm_names
    mov w20, #NAMEBUCKET
    ADR x9, c_swim
    ldr s8, [x9]
1:  ldr x21, [x19], #8
2:  cbz x21, 7f
    ldr x22, [x21, #NM_EN]
    ldr w9, [x21, #NM_AIM]          ; guardian.rs client_tick
    cbz w9, 21f
    ldr w9, [x22, #HD_B]
    ldr w10, [x21, #NM_CHARGE]
    cmp w9, w10
    cinc w9, w9, lt
    str w9, [x22, #HD_B]
    mov x23, x19
    mov x19, x22
    bl Ltarget
    mov x19, x23
21: ldr w9, [x21, #NM_MAD]
    cbz w9, 22f
    mov x0, x21
    bl Langer
22: ldr w9, [x21, #NM_AVATAR]
    cbz w9, 6f
    ldp w9, w10, [x21, #NM_POSE]    ; and NM_SHARED
    ubfx w10, w10, #7, #1           ; still gliding
    cmp w9, #1                      ; the gliding pose after a glide counts as well
    ccmp w10, #0, #0, eq
    ccmp w9, #3, #4, ne
    cset w23, eq
    ldr w11, [x22, #ED_BITS]
    bfi w11, w23, #13, #1
    bfi w11, w10, #15, #1           ; gliding: entmodel.s spreads the wings and lays the body down
    str w11, [x22, #ED_BITS]
    ldr s0, [x22, #ED_SWIM]
    fadd s1, s0, s8
    fsub s2, s0, s8
    fmov s3, #1.0
    movi d4, #0
    fmin s1, s1, s3
    fmax s2, s2, s4
    cmp w23, #0
    fcsel s1, s1, s2, ne
    str s1, [x22, #ED_SWIM]
    mov w0, #0
    fcmp s1, #0.0
    b.eq 3f
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ADR x0, _lvl_main
    bl _ent_fluid_at
3:  cmp w0, #1
    cset w9, eq
    ldr w10, [x22, #EN_FLAGS]
    bfi w10, w9, #4, #1             ; EF2_INWATER
    str w10, [x22, #EN_FLAGS]
6:  mov x0, x21
    bl Lkind_tick
    ldr x21, [x21]
    b 2b
7:  subs w20, w20, #1
    b.ne 1b
    LEAVE

; ---- the name

; _rm_custom(const EN*) -> x0 cstr or 0: Entity.getCustomName alone. A player has none
FN _rm_custom
    ENTER
    mov w1, #0
    bl Lnm
    cbz x0, 9f
    ldr x0, [x0, #NM_NAME]
9:  LEAVE

; _rm_name(const EN*) -> x0 cstr or 0, w1 flags, x2 cstr or 0: what _entm_set_names' function answers for a server's
; entity: the name with its team's prefix, suffix and color; 1 a player, 2 CustomNameVisible, 4 something rides
; it, 8 its team says that it shows; the score below it. The texts are good until the next call.
FN _rm_name
    ENTER
    mov x19, x0
    LDW 9, _rm_active
    cbz w9, 8f
    ldr w9, [x19, #EN_ID]
    ADR x20, _play_me
    ldr w10, [x20, #PM_ID]
    cmp w9, w10                     ; nobody sees a name over himself
    b.eq 8f
    ldr w9, [x19, #EN_TYPE]
    ADR x10, rm_types
    ldr w10, [x10, #TY_PLAYER]
    cmp w9, w10
    b.ne 1f
    add x0, x19, #EN_UUID
    bl _play_info
    cbz x0, 8f
    add x23, x0, #PI_NAME
    mov x24, x23                    ; who it is
    mov w25, #1
    b 2f
1:  mov x0, x19
    mov w1, #0
    bl Lnm
    cbz x0, 8f
    ldr x23, [x0, #NM_NAME]
    cbz x23, 8f
    ldr w25, [x0, #NM_SHOWN]
    lsl w25, w25, #1
    mov x0, x19
    bl _sb_who
    mov x24, x0
2:  ldr w10, [x19, #EN_ID]
    ADR x9, _ride_list
3:  ldr x9, [x9]
    cbz x9, 4f
    ldr w11, [x9, #RD_ON]
    cmp w11, w10
    b.ne 3b
    orr w25, w25, #4
4:  ldr w9, [x19, #EN_TYPE]         ; ArmorStandRenderer.shouldShowName: CustomNameVisible alone, no team, no sight
    ADR x10, rm_types
    ldr w10, [x10, #TY_STAND]
    cmp w9, w10
    b.ne 41f
    tbz w25, #1, 8f
    b 5f
41: mov x0, x24
    ADR x1, _sb_me
    ldr w9, [x20, #PM_MODE]
    cmp w9, #3                      ; spectators see everything
    cset w2, eq
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    cset w3, ne
    bl _sb_invisible
    eor w2, w0, #1
    mov x0, x24
    ADR x1, _sb_me
    bl _sb_shows_name
    cbz w0, 8f
    cmp w0, #1
    b.ne 5f                         ; -1: no team
    orr w25, w25, #8
5:  mov x0, x24
    bl _sb_below
    mov x26, x0
    mov x0, x24
    mov x1, x23
    bl _sb_name
    mov w1, w25
    mov x2, x26
    LEAVE
8:  mov x0, #0
    mov w1, #0
    mov x2, #0
    LEAVE

; ---------------------------------------------------------------- what the data of each kind draws
; Entity data that Horizon reads (remote_mob_data.rs, remote_objects.rs, remote_projectiles.rs), the entity events
; it draws (mobs/sync.rs entity_event) and what its clients animate by themselves (client_tick in mobs/), as the
; words entmodel.s reads for the type. Three layouts of living things: its own words, passive.s's and hostile.s's.

; its own words
.set WD0, EN_DATA0
.set WD1, EN_DATA0+4
.set WD2, EN_DATA0+8
.set WD3, EN_DATA0+12
.set WD4, EN_DATA0+16
.set WD5, EN_DATA0+20
.set WD6, EN_DATA0+24
.set WD7, EN_DATA0+28
.set WUSE, EN_DATA0+32          ; ticks an item is used
.set WFL, EN_DATA0+36           ; WF_*
.set WF_RIDING, 0               ; bit numbers
.set WF_LEFTY, 1
.set WF_USING, 2
.set WF_USEOFF, 3
.set WF_CHARGED, 4
.set WF_SHAKING, 5
.set WF_SPECTATOR, 6
.set WF_SITTING, 7
.set WF_SADDLE, 8
.set WF_TAME, 9
.set WF_CHEST, 10
.set WF_SHEARED, 11
.set WF_ANGRY, 12
.set WF_A, 13
.set WF_B, 14
.set WF_C, 15
.set WF_RIDDEN, 17
; passive.s
.set WP_VAR, EN_DATA0+1         ; u8
.set WP_VAR2, EN_DATA0+2        ; u8
.set WP_COLOR, EN_DATA0+4       ; u8
.set WP_BITS, EN_DATA0+8        ; 0 sheared, 1 tame, 3 in the sitting pose, 5 left-handed
.set WP_U, EN_EXTRA+40
; hostile.s
.set WH_A, EN_DATA0
.set WH_B, EN_DATA0+4
.set WH_BITS, EN_DATA0+8        ; 0 charged, 2 left-handed, 7 sheared, 9 charges a crossbow, 13 swims, 14 drinks, 18 moves, 20 immune,
                                ; 24 dances, 25 celebrates
.set WH_C, EN_DATA0+12
.set WH_D, EN_DATA0+16
.set WH_E, EN_DATA0+20
.set WH_FUSE, EN_DATA0+24

.set RB_ERR, 16                 ; netbuf.s
.set RB_SIZE, 32

; MB: a kind. Its types' names follow, 0 at the end
.set MB_ROWS, 0                 ; MR[]
.set MB_TICK, 8                 ; every tick, after the age went up; or 0. All get x19 EN*, x21 NM*
.set MB_EVENT, 16               ; (w0 entity event, or 256 + the new pose); or 0
.set MB_BORN, 24                ; (w0 data of the spawn): what the server leaves out because it is the default; or 0
.set MB_LAYOUT, 32
.set MB_NAMES, 40
.set LY_OWN, 0
.set LY_PASSIVE, 1
.set LY_HOSTILE, 2
.set LY_OBJECT, 3               ; not a living thing (or an armor stand)
; MR: one value. All rows with its index and serializer are done in order
.set MR_INDEX, 0                ; u8, 255 = the end
.set MR_SER, 1                  ; u8 serializer
.set MR_OP, 2                   ; u8 OP_*, + OP_NM: MR_OFF is into the NM
.set MR_ARG, 3                  ; u8 OP_MASK, OP_NAME: 1 = a byte. OP_BIT, OP_POS: the bit to set
.set MR_OFF, 4                  ; u16
.set MR_SHIFT, 6                ; u16
.set MR_LO, 8                   ; i32, i32; or a pointer
.set MR_HI, 12
.set MR_SIZE, 16
.set OP_WORD, 0                 ; between lo and hi
.set OP_MASK, 1                 ; (v >> shift) & lo, at most hi
.set OP_BIT, 2                  ; bit shift of v, lo 1 = the reverse
.set OP_POS, 3                  ; v > 0
.set OP_CALL, 4                 ; (w0 value, x1 fields, w2 index)
.set OP_NAME, 5                 ; id in a registry of the server -> the row of that name in a list
.set OP_NM, 128

.macro FC r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
lfc\@: .float \v
    .text
    adrp x17, lfc\@@PAGE
    ldr \r, [x17, lfc\@@PAGEOFF]
.endm
.macro RWORD ix, ser, off, lo=-0x80000000, hi=0x7fffffff, nm=0
    .byte \ix, \ser, OP_WORD + \nm, 0
    .short \off, 0
    .long \lo, \hi
.endm
.macro RMASK ix, ser, off, shift, mask, max, byte=0
    .byte \ix, \ser, OP_MASK, \byte
    .short \off, \shift
    .long \mask, \max
.endm
.macro RBIT ix, ser, off, to, from=0, not=0, nm=0
    .byte \ix, \ser, OP_BIT + \nm, \to
    .short \off, \from
    .long \not, 0
.endm
.macro RPOS ix, ser, off, to
    .byte \ix, \ser, OP_POS, \to
    .short \off, 0
    .long 0, 0
.endm
.macro RCALL ix, ser, fn
    .byte \ix, \ser, OP_CALL, 0
    .short 0, 0
    .quad \fn
.endm
.macro RNAME ix, ser, off, list, byte=0
    .byte \ix, \ser, OP_NAME, \byte
    .short \off, 0
    .quad \list
.endm
.macro REND
    .byte 255, 0, 0, 0
    .long 0, 0, 0
.endm
.macro KIND layout, rows, tick, event, born, names:vararg
    .quad \rows, \tick, \event, \born, \layout
.irp n, \names
    .section __TEXT,__cstring,cstring_literals
Lkd_\n: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Lkd_\n
.endr
    .quad 0
.endm

.section __TEXT,__const
; a registry, then its names in the order of entmodel.s's rows
.macro LIST label, registry, names:vararg
\label: .asciz "\registry"
.irp n, \names
    .asciz "\n"
.endr
    .byte 0
.endm
LIST ls_pig, pig_variant, temperate, warm, cold
LIST ls_cow, cow_variant, temperate, warm, cold
LIST ls_chicken, chicken_variant, temperate, warm, cold
LIST ls_frog, frog_variant, temperate, warm, cold
LIST ls_wolf, wolf_variant, pale, spotted, snowy, black, ashen, rusty, woods, chestnut, striped
LIST ls_cat, cat_variant, tabby, black, red, siamese, british_shorthair, calico, persian, ragdoll, white, jellie, all_black
LIST ls_znautilus, zombie_nautilus_variant, temperate, warm
; built-in ones
LIST ls_vtype, "minecraft:villager_type", plains, desert, jungle, savanna, snow, swamp, taiga
LIST ls_vjob, "minecraft:villager_profession", none, armorer, butcher, cartographer, cleric, farmer, fisherman, fletcher, leatherworker, librarian, mason, nitwit, shepherd, toolsmith, weaponsmith
.p2align 2
t_ease10:                       ; (1 - cos(pi i / 10)) / 2, axolotl.rs factor
    .float 0, 0.024471742, 0.0954915, 0.20610737, 0.3454915, 0.5, 0.6545085, 0.79389262, 0.9045085, 0.97552826, 1
t_standrest:                    ; ArmorStand's poses: head, body, arms, legs, left before right, degrees
    .float 0, 0, 0,  0, 0, 0,  -10, 0, -10,  -15, 0, 10,  -1, 0, -1,  1, 0, 1
t_salmon: .float 0.5, 1, 1.5
t_puffer: .float 0.5, 0.7, 1

.section __DATA,__const
.p2align 3
mr_none: REND
mr_avatar:
    RBIT 15, 42, WFL, WF_LEFTY, 0, 1        ; the main hand: 0 left
    RCALL 16, 0, Lm_skin
    REND
mr_sheep:
    RMASK 18, 0, WP_COLOR, 0, 15, 15, 1
    RBIT 18, 0, WP_BITS, 0, 4
    REND
mr_pig: RNAME 19, 28, WP_VAR, ls_pig, 1
    REND
mr_cow: RNAME 18, 23, WP_VAR, ls_cow, 1
    REND
mr_chicken: RNAME 18, 30, WP_VAR, ls_chicken, 1
    REND
mr_cat:
    RBIT 18, 0, WP_BITS, 3, 0
    RBIT 18, 0, WP_BITS, 1, 2
    RNAME 20, 21, WP_VAR, ls_cat, 1
    RBIT 21, 8, NM_FL, 0, 0, 0, OP_NM
    RBIT 22, 8, NM_FL, 1, 0, 0, OP_NM
    RMASK 23, 1, WP_COLOR, 0, 15, 15, 1
    REND
mr_wolf:
    RBIT 18, 0, WP_BITS, 3, 0
    RBIT 18, 0, WP_BITS, 1, 2
    RBIT 20, 8, WP_U, 0                     ; it begs
    RMASK 21, 1, WP_COLOR, 0, 15, 15, 1
    RNAME 23, 25, WP_VAR, ls_wolf, 1
    REND
mr_rabbit: RCALL 18, 1, Lm_rabbit
    REND
mr_horse:
    RCALL 18, 0, Lm_horse
    RMASK 19, 1, WP_VAR, 0, 255, 6, 1
    RMASK 19, 1, WP_VAR2, 8, 255, 4, 1
    REND
mr_donkey: RBIT 19, 8, WFL, WF_CHEST
mr_undeadhorse:
    RBIT 18, 0, NM_FL, 0, 4, 0, OP_NM       ; eats
    RBIT 18, 0, NM_FL, 1, 5, 0, OP_NM       ; stands
    REND
mr_llama:
    RBIT 19, 8, WFL, WF_CHEST
    RWORD 21, 1, WD0, 0, 3
    REND
mr_camel:
    RCALL 19, 8, Lm_dash
    RCALL 20, 2, Lm_camelpose
    REND
mr_mooshroom: RCALL 18, 1, Lm_mooshroom
    REND
mr_fox:
    RWORD 18, 1, WD0, 0, 1
    RBIT 19, 0, WFL, WF_SITTING, 0
    RBIT 19, 0, WFL, WF_A, 2                ; crouches
    RBIT 19, 0, NM_FL, 0, 3, 0, OP_NM       ; interested
    RBIT 19, 0, WFL, WF_ANGRY, 4            ; pounces
    RBIT 19, 0, WFL, WF_B, 5                ; sleeps
    RBIT 19, 0, WFL, WF_C, 6                ; on its face
    REND
mr_panda:
    RPOS 18, 1, WFL, WF_A
    RWORD 19, 1, WD1
    RPOS 20, 1, WFL, WF_C
    RWORD 21, 0, NM_N, 0, 6, OP_NM
    RCALL 21, 0, Lm_genes
    RWORD 22, 0, NM_N+4, 0, 6, OP_NM
    RCALL 22, 0, Lm_genes
    RBIT 23, 0, WFL, WF_B, 1                ; sneezes
    RBIT 23, 0, NM_FL, 0, 2, 0, OP_NM       ; rolls
    RBIT 23, 0, WFL, WF_SITTING, 3
    RBIT 23, 0, NM_FL, 1, 4, 0, OP_NM       ; on its back
    REND
mr_bear: RBIT 18, 8, NM_FL, 0, 0, 0, OP_NM
    REND
mr_bat: RBIT 16, 0, WP_U, 0
    REND
mr_snowgolem: RBIT 16, 0, WFL, WF_SHEARED, 4, 1
    REND
mr_turtle:
    RBIT 18, 8, WFL, WF_B
    RBIT 19, 8, WFL, WF_A
    REND
mr_goat:
    RBIT 19, 8, WFL, WF_A, 0, 1
    RBIT 20, 8, WFL, WF_B, 0, 1
    REND
mr_axolotl:
    RWORD 18, 1, WD0, 0, 4
    RBIT 19, 8, NM_FL, 0, 0, 0, OP_NM
    REND
mr_parrot: RWORD 20, 1, WD0, 0, 4
mr_nautilus:
    RBIT 18, 0, WFL, WF_SITTING, 0
    RBIT 18, 0, WFL, WF_TAME, 2
    REND
mr_znautilus:
    RBIT 18, 0, WFL, WF_SITTING, 0
    RBIT 18, 0, WFL, WF_TAME, 2
    RNAME 21, 32, WD0, ls_znautilus
    REND
mr_frog: RNAME 18, 27, WD0, ls_frog
    REND
mr_armadillo: RCALL 18, 36, Lm_armadillo
    REND
mr_bee:
    RBIT 18, 0, NM_FL, 0, 1, 0, OP_NM       ; rolls
    RBIT 18, 0, WFL, WF_B, 2                ; has stung
    RBIT 18, 0, WFL, WF_A, 3                ; nectar
    REND
mr_allay: RBIT 16, 8, WFL, WF_A
    REND
mr_salmon: RCALL 17, 1, Lm_salmon
    REND
mr_glowsquid: RWORD 18, 1, WD1      ; dark ticks left
    REND
mr_puffer: RCALL 17, 1, Lm_puffer
    REND
mr_tropical: RCALL 17, 1, Lm_tropical
    REND
mr_villager: RCALL 19, 18, Lm_villager
    RWORD 18, 1, EN_EXTRA+48                ; villager.s P_SHAKE: ticks it still shakes its head
    REND
mr_happyghast: RBIT 18, 8, WFL, WF_A        ; IS_LEASH_HOLDER: it holds one by four leads
    REND
mr_trader: RWORD 18, 1, WD3
    REND
mr_cube: RCALL 18, 1, Lm_cube
    REND
mr_sulfur:
    RCALL 18, 1, Lm_sulfur
    RCALL 19, 1, Lm_sulfurfuse
    REND
mr_phantom: RCALL 16, 1, Lm_phantom
    REND
mr_creeper:
    RWORD 16, 1, NM_N, , , OP_NM
    RBIT 17, 8, WH_BITS, 0
    RBIT 18, 8, NM_FL, 0, 0, 0, OP_NM
    REND
mr_enderman: RWORD 16, 15, WH_A, 0
    RCALL 17, 8, Lm_creepy                  ; the open mouth is Lmeta_mob's
    RBIT 18, 8, NM_FL, 0, 0, 0, OP_NM       ; stared at
    REND
mr_blaze: RBIT 16, 0, WH_BITS, 0
    REND
mr_vex: RBIT 16, 0, WFL, WF_CHARGED
    REND
mr_ghast: RBIT 16, 8, WH_BITS, 0
    REND
mr_drowned: RBIT 0, 0, WH_BITS, 13, 4
mr_zombie:
    RWORD 18, 8, WH_A
    RWORD 19, 8, WH_E
    REND
mr_skeleton: RWORD 16, 8, WH_A
    REND
mr_bogged: RBIT 16, 8, WH_BITS, 7
    REND
mr_zvillager:
    RWORD 20, 8, WH_A
    RCALL 21, 18, Lm_zvillager
    REND
mr_hoglin: RBIT 18, 8, WH_BITS, 20
    REND
mr_piglin:
    RBIT 16, 8, WH_BITS, 20
    RBIT 18, 8, WH_BITS, 9
    RBIT 19, 8, WH_BITS, 24                 ; dances
    REND
mr_vindicator: RBIT 16, 8, WH_BITS, 25      ; celebrates
    REND
mr_brute: RCALL 16, 8, Lm_brute
    REND
mr_witch: RBIT 17, 8, WH_BITS, 14
    REND
mr_pillager: RBIT 17, 8, WH_BITS, 9
    REND
mr_caster:
    RBIT 16, 8, NM_FL, 0, 0, 0, OP_NM       ; celebrates
    RWORD 17, 0, NM_N, 0, 127, OP_NM
    REND
mr_guardian: RBIT 16, 8, WH_BITS, 18
    REND
mr_wither:
    RWORD 17, 1, NM_N, , , OP_NM
    RWORD 18, 1, NM_N+4, , , OP_NM
    RWORD 19, 1, WD1, 0
    REND
mr_dragon:
    RBIT 15, 0, NM_FL, 0, 0, 0, OP_NM
    RCALL 16, 1, Lm_dragon
    REND
mr_coppergolem:
    RWORD 16, 38, WD0, 0, 3
    RWORD 17, 37, NM_N, 0, 4, OP_NM
    REND
mr_shulker:
    RWORD 16, 12, WD1, 0, 5
    RWORD 17, 0, NM_N, , , OP_NM
    RCALL 18, 0, Lm_shulker
    REND
mr_creaking:
    RBIT 16, 8, WFL, WF_A, 0, 1
    RCALL 18, 8, Lm_dies
    REND
mr_warden: RWORD 16, 1, NM_N, , , OP_NM
    REND
mr_stand:
.irp i, 16, 17, 18, 19, 20, 21
    RCALL \i, 9, Lm_standpose
.endr
    REND
mr_boat:
    RBIT 11, 8, WFL, WF_A
    RBIT 12, 8, WFL, WF_B
mr_hurts:
    RWORD 8, 1, WD0
    RWORD 9, 1, WD1
    RWORD 10, 3, WD4
    REND
mr_furnacecart: RCALL 13, 8, Lm_furnacecart
mr_cart:
    RCALL 11, 15, Lm_display
    RCALL 12, 1, Lm_displayat
    RWORD 8, 1, WD0
    RWORD 9, 1, WD1
    RWORD 10, 3, WD4
    REND
mr_cushion: RWORD 8, 43, WD0, 0, 15
    REND
mr_crystal: RBIT 9, 8, WFL, WF_A
    RCALL 8, 11, Lm_beam
    REND
mr_cloud:
    RCALL 8, 3, Lm_cloudsize
    RBIT 9, 8, NM_FL, 0, 0, 0, OP_NM        ; it waits
    RCALL 10, 16, Lm_cloudpart
    REND
mr_display:                                 ; display.s
.irp i, 8, 9, 10, 16, 22, 24, 25
    RCALL \i, 1, Lm_shown
.endr
    RCALL 11, 39, Lm_shown
    RCALL 12, 39, Lm_shown
    RCALL 13, 40, Lm_shown
    RCALL 14, 40, Lm_shown
.irp i, 17, 18, 19, 20, 21
    RCALL \i, 3, Lm_shown
.endr
.irp i, 15, 24, 26, 27
    RCALL \i, 0, Lm_shown
.endr
    RCALL 23, 5, Lm_shown
    RCALL 23, 7, Lm_shown
    RCALL 23, 14, Lm_shown
    REND
mr_hook:                                    ; fish.inc
    RWORD 8, 1, FH_HOOKED
    RCALL 9, 8, Lm_bites
    REND
mr_tnt: RWORD 9, 14, WD2                    ; its block
mr_number: RWORD 8, 1, WD0                  ; an orb's value, a fuse
    REND
mr_interaction:
    RCALL 8, 3, Lm_interwide
    RCALL 9, 3, Lm_intertall
    REND
mr_arrow: RPOS 11, 1, EN_EXTRA, 5           ; tipped
mr_spectral:
    RBIT 8, 0, EN_EXTRA, 2, 0               ; critical
    RBIT 8, 0, EN_EXTRA, 8, 1               ; through blocks
    RCALL 10, 8, Lm_stuck
    REND
mr_skull: RBIT 8, 8, EN_EXTRA, 7
    REND
mr_rocket:
    RWORD 9, 19, WD3
    RBIT 10, 8, EN_EXTRA, 9
    REND

.p2align 3
kinds:
KIND LY_OWN, mr_avatar, Lt_avatar, 0, Lb_avatar, player, mannequin
KIND LY_PASSIVE, mr_sheep, Lt_sheep, Le_sheep, 0, sheep
KIND LY_PASSIVE, mr_pig, 0, 0, 0, pig
KIND LY_PASSIVE, mr_cow, 0, 0, 0, cow
KIND LY_PASSIVE, mr_chicken, Lt_chicken, 0, 0, chicken
KIND LY_PASSIVE, mr_cat, Lt_cat, 0, Lb_collar, cat
KIND LY_PASSIVE, mr_wolf, Lt_wolf, Le_wolf, Lb_collar, wolf
KIND LY_PASSIVE, mr_rabbit, Lt_rabbit, Le_rabbit, 0, rabbit
KIND LY_PASSIVE, mr_horse, Lt_horse, 0, 0, horse
KIND LY_OWN, mr_donkey, Lt_equine, 0, 0, donkey, mule
KIND LY_OWN, mr_undeadhorse, Lt_equine, 0, 0, skeleton_horse, zombie_horse
KIND LY_OWN, mr_llama, 0, 0, 0, llama, trader_llama
KIND LY_OWN, mr_camel, Lt_camel, 0, 0, camel, camel_husk
KIND LY_OWN, mr_mooshroom, 0, 0, 0, mooshroom
KIND LY_OWN, mr_fox, Lt_fox, 0, 0, fox
KIND LY_OWN, mr_panda, Lt_panda, 0, 0, panda
KIND LY_OWN, mr_bear, Lt_bear, 0, 0, polar_bear
KIND LY_PASSIVE, mr_bat, 0, 0, 0, bat
KIND LY_OWN, mr_snowgolem, 0, 0, 0, snow_golem
KIND LY_OWN, mr_turtle, 0, 0, 0, turtle
KIND LY_OWN, mr_goat, Lt_goat, Le_goat, 0, goat
KIND LY_OWN, mr_axolotl, Lt_axolotl, 0, 0, axolotl
KIND LY_OWN, mr_parrot, Lt_parrot, 0, 0, parrot
KIND LY_OWN, mr_nautilus, 0, 0, 0, nautilus
KIND LY_OWN, mr_znautilus, 0, 0, 0, zombie_nautilus
KIND LY_OWN, mr_frog, Lt_frog, Le_frog, 0, frog
KIND LY_OWN, mr_armadillo, Lt_armadillo, Le_armadillo, 0, armadillo
KIND LY_OWN, mr_bee, Lt_bee, 0, 0, bee
KIND LY_OWN, mr_allay, Lt_allay, 0, 0, allay
KIND LY_PASSIVE, mr_none, Lt_squid, Le_squid, Lb_squid, squid
KIND LY_OWN, mr_glowsquid, Lt_glowsquid, Le_squid, Lb_squid, glow_squid
KIND LY_PASSIVE, mr_salmon, 0, 0, Lb_salmon, salmon
KIND LY_OWN, mr_puffer, 0, 0, Lb_puffer, pufferfish
KIND LY_OWN, mr_tropical, 0, 0, 0, tropical_fish
KIND LY_OWN, mr_none, 0, 0, 0, cod, tadpole, dolphin, ocelot, strider, sniffer, endermite, giant
KIND LY_OWN, mr_happyghast, 0, 0, 0, happy_ghast
KIND LY_PASSIVE, mr_villager, 0, 0, 0, villager
KIND LY_OWN, mr_trader, 0, 0, 0, wandering_trader
KIND LY_PASSIVE, mr_none, Lt_irongolem, Le_irongolem, 0, iron_golem
KIND LY_HOSTILE, mr_cube, Lt_slime, 0, Lb_cube, slime
KIND LY_HOSTILE, mr_cube, Lt_magma, 0, Lb_cube, magma_cube
KIND LY_OWN, mr_sulfur, Lt_sulfur, 0, Lb_sulfur, sulfur_cube
KIND LY_HOSTILE, mr_phantom, 0, 0, 0, phantom
KIND LY_HOSTILE, mr_creeper, Lt_creeper, 0, Lb_creeper, creeper
KIND LY_HOSTILE, mr_enderman, 0, 0, 0, enderman
KIND LY_HOSTILE, mr_blaze, 0, 0, 0, blaze
KIND LY_OWN, mr_vex, 0, 0, 0, vex
KIND LY_HOSTILE, mr_ghast, 0, 0, 0, ghast
KIND LY_HOSTILE, mr_zombie, 0, 0, 0, zombie, husk, frostbite
KIND LY_HOSTILE, mr_drowned, 0, 0, 0, drowned
KIND LY_HOSTILE, mr_skeleton, 0, 0, 0, skeleton
KIND LY_HOSTILE, mr_bogged, 0, 0, 0, bogged
KIND LY_HOSTILE, mr_none, 0, 0, 0, stray, parched, wither_skeleton, spider, cave_spider, zombified_piglin, silverfish
KIND LY_HOSTILE, mr_zvillager, 0, 0, 0, zombie_villager
KIND LY_HOSTILE, mr_hoglin, Lt_hoglin, Le_hoglin, Lb_zombifies, hoglin
KIND LY_OWN, mr_none, Lt_zoglin, Le_zoglin, 0, zoglin
KIND LY_HOSTILE, mr_piglin, 0, 0, Lb_zombifies, piglin
KIND LY_OWN, mr_brute, Lt_brute, 0, Lb_brute, piglin_brute
KIND LY_HOSTILE, mr_witch, 0, 0, 0, witch
KIND LY_HOSTILE, mr_pillager, 0, 0, 0, pillager
KIND LY_HOSTILE, mr_vindicator, 0, 0, 0, vindicator
KIND LY_OWN, mr_caster, Lt_evoker, 0, 0, evoker
KIND LY_OWN, mr_caster, Lt_illusioner, 0, 0, illusioner
KIND LY_HOSTILE, mr_guardian, 0, 0, 0, guardian, elder_guardian
KIND LY_OWN, mr_wither, Lt_wither, 0, Lb_wither, wither
KIND LY_OWN, mr_dragon, Lt_dragon, 0, Lb_dragon, ender_dragon
KIND LY_OWN, mr_coppergolem, Lt_coppergolem, 0, 0, copper_golem
KIND LY_OWN, mr_shulker, Lt_shulker, 0, Lb_shulker, shulker
KIND LY_OWN, mr_creaking, Lt_creaking, Le_creaking, 0, creaking
KIND LY_OWN, mr_warden, Lt_warden, Le_warden, 0, warden
KIND LY_OWN, mr_none, Lt_breeze, 0, 0, breeze
KIND LY_OWN, mr_none, Lt_ravager, Le_ravager, 0, ravager
KIND LY_OBJECT, mr_stand, Lt_stand, Le_stand, Lb_stand, armor_stand
KIND LY_OBJECT, mr_boat, Lt_boat, 0, Lb_hurts, oak_boat, spruce_boat, birch_boat, jungle_boat, acacia_boat, cherry_boat, dark_oak_boat, pale_oak_boat, mangrove_boat, poplar_boat, bamboo_raft
KIND LY_OBJECT, mr_boat, Lt_boat, 0, Lb_hurts, oak_chest_boat, spruce_chest_boat, birch_chest_boat, jungle_chest_boat, acacia_chest_boat, cherry_chest_boat, dark_oak_chest_boat, pale_oak_chest_boat, mangrove_chest_boat, poplar_chest_boat, bamboo_chest_raft
KIND LY_OBJECT, mr_cart, Lt_hurts, 0, Lb_hurts, minecart, chest_minecart, hopper_minecart, command_block_minecart, spawner_minecart
KIND LY_OBJECT, mr_furnacecart, Lt_hurts, 0, Lb_hurts, furnace_minecart
KIND LY_OBJECT, mr_cart, Lt_tntcart, Le_tntcart, Lb_hurts, tnt_minecart
KIND LY_OBJECT, mr_cushion, 0, 0, 0, cushion
KIND LY_OBJECT, mr_display, Lt_display, 0, Lb_display, text_display, block_display, item_display
KIND LY_OBJECT, mr_crystal, 0, 0, Lb_crystal, end_crystal
KIND LY_OBJECT, mr_cloud, Lt_cloud, 0, Lb_cloud, area_effect_cloud
KIND LY_OBJECT, mr_none, Lt_fangs, Le_fangs, Lb_fangs, evoker_fangs
KIND LY_OBJECT, mr_tnt, Lt_tnt, 0, Lb_tnt, tnt
KIND LY_OBJECT, mr_interaction, 0, 0, Lb_interaction, interaction
KIND LY_OBJECT, mr_none, 0, 0, Lb_falling, falling_block
KIND LY_OBJECT, mr_number, 0, 0, 0, experience_orb
KIND LY_OBJECT, mr_arrow, Lt_arrow, 0, 0, arrow
KIND LY_OBJECT, mr_spectral, Lt_arrow, 0, 0, spectral_arrow, trident
KIND LY_OBJECT, mr_skull, 0, 0, 0, wither_skull
KIND LY_OBJECT, mr_hook, Lt_hook, Le_hook, Lb_hook, fishing_bobber
KIND LY_OBJECT, mr_rocket, Lt_rocket, 0, 0, firework_rocket
    .quad -1
.zerofill __DATA,__bss,rm_kinds,256*8,3         ; by type id: MB* or 0
.zerofill __DATA,__bss,rm_jukebox,4,2           ; its block
.zerofill __DATA,__bss,rm_lit,4,2               ; a burning furnace
.zerofill __DATA,__bss,rm_effect,4,2            ; the particle of effects
.text
.p2align 2

; Lkind(EN*) -> x0 MB* or 0. Leaf, keeps x1-x8
Lkind:
    ldr w9, [x0, #EN_TYPE]
    mov x0, #0
    cmp w9, #256
    b.hs 1f
    ADR x10, rm_kinds
    ldr x0, [x10, w9, uxtw #3]
1:  ret

; Lkinds: rm_kinds from the names. Once
Lkinds:
    ENTER
    ADR x19, kinds
    ADR x21, rm_kinds
1:  ldr x9, [x19]
    cmn x9, #1
    b.eq 9f
    mov x20, x19
    add x19, x19, #MB_NAMES
2:  ldr x0, [x19], #8
    cbz x0, 1b
    bl _ent_find
    cmp w0, #256
    b.hs 2b
    str x20, [x21, w0, uxtw #3]
    b 2b
9:  CSTR x0, "minecraft:furnace[lit=true]"
    bl _st_find
    ADR x9, rm_lit
    str w0, [x9]
    CSTR x0, "minecraft:jukebox"
    bl _st_find
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ADR x10, rm_jukebox
    str w9, [x10]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:entity_effect"
    bl _reg_find
    ADR x9, rm_effect
    str w0, [x9]
    LEAVE

; Lborn(EN*, w1 data of the spawn): the NM of a kind that has rows here, and its defaults
Lborn:
    ENTER
    mov x19, x0
    mov w20, w1
    bl Lkind
    cbz x0, 9f
    mov x22, x0
    mov x0, x19
    mov w1, #1
    bl Lnm
    mov x21, x0
    ldr x9, [x22, #MB_BORN]
    cbz x9, 9f
    mov w0, w20
    blr x9
9:  LEAVE

; Lvalue(EN*, w1 index, w2 serializer, x3 fields): the rows of its kind
Lvalue:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w22, w2
    mov x23, x3
    bl Lkind
    cbz x0, 9f
    mov x24, x0
    mov x0, x19
    mov w1, #1
    bl Lnm
    mov x21, x0
    ldr w25, [x23]
    ; what all living things have
    ldr w9, [x24, #MB_LAYOUT]
    cmp w9, #LY_OBJECT
    b.eq 4f
    cmp w20, #15
    ccmp w22, #0, #0, eq
    b.ne 2f
    ubfx w10, w25, #1, #1           ; left-handed
    cbnz w9, 1f
    ldr w11, [x19, #WFL]
    bfi w11, w10, #WF_LEFTY, #1
    str w11, [x19, #WFL]
    b 4f
1:  ldr w11, [x19, #WP_BITS]        ; and WH_BITS
    bfi w12, w10, #5, #1
    cmp w9, #LY_PASSIVE
    b.ne 11f
    bfi w11, w10, #5, #1
    b 12f
11: bfi w11, w10, #2, #1
12: str w11, [x19, #WP_BITS]
    b 4f
2:  cmp w20, #8
    ccmp w22, #0, #0, eq
    b.ne 21f
    str w25, [x21, #NM_USES]
21: cbnz w9, 4f
    cmp w20, #8
    ccmp w22, #0, #0, eq
    b.ne 3f
    bl Luse
    b 4f
3:  cmp w20, #7                     ; Entity.isFullyFrozen shakes it
    ccmp w22, #1, #0, eq
    b.ne 4f
    ldr x9, [x24, #MB_ROWS]         ; a brute shakes for another reason
    ADR x10, mr_brute
    cmp x9, x10
    b.eq 4f
    cmp w25, #140
    cset w10, ge
    ldr w11, [x19, #WFL]
    bfi w11, w10, #WF_SHAKING, #1
    str w11, [x19, #WFL]
4:  ldr x26, [x24, #MB_ROWS]
5:  ldrb w9, [x26, #MR_INDEX]
    cmp w9, #255
    b.eq 9f
    ldrb w10, [x26, #MR_SER]
    cmp w9, w20
    ccmp w10, w22, #0, eq
    b.ne 6f
    bl Lrow
6:  add x26, x26, #MR_SIZE
    b 5b
9:  LEAVE
; one row x26 with value w25 of x19, x21
Lrow:
    PUSH
    ldrb w9, [x26, #MR_OP]
    ldrb w10, [x26, #MR_ARG]
    ldrh w11, [x26, #MR_OFF]
    ldrh w12, [x26, #MR_SHIFT]
    ldp w13, w14, [x26, #MR_LO]
    tst w9, #OP_NM
    csel x15, x19, x21, eq
    add x15, x15, x11
    and w9, w9, #OP_NM - 1
    cmp w9, #OP_MASK
    b.eq 2f
    b.lo 1f
    cmp w9, #OP_POS
    b.eq 4f
    b.lo 3f
    cmp w9, #OP_CALL
    b.eq 5f
    ldr x0, [x26, #MR_LO]
    mov x1, x15
    mov w2, w10
    mov w3, w25
    bl Lname_row
    POP
1:  cmp w25, w13                    ; OP_WORD
    csel w9, w25, w13, gt
    cmp w9, w14
    csel w9, w9, w14, lt
    str w9, [x15]
    POP
2:  lsr w9, w25, w12
    and w9, w9, w13
    cmp w9, w14
    csel w9, w9, w14, lo
    cbnz w10, 21f
    str w9, [x15]
    POP
21: strb w9, [x15]
    POP
3:  lsr w9, w25, w12
    and w9, w9, #1
    eor w9, w9, w13
    b 41f
4:  cmp w25, #0
    cset w9, gt
41: mov w12, #1
    lsl w12, w12, w10
    lsl w9, w9, w10
    ldr w11, [x15]
    bic w11, w11, w12
    orr w11, w11, w9
    str w11, [x15]
    POP
5:  ldr x9, [x26, #MR_LO]
    mov w0, w25
    mov x1, x23
    mov w2, w20
    blr x9
    POP
; Lname_row(x0 LIST, x1 where, w2 1 = a byte, w3 id in the server's registry). An id it does not have changes nothing,
; a name without a row is the first one
Lname_row:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    bl _net_reg
    cbz x0, 9f
    mov w1, w22
    mov x2, sp
    bl _net_reg_entry
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl Llist
    bic w0, w0, w0, asr #31
    cbnz w21, 1f
    str w0, [x20]
    LEAVE
1:  strb w0, [x20]
9:  LEAVE
; Llist(x0 LIST, x1 name) -> w0 its number there, or -1
Llist:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x20, #10
    cmp w0, #0
    csel x20, x9, x20, eq
    mov w21, #-1
1:  mov x0, x19                     ; past the registry, then past each name
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    ldrb w9, [x19]
    cbz w9, 8f
    add w21, w21, #1
    mov x0, x19
    mov x1, x20
    bl _strcmp
    cbnz w0, 1b
    mov w0, w21
    LEAVE
8:  mov w0, #-1
    LEAVE
; Lbuiltin(x0 LIST, w1 id) -> w0 its number, or -1
Lbuiltin:
    ENTER
    mov x19, x0
    bl _reg_name
    mov x1, x0
    mov w0, #-1
    cbz x1, 9f
    mov x0, x19
    bl Llist
9:  LEAVE

; LivingEntity.DATA_LIVING_ENTITY_FLAGS w25: 1 uses an item, 2 the one in the off hand, 4 a player's Riptide spin
Luse:
    ldr w9, [x19, #WFL]
    tst w9, #1<<WF_USING
    and w10, w25, #1
    ccmp w10, #0, #4, ne            ; goes on
    b.ne 1f
    str wzr, [x19, #WUSE]
1:  bfi w9, w25, #WF_USING, #2      ; and WF_USEOFF
    ldr w10, [x21, #NM_AVATAR]
    cbz w10, 2f
    lsr w10, w25, #2                ; 4: Riptide spins it. entmodel.s DF_SPIN
    bfi w9, w10, #28, #1
2:  str w9, [x19, #WFL]
    ret

; Lkind_tick(NM*): once a tick for what has a kind
Lkind_tick:
    ENTER
    mov x21, x0
    ldr x19, [x21, #NM_EN]
    mov x0, x19
    bl Lkind
    cbz x0, 9f
    mov x24, x0
    ldr w20, [x24, #MB_LAYOUT]
    cmp w20, #LY_OBJECT
    b.eq 5f
    ldr w9, [x21, #NM_AVATAR]       ; Lposes does it for them
    cbnz w9, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ADR x0, _lvl_main
    bl _ent_fluid_at
    cmp w0, #1
    cset w9, eq
    ldr w10, [x19, #EN_FLAGS]
    bfi w10, w9, #4, #1             ; EF2_INWATER
    str w10, [x19, #EN_FLAGS]
1:  cbnz w20, 5f
    ldr w9, [x19, #WFL]
    tbz w9, #WF_USING, 2f
    ldr w10, [x19, #WUSE]
    add w10, w10, #1
    str w10, [x19, #WUSE]
2:  ldr w10, [x19, #EN_ID]          ; who rides, who is ridden
    mov w11, #0
    mov w12, #0
    ADR x13, _ride_list
3:  ldr x13, [x13]
    cbz x13, 4f
    ldp w14, w15, [x13, #RD_WHO]
    cmp w14, w10
    csinc w11, w11, wzr, ne
    cmp w15, w10
    csinc w12, w12, wzr, ne
    b 3b
4:  bfi w9, w11, #WF_RIDING, #1
    bfi w9, w12, #WF_RIDDEN, #1
    str w9, [x19, #WFL]
5:  ldr x9, [x24, #MB_TICK]
    cbz x9, 9f
    blr x9
9:  LEAVE

; Lkind_event(EN*, w1 event, or 256 + pose)
Lkind_event:
    ENTER
    mov x19, x0
    mov w20, w1
    bl Lkind
    cbz x0, 9f
    ldr x22, [x0, #MB_EVENT]
    cbz x22, 9f
    mov x0, x19
    mov w1, #1
    bl Lnm
    mov x21, x0
    mov w0, w20
    blr x22
9:  LEAVE
; Lkinetic(w0 entity id): entity event 2, somebody's charged spear hit something: heard and felt, once in ten ticks.
; remote_kinetic_hit, kinetic_hit_feedback
Lkinetic:
    ENTER
    mov w20, w0
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w9, w20
    b.ne 2f
    ADR x19, _sv_vit
    mov x0, x19
    bl _vit_using
    cbz w0, 9f
    LDX 9, rm_pl
    ldr w10, [x9, #PL_SLOT]
    ldr w11, [x19, #VT_USEHAND]
    mov w12, #40
    cmp w11, #0
    csel w10, w10, w12, eq
    ADR x21, _sv_inv
    add x21, x21, x10, lsl #5
    ADR x23, rm + M_FELT
    bl Lfelt
    cbz w0, 9f
    ADR x0, _sv_hand
    bl _hand_speared
    ldr w1, [x21, #SK_ITEM]
    mov w0, #1
    bl Lspear_own
    LEAVE
2:  mov w0, w20
    bl _play_ent
    cbz x0, 9f
    mov x19, x0
    mov w1, #0
    bl Lnm
    cbz x0, 9f
    ldr w9, [x0, #NM_USES]
    tbz w9, #0, 9f
    add x23, x0, #NM_FELT
    add x21, x19, #EN_EQUIP
    ubfx w9, w9, #1, #1
    add x21, x21, x9, lsl #5
    bl Lfelt
    cbz w0, 9f
    ldr w1, [x21, #SK_ITEM]
    mov w0, #1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Lspear_sound
9:  LEAVE
; Lfelt(x21 SK*, x23 i64*) -> w0 1: it is a spear, and more than ten ticks have passed
Lfelt:
    PUSH
    mov x0, x21
    bl _spear_of
    cbz x0, 1f
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, #1
    ldr x10, [x23]
    mov w0, #1
    cbz x10, 2f
    sub x10, x9, x10
    cmp x10, #10                    ; the clock can have been set back
    cset w0, hi
    cbz w0, 1f
2:  str x9, [x23]
1:  POP

Lon_entevent: ; i id, c event. partwire.s wants it as well
    PUSH
    ldrb w9, [x1, #8]
    cmp w9, #2
    b.ne 3f
    str x1, [sp, #-16]!
    ldr w0, [x1]
    bl Lkinetic
    ldr x1, [sp], #16
3:  ldrb w9, [x1, #8]
    cmp w9, #9                      ; the server says that what we use is used up: only a bundle waits for that here
    b.ne 31f
    ldr w9, [x1]
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    cmp w9, w10
    b.ne 31f
    str x1, [sp, #-16]!
    LDM w0, M_USEITEM
    bl _bdl_is
    cbz w0, 30f
    ADR x0, _sv_vit
    bl _vit_use_stop
30: ldr x1, [sp], #16
31:
    ldr w9, [x1]                    ; 24 to 28 for the player itself: its operator level (LocalPlayer.setPermissions)
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    ldr w11, [x1, #8]
    sub w11, w11, #24
    cmp w9, w10
    ccmp w11, #4, #2, eq
    b.hi 2f
    STM w11, M_PERM
2:
    stp x1, xzr, [sp, #-16]!
    ldr w10, [x1, #8]               ; 35, a totem of undying: totem.rs remote_totem
    cmp w10, #35
    b.ne 4f
    ldr w0, [x1]
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    cmp w0, w10
    mov x0, #0
    b.ne 3f
    bl _ov_totem
    b 4f
3:  ldr x0, [sp]
    ldr w0, [x0]
    bl _play_ent
    cbz x0, 4f
    bl _ov_totem_of
4:  ldr x1, [sp]
    bl _pw_on_event
    ldr x1, [sp]
    ldr w0, [x1]
    bl _play_ent
    ldp x9, xzr, [sp], #16
    cbz x0, 1f
    ldr w1, [x9, #8]
    and w1, w1, #255
    bl Lkind_event
1:  POP
Lon_camera: ; v id: whose eyes a spectator looks through. One that is not here changes nothing
    PUSH
    ldr w0, [x1]
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w0, w9
    mov x0, #0
    b.eq 1f
    ldr w0, [x1]
    bl _play_ent
    cbz x0, 2f
1:  bl _gm_set_camera
2:  POP
; what gamemode.s wants from the server: (w0 what, x1 value)
Lgm_ask:
    mov w9, w0
    mov x0, x1
    cbnz w9, 1f
    b _play_change_mode             ; 0 mode x1
1:  cmp w9, #1
    b.ne 2f
    b _play_spectate_to             ; 1 to the player with the uuid at x1
2:
    ldr w0, [x1, #EN_ID]            ; 2 through the eyes of EN* x1
    b _play_spectate
Lgm_perm: ; -> w0 1 when the server lets the player change modes (level 2, PERMISSIONS gamemaster)
    LDM w0, M_PERM
    cmp w0, #2
    cset w0, hs
    ret
Lon_animate: ; v id, b action. mod.rs remote_animate: 0 wakes the player itself; 1 and 2, sparks of a critical hit, are not shown yet
    ldr w9, [x1]
    ldr w10, [x1, #8]
    ADR x11, _play_me
    ldr w11, [x11, #PM_ID]
    cmp w9, w11
    ccmp w10, #0, #0, eq
    b.ne 1f
    mov w0, #0
    LDX 4, rm_pl
    b _bg_rbed
1:  ret
Lon_hurt: ; v id, f yaw: VehicleEntity.animateHurt
    PUSH
    ldr w0, [x1]
    bl _play_ent
    cbz x0, 1f
    mov x11, x0
    bl Lkind
    cbz x0, 1f
    ldr x9, [x0, #MB_BORN]
    ADR x10, Lb_hurts
    cmp x9, x10
    b.ne 1f
    ldr w9, [x11, #WD1]
    neg w9, w9
    mov w10, #10
    str w9, [x11, #WD1]
    str w10, [x11, #WD0]
    ldr s0, [x11, #WD4]
    fmov s1, #11.0
    fmul s0, s0, s1
    str s0, [x11, #WD4]
1:  POP
; Lis_item(const SK*, x1 cstr) -> w0 1 when it is that item
Lis_item:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 8f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    cbz x0, 8f
    ldr x1, [sp, #16]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
Lon_book: ; v hand: handleOpenBook. The server lets the player read the book in it
    ENTER
    ldr w9, [x1]
    ADR x19, _sv_inv
    ldr w10, [x19, #IV_SELECTED]
    cmp w9, #1
    mov w9, #40
    csel w9, w9, w10, eq
    add x19, x19, x9, lsl #5
    mov x0, x19
    CSTR x1, "minecraft:written_book"
    bl Lis_item
    cbz w0, 9f
    mov x0, x19
    bl _ui_book_read
9:  LEAVE
; _rm_book(w0 slot, const cstr *pages, w2 how many, const cstr title or 0): screens.s, a book was written or signed
FN _rm_book
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 1f
    b _play_edit_book
1:  ret
Lon_sign: ; P where, v 1 = the front: handleOpenSignEditor
    PUSH
    ldr w9, [x1, #24]
    cmp w9, #0
    cset w4, eq
    ldr w2, [x1, #8]
    ldr w3, [x1, #16]
    ldr w1, [x1]
    ADR x0, _lvl_main
    bl _ui_sign
    POP
; _rm_sign(const i32 pos[3], const cstr lines[4], w2 front): screens.s has closed the editor of a sign. The server gets its text
FN _rm_sign
    LDW 9, _rm_active
    cmp w9, #3
    b.ne 1f
    b _play_sign
1:  ret
; handleGameRuleValues: how many, ptr, len; an element is I name, S value
Lon_rules:
    ENTER 16
    LDX 21, _rm_rules_fn
    cbz x21, 9f
    mov x19, x1
    ldr w20, [x19]
    ldr x9, [x19, #2*8]
    add x0, x9, x20, lsl #5         ; the pairs, then the texts with a 0 after each
    add x0, x0, #16
    bl _rt_alloc
    mov x22, x0
    add x9, x22, x20, lsl #4
    stp x22, x9, [sp]
    CSTR x0, "IS"
    ldp x1, x2, [x19, #8]
    mov w3, w20
    ADR x4, Lrule
    mov x5, sp
    mov x6, #0
    bl _play_each
    cbnz w0, 8f
    mov x0, x22
    mov w1, w20
    blr x21
8:  mov x0, x22
    bl _rt_free
9:  LEAVE
; Lrule({next pair, next text}, fields, index): fn of _play_each
Lrule:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #2
1:  ldp x9, x10, [x19]
    str x10, [x9], #8
    mov x0, x10
    ldp x1, x2, [x20], #16
    add x11, x10, x2
    strb wzr, [x11], #1
    stp x9, x11, [x19]
    bl _memcpy
    subs w21, w21, #1
    b.ne 1b
    LEAVE
; handleMapItemData: v number, c scale, B locked, decorations or none: how many, ptr, len; the changed rectangle: width or 0,
; height, x, z, colours, len. Colours that are missing leave the pixels as they are
Lon_map:
    ENTER 48                        ; MP of _maps_remote; the decorations so far: DC*, how many
    mov x19, x1
    mov x20, #0
    mov w21, #-1                    ; no list: they stay as they are
    ldr w9, [x19, #3*8]
    cbz w9, 1f
    mov w21, #0
    ldr w9, [x19, #4*8]
    cbz w9, 1f
    ubfiz x0, x9, #5, #32           ; DC_SIZE
    bl _rt_alloc
    mov x20, x0
    stp x0, xzr, [sp, #24]
    CSTR x0, "vccc?N"
    ldp x1, x2, [x19, #5*8]
    ldr w3, [x19, #4*8]
    ADR x4, Lmapdeco
    add x5, sp, #24
    mov x6, #0
    bl _play_each
    ldr w21, [sp, #32]
1:  mov x5, #0
    mov w23, #0
    mov w26, #0
    ldr w22, [x19, #7*8]
    cbz w22, 2f
    ldr w23, [x19, #8*8]
    ldp x25, x26, [x19, #11*8]
    udiv w9, w26, w22               ; whole rows
    cmp w9, w23
    csel w27, w9, w23, lo
    ldr w9, [x19, #9*8]
    ldr w10, [x19, #10*8]
    stp w9, w10, [sp]
    stp w22, w27, [sp, #8]
    str x25, [sp, #16]
    mov x5, sp
2:  ldr w0, [x19]
    ldr w1, [x19, #1*8]
    ldr w2, [x19, #2*8]
    mov x3, x20
    mov w4, w21
    bl _maps_remote
    cbz w22, 3f
    cmp w27, w23
    b.hs 3f
    mul w9, w27, w22                ; and the beginning of one more
    subs w10, w26, w9
    b.eq 3f
    ldr w11, [sp, #4]
    add w11, w11, w27
    str w11, [sp, #4]
    mov w12, #1
    stp w10, w12, [sp, #8]
    add x25, x25, w9, uxtw
    str x25, [sp, #16]
    ldr w0, [x19]
    ldr w1, [x19, #1*8]
    ldr w2, [x19, #2*8]
    mov x3, #0
    mov w4, #-1
    mov x5, sp
    bl _maps_remote
3:  cbz x20, 4f
    mov x0, x20
    bl _rt_free
4:  LEAVE
; Lmapdeco(ctx, fields, index): v type, c x, c z, c turn, ? name. fn of _play_each
Lmapdeco:
    ENTER 2*NV_SIZE
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:map_decoration_type"
    ldr w1, [x20]
    bl _reg_name                    ; maps.s counts them in the same order
    cbz x0, 9f
    ldp x9, x10, [x19]
    add x21, x9, x10, lsl #5
    add x10, x10, #1
    str x10, [x19, #8]
    ldr w9, [x20]
    ldr w10, [x20, #1*8]
    ldr w11, [x20, #2*8]
    ldr w12, [x20, #3*8]
    and w12, w12, #15
    str wzr, [x21, #DC_KIND]
    strb w9, [x21, #DC_TYPE]
    strb w10, [x21, #DC_X]
    strb w11, [x21, #DC_Z]
    strb w12, [x21, #DC_ROT]
    str xzr, [x21, #DC_NAME]
    ldr w9, [x20, #4*8]
    cbz w9, 9f
    ldp x22, x23, [x20, #5*8]
    cmp x23, #2
    b.lo 9f
    ; _maps_mkname wants an NV: the name as the one entry of a compound
    add x0, x23, #10
    bl _rt_alloc
    mov x24, x0
    mov w9, #10                     ; TAG_Compound without a name
    str w9, [x24]
    ldrb w9, [x22]
    strb w9, [x24, #3]
    mov w9, #0x0400
    strh w9, [x24, #4]
    MOV32 w9, 0x656d616e            ; "name"
    str w9, [x24, #6]
    add x0, x24, #10
    add x1, x22, #1
    sub x2, x23, #1
    bl _memcpy
    add x9, x24, x23
    strb wzr, [x9, #9]
    mov x0, sp
    mov x1, x24
    add x2, x23, #10
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "name"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    bl _maps_mkname
    str x0, [x21, #DC_NAME]
8:  mov x0, x24
    bl _rt_free
9:  LEAVE
Lon_leash: ; i whose lead, i who holds it, 0 nobody: handleEntityLinkPacket. entmodel.s draws it
    PUSH
    str x1, [sp, #-16]!
    ldr w0, [x1]
    bl _play_ent
    ldr x1, [sp], #16
    cbz x0, 2f
    ldr w1, [x1, #8]
    cbz w1, 1f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w1, w9
    csinv w1, w1, wzr, ne           ; -1: the player itself
1:  bl _entm_leash
2:  POP
Lon_equipment: ; v id, e: the saddle, and what is on a copper golem's antenna; play.s keeps the rest
    ENTER RB_SIZE + SK_SIZE
    mov x19, x1
    ldr w0, [x19]
    bl _play_ent
    cbz x0, 9f
    mov x20, x0
    bl Lkind
    cbz x0, 9f
    mov x23, x0
    ldp x1, x2, [x19, #8]
    mov x0, sp
    bl _nb_init
1:  mov x0, sp
    bl _nb_u8
    mov w21, w0
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_slot
    ldp w9, w22, [sp, #RB_SIZE]     ; SK_ITEM, SK_COUNT
    cmp w22, #0
    cset w22, gt
    and w9, w21, #127
    ldr x10, [x23, #MB_TICK]
    ADR x11, Lt_coppergolem
    cmp w9, #7
    ccmp x10, x11, #0, eq
    b.ne 3f
    add x0, sp, #RB_SIZE
    bl _entm_stack_state
    str w0, [x20, #WD7]
3:  ldr x0, [sp, #RB_SIZE + SK_COMP]
    bl _item_comp_release
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 9f
    and w9, w21, #127
    cmp w9, #7
    b.ne 2f
    ldr w9, [x23, #MB_LAYOUT]
    cbz w9, 4f
    cmp w9, #LY_PASSIVE
    b.ne 41f
    ldr w9, [x20, #EN_DATA0+8]      ; PB_*: entmodel.s draws a pig's from there
    bfi w9, w22, #12, #1            ; PB_SADDLE
    str w9, [x20, #EN_DATA0+8]
41: mov x0, x20                     ; hostile.s has no word for it, but a horse a record
    ldp w1, w2, [sp, #RB_SIZE]
    bl _ride_saddle
    b 2f
4:  ldr w9, [x20, #WFL]
    bfi w9, w22, #WF_SADDLE, #1
    str w9, [x20, #WFL]
2:  tbnz w21, #7, 1b
9:  LEAVE

; ---- handlers. x19 EN*, x21 NM*; they keep x19 and up

; w12 = what an animation that starts now has in its word
.macro NOW
    ldr w12, [x19, #EN_AGE]
    add w12, w12, #1
    cmp w12, #0
    csinc w12, w12, wzr, ne
.endm
.macro START off
    str w12, [x19, #\off]
.endm
.macro RUNS off                 ; start_if_stopped
    ldr w10, [x19, #\off]
    cmp w10, #0
    csel w10, w12, w10, eq
    str w10, [x19, #\off]
.endm
.macro HALT off
    str wzr, [x19, #\off]
.endm
.macro WHEN off, r              ; animate_when(\r)
    ldr w10, [x19, #\off]
    cmp w10, #0
    csel w10, w12, w10, eq
    cmp \r, #0
    csel w10, w10, wzr, ne
    str w10, [x19, #\off]
.endm
.macro DOWN base, off           ; one less while above 0
    ldr w9, [\base, #\off]
    cmp w9, #0
    cset w10, gt
    sub w9, w9, w10
    str w9, [\base, #\off]
.endm
.macro FLAG bit, r              ; bit of the own flags = \r
    ldr w10, [x19, #WFL]
    bfi w10, \r, #\bit, #1
    str w10, [x19, #WFL]
.endm
.macro ALIVE to                 ; else to \to
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le \to
.endm
; Lstep(x9 f32 now and before, w10 on, s1 up, s2 down): goes there between 0 and 1
Lstep:
    ldr s0, [x9]
    str s0, [x9, #4]
    fadd s1, s0, s1
    fsub s2, s0, s2
    fmov s3, #1.0
    movi d4, #0
    fmin s1, s1, s3
    fmax s2, s2, s4
    cmp w10, #0
    fcsel s0, s1, s2, ne
    str s0, [x9]
    ret
; Lgrow(s0 factor for all, s1 for the height): its size
Lgrow:
    ldp s2, s3, [x21, #NM_SCALE]    ; and NM_TALL
    fcmp s0, s2
    fccmp s1, s3, #0, eq
    b.eq 1f
    stp s0, s1, [x21, #NM_SCALE]
    mov x0, x21
    b Lpose
1:  ret
; Lflap(x9 f32 flap, before, speed, before; w10 1 = sits on something): farm.rs chicken_flap
Lflap:
    ldp s0, s1, [x9]
    ldp s2, s3, [x9, #8]
    fmov s1, s0
    fmov s3, s2
    ldr w11, [x19, #EN_FLAGS]
    ubfx w11, w11, #1, #1           ; EF2_GROUND
    ldr s4, [x21, #NM_F]
    fmov s7, #1.0
    movi d16, #0
    FC s5, -0.3
    FC s6, 1.2
    orr w10, w10, w11
    cmp w10, #0
    fcsel s5, s5, s6, ne
    fadd s2, s2, s5
    fmax s2, s2, s16
    fmin s2, s2, s7
    cbnz w11, 1f
    fmax s4, s4, s7
1:  FC s5, 0.9
    fmul s4, s4, s5
    fadd s0, s0, s4
    fadd s0, s0, s4
    str s4, [x21, #NM_F]
    stp s0, s1, [x9]
    stp s2, s3, [x9, #8]
    ret
; Lrand(w1 bound) -> w0
Lrand:
    add x0, x19, #EN_RNG
    b _lr_bound

; players and mannequins
Lb_avatar:
    mov w9, #0x7f                   ; no skin layer until the data names it
    str w9, [x19, #WD0]
    ret
Lm_skin:
    mvn w9, w0
    and w9, w9, #0x7f
    strb w9, [x19, #EN_DATA0]       ; the arrows, stingers and parrots lie behind it
    ret
Lt_avatar:
    ENTER 176
    ldr w9, [x21, #NM_AVATAR]
    cmp w9, #1
    b.ne 1f
    add x0, x19, #EN_UUID
    bl _play_info
    cbz x0, 1f
    ldr w9, [x0, #PI_MODE]
    cmp w9, #3
    cset w9, eq
    FLAG WF_SPECTATOR, w9
1:  mov w22, #0                     ; a loaded crossbow
    mov w20, #0
2:  add x0, x19, #EN_EQUIP
    add x0, x0, x20, lsl #5
    LDM w1, M_CHARGED
    mov x2, sp
    bl _nb_comp_find
    cmp w0, #1
    b.ne 3f
    mov x0, sp
    bl _nb_list
    cmp w0, #0
    csinc w22, w22, wzr, eq
3:  add w20, w20, #1
    cmp w20, #2
    b.lo 2b
    FLAG WF_CHARGED, w22
    LEAVE

; animals
Lt_sheep:
    DOWN x19, WP_U+4
    ret
Le_sheep:
    cmp w0, #10
    b.ne 1f
    mov w9, #40
    str w9, [x19, #WP_U+4]
1:  ret
Lt_chicken:
    add x9, x19, #WP_U+4
    mov w10, #0
    b Lflap
Lb_collar:
    mov w9, #14                     ; red
    strb w9, [x19, #WP_COLOR]
    ret
Lt_cat:                             ; tame.rs cat_amounts
    PUSH
    ldr w11, [x21, #NM_FL]
    add x9, x19, #WP_U+8
    and w10, w11, #1
    FC s1, 0.15
    FC s2, 0.22
    bl Lstep
    add x9, x9, #8
    FC s1, 0.08
    FC s2, 0.13
    bl Lstep
    add x9, x9, #8
    ubfx w10, w11, #1, #1
    FC s1, 0.1
    FC s2, 0.13
    bl Lstep
    POP
Lt_wolf:
    PUSH
    ALIVE 5f
    ldr w9, [x19, #WP_U]            ; interest_tick
    cmp w9, #0
    fmov s1, #1.0
    movi d2, #0
    fcsel s1, s1, s2, ne
    ldr s0, [x19, #WP_U+20]
    str s0, [x19, #WP_U+24]
    fsub s1, s1, s0
    FC s2, 0.4
    fmadd s0, s1, s2, s0
    str s0, [x19, #WP_U+20]
    ldr w9, [x19, #EN_FLAGS]        ; shake_tick
    tbnz w9, #4, 1f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 2f
1:  mov w9, #1
    str w9, [x19, #WP_U+4]
    POP
2:  ldr w9, [x19, #WP_U+8]
    cbz w9, 3f
    ldr s0, [x19, #WP_U+12]
    str s0, [x19, #WP_U+16]
    FC s1, 0.05
    fadd s1, s0, s1
    str s1, [x19, #WP_U+12]
    fmov s1, #2.0
    fcmp s0, s1
    b.ge 5f
3:  POP
5:  str wzr, [x19, #WP_U+4]
    bl Lcalm
    POP
Lcalm:                              ; cancel_shake
    str wzr, [x19, #WP_U+8]
    str wzr, [x19, #WP_U+12]
    str wzr, [x19, #WP_U+16]
    ret
Le_wolf:
    cmp w0, #56
    b.eq Lcalm
    cmp w0, #8
    b.ne 1f
    PUSH
    bl Lcalm
    mov w9, #1
    str w9, [x19, #WP_U+8]
    POP
1:  ret
Lm_rabbit:                          ; 99, the killer, has no picture in Horizon, but one in entmodel.s
    cmp w0, #99
    b.eq 2f
    cmp w0, #5
    b.hi 1f
2:  strb w0, [x19, #WP_VAR]
1:  ret
Lt_rabbit:                          ; rabbit.rs base_tick, post_tick. The hop's clock and the age of the last tilt
    PUSH
    ldr w9, [x21, #NM_N+4]
    cmp w9, #0
    b.gt 1f
    mov w1, #40
    bl Lrand
    add w0, w0, #180
    str w0, [x21, #NM_N+4]
    ldr w9, [x19, #EN_AGE]
    str w9, [x19, #WP_U+36]
    b 3f
1:  ldr w10, [x19, #WP_U+28]
    cmp w10, #0
    b.le 2f
    str wzr, [x19, #WP_U+36]
    b 3f
2:  sub w9, w9, #1
    str w9, [x21, #NM_N+4]
3:  ldr w9, [x19, #WP_U+28]
    ldr w10, [x21, #NM_N]
    cmp w9, w10
    b.eq 4f
    add w9, w9, #1
    str w9, [x19, #WP_U+28]
    POP
4:  str wzr, [x19, #WP_U+28]
    str wzr, [x21, #NM_N]
    POP
Le_rabbit:
    cmp w0, #1
    b.ne 1f
    mov w9, #15
    str w9, [x21, #NM_N]
    str wzr, [x19, #WP_U+28]
1:  ret
Lm_horse:                           ; 16 eats, 32 stands; standing is no eating
    ubfx w9, w0, #5, #1
    ubfx w10, w0, #4, #1
    bic w10, w10, w9
    str w9, [x19, #WP_U+4]
    str w10, [x19, #WP_U+12]
    ret
; Ltail(x22 its counter): equine.rs tail_tick
Ltail:
    PUSH
    mov w1, #200
    bl Lrand
    ldr w9, [x22]
    cmp w0, #0
    csinc w9, w9, wzr, ne
    cbz w9, 1f
    add w9, w9, #1
    cmp w9, #8
    csel w9, w9, wzr, le
    str w9, [x22]
1:  POP
Lt_horse:
    ENTER
    add x22, x19, #WP_U+32
    bl Ltail
    mov x0, x19
    bl _ride_horse_tick
    LEAVE
Lt_equine:                          ; equine.rs animate
    ENTER
    add x22, x21, #NM_N
    bl Ltail
    ldr w9, [x22]
    cmp w9, #0
    cset w9, gt
    FLAG WF_A, w9
    ldr w9, [x21, #NM_FL]
    ldr s0, [x19, #WD4]
    ldr s1, [x19, #WD6]
    fmov s2, s0                     ; before
    fmov s3, s1
    fmov s4, #1.0
    movi d5, #0
    FC s6, 0.4
    FC s7, 0.05
    tbz w9, #1, 1f
    movi d0, #0
    movi d2, #0
    fsub s16, s4, s1
    fmadd s1, s16, s6, s1
    fadd s1, s1, s7
    fmin s1, s1, s4
    b 3f
1:  tbz w9, #0, 2f
    fsub s16, s4, s0
    fmadd s0, s16, s6, s0
    fadd s0, s0, s7
    fmin s0, s0, s4
    b 21f
2:  fmsub s0, s0, s6, s0
    fsub s0, s0, s7
    fmax s0, s0, s5
21: FC s16, 0.8
    fmul s16, s16, s1
    fmul s16, s16, s1
    fmul s16, s16, s1
    fsub s16, s16, s1
    FC s17, 0.6
    fmadd s1, s16, s17, s1
    fsub s1, s1, s7
    fmax s1, s1, s5
3:  add x9, x19, #WD4
    stp s0, s2, [x9]
    stp s1, s3, [x9, #8]
    LEAVE
Lm_dash:                            ; camel.rs set_dashing
    ldr w9, [x21, #NM_FL]
    bfi w9, w0, #0, #1
    str w9, [x21, #NM_FL]
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #WD6]
    cmp w9, #0
    ccmp w10, #0, #0, gt
    b.ne 1f
    mov w9, #55
    str w9, [x19, #WD6]
1:  ret
Lm_camelpose:
    ldr x9, [x1]
    str x9, [x21, #NM_TICK]
    ret
Lt_camel:                           ; camel.rs animation_states
    PUSH
    DOWN x19, WD6
    ldr w9, [x21, #NM_N]
    subs w9, w9, #1
    b.ge 1f
    mov w1, #40
    bl Lrand
    add w9, w0, #80
    NOW
    START WD4
1:  str w9, [x21, #NM_N]
    NOW
    ldr x13, [x21, #NM_TICK]
    cmp x13, #0
    cneg x14, x13, lt
    cset w15, lt                    ; it sits
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    sub x14, x9, x14                ; ticks since then
    mov w9, #40
    mov w10, #52
    cmp w15, #0
    csel w16, w9, w10, ne
    cmp x14, x16
    cset w16, lo                    ; on the way
    lsr x9, x14, #63
    cmp w9, w15
    b.eq 3f
    HALT WD3
    HALT WD5
    tst w15, w16
    b.eq 2f
    RUNS WD1
    HALT WD2
    POP
2:  HALT WD1
    RUNS WD2
    POP
3:  HALT WD1
    HALT WD2
    ldr w9, [x21, #NM_FL]
    and w9, w9, #1
    WHEN WD5, w9
    WHEN WD3, w16
    POP
Lm_mooshroom:
    cmp w0, #1
    cset w9, eq
    str w9, [x19, #WD0]
    ret
Lt_fox:                             ; fox.rs client_tick
    ldr w9, [x21, #NM_FL]
    ldr s0, [x21, #NM_F]
    fmov s1, #1.0
    movi d2, #0
    tst w9, #1
    fcsel s1, s1, s2, ne
    fsub s1, s1, s0
    FC s3, 0.4
    fmadd s0, s1, s3, s0
    str s0, [x21, #NM_F]
    FC s1, 0.34557519               ; 0.11 pi
    fmul s0, s0, s1
    str s0, [x19, #WD4]
    ldr s0, [x19, #WD5]
    str s0, [x19, #WD6]
    FC s1, 0.2
    fadd s0, s0, s1
    fmov s1, #5.0
    fmin s0, s0, s1
    ldr w9, [x19, #WFL]
    tst w9, #1<<WF_A
    fcsel s0, s0, s2, ne
    str s0, [x19, #WD5]
    ret
Lm_genes:                           ; finalize.rs panda_variant: brown and weak only from both parents
    ldp w9, w10, [x21, #NM_N]
    sub w11, w9, #4
    cmp w11, #1
    ccmp w9, w10, #4, ls
    csel w9, w9, wzr, eq
    ldr w12, [x21, #NM_N]
    cmp w11, #1
    csel w9, w9, w12, ls
    str w9, [x19, #WD0]
    ret
Lt_panda:                           ; panda.rs client_tick
    PUSH
    ldr w11, [x21, #NM_FL]
    ldr w9, [x19, #WD7]
    add w9, w9, #1
    tst w11, #1
    csel w9, w9, wzr, ne
    cmp w9, #32
    b.le 1f
    and w11, w11, #~1               ; it has rolled
    str w11, [x21, #NM_FL]
1:  str w9, [x19, #WD7]
    ldr w12, [x19, #WFL]
    tbz w12, #WF_SITTING, 2f
    str wzr, [x19, #EN_PITCH]
2:  ldr w9, [x19, #WD0]             ; a worried one in a storm
    ADR x10, _lvl_main
    ldr s0, [x10, #LVL_THUNDER]
    FC s1, 0.9
    fcmp s0, s1
    cset w10, gt
    cmp w9, #2
    csel w9, w10, wzr, eq
    bfi w12, w9, #WF_ANGRY, #1
    str w12, [x19, #WFL]
    ubfx w10, w12, #WF_SITTING, #1
    mov w13, #WD4
    mov w14, #0
3:  FC s1, 0.15
    FC s2, 0.19
    add x9, x21, #NM_F
    add x9, x9, x14, lsl #3
    bl Lstep
    ldr w15, [x19, #EN_FLAGS]
    tst w15, #EF2_BABY
    ccmp w14, #2, #0, ne            ; a small one rolls without its head
    fcsel s0, s4, s0, eq
    str s0, [x19, x13]
    add w13, w13, #4
    add w14, w14, #1
    ubfx w10, w11, #1, #1
    cmp w14, #2
    b.lo 3b
    and w10, w11, #1
    b.eq 3b
    POP
Lt_bear:                            ; polar_bear.rs client_tick
    ldr w9, [x21, #NM_FL]
    ldr s0, [x21, #NM_F]
    fmov s1, #1.0
    fmov s2, #-1.0
    tst w9, #1
    fcsel s2, s1, s2, ne
    fadd s0, s0, s2
    movi d2, #0
    fmov s3, #6.0
    fmax s0, s0, s2
    fmin s0, s0, s3
    str s0, [x21, #NM_F]
    ldr w9, [x19, #WD4]
    str w9, [x19, #WD5]
    fdiv s0, s0, s3
    str s0, [x19, #WD4]
    fadd s1, s1, s0
    fmov s0, #1.0
    b Lgrow
Lt_goat:                            ; goat.rs tick
    ldr w9, [x21, #NM_FL]
    ldr w10, [x21, #NM_N]
    mov w11, #1
    mov w12, #-2
    tst w9, #1
    csel w11, w11, w12, ne
    add w10, w10, w11
    bic w10, w10, w10, asr #31
    mov w11, #20
    cmp w10, w11
    csel w10, w10, w11, lt
    str w10, [x21, #NM_N]
    scvtf s0, w10
    FC s1, 0.026179939              ; 30 degrees / 20
    FC s2, 0.045814893              ; 52.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s1, s1, s2, eq
    fmul s0, s0, s1
    str s0, [x19, #WD4]
    ret
Le_goat:
    sub w9, w0, #58
    cmp w9, #1
    b.hi 1f
    eor w9, w9, #1
    str w9, [x21, #NM_FL]
1:  ret
; Lmoves -> w9 1: its legs or its look move (axolotl.rs tick_animation)
Lmoves:
    ldr s0, [x19, #EN_LIMBSPD]
    FC s1, 1.0e-5
    fcmp s0, s1
    cset w9, gt
    ldp s0, s1, [x19, #EN_YAW]
    ldp s2, s3, [x19, #EN_PYAW]
    fcmp s0, s2
    csinc w9, w9, wzr, eq
    fcmp s1, s3
    csinc w9, w9, wzr, eq
    ret
Lt_axolotl:
    PUSH
    bl Lmoves
    ldr w10, [x19, #EN_FLAGS]
    ubfx w11, w10, #4, #1           ; water
    ubfx w12, w10, #1, #1           ; ground
    ldr w13, [x21, #NM_FL]
    and w13, w13, #1                ; plays dead
    bic w14, w11, w13
    orr w15, w13, w11
    bic w15, w12, w15
    orr w14, w13, w14, lsl #1       ; the four of them
    orr w14, w14, w15, lsl #2
    orr w14, w14, w9, lsl #3
    add x15, x21, #NM_N
    add x16, x19, #WD1
    ADR x8, t_ease10
    mov w7, #4
1:  ldr w6, [x15]
    add w5, w6, #1
    sub w6, w6, #1
    bic w6, w6, w6, asr #31
    mov w4, #10
    cmp w5, w4
    csel w5, w5, w4, lt
    tst w14, #1
    csel w6, w5, w6, ne
    str w6, [x15], #4
    ldr s0, [x8, w6, uxtw #2]
    str s0, [x16], #4
    lsr w14, w14, #1
    subs w7, w7, #1
    b.ne 1b
    tbz w10, #7, 9f                 ; a small one has seven animations
    cmp w11, w12
    mov w14, #2                     ; in water on the ground, or neither
    csel w14, wzr, w14, lo          ; walks
    csinc w14, w14, wzr, ls         ; swims
    mov w15, #3
    mov w16, #5
    cmp w12, #0
    ccmp w11, #0, #4, ne
    csel w15, w16, w15, ne
    mov w16, #4
    cmp w11, w12
    csel w15, w16, w15, hi
    cmp w9, #0
    csel w14, w14, w15, ne
    mov w15, #6
    cmp w13, #0
    csel w14, w15, w14, ne
    NOW
    ldr w9, [x21, #NM_N+16]         ; the one that runs + 1
    add w14, w14, #1
    cmp w9, w14
    b.eq 9f
    str w14, [x21, #NM_N+16]
    sub w14, w14, #1
    str w14, [x19, #WD5]
    START WD6
9:  POP
; Lparty(x0 i32[4] event 1010 or 1011, x y z): LevelEventHandler.notifyNearbyEntities: the parrots within three blocks of
; a jukebox begin or stop to dance. NM_FL 1: it dances to that at NM_N
.set PARTIERS, 64
Lparty:
    ENTER 48 + PARTIERS*8
    mov x20, x0
    ldp w1, w2, [x20, #4]
    ldr w3, [x20, #12]
    fmov d3, #3.0
    fmov d4, #4.0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fsub d5, d0, d3
    fsub d6, d1, d3
    fsub d7, d2, d3
    stp d5, d6, [sp]
    fadd d5, d0, d4
    stp d7, d5, [sp, #16]
    fadd d5, d1, d4
    fadd d6, d2, d4
    stp d5, d6, [sp, #32]
    ADR x0, _lvl_main
    mov x1, sp
    add x2, sp, #48
    mov w3, #PARTIERS
    bl _ent_in_box
    add x22, sp, #48
    mov w23, w0
1:  subs w23, w23, #1
    b.lt 9f
    ldr x19, [x22], #8
    mov x0, x19
    bl Lkind
    cbz x0, 1b
    ldr x9, [x0, #MB_TICK]
    adr x10, Lt_parrot
    cmp x9, x10
    b.ne 1b
    mov x0, x19
    mov w1, #1
    bl Lnm
    cbz x0, 1b
    ldp w9, w10, [x20]
    cmp w9, #1010
    cset w9, eq
    str w9, [x0, #NM_FL]
    str w10, [x0, #NM_N]
    ldr x10, [x20, #8]
    stur x10, [x0, #NM_N+4]
    b 1b
9:  LEAVE
; Ldances(x19 EN*, x21 NM*) -> w0 1: as long as the jukebox is there and nearer than 3.46 blocks (parrot.rs ai_step)
Ldances:
    PUSH
    ldr w0, [x21, #NM_FL]
    cbz w0, 9f
    ldp w1, w2, [x21, #NM_N]
    ldr w3, [x21, #NM_N+8]
    fmov d6, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    MOV64 x9, 0x4027f1758e219653    ; 3.46 * 3.46
    fmov d1, x9
    fcmp d0, d1
    b.ge 1f
    ADR x0, _lvl_main
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ADR x10, rm_jukebox
    ldr w10, [x10]
    mov w0, #1
    cmp w9, w10
    b.eq 9f
1:  str wzr, [x21, #NM_FL]
    mov w0, #0
9:  POP
Lt_parrot:                          ; parrot.rs flap
    PUSH
    ldr w11, [x19, #WFL]
    and w10, w11, #1<<WF_RIDING
    add x9, x19, #WD4
    bl Lflap
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #WFL]
    ubfx w9, w9, #1, #1
    eor w9, w9, #1
    mov w11, #3
    tst w10, #1<<WF_SITTING
    csel w9, w11, w9, ne
    str w9, [x19, #WD1]
    bl Ldances
    cbz w0, 1f
    mov w9, #4
    str w9, [x19, #WD1]
1:  POP
Lt_frog:                            ; frog.rs tick
    NOW
    ldr s0, [x19, #EN_LIMBSPD]
    FC s1, 1.0e-5
    fcmp s0, s1
    cset w9, ls
    ldr w11, [x19, #EN_FLAGS]
    and w9, w9, w11, lsr #4
    WHEN WD4, w9
    ret
Le_frog:                            ; pose_changed
    subs w0, w0, #256
    b.lo 1f
    NOW
    cmp w0, #6
    csel w9, w12, wzr, eq
    str w9, [x19, #WD1]
    cmp w0, #8
    csel w9, w12, wzr, eq
    str w9, [x19, #WD2]
    cmp w0, #9
    csel w9, w12, wzr, eq
    str w9, [x19, #WD3]
1:  ret
Lm_armadillo:                       ; 0 idle, 1 rolls up, 2 scared, 3 unrolls
    bic w0, w0, w0, asr #31
    mov w9, #3
    cmp w0, w9
    csel w0, w0, w9, lt
    ldr w9, [x21, #NM_N]
    cmp w9, w0
    b.eq 1f
    stp w0, wzr, [x21, #NM_N]
1:  ret
Le_armadillo:
    cmp w0, #64
    b.ne 1f
    mov w9, #1
    str w9, [x21, #NM_FL]
1:  ret
Lt_armadillo:                       ; armadillo.rs tick
    ldp w13, w14, [x21, #NM_N]
    NOW
    cmp w13, #1
    b.eq 1f
    b.lo 3f
    cmp w13, #2
    b.eq 2f
    RUNS WD1
    HALT WD2
    HALT WD3
    b 4f
1:  HALT WD1
    RUNS WD2
    HALT WD3
    b 4f
2:  HALT WD1
    HALT WD2
    ldr w9, [x21, #NM_FL]
    str wzr, [x21, #NM_FL]
    cbz w9, 21f
    HALT WD3
21: cbnz w14, 22f
    subs w9, w12, #50               ; it has been scared for long
    csinc w9, w9, wzr, ne
    str w9, [x19, #WD3]
    b 4f
22: RUNS WD3
    b 4f
3:  HALT WD1
    HALT WD2
    HALT WD3
4:  cmp w14, #5                     ; hiding_in_shell
    cset w9, gt
    cmp w14, #26
    cset w10, lt
    cmp w13, #1
    csel w10, w9, w10, eq
    csel w10, w10, wzr, hs
    mov w9, #1
    cmp w13, #2
    csel w9, w9, w10, eq
    FLAG WF_A, w9
    cbz w13, 5f
    ldr w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_HEADYAW]
5:  add w14, w14, #1
    str w14, [x21, #NM_N+4]
    ret
Lt_bee:
    ldr w10, [x21, #NM_FL]
    and w10, w10, #1
    add x9, x19, #WD4
    FC s1, 0.2
    FC s2, 0.24
    b Lstep
; Lcount(x9 f32 now and before, w10 on, s1 most): one up or down
Lcount:
    ldr s0, [x9]
    str s0, [x9, #4]
    fmov s2, #1.0
    fmov s3, #-1.0
    cmp w10, #0
    fcsel s2, s2, s3, ne
    fadd s0, s0, s2
    movi d3, #0
    fmax s0, s0, s3
    fmin s0, s0, s1
    str s0, [x9]
    ret
Lt_allay:                           ; allay.rs animate
    PUSH
    add x9, x19, #EN_EQUIP
    ldp w9, w10, [x9]               ; SK_ITEM, SK_COUNT
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w10, gt
    add x9, x19, #WD4
    fmov s1, #5.0
    bl Lcount
    ldr w11, [x19, #WFL]
    tbz w11, #WF_A, 1f
    ldr w12, [x21, #NM_N]
    add w12, w12, #1
    str w12, [x21, #NM_N]
    mov w13, #55
    udiv w10, w12, w13
    msub w10, w10, w13, w12
    cmp w10, #15
    cset w10, lo
    bfi w11, w10, #WF_B, #1
    str w11, [x19, #WFL]
    add x9, x19, #WD6
    fmov s1, #15.0
    bl Lcount
    POP
1:  str wzr, [x21, #NM_N]
    str wzr, [x19, #WD6]
    str wzr, [x19, #WD7]
    and w11, w11, #~(1<<WF_B)
    str w11, [x19, #WFL]
    POP

; squids: aquatic.rs squid_step on a client
Lb_squid:
    PUSH
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #1.0
    fadd s0, s0, s1
    FC s1, 0.2
    fdiv s0, s1, s0
    str s0, [x21, #NM_F+4]
    POP
Le_squid:
    cmp w0, #19
    b.ne 1f
    str wzr, [x21, #NM_F]
1:  ret
Lt_squid:
    add x9, x19, #WP_U+4
    add x10, x19, #WP_U+12
    add x11, x19, #WP_U+20
    b Lsquid
; area effect clouds: AreaEffectCloud.clientTick, remote_projectiles.rs cloud_client_tick
.set CL_RADIUS, NM_N            ; f32
.set CL_TYPE, NM_N+4            ; its particle: id in the registry, bytes of its options, the options
.set CL_LEN, NM_N+8
.set CL_OPT, NM_N+12
Lb_cloud:
    fmov s0, #3.0
    str s0, [x21, #CL_RADIUS]
Lcloud_white:                           ; DEFAULT_PARTICLE
    ADR x9, rm_effect
    ldr w9, [x9]
    str w9, [x21, #CL_TYPE]
    mov w9, #4
    str w9, [x21, #CL_LEN]
    mov w9, #-1
    str w9, [x21, #CL_OPT]
    ret
Lm_cloudpart: ; x1 id, pointer, length
    ldr w9, [x1, #16]
    cmp w9, #8                          ; longer ones: trails, vibrations, items
    b.hi Lcloud_white
    str w0, [x21, #CL_TYPE]
    str w9, [x21, #CL_LEN]
    ldr x10, [x1, #8]
    add x11, x21, #CL_OPT
1:  cbz w9, 2f
    ldrb w12, [x10], #1
    strb w12, [x11], #1
    sub w9, w9, #1
    b 1b
2:  ret
Lm_cloudsize: ; between 0 and 32, NaN is 0
    fmov s0, w0
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #16.0
    fadd s1, s1, s1
    fminnm s0, s0, s1
    str s0, [x21, #CL_RADIUS]
    fadd s0, s0, s0
    fmov s1, #0.5
    FC s2, 0.425
    mov x0, x19
    b _ent_set_size
Lt_cloud:
    ENTER 144
    mov x20, sp                         ; the fields of a particle packet, _pt_on_particles
    ldr w9, [x21, #CL_TYPE]
    add x10, x21, #CL_OPT
    ldr w11, [x21, #CL_LEN]
    stp x9, x10, [x20]
    stp x11, xzr, [x20, #16]
    mov w9, #1                          ; however far away
    str x9, [x20, #32]
    ldr x9, [x19, #EN_POS+8]
    str x9, [x20, #48]
    stp xzr, xzr, [x20, #64]            ; no spread, a speed of 1, no count: it moves by their product
    str xzr, [x20, #80]
    mov w9, #0x3f800000
    stp x9, x9, [x20, #88]
    stp x9, xzr, [x20, #104]
    str xzr, [x20, #120]
    ldr w22, [x21, #NM_FL]
    and w22, w22, #1
    ADR x9, rm_effect
    ldr w9, [x9]
    ldr w10, [x21, #CL_TYPE]
    cmp w9, w10
    cset w24, eq
    cbz w22, 1f
    mov w1, #2
    bl Lrand
    cbnz w0, 9f
    mov w23, #2
    FC s8, 0.2
    b 2f
1:  ldr s8, [x21, #CL_RADIUS]
    FC s0, 3.14159274
    fmul s0, s0, s8
    fmul s0, s0, s8
    fcvtps w23, s0
    cbz w23, 9f
2:  add x0, x19, #EN_RNG
    bl _lr_float
    FC s1, 6.28318548
    fmul s9, s0, s1
    add x0, x19, #EN_RNG
    bl _lr_float
    fsqrt s0, s0
    fmul s10, s0, s8
    fmov s0, s9
    bl _cosf
    fmul s0, s0, s10
    fcvt d0, s0
    ldr d1, [x19, #EN_POS]
    fadd d0, d1, d0
    str d0, [x20, #40]
    fmov s0, s9
    bl _sinf
    fmul s0, s0, s10
    fcvt d0, s0
    ldr d1, [x19, #EN_POS+16]
    fadd d0, d1, d0
    str d0, [x20, #56]
    cbz w24, 3f
    cbz w22, 4f
    mov w1, #2                          ; a waiting effect is white now and then
    bl Lrand
    add x9, x21, #CL_OPT
    ADR x10, Lwhite
    cmp w0, #0
    csel x9, x10, x9, ne
    str x9, [x20, #8]
    b 4f
3:  cbnz w22, 4f
    bl 5f
    str w9, [x20, #64]
    FC s0, 0.01
    str s0, [x20, #72]
    bl 5f
    str w9, [x20, #80]
4:  mov x0, #0
    mov x1, x20
    mov w2, #49
    bl _pt_on_particles
    subs w23, w23, #1
    b.ne 2b
9:  LEAVE
5:  stp x29, x30, [sp, #-16]!           ; (0.5 - random) * 0.15
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d1, #0.5
    fsub d0, d1, d0
    FC s1, 0.15
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    fmov w9, s0
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
.p2align 2
Lwhite: .long -1
.text
.p2align 2
Lt_rocket: ; one that hangs on the own player pulls it while it glides. fireworks.rs follow_own_player
    ldr w9, [x19, #WD3]             ; its id + 1
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    add w10, w10, #1
    cmp w9, w10
    b.ne 1f
    cbz w9, 1f
    LDX 0, rm_pl
    b _glide_boost
1:  ret
Lt_glowsquid:
    ldr w9, [x19, #WD1]             ; GlowSquid.aiStep counts on both sides
    subs w9, w9, #1
    b.lt 1f
    str w9, [x19, #WD1]
1:
    add x9, x19, #WD6
    add x10, x19, #WD2
    add x11, x19, #WD4
Lsquid: ; x9 tentacles, x10 pitch, x11 roll, each now and before
    ENTER
    mov x22, x9
    mov x23, x10
    mov x24, x11
.irp r, x22, x23, x24
    ldr w9, [\r]
    str w9, [\r, #4]
.endr
    FC s8, 3.1415927
    ldp s0, s1, [x21, #NM_F]        ; where in the stroke, how fast
    fadd s0, s0, s1
    fadd s1, s8, s8
    fmin s9, s0, s1
    str s9, [x21, #NM_F]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 5f
    ldr s10, [x21, #NM_F+8]         ; how fast it turns
    fcmp s9, s8
    b.ge 2f
    fdiv s11, s9, s8
    fmul s0, s11, s11
    fmul s0, s0, s8
    bl _sinf
    fmul s0, s0, s8
    fmov s1, #0.25
    fmul s0, s0, s1
    str s0, [x22]
    fmov s1, #0.75
    FC s2, 0.8
    fmul s10, s10, s2
    fmov s2, #1.0
    fcmp s11, s1
    fcsel s10, s2, s10, gt
    b 3f
2:  str wzr, [x22]
    FC s2, 0.99
    fmul s10, s10, s2
3:  str s10, [x21, #NM_F+8]
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    bl _proj_atan2                  ; atan2(x, z)
    fcvt s0, d0
    FC s12, 57.295776
    fnmul s0, s0, s12
    ldr s1, [x19, #EN_BODYYAW]
    fsub s0, s0, s1
    FC s2, 0.1
    fmadd s0, s0, s2, s1
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_YAW]
    ldr s0, [x24]
    fmul s1, s8, s10
    fmov s2, #1.5
    fmadd s0, s1, s2, s0
    str s0, [x24]
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    ldr d1, [x19, #EN_VEL+8]
    bl _proj_atan2
    fcvt s0, d0
    fnmul s0, s0, s12
    FC s2, 0.1
    b 6f
5:  fmov s0, s9
    bl _sinf
    fabs s0, s0
    fmul s0, s0, s8
    fmov s1, #0.25
    fmul s0, s0, s1
    str s0, [x22]
    FC s0, -90
    FC s2, 0.02
6:  ldr s1, [x23]
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    str s0, [x23]
    LEAVE
Lb_salmon:
    mov w0, #1                      ; a medium one
Lm_salmon:
    PUSH
    bl Lthree
    strb w0, [x19, #WP_VAR]
    ADR x9, t_salmon
1:  ldr s0, [x9, w0, uxtw #2]
    fmov s1, #1.0
    bl Lgrow
    POP
Lb_puffer:
    mov w0, #0
Lm_puffer:
    PUSH
    bl Lthree
    str w0, [x19, #WD0]
    ADR x9, t_puffer
    b 1b
Lthree:                             ; w0 between 0 and 2
    bic w0, w0, w0, asr #31
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, lt
    ret
Lm_tropical:                        ; shape, body dye, pattern dye, pattern
    and w9, w0, #255
    ubfx w10, w0, #8, #8
    cmp w9, #1
    ccmp w10, #5, #2, ls
    csel w9, w9, wzr, ls            ; an unknown pattern is a kob
    csel w10, w10, wzr, ls
    ubfx w11, w0, #16, #4
    ubfx w12, w0, #24, #4
    str w9, [x19, #WD0]
    str w11, [x19, #WD1]
    str w12, [x19, #WD2]
    str w10, [x19, #WD3]
    ret

; Lworker(x1 fields) -> w22 biome type, w23 profession, below 0 = keep it, w24 level
Lworker:
    PUSH
    mov x25, x1
    ADR x0, ls_vtype
    ldr w1, [x25]
    bl Lbuiltin
    mov w22, w0
    ADR x0, ls_vjob
    ldr w1, [x25, #8]
    bl Lbuiltin
    mov w23, w0
    ldr w24, [x25, #16]
    cmp w24, #1
    csinc w24, w24, wzr, ge
    POP
Lm_villager:
    ENTER
    bl Lworker
    tbnz w22, #31, 1f
    strb w22, [x19, #WP_VAR]
1:  tbnz w23, #31, 2f
    strb w23, [x19, #WP_VAR2]
2:  strb w24, [x19, #WP_COLOR]
    LEAVE
Lm_zvillager:
    ENTER
    bl Lworker
    tbnz w22, #31, 1f
    str w22, [x19, #WH_D]
1:  tbnz w23, #31, 2f
    add w23, w23, #1
    str w23, [x19, #WH_C]
2:  str w24, [x19, #WH_B]
    LEAVE
Lt_irongolem:
    DOWN x19, WP_U
    DOWN x19, WP_U+4
    ret
Le_irongolem:
    cmp w0, #4
    b.ne 1f
    mov w9, #10
    str w9, [x19, #WP_U]
1:  mov w9, #400
    cmp w0, #11
    b.eq 2f
    mov w9, #0
    cmp w0, #34
    b.ne 3f
2:  str w9, [x19, #WP_U+4]
3:  ret

; cubes
Lb_cube:
    mov w0, #1
Lm_cube:
    PUSH
    bl Lcube_size
    str w0, [x19, #WH_A]
    scvtf s0, w0
    fmov s1, #1.0
    bl Lgrow
    POP
Lcube_size:
    cmp w0, #1
    csinc w0, w0, wzr, ge
    mov w9, #127
    cmp w0, w9
    csel w0, w0, w9, lt
    ret
Lb_sulfur:
    mov w0, #1
Lm_sulfur:
    PUSH
    bl Lcube_size
    str w0, [x19, #WD1]
    scvtf s0, w0
    fmov s1, #1.0
    bl Lgrow
    POP
Lm_sulfurfuse:
    add w0, w0, #1
    str w0, [x19, #WD2]
    ret
Lt_slime:
    FC s3, 0.6
    b 1f
Lt_magma:
    FC s3, 0.9
1:  add x9, x19, #WH_C
Lsquish: ; cube.rs client_tick. x9 f32 now and before, s3 how fast it calms down
    ldr s0, [x9]
    str s0, [x9, #4]
    ldr s1, [x21, #NM_F]
    fsub s2, s1, s0
    fmov s4, #0.5
    fmadd s0, s2, s4, s0
    str s0, [x9]
    ldr w10, [x21, #NM_FL]
    ldr w11, [x19, #EN_FLAGS]
    ubfx w11, w11, #1, #1
    str w11, [x21, #NM_FL]
    cmp w11, w10
    b.eq 2f
    fneg s1, s4
    fmov s2, #1.0
    fcsel s1, s1, s2, hi            ; it lands, it jumps
2:  fmul s1, s1, s3
    str s1, [x21, #NM_F]
    ret
Lt_sulfur:
    ldr w9, [x19, #WD2]
    cmp w9, #1
    cset w10, gt
    sub w9, w9, w10
    str w9, [x19, #WD2]
    ldr w9, [x19, #EN_EQUIP + 4*SK_SIZE + SK_COUNT]     ; the block in it: the body slot
    cmp w9, #0
    cset w9, gt
    FLAG WF_A, w9
    FC s3, 0.6
    add x9, x19, #WD4
    b Lsquish
Lm_phantom:
    PUSH
    bic w0, w0, w0, asr #31
    mov w9, #64
    cmp w0, w9
    csel w0, w0, w9, lt
    str w0, [x19, #WH_A]
    scvtf s0, w0
    FC s1, 0.15
    fmov s2, #1.0
    fmadd s0, s0, s1, s2
    fmov s1, s2
    bl Lgrow
    POP

; monsters
Lb_creeper:
    mov w9, #-1
    str w9, [x21, #NM_N]
    mov w9, #30
    str w9, [x19, #WH_FUSE]
    ret
Lt_creeper:                         ; hostile.rs creeper_client_tick
    ALIVE 1f
    ldr w9, [x21, #NM_FL]
    ldr w10, [x21, #NM_N]
    tst w9, #1
    csinc w10, w10, wzr, eq
    str w10, [x21, #NM_N]
    ldr w9, [x19, #WH_A]
    str w9, [x19, #WH_B]
    add w9, w9, w10
    bic w9, w9, w9, asr #31
    mov w10, #30
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #WH_A]
1:  ret
Lb_zombifies:                       ; they shake outside of the nether unless they are immune
    LDM w9, M_ZOMBIFIES
    str w9, [x19, #WH_A]
    ret
Lm_creepy: ; EnderMan.onSyncedDataUpdated, enderman.rs stare_sound: one that is stared at screams, at most every 400 ticks
    ldr w9, [x21, #NM_FL]
    tbz w9, #0, 8f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x21, #NM_N]           ; the age then, and one
    add w11, w10, #399
    cmp w10, #0
    ccmp w9, w11, #0, ne
    b.lt 8f
    add w9, w9, #1
    str w9, [x21, #NM_N]
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 8f                ; PF_SILENT
    PUSH
    CSTR x0, "minecraft:entity.enderman.stare"
    bl _snd_find
    tbnz w0, #31, 7f
    mov w1, w0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fmov s3, #2.5
    fmov s4, #1.0
    ADR x0, _lvl_main
    bl _lvl_sound
7:  POP
8:  ret
Lb_brute:
    mov w0, #0
Lm_brute:
    LDM w9, M_ZOMBIFIES
    bic w9, w9, w0
    FLAG WF_SHAKING, w9
    ret
Lt_brute:
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #10, #1            ; EF2_AGGRESSIVE
    str w9, [x19, #WD1]
    ret
Lt_hoglin:
    DOWN x19, WH_C
    ret
Le_hoglin:
    cmp w0, #4
    b.ne 1f
    mov w9, #10
    str w9, [x19, #WH_C]
1:  ret
Lt_zoglin:
    DOWN x19, WD1
    ret
Le_zoglin:
    cmp w0, #4
    b.ne 1f
    mov w9, #10
    str w9, [x19, #WD1]
1:  ret
Lt_evoker:                          ; AbstractIllager.getArmPose: 2 casts, 6 celebrates
    ldr w9, [x21, #NM_FL]
    mov w10, #6
    tst w9, #1
    csel w10, w10, wzr, ne
    b 1f
Lt_illusioner:                      ; 3 aims
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #3
    tst w9, #EF2_AGGRESSIVE
    csel w10, w10, wzr, ne
1:  ldr w9, [x21, #NM_N]
    mov w11, #2
    cmp w9, #0
    csel w10, w11, w10, gt
    str w10, [x19, #WD1]
    ret
Lb_wither:
    ldr w9, [x19, #EN_BODYYAW]
    str w9, [x19, #WD2]
    str w9, [x19, #WD3]
    ret
Lt_wither:                          ; wither.rs turn_heads
    ENTER 32
    mov w22, #0
1:  add x9, x21, #NM_N
    ldr w0, [x9, w22, uxtw #2]
    add x23, x19, #WD2
    add x23, x23, x22, lsl #2       ; its yaw; + 8 the pitch
    ldr s0, [x19, #EN_BODYYAW]
    cbz w0, 3f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w0, w9
    b.ne 2f
    LDX 9, rm_pl
    cbz x9, 3f
    ldp d8, d9, [x9, #PL_POS]
    ldr d10, [x9, #PL_POS+16]
    MOV64 x9, 0x3ff9eb8520000000    ; 1.62f
    fmov d0, x9
    fadd d9, d9, d0
    b 21f
2:  bl _play_ent
    ldr s0, [x19, #EN_BODYYAW]
    cbz x0, 3f
    ldr d8, [x0, #EN_POS]
    ldr d10, [x0, #EN_POS+16]
    bl _ent_eye_y
    fmov d9, d0
21: cmp w22, #0
    ldr s0, [x19, #EN_BODYYAW]
    FC s1, 180
    movi d2, #0
    fcsel s1, s1, s2, ne
    fadd s0, s0, s1
    FC s1, 0.017453292
    fmul s11, s0, s1
    fmov s0, s11
    bl _cosf
    fcvt d12, s0
    fmov s0, s11
    bl _sinf
    fcvt d0, s0
    MOV64 x9, 0x3ff4cccccccccccd    ; 1.3
    fmov d1, x9
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fmadd d2, d12, d1, d2
    fmadd d4, d0, d1, d4
    MOV64 x9, 0x400199999999999a    ; 2.2
    fmov d1, x9
    fadd d3, d3, d1
    fsub d8, d8, d2
    fsub d9, d9, d3
    fsub d10, d10, d4
    fmov d0, d9
    fmul d1, d8, d8
    fmadd d1, d10, d10, d1
    fsqrt d1, d1
    bl _proj_atan2
    fcvt s0, d0
    FC s1, -57.295776
    fmul s0, s0, s1
    ldr s1, [x23, #8]
    FC s2, 40
    bl Lturn
    str s0, [x23, #8]
    fmov d0, d10
    fmov d1, d8
    bl _proj_atan2
    fcvt s0, d0
    FC s1, 57.295776
    fmul s0, s0, s1
    FC s1, 90
    fsub s0, s0, s1
3:  ldr s1, [x23]
    fmov s2, #10.0
    bl Lturn
    str s0, [x23]
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    LEAVE
; Lturn(s0 to, s1 from, s2 most) -> s0
Lturn:
    fsub s0, s0, s1
    FC s3, 360
    fdiv s4, s0, s3
    frintn s4, s4
    fmsub s0, s4, s3, s0
    fmin s0, s0, s2
    fneg s2, s2
    fmax s0, s0, s2
    fadd s0, s0, s1
    ret
Lt_coppergolem:                     ; copper_golem.rs animate
    PUSH
    NOW
    ldp w13, w14, [x21, #NM_N]      ; what it does, the age it turns its head at
    cmp w13, #0
    cset w9, ne
    str w9, [x19, #WD6]
    cbnz w13, 3f
    HALT WD2
    HALT WD3
    HALT WD4
    HALT WD5
    ldr w9, [x19, #EN_AGE]
    cmp w14, w9
    b.ne 1f
    START WD1
    POP
1:  cbnz w14, 2f
    mov w1, #40
    bl Lrand
    ldr w9, [x19, #EN_AGE]
    add w9, w9, w0
    add w9, w9, #200
    str w9, [x21, #NM_N+4]
    POP
2:  add w14, w14, #10
    cmp w14, w9
    b.gt 21f
    str wzr, [x21, #NM_N+4]
21: POP
3:  HALT WD1
    str wzr, [x21, #NM_N+4]
    add x14, x19, #WD2
    mov w15, #1
4:  ldr w9, [x14]
    cmp w9, #0
    csel w9, w12, w9, eq
    cmp w15, w13
    csel w9, w9, wzr, eq
    str w9, [x14], #4
    add w15, w15, #1
    cmp w15, #5
    b.lo 4b
    POP
Lb_shulker:
    mov w9, #16                     ; no colour
    str w9, [x19, #WD0]
    ret
Lm_shulker:
    and w0, w0, #255
    mov w9, #16
    cmp w0, w9
    csel w0, w0, w9, lo
    str w0, [x19, #WD0]
    ret
Lt_shulker:                         ; shulker.rs ease_peek
    ldr s0, [x19, #WD4]
    str s0, [x19, #WD5]
    ldr w9, [x21, #NM_N]
    scvtf s1, w9
    FC s2, 0.01
    fmul s1, s1, s2
    FC s2, 0.05
    fcmp s0, s1
    b.le 1f
    fsub s0, s0, s2
    fmov s2, #1.0
    fmin s0, s0, s2
    fmax s0, s0, s1
    b 2f
1:  fadd s0, s0, s2
    fmin s0, s0, s1
    movi d2, #0
    fmax s0, s0, s2
2:  str s0, [x19, #WD4]
    str wzr, [x19, #EN_BODYYAW]
    str wzr, [x19, #EN_PBODYYAW]
    ldr w9, [x19, #WD1]
    fmov s2, #1.0
    fadd s1, s0, s2
    cmp w9, #0
    fcsel s1, s1, s2, eq            ; on the ground it gets taller
    fmov s0, s2
    b Lgrow
Lm_dies:
    ldr w9, [x21, #NM_FL]
    orr w9, w9, w0
    str w9, [x21, #NM_FL]
    ret
Le_creaking:
    mov w9, #8
    cmp w0, #66
    b.ne 1f
    str w9, [x21, #NM_N]
1:  mov w9, #15
    cmp w0, #4
    b.ne 2f
    str w9, [x21, #NM_N+4]
2:  ret
Lt_creaking:                        ; creaking.rs animate
    NOW
    DOWN x21, NM_N
    WHEN WD2, w9
    DOWN x21, NM_N+4
    WHEN WD1, w9
    ldr w9, [x21, #NM_FL]
    WHEN WD3, w9
    ret
Le_warden:                          ; mobs/sync.rs, warden.rs set_pose
    NOW
    cmp w0, #4
    b.ne 1f
    HALT WD5
    START WD1
    ret
1:  cmp w0, #61
    b.ne 2f
    mov w9, #10
    str w9, [x21, #NM_N+4]
    ret
2:  cmp w0, #62
    b.ne 3f
    START WD2
    ret
3:  sub w0, w0, #256
    cmp w0, #11
    b.ne 4f
    START WD5
4:  cmp w0, #12
    b.ne 5f
    START WD6
5:  cmp w0, #13
    b.ne 6f
    START WD4
6:  cmp w0, #14
    b.ne 7f
    START WD3
7:  ret
Lt_warden:                          ; warden.rs client_tick
    ldr w9, [x21, #NM_N]            ; heart_beat_delay: 40 ticks, down to 10 for anger 80
    bic w9, w9, w9, asr #31
    mov w10, #80
    cmp w9, w10
    csel w9, w9, w10, lt
    mov w10, #30
    mul w9, w9, w10
    mov w10, #80
    udiv w9, w9, w10
    mov w10, #40
    sub w10, w10, w9
    ldr w11, [x19, #EN_AGE]
    sdiv w9, w11, w10
    msub w9, w9, w10, w11
    mov w10, #10
    ldr w12, [x21, #NM_N+8]
    cmp w9, #0
    csel w12, w10, w12, eq
    str w12, [x21, #NM_N+8]
    fmov s1, #10.0
    DOWN x21, NM_N+4
    scvtf s0, w9
    fdiv s0, s0, s1
    str s0, [x19, #WD0]
    DOWN x21, NM_N+8
    scvtf s0, w9
    fdiv s0, s0, s1
    str s0, [x19, #WD7]
    ldr w9, [x21, #NM_POSE]
    cmp w9, #11
    b.eq 1f
    HALT WD5
1:  cmp w9, #12
    b.eq 2f
    HALT WD6
2:  cmp w9, #13
    b.eq 3f
    HALT WD4
3:  cmp w9, #14
    b.eq 4f
    HALT WD3
4:  ldr w9, [x19, #WD1]             ; the swing takes a second, the boom three and a half
    sub w9, w11, w9
    cmp w9, #19
    b.le 5f
    HALT WD1
5:  ldr w9, [x19, #WD2]
    sub w9, w11, w9
    cmp w9, #69
    b.le 6f
    HALT WD2
6:  ret
Lt_breeze:                          ; breeze.rs ai_step
    NOW
    ldr w13, [x21, #NM_POSE]
    ldr w9, [x21, #NM_N]
    cmp w9, w13
    b.eq 3f
    str w13, [x21, #NM_N]
    HALT WD2
    HALT WD1
    HALT WD5
    HALT WD6
    cmp w13, #16
    b.ne 1f
    START WD2
1:  cmp w13, #17
    b.ne 2f
    START WD5
2:  cmp w13, #15
    b.ne 3f
    RUNS WD3
3:  cmp w13, #6
    b.ne 4f
    RUNS WD6
4:  RUNS WD1
    cmp w13, #15
    b.eq 5f
    ldr w9, [x19, #WD3]
    cbz w9, 5f
    START WD4
    HALT WD3
5:  ret
Le_ravager:
    cmp w0, #4
    b.ne 1f
    mov w9, #10
    str w9, [x19, #WD1]
1:  cmp w0, #39
    b.ne 2f
    mov w9, #40
    str w9, [x19, #WD2]
2:  ret
Lb_dragon:                          ; it hovers until the data says otherwise
    mov w0, #10
Lm_dragon: ; its phase (dragon.rs from_id, sitting) -> dragon.s's EN_DATA0: 0 flies, 1 sits, 2 lands or takes off
    mov w9, #0x4e0                  ; flames, scans, attacks, hovers
    lsr w9, w9, w0
    and w9, w9, #1
    sub w10, w0, #3
    cmp w10, #1
    mov w11, #2
    csel w9, w11, w9, ls
    cmp w0, #10                     ; an unknown one: circles
    csel w9, w9, wzr, ls
    str w9, [x19, #WD0]
    ret
Lt_dragon:                          ; dragon.rs tick_remote_dragon: its wings; dead it rises. Its sounds and puffs are missing
    ENTER
    ldr s8, [x19, #WD4]
    str s8, [x19, #WD5]
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #0
    b.le 1f
    ldr d0, [x19, #EN_POS+8]
    FC s1, 0.1
    fcvt d1, s1
    fadd d0, d0, d1
    str d0, [x19, #EN_POS+8]
    b 5f
1:  ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #10.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    FC s1, 0.2
    fdiv s9, s1, s0
    fmov d0, #2.0
    ldr d1, [x19, #EN_VEL+8]
    bl _pow
    fcvt s0, d0
    fmul s0, s9, s0
    ldr w9, [x19, #WD0]
    cmp w9, #1
    FC s1, 0.1
    fcsel s0, s1, s0, eq            ; it sits
    fadd s0, s8, s0
    ldr w9, [x21, #NM_FL]           ; without a mind it is held still
    fmov s1, #0.5
    tst w9, #1
    fcsel s0, s1, s0, ne
    str s0, [x19, #WD4]
5:  ldr w9, [x19, #WD0]             ; how far the podium's top is, for the neck
    cbz w9, 9f
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    bl _drg_noleaves
    scvtf d1, w0
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fmov d0, #0.5
    fsub d2, d0, d2
    fsub d3, d1, d3
    fsub d4, d0, d4
    fmul d0, d2, d2
    fmul d1, d3, d3
    fadd d0, d0, d1
    fmul d1, d4, d4
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    str s0, [x19, #WD1]
9:  LEAVE
Lt_ravager:                         ; ravager.rs client_tick
    ALIVE 1f
    DOWN x19, WD3
    DOWN x19, WD1
    DOWN x19, WD2
    tst w10, #1                     ; it was stunned
    ccmp w9, #0, #0, ne
    b.ne 1f
    mov w9, #20                     ; and roars now
    str w9, [x19, #WD3]
1:  ret

; things
Lb_stand:
    ADR x9, t_standrest
    add x10, x19, #EN_EXTRA
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldr d4, [x9, #64]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    str d4, [x10, #64]
    mov w9, #1
    FLAG WF_C, w9
    ret
Lm_standpose:
    sub w9, w2, #16
    mov w10, #12
    add x11, x19, #EN_EXTRA
    umaddl x11, w9, w10, x11
    ldr w9, [x1]
    ldr w10, [x1, #8]
    ldr w12, [x1, #16]
    stp w9, w10, [x11]
    str w12, [x11, #8]
    ret
Le_stand:
    cmp w0, #32
    b.ne 1f
    mov w9, #1
    str w9, [x19, #WD0]
1:  ret
Lt_stand:                           ; it wobbles for five ticks
    ldr w9, [x19, #WD0]
    cbz w9, 1f
    add w9, w9, #1
    cmp w9, #6
    csel w9, w9, wzr, le
    str w9, [x19, #WD0]
1:  ret
Lb_hurts:
    mov w9, #1
    str w9, [x19, #WD1]
    ret
Lt_hurts:                           ; VehicleEntity
    DOWN x19, WD0
    ldr s0, [x19, #WD4]
    fcmp s0, #0.0
    b.le 1f
    fmov s1, #1.0
    fsub s0, s0, s1
    str s0, [x19, #WD4]
1:  ret
Lours:                              ; (x19) -> eq: this client moves it, and vehicle.s has done all of this
    ADR x9, _play_me
    ldp w10, w11, [x9, #PM_VEHICLE] ; and PM_DRIVING
    ldr w12, [x19, #EN_ID]
    cmp w11, #0
    ccmp w10, w12, #0, ne
    ret
Lt_boat:                            ; AbstractBoat.tick: the oars
    PUSH
    bl Lours
    b.eq 3f
    bl Lt_hurts
    ldr w9, [x19, #WFL]
    ldr s0, [x19, #WD5]
    ldr s1, [x19, #WD6]
    FC s2, 0.3926991                ; pi / 8
    movi d3, #0
    fadd s0, s0, s2
    fadd s1, s1, s2
    tst w9, #1<<WF_A
    fcsel s0, s0, s3, ne
    tst w9, #1<<WF_B
    fcsel s1, s1, s3, ne
    str s0, [x19, #WD5]
    str s1, [x19, #WD6]
3:  POP
Lb_display:
    mov x0, x19
    b _disp_born
Lm_shown:
    mov x3, x1
    mov w1, w2
    ldrb w2, [x26, #MR_SER]
    mov x0, x19
    b _disp_meta
Lt_display:                         ; does it ride something?
    ldr w10, [x19, #EN_ID]
    mov w1, #0
    ADR x9, _ride_list
1:  ldr x9, [x9]
    cbz x9, 2f
    ldr w11, [x9, #RD_WHO]
    cmp w11, w10
    csinc w1, w1, wzr, ne
    b 1b
2:  mov x0, x19
    b _disp_advance
Lm_display:                         ; the block a cart shows, 0 = its own
    str w0, [x21, #NM_N]
    b 1f
Lm_displayat:                       ; how high, in sixteenths. entmodel.s takes 0 for not told, the least number for 0
    mov w9, #0x80000000
    cmp w0, #0
    csel w9, w9, w0, eq
    str w9, [x19, #WD3]
    ret
Lm_furnacecart:
    str w0, [x21, #NM_N+4]
1:  ldp w9, w10, [x21, #NM_N]
    ADR x11, rm_lit
    ldr w11, [x11]
    cmp w10, #0
    csel w11, w11, wzr, ne
    cmp w9, #0
    csel w9, w9, w11, gt
    str w9, [x19, #WD2]
    ret
Le_tntcart:
    cmp w0, #70
    b.ne 1f
    mov w9, #81
    str w9, [x19, #WD5]
1:  ret
Lt_tntcart:
    ldr w9, [x19, #WD5]
    cmp w9, #1
    cset w10, gt
    sub w9, w9, w10
    str w9, [x19, #WD5]
    b Lt_hurts
Lb_crystal:
    mov w9, #1                      ; it stands on its base
    FLAG WF_A, w9
    ret
Lm_beam: ; an optional position: dragon.s's EN_EXTRA+4 whether there is a beam, +8 i32[3] the block it goes to
    str w0, [x19, #EN_EXTRA+4]
    cbz w0, 1f
    ldp x9, x10, [x1, #8]
    ldr x11, [x1, #24]
    str w9, [x19, #EN_EXTRA+8]
    str w10, [x19, #EN_EXTRA+12]
    str w11, [x19, #EN_EXTRA+16]
1:  ret
Lb_fangs:
    mov w9, #22
    str w9, [x19, #WD0]
    ret
Le_fangs:
    cmp w0, #4
    b.ne 1f
    mov w9, #1
    FLAG WF_A, w9
1:  ret
Lt_fangs:
    ldr w9, [x19, #WFL]
    tbz w9, #WF_A, 1f
    DOWN x19, WD0
1:  ret
Lb_tnt:
    mov w9, #80
    str w9, [x19, #WD0]
    ret
Lt_tnt:
    DOWN x19, WD0
    ret
Lb_falling:
    str w0, [x19, #WD0]             ; its block
    ret
; interactions.rs RemoteInteraction: only a box, its size told; the server does what follows a click
Lb_interaction:
    fmov s0, #1.0
    stp s0, s0, [x21, #NM_F]
    b 1f
Lm_interwide:
    str w0, [x21, #NM_F]
    b 1f
Lm_intertall:
    str w0, [x21, #NM_F+4]
1:  ldp s0, s1, [x21, #NM_F]
    movi d3, #0
    fabs s0, s0                     ; below 0 it is as wide
    fmaxnm s0, s0, s3
    fmaxnm s1, s1, s3
    FC s2, 0.85
    fmul s2, s1, s2
    mov x0, x19
    b _ent_set_size
Lm_stuck:                           ; AbstractArrow.IN_GROUND: it trembles when it hits
    ldr w9, [x19, #EN_EXTRA]
    and w10, w9, #1
    bfi w9, w0, #0, #1
    str w9, [x19, #EN_EXTRA]
    cbnz w10, 1f
    cbz w0, 1f
    mov w9, #7
    str w9, [x19, #EN_EXTRA+4]
1:  ret
Lt_arrow:
    DOWN x19, EN_EXTRA+4
    ret
; fishing hooks: items/fishing.rs, remote_hook_data, remote_hook_event, client_hook_step
Lb_hook:                            ; whose it is
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    cmp w0, w9
    csel w0, w10, w0, eq
    str w0, [x19, #EN_OWNER]
    mov x0, x19                     ; their rod is drawn cast, also when it comes into sight with something on it
    b _fish_born
Lm_bites:
    str w0, [x19, #FH_BITING]
    cbz w0, 1f
    mov x0, x19
    b _fish_client_bite
1:  ret
Lt_hook:                            ; its own step after the glide to where the server has it, which goes along with it
    ENTER
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    bl Lhook_step
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    mov x0, x19
    bl _play_carry
    LEAVE
Lhook_step:                         ; it stays at what it holds, 0.8 of its height up
    ENTER
    ldr w0, [x19, #FH_HOOKED]
    subs w0, w0, #1
    b.mi 5f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w0, w9
    b.ne 1f
    LDX 20, rm_pl
    mov x0, x20
    bl _player_height
    add x9, x20, #PL_POS
    b 2f
1:  bl _play_ent
    cbz x0, 4f
    ldr s0, [x0, #EN_HEIGHT]
    add x9, x0, #EN_POS
2:  fcvt d0, s0
    MOV64 x10, 0x3fe999999999999a   ; 0.8
    fmov d1, x10
    ldp d2, d3, [x9]
    ldr d4, [x9, #16]
    fmadd d3, d0, d1, d3
    stp d2, d3, [x19, #EN_POS]
    str d4, [x19, #EN_POS+16]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    LEAVE
4:  str wzr, [x19, #FH_HOOKED]      ; it is gone
    LEAVE
5:  mov x0, x19
    bl _fish_client_tick
    LEAVE
Le_hook:                            ; 31: another player reels in, a tenth of the way to them. What this client moves is ours to pull
    cmp w0, #31
    b.ne 9f
    ENTER
    ldr w20, [x19, #FH_HOOKED]
    subs w20, w20, #1
    b.mi 8f
    ldr w0, [x19, #EN_OWNER]
    bl _play_ent                    ; our own hook has nobody here
    cbz x0, 8f
    mov x22, x0
    ADR x9, _play_me
    ldr w10, [x9, #PM_ID]
    cmp w20, w10
    b.ne 6f
    LDX 11, rm_pl
    add x11, x11, #PL_VEL
    b 7f
6:  ldp w10, w12, [x9, #PM_VEHICLE] ; and PM_DRIVING
    cbz w12, 8f
    cmp w20, w10
    b.ne 8f
    mov w0, w20
    bl _play_ent
    cbz x0, 8f
    add x11, x0, #EN_VEL
7:  MOV64 x9, 0x3fb999999999999a    ; 0.1
    fmov d16, x9
.irp o, 0, 8, 16
    ldr d0, [x22, #EN_POS+\o]
    ldr d1, [x19, #EN_POS+\o]
    ldr d2, [x11, #\o]
    fsub d0, d0, d1
    fmadd d2, d0, d16, d2
    str d2, [x11, #\o]
.endr
8:  LEAVE
9:  ret

.include "enchweak.inc"

; until itemuse.s and vehicle.s answer (build/patches/aims-itemuse.patch, aims-vehicle.patch): it finds something to use
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _iu_aims, _veh_aims
.globl \f
.weak_definition \f
\f:
    mov w0, #1
    ret
.endr
.text
