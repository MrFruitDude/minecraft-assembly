; Data packs, functions, schedules and predicates on the real modules of the game, without a window. Links every module but main:
;   ASFLAGS=-Ibuild/gen TN=func tools/t.sh <MODS without main>
; The rows are what a server answered to the same lines at its console, tick for tick (test/cmd_server.py, then
; test/fn_rows.py), with the packs test/pack_fn and test/pack_pred. What else is checked is worked out by hand beside each check.
; Needs build/pack, prints SKIP without it. The world is build/t_func/world: 3x3 lit chunks with a stone floor at y 60..63.
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "score.inc"
.include "nbtree.inc"

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,said,65536,4            ; what was shown since the last line ran, one after the other
.zerofill __DATA,__bss,saidn,8,3
.zerofill __DATA,__bss,saidc,4,2               ; colour of the last one
.zerofill __DATA,__bss,verbose,4,2
.zerofill __DATA,__bss,cx,8,3
.zerofill __DATA,__bss,srv,CS_SIZE,4
.zerofill __DATA,__bss,path,1024,4
.zerofill __DATA,__bss,leveld,LD_SIZE,4
.text

.macro IS v, name, idx=#0
    MOV32 w9, \v
    cmp w0, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro COND cc, name, idx=#0
    cset x0, \cc
    CHECK "\name", \idx
.endm
.macro RUN text                                ; as the player
    CSTR x0, "/\text"
    bl Lrun
.endm
.macro SAYS text, name
    CSTR x1, "\text"
    ADR x0, said
    bl _strstr
    cmp x0, #0
    COND ne, "\name"
.endm
.macro SILENT name
    ADR x9, saidn
    ldr x0, [x9]
    cmp x0, #0
    COND eq, "\name"
.endm
.macro SCORE who, v, name                      ; in the objective n
    CSTR x0, "\who"
    bl Lscore
    IS \v, "\name"
.endm
.macro TICKS n
    mov w0, #\n
    bl Lticks
.endm
.macro IF who, pred, want                      ; "execute as who at @s if predicate pred" passes, or not
    CSTR x0, "execute as \who at @s if predicate \pred"
    mov w1, #\want
    bl Lif
.endm
.macro YES who, pred
    IF "\who", "\pred", 1
.endm
.macro NO who, pred
    IF "\who", "\pred", 0
.endm
.macro FILE name, text                         ; a function of the pack "own", namespace o. \n in the text are its lines
    CSTR x0, "\name"
    CSTR x1, "\text"
    bl Lfile
.endm
.macro SYS text
    CSTR x0, "\text"
    bl _system
    IS 0, "a shell command"
.endm

Lscore:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x0, "n"
    bl _sb_objective
    cbz x0, 9f
    mov x1, x0
    ldr x0, [sp, #16]
    bl _sb_score
    cbz x0, 9f
    ldr w0, [x0, #SC_VALUE]
    b 8f
9:  mov w0, #-99
8:  ldp x29, x30, [sp], #32
    ret
; Lif(x0 line, w1 what it should be)
Lif:
    ENTER
    mov x19, x0
    mov w20, w1
    bl Lserver
    ADR x0, said                               ; for others than the source, a failure says nothing
    CSTR x1, "Test passed\n"
    ldrb w9, [x0]
    cbz w9, 2f
    bl _strcmp
2:  cmp w0, #0
    ADR x9, said
    ldrb w9, [x9]
    csel w10, w9, wzr, eq                      ; 0: silent, or something else was said
    cmp w20, #0
    b.eq 3f
    cmp w10, #0
    cset w20, ne
    b 4f
3:  cmp w9, #0
    cset w20, eq
4:  cbnz w20, 1f
    ADR x9, said
    stp x19, x9, [sp, #-16]!
    CSTR x0, "WRONG %s\n  said %s\n"
    bl _printf
    add sp, sp, #16
1:  cmp w20, #0
    COND ne, "a predicate worked out by hand"
    LEAVE
; Lfile(x0 name with its ending, x1 text)
Lfile:
    ENTER 16
    mov x19, x1
    str x0, [sp]
    ADR x0, path
    mov x1, #1024
    CSTR x2, "build/t_func/world/datapacks/own/data/o/%s"
    bl _snprintf
    mov x0, x19
    bl _strlen
    mov x2, x0
    ADR x0, path
    mov x1, x19
    bl _rt_write_file
    IS 0, "a file of the pack is written"
    LEAVE
; Lticks(w0 n): the parts of a tick commands care for, in the order of the game
Lticks:
    ENTER
    mov w19, w0
1:  cbz w19, 9f
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _gc_tick
    sub w19, w19, #1
    b 1b
9:  LEAVE
; the chat of the test: (cstr, w1 rgb)
hear:
    ENTER 16
    mov x19, x0
    mov w20, w1
    ADR x9, saidc
    str w20, [x9]
    ADR x21, saidn
    ldr x22, [x21]
    ADR x0, said
    add x0, x0, x22
    mov x1, x19
    mov x2, #4096
    bl _strlcpy
    add x22, x22, x0
    ADR x9, said
    mov w10, #'\n'
    strb w10, [x9, x22]
    add x22, x22, #1
    strb wzr, [x9, x22]
    str x22, [x21]
    ADR x9, verbose
    ldr w9, [x9]
    cbz w9, 1f
    stp x20, x19, [sp]
    CSTR x0, "    %06x %s\n"
    bl _printf
1:  LEAVE
Lmute:
    ADR x9, saidn
    str xzr, [x9]
    ADR x9, said
    strb wzr, [x9]
    ret
Lrun:
    ENTER
    mov x19, x0
    bl Lmute
    mov x0, x19
    CKCALL _gc_line
    LEAVE
; Lserver(x0 line): as at the console of a server: no entity, everything is allowed, and it hears the answers
Lserver:
    ENTER
    mov x19, x0
    bl Lmute
    ADR x20, srv
    mov x0, x20
    bl _gc_server
    str wzr, [x20, #CS_SILENT]
    ADR x9, cx
    ldr x21, [x9]
    cbnz x21, 1f
    bl _cmd_new
    ADR x9, cx
    str x0, [x9]
    mov x21, x0
1:  mov x0, x21
    mov w1, #-1
    bl _gc_swap
    mov x22, x0
    mov w23, w1
    bl _gc_kc
    mov x1, x0
    mov x0, x21
    mov x2, x20
    mov x3, x19
    mov w4, #4
    CKCALL _cmd_run
    bl _gc_forget
    mov x0, x22
    mov w1, w23
    bl _gc_swap
    LEAVE

; replay(x0 path): see test/fn_rows.py
.set RP_A, 0                                   ; where the next answer and the next chat line are looked for
.set RP_S, 8
replay:
    ENTER 32
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP recorded answers: there are none\n"
    bl _printf
    LEAVE
1:  mov x19, x0
    ldr x9, [sp]
    add x20, x19, x9
    mov w21, #0                                 ; rows
    mov w22, #0                                 ; wrong ones
2:  cmp x19, x20
    b.hs 9f
    ldrb w24, [x19]
    add x23, x19, #2
    mov x0, x19
    mov w1, #10
    bl _strchr
    strb wzr, [x0]
    add x19, x0, #1
    cmp w24, #'C'
    b.eq 5f
    cmp w24, #'P'
    b.eq 4f
    mov x0, x23
    bl _atoi
    cmp w24, #'W'
    b.eq 3f
    ADR x9, _lvl_main                           ; T
    ldr x9, [x9, #LVL_TIME]
    subs w25, w0, w9
    COND pl, "the time of the server is not over", x21
    cmp w25, #0
    csel w0, w25, wzr, gt
3:  bl Lticks
    b 2b
4:  sub sp, sp, #16
    str x23, [sp]
    ADR x0, path
    mov x1, #1024
    CSTR x2, "cp -R %s build/t_func/world/datapacks/"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path
    bl _system
    b 2b
5:  mov x0, x23
    bl Lserver
    add w21, w21, #1
    ADR x26, said                               ; each thing that was said is the next answer or the next in the chat
    mov w27, #0                                 ; wrong
    mov x24, x19                                ; the rows from here on: A and S
    mov x9, x24
51: cmp x9, x20
    b.hs 52f
    ldrb w10, [x9]
    cmp w10, #'A'
    ccmp w10, #0, #4, ne
    b.eq 53f
    cmp w10, #'S'
    b.ne 52f
53: ldrb w10, [x9], #1
    cmp w10, #10
    b.ne 53b
    strb wzr, [x9, #-1]
    b 51b
52: mov x19, x9
6:  ldrb w9, [x26]
    cbz w9, 7f
    mov x0, x26
    mov w1, #10
    bl _strchr
    strb wzr, [x0]
    add x28, x0, #1
    mov x0, x26
    bl bare
    mov w25, #0                                 ; bit 0 an A was looked at, bit 1 an S
    mov x9, x24
61: cmp x9, x19
    b.hs 65f
    ldrb w10, [x9]
    mov w11, #1
    cmp w10, #'A'
    b.eq 62f
    mov w11, #2
    cmp w10, #'S'
    b.ne 64f                                    ; that one was said already
62: tst w25, w11
    b.ne 64f
    orr w25, w25, w11
    str x9, [sp, #16]
    add x0, x9, #2
    mov x1, x26
    bl _strcmp
    ldr x9, [sp, #16]
    cbnz w0, 64f
    mov w10, #'-'
    strb w10, [x9]
    b 66f
64: ldrb w10, [x9], #1
    cbnz w10, 64b
    b 61b
65: sub sp, sp, #16
    stp x23, x26, [sp]
    CSTR x0, "WRONG %s\n  said %s\n"
    bl _printf
    add sp, sp, #16
    mov w27, #1
66: mov x26, x28
    b 6b
7:  cmp x24, x19                                ; what is left was not said
    b.hs 8f
    ldrb w9, [x24]
    cmp w9, #'-'
    b.eq 71f
    sub sp, sp, #16
    stp x23, x24, [sp]
    CSTR x0, "WRONG %s\n  not said: %s\n"
    bl _printf
    add sp, sp, #16
    mov w27, #1
71: ldrb w9, [x24], #1
    cbnz w9, 71b
    b 7b
8:  add w22, w22, w27
    b 2b
9:  sub sp, sp, #16
    str x21, [sp]
    CSTR x0, "recorded lines: %d\n"
    bl _printf
    add sp, sp, #16
    mov w0, w22
    IS 0, "every recorded line is answered as the server did"
    LEAVE
; bare(x0 cstr): without the codes of colours
bare:
    mov x1, x0
1:  ldrb w9, [x0], #1
    cmp w9, #0xc2
    b.ne 2f
    ldrb w10, [x0]
    cmp w10, #0xa7
    b.ne 2f
    ldrb w10, [x0, #1]
    cbz w10, 2f
    add x0, x0, #2
    b 1b
2:  strb w9, [x1], #1
    cbnz w9, 1b
    ret

; Lworld: chunks -1..1 with stone at y 60..63, sky light everywhere
Lworld:
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w23, w0
    mov w19, #-1
1:  mov w20, #-1
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, #0xf0
    MOV32 x2, WORLD_H*256
    bl _memset
    mov w22, #0                                ; x | z<<4 | layer<<8
3:  ADR x0, _lvl_main
    and w9, w22, #15
    add w1, w9, w19, lsl #4
    lsr w2, w22, #8
    add w2, w2, #60
    ubfx w9, w22, #4, #4
    add w3, w9, w20, lsl #4
    mov w4, w23
    bl _lvl_raw_set
    add w22, w22, #1
    cmp w22, #1024
    b.ne 3b
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #1
    b.le 2b
    add w19, w19, #1
    cmp w19, #1
    b.le 1b
    LEAVE
; Lopen, Lclose: the world is entered and left, as main.s does it
Lopen:
    ENTER
    CSTR x0, "build/t_func/world"
    CKCALL _save_init
    IS 0, "the folder opens"
    ADR x0, leveld                             ; as main.s does; without a level.dat it says so and nothing else
    bl _save_load_level
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_HASSPAWN]
    str w10, [x9, #WS_COMMANDS]
    mov w10, #8                                ; the world's spawn is on the floor
    mov w11, #64
    stp w10, w11, [x9, #WS_SPAWN]
    str w10, [x9, #WS_SPAWN+8]
    ADR x0, pl
    ADR x1, _lvl_main
    CKCALL _gc_enter
    LEAVE
Lclose:
    ENTER
    CKCALL _gc_save
    IS 0, "what commands keep is written"
    CKCALL _save_close
    CKCALL _gc_leave
    LEAVE

; what is worked out by hand: a pack of its own, "own", and mobs that differ in one thing each
Town:
    ENTER
    SYS "rm -rf build/t_func/world && mkdir -p build/t_func/world/datapacks/own/data/o/function build/t_func/world/datapacks/own/data/o/predicate build/t_func/world/datapacks/own/data/o/tags/function build/t_func/world/datapacks/two/data/o/tags/function build/t_func/world/datapacks/two/data/o/function"
    SYS "echo '{\"pack\":{\"description\":\"\",\"min_format\":101,\"max_format\":101}}' | tee build/t_func/world/datapacks/own/pack.mcmeta > build/t_func/world/datapacks/two/pack.mcmeta"
    FILE "function/one.mcfunction", "scoreboard players add x n 1\nreturn 7\n"
    FILE "function/two.mcfunction", "scoreboard players add x n 10\n"
    FILE "function/stores.mcfunction", "execute store result score inner n run scoreboard players get five n\nreturn 9\n"
    FILE "function/again.mcfunction", "scoreboard players add x n 100\nreload\nscoreboard players add x n 100\n"
    FILE "function/zero.mcfunction", "return 0\n"
    FILE "tags/function/none.json", "{\"values\":[]}"
    FILE "tags/function/both.json", "{\"values\":[\"o:one\",\"o:two\"]}"
    FILE "tags/function/over.json", "{\"values\":[\"o:one\",{\"id\":\"o:gone\",\"required\":false}]}"
    FILE "predicate/sheep.json", "{\"type\":\"entity_properties\",\"entity\":\"this\",\"predicate\":{\"entity_type\":\"sheep\"}}"
    FILE "predicate/loop.json", "\"o:loop\""
    FILE "predicate/lost.json", "{\"type\":\"any_of\",\"terms\":[\"o:sheep\",\"o:nowhere\"]}"
    SYS "echo '{\"replace\":true,\"values\":[\"o:two\"]}' > build/t_func/world/datapacks/two/data/o/tags/function/over.json"
    SYS "echo 'scoreboard players add x n 1000' > build/t_func/world/datapacks/two/data/o/function/two.mcfunction"
    SYS "cd build/t_func/world/datapacks/two && zip -q -r ../two.zip pack.mcmeta data && cd .. && rm -r two"
    bl Lopen
    CKCALL _sb_open
    RUN "gamemode creative"
    RUN "kill @e[type=!player]"
    TICKS 1
    RUN "scoreboard objectives add n dummy"
    RUN "scoreboard players set five n 5"
    RUN "scoreboard players set x n 0"
    ; functions. The zip comes after the folder in the order of names, so its files win
    RUN "function o:one"
    SCORE x, 1, "a function of a folder"
    RUN "function o:two"
    SCORE x, 1001, "the one of the zip, which comes later, hides that of the folder"
    RUN "function #o:both"
    SCORE x, 2002, "a tag runs all of them"
    RUN "function #o:over"
    SCORE x, 3002, "a tag that replaces"
    RUN "execute store result score out n run function o:stores"
    SCORE inner, 5, "store in a function"
    SCORE out, 9, "and around it"
    RUN "scoreboard players set x n 0"
    RUN "execute unless function o:zero run scoreboard players set x n 1"
    SCORE x, 1, "unless function: it returned 0"
    RUN "execute unless function o:one run scoreboard players set x n 50"
    SCORE x, 2, "unless function: it returned 7"
    RUN "scoreboard players set x n 0"
    RUN "execute if function #o:none run scoreboard players set x n 1"
    RUN "execute unless function #o:none run scoreboard players set x n 1"
    SCORE x, 0, "a tag without functions is neither true nor false"
    RUN "function o:again"
    TICKS 1
    SCORE x, 200, "a reload in a function lets it end"
    ; schedules live on in the file of the world
    RUN "scoreboard players set x n 0"
    RUN "schedule function o:one 5t"
    RUN "schedule function #o:both 6t append"
    TICKS 2
    bl Lclose
    bl Lopen
    CKCALL _sb_open
    RUN "scoreboard objectives add n dummy"    ; the board has a file of its own, which main.s writes
    RUN "scoreboard players set x n 0"
    TICKS 2
    SCORE x, 0, "not before its time"
    TICKS 1
    SCORE x, 1, "scheduled, saved, read and run"
    TICKS 1
    SCORE x, 1002, "a tag too"
    TICKS 10
    SCORE x, 1002, "and once"
    ; mobs. Names of what is asked: reference/horizon, advancements/tests.rs
    RUN "summon sheep 4.5 64 4.5 {NoAI:1b,Tags:[\"a\",\"b\"],Sheared:1b,CustomName:\"Wool\",data:{k:3,l:\"m\"}}"
    RUN "summon slime 10.5 64 4.5 {NoAI:1b,Size:2,Tags:[\"s\"]}"
    RUN "summon zombie 4.5 80 10.5 {NoAI:1b,NoGravity:1b,IsBaby:1b,Tags:[\"z\"],equipment:{head:{id:\"minecraft:iron_helmet\",count:1,components:{\"minecraft:damage\":3}},mainhand:{id:\"minecraft:stick\",count:5}},active_effects:[{id:\"minecraft:speed\",amplifier:2,duration:400,ambient:1b,show_particles:0b}]}"
    RUN "team add red"
    RUN "team join red @e[type=sheep]"
    RUN "scoreboard players set @e[type=sheep] n 4"
    TICKS 3
    YES "@e[type=sheep]", "o:sheep"
    NO "@e[type=slime]", "o:sheep"
    NO "@e[type=sheep]", "o:loop"
    NO "@e[type=sheep]", "o:lost"
    ; an entity predicate by itself has no type and is refused when it is typed: only a pack can have one
    RUN "execute if predicate {entity_type:\"sheep\"}"
    SAYS "No key type in MapLike[{entity_type:", "a predicate without a type"
    RUN "execute if predicate {type:\"all_of\"}"
    SAYS "No key terms in MapLike[", "all_of without terms"
.macro ENT yes, who, pred
    \yes "\who", "{type:entity_properties,entity:this,predicate:{\pred}}"
.endm
    ENT YES, "@e[type=sheep]", "entity_type:sheep"
    ENT YES, "@e[type=sheep]", "'minecraft:entity_type':[pig,sheep]"
    ENT NO, "@e[type=sheep]", "entity_type:[pig,cow]"
    ENT YES, "@e[type=zombie]", "entity_type:'#undead'"
    ENT NO, "@e[type=sheep]", "entity_type:'#undead'"
    ENT NO, "@e[type=sheep]", "no_such_key:1"
    ENT YES, "@e[type=sheep]", "location:{position:{x:{min:4,max:5},y:64,z:4.5}}"
    ENT NO, "@e[type=sheep]", "location:{position:{x:{min:4.6}}}"
    ENT YES, "@e[type=sheep]", "location:{dimension:overworld,can_see_sky:true,light:{light:15}}"
    ENT NO, "@e[type=sheep]", "location:{dimension:the_nether}"
    ENT NO, "@e[type=sheep]", "location:{light:{light:{max:14}}}"
    ENT YES, "@e[type=sheep]", "location:{fluid:{fluids:empty}}"
    ENT NO, "@e[type=sheep]", "location:{fluid:{fluids:'#water'}}"
    ENT YES, "@e[type=sheep]", "'type_specific/sheep':{sheared:true}"
    ENT YES, "@e[type=sheep]", "nbt:'{Sheared:1b}'"
    ENT NO, "@e[type=sheep]", "nbt:'{Sheared:0b}'"
    ENT YES, "@e[type=sheep]", "team:red"
    ENT NO, "@e[type=sheep]", "team:blue"
    ENT YES, "@e[type=sheep]", "entity_tags:{all_of:[a,b],none_of:[c],any_of:[c,b]}"
    ENT NO, "@e[type=sheep]", "entity_tags:{all_of:[a,c]}"
    ENT NO, "@e[type=sheep]", "entity_tags:{none_of:[a]}"
    ENT NO, "@e[type=sheep]", "entity_tags:{any_of:[]}"
    ENT YES, "@e[type=sheep]", "components:{custom_name:Wool}"
    ENT NO, "@e[type=sheep]", "components:{custom_name:Coal}"
    ENT YES, "@e[type=sheep]", "predicates:{custom_data:'{k:3}',custom_name:{}}"
    ENT NO, "@e[type=sheep]", "predicates:{custom_data:'{k:4}'}"
    ENT NO, "@e[type=slime]", "predicates:{custom_name:{}}"
    ENT YES, "@e[type=slime]", "'type_specific/cube_mob':{size:3}"
    ENT NO, "@e[type=slime]", "'type_specific/cube_mob':{size:{max:2}}"
    ENT NO, "@e[type=sheep]", "'type_specific/cube_mob':{}"
    ENT YES, "@e[type=zombie]", "flags:{is_baby:true,is_on_fire:false,is_on_ground:false}"
    ENT NO, "@e[type=sheep]", "flags:{is_baby:true}"
    ENT YES, "@e[type=zombie]", "equipment:{head:{items:iron_helmet,components:{damage:3}},mainhand:{count:{min:5}},feet:{count:0}}"
    ENT NO, "@e[type=zombie]", "equipment:{head:{components:{damage:4}}}"
    ENT NO, "@e[type=zombie]", "equipment:{mainhand:{items:'#swords'}}"
    ENT YES, "@e[type=zombie]", "equipment:{head:{items:'#head_armor',predicates:{damage:{damage:{min:2}}}}}"
    ENT YES, "@e[type=zombie]", "slots:{'armor.*':{items:iron_helmet}}"
    ENT NO, "@e[type=zombie]", "slots:{'weapon.offhand':{items:stick}}"
    ENT YES, "@e[type=zombie]", "effects:{speed:{amplifier:2,duration:{min:300,max:400},ambient:true,visible:false}}"
    ENT NO, "@e[type=zombie]", "effects:{speed:{amplifier:{max:1}}}"
    ENT NO, "@e[type=zombie]", "effects:{slowness:{}}"
    ENT NO, "@e[type=sheep]", "effects:{speed:{}}"
    ENT YES, "@e[type=zombie]", "movement:{speed:0,vertical_speed:{max:0}}"
    ENT NO, "@e[type=zombie]", "stepping_on:{}"
    ENT NO, "@e[type=zombie]", "'type_specific/player':{}"
    ENT NO, "@e[type=zombie]", "vehicle:{}"
    ENT NO, "@e[type=zombie]", "passenger:{}"
    ; 3 and 4 blocks from where it is asked: 5 across, 13 with 12 up (EntityPredicate, DistancePredicate)
    RUN "execute positioned 7.5 64 8.5 as @e[type=sheep] if predicate {type:entity_properties,entity:this,predicate:{distance:{x:3,y:0,z:4,horizontal:5,absolute:5}}}"
    SAYS "Test passed", "a distance of 3 and 4 is 5"
    RUN "execute positioned 7.5 76 8.5 as @e[type=sheep] if predicate {type:entity_properties,entity:this,predicate:{distance:{horizontal:5,absolute:13}}}"
    SAYS "Test passed", "with 12 up it is 13"
    RUN "execute positioned 7.5 76 8.5 as @e[type=sheep] if predicate {type:entity_properties,entity:this,predicate:{distance:{absolute:{max:12.9}}}}"
    SILENT "and not less"
    ; riders
    RUN "summon pig 12.5 64 12.5 {NoAI:1b,Passengers:[{id:\"minecraft:chicken\",NoAI:1b}]}"
    ENT YES, "@e[type=pig]", "passenger:{entity_type:chicken}"
    ENT NO, "@e[type=pig]", "passenger:{entity_type:pig}"
    ENT YES, "@e[type=chicken]", "vehicle:{entity_type:pig}"
    RUN "execute as @e[type=pig] on passengers run scoreboard players set @s n 21"
    RUN "execute as @e[type=chicken] on vehicle run scoreboard players set @s n 22"
    RUN "execute store result score out n run scoreboard players get @e[type=chicken,limit=1] n"
    SCORE out, 21, "on passengers"
    RUN "execute store result score out n run scoreboard players get @e[type=pig,limit=1] n"
    SCORE out, 22, "on vehicle"
    ; scores, and what is a condition of its own
    YES "@e[type=sheep]", "{type:entity_scores,entity:this,scores:{n:{min:4,max:4}}}"
    NO "@e[type=sheep]", "{type:entity_scores,entity:this,scores:{n:5}}"
    NO "@e[type=slime]", "{type:entity_scores,entity:this,scores:{n:4}}"
    NO "@e[type=sheep]", "{type:killed_by_player}"
    YES "@e[type=sheep]", "{type:inverted,term:{type:killed_by_player}}"
    YES "@e[type=sheep]", "{type:location_check,offsetY:-1,predicate:{block:{blocks:'#base_stone_overworld'}}}"
    RUN "setblock 4 64 2 oak_stairs[facing=west,half=top]"
    RUN "setblock 4 64 1 composter[level=5]"
    RUN "setblock 4 64 0 chest{lock:{count:3}}"
.macro AT yes, z, pred
    \yes "@e[type=sheep]", "{type:location_check,offsetZ:-\z,predicate:{\pred}}"
.endm
    AT YES, 2, "block:{blocks:oak_stairs,state:{facing:west,half:top}}"
    AT NO, 2, "block:{state:{facing:east}}"
    AT NO, 2, "block:{state:{age:5}}"
    AT YES, 2, "block:{state:{facing:{min:north,max:east}}}"
    AT NO, 2, "block:{state:{facing:{min:down,max:south}}}"
    AT YES, 3, "block:{state:{level:5}}"
    AT YES, 3, "block:{state:{level:{min:'4',max:'5'}}}"
    AT NO, 3, "block:{state:{level:{min:'6'}}}"
    AT NO, 3, "block:{state:{level:{min:'9'}}}"
    AT YES, 4, "block:{blocks:chest,nbt:'{lock:{count:3}}'}"
    AT NO, 4, "block:{blocks:chest,nbt:'{lock:{count:4}}'}"
    AT NO, 3, "block:{nbt:'{lock:{count:3}}'}"
    ; selectors
    RUN "scoreboard players set out n 0"
    RUN "execute as @e[nbt={Sheared:1b}] run scoreboard players add out n 1"
    SCORE out, 1, "nbt= finds the one that has it"
    RUN "scoreboard players set out n 0"
    RUN "execute as @e[type=!player,nbt=!{Sheared:1b}] run scoreboard players add out n 1"
    SCORE out, 4, "nbt=! the four others"
    RUN "scoreboard players set out n 0"
    RUN "execute as @e[predicate=o:sheep] run scoreboard players add out n 1"
    RUN "execute as @e[predicate=!o:nowhere] run scoreboard players add out n 10"
    RUN "execute as @e[type=!player,predicate=!o:sheep] run scoreboard players add out n 100"
    SCORE out, 401, "predicate=, its opposite, and one that is not there"
    ; the player
    CSTR x0, "Player"
    CKCALL _adv_open
    ENT YES, "@p", "entity_type:player"
    ENT YES, "@p", "'type_specific/player':{gamemode:[survival,creative],level:0,food:{level:20}}"
    ENT NO, "@p", "'type_specific/player':{gamemode:[survival]}"
    ENT NO, "@p", "'type_specific/player':{level:{min:1}}"
    ENT YES, "@p", "'type_specific/player':{recipes:{stick:false}}"
    bl _adv_count
    cbnz w0, 1f
    CSTR x0, "SKIP advancements: not in this pack\n"
    bl _printf
    b 2f
1:
    ENT NO, "@p", "'type_specific/player':{advancements:{'story/root':true}}"
    ENT YES, "@p", "'type_specific/player':{advancements:{'story/root':{crafting_table:false}}}"
2:
    ENT YES, "@p", "nbt:'{playerGameType:1}'"
    RUN "give @p diamond 7"
    ENT YES, "@p", "equipment:{mainhand:{items:diamond,count:7}}"
    ENT YES, "@p", "nbt:'{Inventory:[{id:\"minecraft:diamond\",count:7}]}'"
    RUN "data get entity @p playerGameType"
    SAYS "has the following entity data: \302\2476\061", "the player's data can be read"
    LEAVE

; ---------------------------------------------------------------- text components (compres.s)
; What is expected stands beside each check. Values "Horizon": reference/horizon/crates/horizon-client/src/game/administration/commands/
; text_commands_tests.rs; the others are worked out from the rules its text_commands.rs names
.macro BECOMES from, to                        ; as the title of the objective n: resolved for the source, the player
    RUN "scoreboard objectives modify n displayname \from"
    CSTR x0, "\from"
    CSTR x1, "\to"
    bl Lbecomes
.endm
.macro FAILS from, why                         ; the command says this
    RUN "tellraw @s \from"
    SAYS "\why", "a component is refused"
.endm
.macro TELLS from, text                        ; in the chat, colours as codes
    RUN "tellraw @s \from"
    CSTR x0, "\from"
    CSTR x1, "\text\n"
    bl Ltells
.endm
Lntfull:
    CSTR x0, "the tree of the test is full\n"
    bl _printf
    mov w0, #1
    bl _exit
; Lbecomes(x0 what was asked for, x1 what it should be now, as SNBT)
Lbecomes:
    ENTER 32
    stp x0, x1, [sp]
    ADR x0, Lntfull
    bl _nt_begin
    CSTR x0, "n"
    bl _sb_objective
    ldr x19, [x0, #OB_TITLE]
    ldr w20, [x19, #CT_LEN]                    ; a compound with that tag under the empty name
    ADR x21, wrapped
    mov w9, #10
    str w9, [x21]
    str wzr, [x21, #4]
    add x1, x19, #CT_DATA
    ldrb w9, [x1], #1
    strb w9, [x21, #3]
    add x0, x21, #6
    sub x2, x20, #1
    bl _memcpy
    add x9, x21, x20
    strb wzr, [x9, #5]
    mov x0, x21
    add x1, x20, #6
    bl _nt_parse
    CSTR x1, ""
    bl _nt_get
    mov x19, x0
    ldr x0, [sp, #8]
    bl _nt_snbt
    mov x1, x0
    mov x0, x19
    bl _nt_eq
    mov w20, w0
    cbnz w0, 1f
    mov x0, x19
    mov w1, #0
    mov x2, #0
    bl _nt_text
    ldp x9, x10, [sp]
    stp x0, x10, [sp, #-32]!
    str x9, [sp, #16]
    CSTR x0, "WRONG is  %s\n  wanted %s\n  from   %s\n"
    bl _printf
    add sp, sp, #32
1:  cmp w20, #0
    COND ne, "a component resolves to this"
    LEAVE
; Ltells(x0 what was asked for, x1 all that was said)
Ltells:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, said
    bl _strcmp
    mov w21, w0
    cbz w0, 1f
    ADR x9, said
    stp x9, x20, [sp, #-32]!
    str x19, [sp, #16]
    CSTR x0, "WRONG says %s  wanted %s  from   %s\n"
    bl _printf
    add sp, sp, #32
1:  cmp w21, #0
    COND eq, "a component says this"
    LEAVE
.zerofill __DATA,__bss,wrapped,65536,4
.text
Words:
    ENTER
    RUN "gamemode creative"
    RUN "kill @e[type=!player]"
    TICKS 1
    RUN "scoreboard objectives add pts dummy"
    RUN "scoreboard players set Holder pts 5"
    ; Horizon: a score, "text" before "score" before "selector" without a type, with one only that
    TELLS "{score:{name:Holder,objective:pts},selector:'@e[type=pig]'}", "5"
    TELLS "{type:score,text:x,score:{name:Holder,objective:pts}}", "5"
    TELLS "{type:text,text:x,score:{name:Holder,objective:pts}}", "x"
    TELLS "{text:x,selector:'@e[type=pig]'}", "x"
    ; the styles of the component, siblings behind what came in, hover and click stay
    BECOMES "{score:{name:Holder,objective:pts},color:red,extra:['!'],click_event:{action:suggest_command,command:hi}}", "{text:'5',color:red,extra:['!'],click_event:{action:suggest_command,command:hi}}"
    BECOMES "['a',{text:b,extra:[{score:{name:Holder,objective:pts},bold:true}],hover_event:{action:show_text,value:{score:{name:Holder,objective:pts}}}}]", "['a',{text:b,extra:[{text:'5',bold:true}],hover_event:{action:show_text,value:{text:'5'}}}]"
    BECOMES "{translate:'chat.type.text',with:['a',{score:{name:Holder,objective:pts}}],insertion:q}", "{translate:'chat.type.text',with:['a',{text:'5'}],insertion:q}"
    ; an unknown objective, nobody's score, a separator that is no field here
    BECOMES "{score:{name:Holder,objective:gone}}", "{text:''}"
    BECOMES "{score:{name:Nobody,objective:pts}}", "{text:''}"
    BECOMES "{text:hi,separator:{score:{name:Holder,objective:pts}}}", "{text:hi,separator:{score:{name:Holder,objective:pts}}}"
    ; "*" is the player it is for
    RUN "scoreboard players set @s pts 7"
    TELLS "{score:{name:'*',objective:pts}}", "7"
    BECOMES "{score:{name:'@s',objective:pts}}", "{text:'7'}"
    ; formats of numbers
    RUN "scoreboard players display numberformat Holder pts styled {color:gold,bold:true}"
    BECOMES "{score:{name:Holder,objective:pts}}", "{text:'5',color:gold,bold:true}"
    BECOMES "{score:{name:Holder,objective:pts},color:red}", "{text:'5',color:red,bold:true}"
    RUN "scoreboard players display numberformat Holder pts fixed five"
    BECOMES "{score:{name:Holder,objective:pts}}", "{text:five}"
    RUN "scoreboard players display numberformat Holder pts blank"
    BECOMES "{score:{name:Holder,objective:pts}}", "{text:''}"
    RUN "scoreboard players display numberformat Holder pts"
    ; data
    RUN "data merge storage test:t {answer:42,pair:[1,2],styled:{text:'42',color:red},list:[42,{text:x}],s:'a',picked:{score:{name:Holder,objective:pts}},many:{score:{name:'@e',objective:pts}}}"
    BECOMES "{nbt:'pair[]',storage:'test:t',separator:{text:'|'},plain:true}", "{text:'',extra:['1',{text:'|'},{text:'',extra:['2']}]}"
    TELLS "{nbt:'pair[]',storage:'test:t',separator:{text:'|'},plain:true}", "1|2"
    TELLS "{nbt:'pair[]',storage:'test:t',plain:true}", "1, 2"
    TELLS "{nbt:answer,storage:'test:t',extra:[{text:'!'}],plain:true}", "42!"
    BECOMES "{nbt:answer,storage:'test:t'}", "{text:'',extra:[{text:'42',color:gold}]}"
    BECOMES "{nbt:styled,storage:'test:t',interpret:true,color:blue}", "{text:'42',color:blue}"
    BECOMES "{nbt:'list[]',storage:'test:t',interpret:true}", "{text:x}"
    BECOMES "{nbt:picked,storage:'test:t',interpret:true}", "{text:'5'}"
    BECOMES "{nbt:gone,storage:'test:t'}", "{text:''}"
    RUN "data merge storage short {a:1}"
    TELLS "{nbt:a,storage:short,plain:true}", "1"
    BECOMES "{nbt:answer,storage:'nobody:t'}", "{text:''}"
    ; a chest, from where the source is: the player stands in 0 64 0
    RUN "setblock 0 64 -4 chest{lock:{count:3}}"
    TELLS "{nbt:'lock.count',block:'~ ~ ~-4',plain:true}", "3"
    TELLS "{nbt:'lock.count',block:'0 64 -4',plain:true}", "3"
    TELLS "{nbt:'lock.count',block:'0 64 -5',plain:true}", ""
    ; pigs. Horizon: joined with ", " in gray, or with what "separator" says
    RUN "summon pig 0.5 64 2.5 {NoAI:1b,UUID:[I;0,0,0,1]}"
    BECOMES "{selector:'@e[type=pig]'}", "{translate:'entity.minecraft.pig',insertion:'00000000-0000-0000-0000-000000000001',hover_event:{action:show_entity,id:'minecraft:pig',uuid:'00000000-0000-0000-0000-000000000001',name:{translate:'entity.minecraft.pig'}}}"
    RUN "team add t"
    RUN "team modify t color red"
    RUN "team modify t prefix '<'"
    RUN "team modify t suffix {text:'>',bold:true}"
    RUN "team join t @e[type=pig]"
    BECOMES "{selector:'@e[type=pig]'}", "{text:'',extra:['<',{translate:'entity.minecraft.pig'},{text:'>',bold:true}],color:red,insertion:'00000000-0000-0000-0000-000000000001',hover_event:{action:show_entity,id:'minecraft:pig',uuid:'00000000-0000-0000-0000-000000000001',name:{translate:'entity.minecraft.pig'}}}"
    RUN "summon armor_stand 0.5 64 2.5"
    RUN "team join t @e[type=armor_stand]"
    BECOMES "{selector:'@e[type=armor_stand]'}", "{translate:'entity.minecraft.armor_stand'}" ; Horizon's target_name: only mobs have the rest
    RUN "kill @e[type=armor_stand]"
    RUN "team remove t"
    RUN "data merge entity @e[type=pig,limit=1] {CustomName:{text:Bob,color:green}}"
    BECOMES "{selector:'@e[type=pig]',color:blue}", "{text:Bob,color:blue,insertion:'00000000-0000-0000-0000-000000000001',hover_event:{action:show_entity,id:'minecraft:pig',uuid:'00000000-0000-0000-0000-000000000001',name:{text:Bob,color:green}}}"
    RUN "summon pig 0.5 64 3.5 {NoAI:1b,CustomName:Eve}"
    TELLS "{selector:'@e[type=pig,sort=nearest]',separator:' | '}", "\302\247aBob\302\247r | Eve"
    TELLS "{selector:'@e[type=pig,sort=nearest]'}", "\302\247aBob\302\247r\302\2477, \302\247rEve" ; _sb_comp ends a style before the next
    TELLS "{selector:'@e[type=cow]'}", ""
    RUN "execute as @e[type=pig,name=Bob] run tellraw @p {score:{name:'*',objective:pts}}"
    ADR x0, said
    CSTR x1, "7\n"
    bl _strcmp
    cmp w0, #0
    COND eq, "* is the player it is for, not the pig that says it"
    TELLS "{nbt:NoAI,entity:'@e[type=pig]',plain:true}", "1b, 1b"
    ; Horizon: a name that finds several ends the command, in data only that value is left out
    FAILS "{score:{name:'@e[type=pig]',objective:pts}}", "Only one entity is allowed"
    BECOMES "{nbt:many,storage:'test:t',interpret:true}", "{text:''}"
    ; what cannot be read is found before anything is said, also deep inside
    FAILS "{text:a,extra:[{selector:'@q'}]}", "Invalid selector component: @q: "
    FAILS "{translate:q,with:[{selector:'@e x'}]}", "Invalid selector component: @e x: "
    FAILS "{text:a,hover_event:{action:show_text,value:{nbt:x,entity:'@e['}}}", "Invalid selector component: @e[: "
    FAILS "{extra:['a']}", "Invalid chat component"
    ; the line goes on as before: what stands behind the text of "execute"
    RUN "execute as @e[type=pig] run title @p actionbar {selector:'@s'}"
    RUN "execute store success score ok pts run tellraw @s {selector:'@s'}"
    CSTR x0, "pts"
    bl _sb_objective
    mov x1, x0
    CSTR x0, "ok"
    bl _sb_score
    ldr w0, [x0, #SC_VALUE]
    IS 1, "a resolved text inside of execute"
    ; in the chat of the window: the component goes along, for the mouse
    ADR x19, _ui_link
    ldr x20, [x19]
    ADR x9, linked
    str x9, [x19]
    ADR x21, _gc_say_fn
    ldr x22, [x21]
    ADR x9, _gc_chat
    str x9, [x21]
    RUN "tellraw @s {text:go,extra:[{score:{name:Holder,objective:pts}}],click_event:{action:run_command,command:'say hi'}}"
    str x22, [x21]
    str x20, [x19]
    ADR x9, linkn
    ldr w0, [x9]
    IS 1, "one message with links"
    ADR x0, linktext
    CSTR x1, "say hi"
    bl _strcmp
    IS 0, "a click on it runs this"
    ; which packs are on, in level.dat. A new world: the game's own and what lies in the folder; the experiments are off (save.rs)
    CSTR x0, "{Enabled:[vanilla,'file/own','file/two.zip'],Disabled:[minecart_improvements,redstone_experiments,trade_rebalance]}"
    bl Lpacks
    bl Lclose
    SYS "python3 test/pack_level.py build/t_func/world/level.dat"
    bl Lopen
    CKCALL _sb_open
    CSTR x0, "{Enabled:[vanilla,'file/own',trade_rebalance],Disabled:['file/two.zip',redstone_experiments]}"
    bl Lpacks                                   ; what is gone is off the list, the experiment stays
    RUN "scoreboard objectives add n dummy"
    RUN "scoreboard players set x n 0"
    RUN "function o:two"
    SCORE x, 10, "the zip is off: the function of the folder"
    RUN "datapack enable \"file/two.zip\" first"
    CSTR x0, "{Enabled:['file/two.zip',vanilla,'file/own',trade_rebalance],Disabled:[redstone_experiments]}"
    bl Lpacks
    RUN "datapack disable \"file/own\""
    CSTR x0, "{Enabled:['file/two.zip',vanilla,trade_rebalance],Disabled:['file/own',redstone_experiments]}"
    bl Lpacks
    bl Lclose
    ADR x9, _save_packs_fn
    ldr x0, [x9]
    cmp x0, #0
    COND eq, "a closed world has none"
    LEAVE
; Lpacks(x0 SNBT): what goes into level.dat now
Lpacks:
    ENTER 48
    mov x19, x0
    add x0, sp, #0
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ADR x9, _save_packs_fn
    ldr x9, [x9]
    mov x0, sp
    blr x9
    mov x0, sp
    bl _nbtw_end
    ADR x0, Lntfull
    bl _nt_begin
    ldp x0, x1, [sp]
    bl _nt_parse
    CSTR x1, "DataPacks"
    bl _nt_get
    mov x20, x0
    mov x0, x19
    bl _nt_snbt
    mov x1, x0
    mov x0, x20
    bl _nt_eq
    mov w21, w0
    cbnz w0, 1f
    mov x0, x20
    mov w1, #0
    mov x2, #0
    bl _nt_text
    stp x0, x19, [sp, #-16]!
    CSTR x0, "WRONG packs %s\n   wanted %s\n"
    bl _printf
    add sp, sp, #16
1:  mov x0, sp
    bl _nbtw_free
    cmp w21, #0
    COND ne, "the packs in level.dat"
    LEAVE
.zerofill __DATA,__bss,linkn,4,2
.zerofill __DATA,__bss,linktext,256,3
; in the place of chatlink.s: (w0 LQ_*, x1 text, w2 flags, x3 PP*)
linked:
    ENTER 32
    cmp w0, #2                                  ; LQ_SAY
    b.ne 9f
    mov x19, x3
    mov x0, x1
    CSTR x1, "go5"
    bl _strcmp
    cbnz w0, 9f
    ldr w9, [x19]                               ; PP_N, PE_START, PE_END
    ldp w10, w11, [x19, #8 + 12]
    cmp w9, #1
    ccmp w10, #0, #0, eq
    ccmp w11, #3, #0, eq
    b.ne 9f
    ldr x0, [x19, #8]
    ldr w1, [x19, #8 + 8]
    mov x2, #2                                  ; the mouse is on the 5, in "extra"
    mov x3, sp
    bl _link_at
    tbz w0, #1, 9f
    ldr w9, [sp, #4]                            ; LK_CLICK: LKC_RUN
    cmp w9, #2
    b.ne 9f
    ADR x0, linktext
    ldr x1, [sp, #24]                           ; LK_CTEXT
    mov x2, #256
    bl _strlcpy
    ADR x9, linkn
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
9:  LEAVE

FN _main
    ENTER 32
    mov w0, #90
    bl _alarm
    CSTR x0, "V"
    bl _getenv
    cbz x0, 1f
    ADR x9, verbose
    mov w10, #1
    str w10, [x9]
1:  CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "func: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    bl _al_init
    CKCALL _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    bl _book_init
    bl _sb_init
    bl _stat_init
    CKCALL _adv_init
    ADR x9, _ent_gone_fn
    ADR x10, _sb_gone
    str x10, [x9]
    ADR x9, _gc_say_fn
    ADR x10, hear
    str x10, [x9]
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, pl
    bl _player_init
    bl Lworld
    SYS "rm -rf build/t_func/world && mkdir -p build/t_func/world/datapacks"
    bl Lopen
    CKCALL _sb_open
    CSTR x0, "build/t_func/func.rows"
    bl replay
    bl Lclose
    bl Town
    bl Words

    CSTR x0, "func"
    bl _t_done
9:  LEAVE
