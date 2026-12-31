; The world's own state through level.dat and data/minecraft/*.dat, with the real rules (options.s) and random
; sequences (loot.s):
;   TN=wstate ASFLAGS=-Ibuild/gen tools/t.sh <MODS without main, and wstate>
; The world goes to build/t_wstate/world, which is emptied first; test/wstate_check.py reads the files with a reader
; of its own. Needs build/pack, prints SKIP without it. Names and types: save.rs build_level_files, gamerules.rs to_nbt, random_sequences.rs to_nbt.
.include "test.inc"
.include "parity.inc"

.set SQ_SIZE, 32
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,want,WS_SIZE,4
.zerofill __DATA,__bss,rules,4*128,4
.zerofill __DATA,__bss,rules2,4*128,4
.zerofill __DATA,__bss,sq,SQ_SIZE,4
.zerofill __DATA,__bss,sq2,SQ_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4
.zerofill __DATA,__bss,hash,8,3
.zerofill __DATA,__bss,st,144,4
.section __DATA,__const
.p2align 3
values:                                 ; a WS
    .quad 123456789012
    .long 0, 5000, 77777, 1, 0, 3, 1, 1, 1, 1
    .long -100, 71, 2000
    .float 90.0, -12.5
    .long 0
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro RULE arr, name, value            ; sets it
    CSTR x0, "\name"
    bl _rule_find
    mov w1, w0
    ADR x0, \arr
    mov x2, #\value
    CKCALL _rule_set
.endm
.macro RULE_IS arr, name, value
    CSTR x0, "\name"
    bl _rule_find
    ADR x9, \arr
    ldr w0, [x9, w0, uxtw #2]
    IS \value, "\name"
.endm
same_ws:
    ENTER
    mov w19, w0
    ADR x0, _save_ws
    ADR x1, want
    mov x2, #68                         ; without the padding
    bl _memcmp
    IS 0, "the world state came back", x19
    LEAVE

FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "wstate: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    CSTR x0, "rm -rf build/t_wstate/world"
    bl _system
    CSTR x0, "build/t_wstate/world"
    bl _save_init
    IS 0, "init"
    ADR x9, _save_ws
    ldr w0, [x9, #WS_DIFFICULTY]
    IS 2, "a new world is normal"
    ADR x0, rules
    bl _rules_init
    ADR x0, rules2
    bl _rules_init
    ADR x0, sq
    mov x1, #42
    bl _loot_seq_init
    ; nothing there yet: nothing changes
    ADR x0, rules
    ADR x1, sq
    CKCALL _ws_load
    RULE_IS rules, random_tick_speed, 3
    RULE rules, random_tick_speed, 17
    RULE rules, keep_inventory, 1
    RULE rules, "minecraft:advance_time", 0
    ADR x0, _save_ws
    ADR x1, values
    mov x2, #WS_SIZE
    bl _memcpy
    ADR x0, want
    ADR x1, values
    mov x2, #WS_SIZE
    bl _memcpy
    ADR x0, sq
    CSTR x1, "minecraft:blocks/gravel"
    bl _loot_seq_get
    bl _xr_long
    ADR x0, sq
    CSTR x1, "minecraft:entities/zombie"
    bl _loot_seq_get
    bl _xr_long
    ; what others have put into the files
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "somemod:rule"
    mov w2, #5
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "minecraft:overworld"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "total_ticks"
    mov x2, #1
    bl _nbtw_long
    mov x0, x20
    CSTR x1, "paused"
    mov w2, #1
    bl _nbtw_byte
    mov x0, x20
    bl _nbtw_end
    mov x0, x20
    bl _nbtw_end
.irp f, game_rules, world_clocks
    ADR x9, hash
    str xzr, [x9]
    CSTR x0, "\f"
    mov x1, x20
    ADR x2, hash
    CKCALL _save_dat_write
    IS 0, "\f by others"
.endr
    ; gamecmd.s has the pause from here on, so it has to be loaded; the day time stays that of the values
    mov x0, #0
    mov x1, #0
    CKCALL _ws_load
    ADR x9, values
    ldr x10, [x9, #WS_DAYTIME]
    ADR x9, _save_ws
    str x10, [x9, #WS_DAYTIME]
    ADR x9, ld
    mov x10, #42
    mov w11, #999
    stp x10, x11, [x9]
    mov w19, #0
1:  ADR x0, ld
    CKCALL _save_level
    IS 0, "level.dat", x19
    ADR x0, rules
    ADR x1, sq
    CKCALL _ws_save
    IS 0, "the files", x19
    CSTR x0, "build/t_wstate/world"
    bl _save_init
    ADR x0, ld
    CKCALL _save_load_level
    IS 1, "level.dat loads", x19
    ADR x0, rules2
    bl _rules_init
    ADR x0, sq2
    bl _loot_seq_free
    ADR x0, sq2
    mov x1, #42
    bl _loot_seq_init
    ADR x0, rules2
    ADR x1, sq2
    CKCALL _ws_load
    mov w0, w19
    bl same_ws
    ADR x0, rules
    ADR x1, rules2
    mov x2, #4*128
    bl _memcmp
    IS 0, "every rule", x19
    ; the sequences go on where they were
    ADR x0, sq2
    CSTR x1, "minecraft:blocks/gravel"
    bl _loot_seq_get
    ldp x21, x22, [x0]
    ADR x0, sq
    CSTR x1, "minecraft:blocks/gravel"
    bl _loot_seq_get
    ldp x9, x10, [x0]
    cmp x9, x21
    ccmp x10, x22, #0, eq
    cset x0, eq
    CHECK "a sequence goes on", x19
    ADR x0, nv
    CSTR x1, "game_rules"
    CKCALL _save_dat_read
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "somemod:rule"
    bl _nbtr_get
    IS 3, "a rule of a mod stays", x19
    ADR x0, nv
    CSTR x1, "world_clocks"
    CKCALL _save_dat_read
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "minecraft:overworld"
    bl _nbtr_get
    ADR x0, nv2
    ADR x1, nv2
    CSTR x2, "paused"
    bl _nbtr_get
    IS 1, "a paused clock stays paused", x19
    add w19, w19, #1
    cmp w19, #2
    b.ne 1b
    ; the same content is not written again
    ADR x0, rules
    ADR x1, sq
    CKCALL _ws_save
    CSTR x0, "touch -t 200001010000 build/t_wstate/world/data/minecraft/*.dat"
    bl _system
    ADR x9, _save_ws
    ldr w10, [x9, #WS_RAINTIME]
    sub w10, w10, #1
    str w10, [x9, #WS_RAINTIME]
    ADR x0, rules
    ADR x1, sq
    CKCALL _ws_save
    CSTR x0, "test $(find build/t_wstate/world/data/minecraft -newermt 2001-01-01 -name '*.dat' | tr -d '\\n') = build/t_wstate/world/data/minecraft/weather.dat"
    bl _system
    IS 0, "only the weather is written again"
    ; to and from the level
    ADR x0, _lvl_main
    CKCALL _ws_to_level
    ADR x9, _lvl_main
    ldr w0, [x9, #LVL_DIFFICULTY]
    IS 3, "difficulty in the level"
    ADR x9, _lvl_main
    ldr s0, [x9, #LVL_RAIN]
    fcvtzs w0, s0
    IS 1, "it rains"
    ADR x9, _lvl_main
    mov x10, #7
    str x10, [x9, #LVL_DAYTIME]
    mov x0, x9
    CKCALL _ws_from_level
    ADR x9, _save_ws
    ldr x0, [x9]
    IS 7, "day time from the level"
    CSTR x0, "python3 test/wstate_check.py build/t_wstate/world"
    bl _system
    IS 0, "read by another reader"
    CSTR x0, "wstate"
    bl _t_done
9:  LEAVE
