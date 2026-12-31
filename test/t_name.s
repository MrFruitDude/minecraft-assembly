; client.s: names and who sees invisible ones, in a world of our own and on a server, with the real score.s.
;   sh build/t_entmodel/names.sh [client.s]     takes the part between "---- names" and "---- end of names" out of it
; Expected: LivingEntityRenderer.shouldShowName and Entity.isInvisibleTo as in scoreboard.rs name_shown, invisible_to
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"
.set C_LVL, 16
.set C_PL, 24
.set PI_NAME, 24
.zerofill __DATA,__bss,cl_ctx,64,4
.zerofill __DATA,__common,_rm_active,4,2
.zerofill __DATA,__bss,level,64,4
.zerofill __DATA,__bss,player,PL_SIZE,4
.zerofill __DATA,__bss,mob,EN_SIZE,4
.zerofill __DATA,__bss,other,EN_SIZE,4
.zerofill __DATA,__bss,info,128,4
.zerofill __DATA,__bss,tags,32,4            ; CustomName: bytes, length, type; w CustomNameVisible
.zerofill __DATA,__bss,world,32,4           ; picked EN*, f64 distance of the block or 0, reach asked, asked how often
.zerofill __DATA,__bss,yes,1,0
.include "build/t_name/names.inc"
FN _entsave_nbt                             ; the two tags, laid out as nbt.s does
    ENTER
    mov x19, x2
    ldrb w9, [x1, #10]
    ADR x10, tags
    cbnz w9, 1f                             ; CustomNameVisible
    ldp x11, x12, [x10]
    ldr w0, [x10, #16]
    cbz w0, 9f
    add x12, x11, x12
    mov x13, #2
    cmp w0, #8
    csel x13, x13, xzr, eq
    add x11, x11, x13
    stp x11, x12, [x19]
    str w0, [x19, #16]
    LEAVE
1:  ldr w9, [x10, #20]
    mov w0, #0
    cbz w9, 9f
    ADR x11, yes
    mov w12, #1
    strb w12, [x11]
    add x12, x11, #1
    stp x11, x12, [x19]
    mov w0, #1
    str w0, [x19, #16]
9:  LEAVE
FN _rm_custom                               ; remote.s: for magic names, not asked about here
    mov x0, #0
    ret
FN _rm_name
    CSTR x0, "from the server"
    mov w1, #0
    mov x2, #0
    ret
FN _play_info                               ; the server knows "other" as a player
    ADR x9, other + EN_UUID
    cmp x0, x9
    ADR x0, info
    csel x0, x0, xzr, eq
    ret
.irp f, _ent_effect, _lvl_sound, _pt_add, _xr_double, _xr_seed   ; of the outline and the illusioner, not asked here
FN \f
    mov w0, #0
    ret
.endr
FN _combat_reach
    fmov d0, #3.0
    ret
FN _ray_pick
    ADR x9, world
    ldr d1, [x9, #8]
    fcmp d1, #0.0
    mov w0, #0
    b.eq 9f
    stp xzr, xzr, [x2, #HT_POINT]           ; straight ahead of an eye at 0, 0, 0
    str d1, [x2, #HT_POINT+16]
    mov w0, #1
9:  ret
FN _combat_pick
    ADR x9, world
    ldr w10, [x9, #24]
    add w10, w10, #1
    str w10, [x9, #24]
    str d0, [x9, #16]
    ldr x10, [x9]
    str x10, [x3]
    cmp x10, #0
    cset w0, ne
    ret
FN _jm_look
    ret
; what score.s asks of the rest of the game and no name needs
FN _vit_attr
    fmov d0, xzr
    ret
FN _save_dat_write
    mov w0, #0
    ret
FN _save_dat_read
    mov x0, #0
    ret
; what entname.s asks of entsave.s and the font
.zerofill __DATA,__bss,slot,8,3
.globl _entsave_name_free
.zerofill __DATA,__bss,_entsave_name_free,8,3
FN _entsave_name_slot
    ADR x0, slot
    ret
.zerofill __DATA,__bss,framed,4,2           ; hanging.s: 1 = the mob is an item frame
FN _hang_framed
    ADR x9, framed
    ldr w0, [x9]
    ret
FN _item_comp_get                           ; the stack in it is named what CUSTOM says
    CSTR x1, "CustomName"
    b _entsave_nbt
.irp f, _entsave_tag, _gui_trd
FN \f
    mov x0, #0
    ret
.endr
; tagged(EN*): its flags say what the tags are, as after _entsave_tag, and nothing is kept from the name before
tagged:
    ADR x9, slot
    str xzr, [x9]
    ADR x9, tags
    ldp w10, w11, [x9, #16]
    cmp w10, #0
    cset w10, ne
    ldr w12, [x0, #EN_FLAGS]
    bfi w12, w10, #16, #1           ; EF2_NAMED, EF2_NAMESHOWN
    bfi w12, w11, #17, #1
    str w12, [x0, #EN_FLAGS]
    ret
; ask(EN*): Lname, its answer in x0, w1, x2
.macro NAME what, en, want, flags
    ADR x0, \en
    bl tagged
    ADR x9, cl_aimed                ; a new frame
    str wzr, [x9, #8]
    ADR x0, \en
    bl Lname
    mov x20, x0
    mov w21, w1
    mov x22, x2
.ifc "\want", ""
    cmp x20, #0
    cset x0, eq
    CHECK "\what: no name", x20
.else
    mov x0, x20
    CSTR x1, "\want"
    bl same
    CHECK "\what: name", x20
    cmp w21, #\flags
    cset x0, eq
    CHECK "\what: flags", x21
.endif
.endm
.macro SEES what, en, want
    ADR x0, \en
    bl Lsees
    cmp w0, #\want
    cset x0, eq
    CHECK "\what", x0
.endm
same:
    ENTER
    cbz x0, 8f
    mov x19, x0
    mov x20, x1
    bl _strcmp
    cbz w0, 9f
    sub sp, sp, #16
    stp x19, x20, [sp]
    CSTR x0, "  got '%s' not '%s'\n"
    bl _printf
8:  mov w0, #0
    LEAVE
9:  mov w0, #1
    LEAVE
.macro FLAGS f
    ADR x9, mob
    MOV32 w10, \f
    str w10, [x9, #EN_FLAGS]
.endm
.macro MODE m
    ADR x9, player
    mov w10, #\m
    str w10, [x9, #PL_MODE]
.endm
.macro TEAMSET vis, opt
    CSTR x0, "red"
    bl _sb_team
    mov w9, #\vis
    mov w10, #\opt
    str w10, [x0, #TM_OPT]
    str w9, [x0, #TM_VIS]
.endm
.section __TEXT,__const
n_plain: .byte 0, 3, 'B', 'o', 'b'
n_plain_end:
n_blue: .byte 8, 0, 4, 't', 'e', 'x', 't', 0, 3, 'A', 'n', 'n', 8, 0, 5, 'c', 'o', 'l', 'o', 'r', 0, 4, 'b', 'l', 'u', 'e', 0
n_blue_end:
.text
.macro CUSTOM from, type, visible=0
    ADR x9, tags
    ADR x10, \from
    ADR x11, \from\()_end
    sub x11, x11, x10
    stp x10, x11, [x9]
    mov w10, #\type
    mov w11, #\visible
    stp w10, w11, [x9, #16]
.endm
.macro FRAMED x
    ADR x9, framed
    mov w10, #\x
    str w10, [x9]
.endm
.macro AIM en
    ADR x9, world
    ADR x10, \en
    str x10, [x9]
.endm
frames:                                     ; what is in an item frame: plain, only for who looks at it
    ENTER
    CUSTOM n_blue, 10
    FRAMED 1
    ADR x9, mob
    mov w10, #1
    str w10, [x9, #EN_STACK+SK_COUNT]
.irp server, 0, 1
    ADR x9, _rm_active
    mov w10, #\server
    str w10, [x9]
    AIM mob
    NAME "in a frame, server \server", mob, "Ann", 16
    cmp x22, #0
    cset x0, eq
    CHECK "a frame has no score", x22
    AIM other
    NAME "looking elsewhere, server \server", mob, ""
.endr
    AIM mob
    CUSTOM n_blue, 0
    NAME "the item has no name", mob, ""
    CUSTOM n_blue, 10
    ADR x9, mob
    str wzr, [x9, #EN_STACK+SK_COUNT]
    NAME "an empty frame", mob, ""
    FRAMED 0
    ADR x9, _rm_active
    str wzr, [x9]
    ADR x9, world
    str xzr, [x9]
    str wzr, [x9, #24]
    LEAVE
tests:
    ENTER
    ADR x9, cl_ctx
    ADR x10, level
    ADR x11, player
    stp x10, x11, [x9, #C_LVL]
    ADR x19, mob
    MOV64 x9, 0x0123456789abcdef
    mov x10, #5
    stp x9, x10, [x19, #EN_UUID]
    ADR x19, other
    mov x9, #7
    stp x9, x9, [x19, #EN_UUID]
    ADR x0, info + PI_NAME
    CSTR x1, "Alex"
    mov x2, #16
    bl _strlcpy
    mov w23, #0                     ; the id of armor stands
1:  CSTR x0, "minecraft:entity_type"
    mov w1, w23
    bl _reg_name
    cbz x0, 2f
    CSTR x1, "minecraft:armor_stand"
    bl _strcmp
    cbz w0, 2f
    add w23, w23, #1
    b 1b
2:
    NAME "without a name", mob, ""
    CUSTOM n_plain, 8
    NAME "a mob", mob, "Bob", 0
    CUSTOM n_plain, 8, 1
    NAME "always visible", mob, "Bob", 2
    CUSTOM n_blue, 10
    NAME "a component", mob, "\302\2479Ann\302\247r", 0
    CUSTOM n_plain, 3
    NAME "a number", mob, ""
    bl frames
    CUSTOM n_plain, 8
    ; under the crosshair
    ADR x9, world
    ADR x10, mob
    str x10, [x9]
    str wzr, [x9, #24]
    NAME "aimed at", mob, "Bob", 16
    ADR x0, other                   ; the same frame: no second look
    bl Lname
    ADR x9, world
    ldr w9, [x9, #24]
    cmp w9, #1
    cset x0, eq
    CHECK "one look per frame", x9
    ADR x9, world
    ldr d0, [x9, #16]
    fmov d1, #3.0
    fcmp d0, d1
    cset x0, eq
    CHECK "as far as the hand reaches", x0
    ADR x9, world                   ; a block 2 away: PL_POS is 0, HT_POINT = (0, 0, 2) is written by _ray_pick
    fmov d0, #2.0
    str d0, [x9, #8]
    NAME "a block in between", mob, "Bob", 16
    ADR x9, world
    ldr d0, [x9, #16]
    fmov d1, #2.0
    fcmp d0, d1
    cset x0, eq
    CHECK "no further than the block", x0
    ADR x9, world
    stp xzr, xzr, [x9]
    ADR x9, cl_aimed
    str wzr, [x9, #8]
    ; teams. "Player" is who plays
    CSTR x0, "red"
    bl _sb_add_team
    mov x20, x0
    mov w9, #12
    str w9, [x20, #TM_COLOR]
    CSTR x0, "[R] "
    bl _sb_literal
    str x0, [x20, #TM_PREFIX]
    CSTR x0, " !"
    bl _sb_literal
    str x0, [x20, #TM_SUFFIX]
    ADR x0, mob
    bl _sb_who
    mov x1, x20
    bl _sb_join
    CUSTOM n_plain, 8
    TEAMSET 0, 0
    ADR x0, mob
    bl _sb_who
    CSTR x1, "Bob"
    bl _sb_name
    ADR x9, wanted
    mov x1, x0
    mov x0, x9
    mov x2, #128
    bl _strlcpy
    ADR x0, wanted
    CSTR x1, "[R] "
    bl _strstr
    cmp x0, #0
    cset x0, ne
    CHECK "score.s puts the prefix there", x0
    ADR x0, mob
    bl Lname
    mov w21, w1
    ADR x1, wanted
    bl same
    CHECK "in a team: name", x0
    cmp w21, #8
    cset x0, eq
    CHECK "in a team: flags", x21
    TEAMSET 1, 0                    ; never
    NAME "never", mob, ""
    TEAMSET 2, 0                    ; the player has no team
    ADR x0, mob
    bl Lname
    cmp x0, #0
    ccmp w1, #8, #0, ne
    cset x0, eq
    CHECK "hidden from others, a viewer without a team", x0
    CSTR x0, "blue"
    bl _sb_add_team
    mov x1, x0
    CSTR x0, "Player"
    bl _sb_join
    NAME "hidden from others", mob, ""
    TEAMSET 3, 0
    ADR x0, mob
    bl Lname
    cmp x0, #0
    ccmp w1, #8, #0, ne
    cset x0, eq
    CHECK "hidden from its own, seen by another", x0
    FLAGS EF2_INVISIBLE
    TEAMSET 0, TMO_SEEINVISIBLE
    NAME "invisible to another team", mob, ""
    SEES "another team's invisible", mob, 0
    CSTR x0, "red"
    bl _sb_team
    mov x1, x0
    CSTR x0, "Player"
    bl _sb_join
    SEES "a friendly invisible", mob, 1
    ADR x0, mob
    bl Lname
    cmp x0, #0
    ccmp w1, #8, #0, ne
    cset x0, eq
    CHECK "the name of a friendly invisible", x0
    TEAMSET 0, 0
    SEES "a team that does not see its own", mob, 0
    MODE 3
    SEES "a spectator", mob, 1
    MODE 0
    TEAMSET 3, TMO_SEEINVISIBLE
    NAME "hidden from its own", mob, ""
    ; armor stands ask no team
    TEAMSET 1, 0
    CUSTOM n_plain, 8, 1
    ADR x9, mob
    str w23, [x9, #EN_TYPE]
    ADR x0, mob
    bl tagged
    ADR x0, mob
    bl Lname
    cmp x0, #0
    ccmp w1, #2, #0, ne
    cset x0, eq
    CHECK "an armor stand in a team that hides names", x0
    ; a server
    ADR x9, _rm_active
    mov w10, #3
    str w10, [x9]
    NAME "on a server", mob, "from the server", 0
    ADR x9, world
    ADR x10, mob
    str x10, [x9]
    NAME "on a server, aimed at", mob, "from the server", 16
    CSTR x0, "Alex"                 ; a player: by name, not by UUID
    CSTR x1, "red"
    bl join
    TEAMSET 0, TMO_SEEINVISIBLE
    SEES "a server's player in the team", other, 1
    CSTR x0, "Alex"
    CSTR x1, "blue"
    bl join
    SEES "a server's player in another team", other, 0
    LEAVE
.zerofill __DATA,__bss,wanted,128,3
join: ; (who, team)
    ENTER
    mov x19, x0
    mov x0, x1
    bl _sb_team
    mov x1, x0
    mov x0, x19
    bl _sb_join
    LEAVE
FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _sb_init
    bl tests
    CSTR x0, "name"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP name: needs build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
