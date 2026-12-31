; packui.s: the list of resource packs in the options, and what covers the picture while packs are read
; Horizon: horizon-client-render/src/pack_screen.rs (the vanilla part; its browser and pack options are Horizon's own additions) and
; level_loading.rs (ReloadFrame, draw_bar, stock_style).
; screens.s has the screen itself with its search field and buttons and calls _ui_packs. respack.s has the packs, rpload.s puts
; them in force. Titles, descriptions and pictures are written by strangers. Main thread only.
;   _pku_open(): once, after _ui_open
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "score.inc"
.include "respack.inc"

.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_MY, 44
.set GU_NOW, 48
.set SR_SIZE, 32
.set AT_ROW, 2048*4
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_COLOR, 12
.set TL_FLAGS, 16
.set TL_SIZE, 24
.set WB_SIZE, 32                    ; netbuf.s
.set D_NAME, 21                     ; sys/dirent.h, sys/stat.h
.set ST_MTIME, 48
.set ST_LEN, 96
.set ST_SIZE, 144
.set AT_NOFOLLOW, 0x20
.set RL_WAIT, 3                     ; rpload.s: read, the world gets its new meshes

.set LIST_Y, 49                     ; both lists: HeaderAndFooterLayout(49, 33)
.set LIST_W, 200
.set FOOT, 33
.set HEAD_H, 13
.set ROW_H, 36
.set MAXROW, 512                    ; respack.s MAXP
.set ICON, 128                      ; PACK_ICON_SIZE
.set SLOTS, 48
.set LOADS, 2                       ; pictures that are read in one frame
.set WHITE, 0xffffffff
.set GRAY, 0xffaaaaaa
.set DARK, 0xff808080
.set FADE_NS, 500000000
.set LOOK_NS, 1000000000            ; between two looks at the folder

; PU: what is kept of a pack until the folder is read again
.set PU_HASH, 0                     ; of its id
.set PU_TITLE, 8                    ; cstr
.set PU_DESC, 16                    ; cstr with color codes
.set PU_PLAIN, 24                   ; the same without
.set PU_PIX, 32                     ; RGBA, ICON squared, or 0
.set PU_TRIED, 40                   ; u32 1 = its picture was asked for
.set PU_SIZE, 48
; RW: a row that is shown
.set RW_INFO, 0                     ; RI*
.set RW_PU, 8
.set RW_AT, 16                      ; u32 its row in respack.s's list
.set RW_SIZE, 24
; IS: a place for a picture in the atlas. The one drawn longest ago is used again
.set IS_SR, 0
.set IS_HASH, 32                    ; 0 = nobody's
.set IS_FRAME, 40                   ; u32
.set IS_MADE, 44                    ; u32
.set IS_SIZE, 48
.set HEAD, 1                        ; pu_sel: the header

.zerofill __DATA,__bss,pus,MAXROW*PU_SIZE,4
.zerofill __DATA,__bss,pu_n,4,2
.zerofill __DATA,__bss,pu_hint,4,2          ; where the next one probably is
.zerofill __DATA,__bss,rows,2*MAXROW*RW_SIZE,4
.zerofill __DATA,__bss,nrows,8,3
.zerofill __DATA,__bss,slots,SLOTS*IS_SIZE,4
.zerofill __DATA,__bss,pu_frame,4,2
.zerofill __DATA,__bss,pu_loads,4,2         ; pictures that may still be read in this frame
.zerofill __DATA,__bss,pu_find,8,3          ; cstr of the search field
.zerofill __DATA,__bss,pu_was,1024,3        ; what it held before
.zerofill __DATA,__bss,pu_scroll,16,3       ; f64[2]
.zerofill __DATA,__bss,pu_sel,16,3          ; u64[2] hash of the lit row, HEAD or 0
.zerofill __DATA,__bss,pu_foc,8,3           ; u32[2] 1 = its box is white
.zerofill __DATA,__bss,pu_held,4,2          ; side + 1 of the scrollbar that is held
.zerofill __DATA,__bss,pu_last,4,2          ; the mouse's y then
.zerofill __DATA,__bss,pu_want,8,3          ; hash of the pack the question is about
.zerofill __DATA,__bss,pu_looked,8,3        ; ns
.zerofill __DATA,__bss,pu_seen,8,3          ; the folder's state when it was read
.zerofill __DATA,__bss,pu_saw,8,3           ; and a second ago
.zerofill __DATA,__bss,pu_buf,4096,4
.zerofill __DATA,__bss,co_at,8,3            ; the cover: last frame it was needed, 0 = none
.zerofill __DATA,__bss,co_step,8,3          ; the frame before
.zerofill __DATA,__bss,co_bar,4,2           ; f32 0..1

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro TR r, key
    CSTR x0, "\key"
    bl _gui_tr
    mov \r, x0
.endm

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
pku_filler:
    nop
.globl _gui_keep
.weak_definition _gui_keep
_gui_keep:                                  ; before gui.s can empty its atlas
    ret
.text
.p2align 2

FN _pku_open
    ADR x9, asked
    GOT x10, _ui_packs
    str x9, [x10]
    ret

; asked(w0 AQ_*, x1 cstr the search field, w2, s0): fn of _ui_packs
asked:
    STV x1, pu_find
    cmp w0, #AQ_BACK
    b.eq back
    cmp w0, #AQ_DOWN
    b.eq down
    cmp w0, #AQ_WHEEL
    b.eq wheel
    cmp w0, #AQ_COVER
    b.eq cover
    cmp w0, #AQ_FOLDER
    b.eq folder
    STV wzr, pu_held
    cmp w0, #AQ_OPEN
    b.eq open
    cmp w0, #AQ_CLOSE
    b.eq close
    ret

open:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, pu_scroll
    stp xzr, xzr, [x9]
    ADR x9, pu_sel
    stp xzr, xzr, [x9]
    STV xzr, pu_foc
    ADR x9, pu_was
    str wzr, [x9]
    bl scan
    ldp x29, x30, [sp], #16
    ret
; close(w2 1 = everything closes, 0 = Escape or Done): PackSelectionScreen.onClose
close:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w2, 1f
    bl _rp_cancel
    b 2f
1:  bl _rp_commit
    cbz w0, 2f
    bl _cl_save_options
    bl _rl_start
2:  bl forget
    ldp x29, x30, [sp], #16
    ret

; folder(): Open Pack Folder
folder:
    ENTER 16
    bl _rp_folder
    mov x19, x0
.ifdef HARNESS
    str x19, [sp]                   ; a game under test only says what it would open
    CSTR x0, "folder %s\n"
    bl _printf
.else
    bl _objc_autoreleasePoolPush
    mov x20, x0
    CLS x0, NSString
    mov x2, x19
    MSG "stringWithUTF8String:"
    cbz x0, 3f
    mov x2, x0
    CLS x0, NSURL
    mov w3, #1
    MSG "fileURLWithPath:isDirectory:"
    cbz x0, 3f
    mov x21, x0
    CLS x0, NSWorkspace
    MSG "sharedWorkspace"
    mov x2, x21
    MSG "openURL:"
3:  mov x0, x20
    bl _objc_autoreleasePoolPop
.endif
    LEAVE

; ---------------------------------------------------------------- the packs

; idhash(cstr) -> x0
idhash:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    bl _rt_hash64
    ldp x29, x30, [sp], #32
    ret
; forget(): what is kept of the packs
forget:
    ENTER
    LDV w19, pu_n
    ADR x20, pus
1:  cbz w19, 2f
    ldr x0, [x20, #PU_TITLE]
    bl _free
    ldr x0, [x20, #PU_DESC]
    bl _free
    ldr x0, [x20, #PU_PLAIN]
    bl _free
    ldr x0, [x20, #PU_PIX]
    bl _free
    add x20, x20, #PU_SIZE
    sub w19, w19, #1
    b 1b
2:  STV wzr, pu_n
    STV wzr, pu_hint
    STV xzr, nrows
    ADR x9, slots
    mov w10, #SLOTS
3:  str xzr, [x9, #IS_HASH]
    add x9, x9, #IS_SIZE
    subs w10, w10, #1
    b.ne 3b
    LEAVE
; signature() -> x0: changes with the files of the folder: their names, sizes and times
signature:
    ENTER ST_SIZE
    mov x19, #0
    bl _rp_folder
    bl _opendir
    mov x20, x0
    cbz x0, 9f
    bl _dirfd
    mov w21, w0
    mov w23, #20000                 ; no more than these
1:  mov x0, x20
    bl _readdir
    cbz x0, 8f
    subs w23, w23, #1
    b.eq 8f
    add x22, x0, #D_NAME
    ldrb w9, [x22]
    cmp w9, #'.'
    b.eq 1b
    mov w0, w21
    mov x1, x22
    mov x2, sp
    mov w3, #AT_NOFOLLOW
    bl _fstatat
    cbnz w0, 1b
    mov x0, x22
    bl idhash
    ldp x9, x10, [sp, #ST_MTIME]
    ldr x11, [sp, #ST_LEN]
    eor x0, x0, x9
    MOV64 x12, 0x9e3779b97f4a7c15
    mul x0, x0, x12
    eor x0, x0, x10
    mul x0, x0, x12
    eor x0, x0, x11
    mul x0, x0, x12
    add x19, x19, x0                ; in whatever order they come
    b 1b
8:  mov x0, x20
    bl _closedir
9:  mov x0, x19
    LEAVE
; scan(): reads the folder
scan:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl forget
    bl _rp_scan
    bl signature
    STV x0, pu_seen
    STV x0, pu_saw
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    STV x9, pu_looked
    ldp x29, x30, [sp], #16
    ret
; look(): PackSelectionScreen.tick, Watcher.pollForChanges: reads it again once a change is over
look:
    ENTER
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    LDV x10, pu_looked
    sub x10, x9, x10
    MOV32 w11, LOOK_NS
    cmp x10, x11
    b.lo 9f
    STV x9, pu_looked
    bl signature
    LDV x9, pu_saw
    LDV x10, pu_seen
    STV x0, pu_saw
    cmp x0, x9
    b.ne 9f
    cmp x0, x10
    b.eq 9f
    bl scan
9:  LEAVE

; describe(PU*, cstr JSON): its description. PackInfo::extended_description takes the source on when it is drawn
describe:
    ENTER WB_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _nw_init
    mov x21, #0
    cbz x20, 1f
    mov x0, x20
    bl _strlen
    mov x2, x0
    mov x0, sp
    mov x1, x20
    bl _nb_json_nbt
    cbnz w0, 1f
    ldp x0, x1, [sp]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x21, x0
1:  CSTR x0, ""
    cbz x21, 2f
    ldr x0, [x21, #CT_TEXT]
2:  mov x22, x0
    bl _strdup
    str x0, [x19, #PU_DESC]
    mov x0, x22
    bl _strdup
    str x0, [x19, #PU_PLAIN]
    cbz x0, 5f
    mov x9, x0
3:  ldrb w10, [x0], #1              ; without its codes
    strb w10, [x9]
    cbz w10, 5f
    cmp w10, #0xc2
    b.ne 4f
    ldrb w11, [x0]
    cmp w11, #0xa7
    b.ne 4f
    ldrb w11, [x0, #1]
    cmp w11, #0
    cinc x0, x0, ne
    add x0, x0, #1
    b 3b
4:  add x9, x9, #1
    b 3b
5:  cbz x21, 6f
    mov x0, x21
    bl _sb_comp_free
6:  mov x0, sp
    bl _nw_free
    LEAVE

; kept(RI*) -> PU*
kept:
    ENTER
    mov x19, x0
    ldr x0, [x19, #RI_ID]
    bl idhash
    mov x20, x0
    LDV w21, pu_n
    LDV w22, pu_hint
    ADR x23, pus
    mov w25, #PU_SIZE
    mov w24, w21
1:  cbz w24, 2f
    cmp w22, w21
    csel w22, wzr, w22, hs
    umaddl x0, w22, w25, x23
    add w22, w22, #1
    sub w24, w24, #1
    ldr x9, [x0, #PU_HASH]
    cmp x9, x20
    b.ne 1b
    STV w22, pu_hint
    b 9f
2:  umaddl x24, w21, w25, x23       ; view leaves room
    add w21, w21, #1
    STV w21, pu_n
    STV w21, pu_hint
    str x20, [x24, #PU_HASH]
    stp xzr, xzr, [x24, #PU_PIX]
    ldr x0, [x19, #RI_TITLE]
    ldr w9, [x19, #RI_FLAGS]
    tst w9, #RIF_KEY
    b.eq 3f
    bl _gui_trd
3:  bl _strdup
    str x0, [x24, #PU_TITLE]
    mov x0, x24
    ldr x1, [x19, #RI_DESC]
    bl describe
    mov x0, x24
9:  LEAVE

; matches(RI*, PU*) -> w0 1 when the search field wants to see it. shown()
matches:
    ENTER
    mov x19, x0
    mov x20, x1
    LDV x21, pu_find
    cbz x21, 1f
    mov x9, x21                     ; nothing but blanks finds all
3:  ldrb w10, [x9], #1
    cbz w10, 1f
    cmp w10, #' '
    b.eq 3b
    ldr x0, [x19, #RI_ID]
    mov x1, x21
    bl _strcasestr
    cbnz x0, 1f
    ldr x0, [x20, #PU_TITLE]
    mov x1, x21
    bl _strcasestr
    cbnz x0, 1f
    ldr x0, [x20, #PU_PLAIN]
    mov x1, x21
    bl _strcasestr
    cbnz x0, 1f
    mov w0, #0
    LEAVE
1:  mov w0, #1
    LEAVE

; view(): the rows of both lists as they are now. updateFilteredEntries
view:
    ENTER
    LDV x19, pu_find                ; another search: nothing is lit
    cbz x19, 1f
    ADR x0, pu_was
    mov x1, x19
    bl _strcmp
    cbz w0, 1f
    ADR x0, pu_was
    mov x1, x19
    mov x2, #1024
    bl _strlcpy
    ADR x9, pu_sel
    stp xzr, xzr, [x9]
1:  LDV w9, pu_n                    ; packs of a server may come while this is open
    mov w0, #0
    bl _rp_count
    mov w19, w0
    mov w0, #1
    bl _rp_count
    add w19, w19, w0
    LDV w9, pu_n
    add w9, w9, w19
    cmp w9, #MAXROW
    b.ls 2f
    bl held_now
    cbnz w0, 2f
    bl forget
2:  mov w20, #0                     ; side
3:  mov w0, w20
    bl _rp_count
    mov w21, w0
    mov w22, #0                     ; row
    mov w23, #0                     ; shown
    ADR x24, rows
    mov w9, #MAXROW*RW_SIZE
    umaddl x24, w20, w9, x24
4:  cmp w22, w21
    b.hs 6f
    mov w0, w20
    mov w1, w22
    bl _rp_info
    cbz x0, 6f
    mov x25, x0
    bl kept
    mov x26, x0
    mov x1, x0
    mov x0, x25
    bl matches
    cbz w0, 5f
    stp x25, x26, [x24]
    str w22, [x24, #RW_AT]
    add x24, x24, #RW_SIZE
    add w23, w23, #1
5:  add w22, w22, #1
    b 4b
6:  ADR x9, nrows
    str w23, [x9, w20, uxtw #2]
    mov w0, w20
    movi d0, #0
    bl scroll_by
    add w20, w20, #1
    cmp w20, #2
    b.lo 3b
    LEAVE
; held_now() -> w0 1 when every pack there is has its PU already, so that none has to go
held_now:
    ENTER
    mov w20, #0
1:  mov w21, #0
2:  mov w0, w20
    mov w1, w21
    bl _rp_info
    cbz x0, 4f
    ldr x0, [x0, #RI_ID]
    bl idhash
    LDV w9, pu_n
    ADR x10, pus
3:  cbz w9, 8f
    ldr x11, [x10], #PU_SIZE
    sub w9, w9, #1
    cmp x11, x0
    b.ne 3b
    add w21, w21, #1
    b 2b
4:  add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- where things are

; place(w0 side) -> w0 its left edge, w1 height, w2 height of its rows, w3 how far it scrolls, w4 width of a row. Leaf
place:
    ADR x9, _gui
    ldp w10, w1, [x9, #GU_W]
    lsr w10, w10, #1
    add w11, w10, #15
    sub w10, w10, #15+LIST_W
    cmp w0, #0
    ADR x9, nrows
    ldr w2, [x9, w0, uxtw #2]
    csel w0, w10, w11, eq
    sub w1, w1, #LIST_Y+FOOT
    mov w9, #ROW_H
    mul w2, w2, w9
    add w2, w2, #HEAD_H+4
    subs w3, w2, w1
    csel w3, wzr, w3, lt
    cmp w3, #0
    mov w9, #LIST_W-4
    mov w4, #LIST_W-10
    csel w4, w9, w4, eq
    ret
; scroll_by(w0 side, d0 pixels). Within its range
scroll_by:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, pu_scroll
    add x9, x9, w0, uxtw #3
    str x9, [sp, #16]
    bl place
    ldr x9, [sp, #16]
    ldr d1, [x9]
    fadd d0, d0, d1
    scvtf d1, w3
    fminnm d0, d0, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    str d0, [x9]
    ldp x29, x30, [sp], #32
    ret
; scrolled(w0 side) -> w0 whole pixels. Leaf
scrolled:
    ADR x9, pu_scroll
    ldr d0, [x9, w0, uxtw #3]
    fcvtzs w0, d0
    ret
; inside(w0 side) -> w0 1 when the mouse is over that list
inside:
    stp x29, x30, [sp, #-16]!
    bl place
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    sub w11, w11, #LIST_Y
    cmp w10, #LIST_W
    ccmp w11, w1, #2, lo
    cset w0, lo
    ldp x29, x30, [sp], #16
    ret
; hit(w0 side) -> w0 0 the header, 1.. its rows, -1 neither: what the mouse is on. getEntryAtPosition
hit:
    ENTER
    mov w19, w0
    bl inside
    cbz w0, 8f
    mov w0, w19
    bl place
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    sub w10, w10, #2
    cmp w10, w4
    b.hs 8f
    mov w20, w11
    mov w0, w19
    bl scrolled
    add w9, w20, w0
    subs w9, w9, #LIST_Y+2
    b.lt 8f
    cmp w9, #HEAD_H
    mov w0, #0
    b.lo 9f
    sub w9, w9, #HEAD_H
    mov w10, #ROW_H
    udiv w9, w9, w10
    ADR x10, nrows
    ldr w10, [x10, w19, uxtw #2]
    cmp w9, w10
    add w0, w9, #1
    b.lo 9f
8:  mov w0, #-1
9:  LEAVE
; show(w0 side, w1 entry): scrolls until all of it is seen. set_selected, scroll_to
show:
    ENTER
    mov w19, w0
    mov w20, w1
    bl scrolled
    mov w21, w0
    mov w0, w19
    bl place
    mov w22, w1
    mov w9, #ROW_H
    sub w10, w20, #1
    mul w9, w10, w9
    add w9, w9, #HEAD_H
    cmp w20, #0
    csel w9, wzr, w9, eq
    mov w10, #ROW_H
    mov w11, #HEAD_H
    csel w10, w11, w10, eq
    sub w9, w9, w21                 ; its top below that of the first
    tbnz w9, #31, 1f
    add w10, w10, w9
    add w10, w10, #4
    subs w9, w10, w22
    b.le 9f
1:  scvtf d0, w9
    mov w0, w19
    bl scroll_by
9:  LEAVE
; find(w0 side, x1 hash) -> w0 its entry, or -1. Leaf
find:
    ADR x9, nrows
    ldr w9, [x9, w0, uxtw #2]
    ADR x10, rows
    mov w11, #MAXROW*RW_SIZE
    umaddl x10, w0, w11, x10
    mov w0, #0
1:  cmp w0, w9
    b.hs 2f
    ldr x11, [x10, #RW_PU]
    ldr x11, [x11, #PU_HASH]
    add x10, x10, #RW_SIZE
    add w0, w0, #1
    cmp x11, x1
    b.ne 1b
    ret
2:  mov w0, #-1
    ret
; light(w0 side, x1 hash, w2 1 = white): that row is the lit one
light:
    ENTER
    mov w19, w0
    ADR x9, pu_sel
    str x1, [x9, w0, uxtw #3]
    ADR x9, pu_foc
    str w2, [x9, w0, uxtw #2]
    eor w10, w0, #1
    str wzr, [x9, w10, uxtw #2]
    cmp x1, #HEAD
    mov w1, #0
    b.eq 1f
    ADR x9, pu_sel
    ldr x1, [x9, w0, uxtw #3]
    bl find
    tbnz w0, #31, 9f
    mov w1, w0
1:  mov w0, w19
    bl show
9:  LEAVE

; ---------------------------------------------------------------- the mouse

wheel:                                      ; s0 lines. mouseScrolled
    ENTER
    fmov s1, #-18.0
    fmul s0, s0, s1
    fcvt d8, s0
    bl view
    mov w19, #0
1:  mov w0, w19
    bl inside
    cbz w0, 2f
    mov w0, w19
    fmov d0, d8
    bl scroll_by
    b 9f
2:  add w19, w19, #1
    cmp w19, #2
    b.lo 1b
9:  LEAVE

; dragged(): once a frame, what is held follows the mouse. mouseDragged
dragged:
    ENTER
    LDV w19, pu_held
    cbz w19, 9f
    sub w19, w19, #1
    ADR x9, _gui
    ldr w20, [x9, #GU_MY]
    LDV w21, pu_last
    cmp w20, w21
    b.eq 9f
    STV w20, pu_last
    mov w0, w19
    bl place
    mov w22, w1
    mov w23, w3
    sub w9, w20, #LIST_Y
    scvtf d0, w3                    ; past its end: all the way
    cmp w9, w1
    b.gt 1f
    fneg d0, d0
    tbnz w9, #31, 1f
    mov w0, w1
    mov w1, w2
    bl _gui_bar
    cbz w0, 9f
    sub w9, w22, w0
    scvtf d1, w9
    cmp w23, #1
    csinc w9, w23, wzr, gt
    scvtf d0, w9
    fdiv d0, d0, d1
    fmov d1, #1.0
    fmaxnm d0, d0, d1
    sub w9, w20, w21
    scvtf d1, w9
    fmul d0, d0, d1
1:  mov w0, w19
    bl scroll_by
9:  LEAVE

; down(): the left button, on no widget. PackScreen::click
down:
    ENTER
    bl view
    mov w19, #0
1:  mov w0, w19
    bl inside
    cbnz w0, 2f
    add w19, w19, #1
    cmp w19, #2
    b.lo 1b
    LEAVE
2:  mov w0, w19
    bl place
    cbz w3, 3f
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    sub w10, w10, #LIST_W-6
    cmp w10, #6
    b.hi 3f
    add w9, w19, #1
    STV w9, pu_held
    STV w11, pu_last
    eor w9, w19, #1
    ADR x10, pu_foc
    str wzr, [x10, w9, uxtw #2]
    LEAVE
3:  mov w0, w19
    bl hit
    tbnz w0, #31, 9f
    mov x1, #HEAD
    cbz w0, 8f
    sub w9, w0, #1
    ADR x20, rows
    mov w10, #MAXROW*RW_SIZE
    umaddl x20, w19, w10, x20
    mov w10, #RW_SIZE
    umaddl x20, w9, w10, x20
    sub w1, w0, #1
    mov w10, #ROW_H
    mul w21, w1, w10
    mov w0, w19
    bl scrolled
    sub w21, w21, w0
    add w21, w21, #LIST_Y+HEAD_H+4  ; the picture's top
    mov w0, w19
    bl place
    add w22, w0, #4                 ; and left
    mov x0, x20
    mov w1, w19
    mov w2, w22
    mov w3, w21
    bl arrows
    mov w23, w0
    ldr x24, [x20, #RW_PU]
    ldr x24, [x24, #PU_HASH]
    ldr w0, [x20, #RW_AT]
    tbnz w23, #4, 4f
    tbnz w23, #5, 5f
    mov w1, #-1
    tbnz w23, #6, 6f
    mov w1, #1
    tbnz w23, #7, 6f
    mov x1, x24                     ; nothing to press: it is lit
8:  mov w0, w19
    mov w2, #1
    bl light
9:  LEAVE
4:  ldr x9, [x20, #RW_INFO]         ; select
    ldr w9, [x9, #RI_COMPAT]
    cbnz w9, 41f
    bl _rp_select
    b 51f
41: STV x24, pu_want                ; handlePackSelection
    mov w20, w9
    mov w0, #0
    mov x1, x24
    mov w2, #1
    bl light
    mov w0, w20
    ADR x1, confirms
    bl reason
    mov x19, x0
    TR x0, "pack.incompatible.confirm.title"
    mov x1, x19
    ADR x2, agreed
    bl _ui_confirm
    LEAVE
5:  bl _rp_unselect
51: ADR x9, pu_sel
    stp xzr, xzr, [x9]
    bl view
    eor w0, w19, #1                 ; it is lit over there, but the keys stay with the list that was clicked
    mov x1, x24
    mov w2, #0
    bl light
    b 9b
6:  bl _rp_move
    bl view
    mov w0, #1
    mov x1, x24
    mov w2, #1
    bl light
    b 9b

; agreed(w0 0 = yes): the player takes a pack that was made for another version
agreed:
    ENTER
    cbnz w0, 9f
    mov w19, #0
1:  mov w0, #0
    mov w1, w19
    bl _rp_info
    cbz x0, 9f
    ldr x0, [x0, #RI_ID]
    bl idhash
    LDV x20, pu_want
    cmp x0, x20
    b.eq 2f
    add w19, w19, #1
    b 1b
2:  mov w0, w19
    bl _rp_select
    ADR x9, pu_sel
    stp xzr, xzr, [x9]
    bl view
    mov w0, #1
    mov x1, x20
    mov w2, #1
    bl light
9:  LEAVE

; arrows(RW*, w1 side, w2 x, w3 y of its picture) -> w0 1 select, 2 unselect, 4 up, 8 down can be done, and the same
; times 16 for the one the mouse is on. SelectionModel::can_*, PackEntry.mouseClicked
arrows:
    ENTER
    ldr x19, [x0, #RW_INFO]
    ldr w20, [x0, #RW_AT]
    ldr w21, [x19, #RI_FLAGS]
    ADR x9, _gui
    ldp w22, w23, [x9, #GU_MX]
    sub w22, w22, w2
    sub w23, w23, w3
    cmp w22, #31
    ccmp w23, #31, #2, ls
    mov w9, #-1                     ; not on it at all
    csel w22, w22, w9, ls
    csel w23, w23, w9, ls
    mov w24, #0
    and w9, w21, #RIF_REQUIRED|RIF_FIXED
    cmp w9, #RIF_REQUIRED|RIF_FIXED
    b.eq 9f
    cbnz w1, 1f
    mov w24, #1
    tbnz w22, #31, 9f
    mov w24, #0x11
    b 9f
1:  tbnz w21, #0, 2f
    mov w24, #2
    cmp w22, #16
    b.hs 2f
    mov w24, #0x22
2:  tbnz w21, #1, 9f
    cbz w20, 3f
    mov w0, #1
    sub w1, w20, #1
    bl _rp_info
    cbz x0, 3f
    ldr w9, [x0, #RI_FLAGS]
    tbnz w9, #1, 3f
    orr w24, w24, #4
    tbnz w22, #31, 3f
    cmp w22, #16
    ccmp w23, #16, #0, hs
    b.hs 3f
    tbz w22, #4, 3f
    orr w24, w24, #0x40
3:  mov w0, #1
    add w1, w20, #1
    bl _rp_info
    cbz x0, 9f
    ldr w9, [x0, #RI_FLAGS]
    tbnz w9, #1, 9f
    orr w24, w24, #8
    tbnz w22, #31, 9f
    tbz w22, #4, 9f
    tbz w23, #4, 9f
    orr w24, w24, #0x80
9:  mov w0, w24
    LEAVE

.section __TEXT,__cstring,cstring_literals
Lc_old: .asciz "pack.incompatible.confirm.old"
Lc_new: .asciz "pack.incompatible.confirm.new"
Lc_unknown: .asciz "pack.incompatible.confirm.unknown"
Lh_old: .asciz "pack.incompatible.old"
Lh_new: .asciz "pack.incompatible.new"
Lh_unknown: .asciz "pack.incompatible.unknown"
.section __DATA,__const
.p2align 3
confirms: .quad Lc_old, Lc_new, Lc_unknown
whys: .quad Lh_old, Lh_new, Lh_unknown
.text
; reason(w0 RIC_*, x1 table) -> cstr
reason:
    sub w0, w0, #1
    cmp w0, #2
    mov w9, #2
    csel w0, w0, w9, ls
    ldr x0, [x1, w0, uxtw #3]
    b _gui_tr

; ---------------------------------------------------------------- pictures

; picture(RW*, w1 side) -> SR*: its pack.png or misc/unknown_pack
picture:
    ENTER 16
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #RW_PU]
    ldr w9, [x21, #PU_TRIED]
    cbnz w9, 2f
    LDV w9, pu_loads
    cbz w9, 8f
    sub w9, w9, #1
    STV w9, pu_loads
    mov w9, #1
    str w9, [x21, #PU_TRIED]
    str xzr, [sp]
    mov w0, w20
    ldr w1, [x19, #RW_AT]
    mov x2, sp
    add x3, sp, #4
    bl _rp_icon
    cbz x0, 8f
    mov x22, x0
    ldp w23, w24, [sp]
    cbz w23, 1f
    cbz w24, 1f
    mov x0, #ICON*ICON*4
    bl _malloc
    str x0, [x21, #PU_PIX]
    cbz x0, 1f
    mov w9, #0                      ; scale_icon: the nearest texel
11: lsl w10, w9, #1
    add w10, w10, #1
    umull x10, w10, w24
    lsr x10, x10, #8                ; / (2 * ICON)
    umull x10, w10, w23             ; its row
    mov w11, #0
12: lsl w12, w11, #1
    add w12, w12, #1
    umull x12, w12, w23
    add x12, x10, x12, lsr #8
    ldr w12, [x22, x12, lsl #2]
    str w12, [x0], #4
    add w11, w11, #1
    cmp w11, #ICON
    b.lo 12b
    add w9, w9, #1
    cmp w9, #ICON
    b.lo 11b
1:  mov x0, x22
    bl _free
2:  ldr x22, [x21, #PU_PIX]
    cbz x22, 8f
    ldr x23, [x21, #PU_HASH]
    LDV w24, pu_frame
    ADR x9, slots                   ; IconSlots::slot_for
    mov w10, #SLOTS
    mov x25, #0                     ; free, or drawn longest ago
    mov w26, #0
3:  ldr x11, [x9, #IS_HASH]
    cmp x11, x23
    b.eq 7f
    ldr w12, [x9, #IS_FRAME]
    sub w12, w24, w12
    cmp w12, #4                     ; a frame that shows it may still be drawn
    b.lo 4f
    cmp w12, w26
    csel x25, x9, x25, hi
    csel w26, w12, w26, hi
4:  add x9, x9, #IS_SIZE
    subs w10, w10, #1
    b.ne 3b
    cbz x25, 8f
    str xzr, [x25, #IS_HASH]
    ldr w9, [x25, #IS_MADE]
    cbnz w9, 5f
    mov w0, #ICON
    mov w1, #ICON
    mov x2, x25
    bl _gui_blank
    cbz x0, 8f                      ; the atlas is full
    mov w9, #1
    str w9, [x25, #IS_MADE]
    mov x0, x25
    bl _gui_keep
5:  mov x0, x25
    bl _gui_at
    cbz x0, 8f
    mov w9, #ICON
    mov x10, x22
6:  mov x11, x0
    mov w12, #ICON/8
61: ldp q0, q1, [x10], #32
    stp q0, q1, [x11], #32
    subs w12, w12, #1
    b.ne 61b
    add x0, x0, #AT_ROW
    subs w9, w9, #1
    b.ne 6b
    mov x0, x25
    bl _gui_touch
    mov x9, x25
    str x23, [x9, #IS_HASH]
7:  str w24, [x9, #IS_FRAME]
    mov x0, x9
    LEAVE
8:  CSTR x0, "misc/unknown_pack"
    bl _gui_tex
    LEAVE

; ---------------------------------------------------------------- drawing

; head(TL*, w1 pixels): cuts it behind the last character that fits
head:
    ENTER
    mov x19, x0
    cmp w1, #0
    csel w1, wzr, w1, lt
    scvtf s0, w1
    bl _text_at
    cbz x0, 9f
    ldr x9, [x19, #TL_PTR]
1:  cmp x0, x9                      ; back to its first byte
    b.ls 2f
    ldrb w10, [x0]
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.ne 2f
    sub x0, x0, #1
    b 1b
2:  subs x0, x0, x9
    csel x0, xzr, x0, lo
    str w0, [x19, #TL_LEN]
9:  LEAVE
; line(TL*, w1 x, w2 y, w3 color, w4 1 = "..." behind it)
line:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w4, #1
    bl _text_line
    cbz w23, 9f
    mov x0, x19
    bl _text_line_width
    add w1, w20, w0
    CSTR x0, "..."
    mov w2, w21
    mov w3, w22
    mov w4, #1
    bl _text_draw
9:  LEAVE
; dots() -> w0 the width of "..."
dots:
    CSTR x0, "..."
    b _text_width
; name(cstr, w1 x, w2 y, w3 room): one line in white. StringWidget
name:
    ENTER 32
    mov w20, w1
    mov w21, w2
    mov w22, w3
    str x0, [sp, #TL_PTR]
    bl _strlen
    mov w9, #1024
    cmp x0, x9
    csel x0, x0, x9, lo
    str w0, [sp, #TL_LEN]
    str wzr, [sp, #TL_COLOR]
    mov w9, #-1
    str w9, [sp, #TL_FLAGS]
    mov x0, sp
    bl _text_line_width
    mov w23, #0
    cmp w0, w22
    b.le 1f
    mov w23, #1
    bl dots
    sub w1, w22, w0
    mov x0, sp
    bl head
1:  mov x0, sp
    mov w1, w20
    mov w2, w21
    mov w3, #WHITE
    mov w4, w23
    bl line
    LEAVE
; words(cstr, w1 x, w2 y, w3 room, w4 color): two lines. MultiLineLabel
words:
    ENTER 3*TL_SIZE+8
    mov w20, w1
    mov w21, w2
    mov w22, w4
    mov w1, w3
    mov w2, #3
    mov x3, sp
    bl _text_wrap
    mov w23, w0
    mov w24, #0                     ; 1 = there was more
    cmp w0, #3
    b.lo 1f
    mov w23, #2
    mov w24, #1
    bl dots
    mov w25, w0
    add x0, sp, #TL_SIZE
    bl _text_line_width
    sub w1, w0, w25
    add x0, sp, #TL_SIZE
    bl head
1:  mov x19, sp
2:  cbz w23, 9f
    sub w23, w23, #1
    cmp w23, #0
    csel w4, w24, wzr, eq
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl line
    add x19, x19, #TL_SIZE
    add w21, w21, #9
    b 2b
9:  LEAVE

; sprite(cstr name, w1 x, w2 y): 32 by 32
sprite:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    mov w3, #32
    mov w4, #32
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
; ARROW bit, name: in the frame of card
.macro ARROW bit, name
    tbz w26, #\bit, Lar\@
    CSTR x0, "gui/sprites/transferable_list/\name"
    CSTR x9, "gui/sprites/transferable_list/\name\()_highlighted"
    tst w26, #(16 << \bit)
    csel x0, x9, x0, ne
    mov w1, w21
    mov w2, w22
    bl sprite
Lar\@:
.endm

; card(RW*, w1 side, w2 x, w3 y, w4 width of a row, w5 1 = the mouse is on the row or it is lit in white): a pack
card:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldp x25, x27, [x19]             ; RI, PU
    ldr w9, [x25, #RI_COMPAT]
    cbz w9, 1f
    sub w0, w21, #1
    sub w1, w22, #1
    sub w2, w23, #2
    mov w3, #ROW_H-2
    MOV32 w4, 0xff000077            ; -8978432
    bl _gui_fill
1:  mov x0, x19
    mov w1, w20
    bl picture
    mov w1, w21
    mov w2, w22
    mov w3, #32
    mov w4, #32
    mov w5, #-1
    bl _gui_picture
    mov w28, #0                     ; 1 = what is wrong with it stands there
    ldr w9, [x25, #RI_FLAGS]
    and w9, w9, #RIF_REQUIRED|RIF_FIXED
    cmp w9, #RIF_REQUIRED|RIF_FIXED
    ccmp w24, #0, #4, ne
    b.eq 3f
    mov w0, w21
    mov w1, w22
    mov w2, #32
    mov w3, #32
    MOV32 w4, 0xa0909090            ; -1601138544
    bl _gui_fill
    ldr w9, [x25, #RI_COMPAT]
    cmp w9, #0
    cset w28, ne
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl arrows
    mov w26, w0
    ARROW 0, select
    ARROW 1, unselect
    ARROW 2, move_up
    ARROW 3, move_down
3:  sub w23, w23, #LIST_W-4-157     ; 157, 6 less beside a scrollbar
    ldr x0, [x27, #PU_TITLE]
    cbz w28, 4f
    TR x0, "pack.incompatible"
4:  add w1, w21, #34
    add w2, w22, #1
    mov w3, w23
    bl name
    MOV32 w24, GRAY
    cbz w28, 5f
    ldr w0, [x25, #RI_COMPAT]
    ADR x1, whys
    bl reason
    b 8f
5:  ldr w9, [x25, #RI_FLAGS]        ; PackSource.decorate
    CSTR x0, "pack.source.server"
    tbnz w9, #2, 6f
    CSTR x0, "pack.source.builtin"
    tbnz w9, #3, 6f
    MOV32 w24, DARK
    ldr x0, [x27, #PU_DESC]
    b 8f
6:  bl _gui_tr
    ldr x9, [x27, #PU_DESC]
    stp x9, x0, [sp]
    TR x2, "pack.nameAndSource"
    ADR x0, pu_buf
    mov x1, #4096
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    ADR x0, pu_buf
8:  add w1, w21, #34
    add w2, w22, #12
    mov w3, w23
    mov w4, w24
    bl words
    LEAVE

; list(w0 side). PackScreen::draw_list
list:
    ENTER 32
    mov w19, w0
    bl hit
    str w0, [sp, #16]
    mov w0, w19
    bl scrolled
    mov w26, w0
    mov w0, w19
    bl place
    mov w20, w0                     ; left edge
    mov w21, w1                     ; height
    stp w2, w3, [sp, #20]
    mov w22, w4                     ; width of a row
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    and w9, w9, #UF_WORLD
    str w9, [sp, #28]
    bl _gui_push
    mov w0, w20
    mov w1, #LIST_Y
    mov w2, #LIST_W
    mov w3, w21
    bl _gui_clip
    CSTR x0, "gui/menu_list_background"
    CSTR x9, "gui/inworld_menu_list_background"
    ldr w10, [sp, #28]
    cmp w10, #0
    csel x0, x9, x0, ne
    bl _gui_tex
    add w9, w20, #LIST_W            ; it moves with the rows
    and w9, w9, #31
    add w10, w21, #LIST_Y
    add w10, w10, w26
    and w10, w10, #31
    sub w1, w20, w9
    mov w2, #LIST_Y
    sub w2, w2, w10
    add w3, w9, #LIST_W
    add w4, w21, w10
    mov w5, #32
    mov w6, #32
    mov w7, #-1
    bl _gui_tile
    mov w23, #0                     ; entry
    mov w24, #LIST_Y+2              ; its top
    sub w24, w24, w26
    ADR x25, rows
    mov w9, #MAXROW*RW_SIZE
    umaddl x25, w19, w9, x25
    add w26, w21, #LIST_Y           ; the lower edge
1:  ADR x9, nrows
    ldr w9, [x9, w19, uxtw #2]
    cmp w23, w9
    b.hi 7f
    cmp w23, #0
    mov w27, #ROW_H
    mov w9, #HEAD_H
    csel w27, w9, w27, eq
    cmp w24, w26
    b.gt 7f
    add w9, w24, w27
    cmp w9, #LIST_Y
    b.lt 6f
    mov x10, #HEAD                  ; is it the lit one
    cbz w23, 2f
    ldr x10, [x25, #RW_PU]
    ldr x10, [x10, #PU_HASH]
2:  ADR x9, pu_sel
    ldr x9, [x9, w19, uxtw #3]
    ADR x11, pu_foc
    ldr w11, [x11, w19, uxtw #2]
    ldr w12, [sp, #16]
    cmp x9, x10
    cset w13, eq
    and w11, w11, w13               ; and white
    cmp w12, w23
    cset w12, eq
    orr w28, w11, w12               ; shows its arrows
    orr w13, w13, w12
    cbz w13, 3f
    MOV32 w4, DARK
    cmp w11, #0
    csinv w4, w4, wzr, eq
    add w0, w20, #2
    mov w1, w24
    mov w2, w22
    mov w3, w27
    bl _gui_fill
    add w0, w20, #3
    add w1, w24, #1
    sub w2, w22, #2
    sub w3, w27, #2
    mov w4, #0xff000000
    bl _gui_fill
3:  cbnz w23, 5f
    TR x9, "pack.available.title"
    cbz w19, 4f
    TR x9, "pack.selected.title"
4:  mov x0, x9
    add w1, w20, #2
    add w1, w1, w22, lsr #1
    add w2, w24, #2
    mov w3, #WHITE
    mov w4, #1|2|8
    bl _text_center
    b 6f
5:  mov x0, x25
    mov w1, w19
    add w2, w20, #4
    add w3, w24, #2
    mov w4, w22
    mov w5, w28
    bl card
6:  cbz w23, 61f
    add x25, x25, #RW_SIZE
61: add w23, w23, #1
    add w24, w24, w27
    b 1b
7:  bl _gui_pop
    CSTR x0, "gui/header_separator"
    CSTR x9, "gui/inworld_header_separator"
    mov w1, #LIST_Y-2
    bl 8f
    CSTR x0, "gui/footer_separator"
    CSTR x9, "gui/inworld_footer_separator"
    mov w1, w26
    bl 8f
    add w0, w20, #LIST_W-6
    mov w1, #LIST_Y
    mov w2, w26
    ldr w3, [sp, #20]
    ldr w9, [sp, #24]
    cbz w9, 71f
    str w3, [sp]
    mov w0, w19
    bl scrolled
    mov w4, w0
    ldr w3, [sp]
    add w0, w20, #LIST_W-6
    mov w1, #LIST_Y
    mov w2, w26
    bl _gui_scrollbar
71: LEAVE
8:  stp x29, x30, [sp, #-32]!       ; a line over or under the list
    str w1, [sp, #16]
    ldr w10, [sp, #32+28]
    cmp w10, #0
    csel x0, x9, x0, ne
    bl _gui_tex
    mov w1, w20
    ldr w2, [sp, #16]
    mov w3, #LIST_W
    mov w4, #2
    mov w5, #32
    mov w6, #2
    mov w7, #-1
    bl _gui_tile
    ldp x29, x30, [sp], #32
    ret

; back(w2 the widget with the focus or -1): under the field and the buttons
back:
    ENTER
    cmn w2, #1
    b.eq 1f
    STV xzr, pu_foc
1:  LDV w9, pu_frame
    add w9, w9, #1
    STV w9, pu_frame
    mov w9, #LOADS
    STV w9, pu_loads
    bl look
    bl view
    bl dragged
    mov w0, #0
    bl list
    mov w0, #1
    bl list
    LEAVE

; cover(): over everything while packs are read, and until it has faded. draw_bar, stock_style: black, without a picture
cover:
    ENTER
    ADR x9, _gui
    ldr x19, [x9, #GU_NOW]
    ldp w20, w21, [x9, #GU_W]
    bl _rl_state
    mov w22, w0
    LDV x23, co_at
    mov w24, #255
    cbz w0, 1f
    STV x19, co_at
    cbnz x23, 2f
    STV wzr, co_bar                 ; it begins
    STV x19, co_step
    b 2f
1:  cbz x23, 9f
    subs x9, x19, x23
    MOV32 w10, FADE_NS
    csel x9, x9, xzr, hs
    subs x9, x10, x9
    b.ls 8f
    mov w11, #255
    mul x9, x9, x11
    udiv x24, x9, x10
2:  LDV x9, co_step
    STV x19, co_step
    subs x9, x19, x9
    csel x9, x9, xzr, hs
    ucvtf s1, x9
    MOV32 w9, 50000000              ; ticks
    ucvtf s2, w9
    fdiv s1, s1, s2
    fmov s2, #7.0
    fcmp s1, s2
    fmov s2, #0.5
    fcsel s1, s2, s1, gt
    MOV32 w9, 0x3f59999a            ; 0.85
    fmov s0, w9
    bl _powf
    fmov s1, #1.0
    fsub s0, s1, s0
    MOV32 w9, 0x3dcccccd            ; 0.1: nobody says how far it is
    fmov s2, w9
    cmp w22, #0
    ccmp w22, #RL_WAIT, #4, ne
    fcsel s1, s1, s2, eq
    LDV s3, co_bar
    fsub s1, s1, s3
    fmadd s8, s0, s1, s3
    STV s8, co_bar
    lsl w25, w24, #24
    mov w0, #0
    mov w1, #0
    mov w2, w20
    mov w3, w21
    mov w4, w25
    bl _gui_fill
    orr w25, w25, #0xffffff
    ; logo_layout: twice a quarter of the smaller of h and 3/4 w, to each side
    add w9, w20, w20, lsl #1
    lsr w9, w9, #2
    cmp w9, w21
    csel w9, w9, w21, lo
    lsr w26, w9, #1
    ucvtf d0, w21
    MOV64 x9, 0x3feaa3d70a3d70a4    ; 0.8325
    fmov d1, x9
    fmul d0, d0, d1
    fcvtzs w27, d0
    sub w27, w27, #5                ; its top
    lsr w23, w20, #1
    sub w23, w23, w26               ; its left edge
    lsl w26, w26, #1                ; its width
    sub w9, w26, #2
    scvtf s0, w9
    fmul s0, s0, s8
    fcvtps w9, s0
    subs w2, w9, #2
    b.le 3f
    add w0, w23, #2
    add w1, w27, #2
    mov w3, #6
    mov w4, w25
    bl _gui_fill
3:  add w0, w23, #1
    mov w1, w27
    sub w2, w26, #2
    mov w3, #1
    mov w4, w25
    bl _gui_fill
    add w0, w23, #1
    add w1, w27, #9
    sub w2, w26, #2
    mov w3, #1
    mov w4, w25
    bl _gui_fill
    mov w0, w23
    mov w1, w27
    mov w2, #1
    mov w3, #10
    mov w4, w25
    bl _gui_fill
    add w0, w23, w26
    sub w0, w0, #1
    mov w1, w27
    mov w2, #1
    mov w3, #10
    mov w4, w25
    bl _gui_fill
    b 9f
8:  STV xzr, co_at
9:  LEAVE
