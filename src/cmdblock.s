; Command blocks: when they run, their chains and conditions, what they keep and what they say.
; Ported from reference/horizon/crates: horizon-client/src/game/administration/command_blocks.rs (G),
; horizon-client-render/src/command_block.rs (R), game/commands/{mod,admin}.rs (A).
;
; A command block's entity is only saved data (BE_KIND 0). trial.s passes its save and its end on to _cb_be_save and
; _cb_be_free. What it needs while it runs is a record at CB_PTR, made the first time somebody asks for it; saving puts
; it back into BE_RAW, where the name and all that this game does not know stay as they were. Nothing here runs every
; tick by itself: the blocks wait for scheduled ticks and for changes of the redstone signal beside them.
;
; A command may remove its own block or give it new data. So nobody keeps a record while a command runs: it is looked
; up again by its place (cb_at).
;
; Registers of most things below: x19 LVL*, x23 P of the block, x28 _bx. Main thread.
.include "blk.inc"
.include "command.inc"
.set TAG_STRING, 8                  ; nbt.s
.set TAG_LONG, 4
.set TAG_DOUBLE, 6
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_SIZE, 48
.set NW_BUF, 0
.set NW_SIZE, 32
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; of the block entity. blockent.s keeps 64-111 for the owner of a block that is only saved data, but reads a pointer at 88
.set CB_PTR, 64
; the record: BaseCommandBlock and CommandBlockEntity
.set CB_CMD, 0                      ; cstr of its own, or 0: no command
.set CB_OUT, 8                      ; cstr of its own: the last output as plain text, or 0
.set CB_LAST, 16                    ; i64 game time of the last run, -1 never
.set CB_SUCC, 24                    ; i32 successes of the last run: what a comparator reads
.set CB_FLAGS, 28
.set CB_SIZE, 32
.set CBF_TRACK, 0                   ; bits of CB_FLAGS: it keeps its output
.set CBF_UPD, 1                     ; it keeps the time of its last run
.set CBF_MET, 2                     ; the condition when it was last looked at
.set CBF_POWERED, 3
.set CBF_AUTO, 4
.set CBF_RAWOUT, 5                  ; the output in BE_RAW still is the last one, with its colours
; modes, in the order of CommandBlockEntity.Mode
.set CM_SEQUENCE, 0
.set CM_AUTO, 1
.set CM_REDSTONE, 2
; CV: what the edit screen shows and gives back (_cb_view, _cb_edit)
.set CV_CMD, 0                      ; cstr
.set CV_OUT, 8                      ; cstr last output, only from _cb_view
.set CV_MODE, 16                    ; u32 CM_*
.set CV_COND, 20                    ; u32 conditional
.set CV_AUTO, 24                    ; u32 always active
.set CV_TRACK, 28                   ; u32
.set CV_SIZE, 32

.set TEXTMAX, 8192
.set NAMEMAX, 256

.zerofill __DATA,__bss,cb_ids,32,3
.set I_TYPE, 0                      ; block entity type
.set I_WORK, 4                      ; indexes of game rules
.set I_OUTPUT, 8
.set I_FEED, 12
.set I_SEQ, 16
.zerofill __DATA,__bss,cb_cx,8,3            ; CX* the commands run in, made with the first one
.zerofill __DATA,__bss,cb_kc,KC_OP+8*K_N,3  ; its callbacks: gamecmd.s's with cb_say
.zerofill __DATA,__bss,cb_run,8,3           ; P of the block whose command runs
.zerofill __DATA,__bss,cb_lvl,8,3           ; LVL* of it
.zerofill __DATA,__bss,cb_oldsay,8,3        ; the KC_SAY that was there
.zerofill __DATA,__bss,cb_name,NAMEMAX,3    ; its name
.zerofill __DATA,__bss,cb_text,TEXTMAX,4
.zerofill __DATA,__bss,cb_line,TEXTMAX+64,4

.section __TEXT,__const
; What saving leaves out of BE_RAW because it writes it. cb_keys+11 is the same without the output
cb_keys: .asciz "LastOutput"
    .asciz "Command"
    .asciz "SuccessCount"
    .asciz "TrackOutput"
    .asciz "UpdateLastExecution"
    .asciz "LastExecution"
    .asciz "powered"
    .asciz "conditionMet"
    .asciz "auto"
    .byte 0
; Feedback that only the one who asked gets (A QUIET); without the "commands." in front
cb_quiet:
.irp k, attribute.base_value.get.success, attribute.base_value.reset.success, attribute.base_value.set.success, attribute.modifier.add.success, attribute.modifier.remove.success, attribute.modifier.value.get.success, attribute.value.get.success, banlist.entry, banlist.list, banlist.none, bossbar.list.bars.none, bossbar.list.bars.some
    .asciz "\k"
.endr
.irp k, data.block.get, data.block.query, data.entity.get, data.entity.query, data.storage.get, data.storage.query, datapack.list.available.none, datapack.list.available.success, datapack.list.enabled.none, datapack.list.enabled.success, difficulty.query
    .asciz "\k"
.endr
.irp k, execute.conditional.pass, execute.conditional.pass_count, experience.query.levels, experience.query.points, fetchprofile.copy_component, fetchprofile.copy_text, fetchprofile.give_item, fetchprofile.summon_mannequin, forceload.list.multiple, forceload.list.single, forceload.query.success, gamerule.query
    .asciz "\k"
.endr
.irp k, jfr.started, jfr.stopped, list.players, locate.biome.success, locate.poi.success, locate.structure.success, perf.reportSaved, perf.started, perf.stopped, posteffect.list.empty, posteffect.list.success, random.reset.all.success, random.reset.success, random.sample.success, save.saving
    .asciz "\k"
.endr
.irp k, scoreboard.objectives.list.empty, scoreboard.objectives.list.success, scoreboard.players.get.success, scoreboard.players.list.empty, scoreboard.players.list.entity.empty, scoreboard.players.list.entity.entry, scoreboard.players.list.entity.success, scoreboard.players.list.success, seed.success, spectate.success.started, spectate.success.stopped
    .asciz "\k"
.endr
.irp k, team.list.members.empty, team.list.members.success, team.list.teams.empty, team.list.teams.success, team.option.prefix.success, team.option.suffix.success, time.query.absolute, time.query.gametime
    .asciz "\k"
.endr
    .byte 0
.text

; Functions that may be missing. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
    .globl _cmd_good
    .weak_definition _cmd_good
    .p2align 2
_cmd_good:                          ; command.s: (CX*) -> w0 how many results of the last line were good, x1 CS* that spoke
    mov w0, #-1                     ; last. -1: nobody counted
    mov x1, #0
    ret
.irp f, _sbk_init, _sbk_be_free, _sbk_be_save
    .globl \f
    .weak_definition \f
    .p2align 2
\f:                                 ; strblock.s
    mov w0, #0
    ret
.endr
.text
.p2align 2

; w0 = the game rule whose index is at I_\at. Clobbers x9, x10
.macro RULE at
    ADR x9, cb_ids
    ldrsw x9, [x9, #\at]
    ADR x10, _sv_rules
    ldr w0, [x10, x9, lsl #2]
.endm

; _cb_init(): looks up names and takes its hook. From _trial_init, after _blk_init and the rules. Again is fine
FN _cb_init
    ENTER
    ADR x19, cb_ids
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:command_block"
    bl _reg_find
    str w0, [x19, #I_TYPE]
.macro CBRULE name, at
    CSTR x0, "\name"
    bl _rule_find
    str w0, [x19, #\at]
.endm
    CBRULE command_blocks_work, I_WORK
    CBRULE command_block_output, I_OUTPUT
    CBRULE send_command_feedback, I_FEED
    CBRULE max_command_sequence_length, I_SEQ
    ADR x9, _blk_fx
    ADR x10, _cb_power
    str x10, [x9, #8*FX_CMDPOWER]
    bl _sbk_init
    LEAVE

; ================================================================ the record

; cb_flag(x0 const BE*, x1 key, w2 what it is without one) -> w0 0 or 1
cb_flag:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _bg_rawget
    cbz w0, 1f
    cmp w0, #TAG_DOUBLE
    b.hi 1f                         ; no number
    add x0, sp, #32
    bl _nbtr_int
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #80
    ret
1:  ldr w0, [sp, #16]
    ldp x29, x30, [sp], #80
    ret
; cb_num(x0 const BE*, x1 key, x2 what it is without one) -> x0
cb_num:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _bg_rawget
    cbz w0, 1f
    cmp w0, #TAG_DOUBLE
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_int
    ldp x29, x30, [sp], #80
    ret
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; cb_rec(x0 BE* of a command block) -> x0 its record: R CommandBlock::load, once
cb_rec:
    ldr x9, [x0, #CB_PTR]
    cbz x9, 1f
    mov x0, x9
    ret
1:  ENTER NV_SIZE
    mov x20, x0
    mov x0, #CB_SIZE
    bl _rt_alloc
    mov x21, x0
    str x21, [x20, #CB_PTR]
    mov x0, sp
    mov x1, x20
    CSTR x2, "Command"
    bl _bg_rawget
    cmp w0, #TAG_STRING
    b.ne 2f
    ldp x9, x10, [sp, #NV_PTR]
    sub x22, x10, x9
    cbz x22, 2f
    add x22, x22, #8                ; the end, and room to spare
    mov x0, x22
    bl _rt_alloc
    str x0, [x21, #CB_CMD]
    mov x1, x0
    mov x0, sp
    mov x2, x22
    bl _nbtr_str
2:  mov w22, #0
.macro CBFLAG key, bit, def
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #\def
    bl cb_flag
    orr w22, w22, w0, lsl #\bit
.endm
    CBFLAG TrackOutput, CBF_TRACK, 1
    CBFLAG UpdateLastExecution, CBF_UPD, 1
    CBFLAG powered, CBF_POWERED, 0
    CBFLAG conditionMet, CBF_MET, 0
    CBFLAG auto, CBF_AUTO, 0
    tbz w22, #CBF_TRACK, 3f
    mov x0, sp
    mov x1, x20
    CSTR x2, "LastOutput"
    bl _bg_rawget
    cbz w0, 3f
    orr w22, w22, #1<<CBF_RAWOUT
3:  str w22, [x21, #CB_FLAGS]
    mov x0, x20
    CSTR x1, "SuccessCount"
    mov x2, #0
    bl cb_num
    str w0, [x21, #CB_SUCC]
    mov x23, #-1
    tbz w22, #CBF_UPD, 4f
    mov x0, x20
    CSTR x1, "LastExecution"
    mov x2, #-1
    bl cb_num
    mov x23, x0
4:  str x23, [x21, #CB_LAST]
    mov x0, x21
    LEAVE

; _cb_be_free(BE*): its record goes. From _trial_be_free, for every record that is only saved data
FN _cb_be_free
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cb_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 2f
    ldr x9, [x0, #CB_PTR]
    str xzr, [x0, #CB_PTR]
    cbz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x9, [sp, #16]
    ldr x0, [x9, #CB_CMD]
    bl _rt_free
    ldr x9, [sp, #16]
    ldr x0, [x9, #CB_OUT]
    bl _rt_free
    ldr x0, [sp, #16]
    bl _rt_free
    ldp x29, x30, [sp], #32
1:  ret
2:  b _sbk_be_free

; _cb_be_save(BE*): brings BE_RAW up to date. From _trial_be_save. What nobody asked for is saved as it was
FN _cb_be_save
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cb_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 2f
    ldr x3, [x0, #CB_PTR]
    cbz x3, 1f
    ldr w9, [x3, #CB_FLAGS]
    ADR x1, cb_keys
    add x10, x1, #11                ; the output there stays
    tst w9, #1<<CBF_RAWOUT
    csel x1, x10, x1, ne
    ADR x2, cb_write
    b _bg_rawput
1:  ret
2:  b _sbk_be_save
; cb_write(NW*, x1 record): R CommandBlock::save
cb_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x20, #CB_FLAGS]
    ldr x2, [x20, #CB_CMD]
    CSTR x9, ""
    cmp x2, #0
    csel x2, x2, x9, ne
    CSTR x1, "Command"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "SuccessCount"
    ldrsw x2, [x20, #CB_SUCC]
    bl _nbtw_int
.macro CBPUT key, bit
    mov x0, x19
    CSTR x1, "\key"
    ubfx x2, x21, #\bit, #1
    bl _nbtw_byte
.endm
    CBPUT TrackOutput, CBF_TRACK
    tbz w21, #CBF_TRACK, 1f
    ldr x2, [x20, #CB_OUT]
    cbz x2, 1f
    tbnz w21, #CBF_RAWOUT, 1f
    mov x0, x19
    CSTR x1, "LastOutput"
    bl _nbtw_string
1:  CBPUT UpdateLastExecution, CBF_UPD
    tbz w21, #CBF_UPD, 2f
    ldr x2, [x20, #CB_LAST]
    cmn x2, #1
    b.eq 2f
    mov x0, x19
    CSTR x1, "LastExecution"
    bl _nbtw_long
2:  CBPUT powered, CBF_POWERED
    CBPUT conditionMet, CBF_MET
    CBPUT auto, CBF_AUTO
    LEAVE

; cb_at(x0 P) -> x0 BE*, x1 its record; 0 when no command block's entity is there. x28 _bx
cb_at:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    UNP x0
    ldr x0, [x28, #BX_LVL]
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cb_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 2f
    str x0, [sp, #16]
    bl cb_rec
    mov x1, x0
    ldr x0, [sp, #16]
1:  ldp x29, x30, [sp], #32
    ret
2:  mov x0, #0
    ldp x29, x30, [sp], #32
    ret
; cb_mode(w0 state) -> w0 CM_*, -1 for any other block. Leaf
cb_mode:
    BEQB w0, command_block, 1f
    BEQB w0, repeating_command_block, 2f
    BEQB w0, chain_command_block, 3f
    mov w0, #-1
    ret
1:  mov w0, #CM_REDSTONE
    ret
2:  mov w0, #CM_AUTO
    ret
3:  mov w0, #CM_SEQUENCE
    ret
; cb_plain(x0 cstr): takes section signs and the codes behind them out, in place (Component.getString). Leaf
cb_plain:
    mov x1, x0
1:  ldrb w9, [x0], #1
    cbz w9, 3f
    cmp w9, #0xc2
    b.ne 2f
    ldrb w10, [x0]
    cmp w10, #0xa7
    b.ne 2f
    ldrb w10, [x0, #1]!
    cbz w10, 1b
    add x0, x0, #1
    b 1b
2:  strb w9, [x1], #1
    b 1b
3:  strb wzr, [x1]
    ret
; cb_comp(x0 const BE*, x1 key, x2 out, w3 bytes) -> w0 1: the component at that key as plain text, 0 there is none
cb_comp:
    ENTER NV_SIZE
    mov x20, x2
    mov w21, w3
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _bg_rawget
    cbz w0, 9f
    mov x0, sp
    bl _name_comp
    cbz x0, 9f
    mov x22, x0
    ldr x1, [x22, #0]               ; CT_TEXT
    CSTR x9, ""
    cmp x1, #0
    csel x1, x1, x9, ne
    mov x0, x20
    mov w2, w21
    bl _strlcpy
    mov x0, x22
    bl _sb_comp_free
    mov x0, x20
    bl cb_plain
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; ================================================================ when it runs

; cb_mark(x23 P) -> w0 1: markConditionMet: a conditional block needs the command block behind it to have succeeded
cb_mark:
    ENTER
    GET x23
    mov w20, w0
    mov w21, #1
    GP w20, conditional
    cmp w0, #1
    b.ne 2f
    mov w21, #0
    GP w20, facing
    eor w1, w0, #1                  ; the other way
    NB x22, x23, w1
    GET x22
    bl cb_mode
    tbnz w0, #31, 2f
    mov x0, x22
    bl cb_at
    cbz x0, 2f
    ldr w9, [x1, #CB_SUCC]
    cmp w9, #0
    cset w21, gt
2:  mov x0, x23
    bl cb_at
    cbz x0, 3f
    ldr w9, [x1, #CB_FLAGS]
    bfi w9, w21, #CBF_MET, #1
    str w9, [x1, #CB_FLAGS]
3:  mov w0, w21
    LEAVE
; cb_schedule(x23 P): its block ticks in the next game tick
cb_schedule:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GET x23
    BLKOF w4, w0
    UNP x23
    ldr x0, [x28, #BX_LVL]
    mov w5, #1
    bl _lvl_schedule
    ldp x29, x30, [sp], #16
    ret

; _cb_power(LVL*, w1 x, w2 y, w3 z, w4 1 = powered) -> w0 what it was before: 1 powered, 2 always active, 0 neither, -1 no
; entity: FX_CMDPOWER, CommandBlockEntity.setPowered from setPoweredAndUpdate. A rising signal that will tick the
; block looks at its condition now
FN _cb_power
    BXENTER
    PK x23, w1, w2, w3
    mov w20, w4
    GET x23
    bl cb_mode
    mov w21, w0
    tbnz w0, #31, 9f
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr w22, [x1, #CB_FLAGS]
    mov w9, w22
    bfi w9, w20, #CBF_POWERED, #1
    str w9, [x1, #CB_FLAGS]
    cmp w9, w22
    b.eq 1f
    bl _lvl_be_changed
1:  tbnz w22, #CBF_POWERED, 2f
    tbnz w22, #CBF_AUTO, 3f
    cbz w20, 4f
    cbz w21, 4f                     ; a chain block runs with its chain only
    bl cb_mark
4:  mov w0, #0
    LEAVE
2:  mov w0, #1
    LEAVE
3:  mov w0, #2
    LEAVE
9:  mov w0, #-1
    LEAVE

; _cb_auto(const BE* or 0) -> w0 1 when it is a command block that is always active: what _cb_loaded wants to know, from before
; the new data
FN _cb_auto
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cb_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl cb_rec
    ldr w0, [x0, #CB_FLAGS]
    ubfx w0, w0, #CBF_AUTO, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; _cb_loaded(BE*, w1 _cb_auto before): a command gave it data (/setblock, /fill, /data; not a chunk that was loaded): one that
; turned always active, is not powered and no chain block runs for the first time (CommandBlockEntity.setAutomatic)
FN _cb_loaded
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cb_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr x9, [x0, #BE_LEVEL]
    cbz x9, 1f
    mov w4, w1
    ldp w1, w2, [x0, #BE_POS]
    ldr w3, [x0, #BE_POS+8]
    mov x0, x9
    b cb_first
1:  ret
; cb_first(LVL*, w1 x, w2 y, w3 z, w4 1 = it was always active)
cb_first:
    BXENTER
    PK x23, w1, w2, w3
    cbnz w4, 9f
    GET x23
    bl cb_mode
    cmp w0, #0
    b.le 9f                         ; none, or a chain block
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr w9, [x1, #CB_FLAGS]
    tbz w9, #CBF_AUTO, 9f
    tbnz w9, #CBF_POWERED, 9f
    bl cb_mark
    bl cb_schedule
9:  LEAVE

; _cb_placed(LVL*, w1 x, w2 y, w3 z, x4 const SK*): somebody placed the block there from this stack: CommandBlock.setPlacedBy
; (G command_block_placed). After the stack's data went into the entity. Any other block is left alone
FN _cb_placed
    BXENTER 2*NV_SIZE
    mov x19, x0
    PK x23, w1, w2, w3
    mov x24, x4
    GET x23
    mov w20, w0
    bl cb_mode
    mov w21, w0
    tbnz w0, #31, 9f
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr x9, [x24, #SK_COMP]
    cbz x9, 1f
    mov x0, sp
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 1f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "minecraft:block_entity_data"
    bl _nbtr_get
    cbz w0, 1f
    UNP x23                         ; it brought its own settings. The new entity was not always active
    mov x0, x19
    mov w4, #0
    bl cb_first
    b 2f
1:  RULE I_FEED
    cmp w0, #0
    cset w22, ne
    mov x0, x23
    bl cb_at
    ldr w9, [x1, #CB_FLAGS]
    bfi w9, w22, #CBF_TRACK, #1
    cmp w21, #CM_SEQUENCE
    cset w10, eq
    bfi w9, w10, #CBF_AUTO, #1
    str w9, [x1, #CB_FLAGS]
2:  mov x0, x23
    bl _bx_hassig
    mov w22, w0
    mov w4, w0
    UNP x23
    mov x0, x19
    bl _cb_power
    cbnz w0, 9f
    cbz w22, 9f
    cbz w21, 9f
    bl cb_schedule
9:  LEAVE

; _cb_signal(LVL*, w1 x, w2 y, w3 z) -> w0 what a comparator reads: the successes, which may be more than 15
FN _cb_signal
    BXENTER
    PK x0, w1, w2, w3
    bl cb_at
    cbz x0, 9f
    ldr w0, [x1, #CB_SUCC]
9:  LEAVE

; _cb_tick(LVL*, x1 P, w2 state): its scheduled tick: CommandBlock.tick
FN _cb_tick
    BXENTER
    mov x19, x0
    mov x23, x1
    mov w20, w2
    mov w0, w2
    bl cb_mode
    mov w21, w0
    tbnz w0, #31, 9f
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr w22, [x1, #CB_FLAGS]        ; what the condition was when it was scheduled
    cmp w21, #CM_AUTO
    b.ne 1f
    bl cb_mark
1:  cbz w21, 3f
    tbz w22, #CBF_MET, 2f
    bl cb_execute
    b 3f
2:  GP w20, conditional
    cmp w0, #1
    b.ne 3f
    bl cb_zero
3:  cmp w21, #CM_AUTO
    b.ne 4f
    mov x0, x23
    bl cb_at
    cbz x0, 4f
    ldr w9, [x1, #CB_FLAGS]
    tst w9, #1<<CBF_POWERED | 1<<CBF_AUTO
    b.eq 4f
    bl cb_schedule
4:  UNP x23
    mov x0, x19
    bl _blk_contents
9:  LEAVE
; cb_zero(x23 P): no successes
cb_zero:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x23
    bl cb_at
    cbz x0, 1f
    ldr w9, [x1, #CB_SUCC]
    cbz w9, 1f
    str wzr, [x1, #CB_SUCC]
    bl _lvl_be_changed
1:  ldp x29, x30, [sp], #16
    ret

; cb_execute(x19 LVL*, x23 P, w20 state): CommandBlock.execute: its command, then the chain in front of it: chain blocks, each
; facing on to the next one
cb_execute:
    ENTER
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr x9, [x1, #CB_CMD]
    cbz x9, 1f
    bl cb_perform
    b 2f
1:  bl cb_zero
2:  RULE I_SEQ
    mov w24, w0
3:  cmp w24, #0
    b.le 9f
    sub w24, w24, #1
    GP w20, facing
    mov w1, w0
    NB x23, x23, w1
    GET x23
    mov w20, w0
    BNEB w20, chain_command_block, 9f
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr w9, [x1, #CB_FLAGS]
    tst w9, #1<<CBF_POWERED | 1<<CBF_AUTO
    b.eq 3b
    bl cb_mark
    cbz w0, 4f
    bl cb_perform
    cbz w0, 9f                      ; it already ran in this game tick
    UNP x23
    mov x0, x19
    bl _blk_contents
    b 3b
4:  GP w20, conditional
    cmp w0, #1
    b.ne 3b
    bl cb_zero
    b 3b
9:  LEAVE

; cb_perform(x19 LVL*, x23 P) -> w0 0 when it already ran in this game tick: BaseCommandBlock.performCommand
cb_perform:
    ENTER CS_SIZE
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    mov x20, x0
    mov x21, x1
    ldr x24, [x19, #LVL_TIME]
    ldr x9, [x21, #CB_LAST]
    cmp x9, x24
    b.eq 9f
    ldr x22, [x21, #CB_CMD]
    cbz x22, 1f
    mov x0, x22
    CSTR x1, "Searge"
    bl _strcasecmp
    cbnz w0, 1f
    CSTR x0, "#itzlipofutzli"
    mov x1, x21
    bl cb_setout
    mov w9, #1
    str w9, [x21, #CB_SUCC]
    mov x0, x20
    bl _lvl_be_changed
    b 8f
1:  str wzr, [x21, #CB_SUCC]
    cbz x22, 7f
    RULE I_WORK
    cbz w0, 7f
    mov x0, #0
    mov x1, x21
    bl cb_setout
    bl cb_ready
    mov x0, x20                     ; its name: nothing but text
    CSTR x1, "CustomName"
    ADR x2, cb_name
    mov w3, #NAMEMAX
    bl cb_comp
    cbnz w0, 2f
    ADR x9, cb_name
    mov w10, #'@'
    strh w10, [x9]
2:  mov x0, x22                     ; the command may take its own block away
    bl _strdup
    mov x22, x0
    ADR x9, cb_run
    str x23, [x9]
    ADR x9, cb_lvl
    str x19, [x9]
    ; who speaks: nobody, from the middle of the block, looking where it faces
    mov x0, sp
    mov w9, #CS_SIZE
3:  stp xzr, xzr, [x0], #16
    subs w9, w9, #16
    b.ne 3b
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp, #CS_X]
    str d2, [sp, #CS_Z]
    GET x23
    GP w0, facing                   ; Direction.toYRot
    ADR x10, cb_yaws
    ldrsw x9, [x10, w0, uxtw #2]
    scvtf s0, w9
    str s0, [sp, #CS_YAW]
    ldr w9, [x19, #LVL_DIM]
    CSTR x10, "minecraft:overworld"
    CSTR x11, "minecraft:the_nether"
    CSTR x12, "minecraft:the_end"
    cmp w9, #1
    csel x10, x11, x10, eq
    cmp w9, #2
    csel x10, x12, x10, eq
    ADR x9, cb_name
    stp x10, x9, [sp, #CS_DIM]
    ADR x9, cb_cx
    ldr x25, [x9]
    mov x0, x25
    mov w1, #-1
    bl _gc_swap
    mov x26, x0
    mov w27, w1
    mov x0, x25
    ADR x1, cb_kc
    mov x2, sp
    mov x3, x22
    mov w4, #2                      ; game master, whoever placed it
    bl _cmd_run
    mov w21, w1
    mov x0, x25
    bl _cmd_good
    cmp w0, #0
    csel w21, w21, w0, lt
    bl _gc_forget
    mov x0, x26
    mov w1, w27
    bl _gc_swap
    ADR x9, cb_run
    str xzr, [x9]
    ADR x9, cb_lvl
    str xzr, [x9]
    mov x0, x22
    bl _free
    ADR x28, _bx                    ; a command may have looked at another level
    str x19, [x28, #BX_LVL]
    mov x0, x23
    bl cb_at
    cbz x0, 8f
    mov x20, x0
    str w21, [x1, #CB_SUCC]
    mov x21, x1
7:  ldr w9, [x21, #CB_FLAGS]
    tst w9, #1<<CBF_UPD
    csinv x9, x24, xzr, ne
    str x9, [x21, #CB_LAST]
    mov x0, x20
    bl _lvl_be_changed
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
.p2align 2
cb_yaws: .long 270, 270, 180, 0, 90, 270   ; down, up, north, south, west, east

; cb_middle(x0 CS*, x19 LVL*, x23 P): the middle of that block, and its dimension.
; As in _cb_tick, which mounts-2.patch still changes; afterwards that can call this one
cb_middle:
    UNP x23
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x0, #CS_X]
    str d2, [x0, #CS_Z]
    ldr w9, [x19, #LVL_DIM]
    CSTR x10, "minecraft:overworld"
    CSTR x11, "minecraft:the_nether"
    CSTR x12, "minecraft:the_end"
    cmp w9, #1
    csel x10, x11, x10, eq
    cmp w9, #2
    csel x10, x12, x10, eq
    str x10, [x0, #CS_DIM]
    ret

; _cb_player(LVL*, x1 P, x2 cstr): the player whose turn it is runs that command from the middle of the block there, looking
; south, as a game master, and nothing is said (sign_edit.rs sign_command_source, run_sign_command). From a click, never from
; within a command
FN _cb_player
    ENTER CS_SIZE+KE_SIZE
    mov x19, x0
    mov x23, x1
    mov x22, x2
    bl cb_ready
    mov x0, sp
    mov w9, #CS_SIZE
1:  stp xzr, xzr, [x0], #16
    subs w9, w9, #16
    b.ne 1b
    mov x0, sp
    bl cb_middle
    mov w9, #1
    str w9, [sp, #CS_SILENT]
    ADR x20, cb_kc
    ldr x0, [x20, #KC_USER]
    mov w1, #0                      ; the first entity is the player
    ldr x16, [x20, #KC_ENTS]
    blr x16
    str x0, [sp, #CS_ENT]
    cbz x0, 9f
    mov x1, x0
    ldr x0, [x20, #KC_USER]
    add x2, sp, #CS_SIZE
    ldr x16, [x20, #KC_VIEW]
    blr x16
    cbz w0, 9f
    ldr x9, [sp, #CS_SIZE+KE_NAME]
    str x9, [sp, #CS_NAME]
    ADR x9, cb_cx
    ldr x25, [x9]
    mov x0, x25
    mov w1, #-1
    bl _gc_swap
    mov x26, x0
    mov w27, w1
    mov x0, x25
    mov x1, x20
    mov x2, sp
    mov x3, x22
    mov w4, #2
    bl _cmd_run
    bl _gc_forget
    mov x0, x26
    mov w1, w27
    bl _gc_swap
    ADR x28, _bx                    ; a command may have looked at another level
    str x19, [x28, #BX_LVL]
9:  LEAVE

; cb_setout(x0 cstr or 0, x1 record): its last output from now on, a copy
cb_setout:
    ENTER
    mov x20, x0
    mov x21, x1
    ldr x0, [x21, #CB_OUT]
    str xzr, [x21, #CB_OUT]
    bl _rt_free
    ldr w9, [x21, #CB_FLAGS]
    and w9, w9, #~(1<<CBF_RAWOUT)
    str w9, [x21, #CB_FLAGS]
    cbz x20, 9f
    mov x0, x20
    bl _strdup
    str x0, [x21, #CB_OUT]
9:  LEAVE

; ================================================================ running the command

; cb_ready(): what a command runs with, once: a CX of its own, so that a line that is just running stays as it is, and the
; callbacks of gamecmd.s, but for what is said
cb_ready:
    ADR x9, cb_cx
    ldr x9, [x9]
    cbz x9, 1f
    ret
1:  ENTER
    bl _cmd_new
    ADR x9, cb_cx
    str x0, [x9]
    bl _gc_kc
    mov x1, x0
    ADR x19, cb_kc
    mov x0, x19
    mov x2, #KC_OP+8*K_N
    bl _memcpy
    ldr x9, [x19, #KC_SAY]
    ADR x10, cb_oldsay
    str x9, [x10]
    ADR x9, cb_say
    str x9, [x19, #KC_SAY]
    LEAVE

; cb_say(user, x1 reader, x2 KM*, w3 SAY_*): KC_SAY while a block's command runs: feedback and errors are the block's last
; output, feedback also goes to the operators. Chat and whispers go their way (G command_block_output, _success)
cb_say:
    cmp w3, #SAY_ERR
    b.ls 1f
    cmp w3, #SAY_PLACE
    b.eq 1f
    ADR x9, cb_oldsay
    ldr x9, [x9]
    br x9
1:  ENTER 80+KM_SIZE                ; time_t, struct tm at 16, KM at 80
    mov x20, x2
    mov w21, w3
    ADR x28, _bx
    ADR x9, cb_lvl
    ldr x19, [x9]
    cbz x19, 9f
    str x19, [x28, #BX_LVL]
    ADR x9, cb_run
    ldr x23, [x9]
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ldr w9, [x1, #CB_FLAGS]
    tbz w9, #CBF_TRACK, 9f          ; CommandSource.NULL
    mov x24, x0
    mov x25, x1
    mov x0, x20
    ADR x1, cb_text
    mov x2, #TEXTMAX
    bl _msg_text
    ADR x0, cb_text
    bl cb_plain
    ; "[time] " in front
    mov x0, #0
    bl _time
    str x0, [sp]
    mov x0, sp
    add x1, sp, #16
    bl _localtime_r
    ADR x22, cb_line
    mov x0, x22
    mov x1, #32
    CSTR x2, "[%H:%M:%S] "
    add x3, sp, #16
    bl _strftime
    cmp w21, #SAY_PLACE
    b.ne 2f
    ldr x1, [x20, #KM_A+8]          ; the end of what was understood, the rest, then "here"
    mov x0, x22
    mov x2, #TEXTMAX+64
    bl _strlcat
    ldr x1, [x20, #KM_A+24]
    mov x0, x22
    mov x2, #TEXTMAX+64
    bl _strlcat
2:  ADR x1, cb_text
    mov x0, x22
    mov x2, #TEXTMAX+64
    bl _strlcat
    mov x0, x22
    mov x1, x25
    bl cb_setout
    mov x0, x24
    bl _lvl_be_changed
    ; CommandSourceStack.broadcastToAdmins
    cbnz w21, 9f
    RULE I_OUTPUT
    cbz w0, 9f
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    cbz w9, 9f                      ; the player is no operator
    ldr x0, [x20, #KM_KEY]
    bl cb_isquiet
    cbnz w0, 9f
    ADR x9, cb_cx
    ldr x0, [x9]
    bl _cmd_good
    ADR x9, cb_name
    cbz x1, 3f
    ldr x10, [x1, #CS_NAME]
    cmp x10, #0
    csel x9, x10, x9, ne
3:  add x0, sp, #80
    CSTR x10, "chat.type.admin"
    str x10, [x0, #KM_KEY]
    mov w10, #2
    mov w11, #-1
    stp w10, w11, [x0, #KM_N]
    mov x10, #A_STR
    stp x10, x9, [x0, #KM_A]
    mov x10, #A_MSG
    stp x10, x20, [x0, #KM_A+16]
    ADR x22, cb_line
    MOV32 w9, 0x6fa7c2              ; section sign, o: italic
    str w9, [x22]
    add x1, x22, #3
    mov x2, #TEXTMAX
    bl _msg_text
    mov x0, x22
    MOV32 w1, 0xaaaaaa
    bl cb_chat
9:  LEAVE
; cb_chat(cstr, w1 colour): a line in the player's chat
cb_chat:
    ADR x16, _gc_say_fn
    ldr x16, [x16]
    cbz x16, 1f
    br x16
1:  ret
; cb_isquiet(x0 key) -> w0 1 when only the one who asked hears that
cb_isquiet:
    ENTER
    mov x20, x0
    CSTR x1, "commands."
    mov x2, #9
    bl _strncmp
    cbnz w0, 8f
    add x20, x20, #9
    ADR x21, cb_quiet
1:  ldrb w9, [x21]
    cbz w9, 8f
    mov x0, x21
    mov x1, x20
    bl _strcmp
    cbz w0, 7f
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 1b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ the edit screen

; cb_may() -> w0 1: Player.canUseGameMasterBlocks: in creative mode and an operator. Leaf
cb_may:
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    mov w0, #0
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    ADR x10, _save_ws
    ldr w10, [x10, #WS_COMMANDS]
    cmp w9, #GM_CREATIVE
    ccmp w10, #0, #4, eq
    cset w0, ne
1:  ret
; _cb_view(LVL*, w1 x, w2 y, w3 z, x4 CV *out) -> w0 1: what the block there is set to. The texts stay until it changes. 0 none is
; there (then the screen closes)
FN _cb_view
    BXENTER
    PK x23, w1, w2, w3
    mov x24, x4
    GET x23
    mov w20, w0
    bl cb_mode
    tbnz w0, #31, 9f
    str w0, [x24, #CV_MODE]
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    mov x21, x0
    mov x22, x1
    GP w20, conditional
    cmp w0, #1
    cset w0, eq
    str w0, [x24, #CV_COND]
    ldr w9, [x22, #CB_FLAGS]
    ubfx w10, w9, #CBF_AUTO, #1
    and w11, w9, #1<<CBF_TRACK
    stp w10, w11, [x24, #CV_AUTO]
    tbz w9, #CBF_RAWOUT, 1f         ; from the saved component, which stays
    ldr x10, [x22, #CB_OUT]
    cbnz x10, 1f
    mov x0, x21
    CSTR x1, "LastOutput"
    ADR x2, cb_text
    mov w3, #TEXTMAX
    bl cb_comp
    cbz w0, 1f
    ADR x0, cb_text
    bl _strdup
    str x0, [x22, #CB_OUT]
1:  CSTR x11, ""
    ldp x9, x10, [x22, #CB_CMD]
    cmp x9, #0
    csel x9, x9, x11, ne
    cmp x10, #0
    csel x10, x10, x11, ne
    stp x9, x10, [x24, #CV_CMD]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _cb_edit(LVL*, w1 x, w2 y, w3 z, x4 const CV*) -> w0 1: the screen's Done: handleSetCommandBlock (G apply_command_block). It also
; says in the chat what happened. 0 the player may not, or no command block is there
FN _cb_edit
    BXENTER KM_SIZE+NW_SIZE+NV_SIZE
    mov x19, x0
    PK x23, w1, w2, w3
    mov x24, x4
    bl cb_may
    cbnz w0, 1f
    CSTR x0, "advMode.notAllowed"
    mov x1, #0
    b 8f
1:  GET x23
    mov w20, w0
    bl cb_mode
    tbnz w0, #31, 9f
    mov w21, w0                     ; the old mode
    mov x0, x23
    bl cb_at
    cbz x0, 9f
    ; the mode is the block, the condition its state. A new block would take the
    ; entity away with the old one, so what is in it goes over
    ldr w9, [x24, #CV_MODE]
    DEFN w0, command_block
    DEFN w10, repeating_command_block
    cmp w9, #CM_AUTO
    csel w0, w10, w0, eq
    DEFN w10, chain_command_block
    cmp w9, #CM_SEQUENCE
    csel w0, w10, w0, eq
    mov w22, w0
    GP w20, facing
    mov w2, w0
    mov w0, w22
    mov w1, #K_facing
    bl _bx_pset
    mov w1, #K_conditional
    ldr w2, [x24, #CV_COND]
    cmp w2, #0
    cset w2, ne
    bl _bx_pset
    cmp w0, w20
    b.eq 2f
    mov w22, w0
    add x0, sp, #KM_SIZE
    bl _nbtw_init
    mov x0, x23
    bl cb_at
    add x1, sp, #KM_SIZE
    CSTR x2, ""
    bl _be_write
    mov w4, w22
    UNP x23
    mov x0, x19
    mov w5, #UPD_CLIENTS
    bl _lvl_set
    mov w20, w22
    mov x0, x23
    bl cb_at
    cbz x0, 21f
    mov x25, x0
    add x0, sp, #KM_SIZE+NW_SIZE
    ldp x1, x2, [sp, #KM_SIZE+NW_BUF]
    bl _nbtr_root
    mov x0, x25
    add x1, sp, #KM_SIZE+NW_SIZE
    bl _be_load
21: add x0, sp, #KM_SIZE
    bl _nbtw_free
2:  mov x0, x23
    bl cb_at
    cbz x0, 9f
    mov x25, x0
    mov x26, x1
    ldr x0, [x26, #CB_CMD]
    str xzr, [x26, #CB_CMD]
    bl _rt_free
    str wzr, [x26, #CB_SUCC]
    ldr x0, [x24, #CV_CMD]
    cbz x0, 3f
    ldrb w9, [x0]
    cbz w9, 3f
    bl _strdup
    str x0, [x26, #CB_CMD]
3:  ldp w10, w11, [x24, #CV_AUTO]
    ldr w22, [x26, #CB_FLAGS]       ; as it was
    cmp w11, #0
    cset w11, ne
    cmp w10, #0
    cset w10, ne
    mov w9, w22
    bfi w9, w11, #CBF_TRACK, #1
    bfi w9, w10, #CBF_AUTO, #1
    str w9, [x26, #CB_FLAGS]
    cbnz w11, 4f
    mov x0, #0
    mov x1, x26
    bl cb_setout
4:  mov x0, x25
    bl _lvl_be_changed
    UNP x23
    mov x0, x19
    ubfx w4, w22, #CBF_AUTO, #1
    bl cb_first
    ldr w9, [x24, #CV_MODE]         ; onModeSwitch
    cmp w9, #CM_AUTO
    b.ne 5f
    cmp w21, #CM_AUTO
    b.eq 5f
    ldr w9, [x26, #CB_FLAGS]
    tst w9, #1<<CBF_POWERED | 1<<CBF_AUTO
    b.eq 5f
    bl cb_mark
    bl cb_schedule
5:  UNP x23
    mov x0, x19
    bl _blk_contents
    ldr x1, [x26, #CB_CMD]
    cbz x1, 7f
    RULE I_WORK
    CSTR x9, "advMode.setCommand.disabled"
    CSTR x10, "advMode.setCommand.success"
    cmp w0, #0
    csel x0, x10, x9, ne
    bl 6f
7:  mov w0, #1
    LEAVE
8:  bl 6f
9:  mov w0, #0
    LEAVE
6:  stp x29, x30, [sp, #-16]!       ; says the message x0 with x1 in it
    mov x29, sp
    add x9, sp, #16
    str x0, [x9, #KM_KEY]
    cmp x1, #0
    cset w10, ne
    mov w11, #-1
    stp w10, w11, [x9, #KM_N]
    mov x10, #A_STR
    stp x10, x1, [x9, #KM_A]
    mov x0, x9
    ADR x1, cb_text
    mov x2, #TEXTMAX
    bl _msg_text
    ADR x0, cb_text
    MOV32 w1, 0xffffff
    bl cb_chat
    ldp x29, x30, [sp], #16
    ret
