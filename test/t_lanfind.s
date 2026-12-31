; The local network's worlds. Build: ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh lanfind netbuf netcrypt nbt rng json pack item
; Expected values: the unit tests of horizon-client/src/lan/discovery.rs. The last part sends a real announcement
; over the loopback interface.
.include "test.inc"
.set LF_PORT, 0
.set LF_JOIN, 8
.set LF_SHOWN, 72
.set LF_MOTD, 592
.set LF_SIZE, 3680
.zerofill __DATA,__bss,out,LF_SIZE*65,4
.zerofill __DATA,__bss,text,2048,4

.macro ROW address, port, join
    .section __TEXT,__cstring,cstring_literals
La\@: .asciz "\address"
Lj\@: .asciz "\join"
    .section __DATA,__const
    .quad La\@, \port, Lj\@
.endm
.section __DATA,__const
.p2align 3
ports:                              ; joining_goes_to_the_sender_and_a_plain_port
    ROW "", 25565, "10.0.0.2:25565"
    ROW "1", 1, "10.0.0.2:1"
    ROW "65535", 65535, "10.0.0.2:65535"
    ROW "0080", 80, "10.0.0.2:80"
    ROW "0", 0, ""
    ROW "65536", 0, ""
    ROW "+80", 0, ""
    ROW "-1", 0, ""
    ROW " 80", 0, ""
    ROW "x", 0, ""
    ROW "80:evil.example", 0, ""
    ROW "evil.example:80", 0, ""
    ROW "1:2", 0, ""
    ROW "\331\241", 0, ""
ports_end:
.text
.p2align 2
; clear(): an empty list. _lanf_start empties it and _lanf_stop ends the thread again.
clear:
    stp x29, x30, [sp, #-16]!
    bl _lanf_start
    bl _lanf_stop
    ldp x29, x30, [sp], #16
    ret
; add(x0 whole text, x1 ip) -> w0
add:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl _strlen
    mov x1, x0
    ldp x0, x2, [sp, #16]
    CKCALL _lanf_add
    ldp x29, x30, [sp], #32
    ret
; ping(x0 motd, x1 address, x2 ip) -> w0 as add
ping:
    stp x29, x30, [sp, #-48]!
    str x2, [sp, #32]
    stp x0, x1, [sp, #-16]!
    ADR x0, text
    mov x1, #2048
    CSTR x2, "[MOTD]%s[/MOTD][AD]%s[/AD]"
    bl _snprintf
    add sp, sp, #16
    ADR x0, text
    ldr x1, [sp, #32]
    bl add
    ldp x29, x30, [sp], #48
    ret
; list() -> w0 count, out filled
list:
    ADR x0, out
    mov w1, #65
    adrp x16, _lanf_list@PAGE
    add x16, x16, _lanf_list@PAGEOFF
    b _ck_call
; same(x0 cstr, x1 cstr) -> x0 1 when equal
same:
    stp x29, x30, [sp, #-16]!
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret
.macro PING motd, address, ip
    CSTR x0, "\motd"
    CSTR x1, "\address"
    CSTR x2, "\ip"
    bl ping
.endm
.macro IS name, idx, value
    cmp w0, #\value
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro FIELD name, idx, off, value
    ADR x0, out
    mov x9, #LF_SIZE * \idx + \off
    add x0, x0, x9
    CSTR x1, "\value"
    bl same
    CHECK "\name", #\idx
.endm

FN _main
    ENTER 32
    ; the table of ports
    ADR x19, ports
    mov x20, #0
1:  bl clear
    CSTR x0, "A"
    ldr x1, [x19]
    CSTR x2, "10.0.0.2"
    bl ping
    IS "listed", x20, 1
    bl list
    IS "one world", x20, 1
    ADR x9, out
    ldr w9, [x9, #LF_PORT]
    ldr x10, [x19, #8]
    cmp x9, x10
    cset x0, eq
    CHECK "port", x20
    ADR x0, out + LF_JOIN
    ldr x1, [x19, #16]
    bl same
    CHECK "join", x20
    add x19, x19, #24
    add x20, x20, #1
    ADR x9, ports_end
    cmp x19, x9
    b.lo 1b

    ; an_address_that_is_no_port_is_listed_as_announced
    bl clear
    PING "A", "", "192.168.1.10"
    PING "A", "x", "10.0.0.2"
    PING "A", "25565", "10.0.0.2"
    PING "B", "", "192.168.1.10"
    IS "known address", #0, 0
    bl list
    IS "three", #0, 3
    FIELD "listed", 0, LF_SHOWN, "192.168.1.10:"
    FIELD "listed", 1, LF_SHOWN, "10.0.0.2:x"
    FIELD "listed", 2, LF_SHOWN, "10.0.0.2:25565"
    FIELD "first motd stays", 0, LF_MOTD, "A"
    bl clear
    PING "A", "25566", "fe80::1"
    bl list
    FIELD "v6 listed", 0, LF_SHOWN, "fe80::1:25566"
    FIELD "v6 join", 0, LF_JOIN, "[fe80::1]:25566"

    ; the_shown_address_is_escaped_and_cut
    bl clear
    PING "", "\342\200\256x\n\342\201\246", "10.0.0.2"
    PING "", "\177\302\205\303\244\342\202\254\360\237\230\200", "10.0.0.2"
    PING "", "9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999", "10.0.0.2"
    PING "", "9999999999999999999999999999999999999999999999999999999", "10.0.0.2"
    bl list
    FIELD "escaped", 0, LF_SHOWN, "10.0.0.2:\\u{202e}x\\u{a}\\u{2066}"
    FIELD "other lengths", 1, LF_SHOWN, "10.0.0.2:\\u{7f}\\u{85}\303\244\342\202\254\360\237\230\200"
    FIELD "cut", 2, LF_SHOWN, "10.0.0.2:9999999999999999999999999999999999999999999999999999999\342\200\246"
    FIELD "64 fit", 3, LF_SHOWN, "10.0.0.2:9999999999999999999999999999999999999999999999999999999"

    ; parse_address, parse_motd
    bl clear
.macro TEXT text
    CSTR x0, "\text"
    CSTR x1, "10.0.0.2"
    bl add
.endm
    TEXT "[AD]1[/AD]"
    IS "no motd end", #0, 0
    TEXT "[/MOTD][AD]x[/AD][/MOTD]"
    IS "two motd ends", #0, 0
    TEXT "[MOTD]a[/MOTD][AD]1"
    IS "no address end", #0, 0
    TEXT "[AD]2[/AD][MOTD]a[/MOTD]"
    IS "address before", #0, 0
    TEXT ""
    IS "nothing", #0, 0
    TEXT "junk[/MOTD][AD]7[/AD]"
    IS "no motd", #0, 1
    TEXT "[MOTD]a[MOTD]b[/MOTD]c[AD]8[/AD][/AD]"
    IS "first pairs", #0, 1
    TEXT "[MOTD]\377\300[/MOTD][AD]9[/AD]"
    IS "bad UTF-8", #0, 1
    bl list
    IS "three texts", #0, 3
    FIELD "missing", 0, LF_MOTD, "missing no"
    FIELD "first", 1, LF_MOTD, "a[MOTD]b"
    FIELD "first address", 1, LF_JOIN, "10.0.0.2:8"
    FIELD "replaced", 2, LF_MOTD, "\357\277\275\357\277\275"

    ; the_list_is_bounded, and the longest packet of bad bytes
    bl clear
    mov w19, #0
2:  add w9, w19, #1000
    str x9, [sp]
    add x0, sp, #16
    mov x1, #16
    CSTR x2, "%d"
    bl _snprintf
    CSTR x0, "A"
    add x1, sp, #16
    CSTR x2, "10.0.0.2"
    bl ping
    cmp w0, #1
    cset x0, eq
    CHECK "grows", x19
    add w19, w19, #1
    cmp w19, #63
    b.lo 2b
    ADR x0, text
    mov w1, #0xff
    mov x2, #1024
    bl _memset
    ADR x0, text
    CSTR x1, "[MOTD]"
    mov x2, #6
    bl _memcpy
    ADR x0, text + 1000
    CSTR x1, "[/MOTD][AD]1[/AD]"
    mov x2, #17
    bl _memcpy
    ADR x0, text
    mov x1, #1024
    CSTR x2, "10.0.0.2"
    CKCALL _lanf_add
    IS "longest motd", #0, 1
    PING "A", "60000", "10.0.0.2"
    IS "full", #0, 0
    bl list
    IS "64", #0, 64
    ADR x0, out
    MOV32 x9, 63 * LF_SIZE + LF_MOTD
    add x0, x0, x9
    bl _strlen
    MOV32 w9, 994 * 3
    cmp x0, x9
    cset x0, eq
    CHECK "whole motd", #0
    ; the longest address
    bl clear
    ADR x0, text
    mov w1, #0xff
    mov x2, #1024
    bl _memset
    ADR x0, text
    CSTR x1, "[/MOTD][AD]"
    mov x2, #11
    bl _memcpy
    ADR x0, text + 1019
    CSTR x1, "[/AD]"
    mov x2, #5
    bl _memcpy
    ADR x0, text
    mov x1, #1024
    CSTR x2, "10.0.0.2"
    CKCALL _lanf_add
    IS "longest address", #0, 1

    ; over the network interface that ends in this machine
    CKCALL _lanf_start
    IS "start", #0, 0
    CSTR x0, "Steve - World"
    mov w1, #25565
    CKCALL _lanf_announce
    IS "announce", #0, 0
    mov w19, #300
3:  mov w0, #10000
    bl _usleep
    bl list
    cbnz w0, 4f
    subs w19, w19, #1
    b.ne 3b
4:  IS "found", #0, 1
    FIELD "found motd", 0, LF_MOTD, "Steve - World"
    FIELD "found join", 0, LF_JOIN, "127.0.0.1:25565"
    ; another one replaces it, a second start changes nothing
    CKCALL _lanf_start
    CSTR x0, "Second"
    mov w1, #7
    CKCALL _lanf_announce
    mov w19, #300
5:  mov w0, #10000
    bl _usleep
    bl list
    cmp w0, #2
    b.eq 6f
    subs w19, w19, #1
    b.ne 5b
6:  IS "both", #0, 2
    FIELD "second", 1, LF_MOTD, "Second"
    ; it comes again after 1.5 s: with an emptied list it has to be back
    CKCALL _lanf_stop
    CKCALL _lanf_start
    bl _rt_time_ns
    mov x20, x0
    mov w19, #300
7:  mov w0, #10000
    bl _usleep
    bl list
    cbnz w0, 8f
    subs w19, w19, #1
    b.ne 7b
8:  bl _rt_time_ns
    sub x0, x0, x20
    MOV32 x9, 1700000000
    cmp x0, x9
    cset x0, ls
    CHECK "again within 1.7 s", #0
    FIELD "again", 0, LF_JOIN, "127.0.0.1:7"
    ; both ends stop at once
    bl _rt_time_ns
    mov x20, x0
    CKCALL _lanf_announce_stop
    CKCALL _lanf_stop
    CKCALL _lanf_stop
    CKCALL _lanf_announce_stop
    bl _rt_time_ns
    sub x0, x0, x20
    MOV32 x9, 50000000
    cmp x0, x9
    cset x0, ls
    CHECK "stops within 50 ms", #0
    CSTR x0, "lanfind"
    bl _t_done
    LEAVE
