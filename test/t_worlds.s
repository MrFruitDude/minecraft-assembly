; Two worlds in one run: names and settings of level.dat, _save_close, and that nothing of the first gets into the second.
;   ASFLAGS=-Ibuild/gen TN=worlds tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher
; Needs build/pack, prints SKIP without it. Worlds go to build/t_worlds/{a,b}, which are emptied first. test/worlds_check.py
; edits and reads the files with a reader of its own. Rules: Horizon's save.rs (LevelDat, read_root, apply_player).
.include "test.inc"
.include "parity.inc"

.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,name,256,4
.zerofill __DATA,__bss,hash,8,3
.zerofill __DATA,__bss,fired,4,2
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro PY step, dir, name, want=0       ; the exit code of worlds_check.py
    CSTR x0, "exit $(python3 test/worlds_check.py \step build/t_worlds/\dir >&2; echo $?)"
    bl _system
    lsr w0, w0, #8
    IS \want, "\name"
.endm
.macro NAME_IS text, name
    ADR x0, name
    mov x1, #256
    CKCALL _save_name
    ADR x0, name
    CSTR x1, "\text"
    bl _strcmp
    IS 0, "\name"
.endm
.macro SAVE name, want=0
    ADR x0, ld
    CKCALL _save_level
    IS \want, "\name"
.endm
.macro LOAD name, want=1
    ADR x0, ld
    CKCALL _save_load_level
    IS \want, "\name"
.endm
.macro MODE_IS v, name
    ADR x9, ld+LD_PLAYER+PL_MODE
    ldr w0, [x9]
    IS \v, "\name"
.endm
.macro SETMODE v
    ADR x9, ld+LD_PLAYER+PL_MODE
    mov w10, #\v
    str w10, [x9]
.endm

putpacks:                               ; the packs hook
    ENTER
    mov x19, x0
    CSTR x1, "DataPacks"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "Enabled"
    CSTR x2, "mine"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    LEAVE

count:                                  ; the block event hook
    ADR x9, fired
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w0, #1
    ret
; tick() -> w0 block events that ran
tick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, fired
    str wzr, [x9]
    ADR x0, _lvl_main
    bl _lvl_tick
    ADR x9, fired
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
event:                                  ; one waits in chunk 3, 4
    ADR x0, _lvl_main
    mov w1, #50
    mov w2, #70
    mov w3, #70
    mov w4, #0
    mov w5, #1
    mov w6, #2
    b _lvl_block_event

FN _main
    ENTER 16
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "worlds: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    CSTR x0, "rm -rf build/t_worlds/a build/t_worlds/b"
    bl _system

    ; Before any world is open
    CKCALL _save_close
    SAVE "nothing is saved without a world", -1

    ; A new world
    CSTR x0, "build/t_worlds/a"
    CKCALL _save_init
    IS 0, "open a"
    CKCALL _save_foreign
    IS 0, "no level.dat yet"
    NAME_IS "World", "a world without a name"
    ADR x0, ld+LD_PLAYER
    CSTR x1, "Welt \360\237\230\200"
    mov w2, #GM_CREATIVE
    mov w3, #3
    mov w4, #1
    mov w5, #1
    CKCALL _save_new
    MODE_IS GM_CREATIVE, "the player has the mode"
    NAME_IS "Welt \360\237\230\200", "the new name"
    ADR x0, name                        ; not enough room: whole characters only
    mov x1, #8
    CKCALL _save_name
    IS 5, "a long name is cut before the character"
    SAVE "save a"
    PY new, a, "level.dat of the new world"
    SAVE "save a again"
    PY new, a, "level.dat after a second save"
    CKCALL _save_foreign
    IS 0, "written by this game"
    PY foreign, a, "another game saves it"
    CKCALL _save_foreign
    IS 0, "written by another game"
    PY dropped, a, "without our entry"
    CKCALL _save_foreign
    IS 0, "written by a game that drops our entry"
    PY older, a, "an older version"
    CKCALL _save_foreign
    IS 2, "written by an older version"
    PY flat, a, "a flat world"
    CKCALL _save_foreign
    IS 3, "a flat world"
    PY notflat, a, "not flat"
    PY broken, a, "a broken level.dat"
    CKCALL _save_foreign
    IS -1, "a broken level.dat"
    PY back, a, "ours again"
    LOAD "the player is in the overworld"
    PY nether, a, "the player is in the Nether"
    LOAD "a player in the Nether is not put into the overworld", 0
    ADR x9, _save_elsewhere
    ldr w0, [x9]
    IS 1, "and that is why"
    PY end, a, "the player is in the End"
    LOAD "nor one in the End", 0
    ADR x9, _save_elsewhere
    ldr w0, [x9]
    IS 2, "and that is why, too"
    PY overworld, a, "the player says it is in the overworld"
    LOAD "a player who says so", 1
    ADR x9, _save_elsewhere
    ldr w0, [x9]
    IS 0, "no reason is left"
    PY nowhere, a, "the player as before"

    ; Renamed, with unknown entries at every level
    PY rename, a, "rename"
    LOAD "load the renamed world"
    ADR x0, nv
    CSTR x1, "somemod:data"
    CKCALL _save_level_get
    IS 10, "an entry of the loaded level.dat"
    ADR x0, nv
    CSTR x1, "somemod:not"
    CKCALL _save_level_get
    IS 0, "one it has not"
    NAME_IS "Umbenannt \303\251\342\202\254\360\237\230\200", "the changed name"
    GOT x9, _port_cool
    mov w10, #7
    str w10, [x9]
    SAVE "save the renamed world"
    ADR x0, nw                          ; the player's compound alone is what the file has
    CKCALL _nbtw_init
    ADR x0, nw
    ADR x1, ld+LD_PLAYER
    CKCALL _save_player_put
    IS 1, "the player's compound"
    CSTR x0, "build/t_worlds/player.nbt"
    CSTR x1, "wb"
    bl _fopen
    mov x19, x0
    ADR x9, nw
    ldp x0, x2, [x9]
    mov x1, #1
    mov x3, x19
    bl _fwrite
    mov x0, x19
    bl _fclose
    ADR x0, nw
    CKCALL _nbtw_free
    PY player, a, "it is byte for byte what the file has"
    GOT x9, _port_cool
    str wzr, [x9]
    PY renamed, a, "name and unknown entries after a save"
    LOAD "load again"
    GOT x9, _port_cool
    ldr w0, [x9]
    IS 7, "how long no portal takes the player"
    SAVE "save again"
    PY renamed, a, "name and unknown entries after two saves"

    ; DataPacks: the loaded one stays, unless somebody writes it
    PY packs, a, "packs in level.dat"
    LOAD "load it with packs"
    ADR x0, nv
    CSTR x1, "DataPacks"
    CKCALL _save_level_get
    IS 10, "they can be read"
    SAVE "save the packs"
    PY packs0, a, "the loaded packs are still there"
    ADR x9, _save_packs_fn
    ADR x10, putpacks
    str x10, [x9]
    SAVE "save other packs"
    PY packs1, a, "the written ones, once"
    ADR x9, _save_packs_fn
    str xzr, [x9]

    ; GameType and playerGameType
    PY is1, a, "both modes are creative"
    SETMODE 0
    SAVE "save as survival"
    PY is0, a, "both modes follow the player"
    PY mode01, a, "modes that differ"
    LOAD "load modes that differ"
    MODE_IS 1, "the player's own mode wins"
    PY mode1-, a, "a player without a mode"
    SETMODE 0
    LOAD "load a player without a mode"
    MODE_IS 1, "the level's mode counts then"
    SAVE "save that"
    PY is1, a, "both are there again"

    ; State that must not survive: a chunk nobody may save over, the world's own state, a block event
    mov w0, #3
    mov w1, #4
    bl _chunk_new
    mov x19, x0
    mov x0, x19
    CKCALL _save_chunk
    IS 0, "save a chunk"
    PY unknown, a, "a chunk with an unknown block"
    mov x0, x19
    CKCALL _save_load_chunk
    IS -2, "it is not readable"
    mov x0, x19
    CKCALL _save_chunk
    IS -1, "and may not be saved over"
    ADR x9, _save_unknown
    ldr x0, [x9]
    cmp x0, #0
    cset x0, ne
    CHECK "unknown blocks are counted", #0
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_RAINING]
    str w10, [x9, #WS_HASSPAWN]
    str w10, [x9, #WS_LOCKED]
    str w10, [x9, #WS_SPAWN]
    ADR x9, _lvl_hooks
    ADR x10, count
    str x10, [x9, #4*8]
    mov w20, #0                         ; it ticks only with all its neighbours
1:  mov w9, #3
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    add w0, w11, #2
    add w1, w10, #3
    mov x9, x19
    cmp w20, #4
    b.eq 2f
    bl _chunk_new
    mov x9, x0
2:  mov w10, #CS_GENERATED
    str w10, [x9, #CH_STATE]
    mov x0, x9
    bl _world_insert
    add w20, w20, #1
    cmp w20, #9
    b.ne 1b
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl event
    bl tick
    IS 1, "a block event runs"
    bl event

    ; The lock, and closing
    PY lock, a, "the lock is held while the world is open", 3
    CKCALL _save_close
    PY lock, a, "the lock is free after closing"
    CKCALL _save_close
    PY lock, a, "closing twice does nothing"
    CKCALL _lvl_reset
    bl tick
    IS 0, "no block event of the old world"
    CSTR x0, "rm -rf build/t_worlds/gone; mv build/t_worlds/a build/t_worlds/gone"
    bl _system
    SAVE "nothing is saved after closing", -1
    mov x0, x19
    CKCALL _save_chunk
    IS -1, "no chunk is saved after closing"
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    bl _nbtw_end
    CSTR x0, "weather"
    mov x1, x20
    ADR x2, hash
    CKCALL _save_dat_write
    IS -1, "no data file is saved after closing"
    CSTR x0, "build/t_worlds/a"
    mov w1, #0
    bl _access
    IS -1, "the old folder does not come back"
    ADR x0, nv
    CKCALL _save_player_nbt
    IS 0, "no player of the old world"
    NAME_IS "World", "no name of the old world"

    ; The second world
    CSTR x0, "build/t_worlds/b"
    CKCALL _save_init
    IS 0, "open b"
    ADR x9, _save_ws
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ldp x14, x15, [x9, #32]
    orr x10, x10, x11
    orr x10, x10, x14
    orr x10, x10, x15
    ldp x14, x15, [x9, #48]
    orr x10, x10, x14
    orr x10, x10, x15
    lsr x14, x13, #32                   ; WS_DIFFICULTY is 2, normal
    eor x14, x14, #2
    orr x10, x10, x14
    orr x10, x10, x12
    orr w10, w10, w13
    cmp x10, #0
    cset x0, eq
    CHECK "the world's own state starts new", #0
    ADR x0, ld
    mov x1, #LD_SIZE
    bl _bzero
    ADR x0, ld+LD_PLAYER
    CSTR x1, "B"
    mov w2, #0
    mov w3, #1
    mov w4, #0
    mov w5, #0
    CKCALL _save_new
    SAVE "save b"
    PY b, b, "nothing of a is in b"
    mov x0, x19
    CKCALL _save_chunk
    IS 0, "the same chunk can be saved in b"

    ; A world that somebody else has open: refused, and nothing may be written there
    CSTR x0, "build/t_worlds/gone/session.lock"
    mov w1, #2
    bl _open
    mov w21, w0
    mov w1, #6
    bl _flock
    IS 0, "take the lock of a"
    CSTR x0, "build/t_worlds/gone"
    CKCALL _save_init
    IS -2, "a is open elsewhere"
    SAVE "nothing is saved in a world that is open elsewhere", -1
    PY is1, gone, "a is as it was"
    PY lock, b, "b was closed by that"
    mov w0, w21
    bl _close
    PY oldlayout, gone, "the layout before 26.4.1"
    PY twins, gone, "the same after another game saved it"
    CSTR x0, "build/t_worlds/twin"
    CKCALL _save_init
    IS 0, "open our old layout after another game"
    PY newlayout, twin, "its folders are moved too"
    CKCALL _save_foreign
    IS 0, "it may be opened"
    CSTR x0, "build/t_worlds/twin2"
    CKCALL _save_init
    IS -4, "chunks in both places: refused the first time"
    PY apart, twin2, "and left alone"
    CSTR x0, "build/t_worlds/gone"
    CKCALL _save_init
    IS 0, "open a again"
    PY newlayout, gone, "its folders are where they belong"
    CKCALL _save_foreign
    IS 0, "the old layout is ours"
    LOAD "load a again"
    NAME_IS "Umbenannt \303\251\342\202\254\360\237\230\200", "a has its name"
    MODE_IS 1, "a has its player"
    SAVE "save it in the new layout"
    PY renamed, gone, "with all unknown entries"
    LOAD "load the new layout"
    CKCALL _save_close
    CSTR x0, "worlds"
    bl _t_done
9:  LEAVE
