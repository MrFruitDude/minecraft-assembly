; work.s: the workstations' rules, through the menu as a player clicks them.
;   tools/t.sh work menu recipe item nbt json pack rng
; Needs the real pack. menu.s must have the station table (_menu_work); before build/patches/work.patch is in
; the tree, name the patched copy instead: ../build/t_work/b/src/menu
; Offers of the enchanting table are compared with vanilla itself: build/t_work/oracle/ench_out.txt holds what
; Horizon's VanillaEnchantingOracle.java printed for the player's own jar. SKIP without it.
; The level, the player and the sounds are stand-ins that write down what they are asked for.
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "advance.inc"
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,text,65536,4
.zerofill __DATA,__bss,log,16384,4
.zerofill __DATA,__bss,logend,8,3
.zerofill __DATA,__bss,plr,LR_SIZE,4     ; the player's random
.zerofill __DATA,__bss,xpseed,4,2
.zerofill __DATA,__bss,uisnd,16,2
.zerofill __DATA,__bss,shelves,4,2       ; how many of the places around the table have one
.zerofill __DATA,__bss,asked,4,2
.zerofill __DATA,__bss,namebuf,1024,2
.zerofill __DATA,__bss,here,4,2          ; the state of the station's block
.zerofill __DATA,__bss,shelfstate,4,2
.zerofill __DATA,__bss,wasblock,4,2
.zerofill __DATA,__bss,anvilstate,4,2
.zerofill __DATA,__bss,given,4,2         ; levels, all calls together
.zerofill __DATA,__bss,fell,4,2          ; items thrown, all calls together
.zerofill __DATA,__bss,stacks,8,3        ; menus.bin's stacks: SK[]
.zerofill __DATA,__bss,themaps,8,3
.zerofill __DATA,__bss,wrong,80,2        ; per kind {cases, cases that differ}
.set NV_SIZE, 48
.set NW_SIZE, 32
.set NI_SIZE, 32
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set MAXENCH, 64

.macro S text
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__data
    .quad Ls\@
.endm
; Stack text: item*count[/damage][#ench=level,...][$stored=level,...][~repair cost]['custom name'], names without
; "minecraft:".
; Actions: P Q S T D A slot,button as in t_menu; B button,0 a button of the station; V 0,0 notes MN_DATA 0-2.
; N'text' says a name; E 0,0 notes the player's level.
; want: slots after it (90 is the carried stack), then what happened.
.macro CASE kind, creative, level, seed, shelves, setup, actions, want, events=""
    S "\setup"
    S "\actions"
    S "\want"
    S "\events"
    .long \kind, \creative, \level, \seed, \shelves, 0
.endm
.set C_SIZE, 56
.section __DATA,__data
.p2align 3
cases:
.macro ENC setup, actions, want, events=""
    CASE MK_ENCHANT, 0, 30, 1, 15, "\setup", "\actions", "\want", "\events"
.endm
    ; what goes where
    ENC "2=lapis_lazuli*5", "Q2,0", "1=lapis_lazuli*5"
    ENC "2=diamond_sword*1", "Q2,0", "0=diamond_sword*1"
    ENC "2=book*5", "Q2,0", "0=book*1 2=book*4"
    ENC "2=book*5", "Q2,0 Q2,0", "0=book*1 2=book*4"
    ENC "0=book*1 2=dirt*3", "Q2,0", "0=book*1 2=dirt*3"
    ENC "2=dirt*3", "Q2,0", "0=dirt*1 2=dirt*2"
    ENC "0=book*1", "Q0,0", "37=book*1"
    ENC "1=lapis_lazuli*9", "Q1,0", "37=lapis_lazuli*9"
    ENC "90=book*7", "P0,0", "0=book*1 90=book*6"
    ENC "90=dirt*7", "P1,0", "90=dirt*7"
    ENC "90=lapis_lazuli*7", "P1,1", "1=lapis_lazuli*1 90=lapis_lazuli*6"
    ENC "29=lapis_lazuli*7 0=book*1", "S1,0", "0=book*1 1=lapis_lazuli*7"
    ; done, as vanilla itself does it (ench_out.txt, seed 1): advancements hear of the enchanted item
    ENC "0=book*1 1=lapis_lazuli*5", "B2,0", "0=enchanted_book*1$sharpness=3,thorns=2 1=lapis_lazuli*2", "levels-3 advanced enchanted_book block.enchantment_table.use "
    ENC "0=diamond_sword*1 1=lapis_lazuli*1", "B0,0", "0=diamond_sword*1#knockback=1,sharpness=1", "levels-1 advanced diamond_sword block.enchantment_table.use "
    ; buttons that do nothing: no lapis, no item, not enchantable, enchanted already, no such button
    ENC "0=book*1", "B0,0", "0=book*1", "no "
    ENC "1=lapis_lazuli*3", "B0,0", "1=lapis_lazuli*3", "no "
    ENC "0=dirt*1 1=lapis_lazuli*3", "V0,0 B0,0", "0=dirt*1 1=lapis_lazuli*3", "0,0,0 no "
    ENC "0=diamond_sword*1#unbreaking=1 1=lapis_lazuli*3", "V0,0 B0,0", "0=diamond_sword*1#unbreaking=1 1=lapis_lazuli*3", "0,0,0 no "
    ENC "0=book*1 1=lapis_lazuli*3", "B3,0", "0=book*1 1=lapis_lazuli*3", "no "
    CASE MK_ENCHANT, 0, 2, 1, 15, "0=book*1 1=lapis_lazuli*3", "B2,0", "0=book*1 1=lapis_lazuli*3", "no "
.macro ANV setup, actions, want, events="", level=30, creative=0
    CASE MK_ANVIL, \creative, \level, 1, 0, "\setup", "\actions", "\want", "\events"
.endm
    ; repair with material: a quarter of 1561 each, 390; two are enough for 700
    ANV "0=diamond_sword*1/700 1=diamond*5", "V0,0", "0=diamond_sword*1/700 1=diamond*5 2=diamond_sword*1~1", "2,0,0 "
    ANV "0=diamond_sword*1/700 1=diamond*5", "P2,0 E0,0", "1=diamond*3 90=diamond_sword*1~1", "levels-2 event1030 level28 "
    ANV "0=diamond_sword*1/700 1=diamond*5", "Q2,0", "1=diamond*3 38=diamond_sword*1~1", "levels-2 event1030 "
    ANV "0=diamond_sword*1/700 1=diamond*5", "Q2,0", "1=diamond*3 38=diamond_sword*1~1", "event1030 ", creative=1
    ANV "0=diamond_sword*1/700 1=diamond*5", "P2,0", "0=diamond_sword*1/700 1=diamond*5 2=diamond_sword*1~1", "", level=1
    ANV "0=diamond_sword*1/700 1=iron_ingot*5", "V0,0", "0=diamond_sword*1/700 1=iron_ingot*5", "0,0,0 "
    ANV "0=elytra*1/431 1=phantom_membrane*1", "V0,0", "0=elytra*1/431 1=phantom_membrane*1 2=elytra*1/323~1", "1,0,0 "
    ; two of a kind: 250 - 200 + 250 - 100 + 30 left of 250
    ANV "0=iron_sword*1/200 1=iron_sword*1/200", "V0,0", "0=iron_sword*1/200 1=iron_sword*1/200 2=iron_sword*1/120~1", "2,0,0 "
    ; a book: sharpness costs 1 a level, half of it but at least 1; two of level 3 make 4
    ANV "0=iron_sword*1#sharpness=3 1=enchanted_book*1$sharpness=3", "V0,0 P2,0", "90=iron_sword*1#sharpness=4~1", "4,0,0 levels-4 event1030 "
    ; earlier work is paid too, and the cost doubles
    ANV "0=iron_sword*1~3 1=enchanted_book*1$sharpness=3~1", "V0,0", "0=iron_sword*1~3 1=enchanted_book*1$sharpness=3~1 2=iron_sword*1#sharpness=3~7", "7,0,0 "
    ; what does not go together, and what does not go on it
    ANV "0=iron_sword*1#smite=3 1=enchanted_book*1$sharpness=3", "V0,0", "0=iron_sword*1#smite=3 1=enchanted_book*1$sharpness=3", "0,0,0 "
    ANV "0=dirt*1 1=enchanted_book*1$sharpness=3", "V0,0", "0=dirt*1 1=enchanted_book*1$sharpness=3", "0,0,0 "
    ; 40 is too much, except for a creative player; a name alone stops at 39
    ANV "0=iron_sword*1~38 1=enchanted_book*1$sharpness=3", "V0,0", "0=iron_sword*1~38 1=enchanted_book*1$sharpness=3", "41,0,0 "
    ANV "0=iron_sword*1~38 1=enchanted_book*1$sharpness=3", "V0,0", "0=iron_sword*1~38 1=enchanted_book*1$sharpness=3 2=iron_sword*1#sharpness=3~77", "41,0,0 ", creative=1
    ANV "0=iron_sword*1~63", "N'Blade' V0,0", "0=iron_sword*1~63 2=iron_sword*1~63'Blade'", "39,0,0 ", level=39
    ANV "0=dirt*64", "N'Earth' P2,0", "90=dirt*64'Earth'", "levels-1 event1030 "
    ANV "0=dirt*64", "N'Dirt'", "0=dirt*64"
    ANV "0=dirt*64", "N'Earth' N'Earth'", "0=dirt*64 2=dirt*64'Earth'", "no "
    ANV "0=dirt*1'Earth'", "N''", "0=dirt*1'Earth' 2=dirt*1"
    ANV "3=dirt*1 4=stone*2 5=stick*1", "Q3,0 Q4,0 Q5,0", "0=dirt*1 1=stone*2 5=stick*1"
    ; the grindstone gives half of what the enchantments cost at least (sharpness 1 + 11 a level, smite 5 + 8), rounded up,
    ; and up to as much again; a curse stays and gives nothing. The numbers are java.util.Random(1)'s
.macro GRI setup, actions, want, events=""
    CASE MK_GRINDSTONE, 0, 30, 1, 0, "\setup", "\actions", "\want", "\events"
.endm
    GRI "0=iron_sword*1#sharpness=2", "P2,0", "90=iron_sword*1", "xp9 event1042 "
    GRI "0=iron_sword*1/200#sharpness=1 1=iron_sword*1/200#smite=1", "P2,0", "90=iron_sword*1/138", "xp3 event1042 "
    GRI "0=iron_sword*1#sharpness=1", "Q2,0", "38=iron_sword*1", "xp1 event1042 "
    GRI "0=iron_sword*1#vanishing_curse=1", "P2,0", "90=iron_sword*1#vanishing_curse=1~1", "event1042 "
    .quad 0

.comm _be_beacon_fn, 8, 3                       ; blockent.s has it
.text
; ---------------------------------------------------------------- stand-ins

; note(cstr): appends to the log
note:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x9, logend
    ldr x0, [x9]
    bl _stpcpy
    mov w9, #' '
    strb w9, [x0], #1
    strb wzr, [x0]
    ADR x9, logend
    str x0, [x9]
    ldp x29, x30, [sp], #16
    ret
; notei(w1 number, cstr format)
notei:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    sub sp, sp, #16
    mov x2, x0
    sxtw x9, w1
    str x9, [sp]
    add x0, x29, #16
    mov x1, #80
    bl _snprintf
    add x0, x29, #16
    bl note
    mov sp, x29
    ldp x29, x30, [sp], #96
    ret

FN _vit_xpseed
    ADR x0, xpseed
    ret
FN _vit_random
    ADR x0, plr
    ret
FN _vit_xp_levels
    ADR x9, given
    ldr w10, [x9]
    add w10, w10, w1
    str w10, [x9]
    ldr w9, [x0, #VT_XPLEVEL]
    add w9, w9, w1
    str w9, [x0, #VT_XPLEVEL]
    CSTR x0, "levels%d"
    b notei
; "event1030", and "set state flags" with the state as text
FN _xp_spawn
    CSTR x0, "xp%d"
    b notei
FN _lvl_event
    CSTR x0, "event%d"
    b notei
FN _adv_item
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    CSTR x0, "advanced"
    ldr w9, [sp, #16]
    cmp w9, #TR_ENCHANTED_ITEM
    b.eq 1f
    CSTR x0, "another trigger"
1:  bl note
    ldr x9, [sp, #24]
    ldr w0, [x9, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    bl note
    ldp x29, x30, [sp], #32
    ret
; what falls out of a brewing stand; blockent.s has the other two
FN _lvl_chunk
FN _vit_effect_add
FN _lvl_be_changed
FN _be_drop
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x1, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    bl note
    ldp x29, x30, [sp], #16
    ret
.globl _be_brew_fn
.zerofill __DATA,__common,_be_brew_fn,8,3
.globl _be_brew_accepts_fn
.zerofill __DATA,__common,_be_brew_accepts_fn,8,3
FN _lvl_set
    ENTER 32
    mov w20, w4
    ADR x9, here
    str w4, [x9]
    mov w0, w20
    bl _st_rec
    ldrh w19, [x0, #ST_BLOCK]
    mov w0, w20
    CSTR x1, "facing"
    bl _st_get_str
    mov x20, x0
    mov w1, w19
    ADR x9, wasblock
    ldr w9, [x9]
    sub w1, w1, w9                  ; how many blocks further on the list of anvils
    CSTR x0, "set+%d"
    cbnz x20, 1f
    CSTR x0, "gone"
1:  bl notei
    mov x0, x20
    cbz x0, 2f
    bl note
2:  mov w0, #0
    LEAVE
FN _se_play_ui                          ; the last one, its volume and pitch, how many
    ADR x9, uisnd
    str w0, [x9]
    stp s0, s1, [x9, #4]
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
    ret
FN _lvl_sound
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str w1, [sp, #-16]!
    mov w0, #SEC_SOUNDS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp], #16
    ldr w0, [x0, w9, uxtw #2]
    bl _pack_str
    add x0, x0, #10                 ; without minecraft:
    bl note
    ldp x29, x30, [sp], #16
    ret
; the table is at 0 0 0. The first `shelves` places asked for have a shelf; between them is air.
FN _lvl_get
    orr w9, w1, w2
    orr w9, w9, w3
    cbnz w9, 2f
    ADR x9, here
    ldr w0, [x9]
    ret
2:  mov w0, #0
    cmp w1, #2
    ccmn w1, #2, #4, ne
    ccmp w3, #2, #4, ne
    ccmn w3, #2, #4, ne
    b.ne 1f
    ADR x9, asked
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, shelves
    ldr w9, [x9]
    cmp w10, w9
    b.hs 1f
    ADR x9, shelfstate
    ldr w0, [x9]
1:  ret

; ---------------------------------------------------------------- stacks as text

; ench_text(char *out, const SK*, cstr key, w3 mark) -> the end of the text
ench_text:
    ENTER 160
    mov x19, x0
    mov w20, w3
    strb wzr, [x19]
    mov x0, x1
    mov x1, x2
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    strb w20, [x19], #1
    mov w20, #','
    ldr x1, [sp, #32+NV_KEY]
    ldr w2, [sp, #32+NV_KEYLEN]
    add x1, x1, #10
    sub w2, w2, #10
    mov x21, x2
    mov x0, x19
    bl _memcpy
    add x19, x19, x21
    add x0, sp, #32
    bl _nbtr_int
    sub sp, sp, #16
    str x0, [sp]
    mov x0, x19
    mov x1, #16
    CSTR x2, "=%d"
    bl _snprintf
    add sp, sp, #16
    add x19, x19, w0, sxtw
    b 1b
9:  mov x0, x19
    LEAVE

; print(char *out, const SK*) -> the end of the text
print:
    ENTER 80
    mov x19, x0
    mov x20, x1
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    ldrsw x9, [x20, #SK_COUNT]
    stp x0, x9, [sp]
    mov x0, x19
    mov x1, #200
    CSTR x2, "%s*%d"
    bl _snprintf
    add x19, x19, w0, sxtw
    ldrsw x9, [x20, #SK_DAMAGE]
    cbz x9, 1f
    str x9, [sp]
    mov x0, x19
    mov x1, #20
    CSTR x2, "/%d"
    bl _snprintf
    add x19, x19, w0, sxtw
1:  mov x0, x19
    mov x1, x20
    CSTR x2, "minecraft:enchantments"
    mov w3, #'#'
    bl ench_text
    mov x1, x20
    CSTR x2, "minecraft:stored_enchantments"
    mov w3, #'$'
    bl ench_text
    mov x19, x0
    mov x0, x20
    CSTR x1, "minecraft:repair_cost"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 2f
    add x0, sp, #32
    bl _nbtr_int
    str x0, [sp]
    mov x0, x19
    mov x1, #20
    CSTR x2, "~%d"
    bl _snprintf
    add x19, x19, w0, sxtw
2:  mov x0, x20
    CSTR x1, "minecraft:custom_name"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 3f
    mov w9, #39
    strb w9, [x19], #1
    add x0, sp, #32
    mov x1, x19
    mov x2, #200
    bl _nbtr_str
    add x19, x19, w0, sxtw
    mov w9, #39
    strb w9, [x19], #1
    strb wzr, [x19]
3:  mov x0, x19
    LEAVE

; enchs(SK*, cstr "id=level,id=level") -> after it. The stack's enchantments.
enchs:
    ENTER MAXENCH*8+144
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  add x0, sp, #MAXENCH*8
    CSTR x1, "minecraft:"
    bl _stpcpy
2:  ldrb w9, [x20], #1
    cmp w9, #'='
    b.eq 3f
    strb w9, [x0], #1
    b 2b
3:  strb wzr, [x0]
    add x0, sp, #MAXENCH*8
    bl _ench_find
    mov w22, w0
    mov x0, x20
    add x1, sp, #MAXENCH*8
    mov w2, #10
    bl _strtol
    ldr x20, [sp, #MAXENCH*8]
    add x9, sp, w21, uxtw #3
    stp w22, w0, [x9]
    add w21, w21, #1
    ldrb w9, [x20]
    cmp w9, #','
    b.ne 4f
    add x20, x20, #1
    b 1b
4:  mov x0, x19
    mov x1, sp
    mov w2, w21
    bl _work_ench_apply
    mov x0, x20
    LEAVE

; parse(SK*, cstr) -> the text after the stack
parse:
    ENTER 144
    mov x19, x0
    mov x20, x1
    add x0, sp, #16
    CSTR x1, "minecraft:"
    bl _stpcpy
1:  ldrb w9, [x20], #1
    cmp w9, #'*'
    b.eq 2f
    strb w9, [x0], #1
    b 1b
2:  strb wzr, [x0]
    add x0, sp, #16
    bl _item_find
    mov w21, w0
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "the test's item exists", x21
    mov x0, x20
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w2, w0
    ldr x20, [sp]
    mov x0, x19
    mov w1, w21
    bl _item_set
    ldrb w9, [x20]
    cmp w9, #'/'
    b.ne 3f
    add x0, x20, #1
    mov x1, sp
    mov w2, #10
    bl _strtol
    ldr x20, [sp]
    str w0, [x19, #SK_DAMAGE]
3:  ldrb w9, [x20]
    cmp w9, #'#'
    mov w10, #'$'
    ccmp w9, w10, #4, ne
    b.ne 9f
    mov x0, x19
    add x1, x20, #1
    bl enchs
    mov x20, x0
9:  ldrb w9, [x20]
    cmp w9, #'~'
    b.ne 4f
    add x0, x20, #1
    mov x1, sp
    mov w2, #10
    bl _strtol
    ldr x20, [sp]
    rev w9, w0
    str w9, [sp, #16]
    CSTR x9, "minecraft:repair_cost"
    add x10, sp, #16
    mov x11, #4
    mov x12, #3
    bl edit1
4:  ldrb w9, [x20]
    cmp w9, #39
    b.ne 6f
    add x20, x20, #1
    mov x11, #0
    add x10, sp, #18
5:  ldrb w9, [x20], #1
    cmp w9, #39
    b.eq 7f
    strb w9, [x10, x11]
    add x11, x11, #1
    b 5b
7:  rev16 w9, w11
    strh w9, [sp, #16]
    add x10, sp, #16
    add x11, x11, #2
    mov x12, #8
    CSTR x9, "minecraft:custom_name"
    bl edit1
6:  mov x0, x20
    LEAVE
; edit1(x19 SK*, x9 key, x10 bytes, x11 how many, x12 type): sets one component
edit1:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x9, x10, [sp, #16]
    stp x11, x12, [sp, #32]
    mov x0, x19
    add x1, sp, #16
    mov w2, #1
    bl _work_edit
    ldp x29, x30, [sp], #48
    ret

; slot(w0) -> SK*
slot:
    ADR x9, mn
    cmp w0, #90
    b.eq 1f
    add x9, x9, w0, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    ret
1:  add x0, x9, #MN_CARRIED
    ret

; number(cstr*, x20) in clicks and load: x0 = number at x19, x19 after it and one more character
number:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x19
    add x1, sp, #16
    mov w2, #10
    bl _strtol
    ldr x19, [sp, #16]
    add x19, x19, #1
    ldp x29, x30, [sp], #32
    ret

; load(cstr "slot=stack slot=stack")
load:
    ENTER
    mov x19, x0
1:  ldrb w9, [x19]
    cbz w9, 9f
    bl number
    bl slot
    mov x1, x19
    bl parse
    mov x19, x0
    ldrb w9, [x19]
    cbz w9, 9f
    add x19, x19, #1
    b 1b
9:  LEAVE

; dump(): the menu's stacks into text
dump:
    ENTER 16
    ADR x19, text
    strb wzr, [x19]
    mov w20, #0
1:  mov w0, w20
    ADR x9, mn
    ldr w9, [x9, #MN_NSLOTS]
    cmp w20, w9
    b.lo 2f
    mov w20, #90
    mov w0, w20
2:  bl slot
    mov x21, x0
    bl _item_empty
    cbnz w0, 3f
    ADR x9, text
    cmp x19, x9
    b.eq 4f
    mov w9, #' '
    strb w9, [x19], #1
4:  str x20, [sp]
    mov x0, x19
    mov x1, #8
    CSTR x2, "%d="
    bl _snprintf
    add x0, x19, w0, sxtw
    mov x1, x21
    bl print
    mov x19, x0
3:  add w20, w20, #1
    cmp w20, #90
    b.ls 1b
    LEAVE

drop:
    ENTER 256
    mov x1, x0
    mov w9, #'!'
    strb w9, [sp]
    add x0, sp, #1
    bl print
    mov x0, sp
    bl note
    LEAVE

; same(got, want, cstr what, w3 index)
same:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    bl _strcmp
    cmp w0, #0
    cset w23, eq
    cbnz w23, 1f
    stp x19, x20, [sp]
    CSTR x0, "  got  %s\n  want %s\n"
    bl _printf
1:  mov w0, w23
    mov x1, x21
    mov w2, w22
    bl _t_check
    LEAVE

; act(cstr)
act:
    ENTER
    mov x19, x0
1:  ldrb w21, [x19]
    cbz w21, 9f
    add x19, x19, #1
    cmp w21, #' '
    b.eq 1b
    cmp w21, #'N'
    b.eq 5f
    bl number
    mov w22, w0
    bl number
    mov w23, w0
    sub x19, x19, #1
    ADR x0, asked
    str wzr, [x0]
    ADR x0, mn
    mov w1, w22
    cmp w21, #'B'
    b.eq 3f
    cmp w21, #'V'
    b.eq 4f
    cmp w21, #'E'
    b.eq 7f
    CSTR x0, "PQSCTDA"
    mov x24, x0
    mov w1, w21
    bl _strchr
    sub x3, x0, x24
    ADR x0, mn
    mov w1, w22
    mov w2, w23
    CKCALL _menu_click
    b 1b
3:  mov w2, w22
    mov w1, #UA_BUTTON
    CKCALL _work_action
    cbnz w0, 1b
    CSTR x0, "no"
    bl note
    b 1b
4:  sub sp, sp, #64
    ldrsw x9, [x0, #MN_DATA]
    ldrsw x10, [x0, #MN_DATA+4]
    ldrsw x11, [x0, #MN_DATA+8]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    add x0, sp, #24
    mov x1, #40
    CSTR x2, "%d,%d,%d"
    bl _snprintf
    add x0, sp, #24
    bl note
    add sp, sp, #64
    b 1b
5:  add x19, x19, #1                ; N'name'
    ADR x20, namebuf
    mov x2, x20
6:  ldrb w9, [x19], #1
    cmp w9, #39
    csel w9, wzr, w9, eq
    strb w9, [x20], #1
    cbnz w9, 6b
    ADR x0, mn
    mov w1, #UA_NAME
    CKCALL _work_action
    cbnz w0, 1b
    CSTR x0, "no"
    bl note
    b 1b
7:  ADR x9, vt
    ldr w1, [x9, #VT_XPLEVEL]
    CSTR x0, "level%d"
    bl notei
    b 1b
9:  LEAVE

test_cases:
    ENTER
    ADR x19, cases
    mov w20, #0
    ADR x21, mn
1:  ldr x9, [x19]
    cbz x9, 9f
    ADR x9, log
    strb wzr, [x9]
    ADR x10, logend
    str x9, [x10]
    ldp w22, w23, [x19, #32]
    ldp w9, w10, [x19, #40]
    ADR x11, vt
    str w9, [x11, #VT_XPLEVEL]
    ADR x11, xpseed
    str w10, [x11]
    ldr w9, [x19, #48]
    ADR x11, shelves
    str w9, [x11]
    ADR x11, asked
    str wzr, [x11]
    ADR x9, anvilstate
    ldr w10, [x9]
    ADR x9, here
    str w10, [x9]
    ADR x0, lvl+LVL_RNG
    mov x1, #1
    bl _lr_seed
    ADR x0, plr
    mov x1, #2
    bl _lr_seed
    mov x0, x21
    mov w1, w22
    ADR x2, iv
    mov x3, #0
    ADR x4, lvl
    CKCALL _menu_open
    CHECK "the station opens", x20
    str w23, [x21, #MN_FLAGS]
    mov x0, x21
    ADR x1, drop
    mov x2, #0
    bl _menu_set_drop
    ldr x0, [x19]
    bl load
    ; what a click would have done with these stacks
    mov x0, x21
    add x1, x21, #MN_SLOTS
    ADR x9, _menu_work
    ldr x16, [x9, #32]
    bl _ck_call
    ldr x0, [x19, #8]
    bl act
    bl dump
    ADR x0, text
    ldr x1, [x19, #16]
    CSTR x2, "slots"
    mov w3, w20
    bl same
    ADR x0, log
    ldr x1, [x19, #24]
    CSTR x2, "events"
    mov w3, w20
    bl same
    mov x0, x21
    ADR x1, drop
    mov x2, #0
    CKCALL _menu_close
    ADR x23, iv
    mov w24, #IV_N
2:  mov x0, x23
    bl _item_clear
    add x23, x23, #SK_SIZE
    subs w24, w24, #1
    b.ne 2b
    add x19, x19, #C_SIZE
    add w20, w20, #1
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- vanilla's own offers

; list(char *out, const {u32, i32}*, w2 n): "minecraft:id:level,..." or "-"
list:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w9, #'-'
    strb w9, [x19]
    strb wzr, [x19, #1]
    mov w23, #0
1:  cbz w21, 9f
    sub w21, w21, #1
    cbz w23, 2f
    mov w9, #','
    strb w9, [x19], #1
2:  mov w23, #1
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    ldp w9, w22, [x20], #8
    ldr w0, [x0, w9, uxtw #2]
    bl _pack_str
    sxtw x22, w22
    stp x0, x22, [sp]
    mov x0, x19
    mov x1, #100
    CSTR x2, "%s:%d"
    bl _snprintf
    add x19, x19, w0, sxtw
    b 1b
9:  LEAVE

.set O_ARGS, 80
.set O_SEED, 80
.set O_ITEM, 112
.set O_ENCH, 240
.set O_CLUE, 368
.set O_APPLIED, 496
.set O_GOT, 1520
.set O_LIST, 2544
.set O_OFFER, 3056
.set O_LR, 3104
.set O_BYTES, 3136
test_oracle:
    ENTER O_BYTES
    CSTR x0, "build/t_work/oracle/ench_out.txt"
    CSTR x1, "r"
    bl _fopen
    cbnz x0, 1f
    CSTR x0, "SKIP vanilla's offers: no build/t_work/oracle/ench_out.txt"
    bl _puts
    b 9f
1:  mov x19, x0
    mov w20, #0
2:  add x9, sp, #O_SEED             ; seed, shelves, item, damage, enchantments, slot, cost, clue, applied
    add x10, sp, #O_SEED+4
    stp x9, x10, [sp]
    add x9, sp, #O_ITEM
    add x10, sp, #O_SEED+8
    stp x9, x10, [sp, #16]
    add x9, sp, #O_ENCH
    add x10, sp, #O_SEED+12
    stp x9, x10, [sp, #32]
    add x9, sp, #O_SEED+16
    add x10, sp, #O_CLUE
    stp x9, x10, [sp, #48]
    add x9, sp, #O_APPLIED
    str x9, [sp, #64]
    mov x0, x19
    CSTR x1, "%d %d %127s %d %127s %d %d %127s %1023s"
    bl _fscanf
    cmp w0, #9
    b.ne 8f
    ADR x21, sk
    add x0, sp, #O_ITEM
    bl _item_find
    mov w1, w0
    mov x0, x21
    mov w2, #1
    bl _item_set
    ldr w9, [sp, #O_SEED+8]
    str w9, [x21, #SK_DAMAGE]
    ldrb w9, [sp, #O_ENCH]
    cmp w9, #'-'
    b.eq 3f
    mov x0, x21
    add x1, sp, #O_ENCH+10          ; one, "minecraft:unbreaking=1"
    bl enchs
3:  ldp w0, w1, [sp, #O_SEED]
    mov x2, x21
    add x3, sp, #O_OFFER
    CKCALL _work_ench_offers
    ldp w22, w23, [sp, #O_SEED+12]  ; slot, cost
    add x9, sp, #O_OFFER
    add x9, x9, w22, uxtw #2
    ldr w24, [x9]
    cmp w24, w23
    cset w0, eq
    CHECK "an offer's cost", x20
    add x9, sp, #O_OFFER
    add x9, x9, w22, uxtw #2
    ldr w10, [x9, #12]
    ldr w11, [x9, #24]
    str w10, [sp, #O_LIST]
    str w11, [sp, #O_LIST+4]
    mvn w2, w10
    lsr w2, w2, #31
    add x0, sp, #O_GOT
    add x1, sp, #O_LIST
    bl list
    add x0, sp, #O_GOT
    add x1, sp, #O_CLUE
    CSTR x2, "an offer's clue"
    mov w3, w20
    bl same
    mov w0, #0
    cbz w23, 4f
    ldr w0, [sp, #O_SEED]
    mov w1, w22
    mov x2, x21
    mov w3, w23
    add x4, sp, #O_LIST
    add x5, sp, #O_LR
    CKCALL _work_ench_list
4:  mov w2, w0
    add x0, sp, #O_GOT
    add x1, sp, #O_LIST
    bl list
    add x0, sp, #O_GOT
    add x1, sp, #O_APPLIED
    CSTR x2, "what an offer gives"
    mov w3, w20
    bl same
    add w20, w20, #1
    b 2b
8:  mov x0, x19
    bl _fclose
    cmp w20, #1000
    cset w0, hi
    CHECK "vanilla's offers were read", x20
    str x20, [sp]
    CSTR x0, "%d offers of vanilla compared\n"
    bl _printf
9:  LEAVE

; ---------------------------------------------------------------- vanilla's own menus

; The cases of build/t_work/oracle/menus.bin (menus.py): random clicks in vanilla's menu classes. After every
; click all slots, the carried stack, the data slots, the items thrown and the levels must be the same. A case
; ends at its first difference. MENUCASE=n prints the steps of case n.
themap:                                 ; _work_map_fn
    ADR x9, themaps
    ldr x9, [x9]
    cmp w0, #8
    b.hs 1f
    ldr w9, [x9, w0, uxtw #2]
    and w0, w9, #1
    ubfx w1, w9, #1, #1
    lsr w2, w9, #8
    ret
1:  mov w0, #0
    ret
vdrop:
    ldr w10, [x0, #SK_COUNT]
    ADR x9, fell
    ldr w11, [x9]
    add w11, w11, w10
    str w11, [x9]
    ret

; differs(cstr what, x1 got, x2 want) prints
differs:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #32
    stp x0, x1, [sp]
    str x2, [sp, #16]
    CSTR x0, "    %s: got %d, vanilla %d\n"
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; pr(const SK*) prints it
pr:
    ENTER 1040
    mov x19, x0
    CSTR x1, "-"
    mov x0, sp
    bl _strcpy
    mov x0, x19
    bl _item_empty
    cbnz w0, 1f
    mov x0, sp
    mov x1, x19
    bl print
1:  mov x0, sp
    bl _puts
    ldr x9, [x19, #SK_COMP]
    cbz x9, 2f
    ldr w9, [x9, #CM_LEN]
    str x9, [sp]
    CSTR x0, "        %d bytes of components\n"
    bl _printf
2:  LEAVE

.set R_NV, 0
.set R_SK, 48
.set R_CASE, 80
.set R_LOUD, 84
.set R_SHOWN, 88
.set R_OFF, 96
.set R_BLOB, 104
.set R_LEFT, 112
.set R_STEP, 116
.set R_BAD, 120
.set R_NSET, 124
.set R_BYTES, 160
test_vanilla:
    ENTER R_BYTES
    CSTR x0, "build/t_work/oracle/menus.bin"
    CSTR x1, "r"
    bl _fopen
    cbnz x0, 1f
    CSTR x0, "SKIP vanilla's menus: no build/t_work/oracle/menus.bin"
    bl _puts
    b 99f
1:  mov x19, x0
    mov x1, #0
    mov w2, #2
    bl _fseek
    mov x0, x19
    bl _ftell
    mov x20, x0
    bl _malloc
    mov x21, x0
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _fseek
    mov x0, x21
    mov x1, #1
    mov x2, x20
    mov x3, x19
    bl _fread
    mov x0, x19
    bl _fclose
    ADR x0, _work_map_fn
    adr x9, themap
    str x9, [x0]
    str wzr, [sp, #R_SHOWN]
    str wzr, [sp, #R_LOUD]
    mov w9, #-1
    str w9, [sp, #R_LOUD]
    CSTR x0, "MENUCASE"
    bl _getenv
    cbz x0, 2f
    bl _atoi
    str w0, [sp, #R_LOUD]

2:  ldp w22, w23, [x21]                 ; stacks
    ldr w24, [x21, #8]
    add x25, x21, #12                   ; their offsets
    add x26, x25, w22, uxtw #2
    add x26, x26, #4                    ; their bytes
    add x20, x26, x24                   ; the cases
    mov w0, w22
    mov x1, #SK_SIZE
    bl _calloc
    ADR x9, stacks
    str x0, [x9]
    mov x27, x0
    mov w28, #0
3:  add x27, x27, #SK_SIZE
    add w28, w28, #1
    cmp w28, w22
    b.hs 4f
    ldr w9, [x25, w28, uxtw #2]
    add w10, w28, #1
    ldr w2, [x25, w10, uxtw #2]
    sub w2, w2, w9
    add x1, x26, w9, uxtw
    add x0, sp, #R_NV
    bl _nbtr_root
    cbz w0, 31f
    mov x0, x27
    add x1, sp, #R_NV
    bl _item_nbt_read
    cbnz w0, 3b
31: mov x1, x28
    mov w0, #0
    CHECK "vanilla's stack is read", x28
    b 3b
4:  str w23, [sp, #R_LEFT]

5:  ldr w9, [sp, #R_LEFT]               ; ---- a case at x20
    cbz w9, 90f
    sub w9, w9, #1
    str w9, [sp, #R_LEFT]
    ldp w9, w22, [x20]                  ; number, kind
    str w9, [sp, #R_CASE]
    ldp w23, w24, [x20, #8]             ; creative, levels
    ldp w25, w26, [x20, #16]            ; slots, data slots | how many of them the case sets << 16
    lsr w9, w26, #16
    str w9, [sp, #R_NSET]
    and w26, w26, #0xffff
    add x27, x20, #24                   ; their stacks, the carried one last
    add x20, x27, w25, uxtw #2
    add x20, x20, #4                    ; data
    add x9, x20, #64
    ADR x10, themaps
    str x9, [x10]
    add x20, x20, #64+32
    ldr w28, [x20], #4                  ; steps
    str wzr, [sp, #R_STEP]
    str wzr, [sp, #R_BAD]
    ADR x9, given
    str wzr, [x9]
    ADR x9, fell
    str wzr, [x9]
    ADR x19, mn
    mov x0, x19
    mov w1, w22
    ADR x2, iv
    mov x3, #0
    mov x4, #0
    CKCALL _menu_open
    cbz w0, 70f                         ; not here yet
    ldr w9, [x19, #MN_NSLOTS]
    cmp w9, w25
    b.eq 51f
    ldr w1, [sp, #R_CASE]
    cset w0, eq
    CHECK "as many slots as vanilla", x1
    b 70f
51: str w23, [x19, #MN_FLAGS]
    str xzr, [x19, #MN_LEVEL]
    mov x0, x19
    adr x1, vdrop
    mov x2, #0
    bl _menu_set_drop
    ADR x9, vt
    str w24, [x9, #VT_XPLEVEL]
    mov w23, #0
52: ldr w9, [x27, w23, uxtw #2]
    add x0, sp, #R_SK
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ADR x10, stacks
    ldr x10, [x10]
    ubfiz x9, x9, #5, #32
    add x1, x10, x9
    bl _item_copy
    cmp w23, w25
    b.eq 53f
    cmp w22, #MK_BEACON                 ; its container holds one
    ccmp w23, #0, #0, eq
    b.ne 55f
    ldr w9, [sp, #R_SK+SK_COUNT]
    cmp w9, #1
    csinc w9, w9, wzr, lt
    str w9, [sp, #R_SK+SK_COUNT]
55: mov x0, x19
    mov w1, w23
    add x2, sp, #R_SK
    CKCALL _menu_set
    add w23, w23, #1
    b 52b
53: add x0, x19, #MN_CARRIED
    add x1, sp, #R_SK
    bl _item_move
    add x9, x27, w25, uxtw #2
    add x9, x9, #4
    mov w10, #0
54: ldr w11, [sp, #R_NSET]
    cmp w10, w11
    b.hs 6f
    ldr w11, [x9, w10, uxtw #2]
    add x12, x19, w10, uxtw #2
    str w11, [x12, #MN_DATA]
    add w10, w10, #1
    b 54b

6:  cbz w28, 60f                        ; ---- a step at x20
    sub w28, w28, #1
    ldr w9, [sp, #R_BAD]
    cbnz w9, 69f                        ; only to the next case
    ADR x9, vt
    str w24, [x9, #VT_XPLEVEL]
    ADR x9, log                         ; the notes are not read here
    ADR x10, logend
    str x9, [x10]
    mov x0, x19
    ADR x9, _menu_work
    ldr x9, [x9, #64]                   ; WM_SYNC: another tick
    blr x9
    ldp w9, w1, [x20]                   ; kind of click, slot
    ldr w2, [x20, #8]
    mov x0, x19
    tbnz w9, #31, 68f
    cmp w9, #6
    b.hi 61f
    mov w3, w9
    CKCALL _menu_click
    b 68f
61: cmp w9, #7
    b.ne 62f
    mov w2, w1
    mov w3, #0
    mov w1, #UA_BUTTON
    CKCALL _work_action
    b 68f
62: cmp w9, #8
    b.ne 63f
    mov w1, #UA_NAME
    add x2, x20, #16
    mov x3, #0
    CKCALL _work_action
    b 68f
63: cmp w9, #9
    b.ne 64f
    add x0, x20, #16
    bl effect
    mov w23, w0
    add x0, x20, #16+192
    bl effect
    mov w3, w0
    mov w2, w23
    mov w1, #UA_BEACON
    mov x0, x19
    CKCALL _work_action
    b 68f
64: ldr w9, [x20, #12]
    ADR x10, stacks
    ldr x10, [x10]
    ubfiz x9, x9, #5, #32
    add x2, x10, x9
    CKCALL _menu_quick_move_all

68: mov x0, x19
    mov w1, w25
    mov w2, w26
    add x3, x20, #16+256
    ldr w4, [sp, #R_CASE]
    ldr w5, [sp, #R_LOUD]
    cmp w4, w5
    cset w4, eq
    bl compare
    cbz w0, 69f
    ldr w9, [sp, #R_LOUD]
    ldr w10, [sp, #R_CASE]
    cmp w9, w10
    b.eq 65f
    mov w9, #1
    str w9, [sp, #R_BAD]
    ldr w9, [sp, #R_SHOWN]
    add w10, w9, #1
    str w10, [sp, #R_SHOWN]
    cmp w9, #12
    b.hs 69f
65: mov x0, x19
    mov w1, w25
    mov w2, w26
    add x3, x20, #16+256
    mov w4, #1
    bl compare
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    sub sp, sp, #48
    ldr w12, [sp, #48+R_CASE]
    ldr w13, [sp, #48+R_STEP]
    stp x12, x22, [sp]
    stp x13, x9, [sp, #16]
    sxtw x10, w10
    stp x10, x11, [sp, #32]
    CSTR x0, "  ^ case %d, menu %d, step %d: click %d slot %d button %d\n"
    bl _printf
    add sp, sp, #48
69: ldr w9, [sp, #R_STEP]
    add w9, w9, #1
    str w9, [sp, #R_STEP]
    add x20, x20, #16+256
    add x20, x20, w25, uxtw #2
    add x20, x20, #4+64+8
    b 6b

60: ADR x9, wrong
    sub w10, w22, #MK_STONECUTTER
    add x9, x9, w10, uxtw #3
    ldp w11, w12, [x9]
    ldr w13, [sp, #R_BAD]
    add w11, w11, #1
    add w12, w12, w13
    stp w11, w12, [x9]
    mov w23, #0                         ; empty it without the station's hooks
61: cmp w23, w25
    b.hs 62f
    add x9, x19, w23, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    bl _item_clear
    add w23, w23, #1
    b 61b
62: add x0, x19, #MN_CARRIED
    bl _item_clear
    ADR x0, iv                          ; the offhand is in no slot here
    bl _inv_clear
    mov x0, x19
    CKCALL _menu_close
    b 5b
70: mov w9, #16+256+4+64+8              ; steps to jump over
    add w9, w9, w25, lsl #2
    umaddl x20, w9, w28, x20
    b 5b

90: mov w19, #0
91: ADR x9, wrong
    add x9, x9, w19, uxtw #3
    ldp w10, w20, [x9]
    cbz w10, 92f
    add w9, w19, #MK_STONECUTTER
    sub sp, sp, #32
    stp x9, x10, [sp]
    str x20, [sp, #16]
    CSTR x0, "vanilla's menu %d: %d cases, %d differ\n"
    bl _printf
    add sp, sp, #32
    cmp w20, #0
    cset w0, eq
    CHECK "as vanilla's menu", x20
92: add w19, w19, #1
    cmp w19, #9
    b.lo 91b
99: LEAVE

; effect(cstr or "") -> its id + 1, or 0
effect:
    ldrb w9, [x0]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    bl _eff_find
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

    .section __DATA,__const
    .p2align 3
postkey: .quad postname, 0, 0, 0        ; ED
    .section __TEXT,__cstring,cstring_literals
postname: .asciz "minecraft:map_post_processing"
    .text
    .p2align 2
; compare(MN*, w1 slots, w2 data slots, x3 what vanilla has, w4 1 = print) -> 1 when something differs
compare:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov w28, #0
    mov w24, #0
1:  cmp w24, w20
    b.hi 3f
    ldr w9, [x22], #4
    ADR x10, stacks
    ldr x10, [x10]
    ubfiz x9, x9, #5, #32
    add x25, x10, x9
    add x26, x19, #MN_CARRIED
    b.eq 2f
    add x9, x19, w24, uxtw #4
    ldr x26, [x9, #MN_SLOTS+MS_STACK]
2:  add w24, w24, #1
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_CARTOGRAPHY             ; what a new map becomes is not saved, so vanilla's text lacks it
    b.ne 23f
    mov x0, x26
    ADR x1, postkey
    mov w2, #1
    bl _work_edit
23: mov x0, x26
    mov x1, x25
    bl _item_same
    mov w27, w0
    mov x0, x25
    bl _item_empty
    ldr w9, [x25, #SK_COUNT]
    ldr w10, [x26, #SK_COUNT]
    cmp w9, w10
    ccmp w0, #0, #0, ne                 ; as many, or both empty
    csel w27, wzr, w27, eq
    cbnz w27, 1b
    mov w28, #1
    cbz w23, 1b
    sub w9, w24, #1
    str x9, [sp]
    CSTR x0, "    slot %d has "
    bl _printf
    mov x0, xzr
    bl _fflush
    mov x0, x26
    bl pr
    CSTR x0, "      vanilla's  "
    bl _printf
    mov x0, x25
    bl pr
    b 1b
3:  mov w24, #0
4:  cmp w24, w21
    b.hs 5f
    add x9, x19, w24, uxtw #2
    ldrsw x1, [x9, #MN_DATA]
    ldrsw x2, [x22, w24, uxtw #2]
    add w24, w24, #1
    cmp x1, x2
    b.eq 4b
    mov w28, #1
    cbz w23, 4b
    CSTR x0, "data"
    bl differs
    b 4b
5:  add x22, x22, #64
    ADR x9, fell
    ldrsw x1, [x9]
    ldrsw x2, [x22]
    cmp x1, x2
    b.eq 6f
    mov w28, #1
    cbz w23, 6f
    CSTR x0, "items thrown"
    bl differs
6:  ADR x9, given
    ldrsw x1, [x9]
    ldrsw x2, [x22, #4]
    cmp x1, x2
    b.eq 7f
    mov w28, #1
    cbz w23, 7f
    CSTR x0, "levels"
    bl differs
7:  mov w0, w28
    LEAVE

; ---------------------------------------------------------------- lectern
; LecternMenu and LecternBlockEntity: pages from 0, kept within the book; button 1 back, 2 on, 100 + n, 3 the book out for
; who may build (menu.rs lectern_button and set_data). By hand. The rest of what is saved in the block must stay as it is.
.macro NT type, name
    .byte \type, 0, 772f-771f
771: .ascii "\name"
772:
.endm
.macro BOOKRAW
    NT 8, "Before"
    .byte 0, 1, 'x'
    NT 10, "Book"
    NT 8, "id"
    .byte 0, 22
    .ascii "minecraft:written_book"
    NT 3, "count"
    .byte 0, 0, 0, 1
    NT 10, "components"
    NT 10, "minecraft:written_book_content"
    NT 9, "pages"
    .byte 8, 0, 0, 0, 3, 0, 1, 'a', 0, 1, 'b', 0, 1, 'c'
    .byte 0, 0, 0
.endm
.section __TEXT,__const
lec_int:  BOOKRAW                       ; Page as the game saves it
    NT 3, "Page"
    .byte 0, 0, 0, 1
    NT 8, "After"
    .byte 0, 1, 'y', 0
lec_none: BOOKRAW                       ; and without
    NT 8, "After"
    .byte 0, 1, 'y', 0
lec_byte: BOOKRAW                       ; as a byte
    NT 1, "Page"
    .byte 1
    NT 8, "After"
    .byte 0, 1, 'y', 0
lec_far:  BOOKRAW                       ; beyond the last page
    NT 3, "Page"
    .byte 0, 0, 0, 9
    NT 8, "After"
    .byte 0, 1, 'y', 0
lec_empty: NT 8, "Before"
    .byte 0, 1, 'x'
    NT 8, "After"
    .byte 0, 1, 'y', 0
lec_end:
.section __DATA,__const
.p2align 3
; saved data, its bytes, then button, may build, answer, page after it (-1: no book), pulses of the block, book events
.macro LEC from, to, button, build, want, page, pulse, out
    .quad \from, \to-\from
    .long \button, \build, \want, \page, \pulse, \out
.endm
lec_cases:
    LEC lec_int, lec_none, 2, 0, 1, 2, 1, 0
    LEC lec_int, lec_none, 1, 0, 1, 0, 1, 0
    LEC lec_int, lec_none, 102, 1, 1, 2, 1, 0
    LEC lec_int, lec_none, 100, 1, 1, 0, 1, 0
    LEC lec_int, lec_none, 150, 1, 1, 2, 1, 0
    LEC lec_int, lec_none, 101, 1, 1, 1, 0, 0       ; it is open already: no pulse
    LEC lec_int, lec_none, 3, 0, 0, 1, 0, 0         ; who may not build may not take it
    LEC lec_int, lec_none, 3, 1, 1, -1, 0, 1
    LEC lec_int, lec_none, 4, 1, 0, 1, 0, 0
    LEC lec_int, lec_none, 0, 1, 0, 1, 0, 0
    LEC lec_none, lec_byte, 1, 1, 1, 0, 0, 0
    LEC lec_none, lec_byte, 2, 1, 1, 1, 1, 0
    LEC lec_none, lec_byte, 3, 1, 1, -1, 0, 1
    LEC lec_byte, lec_far, 2, 1, 1, 2, 1, 0
    LEC lec_byte, lec_far, 3, 1, 1, -1, 0, 1
    LEC lec_far, lec_empty, 1, 1, 1, 1, 1, 0
    LEC lec_far, lec_empty, 2, 1, 1, 2, 0, 0
    LEC lec_empty, lec_end, 2, 1, 0, -1, 0, 0
    LEC lec_empty, lec_end, 3, 1, 0, -1, 0, 0
lec_cases_end:
.zerofill __DATA,__bss,lec_be,256,4
.zerofill __DATA,__bss,lec_heard,8,3            ; pulses, book events
.text
.p2align 2
FN _blk_page
    ADR x9, lec_heard
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _blk_book
    ADR x9, lec_heard
    ldr w10, [x9, #4]
    add w10, w10, #1
    add w10, w10, w4, lsl #8                    ; taken out: 0
    str w10, [x9, #4]
    ret
; still(cstr key, w1 letter): the block's saved data has this one-letter text
still:
    ENTER 96
    mov w20, w1
    mov x2, x0
    ADR x9, lec_be
    ldr x9, [x9, #BE_RAW]
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [sp, #48]
    mov w11, #10
    stp w11, wzr, [sp, #48+16]
    stp xzr, xzr, [sp, #48+24]
    str xzr, [sp, #48+40]
    mov x0, sp
    add x1, sp, #48
    bl _nbtr_get
    mov w9, #0
    cmp w0, #8
    b.ne 1f
    ldr x9, [sp]
    ldrb w9, [x9]
1:  cmp w9, w20
    cset w0, eq
    LEAVE
test_lectern:
    ENTER 32
    ADR x19, lec_cases
    mov w20, #0
1:  ldr x0, [x19, #8]
    add x0, x0, #8
    bl _rt_alloc
    mov x21, x0
    ADR x9, lec_be
    str x21, [x9, #BE_RAW]
    ldr x2, [x19, #8]
    str w2, [x21]
    add x0, x21, #8
    ldr x1, [x19]
    bl _memcpy
    ADR x9, lec_heard
    str xzr, [x9]
    ADR x0, lec_be
    ldp w1, w2, [x19, #16]
    mov x3, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    CKCALL _work_lectern
    ldr w9, [x19, #24]
    cmp w0, w9
    cset w0, eq
    CHECK "lectern: the answer", x20
    ldp w9, w10, [x19, #32]
    ADR x11, lec_heard
    ldp w12, w13, [x11]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    cset w0, eq
    CHECK "lectern: what the block does", x20
    ldp w22, w23, [sp]                          ; the book taken out, whole
    ldr w9, [x19, #36]
    cmp w23, w9
    cset w0, eq
    CHECK "lectern: one book in the hand", x20
    cbz w23, 2f
    CSTR x0, "minecraft:written_book"
    bl _item_find
    cmp w0, w22
    ldr x9, [sp, #SK_COMP]
    ccmp x9, #0, #4, eq
    cset w0, ne
    CHECK "lectern: with its pages", x20
    mov x0, sp
    bl _item_clear
2:  ADR x0, lec_be
    mov x1, sp
    CKCALL _work_lectern_book
    mov w22, w1
    ldr w9, [x19, #28]
    cmp w0, w9
    cset w0, eq
    CHECK "lectern: the page", x20
    ldr w9, [x19, #28]
    mov w10, #3
    cmp w9, #0
    csel w10, w10, wzr, ge
    cmp w22, w10
    cset w0, eq
    CHECK "lectern: how many pages", x20
    mov x0, sp
    bl _item_clear
    CSTR x0, "Before"
    mov w1, #'x'
    bl still
    CHECK "lectern: what stood before it stays", x20
    CSTR x0, "After"
    mov w1, #'y'
    bl still
    CHECK "lectern: and what stood after it", x20
    ADR x9, lec_be
    ldr x0, [x9, #BE_RAW]
    bl _rt_free
    add x19, x19, #40
    add w20, w20, #1
    ADR x9, lec_cases_end
    cmp x19, x9
    b.lo 1b
    LEAVE

; the choice on a server: menu, how many there are, the chosen, the new one; told, sound (0 none), chosen after
picks:
    .long MK_STONECUTTER, 5, -1, 3,  1, 1, 3
    .long MK_STONECUTTER, 5, 3, 3,   0, 0, 3        ; the same again
    .long MK_STONECUTTER, 5, 3, 7,   1, 1, 3        ; an empty cell sounds too
    .long MK_LOOM, 5, -1, 4,         1, 2, 4
    .long MK_LOOM, 5, 4, 4,          1, 2, 4        ; here the same one again counts
    .long MK_LOOM, 5, 4, 5,          0, 0, 4
    .long MK_LECTERN, 0, 0, 2,       1, 0, 0        ; a button without a list
picks_end:
.p2align 2
test_picks:
    ENTER
    ; the sounds of our own menus, from test_vanilla: each case with a button that was taken made one
    ADR x9, uisnd
    ldr w9, [x9, #12]
    cmp w9, #0
    cset w0, gt
    CHECK "a button in a world of our own sounds", xzr
    adr x19, picks
1:  ADR x20, mn
    ADR x21, _work_wv
    ADR x22, uisnd
    str wzr, [x22]
    str wzr, [x22, #12]
    ldp w9, w10, [x19]
    str w9, [x20, #MN_KIND]
    str w10, [x21, #WV_COUNT]
    ldp w9, w1, [x19, #8]
    str w9, [x21, #WV_SEL]
    mov x0, x20
    CKCALL _work_pick
    ldp w9, w10, [x19, #16]
    ldr w11, [x19, #24]
    ldr w12, [x21, #WV_SEL]
    cmp w0, w9
    ccmp w12, w11, #0, eq
    cset w0, eq
    mov w23, w10
    adr x9, picks
    sub x2, x19, x9
    CHECK "told, and chosen after", x2
    ldr w9, [x22, #12]
    cmp w23, #0
    cset w10, ne
    cmp w9, w10
    b.ne 4f
    cbz w23, 5f
    cmp w23, #1
    b.ne 2f
    CSTR x0, "minecraft:ui.stonecutter.select_recipe"
    b 3f
2:  CSTR x0, "minecraft:ui.loom.select_pattern"
3:  bl _snd_find
    ldp w9, w10, [x22]
    ldr w11, [x22, #8]
    MOV32 w12, 0x3e800000               ; 0.25
    MOV32 w13, 0x3f800000
    cmp w0, #0
    ccmp w0, w9, #0, gt
    ccmp w10, w12, #0, eq
    ccmp w11, w13, #0, eq
    b.eq 5f
4:  mov w0, #0
    b 6f
5:  mov w0, #1
6:  adr x9, picks
    sub x2, x19, x9
    CHECK "its sound", x2
    add x19, x19, #28
    adr x9, picks_end
    cmp x19, x9
    b.lo 1b
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset w0, eq
    CHECK "the pack opens", xzr
    bl _recipe_init
    ADR x0, vt
    mov x1, #0
    CKCALL _work_init
    cmp w0, #0
    cset w0, eq
    CHECK "work starts", xzr
    CSTR x0, "minecraft:anvil"
    bl _blk_find
    ADR x9, wasblock
    str w0, [x9]
    CSTR x0, "minecraft:anvil[facing=west]"
    bl _st_find
    ADR x9, anvilstate
    str w0, [x9]
    CSTR x0, "minecraft:bookshelf"
    bl _st_find
    ADR x9, shelfstate
    str w0, [x9]
    bl test_cases
    bl test_oracle
    bl test_vanilla
    bl test_picks
    bl test_lectern
    CSTR x0, "work"
    bl _t_done
    LEAVE
