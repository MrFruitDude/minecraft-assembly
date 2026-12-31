; net.s against tools/mock_mc_server.py on 127.0.0.1, then its packet loops against damaged streams.
; Build: ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh net netbuf netcrypt nbt rng json http
; MCASM_NET_PART=net (every script), =status (server list, leaving early) or =fuzz runs one part, =build none, =live joins the server at MP_PORT (see live_run in the mock):
; MCASM_NET_VERBOSE=1 lists the scripts, MCASM_NET_ROUNDS sets the fuzz rounds. The parts are independent and can run at the same time once the program is built.
.include "test.inc"
.include "parity.inc"
.set NV_TYPE, 16
.set RG_COUNT, 16
.set TS_COLOR, 8
.set TS_SIZE, 16
.set NSR_JSON, 0
.set NSR_LATENCY, 16
.set NSR_PROTOCOL, 20
.set NSR_ONLINE, 24
.set NSR_MAX, 28
.set NSR_VERSION, 32
.set NSR_MOTD, 96
.set NSR_SPANS, 608
.set NSR_NSPANS, 864
.set NSR_FAVICON, 872
.set NSR_ERROR, 880
.set NSR_SIZE, 896
.set EV_READY, 0x10000
.set EV_CONFIG, 0x10001
; ids.rs play
.set SET_TIME, 116
.set CHAT_ACK, 6
; what a script needs
.set NEW_TAGS_LEN, 13
.set F_CONDUCT, 1
.set F_LATE, 2                      ; the main thread is busy for a while
.set F_TOKEN, 4
.set F_EXPIRED, 8
.set F_SRV, 16
.set F_SRVTCP, 32
.set F_CLOSED, 64
.set F_DATA, 128                    ; check the configuration's data at the end
.set F_RECONF, 256
.set F_QUIET, 512                   ; a recording: nobody waits for echoes
.set F_REAL, 1024                   ; ... and its registries are known
.set FUZZ, 40000                    ; rounds for each state

.zerofill __DATA,__bss,ports,20,2
.zerofill __DATA,__bss,line,1024,4
.zerofill __DATA,__bss,nsr,896,4
.zerofill __DATA,__bss,stream,65536,4
.zerofill __DATA,__bss,packed,2048,4
.zerofill __DATA,__bss,rs,8,3
.zerofill __DATA,__bss,part,8,3
.zerofill __DATA,__bss,verbose,8,3
.zerofill __DATA,__bss,whole,8,3
.zerofill __DATA,__bss,rounds,8,3

.macro ROW name, want, flags=0
    .section __TEXT,__cstring,cstring_literals
La\@: .asciz "\name"
Lb\@: .asciz "\want"
    .section __DATA,__const
    .quad La\@, Lb\@, \flags
.endm
.section __DATA,__const
.p2align 3
rows:                               ; "OK": the server's count and CRC must be ours. Else how the error starts.
    ROW "Plain", "OK", F_DATA
    ROW "Comp", "OK", F_DATA
    ROW "Zero", "OK"
    ROW "Negative", "OK"
    ROW "Enc", "OK", F_DATA
    ROW "Both", "OK"
    ROW "Options", "OK"
    ROW "Split", "OK", F_DATA
    ROW "Merged", "OK", F_DATA
    ROW "EncMerged", "OK", F_DATA
    ROW "Reconf", "OK", F_RECONF
    ROW "Transfer", "OK", F_DATA
    ROW "ConfTransfer", "OK", F_DATA
    ROW "Conduct", "OK", F_CONDUCT
    ROW "Flood", "OK", F_LATE
    ROW "Replay", "OK", F_QUIET | F_REAL
    ROW "EncReplay", "OK", F_QUIET | F_REAL
    ROW "EncSplit", "OK", F_DATA
    ROW "Srv", "OK", F_SRV
    ROW "SrvTcp", "OK", F_SRVTCP
    ROW "Auth", "This server only lets in players who are signed in"
    ROW "Auth", "OK", F_TOKEN
    ROW "Denied", "The sign-in has expired", F_EXPIRED
    ROW "DropHello", "The server closed the connection."
    ROW "DropKey", "The server closed the connection."
    ROW "DropFinished", "The server closed the connection."
    ROW "DropConfig", "The server closed the connection."
    ROW "DropReady", "The server closed the connection."
    ROW "DropPlay", "The server closed the connection."
    ROW "DropLength", "The server closed the connection."
    ROW "Silent", "The server stopped answering."
    ROW "KickLogin", "No entry"
    ROW "KickRaw", "just words"
    ROW "KickConf", "Full"
    ROW "BadZero", "The server sent a packet this client cannot read: an empty packet"
    ROW "BadLength", "The server sent a packet this client cannot read: the packet length"
    ROW "BadSmall", "The server sent a packet this client cannot read: a compressed packet below"
    ROW "BadHuge", "The server sent a packet this client cannot read: a compressed packet above"
    ROW "BadBomb", "The server sent a packet this client cannot read: damaged"
    ROW "BadZip", "The server sent a packet this client cannot read: damaged"
    ROW "BadSize", "The server sent a packet this client cannot read: damaged"
    ROW "BadOver", "The server sent a packet this client cannot read: damaged"
    ROW "BadTrail", "The server sent a packet this client cannot read: the packet is larger"
    ROW "BadKey", "The server sent a packet this client cannot read: a malformed public key"
    ROW "BadPoint", "The server sent a packet this client cannot read: a malformed public key"
    ROW "BadOptions", "The server sent a packet this client cannot read: encryption was enabled"
    ROW "BadComp", "The server sent a packet this client cannot read: compression was enabled"
    ROW "BadBundle", "The server sent a packet this client cannot read: terminal packet"
    ROW "BadCookies", "The server stored more cookies"
    ROW "Plain", "Could not connect to the server: Connection refused", F_CLOSED
    ROW "NameThatIsTooLong", "A player name has"
    .quad 0

.text
.p2align 2
FN _lang_get
    mov x0, #0
    ret

FN _main
    ENTER
    CSTR x0, "MCASM_NET_PART"
    bl _getenv
    cbz x0, 1f
    ldrb w9, [x0]
    ADR x10, part
    str x9, [x10]
1:  CSTR x0, "MCASM_NET_VERBOSE"
    bl _getenv
    ADR x9, verbose
    str x0, [x9]
    MOV32 w10, FUZZ                 ; MCASM_NET_ROUNDS: rounds for each state
    ADR x9, rounds
    str x10, [x9]
    CSTR x0, "MCASM_NET_ROUNDS"
    bl _getenv
    cbz x0, 10f
    bl _atoi
    ADR x9, rounds
    str x0, [x9]
10: ADR x9, part
    ldr x20, [x9]
.macro PART letter, label           ; skips to the label unless this part or everything is asked for
    cmp x20, #0
    mov w9, #\letter
    ccmp x20, x9, #4, ne
    b.ne \label
.endm
    PART 'n', 11f
    bl start_mock
    bl srv_parser
    bl scripts
11: PART 's', 12f
    ADR x9, ports
    ldr w9, [x9]
    cbnz w9, 111f
    bl start_mock
111: bl statuses
    bl stress
12: cmp x20, #'l'                   ; live: only when asked for, it needs a running server
    b.ne 13f
    bl live
    b 3f
13: PART 'f', 3f
    bl fuzz
3:  CSTR x0, "net"
    bl _t_done
    LEAVE

start_mock:
    ENTER 64
    CSTR x0, "exec python3 -B tools/mock_mc_server.py"
    CSTR x1, "r"
    bl _popen
    mov x2, x0
    ADR x0, line
    mov w1, #1024
    bl _fgets
    cbnz x0, 1f
    CSTR x0, "the mock server did not start"
    bl _rt_panic
1:  ADR x9, ports
    add x10, x9, #4
    stp x9, x10, [sp]
    add x9, x9, #8
    add x10, x10, #8
    stp x9, x10, [sp, #16]
    add x9, x9, #8
    str x9, [sp, #32]
    ADR x0, line
    CSTR x1, "%d %d %d %d %d"
    bl _sscanf
    cmp w0, #5
    cset x0, eq
    CHECK "ports", #0
    ADR x20, ports
    ldr w9, [x20, #12]
    ADR x10, _net_test_http
    str x9, [x10]
    ldr w9, [x20, #16]
    ADR x10, _net_test_dns
    str x9, [x10]
    mov x9, #1
    ADR x10, _net_test_timeout
    str x9, [x10]
    mov w9, #7
    ADR x10, _net_view_distance
    str w9, [x10]
    CSTR x0, "build/t_net/resolv.conf"
    ADR x9, _net_test_resolv
    str x0, [x9]
    CSTR x1, "# test\noptions x\nnameserver\nnameserver not-an-address\nnameserver \t127.0.0.1 \n"
    ADR x9, part                    ; the status part needs no name server and may run beside the other
    ldr x9, [x9]
    cmp x9, #'s'
    b.eq 2f
    mov x20, x1
    mov x0, x1
    bl _strlen
    mov x2, x0
    mov x1, x20
    CSTR x0, "build/t_net/resolv.conf"
    bl _rt_write_file
2:  LEAVE

; one(x0 row) -> x0 the error text. Plays one script to its end like a main loop would.
one:
    ENTER 64                        ; 0 id, 8 data, 16 len, 24 header of the CRC, 40 seen
    mov x20, x0
    ldr w21, [x20, #16]             ; flags
    mov x24, #0                     ; packets
    mov x25, #0                     ; CRC
    mov w26, #0                     ; configurations read
    mov w28, #0                     ; 1 while reconfiguring
    ADR x9, _net_join_token
    str xzr, [x9]
    ADR x10, _net_join_uuid
    str xzr, [x10]
    tst w21, #F_TOKEN | F_EXPIRED
    b.eq 1f
    CSTR x11, "mock \"token\""
    CSTR x12, "expired"
    tst w21, #F_TOKEN
    csel x11, x11, x12, ne
    str x11, [x9]
    CSTR x11, "01234567-89AB-cdef-0123-456789abcdef"
    str x11, [x10]
1:  CSTR x0, "127.0.0.1"
    ADR x9, ports
    ldr w1, [x9]
    ldr w10, [x9, #8]
    tst w21, #F_CLOSED
    csel w1, w10, w1, ne
    tst w21, #F_SRV | F_SRVTCP
    b.eq 2f
    CSTR x0, "srv.localhost"
    CSTR x9, "tcp.localhost"
    tst w21, #F_SRV
    csel x0, x0, x9, ne
    MOV32 w1, 25565
2:  ldr x2, [x20]
    CKCALL _net_connect
    bl _rt_time_ns
    MOV64 x9, 15000000000
    add x27, x0, x9                 ; deadline
    tst w21, #F_LATE
    b.eq 3f
    MOV32 w0, 700000
    bl _usleep
3:  mov x0, sp
    add x1, sp, #8
    add x2, sp, #16
    CKCALL _net_poll
    cbnz w0, 5f
    CKCALL _net_state
    cmp w0, #5
    b.eq 9f
    tst w21, #F_CONDUCT
    b.eq 4f
    CKCALL _net_conduct
    cbz x0, 4f
    CSTR x1, "be nice"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "conduct", #0
    CKCALL _net_conduct_accept
4:  bl _rt_time_ns
    cmp x0, x27
    b.hi 8f
    mov w0, #100
    bl _usleep
    b 3b
5:  ldr w22, [sp]
    MOV32 w9, EV_READY
    cmp w22, w9
    b.ne 6f
    add w26, w26, #1
    mov w28, #0
    b 3b
6:  MOV32 w9, EV_CONFIG
    cmp w22, w9
    b.ne 7f
    mov w28, #1
    mov w0, #CHAT_ACK               ; nothing may be sent now
    mov x1, sp
    mov x2, #1
    CKCALL _net_send
    cmn w0, #1
    cset x0, eq
    CHECK "send while reconfiguring", x26
    b 3b
7:  cmp w28, #0
    cset x0, eq
    CHECK "play packet before its configuration", x24
    cmp w26, #0
    cset x0, ne
    CHECK "play packet before any configuration", x24
    add x24, x24, #1
    ldr x9, [sp, #16]
    str w22, [sp, #24]
    stur x9, [sp, #28]
    mov x0, x25
    add x1, sp, #24
    mov w2, #12
    bl _crc32
    ldr x1, [sp, #8]
    ldr w2, [sp, #16]
    cbz w2, 71f                     ; crc32(crc, NULL, 0) starts over
    bl _crc32
71: mov x25, x0
    cmp w22, #SET_TIME
    b.ne 3b
    tst w21, #F_QUIET
    b.ne 3b
    mov w0, #CHAT_ACK
    ldp x1, x2, [sp, #8]
    CKCALL _net_send
    cmp w0, #0
    cset x0, eq
    CHECK "send", x24
    b 3b
8:  ldr x0, [x20]
    CHECK "script took too long", #0
    mov x0, #0
    CHECK "timeout", #0
9:  CKCALL _net_error
    mov x23, x0
    ldr x9, [x20, #8]
    ldrh w9, [x9]
    mov w10, #0x4b4f                ; "OK"
    cmp w9, w10
    b.ne 91f
    ldr w9, [x23]
    MOV32 w10, 0x50494b53           ; "SKIP"
    cmp w9, w10
    b.eq 98f
    stp x24, x25, [sp]
    ADR x0, line
    mov x1, #1024
    CSTR x2, "OK %ld %08lx"
    bl _snprintf
    ADR x1, line
    mov x0, x23
    bl _strcmp
    b 92f
91: ldr x0, [x20, #8]
    bl _strlen
    mov x2, x0
    mov x0, x23
    ldr x1, [x20, #8]
    bl _strncmp
92: cbz w0, 93f
    ldr x9, [x20]
    stp x9, x23, [sp]
    ldr x9, [x20, #8]
    stp x9, x24, [sp, #16]
    CSTR x0, "%s ended with '%s', not '%s' (%ld packets)\n"
    bl _printf
    mov x0, #0
    CHECK "script", #0
93: tst w21, #F_DATA
    b.eq 94f
    bl config_data
94: tst w21, #F_REAL
    b.eq 941f
    bl real_data
941: tst w21, #F_RECONF
    b.eq 98f
    cmp w26, #4
    cset x0, eq
    CHECK "reconfigurations", x26
    CSTR x0, "mock:second"
    CKCALL _net_feature
    CHECK "features after reconfiguring", #0
    CSTR x0, "vanilla"
    CKCALL _net_feature
    cmp w0, #0
    cset x0, eq
    CHECK "features after reconfiguring", #1
    CSTR x0, "mock:colors"
    CKCALL _net_reg
    cmp x0, #0
    cset x0, ne
    CHECK "registries after reconfiguring", #0
98: ADR x9, verbose
    ldr x9, [x9]
    cbz x9, 99f
    ldr x9, [x20]
    stp x9, x24, [sp]
    str x23, [sp, #16]
    CSTR x0, "%-13s %7ld packets: %s\n"
    bl _printf
99: LEAVE

; what a separate parser finds in the recording of the Horizon server
.macro REGIS name, count, entry, id
    CSTR x0, "\name"
    CKCALL _net_reg
    mov x20, x0
    cbz x0, 1f
    ldr w9, [x0, #RG_COUNT]
    cmp w9, #\count
    cset x0, eq
1:  CHECK "recorded \name", #0
    mov x0, x20
    CSTR x1, "\entry"
    CKCALL _net_reg_index
    cmp w0, #\id
    cset x0, eq
    CHECK "recorded \entry", x0
.endm
.macro TAGIS reg
    CSTR x0, "\reg"
    CSTR x1, "logs"
    mov x2, sp
    str wzr, [sp]
    CKCALL _net_tag
    ldr w9, [sp]
    cmp w9, #48
    cset x0, eq
    CHECK "recorded logs of \reg", x9
.endm
real_data:
    ENTER 16
    REGIS "worldgen/biome", 68, "badlands", 0
    REGIS "dimension_type", 4, "overworld", 0
    REGIS "block_sound_set", 138, "amethyst_block", 0
    REGIS "enchantment", 43, "aqua_affinity", 0
    TAGIS "block"
    TAGIS "item"
    LEAVE

; the data of config_data() in the mock
config_data:
    ENTER 80
    CSTR x0, "mock:colors"
    CKCALL _net_reg
    mov x20, x0
    cbz x0, 1f
    ldr w9, [x20, #RG_COUNT]
    cmp w9, #4
    cset x0, eq
1:  CHECK "registry", #0
    cbz x20, 9f
    mov x0, x20
    mov w1, #0
    mov x2, sp
    CKCALL _net_reg_entry
    mov w21, w1
    CSTR x1, "minecraft:red"
    bl _strcmp
    cmp w0, #0
    ccmp w21, #1, #0, eq
    cset x0, eq
    CHECK "registry entry", #0
    add x0, sp, #0
    mov x1, sp
    CSTR x2, "v"
    bl _nbtr_get
    mov x0, sp
    bl _nbtr_int
    cmp x0, #7
    cset x0, eq
    CHECK "registry value", #0
    mov x0, x20
    mov w1, #1
    mov x2, sp
    CKCALL _net_reg_entry
    cmp w1, #0
    cset x0, eq
    CHECK "registry entry", #1
    mov x0, x20
    CSTR x1, "blue"
    CKCALL _net_reg_index
    cmp w0, #2
    cset x0, eq
    CHECK "registry index", #2
    mov x0, x20
    CSTR x1, "minecraft:late"
    CKCALL _net_reg_index
    cmp w0, #3
    cset x0, eq
    CHECK "registry index", #3
    mov x0, x20
    CSTR x1, "colors"
    CKCALL _net_reg_index
    cmn w0, #1
    cset x0, eq
    CHECK "registry index", #-1
    mov x0, x20
    mov w1, #4
    mov x2, sp
    CKCALL _net_reg_entry
    cmp x0, #0
    cset x0, eq
    CHECK "registry entry", #4
    CSTR x0, "block"
    CSTR x1, "minecraft:logs"
    mov x2, sp
    CKCALL _net_tag
    cbz x0, 2f
    ldr w9, [sp]
    ldp w10, w11, [x0]
    ldr w12, [x0, #8]
    cmp w9, #3
    ccmp w10, #5, #0, eq
    mov w13, #300
    ccmp w11, w13, #0, eq
    ccmp w12, #7, #0, eq
    cset x0, eq
2:  CHECK "tag", #0
    CSTR x0, "minecraft:item"
    CSTR x1, "logs"
    mov x2, sp
    CKCALL _net_tag
    cbz x0, 3f
    ldr w9, [x0]
    cmp w9, #9
    cset x0, eq
3:  CHECK "tag", #1
    ; UPDATE_TAGS in play: replaces the tags of the registries it names
    ADR x0, new_tags
    mov x1, #NEW_TAGS_LEN
    CKCALL _net_tags_apply
    cmp w0, #0
    cset x0, eq
    CHECK "tags apply", #0
    CSTR x0, "item"
    CSTR x1, "logs"
    mov x2, sp
    CKCALL _net_tag
    cmp x0, #0
    cset x0, eq
    CHECK "tags apply", #1
    CSTR x0, "block"
    CSTR x1, "logs"
    mov x2, sp
    CKCALL _net_tag
    cmp x0, #0
    cset x0, ne
    CHECK "tags apply", #2
    ADR x0, new_tags
    mov x1, #NEW_TAGS_LEN - 1
    CKCALL _net_tags_apply
    cmn w0, #1
    cset x0, eq
    CHECK "tags apply", #3
    CSTR x0, "minecraft:vanilla"
    CKCALL _net_feature
    CHECK "feature", #0
    ADR x0, line
    mov x1, #64
    CKCALL _net_brand
    ADR x0, line
    CSTR x1, "renamed"
    bl _strcmp
    mov w21, w0
    ADR x0, line
    CSTR x1, "mockery"
    bl _strcmp
    mul w0, w0, w21
    cmp w0, #0
    cset x0, eq
    CHECK "brand", #0
    ADR x0, line
    CKCALL _net_uuid
    CHECK "uuid", #0
9:  LEAVE
.section __TEXT,__const
new_tags: .byte 1, 4
    .ascii "item"
    .byte 1, 3
    .ascii "new"
    .byte 1, 3
.text
.p2align 2

; ---------------------------------------------------------------- a real server
; Asks for its status, joins as MCASM_NET_NAME, answers what a player has to answer (ids.rs, play:
; accept_teleportation, chunk_batch_received, player_loaded, client_tick_end), stays MCASM_NET_SECONDS, leaves.
.set P_BATCH_END, 12
.set P_CHUNK, 47
.set P_LOGIN, 51
.set P_POSITION, 74
.set S_TELEPORTED, 0
.set S_BATCH, 11
.set S_TICK, 13
.set S_LOADED, 44
.macro SAY text, a=xzr, b=xzr, c=xzr
    stp \a, \b, [sp, #-32]!
    str \c, [sp, #16]
    CSTR x0, "\text"
    bl _printf
    add sp, sp, #32
    mov x0, #0
    bl _fflush
.endm
live:
    ENTER 128                       ; 0 id, 8 data, 16 len, 24 port, 32 name, 40 start, 48 body
    CSTR x0, "MP_PORT"
    bl _getenv
    cbz x0, 9f
    bl _atoi
    str x0, [sp, #24]
    mov w1, w0
    CSTR x0, "127.0.0.1"
    bl ask
    mov x20, x1
    cmp w0, #1
    cset x0, eq
    CHECK "live status", #0
    ADR x9, nsr
    add x10, x9, #NSR_VERSION
    add x11, x9, #NSR_MOTD
    ldr w12, [x9, #NSR_PROTOCOL]
    SAY "status: version '%s', text '%s', protocol %ld\n", x10, x11, x12
    mov x0, x20
    CKCALL _net_status_free
    ADR x9, _net_view_distance
    mov w10, #6
    str w10, [x9]
    CSTR x0, "MCASM_NET_NAME"
    bl _getenv
    CSTR x9, "AsmLive"
    cmp x0, #0
    csel x0, x0, x9, ne
    str x0, [sp, #32]
    CSTR x0, "MCASM_NET_SECONDS"
    bl _getenv
    mov x28, #50
    cbz x0, 1f
    bl _atoi
    mov x28, x0
1:  bl _rt_time_ns
    str x0, [sp, #40]
    MOV32 x9, 1000000000
    madd x28, x28, x9, x0           ; when to leave
    mov x27, x0                     ; next tick
    mov w21, #0                     ; last state
    mov x22, #0                     ; chunks
    mov x23, #0                     ; batches
    mov x24, #0                     ; packets
    mov w25, #0                     ; 1 login seen, 2 placed, 4 loaded
    CSTR x0, "127.0.0.1"
    ldr w1, [sp, #24]
    ldr x2, [sp, #32]
    CKCALL _net_connect
2:  CKCALL _net_state
    cmp w0, w21
    b.eq 3f
    mov w21, w0
    bl _rt_time_ns
    ldr x9, [sp, #40]
    sub x0, x0, x9
    MOV32 x9, 1000000
    udiv x10, x0, x9
    SAY "%6ld ms: state %ld\n", x10, x21
    cmp w21, #5
    b.eq 7f
3:  mov x0, sp
    add x1, sp, #8
    add x2, sp, #16
    CKCALL _net_poll
    cbz w0, 6f
    ldr w9, [sp]
    ldr x10, [sp, #8]
    lsr w11, w9, #16
    cbnz w11, 3b
    add x24, x24, #1
    cmp w9, #P_LOGIN
    b.eq 31f
    cmp w9, #P_CHUNK
    b.eq 32f
    cmp w9, #P_BATCH_END
    b.eq 33f
    cmp w9, #P_POSITION
    b.eq 34f
    b 3b
31: orr w25, w25, #1
    b 3b
32: add x22, x22, #1
    b 3b
33: add x23, x23, #1
    MOV32 w9, 0x0000a041            ; 20.0 chunks a tick, big-endian
    str w9, [sp, #48]
    mov w0, #S_BATCH
    add x1, sp, #48
    mov x2, #4
    CKCALL _net_send
    cmp w0, #0
    cset x0, eq
    CHECK "live chunk answer", x23
    tbnz w25, #2, 3b
    tbz w25, #1, 3b
    orr w25, w25, #4
    mov w0, #S_LOADED
    add x1, sp, #48
    mov x2, #0
    CKCALL _net_send
    b 3b
34: ; VarInt id, position, motion, yaw, pitch, relative flags -> id, position, yaw, pitch
    mov x11, #0
35: ldrb w12, [x10], #1
    add x13, sp, #48
    strb w12, [x13, x11]
    add x11, x11, #1
    tbnz w12, #7, 35b
    ldr w12, [x10, #56]             ; the first one is absolute
    cmp w12, #0
    cset x0, eq
    add x13, x13, x11
    ldp x14, x15, [x10]
    stp x14, x15, [x13]
    ldr x14, [x10, #16]
    ldr x15, [x10, #48]
    stp x14, x15, [x13, #16]
    add x20, x11, #32
    CHECK "live teleport", x24
    mov w0, #S_TELEPORTED
    add x1, sp, #48
    mov x2, x20
    CKCALL _net_send
    orr w25, w25, #2
    b 3b
6:  bl _rt_time_ns
    cmp x0, x28
    b.hs 7f
    cmp x0, x27
    b.lo 61f
    MOV32 x9, 50000000
    add x27, x0, x9
    cmp w21, #4
    b.ne 61f
    mov w0, #S_TICK
    add x1, sp, #48
    mov x2, #0
    CKCALL _net_send
61: mov w0, #1000
    bl _usleep
    b 2b
7:  CKCALL _net_state
    mov w21, w0
    CKCALL _net_error
    mov x20, x0
    SAY "before leaving: state %ld, error '%s', stage bits %ld\n", x21, x20, x25
    ADR x9, _net_test_alive
    ldr x26, [x9]
    SAY "%ld play packets, %ld chunks, %ld batches\n", x24, x22, x23
    SAY "%ld keep-alives answered\n", x26
    cmp w21, #4
    ccmp w25, #7, #0, eq
    cset x0, eq
    CHECK "live still playing", x21
    cmp x22, #100
    cset x0, hi
    CHECK "live chunks", x22
    CSTR x0, "worldgen/biome"
    CKCALL _net_reg
    cbz x0, 71f
    ldr w0, [x0, #RG_COUNT]
71: CHECK "live registries", x0
    CSTR x0, "block"
    CSTR x1, "logs"
    add x2, sp, #48
    CKCALL _net_tag
    CHECK "live tags", x0
    CKCALL _net_close
    CKCALL _net_state
    cmp w0, #0
    cset x0, eq
    CHECK "live closed", #0
    mov w20, #200
8:  ADR x9, _net_test_live          ; the threads end by themselves
    ldr x9, [x9]
    cbz x9, 81f
    mov w0, #10000
    bl _usleep
    subs w20, w20, #1
    b.ne 8b
81: cmp w20, #0
    cset x0, ne
    CHECK "live threads ended", #0
    LEAVE
9:  mov x0, #0
    CHECK "live needs MP_PORT", #0
    LEAVE

scripts:
    ENTER 16
    ADR x20, rows
1:  ldr x9, [x20]
    cbz x9, 2f
    bl _rt_time_ns
    mov x21, x0
    mov x0, x20
    bl one
    bl _rt_time_ns
    sub x0, x0, x21
    MOV32 x9, 1000000
    udiv x0, x0, x9
    cmp x0, #800
    b.lo 11f
    ldr x9, [x20]
    stp x9, x0, [sp]
    CSTR x0, "%s: %ld ms\n"
    bl _printf
11: add x20, x20, #24
    b 1b
2:  CKCALL _net_close
    CKCALL _net_close
    CKCALL _net_state
    cmp w0, #0
    cset x0, eq
    CHECK "closed", #0
    LEAVE

; ---------------------------------------------------------------- server list
; ask(x0 host, w1 port) -> _net_status_poll's answer in nsr; x1 = handle, still open
ask:
    ENTER
    CKCALL _net_status
    mov x20, x0
    mov w21, #0
1:  mov x0, x20
    ADR x1, nsr
    CKCALL _net_status_poll
    cbnz w0, 2f
    mov w0, #1000
    bl _usleep
    add w21, w21, #1
    mov w9, #5000
    cmp w21, w9
    b.lo 1b
    mov w0, #0
2:  mov x1, x20
    LEAVE
.macro NSRIS off, want
    ldr w9, [x21, #\off]
    mov w10, #\want
    cmp w9, w10
    cset x0, eq
    CHECK "status \off", #0
.endm
statuses:
    ENTER 16
    ADR x21, nsr
    CSTR x0, "localhost"
    ADR x9, ports
    ldr w1, [x9]
    bl ask
    mov x20, x1
    cmp w0, #1
    cset x0, eq
    CHECK "status", #0
    NSRIS NSR_PROTOCOL, 779
    NSRIS NSR_ONLINE, 3
    NSRIS NSR_MAX, 20
    NSRIS NSR_NSPANS, 3
    ldr w9, [x21, #NSR_LATENCY]
    sub w9, w9, #30
    cmp w9, #200
    cset x0, lo
    CHECK "status latency", x9
    add x0, x21, #NSR_VERSION
    CSTR x1, "mock 1"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "status version", #0
    add x0, x21, #NSR_MOTD
    CSTR x1, "A mock for localhost"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "status motd", #0
    ldr w9, [x21, #NSR_SPANS + TS_SIZE + TS_COLOR]
    MOV32 w10, 0xFFAA00
    cmp w9, w10
    cset x0, eq
    CHECK "status color", #0
    ldr x0, [x21, #NSR_FAVICON]
    cbz x0, 1f
    CSTR x1, "AAAA"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
1:  CHECK "status favicon", #0
    mov x0, x20
    CKCALL _net_status_free
    ; the second port: nonsense, no word at all, no answer, no pong
    mov x22, #0
2:  CSTR x0, "127.0.0.1"
    ADR x9, ports
    ldr w1, [x9, #4]
    bl ask
    mov x20, x1
    cmn w0, #1
    cset x0, eq
    CHECK "broken status", x22
    ldr x0, [x21, #NSR_ERROR]
    cbz x0, 3f
    cbz x22, 3f
    mov x23, x0
    CSTR x1, "The server closed the connection."
    bl _strcmp
    cbz w0, 21f
    cmp x22, #1                     ; our request was never read there, so the kernel may send a reset
    b.ne 21f
    mov x0, x23
    CSTR x1, "The connection broke: Connection reset by peer"
    bl _strcmp
21: cmp w0, #0
    cset x0, eq
3:  CHECK "broken status error", x22
    mov x0, x20
    CKCALL _net_status_free
    add x22, x22, #1
    cmp x22, #4
    b.lo 2b
    ; texts that do not fit are cut between characters, numbers that do not fit are not shown
    CSTR x0, "127.0.0.1"
    ADR x9, ports
    ldr w1, [x9, #4]
    bl ask
    mov x20, x1
    cmp w0, #1
    cset x0, eq
    CHECK "long status", #0
    NSRIS NSR_PROTOCOL, 779
    NSRIS NSR_ONLINE, -1
    NSRIS NSR_MAX, -1
    NSRIS NSR_NSPANS, 16
    add x0, x21, #NSR_VERSION
    bl _strlen
    cmp x0, #63                     ; x and 31 letters of two bytes
    cset x0, eq
    CHECK "long status version", #0
    add x0, x21, #NSR_MOTD
    bl _strlen
    mov x22, x0
    sub x9, x0, #505
    cmp x9, #7
    cset x0, lo
    CHECK "long status motd", x22
    ldr w9, [x21, #NSR_SPANS + 15 * TS_SIZE]
    ldr w10, [x21, #NSR_SPANS + 15 * TS_SIZE + 4]
    add w9, w9, w10
    cmp w9, w22
    cset x0, ls
    CHECK "long status spans", x9
    mov x0, x20
    CKCALL _net_status_free
    CSTR x0, "127.0.0.1"
    ADR x9, ports
    ldr w1, [x9, #8]
    bl ask
    mov x20, x1
    cmn w0, #1
    cset x0, eq
    CHECK "status", #2
    ldr x0, [x21, #NSR_ERROR]
    CSTR x1, "Could not connect to the server: Connection refused"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "status error", #2
    mov x0, x20
    CKCALL _net_status_free
    mov x0, #0
    CKCALL _net_status_free
    LEAVE

; ---------------------------------------------------------------- leaving at any moment
stress:
    ENTER 32
    mov w0, #0
    bl _dup
    mov w24, w0
    bl _close
    mov w20, #300
1:  ADR x9, ports
    ldr w1, [x9]
    CSTR x0, "127.0.0.1"
    CSTR x2, "Comp"
    CSTR x9, "Transfer"
    CSTR x10, "Both"
    CSTR x11, "EncSplit"
    tst w20, #1
    csel x2, x2, x9, eq
    csel x10, x10, x11, eq
    tst w20, #2
    csel x2, x2, x10, eq
    bl _net_connect
    CSTR x0, "127.0.0.1"
    ADR x9, ports
    ldr w1, [x9]
    bl _net_status
    mov x21, x0
    mov w22, #0
2:  mov x0, sp
    add x1, sp, #8
    add x2, sp, #16
    bl _net_poll
    mov w0, #50
    bl _usleep
    add w22, w22, #1
    mov w9, #97
    mul w9, w9, w20
    ubfx w9, w9, #0, #7
    cmp w22, w9
    b.lo 2b
    mov x0, x21
    bl _net_status_free
    bl _net_close
    subs w20, w20, #1
    b.ne 1b
    mov w20, #300                   ; every thread ends and frees its memory
3:  ADR x9, _net_test_live
    ldr x21, [x9]
    cbz x21, 4f
    mov w0, #10000
    bl _usleep
    subs w20, w20, #1
    b.ne 3b
4:  cmp x21, #0
    cset x0, eq
    CHECK "connections left over", x21
    mov w0, #0
    bl _dup
    mov w20, w0
    bl _close
    cmp w20, w24
    cset x0, eq
    CHECK "descriptors left over", x20
    LEAVE

; ---------------------------------------------------------------- DNS replies (resolver/dns.rs tests)
; unhex(x0 out, x1 hex digits, spaces allowed) -> x0 bytes
unhex:
    mov x9, x0
    mov w12, #0
    mov w13, #0
1:  ldrb w10, [x1], #1
    cbz w10, 9f
    cmp w10, #' '
    b.eq 1b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 2f
    sub w11, w10, #'a' - 10
2:  orr w12, w11, w12, lsl #4
    eor w13, w13, #1
    cbnz w13, 1b
    strb w12, [x9], #1
    mov w12, #0
    b 1b
9:  sub x0, x9, x0
    ret
.macro SRV hex, want
    ADR x0, stream
    CSTR x1, "\hex"
    bl unhex
    mov x1, x0
    ADR x0, stream
    mov w2, #0x1234
    ADR x3, line
    add x4, sp, #0
    CKCALL _net_srv_parse
    cmp w0, #\want
    cset x0, eq
    CHECK "srv \hex", #0
.endm
srv_parser:
    ENTER 16
    ; question a.b, then a CNAME, two SRV records; the first one counts, its target is compressed
    ADR x0, stream
    CSTR x1, "1234 8180 0001 0003 0000 0000 0161016200 0021 0001 c00c 0005 0001 00000000 0002 c00c c00c 0021 0001 0000003c 000a 0000 0005 6372 0178 c00c c00c 0021 0001 0000003c 0009 0000 0005 0001 017900"
    bl unhex
    mov x20, x0
    mov x1, x0
    ADR x0, stream
    mov w2, #0x1234
    ADR x3, line
    mov x4, sp
    CKCALL _net_srv_parse
    mov w21, w0
    ADR x0, line
    CSTR x1, "x.a.b."
    bl _strcmp
    ldr w9, [sp]
    MOV32 w10, 0x6372
    cmp w0, #0
    ccmp w21, #1, #0, eq
    ccmp w9, w10, #0, eq
    cset x0, eq
    CHECK "srv", #0
    ; every truncation before the end of the first record is unusable
    mov x22, #57
1:  sub x22, x22, #1
    ADR x0, stream
    mov x1, x22
    mov w2, #0x1234
    ADR x3, line
    mov x4, sp
    CKCALL _net_srv_parse
    cmn w0, #1
    cset x0, eq
    CHECK "srv cut", x22
    cbnz x22, 1b
    SRV "1235 8180 0000 0000 0000 0000", -1
    SRV "1234 0100 0000 0000 0000 0000", -1
    SRV "1234 8183 0000 0000 0000 0000", 0
    SRV "1234 8182 0000 0000 0000 0000", -1
    SRV "1234 8180 0000 0000 0000 0000", 0
    SRV "1234 8380 0000 0000 0000 0000", -2
    SRV "1234 8180 0000 0001 0000 0000 00 0021 0001 00000000 0008 0000 0000 0001 c01d", -1
    SRV "1234 8180 0000 0001 0000 0000 00 0021 0001 00000000 0008 0000 0000 0001 c030", -1
    SRV "1234 8180 0000 0001 0000 0000 00 0021 0001 00000000 0007 0000 0000 0001 00", 0
    LEAVE

; ---------------------------------------------------------------- damaged streams
rnd:
    ADR x9, rs
    ldr x0, [x9]
    eor x0, x0, x0, lsl #13
    eor x0, x0, x0, lsr #7
    eor x0, x0, x0, lsl #17
    str x0, [x9]
    ret
below:                              ; x0 n -> 0..n-1
    stp x29, x30, [sp, #-16]!
    mov x10, x0
    bl rnd
    udiv x11, x0, x10
    msub x0, x11, x10, x0
    ldp x29, x30, [sp], #16
    ret
.macro SEED hex
    .section __TEXT,__cstring,cstring_literals
Lsd\@: .asciz "\hex"
    .section __DATA,__const
    .quad Lsd\@
.endm
.section __DATA,__const
.p2align 3
seeds0:                             ; id and body
    SEED "00 0d 7b2274657874223a2268 69227d"
    SEED "01 0000000000000001 04 6d6f636b 2c 302a300506032b656e032100 0102030405060708091011121314151617181920212223242526272829303132 00"
    SEED "02 00112233445566778899aabbccddeeff 04 54657374 01 0174 0176 01 0173 00112233445566778899aabbccddeeff 00"
    SEED "03 0a"
    SEED "04 05 03 613a62 0102"
    SEED "05 03 613a62"
    SEED "06 02"
    SEED "06 01"
seeds1:
    SEED "00 03 613a62"
    SEED "01 0f 6d696e6563726166743a6272616e64 04 6d6f636b"
    SEED "02 0a 08 0004 74657874 0002 6869 00"
    SEED "03"
    SEED "04 0000000000000001"
    SEED "05 00000001"
    SEED "07 03 613a62 03 0172 01 0a 03 0001 76 00000007 00 0167 00 0162 01 08 0001 62"
    SEED "09 00112233445566778899aabbccddeeff 0175 00 01 01 08 0001 3f"
    SEED "0b 03 613a63 03 010203"
    SEED "0c 01 68 dd c701"
    SEED "0d 02 0161 03 623a63"
    SEED "0e 02 0162 02 016c 03 05 ac02 07 0165 00 0169 01 016c 01 09"
    SEED "0f 02 09 6d696e656372616674 04 636f7265 06 32362e342e31 01 61 01 62 01 63"
    SEED "14 02 6f6b"
    SEED "11 01 01 00 01 75"
    SEED "13 0a 00"
seeds2:
    SEED "00"
    SEED "00"
    SEED "2e 0000000000000001"
    SEED "3f 00000001"
    SEED "16 03 613a62"
    SEED "7b 03 613a63 03 010203"
    SEED "53 00112233445566778899aabbccddeeff 0175 00 01 01 08 0001 3f"
    SEED "8501 01 68 dd c701"
    SEED "21 0a 08 0004 74657874 0002 6869 00"
    SEED "79"
    SEED "19 0f 6d696e6563726166743a6272616e64 04 6d6f636b"
    SEED "05 0102030405"
    SEED "03"
    SEED "07 03 613a62 01 0172 00"
    SEED "0e 01 0162 01 016c 01 05"
    SEED "52 00"
seeds3:
    SEED "00 5f 7b2276657273696f6e223a7b226e616d65223a2261222c2270726f746f636f6c223a3737397d2c22706c6179657273223a7b226f6e6c696e65223a332c226d6178223a397d2c226465736372697074696f6e223a7b2274657874223a226869227d7d"
    SEED "00 29 7b226465736372697074696f6e223a5b2261222c7b2274657874223a2262222c22626f6c64223a747275657d5d7d"
    SEED "00 1f 7b2266617669636f6e223a22646174613a696d6167652f706e673b6261227d20"
    SEED "00 02 7b7d"
    SEED "01 0000000000000001"
    SEED "02"
    SEED "01 00"
    SEED "00 12 7b2276657273696f6e223a5b312c325d7d2020"
seed_tables: .quad seeds0, seeds1, seeds2, seeds3
.text
.p2align 2
fuzz:
    ENTER 512 + 16
    ADR x9, rs
    MOV64 x10, 0xdeadbeefcafe1234
    str x10, [x9]
    mov w19, #0                     ; state
1:  ADR x9, rounds
    ldr x20, [x9]
    ADR x9, whole
    str xzr, [x9]
2:  ADR x21, stream                 ; end of the stream
    mov w0, #8
    bl below
    add w22, w0, #1                 ; packets
    bl rnd
    and w28, w0, #7                 ; 0: frames of a compressed connection
3:  mov w0, #16
    mov w9, #8
    cmp w19, #0
    ccmp w19, #3, #4, ne
    csel w0, w9, w0, eq
    mov w0, w0
    bl below
    ADR x9, seed_tables
    ldr x9, [x9, w19, uxtw #3]
    ldr x1, [x9, x0, lsl #3]
    mov x0, sp
    bl unhex
    mov x23, x0
    ; damage it: change, cut or repeat bytes
    mov w0, #4
    bl below
    mov w24, w0
4:  cbz w24, 6f
    sub w24, w24, #1
    cbz x23, 6f
    mov x0, x23
    bl below
    mov x25, x0
    bl rnd
    mov x9, sp
    ubfx w10, w0, #8, #2
    cbz w10, 5f
    cmp w10, #3
    b.eq 41f
    tst w0, #0x1000                 ; a lost limit is worth more than any byte
    mov w11, #0xff
    csel w0, w0, w11, ne
    strb w0, [x9, x25]
    b 4b
41: ; cut
    mov x23, x25
    b 4b
5:  cmp x23, #250
    b.hs 4b
    add x0, x9, x25                 ; repeat from there
    mov x26, x0
    add x0, x9, x23
    mov x1, x26
    sub x2, x23, x25
    add x23, x23, x2
    bl _memcpy
    b 4b
6:  ; the frame. Compressed connections have threshold 8: a smaller packet stays as it is
    cbnz w28, 60f
    ADR x25, packed
    strb wzr, [x25]
    add x0, x25, #1
    mov x1, sp
    mov x2, x23
    cmp x23, #8
    b.lo 601f
    mov w9, w23
    mov x10, x25
    cmp w9, #127
    b.ls 602f
    orr w11, w9, #0x80
    strb w11, [x10], #1
    lsr w9, w9, #7
602: strb w9, [x10], #1
    mov x26, x10
    mov x9, #1000
    str x9, [sp, #512]
    mov x0, x10
    add x1, sp, #512
    mov x2, sp
    mov x3, x23
    mov w4, #1
    bl _compress2
    ldr x9, [sp, #512]
    add x9, x9, x26
    sub x23, x9, x25
    bl rnd                          ; sometimes the compressed bytes are damaged as well
    tst w0, #0xf00
    b.ne 603f
    mov x0, x23
    bl below
    strb w0, [x25, x0]
    b 603f
601: bl _memcpy
    add x23, x23, #1
603: mov x24, x25
    b 604f
60: mov x24, sp
604: mov x9, x23
    cmp x9, #127
    b.hi 61f
    strb w9, [x21], #1
    b 62f
61: orr w10, w9, #0x80
    lsr w9, w9, #7
    strb w10, [x21], #1
    strb w9, [x21], #1
62: mov x0, x21
    mov x1, x24
    mov x2, x23
    bl _memcpy
    add x21, x21, x23
    subs w22, w22, #1
    b.ne 3b
    ; now and then a byte of the framing
    bl rnd
    tst w0, #0x700
    b.ne 7f
    ADR x9, stream
    sub x0, x21, x9
    bl below
    mov x25, x0
    bl rnd
    ADR x9, stream
    strb w0, [x9, x25]
7:  mov w0, w19
    mov w9, #0x900                  ; threshold 8
    cmp w28, #0
    csel w9, w9, wzr, eq
    orr w0, w0, w9
    ADR x1, stream
    sub x2, x21, x1
    bl _net_test_feed
    cbnz x0, 71f
    ADR x9, whole
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
71: subs w20, w20, #1
    b.ne 2b
    ADR x9, rounds
    ldr x9, [x9]
    ADR x10, whole
    ldr x10, [x10]
    stp x19, x9, [sp, #-32]!
    str x10, [sp, #16]
    CSTR x0, "fuzz: state %ld, %ld damaged streams, %ld read to their end\n"
    bl _printf
    add sp, sp, #32
    add w19, w19, #1
    cmp w19, #4
    b.lo 1b
    ADR x9, _net_test_live
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "fuzz left something", #0
    LEAVE
