; The lists of the title screens: worlds in <data folder>/saves and servers in <data folder>/servers.dat.
; Follows Horizon's horizon-client/src/title.rs (list_worlds, read_world), title/world_folder.rs (folder
; names), title/world_management.rs (rename, delete, symbolic links), horizon-core/src/text.rs (seeds),
; horizon-protocol/src/servers.rs (servers.dat, addresses) and horizon-client/src/multiplayer.rs (pings,
; icons).
;
; Main thread only. Nothing here blocks on the network: net.s asks each server on its own thread and
; _lists_poll collects the answers. Files are opened through folder descriptors and never through a
; symbolic link, so a planted link cannot lead out of the saves folder.
.include "macros.inc"
.include "ui.inc"

.set UI_NOTE, 152                   ; cstr or 0: one red line on the world and server lists (was UI_SKIN)
.set WEF_HARDCORE, 1
.set WEF_CHEATS, 2
.set WEF_LOCKED, 4                  ; open in another game
.set WEF_DAMAGED, 8                 ; level.dat cannot be read

.set MAXROWS, 800                   ; the screens stop there too
.set MAXHIDDEN, 256
.set MAXPING, 32                    ; servers asked at the same time
.set PING_NS, 5000000000            ; multiplayer.rs ping_all: 5 seconds
.set ICON_ROWS, 64                  ; worlds that show their picture
.set ICONS, 128
.set PATH_CAP, 1024
.set MAX_WORLD_PATH, 768            ; save.s DIR_CAP
.set MAX_NBT, 32 << 20
.set MAX_ICON, 1 << 20
.set LAST_TIME, 253402300799999     ; title.rs read_world: the end of the year 9999

; Darwin: sys/fcntl.h, sys/stat.h, sys/dirent.h, sys/errno.h
.set OF_DIR, 0x01100100             ; O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW
.set OF_READ, 0x01000104            ; O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK
.set OF_LOCK, 0x01000306            ; O_CLOEXEC | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_RDWR
.set OF_NEW, 0x01000b01             ; O_CLOEXEC | O_CREAT | O_EXCL | O_NOFOLLOW | O_WRONLY
.set AT_NOFOLLOW, 0x20
.set AT_REMOVEDIR, 0x80
.set ENOENT, 2
.set EEXIST, 17
.set EWOULDBLOCK, 35
.set ST_MODE, 4                     ; u16
.set ST_MTIME, 48                   ; i64 seconds, i64 nanoseconds
.set ST_LEN, 96
.set ST_SIZE, 144
.set D_NAME, 21

; from nbt.s
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32

; from net.s
.set PROTOCOL, 779
.set NSR_LATENCY, 16
.set NSR_PROTOCOL, 20
.set NSR_ONLINE, 24
.set NSR_MAX, 28
.set NSR_VERSION, 32
.set NSR_MOTD, 96
.set NSR_SPANS, 608
.set NSR_NSPANS, 864
.set NSR_FAVICON, 872
.set NSR_SIZE, 896
.set TS_START, 0
.set TS_LEN, 4
.set TS_COLOR, 8
.set TS_FLAGS, 12
.set TS_SIZE, 16

.set AT_ROW, 2048*4                 ; bytes per row of the atlas (gui.s AT_SIZE)

; IP: a 64 by 64 picture in the atlas. The atlas cannot give one back, so they are used again
.set IP_SR, 0                       ; SR
.set IP_PIX, 32
.set IP_USED, 40
.set IP_SIZE, 48

; RC: a server. Starts with the SV the screens see
.set RC_B64, 64                     ; malloc'd base64 of its picture, or 0
.set RC_PING, 72                    ; handle of net.s
.set RC_SINCE, 80
.set RC_ACCEPT, 88                  ; i32 acceptTextures, -1 = ask
.set RC_CONDUCT, 92                 ; i32 acceptedCodeOfConduct
.set RC_STATE, 96                   ; 0 idle, 1 to be asked, 2 asked
.set RC_SIZE, 112

; strings of a world
.set WS_NAME, 0
.set WS_FOLDER, 1024
.set WS_VERSION, 2048
.set WS_SIZE, 2176

.zerofill __DATA,__bss,home_dir,PATH_CAP,4
.zerofill __DATA,__bss,saves_dir,PATH_CAP,4
.zerofill __DATA,__bss,path_out,PATH_CAP,4
.zerofill __DATA,__bss,worlds,(MAXROWS+1)*WE_SIZE,4
.zerofill __DATA,__bss,world_text,(MAXROWS+1)*WS_SIZE,4
.zerofill __DATA,__bss,nworlds,4,2
.zerofill __DATA,__bss,servers,MAXROWS*SV_SIZE,4
.zerofill __DATA,__bss,shown,MAXROWS*8,3        ; RC*
.zerofill __DATA,__bss,hidden,MAXHIDDEN*8,3
.zerofill __DATA,__bss,nshown,4,2
.zerofill __DATA,__bss,nhidden,4,2
.zerofill __DATA,__bss,sv_ok,4,2                ; 1 = servers.dat was understood and may be written
.zerofill __DATA,__bss,sv_dirty,4,2             ; a server sent a new picture
.zerofill __DATA,__bss,sv_hash,8,3              ; of the file as we know it, 0 = none
.zerofill __DATA,__bss,icons,ICONS*IP_SIZE,4

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro NOTE text
    CSTR x0, "\text"
    bl note
.endm

.text
note:
    adrp x17, _ui@PAGE+UI_NOTE
    str x0, [x17, _ui@PAGEOFF+UI_NOTE]
    ret

; ---------------------------------------------------------------- files

; open_dir(w0 folder, x1 name) -> descriptor or negative. Never a link
open_dir:
    MOV32 w2, OF_DIR
    b _openat
; open_saves() -> descriptor or negative
open_saves:
    ADR x0, saves_dir
    MOV32 w1, 0x01100000            ; O_CLOEXEC | O_DIRECTORY
    b _open
errno:
    stp x29, x30, [sp, #-16]!
    bl ___error
    ldr w0, [x0]
    ldp x29, x30, [sp], #16
    ret

; good_name(cstr) -> w0 1 when it names one entry of a folder. Leaf
good_name:
    ldrb w9, [x0]
    cbz w9, 8f
    cmp w9, #'.'
    b.ne 1f
    ldrb w9, [x0, #1]
    cbz w9, 8f
    cmp w9, #'.'
    b.ne 1f
    ldrb w9, [x0, #2]
    cbz w9, 8f
1:  ldrb w9, [x0], #1
    cmp w9, #'/'
    b.eq 8f
    cbnz w9, 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; read_at(w0 folder, x1 name, x2 u64 *len, x3 max, x4 stat*) -> x0 malloc'd bytes and a NUL, w1 0;
; or 0 with w1 1 = no such file, -1 = not readable, no plain file or longer than max
read_at:
    ENTER
    mov x19, x2
    mov x20, x3
    mov x21, x4
    stp xzr, xzr, [x21, #ST_MTIME]
    MOV32 w2, OF_READ
    bl _openat
    mov w22, w0
    tbz w0, #31, 1f
    bl errno
    cmp w0, #ENOENT
    mov w1, #1
    csinv w1, w1, wzr, eq
    mov x0, #0
    b 9f
1:  mov x1, x21
    bl _fstat
    cbnz w0, 7f
    ldrh w9, [x21, #ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 7f
    ldr x23, [x21, #ST_LEN]
    cmp x23, x20
    b.hi 7f
    add x0, x23, #1
    bl _rt_alloc
    mov x24, x0
    mov x25, #0
2:  subs x2, x23, x25
    b.eq 3f
    mov w0, w22
    add x1, x24, x25
    bl _read
    cmp x0, #0
    b.le 6f
    add x25, x25, x0
    b 2b
3:  str x23, [x19]
    mov w0, w22
    bl _close
    mov x0, x24
    mov w1, #0
    b 9f
6:  mov x0, x24
    bl _free
7:  mov w0, w22
    bl _close
    mov x0, #0
    mov w1, #-1
9:  LEAVE

; write_at(w0 folder, x1 name, x2 bytes, x3 len) -> w0 0 or -1: replaces the file in one step
write_at:
    ENTER 16+272
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    str x20, [sp]
    add x0, sp, #16
    mov x1, #272
    CSTR x2, "%s.new"
    bl _snprintf
    mov w0, w19                     ; one that a crash left behind
    add x1, sp, #16
    mov w2, #0
    bl _unlinkat
    mov x9, #0644
    str x9, [sp]
    mov w0, w19
    add x1, sp, #16
    MOV32 w2, OF_NEW
    bl _openat
    tbnz w0, #31, 8f
    mov w23, w0
1:  cbz x22, 2f
    mov w0, w23
    mov x1, x21
    mov x2, x22
    bl _write
    cmp x0, #0
    b.le 6f
    add x21, x21, x0
    sub x22, x22, x0
    b 1b
2:  mov w0, w23
    bl _fsync
    cbnz w0, 6f
    mov w0, w23
    bl _close
    cbnz w0, 7f
    mov w0, w19
    add x1, sp, #16
    mov w2, w19
    mov x3, x20
    bl _renameat
    cbz w0, 9f
    b 7f
6:  mov w0, w23
    bl _close
7:  mov w0, w19
    add x1, sp, #16
    mov w2, #0
    bl _unlinkat
8:  mov w0, #-1
9:  LEAVE

; lock(w0 world folder) -> descriptor that holds session.lock, or -1. The same lock as save.s
lock:
    ENTER 16
    mov x9, #0644
    str x9, [sp]
    CSTR x1, "session.lock"
    MOV32 w2, OF_LOCK
    bl _openat
    mov w19, w0
    tbnz w0, #31, 9f
    mov w1, #6                      ; LOCK_EX | LOCK_NB
    bl _flock
    cbz w0, 9f
    bl errno
    cmp w0, #EWOULDBLOCK            ; any other error: a disk without locks
    b.ne 9f
    mov w0, w19
    bl _close
    mov w19, #-1
9:  mov w0, w19
    LEAVE
; locked(w0 world folder) -> w0 1 when a running game has it open. Creates nothing
locked:
    ENTER
    mov w20, #0
    CSTR x1, "session.lock"
    MOV32 w2, OF_READ
    bl _openat
    tbnz w0, #31, 9f
    mov w19, w0
    mov w1, #5                      ; LOCK_SH | LOCK_NB
    bl _flock
    cbz w0, 1f
    bl errno
    cmp w0, #EWOULDBLOCK
    cset w20, eq
1:  mov w0, w19
    bl _close
9:  mov w0, w20
    LEAVE

; each_open(w0 folder) -> x0 DIR* on a descriptor of its own, or 0
each_open:
    ENTER
    CSTR x1, "."
    bl open_dir
    mov w19, w0
    tbnz w0, #31, 8f
    bl _fdopendir
    cbnz x0, 9f
    mov w0, w19
    bl _close
8:  mov x0, #0
9:  LEAVE
; each_next(DIR*) -> x0 name of the next entry but . and .., or 0
each_next:
    ENTER
    mov x19, x0
1:  mov x0, x19
    bl _readdir
    cbz x0, 9f
    add x20, x0, #D_NAME
    mov x0, x20
    bl good_name
    cbz w0, 1b
    mov x0, x20
9:  LEAVE

; wipe(w0 folder, w1 1 = leave session.lock, w2 depth) -> w0 0 when it is empty, else -1. Links are
; removed, not followed. Reads the folder again until nothing more goes, because deleting while reading
; can skip entries.
wipe:
    ENTER ST_SIZE
    mov w19, w0
    mov w20, w1
    mov w21, w2
    cmp w21, #64                    ; two descriptors for each level
    b.hs 8f
1:  mov w0, w19
    bl each_open
    cbz x0, 8f
    mov x22, x0
    mov w23, #0                     ; went
    mov w24, #0                     ; stayed
2:  mov x0, x22
    bl each_next
    cbz x0, 6f
    mov x26, x0
    cbz w20, 3f
    CSTR x1, "session.lock"
    bl _strcmp
    cbz w0, 2b
3:  mov w0, w19
    mov x1, x26
    mov x2, sp
    mov w3, #AT_NOFOLLOW
    bl _fstatat
    cbnz w0, 5f
    ldrh w9, [sp, #ST_MODE]
    and w9, w9, #0xf000
    mov w27, #0
    cmp w9, #0x4000
    b.ne 4f
    mov w0, w19
    mov x1, x26
    bl open_dir
    tbnz w0, #31, 5f
    mov w28, w0
    mov w1, #0
    add w2, w21, #1
    bl wipe
    mov w27, w0
    mov w0, w28
    bl _close
    cbnz w27, 5f
    mov w27, #AT_REMOVEDIR
4:  mov w0, w19
    mov x1, x26
    mov w2, w27
    bl _unlinkat
    cbnz w0, 5f
    add w23, w23, #1
    b 2b
5:  add w24, w24, #1
    b 2b
6:  mov x0, x22
    bl _closedir
    cbnz w23, 1b
    cmp w24, #0
    csetm w0, ne
    b 9f
8:  mov w0, #-1
9:  LEAVE

; links(w0 folder, w1 depth) -> w0 1 when there is a symbolic link anywhere in it, or it cannot be read
links:
    ENTER ST_SIZE
    mov w19, w0
    mov w20, w1
    mov w23, #1
    cmp w20, #64
    b.hs 9f
    bl each_open
    cbz x0, 9f
    mov x21, x0
    mov w23, #0
1:  mov x0, x21
    bl each_next
    cbz x0, 8f
    mov x22, x0
    mov w0, w19
    mov x1, x22
    mov x2, sp
    mov w3, #AT_NOFOLLOW
    bl _fstatat
    cbnz w0, 7f
    ldrh w9, [sp, #ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #0xa000
    b.eq 7f
    cmp w9, #0x4000
    b.ne 1b
    mov w0, w19
    mov x1, x22
    bl open_dir
    tbnz w0, #31, 7f
    mov w24, w0
    add w1, w20, #1
    bl links
    mov w23, w0
    mov w0, w24
    bl _close
    cbz w23, 1b
7:  mov w23, #1
8:  mov x0, x21
    bl _closedir
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- pictures

; picture(x0 malloc'd PNG bytes, freed here, x1 len) -> x0 IP* or 0, w1 1 when it is a PNG of at most 1024 by
; 1024 (multiplayer.rs decode_icon). Only 64 by 64 is drawn (icon_pixels)
picture:
    ENTER 16
    mov x19, x0
    mov w20, #0                     ; good
    mov x21, #0
    cmp x1, #24
    b.lo 8f
    ldp w9, w10, [x19, #16]         ; IHDR, before anything is sized by it
    rev w9, w9
    rev w10, w10
    cmp w9, #1024
    b.hi 8f
    cmp w10, #1024
    b.hi 8f
    mov x2, sp
    add x3, sp, #4
    bl _png_decode
    cbz x0, 8f
    mov x22, x0
    mov w20, #1
    ldp w9, w10, [sp]
    cmp w9, #64
    b.ne 7f
    cmp w10, #64
    b.ne 7f
    bl slot_new
    mov x21, x0
    cbz x0, 7f
    bl _gui_at                      ; it moves when the resource packs change
    cbz x0, 7f
    mov x23, x0
    mov x24, x22
    mov w25, #64
1:  mov x0, x23
    mov x1, x24
    mov x2, #256
    bl _memcpy
    add x23, x23, #AT_ROW
    add x24, x24, #256
    subs w25, w25, #1
    b.ne 1b
    mov x0, x21
    bl _gui_touch
7:  mov x0, x22
    bl _free
8:  mov x0, x19
    bl _free
    mov x0, x21
    mov w1, w20
    LEAVE

slot_new:                           ; -> x0 IP* or 0
    ENTER
    ADR x19, icons
    mov w20, #ICONS
1:  ldr w9, [x19, #IP_USED]
    cbz w9, 2f
    add x19, x19, #IP_SIZE
    subs w20, w20, #1
    b.ne 1b
    b 8f
2:  ldr x9, [x19, #IP_PIX]
    cbnz x9, 3f
    mov w0, #64
    mov w1, #64
    mov x2, x19
    bl _gui_blank
    str x0, [x19, #IP_PIX]
    cbz x0, 8f
    mov x0, x19
    bl _gui_keep
3:  mov w9, #1
    str w9, [x19, #IP_USED]
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE
slot_free:                          ; x0 IP* or 0
    cbz x0, 1f
    str wzr, [x0, #IP_USED]
1:  ret

; ---------------------------------------------------------------- worlds

; _lists_init(cstr data folder) -> w0 0, or -1 when the path is too long
FN _lists_init
    ENTER 16
    mov x19, x0
    ADR x0, home_dir
    mov x1, x19
    mov x2, #PATH_CAP
    bl _strlcpy
    mov x20, x0
    str x19, [sp]
    ADR x0, saves_dir
    mov x1, #PATH_CAP
    CSTR x2, "%s/saves"
    bl _snprintf
    cmp w0, #PATH_CAP
    csetm w0, hs
    LEAVE

; copy_text(const NV* string, x1 out, x2 cap) -> length: valid UTF-8, cut after a whole character
copy_text:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w9, [x19, #NV_COUNT]
    add x22, x9, #1
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    mov x0, x19
    mov x1, x23
    mov x2, x22
    bl _nbtr_str                    ; joins Java's pairs, never longer than it was
    cmp x0, #0
    csel x3, x0, xzr, ge
    mov x0, x20
    mov x1, x21
    mov x2, x23
    bl _nb_utf8                     ; and nothing invalid stays
    mov x19, x0
    mov x0, x23
    bl _free
    mov x0, x19
    LEAVE

; number(const NV *compound, cstr key, x2 default) -> x0: any number tag, else the default
number:
    ENTER NV_SIZE
    mov x20, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 8f
    cmp w0, #TAG_DOUBLE
    b.hi 8f
    cmp w0, #TAG_LONG
    mov x0, sp
    b.hi 1f
    bl _nbtr_int
    b 9f
1:  bl _nbtr_num
    fcvtzs x0, d0
    b 9f
8:  mov x0, x20
9:  LEAVE

; open_level(w0 world folder, NV data[1], x2 stat*, x3 u64 *len) -> x0 malloc'd NBT with x1's NV on its Data, w1 0;
; or 0 with w1 1 = there is no level.dat, -1 = it cannot be read
open_level:
    ENTER 16+NV_SIZE
    mov x19, x1
    mov x20, x3
    mov x4, x2
    CSTR x1, "level.dat"
    mov x2, sp
    mov x3, #MAX_NBT
    bl read_at
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    mov x2, x20
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _free
    cbz x22, 8f
    add x0, sp, #16
    mov x1, x22
    ldr x2, [x20]
    bl _nbtr_root
    cbz w0, 7f
    mov x0, x19
    add x1, sp, #16
    CSTR x2, "Data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    mov x0, x22
    mov w1, #0
    b 9f
7:  mov x0, x22
    bl _free
8:  mov x0, #0
    mov w1, #-1
9:  LEAVE

; read_world(w0 saves folder, cstr folder, WE*) -> w0 1, or 0 when it is no world (title.rs read_world)
.set RW_DATA, 0
.set RW_V, 48
.set RW_LEN, 96
.set RW_ST, 112
read_world:
    ENTER RW_ST+ST_SIZE
    mov x19, x2
    mov x20, x1
    mov w22, #0
    bl open_dir
    mov w21, w0
    tbnz w0, #31, 99f
    stp xzr, xzr, [x19, #WE_PLAYED] ; and mode, flags
    str xzr, [x19, #WE_ICON]
    ldr x9, [x19, #WE_VERSION]
    strb wzr, [x9]
    ldr x0, [x19, #WE_FOLDER]
    mov x1, x20
    mov x2, #1024
    bl _strlcpy
    mov w0, w21
    add x1, sp, #RW_DATA
    add x2, sp, #RW_ST
    add x3, sp, #RW_LEN
    bl open_level
    mov x23, x0
    cbnz x0, 2f
    cmp w1, #1
    b.ne 1f
    mov w0, w21                     ; findLevelCandidates: level.dat_old alone counts too
    CSTR x1, "level.dat_old"
    add x2, sp, #RW_ST
    mov w3, #AT_NOFOLLOW
    bl _fstatat
    cbnz w0, 9f
1:  bl 80f
    b 7f
80: ; not readable: named after its folder, nothing else known
    ldr x0, [x19, #WE_NAME]
    mov w9, #WEF_DAMAGED
    str w9, [x19, #WE_FLAGS]
    mov x1, x20
    mov x2, #1024
    b _strlcpy
2:  add x0, sp, #RW_DATA            ; save.rs level_data_version: Region or Anvil
    CSTR x1, "version"
    mov x2, #0
    bl number
    mov w9, #19132
    sub w9, w0, w9
    cmp w9, #1
    b.ls 3f
    bl 80b
    b 6f
3:  ldr x24, [x19, #WE_NAME]
    mov w9, #'W'                    ; save.rs read_root: the name when there is none
    strb w9, [x24]
    CSTR x1, "World"
    mov x0, x24
    mov x2, #1024
    bl _strlcpy
    add x0, sp, #RW_V
    add x1, sp, #RW_DATA
    CSTR x2, "LevelName"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4f
    add x0, sp, #RW_V
    mov x1, x24
    mov x2, #1024
    bl copy_text
    cbnz x0, 4f
    mov x0, x24                     ; an empty name would leave an empty row
    mov x1, x20
    mov x2, #1024
    bl _strlcpy
4:  add x0, sp, #RW_DATA
    CSTR x1, "GameType"
    mov x2, #0
    bl number
    cmp x0, #3
    csel w0, w0, wzr, ls
    str w0, [x19, #WE_MODE]
    add x0, sp, #RW_DATA
    CSTR x1, "hardcore"             ; before 26.3, where difficulty_settings has none
    mov x2, #0
    bl number
    mov x25, x0
    add x0, sp, #RW_V
    add x1, sp, #RW_DATA
    CSTR x2, "difficulty_settings"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 41f
    add x0, sp, #RW_V
    CSTR x1, "hardcore"
    mov x2, x25
    bl number
    mov x25, x0
41: cmp x25, #0
    cset w25, ne
    add x0, sp, #RW_DATA
    CSTR x1, "allowCommands"
    mov x2, #0
    bl number
    cmp x0, #0
    mov w9, #WEF_CHEATS
    csel w9, w9, wzr, ne
    orr w25, w25, w9
    str w25, [x19, #WE_FLAGS]
    add x0, sp, #RW_V
    add x1, sp, #RW_DATA
    CSTR x2, "Version"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #RW_V
    add x1, sp, #RW_V
    CSTR x2, "Name"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 5f
    add x0, sp, #RW_V
    ldr x1, [x19, #WE_VERSION]
    mov x2, #128
    bl copy_text
    b 51f
5:  CSTR x0, "selectWorld.versionUnknown"
    bl _gui_tr
    mov x1, x0
    ldr x0, [x19, #WE_VERSION]
    mov x2, #128
    bl _strlcpy
51: add x0, sp, #RW_DATA
    CSTR x1, "LastPlayed"
    mov x2, #-1
    bl number
    str x0, [x19, #WE_PLAYED]
    MOV64 x9, LAST_TIME
    cmp x0, x9
    b.ls 61f
6:  bl file_time
61: mov x0, x23
    bl _free
    b 8f
7:  bl file_time
8:  mov w22, #1
    mov w0, w21
    bl locked
    ldr w9, [x19, #WE_FLAGS]
    orr w9, w9, w0, lsl #2
    str w9, [x19, #WE_FLAGS]
9:  mov w0, w21
    bl _close
99: mov w0, w22
    LEAVE
file_time:                          ; leaf, on read_world's frame
    ldp x9, x10, [sp, #RW_ST+ST_MTIME]
    mov x11, #1000
    MOV32 x12, 1000000
    sdiv x10, x10, x12
    madd x9, x9, x11, x10
    str x9, [x19, #WE_PLAYED]
    ret

; world_icon(w0 saves folder, WE*)
world_icon:
    ENTER 16+ST_SIZE
    mov x19, x1
    ldr x1, [x19, #WE_FOLDER]
    bl open_dir
    tbnz w0, #31, 9f
    mov w20, w0
    CSTR x1, "icon.png"
    mov x2, sp
    mov x3, #MAX_ICON
    add x4, sp, #16
    bl read_at
    mov x21, x0
    mov w0, w20
    bl _close
    cbz x21, 9f
    mov x0, x21
    ldr x1, [sp]
    bl picture
    str x0, [x19, #WE_ICON]
9:  LEAVE

by_time:                            ; qsort: newest first
    ldr x9, [x0, #WE_PLAYED]
    ldr x10, [x1, #WE_PLAYED]
    cmp x9, x10
    cset w0, lt
    csinv w0, w0, wzr, le
    ret

; _lists_worlds(cstr saves folder, or 0 = the one of before) -> w0 count: reads the folder again and fills
; UI_WORLDS and UI_NWORLDS, newest first. Of more than 800 worlds the newest 800.
FN _lists_worlds
    ENTER
    cbz x0, 1f
    mov x1, x0
    ADR x0, saves_dir
    mov x2, #PATH_CAP
    bl _strlcpy
1:  ADR x19, worlds
    ldr x9, [x19, #WE_NAME]
    cbnz x9, 3f
    ADR x9, world_text              ; the strings stay with their row when rows trade places
    mov x10, x19
    mov w11, #MAXROWS+1
2:  add x12, x9, #WS_FOLDER
    add x13, x9, #WS_VERSION
    stp x9, x12, [x10]
    str x13, [x10, #WE_VERSION]
    add x9, x9, #WS_SIZE
    add x10, x10, #WE_SIZE
    subs w11, w11, #1
    b.ne 2b
3:  LDV w20, nworlds
    mov x21, x19
4:  cbz w20, 5f
    ldr x0, [x21, #WE_ICON]
    bl slot_free
    str xzr, [x21, #WE_ICON]
    add x21, x21, #WE_SIZE
    sub w20, w20, #1
    b 4b
5:  mov w20, #0                     ; worlds so far
    bl open_saves
    mov w21, w0
    tbnz w0, #31, 9f
    bl each_open
    mov x22, x0
    cbz x0, 8f
6:  mov x0, x22
    bl each_next
    cbz x0, 7f
    mov x1, x0
    mov w0, w21
    add x23, x19, x20, lsl #6
    mov x2, x23
    bl read_world
    cbz w0, 6b
    cmp w20, #MAXROWS
    cinc w20, w20, lo
    b.lo 6b
    mov x9, x19                     ; full: it takes the place of the oldest if it is newer
    mov x10, x19
    mov w11, #MAXROWS
61: ldr x12, [x9, #WE_PLAYED]
    ldr x13, [x10, #WE_PLAYED]
    cmp x12, x13
    csel x10, x9, x10, lt
    add x9, x9, #WE_SIZE
    subs w11, w11, #1
    b.ne 61b
    ldr x12, [x23, #WE_PLAYED]
    ldr x13, [x10, #WE_PLAYED]
    cmp x12, x13
    b.le 6b
    ldp q0, q1, [x23]
    ldp q2, q3, [x23, #32]
    ldp q4, q5, [x10]
    ldp q6, q7, [x10, #32]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    stp q4, q5, [x23]
    stp q6, q7, [x23, #32]
    b 6b
7:  mov x0, x22
    bl _closedir
    mov x0, x19
    mov x1, x20
    mov x2, #WE_SIZE
    ADR x3, by_time
    bl _qsort
    mov w22, #0
71: cmp w22, w20
    ccmp w22, #31, #2, lo           ; the first ICON_ROWS, in two steps because of ccmp's range
    b.ls 72f
    cmp w22, w20
    b.hs 8f
    cmp w22, #ICON_ROWS
    b.hs 8f
72: mov w0, w21
    add x1, x19, x22, lsl #6
    bl world_icon
    add w22, w22, #1
    b 71b
8:  mov w0, w21
    bl _close
9:  STV w20, nworlds
    ADR x9, _ui
    str x19, [x9, #UI_WORLDS]
    str w20, [x9, #UI_NWORLDS]
    mov w0, w20
    LEAVE

; row(x0 index or entry, x1 table, w2 count) -> w0 index or -1. WE and SV both take 64 bytes. Leaf
row:
    cmp x0, #MAXROWS
    b.lo 1f
    subs x0, x0, x1
    b.lo 8f
    tst x0, #63
    b.ne 8f
    lsr x0, x0, #6
1:  cmp x0, w2, uxtw
    b.hs 8f
    ret
8:  mov w0, #-1
    ret
; world(x0 index or WE*) -> x0 WE* or 0
world:
    stp x29, x30, [sp, #-16]!
    ADR x1, worlds
    LDV w2, nworlds
    bl row
    tbnz w0, #31, 1f
    ADR x9, worlds
    add x0, x9, x0, lsl #6
    ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    ldp x29, x30, [sp], #16
    ret

; _lists_world_path(x0 index or WE*) -> cstr path of the world, good until the next call, or 0 with the reason
; in UI_NOTE: open in another game, damaged, or with a symbolic link in it (world_management.rs symlinks)
FN _lists_world_path
    ENTER 16
    mov x21, #0
    bl world
    cbz x0, 9f
    mov x19, x0
    ldr w9, [x19, #WE_FLAGS]
    tbz w9, #2, 1f
    NOTE "This world is open in another game."
    b 9f
1:  tbz w9, #3, 2f
    NOTE "This world's level.dat is damaged. Nothing was changed."
    b 9f
2:  bl open_saves
    tbnz w0, #31, 8f
    mov w20, w0
    ldr x1, [x19, #WE_FOLDER]
    bl open_dir
    mov w22, w0
    mov w0, w20
    bl _close
    tbnz w22, #31, 8f
    mov w0, w22
    mov w1, #0
    bl links
    mov w23, w0
    mov w0, w22
    bl _close
    cbnz w23, 7f
    ADR x9, saves_dir
    ldr x10, [x19, #WE_FOLDER]
    stp x9, x10, [sp]
    ADR x0, path_out
    mov x1, #PATH_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    cmp w0, #MAX_WORLD_PATH
    b.hs 8f
    ADR x21, path_out
    b 9f
7:  NOTE "This world contains links to other folders, so it is not opened."
    b 9f
8:  NOTE "This world cannot be opened."
9:  mov x0, x21
    LEAVE

; ---- a new world

; u8next(x0 text) -> w0 code point, x1 behind it. Bytes that are no UTF-8 count one by one as U+FFFD. Leaf
u8next:
    mov x9, x0
    ldrb w0, [x9], #1
    cmp w0, #0x80
    b.lo 9f
    mov w10, #1                     ; bytes to follow
    and w11, w0, #0x1f
    cmp w0, #0xc2
    b.lo 8f
    cmp w0, #0xe0
    b.lo 1f
    mov w10, #2
    and w11, w0, #0x0f
    cmp w0, #0xf0
    b.lo 1f
    mov w10, #3
    and w11, w0, #0x07
    cmp w0, #0xf5
    b.hs 8f
1:  mov x12, x9
2:  ldrb w13, [x12], #1
    and w14, w13, #0xc0
    cmp w14, #0x80
    b.ne 8f
    and w13, w13, #0x3f
    orr w11, w13, w11, lsl #6
    subs w10, w10, #1
    b.ne 2b
    mov w0, w11
    mov x1, x12
    ret
8:  mov w0, #0xfffd
9:  mov x1, x9
    ret

; cut(x0 text, w1 units): ends it before the character that goes past that many UTF-16 units
cut:
    ENTER
    mov x19, x0
    mov w20, w1
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    bl u8next
    cmp w0, #0x10000
    mov w9, #1
    cinc w9, w9, hs
    subs w20, w20, w9
    b.lt 8f
    mov x19, x1
    b 1b
8:  strb wzr, [x19]
9:  LEAVE

; trim(x0 text) -> x0 first character, x1 length without the characters up to space at both ends. Leaf
trim:
    ldrb w9, [x0]
    cbz w9, 3f
    cmp w9, #' '
    b.hi 1f
    add x0, x0, #1
    b trim
1:  mov x10, x0
    mov x1, #0
2:  ldrb w9, [x10], #1
    cbz w9, 4f
    cmp w9, #' '
    b.ls 2b
    sub x1, x10, x0
    b 2b
3:  mov x1, #0
4:  ret

; world_folder.rs RESERVED: names Windows does not allow. Not a string section: the linker sorts those
.section __TEXT,__const
reserved:
    .asciz "COM"
    .asciz "CLOCK$"
    .asciz "CON"
    .asciz "PRN"
    .asciz "AUX"
    .asciz "NUL"
    .irpc n, 123456789
    .asciz "COM\n"
    .asciz "LPT\n"
    .endr
    .byte 0
.text

; make_folder(w0 saves folder, x1 text, x2 len, x3 out[1100]) -> w0 0, or -1. world_folder.rs available_name:
; the first free name. mkdir itself says what is taken, so nobody can slip in between
.set MF_NAME, 16
.set MF_NUM, MF_NAME+1040
make_folder:
    ENTER MF_NUM+32
    mov w19, w0
    mov x20, x3
    mov x9, #1020
    cmp x2, x9
    csel x2, x2, x9, lo
    add x21, sp, #MF_NAME
    ; sanitizeName
    mov x10, x21
1:  cbz x2, 2f
    ldrb w9, [x1], #1
    sub x2, x2, #1
    CSTR x11, "/\n\r\t\f`?*\\<>|\":."
11: ldrb w12, [x11], #1
    cbz w12, 12f
    cmp w12, w9
    b.ne 11b
    mov w9, #'_'
12: strb w9, [x10], #1
    b 1b
2:  strb wzr, [x10]
    adrp x22, reserved@PAGE
    add x22, x22, reserved@PAGEOFF
3:  ldrb w9, [x22]
    cbz w9, 4f
    mov x0, x22
    mov x1, x21
    bl _strcasecmp
    mov w23, w0
    mov x0, x22
    bl _strlen
    add x9, x22, x0
    add x9, x9, #1
    cbz w23, 31f
    mov x22, x9
    b 3b
31: str x21, [sp]                   ; _NAME_
    mov x0, x20
    mov x1, #1100
    CSTR x2, "_%s_"
    bl _snprintf
    mov x0, x21
    mov x1, x20
    bl _strcpy
4:  ; COPY_COUNTER_PATTERN: "name (12)" counts on from 12
    mov w24, #0
    mov x0, x21
    bl _strlen
    cbz x0, 8f
    add x9, x21, x0
    ldrb w10, [x9, #-1]!
    cmp w10, #')'
    b.ne 5f
    mov x11, x9                     ; the digits end here
41: cmp x9, x21
    b.ls 5f
    ldrb w10, [x9, #-1]!
    sub w12, w10, #'0'
    cmp w12, #9
    b.ls 41b
    cmp w10, #'('
    b.ne 5f
    sub x12, x9, x21
    cbz x12, 5f
    ldrb w10, [x9, #-1]
    cmp w10, #' '
    b.ne 5f
    sub x12, x9, #1                 ; the name without " ("
    add x9, x9, #1
    cmp x9, x11                     ; no digits: Integer.parseInt throws
    b.eq 8f
    mov x24, #0
42: cmp x9, x11
    b.hs 43f
    ldrb w10, [x9], #1
    sub w10, w10, #'0'
    mov w13, #10
    madd x24, x24, x13, x10
    lsr x13, x24, #31
    cbnz x13, 8f
    b 42b
43: strb wzr, [x12]
5:  mov x0, x21
    mov w1, #255
    bl cut
    mov w25, #20000                 ; tries
6:  mov x0, x20
    mov x1, x21
    mov x2, #1100
    bl _strlcpy
    cbz w24, 7f
    str x24, [sp]
    add x0, sp, #MF_NUM
    mov x1, #32
    CSTR x2, " (%d)"
    bl _snprintf
    mov w9, #255
    sub w1, w9, w0
    mov x0, x20
    bl cut
    mov x0, x20
    add x1, sp, #MF_NUM
    mov x2, #1100
    bl _strlcat
7:  mov x0, x20
    bl good_name
    cbz w0, 8f
    mov w0, w19
    mov x1, x20
    mov w2, #0755
    bl _mkdirat
    cbz w0, 9f
    bl errno
    cmp w0, #EEXIST
    b.ne 8f
    add w24, w24, #1
    subs w25, w25, #1
    b.ne 6b
8:  mov w0, #-1
9:  LEAVE

; _lists_create(const CW*, char *path, x2 cap) -> w0 0, or -1 with the reason in UI_NOTE: makes the empty folder of a new
; world, named as vanilla would (world_folder.rs result_folder). level.dat is the job of save.s
FN _lists_create
    ENTER 16+1104
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ADR x0, saves_dir
    bl _rt_mkdirs
    bl open_saves
    mov w22, w0
    tbnz w0, #31, 8f
    ldr x0, [x19, #CW_NAME]
    bl trim
    cbnz x1, 1f
    CSTR x0, "selectWorld.newWorld"
    bl _gui_tr
    bl trim
1:  mov x2, x1
    mov x1, x0
    mov w0, w22
    add x3, sp, #16
    bl make_folder
    cbz w0, 2f
    mov w0, w22                     ; a name that does not work: vanilla takes World
    CSTR x1, "World"
    mov x2, #5
    add x3, sp, #16
    bl make_folder
    cbnz w0, 7f
2:  ADR x9, saves_dir
    add x10, sp, #16
    stp x9, x10, [sp]
    mov x0, x20
    mov x1, x21
    CSTR x2, "%s/%s"
    bl _snprintf
    mov w9, #MAX_WORLD_PATH
    cmp x21, x9
    csel x9, x21, x9, lo
    cmp x9, w0, uxtw
    b.hi 6f
    mov w0, w22
    add x1, sp, #16
    mov w2, #AT_REMOVEDIR
    bl _unlinkat
    b 7f
6:  mov w0, w22
    bl _close
    mov w0, #0
    b 9f
7:  mov w0, w22
    bl _close
8:  NOTE "The folder of the new world cannot be made."
    strb wzr, [x20]
    mov w0, #-1
9:  LEAVE

; java_character.rs DIGITS: the first of each ten decimal digits of the BMP
.section __TEXT,__const
.p2align 1
zeros:
    .short 0x0030, 0x0660, 0x06F0, 0x07C0, 0x0966, 0x09E6, 0x0A66, 0x0AE6, 0x0B66, 0x0BE6, 0x0C66, 0x0CE6
    .short 0x0D66, 0x0DE6, 0x0E50, 0x0ED0, 0x0F20, 0x1040, 0x1090, 0x17E0, 0x1810, 0x1946, 0x19D0, 0x1A80
    .short 0x1A90, 0x1B50, 0x1BB0, 0x1C40, 0x1C50, 0xA620, 0xA8D0, 0xA900, 0xA9D0, 0xA9F0, 0xAA50, 0xABF0
    .short 0xFF10, 0
.text

; _lists_seed(cstr text, i64 *out) -> w0 1, or 0 when the text is empty: take a random seed. WorldOptions.parseSeed: a
; number is itself, anything else is String.hashCode (properties.rs parse_seed, text.rs parse_java_decimal)
FN _lists_seed
    ENTER
    mov x19, x1
    bl trim
    cbz x1, 9f
    mov x20, x0                     ; text
    add x21, x0, x1                 ; its end
    mov w22, #0                     ; negative
    mov x23, x20
    ldrb w9, [x23]
    cmp w9, #'-'
    cset w22, eq
    cinc x23, x23, eq
    cmp w9, #'+'
    cinc x23, x23, eq
    mov x24, #0
    MOV64 x25, 0x7fffffffffffffff
    add x25, x25, x22               ; the largest magnitude
    cmp x23, x21
    b.hs 5f
1:  cmp x23, x21
    b.hs 4f
    mov x0, x23
    bl u8next
    mov x23, x1
    ADR x9, zeros
2:  ldrh w10, [x9], #2
    cbz w10, 5f
    sub w11, w0, w10
    cmp w11, #9
    b.hi 2b
    mov x12, #10
    umulh x13, x24, x12
    cbnz x13, 5f
    mul x24, x24, x12
    adds x24, x24, x11
    b.cs 5f
    cmp x24, x25
    b.hi 5f
    b 1b
4:  cmp w22, #0
    cneg x24, x24, ne
    b 8f
5:  mov w24, #0                     ; the hash of its UTF-16 units
    mov x23, x20
6:  cmp x23, x21
    b.hs 7f
    mov x0, x23
    bl u8next
    mov x23, x1
    mov w9, #31
    subs w10, w0, #0x10000
    b.lo 61f
    lsr w11, w10, #10
    mov w12, #0xd800
    add w11, w11, w12
    madd w24, w24, w9, w11
    and w10, w10, #0x3ff
    mov w12, #0xdc00
    add w0, w10, w12
61: madd w24, w24, w9, w0
    b 6b
7:  sxtw x24, w24
8:  str x24, [x19]
    mov w0, #1
    b 10f
9:  mov w0, #0
10: LEAVE

; ---- rename and delete

; hold(WE*) -> w0 world folder, w1 its lock, w2 saves folder; or w0 -1
hold:
    ENTER
    mov x19, x0
    ldr x0, [x19, #WE_FOLDER]
    bl good_name
    cbz w0, 8f
    bl open_saves
    mov w20, w0
    tbnz w0, #31, 8f
    ldr x1, [x19, #WE_FOLDER]
    bl open_dir
    mov w21, w0
    tbnz w0, #31, 7f
    bl lock
    mov w22, w0
    tbnz w0, #31, 6f
    mov w0, w21
    mov w1, w22
    mov w2, w20
    b 9f
6:  mov w0, w21
    bl _close
7:  mov w0, w20
    bl _close
8:  mov w0, #-1
9:  LEAVE

; _lists_name(cstr typed, char *out, x2 cap): the name a new world gets: without spaces around it, "New World" in the
; player's language when nothing is left. Cut after a whole character
FN _lists_name
    ENTER
    mov x19, x1
    mov x20, x2
    bl trim
    cbnz x1, 1f
    CSTR x0, "selectWorld.newWorld"
    bl _gui_tr
    bl trim
1:  mov x3, x1
    mov x2, x0
    mov x0, x19
    mov x1, x20
    bl _nb_utf8
    LEAVE

; _lists_rename(x0 index or WE*, cstr name) -> w0 0, or -1 with the reason in UI_NOTE. Only LevelName changes: every
; other byte of level.dat's NBT stays (world_management.rs rename)
.set RN_NAME, 0                      ; as NBT has it: 1023 bytes can become 1534
.set RN_DATA, 1536
.set RN_V, 1584
.set RN_LEN, 1632
.set RN_ST, 1648
.set RN_TEXT, RN_ST+ST_SIZE
FN _lists_rename
    ENTER RN_TEXT+1024
    mov x20, x1
    mov w28, #-1
    bl world
    cbz x0, 9f
    mov x19, x0
    mov x0, x20
    bl trim
    sub x9, x1, #1                  ; 1 to 1023 bytes
    cmp x9, #1023
    b.hs 9f
    add x2, x1, #1
    mov x1, x0
    add x0, sp, #RN_TEXT
    bl _strlcpy
    mov x0, sp
    add x1, sp, #RN_TEXT
    mov x2, #RN_DATA
    bl _nbt_mutf8
    mov x21, x0
    tbnz x0, #63, 9f
    mov x0, x19
    bl hold
    tbnz w0, #31, 9f
    mov w22, w0
    mov w23, w1
    mov w24, w2
    add x1, sp, #RN_DATA
    add x2, sp, #RN_ST
    add x3, sp, #RN_LEN
    bl open_level
    cbz x0, 8f
    mov x25, x0
    add x0, sp, #RN_V
    add x1, sp, #RN_DATA
    CSTR x2, "LevelName"
    bl _nbtr_get
    mov w26, w0
    cbz w0, 1f
    cmp w0, #TAG_STRING
    b.ne 7f
1:  ldr x0, [sp, #RN_LEN]
    add x0, x0, x21
    add x0, x0, #16
    bl _rt_alloc
    mov x27, x0
    ldr x9, [sp, #RN_V+NV_PTR]
    ldr w10, [sp, #RN_V+NV_COUNT]
    add x20, x9, x10                ; the rest starts here
    sub x9, x9, #2
    cbnz w26, 2f
    ldr x9, [sp, #RN_DATA+NV_PTR]   ; no name yet: a new first entry
    mov x20, x9
2:  sub x19, x9, x25                ; bytes before it
    mov x1, x25
    mov x2, x19
    bl _memcpy
    add x19, x27, x19
    cbnz w26, 3f
    mov w9, #TAG_STRING
    strb w9, [x19]
    mov w9, #0x0900
    sturh w9, [x19, #1]
    add x0, x19, #3
    CSTR x1, "LevelName"
    mov x2, #9
    bl _memcpy
    add x19, x19, #12
3:  rev16 w9, w21
    strh w9, [x19], #2
    mov x0, x19
    mov x1, sp
    mov x2, x21
    bl _memcpy
    add x0, x19, x21
    ldr x9, [sp, #RN_LEN]
    add x9, x25, x9
    mov x1, x20
    sub x2, x9, x20
    add x19, x0, x2
    bl _memcpy
    mov x0, x27
    sub x1, x19, x27
    add x2, sp, #RN_LEN
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x19, x0
    mov x0, x27
    bl _free
    cbz x19, 7f
    mov w0, w22
    CSTR x1, "level.dat"
    mov x2, x19
    ldr x3, [sp, #RN_LEN]
    bl write_at
    mov w28, w0
    mov x0, x19
    bl _free
7:  mov x0, x25
    bl _free
8:  mov w0, w23
    bl _close
    mov w0, w22
    bl _close
    mov w0, w24
    bl _close
9:  cbz w28, 10f
    NOTE "The world could not be renamed. It may be open in another game."
10: mov w0, w28
    LEAVE

; _lists_delete(x0 index or WE*) -> w0 0, or -1 with the reason in UI_NOTE. Refuses a world that is open. The lock is held
; to the end and its file goes last (world_management.rs delete)
FN _lists_delete
    ENTER
    mov w28, #-1
    bl world
    cbz x0, 9f
    mov x19, x0
    bl hold
    tbnz w0, #31, 9f
    mov w22, w0
    mov w23, w1
    mov w24, w2
    mov w25, #5
1:  mov w0, w22
    mov w1, #1
    mov w2, #0
    bl wipe
    cbnz w0, 2f
    mov w0, w22
    CSTR x1, "session.lock"
    mov w2, #0
    bl _unlinkat
    mov w0, w24
    ldr x1, [x19, #WE_FOLDER]
    mov w2, #AT_REMOVEDIR
    bl _unlinkat
    mov w28, w0
    cbz w0, 3f
2:  subs w25, w25, #1               ; the Finder may have put a file back
    b.ne 1b
3:  mov w0, w23
    bl _close
    mov w0, w22
    bl _close
    mov w0, w24
    bl _close
9:  cbz w28, 10f
    NOTE "Not everything could be deleted. Is the world open in another game?"
10: mov w0, w28
    LEAVE

; ---------------------------------------------------------------- servers

; trimmed(cstr) -> x0 malloc'd copy without spaces around it
trimmed:
    ENTER
    bl trim
    mov x19, x0
    mov x20, x1
    add x0, x20, #1
    bl _rt_alloc
    mov x21, x0
    mov x1, x19
    mov x2, x20
    bl _memcpy
    mov x0, x21
    LEAVE
; text_of(const NV*) -> x0 malloc'd valid UTF-8. A bad byte may become three
text_of:
    ENTER
    mov x19, x0
    ldr w9, [x19, #NV_COUNT]
    add x9, x9, x9, lsl #1
    add x20, x9, #1
    mov x0, x20
    bl _rt_alloc
    mov x21, x0
    mov x0, x19
    mov x1, x21
    mov x2, x20
    bl copy_text
    mov x0, x21
    LEAVE

; rc_new(x0 name, x1 address: malloc'd, now its own) -> RC*
rc_new:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, #RC_SIZE
    bl _rt_alloc
    stp x19, x20, [x0, #SV_NAME]
    mov w9, #-1
    stp w9, w9, [x0, #SV_ONLINE]
    str w9, [x0, #RC_ACCEPT]
    LEAVE
; rc_quiet(RC*): forgets what it was asked and what it answered
rc_quiet:
    ENTER
    mov x19, x0
    ldr x0, [x19, #RC_PING]
    bl _net_status_free
    str xzr, [x19, #RC_PING]
    str wzr, [x19, #RC_STATE]
    ldp x0, x20, [x19, #SV_MOTD]
    bl _free
    mov x0, x20
    bl _free
    stp xzr, xzr, [x19, #SV_MOTD]
    str xzr, [x19, #SV_STATUS]      ; and the ping
    mov w9, #-1
    stp w9, w9, [x19, #SV_ONLINE]
    LEAVE
rc_free:
    ENTER
    mov x19, x0
    bl rc_quiet
    mov x0, x19
    mov x1, #0
    bl take_icon
    ldp x0, x20, [x19, #SV_NAME]
    bl _free
    mov x0, x20
    bl _free
    mov x0, x19
    bl _free
    LEAVE

; unbase64(cstr, u64 *len) -> malloc'd bytes, or 0 when it is none (skins.rs base64_decode: '=' at the end either
; complete or left out)
unbase64:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov w22, #0                     ; '=' at the end
1:  cbz x21, 2f
    add x9, x19, x21
    ldurb w9, [x9, #-1]
    cmp w9, #'='
    b.ne 2f
    sub x21, x21, #1
    add w22, w22, #1
    b 1b
2:  and w9, w21, #3
    cmp w9, #1
    b.eq 8f
    cbz w22, 3f
    mov w10, #4
    sub w10, w10, w9
    cmp w22, w10                    ; whole groups need none, so 4 is wrong too
    b.ne 8f
    cmp w22, #2
    b.hi 8f
3:  add x0, x21, #4
    bl _rt_alloc
    mov x23, x0
    mov w24, #0                     ; bits
    mov w25, #0                     ; how many
    mov x26, x23
4:  cbz x21, 6f
    ldrb w9, [x19], #1
    sub x21, x21, #1
    sub w10, w9, #'A'
    cmp w10, #26
    b.lo 5f
    sub w10, w9, #'a'
    cmp w10, #26
    add w10, w10, #26
    b.lo 5f
    sub w10, w9, #'0'
    cmp w10, #10
    add w10, w10, #52
    b.lo 5f
    mov w10, #62
    cmp w9, #'+'
    b.eq 5f
    mov w10, #63
    cmp w9, #'/'
    b.ne 7f
5:  orr w24, w10, w24, lsl #6
    add w25, w25, #6
    cmp w25, #8
    b.lo 4b
    sub w25, w25, #8
    lsr w9, w24, w25
    strb w9, [x26], #1
    b 4b
6:  sub x9, x26, x23
    str x9, [x20]
    mov x0, x23
    b 9f
7:  mov x0, x23
    bl _free
8:  mov x0, #0
9:  LEAVE

; take_icon(RC*, x1 malloc'd base64, now its own, or 0) -> w0 1 when it is a picture that may be kept
take_icon:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #RC_B64]
    str x20, [x19, #RC_B64]
    bl _free
    ldr x0, [x19, #SV_ICON]
    str xzr, [x19, #SV_ICON]
    bl slot_free
    mov w0, #0
    cbz x20, 9f
    mov x0, x20
    mov x1, sp
    bl unbase64
    cbz x0, 9f
    ldr x1, [sp]
    bl picture
    str x0, [x19, #SV_ICON]
    mov w0, w1
9:  LEAVE

; publish(): the rows the screens see
publish:
    ADR x9, shown
    ADR x10, servers
    ADR x11, _ui
    LDV w12, nshown
    str x10, [x11, #UI_SERVERS]
    str w12, [x11, #UI_NSERVERS]
1:  cbz w12, 2f
    ldr x13, [x9], #8
    ldp q0, q1, [x13]
    ldp q2, q3, [x13, #32]
    stp q0, q1, [x10], #32
    stp q2, q3, [x10], #32
    sub w12, w12, #1
    b 1b
2:  ret

; list_clear()
list_clear:
    ENTER
    ADR x19, shown
    LDV w20, nshown
    bl 1f
    ADR x19, hidden
    LDV w20, nhidden
    bl 1f
    STV wzr, nshown
    STV wzr, nhidden
    LEAVE
1:  stp x29, x30, [sp, #-16]!
2:  cbz w20, 3f
    ldr x0, [x19]
    str xzr, [x19], #8
    bl rc_free
    sub w20, w20, #1
    b 2b
3:  ldp x29, x30, [sp], #16
    ret

; servers_file(u64 *len, stat*) -> x0 malloc'd bytes or 0, w1 as read_at, x2 hash, 0 without a file
servers_file:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, home_dir
    MOV32 w1, 0x01100000
    bl _open
    mov w21, w0
    mov x0, #0
    mov w1, #1
    mov x2, #0
    tbnz w21, #31, 9f
    mov w0, w21
    CSTR x1, "servers.dat"
    mov x2, x19
    mov x3, #MAX_NBT
    mov x4, x20
    bl read_at
    mov x22, x0
    mov w23, w1
    mov w0, w21
    bl _close
    mov x2, #0
    cbz x22, 8f
    mov x0, x22
    ldr x1, [x19]
    bl _rt_hash64
    mov x2, x0
8:  mov x0, x22
    mov w1, w23
9:  LEAVE

; servers_load(): servers.rs load_all and read_for_update. Rows that can be read are shown; a file with anything wrong in it
; is not written again
.set SL_ROOT, 0
.set SL_LIST, 48
.set SL_ROW, 96
.set SL_V, 144
.set SL_NI, 192
.set SL_LEN, 224
.set SL_ST, 240
servers_load:
    ENTER SL_ST+ST_SIZE
    bl list_clear
    STV wzr, sv_dirty
    mov w20, #1                     ; may be written
    mov x19, #0
    add x0, sp, #SL_LEN
    add x1, sp, #SL_ST
    bl servers_file
    STV x2, sv_hash
    cmp w1, #1
    b.eq 9f
    mov w20, #0
    cbz x0, 9f
    mov x19, x0
    mov x1, x0
    add x0, sp, #SL_ROOT
    ldr x2, [sp, #SL_LEN]
    bl _nbtr_root
    cbz w0, 9f
    add x0, sp, #SL_LIST
    add x1, sp, #SL_ROOT
    CSTR x2, "servers"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    mov w20, #1
    add x0, sp, #SL_NI
    add x1, sp, #SL_LIST
    bl _nbtr_iter
1:  add x0, sp, #SL_NI
    add x1, sp, #SL_ROW
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "ip"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.eq 3f
2:  mov w20, #0                     ; a row nobody understands
    b 1b
3:  add x0, sp, #SL_V
    bl text_of
    mov x22, x0
    str wzr, [sp, #SL_V+NV_COUNT]
    add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "name"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.eq 31f
    str wzr, [sp, #SL_V+NV_COUNT]   ; no name shows as an empty one
31: add x0, sp, #SL_V
    bl text_of
    mov x1, x22
    bl rc_new
    mov x21, x0
    add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "icon"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4f
    add x0, sp, #SL_V
    bl text_of
    mov x1, x0
    mov x0, x21
    bl take_icon
4:  add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "acceptTextures"
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    b.ne 5f
    add x0, sp, #SL_V
    bl _nbtr_int
    cmp x0, #0
    cset w9, ne
    str w9, [x21, #RC_ACCEPT]
5:  add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "acceptedCodeOfConduct"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 6f
    add x0, sp, #SL_V
    bl _nbtr_int
    str w0, [x21, #RC_CONDUCT]
6:  add x0, sp, #SL_V
    add x1, sp, #SL_ROW
    CSTR x2, "hidden"
    bl _nbtr_get
    cmp w0, #TAG_LONG               ; servers.rs: whole numbers only, cut to a byte
    b.hi 7f
    cbz w0, 7f
    add x0, sp, #SL_V
    bl _nbtr_int
    tst w0, #0xff
    b.eq 7f
    LDV w9, nhidden
    cmp w9, #MAXHIDDEN
    b.hs 8f
    ADR x10, hidden
    str x21, [x10, x9, lsl #3]
    add w9, w9, #1
    STV w9, nhidden
    b 1b
7:  LDV w9, nshown
    cmp w9, #MAXROWS
    b.hs 8f
    ADR x10, shown
    str x21, [x10, x9, lsl #3]
    add w9, w9, #1
    STV w9, nshown
    b 1b
8:  mov x0, x21                     ; more than there is room for: show these, change nothing
    bl rc_free
    mov w20, #0
    b 1b
9:  STV w20, sv_ok
    mov x0, x19
    bl _free
    cbnz w20, 10f
    NOTE "servers.dat cannot be read in full, so the list is not changed."
10: LEAVE

; servers_save() -> w0 0 or -1: servers.rs write_all. Refuses when the file is not the one that was read
.set SS_NW, 0
.set SS_LEN, 32
.set SS_ST, 48
servers_save:
    ENTER SS_ST+ST_SIZE
    mov w28, #-1
    LDV w9, sv_ok
    cbz w9, 9f
    add x0, sp, #SS_LEN
    add x1, sp, #SS_ST
    bl servers_file
    mov x19, x2
    mov w20, w1
    bl _free
    tbnz w20, #31, 9f
    LDV x9, sv_hash
    cmp x9, x19
    b.ne 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "servers"
    mov w2, #TAG_COMPOUND
    LDV w21, nshown
    LDV w22, nhidden
    add w3, w21, w22
    bl _nbtw_list
    ADR x23, shown
    mov w24, #0
1:  cbnz w21, 2f
    cbnz w24, 5f
    mov w24, #1
    mov w21, w22
    ADR x23, hidden
    cbz w21, 5f
2:  ldr x25, [x23], #8
    sub w21, w21, #1
    mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "name"
    ldr x2, [x25, #SV_NAME]
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "ip"
    ldr x2, [x25, #SV_ADDR]
    bl _nbtw_string
    ldr x2, [x25, #RC_B64]
    cbz x2, 3f
    mov x0, sp
    CSTR x1, "icon"
    bl _nbtw_string
3:  ldrsw x2, [x25, #RC_ACCEPT]
    tbnz w2, #31, 4f
    mov x0, sp
    CSTR x1, "acceptTextures"
    bl _nbtw_byte
4:  ldrsw x2, [x25, #RC_CONDUCT]
    cbz w2, 41f
    mov x0, sp
    CSTR x1, "acceptedCodeOfConduct"
    bl _nbtw_int
41: mov x0, sp
    CSTR x1, "hidden"
    mov x2, x24
    bl _nbtw_byte
    mov x0, sp
    bl _nbtw_end
    b 1b
5:  mov x0, sp
    bl _nbtw_end
    ADR x0, home_dir
    bl _rt_mkdirs
    ADR x0, home_dir
    MOV32 w1, 0x01100000
    bl _open
    tbnz w0, #31, 8f
    mov w26, w0
    CSTR x1, "servers.dat"
    ldp x2, x3, [sp]
    bl write_at
    mov w28, w0
    mov w0, w26
    bl _close
    cbnz w28, 8f
    ldp x0, x1, [sp]
    bl _rt_hash64
    STV x0, sv_hash
    STV wzr, sv_dirty
8:  mov x0, sp
    bl _nbtw_free
9:  mov w0, w28
    LEAVE

; ask_all(): every shown server is to be asked
ask_all:
    ADR x9, shown
    LDV w10, nshown
    mov w11, #1
1:  cbz w10, 2f
    ldr x12, [x9], #8
    str w11, [x12, #RC_STATE]
    sub w10, w10, #1
    b 1b
2:  ret

reload:
    stp x29, x30, [sp, #-16]!
    bl servers_load
    bl ask_all
    bl publish
    ldp x29, x30, [sp], #16
    ret

; keep(): after a change. When it cannot be saved the list is what the file says again
keep:
    stp x29, x30, [sp, #-16]!
    bl servers_save
    cbz w0, 1f
    bl reload
    NOTE "The server list could not be saved. Did another game change it?"
    b 2f
1:  bl publish
2:  ldp x29, x30, [sp], #16
    ret

; server(x0 index or SV*) -> x0 RC* or 0, w1 index
server:
    stp x29, x30, [sp, #-16]!
    ADR x1, servers
    LDV w2, nshown
    bl row
    mov w1, w0
    mov x0, #0
    tbnz w1, #31, 1f
    ADR x9, shown
    ldr x0, [x9, x1, lsl #3]
1:  ldp x29, x30, [sp], #16
    ret

; _lists_server_addr(x0 index or SV*) -> cstr address as typed, or 0. Good until the list changes. _lists_addr splits it
FN _lists_server_addr
    stp x29, x30, [sp, #-16]!
    bl server
    cbz x0, 1f
    ldr x0, [x0, #SV_ADDR]
1:  ldp x29, x30, [sp], #16
    ret

sv_add:                             ; x0 name, x1 address
    ENTER
    mov x20, x1
    LDV w9, nshown
    cmp w9, #MAXROWS
    b.hs 8f
    bl trimmed
    mov x19, x0
    mov x0, x20
    bl trimmed
    mov x20, x0
    ADR x21, hidden                 ; ServerList.unhide: joined before, so it keeps its settings
    LDV w22, nhidden
    mov w23, #0
1:  cmp w23, w22
    b.hs 3f
    ldr x24, [x21, x23, lsl #3]
    ldr x0, [x24, #SV_ADDR]
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add w23, w23, #1
    b 1b
2:  add x0, x21, x23, lsl #3
    add x1, x0, #8
    sub w22, w22, #1
    STV w22, nhidden
    sub w2, w22, w23
    lsl x2, x2, #3
    bl _memmove
    mov x0, x20
    bl _free
    ldr x0, [x24, #SV_NAME]
    str x19, [x24, #SV_NAME]
    bl _free
    mov x0, x24
    mov x1, #0
    bl take_icon
    b 4f
3:  mov x0, x19
    mov x1, x20
    bl rc_new
    mov x24, x0
4:  mov w9, #1
    str w9, [x24, #RC_STATE]
    LDV w9, nshown
    ADR x10, shown
    str x24, [x10, x9, lsl #3]
    add w9, w9, #1
    STV w9, nshown
    bl keep
    b 9f
8:  NOTE "The server list is full."
9:  LEAVE

sv_edit:                            ; x0 server, x1 name, x2 address
    ENTER
    mov x20, x1
    mov x21, x2
    bl server
    cbz x0, 9f
    mov x19, x0
    mov x0, x20
    bl trimmed
    mov x20, x0
    mov x0, x21
    bl trimmed
    mov x21, x0
    ldp x22, x23, [x19, #SV_NAME]
    stp x20, x21, [x19, #SV_NAME]
    mov x0, x22
    bl _free
    mov x0, x23
    bl _free
    mov x0, x19
    bl rc_quiet
    mov w9, #1
    str w9, [x19, #RC_STATE]
    bl keep
9:  LEAVE

sv_delete:                          ; x0 server
    ENTER
    bl server
    cbz x0, 9f
    mov w20, w1
    bl rc_free
    LDV w9, nshown
    sub w9, w9, #1
    STV w9, nshown
    ADR x10, shown
    add x0, x10, x20, lsl #3
    add x1, x0, #8
    sub w2, w9, w20
    lsl x2, x2, #3
    bl _memmove
    bl keep
9:  LEAVE

sv_move:                            ; x0 server, w1 -1 or 1. What it answered moves along
    ENTER
    mov w20, w1
    bl server
    cbz x0, 9f
    add w9, w1, w20
    LDV w10, nshown
    cmp w9, w10
    b.hs 9f
    ADR x10, shown
    ldr x11, [x10, x9, lsl #3]
    str x0, [x10, x9, lsl #3]
    str x11, [x10, x1, lsl #3]
    bl keep
9:  LEAVE

; ---- addresses

; port(x0 text) -> w0 number or -1. servers.rs parse_port: nothing = 25565. Leaf
port:
    ldrb w9, [x0]
    mov w1, #25565
    cbz w9, 5f
    mov w10, #0
    cmp w9, #'-'
    b.ne 1f
    mov w10, #1
    add x0, x0, #1
1:  mov w1, #0
    ldrb w9, [x0], #1
2:  sub w9, w9, #'0'
    cmp w9, #9
    b.hi 8f
    mov w11, #10
    madd w1, w1, w11, w9
    lsr w9, w1, #16
    cbnz w9, 8f
    ldrb w9, [x0], #1
    cbnz w9, 2b
    cbz w10, 5f
    cbnz w1, 8f                     ; -0 is a number, -1 no port
5:  mov w0, w1
    ret
8:  mov w0, #-1
    ret

; _lists_addr(cstr typed, char *host, x2 cap, u32 *port) -> w0 1, or 0 when it is no address: host, host:port or
; [v6]:port, 25565 without a port (servers.rs parse_address). A ?query and an id@ in front are left out
FN _lists_addr
    ENTER 1024
    mov x19, x1
    mov x20, x2
    mov x21, x3
    bl trim
    cmp x1, #1023
    b.hs 8f
    add x2, x1, #1
    mov x1, x0
    mov x0, sp
    bl _strlcpy
    mov x0, sp
    mov w1, #'?'
    bl _strrchr
    cbz x0, 1f
    strb wzr, [x0]
1:  mov x22, sp
    mov x0, sp
    mov w1, #'@'
    bl _strchr
    cbz x0, 2f
    add x22, x0, #1
2:  mov w23, #25565
    ldrb w9, [x22]
    cbz w9, 8f
    cmp w9, #'['
    b.ne 3f
    add x22, x22, #1
    mov x0, x22
    mov w1, #']'
    bl _strchr
    cbz x0, 8f
    mov x24, x0
    strb wzr, [x24], #1
    mov x0, x22
    mov w1, #':'
    bl _strchr
    cbz x0, 8f
    ldrb w9, [x24], #1
    cbz w9, 5f
    cmp w9, #':'
    b.ne 8f
    ldrb w9, [x24]                  ; digits only here
    cmp w9, #'-'
    b.eq 8f
    mov x0, x24
    b 4f
3:  mov x0, x22
    mov w1, #':'
    bl _strchr
    cbz x0, 5f
    mov x24, x0
    add x0, x0, #1
    mov w1, #':'
    bl _strchr
    cbnz x0, 5f                     ; two or more: IPv6 without brackets
    cmp x24, x22
    b.eq 8f
    strb wzr, [x24]
    add x0, x24, #1
4:  bl port
    tbnz w0, #31, 8f
    mov w23, w0
5:  mov x9, x22                     ; servers.rs idn_accepts: labels of 1 to 63. Other letters than ASCII are not
    mov w10, #0                     ; converted, so they are refused
6:  ldrb w11, [x9], #1
    cbz w11, 7f
    tbnz w11, #7, 8f
    add w10, w10, #1
    cmp w11, #'.'
    b.ne 61f
    subs w10, w10, #1
    b.ne 62f
    ldrb w12, [x9]                  ; an empty label: only a lone dot passes
    cbnz w12, 8f
    sub x12, x9, #1
    cmp x12, x22
    b.ne 8f
62: mov w10, #0
    b 6b
61: cmp w10, #63
    b.ls 6b
    b 8f
7:  mov x0, x19
    mov x1, x22
    mov x2, x20
    bl _strlcpy
    cmp x0, x20
    b.hs 8f
    str w23, [x21]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---- answers

; horizon-client-core/src/text.rs COLORS, in the order of their codes 0 to f
.section __TEXT,__const
.p2align 2
colors:
    .long 0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xFFAA00, 0xAAAAAA
    .long 0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
.text
; code_of(w0 RGB) -> w0 character of the nearest of the 16 colors. Leaf
code_of:
    ADR x9, colors
    mov w10, #0
    mov w11, #-1                    ; smallest distance so far
    mov w12, #0
1:  ldr w13, [x9], #4
    mov w16, #0
.irp lo, 0, 8, 16
    ubfx w14, w13, #\lo, #8
    ubfx w15, w0, #\lo, #8
    sub w14, w14, w15
    madd w16, w14, w14, w16
.endr
    cmp w16, w11
    csel w11, w16, w11, lo
    csel w12, w10, w12, lo
    add w10, w10, #1
    cmp w10, #16
    b.lo 1b
    add w0, w12, #'0'
    cmp w12, #10
    add w9, w12, #'a'-10
    csel w0, w0, w9, lo
    ret

; motd(const NSR*) -> x0 malloc'd text with section-sign codes for its styles
motd:
    ENTER
    mov x19, x0
    mov x0, #2048
    bl _rt_alloc
    mov x20, x0
    mov x21, x0                     ; write here
    add x22, x19, #NSR_MOTD
    mov w23, #0                     ; byte of the text
    add x24, x19, #NSR_SPANS
    ldr w25, [x19, #NSR_NSPANS]
    mov w26, #0                     ; end of the open span
    b 1f
code:                               ; w9: writes a code
    mov w10, #0xa7c2
    strh w10, [x21], #2
    strb w9, [x21], #1
    ret
1:  cbz w26, 2f
    cmp w23, w26
    b.lo 5f
    mov w9, #'r'
    bl code
    mov w26, #0
2:  cbz w25, 5f
    ldp w9, w10, [x24, #TS_START]
    cbz w10, 4f
    ldp w11, w12, [x24, #TS_COLOR]
    cmn w11, #1                     ; plain text has a span as well
    ccmp w12, #0, #0, eq
    b.eq 4f
    cmp w23, w9
    b.lo 5f
    add w26, w9, w10
    ldr w0, [x24, #TS_COLOR]
    cmn w0, #1
    b.eq 3f
    bl code_of
    mov w9, w0
    bl code
3:  ldr w27, [x24, #TS_FLAGS]
.irp c, 'l', 'o', 'n', 'm', 'k'     ; bold, italic, underlined, strikethrough, obfuscated
    tbz w27, #0, 31f
    mov w9, #\c
    bl code
31: lsr w27, w27, #1
.endr
4:  add x24, x24, #TS_SIZE
    sub w25, w25, #1
    b 1b
5:  ldrb w9, [x22, w23, uxtw]
    cbz w9, 6f
    strb w9, [x21], #1
    add w23, w23, #1
    b 1b
6:  mov x0, x20
    LEAVE

; favicon(RC*, cstr base64): a new picture takes the old one's place, one that cannot be used clears it
favicon:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _strlen
    add x0, x0, #1
    bl _rt_alloc
    mov x21, x0
    mov x9, x0
1:  ldrb w10, [x20], #1
    cmp w10, #'\n'
    b.eq 1b
    strb w10, [x9], #1
    cbnz w10, 1b
    ldr x1, [x19, #RC_B64]
    cbz x1, 2f
    mov x0, x21
    bl _strcmp
    cbnz w0, 2f
    mov x0, x21                     ; the same as before
    bl _free
    b 9f
2:  ldr x22, [x19, #RC_B64]
    mov x0, x19
    mov x1, x21
    bl take_icon
    cbnz w0, 3f
    mov x0, x19
    mov x1, #0
    bl take_icon
    cbz x22, 9f                     ; it had none, it has none
3:  mov w9, #1
    STV w9, sv_dirty
9:  LEAVE

; answered(RC*, const NSR*)
answered:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    bl motd
    str x0, [x19, #SV_MOTD]
    ldp w9, w10, [x20, #NSR_LATENCY] ; and the protocol
    str w9, [x19, #SV_PING]
    ldr x11, [x20, #NSR_ONLINE]     ; both counts
    str x11, [x19, #SV_ONLINE]
    mov w9, #PROTOCOL
    cmp w10, w9
    mov w9, #1
    mov w11, #3
    csel w9, w9, w11, eq
    str w9, [x19, #SV_STATUS]
    add x0, x20, #NSR_VERSION
    ldrb w9, [x0]
    cbnz w9, 1f
    CSTR x0, "?"
    cmn w10, #1
    b.ne 1f
    CSTR x0, "multiplayer.status.old"
    bl _gui_tr
1:  bl _strdup
    str x0, [x19, #SV_VERSION]
    ldr x1, [x20, #NSR_FAVICON]
    cbz x1, 9f
    mov x0, x19
    bl favicon
9:  LEAVE

; ask(RC*)
ask:
    ENTER 272
    mov x19, x0
    bl rc_quiet
    ldr x0, [x19, #SV_ADDR]
    mov x1, sp
    mov x2, #256
    add x3, sp, #256
    bl _lists_addr
    cbz w0, 8f
    mov x0, sp
    ldr w1, [sp, #256]
    bl _net_status
    str x0, [x19, #RC_PING]
    bl _rt_time_ns
    str x0, [x19, #RC_SINCE]
    mov w9, #2
    str w9, [x19, #RC_STATE]
    b 9f
8:  mov w9, #2                      ; cannot connect
    str w9, [x19, #SV_STATUS]
9:  LEAVE

; _lists_poll(): once a frame. Asks the servers that wait and takes the answers that came
FN _lists_poll
    ENTER NSR_SIZE
    mov w20, #0                     ; asked now
    mov w21, #0                     ; something is new
    mov w22, #0                     ; pass: 0 collect, 1 ask
1:  ADR x23, shown
    LDV w24, nshown
2:  cbz w24, 7f
    sub w24, w24, #1
    ldr x19, [x23], #8
    ldr w9, [x19, #RC_STATE]
    cbz w9, 2b
    cbnz w22, 5f
    cmp w9, #2
    b.ne 2b
    ldr x0, [x19, #RC_PING]
    mov x1, sp
    bl _net_status_poll
    cbnz w0, 3f
    bl _rt_time_ns
    ldr x9, [x19, #RC_SINCE]
    sub x0, x0, x9
    MOV64 x9, PING_NS
    cmp x0, x9
    mov w0, #-1
    cinc w20, w20, ls
    b.ls 2b
3:  mov w21, #1
    str wzr, [x19, #RC_STATE]
    tbz w0, #31, 4f
    mov w9, #2
    str w9, [x19, #SV_STATUS]
    b 41f
4:  mov x0, x19
    mov x1, sp
    bl answered
41: ldr x0, [x19, #RC_PING]
    str xzr, [x19, #RC_PING]
    bl _net_status_free
    b 2b
5:  cmp w9, #1
    b.ne 2b
    cmp w20, #MAXPING
    b.hs 7f
    mov x0, x19
    bl ask
    add w20, w20, #1
    mov w21, #1
    b 2b
7:  add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    cbnz w20, 8f                    ; the file is written once, when all have answered
    LDV w9, sv_dirty
    cbz w9, 8f
    STV wzr, sv_dirty
    bl servers_save
8:  cbz w21, 9f
    bl publish
9:  LEAVE

; ---------------------------------------------------------------- actions

; _lists_action(w0 UA_*, x1, x2, x3) -> w0 1 when it was one of ours
FN _lists_action
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    cmp w19, #UA_WORLDS
    b.ne 1f
    mov x0, #0
    bl _lists_worlds
    b 8f
1:  cmp w19, #UA_SERVERS
    b.eq 2f
    cmp w19, #UA_DELETE
    ccmp w19, #UA_RENAME, #4, ne
    b.eq 11f
    sub w9, w19, #UA_SV_ADD         ; SV_ADD, SV_EDIT, SV_DELETE, SV_MOVE, REFRESH
    cmp w9, #UA_REFRESH-UA_SV_ADD
    mov w0, #0
    b.hi 9f
11: mov x0, #0                      ; what went wrong before is no longer news
    bl note
    cmp w19, #UA_REFRESH
    b.ne 3f
2:  bl reload
    b 8f
3:  mov x0, x20
    mov x1, x21
    cmp w19, #UA_DELETE
    b.ne 4f
    bl _lists_delete
    b 8f
4:  cmp w19, #UA_RENAME
    b.ne 5f
    bl _lists_rename
    b 8f
5:  cmp w19, #UA_SV_ADD
    b.ne 6f
    bl sv_add
    b 8f
6:  cmp w19, #UA_SV_EDIT
    b.ne 7f
    mov x2, x22
    bl sv_edit
    b 8f
7:  cmp w19, #UA_SV_DELETE
    b.ne 71f
    bl sv_delete
    b 8f
71: bl sv_move
8:  mov w0, #1
9:  LEAVE
