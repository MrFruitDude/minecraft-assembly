; Test of lists.s with worlds, a server list and status servers made by test/lists_mock.py (127.0.0.1 only,
; all in build/t_lists). Python looks at the files afterwards with its own NBT reader. Takes about 7 seconds:
; one server never answers.
;   tools/t.sh lists net netbuf netcrypt nbt rng json http pack assets font
; With the real save.s as well, a world made, saved, renamed and loaded again:
;   ASFLAGS="-Wa,-defsym,SAVE=1" tools/t.sh lists net netbuf netcrypt nbt rng json http pack assets font save \
;     blockent blocks gfx item jmath jobs level light mesher recipe stream world
; The atlas and the translations are stand-ins below.
.include "test.inc"
.include "ui.inc"
.ifdef SAVE
.include "contract.inc"
.endif
.set UI_NOTE, 152
.set ROW, 2048*4

.zerofill __DATA,__bss,_ui,UI_SIZE,4
.globl _ui
.zerofill __DATA,__bss,pixels,ROW*256,4
.zerofill __DATA,__bss,blanks,4,2
.zerofill __DATA,__bss,touches,4,2
.zerofill __DATA,__bss,line,1024,4
.zerofill __DATA,__bss,ports,8*4,4
.zerofill __DATA,__bss,buf,2048,4
.zerofill __DATA,__bss,num,16,4
.zerofill __DATA,__bss,cw,CW_SIZE,4

; ---- stand-ins
FN _gui_blank                       ; 128 places, 32 in a row
    ADR x9, blanks
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w11, w10, #31
    lsr w12, w10, #5
    lsl w11, w11, #6
    lsl w12, w12, #6
    strh w11, [x2]
    strh w12, [x2, #2]
    strh w0, [x2, #4]
    strh w1, [x2, #6]
    ADR x0, pixels
    mov x13, #ROW
    madd x0, x12, x13, x0
    add x0, x0, x11, lsl #2
    ret
FN _gui_touch
    ADR x9, touches
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _gui_tr
    ret

; ---- helpers
.macro PSTR text
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__const
    .quad Lpstr\@
.endm
; same(x0 cstr or 0, x1 cstr) -> x0 1 when equal
same:
    stp x29, x30, [sp, #-16]!
    cbz x0, 1f
    bl _strcmp
    cmp w0, #0
    cset x0, eq
1:  ldp x29, x30, [sp], #16
    ret
.macro SAME text, name, idx=#0
    CSTR x1, "\text"
    bl same
    CHECK "\name", \idx
.endm
.macro EQ reg, value, name, idx=#0
    MOV64 x9, \value
    cmp \reg, x9
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro EQW reg, value, name, idx=#0
    MOV32 w9, \value
    cmp \reg, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
; the files, seen by Python
.macro PY step
    CSTR x0, "python3 -I -B test/lists_mock.py check \step"
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "files: \step", #0
.endm
.macro ACTION code
    mov w0, #\code
    CKCALL _lists_action
.endm
.macro NOTED yes, name
    ADR x9, _ui
    ldr x9, [x9, #UI_NOTE]
    cmp x9, #0
    cset x0, \yes
    CHECK "\name", #0
.endm
; find(cstr folder) -> x0 WE* or 0
find:
    ENTER
    mov x19, x0
    ADR x9, _ui
    ldr x20, [x9, #UI_WORLDS]
    ldr w21, [x9, #UI_NWORLDS]
1:  cbz w21, 8f
    ldr x0, [x20, #WE_FOLDER]
    mov x1, x19
    bl _strcmp
    cbz w0, 9f
    add x20, x20, #WE_SIZE
    sub w21, w21, #1
    b 1b
8:  mov x20, #0
9:  mov x0, x20
    LEAVE
.macro FIND folder
    CSTR x0, "\folder"
    bl find
    mov x19, x0
    CHECK "\folder is listed", #0
.endm
; sv(w0 index) -> x19 SV*
.macro SV i
    ADR x9, _ui
    ldr x19, [x9, #UI_SERVERS]
    add x19, x19, #\i*SV_SIZE
.endm
; settle(w0 ms): polls until no server is pinging, or the time is over -> w0 how many still are
settle:
    ENTER
    mov w19, w0
1:  CKCALL _lists_poll
    ADR x9, _ui
    ldr x10, [x9, #UI_SERVERS]
    ldr w11, [x9, #UI_NSERVERS]
    mov w20, #0
2:  cbz w11, 3f
    ldr w12, [x10, #SV_STATUS]
    cmp w12, #0
    cinc w20, w20, eq
    add x10, x10, #SV_SIZE
    sub w11, w11, #1
    b 2b
3:  cbz w20, 9f
    mov w0, #5000
    bl _usleep
    subs w19, w19, #5
    b.gt 1b
9:  mov w0, w20
    LEAVE
; addr(w0 port index) -> buf "127.0.0.1:port"
addr:
    ENTER 16
    ADR x9, ports
    ldr w9, [x9, w0, uxtw #2]
    str x9, [sp]
    ADR x0, buf
    mov x1, #64
    CSTR x2, " 127.0.0.1:%d "
    bl _snprintf
    LEAVE
; color(IP* or 0) -> w0 its last pixel
color:
    ldrh w9, [x0]
    ldrh w10, [x0, #2]
    add w9, w9, #63
    add w10, w10, #63
    ADR x11, pixels
    mov w12, #2048
    madd w9, w10, w12, w9
    ldr w0, [x11, w9, uxtw #2]
    ret

FN _main
    ENTER
    bl pure
    bl start
    bl folders
    bl the_worlds
    bl the_servers
.ifdef SAVE
    bl with_save
.endif
    CSTR x0, "lists"
    bl _t_done
    LEAVE

start:
    ENTER 64
    CSTR x0, "exec python3 -I -B test/lists_mock.py serve"
    CSTR x1, "r"
    bl _popen
    mov x2, x0
    ADR x0, line
    mov w1, #1024
    bl _fgets
    cbnz x0, 1f
    CSTR x0, "the servers did not start"
    bl _rt_panic
1:  ADR x9, ports
    mov x10, sp
    mov w11, #7
2:  str x9, [x10], #8
    add x9, x9, #4
    subs w11, w11, #1
    b.ne 2b
    ADR x0, line
    CSTR x1, "%d %d %d %d %d %d %d"
    bl _sscanf
    EQW w0, 7, "ports"
    LEAVE

; ---------------------------------------------------------------- seeds and addresses

; Hashes from Java's rule in Python; numbers: java_character.rs and text.rs
.macro SEED text, value, found=1
    PSTR "\text"
    .quad \value, \found
.endm
.section __DATA,__const
.p2align 3
seeds:
    SEED "0", 0
    SEED "  42\t", 42
    SEED "-42", -42
    SEED "+7", 7
    SEED "007", 7
    SEED "-0", 0
    SEED "9223372036854775807", 0x7fffffffffffffff
    SEED "-9223372036854775808", 0x8000000000000000
    SEED "9223372036854775808", -1773151197
    SEED "-9223372036854775809", 1304595159
    SEED "99999999999999999999999", -1845299751
    SEED "\331\241\331\242", 12             ; Arabic digits
    SEED "\357\274\223", 3                  ; a fullwidth digit
    SEED "hello", 99162322
    SEED " North Carolina ", -343522682
    SEED "-", 45
    SEED "+", 43
    SEED "+-1", 42767
    SEED "1 2", 48131
    SEED "12a", 48736
    SEED "\303\251", 233
    SEED "\360\237\230\200 seed", -1297246450
    SEED "", 0x1111, 0
    SEED " \t ", 0x1111, 0
    .quad 0

.macro HOST typed, host, port
    PSTR "\typed"
    PSTR "\host"
    .quad \port
.endm
; servers.rs parse_address_parts, parse_port, idn_accepts. Port -1: no address
.p2align 3
hosts:
    HOST "localhost", "localhost", 25565
    HOST " example.org:1234 ", "example.org", 1234
    HOST "example.org:", "example.org", 25565
    HOST "example.org.:0", "example.org.", 0
    HOST "example.org:65535", "example.org", 65535
    HOST "example.org:00080", "example.org", 80
    HOST "example.org:-0", "example.org", 0
    HOST "example.org:65536", "", -1
    HOST "example.org:-1", "", -1
    HOST "example.org:+1", "", -1
    HOST "example.org:1x", "", -1
    HOST "example.org:99999999999999999999", "", -1
    HOST ":25565", "", -1
    HOST "", "", -1
    HOST "[::1]:77", "::1", 77
    HOST "[::1]", "::1", 25565
    HOST "[::1]:", "::1", 25565
    HOST "[::1]:-0", "", -1
    HOST "[::1]x", "", -1
    HOST "[::1", "", -1
    HOST "[host]:1", "", -1
    HOST "2001:db8::2", "2001:db8::2", 25565
    HOST "me@play.example:5?x=1", "play.example", 5
    HOST "a..b", "", -1
    HOST ".a", "", -1
    HOST "a..", "", -1
    HOST ".", ".", 25565
    HOST "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabc.d", "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabc.d", 25565
    HOST "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcd.d", "", -1
    .quad 0
.text
pure:
    ENTER
    ADR x19, seeds
    mov w20, #0
1:  ldr x0, [x19]
    cbz x0, 2f
    ADR x1, num
    mov x9, #0x1111
    str x9, [x1]
    CKCALL _lists_seed
    ldp x9, x10, [x19, #8]
    ADR x11, num
    ldr x11, [x11]
    cmp x11, x9
    ccmp w0, w10, #0, eq
    cset x0, eq
    CHECK "seed", x20
    add x19, x19, #24
    add w20, w20, #1
    b 1b
2:  ADR x19, hosts
    mov w20, #0
3:  ldr x0, [x19]
    cbz x0, 9f
    ADR x1, buf
    mov x2, #256
    ADR x3, num
    CKCALL _lists_addr
    ldp x21, x22, [x19, #8]
    cmp x22, #0
    cset w9, ge
    cmp w9, w0
    cset x0, eq
    CHECK "address or not", x20
    tbnz x22, #63, 4f
    ADR x0, buf
    mov x1, x21
    bl same
    CHECK "host", x20
    ADR x9, num
    ldr w9, [x9]
    cmp w9, w22
    cset x0, eq
    CHECK "port", x20
4:  add x19, x19, #24
    add w20, w20, #1
    b 3b
9:  ADR x1, buf
    CSTR x0, "example.org"
    mov x2, #11                     ; no room for the NUL
    ADR x3, num
    CKCALL _lists_addr
    EQW w0, 0, "a host too long"
    CSTR x0, "  \303\251 \360\237\230\200 x "
    ADR x1, buf
    mov x2, #64
    CKCALL _lists_name
    ADR x0, buf
    SAME "\303\251 \360\237\230\200 x", "a new world's name"
    CSTR x0, "ab\360\237\230\200"
    ADR x1, buf
    mov x2, #6
    CKCALL _lists_name
    ADR x0, buf
    SAME "ab", "cut after a whole character"
    CSTR x0, "  "
    ADR x1, buf
    mov x2, #64
    CKCALL _lists_name
    ADR x0, buf
    SAME "selectWorld.newWorld", "no name"
    LEAVE

; ---------------------------------------------------------------- new folders

; world_folder.rs's own examples, and what mkdir makes of them. In this order in one folder
.macro FOLDER name, folder
    PSTR "\name"
    PSTR "\folder"
.endm
.section __DATA,__const
.p2align 3
names:
    FOLDER "", "selectWorld_newWorld"       ; the stand-in's translation is the key
    FOLDER " \t ", "selectWorld_newWorld (1)"
    FOLDER "  Base  ", "Base"
    FOLDER "My.World/Test", "My_World_Test"
    FOLDER "Bob's world! #1", "Bob's world! #1"
    FOLDER "a:b*c?d", "a_b_c_d"
    FOLDER "con", "_con_"
    FOLDER "LPT1", "_LPT1_"
    FOLDER "Hello", "Hello"
    FOLDER "Hello", "Hello (1)"
    FOLDER "Hello", "Hello (2)"
    FOLDER "World (3)", "World (3)"
    FOLDER "World (3)", "World (4)"
    FOLDER "Mine ()", "World"
    FOLDER "Mine (99999999999)", "World (1)"
    FOLDER "..", "__"
    FOLDER "../../escape", "______escape"
    FOLDER "(5)", "(5)"
    FOLDER " (5)", "(5) (1)"
    FOLDER "x (0)", "x"
    FOLDER "\344\270\226\347\225\214", "\344\270\226\347\225\214"
    .quad 0
.text
folders:
    ENTER 1536
    CSTR x0, "build/t_lists/names"
    CKCALL _lists_init
    EQW w0, 0, "init"
    ADR x19, names
    mov w20, #0
1:  ldr x9, [x19]
    cbz x9, 3f
    ADR x0, cw
    str x9, [x0, #CW_NAME]
    ADR x1, buf
    mov x2, #1024
    CKCALL _lists_create
    cmp w0, #0
    cset x0, eq
    CHECK "a new folder", x20
    ADR x0, buf
    mov w1, #'/'
    bl _strrchr
    cbz x0, 2f
    add x0, x0, #1
    ldr x1, [x19, #8]
    bl same
2:  CHECK "its name", x20
    ADR x0, buf
    CSTR x1, "build/t_lists/names/saves/"
    mov x2, #26
    bl _strncmp
    cmp w0, #0
    cset x0, eq
    CHECK "its place", x20
    ADR x0, buf
    mov w1, #0
    bl _access
    cmp w0, #0
    cset x0, eq
    CHECK "it is there", x20
    add x19, x19, #16
    add w20, w20, #1
    b 1b
3:  mov x0, sp                      ; 300 letters: 255, then 251 and the count
    mov w1, #'a'
    mov x2, #300
    bl _memset
    strb wzr, [sp, #300]
    mov w20, #0
4:  mov x9, sp
    ADR x0, cw
    str x9, [x0, #CW_NAME]
    ADR x1, buf
    mov x2, #1024
    CKCALL _lists_create
    ADR x0, buf
    bl _strlen
    EQ x0, 26+255, "a long name is cut", x20
    add w20, w20, #1
    cmp w20, #2
    b.lo 4b
    ADR x0, buf
    add x0, x0, #26+250
    SAME "a (1)", "and counted"
    ; 200 characters of three bytes: allowed or not by the disk, there must be a folder
    mov x9, sp
    mov w10, #200
5:  mov w11, #0xb8e4
    strh w11, [x9], #2
    mov w11, #0x96
    strb w11, [x9], #1
    subs w10, w10, #1
    b.ne 5b
    strb wzr, [x9]
    ADR x0, cw
    ADR x1, buf
    mov x2, #1024
    CKCALL _lists_create
    EQW w0, 0, "a long name in another script"
    ADR x0, buf
    mov w1, #0
    bl _access
    EQW w0, 0, "it is there too"
    ADR x0, cw                      ; no room for the path: nothing stays behind
    CSTR x9, "Tight"
    str x9, [x0, #CW_NAME]
    ADR x1, buf
    mov x2, #31
    CKCALL _lists_create
    EQW w0, 0xffffffff, "a path too long"
    CSTR x0, "build/t_lists/names/saves/Tight"
    mov w1, #0
    bl _access
    EQW w0, 0xffffffff, "and no folder"
    NOTED ne, "with a reason"
    LEAVE

; ---------------------------------------------------------------- worlds
.section __DATA,__const
.p2align 3
.macro WORLD folder, name, ms, mode, flags
    PSTR "\folder"
    PSTR "\name"
    .quad \ms, \mode, \flags
.endm
; newest first. Flags: 1 hardcore, 2 cheats, 4 open elsewhere, 8 damaged. The FIFO has no time that counts
expect:
    WORLD "Beta", "Beta", 1800000000000, 0, 0
    WORLD "Alpha", "\303\204lpha one", 1700000000000, 1, 3
    WORLD "NoName", "World", 1600000000500, 2, 0
    WORLD "Empty name", "Empty name", 1550000000000, 0, 1
    WORLD "Cut", "Cut", 1500000000000, 0, 8
    WORLD "OldOnly", "OldOnly", 1450000000000, 0, 8
    WORLD "BadTime", "Bad time", 1400000000000, 0, 0
    WORLD "Format", "Format", 1300000000000, 0, 8
    WORLD "Inner", "Inner", 1250000000000, 0, 0
    WORLD "Held", "Held", 1200000000000, 0, 4
    .quad 0
.text
the_worlds:
    ENTER
    CSTR x0, "build/t_lists/home"
    CKCALL _lists_init
    ACTION UA_WORLDS
    EQW w0, 1, "UA_WORLDS is ours"
    ADR x9, _ui
    ldr w9, [x9, #UI_NWORLDS]
    mov w20, w9
    EQW w20, 11, "worlds"
    ADR x21, expect
    mov w22, #0                     ; expected
    mov w23, #0                     ; row
1:  ldr x9, [x21]
    cbz x9, 3f
    ADR x9, _ui
    ldr x19, [x9, #UI_WORLDS]
    add x19, x19, x23, lsl #6
    add w23, w23, #1
    ldr x0, [x19, #WE_FOLDER]       ; the FIFO sorts by today
    CSTR x1, "Fifo"
    bl _strcmp
    cbz w0, 1b
    ldr x0, [x19, #WE_FOLDER]
    ldr x1, [x21]
    bl same
    CHECK "order", x22
    ldr x0, [x19, #WE_NAME]
    ldr x1, [x21, #8]
    bl same
    CHECK "name", x22
    ldr x9, [x19, #WE_PLAYED]
    ldr x10, [x21, #16]
    cmp x9, x10
    cset x0, eq
    CHECK "last played", x22
    ldr x9, [x21, #24]
    ldr w10, [x19, #WE_MODE]
    cmp w10, w9
    cset x0, eq
    CHECK "mode", x22
    ldr x9, [x21, #32]
    ldr w10, [x19, #WE_FLAGS]
    cmp w10, w9
    cset x0, eq
    CHECK "flags", x22
    add x21, x21, #40
    add w22, w22, #1
    b 1b
3:  FIND "Fifo"
    ldr w9, [x19, #WE_FLAGS]
    mov w10, w9
    EQW w10, 8, "a FIFO is damaged"
    FIND "Alpha"
    ldr x0, [x19, #WE_VERSION]
    SAME "26.4.1", "version"
    ldr x0, [x19, #WE_ICON]
    cmp x0, #0
    cset x0, ne
    CHECK "icon", #0
    ldr x0, [x19, #WE_ICON]
    bl color
    mov w10, w0
    EQW w10, 0xff1e140a, "its last pixel"
    FIND "Beta"
    ldr x0, [x19, #WE_VERSION]
    SAME "selectWorld.versionUnknown", "no version"
    ldr x10, [x19, #WE_ICON]
    EQ x10, 0, "a 32 pixel icon is not shown"
    mov w20, #40                    ; reading again takes no more of the atlas
4:  mov x0, #0
    CKCALL _lists_worlds
    subs w20, w20, #1
    b.ne 4b
    ADR x9, blanks
    ldr w10, [x9]
    EQW w10, 1, "pictures are used again"

    ; paths
    FIND "Alpha"
    mov x0, x19
    CKCALL _lists_world_path
    SAME "build/t_lists/home/saves/Alpha", "path"
.macro NOPATH folder
    FIND "\folder"
    ADR x9, _ui
    str xzr, [x9, #UI_NOTE]
    mov x0, x19
    CKCALL _lists_world_path
    mov x10, x0
    EQ x10, 0, "no path: \folder"
    NOTED ne, "why: \folder"
.endm
    NOPATH "Inner"
    NOPATH "Held"
    NOPATH "Cut"
    mov x0, #11
    CKCALL _lists_world_path
    mov x10, x0
    EQ x10, 0, "no such world"
    add x0, x19, #8
    CKCALL _lists_world_path
    mov x10, x0
    EQ x10, 0, "no pointer to a row"
    mov x0, #-1
    CKCALL _lists_world_path
    mov x10, x0
    EQ x10, 0, "no index"

    ; rename
.macro RENAME folder, name
    FIND "\folder"
    mov x1, x19
    CSTR x2, "\name"
    ACTION UA_RENAME
    EQW w0, 1, "UA_RENAME is ours"
.endm
    RENAME "Alpha", "  New \345\220\215 "
    NOTED eq, "renamed"
    RENAME "NoName", "Named \360\237\230\200"
    NOTED eq, "named"
    PY "rename"
    ACTION UA_WORLDS
    FIND "NoName"
    ldr x0, [x19, #WE_NAME]
    SAME "Named \360\237\230\200", "four bytes again in the list"
    RENAME "Held", "Mine"
    NOTED ne, "a world in use keeps its name"
    RENAME "Cut", "Mine"
    NOTED ne, "a damaged one too"
    RENAME "Beta", "  "
    NOTED ne, "an empty name"
    ACTION UA_WORLDS
    FIND "Alpha"
    ldr x0, [x19, #WE_NAME]
    SAME "New \345\220\215", "the new name"
    ldr w10, [x19, #WE_FLAGS]
    EQW w10, 3, "the rest is as before"
    FIND "Held"
    ldr x0, [x19, #WE_NAME]
    SAME "Held", "the old name"

    ; delete
.macro DELETE folder
    FIND "\folder"
    mov x1, x19
    ACTION UA_DELETE
    EQW w0, 1, "UA_DELETE is ours"
.endm
    CSTR x0, "build/t_lists/home/saves/Beta/session.lock"
    CSTR x1, "w"                    ; this game has it open itself, as save.s does
    bl _fopen
    mov x20, x0
    bl _fileno
    mov w1, #6
    bl _flock
    DELETE "Beta"
    NOTED ne, "our own open world stays"
    mov x0, x20
    bl _fclose
    DELETE "Held"
    NOTED ne, "a world in use stays"
    DELETE "Alpha"
    NOTED eq, "deleted"
    DELETE "Inner"
    NOTED eq, "deleted with its links"
    DELETE "Cut"
    DELETE "Fifo"
    mov x1, #-1
    ACTION UA_DELETE
    NOTED ne, "nothing to delete"
    PY "deleted"
    ACTION UA_WORLDS
    ADR x9, _ui
    ldr w10, [x9, #UI_NWORLDS]
    EQW w10, 7, "worlds left"

    ; too many
    CSTR x0, "build/t_lists/many"
    CKCALL _lists_worlds
    EQW w0, 800, "800 of 805"
    ADR x9, _ui
    ldr x19, [x9, #UI_WORLDS]
    mov w20, #0
5:  ldr x9, [x19, #WE_PLAYED]
    mov w10, #804
    sub w10, w10, w20
    mov w11, #1000
    mul w10, w10, w11
    cmp x9, x10
    cset x0, eq
    CHECK "the newest", x20
    add x19, x19, #WE_SIZE
    add w20, w20, #1
    cmp w20, #800
    b.lo 5b
    CSTR x0, "build/t_lists/nowhere"
    CKCALL _lists_worlds
    EQW w0, 0, "no folder, no worlds"
    LEAVE

; ---------------------------------------------------------------- servers
.macro STATUS i, status, name
    SV \i
    ldr w10, [x19, #SV_STATUS]
    EQW w10, \status, "\name", #\i
.endm
.macro COUNT n, name
    ADR x9, _ui
    ldr w10, [x9, #UI_NSERVERS]
    EQW w10, \n, "\name"
.endm
the_servers:
    ENTER
    ACTION UA_SERVERS
    EQW w0, 1, "UA_SERVERS is ours"
    COUNT 8, "servers"
    STATUS 0, 0, "pinging"
    SV 0
    ldr x0, [x19, #SV_NAME]
    SAME "good", "server name"
    ldr x0, [x19, #SV_ICON]
    bl color
    mov w10, w0
    EQW w10, 0xffff0000, "the picture from the file"
    mov w0, #1000                   ; all but the one that never answers
    bl settle
    EQW w0, 1, "one is still silent"
    STATUS 0, 1, "good"
    ldr x0, [x19, #SV_MOTD]
    SAME "plain \302\2476\302\247lgold\302\247r\302\247c\302\247o\342\202\254\302\247r\nend", "styles"
    ldr w10, [x19, #SV_ONLINE]
    EQW w10, 3, "online"
    ldr w10, [x19, #SV_MAX]
    EQW w10, 20, "max"
    ldr w9, [x19, #SV_PING]
    cmp w9, #500
    cset x0, lo
    CHECK "ping", #0
    ldr x0, [x19, #SV_ICON]
    bl color
    mov w10, w0
    EQW w10, 0xff0000ff, "the picture it sent"
    STATUS 1, 3, "other version"
    ldr x0, [x19, #SV_VERSION]
    SAME "Newer 99", "its version"
    ldr x10, [x19, #SV_ICON]
    EQ x10, 0, "a wide picture is not shown"
    STATUS 2, 3, "old"
    ldr x0, [x19, #SV_VERSION]
    SAME "multiplayer.status.old", "its text"
    STATUS 3, 1, "no players"
    ldr x10, [x19, #SV_ONLINE]
    EQ x10, 0xffffffffffffffff, "no counts"
    STATUS 4, 1, "bad picture"
    ldr x10, [x19, #SV_ICON]
    EQ x10, 0, "the old one is gone"
    STATUS 6, 2, "refused"
    STATUS 7, 2, "no address"
    mov w0, #6000                   ; 5 seconds, then it counts as unreachable
    bl settle
    EQW w0, 0, "all settled"
    STATUS 5, 2, "silent"
    CKCALL _lists_poll
    PY "icons"
    mov x0, #1
    CKCALL _lists_server_addr
    mov x19, x0
    mov w0, #1
    bl addr
    ADR x0, buf
    add x0, x0, #1
    mov x1, x19
    bl _strlen
    mov x2, x0
    sub x2, x2, #1
    ADR x0, buf
    add x0, x0, #1
    mov x1, x19
    bl _strncmp
    EQW w0, 0, "address"
    mov x0, #6                      ; after the hidden entry of the file, which must not shift it
    CKCALL _lists_server_addr
    mov x19, x0
    mov w0, #6
    bl addr
    ADR x0, buf
    add x0, x0, #1
    bl _strlen
    mov x20, x0
    mov x0, x19
    bl _strlen
    sub x20, x20, #1                ; without the space at the end
    subs x10, x0, x20
    EQ x10, 0, "length of the address after the hidden one"
    ADR x0, buf
    add x0, x0, #1
    mov x1, x19
    mov x2, x20
    bl _strncmp
    EQW w0, 0, "address after the hidden one"
    mov x0, #8
    CKCALL _lists_server_addr
    mov x10, x0
    EQ x10, 0, "no such server"

    ; changes while everything is pinging
    ACTION UA_REFRESH
    CKCALL _lists_poll
    STATUS 0, 0, "pinging again"
    SV 0
    mov x1, x19
    mov x2, #-1
    ACTION UA_SV_MOVE
    SV 0
    ldr x0, [x19, #SV_NAME]
    SAME "good", "it cannot go higher"
    SV 0
    mov x1, x19
    mov x2, #1
    ACTION UA_SV_MOVE
    SV 1
    ldr x0, [x19, #SV_NAME]
    SAME "good", "moved down"
    SV 5
    mov x1, x19
    ACTION UA_SV_DELETE
    COUNT 7, "deleted while it is asked"
    mov w0, #0
    bl addr
    SV 5
    mov x1, x19
    CSTR x2, " fresh \360\237\230\200 "
    ADR x3, buf
    ACTION UA_SV_EDIT
    STATUS 5, 0, "asked anew"
    ldr x0, [x19, #SV_NAME]
    SAME "fresh \360\237\230\200", "edited"
    SV 5
    mov x1, x19
    mov x2, #1
    ACTION UA_SV_MOVE
    CSTR x1, "back"
    CSTR x2, "127.0.0.1:1"
    ACTION UA_SV_ADD
    COUNT 8, "added"
    mov w0, #1500
    bl settle
    EQW w0, 0, "settled again"
    STATUS 1, 1, "good moved with its ping"
    STATUS 6, 1, "the edited one answers"
    ldr x0, [x19, #SV_ICON]
    cmp x0, #0
    cset x0, ne
    CHECK "with its picture", #0
    STATUS 7, 2, "the hidden one is back"
    SV 1
    mov x1, x19
    mov x2, #-1
    ACTION UA_SV_MOVE
    STATUS 0, 1, "no new ping after a move"
    SV 0
    mov x1, x19
    mov x2, #1
    ACTION UA_SV_MOVE
    NOTED eq, "no complaint"
    ; the picture of the edited one is new in the file; take it out of the comparison
    SV 6
    mov x1, x19
    CSTR x2, "fresh"
    CSTR x3, "127.0.0.1:1"
    ACTION UA_SV_EDIT
    CKCALL _lists_poll

    ; the file changed behind our back
    PY "touch"
    CSTR x1, "lost"
    CSTR x2, "127.0.0.1:3"
    ACTION UA_SV_ADD
    NOTED ne, "somebody else wrote it"
    COUNT 9, "and it was read again"
    PY "touched"
    PY "badrow"
    ACTION UA_SERVERS
    COUNT 2, "two of three rows"
    CSTR x1, "lost"
    CSTR x2, "127.0.0.1:3"
    ACTION UA_SV_ADD
    NOTED ne, "not written"
    COUNT 2, "nor kept"
    PY "same"
    PY "corrupt"
    ACTION UA_REFRESH
    COUNT 0, "a damaged list"
    NOTED ne, "says so"
    CSTR x1, "lost"
    CSTR x2, "127.0.0.1:3"
    ACTION UA_SV_ADD
    PY "same"
    PY "gone"
    ACTION UA_REFRESH
    COUNT 0, "no list"
    NOTED eq, "is fine"
    CSTR x1, "first"
    CSTR x2, "127.0.0.1"
    ACTION UA_SV_ADD
    COUNT 1, "the first server"
    PY "new"
    PY "link"
    ACTION UA_SERVERS
    CSTR x1, "lost"
    CSTR x2, "127.0.0.1:3"
    ACTION UA_SV_ADD
    NOTED ne, "a link is not followed"
    PY "same"
    mov w0, #UA_PLAY
    CKCALL _lists_action
    EQW w0, 0, "UA_PLAY is not ours"
    mov w0, #UA_CREATE
    CKCALL _lists_action
    EQW w0, 0, "UA_CREATE is not ours"
    mov w0, #UA_CANCEL
    CKCALL _lists_action
    EQW w0, 0, "UA_CANCEL is not ours"
    ADR x9, blanks
    ldr w9, [x9]
    cmp w9, #9
    cset x0, lo
    CHECK "few places of the atlas", x9
    LEAVE

.ifdef SAVE
.irp f, _ent_drop, _ent_in_box, _ent_remove, _gen_center, _gen_chunk    ; no mobs and no terrain here
.globl \f
\f:
.endr
    mov x0, #0
    ret
.zerofill __DATA,__bss,ld1,LD_SIZE,4
.zerofill __DATA,__bss,ld2,LD_SIZE,4
.zerofill __DATA,__bss,home,1024,4
; row() -> x19 WE* of the new world, listed again
.macro ROW
    mov x0, #0
    CKCALL _lists_worlds
    CSTR x0, "Made here"
    bl find
    mov x19, x0
    CHECK "the saved world is listed", #0
.endm
with_save:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    EQW w0, 0, "the pack"
    CSTR x0, "build/t_lists/names"
    CKCALL _lists_init
    ADR x0, cw
    CSTR x9, "Made here"
    str x9, [x0, #CW_NAME]
    ADR x1, home
    mov x2, #1024
    CKCALL _lists_create
    EQW w0, 0, "its folder"
    ADR x0, home
    CKCALL _save_init
    EQW w0, 0, "save.s opens it"
    ADR x0, ld1
    MOV64 x9, -1234567890123
    str x9, [x0, #LD_SEED]
    MOV32 w9, 0x42a00000
    str w9, [x0, #LD_PLAYER+PL_POS+4]
    CKCALL _save_level
    EQW w0, 0, "and saves"
    ROW
    ldr w10, [x19, #WE_FLAGS]
    and w10, w10, #12
    EQW w10, 4, "in use, not damaged"
    mov x0, x19
    CKCALL _lists_delete
    EQW w0, 0xffffffff, "our open world cannot be deleted"
    CSTR x0, "build/t_lists/other"     ; lets go of the first
    CKCALL _save_init
    ROW
    ldr w10, [x19, #WE_FLAGS]
    and w10, w10, #12
    EQW w10, 0, "free again"
    mov x0, x19
    CSTR x1, "Renamed \303\251 \360\237\230\200"
    CKCALL _lists_rename
    EQW w0, 0, "renamed after save.s"
    ROW
    mov x0, x19
    CKCALL _lists_world_path
    CKCALL _save_init
    EQW w0, 0, "opened by its path"
    ADR x0, ld2
    CKCALL _save_load_level
    EQW w0, 1, "save.s reads the renamed file"
    ADR x0, ld2
    ldr x10, [x0, #LD_SEED]
    EQ x10, -1234567890123, "its seed"
    ADR x0, ld2
    CKCALL _save_level
    CSTR x0, "build/t_lists/other"
    CKCALL _save_init
    ROW
    ldr x0, [x19, #WE_NAME]
    SAME "Renamed \303\251 \360\237\230\200", "the name survives playing"
    LEAVE
.endif
