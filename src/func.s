; Data packs of a world: functions with macros, function tags, predicates, /function, /return's frames, /schedule, /reload and
; /datapack, "execute if function", and what runs with each tick. command.s parses and runs single lines, gamecmd.s has the hooks.
;   _fn_load(): the packs of the world that _save_path knows, and what was scheduled. #minecraft:load runs with the next tick
;   _fn_clear(): forgets them. _fn_save() -> w0 0 or -1: the schedule
;   _fn_run(CX*, w1 C_*) -> x0 result, HOOK_NO for another command: C_FUNCTION to C_PACK_OFF, and C_EXECUTE for "if function"
;   _fn_tick(): #load once, then #tick, before the game time moves on. _fn_due(x0 game time): what is scheduled until then
;   _fn_call(cstr id, const CS*): runs a function if there is one, without a word: rewards of advancements
;   _fn_list(w1 L_*, w2 i) -> cstr or 0. _fn_pred(cstr id) -> NT* of a predicate or 0
;   _fn_trial(cstr id) -> x0 its bytes as an unnamed root of NBT, x1 length, or 0: the configuration of a trial spawner. They
;   are read when the world is opened and stay what they are, /reload or not (mobs/trial_spawner.rs Configs)
; Rules, below reference/horizon/crates: horizon-client/src/game/administration/functions.rs (running, commands, schedule),
; horizon-client-render/src/datapack.rs (packs, files, macros, tags).
; Main thread. x28 is the CX of command.s, as in datacmd.s: _cx_failk and _cx_failm do not come back.
; Not here: overlays of packs, feature packs, /datapack create (needs level 4), allowed_symlinks.txt (no link is followed), and
; every other kind of file in a pack.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "nbtree.inc"

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set LEVEL, 2                   ; GAMEMASTERS: what a function may do
.set MAX_DEPTH, 8192            ; functions.rs, MAX_FUNCTION_DEPTH
.set MAX_LINE, 2000000          ; datapack.rs, MAX_FUNCTION_LINE_LENGTH, in UTF-16 units
.set DEEP, 256<<20              ; stack for functions that call each other; only what is used becomes memory
.set STORE, 1<<30               ; address space of one loading
.set PATH_CAP, 1024
.set FILE_MAX, 1<<30            ; of a file when it is unpacked
.set MAXPACK, 512
.set MAX_STEPS, 1000000         ; entries looked at while one tag is expanded

.set TAG_BYTE, 1
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0                  ; of nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set DE_NAMLEN, 18              ; struct dirent of Darwin arm64
.set DE_TYPE, 20
.set DE_NAME, 21
.set DT_DIR, 4
.set DT_REG, 8
.set DT_LNK, 10

; FS: everything one loading gave, at the start of its memory
.set FS_AT, 0
.set FS_END, 8
.set FS_NT, 16                  ; an arena of nbtree.s
.set FS_FU, 48                  ; {array, u32 n, u32 room}: FU, by id
.set FS_TG, 64                  ; TG
.set FS_PR, 80                  ; PR, by id
.set FS_NEXT, 96                ; an older one that a running function may still use
.set FS_SIZE, 112
; FU: a function. FL: a line of it
.set FU_ID, 0
.set FU_LINES, 8
.set FU_PARAMS, 16              ; cstr[]: names of its macro variables
.set FU_N, 24
.set FU_NP, 28
.set FU_SIZE, 32
.set FL_TEXT, 0
.set FL_MACRO, 8                ; u32 1 = with variables
.set FL_SIZE, 16
; TG: a function tag. TE: an entry of it
.set TG_ID, 0
.set TG_ENT, 8                  ; {array, u32 n, u32 room}
.set TG_BAD, 24                 ; u32 1 = something it requires is missing
.set TG_OPEN, 28                ; u32 it is being expanded
.set TG_SIZE_, 32
.set TE_NAME, 0                 ; with # for a tag
.set TE_REQ, 8
.set TE_REM, 12                 ; u32 1 = takes away
.set TE_SIZE, 16
.set PR_ID, 0
.set PR_NT, 8
.set PR_SIZE, 16
; V: a growing list of FU*
.set V_P, 0
.set V_N, 8
.set V_CAP, 12
.set V_SIZE, 16
; TQ: something scheduled, by time, then in the order it was asked for
.set TQ_TIME, 0
.set TQ_ID, 8
.set TQ_SIZE, 16

.zerofill __DATA,__bss,fn_fs,8,3
.zerofill __DATA,__bss,fn_dead,8,3
.zerofill __DATA,__bss,fn_open,4,2      ; a world is open
.zerofill __DATA,__bss,fn_first,4,2     ; #load has not run yet
.zerofill __DATA,__bss,fn_depth,4,2
.zerofill __DATA,__bss,fn_most,4,2      ; the deepest since the stack was given back
.zerofill __DATA,__bss,fn_stack,8,3
.zerofill __DATA,__bss,fn_steps,4,2
.zerofill __DATA,__bss,fn_scr,32,3      ; an arena for what is read and forgotten at once
.zerofill __DATA,__bss,fn_path,PATH_CAP,3
.zerofill __DATA,__bss,fn_id,PATH_CAP,3
.zerofill __DATA,__bss,fn_name,PATH_CAP+16,3
.zerofill __DATA,__bss,pk_id,MAXPACK*8,3    ; cstr[]: every pack there is, by name
.zerofill __DATA,__bss,pk_n,4,2
.zerofill __DATA,__bss,on_id,MAXPACK*8+8,3  ; those that are on, lowest first, with "vanilla"
.zerofill __DATA,__bss,on_n,4,2
.zerofill __DATA,__bss,off_id,MAXPACK*8,3   ; those that were turned off
.zerofill __DATA,__bss,off_n,4,2
.zerofill __DATA,__bss,tq,16,3          ; {TQ[], u32 n, u32 room}
.zerofill __DATA,__bss,tq_dirty,4,2
.zerofill __DATA,__bss,tr_v,V_SIZE,3        ; V of TR*, in the order of the packs: of equal ids the last counts
.zerofill __DATA,__bss,tr_on,4,2            ; 1 while a world is opened
; TR, from malloc: the bytes, then the id
.set TR_LEN, 0
.set TR_ID, 8
.set TR_BYTES, 16

.macro LD r, sym
    adrp x\r, \sym@PAGE
    ldr x\r, [x\r, \sym@PAGEOFF]
.endm
.macro LDw r, sym
    adrp x\r, \sym@PAGE
    ldr w\r, [x\r, \sym@PAGEOFF]
.endm
.macro ST r, sym                ; clobbers x17
    adrp x17, \sym@PAGE
    str x\r, [x17, \sym@PAGEOFF]
.endm
.macro STw r, sym
    adrp x17, \sym@PAGE
    str w\r, [x17, \sym@PAGEOFF]
.endm
.macro G name                   ; x0 = AV* of an argument, or 0
    CSTR x1, "\name"
    bl _cx_get
.endm
.macro IS reg, text             ; flags: eq when \reg is that word
    mov x0, \reg
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
.endm
.macro FAILK key
    CSTR x0, "\key"
    bl _cx_failk
.endm
.macro M key
    CSTR x0, "\key"
    bl _cx_msg
.endm
.macro MS reg
    mov x1, \reg
    bl _cx_arg_s
.endm
.macro MI reg
    mov x1, \reg
    bl _cx_arg_i
.endm

.text
; ---------------------------------------------------------------- memory

; al(x27 FS*, x0 bytes) -> x0, 8-aligned, zeroed as it is new. The files are checked against what is left before they are read.
; Clobbers x9-x11
al:
    ldp x9, x10, [x27, #FS_AT]
    add x0, x0, #7
    and x0, x0, #~7
    add x11, x9, x0
    cmp x11, x10
    b.hi 1f
    str x11, [x27, #FS_AT]
    mov x0, x9
    ret
1:  CSTR x0, "data packs: out of memory"
    bl _rt_panic
; more(x27 FS*, x0 {array, n, room}, w1 bytes of one) -> x0 a new one at the end, zeroed
more:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    ldp w9, w10, [x19, #8]
    cmp w9, w10
    b.lo 1f
    lsl w10, w10, #1
    add w10, w10, #8
    str w10, [x19, #12]
    umull x0, w10, w20
    bl al
    ldr x1, [x19]
    str x0, [x19]
    ldr w9, [x19, #8]
    umull x2, w9, w20
    bl _memcpy
1:  ldr w9, [x19, #8]
    add w10, w9, #1
    str w10, [x19, #8]
    ldr x0, [x19]
    umaddl x0, w9, w20, x0
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; dup(x27 FS*, x0 bytes, x1 n) -> x0 a NUL-terminated copy
dup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x0, x1, #1
    bl al
    ldp x1, x2, [sp, #16]
    strb wzr, [x0, x2]
    ldp x29, x30, [sp], #32
    b _memcpy
; fs_free(x0 FS* or 0)
fs_free:
    cbz x0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #FS_NT]                ; the memory of its arena, as _nt_begin mapped it
    cbz x9, 2f
    ldr x10, [x0, #FS_NT+16]
    sub x1, x10, x9
    mov x0, x9
    bl _munmap
2:  ldr x0, [sp, #16]
    mov x1, #STORE
    bl _munmap
    ldp x29, x30, [sp], #32
1:  ret
; bury(): frees the old ones. Only when no function runs
bury:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
1:  LD 0, fn_dead
    cbz x0, 9f
    ldr x9, [x0, #FS_NEXT]
    ST 9, fn_dead
    bl fs_free
    b 1b
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; nofull: an arena of nbtree.s is full
nofull:
    CSTR x0, "data packs: out of memory"
    bl _rt_panic
; push(x0 V*, x1 FU*)
push:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldp w9, w10, [x0, #V_N]
    cmp w9, w10
    b.lo 1f
    lsl w10, w10, #1
    add w10, w10, #16
    str w10, [x0, #V_CAP]
    ldr x0, [x0]
    uxtw x1, w10
    lsl x1, x1, #3
    bl _realloc
    ldr x9, [sp, #16]
    str x0, [x9]
1:  ldp x0, x1, [sp, #16]
    ldr w9, [x0, #V_N]
    ldr x10, [x0]
    str x1, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x0, #V_N]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- finding things

; find(x0 {array, n}, x1 id, w2 bytes of one) -> x0 the one with that id, which each begins with, or 0. They are sorted
find:
    ENTER
    ldr x19, [x0]
    ldr w20, [x0, #8]
    mov x21, x1
    mov w22, w2
    mov w23, #0
1:  cmp w23, w20
    b.hs 8f
    add w24, w23, w20
    lsr w24, w24, #1
    umaddl x25, w24, w22, x19
    mov x0, x21
    ldr x1, [x25]
    bl _strcmp
    cbz w0, 7f
    tbnz w0, #31, 2f
    add w23, w24, #1
    b 1b
2:  mov w20, w24
    b 1b
7:  mov x0, x25
    LEAVE
8:  mov x0, #0
    LEAVE
; func(x0 id) -> x0 FU* or 0, tag(x0 id without #) -> x0 TG* or 0
func:
    mov x1, x0
    LD 0, fn_fs
    cbz x0, 1f
    add x0, x0, #FS_FU
    mov w2, #FU_SIZE
    b find
1:  ret
tag:
    mov x1, x0
    LD 0, fn_fs
    cbz x0, 1f
    add x0, x0, #FS_TG
    mov w2, #TG_SIZE_
    b find
1:  ret
FN _fn_pred
    mov x1, x0
    LD 0, fn_fs
    cbz x0, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #FS_PR
    mov w2, #PR_SIZE
    bl find
    cbz x0, 2f
    ldr x0, [x0, #PR_NT]
2:  ldp x29, x30, [sp], #16
1:  ret

FN _fn_trial
    ENTER
    mov x19, x0
    ADR x9, tr_v
    ldr x20, [x9]
    ldr w21, [x9, #V_N]
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x22, [x20, w21, uxtw #3]
    ldr x0, [x22, #TR_ID]
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    add x0, x22, #TR_BYTES
    ldr x1, [x22, #TR_LEN]
    LEAVE
8:  mov x0, #0
    LEAVE

; expand(x0 TG*, x1 V*): what it holds, each once, in the order it is first named. A tag that is open again gives nothing
; (datapack.rs, expand)
expand:
    ENTER V_SIZE
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #TG_BAD]
    ldr w10, [x19, #TG_OPEN]
    orr w9, w9, w10
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19, #TG_OPEN]
    ldr x21, [x19, #TG_ENT]
    ldr w22, [x19, #TG_ENT+8]
1:  cbz w22, 8f
    sub w22, w22, #1
    LDw 9, fn_steps
    MOV32 w10, MAX_STEPS
    cmp w9, w10
    b.hs 8f
    add w9, w9, #1
    STw 9, fn_steps
    stp xzr, xzr, [sp]
    ldr x23, [x21, #TE_NAME]
    ldr w24, [x21, #TE_REM]
    add x21, x21, #TE_SIZE
    ldrb w9, [x23]
    cmp w9, #'#'
    b.eq 2f
    mov x0, x23
    bl func
    cbz x0, 1b
    mov x1, x0
    mov x0, sp
    bl push
    b 3f
2:  add x0, x23, #1
    bl tag
    cbz x0, 1b
    mov x1, sp
    bl expand
3:  ldr x25, [sp, #V_P]
    ldr w26, [sp, #V_N]
4:  cbz w26, 7f
    sub w26, w26, #1
    ldr x1, [x25], #8
    ldr x9, [x20, #V_P]                 ; is it there already?
    ldr w10, [x20, #V_N]
    mov w11, #0
5:  cmp w11, w10
    b.hs 6f
    ldr x12, [x9, w11, uxtw #3]
    cmp x12, x1
    add w11, w11, #1
    b.ne 5b
    cbz w24, 4b
51: cmp w11, w10                        ; it goes
    b.hs 52f
    ldr x12, [x9, w11, uxtw #3]
    sub w13, w11, #1
    str x12, [x9, w13, uxtw #3]
    add w11, w11, #1
    b 51b
52: sub w10, w10, #1
    str w10, [x20, #V_N]
    b 4b
6:  cbnz w24, 4b
    mov x0, x20
    bl push
    b 4b
7:  ldr x0, [sp, #V_P]
    bl _free
    b 1b
8:  str wzr, [x19, #TG_OPEN]
9:  LEAVE
; members(x0 tag's id without #, x1 V*) -> w0 1, 0 when there is no such tag or it is invalid
members:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    stp xzr, xzr, [x1]
    bl tag
    cbz x0, 1f
    ldr w9, [x0, #TG_BAD]
    cbnz w9, 2f
    STw zr, fn_steps
    ldr x1, [sp, #16]
    bl expand
    mov w0, #1
    b 1f
2:  mov w0, #0
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- which packs there are

; has(x0 cstr[], w1 n, x2 id) -> w0 its index or -1
has:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
1:  cmp w22, w20
    b.hs 8f
    ldr x0, [x19, w22, uxtw #3]
    mov x1, x21
    bl _strcmp
    cbz w0, 9f
    add w22, w22, #1
    b 1b
8:  mov w22, #-1
9:  mov w0, w22
    LEAVE
; takeout(x0 cstr[], x1 u32* n, w2 index): that one goes and is freed
takeout:
    ldr w9, [x1]
    sub w9, w9, #1
    str w9, [x1]
    ldr x10, [x0, w2, uxtw #3]
1:  cmp w2, w9
    b.hs 2f
    add w11, w2, #1
    ldr x12, [x0, w11, uxtw #3]
    str x12, [x0, w2, uxtw #3]
    mov w2, w11
    b 1b
2:  mov x0, x10
    b _free
; putin(x0 cstr[], x1 u32* n, w2 index, x3 id): a copy of it comes in there. More than MAXPACK are left out
putin:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w22, [x1]
    cmp w22, #MAXPACK
    b.hs 9f
    mov x0, x3
    bl _strdup
    add w9, w22, #1
    str w9, [x20]
1:  cmp w22, w21
    b.ls 2f
    sub w9, w22, #1
    ldr x10, [x19, w9, uxtw #3]
    str x10, [x19, w22, uxtw #3]
    mov w22, w9
    b 1b
2:  str x0, [x19, w21, uxtw #3]
9:  LEAVE
.macro HAS list, id             ; w0 = index of \id in pk, on or off, or -1
    ADR x0, \list\()_id
    LDw 1, \list\()_n
    mov x2, \id
    bl has
.endm
.macro PUTIN list, at, id
    ADR x0, \list\()_id
    ADR x1, \list\()_n
    mov w2, \at
    mov x3, \id
    bl putin
.endm
.macro TAKEOUT list, at          ; \at may be w0, where HAS leaves it
    mov w2, \at
    ADR x0, \list\()_id
    ADR x1, \list\()_n
    bl takeout
.endm

; packpath(x0 id "file/..."): its path into fn_path -> w0 the length, -1 when it is too long or no world is open
packpath:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x0, fn_path
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "datapacks"
    bl _save_path
    tbnz x0, #63, 9f
    ldr x9, [sp, #16]
    cbz x9, 9f                          ; the folder itself
    add x9, x9, #5
    ldp x29, x30, [sp], #32
; app(w0 length of fn_path, x9 cstr) -> w0 the new length with "/" and that behind it, -1 when it is too long. Leaf
app:
    ADR x10, fn_path
    mov w11, #'/'
    mov w12, #PATH_CAP-1
1:  cmp w0, w12
    b.hs 2f
    strb w11, [x10, w0, uxtw]
    ldrb w11, [x9], #1
    add w0, w0, #1
    cbnz w11, 1b
    strb wzr, [x10, w0, uxtw]
    ret
2:  mov w0, #-1
    ret
9:  ldp x29, x30, [sp], #32
    ret
; linked(w0 length of fn_path) -> w0 1 when a link lies somewhere in that folder: PackDetector takes no such pack
linked:
    ENTER
    mov w19, w0
    mov w22, #0
    ADR x0, fn_path
    bl _opendir
    cbz x0, 9f
    mov x20, x0
1:  mov x0, x20
    bl _readdir
    cbz x0, 8f
    ldrb w9, [x0, #DE_TYPE]
    cmp w9, #DT_LNK
    b.eq 7f
    cmp w9, #DT_DIR
    b.ne 1b
    add x9, x0, #DE_NAME
    bl dots
    b.eq 1b
    mov w0, w19
    bl app
    tbnz w0, #31, 2f
    bl linked
    mov w22, w0
2:  ADR x9, fn_path
    strb wzr, [x9, w19, uxtw]
    cbz w22, 1b
    b 8f
7:  mov w22, #1
8:  mov x0, x20
    bl _closedir
9:  mov w0, w22
    LEAVE
; dots(x9 cstr) -> flags eq for "." and "..". Leaf: w10
dots:
    ldrb w10, [x9]
    cmp w10, #'.'
    b.ne 2f
    ldrb w10, [x9, #1]
    cbz w10, 1f
    cmp w10, #'.'
    b.ne 2f
    ldrb w10, [x9, #2]
1:  cmp w10, #0
2:  ret
; ends(x0 cstr, x1 cstr) -> x0 where the second begins as the end of the first, or 0
ends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    cmp x0, x21
    b.hs 8f
    add x19, x19, x21
    sub x19, x19, x0
    mov x0, x19
    mov x1, x20
    bl _strcmp
    cbnz w0, 8f
    mov x0, x19
    LEAVE
8:  mov x0, #0
    LEAVE
; json(x0 malloc'd bytes, x1 length) -> x0 NT* in the arena of nbtree.s that is in use, or 0. Frees the bytes. SNBT reads what
; JSON can say; its "null" is a string here
json:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #1
    bl _malloc
    mov x21, x0
    mov x1, x19
    mov x2, x20
    bl _memcpy
1:  strb wzr, [x21, x20]
    cbz x20, 2f
    sub x20, x20, #1
    ldrb w9, [x21, x20]
    cmp w9, #' '
    b.ls 1b
2:  mov x0, x21
    bl _nt_snbt
    mov x20, x0
    mov x0, x21
    bl _free
    mov x0, x19
    bl _free
    mov x0, x20
    LEAVE
; field(x0 NT* or 0, x1 cstr) -> x0 NT* of that entry when the first is a compound, or 0
field:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 2f
    b _nt_get
2:  mov x0, #0
1:  ret
; is_pack(x0 id) -> w0 1: no link, a folder or a zip, and its pack.mcmeta describes it (datapack.rs, folder_metadata)
is_pack:
    ENTER 16+144
    mov x19, x0
    mov w22, #0
    bl packpath
    tbnz w0, #31, 9f
    mov w20, w0
    ADR x0, fn_path
    add x1, sp, #16
    bl _lstat
    cbnz w0, 9f
    ldrh w9, [sp, #16+4]                ; st_mode
    and w9, w9, #0xf000
    cmp w9, #0x4000
    b.eq 1f
    cmp w9, #0x8000
    b.ne 9f
    mov x0, x19
    CSTR x1, ".zip"
    bl ends
    cbz x0, 9f
    ADR x0, fn_path
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    CSTR x2, "pack.mcmeta"
    mov x3, sp
    bl _zip_read
    mov x23, x0
    mov x0, x21
    bl _free
    b 2f
1:  mov w0, w20
    bl linked
    cbnz w0, 9f
    mov w0, w20
    CSTR x9, "pack.mcmeta"
    bl app
    tbnz w0, #31, 9f
    ADR x0, fn_path
    mov x1, sp
    bl _rt_read_file
    mov x23, x0
2:  cbz x23, 9f
    ADR x0, fn_scr
    bl _nt_swap
    ADR x0, nofull
    bl _nt_begin
    mov x0, x23
    ldr x1, [sp]
    bl json
    CSTR x1, "pack"
    bl field
    CSTR x1, "description"
    bl field
    cbz x0, 3f
    ldr w9, [x0, #NT_TYPE]              ; a text component is one of these three
    sub w9, w9, #TAG_STRING
    cmp w9, #TAG_COMPOUND-TAG_STRING
    cset w22, ls
3:  ADR x0, fn_scr
    bl _nt_swap
9:  mov w0, w22
    LEAVE
; scan(): pk becomes what lies in the folder now. Those that are on and gone go off. PackRepository.reload
scan:
    ENTER
1:  LDw 9, pk_n
    cbz w9, 2f
    sub w9, w9, #1
    TAKEOUT pk, w9
    b 1b
2:  mov x0, #0
    bl packpath
    tbnz w0, #31, 5f
    ADR x0, fn_path
    bl _opendir
    cbz x0, 5f
    mov x19, x0
3:  mov x0, x19
    bl _readdir
    cbz x0, 4f
    add x9, x0, #DE_NAME
    bl dots
    b.eq 3b
    sub sp, sp, #16
    str x9, [sp]
    ADR x0, fn_name
    mov x1, #PATH_CAP
    CSTR x2, "file/%s"
    bl _snprintf
    add sp, sp, #16
    ADR x0, fn_name
    bl is_pack
    cbz w0, 3b
    mov w20, #0                         ; in the order of the names
31: LDw 9, pk_n
    cmp w20, w9
    b.hs 32f
    ADR x9, pk_id
    ldr x0, [x9, w20, uxtw #3]
    ADR x1, fn_name
    bl _strcmp
    cmp w0, #0
    b.gt 32f
    add w20, w20, #1
    b 31b
32: ADR x9, fn_name
    PUTIN pk, w20, x9
    b 3b
4:  mov x0, x19
    bl _closedir
5:  mov w20, #0
6:  LDw 9, on_n
    cmp w20, w9
    b.hs 9f
    ADR x9, on_id
    ldr x19, [x9, w20, uxtw #3]
    ldr w9, [x19]                       ; "vanilla", and the packs of experiments, which are not in the folder
    MOV32 w10, 0x656c6966               ; "file"
    cmp w9, w10
    b.ne 7f
    HAS pk, x19
    tbz w0, #31, 7f
    TAKEOUT on, w20
    b 6b
7:  add w20, w20, #1
    b 6b
9:  LEAVE
; discover(): scan, and a pack nobody has turned off comes on. ReloadCommand.discoverNewPacks
discover:
    ENTER
    bl scan
    mov w19, #0
1:  LDw 9, pk_n
    cmp w19, w9
    b.hs 9f
    ADR x9, pk_id
    ldr x20, [x9, w19, uxtw #3]
    add w19, w19, #1
    HAS on, x20
    tbz w0, #31, 1b
    HAS off, x20
    tbz w0, #31, 1b
    LDw 21, on_n
    PUTIN on, w21, x20
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- reading the files

.section __DATA,__const
.p2align 3
kinds:                          ; folder below data/<namespace>, ending, what takes a file of it
.macro KIND dir, ext, fn
    .section __TEXT,__cstring,cstring_literals
Lkd\@: .asciz "\dir"
Lke\@: .asciz "\ext"
    .section __DATA,__const
    .quad Lkd\@, Lke\@, \fn
.endm
    KIND "function", ".mcfunction", take_func
    KIND "tags/function", ".json", take_tag
    KIND "predicate", ".json", take_pred
    KIND "trial_spawner", ".json", take_trial
    .quad 0
.text
; legal(x0 text, x1 its end, w2 1 = "/" too) -> w0 1 when an id may have it. Leaf
legal:
    cmp x0, x1
    b.hs 8f
1:  ldrb w9, [x0], #1
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 3f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 3f
    cmp w9, #'_'
    b.eq 3f
    cmp w9, #'-'
    b.eq 3f
    cmp w9, #'.'
    b.eq 3f
    cmp w9, #'/'
    b.ne 8f
    cbz w2, 8f
3:  cmp x0, x1
    b.lo 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret
; give(w20 kind, x0 malloc'd bytes, x1 length): the file with the id in fn_id
give:
    ENTER
    mov x19, x0
    mov x21, x1
    ldp x9, x10, [x27, #FS_AT]          ; room for it several times over
    sub x10, x10, x9
    lsr x10, x10, #4
    cmp x21, x10
    b.hs 8f
    ADR x0, fn_id
    bl _strlen
    mov x1, x0
    ADR x0, fn_id
    bl dup
    mov x22, x0
    ADR x9, kinds+16
    mov w10, #24
    umull x10, w20, w10
    ldr x9, [x9, x10]
    mov x0, x22
    mov x1, x19
    mov x2, x21
    blr x9
    LEAVE
8:  mov x0, x19
    bl _free
    LEAVE
; walk(w0 length of fn_path, w1 length of fn_id, w20 kind, x26 its ending): the files in that folder and below
walk:
    ENTER 16
    mov w19, w0
    mov w21, w1
    ADR x0, fn_path
    bl _opendir
    cbz x0, 9f
    mov x22, x0
1:  ADR x9, fn_path
    strb wzr, [x9, w19, uxtw]
    ADR x9, fn_id
    strb wzr, [x9, w21, uxtw]
    mov x0, x22
    bl _readdir
    cbz x0, 8f
    mov x23, x0
    add x9, x0, #DE_NAME
    bl dots
    b.eq 1b
    ldrh w24, [x23, #DE_NAMLEN]
    add w9, w24, w21
    cmp w9, #PATH_CAP-2
    b.hs 1b
    mov w0, w19
    add x9, x23, #DE_NAME
    bl app
    tbnz w0, #31, 1b
    mov w25, w0
    ADR x0, fn_id
    add x0, x0, w21, uxtw
    add x1, x23, #DE_NAME
    add w2, w24, #1
    bl _memcpy
    ldrb w9, [x23, #DE_TYPE]
    cmp w9, #DT_REG
    b.eq 2f
    cmp w9, #DT_DIR
    b.ne 1b
    ADR x9, fn_id
    add w1, w21, w24
    mov w10, #'/'
    strb w10, [x9, w1, uxtw]
    add w1, w1, #1
    strb wzr, [x9, w1, uxtw]
    mov w0, w25
    bl walk
    b 1b
2:  bl strip
    cbz w0, 1b
    ADR x0, fn_path
    mov x1, sp
    bl _rt_read_file
    cbz x0, 1b
    ldr x1, [sp]
    bl give
    b 1b
8:  mov x0, x22
    bl _closedir
9:  LEAVE
; strip(x26 ending): takes it off fn_id -> w0 1 when it had it and the rest is legal
strip:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x0, fn_id
    mov x1, x26
    bl ends
    cbz x0, 9f
    strb wzr, [x0]
    str x0, [sp, #16]
    ADR x0, fn_id
    mov w1, #':'
    bl _strchr
    add x0, x0, #1
    ldr x1, [sp, #16]
    mov w2, #1
    bl legal
9:  ldp x29, x30, [sp], #32
    ret
; readdir_pack(w0 length of fn_path: the pack's folder): all its files
readdir_pack:
    ENTER
    CSTR x9, "data"
    bl app
    tbnz w0, #31, 9f
    mov w19, w0
    ADR x0, fn_path
    bl _opendir
    cbz x0, 9f
    mov x22, x0
1:  ADR x9, fn_path
    strb wzr, [x9, w19, uxtw]
    mov x0, x22
    bl _readdir
    cbz x0, 8f
    ldrb w9, [x0, #DE_TYPE]
    cmp w9, #DT_DIR
    b.ne 1b
    add x23, x0, #DE_NAME               ; a namespace
    mov x9, x23
    bl dots
    b.eq 1b
    ldrh w24, [x23, #DE_NAMLEN-DE_NAME]
    mov x0, x23
    add x1, x23, x24
    mov w2, #0
    bl legal
    cbz w0, 1b
    mov w0, w19
    mov x9, x23
    bl app
    tbnz w0, #31, 1b
    mov w21, w0
    ADR x0, fn_id
    mov x1, x23
    mov x2, x24
    bl _memcpy
    ADR x9, fn_id
    mov w10, #':'
    strb w10, [x9, x24]
    mov w20, #0
2:  ADR x9, kinds
    mov w10, #24
    umaddl x9, w20, w10, x9
    ldp x9, x26, [x9]
    cbz x9, 1b
    mov w0, w21
    bl app
    tbnz w0, #31, 3f
    add w1, w24, #1
    bl walk
3:  ADR x9, fn_path
    strb wzr, [x9, w21, uxtw]
    add w20, w20, #1
    b 2b
8:  mov x0, x22
    bl _closedir
9:  LEAVE
; readzip(): the pack fn_path is a zip. Its directory names the files, _zip_read of assets.s reads them
readzip:
    ENTER 16+PATH_CAP
    ADR x0, fn_path
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x19, x0
    ldr x21, [sp]
    cmp x21, #22
    b.lo 8f
    sub x9, x21, #22                    ; the end record, behind it a remark of at most 65535 bytes
    MOV32 w10, 0x06054b50
1:  ldr w11, [x19, x9]
    cmp w11, w10
    b.eq 2f
    cbz x9, 8f
    sub x9, x9, #1
    b 1b
2:  add x9, x19, x9
    ldrh w22, [x9, #10]
    ldr w23, [x9, #16]
    add x24, x19, x21
    add x23, x19, x23
3:  cbz w22, 8f
    sub w22, w22, #1
    add x9, x23, #46
    cmp x9, x24
    b.hi 8f
    ldr w10, [x23]
    MOV32 w11, 0x02014b50
    cmp w10, w11
    b.ne 8f
    ldrh w10, [x23, #28]
    ldrh w11, [x23, #30]
    ldrh w12, [x23, #32]
    add x25, x9, x10
    cmp x25, x24
    b.hi 8f
    add x13, x25, x11
    add x23, x13, x12
    cmp w10, #PATH_CAP
    b.hs 3b
    mov x2, x10
    mov x1, x9
    add x0, sp, #16
    strb wzr, [x0, x10]
    bl _memcpy
    add x0, sp, #16
    CSTR x1, "data/"
    mov x2, #5
    bl _strncmp
    cbnz w0, 3b
    add x25, sp, #16+5
    mov x0, x25
    mov w1, #'/'
    bl _strchr
    cbz x0, 3b
    mov x28, x0
    mov x1, x0
    mov x0, x25
    mov w2, #0
    bl legal
    cbz w0, 3b
    mov w20, #0
4:  ADR x9, kinds
    mov w10, #24
    umaddl x9, w20, w10, x9
    ldp x0, x26, [x9]
    cbz x0, 3b
    mov x9, x0
    add x10, x28, #1
5:  ldrb w11, [x9], #1                  ; its folder and a "/"
    cbz w11, 6f
    ldrb w12, [x10], #1
    cmp w11, w12
    b.eq 5b
51: add w20, w20, #1
    b 4b
6:  ldrb w12, [x10], #1
    cmp w12, #'/'
    b.ne 51b
    str x10, [sp, #8]
    ADR x0, fn_id                       ; namespace:rest
    mov x1, x25
    sub x2, x28, x25
    bl _memcpy
    sub x9, x28, x25
    ADR x0, fn_id
    add x0, x0, x9
    mov w9, #':'
    strb w9, [x0], #1
    ldr x1, [sp, #8]
    bl _strcpy
    bl strip
    cbz w0, 3b
    mov x0, x19
    mov x1, x21
    add x2, sp, #16
    mov x3, sp
    bl _zip_read
    cbz x0, 3b
    ldr x1, [sp]
    bl give
    b 3b
8:  mov x0, x19
    bl _free
9:  LEAVE

; take_*(x0 id, x1 malloc'd bytes, x2 length, x27 FS*): one file. They free the bytes
take_pred:
    ENTER
    mov x19, x0
    mov x0, x1
    mov x1, x2
    bl json
    cbz x0, 9f
    mov x20, x0
    add x0, x27, #FS_PR
    mov w1, #PR_SIZE
    bl more
    stp x19, x20, [x0]
9:  LEAVE
; the configuration of a trial spawner, kept as NBT: trial.s reads it like the ones that are saved with a block
take_trial:
    ENTER
    mov x19, x0
    LDw 9, tr_on
    cbnz w9, 1f
    mov x0, x1
    bl _free
    LEAVE
1:  mov x0, x1
    mov x1, x2
    bl json
    cbz x0, 8f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    bl _nt_bytes
    mov x20, x0
    mov x21, x1
    mov x0, x19
    bl _strlen
    add x22, x0, #1
    add x0, x21, x22
    add x0, x0, #TR_BYTES
    bl _malloc
    mov x23, x0
    add x9, x0, #TR_BYTES
    add x9, x9, x21
    stp x21, x9, [x0, #TR_LEN]
    add x0, x0, #TR_BYTES
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr x0, [x23, #TR_ID]
    mov x1, x19
    mov x2, x22
    bl _memcpy
    ADR x0, tr_v
    mov x1, x23
    bl push
    LEAVE
8:  sub sp, sp, #16
    str x19, [sp]
    ADR x0, fn_name
    mov x1, #PATH_CAP
    CSTR x2, "Failed to load trial spawner %s\n"
    bl _snprintf
    add sp, sp, #16
    ADR x0, fn_name
    bl _rt_log
    LEAVE
; a tag's file adds to what the packs below gave, unless it says "replace" (merge_tag)
take_tag:
    ENTER
    mov x19, x0
    mov x0, x1
    mov x1, x2
    bl json
    cbz x0, 9f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov x20, x0
    ldr x21, [x27, #FS_TG]
    ldr w22, [x27, #FS_TG+8]
1:  cbz w22, 2f                         ; not sorted yet
    ldr x0, [x21]
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add x21, x21, #TG_SIZE_
    sub w22, w22, #1
    b 1b
2:  add x0, x27, #FS_TG
    mov w1, #TG_SIZE_
    bl more
    mov x21, x0
    str x19, [x21, #TG_ID]
3:  mov x0, x20
    CSTR x1, "replace"
    bl _nt_get
    bl truth
    cmp w0, #1
    b.ne 4f
    str wzr, [x21, #TG_ENT+8]
4:  mov w22, #0                         ; "values", then "remove"
5:  CSTR x1, "values"
    CSTR x9, "remove"
    cmp w22, #0
    csel x1, x1, x9, eq
    mov x0, x20
    bl _nt_get
    cbz x0, 8f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_LIST
    b.ne 8f
    ldr x23, [x0, #NT_V]
    ldr w24, [x0, #NT_N]
6:  cbz w24, 8f
    sub w24, w24, #1
    ldr x25, [x23], #8
    mov w26, #1                         ; required
    mov w28, w22                        ; takes away
    mov x0, x25
    ldr w9, [x25, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.eq 7f
    cmp w9, #TAG_COMPOUND
    b.ne 6b
    CSTR x1, "required"
    bl _nt_get
    bl truth
    cmp w0, #0
    csel w26, wzr, w26, eq
    mov x0, x25
    CSTR x1, "remove"
    bl _nt_get
    bl truth
    cmp w0, #1
    csinc w28, w28, wzr, ne
    mov x0, x25
    CSTR x1, "id"
    bl _nt_get
    cbz x0, 6b
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 6b
7:  bl idof
    mov x25, x0
    add x0, x21, #TG_ENT
    mov w1, #TE_SIZE
    bl more
    str x25, [x0, #TE_NAME]
    stp w26, w28, [x0, #TE_REQ]
    b 6b
8:  add w22, w22, #1
    cmp w22, #2
    b.lo 5b
9:  LEAVE
; truth(x0 NT* or 0) -> w0 0 or 1 for a JSON false or true, -1 for anything else. Leaf
truth:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_BYTE
    b.ne 1f
    ldr x9, [x0, #NT_V]
    cmp x9, #0
    cset w0, ne
    ret
1:  mov w0, #-1
    ret
; idof(x0 NT* string, x27 FS*) -> x0 cstr of its own, with its namespace and the # it may have
idof:
    ENTER
    ldr x19, [x0, #NT_V]
    ldr w20, [x0, #NT_N]
    add w0, w20, #12
    bl al
    mov x21, x0
    mov x22, x0
    cbz w20, 1f
    ldrb w9, [x19]
    cmp w9, #'#'
    b.ne 1f
    strb w9, [x22], #1
    add x19, x19, #1
    sub w20, w20, #1
1:  mov w10, #0
2:  cmp w10, w20
    b.hs 3f
    ldrb w9, [x19, w10, uxtw]
    add w10, w10, #1
    cmp w9, #':'
    b.ne 2b
    cmp w10, #1                         ; ":x" has the namespace of the game too
    b.ne 4f
    add x19, x19, #1
    sub w20, w20, #1
3:  mov x0, x22
    CSTR x1, "minecraft:"
    bl _stpcpy
    mov x22, x0
4:  mov x0, x22
    mov x1, x19
    uxtw x2, w20
    bl _memcpy
    mov x0, x21
    LEAVE

; take_func: CommandFunction.fromLines. Every line is trimmed, one that ends with a backslash goes on with the next, blank
; ones and those with # are left out. A line with / in front or a $ line without a variable refuses the file
.set FT_LINES, 0                ; {FL[], n, room}
.set FT_PARAMS, 16
take_func:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, x20
    mov x1, x21
    bl dup
    mov x22, x0                         ; where the next line begins
    add x23, x0, x21                    ; the end
    mov x0, x20
    bl _free
1:  cmp x22, x23
    b.hs 8f
    bl rawline                          ; x24 to x25
2:  cmp x25, x24
    b.ls 1b
    ldurb w9, [x25, #-1]
    cmp w9, #'\\'
    b.ne 3f
    sub x25, x25, #1
    cmp x22, x23                        ; goes on at the end of the file
    b.hs 9f
    mov x26, x24
    mov x28, x25
    bl rawline
    sub x2, x25, x24                    ; behind it; there is room, both were in the file
    mov x0, x28
    mov x1, x24
    mov x24, x26
    add x25, x28, x2
    bl _memmove
    cmp x25, x24
    b.ls 1b
    ldurb w9, [x25, #-1]
    cmp w9, #'\\'
    b.eq 2b
3:  strb wzr, [x25]
    sub x9, x25, x24
    MOV32 w10, MAX_LINE
    cmp x9, x10
    b.ls 4f
    mov x9, x24                         ; UTF-16 units: a byte that begins a character, and one more for four bytes
    mov x11, #0
31: ldrb w12, [x9], #1
    cbz w12, 32f
    and w13, w12, #0xc0
    cmp w13, #0x80
    cinc x11, x11, ne
    cmp w12, #0xf0
    cinc x11, x11, hs
    b 31b
32: cmp x11, x10
    b.hi 9f
4:  ldrb w9, [x24]
    cmp w9, #'#'
    b.eq 1b
    cmp w9, #'/'
    b.eq 9f
    mov w26, #0
    cmp w9, #'$'
    b.ne 5f
    add x24, x24, #1
    mov w26, #1
    mov x0, x24
    add x1, sp, #FT_PARAMS
    bl params
    cbz w0, 9f
5:  mov x0, sp
    mov w1, #FL_SIZE
    bl more
    str x24, [x0, #FL_TEXT]
    str w26, [x0, #FL_MACRO]
    b 1b
8:  add x0, x27, #FS_FU
    mov w1, #FU_SIZE
    bl more
    str x19, [x0, #FU_ID]
    ldr x9, [sp, #FT_LINES]
    ldr x10, [sp, #FT_PARAMS]
    stp x9, x10, [x0, #FU_LINES]
    ldr w9, [sp, #FT_LINES+8]
    ldr w10, [sp, #FT_PARAMS+8]
    stp w9, w10, [x0, #FU_N]
    LEAVE
9:  add x0, x27, #FS_FU                 ; it takes the place of one in a pack below all the same, and then goes
    mov w1, #FU_SIZE
    bl more
    str x19, [x0, #FU_ID]
    mov w9, #-1
    str w9, [x0, #FU_N]
    LEAVE
; rawline(x22 at, x23 end) -> x24, x25 the line there without space around it, x22 behind it. Leaf: x9-x11
rawline:
    mov x24, x22
1:  cmp x22, x23
    b.hs 2f
    ldrb w9, [x22], #1
    cmp w9, #'\n'
    b.ne 1b
    sub x25, x22, #1
    b 3f
2:  mov x25, x23
3:  cmp x24, x25
    b.hs 9f
    ldrb w9, [x24]
    cmp w9, #' '
    b.hi 4f
    add x24, x24, #1
    b 3b
4:  ldurb w9, [x25, #-1]
    cmp w9, #' '
    b.hi 9f
    sub x25, x25, #1
    b 4b
9:  ret
; params(x0 cstr, x1 {cstr[], n, room}): adds the names in $(...) that are new -> w0 1, 0 when one is wrong or there is none
params:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w23, #0
1:  mov x0, x19
    CSTR x1, "$("
    bl _strstr
    cbz x0, 9f
    add x21, x0, #2
    mov x22, x21
2:  ldrb w9, [x22]
    cmp w9, #')'
    b.eq 3f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    b.lo 21f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 21f
    cmp w9, #'_'
    b.ne 8f
21: add x22, x22, #1
    b 2b
3:  cmp x22, x21
    b.eq 8f
    mov w23, #1
    add x19, x22, #1
    mov x0, x21
    sub x1, x22, x21
    bl dup
    mov x21, x0
    ldr x24, [x20]
    ldr w25, [x20, #8]
4:  cbz w25, 5f
    ldr x0, [x24], #8
    mov x1, x21
    bl _strcmp
    cbz w0, 1b
    sub w25, w25, #1
    b 4b
5:  mov x0, x20
    mov w1, #8
    bl more
    str x21, [x0]
    b 1b
8:  mov w23, #0
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- loading

; byid: two that begin with their id
byid:
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp
; order(x0 {array, n}, w1 bytes of one): sorted by id; of equal ones the last stays, that of the highest pack
order:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x0, [x19]
    ldr w1, [x19, #8]
    cmp w1, #2
    b.lo 9f
    uxtw x2, w20
    ADR x3, byid
    bl _mergesort
    ldr x21, [x19]                      ; from
    mov x22, x21                        ; to
    ldr w23, [x19, #8]
    mov w24, #0
1:  cbz w23, 8f
    sub w23, w23, #1
    cbz w23, 2f
    ldr x0, [x21]
    add x1, x21, w20, uxtw
    ldr x1, [x1]
    bl _strcmp
    cbz w0, 3f
2:  mov x0, x22
    mov x1, x21
    uxtw x2, w20
    bl _memmove
    add x22, x22, w20, uxtw
    add w24, w24, #1
3:  add x21, x21, w20, uxtw
    b 1b
8:  str w24, [x19, #8]
9:  LEAVE
; load(): the functions, tags and predicates of the packs that are on, in place of those there were
load:
    ENTER
    LDw 9, fn_depth
    cbnz w9, 1f
    bl bury
1:  mov x0, #0
    mov x1, #STORE
    mov w2, #3                          ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                     ; MAP_ANON | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 9f
    mov x27, x0
    add x9, x0, #FS_SIZE
    mov x10, #STORE
    add x10, x0, x10
    stp x9, x10, [x0, #FS_AT]
    add x0, x27, #FS_NT
    bl _nt_swap
    ADR x0, nofull
    bl _nt_begin
    mov w19, #0
2:  LDw 9, on_n
    cmp w19, w9
    b.hs 4f
    ADR x9, on_id
    ldr x20, [x9, w19, uxtw #3]
    add w19, w19, #1
    ldrb w9, [x20]
    cmp w9, #'f'
    b.ne 2b
    mov x0, x20
    bl packpath
    tbnz w0, #31, 2b
    mov w21, w0
    ADR x0, fn_path
    bl _opendir
    cbz x0, 3f
    bl _closedir
    mov w0, w21
    bl readdir_pack
    b 2b
3:  bl readzip
    b 2b
4:  add x0, x27, #FS_NT
    bl _nt_swap
    add x0, x27, #FS_FU
    mov w1, #FU_SIZE
    bl order
    add x0, x27, #FS_TG
    mov w1, #TG_SIZE_
    bl order
    add x0, x27, #FS_PR
    mov w1, #PR_SIZE
    bl order
    LD 9, fn_fs                         ; from here on they are the ones: a line may name a predicate
    ST 27, fn_fs
    cbz x9, 5f
    LD 10, fn_dead
    str x10, [x9, #FS_NEXT]
    ST 9, fn_dead
5:  bl check
    bl judge
9:  LEAVE
; check(x27 FS*): a function with a line that is no command goes. Lines with variables are looked at when it runs
check:
    ENTER
    ldr x19, [x27, #FS_FU]
    ldr w20, [x27, #FS_FU+8]
    cbz w20, 9f
    bl _cmd_new
    mov x28, x0
    bl _gc_kc
    mov x1, x0
    mov x0, x28
    bl _cmd_root
    mov x21, x19                        ; where the next good one goes
    mov w22, #0
1:  cbz w20, 8f
    ldr w23, [x19, #FU_N]
    tbnz w23, #31, 5f
    ldr x24, [x19, #FU_LINES]
2:  cbz w23, 4f
    sub w23, w23, #1
    ldr x1, [x24, #FL_TEXT]
    ldr w9, [x24, #FL_MACRO]
    add x24, x24, #FL_SIZE
    cbnz w9, 2b
    mov x0, x28
    mov w2, #LEVEL
    bl _cmd_parse
    cbnz w0, 2b
    b 5f
4:  mov x0, x21
    mov x1, x19
    mov x2, #FU_SIZE
    bl _memmove
    add x21, x21, #FU_SIZE
    add w22, w22, #1
    b 6f
5:  ldr x9, [x19, #FU_ID]
    sub sp, sp, #16
    str x9, [sp]
    ADR x0, fn_name
    mov x1, #PATH_CAP
    CSTR x2, "Failed to load function %s\n"
    bl _snprintf
    add sp, sp, #16
    ADR x0, fn_name
    bl _rt_log
6:  add x19, x19, #FU_SIZE
    sub w20, w20, #1
    b 1b
8:  str w22, [x27, #FS_FU+8]
    mov x0, x28
    bl _cmd_free
9:  LEAVE
; judge(x27 FS*): a tag is invalid when something it requires is missing or invalid (invalid_function_tags)
judge:
    ENTER
1:  ldr x19, [x27, #FS_TG]
    ldr w20, [x27, #FS_TG+8]
    mov w21, #0                         ; one has become invalid: once more
2:  cbz w20, 8f
    ldr w9, [x19, #TG_BAD]
    cbnz w9, 6f
    ldr x22, [x19, #TG_ENT]
    ldr w23, [x19, #TG_ENT+8]
3:  cbz w23, 6f
    sub w23, w23, #1
    ldr x24, [x22, #TE_NAME]
    ldp w9, w10, [x22, #TE_REQ]
    add x22, x22, #TE_SIZE
    cbz w9, 3b
    cbnz w10, 3b
    ldrb w9, [x24]
    cmp w9, #'#'
    b.eq 4f
    mov x0, x24
    bl func
    cbnz x0, 3b
    b 5f
4:  add x0, x24, #1
    bl tag
    cbz x0, 5f
    ldr w9, [x0, #TG_BAD]
    cbz w9, 3b
5:  mov w9, #1
    str w9, [x19, #TG_BAD]
    mov w21, #1
6:  add x19, x19, #TG_SIZE_
    sub w20, w20, #1
    b 2b
8:  cbnz w21, 1b
    LEAVE

FN _fn_load
    ENTER
    bl _fn_clear
    mov w9, #1
    STw 9, fn_open
    STw 9, fn_first
    bl saved_packs
    CSTR x20, "vanilla"
    HAS on, x20
    tbz w0, #31, 1f
    PUTIN on, #0, x20
1:  bl discover
    ADR x9, _save_packs_fn
    ADR x10, write_packs
    str x10, [x9]
    mov w9, #1
    STw 9, tr_on
    bl load
    STw zr, tr_on
    bl tq_load
    LEAVE
FN _fn_clear
    ENTER
    ADR x9, _save_packs_fn
    str xzr, [x9]
    STw zr, fn_open
    STw zr, fn_first
    ADR x19, tr_v
6:  ldr w9, [x19, #V_N]
    cbz w9, 7f
    sub w9, w9, #1
    str w9, [x19, #V_N]
    ldr x10, [x19]
    ldr x0, [x10, w9, uxtw #3]
    bl _free
    b 6b
7:
.irp l, pk, on, off
1:  LDw 9, \l\()_n
    cbz w9, 2f
    sub w9, w9, #1
    TAKEOUT \l, w9
    b 1b
2:
.endr
    bl bury
    LD 0, fn_fs
    ST zr, fn_fs
    bl fs_free
    mov w9, #0
3:  ADR x19, tq
    ldr w9, [x19, #8]
    cbz w9, 4f
    mov w0, #0
    bl tq_drop
    b 3b
4:  STw zr, tq_dirty
    LEAVE
; saved_packs(): what level.dat's DataPacks says: Enabled in its order, Disabled (data_pack_config in Horizon's save.rs). A new world
; has only "vanilla" on, and the packs of experiments off
.set SV_P, 0
.set SV_L, NV_SIZE
.set SV_E, NV_SIZE*2
.set SV_I, NV_SIZE*3
saved_packs:
    ENTER SV_I + NI_SIZE
    add x0, sp, #SV_P
    CSTR x1, "DataPacks"
    bl _save_level_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
.irp l, on, off
    add x0, sp, #SV_L
    add x1, sp, #SV_P
    .ifc \l, on
    CSTR x2, "Enabled"
    .else
    CSTR x2, "Disabled"
    .endif
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 2f
    add x0, sp, #SV_I
    add x1, sp, #SV_L
    bl _nbtr_iter
1:  add x0, sp, #SV_I
    add x1, sp, #SV_E
    bl _nbtr_next
    cbz w0, 2f
    cmp w0, #TAG_STRING
    b.ne 1b
    add x0, sp, #SV_E
    ADR x1, fn_name
    mov x2, #PATH_CAP
    bl _nbtr_str
    tbnz x0, #63, 1b
    ADR x19, fn_name
    HAS \l, x19
    tbz w0, #31, 1b
    LDw 20, \l\()_n
    PUTIN \l, w20, x19
    b 1b
2:
.endr
    LEAVE
5:
.irp k, minecart_improvements, redstone_experiments, trade_rebalance
    CSTR x19, "\k"
    LDw 20, off_n
    PUTIN off, w20, x19
.endr
    LEAVE
; write_packs(x0 NW*), _save_packs_fn: the same in the level.dat that is being written
write_packs:
    ENTER
    mov x19, x0
    CSTR x1, "DataPacks"
    bl _nbtw_begin
.irp l, on, off
    mov x0, x19
    .ifc \l, on
    CSTR x1, "Enabled"
    .else
    CSTR x1, "Disabled"
    .endif
    mov w2, #TAG_STRING
    LDw 3, \l\()_n
    bl _nbtw_list
    mov w20, #0
1:  LDw 9, \l\()_n
    cmp w20, w9
    b.hs 2f
    ADR x9, \l\()_id
    ldr x2, [x9, w20, uxtw #3]
    mov x0, x19
    mov x1, #0
    bl _nbtw_string
    add w20, w20, #1
    b 1b
2:
.endr
    mov x0, x19
    bl _nbtw_end
    LEAVE

; ---------------------------------------------------------------- what is scheduled (functions.rs, TimerQueue)

; tq_drop(w0 index): that one goes
tq_drop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x9, tq
    ldr x10, [x9]
    ldr w11, [x9, #8]
    sub w11, w11, #1
    str w11, [x9, #8]
    add x0, x10, w0, uxtw #4
    ldr x19, [x0, #TQ_ID]
    add x1, x0, #TQ_SIZE
    add x2, x10, w11, uxtw #4
    sub x2, x2, x0
    bl _memmove
    mov x0, x19
    bl _free
    mov w9, #1
    STw 9, tq_dirty
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; tq_add(x0 id with # for a tag, x1 time): behind those of the same time. The same id at the same time counts once
tq_add:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, tq
    ldr w22, [x21, #8]                  ; the place
    ldr x23, [x21]
    ldr w24, [x21, #8]
1:  cbz w24, 3f
    sub w24, w24, #1
    add x25, x23, w24, uxtw #4
    ldr x9, [x25, #TQ_TIME]
    cmp x9, x20
    csel w22, w24, w22, gt
    b.lt 3f
    b.ne 1b
    ldr x0, [x25, #TQ_ID]
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    LEAVE
3:  ldp w9, w10, [x21, #8]
    cmp w9, w10
    b.lo 4f
    lsl w10, w10, #1
    add w10, w10, #16
    str w10, [x21, #12]
    mov x0, x23
    uxtw x1, w10
    lsl x1, x1, #4
    bl _realloc
    str x0, [x21]
4:  ldr x23, [x21]
    ldr w9, [x21, #8]
    add w10, w9, #1
    str w10, [x21, #8]
    add x1, x23, w22, uxtw #4
    add x0, x1, #TQ_SIZE
    sub w9, w9, w22
    ubfiz x2, x9, #4, #32
    bl _memmove
    mov x0, x19
    bl _strdup
    add x9, x23, w22, uxtw #4
    stp x20, x0, [x9]
    mov w9, #1
    STw 9, tq_dirty
    LEAVE
; tq_remove(x0 id) -> w0 how many
tq_remove:
    ENTER
    mov x19, x0
    mov w20, #0
    mov w21, #0
1:  ADR x9, tq
    ldr w10, [x9, #8]
    cmp w20, w10
    b.hs 9f
    ldr x9, [x9]
    add x9, x9, w20, uxtw #4
    ldr x0, [x9, #TQ_ID]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add w20, w20, #1
    b 1b
2:  mov w0, w20
    bl tq_drop
    add w21, w21, #1
    b 1b
9:  mov w0, w21
    LEAVE
; tq_path(x0 out) -> x0 its length or -1: data/minecraft/scheduled_events.dat
tq_path:
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "data/minecraft/scheduled_events.dat"
    b _save_path
.set TL_NV, PATH_CAP
.set TL_KV, TL_NV+NV_SIZE
.set TL_V, TL_KV+NV_SIZE
.set TL_NI, TL_V+NV_SIZE
.set TL_N, TL_NI+NI_SIZE
.set TL_ID, TL_N+16
.set TL_SIZE, TL_ID+768
tq_load:
    ENTER TL_SIZE
    mov x0, sp
    bl tq_path
    tbnz x0, #63, 9f
    mov x0, sp
    add x1, sp, #TL_N
    bl _rt_read_file
    cbz x0, 9f
    mov x19, x0
    ldr x1, [sp, #TL_N]
    add x2, sp, #TL_N
    mov x3, #FILE_MAX
    bl _nbt_inflate
    mov x20, x0
    mov x0, x19
    bl _free
    cbz x20, 9f
    add x21, sp, #TL_NV
    mov x0, x21
    mov x1, x20
    ldr x2, [sp, #TL_N]
    bl _nbtr_root
    cbz w0, 8f
.irp k, "data", "events"
    mov x0, x21
    mov x1, x21
    CSTR x2, "\k"
    bl _nbtr_get
    cbz w0, 8f
.endr
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #TL_NI
    mov x1, x21
    bl _nbtr_iter
1:  add x0, sp, #TL_NI
    add x1, sp, #TL_KV
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #TL_V
    add x1, sp, #TL_KV
    CSTR x2, "trigger_time"
    bl _nbtr_get
    cmp w0, #TAG_LONG
    b.ne 1b
    add x0, sp, #TL_V
    bl _nbtr_int
    mov x22, x0
    add x0, sp, #TL_V
    add x1, sp, #TL_KV
    CSTR x2, "callback"
    bl _nbtr_get
    cbz w0, 1b
    add x0, sp, #TL_V
    add x1, sp, #TL_KV
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 1b
    add x0, sp, #TL_V
    add x1, sp, #TL_ID
    mov x2, #768
    bl _nbtr_str
    add x0, sp, #TL_ID
    mov x1, x22
    bl tq_add
    b 1b
8:  mov x0, x20
    bl _free
9:  STw zr, tq_dirty
    LEAVE
FN _fn_save
    ENTER PATH_CAP+NW_SIZE+16
    mov w0, #0
    LDw 9, tq_dirty
    cbz w9, 9f
    add x19, sp, #PATH_CAP
    mov x0, x19
    bl _nbtw_init
.irp k, "", "data"
    mov x0, x19
    CSTR x1, "\k"
    bl _nbtw_begin
.endr
    ADR x9, tq
    ldr x20, [x9]
    ldr w21, [x9, #8]
    mov x0, x19
    CSTR x1, "events"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
1:  cbz w21, 2f
    sub w21, w21, #1
    ldp x22, x23, [x20], #TQ_SIZE
    mov x0, x19
    CSTR x1, "trigger_time"
    mov x2, x22
    bl _nbtw_long
    mov x0, x19
    CSTR x1, "id"
    mov x2, x23
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "callback"
    bl _nbtw_begin
    ldrb w9, [x23]
    cmp w9, #'#'
    cinc x23, x23, eq
    CSTR x2, "minecraft:function"
    CSTR x10, "minecraft:function_tag"
    csel x2, x10, x2, eq
    mov x0, x19
    CSTR x1, "type"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "id"
    mov x2, x23
    bl _nbtw_string
.rept 2
    mov x0, x19
    bl _nbtw_end
.endr
    b 1b
2:  mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "DataVersion"
    mov x2, #DATA_VERSION
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    ldp x0, x1, [x19, #NW_BUF]
    add x2, sp, #PATH_CAP+NW_SIZE
    mov w3, #1                          ; gzip
    mov x4, #0
    bl _nbt_deflate
    mov x20, x0
    mov x0, x19
    bl _nbtw_free
    mov w0, #-1
    cbz x20, 9f
    mov x0, sp
    bl tq_path
    mov w21, #-1
    tbnz x0, #63, 3f
    mov x0, sp                          ; its folder may not be there yet
    mov w1, #'/'
    bl _strrchr
    mov x22, x0
    strb wzr, [x22]
    mov x0, sp
    bl _rt_mkdirs
    mov w9, #'/'
    strb w9, [x22]
    mov x0, sp
    mov x1, x20
    ldr x2, [sp, #PATH_CAP+NW_SIZE]
    bl _rt_write_file
    mov w21, w0
    cbnz w0, 3f
    STw zr, tq_dirty
3:  mov x0, x20
    bl _free
    mov w0, w21
9:  LEAVE

; ---------------------------------------------------------------- running

; decimal(d0) -> x0 cstr in the command's memory: at most 15 digits behind the point and no zeros at the end (datapack.rs)
decimal:
    ENTER
    fcmp d0, d0
    b.vs 8f
    fmov d8, d0
    mov x0, #384
    bl _cx_al
    mov x19, x0
    fmov d0, d8
    mov w1, #15
    bl _num_fixed
    add x9, x19, x0
    strb wzr, [x9]
1:  ldurb w10, [x9, #-1]
    cmp w10, #'0'
    b.ne 2f
    sub x9, x9, #1
    strb wzr, [x9]
    b 1b
2:  cmp w10, #'.'
    b.ne 3f
    sub x9, x9, #1
    strb wzr, [x9]
3:  ldrb w10, [x19]                     ; "-0" is 0
    cmp w10, #'-'
    b.ne 4f
    ldrb w10, [x19, #1]
    ldrb w11, [x19, #2]
    cmp w10, #'0'
    ccmp w11, #0, #0, eq
    cinc x19, x19, eq
4:  mov x0, x19
    LEAVE
8:  CSTR x0, "NaN"
    LEAVE
; words(x0 NT*) -> x0 cstr in the command's memory: what a macro puts in for it. MacroFunction.stringify
words:
    ENTER 32
    mov x19, x0
    ldr w9, [x0, #NT_TYPE]
    ldr x20, [x0, #NT_V]
    ldr w21, [x0, #NT_N]
    cmp w9, #TAG_FLOAT
    b.eq 1f
    cmp w9, #TAG_DOUBLE
    b.eq 2f
    b.lo 3f
    cmp w9, #TAG_STRING
    b.eq 4f
    mov w1, #0
    mov x2, #1<<24
    bl _nt_text
    mov x20, x0
    mov x21, x1
    b 4f
1:  fmov s0, w20
    fcvt d0, s0
    bl decimal
    LEAVE
2:  fmov d0, x20
    bl decimal
    LEAVE
3:  mov x0, #32
    bl _cx_al
    mov x19, x0
    sub sp, sp, #16
    str x20, [sp]
    mov x1, #32
    CSTR x2, "%lld"
    bl _snprintf
    mov x0, x19
    LEAVE
4:  add w0, w21, #1
    bl _cx_al
    mov x1, x20
    uxtw x2, w21
    bl _memcpy                          ; the memory of a command is zeroed
    LEAVE
; whole(x0 FU*, x1 NBT bytes or 0, x2 length) -> x0 FL[] with the variables filled in, or 0 with the message why not begun
whole:
    ENTER
    mov x19, x0
    cbnz x1, 1f
    M "commands.function.error.missing_arguments"
    mov x20, x0
    ldr x1, [x19, #FU_ID]
    bl _cx_arg_s
    b 9f
1:  mov x20, x1
    mov x21, x2
    ADR x0, full
    bl _nt_begin
    mov x0, x20
    mov x1, x21
    bl _nt_parse
    mov x20, x0
    ldr w22, [x19, #FU_NP]
    lsl w0, w22, #3
    bl _cx_al
    mov x23, x0                         ; cstr[] of their values
    mov w21, #0
2:  cmp w21, w22
    b.hs 3f
    ldr x9, [x19, #FU_PARAMS]
    ldr x24, [x9, w21, uxtw #3]
    mov x0, x20
    mov x1, x24
    bl field
    cbz x0, 8f
    bl words
    str x0, [x23, w21, uxtw #3]
    add w21, w21, #1
    b 2b
3:  ldr w20, [x19, #FU_N]
    lsl w0, w20, #4
    bl _cx_al
    mov x24, x0
    mov w21, #0
4:  cmp w21, w20
    b.hs 7f
    ldr x9, [x19, #FU_LINES]
    add x9, x9, w21, uxtw #4
    ldr x0, [x9, #FL_TEXT]
    ldr w10, [x9, #FL_MACRO]
    add x25, x24, w21, uxtw #4
    str w10, [x25, #FL_MACRO]
    cbz w10, 5f
    mov x1, x19
    mov x2, x23
    bl fill
5:  str x0, [x25, #FL_TEXT]
    add w21, w21, #1
    b 4b
7:  mov x0, x24
    LEAVE
8:  M "commands.function.error.missing_argument"
    mov x20, x0
    ldr x1, [x19, #FU_ID]
    bl _cx_arg_s
    MS x24
9:  mov x0, x19
    mov x1, x20
    mov w2, #A_MSG
    bl nostart
    mov x0, #0
    LEAVE
; nostart(x0 FU*, x1 value, w2 A_* why): begins the message that it could not start
nostart:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    M "commands.function.instantiationFailure"
    ldr x9, [sp, #16]
    ldr x1, [x9, #FU_ID]
    bl _cx_arg_s
    ldr x1, [sp, #24]
    ldr w2, [sp, #32]
    bl _cx_arg
    ldp x29, x30, [sp], #48
    ret
; full(): no room for so much data. x28 is the command's CX wherever this is called
full:
    FAILK "command.failed"
; fill(x0 text, x1 FU*, x2 cstr[] values) -> x0 the text with every $(name) replaced
fill:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w27, #0                         ; first only its length
    mov x26, #0
1:  mov x22, x19
    mov x23, #0
2:  mov x0, x22
    CSTR x1, "$("
    bl _strstr
    mov x24, x0
    cbz x0, 6f
    mov x0, x22
    sub x1, x24, x22
    bl 8f
    add x25, x24, #2
    ldr x22, [x20, #FU_PARAMS]
    mov w24, #0
3:  ldr x9, [x22, w24, uxtw #3]         ; it is one of them: params has seen the text
    mov x10, x25
4:  ldrb w11, [x9], #1
    ldrb w12, [x10], #1
    cbz w11, 5f
    cmp w11, w12
    b.eq 4b
41: add w24, w24, #1
    b 3b
5:  cmp w12, #')'
    b.ne 41b
    mov x22, x10
    ldr x25, [x21, w24, uxtw #3]
    mov x0, x25
    bl _strlen
    mov x1, x0
    mov x0, x25
    bl 8f
    b 2b
6:  mov x0, x22
    bl _strlen
    mov x1, x0
    mov x0, x22
    bl 8f
    cbnz w27, 7f
    mov w27, #1
    add x0, x23, #1
    bl _cx_al
    mov x26, x0
    b 1b
7:  mov x0, x26
    LEAVE
8:  add x9, x26, x23                    ; x1 bytes at x0 to the end
    add x23, x23, x1
    cbz w27, 9f
    mov x2, x1
    mov x1, x0
    mov x0, x9
    b _memcpy
9:  ret
; proof(x0 FU*, x1 FL[]): a line that was filled in has to be a command, before any of them runs -> w0 1, 0 with the message begun
.set PF_TEXT, CX_SIZE
.set PF_SIZE, CX_SIZE+2048
proof:
    ENTER PF_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    mov x1, x28
    bl _cmd_child
    ldr w21, [x19, #FU_N]
    mov w22, #1
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x23, [x20, #FL_TEXT]
    ldr w9, [x20, #FL_MACRO]
    add x20, x20, #FL_SIZE
    cbz w9, 1b
    mov x0, sp
    mov x1, x23
    mov w2, #LEVEL
    bl _cmd_parse
    cbnz w0, 1b
    mov w22, #0
    mov x0, sp
    bl _cmd_error
    add x1, sp, #PF_TEXT                ; its text now: the child's memory is this command's again below
    mov x2, #2048
    bl _msg_text
8:  mov x0, sp
    mov x1, x28
    bl _cmd_child_end
    cbnz w22, 9f
    add x0, sp, #PF_TEXT
    bl _strlen
    add x0, x0, #1
    bl _cx_al
    add x1, sp, #PF_TEXT
    bl _strcpy
    mov x24, x0
    M "commands.function.error.parse"
    mov x20, x0
    ldr x1, [x19, #FU_ID]
    bl _cx_arg_s
    MS x23
    MS x24
    mov x0, x19
    mov x1, x20
    mov w2, #A_MSG
    bl nostart
9:  mov w0, w22
    LEAVE

; run(x0 FU*, x1 its arguments as NBT bytes or 0, x2 their length, x3 const CS* source, x28 CX*) -> w0 RET_*, w1 the value; w0 -1 with
; the message begun when it could not start. Its lines run in a CX of their own, and all functions on a stack of their own: they
; may call each other MAX_DEPTH deep. Nothing here is left half done by an error: a line's error ends in that line
.set RU_CS, CX_SIZE
.set RU_KEEP, RU_CS+CS_SIZE
.set RU_SIZE, RU_KEEP+16
run:
    ENTER RU_SIZE
    mov x19, x0
    mov x20, x3
    ldr x23, [x19, #FU_LINES]
    ldr w9, [x19, #FU_NP]
    cbz w9, 1f
    bl whole
    cbz x0, 8f
    mov x23, x0
    mov x1, x0
    mov x0, x19
    bl proof
    cbz w0, 8f
1:  mov w0, #RET_NONE
    mov w1, #0
    LDw 25, fn_depth
    cmp w25, #MAX_DEPTH
    b.hs 9f
    add w9, w25, #1
    STw 9, fn_depth
    LDw 10, fn_most
    cmp w9, w10
    csel w9, w9, w10, hi
    STw 9, fn_most
    mov x24, sp
    add x9, x24, #RU_CS
.irp i, 0, 16, 32, 48, 64
    ldr q0, [x20, #\i]
    str q0, [x9, #\i]
.endr
    str xzr, [x9, #CS_STORE]
    mov w10, #1
    str w10, [x9, #CS_SILENT]
    cbnz w25, 2f
    bl deep
    mov sp, x0
2:  mov x0, x24
    mov x1, x28
    bl _cmd_child
    mov x0, x24
    mov w1, #-1
    bl _gc_swap
    mov x26, x0
    str w1, [x24, #RU_KEEP]
    ldr w21, [x19, #FU_N]
3:  cbz w21, 4f
    sub w21, w21, #1
    ldr x2, [x23], #FL_SIZE
    mov x0, x24
    add x1, x24, #RU_CS
    mov w3, #LEVEL
    bl _cmd_child_line
    mov w22, w0
    bl _gc_forget
    cbz w22, 3b
4:  mov x0, x26
    ldr w1, [x24, #RU_KEEP]
    bl _gc_swap
    mov x0, x24
    mov x1, x28
    bl _cmd_child_end
    mov sp, x24
    STw 25, fn_depth
    cbnz w25, 9f
    mov w21, w0
    mov w22, w1
    LDw 9, fn_most
    STw zr, fn_most
    cmp w9, #64
    b.lo 5f
    LD 0, fn_stack                      ; that was much: the memory goes back
    mov x1, #DEEP
    mov w2, #5                          ; MADV_FREE
    bl _madvise
5:  mov w0, w21
    mov w1, w22
    LEAVE
8:  mov w0, #-1
9:  LEAVE
; deep() -> x0 the top of the functions' stack
deep:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LD 0, fn_stack
    cbnz x0, 1f
    mov x1, #DEEP
    mov w2, #3
    mov w3, #0x1002
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq nofull
    ST 0, fn_stack
    mov x1, #1<<14                      ; too deep hits a page nobody may touch
    mov w2, #0
    bl _mprotect
    LD 0, fn_stack
1:  mov x9, #DEEP
    add x0, x0, x9
    ldp x29, x30, [sp], #16
    ret

; alone(x0 FU*, x1 CS*): runs it in a CX that no command has, with nothing counted yet. Nobody hears of an error
alone:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _cmd_new
    cbz x0, 9f
    mov x28, x0
    bl _gc_kc
    mov x1, x0
    mov x0, x28
    bl _cmd_root
    mov x0, x19
    mov x1, #0
    mov x2, #0
    mov x3, x20
    bl run
    mov x0, x28
    bl _cmd_free
9:  LEAVE
; quiet(x0 V*, or FU* when w1 is 1): each one alone, as the server
quiet:
    ENTER CS_SIZE
    mov x19, x0
    mov w20, #1
    cbnz w1, 1f
    ldr w20, [x19, #V_N]
    ldr x19, [x19, #V_P]
    mov w21, #1
    b 2f
1:  mov w21, #0
2:  cbz w20, 9f
    sub w20, w20, #1
    mov x0, sp
    bl _gc_server
    mov x0, x19
    cbz w21, 3f
    ldr x0, [x19], #8
3:  mov x1, sp
    bl alone
    b 2b
9:  LEAVE
FN _fn_tick
    ENTER V_SIZE
    LD 9, fn_fs
    cbz x9, 9f
    LDw 9, fn_depth
    cbnz w9, 9f
    bl bury
    LDw 9, fn_first
    cbz w9, 1f
    STw zr, fn_first
    CSTR x0, "minecraft:load"
    bl 2f
1:  CSTR x0, "minecraft:tick"
    bl 2f
9:  LEAVE
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x1, sp, #16
    bl members
    add x0, sp, #16
    mov w1, #0
    bl quiet
    ldr x0, [sp, #16]
    bl _free
    ldp x29, x30, [sp], #32
    ret
FN _fn_due
    ENTER V_SIZE
    mov x19, x0
1:  ADR x9, tq
    ldr w10, [x9, #8]
    cbz w10, 9f
    ldr x9, [x9]
    ldr x10, [x9, #TQ_TIME]
    cmp x10, x19
    b.gt 9f
    ldr x0, [x9, #TQ_ID]
    bl _strdup
    mov x20, x0
    mov w0, #0
    bl tq_drop
    ldrb w9, [x20]
    cmp w9, #'#'
    b.eq 2f
    mov x0, x20
    bl func
    cbz x0, 3f
    mov w1, #1
    bl quiet
    b 3f
2:  add x0, x20, #1
    mov x1, sp
    bl members
    mov x0, sp
    mov w1, #0
    bl quiet
    ldr x0, [sp]
    bl _free
3:  mov x0, x20
    bl _free
    b 1b
9:  LEAVE
FN _fn_call
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl func
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl alone
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the commands

; named(x0 cstr) -> x0 FU*[] in the command's memory, w1 how many. An unknown name fails (functions.rs, functions_named)
named:
    ENTER V_SIZE
    mov x19, x0
    ldrb w9, [x0]
    cmp w9, #'#'
    b.eq 1f
    bl func
    cbz x0, 8f
    mov x20, x0
    mov x0, #8
    bl _cx_al
    str x20, [x0]
    mov w1, #1
    LEAVE
1:  add x0, x19, #1
    mov x1, sp
    bl members
    cbz w0, 7f
    ldr w20, [sp, #V_N]
    lsl w0, w20, #3
    bl _cx_al
    mov x21, x0
    ldr x1, [sp, #V_P]
    lsl w2, w20, #3
    bl _memcpy
    ldr x0, [sp, #V_P]
    bl _free
    mov x0, x21
    mov w1, w20
    LEAVE
7:  add x19, x19, #1
    M "arguments.function.tag.unknown"
    b 9f
8:  M "arguments.function.unknown"
9:  MS x19
    bl _cx_failm
; wordof(name) -> x0 the cstr of that argument, 0 when it was not given
.macro WORD name
    G "\name"
    cbz x0, 77f
    ldr x0, [x0, #AV_I]
77:
.endm

; NAMED name: x0 = that argument, the name of a function, with the "#" of a tag, which AV_P has
.macro NAMED name
    G "\name"
    bl withmark
.endm
withmark:
    ldr x1, [x0, #AV_P]
    ldr x0, [x0, #AV_I]
    cbnz x1, 1f
    ret
1:  ENTER
    mov x19, x0
    bl _strlen
    mov x20, x0
    add x0, x0, #2
    bl _cx_al
    mov w9, #'#'
    strb w9, [x0], #1
    mov x1, x19
    add x2, x20, #1
    mov x20, x0
    bl _memcpy
    sub x0, x20, #1
    LEAVE

FN _fn_run
    cmp w1, #C_EXECUTE
    b.eq 1f
    sub w9, w1, #C_FUNCTION
    cmp w9, #C_PACK_OFF-C_FUNCTION
    b.hi 2f
1:  ENTER 32
    mov x28, x0
    mov w27, w1
    cmp w1, #C_EXECUTE
    b.eq cond
    LDw 9, fn_open
    cbz w9, 3f
    ADR x9, commands
    sub w10, w27, #C_FUNCTION
    ldr x9, [x9, w10, uxtw #3]
    br x9
2:  MOV64 x0, HOOK_NO
    ret
3:  FAILK "command.failed"
.section __DATA,__const
.p2align 3
commands:
    .quad function, batch, start, schedule, unschedule, reload, packs, pack_on, pack_off
.text

; execute if|unless function <name> -> what the last one returned, 0 when nothing did. A tag without functions is neither true
; nor false (condition_function). "if predicate" is asked of predicate.s
cond:
    mov w0, #3
    bl _cx_wordat
    mov x19, x0
    IS x19, "function"
    b.eq 1f
    IS x19, "predicate"
    b.eq 4f
    MOV64 x0, HOOK_NO
    LEAVE
4:  G "predicate"
    ldr x19, [x0, #AV_P]
    bl _cx_from
    mov x1, x0
    mov x0, x19
    bl _pred_if
    cmp w0, #1                          ; one that a reload took away does not hold
    cset x0, eq
    LEAVE
1:  NAMED name
    bl named
    mov x19, x0
    mov w20, w1
    cbnz w20, 2f
    FAILK "command.failed"
2:  bl _cx_from
    mov x3, x0
    ldr x0, [x19], #8
    mov x1, #0
    mov x2, #0
    bl run
    tbnz w0, #31, unmade
    cbnz w0, 3f
    subs w20, w20, #1
    b.ne 2b
3:  sxtw x0, w1
    LEAVE
unmade:
    bl _cx_failm

; function <name> [<arguments> | with ...]
function:
    NAMED name
    mov x24, x0
    bl named
    mov x19, x0
    mov w20, w1
    cbnz w20, 1f
    ldrb w9, [x24]
    cmp w9, #'#'
    cinc x24, x24, eq
    M "commands.function.scheduled.no_functions"
    MS x24
    bl _cx_failm
1:  mov x21, #0                         ; the arguments as bytes: a line may read other data
    mov x22, #0
    WORD arguments
    cbz x0, 2f
    mov x23, x0
    ADR x0, full
    bl _nt_begin
    mov x0, x23
    bl _nt_snbt
    cbz x0, full
    bl _nt_bytes
    b 3f
2:  mov w0, #3
    bl _cx_wordat
    mov x23, x0
    IS x23, "with"
    b.ne 4f
    mov x0, x28
    bl _data_with
3:  mov x21, x0
    mov x22, x1
    mov x0, x1
    bl _cx_al
    mov x1, x21
    mov x21, x0
    mov x2, x22
    bl _memcpy
4:  bl _cx_started
    cbnz w0, 5f
    bl starting
5:  mov w23, #0                         ; the sum
    mov w24, #0                         ; bit 0: one returned, bit 1: one failed
6:  cbz w20, 9f
    sub w20, w20, #1
    bl _cx_from
    mov x3, x0
    ldr x25, [x19], #8
    mov x0, x25
    mov x1, x21
    mov x2, x22
    bl run
    tbnz w0, #31, unmade
    cbz w0, 6b
    orr w24, w24, #1
    cmp w0, #RET_FAIL
    b.ne 7f
    orr w24, w24, #2
7:  mov w26, w1
    add w23, w23, w1
    M "commands.function.result"
    ldr x1, [x25, #FU_ID]
    bl _cx_arg_s
    sxtw x1, w26
    bl _cx_arg_i
    bl _cx_ok
    b 6b
9:  mov w0, #CB_NONE                    ; for "execute store": decorateOutputIfNeeded
    mov w1, w23
    cbz w24, 91f
    mov w0, #CB_GOOD
    tbz w24, #1, 91f
    cbnz w23, 91f
    mov w0, #CB_FAIL
91: bl _cx_callback
    sxtw x0, w23
    LEAVE
; starting(x19 FU*[], w20 how many): says that they run
starting:
    ENTER
    cmp w20, #1
    b.ne 1f
    M "commands.function.scheduled.single"
    ldr x9, [x19]
    ldr x1, [x9, #FU_ID]
    bl _cx_arg_s
    b 9f
1:  mov w0, w20
    lsl w0, w0, #3
    bl _cx_al
    mov x21, x0
    mov w22, #0
2:  ldr x9, [x19, w22, uxtw #3]
    ldr x9, [x9, #FU_ID]
    str x9, [x21, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, w20
    b.lo 2b
    mov x0, x21
    mov w1, w20
    bl join
    mov x21, x0
    M "commands.function.scheduled.multiple"
    MS x21
9:  bl _cx_ok
    LEAVE
; join(x0 cstr[], w1 n) -> x0 all with a gray comma between, in the command's memory (ComponentUtils.formatList)
join:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, #1
    mov w22, #0
1:  ldr x0, [x19, w22, uxtw #3]
    bl _strlen
    add x21, x21, x0
    add x21, x21, #8
    add w22, w22, #1
    cmp w22, w20
    b.lo 1b
    mov x0, x21
    bl _cx_al
    mov x21, x0
    mov w22, #0
2:  cbz w22, 3f
    CSTR x1, "\302\2477, \302\247r"
    bl _stpcpy
3:  ldr x1, [x19, w22, uxtw #3]
    bl _stpcpy
    add w22, w22, #1
    cmp w22, w20
    b.lo 2b
    mov x0, x21
    LEAVE
; C_FN_BATCH, C_FN_START: prepare_function_batch
batch:
    LDw 9, fn_depth
    cbnz w9, 8f
    G "arguments"
    cbnz x0, 8f
    mov w0, #3
    bl _cx_wordat
    ldrb w9, [x0]
    cbnz w9, 8f
    NAMED name
    ldrb w9, [x0]
    cmp w9, #'#'
    b.eq 8f
    bl func
    cbz x0, 8f
    ldr w9, [x0, #FU_NP]
    cmp w9, #0
    cset x0, eq
    LEAVE
8:  mov x0, #0
    LEAVE
start:
    NAMED name
    bl named
    mov x19, x0
    mov w20, w1
    bl starting
    mov x0, #0
    LEAVE

; schedule function <name> <time> [append|replace]
schedule:
    NAMED function
    mov x19, x0
    G "time"
    ldr w20, [x0, #AV_I]
    cbnz w20, 1f
    FAILK "commands.schedule.same_tick"
1:  ldrb w21, [x19]
    cmp w21, #'#'
    b.eq 2f
    mov x0, x19
    bl named
    ldr x9, [x0]
    ldr w9, [x9, #FU_NP]
    cbz w9, 2f
    FAILK "commands.schedule.macro"
2:  bl _gc_now
    add x22, x0, w20, sxtw
    mov w0, #5
    bl _cx_wordat
    mov x23, x0
    IS x23, "append"
    b.eq 3f
    mov x0, x19
    bl tq_remove
3:  mov x0, x19
    mov x1, x22
    bl tq_add
    CSTR x0, "commands.schedule.created.function"
    CSTR x9, "commands.schedule.created.tag"
    cmp w21, #'#'
    csel x0, x9, x0, eq
    cinc x19, x19, eq
    bl _cx_msg
    MS x19
    sxtw x20, w20
    MI x20
    MI x22
    bl _cx_ok
    MOV32 w9, 0x7fffffff
    sdiv x10, x22, x9
    msub x0, x10, x9, x22
    add x9, x0, x9
    cmp x0, #0
    csel x0, x9, x0, lt
    LEAVE
; schedule clear <id>
unschedule:
    NAMED function
    mov x19, x0
    bl tq_remove
    mov w20, w0
    cbnz w0, 1f
    M "commands.schedule.cleared.failure"
    MS x19
    bl _cx_failm
1:  M "commands.schedule.cleared.success"
    MI x20
    MS x19
    bl _cx_ok
    sxtw x0, w20
    LEAVE

reload:
    M "commands.reload.success"
    bl _cx_ok
    bl discover
    bl load
    mov w9, #1
    STw 9, fn_first
    mov x0, #0
    LEAVE

; link(x0 id, w1 1 = it is on) -> x0 [id (where from)], green or red, in the command's memory (pack_link)
link:
    ENTER
    mov x19, x0
    mov w20, w1
    M "pack.nameAndSource"
    mov x21, x0
    MS x19
    IS x19, "vanilla"
    CSTR x1, "pack.source.builtin"
    CSTR x9, "pack.source.world"
    csel x1, x1, x9, eq
    mov w2, #A_KEY
    bl _cx_arg
    mov x0, x19
    bl _strlen
    add x22, x0, #256
    mov x0, x22
    bl _cx_al
    mov x23, x0
    CSTR x1, "\302\247a["
    CSTR x9, "\302\247c["
    cmp w20, #0
    csel x1, x1, x9, ne
    bl _strcpy
    mov x0, x21
    add x1, x23, #4
    sub x2, x22, #16
    bl _msg_text
    add x0, x23, #4
    bl _strlen
    add x9, x23, x0
    add x0, x9, #4
    CSTR x1, "]\302\247r"
    bl _strcpy
    mov x0, x23
    LEAVE
; datapack list [available|enabled]
packs:
    bl scan
    mov w19, #0
    mov w26, #0
    mov w0, #3
    bl _cx_wordat
    mov x20, x0
    IS x20, "available"
    b.eq 5f
    LDw 21, on_n                        ; never none: the game's own stays
    ADR x22, on_id
    mov w23, #1
    CSTR x24, "commands.datapack.list.enabled.success"
    bl 7f
    IS x20, "enabled"
    b.eq 9f
5:  LDw 9, pk_n                         ; those that are not on
    lsl w0, w9, #3
    add w0, w0, #8
    bl _cx_al
    mov x22, x0
    mov w21, #0
    mov w25, #0
6:  LDw 9, pk_n
    cmp w25, w9
    b.hs 61f
    ADR x9, pk_id
    ldr x23, [x9, w25, uxtw #3]
    add w25, w25, #1
    HAS on, x23
    tbz w0, #31, 6b
    str x23, [x22, w21, uxtw #3]
    add w21, w21, #1
    b 6b
61: mov w23, #0
    CSTR x24, "commands.datapack.list.available.success"
    cbnz w21, 62f
    M "commands.datapack.list.available.none"
    bl _cx_ok
    b 9f
62: bl 7f
9:  sxtw x0, w19
    LEAVE
7:  stp x29, x30, [sp, #-16]!           ; w21 names at x22, w23 how they are, x24 the message
    mov x29, sp
    add w19, w19, w21
    lsl w0, w21, #3
    bl _cx_al
    mov x26, x0
    mov w25, #0
71: ldr x0, [x22, w25, uxtw #3]
    mov w1, w23
    bl link
    str x0, [x26, w25, uxtw #3]
    add w25, w25, #1
    cmp w25, w21
    b.lo 71b
    mov x0, x26
    mov w1, w21
    bl join
    mov x26, x0
    mov x0, x24
    bl _cx_msg
    MI x21
    MS x26
    bl _cx_ok
    ldp x29, x30, [sp], #16
    ret
; packarg(name, 1 = it should be off): x0 the id, checked (datapack_arg)
packarg:
    ENTER
    mov x19, x0
    mov w20, w1
    IS x19, "vanilla"
    b.eq 1f
    HAS pk, x19
    tbz w0, #31, 1f
    CSTR x0, "commands.datapack.unknown"
    b 8f
1:  HAS on, x19
    CSTR x9, "commands.datapack.enable.failed"
    cbnz w20, 2f
    mvn w0, w0
    CSTR x9, "commands.datapack.disable.failed"
2:  tbz w0, #31, 3f
    mov x0, x19
    LEAVE
3:  mov x0, x9
8:  bl _cx_msg
    MS x19
    bl _cx_failm
; datapack enable <name> [first | last | before <existing> | after <existing>]
pack_on:
    WORD name
    mov w1, #1
    bl packarg
    mov x19, x0
    LDw 20, on_n
    mov w0, #4
    bl _cx_wordat
    ldrb w21, [x0]
    cmp w21, #'f'
    csel w20, wzr, w20, eq
    sub w9, w21, #'a'                   ; after, before
    cmp w9, #1
    b.hi 1f
    WORD existing
    mov w1, #0
    bl packarg
    mov x22, x0
    HAS on, x22
    cmp w21, #'a'
    cinc w20, w0, eq
1:  PUTIN on, w20, x19
    HAS off, x19
    tbnz w0, #31, 2f
    TAKEOUT off, w0
2:  CSTR x0, "commands.datapack.modify.enable"
    b 3f
pack_off:
    WORD name
    mov w1, #0
    bl packarg
    mov x19, x0
    IS x19, "vanilla"                   ; everything in the game was made with it
    b.ne 1f
    FAILK "command.failed"
1:  HAS on, x19
    TAKEOUT on, w0
    PUTIN off, #0, x19
    CSTR x0, "commands.datapack.modify.disable"
3:  mov x20, x0
    mov x0, x19
    mov w1, #1
    bl link
    mov x21, x0
    mov x0, x20
    bl _cx_msg
    MS x21
    bl _cx_ok
    bl load
    mov w9, #1
    STw 9, fn_first
    LDw 0, on_n
    LEAVE

; ---------------------------------------------------------------- names for what is typed

; quoted(x0 cstr) -> x0 it as StringArgumentType wants it, in quotes when a character needs them
quoted:
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 9f
    orr w11, w10, #0x20
    sub w11, w11, #'a'
    cmp w11, #26
    b.lo 1b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 1b
.irp c, '_', '-', '.', '+'
    cmp w10, #\c
    b.eq 1b
.endr
    ADR x9, fn_name
    mov w10, #'"'
    strb w10, [x9], #1
    add x12, x9, #PATH_CAP
2:  ldrb w11, [x0], #1
    cbz w11, 4f
    cmp w11, #'"'
    b.eq 21f
    cmp w11, #'\\'
    b.ne 3f
21:
    mov w13, #'\\'
    strb w13, [x9], #1
3:  strb w11, [x9], #1
    cmp x9, x12
    b.lo 2b
4:  strb w10, [x9], #1
    strb wzr, [x9]
    ADR x0, fn_name
9:  ret
FN _fn_list
    LDw 9, fn_open
    cbz w9, no
    cmp w1, #L_FUNCTIONS
    b.eq 1f
    cmp w1, #L_SCHEDULES
    b.eq 3f
    cmp w1, #L_PACKS_ON
    b.eq 5f
    cmp w1, #L_PACKS_OFF
    b.eq 6f
    cmp w1, #L_PREDICATES
    b.ne no
    LD 9, fn_fs
    cbz x9, no
    ldr w10, [x9, #FS_PR+8]
    cmp w2, w10
    b.hs no
    ldr x9, [x9, #FS_PR]
    add x9, x9, w2, uxtw #4
    ldr x0, [x9]
    ret
1:  uxtw x2, w2
    LD 9, fn_fs
    cbz x9, no
    ldr w10, [x9, #FS_FU+8]
    subs w2, w2, w10
    b.hs 2f
    add w2, w2, w10
    ldr x9, [x9, #FS_FU]
    add x9, x9, x2, lsl #5
    ldr x0, [x9]
    ret
2:  ldr w10, [x9, #FS_TG+8]
    cmp w2, w10
    b.hs no
    ldr x9, [x9, #FS_TG]
    add x9, x9, x2, lsl #5
    ldr x1, [x9]
    ADR x0, fn_name
    mov w9, #'#'
    strb w9, [x0], #1
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #PATH_CAP
    bl _strlcpy
    ADR x0, fn_name
    ldp x29, x30, [sp], #16
    ret
3:  ADR x9, tq                          ; each id once: at the first time it comes
    ldr w10, [x9, #8]
    ldr x9, [x9]
    mov w11, #0
31: cmp w11, w10
    b.hs no
    add x12, x9, w11, uxtw #4
    ldr x0, [x12, #TQ_ID]
    mov w13, #0
32: cmp w13, w11
    b.hs 34f
    add x14, x9, w13, uxtw #4
    ldr x14, [x14, #TQ_ID]
    mov x15, x0
33: ldrb w16, [x14], #1
    ldrb w17, [x15], #1
    cmp w16, w17
    b.ne 35f
    cbnz w16, 33b
    b 36f
35: add w13, w13, #1
    b 32b
34: cbz w2, 9f
    sub w2, w2, #1
36: add w11, w11, #1
    b 31b
5:  LDw 10, on_n
    cmp w2, w10
    b.hs no
    ADR x9, on_id
    ldr x0, [x9, w2, uxtw #3]
    b quoted
6:  ENTER
    mov w20, w2
    mov w19, #0
61: LDw 9, pk_n
    mov x0, #0
    cmp w19, w9
    b.hs 62f
    ADR x9, pk_id
    ldr x21, [x9, w19, uxtw #3]
    add w19, w19, #1
    HAS on, x21
    tbz w0, #31, 61b
    subs w20, w20, #1
    b.pl 61b
    mov x0, x21
    bl quoted
62: LEAVE
no: mov x0, #0
9:  ret
