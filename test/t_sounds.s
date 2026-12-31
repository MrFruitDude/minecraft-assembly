; Tests for sounds.s. Nothing is played and no output device is opened. Run: tools/t.sh sounds
; Here: refusals and the registers of the callers. The files themselves are checked by test/sound_run.py, which this
; runs: they come from the player's own install (MCASM_MINECRAFT_DIR, else the default folder), are read in place and
; compared with afconvert.
.include "test.inc"
.include "sound.inc"

.set PATHS, 2048
.zerofill __DATA,__bss,dir,PATHS,3
.zerofill __DATA,__bss,cmd,2*PATHS,3
.zerofill __DATA,__bss,ds,DS_BYTES,3
.zerofill __DATA,__bss,sha,24,3
.zerofill __DATA,__bss,frames,4096,3
.text

FN _main
    ENTER 32
    CSTR x0, "mkdir -p build/t_sounds"
    bl _system
    ; A folder and a file that are not there: refused, and closing it all the same is fine, twice too
    ADR x0, ds
    CSTR x1, "build/t_sounds/nowhere"
    ADR x2, sha
    mov w3, #100
    CKCALL _sounds_open
    cmp w0, #0
    cset x0, eq
    CHECK "missing file", #0
    ADR x0, ds
    CKCALL _sounds_close
    ADR x0, ds
    CKCALL _sounds_close
    ADR x0, ds
    ldr w0, [x0, #DS_FD]
    cmn w0, #1
    cset x0, eq
    CHECK "closed", #0

    CSTR x0, "MCASM_MINECRAFT_DIR"
    bl _getenv
    cbz x0, 1f
    str x0, [sp]
    CSTR x2, "%s"
    b 2f
1:  CSTR x0, "HOME"
    bl _getenv
    cbz x0, 8f
    str x0, [sp]
    CSTR x2, "%s/Library/Application Support/minecraft"
2:  ADR x0, dir
    mov x1, #PATHS
    bl _snprintf
    ADR x9, dir
    str x9, [sp]
    ADR x0, cmd
    mov x1, #2*PATHS
    CSTR x2, "%s/assets/indexes/36.json"
    bl _snprintf
    ADR x0, cmd
    mov w1, #4                      ; R_OK
    bl _access
    cbnz w0, 8f
    ADR x9, dir
    str x9, [sp]
    ADR x0, cmd
    mov x1, #2*PATHS
    CSTR x2, "python3 -I test/sound_run.py sounds \"%s\""
    bl _snprintf
    ADR x0, cmd
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "sound_run.py sounds", #0
    b 9f
8:  CSTR x0, "SKIP: no Minecraft install with asset index 36\n"
    bl _printf
9:  CSTR x0, "sounds"
    bl _t_done
    LEAVE
