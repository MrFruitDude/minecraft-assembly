; Worlds on the local network: announces ours and lists the others'.
; Source: horizon-client/src/lan/discovery.rs (LanServerPinger, LanServerDetection): every 1.5 s
; `[MOTD]text[/MOTD][AD]port[/AD]` to 224.0.2.60:4445.
; Joining goes to the address the announcement came from, never to one named in its text.
; Builds with HARNESS or TEST_ENDPOINTS stay on the loopback interface: they join and send there only,
; with TTL 0, and drop what does not come from 127.0.0.1.
; Threads: one for the announcement, one for the list. The exports are for the main thread.
.include "macros.inc"

.ifdef HARNESS
.set LOOP_ONLY, 1
.endif
.ifdef TEST_ENDPOINTS
.set LOOP_ONLY, 1
.endif

; LF: one world in the list, as _lanf_list gives it
.set LF_PORT, 0                     ; i32, 0 when the announcement names no port: it can not be joined
.set LF_JOIN, 8                     ; cstr "10.0.0.2:25565" or "[fe80::1]:25566", "" without a port
.set LF_SHOWN, 72                   ; cstr: the address for the screen, at most 64 characters and "…"
.set LF_MOTD, 592                   ; cstr
.set LF_SIZE, 3680
.set JOIN_CAP, 64
.set SHOWN_CAP, 520
.set MOTD_CAP, LF_SIZE - LF_MOTD

.set MAX_GAMES, 64
.set SHOWN_CHARS, 64
.set KEY_CAP, 3136                  ; "ip:address" as announced
.set BUF, 1024
.set GROUP, 0x3c0200e0              ; 224.0.2.60 in network order
.set LOOPBACK, 0x0100007f           ; 127.0.0.1 in network order
.set PORT, 4445

; WK: a thread with its socket. A byte in the pipe ends it at once.
.set WK_THREAD, 0
.set WK_SOCK, 8                     ; i32
.set WK_PIPE, 12                    ; i32[2] read, write
.set WK_ON, 20                      ; u32
.set WK_MSG, 24                     ; the announcement, malloc'd
.set WK_LEN, 32
.set WK_SIZE, 40

.data
.p2align 3
lock:
    .quad 0x32AAABA7
    .space 56
.zerofill __DATA,__bss,pinger,WK_SIZE,3
.zerofill __DATA,__bss,finder,WK_SIZE,3
.zerofill __DATA,__bss,ngames,4,2
.zerofill __DATA,__bss,games,LF_SIZE*MAX_GAMES,3
.zerofill __DATA,__bss,keys,KEY_CAP*MAX_GAMES,3
.text

; between(x0 text, x1 end, x2 open, x3 close) -> x0 start, x1 length of the text between the first
; `open` and the first `close` after it. x0 = 0 when one is missing.
.p2align 2
between:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x20, x1
    mov x21, x3
    mov x19, x2
    mov x22, x0
    mov x0, x2
    bl _strlen
    mov x3, x0
    mov x0, x22
    mov x22, x3
    sub x1, x20, x0
    mov x2, x19
    bl _memmem
    cbz x0, 9f
    add x19, x0, x22
    mov x0, x21
    bl _strlen
    mov x3, x0
    mov x0, x19
    sub x1, x20, x19
    mov x2, x21
    bl _memmem
    cbz x0, 9f
    sub x1, x0, x19
    mov x0, x19
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _lanf_port(const u8 *text, x1 len) -> w0 port, 0 for none. announced_port: only ASCII digits that
; make 1..65535; no text at all means 25565.
FN _lanf_port
    mov w9, #25565
    cbz x1, 3f
    mov w9, #0
    mov w12, #10
1:  ldrb w10, [x0], #1
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 4f
    madd w9, w9, w12, w10
    lsr w11, w9, #16
    cbnz w11, 4f
    subs x1, x1, #1
    b.ne 1b
3:  mov w0, w9
    ret
4:  mov w0, #0
    ret

; _lanf_shown(char *out[SHOWN_CAP], cstr address): shown_address. Control and direction characters
; become \u{hex}, after 64 characters comes "…".
FN _lanf_shown
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, #0                     ; characters
1:  ldrb w22, [x20]
    cbz w22, 8f
    cmp w21, #SHOWN_CHARS
    b.eq 7f
    add w21, w21, #1
    ; the input is valid UTF-8 (_nb_utf8 made it)
    mov w23, #1
    cmp w22, #0x80
    b.lo 3f
    ldrb w10, [x20, #1]
    and w10, w10, #0x3f
    cmp w22, #0xe0
    b.hs 2f
    and w22, w22, #0x1f
    orr w22, w10, w22, lsl #6
    mov w23, #2
    b 3f
2:  ldrb w11, [x20, #2]
    and w11, w11, #0x3f
    orr w11, w11, w10, lsl #6
    mov w23, #4
    cmp w22, #0xf0
    b.hs 5f                         ; nothing to escape up there
    and w22, w22, #0x0f
    orr w22, w11, w22, lsl #12
    mov w23, #3
3:  ; is_control: 0..1f, 7f..9f
    cmp w22, #0x20
    b.lo 4f
    sub w9, w22, #0x7f
    cmp w9, #0x20
    b.ls 4f
    mov w10, #0x061c
    cmp w22, w10
    b.eq 4f
    mov w10, #0x200e
    sub w9, w22, w10
    cmp w9, #1
    b.ls 4f
    mov w10, #0x202a
    sub w9, w22, w10
    cmp w9, #4
    b.ls 4f
    mov w10, #0x2066
    sub w9, w22, w10
    cmp w9, #3
    b.hi 5f
4:  str x22, [sp]
    mov x0, x19
    mov x1, #16
    CSTR x2, "\\u{%x}"
    bl _snprintf
    add x19, x19, w0, sxtw
    add x20, x20, x23
    b 1b
5:  ldrb w9, [x20], #1
    strb w9, [x19], #1
    subs w23, w23, #1
    b.ne 5b
    b 1b
7:  mov w9, #0x80e2                 ; U+2026
    strh w9, [x19], #2
    mov w9, #0xa6
    strb w9, [x19], #1
8:  strb wzr, [x19]
    LEAVE

; _lanf_add(const u8 *text, x1 len, cstr ip) -> 1 when the list grew. LanServerList.addServer: a known
; address keeps its first text, a full list takes no more.
.set AD_KEY, 16
.set AD_SIZE, AD_KEY + KEY_CAP
FN _lanf_add
    ENTER AD_SIZE
    mov x19, x0
    add x20, x0, x1
    mov x21, x2
    mov w28, #0
    ; parse_address: after the only [/MOTD]
    sub x1, x20, x19
    CSTR x2, "[/MOTD]"
    mov x3, #7
    bl _memmem
    cbz x0, 9f
    add x22, x0, #7
    mov x0, x22
    sub x1, x20, x22
    CSTR x2, "[/MOTD]"
    mov x3, #7
    bl _memmem
    cbnz x0, 9f
    mov x0, x22
    mov x1, x20
    CSTR x2, "[AD]"
    CSTR x3, "[/AD]"
    bl between
    cbz x0, 9f
    mov x22, x0
    mov x23, x1
    ; the key
    str x21, [sp]
    add x0, sp, #AD_KEY
    mov x1, #62
    CSTR x2, "%s:"
    bl _snprintf
    add x0, sp, #AD_KEY
    bl _strlen
    add x9, sp, #AD_KEY
    add x0, x9, x0
    mov x1, #KEY_CAP - 64
    mov x2, x22
    mov x3, x23
    bl _nb_utf8
    ADR x0, lock
    bl _pthread_mutex_lock
    ADR x24, ngames
    ldr w25, [x24]
    cmp w25, #MAX_GAMES
    b.hs 8f
    ADR x26, keys
    mov w27, w25
1:  cbz w27, 2f
    sub w27, w27, #1
    mov x0, x26
    add x1, sp, #AD_KEY
    bl _strcmp
    cbz w0, 8f
    add x26, x26, #KEY_CAP
    b 1b
2:  mov x0, x26
    add x1, sp, #AD_KEY
    bl _strcpy
    ADR x26, games
    mov w9, #LF_SIZE
    umaddl x26, w25, w9, x26
    mov x0, x22
    mov x1, x23
    bl _lanf_port
    str w0, [x26, #LF_PORT]
    strb wzr, [x26, #LF_JOIN]
    cbz w0, 3f
    str x21, [sp]
    str x0, [sp, #8]
    mov x0, x21
    mov w1, #':'
    bl _strchr
    CSTR x2, "%s:%d"
    CSTR x9, "[%s]:%d"
    cmp x0, #0
    csel x2, x2, x9, eq
    add x0, x26, #LF_JOIN
    mov x1, #JOIN_CAP
    bl _snprintf
3:  add x0, x26, #LF_SHOWN
    add x1, sp, #AD_KEY
    bl _lanf_shown
    ; parse_motd
    mov x0, x19
    mov x1, x20
    CSTR x2, "[MOTD]"
    CSTR x3, "[/MOTD]"
    bl between
    CSTR x2, "missing no"
    mov x3, #10
    cmp x0, #0
    csel x2, x0, x2, ne
    csel x3, x1, x3, ne
    add x0, x26, #LF_MOTD
    mov x1, #MOTD_CAP
    bl _nb_utf8
    add w25, w25, #1
    str w25, [x24]
    mov w28, #1
8:  ADR x0, lock
    bl _pthread_mutex_unlock
9:  mov w0, w28
    LEAVE

; _lanf_list(LF *out, w1 cap) -> the number of worlds, the first cap of them copied, oldest first
FN _lanf_list
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    ADR x0, lock
    bl _pthread_mutex_lock
    ADR x9, ngames
    ldr w21, [x9]
    cmp w20, w21
    csel w20, w20, w21, lo
    cbz w20, 1f
    mov x0, x19
    ADR x1, games
    mov w9, #LF_SIZE
    umull x2, w20, w9
    bl _memcpy
1:  ADR x0, lock
    bl _pthread_mutex_unlock
    mov w0, w21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- threads

; worker(x0 WK*, x1 function, w2 port to bind or 0) -> 0, or -1 and nothing runs
.p2align 2
worker:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #WK_ON]
    cbnz w9, 7f
    mov w0, #2                      ; AF_INET
    mov w1, #2                      ; SOCK_DGRAM
    mov w2, #0
    bl _socket
    str w0, [x19, #WK_SOCK]
    tbnz w0, #31, 9f
.macro OPT level, name, value, size
    mov w9, #\value
    str w9, [sp, #16]
    ldr w0, [x19, #WK_SOCK]
    mov w1, #\level
    mov w2, #\name
    add x3, sp, #16
    mov w4, #\size
    bl _setsockopt
.endm
    cbz w21, 1f
    OPT 0xffff, 4, 1, 4             ; SO_REUSEADDR and SO_REUSEPORT: another game on this machine
    OPT 0xffff, 0x200, 1, 4         ; listens as well
1:  stp xzr, xzr, [sp]
    rev w9, w21
    lsr w9, w9, #16
    lsl w9, w9, #16
    mov w10, #0x0210                ; sin_len 16, AF_INET
    orr w9, w9, w10
    str w9, [sp]
    ldr w0, [x19, #WK_SOCK]
    mov x1, sp
    mov w2, #16
    bl _bind
    cbnz w0, 8f
.ifdef LOOP_ONLY
    MOV32 w9, LOOPBACK
    str w9, [sp, #16]
    ldr w0, [x19, #WK_SOCK]
    mov w1, #0                      ; IPPROTO_IP
    mov w2, #9                      ; IP_MULTICAST_IF
    add x3, sp, #16
    mov w4, #4
    bl _setsockopt
    cbnz w0, 8f                     ; else it would leave through another interface
    OPT 0, 10, 0, 1                 ; IP_MULTICAST_TTL
    cbnz w0, 8f
.endif
    cbz w21, 2f
    MOV32 w9, GROUP
.ifdef LOOP_ONLY
    MOV32 w10, LOOPBACK
.else
    mov w10, #0
.endif
    stp w9, w10, [sp, #16]          ; ip_mreq
    ldr w0, [x19, #WK_SOCK]
    mov w1, #0
    mov w2, #12                     ; IP_ADD_MEMBERSHIP
    add x3, sp, #16
    mov w4, #8
    bl _setsockopt
    cbnz w0, 8f
2:  add x0, x19, #WK_PIPE
    bl _pipe
    cbnz w0, 8f
    mov x0, x19
    mov x1, #0
    mov x2, x20
    mov x3, x19
    bl _pthread_create
    cbnz w0, 6f
    mov w9, #1
    str w9, [x19, #WK_ON]
7:  mov w0, #0
    LEAVE
6:  ldr w0, [x19, #WK_PIPE]
    bl _close
    ldr w0, [x19, #WK_PIPE + 4]
    bl _close
8:  ldr w0, [x19, #WK_SOCK]
    bl _close
9:  mov w0, #-1
    LEAVE

; end_worker(x0 WK*): returns when the thread is gone
.p2align 2
end_worker:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #WK_ON]
    cbz w9, 9f
    str wzr, [x19, #WK_ON]
    ldr w0, [x19, #WK_PIPE + 4]
    add x1, x29, #24
    mov x2, #1
    bl _write
    ldr x0, [x19, #WK_THREAD]
    mov x1, #0
    bl _pthread_join
    ldr w0, [x19, #WK_PIPE]
    bl _close
    ldr w0, [x19, #WK_PIPE + 4]
    bl _close
    ldr w0, [x19, #WK_SOCK]
    bl _close
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.p2align 2
ping_thread:                        ; (WK*)
    ENTER 32
    mov x19, x0
    CSTR x0, "lan-announce"
    bl _pthread_setname_np
1:  MOV32 w9, 0x5d110210            ; sockaddr_in: length 16, AF_INET, port 4445 in network order
    MOV32 w10, GROUP
    stp w9, w10, [sp]
    str xzr, [sp, #8]
    ldr w0, [x19, #WK_SOCK]
    ldp x1, x2, [x19, #WK_MSG]
    mov w3, #0
    mov x4, sp
    mov w5, #16
    bl _sendto                      ; without a network this fails, and the next one may not
    ldr w9, [x19, #WK_PIPE]
    mov w10, #1                     ; POLLIN
    stp w9, w10, [sp, #16]
    add x0, sp, #16
    mov w1, #1
    mov w2, #1500
    bl _poll
    cbz w0, 1b
    tbnz w0, #31, 1b
    mov x0, #0
    LEAVE

.set FT_FROM, 0
.set FT_FLEN, 16
.set FT_POLL, 24                    ; pollfd[2]
.set FT_IP, 40
.set FT_BUF, 64
.set FT_SIZE, FT_BUF + BUF
.p2align 2
find_thread:                        ; (WK*)
    ENTER FT_SIZE
    mov x19, x0
    CSTR x0, "lan-find"
    bl _pthread_setname_np
1:  ldr w9, [x19, #WK_SOCK]
    ldr w10, [x19, #WK_PIPE]
    mov w11, #1
    stp w9, w11, [sp, #FT_POLL]
    stp w10, w11, [sp, #FT_POLL + 8]
    add x0, sp, #FT_POLL
    mov w1, #2
    mov w2, #-1
    bl _poll
    tbnz w0, #31, 1b
    ldrh w9, [sp, #FT_POLL + 14]
    cbnz w9, 9f
    mov w9, #16
    str w9, [sp, #FT_FLEN]
    ldr w0, [x19, #WK_SOCK]
    add x1, sp, #FT_BUF
    mov x2, #BUF
    mov w3, #0x80                   ; MSG_DONTWAIT: a false alarm must not hold up _lanf_stop
    add x4, sp, #FT_FROM
    add x5, sp, #FT_FLEN
    bl _recvfrom
    mov x20, x0
    cmp x0, #0
    b.le 1b
.ifdef LOOP_ONLY
    ldr w9, [sp, #FT_FROM + 4]
    MOV32 w10, LOOPBACK
    cmp w9, w10
    b.ne 1b
.endif
    mov w0, #2
    add x1, sp, #FT_FROM + 4
    add x2, sp, #FT_IP
    mov w3, #16
    bl _inet_ntop
    cbz x0, 1b
    add x0, sp, #FT_BUF
    mov x1, x20
    add x2, sp, #FT_IP
    bl _lanf_add
    b 1b
9:  mov x0, #0
    LEAVE

; _lanf_start() -> 0, or -1 when the port can not be had: the list then stays empty. Empties the list.
FN _lanf_start
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, finder
    ldr w0, [x9, #WK_ON]
    cbnz w0, 1f
    ADR x9, ngames
    str wzr, [x9]
    ADR x0, finder
    ADR x1, find_thread
    mov w2, #PORT
    bl worker
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret
; _lanf_stop(): ends the search. The list stays readable until the next start.
FN _lanf_stop
    ADR x0, finder
    b end_worker

; _lanf_announce(cstr motd, w1 port) -> 0, or -1. A running announcement is replaced.
FN _lanf_announce
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    bl _lanf_announce_stop
    mov x0, x19
    bl _strlen
    add x21, x0, #48
    mov x0, x21
    bl _rt_alloc
    ADR x9, pinger
    str x0, [x9, #WK_MSG]
    stp x19, x20, [sp, #-16]!
    mov x1, x21
    CSTR x2, "[MOTD]%s[/MOTD][AD]%d[/AD]"
    bl _snprintf
    add sp, sp, #16
    ADR x9, pinger
    sxtw x0, w0
    str x0, [x9, #WK_LEN]
    mov x0, x9
    ADR x1, ping_thread
    mov w2, #0
    bl worker
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
FN _lanf_announce_stop
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, pinger
    bl end_worker
    ADR x9, pinger
    ldr x0, [x9, #WK_MSG]
    str xzr, [x9, #WK_MSG]
    bl _free
    ldp x29, x30, [sp], #16
    ret
