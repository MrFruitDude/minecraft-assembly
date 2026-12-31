; deathmsg.s behind the real vitals.s, over the stub level:
;   tools/t.sh deathmsg vitals combat item pack rng jmath nbt json score netbuf
; Keys and arguments marked (hz) are the results Horizon's own tests expect: combat/death_message_tests.rs,
; scoreboard.rs, items/combat tests, explosion.rs; the others follow from the rules in combat.rs by hand. No text of
; the game is written here: expected words are looked up in the language file of the pack.
; Needs build/pack/26.4.1.pack; prints SKIP without it.
.include "test.inc"
.include "test/stub_vitals.s"
.include "score.inc"

.set NMOBS, 8
.zerofill __DATA,__bss,tnw,64,3
.zerofill __DATA,__bss,tline,1024,3
.zerofill __DATA,__bss,tbuf,1024,3
.zerofill __DATA,__bss,mobs,NMOBS*EN_SIZE,4
.zerofill __DATA,__bss,dp,160,3
.zerofill __DATA,__bss,line,1024,3
.zerofill __DATA,__bss,want,1024,3
.zerofill __DATA,__bss,given,8,3            ; what every entity is called, a cstr, 0 = nothing
.zerofill __DATA,__bss,givenct,64,3
.zerofill __DATA,__bss,told,1024,3
.zerofill __DATA,__bss,ntold,8,3
.zerofill __DATA,__common,_sv_inv,IV_SIZE,4
.zerofill __DATA,__common,_passive_player_uuid,16,3
.globl _sv_inv, _passive_player_uuid
.set P_BITS, EN_DATA0 + 8           ; passive.s
.set P_OWNER, EN_EXTRA
.set PET, 2 + 64                    ; PB_TAME, PB_OWNED

; ---- stand-ins for gui.s and entity.s
FN _gui_trd
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lang_get
    ldr x9, [sp, #16]
    cmp x0, #0
    csel x0, x9, x0, eq
    ldp x29, x30, [sp], #32
    ret
FN _gui_tr_or0
    b _lang_get
FN _ent_by_id
    ADR x9, mobs
    mov w10, #NMOBS
1:  ldr w11, [x9, #EN_ID]
    ldr w12, [x9, #EN_FLAGS]
    tst w12, #EF2_REMOVED
    ccmp w11, w0, #0, eq
    b.eq 2f
    add x9, x9, #EN_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov x9, #0
2:  mov x0, x9
    ret
; ---- and for entname.s and the saved board
FN _name_get
    ADR x9, given
    ldr x9, [x9]
    ADR x0, givenct
    str x9, [x0, #CT_TEXT]
    cmp x9, #0
    csel x0, x0, xzr, ne
    ret
FN _name_display
    ENTER 128
    mov x19, x1
    mov x20, x2
    ADR x9, given
    ldr x1, [x9]
    cbnz x1, 3f
    mov x21, x0
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x21, #EN_TYPE]
    bl _reg_name
    add x0, x0, #10                 ; behind "minecraft:"
    str x0, [sp]
    add x0, sp, #16
    mov x1, #100
    CSTR x2, "entity.minecraft.%s"
    bl _snprintf
    add x0, sp, #16
    bl _gui_trd
    mov x1, x0
3:  mov x0, x19
    mov x2, x20
    bl _strlcpy
    LEAVE
FN _save_dat_read
    mov x0, #0
    ret
FN _save_dat_write
    mov w0, #0
    ret
Hears:                              ; the owner's chat
    ADR x9, ntold
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x1, x0
    ADR x0, told
    mov x2, #1024
    b _strlcpy

; Mob(w0 slot, x1 type, s0 max health, 0 = no living thing): its id is 41 + slot
Mob:
    ENTER
    mov w23, w0
    mov x24, x1
    fmov s8, s0
    mov w9, #EN_SIZE
    ADR x10, mobs
    umaddl x25, w23, w9, x10
    mov x0, x25
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x24
    bl _ent_find
    str w0, [x25, #EN_TYPE]
    add w9, w23, #41
    str w9, [x25, #EN_ID]
    stp s8, s8, [x25, #EN_HEALTH]
    LEAVE
.macro MOB slot, type, hp=20.0
    CSTR x1, "minecraft:\type"
    mov w0, #\slot
    FK s0, \hp
    bl Mob
.endm
.macro MP r, slot
    ADR \r, mobs + \slot*EN_SIZE
.endm
; a hit through vitals.s: full health and no protection from the last one, so all of it lands
.macro BLOW type, amount, by=xzr, direct=xzr
    mov x23, \by
    mov x24, \direct
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w1, w0
    SETI VT_INVUL, 0
    FK s0, 20.0
    str s0, [x19, #VT_HEALTH]
    FK s0, \amount
    mov x0, x19
    mov x2, x23
    mov x3, #0
    mov x4, x24
    CKCALL _vit_hurt_by
    IS0 "\type counts", 1
.endm
; a hit handed straight to the history, with a fall distance
.macro HIT type, amount, fall, by=xzr, direct=xzr
    mov x23, \by
    mov x24, \direct
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    FK s0, \amount
    DK d1, \fall
    mov x1, x23
    mov x2, x24
    mov x3, x22
    mov x4, x20
    mov x5, x21
    CKCALL _dm_hit
.endm
.macro WAIT n
    mov w23, #\n
Lw\@:
    mov x0, #0
    mov x1, #0
    bl _dm_tick
    subs w23, w23, #1
    b.ne Lw\@
.endm
; ends the fight and compares the key and the number of arguments
.macro TELLS name, key, n
    ADR x0, dp
    CSTR x1, "Victim"
    CKCALL _dm_parts
    CSTR x1, "\key"
    CSTR x2, "\name"
    mov w3, #\n
    bl Tells
.endm
.macro ARG name, i, text
    ADR x9, dp
    ldr x0, [x9, #(136 + 8*\i)]
    CSTR x1, "\text"
    CSTR x2, "\name"
    bl Same
.endm
.macro ARGTR name, i, key           ; the argument is this translation
    CSTR x0, "\key"
    bl _gui_trd
    mov x1, x0
    ADR x9, dp
    ldr x0, [x9, #(136 + 8*\i)]
    CSTR x2, "\name"
    bl Same
.endm
; Same(x0 got, x1 expected, x2 what)
Same:
    ENTER
    mov x23, x0
    mov x24, x1
    mov x25, x2
    bl _strcmp
    mov w26, w0
    cbz w0, 1f
    sub sp, sp, #32
    stp x25, x23, [sp]
    str x24, [sp, #16]
    CSTR x0, "%s: got '%s', expected '%s'\n"
    bl _printf
    add sp, sp, #32
1:  cmp w26, #0
    cset w0, eq
    mov x1, x25
    mov x2, #0
    bl _t_check
    LEAVE
; Tells(x1 key, x2 what, w3 n)
Tells:
    ENTER
    mov w23, w3
    mov x24, x2
    ADR x0, dp
    bl Same
    ADR x9, dp
    ldr w9, [x9, #128]
    cmp w9, w23
    cset w0, eq
    mov x1, x24
    mov x2, x9
    bl _t_check
    LEAVE
; Name(x0 SK*, x1 item, x2 name): one of the item, with a custom name as plain text
Name:
    ENTER 128
    mov x19, x0
    mov x20, x2
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov w2, #1
    mov x0, x19
    bl _item_set
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ldrb w9, [x20]
    cmp w9, #'{'
    b.eq 1f
    mov x0, sp
    CSTR x1, "minecraft:custom_name"
    mov x2, x20
    bl _nbtw_string
    b 2f
1:  mov x0, sp                      ; {"text":"My ","extra":["Sword"]}
    CSTR x1, "minecraft:custom_name"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "text"
    CSTR x2, "My "
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "extra"
    mov w2, #8
    mov w3, #1
    bl _nbtw_list
    mov x0, sp
    mov x1, #0
    CSTR x2, "Sword"
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
2:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #64
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE
.macro NAMED item, name
    CSTR x1, "minecraft:\item"
    CSTR x2, "\name"
    bl Name
.endm

; EVENTS "what", "word in the line", w hover action or "", key, value, click url or "": the line as a component
.macro EVENTS what, word, hover, key, value, url
    CSTR x0, "\word"
    CSTR x1, "\hover"
    CSTR x2, "\key"
    CSTR x3, "\value"
    CSTR x4, "\url"
    CSTR x5, "\what"
    bl Events
.endm
.set T_NV, 48
Line:                               ; the finished line, its component in tnw
    ENTER
    ADR x0, tline
    mov x1, #1024
    CSTR x2, "Victim"
    CKCALL _dm_message
    ADR x19, tnw
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CKCALL _dm_tag
    ; _dm_say hands exactly that to the chat
    ADR x9, _ui_link
    str xzr, [x9]
    ADR x0, tline
    mov w1, #1
    CKCALL _dm_say
    cmp w0, #0
    cset w0, eq
    CHECK "nobody to say it to", #0
    ADR x9, _ui_link
    ADR x10, Heard
    str x10, [x9]
    ADR x9, theard
    str wzr, [x9]
    ADR x0, tline
    mov w1, #1
    CKCALL _dm_say
    ADR x9, theard
    ldr w9, [x9]
    and w0, w0, w9
    CHECK "the chat gets the line and its component", #0
    LEAVE
Heard:                              ; w0 LQ_SAY, x1 cstr, w2 flags, x3 PP*
    ENTER
    mov x20, x3
    cmp w0, #2
    ccmp w2, #1, #0, eq
    cset w21, eq
    ADR x9, tline
    cmp x1, x9
    csel w21, w21, wzr, eq
    mov x0, x1
    bl _strlen
    ldp w9, w10, [x20, #8 + 12]     ; one part, from 0 to the end
    cmp w9, #0
    ccmp w10, w0, #0, eq
    csel w21, w21, wzr, eq
    ldr w9, [x20]
    cmp w9, #1
    csel w21, w21, wzr, eq
    ADR x9, tnw
    ldp x1, x2, [x9]
    ldr x0, [x20, #8]
    ldr w9, [x20, #8 + 8]
    cmp x2, x9
    csel w21, w21, wzr, eq
    bl _memcmp
    cmp w0, #0
    csel w21, w21, wzr, eq
    ADR x9, theard
    str w21, [x9]
    LEAVE
.zerofill __DATA,__bss,theard,4,2
Events:
    ENTER 32 + 4*T_NV
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    ADR x9, tnw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #32
    bl _nb_nbt_trusted
    cmp w0, #10
    cset w0, eq
    CHECK "the line is a component", #0
    mov x0, sp
    bl _nb_left
    cmp x0, #0
    cset w0, eq
    CHECK "and nothing behind it", #0
    ADR x0, tbuf
    mov x1, #1024
    add x2, sp, #32
    mov x3, #0
    mov w4, #0
    bl _nb_text
    ADR x0, tbuf
    ADR x1, tline
    mov x2, x24
    bl Same
    ADR x0, tline
    mov x1, x19
    bl _strstr
    ADR x9, tline
    sub x3, x0, x9
    ADR x0, tbuf
    mov x1, #1024
    add x2, sp, #32
    add x4, sp, #32 + T_NV
    bl _nb_text_at
    CHECK "the word is there", #0
    ldr w9, [sp, #32 + T_NV + 16]
    ldrb w10, [x20]
    cbnz w10, 1f
    cmp w9, #0
    cset w0, eq
    CHECK "no hover", #0
    b 2f
1:  add x0, sp, #32 + 3*T_NV
    add x1, sp, #32 + T_NV
    CSTR x2, "action"
    bl _nbtr_get
    add x0, sp, #32 + 3*T_NV
    mov x1, x20
    bl _nbtr_is
    CHECK "the kind of hover", #0
    add x0, sp, #32 + 3*T_NV
    add x1, sp, #32 + T_NV
    mov x2, x21
    bl _nbtr_get
    add x0, sp, #32 + 3*T_NV
    mov x1, x22
    bl _nbtr_is
    CHECK "what it shows", #0
2:  ldr w9, [sp, #32 + 2*T_NV + 16]
    ldrb w10, [x23]
    cbnz w10, 3f
    cmp w9, #0
    cset w0, eq
    CHECK "no click", #0
    LEAVE
3:  add x0, sp, #32 + 3*T_NV
    add x1, sp, #32 + 2*T_NV
    CSTR x2, "url"
    bl _nbtr_get
    add x0, sp, #32 + 3*T_NV
    mov x1, x23
    bl _nbtr_is
    CHECK "the link", #0
    LEAVE

FN _main
    ENTER 0
    ADR x19, vt
    ADR x20, pl
    ADR x21, _stub_level
    ADR x22, iv
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 9f
1:  mov w0, #42
    bl _vit_seed
    mov x0, x19
    CKCALL _vit_init
    CKCALL _dm_init
    bl Attackers
    bl Items
    bl Falls
    bl Places
    bl Forgetting
    bl Blasts
    bl Lines
    bl RealFall
    bl Pets
    bl Seats
9:  CSTR x0, "deathmsg"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- who did it
Attackers:
    BEGIN
    bl Fresh
    TELLS "nothing recorded", "death.attack.generic", 1
    ARG "the player", 0, "Victim"
    MOB 0, zombie
    MOB 1, skeleton
    MOB 2, arrow, 0.0
    MOB 3, fireball, 0.0
    MOB 4, splash_potion, 0.0
    MOB 5, witch
    bl Fresh
    MP x9, 0
    bl _dm_known
    IS0 "nothing known about a saved death", 0
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    bl _dm_known
    IS0 "known after a hit", 1
    TELLS "slain", "death.attack.mob", 2
    ARGTR "by a zombie", 1, "entity.minecraft.zombie"
    TELLS "asked again", "death.attack.generic", 1
    bl Fresh
    MP x9, 1
    MP x10, 2
    BLOW arrow, 3.0, x9, x10
    TELLS "shot", "death.attack.arrow", 2
    ARGTR "by the skeleton, not the arrow", 1, "entity.minecraft.skeleton"
    bl Fresh
    MP x10, 2
    BLOW arrow, 3.0, xzr, x10
    TELLS "shot by nobody", "death.attack.arrow", 2
    ARGTR "names the arrow", 1, "entity.minecraft.arrow"
    ; an old caller without the direct entity
    bl Fresh
    BLOW arrow, 3.0
    TELLS "arrow from nowhere", "death.attack.arrow", 1
    bl Fresh
    mov x9, #1
    MP x10, 2
    BLOW arrow, 3.0, x9, x10
    TELLS "their own arrow", "death.attack.arrow", 2
    ARG "names the player", 1, "Victim"
    bl Fresh
    MP x9, 0
    MP x10, 3
    BLOW fireball, 5.0, x9, x10
    TELLS "fireball (hz)", "death.attack.fireball", 2
    bl Fresh
    MP x10, 3
    BLOW unattributed_fireball, 5.0, xzr, x10
    TELLS "fireball of nobody (hz)", "death.attack.onFire", 2
    bl Fresh
    BLOW bad_respawn_point, 5.0
    TELLS "game design (hz)", "death.attack.badRespawnPoint.message", 2
    ADR x0, want
    mov x1, #1024
    CSTR x2, "[%s]"
    CSTR x3, "death.attack.badRespawnPoint.link"
    stp x0, x1, [sp, #-32]!
    str x2, [sp, #16]
    mov x0, x3
    bl _gui_trd
    mov x3, x0
    ldr x2, [sp, #16]
    ldp x0, x1, [sp], #32
    str x3, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    ADR x9, dp
    ldr x0, [x9, #144]
    ADR x1, want
    CSTR x2, "the link in brackets (hz)"
    bl Same
    ; what absorption takes whole is no part of the story (hz)
    bl Fresh
    SETF VT_ABSORB, 4.0
    MP x9, 5
    BLOW indirect_magic, 4.0, x9
    ISF "absorbed", VT_HEALTH, 20.0
    TELLS "absorbed hits leave no entry", "death.attack.generic", 1
    bl Fresh
    SETF VT_ABSORB, 4.0
    MP x9, 5
    BLOW indirect_magic, 4.0, x9
    MP x10, 4
    BLOW indirect_magic, 4.0, xzr, x10
    TELLS "the potion of nobody (hz)", "death.attack.indirectMagic", 2
    ARGTR "names the second, not the witch (hz)", 1, "entity.minecraft.splash_potion"
    bl Fresh
    SETF VT_ABSORB, 4.0
    MP x9, 5
    BLOW indirect_magic, 4.0, x9
    BLOW drown, 2.0
    TELLS "an absorbed hit still counts as the last attacker", "death.attack.drown.player", 2
    ARGTR "the witch", 1, "entity.minecraft.witch"
    ; a custom name
    bl Fresh
    CSTR x10, "Bob"
    ADR x9, given
    str x10, [x9]
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    ADR x9, given
    str xzr, [x9]                   ; gone by the time the player dies
    TELLS "slain by a named one", "death.attack.mob", 2
    ARG "Bob", 1, "Bob"
    bl Fresh
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    TELLS "slain by one without", "death.attack.mob", 2
    ARGTR "its type", 1, "entity.minecraft.zombie"
    ; environment
    bl Fresh
    BLOW lava, 4.0
    TELLS "lava", "death.attack.lava", 1
    bl Fresh
    BLOW out_of_world, 4.0
    TELLS "void", "death.attack.outOfWorld", 1
    bl Fresh
    BLOW drown, 2.0
    TELLS "drowned", "death.attack.drown", 1
    END

; ---------------------------------------------------------------- the named item
Items:
    BEGIN
    bl Fresh
    MOB 0, zombie
    MP x0, 0
    add x0, x0, #EN_EQUIP
    NAMED iron_sword, "My Sword"
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    TELLS "with a named sword (hz)", "death.attack.mob.item", 3
    ARGTR "zombie", 1, "entity.minecraft.zombie"
    ARG "in brackets", 2, "§f[§r§f§oMy Sword§r§f]§r"
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    MP x9, 0
    mov w10, #EF2_REMOVED
    str w10, [x9, #EN_FLAGS]
    TELLS "a mob that is gone has none", "death.attack.mob", 2
    MOB 0, zombie
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    MP x0, 0
    add x0, x0, #EN_EQUIP
    NAMED iron_sword, "{"
    TELLS "read when the message is made", "death.attack.mob.item", 3
    ARG "all parts of the component", 2, "§f[§r§f§oMy Sword§r§f]§r"
    MOB 0, zombie
    MP x0, 0
    add x0, x0, #EN_EQUIP
    str x0, [sp, #-16]!
    CSTR x0, "minecraft:iron_sword"
    bl _item_find
    mov w1, w0
    mov w2, #1
    ldr x0, [sp], #16
    bl _item_set
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    TELLS "a sword without a name", "death.attack.mob", 2
    ; the color of its rarity
    MP x0, 0
    add x0, x0, #EN_EQUIP
    NAMED trident, "Fork"
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    TELLS "with a rare one", "death.attack.mob.item", 3
    ARG "rare is light blue", 2, "§b[§r§b§oFork§r§b]§r"
    ; the player's own is noted at the hit
    bl Fresh
    mov x0, x22
    NAMED bow, "Oops"
    mov x9, #1
    BLOW arrow, 3.0, x9
    mov x0, x22
    bl _item_clear
    TELLS "their own bow", "death.attack.arrow.item", 3
    ARG "as it was", 2, "§f[§r§f§oOops§r§f]§r"
    ; the same line as a component: hover and click
    bl Fresh
    mov x0, x22
    NAMED bow, "Oops"
    mov x9, #1
    BLOW arrow, 3.0, x9
    mov x0, x22
    bl _item_clear
    bl Line
    EVENTS "own bow", "Oops", "show_item", "id", "minecraft:bow", ""
    EVENTS "own bow", "Victim", "", "", "", ""
    bl Fresh
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    bl Line
    EVENTS "a mob's trident", "Fork", "show_item", "id", "minecraft:trident", ""
    bl Fresh
    BLOW bad_respawn_point, 5.0
    bl Line
    EVENTS "design", "[", "show_text", "value", "MCPE-28723", "https://bugs.mojang.com/browse/MCPE-28723"
    EVENTS "design", "Victim", "", "", "", ""
    bl Fresh
    BLOW cactus, 5.0
    bl Line
    EVENTS "cactus", "Victim", "", "", "", ""
    ; the team's style ends with the name, also for a player who is their own killer
    bl Fresh
    mov x9, #1
    BLOW arrow, 3.0, x9
    ADR x0, dp
    CSTR x1, "§c[C] §cVictim"
    CKCALL _dm_parts
    ARG "the one who died", 0, "§c[C] §cVictim§r"
    ARG "and killed", 1, "§c[C] §cVictim§r"
    bl Fresh
    BLOW cactus, 5.0
    ADR x0, dp
    CSTR x1, "§cVictim§r"
    CKCALL _dm_parts
    ARG "closed already", 0, "§cVictim§r"
    END

; ---------------------------------------------------------------- what the fall began with
Falls:
    BEGIN
    MOB 0, zombie
    MOB 1, zombie
    MOB 2, skeleton
    bl Fresh
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    HIT fall, 8.0, 8.0
    MP x9, 1
    HIT fall, 1.0, 0.0, x9
    TELLS "two zombies are one (hz)", "death.fell.finish", 2
    ARGTR "finished by a zombie", 1, "entity.minecraft.zombie"
    MP x9, 2
    HIT mob_attack, 1.0, 0.0, x9
    HIT fall, 8.0, 8.0
    MP x9, 1
    HIT fall, 1.0, 0.0, x9
    TELLS "doomed by another", "death.fell.assist", 2
    ARGTR "a skeleton", 1, "entity.minecraft.skeleton"
    MP x9, 2
    HIT arrow, 1.0, 0.0, x9
    HIT fall, 30.0, 33.0
    TELLS "shot off a cliff", "death.fell.assist", 2
    ARGTR "by a skeleton", 1, "entity.minecraft.skeleton"
    MP x0, 2
    add x0, x0, #EN_EQUIP
    NAMED bow, "Pusher"
    MP x9, 2
    HIT arrow, 1.0, 0.0, x9
    HIT fall, 30.0, 33.0
    TELLS "with a named bow", "death.fell.assist.item", 3
    ARG "the bow", 2, "§f[§r§f§oPusher§r§f]§r"
    HIT fall, 30.0, 33.0
    TELLS "just a fall", "death.fell.accident.generic", 1
    HIT generic, 1.0, 0.0
    HIT fall, 30.0, 33.0
    TELLS "hurt by nothing, then a fall", "death.fell.killer", 1
    bl _dm_reset                    ; or the skeleton still counts as the last attacker
    HIT fall, 1.0, 5.0
    TELLS "5 blocks are not far", "death.attack.fall", 1
    HIT fall, 1.0, 5.5
    TELLS "5.5 are", "death.fell.accident.generic", 1
    HIT fall, 2.0, 6.0              ; the farthest counts, with the hit before it
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    HIT fall, 9.0, 12.0
    HIT fall, 1.0, 7.0
    TELLS "the farthest fall", "death.fell.assist", 2
    HIT fall, 9.0, 12.0
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    HIT fall, 9.0, 12.0             ; an equal one does not replace it
    TELLS "the first of two equal", "death.fell.accident.generic", 1
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    HIT out_of_world, 4.0, 0.0
    HIT fall, 1.0, 0.0
    TELLS "the void counts as the farthest", "death.fell.assist", 2
    MP x9, 0
    HIT mob_attack, 9.0, 0.0, x9
    HIT fall, 1.0, 40.0
    BLOW lava, 4.0
    TELLS "only a deadly fall asks", "death.attack.lava.player", 2
    ; the hit with a place, when no fall was far
    FLAGS PF_INWATER
    MP x9, 0
    HIT mob_attack, 5.5, 0.0, x9
    FLAGS 0
    HIT fall, 1.0, 4.0
    TELLS "hard hit in water, short fall", "death.fell.assist", 2
    FLAGS PF_INWATER
    MP x9, 0
    HIT mob_attack, 5.0, 0.0, x9
    FLAGS 0
    HIT fall, 1.0, 4.0
    TELLS "not hard enough", "death.attack.fall.player", 2
    END

; ---------------------------------------------------------------- where the fall began
.macro PLACE state, expect
    bl Fresh
    BLOCK "\state", 0, 60, 0
    TICKS 1
    POSY 50.0
    TICKS 1
    HIT fall, 30.0, 33.0
    TELLS "\state", "death.fell.accident.\expect", 1
.endm
Places:
    BEGIN
    PLACE "ladder[facing=north]", ladder    ; the table of Horizon's fall_location test
    PLACE vine, vines
    PLACE weeping_vines, weeping_vines
    PLACE weeping_vines_plant, weeping_vines
    PLACE twisting_vines, twisting_vines
    PLACE twisting_vines_plant, twisting_vines
    PLACE scaffolding, scaffolding
    PLACE cave_vines, other_climbable
    PLACE stone, generic
    PLACE "oak_trapdoor[facing=north,open=true]", generic
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 59, 0
    BLOCK "oak_trapdoor[facing=north,open=true]", 0, 60, 0
    TICKS 1
    POSY 50.0
    HIT fall, 30.0, 33.0
    TELLS "trapdoor over a ladder", "death.fell.accident.ladder", 1
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 59, 0
    BLOCK "oak_trapdoor[facing=south,open=true]", 0, 60, 0
    TICKS 1
    POSY 50.0
    HIT fall, 30.0, 33.0
    TELLS "that faces elsewhere", "death.fell.accident.generic", 1
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 59, 0
    BLOCK "oak_trapdoor[facing=north,open=false]", 0, 60, 0
    TICKS 1
    POSY 50.0
    HIT fall, 30.0, 33.0
    TELLS "or is closed", "death.fell.accident.generic", 1
    bl Fresh
    FLAGS PF_INWATER
    HIT fall, 30.0, 33.0
    TELLS "out of water: the flag, not the block (hz)", "death.fell.accident.water", 1
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 60, 0
    TICKS 1
    BLOCK air, 0, 60, 0
    POSY 50.0
    HIT fall, 30.0, 33.0
    TELLS "a ladder broken since", "death.fell.accident.other_climbable", 1
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 60, 0
    TICKS 1
    POSY 50.0
    FLAGS PF_GROUND
    TICKS 1
    HIT fall, 30.0, 33.0
    TELLS "standing on the ground forgets it", "death.fell.accident.generic", 1
    END

; ---------------------------------------------------------------- time
Forgetting:
    BEGIN
    MOB 0, zombie
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    WAIT 100
    HIT drown, 2.0, 0.0
    TELLS "hurt 100 ticks ago (hz)", "death.attack.drown.player", 2
    bl _dm_reset
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    WAIT 101
    HIT drown, 2.0, 0.0
    TELLS "101 are too long (hz)", "death.attack.drown", 1
    bl _dm_reset
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    WAIT 300
    TELLS "a fight lasts 300 ticks", "death.attack.mob", 2
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    WAIT 301
    TELLS "not 301 (hz)", "death.attack.generic", 1
    bl _dm_reset
    HIT cactus, 1.0, 0.0
    WAIT 100
    TELLS "without an attacker 100", "death.attack.cactus", 1
    HIT cactus, 1.0, 0.0
    WAIT 101
    TELLS "not 101", "death.attack.generic", 1
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    HIT fall, 1.0, 40.0
    WAIT 301
    HIT fall, 1.0, 0.0
    TELLS "an old fall is forgotten", "death.attack.fall", 1
    ; a new life
    MP x9, 0
    HIT mob_attack, 1.0, 0.0, x9
    bl Fresh
    HIT drown, 2.0, 0.0
    TELLS "respawning forgets", "death.attack.drown", 1
    END

; ---------------------------------------------------------------- blasts
Blasts:
    BEGIN
    MOB 0, creeper
    MOB 1, end_crystal, 0.0
    MOB 2, tnt, 0.0
    MOB 3, tnt_minecart, 0.0
    MOB 4, falling_block, 0.0
    bl Fresh
    MP x9, 0
    BLOW player_explosion, 9.0, x9, x9
    TELLS "a creeper", "death.attack.explosion.player", 2
    ARGTR "is named", 1, "entity.minecraft.creeper"
    BLOW drown, 2.0
    TELLS "but went with its blast (hz)", "death.attack.drown", 1
    bl Fresh
    MP x10, 2
    BLOW explosion, 9.0, xzr, x10
    TELLS "TNT of nobody has no name", "death.attack.explosion", 1
    MP x10, 1
    BLOW explosion, 9.0, xzr, x10
    TELLS "a crystal", "death.attack.explosion", 2
    ARGTR "has one", 1, "entity.minecraft.end_crystal"
    MP x10, 3
    BLOW explosion, 9.0, xzr, x10
    TELLS "a TNT minecart", "death.attack.explosion", 2
    ; what does not live starts no fight and gets no credit
    bl Fresh
    MP x9, 4
    BLOW falling_anvil, 9.0, x9
    BLOW drown, 2.0
    TELLS "an anvil earlier", "death.attack.drown", 1
    END

; ---------------------------------------------------------------- the finished line
Lines:
    BEGIN
    MOB 0, zombie
    bl Fresh
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    ADR x0, line
    mov x1, #1024
    CSTR x2, "Victim"
    CKCALL _dm_message
    mov w23, w0
    ; the C library knows %1$s too
    CSTR x0, "entity.minecraft.zombie"
    bl _gui_trd
    mov x24, x0
    CSTR x0, "death.attack.mob"
    bl _gui_trd
    mov x2, x0
    CSTR x9, "Victim"
    stp x9, x24, [sp, #-16]!
    ADR x0, want
    mov x1, #1024
    bl _snprintf
    add sp, sp, #16
    cmp w0, w23
    cset w0, eq
    CHECK "length", x23
    ADR x0, line
    ADR x1, want
    CSTR x2, "slain by a zombie"
    bl Same
    ; a template that asks for more than there is, is shown as written
    bl _dm_reset
    BLOW arrow, 3.0
    ADR x0, line
    mov x1, #1024
    CSTR x2, "Victim"
    CKCALL _dm_message
    CSTR x0, "death.attack.arrow"
    bl _gui_trd
    mov x1, x0
    ADR x0, line
    CSTR x2, "as written"
    bl Same
    ; a small buffer, cut between characters
    MP x9, 0
    BLOW mob_attack, 3.0, x9
    ADR x0, line
    mov w9, #0x55
    strb w9, [x0, #8]
    mov x1, #8
    CSTR x2, "abcde\303\251\303\251"
    CKCALL _dm_message
    IS0 "cut to whole characters", 5
    ADR x9, line
    ldrb w9, [x9, #8]
    IS "nothing past the end", w9, 0x55
    END

; ---------------------------------------------------------------- a whole death
RealFall:
    BEGIN
    bl Fresh
    BLOCK "ladder[facing=north]", 0, 60, 0
    BLOCK stone, 0, 29, 0
    TICKS 1
    mov w23, #30
1:  ldr d0, [x20, #PL_POS+8]
    fmov d1, #1.0
    fsub d0, d0, d1
    str d0, [x20, #PL_POS+8]
    cmp w23, #1
    cset w9, eq
    str w9, [x20, #PL_FLAGS]
    TICKS 1
    subs w23, w23, #1
    b.ne 1b
    ISF "30 blocks are deadly", VT_HEALTH, 0.0
    TELLS "off a ladder", "death.fell.accident.ladder", 1
    ; the same, struck by a zombie at the top
    MOB 0, zombie
    bl Fresh
    BLOCK stone, 0, 29, 0
    TICKS 1
    MP x9, 0
    BLOW mob_attack, 1.0, x9
    SETI VT_INVUL, 0
    mov w23, #30
2:  ldr d0, [x20, #PL_POS+8]
    fmov d1, #1.0
    fsub d0, d0, d1
    str d0, [x20, #PL_POS+8]
    cmp w23, #1
    cset w9, eq
    str w9, [x20, #PL_FLAGS]
    TICKS 1
    subs w23, w23, #1
    b.ne 2b
    ISF "deadly again", VT_HEALTH, 0.0
    TELLS "doomed by a zombie", "death.fell.assist", 2
    END

; ---------------------------------------------------------------- the player's pets (combat.rs tell_owner_pet_died)
; Pet(w0 slot, x1 type): a mob of the player's with an UUID of its own
Pet:
    BEGIN
    mov w23, w0
    FK s0, 20.0
    bl Mob
    mov w9, #EN_SIZE
    ADR x10, mobs
    umaddl x0, w23, w9, x10
    mov w9, #PET
    str w9, [x0, #P_BITS]
    mov x9, #77
    mov x10, #88
    add x11, x0, #P_OWNER
    stp x9, x10, [x11]
    add w11, w23, #500
    stp x11, x9, [x0, #EN_UUID]
    END
.macro PETHIT slot, type, amount, left, by=xzr
    mov x24, \by
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w1, w0
    MP x0, \slot
    FK s0, \left
    str s0, [x0, #EN_HEALTH]
    FK s0, \amount
    mov x2, x24
    CKCALL _dm_mob_hit
.endm
; what was said since the last time: the translation with these arguments, 0 for a type's name behind them
.macro SAID name, key, a1, a2="", a3=""
    CSTR x0, "\key"
    CSTR x1, "\a1"
    CSTR x2, "\a2"
    CSTR x3, "\a3"
    CSTR x4, "\name"
    bl Said
.endm
.macro QUIET name
    ADR x9, ntold
    ldr w0, [x9]
    str wzr, [x9]
    IS0 "\name", 0
.endm
Said:
    ENTER 32
    mov x23, x4
    mov x24, x1
    mov x25, x2
    mov x26, x3
    bl _lang_get
    mov x27, x0
.irp r, x24, x25, x26
    mov x0, \r
    bl _gui_trd                     ; a key becomes its text, all else stays
    mov \r, x0
.endr
    stp x24, x25, [sp]
    str x26, [sp, #16]
    ADR x0, want
    mov x1, #1024
    mov x2, x27
    bl _snprintf                    ; %1$s means the same there
    ADR x9, ntold
    ldr w0, [x9]
    str wzr, [x9]
    IS0 "told once", 1
    ADR x0, told
    ADR x1, want
    mov x2, x23
    bl Same
    LEAVE

Pets:
    BEGIN
    ADR x9, _dm_say_fn
    ADR x10, Hears
    str x10, [x9]
    ADR x9, _passive_player_uuid
    mov x10, #77
    mov x11, #88
    stp x10, x11, [x9]
    ADR x0, _sb_me
    CSTR x1, "Me"
    bl _strcpy
    MOB 0, zombie
    mov w0, #1
    CSTR x1, "minecraft:wolf"
    bl Pet
    MP x9, 0
    PETHIT 1, mob_attack, 3.0, 5.0, x9
    QUIET "it lives"
    MP x9, 0
    PETHIT 1, mob_attack, 3.0, 0.0, x9
    SAID "a wolf slain", "death.attack.mob", "entity.minecraft.wolf", "entity.minecraft.zombie"
    PETHIT 1, lava, 3.0, 0.0
    SAID "the fight ended with it", "death.attack.lava", "entity.minecraft.wolf"
    ; its name keeps its style
    CSTR x10, "§cRex§r"
    ADR x9, given
    str x10, [x9]
    PETHIT 1, drown, 3.0, 0.0
    SAID "a name with its color", "death.attack.drown", "§cRex§r"
    ADR x9, given
    str xzr, [x9]
    ; the player
    mov x9, #1
    PETHIT 1, player_attack, 3.0, 0.0, x9
    SAID "by its owner", "death.attack.player", "entity.minecraft.wolf", "Me"
    ADR x0, _sv_inv
    NAMED iron_sword, "Why"
    mov x9, #1
    PETHIT 1, player_attack, 3.0, 0.0, x9
    SAID "with a named sword", "death.attack.player.item", "entity.minecraft.wolf", "Me", "§f[§r§f§oWhy§r§f]§r"
    ; the player's credit before a mob's that hit it later
    mov x9, #1
    PETHIT 1, player_attack, 1.0, 5.0, x9
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    WAIT 50
    PETHIT 1, drown, 3.0, 0.0
    SAID "the player's credit", "death.attack.drown.player", "entity.minecraft.wolf", "Me"
    mov x9, #1
    PETHIT 1, player_attack, 1.0, 5.0, x9
    WAIT 100
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    PETHIT 1, drown, 3.0, 0.0
    SAID "after 100 ticks the zombie's", "death.attack.drown.player", "entity.minecraft.wolf", "entity.minecraft.zombie"
    ; a shot without a shooter
    PETHIT 1, arrow, 3.0, 0.0
    SAID "an arrow", "death.attack.arrow", "entity.minecraft.wolf", "entity.minecraft.arrow"
    ; falls
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    FK s0, 30.0
    fcvt d0, s0
    MP x9, 1
    str d0, [x9, #EN_FALL]
    PETHIT 1, fall, 27.0, 0.0
    SAID "pushed", "death.fell.assist", "entity.minecraft.wolf", "entity.minecraft.zombie"
    PETHIT 1, fall, 27.0, 0.0
    SAID "fell", "death.fell.accident.generic", "entity.minecraft.wolf"
    MP x9, 1
    str xzr, [x9, #EN_FALL]
    ; two at once
    mov w0, #2
    CSTR x1, "minecraft:cat"
    bl Pet
    MP x9, 0
    PETHIT 2, mob_attack, 1.0, 4.0, x9
    PETHIT 1, drown, 3.0, 0.0
    SAID "the wolf's own fight", "death.attack.drown", "entity.minecraft.wolf"
    PETHIT 2, drown, 3.0, 0.0
    SAID "and the cat's", "death.attack.drown.player", "entity.minecraft.cat", "entity.minecraft.zombie"
    ; more than there is room for: the oldest is forgotten
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    mov w23, #0
1:  mov x0, #0
    mov x1, #0
    bl _dm_tick
    add w9, w23, #900
    MP x10, 2
    str x9, [x10, #EN_UUID]
    PETHIT 2, cactus, 1.0, 4.0
    add w23, w23, #1
    cmp w23, #16
    b.lo 1b
    PETHIT 1, drown, 3.0, 0.0
    SAID "forgotten", "death.attack.drown", "entity.minecraft.wolf"
    ; whose death nobody is told
    MP x9, 1
    add x9, x9, #P_OWNER
    str xzr, [x9]
    PETHIT 1, drown, 3.0, 0.0
    QUIET "another's wolf"
    mov w0, #1
    CSTR x1, "minecraft:wolf"
    bl Pet
    MP x9, 1
    str wzr, [x9, #P_BITS]
    PETHIT 1, drown, 3.0, 0.0
    QUIET "a wild one"
    mov w0, #1
    CSTR x1, "minecraft:horse"
    bl Pet
    PETHIT 1, drown, 3.0, 0.0
    QUIET "a horse"
    END

; ---------------------------------------------------------------- the turns of an open world (serve.s, docs/seat.txt)
.comm _srv_who, 4, 2
.zerofill __DATA,__bss,seat,8192,4
; what _dm_seat names and a guest's seat change places, and w0 is whose turn it is then
Turn:
    ADR x9, _srv_who
    str w0, [x9]
    ADR x9, _dm_seat
    ADR x10, seat
1:  ldp x11, x12, [x9], #16
    cbz x11, 3f
2:  ldrb w13, [x11]
    ldrb w14, [x10]
    strb w14, [x11], #1
    strb w13, [x10], #1
    subs x12, x12, #1
    b.ne 2b
    b 1b
3:  ret
.macro TURN who
    mov w0, #\who
    bl Turn
.endm
; Shows(x3 cstr) -> w0 1 when the component of the death that _dm_message tells now has it
Shows:
    ENTER
    mov x23, x3
    ADR x0, tbuf
    mov x1, #1024
    CSTR x2, "Victim"
    bl _dm_message
    ADR x0, tnw
    bl _nbtw_init
    ADR x0, tnw
    bl _dm_tag
    mov x0, x23
    bl _strlen
    mov x3, x0
    mov x2, x23
    ADR x9, tnw
    ldp x0, x1, [x9]
    bl _memmem
    cmp x0, #0
    cset w23, ne
    ADR x0, tnw
    bl _nbtw_free
    mov w0, w23
    LEAVE
Seats:
    BEGIN
    bl _dm_reset
    MOB 0, zombie
    MOB 1, skeleton
    MP x9, 0
    HIT mob_attack, 3.0, 0.0, x9
    TURN 7
    bl _dm_known
    IS0 "a guest begins without a fight", 0
    MP x9, 1
    HIT arrow, 3.0, 0.0, x9
    TURN 0
    TELLS "the host's fight is his own", "death.attack.mob", 2
    ARGTR "his zombie", 1, "entity.minecraft.zombie"
    TURN 7
    TELLS "and the guest's his", "death.attack.arrow", 2
    ARGTR "his skeleton", 1, "entity.minecraft.skeleton"
    ; the player's clock runs in each turn: 101 ticks end a fight without a living thing
    HIT cactus, 1.0, 0.0
    WAIT 101
    TELLS "his fight is over", "death.attack.generic", 1
    ; the pets' only in the host's: the zombie would have no credit after more than 100 ticks
    TURN 0
    mov w0, #1
    CSTR x1, "minecraft:wolf"
    bl Pet
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    TURN 7
    WAIT 150
    TURN 0
    PETHIT 1, drown, 3.0, 0.0
    SAID "guests do not hurry the pets' clock", "death.attack.drown.player", "entity.minecraft.wolf", "entity.minecraft.zombie"
    MP x9, 0
    PETHIT 1, mob_attack, 1.0, 4.0, x9
    WAIT 150
    PETHIT 1, drown, 3.0, 0.0
    SAID "the host does", "death.attack.drown", "entity.minecraft.wolf"
    ; each one's own item is in the line about them
    mov x0, x22
    NAMED iron_sword, "Why"
    mov x9, #1
    HIT player_attack, 1.0, 0.0, x9
    TURN 7
    mov x0, x22
    NAMED golden_axe, "Ow"
    mov x9, #1
    HIT player_attack, 1.0, 0.0, x9
    TURN 0
    CSTR x3, "iron_sword"
    bl Shows
    IS0 "the host's sword", 1
    TURN 7
    CSTR x3, "golden_axe"
    bl Shows
    IS0 "the guest's axe", 1
    TURN 0
    END
