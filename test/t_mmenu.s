; mountmenu.s with the menu's own clicks and the real pack: which slots each animal has, what goes in, quick moves, the
; sounds, and that no click makes or loses an item. Values from crates/horizon-client/src/game/interface/mount_menu.rs.
;   build/t_mmenu/run.sh (menu.s needs build/patches/horse-menu.patch)
.include "test.inc"
.include "parity.inc"
.set MK_MOUNT, 22
.set SLK_MOUNT, 9
.set ENB, 4096
.set P_BITS, EN_DATA0+8
.set EF2_BABY, 1 << 7
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,en,ENB,4
.zerofill __DATA,__bss,saddle,SK_SIZE,4
.zerofill __DATA,__bss,box,54*SK_SIZE,4
.zerofill __DATA,__bss,tmp,SK_SIZE,4
.zerofill __DATA,__bss,vtmp,256,4
.zerofill __DATA,__bss,snd,4,2                  ; the last sound, and how many
.zerofill __DATA,__bss,nsnd,4,2
.zerofill __DATA,__bss,opened,4,2
.zerofill __DATA,__bss,cmds,4,2
.zerofill __DATA,__bss,near,4,2
.zerofill __DATA,__bss,dropped,4,2
.zerofill __DATA,__bss,seed,8,3
.globl _mount_kind, _play_me
.zerofill __DATA,__common,_mount_kind,1024,2
.zerofill __DATA,__common,_play_me,4096,3

FN _ent_by_id
FN _play_ent
    cmp w0, #77
    ADR x9, en
    csel x0, x9, xzr, eq
    ret
FN _mount_saddle
    ADR x0, saddle
    ret
FN _sv_open_vehicle                 ; as survive.s
    ENTER
    ADR x9, opened
    str w0, [x9]
    ADR x0, mn
    mov w4, w2
    mov x3, x1
    mov w1, #MK_MOUNT
    ADR x2, iv
    mov x5, #0
    mov w6, #0
    mov x7, #0
    bl _menu_open_items
    LEAVE
FN _veh_menu_valid
    ADR x9, near
    ldr w0, [x9]
    ret
FN _lvl_sound
    ADR x9, snd
    str w1, [x9]
    ADR x9, nsnd
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _play_command
    ADR x9, cmds
    str w0, [x9]
    ret
FN _rm_name
FN _name_get
FN _stat_crafted
    mov x0, #0
    ret
FN _gui_tr
    ret
dropfn:
    ldr w9, [x0, #SK_COUNT]
    ADR x10, dropped
    ldr w11, [x10]
    add w11, w11, w9
    str w11, [x10]
    ret

; put(x0 SK*, x1 name, w2 n)
put:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    str w0, [x19, #SK_ITEM]
    str w20, [x19, #SK_COUNT]
    str xzr, [x19, #SK_COMP]
    LEAVE
.macro SLOT n, name, c=1
    ADR x9, mn
    ldr x0, [x9, #MN_SLOTS+(\n)*MS_SIZE+MS_STACK]
    CSTR x1, "minecraft:\name"
    mov w2, #\c
    bl put
.endm
; IS n, name, c: slot n has exactly that; c 0 = empty
.macro IS n, name, c, text
    ADR x9, mn
    ldr x0, [x9, #MN_SLOTS+(\n)*MS_SIZE+MS_STACK]
    CSTR x1, "minecraft:\name"
    mov w2, #\c
    bl is
    CHECK "\text", #\n
.endm
is:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    ldp w9, w10, [x19, #SK_ITEM]
    cbz w20, 1f
    cmp w9, w0
    ccmp w10, w20, #0, eq
    cset w0, eq
    LEAVE
1:  cmp w10, #0
    cset w0, le
    LEAVE
.macro CLICK n, b, m
    ADR x0, mn
    mov w1, #\n
    mov w2, #\b
    mov w3, #\m
    CKCALL _menu_click
.endm
.macro WIPEALL
    ADR x0, iv
    mov x1, #IV_SIZE
    bl _bzero
    ADR x0, saddle
    mov x1, #SK_SIZE
    bl _bzero
    ADR x0, en+EN_EQUIP
    mov x1, #6*SK_SIZE
    bl _bzero
    ADR x0, box
    mov x1, #54*SK_SIZE
    bl _bzero
    ADR x9, nsnd
    str wzr, [x9]
.endm
.macro SOUND name, n, text
    CSTR x0, "minecraft:\name"
    bl _snd_find
    ADR x9, snd
    ldr w9, [x9]
    ADR x10, nsnd
    ldr w10, [x10]
    cmp w9, w0
    ccmp w10, #\n, #0, eq
    cset w0, eq
    CHECK "\text", x10
.endm
; KINDOF name: the entity is one
.macro KINDOF name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, en
    str w0, [x9, #EN_TYPE]
.endm
; REMOTE columns, want: opens a server's
.macro REMOTE cols, want, text
    mov w0, #77
    MOV32 w1, \cols
    mov w2, #54
    CKCALL _mmenu_remote
    mov w19, w0
    cmp w0, #\want
    cset w0, eq
    CHECK "\text", x19
.endm
.macro REMOPEN
    ADR x0, mn
    mov w1, #MK_MOUNT
    ADR x2, iv
    ADR x3, box
    mov w4, w19
    mov x5, #0
    mov w6, #0
    mov x7, #0
    CKCALL _menu_open_items
.endm
; AT n, x, y, kind, arg
.macro AT n, x, y, kind, arg
    ADR x9, mn+MN_SLOTS+\n*MS_SIZE
    ldrsh w10, [x9, #MS_X]
    ldrsh w11, [x9, #MS_Y]
    ldrb w12, [x9, #MS_KIND]
    ldrb w13, [x9, #MS_ARG]
    mov w14, #\x
    mov w15, #\y
    cmp w10, w14
    ccmp w11, w15, #0, eq
    ccmp w12, #\kind, #0, eq
    ccmp w13, #\arg, #0, eq
    cset w0, eq
    CHECK "place and kind", #\n
.endm
.macro N want
    ADR x9, mn
    ldr w9, [x9, #MN_NSLOTS]
    cmp w9, #\want
    cset w0, eq
    CHECK "slots", x9
.endm

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP mmenu: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  ADR x20, en
    mov w9, #77
    str w9, [x20, #EN_ID]
    MOV32 w9, 0x41a00000
    str w9, [x20, #EN_HEALTH]
    KINDOF horse
    ADR x9, _mount_kind
    mov w10, #31
    str w10, [x9, w0, uxtw #2]
    ; not tame, a baby, dead: nothing opens
    ADR x0, en
    CKCALL _mmenu_open
    cmp w0, #0
    cset w0, eq
    CHECK "a wild one keeps its secrets", xzr
    mov w9, #2                      ; PB_TAME
    str w9, [x20, #P_BITS]
    mov w9, #EF2_BABY
    str w9, [x20, #EN_FLAGS]
    ADR x0, en
    CKCALL _mmenu_open
    cmp w0, #0
    cset w0, eq
    CHECK "a foal has none", xzr
    str wzr, [x20, #EN_FLAGS]
    str wzr, [x20, #EN_HEALTH]
    ADR x0, en
    CKCALL _mmenu_open
    cmp w0, #0
    cset w0, eq
    CHECK "nor a dead one", xzr
    MOV32 w9, 0x41a00000
    str w9, [x20, #EN_HEALTH]
    ; ---- our own horse
    WIPEALL
    ADR x0, en
    CKCALL _mmenu_open
    ADR x9, opened
    ldr w9, [x9]
    cmp w9, #77
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "a tamed one opens", x9
    N 38
    AT 0, 8, 18, SLK_MOUNT, 7
    AT 1, 8, 36, SLK_MOUNT, 5
    AT 2, 8, 84, SLK_NORMAL, 0
    AT 29, 8, 142, SLK_NORMAL, 0
    AT 37, 152, 142, SLK_NORMAL, 0
    ; quick moves, slots 29..37 are the hotbar
    SLOT 29, saddle
    CLICK 29, 0, CK_QUICK_MOVE
    IS 0, saddle, 1, "a saddle goes on"
    IS 29, saddle, 0, "and leaves the hand"
    SOUND entity.horse.saddle, 1, "the saddle's sound"
    SLOT 30, iron_horse_armor
    CLICK 30, 0, CK_QUICK_MOVE
    IS 1, iron_horse_armor, 1, "armour goes on"
    SOUND entity.horse.armor, 2, "the armour's sound"
    SLOT 31, diamond_horse_armor
    CLICK 31, 0, CK_QUICK_MOVE
    IS 1, iron_horse_armor, 1, "a second one does not"
    IS 2, diamond_horse_armor, 1, "it goes up into the rows"
    CLICK 2, 0, CK_QUICK_MOVE
    IS 29, diamond_horse_armor, 1, "and down again"
    CLICK 0, 0, CK_QUICK_MOVE
    IS 37, saddle, 1, "the saddle comes back from the end"
    ADR x9, saddle
    ldr w9, [x9, #SK_COUNT]
    cmp w9, #0
    cset w0, eq
    CHECK "the horse has it no more", x9
    SOUND entity.horse.armor, 2, "taking off is silent"
    ; by hand
    CLICK 29, 0, CK_PICKUP
    CLICK 0, 0, CK_PICKUP
    IS 0, saddle, 0, "armour is no saddle"
    CLICK 1, 0, CK_PICKUP
    IS 1, diamond_horse_armor, 1, "one armour for another"
    SOUND entity.horse.armor, 2, "without a sound"
    CLICK 29, 0, CK_PICKUP
    IS 29, iron_horse_armor, 1, "the old one"
.irp i, stone, white_carpet, wolf_armor, iron_chestplate, saddle
    CLICK 1, 0, CK_THROW            ; empty it
    SLOT 40-10, \i
    CLICK 30, 0, CK_PICKUP
    CLICK 1, 0, CK_PICKUP
    IS 1, \i, 0, "not for a horse: \i"
    CLICK 30, 0, CK_PICKUP
    SLOT 30, air, 0
.endr
    ; hotbar keys and 64 at once
    SLOT 30, saddle, 5
    CLICK 0, 1, CK_SWAP
    IS 0, saddle, 1, "one of five by number key"
    IS 30, saddle, 4, "four stay"
    ; valid
    mov w9, #1
    ADR x10, near
    str w9, [x10]
    mov w0, #77
    CKCALL _mmenu_valid
    cmp w0, #1
    cset w0, eq
    CHECK "it stays open", xzr
    ADR x10, near
    str wzr, [x10]
    mov w0, #77
    CKCALL _mmenu_valid
    cmp w0, #0
    cset w0, eq
    CHECK "not from afar", xzr
    ADR x10, near
    mov w9, #1
    str w9, [x10]
    ADR x20, en
    str wzr, [x20, #EN_HEALTH]
    mov w0, #77
    CKCALL _mmenu_valid
    cmp w0, #0
    cset w0, eq
    CHECK "nor when it dies", xzr
    mov w0, #78
    CKCALL _mmenu_valid
    cmp w0, #0
    cset w0, eq
    CHECK "nor when it is gone", xzr

    ; ---- a server's
    WIPEALL
    KINDOF donkey
    REMOTE 5, 17, "a donkey with a chest"
    REMOPEN
    N 53
    AT 0, 8, 18, SLK_MOUNT, 7
    AT 1, -2000, -2000, SLK_LOCKED, 0
    AT 2, 80, 18, SLK_NORMAL, 0
    AT 6, 152, 18, SLK_NORMAL, 0
    AT 16, 152, 54, SLK_NORMAL, 0
    AT 17, 8, 84, SLK_NORMAL, 0
    SLOT 44, iron_horse_armor
    CLICK 44, 0, CK_QUICK_MOVE
    IS 2, iron_horse_armor, 1, "what it cannot wear goes into its chest"
    SLOT 44, saddle
    CLICK 44, 0, CK_QUICK_MOVE
    IS 0, saddle, 1, "its saddle"
    SLOT 44, saddle
    CLICK 44, 0, CK_QUICK_MOVE
    IS 3, saddle, 1, "the next into the chest"
    CLICK 2, 0, CK_QUICK_MOVE
    IS 52, iron_horse_armor, 1, "out of it to the end"
    ADR x9, nsnd
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    CHECK "a server plays its own sounds", x9
    ; no item is made or lost: 40000 clicks
    ADR x9, seed
    mov x10, #12345
    str x10, [x9]
    ADR x0, mn
    ADR x1, dropfn
    mov x2, #0
    bl _menu_set_drop
    SLOT 20, stone, 64
    SLOT 21, stone, 37
    SLOT 22, saddle, 3
    SLOT 5, iron_horse_armor, 1
    bl total
    mov w21, w0
    MOV32 w22, 40000
2:  mov w0, #55
    bl rnd
    sub w23, w0, #1
    cmp w23, #53
    b.ne 3f
    mov w23, #-999
3:  mov w0, #7
    bl rnd
    mov w24, w0
    mov w0, #2
    cmp w24, #CK_SWAP
    mov w9, #9
    csel w0, w9, w0, eq
    bl rnd
    mov w2, w0
    ADR x0, mn
    mov w1, w23
    mov w3, w24
    cmp w3, #CK_CLONE
    b.eq 4f
    CKCALL _menu_click
4:  bl total
    cmp w0, w21
    b.ne 5f
    subs w22, w22, #1
    b.ne 2b
5:  cmp w22, #0
    cset w0, eq
    CHECK "40000 clicks keep every item", x22
    ADR x9, box
    ldp w10, w11, [x9, #SK_ITEM]
    cmp w11, #1
    cset w0, le
    CHECK "never two saddles on it", x11

    WIPEALL
    KINDOF llama
    REMOTE 3, 11, "a llama of strength three"
    REMOPEN
    N 47
    AT 0, -2000, -2000, SLK_LOCKED, 0
    AT 1, 8, 36, SLK_MOUNT, 5
    AT 10, 116, 54, SLK_NORMAL, 0
    SLOT 11, white_carpet
    CLICK 11, 0, CK_QUICK_MOVE
    IS 1, white_carpet, 1, "a llama wears a carpet"
    SLOT 11, saddle
    CLICK 11, 0, CK_QUICK_MOVE
    IS 0, saddle, 0, "no saddle on a llama"
    IS 2, saddle, 1, "but in its chest"
    KINDOF nautilus
    WIPEALL
    REMOTE 0, 2, "a nautilus"
    REMOPEN
    SLOT 2, iron_nautilus_armor
    CLICK 2, 0, CK_QUICK_MOVE
    IS 1, iron_nautilus_armor, 1, "its own armour"
    KINDOF horse
    REMOTE -3, 2, "less than none is none"
    REMOTE 17, 53, "as many as there is room for"
    REMOTE 18, 0, "more than there is room for"
    REMOTE 0x7fffffff, 0, "nonsense"
    KINDOF cow
    REMOTE 0, 0, "a cow has none"
    mov w0, #5
    mov w1, #0
    mov w2, #54
    CKCALL _mmenu_remote
    cmp w0, #0
    cset w0, eq
    CHECK "nobody there", xzr
    ; E on what the server says the player rides
.macro RIDE name, want
    KINDOF \name
    ADR x9, cmds
    str wzr, [x9]
    CKCALL _mmenu_ridden
    ADR x9, cmds
    ldr w9, [x9]
    cmp w0, #\want
    mov w10, #5*\want
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "E on a \name", x9
.endm
    RIDE horse, 0                   ; PM_VEHICLE is 0, not 77
    ADR x9, _play_me
    mov w10, #77
    str w10, [x9, #124]             ; PM_VEHICLE
    RIDE horse, 1
    RIDE camel, 1
    RIDE oak_chest_boat, 1
    RIDE bamboo_chest_raft, 1
    RIDE oak_boat, 0
    RIDE pig, 0
    RIDE minecart, 0
    ADR x9, _play_me
    mov w10, #-1
    str w10, [x9, #124]
    RIDE horse, 0
    CSTR x0, "mmenu"
    bl _t_done
    LEAVE

; total() -> w0 items in the slots, in the hand and dropped
total:
    ADR x9, mn
    ldr w10, [x9, #MN_NSLOTS]
    ldr w0, [x9, #MN_CARRIED+SK_COUNT]
    add x11, x9, #MN_SLOTS
1:  ldr x12, [x11], #MS_SIZE
    ldr w12, [x12, #SK_COUNT]
    cmp w12, #0
    csel w12, w12, wzr, gt
    add w0, w0, w12
    subs w10, w10, #1
    b.ne 1b
    ADR x9, dropped
    ldr w9, [x9]
    add w0, w0, w9
    ret
; rnd(w0 n) -> 0..n-1
rnd:
    ADR x9, seed
    ldr x10, [x9]
    MOV64 x11, 0x5851f42d4c957f2d
    mul x10, x10, x11
    add x10, x10, #1
    str x10, [x9]
    lsr x10, x10, #33
    udiv w11, w10, w0
    msub w0, w11, w0, w10
    ret
