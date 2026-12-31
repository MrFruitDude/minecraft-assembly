; Layouts of src/command.s: messages, parsed arguments, selectors and what the game connects.
; docs/PARITY-command.md explains them.

; KM: a message, also an error: a translation key and its arguments
.set KM_KEY, 0
.set KM_N, 8
.set KM_CUR, 12              ; error: UTF-16 cursor, -1 for an error without a place in the input
.set KM_A, 16                ; up to 8 arguments of 16 bytes: u64 type, u64 value
.set KM_SIZE, 144
.set A_STR, 0                ; cstr
.set A_INT, 1                ; i64
.set A_DBL, 2                ; f64 as Double.toString
.set A_FLT, 3                ; f32 as Float.toString
.set A_KEY, 4                ; translation key
.set A_MSG, 5                ; KM*
.set A_FIX6, 6               ; f64 as %f

; AV: one parsed node, literal or argument
.set AV_NODE, 0              ; u32
.set AV_ROOT, 4              ; u32 node its context starts from
.set AV_S, 8                 ; text it covers, pointers into the input
.set AV_E, 16
.set AV_PREV, 24
.set AV_I, 32                ; value: i64, f64, id, cstr or SL*
.set AV_P, 40
.set AV_X, 48                ; coordinates; rotation yaw, pitch
.set AV_Y, 56
.set AV_Z, 64
.set AV_F, 72                ; u32 bit 0-2 x y z relative, 3 local
.set AV_CTX, 76              ; u32 1 on the first node after a redirect
.set AV_SIZE, 80

; SL: a selector. SF: one filter in its list
.set SL_KIND, 0              ; u32 'a' 'e' 'n' 'p' 'r' 's', 0 a name or UUID
.set SL_LIMIT, 4             ; u32
.set SL_SORT, 8              ; u32 0 any, 1 nearest, 2 furthest, 3 random
.set SL_ENTS, 12             ; u32 may give entities that are no players
.set SL_NAME, 16             ; player name, or NULL
.set SL_UUID, 24             ; u32 1 = by UUID, in the next two
.set SL_USED, 28             ; u32 options seen, by O_* bit
.set SL_UHI, 32
.set SL_ULO, 40
.set SL_FILT, 48             ; SF*
.set SL_DIST, 56             ; lo, hi f64, has lo, has hi u32
.set SL_LEVEL, 80            ; the same with i64
.set SL_XROT, 104
.set SL_YROT, 128
.set SL_POS, 152             ; f64 x y z, given when O_X.. are used
.set SL_DELTA, 176
.set SL_STATE, 200           ; u8 each: name, gamemode, team, type: 0 none, 1 one positive, 2 negatives
.set SL_SIZE, 208
.set SF_NEXT, 0
.set SF_KIND, 8              ; u32 O_*
.set SF_NEG, 12              ; u32
.set SF_STR, 16
.set SF_ID, 24               ; i64 type id or TG index
.set SF_SIZE, 64             ; +32: bounds of a score
; options in the order of the suggestions
.set O_NAME, 0
.set O_DIST, 1
.set O_LEVEL, 2
.set O_X, 3
.set O_DX, 6
.set O_XROT, 9
.set O_YROT, 10
.set O_LIMIT, 11
.set O_SORT, 12
.set O_GAMEMODE, 13
.set O_TEAM, 14
.set O_TYPE, 15
.set O_TAG, 16
.set O_NBT, 17
.set O_SCORES, 18
.set O_ADV, 19
.set O_PRED, 20
.set O_N, 21

; KV: a block property that was given
.set KV_NEXT, 0
.set KV_KEY, 8
.set KV_VAL, 16

; ---------------------------------------------------------------- what the game connects (docs/PARITY-command.md)
; KC: callbacks. Each gets KC_USER first. A NULL one makes the commands that need it fail with
; command.failed
.set KC_USER, 0
.set KC_LIST, 8              ; (user, w1 list L_*, w2 i) -> cstr or NULL past the end
.set KC_LOOK, 16             ; (user, w1 0 block 1 point, x2 f64 out[3]) -> w0 1 when something is looked at
.set KC_ENTS, 24             ; (user, w1 i) -> u64 entity handle, 0 past the last. Players first, in join order
.set KC_VIEW, 32             ; (user, x1 handle, x2 KE*) -> w0 1, 0 when it is gone
.set KC_TEST, 40             ; (user, x1 handle, x2 SF*) -> w0 1 when the filter matches (tag, team, nbt, ...)
.set KC_SAY, 48              ; (user, x1 handle of the reader or 0, x2 KM*, w3 SAY_*)
.set KC_RULES, 56            ; i32* game rule values (_rules_init), not a function
.set KC_GET, 64              ; (user, x1 dimension cstr, w2 x, w3 y, w4 z) -> w0 state, -1 not loaded, -2 outside
.set KC_SET, 72              ; (user, x1 dimension, w2 x, w3 y, w4 z, w5 state, x6 NBT text or NULL, w7 BM_*) -> w0 1 changed
.set KC_HOOK, 80             ; (user, x1 CX*, x2 CS*, w3 C_*, x4 AV* last) -> x0 result, HOOK_NO when it knows it not
.set KC_OP, 88               ; K_* operations: (user, x1 handle, x2 QA*) -> x0
.set HOOK_NO, -0x7fffffff00000000    ; no result can be this: they are i32
; operations, from KC_OP on, 8 bytes each. Unless it says so they give 1 for done, 0 for not
.set K_GIVE, 0               ; A item, B count, S components or NULL
.set K_CLEAR, 1              ; A item or -1, B at most (-1 all, 0 only count), C TG index or -1, S tests or NULL -> how many
.set K_TP, 2                 ; P x y z, D dimension, F yaw pitch, A 1 = turned too, B bits x y z that keep their speed
.set K_KILL, 3
.set K_SPAWN, 4              ; A type, B 1 = for "execute summon" (yaw 0), P, D, S NBT or NULL (it keeps its own rotation) -> handle, 0 failed, -1 UUID taken, -2 peaceful
.set K_EFFECT, 5             ; A effect, B ticks (-1 for ever), C amplifier, E 1 = hide particles
.set K_UNEFFECT, 6           ; A effect or -1 for all
.set K_MODE, 7               ; A game mode -> 0 when it already had it
.set K_XP, 8                 ; A 0 add 1 set 2 query, B amount, C 0 points 1 levels -> amount; -1 when too many points
.set K_ENCHANT, 9            ; A enchantment, B level -> 1, -1 not living, -2 no item, -3 not for that item, C = item
.set K_DAMAGE, 10            ; V amount, A type, P place if B is 1, C direct entity, E cause
.set K_ATTR, 11              ; A attribute, B C_ATTR_* - C_ATTR_GET, V value (in and out), S modifier id, C operation
                             ; -> 1, -1 no such attribute here, -2 not living, -3 no modifier or already there
.set K_TAG, 12               ; A 0 add 1 remove, S name. A 2: C i -> cstr, the i-th tag, or NULL
.set K_ITEMGET, 13           ; one slot: A slot, B 1 = the block at P in D -> 1 with C item, E count, S components; -1 no such slot, -2 no container
.set K_ITEMSET, 14           ; A slot, B as above, C item, E count, S components, T modifier or NULL -> 1, 0 not taken, -1, -2 as above
.set K_SPAWNPOINT, 15        ; P, D, F
.set K_WORLDSPAWN, 16        ; P, D, F
.set K_DIFFICULTY, 17        ; A 0-3 set, -1 ask -> what it is, or -1 when it was that already
.set K_DEFMODE, 18           ; A game mode -> how many players it was changed for
.set K_SEED, 19              ; -> the seed
.set K_CLOCK, 20             ; see below
.set K_GAMETIME, 21
.set K_WEATHER, 22           ; A 0 clear 1 rain 2 thunder, B ticks or -1 -> ticks
.set K_SOUND, 23             ; S sound, A source, P, V volume, W pitch, U minimum volume -> 0 too far away
.set K_STOPSOUND, 24         ; S sound or NULL, A source or -1
.set K_PARTICLE, 25          ; A type, S options or NULL, P, V.. see QA_X, W speed, B count, C 1 = force -> players reached
.set K_TITLE, 26             ; A 0 clear 1 reset 2 title 3 subtitle 4 actionbar 5 times, S text, B C E times
.set K_TELLRAW, 27           ; S text component
.set K_LOOTAT, 28            ; see below
.set K_LOCATE, 29            ; A 0 structure 1 biome 2 poi, B id or -1, C TG index or -1, S name or #tag, P from -> 1 with P the place and S its id
.set K_RELATION, 30          ; A 0 owner 1 leasher 2 target 3 attacker 4 vehicle 5 controller 6 origin 7 passengers, B i -> handle or 0
.set K_HEIGHT, 31            ; A height map, P -> V the height
.set K_BIOME, 32             ; P, D -> biome id
.set K_BLOCKNBT, 33          ; P, D, S NBT text -> 1 when the block entity has it
.set K_STORE, 34             ; "execute store", but for scores: A value, B 1 when it is the success, V scale, C where: 0 block
                             ; at P, 1 entity, 2 storage R (these: S path, T int float short long double byte), 4 bossbar R
                             ; (T value max)
.set K_RULED, 35             ; A rule index: its value has changed
.set K_COPYBE, 36            ; A 0 keep the block entity at P in D as number B, 1 put number B at P, 2 forget all,
                             ; 3 -> 1 when those at P in D and X in S are the same
.set K_UPDATE, 37            ; P, D, A old state: tell the neighbours of a block (not needed)
.set K_LOOT, 38              ; A 0 fish 1 loot 2 kill 3 mine, T table, C entity killed, B tool or -1, S its components, P the
                             ; source's place, but for fish and mine the low corner of the block (fish: loot origin 0.5 further): rolls and keeps the stacks -> how many, S the table's id; -1 no table
.set K_ITEMTEST, 39          ; S tests, C item, E count, T components -> 1 when they hold
.set K_MAXPLAYERS, 40        ; -> how many can play (8 when not given)
.set K_SCORE, 41             ; "execute store ... score": A value, B, C as K_STORE, S the holder's name, R objective. Which
                             ; holders: KC_HOOK gets C_STORE before the inner command runs -> x0 {cstr name, 0}[], w1 how many
.set K_CRITERION, 42         ; S what was typed -> its canonical name (cstr, copied at once), 0 no such criterion
.set K_N, 43
; K_CLOCK, by A: S names the clock, except for CLK_DEFAULT
.set CLK_GET, 0              ; -> its ticks
.set CLK_SET, 1              ; B ticks, C 1 = the part of a tick is dropped
.set CLK_PAUSE, 2            ; B 1 stop 0 go on -> 0 when it was so
.set CLK_RATE, 3             ; V -> 0 when it was so
.set CLK_DEFAULT, 4          ; -> cstr, the clock of dimension D, or NULL
.set CLK_PERIOD, 5           ; T timeline -> its period, 0 for none, -1 when it runs by another clock
.set CLK_MARKER, 6           ; T marker, B ticks now -> ticks to set, C 1 = it is that time now; -1 no such marker
; K_LOOTAT, by A: puts the B-th stack of K_LOOT somewhere -> 1 with C item, E count of it, 0 no room or none,
; -2 no container. An entity's handle comes with 0 and 3
.set LO_GIVE, 0
.set LO_SPAWN, 1             ; at P
.set LO_INSERT, 2            ; into the block at P
.set LO_ENTITY, 3            ; into slot C of the entity; past the last stack the slot is emptied
.set LO_BLOCK, 4             ; into slot C of the block at P

; QA: arguments of an operation
.set QA_A, 0                 ; i64
.set QA_B, 8
.set QA_C, 16
.set QA_E, 24
.set QA_S, 32                ; cstr
.set QA_T, 40
.set QA_D, 48                ; dimension, cstr
.set QA_R, 56
.set QA_P, 64                ; f64 x y z
.set QA_X, 88                ; f64 x y z, a second place
.set QA_V, 112               ; f64
.set QA_W, 120
.set QA_U, 128
.set QA_F, 136               ; f32 yaw pitch
.set QA_SIZE, 144

; CS: who and where a command runs
.set CS_ENT, 0               ; handle, 0 = not an entity
.set CS_X, 8                 ; f64
.set CS_Y, 16
.set CS_Z, 24
.set CS_YAW, 32              ; f32
.set CS_PITCH, 36
.set CS_DIM, 40              ; cstr
.set CS_NAME, 48             ; cstr
.set CS_EYES, 56             ; u32 anchor: 0 feet, 1 eyes
.set CS_STORE, 64            ; used inside: what "store" is waiting for the result. Zero
.set CS_SILENT, 72           ; u32 1 = nothing is said
.set CS_SIZE, 80

; KE: an entity as commands see it
.set KE_TYPE, 0              ; u32
.set KE_FLAGS, 4             ; 1 player, 2 alive, 4 living
.set KE_X, 8                 ; f64
.set KE_Y, 16
.set KE_Z, 24
.set KE_YAW, 32              ; f32
.set KE_PITCH, 36
.set KE_BOX, 40              ; f64 min x y z, max x y z
.set KE_EYE, 88              ; f32 height
.set KE_LEVEL, 92            ; i32
.set KE_MODE, 96             ; u32
.set KE_NAME, 104            ; cstr
.set KE_DIM, 112             ; cstr
.set KE_UHI, 120             ; u64 UUID halves
.set KE_ULO, 128
.set KE_SIZE, 144

.set SHOW_LINE, 256          ; for _srv_show beside the K_*: {cstr, u32 0xRRGGBB}, a line in the chat, the font's own codes in it
; lists of KC_LIST
.set L_PLAYERS, 1
.set L_LOOKED, 2             ; UUID of the entity looked at
.set L_DIMS, 3
.set L_OBJECTIVES, 4
.set L_STORAGES, 5
.set L_BOSSBARS, 6
.set L_STOPWATCHES, 7
.set L_FUNCTIONS, 8
.set L_MARKERS, 9            ; time markers
.set L_TEAMS, 10
.set L_TRIGGERS, 11          ; objectives the player may trigger now
.set L_ENABLE, 12            ; trigger objectives that "targets" of the line being typed could still be enabled for
.set L_CRITERIA, 13
.set L_RECIPES, 14
.set L_ADVANCEMENTS, 15
.set L_ADVCRIT, 16           ; criteria of the "advancement" of the line being typed
.set L_SCHEDULES, 17         ; from here on: func.s and predicate.s
.set L_PACKS_ON, 18          ; data packs, as they are typed: in quotes when they need them
.set L_PACKS_OFF, 19
.set L_PREDICATES, 20
.set L_TEMPLATES, 21         ; structure templates of the game: placecmd.s
.set L_N, 22
; kinds of KC_SAY
.set SAY_OK, 0               ; feedback of a command
.set SAY_ERR, 1              ; red
.set SAY_ALL, 2              ; chat for everybody
.set SAY_TO, 3               ; for that reader, plain
.set SAY_WHISPER, 4          ; for that reader, gray italic
.set SAY_PLACE, 5            ; under an error: command.context.here with the text before it (gray), the
                             ; rest (red, underlined) and the whole line, which a click writes again
; block modes of KC_SET
.set BM_REPLACE, 0
.set BM_DESTROY, 1           ; the old block breaks with its drops
.set BM_STRICT, 2            ; without updates

; commands: what _cmd_parse gives and KC_HOOK gets
.set C_HELP, 1
.set C_GAMEMODE, 2
.set C_DEFMODE, 3
.set C_GIVE, 4
.set C_TP_LOC, 5
.set C_TP_DEST, 6
.set C_TPS_LOC, 7
.set C_TPS_DEST, 8
.set C_TIME_SET, 9
.set C_TIME_MARK, 10
.set C_TIME_ADD, 11
.set C_TIME_PAUSE, 12
.set C_TIME_RESUME, 13
.set C_TIME_RATE, 14
.set C_TIME_QTIME, 15
.set C_TIME_QLINE, 16
.set C_TIME_QREP, 17
.set C_TIME_QGAME, 18
.set C_WEATHER, 19
.set C_KILL, 20
.set C_EFF_CLEAR, 21
.set C_EFF_GIVE, 22
.set C_ENCHANT, 23
.set C_SUMMON, 24
.set C_SETBLOCK, 25
.set C_FILL, 26
.set C_CLONE, 27
.set C_XP, 28
.set C_GAMERULE, 29
.set C_DIFFICULTY, 30
.set C_SEED, 31
.set C_VERSION, 32
.set C_SPAWNPOINT, 33
.set C_WORLDSPAWN, 34
.set C_CLEAR, 35
.set C_LOC_STRUCT, 36
.set C_LOC_BIOME, 37
.set C_LOC_POI, 38
.set C_SAY, 39
.set C_ME, 40
.set C_MSG, 41
.set C_LIST, 42
.set C_TELLRAW, 43
.set C_TITLE, 44
.set C_TEAMMSG, 45
.set C_DAMAGE, 46
.set C_PLAYSOUND, 47
.set C_STOPSOUND, 48
.set C_PARTICLE, 49
.set C_ATTR_GET, 50
.set C_ATTR_BSET, 51
.set C_ATTR_BGET, 52
.set C_ATTR_BRESET, 53
.set C_ATTR_MADD, 54
.set C_ATTR_MREM, 55
.set C_ATTR_MGET, 56
.set C_TAG_ADD, 57
.set C_TAG_REMOVE, 58
.set C_TAG_LIST, 59
.set C_ITEM, 60
.set C_ITEM_MOD, 61
.set C_LOOT_FISH, 62
.set C_LOOT_LOOT, 63
.set C_LOOT_KILL, 64
.set C_LOOT_MINE, 65
.set C_EXECUTE, 66
.set C_STORE, 67             ; no command: "execute store ... score" asks for its holders
.set C_OBJ_LIST, 68          ; from here to C_TRIGGER: scorecmd.s
.set C_OBJ_ADD, 69
.set C_OBJ_NAME, 70
.set C_OBJ_RENDER, 71
.set C_OBJ_AUTO, 72
.set C_OBJ_FORMAT, 73
.set C_OBJ_REMOVE, 74
.set C_OBJ_SLOT, 75
.set C_SC_LIST, 76
.set C_SC_SET, 77
.set C_SC_ADD, 78
.set C_SC_REMOVE, 79
.set C_SC_GET, 80
.set C_SC_RESET, 81
.set C_SC_ENABLE, 82
.set C_SC_NAME, 83
.set C_SC_FORMAT, 84
.set C_SC_OP, 85
.set C_TM_LIST, 86
.set C_TM_ADD, 87
.set C_TM_REMOVE, 88
.set C_TM_EMPTY, 89
.set C_TM_JOIN, 90
.set C_TM_LEAVE, 91
.set C_TM_NAME, 92
.set C_TM_COLOR, 93
.set C_TM_FIRE, 94
.set C_TM_SEE, 95
.set C_TM_VIS, 96
.set C_TM_DVIS, 97
.set C_TM_COLL, 98
.set C_TM_PREFIX, 99
.set C_TM_SUFFIX, 100
.set C_TRIGGER, 101
.set C_RECIPE, 102
.set C_ADVANCE, 103          ; advcmd.s
.set C_DATA_MERGE, 104      ; datacmd.s
.set C_DATA_GET, 105
.set C_DATA_REMOVE, 106
.set C_DATA_MODIFY, 107
.set C_DATA_CAN, 108         ; no command: fails when the block of "execute store ... block" has no data
.set C_RETURN, 109
.set C_RETFAIL, 110
.set C_FUNCTION, 111         ; from here to C_PACK_OFF: func.s
.set C_FN_BATCH, 112         ; no command: x0 1 when "function" is a plain one, whose sources all say first that they start
.set C_FN_START, 113         ; no command: it says so for one source
.set C_SCHEDULE, 114
.set C_UNSCHEDULE, 115
.set C_RELOAD, 116
.set C_PACKS, 117
.set C_PACK_ON, 118
.set C_PACK_OFF, 119
.set C_RAID, 120             ; only in a test build
.set C_WB_GET, 121            ; from here to C_WB_WTIME: border.s
.set C_WB_ADD, 122
.set C_WB_SET, 123
.set C_WB_CENTER, 124
.set C_WB_AMOUNT, 125
.set C_WB_BUFFER, 126
.set C_WB_WDIST, 127
.set C_WB_WTIME, 128
.set C_DLG_SHOW, 129          ; dlgcmd.s
.set C_DLG_CLEAR, 130
.set C_PLACE_JIG, 131         ; placecmd.s
.set C_PLACE_STRUCT, 132
.set C_PLACE_FEAT, 133
.set C_PLACE_TMPL, 134
.set C_PLACE_STRICT, 135       ; a template with "strict"
.set C_N, 136
; a CX's bytes, for _cmd_child
.set CX_SIZE, 512
; _cx_callback(w0 one of these, w1 value): what "execute store" gets in place of the command's own result
.set CB_NONE, 1              ; nothing
.set CB_GOOD, 2              ; success with that value
.set CB_FAIL, 3              ; failure
; what a function returned, by _cmd_child_end
.set RET_NONE, 0
.set RET_VALUE, 1
.set RET_FAIL, 2

; what gamecmd.s has for the players of an opened world, besides K_*: _srv_show(w0 who, w1 one of these, x2 data)
.set SHOW_DIALOG, 257         ; {cstr its name in the registry or NULL, u8 *NBT, u64 its bytes}: the NBT without the root's name
.set SHOW_NODIALOG, 258       ; 0
; first thing in a function of x0-x2 whose x\h is a handle (or 0): for a player whose turn it is not, the function runs in that
; player's turn and comes back with its x0; 0 when that player has left. For everybody else nothing happens
.macro INTURN h
    tbz x\h, #32, Linturn\@
    mov w11, w\h
    adr x12, Linturn\@
    b _gc_turn_call
Linturn\@:
.endm
; ND: one node of the command tree
.set ND_NAME, 0
.set ND_KIND, 8              ; u8 0 root, 1 literal, 2 argument
.set ND_DEPTH, 9             ; u8
.set ND_ARG, 10              ; u8 T_*
.set ND_PERM, 11             ; u8 permission level
.set ND_CMD, 12              ; u16 command it runs, 0 none
.set ND_FLAGS, 14            ; u16 F_*
.set ND_LO, 16               ; bounds as i64 or f64, or a pointer to names or a registry name
.set ND_HI, 24
.set ND_CHILD, 32            ; u16 first child, next sibling, redirect target. Linked by _cmd_init
.set ND_NEXT, 34
.set ND_REDIR, 36            ; 65535 none
.set ND_RNAME, 40            ; name of the redirect target at the top level, "" the root, NULL none
.set ND_SIZE, 48
.set F_LO, 16                ; has a lower bound
.set F_HI, 32
; NP: what _cmd_node_net says is written behind an argument's type
.set NP_NONE, 0
.set NP_INT, 1               ; a byte, F_LO 1 and F_HI 2, and those bounds: from here to NP_DOUBLE
.set NP_FLOAT, 2
.set NP_DOUBLE, 3
.set NP_BYTE, 4
.set NP_REG, 5               ; the name of a registry
.set NP_KEYS, 6              ; the number of a set of context keys
