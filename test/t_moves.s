; Worlds that change their layout or their player, and what is left when the game is killed on the way:
;   ASFLAGS=-Ibuild/gen TN=moves tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher
; Needs build/pack, prints SKIP without it. Worlds are made in build/t_moves, which is emptied first; test/moves_check.py edits and
; checks them. Rules for the player: Horizon's save.rs (read_with_registry) and playerdata.rs (load_owner, migrate_owner).
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,chunk,8,3
.zerofill __DATA,__bss,done,4,2         ; calls that change a folder so far
.data
.p2align 3
stop_at: .long -1                       ; which of them ends the program: 2n before, 2n+1 after it
fail_at: .long -1                       ; which of them does not work
account: .quad 0xefcdab8967452301, 0xefcdab8967452301
.text
; The calls of save.s and rt.s that change a folder come here first
.macro SHIM name
FN \name
    ENTER 16
    mov x19, x0
    mov x20, x1
    ADR x21, done
    ldr w22, [x21]
    add w9, w22, #1
    str w9, [x21]
    ADR x9, stop_at
    ldp w23, w24, [x9]
    cmp w23, w22, lsl #1
    b.eq 8f
    cmp w24, w22
    b.eq 7f
.ifc \name, _mkdir
    mov w0, #-2                         ; AT_FDCWD
    mov x1, x19
    uxth w9, w20
    str x9, [sp]
    mov w2, w9
    bl _mkdirat
.endif
.ifc \name, _rename
    mov w0, #-2
    mov x1, x19
    mov w2, #-2
    mov x3, x20
    bl _renameat
.endif
.ifc \name, _link
    mov w0, #-2
    mov x1, x19
    mov w2, #-2
    mov x3, x20
    mov w4, #0
    bl _linkat
.endif
.ifc \name, _unlink
    mov w0, #-2
    mov x1, x19
    mov w2, #0
    bl _unlinkat
.endif
.ifc \name, _rmdir
    mov w0, #-2
    mov x1, x19
    mov w2, #0x80                       ; AT_REMOVEDIR
    bl _unlinkat
.endif
    lsl w9, w22, #1
    add w9, w9, #1
    cmp w23, w9
    b.eq 8f
    b 9f
7:  bl ___error
    mov w9, #13                         ; EACCES
    str w9, [x0]
    mov w0, #-1
    b 9f
8:  mov w0, #9
    bl __exit
9:  LEAVE
.endm
    SHIM _mkdir
    SHIM _rename
    SHIM _link
    SHIM _unlink
    SHIM _rmdir

.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro PY step, dir, name
    CSTR x0, "exit $(python3 test/moves_check.py \step build/t_moves/\dir >&2; echo $?)"
    bl _system
    lsr w0, w0, #8
    IS 0, "\name"
.endm
.macro SH text
    CSTR x0, "\text"
    bl _system
.endm
.macro OPEN dir, name, want=0
    CSTR x0, "build/t_moves/\dir"
    CKCALL _save_init
    IS \want, "\name"
.endm
.macro LOAD name, want=1
    ADR x0, ld
    CKCALL _save_load_level
    IS \want, "\name"
.endm
.macro SAVE name
    ADR x0, ld
    CKCALL _save_level
    IS 0, "\name"
.endm
.macro X_IS v, name                     ; where the player is
    ADR x9, ld+LD_PLAYER+PL_POS
    ldr d0, [x9]
    fcvtzs w0, d0
    IS \v, "\name"
.endm
; OWNER account or 0, name
.macro OWNER id, name
.ifc \id, 0
    mov x0, #0
.else
    ADR x0, \id
.endif
    CSTR x1, "\name"
    CKCALL _save_owner
.endm
; everything(w0 number): the open world has its seed, player and chunk
everything:
    ENTER
    uxtw x20, w0
    CKCALL _save_foreign
    IS 0, "it is ours", x20
    ADR x19, ld
    mov x0, x19
    mov x1, #LD_SIZE
    bl _bzero
    mov x0, x19
    CKCALL _save_load_level
    IS 1, "its level loads", x20
    ldr x0, [x19, #LD_SEED]
    IS 77, "its seed", x20
    ldr x0, [x19, #LD_TIME]
    IS 1234, "its time", x20
    ldr d0, [x19, #LD_PLAYER+PL_POS]
    fmov d1, #8.5
    fcmp d0, d1
    cset x0, eq
    CHECK "its player", x20
    ADR x9, chunk
    ldr x0, [x9]
    CKCALL _save_load_chunk
    IS 1, "its chunk", x20
    mov x0, x19
    CKCALL _save_level
    IS 0, "it can be saved", x20
    CKCALL _save_close
    LEAVE

FN _main
    ENTER 80
    mov w0, #100
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "moves: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    SH "rm -rf build/t_moves; mkdir -p build/t_moves"
    mov w0, #1
    mov w1, #2
    bl _chunk_new
    ADR x9, chunk
    str x0, [x9]
    mov x20, x0

    ; Paths
    mov x0, sp
    mov x1, #80
    mov w2, #SP_REGION
    mov x3, #0
    CKCALL _save_path
    IS -1, "no path without a world"
    ldrb w0, [sp]
    IS 0, "but an empty one"
    OPEN old, "a new world"
    mov x0, sp
    mov x1, #80
    mov w2, #SP_ENTITIES
    CSTR x3, "r.1.2.mca"
    CKCALL _save_path
    IS 67, "length of a path"
    mov x0, sp
    CSTR x1, "build/t_moves/old/dimensions/minecraft/overworld/entities/r.1.2.mca"
    bl _strcmp
    IS 0, "a path"
    mov x0, sp
    mov x1, #67
    mov w2, #SP_ENTITIES
    CSTR x3, "r.1.2.mca"
    CKCALL _save_path
    IS -1, "a path that does not fit"

    ; A world in the old layout
    ADR x19, ld
    mov x9, #77
    str x9, [x19, #LD_SEED]
    mov x9, #1234
    str x9, [x19, #LD_TIME]
    fmov d0, #8.5
    str d0, [x19, #LD_PLAYER+PL_POS]
    ADR x0, ld+LD_PLAYER
    CSTR x1, "alt"
    mov w2, #GM_CREATIVE
    mov w3, #2
    mov w4, #0
    mov w5, #0
    CKCALL _save_new
    mov x0, x20
    CKCALL _save_chunk
    IS 0, "save a chunk"
    SAVE "save the world"
    CKCALL _save_close
    PY old, old, "make it an old one"

    ; Killed before and after every step of opening and saving it, until one gets through
    mov w21, #0
2:  SH "rm -rf build/t_moves/w; cp -R build/t_moves/old build/t_moves/w"
    mov x0, #0
    bl _fflush
    bl _fork
    cbnz w0, 3f
    ADR x9, stop_at
    str w21, [x9]
    ADR x9, done
    str wzr, [x9]
    CSTR x0, "build/t_moves/w"
    bl _save_init
    cbnz w0, 21f
    ADR x0, ld
    bl _save_load_level
    ADR x0, ld
    bl _save_level
    cbnz w0, 21f
    bl _save_close
    mov w0, #0
    bl __exit
21: mov w0, #1
    bl __exit
3:  add x1, sp, #64
    mov w2, #0
    bl _waitpid
    ldr w22, [sp, #64]
    lsr w22, w22, #8
    cbz w22, 4f
    mov w0, w22
    uxtw x23, w21
    IS 9, "the child was killed", x23
    str x23, [sp]
    str x23, [sp, #8]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "build/t_moves/killed_%lld"
    bl _snprintf
    CSTR x0, "build/t_moves/w"
    add x1, sp, #16
    mov w2, #0
    mov w3, #0
    bl _clonefile                       ; how it was left
    IS 0, "keep a copy", x23
    CSTR x0, "build/t_moves/w"
    CKCALL _save_init
    IS 0, "it opens again", x23
    mov w0, w21
    bl everything
    str x23, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "build/t_moves/after_%lld"
    bl _snprintf
    CSTR x0, "build/t_moves/w"
    add x1, sp, #16
    bl _rename
    add w21, w21, #1
    cmp w21, #200
    b.lo 2b
4:  cmp w21, #200
    cset x0, lo
    CHECK "one gets through", #0
    PY all, ., "what the kills left, and the end of it"

    ; A step that does not work: no world is open, nothing is lost, and the next start does it
    mov w21, #0
5:  SH "rm -rf build/t_moves/w; cp -R build/t_moves/old build/t_moves/w"
    ADR x9, done
    str wzr, [x9]
    ADR x9, fail_at
    str w21, [x9]
    CSTR x0, "build/t_moves/w"
    bl _save_init
    mov w22, w0
    ADR x9, fail_at
    mov w10, #-1
    str w10, [x9]
    ADR x9, done
    ldr w23, [x9]
    bl _save_close
    OPEN w, "it opens after a failure"
    uxtw x0, w21
    bl everything
    cmn w22, #3
    cinc w24, w24, eq
    add w21, w21, #1
    cmp w21, w23
    b.lo 5b
    cmp w24, #0
    cset x0, ne
    CHECK "a failure was reported", #0

    ; Chunks in both places
    SH "rm -rf build/t_moves/w; cp -R build/t_moves/old build/t_moves/w"
    PY both, w, "chunks in both places"
    OPEN w, "are refused", -4
    PY stillboth, w, "and both stay"

    ; Only level.dat_old
    SH "rm -rf build/t_moves/w; cp -R build/t_moves/after_0 build/t_moves/w"
    PY onlyold, w, "a save that was cut off"
    OPEN w, "opens"
    mov w0, #0
    bl everything

    ; The player gets an account
    OWNER account, "Player"
    OPEN w, "open it with an account"
    LOAD "its offline player is found"
    X_IS 8, "and is where it was"
    OWNER 0, "Notch"                    ; counts from the next world on
    SAVE "saved for the account"
    SAVE "and once more"
    PY account, w, "the account has the player"
    OWNER account, "Player"
    PY newer, w, "the account's file is newer"
    OPEN w, "open that"
    LOAD "load that"
    X_IS 30, "the newer one counts"
    PY older, w, "the account's file is older"
    LOAD "load that too"
    X_IS 20, "the newer one is the offline player's"
    PY other, w, "level.dat names somebody else"
    LOAD "load somebody else's world"
    X_IS 40, "the world's player counts"
    SAVE "save it"
    PY otherkept, w, "under the own name, the other file stays"
    PY othergone, w, "that file is missing"
    LOAD "load without it"
    X_IS 60, "the own file counts"
    PY server, w, "a world from a server"
    LOAD "the player is new there", 2
    ADR x9, ld+LD_PLAYER+PL_MODE
    ldr w0, [x9]
    IS GM_CREATIVE, "with the world's mode"
    ADR x0, nv
    CKCALL _save_player_nbt
    IS 0, "and nobody's entries"
    fmov d0, #30.0
    fmov d1, #10.0
    fadd d0, d0, d1
    ADR x9, ld+LD_PLAYER+PL_POS
    str d0, [x9]
    SAVE "save the new player"
    PY otherkept, w, "the other player stays"
    PY broken, w, "the own file is damaged"
    LOAD "that is not saved over", 0
    PY isbroken, w, "it is as it was"
    CKCALL _save_close

    ; Another offline name
    SH "rm -rf build/t_moves/w; cp -R build/t_moves/after_0 build/t_moves/w"
    OWNER 0, "Notch"
    OPEN w, "open it under another name"
    LOAD "the world's player is found"
    SAVE "save it under that name"
    PY notch, w, "its file has that name's UUID"
    CKCALL _save_close
    CSTR x0, "moves"
    bl _t_done
9:  LEAVE
.zerofill __DATA,__bss,nv,48,4
