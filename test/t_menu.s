; menu.s: slot layouts, every click mode, crafting results, closing, and random clicks.
;   tools/t.sh menu item nbt ../test/stub_items ../test/stub_recipe
; Cases marked H take their values from the tests in crates/horizon-client/src/menu.rs, menu/tests/ and
; menu/equippable.rs; the others are worked out by hand from menu/click.rs and creative.rs. The layout
; table is from crates/horizon-client/src/game/interface/inventory_slots.rs.
; The same cases over the real pack and recipe.s, without the test items and the random clicks:
;   ASFLAGS="-Wa,-defsym,REAL=1" tools/t.sh menu item nbt recipe json pack ../test/stub_items
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.set BEBYTES, BE_ITEMS + 54*SK_SIZE
.zerofill __DATA,__bss,be,BEBYTES,4
.zerofill __DATA,__bss,be2,BEBYTES,4
.zerofill __DATA,__bss,none,SK_SIZE,4
.zerofill __DATA,__bss,sa,SK_SIZE,4
.zerofill __DATA,__bss,text,16384,4
.zerofill __DATA,__bss,drops,16384,4
.zerofill __DATA,__bss,dropend,8,3
.zerofill __DATA,__bss,preview,90*4,4
.set NIDS, 64
.zerofill __DATA,__bss,before,NIDS*4,4
.zerofill __DATA,__bss,now,NIDS*4,4
.zerofill __DATA,__bss,dropped,NIDS*4,4
.set NPROTO, 4
.zerofill __DATA,__bss,protos,NPROTO*SK_SIZE,4
.zerofill __DATA,__bss,refs,NPROTO*4,4
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,crafted,4,2       ; clicks that took a crafting result
.zerofill __DATA,__bss,empty,4,2         ; of 20 slots, how many stay empty

.macro S text
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__data
    .quad Ls\@
.endm
.section __DATA,__data
.p2align 3
; Clicks: letter slot,button. P pickup, Q quick move, S swap, C clone, T throw, D drag, A pick up all,
; M quick move of everything like the stack in slot `button`. Slot 90 is the carried stack, 91 the
; offhand outside the inventory menu. ret = what the last click returned, -2 = not looked at.
.macro CASE kind, data, creative, setup, clicks, want, drops="", ret=-2
    S "\setup"
    S "\clicks"
    S "\want"
    S "\drops"
    .long \kind, \data, \creative, \ret
.endm
.set F_CH, 1
.set F_FURN, 2
.set F_EQ, 4
.set F_CRAFT, 8
.macro INV setup, clicks, want, drops="", ret=-2
    CASE MK_INVENTORY, 0, 0, "\setup", "\clicks", "\want", "\drops", \ret
.endm
.macro CRA setup, clicks, want, drops="", ret=-2
    CASE MK_CRAFTING, 0, 0, "\setup", "\clicks", "\want", "\drops", \ret
.endm
.macro FUR setup, clicks, want, drops="", ret=-2
    CASE MK_FURNACE, 0, 0, "\setup", "\clicks", "\want", "\drops", \ret
.endm
.macro CHE rows, setup, clicks, want, drops="", ret=-2
    CASE MK_CHEST, \rows, 0, "\setup", "\clicks", "\want", "\drops", \ret
.endm
.macro PIC setup, clicks, want, drops="", ret=-2
    CASE MK_CREATIVE, 0, 1, "\setup", "\clicks", "\want", "\drops", \ret
.endm
cases:
    ; H a_removed_max_stack_size_leaves_one_per_slot, swap_self_does_not_duplicate...
    CASE MK_INVENTORY, 0, 1, "9=stone*1+a 90=stone*1+a", "P9,0", "9=stone*1+a 90=stone*1+a"
    CASE MK_CRAFTING, 0, 1, "37=stone*8", "S37,0", "37=stone*8", "", 0
    CASE MK_CHEST, 3, 1, "0=dirt*2 54=stone*8", "S0,0", "0=stone*8 54=dirt*2", "", F_CH
    ; H quick_move_landing_routes_a_furnace_like_vanilla
    FUR "30=raw_iron*5", "Q30,0", "0=raw_iron*5", "", F_CH|F_FURN
    FUR "30=coal*5", "Q30,0", "1=coal*5", "", F_CH
    FUR "30=dirt*5", "Q30,0", "3=dirt*5"
    FUR "3=dirt*5", "Q3,0", "30=dirt*5"
    FUR "1=coal*5", "Q1,0", "3=coal*5"
    ; H quick_move_landing_never_fills_a_result
    FUR "2=iron_ingot*5 30=iron_ingot*5", "Q30,0", "2-3=iron_ingot*5"
    FUR "2=iron_ingot*5 20=iron_ingot*62", "Q2,0", "20=iron_ingot*64 38=iron_ingot*3"
    FUR "2=iron_ingot*5 3-38=stone*64", "Q2,0", "2=iron_ingot*5 3-38=stone*64", "", 0
    FUR "2=iron_ingot*64 3=iron_ingot*62 4-38=stone*64", "Q2,0", "2=iron_ingot*62 3=iron_ingot*64 4-38=stone*64"
    ; H quick_move_landing_routes_a_crafting_table_like_vanilla
    CRA "37=oak_log*2", "Q37,0", "0=oak_planks*4 1=oak_log*2"
    CRA "1=oak_log*1", "Q0,0", "45=oak_planks*4", "", F_CH|F_CRAFT
    ; H quick_move_landing_routes_plain_containers
    CASE MK_HOPPER, 0, 0, "32=stone*3", "Q32,0", "0=stone*3"
    CASE MK_HOPPER, 0, 0, "0=stone*3", "Q0,0", "40=stone*3"
    CASE MK_DISPENSER, 0, 0, "36=stone*3", "Q36,0", "0=stone*3"
    CASE MK_DISPENSER, 0, 0, "0=stone*3", "Q0,0", "44=stone*3"
    CHE 3, "54=stone*3", "Q54,0", "0=stone*3"
    CHE 3, "0=stone*3", "Q0,0", "62=stone*3"
    ; H armour_and_off_hand_slots_report_what_is_equipped
    INV "9=iron_helmet*1", "Q9,0", "5=iron_helmet*1", "", F_CH|F_EQ
    INV "5=iron_helmet*1", "P5,0", "90=iron_helmet*1", "", F_CH|F_EQ
    INV "5=iron_helmet*1", "P5,0 P5,0", "5=iron_helmet*1", "", F_CH|F_EQ
    INV "36=shield*1", "S36,40", "45=shield*1", "", F_CH
    INV "36=shield*1", "S36,40 S45,1", "37=shield*1", "", F_CH|F_EQ
    CHE 1, "0=iron_helmet*1", "Q0,0", "44=iron_helmet*1", "", F_CH
    ; H a_menu_reads_a_stacks_equippable_slot, a_stacks_allowed_entities_keep_it_off_the_player
    CASE MK_INVENTORY, 0, 1, "9=stone*1+e", "Q9,0", "5=stone*1+e", "", F_CH|F_EQ
    CASE MK_INVENTORY, 0, 1, "9=stone*1+f", "Q9,0", "9=stone*1+f", "", 0
    ; H the_armour_slots_read_the_stacks_own_equippable, by clicking the stack onto each slot
    INV "90=iron_helmet*1", "P6,0 P7,0 P8,0 P5,0", "5=iron_helmet*1"
    INV "90=iron_helmet*1+p", "P5,0 P6,0 P7,0 P8,0", "90=iron_helmet*1+p"
    INV "90=iron_helmet*1+q", "P5,0 P6,0 P7,0 P8,0", "8=iron_helmet*1+q"
    INV "90=iron_helmet*1+r", "P5,0 P6,0 P7,0 P8,0", "90=iron_helmet*1+r"
    INV "90=iron_helmet*1+s", "P6,0 P7,0 P8,0 P5,0", "5=iron_helmet*1+s"
    ; H furnace_fuel_slot_and_quick_move_use_stack_components
    FUR "30=dirt*2+n", "Q30,0", "1=dirt*2+n"
    FUR "30=coal*2+o", "Q30,0", "3=coal*2+o"
    FUR "90=coal*2+o", "P1,0", "90=coal*2+o", "", 0
    ; furnace.rs input_clicked: any other item in the input restarts cooking, also none
    FUR "0=raw_iron*3", "P0,0", "90=raw_iron*3", "", F_CH|F_FURN
    FUR "0=raw_iron*3", "P0,1", "0=raw_iron*1 90=raw_iron*2", "", F_CH
    FUR "0=raw_iron*3 90=dirt*2", "P0,0", "0=dirt*2 90=raw_iron*3", "", F_CH|F_FURN
    FUR "2=iron_ingot*3", "P2,0", "90=iron_ingot*3", "", F_CH
    FUR "3=raw_iron*3 4=raw_iron*2", "M3,3", "0=raw_iron*5", "", F_CH|F_FURN
    ; H item_picker_quick_move_deletes_a_hotbar_stack, item_picker_drags_and_pickup_all...
    PIC "0-44=stone*1 45=dirt*12 46=dirt*5", "Q45,0", "0-44=stone*1 46=dirt*5"
    PIC "0-44=dirt*1 90=dirt*10", "D-999,4 D3,5 D45,5 D47,5 D-999,6", "0-45=dirt*1 47=dirt*1 90=dirt*8"
    PIC "0-44=dirt*1 45=dirt*1 47=dirt*1 90=dirt*8", "A48,0", "0-44=dirt*1 90=dirt*10"
    ; H a_chest_quick_move_keeps_the_next_one_working, a_quick_move_during_a_drag_only_ends_it
    CHE 6, "81=cobblestone*64 82=dirt*32", "Q81,1 Q82,1", "0=cobblestone*64 1=dirt*32"
    CHE 3, "27=dirt*10 90=cobblestone*64", "D-999,0 D0,1 Q27,0", "27=dirt*10 90=cobblestone*64", "", 0
    CHE 3, "27=dirt*10 90=cobblestone*64", "D-999,0 D0,1 Q27,0 D1,1 D-999,2", "27=dirt*10 90=cobblestone*64"
    ; H a_creative_potion_keeps_its_contents_in_the_hotbar
    PIC "0=potion*1+j", "P0,0 P45,0", "0=potion*1+j 45=potion*1+j"
    ; H crafting_take_tests (what moves, not the crafted statistic), listener_safe_take_consumes_crafting_inputs
    CRA "1=oak_log*1", "P0,1", "90=oak_planks*4", "", F_CH|F_CRAFT
    CRA "1=oak_log*1", "S0,0", "37=oak_planks*4", "", F_CH|F_CRAFT
    CRA "1=oak_log*3", "Q0,0", "45=oak_planks*12"
    CRA "1=oak_log*1 10=oak_planks*62 11-45=stone*64", "Q0,0", "10=oak_planks*64 11-45=stone*64", "oak_planks*2 "
    CRA "1=oak_log*1 10-45=stone*64", "Q0,0", "0=oak_planks*4 1=oak_log*1 10-45=stone*64", "", 0
    CRA "1=oak_log*4 10=stone*3", "T0,1 T10,0", "10=stone*2", "oak_planks*4 oak_planks*4 oak_planks*4 oak_planks*4 stone*1 "
    ; container_items_tests: no shulker box in a shulker box
    CASE MK_SHULKER, 0, 0, "90=shulker_box*1", "P0,0", "90=shulker_box*1", "", 0
    CASE MK_SHULKER, 0, 0, "54=shulker_box*1", "Q54,0", "54=shulker_box*1", "", 0
    CASE MK_SHULKER, 0, 0, "90=diamond*5", "P0,0", "0=diamond*5"
.ifndef REAL
    ; H remainder_tests: crafting_remainder_consumption_and_quick_move
    CRA "5=test_tool*1/2", "P0,0", "0=diamond*1 5=test_tool*1/3 90=diamond*1"
    CRA "5=test_tool*1/2", "P0,0 P0,0", "0=diamond*1 5=test_tool*1/4 90=diamond*2"
    CRA "5=test_tool*1/2", "P0,0 P0,0 P0,0", "90=diamond*3"
    CRA "5=test_tool*1/2", "Q0,0", "45=diamond*3"
    INV "4=test_tool*1/2", "P0,0 P0,0", "0=diamond*1 4=test_tool*1/4 90=diamond*2"
    INV "4=test_tool*1/2", "Q0,0", "44=diamond*3"
    ; H registered_kind_remainder_merges_or_enters_inventory_or_drops
    CRA "1=test_catalyst*2 2=dirt*5", "P0,0", "0=iron_ingot*3 1=test_catalyst*2 2=dirt*4 90=iron_ingot*3"
    CRA "1=water_bucket*2+k 2=dirt*5", "P0,0", "0=cobblestone*1 1=water_bucket*1+k 2=dirt*4 37=bucket*1 90=cobblestone*1"
    CRA "1=water_bucket*2+k 2=dirt*5 10-45=stone*64", "P0,0", "0=cobblestone*1 1=water_bucket*1+k 2=dirt*4 10-45=stone*64 90=cobblestone*1", "bucket*1 "
    CRA "1=water_bucket*1 2=dirt*1", "P0,0", "1=bucket*1 90=cobblestone*1"
.endif
    ; by hand from click.rs: picking up and putting down
    INV "9=stone*7", "P9,1", "9=stone*3 90=stone*4", "", F_CH
    INV "9=stone*7", "P9,0", "90=stone*7"
    INV "9=stone*60 90=stone*10", "P9,0", "9=stone*64 90=stone*6"
    INV "9=stone*60 90=stone*10", "P9,1", "9=stone*61 90=stone*9"
    INV "9=stone*60 90=dirt*10", "P9,1", "9=dirt*10 90=stone*60"
    INV "9=stone*1 90=stone*1+h", "P9,0", "9=stone*1+h 90=stone*1"
    INV "90=stone*5", "P-999,1", "90=stone*4", "stone*1 ", F_CH
    INV "90=stone*5", "P-999,0", "", "stone*5 "
    INV "90=stone*5", "Q-999,1", "90=stone*4", "stone*1 "
    INV "90=stone*5", "P-1,0", "90=stone*5", "", 0
    INV "90=stone*5", "P46,0", "90=stone*5", "", -1
    INV "9=stone*5", "S46,0", "9=stone*5", "", -1
    INV "9=stone*5", "T46,0", "9=stone*5", "", -1
    INV "9=stone*5", "P9,2", "9=stone*5", "", 0
    INV "90=carved_pumpkin*5", "P5,0", "5=carved_pumpkin*1 90=carved_pumpkin*4"
    INV "5=iron_helmet*1 90=carved_pumpkin*5", "P5,0", "5=iron_helmet*1 90=carved_pumpkin*5"
    INV "90=stone*5", "P5,0", "90=stone*5"
    FUR "90=bucket*3", "P1,0", "1=bucket*1 90=bucket*2"
    FUR "90=stone*3", "P1,0", "90=stone*3"
    FUR "0=raw_iron*1 90=raw_iron*3", "P0,0", "0=raw_iron*4", "", F_CH
    FUR "2=iron_ingot*5 90=iron_ingot*62", "P2,0", "2=iron_ingot*5 90=iron_ingot*62", "", 0
    FUR "2=iron_ingot*2 90=iron_ingot*62", "P2,0", "90=iron_ingot*64"
    CRA "1=oak_planks*2 4=oak_planks*2", "P0,0 P0,0", "90=stick*8"
    ; cursed armour
    INV "5=iron_helmet*1+g", "P5,0", "5=iron_helmet*1+g", "", 0
    INV "5=iron_helmet*1+g", "Q5,0", "5=iron_helmet*1+g", "", 0
    CASE MK_INVENTORY, 0, 1, "5=iron_helmet*1+g", "P5,0", "90=iron_helmet*1+g"
    ; number keys
    INV "36=carved_pumpkin*5", "S5,0", "5=carved_pumpkin*1 36=carved_pumpkin*4"
    INV "5=iron_helmet*1 36=carved_pumpkin*5", "S5,0", "5=carved_pumpkin*1 36=carved_pumpkin*4 37=iron_helmet*1"
    INV "9=stone*3", "S9,9", "9=stone*3", "", 0
    FUR "2=iron_ingot*5 30=stone*1", "S2,0", "2=iron_ingot*5 30=stone*1"
    CHE 1, "0=shield*1", "S0,40", "91=shield*1"
    ; clone and throw
    CASE MK_INVENTORY, 0, 1, "9=stone*5", "C9,2", "9=stone*5 90=stone*64"
    INV "9=stone*5", "C9,2", "9=stone*5"
    INV "9=stone*5", "T9,0", "9=stone*4", "stone*1 "
    INV "9=stone*5", "T9,1", "", "stone*5 "
    INV "9=stone*5 90=dirt*1", "T9,1", "9=stone*5 90=dirt*1"
    ; drags: left, right, middle, over one slot, too many slots, broken order
    INV "10=stone*60 90=stone*20", "D-999,0 D9,1 D10,1 D12,1 D-999,2", "9=stone*6 10=stone*64 12=stone*6 90=stone*4"
    INV "10=stone*60 90=stone*20", "D-999,4 D9,5 D10,5 D-999,6", "9=stone*1 10=stone*61 90=stone*18"
    CASE MK_INVENTORY, 0, 1, "90=stone*5", "D-999,8 D9,9 D10,9 D-999,10", "9-10=stone*64"
    INV "90=stone*5", "D-999,8 D9,9 D10,9 D-999,10", "90=stone*5"
    INV "90=stone*5", "D-999,4 D9,5 D-999,6", "9=stone*1 90=stone*4"
    INV "90=stone*2", "D-999,0 D9,1 D10,1 D11,1 D-999,2", "9-10=stone*1"
    INV "90=stone*5", "D9,1 D10,1 D-999,2", "90=stone*5"
    INV "90=stone*5", "D-999,0 D9,1 D46,1", "90=stone*5", "", -1
    CRA "90=oak_log*4", "D-999,0 D1,1 D0,1 D12,1 D-999,2", "0=oak_planks*4 1=oak_log*2 12=oak_log*2"
    ; double click: not full stacks first
    CHE 1, "0=stone*64 1=stone*3 5=stone*10 90=stone*40", "A40,0", "0=stone*53 90=stone*64"
    CHE 1, "0=stone*5 1=stone*5 5=stone*5 90=stone*52", "A40,1", "0=stone*3 90=stone*64"
    CRA "1=oak_log*1 10=oak_planks*3 90=oak_planks*1", "A11,0", "0=oak_planks*4 1=oak_log*1 90=oak_planks*4"
    ; Shift double click
    CHE 1, "0=stone*1 9=stone*64 10=stone*3 36=dirt*1", "M9,9", "0=stone*64 1=stone*4 36=dirt*1"
    ; quick moves of the inventory menu
    INV "9=stone*5", "Q9,0", "36=stone*5"
    INV "36=stone*5", "Q36,0", "9=stone*5"
    INV "5=iron_helmet*1", "Q5,0", "9=iron_helmet*1"
    INV "5=iron_helmet*1 9=iron_helmet*1", "Q9,0", "5=iron_helmet*1 36=iron_helmet*1"
    INV "9=shield*1", "Q9,0", "45=shield*1"
    INV "45=shield*1", "Q45,0", "9=shield*1"
    INV "1=oak_log*1", "Q0,0", "44=oak_planks*4"
    INV "1=oak_log*2", "Q1,0", "9=oak_log*2"
    CRA "10=dirt*5", "Q10,0", "1=dirt*5"
    CRA "1-9=dirt*1 10=stone*5", "Q10,0", "1-9=dirt*1 37=stone*5"
    CASE MK_BLAST, 0, 0, "30=potato*5", "Q30,0", "3=potato*5"
    CASE MK_BLAST, 0, 0, "30=raw_iron*5", "Q30,0", "0=raw_iron*5"
    CASE MK_SMOKER, 0, 0, "30=potato*5", "Q30,0", "0=potato*5"
    ; creative.rs click_display
    PIC "0=stone*1", "Q0,0", "0=stone*1 90=stone*64"
    PIC "0=stone*1", "P0,0 P0,0", "0=stone*1 90=stone*2"
    PIC "0=stone*1 90=stone*64", "P0,0", "0=stone*1 90=stone*64"
    PIC "0=stone*1 90=stone*2", "P0,1", "0=stone*1 90=stone*1"
    PIC "0=stone*1 90=stone*1", "P0,1", "0=stone*1"
    PIC "0=stone*1", "S0,40", "0=stone*1 91=stone*64"
    PIC "0=stone*1", "S0,3", "0=stone*1 48=stone*64"
    PIC "0=stone*1", "T0,1", "0=stone*1", "stone*64 "
    PIC "0=stone*1", "T0,0", "0=stone*1", "stone*1 "
    PIC "0=stone*1", "C0,2", "0=stone*1 90=stone*64"
    PIC "0=stone*1 90=dirt*5", "P0,0", "0=stone*1"
    PIC "0=stone*1 90=dirt*5", "P0,1", "0=stone*1 90=dirt*4"
    PIC "0=stone*1 90=dirt*5", "P1,0", "0=stone*1"
    .quad 0

; Layout: kind, rows, slots in all; then runs: first slot, columns, rows, x, y, home (0 inventory, 1
; container, 2 grid), first stack there, slot kind, argument. A kind of -1 ends the table.
.macro MENU kind, rows, n
    .long \kind, \rows, \n
.endm
.macro RUN at, cols, rows, x, y, home, first, kind=SLK_NORMAL, arg=0
    .long \at, \cols, \rows, \x, \y, \home, \first, \kind, \arg
.endm
.macro PLAYER at, y
    RUN \at, 9, 3, 8, \y, 0, 9
    RUN \at+27, 9, 1, 8, \y+58, 0, 0
    .long -1
.endm
layouts:
    MENU MK_INVENTORY, 0, 46
    RUN 0, 1, 1, 154, 28, 2, 0, SLK_RESULT
    RUN 1, 2, 2, 98, 18, 2, 1
    RUN 5, 1, 1, 8, 8, 0, 39, SLK_ARMOR, 4
    RUN 6, 1, 1, 8, 26, 0, 38, SLK_ARMOR, 3
    RUN 7, 1, 1, 8, 44, 0, 37, SLK_ARMOR, 2
    RUN 8, 1, 1, 8, 62, 0, 36, SLK_ARMOR, 1
    RUN 45, 1, 1, 77, 62, 0, 40, SLK_OFFHAND
    PLAYER 9, 84
    MENU MK_CRAFTING, 0, 46
    RUN 0, 1, 1, 124, 35, 2, 0, SLK_RESULT
    RUN 1, 3, 3, 30, 17, 2, 1
    PLAYER 10, 84
.macro CHESTS rows, y
    MENU MK_CHEST, \rows, 36+9*\rows
    RUN 0, 9, \rows, 8, 18, 1, 0
    PLAYER 9*\rows, \y
.endm
    CHESTS 1, 49
    CHESTS 2, 67
    CHESTS 3, 85
    CHESTS 4, 103
    CHESTS 5, 121
    CHESTS 6, 139
.irp k, MK_FURNACE, MK_BLAST, MK_SMOKER
    MENU \k, 0, 39
    RUN 0, 1, 1, 56, 17, 1, 0
    RUN 1, 1, 1, 56, 53, 1, 1, SLK_FUEL
    RUN 2, 1, 1, 116, 35, 1, 2, SLK_FURNACE_OUT
    PLAYER 3, 84
.endr
    MENU MK_DISPENSER, 0, 45
    RUN 0, 3, 3, 62, 17, 1, 0
    PLAYER 9, 84
    MENU MK_HOPPER, 0, 41
    RUN 0, 5, 1, 44, 20, 1, 0
    PLAYER 5, 51
    MENU MK_SHULKER, 0, 63
    RUN 0, 9, 3, 8, 18, 1, 0, SLK_NORMAL, 1
    PLAYER 27, 84
    MENU MK_CREATIVE, 0, 54
    RUN 45, 9, 1, 9, 112, 0, 0
    .long -1
    .long -1

.text
; drop(const SK*, ctx): notes the stack as text and in the tally
drop:
    ENTER
    mov x19, x0
    ldp w9, w10, [x19]
    ADR x11, dropped
    ldr w12, [x11, w9, uxtw #2]
    add w12, w12, w10
    cmp w9, #NIDS
    b.hs 1f
    str w12, [x11, w9, uxtw #2]
1:  ADR x20, dropend
    ldr x0, [x20]
    cbz x0, 2f
    mov x1, x19
    bl _ts_print
    mov w9, #' '
    strb w9, [x0], #1
    strb wzr, [x0]
    str x0, [x20]
2:  LEAVE

; slot(MN*, w1): slots by number, 90 carried, 91 offhand unless the menu shows it
slot:
    cmp w1, #90
    b.eq 1f
    b.hi 2f
    ldr w9, [x0, #MN_NSLOTS]
    cmp w1, w9
    b.hs 3f
    add x0, x0, w1, uxtw #4
    ldr x0, [x0, #MN_SLOTS+MS_STACK]
    ret
1:  add x0, x0, #MN_CARRIED
    ret
2:  ldr w9, [x0, #MN_KIND]
    cbz w9, 3f
    ldr x0, [x0, #MN_INV]
    add x0, x0, #40*SK_SIZE
    ret
3:  ADR x0, none
    ret

; ivslot(IV*, w1)
ivslot:
    add x0, x0, x1, lsl #5
    ret

; open(w0 kind, w1 rows, w2 creative): the menu over empty containers. More than 3 rows take two chests.
open:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, #0                     ; stacks in the container
    cmp w19, #MK_CHEST
    b.ne 1f
    mov w9, #9
    mul w22, w20, w9
1:  sub w9, w19, #MK_FURNACE
    cmp w9, #2
    mov w10, #3
    csel w22, w10, w22, ls
    cmp w19, #MK_DISPENSER
    mov w10, #9
    csel w22, w10, w22, eq
    cmp w19, #MK_HOPPER
    mov w10, #5
    csel w22, w10, w22, eq
    cmp w19, #MK_SHULKER
    mov w10, #27
    csel w22, w10, w22, eq
    ADR x23, be
    ADR x24, be2
    str wzr, [x24, #BE_NITEMS]
    str wzr, [x24, #BE_FLAGS]
    str wzr, [x23, #BE_FLAGS]
    subs w9, w22, #27
    b.le 2f
    mov w10, #27                    ; two halves
    str w10, [x23, #BE_NITEMS]
    str w9, [x24, #BE_NITEMS]
    ADR x0, mn
    ADR x1, iv
    mov x2, x23
    mov x3, x24
    mov x4, #0
    CKCALL _menu_open_pair
    b 3f
2:  str w22, [x23, #BE_NITEMS]
    ADR x0, mn
    mov w1, w19
    ADR x2, iv
    cmp w22, #0
    csel x3, x23, xzr, ne
    mov x4, #0
    CKCALL _menu_open
3:  CHECK "menu opens", x19
    ADR x0, mn
    str w21, [x0, #MN_FLAGS]
    ADR x1, drop
    mov x2, #0
    CKCALL _menu_set_drop
    ADR x9, drops
    strb wzr, [x9]
    ADR x10, dropend
    str x9, [x10]
    LEAVE

; close(): closes the menu, then empties the containers
close:
    ENTER
    ADR x0, mn
    ADR x1, drop
    mov x2, #0
    CKCALL _menu_close
wipe:
    ADR x19, iv
    mov w20, #IV_N
1:  mov x0, x19
    bl _item_clear
    add x19, x19, #SK_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x19, be+BE_ITEMS
    ADR x21, be2+BE_ITEMS
    mov w20, #54
2:  mov x0, x19
    bl _item_clear
    mov x0, x21
    bl _item_clear
    add x19, x19, #SK_SIZE
    add x21, x21, #SK_SIZE
    subs w20, w20, #1
    b.ne 2b
    LEAVE

; clicks(cstr) -> what the last one returned
clicks:
    ENTER 32
    mov x19, x0
    mov w20, #0
1:  ldrb w21, [x19]
    cbz w21, 9f
    add x19, x19, #1
    cmp w21, #' '
    b.eq 1b
    mov x0, x19
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w22, w0
    ldr x0, [sp]
    add x0, x0, #1                  ; ","
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w23, w0
    ldr x19, [sp]
    cmp w21, #'M'
    b.eq 3f
    CSTR x0, "PQSCTDA"
    mov x24, x0
    mov w1, w21
    bl _strchr
    sub x3, x0, x24
    ADR x0, mn
    mov w1, w22
    mov w2, w23
    CKCALL _menu_click
    mov w20, w0
    b 1b
3:  ADR x0, mn
    mov w1, w23
    bl slot
    mov x2, x0
    ADR x0, mn
    mov w1, w22
    CKCALL _menu_quick_move_all
    mov w20, w0
    b 1b
9:  mov w0, w20
    LEAVE

test_cases:
    ENTER
    ADR x19, cases
    mov w20, #0
1:  ldr x9, [x19]
    cbz x9, 9f
    ldp w0, w1, [x19, #32]
    ldr w2, [x19, #40]
    bl open
    ADR x0, mn
    ADR x1, slot
    ldr x2, [x19]
    bl _ts_load
    ADR x0, mn
    CKCALL _menu_changed
    ldr x0, [x19, #8]
    bl clicks
    mov w21, w0
    ldr w9, [x19, #44]
    cmn w9, #2
    b.eq 2f
    cmp w21, w9
    cset w0, eq
    CHECK "what the last click returns", x20
2:  ADR x0, text
    ADR x1, mn
    ADR x2, slot
    mov w3, #92
    bl _ts_dump
    ADR x0, text
    ldr x1, [x19, #16]
    CSTR x2, "slots after the clicks"
    mov w3, w20
    bl _ts_check
    ADR x0, drops
    ldr x1, [x19, #24]
    CSTR x2, "dropped stacks"
    mov w3, w20
    bl _ts_check
    bl close
    add x19, x19, #48
    add w20, w20, #1
    b 1b
9:  LEAVE

test_layout:
    ENTER
    ADR x19, layouts
1:  ldp w20, w21, [x19]
    tbnz w20, #31, 9f
    ldr w22, [x19, #8]
    add x19, x19, #12
    mov w0, w20
    mov w1, w21
    mov w2, #0
    bl open
    ADR x23, mn
    ldr w9, [x23, #MN_NSLOTS]
    cmp w9, w22
    cset w0, eq
    CHECK "slot count", x20
2:  ldr w24, [x19], #4              ; slot
    tbnz w24, #31, 5f
    mov w25, #0                     ; number in the run
3:  ldp w9, w10, [x19]              ; columns, rows
    mul w11, w9, w10
    cmp w25, w11
    b.hs 4f
    udiv w12, w25, w9
    msub w13, w12, w9, w25
    mov w14, #18
    ldp w15, w16, [x19, #8]
    madd w13, w13, w14, w15         ; x
    madd w12, w12, w14, w16         ; y
    add w9, w24, w25
    add x9, x23, w9, uxtw #4
    add x9, x9, #MN_SLOTS
    ldrsh w10, [x9, #MS_X]
    ldrsh w11, [x9, #MS_Y]
    cmp w10, w13
    ccmp w11, w12, #0, eq
    ldrb w10, [x9, #MS_KIND]
    ldrb w11, [x9, #MS_ARG]
    ldp w12, w13, [x19, #24]
    ccmp w10, w12, #0, eq
    ccmp w11, w13, #0, eq
    ldp w10, w11, [x19, #16]        ; home, first stack
    add w11, w11, w25
    ADR x12, iv
    ADR x13, be+BE_ITEMS
    add x14, x23, #MN_CRAFT
    ADR x15, be2
    sub x15, x15, #27*SK_SIZE-BE_ITEMS
    ldr x9, [x9, #MS_STACK]
    cset w16, eq
    cmp w11, #27
    csel x13, x15, x13, hs
    cmp w10, #1
    csel x12, x13, x12, eq
    csel x12, x14, x12, hi
    add x12, x12, x11, lsl #5
    cmp x9, x12
    cset w0, eq
    and w0, w0, w16
    add w26, w24, w25
    mov w9, #1000
    madd w26, w20, w9, w26
    CHECK "slot position, kind and stack (kind * 1000 + slot)", x26
    add w25, w25, #1
    b 3b
4:  add x19, x19, #32
    b 2b
5:  bl close
    b 1b
9:  ; the creative screen's survival tab: creative_screen.rs
    mov w0, #MK_INVENTORY
    mov w1, #0
    mov w2, #1
    bl open
    ADR x0, mn
    CKCALL _menu_creative_layout
    ADR x19, tab
    ADR x20, mn
10: ldp w9, w10, [x19]
    tbnz w9, #31, 11f
    ldr w11, [x19, #8]
    add x19, x19, #12
    mov w21, w9
    add x9, x20, w9, uxtw #4
    add x9, x9, #MN_SLOTS
    ldrsh w12, [x9, #MS_X]
    ldrsh w13, [x9, #MS_Y]
    cmp w12, w10
    ccmp w13, w11, #0, eq
    cset w0, eq
    CHECK "survival tab position", x21
    b 10b
11: bl close
    ; no such menus
    ADR x0, mn
    mov w1, #MK_CHEST
    ADR x2, iv
    mov x3, #0
    mov x4, #0
    CKCALL _menu_open
    cmp w0, #0
    cset w0, eq
    CHECK "a chest without a container does not open", xzr
    ADR x0, mn
    mov w1, #12
    ADR x2, iv
    ADR x3, be
    mov x4, #0
    CKCALL _menu_open
    cmp w0, #0
    cset w0, eq
    CHECK "an unknown kind does not open", xzr
    LEAVE
.section __DATA,__data
.p2align 2
tab:                                ; slot, x, y
    .long 0, -2000, -2000, 4, -2000, -2000, 5, 54, 6, 6, 54, 33, 7, 108, 6, 8, 108, 33
    .long 9, 9, 54, 17, 153, 54, 18, 9, 72, 35, 153, 90, 36, 9, 112, 44, 153, 112, 45, 35, 20, -1, 0
.text

; put(cstr slots): loads stacks into the open menu
put:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    ADR x0, mn
    ADR x1, slot
    bl _ts_load
    ldp x29, x30, [sp], #16
    ret

.macro TAKES at, stack, want
    ADR x0, sa
    CSTR x1, "\stack"
    bl _ts_parse
    ADR x0, mn
    mov w1, #\at
    ADR x2, sa
    CKCALL _menu_takes_one
    cmp w0, #\want
    cset w0, eq
    mov w20, #\at
    CHECK "takes one: \stack", x20
.endm
.macro ACCEPTS at, type, slots, want
    ADR x0, mn
    mov x9, #1
    lsl x9, x9, #\slots
    sub x9, x9, #1
    stp xzr, x9, [x0, #MN_DRAGMASK] ; any slots, only their number counts
    mov w1, #\at
    mov w2, #\type
    CKCALL _menu_drag_accepts
    cmp w0, #\want
    cset w0, eq
    mov w20, #\at
    CHECK "a drag takes the slot", x20
.endm
.macro SHOWS at, want
    ADR x9, preview
    ldr w9, [x9, #4*\at]
    MOV32 w10, \want
    cmp w9, w10
    cset w0, eq
    mov w20, #\at
    CHECK "drag preview", x20
.endm

test_screen:
    ENTER 32
    ; H takes_one_follows_the_slots_rules
    mov w0, #MK_FURNACE
    mov w1, #0
    mov w2, #0
    bl open
    TAKES 0, "cobblestone*1", 1
    TAKES 1, "coal*1", 1
    TAKES 1, "cobblestone*1", 0
    TAKES 2, "coal*1", 0
    CSTR x0, "1=bucket*1"
    bl put
    TAKES 1, "bucket*1", 0
    CSTR x0, "1=coal*1"
    bl put
    TAKES 1, "bucket*1", 0
    TAKES 1, "coal*1", 1
    ; what a furnace's output gave, for its experience: quick move, number key and click
    CSTR x0, "2=iron_ingot*5"
    bl put
    CSTR x0, "Q2,0"
    bl clicks
    CSTR x0, "2=iron_ingot*7"
    bl put
    CSTR x0, "S2,3 T34,0"
    bl clicks
    CSTR x0, "2=iron_ingot*8"
    bl put
    CSTR x0, "P2,1"
    bl clicks
    ADR x0, mn
    CKCALL _menu_taken
    cmp w0, #5+7+4
    cset w0, eq
    CHECK "items taken from the output", xzr
    ADR x0, mn
    CKCALL _menu_taken
    cmp w0, #0
    cset w0, eq
    CHECK "the count starts again", xzr
    ADR x9, be
    ldr w0, [x9, #BE_FLAGS]
    and w0, w0, #1
    CHECK "the furnace is marked changed", xzr
    ; the furnace's progress
    ADR x9, be
    mov w10, #11
    mov w11, #22
    stp w10, w11, [x9, #BE_DATA]
    mov w10, #33
    mov w11, #44
    stp w10, w11, [x9, #BE_DATA+8]
    ADR x0, mn
    CKCALL _menu_changed
    ADR x9, mn
    ldp w10, w11, [x9, #MN_DATA]
    ldp w12, w13, [x9, #MN_DATA+8]
    cmp w10, #11
    ccmp w11, #22, #0, eq
    mov w14, #33
    ccmp w12, w14, #0, eq
    mov w14, #44
    ccmp w13, w14, #0, eq
    cset w0, eq
    CHECK "furnace progress reaches the menu", xzr
    bl close
    ; the second half of a double chest is marked, not the first
    mov w0, #MK_CHEST
    mov w1, #6
    mov w2, #0
    bl open
    CSTR x0, "90=stone*5"
    bl put
    CSTR x0, "P30,0"
    bl clicks
    ADR x9, be
    ldr w10, [x9, #BE_FLAGS]
    ADR x9, be2
    ldr w11, [x9, #BE_FLAGS]
    cmp w10, #0
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "the right half of a double chest is marked changed", xzr
    bl close
    ; H a_quick_craft_drag_previews_each_slot_and_the_rest_in_hand
    mov w0, #MK_INVENTORY
    mov w1, #0
    mov w2, #1
    bl open
    CSTR x0, "10=stone*60 11=dirt*1 90=stone*20"
    bl put
    ACCEPTS 9, 0, 0, 1
    ACCEPTS 10, 0, 1, 1
    ACCEPTS 11, 0, 1, 0
    ACCEPTS 0, 0, 1, 0
    ACCEPTS 5, 0, 1, 0
    ACCEPTS 12, 1, 20, 0
    ACCEPTS 12, 1, 19, 1
    ACCEPTS 12, 2, 20, 1
    ACCEPTS 46, 0, 0, 0
    ADR x0, mn
    stp xzr, xzr, [x0, #MN_DRAGMASK]
    mov w1, #0
    mov x9, #1<<9
    stp x9, xzr, [sp]
    mov x2, sp
    ADR x3, preview
    CKCALL _menu_drag_preview
    cmn w0, #1
    cset w0, eq
    CHECK "one slot shows no preview", xzr
    ADR x0, mn
    mov w1, #0
    mov x9, #1<<9 | 1<<10
    orr x9, x9, #1<<12
    stp x9, xzr, [sp]
    mov x2, sp
    ADR x3, preview
    CKCALL _menu_drag_preview
    cmp w0, #4
    cset w0, eq
    CHECK "left in hand after a left drag", xzr
    SHOWS 9, 6
    SHOWS 10, 65536+64
    SHOWS 11, 0xffffffff
    SHOWS 12, 6
    ADR x0, mn
    mov w1, #1
    mov x9, #1<<9 | 1<<10
    stp x9, xzr, [sp]
    mov x2, sp
    ADR x3, preview
    CKCALL _menu_drag_preview
    cmp w0, #18
    cset w0, eq
    CHECK "left in hand after a right drag", xzr
    SHOWS 9, 1
    SHOWS 10, 61
    bl close
    LEAVE

.macro CLOSES setup, inv, drop, creative=0
    mov w0, #MK_CRAFTING
    mov w1, #0
    mov w2, #\creative
    bl open
    CSTR x0, "\setup"
    bl put
    ADR x0, mn
    ADR x1, drop
    mov x2, #0
    CKCALL _menu_close
    ADR x0, text
    ADR x1, iv
    ADR x2, ivslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    CSTR x1, "\inv"
    CSTR x2, "inventory after closing"
    mov w3, #0
    bl _ts_check
    ADR x0, drops
    CSTR x1, "\drop"
    CSTR x2, "dropped on closing"
    mov w3, #0
    bl _ts_check
    bl close
.endm
test_close:
    ENTER
    CLOSES "1=stone*5 9=dirt*2 90=coal*3", "0=coal*3 1=stone*5 2=dirt*2", ""
    CLOSES "1=stone*5 9=dirt*2 90=coal*3 10-45=cobblestone*64", "0-35=cobblestone*64", "coal*3 stone*5 dirt*2 "
    CLOSES "1=stone*5 9=dirt*2 90=coal*3 10-45=cobblestone*64", "0-35=cobblestone*64", "coal*3 stone*5 dirt*2 ", 1
    CLOSES "1=stone*5 90=stone*3 10=stone*60 11-45=cobblestone*64", "0-8=cobblestone*64 9=stone*64 10-35=cobblestone*64", "stone*4 "
    LEAVE

.ifndef REAL
; ---------------------------------------------------------------- random clicks

; rnd(w0 n) -> 0..n-1
rnd:
    ADR x9, seed
    ldr x10, [x9]
    eor x10, x10, x10, lsl #13
    eor x10, x10, x10, lsr #7
    eor x10, x10, x10, lsl #17
    str x10, [x9]
    lsr x10, x10, #16
    udiv w11, w10, w0
    msub w0, w11, w0, w10
    ret

; some(SK*): sometimes a random stack
some:
    ENTER
    mov x19, x0
    mov w0, #20
    bl rnd
    ADR x9, empty
    ldr w9, [x9]
    cmp w0, w9
    b.lo 9f
    mov w0, #20
    bl rnd
    cmp w0, #4
    b.hs 1f
    mov w0, #NPROTO                 ; one with components: a copy, so all share one blob
    bl rnd
    ADR x1, protos
    add x1, x1, x0, lsl #5
    mov x0, x19
    bl _item_copy
    b 2f
1:  CSTR x0, "minecraft:potato"     ; the last item of the stub
    bl _item_find
    bl rnd
    add w1, w0, #1
    mov x0, x19
    mov w2, #1
    bl _item_set
    mov x0, x19
    bl _item_maxdmg
    cbz w0, 2f
    bl rnd
    str w0, [x19, #SK_DAMAGE]
2:  mov x0, x19
    bl _item_max
    bl rnd
    add w0, w0, #1
    str w0, [x19, #SK_COUNT]
9:  LEAVE

; tally(i32 *out): every item outside the result slot and the picker, and the blobs in refs[]
tally:
    ENTER
    mov x19, x0
    mov x1, #NIDS*4
    bl _bzero
    ADR x0, refs
    mov x1, #NPROTO*4
    bl _bzero
    ADR x0, iv
    mov w1, #IV_N
    bl Lrun
    ADR x9, be
    add x0, x9, #BE_ITEMS
    ldr w1, [x9, #BE_NITEMS]
    bl Lrun
    ADR x9, be2
    add x0, x9, #BE_ITEMS
    ldr w1, [x9, #BE_NITEMS]
    bl Lrun
    ADR x20, mn
    add x0, x20, #MN_CARRIED
    mov w1, #1
    bl Lrun
    add x0, x20, #MN_CRAFT+SK_SIZE
    mov w1, #9
    bl Lrun
    LEAVE
Lrun:
    cbz w1, 4f
1:  ldp w9, w10, [x0]
    cmp w10, #0
    b.le 3f
    ldr w11, [x19, w9, uxtw #2]
    add w11, w11, w10
    str w11, [x19, w9, uxtw #2]
    ldr x9, [x0, #SK_COMP]
    cbz x9, 3f
    ADR x10, protos
    ADR x11, refs
    mov w12, #NPROTO
2:  ldr x13, [x10, #SK_COMP]
    ldr w14, [x11]
    cmp x13, x9
    cinc w14, w14, eq
    str w14, [x11], #4
    add x10, x10, #SK_SIZE
    subs w12, w12, #1
    b.ne 2b
3:  add x0, x0, #SK_SIZE
    subs w1, w1, #1
    b.ne 1b
4:  ret

; limits() -> 1 if no slot holds too much, and no stack is half empty
limits:
    ENTER
    ADR x19, mn
    mov w20, #0
1:  ldr w9, [x19, #MN_NSLOTS]
    cmp w20, w9
    b.hi 8f
    mov w22, #0
    add x21, x19, #MN_CARRIED       ; the last one: the carried stack
    b.eq 2f
    add x9, x19, w20, uxtw #4
    ldr x21, [x9, #MN_SLOTS+MS_STACK]
    ldrb w22, [x9, #MN_SLOTS+MS_KIND]
2:  ldp w9, w10, [x21]
    tbnz w10, #31, 7f
    cbz w10, 3f
    cbz w9, 7f
    mov x0, x21
    bl _item_max
    cmp w22, #SLK_ARMOR
    csinc w0, w0, wzr, ne
    ldr w10, [x21, #SK_COUNT]
    cmp w10, w0
    b.gt 7f
3:  add w20, w20, #1
    b 1b
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  LEAVE

; conserved() -> 1 if everything there was is somewhere: now + dropped - crafted == before
conserved:
    ENTER
    ADR x0, now
    bl tally
    ADR x9, now
    ADR x10, dropped
    ADR x11, _ts_ledger
    ADR x12, before
    mov w13, #NIDS
    mov w0, #1
1:  ldr w14, [x9], #4
    ldr w15, [x10], #4
    add w14, w14, w15
    ldr w15, [x11], #4
    sub w14, w14, w15
    ldr w15, [x12], #4
    cmp w14, w15
    csel w0, w0, wzr, eq
    subs w13, w13, #1
    b.ne 1b
    LEAVE

; owned() -> 1 if every shared blob has as many references as stacks, after a tally
owned:
    ADR x9, protos
    ADR x10, refs
    mov w11, #NPROTO
    mov w0, #1
1:  ldr x12, [x9, #SK_COMP]
    ldr w12, [x12, #CM_REFS]
    ldr w13, [x10], #4
    add w13, w13, #1                ; the prototype's own
    add x9, x9, #SK_SIZE
    cmp w12, w13
    csel w0, w0, wzr, eq
    subs w11, w11, #1
    b.ne 1b
    ret

; act(): one random click, as a screen or a hostile client would send it
act:
    ENTER
    ADR x19, mn
    ldr w0, [x19, #MN_NSLOTS]
    add w0, w0, #1                  ; now and then a slot that does not exist
    bl rnd
    mov w20, w0
    mov w0, #12
    bl rnd
    cmp w0, #0
    mov w9, #-999
    csel w20, w9, w20, eq
    cmp w0, #2                      ; the crafting result, or the first slot, more often
    csel w20, wzr, w20, eq
    ldr w9, [x19, #MN_DRAG]
    ands w9, w9, #3
    b.eq 2f
    mov w0, #8                      ; a drag goes on, most of the time
    bl rnd
    cbz w0, 2f
    ldr w9, [x19, #MN_DRAG]
    and w9, w9, #12
    cmp w0, #2
    cinc w2, w9, hs
    cset w10, lo
    add w2, w2, w10, lsl #1
    mov w3, #CK_QUICK_CRAFT
    b 8f
2:  mov w0, #16
    bl rnd
    cmp w0, #15
    b.eq 7f
    adr x9, 3f
    ldrb w22, [x9, w0, uxtw]
    mov w21, #2
    cmp w22, #CK_SWAP
    b.ne 4f
    mov w21, #11
4:  mov w0, w21
    bl rnd
    mov w2, w0
    cmp w22, #CK_SWAP
    b.ne 5f
    cmp w0, #10
    mov w9, #40
    csel w2, w9, w0, eq
5:  cmp w22, #CK_QUICK_CRAFT
    b.ne 6f
    mov w0, #3
    bl rnd
    lsl w2, w0, #2
6:  mov w3, w22
    b 8f
3:  .byte CK_PICKUP, CK_PICKUP, CK_PICKUP, CK_PICKUP, CK_QUICK_MOVE, CK_QUICK_MOVE, CK_QUICK_MOVE, CK_SWAP
    .byte CK_SWAP, CK_CLONE, CK_THROW, CK_QUICK_CRAFT, CK_QUICK_CRAFT, CK_QUICK_CRAFT, CK_PICKUP_ALL, 0
7:  ldr w9, [x19, #MN_NSLOTS]
    cmp w20, w9
    b.hs 9f
    mov x0, x19
    mov w1, w20
    bl slot
    mov x2, x0
    mov x0, x19
    mov w1, w20
    CKCALL _menu_quick_move_all
    b 9f
8:  mov x0, x19
    mov w1, w20
    CKCALL _menu_click
    tbnz w0, #31, 9f
    ADR x9, crafted
    ldr w10, [x9]
    ubfx w0, w0, #3, #1             ; MF_CRAFTED
    add w10, w10, w0
    str w10, [x9]
9:  LEAVE

.set MENUS, 4000
.set CLICKS, 25
.section __DATA,__data
.p2align 3
mats:                               ; what the stub's recipes need
    S "oak_log*1"
    S ""
    S "oak_planks*1"
    S "oak_planks*1"
    S "test_tool*1"
    S ""
    S "water_bucket*1+k"
    S "dirt*1"
    S "test_catalyst*1"
    S "dirt*1"
.text
; grid(): lays out a random recipe in the open menu's grid
grid:
    ENTER
    ADR x19, mn
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_INVENTORY
    mov w20, #9
    mov w10, #4
    csel w20, w10, w20, eq
    ccmp w9, #MK_CRAFTING, #4, ne
    b.ne 9f
    mov w0, #5
    bl rnd
    ADR x21, mats
    add x21, x21, w0, uxtw #4
    mov w0, w20
    bl rnd
    add w22, w0, #1                 ; its cells: this one and the next
    mov w23, #2
1:  ldr x1, [x21], #8
    ldrb w9, [x1]
    cbz w9, 2f
    add x24, x19, #MN_CRAFT
    add x24, x24, x22, lsl #5
    mov x0, x24
    bl _ts_parse
    ldr x9, [x24, #SK_COMP]
    cbz x9, 11f
    ADR x1, protos + 3*SK_SIZE      ; the shared blob
    mov x0, x24
    bl _item_copy
11: mov x0, x24
    bl _item_max
    bl rnd
    add w0, w0, #1
    str w0, [x24, #SK_COUNT]
2:  add w22, w22, #1
    cmp w22, w20
    csinc w22, w22, wzr, ls
    subs w23, w23, #1
    b.ne 1b
9:  LEAVE

; random(w0 creative): 4000 menus with 25 clicks each
random:
    ENTER
    mov w19, w0
    mov w20, #0
1:  mov w0, #12
    bl rnd
    mov w1, #0
    cmp w0, #10
    b.lo 2f
    mov w0, #MK_CHEST               ; chests more often
2:  cmp w0, #9
    b.ne 3f
    mov w0, #MK_SHULKER
    cbz w19, 3f
    mov w0, #MK_CREATIVE
3:  mov w21, w0
    cmp w21, #MK_CHEST
    b.ne 4f
    mov w0, #6
    bl rnd
    add w1, w0, #1
4:  mov w0, w21
    mov w2, w19
    bl open
    ADR x9, dropend                 ; no text of the drops
    str xzr, [x9]
    ADR x0, dropped
    mov x1, #NIDS*4
    bl _bzero
    ADR x0, _ts_ledger
    mov x1, #NIDS*4
    bl _bzero
    mov w0, #12                     ; from full to half empty
    bl rnd
    ADR x9, empty
    str w0, [x9]
    ADR x23, mn                     ; fill
    mov w22, #0
5:  ldr w9, [x23, #MN_NSLOTS]
    cmp w22, w9
    b.hs 6f
    add x24, x23, w22, uxtw #4
    add x24, x24, #MN_SLOTS
    ldrb w25, [x24, #MS_KIND]
    ldr x24, [x24, #MS_STACK]
    cmp w25, #SLK_RESULT
    b.eq 51f
    sub x9, x24, x23                ; the grid gets a recipe instead
    cmp x9, #MN_SIZE
    b.lo 51f
    mov x0, x24
    bl some
    cmp w25, #SLK_ARMOR
    mov w9, #SLK_FUEL
    ccmp w25, w9, #4, ne
    b.ne 51f
    ldr w9, [x24, #SK_COUNT]        ; one at most
    cmp w9, #1
    csinc w9, w9, wzr, le
    str w9, [x24, #SK_COUNT]
51: add w22, w22, #1
    b 5b
6:  bl grid
    mov x0, x23
    bl _menu_changed
    ADR x0, before
    bl tally
    mov w22, #0
7:  bl act
    bl limits
    CHECK "stack limits hold (menu number)", x20
    cbnz w19, 71f
    bl conserved
    CHECK "nothing made or lost (menu number)", x20
    b 72f
71: ADR x0, now
    bl tally
72: ldr w9, [x23, #MN_KIND]
    ldr w10, [x23, #MN_FLAGS]
    cmp w9, #MK_CREATIVE            ; the picker's own stacks hold blobs too
    b.eq 73f
    bl owned
    CHECK "references match the stacks (menu number)", x20
73: add w22, w22, #1
    cmp w22, #CLICKS
    b.lo 7b
    ADR x0, mn
    ADR x1, drop
    mov x2, #0
    CKCALL _menu_close
    cbnz w19, 8f
    bl conserved
    CHECK "closing loses nothing (menu number)", x20
8:  ADR x0, now
    bl tally
    bl owned
    CHECK "closing gives references back (menu number)", x20
    bl wipe_all
    add w20, w20, #1
    cmp w20, #MENUS
    b.lo 1b
    LEAVE
wipe_all:
    ENTER
    b wipe
test_random:
    ENTER
    MOV64 x9, 0x2545f4914f6cdd1d
    ADR x10, seed
    str x9, [x10]
.macro PROTO i, text
    ADR x0, protos + \i*SK_SIZE
    CSTR x1, "\text"
    bl _ts_parse
.endm
    PROTO 0, "stone*1+h"
    PROTO 1, "potion*1+j"
    PROTO 2, "iron_helmet*1+g"
    PROTO 3, "water_bucket*1+k"
    mov w0, #0
    bl random
    mov w0, #1
    bl random
    ADR x9, crafted
    ldr w9, [x9]
    cmp w9, #400
    cset w0, hs
    CHECK "random clicks craft often enough to matter", x9
    LEAVE
.else
; ---------------------------------------------------------------- Horizon's own clicks
; build/fixtures2/menu_clicks.bin, laid out in docs/oracle/menu.md
.set FX_SIZE, 12928
.set FX_CLICKS, 32
.set FX_DROPS, 160
.set FX_STATES, 416
.set FX_STATE, 736
.zerofill __DATA,__bss,want,SK_SIZE,4
.zerofill __DATA,__bss,variants,4*SK_SIZE,4
.zerofill __DATA,__bss,fxdrops,16,3         ; stacks, total, first item

; fxdrop(const SK*, ctx)
fxdrop:
    ADR x9, fxdrops
    ldp w10, w11, [x9]
    ldp w12, w13, [x0]
    cbnz w10, 1f
    str w12, [x9, #8]
1:  add w10, w10, #1
    add w11, w11, w13
    stp w10, w11, [x9]
    ret

; expect(const u16 stack[4]): makes `want` of a fixture's stack
expect:
    ENTER
    mov x19, x0
    ADR x20, want
    ldrh w9, [x19, #6]
    ADR x1, variants
    cmp w9, #4
    csel w9, w9, wzr, lo
    add x1, x1, x9, lsl #5
    mov x0, x20
    bl _item_copy
    ldrh w9, [x19]
    ldrh w10, [x19, #2]
    ldrh w11, [x19, #4]
    stp w9, w10, [x20, #SK_ITEM]
    str w11, [x20, #SK_DAMAGE]
    mov x0, x20
    bl _item_tidy
    LEAVE

test_random:
    ENTER 32
    CSTR x0, "MENU_CLICKS"          ; another file, to try the reader
    bl _getenv
    cbnz x0, 11f
    CSTR x0, "build/fixtures2/menu_clicks.bin"
11: mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP menu clicks: no build/fixtures2/menu_clicks.bin\n"
    bl _printf
    b 99f
1:  mov x19, x0
    ldr x9, [sp]
    mov w10, #FX_SIZE
    udiv x20, x9, x10
    msub x9, x20, x10, x9
    cmp x9, #0
    cset w0, eq
    CHECK "fixture size", x9
.macro VARIANT i, text
    ADR x0, variants + \i*SK_SIZE
    CSTR x1, "\text"
    bl _ts_parse
.endm
    VARIANT 1, "stone*1+h"
    VARIANT 2, "stone*1+g"
    VARIANT 3, "stone*1+j"
    mov w21, #0
2:  cmp w21, w20
    b.hs 90f
    ldp w0, w1, [x19]
    ldr w2, [x19, #8]
    bl open
    ADR x0, mn
    ADR x1, fxdrop
    mov x2, #0
    bl _menu_set_drop
    ADR x22, mn
    ldr w9, [x22, #MN_NSLOTS]
    ldr w10, [x19, #12]
    cmp w9, w10
    cset w0, eq
    CHECK "fixture slot count (record)", x21
    ADR x9, iv
    ldr w10, [x19, #16]
    str w10, [x9, #IV_SELECTED]
    mov w23, #0                     ; set the first state up
3:  add x9, x19, w23, uxtw #3
    add x0, x9, #FX_STATES
    bl expect
    mov x0, x22
    mov w1, w23
    bl slot
    ADR x9, none
    cmp x0, x9
    b.eq 31f
    ADR x1, want
    bl _item_copy
31: add w23, w23, #1
    cmp w23, #92
    b.lo 3b
    mov x0, x22
    bl _menu_changed
    mov w24, #0                     ; states
4:  mov w23, #0
    mov w25, #FX_STATE
    umull x25, w24, w25
    add x25, x25, x19
    add x25, x25, #FX_STATES
    mov w26, #1                     ; all as expected
5:  mov x0, x25
    bl expect
    mov x0, x22
    mov w1, w23
    bl slot
    mov x27, x0
    ldp w9, w10, [x0]
    ldr w12, [x0, #SK_DAMAGE]
    cmp w10, #0
    csel w9, w9, wzr, gt
    csel w10, w10, wzr, gt
    csel w12, w12, wzr, gt
    ldrh w11, [x25]
    cmp w9, w11
    ldrh w11, [x25, #2]
    ccmp w10, w11, #0, eq
    ldrh w11, [x25, #4]
    ccmp w12, w11, #0, eq
    csel w26, w26, wzr, eq
    cbz w10, 6f
    ldrh w11, [x25, #6]
    cmp w11, #4
    b.hs 6f
    mov x0, x27
    ADR x1, want
    bl _item_same
    and w26, w26, w0
6:  add x25, x25, #8
    add w23, w23, #1
    cmp w23, #92
    b.lo 5b
    mov w9, #100
    madd w28, w21, w9, w24
    mov w0, w26
    CHECK "Horizon's slots after a click (record * 100 + clicks)", x28
    cbz w26, 8f                     ; the rest of the record would only repeat it
    cmp w24, #16
    b.hs 8f
    ADR x9, fxdrops
    stp xzr, xzr, [x9]
    add x9, x19, w24, uxtw #3
    ldrsh w1, [x9, #FX_CLICKS]
    ldrsh w2, [x9, #FX_CLICKS+2]
    ldrsh w3, [x9, #FX_CLICKS+4]
    ldrsh w27, [x9, #FX_CLICKS+6]
    mov x0, x22
    CKCALL _menu_click
    asr w0, w0, #31
    cmp w0, w27
    add x9, x19, w24, uxtw #4
    ldp w10, w11, [x9, #FX_DROPS]
    ldr w12, [x9, #FX_DROPS+8]
    ADR x9, fxdrops
    ldp w13, w14, [x9]
    ldr w15, [x9, #8]
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    cset w0, eq
    CHECK "Horizon's drops and errors (record * 100 + clicks)", x28
    add w24, w24, #1
    b 4b
8:  bl close
    mov w9, #FX_SIZE
    add x19, x19, x9
    add w21, w21, #1
    b 2b
90: CSTR x0, "menu clicks: %d records\n"
    str x21, [sp]
    bl _printf
99: LEAVE
.endif

FN _main
    ENTER
.ifdef REAL
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP menu: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:
.endif
    bl _recipe_init
    bl _ts_init
    bl test_layout
    bl test_cases
    bl test_screen
    bl test_close
    bl test_random
    CSTR x0, "menu"
    bl _t_done
    LEAVE
