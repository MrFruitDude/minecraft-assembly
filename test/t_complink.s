; complink.s on the real netbuf.s: which hover and click lie under a byte of a line. The components were made up here.
;   tools/t.sh complink entname entsave entity item pack rng nbt snbt json jmath score netbuf ../test/stub_level
; Needs build/pack/26.4.1.pack for the item; without it it skips. Nothing is written to disk, opened or run.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "../../test/save_path.inc"
.set LK_HOVER, 0
.set LK_CLICK, 4
.set LK_HTEXT, 8
.set LK_ITEM, 16
.set LK_CTEXT, 24
.zerofill __DATA,__bss,Lw,64,3
.zerofill __DATA,__bss,Llk,32,3
.set LX_INSERT, 0
.set LX_TAG, 8
.set LX_TAGLEN, 16
.zerofill __DATA,__bss,Lgot,1024,3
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
FN _gui_trd                         ; the key itself, but for the one line that has a place in it
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "gui.entity_tooltip.type"
    bl _strcmp
    ldr x9, [sp, #16]
    CSTR x10, "Type: %s"
    cmp w0, #0
    csel x0, x10, x9, eq
    ldp x29, x30, [sp], #32
    ret
FN _gui_fmt                         ; (out, cap, format, args, n): one %s
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x3]
    str x9, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    ldp x29, x30, [sp], #32
    ret

; COMP "snbt": from here on this is the line
.macro COMP s
    ADR x0, Lw
    str xzr, [x0, #8]
    CSTR x0, "\s"
    ADR x1, Lw
    bl _snbt_compound
    CHECK "\s", #1
.endm
; AT byte, bits: _link_at there
.macro AT n, bits
    ADR x9, Lw
    ldp x0, x1, [x9]
    add x0, x0, #2                  ; type and empty name: the type goes over the name's second byte
    mov w10, #10
    strb w10, [x0]
    sub x1, x1, #2
    mov x2, #\n
    ADR x3, Llk
    CKCALL _link_at
    cmp w0, #\bits
    cset w0, eq
    CHECK "  byte \n: \bits", #0
.endm
.macro KIND off, v
    ADR x9, Llk
    ldr w9, [x9, #\off]
    cmp w9, #\v
    cset w0, eq
    CHECK "  kind \v", #0
.endm
.macro TEXT off, v
    ADR x9, Llk
    ldr x0, [x9, #\off]
    cbz x0, 77f
    CSTR x1, "\v"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
77: CHECK "  \v", #0
.endm
; INS "text": the insertion. NOINS: none
.macro INS v
    ADR x9, _link_extra
    ldr x0, [x9, #LX_INSERT]
    cbz x0, 77f
    CSTR x1, "\v"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
77: CHECK "  inserts \v", #0
.endm
; TAG type, "bytes behind it": what comes with the click
.macro TAG t, n, v
    ADR x9, _link_extra
    ldr x0, [x9, #LX_TAG]
    ldr w10, [x9, #LX_TAGLEN]
    cbz x0, 77f
    ldrb w11, [x0], #1
    cmp w11, #\t
    ccmp w10, #\n+1, #0, eq
    cset w9, eq
    cbz w9, 76f
    .section __TEXT,__const         ; a string with a NUL in it is no cstring
75: .ascii "\v"
    .text
    ADR x1, 75b
    mov x2, #\n
    bl _memcmp
    cmp w0, #0
    cset w9, eq
76: mov w0, w9
77: CHECK "  tag \t, \n bytes", #0
.endm
.macro NOTAG
    ADR x9, _link_extra
    ldr x9, [x9, #LX_TAG]
    cmp x9, #0
    cset w0, eq
    CHECK "  no tag", #0
.endm
FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP complink: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _sb_init
    ADR x0, Lw
    bl _nbtw_init
    ; own and inherited, and back again behind the child
    COMP "{text:'ab',extra:[{text:'cd',click_event:{action:run_command,command:'/say hi'}},'ef'],hover_event:{action:show_text,value:'tip'}}"
    AT 0, 1
    KIND LK_HOVER, 1
    KIND LK_CLICK, 0
    TEXT LK_HTEXT, "tip"
    AT 1, 1
    AT 2, 3
    KIND LK_CLICK, 2
    TEXT LK_CTEXT, "/say hi"
    TEXT LK_HTEXT, "tip"
    AT 3, 3
    AT 4, 1
    AT 5, 1
    AT 6, 0
    AT 4000, 0
    ; a child's event in place of its parent's; the parent's again afterwards
    COMP "{text:'',click_event:{action:suggest_command,command:'/a'},extra:[{text:'x',click_event:{action:copy_to_clipboard,value:'b c'},extra:['y']},{text:'z'}]}"
    AT 0, 2
    KIND LK_CLICK, 4
    TEXT LK_CTEXT, "b c"
    AT 1, 2
    KIND LK_CLICK, 4
    AT 2, 2
    KIND LK_CLICK, 3
    TEXT LK_CTEXT, "/a"
    ; the values of a translation
    COMP "{translate:'no.such.key',fallback:'<%s> %s',with:[{text:'Bo',hover_event:{action:show_text,value:{text:'red',color:red}}},'hi']}"
    AT 0, 0
    AT 1, 1
    TEXT LK_HTEXT, "\302\247cred\302\247r"
    AT 2, 1
    AT 3, 0
    AT 5, 0
    ; codes in the text do not count
    COMP "{text:'\302\247cab',extra:[{text:'\302\247lc',click_event:{action:run_command,command:'k'}}]}"
    AT 1, 0
    AT 2, 2
    AT 3, 0
    ; links: only http and https, and no file
    COMP "{text:'a',click_event:{action:open_url,url:'https://example.com/x'}}"
    AT 0, 2
    KIND LK_CLICK, 1
    TEXT LK_CTEXT, "https://example.com/x"
    COMP "{text:'a',click_event:{action:open_url,url:'HTTP://example.com'}}"
    AT 0, 2
    COMP "{text:'a',click_event:{action:open_url,url:'file:///etc/hosts'}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:open_url,url:'javascript:https://x'}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:open_file,path:'/etc/hosts'}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:run_command}}"
    AT 0, 0
    COMP "{text:'a',click_event:'run_command',hover_event:[1,2]}"
    AT 0, 0
    ; an item
    COMP "{text:'a',hover_event:{action:show_item,id:'minecraft:diamond_sword',components:{'minecraft:damage':5}}}"
    AT 0, 1
    KIND LK_HOVER, 2
    ADR x9, Llk
    ldr x19, [x9, #LK_ITEM]
    CSTR x0, "minecraft:diamond_sword"
    bl _item_find
    ldp w9, w10, [x19]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    ldr w9, [x19, #SK_DAMAGE]
    ccmp w9, #5, #0, eq
    cset w0, eq
    CHECK "  the sword, one, damage 5", #0
    COMP "{text:'a',hover_event:{action:show_item,id:'minecraft:stone',count:7}}"
    AT 0, 1
    ldp w9, w10, [x19]
    ldr w11, [x19, #SK_DAMAGE]
    cmp w10, #7
    ccmp w11, #0, #0, eq
    cset w0, eq
    CHECK "  seven, nothing left of the sword", #0
    COMP "{text:'a',hover_event:{action:show_item,id:'minecraft:no_such_thing'}}"
    AT 0, 0
    ; a mob
    COMP "{text:'a',hover_event:{action:show_entity,id:'minecraft:pig',name:'Rex',uuid:[I;305419896,-1,1,2]}}"
    AT 0, 1
    KIND LK_HOVER, 3
    TEXT LK_HTEXT, "Rex\nType: entity.minecraft.pig\n12345678-ffff-ffff-0000-000100000002"
    COMP "{text:'a',hover_event:{action:show_entity,id:'minecraft:pig',uuid:'0-1-2-3-4'}}"
    AT 0, 1
    TEXT LK_HTEXT, "Type: entity.minecraft.pig\n0-1-2-3-4"
    ; pages: a whole number from 1, or the old field with one
    COMP "{text:'a',click_event:{action:change_page,page:3}}"
    AT 0, 2
    KIND LK_CLICK, 5
    TEXT LK_CTEXT, "3"
    COMP "{text:'a',click_event:{action:change_page,value:'12'}}"
    AT 0, 2
    TEXT LK_CTEXT, "12"
    COMP "{text:'a',click_event:{action:change_page,page:'4',value:7b}}"
    AT 0, 2
    TEXT LK_CTEXT, "7"
    COMP "{text:'a',click_event:{action:change_page,page:0}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:change_page,value:'1x'}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:change_page,value:'2147483648'}}"
    AT 0, 0
    COMP "{text:'a',click_event:{action:change_page,page:2147483647}}"
    AT 0, 2
    TEXT LK_CTEXT, "2147483647"
    ; the old names and fields; a new name in front of an old one, even when it says nothing
    COMP "{text:'a',clickEvent:{action:open_url,value:'https://example.com'},hoverEvent:{action:show_text,contents:{text:'old'}}}"
    AT 0, 3
    KIND LK_CLICK, 1
    TEXT LK_CTEXT, "https://example.com"
    TEXT LK_HTEXT, "old"
    COMP "{text:'a',clickEvent:{action:run_command,value:'/a'},click_event:{action:run_command,command:'/b',value:'/c'}}"
    AT 0, 2
    TEXT LK_CTEXT, "/b"
    COMP "{text:'a',click_event:{action:run_command,command:5,value:'/c'}}"
    AT 0, 2
    TEXT LK_CTEXT, "/c"
    COMP "{text:'a',click_event:[],clickEvent:{action:run_command,value:'/a'}}"
    AT 0, 0
    COMP "{text:'a',hover_event:{action:show_text,text:'t'}}"
    AT 0, 1
    TEXT LK_HTEXT, "t"
    ; insertions, own and inherited
    COMP "{text:'a',insertion:'Bo',extra:[{text:'b',insertion:'Ann',click_event:{action:run_command,command:x}},'c']}"
    AT 0, 4
    INS "Bo"
    AT 1, 6
    INS "Ann"
    AT 2, 4
    INS "Bo"
    COMP "{text:'a',insertion:5}"
    AT 0, 0
    ; dialogs: an id, or the dialog as it is
    COMP "{text:'a',click_event:{action:show_dialog,dialog:'my:one'}}"
    AT 0, 2
    KIND LK_CLICK, 6
    TAG 8, 8, "\0\6my:one"
    COMP "{text:'a',click_event:{action:show_dialog,dialog:{a:1b}}}"
    AT 0, 2
    TAG 10, 6, "\1\0\1a\1\0"
    COMP "{text:'a',click_event:{action:show_dialog}}"
    AT 0, 0
    NOTAG
    ; custom: an identifier, perhaps with something
    COMP "{text:'a',click_event:{action:custom,id:'my:a/b',payload:[I;1]}}"
    AT 0, 2
    KIND LK_CLICK, 7
    TEXT LK_CTEXT, "my:a/b"
    TAG 11, 8, "\0\0\0\1\0\0\0\1"
    COMP "{text:'a',click_event:{action:custom,id:'a/b',payload:['x']}}"
    AT 0, 2
    TEXT LK_CTEXT, "minecraft:a/b"
    TAG 9, 8, "\10\0\0\0\1\0\1x"
    COMP "{text:'a',click_event:{action:custom,id:':q',payload:5s}}"
    AT 0, 2
    TEXT LK_CTEXT, "minecraft:q"
    TAG 2, 2, "\0\5"
    COMP "{text:'a',click_event:{action:custom,id:'x:y'}}"
    AT 0, 2
    NOTAG
.irp bad, "A:b", "a/b:c", "..:c", "a:b:c", "a b"
    COMP "{text:'a',click_event:{action:custom,id:'\bad'}}"
    AT 0, 0
.endr
    ; bytes that are no component
    ADR x0, Lgot
    mov w9, #0x0a0a
    str w9, [x0]
    mov x1, #4
    mov x2, #0
    ADR x3, Llk
    CKCALL _link_at
    cmp w0, #0
    cset w0, eq
    CHECK "broken bytes: nothing", #0
    CSTR x0, "complink"
    bl _t_done
    LEAVE
