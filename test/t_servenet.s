; servenet.s from the main thread's side: every call keeps the registers it has to keep, on a slot that is in use and on
; one that is not; and who may open. Everything a client sees is tested by test/serve_client.py (heads.py: serve_client).
; Build: ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh servenet netbuf netcrypt nbt rng json http pack item ../test/stub_owner
; Needs build/pack/26.4.1.pack.
.include "test.inc"
.zerofill __DATA,__bss,so,64,4
.zerofill __DATA,__bss,wb,32,4
.zerofill __DATA,__bss,sa,32,4
.zerofill __DATA,__bss,back,64,4
.section __TEXT,__const
hello: .byte 8, 0, 0x8b, 6, 1, 'a', 0, 0, 1, 1, 0       ; a handshake for the server list, 779, and its question
.text
.macro IS what, value
    cmp w0, #\value
    cset w0, eq
    CHECK "\what", xzr
.endm
; why(x0 part of the text) -> w0 1 when _sn_error has it
why:
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    GOT x0, _sn_error
    ldr x0, [x0]
    cbz x0, 1f
    bl _strstr
    cmp x0, #0
    cset w0, ne
1:  ldp x29, x30, [sp], #16
    ret
FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP servenet: no build/pack/26.4.1.pack"
    bl _puts
    b 9f
1:  ADR x19, so
    CSTR x9, "words"
    str x9, [x19, #16]
    CSTR x9, "Host"
    str x9, [x19, #24]
    mov w9, #1
    str w9, [x19, #4]
    mov w9, #256
    str w9, [x19, #12]
    ; closed: nothing to do, and nothing breaks
    CKCALL _sn_running
    IS "closed at first", 0
    CKCALL _sn_close
    CKCALL _sn_flush
    mov w0, #3
    CKCALL _sn_state
    IS "no one there", 0
    ; who may open
    GOT x20, _owner
.irp v, 0, 2, -1
    mov w9, #\v
    str w9, [x20]
    mov x0, x19
    CKCALL _sn_open
    IS "not without owning the game", -1
    CSTR x0, "owns the game"
    bl why
    IS "and it says so", 1
.endr
    mov w9, #1
    str w9, [x20]
    mov x0, x19
    CKCALL _sn_open
    mov w21, w0
    cmp w0, #0
    cset w0, gt
    CHECK "opens", xzr
    CKCALL _sn_running
    IS "runs", 1
    mov x0, x19
    CKCALL _sn_open
    IS "not twice", -1
    CSTR x0, "open already"
    bl why
    IS "says that too", 1
    CKCALL _sn_running
    IS "and the first one goes on", 1
    CSTR x0, "other words"
    CKCALL _sn_motd
    ; calls for a slot nobody is in
    mov w0, #5
    CKCALL _sn_conn
    mov x22, x0
    mov w0, #4
    CKCALL _sn_conn
    sub x0, x22, x0
    cmp x0, #512
    cset w0, hi
    CHECK "a record for each", xzr
    mov w0, #5
    CKCALL _sn_accept
    IS "nobody to accept", 0
    mov w0, #5
    ADR x1, wb
    CKCALL _sn_take
    IS "nothing to take", 0
    mov w0, #5
    ADR x1, hello
    mov x2, #5
    CKCALL _sn_send
    mov w0, #5
    CSTR x1, "{\"text\":\"x\"}"
    CKCALL _sn_kick
    CKCALL _sn_flush
    mov w0, #5
    CKCALL _sn_release
    IS "nobody to release", 0
    mov w0, #5
    CKCALL _sn_state
    IS "still nobody", 0
    ; somebody asks for the list
    mov w0, #2
    mov w1, #1
    mov w2, #0
    bl _socket
    mov w23, w0
    ADR x22, sa
    mov w9, #0x0210
    strh w9, [x22]
    rev16 w9, w21
    strh w9, [x22, #2]
    MOV32 w9, 0x0100007f
    str w9, [x22, #4]
    mov w0, w23
    mov x1, x22
    mov w2, #16
    bl _connect
    mov w0, w23
    ADR x1, hello
    mov x2, #11
    mov w3, #0
    bl _send
    mov w0, w23
    ADR x1, back
    mov x2, #60
    mov w3, #0x40                   ; MSG_WAITALL
    bl _recv
    ADR x0, back
    ldrb w9, [x0, #2]
    cmp w9, #0                      ; the packet's id, behind a length of two bytes
    b.ne 2f
    add x0, x0, #5
    CSTR x1, "{\"description\":\"other words\","
    mov x2, #29
    bl _strncmp
2:  IS "the list has the new words", 0
    mov w0, w23
    bl _close
    CKCALL _sn_close
    CKCALL _sn_running
    IS "closed again", 0
    CKCALL _sn_close
    ADR x0, sa                      ; the rest of the rule for addresses is in serve_client.py
    ADR x1, back
    CKCALL _sn_address
    IS "this machine is not from outside", 0
9:  CSTR x0, "servenet"
    bl _t_done
    LEAVE
