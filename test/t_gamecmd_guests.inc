; Commands with more than one player, for t_gamecmd.s with GUESTS=1: the host and two guests, Alice and Bob, each with a body in the world
; and a seat of everything serve.s lists for a player (_srv_tabs). The stand-ins for serve.s do what docs/PARITY-gamecmd.md "Hosting a
; world" asks of it. Before linking, serve.s has to be assembled from a copy without its own ones:
;   sed -E 's/_srv_(players|as|name|uuid|show)([^a-z_0-9]|$)/_srv0_\1\2/g' src/serve.s
; What a player sees is said as "A:", "B:" or "H:" + the line,
; a title, sound or particle as "A:#" + its K_* number.
.data
.globl _guests_n
_guests_n: .long 0
.zerofill __DATA,__bss,g_id,3*4,2                 ; entity ids of Alice and Bob
.zerofill __DATA,__bss,g_pl,2*PL_SIZE,4
.set SEATMAX, 1 << 20
.zerofill __DATA,__bss,g_seat,2*SEATMAX,4
.zerofill __DATA,__bss,g_typ,4,2                  ; whose line runs
.zerofill __DATA,__bss,g_snap,2*SEATMAX,4
.zerofill __DATA,__bss,g_line,8192,4
.zerofill __DATA,__bss,g_wb,32,3
.zerofill __DATA,__bss,g_held,4,2
.section __TEXT,__const
g_uuid: .byte 0x11,0x11,0x11,0x11,0x22,0x22,0x33,0x33,0x84,0x44,0x55,0x55,0x55,0x55,0x55,0x01
        .byte 0x11,0x11,0x11,0x11,0x22,0x22,0x33,0x33,0x84,0x44,0x55,0x55,0x55,0x55,0x55,0x02
.text
; g_index(w0 who) -> w0 0 Alice 1 Bob, -1 nobody
g_index:
    ADR x9, g_id
    ldp w10, w11, [x9]
    cbz w0, 1f
    cmp w0, w10
    b.eq 2f
    cmp w0, w11
    b.eq 3f
1:  mov w0, #-1
    ret
2:  mov w0, #0
    ret
3:  mov w0, #1
    ret
FN _srv_players
    ADR x9, g_id
    str wzr, [x0]
    ldp w10, w11, [x9]
    stp w10, w11, [x0, #4]
    ADR x9, _guests_n
    ldr w9, [x9]
    add w0, w9, #1
    ret
FN _srv_name
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl g_index
    CSTR x9, "Alice"
    CSTR x10, "Bob"
    CSTR x11, "Player"
    cmp w0, #0
    csel x0, x9, x10, eq
    csel x0, x11, x0, lt
    ldp x29, x30, [sp], #16
    ret
FN _srv_uuid
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl g_index
    ADR x9, g_uuid
    add x0, x9, w0, uxtw #4
    ldp x29, x30, [sp], #16
    ret
; g_walk(w1 0 or 1 which seat, x2 0 change places, 1 copy out to x0): the variables of _srv_tabs
g_walk:
    ENTER
    mov x19, x2
    mov x20, x0
    cbnz x19, 1f
    ADR x9, g_seat
    MOV32 x10, SEATMAX
    madd x20, x1, x10, x9
1:  GOT x21, _srv_tabs
2:  ldr x22, [x21], #8
    cbz x22, 9f
3:  ldr x23, [x22], #8
    cbz x23, 2b
    ldr x24, [x22], #8
4:  ldrb w9, [x23]
    cbnz x19, 5f
    ldrb w10, [x20]
    strb w10, [x23]
5:  strb w9, [x20], #1
    add x23, x23, #1
    subs x24, x24, #1
    b.ne 4b
    b 3b
9:  mov x0, x20
    LEAVE
; g_change(w0 who): the host and that guest change places. Twice is as before
g_change:
    ENTER
    mov w19, w0
    bl g_index
    mov w20, w0
    mov w1, w0
    mov x2, #0
    bl g_walk
    ADR x9, pl
    ADR x10, g_pl
    mov w11, #PL_SIZE
    umaddl x10, w20, w11, x10
1:  ldrb w12, [x9]
    ldrb w13, [x10]
    strb w13, [x9], #1
    strb w12, [x10], #1
    subs w11, w11, #1
    b.ne 1b
    mov w0, w19
    bl _gc_turn
    ADR x9, g_held
    ldr w0, [x9]
    eor w0, w0, #1
    str w0, [x9]
    bl _adv_hold
    LEAVE
FN _srv_as
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    ADR x22, _srv_who
    ldr w23, [x22]
    cmp w23, w19
    b.eq 5f
    cbz w19, 1f
    bl g_index
    tbnz w0, #31, 8f
1:  cbz w23, 2f
    mov w0, w23
    bl g_change
2:  cbz w19, 3f
    mov w0, w19
    bl g_change
3:  str w19, [x22]
    mov x0, x21
    blr x20
    mov x24, x0
    cbz w19, 4f
    mov w0, w19
    bl g_change
4:  cbz w23, 41f
    mov w0, w23
    bl g_change
41: str w23, [x22]
    mov x0, x24
    LEAVE
5:  mov x0, x21
    blr x20
    LEAVE
8:  mov x0, #0
    LEAVE
; g_heard(w0 a letter, x1 what was said) -> x0 1 when a line begins with that letter and a colon
g_heard:
    mov w9, #10
1:  ldrb w10, [x1], #1
    cbz w10, 3f
    cmp w9, #10
    mov w9, w10
    b.ne 1b
    cmp w10, w0
    b.ne 1b
    ldrb w11, [x1]
    cmp w11, #':'
    b.ne 1b
    mov x0, #1
    ret
3:  mov x0, #0
    ret
; g_letter(w0 who) -> w0 A, B or H
g_letter:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl g_index
    add w0, w0, #'A'
    cmp w0, #'A'
    mov w9, #'H'
    csel w0, w9, w0, lt
    ldp x29, x30, [sp], #16
    ret
FN _srv_show
    ENTER 32
    mov w19, w1
    mov x20, x2
    bl g_letter
    str x0, [sp]
    ADR x0, g_line
    mov x1, #8192
    MOV32 w9, SHOW_LINE
    cmp w19, w9
    b.eq 1f
    str x19, [sp, #8]
    CSTR x2, "%c:#%d"
    bl _snprintf
    mov w1, #0
    b 2f
1:  ldr x9, [x20]
    str x9, [sp, #8]
    CSTR x2, "%c:%s"
    bl _snprintf
    ldr w1, [x20, #8]
2:  ADR x0, g_line
    bl hear
    LEAVE
; g_hear: _gc_say_fn while a guest's line runs
g_hear:
    ENTER 32
    stp x0, x1, [sp]
    ADR x9, g_typ
    ldr w0, [x9]
    ldr x1, [sp]
    ldr w9, [sp, #8]
    stp x1, x9, [sp]
    MOV32 w1, SHOW_LINE
    mov x2, sp
    bl _srv_show
    LEAVE
; g_type(x0 line, w1 0 Alice 1 Bob, w2 level): that guest sends a command
g_type:
    ENTER 32
    stp x0, x2, [sp]
    ADR x9, g_id
    ldr w19, [x9, w1, uxtw #2]
    ADR x9, g_typ
    str w19, [x9]
    ADR x9, saidn
    str xzr, [x9]
    ADR x9, said
    strb wzr, [x9]
    ADR x9, verbose
    ldr w9, [x9]
    cbz w9, 1f
    sub sp, sp, #16
    mov w10, w1
    add w10, w10, #'A'
    stp x10, x0, [sp]
    CSTR x0, "%c types %s\n"
    bl _printf
    add sp, sp, #16
1:  GOT x20, _gc_say_fn
    ldr x21, [x20]
    ADR x9, g_hear
    str x9, [x20]
    mov w0, w19
    ADR x1, 5f
    mov x2, sp
    CKCALL _srv_as
    str x21, [x20]
    LEAVE
5:  mov x9, x0
    ldr x0, [x9]
    ldr w1, [x9, #8]
    b _gc_line_as
.macro TYPE who, text, level=2
    CSTR x0, "\text"
    mov w1, #\who
    mov w2, #\level
    bl g_type
.endm
.macro WHOLE text, name                          ; all that was said, to the letter
    CSTR x1, "\text"
    ADR x0, said
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    bl Lsaid
    CHECK "\name", #0
.endm
.macro HOSTSAME name                             ; nothing of the host's changed since SNAP
    ADR x0, g_snap+SEATMAX
    bl g_shot
    mov x2, x0
    ADR x0, g_snap
    ADR x1, g_snap+SEATMAX
    bl g_differ
    CHECK "\name", #0
.endm
.macro SNAP
    ADR x0, g_snap
    bl g_shot
.endm
; g_shot(x0 room) -> x0 how many bytes: all of the host's
g_shot:
    ENTER
    mov x19, x0
    mov x2, #1
    bl g_walk
    ADR x1, pl
    mov x2, #PL_SIZE
    mov x20, x0
    bl _memcpy
    add x0, x20, #PL_SIZE
    sub x0, x0, x19
    LEAVE
; g_differ(x0, x1 two shots, x2 bytes) -> x0 1 when they are the same; else the first place that is not is printed
g_differ:
    ENTER 16
    mov x9, #0
1:  cmp x9, x2
    b.hs 8f
    ldrb w10, [x0, x9]
    ldrb w11, [x1, x9]
    add x9, x9, #1
    cmp w10, w11
    b.eq 1b
    sub x9, x9, #1
    stp x9, x2, [sp]
    CSTR x0, "    the host differs at byte %ld of %ld\n"
    bl _printf
    mov x0, #0
    LEAVE
8:  mov x0, #1
    LEAVE
; g_join(w0 0 Alice 1 Bob, w1 2x, w2 2z): a body there, and a new player's seat
g_join:
    ENTER
    mov w19, w0
    scvtf d8, w1
    scvtf d10, w2
    fmov d0, #0.5
    fmul d8, d8, d0
    fmul d10, d10, d0
    mov w9, #64
    scvtf d9, w9
    CSTR x0, "minecraft:player"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    mov x20, x0
    cmp x0, #0
    COND ne, "a guest's body"
    ldr w9, [x20, #EN_FLAGS]
    orr w9, w9, #EF2_REMOTE
    str w9, [x20, #EN_FLAGS]
    ldr w21, [x20, #EN_ID]
    ADR x9, g_id
    str w21, [x9, w19, uxtw #2]
    ADR x9, g_pl
    mov w10, #PL_SIZE
    umaddl x0, w19, w10, x9
    mov x22, x0
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    stp d8, d9, [x22, #PL_POS]
    str d10, [x22, #PL_POS+16]
    stp d8, d9, [x22, #PL_PREV]
    str d10, [x22, #PL_PREV+16]
    ADR x9, _guests_n
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w0, w21
    ADR x1, 1f
    mov x2, #0
    CKCALL _srv_as
    LEAVE
1:  ENTER
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_inv
    bl _vit_bind
    bl _gc_apply_rules
    bl _sv_respawn
    ADR x0, _sb_me
    ADR x9, _srv_who
    ldr w0, [x9]
    bl _srv_name
    mov x1, x0
    ADR x0, _sb_me
    mov x2, #128
    bl _strlcpy
    LEAVE
Lguests:
    ENTER
    CKCALL _adv_init
    ADR x0, _sb_me
    CKCALL _adv_open
    ADR x9, _srv_active
    mov w10, #1
    str w10, [x9]
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/gamemode survival"
    RUN "/tp @s 0.5 64 0.5"
    RUN "/clear"
    RUN "/effect clear @s"
    mov w0, #0
    mov w1, #9                                    ; 4.5 0.5
    mov w2, #1
    bl g_join
    mov w0, #1
    mov w1, #1                                    ; 0.5 -7.5
    mov w2, #-15
    bl g_join
    ; ---- who is found
    RUN "/execute if entity @a"
    SAYS "Count: 3", "@a finds each player once"
    RUN "/execute if entity @e[type=player]"
    SAYS "Count: 3", "@e too: a guest's body is no second one"
    RUN "/execute if entity @e"
    SAYS "Count: 3", "and nothing else is there"
    RUN "/execute as @a run say hi"
    SAYS "[Player] hi\nA:[Player] hi\nB:[Player] hi\n[Alice] hi\nA:[Alice] hi\nB:[Alice] hi\n[Bob] hi", "the host first, then as they joined; everybody reads it"
    RUN "/execute positioned 4 64 1 as @p run say near"
    SAYS "[Alice] near", "@p is the nearest"
    RUN "/execute as @a[distance=5..10] run say far"
    WHOLE "[Bob] far\nA:[Bob] far\nB:[Bob] far\n", "distances are to where each stands"
    RUN "/execute as Bob run say named"
    SAYS "[Bob] named", "by name"
    RUN "/execute as bob run say named"
    SAYS "[Bob] named", "in small letters"
    RUN "/execute as 11111111-2222-3333-8444-555555555501 run say uuid"
    SAYS "[Alice] uuid", "by UUID"
    RUN "/execute as Alice at @s as @a[distance=..1] run say self"
    WHOLE "[Alice] self\nA:[Alice] self\nB:[Alice] self\n", "at a guest"
    RUN "/list"
    SAYS "Player, Alice, Bob", "/list has them all"
    RUN "/list uuids"
    SAYS "Bob (11111111-2222-3333-8444-555555555502)", "with UUIDs"
    CSTR x0, "/kill B"
    CKCALL _gc_suggest
    IS 1, "a name is completed"
    mov w0, #0
    CKCALL _gc_suggestion
    CSTR x1, "Bob"
    bl _strcmp
    IS 0, "it is Bob"
    ; ---- what is done to one of them is not done to the host
    SNAP
    RUN "/give Alice diamond 3"
    SAYS "to Alice", "/give names the guest"
    RUN "/give Bob apple 70"
    RUN "/xp add Bob 5 levels"
    RUN "/xp query Bob levels"
    SAYS "Bob has 5 experience levels", "/xp"
    RUN "/gamemode creative Alice"
    WHOLE "A:Your game mode has been updated to Creative Mode\nSet Alice's game mode to Creative Mode\n", "/gamemode tells the guest, and the host who typed it"
    RUN "/execute if entity @a[gamemode=creative]"
    SAYS "Count: 1", "only that one's mode"
    RUN "/effect give Bob speed 100 1"
    RUN "/tp Alice 7.5 64 0.5"
    RUN "/execute as @a[distance=6..8,x=0.5,y=64,z=0.5] run say moved"
    SAYS "[Alice] moved", "/tp"
    RUN "/tag Bob add t_bob"
    RUN "/attribute Bob max_health base set 30"
    RUN "/attribute Bob max_health get"
    SAYS "30.0", "/attribute"
    RUN "/damage Bob 4"
    RUN "/data get entity Bob Health"
    SAYS "16.0", "/damage, and /data reads the guest's"
    RUN "/spawnpoint Bob 3 64 3"
    RUN "/item replace entity Bob weapon.mainhand with diamond_sword"
    RUN "/enchant Bob sharpness 2"
    SAYS "Bob", "/enchant"
    RUN "/data get entity Bob Inventory"
    SAYS "sharpness", "it is on the guest's sword"
    RUN "/title Alice title {\"text\":\"x\"}"
    SAYS "A:#26", "a title goes to the guest's screen"
    RUN "/playsound minecraft:entity.pig.ambient master Alice 7 64 0"
    SAYS "A:#23", "a sound to the guest's ears"
    RUN "/playsound minecraft:entity.pig.ambient master Alice 200 64 0"
    ERRS "too far for the guest"
    RUN "/stopsound Alice"
    SAYS "A:#24", "and it stops there"
    RUN "/particle minecraft:heart 7 65 0 0 0 0 0 1 force Alice"
    SAYS "A:#25", "a particle"
    RUN "/tellraw Bob {\"text\":\"x\"}"
    SAYS "B:#27", "a text"
    HOSTSAME "of all this nothing happened to the host"
    RUN "/clear Alice diamond 0"
    SAYS "Found 3 matching item(s) on player Alice", "/clear counts the guest's"
    RUN "/clear @s diamond 0"
    ERRS "the host has none"
    RUN "/execute if entity @a[tag=t_bob]"
    SAYS "Count: 1", "the tag is Bob's"
    RUN "/execute if entity @s[tag=t_bob]"
    SAYS "failed", "not the host's"
    ; ---- an operation that ends in the middle
.irp n, 1, 2, 3, 4, 5, 6, 7, 8
    RUN "/attribute Alice max_health modifier add test:m\n 1 add_value"
.endr
    SNAP
    RUN "/attribute Alice max_health modifier add test:m9 1 add_value"
    SAYS "too many modifiers", "an error inside of a guest's turn comes out"
    ERRS "in red"
    ADR x9, _srv_who
    ldr w0, [x9]
    IS 0, "and it is the host's turn again"
    HOSTSAME "with everything in its place"
    RUN "/attribute Alice max_health base reset"
    ; ---- lines of guests
    SNAP
    TYPE 0, "say hello"
    WHOLE "A:[Alice] hello\nH:[Alice] hello\nB:[Alice] hello\n", "a guest's /say reaches everybody"
    TYPE 0, "msg Bob psst"
    WHOLE "A:You whisper to Bob: psst\nB:Alice whispers to you: psst\n", "/msg only the two"
    TYPE 1, "msg Player psst", 0
    WHOLE "B:You whisper to Player: psst\nH:Bob whispers to you: psst\n", "to the host, without any level"
    TYPE 1, "me waves", 0
    WHOLE "B:* Bob waves\nH:* Bob waves\nA:* Bob waves\n", "/me too"
    TYPE 1, "list", 0
    WHOLE "B:Unknown or incomplete command. See below for error\n", "/list is not for everybody (commands.rs)"
    TYPE 1, " list \t uuids", 0
    WHOLE "B:Unknown or incomplete command. See below for error\n", "however it is written"
    TYPE 1, "list \t uuids"
    SAYS "B:There are 3 of a max of 8", "with a level it is answered"
    TYPE 1, "gamemode creative", 0
    SAYS "B:Unknown or incomplete command", "a guest without a level may not"
    TYPE 1, "/say x"
    SAYS "B:Unknown or incomplete command", "a / in front belongs to the command"
    TYPE 1, "stop"
    SAYS "B:", "what the host may do and a guest not is unknown"
    TYPE 1, "xp add @s 2 levels"
    SAYS "B:Gave 2 experience levels to Bob", "@s is the guest"
    TYPE 1, "execute as Alice run xp add @s 3 levels"
    SAYS "B:Gave 3 experience levels to Alice", "from one guest's turn into another's"
    RUN "/xp query Alice levels"
    SAYS "Alice has 3", "it reached that one"
    TYPE 1, "execute if entity @a[name=Player,tag=!t_bob]"
    SAYS "B:Test passed", "the host is found in a guest's turn, with tags of their own"
    TYPE 1, "execute at @s run tp @s ~2 ~ ~"
    RUN "/data get entity Bob Pos[0]"
    SAYS "2.5", "a guest's own place"
    RUN "/data get entity Alice Pos[0]"
    SAYS "7.5", "nobody else moved"
    TYPE 0, "locate biome the_end"
    SAYS "A:", "/locate answers at once"
    HOSTSAME "of all this nothing happened to the host either"
    RUN "/tag @s add t_host"
    TYPE 0, "execute if entity @a[tag=t_host]"
    SAYS "Count: 1", "a guest finds the host's tag"
    TYPE 0, "tag Player remove t_host"
    RUN "/execute if entity @s[tag=t_host]"
    SAYS "failed", "and takes it"
    TYPE 0, "give Player stick 2"
    SAYS "A:Gave 2", "a guest gives the host something"
    RUN "/clear @s stick 0"
    SAYS "Found 2", "it is there"
    TYPE 0, "tellraw @a {\"text\":\"all\"}"
    WHOLE "H:all\nA:#27\nB:#27\n", "/tellraw to all"
    ; ---- the commands of other modules
    ; a guest has no advancements yet (_adv_hold, as serve.s does): nothing changes for one, and the messages count that
    RUN "/advancement revoke @a everything"
    RUN "/advancement grant Bob only minecraft:story/root"
    SAYS "to Bob", "/advancement for a guest"
    ERRS "a guest has none"
    RUN "/advancement grant @a only minecraft:story/root"
    SAYS "to Player", "only who had a change is named"
    RUN "/execute if entity @a[advancements={minecraft:story/root=true}]"
    SAYS "Count: 1", "the host's are not the guests'"
    RUN "/execute if entity @a[advancements={minecraft:story/root={crafting_table=true}}]"
    SAYS "Count: 1", "nor by criterion"
    RUN "/execute if entity @a[advancements={minecraft:story/root=false}]"
    SAYS "Count: 2", "the guests have it not"
    RUN "/advancement grant @a only minecraft:story/root"
    SAYS "to 3 players", "everybody when nobody had a change"
    ERRS "and that is a failure"
    RUN "/advancement revoke @a only minecraft:story/root crafting_table"
    SAYS "from Player", "one criterion"
    RUN "/advancement grant @a only minecraft:nope"
    ERRS "an unknown one"
    RUN "/advancement revoke @a everything"
    RUN "/recipe take @a *"
    RUN "/recipe give Bob minecraft:stick"
    SAYS "for Bob", "/recipe for one of them"
    RUN "/recipe give Bob minecraft:stick"
    ERRS "it is there already"
    RUN "/recipe give @a minecraft:stick"
    SAYS "Unlocked 2 recipe(s) for 2 players", "the others have books of their own"
    RUN "/scoreboard objectives add g_o dummy"
    RUN "/scoreboard players set Bob g_o 5"
    SAYS "for Bob to 5", "a score of a guest"
    RUN "/scoreboard players add @a g_o 1"
    SAYS "for 3 entities", "of everybody"
    RUN "/scoreboard players get Bob g_o"
    SAYS "Bob has 6", "under each one's name"
    RUN "/scoreboard players get @s g_o"
    SAYS "Player has 1", "the host's too"
    TYPE 1, "scoreboard players get @s g_o"
    SAYS "B:Bob has 6", "in a guest's turn"
    TYPE 1, "scoreboard players get Player g_o"
    SAYS "B:Player has 1", "the host's there"
    RUN "/execute if entity @a[scores={g_o=6}]"
    SAYS "Count: 1", "scores= asks each one"
    RUN "/scoreboard objectives add g_t trigger"
    RUN "/scoreboard players enable Bob g_t"
    TYPE 1, "trigger g_t add 4", 0
    SAYS "B:Triggered", "/trigger without any level"
    RUN "/scoreboard players get Bob g_t"
    SAYS "Bob has 4", "it is that guest's"
    RUN "/trigger g_t"
    ERRS "not the host's"
    RUN "/scoreboard players enable Alice g_t"
    RUN "/execute as Alice run trigger g_t set 7"
    RUN "/scoreboard players get Alice g_t"
    SAYS "Alice has 7", "and for somebody else"
    RUN "/scoreboard objectives remove g_o"
    RUN "/scoreboard objectives remove g_t"
    RUN "/team add g_team"
    RUN "/team join g_team @a[name=!Player]"
    SAYS "2 members", "/team"
    RUN "/execute if entity @a[team=g_team]"
    SAYS "Count: 2", "both are in it"
    TYPE 0, "teammsg psst", 0
    SAYS "B:", "/teammsg reaches the other one"
    TYPE 0, "tm psst", 0
    MOV32 w0, 'H'
    ADR x1, said
    bl g_heard
    IS 0, "and not the host"
    RUN "/team remove g_team"
    RUN "/gamemode survival Bob"
    RUN "/gamemode creative Alice"
    RUN "/execute as @a if predicate {type:entity_properties,entity:this,predicate:{\"type_specific/player\":{gamemode:[creative]}}} run say mine"
    WHOLE "[Alice] mine\nA:[Alice] mine\nB:[Alice] mine\n", "a predicate looks at the one it is asked for"
    RUN "/dialog show Bob minecraft:server_links"
    SAYS "B:#257", "a dialog goes to the guest's screen"
    RUN "/dialog clear Bob"
    SAYS "B:#258", "and is closed there"
    ; ---- the tree for a guest's client, for tree.py
.irp n, 0, 2, 4
    ADR x0, g_wb
    bl _nw_init
    mov w0, #\n
    ADR x1, g_wb
    CKCALL _cmd_packet
    IS 1, "the tree for level \n"
    ADR x9, g_wb
    ldp x1, x2, [x9]
    CSTR x0, "build/t_gamecmd/tree\n\().bin"
    bl _rt_write_file
    ADR x0, g_wb
    bl _nw_free
.endr
    ; ---- completions
    CSTR x0, "/kill A"
    CKCALL _gc_suggest
    IS 1, "the host is typing"
    ADR x9, g_id
    ldr w0, [x9, #4]
    ADR x1, 5f
    CSTR x2, "tp B"
    CKCALL _srv_as
    IS 1, "a guest gets completions"
    CKCALL _gc_suggest_start
    IS 3, "from that byte of the text without the slash"
    mov w0, #0
    CKCALL _gc_suggestion
    CSTR x1, "Bob"
    bl _strcmp
    IS 0, "the right one"
    CKCALL _gc_suggest_done
    mov w0, #0
    CKCALL _gc_suggestion
    CSTR x1, "Alice"
    bl _strcmp
    IS 0, "and the host's are still there"
    CKCALL _gc_suggest_start
    IS 6, "with their place"
    ; ---- the end
    RUN "/kill Bob"
    SAYS "Killed Bob", "/kill"
    RUN "/data get entity Bob Health"
    SAYS "\302\24760.0", "that one is dead"
    RUN "/data get entity @s Health"
    SAYS "20.0", "and the host is not"
    ADR x9, _guests_n
    str wzr, [x9]
    ADR x9, g_id
    ldp w19, w20, [x9]
    str xzr, [x9]
    mov w0, w19
    bl _ent_by_id
    CKCALL _ent_remove
    mov w0, w20
    bl _ent_by_id
    CKCALL _ent_remove
    RUN "/execute if entity @a"
    SAYS "Count: 1", "alone again"
    CKCALL _adv_close
    ADR x9, _srv_active
    str wzr, [x9]
    RUN "/clear"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    LEAVE
5:  mov w1, #2
    b _gc_suggest_as
