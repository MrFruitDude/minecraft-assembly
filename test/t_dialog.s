; Test of dialog.s: the cases of Horizon's own tests, then the dialogs of test/dialog_ref.py: what was read, where everything goes, what
; every button does, into build/t_dialog/out.txt for that script to compare.
;   uv run --no-project --with numpy python3 test/dialog_ref.py make
;   tools/t.sh dialog gui text assets font json pack item options nbt snbt rng gfx netbuf score entity entsave jmath entname ../test/stub_piston ../test/stub_gui ../test/stub_level
;   uv run --no-project --with numpy python3 test/dialog_ref.py
; Needs the player's install and build/pack/26.4.1.pack (SKIP without), and build/t_gui/widths.bin for the script.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "dialog.inc"
.include "../../test/save_path.inc"
.set NV_TYPE, 16
.set NV_SIZE, 48
.set LK_CLICK, 4
.set LK_CTEXT, 24
.set LX_TAG, 8
.set LX_TAGLEN, 16
.set CASE_VALS, 12
.set CASE_TAG, 12 + 6*40
.globl _link_extra
.zerofill __DATA,__common,_link_extra,24,3
.zerofill __DATA,__bss,Lw,64,3
.zerofill __DATA,__bss,Llk,32,3
.zerofill __DATA,__bss,Lregs,2*NV_SIZE,3
.zerofill __DATA,__bss,Lout,8,3
.zerofill __DATA,__bss,Lflen,8,3
.zerofill __DATA,__bss,Ltext,20000,3
.section __DATA,__const
.p2align 2
Lids: .long 1, 0
.text
.p2align 2
FN _phys_collide
    brk #1
FN _vit_attr
    movi d0, #0
    ret
FN _save_dat_read
    mov x0, #0
    ret
FN _save_dat_write
    mov w0, #0
    ret
; the server's registry: "one" and "two", and the tag "reg" with both, the second first
FN _net_reg
    ADR x0, Lregs
    ret
FN _net_reg_index
    ENTER
    mov x19, x1
    mov x0, x19
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x19, #10
    cmp w0, #0
    csel x19, x9, x19, eq
    mov x0, x19
    CSTR x1, "one"
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "two"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    csinv w0, w0, wzr, eq
9:  LEAVE
FN _net_reg_entry
    cmp w1, #2                      ; and three that the server left to the client's own data
    b.lo 1f
    ADR x9, Lleft
    sub w1, w1, #2
    ldr x0, [x9, w1, uxtw #3]
    mov w1, #0
    ret
1:  ADR x9, Lregs
    mov w10, #NV_SIZE
    umaddl x9, w1, w10, x9
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x2]
    str q2, [x2, #32]
    mov w1, #1
    ret
FN _net_tag
    mov x9, x2
    mov w10, #2
    str w10, [x9]
    ADR x0, Lids
    ret

.section __TEXT,__cstring,cstring_literals
Lleft0: .asciz "minecraft:quick_actions"
Lleft1: .asciz "minecraft:no_such_dialog"
Lleft2: .asciz "minecraft:quick actions"
.section __DATA,__const
.p2align 3
Lleft: .quad Lleft0, Lleft1, Lleft2, 0
.text
; ---------------------------------------------------------------- Horizon's own cases
; DLG "snbt": x19 = the dialog, or 0
.macro DLG s
    ADR x0, Lw
    str xzr, [x0, #8]
    CSTR x0, "\s"
    ADR x1, Lw
    bl _snbt_compound
    CHECK "\s", #1
    ADR x9, Lw
    ldp x0, x1, [x9]
    add x0, x0, #2                  ; type and empty name: the type goes over the name's second byte
    mov w10, #10
    strb w10, [x0]
    sub x1, x1, #2
    CKCALL _dlg_parse_tag
    mov x19, x0
.endm
.macro DONE
    mov x0, x19
    CKCALL _dlg_free
.endm
.macro NONE
    cmp x19, #0
    cset w0, eq
    CHECK "  is none", #0
    DONE
.endm
.macro IS reg, off, v
    ldr w9, [\reg, #\off]
    MOV32 w10, \v
    cmp w9, w10
    cset w0, eq
    CHECK "  \off \v", x9
.endm
.macro SAYS reg, v                  ; a cstr
    mov x0, \reg
    CSTR x1, "\v"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "  says \v", #0
.endm
; CLICK n, w0 there: the n-th button's click into Llk
.macro CLICK n, there
    mov x0, x19
    ldr x1, [x19, #DG_BTN]
    add x1, x1, #\n*DB_SIZE
    ADR x2, Llk
    CKCALL _dlg_click
    cmp w0, #\there
    cset w0, eq
    CHECK "  click \n: \there", #0
.endm
; SCALE bits of the slider, bits of the number
.macro SCALE at, v
    ldr x0, [x19, #DG_IN]
    MOV32 w9, \at
    str w9, [x0, #DI_VAL]
    CKCALL _dlg_scaled
    fmov w9, s0
    MOV32 w10, \v
    cmp w9, w10
    cset w0, eq
    CHECK "  \at gives \v", x9
.endm
.macro NUMBER bits, v
    MOV32 w9, \bits
    fmov s0, w9
    ADR x0, Ltext
    CKCALL _dlg_number
    ADR x20, Ltext
    SAYS x20, "\v"
.endm

own:
    ENTER
    DLG "{type:'minecraft:multi_action',title:'Register',can_close_with_escape:0b,after_action:'wait_for_response',body:{type:'minecraft:plain_message',contents:'Choose a password'},inputs:[{type:'minecraft:text',key:'password',label:'Password'}],actions:[{label:'Register',action:{type:'minecraft:dynamic/custom',id:'authme:prejoin-register/submit'}},{label:'Cancel',action:{type:'minecraft:dynamic/run_command',template:'say $(password) $(missing)!'}}]}"
    ldr x20, [x19, #DG_TITLE]
    ldr x20, [x20, #CT_TEXT]
    SAYS x20, "Register"
    IS x19, DG_ESC, 0
    IS x19, DG_PAUSE, 1
    IS x19, DG_AFTER, DGA_WAIT
    IS x19, DG_NBODY, 1
    IS x19, DG_NLIST, 2
    IS x19, DG_NBTN, 2
    IS x19, DG_COLS, 2
    ldr x20, [x19, #DG_BODY]
    IS x20, DY_TWIDTH, 200
    ldr x20, [x19, #DG_BTN]
    IS x20, DB_WIDTH, 150
    ldr x20, [x19, #DG_IN]
    IS x20, DI_MAX, 32
    IS x20, DI_WIDTH, 200
    ldr x20, [x20, #DI_KEY]
    SAYS x20, "password"
    mov x0, x19
    CKCALL _dlg_cancel
    cmp x0, #0
    cset w0, eq
    CHECK "  Escape has no action", #0
    ldr x9, [x19, #DG_IN]
    ldr x0, [x9, #DI_TEXT]
    CSTR x1, "p\"w"
    bl _strcpy
    CLICK 0, 1
    ADR x20, Llk
    IS x20, LK_CLICK, 7
    ldr x20, [x20, #LK_CTEXT]
    SAYS x20, "authme:prejoin-register/submit"
    ADR x20, _link_extra
    IS x20, LX_TAGLEN, 18           ; a, 8, 0 8 password, 0 3 p"w, 0
    CLICK 1, 1
    ADR x20, Llk
    IS x20, LK_CLICK, 2
    ldr x20, [x20, #LK_CTEXT]
    SAYS x20, "say p\\\"w !"
    DONE
    DLG "{type:'minecraft:server_links',title:'Links',columns:0}"
    NONE
    DLG "{type:'minecraft:server_links',title:'Links',columns:-1}"
    NONE
    DLG "{type:'minecraft:server_links',title:'Links',columns:3}"
    IS x19, DG_COLS, 3
    IS x19, DG_KIND, DGK_LINKS
    DONE
    DLG "{type:'notice',title:'Hi'}"
    IS x19, DG_NBTN, 1
    ldr x20, [x19, #DG_BTN]
    ldr x20, [x20, #DB_LABEL]
    ldr x20, [x20, #CT_TEXT]
    SAYS x20, "Ok"
    CLICK 0, 0
    DONE
    DLG "{type:'notice'}"
    NONE
    DLG "{type:'x',title:'Hi'}"
    NONE
    DLG "{type:'notice',title:'n',inputs:[{type:'number_range',key:'n',label:'n',start:0f,end:10f,initial:4f,step:3f}]}"
    ldr x20, [x19, #DG_IN]
    IS x20, DI_VAL, 0x3ecccccd      ; 0.4
    SCALE 0x3f1eb852, 0x40e00000    ; 0.62: 7
    SCALE 0x3f800000, 0x41200000    ; 1: 10
    ldr x20, [x19, #DG_IN]
    fmov s0, #4.0
    str s0, [x20, #DI_STEP]
    SCALE 0x3f800000, 0x41000000    ; 12 is out of range: 8
    SCALE 0, 0
    DONE
    NUMBER 0, "0"
    NUMBER 0x40200000, "2.5"
    NUMBER 0xc0400000, "-3"
    NUMBER 0x4f000000, "2147483647"
    NUMBER 0x3a83126f, "0.001"
    LEAVE

; ---------------------------------------------------------------- the script's
; OUT "format", up to three values
.macro OUT f, a, b, c
    sub sp, sp, #32
.ifnb \c
    str \c, [sp, #16]
.endif
.ifnb \b
    str \b, [sp, #8]
.endif
.ifnb \a
    str \a, [sp]
.endif
    adrp x9, Lout@PAGE
    ldr x0, [x9, Lout@PAGEOFF]
    CSTR x1, "\f"
    bl _fprintf
    add sp, sp, #32
.endm
; hex(x0 bytes, x1 how many), after a space and an x
hex:
    ENTER
    mov x19, x0
    mov x20, x1
    OUT " x"
1:  cbz x20, 9f
    ldrb w21, [x19], #1
    OUT "%02lx", x21
    sub x20, x20, #1
    b 1b
9:  LEAVE
hexs:
    ENTER
    mov x19, x0
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl hex
    LEAVE
; numbers(x0 i32*, w1 how many)
numbers:
    ENTER
    mov x19, x0
    mov w20, w1
1:  cbz w20, 9f
    ldrsw x21, [x19], #4
    OUT " %ld", x21
    sub w20, w20, #1
    b 1b
9:  LEAVE
; messages(x0 DG*)
messages:
    ENTER
    ldr w20, [x0, #DG_NIN]
    ldr x21, [x0, #DG_IN]
1:  cbz w20, 9f
    ldr w9, [x21, #DI_KIND]
    cmp w9, #DIK_OPTION
    b.lo 2f
    OUT "V"
    mov x0, x21
    ADR x1, Ltext
    mov x2, #20000
    CKCALL _dlg_message
    ADR x0, Ltext
    bl hexs
    OUT "\n"
2:  add x21, x21, #DI_SIZE
    sub w20, w20, #1
    b 1b
9:  LEAVE

; one(x0 case) -> x0 the next
one:
    ENTER
    mov x19, x0
    OUT "case\n"
    add x0, x19, #CASE_TAG
    ldr w1, [x19, #8]
    CKCALL _dlg_parse_tag
    cbnz x0, 1f
    OUT "none\n"
    b 90f
1:  mov x20, x0
    CKCALL _dlg_resolve
    mov w22, #2                     ; twice, the second time from the start: nothing may be left of the first
10: mov x0, x20
    ldp w1, w2, [x19]
    cmp w22, #2
    b.ne 11f
    add w1, w1, #77
11: CKCALL _dlg_layout
    subs w22, w22, #1
    b.ne 10b
    OUT "D"
    add x0, x20, #DG_KIND
    mov w1, #4
    bl numbers
    OUT "\nL"
    add x0, x20, #DG_TX
    mov w1, #9
    bl numbers
    add x0, x20, #DG_NBODYPART
    mov w1, #1
    bl numbers
    OUT "\n"
    ldr w21, [x20, #DG_NPART]
    ldr x22, [x20, #DG_PARTS]
2:  cbz w21, 3f
    OUT "P"
    mov x0, x22
    mov w1, #6
    bl numbers
    ldr x9, [x22, #DP_LINE]
    mov x0, #0
    mov w1, #0
    cbz x9, 21f
    ldr x0, [x9]
    ldr w1, [x9, #8]
21: bl hex
    OUT "\n"
    add x22, x22, #DP_SIZE
    sub w21, w21, #1
    b 2b
3:  mov x0, x20
    bl messages
    ldr w21, [x20, #DG_NIN]         ; other values
    ldr x22, [x20, #DG_IN]
    add x23, x19, #CASE_VALS
4:  cbz w21, 5f
    ldr w9, [x22, #DI_KIND]
    ldr w10, [x23]
    cbz w9, 41f
    cmp w9, #DIK_NUMBER
    b.ne 42f
    ldr w10, [x23, #4]
42: cmp w9, #DIK_OPTION
    b.ne 43f
    ldr w11, [x22, #DI_NOPT]
    udiv w12, w10, w11
    msub w10, w12, w11, w10
43: str w10, [x22, #DI_VAL]
    b 44f
41: ldr w9, [x22, #DI_MAX]
    cmp w9, #32
    b.lo 44f
    ldr x0, [x22, #DI_TEXT]
    add x1, x23, #8
    bl _strcpy
44: add x22, x22, #DI_SIZE
    add x23, x23, #40
    sub w21, w21, #1
    b 4b
5:  mov x0, x20
    bl messages
    mov x0, x20
    CKCALL _dlg_cancel
    mov x21, #-1
    cbz x0, 51f
    ldr x9, [x20, #DG_BTN]
    sub x0, x0, x9
    mov x9, #DB_SIZE
    udiv x21, x0, x9
51: OUT "E %ld\n", x21
    ldr w21, [x20, #DG_NBTN]
    ldr x22, [x20, #DG_BTN]
6:  cbz w21, 8f
    ldrsw x23, [x22, #DB_WIDTH]
    OUT "C %ld", x23
    ldr x9, [x22, #DB_LABEL]
    ldr x0, [x9, #CT_TEXT]
    bl hexs
    mov x0, x20
    mov x1, x22
    ADR x2, Llk
    CKCALL _dlg_click
    ADR x24, Llk
    ldr w23, [x24, #LK_CLICK]
    OUT " %ld", x23
    ldr x0, [x24, #LK_CTEXT]
    CSTR x9, ""
    cmp x0, #0
    csel x0, x9, x0, eq
    bl hexs
    ADR x24, _link_extra
    ldr x0, [x24, #LX_TAG]
    ldr w1, [x24, #LX_TAGLEN]
    bl hex
    OUT "\n"
    add x22, x22, #DB_SIZE
    sub w21, w21, #1
    b 6b
8:  mov x0, x20
    CKCALL _dlg_free
90: ldr w0, [x19, #8]
    add x0, x0, x19
    add x0, x0, #CASE_TAG
    LEAVE

; left_out(): known_packs.rs fill_known_entries
left_out:
    ENTER NV_SIZE
    mov w20, #2                     ; asked twice: the second time it is remembered
1:  ADR x0, Lregs
    mov w1, #2
    mov x2, sp
    CKCALL _dlg_at
    mov w0, w1
    CHECK "the game's own dialog", x20
    mov x0, sp
    CKCALL _dlg_parse
    mov x19, x0
    cbz x19, 2f
    IS x19, DG_KIND, DGK_LIST
    ldr x9, [x19, #DG_TITLE]
    ldr x0, [x9, #CT_TEXT]
    bl _strlen
    cmp w0, #3
    cset w0, hi
    CHECK "  with a title", #0
2:  DONE
    subs w20, w20, #1
    b.ne 1b
    mov w20, #3
3:  ADR x0, Lregs
    mov w1, w20
    mov x2, sp
    CKCALL _dlg_at
    cmp w1, #0
    cset w0, eq
    CHECK "one that is not there", x20
    add w20, w20, #1
    cmp w20, #6
    b.ne 3b
    ; in a world of one's own there is no server's registry
.irp id, "quick_actions", "minecraft:server_links"
    mov x0, #0
    CSTR x1, "\id"
    mov x2, sp
    CKCALL _dlg_entry
    CHECK "of the game itself, without a server", #0
.endr
.irp id, "nope:nothing", "nothing", "", "../x", "Quick", ":"
    mov x0, #0
    CSTR x1, "\id"
    mov x2, sp
    CKCALL _dlg_entry
    cmp w0, #0
    cset w0, eq
    CHECK "not there, without a server", #0
.endr
    LEAVE

; the server's links. server_links.rs link_label, valid_untrusted_uri, bug_report_link
.section __TEXT,__const
.macro URL text
    .byte 98f - 97f
97: .ascii "\text"
98:
.endm
Llinks:
    .byte 1, 3                      ; status
    URL "https://a.example/x?y=1"
    .byte 0, 8, 0, 4                ; a text of the server's own
    .ascii "Shop"
    URL "HTTP://b.example"
    .byte 1, 0                      ; cannot be opened: another scheme, a space, no scheme, a control character of two bytes
    URL "file:///etc/hosts"
    .byte 1, 0
    URL "https://c.example/a b"
    .byte 1, 0
    URL "c.example"
    .byte 1, 0
    URL "https://c.example/\302\205"
    .byte 1, 0x63                   ; an unknown number: report_bug
    URL "http:d"
Llinks_end:
Llabels: .asciz "Shop"
.text
links:
    ENTER NV_SIZE
    mov w0, #7
    ADR x1, Llinks
    mov x2, #Llinks_end - Llinks
    CKCALL _dlg_links
    CKCALL _dlg_nlinks
    cmp w0, #3
    cset w0, eq
    CHECK "links that may be opened", #0
    mov w20, #0                     ; with them, then cut off in the third, then without
1:  mov x0, #0
    CSTR x1, "server_links"
    mov x2, sp
    CKCALL _dlg_entry
    CHECK "the dialog of links", x20
    mov x0, sp
    CKCALL _dlg_parse
    mov x19, x0
    CHECK "  is read", x20
    cbz x19, 9f
    mov x0, x19
    CKCALL _dlg_resolve
    ldr w21, [x19, #DG_NLIST]
    ldr w22, [x19, #DG_NBTN]
    mov w9, #3
    mov w10, #2
    cmp w20, #1
    csel w9, w9, w10, lo
    csel w9, w9, wzr, ls
    cmp w21, w9
    cset w0, eq
    CHECK "  its buttons", x20
    add w9, w9, #1
    cmp w22, w9
    cset w0, eq
    CHECK "  and the one below", x20
    cbz w21, 2f
    ldr x23, [x19, #DG_BTN]
    ldr x0, [x23, #DB_TEXT]
    CSTR x1, "https://a.example/x?y=1"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "  the first leads there", x20
    ldp w9, w10, [x23, #DB_WIDTH]
    cmp w10, #1                     ; LKC_URL
    mov w10, #310
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "  as wide as the file says", x20
    ldr x0, [x23, #DB_LABEL]
    ldr x0, [x0, #CT_TEXT]
    ldrb w0, [x0]
    cmp w0, #'k'                    ; its key would begin with it
    cset w0, ne
    CHECK "  a known one has its name", x20
    ldr x0, [x23, #DB_SIZE + DB_LABEL]
    ldr x0, [x0, #CT_TEXT]
    ADR x1, Llabels
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "  the other one its own", x20
    ldr w9, [x19, #DG_KIND]
    cmp w9, #DGK_LIST
    cset w0, eq
    CHECK "  as a list", x20
2:  mov x0, x19
    CKCALL _dlg_free
    add w20, w20, #1
    cmp w20, #2
    b.hi 9f
    mov w0, #7
    mov w9, #0
    csel w0, w9, w0, eq             ; the third time none
    ADR x1, Llinks
    mov x2, #53
    CKCALL _dlg_links
    b 1b
9:  LEAVE

FN _main
    ENTER 32 + 16
    bl _assets_open
    cbnz w0, 98f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 98f
    bl _gui_open
    bl _text_open
    bl left_out
    bl links
    bl own
    CSTR x0, "build/t_dialog/cases.bin"
    ADR x1, Lflen
    bl _rt_read_file
    cbz x0, 97f
    mov x19, x0
    CSTR x0, "build/t_dialog/out.txt"
    CSTR x1, "w"
    bl _fopen
    ADR x9, Lout
    str x0, [x9]
    mov w21, #0
1:  ldr w22, [x19], #4              ; the registry's two
    mov x0, sp
    mov x1, x19
    mov x2, x22
    bl _nb_init
    mov x0, sp
    ADR x1, Lregs
    mov w9, #NV_SIZE
    umaddl x1, w21, w9, x1
    bl _nb_nbt_trusted
    add x19, x19, x22
    add w21, w21, #1
    cmp w21, #2
    b.ne 1b
    ldr w22, [x19], #4
2:  cbz w22, 3f
    mov x0, x19
    bl one
    mov x19, x0
    sub w22, w22, #1
    b 2b
3:  adrp x9, Lout@PAGE
    ldr x0, [x9, Lout@PAGEOFF]
    bl _fclose
    b 99f
97: CSTR x0, "no build/t_dialog/cases.bin: test/dialog_ref.py make"
    bl _rt_log
    b 99f
98: CSTR x0, "SKIP: no Minecraft install or no pack"
    bl _rt_log
99: CSTR x0, "dialog"
    bl _t_done
    LEAVE
