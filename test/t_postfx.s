; postfx.s: the pass list of each file that test/postfx_files.py made, and who sees what when.
;   python3 -I test/postfx_files.py && tools/t.sh postfx json
.include "test.inc"
.include "postfx.inc"
.comm _gfx_look, 8, 3
.comm _view_mode, 4, 2
.comm _srv_who, 4, 2
.zerofill __DATA,__bss,got,PX_SIZE,4
.zerofill __DATA,__bss,want,PX_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,asked,64,4       ; the last chain that was read
.section __DATA,__data
.p2align 2
number: .long 0                         ; which file every chain is read from
.text
.p2align 2

; Lread(cstr path, u64 *size) -> malloc'd bytes or 0
Lread:
    ENTER 16
    mov x20, x1
    CSTR x1, "rb"
    bl _fopen
    cbz x0, 9f
    mov x19, x0
    mov w0, #0x10000
    bl _malloc
    mov x21, x0
    mov x1, #1
    mov x2, #0xffff
    mov x3, x19
    bl _fread
    str x0, [x20]
    strb wzr, [x21, x0]
    mov x0, x19
    bl _fclose
    mov x0, x21
9:  LEAVE
; Lpath(cstr format): with the number in it
Lpath:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    ADR x9, number
    ldr w9, [x9]
    sub sp, sp, #16
    str x9, [sp]
    ADR x0, path
    mov x1, #256
    bl _snprintf
    add sp, sp, #16
    ADR x0, path
    ldp x29, x30, [sp], #16
    ret
FN _assets_read
    ENTER
    mov x19, x1
    add x1, x0, #29                     ; after assets/minecraft/post_effect/
    ADR x0, asked
    mov x2, #64
    bl _strlcpy
    CSTR x0, "build/t_postfx/in/%ld.json"
    bl Lpath
    mov x1, x19
    bl Lread
    LEAVE
; the entity types: the length of their name
FN _ent_find
    b _strlen

.set T_CREEPER, 17
.set T_SPIDER, 16
.set T_CAVE, 21
.set T_ENDERMAN, 18
; SEES name, chain or nothing: what the next frame has over it
.macro SEES name, chain
    CKCALL _pfx_frame
    ADR x9, _gfx_look
    ldr x19, [x9]
    str xzr, [x9]
.ifb \chain
    cmp x19, #0
    cset w0, eq
.else
    mov w0, #0
    cbz x19, 1f
    ADR x0, asked
    CSTR x1, "\chain\().json"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:
.endif
    CHECK "\name", xzr
.endm
.macro WATCH t
    mov w0, #\t
    CKCALL _pfx_watch
.endm
.macro VIEW n
    ADR x9, _view_mode
    mov w10, #\n
    str w10, [x9]
.endm

FN _main
    ENTER 16
    mov w22, #0
1:  ADR x9, number
    str w22, [x9]
    CSTR x0, "build/t_postfx/in/%ld.px"
    bl Lpath
    mov x1, sp
    bl Lread
    cbz x0, 2f
    mov x20, x0
    ldr x21, [sp]
    CSTR x0, "any"
    ADR x1, got
    CKCALL _pfx_load
    cmp x21, #0
    cset w9, ne
    cmp w0, w9
    cset w0, eq
    CHECK "read, or refused", x22
    cbz x21, 11f
    ADR x0, got
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "the pass list", x22
11: add w22, w22, #1
    b 1b
2:  cmp w22, #16
    cset w0, eq
    CHECK "all files", x22
    ; whose eyes. remote_camera.rs, spectator_effect_toggle_tests.rs
    ADR x9, number
    str wzr, [x9]
    SEES "nobody's eyes"
    WATCH T_CREEPER
    SEES "a creeper's", creeper
    SEES "in every frame", creeper
    WATCH T_ENDERMAN
    SEES "an enderman's", invert
    WATCH T_CAVE
    SEES "a cave spider's", spider
    WATCH T_SPIDER
    SEES "a spider's", spider
    WATCH 5
    SEES "a cow's"
    WATCH T_CREEPER
    CKCALL _pfx_toggle
    SEES "switched off"
    CKCALL _pfx_toggle
    SEES "and on", creeper
    CKCALL _pfx_toggle
    WATCH T_SPIDER
    SEES "another's eyes switch it on again", spider
    VIEW 1
    SEES "not from behind"
    VIEW 2
    SEES "not from the front"
    VIEW 0
    SEES "again in first person", spider
    CKCALL _pfx_toggle
    VIEW 1
    SEES "switched off, from behind"
    VIEW 0
    SEES "coming back switches it on", spider
    VIEW 1
    SEES "from behind once more"
    WATCH T_CREEPER
    SEES "a new camera asks as if in first person", creeper
    VIEW 0
    SEES "and stays", creeper
    ADR x9, _srv_who
    mov w10, #9
    str w10, [x9]
    WATCH -1
    ADR x9, _srv_who
    str wzr, [x9]
    SEES "a guest's camera is not ours", creeper
    WATCH -1
    SEES "one's own eyes again"
    ADR x9, number                      ; a chain that cannot be drawn
    mov w10, #4
    str w10, [x9]
    WATCH T_CREEPER
    SEES "a broken chain is left out"
    CSTR x0, "postfx"
    bl _t_done
    LEAVE
