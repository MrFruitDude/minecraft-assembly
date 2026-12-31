; Commands in the running game: fills command.s's callback table (KC) with the real modules, runs the lines the
; player types, keeps the game rules and hands them to the modules that read them, and runs the clocks and the
; weather. docs/PARITY-gamecmd.md has the interface and what is missing. Main thread.
;
; What each operation does follows crates/horizon-client/src/game/administration/commands/ in Horizon: give.rs,
; clear.rs, tp_motion.rs, summon.rs, mod.rs (kill, setblock, xp), effects.rs, weather in terrain_cmds and the
; clocks in interface/chat.rs.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.include "blk.inc"
.include "command.inc"
.include "score.inc"
.include "ui.inc"
.include "advance.inc"
.include "rules.inc"
.comm _spf_radius,4,2                       ; spawnfind.s: the rule respawn_radius
.comm _srv_active,4,2                       ; serve.s: 1 = the world is open for others
.comm _srv_who,4,2                          ; serve.s: whose turn it is, 0 the host's

; nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NI_ELEM, 16
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_BYTE, 1
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set TAG_LONGS, 12
; options.s
.set RL_NAME, 0
.set RL_TYPE, 16
; explode.s, _xpl_rules
.set XR_GRIEF, 1
.set XR_BLOCKDECAY, 2
.set XR_MOBDECAY, 4
.set XR_TNTDECAY, 8
.set XR_TNT, 16
.set XR_NOMONSTERS, 32
; vitals.s, _vit_rules
.set VR_KEEPINV, 1
.set VR_NOREGEN, 2
.set VR_NOFALL, 4
.set VR_NODROWN, 8
.set VR_NOFIRE, 16
.set VR_NOFREEZE, 32
; spawn.s, _spawn_env
.set SE_RULES, 16
; loot.s
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_RNG, 32
.set LC_RNGKIND, 40
.set LC_STATE, 44
.set LC_TOOL, 48
.set LC_LUCK, 56
.set LC_FLAGS, 72
.set LC_DAMAGE, 68
.set LC_THIS, 80
.set LC_ATTACKER, 88
.set LC_DIRECT, 96
.set LC_SIZE, 160
.set LCF_POS, 1
.set LCF_PLAYER, 2
.set LT_MAIN, 24             ; loot.s's LE, renamed: entity.s has an LE of its own
.set LT_ESIZE, 48
.set LEF_LIVING, 1

; gc_clocks
.set CO_TICKS, 0
.set CO_RATE, 8
.set CO_PART, 12
.set CO_STOP, 16
.set CO_NEW, 20                              ; u32: no ticks were read for it
.set CO_SIZE, 24

.set RX_TIME, 0                              ; the first rows of gc_rows
.set RX_WEATHER, 1
.set RX_MOBDROPS, 2
.set RX_BLOCKDROPS, 3
.set PLAYER_ID, 0x7fffffff   ; EN_OWNER of what belongs to the local player
.set H_PLAYER, 1 << 32       ; entity handles of commands: H_PLAYER + a player as in _srv_who (0 = the host), or H_ENT + EN_ID
.set H_ENT, 1 << 33
.set MAXKEEP, 256            ; stacks kept for one command
.set MAXTAGS, 1024
.set MAXMARK, 32
.set KEEP_MARK, 1            ; first byte of a K_ITEMGET "components" text: a number of a kept stack follows

.globl _gc_say_fn, _gc_defmode
.data
.p2align 3
_gc_say_fn: .quad 0                          ; fn(cstr, w1 0xRRGGBB), 0 = nobody listens
_gc_defmode: .long 0                         ; game mode of new players
.zerofill __DATA,__bss,gc_pl,8,3
.zerofill __DATA,__bss,gc_lvl,8,3
.zerofill __DATA,__bss,gc_cx,8,3
.zerofill __DATA,__bss,gc_kc,KC_OP+8*K_N,3
.zerofill __DATA,__bss,gc_text,8192,4
.zerofill __DATA,__bss,gc_ids,8,3            ; i32[]: the entities of the running selector
.zerofill __DATA,__bss,gc_nids,4,2
.set MAXWHO, 32                              ; players, the host and the guests
.zerofill __DATA,__bss,gc_whos,4*MAXWHO,2    ; u32[]: the players of the running selector, 0 the host, else the entity id
.data
.p2align 2
gc_nwho: .long 1
.zerofill __DATA,__bss,gc_typist,4,2         ; who typed the line that runs: _gc_say_fn is that player's. 0 the host, or nobody
.zerofill __DATA,__bss,gc_sguest,4,2         ; 1: _gc_suggestion gives a guest's completions, gc_sn of them
.zerofill __DATA,__bss,gc_sn,4,2
.zerofill __DATA,__bss,gc_gcx,8,3            ; the CX of guests' lines and completions: the host may be typing in the other one
.zerofill __DATA,__bss,gc_capids,4,2
.zerofill __DATA,__bss,gc_keep,MAXKEEP*SK_SIZE,3
.zerofill __DATA,__bss,gc_nkeep,4,2
.zerofill __DATA,__bss,gc_keep0,4,2      ; those before it belong to a command that waits for a function
.zerofill __DATA,__bss,gc_keepnames,MAXKEEP*8,3
.zerofill __DATA,__bss,gc_nw,NW_SIZE,3        ; NBT made from the text of a command
.zerofill __DATA,__bss,gc_tags,8,3            ; malloc'd {u32 EN_ID or 0 the player, cstr}[gc_captags], 0 before the first
; what commands changed: one record for each attribute of someone
.set AR_ID, 0                                ; EN_ID, 0 = the player
.set AR_WHICH, 4
.set AR_BASE, 8                              ; f64, with AR_HAS
.set AR_HAS, 16                              ; 1 = the base is set
.set AR_N, 20                                ; modifiers
.set AR_DEF, 24                              ; f64 the base without a command
.set AR_LIVE, 32                             ; f64 what a mob's value was before the first of them
.set AR_ROW, 40                              ; const AA*
.set AR_MODS, 48
.set MOD_AMT, 0                              ; f64
.set MOD_OP, 8                               ; 0 add_value, 1 add_multiplied_base, 2 add_multiplied_total
.set MOD_ID, 16
.set MOD_IDCAP, 80
.set MOD_SIZE, 96
.set AR_MAXMODS, 8
.set AR_SIZE, AR_MODS + AR_MAXMODS*MOD_SIZE
.set MAXAR, 256
.zerofill __DATA,__bss,gc_ars,AR_SIZE*MAXAR,3
.zerofill __DATA,__bss,gc_nar,4,2
.zerofill __DATA,__bss,gc_dead,4,2           ; the player was seen dead
.zerofill __DATA,__bss,gc_attnv,NV_SIZE,3    ; the player's list as loaded
.zerofill __DATA,__bss,gc_attmem,8,3
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _gc_seat
_gc_seat:
    .quad gc_dead, 4
    .quad gc_attnv, NV_SIZE
    .quad gc_attmem, 8
    .quad 0
.zerofill __DATA,__bss,gc_nbtw,8,3           ; who had the player's save hooks before
.zerofill __DATA,__bss,gc_nbtr,8,3
.zerofill __DATA,__bss,gc_ntags,4,2
.zerofill __DATA,__bss,gc_captags,4,2
.zerofill __DATA,__bss,gc_nopeace,512,3       ; by entity type: 1 = not in peaceful
.zerofill __DATA,__bss,gc_marks,MAXMARK*24,3  ; {cstr name, i64 ticks, u32 period, u32 shown}
.zerofill __DATA,__bss,gc_nmarks,4,2
.zerofill __DATA,__bss,gc_lines,MAXMARK*24,3  ; timelines: {cstr name, cstr clock, i64 period}
.zerofill __DATA,__bss,gc_nlines,4,2
; clocks, overworld and the_end: {i64 ticks (the overworld's are LVL_DAYTIME), f32 rate, f32 part of a tick, u32 stopped, 0}
.zerofill __DATA,__bss,gc_clocks,2*24,3
.zerofill __DATA,__bss,gc_rx,64*4,2           ; rule indexes by RX_*
.zerofill __DATA,__bss,gc_lc,LC_SIZE,3
.zerofill __DATA,__bss,gc_le,2*LT_ESIZE,3
.zerofill __DATA,__bss,gc_first,4,2           ; the kept stacks of the last K_LOOT begin here
.zerofill __DATA,__bss,gc_nloot,4,2
.zerofill __DATA,__bss,gc_be,8,3              ; K_COPYBE: NW[], block entities kept by number
.zerofill __DATA,__bss,gc_nbe,4,2
.zerofill __DATA,__bss,gc_ptype,4,2          ; entity type of a player, an item, an orb
.zerofill __DATA,__bss,gc_itype,4,2
.zerofill __DATA,__bss,gc_dkill,4,2          ; damage types generic_kill, magic
.zerofill __DATA,__bss,gc_dmagic,4,2
.zerofill __DATA,__bss,gc_xheal,4,2          ; effects instant_health, instant_damage
.zerofill __DATA,__bss,gc_xharm,4,2
.zerofill __DATA,__bss,gc_undead,4,2         ; tag inverted_healing_and_harm
.zerofill __DATA,__bss,gc_leaves,4,2
.zerofill __DATA,__bss,gc_smobkills,4,2       ; statistic mob_kills
.zerofill __DATA,__bss,gc_motion,4,2
.zerofill __DATA,__bss,gc_death,8,3          ; the death hook that was there

.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm
.macro STW r, s                              ; clobbers x17
    adrp x17, \s@PAGE
    str w\r, [x17, \s@PAGEOFF]
.endm
.macro STX r, s
    adrp x17, \s@PAGE
    str x\r, [x17, \s@PAGEOFF]
.endm
; \r = its record in SEC_ENTTYPES, \t the type (w), \b the section
.macro ETREC r, b, t
    ubfiz \r, \t, #6, #32
    add \r, \b, \r
.endm
; first thing in a function of x0-x2 whose x\h is a handle: is it a player whose turn it is not, the function runs in that player's
; turn (Lturn) and comes back with its x0. For the player whose turn it is, and so always with one player, nothing happens
.macro OPTURN h=1
    tbz x\h, #32, Lown\@
    mov w17, w\h
    adr x16, Lown\@
    b Lturn
Lown\@:
.endm
; an operation: x19 = QA*, x20 = handle, x21 = PL*, x22 = LVL*
.macro OPENTER locals=0
    OPTURN
    ENTER \locals
    mov x19, x2
    mov x20, x1
    LDX 21, gc_pl
    LDX 22, gc_lvl
.endm
.macro RET0
    mov x0, #0
    LEAVE
.endm
.macro RET1
    mov x0, #1
    LEAVE
.endm
; the command ends here with that text in red
.macro ABORT text
    CSTR x1, "\text"
    b Labort
.endm
.text
Labort:                                      ; x1 text
    LDX 0, gc_cx
    b _cmd_abort

; Lturn(w17 who, x16 function, x0-x2 its arguments) -> x0: see OPTURN. 0 when that player has left. An error must not unwind the
; stack past _srv_as, or the variables of two players would stay changed about: it is caught inside and goes on from here
.set TU_ARG, 16                              ; x0-x2 and the function; then the result, and 0 not run 1 done 2 an error
.set TU_SIZE, 64
Lturn:
    LDW 9, _srv_who
    cmp w9, w17
    b.ne 1f
    br x16
1:  stp x29, x30, [sp, #-TU_SIZE]!
    mov x29, sp
    stp x0, x1, [sp, #TU_ARG]
    stp x2, x16, [sp, #TU_ARG+16]
    stp xzr, xzr, [sp, #TU_ARG+32]
    mov w0, w17
    adr x1, Lturnin
    add x2, sp, #TU_ARG
    bl _srv_as
    ldp x0, x9, [sp, #TU_ARG+32]
    ldp x29, x30, [sp], #TU_SIZE
    cmp x9, #2
    b.eq 2f
    ret
2:  LDX 0, gc_cx
    b _cmd_rethrow
; _gc_turn_call(w11 who, x12 function, x0-x2): the same for INTURN of command.inc. x16 and x17 may be lost on the way here
FN _gc_turn_call
    mov w17, w11
    mov x16, x12
    b Lturn
Lturnin:                                     ; (x0 the record above)
    ENTER
    mov x19, x0
    LDX 0, gc_cx
    ldp x2, x3, [x19]
    ldp x4, x1, [x19, #16]
    bl _cmd_catch
    cmp w1, #0
    mov x9, #2
    csinc x9, x9, xzr, eq                    ; 1 done
    stp x0, x9, [x19, #32]
    LEAVE

; Lent(x20 handle) -> x23 its EN*, or 0; w24 1 for the player whose turn it is. Another one, who can only be the second entity of
; an operation, is the body the others see; the host has none in a guest's turn. Leaves everything else but x0-x17
Lent:
    mov x23, #0
    mov w24, #0
    tbnz x20, #32, 1f
    tbz x20, #33, 2f
4:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w20
    bl _ent_by_id
    mov x23, x0
    ldp x29, x30, [sp], #16
    ret
1:  LDW 9, _srv_who
    cmp w9, w20
    b.ne 3f
    mov w24, #1
2:  ret
3:  cbz w20, 2b
    b 4f

; ---------------------------------------------------------------- start

.section __DATA,__const
.p2align 3
Lnopeace: .asciz "blaze bogged breeze cave_spider creaking creeper drowned elder_guardian enderman endermite evoker frostbite ghast giant guardian hoglin husk illusioner magma_cube parched phantom piglin_brute pillager ravager silverfish skeleton slime spider stray vex vindicator warden witch wither wither_skeleton zoglin zombie zombie_villager zombified_piglin "
.p2align 3
gc_table:                                    ; callback, its offset in the KC
    .quad gc_list, KC_LIST, gc_look, KC_LOOK, gc_ents, KC_ENTS, gc_view, KC_VIEW, gc_test, KC_TEST
    .quad gc_say, KC_SAY, _sv_rules, KC_RULES, gc_get, KC_GET, gc_set, KC_SET
.macro OP k, f
    .quad \f, KC_OP + 8*K_\k
.endm
    OP GIVE, op_give
    OP CLEAR, op_clear
    OP TP, op_tp
    OP KILL, op_kill
    OP SPAWN, op_spawn
    OP EFFECT, op_effect
    OP UNEFFECT, op_uneffect
    OP MODE, op_mode
    OP XP, op_xp
    OP DAMAGE, op_damage
    OP ATTR, op_attr
    OP TAG, op_tag
    OP RELATION, op_relation
    OP STORE, op_store
    OP ENCHANT, op_enchant
    OP ITEMGET, op_itemget
    OP ITEMSET, op_itemset
    OP ITEMTEST, op_itemtest
    OP SPAWNPOINT, op_spawnpoint
    OP WORLDSPAWN, op_worldspawn
    OP DIFFICULTY, op_difficulty
    OP DEFMODE, op_defmode
    OP SEED, op_seed
    OP CLOCK, op_clock
    OP GAMETIME, op_gametime
    OP WEATHER, op_weather
    OP SOUND, op_sound
    OP STOPSOUND, op_stopsound
    OP TITLE, op_title
    OP TELLRAW, op_tellraw
    OP LOOT, op_loot
    OP LOOTAT, op_lootat
    OP LOCATE, op_locate
    OP HEIGHT, op_height
    OP BIOME, op_biome
    OP BLOCKNBT, op_blocknbt
    OP RULED, op_ruled
    OP COPYBE, op_copybe
    OP UPDATE, op_update
    OP MAXPLAYERS, op_maxplayers
    OP PARTICLE, op_particle
    OP SCORE, op_score
    OP CRITERION, op_criterion
    .quad gc_hook, KC_HOOK
    .quad 0, 0
.text

gc_hook:                                     ; (user, x1 CX*, x2 CS*, w3 C_*, x4 AV*): what command.s leaves to the game
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x1
    mov w1, w3
    cmp w3, #C_RECIPE
    b.eq Lrecipe
    cmp w3, #C_ADVANCE
    b.eq 2f
    cmp w3, #C_DLG_SHOW
    b.eq 5f
    cmp w3, #C_DLG_CLEAR
    b.eq 5f
    sub w9, w3, #C_WB_GET
    cmp w9, #C_WB_WTIME - C_WB_GET
    b.ls Lborder_cmd
    sub w9, w3, #C_PLACE_JIG
    cmp w9, #C_PLACE_STRICT - C_PLACE_JIG
    b.ls Lplace_cmd
    sub w9, w3, #C_DATA_MERGE
    cmp w9, #C_DATA_CAN - C_DATA_MERGE
    b.ls 3f
    sub w9, w3, #C_FUNCTION
    cmp w9, #C_PACK_OFF - C_FUNCTION
    b.ls 4f
    stp x0, x1, [sp, #-16]!
    bl _sc_run                               ; the board and its teams
    ldp x10, x11, [sp], #16                  ; x1 is a result too
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.ne 11f
    mov x0, x10
    mov w1, w11
    cmp w1, #C_EXECUTE                       ; one of its conditions?
    b.ne 1f
3:  stp x0, x1, [sp, #-16]!
    bl _data_run
    ldp x10, x11, [sp], #16
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.ne 11f
    mov x0, x10
    mov w1, w11
4:  bl _fn_run
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.eq 1f
11:
    ldp x29, x30, [sp], #16
    ret
1:  ABORT "this command is not here yet"
2:  bl _advc_run
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.eq 1b
    ldp x29, x30, [sp], #16
    ret
5:  bl _dlgc_run
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.eq 1b
    ldp x29, x30, [sp], #16
    ret
;
; /recipe give|take <targets> <recipe>|*  (gc_hook's frame, x0 CX*). horizon-gameplay/src/commands/recipe.rs. Only the
; player has a book, so the selector gives one. A recipe counts once, also when it shows as several entries
Lrecipe:
    bl 1f
    ldp x29, x30, [sp], #16
    ret
1:  ENTER 16
    mov x28, x0
    CSTR x1, "targets"
    bl _cx_get
    mov w1, #1
    bl _cx_ents
    mov x26, x0
    mov w27, w1
    mov w0, #2                               ; words count from 1
    bl _cx_wordat
    CSTR x1, "give"
    bl _strcmp
    cmp w0, #0
    cset w25, eq
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    mov x19, x0
    ldr x9, [sp]
    mov w10, #RC_SIZE
    udiv x20, x9, x10
    mov w21, #0                              ; from which recipe on
    CSTR x1, "recipe"
    bl _cx_get
    cbz x0, 2f                               ; "*"
    ldr x22, [x0, #AV_I]
    cbz x22, 2f                              ; or it found the word "recipe", which has no value
    mov x0, x22
    bl _recipe_find
    mov w21, w0
    tbnz w0, #31, 8f
    mov w9, #RC_SIZE
    umaddl x9, w21, w9, x19
    ldr w9, [x9, #RC_SPECIAL]
    cbnz w9, 8f
    add w20, w21, #1
2:  mov w23, #0                              ; changed, in how many books, and whose the last one is
    mov w24, #0
    mov x22, #0
3:  ldr x0, [x26], #16
    str x0, [sp]
    orr x1, x21, x20, lsl #32
    mov w2, w25
    bl Lbook
    cbz w0, 4f
    add w23, w23, w0
    add w24, w24, #1
    ldr x22, [sp]
4:  subs w27, w27, #1
    b.ne 3b
5:  CSTR x0, "commands.recipe.give.failed"
    CSTR x1, "commands.recipe.take.failed"
    cmp w25, #0
    csel x0, x0, x1, ne
    cbnz w23, 6f
    bl _cx_failk
6:  CSTR x0, "commands.recipe.give.success.single"
    CSTR x1, "commands.recipe.take.success.single"
    csel x0, x0, x1, ne
    CSTR x1, "commands.recipe.give.success.multiple"
    CSTR x2, "commands.recipe.take.success.multiple"
    csel x1, x1, x2, ne
    cmp w24, #1
    csel x0, x0, x1, eq
    bl _cx_msg
    mov x1, x23
    bl _cx_arg_i
    cmp w24, #1
    b.eq 7f
    mov x1, x24
    bl _cx_arg_i
    b 71f
7:  mov x0, x22
    bl _cx_name
    bl _cx_arg
71: bl _cx_ok
    mov x0, x23
    LEAVE
8:  CSTR x0, "recipe.notFound"
    bl _cx_msg
    mov x1, x22
    bl _cx_arg_s
    bl _cx_failm
; Lbook(x0 handle, x1 first recipe | end << 32, w2 1 learn 0 forget) -> w0 how many that changed in that player's book
Lbook:
    OPTURN 0
    ENTER
    mov w21, w1
    lsr x20, x1, #32
    mov w25, w2
    mov w23, #0
1:  cmp w21, w20
    b.hs 9f
    mov w0, w21
    cbz w25, 2f
    bl _book_learn
    b 3f
2:  bl _book_forget
3:  add w23, w23, w0
    add w21, w21, #1
    b 1b
9:  mov w0, w23
    LEAVE
; Lrecipes(w2 i) -> cstr, the i-th recipe that can be learned, or 0
Lrecipes:
    ENTER 16
    mov w19, w2
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    add x9, x0, x9
1:  cmp x0, x9
    b.hs 9f
    ldr w10, [x0, #RC_SPECIAL]
    add x0, x0, #RC_SIZE
    cbnz w10, 1b
    subs w19, w19, #1
    b.pl 1b
    ldr w0, [x0, #RC_NAME - RC_SIZE]
    bl _pack_str
    LEAVE
9:  mov x0, #0
    LEAVE
Lborder_cmd:                                 ; the world border
    bl _bd_run
    ldp x29, x30, [sp], #16
    ret
Lplace_cmd:                                  ; structures into the level
    stp x0, x1, [sp, #-16]!
    ldr x1, [x2, #CS_DIM]
    bl Lhere
    mov w3, w0
    ldp x0, x1, [sp], #16
    LDX 2, gc_lvl
    bl _plc_run
    ldp x29, x30, [sp], #16
    ret
op_score:                                    ; "execute store ... score"
    mov x0, x2
    b _sc_store
op_store:                                    ; the other places of "execute store"
    str x1, [x2, #QA_E]                      ; which entity
    mov x1, x2
    LDX 0, gc_cx
    b _data_store
op_criterion:
    ldr x0, [x2, #QA_S]
    b _sc_criterion
; scorecmd.s, while a build has it not: these give way to the real ones
.macro WEAKFN name
    .globl \name
    .weak_definition \name
\name:
.endm
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                                  ; the linker takes the first label of a section as a strong one, weak or not
WEAKFN _advc_run                             ; advcmd.s
    MOV64 x0, HOOK_NO
    ret
WEAKFN _dlgc_run                             ; dlgcmd.s
    MOV64 x0, HOOK_NO
    ret
WEAKFN _sc_run
    MOV64 x0, HOOK_NO
    ret
WEAKFN _plc_run                              ; placecmd.s
    MOV64 x0, HOOK_NO
    ret
WEAKFN _bd_run                               ; border.s
    MOV64 x0, HOOK_NO
    ret
WEAKFN _be_slots                             ; blockent.s
    ldr w0, [x0, #BE_NITEMS]
    ret
WEAKFN _data_run                             ; datacmd.s
    MOV64 x0, HOOK_NO
    ret
WEAKFN _stat_add                             ; stats.s: (w0 SBT_*, w1 id, w2 n)
    b _sb_stat
WEAKFN _dim_can                              ; dimension.s: (w0 dim) -> 1. Without it only the one that is there
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_DIM]
    cmp w9, w0
    cset w0, eq
    ret
WEAKFN _dim_go                               ; (const DT*) -> 0, -1 it cannot be
WEAKFN _dim_send                             ; (EN*, const DT*) -> 0, -1 it cannot go there
    mov w0, #-1
    ret
WEAKFN _cb_auto                              ; cmdblock.s
    mov w0, #0
    ret
WEAKFN _cb_loaded
    ret
WEAKFN _loc_biome                            ; locate.s
    mov w0, #-2
    ret
; serve.s, players of an opened world; without it there is one. _srv_players(u32 *who, w1 room) -> w0 how many: the host (0), then the
; guests. _srv_as(w0 who, x1 fn(x0), x2 arg) -> x0 what fn gave, run in that player's turn; 0, and fn not run: gone.
; _srv_name(w0 who) -> cstr. _srv_uuid(w0 who) -> const u8[16]. _srv_show(w0 who, w1 K_* or SHOW_LINE, x2 its QA* or line): on that screen
WEAKFN _srv_players
    str wzr, [x0]
    mov w0, #1
    ret
WEAKFN _srv_as
    cbnz w0, 1f
    mov x0, x2
    br x1
1:  mov x0, #0
    ret
WEAKFN _srv_name
    mov x0, #0
    ret
WEAKFN _srv_uuid
    ADR x0, _entsave_player_uuid
    ret
WEAKFN _srv_show
    ret
WEAKFN _fn_run                               ; func.s
    MOV64 x0, HOOK_NO
    ret
.irp f, _plc_list, _fn_list, _fn_load, _fn_clear, _fn_save, _fn_tick, _fn_due, _data_list, _data_store, _data_save, _data_load, _data_clear, _advc_list, _advc_test, _loc_structure, _loc_poi, _loc_start, _loc_poll, _loc_take, _sc_store, _sc_test, _sc_list, _sc_criterion, _se_stop_sound, _pred_nbt, _pred_sel, _veh_of, _veh_riders, _spf_reset, _passive_forgive, _hostile_forgive, _bee_forgive, _bear_forgive
WEAKFN \f
    mov x0, #0
    ret
.endr
.text

; _gc_init(): once, after _sv_init, _al_init and _cl_init
FN _gc_init
    ENTER 64
    LDX 9, gc_cx
    cbnz x9, 9f
    bl _cmd_new
    STX 0, gc_cx
    bl Lclocks0
    ADR x9, gc_table
    ADR x10, gc_kc
1:  ldp x11, x12, [x9], #16
    cbz x11, 2f
    str x11, [x10, x12]
    b 1b
2:
.macro FIND s, f, name
    CSTR x0, "\name"
    bl \f
    STW 0, \s
.endm
    FIND gc_ptype, _ent_find, "minecraft:player"
    FIND gc_itype, _ent_find, "minecraft:item"
.macro DMG s, name
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "\name"
    bl _reg_find
    STW 0, \s
.endm
    DMG gc_dkill, "minecraft:generic_kill"
    DMG gc_dmagic, "minecraft:magic"
    CSTR x0, "mob_kills"
    bl _sb_custom
    STW 0, gc_smobkills
.macro TAGI s, reg, name
    mov w0, #\reg
    CSTR x1, "\name"
    bl _tag_find
    STW 0, \s
.endm
    TAGI gc_undead, 2, "minecraft:inverted_healing_and_harm"
    TAGI gc_leaves, 0, "minecraft:leaves"
    TAGI gc_motion, 0, "minecraft:blocks_motion_in_heightmap"
.macro EFF s, name
    CSTR x0, "\name"
    bl _eff_find
    STW 0, \s
.endm
    EFF gc_xheal, "minecraft:instant_health"
    EFF gc_xharm, "minecraft:instant_damage"
    ADR x9, _save_hooks                      ; the player's tags and attributes
    ldr x10, [x9, #8*5]
    ADR x11, gc_plwrite
    cmp x10, x11
    b.eq 7f
    STX 10, gc_nbtw
    str x11, [x9, #8*5]
    ldr x10, [x9, #8*6]
    STX 10, gc_nbtr
    ADR x11, gc_plread
    str x11, [x9, #8*6]
7:
.macro NEUTRAL name, whose
    CSTR x0, "minecraft:\name"
    bl _ent_find
    cmp w0, #512
    b.hs 7753f
    ADR x9, gc_neutral
    mov w10, #\whose
    strb w10, [x9, w0, uxtw]
7753:
.endm
    NEUTRAL wolf, 1
    NEUTRAL iron_golem, 1
    NEUTRAL enderman, 2
    NEUTRAL zombified_piglin, 2
    NEUTRAL bee, 3
    NEUTRAL polar_bear, 4
    ADR x19, gc_rows                         ; rule numbers
    ADR x20, gc_rx
3:  ldr x0, [x19], #24
    cbz x0, 4f
    bl _rule_find
    str w0, [x20], #4
    b 3b
4:  ADR x19, Lnopeace                        ; EntityType.isAllowedInPeaceful, horizon-client/src/mobs/finalize.rs
5:  ldrb w9, [x19]
    cbz w9, 7f
    mov x0, x19
    mov w1, #' '
    bl _strchr                               ; the list ends with a blank too
    sub x2, x0, x19
    add x21, x0, #1
    add x0, sp, #10
    mov x1, x19
    add x22, x0, x2
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    str x10, [sp]
    strh w11, [sp, #8]
    bl _memcpy
    strb wzr, [x22]
    mov x0, sp
    bl _ent_find
    mov x19, x21
    cmp w0, #512
    b.hs 5b
    ADR x9, gc_nopeace
    mov w10, #1
    strb w10, [x9, w0, uxtw]
    b 5b
7:  bl Ltimelines
9:  LEAVE

; _gc_enter(PL*, LVL*): a world is entered. After _sv_enter (which calls _al_enter) and _sv_world_load: the rules of the
; save go to the modules here. The player's tags and attributes came with
; its file before, and so did the clocks; _gc_leave forgets them. The default mode does not outlive a save: sync_level
; (game.rs) writes the player's mode into GameType
FN _gc_enter
    ENTER
    STX 0, gc_pl
    STX 1, gc_lvl
    ADR x9, gc_clocks+CO_SIZE                ; the End's clock begins at the world's age (save.rs end_clock)
    ldr w10, [x9, #CO_NEW]
    cbz w10, 1f
    ldr x10, [x1, #LVL_TIME]
    str x10, [x9, #CO_TICKS]
    str wzr, [x9, #CO_NEW]
1:  ADR x9, _blk_fx                          ; the blocks' rules
    ADR x10, gc_rule
    str x10, [x9, #8*FX_GAMERULE]
    ADR x9, _ent_g                           ; mob_drops: see gc_ondeath
    ldr x10, [x9, #G_DEATHHOOK]
    ADR x11, gc_ondeath
    cmp x10, x11
    b.eq 2f
    STX 10, gc_death
    str x11, [x9, #G_DEATHHOOK]
2:  bl _gc_apply_rules
    bl _data_load
    bl _fn_load
    LEAVE
; For func.s, which runs lines that nobody sent.
; _gc_kc() -> x0 the callbacks of this module, for _cmd_root. _gc_now() -> x0 the game time. Leaves
FN _gc_kc
    ADR x0, gc_kc
    ret
FN _gc_now
    LDX 9, gc_lvl
    ldr x0, [x9, #LVL_TIME]
    ret
; _gc_server(CS*): the server itself as the source: at the world's spawn, nothing is said. CommandSourceStack of
; ServerFunctionManager; functions.rs, server_source
FN _gc_server
    mov x9, x0
    mov w10, #CS_SIZE
1:  stp xzr, xzr, [x9], #16
    subs w10, w10, #16
    b.ne 1b
    CSTR x9, "minecraft:overworld"
    CSTR x10, "Server"
    stp x9, x10, [x0, #CS_DIM]
    mov w9, #1
    str w9, [x0, #CS_SILENT]
    ADR x9, _save_ws
    ldr w10, [x9, #WS_HASSPAWN]
    cbz w10, 2f
.irp i, 0, 1, 2
    ldr s0, [x9, #WS_SPAWN+4*\i]
    sshll v0.2d, v0.2s, #0
    scvtf d0, d0
    str d0, [x0, #CS_X+8*\i]
.endr
2:  ret
; _gc_swap(x0 CX*, w1 first stack) -> x0, w1 what they were: commands run in that CX now. The stacks kept for the command
; that is waiting stay; -1 begins behind them
FN _gc_swap
    LDX 9, gc_cx
    LDW 10, gc_keep0
    LDW 11, gc_nkeep
    cmn w1, #1
    csel w1, w11, w1, eq
    STX 0, gc_cx
    STW 1, gc_keep0
    mov x0, x9
    mov w1, w10
    ret
; _gc_forget(): the stacks kept for the line that ran go
FN _gc_forget
    b Lforget

; What datacmd.s reads and writes. x0 dimension and x1 i32[3], the place of a block, or x0 the handle of an entity.
; _gc_be_put(x0, x1, x2 NW*) -> w0 1 when the block entity there wrote all of itself as a root, 0 there is none
FN _gc_be_put
    ENTER
    mov x20, x2
    bl Lbe_at
    cbz x0, 9f
    mov x1, x20
    CSTR x2, ""
    bl _be_write
    mov w0, #1
9:  LEAVE
; _gc_be_get(x0, x1, x2 const NV*) -> w0 1: the block entity there is that from now on, but for its place and type. 0 there is none
FN _gc_be_get
    ENTER
    mov x20, x2
    bl Lbe_at
    cbz x0, 9f
    mov x19, x0
    bl _cb_auto
    mov w21, w0
    mov x0, x19
    mov x1, x20
    bl _be_load
    mov x0, x19
    bl _lvl_be_changed
    mov x0, x19
    mov w1, w21
    bl _cb_loaded                            ; a command block that is always active from now on runs
    mov w0, #1
9:  LEAVE
; Lbe_at(x0 dimension, x1 i32[3]) -> x0 BE* or 0. Only one dimension has blocks at a time
Lbe_at:
    ENTER
    mov x19, x1
    mov x1, x0
    bl Lhere
    cbz w0, 9f
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    LDX 0, gc_lvl
    bl _lvl_be
9:  LEAVE
; _gc_player() -> x0 PL* of the player. A leaf
FN _gc_player
    LDX 0, gc_pl
    ret
; _gc_ent_put(x0 handle, x1 NW*) -> w0 1 when the entity wrote all of itself as a root, 0 it is not there
FN _gc_ent_put
    OPTURN 0
    ENTER
    mov x20, x0
    mov x19, x1
    tbnz x20, #32, 8f
    bl Lent
    mov w0, #0
    cbz x23, 9f
    mov x0, x19
    CSTR x1, ""
    mov x2, x23
    bl _entsave_put
    mov w0, #1
    b 9f
8:  mov x0, x19
    LDX 1, gc_pl
    bl _save_player_put
9:  LEAVE
; _gc_ent_get(x0 handle, x1 const NV*) -> w0 1: the entity is that from now on, -1 a player, which takes no data
FN _gc_ent_get
    ENTER NW_SIZE+NV_SIZE
    mov x20, x0
    mov w0, #-1
    tbnz x20, #32, 9f
    mov x19, x1
    bl Lent
    mov w0, #0
    cbz x23, 9f
    ldr w25, [x23, #EN_ID]
    ldr w26, [x23, #EN_AGE]
    mov x0, sp                               ; what it is now, for when nothing can be made of the new data
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    mov x2, x23
    bl _entsave_put
    mov w27, #0
    ldr x24, [x23, #EN_LEVEL]
    mov x0, x23
    bl _ent_forget
1:  mov x0, x24
    mov x1, x19
    bl _entsave_summon
    cmp x0, #0
    b.gt 2f
    cbnz w27, 3f
    mov w27, #1
    add x0, sp, #NW_SIZE
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    add x19, sp, #NW_SIZE
    b 1b
2:  mov x23, x0
    ldr w0, [x23, #EN_ID]                    ; its tags came in under the id of a newcomer
    bl Ltagsof
    mov w0, w25
    bl Ltagsof
    mov x0, x23
    mov w1, w25                              ; the id stays: riders, scores of "as" and attributes go by it
    bl _ent_set_id
    str w26, [x23, #EN_AGE]
    mov x0, x23
    mov x1, x19
    bl _gc_tags_read
3:  mov x0, sp
    bl _nbtw_free
    eor w0, w27, #1
9:  LEAVE
; Ltagsof(w0 EN_ID): none of its tags are left
Ltagsof:
    ENTER
    mov w19, w0
    mov w20, #0
1:  LDW 9, gc_ntags
    cmp w20, w9
    b.hs 9f
    LDX 10, gc_tags
    add x0, x10, w20, uxtw #4
    ldr w11, [x0]
    cmp w11, w19
    b.eq 2f
    add w20, w20, #1
    b 1b
2:  bl Ltagdrop
    b 1b
9:  LEAVE
; _gc_save() -> w0 0 or -1: what commands keep in files of their own. With level.dat
FN _gc_save
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _data_save
    str w0, [sp, #16]
    bl _fn_save
    ldr w9, [sp, #16]
    orr w0, w0, w9
    ldp x29, x30, [sp], #32
    ret

; _gc_rate() -> s0: ticks the overworld's clock gains with each game tick, 0 while it stands still
FN _gc_rate
    movi d0, #0
    ADR x9, _sv_rules
    LDW 10, gc_rx+4*RX_TIME
    ldr w10, [x9, w10, uxtw #2]
    cbz w10, 1f
    ADR x9, gc_clocks
    ldr w10, [x9, #CO_STOP]
    cbnz w10, 1f
    ldr s0, [x9, #CO_RATE]
1:  ret

; _gc_player_died(LVL*, const f64 at[3]): ServerPlayer.tellNeutralMobsThatIDied, unless forgive_dead_players is off: who is angry
; at the player and stands within 32 blocks across and 10 up and down of the block they died in lets it be
; (game/mobs/creatures/mod.rs tell_neutral_mobs_player_died). A guest's death calms nobody: mobs are only ever after the host
.zerofill __DATA,__bss,gc_neutral,512,3      ; by entity type: 1 passive.s has its anger, 2 hostile.s, 3 the bee's, 4 the polar bear's
.text
FN _gc_player_died
    ENTER 48
    RULE_OFF 9, RB_FORGIVE, 9f
    LDW 9, _srv_who
    cbnz w9, 9f
    fmov d3, #1.0
    mov w9, #32
    scvtf d4, w9
    fmov d5, #10.0
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fsub d6, d0, d4
    fsub d7, d1, d5
    stp d6, d7, [sp]
    fsub d6, d2, d4
    fadd d0, d0, d3
    fadd d0, d0, d4
    stp d6, d0, [sp, #16]
    fadd d1, d1, d3
    fadd d1, d1, d5
    fadd d2, d2, d3
    fadd d2, d2, d4
    stp d1, d2, [sp, #32]
    ADR x1, Lforgive1
    mov x2, sp
    bl _ent_each
9:  LEAVE
Lforgive1:                                   ; (EN*, const f64 area[6])
    ENTER 48
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #512
    b.hs 9f
    ADR x10, gc_neutral
    ldrb w20, [x10, w9, uxtw]
    cbz w20, 9f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 9f                           ; EF2_ALIVE
    mov x19, x0
    mov x21, x1
    mov x1, sp
    bl _ent_box
    ldp d0, d1, [sp]                         ; min x y z, max x y z of both
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    ldp d16, d17, [x21]
    ldp d18, d19, [x21, #16]
    ldp d20, d21, [x21, #32]
    fcmp d0, d19
    cset w9, mi
    fcmp d1, d20
    csel w9, w9, wzr, mi
    fcmp d2, d21
    csel w9, w9, wzr, mi
    fcmp d3, d16
    csel w9, w9, wzr, gt
    fcmp d4, d17
    csel w9, w9, wzr, gt
    fcmp d5, d18
    csel w9, w9, wzr, gt
    cbz w9, 9f
    mov x0, x19
    cmp w20, #2
    b.lo 1f
    b.eq 2f
    cmp w20, #4
    b.lo 3f
    bl _bear_forgive
    b 9f
1:  bl _passive_forgive
    b 9f
2:  bl _hostile_forgive
    b 9f
3:  bl _bee_forgive
9:  LEAVE

; _gc_leave(): the world is closed. Lines do nothing until the next _gc_enter
FN _gc_leave
    ENTER
    STX zr, gc_pl
    STW zr, _gc_defmode
    STW zr, _gc_off                          ; someone else's world comes next, perhaps: its server keeps the rules
    bl _spf_reset
    STW zr, gc_locwait
    bl Lclocks0
    bl Ltagsclear
    bl Larsclear
    bl _data_clear
    bl _fn_clear
    LEAVE

; ---- what world_clocks.dat keeps for this module; wstate.s has weak ones that do nothing
; Lclocks0: both clocks as in a new world
Lclocks0:
    fmov s0, #1.0
    mov w11, #1
    ADR x9, gc_clocks
    mov w10, #2
1:  str xzr, [x9, #CO_TICKS]
    str s0, [x9, #CO_RATE]
    str wzr, [x9, #CO_PART]
    stp wzr, w11, [x9, #CO_STOP]             ; and CO_NEW
    add x9, x9, #CO_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; _gc_clock_read(w0 0 the overworld's or 1 the End's, const NV *its compound or 0): chat.rs load_world_state. A rate or a
; part of a tick that is no float and a pause that is no byte count as not there. The overworld's ticks are wstate.s's
FN _gc_clock_read
    ENTER NV_SIZE
    mov x20, x1
    ADR x19, gc_clocks
    mov w9, #CO_SIZE
    umaddl x19, w0, w9, x19
    fmov s0, #1.0
    str xzr, [x19, #CO_TICKS]
    str s0, [x19, #CO_RATE]
    str wzr, [x19, #CO_PART]
    mov w9, #1
    stp wzr, w9, [x19, #CO_STOP]
    cbz x20, 9f
    mov x0, sp
    mov x1, x20
    CSTR x2, "rate"
    bl _nbtr_get
    cmp w0, #TAG_FLOAT
    b.ne 1f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #CO_RATE]
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "partial_tick"
    bl _nbtr_get
    cmp w0, #TAG_FLOAT
    b.ne 2f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #CO_PART]
2:  mov x0, sp
    mov x1, x20
    CSTR x2, "paused"
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    b.ne 3f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w9, ne
    str w9, [x19, #CO_STOP]
3:  mov x0, sp
    mov x1, x20
    CSTR x2, "total_ticks"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    bl _nbtr_int
    str x0, [x19, #CO_TICKS]
    str wzr, [x19, #CO_NEW]
9:  LEAVE

; _gc_clock_write(w0 0 the overworld's or 1 the End's, NW *its open compound or 0 to ask) -> 1: this module knows it, so
; rate, partial_tick and paused are written here, each only when it is not what a new clock has (chat.rs save_world_state),
; and the End's total_ticks
FN _gc_clock_write
    ENTER
    cbz x1, 9f
    mov x20, x1
    ADR x19, gc_clocks
    mov w9, #CO_SIZE
    umaddl x19, w0, w9, x19
    cbz w0, 1f
    mov x0, x20
    CSTR x1, "total_ticks"
    ldr x2, [x19, #CO_TICKS]
    bl _nbtw_long
1:  ldr s0, [x19, #CO_PART]
    fcmp s0, #0.0
    b.eq 2f
    mov x0, x20
    CSTR x1, "partial_tick"
    bl _nbtw_float
2:  ldr s0, [x19, #CO_RATE]
    fmov s1, #1.0
    fcmp s0, s1
    b.eq 3f
    mov x0, x20
    CSTR x1, "rate"
    bl _nbtw_float
3:  ldr w2, [x19, #CO_STOP]
    cbz w2, 9f
    mov x0, x20
    CSTR x1, "paused"
    mov w2, #1
    bl _nbtw_byte
9:  RET1

; ---------------------------------------------------------------- the player's lines

; Lsource(CS*): the player as the source of a command
Lsource:
    LDX 9, gc_pl
    MOV64 x10, H_PLAYER
    LDW 11, _srv_who
    orr x10, x10, x11
    str x10, [x0, #CS_ENT]
    ldp x10, x11, [x9, #PL_POS]
    ldr x12, [x9, #PL_POS+16]
    stp x10, x11, [x0, #CS_X]
    str x12, [x0, #CS_Z]
    ldr x10, [x9, #PL_YAW]
    str x10, [x0, #CS_YAW]
    stp xzr, xzr, [x0, #CS_EYES]
    str xzr, [x0, #CS_SILENT]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    LDX 0, gc_lvl
    bl Ldimname
    str x0, [x19, #CS_DIM]
    bl Lplname
    str x0, [x19, #CS_NAME]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lplname -> x0 the name of the player whose turn it is. Lnameof(w9 who): of that one
Lplname:
    LDW 9, _srv_who
Lnameof:
    mov w0, w9
    cbnz w9, Lsrvname
    ADR x9, _ui
    ldr x0, [x9, #UI_NAME]
    cbnz x0, 1f
    CSTR x0, "Player"
1:  ret
Lsrvname:
    b _srv_name
; _gc_board(x0 a player's handle) -> x0 the name scores are kept under: _sb_me itself for the player whose turn it is
FN _gc_board
    LDW 9, _srv_who
    cmp w9, w0
    b.eq 1f
    b _srv_name
1:  ADR x0, _sb_me
    ret
; Ldimname(LVL*) -> x0 its dimension
Ldimname:
    ldr w9, [x0, #LVL_DIM]
Ldimstr:                                     ; w9 a LVL_DIM
    CSTR x0, "minecraft:overworld"
    CSTR x10, "minecraft:the_nether"
    CSTR x11, "minecraft:the_end"
    cmp w9, #1
    csel x0, x10, x0, eq
    cmp w9, #2
    csel x0, x11, x0, eq
    ret

; Ldimof(cstr) -> w0 its LVL_DIM, 3 when there is no such one
Ldimof:
    ENTER
    mov x20, x0
    mov w19, #0
1:  mov w9, w19
    bl Ldimstr
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
2:  mov w0, w19
    LEAVE

; Llevel -> w9 what the player may do: 4 with cheats, else 0
Llevel:
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    cmp w9, #0
    mov w9, #4                               ; the owner of the world (chat.rs owner_permission)
    csel w9, w9, wzr, ne
    ret
; Lout(cstr, w1 colour)
Lout:
    LDX 16, _gc_say_fn
    cbz x16, 1f
    br x16
1:  ret

.set LOC_LINE, 1024                          ; longer ones look at once
.set LOC_MAY, 1                              ; gc_loc: a typed /locate runs
.set LOC_BEGUN, 2                            ; its search has begun: nothing is said yet
.set LOC_ANSWER, 3                           ; the search has ended, op_locate takes its answer
.zerofill __DATA,__bss,gc_loc,4,2
.zerofill __DATA,__bss,gc_locwait,4,2        ; u32 1 gc_locline waits for its answer
.zerofill __DATA,__bss,gc_loccs,CS_SIZE,4      ; where it was typed
.zerofill __DATA,__bss,gc_loctry,CS_SIZE,4     ; the same of a line that may begin one
.if CS_SIZE != 80
.error "_gc_line copies 80 bytes"
.endif
.zerofill __DATA,__bss,gc_locline,LOC_LINE,3
; _gc_line(cstr): one line the player sent. With a / it runs as a command, else it is chat
FN _gc_line
    ENTER CS_SIZE
    mov x19, x0
    LDX 9, gc_pl
    cbz x9, 9f
    ldrb w9, [x19]
    cbz w9, 9f
    cmp w9, #'/'
    b.eq 1f
    sub sp, sp, #16
    bl Lplname
    stp x0, x19, [sp]
    ADR x0, gc_text
    mov x1, #8192
    CSTR x2, "<%s> %s"
    bl _snprintf
    add sp, sp, #16
    ADR x0, gc_text
    MOV32 w1, 0xffffff
    bl Lout
    b 9f
1:  bl Lforget
    mov x0, sp
    bl Lsource
    mov x0, x19                              ; a /locate that was typed may look beside the game. Not one inside
    CSTR x1, "/locate "                      ; "execute", which needs the result at once
    mov x2, #8
    bl _strncmp
    cbnz w0, 2f
    mov x0, x19
    bl _strlen
    cmp x0, #LOC_LINE
    b.hs 2f
    mov w9, #LOC_MAY
    STW 9, gc_loc
    ldp q0, q1, [sp]                         ; from where it was typed
    ldp q2, q3, [sp, #32]
    ldr q4, [sp, #64]
    ADR x9, gc_loctry
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    str q4, [x9, #64]
2:  LDX 0, gc_cx
    ADR x1, gc_kc
    mov x2, sp
    mov x3, x19
    bl Llevel
    mov w4, w9
    bl _cmd_run
    bl Lforget
    LDW 20, gc_loc
    STW zr, gc_loc
    cmp w20, #LOC_BEGUN
    b.ne 9f
    ADR x0, gc_loccs                         ; only now: the place of the one still under way must last until its answer
    ADR x1, gc_loctry
    ldp q0, q1, [x1]
    stp q0, q1, [x0]
    ldp q0, q1, [x1, #32]
    stp q0, q1, [x0, #32]
    ldr q0, [x1, #64]
    str q0, [x0, #64]
    ADR x0, gc_locline                       ; Llocated runs it again
    mov x1, x19
    mov x2, #LOC_LINE
    bl _strlcpy
    mov w9, #1
    STW 9, gc_locwait
9:  LEAVE

; Lguestcx() -> x0 the CX of guests' lines, made with the first one
Lguestcx:
    LDX 0, gc_gcx
    cbz x0, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _cmd_new
    STX 0, gc_gcx
    ldp x29, x30, [sp], #16
    ret
; ---------------------------------------------------------------- the tree a guest's client gets
; horizon-client/src/lan/commands.rs, packet_with_features, fill and properties. The tree is ours: what we have no command for is not
; in it. Suggestion types and argument types are looked up by name
.set KIDS, 512                               ; most children of one node: twice every game rule
.section __DATA,__const
.p2align 3
gc_order:                                    ; children of the root as vanilla registers them (lan/command_order.rs); the others follow
.irp c, advancement, attribute, execute, bossbar, clear, clone, compute, damage, data, datapack, debug, defaultgamemode, dialog, difficulty, effect, me, enchant, experience, xp, fill, fillbiome, forceload, function, gamemode, gamerule, give, help, item, kick, kill, list, locate, loot, msg, tell, w, swing, particle, place, playsound, posteffect, random, reload, recipe, fetchprofile, return, ride, rotate, say, schedule, scoreboard, seed, version, setblock, spawnpoint, setworldspawn, spectate, spreadplayers, stopsound, stopwatch, summon, tag, team, teammsg, tm, teleport, tp, tellraw, test, tick, time, title, trigger, waypoint, weather, worldborder
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\c"
    .section __DATA,__const
    .quad 9b
.endr
    .quad 0
.text
; Lkids(w0 node, w1 level, x2 u16 *out) -> w0 how many children somebody of that level sees, in order
Lkids:
    ENTER KIDS*2
    mov w19, w0
    mov w20, w1
    mov x21, x2
    mov w22, #0
    mov x23, x21
    cbnz w19, 1f
    mov x23, sp                              ; the root's are put in order below
1:  bl _cmd_node
    mov w24, w0
2:  cbz w24, 3f
    mov w0, w24
    bl _cmd_node
    mov w9, w24
    mov w24, w1
    cmp w4, w20
    b.hi 2b
    cmp w22, #KIDS
    b.hs 3f
    strh w9, [x23, w22, uxtw #1]
    add w22, w22, #1
    b 2b
3:  cbnz w19, 9f
    ADR x25, gc_order
4:  ldr x26, [x25], #8
    mov w27, #0
5:  cmp w27, w22
    b.hs 8f
    ldrh w0, [x23, w27, uxtw #1]
    cbz w0, 7f
    mov w28, w0
    cbz x26, 6f
    bl _cmd_node_rec
    ldr x0, [x0, #ND_NAME]
    mov x1, x26
    bl _strcmp
    cbnz w0, 7f
6:  strh w28, [x21], #2
    strh wzr, [x23, w27, uxtw #1]
7:  add w27, w27, #1
    b 5b
8:  cbnz x26, 4b
9:  mov w0, w22
    LEAVE
; Lnetid(x0 cstr registry, x1 cstr name without "minecraft:") -> w0 its number, 0 when it is not there
Lnetid:
    ENTER 80
    mov x19, x0
    mov x3, x1
    str x3, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "minecraft:%s"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    bl _reg_find
    cmp w0, #0
    csel w0, w0, wzr, ge
    LEAVE
; _cmd_packet(w0 permission level, WB *out) -> w0 1: ClientboundCommandsPacket for somebody of that level, without the packet's number.
; Nodes are numbered breadth first, a node's children and then what it leads on to
FN _cmd_packet
    ENTER
    mov w19, w0
    mov x20, x1
    bl _cmd_init
    mov w21, #0
1:  mov w0, w21
    bl _cmd_node_rec
    cbz x0, 2f
    add w21, w21, #1
    b 1b
2:  mov w0, w21                              ; u16 number + 1 by node, u16 node by number, u16 queue[2 n]
    mov w1, #8
    bl _calloc
    cbz x0, 9f
    mov x22, x0
    add x23, x22, w21, uxtw #1
    add x24, x23, w21, uxtw #1
    mov w25, #0                              ; numbers given, the queue's front and its end; the root is in it
    mov w26, #0
    mov w27, #1
3:  cmp w26, w27
    b.hs 5f
    ldrh w21, [x24, w26, uxtw #1]
    add w26, w26, #1
    ldrh w9, [x22, w21, uxtw #1]
    cbnz w9, 3b
    strh w21, [x23, w25, uxtw #1]
    add w25, w25, #1
    strh w25, [x22, w21, uxtw #1]
    mov w0, w21
    mov w1, w19
    add x2, x24, w27, uxtw #1
    bl Lkids
    add w27, w27, w0
    mov w0, w21
    bl _cmd_node_rec
    ldrh w9, [x0, #ND_REDIR]
    mov w10, #0xffff
    cmp w9, w10
    b.eq 3b
    mov w28, w9
    mov w0, w9                               ; only what the player sees can be led to
    bl _cmd_node
    cmp w4, w19
    b.hi 3b
    strh w28, [x24, w27, uxtw #1]
    add w27, w27, #1
    b 3b
5:  mov x0, x20
    mov w1, w25
    bl _nw_varint
    mov w26, #0
6:  ldrh w21, [x23, w26, uxtw #1]
    mov w0, w21
    mov x1, x20
    mov x2, x22
    mov w3, w19
    bl Lnetnode
    add w26, w26, #1
    cmp w26, w25
    b.lo 6b
    mov x0, x20
    mov w1, #0                               ; the root
    bl _nw_varint
    mov x0, x22
    bl _free
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; Lnetnode(w0 node, WB*, x2 const u16 *number + 1 by node, w3 level): one node of the packet
.set NN_NET, 0                               ; what _cmd_node_net said
.set NN_NAME, 32
.set NN_KIDS, 48
.set NN_SIZE, KIDS*2 + NN_KIDS
Lnetnode:
    ENTER NN_SIZE
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    bl _cmd_node_rec
    mov x23, x0
    ldrb w24, [x23, #ND_KIND]
    mov w25, w24                             ; the flags: 4 it may end here, 8 leads on, 16 has suggestions, 32 not for everybody
    ldrh w9, [x23, #ND_CMD]
    cmp w9, #0
    orr w9, w25, #4
    csel w25, w9, w25, ne
    ldrb w9, [x23, #ND_PERM]
    cmp w9, #0
    orr w9, w25, #32
    csel w25, w9, w25, ne
    mov w26, #0
    ldrh w9, [x23, #ND_REDIR]
    mov w10, #0xffff
    cmp w9, w10
    b.eq 1f
    ldrh w26, [x21, w9, uxtw #1]
    cmp w26, #0
    orr w9, w25, #8
    csel w25, w9, w25, ne
1:  stp xzr, xzr, [sp, #NN_NET+16]
    ldr x9, [x23, #ND_NAME]
    str x9, [sp, #NN_NAME]
    cmp w24, #2
    b.ne 2f
    mov x0, x23
    bl _cmd_node_net
    stp x0, x1, [sp, #NN_NET]
    stp x2, x3, [sp, #NN_NET+16]
    str x4, [sp, #NN_NAME]
    cmp x3, #0
    orr w9, w25, #16
    csel w25, w9, w25, ne
2:  mov x0, x20
    mov w1, w25
    bl _nw_u8
    mov w0, w19
    mov w1, w22
    add x2, sp, #NN_KIDS
    bl Lkids
    mov w27, w0
    mov x0, x20
    mov w1, w27
    bl _nw_varint
    mov w28, #0
3:  cmp w28, w27
    b.hs 4f
    add x9, sp, #NN_KIDS
    ldrh w9, [x9, w28, uxtw #1]
    ldrh w1, [x21, w9, uxtw #1]
    sub w1, w1, #1
    mov x0, x20
    bl _nw_varint
    add w28, w28, #1
    b 3b
4:  cbz w26, 5f
    mov x0, x20
    sub w1, w26, #1
    bl _nw_varint
5:  cbz w24, 9f
    mov x0, x20
    ldr x1, [sp, #NN_NAME]
    bl _nw_str
    cmp w24, #2
    b.ne 9f
    CSTR x0, "minecraft:command_argument_type"
    ldr x1, [sp, #NN_NET]
    bl Lnetid
    mov w1, w0
    mov x0, x20
    bl _nw_varint
    ldr w27, [sp, #NN_NET+8]
    cbz w27, 8f
    cmp w27, #NP_DOUBLE
    b.ls 6f
    ldr x1, [sp, #NN_NET+16]
    mov x0, x20
    cmp w27, #NP_REG
    b.eq 51f
    mov w9, #0                               ; which context keys a value in place has, the packs do not say: the empty set
    cmp w27, #NP_KEYS
    csel w1, w9, w1, eq
    bl _nw_u8
    b 8f
51: bl _nw_str
    b 8f
; numbers with their bounds; the least and the greatest i32 are none
6:  ldrh w24, [x23, #ND_FLAGS]
    ubfx w24, w24, #4, #2                    ; F_LO, F_HI
    ldp x25, x26, [x23, #ND_LO]
    cmp w27, #NP_INT
    b.ne 61f
    MOV32 w9, 0x80000000
    cmp w25, w9
    and w10, w24, #2
    csel w24, w10, w24, eq
    mvn w9, w9
    cmp w26, w9
    and w10, w24, #1
    csel w24, w10, w24, eq
61: mov x0, x20
    mov w1, w24
    bl _nw_u8
    mov x1, x25
    tbz w24, #0, 62f
    bl Lbound
62: tbz w24, #1, 8f
    mov x1, x26
    bl Lbound
8:  ldr x1, [sp, #NN_NET+24]
    cbz x1, 9f
    CSTR x0, "minecraft:command_suggestion_type"
    bl Lnetid
    mov w1, w0
    mov x0, x20
    bl _nw_varint
9:  LEAVE
; Lbound(x1 the bound as ND has it, w27 NP_*, x20 WB*)
Lbound:
    mov x0, x20
    cmp w27, #NP_FLOAT
    b.lo 1f
    b.hi 2f
    fmov d0, x1
    fcvt s0, d0
    fmov w1, s0
1:  b _nw_i32
2:  b _nw_i64
; _gc_line_as(cstr as the packet has it, w1 permission level): a command of the player whose turn it is, a guest (lan_actions/commands.rs
; guest_command). A "/" in front is part of the command there, and so makes it one that nobody knows. Everything is answered at once
FN _gc_line_as
    ENTER CS_SIZE
    mov x19, x0
    mov w20, w1
    LDX 9, gc_pl
    cbz x9, 9f
    LDW 9, _srv_who
    STW 9, gc_typist
    bl Llistline
    cbz x0, 1f
    cbz w20, 8f                              ; the names of all who play are not for everybody
    mov x19, x0
1:  mov x0, x19
    bl _strlen
    add x0, x0, #2
    bl _malloc
    cbz x0, 9f
    mov x21, x0
    mov w9, #'/'
    strb w9, [x0], #1
    mov x1, x19
    bl _strcpy
    bl Lguestcx
    mov w1, #-1
    bl _gc_swap
    mov x22, x0
    mov w23, w1
    mov x0, sp
    bl Lsource
    LDX 0, gc_cx
    ADR x1, gc_kc
    mov x2, sp
    mov x3, x21
    mov w4, w20
    bl _cmd_run
    bl Lforget
    mov x0, x22
    mov w1, w23
    bl _gc_swap
    mov x0, x21
    bl _free
9:  STW zr, gc_typist
    LEAVE
8:  CSTR x0, "command.unknown.command"
    bl _msg_lang
    cbz x0, 9b
    MOV32 w1, 0xffffff
    bl Lout
    b 9b
; Llistline(x19 cstr) -> x0 "list" or "list uuids" when the line is one of these with any white space between, else 0
Llistline:
    ENTER
    CSTR x20, "list"
    mov x21, x20
    bl 4f
    cbz w0, 9f
    mov x22, x20                             ; it is /list so far
    bl 6f
    cbz w9, 8f
    CSTR x20, "uuids"
    bl 4f
    cbz w0, 9f
    CSTR x22, "list uuids"
    bl 6f
    cbnz w9, 9f
8:  mov x0, x22
    LEAVE
9:  mov x0, #0
    LEAVE
4:  mov x13, x30                             ; the word at x20 comes next, and ends there -> w0
    bl 6f
    mov w0, #0
5:  ldrb w10, [x20], #1
    cbz w10, 51f
    ldrb w9, [x19], #1
    cmp w9, w10
    b.eq 5b
    ret x13
51: ldrb w9, [x19]
    cbz w9, 52f
    cmp w9, #' '
    b.eq 52f
    sub w10, w9, #9
    cmp w10, #13 - 9
    b.hi 53f
52: mov w0, #1
53: CSTR x20, "list"
    ret x13
6:  ldrb w9, [x19]                           ; past white space; w9 what comes then
    cmp w9, #' '
    b.eq 7f
    sub w10, w9, #9
    cmp w10, #13 - 9
    b.hi 71f
7:  add x19, x19, #1
    b 6b
71: ret

; _gc_suggest_as(cstr up to the caret, without the "/", w1 permission level) -> w0 how many completions for the player whose turn it
; is (lan_actions/commands.rs guest_suggestions). _gc_suggestion and _gc_suggest_start give these until _gc_suggest_done(): made in a CX of
; their own, so what the host is typing keeps its list
FN _gc_suggest_as
    ENTER
    mov x19, x0
    mov w20, w1
    mov w24, #0
    mov w9, #1
    STW 9, gc_sguest
    bl Lguestcx
    mov w1, #-1
    bl _gc_swap
    mov x22, x0
    mov w23, w1
    LDX 9, gc_pl
    cbz x9, 9f
    mov x0, x19
    bl _strlen
    add x0, x0, #2
    bl _malloc
    cbz x0, 9f
    mov x21, x0
    mov w9, #'/'
    strb w9, [x0], #1
    mov x1, x19
    bl _strcpy
    LDX 0, gc_cx
    mov x1, x21
    mov w2, w20
    ADR x3, gc_kc
    bl _cmd_suggest
    mov w24, w0
    mov x0, x21
    bl _free
9:  mov x0, x22
    mov w1, w23
    bl _gc_swap
    STW 24, gc_sn
    mov w0, w24
    LEAVE
FN _gc_suggest_done
    STW zr, gc_sguest
    ret

; Llocated: the search of a typed /locate has ended: the same line once more, from the same place, and op_locate takes the
; answer. So the messages are those of every other /locate
Llocated:
    ENTER
    LDW 9, gc_locwait
    cbz w9, 9f
    bl _loc_poll
    cbz w0, 9f
    STW zr, gc_locwait
    bl Lforget
    mov w9, #LOC_ANSWER
    STW 9, gc_loc
    LDX 0, gc_cx
    ADR x1, gc_kc
    ADR x2, gc_loccs
    ADR x3, gc_locline
    bl Llevel
    mov w4, w9
    bl _cmd_run
    STW zr, gc_loc
    bl Lforget
9:  LEAVE

; _gc_suggest(cstr text up to the caret) -> how many completions. _gc_suggestion(w0 i) -> cstr or NULL.
; _gc_suggest_start() -> w0 the byte of that text they replace from
FN _gc_suggest
    LDX 9, gc_pl
    cbz x9, 1f
    ldrb w9, [x0]
    cmp w9, #'/'
    b.ne 1f
    mov x1, x0
    LDX 0, gc_cx
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    cmp w9, #0
    mov w2, #4
    csel w2, w2, wzr, ne
    ADR x3, gc_kc
    b _cmd_suggest
1:  mov x0, #0
    ret
FN _gc_suggestion
    mov w1, w0
    LDW 9, gc_sguest
    cbnz w9, 1f
    LDX 0, gc_cx
    b _cmd_sugg
1:  LDW 9, gc_sn
    mov x0, #0
    cmp w1, w9
    b.hs 2f
    LDX 0, gc_gcx
    b _cmd_sugg
2:  ret
FN _gc_suggest_start
    LDW 9, gc_sguest
    cbnz w9, 1f
    LDX 0, gc_cx
    b _cmd_sugg_start
1:  LDW 9, gc_sn
    mov w0, #0
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDX 0, gc_gcx
    bl _cmd_sugg_start
    sub w0, w0, #1                           ; the "/" was not in the text
    ldp x29, x30, [sp], #16
2:  ret

; ---------------------------------------------------------------- what commands ask

; gc_say(user, reader, KM*, w3 SAY_*)
.section __TEXT,__const
.p2align 2
gc_colors: .long 0xffffff, 0xff5555, 0xffffff, 0xffffff, 0xaaaaaa, 0xff5555
.text
gc_say:
    LDW 9, gc_loc
    cmp w9, #LOC_BEGUN
    b.ne 2f
    ret
2:  ENTER
    mov x20, x1
    mov x21, x2
    mov w22, w3
    ADR x9, gc_colors
    ldr w19, [x9, w3, uxtw #2]
    cmp w3, #SAY_PLACE
    b.eq 1f
    mov x0, x2
    ADR x1, gc_text
    mov x2, #8192
    bl _msg_text
    cmp w22, #SAY_ALL
    b.eq 4f
    cmp w22, #SAY_TO
    b.lo 3f
    tbz x20, #32, 3f
    LDW 9, gc_typist
    cmp w9, w20
    b.eq 3f
    mov w0, w20                              ; for another player than the one who typed
    bl Lline
    LEAVE
1:  ; where the error is: the text before it gray, the rest underlined, all with the font's own codes
    ldr x10, [x21, #KM_A+8]
    ldr x11, [x21, #KM_A+24]
    stp x10, x11, [sp, #-16]!
    ADR x0, gc_text
    mov x1, #8192-256
    CSTR x2, "\302\2477%s\302\247c\302\247n%s\302\247r\302\247c\302\247o"
    bl _snprintf
    add sp, sp, #16
    ADR x0, gc_text
    bl _strlen
    ADR x1, gc_text
    add x1, x1, x0
    mov x0, x21
    mov x2, #256
    bl _msg_text
3:  ADR x0, gc_text
    mov w1, w19
    bl Lout
    LEAVE
4:  ADR x0, gc_text                          ; everybody: who typed it, then the others
    mov w1, w19
    bl Lout
    bl Lwhos
    ADR x23, gc_whos
    LDW 24, gc_nwho
    LDW 25, gc_typist
5:  cbz w24, 6f
    sub w24, w24, #1
    ldr w0, [x23], #4
    cmp w0, w25
    b.eq 5b
    bl Lline
    b 5b
6:  LEAVE
; Lline(w0 who, w19 colour): the line in gc_text on that player's screen
Lline:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, gc_text
    stp x9, x19, [sp, #16]
    mov w1, #SHOW_LINE
    add x2, sp, #16
    bl _srv_show
    ldp x29, x30, [sp], #32
    ret

; _gc_chat(cstr, w1 rgb): a ready _gc_say_fn: the line in the chat of screens.s, its colour as the font's own code
FN _gc_chat
    ENTER 16
    mov x19, x0
    MOV32 w9, 0xff5555                       ; red
    CSTR x20, "\302\247c"
    cmp w1, w9
    b.eq 1f
    MOV32 w9, 0xaaaaaa                       ; gray, italic: whispers
    CSTR x20, "\302\2477\302\247o"
    cmp w1, w9
    b.ne 2f
1:  sub sp, sp, #1040
    mov x0, sp
    mov x1, x20
    mov x2, #1024
    bl _strlcpy
    mov x0, sp
    mov x1, x19
    mov x2, #1024
    bl _strlcat
    mov x19, sp
2:  mov x0, x19
    ldrb w9, [x0]                            ; "<name> ..." is chat, everything else has the bar of the game's own lines
    cmp w9, #'<'
    cset w1, ne
    bl _ui_chat
    LEAVE

; Ldimlist: gc_list for L_DIMS, the w2-th dimension that can be entered
Ldimlist:
    ENTER
    mov w20, w2
    mov w19, #0
1:  mov w0, w19
    bl _dim_can
    cbz w0, 2f
    cbz w20, 3f
    sub w20, w20, #1
2:  add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    mov x0, #0
    LEAVE
3:  mov w9, w19
    bl Ldimstr
    LEAVE

; gc_list(user, w1 L_*, w2 i) -> cstr or NULL
gc_list:
    cmp w1, #L_MARKERS
    b.eq 5f
    cmp w1, #L_RECIPES
    b.eq Lrecipes
    cmp w1, #L_OBJECTIVES
    b.eq 7f
    sub w9, w1, #L_TEAMS
    cmp w9, #(L_CRITERIA - L_TEAMS)
    b.ls 7f
    cmp w1, #L_DIMS
    b.eq Ldimlist
    cmp w1, #L_STORAGES
    b.eq 72f
    cmp w1, #L_FUNCTIONS
    b.eq 73f
    cmp w1, #L_TEMPLATES
    b.eq 74f
    sub w9, w1, #L_SCHEDULES
    cmp w9, #(L_PREDICATES - L_SCHEDULES)
    b.ls 73f
    sub w9, w1, #L_ADVANCEMENTS
    cmp w9, #(L_ADVCRIT - L_ADVANCEMENTS)
    b.ls 71f
    cmp w1, #L_PLAYERS
    b.eq Lplayers
    cbnz w2, 9f
    cmp w1, #L_DIMS
    b.ne 9f
    LDX 0, gc_lvl
    b Ldimname
5:  ADR x9, gc_marks                         ; the w2-th that is meant for commands
    LDW 10, gc_nmarks
6:  cbz w10, 9f
    ldr x0, [x9]
    ldr w11, [x9, #20]
    add x9, x9, #24
    sub w10, w10, #1
    cbz w11, 6b
    subs w2, w2, #1
    b.pl 6b
    ret
7:  LDX 0, gc_cx
    b _sc_list
71: LDX 0, gc_cx
    b _advc_list
72: b _data_list
73: b _fn_list
74: b _plc_list
9:  mov x0, #0
    ret

; gc_look(user, w1 0 block 1 point, f64 out[3]) -> 1
gc_look:
    ENTER HT_SIZE+56                         ; HT, eye at 40, direction at 64
    mov w19, w1
    mov x20, x2
    LDX 21, gc_pl
    add x0, sp, #64
    ldr s0, [x21, #PL_PITCH]
    ldr s1, [x21, #PL_YAW]
    bl _jm_look
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp, #40]
    str d2, [sp, #56]
    add x0, sp, #40
    add x1, sp, #64
    ldr w9, [x21, #PL_MODE]
    fmov d0, #4.5
    fmov d1, #5.0
    cmp w9, #GM_CREATIVE
    fcsel d0, d1, d0, eq
    mov x2, sp
    bl _ray_pick
    cbz w0, 9f
    cbnz w19, 1f
    ldp w9, w10, [sp, #HT_X]
    ldr w11, [sp, #HT_Z]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    b 2f
1:  ldp d0, d1, [sp, #HT_POINT]
    ldr d2, [sp, #HT_POINT+16]
2:  stp d0, d1, [x20]
    str d2, [x20, #16]
    mov w0, #1
9:  LEAVE

; Lwhos: who plays now, into gc_whos and gc_nwho. Keeps x1 and x2
Lwhos:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    ADR x0, gc_whos
    mov w1, #MAXWHO
    bl _srv_players
    STW 0, gc_nwho
    ldp x1, x2, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lplayers(w2 i) -> x0 the name of the i-th player, 0 past the last: L_PLAYERS
Lplayers:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbnz w2, 1f
    bl Lwhos
1:  LDW 10, gc_nwho
    mov x0, #0
    cmp w2, w10
    b.hs 2f
    ADR x9, gc_whos
    ldr w9, [x9, w2, uxtw #2]
    bl Lnameof
2:  ldp x29, x30, [sp], #16
    ret
; gc_ents(user, w1 i) -> handle. The players are the first; asking for the one after the last takes down who else is there now
gc_ents:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cbnz w1, 1f
    bl Lwhos
1:  LDW 9, gc_nwho
    subs w10, w1, w9
    b.hs 4f
    ADR x9, gc_whos
    ldr w0, [x9, w1, uxtw #2]
    MOV64 x9, H_PLAYER
    orr x0, x0, x9
    b 3f
4:  add w1, w10, #1                          ; from 1 on, as with one player
    str w1, [sp, #16]
    cmp w1, #1
    b.ne 2f
    STW zr, gc_nids
    LDX 0, gc_lvl
    ADR x1, Lcollect
    mov x2, #0
    bl _ent_each
2:  ldr w1, [sp, #16]
    sub w1, w1, #1
    LDW 9, gc_nids
    mov x0, #0
    cmp w1, w9
    b.hs 3f
    LDX 9, gc_ids
    ldr w0, [x9, w1, uxtw #2]
    orr x0, x0, #H_ENT
3:  ldp x29, x30, [sp], #32
    ret
Lcollect:                                    ; (EN*, ctx)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    tst w9, #EF2_REMOTE                      ; a guest's body: that player was there already
    b.ne 9f
    LDW 20, gc_nids
    LDW 9, gc_capids
    cmp w20, w9
    b.lo 1f
    cmp w9, #0
    mov w10, #512
    lsl w9, w9, #1
    csel w9, w9, w10, ne
    STW 9, gc_capids
    LDX 0, gc_ids
    ubfiz x1, x9, #2, #32
    bl _realloc
    STX 0, gc_ids
1:  LDX 9, gc_ids
    ldr w10, [x19, #EN_ID]
    str w10, [x9, w20, uxtw #2]
    add w20, w20, #1
    STW 20, gc_nids
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lcustname(x23 EN*) -> x0 its CustomName as plain text in the arena of the command, or 0. Colors are left out: name=
; compares the plain text. entname.s has it ready; one longer than NAME_CAP - 1 bytes is cut
.set NAME_CAP, 1024
Lcustname:
    ENTER NAME_CAP
    LDX 28, gc_cx
    mov x0, x23
    mov x1, sp
    mov x2, #NAME_CAP
    bl _name_plain
    cbz x0, 9f
    mov x20, x0
    add x0, x0, #1
    bl _cx_al
    mov x1, sp
    add x2, x20, #1
    bl _memcpy
    LEAVE
9:  mov x0, #0
    LEAVE

; gc_view(user, x1 handle, KE*) -> 1
gc_view:
    OPTURN
    ENTER
    mov x20, x1
    mov x19, x2
    LDX 21, gc_pl
    bl Lent
    cbnz w24, 1f
    cbz x23, 9f
    bl Lcustname
    str x0, [x19, #KE_NAME]
    ldr w9, [x23, #EN_TYPE]
    ldr w10, [x23, #EN_FLAGS]
    ldr s0, [x23, #EN_HEALTH]
    ldr s1, [x23, #EN_MAXHP]
    mov w11, #2
    fcmp s1, #0.0                            ; a living thing has health
    b.le 2f
    mov w11, #6
    fcmp s0, #0.0
    b.gt 2f
    mov w11, #4
2:  stp w9, w11, [x19, #KE_TYPE]
    ldp d0, d1, [x23, #EN_POS]
    ldr d2, [x23, #EN_POS+16]
    ldp s4, s5, [x23, #EN_WIDTH]
    ldp w9, w10, [x23, #EN_YAW]
    ldr s6, [x23, #E_EYE]
    ldp x13, x14, [x23, #EN_UUID]
    ldr x0, [x23, #EN_LEVEL]
    b 3f
1:  ; the player
    LDW 9, gc_ptype
    mov w11, #7
    LDW 10, _sv_dead
    cmp w10, #0
    mov w10, #5
    csel w11, w11, w10, eq
    stp w9, w11, [x19, #KE_TYPE]
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_XPLEVEL]
    ldr w10, [x21, #PL_MODE]
    stp w9, w10, [x19, #KE_LEVEL]
    bl Lplname
    str x0, [x19, #KE_NAME]
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    MOV32 w9, 0x3f19999a                     ; 0.6
    fmov s4, w9
    PLHEIGHT s5, x21
    ldp w9, w10, [x21, #PL_YAW]
    ldr s6, [x21, #PL_EYE]
    ADR x11, _entsave_player_uuid
    ldp x13, x14, [x11]
    LDW 0, _srv_who
    cbz w0, 31f
    bl _srv_uuid
    ldp x13, x14, [x0]
    rev x13, x13                             ; bytes, the high ones first
    rev x14, x14
    ldp d0, d1, [x21, #PL_POS]               ; what the call may have changed
    ldr d2, [x21, #PL_POS+16]
    MOV32 w9, 0x3f19999a
    fmov s4, w9
    PLHEIGHT s5, x21
    ldp w9, w10, [x21, #PL_YAW]
    ldr s6, [x21, #PL_EYE]
31: LDX 0, gc_lvl
3:  stp d0, d1, [x19, #KE_X]
    str d2, [x19, #KE_Z]
    stp w9, w10, [x19, #KE_YAW]
    str s6, [x19, #KE_EYE]
    stp x13, x14, [x19, #KE_UHI]
    fcvt d4, s4
    fcvt d5, s5
    fmov d3, #0.5
    fmul d4, d4, d3
    fsub d6, d0, d4
    fsub d7, d2, d4
    stp d6, d1, [x19, #KE_BOX]
    str d7, [x19, #KE_BOX+16]
    fadd d6, d0, d4
    fadd d5, d1, d5
    fadd d7, d2, d4
    stp d6, d5, [x19, #KE_BOX+24]
    str d7, [x19, #KE_BOX+40]
    bl Ldimname
    str x0, [x19, #KE_DIM]
    RET1
9:  RET0

; gc_test(user, x1 handle, SF*) -> 1. Tags are kept here, teams and scores by score.s, advancements by
; advcmd.s, NBT and predicates by predicate.s. command.s turns "!" round; a predicate that is not there never holds
gc_test:
    OPTURN
    ldr w9, [x2, #SF_KIND]
    cmp w9, #O_NBT
    b.eq 5f
    cmp w9, #O_PRED
    b.eq 6f
    cmp w9, #O_ADV
    b.eq 4f
    cmp w9, #O_TEAM
    b.eq 1f
    cmp w9, #O_SCORES
    b.eq 1f
    cmp w9, #O_TAG
    b.ne 8f
    ldr x9, [x2, #SF_STR]
    mov w0, #0
    tst x1, #H_PLAYER
    csel w0, w1, wzr, eq
    ldrb w10, [x9]
    mov x1, x9
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w10, 2f
    bl Ltagfind
    cmp x0, #0
    cset w0, ne
    b 3f
2:  bl Lanytag                               ; "tag=": without any
    eor w0, w0, #1
3:  ldp x29, x30, [sp], #16
    ret
4:  tst x1, #H_PLAYER                        ; only a player has any
    mov w0, #0
    b.eq 8f
    mov x0, x2
    b _advc_test
5:  ldr x0, [x2, #SF_STR]
    b _pred_nbt
6:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x2, #SF_NEG]
    str w9, [sp, #16]
    ldr x0, [x2, #SF_STR]
    bl _pred_sel
    ldr w9, [sp, #16]
    cmp w9, #0
    cset w9, ne
    cmp w0, #0
    csel w0, w9, w0, lt
    ldp x29, x30, [sp], #32
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x23, [sp, #16]
    stp x24, x2, [sp, #32]
    mov x20, x1
    bl Lent
    ADR x0, _sb_me
    cbnz w24, 11f
    mov x0, x23
    cbz x23, 12f
    bl _sb_who
11: ldr x1, [sp, #40]
    bl _sc_test
12: ldp x20, x23, [sp, #16]
    ldr x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
8:  mov w0, #0
    ret
; _gc_turn(w0 a guest's entity id): the tags and the attributes of the player (0) and those of that id change places. Twice is as
; before. With _srv_seat_swap, on the way in and on the way out: the entities' are in the same lists. A leaf
FN _gc_turn
    LDX 9, gc_tags
    LDW 10, gc_ntags
    mov x13, #16
    mov w14, #2
1:  cbz w10, 2f
    ldr w11, [x9]
    cmp w11, w0
    csel w12, wzr, w11, eq
    cmp w11, #0
    csel w12, w0, w12, eq
    str w12, [x9]
    add x9, x9, x13
    sub w10, w10, #1
    b 1b
2:  subs w14, w14, #1
    b.eq 3f
    ADR x9, gc_ars
    LDW 10, gc_nar
    mov x13, #AR_SIZE
    b 1b
3:  ret
; _gc_body_tick(): once a tick for each player, in that player's turn. A new body has the bases of the old one, not the modifiers
; (restoreFrom, assignBaseValues). _gc_tick calls it for the host. Leaf
FN _gc_body_tick
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w10, le
    LDW 11, gc_dead
    STW 10, gc_dead
    cmp w10, w11
    b.hs 3f                                  ; alive again only when it was dead before
    ADR x9, gc_ars
    LDW 10, gc_nar
    mov x11, #AR_SIZE
1:  cbz w10, 3f
    ldr w12, [x9, #AR_ID]
    cbnz w12, 2f
    str wzr, [x9, #AR_N]
2:  add x9, x9, x11
    sub w10, w10, #1
    b 1b
3:  ret
; _gc_none(): the player has no tags and no changed attributes any more. In a guest's turn, before he goes for good
FN _gc_none
    ENTER
    mov w0, #0
    bl Ltagsof
    bl Larsown
    LEAVE
; Larsown(): the player's attributes are as if nobody had changed them. The entities keep theirs
Larsown:
    ENTER
    mov w0, #0
    bl Lardrop
    LDW 20, gc_nar
    bl Larsclear
    STW 20, gc_nar
    LEAVE
Lanytag:                                     ; (w0 EN_ID or 0) -> w0 1 when it has one. Leaf
    LDX 9, gc_tags
    LDW 10, gc_ntags
1:  cbz w10, 2f
    ldr w11, [x9], #16
    sub w10, w10, #1
    cmp w11, w0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; ---------------------------------------------------------------- blocks

; Lhere(x1 dimension) -> w0 1 when it is the level the player is in
Lhere:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    LDX 0, gc_lvl
    bl Ldimname
    ldr x1, [sp, #16]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
; gc_get(user, dimension, w2 x, w3 y, w4 z) -> state, -1 not loaded, -2 outside
gc_get:
    ENTER
    mov w19, w2
    mov w20, w3
    mov w21, w4
    LDX 22, gc_lvl
    bl Lhere
    cbz w0, 8f
    ldp w9, w10, [x22, #LVL_MINY]
    sub w9, w20, w9
    cmp w9, w10
    b.hs 7f
    mov x0, x22
    mov w1, w19
    mov w2, w21
    bl _lvl_loaded
    cbz w0, 8f
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    LEAVE
7:  mov w0, #-2
    LEAVE
8:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- items

; Lforget: the stacks kept for a command go
Lforget:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, gc_keep
    LDW 20, gc_nkeep
    LDW 9, gc_keep0
    sub w20, w20, w9
    mov w10, #SK_SIZE
    umaddl x19, w9, w10, x19
1:  cbz w20, 2f
    mov x0, x19
    bl _item_clear
    add x19, x19, #SK_SIZE
    sub w20, w20, #1
    b 1b
2:  LDW 9, gc_keep0
    STW 9, gc_nkeep
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lkeep() -> x0 a free kept stack, 0 when there are MAXKEEP; w1 its number
Lkeep:
    LDW 1, gc_nkeep
    mov x0, #0
    cmp w1, #MAXKEEP
    b.hs 1f
    add w9, w1, #1
    STW 9, gc_nkeep
    ADR x0, gc_keep
    add x0, x0, x1, lsl #5
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
1:  ret

; Lcompstr(const SK*) -> x0 its components as command.s hands them on: NULL for none, else a text that names a
; kept copy, so nothing of them is lost on the way
Lcompstr:
    ENTER 16
    mov x19, x0
    ldr w9, [x19, #SK_DAMAGE]
    ldr x10, [x19, #SK_COMP]
    orr x9, x10, x9
    mov x20, #0
    cbz x9, 9f
    bl Lkeep
    cbz x0, 8f
    mov w21, w1
    mov x1, x19
    bl _item_copy
    ADR x20, gc_keepnames
    add x20, x20, x21, lsl #3
    str x21, [sp]
    mov x0, x20
    mov x1, #8
    CSTR x2, "\001%u"
    bl _snprintf
9:  mov x0, x20
    LEAVE
8:  ABORT "too many different stacks in one command"

; Lstack(SK *out, w1 item, w2 count, x3 components or NULL): the stack a command means. The caller clears it
Lstack:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x3
    mov w21, w2
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    cbz x20, 1f
    ldrb w9, [x20]
    cmp w9, #KEEP_MARK
    b.eq 2f
1:  bl _item_set
    cbz x20, 9f
    ldrb w9, [x20]                           ; "[]" is none
    cbz w9, 9f
    bl Lnwopen
    mov x1, x0
    mov x0, x20
    bl _snbt_comps
    cbz w0, 8f
    mov x0, sp
    bl Lnwroot
    mov x0, sp
    bl Lfullids
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    b 9f
2:  add x0, x20, #1
    bl _atoi
    ADR x9, gc_keep
    ubfiz x0, x0, #5, #32
    add x1, x9, x0
    mov x0, x19
    bl _item_copy
    str w21, [x19, #SK_COUNT]
9:  LEAVE
8:  ABORT "these item components cannot be read"

; Lfullids(NV *io): the components of an item, now with minecraft: in front of every id inside them that has no namespace. They are
; in gc_idnw then, until the next call. Lstack is of ItemParser, crates/horizon-items/src/item_data.rs read_levels and
; canonical_component_value
Lfullids:
    ENTER
    mov x19, x0
    ADR x20, gc_idnw
    mov x0, x20
    bl _nbtw_free
    mov x0, x20
    bl _nbtw_init
    mov x0, x19
    mov x1, x20
    bl _comp_ids
    cbz w0, 9f
    mov x0, x19
    ldp x1, x2, [x20, #NW_BUF]
    bl _nbtr_root
9:  LEAVE
.zerofill __DATA,__bss,gc_idnw,NW_SIZE,3

; Lnwopen() -> x0 the NBT writer of this file, empty. Lnwroot(NV *out): what was written, read back -> w0 1
Lnwopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, gc_nw
    bl _nbtw_free
    ADR x0, gc_nw
    bl _nbtw_init
    ADR x0, gc_nw
    ldp x29, x30, [sp], #16
    ret
Lnwroot:
    ADR x9, gc_nw
    ldp x1, x2, [x9, #NW_BUF]
    b _nbtr_root

; K_GIVE: GiveCommand.giveItem. Stacks of the item's size go into the inventory; what does not fit lies at the
; player's eyes and can be picked up at once
op_give:
    OPENTER SK_SIZE
    tbz x20, #32, 9f
    ldr w23, [x19, #QA_B]
1:  mov x0, sp
    ldr w1, [x19, #QA_A]
    mov w2, #1
    ldr x3, [x19, #QA_S]
    bl Lstack
    mov x0, sp
    bl _item_max
    cmp w0, w23
    csel w24, w0, w23, lt
    str w24, [sp, #SK_COUNT]
    ADR x0, _sv_inv
    mov x1, sp
    bl _inv_add
    mov x0, sp
    bl _item_empty
    cbnz w0, 2f
    mov x0, x22
    mov x1, sp
    mov x2, x21
    mov w3, #0
    bl _item_throw
    cbz x0, 2f
    str wzr, [x0, #EN_PICKUP]
2:  mov x0, sp
    bl _item_clear
    subs w23, w23, w24
    b.gt 1b
    RET1
9:  RET0

; K_CLEAR: A item or -1, B at most (-1 all, 0 only count), C tag or -1 -> how many. Inventory.clearOrCountMatchingItems,
; then what the mouse carries and the 2x2 grid of the player's own menu
op_clear:
    OPENTER
    mov w23, #0                              ; found
    tbz x20, #32, 9f
    ldr w24, [x19, #QA_B]                    ; how many may still go
    ADR x25, _sv_inv
    mov w26, #IV_N
2:  bl Lclear1
    add x25, x25, #SK_SIZE
    subs w26, w26, #1
    b.ne 2b
    LDW 9, _sv_open
    cbz w9, 8f
    ADR x25, _sv_menu+MN_CARRIED
    bl Lclear1
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cbnz w9, 7f
    ADR x25, _sv_menu+MN_CRAFT
    mov w26, #4
3:  bl Lclear1
    add x25, x25, #SK_SIZE
    subs w26, w26, #1
    b.ne 3b
7:  ADR x0, _sv_menu
    bl _menu_changed
8:  ldr w9, [x19, #QA_B]
    cbz w9, 9f
    bl Linvchanged
9:  mov w0, w23
    LEAVE
; Lclear1: the stack at x25 against the QA at x19; w23 += matching, w24 left
Lclear1:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x25
    bl _item_empty
    cbnz w0, 9f
    ldr w1, [x25, #SK_ITEM]
    ldr w9, [x19, #QA_A]
    tbnz w9, #31, 1f
    cmp w9, w1
    b.ne 9f
1:  ldr w0, [x19, #QA_C]
    tbnz w0, #31, 2f
    bl _tag_has
    cbz w0, 9f
2:  ldr x1, [x19, #QA_S]
    cbz x1, 21f
    mov x0, x25
    bl Litests
    cbz w0, 9f
21: ldr w9, [x25, #SK_COUNT]
    ldr w10, [x19, #QA_B]
    cbz w10, 3f                              ; only counting
    tbnz w10, #31, 4f
    cmp w24, w9
    csel w9, w24, w9, lt
    sub w24, w24, w9
4:  add w23, w23, w9
    ldr w10, [x25, #SK_COUNT]
    subs w10, w10, w9
    str w10, [x25, #SK_COUNT]
    b.gt 9f
    mov x0, x25
    bl _item_clear
    b 9f
3:  add w23, w23, w9
9:  ldp x29, x30, [sp], #16
    ret
Linvchanged:                                 ; whoever draws the inventory looks again. Clobbers x9, w10
    ADR x9, _sv_inv+IV_CHANGED
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; K_TP: TeleportCommand.performTeleport
op_tp:
    OPENTER
    mov w27, #-1                             ; the dimension to go to when it is another one
    ldr x1, [x19, #QA_D]
    cbz x1, 1f
    bl Lhere
    cbnz w0, 1f
    ldr x0, [x19, #QA_D]
    bl Ldimof
    mov w27, w0
1:  bl Lent
    ldp d8, d9, [x19, #QA_P]
    ldr d10, [x19, #QA_P+16]
    ldr w25, [x19, #QA_A]
    ldr w26, [x19, #QA_B]
    ldp s11, s12, [x19, #QA_F]
    fmov s0, s12                             ; pitch % 360 into -90..90
    MOV32 w9, 0x43b40000
    fmov s1, w9
    bl _fmodf
    MOV32 w9, 0x42b40000
    fmov s1, w9
    fneg s2, s1
    fminnm s0, s0, s1
    fmaxnm s12, s0, s2
    tbz w27, #31, Ltpfar
    cbz w24, 5f
    bl _sv_close                             ; ServerPlayer.teleport closes what is open
    stp d8, d9, [x21, #PL_POS]
    str d10, [x21, #PL_POS+16]
    stp d8, d9, [x21, #PL_PREV]
    str d10, [x21, #PL_PREV+16]
    tbnz w26, #0, 2f
    str xzr, [x21, #PL_VEL]
2:  str xzr, [x21, #PL_VEL+8]
    tbnz w26, #2, 3f
    str xzr, [x21, #PL_VEL+16]
3:  ldr w9, [x21, #PL_FLAGS]
    orr w9, w9, #PF_GROUND
    str w9, [x21, #PL_FLAGS]
    cbz w25, 8f
    stp s11, s12, [x21, #PL_YAW]
    b 8f
5:  cbz x23, 9f
    mov x0, x23
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_set_pos
    stp d8, d9, [x23, #EN_PREV]
    str d10, [x23, #EN_PREV+16]
    str xzr, [x23, #EN_VEL+8]
    cbz w25, 6f
    stp s11, s12, [x23, #EN_YAW]
    stp s11, s12, [x23, #EN_PYAW]
    str s11, [x23, #EN_HEADYAW]
    str s11, [x23, #EN_PHEADYAW]
6:  ldr w9, [x23, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x23, #EN_FLAGS]
    mov x0, x23
    mov x1, #0
    bl _ent_support
    mov x0, x23
    bl _hang_moved                           ; a frame or a painting: into that block
    ldr x9, [x23, #EN_AI]
    cbz x9, 8f
    mov x0, x23
    bl _nav_stop
8:  RET1
9:  RET0
; to another dimension: the player between this tick and the next (dimension.s), the others at once into the list of
; arrivals (portalent.s)
Ltpfar:
    cbz w24, 11f
    LDW 9, _srv_who                          ; only the host's world changes; a guest is where the host is
    cbz w9, 1f
    ABORT "this dimension cannot be entered yet"
11: cbz x23, 9b
1:  sub sp, sp, #DT_SIZE
    stp w27, wzr, [sp]                       ; DTK_PLACE
    stp d8, d9, [sp, #DT_POS]
    str d10, [sp, #DT_POS+16]
    add x9, x21, #PL_YAW
    add x10, x21, #PL_VEL
    cbnz w24, 3f
    add x9, x23, #EN_YAW
    add x10, x23, #EN_VEL
3:  cbnz w25, 2f
    ldp s11, s12, [x9]
2:  stp s11, s12, [sp, #DT_YAW]
    ldr d0, [x10]
    ldr d2, [x10, #16]
    movi d1, #0
    tst w26, #1
    fcsel d0, d0, d1, ne
    tst w26, #4
    fcsel d2, d2, d1, ne
    stp d0, d1, [sp, #DT_VEL]
    str d2, [sp, #DT_VEL+16]
    cbz w24, 4f
    mov x0, sp
    bl _dim_go
    add sp, sp, #DT_SIZE
    cbz w0, 8b
    ABORT "this dimension cannot be entered yet"
4:  mov x0, x23
    mov x1, sp
    bl _dim_send
    add sp, sp, #DT_SIZE
    cbz w0, 8b
    ABORT "it cannot go to that dimension"

; K_KILL: Entity.kill. The player and mobs die of generic_kill, so loot, death screen and score follow; the rest is gone
op_kill:
    OPENTER
    bl Lent
    MOV32 w9, 0x7f7fffff                     ; Float.MAX_VALUE
    fmov s8, w9
    cbz w24, 1f
    LDW 9, _sv_dead
    cbnz w9, 9f
    ADR x0, _sv_vit
    LDW 1, gc_dkill
    fmov s0, s8
    mov x2, #0
    bl _vit_hurt
    RET1
1:  cbz x23, 9f
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2f
    mov x0, x23
    LDW 1, gc_dkill
    fmov s0, s8
    mov x2, #0
    bl _ent_hurt
    RET1
2:  mov x0, x23
    bl _drg_killed                           ; a crystal tells the fight in the End
    mov x0, x23
    mov w1, #1 | 4                           ; AbstractBoat.remove: its lead falls
    bl _lead_drop
    mov x0, x23                              ; and what it, or a knot, held
    bl _lead_cut
    mov x0, x23
    bl _hang_killed
    mov x0, x23
    bl _ent_remove
    RET1
9:  RET0

; K_SPAWN: SummonCommand.createEntity. B 1 = for "execute summon", which leaves the yaw at 0. A mob without NBT is made
; and finalized. Everything else is a compound {id, Pos, what the NBT says}, read as if it came from a chunk
.set SP_NW, NV_SIZE*2+NI_SIZE
op_spawn:
    OPENTER SP_NW+NW_SIZE
    ldr w24, [x19, #QA_A]
    ldr w9, [x22, #LVL_DIFFICULTY]
    cbnz w9, 1f
    ADR x9, gc_nopeace
    ldrb w9, [x9, w24, uxtw]
    cbz w9, 1f
    mov x0, #-2
    LEAVE
1:  ; a type nobody has code for would stand there as nothing
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ETREC x25, x0, x24
    ldr x20, [x19, #QA_S]
    ldr w9, [x25, #ET_HEALTH]
    cbz w9, 2f
    cbnz x20, 3f
    mov x0, x22
    mov w1, w24
    ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x23, x0
    movi d8, #0
    ldr w9, [x19, #QA_B]
    cbnz w9, 11f
    bl _arc4random                           ; /summon alone turns it: random * 360
    ucvtf s8, w0
    MOV32 w9, 0x33b40000                     ; 360 / 2^32
    fmov s1, w9
    fmul s8, s8, s1
11: str s8, [x23, #EN_YAW]
    str s8, [x23, #EN_PYAW]
    stp s8, s8, [x23, #EN_HEADYAW]
    stp s8, s8, [x23, #EN_PHEADYAW]
    mov x0, x23
    mov x1, x22
    mov w2, #8                               ; EntitySpawnReason.COMMAND
    mov x3, #0
    bl _spawn_finalize_any
    b 7f
2:  ADR x9, _ent_g                           ; no mob: does it do anything?
    ldr x9, [x9, #G_TYPEFN]
    cbz x9, 8f
    mov w10, #24
    umaddl x9, w24, w10, x9
    ldr x9, [x9]
    cbz x9, 8f

3:  bl Lnwopen
    cbz x20, 31f
    mov x1, x0
    mov x0, x20
    bl _snbt_compound
    cbz w0, 81f
    b 32f
31: CSTR x1, ""
    bl _nbtw_begin
    ADR x0, gc_nw
    bl _nbtw_end
32: mov x0, sp
    bl Lnwroot
    add x21, sp, #SP_NW
    mov x0, x21
    bl _nbtw_init
    mov x0, x21
    CSTR x1, ""
    bl _nbtw_begin
    ldr w0, [x25, #ET_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x21
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, x21
    CSTR x1, "Pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    mov w26, #QA_P
34: ldr d0, [x19, x26]
    mov x0, x21
    mov x1, #0
    bl _nbtw_double
    add w26, w26, #8
    cmp w26, #QA_P+24
    b.lo 34b
    add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_iter
4:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 5f
    ldr x9, [sp, #NV_SIZE+NV_KEY]            ; those two are ours
    ldr w10, [sp, #NV_SIZE+NV_KEYLEN]
    cmp w10, #2
    b.ne 41f
    ldrh w11, [x9]
    mov w12, #'i' | 'd' << 8
    cmp w11, w12
    b.eq 4b
41: cmp w10, #3
    b.ne 42f
    ldrh w11, [x9]
    ldrb w9, [x9, #2]
    mov w12, #'P' | 'o' << 8
    cmp w11, w12
    b.ne 42f
    cmp w9, #'s'
    b.eq 4b
42: mov x0, x21
    add x1, sp, #NV_SIZE
    bl _save_entry
    b 4b
5:  mov x0, x21
    bl _nbtw_end
    mov x0, sp
    ldp x1, x2, [x21, #NW_BUF]
    bl _nbtr_root
    mov x0, x22
    mov x1, sp
    bl _entsave_summon
    mov x23, x0
    cmp x0, #0
    b.le 6f
    mov x1, sp
    bl _gc_tags_read
6:  mov x0, x21
    bl _nbtw_free
    cmp x23, #0
    b.gt 7f
    mov x0, x23                              ; 0 failed, -1 its UUID is taken
    LEAVE
7:  ldr w0, [x23, #EN_ID]
    orr x0, x0, #H_ENT
    LEAVE
8:  ABORT "this kind of entity is not here yet"
81: ABORT "this NBT cannot be read"
9:  RET0

; _gc_tags_read(EN* or 0 the player, const NV *compound) -> w0 1: it had "Tags", and they are its command tags now.
; entsave.s calls it for what a chunk brings, and the player's compound comes through _save_hooks
FN _gc_tags_read
    ENTER NV_SIZE*2+NI_SIZE
    mov w19, #0
    cbz x0, 1f
    ldr w19, [x0, #EN_ID]
1:  mov x0, sp
    CSTR x2, "Tags"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    bl Lwalk
2:  bl Lstep
    cbz w0, 3f
    cmp w9, #TAG_STRING
    b.ne 2b
    ADR x1, gc_text
    mov x2, #8192
    bl _nbtr_str
    tbnz w0, #31, 2b
    mov w0, w19
    ADR x1, gc_text
    bl Ltagadd
    b 2b
3:  RET1
9:  RET0
; _gc_tags_write(EN* or 0 the player, NW *open compound): "Tags"; the player's also when there are none, as a list that was
; read stays in the file otherwise. entsave.s takes an entity's out of what it keeps
FN _gc_tags_write
    ENTER
    mov x20, x1
    mov w19, #0
    cbz x0, 1f
    ldr w19, [x0, #EN_ID]
1:  mov w23, #0                              ; how many
    mov w24, #0                              ; 1 = write them
2:  LDX 21, gc_tags
    LDW 22, gc_ntags
3:  cbz w22, 6f
    ldr w9, [x21]
    ldr x25, [x21, #8]
    add x21, x21, #16
    sub w22, w22, #1
    cmp w9, w19
    b.ne 3b
    cbnz w24, 4f
    add w23, w23, #1
    b 3b
4:  mov x0, x20                              ; what is in a list has no name
    mov x1, #0
    mov x2, x25
    bl _nbtw_string
    b 3b
6:  cbnz w24, 9f
    orr w9, w19, w23
    cbz w9, 7f                               ; the player's empty one
    cbz w23, 9f
7:  mov x0, x20
    CSTR x1, "Tags"
    mov w2, #TAG_STRING
    cmp w23, #0
    csel w2, w2, wzr, ne
    mov w3, w23
    bl _nbtw_list
    mov w24, #1
    cbnz w23, 2b
9:  LEAVE

; Lwalk: the list at the caller's [sp] is walked, its walk is behind two NV. Lstep -> w0 0 at the end, else x0 the
; next NV and w9 its type
Lwalk:
    mov x9, sp
    add x0, x9, #NV_SIZE*2
    mov x1, x9
    b _nbtr_iter
Lstep:
    mov x9, sp
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x9, #NV_SIZE*2
    add x1, x9, #NV_SIZE
    str x1, [sp, #16]
    bl _nbtr_next
    mov w9, w0
    ldr x1, [sp, #16]
    cmp w0, #0
    csel x0, x1, xzr, ne
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- vitals

; K_EFFECT: LivingEntity.addEffect
op_effect:
    OPENTER EI_SIZE
    bl Lent
    ldr w25, [x19, #QA_A]
    ldr w26, [x19, #QA_C]
    ldr w27, [x19, #QA_B]
    ldr w9, [x19, #QA_E]
    cmp w9, #0
    mov w28, #6                              ; particles and icon
    csel w28, wzr, w28, ne
    cbz w24, 1f
    stp w25, w26, [sp, #EI_ID]
    stp w27, w28, [sp, #EI_DUR]
    ADR x0, _sv_vit
    mov x1, sp
    bl _vit_effect_add
    LEAVE
1:  cbz x23, 9f
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f
    ; instant health and damage act at once: HealOrHarmMobEffect.applyEffectTick, turned round for the undead
    LDW 9, gc_xheal
    LDW 10, gc_xharm
    cmp w25, w9
    ccmp w25, w10, #4, ne
    b.ne 5f
    cmp w25, w10
    cset w20, eq
    LDW 0, gc_undead
    ldr w1, [x23, #EN_TYPE]
    bl _tag_has
    mov w9, #4
    cmp w20, w0
    mov w10, #6
    csel w9, w9, w10, eq
    lsl w9, w9, w26
    scvtf s0, w9
    mov x0, x23
    b.ne 2f
    bl _ent_heal
    RET1
2:  LDW 1, gc_dmagic
    mov x2, #0
    bl _ent_hurt
    RET1
5:  mov x0, x23
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w4, w28
    bl _ent_add_effect
    LEAVE
9:  RET0

; K_UNEFFECT: A effect or -1 for all
op_uneffect:
    OPENTER
    bl Lent
    ldr w25, [x19, #QA_A]
    cbz w24, 3f
    ADR x26, _sv_vit
    tbnz w25, #31, 1f
    mov x0, x26
    mov w1, w25
    bl _vit_effect_remove
    LEAVE
1:  ldr w20, [x26, #VT_NEFF]
    cbz w20, 9f
    mov x0, x26
    bl _vit_effects_clear
    RET1
3:  cbz x23, 9f
    tbnz w25, #31, 4f
    mov x0, x23
    mov w1, w25
    bl _ent_remove_effect
    LEAVE
4:  mov w20, #0
5:  ldr w9, [x23, #E_NEFF]
    cbz w9, 6f
    mov x0, x23
    ldr w1, [x23, #E_EFF+EI_ID]
    bl _ent_remove_effect
    cbz w0, 6f
    mov w20, #1
    b 5b
6:  mov w0, w20
    LEAVE
9:  RET0

; K_MODE: ServerPlayer.setGameMode
op_mode:
    OPENTER
    tbz x20, #32, 9f
    ldr w0, [x19, #QA_A]
    bl _sv_set_mode
    cbz w0, 9f
    RET1
9:  RET0

; K_XP: A 0 add 1 set 2 query, B amount, C 0 points 1 levels
op_xp:
    OPENTER
    tbz x20, #32, 9f
    ADR x23, _sv_vit
    ldp w24, w25, [x19, #QA_A]
    ldr w25, [x19, #QA_B]
    ldr w26, [x19, #QA_C]
    ldr w0, [x23, #VT_XPLEVEL]
    bl _vit_xp_need
    mov w27, w0
    cmp w24, #1
    b.eq 3f
    b.hi 5f
    mov x0, x23
    mov w1, w25
    cbnz w26, 2f
    bl _vit_xp_add
    b 8f
2:  bl _vit_xp_levels
    b 8f
3:  cbnz w26, 4f                             ; points of this level: not as many as the next one needs
    sub w9, w27, #1
    cmp w25, w9
    b.gt 7f
    scvtf s0, w25
    scvtf s1, w27
    fdiv s0, s0, s1
    str s0, [x23, #VT_XPPROG]
    b 8f
4:  str w25, [x23, #VT_XPLEVEL]
    b 8f
5:  ldr w0, [x23, #VT_XPLEVEL]
    cbnz w26, 6f
    ldr s0, [x23, #VT_XPPROG]
    scvtf s1, w27
    fmul s0, s0, s1
    fcvtzs w0, s0
6:  LEAVE
7:  mov x0, #-1
    LEAVE
8:  mov w0, w25
    LEAVE
9:  RET0

; K_DAMAGE: V amount, A type, P place if B, C direct entity, E cause
op_damage:
    OPENTER 32
    ldr x25, [x19, #QA_E]                    ; who is to blame
    ldr x9, [x19, #QA_C]
    cmp x25, #0
    csel x25, x25, x9, ne
    mov x26, #0
    cbz x25, 2f
    mov x27, x20
    mov x20, x25
    bl Lent
    mov x20, x27
    mov x26, #1
    cbnz w24, 2f
    mov x26, x23
2:  bl Lent
    ldr d8, [x19, #QA_V]
    fcvt s8, d8
    ldr w25, [x19, #QA_A]
    cbz w24, 5f
    mov x3, #0
    ldr w9, [x19, #QA_B]
    cbz w9, 3f
    add x3, x19, #QA_P
3:  ADR x0, _sv_vit
    mov w1, w25
    fmov s0, s8
    mov x2, x26
    bl _vit_hurt_from
    LEAVE
5:  cbz x23, 9f
    mov x0, x23
    mov w1, w25
    fmov s0, s8
    mov x2, x26
    bl _ent_hurt
    LEAVE
9:  RET0

; ---------------------------------------------------------------- attributes, tags, relations

.section __DATA,__const
.p2align 3
; attributes a command knows: name, number, f32 base of a player, offset in ET (0 none), who has it: 1 player, 2 mobs, and the
; bounds of RangedAttribute as the exported attributes.json has them. Numbers up to 10 are _vit_attr's
.set AW_SPEED, 0
.set AW_ATTACK, 2
.set AW_HEALTH, 3
.set AW_ABSORB, 4
.set AW_DIG, 7
.set AW_ARMOR, 8
.set AW_TOUGH, 9
.set AW_KBRES, 10
.set AW_FOLLOW, 11
.set AW_REINF, 12
.macro ATT name, which, base, et, who, min, max
    .section __TEXT,__cstring,cstring_literals
La\@: .asciz "\name"
    .section __DATA,__const
    .quad La\@
    .long \which
    .float \base
    .long \et, \who
    .double \min, \max
.endm
.set AA_WHICH, 8
.set AA_BASE, 12
.set AA_ET, 16
.set AA_WHO, 20
.set AA_MIN, 24
.set AA_SIZE, 40
gc_atts:
    ATT "minecraft:max_health", 3, 20.0, ET_HEALTH, 3, 1, 1024
    ATT "minecraft:movement_speed", 0, 0.1, ET_SPEED, 3, 0, 1024
    ATT "minecraft:attack_damage", 2, 1.0, ET_ATTACK, 3, 0, 2048
    ATT "minecraft:attack_speed", 1, 4.0, 0, 1, 0, 1024
    ATT "minecraft:max_absorption", 4, 0.0, 0, 1, 0, 2048
    ATT "minecraft:safe_fall_distance", 5, 3.0, 0, 1, -1024, 1024
    ATT "minecraft:luck", 6, 0.0, 0, 1, -1024, 1024
    ATT "minecraft:block_break_speed", 7, 1.0, 0, 1, 0, 1024
    ATT "minecraft:armor", 8, 0.0, ET_ARMOR, 3, 0, 30
    ATT "minecraft:armor_toughness", 9, 0.0, 0, 3, 0, 20
    ATT "minecraft:knockback_resistance", 10, 0.0, ET_KBRES, 3, -2, 1
    ATT "minecraft:follow_range", 11, 0.0, ET_FOLLOW, 2, 0, 2048
    ATT "minecraft:spawn_reinforcements", 12, 0.0, 0, 2, 0, 1
    .quad 0

; hostile.s's own copies: docs/PARITY-hostile.md
.set HX_FOLLOW, EN_EXTRA+0                   ; f64
.set HX_KBRES, EN_EXTRA+8                    ; f64
.set HX_REINF, EN_EXTRA+16                   ; f64
.set HX_ATTACK, EN_EXTRA+24                  ; f32
.text

; Larfind(w0 id, w1 number) -> x0 record or 0. Uses x9-x12 only
Larfind:
    ADR x9, gc_ars
    LDW 10, gc_nar
    mov x11, #AR_SIZE
1:  cbz w10, 3f
    ldp w12, w17, [x9]
    sub w10, w10, #1
    cmp w12, w0
    ccmp w17, w1, #0, eq
    b.eq 2f
    add x9, x9, x11
    b 1b
2:  mov x0, x9
    ret
3:  mov x0, #0
    ret

; Larcalc(x0 record, d0 what else is added to the base) -> d0. AttributeInstance.calculateValue: the base and all add_value;
; then each add_multiplied_base takes its share of that sum, each add_multiplied_total multiplies; then the bounds. Uses d0-d5,
; x9-x12
Larcalc:
    ldr d1, [x0, #AR_DEF]
    ldr w9, [x0, #AR_HAS]
    cbz w9, 1f
    ldr d1, [x0, #AR_BASE]
1:  fadd d0, d1, d0
    movi d2, #0
    fmov d3, #1.0
    fmov d5, #1.0
    add x10, x0, #AR_MODS
    ldr w11, [x0, #AR_N]
2:  cbz w11, 5f
    ldr d4, [x10, #MOD_AMT]
    ldr w12, [x10, #MOD_OP]
    add x10, x10, #MOD_SIZE
    sub w11, w11, #1
    cmp w12, #1
    b.eq 3f
    b.hi 4f
    fadd d0, d0, d4
    b 2b
3:  fadd d2, d2, d4
    b 2b
4:  fadd d4, d4, d5
    fmul d3, d3, d4
    b 2b
5:  fmul d2, d0, d2
    fadd d0, d0, d2
    fmul d0, d0, d3
    ldr x9, [x0, #AR_ROW]
    ldp d1, d2, [x9, #AA_MIN]
    fmaxnm d0, d0, d1
    fminnm d0, d0, d2
    ret

; _gc_attr(w0 _vit_attr's number, d0 the base and what equipment and effects add to it) -> d0 the same with what /attribute did to the
; player. The speed is a factor of the usual one. Without a command d0 stays as it is. vitals.s asks
FN _gc_attr
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #16]
    mov w1, w0
    mov w0, #0
    bl Larfind
    ldr d0, [sp, #16]
    cbz x0, 2f
    ldr d1, [x0, #AR_DEF]
    ldr w9, [x0, #AR_WHICH]
    cbz w9, 1f
    fsub d0, d0, d1
    bl Larcalc
    b 2f
1:  fmul d0, d0, d1
    fsub d0, d0, d1
    bl Larcalc
    ldr d1, [x0, #AR_DEF]
    fdiv d0, d0, d1
2:  ldp x29, x30, [sp], #32
    ret

; _gc_attr_mob(EN*, w1 number, d0 the value its module came to) -> d0 with what /attribute did to it. Keeps x0-x15 and v1-v7: it
; stands in the middle of code that has values there
FN _gc_attr_mob
    stp x29, x30, [sp, #-208]!
    mov x29, sp
    LDW 16, gc_nar
    cbz w16, 9f
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    stp x8, x9, [sp, #80]
    stp x10, x11, [sp, #96]
    stp x12, x13, [sp, #112]
    stp x14, x15, [sp, #128]
    stp d0, d1, [sp, #144]
    stp d2, d3, [sp, #160]
    stp d4, d5, [sp, #176]
    ldr w0, [x0, #EN_ID]
    bl Larfind
    cbz x0, 1f
    ldr d0, [sp, #144]
    str d0, [x0, #AR_LIVE]
    bl Larmob
    str d0, [sp, #144]
1:  ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x5, [sp, #48]
    ldp x6, x7, [sp, #64]
    ldp x8, x9, [sp, #80]
    ldp x10, x11, [sp, #96]
    ldp x12, x13, [sp, #112]
    ldp x14, x15, [sp, #128]
    ldp d0, d1, [sp, #144]
    ldp d2, d3, [sp, #160]
    ldp d4, d5, [sp, #176]
9:  ldp x29, x30, [sp], #208
    ret
; Larmob(x0 record) -> d0 a mob's value: what its module added to the base (babies, leaders, anger) stays; a speed keeps its
; share, as those are multipliers there
Larmob:
    ldp d6, d0, [x0, #AR_DEF]
    ldr w9, [x0, #AR_WHICH]
    cbz w9, 1f
    fsub d0, d0, d6
    b Larcalc
1:  str x30, [sp, #-32]!
    stp d6, d0, [sp, #16]
    movi d0, #0
    bl Larcalc
    ldp d6, d1, [sp, #16]
    ldr x30, [sp], #32
    fcmp d6, #0.0
    b.eq 2f
    fdiv d1, d1, d6
    fmul d0, d0, d1
2:  ret

; Larget(w0 id, x1 AA*, d0 base, d1 live) -> x0 the record, a new one when there is none. When there is no room for it the command fails,
; or with gc_arquiet x0 is 0
.zerofill __DATA,__bss,gc_arquiet,4,2
Larget:
    ENTER 16
    stp d0, d1, [sp]
    mov w19, w0
    mov x20, x1
    ldr w1, [x20, #AA_WHICH]
    bl Larfind
    cbnz x0, 9f
    LDW 21, gc_nar
    cmp w21, #MAXAR
    b.lo 3f
    mov w22, #0                              ; full: those of entities that are gone make room
    ADR x23, gc_ars
1:  cmp w22, w21
    b.hs 2f
    mov x9, #AR_SIZE
    madd x24, x22, x9, x23
    ldr w0, [x24, #AR_ID]
    cbz w0, 11f
    bl _ent_by_id
    cbnz x0, 11f
    sub w21, w21, #1                         ; the last one takes its place
    mov x9, #AR_SIZE
    madd x1, x21, x9, x23
    mov x0, x24
    mov x2, #AR_SIZE
    bl _memmove
    b 1b
11: add w22, w22, #1
    b 1b
2:  STW 21, gc_nar
    cmp w21, #MAXAR
    b.lo 3f
    LDW 9, gc_arquiet
    cbz w9, 21f
    mov x0, #0
    LEAVE
21: ABORT "too many attributes have been changed"
3:  ADR x23, gc_ars
    mov x9, #AR_SIZE
    madd x23, x21, x9, x23
    mov x0, x23
    mov x1, #AR_SIZE
    bl _bzero
    ldr w9, [x20, #AA_WHICH]
    stp w19, w9, [x23]
    ldp d0, d1, [sp]
    stp d0, d1, [x23, #AR_DEF]
    str x20, [x23, #AR_ROW]
    add w21, w21, #1
    STW 21, gc_nar
    mov x0, x23
9:  LEAVE

; _gc_attr_count(w0 EN_ID, 0 the player) -> w0 how many of its attributes commands or its file changed. For the tests
FN _gc_attr_count
    LDW 9, gc_nar
    ADR x10, gc_ars
    mov w1, #0
1:  cbz w9, 2f
    ldr w11, [x10]
    cmp w11, w0
    cinc w1, w1, eq
    mov x12, #AR_SIZE
    add x10, x10, x12
    sub w9, w9, #1
    b 1b
2:  mov w0, w1
    ret
; Lardrop(w0 id): forgets all of someone's records. Larsclear: everybody's, and the list that was loaded
Lardrop:
    ENTER
    mov w19, w0
    ADR x20, gc_ars
    LDW 21, gc_nar
    mov w22, #0
1:  cmp w22, w21
    b.hs 3f
    mov x9, #AR_SIZE
    madd x0, x22, x9, x20
    ldr w9, [x0, #AR_ID]
    add w22, w22, #1
    cmp w9, w19
    b.ne 1b
    sub w21, w21, #1
    sub w22, w22, #1
    mov x9, #AR_SIZE
    madd x1, x21, x9, x20
    mov x2, #AR_SIZE
    bl _memmove
    b 1b
3:  STW 21, gc_nar
    LEAVE
Larsclear:
    ENTER
    STW zr, gc_nar
    STW zr, gc_dead
    LDX 0, gc_attmem
    bl _free
    STX zr, gc_attmem
    LEAVE

; Lmlive(x23 EN*, x27 AA*) -> x0 where a mob's value lives, 0 nowhere: w1 1 = f64; x2 a second copy or 0 (w3 1 = f64);
; d0 the base of its type
Lmlive:
    ENTER
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x23, #EN_TYPE]
    ETREC x20, x0, x9
    movi d8, #0
    ldr w9, [x27, #AA_ET]
    cbz w9, 1f
    ldr s0, [x20, w9, uxtw]
    fcvt d8, s0
1:  mov x0, x23
    bl _entsave_hostile
    mov w21, w0
    ldr w22, [x27, #AA_WHICH]
    ldr x9, [x23, #EN_AI]
    mov x0, #0
    mov w1, #0
    mov x2, #0
    mov w3, #0
    cmp w22, #AW_HEALTH
    b.ne 2f
    add x0, x23, #EN_MAXHP
    b 9f
2:  cmp w22, #AW_SPEED
    b.ne 3f
    bl Lownspeed
    mov w10, w0
    ldr x9, [x23, #EN_AI]
    mov x0, #0
    mov w1, #0
    mov x2, #0
    mov w3, #0
    cbz x9, 9f
    add x0, x9, #AI_SPEEDATTR
    mov w1, #1
    cmp w10, #1                              ; without a record that is its own base
    b.ne 9f
    ldr d8, [x0]
    b 9f
3:  cmp w22, #AW_FOLLOW
    b.ne 4f
    cbz x9, 9f
    add x0, x9, #AI_FOLLOW
    mov w1, #1
    cbz w21, 9f
    add x2, x23, #HX_FOLLOW
    mov w3, #1
    b 9f
4:  cmp w22, #AW_ATTACK
    b.ne 5f
    cbz w21, 9f
    add x0, x23, #HX_ATTACK
    b 9f
5:  cmp w22, #AW_REINF
    b.ne 6f
    cbz w21, 9f
    add x0, x23, #HX_REINF
    mov w1, #1
    b 9f
6:  mov w9, #E_ARMOR
    add x0, x23, x9
    cmp w22, #8
    b.eq 9f
    mov w9, #E_TOUGH
    add x0, x23, x9
    cmp w22, #9
    b.eq 9f
    mov w9, #E_KBRES
    add x0, x23, x9
    cbz w21, 9f
    add x2, x23, #HX_KBRES
    mov w3, #1
9:  fmov d0, d8
    LEAVE

; Lownspeed(x23 EN*) -> w0 whose module sets the base of the speed itself: 1 a horse, which saves it, 2 others, 0 not this one
.section __DATA,__const
.p2align 3
gc_ownsp: .quad 91f, 92f, 93f, 94f, 0
.section __TEXT,__cstring,cstring_literals
91: .asciz "minecraft:horse"
92: .asciz "minecraft:slime"
93: .asciz "minecraft:magma_cube"
94: .asciz "minecraft:ravager"
.text
Lownspeed:
    ENTER
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x23, #EN_TYPE]
    bl _reg_name
    cbz x0, 8f
    mov x19, x0
    ADR x20, gc_ownsp
    mov w21, #1
1:  ldr x1, [x20], #8
    cbz x1, 8f
    mov x0, x19
    bl _strcmp
    cbz w0, 9f
    mov w21, #2
    b 1b
8:  mov w21, #0
9:  mov w0, w21
    LEAVE

; K_ATTR: AttributeCommand: A attribute, B which of the seven, S a modifier's id, C its operation, V the value -> 1 and V what is
; shown; -1 the target has no such attribute, -2 it is not alive, -3 no such modifier or there is one already
.set AO_BSET, C_ATTR_BSET - C_ATTR_GET
.set AO_BGET, C_ATTR_BGET - C_ATTR_GET
.set AO_BRESET, C_ATTR_BRESET - C_ATTR_GET
.set AO_MADD, C_ATTR_MADD - C_ATTR_GET
.set AO_MDEL, C_ATTR_MREM - C_ATTR_GET
.set AO_MGET, C_ATTR_MGET - C_ATTR_GET
.set OA_LIVE, 16                             ; x0-x3 of Lmlive
.set OA_BASE, 48                             ; f64 base, f64 live
op_attr:
    OPENTER 80
    bl Lent
    ldr x25, [x19, #QA_B]
    CSTR x0, "minecraft:attribute"
    ldr w1, [x19, #QA_A]
    bl _reg_name
    cbz x0, 81f
    mov x26, x0
    ADR x27, gc_atts
1:  ldr x1, [x27]
    cbz x1, 81f
    mov x0, x26
    bl _strcmp
    cbz w0, 2f
    add x27, x27, #AA_SIZE
    b 1b
2:  ldr w9, [x27, #AA_WHO]
    cbz w24, 3f
    tbz w9, #0, 81f                          ; the player
    ldr s0, [x27, #AA_BASE]
    fcvt d0, s0
    str d0, [sp, #OA_BASE]
    bl Lattnow
    str d0, [sp, #OA_BASE+8]
    mov w20, #0
    b 5f
3:  cbz x23, 82f
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 82f
    tbz w9, #1, 81f
    ldr w20, [x23, #EN_ID]
    bl Lmlive
    stp x0, x1, [sp, #OA_LIVE]
    stp x2, x3, [sp, #OA_LIVE+16]
    str d0, [sp, #OA_BASE]
    ldr w9, [x27, #AA_ET]                    ; a type without an attack, say, has no such attribute
    cbz w9, 31f
    fcmp d0, #0.0
    b.ne 31f
    ldr w9, [x27, #AA_WHICH]
    cmp w9, #AW_ATTACK
    b.eq 81f
    cmp w9, #AW_FOLLOW
    b.eq 81f
31: cbz x0, 33f
    cbnz w1, 32f
    ldr s0, [x0]
    fcvt d0, s0
    b 4f
32: ldr d0, [x0]
    b 4f
33: ldr w9, [x27, #AA_WHICH]
    cmp w9, #AW_REINF
    b.eq 81f
    cmp w25, #AO_BSET                        ; it has no AI yet, or its module takes the value from the type
    b.eq 34f
    cmp w25, #AO_MADD
    b.ne 4f
34: cmp w9, #AW_ATTACK
    b.ne 4f
    ABORT "the attack damage of this mob cannot be changed yet"
4:  str d0, [sp, #OA_BASE+8]
5:  mov w0, w20
    ldr w1, [x27, #AA_WHICH]
    bl Larfind
    mov x26, x0                              ; its record, if there is one
    cbnz x0, 50f
    cbnz w24, 51f
    cbz w25, 51f
    bl Ladopt                                ; what it was loaded with, if that still holds
    mov x26, x0
    cbz x0, 51f
50: ldr d0, [x0, #AR_DEF]
    str d0, [sp, #OA_BASE]
    cbnz w24, 51f
    ldr w9, [x27, #AA_WHICH]
    cmp w9, #AW_ARMOR
    b.ne 51f
    bl Larmob                                ; a shulker's shell may have opened or shut since: what is there now, less what commands add
    fcvt s0, d0
    fcvt d0, s0
    ldr d1, [sp, #OA_BASE+8]
    fsub d1, d1, d0
    ldr d0, [x26, #AR_LIVE]
    fadd d0, d0, d1
    str d0, [x26, #AR_LIVE]
51: cbz w25, 60f
    cmp w25, #AO_BGET
    b.eq 61f
    cmp w25, #AO_BSET
    b.eq 62f
    cmp w25, #AO_BRESET
    b.eq 63f
    ldr x21, [x19, #QA_S]
    mov x0, x26
    mov x1, x21
    bl Larmod
    mov x28, x0
    cmp w25, #AO_MADD
    b.eq 64f
    cbz x28, 83f
    cmp w25, #AO_MDEL
    b.eq 65f
    ldr d0, [x28, #MOD_AMT]
    b 7f
60: ldr d0, [sp, #OA_BASE+8]                 ; the value
    b 7f
61: ldr d0, [sp, #OA_BASE]                   ; the base
    cbz x26, 7f
    ldr w9, [x26, #AR_HAS]
    cbz w9, 7f
    ldr d0, [x26, #AR_BASE]
    b 7f
62: bl 90f
    ldr d0, [x19, #QA_V]
    str d0, [x26, #AR_BASE]
    mov w9, #1
    str w9, [x26, #AR_HAS]
    b 66f
63: ldr d0, [sp, #OA_BASE]
    str d0, [x19, #QA_V]
    cbz x26, 9f
    str wzr, [x26, #AR_HAS]
    b 66f
64: cbnz x28, 83f
    bl 90f
    ldr w9, [x26, #AR_N]
    cmp w9, #AR_MAXMODS
    b.lo 641f
    ABORT "too many modifiers on this attribute"
641: mov x0, x21
    bl _strlen
    cmp x0, #MOD_IDCAP - 1
    b.ls 642f
    ABORT "the id of the modifier is too long"
642: ldr w9, [x26, #AR_N]
    add w10, w9, #1
    str w10, [x26, #AR_N]
    mov w10, #MOD_SIZE
    umaddl x28, w9, w10, x26
    add x28, x28, #AR_MODS
    ldr d0, [x19, #QA_V]
    str d0, [x28, #MOD_AMT]
    ldr w9, [x19, #QA_C]
    str w9, [x28, #MOD_OP]
    add x0, x28, #MOD_ID
    mov x1, x21
    mov x2, #MOD_IDCAP
    bl _strlcpy
    b 66f
65: ldr w9, [x26, #AR_N]
    sub w9, w9, #1
    str w9, [x26, #AR_N]
    mov w10, #MOD_SIZE
    umaddl x9, w9, w10, x26
    add x9, x9, #AR_MODS                     ; the last one: the others move up
    sub x2, x9, x28
    mov x0, x28
    add x1, x28, #MOD_SIZE
    bl _memmove
66: cbnz w24, 68f                            ; and to where it is used
    mov x0, x26
    bl Larmob
    ldp x0, x1, [sp, #OA_LIVE]
    ldp x2, x3, [sp, #OA_LIVE+16]
    cbz x0, 9f
    bl 91f
    cbz x2, 67f
    mov x0, x2
    mov w1, w3
    bl 91f
67: ldr w9, [x27, #AA_WHICH]
    cmp w9, #AW_FOLLOW
    b.ne 671f
    mov x0, x23
    bl _nav_visits
    b 9f
671: cmp w9, #AW_HEALTH                      ; a lower maximum takes the health down with it
    b.ne 9f
    ldr s0, [x23, #EN_MAXHP]
    ldr s1, [x23, #EN_HEALTH]
    fminnm s0, s0, s1
    str s0, [x23, #EN_HEALTH]
    b 9f
68: ldr w9, [x27, #AA_WHICH]
    ADR x21, _sv_vit
    add x22, x21, #VT_HEALTH
    cmp w9, #AW_HEALTH
    b.eq 69f
    add x22, x21, #VT_ABSORB
    cmp w9, #AW_ABSORB
    b.ne 9f
69: mov x0, x21
    mov w1, w9
    bl _vit_attr
    fcvt s0, d0
    ldr s1, [x22]
    fminnm s0, s0, s1
    str s0, [x22]
    b 9f
7:  str d0, [x19, #QA_V]
9:  RET1
81: mov x0, #-1
    LEAVE
82: mov x0, #-2
    LEAVE
83: mov x0, #-3
    LEAVE
90: str x30, [sp, #OA_BASE+16]               ; x26 = the record, new if need be
    mov w0, w20
    mov x1, x27
    ldp d0, d1, [sp, #OA_BASE]
    ldr w9, [x27, #AA_WHICH]
    cmp w9, #AW_FOLLOW
    b.ne 901f
    cbz w20, 901f
    bl Larbonus
    b 902f
901: bl Larget
902: mov x26, x0
    ldr x30, [sp, #OA_BASE+16]
    ret
91: cbnz w1, 92f                             ; d0 to x0 as f32 or f64
    fcvt s1, d0
    str s1, [x0]
    ret
92: str d0, [x0]
    ret
; Larbonus(as Larget; x23 EN*, with no record yet or one) -> x0. The follow range of a mob: an animal's bonus from its spawn, which its module keeps as a
; share of the base at EN_EXTRA+32 (P_FOLLOW, LX_FOLLOW, W_FOLLOW), becomes the modifier it is in the game, so that /attribute's own
; come in front of it. Who has nothing there that gives the live value keeps the difference as it is (hostile.s's: docs/PARITY-spawn.md)
Larbonus:
    ENTER 16
    stp d0, d1, [sp]
    mov w20, w0
    mov x21, x1
    mov w1, #AW_FOLLOW
    bl Larfind
    cbnz x0, 9f
    mov w0, w20
    mov x1, x21
    ldp d0, d1, [sp]
    bl Larget
    mov x19, x0
    mov x0, x23
    bl _entsave_hostile
    cbnz w0, 8f
    ldp d0, d1, [sp]
    fcmp d0, d1
    b.eq 8f
    ldr d2, [x23, #EN_EXTRA+32]
    fmov d3, #1.0
    fadd d3, d3, d2
    fmul d3, d0, d3
    fcmp d3, d1
    b.ne 8f
    str d0, [x19, #AR_LIVE]
    ADR x9, gc_mod
    str d2, [x9, #MOD_AMT]
    mov w10, #1                              ; add_multiplied_base
    str w10, [x9, #MOD_OP]
    add x0, x9, #MOD_ID
    ADR x1, gc_bonus
    mov x2, #MOD_IDCAP
    bl _strlcpy
    mov x0, x19
    bl Lmodput
8:  mov x0, x19
9:  LEAVE
.section __TEXT,__cstring,cstring_literals
gc_bonus: .asciz "minecraft:random_spawn_bonus"
.text
; Lattnow(x27 AA*) -> d0 the player's value now
Lattnow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w1, [x27, #AA_WHICH]
    cmp w1, #AW_DIG                          ; haste is no modifier of this one, but _vit_attr has it in it
    b.ne 1f
    mov w0, w1
    fmov d0, #1.0
    bl _gc_attr
    b 2f
1:  ADR x0, _sv_vit
    bl _vit_attr
    ldr w9, [x27, #AA_WHICH]
    cbnz w9, 2f
    ldr s1, [x27, #AA_BASE]                  ; the speed comes as a factor
    fcvt d1, s1
    fmul d0, d0, d1
2:  ldp x29, x30, [sp], #16
    ret
; Larmod(x0 record or 0, x1 id) -> x0 the modifier with that id or 0
Larmod:
    ENTER
    mov x21, #0
    cbz x0, 3f
    mov x20, x1
    add x21, x0, #AR_MODS
    ldr w22, [x0, #AR_N]
1:  cbz w22, 2f
    add x0, x21, #MOD_ID
    mov x1, x20
    bl _strcmp
    cbz w0, 3f
    add x21, x21, #MOD_SIZE
    sub w22, w22, #1
    b 1b
2:  mov x21, #0
3:  mov x0, x21
    LEAVE

; ---- the player's attributes and tags in its file

; Lattsread(const NV *player): "attributes" (AttributeMap.apply). What differs from the player's own values gets a record. The base
; of the speed is the walking speed of the abilities, not the saved one (Player.readAdditionalSaveData); it is always the usual one here
.set RA_LIST, 0
.set RA_NI, RA_LIST + NV_SIZE
.set RA_E, RA_NI + NI_SIZE
.set RA_V, RA_E + NV_SIZE
.set RA_ML, RA_V + NV_SIZE
.set RA_MI, RA_ML + NV_SIZE
.set RA_M, RA_MI + NI_SIZE
.set RA_NAME, RA_M + NV_SIZE
Lattsread:
    ENTER RA_NAME + 96
    mov x19, x0
    bl Larsown
    mov x0, sp
    mov x1, x19
    CSTR x2, "attributes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr x20, [sp, #NV_PTR]                   ; kept, for what is not ours in it
    ldr x21, [sp, #NV_END]
    sub x0, x21, x20
    add x0, x0, #1
    bl _malloc
    cbz x0, 9f
    STX 0, gc_attmem
    mov x22, x0
    mov x1, x20
    sub x2, x21, x20
    bl _memcpy
    ldp q0, q1, [sp]
    ldr q2, [sp, #32]
    ADR x9, gc_attnv
    stp q0, q1, [x9]
    str q2, [x9, #32]
    sub x10, x21, x20
    add x10, x22, x10
    stp x22, x10, [x9, #NV_PTR]
    add x0, sp, #RA_NI
    mov x1, x9
    bl _nbtr_iter
1:  add x0, sp, #RA_NI
    add x1, sp, #RA_E
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #RA_E
    bl Lattrow
    cbz x0, 1b
    mov x23, x0
    ldr s0, [x23, #AA_BASE]
    fcvt d8, s0
    fmov d9, d8
    ldr w9, [x23, #AA_WHICH]
    cbz w9, 2f
    add x0, sp, #RA_V
    add x1, sp, #RA_E
    CSTR x2, "base"
    bl _nbtr_get
    movi d9, #0
    cbz w0, 2f
    add x0, sp, #RA_V
    bl _nbtr_num
    ldp d1, d2, [x23, #AA_MIN]               ; loaded_base: inside the bounds
    fmaxnm d0, d0, d1
    fminnm d9, d0, d2
2:  mov x24, #0                              ; its record
    fcmp d8, d9
    b.eq 3f
    bl 8f
    str d9, [x24, #AR_BASE]
    mov w9, #1
    str w9, [x24, #AR_HAS]
3:  add x0, sp, #RA_ML
    add x1, sp, #RA_E
    CSTR x2, "modifiers"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 1b
    add x0, sp, #RA_MI
    add x1, sp, #RA_ML
    bl _nbtr_iter
4:  add x0, sp, #RA_MI
    add x1, sp, #RA_M
    bl _nbtr_next
    cbz w0, 1b
    cmp w0, #TAG_COMPOUND
    b.ne 4b
    add x0, sp, #RA_M                        ; one that is not whole, or of no known operation, is dropped
    ADR x1, gc_mod
    bl Lmodread
    cbz w0, 4b
    bl 8f
    mov x0, x24
    bl Lmodput
    b 4b
8:  cbnz x24, 81f                            ; x24 = the record of this attribute
    str x30, [sp, #RA_NAME]
    mov w0, #0
    mov x1, x23
    fmov d0, d8
    fmov d1, d8
    bl Larget
    mov x24, x0
    ldr x30, [sp, #RA_NAME]
81: ret
9:  LEAVE
.zerofill __DATA,__bss,gc_mod,MOD_SIZE,3
; Lmodread(const NV *modifier, x1 MOD*) -> w0 1, 0 when a part is missing or wrong
Lmodread:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    mov x1, x19
    CSTR x2, "operation"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov w21, #0
    ADR x22, gc_ops
1:  ldr x1, [x22, w21, uxtw #3]
    cbz x1, 8f
    mov x0, sp
    bl _nbtr_is
    cbnz w0, 2f
    add w21, w21, #1
    b 1b
2:  str w21, [x20, #MOD_OP]
    mov x0, sp
    mov x1, x19
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x0, sp
    add x1, x20, #MOD_ID
    mov x2, #MOD_IDCAP
    bl _nbtr_str
    tbnz x0, #63, 8f
    mov x0, sp
    mov x1, x19
    CSTR x2, "amount"
    bl _nbtr_get
    cbz w0, 8f
    mov x0, sp
    bl _nbtr_num
    str d0, [x20, #MOD_AMT]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; Lmodput(x0 record): gc_mod is one more of its modifiers, when there is room
Lmodput:
    ldr w9, [x0, #AR_N]
    cmp w9, #AR_MAXMODS
    b.hs 1f
    add w10, w9, #1
    str w10, [x0, #AR_N]
    mov w10, #MOD_SIZE
    umaddl x9, w9, w10, x0
    add x0, x9, #AR_MODS
    ADR x1, gc_mod
    mov x2, #MOD_SIZE
    b _memcpy
1:  ret
.section __DATA,__const
.p2align 3
gc_ops:
    .quad 91f, 92f, 93f, 0
.section __TEXT,__cstring,cstring_literals
91: .asciz "add_value"
92: .asciz "add_multiplied_base"
93: .asciz "add_multiplied_total"
.text

; ---- a mob's attributes in its file. entsave.s asks: a record of a command stands in the list instead of what the species or the live
; value would say, and comes back from there (AttributeMap.apply). The values entsave.s restores by itself (docs/PARITY-spawn.md) get
; a record only when /attribute wants to change them, as each mob of the game carries modifiers of its own there

; Larread(x0 const NV *entry, x1 AA*, x2 AR *out, x23 EN*) -> w0 1 = it says more than the type does, 0 = nothing new. The record is
; made in out. LIVE is what its module comes to without the entry's modifiers
.set RM_V, 0
.set RM_LIST, NV_SIZE
.set RM_NI, NV_SIZE*2
.set RM_M, RM_NI + NI_SIZE
.set RM_SIZE, RM_M + NV_SIZE
Larread:
    ENTER RM_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x21
    mov x1, #AR_SIZE
    bl _bzero
    ldr w9, [x23, #EN_ID]
    ldr w22, [x20, #AA_WHICH]
    stp w9, w22, [x21, #AR_ID]
    str x20, [x21, #AR_ROW]
    mov x27, x20
    bl Lmlive
    fmov d8, d0                              ; the base of its type
    fmov d9, d0                              ; what stands there now, for armor
    mov w24, w1
    cbz x0, 1f
    ldr s1, [x0]
    fcvt d9, s1
    cbz w24, 1f
    ldr d9, [x0]
1:  mov w25, #0                              ; 1 its base does not count
    cbnz w22, 2f
    bl Lownspeed
    mov w25, w0
2:  mov x0, x23
    bl _entsave_hostile
    mov w26, w0
    add x0, sp, #RM_V
    mov x1, x19
    CSTR x2, "base"
    bl _nbtr_get
    fmov d0, d8
    cbz w0, 3f
    add x0, sp, #RM_V
    bl _nbtr_num
3:  ldp d1, d2, [x20, #AA_MIN]
    fmaxnm d0, d0, d1
    fminnm d10, d0, d2
    cmp w25, #1                              ; a horse has read it already
    fcsel d8, d10, d8, eq
    stp d8, d8, [x21, #AR_DEF]
    fcvt s0, d10                             ; a base that is the type's, or that its module has set as well, is no news
    fcvt s1, d8
    fcmp s0, s1
    b.eq 4f
    cbnz w25, 4f
    sub w9, w22, #AW_ARMOR
    cmp w9, #AW_TOUGH - AW_ARMOR
    b.hi 31f
    fcvt s1, d9
    fcmp s0, s1
    b.eq 4f
31: str d10, [x21, #AR_BASE]
    mov w9, #1
    str w9, [x21, #AR_HAS]
4:  sub w9, w22, #AW_ARMOR
    cmp w9, #AW_TOUGH - AW_ARMOR
    b.hi 41f
    str d9, [x21, #AR_LIVE]
41: mov w28, #0                              ; modifiers that are no news
    add x0, sp, #RM_LIST
    mov x1, x19
    CSTR x2, "modifiers"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 7f
    add x0, sp, #RM_NI
    add x1, sp, #RM_LIST
    bl _nbtr_iter
5:  add x0, sp, #RM_NI
    add x1, sp, #RM_M
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 5b
    add x0, sp, #RM_M
    ADR x1, gc_mod
    bl Lmodread
    cbz w0, 5b
    cmp w22, #AW_ARMOR                       ; a shut shulker: hostile.s has these 20 in the live value, from its Peek
    b.ne 51f
    ADR x0, gc_mod + MOD_ID
    CSTR x1, "minecraft:covered"
    bl _strcmp
    cbz w0, 5b
    b 6f
51: cbnz w26, 6f                             ; entsave.s keeps this one of an animal by itself: alone it is no news
    cmp w22, #AW_FOLLOW
    b.ne 6f
    ADR x0, gc_mod + MOD_ID
    ADR x1, gc_bonus
    bl _strcmp
    cbnz w0, 6f
    mov w28, #1
6:  mov x0, x21
    bl Lmodput
    b 5b
7:  ldp w9, w10, [x21, #AR_HAS]
    sub w10, w10, w28
    orr w9, w9, w10
    cmp w9, #0
    cset w0, ne
    LEAVE

; Lartake(x0 const AR*) -> x0 the same in the table, 0 no room
Lartake:
    ENTER
    mov x19, x0
    ldr w0, [x19, #AR_ID]
    ldr x1, [x19, #AR_ROW]
    ldp d0, d1, [x19, #AR_DEF]
    bl Larget
    cbz x0, 9f
    mov x20, x0
    mov x1, x19
    mov x2, #AR_SIZE
    bl _memcpy
    mov x0, x20
9:  LEAVE

; Ladopt(x23 EN*, x27 AA*) -> x0 a record of what its file said of this attribute, 0 when that says nothing or no longer holds
Ladopt:
    ENTER AR_SIZE + NV_SIZE*2 + NI_SIZE
.set AD_LIST, AR_SIZE
.set AD_E, AD_LIST + NV_SIZE
.set AD_NI, AD_E + NV_SIZE
    mov x0, x23
    CSTR x1, "attributes"
    add x2, sp, #AD_LIST
    bl _entsave_nbt
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #AD_NI
    add x1, sp, #AD_LIST
    bl _nbtr_iter
1:  add x0, sp, #AD_NI
    add x1, sp, #AD_E
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #AD_E
    mov w1, #2
    bl Lattrowof
    cmp x0, x27
    b.ne 1b
    add x0, sp, #AD_E
    mov x1, x27
    mov x2, sp
    bl Larread
    cbz w0, 8f
    mov x0, sp
    bl Larmob
    fmov d8, d0
    bl Lmlive
    cbz x0, 8f
    ldr s1, [x0]
    cbz w1, 2f
    ldr d1, [x0]
    fcvt s1, d1
2:  fcvt s0, d8
    fcmp s0, s1
    b.ne 8f
    mov x0, sp
    bl Lartake
    LEAVE
8:  mov x0, #0
    LEAVE

; _gc_attr_load(EN*, const NV *compound): its records are what the compound says. After the species has read it
FN _gc_attr_load
    ENTER AR_SIZE + NV_SIZE*2 + NI_SIZE
    mov x23, x0
    mov x19, x1
    LDW 9, gc_nar
    cbz w9, 1f
    ldr w0, [x23, #EN_ID]
    bl Lardrop
1:  ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f
    add x0, sp, #AD_LIST
    mov x1, x19
    CSTR x2, "attributes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    mov x0, x23
    bl _entsave_hostile
    mov w24, w0
    add x0, sp, #AD_NI
    add x1, sp, #AD_LIST
    bl _nbtr_iter
2:  add x0, sp, #AD_NI
    add x1, sp, #AD_E
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    add x0, sp, #AD_E
    mov w1, #2
    bl Lattrowof
    cbz x0, 2b
    mov x27, x0
    ldr w22, [x27, #AA_WHICH]
    cmp w22, #AW_HEALTH
    b.eq 3f
    cbz w22, 3f
    cmp w22, #AW_ARMOR
    b.eq 3f
    cmp w22, #AW_TOUGH
    b.eq 3f
    cbnz w24, 2b                             ; entsave.s has these of a hostile one
    cmp w22, #AW_FOLLOW
    b.eq 3f
    cmp w22, #AW_KBRES
    b.ne 2b
3:  add x0, sp, #AD_E
    mov x1, x27
    mov x2, sp
    bl Larread
    cbz w0, 2b
    cmp w22, #AW_HEALTH
    b.ne 4f
    mov x0, sp                               ; the highest health: only the value, as a horse reads the base alone
    bl Larmob
    fcvt s0, d0
    str s0, [x23, #EN_MAXHP]
    b 2b
4:  mov w9, #1
    STW 9, gc_arquiet
    mov x0, sp
    bl Lartake
    STW zr, gc_arquiet
    cbz x0, 2b
    bl Larmob
    fmov d8, d0
    bl Lmlive
    cbz x0, 2b                               ; its module asks for it when it has an AI
    fmov d0, d8
    bl Lstoref
    b 2b
9:  LEAVE
; Lstoref(d0 to x0 as f64 when w1, else f32). Leaf
Lstoref:
    cbnz w1, 1f
    fcvt s0, d0
    str s0, [x0]
    ret
1:  str d0, [x0]
    ret

; _gc_attr_merge(const EN*, x1 NV *own, x2 buffer) -> x0 buffer. own is the list the species wrote, in that buffer (0 for both when there
; is none). With records: a new buffer with them in front of what the species says of other attributes, own the list in it, the old
; buffer is freed. The caller frees the last one
.set AG_W, 0
.set AG_NI, NW_SIZE
.set AG_E, AG_NI + NI_SIZE
.set AG_V, AG_E + NV_SIZE
FN _gc_attr_merge
    LDW 9, gc_nar
    cbnz w9, 1f
    mov x0, x2
    ret
1:  ENTER AG_V + NV_SIZE
    mov x19, x1
    mov x20, x2
    ldr w21, [x0, #EN_ID]
    mov w22, #0                              ; elements
    mov w23, #0                              ; 1 = write them
    mov w28, #0                              ; records among them
2:  ADR x24, gc_ars
    LDW 25, gc_nar
3:  cbz w25, 4f
    sub w25, w25, #1
    ldr w9, [x24, #AR_ID]
    cmp w9, w21
    b.ne 31f
    add w28, w28, #1
    cbz w23, 31f
    mov x0, x24
    add x1, sp, #AG_W
    bl Lattput
31: mov x9, #AR_SIZE
    add x24, x24, x9
    b 3b
4:  cbz w28, 8f                              ; none of this one
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 6f
    add x0, sp, #AG_NI
    mov x1, x19
    bl _nbtr_iter
5:  add x0, sp, #AG_NI
    add x1, sp, #AG_E
    bl _nbtr_next
    cbz w0, 6f
    cmp w0, #TAG_COMPOUND
    b.ne 5b
    add x0, sp, #AG_E
    mov w1, #2
    bl Lattrowof
    cbz x0, 51f
    ldr w1, [x0, #AA_WHICH]
    mov w0, w21
    bl Larfind
    cbnz x0, 5b
51: add w22, w22, #1
    cbz w23, 5b
    add x0, sp, #AG_W
    ldp x1, x2, [sp, #AG_E + NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
    b 5b
6:  cbnz w23, 7f
    mov w23, #1
    add w22, w22, w28
    add x0, sp, #AG_W
    bl _nbtw_init
    add x0, sp, #AG_W
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #AG_W
    CSTR x1, "attributes"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    b 2b
7:  add x0, sp, #AG_W
    bl _nbtw_end
    add x0, sp, #AG_V
    ldp x1, x2, [sp, #AG_W]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #AG_V
    CSTR x2, "attributes"
    bl _nbtr_get
    mov x0, x20
    bl _free
    ldr x0, [sp, #AG_W]
    LEAVE
8:  mov x0, x20
    LEAVE

; Lattrow(const NV *entry) -> x0 the AA* of its id if the player has that attribute, else 0. Lattrowof(the same, w1 AA_WHO)
Lattrow:
    mov w1, #1
Lattrowof:
    ENTER NV_SIZE
    mov w22, w1
    mov x1, x0
    mov x0, sp
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 8f
    ADR x19, gc_atts
1:  ldr x20, [x19]
    cbz x20, 8f
    ldr w9, [x19, #AA_WHO]
    tst w9, w22
    b.eq 2f
    mov x0, sp
    mov x1, x20
    bl _nbtr_is
    cbnz w0, 3f
    mov x0, sp
    add x1, x20, #10                         ; without "minecraft:"
    bl _nbtr_is
    cbnz w0, 3f
2:  add x19, x19, #AA_SIZE
    b 1b
3:  mov x0, x19
    LEAVE
8:  mov x0, #0
    LEAVE

; Lattswrite(NW *open compound): the list again, AttributeMap.pack, when a command changed something: first what was loaded and is
; not ours, then one entry for each record
Lattswrite:
    ENTER NI_SIZE + NV_SIZE
    mov x19, x0
    mov w20, #0                              ; how many
    mov w21, #0                              ; 1 = write them
    mov w22, #0                              ; records of the player
1:  ADR x23, gc_ars
    LDW 24, gc_nar
2:  cbz w24, 4f
    ldr w9, [x23, #AR_ID]
    cbnz w9, 3f
    cbnz w21, 21f
    add w22, w22, #1
    b 3f
21: mov x0, x23
    mov x1, x19
    bl Lattput
3:  mov x9, #AR_SIZE
    add x23, x23, x9
    sub w24, w24, #1
    b 2b
4:  cbnz w21, 9f
    cbz w22, 9f                              ; nothing: the loaded list stays by itself
41: LDX 9, gc_attmem
    cbz x9, 7f
    mov x0, sp
    ADR x1, gc_attnv
    bl _nbtr_iter
5:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 5b
    add x0, sp, #NI_SIZE
    bl Lattrow
    cbz x0, 6f
    ldr w1, [x0, #AA_WHICH]
    mov w0, #0
    bl Larfind
    cbnz x0, 5b
6:  cbnz w21, 61f
    add w20, w20, #1
    b 5b
61: mov x0, x19
    ldp x1, x2, [sp, #NI_SIZE + NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
    b 5b
7:  cbnz w21, 1b                             ; the loaded ones are written: now ours
    mov w21, #1
    mov x0, x19
    CSTR x1, "attributes"
    mov w2, #TAG_COMPOUND
    add w3, w20, w22
    bl _nbtw_list
    b 41b
9:  LEAVE
; Lattput(const AR*, NW*): {id, base, modifiers} as an element of a list. What the module of a mob had added to a value it keeps itself
; (a bonus from its spawn, its size) is part of the base then, as entsave.s has it
Lattput:
    ENTER
    mov x20, x0
    mov x19, x1
    ldr x9, [x20, #AR_ROW]
    ldr x2, [x9]
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    ldr d0, [x20, #AR_DEF]
    ldr w9, [x20, #AR_HAS]
    cbz w9, 1f
    ldr d0, [x20, #AR_BASE]
1:  ldp w9, w10, [x20, #AR_ID]
    cbz w9, 11f
    cbz w10, 11f                             ; its speed: a share, which its module brings again
    cmp w10, #AW_ARMOR
    b.eq 11f
    cmp w10, #AW_TOUGH
    b.eq 11f
    ldp d1, d2, [x20, #AR_DEF]
    fsub d1, d2, d1
    fadd d0, d0, d1
11: mov x0, x19
    CSTR x1, "base"
    bl _nbtw_double
    ldr w21, [x20, #AR_N]
    cbz w21, 3f
    mov x0, x19
    CSTR x1, "modifiers"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
    add x22, x20, #AR_MODS
2:  mov x0, x19
    CSTR x1, "id"
    add x2, x22, #MOD_ID
    bl _nbtw_string
    ldr d0, [x22, #MOD_AMT]
    mov x0, x19
    CSTR x1, "amount"
    bl _nbtw_double
    ldr w9, [x22, #MOD_OP]
    ADR x10, gc_ops
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x19
    CSTR x1, "operation"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    add x22, x22, #MOD_SIZE
    subs w21, w21, #1
    b.ne 2b
3:  mov x0, x19
    bl _nbtw_end
    LEAVE

; _save_hooks 5 and 6: after whoever had them, the player's tags and attributes
gc_plwrite:
    ENTER
    mov x19, x0
    LDX 9, gc_nbtw
    cbz x9, 1f
    blr x9
1:  mov x0, #0
    mov x1, x19
    bl _gc_tags_write
    mov x0, x19
    bl Lattswrite
    LEAVE
gc_plread:
    ENTER
    mov x19, x0
    LDX 9, gc_nbtr
    cbz x9, 1f
    blr x9
1:  mov w20, w0                              ; what it says is kept
    mov w0, #0                               ; the entities keep theirs: a guest may be coming in
    bl Ltagsof
    mov x0, #0
    mov x1, x19
    bl _gc_tags_read
    mov x0, x19
    bl Lattsread
    mov w0, w20
    LEAVE

; K_TAG: A 0 add 1 remove S; 2: the C-th tag of the entity
op_tag:
    OPENTER
    bl Lent
    mov w25, #0
    cbnz w24, 1f
    cbz x23, 9f
    ldr w25, [x23, #EN_ID]
1:  ldr w9, [x19, #QA_A]
    ldr x1, [x19, #QA_S]
    mov w0, w25
    cmp w9, #1
    b.eq 3f
    b.hi 4f
    bl Ltagadd
    LEAVE
3:  bl Ltagfind
    cbz x0, 9f
    bl Ltagdrop
    RET1
4:  ldr w10, [x19, #QA_C]
    LDX 9, gc_tags
    LDW 11, gc_ntags
5:  cbz w11, 9f
    ldr w12, [x9], #16
    sub w11, w11, #1
    cmp w12, w25
    b.ne 5b
    subs w10, w10, #1
    b.pl 5b
    ldur x0, [x9, #-8]
    LEAVE
9:  RET0
; Ltagfind(w0 EN_ID or 0, cstr) -> x0 its entry or 0. Ltagadd(the same) -> w0 1 added, 0 when it was there or it has MAXTAGS
; Ltagdrop(x0 entry): it goes, the last one takes its place
Ltagdrop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x0, #8]
    bl _free
    ldr x13, [sp, #16]
    LDW 9, gc_ntags
    sub w9, w9, #1
    STW 9, gc_ntags
    LDX 10, gc_tags
    add x10, x10, w9, uxtw #4
    ldp x11, x12, [x10]
    stp x11, x12, [x13]
    ldp x29, x30, [sp], #32
    ret
Ltagfind:
    ENTER
    mov w19, w0
    mov x20, x1
    LDX 21, gc_tags
    LDW 22, gc_ntags
1:  cbz w22, 8f
    ldr w9, [x21]
    cmp w9, w19
    b.ne 2f
    ldr x0, [x21, #8]
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
2:  add x21, x21, #16
    sub w22, w22, #1
    b 1b
8:  mov x21, #0
9:  mov x0, x21
    LEAVE
Ltagadd:
    ENTER
    mov w19, w0
    mov x20, x1
    bl Ltagfind
    cbnz x0, 9f
    LDX 22, gc_tags
    LDW 21, gc_ntags
    mov x9, x22                              ; an entity has at most MAXTAGS (persist.rs)
    mov w10, w21
    mov w11, #MAXTAGS
4:  cbz w10, 5f
    ldr w12, [x9], #16
    sub w10, w10, #1
    cmp w12, w19
    cset w12, eq
    subs w11, w11, w12
    b.ne 4b
    b 9f
5:  LDW 25, gc_captags
    cmp w21, w25
    b.lo 3f
    mov w23, #0                              ; full: those of entities that are gone make room
1:  cmp w23, w21
    b.hs 2f
    add x24, x22, w23, uxtw #4
    ldr w0, [x24]
    cbz w0, 11f
    cmp w0, w19                              ; it may be on its way into the level
    b.eq 11f
    bl _ent_by_id
    cbnz x0, 11f
    ldr x0, [x24, #8]
    bl _free
    sub w21, w21, #1                         ; the last one takes its place
    add x9, x22, w21, uxtw #4
    ldp x10, x11, [x9]
    stp x10, x11, [x24]
    b 1b
11: add w23, w23, #1
    b 1b
2:  STW 21, gc_ntags
    cmp w21, w25, lsr #1                     ; still more than half: twice the room, so this search stays rare
    b.lo 3f
    lsl w25, w25, #1
    mov w9, #64
    cmp w25, w9
    csel w25, w25, w9, hs
    mov x0, x22
    lsl x1, x25, #4
    bl _realloc
    cbz x0, 9f
    STX 0, gc_tags
    mov x22, x0
    STW 25, gc_captags
3:  mov x0, x20
    bl _strdup
    add x9, x22, w21, uxtw #4
    str w19, [x9]
    str x0, [x9, #8]
    add w21, w21, #1
    STW 21, gc_ntags
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

Ltagsclear:
    ENTER
    LDX 19, gc_tags
    LDW 20, gc_ntags
1:  cbz w20, 2f
    ldr x0, [x19, #8]
    bl _free
    add x19, x19, #16
    sub w20, w20, #1
    b 1b
2:  STW zr, gc_ntags
    LEAVE

; Lwhoh(x0 WH_WHO: EN*, 1 the host, 0 nobody) -> x0 handle. What lasts (owners, riders, targets) has the host as PLAYER_ID, a guest by the id
Lwhoh:
    cbz x0, 1f
    cmp x0, #1
    b.eq 2f
    ldr w9, [x0, #EN_FLAGS]
    ldr w0, [x0, #EN_ID]
    tst w9, #EF2_REMOTE                      ; a guest's body: that player
    b.ne 3f
    orr x0, x0, #H_ENT
1:  ret
2:  mov x0, #0
3:  MOV64 x9, H_PLAYER
    orr x0, x0, x9
    ret
; K_RELATION: owner, target, attacker and who rides whom (execute.rs, execute_on); nobody holds a leash here
op_relation:
    OPENTER 16*8
    bl Lent
    ldr w25, [x19, #QA_A]
    MOV32 w26, PLAYER_ID
    cmp w25, #4
    b.eq 5f
    cmp w25, #5
    b.eq 6f
    cmp w25, #7
    b.eq 7f
    cbz x23, 9f
    cmp w25, #1
    b.eq 10f
    ldr x26, [x23, #EN_AI]
    cbz w25, 3f
    cbz x26, 9f
    mov x0, x23
    add x1, x26, #AI_HURTBY
    cmp w25, #2
    b.eq 1f
    cmp w25, #3
    b.ne 9f
    mov x0, x1
    bl _ai_who
    bl Lwhoh
    LEAVE
1:  bl _ai_target
    bl Lwhoh
    LEAVE
3:  ldr w9, [x23, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 41f
4:  MOV64 x0, H_PLAYER
    LEAVE
41: cbz w9, 9f                               ; a guest's, or of something that is no player
    mov w0, w9
    bl _ent_by_id
    cbz x0, 9f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOTE
    b.eq 9f
    bl Lwhoh
    LEAVE
10: mov x0, x23                              ; leasher: the player, an entity, a fence's knot
    bl _lead_on
    cmp w0, #1
    b.eq 4b
    b.lo 9f
    cmp w0, #3
    b.hi 9f
    mov w0, w1
    orr x0, x0, #H_ENT
    LEAVE
5:  mov w0, w20                              ; vehicle
    cmp w24, #0
    ccmp w20, #0, #0, ne                     ; the host
    csel w0, w26, w0, eq
    bl _veh_of
    cbz w0, 9f
    cmp w0, w26
    b.eq 4b
    orr x0, x0, #H_ENT
    LEAVE
6:  cbz x23, 9f                              ; controller: the player on it
    mov w0, w26
    bl _veh_of
    cmp w0, w20
    b.eq 4b
    mov x0, x23
    mov x1, sp
    mov w2, #1
    bl _veh_riders
    cbz w0, 9f
    ldr x0, [sp]
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOTE
    b.eq 9f
    bl Lwhoh
    LEAVE
7:  cbz x23, 9f                              ; passengers: the host, then the others
    ldr w25, [x19, #QA_B]
    mov w0, w26
    bl _veh_of
    cmp w0, w20
    b.ne 8f
    cbz w25, 4b
    sub w25, w25, #1
8:  mov x0, x23
    mov x1, sp
    mov w2, #16
    bl _veh_riders
    cmp w25, w0
    b.hs 9f
    ldr x0, [sp, w25, uxtw #3]
    bl Lwhoh
    LEAVE
9:  RET0

; ---------------------------------------------------------------- blocks

; KC_SET: BlockInput.place. (user, dimension, x, y, z, w5 state, x6 NBT text, w7 BM_*) -> 1 changed
gc_set:
    ENTER NV_SIZE+16
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    mov w19, w2
    mov w20, w3
    mov w21, w4
    mov w23, w5
    mov x24, x6
    mov w25, w7
    LDX 22, gc_lvl
    bl Lhere
    cbz w0, 9f
    str x22, [x28, #BX_LVL]
    cmp w25, #BM_DESTROY
    b.ne 1f
    PK x0, w19, w20, w21
    mov w1, #1
    bl _bx_destroy
    LEAVE
1:  cbz x24, 2f                              ; before anything changes: is that NBT any good?
    bl Lnwopen
    mov x1, x0
    mov x0, x24
    bl _snbt_compound
    cbz w0, 8f
    mov x0, sp
    bl Lnwroot
2:  mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    mov w26, w0
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_be                               ; Clearable: what it held is gone, not dropped
    cbz x0, 3f
    mov x27, x0
    ldr w4, [x27, #BE_NITEMS]
21: cbz w4, 3f
    sub w4, w4, #1
    str w4, [sp, #NV_SIZE]
    add x0, x27, #BE_ITEMS
    ubfiz x9, x4, #5, #32
    add x0, x0, x9
    bl _item_clear
    ldr w4, [sp, #NV_SIZE]
    b 21b
3:  mov w27, #0
    cmp w26, w23
    b.eq 4f
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w23
    mov w5, #UPD_CLIENTS|256
    mov w9, #UPD_CLIENTS|816
    cmp w25, #BM_STRICT
    csel w5, w9, w5, eq
    bl _lvl_set
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_get
    cmp w0, w26
    cset w27, ne
4:  cbz x24, 6f
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _lvl_be
    cbz x0, 6f
    mov x20, x0
    bl _cb_auto
    mov w21, w0
    mov x0, x20
    mov x1, sp
    bl _be_load
    mov x0, x20
    bl _lvl_be_changed
    mov x0, x20
    mov w1, w21
    bl _cb_loaded
    mov w27, #1
6:  mov w0, w27
    LEAVE
8:  ABORT "this block entity data cannot be read"
9:  RET0

; Lqp: w1-w3 = the block of QA_P
Lqp:
    ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; Lqbe -> x0 the block entity at QA_P or 0
Lqbe:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lqp
    mov x0, x22
    bl _lvl_be
    ldp x29, x30, [sp], #16
    ret

; K_UPDATE: Level.updateNeighboursOnBlockSet(pos, A the old state)
op_update:
    OPENTER
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    str x22, [x28, #BX_LVL]
    bl Lqp
    PK x23, w1, w2, w3
    mov x0, x22
    bl _lvl_get
    tbnz w0, #31, 9f
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    ldrb w26, [x0, #ST_XBITS]
    ldr w0, [x19, #QA_A]
    mov w25, w0
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, w24
    b.eq 1f
    mov x0, x23
    mov w1, w25
    mov w2, #0
    bl _bx_removed
1:  mov x0, x23
    mov w1, w24
    bl _bx_upd
    tbz w26, #2, 9f                          ; it had a comparator output
    mov x0, x23
    mov w1, w24
    bl _bx_outsig
9:  RET1

; K_COPYBE: A 0 keep the block entity at P as number B, 1 put number B at P, 2 forget all, 3 those at P and X are the same
op_copybe:
    OPENTER NV_SIZE*2+NW_SIZE*2
    ldr w23, [x19, #QA_A]
    ldr w24, [x19, #QA_B]
    cmp w23, #2
    b.eq 5f
    bl Lqbe
    mov x25, x0
    cmp w23, #1
    b.eq 3f
    b.hi 6f
    cbz x25, 9f
    LDW 9, gc_nbe                            ; room for that number
    cmp w24, w9
    b.lo 1f
    add w26, w24, #64
    LDX 0, gc_be
    ubfiz x1, x26, #5, #32
    bl _realloc
    STX 0, gc_be
    LDW 9, gc_nbe
    add x0, x0, x9, lsl #5
    sub w1, w26, w9
    ubfiz x1, x1, #5, #32
    STW 26, gc_nbe
    bl _bzero
1:  LDX 26, gc_be
    add x26, x26, x24, lsl #5
    mov x0, x26
    bl _nbtw_init
    mov x0, x25
    mov x1, x26
    CSTR x2, ""
    bl _be_write
    RET1
3:  cbz x25, 9f
    LDW 9, gc_nbe
    cmp w24, w9
    b.hs 9f
    LDX 26, gc_be
    add x26, x26, x24, lsl #5
    ldp x1, x2, [x26, #NW_BUF]
    cbz x1, 9f
    mov x0, sp
    bl _nbtr_root
    mov x0, x25
    mov x1, sp
    bl _be_load
    mov x0, x25
    bl _lvl_be_changed
    RET1
5:  LDX 25, gc_be
    LDW 26, gc_nbe
51: cbz w26, 52f
    mov x0, x25
    bl _nbtw_free
    add x25, x25, #NW_SIZE
    sub w26, w26, #1
    b 51b
52: LDX 0, gc_be
    bl _free
    STX zr, gc_be
    STW zr, gc_nbe
    RET1
6:  ldp d0, d1, [x19, #QA_X]
    ldr d2, [x19, #QA_X+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x22
    bl _lvl_be
    mov x26, x0
    cbnz x25, 61f
    cmp x26, #0                              ; none on both sides
    cset w0, eq
    LEAVE
61: cbz x26, 9f
    add x20, sp, #NV_SIZE*2
    mov x0, x20
    bl _nbtw_init
    add x0, x20, #NW_SIZE
    bl _nbtw_init
    mov x0, x25
    mov x1, x20
    CSTR x2, ""
    bl _be_write
    mov x0, x26
    add x1, x20, #NW_SIZE
    CSTR x2, ""
    bl _be_write
    mov x0, sp
    ldp x1, x2, [x20, #NW_BUF]
    bl _nbtr_root
    add x0, sp, #NV_SIZE
    ldp x1, x2, [x20, #NW_SIZE+NW_BUF]
    bl _nbtr_root
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov w2, #2
    bl Lmatch
    mov w25, w0
    add x0, sp, #NV_SIZE
    mov x1, sp
    mov w2, #2
    bl Lmatch
    and w25, w25, w0
    mov x0, x20
    bl _nbtw_free
    add x0, x20, #NW_SIZE
    bl _nbtw_free
    mov w0, w25
    LEAVE
9:  RET0

; Lmatch(const NV *want, const NV *have, w2 0 NbtUtils.compareNbt with partial lists; 1 the same with whole lists, 2 and
; without the place of a block entity) -> w0 1. Compounds always may have more than wanted
Lmatch:
    ENTER NV_SIZE*2+NI_SIZE*2
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #NV_TYPE]
    ldr w10, [x20, #NV_TYPE]
    cmp w9, w10
    b.ne 8f
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    cmp w9, #TAG_LIST
    b.eq 4f
    ldp x0, x9, [x19]
    ldp x1, x10, [x20]
    sub x2, x9, x0
    sub x10, x10, x1
    cmp x2, x10
    b.ne 8f
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
1:  add x0, sp, #NV_SIZE*2
    mov x1, x19
    bl _nbtr_iter
2:  add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    ldr w22, [sp, #NV_KEYLEN]
    ldr x23, [sp, #NV_KEY]
    cmp w21, #2
    b.ne 3f
    cmp w22, #1
    b.ne 3f
    ldrb w9, [x23]
    sub w9, w9, #'x'
    cmp w9, #2
    b.ls 2b
3:  add x0, sp, #NV_SIZE+NV_SIZE+NI_SIZE     ; the entry of that name on the other side
    mov x1, x20
    bl _nbtr_iter
31: add x0, sp, #NV_SIZE+NV_SIZE+NI_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 8f
    ldr w9, [sp, #NV_SIZE+NV_KEYLEN]
    cmp w9, w22
    b.ne 31b
    ldr x0, [sp, #NV_SIZE+NV_KEY]
    mov x1, x23
    mov w2, w22
    bl _memcmp
    cbnz w0, 31b
    mov x0, sp
    add x1, sp, #NV_SIZE
    cmp w21, #2
    csinc w2, w21, wzr, ne
    bl Lmatch
    cbnz w0, 2b
    b 8f
4:  ldr w9, [x19, #NV_COUNT]
    ldr w10, [x20, #NV_COUNT]
    cbnz w21, 41f
    cbnz w9, 42f
41: cmp w9, w10
    b.ne 8f
42: add x0, sp, #NV_SIZE*2
    mov x1, x19
    bl _nbtr_iter
    add x0, sp, #NV_SIZE+NV_SIZE+NI_SIZE
    mov x1, x20
    bl _nbtr_iter
5:  add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    cbnz w21, 6f
    add x0, sp, #NV_SIZE+NV_SIZE+NI_SIZE     ; any element will do
    mov x1, x20
    bl _nbtr_iter
6:  add x0, sp, #NV_SIZE+NV_SIZE+NI_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov w2, w21
    bl Lmatch
    cbnz w0, 5b
    cbz w21, 6b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; K_BLOCKNBT: the block entity at P has the data S
op_blocknbt:
    OPENTER NV_SIZE*2+NW_SIZE
    bl Lqbe
    cbz x0, 9f
    mov x23, x0
    bl Lnwopen
    mov x1, x0
    ldr x0, [x19, #QA_S]
    bl _snbt_compound
    cbz w0, 9f
    mov x0, sp
    bl Lnwroot
    add x24, sp, #NV_SIZE*2
    mov x0, x24
    bl _nbtw_init
    mov x0, x23
    mov x1, x24
    CSTR x2, ""
    bl _be_write
    add x0, sp, #NV_SIZE
    ldp x1, x2, [x24, #NW_BUF]
    bl _nbtr_root
    cbz w0, 41f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov w2, #0
    bl Lmatch
    mov w25, w0
    mov x0, x24
    bl _nbtw_free
    mov w0, w25
    LEAVE
9:  RET0

; K_HEIGHT: A 0 world_surface 1 ocean_floor 2 motion_blocking 3 the same without leaves, P -> V the first free y
op_height:
    OPENTER
    bl Lqp
    mov w23, w1
    mov w24, w3
    ldr w25, [x19, #QA_A]
    ldp w26, w9, [x22, #LVL_MINY]
    add w27, w26, w9
1:  cmp w27, w26
    b.le 5f
    sub w2, w27, #1
    mov x0, x22
    mov w1, w23
    mov w3, w24
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 4f
    cbz w25, 5f
    ldrb w20, [x0, #ST_FLUID]
    ldrh w21, [x0, #ST_BLOCK]
    cmp w25, #1
    csel w20, wzr, w20, eq                   ; the sea counts for all but its floor
    cmp w25, #3
    b.ne 2f
    LDW 0, gc_leaves
    mov w1, w21
    bl _tag_has
    cbnz w0, 4f
2:  cbnz w20, 5f
    LDW 0, gc_motion
    mov w1, w21
    bl _tag_has
    cbnz w0, 5f
4:  sub w27, w27, #1
    b 1b
5:  scvtf d0, w27
    str d0, [x19, #QA_V]
    RET1

; K_BIOME: P -> biome id
op_biome:
    OPENTER
    bl Lqp
    mov x0, x22
    LDX 9, _spawn_biome_fn
    blr x9
    LEAVE

; Lbeside(w0 0 structure 1 biome, x1 name or biomes; the caller's LC_FROM at sp) -> w0 1 a search of its own has begun, w1 1
; its answer is there; both 0: look at once
Lbeside:
    mov x2, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDW 9, gc_loc
    cmp w9, #LOC_ANSWER
    b.eq 1f
    cmp w9, #LOC_MAY
    b.ne 2f
    bl _loc_start
    cbz w0, 2f
    mov w9, #LOC_BEGUN
    STW 9, gc_loc
    mov w0, #1
    mov w1, #0
    b 3f
1:  mov w0, #0
    mov w1, #1
    b 3f
2:  mov w0, #0
    mov w1, #0
3:  ldp x29, x30, [sp], #16
    ret

; K_LOCATE: locate.s asks the generator, so chunks need not be loaded. Points of interest are looked for in the loaded ones.
; A world without that generator still finds the biomes of loaded chunks
.set LC_FROM, 0
.set LC_OUT, 16
.set LC_WANT, 32
op_locate:
    OPENTER 64
    bl Lqp
    stp w1, w2, [sp]
    str w3, [sp, #LC_FROM+8]
    ldr w9, [x19, #QA_A]
    cmp w9, #1
    b.eq 1f
    ldr x0, [x19, #QA_S]                     ; the name
    cbnz w9, 11f
    mov w0, #0
    ldr x1, [x19, #QA_S]
    bl Lbeside
    cbnz w0, 9f
    cbnz w1, 12f
    ldr x0, [x19, #QA_S]
    add x1, sp, #LC_FROM
    add x2, sp, #LC_OUT
    bl _loc_structure
    b 15f
11: ldr w1, [x19, #QA_C]
    add x2, sp, #LC_FROM
    add x3, sp, #LC_OUT
    bl _loc_poi
    b 15f
12: add x0, sp, #LC_OUT
    bl _loc_take
15: cbz x0, 9f
    mov x24, x0
    b 14f
1:  stp xzr, xzr, [sp, #LC_WANT]
    stp xzr, xzr, [sp, #LC_WANT+16]
    mov w23, #0
2:  ldr w9, [x19, #QA_B]                     ; the biomes as bits
    cmp w9, w23
    b.eq 3f
    ldr w0, [x19, #QA_C]
    tbnz w0, #31, 4f
    mov w1, w23
    bl _tag_has
    cbz w0, 4f
3:  lsr w9, w23, #6
    add x10, sp, #LC_WANT
    ldr x11, [x10, x9, lsl #3]
    mov x12, #1
    lsl x12, x12, x23
    orr x11, x11, x12
    str x11, [x10, x9, lsl #3]
4:  add w23, w23, #1
    cmp w23, #256
    b.ne 2b
    mov w0, #1
    add x1, sp, #LC_WANT
    bl Lbeside
    cbnz w0, 9f
    cbz w1, 16f
    add x0, sp, #LC_OUT
    bl _loc_take
    b 17f
16: add x0, sp, #LC_WANT
    add x1, sp, #LC_FROM
    add x2, sp, #LC_OUT
    bl _loc_biome
17: cmn w0, #2
    b.eq Lnearbiome
    tbnz w0, #31, 9f
13: mov w21, w0
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    ubfiz x9, x21, #6, #32
    ldr w0, [x0, x9]
    bl _pack_str
    mov x24, x0
14: ldp w9, w10, [sp, #LC_OUT]
    ldr w11, [sp, #LC_OUT+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    stp d0, d1, [x19, #QA_P]
    str d2, [x19, #QA_P+16]
    str x24, [x19, #QA_S]
    RET1
9:  RET0
; the grid of BiomeSource.findClosestBiome3d over loaded chunks: every 32 blocks in rings, every 64 up and down
Lnearbiome:
    mov w23, #0                              ; ring
2:  neg w24, w23
3:  neg w25, w23
4:  cmp w24, w23                             ; only its border
    ccmn w24, w23, #4, ne
    ccmp w25, w23, #4, ne
    ccmn w25, w23, #4, ne
    b.ne 7f
    ldr w9, [sp]
    ldr w10, [sp, #8]
    add w26, w9, w24, lsl #5
    add w27, w10, w25, lsl #5
    mov x0, x22
    mov w1, w26
    mov w2, w27
    bl _lvl_loaded
    cbz w0, 7f
    mov w20, #0                              ; 0, 64, -64, 128, -128 ...
5:  ldr w9, [sp, #4]
    add w28, w9, w20
    ldp w10, w11, [x22, #LVL_MINY]
    sub w9, w28, w10
    cmp w9, w11
    b.hs 6f
    mov x0, x22
    mov w1, w26
    mov w2, w28
    mov w3, w27
    LDX 9, _spawn_biome_fn
    blr x9
    mov w21, w0
    ldr w9, [x19, #QA_B]
    cmp w9, w0
    b.eq 8f
    ldr w0, [x19, #QA_C]
    tbnz w0, #31, 6f
    mov w1, w21
    bl _tag_has
    cbnz w0, 8f
6:  cmp w20, #0
    neg w9, w20
    add w10, w9, #64
    csel w20, w9, w10, gt
    cmp w20, #448
    b.lt 5b
7:  add w25, w25, #1
    cmp w25, w23
    b.le 4b
    add w24, w24, #1
    cmp w24, w23
    b.le 3b
    add w23, w23, #1
    cmp w23, #17                             ; 32 chunks, as far as the view goes
    b.lo 2b
    RET0
8:  stp w26, w28, [sp, #LC_OUT]
    str w27, [sp, #LC_OUT+8]
    mov w0, w21
    b 13b

; ---------------------------------------------------------------- the world

op_spawnpoint:                               ; the angle has no place in the VT
    OPENTER
    tbz x20, #32, 9f
    bl Lqp
    ADR x9, _sv_vit+VT_SPAWN
    stp w1, w2, [x9]
    mov w10, #1                              ; a forced one
    stp w3, w10, [x9, #8]
    ldr w10, [x22, #LVL_DIM]
    str xzr, [x9, #20]                       ; yaw and pitch
    str w10, [x9, #28]                       ; the level
    RET1
9:  RET0
op_worldspawn:
    OPENTER
    bl Lqp
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_HASSPAWN]
    stp w1, w2, [x9, #WS_SPAWN]
    str w3, [x9, #WS_SPAWN+8]
    ldr x10, [x19, #QA_F]
    str x10, [x9, #WS_SPAWNROT]
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _al_spawn_point
    RET1

; _gc_respawn_point(const f64 world[3], f64 out[3]) -> 1 when the player has a place of his own. out: where he comes
; back: that place, else the one of /setworldspawn, else world
FN _gc_respawn_point
    ADR x9, _sv_vit+VT_SPAWN
    ldr w10, [x9, #12]
    mov w2, #1
    cbnz w10, 1f
    mov w2, #0
    ADR x9, _save_ws
    ldr w10, [x9, #WS_HASSPAWN]
    add x9, x9, #WS_SPAWN
    cbnz w10, 1f
    ldp x9, x10, [x0]
    ldr x11, [x0, #16]
    stp x9, x10, [x1]
    str x11, [x1, #16]
    mov w0, #0
    ret
1:  ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x1]
    str d2, [x1, #16]
    mov w0, w2
    ret

op_difficulty:                               ; A 0-3 or -1 to ask -> what it is, -1 when it was that
    OPENTER
    ldr w9, [x19, #QA_A]
    ldr w0, [x22, #LVL_DIFFICULTY]
    tbnz w9, #31, 1f
    cmp w9, w0
    csinv w0, w9, wzr, ne
    b.eq 2f
    str w9, [x22, #LVL_DIFFICULTY]
    ADR x10, _save_ws
    str w9, [x10, #WS_DIFFICULTY]
1:  sxtw x0, w0
2:  sxtw x0, w0
    LEAVE
op_defmode:                                  ; nobody's mode is forced to follow it
    ldr w9, [x2, #QA_A]
    STW 9, _gc_defmode
    mov x0, #0
    ret
op_seed:
    LDX 9, gc_lvl
    ldr x0, [x9, #LVL_SEED]
    ret
op_gametime:
    LDX 9, gc_lvl
    ldr x0, [x9, #LVL_TIME]
    ret
op_maxplayers:                               ; an opened world has lan::MAX_PLAYERS places
    LDW 9, _srv_active
    cmp w9, #0
    mov w0, #8
    csinc w0, w0, wzr, ne
    ret

; K_WEATHER: ServerLevel.setWeatherParameters through WeatherCommand
op_weather:
    ldp x9, x0, [x2, #QA_A]
    ADR x10, _save_ws
    cbz w9, 1f
    stp wzr, w0, [x10, #WS_CLEAR]
    str w0, [x10, #WS_THUNDERTIME]
    mov w11, #1
    sub w12, w9, #1
    stp w11, w12, [x10, #WS_RAINING]
    ret
1:  stp w0, wzr, [x10, #WS_CLEAR]
    str wzr, [x10, #WS_THUNDERTIME]
    stp wzr, wzr, [x10, #WS_RAINING]
    ret

; ---- clocks
; Lclock(cstr) -> x0 its record, x1 where its ticks are; 0 for a clock that is not there
Lclock:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "minecraft:overworld"
    bl _strcmp
    ADR x9, gc_clocks
    cbnz w0, 1f
    LDX 1, gc_lvl
    add x1, x1, #LVL_DAYTIME
    b 3f
1:  ldr x0, [sp, #16]
    CSTR x1, "minecraft:the_end"
    bl _strcmp
    ADR x9, gc_clocks+CO_SIZE
    cbnz w0, 2f
    mov x1, x9
    b 3f
2:  mov x9, #0
3:  mov x0, x9
    ldp x29, x30, [sp], #32
    ret
op_clock:
    OPENTER
    ldr w23, [x19, #QA_A]
    cmp w23, #CLK_DEFAULT
    b.eq 5f
    ldr x0, [x19, #QA_S]
    bl Lclock
    cbz x0, 9f
    cmp w23, #CLK_PERIOD
    b.eq 6f
    b.hi 7f
    cmp w23, #CLK_SET
    b.eq 2f
    b.hi 3f
    ldr x0, [x1]
    LEAVE
2:  ldr x9, [x19, #QA_B]
    str x9, [x1]
    ldr x9, [x19, #QA_C]
    cbz x9, 8f
    str wzr, [x0, #CO_PART]
    b 8f
3:  cmp w23, #CLK_RATE
    b.eq 4f
    ldr w9, [x19, #QA_B]
    ldr w10, [x0, #CO_STOP]
    cmp w9, w10
    b.eq 9f
    str w9, [x0, #CO_STOP]
    b 8f
4:  ldr d0, [x19, #QA_V]
    fcvt s0, d0
    ldr s1, [x0, #CO_RATE]
    fcmp s0, s1
    b.eq 9f
    str s0, [x0, #CO_RATE]
8:  RET1
9:  RET0
5:  ldr w9, [x22, #LVL_DIM]                  ; dimension_type's default_clock: the nether has none
    CSTR x0, "minecraft:overworld"
    CSTR x10, "minecraft:the_end"
    cmp w9, #1
    csel x0, xzr, x0, eq
    cmp w9, #2
    csel x0, x10, x0, eq
    LEAVE
6:  ; T a timeline -> its period, 0 for none, -1 when it runs by another clock
    ldr x20, [x19, #QA_T]
    ADR x24, gc_lines
    LDW 25, gc_nlines
61: cbz w25, 69f
    ldr x0, [x24]
    mov x1, x20
    bl _strcmp
    cbz w0, 62f
    add x24, x24, #24
    sub w25, w25, #1
    b 61b
62: ldr x0, [x24, #8]
    cbz x0, 69f
    ldr x1, [x19, #QA_S]
    bl _strcmp
    cbnz w0, 69f
    ldr x0, [x24, #16]
    LEAVE
69: mov x0, #-1
    LEAVE
7:  ; T a marker, B ticks now -> ticks to set, C 1 = it is that time. TimeMarker.resolveTimeToMoveTo
    ldr x20, [x19, #QA_T]
    ADR x24, gc_marks
    LDW 25, gc_nmarks
    ldr x0, [x19, #QA_S]                     ; all of them belong to the overworld's clock
    CSTR x1, "minecraft:overworld"
    bl _strcmp
    cbnz w0, 69b
71: cbz w25, 69b
    ldr x0, [x24]
    mov x1, x20
    bl _strcmp
    cbz w0, 72f
    add x24, x24, #24
    sub w25, w25, #1
    b 71b
72: ldr x9, [x24, #8]
    ldr w10, [x24, #16]
    ldr x11, [x19, #QA_B]
    mov x0, x9
    cbz w10, 73f
    sdiv x12, x11, x10
    msub x12, x12, x10, x11                  ; ticks into the period
    cmp x12, #0
    add x13, x12, x10
    csel x12, x13, x12, lt
    subs x13, x9, x12
    add x14, x13, x10
    csel x13, x13, x14, gt
    cmp x9, x12
    add x0, x11, x13
    b 74f
73: cmp x9, x11
74: cset x9, eq
    str x9, [x19, #QA_C]
    LEAVE

; Ltimelines: once, the timelines and their markers from the pack's JSON files timeline/*
Ltimelines:
    ENTER JV_SIZE+136                        ; JV, then a name
    mov w0, #SEC_JSON
    add x1, sp, #JV_SIZE
    bl _pack_sec
    mov x19, x0
    ldr x9, [sp, #JV_SIZE]
    lsr x20, x9, #4
    cbz x19, 9f
1:  cbz x20, 9f
    ldr w0, [x19, #JF_NAME]
    bl _pack_str
    mov x21, x0
    CSTR x1, "timeline/"
    mov x2, #9
    bl _strncmp
    cbnz w0, 8f
    mov x0, x21
    add x1, sp, #JV_SIZE
    bl _json_file
    cbz x0, 8f
    mov x22, x0
    ldr x23, [sp, #JV_SIZE]
    LDW 24, gc_nlines
    cmp w24, #MAXMARK
    b.hs 9f
    mov w9, #24
    ADR x10, gc_lines
    umaddl x24, w24, w9, x10
    add x0, x21, #9
    bl Lmcname
    stp x0, xzr, [x24]
    str xzr, [x24, #16]
    LDW 9, gc_nlines
    add w9, w9, #1
    STW 9, gc_nlines
.macro JGET path
    mov x0, x22
    mov x1, x23
    CSTR x2, "\path"
    mov x3, sp
    bl _json_find
.endm
    JGET "clock"
    cmp w0, #1
    b.ne 2f
    mov x0, sp
    add x1, sp, #JV_SIZE
    mov x2, #128
    bl _json_str
    add x0, sp, #JV_SIZE
    bl _strdup
    str x0, [x24, #8]
2:  JGET "period_ticks"
    cmp w0, #1
    b.ne 3f
    mov x0, sp
    add x1, x24, #16
    bl _json_u64
3:  JGET "time_markers"
    cmp w0, #1
    b.ne 8f
    ; "name": ticks or "name": {"show_in_commands": bool, "ticks": n}
    ldp x25, x9, [sp, #JV_PTR]
    add x26, x25, x9
4:  cmp x25, x26                             ; the next quote begins a name
    b.hs 8f
    ldrb w9, [x25], #1
    cmp w9, #'"'
    b.ne 4b
    mov x27, x25
5:  ldrb w9, [x25], #1
    cmp w9, #'"'
    b.ne 5b
    sub x1, x25, x27
    sub x1, x1, #1
    mov x0, x27
    bl _strndup
    mov x27, x0
    LDW 9, gc_nmarks
    cmp w9, #MAXMARK
    b.hs 9f
    add w10, w9, #1
    STW 10, gc_nmarks
    mov w10, #24
    ADR x11, gc_marks
    umaddl x28, w9, w10, x11
    ldr w9, [x24, #16]
    stp w9, wzr, [x28, #16]
    str x27, [x28]
51: ldrb w9, [x25], #1                       ; the number: here or behind "ticks"
    cmp w9, #':'
    b.eq 51b
    cmp w9, #' '
    b.eq 51b
    cmp w9, #'{'
    b.ne 6f
    mov w10, #1                              ; an object: shown unless it says false (the default is false)
    mov x11, x25
52: ldrb w9, [x25], #1
    cmp w9, #'}'
    b.eq 54f
    cmp w9, #'t'                             ; "true" or "ticks"
    b.ne 52b
    ldrb w9, [x25]
    cmp w9, #'r'
    b.ne 53f
    str w10, [x28, #20]
    b 52b
53: cmp w9, #'i'
    b.ne 52b
    add x25, x25, #4                         ; icks
    ldrb w9, [x25]
    cmp w9, #'"'
    b.ne 52b
    add x25, x25, #1
531: ldrb w9, [x25], #1
    cmp w9, #':'
    b.eq 531b
    cmp w9, #' '
    b.eq 531b
    bl Lnum
    str x0, [x28, #8]
    b 52b
54: b 4b
6:  bl Lnum
    str x0, [x28, #8]
    b 4b
8:  add x19, x19, #JF_SIZE
    sub x20, x20, #1
    b 1b
9:  LEAVE
Lnum:                                        ; w9 the first digit, x25 behind it -> x0, x25 at the first other byte
    mov x0, #0
1:  sub w9, w9, #'0'
    cmp w9, #9
    b.hi 2f
    add x0, x0, x0, lsl #2
    add x0, x9, x0, lsl #1
    ldrb w9, [x25], #1
    b 1b
2:  sub x25, x25, #1
    ret
Lmcname:                                     ; (cstr path) -> a kept "minecraft:path"
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    str x0, [sp]
    add x0, x29, #16
    CSTR x1, "minecraft:%s"
    bl _asprintf
    ldr x0, [x29, #16]
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; _gc_end_clock() -> x0 the ticks of the End's clock in a world of our own
FN _gc_end_clock
    ADR x9, gc_clocks+CO_SIZE
    ldr x0, [x9, #CO_TICKS]
    ret

; _gc_tick(LVL*): once per world tick, before _lvl_tick: the clocks (rule advance_time; LVL_DAYTIME is the overworld's)
; and the weather (rule advance_weather). LVL_TIME, the game time, belongs to main.s. client_level_tick.rs advance_clock; horizon-client-render/src/world.rs Weather
FN _gc_tick
    LDX 9, gc_pl                             ; no world of our own is open
    cbz x9, 1f
    b 2f
1:  ret
2:  ENTER
    mov x19, x0
    bl Llocated
    ldr x20, [x19, #LVL_TIME]                ; functions of a tick still see the time before it (ServerFunctionManager.tick
    sub x9, x20, #1                          ; comes before tickTime), scheduled ones the new one
    str x9, [x19, #LVL_TIME]
    bl _fn_tick
    str x20, [x19, #LVL_TIME]
    mov x0, x20
    bl _fn_due
    bl _gc_body_tick
    ADR x20, _sv_rules
    LDW 9, gc_rx+4*RX_TIME
    ldr w9, [x20, w9, uxtw #2]
    cbz w9, 3f
    ADR x10, gc_clocks
    add x11, x19, #LVL_DAYTIME
    mov w12, #2
1:  ldr w13, [x10, #CO_STOP]
    cbnz w13, 2f
    ldp s0, s1, [x10, #CO_RATE]
    fcvt d0, s0
    fcvt d1, s1
    fadd d0, d0, d1
    fcvtms x13, d0
    scvtf d1, x13
    fsub d0, d0, d1
    fcvt s0, d0
    str s0, [x10, #CO_PART]
    ldr x14, [x11]
    add x14, x14, x13
    str x14, [x11]
2:  add x10, x10, #CO_SIZE
    mov x11, x10
    subs w12, w12, #1
    b.ne 1b
3:  ldr w9, [x19, #LVL_DIM]
    cbnz w9, 9f
    ADR x21, _save_ws
    LDW 9, gc_rx+4*RX_WEATHER
    ldr w9, [x20, w9, uxtw #2]
    cbz w9, 7f
    ldr w9, [x21, #WS_CLEAR]
    cmp w9, #0
    b.le 4f
    sub w9, w9, #1
    ldp w10, w11, [x21, #WS_RAINING]
    eor w10, w10, #1
    eor w11, w11, #1
    stp w9, w10, [x21, #WS_CLEAR]
    str w11, [x21, #WS_THUNDERTIME]
    stp wzr, wzr, [x21, #WS_RAINING]
    b 7f
4:  add x22, x21, #WS_THUNDERTIME            ; thunder first: the order of the draws
    add x23, x21, #WS_THUNDERING
    MOV32 w24, 3600
    MOV32 w25, 15600
    bl Lwcycle
    add x22, x21, #WS_RAINTIME
    add x23, x21, #WS_RAINING
    MOV32 w24, 12000
    MOV32 w25, 24000
    bl Lwcycle
7:  ldp w9, w10, [x21, #WS_RAINING]
    ldp s0, s1, [x19, #LVL_RAIN]
    bl Lfade
    fmov s2, s0
    fmov s0, s1
    mov w9, w10
    bl Lfade
    stp s2, s0, [x19, #LVL_RAIN]
9:  LEAVE
Lfade:                                       ; s0 +- 0.01 by w9, 0..1. Clobbers s3-s5, w11
    MOV32 w11, 0x3c23d70a
    fmov s3, w11
    fneg s4, s3
    cmp w9, #0
    fcsel s3, s3, s4, ne
    fadd s0, s0, s3
    movi d4, #0
    fmov s5, #1.0
    fmaxnm s0, s0, s4
    fminnm s0, s0, s5
    ret
Lwcycle:                                     ; x22 its time, x23 whether it is on, w24..w25 how long it lasts
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x22]
    cmp w9, #0
    b.le 1f
    subs w9, w9, #1
    str w9, [x22]
    b.ne 9f
    ldr w9, [x23]
    eor w9, w9, #1
    str w9, [x23]
    b 9f
1:  ldr w9, [x23]
    cbnz w9, 2f
    MOV32 w24, 12000
    MOV32 w25, 180000
2:  sub w1, w25, w24
    add w1, w1, #1
    add x0, x19, #LVL_RNG
    bl _lr_bound
    add w0, w0, w24
    str w0, [x22]
9:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- game rules

; how a rule reaches its variable
.set RK_NONE, 0
.set RK_ON, 1                                ; u32 = 1 when on
.set RK_OFF, 2                               ; u32 = 1 when off
.set RK_BIT, 3                               ; bit set when on
.set RK_NOBIT, 4                             ; bit set when off
.set RK_VAL, 5                               ; i32 as it is
.section __DATA,__const
.p2align 3
.macro ROW name, kind, target=0, bit=0
    .section __TEXT,__cstring,cstring_literals
Lw\@: .asciz "\name"
    .section __DATA,__const
    .quad Lw\@, \target
    .long \kind, \bit
.endm
gc_rows:
    ROW "advance_time", RK_NONE
    ROW "advance_weather", RK_NONE
    ROW "mob_drops", RK_ON, _passive_mob_drops
    ROW "block_drops", RK_VAL, gc_gr+4*GR_BLOCKDROPS
    ROW "block_drops", RK_OFF, _ent_g+G_LUTRULE
    ROW "entity_drops", RK_OFF, _ie_nodrops
    ROW "water_source_conversion", RK_VAL, gc_gr+4*GR_WATERSOURCE
    ROW "lava_source_conversion", RK_VAL, gc_gr+4*GR_LAVASOURCE
    ROW "tnt_explodes", RK_VAL, gc_gr+4*GR_TNT
    ROW "tnt_explodes", RK_BIT, _xpl_rules, XR_TNT
    ROW "max_snow_accumulation_height", RK_VAL, gc_gr+4*GR_SNOWLAYERS
    ROW "fire_spread_radius_around_player", RK_ON, gc_gr+4*GR_FIRETICK
    ROW "spread_vines", RK_VAL, gc_gr+4*GR_VINES
    ROW "random_tick_speed", RK_VAL, _lvl_randomticks
    ROW "random_tick_speed", RK_VAL, gc_gr+4*GR_RANDOMTICK
    ROW "mob_griefing", RK_ON, _ent_g+G_GRIEF
    ROW "mob_griefing", RK_ON, _passive_mob_griefing
    ROW "mob_griefing", RK_BIT, _xpl_rules, XR_GRIEF
    ROW "block_explosion_drop_decay", RK_BIT, _xpl_rules, XR_BLOCKDECAY
    ROW "mob_explosion_drop_decay", RK_BIT, _xpl_rules, XR_MOBDECAY
    ROW "tnt_explosion_drop_decay", RK_BIT, _xpl_rules, XR_TNTDECAY
    ROW "spawn_monsters", RK_NOBIT, _xpl_rules, XR_NOMONSTERS
    ROW "spawn_mobs", RK_BIT, _spawn_env+SE_RULES, 1
    ROW "spawn_monsters", RK_BIT, _spawn_env+SE_RULES, 2
    ROW "spawn_phantoms", RK_BIT, _spawn_env+SE_RULES, 4
    ROW "max_entity_cramming", RK_VAL, _ent_g+G_CRAMMING
    ROW "keep_inventory", RK_BIT, gc_vr, VR_KEEPINV
    ROW "natural_health_regeneration", RK_NOBIT, gc_vr, VR_NOREGEN
    ROW "fall_damage", RK_NOBIT, gc_vr, VR_NOFALL
    ROW "drowning_damage", RK_NOBIT, gc_vr, VR_NODROWN
    ROW "fire_damage", RK_NOBIT, gc_vr, VR_NOFIRE
    ROW "freeze_damage", RK_NOBIT, gc_vr, VR_NOFREEZE
    ROW "universal_anger", RK_BIT, _ai_world+AW_FLAGS, AWF_UNIANGER
    ROW "forgive_dead_players", RK_NOBIT, _gc_off, 1 << RB_FORGIVE
    ROW "projectiles_can_break_blocks", RK_NOBIT, _gc_off, 1 << RB_SHOTS_BREAK
    ROW "pvp", RK_NOBIT, _gc_off, 1 << RB_PVP
    ROW "ender_pearls_vanish_on_death", RK_NOBIT, _gc_off, 1 << RB_PEARLS_VANISH
    ROW "global_sound_events", RK_NOBIT, _gc_off, 1 << RB_GLOBAL_SOUNDS
    ROW "respawn_radius", RK_VAL, _spf_radius
    .quad 0
.zerofill __DATA,__bss,gc_gr,4*8,3           ; values by GR_*
.zerofill __DATA,__bss,gc_vr,4,2
.text
; _gc_apply_rules(): hands every value of _sv_rules to the module that uses it. Runs by itself when a command changes a
; rule and in _gc_enter; whoever writes _sv_rules otherwise (the save file) calls it
FN _gc_apply_rules
    ENTER
    ADR x19, gc_rows
    ADR x20, gc_rx
    ADR x21, _sv_rules
1:  ldr x9, [x19]
    cbz x9, 8f
    ldrsw x9, [x20], #4
    ldr x10, [x19, #8]
    ldp w11, w12, [x19, #16]
    add x19, x19, #24
    cbz x10, 1b
    tbnz w9, #31, 1b
    ldr w13, [x21, x9, lsl #2]
    cmp w13, #0
    cset w14, ne
    cmp w11, #RK_ON
    b.eq 3f
    cmp w11, #RK_OFF
    b.eq 2f
    cmp w11, #RK_VAL
    b.eq 5f
    ldr w15, [x10]
    orr w16, w15, w12
    bic w15, w15, w12
    cmp w11, #RK_NOBIT
    cset w17, eq
    cmp w14, w17
    csel w13, w16, w15, ne
    b 5f
2:  eor w14, w14, #1
3:  mov w13, w14
5:  str w13, [x10]
    b 1b
8:  LDW 0, gc_vr
    bl _vit_rules
    LEAVE
op_ruled:
    b _gc_apply_rules
; blocks ask for theirs: (LVL*, w1 GR_*) -> value
gc_rule:
    ADR x9, gc_gr
    ldr w0, [x9, w1, uxtw #2]
    ret
; the death of a mob: what it drops goes by mob_drops, while the same variable means block_drops everywhere else
gc_ondeath:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #24]
    str x2, [sp, #40]
    bl Lcredit
    ldp x0, x1, [sp, #24]
    ldr x2, [sp, #40]
    ADR x9, _ent_g
    ldr w10, [x9, #G_LUTRULE]
    str w10, [sp, #16]
    LDW 10, gc_rx+4*RX_MOBDROPS
    ADR x11, _sv_rules
    ldr w10, [x11, w10, uxtw #2]
    cmp w10, #0
    cset w10, eq
    str w10, [x9, #G_LUTRULE]
    LDX 9, gc_death
    cbz x9, 1f
    blr x9
1:  ldr w10, [sp, #16]
    ADR x9, _ent_g
    str w10, [x9, #G_LUTRULE]
    ldp x29, x30, [sp], #48
    ret
; Lcredit(EN*, w1 damage type, x2 attacker: 0, 1 the player, or EN*): what a kill counts for. mob_died and credit_kill in
; mobs/creatures/mod.rs: the player gets it for the last blow, an arrow's or a tamed wolf's too, and for having hurt the mob in the
; last 100 ticks. "killed" is not counted when a mob dealt the last blow
Lcredit:
    ENTER
    mov x19, x0
    mov x20, x2
    mov w21, #1                              ; 1 = no mob did it
    mov w22, w1
    cmp x20, #1
    b.eq 3f
    b.lo 1f
    ldr w9, [x20, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 11f
    ldr x9, [x20, #EN_AI]                    ; an arrow has no mind, a tamed wolf has
    cmp x9, #0
    cset w21, eq
    b 3f
11: mov w21, #0
1:  ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    ldr w11, [x19, #EN_AGE]
.ifdef AI_PLAYERHIT                           ; from build/patches/player-credit.patch
    ldr w10, [x9, #AI_PLAYERHIT]
    cbz w10, 9f
    add w11, w11, #1
    sub w11, w11, w10
    cmp w11, #100
    b.ge 9f
.else                                        ; a later hit by a mob hides the player's
    ldr x10, [x9, #AI_HURTBY+WH_WHO]
    cmp x10, #1
    b.ne 9f
    ldr w10, [x9, #AI_HURTBYAGE]
    sub w11, w11, w10
    cmp w11, #100
    b.gt 9f
.endif
3:  mov w0, #TR_PLAYER_KILLED_ENTITY
    mov x1, x19
    mov w2, w22
    mov x3, x20
    bl _adv_killed
    cbz w21, 4f
    mov w0, #SBT_KILLED
    ldr w1, [x19, #EN_TYPE]
    mov w2, #1
    bl _stat_add
4:  LDW 1, gc_smobkills
    mov w0, #SBT_CUSTOM
    mov w2, #1
    bl _stat_add
    mov x0, x19
    bl _sb_killed
9:  LEAVE

; ---------------------------------------------------------------- slots

; Lslot(x19 QA, x20 handle) -> x0 SK* of slot A of the entity, or of the block at P when B is 1; x25 = its BE* or 0.
; 0: x1 is what the operation gives back
Lslot:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x25, #0
    ldr w26, [x19, #QA_A]
    ldr w9, [x19, #QA_B]
    cbz w9, 2f
    bl Lqbe
    mov x1, #-2
    cbz x0, 9f
    mov x25, x0
    bl _be_slots                             ; none for a campfire: it is no container
    mov w9, w0
    cbz w9, 8f
    mov x1, #-1
    cmp w26, w9
    b.hs 8f
    add x0, x25, #BE_ITEMS
    ubfiz x9, x26, #5, #32
    add x0, x0, x9
    b 9f
2:  bl Lent
    mov x1, #-1
    cbz w24, 5f
    ADR x0, _sv_inv
    mov w9, w26
    cmp w26, #36                             ; hotbar and inventory
    b.lo 7f
    ADR x9, _sv_inv
    ldr w9, [x9, #IV_SELECTED]
    cmp w26, #98
    b.eq 7f
    mov w9, #40
    cmp w26, #99
    b.eq 7f
    sub w9, w26, #100-36
    sub w10, w26, #100
    cmp w10, #4
    b.lo 7f
    sub w10, w26, #200
    cmp w10, #27
    b.hs 3f
    ABORT "the ender chest cannot be reached by commands yet"
3:  LDW 9, _sv_open
    cbz w9, 8f
    ADR x0, _sv_menu+MN_CARRIED
    cmp w26, #499
    b.eq 9f
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cbnz w9, 8f
    ADR x0, _sv_menu+MN_CRAFT
    sub w9, w26, #500
    cmp w9, #4
    b.hs 8f
7:  ubfiz x9, x9, #5, #32
    add x0, x0, x9
    b 9f
5:  cbz x23, 8f
    ldr w9, [x23, #EN_TYPE]
    LDW 10, gc_itype
    cmp w9, w10
    b.ne 6f
    cbnz w26, 8f                             ; what lies on the ground has one slot: contents
    add x0, x23, #EN_STACK
    b 9f
6:  ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    add x0, x23, #EN_EQUIP                   ; mainhand offhand feet legs chest head
    sub w9, w26, #98
    cmp w9, #6
    b.lo 7b
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret
; Lslotdone: something in it has changed
Lslotdone:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x25, 1f
    mov x0, x25
    bl _lvl_be_changed
    ADR x28, _bx
    str x22, [x28, #BX_LVL]
    ldr w0, [x25, #BE_STATE]
    bl _st_rec
    ldrh w4, [x0, #ST_BLOCK]
    ldp w1, w2, [x25, #BE_POS]
    ldr w3, [x25, #BE_POS+8]
    PK x0, w1, w2, w3
    mov w1, w4
    bl _bx_outsig
    b 9f
1:  cbz w24, 9f
    bl Linvchanged
    LDW 9, _sv_open
    cbz w9, 9f
    ADR x0, _sv_menu
    bl _menu_changed
9:  ldp x29, x30, [sp], #16
    ret
; Lreport(x0 SK*): C, E and S of the QA at x19 say what is in it
Lreport:
    ENTER
    mov x20, x0
    stp xzr, xzr, [x19, #QA_C]
    str xzr, [x19, #QA_S]
    bl _item_empty
    cbnz w0, 9f
    ldp w9, w10, [x20, #SK_ITEM]
    stp x9, x10, [x19, #QA_C]
    mov x0, x20
    bl Lcompstr
    str x0, [x19, #QA_S]
9:  LEAVE

op_itemget:
    OPENTER
    bl Lslot
    cbz x0, 9f
    bl Lreport
    RET1
9:  mov x0, x1
    LEAVE
; Lput(x26 SK *slot, SK *stack in x0): the stack moves in
Lput:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz x25, 1f
    mov x2, x0
    add x9, x25, #BE_ITEMS
    sub x9, x26, x9
    lsr x1, x9, #5
    mov x0, x25
    bl _be_set_item
    b 2f
1:  mov x0, x26
    bl _item_clear
    ldr x0, [sp, #16]
    ldp q0, q1, [x0]
    stp q0, q1, [x26]
2:  bl Lslotdone
    ldp x29, x30, [sp], #32
    ret
op_itemset:
    OPENTER SK_SIZE
    bl Lslot
    cbz x0, 9f
    mov x26, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w1, [x19, #QA_C]
    ldr w2, [x19, #QA_E]
    cbz w1, 2f
    cbz w2, 2f
    mov x0, sp
    ldr x3, [x19, #QA_S]
    bl Lstack
    ldr x1, [x19, #QA_T]                     ; through the modifier, then no more than fits: ItemStack.limitSize
    cbz x1, 2f
    mov x0, sp
    bl Lmodify
    mov x0, sp
    bl _item_empty
    cbnz w0, 2f
    mov x0, sp
    bl _item_max
    ldr w9, [sp, #SK_COUNT]
    cmp w9, w0
    csel w9, w9, w0, lt
    str w9, [sp, #SK_COUNT]
2:  mov x0, sp
    bl Lput
    RET1
9:  mov x0, x1
    LEAVE

; ---------------------------------------------------------------- item modifiers

; What an inline modifier does to a stack. horizon-client/src/game/administration/commands/items.rs apply_item_modifier. The registry
; has none by name (the game ships none), so command.s only lets inline ones through. The text stays in gc_mdnw while it runs; the
; components are built in gc_nw. A function or number that is not here ends the command and says so
.zerofill __DATA,__bss,gc_mdnw,NW_SIZE,3
.zerofill __DATA,__bss,gc_mdlr,LR_SIZE,3
.zerofill __DATA,__bss,gc_mdid,272,3         ; the type being looked at
.zerofill __DATA,__bss,gc_mdkey,560,3        ; keys of components
.set MD_DEEP, 16                             ; as deep as they may be nested
.set MD_LORE, 256                            ; lines of lore
.set MD_TGITEM, 1                            ; TG_REG: item
.section __TEXT,__const
gc_mdtext: .byte TAG_STRING, 0, 4
    .ascii "text"                            ; the head of a string of that name
.text
.p2align 2
; MDG key: field of the modifier x20 into the NV at sp; w0 its type or 0
.macro MDG key, off=0
    add x0, sp, #\off
    mov x1, x20
    CSTR x2, "\key"
    bl _nbtr_get
.endm
; Lmodify(SK*, cstr text): the modifier runs over a stack that is not empty; it may be empty afterwards
Lmodify:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl _arc4random
    mov w21, w0
    bl _arc4random
    orr x1, x21, x0, lsl #32
    ADR x0, gc_mdlr
    bl _lr_seed
    ADR x0, gc_mdnw
    mov x1, x20
    mov x2, sp
    bl Lipparse
    cbz w0, 8f
    mov x0, x19
    mov x1, sp
    mov w2, #0
    bl Lmrun
    LEAVE
8:  ABORT "argument.nbt.invalid"

; Lmtype(const NV *object) -> x0 its "type" with a namespace, in gc_mdid; "minecraft:" without one
Lmtype:
    ENTER NV_SIZE
    mov x1, x0
    mov x0, sp
    CSTR x2, "type"
    bl _nbtr_get
    mov x1, #0
    cmp w0, #TAG_STRING
    b.ne 1f
    ldr w1, [sp, #NV_COUNT]
    cmp w1, #255
    csel w1, w1, wzr, ls
1:  ldr x0, [sp, #NV_PTR]
    ADR x2, gc_mdid
    bl Lipfull
    LEAVE

; Lmtrue(const NV *object x20, key x1) -> w0 1 when that field is there and true
Lmtrue:
    ENTER NV_SIZE
    mov x2, x1
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w0, ne
9:  LEAVE

; Lmfalse(const NV *object x20, key x1) -> w0 1 when that field is there and false
Lmfalse:
    ENTER NV_SIZE
    mov x2, x1
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w0, eq
9:  LEAVE

.macro MDT name, to                          ; is it this type?
    ADR x0, gc_mdid
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cbz w0, \to
.endm

; Lmrun(SK*, const NV *modifier, w2 depth): an object or a list of them. A name does nothing: there are none
Lmrun:
    ENTER NV_SIZE*2+NI_SIZE
.set MR_NI, NV_SIZE*2
    mov x19, x0
    mov x20, x1
    mov w21, w2
    cmp w21, #MD_DEEP
    b.hi 99f
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 10f
    cmp w9, #TAG_COMPOUND
    b.ne 99f
    ldr w9, [x19, #SK_ITEM]                  ; gone already
    cbz w9, 99f
    MDG "condition"
    cbz w0, 1f
    mov x0, sp
    mov w1, #0
    bl Lmcond
    cbz w0, 99f
1:  mov x0, x20
    bl Lmtype
    MDT sequence, 2f
    MDT set_count, 20f
    MDT limit_count, 25f
    MDT set_damage, 30f
    MDT set_name, 40f
    MDT set_enchantments, 45f
    MDT set_potion, 50f
    MDT set_lore, 55f
    MDT set_custom_data, 60f
    MDT set_components, 65f
    MDT toggle_tooltips, 70f
    MDT filtered, 75f
    MDT discard, 80f
    MDT set_item, 85f
    MDT furnace_smelt, 90f
    MDT enchant_with_levels, 95f
    MDT enchant_randomly, 96f
    CSTR x0, "the item modifier %s is not here yet"
    ADR x1, gc_mdid
    bl Lipno
2:  MDG "functions"
    cbz w0, 98f
    mov x0, x19
    mov x1, sp
    add w2, w21, #1
    bl Lmrun
    b 98f
10: add x0, sp, #MR_NI                       ; one after the other
    mov x1, x20
    bl _nbtr_iter
11: add x0, sp, #MR_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 98f
    mov x0, x19
    mov x1, sp
    add w2, w21, #1
    bl Lmrun
    b 11b
20: ; set_count: within 0 and what the item stacks to by itself
    MDG "count"
    cbz w0, 98f
    mov x0, sp
    bl Lmint
    mov w22, w0
    CSTR x1, "add"
    bl Lmtrue
    cbz w0, 21f
    ldr w9, [x19, #SK_COUNT]
    add w22, w22, w9
21: ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldrh w9, [x0, #IT_MAXSTACK]
    cmp w22, #0
    csel w22, w22, wzr, gt
    cmp w22, w9
    csel w22, w22, w9, lt
    str w22, [x19, #SK_COUNT]
    b 98f
25: ; limit_count: a number is the new count, {min, max} are bounds. limited_count of loot.rs
    MDG "limit"
    cbz w0, 98f
    cmp w0, #TAG_COMPOUND
    b.ne 26f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "type"
    bl _nbtr_get
    cbz w0, 27f
26: mov x0, sp
    bl Lmint
    b 29f
27: mov w22, #0x80000000
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "min"
    bl _nbtr_get
    cbz w0, 28f
    add x0, sp, #NV_SIZE
    bl Lmint
    mov w22, w0
28: add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "max"
    bl _nbtr_get
    mov w9, #0x7fffffff
    cbz w0, 281f
    add x0, sp, #NV_SIZE
    bl Lmint
    mov w9, w0
281: cmp w9, w22                             ; bounds that cross meet at the minimum
    csel w9, w9, w22, gt
    ldr w0, [x19, #SK_COUNT]
    cmp w0, w9
    csel w0, w0, w9, lt
    cmp w0, w22
    csel w0, w0, w22, gt
29: cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x19, #SK_COUNT]
    b 98f
30: ; set_damage: the share of the durability that is left
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldr w22, [x0, #IT_MAXDMG]
    cbz w22, 98f
    MDG "damage"
    movi d8, #0
    cbz w0, 31f
    mov x0, sp
    bl Lmflt
    fmov s8, s0
31: CSTR x1, "add"
    bl Lmtrue
    ucvtf s1, w22
    fmov s2, #1.0
    cbz w0, 32f
    ldr s0, [x19, #SK_DAMAGE]
    ucvtf s0, s0
    fdiv s0, s0, s1
    fsub s0, s2, s0
    fadd s8, s0, s8
32: movi d3, #0
    fmaxnm s8, s8, s3
    fminnm s8, s8, s2
    fsub s0, s2, s8
    fmul s0, s0, s1
    fcvtms w9, s0
    str w9, [x19, #SK_DAMAGE]
    b 98f
40: ; set_name
    MDG "target", NV_SIZE
    mov w22, #0
    cbz w0, 41f
    add x0, sp, #NV_SIZE
    CSTR x1, "item_name"
    bl _nbtr_is
    mov w22, w0
41: MDG "name"
    cbz w0, 98f
    CSTR x23, "minecraft:custom_name"
    CSTR x9, "minecraft:item_name"
    cmp w22, #0
    csel x23, x23, x9, eq
    mov x0, x19
    mov x1, x23
    mov x2, #0
    bl Lmopen
    mov x1, sp
    mov x2, x23
    bl Lmtag
    b 97f
45: mov x0, x19
    mov x1, x20
    bl Lmench
    b 98f
50: ; set_potion: the potion of what is in the bottle; its own effects and colour stay
    MDG "id"
    cmp w0, #TAG_STRING
    b.ne 98f
    ldp x0, x9, [sp, #NV_PTR]
    ldr w1, [sp, #NV_COUNT]
    cmp w1, #200
    b.hi 98f
    ADR x2, gc_mdkey
    bl Lipfull
    mov x22, x0
    mov x0, x19
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    mov w23, w0
    mov x0, x19
    CSTR x1, "minecraft:potion_contents"
    mov x2, #0
    bl Lmopen
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    cmp w23, #TAG_COMPOUND
    b.ne 52f
    add x0, sp, #MR_NI
    mov x1, sp
    bl _nbtr_iter
51: add x0, sp, #MR_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 52f
    add x0, sp, #NV_SIZE
    CSTR x1, "potion"
    bl Lmkeyis
    cbnz w0, 51b
    ADR x0, gc_nw
    add x1, sp, #NV_SIZE
    bl Lcopytag
    b 51b
52: ADR x0, gc_nw
    CSTR x1, "potion"
    mov x2, x22
    bl _nbtw_string
    ADR x0, gc_nw
    bl _nbtw_end
    b 97f
55: mov x0, x19
    mov x1, x20
    bl Lmlore
    b 98f
60: ; set_custom_data: CompoundTag.merge into what is there; without anything in it the component goes
    MDG "tag"
    cbz w0, 98f
    cmp w0, #TAG_STRING                      ; SNBT in a string
    b.ne 61f
    mov x0, sp
    bl Lipraw
    ldr w0, [sp, #NV_TYPE]
61: cmp w0, #TAG_COMPOUND
    b.ne 98f
    mov x0, x19
    CSTR x1, "minecraft:custom_data"
    add x2, sp, #NV_SIZE
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.eq 62f
    stp xzr, xzr, [sp, #NV_SIZE + NV_PTR]    ; none
    str wzr, [sp, #NV_SIZE + NV_TYPE]
62: mov x0, sp
    bl Lipkeys
    mov w22, w0
    add x0, sp, #NV_SIZE
    bl Lipkeys
    add w22, w22, w0
    mov x0, x19
    CSTR x1, "minecraft:custom_data"
    mov x2, #0
    bl Lmopen
    cbz w22, 97f
    CSTR x1, "minecraft:custom_data"
    bl _nbtw_begin
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl Lmmerge
    ADR x0, gc_nw
    bl _nbtw_end
    b 97f
65: ; set_components: a patch over the patch; "!id" takes one off
    MDG "components"
    cmp w0, #TAG_COMPOUND
    b.ne 98f
    mov x0, sp
    bl Lfullids
    mov x0, x19
    mov x1, #0
    mov x2, sp
    bl Lmopen
    add x0, sp, #MR_NI
    mov x1, sp
    bl _nbtr_iter
66: add x0, sp, #MR_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 97f
    ldr x0, [sp, #NV_SIZE + NV_KEY]
    ldr w1, [sp, #NV_SIZE + NV_KEYLEN]
    bl Lmkey
    mov x2, x0
    ADR x0, gc_nw
    add x1, sp, #NV_SIZE
    bl Lmtag
    b 66b
70: mov x0, x19
    mov x1, x20
    bl Lmtips
    b 98f
75: ; filtered: one of two modifiers
    MDG "item_filter"
    mov w22, #1
    cbz w0, 76f
    mov x0, x19
    mov x1, sp
    bl Lmfilter
    mov w22, w0
76: CSTR x2, "on_pass"
    CSTR x9, "on_fail"
    cmp w22, #0
    csel x2, x2, x9, ne
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cbz w0, 98f
    mov x0, x19
    mov x1, sp
    add w2, w21, #1
    bl Lmrun
    b 98f
80: str wzr, [x19, #SK_COUNT]
    b 98f
85: ; set_item: another item with the same changes
    MDG "item"
    cmp w0, #TAG_STRING
    b.ne 98f
    ldr x0, [sp, #NV_PTR]
    ldr w1, [sp, #NV_COUNT]
    cmp w1, #200
    b.hi 98f
    ADR x2, gc_mdkey
    bl Lipfull
    bl _item_find
    tbz w0, #31, 86f
    CSTR x0, "there is no item %s"
    ADR x1, gc_mdkey
    bl Lipno
86: str w0, [x19, #SK_ITEM]
    b 98f
90: ; furnace_smelt: what a furnace makes of each piece
    mov w0, #RT_SMELTING
    mov x1, x19
    bl _recipe_cook
    tbnz w0, #31, 98f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x1, sp
    bl _recipe_result
    cbz w0, 98f
    ldr w9, [sp, #SK_COUNT]
    ldr w22, [x19, #SK_COUNT]
    mul w22, w22, w9
    mov x0, x19
    mov x1, sp
    bl _item_move
    str w22, [x19, #SK_COUNT]
    b 98f
95: mov x0, x19
    mov x1, x20
    bl Lmewith
    b 98f
96: mov x0, x19
    mov x1, x20
    bl Lmerand
    b 98f
97: mov x0, x19
    bl Lmdone
98: ldp w9, w10, [x19, #SK_ITEM]             ; none left: nothing more happens to it
    cbz w9, 99f
    cmp w10, #0
    b.gt 99f
    mov x0, x19
    bl _item_clear
99: LEAVE

; Lmopen(const SK*, x1 component or 0, x2 const NV *patch or 0) -> x0 gc_nw: a compound with the stack's components, without that one
; and without those the patch names, whether they are set or taken off there
Lmopen:
    ENTER NV_SIZE*3+NI_SIZE*2+NW_SIZE
.set MO_C, NV_SIZE
.set MO_P, NV_SIZE*2
.set MO_NI, NV_SIZE*3
.set MO_NI2, MO_NI + NI_SIZE
.set MO_NW, MO_NI2 + NI_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lnwopen
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #MO_NW
    bl _nbtw_init
    add x0, sp, #MO_NW
    CSTR x1, ""
    mov x2, x19
    bl _item_nbt_write
    mov x0, sp
    add x9, sp, #MO_NW
    ldp x1, x2, [x9, #NW_BUF]
    bl _nbtr_root
    add x0, sp, #MO_C
    mov x1, sp
    CSTR x2, "components"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #MO_NI
    add x1, sp, #MO_C
    bl _nbtr_iter
1:  add x0, sp, #MO_NI
    add x1, sp, #MO_C
    bl _nbtr_next
    cbz w0, 9f
    ldr x22, [sp, #MO_C + NV_KEY]
    ldr w23, [sp, #MO_C + NV_KEYLEN]
    mov x0, x22
    mov w1, w23
    bl Lmbare
    mov x22, x0
    mov w23, w1
    cbz x20, 2f
    mov x0, x20
    bl _strlen
    mov w3, w0
    mov x2, x20
    mov x0, x22
    mov w1, w23
    bl Lipids
    cbnz w0, 1b
2:  cbz x21, 4f
    add x0, sp, #MO_NI2
    mov x1, x21
    bl _nbtr_iter
3:  add x0, sp, #MO_NI2
    add x1, sp, #MO_P
    bl _nbtr_next
    cbz w0, 4f
    ldr x0, [sp, #MO_P + NV_KEY]
    ldr w1, [sp, #MO_P + NV_KEYLEN]
    bl Lmbare
    mov x2, x22
    mov w3, w23
    bl Lipids
    cbz w0, 3b
    b 1b
4:  ADR x0, gc_nw
    add x1, sp, #MO_C
    bl Lcopytag
    b 1b
9:  add x0, sp, #MO_NW
    bl _nbtw_free
    ADR x0, gc_nw
    LEAVE
; Lmdone(SK*): what stands in gc_nw is what the stack has. The number of pieces stays
Lmdone:
    ENTER NV_SIZE
    mov x19, x0
    ADR x0, gc_nw
    bl _nbtw_end
    mov x0, sp
    bl Lnwroot
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    LEAVE
; Lmbare(x0 key, w1 bytes) -> the same without a "!" before it. Leaf
Lmbare:
    cbz w1, 1f
    ldrb w9, [x0]
    cmp w9, #'!'
    cinc x0, x0, eq
    b.ne 1f
    sub w1, w1, #1
1:  ret
; Lmkey(x0 key, w1 bytes) -> x0 the same in full, "!minecraft:id" or "minecraft:id", in gc_mdkey
Lmkey:
    ENTER
    mov x19, x0
    mov w20, w1
    cmp w1, #200
    b.hi 8f
    bl Lmbare
    ADR x21, gc_mdkey
    cmp w1, w20
    b.eq 1f
    mov w9, #'!'
    strb w9, [x21], #1
1:  mov x2, x21
    bl Lipfull
    ADR x0, gc_mdkey
    LEAVE
8:  ABORT "these item components cannot be read"
; Lmtag(NW*, const NV*, cstr key): the value under another name. Of something that had one itself
Lmtag:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x21
    bl _strlen
    mov w22, w0
    ldr w9, [x20, #NV_TYPE]
    strb w9, [sp]
    lsr w9, w22, #8
    strb w9, [sp, #1]
    strb w22, [sp, #2]
    mov x0, x19
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    mov x0, x19
    mov x1, x21
    mov x2, x22
    bl _nbtw_raw
    ldr x1, [x20, #NV_KEY]
    ldr w9, [x20, #NV_KEYLEN]
    add x1, x1, x9
    ldr x2, [x20, #NV_END]
    sub x2, x2, x1
    mov x0, x19
    bl _nbtw_raw
    LEAVE
; Lmkeyis(const NV*, cstr) -> w0 1 when that is its name
Lmkeyis:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    bl _strlen
    ldr w9, [x19, #NV_KEYLEN]
    cmp w0, w9
    b.ne 8f
    mov x2, x0
    ldr x0, [x19, #NV_KEY]
    mov x1, x20
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
; Lmfind(NV *out, const NV *compound, x2 key, w3 bytes) -> w0 the type of the entry with exactly this name, or 0
Lmfind:
    ENTER NI_SIZE
    mov x19, x0
    mov x20, x2
    mov w21, w3
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    mov x1, x19
    bl _nbtr_next
    mov w22, w0
    cbz w0, 9f
    ldr w9, [x19, #NV_KEYLEN]
    cmp w9, w21
    b.ne 1b
    ldr x0, [x19, #NV_KEY]
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cbnz w0, 1b
9:  mov w0, w22
    LEAVE
; Lmmerge(const NV *old, const NV *new): the entries of both into gc_nw. Compounds that both have are merged, else the new one counts
Lmmerge:
    ENTER NV_SIZE*2+NI_SIZE+16
.set MM_NI, NV_SIZE*2
    mov x19, x0
    mov x20, x1
    add x0, sp, #MM_NI
    mov x1, x19
    bl _nbtr_iter
1:  add x0, sp, #MM_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 4f
    mov w21, w0
    add x0, sp, #NV_SIZE
    mov x1, x20
    ldr x2, [sp, #NV_KEY]
    ldr w3, [sp, #NV_KEYLEN]
    bl Lmfind
    cbz w0, 3f
    cmp w0, #TAG_COMPOUND
    ccmp w21, #TAG_COMPOUND, #0, eq
    b.ne 2f
    ADR x0, gc_nw                            ; the head of the old one: type, length, name
    ldr x9, [sp, #NV_KEY]
    ldr w10, [sp, #NV_KEYLEN]
    sub x1, x9, #3
    add x2, x10, #3
    bl _nbtw_raw
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl Lmmerge
    ADR x0, gc_nw
    bl _nbtw_end
    b 1b
2:  ADR x0, gc_nw
    add x1, sp, #NV_SIZE
    bl Lcopytag
    b 1b
3:  ADR x0, gc_nw
    mov x1, sp
    bl Lcopytag
    b 1b
4:  add x0, sp, #MM_NI                       ; and what only the new one has
    mov x1, x20
    bl _nbtr_iter
5:  add x0, sp, #MM_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, x19
    ldr x2, [sp, #NV_KEY]
    ldr w3, [sp, #NV_KEYLEN]
    bl Lmfind
    cbnz w0, 5b
    ADR x0, gc_nw
    mov x1, sp
    bl Lcopytag
    b 5b
9:  LEAVE

; Lmint(const NV*) -> w0: a whole number or what gives one. int_provider_with of horizon-items/src/items.rs: constant, uniform (both
; ends count) and binomial
Lmint:
    ENTER NV_SIZE
    mov x20, x0
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    bl Lipint
    cbz w1, 8f
    LEAVE
1:  mov x0, x20
    bl Lmtype
    MDT constant, 2f
    MDT uniform, 3f
    MDT binomial, 4f
    b 8f
2:  MDG "value"
    cbz w0, 8f
    mov x0, sp
    bl Lmint
    LEAVE
3:  MDG "min"
    cbz w0, 8f
    mov x0, sp
    bl Lmint
    mov w21, w0
    MDG "max"
    cbz w0, 8f
    mov x0, sp
    bl Lmint
    subs w1, w0, w21
    mov w0, w21
    b.le 31f
    add w1, w1, #1
    cmp w1, #0
    b.le 8f
    ADR x0, gc_mdlr
    bl _lr_bound
    add w0, w0, w21
31: LEAVE
4:  MDG "n"
    cbz w0, 8f
    mov x0, sp
    bl Lmint
    mov w21, w0
    MDG "p"
    cbz w0, 8f
    mov x0, sp
    bl Lmflt
    fmov s8, s0
    mov w22, #0
5:  subs w21, w21, #1
    b.lt 6f
    ADR x0, gc_mdlr
    bl _lr_float
    fcmp s0, s8
    cinc w22, w22, mi
    b 5b
6:  mov w0, w22
    LEAVE
8:  ABORT "this way to give a number is not here yet"
; Lmflt(const NV*) -> s0: a number, {min, max}, or a constant or uniform one
Lmflt:
    ENTER NV_SIZE
    mov x20, x0
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    sub w9, w9, #TAG_BYTE
    cmp w9, #TAG_DOUBLE - TAG_BYTE
    b.hi 8f
    bl _nbtr_num
    fcvt s0, d0
    LEAVE
1:  bl Lmtype
    MDT constant, 2f
    MDT uniform, 3f
    MDT "", 3f
    b 8f
2:  MDG "value"
    cbz w0, 8f
    mov x0, sp
    bl Lmflt
    LEAVE
3:  MDG "min"
    cbz w0, 8f
    mov x0, sp
    bl Lmflt
    fmov s8, s0
    MDG "max"
    cbz w0, 8f
    mov x0, sp
    bl Lmflt
    fmov s9, s0
    ADR x0, gc_mdlr
    bl _lr_float
    fsub s1, s9, s8
    fmul s0, s0, s1
    fadd s0, s0, s8
    LEAVE
8:  ABORT "this way to give a number is not here yet"

; Lmcond(const NV *condition, w1 depth) -> w0 1: random_chance, inverted, all_of and any_of; a list wants all
Lmcond:
    ENTER NV_SIZE*2+NI_SIZE
    mov x20, x0
    mov w21, w1
    mov w22, #0                              ; 1 = one is enough
    cmp w21, #MD_DEEP
    b.hi 8f
    ldr w9, [x20, #NV_TYPE]
    mov x1, x20
    cmp w9, #TAG_LIST
    b.eq 3f
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x0, x20
    bl Lmtype
    MDT random_chance, 1f
    MDT inverted, 2f
    MDT all_of, 31f
    mov w22, #1
    MDT any_of, 31f
8:  CSTR x0, "the condition %s is not here yet"
    ADR x1, gc_mdid
    bl Lipno
1:  MDG "chance"
    cbz w0, 8b
    mov x0, sp
    bl Lmflt
    fmov s8, s0
    ADR x0, gc_mdlr
    bl _lr_float
    fcmp s0, s8
    cset w0, mi
    LEAVE
2:  MDG "term"
    cbz w0, 8b
    mov x0, sp
    add w1, w21, #1
    bl Lmcond
    eor w0, w0, #1
    LEAVE
31: MDG "terms"
    cbz w0, 8b
    mov x1, sp
3:  add x0, sp, #NV_SIZE*2
    bl _nbtr_iter
4:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 5f
    add x0, sp, #NV_SIZE
    add w1, w21, #1
    bl Lmcond
    cmp w0, w22
    b.ne 4b
    LEAVE                                    ; one that does not hold, or the one that is enough
5:  eor w0, w22, #1
    LEAVE

.set MP_MAX, 128                             ; enchantments in a pool
.set MP_BYTES, 4 + 4*MP_MAX + 12          ; whole 16 bytes
; Lmepool(const NV *modifier, u32 out[1 + MP_MAX]): how many and which `options` means: a "#tag", a name, a list of names,
; without it all there are. enchant_pool of items.rs
Lmepool:
    ENTER NV_SIZE*2+NI_SIZE+272
.set MP_NI, NV_SIZE*2
.set MP_S, MP_NI+NI_SIZE
    mov x20, x0
    mov x21, x1
    str wzr, [x21]
    MDG "options"
    cmp w0, #TAG_LIST
    b.eq 5f
    cmp w0, #TAG_STRING
    b.eq 3f
    mov w22, #-1                             ; all, or those of a tag
1:  mov w23, #0
2:  mov w0, w23
    bl Lenchname
    cbz x0, 9f
    tbnz w22, #31, 21f
    mov w0, w22
    mov w1, w23
    bl _tag_has
    cbz w0, 22f
21: mov w0, w23
    bl 8f
22: add w23, w23, #1
    b 2b
3:  ldr x0, [sp, #NV_PTR]
    ldr w1, [sp, #NV_COUNT]
    ldrb w9, [x0]
    cmp w9, #'#'
    b.ne 6f
    add x0, x0, #1
    sub w1, w1, #1
    cmp w1, #200
    b.hi 9f
    add x2, sp, #MP_S
    bl Lipfull
    mov x1, x0
    mov w0, #6                               ; TG_REG: enchantment
    bl _tag_find
    mov w22, w0
    tbz w0, #31, 1b
9:  LEAVE
5:  add x0, sp, #MP_NI
    mov x1, sp
    bl _nbtr_iter
51: add x0, sp, #MP_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9b
    cmp w0, #TAG_STRING
    b.ne 51b
    ldr x0, [sp, #NV_SIZE+NV_PTR]
    ldr w1, [sp, #NV_SIZE+NV_COUNT]
    bl 7f
    b 51b
6:  bl 7f
    LEAVE
7:  cmp w1, #200                             ; (x0, w1 a name): one more
    b.hi 71f
    mov x24, x30
    add x2, sp, #MP_S
    bl Lipfull
    bl _ench_find
    mov x30, x24
    tbz w0, #31, 8f
71: ret
8:  ldr w9, [x21]                            ; (w0 its number)
    cmp w9, #MP_MAX
    b.hs 81f
    add w9, w9, #1
    str w9, [x21]
    str w0, [x21, w9, uxtw #2]
81: ret

; Lmeput(SK*, const {u32, i32} *list, w2 n): puts them on, each at least at its level. A book becomes one enchanted book, also
; when none was picked
Lmeput:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    CSTR x0, "minecraft:book"
    bl _item_find
    ldr w9, [x19, #SK_ITEM]
    cmp w9, w0
    b.ne 1f
    mov w9, #1
    str w9, [x19, #SK_COUNT]
    CSTR x0, "minecraft:enchanted_book"
    bl _item_find
    str w0, [x19, #SK_ITEM]
1:  cbz w21, 2f
    mov x0, x19
    mov x1, x20
    mov w2, w21
    bl _work_ench_apply
2:  LEAVE

; Lmewith(SK*, const NV *modifier): enchant_with_levels, as the table does it for `levels`
Lmewith:
    ENTER MP_BYTES + 64*8 + NV_SIZE
.set MW_LIST, NV_SIZE
.set MW_POOL, MW_LIST + 64*8
    mov x19, x0
    mov x20, x1
    MDG "levels"
    mov w21, #0
    cbz w0, 1f
    mov x0, sp
    bl Lmint
    mov w21, w0
1:  mov x0, x20
    add x1, sp, #MW_POOL
    bl Lmepool
    add x0, sp, #MW_LIST
    ldr w1, [x19, #SK_ITEM]
    mov w2, w21
    add x3, sp, #MW_POOL
    ADR x4, gc_mdlr
    bl _loot_ench_select_lr
    mov w2, w0
    mov x0, x19
    add x1, sp, #MW_LIST
    bl Lmeput
    LEAVE

; Lmerand(SK*, const NV *modifier): enchant_randomly: one of those the item takes, at any of its levels. A book takes all
Lmerand:
    ENTER (MP_BYTES + JV_SIZE + 31) & -16
.set MQ_JV, MP_BYTES
.set MQ_ONE, MP_BYTES + ((JV_SIZE + 7) & -8)
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:book"
    bl _item_find
    ldr w9, [x19, #SK_ITEM]
    cmp w9, w0
    cset w21, eq
    CSTR x1, "only_compatible"
    bl Lmfalse
    orr w21, w21, w0                         ; nobody asks
    mov x0, x20
    mov x1, sp
    bl Lmepool
    ldr w22, [sp]
    cbnz w21, 4f
    mov w23, #0                              ; those it takes move to the front
    mov w24, #0
1:  cmp w23, w22
    b.hs 3f
    add w23, w23, #1
    ldr w25, [sp, w23, uxtw #2]
    mov w0, w25
    bl Lenchname
    mov w1, #1
    CSTR x2, "supported_items"
    add x3, sp, #MQ_JV
    bl Lenchlist
    ldr w1, [x19, #SK_ITEM]
    bl Lenchin
    cbz w0, 1b
    add w24, w24, #1
    str w25, [sp, w24, uxtw #2]
    b 1b
3:  mov w22, w24
4:  cbz w22, 9f                              ; none: it stays as it is
    ADR x0, gc_mdlr
    mov w1, w22
    bl _lr_bound
    add w9, w0, #1
    ldr w25, [sp, w9, uxtw #2]
    mov w0, #SEC_ENCHANTS                    ; n names, then n records of 64 bytes: docs/PARITY-pack.md
    add x1, sp, #MQ_ONE
    bl _pack_sec
    ldr x9, [sp, #MQ_ONE]
    mov x10, #68
    udiv x9, x9, x10
    add x0, x0, x9, lsl #2
    add x0, x0, x25, lsl #6
    ldr w26, [x0, #4]                        ; its highest level
    mov w0, #0
    cmp w26, #1
    b.le 5f                                  ; Mth.nextInt draws nothing for one level
    ADR x0, gc_mdlr
    mov w1, w26
    bl _lr_bound
5:  add w0, w0, #1
    add x1, sp, #MQ_ONE
    stp w25, w0, [x1]
    mov x0, x19
    mov w2, #1
    bl Lmeput
9:  LEAVE

; Lmench(SK*, const NV *modifier): set_enchantments. A book becomes an enchanted one; a level is within 0 and 255, 0 takes it off
.set ME_MAX, 128
.set ME_LV, NV_SIZE*3+NI_SIZE
Lmench:
    ENTER ME_LV + ME_MAX*4
.set ME_NI, NV_SIZE*3
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:book"
    bl _item_find
    mov w21, w0
    CSTR x0, "minecraft:enchanted_book"
    bl _item_find
    ldr w9, [x19, #SK_ITEM]
    cmp w9, w21
    b.ne 1f
    mov w9, w0
    str w9, [x19, #SK_ITEM]
1:  CSTR x22, "!minecraft:enchantments"
    CSTR x10, "!minecraft:stored_enchantments"
    cmp w9, w0
    csel x22, x22, x10, ne
    mov x0, x19
    mov x1, x22
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 9f                              ; taken off: nobody asks the numbers
    add x22, x22, #1
    CSTR x1, "add"
    bl Lmtrue
    mov w23, w0
    MDG "enchantments", NV_SIZE*2
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    ; each number once, in their order
    mov w24, #0
    add x0, sp, #ME_NI
    add x1, sp, #NV_SIZE*2
    bl _nbtr_iter
2:  add x0, sp, #ME_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 3f
    cmp w24, #ME_MAX
    b.hs 8f
    mov x0, sp
    bl Lmint
    add x9, sp, #ME_LV
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    b 2b
3:  mov x0, x19
    mov x1, x22
    mov x2, #0
    bl Lmopen
    mov x1, x22
    bl _nbtw_begin
    ; what is on it: changed or as it was
    mov x0, x19
    mov x1, x22
    mov x2, sp
    bl _item_comp_get
    mov w25, w0
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #ME_NI
    mov x1, sp
    bl _nbtr_iter
4:  add x0, sp, #ME_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 5f
    add x0, sp, #NV_SIZE
    bl Lipint
    mov w26, w0
    add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl Lmenum
    tbnz w0, #31, 41f
    add x9, sp, #ME_LV
    ldr w10, [x9, w0, uxtw #2]
    add w26, w26, w10
    cmp w23, #0
    csel w26, w26, w10, ne
41: add x0, sp, #NV_SIZE
    mov w1, w26
    bl Lmenput
    b 4b
5:  ; what is new
    mov w24, #0
    add x0, sp, #ME_NI
    add x1, sp, #NV_SIZE*2
    bl _nbtr_iter
6:  add x0, sp, #ME_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 7f
    add x9, sp, #ME_LV
    ldr w26, [x9, w24, uxtw #2]
    add w24, w24, #1
    cmp w25, #TAG_COMPOUND
    b.ne 61f
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl Lmenum
    tbz w0, #31, 6b
61: add x0, sp, #NV_SIZE
    mov w1, w26
    bl Lmenput
    b 6b
7:  ADR x0, gc_nw
    bl _nbtw_end
    mov x0, x19
    bl Lmdone
9:  LEAVE
8:  ABORT "too many enchantments"
; Lmenum(const NV *map, const NV *entry) -> w0 the number of the map's entry with the same id, or -1
Lmenum:
    ENTER NV_SIZE+NI_SIZE
    mov x20, x1
    mov x1, x0
    mov w21, #0
    add x0, sp, #NV_SIZE
    bl _nbtr_iter
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 8f
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    ldr x2, [x20, #NV_KEY]
    ldr w3, [x20, #NV_KEYLEN]
    bl Lipids
    cbnz w0, 7f
    add w21, w21, #1
    b 1b
7:  mov w0, w21
    LEAVE
8:  mov w0, #-1
    LEAVE
; Lmenput(const NV *entry, w1 level): its id in full with that level into gc_nw, nothing for 0 and below
Lmenput:
    ENTER
    cmp w1, #0
    b.le 9f
    mov w9, #255
    cmp w1, w9
    csel w19, w1, w9, lt
    ldr w1, [x0, #NV_KEYLEN]
    ldr x0, [x0, #NV_KEY]
    bl Lmkey
    mov x1, x0
    ADR x0, gc_nw
    mov w2, w19
    bl _nbtw_int
9:  LEAVE

; Lmlore(SK*, const NV *modifier): set_lore. list_operation: append, insert, replace_section, replace_all. What does not fit into 256
; lines or begins behind the end changes nothing
.set ML_NEW, NV_SIZE
.set ML_OLD, NV_SIZE*2
Lmlore:
    ENTER NV_SIZE*3
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [sp, #ML_NEW + NV_PTR]
    stp xzr, xzr, [sp, #ML_NEW + NV_TYPE]
    stp xzr, xzr, [sp, #ML_OLD + NV_PTR]
    stp xzr, xzr, [sp, #ML_OLD + NV_TYPE]
    mov x0, x19
    CSTR x1, "minecraft:lore"
    add x2, sp, #ML_OLD
    bl _item_comp_get
    mov w22, #0                              ; lines there are
    cmp w0, #TAG_LIST
    b.ne 1f
    ldr w22, [sp, #ML_OLD + NV_COUNT]
1:  MDG "lore", ML_NEW
    mov w23, #0                              ; new ones
    cmp w0, #TAG_LIST
    b.ne 2f
    ldr w23, [sp, #ML_NEW + NV_COUNT]
2:  mov w24, #0                              ; offset
    MDG "offset"
    cbz w0, 3f
    mov x0, sp
    bl Lipint
    cmp w0, #0
    csel w24, w0, wzr, gt
3:  MDG "mode"
    ; w24 old lines before the new ones, w25 the first old line after them
    mov x0, sp
    CSTR x1, "replace_all"
    bl _nbtr_is
    cbnz w0, 4f
    mov x0, sp
    CSTR x1, "insert"
    bl _nbtr_is
    cbnz w0, 5f
    mov x0, sp
    CSTR x1, "replace_section"
    bl _nbtr_is
    cbnz w0, 6f
    mov w24, w22                             ; append
    mov w25, w22
    b 7f
4:  mov w24, #0
    mov w25, w22
    mov w9, #MD_LORE
    cmp w23, w9
    csel w23, w23, w9, lt
    b 7f
5:  cmp w24, w22
    b.gt 9f
    mov w25, w24
    b 7f
6:  cmp w24, w22
    b.gt 9f
    mov w26, w23
    MDG "size"
    cbz w0, 61f
    mov x0, sp
    bl Lipint
    cmp w0, #0
    csel w26, w0, wzr, gt
61: adds w25, w24, w26
    csel w25, w22, w25, vs
    cmp w25, w22
    csel w25, w25, w22, lt
7:  sub w9, w22, w25
    add w26, w24, w23
    add w26, w26, w9                         ; lines it gets
    cmp w26, #MD_LORE
    b.gt 9f
    ; a list has one type: strings, or everything as {text}
    add x0, sp, #ML_OLD
    bl Lmplain
    mov w27, w0
    add x0, sp, #ML_NEW
    bl Lmplain
    and w27, w27, w0
    mov x0, x19
    CSTR x1, "minecraft:lore"
    mov x2, #0
    bl Lmopen
    CSTR x1, "minecraft:lore"
    mov w2, #TAG_COMPOUND
    cmp w27, #0
    mov w9, #TAG_STRING
    csel w2, w2, w9, eq
    mov w3, w26
    bl _nbtw_list
    add x0, sp, #ML_OLD
    mov w1, #0
    mov w2, w24
    mov w3, w27
    bl Lmlines
    add x0, sp, #ML_NEW
    mov w1, #0
    mov w2, w23
    mov w3, w27
    bl Lmlines
    add x0, sp, #ML_OLD
    mov w1, w25
    mov w2, w22
    mov w3, w27
    bl Lmlines
    mov x0, x19
    bl Lmdone
9:  LEAVE
; Lmplain(const NV *list) -> w0 1 when all of it is strings, also when there is nothing
Lmplain:
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 1f
    ldr w9, [x0, #NV_COUNT]
    cbz w9, 1f
    ldr w9, [x0, #NV_ELEM]
    cmp w9, #TAG_STRING
    b.eq 1f
    mov w0, #0
    ret
1:  mov w0, #1
    ret
; Lmlines(const NV *list, w1 first, w2 end, w3 1 = strings): those lines as elements into gc_nw
Lmlines:
    ENTER NV_SIZE+NI_SIZE
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, #0
    mov x1, x0
    add x0, sp, #NV_SIZE
    bl _nbtr_iter
1:  cmp w23, w21
    b.ge 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov w24, w0
    cmp w23, w20
    add w23, w23, #1
    b.lt 1b
    cmp w24, #TAG_COMPOUND
    b.eq 3f
    cmp w24, #TAG_STRING
    b.ne 8f
    cbnz w22, 2f
    ADR x1, gc_mdtext                        ; its length and characters follow
    ADR x0, gc_nw
    mov x2, #7
    bl _nbtw_raw
2:  ADR x0, gc_nw
    ldr x1, [sp, #NV_PTR]
    ldr w2, [sp, #NV_COUNT]
    sub x1, x1, #2
    add x2, x2, #2
    bl _nbtw_raw
    cbnz w22, 1b
    ADR x0, gc_nw
    bl _nbtw_end
    b 1b
3:  ADR x0, gc_nw
    ldp x1, x2, [sp, #NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
    b 1b
9:  LEAVE
8:  ABORT "this lore cannot be read"

; Lmtips(SK*, const NV *modifier): toggle_tooltips: {toggles: {component: shown}} changes tooltip_display.hidden_components
.set MT_OLD, NV_SIZE
.set MT_TOG, NV_SIZE*2
.set MT_HID, NV_SIZE*3
.set MT_NI, NV_SIZE*4
Lmtips:
    ENTER MT_NI+NI_SIZE
    mov x19, x0
    mov x20, x1
    MDG "toggles", MT_TOG
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov x0, x19
    CSTR x1, "minecraft:tooltip_display"
    add x2, sp, #MT_OLD
    bl _item_comp_get
    mov w21, w0
    mov w22, #0                              ; is there a list of hidden ones
    cmp w21, #TAG_COMPOUND
    b.ne 1f
    add x0, sp, #MT_HID
    add x1, sp, #MT_OLD
    CSTR x2, "hidden_components"
    bl _nbtr_get
    mov w22, w0
1:  mov x0, x19
    CSTR x1, "minecraft:tooltip_display"
    mov x2, #0
    bl Lmopen
    CSTR x1, "minecraft:tooltip_display"
    bl _nbtw_begin
    cmp w21, #TAG_COMPOUND
    b.ne 2f
    mov x0, sp
    add x1, sp, #MT_OLD
    CSTR x2, "hide_tooltip"
    bl _nbtr_get
    cbz w0, 2f
    ADR x0, gc_nw
    mov x1, sp
    bl Lcopytag
2:  mov w23, #0                              ; first how many, then the list
    mov w24, #0
3:  cmp w22, #TAG_LIST                       ; those hidden before and not named now
    b.ne 5f
    add x0, sp, #MT_NI
    add x1, sp, #MT_HID
    bl _nbtr_iter
4:  add x0, sp, #MT_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_STRING
    b.ne 4b
    ldr x0, [sp, #NV_PTR]
    ldr w1, [sp, #NV_COUNT]
    str w1, [sp, #NV_KEYLEN]
    str x0, [sp, #NV_KEY]
    add x0, sp, #MT_TOG
    mov x1, sp
    bl Lmenum
    tbz w0, #31, 4b
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    bl Lmhid
    b 4b
5:  add x0, sp, #MT_NI                       ; and those that are to be
    add x1, sp, #MT_TOG
    bl _nbtr_iter
6:  add x0, sp, #MT_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    mov x0, sp
    bl _nbtr_int
    cbnz x0, 6b
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    bl Lmhid
    b 6b
7:  cbnz w24, 8f
    cbz w23, 8f
    mov w24, #1
    ADR x0, gc_nw
    CSTR x1, "hidden_components"
    mov w2, #TAG_STRING
    mov w3, w23
    bl _nbtw_list
    b 3b
8:  ADR x0, gc_nw
    bl _nbtw_end
    mov x0, x19
    bl Lmdone
9:  LEAVE
; Lmhid(x0 id, w1 bytes; w24 0 count in w23, 1 write it): the id is hidden
Lmhid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cbnz w24, 1f
    add w23, w23, #1
    b 9f
1:  bl Lmkey
    bl _strlen
    str x0, [sp, #16]
    rev16 w9, w0
    strh w9, [sp, #24]
    ADR x0, gc_nw
    add x1, sp, #24
    mov x2, #2
    bl _nbtw_raw
    ADR x0, gc_nw
    ADR x1, gc_mdkey
    ldr x2, [sp, #16]
    bl _nbtw_raw
9:  ldp x29, x30, [sp], #32
    ret

; Lmfilter(const SK*, const NV *predicate) -> w0 1: ItemPredicate {items, count, components, predicates}
Lmfilter:
    ENTER NV_SIZE*3+NI_SIZE
.set MF_NI, NV_SIZE*3
    mov x19, x0
    mov x20, x1
    MDG "items"
    cbz w0, 1f
    mov x0, sp
    ldr w1, [x19, #SK_ITEM]
    bl Lmitems
    cbz w0, 8f
1:  MDG "count"
    cbz w0, 2f
    mov x0, sp
    ldr w1, [x19, #SK_COUNT]
    bl Lipbounds
    cbz w0, 8f
2:  MDG "components", NV_SIZE*2              ; exactly these
    mov w21, #0
    cbnz w0, 4f
3:  mov w21, #1                              ; those that hold
    MDG "predicates", NV_SIZE*2
    cbz w0, 7f
4:  add x0, sp, #MF_NI
    add x1, sp, #NV_SIZE*2
    bl _nbtr_iter
5:  add x0, sp, #MF_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 6f
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    cmp w1, #200
    b.hi 8f
    ADR x2, gc_ipid
    bl Lipfull
    mov x1, x0
    mov x0, x19
    add x2, sp, #NV_SIZE
    bl Lipcomp
    cbnz w21, 51f
    tbnz w0, #31, 52f
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl Lipsame
    cbz w0, 8f
    b 5b
51: mov w2, w0
    mov x0, x19
    mov x1, sp
    bl Lipsub
    cbz w0, 8f
    b 5b
52: CSTR x0, "this game does not know yet what %s of this item is"
    ADR x1, gc_ipid
    bl Lipno
6:  cbz w21, 3b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; Lmitems(const NV *set: "#tag", "id" or a list of ids, w1 item) -> w0 1: HolderSet.contains
Lmitems:
    ENTER NV_SIZE+NI_SIZE+272
    mov x19, x0
    mov w20, w1
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 3f
    cmp w9, #TAG_STRING
    b.ne 8f
    ldr x0, [x19, #NV_PTR]
    ldr w1, [x19, #NV_COUNT]
    sub w9, w1, #1
    cmp w9, #200
    b.hs 8f
    ldrb w9, [x0]
    add x2, sp, #NV_SIZE+NI_SIZE
    cmp w9, #'#'
    b.eq 1f
    bl Lipfull
    bl _item_find
    cmp w0, w20
    cset w0, eq
    LEAVE
1:  add x0, x0, #1
    sub w1, w1, #1
    bl Lipfull
    mov x1, x0
    mov w0, #MD_TGITEM
    bl _tag_find
    tbnz w0, #31, 8f
    mov w1, w20
    bl _tag_has
    LEAVE
3:  add x0, sp, #NV_SIZE
    mov x1, x19
    bl _nbtr_iter
4:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, sp
    mov w1, w20
    bl Lmitems
    cbz w0, 4b
9:  LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- item tests

; the tests of an item predicate behind the item: "[a,b|!c,d=value,e~{...}]". item_predicate.rs stack_matches_in. All parts between
; commas have to hold, of those between bars one. What is not known here says so instead of not matching
.set IP_CAP, 4096
.zerofill __DATA,__bss,gc_iptext,IP_CAP,3
.zerofill __DATA,__bss,gc_ipid,256,3
.zerofill __DATA,__bss,gc_ipnw,NW_SIZE,3     ; the value of a test
.zerofill __DATA,__bss,gc_ipnw2,NW_SIZE,3    ; a component an item has by itself
.macro PSS text
    .section __TEXT,__cstring,cstring_literals
Lps\@: .asciz "\text"
    .section __DATA,__const
    .quad Lps\@
.endm
.section __DATA,__const
.p2align 3
; components some items have by themselves and the pack does not say which: exported items.json
gc_ipsome:
    PSS "minecraft:attack_range"
    PSS "minecraft:banner_patterns"
    PSS "minecraft:bees"
    PSS "minecraft:block_state"
    PSS "minecraft:block_transformer"
    PSS "minecraft:blocks_attacks"
    PSS "minecraft:brewing_fuel"
    PSS "minecraft:bucket_entity_data"
    PSS "minecraft:bundle_contents"
    PSS "minecraft:charged_projectiles"
    PSS "minecraft:chicken/variant"
    PSS "minecraft:compostable"
    PSS "minecraft:consumable"
    PSS "minecraft:container"
    PSS "minecraft:cushion/color"
    PSS "minecraft:damage_resistant"
    PSS "minecraft:damage_type"
    PSS "minecraft:death_protection"
    PSS "minecraft:debug_stick_state"
    PSS "minecraft:dye"
    PSS "minecraft:enchantment_glint_override"
    PSS "minecraft:entity_data"
    PSS "minecraft:fireworks"
    PSS "minecraft:glider"
    PSS "minecraft:instrument"
    PSS "minecraft:jukebox_playable"
    PSS "minecraft:kinetic_weapon"
    PSS "minecraft:map_decorations"
    PSS "minecraft:minimum_attack_charge"
    PSS "minecraft:mob_visibility"
    PSS "minecraft:ominous_bottle_amplifier"
    PSS "minecraft:piercing_weapon"
    PSS "minecraft:pot_decorations"
    PSS "minecraft:potion_contents"
    PSS "minecraft:potion_duration_scale"
    PSS "minecraft:provides_banner_patterns"
    PSS "minecraft:provides_pottery_pattern"
    PSS "minecraft:provides_trim_material"
    PSS "minecraft:recipes"
    PSS "minecraft:repairable"
    PSS "minecraft:sign_text_back"
    PSS "minecraft:sign_text_front"
    PSS "minecraft:suspicious_stew_effects"
    PSS "minecraft:use_cooldown"
    PSS "minecraft:use_remainder"
    PSS "minecraft:villager_food"
    PSS "minecraft:weapon"
    PSS "minecraft:writable_book_content"
    .quad 0
; those every item has
gc_ipall:
    PSS "minecraft:attack_animation"
    PSS "minecraft:attribute_modifiers"
    PSS "minecraft:break_sound"
    PSS "minecraft:dispense_behavior"
    PSS "minecraft:enchantments"
    PSS "minecraft:interact_animation"
    PSS "minecraft:item_model"
    PSS "minecraft:item_name"
    PSS "minecraft:lore"
    PSS "minecraft:max_stack_size"
    PSS "minecraft:rarity"
    PSS "minecraft:repair_cost"
    PSS "minecraft:tooltip_display"
    PSS "minecraft:use_effects"
    .quad 0
; predicate types with rules of their own that are not here
gc_ipown:
    PSS "minecraft:potion_contents"
    PSS "minecraft:container"
    PSS "minecraft:bundle_contents"
    PSS "minecraft:firework_explosion"
    PSS "minecraft:fireworks"
    PSS "minecraft:writable_book_content"
    PSS "minecraft:written_book_content"
    PSS "minecraft:attribute_modifiers"
    PSS "minecraft:trim"
    PSS "minecraft:jukebox_playable"
    PSS "minecraft:villager/variant"
    .quad 0
gc_iprar:
    PSS "common"
    PSS "uncommon"
    PSS "rare"
    PSS "epic"
.text
.zerofill __DATA,__bss,gc_ipabort,256,3
; Lipno(x0 text with one %s, x1 id): ends the command with that text
Lipno:
    str x1, [sp, #-16]!
    mov x2, x0
    ADR x0, gc_ipabort
    mov x1, #256
    bl _snprintf
    LDX 0, gc_cx
    ADR x1, gc_ipabort
    b _cmd_abort

; Lipends(x0 text, w1 stop) -> x0 where the text ends or the next stop is, outside of quotes and brackets. Leaf
Lipends:
    mov w9, #0                               ; depth
    mov w10, #0                              ; the open quote
1:  ldrb w11, [x0]
    cbz w11, 9f
    cbz w10, 2f
    cmp w11, #'\\'
    b.ne 11f
    ldrb w12, [x0, #1]
    cbz w12, 8f
    add x0, x0, #1
    b 8f
11: cmp w11, w10
    csel w10, wzr, w10, eq
    b 8f
2:  cbnz w9, 3f
    cmp w11, w1
    b.eq 9f
3:  cmp w11, #'"'
    mov w12, #39
    ccmp w11, w12, #4, ne
    csel w10, w11, w10, eq
    cmp w11, #'['
    mov w12, #'{'
    ccmp w11, w12, #4, ne
    cinc w9, w9, eq
    cmp w11, #']'
    mov w12, #'}'
    ccmp w11, w12, #4, ne
    b.ne 8f
    sub w9, w9, #1
8:  add x0, x0, #1
    b 1b
9:  ret
; Liptrim(x0 text) -> x0 without spaces around it. Leaf
Liptrim:
1:  ldrb w9, [x0]
    cmp w9, #' '
    b.ne 2f
    add x0, x0, #1
    b 1b
2:  mov x10, x0
3:  ldrb w9, [x10], #1
    cbnz w9, 3b
    sub x10, x10, #1
4:  cmp x10, x0
    b.ls 5f
    ldrb w9, [x10, #-1]!
    cmp w9, #' '
    b.ne 5f
    strb wzr, [x10]
    b 4b
5:  ret

; Litests(const SK*, cstr tests) -> w0 1 when all of them hold
Litests:
    ENTER
    mov x19, x0
    ADR x20, gc_iptext
    mov x0, x20
    mov x2, #IP_CAP
    bl _strlcpy
    cmp x0, #IP_CAP
    b.lo 1f
    ABORT "these item tests are too long"
1:  mov x0, x20
    bl Liptrim
    ldrb w9, [x0]
    cmp w9, #'['
    b.ne 7f
    add x20, x0, #1
    mov x0, x20
    bl _strlen
    cbz x0, 7f
    add x9, x20, x0
    sturb wzr, [x9, #-1]
2:  mov x0, x20                              ; a part between commas
    mov w1, #','
    bl Lipends
    ldrb w22, [x0]                           ; 0 = the last one
    strb wzr, [x0]
    add x21, x0, #1
    mov x0, x20
    bl Liptrim
    mov x20, x0
    ldrb w9, [x20]
    cbz w9, 5f
3:  mov x0, x20                              ; between bars
    mov w1, #'|'
    bl Lipends
    ldrb w23, [x0]
    strb wzr, [x0]
    add x24, x0, #1
    mov x0, x19
    mov x1, x20
    bl Lipterm
    cbnz w0, 5f
    mov x20, x24
    cbnz w23, 3b
    mov w0, #0
    LEAVE
5:  mov x20, x21
    cbnz w22, 2b
7:  mov w0, #1
    LEAVE

; Lipterm(const SK*, x1 text, may be written to) -> w0 1: id, id=value or id~predicate, with ! before it the other way round
.set IT_V, 0
.set IT_H, NV_SIZE
.set IT_R, NV_SIZE*2
Lipterm:
    ENTER NV_SIZE*3
    mov x19, x0
    mov x0, x1
    bl Liptrim
    mov w25, #0
    ldrb w9, [x0]
    cmp w9, #'!'
    b.ne 1f
    mov w25, #1
    add x0, x0, #1
    bl Liptrim
1:  mov x20, x0
    mov x21, x0
    mov w22, #0                              ; what stands behind the id
2:  ldrb w9, [x21]
    cbz w9, 3f
    cmp w9, #'='
    mov w10, #'~'
    ccmp w9, w10, #4, ne
    b.eq 21f
    add x21, x21, #1
    b 2b
21: mov w22, w9
    strb wzr, [x21], #1
3:  mov x0, x20
    bl Liptrim
    mov x20, x0
    mov w1, #':'
    bl _strchr
    str x20, [sp, #-16]!
    CSTR x2, "minecraft:%s"
    CSTR x9, "%s"
    cmp x0, #0
    csel x2, x2, x9, eq
    ADR x0, gc_ipid
    mov x1, #256
    bl _snprintf
    add sp, sp, #16
    ADR x20, gc_ipid
    CSTR x1, "minecraft:count"
    mov x0, x20
    bl _strcmp
    mov w23, w0                              ; 0 = the count
    cbnz w22, 4f
    cbz w23, 8f                              ; only: is it there
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lipcomp
    cmn w0, #2
    b.eq 91f
    cbnz w0, 8f
    b 7f
4:  mov x0, x21
    bl Liptrim
    mov x21, x0
    ldrb w9, [x0]
    cbnz w9, 41f
    cmp w22, #'~'                            ; an empty ~ asks for nothing
    b.eq 8f
    b 7f
41: ADR x0, gc_ipnw
    mov x1, x21
    add x2, sp, #IT_V
    bl Lipparse
    cbz w0, 9f                               ; not readable: does not hold, and ! does not turn that round
    cbnz w23, 5f
    add x0, sp, #IT_V
    ldr w1, [x19, #SK_COUNT]
    bl Lipbounds
    b 6f
5:  mov x0, x19
    mov x1, x20
    add x2, sp, #IT_H
    bl Lipcomp
    mov w24, w0
    cmp w22, #'~'
    b.eq 51f
    cmn w24, #2                              ; =
    b.eq 91f
    cbz w24, 7f
    tbnz w24, #31, 92f
    CSTR x1, "minecraft:custom_data"
    mov x0, x20
    bl _strcmp
    cbz w0, 52f
    add x0, sp, #IT_V
    add x1, sp, #IT_H
    bl Lipsame
    b 6f
52: add x0, sp, #IT_V                        ; CompoundTag.equals: types too
    bl Lipraw
    add x0, sp, #IT_V
    add x1, sp, #IT_H
    mov w2, #1
    bl Lmatch
    cbz w0, 7f
    add x0, sp, #IT_H
    add x1, sp, #IT_V
    mov w2, #1
    bl Lmatch
    b 6f
51: mov x0, x19
    mov x1, sp
    mov w2, w24
    bl Lipsub
6:  cbnz w0, 8f
7:  mov w0, w25
    LEAVE
8:  eor w0, w25, #1
    LEAVE
9:  mov w0, #0
    LEAVE
91: CSTR x0, "this game does not know yet which items have %s by themselves"
    mov x1, x20
    bl Lipno
92: CSTR x0, "this game does not know yet what %s of this item is"
    mov x1, x20
    bl Lipno

; Lipparse(x0 NW*, x1 text, NV *out) -> w0 1
Lipparse:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _nbtw_free
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    mov x1, x19
    CSTR x2, "v"
    bl _snbt_value
    cbz w0, 9f
    mov x0, x19
    bl _nbtw_end
    mov x0, sp
    ldp x1, x2, [x19, #NW_BUF]
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    CSTR x2, "v"
    bl _nbtr_get
    cmp w0, #0
    cset w0, ne
9:  LEAVE

; Lipraw(NV*): a string with SNBT in it becomes what it says
Lipraw:
    ENTER
    mov x19, x0
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 9f
    ADR x1, gc_text
    mov x2, #8192
    bl _nbtr_str
    tbnz x0, #63, 9f
    ADR x0, gc_ipnw
    ADR x1, gc_text
    mov x2, x19
    bl Lipparse
9:  LEAVE

; Lipint(const NV*) -> w0 its number, w1 1 = it is one
Lipint:
    ldr w9, [x0, #NV_TYPE]
    sub w9, w9, #TAG_BYTE
    cmp w9, #TAG_DOUBLE - TAG_BYTE
    b.hi 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_num
    fcvtzs w0, d0
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w1, #0
    ret

; Lipbounds(const NV *bounds, w1 value) -> w0 1: MinMaxBounds.Ints, a number or {min, max}
Lipbounds:
    ENTER NV_SIZE
    mov x19, x0
    mov w20, w1
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    bl Lipint
    cbz w1, 8f
    cmp w0, w20
    cset w0, eq
    LEAVE
1:  mov w21, #0x80000000
    mov w22, #0x7fffffff
    mov x0, sp
    mov x1, x19
    CSTR x2, "min"
    bl _nbtr_get
    cbz w0, 2f
    mov x0, sp
    bl Lipint
    cbz w1, 8f
    mov w21, w0
2:  mov x0, sp
    mov x1, x19
    CSTR x2, "max"
    bl _nbtr_get
    cbz w0, 3f
    mov x0, sp
    bl Lipint
    cbz w1, 8f
    mov w22, w0
3:  cmp w20, w21
    b.lt 8f
    cmp w20, w22
    cset w0, le
    LEAVE
8:  mov w0, #0
    LEAVE

; Lipin(x0 cstr[] ending with 0, x1 name) -> w0 1
Lipin:
    ENTER
    mov x19, x0
    mov x20, x1
1:  ldr x0, [x19], #8
    cbz x0, 2f
    mov x1, x20
    bl _strcmp
    cbnz w0, 1b
    mov w0, #1
2:  LEAVE

; Lipcomp(const SK*, cstr id, NV *out) -> w0 the type of that component of the stack, its own or the item's; 0 it has none, -1 it
; has one but the pack does not say which, -2 not known
Lipcomp:
    ENTER 176                                ; [sp,#16] text, [sp,#120] the end of an id
    mov x19, x0
    mov x20, x1
    mov x21, x2
    str x20, [sp]
    add x0, sp, #16
    mov x1, #160
    CSTR x2, "!%s"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    mov x2, x21
    bl _item_comp_get
    cbnz w0, 8f                              ; taken off
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl _item_comp_get
    cbnz w0, 9f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    mov x22, x0
    cbz x22, 8f
.macro IPC name, to
    mov x0, x20
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cbz w0, \to
.endm
    IPC damage, 1f
    IPC max_damage, 2f
    IPC max_stack_size, 3f
    IPC repair_cost, 4f
    IPC enchantments, 5f
    IPC lore, 6f
    IPC rarity, 7f
    IPC stored_enchantments, 50f
    mov w23, #-1                             ; there, but not in the pack
    ldrh w9, [x22, #IT_FOOD]
    cbnz w9, 71f
    IPC food, 8f
    b 72f
71: IPC food, 88f
72: ldrh w9, [x22, #IT_TOOL]
    cbnz w9, 73f
    IPC tool, 8f
    b 74f
73: IPC tool, 88f
74: ldrb w9, [x22, #IT_EQSLOT]
    cbnz w9, 75f
    IPC equippable, 8f
    b 76f
75: IPC equippable, 88f
76: ldrh w9, [x22, #IT_ENCHVAL]
    cbnz w9, 77f
    IPC enchantable, 8f
    b 78f
77: IPC enchantable, 88f
78: ldr w9, [x22, #IT_BURN]
    cbnz w9, 79f
    IPC cooking_fuel, 8f
    b 80f
79: IPC cooking_fuel, 88f
80: ADR x0, gc_ipall
    mov x1, x20
    bl Lipin
    cbnz w0, 88f
    ADR x0, gc_ipsome
    mov x1, x20
    bl Lipin
    neg w0, w0, lsl #1
    LEAVE
1:  mov x0, x19                              ; it has a damage when it has a durability
    bl _item_maxdmg
    cbz w0, 8f
    ldr w0, [x19, #SK_DAMAGE]
    b 70f
2:  mov x0, x19
    bl _item_maxdmg
    cbz w0, 8f
    b 70f
3:  mov x0, x19
    bl _item_max
    b 70f
4:  mov w0, #0
70: str x0, [sp]
    add x0, sp, #16
    mov x1, #32
    CSTR x2, "%d"
    bl _snprintf
    add x1, sp, #16
    b 60f
50: ldr w0, [x19, #SK_ITEM]                  ; only the enchanted book
    str w0, [sp]
    CSTR x0, "minecraft:enchanted_book"
    bl _item_find
    ldr w9, [sp]
    cmp w0, w9
    b.ne 8f
5:  CSTR x1, "{}"
    b 60f
6:  CSTR x1, "[]"
    b 60f
7:  ldrb w9, [x22, #IT_RARITY]
    and w9, w9, #3
    ADR x10, gc_iprar
    ldr x1, [x10, w9, uxtw #3]
60: ADR x0, gc_ipnw2
    mov x2, x21
    bl Lipparse
    ldr w0, [x21, #NV_TYPE]
    LEAVE
8:  mov w0, #0
9:  LEAVE
88: mov w0, #-1
    LEAVE

; Lipsame(const NV *want, const NV *have) -> w0 1: the same value as the codec reads it: numbers by what they are worth, ids with or
; without minecraft:, a text alone or as {text}; lists in their order, maps with the same keys
Lipsame:
    ENTER NV_SIZE*2+NI_SIZE*2
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #NV_TYPE]
    ldr w10, [x20, #NV_TYPE]
    cmp w9, #TAG_STRING
    ccmp w10, #TAG_COMPOUND, #0, eq
    b.eq 5f
    cmp w10, #TAG_STRING
    ccmp w9, #TAG_COMPOUND, #0, eq
    b.eq 6f
    sub w11, w9, #TAG_BYTE
    cmp w11, #TAG_DOUBLE - TAG_BYTE
    b.hi 1f
    sub w11, w10, #TAG_BYTE
    cmp w11, #TAG_DOUBLE - TAG_BYTE
    b.hi 8f
    bl _nbtr_num
    fcvt s8, d0
    mov x0, x20
    bl _nbtr_num
    fcvt s0, d0
    fcmp s0, s8
    cset w0, eq
    LEAVE
1:  cmp w9, w10
    b.ne 8f
    cmp w9, #TAG_STRING
    b.eq 4f
    cmp w9, #TAG_COMPOUND
    b.eq 2f
    cmp w9, #TAG_LIST
    b.eq 3f
    mov w2, #1
    bl Lmatch
    LEAVE
2:  mov x0, x19                              ; every key of one in the other, and as many
    bl Lipkeys
    mov w21, w0
    mov x0, x20
    bl Lipkeys
    cmp w0, w21
    b.ne 8f
    add x0, sp, #NV_SIZE*2
    mov x1, x19
    bl _nbtr_iter
21: add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #NV_SIZE*2+NI_SIZE
    mov x1, x20
    bl _nbtr_iter
22: add x0, sp, #NV_SIZE*2+NI_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 8f
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    ldr x2, [sp, #NV_SIZE+NV_KEY]
    ldr w3, [sp, #NV_SIZE+NV_KEYLEN]
    bl Lipids
    cbz w0, 22b
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl Lipsame
    cbnz w0, 21b
    b 8f
3:  ldr w9, [x19, #NV_COUNT]
    ldr w10, [x20, #NV_COUNT]
    cmp w9, w10
    b.ne 8f
    add x0, sp, #NV_SIZE*2
    mov x1, x19
    bl _nbtr_iter
    add x0, sp, #NV_SIZE*2+NI_SIZE
    mov x1, x20
    bl _nbtr_iter
31: add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #NV_SIZE*2+NI_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl Lipsame
    cbnz w0, 31b
    b 8f
4:  ldr x0, [x19, #NV_PTR]
    ldr w1, [x19, #NV_COUNT]
    ldr x2, [x20, #NV_PTR]
    ldr w3, [x20, #NV_COUNT]
    bl Lipids
    LEAVE
5:  mov x9, x19                              ; a text and {text: it}
    mov x19, x20
    mov x20, x9
6:  mov x0, x19
    bl Lipkeys
    cmp w0, #1
    b.ne 8f
    mov x0, sp
    mov x1, x19
    CSTR x2, "text"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x19, sp
    b 4b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; Lipkeys(const NV *map) -> w0 how many entries
Lipkeys:
    ENTER NV_SIZE+NI_SIZE
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
    mov w19, #0
1:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 2f
    add w19, w19, #1
    b 1b
2:  mov w0, w19
    LEAVE
; Lipids(x0 text, w1 bytes, x2 text, w3 bytes) -> w0 1: equal, "minecraft:" in front of either aside
Lipids:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
.irp p, 19, 21
    cmp w20, #10
.if \p == 21
    cmp w22, #10
.endif
    b.lo 1f
    mov x0, x\p
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcmp
    cbnz w0, 1f
    add x\p, x\p, #10
.if \p == 21
    sub w22, w22, #10
.else
    sub w20, w20, #10
.endif
1:
.endr
    cmp w20, w22
    b.ne 8f
    mov x0, x19
    mov x1, x21
    mov w2, w20
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE

; Lipsub(const SK*, x1 NV[2]: the predicate and the component, w2 what Lipcomp said of it) -> w0 1. eval_sub_predicate
Lipsub:
    ENTER NV_SIZE*2+NI_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    add x22, x1, #NV_SIZE
    ADR x23, gc_ipid
.macro IPS name, to
    mov x0, x23
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cbz w0, \to
.endm
    IPS custom_data, 1f
    IPS damage, 2f
    IPS enchantments, 3f
    IPS stored_enchantments, 3f
    ADR x0, gc_ipown
    mov x1, x23
    bl Lipin
    cbz w0, 11f
    CSTR x0, "tests of %s are not here yet"
    mov x1, x23
    bl Lipno
11: cmn w21, #2
    b.ne 12f
    CSTR x0, "this game does not know yet which items have %s by themselves"
    mov x1, x23
    bl Lipno
12: ldr w9, [x20, #NV_TYPE]                  ; ~{}: is it there
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    cmp w21, #0
    cset w0, ne
    LEAVE
1:  mov x0, x20                              ; CustomDataPredicate: without one as if it were empty
    bl Lipraw
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    cbnz w21, 13f
    mov x0, x20
    bl Lipkeys
    cmp w0, #0
    cset w0, eq
    LEAVE
13: mov x0, x20
    mov x1, x22
    mov w2, #0
    bl Lmatch
    LEAVE
2:  ldr w9, [x20, #NV_TYPE]                  ; DamagePredicate
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    cmp w21, #0
    b.le 8f
    mov x0, x22
    bl Lipint
    mov w24, w0
    mov x0, sp
    mov x1, x20
    CSTR x2, "damage"
    bl _nbtr_get
    cbz w0, 21f
    mov x0, sp
    mov w1, w24
    bl Lipbounds
    cbz w0, 8f
21: mov x0, sp
    mov x1, x20
    CSTR x2, "durability"
    bl _nbtr_get
    cbz w0, 7f
    mov x0, x19
    bl _item_maxdmg
    sub w1, w0, w24
    mov x0, sp
    bl Lipbounds
    LEAVE
3:  cmp w21, #0                              ; EnchantmentsPredicate: each entry has to be met by one of them
    b.le 8f
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 8f
    add x0, sp, #NV_SIZE*2
    mov x1, x20
    bl _nbtr_iter
31: add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    mov x1, x22
    bl Lipench
    cbnz w0, 31b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE
; Lipench(const NV *predicate {enchantments, levels}, const NV *map of id and level) -> w0 1
.set IE_SET, 0
.set IE_LEV, NV_SIZE
.set IE_NI, NV_SIZE*2
.set IE_E, IE_NI + NI_SIZE
Lipench:
    ENTER IE_E + NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    mov x1, x19
    CSTR x2, "enchantments"
    bl _nbtr_get
    mov w21, w0
    add x0, sp, #IE_LEV
    mov x1, x19
    CSTR x2, "levels"
    bl _nbtr_get
    mov w22, w0
    add x0, sp, #IE_NI
    mov x1, x20
    bl _nbtr_iter
1:  add x0, sp, #IE_NI
    add x1, sp, #IE_E
    bl _nbtr_next
    cbz w0, 8f
    add x0, sp, #IE_E
    bl Lipint
    cbz w1, 1b
    cmp w0, #0
    b.le 1b
    mov w23, w0
    cbz w21, 2f
    mov x0, sp
    ldr x1, [sp, #IE_E+NV_KEY]
    ldr w2, [sp, #IE_E+NV_KEYLEN]
    bl Lipset
    cbz w0, 1b
2:  cbz w22, 7f
    add x0, sp, #IE_LEV
    mov w1, w23
    bl Lipbounds
    cbz w0, 1b
7:  mov w0, #1
8:  LEAVE
; Lipfull(x0 id, w1 bytes, x2 char[272]) -> x0 the id there, with minecraft: in front when it has no namespace
Lipfull:
    ENTER 16
    mov x19, x2
    stp x1, x0, [sp]
    mov w2, w1
    mov w1, #':'
    bl _memchr
    CSTR x2, "minecraft:%.*s"
    CSTR x9, "%.*s"
    cmp x0, #0
    csel x2, x2, x9, eq
    mov x0, x19
    mov x1, #272
    bl _snprintf
    mov x0, x19
    LEAVE
; Lipset(const NV *set: "#tag", "id" or a list of ids, x1 enchantment id, w2 bytes) -> w0 1: HolderSet.contains
Lipset:
    ENTER NV_SIZE+NI_SIZE+272
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 3f
    cmp w9, #TAG_STRING
    b.ne 8f
    ldr x0, [x19, #NV_PTR]
    ldr w1, [x19, #NV_COUNT]
    cbz w1, 8f
    ldrb w9, [x0]
    cmp w9, #'#'
    b.eq 1f
    mov x2, x20
    mov w3, w21
    bl Lipids
    LEAVE
1:  add x0, x0, #1                           ; a tag
    sub w1, w1, #1
    add x2, sp, #NV_SIZE+NI_SIZE
    bl Lipfull
    mov x1, x0
    mov w0, #6                               ; TG_REG: enchantment
    bl _tag_find
    mov w24, w0
    tbnz w0, #31, 8f
    mov x0, x20
    mov w1, w21
    add x2, sp, #NV_SIZE+NI_SIZE
    bl Lipfull
    bl _ench_find
    tbnz w0, #31, 8f
    mov w1, w0
    mov w0, w24
    bl _tag_has
    LEAVE
3:  add x0, sp, #NV_SIZE
    mov x1, x19
    bl _nbtr_iter
4:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_STRING
    b.ne 4b
    ldr x0, [sp, #NV_PTR]
    ldr w1, [sp, #NV_COUNT]
    mov x2, x20
    mov w3, w21
    bl Lipids
    cbz w0, 4b
    LEAVE
8:  mov w0, #0
    LEAVE

; K_ITEMTEST: the tests S hold for C pieces.. C item, E count, T components
op_itemtest:
    OPENTER SK_SIZE
    ldr x9, [x19, #QA_S]
    mov w23, #1
    cbz x9, 1f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    ldr w1, [x19, #QA_C]
    ldr w2, [x19, #QA_E]
    ldr x3, [x19, #QA_T]
    bl Lstack
    mov x0, sp
    ldr x1, [x19, #QA_S]
    bl Litests
    mov w23, w0
    mov x0, sp
    bl _item_clear
1:  mov w0, w23
    LEAVE

; K_ENCHANT: A enchantment, B level (EnchantCommand): on what is in the main hand
op_enchant:
    OPENTER NV_SIZE*2+NW_SIZE+NI_SIZE+JV_SIZE+136
.set EC_NW, NV_SIZE*2
.set EC_NI, EC_NW+NW_SIZE
.set EC_JV, EC_NI+NI_SIZE
.set EC_S, EC_JV+JV_SIZE
    bl Lent
    mov x25, #0
    cbnz w24, 1f
    cbz x23, 7f
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 7f
1:  ldr w26, [x19, #QA_A]
    ldr w27, [x19, #QA_B]
    mov w9, #98                              ; the main hand, by the same way as /item
    str x9, [x19, #QA_A]
    str xzr, [x19, #QA_B]
str w26, [sp, #EC_S]
    str w27, [sp, #EC_S+4]
    bl Lslot
    ldp w26, w27, [sp, #EC_S]
    str x26, [x19, #QA_A]
    str x27, [x19, #QA_B]
    mov x20, x0
    bl _item_empty
    cbnz w0, 6f
    ldr w9, [x20, #SK_ITEM]
    str x9, [x19, #QA_C]
    ; may it go on that item?
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    mov w0, w26
    bl Lenchname
    cbz x0, 5f
    mov x21, x0                              ; its name
    mov w1, #1
    CSTR x2, "supported_items"
    add x3, sp, #EC_JV
    bl Lenchlist
    ldr w1, [x20, #SK_ITEM]
    bl Lenchin
    cbz w0, 5f
    ; what is on it already must bear with it
    mov x0, x20
    CSTR x1, "minecraft:enchantments"
    mov x2, sp
    bl _item_comp_get
    mov w28, w0
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #EC_NI
    mov x1, sp
    bl _nbtr_iter
2:  add x0, sp, #EC_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 3f
    ldr w2, [sp, #NV_SIZE+NV_KEYLEN]
    cmp w2, #127
    b.hi 2b
    add x0, sp, #EC_S
    strb wzr, [x0, w2, uxtw]
    ldr x1, [sp, #NV_SIZE+NV_KEY]
    bl _memcpy
    add x0, sp, #EC_S
    bl _ench_find
    tbnz w0, #31, 2b
    cmp w0, w26                              ; even the same one: Enchantment.areCompatible
    b.eq 5f
    mov w22, w0
    mov x0, x21
    mov w1, #6
    CSTR x2, "exclusive_set"
    add x3, sp, #EC_JV
    bl Lenchlist
    mov w1, w22
    bl Lenchin
    cbnz w0, 5f
    mov w0, w22
    bl Lenchname
    mov w1, #6
    CSTR x2, "exclusive_set"
    add x3, sp, #EC_JV
    bl Lenchlist
    mov w1, w26
    bl Lenchin
    cbnz w0, 5f
    b 2b
3:  ; the same components with one more enchantment
    add x24, sp, #EC_NW
    mov x0, x24
    bl _nbtw_init
    mov x0, x24
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x24
    mov x1, x20
    CSTR x2, "minecraft:enchantments"
    bl Lcompcopy
    mov x0, x24
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    cmp w28, #TAG_COMPOUND
    b.ne 4f
    add x0, sp, #EC_NI
    mov x1, sp
    bl _nbtr_iter
31: add x0, sp, #EC_NI
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 4f
    mov x0, x24
    add x1, sp, #NV_SIZE
    bl Lcopytag
    b 31b
4:  mov x0, x24
    mov x1, x21
    mov w2, w27
    bl _nbtw_int
    mov x0, x24
    bl _nbtw_end
    mov x0, x24
    bl _nbtw_end
    mov x0, sp
    ldp x1, x2, [x24, #NW_BUF]
    bl _nbtr_root
    mov x0, x20
    mov x1, sp
    bl _item_comp_set
41: mov x0, x24
    bl _nbtw_free
    bl Linvchanged
    RET1
5:  mov x0, #-3
    LEAVE
6:  mov x0, #-2
    LEAVE
7:  mov x0, #-1
    LEAVE
; Lenchname(w0 id) -> x0 "minecraft:sharpness" or 0
Lenchname:
    mov w1, w0
    CSTR x0, "minecraft:enchantment"
    b _reg_name
; Lenchlist(x0 enchantment, w1 registry, x2 key, x3 JV *at the frame): its item or enchantment set -> x0 what Lenchin
; asks: tag index, or 1<<40 for one name in the JV, or -1 for none
Lenchlist:
    ENTER 272
    mov w19, w1
    mov x20, x2
    mov x21, x3
    sub sp, sp, #16
    add x0, x0, #10
    str x0, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "enchantment/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #128
    bl _json_file
    cbz x0, 8f
    ldr x1, [sp, #128]
    mov x2, x20
    mov x3, x21
    bl _json_find
    cmp w0, #1
    b.ne 8f
    mov x0, x21
    mov x1, sp
    mov x2, #128
    bl _json_str
    tbnz w0, #31, 8f                         ; a list of single names: none in the game's own data
    ldrb w9, [sp]
    cmp w9, #'#'
    b.ne 1f
    mov w0, w19
    add x1, sp, #1
    bl _tag_find
    sxtw x0, w0
    LEAVE
1:  mov x0, sp
    cmp w19, #1
    b.ne 2f
    bl _item_find
    b 3f
2:  bl _ench_find
3:  sxtw x0, w0
    orr x0, x0, #1<<40
    LEAVE
8:  mov x0, #-1
    LEAVE
Lenchin:                                     ; (x0 from Lenchlist, w1 id) -> w0 1 when it is in there
    tbnz x0, #63, 1f
    tbnz x0, #40, 2f
    b _tag_has
2:  cmp w0, w1
    cset w0, eq
    ret
1:  mov w0, #0
    ret

; Lcopytag(NW*, const NV*): the named tag once more
Lcopytag:
    ldr x9, [x1, #NV_KEY]                    ; type, length of the key, key and payload stand in one piece
    ldr x10, [x1, #NV_END]
    sub x1, x9, #3
    sub x2, x10, x1
    b _nbtw_raw
; Lcompcopy(NW*, const SK*, cstr but this one): the components of a stack into the open compound
Lcompcopy:
    ENTER NV_SIZE*2+NI_SIZE+NW_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    add x22, sp, #NV_SIZE*2+NI_SIZE
    mov x0, x22
    bl _nbtw_init
    mov x0, x22
    CSTR x1, ""
    mov x2, x20
    bl _item_nbt_write
    add x0, sp, #NV_SIZE
    ldp x1, x2, [x22, #NW_BUF]
    bl _nbtr_root
    mov x0, sp
    add x1, sp, #NV_SIZE
    CSTR x2, "components"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    mov x0, x21
    bl _strlen
    ldr w9, [sp, #NV_SIZE+NV_KEYLEN]
    cmp x0, x9
    b.ne 2f
    mov x2, x0
    mov x0, x21
    ldr x1, [sp, #NV_SIZE+NV_KEY]
    bl _memcmp
    cbz w0, 1b
2:  mov x0, x19
    add x1, sp, #NV_SIZE
    bl Lcopytag
    b 1b
9:  mov x0, x22
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- loot

; K_LOOT: A 0 fish 1 loot 2 kill 3 mine -> how many stacks are kept, S the table; -1 no such table
op_loot:
    OPENTER
    ADR x23, gc_lc
    mov x0, x23
    bl _loot_ctx_init
    str x22, [x23, #LC_LEVEL]
    ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    ldr w25, [x19, #QA_A]
    cbnz w25, 1f
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
1:  stp d0, d1, [x23, #LC_POS]
    str d2, [x23, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [x23, #LC_FLAGS]
    ADR x26, gc_le
    mov x0, x26
    bl _sv_loot_player
    str x26, [x23, #LC_THIS]
    ldr w9, [x19, #QA_B]                     ; the tool
    tbnz w9, #31, 2f
    bl Lkeep
    cbz x0, 8f
    str x0, [x23, #LC_TOOL]
    ldr w1, [x19, #QA_B]
    mov w2, #1
    ldr x3, [x19, #QA_S]
    bl Lstack
2:  LDW 9, gc_nkeep
    STW 9, gc_first
    STW zr, gc_nloot
    cmp w25, #2
    b.eq 3f
    b.hi 4f
    ldr x0, [x19, #QA_T]
    bl _loot_find
    b 5f
3:  ldr x20, [x19, #QA_C]                    ; what that one would leave behind
    tbnz x20, #32, 7f                        ; a player has no table
    bl Lent
    cbz x23, 7f
    mov x27, x23
    ADR x23, gc_lc
    add x0, x26, #LT_ESIZE
    mov x1, x27
    bl _loot_entity
    str x26, [x23, #LC_ATTACKER]
    str x26, [x23, #LC_DIRECT]
    add x9, x26, #LT_ESIZE
    str x9, [x23, #LC_THIS]
    mov w9, #LCF_POS|LCF_PLAYER
    str w9, [x23, #LC_FLAGS]
    LDW 9, gc_dmagic
    str w9, [x23, #LC_DAMAGE]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x27, #EN_TYPE]
    ETREC x9, x0, x9
    ldrh w0, [x9, #ET_LOOT]                  ; one more than its number
    sub w0, w0, #1
    b 5f
4:  bl Lqp
    mov x0, x22
    bl _lvl_get
    str w0, [x23, #LC_STATE]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    mov w20, w9
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ETREC x9, x0, x20
    ldr w0, [x9, #BK_LOOT]                   ; one more than its number
    sub w0, w0, #1
5:  tbnz w0, #31, 7f
    mov w20, w0
    mov w0, #SEC_LOOT
    mov x1, #0
    bl _pack_sec
    add x9, x0, x20, lsl #4
    ldr w0, [x9, #LT_NAME]
    bl _pack_str
    str x0, [x19, #QA_S]
    mov x0, x23
    ADR x1, Lemit
    mov x2, #0
    cmp w25, #3
    b.ne 6f
    bl _loot_block
    b 61f
6:  mov w1, w20
    ADR x2, Lemit
    mov x3, #0
    bl _loot_run
61: tbnz w0, #31, 7f
    LDW 0, gc_nloot
    LEAVE
7:  mov x0, #-1
    LEAVE
8:  ABORT "too many different stacks in one command"
Lemit:                                       ; (ctx, const SK*)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lkeep
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl _item_copy
    LDW 9, gc_nloot
    add w9, w9, #1
    STW 9, gc_nloot
1:  ldp x29, x30, [sp], #32
    ret

; K_LOOTAT: puts the B-th of them somewhere, by A
op_lootat:
    OPENTER SK_SIZE
    ldr w28, [x19, #QA_A]
    ldr w9, [x19, #QA_B]
    mov x27, #0
    LDW 10, gc_nloot
    cmp w9, w10
    b.hs 1f
    LDW 10, gc_first
    add w9, w9, w10
    ADR x27, gc_keep
    ubfiz x9, x9, #5, #32
    add x27, x27, x9
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    cbz x27, 2f
    mov x0, sp
    mov x1, x27
    bl _item_copy
2:  cmp w28, #LO_ENTITY
    b.hs 6f
    cbz x27, 9f
    cmp w28, #LO_SPAWN
    b.eq 4f
    b.hi 5f
    tbz x20, #32, 8f                         ; LO_GIVE: the inventory, else at the feet
    ADR x0, _sv_inv
    mov x1, sp
    bl _inv_add
    mov x0, sp
    bl _item_empty
    cbnz w0, 7f
    mov x0, x22
    mov x1, sp
    mov x2, x21
    mov w3, #0
    bl _item_throw
    b 7f
4:  mov x0, x22
    mov x1, sp
    ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    bl _ent_drop
    b 7f
5:  bl Lqbe                                  ; LO_INSERT: LootCommand.distributeToContainer
    cbz x0, 51f
    mov x25, x0
    bl _be_slots
    mov w20, w0
    cbnz w20, 52f
51: mov x0, sp
    bl _item_clear
    mov x0, #-2
    LEAVE
52: mov x0, sp
    bl _item_max
    mov w21, w0
    ldr w23, [sp, #SK_COUNT]                 ; as many as there were
    add x26, x25, #BE_ITEMS
53: mov x0, x26
    bl _item_empty
    cbz w0, 54f
    mov x0, x26
    mov x1, sp
    mov w2, w21
    bl _item_split
    b 55f
54: mov x0, x26
    mov x1, sp
    bl _item_same
    cbz w0, 55f
    ldr w9, [x26, #SK_COUNT]
    subs w10, w21, w9
    b.le 55f
    ldr w11, [sp, #SK_COUNT]
    cmp w10, w11
    csel w10, w10, w11, lt
    add w9, w9, w10
    str w9, [x26, #SK_COUNT]
    sub w11, w11, w10
    str w11, [sp, #SK_COUNT]
55: ldr w9, [sp, #SK_COUNT]
    cmp w9, #0
    b.le 56f
    add x26, x26, #SK_SIZE
    subs w20, w20, #1
    b.ne 53b
56: ldr w9, [sp, #SK_COUNT]
    cmp w9, w23
    b.eq 8f
    mov w24, #0
    bl Lslotdone
    b 7f
6:  ldr x9, [x19, #QA_C]                     ; into one slot
    str x9, [x19, #QA_A]
    sub w9, w28, #LO_ENTITY
    str x9, [x19, #QA_B]
    bl Lslot
    cbz x0, 62f
    mov x26, x0
    mov x0, sp
    bl Lput
    mov w9, #0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    cbz x27, 61f
    ldp w10, w11, [x27, #SK_ITEM]
    stp x10, x11, [x19, #QA_C]
61: RET1
62: mov x23, x1
    mov x0, sp
    bl _item_clear
    cmp x23, #-2
    csel x0, x23, xzr, eq
    LEAVE
7:  mov x0, sp
    bl _item_clear
    ldp w10, w11, [x27, #SK_ITEM]
    stp x10, x11, [x19, #QA_C]
    RET1
8:  mov x0, sp
    bl _item_clear
9:  RET0

; ---------------------------------------------------------------- particles

; the options of a type: its name, how many there are, then key and PK_* of each in the order they are written in a packet.
; args.rs particle_fields and particle_value_checks; game/items/potions/cloud_particle.rs particle_options
.set PK_STATE, 1                             ; a block state, varint
.set PK_ARGB, 2                              ; a color: a number or a list of 4 or 3 floats
.set PK_RGB, 3
.set PK_RGBOPT, 4                            ; the same, white when it is not given
.set PK_SCALE, 5                             ; float 0.01 to 4
.set PK_FLOAT, 6
.set PK_NONNEG, 7
.set PK_CHANCE, 8                            ; 0 to 1, 0 when it is not given
.set PK_POWER, 9                             ; 1 when it is not given
.set PK_POSINT, 10                           ; 4 bytes, from 1 on
.set PK_POSVAR, 11                           ; the same as varint
.set PK_VAR, 12
.set PK_ITEM, 13
.set PK_VEC3, 14                             ; 3 doubles
.set PK_BLOCKPOS, 15                         ; the position source of a vibration: only a block is allowed
.section __DATA,__const
.p2align 3
.macro PTY name, n, k1=0, t1=0, k2=0, t2=0, k3=0, t3=0
    .quad 90f, \n
.if \n > 0
    .quad 91f, \t1
.endif
.if \n > 1
    .quad 92f, \t2
.endif
.if \n > 2
    .quad 93f, \t3
.endif
.section __TEXT,__cstring,cstring_literals
90: .asciz "minecraft:\name"
.if \n > 0
91: .asciz "\k1"
.endif
.if \n > 1
92: .asciz "\k2"
.endif
.if \n > 2
93: .asciz "\k3"
.endif
.section __DATA,__const
.endm
gc_ptypes:
.irp t, block, block_marker, falling_dust, dust_pillar, block_crumble
    PTY \t, 1, block_state, PK_STATE
.endr
.irp t, entity_effect, tinted_leaves, flash
    PTY \t, 1, color, PK_ARGB
.endr
.irp t, effect, instant_effect
    PTY \t, 2, color, PK_RGBOPT, power, PK_POWER
.endr
.irp t, geyser, geyser_plume
    PTY \t, 1, water_blocks, PK_POSINT
.endr
.irp t, geyser_base, geyser_poof
    PTY \t, 2, water_blocks, PK_POSINT, burst_impulse_base, PK_FLOAT
.endr
    PTY dust, 2, color, PK_RGB, scale, PK_SCALE
    PTY dust_color_transition, 3, from_color, PK_RGB, to_color, PK_RGB, scale, PK_SCALE
    PTY dragon_breath, 1, power, PK_POWER
    PTY sculk_charge, 1, roll, PK_FLOAT
    PTY current_down, 1, radius, PK_NONNEG
    PTY bubble_column_up, 1, pop_chance, PK_CHANCE
    PTY shriek, 1, delay, PK_VAR
    PTY trail, 3, target, PK_VEC3, color, PK_RGB, duration, PK_POSVAR
    PTY item, 1, item, PK_ITEM
    PTY vibration, 2, destination, PK_BLOCKPOS, arrival_in_ticks, PK_VAR
    .quad 0
.zerofill __DATA,__bss,gc_pmsg,512,3
.globl _gc_popt                               ; the last one sent: u64[16], then its options (tests look at it)
.zerofill __DATA,__bss,_gc_popt,256,3
.text

; Lpbad(x0 text, printf arguments from [sp] on): particle.invalidOptions with that reason. Does not return
.macro PBAD text
    CSTR x2, "\text"
    b Lpbad
.endm
Lpbad:
    ADR x0, gc_pmsg
    mov x1, #512
    bl _snprintf
    LDX 28, gc_cx
    CSTR x0, "particle.invalidOptions"
    bl _cx_msg
    ADR x1, gc_pmsg
    bl _cx_arg_s
    b _cx_failm

; into the packet at x21: Lpv32(w0) 4 bytes, Lpvar(w0) a varint. Leaf
Lpv32:
    rev w0, w0
    str w0, [x21], #4
    ret
Lpvar:
1:  lsr w9, w0, #7
    and w10, w0, #127
    orr w11, w10, #128
    cmp w9, #0
    csel w10, w10, w11, eq
    strb w10, [x21], #1
    mov w0, w9
    cbnz w9, 1b
    ret

; Lpnum(const NV*) -> d0; a value that is no number ends the command
Lpnum:
    ldr w9, [x0, #NV_TYPE]
    sub w9, w9, #TAG_BYTE
    cmp w9, #TAG_DOUBLE - TAG_BYTE
    b.hi 1f
    b _nbtr_num
1:  PBAD "Not a number"

; Lplist(const NV*, w1 how many, f64 *out, w3 1 = a color): so many numbers
Lplist:
    ENTER NI_SIZE + NV_SIZE + 16
    mov w19, w1
    mov x20, x2
    mov w21, w3
    mov x22, x0
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 1f
    cmp w9, #TAG_INTS
    b.eq 1f
    cmp w9, #TAG_LONGS
    b.ne 8f
1:  ldr w9, [x0, #NV_COUNT]
    cmp w9, w19
    b.ne 8f
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_iter
    ldr w9, [x22, #NV_TYPE]                  ; an array: its numbers have no type of their own
    subs w9, w9, #TAG_INTS
    b.lo 2f
    add w9, w9, #TAG_BYTE + 2                ; ints 3, longs 4
    ldr w10, [x22, #NV_COUNT]
    stp w9, w10, [sp, #16 + NI_ELEM]
2:  add x0, sp, #16
    add x1, sp, #16 + NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    ldr w9, [sp, #16 + NI_SIZE + NV_TYPE]
    cmp w9, #TAG_COMPOUND                    ; numbers of several types: each one alone in a map, its key empty
    b.ne 4f
    add x0, sp, #16 + NI_SIZE
    mov x1, x0
    CSTR x2, ""
    bl _nbtr_get
    ldr w9, [sp, #16 + NI_SIZE + NV_TYPE]
4:  cmp w9, #TAG_DOUBLE
    b.ls 3f
    cbz w21, 3f
    str x19, [sp]
    PBAD "Failed to parse either. First: Not a number; Second: Not a number; Input is not a list of %d elements"
3:  add x0, sp, #16 + NI_SIZE
    bl Lpnum
    str d0, [x20], #8
    b 2b
8:  str x19, [sp]
    PBAD "Input is not a list of %d elements"
9:  LEAVE

; K_PARTICLE: ParticleCommand: A type, S its options or NULL, P, X the spread, W speed, B count, C 1 = force. The way of a
; server's packet: the options are written as in one
.set PC_BUF, 128                             ; in _gc_popt: the options, at most 40 bytes
.set PC_ROOT, 16
.set PC_NV, PC_ROOT + NV_SIZE
.set PC_IN, PC_NV + NV_SIZE
.set PC_D, PC_IN + NV_SIZE
.set PC_NAME, PC_D + 32
op_particle:
    OPENTER PC_NAME + 128
    ADR x21, _gc_popt+PC_BUF
    ldr x26, [x19, #QA_S]
    CSTR x9, "{}"
    cmp x26, #0
    csel x26, x9, x26, eq
    bl Lnwopen
    mov x1, x0
    mov x0, x26
    bl _snbt_compound
    cbz w0, 8f
    add x0, sp, #PC_ROOT
    bl Lnwroot
    CSTR x0, "minecraft:particle_type"
    ldr w1, [x19, #QA_A]
    bl _reg_name
    cbz x0, 8f
    mov x25, x0
    ADR x27, gc_ptypes
1:  ldr x1, [x27], #8                        ; the row of this type; most have none
    cbz x1, 5f
    mov x0, x25
    bl _strcmp
    ldr x24, [x27], #8
    cbz w0, 2f
    add x27, x27, x24, lsl #4
    b 1b
2:  cbz w24, 5f
    ldp x23, x20, [x27], #16
    sub w24, w24, #1
    add x0, sp, #PC_NV
    add x1, sp, #PC_ROOT
    mov x2, x23
    bl _nbtr_get
    cbnz w0, 4f
    mov w0, #-1                              ; not given
    cmp w20, #PK_RGBOPT
    b.eq 3f
    mov w0, #0
    cmp w20, #PK_CHANCE
    b.eq 3f
    fmov s0, #1.0
    fmov w0, s0
    cmp w20, #PK_POWER
    b.eq 3f
    stp x23, x26, [sp]
    PBAD "No key %s in MapLike[%s]"
3:  bl Lpv32
    b 2b
4:  add x0, sp, #PC_NV
    add x22, sp, #PC_ROOT
    bl Lpvalue
    b 2b
5:  ADR x24, _gc_popt                        ; what _pt_on_particles takes
    add x9, x24, #PC_BUF
    sub x10, x21, x9
    ldr w11, [x19, #QA_A]
    stp x11, x9, [x24]
    ldr x11, [x19, #QA_C]
    stp x10, x11, [x24, #16]
    ldr x9, [x19, #QA_P]
    stp xzr, x9, [x24, #32]         ; not always shown
    ldp x9, x10, [x19, #QA_P+8]
    stp x9, x10, [x24, #48]
.irp i, 0, 8, 16
    ldr d0, [x19, #QA_X+\i]
    fcvt s0, d0
    fmov w9, s0
    str x9, [x24, #64+\i]
.endr
    ldr d0, [x19, #QA_W]
    fcvt s0, d0
    fmov w9, s0
    stp x9, x9, [x24, #88]
    str x9, [x24, #104]
    ldr w9, [x19, #QA_B]
    bic w9, w9, w9, asr #31
    stp x9, xzr, [x24, #112]
    LDW 0, _srv_who
    cbnz w0, 6f
    mov x1, x24
    mov w2, #0
    bl _pt_on_particles
    RET1
6:  mov w1, #K_PARTICLE                      ; a guest's screen gets the options as they are here
    mov x2, x24
    bl _srv_show
    RET1
8:  PBAD "Not a map"

; Lpvalue(x0 NV*, w20 PK_*, x21 where it goes, x22 NV* all options) -> x21 moved on: one option
Lpvalue:
    ENTER 32 + NV_SIZE + 128
    mov x19, x0
    cmp w20, #PK_STATE
    b.eq 1f
    cmp w20, #PK_RGBOPT
    b.ls 2f
    cmp w20, #PK_POWER
    b.ls 3f
    cmp w20, #PK_VAR
    b.ls 4f
    cmp w20, #PK_ITEM
    b.eq 5f
    cmp w20, #PK_VEC3
    b.eq 6f
    b 7f
1:  mov x0, x22                              ; the options themselves: the state reader looks the key up
    CSTR x1, "block_state"
    bl _entsave_state
    tbnz w0, #31, 11f
    b 91f
11: ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 12f
    bl Lpstr
    str x0, [sp, #8]
    str x0, [sp, #16]
    PBAD "Failed to parse either. First: Failed to parse either. First: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: %s; Second: Not a map: \"%s\"; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: %s"
12: bl Lpid
    bl Lpstr
    PBAD "Failed to parse either. First: Failed to parse either. First: Not a string; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:block]: %s; Second: Not a string"
2:  ; a color. ARGB.colorFromFloat: floor(255 c)
    ldr w9, [x19, #NV_TYPE]
    sub w9, w9, #TAG_BYTE
    cmp w9, #TAG_DOUBLE - TAG_BYTE
    b.hi 21f
    mov x0, x19
    bl Lpint
    b 92f
21: cmp w9, #TAG_STRING - TAG_BYTE
    b.ne 22f
    bl Lpstr
    PBAD "Failed to parse either. First: Not a number; Second: Not a list: \"%s\""
22: cmp w20, #PK_ARGB
    mov w9, #4
    mov w10, #3
    csel w1, w9, w10, eq
    fmov d0, #1.0
    str d0, [sp, #24]
    mov x0, x19
    mov x2, sp
    mov w3, #1
    bl Lplist
    mov w0, #0
    MOV64 x9, 0x406fe00000000000             ; 255.0
    fmov d1, x9
.irp i, 24, 0, 8, 16
    ldr d0, [sp, #\i]
    fcvt s0, d0
    fcvt s2, d1
    fmul s0, s0, s2
    fcvtms w9, s0
    and w9, w9, #255
    orr w0, w9, w0, lsl #8
.endr
    b 92f
3:  mov x0, x19
    bl Lpnum
    fcvt s8, d0
    MOV32 w9, 0x3c23d70a                     ; 0.01: the least, the most and what the error says
    fmov s1, w9
    fmov s2, #4.0
    CSTR x22, "Value must be within range [0.01;4.0]: %s"
    cmp w20, #PK_SCALE
    b.eq 31f
    movi d1, #0
    fmov s2, #1.0
    CSTR x22, "Value must be within range [0.0;1.0]: %s"
    cmp w20, #PK_CHANCE
    b.eq 31f
    CSTR x22, "Value must be non-negative: %s"
    MOV32 w9, 0x7f800000                     ; infinite
    fmov s2, w9
    cmp w20, #PK_NONNEG
    b.eq 31f
    fmov w0, s8
    b 92f
31: fcmp s8, s1
    b.lt 32f
    fcmp s8, s2
    b.hi 32f
    fmov w0, s8
    b 92f
32: fcvt d0, s8                              ; as Java writes it, for what a person types
    str d0, [sp]
    add x0, sp, #32
    mov x1, #64
    CSTR x2, "%.7g"
    bl _snprintf
    add x0, sp, #32
    mov w1, #'.'
    bl _strchr
    cbnz x0, 33f
    add x0, sp, #32
    CSTR x1, ".0"
    bl _strcat
33: add x9, sp, #32
    str x9, [sp]
    mov x2, x22
    b Lpbad
4:  mov x0, x19
    bl Lpint
    cmp w20, #PK_VAR
    b.eq 91f
    cmp w0, #0
    b.gt 41f
    sxtw x9, w0
    str x9, [sp]
    PBAD "Value must be within range [1;2147483647]: %ld"
41: cmp w20, #PK_POSVAR
    b.eq 91f
    b 92f
5:  ; an item: its name, or a stack with it as id. What else a stack has is not looked at but its count
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 51f
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "count"
    bl _nbtr_get
    cbz w0, 50f
    add x0, sp, #32
    bl Lpint
    sub w9, w0, #1
    cmp w9, #98
    b.ls 50f
    sxtw x9, w0
    str x9, [sp]
    PBAD "Value must be within range [1;99]: %ld"
50: bl Lpid
    bl Lpitem
    b.gt 91f
    PBAD "Failed to parse either. First: Unknown registry key in ResourceKey[minecraft:root / minecraft:item]: %s; Second: Not a string"
51: bl Lpitem
    b.gt 91f
    ldr x0, [sp]
    str x0, [sp, #8]
    PBAD "Failed to parse either. First: Not a map: \"%s\"; Second: Unknown registry key in ResourceKey[minecraft:root / minecraft:item]: %s"
6:  mov x0, x19
    mov w1, #3
    mov x2, sp
    mov w3, #0
    bl Lplist
.irp i, 0, 8, 16
    ldr x9, [sp, #\i]
    rev x9, x9
    str x9, [x21], #8
.endr
    b 93f
7:  add x0, sp, #32
    mov x1, x19
    CSTR x2, "type"
    bl _nbtr_get
    add x0, sp, #32
    CSTR x1, "minecraft:block"
    bl _nbtr_is
    cbnz w0, 71f
    add x0, sp, #32
    CSTR x1, "block"
    bl _nbtr_is
    cbnz w0, 71f
    add x19, sp, #32
    bl Lpstr
    bl Lpkind
    PBAD "Unknown registry key in ResourceKey[minecraft:root / minecraft:position_source_type]: %s"
71: add x0, sp, #32
    mov x1, x19
    CSTR x2, "pos"
    bl _nbtr_get
    add x0, sp, #32
    mov w1, #3
    mov x2, sp
    mov w3, #0
    bl Lplist
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtzs w9, d0                            ; x 26 bits, z 26, y 12
    fcvtzs w10, d1
    fcvtzs w11, d2
    and x0, x10, #0xfff
    bfi x0, x11, #12, #26
    bfi x0, x9, #38, #26
    rev x0, x0
    strb wzr, [x21], #1
    str x0, [x21], #8
    b 93f
91: bl Lpvar
    b 93f
92: bl Lpv32
93: mov x0, x21                              ; x21 comes back moved on
    str x0, [x29, #32]
    LEAVE
; helpers of Lpvalue, on its frame: the text at sp+32+NV_SIZE, its address at [sp] and x0
Lpstr:                                       ; the string at x19
    str x30, [sp, #24]
    mov x0, x19
    add x1, sp, #32 + NV_SIZE
    mov x2, #128
    bl _nbtr_str
    tbz x0, #63, 1f
    PBAD "Not a string"
1:  add x0, sp, #32 + NV_SIZE
    str x0, [sp]
    ldr x30, [sp, #24]
    ret
Lpid:                                        ; x19 = the id of the map at x19
    str x30, [sp, #24]
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "id"
    bl _nbtr_get
    add x19, sp, #32
    ldr x30, [sp, #24]
    cbz w0, 1f
    ret
1:  PBAD "Failed to parse either. First: No key id in MapLike[{}]; Second: Not a string"
Lpitem:                                      ; the item named at x19: w0, flags gt when there is one (0 is air)
    str x30, [sp, #16]
    bl Lpstr
    mov x1, x0
    CSTR x0, "minecraft:item"
    bl Lpreg
    ldr x30, [sp, #16]
    cmp w0, #0
    ret
Lpkind:                                      ; "entity" is a kind of position source, but not allowed here
    str x30, [sp, #24]
    CSTR x1, "entity"
    bl _strcmp
    cbz w0, 1f
    ldr x0, [sp]
    CSTR x1, "minecraft:entity"
    bl _strcmp
    cbz w0, 1f
    ldr x20, [sp]                            ; in full
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbnz x0, 2f
    str x20, [sp]
    ADR x0, gc_pmsg
    mov x1, #128
    CSTR x2, "minecraft:%s"
    bl _snprintf
    mov x0, x20
    ADR x1, gc_pmsg
    mov x2, #128
    bl _strlcpy
2:  ldr x30, [sp, #24]
    ret
1:  PBAD "Entity position sources are not allowed"
Lpint:                                       ; (const NV*) -> w0; a value that is no number ends the command
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lpnum
    fcvtzs w0, d0
    ldp x29, x30, [sp], #16
    ret
; Lpreg(cstr registry, char *id): the id's number, with "minecraft:" in front of it when it has no colon
Lpreg:
    ENTER 160
    mov x19, x0
    mov x20, x1
    mov x0, x1
    mov w1, #':'
    bl _strchr
    mov x1, x20
    cbnz x0, 1f
    str x20, [sp]
    add x0, sp, #16
    mov x1, #144
    CSTR x2, "minecraft:%s"
    bl _snprintf
    add x1, sp, #16
1:  mov x0, x19
    bl _reg_find
    LEAVE

; ---------------------------------------------------------------- sounds, texts

; Lshow(w1 K_*, x19 QA*): the operation is for the screen or the ears of a guest, whose turn it is
Lshow:
    LDW 0, _srv_who
    mov x2, x19
    b _srv_show
op_sound:
    OPENTER
    tbz x20, #32, 9f
    mov w23, #-1
    LDW 9, _srv_who
    cbnz w9, 3f                              ; that player's game may know another one
    ldr x0, [x19, #QA_S]
    bl _se_find                              ; also what only a resource pack has
    tbnz w0, #31, 9f
    mov w23, w0
3:  ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    ldp d3, d4, [x21, #PL_POS]
    ldr d5, [x21, #PL_POS+16]
    fsub d6, d0, d3
    fsub d7, d1, d4
    fsub d16, d2, d5
    fmul d17, d6, d6
    fmadd d17, d7, d7, d17
    fmadd d17, d16, d16, d17
    ldr d18, [x19, #QA_V]
    fmov d19, #16.0
    fmov d20, #1.0
    fmul d21, d19, d18
    fcmp d18, d20
    fcsel d21, d21, d19, gt
    fmul d21, d21, d21
    fcmp d17, d21
    b.le 1f
    ldr d18, [x19, #QA_U]                    ; too far: 2 blocks away in that direction, as quiet as allowed
    fcmp d18, #0.0
    b.le 9f
    fsqrt d17, d17
    fmov d19, #2.0
    fdiv d17, d19, d17
    fmadd d0, d6, d17, d3
    fmadd d1, d7, d17, d4
    fmadd d2, d16, d17, d5
1:  LDW 9, _srv_who
    cbz w9, 2f
    mov w1, #K_SOUND                         ; serve.s does the same sum for the packet
    bl Lshow
    RET1
2:  fcvt s3, d18
    ldr d4, [x19, #QA_W]
    fcvt s4, d4
    mov w0, w23
    ldr w1, [x19, #QA_A]                     ; as loud as the player has that source, for this player alone
    bl _se_play
    RET1
9:  RET0
op_stopsound:
    OPENTER
    tbz x20, #32, 9f
    LDW 9, _srv_who
    cbz w9, 2f
    mov w1, #K_STOPSOUND
    bl Lshow
    RET1
2:
    ldr x0, [x19, #QA_S]
    mov w23, #-1
    cbz x0, 1f
    bl _se_find                              ; also what only a resource pack has
    tbnz w0, #31, 9f                         ; a sound nobody knows does not play either
    mov w23, w0
1:  mov w0, w23
    ldr w1, [x19, #QA_A]
    bl _se_stop_sound
    cbnz w0, 9f
    ldr w9, [x19, #QA_A]                     ; without that function in soundev.s: only everything
    and w9, w9, w23
    tbz w9, #31, 8f
    bl _audio_voices_stop
9:  RET1
8:  ABORT "only all sounds together can be stopped here"

; Lsaid(x19 QA*) -> x0 what the component of a tellraw or title says, with its codes: as compres.s resolved it (QA_T the tag, QA_U its
; bytes), else as it was written
Lsaid:
    ldr x0, [x19, #QA_T]
    cbnz x0, 1f
    ldr x0, [x19, #QA_S]
    b Lplaintext
1:  ENTER
    ldr w1, [x19, #QA_U]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x20, x0
    ADR x0, gc_plain
    ldr x1, [x20, #CT_TEXT]
    mov x2, #16384
    bl _strlcpy
    mov x0, x20
    bl _sb_comp_free
    ADR x0, gc_plain
    LEAVE
; Lplaintext(cstr component) -> x0 what it says, without colours. ABORTs when it is no text component
Lplaintext:
    ENTER NV_SIZE*2
    mov x19, x0
    bl Lnwopen
    mov x20, x0
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    mov x1, x20
    CSTR x2, "v"
    bl _snbt_value
    cbz w0, 8f
    mov x0, x20
    bl _nbtw_end
    mov x0, sp
    bl Lnwroot
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "v"
    bl _nbtr_get
    ADR x9, gc_tend
    ADR x10, gc_plain
    str x10, [x9]
    add x0, sp, #NV_SIZE
    bl Lplain
    LDX 9, gc_tend
    strb wzr, [x9]
    ADR x0, gc_plain
    LEAVE
8:  ABORT "this text cannot be read"
.zerofill __DATA,__bss,gc_plain,16384+64,4
.zerofill __DATA,__bss,gc_tend,8,3           ; where the next text goes
; Lroom -> x1 where to write, x2 how much fits
Lroom:
    LDX 1, gc_tend
    ADR x9, gc_plain+16384
    subs x2, x9, x1
    csel x2, x2, xzr, hi
    ret
Lgrew:                                       ; w0 bytes were written there, or -1
    tbnz w0, #31, 1f
    LDX 9, gc_tend
    add x9, x9, w0, uxtw
    STX 9, gc_tend
1:  ret
; Lplain(const NV*): appends what a text component shows: text, translate with its arguments, extra. Selectors, scores
; and NBT stand there as they are written
Lplain:
    ENTER KM_SIZE+NV_SIZE*2+NI_SIZE
.set PT_V, KM_SIZE
.set PT_I, PT_V+NV_SIZE*2
    mov x19, x0
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.eq 1f
    cmp w9, #TAG_LIST
    b.eq 2f
    cmp w9, #TAG_COMPOUND
    b.eq 4f
    cmp w9, #6                               ; a number
    b.hi 9f
    mov x0, x19
    bl _nbtr_num
    sub sp, sp, #16
    str d0, [sp]
    bl Lroom
    mov x0, x1
    mov x1, x2
    CSTR x2, "%g"
    bl _snprintf
    add sp, sp, #16
    bl Lgrew
    b 9f
1:  bl Lroom
    mov x0, x19
    bl _nbtr_str
    bl Lgrew
    b 9f
2:  add x0, sp, #PT_I
    mov x1, x19
    bl _nbtr_iter
3:  add x0, sp, #PT_I
    add x1, sp, #PT_V
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #PT_V
    bl Lplain
    b 3b
4:
.macro PGET key
    add x0, sp, #PT_V
    mov x1, x19
    CSTR x2, "\key"
    bl _nbtr_get
.endm
.irp k, text, selector, keybind, nbt
    PGET "\k"
    cbz w0, 41f
    add x0, sp, #PT_V
    bl Lplain
    b 8f
41:
.endr
    PGET ""                                  ; an element of a mixed list
    cbz w0, 42f
    add x0, sp, #PT_V
    bl Lplain
    b 8f
42: PGET "translate"
    cmp w0, #TAG_STRING
    b.ne 8f
    ; the arguments are written behind each other first, then the whole sentence over them
    LDX 20, gc_tend
    stp xzr, xzr, [sp]
    bl Lroom
    add x0, sp, #PT_V
    str x1, [sp, #KM_KEY]
    bl _nbtr_str
    tbnz w0, #31, 8f
    add w0, w0, #1
    bl Lgrew
    mov w21, #0
    PGET "with"
    cmp w0, #TAG_LIST
    b.ne 6f
    add x0, sp, #PT_I
    add x1, sp, #PT_V
    bl _nbtr_iter
5:  add x0, sp, #PT_I
    add x1, sp, #PT_V
    bl _nbtr_next
    cbz w0, 6f
    LDX 22, gc_tend
    add x0, sp, #PT_V
    bl Lplain
    LDX 9, gc_tend
    strb wzr, [x9], #1
    STX 9, gc_tend
    add x9, sp, #KM_A
    add x9, x9, x21, lsl #4
    stp xzr, x22, [x9]                       ; A_STR
    add w21, w21, #1
    cmp w21, #8
    b.lo 5b
6:  str w21, [sp, #KM_N]
    ldr x0, [sp, #KM_KEY]
    bl _msg_lang
    cbnz x0, 61f
    PGET "fallback"
    cmp w0, #TAG_STRING
    b.ne 61f
    STX 20, gc_tend
    add x0, sp, #PT_V
    bl Lplain
    b 8f
61: mov x0, sp
    ADR x1, gc_text
    mov x2, #4096
    bl _msg_text
    STX 20, gc_tend
    bl Lroom
    mov x0, x1
    ADR x1, gc_text
    bl _strlcpy
    bl Lgrew
8:  PGET "extra"
    cbz w0, 9f
    add x0, sp, #PT_V
    bl Lplain
9:  LEAVE

op_tellraw:
    OPENTER
    tbz x20, #32, 9f
    LDW 9, _srv_who
    cbz w9, 2f
    mov w1, #K_TELLRAW
    bl Lshow
    RET1
2:  bl Lsaid
    mov x23, x0
    LDW 9, gc_typist
    cbz w9, 3f                               ; for the host, from a guest: _gc_say_fn is the guest's
    ADR x0, gc_text
    mov x1, x23
    mov x2, #8192
    cmp x0, x1
    b.eq 4f
    bl _strlcpy
4:  MOV32 w19, 0xffffff
    mov w0, #0
    bl Lline
    RET1
3:
    LDX 9, _gc_say_fn
    ADR x10, _gc_chat
    cmp x9, x10
    b.ne 1f                                  ; it goes elsewhere: to a guest, or to a test
    ldr x24, [x19, #QA_T]
    LDX 25, _ui_link
    cbz x24, 1f
    cbz x25, 1f
    bl _strlen                               ; into the chat with what its hover_event and click_event say: one part, all of it
    cbz x0, 1f
    sub sp, sp, #(PP_SIZE + 15) & ~15
    mov w9, #1
    str w9, [sp, #PP_N]
    str x24, [sp, #PP_LIST + PE_TAG]
    ldr w9, [x19, #QA_U]
    stp w9, wzr, [sp, #PP_LIST + PE_LEN]
    str w0, [sp, #PP_LIST + PE_END]
    mov w0, #LQ_SAY
    mov x1, x23
    mov w2, #1
    mov x3, sp
    blr x25
    RET1
1:  mov x0, x23
    MOV32 w1, 0xffffff
    bl Lout
    RET1
9:  RET0
op_title:                                    ; A 0 clear 1 reset 2 title 3 subtitle 4 actionbar 5 times
    OPENTER
    tbz x20, #32, 9f
    LDW 9, _srv_who
    cbz w9, 2f
    mov w1, #K_TITLE
    bl Lshow
    RET1
2:
    ldr w23, [x19, #QA_A]
    cmp w23, #1
    b.hi 1f
    mov w0, w23
    bl _ui_title_clear
    RET1
1:  cmp w23, #5
    b.eq 5f
    bl Lsaid
    cmp w23, #3
    b.eq 3f
    b.hi 4f
    mov x1, #0
    bl _ui_title
    RET1
3:  mov x1, x0
    mov x0, #0
    bl _ui_title
    RET1
4:  bl _ui_action
    RET1
5:  ldr w0, [x19, #QA_B]
    ldr w1, [x19, #QA_C]
    ldr w2, [x19, #QA_E]
    bl _ui_title_times
    RET1
9:  RET0
.include "advweak.inc"

.include "leadweak.inc"
