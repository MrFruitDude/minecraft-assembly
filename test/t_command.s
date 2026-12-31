; Tests of src/command.s against the small data pack of stub_cmd.s.
; The rows are tools/command_parse_corpus.py's cases (its sample and bad values, its EXTRA lines) cut to
; the commands command.s has, with the ids of stub_cmd.s. Expected errors were read off the Rust source and are as recorded:
; crates/horizon-command/src/lib.rs (dispatcher, reader), args.rs, selector.rs, block.rs, item.rs,
; horizon-core/src/nbt_snbt.rs. No expected value comes from command.s.
.include "test.inc"
.ifdef REALPACK                         ; ASFLAGS="-Wa,-defsym,REALPACK=1" tools/t.sh command options jmath pack
.include "parity.inc"                   ; runs the commands, and looks up every message, with the real pack
.else
.include "test/stub_cmd.s"
.endif
.include "command.inc"
.section __TEXT,__const
; u8 command, text; or 0, text, key of the error. ` stands where the error is: there is none in the text
; for an error without a place. All other rows were compared with a recording of Horizon's own parser (docs/oracle/command.md)
Lrows:
; 941 rows. Those of /dialog and /place came after the recording: they are read off horizon-command's tree and lib.rs
    .byte C_DLG_SHOW
    .asciz "dialog show @s quick_actions"
    .byte C_DLG_SHOW
    .asciz "dialog show Steve {type:'minecraft:notice',title:'x'}"
    .byte C_DLG_CLEAR
    .asciz "dialog clear @a"
    .byte 0
    .asciz "dialog show @s nope`", "argument.resource_or_id.no_such_element"
    .byte 0
    .asciz "`dialog clear @e", "argument.player.entities"
    .byte C_PLACE_FEAT
    .asciz "place feature oak"
    .byte C_PLACE_FEAT
    .asciz "place feature minecraft:oak ~ ~1 ~"
    .byte 0
    .asciz "place feature nope`", "argument.resource_or_id.no_such_element"
    .byte 0
    .asciz "place feature`", "command.unknown.command"
    .byte C_PLACE_TMPL
    .asciz "place template igloo/top"
    .byte C_PLACE_TMPL
    .asciz "place template a:b/c 1 2 3"
    .byte C_PLACE_TMPL
    .asciz "place template igloo/top 1 2 3 clockwise_90"
    .byte C_PLACE_TMPL
    .asciz "place template igloo/top 1 2 3 180 front_back"
    .byte C_PLACE_TMPL
    .asciz "place template igloo/top 1 2 3 none none 0.5"
    .byte C_PLACE_TMPL
    .asciz "place template igloo/top 1 2 3 counterclockwise_90 left_right 1 -7"
    .byte C_PLACE_STRICT
    .asciz "place template igloo/top 1 2 3 none none 1 0 strict"
    .byte 0
    .asciz "place template igloo/top 1 2 3 90`", "argument.enum.invalid"
    .byte 0
    .asciz "place template igloo/top 1 2 3 none up`", "argument.enum.invalid"
    .byte 0
    .asciz "place template igloo/top 1 2 3 none none `1.5", "argument.float.big"
    .byte 0
    .asciz "place template igloo/top 1 2 3 none none `-1", "argument.float.low"
    .byte 0
    .asciz "place template igloo/top 1 2 3 none none 1 `x", "parsing.int.expected"
    .byte 0
    .asciz "place template igloo/top 1 2 3 none none 1 1 `loose", "command.unknown.argument"
    .byte C_PLACE_JIG
    .asciz "place jigsaw village/plains/town_centers bottom 7"
    .byte C_PLACE_JIG
    .asciz "place jigsaw minecraft:village/plains/town_centers a:b/c 1 ~ ~-1 ~"
    .byte C_PLACE_JIG
    .asciz "place jigsaw empty empty 20 1 2 3"
    .byte C_PLACE_STRUCT
    .asciz "place structure mineshaft"
    .byte C_PLACE_STRUCT
    .asciz "place structure minecraft:village_plains 1 64 -3"
    .byte 0
    .asciz "place jigsaw empty empty `0", "argument.integer.low"
    .byte 0
    .asciz "place jigsaw empty empty `21", "argument.integer.big"
    .byte 0
    .asciz "place jigsaw empty empty`", "command.unknown.command"
    .byte 0
    .asciz "place jigsaw empty`", "command.unknown.command"
    .byte 0
    .asciz "place jigsaw nope`", "argument.resource.not_found"
    .byte 0
    .asciz "place structure`", "command.unknown.command"
    .byte 0
    .asciz "place structure nope`", "argument.resource.not_found"
    .byte 0
    .asciz "place structure mineshaft `1 2", "argument.pos3d.incomplete"
    .byte 0
    .asciz "place structure mineshaft 1 2 3 `x", "command.unknown.argument"
    .byte 0
    .asciz "place`", "command.unknown.command"
    .byte C_KILL
    .asciz "kill"
    .byte C_KILL
    .asciz "kill Player"
    .byte C_KILL
    .asciz "kill @s"
    .byte C_KILL
    .asciz "kill @a"
    .byte C_KILL
    .asciz "kill @e"
    .byte C_KILL
    .asciz "kill @p"
    .byte C_KILL
    .asciz "kill @r"
    .byte C_KILL
    .asciz "kill @n"
    .byte C_KILL
    .asciz "kill some_name"
    .byte C_KILL
    .asciz "kill 00000000-0000-0000-0000-000000000001"
    .byte C_KILL
    .asciz "kill @a[distance=..5]"
    .byte C_KILL
    .asciz "kill @e[distance=1..5]"
    .byte C_KILL
    .asciz "kill @e[distance=2]"
    .byte C_KILL
    .asciz "kill @e[type=minecraft:pig,limit=1,sort=nearest]"
    .byte C_KILL
    .asciz "kill @e[type=!zombie]"
    .byte C_KILL
    .asciz "kill @e[type=#minecraft:skeletons]"
    .byte C_KILL
    .asciz "kill @e[tag=a,tag=!b]"
    .byte C_KILL
    .asciz "kill @e[tag=]"
    .byte C_KILL
    .asciz "kill @e[tag=!]"
    .byte C_KILL
    .asciz "kill @e[team=red]"
    .byte C_KILL
    .asciz "kill @e[team=!red]"
    .byte C_KILL
    .asciz "kill @e[team=]"
    .byte C_KILL
    .asciz "kill @e[scores={kills=1..}]"
    .byte C_KILL
    .asciz "kill @e[scores={kills=1,health=..5}]"
    .byte C_KILL
    .asciz "kill @e[nbt={Invulnerable:1b}]"
    .byte C_KILL
    .asciz "kill @e[nbt=!{Invulnerable:1b}]"
    .byte C_KILL
    .asciz "kill @e[x=1,y=2,z=3,dx=4,dy=5,dz=6]"
    .byte C_KILL
    .asciz "kill @e[x=1.5]"
    .byte C_KILL
    .asciz "kill @e[level=5..10]"
    .byte C_KILL
    .asciz "kill @e[level=3]"
    .byte C_KILL
    .asciz "kill @a[gamemode=survival]"
    .byte C_KILL
    .asciz "kill @a[gamemode=!creative]"
    .byte C_KILL
    .asciz "kill @e[name=\"Bob\"]"
    .byte C_KILL
    .asciz "kill @e[name=Bob]"
    .byte C_KILL
    .asciz "kill @e[name=!Bob]"
    .byte C_KILL
    .asciz "kill @e[name=]"
    .byte C_KILL
    .asciz "kill @e[advancements={minecraft:story/root=true}]"
    .byte C_KILL
    .asciz "kill @e[advancements={minecraft:story/root={a=true}}]"
    .byte C_KILL
    .asciz "kill @e[advancements={nope=true}]"
    .byte C_KILL
    .asciz "kill @e[predicate=minecraft:foo]"
    .byte C_KILL
    .asciz "kill @e[predicate=!minecraft:foo]"
    .byte C_KILL
    .asciz "kill @e[predicate=]"
    .byte C_KILL
    .asciz "kill @e[x_rotation=..0]"
    .byte C_KILL
    .asciz "kill @e[y_rotation=90..180]"
    .byte C_KILL
    .asciz "kill @e[x_rotation=0]"
    .byte C_KILL
    .asciz "kill @e[limit=3]"
    .byte C_KILL
    .asciz "kill @e[sort=random]"
    .byte C_KILL
    .asciz "kill @e[sort=furthest]"
    .byte C_KILL
    .asciz "kill @e[sort=arbitrary]"
    .byte C_KILL
    .asciz "kill @e[type=player]"
    .byte C_KILL
    .asciz "kill @a[type=player]"
    .byte C_KILL
    .asciz "kill @e[distance=..5,limit=1]"
    .byte C_KILL
    .asciz "kill @e[ ]"
    .byte C_KILL
    .asciz "kill @e[]"
    .byte C_KILL
    .asciz "kill @e[ type = pig ]"
    .byte C_KILL
    .asciz "kill @e[type=pig , limit=2]"
    .byte C_KILL
    .asciz "kill @e[type=pig,]"
    .byte C_KILL
    .asciz "kill @a[ name = \"x\" ]"
    .byte C_KILL
    .asciz "kill @a[scores={}]"
    .byte C_KILL
    .asciz "kill @a[advancements={}]"
    .byte C_KILL
    .asciz "kill @e[nbt={}]"
    .byte C_KILL
    .asciz "kill @e[nbt={a:1,b:[1,2]}]"
    .byte C_KILL
    .asciz "kill @s[type=pig]"
    .byte C_KILL
    .asciz "kill @e[type=!pig,type=!cow]"
    .byte C_KILL
    .asciz "kill @p[type=zombie]"
    .byte C_KILL
    .asciz "kill @e[type=#nope]"
    .byte C_KILL
    .asciz "kill 00000000-0000-0000-0000-00000000000"
    .byte C_KILL
    .asciz "kill \"Bob\""
    .byte 0
    .asciz "kill @`x", "argument.entity.selector.unknown"
    .byte 0
    .asciz "kill @`E", "argument.entity.selector.unknown"
    .byte 0
    .asciz "kill @`[", "argument.entity.selector.unknown"
    .byte 0
    .asciz "kill @`", "argument.entity.selector.missing"
    .byte 0
    .asciz "kill @e[`", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[type=pig`", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @s[`", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[type=pig `limit=1]", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[distance=1..`a]", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[tag=a `b]", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[predicate=`Bad]", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[x=1`x]", "argument.entity.options.unterminated"
    .byte 0
    .asciz "kill @e[distance=`-1]", "argument.entity.options.distance.negative"
    .byte 0
    .asciz "kill @e[distance=`..-1]", "argument.entity.options.distance.negative"
    .byte 0
    .asciz "kill @e[level=`-1..]", "argument.entity.options.level.negative"
    .byte 0
    .asciz "kill @e[`unknown=1]", "argument.entity.options.unknown"
    .byte 0
    .asciz "kill @e[`=1]", "argument.entity.options.unknown"
    .byte 0
    .asciz "kill @e[`,]", "argument.entity.options.unknown"
    .byte 0
    .asciz "kill @e[`\"a b\"=1]", "argument.entity.options.unknown"
    .byte 0
    .asciz "kill @e[type=pig,`foo]", "argument.entity.options.unknown"
    .byte 0
    .asciz "kill @e[`team]", "argument.entity.options.valueless"
    .byte 0
    .asciz "kill @e[`tag]", "argument.entity.options.valueless"
    .byte 0
    .asciz "kill @e[`limit]", "argument.entity.options.valueless"
    .byte 0
    .asciz "kill @e[ `type ]", "argument.entity.options.valueless"
    .byte 0
    .asciz "kill @e[limit=`0]", "argument.entity.options.limit.toosmall"
    .byte 0
    .asciz "kill @e[limit=`-1]", "argument.entity.options.limit.toosmall"
    .byte 0
    .asciz "kill @a[limit=`0]", "argument.entity.options.limit.toosmall"
    .byte 0
    .asciz "kill @e[type=`minecraft:nope]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "kill @e[type=`nope]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "kill @e[type=`Bad]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "kill @e[type=`\"pig\"]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "kill @e[type=`!nope]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "kill @e[sort=`bad]", "argument.entity.options.sort.irreversible"
    .byte 0
    .asciz "kill @e[sort=`]", "argument.entity.options.sort.irreversible"
    .byte 0
    .asciz "kill @e[gamemode=`bad]", "argument.entity.options.mode.invalid"
    .byte 0
    .asciz "kill @e[gamemode=`]", "argument.entity.options.mode.invalid"
    .byte 0
    .asciz "kill @e[gamemode=`!bad]", "argument.entity.options.mode.invalid"
    .byte 0
    .asciz "kill @e[type=pig,`type=!pig]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[type=!pig,type=`pig]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[type=pig,`type=cow]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[x=1,`x=2]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[limit=1,`limit=2]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @s[`limit=1]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @s[`sort=nearest]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[distance=..5,`distance=1..]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[sort=nearest,`sort=random]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[gamemode=survival,`gamemode=creative]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[name=a,`name=b]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[name=!a,name=`b]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[scores={},`scores={}]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[team=!a,team=`b]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[dx=1,`dx=1]", "argument.entity.options.inapplicable"
    .byte 0
    .asciz "kill @e[limit=`a]", "parsing.int.expected"
    .byte 0
    .asciz "kill @e[limit=`]", "parsing.int.expected"
    .byte 0
    .asciz "kill @e[x=`]", "parsing.double.expected"
    .byte 0
    .asciz "kill @e[x=`a]", "parsing.double.expected"
    .byte 0
    .asciz "kill @e[dx=`a]", "parsing.double.expected"
    .byte 0
    .asciz "kill @e[scores={a=`}]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[scores={a=`x}]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[level=`a]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[level=`..]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[distance=`..]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[x_rotation=`a]", "argument.range.empty"
    .byte 0
    .asciz "kill @e[distance=`", "argument.range.empty"
    .byte 0
    .asciz "kill @e[level=`5..1]", "argument.range.swapped"
    .byte 0
    .asciz "kill @e[distance=`2..1.5]", "argument.range.swapped"
    .byte 0
    .asciz "kill @e[level=`1.5]", "parsing.int.invalid"
    .byte 0
    .asciz "kill @e[distance=`1.5.5]", "parsing.double.invalid"
    .byte 0
    .asciz "kill @e[x=`1.2.3]", "parsing.double.invalid"
    .byte 0
    .asciz "kill @e[scores={a`}]", "parsing.expected"
    .byte 0
    .asciz "kill @e[scores={a=1`", "parsing.expected"
    .byte 0
    .asciz "kill @e[scores=`1]", "parsing.expected"
    .byte 0
    .asciz "kill @e[advancements={a`}]", "parsing.expected"
    .byte 0
    .asciz "kill @e[advancements=`", "parsing.expected"
    .byte 0
    .asciz "kill @e[advancements={a=`}]", "parsing.bool.expected"
    .byte 0
    .asciz "kill @e[advancements={minecraft:story/root=`maybe}]", "parsing.bool.invalid"
    .byte 0
    .asciz "kill @e[advancements={a={b=`no}}]", "parsing.bool.invalid"
    .byte 0
    .asciz "kill @e[name=\"x]`", "parsing.quote.expected.end"
    .byte 0
    .asciz "kill \"Bob`", "parsing.quote.expected.end"
    .byte 0
    .asciz "kill 'Bob\"`", "parsing.quote.expected.end"
    .byte 0
    .asciz "kill \"a\\`n\"", "parsing.quote.escape"
    .byte 0
    .asciz "kill @e[nbt=1`]", "argument.nbt.expected.compound"
    .byte 0
    .asciz "kill @e[nbt=\"x\"`]", "argument.nbt.expected.compound"
    .byte 0
    .asciz "kill @e[nbt={`", "argument.literal.incorrect"
    .byte 0
    .asciz "kill @e[type=pig,]`x", "command.expected.separator"
    .byte 0
    .asciz "kill @e[type=pig]`x", "command.expected.separator"
    .byte 0
    .asciz "kill @s`]", "command.expected.separator"
    .byte 0
    .asciz "kill @e`{}", "command.expected.separator"
    .byte 0
    .asciz "kill Player`!", "command.expected.separator"
    .byte 0
    .asciz "kill @e `[type=pig]", "command.unknown.argument"
    .byte 0
    .asciz "kill Bad `Name", "command.unknown.argument"
    .byte 0
    .asciz "kill @s ` ", "command.unknown.argument"
    .byte 0
    .asciz "kill @s` ", "command.unknown.argument"
    .byte 0
    .asciz "kill` ", "command.unknown.argument"
    .byte 0
    .asciz "kill `abcdefghijklmnopq", "argument.entity.invalid"
    .byte 0
    .asciz "kill `é", "argument.entity.invalid"
    .byte 0
    .asciz "kill `00000000-0000-0000-0000-00000000000g", "argument.entity.invalid"
    .byte 0
    .asciz "kill `\"\"", "argument.entity.invalid"
    .byte 0
    .asciz "kill `!", "argument.entity.invalid"
    .byte 0
    .asciz "`gamemode creative @e", "argument.player.entities"
    .byte 0
    .asciz "`title @e clear", "argument.player.entities"
    .byte 0
    .asciz "`give @n stone", "argument.player.entities"
    .byte 0
    .asciz "`msg @e hi", "argument.player.entities"
    .byte 0
    .asciz "`gamemode creative @e[type=pig]", "argument.player.entities"
    .byte 0
    .asciz "`experience query @a levels", "argument.player.toomany"
    .byte 0
    .asciz "`damage @e 1", "argument.entity.toomany"
    .byte 0
    .asciz "`attribute @a scale get", "argument.entity.toomany"
    .byte 0
    .asciz "`damage @a[limit=2] 1", "argument.entity.toomany"
    .byte C_GAMEMODE
    .asciz "gamemode creative"
    .byte C_GAMEMODE
    .asciz "gamemode creative @s"
    .byte C_GAMEMODE
    .asciz "gamemode survival @a"
    .byte C_GAMEMODE
    .asciz "gamemode adventure Player"
    .byte C_GAMEMODE
    .asciz "gamemode spectator @e[type=player]"
    .byte C_GAMEMODE
    .asciz "gamemode creative @e[level=5]"
    .byte C_GAMEMODE
    .asciz "gamemode creative @a[limit=1]"
    .byte 0
    .asciz "gamemode creatve`", "argument.gamemode.invalid"
    .byte 0
    .asciz "gamemode x`", "argument.gamemode.invalid"
    .byte 0
    .asciz "gamemode Survival`", "argument.gamemode.invalid"
    .byte 0
    .asciz "gamemode 0`", "argument.gamemode.invalid"
    .byte 0
    .asciz "gamemode `\"creative\"", "argument.gamemode.invalid"
    .byte 0
    .asciz "`", "command.unknown.command"
    .byte 0
    .asciz "` ", "command.unknown.command"
    .byte 0
    .asciz "`nope", "command.unknown.command"
    .byte 0
    .asciz "`Help", "command.unknown.command"
    .byte 0
    .asciz "`raid check", "command.unknown.command"
    .byte 0
    .asciz "`he", "command.unknown.command"
    .byte 0
    .asciz "`/help", "command.unknown.command"
    .byte 0
    .asciz "give`", "command.unknown.command"
    .byte 0
    .asciz "gamemode`", "command.unknown.command"
    .byte 0
    .asciz "give @s`", "command.unknown.command"
    .byte 0
    .asciz "setblock 0 0 0`", "command.unknown.command"
    .byte 0
    .asciz "execute`", "command.unknown.command"
    .byte 0
    .asciz "execute as @a`", "command.unknown.command"
    .byte 0
    .asciz "execute run`", "command.unknown.command"
    .byte 0
    .asciz "execute as @a run`", "command.unknown.command"
    .byte 0
    .asciz "tellraw @a`", "command.unknown.command"
    .byte 0
    .asciz "title @a title`", "command.unknown.command"
    .byte 0
    .asciz "say`", "command.unknown.command"
    .byte 0
    .asciz "effect give @s`", "command.unknown.command"
    .byte 0
    .asciz "time set`", "command.unknown.command"
    .byte 0
    .asciz "fill 0 0 0 1 1 1`", "command.unknown.command"
    .byte 0
    .asciz "`é", "command.unknown.command"
    .byte 0
    .asciz "help` ", "command.unknown.argument"
    .byte 0
    .asciz "give` ", "command.unknown.argument"
    .byte 0
    .asciz "give @s stone 1 `x", "command.unknown.argument"
    .byte 0
    .asciz "execute `foo", "command.unknown.argument"
    .byte 0
    .asciz "execute run `nope", "command.unknown.argument"
    .byte 0
    .asciz "execute on `nope run say x", "command.unknown.argument"
    .byte 0
    .asciz "difficulty `nope", "command.unknown.argument"
    .byte 0
    .asciz "difficulty `1", "command.unknown.argument"
    .byte 0
    .asciz "title @a `nope", "command.unknown.argument"
    .byte 0
    .asciz "list `nope", "command.unknown.argument"
    .byte 0
    .asciz "weather `nope", "command.unknown.argument"
    .byte 0
    .asciz "experience query @s `nope", "command.unknown.argument"
    .byte 0
    .asciz "gamerule `nope", "command.unknown.argument"
    .byte 0
    .asciz "gamerule `keepInventory", "command.unknown.argument"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone `nope", "command.unknown.argument"
    .byte 0
    .asciz "setblock 0 0 0 stone `nope", "command.unknown.argument"
    .byte 0
    .asciz "execute if blocks 0 0 0 1 1 1 2 2 2 `nope run say x", "command.unknown.argument"
    .byte 0
    .asciz "seed `1", "command.unknown.argument"
    .byte 0
    .asciz "execute if score @s kills `foo", "command.unknown.argument"
    .byte 0
    .asciz "execute as @a `gamemode creative", "command.unknown.argument"
    .byte 0
    .asciz "item `foo", "command.unknown.argument"
    .byte 0
    .asciz "locate `nope", "command.unknown.argument"
    .byte 0
    .asciz "time `nope", "command.unknown.argument"
    .byte 0
    .asciz "tag @s `nope", "command.unknown.argument"
    .byte 0
    .asciz "clone 0 0 0 1 1 1 2 2 2 `nope", "command.unknown.argument"
    .byte 0
    .asciz "loot give @s `nope", "command.unknown.argument"
    .byte 0
    .asciz "execute store `nope", "command.unknown.argument"
    .byte 0
    .asciz "scoreboard objectives add a `foo", "argument.criteria.invalid"
    .byte 0
    .asciz "scoreboard objectives setdisplay sidebar.team.pink`", "argument.scoreboardDisplaySlot.invalid"
    .byte 0
    .asciz "team modify t color pink`", "argument.color.invalid"
    .byte 0
    .asciz "scoreboard players add a o `-1", "argument.integer.low"
    .byte 0
    .asciz "scoreboard players get @a` o", "argument.entity.toomany"
    .byte 0
    .asciz "scoreboard players operation a o ?? b p", "arguments.operation.invalid"
    .byte 0
    .asciz "team modify t collisionRule `nope", "command.unknown.argument"
    .byte 0
    .asciz "trigger o `nope", "command.unknown.argument"
    .byte 0
    .asciz "tp `@e[", "command.unknown.argument"
    .byte 0
    .asciz "xp `nope", "command.unknown.argument"
    .byte C_HELP
    .asciz "help"
    .byte C_HELP
    .asciz "help give"
    .byte C_HELP
    .asciz "help execute run"
    .byte C_GIVE
    .asciz "give @s stone"
    .byte C_GIVE
    .asciz "give @s minecraft:stone 100000"
    .byte C_GIVE
    .asciz "give @a[distance=..5] diamond 1"
    .byte C_GIVE
    .asciz "give @s stone[]"
    .byte C_GIVE
    .asciz "give @s diamond_sword[damage=5]"
    .byte C_GIVE
    .asciz "give @s stone[minecraft:custom_name=\"x\"]"
    .byte C_GIVE
    .asciz "give @s stone[!damage] 2"
    .byte C_GIVE
    .asciz "give @s diamond_sword[damage=5,max_damage=10]"
    .byte C_GIVE
    .asciz "give @s stone[!damage,!max_damage]"
    .byte C_GIVE
    .asciz "give @s stone[ damage = 5 ]"
    .byte C_GIVE
    .asciz "give @s stone[custom_data={a:1}]"
    .byte C_GIVE
    .asciz "give @s stone[damage=5,]"
    .byte C_GIVE
    .asciz "give @s stone[lore=[\"a\",\"b\"]]"
    .byte C_GIVE
    .asciz "give @s stone[unbreakable={}]"
    .byte 0
    .asciz "give @s minecraft:stone `0", "argument.integer.low"
    .byte 0
    .asciz "effect give @s speed `0", "argument.integer.low"
    .byte 0
    .asciz "effect give @s speed `-1", "argument.integer.low"
    .byte 0
    .asciz "enchant @s sharpness `-1", "argument.integer.low"
    .byte 0
    .asciz "experience set @s `-5", "argument.integer.low"
    .byte 0
    .asciz "clear @s stone `-1", "argument.integer.low"
    .byte 0
    .asciz "effect give @s speed `0x10", "argument.integer.low"
    .byte 0
    .asciz "item replace entity @s hotbar.0 with stone `0", "argument.integer.low"
    .byte 0
    .asciz "particle flame ~ ~ ~ 0 0 0 0 `-1", "argument.integer.low"
    .byte 0
    .asciz "effect give @s speed 1000000 `256", "argument.integer.big"
    .byte 0
    .asciz "effect give @s speed `1000001", "argument.integer.big"
    .byte 0
    .asciz "item replace entity @s hotbar.0 with stone `100", "argument.integer.big"
    .byte 0
    .asciz "effect give @s speed infinite `256", "argument.integer.big"
    .byte 0
    .asciz "enchant @s sharpness `abc", "parsing.int.expected"
    .byte 0
    .asciz "enchant @s sharpness `+", "parsing.int.expected"
    .byte 0
    .asciz "give @s stone `x", "parsing.int.expected"
    .byte 0
    .asciz "setblock `a b c stone", "parsing.int.expected"
    .byte 0
    .asciz "setblock ~ `a ~ stone", "parsing.int.expected"
    .byte 0
    .asciz "setblock `+1 2 3 stone", "parsing.int.expected"
    .byte 0
    .asciz "execute if data entity @s foo[`a]", "parsing.int.expected"
    .byte 0
    .asciz "enchant @s sharpness `1.5", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness `99999999999", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness `--1", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness `-", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness `2147483648", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness `1-1", "parsing.int.invalid"
    .byte 0
    .asciz "setblock `99999999999 0 0 stone", "parsing.int.invalid"
    .byte 0
    .asciz "setblock `- 0 0 stone", "parsing.int.invalid"
    .byte 0
    .asciz "setblock `1.5 2 3 stone", "parsing.int.invalid"
    .byte 0
    .asciz "setblock `.5 1 1 stone", "parsing.int.invalid"
    .byte 0
    .asciz "execute if data entity @s foo[`1.5]", "parsing.int.invalid"
    .byte 0
    .asciz "execute if data entity @s foo[`-]", "parsing.int.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `1.5", "parsing.int.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `1...5", "parsing.int.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `99999999999", "parsing.int.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `1..99999999999", "parsing.int.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `-", "parsing.int.invalid"
    .byte 0
    .asciz "enchant @s sharpness 1`e3", "command.expected.separator"
    .byte 0
    .asciz "enchant @s sharpness 0`x10", "command.expected.separator"
    .byte 0
    .asciz "attribute @s scale base set 1`e", "command.expected.separator"
    .byte 0
    .asciz "attribute @s scale base set 1`,5", "command.expected.separator"
    .byte 0
    .asciz "summon pig 0 0 0`x", "command.expected.separator"
    .byte 0
    .asciz "give @s stone`]", "command.expected.separator"
    .byte 0
    .asciz "give @s stone`{a:1}", "command.expected.separator"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=north]`x", "command.expected.separator"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs`]", "command.expected.separator"
    .byte 0
    .asciz "execute if score @s kills matches 1..5`..6", "command.expected.separator"
    .byte 0
    .asciz "locate biome plains`$", "command.expected.separator"
    .byte 0
    .asciz "setblock 0 0 0 stone{}`x", "command.expected.separator"
    .byte 0
    .asciz "execute if entity @s`run", "command.expected.separator"
    .byte C_ENCHANT
    .asciz "enchant @s sharpness"
    .byte C_ENCHANT
    .asciz "enchant @s minecraft:sharpness 2"
    .byte C_ENCHANT
    .asciz "enchant @e mending 0"
    .byte C_ATTR_BSET
    .asciz "attribute @s scale base set 1"
    .byte C_ATTR_BSET
    .asciz "attribute @s scale base set .5"
    .byte C_ATTR_BSET
    .asciz "attribute @s scale base set 5."
    .byte C_ATTR_BSET
    .asciz "attribute @s minecraft:max_health base set -2.25"
    .byte C_ATTR_GET
    .asciz "attribute @s scale get"
    .byte C_ATTR_GET
    .asciz "attribute @s scale get 2"
    .byte C_ATTR_BGET
    .asciz "attribute @s scale base get 0.1"
    .byte C_ATTR_BRESET
    .asciz "attribute @s scale base reset"
    .byte C_ATTR_MADD
    .asciz "attribute @s scale modifier add a:b 1 add_value"
    .byte C_ATTR_MADD
    .asciz "attribute @s scale modifier add b 1.5 add_multiplied_base"
    .byte C_ATTR_MADD
    .asciz "attribute @s scale modifier add b 1.5 add_multiplied_total"
    .byte C_ATTR_MREM
    .asciz "attribute @s scale modifier remove a:b"
    .byte C_ATTR_MGET
    .asciz "attribute @s scale modifier value get a:b 3"
    .byte 0
    .asciz "attribute @s scale base set `abc", "parsing.double.expected"
    .byte 0
    .asciz "attribute @s scale base set `NaN", "parsing.double.expected"
    .byte 0
    .asciz "attribute @s scale base set `infinity", "parsing.double.expected"
    .byte 0
    .asciz "attribute @s scale base set `+", "parsing.double.expected"
    .byte 0
    .asciz "summon pig `a b c", "parsing.double.expected"
    .byte 0
    .asciz "summon pig ~`a ~ ~", "parsing.double.expected"
    .byte 0
    .asciz "summon pig `NaN 0 0", "parsing.double.expected"
    .byte 0
    .asciz "setblock ~`a ~ ~ stone", "parsing.double.expected"
    .byte 0
    .asciz "setblock ~ ~ ~`x stone", "parsing.double.expected"
    .byte 0
    .asciz "setworldspawn 0 0 0 `a b", "parsing.double.expected"
    .byte 0
    .asciz "setworldspawn 0 0 0 ~ `a", "parsing.double.expected"
    .byte 0
    .asciz "weather rain `abc", "parsing.double.expected"
    .byte 0
    .asciz "weather rain `d", "parsing.double.expected"
    .byte 0
    .asciz "attribute @s scale base set `1.2.3", "parsing.double.invalid"
    .byte 0
    .asciz "attribute @s scale base set `-", "parsing.double.invalid"
    .byte 0
    .asciz "attribute @s scale base set `.", "parsing.double.invalid"
    .byte 0
    .asciz "attribute @s scale base set `--1", "parsing.double.invalid"
    .byte 0
    .asciz "summon pig `1.2.3 0 0", "parsing.double.invalid"
    .byte 0
    .asciz "summon pig ~`- 0 0", "parsing.double.invalid"
    .byte 0
    .asciz "setblock ~`- ~ ~ stone", "parsing.double.invalid"
    .byte 0
    .asciz "weather rain `1.5.5s", "parsing.double.invalid"
    .byte 0
    .asciz "weather rain `.d", "parsing.double.invalid"
    .byte 0
    .asciz "damage @s `-1", "argument.float.low"
    .byte 0
    .asciz "playsound ui.button.click master @s ~ ~ ~ `-1", "argument.float.low"
    .byte 0
    .asciz "time rate `0", "argument.float.low"
    .byte 0
    .asciz "playsound ui.button.click master @s ~ ~ ~ 1 `3", "argument.float.big"
    .byte 0
    .asciz "playsound ui.button.click master @s ~ ~ ~ 1 1 `1.5", "argument.float.big"
    .byte 0
    .asciz "time rate `2000", "argument.float.big"
    .byte 0
    .asciz "damage @s `x", "parsing.float.expected"
    .byte 0
    .asciz "time rate `x", "parsing.float.expected"
    .byte 0
    .asciz "effect give @s speed 1 1 `maybe", "parsing.bool.invalid"
    .byte 0
    .asciz "effect give @s speed 1 1 `TRUE", "parsing.bool.invalid"
    .byte 0
    .asciz "effect give @s speed 1 1 `1", "parsing.bool.invalid"
    .byte 0
    .asciz "effect give @s speed 1 1 `tru", "parsing.bool.invalid"
    .byte 0
    .asciz "gamerule keep_inventory `5", "parsing.bool.invalid"
    .byte 0
    .asciz "gamerule keep_inventory `truee", "parsing.bool.invalid"
    .byte C_GAMERULE
    .asciz "gamerule keep_inventory"
    .byte C_GAMERULE
    .asciz "gamerule keep_inventory true"
    .byte C_GAMERULE
    .asciz "gamerule minecraft:keep_inventory false"
    .byte C_GAMERULE
    .asciz "gamerule max_command_sequence_length 5"
    .byte C_EFF_GIVE
    .asciz "effect give @s minecraft:speed"
    .byte C_EFF_GIVE
    .asciz "effect give @s speed 10 1 true"
    .byte C_EFF_GIVE
    .asciz "effect give @s speed infinite"
    .byte C_EFF_GIVE
    .asciz "effect give @s speed infinite 2 false"
    .byte C_EFF_GIVE
    .asciz "effect give @s speed 1000000 255"
    .byte C_EFF_CLEAR
    .asciz "effect clear"
    .byte C_EFF_CLEAR
    .asciz "effect clear @s"
    .byte C_EFF_CLEAR
    .asciz "effect clear @s speed"
    .byte C_SETBLOCK
    .asciz "setblock 0 64 0 stone"
    .byte C_SETBLOCK
    .asciz "setblock ~ ~ ~ stone"
    .byte C_SETBLOCK
    .asciz "setblock ~1 ~-2 ~3 stone"
    .byte C_SETBLOCK
    .asciz "setblock ^ ^ ^1 stone"
    .byte C_SETBLOCK
    .asciz "setblock ~.5 ~ ~ stone"
    .byte C_SETBLOCK
    .asciz "setblock -1 -2 -3 stone"
    .byte C_SETBLOCK
    .asciz "setblock ~1.5 ~ ~ stone"
    .byte C_SETBLOCK
    .asciz "setblock ^1.5 ^ ^ stone"
    .byte 0
    .asciz "setblock `0 64", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `~ ~", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `1 2", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `^1 ^2", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `1e2 2 3 stone", "argument.pos3d.incomplete"
    .byte 0
    .asciz "summon pig `1 2", "argument.pos3d.incomplete"
    .byte 0
    .asciz "summon pig `1.5 2", "argument.pos3d.incomplete"
    .byte 0
    .asciz "summon pig `1e3 0 0", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `^", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `1x 2 3", "argument.pos3d.incomplete"
    .byte 0
    .asciz "setblock `^ ^ 1 stone", "argument.pos.mixed"
    .byte 0
    .asciz "setblock ~1 `^2 3 stone", "argument.pos.mixed"
    .byte 0
    .asciz "setblock `^ ~ ^ stone", "argument.pos.mixed"
    .byte 0
    .asciz "setblock 1 2 `^ stone", "argument.pos.mixed"
    .byte 0
    .asciz "summon pig `^ ~ ~", "argument.pos.mixed"
    .byte 0
    .asciz "summon pig 1 2 `^", "argument.pos.mixed"
    .byte 0
    .asciz "setworldspawn 0 0 0 `^ ^", "argument.pos.mixed"
    .byte 0
    .asciz "setworldspawn 0 0 0 1 `^", "argument.pos.mixed"
    .byte 0
    .asciz "setblock 1 2 `", "argument.pos.missing.int"
    .byte 0
    .asciz "summon pig 1 2 `", "argument.pos.missing.double"
    .byte 0
    .asciz "setblock ^1 ^2 `", "argument.pos.missing.double"
    .byte 0
    .asciz "setworldspawn 0 0 0 0 `", "argument.pos.missing.double"
    .byte 0
    .asciz "setworldspawn 0 0 0 `0", "argument.rotation.incomplete"
    .byte 0
    .asciz "spawnpoint @s 0 0 0 `90", "argument.rotation.incomplete"
    .byte C_SUMMON
    .asciz "summon pig"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~"
    .byte C_SUMMON
    .asciz "summon pig 1.5 2.5 -3.5"
    .byte C_SUMMON
    .asciz "summon pig ^1 ^ ^-2"
    .byte C_SUMMON
    .asciz "summon pig .5 .5 .5"
    .byte C_SUMMON
    .asciz "summon pig ~0.5 ~ ~"
    .byte C_SUMMON
    .asciz "summon pig -0 0 0"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {NoAI:1b}"
    .byte C_SUMMON
    .asciz "summon minecraft:player"
    .byte C_SUMMON
    .asciz "summon item ~ ~ ~ {Item:{id:\"minecraft:stone\",count:1}}"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn 0 0 0"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn 0 0 0 90 0"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn 0 0 0 90 -45"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn 0 0 0 ~10 ~-5"
    .byte C_WORLDSPAWN
    .asciz "setworldspawn 0 0 0 -180 180"
    .byte C_SPAWNPOINT
    .asciz "spawnpoint"
    .byte C_SPAWNPOINT
    .asciz "spawnpoint @s"
    .byte C_SPAWNPOINT
    .asciz "spawnpoint @s 0 0 0"
    .byte C_SPAWNPOINT
    .asciz "spawnpoint @s ~ ~ ~ ~ ~"
    .byte 0
    .asciz "setworldspawn 0 0 0 1 2 `3", "command.unknown.argument"
    .byte 0
    .asciz "weather rain 1 `s", "command.unknown.argument"
    .byte C_WEATHER
    .asciz "weather clear"
    .byte C_WEATHER
    .asciz "weather rain 10"
    .byte C_WEATHER
    .asciz "weather thunder 5t"
    .byte C_WEATHER
    .asciz "weather clear 1d"
    ; horizon-command/src/tests.rs, and Coordinates.parseXZ in args.rs
    .byte C_WB_SET
    .asciz "worldborder set 100 5s"
    .byte C_WB_ADD
    .asciz "worldborder add -10"
    .byte C_WB_CENTER
    .asciz "worldborder center 5 5"
    .byte C_WB_AMOUNT
    .asciz "worldborder damage amount 1"
    .byte C_WB_WTIME
    .asciz "worldborder warning time 10s"
    .byte C_WB_GET
    .asciz "worldborder get"
    .byte 0
    .asciz "worldborder warning distance `-1", "argument.integer.low"
    .byte 0
    .asciz "worldborder set `59999969", "argument.double.big"
    .byte 0
    .asciz "worldborder center `5", "argument.pos2d.incomplete"
    .byte 0
    .asciz "worldborder center 5 `", "argument.pos.missing.double"
    .byte 0
    .asciz "worldborder center `^5", "argument.pos2d.incomplete"
    .byte 0
    .asciz "worldborder center `^5 5", "argument.pos.mixed"
    .byte 0
    .asciz "worldborder center 5 `^5", "argument.pos.mixed"
    .byte C_WEATHER
    .asciz "weather rain 0.5d"
    .byte C_WEATHER
    .asciz "weather rain 2.5s"
    .byte C_WEATHER
    .asciz "weather rain 0.5t"
    .byte C_WEATHER
    .asciz "weather rain 1.5t"
    .byte 0
    .asciz "weather rain 1x`", "argument.time.invalid_unit"
    .byte 0
    .asciz "weather rain 1e`", "argument.time.invalid_unit"
    .byte 0
    .asciz "weather rain 1e2`", "argument.time.invalid_unit"
    .byte 0
    .asciz "weather rain 1D`", "argument.time.invalid_unit"
    .byte 0
    .asciz "weather rain -1`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "weather rain -1t`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "weather rain 0.4t`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "weather rain 0`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "weather rain 0d`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "title @a times -1`", "argument.time.tick_count_too_low"
    .byte 0
    .asciz "weather rain 99999999999`", "argument.time.tick_count_too_high"
    .byte 0
    .asciz "weather rain 2147483648`", "argument.time.tick_count_too_high"
    .byte 0
    .asciz "weather rain 100000d`", "argument.time.tick_count_too_high"
    .byte C_TIME_SET
    .asciz "time set 1000"
    .byte C_TIME_SET
    .asciz "time set 1d"
    .byte C_TIME_SET
    .asciz "time set 1s"
    .byte C_TIME_SET
    .asciz "time of overworld set 5"
    .byte C_TIME_MARK
    .asciz "time set day"
    .byte C_TIME_MARK
    .asciz "time set noon"
    .byte C_TIME_MARK
    .asciz "time set minecraft:day"
    .byte C_TIME_ADD
    .asciz "time add 1"
    .byte C_TIME_ADD
    .asciz "time add 1d"
    .byte C_TIME_ADD
    .asciz "time add -5"
    .byte C_TIME_PAUSE
    .asciz "time pause"
    .byte C_TIME_PAUSE
    .asciz "time of minecraft:the_end pause"
    .byte C_TIME_RESUME
    .asciz "time resume"
    .byte C_TIME_RATE
    .asciz "time rate 2.5"
    .byte C_TIME_QTIME
    .asciz "time query time"
    .byte C_TIME_QLINE
    .asciz "time query day"
    .byte C_TIME_QREP
    .asciz "time query day repetition"
    .byte C_TIME_QGAME
    .asciz "time query gametime"
    .byte 0
    .asciz "summon minecraft:nope`", "argument.resource.not_found"
    .byte 0
    .asciz "enchant @s nope`", "argument.resource.not_found"
    .byte 0
    .asciz "effect give @s nope`", "argument.resource.not_found"
    .byte 0
    .asciz "effect clear @s nope`", "argument.resource.not_found"
    .byte 0
    .asciz "locate biome minecraft:nope`", "argument.resource.not_found"
    .byte 0
    .asciz "locate structure nope`", "argument.resource.not_found"
    .byte 0
    .asciz "damage @s 1 nope`", "argument.resource.not_found"
    .byte 0
    .asciz "attribute @s nope` get", "argument.resource.not_found"
    .byte 0
    .asciz "summon `Pig", "argument.resource.not_found"
    .byte 0
    .asciz "time query daytime`", "argument.resource.not_found"
    .byte 0
    .asciz "time of nope` pause", "argument.resource.not_found"
    .byte 0
    .asciz "locate poi nope`", "argument.resource.not_found"
    .byte 0
    .asciz "execute summon nope` run say x", "argument.resource.not_found"
    .byte 0
    .asciz "locate structure #minecraft:nope`", "argument.resource_tag.not_found"
    .byte 0
    .asciz "effect clear @s #nope`", "argument.resource_tag.not_found"
    .byte 0
    .asciz "locate biome #`", "argument.resource_tag.not_found"
    .byte 0
    .asciz "summon `a:b:c", "argument.id.invalid"
    .byte 0
    .asciz "playsound `a:b:c", "argument.id.invalid"
    .byte 0
    .asciz "locate structure `a:b:c", "argument.id.invalid"
    .byte C_LOC_STRUCT
    .asciz "locate structure minecraft:village_plains"
    .byte C_LOC_STRUCT
    .asciz "locate structure #minecraft:village"
    .byte C_LOC_BIOME
    .asciz "locate biome plains"
    .byte C_LOC_BIOME
    .asciz "locate biome #minecraft:is_ocean"
    .byte C_LOC_POI
    .asciz "locate poi minecraft:home"
    .byte C_DAMAGE
    .asciz "damage @s 1"
    .byte C_DAMAGE
    .asciz "damage @s 2.5 fall"
    .byte C_DAMAGE
    .asciz "damage @s 1 minecraft:magic at 0 0 0"
    .byte C_DAMAGE
    .asciz "damage @s 1 fall by @p"
    .byte C_DAMAGE
    .asciz "damage @s 1 fall by @p from @s"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 minecraft:stone"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[facing=north]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[facing=north,half=top]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 chest{Items:[]}"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 stone{}"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[ ]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[ facing = north ]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 chest[facing=west]{Items:[]}"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[waterlogged=true]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[facing=north,]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 sculk_sensor[power=3]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 cake[bites=0]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 cake[bites=\"1\"]"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 stone destroy"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 stone keep"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 stone replace"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 stone strict"
    .byte C_SETBLOCK
    .asciz "setblock 0 0 0 oak_stairs[facing=north]{a:1}"
    .byte 0
    .asciz "setblock 0 0 0 `minecraft:nope", "argument.block.id.invalid"
    .byte 0
    .asciz "setblock 0 0 0 `Minecraft:stone", "argument.block.id.invalid"
    .byte 0
    .asciz "setblock 0 0 0 `!", "argument.block.id.invalid"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[`", "argument.block.property.unclosed"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=north`", "argument.block.property.unclosed"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=north `half=top]", "argument.block.property.unclosed"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=north`}", "argument.block.property.unclosed"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=`up]", "argument.block.property.invalid"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=`]", "argument.block.property.invalid"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=`North]", "argument.block.property.invalid"
    .byte 0
    .asciz "setblock 0 0 0 cake[bites=`99]", "argument.block.property.invalid"
    .byte 0
    .asciz "setblock 0 0 0 cake[bites=`x]", "argument.block.property.invalid"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[`nope=1]", "argument.block.property.unknown"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[`=north]", "argument.block.property.unknown"
    .byte 0
    .asciz "setblock 0 0 0 stone[`a=b]", "argument.block.property.unknown"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing`]", "argument.block.property.novalue"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing `]", "argument.block.property.novalue"
    .byte 0
    .asciz "setblock 0 0 0 oak_stairs[facing=north,`facing=south]", "argument.block.property.duplicate"
    .byte 0
    .asciz "setblock 0 0 0 `#minecraft:logs", "argument.block.tag.disallowed"
    .byte 0
    .asciz "setblock 0 0 0 chest{`", "argument.literal.incorrect"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone outline"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone hollow"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone destroy"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone strict"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone keep"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace dirt"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace dirt hollow"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=y]"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #minecraft:logs"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #logs{}"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[nope=1]"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=] destroy"
    .byte C_FILL
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=q]"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace `#nope", "arguments.block.tag.unknown"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace `#", "arguments.block.tag.unknown"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[`", "argument.block.property.unclosed"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=`y", "argument.block.property.unclosed"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=y `b]", "argument.block.property.unclosed"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[`axis]", "argument.block.property.novalue"
    .byte 0
    .asciz "fill 0 0 0 1 1 1 stone replace #logs[axis=y,`axis=x]", "argument.block.property.duplicate"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2 replace move"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2 masked force"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2 filtered stone normal"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2 strict"
    .byte C_CLONE
    .asciz "clone 0 0 0 1 1 1 2 2 2 strict masked move"
    .byte C_CLONE
    .asciz "clone from minecraft:overworld 0 0 0 1 1 1 to minecraft:the_nether 2 2 2"
    .byte 0
    .asciz "give @s `nope", "argument.item.id.invalid"
    .byte 0
    .asciz "give @s `minecraft:nope", "argument.item.id.invalid"
    .byte 0
    .asciz "give @s `#minecraft:logs", "argument.item.id.invalid"
    .byte 0
    .asciz "give @s `*", "argument.item.id.invalid"
    .byte 0
    .asciz "give @s `Minecraft:stone", "argument.item.id.invalid"
    .byte 0
    .asciz "give @s stone[`", "parsing.expected"
    .byte 0
    .asciz "give @s stone[damage`]", "parsing.expected"
    .byte 0
    .asciz "give @s stone[damage=5`", "parsing.expected"
    .byte 0
    .asciz "give @s stone[!damage`=5]", "parsing.expected"
    .byte 0
    .asciz "give @s stone[damage=5`}", "parsing.expected"
    .byte 0
    .asciz "give @s stone[`nope=1]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[!`nope]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[`=5]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[!`]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[ `]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[`unknown:thing=1]", "arguments.item.component.unknown"
    .byte 0
    .asciz "give @s stone[damage=5,damage=6]", "arguments.item.component.repeated"
    .byte 0
    .asciz "give @s stone[damage=5,!damage]", "arguments.item.component.repeated"
    .byte 0
    .asciz "give @s stone[damage=5,`", "arguments.item.component.expected"
    .byte 0
    .asciz "give @s stone[!`", "arguments.item.component.expected"
    .byte C_CLEAR
    .asciz "clear"
    .byte C_CLEAR
    .asciz "clear @s"
    .byte C_CLEAR
    .asciz "clear @s stone"
    .byte C_CLEAR
    .asciz "clear @s *"
    .byte C_CLEAR
    .asciz "clear @s #planks"
    .byte C_CLEAR
    .asciz "clear @s stone 0"
    .byte C_CLEAR
    .asciz "clear @s stone 5"
    .byte C_CLEAR
    .asciz "clear @s stone[damage=5]"
    .byte C_CLEAR
    .asciz "clear @s stone[!damage] 3"
    .byte C_CLEAR
    .asciz "clear @s stone[count=1]"
    .byte C_CLEAR
    .asciz "clear @s stone[count~1]"
    .byte C_CLEAR
    .asciz "clear @s stone[count~{min:1}]"
    .byte C_CLEAR
    .asciz "clear @s stone[damage|max_damage=5]"
    .byte C_CLEAR
    .asciz "clear @s *[damage=5]"
    .byte C_CLEAR
    .asciz "clear @s #minecraft:planks[damage=5]"
    .byte C_CLEAR
    .asciz "clear @s stone[damage=1,count=2]"
    .byte C_CLEAR
    .asciz "clear @s stone[custom_data~{a:1}]"
    .byte C_CLEAR
    .asciz "clear @s stone[max_damage~{}]"
    .byte C_ITEM
    .asciz "item replace entity @s weapon.mainhand with stone"
    .byte C_ITEM
    .asciz "item replace entity @s hotbar.0 with stone[damage=1] 3"
    .byte C_ITEM
    .asciz "item replace block 0 0 0 container.0 from entity @s weapon.offhand"
    .byte C_ITEM
    .asciz "item replace entity @s armor.head from block 0 0 0 container.53 a:b"
    .byte C_ITEM
    .asciz "item fill entity @s hotbar.* with stone"
    .byte C_ITEM
    .asciz "item override block ~ ~ ~ container.1 with diamond 64"
    .byte C_ITEM_MOD
    .asciz "item modify entity @s weapon.mainhand a:b"
    .byte C_ITEM_MOD
    .asciz "item modify block 0 0 0 container.0 a:b"
    .byte 0
    .asciz "item modify entity @s weapon.mainhand nope`", "argument.resource_or_id.no_such_element"
    .byte 0
    .asciz "loot give @s loot nope`", "argument.resource_or_id.no_such_element"
    .byte 0
    .asciz "item replace entity @s nope` with stone", "argument.resource_or_id.no_such_element"
    .byte C_LOOT_LOOT
    .asciz "loot give @s loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot insert 0 0 0 loot minecraft:chests/simple_dungeon"
    .byte C_LOOT_LOOT
    .asciz "loot spawn ~ ~ ~ loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s container.0 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s weapon.mainhand loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s weapon.offhand loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s armor.head loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s armor.feet loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s hotbar.8 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s enderchest.26 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s horse.chest loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s horse.14 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s mob.inventory.7 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s player.cursor loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s contents loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s inventory.5 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s saddle loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s player.crafting.0 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s container.53 loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s weapon loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s armor.body loot chests/x"
    .byte C_LOOT_LOOT
    .asciz "loot replace entity @s hotbar.0 5 loot chests/x"
    .byte C_LOOT_KILL
    .asciz "loot give @s kill @p"
    .byte C_LOOT_MINE
    .asciz "loot give @s mine 0 0 0"
    .byte C_LOOT_MINE
    .asciz "loot give @s mine 0 0 0 mainhand"
    .byte C_LOOT_MINE
    .asciz "loot give @s mine 0 0 0 diamond_sword[damage=1]"
    .byte C_LOOT_FISH
    .asciz "loot give @s fish gameplay/fishing 0 0 0"
    .byte C_LOOT_FISH
    .asciz "loot replace block 0 0 0 container.0 3 fish gameplay/fishing 0 0 0 offhand"
    .byte 0
    .asciz "loot replace entity @s container.54` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s nope` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s container.a` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s armor.` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s hotbar.9` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s container.-1` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s container` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s container.0.0` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s weapon.` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s armor.nope` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s enderchest.27` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s villager.0` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s horse.chest.4` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s horse.15` loot chests/x", "slot.unknown"
    .byte 0
    .asciz "loot replace entity @s container.*` loot chests/x", "slot.only_single_allowed"
    .byte 0
    .asciz "loot replace entity @s hotbar.*` loot chests/x", "slot.only_single_allowed"
    .byte 0
    .asciz "loot replace entity @s armor.*` loot chests/x", "slot.only_single_allowed"
    .byte C_SAY
    .asciz "say hello"
    .byte C_SAY
    .asciz "say @a"
    .byte C_SAY
    .asciz "say two  spaces"
    .byte C_SAY
    .asciz "say @a hello @p"
    .byte C_SAY
    .asciz "say hi @e[type=pig] there"
    .byte C_SAY
    .asciz "say hello world @"
    .byte C_SAY
    .asciz "say @x hello"
    .byte C_SAY
    .asciz "say @a[x=1]"
    .byte C_SAY
    .asciz "execute as @a at @s run say hi"
    .byte C_SAY
    .asciz "execute if entity @s run say x"
    .byte C_SAY
    .asciz "execute store result score @s kills run say x"
    .byte C_OBJ_LIST
    .asciz "scoreboard objectives list"
    .byte C_OBJ_NAME
    .asciz "scoreboard objectives modify a displayname {text:\"x\"}"
    .byte C_OBJ_RENDER
    .asciz "scoreboard objectives modify a rendertype hearts"
    .byte C_OBJ_AUTO
    .asciz "scoreboard objectives modify a displayautoupdate true"
    .byte C_OBJ_FORMAT
    .asciz "scoreboard objectives modify a numberformat"
    .byte C_OBJ_FORMAT
    .asciz "scoreboard objectives modify a numberformat styled {color:\"red\"}"
    .byte C_OBJ_REMOVE
    .asciz "scoreboard objectives remove a"
    .byte C_OBJ_SLOT
    .asciz "scoreboard objectives setdisplay sidebar.team.dark_red a"
    .byte C_OBJ_SLOT
    .asciz "scoreboard objectives setdisplay list"
    .byte C_SC_LIST
    .asciz "scoreboard players list"
    .byte C_SC_LIST
    .asciz "scoreboard players list *"
    .byte C_SC_SET
    .asciz "scoreboard players set #a.b=c o -2147483648"
    .byte C_SC_ADD
    .asciz "scoreboard players add @a o 0"
    .byte C_SC_REMOVE
    .asciz "scoreboard players remove * o 5"
    .byte C_SC_GET
    .asciz "scoreboard players get @s o"
    .byte C_SC_RESET
    .asciz "scoreboard players reset *"
    .byte C_SC_RESET
    .asciz "scoreboard players reset * o"
    .byte C_SC_ENABLE
    .asciz "scoreboard players enable @a o"
    .byte C_SC_NAME
    .asciz "scoreboard players display name x o"
    .byte C_SC_NAME
    .asciz "scoreboard players display name x o \"n\""
    .byte C_SC_FORMAT
    .asciz "scoreboard players display numberformat x o fixed \"n\""
    .byte C_SC_OP
    .asciz "scoreboard players operation a o >< b p"
    .byte C_TM_LIST
    .asciz "team list"
    .byte C_TM_LIST
    .asciz "team list t"
    .byte C_TM_ADD
    .asciz "team add t {text:\"T\"}"
    .byte C_TM_REMOVE
    .asciz "team remove t"
    .byte C_TM_EMPTY
    .asciz "team empty t"
    .byte C_TM_JOIN
    .asciz "team join t"
    .byte C_TM_JOIN
    .asciz "team join t @a"
    .byte C_TM_LEAVE
    .asciz "team leave *"
    .byte C_TM_NAME
    .asciz "team modify t displayName \"x\""
    .byte C_TM_COLOR
    .asciz "team modify t color reset"
    .byte C_TM_COLOR
    .asciz "team modify t color light_purple"
    .byte C_TM_FIRE
    .asciz "team modify t friendlyFire false"
    .byte C_TM_SEE
    .asciz "team modify t seeFriendlyInvisibles true"
    .byte C_TM_VIS
    .asciz "team modify t nametagVisibility hideForOwnTeam"
    .byte C_TM_DVIS
    .asciz "team modify t deathMessageVisibility never"
    .byte C_TM_COLL
    .asciz "team modify t collisionRule pushOtherTeams"
    .byte C_TM_PREFIX
    .asciz "team modify t prefix \"[\""
    .byte C_TM_SUFFIX
    .asciz "team modify t suffix \"]\""
    .byte C_TRIGGER
    .asciz "trigger o"
    .byte C_TRIGGER
    .asciz "trigger o add -3"
    .byte C_TRIGGER
    .asciz "trigger o set 3"
    .byte C_RECIPE
    .asciz "recipe give @s *"
    .byte C_RECIPE
    .asciz "recipe take @a stick"
    .byte C_ADVANCE
    .asciz "advancement grant @s only story/root"
    .byte C_ADVANCE
    .asciz "advancement revoke @a only a:b two words"
    .byte C_ADVANCE
    .asciz "advancement grant @s through story/root"
    .byte C_ADVANCE
    .asciz "advancement revoke @s everything"
    .byte C_SAY
    .asciz "execute positioned ~ ~ ~ rotated ~ ~ run say x"
    .byte C_SAY
    .asciz "execute if score @s kills matches 1..5 run say x"
    .byte C_SAY
    .asciz "execute if score @s kills <= Player kills run say x"
    .byte C_SAY
    .asciz "execute if score @s kills = * kills run say x"
    .byte C_SAY
    .asciz "execute if block ~ ~ ~ minecraft:stone run say x"
    .byte C_SAY
    .asciz "execute if data entity @s {a:1} run say x"
    .byte C_SAY
    .asciz "execute if predicate a:b run say x"
    .byte C_SAY
    .asciz "execute summon minecraft:pig run say x"
    .byte C_SAY
    .asciz "execute on vehicle run say x"
    .byte C_SAY
    .asciz "execute on passengers run say x"
    .byte C_SAY
    .asciz "execute on origin run say x"
    .byte C_SAY
    .asciz "execute align xyz run say x"
    .byte C_SAY
    .asciz "execute align zx run say x"
    .byte C_SAY
    .asciz "execute anchored eyes run say x"
    .byte C_SAY
    .asciz "execute in minecraft:the_nether run say x"
    .byte C_SAY
    .asciz "execute in nope run say x"
    .byte C_SAY
    .asciz "execute facing 1 2 3 run say x"
    .byte C_SAY
    .asciz "execute facing entity @s eyes run say x"
    .byte C_SAY
    .asciz "execute rotated as @s run say x"
    .byte C_SAY
    .asciz "execute positioned over world_surface run say x"
    .byte C_SAY
    .asciz "execute positioned as @s run say x"
    .byte C_SAY
    .asciz "execute store success storage a:b c int 1.0 run say x"
    .byte C_SAY
    .asciz "execute store result bossbar a:b value run say x"
    .byte C_SAY
    .asciz "execute store result entity @s Health float 1 run say x"
    .byte C_SAY
    .asciz "execute store result block 0 0 0 a byte 2 run say x"
    .byte C_SAY
    .asciz "execute if biome ~ ~ ~ minecraft:plains run say x"
    .byte C_SAY
    .asciz "execute if loaded ~ ~ ~ run say x"
    .byte C_SAY
    .asciz "execute if items entity @s weapon.mainhand minecraft:stone run say x"
    .byte C_SAY
    .asciz "execute if function foo:bar run say x"
    .byte C_SAY
    .asciz "execute if function #foo:bar run say x"
    .byte C_SAY
    .asciz "execute if stopwatch foo:bar 1.. run say x"
    .byte C_SAY
    .asciz "execute if blocks 0 0 0 1 1 1 2 2 2 all run say x"
    .byte C_SAY
    .asciz "execute if blocks 0 0 0 1 1 1 2 2 2 masked run say x"
    .byte C_SAY
    .asciz "execute if slots entity @s hotbar.* run say x"
    .byte C_SAY
    .asciz "execute run execute run say x"
    .byte C_EXECUTE
    .asciz "execute if entity @s"
    .byte C_EXECUTE
    .asciz "execute unless dimension minecraft:overworld"
    .byte C_EXECUTE
    .asciz "execute if block 0 0 0 #logs"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches 1"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches 1.."
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches ..5"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches 0..0"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches -5..-1"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches 5..5"
    .byte C_EXECUTE
    .asciz "execute if score @s kills matches 0"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo.bar"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo[0]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo[]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo[{a:1}]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s {a:1}"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo{a:1}"
    .byte C_EXECUTE
    .asciz "execute if data entity @s \"quoted key\".x"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a.b[2].c"
    .byte C_EXECUTE
    .asciz "execute if data entity @s [0]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s foo[-1]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a[0][1]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a[0].b"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a{b:1}.c"
    .byte C_EXECUTE
    .asciz "execute if data entity @s 'a b'"
    .byte C_EXECUTE
    .asciz "execute if data entity @s {}"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a[{}]"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a."
    .byte C_EXECUTE
    .asciz "execute if data entity @s Items[{Slot:0b}].id"
    .byte C_EXECUTE
    .asciz "execute if data entity @s _x"
    .byte C_EXECUTE
    .asciz "execute if data entity @s 1a"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a:b"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a/b"
    .byte C_EXECUTE
    .asciz "execute if data entity @s a+b"
    .byte C_EXECUTE
    .asciz "execute if data entity @s é"
    .byte C_TPS_LOC
    .asciz "tp @s 1 2 3"
    .byte C_TPS_LOC
    .asciz "tp @e[type=pig] ~ ~ ~"
    .byte C_TPS_LOC
    .asciz "tp @s 1 2 3 90 0"
    .byte C_TPS_LOC
    .asciz "tp @s ~ ~ ~ facing 0 0 0"
    .byte C_TPS_LOC
    .asciz "tp @s ~ ~ ~ facing entity @p eyes"
    .byte C_TPS_LOC
    .asciz "teleport @s ~ ~ ~ facing entity @p feet"
    .byte C_TPS_LOC
    .asciz "execute as @a at @s run tp @s 0 0 0"
    .byte C_TP_LOC
    .asciz "tp 1 2 3"
    .byte C_TP_LOC
    .asciz "teleport ~ ~10 ~"
    .byte C_TP_DEST
    .asciz "tp @s"
    .byte C_TP_DEST
    .asciz "tp Player"
    .byte C_TPS_DEST
    .asciz "tp @e @s"
    .byte C_TPS_DEST
    .asciz "tp @a Player"
    .byte 0
    .asciz "execute anchored `head run say x", "argument.anchor.invalid"
    .byte 0
    .asciz "execute anchored `Eyes run say x", "argument.anchor.invalid"
    .byte 0
    .asciz "execute facing entity @s `x", "argument.anchor.invalid"
    .byte 0
    .asciz "execute align xx` run say x", "arguments.swizzle.invalid"
    .byte 0
    .asciz "execute align q` run say x", "arguments.swizzle.invalid"
    .byte 0
    .asciz "execute align xyzx` run say x", "arguments.swizzle.invalid"
    .byte 0
    .asciz "execute align X` run say x", "arguments.swizzle.invalid"
    .byte 0
    .asciz "execute positioned as @s `x", "command.unknown.argument"
    .byte 0
    .asciz "execute positioned over surface` run say x", "argument.enum.invalid"
    .byte 0
    .asciz "execute positioned over WORLD_SURFACE` run say x", "argument.enum.invalid"
    .byte 0
    .asciz "execute if score @s kills matches `..", "argument.range.empty"
    .byte 0
    .asciz "execute if score @s kills matches `a", "argument.range.empty"
    .byte 0
    .asciz "execute if score @s kills matches `5..1", "argument.range.swapped"
    .byte 0
    .asciz "execute if stopwatch a `2..1", "argument.range.swapped"
    .byte 0
    .asciz "execute if data entity @s `.", "arguments.nbtpath.node.invalid"
    .byte 0
    .asciz "execute if data entity @s foo.`.bar", "arguments.nbtpath.node.invalid"
    .byte 0
    .asciz "execute if data entity @s {a:1}`{b:2}", "arguments.nbtpath.node.invalid"
    .byte 0
    .asciz "execute if data entity @s a.`{b:1}", "arguments.nbtpath.node.invalid"
    .byte 0
    .asciz "execute if data entity @s foo.`]", "arguments.nbtpath.node.invalid"
    .byte 0
    .asciz "execute if data entity @s []`foo", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s foo[0`", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s foo`]", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s [{a:1}]`x", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s foo[{a:1}`", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s foo`\"bar\"", "parsing.expected"
    .byte 0
    .asciz "execute if data entity @s \"foo`", "parsing.quote.expected.end"
    .byte 0
    .asciz "execute if data entity @s foo.\"bar`", "parsing.quote.expected.end"
    .byte 0
    .asciz "execute if data entity @s a{`", "argument.literal.incorrect"
    .byte 0
    .asciz "execute as @a run gamemode nope`", "argument.gamemode.invalid"
    .byte 0
    .asciz "execute if entity @s run gamemode x`", "argument.gamemode.invalid"
    .byte 0
    .asciz "`execute store result entity @e Health int 1 run say x", "argument.entity.toomany"
    .byte 0
    .asciz "say @e[`", "argument.entity.options.unterminated"
    .byte 0
    .asciz "say hi @e[type=pig`", "argument.entity.options.unterminated"
    .byte 0
    .asciz "say @e[type=`nope]", "argument.entity.options.type.invalid"
    .byte 0
    .asciz "say @a[limit=`0] hi", "argument.entity.options.limit.toosmall"
    .byte C_ME
    .asciz "me waves"
    .byte C_MSG
    .asciz "msg @a hello"
    .byte C_MSG
    .asciz "tell @a hello"
    .byte C_MSG
    .asciz "w Player hello there"
    .byte C_TEAMMSG
    .asciz "teammsg hello"
    .byte C_TEAMMSG
    .asciz "tm hello"
    .byte C_TELLRAW
    .asciz "tellraw @a {\"text\":\"x\"}"
    .byte C_TELLRAW
    .asciz "tellraw @a \"x\""
    .byte C_TELLRAW
    .asciz "tellraw @a {text:\"a\",extra:[\"b\",{text:\"c\"}]}"
    .byte C_TITLE
    .asciz "title @a title {\"text\":\"x\"}"
    .byte C_TITLE
    .asciz "title @a subtitle \"x\""
    .byte C_TITLE
    .asciz "title @a actionbar \"x\""
    .byte C_TITLE
    .asciz "title @a times 1 2 3"
    .byte C_TITLE
    .asciz "title @a times 1s 2s 3s"
    .byte C_TITLE
    .asciz "title @a clear"
    .byte C_TITLE
    .asciz "title @a reset"
    .byte C_LIST
    .asciz "list"
    .byte C_LIST
    .asciz "list uuids"
    .byte C_SEED
    .asciz "seed"
    .byte C_VERSION
    .asciz "version"
    .byte C_DEFMODE
    .asciz "defaultgamemode survival"
    .byte C_DIFFICULTY
    .asciz "difficulty"
    .byte C_DIFFICULTY
    .asciz "difficulty hard"
    .byte C_DIFFICULTY
    .asciz "difficulty peaceful"
    .byte C_XP
    .asciz "experience add @s 5"
    .byte C_XP
    .asciz "experience add @s 5 levels"
    .byte C_XP
    .asciz "experience add @s -5 points"
    .byte C_XP
    .asciz "experience set @s 5 levels"
    .byte C_XP
    .asciz "experience query @s levels"
    .byte C_XP
    .asciz "xp add @s 1"
    .byte C_PLAYSOUND
    .asciz "playsound ui.button.click"
    .byte C_PLAYSOUND
    .asciz "playsound foo:bar"
    .byte C_PLAYSOUND
    .asciz "playsound a master"
    .byte C_PLAYSOUND
    .asciz "playsound a voice @a"
    .byte C_PLAYSOUND
    .asciz "playsound a ui @a ~ ~ ~ 1 2 1"
    .byte C_STOPSOUND
    .asciz "stopsound @a"
    .byte C_STOPSOUND
    .asciz "stopsound @a * a:b"
    .byte C_STOPSOUND
    .asciz "stopsound @a music"
    .byte C_STOPSOUND
    .asciz "stopsound @a hostile entity.pig.ambient"
    .byte C_PARTICLE
    .asciz "particle flame"
    .byte C_PARTICLE
    .asciz "particle minecraft:flame ~ ~ ~"
    .byte C_PARTICLE
    .asciz "particle flame 0 0 0 1 1 1 0.5 10"
    .byte C_PARTICLE
    .asciz "particle flame 0 0 0 1 1 1 0 10 force"
    .byte C_PARTICLE
    .asciz "particle flame 0 0 0 1 1 1 0 10 normal @a"
    .byte C_PARTICLE
    .asciz "particle dust{color:[1.0,0.0,0.0],scale:1.0}"
    .byte 0
    .asciz "particle nope`", "particle.notFound"
    .byte 0
    .asciz "particle minecraft:` ~ ~ ~", "particle.notFound"
    .byte C_TAG_ADD
    .asciz "tag @e add a"
    .byte C_TAG_REMOVE
    .asciz "tag @s remove a.b-c"
    .byte C_TAG_LIST
    .asciz "tag @s list"
    .byte 0
    .asciz "kill \"é😀`", "parsing.quote.expected.end"
    .byte 0
    .asciz "kill \"😀😀abcdef`", "parsing.quote.expected.end"
    .byte 0
    .asciz "kill \"é\" `x", "command.unknown.argument"
    .byte 0
    .asciz "summon pig ~ ~ ~ {`", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {a:x`", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {a:99999999999`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {\"\":1`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {a:1.2`.3}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {a:--1`}", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [`", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [1`", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;1`.5]", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:'\\`q'}", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;`,]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I; `,]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;1,`,2]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;`foo]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;`.]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;+ `,]", "argument.literal.incorrect"
    .byte 0
    .asciz "tellraw @a [I;- `,]", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:[I;`,]}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {a:0x`}", "snbt.parser.expected_hex_numeral"
    .byte 0
    .asciz "tellraw @a [I;0x`]", "snbt.parser.expected_hex_numeral"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:'\\u`12'}", "snbt.parser.expected_hex_escape"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:'abc`", "snbt.parser.invalid_string_contents"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:128b`}", "snbt.parser.number_parse_failure"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:65536us`}", "snbt.parser.number_parse_failure"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:0xffsb`}", "snbt.parser.number_parse_failure"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:-0xff`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:1e400`}", "snbt.parser.infinity_not_allowed"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:01`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:[B;1s`]}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:[I;1L`]}", "snbt.parser.invalid_array_element_type"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:'\\U00110000`'}", "snbt.parser.invalid_codepoint"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:'\\u`123'}", "snbt.parser.expected_hex_escape"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:bool('true')`}", "snbt.parser.expected_number_or_boolean"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:uuid('invalid')`}", "snbt.parser.expected_string_uuid"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:unknown(1)`}", "snbt.parser.no_such_operation"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:{'':1`}}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:[1`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:{a`}", "argument.literal.incorrect"
    .byte 0
    .asciz "summon pig ~ ~ ~ {v:300b`}", "snbt.parser.number_parse_failure"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1b,b:\"x\",c:[1,2,3]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:{b:{c:1}}}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {\"quoted key\":1}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {'single':1}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[I;1,2,3]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[B;1b,2b]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[L;1L,2L]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1.5f,b:2d,c:3L,d:4s}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1,}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ { a : 1 }"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:true,b:false}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1.5e3}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:0x10}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:0b101}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:-1b}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:+1}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:\"\\n\"}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[[1],[2]]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1_000}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:bare}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:.5}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:5.}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:1,a:2}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:[I;]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {a:\"\\u00e9\"}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {v:[I;+1,-2,]}"
    .byte C_SUMMON
    .asciz "summon pig ~ ~ ~ {byte:0xffub,short:65535us,int:0xffffffff,long:0xffffffffffffffffL,signed:-0x80sb,binary:0b1111,float:1 . 25 f,array:[I;1b,2s,3],flags:[TRUE,FALSE,bool(256)],uuid:uuid('1-1-1-1-1')}"
    .byte 255

.section __TEXT,__const
; suggestions: text up to the caret with ` where they start, then all of them in order
Lsugg:
    .asciz "`gam", "gamemode|gamerule"
    .asciz "/`gam", "gamemode|gamerule"
    .asciz "gamemode `", "adventure|creative|spectator|survival"
    .asciz "worldborder center `", "~|~ ~"
    .asciz "worldborder center `5 ", "5 ~"
    .asciz "worldborder center `^", "^ ^"
    .asciz "worldborder `", "add|center|damage|get|set|warning"
    .asciz "gamemode `s", "spectator|survival"
    .asciz "give @s `dia", "minecraft:diamond|minecraft:diamond_sword"
    .asciz "give @s `sword", "minecraft:diamond_sword"
    .asciz "kill `@", "@a|@e|@n|@p|@r|@s"
    .asciz "kill @e`", "["
    .asciz "kill @e[`ty", "type="
    .asciz "kill @e[type=pig`", ",|]"
    .asciz "kill @e[`", "advancements=|distance=|dx=|dy=|dz=|gamemode=|level=|limit=|name=|nbt=|predicate=|scores=|sort=|tag=|team=|type=|x=|x_rotation=|y=|y_rotation=|z="
    .asciz "kill @s[x=1,`", "advancements=|distance=|dx=|dy=|dz=|gamemode=|level=|name=|nbt=|predicate=|scores=|tag=|team=|type=|x_rotation=|y=|y_rotation=|z="
    .asciz "kill @e[sort=`", "arbitrary|furthest|nearest|random"
    .asciz "setblock 0 0 0 oak_stairs[`fa", "facing="
    .asciz "setblock 0 0 0 oak_stairs[facing=`n", "east|north|south|west"
    .asciz "setblock 0 0 0 oak_stairs[facing=`", "east|north|south|west"
    .asciz "setblock 0 0 0 oak_stairs[facing=north`", ",|]"
    .asciz "setblock 0 0 0 `oak", "minecraft:oak_log|minecraft:oak_stairs"
    .asciz "setblock 0 0 0 cake[bites=`", "0|1|2|3"
    .asciz "tp `", "@a|@e|@n|@p|@r|@s|Player|~|~ ~|~ ~ ~"
    .asciz "summon pig `~ ", "~ ~|~ ~ ~"
    .asciz "summon pig `^", "^ ^|^ ^ ^"
    .asciz "tp @s ~ ~ ~ `", ""
    .asciz "time set 5`", "d|s|t"
    .asciz "scoreboard objectives setdisplay `si", "sidebar|sidebar.team.aqua|sidebar.team.black|sidebar.team.blue|sidebar.team.dark_aqua|sidebar.team.dark_blue|sidebar.team.dark_gray|sidebar.team.dark_green|sidebar.team.dark_purple|sidebar.team.dark_red|sidebar.team.gold|sidebar.team.gray|sidebar.team.green|sidebar.team.light_purple|sidebar.team.red|sidebar.team.white|sidebar.team.yellow"
    .asciz "team modify t color `", "aqua|black|blue|dark_aqua|dark_blue|dark_gray|dark_green|dark_purple|dark_red|gold|gray|green|light_purple|red|reset|white|yellow"
    .asciz "team modify t `", "collisionRule|color|deathMessageVisibility|displayName|friendlyFire|nametagVisibility|prefix|seeFriendlyInvisibles|suffix"
    .asciz "scoreboard players operation a o `", "%=|*=|+=|-=|/=|<|=|>|><"
    .asciz "trigger o `", "add|set"
    .asciz "locate biome `#", "#minecraft:is_ocean"
    .asciz "locate biome `pl", "minecraft:plains"
    .asciz "place `", "feature|jigsaw|structure|template"
    .asciz "place template x 1 2 3 `", "180|clockwise_90|counterclockwise_90|none"
    .asciz "place template x 1 2 3 none `", "front_back|left_right|none"
    .asciz "place feature `", "minecraft:oak"
    .asciz "place structure `", "minecraft:mineshaft|minecraft:village_plains"
    .asciz "place jigsaw `", "minecraft:empty|minecraft:village/plains/town_centers"
    .asciz "effect give @s speed `", "infinite"
    .asciz "effect give @s speed 1 1 `", "false|true"
    .asciz "execute if entity @s `", "align|anchored|as|at|facing|if|in|on|positioned|rotated|run|store|summon|unless"
    .asciz "execute run `gam", "gamemode|gamerule"
    .asciz "gamerule `keep", "keep_inventory"
    .asciz "difficulty `", "easy|hard|normal|peaceful"
    .asciz "summon `pl", ""
    .asciz "execute anchored `", "eyes|feet"
    .asciz "loot replace entity @s `weapon.m", "weapon.mainhand"
    .asciz "nope `", ""
    .asciz "kill `pl", "Player"
    .asciz "execute as `Pl", "Player"
    .asciz "weather `", "clear|rain|thunder"
    .asciz "give @s stone `", ""
    .byte 255
; values: text, argument, u16 offset in its AV (from 0x1000 on: in the SL behind AV_I), 8 bytes there
Lvals:
    .asciz "give @s stone 5", "count"
    .short AV_I
    .quad 0x5
    .asciz "give @s diamond_sword", "item"
    .short AV_I
    .quad 0x3
    .asciz "setblock 0 0 0 oak_stairs", "block"
    .short AV_I
    .quad 0x6
    .asciz "setblock 0 0 0 oak_stairs[facing=south,half=top,waterlogged=true]", "block"
    .short AV_I
    .quad 0x7
    .asciz "setblock 0 0 0 oak_stairs[waterlogged=false,half=bottom,facing=east]", "block"
    .short AV_I
    .quad 0x12
    .asciz "setblock 0 0 0 redstone_wire", "block"
    .short AV_I
    .quad 0x1c
    .asciz "setblock 0 0 0 cake[bites=2]", "block"
    .short AV_I
    .quad 0x23
    .asciz "setblock 0 0 0 cake", "block"
    .short AV_Z
    .quad 0x8
    .asciz "weather rain 1.5s", "duration"
    .short AV_I
    .quad 0x1e
    .asciz "weather rain 1d", "duration"
    .short AV_I
    .quad 0x5dc0
    .asciz "weather rain 0.5t", "duration"
    .short AV_I
    .quad 0x1
    .asciz "time add -2.5t", "time"
    .short AV_I
    .quad 0xfffffffffffffffe
    .asciz "time set 0.49999997t", "time"
    .short AV_I
    .quad 0x0
    .asciz "setworldspawn 0 0 0 90 -45", "rotation"
    .short AV_X
    .quad 0x4056800000000000
    .asciz "setworldspawn 0 0 0 90 -45", "rotation"
    .short AV_Y
    .quad 0xc046800000000000
    .asciz "summon pig 1 2 3", "pos"
    .short AV_X
    .quad 0x3ff8000000000000
    .asciz "summon pig 1 2 3", "pos"
    .short AV_Y
    .quad 0x4000000000000000
    .asciz "summon pig 1 2 -3", "pos"
    .short AV_Z
    .quad 0xc004000000000000
    .asciz "summon pig 1.0 2 3", "pos"
    .short AV_X
    .quad 0x3ff0000000000000
    .asciz "summon pig ~1 ~ ~-.5", "pos"
    .short AV_X
    .quad 0x3ff0000000000000
    .asciz "summon pig ~1 ~ ~-.5", "pos"
    .short AV_Z
    .quad 0xbfe0000000000000
    .asciz "setblock -7 200 3 stone", "pos"
    .short AV_X
    .quad 0xc01c000000000000
    .asciz "setblock ^1.5 ^ ^2 stone", "pos"
    .short AV_X
    .quad 0x3ff8000000000000
    .asciz "setblock ^1.5 ^ ^2 stone", "pos"
    .short AV_Z
    .quad 0x4000000000000000
    .asciz "kill @e[limit=3,sort=furthest]", "targets"
    .short 0x1000+SL_KIND
    .quad 0x300000065
    .asciz "kill @e[limit=3,sort=furthest]", "targets"
    .short 0x1000+SL_SORT
    .quad 0x100000002
    .asciz "kill @p", "targets"
    .short 0x1000+SL_SORT
    .quad 0x1
    .asciz "kill @r", "targets"
    .short 0x1000+SL_SORT
    .quad 0x3
    .asciz "kill @e[distance=..5]", "targets"
    .short 0x1000+SL_DIST+8
    .quad 0x4014000000000000
    .asciz "kill @e[distance=..5]", "targets"
    .short 0x1000+SL_DIST+16
    .quad 0x100000000
    .asciz "kill @e[distance=2]", "targets"
    .short 0x1000+SL_DIST
    .quad 0x4000000000000000
    .asciz "kill @e[level=5..10]", "targets"
    .short 0x1000+SL_LEVEL+8
    .quad 0xa
    .asciz "kill @e[x=1.5]", "targets"
    .short 0x1000+SL_POS
    .quad 0x3ff8000000000000
    .asciz "kill @e[dz=6]", "targets"
    .short 0x1000+SL_DELTA+16
    .quad 0x4018000000000000
    .asciz "kill @e[y_rotation=90..180]", "targets"
    .short 0x1000+SL_YROT+8
    .quad 0x4066800000000000
    .asciz "kill 00000000-0000-0001-0000-000000000002", "targets"
    .short 0x1000+SL_UHI
    .quad 0x1
    .asciz "kill 1-2-3-4-5", "targets"
    .short 0x1000+SL_UHI
    .quad 0x100020003
    .asciz "kill 1-2-3-4-5", "targets"
    .short 0x1000+SL_ULO
    .quad 0x4000000000005
    .asciz "clear @s #planks", "item"
    .short AV_X
    .quad 0x2
    .asciz "clear @s #planks", "item"
    .short AV_I
    .quad 0xffffffffffffffff
    .asciz "clear @s stone 0", "maxCount"
    .short AV_I
    .quad 0x0
    .asciz "gamemode spectator", "gamemode"
    .short AV_I
    .quad 0x3
    .asciz "gamemode survival", "gamemode"
    .short AV_I
    .quad 0x0
    .asciz "time rate 2.5", "rate"
    .short AV_I
    .quad 0x4004000000000000
    .asciz "damage @s 0.1", "amount"
    .short AV_I
    .quad 0x3fb99999a0000000
    .asciz "attribute @s scale base set 0.1", "value"
    .short AV_I
    .quad 0x3fb999999999999a
    .asciz "loot replace entity @s weapon.offhand loot chests/x", "slot"
    .short AV_I
    .quad 0x63
    .asciz "loot replace entity @s armor.head loot chests/x", "slot"
    .short AV_I
    .quad 0x67
    .asciz "loot replace entity @s hotbar.8 loot chests/x", "slot"
    .short AV_I
    .quad 0x8
    .asciz "loot replace entity @s inventory.5 loot chests/x", "slot"
    .short AV_I
    .quad 0xe
    .asciz "execute if score @s kills matches 1..5", "range"
    .short AV_X
    .quad 0x1
    .asciz "execute if score @s kills matches 1..5", "range"
    .short AV_Y
    .quad 0x5
    .asciz "execute if score @s kills matches ..5", "range"
    .short AV_Z
    .quad 0x100000000
    .asciz "effect give @s slowness", "effect"
    .short AV_I
    .quad 0x1
    .asciz "gamerule keep_inventory true", "value"
    .short AV_I
    .quad 0x1
    .asciz "gamerule max_command_sequence_length 77", "value"
    .short AV_I
    .quad 0x4d
    .asciz "gamerule keep_inventory false", "value"
    .short AV_I
    .quad 0x0
    .byte 255
.macro PSQ text
    .section __TEXT,__cstring,cstring_literals
Lq\@: .asciz "\text"
    .section __DATA,__const
    .quad Lq\@
.endm
.macro PSA type, text
    .section __TEXT,__cstring,cstring_literals
Lq\@: .asciz "\text"
    .section __DATA,__const
    .quad \type, Lq\@
.endm
.data
.p2align 3
Lcx: .quad 0
.zerofill __DATA,__bss,Lbuf,65536,4
.zerofill __DATA,__bss,Lbuf2,65536,4
.text
; Lmark(x0 text with `, x1 buf) -> x0 UTF-16 units before the `, -1 without one; buf the text without it
Lmark:
    mov x9, x0
    mov w10, #0
    mov x0, #-1
1:  ldrb w11, [x9], #1
    cmp w11, #'`'
    b.ne 2f
    mov w0, w10
    b 1b
2:  strb w11, [x1], #1
    cbz w11, 9f
    and w12, w11, #0xc0
    cmp w12, #0x80
    b.eq 1b
    add w10, w10, #1
    cmp w11, #0xf0
    b.lo 1b
    add w10, w10, #1
    b 1b
9:  ret
; Lnextstr(x0) -> x0 behind the string
Lnextstr:
1:  ldrb w9, [x0], #1
    cbnz w9, 1b
    ret
.macro CX_ r
    adrp \r, Lcx@PAGE
    ldr \r, [\r, Lcx@PAGEOFF]
.endm
.macro BUF r, b=Lbuf
    adrp \r, \b@PAGE
    add \r, \r, \b@PAGEOFF
.endm
; printf with up to three values on the stack
.macro SHOW fmt, a, b, c
    sub sp, sp, #32
    stp \a, \b, [sp]
    str \c, [sp, #16]
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm

; every row
Lt_rows:
    ENTER 16
    adrp x19, Lrows@PAGE
    add x19, x19, Lrows@PAGEOFF
    mov w20, #0
1:  ldrb w21, [x19], #1
    cmp w21, #255
    b.eq 9f
    mov x22, x19
    mov x0, x19
    BUF x1
    bl Lmark
    mov w23, w0
    mov x0, x19
    bl Lnextstr
    mov x19, x0
    mov x24, #0
    cbnz w21, 2f
    mov x24, x19
    bl Lnextstr
    mov x19, x0
2:  CX_ x0
    BUF x1
    mov w2, #4
    CKCALL _cmd_parse
    mov w25, w0
    CX_ x0
    CKCALL _cmd_error
    mov x26, x0
    cmp w25, w21
    b.ne 7f
    cbz x24, 6f
    ; the error's key and place
    cbz x26, 7f
    ldrb w9, [x24]
    cmp w9, #'?'
    b.eq 6f
    ldr x0, [x26, #KM_KEY]
    mov x1, x24
    bl _strcmp
    cbnz w0, 7f
    ldr w9, [x26, #KM_CUR]
    cmp w9, w23
    b.ne 7f
6:  mov w0, #1
    b 8f
7:  mov w27, #0
    mov x28, #0
    cbz x26, 71f
    ldr x28, [x26, #KM_KEY]
    ldr w27, [x26, #KM_CUR]
71: SHOW "row [%s] command %lld want %lld\n", x22, x25, x21
    SHOW "    got %s @%d want @%d\n", x28, x27, x23
    mov w0, #0
8:  CHECK "row", x20
    add w20, w20, #1
    b 1b
9:  mov w0, w20
    LEAVE

; KC_LIST of the test: one player
Lcb_list:
    cmp w1, #L_PLAYERS
    ccmp w2, #0, #0, eq
    b.ne 1f
    CSTR x0, "Player"
    ret
1:  mov x0, #0
    ret
.section __DATA,__const
.p2align 3
Lkc0: .quad 0, Lcb_list
    .space 1024
.text
; suggestions
Lt_sugg:
    ENTER 16
    adrp x19, Lsugg@PAGE
    add x19, x19, Lsugg@PAGEOFF
    mov w20, #0
1:  ldrb w9, [x19]
    cmp w9, #255
    b.eq 9f
    mov x22, x19
    mov x0, x19
    BUF x1
    bl Lmark
    mov w23, w0
    mov x0, x19
    bl Lnextstr
    mov x24, x0
    bl Lnextstr
    mov x19, x0
    CX_ x0
    BUF x1
    mov w2, #4
    adrp x3, Lkc0@PAGE
    add x3, x3, Lkc0@PAGEOFF
    CKCALL _cmd_suggest
    mov x25, x0
    ; join them
    BUF x21, Lbuf2
    strb wzr, [x21]
    mov w26, #0
2:  cmp w26, w25
    b.hs 3f
    cbz w26, 21f
    mov x0, x21
    CSTR x1, "|"
    bl _strcat
21: CX_ x0
    mov w1, w26
    CKCALL _cmd_sugg
    mov x1, x0
    mov x0, x21
    bl _strcat
    add w26, w26, #1
    b 2b
3:  CX_ x0
    CKCALL _cmd_sugg_start
    mov x27, x0
    mov x0, x21
    mov x1, x24
    bl _strcmp
    cbnz w0, 7f
    cbz w25, 6f
    cmp w27, w23
    b.ne 7f
6:  mov w0, #1
    b 8f
7:  SHOW "suggest [%s] %lld at %lld\n", x22, x25, x27
    SHOW "    got  %s\n    want %s\n", x21, x24, x24
    mov w0, #0
8:  CHECK "suggestions", x20
    add w20, w20, #1
    b 1b
9:  ; a player without permissions
    CX_ x0
    CSTR x1, ""
    mov w2, #0
    mov x3, #0
    CKCALL _cmd_suggest
    mov w25, w0
    BUF x21, Lbuf2
    strb wzr, [x21]
    mov w26, #0
91: cmp w26, w25
    b.hs 92f
    CX_ x0
    mov w1, w26
    bl _cmd_sugg
    mov x1, x0
    mov x0, x21
    bl _strcat
    mov x0, x21
    CSTR x1, " "
    bl _strcat
    add w26, w26, #1
    b 91b
92: mov x0, x21
    CSTR x1, "help list me msg seed teammsg tell tm trigger version w "
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "commands without permission", #0
    CX_ x0
    CSTR x1, "gamemode creative"
    mov w2, #0
    bl _cmd_parse
    mov w20, w0
    CX_ x0
    bl _cmd_error
    ldr x0, [x0]
    CSTR x1, "command.unknown.command"
    bl _strcmp
    orr w0, w0, w20
    cmp w0, #0
    cset w0, eq
    CHECK "command without permission", #0
    CX_ x0
    CSTR x1, "msg @a hi"
    mov w2, #0
    bl _cmd_parse
    mov w20, w0
    CX_ x0
    bl _cmd_error
    ldr w9, [x0, #KM_CUR]
    sub w9, w9, #4
    orr w20, w20, w9
    ldr x0, [x0]
    CSTR x1, "argument.entity.selector.not_allowed"
    bl _strcmp
    orr w0, w0, w20
    cmp w0, #0
    cset w0, eq
    CHECK "selector without permission", #0
    LEAVE

; values of arguments
Lt_vals:
    ENTER 16
    adrp x19, Lvals@PAGE
    add x19, x19, Lvals@PAGEOFF
    mov w20, #0
1:  ldrb w9, [x19]
    cmp w9, #255
    b.eq 9f
    mov x22, x19
    mov x0, x19
    bl Lnextstr
    mov x23, x0
    bl Lnextstr
    ldrh w24, [x0], #2
    ldr x25, [x0], #8
    mov x19, x0
    CX_ x0
    mov x1, x22
    mov w2, #4
    CKCALL _cmd_parse
    mov x26, #-7
    cbz w0, 7f
    CX_ x0
    mov x1, x23
    CKCALL _cmd_arg
    cbz x0, 7f
    tbz w24, #12, 2f
    ldr x0, [x0, #AV_I]
    sub w24, w24, #0x1000
2:  ldr x26, [x0, w24, uxtw]
    cmp x26, x25
    b.ne 7f
    mov w0, #1
    b 8f
7:  SHOW "value [%s] got %llx want %llx\n", x22, x26, x25
    mov w0, #0
8:  CHECK "values", x20
    add w20, w20, #1
    b 1b
9:  LEAVE

; error lines and message texts. x0 text, x1 expected line
Lerrline:
    ENTER 16
    mov x20, x1
    mov x19, x0
    CX_ x0
    mov x1, x19
    mov w2, #4
    CKCALL _cmd_parse
    CX_ x0
    BUF x1
    mov x2, #65536
    CKCALL _cmd_error_text
    BUF x0
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    cbnz w0, 1f
    BUF x9
    SHOW "error line [%s]\n    got  %s\n    want %s\n", x19, x9, x20
    mov w0, #0
1:  LEAVE
.section __TEXT,__const
; a command, its error line. Characters outside the first 65536 count twice, one that would be cut is left out
Lerrl:
    .asciz "give @s stone 0", "At least 1, not 0 at position 14: ... @s stone <--[HERE]"
    .asciz "kill @x", "argument.entity.selector.unknown at position 6: kill @<--[HERE]"
    .asciz "enchant @s sharpness x", "A whole number is needed at position 21: ...sharpness <--[HERE]"
    .asciz "say @a[limit=0]", "argument.entity.options.limit.toosmall at position 13: ... @a[limit=<--[HERE]"
    .asciz "tellraw @a \"\360\237\230\200\360\237\230\200abcdef\"x", "command.expected.separator at position 23: ...\360\237\230\200abcdef\"<--[HERE]"
    .asciz "give @s stone[damage=1,damage=2]", "arguments.item.component.repeated"
    .byte 0
.text
.macro M_ARG type, val
    .quad \type, \val
.endm
.section __DATA,__const
.p2align 3
Lm_none: PSQ "t.none"
    .long 0, 0
Lm_one: PSQ "t.one"
    .long 1, 0
    PSA A_STR, "x"
Lm_two: PSQ "t.two"
    .long 2, 0
    M_ARG A_INT, -5
    M_ARG A_DBL, 0x3ff8000000000000
Lm_swap: PSQ "t.swap"
    .long 2, 0
    M_ARG A_KEY, Lk1
    M_ARG A_FLT, 0x3dcccccd
Lm_pct: PSQ "t.percent"
    .long 1, 0
    M_ARG A_FIX6, 0x3ff8000000000000
Lm_bad: PSQ "t.bad"
    .long 1, 0
    PSA A_STR, "x"
Lm_short: PSQ "t.short"
    .long 1, 0
    PSA A_STR, "x"
Lm_miss: PSQ "no.such.key"
    .long 1, 0
    PSA A_STR, "x"
Lm_nest: PSQ "t.two"
    .long 2, 0
    M_ARG A_MSG, Lm_one
    M_ARG A_DBL, 0x4202a05f20000000
.section __TEXT,__cstring,cstring_literals
Lk1: .asciz "block.minecraft.stone"
.section __DATA,__const
.p2align 3
Lmsgs:
.irp m, none, one, two, swap, pct, bad, short, miss, nest
    .quad Lm_\m
.endr
    PSQ "plain"
    PSQ "one x."
    PSQ "-5 then 1.5"
    PSQ "0.1 before Rock"
    PSQ "100% of 1.500000"
    PSQ "50% off %s"
    PSQ "%s and %s"
    PSQ "no.such.key"
    PSQ "one x. then 1.0E10"
.set NMSG, 9
.text
Lt_text:
    ENTER 32
    adrp x19, Lmsgs@PAGE
    add x19, x19, Lmsgs@PAGEOFF
    mov w20, #0
1:  ldr x0, [x19, w20, uxtw #3]
    BUF x1
    mov x2, #65536
    CKCALL _msg_text
    mov x21, x0
    add x9, x19, #NMSG * 8
    ldr x22, [x9, w20, uxtw #3]
    BUF x0
    mov x1, x22
    bl _strcmp
    mov w23, w0
    mov x0, x22
    bl _strlen
    cmp x0, x21
    ccmp w23, #0, #0, eq
    cset w0, eq
    cbnz w0, 2f
    BUF x9
    SHOW "message got [%s] want [%s]\n", x9, x22, x22
    mov w0, #0
2:  CHECK "message", x20
    add w20, w20, #1
    cmp w20, #NMSG
    b.lo 1b
    ; cut to the buffer
    mov x9, #-1
    str x9, [sp]
    ldr x0, [x19, #8]
    mov x1, sp
    mov x2, #5
    CKCALL _msg_text
    ldr x9, [sp]
    MOV64 x10, 0xffffff0020656e6f       ; "one ", NUL, untouched
    cmp x9, x10
    ccmp x0, #4, #0, eq
    cset w0, eq
    CHECK "message cut", #0
    adrp x19, Lerrl@PAGE
    add x19, x19, Lerrl@PAGEOFF
    mov w20, #0
3:  ldrb w9, [x19]
    cbz w9, 4f
    mov x0, x19
    bl Lnextstr
    mov x1, x0
    mov x21, x0
    mov x0, x19
    bl Lerrline
    CHECK "error line", x20
    mov x0, x21
    bl Lnextstr
    mov x19, x0
    add w20, w20, #1
    b 3b
4:  LEAVE

; ---------------------------------------------------------------- random input
.section __TEXT,__const
Ltok:   ; pieces commands are made of
    .asciz "execute", "if", "unless", "as", "at", "run", "store", "result", "score", "@s", "@a", "@e[", "@e", "@p", "]", "["
    .asciz "{", "}", "=", ",", ":", "type=", "limit=1", "sort=nearest", "nbt={a:1}", "scores={a=1..}", "!", "#", "~", "^", "~1", "^-.5"
    .asciz "0", "1", "-1", "1.5", "1..5", "..", "minecraft:stone", "stone", "oak_stairs[facing=", "north", "pig", "speed", "give", "tp"
    .asciz "teleport", "summon", "setblock", "fill", "clone", "gamerule", "keep_inventory", "true", "false", "time", "set", "add", "query"
    .asciz "\"", "'", "\\", "\\u", "[I;", "[B;", "1b", "0x", "0b1", "1_0", "bool(", "uuid(", ")", "{a:{b:", "[[[[", "effect", "clear"
    .asciz "item", "replace", "with", "entity", "block", "data", "loot", "from", "say", "msg", "title", "times", "\303\251", "\360\237\230\200"
    .asciz "replace", "destroy", "hotbar.0", "container.*", "matches", "positioned", "facing", "eyes", "align", "xyz", "kills", "9999999999", "/"
    .byte 0
.data
.p2align 3
Lseed: .quad 0x1234567
Lguard: .quad 0
Lntok: .quad 0
Lnrow: .quad 0
.zerofill __DATA,__bss,Ltokv,8192,3
.zerofill __DATA,__bss,Lrowv,16384,3
.set NFUZZ, 100000
.text
; Lrand -> x0. splitmix64
Lrand:
    adrp x9, Lseed@PAGE
    add x9, x9, Lseed@PAGEOFF
    ldr x0, [x9]
    MOV64 x10, 0x9e3779b97f4a7c15
    add x0, x0, x10
    str x0, [x9]
    eor x0, x0, x0, lsr #30
    MOV64 x10, 0xbf58476d1ce4e5b9
    mul x0, x0, x10
    eor x0, x0, x0, lsr #27
    MOV64 x10, 0x94d049bb133111eb
    mul x0, x0, x10
    eor x0, x0, x0, lsr #31
    ret
; Lrnd(w0 n) -> w0 below n
Lrnd:
    stp x29, x30, [sp, #-32]!
    mov w11, w0
    str x11, [sp, #16]
    bl Lrand
    ldr x11, [sp, #16]
    lsr x0, x0, #20
    udiv x9, x0, x11
    msub x0, x9, x11, x0
    ldp x29, x30, [sp], #32
    ret
; Lindex(x0 strings, x1 u64[], w2 1 = rows) -> x0 how many. Rows without their command byte
Lindex:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, #0
1:  ldrb w23, [x19]
    cbz w21, 2f
    cmp w23, #255
    b.eq 9f
    add x19, x19, #1
    b 3f
2:  cbz w23, 9f
3:  str x19, [x20, x22, lsl #3]
    add x22, x22, #1
    mov x0, x19
    bl Lnextstr
    cbz w21, 4f
    cbnz w23, 4f
    bl Lnextstr                         ; the key
4:  mov x19, x0
    b 1b
9:  mov x0, x22
    LEAVE
; Ltry(x0 text, x1 bytes, w2 level): parse, error text and suggestions with the text in front of a page
; that cannot be read
Ltry:
    ENTER 128
    mov x20, x1
    mov w21, w2
    adrp x9, Lguard@PAGE
    ldr x9, [x9, Lguard@PAGEOFF]
    sub x19, x9, x1
    sub x19, x19, #1
    mov x1, x0
    mov x0, x19
    mov x2, x20
    bl _memcpy
    strb wzr, [x19, x20]
    CX_ x0
    mov x1, x19
    mov w2, w21
    CKCALL _cmd_parse
    mov w22, w0
    CX_ x0
    bl _cmd_error
    ; exactly one of command and error
    cmp x0, #0
    cset w9, eq
    cmp w22, #0
    cset w10, ne
    mov w24, #1
    cbnz w22, 1f
    and w24, w24, w10
    cbz x0, 1f
    mov w24, #1
    ldr w9, [x0, #KM_CUR]               ; a place inside the text
    cmn w9, #1
    b.eq 1f
    cmp w9, w20
    cset w24, ls
1:  mov x9, #-1
    stp x9, x9, [sp, #64]
    CX_ x0
    mov x1, sp
    mov x2, #64
    CKCALL _cmd_error_text
    cmp x0, #63
    csel w24, w24, wzr, ls
    ldr x9, [sp, #64]
    cmn x9, #1
    csel w24, w24, wzr, eq
    CX_ x0
    mov x1, x19
    mov w2, w21
    adrp x3, Lkc0@PAGE
    add x3, x3, Lkc0@PAGEOFF
    CKCALL _cmd_suggest
    mov x23, x0
    cbz x23, 2f
    CX_ x0
    sub w1, w23, #1
    bl _cmd_sugg
    cmp x0, #0
    csel w24, w24, wzr, ne
    CX_ x0
    bl _cmd_sugg_start
    cmp x0, x20
    csel w24, w24, wzr, ls
2:  mov w0, w24
    LEAVE

Lt_fuzz:
    ENTER 16
    mov x0, #0
    mov x1, #0x20000
    mov w2, #3
    mov w3, #0x1002                     ; MAP_ANON | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    add x19, x0, #0x10000
    adrp x9, Lguard@PAGE
    str x19, [x9, Lguard@PAGEOFF]
    mov x0, x19
    mov x1, #0x10000
    mov w2, #0
    bl _mprotect
    adrp x0, Ltok@PAGE
    add x0, x0, Ltok@PAGEOFF
    BUF x1, Ltokv
    mov w2, #0
    bl Lindex
    mov w25, w0
    adrp x0, Lrows@PAGE
    add x0, x0, Lrows@PAGEOFF
    BUF x1, Lrowv
    mov w2, #1
    bl Lindex
    mov w26, w0
    mov w20, #0
    BUF x21, Lbuf2
    mov w27, #0                         ; how many were commands
1:  mov w0, #4
    bl Lrnd
    cbz w0, 2f
    cmp w0, #1
    b.eq 3f
    b 4f
2:  ; any bytes but NUL
    mov w0, #80
    bl Lrnd
    mov w22, w0
    mov w23, #0
21: cmp w23, w22
    b.hs 8f
    mov w0, #255
    bl Lrnd
    add w0, w0, #1
    strb w0, [x21, w23, uxtw]
    add w23, w23, #1
    b 21b
3:  ; pieces, mostly with spaces
    mov w0, #24
    bl Lrnd
    mov w24, w0
    mov w22, #0
31: cbz w24, 8f
    sub w24, w24, #1
    mov w0, w25
    bl Lrnd
    BUF x9, Ltokv
    ldr x23, [x9, w0, uxtw #3]
32: ldrb w9, [x23], #1
    cbz w9, 33f
    strb w9, [x21, w22, uxtw]
    add w22, w22, #1
    b 32b
33: mov w0, #3
    bl Lrnd
    cbz w0, 31b
    mov w9, #' '
    strb w9, [x21, w22, uxtw]
    add w22, w22, #1
    b 31b
4:  ; a row with up to four changes
    mov w0, w26
    bl Lrnd
    BUF x9, Lrowv
    ldr x0, [x9, w0, uxtw #3]
    mov x1, x21
    bl Lmark
    mov x0, x21
    bl _strlen
    mov w22, w0
    mov w0, #5
    bl Lrnd
    mov w24, w0
41: cbz w24, 8f
    sub w24, w24, #1
    add w0, w22, #1
    bl Lrnd
    mov w23, w0                         ; where
    mov w0, #5
    bl Lrnd
    cmp w0, #1
    b.lo 42f
    b.eq 43f
    cmp w0, #3
    b.lo 44f
    b.eq 45f
    mov w22, w23                        ; cut off
    b 41b
42: cmp w23, w22                        ; another byte
    b.hs 41b
    mov w0, #255
    bl Lrnd
    add w0, w0, #1
    strb w0, [x21, w23, uxtw]
    b 41b
43: cmp w23, w22                        ; one less
    b.hs 41b
    add x0, x21, w23, uxtw
    add x1, x0, #1
    sub w22, w22, #1
    sub w2, w22, w23
    bl _memmove
    b 41b
44: ; a piece put in
    mov w0, w25
    bl Lrnd
    BUF x9, Ltokv
    ldr x28, [x9, w0, uxtw #3]
    mov x0, x28
    bl _strlen
    str x0, [sp]
    add x1, x21, w23, uxtw
    add x0, x1, x0
    sub w2, w22, w23
    bl _memmove
    ldr x2, [sp]
    add w22, w22, w2
    add x0, x21, w23, uxtw
    mov x1, x28
    bl _memcpy
    b 41b
45: ; its end once more
    cmp w22, #2000
    b.hs 41b
    add x0, x21, w22, uxtw
    add x1, x21, w23, uxtw
    sub w2, w22, w23
    add w22, w22, w2
    bl _memcpy
    b 41b
8:  strb wzr, [x21, w22, uxtw]
    BUF x0                              ; for the crash report
    mov x1, x21
    bl _strcpy
    mov w0, #8
    bl Lrnd
    cmp w0, #0
    mov w2, #4
    csel w2, wzr, w2, eq
    mov x0, x21
    mov w1, w22
    bl Ltry
    cbnz w0, 102f
    mov x23, x0
    BUF x24
    SHOW "random text: [%s] of %lld bytes\n", x24, x22, x22
    mov x0, x23
102:CHECK "random text", x20
    CX_ x0                              ; how many are whole commands
    BUF x1
    mov w2, #4
    bl _cmd_parse
    cmp w0, #0
    cinc w27, w27, ne
    add w20, w20, #1
    MOV32 w9, NFUZZ
    cmp w20, w9
    b.lo 1b
    ; far too deep and far too long ones: the piece, how often
    SHOW "random texts: %lld, %lld of them commands\n", x20, x27, x27
    cmp w27, #1, lsl #12                      ; enough get past the parser to mean something
    cset w0, hs
    CHECK "random commands", x27
.macro DEEP piece, n
    BUF x0, Lbuf2
    CSTR x1, "\piece"
    MOV32 w2, \n
    bl Lrepeat
    mov w1, w0
    BUF x0, Lbuf2
    mov w2, #4
    bl Ltry
    CHECK "deep text", #\n
.endm
    DEEP "{a:", 10000
    DEEP "[", 30000
    DEEP "[[1],", 6000
    DEEP "execute as @a ", 2300
    DEEP "execute run ", 2700
    DEEP "bool(", 6000
    DEEP "a", 40000
    DEEP "!", 32767
    LEAVE
; Lrepeat(x0 buf, x1 piece, w2 times) -> x0 length. A {, [ or b goes behind "summon pig ~ ~ ~ "
Lrepeat:
    ENTER
    mov x19, x0
    mov x20, x0
    mov x21, x1
    mov w22, w2
    ldrb w9, [x1]
    cmp w9, #'{'
    b.eq 1f
    cmp w9, #'['
    b.eq 1f
    cmp w9, #'b'
    b.ne 2f
1:  CSTR x1, "tellraw @a "
    bl _strcpy
    add x20, x20, #11
2:  mov x9, x21
3:  ldrb w10, [x9], #1
    cbz w10, 4f
    strb w10, [x20], #1
    b 3b
4:  subs w22, w22, #1
    b.ne 2b
    strb wzr, [x20]
    sub x0, x20, x19
    LEAVE

; a crash: say where, and at which text. ucontext: uc_mcontext at 48, in it x0.. from 16, lr 256, sp 264, pc 272
Lcrash:
    mov x19, x0
    ldr x20, [x2, #48]
    ldr x21, [x20, #272]
    ldr x22, [x20, #256]
    BUF x23
    adrp x24, _cmd_init@PAGE
    add x24, x24, _cmd_init@PAGEOFF
    SHOW "signal %lld at pc %p lr %p\n", x19, x21, x22
    SHOW "    text [%s] _cmd_init is at %p\n", x23, x24, x24
    mov w0, #1
    bl Lflush
    mov w0, #1
    b __exit
Lflush:
    mov x0, #0
    b _fflush
.section __DATA,__const
.p2align 3
Lcrash_act: .quad Lcrash
    .long 0, 0x41                       ; SA_SIGINFO | SA_ONSTACK
.zerofill __DATA,__bss,Laltstack,65536,4
.data
.p2align 3
Lalt: .quad 0, 65536, 0
.text
Lcatch:
    ENTER 16
    BUF x9, Laltstack
    adrp x0, Lalt@PAGE
    add x0, x0, Lalt@PAGEOFF
    str x9, [x0]
    mov x1, #0
    bl _sigaltstack
    mov w0, #10
    bl 1f
    mov w0, #11
    bl 1f
    mov w0, #4
    bl 1f
    LEAVE
1:  adrp x1, Lcrash_act@PAGE
    add x1, x1, Lcrash_act@PAGEOFF
    mov x2, #0
    b _sigaction


; ================================================================ running commands
; A small made-up game behind the callbacks. It writes down everything that is asked of it, so a row is a
; line and the text of all that must happen: "op#entity FIELD=value" for operations, "ok:key(arguments)" for
; feedback (err: errors, all: chat, N> and N~ messages for entity N), "sets=N" how many blocks were set with
; the last of them, and "=result" or "!" for a failure.
;   1 Alex   player   0.5 64 0.5    survival, level 5, tags b a, holds a diamond sword, rides the pig
;   2 Steve  player  10.5 64 0.5    creative, level 30
;   3 pig             3.5 64 0.5    tag a
;   4 zombie          0.5 64 20     called Bob
;   5 cow             0.5 64 0.5    in the nether
; Blocks: stone below 64, air above, a chest at 5 64 5 (5 stone, 1 diamond, 25 empty), dirt at 6 64 5.
; Loaded is x and z 0..31. Alex runs the commands.
.set NENT, 5
.set WY0, 60
.zerofill __DATA,__bss,Lworld,65536,4
.zerofill __DATA,__bss,Llog,262144,4
.zerofill __DATA,__bss,Lents_now,KE_SIZE*8,4
.data
.p2align 3
Llogp: .quad 0
Lsets: .long 0, 0, 0, 0, 0, 0           ; count, x y z state mode
Lover: .long -1, 0                      ; this operation gives that
Lrules_now: .space 400
Lkc: .space KC_OP + 8 * K_N
Lsrc_now: .space CS_SIZE
.section __TEXT,__const
Lovw: .asciz "minecraft:overworld"
Lnether: .asciz "minecraft:the_nether"
Lnm1: .asciz "Alex"
Lnm2: .asciz "Steve"
Lnm4: .asciz "Bob"
.macro OPN k, name, regA=0, regC=0      ; name, what its A and C are: 1 item 2 entity type 3 effect 4 enchantment 5 damage 6 attribute
    .byte \k, \regA, \regC
    .asciz "\name"
.endm
Lopnames:
    OPN K_GIVE, "give", 1
    OPN K_CLEAR, "clear", 1
    OPN K_TP, "tp"
    OPN K_KILL, "kill"
    OPN K_SPAWN, "spawn", 2
    OPN K_EFFECT, "effect", 3
    OPN K_UNEFFECT, "uneffect", 3
    OPN K_MODE, "mode"
    OPN K_XP, "xp"
    OPN K_ENCHANT, "enchant", 4
    OPN K_DAMAGE, "damage", 5
    OPN K_ATTR, "attr", 6
    OPN K_TAG, "tag"
    OPN K_ITEMSET, "slot", 0, 1
    OPN K_SPAWNPOINT, "spawnpoint"
    OPN K_WORLDSPAWN, "worldspawn"
    OPN K_DIFFICULTY, "difficulty"
    OPN K_DEFMODE, "defmode"
    OPN K_CLOCK, "clock"
    OPN K_WEATHER, "weather"
    OPN K_SOUND, "sound"
    OPN K_STOPSOUND, "stopsound"
    OPN K_PARTICLE, "particle"
    OPN K_TITLE, "title"
    OPN K_TELLRAW, "tellraw"
    OPN K_LOOTAT, "lootat"
    OPN K_LOCATE, "locate"
    OPN K_STORE, "store"
    OPN K_SCORE, "score"
    OPN K_RULED, "ruled"
    OPN K_LOOT, "loot"
    .byte 255
.p2align 2
.section __DATA,__const
.p2align 3
Lregof: PSQ ""
    PSQ "minecraft:item"
    PSQ "minecraft:entity_type"
    PSQ "minecraft:mob_effect"
    PSQ "minecraft:enchantment"
    PSQ "minecraft:damage_type"
    PSQ "minecraft:attribute"
.text
; append printf text with up to three values
.macro LOG fmt, a=xzr, b=xzr, c=xzr
    sub sp, sp, #32
    stp \a, \b, [sp]
    str \c, [sp, #16]
    CSTR x0, "\fmt"
    bl Llogf
    add sp, sp, #32
.endm
Llogf:                                  ; the values are where printf wants them, below our frame
    mov x2, x0
    adrp x9, Llogp@PAGE
    ldr x0, [x9, Llogp@PAGEOFF]
    mov x1, #8192
    ldp x10, x11, [sp]
    ldr x12, [sp, #16]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #32
    stp x10, x11, [sp]
    str x12, [sp, #16]
    bl _snprintf
    adrp x9, Llogp@PAGE
    ldr x10, [x9, Llogp@PAGEOFF]
    add x10, x10, w0, sxtw
    str x10, [x9, Llogp@PAGEOFF]
    add sp, sp, #32
    ldp x29, x30, [sp], #16
    ret
; Lshow_km(x0 KM*): key(argument,argument)
Lshow_km:
    ENTER 64
    mov x19, x0
    ldr x20, [x19]
    LOG "%s", x20
    ldr w21, [x19, #KM_N]
    cbz w21, 9f
    LOG "("
    mov w22, #0
1:  add x9, x19, w22, uxtw #4
    ldp x23, x24, [x9, #KM_A]
    cbz w22, 2f
    LOG ","
2:  cmp w23, #A_MSG
    b.eq 5f
    cmp w23, #A_KEY
    b.eq 6f
    cmp w23, #A_STR
    b.eq 7f
    cmp w23, #A_INT
    b.eq 8f
    cmp w23, #A_FLT
    b.eq 3f
    fmov d0, x24
    mov x0, sp
    cmp w23, #A_FIX6
    b.ne 31f
    sub sp, sp, #352
    mov x0, sp
    mov w1, #6
    bl _num_fixed
    mov x24, sp
    LOG "%s", x24
    add sp, sp, #352
    b 81f
31: bl _num_dtoa
    b 4f
3:  fmov s0, w24
    mov x0, sp
    bl _num_ftoa
4:  mov x24, sp
    b 7f
5:  mov x0, x24
    bl Lshow_km
    b 81f
6:  LOG "{%s}", x24
    b 81f
7:  LOG "%s", x24
    b 81f
8:  LOG "%lld", x24
81: add w22, w22, #1
    cmp w22, w21
    b.lo 1b
    LOG ")"
9:  LEAVE
; ---- callbacks
Lg_ents:
    cmp w1, #NENT
    add w9, w1, #1
    csel x0, x9, xzr, lo
    ret
Lg_ke:                                  ; x1 handle -> x9 its KE
    adrp x9, Lents_now@PAGE
    add x9, x9, Lents_now@PAGEOFF
    mov x10, #KE_SIZE
    madd x9, x1, x10, x9
    ret
Lg_view:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lg_ke
    mov x0, x2
    mov x1, x9
    mov x2, #KE_SIZE
    bl _memcpy
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
Ltag_a: .asciz "a"
Ltag_b: .asciz "b"
.text
Lg_tagat:                               ; x1 handle, w2 i -> x0 tag
    adrp x9, Ltag_a@PAGE
    add x9, x9, Ltag_a@PAGEOFF
    adrp x10, Ltag_b@PAGE
    add x10, x10, Ltag_b@PAGEOFF
    mov x0, #0
    cmp x1, #3
    b.eq 1f
    cmp x1, #1
    b.ne 9f
    cmp w2, #1
    b.hi 9f
    csel x0, x9, x10, eq                ; b, then a
    ret
1:  cbnz w2, 9f
    mov x0, x9
9:  ret
Lg_test:                                ; tags are compared, all else holds
    ENTER
    mov x19, x1
    mov x20, x2
    ldr w9, [x20, #SF_KIND]
    mov w0, #1
    cmp w9, #O_TAG
    b.ne 9f
    mov w21, #0
1:  mov x1, x19
    mov w2, w21
    bl Lg_tagat
    cbz x0, 9f
    ldr x1, [x20, #SF_STR]
    bl _strcmp
    cbz w0, 2f
    add w21, w21, #1
    b 1b
2:  mov w0, #1
9:  LEAVE
Lg_say:
    ENTER
    mov x19, x1
    mov x20, x2
    mov w21, w3
    LOG " | "
    cmp w21, #SAY_PLACE
    b.eq 5f
    cbz w21, 1f
    cmp w21, #SAY_ERR
    b.eq 2f
    cmp w21, #SAY_ALL
    b.eq 3f
    cmp w21, #SAY_TO
    b.eq 4f
    LOG "%lld~", x19
    b 6f
1:  LOG "ok:"
    b 6f
2:  LOG "err:"
    b 6f
3:  LOG "all:"
    b 6f
4:  LOG "%lld>", x19
    b 6f
5:  LOG "at:"
6:  mov x0, x20
    bl Lshow_km
.ifdef REALPACK                         ; as many arguments as the text has places; the line under an error has its own form
    ldr x0, [x20]
    bl _msg_lang
    cbz x0, 9f
    mov w22, #0                         ; %s
    mov w23, #0                         ; highest %n$s
7:  ldrb w9, [x0], #1
    cbz w9, 8f
    cmp w9, #'%'
    b.ne 7b
    ldrb w9, [x0], #1
    cbz w9, 8f
    cmp w9, #'s'
    cinc w22, w22, eq
    ldrb w10, [x0]
    cmp w10, #'$'
    b.ne 7b
    sub w9, w9, #'0'
    cmp w9, w23
    csel w23, w9, w23, hi
    b 7b
8:  cmp w22, w23
    csel w22, w22, w23, hi
    ldr w9, [x20, #KM_N]
    cmp w9, w22
    b.eq 9f
    cmp w21, #SAY_PLACE
    b.eq 9f
    ldr x24, [x20]
    SHOW "%s has %lld arguments, its text wants %lld\n", x24, x9, x22
    mov x9, #0
    CHECK "arguments of a message", x9
9:
.endif
    LEAVE
; Lcell(w2 x, w3 y, w4 z) -> x0 address, 0 when it is not kept, w9 what is there then
Lcell:
    mov w9, #-1
    mov x0, #0
    cmp w2, #32
    b.hs 9f
    cmp w4, #32
    b.hs 9f
    mov w9, #-2
    cmn w3, #64
    b.lt 9f
    cmp w3, #320
    b.ge 9f
    mov w9, #0
    sub w10, w3, #WY0
    cmp w10, #16
    b.hs 9f
    lsl w10, w10, #10
    add w10, w10, w4, lsl #5
    add w10, w10, w2
    adrp x0, Lworld@PAGE
    add x0, x0, Lworld@PAGEOFF
    add x0, x0, w10, uxtw #2
9:  ret
Lg_get:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcell
    cbz x0, 1f
    ldr w9, [x0]
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret
Lg_list:
    cmp w1, #L_DIMS
    mov x0, #0
    b.ne 1f
    cmp w2, #1
    b.hi 1f
    adrp x0, Lovw@PAGE
    add x0, x0, Lovw@PAGEOFF
    adrp x9, Lnether@PAGE
    add x9, x9, Lnether@PAGEOFF
    csel x0, x0, x9, lo
1:  ret
Lg_set:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    adrp x9, Lsets@PAGE
    add x9, x9, Lsets@PAGEOFF
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w2, [x9]
    stp w3, w4, [x9, #8]
    stp w5, w7, [x9, #16]
    bl Lcell
    cbz x0, 1f
    ldr w9, [x0]
    str w5, [x0]
    cmp w7, #BM_DESTROY                 ; only breaks it
    b.ne 1f
    str wzr, [x0]
    mov w5, wzr
1:  cmp w9, w5                          ; 1 = something changed
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
Lg_hook:
    ENTER
    mov w19, w3
    cmp w19, #C_DATA_CAN                ; every block here takes a stored value
    b.ne 2f
    mov x0, #1
    LEAVE
2:
    cmp w19, #C_STORE
    b.ne 1f
    mov x0, x4                          ; whose scores: @a is Alex and Steve, everything else the name itself
    CSTR x1, "targets"
    bl _cmd_av
    ldr x9, [x0, #AV_S]
    ldrb w9, [x9]
    ldr x10, [x0, #AV_P]
    adrp x0, Lg_who@PAGE
    add x0, x0, Lg_who@PAGEOFF
    CSTR x11, "Alex"
    CSTR x12, "Steve"
    cmp w9, #'@'
    csel x11, x11, x10, eq
    str x11, [x0]
    str x12, [x0, #16]
    mov w1, #1
    cinc w1, w1, eq
    LEAVE
.zerofill __DATA,__bss,Lg_who,32,3
1:
    LOG " | hook %lld", x19
    mov x0, #77
    LEAVE
.section __TEXT,__const
.p2align 2
; what an operation answers when its row has nothing else to say
Lanswers:
    .long K_XP, 7, K_CLOCK, 1000, K_GAMETIME, 123456, K_SEED, 4242, K_HEIGHT, 70, K_LOOT, 2, K_MAXPLAYERS, 20
    .long K_RELATION, 0, K_SPAWN, 6, K_DEFMODE, 0, K_CLEAR, 3, -1
.text
; the operations: w19 which, x20 handle, x21 QA*
.macro OPF k
Lg_op\k:
    mov w3, #\k
    b Lg_op
.endm
.altmacro
.macro OPFS n
.set i_, 0
.rept \n
    OPFN %i_
.set i_, i_+1
.endr
.endm
.macro OPFN k
Lg_op_\k:
    mov w3, #\k
    b Lg_op
.endm
.macro OPPN k
    .quad Lg_op_\k
.endm
    OPFS K_N
.section __DATA,__const
.p2align 3
Lg_optab:
.set i_, 0
.rept K_N
    OPPN %i_
.set i_, i_+1
.endr
.noaltmacro
.text
.macro FLD off, name                    ; a number that is not 0
    ldr x24, [x21, #\off]
    cbz x24, 77f
    LOG " \name=%lld", x24
77:
.endm
.macro FLR off, name, reg               ; an id
    cbz \reg, 77f
    ldr x24, [x21, #\off]
    adrp x9, Lregof@PAGE
    add x9, x9, Lregof@PAGEOFF
    ldr x0, [x9, \reg, uxtw #3]
    mov w1, w24
    tbnz w24, #31, 77f
    bl _reg_name
    add x24, x0, #10
    LOG " \name=%s", x24
    b 78f
77: FLD \off, \name
78:
.endm
.macro FLF off, name                    ; an f64
    ldr d0, [x21, #\off]
    fcmp d0, #0.0
    b.eq 77f
    mov x0, sp
    bl _num_dtoa
    mov x24, sp
    LOG " \name=%s", x24
77:
.endm
Lg_op:
    ENTER 64
    mov w19, w3
    mov x20, x1
    mov x21, x2
    cmp w19, #K_CRITERION                ; the only one there is here
    b.ne 101f
    ldr x20, [x21, #QA_S]
    mov x0, x20
    CSTR x1, "dummy"
    bl _strcmp
    cmp w0, #0
    csel x0, x20, xzr, eq
    LEAVE
101:
    ; its line in the log
    adrp x22, Lopnames@PAGE
    add x22, x22, Lopnames@PAGEOFF
1:  ldrb w9, [x22]
    cmp w9, #255
    b.eq 3f
    cmp w9, w19
    b.eq 2f
    add x0, x22, #3
    bl Lnextstr
    mov x22, x0
    b 1b
2:  cmp w19, #K_TAG                     ; asking for tags and the time shows nothing
    b.ne 21f
    ldr x9, [x21, #QA_A]
    cmp x9, #2
    b.eq 3f
21: cmp w19, #K_CLOCK
    b.ne 22f
    ldr x9, [x21, #QA_A]
    cbz x9, 3f
    cmp x9, #CLK_DEFAULT
    b.eq 3f
22: add x24, x22, #3
    LOG " | %s", x24
    cbz x20, 23f
    LOG "#%lld", x20
23: ldrb w25, [x22, #1]
    ldrb w26, [x22, #2]
    cmp w19, #K_RULED
    b.ne 231f
    ldr w0, [x21, #QA_A]
    bl _rule_info
    ldr x24, [x0]
    LOG " A=%s", x24
    b 3f
231:FLR QA_A, A, w25
    cmp w19, #K_LOOT                    ; the tool
    cset w23, eq
    FLR QA_B, B, w23
    FLR QA_C, C, w26
    FLD QA_E, E
    ldr x24, [x21, #QA_S]
    cbz x24, 24f
    LOG " S=%s", x24
24: ldr x24, [x21, #QA_T]
    cbz x24, 25f
    LOG " T=%s", x24
25: ldr x24, [x21, #QA_R]
    cbz x24, 251f
    LOG " R=%s", x24
251:ldr x24, [x21, #QA_D]
    cbz x24, 26f
    mov x0, x24
    adrp x1, Lovw@PAGE
    add x1, x1, Lovw@PAGEOFF
    bl _strcmp
    cbz w0, 26f
    LOG " D=%s", x24
26: ldr d0, [x21, #QA_P + 8]            ; places have y 64 and so on, never 0
    fcmp d0, #0.0
    b.eq 27f
    LOG " at"
    FLF QA_P, x
    FLF QA_P + 8, y
    FLF QA_P + 16, z
27: FLF QA_X, dx
    FLF QA_X + 8, dy
    FLF QA_X + 16, dz
    FLF QA_V, V
    FLF QA_W, W
    FLF QA_U, U
    ldp s0, s1, [x21, #QA_F]
    fcvt d0, s0
    fcvt d8, s1
    fcmp d0, #0.0
    b.eq 28f
    mov x0, sp
    bl _num_dtoa
    mov x24, sp
    LOG " yaw=%s", x24
28: fcmp d8, #0.0
    b.eq 3f
    fmov d0, d8
    mov x0, sp
    bl _num_dtoa
    mov x24, sp
    LOG " pitch=%s", x24
3:  ; the answer
    adrp x9, Lover@PAGE
    add x9, x9, Lover@PAGEOFF
    ldp w10, w11, [x9]
    cmp w10, w19
    b.ne 31f
    sxtw x0, w11
    LEAVE
31: cmp w19, #K_TP
    b.eq Lg_tp
    cmp w19, #K_TAG
    b.eq Lg_tag
    cmp w19, #K_ITEMGET
    b.eq Lg_slot
    cmp w19, #K_ITEMSET
    b.eq Lg_slot
    cmp w19, #K_LOOTAT
    b.eq Lg_lootat
    cmp w19, #K_CLOCK
    b.eq Lg_clock
    cmp w19, #K_LOCATE
    b.eq Lg_locate
    cmp w19, #K_DIFFICULTY
    b.eq Lg_diff
    cmp w19, #K_WEATHER
    b.eq Lg_weather
    cmp w19, #K_RELATION
    b.eq Lg_rel
    cmp w19, #K_ATTR
    b.eq Lg_attr
    cmp w19, #K_HEIGHT
    b.eq Lg_height
    cmp w19, #K_BIOME
    b.eq Lg_biome
    cmp w19, #K_LOOT
    b.eq Lg_loot
    cmp w19, #K_SPAWN
    b.eq Lg_spawn
Lg_plain:
    adrp x9, Lanswers@PAGE
    add x9, x9, Lanswers@PAGEOFF
4:  ldp w10, w11, [x9], #8
    tbnz w10, #31, 5f
    cmp w10, w19
    b.ne 4b
    sxtw x0, w11
    LEAVE
5:  mov x0, #1
    LEAVE
Lg_tp:
    mov x1, x20
    bl Lg_ke
    ldr q0, [x21, #QA_P]
    str q0, [sp]
    ldp x10, x11, [x21, #QA_P]
    ldr x12, [x21, #QA_P + 16]
    stp x10, x11, [x9, #KE_X]
    str x12, [x9, #KE_Z]
    b Lg_plain
Lg_tag:
    ldr x9, [x21, #QA_A]
    cmp x9, #2
    b.ne Lg_plain
    mov x1, x20
    ldr w2, [x21, #QA_C]
    bl Lg_tagat
    LEAVE
Lg_spawn:
    mov x1, #6
    bl Lg_ke
    ldr w10, [x21, #QA_A]
    str w10, [x9, #KE_TYPE]
    mov w10, #6
    str w10, [x9, #KE_FLAGS]
    b Lg_plain
Lg_slot:                                ; C and E stay as they are for a set
    ldr x22, [x21, #QA_A]
    ldr x9, [x21, #QA_B]
    cbz x9, 6f
    ldr d0, [x21, #QA_P]
    ldr d1, [x21, #QA_P + 8]
    ldr d2, [x21, #QA_P + 16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    bl Lg_get
    mov w23, w0
    CSTR x0, "minecraft:chest"
    bl _blk_find
    mov w24, w0
    mov w0, w23
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, w24
    mov x0, #-2
    b.ne 9f
    mov x0, #-1
    cmp x22, #27
    b.hs 9f
    cmp w19, #K_ITEMSET
    b.eq Lg_plain
    cmp x22, #1
    b.hi Lg_plain
    CSTR x0, "minecraft:stone"
    CSTR x1, "minecraft:diamond"
    csel x0, x0, x1, lo
    mov x23, #5
    csinc x23, x23, xzr, lo
    b 8f
6:  sub x9, x22, #98
    cmp x9, #7
    b.ls 7f
    mov x0, #-1                         ; only players have more
    cmp x20, #2
    b.hi 9f
    cmp x22, #36
    b.hs 9f
7:  cmp w19, #K_ITEMSET
    b.eq Lg_plain
    cmp x22, #98
    b.ne Lg_plain
    cmp x20, #1
    b.ne Lg_plain
    CSTR x0, "minecraft:diamond_sword"
    mov x23, #1
8:  bl _item_find
    uxtw x0, w0
    str x0, [x21, #QA_C]
    str x23, [x21, #QA_E]
    mov x0, #1
9:  LEAVE
Lg_lootat:
    ldr x9, [x21, #QA_A]
    cmp x9, #LO_INSERT
    b.ne 1f
    ldr d0, [x21, #QA_P]
    fmov d1, #5.0
    fcmp d0, d1
    mov x0, #-2
    b.ne 9b
1:  ldr x22, [x21, #QA_B]
    str xzr, [x21, #QA_C]
    str xzr, [x21, #QA_E]
    cmp x22, #1
    b.hi Lg_plain
    CSTR x0, "minecraft:stone"
    CSTR x1, "minecraft:diamond"
    csel x0, x0, x1, lo
    mov x23, #3
    mov x9, #2
    csel x23, x23, x9, lo
    b 8b
Lg_loot:
    ldr x9, [x21, #QA_T]
    cbnz x9, 1f
    CSTR x9, "minecraft:x/y"
1:  str x9, [x21, #QA_S]
    b Lg_plain
.section __DATA,__const
.p2align 3
Lclk_ans: .quad 1000, 1, 1, 1, Lovw, 24000, 6000
.text
Lg_clock:
    ldr x9, [x21, #QA_A]
    adrp x10, Lclk_ans@PAGE
    add x10, x10, Lclk_ans@PAGEOFF
    ldr x0, [x10, x9, lsl #3]
    LEAVE
Lg_locate:
    fmov d0, #10.0
    fmov d2, #-20.0
    MOV32 w9, 70
    scvtf d1, w9
    stp d0, d1, [x21, #QA_P]
    str d2, [x21, #QA_P + 16]
    CSTR x9, "minecraft:found"
    str x9, [x21, #QA_S]
    b Lg_plain
Lg_diff:
    ldr x9, [x21, #QA_A]
    mov x0, #2
    tbnz x9, #63, 1f
    cmp x9, #2
    csinv x0, x9, xzr, ne
1:  LEAVE
Lg_weather:
    ldr x0, [x21, #QA_B]
    LEAVE
Lg_rel:
    ldr x9, [x21, #QA_A]
    ldr x10, [x21, #QA_B]
    cmp x9, #4
    ccmp x20, #1, #0, eq
    ccmp x10, #0, #0, eq
    mov x0, #3
    csel x0, x0, xzr, eq
    LEAVE
Lg_attr:
    ldr x9, [x21, #QA_B]
    fmov d0, #20.0
    cmp x9, #(C_ATTR_MGET - C_ATTR_GET)
    b.ne 1f
    fmov d0, #0.5
1:  cmp x9, #1
    b.eq 2f
    str d0, [x21, #QA_V]
2:  mov x0, #1
    LEAVE
Lg_height:
    mov w9, #70
    scvtf d0, w9
    str d0, [x21, #QA_V]
    b Lg_plain
Lg_biome:
    CSTR x0, "minecraft:plains"
    bl _biome_find
    sxtw x0, w0
    LEAVE

; ---- the game as each row finds it
; Lg_ent(w0 i, x1 type name, w2 flags, x3 name, x4 dimension, w5 level, w6 mode, d0-d2 place, d3 width, d4 height)
Lg_ent:
    ENTER
    fmov d8, d3
    fmov d9, d4
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
    mov w20, w0
    mov w21, w2
    mov x22, x3
    mov x23, x4
    mov w24, w5
    mov w25, w6
    mov x0, x1
    bl _ent_find
    mov w26, w0
    mov x1, x20
    bl Lg_ke
    mov x19, x9
    mov x0, x19
    mov w1, #0
    mov x2, #KE_SIZE
    bl _memset
    stp w26, w21, [x19]
    stp d10, d11, [x19, #KE_X]
    str d12, [x19, #KE_Z]
    fmov d0, #0.5
    fmul d8, d8, d0
    fsub d0, d10, d8
    fsub d1, d12, d8
    stp d0, d11, [x19, #KE_BOX]
    str d1, [x19, #KE_BOX + 16]
    fadd d0, d10, d8
    fadd d1, d11, d9
    fadd d2, d12, d8
    stp d0, d1, [x19, #KE_BOX + 24]
    str d2, [x19, #KE_BOX + 40]
    MOV32 w9, 0x3fcf5c29                ; 1.62
    str w9, [x19, #KE_EYE]
    str w24, [x19, #KE_LEVEL]
    str w25, [x19, #KE_MODE]
    stp x22, x23, [x19, #KE_NAME]
    MOV64 x9, 0x0123456789ab0000
    add x9, x9, x20
    MOV64 x10, 0x8899aabbccdd0000
    add x10, x10, x20
    stp x9, x10, [x19, #KE_UHI]
    LEAVE
.macro ENT_ i, type, flags, name, dim, lvl, mode, x, z, w, h
    mov w0, #\i
    CSTR x1, "minecraft:\type"
    mov w2, #\flags
    mov x3, #0
.if \name
    adrp x3, Lnm\i@PAGE
    add x3, x3, Lnm\i@PAGEOFF
.endif
    adrp x4, \dim@PAGE
    add x4, x4, \dim@PAGEOFF
    mov w5, #\lvl
    mov w6, #\mode
    fmov d0, #\x
    mov w9, #64
    scvtf d1, w9
    fmov d2, #\z
    fmov d3, #\w
    fmov d4, #\h
    bl Lg_ent
.endm
Lg_reset:
    ENTER
    ENT_ 1, player, 7, 1, Lovw, 5, 0, 0.5, 0.5, 0.5, 1.75
    ENT_ 2, player, 7, 1, Lovw, 30, 1, 10.5, 0.5, 0.5, 1.75
    ENT_ 3, pig, 6, 0, Lovw, 0, 0, 3.5, 0.5, 1.0, 1.0
    ENT_ 4, zombie, 6, 1, Lovw, 0, 0, 0.5, 20.0, 0.5, 1.75
    ENT_ 5, cow, 6, 0, Lnether, 0, 0, 0.5, 0.5, 1.0, 1.5
    adrp x19, Lworld@PAGE
    add x19, x19, Lworld@PAGEOFF
    CSTR x0, "minecraft:stone"
    bl Ldefault
    mov w9, #0
1:  cmp w9, #4096                       ; y 60..63
    csel w10, w0, wzr, lo
    str w10, [x19, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #16384
    b.lo 1b
    CSTR x0, "minecraft:chest"
    bl Ldefault
    MOV32 w9, 4 * (4 * 1024 + 5 * 32 + 5)
    str w0, [x19, x9]
    CSTR x0, "minecraft:dirt"
    bl Ldefault
    MOV32 w9, 4 * (4 * 1024 + 5 * 32 + 6)
    str w0, [x19, x9]
    adrp x0, Lrules_now@PAGE
    add x0, x0, Lrules_now@PAGEOFF
    bl _rules_init
    adrp x9, Lsets@PAGE
    str wzr, [x9, Lsets@PAGEOFF]
    adrp x9, Llogp@PAGE
    adrp x10, Llog@PAGE
    add x10, x10, Llog@PAGEOFF
    strb wzr, [x10]
    str x10, [x9, Llogp@PAGEOFF]
    LEAVE
Ldefault:                               ; x0 block name -> w0 its default state
    ENTER 16
    bl _blk_find
    mov w19, w0
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    ubfiz x9, x19, #6, #32
    add x0, x0, x9
    ldr w0, [x0, #BK_DEFAULT]
    LEAVE
; Lblkname(w0 state) -> x0 name of its block without minecraft:
Lblkname:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:block"
    bl _reg_name
    add x0, x0, #10
    ldp x29, x30, [sp], #16
    ret
; Ljunk(x0 value): fills 64 KB of the stack below, so that a local read before it is set shows
Ljunk:
    mov x9, #65536
    mov x10, sp
    sub sp, sp, x9
1:  stp x0, x0, [x10, #-16]!
    subs x9, x9, #16
    b.ne 1b
    add sp, sp, #16, lsl #12
    ret
; Lt_exec(): all rows
Lt_exec:
    ENTER 16
    ; the callbacks
    adrp x19, Lkc@PAGE
    add x19, x19, Lkc@PAGEOFF
.macro CB_ off, f
    adrp x9, \f@PAGE
    add x9, x9, \f@PAGEOFF
    str x9, [x19, #\off]
.endm
    CB_ KC_ENTS, Lg_ents
    CB_ KC_VIEW, Lg_view
    CB_ KC_TEST, Lg_test
    CB_ KC_SAY, Lg_say
    CB_ KC_LIST, Lg_list
    CB_ KC_RULES, Lrules_now
    CB_ KC_GET, Lg_get
    CB_ KC_SET, Lg_set
    CB_ KC_HOOK, Lg_hook
    adrp x1, Lg_optab@PAGE
    add x1, x1, Lg_optab@PAGEOFF
    add x0, x19, #KC_OP
    mov x2, #8 * K_N
    bl _memcpy
    str xzr, [x19, #KC_OP + 8 * K_UPDATE]
    adrp x20, Lxrows@PAGE
    add x20, x20, Lxrows@PAGEOFF
    mov w27, #0
1:  ldp x21, x22, [x20], #16            ; line, what must happen
    cbz x21, 9f
    ldr x9, [x20], #8
    adrp x10, Lover@PAGE
    add x10, x10, Lover@PAGEOFF
    str x9, [x10]
    bl Lg_reset
    adrp x23, Lsrc_now@PAGE
    add x23, x23, Lsrc_now@PAGEOFF
    mov x9, #1
    str x9, [x23, #CS_ENT]
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    stp d0, d1, [x23, #CS_X]
    str d0, [x23, #CS_Z]
    str xzr, [x23, #CS_YAW]
    adrp x9, Lovw@PAGE
    add x9, x9, Lovw@PAGEOFF
    adrp x10, Lnm1@PAGE
    add x10, x10, Lnm1@PAGEOFF
    stp x9, x10, [x23, #CS_DIM]
    stp xzr, xzr, [x23, #CS_EYES]
    str xzr, [x23, #CS_SILENT]
    MOV64 x0, 0x0000000100000001
    MOV64 x9, 0xa5a5a5a5a5a5a5a5
    tst w27, #1
    csel x0, x0, x9, eq
    bl Ljunk
    CX_ x0
    adrp x1, Lkc@PAGE
    add x1, x1, Lkc@PAGEOFF
    mov x2, x23
    mov x3, x21
    mov w4, #4
    CKCALL _cmd_run
    mov x24, x0
    mov w25, w1
    adrp x9, Lsets@PAGE
    add x9, x9, Lsets@PAGEOFF
    ldp w10, w11, [x9]
    cbz w10, 3f
    ldp w12, w13, [x9, #8]
    ldp w14, w15, [x9, #16]
    stp x10, x11, [sp, #-48]!
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    LOG " | sets=%lld", x10
    ldp x10, x11, [sp, #8]
    ldr x12, [sp, #24]
    sxtw x10, w10
    sxtw x11, w11
    sxtw x12, w12
    LOG " %lld %lld %lld", x10, x11, x12
    ldr w0, [sp, #32]
    bl Lblkname
    ldr x11, [sp, #40]
    LOG " %s m%lld", x0, x11
    add sp, sp, #48
3:  cbz w25, 4f
    LOG " =%lld", x24
    b 5f
4:  LOG " !"
5:  adrp x26, Llog@PAGE
    add x26, x26, Llog@PAGEOFF
    ldrb w9, [x26, #1]                  ; without the first bar
    add x10, x26, #3
    add x11, x26, #1
    cmp w9, #'|'
    csel x26, x10, x11, eq
mov x0, x26
    mov x1, x22
    bl _strcmp
    mov w23, w0
    cbz w0, 6f
    SHOW "/%s\n  got  %s\n  want %s\n", x21, x26, x22
6:  cmp w23, #0
    cset w0, eq
    CHECK "what a command does", x0
    add w27, w27, #1
    b 1b
9:  SHOW "commands run: %lld\n", x27, x27, x27
    bl Lt_each
    mov x0, #4096                       ; a game that offers nothing
    bl _rt_alloc
    mov x19, x0
    bl Lt_each
    LEAVE
; Lt_each(x19 KC*): every line of the parser rows is run, right or wrong. Only a crash can fail
Lt_each:
    ENTER 16
    mov x24, x19
    mov w25, #0
    adrp x20, Lrows@PAGE
    add x20, x20, Lrows@PAGEOFF
1:  ldrb w21, [x20], #1
    cmp w21, #255
    b.eq 9f
    mov x0, x20
    BUF x1
    bl Lmark
    mov x0, x20
    bl Lnextstr
    mov x20, x0
    cbnz w21, 2f
    bl Lnextstr
    mov x20, x0
2:  bl Lg_reset
    adrp x2, Lsrc_now@PAGE
    add x2, x2, Lsrc_now@PAGEOFF
    CX_ x0
    mov x1, x24
    BUF x3
    mov w4, #4
    bl _cmd_run
    add w25, w25, #1
    b 1b
9:  SHOW "lines run: %lld\n", x25, x25, x25
    LEAVE
.macro X cmd, want, op=-1, ret=0
    .section __TEXT,__cstring,cstring_literals
Lc\@: .asciz "\cmd"
Lw\@: .asciz "\want"
    .section __DATA,__const
    .quad Lc\@, Lw\@
    .long \op, \ret
.endm
.macro XS cmd, want, op=-1, ret=0       ; a row with names only the small pack has
.ifndef REALPACK
    X "\cmd", "\want", \op, \ret
.endif
.endm
; Lt_keys(): every message key of command.s has a text.
.ifdef REALPACK
Lt_keys:
    ENTER
    adrp x19, Lkeys@PAGE
    add x19, x19, Lkeys@PAGEOFF
    mov w20, #0
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    bl _msg_lang
    mov x21, x0
    cbnz x0, 2f
    SHOW "no text for %s\n", x19, x19, x19
2:  CHECK "message key", x21
    mov x0, x19
    bl Lnextstr
    mov x19, x0
    add w20, w20, #1
    b 1b
9:  SHOW "message keys: %lld\n", x20, x20, x20
    LEAVE
.section __TEXT,__const
Lkeys:
.asciz "commands.drop.no_loot_table.entity", "snbt.parser.underscore_not_allowed"
.asciz "argument.anchor.invalid", "argument.block.id.invalid", "argument.block.property.duplicate", "argument.block.property.invalid"
.asciz "argument.block.property.novalue", "argument.block.property.unclosed", "argument.block.property.unknown", "argument.block.tag.disallowed"
.asciz "argument.dimension.invalid", "argument.double.big", "argument.double.low", "argument.entity.invalid"
.asciz "argument.entity.notfound.entity", "argument.entity.notfound.player", "argument.entity.options.distance.negative", "argument.entity.options.inapplicable"
.asciz "argument.entity.options.level.negative", "argument.entity.options.limit.toosmall", "argument.entity.options.mode.invalid", "argument.entity.options.sort.irreversible"
.asciz "argument.entity.options.type.invalid", "argument.entity.options.unknown", "argument.entity.options.unterminated", "argument.entity.options.valueless"
.asciz "argument.entity.selector.missing", "argument.entity.selector.not_allowed", "argument.entity.selector.unknown", "argument.entity.toomany"
.asciz "argument.enum.invalid", "argument.float.big", "argument.float.low", "argument.gamemode.invalid"
.asciz "argument.id.invalid", "argument.integer.big", "argument.integer.low", "argument.item.id.invalid"
.asciz "argument.literal.incorrect", "argument.message.too_long", "argument.nbt.expected.compound", "argument.player.entities"
.asciz "argument.player.toomany", "argument.pos.missing.double", "argument.pos.missing.int", "argument.pos.mixed"
.asciz "argument.pos.outofbounds", "argument.pos.outofworld", "argument.pos.unloaded", "argument.pos3d.incomplete"
.asciz "argument.range.empty", "argument.range.swapped", "argument.resource.not_found", "argument.resource_or_id.failed_to_parse"
.asciz "argument.resource_or_id.no_such_element", "argument.resource_tag.not_found", "argument.rotation.incomplete", "argument.time.invalid_unit"
.asciz "argument.time.tick_count_too_high", "argument.time.tick_count_too_low", "arguments.block.tag.unknown", "arguments.item.component.expected"
.asciz "arguments.item.component.repeated", "arguments.item.component.unknown", "arguments.item.overstacked", "arguments.item.predicate.unknown"
.asciz "arguments.item.tag.unknown", "arguments.nbtpath.node.invalid", "arguments.nbtpath.too_deep", "arguments.operation.invalid"
.asciz "arguments.swizzle.invalid", "chat.coordinates", "chat.square_brackets", "chat.type.announcement"
.asciz "chat.type.emote", "clear.failed.multiple", "clear.failed.single", "command.context.here"
.asciz "command.context.parse_error", "command.exception", "command.expected.separator", "command.failed"
.asciz "command.forkLimit", "command.unknown.argument", "command.unknown.command"
.asciz "commands.attribute.base_value.get.success", "commands.attribute.base_value.reset.success", "commands.attribute.base_value.set.success", "commands.attribute.failed.entity"
.asciz "commands.attribute.failed.modifier_already_present", "commands.attribute.failed.no_attribute", "commands.attribute.failed.no_modifier", "commands.attribute.modifier.add.success"
.asciz "commands.attribute.modifier.remove.success", "commands.attribute.modifier.value.get.success", "commands.attribute.value.get.success", "commands.clear.success.multiple"
.asciz "commands.clear.success.single", "commands.clear.test.multiple", "commands.clear.test.single", "commands.clone.failed"
.asciz "commands.clone.overlap", "commands.clone.success", "commands.clone.toobig", "commands.damage.invulnerable"
.asciz "commands.damage.success", "commands.defaultgamemode.success", "commands.difficulty.failure", "commands.difficulty.query"
.asciz "commands.difficulty.success", "commands.drop.no_held_items", "commands.drop.no_loot_table.block"
.asciz "commands.drop.success.multiple", "commands.drop.success.multiple_with_table", "commands.drop.success.single", "commands.drop.success.single_with_table"
.asciz "commands.effect.clear.everything.failed", "commands.effect.clear.everything.success.multiple", "commands.effect.clear.everything.success.single", "commands.effect.clear.specific.failed.multiple"
.asciz "commands.effect.clear.specific.failed.single", "commands.effect.clear.specific.success.multiple", "commands.effect.clear.specific.success.single", "commands.effect.give.failed.multiple"
.asciz "commands.effect.give.failed.single", "commands.effect.give.success.multiple", "commands.effect.give.success.single", "commands.effect.no_effects"
.asciz "commands.enchant.failed", "commands.enchant.failed.entity", "commands.enchant.failed.incompatible", "commands.enchant.failed.itemless"
.asciz "commands.enchant.failed.level", "commands.enchant.success.multiple", "commands.enchant.success.single", "commands.execute.blocks.toobig"
.asciz "commands.execute.conditional.fail", "commands.execute.conditional.fail_count", "commands.execute.conditional.pass", "commands.execute.conditional.pass_count"
.asciz "commands.experience.add.levels.success.multiple", "commands.experience.add.levels.success.single", "commands.experience.add.points.success.multiple", "commands.experience.add.points.success.single"
.asciz "commands.experience.query.levels", "commands.experience.query.points", "commands.experience.set.levels.success.multiple", "commands.experience.set.levels.success.single"
.asciz "commands.experience.set.points.invalid", "commands.experience.set.points.success.multiple", "commands.experience.set.points.success.single", "commands.fill.failed"
.asciz "commands.fill.success", "commands.fill.toobig", "commands.gamemode.success.other", "commands.gamemode.success.self"
.asciz "commands.gamerule.not_set", "commands.gamerule.query", "commands.gamerule.set", "commands.give.failed.toomanyitems"
.asciz "commands.give.success.multiple", "commands.give.success.single", "commands.help.failed", "commands.item.block.modify.success"
.asciz "commands.item.block.replace.success", "commands.item.block.replace.success.known_item", "commands.item.entity.modify.success.multiple", "commands.item.entity.modify.success.single"
.asciz "commands.item.entity.replace.success.multiple", "commands.item.entity.replace.success.multiple.known_item", "commands.item.entity.replace.success.single", "commands.item.entity.replace.success.single.known_item"
.asciz "commands.item.source.no_such_slot", "commands.item.source.not_a_container", "commands.item.target.failed", "commands.item.target.failed.known_item"
.asciz "commands.item.target.no_such_slot", "commands.item.target.not_a_container", "commands.kill.success.multiple", "commands.kill.success.single"
.asciz "commands.list.nameAndId", "commands.list.players", "commands.locate.biome.not_found", "commands.locate.biome.success"
.asciz "commands.locate.poi.not_found", "commands.locate.poi.success", "commands.locate.structure.not_found", "commands.locate.structure.success"
.asciz "commands.message.display.incoming", "commands.message.display.outgoing", "commands.particle.failed", "commands.particle.success"
.asciz "commands.playsound.failed", "commands.playsound.success.multiple", "commands.playsound.success.single", "commands.seed.success"
.asciz "commands.setblock.failed", "commands.setblock.success", "commands.setworldspawn.success", "commands.spawnpoint.success.multiple"
.asciz "commands.spawnpoint.success.single", "commands.stopsound.success.source.any", "commands.stopsound.success.source.sound", "commands.stopsound.success.sourceless.any"
.asciz "commands.stopsound.success.sourceless.sound", "commands.summon.failed", "commands.summon.failed.peaceful", "commands.summon.failed.uuid"
.asciz "commands.summon.invalidPosition", "commands.summon.success", "commands.tag.add.failed", "commands.tag.add.success.multiple"
.asciz "commands.tag.add.success.single", "commands.tag.list.multiple.empty", "commands.tag.list.multiple.success"
.asciz "commands.tag.list.single.success", "commands.tag.remove.failed", "commands.tag.remove.success.multiple"
.asciz "commands.tag.remove.success.single", "commands.teleport.invalidPosition", "commands.teleport.success.entity.multiple", "commands.teleport.success.entity.single"
.asciz "commands.teleport.success.location.multiple", "commands.teleport.success.location.single", "commands.time.no_default_clock", "commands.time.no_time_marker_found"
.asciz "commands.time.pause", "commands.time.pause.already_paused", "commands.time.pause.already_running", "commands.time.query.absolute"
.asciz "commands.time.query.gametime", "commands.time.query.timeline", "commands.time.query.timeline.repetitions", "commands.time.rate"
.asciz "commands.time.rate.already_same", "commands.time.resume", "commands.time.set.absolute", "commands.time.set.already_at_time"
.asciz "commands.time.set.already_at_time_marker", "commands.time.set.time_marker", "commands.time.wrong_timeline_for_clock", "commands.title.cleared.multiple"
.asciz "commands.title.cleared.single", "commands.title.reset.multiple", "commands.title.reset.single", "commands.title.show.actionbar.multiple"
.asciz "commands.title.show.actionbar.single", "commands.title.show.subtitle.multiple", "commands.title.show.subtitle.single", "commands.title.show.title.multiple"
.asciz "commands.title.show.title.single", "commands.title.times.multiple", "commands.title.times.single", "commands.weather.set.clear"
.asciz "commands.weather.set.rain", "commands.weather.set.thunder", "entity.not_summonable"
.irp w, get, set.failed.nochange, set.failed.small, set.failed.big, set.failed.far, set.grow, set.shrink, set.immediate, center.failed, center.success
.asciz "commands.worldborder.\w"
.endr
.irp w, damage.amount, damage.buffer, warning.distance, warning.time
.asciz "commands.worldborder.\w\().failed", "commands.worldborder.\w\().success"
.endr
.asciz "argument.pos2d.incomplete"
.asciz "gameMode.adventure", "gameMode.changed", "gameMode.creative", "gameMode.spectator"
.asciz "gameMode.survival", "options.difficulty.easy", "options.difficulty.hard", "options.difficulty.normal"
.asciz "options.difficulty.peaceful", "parsing.bool.expected", "parsing.bool.invalid", "parsing.double.expected"
.asciz "parsing.double.invalid", "parsing.expected", "parsing.float.expected", "parsing.float.invalid"
.asciz "parsing.int.expected", "parsing.int.invalid", "parsing.long.expected", "parsing.long.invalid"
.asciz "parsing.quote.escape", "parsing.quote.expected.end", "permissions.requires.entity", "permissions.requires.player"
.asciz "slot.only_single_allowed", "slot.unknown", "snbt.parser.empty_key", "snbt.parser.expected_binary_numeral"
.asciz "snbt.parser.expected_decimal_numeral", "snbt.parser.expected_hex_escape", "snbt.parser.expected_hex_numeral", "snbt.parser.expected_non_negative_number"
.asciz "snbt.parser.expected_number_or_boolean", "snbt.parser.expected_string_uuid", "snbt.parser.expected_unquoted_string", "snbt.parser.infinity_not_allowed"
.asciz "snbt.parser.invalid_array_element_type", "snbt.parser.invalid_character_name", "snbt.parser.invalid_codepoint", "snbt.parser.invalid_string_contents"
.asciz "snbt.parser.invalid_unquoted_start", "snbt.parser.leading_zero_not_allowed", "snbt.parser.no_such_operation", "snbt.parser.number_parse_failure"
.byte 0
.endif
.section __DATA,__const
.p2align 3
Lxrows:
; expected texts: messages and their arguments as in horizon-client/src/game/administration/commands/ and
; horizon-gameplay/src/commands/, numbers worked out by hand from the game above
    X "gamemode creative", "mode#1 A=1 | ok:commands.gamemode.success.self({gameMode.creative}) =1"
    X "gamemode spectator Steve", "mode#2 A=3 | 2>gameMode.changed({gameMode.spectator}) | ok:commands.gamemode.success.other(Steve,{gameMode.spectator}) =1"
    X "gamemode survival", "mode#1 =0", K_MODE, 0
    X "gamemode creative @a[tag=nobody]", "err:argument.entity.notfound.player !"
    X "defaultgamemode adventure", "defmode A=2 | ok:commands.defaultgamemode.success({gameMode.adventure}) =0"
    X "difficulty", "difficulty A=-1 | ok:commands.difficulty.query({options.difficulty.normal}) =2"
    X "difficulty hard", "difficulty A=3 | ok:commands.difficulty.success({options.difficulty.hard}) =0"
    X "difficulty normal", "difficulty A=2 | err:commands.difficulty.failure({options.difficulty.normal}) !"
    X "seed", "ok:commands.seed.success(chat.square_brackets(4242)) =4242"
    X "give @s stone 100", "give#1 A=stone B=100 | ok:commands.give.success.single(100,chat.square_brackets({block.minecraft.stone}),Alex) =1"
    X "give @a diamond", "give#1 A=diamond B=1 | give#2 A=diamond B=1 | ok:commands.give.success.multiple(1,chat.square_brackets({item.minecraft.diamond}),2) =2"
    X "give @s diamond_sword 101", "err:commands.give.failed.toomanyitems(100,chat.square_brackets({item.minecraft.diamond_sword})) !"
    X "clear", "clear#1 A=-1 B=-1 C=-1 | ok:commands.clear.success.single(3,Alex) =3"
    X "clear @a stone 0", "clear#1 A=stone C=-1 | clear#2 A=stone C=-1 | ok:commands.clear.test.multiple(6,2) =6"
    X "clear @s stone", "clear#1 A=stone B=-1 C=-1 | err:clear.failed.single(Alex) !", K_CLEAR, 0
    X "clear @a", "clear#1 A=-1 B=-1 C=-1 | clear#2 A=-1 B=-1 C=-1 | err:clear.failed.multiple(2) !", K_CLEAR, 0
    X "kill", "kill#1 | ok:commands.kill.success.single(Alex) =1"
    X "kill @e[type=!player]", "kill#3 | kill#4 | kill#5 | ok:commands.kill.success.multiple(3) =3"
    X "kill @e[type=pig]", "kill#3 | ok:commands.kill.success.single({entity.minecraft.pig}) =1"
    X "kill @e[type=skeleton]", "err:argument.entity.notfound.entity !"
    X "tp 5 70 5", "tp#1 at x=5.5 y=70.0 z=5.5 | ok:commands.teleport.success.location.single(Alex,5.500000,70.000000,5.500000) =1"
    X "tp ~1 ~ ~-1", "tp#1 B=7 at x=1.5 y=64.0 z=-0.5 | ok:commands.teleport.success.location.single(Alex,1.500000,64.000000,-0.500000) =1"
    X "tp Steve", "tp#1 A=1 at x=10.5 y=64.0 z=0.5 | ok:commands.teleport.success.entity.single(Alex,Steve) =1"
    X "tp @e[type=!player] Alex", "tp#3 A=1 at x=0.5 y=64.0 z=0.5 | tp#4 A=1 at x=0.5 y=64.0 z=0.5 | tp#5 A=1 at x=0.5 y=64.0 z=0.5 | ok:commands.teleport.success.entity.multiple(3,Alex) =3"
    X "tp Steve 1 2 3 90 45", "tp#2 A=1 at x=1.5 y=2.0 z=3.5 yaw=90.0 pitch=45.0 | ok:commands.teleport.success.location.single(Steve,1.500000,2.000000,3.500000) =1"
    X "tp 40000000 2 3", "err:commands.teleport.invalidPosition !"
    X "teleport @a 1.25 2 3.0", "tp#1 at x=1.25 y=2.0 z=3.0 | tp#2 at x=1.25 y=2.0 z=3.0 | ok:commands.teleport.success.location.multiple(2,1.250000,2.000000,3.000000) =2"
    X "summon pig", "spawn A=pig at x=0.5 y=64.0 z=0.5 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "summon zombie ~ ~2 ~ {NoAI:1b}", "spawn A=zombie S={NoAI:1b} at x=0.5 y=66.0 z=0.5 | ok:commands.summon.success({entity.minecraft.zombie}) =1"
    X "summon pig 1 2 3", "spawn A=pig at x=1.5 y=2.0 z=3.5 | err:commands.summon.failed !", K_SPAWN, 0
    X "summon pig 1 2 3", "spawn A=pig at x=1.5 y=2.0 z=3.5 | err:commands.summon.failed.uuid !", K_SPAWN, -1
    X "summon zombie", "spawn A=zombie at x=0.5 y=64.0 z=0.5 | err:commands.summon.failed.peaceful !", K_SPAWN, -2
    X "summon pig 1 30000000 3", "err:commands.summon.invalidPosition !"
    X "time set day", "clock A=6 B=1000 S=minecraft:overworld T=minecraft:day | clock A=1 B=6000 C=1 S=minecraft:overworld | ok:commands.time.set.time_marker(minecraft:overworld,minecraft:day) =1000"
    X "time set 5000", "clock A=1 B=5000 C=1 S=minecraft:overworld | ok:commands.time.set.absolute(minecraft:overworld,5000) =5000"
    X "time set 1000", "err:commands.time.set.already_at_time(minecraft:overworld,1000) !"
    X "time add 1d", "clock A=1 B=25000 S=minecraft:overworld | ok:commands.time.set.absolute(minecraft:overworld,1000) =1000"
    X "time query gametime", "ok:commands.time.query.gametime(123456) =123456"
    X "time query time", "ok:commands.time.query.absolute(minecraft:overworld,1000) =1000"
    X "time query day", "clock A=5 S=minecraft:overworld T=minecraft:day | ok:commands.time.query.timeline(minecraft:day,1000) =1000"
    X "time pause", "clock A=2 B=1 S=minecraft:overworld | ok:commands.time.pause(minecraft:overworld) =1"
    X "time resume", "clock A=2 S=minecraft:overworld | ok:commands.time.resume(minecraft:overworld) =1"
    X "time rate 2.5", "clock A=3 S=minecraft:overworld V=2.5 | ok:commands.time.rate(minecraft:overworld,2.5) =1"
    X "weather rain 5s", "weather A=1 B=100 | ok:commands.weather.set.rain =100"
    X "weather clear 7", "weather B=7 | ok:commands.weather.set.clear =7"
    X "weather thunder 1d", "weather A=2 B=24000 | ok:commands.weather.set.thunder =24000"
    X "setblock 1 64 1 stone", "ok:commands.setblock.success(1,64,1) | sets=1 1 64 1 stone m0 =1"
    X "setblock 1 63 1 stone", "err:commands.setblock.failed | sets=1 1 63 1 stone m0 !"
    X "setblock 1 63 1 dirt keep", "err:commands.setblock.failed !"
    X "setblock 1 64 1 dirt keep", "ok:commands.setblock.success(1,64,1) | sets=1 1 64 1 dirt m0 =1"
    X "setblock 1 64 1 dirt strict", "ok:commands.setblock.success(1,64,1) | sets=1 1 64 1 dirt m2 =1"
    X "setblock 100 64 1 dirt", "err:argument.pos.unloaded !"
    X "setblock 1 400 1 dirt", "err:argument.pos.outofworld !"
    X "fill 1 64 1 3 66 3 stone", "ok:commands.fill.success(27) | sets=27 3 66 3 stone m0 =27"
    X "fill 3 66 3 1 64 1 stone hollow", "ok:commands.fill.success(26) | sets=27 3 66 3 stone m0 =26"
    X "fill 0 64 0 4 68 4 stone outline", "ok:commands.fill.success(98) | sets=98 4 68 4 stone m0 =98"
    X "fill 5 64 5 7 64 5 stone keep", "ok:commands.fill.success(1) | sets=1 7 64 5 stone m0 =1"
    X "fill 0 60 0 7 64 7 dirt replace stone", "ok:commands.fill.success(256) | sets=256 7 63 7 dirt m0 =256"
    X "fill 5 64 5 7 64 5 air replace dirt", "ok:commands.fill.success(1) | sets=1 6 64 5 air m0 =1"
    X "fill 0 60 0 3 61 3 stone", "err:commands.fill.failed !"
    X "fill 0 60 0 31 75 31 dirt", "ok:commands.fill.success(16383) | sets=16383 31 75 31 dirt m0 =16383"
    X "fill 0 0 0 31 63 31 dirt", "err:commands.fill.toobig(32768,65536) !"
    X "fill 0 64 0 40 64 0 dirt", "err:argument.pos.unloaded !"
    X "clone 5 64 5 6 64 5 10 65 10", "ok:commands.clone.success(2) | sets=2 10 65 10 chest m0 =2"
    X "clone 0 63 0 3 64 3 10 64 10", "ok:commands.clone.success(32) | sets=32 13 65 13 air m0 =32"
    X "clone 0 63 0 3 64 3 10 64 10 masked", "ok:commands.clone.success(16) | sets=16 13 64 13 stone m0 =16"
    X "clone 4 64 4 7 64 7 10 66 10 filtered dirt", "ok:commands.clone.success(1) | sets=1 12 66 11 dirt m0 =1"
    X "clone 0 64 0 3 64 3 1 64 1", "err:commands.clone.overlap !"
    X "clone 10 64 10 12 64 12 20 64 20 masked", "err:commands.clone.failed !"
    X "clone 0 0 0 31 63 31 0 64 0", "err:commands.clone.toobig(32768,65536) !"
    X "xp add @s 5", "xp#1 B=5 | ok:commands.experience.add.points.success.single(5,Alex) =1"
    X "xp add @a 3 levels", "xp#1 B=3 C=1 | xp#2 B=3 C=1 | ok:commands.experience.add.levels.success.multiple(3,2) =2"
    X "experience set @s 10 points", "xp#1 A=1 B=10 | ok:commands.experience.set.points.success.single(10,Alex) =1"
    X "xp set @s 1000", "xp#1 A=1 B=1000 | err:commands.experience.set.points.invalid !", K_XP, -1
    X "xp query @s levels", "xp#1 A=2 C=1 | ok:commands.experience.query.levels(Alex,7) =7"
    X "gamerule keep_inventory", "ok:commands.gamerule.query(keep_inventory,false) =0"
    X "gamerule max_command_forks", "ok:commands.gamerule.query(max_command_forks,65536) =65536"
    X "spawnpoint", "spawnpoint#1 at y=64.0 | ok:commands.spawnpoint.success.single(0,64,0,0.0,0.0,minecraft:overworld,Alex) =1"
    X "spawnpoint @a 1 65 2 270 100", "spawnpoint#1 at x=1.0 y=65.0 z=2.0 yaw=-90.0 pitch=90.0 | spawnpoint#2 at x=1.0 y=65.0 z=2.0 yaw=-90.0 pitch=90.0 | ok:commands.spawnpoint.success.multiple(1,65,2,-90.0,90.0,minecraft:overworld,2) =2"
    X "setworldspawn 5 64 5 270 100", "worldspawn at x=5.0 y=64.0 z=5.0 yaw=-90.0 pitch=90.0 | ok:commands.setworldspawn.success(5,64,5,-90.0,90.0,minecraft:overworld) =1"
    X "effect give @s speed", "effect#1 A=speed B=600 | ok:commands.effect.give.success.single(1,Alex) =1"
    X "effect give @s speed 30 2 true", "effect#1 A=speed B=600 C=2 E=1 | ok:commands.effect.give.success.single(1,Alex) =1"
    X "effect give @a slowness infinite", "effect#1 A=slowness B=-1 | effect#2 A=slowness B=-1 | ok:commands.effect.give.success.multiple(2,2) =2"
    X "effect give @s instant_health 3", "effect#1 A=instant_health B=3 | ok:commands.effect.give.success.single(1,Alex) =1"
    X "effect give @s instant_health", "effect#1 A=instant_health B=1 | err:commands.effect.give.failed.single(1,Alex) !", K_EFFECT, 0
    X "effect clear", "uneffect#1 A=-1 | ok:commands.effect.clear.everything.success.single(Alex) =1"
    X "effect clear @a speed", "uneffect#1 A=speed | uneffect#2 A=speed | ok:commands.effect.clear.specific.success.multiple(2,2) =2"
    X "effect clear @a", "uneffect#1 A=-1 | uneffect#2 A=-1 | err:commands.effect.clear.everything.failed !", K_UNEFFECT, 0
    X "enchant @s sharpness 3", "enchant#1 A=sharpness B=3 | ok:commands.enchant.success.single(%s %s({enchantment.minecraft.sharpness},{enchantment.level.3}),Alex) =1"
    X "enchant @s mending", "enchant#1 A=mending B=1 | ok:commands.enchant.success.single(enchantment.minecraft.mending,Alex) =1"
    X "enchant @s sharpness 6", "err:commands.enchant.failed.level(6,5) !"
    X "enchant @s sharpness", "enchant#1 A=sharpness B=1 | err:commands.enchant.failed.itemless(Alex) !", K_ENCHANT, -2
    X "enchant @e[type=pig] sharpness", "enchant#3 A=sharpness B=1 | err:commands.enchant.failed.entity({entity.minecraft.pig}) !", K_ENCHANT, -1
    X "say hi @a there", "all:chat.type.announcement(Alex,hi Alex, Steve there) =1"
    XS "say a@b @e[type=pig]", "all:chat.type.announcement(Alex,a@b entity.minecraft.pig) =1"
    X "me waves", "all:chat.type.emote(Alex,waves) =1"
    X "msg Steve psst", "1~commands.message.display.outgoing(Steve,psst) | 2~commands.message.display.incoming(Alex,psst) =1"
    X "list", "ok:commands.list.players(2,20,Alex, Steve) =2"
    XS "list uuids", "ok:commands.list.players(2,20,commands.list.nameAndId, commands.list.nameAndId) =2"
    X "tellraw @a {text:\"x\"}", "tellraw#1 S={text:\"x\"} | tellraw#2 S={text:\"x\"} =2"
    X "title @s clear", "title#1 | ok:commands.title.cleared.single(Alex) =1"
    X "title @a times 1 2s 3", "title#1 A=5 B=1 C=40 E=3 | title#2 A=5 B=1 C=40 E=3 | ok:commands.title.times.multiple(2) =2"
    X "title @s subtitle \"hey\"", "title#1 A=3 S=\"hey\" | ok:commands.title.show.subtitle.single(Alex) =1"
    X "damage @s 5", "damage#1 A=generic V=5.0 | ok:commands.damage.success(5.0,Alex) =1"
    X "damage Steve 2.5 fall at 1 2 3", "damage#2 A=fall B=1 at x=1.5 y=2.0 z=3.5 V=2.5 | ok:commands.damage.success(2.5,Steve) =1"
    X "damage Steve 1 fall by @n[type=pig]", "damage#2 A=fall B=1 C=3 E=3 at x=3.5 y=64.0 z=0.5 V=1.0 | ok:commands.damage.success(1.0,Steve) =1"
    X "damage Steve 1 fall by @n[type=pig] from Alex", "damage#2 A=fall B=1 C=3 E=1 at x=3.5 y=64.0 z=0.5 V=1.0 | ok:commands.damage.success(1.0,Steve) =1"
    X "damage @s 5", "damage#1 A=generic V=5.0 | err:commands.damage.invulnerable !", K_DAMAGE, 0
    X "playsound block.stone.break", "sound#1 S=minecraft:block.stone.break at x=0.5 y=64.0 z=0.5 V=1.0 W=1.0 | ok:commands.playsound.success.single(minecraft:block.stone.break,Alex) =1"
    X "playsound block.stone.break block @a 0 64 0 2 0.5", "sound#1 A=4 S=minecraft:block.stone.break at x=0.5 y=64.0 z=0.5 V=2.0 W=0.5 | sound#2 A=4 S=minecraft:block.stone.break at x=0.5 y=64.0 z=0.5 V=2.0 W=0.5 | ok:commands.playsound.success.multiple(minecraft:block.stone.break,2) =2"
    X "playsound block.stone.break ui @s 100.5 64 0.5", "err:commands.playsound.failed !"
    X "playsound block.stone.break ui @s 100.5 64 0.5 1 1 0.25", "sound#1 A=10 S=minecraft:block.stone.break at x=2.5 y=64.0 z=0.5 V=0.25 W=1.0 | ok:commands.playsound.success.single(minecraft:block.stone.break,Alex) =1"
    X "stopsound @s", "stopsound#1 A=-1 | ok:commands.stopsound.success.sourceless.any =1"
    X "stopsound @a music", "stopsound#1 A=1 | stopsound#2 A=1 | ok:commands.stopsound.success.source.any(music) =2"
    X "stopsound @s * block.stone.break", "stopsound#1 A=-1 S=minecraft:block.stone.break | ok:commands.stopsound.success.sourceless.sound(minecraft:block.stone.break) =1"
    X "stopsound @s ui block.stone.break", "stopsound#1 A=10 S=minecraft:block.stone.break | ok:commands.stopsound.success.source.sound(minecraft:block.stone.break,ui) =1"
    XS "particle flame", "particle#1 at x=0.5 y=64.0 z=0.5 | particle#2 at x=0.5 y=64.0 z=0.5 | ok:commands.particle.success(minecraft:flame) =2"
    XS "particle flame 40 64 0 1 2 3 0.5 9 force @s", "particle#1 B=9 C=1 at x=40.5 y=64.0 z=0.5 dx=1.0 dy=2.0 dz=3.0 W=0.5 | ok:commands.particle.success(minecraft:flame) =1"
    X "particle flame 100 64 0", "err:commands.particle.failed !"
    X "attribute @s max_health get", "attr#1 A=max_health C=-1 | ok:commands.attribute.value.get.success({attribute.name.max_health},Alex,20.0) =20"
    X "attribute @s max_health base get 2.5", "attr#1 A=max_health B=2 C=-1 | ok:commands.attribute.base_value.get.success({attribute.name.max_health},Alex,20.0) =50"
    X "attribute @s max_health base set 30", "attr#1 A=max_health B=1 C=-1 V=30.0 | ok:commands.attribute.base_value.set.success({attribute.name.max_health},Alex,30.0) =1"
    X "attribute @s max_health base reset", "attr#1 A=max_health B=3 C=-1 | ok:commands.attribute.base_value.reset.success({attribute.name.max_health},Alex,20.0) =1"
    X "attribute @s max_health modifier add a:b 2 add_multiplied_base", "attr#1 A=max_health B=4 C=1 S=a:b V=2.0 | ok:commands.attribute.modifier.add.success(a:b,{attribute.name.max_health},Alex) =1"
    X "attribute @s max_health modifier remove a:b", "attr#1 A=max_health B=5 C=-1 S=a:b | ok:commands.attribute.modifier.remove.success(a:b,{attribute.name.max_health},Alex) =1"
    X "attribute @s max_health modifier value get a:b 10", "attr#1 A=max_health B=6 C=-1 S=a:b | ok:commands.attribute.modifier.value.get.success(a:b,{attribute.name.max_health},Alex,0.5) =5"
    X "attribute @s max_health get", "attr#1 A=max_health C=-1 | err:commands.attribute.failed.no_attribute(Alex,{attribute.name.max_health}) !", K_ATTR, -1
    X "attribute @s max_health get", "attr#1 A=max_health C=-1 | err:commands.attribute.failed.entity(Alex) !", K_ATTR, -2
    X "attribute @s max_health modifier add a:b 2 add_value", "attr#1 A=max_health B=4 S=a:b V=2.0 | err:commands.attribute.failed.modifier_already_present(a:b,{attribute.name.max_health},Alex) !", K_ATTR, -3
    X "attribute @s max_health modifier remove a:b", "attr#1 A=max_health B=5 C=-1 S=a:b | err:commands.attribute.failed.no_modifier({attribute.name.max_health},Alex,a:b) !", K_ATTR, -3
    X "tag @s add x", "tag#1 S=x | ok:commands.tag.add.success.single(x,Alex) =1"
    X "tag @a remove x", "tag#1 A=1 S=x | tag#2 A=1 S=x | ok:commands.tag.remove.success.multiple(x,2) =2"
    X "tag @s add x", "tag#1 S=x | err:commands.tag.add.failed !", K_TAG, 0
    X "tag @s list", "ok:commands.tag.list.single.success(Alex,2,a, b) =2"
    X "tag @e list", "ok:commands.tag.list.multiple.success(2,2,a, b) =2"
    X "tag Steve list", "ok:commands.tag.list.multiple.empty(0) =0"
    X "item replace entity @s weapon.mainhand with stone 5", "slot#1 A=98 C=stone E=5 | ok:commands.item.entity.replace.success.single.known_item(1,Alex,chat.square_brackets({block.minecraft.stone})) =1"
    X "item replace entity @s weapon.mainhand with diamond_sword 2", "err:arguments.item.overstacked(minecraft:diamond_sword,1) !"
    X "item replace block 5 64 5 container.3 with stone", "slot A=3 B=1 C=stone E=1 at x=5.0 y=64.0 z=5.0 | ok:commands.item.block.replace.success.known_item(1,5,64,5,chat.square_brackets({block.minecraft.stone})) =1"
    X "item replace block 6 64 5 container.3 with stone", "err:commands.item.target.not_a_container(6,64,5) !"
    X "item replace block 5 64 5 container.30 with stone", "err:commands.item.target.no_such_slot(container.30) !"
    X "item replace entity @s weapon.offhand from block 5 64 5 container.0", "slot#1 A=99 C=stone E=5 | ok:commands.item.entity.replace.success.single(1,Alex) =1"
    XS "item replace entity @s weapon.offhand from block 5 64 5 container.0 a:b", "slot#1 A=99 C=stone E=5 T=a:b | ok:commands.item.entity.replace.success.single(1,Alex) =1"
    X "item replace entity @s weapon.offhand from block 6 64 5 container.0", "err:commands.item.source.not_a_container(6,64,5) !"
    X "item replace entity @s weapon.offhand from entity @e[type=pig] hotbar.0", "err:commands.item.source.no_such_slot(hotbar.0) !"
    XS "item modify entity @s weapon.mainhand a:b", "slot#1 A=98 C=diamond_sword E=1 T=a:b | ok:commands.item.entity.modify.success.single(1,Alex) =1"
    XS "item modify block 5 64 5 container.0 a:b", "slot B=1 C=stone E=5 T=a:b at x=5.0 y=64.0 z=5.0 | ok:commands.item.block.modify.success(1,5,64,5) =1"
    XS "loot give @s loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | lootat#1 | lootat#1 B=1 | ok:commands.drop.success.multiple(2) =2"
    XS "loot give @s loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | lootat#1 | ok:commands.drop.success.single(3,chat.square_brackets({block.minecraft.stone})) =1", K_LOOT, 1
    X "loot spawn 1 2 3 kill @n[type=pig]", "loot A=2 B=-1 C=3 at x=0.5 y=64.0 z=0.5 | lootat A=1 at x=1.5 y=2.0 z=3.5 | lootat A=1 B=1 at x=1.5 y=2.0 z=3.5 | ok:commands.drop.success.multiple_with_table(2,minecraft:x/y) =2"
    X "loot insert 5 64 5 mine 6 64 5", "loot A=3 B=-1 at x=6.0 y=64.0 z=5.0 | lootat A=2 at x=5.0 y=64.0 z=5.0 | lootat A=2 B=1 at x=5.0 y=64.0 z=5.0 | ok:commands.drop.success.multiple_with_table(2,minecraft:x/y) =2"
    XS "loot insert 6 64 5 loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | lootat A=2 at x=6.0 y=64.0 z=5.0 | err:commands.item.target.not_a_container(6,64,5) !"
    X "loot give @s kill @n[type=pig]", "loot A=2 B=-1 C=3 at x=0.5 y=64.0 z=0.5 | err:commands.drop.no_loot_table.entity({entity.minecraft.pig}) !", K_LOOT, -1
    X "loot give @s mine 6 64 5", "loot A=3 B=-1 at x=6.0 y=64.0 z=5.0 | err:commands.drop.no_loot_table.block({block.minecraft.dirt}) !", K_LOOT, -1
    XS "locate biome plains", "locate A=1 B=1 C=-1 S=minecraft:plains at y=64.0 | ok:commands.locate.biome.success(minecraft:plains,chat.square_brackets(chat.coordinates(10,70,-20)),23) =23"
    XS "locate structure mineshaft", "locate B=1 C=-1 S=minecraft:mineshaft at y=64.0 | ok:commands.locate.structure.success(minecraft:mineshaft,chat.square_brackets(chat.coordinates(10,~,-20)),22) =22"
    XS "locate structure mineshaft", "locate B=1 C=-1 S=minecraft:mineshaft at y=64.0 | err:commands.locate.structure.not_found(minecraft:mineshaft) !", K_LOCATE, 0
    X "help kill", "ok:%s(/kill [<targets>]) =1"
    X "help tp", "=0"
    X "help nosuch", "err:commands.help.failed !"
    X "nosuch", "err:command.unknown.command | at:command.context.here(,nosuch,/nosuch) !"
    X "give @s stone -1", "err:argument.integer.low(1,-1) | at:command.context.here(... @s stone ,-1,/give @s stone -1) !"
; execute
    X "execute run seed", "ok:commands.seed.success(chat.square_brackets(4242)) =4242"
    X "execute as @a run kill", "kill#1 | ok:commands.kill.success.single(Alex) | kill#2 | ok:commands.kill.success.single(Steve) =2"
    X "execute as @e[type=pig] run kill @s", "kill#3 | ok:commands.kill.success.single({entity.minecraft.pig}) =1"
    X "execute at Steve run setblock ~ ~ ~ stone", "ok:commands.setblock.success(10,64,0) | sets=1 10 64 0 stone m0 =1"
    X "execute positioned 3 64 3 run setblock ~ ~ ~ stone", "ok:commands.setblock.success(3,64,3) | sets=1 3 64 3 stone m0 =1"
    X "execute positioned as Steve run setblock ~1 ~ ~ stone", "ok:commands.setblock.success(11,64,0) | sets=1 11 64 0 stone m0 =1"
    X "execute positioned over motion_blocking run setblock ~ ~ ~ stone", "ok:commands.setblock.success(0,70,0) | sets=1 0 70 0 stone m0 =1"
    X "execute align y positioned ~ ~0.5 ~ run summon pig", "spawn A=pig at x=0.5 y=64.5 z=0.5 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute rotated 90 0 positioned ^ ^ ^2 run summon pig", "spawn A=pig at x=-1.5 y=64.0 z=0.5 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute anchored eyes positioned ^ ^ ^ run summon pig", "spawn A=pig at x=0.5 y=65.62000000476837 z=0.5 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute in the_nether run setblock 1 64 1 stone", "ok:commands.setblock.success(1,64,1) | sets=1 1 64 1 stone m0 =1"
    X "execute on vehicle run kill @s", "kill#3 | ok:commands.kill.success.single({entity.minecraft.pig}) =1"
    X "execute as Steve on vehicle run kill @s", "=0"
    X "execute summon pig run tag @s add x", "spawn A=pig B=1 at x=0.5 y=64.0 z=0.5 | tag#6 S=x | ok:commands.tag.add.success.single(x,{entity.minecraft.pig}) =1"
    X "execute if block 6 64 5 dirt run seed", "ok:commands.seed.success(chat.square_brackets(4242)) =4242"
    X "execute if block 6 64 5 stone run seed", "=0"
    X "execute unless block 6 64 5 stone", "ok:commands.execute.conditional.pass =1"
    X "execute if block 6 64 5 stone", "err:commands.execute.conditional.fail !"
    X "execute if entity @e[type=!player]", "ok:commands.execute.conditional.pass_count(3) =3"
    X "execute unless entity @e[type=pig]", "err:commands.execute.conditional.fail_count(1) !"
    X "execute if entity @e[tag=a]", "ok:commands.execute.conditional.pass_count(2) =2"
    X "execute if entity @e[distance=..5]", "ok:commands.execute.conditional.pass_count(2) =2"
    X "execute if entity @a[level=10..]", "ok:commands.execute.conditional.pass_count(1) =1"
    X "execute if entity @a[gamemode=creative]", "ok:commands.execute.conditional.pass_count(1) =1"
    X "execute if entity @e[x=3,y=64,z=0,dx=0,dy=0,dz=0]", "ok:commands.execute.conditional.pass_count(1) =1"
    X "execute if entity @e[limit=2,sort=nearest]", "ok:commands.execute.conditional.pass_count(2) =2"
    X "execute if dimension overworld", "ok:commands.execute.conditional.pass =1"
    X "execute if loaded 100 64 0", "err:commands.execute.conditional.fail !"
    X "execute if biome 1 64 1 plains", "ok:commands.execute.conditional.pass =1"
    X "execute if biome 1 64 1 desert", "err:commands.execute.conditional.fail !"
    X "execute if blocks 0 60 0 3 61 3 10 60 10 all", "ok:commands.execute.conditional.pass_count(32) =32"
    X "execute if blocks 4 64 4 7 64 7 14 64 14 masked", "err:commands.execute.conditional.fail !"
    X "execute if items entity @s weapon.mainhand diamond_sword", "ok:commands.execute.conditional.pass_count(1) =1"
    X "execute if items block 5 64 5 container.* *", "ok:commands.execute.conditional.pass_count(6) =6"
    X "execute if items block 5 64 5 container.* stone", "ok:commands.execute.conditional.pass_count(5) =5"
    X "execute as @a at @s run setblock ~ 65 ~ stone", "ok:commands.setblock.success(0,65,0) | ok:commands.setblock.success(10,65,0) | sets=2 10 65 0 stone m0 =2"
; more forms
    X "gamerule keep_inventory true", "ruled A=keep_inventory | ok:commands.gamerule.set(keep_inventory,true) =1"
    X "gamerule keep_inventory false", "err:commands.gamerule.not_set(keep_inventory,false) !"
    X "gamerule send_command_feedback false", "ruled A=send_command_feedback =0"
    X "gamerule max_command_forks 3", "ruled A=max_command_forks | ok:commands.gamerule.set(max_command_forks,3) =3"
    X "setblock 5 64 5 stone destroy", "ok:commands.setblock.success(5,64,5) | sets=2 5 64 5 stone m0 =1"
    X "setblock 6 64 5 stone replace", "ok:commands.setblock.success(6,64,5) | sets=1 6 64 5 stone m0 =1"
    X "fill 5 64 5 6 64 5 stone destroy", "ok:commands.fill.success(2) | sets=4 6 64 5 stone m0 =2"
    X "fill 5 64 5 7 64 5 stone strict", "ok:commands.fill.success(3) | sets=3 7 64 5 stone m2 =3"
    X "clone 6 64 5 6 64 5 7 64 5 replace move", "ok:commands.clone.success(1) | sets=2 7 64 5 dirt m0 =1"
    X "clone 5 64 5 7 64 5 6 64 5 replace force", "ok:commands.clone.success(3) | sets=3 8 64 5 air m0 =3"
    X "clone from the_nether 1 60 1 1 60 1 1 64 1", "ok:commands.clone.success(1) | sets=1 1 64 1 stone m0 =1"
    X "item replace entity @s container.0 with stone 2", "slot#1 C=stone E=2 | ok:commands.item.entity.replace.success.single.known_item(1,Alex,chat.square_brackets({block.minecraft.stone})) =1"
    X "item replace entity @a weapon.offhand with stone", "slot#1 A=99 C=stone E=1 | slot#2 A=99 C=stone E=1 | ok:commands.item.entity.replace.success.multiple.known_item(2,chat.square_brackets({block.minecraft.stone})) =2"
    X "item replace entity @s weapon.offhand with stone", "slot#1 A=99 C=stone E=1 | err:commands.item.target.failed.known_item(%s %s(1,minecraft:stone)) !", K_ITEMSET, 0
    X "item replace entity @n[type=pig] hotbar.0 with stone", "err:commands.item.target.no_such_slot(hotbar.0) !"
    XS "loot replace entity @s hotbar.0 loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | lootat#1 A=3 | lootat#1 A=3 B=1 C=1 E=1 | ok:commands.drop.success.multiple(2) =2"
    XS "loot replace block 5 64 5 container.0 1 loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | lootat A=4 at x=5.0 y=64.0 z=5.0 | ok:commands.drop.success.single(3,chat.square_brackets({block.minecraft.stone})) =1"
    XS "loot replace block 6 64 5 container.0 loot chests/x", "loot A=1 B=-1 T=minecraft:chests/x at x=0.5 y=64.0 z=0.5 | err:commands.item.target.not_a_container(6,64,5) !"
    X "loot give @s mine 6 64 5 mainhand", "loot A=3 B=diamond_sword at x=6.0 y=64.0 z=5.0 | lootat#1 | lootat#1 B=1 | ok:commands.drop.success.multiple_with_table(2,minecraft:x/y) =2"
    X "loot give @s fish gameplay/fishing 1 64 1 stone", "loot B=stone T=minecraft:gameplay/fishing at x=1.0 y=64.0 z=1.0 | lootat#1 | lootat#1 B=1 | ok:commands.drop.success.multiple(2) =2"
    X "execute store result block 5 64 5 Items int 1 run seed", "ok:commands.seed.success(chat.square_brackets(4242)) | store A=4242 S=Items T=int at x=5.0 y=64.0 z=5.0 V=1.0 =4242"
    X "execute store success entity @s Health float 2 run seed", "ok:commands.seed.success(chat.square_brackets(4242)) | store#1 A=1 B=1 C=1 S=Health T=float V=2.0 =4242"
    X "execute store result entity @s Health float 2 run setblock 1 63 1 stone", "store#1 C=1 S=Health T=float V=2.0 | err:commands.setblock.failed | sets=1 1 63 1 stone m0 !"
    X "execute as @a store success entity @s Health float 2 if entity @s[tag=a]", "ok:commands.execute.conditional.pass_count(1) | store#1 A=1 B=1 C=1 S=Health T=float V=2.0 | store#2 B=1 C=1 S=Health T=float V=2.0 =1"
    X "execute as @a if entity @s[tag=a] run say x", "all:chat.type.announcement(Alex,x) =1"
    X "execute as @e if entity @s[type=cow] run say x", "all:chat.type.announcement({entity.minecraft.cow},x) =1"
    X "execute if score @s a = @s a", "hook 66 | ok:commands.execute.conditional.pass =1"
    X "execute unless score @s a matches 1..", "hook 66 | err:commands.execute.conditional.fail !"
    XS "execute if predicate a:b", "hook 66 | ok:commands.execute.conditional.pass =1"
    X "execute if data entity @s Health", "hook 66 | ok:commands.execute.conditional.pass_count(77) =77"
    X "execute if entity @e[sort=furthest,limit=1,type=!cow] run seed", "ok:commands.seed.success(chat.square_brackets(4242)) =4242"
    X "kill @e[sort=furthest,limit=1,type=!cow]", "kill#4 | ok:commands.kill.success.single(Bob) =1"
    X "kill @e[sort=nearest,limit=2,distance=1..]", "kill#3 | kill#2 | ok:commands.kill.success.multiple(2) =2"
    X "kill @e[distance=3]", "kill#3 | ok:commands.kill.success.single({entity.minecraft.pig}) =1"
    X "kill @e[name=Bob]", "kill#4 | ok:commands.kill.success.single(Bob) =1"
    X "kill @e[name=!Bob,type=!player]", "kill#3 | kill#5 | ok:commands.kill.success.multiple(2) =2"
    X "kill @e[type=#skeletons]", "err:argument.entity.notfound.entity !"
    X "kill @p", "kill#1 | ok:commands.kill.success.single(Alex) =1"
    X "kill @a[y_rotation=170..190]", "err:argument.entity.notfound.entity !"
    X "kill @a[y_rotation=-10..10]", "kill#1 | kill#2 | ok:commands.kill.success.multiple(2) =2"
    X "kill Steve", "kill#2 | ok:commands.kill.success.single(Steve) =1"
    X "kill Nobody", "err:argument.entity.notfound.entity !"
    X "kill 01234567-89ab-0003-8899-aabbccdd0003", "kill#3 | ok:commands.kill.success.single({entity.minecraft.pig}) =1"
    X "kill @e[gamemode=!creative]", "kill#1 | ok:commands.kill.success.single(Alex) =1"
    X "kill @a[level=..5]", "kill#1 | ok:commands.kill.success.single(Alex) =1"
    X "kill @a[tag=!a]", "kill#2 | ok:commands.kill.success.single(Steve) =1"
    X "execute as @n[type=zombie] at @s run kill @p[distance=..10]", "=0"
    X "execute positioned 10 64 0 as @p run kill", "kill#2 | ok:commands.kill.success.single(Steve) =1"
    X "teammsg hi", "hook 45 =77"
    X "time of the_end set 5", "clock A=1 B=5 C=1 S=minecraft:the_end | ok:commands.time.set.absolute(minecraft:the_end,5) =5"
    X "time query day repetition", "clock A=5 S=minecraft:overworld T=minecraft:day | ok:commands.time.query.timeline.repetitions(minecraft:day,0) =0"
    X "tp @s 1 64 1 facing 1.5 64 5", "tp#1 A=1 at x=1.5 y=64.0 z=1.5 yaw=-7.62939453125E-6 | ok:commands.teleport.success.location.single(Alex,1.500000,64.000000,1.500000) =1"
    X "tp @s ^ ^ ^5", "tp#1 B=7 at x=0.5 y=64.0 z=5.5 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,5.500000) =1"
    X "execute store result score #x obj run seed", "ok:commands.seed.success(chat.square_brackets(4242)) | score A=4242 C=3 S=#x R=obj V=1.0 =4242"
    X "execute store result score @a obj run seed", "ok:commands.seed.success(chat.square_brackets(4242)) | score A=4242 C=3 S=Alex R=obj V=1.0 | score A=4242 C=3 S=Steve R=obj V=1.0 =4242"
    X "execute store success storage a:b x.y byte 1 store result bossbar a:c max run seed", "ok:commands.seed.success(chat.square_brackets(4242)) | store A=4242 C=4 T=max R=a:c V=1.0 | store A=1 B=1 C=2 S=x.y T=byte R=a:b V=1.0 =4242"
; places from local coordinates and the angles of "facing": the bits in execute_facing_tests.rs and
; local_coordinate_command_tests.rs, printed
    X "execute positioned 8.5 202.25 8.5 rotated 0 0 positioned ^0.75 ^0.5 ^1.25 run summon pig", "spawn A=pig at x=9.25 y=202.75 z=9.75 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute positioned 8.5 202.25 8.5 rotated 90 0 positioned ^0.75 ^0.5 ^1.25 run summon pig", "spawn A=pig at x=7.25 y=202.75 z=9.25 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute positioned 8.5 202.25 8.5 rotated 180 0 positioned ^0.75 ^0.5 ^1.25 run summon pig", "spawn A=pig at x=7.75 y=202.75 z=7.25 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute positioned 8.5 202.25 8.5 rotated 270 0 positioned ^0.75 ^0.5 ^1.25 run summon pig", "spawn A=pig at x=9.75 y=202.75 z=7.75 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute positioned 8.5 202.25 8.5 rotated 37.5 -22.25 positioned ^0.1 ^0.1 ^0.1 run summon pig", "spawn A=pig at x=8.546035614195949 y=202.3804163525306 z=8.604270311916832 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute positioned 8.5 202.25 8.5 rotated 123.75 47.125 positioned ^0.1 ^0.1 ^0.1 run summon pig", "spawn A=pig at x=8.326936343710246 y=202.24475402119754 z=8.50463153540385 | ok:commands.summon.success({entity.minecraft.pig}) =1"
    X "execute facing 1.5 64 -0.5 run tp @s ~ ~ ~ ~ ~", "tp#1 A=1 B=7 at x=0.5 y=64.0 z=0.5 yaw=-135.0 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,0.500000) =1"
    X "execute facing -0.5 64 -0.5 run tp @s ~ ~ ~ ~ ~", "tp#1 A=1 B=7 at x=0.5 y=64.0 z=0.5 yaw=135.0 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,0.500000) =1"
    X "execute facing 1.5 64 1.5 run tp @s ~ ~ ~ ~ ~", "tp#1 A=1 B=7 at x=0.5 y=64.0 z=0.5 yaw=-45.000003814697266 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,0.500000) =1"
    X "execute facing 3.5 64 4.5 run tp @s ~ ~ ~ ~ ~", "tp#1 A=1 B=7 at x=0.5 y=64.0 z=0.5 yaw=-36.8696403503418 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,0.500000) =1"
    X "execute facing 1.5 74 2.5 run tp @s ~ ~ ~ ~ ~", "tp#1 A=1 B=7 at x=0.5 y=64.0 z=0.5 yaw=-26.565032958984375 pitch=-77.39556121826172 | ok:commands.teleport.success.location.single(Alex,0.500000,64.000000,0.500000) =1"
    .quad 0, 0
.text
FN _main
    ENTER 16
    bl Lcatch
    bl _jm_init
.ifdef REALPACK
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP command: no data pack\n"
    bl _printf
    b 9f
1:
.endif
    CKCALL _cmd_init
    CKCALL _cmd_new
    adrp x9, Lcx@PAGE
    str x0, [x9, Lcx@PAGEOFF]
.ifdef REALPACK
    bl Lt_keys
    bl Lt_exec
    b 9f
.endif
    bl Lt_rows
    bl Lt_sugg
    bl Lt_vals
    bl Lt_text
    bl _rt_time_ns
    mov x19, x0
    bl Lt_exec
    bl Lt_fuzz
    bl _rt_time_ns
    sub x19, x0, x19
    MOV32 w9, 1000000
    udiv x19, x19, x9
    SHOW "random texts took %lld ms\n", x19, x19, x19
    CX_ x0
    CKCALL _cmd_free
9:  CSTR x0, "command"
    bl _t_done
    LEAVE
