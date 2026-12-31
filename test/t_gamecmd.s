; The commands on the real modules of the game, without a window. Links every module but main:
;   ASFLAGS=-Ibuild/gen TN=gamecmd tools/t.sh <MODS without main> command gamecmd snbt
; Needs build/pack, prints SKIP without it. The world is 3x3 lit chunks with a stone floor at y 60..63.
; Expected numbers come from the game's rules worked out by hand (written at each check), never from gamecmd.s.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.include "command.inc"
.include "score.inc"
.set BX_LVL, 80                             ; blk.inc

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,said,65536,4            ; what was shown since the last RUN, one line after the other
.zerofill __DATA,__bss,saidn,8,3
.zerofill __DATA,__bss,stepsz,8,3
.zerofill __DATA,__bss,saidl,8,3               ; messages since the command
.zerofill __DATA,__bss,saidc,4,2               ; colour of the last line
.zerofill __DATA,__bss,verbose,4,2
.zerofill __DATA,__bss,cnt,4,2
.zerofill __DATA,__bss,lastent,8,3
.zerofill __DATA,__bss,nw,32,3
.zerofill __DATA,__bss,ldz,4096,4
.zerofill __DATA,__bss,nvr,48,3
.zerofill __DATA,__bss,nvv,48,3
.zerofill __DATA,__bss,nvi,48,3
.zerofill __DATA,__bss,nve,48,3
.zerofill __DATA,__bss,nvx,48,3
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
; runs one line; SAYS checks that its output holds a text
.macro RUN text
    CSTR x0, "\text"
    bl Lrun
.endm
.macro SAYS text, name
    CSTR x1, "\text"
    ADR x0, said
    bl _strstr
    bl Lsaid
    CHECK "\name", #0
.endm
.macro ITEM r, name                            ; its number
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w\r, w0
.endm

.macro LEVEL ench, v, name                    ; of the first stack
    mov x0, x19
    CSTR x1, "\ench"
    bl _item_ench_level
    IS \v, "\name"
.endm
.macro ERRS name                              ; the last line was a red one
    ADR x9, saidc
    ldr w0, [x9]
    MOV32 w10, 0xff5555
    cmp w0, w10
    COND eq, "\name"
.endm
.macro BLOCK x, y, z, name, what               ; that block is there
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w25, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    cmp w0, w25
    COND eq, "\what"
.endm
.macro POPT text, n, bytes:vararg              ; the options of that particle in a packet
    RUN "/particle minecraft:\text 3 70 3 0 0 0 0 1"
    ADR x0, _gc_popt
    ldr w20, [x0, #16]
    add x0, x0, #128
    .section __TEXT,__const
    91: .byte 0
    .ifnb \bytes
    .byte \bytes
    .endif
    .text
    ADR x1, 91b+1
    mov x2, #\n
    bl _memcmp
    cmp w0, #0
    mov w9, #\n
    ccmp w20, w9, #0, eq
    COND eq, "particle \text"
.endm
.macro ENTS n, name                            ; how many entities there are
    bl Lcount
    IS \n, "\name"
.endm
.macro TICKS n                                 ; the game's own order: player's vitals and entities, clocks, level
    mov w27, #\n
77: ADR x0, pl
    bl _player_tick
    CKCALL _sv_tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _gc_tick
    ADR x0, _lvl_main
    bl _lvl_tick
    subs w27, w27, #1
    b.ne 77b
.endm
.macro VT r, off
    ADR x9, _sv_vit
    ldr \r, [x9, #\off]
.endm
.macro FEQ s, v, name                          ; an f32
    MOV32 w9, \v
    fmov s16, w9
    fcmp \s, s16
    COND eq, "\name"
.endm
.macro PLP off, v, name                        ; a coordinate of the player, whole or half: v = twice of it
    ADR x9, pl
    ldr d0, [x9, #\off]
    fadd d0, d0, d0
    mov w9, #\v
    scvtf d1, w9
    fcmp d0, d1
    COND eq, "\name"
.endm
; Lhowmany(cstr type) -> w0 how many of that type
Lhowmany:
    ENTER
    bl _ent_find
    mov w19, w0
    ADR x9, cnt
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, count2
    mov w2, w19
    bl _ent_each
    ADR x9, cnt
    ldr w0, [x9]
    LEAVE
count2:
    ldr w9, [x0, #EN_TYPE]
    cmp w9, w1
    b.eq count1
    ret
; Lleft: prints what is there, for when a check fails
Lleft:
    ENTER
    ADR x9, verbose
    ldr w9, [x9]
    cbz w9, 9f
    ADR x0, _lvl_main
    ADR x1, 1f
    mov x2, #0
    bl _ent_each
9:  LEAVE
1:  ENTER 32
    mov x19, x0
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #EN_ID]
    ldr s0, [x19, #EN_HEALTH]
    fcvtzs w11, s0
    stp x0, x9, [sp]
    stp x10, x11, [sp, #16]
    CSTR x0, "    there: %s flags %x id %d health %d\n"
    bl _printf
    LEAVE
; Lcount -> w0 the living entities; lastent = the last one
Lcount:
    ENTER
    ADR x9, cnt
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, count1
    mov x2, #0
    bl _ent_each
    ADR x9, cnt
    ldr w0, [x9]
    LEAVE
count1:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    ADR x9, cnt
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, lastent
    str x0, [x9]
1:  ret
; the chat of the test: (cstr, w1 rgb)
hear:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, saidc
    str w20, [x9]
    ADR x9, saidl
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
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
    sub sp, sp, #16
    str x20, [sp]
    str x19, [sp, #8]
    CSTR x0, "    %06x %s\n"
    bl _printf
    add sp, sp, #16
1:  LEAVE
; Lsaid(x0 where SAYS found its text, or 0) -> x0 1 or 0, and what the line said instead goes to the log
Lsaid:
    cbz x0, 1f
    mov x0, #1
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, said
    str x9, [sp, #16]
    sub sp, sp, #16
    str x9, [sp]
    CSTR x0, "    it said: %s\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    ldp x29, x30, [sp], #32
    ret
; the compound in nw -> nvr
Lnwroot_t:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nvr
    bl _nbtr_root
    ldp x29, x30, [sp], #16
    ret
; replay(x0 path): lines a server answered, with blocks (test/data_rows.py --game): the same must be said, colours aside
replay:
    ENTER 16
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
2:  cmp x19, x20                                ; "C command"
    b.hs 8f
    add x23, x19, #1
    mov x0, x19
    mov w1, #10
    bl _strchr
    strb wzr, [x0]
    add x19, x0, #1
    mov w9, #'/'
    strb w9, [x23]
    ADR x24, rowwant
    mov x25, x24
3:  cmp x19, x20                                ; its answers
    b.hs 4f
    ldrb w9, [x19]
    cmp w9, #'A'
    b.ne 4f
    add x19, x19, #2
31: ldrb w9, [x19], #1
    strb w9, [x25], #1
    cmp w9, #10
    b.ne 31b
    b 3b
4:  strb wzr, [x25]
    mov x0, x23
    bl Lrun
    ADR x0, said                                ; without the codes of colours
    mov x1, x0
5:  ldrb w9, [x0], #1
    cmp w9, #0xc2
    b.ne 6f
    ldrb w10, [x0]
    cmp w10, #0xa7
    b.ne 6f
    add x0, x0, #2
    b 5b
6:  strb w9, [x1], #1
    cbnz w9, 5b
    add w21, w21, #1
    ADR x0, said
    mov x1, x24
    bl _strcmp
    cbz w0, 2b
    add w22, w22, #1
    sub sp, sp, #32
    ADR x9, said
    stp x23, x9, [sp]
    str x24, [sp, #16]
    CSTR x0, "WRONG %s\n  said %s  want %s"
    bl _printf
    add sp, sp, #32
    b 2b
8:  sub sp, sp, #16
    str x21, [sp]
    CSTR x0, "recorded lines: %d\n"
    bl _printf
    add sp, sp, #16
    mov w0, w22
    IS 0, "every recorded line is answered as the server did"
    LEAVE
.zerofill __DATA,__bss,rowwant,65536,4
Lrun:
    ENTER
    mov x19, x0
    ADR x9, saidn
    str xzr, [x9]
    ADR x9, saidl
    str xzr, [x9]
    ADR x9, said
    strb wzr, [x9]
    ADR x9, verbose
    ldr w9, [x9]
    cbz w9, 1f
    sub sp, sp, #16
    str x19, [sp]
    CSTR x0, "%s\n"
    bl _printf
    add sp, sp, #16
1:  mov x0, x19
    CKCALL _gc_line
    LEAVE

; Lborder(): where /worldborder center puts ^left ^forwards. args.rs LocalXZ: turned by the yaw, however far down one looks
Lborder:
    ENTER
    RUN "/execute positioned 0.0 64 0.0 rotated 0 60 run worldborder center ^ ^10"
    SAYS "10.00", "worldborder center ^ ^10 while looking down"
    RUN "/execute positioned 100.0 64 0.0 rotated 0 60 run worldborder center ^10 ^"
    SAYS "110.00", "^10 ^ is to the left"
    RUN "/worldborder center 0.0 0.0"
    LEAVE

; Lnbtids(): items in the NBT of /setblock, /data and /summon, their ids without minecraft:. As Horizon, where all of them go
; through item_nbt.rs decode_item: item_data.rs read_levels and canonical_component_value
.macro CHEST ench, v, name                    ; of the first stack in the chest
    ADR x0, _lvl_main
    mov w1, #3
    mov w2, #64
    mov w3, #3
    bl _lvl_be
    cbz x0, 7751f
    add x0, x0, #BE_ITEMS
    CSTR x1, "\ench"
    bl _item_ench_level
7751:
    IS \v, "\name"
.endm
Lnbtids:
    ENTER
    RUN "/kill @e[type=item]"
    RUN "/setblock 3 64 3 chest{Items:[{Slot:0b,id:\"diamond_sword\",components:{enchantments:{sharpness:3,looting:0}}}]}"
    CHEST "minecraft:sharpness", 3, "setblock: an enchantment without minecraft:"
    CHEST "minecraft:looting", 0, "level 0 is left out"
    RUN "/data merge block 3 64 3 {Items:[{Slot:0b,id:\"bow\",components:{\"minecraft:enchantments\":{power:4}}}]}"
    CHEST "minecraft:power", 4, "data merge block"
    RUN "/data modify block 3 64 3 Items[0].components set value {enchantments:{infinity:1}}"
    CHEST "minecraft:infinity", 1, "data modify block"
    RUN "/setblock 3 64 3 air"
    RUN "/kill @e[type=item]"
    RUN "/summon item ~2 ~ ~ {Item:{id:\"diamond_sword\",count:1,components:{enchantments:{smite:5}}}}"
    RUN "/data get entity @e[type=item,limit=1] Item.components"
    SAYS "minecraft:smite", "summon"
    RUN "/data merge entity @e[type=item,limit=1] {Item:{id:\"diamond_sword\",count:1,components:{enchantments:{knockback:2},stored_enchantments:{mending:1}}}}"
    RUN "/data get entity @e[type=item,limit=1] Item.components"
    SAYS "minecraft:mending", "data merge entity"
    SAYS "minecraft:smite", "with both spellings minecraft: comes later in the alphabet and counts (decode_patch: a BTreeMap)"
    RUN "/kill @e[type=item]"
    LEAVE

; Lbg(): two functions beside the test at once. Each waits for its number not to be 0 and then adds one to it
.zerofill __DATA,__bss,bgs,2*32,3
.zerofill __DATA,__bss,bgv,16,3
.text
bg_fn:
    ldar w9, [x0]
    cbz w9, bg_fn
    add w9, w9, #1
    str w9, [x0]
    ret
Lbg:
    ENTER
    ADR x19, bgs
    ADR x20, bgv
    mov x0, x19
    bl _side_done
    IS 0, "nothing started is not done"
    mov x0, x19
    bl _side_join                             ; and nothing to wait for
    mov x0, x19
    ADR x1, bg_fn
    mov x2, x20
    bl _side_start
    IS 1, "_side_start"
    add x0, x19, #32
    ADR x1, bg_fn
    add x2, x20, #4
    bl _side_start
    IS 1, "a second one beside it"
    mov x0, x19
    bl _side_done
    IS 0, "it still runs"
    mov w9, #40
    add x10, x20, #4
    stlr w9, [x10]
    add x0, x19, #32
    bl _side_join
    ldr w0, [x20, #4]
    IS 41, "the second one is over first"
    mov w9, #7
    stlr w9, [x20]
1:  mov x0, x19
    bl _side_done
    cbz w0, 1b
    ldr w0, [x20]
    IS 8, "done, and its result is there"
    mov x0, x19
    ADR x1, bg_fn                           ; the same record again without a join: 8 is not 0
    mov x2, x20
    bl _side_start
    mov x0, x19
    bl _side_join
    ldr w0, [x20]
    IS 9, "the record a second time"
    mov x0, x19
    bl _side_done
    IS 0, "after the join nothing is left"
    LEAVE

; Lseatswap(): what belongs to a player in gamecmd.s and gseat change places, as _srv_seat_swap and _gc_turn do it
.zerofill __DATA,__bss,gseat,256,4
Lseatswap:
    GOT x9, _gc_seat
    ADR x10, gseat
1:  ldp x11, x12, [x9], #16
    cbz x11, 3f
2:  ldrb w13, [x11]
    ldrb w14, [x10]
    strb w14, [x11], #1
    strb w13, [x10], #1
    subs x12, x12, #1
    b.ne 2b
    b 1b
3:  mov w0, #0x4240                         ; and in the tables, which hold the mobs' too: a guest's entity id
    movk w0, #0xF, lsl #16
    b _gc_turn
.macro TAGGED who, tag, what, name
    RUN "/execute if entity \who[tag=\tag]"
    SAYS "\what", "\name"
.endm
; Lseats(): the host, a guest and a cow each have tags and attributes of their own
Lseats:
    ENTER
    RUN "/summon cow ~2 ~ ~ {NoAI:1b}"
    RUN "/attribute @e[type=cow,limit=1] max_health base set 17"
    RUN "/tag @e[type=cow] add t_cow"
    RUN "/tag @s add t_host"
    RUN "/attribute @s max_health base set 22"
    RUN "/attribute @s max_health modifier add test:h 3 add_value"
    bl Lseatswap                             ; a new player's seat is all zero
    mov w0, #0
    CKCALL _gc_attr_count
    cmp w0, #0
    COND eq, "a new guest has no attributes of the host's"
    TAGGED @s, t_host, "failed", "and no tag of theirs"
    TAGGED "@e", t_cow, "passed", "the cow keeps its tag in a guest's turn"
    RUN "/attribute @e[type=cow,limit=1] max_health base get"
    SAYS "17.0", "and its health"
    RUN "/tag @s add t_guest"
    TAGGED @s, t_guest, "passed", "a guest's own tag"
    RUN "/attribute @s max_health base set 30"
    RUN "/attribute @s max_health modifier add test:g 5 add_value"
    RUN "/attribute @s max_health get"
    SAYS "35.0", "a guest's own attribute"
    ADR x20, _sv_vit                         ; they die and come back
    ldr s8, [x20, #VT_HEALTH]
    str wzr, [x20, #VT_HEALTH]
    CKCALL _gc_body_tick
    fmov s0, #20.0
    str s0, [x20, #VT_HEALTH]
    CKCALL _gc_body_tick
    str s8, [x20, #VT_HEALTH]
    RUN "/attribute @s max_health get"
    SAYS "30.0", "a guest's new body has the base, not the modifiers"
    bl Lseatswap
    RUN "/attribute @s max_health get"
    SAYS "25.0", "the host kept both"
    TAGGED @s, t_host, "passed", "and the tag"
    TAGGED @s, t_guest, "failed", "and got none of the guest's"
    bl Lseatswap
    CKCALL _gc_none
    mov w0, #0
    CKCALL _gc_attr_count
    cmp w0, #0
    COND eq, "a guest who left has no attributes"
    TAGGED @s, t_guest, "failed", "and no tags"
    bl Lseatswap
    RUN "/attribute @s max_health get"
    SAYS "25.0", "the host still has theirs"
    TAGGED "@e", t_cow, "passed", "and the cow too"
    RUN "/attribute @s max_health modifier remove test:h"
    RUN "/attribute @s max_health base reset"
    RUN "/tag @s remove t_host"
    RUN "/kill @e[type=cow]"
    TICKS 25
    RUN "/kill @e[type=item]"
    RUN "/kill @e[type=experience_orb]"
    LEAVE

; Lbeside(): a typed /locate looks beside the game. What it says must be what "/execute run locate" says at once
.zerofill __DATA,__bss,atonce,1024,3
.macro BESIDE text, name
    CSTR x0, "/execute run \text"
    CSTR x1, "/\text"
    mov x2, #0
    bl Lbeside1
    CHECK "\name", 0
.endm
Lbeside:
    ENTER
    mov w0, #0                              ; the dimension this thread works for
    bl _dim_as
    mov x0, #1234
    mov w1, #0
    bl _gen_init_dim
    BESIDE "locate structure #minecraft:village", "a typed /locate structure is answered from a later tick, for the place it was typed at"
    BESIDE "locate biome desert", "locate biome too"
    BESIDE "locate structure minecraft:mansion", "a rare one"
.irp n, mushroom_fields, ice_spikes, eroded_badlands, pale_garden
    BESIDE "locate biome \n", "a biome that is far"
.endr
    RUN "/locate biome the_end"
    ERRS "a biome this dimension has not: at once"
    ; one that is looked for everywhere and is not there: the_end is only within 64 chunks of the middle (EndBiomeSource), and
    ; the search is 6400 blocks wide
    mov w0, #2                              ; the dimension this thread works for
    bl _dim_as
    mov x0, #1234
    mov w1, #2
    bl _gen_init_dim
    ADR x9, pl
    ldr d8, [x9, #PL_POS]
    mov w10, #20000
    scvtf d0, w10
    str d0, [x9, #PL_POS]
    BESIDE "locate biome the_end", "a biome that is nowhere around"
    ADR x9, pl
    str d8, [x9, #PL_POS]
    mov w0, #0                              ; the dimension this thread works for
    bl _dim_as
    mov x0, #1234
    mov w1, #0
    bl _gen_init_dim
    ADR x9, bside                            ; the game must not feel it: no line and no tick may take as long as a tick is
    ldp x10, x11, [x9]
    sub sp, sp, #16
    stp x10, x11, [sp]
    CSTR x0, "beside a search: the longest line or tick %ld us; a search that found nothing took %ld us\n"
    bl _printf
    add sp, sp, #16
    ADR x9, bside
    ldp x10, x11, [x9]
    MOV32 w12, 50000
    cmp x11, x12
    COND hi, "a search that finds nothing takes longer than a tick"
    ADR x9, bside
    ldr x10, [x9]
    MOV32 w12, 50000
    cmp x10, x12
    COND lo, "and no line or tick meanwhile takes 50 ms"
.irp other, "/locate poi meeting", "/locate structure nope"
    CSTR x0, "/execute run locate structure #minecraft:village"
    CSTR x1, "/locate structure #minecraft:village"
    CSTR x2, "\other"
    bl Lbeside1
    CHECK "another /locate from another place does not change where the first one was typed", 0
.endr
    RUN "/locate structure minecraft:ruined_portal_nether"
    ERRS "one of another dimension: not found, at once"
    RUN "/summon end_crystal ~3 ~ ~"
    RUN "/kill @e[type=end_crystal]"
    SAYS "Killed", "a crystal"
    RUN "/kill @e[type=end_crystal]"
    ERRS "and it is gone"
    RUN "/locate structure nope"
    ADR x9, saidn
    ldr x9, [x9]
    cmp x9, #0
    COND ne, "a mistake is told at once"
    RUN "/locate structure #minecraft:village"
    CKCALL _gen_free                         ; another dimension: no answer comes any more
    mov w20, #0
1:  ADR x0, _lvl_main
    CKCALL _gc_tick
    mov w0, #20000
    bl _usleep
    add w20, w20, #1
    cmp w20, #10
    b.ne 1b
    ADR x9, saidn
    ldr x9, [x9]
    cmp x9, #0
    COND eq, "a search the generator's end has cut off says nothing"
    LEAVE
; Lbeside1(x0 the line that answers at once, x1 the typed one, x2 a line typed from elsewhere meanwhile or 0) -> w0 1 as it should be
Lbeside1:
    ENTER
    mov x19, x1
    mov x22, x2
    bl Lrun
    ADR x0, atonce
    ADR x1, said
    mov x2, #1024
    bl _strlcpy
    bl _rt_time_ns
    mov x23, x0
    mov x24, x0
    mov x0, x19
    bl Lrun
    bl Llongest
    ADR x9, saidn
    ldr x9, [x9]
    cbnz x9, 9f                              ; nothing yet
    ADR x20, pl
    ldr d8, [x20, #PL_POS]                   ; the player walks on
    fmov d0, #20.0
    fadd d0, d0, d8
    str d0, [x20, #PL_POS]
    cbz x22, 3f
    mov x0, x22
    bl Lrun
    ADR x9, saidn                            ; what that one says does not count
    str xzr, [x9]
    ADR x9, said
    strb wzr, [x9]
3:  mov w21, #0
1:  mov w0, #2000
    bl _usleep
    bl _rt_time_ns
    mov x23, x0
    ADR x0, _lvl_main
    CKCALL _gc_tick
    bl Llongest
    ADR x9, saidn
    ldr x9, [x9]
    cbnz x9, 2f
    add w21, w21, #1
    cmp w21, #3000
    b.ne 1b
2:  str d8, [x20, #PL_POS]
    ADR x0, atonce
    CSTR x1, "Could not find"
    bl _strstr
    cbz x0, 4f
    bl _rt_time_ns                           ; found nothing: how long it looked
    sub x0, x0, x24
    mov x9, #1000
    udiv x0, x0, x9
    ADR x9, bside
    ldr x10, [x9, #8]
    cmp x0, x10
    csel x0, x0, x10, hi
    str x0, [x9, #8]
4:  ADR x0, atonce
    ADR x1, said
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ADR x9, atonce
    ldrb w9, [x9]
    cmp w9, #0
    csel w0, w0, wzr, ne
    LEAVE
9:  mov w0, #0
    LEAVE

.zerofill __DATA,__bss,bside,16,3               ; microseconds: the longest line or tick, the longest search without a result
; Llongest: the time since x23 into bside when it is longer. Keeps x19 up
Llongest:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _rt_time_ns
    sub x0, x0, x23
    mov x9, #1000
    udiv x0, x0, x9
    ADR x9, bside
    ldr x10, [x9]
    cmp x0, x10
    csel x0, x0, x10, hi
    str x0, [x9]
    ldp x29, x30, [sp], #16
    ret

; Lknown() -> w0 recipes in the book
Lknown:
    ENTER 16
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov w10, #RC_SIZE
    udiv x9, x9, x10
    ADR x10, _book_known
    mov w0, #0
1:  ldrb w11, [x10], #1
    and w11, w11, #1
    add w0, w0, w11
    subs x9, x9, #1
    b.ne 1b
    LEAVE
; Lscore(cstr who, cstr objective) -> w0 its score, NOSCORE without
.zerofill __DATA,__bss,zname,64,3
Lscore:
    ENTER
    mov x19, x0
    ldrb w9, [x0]
    cbnz w9, 1f
    ADR x19, _sb_me
1:  cmp w9, #'*'
    b.ne 2f
    ADR x19, zname
2:  mov x0, x1
    bl _sb_objective
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl _sb_score
    cbz x0, 9f
    ldr w0, [x0, #SC_VALUE]
    LEAVE
9:  mov w0, #-99
    LEAVE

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

; Lagain: the newest entity is written, forgotten and made again from what was written
Lagain:
    ENTER
    bl Lcount
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    ADR x9, lastent
    ldr x2, [x9]
    CKCALL _entsave_put
    CKCALL Lnwroot_t
    ADR x9, lastent
    ldr x0, [x9]
    CKCALL _ent_remove
    ADR x0, _lvl_main
    ADR x1, nvr
    CKCALL _entsave_summon
    cmp x0, #0
    COND gt, "a mob is made again from its compound"
    ADR x0, nw
    CKCALL _nbtw_free
    LEAVE

.ifdef GUESTS
.include "t_gamecmd_guests.inc"
.endif
FN _main
    ENTER 32
    mov w0, #60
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
    CSTR x0, "gamecmd: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    CKCALL _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    bl _book_init                              ; as main.s
    bl _sb_init
    bl _stat_init
    ADR x9, _ent_gone_fn
    ADR x10, _sb_gone
    str x10, [x9]
    ADR x9, _gc_say_fn
    ADR x10, hear
    str x10, [x9]
    RUN "/give @s stone"                       ; before a world: nothing, and no crash
    ADR x9, saidn
    ldr x0, [x9]
    IS 0, "nothing is said outside a world"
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
.macro SETRULE name, value                    ; as the save file does it
    CSTR x0, "\name"
    bl _rule_find
    ADR x9, _sv_rules
    mov w10, #\value
    str w10, [x9, w0, uxtw #2]
.endm
    SETRULE mob_griefing, 0
    SETRULE random_tick_speed, 7
    ADR x0, pl
    ADR x1, _lvl_main
    CKCALL _gc_enter
    CKCALL _sb_open
    ADR x0, _sb_me
    CKCALL _stat_open                           ; as main.s does: a kill counts there first
    ADR x9, _ent_g
    ldr w0, [x9, #G_GRIEF]
    IS 0, "a loaded rule gets to its module"
    RUN "/gamerule random_tick_speed"
    SAYS "7", "and is still as loaded"
    RUN "/gamerule mob_griefing true"
    RUN "/gamerule random_tick_speed 3"

    ; ---- chat
    RUN "hello"
    SAYS "> hello", "chat is shown"

    ; ---- give: 70 stone are 64 and 6
    RUN "/give @s minecraft:stone 70"
    ADR x19, _sv_inv
    ITEM 20, stone
    ldp w0, w1, [x19]
    cmp w0, w20
    ccmp w1, #0, #4, eq
    COND ne, "slot 0 has the stone"
    ldr w0, [x19, #SK_COUNT]
    IS 64, "the first stack is full"
    ldr w0, [x19, #SK_SIZE+SK_COUNT]
    IS 6, "the rest is in slot 1"

    RUN "/gamerule spawn_mobs false"               ; only what the test calls may be there
    ; ---- clear: 70 there, 66 go
    RUN "/clear @s stone 0"
    SAYS "70", "clear 0 counts"
    ldr w0, [x19, #SK_COUNT]
    IS 64, "and takes nothing"
    RUN "/clear @s stone 66"
    ldr w0, [x19, #SK_COUNT]
    IS 0, "clear 66: the first stack is gone"
    ldr w0, [x19, #SK_SIZE+SK_COUNT]
    IS 4, "clear 66: 4 of the second are left"
    RUN "/clear"
    ldr w0, [x19, #SK_SIZE+SK_COUNT]
    IS 0, "clear takes everything"
    RUN "/clear"
    ERRS "clear of nothing fails"
    ENTS 0, "nothing lies around"
    RUN "/give @s stone 2368"                      ; 37 stacks: 36 fit, one falls at the feet
    ENTS 1, "what does not fit is thrown"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_STACK+SK_COUNT]
    IS 64, "all of the 37th stack"
    RUN "/kill @e[type=item]"
    ENTS 0, "kill removes an item"
    RUN "/clear"
    RUN "/give @s diamond_sword[damage=5,custom_name=\"Bob\"]"
    ldr w0, [x19, #SK_DAMAGE]
    IS 5, "give with components: damage"
    mov x0, x19
    CSTR x1, "minecraft:custom_name"
    sub sp, sp, #64
    mov x2, sp
    bl _item_comp_get
    add sp, sp, #64
    IS 8, "give with components: a name"
    RUN "/enchant @s sharpness 3"
    mov x0, x19
    CSTR x1, "minecraft:sharpness"
    bl _item_ench_level
    IS 3, "enchant: sharpness 3"
    ldr w0, [x19, #SK_DAMAGE]
    IS 5, "enchant keeps the damage"
    RUN "/enchant @s smite 1"
    ERRS "smite does not go with sharpness"
    RUN "/enchant @s protection 1"
    ERRS "protection does not go on a sword"
    RUN "/item replace entity @s hotbar.4 from entity @s weapon.mainhand"
    ldr w0, [x19, #4*SK_SIZE+SK_DAMAGE]
    IS 5, "item replace from: the copy has the damage"
    add x0, x19, #4*SK_SIZE
    CSTR x1, "minecraft:sharpness"
    bl _item_ench_level
    IS 3, "item replace from: and the enchantment"
    RUN "/item replace entity @s armor.head with diamond_helmet"
    ITEM 20, diamond_helmet
    ldr w0, [x19, #39*SK_SIZE]
    cmp w0, w20
    COND eq, "item replace with: the helmet is on"
    RUN "/clear"
    ldr w0, [x19, #39*SK_SIZE+SK_COUNT]
    IS 0, "clear takes the armor too"

    ; ---- setblock, fill, clone
    RUN "/setblock 3 65 3 oak_planks"
    BLOCK 3, 65, 3, "oak_planks", "setblock"
    RUN "/setblock 3 65 3 oak_planks"
    ERRS "the same block again fails"
    RUN "/setblock 3 65 3 dirt keep"
    ERRS "keep fails on a block"
    BLOCK 3, 65, 3, "oak_planks", "and leaves it"
    RUN "/setblock 3 65 3 air destroy"
    BLOCK 3, 65, 3, "air", "destroy"
    ENTS 1, "destroy drops the block"
    RUN "/kill @e[type=item]"
    RUN "/setblock 100 65 100 stone"
    ERRS "an unloaded place fails"
    RUN "/setblock 3 64 3 oak_stairs[facing=west,half=top]"
    BLOCK 3, 64, 3, "oak_stairs[facing=west,half=top]", "setblock with a state"
    RUN "/setblock 3 64 3 chest{Items:[{Slot:4b,id:\"minecraft:diamond\",count:7}]}"
    ADR x0, _lvl_main
    mov w1, #3
    mov w2, #64
    mov w3, #3
    bl _lvl_be
    mov x20, x0
    cmp x0, #0
    COND ne, "setblock chest: it has a block entity"
    cbz x20, 1f
    ldr w0, [x20, #BE_ITEMS+4*SK_SIZE+SK_COUNT]
    IS 7, "setblock with NBT: 7 diamonds in slot 4"
1:  RUN "/item replace block 3 64 3 container.0 with stick 12"
    cbz x20, 1f
    ldr w0, [x20, #BE_ITEMS+SK_COUNT]
    IS 12, "item replace block"
1:  RUN "/execute if data block 3 64 3 Items run say has"
    RUN "/execute if block 3 64 3 chest{Items:[{id:\"minecraft:diamond\"}]} run say yes"
    SAYS "yes", "if block with NBT finds part of a list"
    RUN "/execute if block 3 64 3 chest{Items:[{id:\"minecraft:apple\"}]} run say yes"
    ADR x9, saidn
    ldr x0, [x9]
    IS 0, "if block with NBT that is not there"
    RUN "/clone 3 64 3 3 64 3 6 64 3"
    ADR x0, _lvl_main
    mov w1, #6
    mov w2, #64
    mov w3, #3
    bl _lvl_be
    cmp x0, #0
    cbz x0, 1f
    ldr w0, [x0, #BE_ITEMS+4*SK_SIZE+SK_COUNT]
1:  IS 7, "clone copies what is in the chest"
    RUN "/fill 3 64 3 6 64 3 air"
    ENTS 0, "replacing a chest drops nothing"
    RUN "/fill 0 64 4 4 66 6 glass"                 ; 5 * 3 * 3 = 45
    SAYS "45", "fill counts"
    BLOCK 0, 64, 4, "glass", "fill: first corner"
    BLOCK 4, 66, 6, "glass", "fill: last corner"
    RUN "/fill 0 64 4 4 66 6 stone hollow"
    BLOCK 2, 65, 5, "air", "hollow: the middle is air"
    BLOCK 1, 64, 4, "stone", "hollow: the shell is stone"
    RUN "/fill -16 0 -16 31 60 31 stone"
    ERRS "too many blocks"
    RUN "/fill 0 64 4 4 66 6 air"
    BLOCK 1, 64, 4, "air", "fill with air"
    ; a torch falls when the block under it goes: neighbours are told
    RUN "/setblock 8 64 8 dirt"
    RUN "/setblock 8 65 8 torch"
    RUN "/setblock 8 64 8 air"
    TICKS 2
    BLOCK 8, 65, 8, "air", "a torch does not float after setblock"
    RUN "/kill @e[type=item]"
    ; a comparator behind a block hears of the composter there
    RUN "/setblock 8 64 8 composter"
    RUN "/setblock 9 64 8 stone"
    RUN "/setblock 10 64 8 comparator[facing=west]"
    TICKS 4
    BLOCK 10, 64, 8, "comparator[facing=west,powered=false]", "comparator: an empty composter"
    RUN "/setblock 8 64 8 composter[level=5]"
    TICKS 4
    BLOCK 10, 64, 8, "comparator[facing=west,powered=true]", "comparator: a composter behind a block"
    RUN "/fill 8 64 8 10 64 8 air"
    TICKS 2
    RUN "/kill @e[type=item]"

    ; ---- tp
    RUN "/tp @s 5.5 70 -3.5 90 45"
    PLP PL_POS, 11, "tp x"
    PLP PL_POS+8, 140, "tp y"
    PLP PL_POS+16, -7, "tp z"
    PLP PL_PREV+8, 140, "tp: no slide from the old place"
    ADR x9, pl
    ldr s0, [x9, #PL_YAW]
    FEQ s0, 0x42b40000, "tp yaw 90"
    ADR x9, pl
    ldr s0, [x9, #PL_PITCH]
    FEQ s0, 0x42340000, "tp pitch 45"
    RUN "/tp ~ ~ ~2"
    PLP PL_POS+16, -3, "tp relative"
    RUN "/tp @s 0.5 64 0.5 0 0"
    TICKS 5
    PLP PL_POS+8, 128, "still standing on the floor"

    ; ---- summon
    RUN "/summon zombie 2.5 64 2.5"
    ENTS 1, "summon a zombie"
    ADR x9, lastent
    ldr x20, [x9]
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    ldr w9, [x20, #EN_TYPE]
    cmp w9, w0
    COND eq, "it is one"
    ldr s0, [x20, #EN_HEALTH]
    FEQ s0, 0x41a00000, "with 20 health"
    ldr x0, [x20, #EN_AI]
    cmp x0, #0
    COND ne, "and a mind"
    RUN "/execute as @e[type=zombie] run say hi"
    SAYS "Zombie", "@e finds it"
    RUN "/damage @e[type=zombie,limit=1] 3 magic"
    ldr s0, [x20, #EN_HEALTH]
    FEQ s0, 0x41880000, "damage: magic goes through armor, 17 left"
    RUN "/tag @e[type=zombie] add boss"
    RUN "/tag @e[tag=boss] list"
    SAYS "boss", "tags"
    RUN "/tp @e[tag=boss] 4.5 64 4.5"
    ldr d0, [x20, #EN_POS]
    fmov d1, #4.5
    fcmp d0, d1
    COND eq, "tp a zombie"
    RUN "/effect give @e[tag=boss] speed 10 1"
    ldr w0, [x20, #E_NEFF]
    IS 1, "effect on a zombie"
    ldr w0, [x20, #E_EFF+EI_DUR]
    IS 200, "for 200 ticks"
    RUN "/effect give @e[tag=boss] instant_health 1 0"   ; undead: 6 damage by magic, but 10 ticks after a hit of 3 only 3 more
    RUN "/kill @e[tag=boss]"
    TICKS 25
    CSTR x0, "minecraft:zombie"
    bl Lhowmany
    IS 0, "a killed zombie is gone after 20 ticks of dying"
    RUN "/kill @e[type=!player]"
    RUN "/summon zombie 2.5 64 2.5 {NoAI:1b,Health:7f,IsBaby:1b,Tags:[\"a\",\"b\"],Rotation:[90f,0f],Motion:[0.0,0.25,0.0],UUID:[I;1,2,3,4]}"
    bl Lcount
    ADR x9, lastent
    ldr x20, [x9]
    ldr s0, [x20, #EN_HEALTH]
    FEQ s0, 0x40e00000, "summon with NBT: health"
    ldr w0, [x20, #EN_FLAGS]
    tst w0, #EF2_BABY
    COND ne, "summon with NBT: a baby"
    ldr s0, [x20, #EN_YAW]
    FEQ s0, 0x42b40000, "summon with NBT: rotation"
    ldr d0, [x20, #EN_VEL+8]
    fmov d1, #0.25
    fcmp d0, d1
    COND eq, "summon with NBT: motion"
    RUN "/execute as @e[tag=b] run say tagged"
    SAYS "tagged", "summon with NBT: tags"
    RUN "/summon pig 2.5 64 2.5 {UUID:[I;1,2,3,4]}"
    ERRS "the same UUID again"
    RUN "/kill @e[type=!player]"
    ; a name of its own
    RUN "/summon pig 2.5 64 2.5 {CustomName:\"Bacon\",NoAI:1b}"
    SAYS "Bacon", "summon says the custom name"
    bl Lcount
    ADR x9, lastent
    ldr x0, [x9]
    CSTR x1, "CustomName"
    sub sp, sp, #64
    mov x2, sp
    bl _entsave_nbt
    add sp, sp, #64
    IS 8, "the entity keeps CustomName"
    RUN "/summon pig 2.5 64 2.5 {CustomName:{text:\"Ham\",color:\"red\"}}"
    SAYS "Ham", "also from a compound"
    RUN "/execute as @e[name=Ham] run say here"
    SAYS "here", "name= finds it, without its color"
    bl Lleft
    RUN "/kill @e[type=!player]"
    bl Lleft
    TICKS 25
    bl Lleft
    RUN "/kill @e[type=!player]"
    ENTS 0, "all gone"
    bl Lleft

    RUN "/summon tnt 2.5 64 2.5 {fuse:33s}"
    bl Lcount
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_DATA0]
    IS 33, "summon tnt: its fuse"
    RUN "/kill @e[type=tnt]"
    RUN "/summon falling_block 2.5 80 2.5 {BlockState:{Name:\"minecraft:oak_stairs\",Properties:{facing:\"west\",half:\"top\"}}}"
    bl Lcount
    ADR x9, lastent
    ldr x20, [x9]
    CSTR x0, "minecraft:oak_stairs[facing=west,half=top]"
    bl _st_find
    ldr w9, [x20, #EN_DATA0]
    cmp w9, w0
    COND eq, "summon falling_block: its state"
    ldr w0, [x20, #EN_DATA0+4]
    IS 1, "it drops its item, hurts nobody and is not cancelled"
    ldr w0, [x20, #EN_DATA0+12]
    IS 40, "FallHurtMax"
    RUN "/kill @e[type=!player]"
    RUN "/summon falling_block 2.5 80 2.5 {BlockState:{id:\"minecraft:chipped_anvil\"},DropItem:0b,FallHurtMax:9}"
    bl Lcount
    ADR x9, lastent
    ldr x20, [x9]
    ldr w0, [x20, #EN_DATA0+4]
    IS 2, "an anvil hurts; told not to drop"
    ldr w0, [x20, #EN_DATA0+12]
    IS 9, "FallHurtMax as told"
    RUN "/kill @e[type=!player]"
    ; one that falls for real: it stands as a block in the end
    RUN "/summon falling_block 9.5 66 9.5"
    TICKS 40
    BLOCK 9, 64, 9, "sand", "a summoned falling block is sand and lands"
    ENTS 0, "and is gone as an entity"
    RUN "/setblock 9 64 9 air"
    RUN "/kill @e[type=!player]"
    RUN "/summon experience_orb 2.5 80 2.5 {Value:9}"
    bl Lcount
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_DATA0]
    IS 9, "summon experience_orb: its value"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_DATA0+4]
    IS 1, "one orb"
    ADR x9, lastent
    ldr x9, [x9]
    ldr s0, [x9, #EN_HEALTH]
    FEQ s0, 0x40a00000, "with 5 health"
    RUN "/kill @e[type=!player]"
    RUN "/summon item 2.5 80 2.5 {Item:{id:\"minecraft:diamond\",count:3},PickupDelay:7s}"
    bl Lcount
    ADR x9, lastent
    ldr x20, [x9]
    ldr w0, [x20, #EN_STACK+SK_COUNT]
    IS 3, "summon item: its count"
    ldr w0, [x20, #EN_PICKUP]
    IS 7, "summon item: its delay"
    RUN "/kill @e[type=!player]"
    ENTS 0, "nothing is left"
    RUN "/execute summon pig run tag @s add turned"
    bl Lcount
    ADR x9, lastent
    ldr x9, [x9]
    ldr s0, [x9, #EN_YAW]
    fcmp s0, #0.0
    COND eq, "execute summon looks south"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"

    ; ---- recipes: how many are known
    bl _book_reset                              ; the game has unlocked some already
    RUN "/recipe give @s stick"
    bl Lknown
    IS 1, "recipe give"
    RUN "/recipe give @s minecraft:stick"
    ERRS "it is known already"
    RUN "/recipe give @s *"
    bl Lknown
    mov w20, w0
    cmp w0, #1000                               ; the game has well over a thousand
    COND hi, "recipe give *"
    RUN "/recipe take @s stick"
    bl Lknown
    sub w0, w20, w0
    IS 1, "recipe take"
    RUN "/recipe take @s stick"
    ERRS "it was not known"
    RUN "/recipe take @s *"
    bl Lknown
    IS 0, "recipe take *"
    RUN "/recipe give @s no_such_recipe"
    ERRS "an unknown recipe"
    RUN "/recipe give @s armor_dye"
    ERRS "a special recipe cannot be learned"

    ; ---- the scoreboard: commands, kills, holders that die. The commands alone: test/t_scorecmd.s
.macro SCORE who, obj, v, name                  ; the score of a name; "" = the player, "*" = the text in zname
    CSTR x0, "\who"
    CSTR x1, "\obj"
    bl Lscore
    IS \v, "\name"
.endm
.set NOSCORE, -99                               ; Lscore: no such score
    RUN "/scoreboard objectives add d dummy"
    RUN "/scoreboard objectives add k totalKillCount"
    RUN "/scoreboard objectives add m minecraft.custom:minecraft.mob_kills"
    RUN "/scoreboard objectives add z minecraft.killed:minecraft.zombie"
    RUN "/scoreboard objectives add p minecraft.killed:minecraft.pig"
    RUN "/scoreboard objectives add h health"
    RUN "/summon zombie 2.5 64 2.5"
    bl Lcount
    ADR x9, lastent
    ldr x20, [x9]
    mov x0, x20
    bl _sb_who
    mov x1, x0
    ADR x0, zname
    bl _strcpy
    RUN "/scoreboard players set @e[type=zombie] d 5"
    SCORE "*", d, 5, "a zombie's score"
    RUN "/team add t"
    RUN "/team join t @e[type=zombie]"
    RUN "/execute as @e[team=t] run scoreboard players add @s d 1"
    SCORE "*", d, 6, "team= finds it"
    RUN "/execute store result score @s d run scoreboard players get @e[type=zombie,limit=1] d"
    SCORE "", d, 6, "execute store result score"
    RUN "/execute as @a[scores={d=6..7}] run scoreboard players set hit d 1"
    SCORE "hit", d, 1, "scores= finds the player"
    RUN "/execute as @a[scores={d=7..}] run scoreboard players set hit d 2"
    SCORE "hit", d, 1, "and not outside the range"
    RUN "/execute if score @s d matches 6 run scoreboard players set hit d 3"
    SCORE "hit", d, 3, "execute if score"
    ADR x0, _sv_vit
    bl _sb_tick
    SCORE "", h, 20, "health"
    SCORE "", k, NOSCORE, "nothing killed yet"
    RUN "/damage @e[type=zombie,limit=1] 100 player_attack by @s"
    SCORE "", k, 1, "totalKillCount"
    SCORE "", m, 1, "mob_kills"
    SCORE "", z, 1, "killed:zombie"
    SCORE "*", d, 6, "a dying one keeps its score"
    TICKS 25
    SCORE "*", d, NOSCORE, "one that is gone does not"
    ADR x0, zname
    bl _sb_team_of
    cmp x0, #0
    COND eq, "nor its team"
    ; hurt by the player, finished by a mob: the kill counts, "killed" does not. For 99 ticks, not for 100
    RUN "/kill @e[type=!player]"
.ifdef AI_PLAYERHIT
.set LATER, 3
    RUN "/summon pig 2.5 64 2.5 {NoAI:1b}"
    RUN "/summon zombie 5.5 64 5.5 {NoAI:1b}"
    RUN "/damage @e[type=pig,limit=1] 1 player_attack by @s"
    RUN "/damage @e[type=pig,limit=1] 100 mob_attack by @e[type=zombie,limit=1]"
    SCORE "", k, 2, "a mob had the last blow: still a kill"
    SCORE "", m, 2, "also in mob_kills"
    SCORE "", p, NOSCORE, "but not in killed:pig"
    RUN "/summon pig 2.5 64 2.5 {NoAI:1b}"
    RUN "/damage @e[type=pig,limit=1] 1 player_attack by @s"
    TICKS 99
    RUN "/kill @e[type=pig]"
    SCORE "", k, 3, "99 ticks later"
    RUN "/summon pig 2.5 64 2.5 {NoAI:1b}"
    RUN "/damage @e[type=pig,limit=1] 1 player_attack by @s"
    TICKS 100
    RUN "/kill @e[type=pig]"
    SCORE "", k, 3, "but not 100"
.else
.set LATER, 1
    RUN "/summon zombie 5.5 64 5.5 {NoAI:1b}"
    CSTR x0, "SKIP kills a mob finished: build/patches/player-credit.patch is not in\n"
    bl _printf
.endif
    ; no player had to do with it
    RUN "/summon pig 2.5 64 2.5"
    RUN "/kill @e[type=pig]"
    SCORE "", k, LATER, "a pig nobody hurt"
    ; the inner command kills the one that gets the result
    RUN "/execute store result score @e[type=zombie] d run kill @e[type=zombie]"
    SCORE "", k, LATER, "killed by a command"
    TICKS 25
    RUN "/kill @e[type=!player]"
    ENTS 0, "nobody is left after the board"
    RUN "/scoreboard objectives add bad nonsense"
    ERRS "an unknown criterion"
    RUN "/scoreboard objectives remove d"
    SCORE "", d, NOSCORE, "without its objective"

    ; ---- time
    RUN "/time set 6000"
    ADR x20, _lvl_main
    ldr x0, [x20, #LVL_DAYTIME]
    IS 6000, "time set"
    RUN "/time add 500"
    ldr x0, [x20, #LVL_DAYTIME]
    IS 6500, "time add"
    ldr x26, [x20, #LVL_TIME]
    TICKS 10
    ldr x0, [x20, #LVL_DAYTIME]
    IS 6510, "10 ticks go by"
    RUN "/time set night"
    ldr x0, [x20, #LVL_DAYTIME]
    IS 13000, "time set night"
    RUN "/time set day"                             ; the next one: 24000 + 1000
    ldr x0, [x20, #LVL_DAYTIME]
    IS 25000, "time set day goes on to tomorrow"
    ldr x0, [x20, #LVL_TIME]
    sub x0, x0, x26
    IS 10, "the game time is another"
    RUN "/time rate 2.5"
    TICKS 5                                         ; 12.5
    ldr x0, [x20, #LVL_DAYTIME]
    IS 25012, "rate 2.5: 12 whole ticks after 5"
    TICKS 1
    ldr x0, [x20, #LVL_DAYTIME]
    IS 25015, "and the halves add up"
    RUN "/time rate 1"
    RUN "/time pause"
    TICKS 3
    ldr x0, [x20, #LVL_DAYTIME]
    IS 25015, "pause"
    RUN "/time resume"
    RUN "/gamerule advance_time false"
    TICKS 3
    ldr x0, [x20, #LVL_DAYTIME]
    IS 25015, "advance_time off"
    RUN "/gamerule advance_time true"
    RUN "/time query day"
    SAYS "1015", "time query day"

    ; ---- weather
    ADR x21, _save_ws
    RUN "/weather thunder 100"
    ldp w0, w1, [x21, #WS_RAINING]
    and w0, w0, w1
    IS 1, "thunder is rain too"
    TICKS 10
    ldr w0, [x21, #WS_RAINTIME]
    IS 90, "its time runs"
    ldr s0, [x20, #LVL_THUNDER]                     ; 10 * 0.01
    MOV32 w9, 0x3dcccccd
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x358637bd
    fmov s1, w9
    fcmp s0, s1
    COND lt, "thunder comes 0.01 a tick"
    TICKS 90
    ldr w0, [x21, #WS_RAINING]
    IS 0, "and ends after 100"
    RUN "/weather clear"
    TICKS 1
    ldr w0, [x21, #WS_THUNDERTIME]
    IS 1, "clear: both wait at 1"
    RUN "/weather rain 50"
    RUN "/gamerule advance_weather false"
    TICKS 60
    ldr w0, [x21, #WS_RAINING]
    IS 1, "advance_weather off: it rains on"
    RUN "/gamerule advance_weather true"
    RUN "/weather clear"

    ; ---- gamemode, vitals
    RUN "/gamemode creative"
    ADR x22, pl
    ldr w0, [x22, #PL_MODE]
    IS 1, "creative"
    RUN "/gamemode creative"
    ldr w9, [x22, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x22, #PL_FLAGS]
    RUN "/damage @s 5 generic"
    VT s0, VT_HEALTH
    FEQ s0, 0x41a00000, "a creative player is not hurt"
    RUN "/gamemode survival"
    ldr w0, [x22, #PL_MODE]
    IS 0, "survival"
    ldr w0, [x22, #PL_FLAGS]
    tst w0, #PF_FLY
    COND eq, "and falls"
    RUN "/gamemode spectator"
    ldr w0, [x22, #PL_MODE]
    IS 3, "spectator"
    RUN "/gamemode survival"
    ldr w0, [x22, #PL_MODE]
    IS 0, "and survival again"
    TICKS 1
    RUN "/damage @s 5 generic"
    VT s0, VT_HEALTH
    FEQ s0, 0x41700000, "damage 5: 15 left"
    TICKS 25
    RUN "/effect give @s instant_health 1 0"        ; 4
    TICKS 2
    VT s0, VT_HEALTH
    fmov s1, #19.0
    fcmp s0, s1
    COND ge, "instant health"
    RUN "/effect give @s speed 30 1 true"
    VT w0, VT_NEFF
    IS 1, "effect give"
    ADR x9, _sv_vit
    ldr w0, [x9, #VT_EFF+EI_DUR]
    IS 600, "30 seconds"
    ADR x9, _sv_vit
    ldr w0, [x9, #VT_EFF+EI_FLAGS]
    IS 0, "hidden"
    TICKS 10
    ADR x9, _sv_vit
    ldr w0, [x9, #VT_EFF+EI_DUR]
    IS 590, "it runs out"
    RUN "/attribute @s movement_speed get"          ; 0.1 * (1 + 2 * 0.2)
    SAYS "0.14", "attribute: speed II"
    RUN "/effect clear @s speed"
    VT w0, VT_NEFF
    IS 0, "effect clear"
    RUN "/effect clear"
    ERRS "nothing to clear"

    ; ---- xp: level 0 needs 7, level 1 needs 9, level 2 needs 11
    RUN "/xp set @s 0 points"                   ; what the killed ones dropped
    RUN "/xp set @s 0 levels"
    RUN "/xp add @s 20"
    VT w0, VT_XPLEVEL
    IS 2, "xp add 20: level 2"
    RUN "/xp query @s points"
    SAYS "3 ", "and 3 points: 4 of 11 is 3.9999998 in the game's own floats, cut off"
    RUN "/xp add @s 3 levels"
    VT w0, VT_XPLEVEL
    IS 5, "xp add 3 levels"
    RUN "/xp set @s 10 levels"
    VT w0, VT_XPLEVEL
    IS 10, "xp set levels"
    RUN "/xp set @s 27 points"                      ; level 10 needs 27
    ERRS "27 points are the next level"
    RUN "/xp set @s 0 points"
    VT s0, VT_XPPROG
    fcmp s0, #0.0
    COND eq, "xp set points"
    RUN "/xp set @s 0 levels"

    ; ---- the world
    RUN "/difficulty peaceful"
    ldr w0, [x20, #LVL_DIFFICULTY]
    IS 0, "difficulty"
    RUN "/summon zombie"
    ERRS "no zombie in peaceful"
    ENTS 0, "none came"
    RUN "/summon pig 2.5 64 2.5"
    ENTS 1, "but a pig"
    RUN "/kill @e[type=pig]"
    RUN "/difficulty hard"
    RUN "/difficulty hard"
    ERRS "hard already"
    RUN "/spawnpoint @s 7 65 8"
    RUN "/setworldspawn 1 64 2"
    sub sp, sp, #64
    mov x0, sp
    add x1, sp, #32
    CKCALL _gc_respawn_point
    IS 1, "a place of his own"
    ldr d0, [sp, #32]
    fmov d1, #7.5
    fcmp d0, d1
    COND eq, "the spawnpoint"
    ADR x9, _sv_vit
    str wzr, [x9, #VT_SPAWN+12]
    mov x0, sp
    add x1, sp, #32
    CKCALL _gc_respawn_point
    IS 0, "none of his own"
    ldr d0, [sp, #32]
    fmov d1, #1.5
    fcmp d0, d1
    COND eq, "the world spawn"
    add sp, sp, #64
    MOV64 x9, 1234567890123
    str x9, [x20, #LVL_SEED]
    RUN "/seed"
    SAYS "1234567890123", "seed"
    RUN "/execute positioned over world_surface run tp @s ~ ~ ~"
    PLP PL_POS+8, 128, "the surface is at 64"
    ; the biome that is here: found by its name, and no other
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #64
    mov w3, #0
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    blr x9
    mov w21, w0
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    ubfiz x9, x21, #6, #32
    ldr w0, [x0, x9]
    bl _pack_str
    mov x21, x0
.macro RUNF text                               ; with that name in it
    sub sp, sp, #272
    str x21, [sp]
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "\text"
    bl _snprintf
    add x0, sp, #16
    bl Lrun
    add sp, sp, #272
.endm
    RUNF "/locate biome %s"
    SAYS "(0 block", "locate biome: right here"
    RUNF "/execute if biome ~ ~ ~ %s run say here"
    SAYS "here", "if biome"
    RUNF "/execute unless biome ~ ~ ~ %s run say here"
    ADR x9, saidn
    ldr x0, [x9]
    IS 0, "unless biome"
    ; where a result cannot be stored the command inside does not run either
    RUN "/clear"
    RUN "/setblock 3 64 3 chest"
    RUN "/execute store result block 3 65 3 x int 1 run give @s stone"
    ERRS "a block without data takes no result"
    ldr w0, [x19, #SK_COUNT]
    IS 0, "and gives nothing"
    RUN "/setblock 3 64 3 air"
    ; ---- version: horizon-core/src/version.rs, by the keys of version.rs
    RUN "/version"
    ADR x9, said                                ; lines
    mov w0, #0
1:  ldrb w10, [x9], #1
    cmp w10, #'\n'
    cinc w0, w0, eq
    cbnz w10, 1b
    IS 10, "version: header, eight facts, stable"
    SAYS "26.4.1", "version: its name"
    SAYS "5141", "version: data"
    SAYS "main", "version: series"
    SAYS "779 (0x30b)", "version: the protocol, also as hex"
    SAYS "Thu Dec 17 14:34:37 UTC 2026", "version: build time"
    SAYS "104.0", "version: resource packs"
    SAYS "129.0", "version: data packs"
    ; ---- item modify: apply_item_modifier of horizon-client/src/game/administration/commands/items.rs
    RUN "/item replace entity @s hotbar.0 with stick 5"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:3}"
    SAYS "1", "item modify says how many slots"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "set_count"
    RUN "/item modify entity @s hotbar.0 {type:\"minecraft:set_count\",count:3,add:true}"
    ldr w0, [x19, #SK_COUNT]
    IS 6, "set_count: add"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:100}"
    ldr w0, [x19, #SK_COUNT]
    IS 64, "set_count: no more than a stack"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:{type:\"uniform\",min:7,max:7}}"
    ldr w0, [x19, #SK_COUNT]
    IS 7, "set_count: uniform"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:{type:\"binomial\",n:9,p:1.0f}}"
    ldr w0, [x19, #SK_COUNT]
    IS 9, "set_count: binomial"
    RUN "/item modify entity @s hotbar.0 {type:\"limit_count\",limit:{max:4}}"
    ldr w0, [x19, #SK_COUNT]
    IS 4, "limit_count: max"
    RUN "/item modify entity @s hotbar.0 {type:\"limit_count\",limit:{min:6}}"
    ldr w0, [x19, #SK_COUNT]
    IS 6, "limit_count: min"
    RUN "/item modify entity @s hotbar.0 [{type:\"set_count\",count:2},{type:\"set_count\",count:5,add:true}]"
    ldr w0, [x19, #SK_COUNT]
    IS 7, "a list: one after the other"
    RUN "/item modify entity @s hotbar.0 {type:\"sequence\",functions:[{type:\"set_count\",count:2},{type:\"set_count\",count:1,add:true}]}"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "sequence"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:9,condition:{type:\"random_chance\",chance:0.0f}}"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "a condition that never holds"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:9,condition:{type:\"inverted\",term:{type:\"random_chance\",chance:0.0f}}}"
    ldr w0, [x19, #SK_COUNT]
    IS 9, "inverted"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:8,condition:{type:\"any_of\",terms:[{type:\"random_chance\",chance:0.0f},{type:\"random_chance\",chance:1.0f}]}}"
    ldr w0, [x19, #SK_COUNT]
    IS 8, "any_of"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:7,condition:{type:\"all_of\",terms:[{type:\"random_chance\",chance:1.0f},{type:\"random_chance\",chance:0.0f}]}}"
    ldr w0, [x19, #SK_COUNT]
    IS 8, "all_of"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:7,condition:{type:\"any_of\",terms:[{type:\"random_chance\",chance:0.0f}]}}"
    ldr w0, [x19, #SK_COUNT]
    IS 8, "any_of: none"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:7,condition:[{type:\"random_chance\",chance:1.0f},{type:\"random_chance\",chance:1.0f}]}"
    ldr w0, [x19, #SK_COUNT]
    IS 7, "a list of conditions: all"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:8}"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:1,condition:{type:\"weather_check\",raining:true}}"
    ERRS "a condition that is not here says so"
    ldr w0, [x19, #SK_COUNT]
    IS 8, "and changes nothing"
    RUN "/item modify entity @s hotbar.0 {type:\"set_count\",count:0}"
    ldr w0, [x19, #SK_ITEM]
    IS 0, "set_count 0: the slot is empty"
    RUN "/item replace entity @s hotbar.0 with stick 5"
    RUN "/item modify entity @s hotbar.0 {type:\"discard\"}"
    ldr w0, [x19, #SK_ITEM]
    IS 0, "discard"
    RUN "/item replace entity @s hotbar.0 with beef 5"
    RUN "/item modify entity @s hotbar.0 {type:\"furnace_smelt\"}"
    ITEM 20, cooked_beef
    ldr w0, [x19, #SK_ITEM]
    cmp w0, w20
    COND eq, "furnace_smelt: cooked beef"
    ldr w0, [x19, #SK_COUNT]
    IS 5, "furnace_smelt: 5"
    RUN "/item replace entity @s hotbar.0 with stick 5"
    RUN "/item modify entity @s hotbar.0 {type:\"set_item\",item:\"diamond\"}"
    ITEM 20, diamond
    ldr w0, [x19, #SK_ITEM]
    cmp w0, w20
    COND eq, "set_item: a diamond"
    ldr w0, [x19, #SK_COUNT]
    IS 5, "set_item: 5"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":-1},add:true}"
    LEVEL "minecraft:sharpness", 2, "set_enchantments 3 + -1"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 + -1: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":-3},add:true}"
    LEVEL "minecraft:sharpness", 0, "set_enchantments 3 + -3"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 + -3: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:250,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":10},add:true}"
    LEVEL "minecraft:sharpness", 255, "set_enchantments 250 + 10"
    LEVEL "minecraft:mending", 1, "set_enchantments 250 + 10: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":300},add:false}"
    LEVEL "minecraft:sharpness", 255, "set_enchantments 3 = 300"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 = 300: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":1},add:true}"
    LEVEL "minecraft:sharpness", 4, "set_enchantments 3 + 1"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 + 1: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":0},add:false}"
    LEVEL "minecraft:sharpness", 0, "set_enchantments 3 = 0"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 = 0: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":2147483647},add:true}"
    LEVEL "minecraft:sharpness", 0, "set_enchantments 3 + 2147483647"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 + 2147483647: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":2147483647},add:true}"
    LEVEL "minecraft:sharpness", 255, "set_enchantments 0 + 2147483647"
    LEVEL "minecraft:mending", 1, "set_enchantments 0 + 2147483647: the other one stays"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={sharpness:3,mending:1}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{\"minecraft:sharpness\":-2147483648},add:true}"
    LEVEL "minecraft:sharpness", 0, "set_enchantments 3 + -2147483648"
    LEVEL "minecraft:mending", 1, "set_enchantments 3 + -2147483648: the other one stays"
    RUN "/item replace entity @s hotbar.0 with book[custom_name=\"Probe book\"] 2"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{sharpness:3}}"
    ITEM 20, enchanted_book
    ldr w0, [x19, #SK_ITEM]
    cmp w0, w20
    COND eq, "a book becomes an enchanted one"
    ldr w0, [x19, #SK_COUNT]
    IS 1, "of them 1"
    RUN "/execute if items entity @s hotbar.0 enchanted_book[stored_enchantments={sharpness:3},custom_name=\"Probe book\",enchantments={}] run say yes"
    SAYS "yes", "with the enchantment stored and its name"
    RUN "/item replace entity @s hotbar.0 with book[custom_name=\"Probe book\",max_stack_size=16] 2"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{sharpness:3}}"
    ITEM 20, enchanted_book
    ldr w0, [x19, #SK_ITEM]
    cmp w0, w20
    COND eq, "a book becomes an enchanted one"
    ldr w0, [x19, #SK_COUNT]
    IS 2, "of them 2"
    RUN "/execute if items entity @s hotbar.0 enchanted_book[stored_enchantments={sharpness:3},custom_name=\"Probe book\",enchantments={}] run say yes"
    SAYS "yes", "with the enchantment stored and its name"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[!enchantments]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_enchantments\",enchantments:{sharpness:3}}"
    RUN "/execute if items entity @s hotbar.0 diamond_sword[!enchantments] run say yes"
    SAYS "yes", "enchantments that were taken off stay off"
    RUN "/item replace entity @s hotbar.0 with diamond_sword"
    RUN "/item modify entity @s hotbar.0 {type:\"set_damage\",damage:0.25f}"
    ldr w0, [x19, #SK_DAMAGE]
    IS 1170, "set_damage: a quarter is left"
    RUN "/item modify entity @s hotbar.0 {type:\"set_damage\",damage:1.0f,add:true}"
    ldr w0, [x19, #SK_DAMAGE]
    IS 0, "set_damage: add, no more than whole"
    RUN "/item replace entity @s hotbar.0 with stick"
    RUN "/item modify entity @s hotbar.0 {type:\"set_name\",name:{text:\"Rock\",color:\"red\"}}"
    RUN "/execute if items entity @s hotbar.0 stick[custom_name={text:\"Rock\",color:\"red\"}] run say yes"
    SAYS "yes", "set_name"
    RUN "/item modify entity @s hotbar.0 {type:\"set_name\",name:\"Wood\",target:\"item_name\"}"
    RUN "/execute if items entity @s hotbar.0 stick[custom_name={text:\"Rock\",color:\"red\"},item_name=\"Wood\"] run say yes"
    SAYS "yes", "set_name: item_name beside it"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[\"a\",\"b\"],mode:\"append\"}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"a\",\"b\"]] run say yes"
    SAYS "yes", "set_lore: append"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[\"c\"],mode:\"insert\",offset:1}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"a\",\"c\",\"b\"]] run say yes"
    SAYS "yes", "set_lore: insert"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[\"d\"],mode:\"replace_section\",offset:1,size:2}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"a\",\"d\"]] run say yes"
    SAYS "yes", "set_lore: replace_section"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[\"x\"],mode:\"insert\",offset:3}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"a\",\"d\"]] run say yes"
    SAYS "yes", "set_lore: behind the end changes nothing"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[{text:\"e\",color:\"red\"}],mode:\"append\"}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"a\",\"d\",{text:\"e\",color:\"red\"}]] run say yes"
    SAYS "yes", "set_lore: plain and coloured lines"
    RUN "/item modify entity @s hotbar.0 {type:\"set_lore\",lore:[\"z\"],mode:\"replace_all\"}"
    RUN "/execute if items entity @s hotbar.0 stick[lore=[\"z\"]] run say yes"
    SAYS "yes", "set_lore: replace_all"
    RUN "/item modify entity @s hotbar.0 {type:\"set_custom_data\",tag:{a:1,b:{c:2}}}"
    RUN "/item modify entity @s hotbar.0 {type:\"set_custom_data\",tag:\"{b:{d:3},a:4}\"}"
    RUN "/execute if items entity @s hotbar.0 stick[custom_data={a:4,b:{c:2,d:3}}] run say yes"
    SAYS "yes", "set_custom_data: merged"
    RUN "/item replace entity @s hotbar.0 with stick"
    RUN "/item modify entity @s hotbar.0 {type:\"set_custom_data\",tag:{}}"
    RUN "/execute if items entity @s hotbar.0 stick[!custom_data] run say yes"
    SAYS "yes", "set_custom_data: nothing is no component"
    RUN "/item modify entity @s hotbar.0 {type:\"set_components\",components:{\"minecraft:max_stack_size\":16,rarity:\"epic\"}}"
    RUN "/execute if items entity @s hotbar.0 stick[max_stack_size=16,rarity=\"epic\"] run say yes"
    SAYS "yes", "set_components"
    RUN "/item modify entity @s hotbar.0 {type:\"set_components\",components:{\"!rarity\":{},repair_cost:2}}"
    RUN "/execute if items entity @s hotbar.0 stick[max_stack_size=16,!rarity,repair_cost=2] run say yes"
    SAYS "yes", "set_components: one off, one on"
    RUN "/item replace entity @s hotbar.0 with potion[potion_contents={potion:\"swiftness\",custom_color:5}]"
    RUN "/item modify entity @s hotbar.0 {type:\"set_potion\",id:\"poison\"}"
    RUN "/execute if items entity @s hotbar.0 potion[potion_contents={potion:\"minecraft:poison\",custom_color:5}] run say yes"
    SAYS "yes", "set_potion: the colour stays"
    RUN "/item replace entity @s hotbar.0 with stick"
    RUN "/item modify entity @s hotbar.0 {type:\"toggle_tooltips\",toggles:{enchantments:false,\"minecraft:lore\":false}}"
    RUN "/execute if items entity @s hotbar.0 stick[tooltip_display={hidden_components:[\"minecraft:enchantments\",\"minecraft:lore\"]}] run say yes"
    SAYS "yes", "toggle_tooltips: hidden"
    RUN "/item modify entity @s hotbar.0 {type:\"toggle_tooltips\",toggles:{enchantments:true}}"
    RUN "/execute if items entity @s hotbar.0 stick[tooltip_display={hidden_components:[\"minecraft:lore\"]}] run say yes"
    SAYS "yes", "toggle_tooltips: shown again"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{items:\"stick\"},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 2, "filtered: the item"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{items:\"stone\"},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "filtered: another item"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{items:[\"stone\",\"stick\"],count:{min:3}},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 2, "filtered: a list and a count"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{items:\"#minecraft:planks\"},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "filtered: a tag"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{components:{\"minecraft:repair_cost\":0}},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 2, "filtered: a component"
    RUN "/item modify entity @s hotbar.0 {type:\"filtered\",item_filter:{predicates:{\"minecraft:custom_data\":{a:1}}},on_pass:{type:\"set_count\",count:2},on_fail:{type:\"set_count\",count:3}}"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "filtered: a predicate"
    RUN "/item modify entity @s hotbar.0 {type:\"set_fireworks\"}"
    ERRS "a modifier that is not here says so"
    RUN "/item modify entity @s hotbar.0 test:none"
    ERRS "there are no modifiers by name"
    RUN "/item replace entity @s hotbar.1 from entity @s hotbar.0 {type:\"set_count\",count:11}"
    ldr w0, [x19, #SK_SIZE + SK_COUNT]
    IS 11, "item replace from, through a modifier"
    ldr w0, [x19, #SK_COUNT]
    IS 3, "and the source stays"
    RUN "/item modify entity @s hotbar.8 {type:\"set_count\",count:4}"
    ldr w0, [x19, #8*SK_SIZE + SK_ITEM]
    IS 0, "an empty slot stays empty"
    ; enchanting. The dice are thrown anew each time, so what must hold for every throw is looked at
    mov w28, #40
48: RUN "/item replace entity @s hotbar.4 with diamond_sword"
    RUN "/item modify entity @s hotbar.4 {type:\"enchant_with_levels\",levels:{type:\"uniform\",min:30,max:39}}"
    RUN "/item replace entity @s hotbar.5 with book 3"
    RUN "/item modify entity @s hotbar.5 {type:\"enchant_randomly\",options:\"minecraft:sharpness\"}"
    add x0, x19, #4*SK_SIZE
    bl _item_enchanted
    cbz w0, 49f
    add x0, x19, #4*SK_SIZE                 ; not for a sword
    CSTR x1, "minecraft:efficiency"
    bl _item_ench_level
    cbnz w0, 49f
    ldr w9, [x19, #5*SK_SIZE + SK_COUNT]
    cmp w9, #1
    b.ne 49f
    subs w28, w28, #1
    b.ne 48b
49: mov w0, w28
    IS 0, "forty swords enchanted with levels, forty times three books into one"
    RUN "/execute if items entity @s hotbar.5 enchanted_book[stored_enchantments~[{enchantments:\"sharpness\",levels:{min:1,max:5}}]] run say yes"
    SAYS "yes", "enchant_randomly on a book: stored, within its levels"
    RUN "/item replace entity @s hotbar.4 with dirt"
    RUN "/item modify entity @s hotbar.4 {type:\"enchant_with_levels\",levels:30}"
    RUN "/item modify entity @s hotbar.4 {type:\"enchant_randomly\"}"
    add x0, x19, #4*SK_SIZE
    bl _item_enchanted
    IS 0, "dirt takes no enchantment"
    RUN "/item modify entity @s hotbar.4 {type:\"enchant_randomly\",options:[\"mending\"],only_compatible:false}"
    add x0, x19, #4*SK_SIZE
    CSTR x1, "minecraft:mending"
    bl _item_ench_level
    IS 1, "unless nobody asks: only_compatible false, options as a list"
    RUN "/item replace entity @s hotbar.4 with iron_pickaxe"
    RUN "/item modify entity @s hotbar.4 {type:\"enchant_randomly\",options:\"#minecraft:exclusive_set/mining\"}"
    add x0, x19, #4*SK_SIZE
    CSTR x1, "minecraft:fortune"
    bl _item_ench_level
    mov w28, w0
    add x0, x19, #4*SK_SIZE
    CSTR x1, "minecraft:silk_touch"
    bl _item_ench_level
    cmp w0, #0
    cset w9, ne
    cmp w28, #0
    cset w10, ne
    eor w0, w9, w10
    IS 1, "options as a tag: one of the two"
    RUN "/clear"
    mov w0, #1                                  ; the lead opens the dimensions (DIMS_OPEN); a test build does with DIM_OPEN=1
    CKCALL _dim_can
    cbnz w0, 6f
    RUN "/execute in the_nether run tp @s 1 70 1"
    ERRS "a closed dimension is unknown"
    b 61f
6:
    RUN "/execute in the_nether run tp @s 1 70 1"
    ADR x9, saidc                               ; dimension.s takes it over: main.s does the change between two ticks
    ldr w0, [x9]
    MOV32 w10, 0xff5555
    cmp w0, w10
    COND ne, "tp to the nether is no error"
    CKCALL _dim_wanted
    cmp x0, #0
    COND ne, "a change is asked for"
    ADR x9, _dim_to
    ldr w0, [x9, #DT_DIM]
    IS 1, "to the nether"
    ADR x9, _dim_to
    ldr d0, [x9, #DT_POS+8]
    mov w10, #70
    scvtf d1, w10
    fcmp d0, d1
    COND eq, "at that height"
    CKCALL _dim_forget
61: RUN "/execute in the_nether run tp @e[type=pig,limit=1] 1 70 1"
    ERRS "a pig cannot go there yet"
    RUN "/locate biome stony_shore"
    ERRS "no such biome around"
    RUN "/locate structure village_plains"
    ERRS "locate structure without a generator: not found"
    bl Lbeside
    RUN "/setblock ~3 ~ ~ bell"
    RUN "/locate poi meeting"
    SAYS "(3 block", "locate poi: the bell, three blocks away"
    RUN "/locate poi #bee_home"
    ERRS "locate poi: no beehive"
    RUN "/setblock ~3 ~ ~ air"
    RUN "/tellraw @s {\"text\":\"Hi \",\"extra\":[{\"text\":\"you\"},\"!\"]}"
    SAYS "Hi you!", "tellraw"
    RUN "/tellraw @s {\"translate\":\"commands.seed.success\",\"with\":[\"X\"]}"
    SAYS "X", "tellraw with a translation"
    RUN "/title @s times 5 20 5"
    RUN "/title @s title \"Hello\""
    RUN "/playsound entity.pig.ambient ambient @s"
    RUN "/stopsound @s"

    ; ---- loot
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/loot spawn 2.5 64 2.5 mine 0 63 0 diamond_pickaxe"  ; stone gives cobblestone
    ENTS 1, "loot mine"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w21, [x9, #EN_STACK]
    ITEM 23, cobblestone
    cmp w21, w23
    COND eq, "cobblestone"
    RUN "/loot spawn 2.5 64 2.5 mine 0 63 0 diamond_pickaxe"
    SAYS "blocks/stone", "loot says the table"
    ADR x0, said
    CSTR x1, "slab"
    bl _strstr
    IS 0, "and the right one"
    RUN "/kill @e[type=item]"
    RUN "/clear"
    RUN "/loot give @s loot minecraft:gameplay/hero_of_the_village/armorer_gift"
    ldr w0, [x19, #SK_COUNT]
    cmp w0, #0
    COND gt, "loot give"
    RUN "/clear"

    ; ---- rules reach their modules, off and on
.macro RULE rule, var, off, on
    RUN "/gamerule \rule false"
    ADR x9, \var
    ldr w0, [x9]
    IS \off, "\rule off"
    RUN "/gamerule \rule true"
    ADR x9, \var
    ldr w0, [x9]
    IS \on, "\rule on"
.endm
    RULE mob_griefing, _ent_g+G_GRIEF, 0, 1
    RULE mob_griefing, _passive_mob_griefing, 0, 1
    RULE mob_drops, _passive_mob_drops, 0, 1
    RULE block_drops, _ent_g+G_LUTRULE, 1, 0
    RULE spawn_mobs, _spawn_env+16, 6, 7
    RULE spawn_monsters, _spawn_env+16, 5, 7
    RULE spawn_phantoms, _spawn_env+16, 3, 7
    RULE tnt_explodes, _xpl_rules, 7, 23            ; grief, block and mob decay, tnt
    RULE mob_griefing, _xpl_rules, 22, 23
    RULE spawn_monsters, _xpl_rules, 55, 23
    RULE tnt_explosion_drop_decay, _xpl_rules, 23, 31
    RUN "/gamerule tnt_explosion_drop_decay false"
    RUN "/gamerule spawn_mobs false"
    RUN "/gamerule max_entity_cramming 5"
    ADR x9, _ent_g
    ldr w0, [x9, #G_CRAMMING]
    IS 5, "max_entity_cramming"
    RUN "/gamerule max_entity_cramming 24"
.macro GR rule, value, n, want
    RUN "/gamerule \rule \value"
    ADR x28, _bx
    ADR x0, _lvl_main
    str x0, [x28, #BX_LVL]
    mov w1, #\n
    bl _bx_rule
    IS \want, "\rule \value"
.endm
    GR random_tick_speed, 0, 7, 0
    GR random_tick_speed, 3, 7, 3
    GR lava_source_conversion, true, 2, 1
    GR lava_source_conversion, false, 2, 0
    GR fire_spread_radius_around_player, 0, 5, 0
    GR fire_spread_radius_around_player, 128, 5, 1
    GR block_drops, false, 0, 0
    RUN "/setblock 3 65 3 oak_planks"
    RUN "/setblock 3 65 3 air destroy"
    ENTS 0, "block_drops off: nothing falls"
    GR block_drops, true, 0, 1
    ; mob_drops while block_drops stays on: a cow always leaves beef
    RUN "/gamerule mob_drops false"
    RUN "/summon cow 2.5 64 2.5"
    RUN "/kill @e[type=cow]"
    TICKS 25
    ENTS 0, "mob_drops off: nothing is left of a cow"
    RUN "/gamerule mob_drops true"
    RUN "/summon cow 2.5 64 2.5"
    RUN "/kill @e[type=cow]"
    TICKS 1
    CSTR x0, "minecraft:item"
    bl Lhowmany
    cmp w0, #0
    COND ne, "mob_drops on: beef"
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/gamerule fall_damage false"
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:fall"
    bl _reg_find
    mov w1, w0
    ADR x0, _sv_vit
    fmov s0, #2.0
    mov x2, #0
    bl _vit_hurt
    IS 0, "fall_damage off"
    RUN "/gamerule fall_damage true"

    CSTR x0, "a red line"                          ; only that it comes back: what the chat keeps is its own
    MOV32 x1, 0xff5555
    CKCALL _gc_chat
    CSTR x0, "<Player> hi"
    MOV32 x1, 0xffffff
    CKCALL _gc_chat

    ; ---- operators
    RUN "/tp @s ~ ~ ~ 0 0"
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    RUN "/setblock 3 65 3 oak_planks"
    ERRS "no cheats: refused"
    BLOCK 3, 65, 3, "air", "no cheats: nothing happens"
    CSTR x0, "/gam"
    CKCALL _gc_suggest
    IS 0, "no cheats: not suggested"
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    RUN "/nonsense"
    ERRS "an unknown command"
    SAYS "nonsense", "with the line it is in"
    CSTR x0, "/gamem"
    CKCALL _gc_suggest
    IS 1, "suggest gamemode"
    mov w0, #0
    CKCALL _gc_suggestion
    CSTR x1, "gamemode"
    bl _strcmp
    IS 0, "it is gamemode"
    CKCALL _gc_suggest_start
    IS 1, "from behind the slash"
    CSTR x0, "/give @s minecraft:diamond_sw"
    CKCALL _gc_suggest
    IS 1, "suggest an item"
    CKCALL _gc_suggest_start
    IS 9, "from the start of its name"
    CSTR x0, "/time set n"
    CKCALL _gc_suggest
    cmp w0, #2
    COND ge, "night and noon"
    CSTR x0, "hello"
    CKCALL _gc_suggest
    IS 0, "chat has no suggestions"

    GR water_source_conversion, false, 1, 0
    GR water_source_conversion, true, 1, 1
    GR tnt_explodes, false, 3, 0
    GR tnt_explodes, true, 3, 1
    GR max_snow_accumulation_height, 5, 4, 5
    GR spread_vines, false, 6, 0
    GR spread_vines, true, 6, 1

    ; ---- particles: the options as a packet has them, big endian, worked out by hand; bad ones with what
    ; horizon-command/src/particle_option_tests.rs expects of them
    POPT "dust{color:0,scale:0.01}", 8, 0x00, 0x00, 0x00, 0x00, 0x3c, 0x23, 0xd7, 0x0a
    POPT "dust{color:0,scale:4.0}", 8, 0x00, 0x00, 0x00, 0x00, 0x40, 0x80, 0x00, 0x00
    POPT "dust{color:[1.0,0.0,0.0],scale:2.0}", 8, 0xff, 0xff, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00
    POPT "dust{color:[1,0.5,0],scale:1}", 8, 0xff, 0xff, 0x7f, 0x00, 0x3f, 0x80, 0x00, 0x00
    POPT "dust{color:1.5,scale:1}", 8, 0x00, 0x00, 0x00, 0x01, 0x3f, 0x80, 0x00, 0x00
    POPT "dust_color_transition{from_color:0,to_color:[1,1,1],scale:1}", 12, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x3f, 0x80, 0x00, 0x00
    POPT "current_down{radius:0.75f}", 4, 0x3f, 0x40, 0x00, 0x00
    POPT "bubble_column_up", 4, 0x00, 0x00, 0x00, 0x00
    POPT "bubble_column_up{pop_chance:0.75f}", 4, 0x3f, 0x40, 0x00, 0x00
    POPT "entity_effect{color:[1.0,0.0,0.0,1.0]}", 4, 0xff, 0xff, 0x00, 0x00
    POPT "entity_effect{color:[0.0,0.0,1.0,0.5]}", 4, 0x7f, 0x00, 0x00, 0xff
    POPT "effect", 8, 0xff, 0xff, 0xff, 0xff, 0x3f, 0x80, 0x00, 0x00
    POPT "instant_effect{color:255,power:0.5}", 8, 0x00, 0x00, 0x00, 0xff, 0x3f, 0x00, 0x00, 0x00
    POPT "dragon_breath", 4, 0x3f, 0x80, 0x00, 0x00
    POPT "sculk_charge{roll:1.5}", 4, 0x3f, 0xc0, 0x00, 0x00
    POPT "shriek{delay:300}", 2, 0xac, 0x02
    POPT "geyser{water_blocks:3}", 4, 0x00, 0x00, 0x00, 0x03
    POPT "geyser_base{water_blocks:2,burst_impulse_base:0.5f}", 8, 0x00, 0x00, 0x00, 0x02, 0x3f, 0x00, 0x00, 0x00
    POPT "trail{target:[0.5,1.0,-2.0],color:16777215,duration:5}", 29, 0x3f, 0xe0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3f, 0xf0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xc0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0x05
    POPT "trail{target:[L;1L,2L,3L],color:0,duration:5}", 29, 0x3f, 0xf0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x40, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05
    POPT "vibration{destination:{type:\"minecraft:block\",pos:[1,2,-3]},arrival_in_ticks:5}", 10, 0x00, 0x00, 0x00, 0x00, 0x7f, 0xff, 0xff, 0xd0, 0x02, 0x05
    POPT "flame", 0
    RUN "/particle minecraft:current_down 3 70 3 0 0 0 0 1"
    SAYS "No key radius in MapLike[{}]", "particle: current_down"
    ERRS "in red"
    RUN "/particle minecraft:current_down{radius:-0.25f} 3 70 3 0 0 0 0 1"
    SAYS "Value must be non-negative: -0.25", "particle: current_down{radius:-0.25f}"
    ERRS "in red"
    RUN "/particle minecraft:bubble_column_up{pop_chance:1.5f} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [0.0;1.0]: 1.5", "particle: bubble_column_up{pop_chance:1.5f}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:0,scale:10} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [0.01;4.0]: 10.0", "particle: dust{color:0,scale:10}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:0,scale:0.009} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [0.01;4.0]: 0.009", "particle: dust{color:0,scale:0.009}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:0,scale:\"x\"} 3 70 3 0 0 0 0 1"
    SAYS "Not a number", "particle: dust{color:0,scale:x}"
    ERRS "in red"
    RUN "/particle minecraft:dust_color_transition{from_color:0,to_color:0,scale:10} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [0.01;4.0]: 10.0", "particle: dust_color_transition{from_color:0,to_color:0,scale:10}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:\"red\",scale:1} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Not a number; Second: Not a list: \"red\"", "particle: dust{color:red,scale:1}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:[1,2,3,4],scale:1} 3 70 3 0 0 0 0 1"
    SAYS "Input is not a list of 3 elements", "particle: dust{color:[1,2,3,4],scale:1}"
    ERRS "in red"
    RUN "/particle minecraft:dust{color:[1,\"a\",2],scale:1} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Not a number; Second: Not a number; Input is not a list of 3 elements", "particle: dust{color:[1,a,2],scale:1}"
    ERRS "in red"
    RUN "/particle minecraft:item{item:\"minecraft:not_an_item\"} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Not a map: \"minecraft:not_an_item\"; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:item]: minecraft:not_an_item", "particle: item{item:minecraft:not_an_item}"
    ERRS "in red"
    RUN "/particle minecraft:item{item:{}} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: No key id in MapLike[{}]; Second: Not a string", "particle: item{item:{}}"
    ERRS "in red"
    RUN "/particle minecraft:item{item:{id:\"minecraft:not_an_item\"}} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Unknown registry key in ResourceKey[minecraft:root / minecraft:item]: minecraft:not_an_item; Second: Not a string", "particle: item{item:{id:minecraft:not_an_item}}"
    ERRS "in red"
    RUN "/particle minecraft:item{item:{id:\"minecraft:stone\",count:0}} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [1;99]: 0", "particle: item{item:{id:minecraft:stone,count:0}}"
    ERRS "in red"
    RUN "/particle minecraft:item{item:{id:\"minecraft:stone\",count:\"x\"}} 3 70 3 0 0 0 0 1"
    SAYS "Not a number", "particle: item{item:{id:minecraft:stone,count:x}}"
    ERRS "in red"
    RUN "/particle minecraft:trail{target:[0.0,0.0,0.0],color:0,duration:0} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [1;2147483647]: 0", "particle: trail{target:[0.0,0.0,0.0],color:0,duration:0}"
    ERRS "in red"
    RUN "/particle minecraft:trail{target:[1,2],color:0,duration:5} 3 70 3 0 0 0 0 1"
    SAYS "Input is not a list of 3 elements", "particle: trail{target:[1,2],color:0,duration:5}"
    ERRS "in red"
    RUN "/particle minecraft:trail{target:[0.0,0.0,0.0],color:\"red\",duration:5} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Not a number; Second: Not a list: \"red\"", "particle: trail{target:[0.0,0.0,0.0],color:red,duration:5}"
    ERRS "in red"
    RUN "/particle minecraft:vibration{destination:{type:\"entity\",source_entity:[I;1,2,3,4],y_offset:0.0},arrival_in_ticks:20} 3 70 3 0 0 0 0 1"
    SAYS "Entity position sources are not allowed", "particle: vibration{destination:{type:entity,source_entity:[I;1,2,3,4]"
    ERRS "in red"
    RUN "/particle minecraft:vibration{destination:{type:\"foo\"},arrival_in_ticks:20} 3 70 3 0 0 0 0 1"
    SAYS "Unknown registry key in ResourceKey[minecraft:root / minecraft:position_source_type]: minecraft:foo", "particle: vibration{destination:{type:foo},arrival_in_ticks:20}"
    ERRS "in red"
    RUN "/particle minecraft:block{block_state:\"minecraft:notablock\"} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Failed to parse either. First: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: minecraft:notablock; Second: Not a map: \"minecraft:notablock\"; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: minecraft:notablock", "particle: block{block_state:minecraft:notablock}"
    ERRS "in red"
    RUN "/particle minecraft:block{block_state:{id:\"minecraft:notablock\"}} 3 70 3 0 0 0 0 1"
    SAYS "Failed to parse either. First: Failed to parse either. First: Not a string; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: minecraft:notablock; Second: Not a string", "particle: block{block_state:{id:minecraft:notablock}}"
    ERRS "in red"
    RUN "/particle minecraft:geyser{water_blocks:0} 3 70 3 0 0 0 0 1"
    SAYS "Value must be within range [1;2147483647]: 0", "particle: geyser{water_blocks:0}"
    ERRS "in red"
    RUN "/particle block{block_state:\"minecraft:stone\"} 3 70 3 0 0 0 0 1"
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, _gc_popt
    ldrb w10, [x9, #128]                     ; a varint of one byte: stone is a low state
    cmp w0, w10
    COND eq, "particle block: the state"
    RUN "/particle item{item:{id:\"stone\",count:5}} 3 70 3 0 0 0 0 1"
    ITEM 0, stone
    ADR x9, _gc_popt
    ldrb w10, [x9, #128]
    cmp w0, w10
    COND eq, "particle item: the item"
    RUN "/particle flame 3.5 70 -2 0.25 0.5 1 0.125 7 force"
    ADR x9, _gc_popt
    ldr w0, [x9, #24]
    IS 1, "particle: force"
    ADR x9, _gc_popt
    ldr d0, [x9, #40]
    fmov d1, #3.5
    fcmp d0, d1
    COND eq, "particle: x"
    ADR x9, _gc_popt
    ldr s0, [x9, #64]
    FEQ s0, 0x3e800000, "particle: spread x"
    ADR x9, _gc_popt
    ldr s0, [x9, #80]
    FEQ s0, 0x3f800000, "particle: spread z"
    ADR x9, _gc_popt
    ldr s0, [x9, #104]
    FEQ s0, 0x3e000000, "particle: speed"
    ADR x9, _gc_popt
    ldr w0, [x9, #112]
    IS 7, "particle: count"

    ; ---- writing attributes. AttributeInstance.calculateValue by hand: ((base + add_value) * (1 + add_multiplied_base)) *
    ; (1 + add_multiplied_total)
    RUN "/attribute @s minecraft:max_health get"
    SAYS "20.0", "attribute get"
    RUN "/attribute @s minecraft:max_health base set 30"
    SAYS "30.0", "base set"
    RUN "/attribute @s minecraft:max_health base get"
    SAYS "30.0", "base get"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "30.0", "base set: the value"
    RUN "/attribute @s minecraft:max_health modifier add test:a 10 add_value"
    SAYS "test:a", "modifier add"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "40.0", "add_value: 30 + 10"
    RUN "/attribute @s minecraft:max_health modifier add test:b 0.5 add_multiplied_base"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "60.0", "add_multiplied_base: 40 * 1.5"
    RUN "/attribute @s minecraft:max_health modifier add test:c 0.5 add_multiplied_total"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "90.0", "add_multiplied_total: 60 * 1.5"
    RUN "/attribute @s minecraft:max_health modifier value get test:b"
    SAYS "0.5", "modifier value get"
    RUN "/attribute @s minecraft:max_health modifier add test:b 1 add_value"
    SAYS "test:b", "a second one with that id"
    ERRS "in red"
    RUN "/attribute @s minecraft:max_health modifier value get test:b"
    SAYS "0.5", "leaves the first"
    RUN "/attribute @s minecraft:max_health modifier remove test:b"
    SAYS "test:b", "modifier remove"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "60.0", "without it: 40 * 1.5"
    RUN "/attribute @s minecraft:max_health modifier remove test:b"
    SAYS "test:b", "there is none any more"
    ERRS "in red"
    RUN "/attribute @s minecraft:max_health base reset"
    SAYS "20.0", "base reset"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "45.0", "reset: 30 * 1.5"
    RUN "/attribute @s minecraft:max_health modifier remove test:a"
    RUN "/attribute @s minecraft:max_health modifier remove test:c"
    RUN "/attribute @s minecraft:max_health get"
    SAYS "20.0", "all gone: 20 again"
    RUN "/attribute @s minecraft:max_health base set 4"
    VT s0, VT_HEALTH
    FEQ s0, 0x40800000, "a lower maximum takes the health down"
    RUN "/attribute @s minecraft:max_health base reset"
    ADR x9, _sv_vit
    mov w10, #0x41a00000
    str w10, [x9, #VT_HEALTH]
    RUN "/attribute @s armor base set 50"
    RUN "/attribute @s armor get"
    SAYS "30.0", "armor: at most 30"
    RUN "/attribute @s armor base get"
    SAYS "50.0", "but the base is as set"
    RUN "/attribute @s armor base reset"
    RUN "/attribute @s movement_speed base set 0.2"
    ADR x0, _sv_vit
    mov w1, #0
    CKCALL _vit_attr
    fcvt s0, d0
    FEQ s0, 0x40000000, "twice the speed"          ; 0.2 / 0.1f, rounded to f32
    RUN "/attribute @s movement_speed base reset"
    RUN "/attribute @s block_break_speed base set 3"
    ADR x0, _sv_vit
    mov w1, #7
    CKCALL _vit_attr
    fcvt s0, d0
    FEQ s0, 0x40400000, "mining three times as fast"
    RUN "/attribute @s block_break_speed base reset"
    RUN "/attribute @s follow_range get"
    SAYS "attribute", "a player follows nobody"
    ERRS "in red"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/summon zombie 3 65 3 {IsBaby:0b}"
    RUN "/attribute @e[type=zombie,limit=1] max_health base set 50"
    RUN "/attribute @e[type=zombie,limit=1] max_health modifier add test:a 10 add_value"
    RUN "/attribute @e[type=zombie,limit=1] max_health modifier add test:t 1 add_multiplied_total"
    RUN "/attribute @e[type=zombie,limit=1] max_health get"
    SAYS "120.0", "a mob: (50 + 10) * 2"
    RUN "/attribute @e[type=zombie,limit=1] max_health modifier remove test:t"
    RUN "/attribute @e[type=zombie,limit=1] max_health get"
    SAYS "60.0", "a mob: 60"
    RUN "/attribute @e[type=zombie,limit=1] max_health base get"
    SAYS "50.0", "its base"
    RUN "/attribute @e[type=zombie,limit=1] max_health base reset"
    SAYS "20.0", "its own base again"
    RUN "/attribute @e[type=zombie,limit=1] attack_damage base set 9"
    RUN "/attribute @e[type=zombie,limit=1] attack_damage get"
    SAYS "9.0", "its attack"
    RUN "/attribute @e[type=zombie,limit=1] follow_range base get"
    SAYS "35.0", "a zombie looks 35 blocks far"
    RUN "/attribute @e[type=zombie,limit=1] movement_speed base set 0.5"
    TICKS 3
    RUN "/attribute @e[type=zombie,limit=1] movement_speed get"
    SAYS "0.5", "its speed, also ticks later"
    RUN "/attribute @e[type=zombie,limit=1] movement_speed base get"
    SAYS "0.5", "and its base"
    RUN "/attribute @e[type=zombie,limit=1] attack_speed get"
    SAYS "attribute", "a mob has no attack speed"
    ERRS "in red"
    RUN "/kill @e[type=zombie]"
    TICKS 25
    RUN "/kill @e[type=item]"
    RUN "/kill @e[type=experience_orb]"
    RUN "/summon cow 3 65 3"
    RUN "/attribute @e[type=cow,limit=1] attack_damage get"
    SAYS "attribute", "a cow does not attack"
    ERRS "in red"
    RUN "/attribute @e[type=cow,limit=1] max_health get"
    SAYS "10.0", "but it has health"
    RUN "/kill @e[type=cow]"
    TICKS 25
    RUN "/kill @e[type=item]"
    RUN "/kill @e[type=experience_orb]"
    bl Lseats
    bl Lbg
    bl Lnbtids
    bl Lborder
.ifdef GUESTS
    bl Lguests
.endif
    RUN "/attribute @s minecraft:max_health base set 22"
    RUN "/attribute @s minecraft:max_health modifier add test:d 3 add_value"

    ; ---- item tests: horizon-client/src/game/administration/commands/item_predicate.rs, its test
    ; sub_predicates_on_plain_and_patched_stacks_match_vanilla_26_3 and bare_tilde_..., as far as the game knows the parts
    RUN "/clear"
    RUN "/give @s stone"
    RUN "/execute if items entity @s hotbar.0 *[custom_data~{}]"
    SAYS "passed", "items [custom_data~{}] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_data~\"{}\"]"
    SAYS "passed", "items [custom_data~{}] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_data~{a:1b}]"
    SAYS "failed", "items [custom_data~{a:1b}] does not"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[]]"
    SAYS "passed", "items [enchantments~[]] holds"
    RUN "/execute if items entity @s hotbar.0 *[stored_enchantments~[]]"
    SAYS "failed", "items [stored_enchantments~[]] does not"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{}]]"
    SAYS "failed", "items [enchantments~[{}]] does not"
    RUN "/execute if items entity @s hotbar.0 *[damage~{damage:0}]"
    SAYS "failed", "items [damage~{damage:0}] does not"
    RUN "/execute if items entity @s hotbar.0 *[count=1]"
    SAYS "passed", "items [count=1] holds"
    RUN "/execute if items entity @s hotbar.0 *[count=2]"
    SAYS "failed", "items [count=2] does not"
    RUN "/execute if items entity @s hotbar.0 *[count~{min:1,max:3}]"
    SAYS "passed", "items [count~{min:1,max:3}] holds"
    RUN "/execute if items entity @s hotbar.0 *[count]"
    SAYS "passed", "items [count] holds"
    RUN "/execute if items entity @s hotbar.0 *[max_stack_size=64]"
    SAYS "passed", "items [max_stack_size=64] holds"
    RUN "/execute if items entity @s hotbar.0 *[max_stack_size]"
    SAYS "passed", "items [max_stack_size] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage]"
    SAYS "failed", "items [damage] does not"
    RUN "/execute if items entity @s hotbar.0 *[!damage]"
    SAYS "passed", "items [!damage] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage|count=1]"
    SAYS "passed", "items [damage|count=1] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage|count=2]"
    SAYS "failed", "items [damage|count=2] does not"
    RUN "/execute if items entity @s hotbar.0 *[count=1,damage]"
    SAYS "failed", "items [count=1,damage] does not"
    RUN "/execute if items entity @s hotbar.0 *[rarity=\"common\"]"
    SAYS "passed", "items [rarity=common] holds"
    RUN "/execute if items entity @s hotbar.0 *[repair_cost=0]"
    SAYS "passed", "items [repair_cost=0] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_name]"
    SAYS "failed", "items [custom_name] does not"
    RUN "/execute if items entity @s hotbar.0 *[food]"
    SAYS "failed", "items [food] does not"
    RUN "/execute if items entity @s hotbar.0 *[food|tool|!equippable]"
    SAYS "passed", "items [food|tool|!equippable] holds"
    RUN "/clear"
    RUN "/give @s stone[custom_data={a:1b,b:2}] 5"
    RUN "/execute if items entity @s hotbar.0 *[custom_data~{a:1b}]"
    SAYS "passed", "items [custom_data~{a:1b}] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_data~{a:1}]"
    SAYS "failed", "items [custom_data~{a:1}] does not"
    RUN "/execute if items entity @s hotbar.0 *[custom_data={b:2,a:1b}]"
    SAYS "passed", "items [custom_data={b:2,a:1b}] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_data={a:1b}]"
    SAYS "failed", "items [custom_data={a:1b}] does not"
    RUN "/execute if items entity @s hotbar.0 *[custom_data={b:2,a:1}]"
    SAYS "failed", "items [custom_data={b:2,a:1}] does not"
    RUN "/execute if items entity @s hotbar.0 *[count=5]"
    SAYS "passed", "items [count=5] holds"
    RUN "/execute if items entity @s hotbar.0 *[count~5]"
    SAYS "passed", "items [count~5] holds"
    RUN "/execute if items entity @s hotbar.0 *[count~{max:4}]"
    SAYS "failed", "items [count~{max:4}] does not"
    RUN "/execute if items entity @s hotbar.0 *[custom_data]"
    SAYS "passed", "items [custom_data] holds"
    RUN "/clear"
    RUN "/give @s diamond_sword[enchantments={sharpness:3}]"
    LEVEL "minecraft:sharpness", 3, "/give: an enchantment without minecraft: works"
    RUN "/clear"
    ; levels: Horizon's tests enchantment_ids_without_a_namespace_are_minecraft_ones and invalid_enchantment_levels_leave_the_...
    RUN "/give @s wooden_sword[enchantments={knockback:2,\"minecraft:sharpness\":1}]"
    LEVEL "minecraft:knockback", 2, "/give: knockback 2 beside"
    LEVEL "minecraft:sharpness", 1, "minecraft:sharpness 1"
    RUN "/clear @s wooden_sword[enchantments={\"minecraft:knockback\":2,sharpness:1}]"
    ldr w0, [x19, #SK_COUNT]
    IS 0, "/clear finds it, whichever way the names stand"
    RUN "/give @s wooden_sword[enchantments={looting:256,sharpness:3}]"
    LEVEL "minecraft:looting", 0, "/give: no level 256"
    LEVEL "minecraft:sharpness", 3, "but sharpness 3 beside it"
    RUN "/item modify entity @s hotbar.0 {type:\"set_components\",components:{enchantments:{smite:4}}}"
    LEVEL "minecraft:smite", 4, "set_components: without minecraft: as well"
    RUN "/clear"
    RUN "/item replace entity @s hotbar.0 with diamond_sword[enchantments={unbreaking:3}]"
    LEVEL "minecraft:unbreaking", 3, "/item replace: the same"
    RUN "/clear"
    RUN "/give @s diamond_sword[enchantments={sharpness:3}]"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{enchantments:\"minecraft:sharpness\",levels:{min:2}}]]"
    SAYS "passed", "items [enchantments~[{enchantments:minecraft:sharpness,levels:{min:2}}]] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{enchantments:\"minecraft:sharpness\",levels:{min:4}}]]"
    SAYS "failed", "items [enchantments~[{enchantments:minecraft:sharpness,levels:{min:4}}]] does not"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{}]]"
    SAYS "passed", "items [enchantments~[{}]] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{levels:3}]]"
    SAYS "passed", "items [enchantments~[{levels:3}]] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{enchantments:[\"smite\",\"sharpness\"]}]]"
    SAYS "passed", "items [enchantments~[{enchantments:[smite,sharpness]}]] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{enchantments:\"#minecraft:curse\"}]]"
    SAYS "failed", "items [enchantments~[{enchantments:#minecraft:curse}]] does not"
    RUN "/execute if items entity @s hotbar.0 *[enchantments~[{enchantments:\"#exclusive_set/damage\"}]]"
    SAYS "passed", "items [enchantments~[{enchantments:#exclusive_set/damage}]] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments={sharpness:3}]"
    SAYS "passed", "items [enchantments={sharpness:3}] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments={\"minecraft:sharpness\":3}]"
    SAYS "passed", "items [enchantments={minecraft:sharpness:3}] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantments={sharpness:2}]"
    SAYS "failed", "items [enchantments={sharpness:2}] does not"
    RUN "/execute if items entity @s hotbar.0 *[damage~{damage:0}]"
    SAYS "passed", "items [damage~{damage:0}] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage~{durability:1561}]"
    SAYS "passed", "items [damage~{durability:1561}] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage~{durability:{min:1000}}]"
    SAYS "passed", "items [damage~{durability:{min:1000}}] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage=0]"
    SAYS "passed", "items [damage=0] holds"
    RUN "/execute if items entity @s hotbar.0 *[max_damage=1561]"
    SAYS "passed", "items [max_damage=1561] holds"
    RUN "/execute if items entity @s hotbar.0 *[tool]"
    SAYS "passed", "items [tool] holds"
    RUN "/execute if items entity @s hotbar.0 *[enchantable]"
    SAYS "passed", "items [enchantable] holds"
    RUN "/execute if items entity @s hotbar.0 *[weapon]"
    SAYS "minecraft:weapon", "items [weapon]: says so"
    ERRS "in red"
    RUN "/execute if items entity @s hotbar.0 *[container~{items:{}}]"
    SAYS "minecraft:container", "items [container~{items:{}}]: says so"
    ERRS "in red"
    RUN "/clear"
    RUN "/give @s diamond_sword[damage=100,max_damage=250]"
    RUN "/execute if items entity @s hotbar.0 *[damage~{damage:100,durability:150}]"
    SAYS "passed", "items [damage~{damage:100,durability:150}] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage=100]"
    SAYS "passed", "items [damage=100] holds"
    RUN "/execute if items entity @s hotbar.0 *[damage={}]"
    SAYS "failed", "items [damage={}] does not"
    RUN "/clear"
    RUN "/give @s diamond_sword[!damage]"
    RUN "/execute if items entity @s hotbar.0 *[damage~{}]"
    SAYS "failed", "items [damage~{}] does not"
    RUN "/execute if items entity @s hotbar.0 *[damage]"
    SAYS "failed", "items [damage] does not"
    RUN "/clear"
    RUN "/give @s stone[custom_name=\"Bob\"]"
    RUN "/execute if items entity @s hotbar.0 *[custom_name=\"Bob\"]"
    SAYS "passed", "items [custom_name=Bob] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_name={text:\"Bob\"}]"
    SAYS "passed", "items [custom_name={text:Bob}] holds"
    RUN "/execute if items entity @s hotbar.0 *[custom_name=\"Bo\"]"
    SAYS "failed", "items [custom_name=Bo] does not"
    RUN "/execute if items entity @s hotbar.0 *[custom_name]"
    SAYS "passed", "items [custom_name] holds"
    RUN "/clear"
    RUN "/give @s stone[custom_data={a:1}] 7"
    RUN "/give @s stone 9"
    RUN "/clear @s stone[custom_data~{a:1}] 0"
    SAYS "7", "clear counts only what the test takes"
    RUN "/clear @s stone[custom_data~{a:1}] 2"
    ldr w0, [x19, #SK_COUNT]
    IS 5, "clear with a test: five are left"
    RUN "/clear @s stone[!custom_data]"
    SAYS "9", "and the plain ones go"
    RUN "/clear"

    ; ---- the end: the player dies, first with keep_inventory
    RUN "/clear"
    RUN "/give @s stone 5"
    RUN "/gamerule keep_inventory true"
    RUN "/kill"
    CKCALL _sv_tick
    ldr w0, [x19, #SK_COUNT]
    IS 5, "keep_inventory: all is still there"
    ADR x0, _lvl_main
    CKCALL _gc_tick
    bl _sv_respawn
    RUN "/gamerule keep_inventory false"
    CKCALL _sv_tick
    VT s0, VT_HEALTH
    FEQ s0, 0x41a00000, "a new life"
    ADR x0, _lvl_main
    CKCALL _gc_tick

    ; ---- a new body keeps the bases and loses the modifiers (motion.rs carried_attributes(false))
    RUN "/attribute @s minecraft:max_health base get"
    SAYS "22.0", "death: the base stays"
    RUN "/attribute @s minecraft:max_health modifier value get test:d"
    ERRS "death: the modifier does not"
    RUN "/attribute @s minecraft:max_health base reset"
    RUN "/kill"
    VT s0, VT_HEALTH
    fcmp s0, #0.0
    COND eq, "kill: no health"
    CKCALL _sv_tick
    IS 1, "kill: the game sees the death"
    ldr w0, [x19, #SK_COUNT]
    IS 0, "kill: the inventory has fallen"
    CKCALL _gc_leave
    RUN "/time set 1"
    ADR x9, saidn
    ldr x0, [x9]
    IS 0, "a closed world hears nothing"
    ADR x9, _lvl_main
    ldr x21, [x9, #LVL_DAYTIME]
    ADR x0, _lvl_main
    CKCALL _gc_tick
    ADR x9, _lvl_main
    ldr x0, [x9, #LVL_DAYTIME]
    sub x0, x0, x21
    IS 0, "and its clock stands"


    ; ---- the player's compound: its attributes and tags come in, what is not known stays, and all goes out again
    ADR x0, nw
    CKCALL _nbtw_init
    CSTR x0, "{attributes:[{id:\"minecraft:gravity\",base:0.04d},{id:\"minecraft:max_health\",base:30.0d,modifiers:[{id:\"t:a\",amount:2.0d,operation:\"add_value\"},{id:\"t:b\",amount:1.0d,operation:\"add_multiplied_total\"}]},{id:\"minecraft:luck\",base:5000.0d},{id:\"minecraft:movement_speed\",base:0.7d}],Tags:[\"x\",\"y\"]}"
    ADR x1, nw
    CKCALL _snbt_compound
    CKCALL Lnwroot_t
    ADR x9, _save_hooks
    ldr x9, [x9, #8*6]
    ADR x0, nvr
    ADR x1, pl
    blr x9
    fmov d0, #20.0
    mov w0, #3
    CKCALL _gc_attr
    fcvt s0, d0
    FEQ s0, 0x42800000, "loaded: (30 + 2) * 2"
    movi d0, #0
    mov w0, #6
    CKCALL _gc_attr
    fcvt s0, d0
    FEQ s0, 0x44800000, "loaded: the luck is at most 1024"
    fmov d0, #1.0
    mov w0, #0
    CKCALL _gc_attr
    fcvt s0, d0
    FEQ s0, 0x3f800000, "loaded: the speed's base is not the saved one"
    ADR x0, nw
    CKCALL _nbtw_free
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    CKCALL _nbtw_begin
    ADR x9, _save_hooks
    ldr x9, [x9, #8*5]
    ADR x0, nw
    ADR x1, ldz
    ADR x10, pl
    str x10, [x1]
    blr x9
    ADR x0, nw
    CKCALL _nbtw_end
    CKCALL Lnwroot_t
    ADR x0, nvv
    ADR x1, nvr
    CSTR x2, "Tags"
    CKCALL _nbtr_get
    ADR x9, nvv
    ldr w0, [x9, #20]
    IS 2, "saved: two tags"
    ADR x0, nvv
    ADR x1, nvr
    CSTR x2, "attributes"
    CKCALL _nbtr_get
    ADR x9, nvv
    ldr w0, [x9, #20]
    IS 4, "saved: four attributes"
    ADR x0, nvi
    ADR x1, nvv
    CKCALL _nbtr_iter
    mov w20, #0                                  ; bits of what was found
    mov w21, #4
1:  ADR x0, nvi
    ADR x1, nve
    CKCALL _nbtr_next
    cbz w0, 2f
.macro ATT1 id, base, bit
    ADR x0, nvx
    ADR x1, nve
    CSTR x2, "id"
    bl _nbtr_get
    ADR x0, nvx
    CSTR x1, "minecraft:\id"
    bl _nbtr_is
    cbz w0, 91f
    ADR x0, nvx
    ADR x1, nve
    CSTR x2, "base"
    bl _nbtr_get
    ADR x0, nvx
    bl _nbtr_num
    MOV64 x9, \base
    fmov x10, d0
    cmp x9, x10
    mov w9, #\bit
    csel w9, w9, wzr, eq
    orr w20, w20, w9
91:
.endm
    ATT1 gravity, 0x3fa47ae147ae147b, 1
    ATT1 max_health, 0x403e000000000000, 2
    ATT1 luck, 0x4090000000000000, 4
    ATT1 movement_speed, 0x3fe6666666666666, 8
    subs w21, w21, #1
    b.ne 1b
2:  mov w0, w20
    IS 15, "saved: each with its base, the unknown one too"
    CKCALL _gc_leave
    fmov d0, #20.0
    mov w0, #3
    CKCALL _gc_attr
    fcvt s0, d0
    FEQ s0, 0x41a00000, "a closed world: nothing of it stays"

    ; ---- what the clocks have in their file: the module's own part, without the file
.macro CLOCKNBT text, which                     ; a clock's compound comes in
    ADR x0, nw
    CKCALL _nbtw_init
    CSTR x0, "\text"
    ADR x1, nw
    CKCALL _snbt_compound
    CKCALL Lnwroot_t
    mov w0, #\which
    ADR x1, nvr
    CKCALL _gc_clock_read
    ADR x0, nw
    CKCALL _nbtw_free
.endm
.macro CLOCKOUT which                           ; and goes out, its root is in nvr
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    CKCALL _nbtw_begin
    mov w0, #\which
    ADR x1, nw
    CKCALL _gc_clock_write
    IS 1, "this module knows the clock"
    ADR x0, nw
    CKCALL _nbtw_end
    CKCALL Lnwroot_t
.endm
.macro NTYPE key, t, name                       ; the type of an entry of nvr, 0 for none
    ADR x0, nvv
    ADR x1, nvr
    CSTR x2, "\key"
    CKCALL _nbtr_get
    IS \t, "\name"
.endm
    CLOCKNBT "{total_ticks:77L,rate:3.0f,partial_tick:0.25f,paused:1b}", 1
    CLOCKOUT 1
    NTYPE rate, 5, "a rate is a float"
    NTYPE partial_tick, 5, "a part of a tick is a float"
    NTYPE paused, 1, "a pause is a byte"
    NTYPE total_ticks, 4, "the End's ticks are a long"
    ADR x0, nvv
    CKCALL _nbtr_int
    IS 77, "and the ones that came in"
    ADR x0, nw
    CKCALL _nbtw_free
    CLOCKNBT "{total_ticks:5L,rate:3.0d,partial_tick:1,paused:1}", 1
    CLOCKOUT 1
    NTYPE rate, 0, "a rate that is a double is none"
    NTYPE partial_tick, 0, "nor is an int a part of a tick"
    NTYPE paused, 0, "nor an int a pause"
    ADR x0, nw
    CKCALL _nbtw_free
    CLOCKNBT "{rate:2.0f}", 0
    CLOCKOUT 0
    NTYPE total_ticks, 0, "the overworld's ticks are not written here"
    NTYPE rate, 5, "its rate is"
    ADR x0, nw
    CKCALL _nbtw_free

    ; ---- the same through the files: end_clock_tests.rs does it for the End's clock
.set DAY, 6000
.macro OPENW                                    ; the folder is opened as a world, as main.s does it
    CSTR x0, "build/t_gamecmd/kw"
    CKCALL _save_init
    IS 0, "the folder opens"
.endm
.macro ENTERW                                   ; the state of the save goes to the level and the modules
    mov x0, #0
    mov x1, #0
    CKCALL _ws_load
    ADR x0, _lvl_main
    CKCALL _ws_to_level
    ADR x0, pl
    ADR x1, _lvl_main
    CKCALL _gc_enter
.endm
.macro SAVEW
    ADR x0, _lvl_main
    CKCALL _ws_from_level
    mov x0, #0
    mov x1, #0
    CKCALL _ws_save
    IS 0, "the clocks are written"
    ADR x0, ldz
    mov x9, #1234
    str x9, [x0, #LD_TIME]
    add x0, x0, #LD_PLAYER
    ADR x1, pl
    mov x2, #PL_SIZE
    bl _memcpy
    ADR x0, ldz
    CKCALL _save_level
    IS 0, "level.dat is written"
.endm
.macro PYCHECK what, name
    CSTR x0, "python3 test/gamecmd_check.py build/t_gamecmd/kw \what"
    bl _system
    IS 0, "\name"
.endm
    CKCALL _gc_leave
    CSTR x0, "rm -rf build/t_gamecmd/kw; mkdir -p build/t_gamecmd/kw"
    bl _system
    OPENW
    ADR x0, pl
    CSTR x1, "Kept"
    mov w2, #GM_SURVIVAL
    mov w3, #2
    mov w4, #0
    mov w5, #1
    CKCALL _save_new
    ADR x9, _lvl_main
    mov x10, #1234
    str x10, [x9, #LVL_TIME]
    ENTERW
    RUN "/time of minecraft:the_end query time"
    SAYS "1234", "a clock that was never saved begins at the world's age"
    RUN "/time of minecraft:the_end set 400"
    RUN "/time of minecraft:the_end pause"
    RUN "/time set 6000"
    RUN "/time rate 2.5"
    ADR x0, _lvl_main
    CKCALL _gc_tick                             ; 6002 and a half
    RUN "/time pause"
    ADR x9, _lvl_main
    mov x10, #DAY
    str x10, [x9, #LVL_DAYTIME]                 ; not through /time set, which drops the half
    RUN "/defaultgamemode adventure"
    ADR x9, pl
    ldr w0, [x9, #PL_MODE]
    IS GM_SURVIVAL, "nobody's own mode follows"
    SAVEW
    PYCHECK set, "the files hold it, read by another reader"
    CKCALL _gc_leave
    ADR x9, _gc_defmode
    ldr w0, [x9]
    IS 0, "closed: the default mode is forgotten"
    OPENW
    ADR x0, ldz
    CKCALL _save_load_level
    IS 1, "the level is read"
    ADR x9, ldz
    ldr w0, [x9, #LD_PLAYER+PL_MODE]
    IS GM_SURVIVAL, "the player's mode is the player's own"
    ENTERW
    ADR x0, _lvl_main
    CKCALL _gc_tick
    ADR x9, _lvl_main
    ldr x0, [x9, #LVL_DAYTIME]
    IS DAY, "the pause came back"
    RUN "/time of minecraft:the_end query time"
    SAYS "400", "and the End's"
    RUN "/time resume"
    ADR x0, _lvl_main
    CKCALL _gc_tick                             ; 0.5 + 2.5
    ADR x9, _lvl_main
    ldr x0, [x9, #LVL_DAYTIME]
    IS DAY+3, "rate and half a tick came back"
    RUN "/time rate 1"
    RUN "/time set 6000"
    RUN "/time of minecraft:the_end set 401"
    RUN "/time of minecraft:the_end resume"
    SAVEW
    PYCHECK reset, "what is as in a new world leaves the file"

    ; ---- command tags of an entity through its compound
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/summon pig 2.5 64 2.5 {Tags:[\"one\",\"two\"]}"
    RUN "/tag @e[type=pig] add three"
    RUN "/tag @e[type=pig] remove one"
    bl Lcount
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    ADR x9, lastent
    ldr x2, [x9]
    CKCALL _entsave_put
    CKCALL Lnwroot_t
    NTYPE Tags, 9, "an entity's tags are a list"
    ADR x9, nvv
    ldr w0, [x9, #20]
    IS 2, "without the removed one"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    ENTS 0, "the first is gone"
    ADR x0, _lvl_main
    ADR x1, nvr
    CKCALL _entsave_summon
    cmp x0, #0
    COND gt, "it is made again from its compound"
    RUN "/execute as @e[tag=two] run say second"
    SAYS "second", "a tag it was summoned with came back"
    RUN "/execute as @e[tag=three] run say third"
    SAYS "third", "and the added one"
    RUN "/execute as @e[tag=one] run say first"
    ADR x9, saidn
    ldr x0, [x9]
    IS 0, "not the removed one"
    ADR x0, nw
    CKCALL _nbtw_free
    RUN "/tag @e[type=pig] remove two"
    RUN "/tag @e[type=pig] remove three"
    bl Lcount
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    ADR x9, lastent
    ldr x2, [x9]
    CKCALL _entsave_put
    CKCALL Lnwroot_t
    NTYPE Tags, 0, "none left: no list"
    ADR x0, nw
    CKCALL _nbtw_free
    ; more tags than the table has room for at first, on two entities
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/summon pig 2.5 64 2.5"
    RUN "/summon pig 3.5 64 2.5"
    mov w20, #0
7:  ADR x0, zname
    mov x1, #64
    str x20, [sp, #-16]!
    CSTR x2, "/tag @e[type=pig] add t%d"
    bl _snprintf
    ldr x20, [sp], #16
    ADR x0, zname
    bl Lrun
    add w20, w20, #1
    cmp w20, #300
    b.ne 7b
    bl Lcount
    ADR x0, nw
    CKCALL _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    ADR x9, lastent
    ldr x2, [x9]
    CKCALL _entsave_put
    CKCALL Lnwroot_t
    NTYPE Tags, 9, "many tags"
    ADR x9, nvv
    ldr w0, [x9, #20]
    IS 300, "all of them are written"
    ADR x0, nw
    CKCALL _nbtw_free
    RUN "/execute as @e[tag=t0,tag=t299] run say both"
    SAYS "both", "the first and the last are found"
    ; ---- attributes of mobs through their compounds. The values by hand, as above; needs entsave.s with _gc_attr_load and _gc_attr_merge
.macro ATTR who, line, want, name               ; "/attribute the only \who \line" says \want
    RUN "/attribute @e[type=\who,limit=1] \line"
    .ifnb \want
    SAYS " \want", "\name"                     ; with the space, as 4.0 stands in 24.0 as well
    .endif
.endm
.macro NEWMOB what
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    RUN "/summon \what"
.endm
    NEWMOB "zombie 2.5 64 2.5 {IsBaby:0b}"
    ATTR zombie, "max_health base set 50"
    ATTR zombie, "max_health modifier add test:a 10 add_value"
    ATTR zombie, "movement_speed base set 0.5"
    ATTR zombie, "movement_speed modifier add test:s 0.5 add_multiplied_total"
    ATTR zombie, "armor modifier add test:r 3 add_value"
    ATTR zombie, "armor_toughness base set 4"
    ATTR zombie, "follow_range modifier add test:f 5 add_value"
    ATTR zombie, "knockback_resistance base set 0.25"
    ATTR zombie, "attack_damage modifier add test:d 1 add_multiplied_base"
    mov w20, #2                                 ; and once more, without a command in between
8:  bl Lagain
    ATTR zombie, "max_health get", "60.0", "health: 50 + 10"
    ATTR zombie, "max_health base get", "50.0", "with its base"
    ATTR zombie, "max_health modifier value get test:a", "10.0", "and its modifier"
    ATTR zombie, "movement_speed get", "0.75", "speed: 0.5 * 1.5"
    ATTR zombie, "movement_speed base get", "0.5", "with its base"
    ATTR zombie, "armor get", "5.0", "armor: 2 + 3"
    ATTR zombie, "armor_toughness get", "4.0", "toughness"
    ATTR zombie, "follow_range modifier value get test:f", "5.0", "the modifier of the follow range"
    ATTR zombie, "knockback_resistance get", "0.25", "knockback resistance"
    ATTR zombie, "attack_damage get", "6.0", "attack: 3 * 2"
    TICKS 3
    ATTR zombie, "movement_speed get", "0.75", "speed, ticks later"
    subs w20, w20, #1
    b.ne 8b
    ATTR zombie, "max_health modifier remove test:a"
    ATTR zombie, "max_health get", "50.0", "a loaded modifier can be removed"
    ATTR zombie, "movement_speed modifier remove test:s"
    ATTR zombie, "attack_damage modifier remove test:d"
    bl Lagain
    ATTR zombie, "max_health get", "50.0", "and stays away"
    ATTR zombie, "movement_speed get", "0.5", "also that of the speed"
    ATTR zombie, "attack_damage get", "3.0", "and of the attack"
    ; an animal as the game saves it: a follow range of 16 with the bonus of its spawn, which stays one of its module
    NEWMOB "cow 2.5 64 2.5 {attributes:[{id:'minecraft:movement_speed',base:0.20000000298023224d},{id:'minecraft:follow_range',base:16.0d,modifiers:[{id:'minecraft:random_spawn_bonus',amount:0.5d,operation:'add_multiplied_base'}]}]}"
    ATTR cow, "follow_range get", "24.0", "16 * 1.5"
    bl Lcount
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_ID]
    mov w1, #0
    bl _gc_attr_count
    IS 0, "its bonus alone makes no record of a command"
    ATTR cow, "follow_range modifier add test:f 2 add_value"
    ATTR cow, "follow_range get", "27.0", "(16 + 2) * 1.5: add_value comes before every share of the base"
    ATTR cow, "follow_range base get", "16.0", "the bonus is no part of the base"
    ATTR cow, "follow_range modifier value get minecraft:random_spawn_bonus", "0.5", "but a modifier"
    ATTR cow, "movement_speed modifier add test:s 1 add_multiplied_base"
    ATTR cow, "knockback_resistance base set 0.5"
    bl Lagain
    ATTR cow, "follow_range get", "27.0", "the same later"
    ATTR cow, "follow_range base get", "16.0", "with its base"
    RUN "/data get entity @e[type=cow,limit=1] attributes[{id:'minecraft:follow_range'}].modifiers[{id:'minecraft:random_spawn_bonus'}].amount"
    SAYS "\302\24760.5", "the file has the modifier as before"
    ATTR cow, "follow_range modifier remove test:f"
    ATTR cow, "follow_range get", "24.0", "and without the modifier"
    ATTR cow, "movement_speed get", "0.4", "0.2 * 2"
    ATTR cow, "knockback_resistance get", "0.5", "a cow that stands fast"
    ; a horse has a speed and a health of its own, and writes them itself
    NEWMOB "horse 2.5 64 2.5 {attributes:[{id:'minecraft:jump_strength',base:0.75d},{id:'minecraft:movement_speed',base:0.3d},{id:'minecraft:max_health',base:24.0d,modifiers:[{id:'test:m',amount:4.0d,operation:'add_value'}]}]}"
    ATTR horse, "max_health get", "28.0", "24 + 4, as a file of the game says"
    ATTR horse, "movement_speed base get", "0.3", "its own speed is its base"
    ATTR horse, "movement_speed modifier add test:h 0.1 add_value"
    ATTR horse, "movement_speed get", "0.4\n", "0.3 + 0.1"
    ATTR horse, "max_health modifier add test:n 2 add_value"
    bl Lagain
    ATTR horse, "movement_speed get", "0.4\n", "the same later"
    ATTR horse, "movement_speed base get", "0.3", "with its base"
    ATTR horse, "max_health get", "30.0", "24 + 4 + 2"
    ATTR horse, "max_health base get", "24.0", "with its base"
    RUN "/data get entity @e[type=horse,limit=1] attributes[{id:'minecraft:movement_speed'}].base"
    SAYS "\302\24760.3", "the speed is there once"
    RUN "/data get entity @e[type=horse,limit=1] attributes[{id:'minecraft:jump_strength'}].base"
    SAYS "\302\24760.75", "what no command changed stays as the horse says it"
    ATTR horse, "max_health modifier remove test:m"
    ATTR horse, "max_health get", "26.0", "without the one of the file"
    NEWMOB "horse 2.5 64 2.5"                   ; one that never had a file: all three stand in it beside the command's
    ATTR horse, "max_health modifier add test:n 2 add_value"
    RUN "/data get entity @e[type=horse,limit=1] attributes[{id:'minecraft:jump_strength'}].base"
    SAYS "has the following entity data", "its jump strength is written with a record of its health"
    ; a magma cube of size 4 has 12 armor by itself: that in its file is no news
    NEWMOB "magma_cube 2.5 64 2.5 {Size:3,attributes:[{id:'minecraft:armor',base:12.0d}]}"
    ATTR magma_cube, "armor get", "12.0", "not twice"
    ATTR magma_cube, "max_health get", "16.0", "its health is its size times itself"
    ATTR magma_cube, "max_health modifier add test:m 2 add_value"
    bl Lagain
    ATTR magma_cube, "max_health get", "18.0", "16 + 2, though its type has another health"
    ; the shell of a shulker that was saved shut (Shulker.setRawPeekAmount: 20 as a modifier of the file, Peek 0)
    NEWMOB "shulker 2.5 64 2.5 {NoAI:1b,Peek:0b,attributes:[{id:'minecraft:armor',base:0.0d,modifiers:[{id:'minecraft:covered',amount:20.0d,operation:'add_value'}]}]}"
    ATTR shulker, "armor get", "20.0", "a shut shell once"
    ATTR shulker, "armor modifier add test:z 3 add_value"
    ATTR shulker, "armor get", "23.0", "and what a command adds"
    bl Lcount
    ADR x9, lastent                             ; it opens: hostile.s takes the 20 off
    ldr x9, [x9]
    mov w10, #E_ARMOR
    fmov s0, #3.0
    str s0, [x9, x10]
    ATTR shulker, "armor modifier add test:y 1 add_value"
    ATTR shulker, "armor get", "4.0", "a command after that does not bring the shell back"
    NEWMOB "shulker 2.5 64 2.5 {NoAI:1b,Peek:100b,attributes:[{id:'minecraft:armor',base:0.0d,modifiers:[{id:'test:r',amount:3.0d,operation:'add_value'}]}]}"
    ATTR shulker, "armor get", "3.0", "an open one has only the other modifier"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
    ; ---- raid: only a test build has it (Horizon: its developer tree). The texts and results are those of commands/raid.rs
.ifndef HARNESS
    RUN "/raid check"
    ERRS "no such command in the game that is shipped"
    SAYS "Unknown or incomplete command", "and it says so"
.else
.macro RAID line, n, text, name                 ; its result, and what it says
    RUN "/scoreboard players set @s dat 99"
    RUN "/execute store result score @s dat run raid \line"
    .ifnb \text
    SAYS "\text", "\name"
    .endif
    SCORE "", dat, \n, "\name: result"
.endm
    RUN "/scoreboard objectives add dat dummy"
    ADR x0, _lvl_main
    ADR x1, pl
    bl _rdr_tick
    RAID "check", 0, "Found no started raids", "check without a raid"
    ERRS "in red"
    RAID "stop", -1, "No raid here", "stop without one"
    RAID "setomen 3", 1, "No raid found here", "setomen without one"
    RAID "glow", 1, "", "glow says nothing"
    RAID "sound local", 1, "", "sound"
    RUN "/raid start"
    ERRS "start wants its level"
    RUN "/raid setomen -1"
    ERRS "no level below 0"
    RAID "spawnleader", 1, "Spawned a raid captain", "spawnleader"
    RUN "/execute if entity @e[type=pillager] run say itsthere"
    SAYS "itsthere", "the captain is there"
    RAID "start 2", 1, "a raid in your local village", "start"
    RAID "start 2", -1, "Raid already started close by", "start again"
    RUN "/raid check"
    SAYS "Found a started raid!", "check finds it"
    ADR x9, saidl
    ldr x0, [x9]
    IS 2, "its two lines are two messages"
    RAID "check", 1, "Num groups spawned: 0 Raid omen level: ", "check: the second line"
    SAYS "Num mobs: 0 Raid health: 0.0 / 0.0", "with the numbers of a raid before its first wave"
    RAID "setomen 6", 1, "Sorry, the max raid omen level you can set is 5", "a level that is too high"
    RAID "setomen 3", 1, "to 3", "setomen"
    RAID "stop", 1, "Stopped raid", "stop"
    RUN "/kill @e[type=!player]"
    TICKS 25
    RUN "/kill @e[type=!player]"
.endif
    ; ---- advancements: advance.s counts them, the numbers are those of the game's own data (its parents and criteria)
    CKCALL _adv_init
    ADR x0, _sb_me
    CKCALL _adv_open
    CKCALL _adv_count
    cbz w0, 7f
    IS 1919, "all advancements"
    ; the replies a real server gave (test/adv_steps.py makes the file from the advancements' recordings)
    CSTR x0, "build/t_gamecmd/advsteps.bin"
    ADR x1, stepsz
    bl _rt_read_file
    cbnz x0, 60f
    CSTR x0, "SKIP the recorded replies to /advancement: build/t_gamecmd/advsteps.bin is not there\n"
    bl _printf
    b 65f
60: mov x21, x0
    ADR x9, stepsz
    ldr x9, [x9]
    add x22, x21, x9
61: cmp x21, x22
    b.hs 65f
    mov x0, x21
    bl Lrun
    mov x0, x21
    bl _strlen
    add x23, x21, x0
    add x23, x23, #1                            ; the reply
    mov x0, x23
    bl _strlen
    add x24, x23, x0
    add x24, x24, #1                            ; the next step
    ldrb w9, [x23]
    cbz w9, 64f
    ADR x9, said                                ; the recording has no colors: take ours out, each \302\247 and a letter
    mov x10, x9
62: ldrb w11, [x9], #1
    cmp w11, #0xc2
    b.ne 621f
    ldrb w12, [x9]
    cmp w12, #0xa7
    b.ne 621f
    add x9, x9, #2
    b 62b
621: strb w11, [x10], #1
    cbnz w11, 62b
    ADR x0, said
    mov x1, x23
    bl _strstr
    cbnz x0, 63f
    ADR x9, said
    stp x21, x23, [sp, #-32]!
    str x9, [sp, #16]
    CSTR x0, "FAIL %s\n  the server %s\n  here %s\n"
    bl _printf
    add sp, sp, #32
    mov x0, #0
63: cmp x0, #0
    COND ne, "a recorded reply"
64: mov x21, x24
    b 61b
65:
    RUN "/scoreboard objectives add adv dummy"
.macro ADV line, n, name                        ; its result
    RUN "/scoreboard players set @s adv -7"
    RUN "/execute store result score @s adv run advancement \line"
    SCORE "", adv, \n, "\name"
.endm
    ADV "revoke @s everything", 0, "revoke with nothing done"
    ADV "grant @s only story/iron_tools", 1, "grant only"
    ADV "grant @s only story/iron_tools", 0, "a second time"
    RUN "/advancement grant @s only story/iron_tools"
    ERRS "that is an error"
    ADV "grant @s until story/iron_tools", 4, "until: the four above it are new"
    ADV "revoke @s until minecraft:story/iron_tools", 5, "until: five in all"
    ADV "grant @s from story/smelt_iron", 13, "from"
    ADV "revoke @s through story/smelt_iron", 13, "through: only the changed ones count"
    ADV "grant @s through story/smelt_iron", 16, "through: all of that tab"
    ADV "revoke @s from story/root", 16, "from the root"
    ADV "grant @s only adventure/kill_all_mobs minecraft:blaze", 1, "one criterion"
    RUN "/advancement grant @s only adventure/kill_all_mobs minecraft:blaze"
    ERRS "it has that one"
.macro SAID text, name                          ; it was said: an error can hold the same text, as part of the line
    SAYS "\text", "\name"
    ADR x9, saidc
    ldr w0, [x9]
    MOV32 w10, 0xff5555
    cmp w0, w10
    COND ne, "\name, no error"
.endm
.macro SILENT name                              ; an if that is not true does nothing
    ADR x9, said
    ldrb w0, [x9]
    IS 0, "\name"
.endm
    RUN "/execute if entity @s[advancements={adventure/kill_all_mobs=false}] run say notyet"
    SAID "notyet", "one of 42 is not all"
    RUN "/execute if entity @s[advancements={adventure/kill_all_mobs={minecraft:blaze=true}}] run say wrong"
    ERRS "a criterion here is a plain word"
    RUN "/advancement grant @s only husbandry/balanced_diet apple"
    RUN "/execute if entity @s[advancements={husbandry/balanced_diet={apple=true, bread=false}}] run say eaten"
    SAID "eaten", "criteria of a selector"
    RUN "/execute if entity @s[advancements={husbandry/balanced_diet={apple=true,bread=true}}] run say wrong"
    SILENT "both are asked for"
    RUN "/execute if entity @s[advancements={husbandry/balanced_diet={apple=false}}] run say wrong"
    SILENT "it has the apple"
    RUN "/execute if entity @s[advancements={husbandry/balanced_diet={nope=false}}] run say wrong"
    SILENT "a criterion that does not exist"
    RUN "/execute if entity @s[advancements={nope=false}] run say wrong"
    SILENT "an advancement that does not exist"
    CSTR x0, "/advancement grant @s only husbandry/balanced_diet pumpkin_p"
    CKCALL _gc_suggest
    IS 1, "suggest a criterion"
    CSTR x0, "/advancement grant @s from story/mine_d"
    CKCALL _gc_suggest
    IS 1, "suggest an advancement"
    RUN "/advancement revoke @s only husbandry/balanced_diet apple"
    ADV "revoke @s only adventure/kill_all_mobs minecraft:blaze", 1, "revoke one criterion"
    RUN "/advancement grant @s only adventure/kill_all_mobs nope"
    ERRS "no such criterion"
    RUN "/advancement grant @s only nope"
    ERRS "no such advancement"
    ADV "grant @s everything", 1919, "grant everything"
    ADR x9, _adv_quiet
    ldr w0, [x9]
    IS 0, "toasts are allowed again"
    RUN "/execute if entity @s[advancements={adventure/kill_all_mobs=true}] run say allofthem"
    SAID "allofthem", "all 42"
    ADV "revoke @s everything", 1919, "revoke everything"
    b 8f
7:  CSTR x0, "SKIP advancements: the pack has none\n"
    bl _printf
8:  CKCALL _adv_close

    ; ---- /data on storages, typed as a player does; t_datacmd replays the recorded answers of all its forms
    CSTR x0, "build/t_gamecmd/answers/game.rows"
    bl replay
    RUN "/scoreboard objectives add dat dummy"
    RUN "/data merge storage t:kept {a:{b:7,s:\"word\"},l:[1,2,3]}"
    RUN "/execute store result score @s dat run data get storage t:kept a.b"
    SCORE "", dat, 7, "the result of get is the number"
    RUN "/execute store result score @s dat run data get storage t:kept a.b 2.5"
    SCORE "", dat, 17, "times two and a half, rounded down"
    RUN "/data modify storage t:kept l append from storage t:kept a.b"
    RUN "/execute store result score @s dat run data get storage t:kept l"
    SCORE "", dat, 4, "a list counts its elements"
    RUN "/execute if data storage t:kept a{b:7} run say itfits"
    SAID "itfits", "if data"
    RUN "/execute if data storage t:kept a{b:8} run say wrong"
    SILENT "if data, another number"
    RUN "/execute unless data storage t:kept c run say nothere"
    SAID "nothere", "unless data"
    RUN "/scoreboard players set @s dat 9"
    RUN "/execute store result storage t:kept made.x double 0.5 run scoreboard players get @s dat"
    RUN "/execute if data storage t:kept made{x:4.5d} run say halved"
    SAID "halved", "store into a storage"
    RUN "/data remove storage t:kept a.s"
    RUN "/execute if data storage t:kept a.s run say wrong"
    SILENT "removed"
    RUN "/data get storage t:kept a.s"
    ERRS "so get finds nothing"
    RUN "/execute store result block 3 90 3 x int 1 run scoreboard players set @s dat 1"
    ERRS "a block without data takes no result"
    SCORE "", dat, 9, "and the command inside does not run"
    RUN "/setblock 3 90 3 furnace"
    RUN "/data merge block 3 90 3 {lit_time_remaining:100s,lit_total_time:200s}"
    RUN "/execute store result score @s dat run data get block 3 90 3 lit_total_time"
    SCORE "", dat, 200, "a furnace takes numbers"
    RUN "/execute store success block 3 90 3 cooking_total_time short 7 run data get block 3 90 3 x"
    RUN "/execute if data block 3 90 3 {cooking_total_time:7,lit_time_remaining:100} run say itdoes"
    SAID "itdoes", "a success goes into a block"
    RUN "/data modify storage t:kept from set from block 3 90 3"
    RUN "/execute if data storage t:kept from{id:\"minecraft:furnace\",x:3,y:90,z:3,components:{}} run say copied"
    SAID "copied", "a whole block into a storage"
    ; an entity is made again from its data and stays who it was
    RUN "/kill @e[type=!player]"
    ADR x0, _lvl_main
    CKCALL _gc_tick
    RUN "/summon pig 3.5 91 5.5 {Tags:[\"d1\",\"d2\"],NoAI:1b}"
    RUN "/scoreboard players set @e[tag=d1] dat 31"
    bl Lcount
    ADR x9, lastent
    ldr x9, [x9]
    ldr w20, [x9, #EN_ID]
    RUN "/data merge entity @e[tag=d1,limit=1] {Health:3f,Pos:[4.5d,92d,5.5d]}"
    RUN "/execute store result score @s dat run data get entity @e[tag=d1,limit=1] Health"
    SCORE "", dat, 3, "an entity takes health"
    RUN "/execute if entity @e[tag=d2,x=4.5,y=92,z=5.5,distance=..0.01,scores={dat=31}] run say itmoved"
    SAID "itmoved", "a place, and keeps its tags and scores"
    mov w0, w20
    bl _ent_by_id
    cmp x0, #0
    COND ne, "its id is the same"
    RUN "/data modify entity @e[tag=d1,limit=1] Tags set value [\"d1\",\"d3\"]"
    RUN "/execute if entity @e[tag=d3,tag=!d2,tag=d1] run say newtags"
    SAID "newtags", "its tags are those of the data"
    RUN "/execute store result entity @e[tag=d1,limit=1] Health float 0.5 run scoreboard players get @e[tag=d1,limit=1] dat"
    RUN "/execute if data entity @e[tag=d1,limit=1] {Health:10f} run say clamped"
    SAID "clamped", "a result goes into an entity: 15.5, of which a pig takes 10"
    RUN "/data modify entity @e[tag=d1,limit=1] UUID set value [I;1,2,3,4]"
    RUN "/execute if data entity @e[tag=d1,limit=1] {UUID:[I;1,2,3,4]} run say wrong"
    SILENT "a UUID stays"
    RUN "/data get entity @e[tag=d1,limit=1] id"
    ERRS "the type is not part of it"
    RUN "/data get entity @e[tag=nope,limit=1]"
    ERRS "nobody there"
    RUN "/execute store result score @s dat if entity @e[type=pig]"
    SCORE "", dat, 1, "there is still one pig"
    RUN "/kill @e[tag=d1]"
    RUN "/execute store result score @s dat run data get entity @s Pos"
    SCORE "", dat, 3, "a player's data: x, y and z"
    RUN "/data merge entity @s {Health:1f}"
    ERRS "and nothing is written into a player"
    CSTR x0, "/data get storage t:k"
    CKCALL _gc_suggest
    IS 1, "suggest a storage"
    CKCALL _gc_save
    IS 0, "the storages are written"
    CKCALL _save_close
    CKCALL _gc_leave
    OPENW
    ADR x0, ldz
    CKCALL _save_load_level
    IS 1, "the level is read again"
    ENTERW
    RUN "/execute if data storage t:kept {a:{b:7},l:[1,2,3,7],made:{x:4.5d}} run say stillthere"
    SAID "stillthere", "a storage outlives the world being closed"
    CKCALL _save_close
    CKCALL _gc_leave

    CSTR x0, "gamecmd"
    bl _t_done
9:  LEAVE
