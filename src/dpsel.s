; dpsel.s: the data packs of a world that is being created: the choice behind Create New World's Data Packs, and Re-Create's.
; Horizon: horizon-client-render/src/datapack.rs (screen_packs, install, for_recreate), packs.rs (SelectionModel),
; horizon-client/src/title.rs (DataPacks) and title/create_world.rs. The screen is packui.s, which asks here instead of respack.s.
;   _dps_fresh()                       Create New World opens: only the game's own data, no folder
;   _dps_open()                        its button: makes the folder, shows the screen
;   _dps_on() -> w0 1                  the pack screen shows data packs
;   _dps_drop()                        Create New World is left: the folder goes
;   _dps_install(cstr world) -> w0 0, or -1 and it says so: the packs go to <world>/datapacks. That world's choice is kept for
;   _dps_new(w0 list, w1 i) -> cstr or 0: list 0 on, lowest first, 1 off. w0 = 2: it has been taken. func.s asks when a world is
;                                      entered whose level.dat has no DataPacks
;   _dps_recreate(cstr world, x1 cstr on[], w2 n, x3 cstr off[], w4 n): after _dps_fresh, a copy of that world's packs and its choice
; The folder is $TMPDIR/mcworld-<process>-<time>. Nothing but a folder made here is ever deleted, and links are not followed.
; Not here: the packs of experiments. They stay off, the list does not show them. Without the game's own pack no world can be made
; (Horizon says so after it tried): it comes back at the bottom. Main thread only.
.include "macros.inc"
.include "contract.inc"
.include "respack.inc"
.include "toast.inc"

.set MAXD, 512
.set PATHS, 1200
.set D_TYPE_NAME, 21                ; struct dirent
.set D_NAMLEN, 18
.set COPY_FLAGS, 0x48008            ; COPYFILE_NOFOLLOW_SRC, _RECURSIVE, _DATA
.set REMOVE_TREE, 1                 ; REMOVEFILE_RECURSIVE

.zerofill __DATA,__bss,dir,1024,3           ; "" = none
.zerofill __DATA,__bss,all,8*MAXD,3         ; RI*, by id
.zerofill __DATA,__bss,nall,4,2
.zerofill __DATA,__bss,lists,2*8*MAXD,3     ; 0 not chosen, 1 chosen, highest first
.zerofill __DATA,__bss,nlist,8,3
.zerofill __DATA,__bss,ids,8*MAXD,3         ; what was agreed on: malloc'd, lowest first
.zerofill __DATA,__bss,nids,4,2
.zerofill __DATA,__bss,new,2*8*MAXD,3       ; for _dps_new
.zerofill __DATA,__bss,nnew,8,3
.zerofill __DATA,__bss,on,4,2

.section __DATA,__const
.p2align 3
table:  .quad f_folder, f_count, f_info, f_icon, f_scan, f_select, f_unselect, f_move, f_cancel, f_commit   ; PS_* of packui.s
own:    .quad Lown_id, Lown_title, Lown_desc            ; the game's own data
        .long RIC_FITS, RIF_BUILTIN | RIF_KEY
        .quad 0, 0, 0, 0
exps:   .quad Lexp1, Lexp2, Lexp3, 0
.section __TEXT,__cstring,cstring_literals
Lown_id: .asciz "vanilla"
Lown_title: .asciz "dataPack.vanilla.name"
Lown_desc: .asciz "{\"translate\":\"dataPack.vanilla.description\"}"
Lexp1: .asciz "minecart_improvements"
Lexp2: .asciz "redstone_experiments"
Lexp3: .asciz "trade_rebalance"

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro SPF dst, cap, fmt, a=xzr, b=xzr
    stp \a, \b, [sp, #-16]!
    mov x0, \dst
    mov x1, #\cap
    CSTR x2, "\fmt"
    bl _snprintf
    add sp, sp, #16
.endm

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _pku_source
.weak_definition _pku_source
_pku_source:                        ; without packui.s
    ret
.text
.p2align 2

; ---------------------------------------------------------------- what is there

; cmp_ri: by id
cmp_ri:
    ldr x0, [x0]
    ldr x1, [x1]
    ldr x0, [x0, #RI_ID]
    ldr x1, [x1, #RI_ID]
    b _strcmp

; let_go(): forgets the packs that were found
let_go:
    ENTER
    LDV w19, nall
    ADR x20, all
    ADR x21, own
1:  cbz w19, 2f
    sub w19, w19, #1
    ldr x0, [x20], #8
    cmp x0, x21
    b.eq 1b
    bl _rp_data_free
    b 1b
2:  STV wzr, nall
    STV xzr, nlist
    LEAVE

; discover(cstr folder): all anew. The lists are empty then. Links are left out, as respack.s does
.set DI_STAT, 0
.set DI_PATH, 144
.set DI_ID, DI_PATH+PATHS
.set DI_SIZE, DI_ID+320
discover:
    ENTER DI_SIZE
    mov x22, x0
    bl let_go
    ADR x20, all
    mov w19, #0
    mov x0, x22
    bl _opendir
    cbz x0, 6f
    mov x23, x0
3:  cmp w19, #MAXD-1
    b.hs 5f
    mov x0, x23
    bl _readdir
    cbz x0, 5f
    add x24, x0, #D_TYPE_NAME
    ldrb w9, [x24]
    cmp w9, #'.'
    b.eq 3b
    ldrh w9, [x0, #D_NAMLEN]
    cmp w9, #300
    b.hi 3b
    add x25, sp, #DI_PATH
    SPF x25, PATHS, "%s/%s", x22, x24
    cmp w0, #PATHS
    b.hs 3b
    add x26, sp, #DI_ID
    SPF x26, 320, "file/%s", x24
    mov x0, x25
    mov x1, sp
    bl _lstat
    cbnz w0, 3b
    ldrh w9, [sp, #4]
    and w9, w9, #0xf000
    mov w2, #0
    cmp w9, #0x4000
    b.eq 4f
    cmp w9, #0x8000
    b.ne 3b
    mov x0, x26
    bl _strlen
    cmp x0, #9
    b.ls 3b
    add x0, x26, x0
    sub x0, x0, #4
    CSTR x1, ".zip"
    bl _strcasecmp
    cbnz w0, 3b
    mov w2, #1
4:  mov x0, x25
    mov x1, x26
    bl _rp_data_pack
    cbz x0, 3b
    str x0, [x20, w19, uxtw #3]
    add w19, w19, #1
    b 3b
5:  mov x0, x23
    bl _closedir
6:  ADR x9, own
    str x9, [x20, w19, uxtw #3]
    add w1, w19, #1
    STV w1, nall
    mov x0, x20
    mov x2, #8
    ADR x3, cmp_ri
    bl _qsort
    LEAVE

; find(cstr id) -> x0 RI* or 0
find:
    ENTER
    mov x19, x0
    ADR x20, all
    LDV w21, nall
1:  mov x22, #0
    cbz w21, 2f
    sub w21, w21, #1
    ldr x22, [x20], #8
    ldr x0, [x22, #RI_ID]
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
2:  mov x0, x22
    LEAVE

; ---------------------------------------------------------------- the lists

; side(w0) -> x9 its rows, w10 how many, x11 where that number is. Leaf
side:
    ADR x11, nlist
    add x11, x11, w0, uxtw #2
    ldr w10, [x11]
    ADR x9, lists
    ubfiz x12, x0, #12, #1
    add x9, x9, x12
    ret
.if MAXD*8 - 4096
    .error "MAXD"
.endif
; put(x0 RI*, w1 side, w2 row): makes room there
put:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, w1
    bl side
    add w12, w10, #1
    str w12, [x11]
1:  cmp w10, w2
    b.ls 2f
    sub w12, w10, #1
    ldr x13, [x9, w12, uxtw #3]
    str x13, [x9, w10, uxtw #3]
    mov w10, w12
    b 1b
2:  ldr x0, [sp, #16]
    str x0, [x9, w10, uxtw #3]
    ldp x29, x30, [sp], #32
    ret
; take(w0 side, w1 row) -> x0 RI* or 0: out of that list
take:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl side
    mov x0, #0
    cmp w1, w10
    b.hs 2f
    sub w10, w10, #1
    str w10, [x11]
    ldr x0, [x9, w1, uxtw #3]
1:  cmp w1, w10
    b.hs 2f
    add w12, w1, #1
    ldr x13, [x9, w12, uxtw #3]
    str x13, [x9, w1, uxtw #3]
    mov w1, w12
    b 1b
2:  ldp x29, x30, [sp], #16
    ret
; chosen(RI*) -> w0 1 when it is in the list of the chosen. Leaf
chosen:
    ADR x9, lists+8*MAXD
    LDV x10, nlist
    lsr x10, x10, #32
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr x11, [x9], #8
    cmp x11, x0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
; toggle(w0 from, w1 row) -> w0 1: to the other list, on top, the game's own at the bottom. SelectionModel::toggle, insert
toggle:
    ENTER
    eor w19, w0, #1
    bl take
    cbz x0, 9f
    mov x20, x0
    mov w0, w19
    bl side
    ADR x9, own
    cmp x20, x9
    csel w2, w10, wzr, eq
    mov x0, x20
    mov w1, w19
    bl put
    mov w0, #1
9:  LEAVE

; f_cancel(): the lists as they were agreed on. SelectionModel::new
f_cancel:
    ENTER
    STV xzr, nlist
    ADR x19, ids
    LDV w20, nids
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x19], #8
    bl find
    cbz x0, 1b
    mov x21, x0
    bl chosen
    cbnz w0, 1b
    mov x0, x21
    mov w1, #1
    mov w2, #0
    bl put
    b 1b
2:  ADR x19, all
    LDV w20, nall
3:  cbz w20, 4f
    sub w20, w20, #1
    ldr x21, [x19], #8
    mov x0, x21
    bl chosen
    cbnz w0, 3b
    mov w0, #0
    bl side
    mov w2, w10
    mov x0, x21
    mov w1, #0
    bl put
    b 3b
4:  STV wzr, on
    LEAVE

; f_commit() -> w0 1: the lists are agreed on. SelectionModel::commit. agree(w0 1 = never without the game's own)
f_commit:
    mov w0, #1
agree:
    ENTER
    mov w21, w0
    bl no_ids
    mov w0, #1
    bl side
    mov x19, x9
    mov w20, w10
    cbz w21, 1f
    ADR x0, own
    bl chosen
    cbnz w0, 1f
    ADR x9, own
    ldr x0, [x9, #RI_ID]
    bl add_id
1:  cbz w20, 2f                     ; the highest comes last
    sub w20, w20, #1
    ldr x9, [x19, w20, uxtw #3]
    ldr x0, [x9, #RI_ID]
    bl add_id
    b 1b
2:  STV wzr, on
    mov w0, #1
    LEAVE

; no_ids(): nothing is agreed on. add_id(cstr): that too, once
no_ids:
    ENTER
    LDV w19, nids
    ADR x20, ids
1:  cbz w19, 2f
    sub w19, w19, #1
    ldr x0, [x20], #8
    bl _free
    b 1b
2:  STV wzr, nids
    LEAVE
add_id:
    ENTER
    mov x19, x0
    ADR x20, ids
    LDV w21, nids
    mov w22, #0
1:  cmp w22, w21
    b.hs 2f
    ldr x0, [x20, w22, uxtw #3]
    add w22, w22, #1
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    b 9f
2:  cmp w21, #MAXD
    b.hs 9f
    mov x0, x19
    bl _strdup
    str x0, [x20, w21, uxtw #3]
    add w21, w21, #1
    STV w21, nids
9:  LEAVE

f_folder:
    ADR x0, dir
    ret
f_count:
    ADR x9, nlist
    ldr w0, [x9, w0, uxtw #2]
    ret
f_info:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl side
    mov x0, #0
    cmp w1, w10
    b.hs 1f
    ldr x0, [x9, w1, uxtw #3]
1:  ldp x29, x30, [sp], #16
    ret
f_icon:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    bl f_info
    ldp x1, x2, [sp, #16]
    cbz x0, 1f
    bl _rp_data_icon
1:  ldp x29, x30, [sp], #32
    ret
; f_scan(): the folder has changed: what is chosen stays, all others by id
f_scan:
    ENTER
    LDV w19, on
    mov w0, #0
    bl agree
    ADR x0, dir
    bl discover
    bl f_cancel
    STV w19, on
    LEAVE
f_select:
    mov w1, w0
    mov w0, #0
    b toggle
f_unselect:
    mov w1, w0
    mov w0, #1
    b toggle
; f_move(w0 row, w1 -1 or 1) -> w0 1: among the chosen
f_move:
    ENTER
    mov w19, w0
    add w20, w0, w1
    mov w0, #1
    bl side
    cmp w20, w10
    ccmp w19, w10, #2, lo
    mov w0, #0
    b.hs 9f
    mov w0, #1
    mov w1, w19
    bl take
    mov w1, #1
    mov w2, w20
    bl put
    mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------- the folder

; make_dir() -> w0 0 or -1: datapack.rs temp_folder
make_dir:
    ENTER 32
    ADR x19, dir
    ldrb w9, [x19]
    cbnz w9, 8f
    CSTR x0, "TMPDIR"
    bl _getenv
    mov x20, x0
    CSTR x9, "/tmp"
    cbz x0, 1f
    ldrb w10, [x0]
    cmp w10, #'/'
    csel x20, x20, x9, eq
    b 2f
1:  mov x20, x9
2:  mov x0, #0
    mov x1, sp
    mov w0, #0                      ; CLOCK_REALTIME
    bl _clock_gettime
    bl _getpid
    ldp x9, x10, [sp]
    MOV32 w11, 1000000000
    madd x9, x9, x11, x10
    uxtw x0, w0
    sub sp, sp, #32
    stp x20, x0, [sp]
    str x9, [sp, #16]
    mov x0, x19
    mov x1, #1024
    CSTR x2, "%s/mcworld-%lu-%lu"
    bl _snprintf
    add sp, sp, #32
    cmp w0, #1024
    b.hs 7f
    mov x0, x19
    mov w1, #0700
    bl _mkdir
    cbz w0, 8f
7:  strb wzr, [x19]
    CSTR x0, "no folder for data packs\n"
    bl _rt_log
    mov w0, #-1
    LEAVE
8:  mov w0, #0
    LEAVE

FN _dps_drop
    ENTER
    ADR x19, dir
    ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    mov x1, #0
    mov w2, #REMOVE_TREE
    bl _removefile
    strb wzr, [x19]
9:  LEAVE

; copy(cstr from, cstr to) -> w0 0 or -1: what is in the one folder also into the other, which is made
copy:
    ENTER PATHS
    mov x19, x1
    mov x20, x0
    mov x0, x1
    mov w1, #0755
    bl _mkdir
    mov x21, sp
    SPF x21, PATHS, "%s/", x20      ; the contents, not the folder
    cmp w0, #PATHS
    mov w0, #-1
    b.hs 9f
    mov x0, sp
    mov x1, x19
    mov x2, #0
    MOV32 w3, COPY_FLAGS
    bl _copyfile
    cmp w0, #0
    csetm w0, lt
9:  LEAVE

FN _dps_fresh
    ENTER
    bl _dps_drop
    bl let_go
    bl no_ids
    ADR x9, own
    ldr x0, [x9, #RI_ID]
    bl add_id
    STV wzr, on
    LEAVE

FN _dps_on
    LDV w0, on
    ret

FN _dps_open
    ENTER
    bl make_dir
    cbnz w0, 9f
    ADR x0, dir
    bl discover
    bl f_cancel
    mov w9, #1
    STV w9, on
    ADR x0, table
    GOT x16, _pku_source
    blr x16
    bl _ui_resource_packs
9:  LEAVE

; ---------------------------------------------------------------- the new world

; no_new(): _dps_new has nothing. keep_new(w0 list, x1 cstr)
no_new:
    ENTER
    mov w19, #0
1:  ADR x9, nnew
    ldr w20, [x9, w19, uxtw #2]
    str wzr, [x9, w19, uxtw #2]
    ADR x21, new
    ubfiz x9, x19, #12, #1
    add x21, x21, x9
2:  cbz w20, 3f
    sub w20, w20, #1
    ldr x0, [x21], #8
    bl _free
    b 2b
3:  add w19, w19, #1
    cmp w19, #2
    b.lo 1b
    LEAVE
keep_new:
    ENTER
    ADR x19, nnew
    add x19, x19, w0, uxtw #2
    ldr w20, [x19]
    cmp w20, #MAXD
    b.hs 9f
    ADR x21, new
    ubfiz x9, x0, #12, #1
    add x21, x21, x9
    mov x0, x1
    bl _strdup
    str x0, [x21, w20, uxtw #3]
    add w20, w20, #1
    str w20, [x19]
9:  LEAVE

FN _dps_new
    cmp w0, #2
    b.eq no_new
    ADR x9, nnew
    ldr w10, [x9, w0, uxtw #2]
    ADR x9, new
    ubfiz x11, x0, #12, #1
    add x9, x9, x11
    mov x0, #0
    cmp w1, w10
    b.hs 1f
    ldr x0, [x9, w1, uxtw #3]
1:  ret

FN _dps_install
    ENTER PATHS
    mov x19, x0
    bl no_new
    ADR x20, dir
    ldrb w9, [x20]
    cbz w9, 8f                      ; nobody opened the screen: what func.s does by itself
    mov x0, x20                     ; what came after the last look is off
    bl discover
    bl f_cancel
    mov x21, sp
    SPF x21, PATHS, "%s/datapacks", x19
    cmp w0, #PATHS
    b.hs 7f
    mov x0, x20
    mov x1, sp
    bl copy
    cbnz w0, 7f
    LDV w22, nids
    ADR x23, ids
1:  cbz w22, 3f
    sub w22, w22, #1
    ldr x24, [x23], #8
    mov x0, x24
    bl find                         ; one that has gone meanwhile is not named
    cbz x0, 1b
    mov w0, #0
    mov x1, x24
    bl keep_new
    b 1b
3:  ADR x23, exps
4:  ldr x1, [x23], #8
    cbz x1, 5f
    mov w0, #1
    bl keep_new
    b 4b
5:  LDV w22, nlist
    ADR x23, lists
6:  cbz w22, 65f
    sub w22, w22, #1
    ldr x9, [x23], #8
    ldr x1, [x9, #RI_ID]
    mov w0, #1
    bl keep_new
    b 6b
65: bl let_go
    bl _dps_drop
8:  mov w0, #0
    LEAVE
7:  bl _dps_drop                    ; WorldToast::PackCopyFailure
    CSTR x0, "pack.copyFailure"
    bl _gui_tr
    mov x21, x0
    mov x0, x19
    mov w1, #'/'
    bl _strrchr
    cmp x0, #0
    csinc x2, x19, x0, eq
    mov x1, x21
    mov w0, #SY_WORLD
    mov w3, #SYT_SHORT
    MOV32 w4, SY_YELLOW
    bl _toast_system
    mov w0, #-1
    LEAVE

FN _dps_recreate
    ENTER PATHS
    mov x21, x1
    mov w22, w2
    mov x23, x3
    mov w24, w4
    mov x20, sp
    SPF x20, PATHS, "%s/datapacks", x0
    cmp w0, #PATHS
    b.hs 9f
    mov x0, sp
    bl discover
    LDV w9, nall
    cmp w9, #1
    b.ls 9f                         ; it has none
    bl make_dir
    cbnz w0, 9f
    mov x0, sp
    ADR x1, dir
    bl copy
    cbz w0, 1f
    bl _dps_drop
    b 9f
1:  ADR x0, dir                     ; select_packs: what the world lists and has
    bl discover
    bl no_ids
    mov w25, #0                     ; 1 = the game's own has its place
    ADR x26, own
2:  cbz w22, 3f
    sub w22, w22, #1
    ldr x0, [x21], #8
    bl find
    cbz x0, 2b
    cmp x0, x26
    csinc w25, w25, wzr, ne
    ldr x0, [x0, #RI_ID]
    bl add_id
    b 2b
3:  cbnz w25, 4f                    ; else it comes first
    LDV w9, nids
    ADR x0, ids+8
    sub x1, x0, #8
    ubfiz x2, x9, #3, #32
    add w9, w9, #1
    STV w9, nids
    bl _memmove
    ldr x0, [x26, #RI_ID]
    bl _strdup
    ADR x9, ids
    str x0, [x9]
4:  ADR x27, all                    ; and what it says nothing about
    LDV w28, nall
5:  cbz w28, 8f
    sub w28, w28, #1
    ldr x9, [x27], #8
    ldr x19, [x9, #RI_ID]
    mov w22, w24
6:  cbz w22, 7f
    sub w22, w22, #1
    ldr x0, [x23, w22, uxtw #3]
    mov x1, x19
    bl _strcmp
    cbz w0, 5b
    b 6b
7:  mov x0, x19
    bl add_id
    b 5b
8:  bl f_cancel
9:  LEAVE
