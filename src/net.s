; The client side of a server connection, protocol 779, up to the play state.
; Source: horizon-protocol/src/ids.rs, frame.rs, connection.rs, dial.rs, resolver.rs, resolver/dns.rs,
; crypto/session.rs, packets/{handshake,status,login,configuration}.rs; horizon-client/src/net.rs;
; horizon-client-render/src/auth.rs. docs/PARITY-net.md has the exports and who answers what.
;
; One connection is one NC on the heap with a count of references. Its thread resolves, connects, logs in
; and reads; a second thread writes what is queued. The main thread only takes packets from a list and
; adds to the queue, so it never waits for the network. _net_close cuts the socket and lets go: the threads
; free the NC when they are done. NC_LOCK guards the packet list, the out queue with its cipher and
; compression, NC_FD and the epochs. Inside this file x19 is the NC everywhere.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set PROTOCOL, 779
.set MAX_FRAME, 2097151             ; frame.rs
.set MAX_BODY, 8388608              ; frame.rs, what a compressed packet may inflate to
.set MAX_STATUS, 262144
.set MAX_BACKLOG, 64 << 20          ; bytes waiting for the main thread or for the socket
.set MAX_CONFIG, 256 << 20          ; bytes kept of one configuration
.set COOKIES, 256
.set COOKIE_TOTAL, 1 << 20
.set READ_TIMEOUT, 30               ; seconds
.set CONNECT_TIMEOUT_MS, 10000
.set STAGGER_MS, 250

; netbuf.s
.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16
.set RB_SIZE, 32
.set WB_BUF, 0
.set WB_LEN, 8
.set WB_SIZE, 32
.set NV_TYPE, 16
.set NV_SIZE, 48
.set TS_SIZE, 16
; netcrypt.s
.set CF_SIZE, 192
.set NK_SHARED, 0
.set NK_SALT, 32
.set NK_PROTO, 40
.set NK_AUTH, 44
.set NK_ANAME, 48
.set NK_AKEY, 64
.set NK_BNAME, 80
.set NK_BKEY, 96
.set NK_A2B, 112
.set NK_B2A, 128
.set NK_DIGEST, 208
.set NK_IVIN, 240
.set NK_IVOUT, 256
.set NK_JOIN, 272
.set NK_SIZE, 320
; http.s
.set HR_STATUS, 0
.set HR_BODY, 8
.set HR_LEN, 16

; States of _net_state
.set S_IDLE, 0
.set S_CONNECT, 1
.set S_LOGIN, 2
.set S_CONFIG, 3
.set S_PLAY, 4
.set S_CLOSED, 5

; Events in the packet list, beside play packets
.set EV_READY, 0x10000              ; configuration finished: its data is now what _net_reg_* reads
.set EV_CONFIG, 0x10001             ; the server went back to configuration, or sent us elsewhere

; PK: one packet for the main thread; its bytes follow
.set PK_NEXT, 0
.set PK_ID, 8
.set PK_EPOCH, 12
.set PK_DATA, 16
.set PK_LEN, 24
.set PK_CFG, 32                     ; three PT, for EV_READY
.set PK_BYTES, 56
; PT: registries, tags or features of one configuration
.set PT_REFS, 0
.set PT_COUNT, 4
.set PT_CAP, 8
.set PT_ITEMS, 16                   ; 32 bytes each
.set PT_BLOCKS, 24                  ; list of memory blocks: next, used, size, bytes
.set PT_TOTAL, 32
.set PT_SIZE, 48
; RG: a registry. TG: a tag. A feature is one name.
.set RG_NAME, 0
.set RG_ENTRIES, 8                  ; RE
.set RG_COUNT, 16
.set RG_SIZE, 32
.set RE_ID, 0
.set RE_NV, 8                       ; NV_TYPE 0: not sent, the client knows it from its own data pack
.set RE_SIZE, 56
.set TG_REG, 0
.set TG_NAME, 8                     ; 0 = replaced by a later packet
.set TG_IDS, 16
.set TG_COUNT, 24
; NSR: a server's answer to a status request
.set NSR_JSON, 0
.set NSR_JSONLEN, 8
.set NSR_LATENCY, 16                ; u32 milliseconds
.set NSR_PROTOCOL, 20               ; i32, -1 when not sent; the counts likewise
.set NSR_ONLINE, 24
.set NSR_MAX, 28
.set NSR_VERSION, 32                ; 64 bytes
.set NSR_MOTD, 96                   ; 512 bytes
.set NSR_SPANS, 608                 ; 16 TS over NSR_MOTD
.set NSR_NSPANS, 864
.set NSR_FAVICON, 872               ; cstr, base64 of a PNG, or 0
.set NSR_ERROR, 880                 ; cstr, 0 without one
.set NSR_SIZE, 896

.set NC_REFS, 0
.set NC_CANCEL, 4
.set NC_STATE, 8
.set NC_MODE, 12                    ; 1 = status request
.set NC_FD, 16
.set NC_EPOCH, 20
.set NC_MAINEPOCH, 24
.set NC_WSTOP, 28
.set NC_WERR, 32                    ; errno of a failed write
.set NC_ITHR, 36                    ; compression thresholds, -1 off
.set NC_OTHR, 40
.set NC_ICRYPT, 44
.set NC_OCRYPT, 48
.set NC_PORT, 52
.set NC_TPORT, 56
.set NC_INTENT, 60
.set NC_PENDT, 64                   ; announced threshold
.set NO_THRESHOLD, 0x80000000
.set NC_KEYS, 68                    ; 1 = the key exchange is done and unused
.set NC_BUNDLE, 72                  ; packets in the open bundle, -1 outside
.set NC_WRUN, 76                    ; writer thread exists
.set NC_IBUF, 80
.set NC_IPOS, 88
.set NC_ILEN, 96
.set NC_ICAP, 104
.set NC_OQ, 112                     ; WB: framed and encrypted bytes for the socket
.set NC_TMP, 144                    ; WB: a body to compress
.set NC_PKT, 176                    ; WB: packets of the reader thread
.set NC_QHEAD, 208
.set NC_QTAIL, 216
.set NC_QBYTES, 224
.set NC_QCUR, 232                   ; the packet the main thread is reading
.set NC_WTHREAD, 240
.set NC_TOKEN, 248
.set NC_NEW, 256                    ; three PT being filled: registries, tags, features
.set NC_LAST, 280                   ; three PT of the last configuration
.set NC_MAIN, 304                   ; three PT the main thread reads
.set NC_COOKN, 328
.set NC_COOKBYTES, 336
.set NC_COOKIES, 344                ; {key cstr, bytes, length}
.set NC_CONDUCT, 352
.set NC_JSON, 360
.set NC_FAV, 368
.set NC_ZINIT, 376
.set NC_LOCK, 384
.set NC_CROOM, 448
.set NC_COUT, 496
.set NC_CFIN, 544
.set NC_CFOUT, 736
.set NC_NK, 928
.set NC_PRIV, 1248
.set NC_UUID, 1280
.set NC_Z, 1296
.set NC_DER, 1408
.set NC_NAME, 1456
.set NC_HOST, 1520
.set NC_THOST, 1784
.set NC_BRAND, 2048
.set NC_ERR, 2176
.set NC_SID, 3200                   ; the server's name in the key packet
.set NC_SDER, 3264                  ; the server's key as sent
.set NC_JUUID, 3648
.set NC_NSR, 3696
.set NC_OUT, NC_NSR + NSR_SIZE       ; what the server takes our packets for now: 0 login, 1 configuration, 2 play
.set NC_SIZE, NC_OUT + 16
.set HOST_CAP, 264
.set ERR_CAP, 1024

.set Z_NEXT_IN, 0
.set Z_AVAIL_IN, 8
.set Z_NEXT_OUT, 24
.set Z_AVAIL_OUT, 32
.set Z_TOTAL_OUT, 40

; Darwin
.set EINTR, 4
.set EAGAIN, 35
.set EINPROGRESS, 36
.set ETIMEDOUT, 60
.set SOL_SOCKET, 0xffff

.data
.p2align 3
.globl _net_join_token, _net_join_uuid, _net_view_distance
_net_join_token: .quad 0            ; cstr or NULL: the Minecraft access token, copied by _net_connect
_net_join_uuid: .quad 0             ; cstr or NULL: the account's id, 32 hex digits
_net_view_distance: .long 12        ; sent once after the login
.ifdef TEST_ENDPOINTS
.p2align 3
.globl _net_test_http, _net_test_resolv, _net_test_dns, _net_test_timeout, _net_test_live, _net_test_alive
_net_test_alive: .quad 0            ; keep-alives answered in play
_net_test_live: .quad 0             ; NCs that exist
_net_test_timeout: .quad READ_TIMEOUT ; seconds
_net_test_http: .quad 0             ; port of a session service on 127.0.0.1
_net_test_resolv: .quad 0           ; path in place of /etc/resolv.conf
_net_test_dns: .quad 0              ; port in place of 53
.endif
.zerofill __DATA,__bss,cur,8,3
.text

.macro LOCK
    add x0, x19, #NC_LOCK
    bl _pthread_mutex_lock
.endm
.macro UNLOCK
    add x0, x19, #NC_LOCK
    bl _pthread_mutex_unlock
.endm
; Fields past a load's immediate range
.macro FAR r, off
    mov \r, #\off
    add \r, x19, \r
.endm
; Error text: the game's own words when the language has them, else ours
.macro FAILKEY key, ours
    CSTR x0, "\key"
    CSTR x1, "\ours"
    bl failkey
.endm
.macro FAILTEXT text
    CSTR x0, "\text"
    bl fail
.endm

; ---------------------------------------------------------------- errors

; fail(x0 cstr) -> -1: keeps the first reason
.p2align 2
fail:
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    FAR x0, NC_ERR
    ldrb w9, [x0]
    cbnz w9, 1f
    mov x2, #ERR_CAP
    bl _strlcpy
1:  mov w0, #-1
    ldp x29, x30, [sp], #16
    ret
failkey:
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    bl _lang_get
    ldr x1, [sp, #16]
    cmp x0, #0
    csel x0, x1, x0, eq
    bl fail
    ldp x29, x30, [sp], #32
    ret
; fail2(x0 format with one %s, x1 text) -> -1
fail2:
    stp x29, x30, [sp, #-32]!
    mov x2, x0
    str x1, [sp, #-16]!
    FAR x0, NC_ERR
    ldrb w9, [x0]
    cbnz w9, 1f
    mov x1, #ERR_CAP
    bl _snprintf
1:  add sp, sp, #16
    mov w0, #-1
    ldp x29, x30, [sp], #32
    ret
; failbad(x0 cstr): a packet that breaks the protocol
failbad:
    mov x1, x0
    CSTR x0, "The server sent a packet this client cannot read: %s"
    b fail2

; ---------------------------------------------------------------- configuration data

; pt_new() -> PT with one reference
pt_new:
    stp x29, x30, [sp, #-16]!
    mov x0, #PT_SIZE
    bl _rt_alloc
    mov w9, #1
    str w9, [x0]
    ldp x29, x30, [sp], #16
    ret
; pt_release(x0 PT or NULL)
pt_release:
    cbz x0, 9f
    mov w9, #-1
    ldaddal w9, w9, [x0]
    cmp w9, #1
    b.eq 1f
9:  ret
1:  stp x29, x30, [sp, #-32]!
    stp x20, x21, [sp, #16]
    mov x20, x0
    ldr x21, [x20, #PT_BLOCKS]
2:  cbz x21, 3f
    mov x0, x21
    ldr x21, [x21]
    bl _free
    b 2b
3:  ldr x0, [x20, #PT_ITEMS]
    bl _free
    mov x0, x20
    bl _free
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; pt_mem(x0 PT, x1 bytes) -> memory that lives as long as the PT, 8-aligned, not cleared
pt_mem:
    add x1, x1, #7
    and x1, x1, #~7
    ldr x9, [x0, #PT_BLOCKS]
    cbz x9, 1f
    ldp x10, x11, [x9, #8]
    add x12, x10, x1
    cmp x12, x11
    b.hi 1f
    str x12, [x9, #8]
    add x0, x9, x10
    ret
1:  stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    ldr x9, [x0, #PT_TOTAL]
    add x9, x9, x1
    str x9, [x0, #PT_TOTAL]
    mov x9, #65536
    cmp x1, x9
    csel x0, x1, x9, hi
    add x0, x0, #24
    bl _rt_alloc
    ldp x9, x1, [sp, #16]
    ldr x10, [x9, #PT_BLOCKS]
    str x10, [x0]
    str x0, [x9, #PT_BLOCKS]
    mov x10, #65536
    cmp x1, x10
    csel x10, x1, x10, hi
    add x10, x10, #24
    add x11, x1, #24
    stp x11, x10, [x0, #8]
    add x0, x0, #24
    ldp x29, x30, [sp], #32
    ret
; pt_str(x0 PT, x1 cstr) -> copy
pt_str:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    add x1, x0, #1
    ldr x0, [sp, #16]
    bl pt_mem
    ldr x1, [sp, #24]
    ldp x29, x30, [sp], #32
    b _strcpy
; pt_add(x0 PT) -> a new cleared item
pt_add:
    ldp w9, w10, [x0, #PT_COUNT]
    cmp w9, w10
    b.hs 1f
    ldr x11, [x0, #PT_ITEMS]
    add w10, w9, #1
    str w10, [x0, #PT_COUNT]
    add x0, x11, x9, lsl #5
    ret
1:  stp x29, x30, [sp, #-32]!
    stp x20, x21, [sp, #16]
    mov x20, x0
    lsl w10, w10, #1
    cmp w10, #16
    mov w9, #16
    csel w21, w10, w9, hi
    lsl x0, x21, #5
    bl _rt_alloc
    ldr x1, [x20, #PT_ITEMS]
    ldr w2, [x20, #PT_COUNT]
    str x0, [x20, #PT_ITEMS]
    str w21, [x20, #PT_CAP]
    cbz x1, 2f
    mov x21, x1
    lsl x2, x2, #5
    bl _memcpy
    mov x0, x21
    bl _free
2:  mov x0, x20
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    b pt_add

; newpart(w0 0 registries, 1 tags, 2 features) -> the PT being filled
newpart:
    add x9, x19, #NC_NEW
    add x9, x9, w0, uxtw #3
    ldr x0, [x9]
    cbnz x0, 1f
    stp x29, x30, [sp, #-32]!
    str x9, [sp, #16]
    bl pt_new
    ldr x9, [sp, #16]
    str x0, [x9]
    ldp x29, x30, [sp], #32
1:  ret

; parse_registry(x0 body, x1 len) -> 0 or -1: Ident, list {Ident, optional NBT}
parse_registry:
    ENTER 128 + 256                 ; 0 RB, 32 NV, 128 names
    mov x20, x0
    mov x21, x1
    mov w0, #0
    bl newpart
    mov x22, x0
    mov x9, #MAX_CONFIG
    ldr x10, [x22, #PT_TOTAL]
    cmp x10, x9
    b.hi 8f
    mov x1, x21
    bl pt_mem
    mov x1, x20
    mov x20, x0
    mov x2, x21
    bl _memcpy
    mov x0, sp
    mov x1, x20
    mov x2, x21
    bl _nb_init
    mov x0, sp
    add x1, sp, #128
    mov x2, #256
    bl _nb_ident
    mov x0, sp
    bl _nb_list
    mov w23, w0
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    mov w9, #65536
    cmp w23, w9
    b.hi 8f
    ; more entries for a registry that is there already follow the old ones
    mov x0, x22
    add x1, sp, #128
    bl find_registry
    mov x24, x0
    cbnz x24, 1f
    mov x0, x22
    bl pt_add
    mov x24, x0
    mov x0, x22
    add x1, sp, #128
    bl pt_str
    str x0, [x24, #RG_NAME]
1:  ldr w25, [x24, #RG_COUNT]
    add w9, w25, w23
    mov w10, #RE_SIZE
    umull x1, w9, w10
    mov x0, x22
    bl pt_mem
    mov x26, x0
    ldr x1, [x24, #RG_ENTRIES]
    mov w10, #RE_SIZE
    umull x2, w25, w10
    str x26, [x24, #RG_ENTRIES]
    cbz x2, 2f
    bl _memcpy
2:  mov w10, #RE_SIZE
    umaddl x26, w25, w10, x26
3:  cbz w23, 5f
    mov x0, sp
    add x1, sp, #128
    mov x2, #256
    bl _nb_ident
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    mov x0, x22
    add x1, sp, #128
    bl pt_str
    str x0, [x26, #RE_ID]
    str wzr, [x26, #RE_NV + NV_TYPE]
    mov x0, sp
    bl _nb_bool
    cbz w0, 4f
    mov x0, sp
    add x1, x26, #RE_NV
    bl _nb_nbt
    cbnz w0, 4f
    str wzr, [x26, #RE_NV + NV_TYPE]
4:  ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    add x26, x26, #RE_SIZE
    ldr w9, [x24, #RG_COUNT]
    add w9, w9, #1
    str w9, [x24, #RG_COUNT]
    sub w23, w23, #1
    b 3b
5:  mov x0, sp
    bl _nb_done
    cbnz w0, 7f
    b 9f
7:  ldr x0, [sp, #RB_ERR]
    bl failbad
    b 9f
8:  FAILTEXT "The server sent more registry data than this client keeps."
9:  LEAVE
; find_registry(x0 PT or NULL, x1 name) -> RG or 0. "minecraft:" may be left out.
find_registry:
    ENTER
    cbz x0, 8f
    mov x20, x0
    mov x21, x1
    mov w22, #0
1:  ldr w9, [x20, #PT_COUNT]
    cmp w22, w9
    b.hs 8f
    ldr x23, [x20, #PT_ITEMS]
    add x23, x23, x22, lsl #5
    add w22, w22, #1
    ldr x0, [x23, #RG_NAME]
    mov x1, x21
    bl sameid
    cbz w0, 1b
    mov x0, x23
    b 9f
8:  mov x0, #0
9:  LEAVE
; sameid(x0 full identifier, x1 identifier, "minecraft:" optional) -> 1 or 0
sameid:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl _strcmp
    cbz w0, 7f
    ldr x0, [sp, #16]
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 8f
    ldp x0, x1, [sp, #16]
    add x0, x0, #10
    bl _strcmp
    cbnz w0, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; parse_tags(x0 PT, x1 body, x2 len) -> 0, or x0 = error text: list {Ident registry, list {Ident tag,
; list VarInt}}. Tags of a registry replace all it had.
parse_tags:
    ENTER 32 + 512                  ; 0 RB, 32 registry, 288 tag
    mov x20, x0
    mov x0, sp
    bl _nb_init
    ldr w21, [x20, #PT_COUNT]       ; older tags end here
    mov x0, sp
    bl _nb_list
    mov w22, w0
1:  ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    cbz w22, 6f
    sub w22, w22, #1
    mov x0, sp
    add x1, sp, #32
    mov x2, #256
    bl _nb_ident
    mov x0, sp
    bl _nb_list
    mov w23, w0
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    mov w24, #0
2:  cmp w24, w21
    b.hs 3f
    ldr x25, [x20, #PT_ITEMS]
    add x25, x25, x24, lsl #5
    add w24, w24, #1
    ldr x0, [x25, #TG_REG]
    add x1, sp, #32
    bl _strcmp
    cbnz w0, 2b
    str xzr, [x25, #TG_NAME]
    b 2b
3:  mov x0, x20
    add x1, sp, #32
    bl pt_str
    mov x24, x0
4:  cbz w23, 1b
    sub w23, w23, #1
    mov x0, sp
    add x1, sp, #288
    mov x2, #256
    bl _nb_ident
    mov x0, sp
    bl _nb_list
    mov w25, w0
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    mov x9, #MAX_CONFIG
    ldr x10, [x20, #PT_TOTAL]
    cmp x10, x9
    b.hi 8f
    mov x0, x20
    bl pt_add
    mov x26, x0
    mov x0, x20
    add x1, sp, #288
    bl pt_str
    str x24, [x26, #TG_REG]
    str x0, [x26, #TG_NAME]
    mov x0, x20
    lsl x1, x25, #2
    bl pt_mem
    str x0, [x26, #TG_IDS]
    str w25, [x26, #TG_COUNT]
    mov x26, x0
5:  cbz w25, 4b
    sub w25, w25, #1
    mov x0, sp
    bl _nb_varint
    str w0, [x26], #4
    b 5b
6:  mov x0, sp
    bl _nb_done
    cbnz w0, 7f
    mov x0, #0
    b 9f
7:  ldr x0, [sp, #RB_ERR]
    b 9f
8:  CSTR x0, "too many tags"
9:  LEAVE

; parse_features(x0 body, x1 len) -> 0 or -1: list of Ident
parse_features:
    ENTER 32 + 256
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov w0, #2                      ; a later packet replaces an earlier one
    bl newpart
    mov x20, x0
    str wzr, [x20, #PT_COUNT]
    mov x0, sp
    bl _nb_list
    mov w21, w0
1:  ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    cbz w21, 6f
    sub w21, w21, #1
    mov x0, sp
    add x1, sp, #32
    mov x2, #256
    bl _nb_ident
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 7f
    mov x0, x20
    bl pt_add
    mov x22, x0
    mov x0, x20
    add x1, sp, #32
    bl pt_str
    str x0, [x22]
    b 1b
6:  mov x0, sp
    bl _nb_done
    cbz w0, 9f
7:  ldr x0, [sp, #RB_ERR]
    bl failbad
9:  LEAVE

; ---------------------------------------------------------------- the NC

; nc_drop(x19): gives up one reference and frees everything with the last
nc_drop:
    mov w9, #-1
    ldaddal w9, w9, [x19]
    cmp w9, #1
    b.eq 1f
    ret
1:  ENTER
    mov w20, #0
2:  add x9, x19, #NC_NEW            ; new, last and main: nine PT in a row
    ldr x0, [x9, w20, uxtw #3]
    bl pt_release
    add w20, w20, #1
    cmp w20, #9
    b.lo 2b
    ldr x20, [x19, #NC_QHEAD]
3:  cbz x20, 4f
    mov x0, x20
    ldr x20, [x20, #PK_NEXT]
    bl pk_free
    b 3b
4:  ldr x0, [x19, #NC_QCUR]
    bl pk_free
    ldr w20, [x19, #NC_COOKN]
    ldr x21, [x19, #NC_COOKIES]
5:  cbz w20, 6f
    ldr x0, [x21]
    bl _free
    ldr x0, [x21, #8]
    bl _free
    add x21, x21, #24
    sub w20, w20, #1
    b 5b
6:  ldr x0, [x19, #NC_COOKIES]
    bl _free
    ldr x0, [x19, #NC_IBUF]
    bl _free
    add x0, x19, #NC_OQ
    bl _nw_free
    add x0, x19, #NC_TMP
    bl _nw_free
    add x0, x19, #NC_PKT
    bl _nw_free
    bl drop_token
    ldr x0, [x19, #NC_CONDUCT]
    bl _free
    ldr x0, [x19, #NC_JSON]
    bl _free
    ldr x0, [x19, #NC_FAV]
    bl _free
    ldr w9, [x19, #NC_ZINIT]
    cbz w9, 7f
    add x0, x19, #NC_Z
    bl _inflateEnd
7:  add x0, x19, #NC_LOCK
    bl _pthread_mutex_destroy
    add x0, x19, #NC_CROOM
    bl _pthread_cond_destroy
    add x0, x19, #NC_COUT
    bl _pthread_cond_destroy
.ifdef TEST_ENDPOINTS
    ADR x11, _net_test_live
    mov x12, #-1
    ldaddal x12, x12, [x11]
.endif
    mov x0, x19                     ; keys were in here
    mov x1, #NC_SIZE
    mov w2, #0
    mov x3, #NC_SIZE
    bl _memset_s
    mov x0, x19
    bl _free
    LEAVE
; pk_free(x0 PK or NULL)
pk_free:
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    str x20, [sp, #16]
    mov x20, x0
    ldr x0, [x20, #PK_CFG]
    bl pt_release
    ldr x0, [x20, #PK_CFG + 8]
    bl pt_release
    ldr x0, [x20, #PK_CFG + 16]
    bl pt_release
    mov x0, x20
    bl _free
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
; drop_token: wipes and frees the copy of the access token
drop_token:
    ldr x0, [x19, #NC_TOKEN]
    cbz x0, 9f
    stp x29, x30, [sp, #-16]!
    bl _strlen
    mov x1, x0
    mov x3, x0
    ldr x0, [x19, #NC_TOKEN]
    mov w2, #0
    bl _memset_s
    ldr x0, [x19, #NC_TOKEN]
    bl _free
    str xzr, [x19, #NC_TOKEN]
    ldp x29, x30, [sp], #16
9:  ret

; nc_new(x0 host, w1 port, w2 mode) -> x19 and x0: an NC with two references, its thread not started
nc_new:
    stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    str w2, [sp, #32]
    mov x0, #NC_SIZE
    bl _rt_alloc
    mov x19, x0
    mov w9, #2
    mov w10, #S_CONNECT
    str w9, [x19]
.ifdef TEST_ENDPOINTS
    ADR x11, _net_test_live
    mov x12, #1
    ldaddal x12, x12, [x11]
.endif
    str w10, [x19, #NC_STATE]
    ldr w9, [sp, #32]
    str w9, [x19, #NC_MODE]
    ldr w9, [sp, #24]
    str w9, [x19, #NC_PORT]
    mov w9, #-1
    str w9, [x19, #NC_FD]
    mov w9, #2
    str w9, [x19, #NC_INTENT]
    add x0, x19, #NC_LOCK
    mov x1, #0
    bl _pthread_mutex_init
    add x0, x19, #NC_CROOM
    mov x1, #0
    bl _pthread_cond_init
    add x0, x19, #NC_COUT
    mov x1, #0
    bl _pthread_cond_init
    FAR x0, NC_HOST
    ldr x1, [sp, #16]
    mov x2, #HOST_CAP
    bl _strlcpy
    cmp x0, #256
    b.lo 1f
    FAILTEXT "The server address is too long."
1:  mov x0, x19
    ldp x29, x30, [sp], #48
    ret
; nc_start: starts the thread; without one the NC is closed at once
nc_start:
    stp x29, x30, [sp, #-32]!
    add x0, sp, #16
    mov x1, #0
    ADR x2, net_thread
    mov x3, x19
    bl _pthread_create
    cbnz w0, 1f
    ldr x0, [sp, #16]
    bl _pthread_detach
    b 2f
1:  FAILTEXT "The system has no thread left for the connection."
    mov w9, #S_CLOSED
    add x10, x19, #NC_STATE
    stlr w9, [x10]
    bl nc_drop
2:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- sending

; send_raw(w0 id, x1 body, x2 len) -> 0 or -1. NC_LOCK is held. Frames, compresses and encrypts in the
; order of the calls (frame.rs).
send_raw:
    ENTER 16
    mov w20, w0
    mov x21, x1
    mov x22, x2
    ldr w9, [x19, #NC_WSTOP]
    ldr w10, [x19, #NC_WERR]
    orr w9, w9, w10
    cbnz w9, 8f
    ldr x9, [x19, #NC_OQ + WB_LEN]
    mov x10, #MAX_BACKLOG
    cmp x9, x10
    b.hi 8f
    mov x9, #MAX_BODY - 8
    cmp x22, x9
    b.hi 8f
    ldr x24, [x19, #NC_OQ + WB_LEN]
    ; id and body in one piece
    str xzr, [x19, #NC_TMP + WB_LEN]
    add x0, x19, #NC_TMP
    mov w1, w20
    bl _nw_varint
    add x0, x19, #NC_TMP
    mov x1, x21
    mov x2, x22
    bl _nw_bytes
    ldp x21, x22, [x19, #NC_TMP]
    ldr w23, [x19, #NC_OTHR]
    tbz w23, #31, 1f
    mov x9, #MAX_FRAME
    cmp x22, x9
    b.hi 8f
    add x0, x19, #NC_OQ
    mov w1, w22
    bl _nw_varint
    b 2f
1:  cmp x22, x23
    b.hs 3f
    add x9, x22, #1
    mov x10, #MAX_FRAME
    cmp x9, x10
    b.hi 8f
    add x0, x19, #NC_OQ
    mov w1, w9
    bl _nw_varint
    add x0, x19, #NC_OQ
    mov w1, #0
    bl _nw_u8
2:  add x0, x19, #NC_OQ
    mov x1, x21
    mov x2, x22
    bl _nw_bytes
    b 6f
3:  ; compressed: behind its length, whose size is only known afterwards
    mov x0, x22
    bl _compressBound
    str x0, [sp]
    add x1, x0, #8
    add x0, x19, #NC_OQ
    bl _nw_room
    add x25, x0, #8
    mov x0, x25
    mov x1, sp
    mov x2, x21
    mov x3, x22
    mov w4, #2
    bl _compress2
    str x24, [x19, #NC_OQ + WB_LEN]
    cbnz w0, 8f
    ldr x26, [sp]
    str wzr, [sp, #8]
    mov w9, #1                      ; bytes of the VarInt of the size
    lsr x10, x22, #7
4:  cbz x10, 5f
    add w9, w9, #1
    lsr x10, x10, #7
    b 4b
5:  add x1, x26, x9
    mov x10, #MAX_FRAME
    cmp x1, x10
    b.hi 8f
    add x0, x19, #NC_OQ             ; at most 3 + 4 bytes: they fit before the data
    bl _nw_varint
    add x0, x19, #NC_OQ
    mov w1, w22
    bl _nw_varint
    ldp x9, x10, [x19, #NC_OQ]
    add x0, x9, x10
    add x10, x10, x26
    str x10, [x19, #NC_OQ + WB_LEN]
    mov x1, x25
    mov x2, x26
    bl _memmove
6:  ldr w9, [x19, #NC_OCRYPT]
    cbz w9, 7f
    ldp x9, x10, [x19, #NC_OQ]
    add x1, x9, x24
    sub x2, x10, x24
    add x0, x19, #NC_CFOUT
    bl _nc_cfb8_enc
7:  add x0, x19, #NC_COUT
    bl _pthread_cond_signal
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE
; send_pkt(w0 id): NC_PKT as the body, from the reader thread. Empties NC_PKT.
send_pkt:
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    LOCK
    ldr w0, [sp, #16]
    ldp x1, x2, [x19, #NC_PKT]
    bl send_raw
    str w0, [sp, #16]
    str xzr, [x19, #NC_PKT + WB_LEN]
    UNLOCK
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; writer(x0 NC): sends the queue until it is told to stop
writer:
    ENTER WB_SIZE
    mov x19, x0
    mov x0, sp
    bl _nw_init
1:  LOCK
2:  ldr x9, [x19, #NC_OQ + WB_LEN]
    cbnz x9, 3f
    ldr w9, [x19, #NC_WSTOP]
    cbnz w9, 7f
    add x0, x19, #NC_COUT
    add x1, x19, #NC_LOCK
    bl _pthread_cond_wait
    b 2b
3:  ldp q0, q1, [x19, #NC_OQ]       ; swap the full buffer for the empty one
    ldp q2, q3, [sp]
    stp q2, q3, [x19, #NC_OQ]
    stp q0, q1, [sp]
    ldr w22, [x19, #NC_FD]
    UNLOCK
    ldp x20, x21, [sp]
4:  cbz x21, 5f
    mov w0, w22
    mov x1, x20
    mov x2, x21
    mov w3, #0
    bl _send
    cmp x0, #0
    b.le 6f
    add x20, x20, x0
    sub x21, x21, x0
    b 4b
5:  str xzr, [sp, #WB_LEN]
    b 1b
6:  bl ___error
    ldr w20, [x0]
    cmp w20, #EINTR
    b.eq 4b
    LOCK
    str w20, [x19, #NC_WERR]
    mov w0, w22                     ; wakes the reader
    mov w1, #2
    bl _shutdown
7:  UNLOCK
    mov x0, sp
    bl _nw_free
    mov x0, #0
    LEAVE

; ---------------------------------------------------------------- receiving

; fill(x0 bytes) -> 0 when that many bytes from NC_IPOS on are there, else -1
fill:
    ENTER
    mov x20, x0
1:  ldp x9, x10, [x19, #NC_IPOS]
    sub x11, x10, x9
    cmp x11, x20
    b.hs 8f
    ldr w12, [x19, #NC_CANCEL]
    cbnz w12, 7f
    ldr x21, [x19, #NC_ICAP]
    sub x12, x21, x10
    mov x13, #16384
    cmp x12, x13
    b.hs 3f
    ; make room: the rest to the front, or a larger buffer
    add x22, x20, #16, lsl #12      ; a packet and 64 KiB
    cmp x22, x21
    csel x22, x22, x21, hi
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    ldr x24, [x19, #NC_IBUF]
    ldp x9, x10, [x19, #NC_IPOS]
    sub x2, x10, x9
    stp xzr, x2, [x19, #NC_IPOS]
    str x22, [x19, #NC_ICAP]
    str x23, [x19, #NC_IBUF]
    cbz x24, 3f
    add x1, x24, x9
    bl _memcpy
    mov x0, x24
    bl _free
3:  ldr x9, [x19, #NC_IBUF]
    ldp x10, x11, [x19, #NC_ILEN]
    ldr w0, [x19, #NC_FD]
    add x1, x9, x10
    sub x2, x11, x10
    mov w3, #0
    bl _recv
    cmp x0, #0
    b.eq 5f
    b.lt 4f
    ldr x9, [x19, #NC_IBUF]
    ldr x10, [x19, #NC_ILEN]
    add x1, x9, x10
    add x10, x10, x0
    str x10, [x19, #NC_ILEN]
    ldr w9, [x19, #NC_ICRYPT]
    cbz w9, 1b
    mov x2, x0
    add x0, x19, #NC_CFIN
    bl _nc_cfb8_dec
    b 1b
4:  bl ___error
    ldr w0, [x0]
    cmp w0, #EINTR
    b.eq 1b
    cmp w0, #EAGAIN
    b.eq 6f
    bl _strerror
    mov x1, x0
    CSTR x0, "The connection broke: %s"
    bl fail2
    b 9f
5:  FAILKEY "disconnect.endOfStream", "The server closed the connection."
    b 9f
6:  FAILKEY "disconnect.timeout", "The server stopped answering."
    b 9f
7:  mov w0, #-1
    b 9f
8:  mov w0, #0
9:  LEAVE

; take_varint(x0 p, x1 end) -> w0 value, x1 past it; x1 = 0 when cut off or too long. Clobbers x9-x12.
take_varint:
    mov w9, #0
    mov w10, #0
1:  cmp x0, x1
    b.hs 8f
    ldrb w11, [x0], #1
    and w12, w11, #0x7f
    lsl w12, w12, w10
    orr w9, w9, w12
    add w10, w10, #7
    tbz w11, #7, 2f
    cmp w10, #35
    b.lo 1b
8:  mov w0, #0
    mov x1, #0
    ret
2:  mov x1, x0
    mov w0, w9
    ret

; read_packet() -> x0 PK with PK_ID, PK_DATA, PK_LEN, or 0 with the reason kept (frame.rs)
read_packet:
    ENTER
    mov w20, #0                     ; length prefix: at most three bytes
    mov w21, #0
1:  add x0, x21, #1
    bl fill
    cbnz w0, 90f
    ldp x9, x10, [x19, #NC_IBUF]
    add x9, x9, x10
    ldrb w9, [x9, x21]
    and w10, w9, #0x7f
    mov w11, #7
    mul w11, w11, w21
    lsl w10, w10, w11
    orr w20, w20, w10
    add w21, w21, #1
    tbz w9, #7, 2f
    cmp w21, #3
    b.lo 1b
    CSTR x0, "the packet length has more than 21 bits"
    b 80f
2:  cbz w20, 81f
    add x0, x20, x21
    bl fill
    cbnz w0, 90f
    ldp x9, x10, [x19, #NC_IBUF]
    add x22, x9, x10
    add x22, x22, x21               ; contents
    add x23, x22, x20               ; their end
    add x10, x10, x21
    add x10, x10, x20
    str x10, [x19, #NC_IPOS]
    ldr w9, [x19, #NC_ITHR]
    tbnz w9, #31, 5f
    mov x0, x22
    mov x1, x23
    bl take_varint
    cbz x1, 82f
    mov x22, x1
    cbz w0, 5f
    ; compressed
    mov w24, w0
    tbnz w24, #31, 82f
    ldr w9, [x19, #NC_ITHR]
    cmp w24, w9
    b.lo 83f
    mov w9, #MAX_BODY
    cmp w24, w9
    b.hi 84f
    sub x25, x23, x22               ; a tiny stream cannot hold what it claims
    mov w9, #1032
    madd x9, x25, x9, x9
    cmp x24, x9
    b.hi 85f
    ldr w9, [x19, #NC_ZINIT]
    cbnz w9, 3f
    add x0, x19, #NC_Z
    CSTR x1, "1.2.12"
    mov w2, #112
    bl _inflateInit_
    cbnz w0, 85f
    mov w9, #1
    str w9, [x19, #NC_ZINIT]
    b 4f
3:  add x0, x19, #NC_Z
    bl _inflateReset
4:  add x0, x24, #PK_BYTES
    bl _rt_alloc
    mov x26, x0
    add x27, x19, #NC_Z
    str x22, [x27, #Z_NEXT_IN]
    str w25, [x27, #Z_AVAIL_IN]
    add x9, x26, #PK_BYTES
    str x9, [x27, #Z_NEXT_OUT]
    str w24, [x27, #Z_AVAIL_OUT]
    mov x0, x27
    mov w1, #4                      ; Z_FINISH
    bl _inflate
    cmp w0, #1                      ; Z_STREAM_END
    ldr w9, [x27, #Z_AVAIL_OUT]
    ccmp w9, #0, #0, eq
    b.eq 6f
    mov x0, x26
    bl _free
    b 85f
5:  sub x24, x23, x22
    cbz x24, 81f
    add x0, x24, #PK_BYTES
    bl _rt_alloc
    mov x26, x0
    add x0, x26, #PK_BYTES
    mov x1, x22
    mov x2, x24
    bl _memcpy
6:  add x0, x26, #PK_BYTES
    add x23, x0, x24
    mov x1, x23
    bl take_varint
    cbz x1, 86f
    str w0, [x26, #PK_ID]
    sub x9, x23, x1
    stp x1, x9, [x26, #PK_DATA]
    mov x0, x26
    b 99f
86: mov x0, x26
    bl _free
81: CSTR x0, "an empty packet"
    b 80f
82: CSTR x0, "a bad data length"
    b 80f
83: CSTR x0, "a compressed packet below the threshold"
    b 80f
84: CSTR x0, "a compressed packet above the size limit"
    b 80f
85: CSTR x0, "damaged compressed data"
80: bl failbad
90: mov x0, #0
99: LEAVE

; push(x0 PK): hands it to the main thread. Waits while too much is waiting there.
push:
    ENTER
    mov x20, x0
    str xzr, [x20, #PK_NEXT]
    ldr x21, [x20, #PK_LEN]
    add x21, x21, #PK_BYTES
    LOCK
1:  ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 3f
    ldr x9, [x19, #NC_QBYTES]
    cbz x9, 2f
    add x9, x9, x21
    mov x10, #MAX_BACKLOG
    cmp x9, x10
    b.ls 2f
    add x0, x19, #NC_CROOM
    add x1, x19, #NC_LOCK
    bl _pthread_cond_wait
    b 1b
2:  ldr x9, [x19, #NC_QBYTES]
    add x9, x9, x21
    str x9, [x19, #NC_QBYTES]
    ldp x9, x10, [x19, #NC_QHEAD]
    cbz x9, 21f
    str x20, [x10, #PK_NEXT]
    b 22f
21: str x20, [x19, #NC_QHEAD]
22: str x20, [x19, #NC_QTAIL]
    UNLOCK
    b 9f
3:  UNLOCK
    mov x0, x20
    bl pk_free
9:  LEAVE
; event(w0 id) -> PK, not yet pushed
event:
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    mov x0, #PK_BYTES
    bl _rt_alloc
    ldr w9, [sp, #16]
    str w9, [x0, #PK_ID]
    ldr w9, [x19, #NC_EPOCH]
    str w9, [x0, #PK_EPOCH]
    ldp x29, x30, [sp], #32
    ret
setstate:                           ; w0
    add x9, x19, #NC_STATE
    stlr w0, [x9]
    ret

; ---------------------------------------------------------------- names and addresses

; is_literal(x0 host) -> 1 for an IP address, with or without a scope
is_literal:
    ENTER 16 + 272
    mov x20, x0
    mov w0, #2
    mov x1, x20
    mov x2, sp
    bl _inet_pton
    cmp w0, #1
    b.eq 9f
    add x0, sp, #16
    mov x1, x20
    mov x2, #272
    bl _strlcpy
    add x0, sp, #16
    mov w1, #'%'
    bl _strchr
    cbz x0, 1f
    strb wzr, [x0]
1:  mov w0, #30                     ; AF_INET6
    add x1, sp, #16
    mov x2, sp
    bl _inet_pton
    cmp w0, #1
    cset w0, eq
9:  LEAVE

; skip_name(x0 p, x1 end) -> x0 past a name in a DNS message, 0 when it is cut off
skip_name:
1:  cmp x0, x1
    b.hs 8f
    ldrb w9, [x0], #1
    cbz w9, 9f
    cmp w9, #64
    b.hs 2f
    add x0, x0, x9
    b 1b
2:  cmp w9, #192
    b.lo 8f
    cmp x0, x1
    b.hs 8f
    add x0, x0, #1
9:  ret
8:  mov x0, #0
    ret

; _net_srv_parse(const u8 *reply, len, w2 id, char out[264], u32 *port) -> 1 with the first SRV record's
; target (with its final dot) and port, 0 when there is none, -1 for an unusable reply, -2 when it was cut
; to fit UDP (resolver/dns.rs)
FN _net_srv_parse
    ENTER
    mov x20, x0
    add x21, x0, x1
    mov x22, x3
    mov x23, x4
    cmp x1, #12
    b.lo 8f
    ldrh w9, [x20]
    rev16 w9, w9
    cmp w9, w2, uxth
    b.ne 8f
    ldrb w9, [x20, #2]
    tbz w9, #7, 8f
    tbnz w9, #1, 7f
    ldrb w9, [x20, #3]
    and w9, w9, #15
    cmp w9, #3
    b.eq 6f
    cbnz w9, 8f
    ldrh w24, [x20, #4]
    rev16 w24, w24
    ldrh w25, [x20, #6]
    rev16 w25, w25
    add x26, x20, #12
1:  cbz w24, 2f
    sub w24, w24, #1
    mov x0, x26
    mov x1, x21
    bl skip_name
    cbz x0, 8f
    add x26, x0, #4
    cmp x26, x21
    b.hi 8f
    b 1b
2:  cbz w25, 6f
    sub w25, w25, #1
    mov x0, x26
    mov x1, x21
    bl skip_name
    cbz x0, 8f
    sub x9, x21, x0
    cmp x9, #10
    b.lo 8f
    ldr w10, [x0]                   ; type and class
    ldrh w11, [x0, #8]
    rev w10, w10
    rev16 w11, w11
    add x26, x0, #10
    add x12, x26, x11
    cmp x12, x21
    b.hi 8f
    MOV32 w13, (33 << 16) + 1
    cmp w10, w13
    b.eq 3f
    mov x26, x12
    b 2b
3:  cmp w11, #7
    b.lo 8f
    ldrh w9, [x26, #4]
    rev16 w9, w9
    str w9, [x23]
    ; the target: labels, and pointers that only go backwards
    add x9, x26, #6
    mov x10, x9                     ; a pointer must land before this
    mov w11, #0                     ; characters
    mov w12, #128
4:  cmp x9, x21
    b.hs 8f
    ldrb w13, [x9], #1
    cbz w13, 5f
    cmp w13, #64
    b.hs 45f
    add w14, w11, w13
    add w14, w14, #1
    cmp w14, #255
    b.hi 8f
    add x15, x9, x13
    cmp x15, x21
    b.hi 8f
41: ldrb w14, [x9], #1
    cbz w14, 8b
    strb w14, [x22, w11, uxtw]
    add w11, w11, #1
    subs w13, w13, #1
    b.ne 41b
    mov w14, #'.'
    strb w14, [x22, w11, uxtw]
    add w11, w11, #1
    b 4b
45: cmp w13, #192
    b.lo 8f
    cmp x9, x21
    b.hs 8f
    ldrb w14, [x9]
    bfi w14, w13, #8, #6
    add x9, x20, x14
    cmp x9, x10
    b.hs 8f
    mov x10, x9
    subs w12, w12, #1
    b.ne 4b
    b 8f
5:  strb wzr, [x22, w11, uxtw]
    cbz w11, 6f                     ; the root: no such service
    mov w0, #1
    b 9f
6:  mov w0, #0
    b 9f
7:  mov w0, #-2
    b 9f
8:  mov w0, #-1
9:  LEAVE

; ready(w0 fd, w1 events, w2 ms) -> 1 or 0
ready:
    stp x29, x30, [sp, #-32]!
    stp w0, w1, [sp, #16]
    add x0, sp, #16
    mov w1, #1
    bl _poll
    cmp w0, #1
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
; nonblock(w0 fd, w1 on)
nonblock:
    stp x29, x30, [sp, #-32]!
    stp w0, w1, [sp, #16]
    mov w1, #3                      ; F_GETFL
    bl _fcntl
    ldp w9, w1, [sp, #16]
    and w10, w0, #~4                ; O_NONBLOCK
    orr w10, w10, w1, lsl #2
    mov w0, w9
    mov w1, #4                      ; F_SETFL
    sub sp, sp, #16
    str x10, [sp]
    bl _fcntl
    add sp, sp, #16
    ldp x29, x30, [sp], #32
    ret

; srv_ask(x0 sockaddr, w1 its length, x2 query, w3 len, x4 out, x5 port*) -> as _net_srv_parse
.set SA_REPLY, 16
.set SA_CAP, 4096
srv_ask:
    ENTER SA_REPLY + SA_CAP
    mov x20, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
    mov x24, x4
    mov x25, x5
    ldrb w0, [x20, #1]
    mov w1, #2                      ; SOCK_DGRAM
    mov w2, #0
    bl _socket
    mov w26, w0
    tbnz w26, #31, 8f
    mov w1, #1
    bl nonblock
    mov w0, w26
    mov x1, x20
    mov w2, w21
    bl _connect
    cbnz w0, 7f
    mov w0, w26
    mov x1, x22
    mov w2, w23
    mov w3, #0
    bl _send
    cmp x0, x23
    b.ne 7f
    mov w0, w26
    mov w1, #1                      ; POLLIN
    mov w2, #1000
    bl ready
    cbz w0, 7f
    mov w0, w26
    add x1, sp, #SA_REPLY
    mov x2, #512
    mov w3, #0
    bl _recv
    cmp x0, #0
    b.le 7f
    mov x27, x0
    mov w0, w26
    bl _close
    add x0, sp, #SA_REPLY
    mov x1, x27
    ldrh w2, [x22]
    rev16 w2, w2
    mov x3, x24
    mov x4, x25
    bl _net_srv_parse
    cmn w0, #2
    b.ne 9f
    ; again over TCP
    ldrb w0, [x20, #1]
    mov w1, #1
    mov w2, #0
    bl _socket
    mov w26, w0
    tbnz w26, #31, 8f
    mov w1, #1
    bl nonblock
    mov w0, w26
    mov x1, x20
    mov w2, w21
    bl _connect
    mov w0, w26
    mov w1, #4                      ; POLLOUT
    mov w2, #1000
    bl ready
    cbz w0, 7f
    rev16 w9, w23
    strh w9, [sp, #SA_REPLY]
    add x0, sp, #SA_REPLY + 2
    mov x1, x22
    mov x2, x23
    bl _memcpy
    mov w0, w26
    add x1, sp, #SA_REPLY
    add x2, x23, #2
    mov w3, #0
    bl _send
    add x9, x23, #2
    cmp x0, x9
    b.ne 7f
    mov x27, #0                     ; bytes so far
1:  mov w0, w26
    mov w1, #1
    mov w2, #1000
    bl ready
    cbz w0, 7f
    mov w0, w26
    add x1, sp, #SA_REPLY
    add x1, x1, x27
    mov x2, #SA_CAP
    sub x2, x2, x27
    mov w3, #0
    bl _recv
    cmp x0, #0
    b.le 7f
    add x27, x27, x0
    cmp x27, #2
    b.lo 1b
    ldrh w9, [sp, #SA_REPLY]
    rev16 w9, w9
    add x10, x9, #2
    cmp x10, #SA_CAP
    b.hi 7f
    cmp x27, x10
    b.lo 1b
    mov x27, x9
    mov w0, w26
    bl _close
    add x0, sp, #SA_REPLY + 2
    mov x1, x27
    ldrh w2, [x22]
    rev16 w2, w2
    mov x3, x24
    mov x4, x25
    bl _net_srv_parse
    cmn w0, #2
    csinv w0, w0, wzr, ne
    b 9f
7:  mov w0, w26
    bl _close
8:  mov w0, #-1
9:  LEAVE

; srv_lookup(x0 host) -> 1 with NC_THOST and NC_TPORT set from _minecraft._tcp.<host>, else 0
.set SL_QUERY, 0                    ; 320 bytes
.set SL_ADDR, 320                   ; sockaddr, 32 bytes
.set SL_LINE, 352                   ; 64 bytes
.set SL_SIZE, 432
srv_lookup:
    ENTER SL_SIZE
    mov x20, x0
    mov x0, sp
    mov x1, #2
    bl _nc_random
    MOV64 x9, 0x0000000001000001    ; recursion wanted, one question
    str x9, [sp, #2]
    strh wzr, [sp, #10]
    add x21, sp, #12
    add x22, sp, #12 + 254          ; names end before this
    CSTR x23, "_minecraft._tcp"
    mov w24, #0
1:  ; labels of x23
    mov x9, x21                     ; the length byte
    add x21, x21, #1
2:  ldrb w10, [x23], #1
    cbz w10, 3f
    cmp w10, #'.'
    b.eq 3f
    tbnz w10, #7, 80f
    cmp x21, x22
    b.hs 80f
    strb w10, [x21], #1
    b 2b
3:  sub x11, x21, x9
    sub x11, x11, #1
    cmp x11, #63
    b.hi 80f
    cbnz x11, 31f
    cbnz w10, 80f                   ; an empty label inside
    sub x21, x21, #1                ; after a final dot
    b 32f
31: strb w11, [x9]
    cbnz w10, 1b
32: cbnz w24, 4f
    mov w24, #1
    mov x23, x20
    ldrb w9, [x20]
    cbnz w9, 1b
    b 80f
4:  strb wzr, [x21], #1
    MOV32 w9, 0x01002100            ; SRV, IN
    str w9, [x21], #4
    mov x9, sp
    sub w28, w21, w9                ; query length
    ; the system's name servers
    CSTR x0, "/etc/resolv.conf"
.ifdef TEST_ENDPOINTS
    ADR x9, _net_test_resolv
    ldr x9, [x9]
    cmp x9, #0
    csel x0, x9, x0, ne
.endif
    add x1, sp, #SL_LINE
    bl _rt_read_file
    cbz x0, 80f
    mov x26, x0
    ldr x27, [sp, #SL_LINE]
    add x27, x27, x26
    mov x25, x26
    mov w24, #3                     ; servers to try
5:  cmp x25, x27
    b.hs 79f
    ; one line
    mov x23, x25
51: cmp x25, x27
    b.hs 52f
    ldrb w9, [x25], #1
    cmp w9, #'\n'
    b.ne 51b
52: sub x9, x25, x23
    cmp x9, #12
    b.lo 5b
    mov x0, x23
    CSTR x1, "nameserver"
    mov x2, #10
    bl _strncmp
    cbnz w0, 5b
    add x23, x23, #10
    ldrb w9, [x23]
    cmp w9, #' '
    mov w10, #'\t'
    ccmp w9, w10, #4, ne
    b.ne 5b
53: ldrb w9, [x23]
    cmp w9, #' '
    ccmp w9, w10, #4, ne
    b.ne 54f
    add x23, x23, #1
    b 53b
54: add x11, sp, #SL_LINE
    mov w12, #0
55: cmp x23, x25
    b.hs 56f
    ldrb w9, [x23], #1
    cmp w9, #' '
    b.ls 56f
    cmp w9, #'%'
    b.eq 56f
    cmp w12, #60
    b.hs 56f
    strb w9, [x11, w12, uxtw]
    add w12, w12, #1
    b 55b
56: strb wzr, [x11, w12, uxtw]
    stp xzr, xzr, [sp, #SL_ADDR]
    stp xzr, xzr, [sp, #SL_ADDR + 16]
    mov w23, #53
.ifdef TEST_ENDPOINTS
    ADR x9, _net_test_dns
    ldr x9, [x9]
    cmp x9, #0
    csel w23, w9, w23, ne
.endif
    rev16 w23, w23
    strh w23, [sp, #SL_ADDR + 2]
    mov w0, #2
    add x1, sp, #SL_LINE
    add x2, sp, #SL_ADDR + 4
    bl _inet_pton
    mov w9, #0x0210                 ; sin_len 16, AF_INET
    mov w23, #16
    cmp w0, #1
    b.eq 57f
    mov w0, #30
    add x1, sp, #SL_LINE
    add x2, sp, #SL_ADDR + 8
    bl _inet_pton
    cmp w0, #1
    b.ne 5b
    mov w9, #0x1e1c                 ; sin6_len 28, AF_INET6
    mov w23, #28
57: strh w9, [sp, #SL_ADDR]
    ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 79f
    add x0, sp, #SL_ADDR
    mov w1, w23
    mov x2, sp
    mov w3, w28
    FAR x4, NC_THOST
    add x5, x19, #NC_TPORT
    bl srv_ask
    mov w23, w0
    cmp w0, #1
    b.eq 78f
    cbz w0, 79f
    subs w24, w24, #1
    b.ne 5b
79: mov x0, x26
    bl _free
80: mov w0, #0
    b 99f
78: mov x0, x26
    bl _free
    mov w0, #1
99: LEAVE

; resolve(): NC_THOST and NC_TPORT, the address to dial
resolve:
    ENTER
    ldr w9, [x19, #NC_PORT]
    str w9, [x19, #NC_TPORT]
    MOV32 w10, 25565
    cmp w9, w10
    b.ne 1f
    FAR x0, NC_HOST
    bl is_literal
    cbnz w0, 1f
    FAR x0, NC_HOST
    CSTR x1, "localhost"
    bl _strcasecmp
    cbz w0, 1f
    FAR x0, NC_HOST
    bl srv_lookup
    cbnz w0, 9f
    ldr w9, [x19, #NC_PORT]
    str w9, [x19, #NC_TPORT]
1:  FAR x0, NC_THOST
    FAR x1, NC_HOST
    mov x2, #HOST_CAP
    bl _strlcpy
9:  LEAVE

; dial() -> 0 with NC_FD connected, else -1. IPv4 first, a new attempt every 250 ms or when one failed,
; the first to connect wins; the reason is that of the first address (dial.rs).
.set DL_HINT, 0                     ; addrinfo, 48 bytes
.set DL_LIST, 48
.set DL_POLL, 64                    ; 16 pollfd
.set DL_ADDRS, 192                  ; 16 addrinfo*
.set DL_SERVICE, 320
.set DL_OPT, 336
.set DL_SIZE, 352
dial:
    ENTER DL_SIZE
    mov x0, sp
    mov x1, #DL_SIZE
    bl _bzero
    mov w9, #1
    str w9, [sp, #8]                ; ai_socktype SOCK_STREAM
    add x0, sp, #DL_SERVICE
    ldr w1, [x19, #NC_TPORT]
    bl _rt_itoa
    FAR x0, NC_THOST
    add x1, sp, #DL_SERVICE
    mov x2, sp
    add x3, sp, #DL_LIST
    bl _getaddrinfo
    cbz w0, 1f
    FAR x1, NC_HOST
    CSTR x0, "There is no server at the address %s."
    bl fail2
    b 99f
1:  ; IPv4 addresses, then the others
    mov w20, #0                     ; addresses
    mov w9, #0
2:  ldr x10, [sp, #DL_LIST]
3:  cbz x10, 5f
    ldr w11, [x10, #4]
    cmp w11, #2
    cset w11, ne
    cmp w11, w9
    b.ne 4f
    cmp w20, #16
    b.hs 4f
    add x11, sp, #DL_ADDRS
    str x10, [x11, w20, uxtw #3]
    add w20, w20, #1
4:  ldr x10, [x10, #40]
    b 3b
5:  add w9, w9, #1
    cmp w9, #2
    b.lo 2b
    bl _rt_time_ns
    MOV64 x9, CONNECT_TIMEOUT_MS * 1000000
    add x25, x0, x9                 ; deadline
    mov x26, x0                     ; when the next attempt starts
    mov w21, #0                     ; attempts started
    mov w22, #0                     ; attempts that failed
    mov w24, #ETIMEDOUT             ; error of the first address
    mov w23, #-1                    ; the winner
6:  ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 80f
    bl _rt_time_ns
    mov x27, x0
    cmp x27, x25
    b.hs 80f
    cmp w21, w20
    b.hs 8f
    cmp x27, x26
    b.lo 8f
    ; start one
    MOV64 x9, STAGGER_MS * 1000000
    add x26, x27, x9
    add x9, sp, #DL_ADDRS
    ldr x28, [x9, w21, uxtw #3]
    ldr w0, [x28, #4]
    mov w1, #1
    mov w2, #6
    bl _socket
    add x9, sp, #DL_POLL
    add x9, x9, w21, uxtw #3
    mov w10, #4                     ; POLLOUT
    stp w0, w10, [x9]
    add w21, w21, #1
    tbnz w0, #31, 7f
    mov w1, #1
    bl nonblock
    add x9, sp, #DL_POLL
    add x9, x9, w21, uxtw #3
    ldur w0, [x9, #-8]
    ldr x1, [x28, #32]
    ldr w2, [x28, #16]
    bl _connect
    cbz w0, 6b                      ; poll finds it connected
    bl ___error
    ldr w9, [x0]
    cmp w9, #EINPROGRESS
    b.eq 6b
    mov w28, w9
    sub w27, w21, #1
    b 10f
7:  bl ___error
    ldr w28, [x0]
    sub w27, w21, #1
    b 10f
8:  cmp w22, w20
    b.hs 80f                        ; all failed
    ; wait for one, at most until the next start and 100 ms
    add x0, sp, #DL_POLL
    mov w1, w21
    mov w2, #100
    cmp w21, w20
    b.hs 81f
    sub x9, x26, x27
    MOV32 x10, 1000000
    udiv x9, x9, x10
    add x9, x9, #1
    cmp x9, #100
    csel x2, x9, x2, lo
81: bl _poll
    cmp w0, #0
    b.le 6b
    mov w27, #0
9:  cmp w27, w21
    b.hs 6b
    add x9, sp, #DL_POLL
    add x9, x9, w27, uxtw #3
    ldr w28, [x9]
    ldrh w10, [x9, #6]
    cbz w10, 91f
    tbnz w28, #31, 91f
    mov w10, #4
    str w10, [sp, #DL_OPT]
    str wzr, [sp, #DL_OPT + 4]
    mov w0, w28
    mov w1, #SOL_SOCKET
    mov w2, #0x1007                 ; SO_ERROR
    add x3, sp, #DL_OPT + 4
    add x4, sp, #DL_OPT
    bl _getsockopt
    ldr w28, [sp, #DL_OPT + 4]
    cbnz w28, 10f
    add x9, sp, #DL_POLL            ; connected: keep it out of the clean-up
    add x9, x9, w27, uxtw #3
    ldr w23, [x9]
    mov w10, #-1
    str w10, [x9]
    b 80f
91: add w27, w27, #1
    b 9b
10: ; attempt w27 failed with w28: the next may start now
    cmp w27, #0
    csel w24, w28, w24, eq
    add w22, w22, #1
    mov x26, #0
    add x9, sp, #DL_POLL
    add x9, x9, w27, uxtw #3
    ldr w0, [x9]
    mov w10, #-1
    str w10, [x9]
    tbnz w0, #31, 6b
    bl _close
    b 6b
80: mov w27, #0
82: cmp w27, w21
    b.hs 83f
    add x9, sp, #DL_POLL
    add x9, x9, x27, lsl #3
    ldr w0, [x9]
    add w27, w27, #1
    tbnz w0, #31, 82b
    bl _close
    b 82b
83: ldr x0, [sp, #DL_LIST]
    bl _freeaddrinfo
    tbz w23, #31, 84f
    ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 98f
    mov w0, w24
    bl _strerror
    mov x1, x0
    CSTR x0, "Could not connect to the server: %s"
    bl fail2
    b 99f
84: mov w0, w23
    mov w1, #0
    bl nonblock
.macro SOCKOPT level, name, value
    MOV32 w9, \value
    str w9, [sp, #DL_OPT]
    mov w0, w23
    mov w1, #\level
    mov w2, #\name
    add x3, sp, #DL_OPT
    mov w4, #4
    bl _setsockopt
.endm
    SOCKOPT 6, 1, 1                 ; TCP_NODELAY
    SOCKOPT SOL_SOCKET, 0x1022, 1   ; SO_NOSIGPIPE
    SOCKOPT SOL_SOCKET, 8, 1        ; SO_KEEPALIVE
    SOCKOPT 6, 0x10, 10             ; TCP_KEEPALIVE
    SOCKOPT 6, 0x101, 3             ; TCP_KEEPINTVL
    SOCKOPT 6, 0x102, 3             ; TCP_KEEPCNT
    mov x9, #READ_TIMEOUT
.ifdef TEST_ENDPOINTS
    ADR x9, _net_test_timeout
    ldr x9, [x9]
.endif
    stp x9, xzr, [sp, #DL_OPT]
    mov w0, w23
    mov w1, #SOL_SOCKET
    mov w2, #0x1006                 ; SO_RCVTIMEO
    add x3, sp, #DL_OPT
    mov w4, #16
    bl _setsockopt
    mov w0, w23
    mov w1, #SOL_SOCKET
    mov w2, #0x1005                 ; SO_SNDTIMEO
    add x3, sp, #DL_OPT
    mov w4, #16
    bl _setsockopt
    LOCK
    str w23, [x19, #NC_FD]
    ldr w20, [x19, #NC_CANCEL]
    str wzr, [x19, #NC_WSTOP]
    str wzr, [x19, #NC_WERR]
    str wzr, [x19, #NC_ICRYPT]
    str wzr, [x19, #NC_OCRYPT]
    str wzr, [x19, #NC_KEYS]
    mov w9, #-1
    stp w9, w9, [x19, #NC_ITHR]
    str w9, [x19, #NC_BUNDLE]
    mov w9, #NO_THRESHOLD
    str w9, [x19, #NC_PENDT]
    stp xzr, xzr, [x19, #NC_IPOS]
    str xzr, [x19, #NC_OQ + WB_LEN]
    UNLOCK
    cbnz w20, 98f
    add x0, x19, #NC_WTHREAD
    mov x1, #0
    ADR x2, writer
    mov x3, x19
    bl _pthread_create
    cbnz w0, 97f
    mov w9, #1
    str w9, [x19, #NC_WRUN]
    mov w0, #0
    b 99f
97: FAILTEXT "The system has no thread left for the connection."
    b 99f
98: mov w0, #-1
99: LEAVE

; hangup(w0 1 = send what is queued first): ends the writer and closes the socket
hangup:
    ENTER
    mov w20, w0
    LOCK
    mov w9, #1
    str w9, [x19, #NC_WSTOP]
    ldr w0, [x19, #NC_FD]
    tbnz w0, #31, 1f
    cbnz w20, 1f
    mov w1, #2
    bl _shutdown
1:  add x0, x19, #NC_COUT
    bl _pthread_cond_signal
    UNLOCK
    ldr w9, [x19, #NC_WRUN]
    cbz w9, 2f
    ldr x0, [x19, #NC_WTHREAD]
    mov x1, #0
    bl _pthread_join
    str wzr, [x19, #NC_WRUN]
2:  LOCK
    ldr w20, [x19, #NC_FD]
    mov w9, #-1
    str w9, [x19, #NC_FD]
    UNLOCK
    tbnz w20, #31, 3f
    mov w0, w20
    bl _close
3:  LEAVE

; ---------------------------------------------------------------- the connection's thread

net_thread:
    ENTER
    mov x19, x0
    FAR x9, NC_ERR
    ldrb w9, [x9]
    cbnz w9, 8f
1:  bl resolve
    bl dial
    cbnz w0, 7f
    ; handshake: protocol, address, port, intent
    add x0, x19, #NC_PKT
    mov w1, #PROTOCOL
    bl _nw_varint
    FAR x1, NC_THOST
    FAR x9, NC_HOST
    ldr w20, [x19, #NC_TPORT]
    ldr w10, [x19, #NC_PORT]
    ldr w11, [x19, #NC_MODE]        ; a status request names what was typed
    cmp w11, #0
    csel x1, x1, x9, eq
    csel w20, w20, w10, eq
    add x0, x19, #NC_PKT
    bl _nw_str
    add x0, x19, #NC_PKT
    mov w1, w20
    bl _nw_u16
    ldr w9, [x19, #NC_MODE]
    ldr w1, [x19, #NC_INTENT]
    cmp w9, #0
    csinc w1, w1, wzr, eq
    add x0, x19, #NC_PKT
    bl _nw_varint
    mov w0, #0
    bl send_pkt
    ldr w9, [x19, #NC_MODE]
    cbz w9, 2f
    bl status
    b 7f
2:  mov w0, #S_LOGIN
    bl setstate
    bl login
    cbnz w0, 7f
    bl configure
    cbz w0, 3f
    cmp w0, #1
    b.eq 5f
    b 7f
3:  bl play
    cmp w0, #1
    b.eq 5f
    b 7f
5:  ; sent to another server: NC_HOST and NC_PORT are set
    mov w0, #1
    bl hangup
    ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 8f
    mov w9, #3
    str w9, [x19, #NC_INTENT]
    LOCK                            ; nothing may be sent until the new server's configuration is read
    FAR x9, NC_OUT
    str wzr, [x9]
    ldr w9, [x19, #NC_EPOCH]
    add w9, w9, #1
    str w9, [x19, #NC_EPOCH]
    UNLOCK
    MOV32 w0, EV_CONFIG
    bl event
    bl push
    mov w0, #S_CONNECT
    bl setstate
    b 1b
7:  mov w0, #0
    bl hangup
8:  FAR x9, NC_ERR
    ldrb w10, [x9]
    ldr w11, [x19, #NC_MODE]
    orr w10, w10, w11
    cbnz w10, 9f
    FAILTEXT "Disconnected."
9:  mov w0, #S_CLOSED
    bl setstate
    bl nc_drop
    mov x0, #0
    LEAVE
; status(): asks for the server's description and times a ping
status:
    ENTER JV_SIZE + 40
    mov w0, #0
    bl send_pkt                     ; STATUS_REQUEST
1:  bl read_packet
    cbz x0, 90f
    mov x20, x0
    ldr w9, [x20, #PK_ID]
    cbz w9, 2f
    bl pk_free
    b 1b
2:  ldp x1, x2, [x20, #PK_DATA]
    mov x9, #MAX_STATUS
    cmp x2, x9
    b.hi 80f
    mov x0, sp
    bl _nb_init
    ldr x0, [x20, #PK_LEN]
    add x0, x0, #1
    bl _rt_alloc
    str x0, [x19, #NC_JSON]
    mov x2, x0
    mov x0, sp
    mov w1, #32767
    ldr x3, [x20, #PK_LEN]
    add x3, x3, #1
    bl _nb_str_copy
    mov x21, x0
    mov x0, sp
    bl _nb_done
    cbnz w0, 80f
    mov x0, x20
    bl pk_free
    FAR x22, NC_NSR
    ldr x0, [x19, #NC_JSON]
    stp x0, x21, [x22]
    mov x20, #0
    mov w9, #-1
    stp w9, w9, [x22, #NSR_PROTOCOL]
    str w9, [x22, #NSR_MAX]
    mov x1, x21
    bl _json_valid
    cbz w0, 81f
.macro JNUM path, off
    ldr x0, [x19, #NC_JSON]
    mov x1, x21
    CSTR x2, "\path"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 5f
    add x0, sp, #32
    add x1, sp, #56
    bl _json_u64
    cbz w0, 5f
    ldr x9, [sp, #56]
    lsr x10, x9, #31
    cbnz x10, 5f
    str w9, [x22, #\off]
5:
.endm
    JNUM "version|protocol", NSR_PROTOCOL
    JNUM "players|online", NSR_ONLINE
    JNUM "players|max", NSR_MAX
    ldr x0, [x19, #NC_JSON]
    mov x1, x21
    CSTR x2, "version|name"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 3f
    ldr w9, [sp, #32 + JV_TYPE]
    cmp w9, #'s'
    b.ne 3f
    ldr x0, [sp, #32 + JV_LEN]      ; whole first: _json_str gives nothing when it does not fit
    add x0, x0, #1
    bl _rt_alloc
    mov x23, x0
    mov x1, x0
    add x0, sp, #32
    ldr x2, [sp, #32 + JV_LEN]
    add x2, x2, #1
    bl _json_str
    tbnz x0, #63, 31f
    mov x3, x0
    add x0, x22, #NSR_VERSION
    mov x1, #64
    mov x2, x23
    bl _nb_utf8
31: mov x0, x23
    bl _free
3:  ldr x0, [x19, #NC_JSON]
    mov x1, x21
    CSTR x2, "favicon"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 4f
    ldr w9, [sp, #32 + JV_TYPE]
    cmp w9, #'s'
    b.ne 4f
    ldr x0, [sp, #32 + JV_LEN]
    add x0, x0, #1
    bl _rt_alloc
    str x0, [x19, #NC_FAV]
    mov x1, x0
    add x0, sp, #32
    ldr x2, [sp, #32 + JV_LEN]
    add x2, x2, #1
    bl _json_str
    tbnz x0, #63, 4f
    ldr x0, [x19, #NC_FAV]
    CSTR x1, "data:image/png;base64,"
    mov x2, #22
    bl _strncmp
    cbnz w0, 4f
    ldr x9, [x19, #NC_FAV]
    add x9, x9, #22
    str x9, [x22, #NSR_FAVICON]
4:  ldr x0, [x19, #NC_JSON]
    mov x1, x21
    CSTR x2, "description"
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 6f
    ldp x0, x1, [sp, #32 + JV_PTR]
    ldr w9, [sp, #32 + JV_TYPE]
    cmp w9, #'s'                    ; with its quotes
    b.ne 45f
    sub x0, x0, #1
    add x1, x1, #2
45: add x2, x22, #NSR_MOTD
    mov x3, #512
    add x4, x22, #NSR_SPANS
    mov w5, #16
    bl jsontext
    str w1, [x22, #NSR_NSPANS]
6:  ; ping
    add x0, x19, #NC_PKT
    bl ping_time
    mov w0, #1
    bl send_pkt
    bl _rt_time_ns
    mov x21, x0
7:  bl read_packet
    cbz x0, 90f
    ldr w23, [x0, #PK_ID]
    ldr x24, [x0, #PK_LEN]
    bl pk_free
    cmp w23, #1
    ccmp x24, #8, #0, eq
    b.ne 7b
    bl _rt_time_ns
    sub x0, x0, x21
    MOV32 x9, 1000000
    udiv x0, x0, x9
    str w0, [x22, #NSR_LATENCY]
    b 99f
80: mov x0, x20
    bl pk_free
81: CSTR x0, "its status is no valid text"
    bl failbad
90:
99: LEAVE
ping_time:                          ; x0 WB: any number does, the server sends it back
    mov x1, #1
    b _nw_i64

; jsontext(x0 JSON, x1 len, x2 out, x3 cap, x4 spans, w5 max) -> x0 length, w1 spans. Text that is no
; component shows as it is.
jsontext:
    ENTER WB_SIZE + RB_SIZE + NV_SIZE + 16
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x24, x4
    mov w25, w5
    mov x0, sp
    bl _nw_init
    mov x0, sp
    mov x1, x20
    mov x2, x21
    bl _nb_json_nbt
    cbnz w0, 1f
    ldp x1, x2, [sp]
    add x0, sp, #WB_SIZE
    bl _nb_init
    add x0, sp, #WB_SIZE
    add x1, sp, #WB_SIZE + RB_SIZE
    bl _nb_nbt_trusted
    cbz w0, 1f
    mov x0, x22
    mov x1, x23
    add x2, sp, #WB_SIZE + RB_SIZE
    mov x3, x24
    mov w4, w25
    bl _nb_text_json
    mov x20, x0
    mov w21, w1
    cbnz x0, 2f
1:  mov x0, x22
    cmp x23, #201
    mov x1, #201
    csel x1, x23, x1, lo
    mov x2, x20
    mov x3, x21
    bl _nb_utf8
    mov x20, x0
    mov w21, #0
2:  mov x0, sp
    bl _nw_free
    mov x0, x20
    mov w1, w21
    LEAVE

; failnbt(x0 RB): the reason is a text component as NBT, the whole rest of the packet
failnbt:
    ENTER NV_SIZE
    mov x1, sp
    bl _nb_nbt_trusted
    cbz w0, 1f
    FAR x0, NC_ERR
    ldrb w9, [x0]
    cbnz w9, 9f
    mov x1, #ERR_CAP
    mov x2, sp
    mov x3, #0
    mov w4, #0
    bl _nb_text
    cbnz x0, 9f
1:  FAILTEXT "Disconnected by the server."
9:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- login

; login() -> 0 once the server accepted us, else -1 (packets/login.rs, crypto/session.rs)
.set LG_RB, 0
.set LG_UUID, 32
.set LG_NAME, 48                    ; 272 bytes
.set LG_SIZE, 320
login:
    ENTER LG_SIZE
    ; HELLO: name and id
    add x0, x19, #NC_PKT
    FAR x1, NC_NAME
    bl _nw_str
    add x0, x19, #NC_PKT
    add x1, x19, #NC_UUID
    mov x2, #16
    bl _nw_bytes
    mov w0, #0
    bl send_pkt
1:  bl read_packet
    cbz x0, 90f
    mov x20, x0
    ldp x1, x2, [x20, #PK_DATA]
    mov x0, sp
    bl _nb_init
    ldr w9, [x20, #PK_ID]
    cmp w9, #6
    b.hi 8f                         ; unknown packets are skipped
    ADR x10, login_table
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
.p2align 2
login_table:
    .long 10f - login_table
    .long 11f - login_table
    .long 12f - login_table
    .long 13f - login_table
    .long 14f - login_table
    .long 15f - login_table
    .long 16f - login_table

10: ; DISCONNECT {JSON}
    mov x0, sp
    MOV32 w1, 262144
    add x2, sp, #LG_UUID
    bl _nb_str
    cbz x0, 80f
    FAR x2, NC_ERR
    ldrb w9, [x2]
    cbnz w9, 85f
    ldr x1, [sp, #LG_UUID]
    mov x3, #ERR_CAP
    mov x4, #0
    mov w5, #0
    bl jsontext
    cbnz x0, 85f
    FAILTEXT "Disconnected by the server."
    b 85f

11: ; KEY {i64 salt, server name, public key, should_authenticate}
    mov x0, sp
    bl key_packet
    cbnz w0, 85f
    b 8f

12: ; LOGIN_FINISHED {uuid, name, properties, session, options}
    mov x0, sp
    mov x1, #16
    bl _nb_bytes
    cbz x0, 80f
    ldr q0, [x0]
    str q0, [sp, #LG_UUID]
    mov x0, sp
    mov w1, #16
    add x2, sp, #LG_NAME
    mov x3, #64
    bl _nb_str_copy
    mov x0, sp
    mov w1, #16
    bl _nb_count
    mov w21, w0
121: cbz w21, 122f
    sub w21, w21, #1
    mov x0, sp
    mov w1, #64
    add x2, sp, #LG_NAME + 64
    bl _nb_str
    mov x0, sp
    mov w1, #32767
    add x2, sp, #LG_NAME + 64
    bl _nb_str
    mov x0, sp
    bl _nb_bool
    cbz w0, 121b
    mov x0, sp
    mov w1, #1024
    add x2, sp, #LG_NAME + 64
    bl _nb_str
    b 121b
122: mov x0, sp
    mov x1, #16                     ; the session's id
    bl _nb_bytes
    mov x0, sp
    bl _nb_u8
    mov w22, w0
    mov x0, sp
    bl _nb_done
    cbnz w0, 80f
    ldr q0, [sp, #LG_UUID]
    str q0, [x19, #NC_UUID]
    FAR x0, NC_NAME
    add x1, sp, #LG_NAME
    mov x2, #64
    bl _strlcpy
    mov w0, w22
    mov w1, #3                      ; LOGIN_ACKNOWLEDGED
    bl options
    cbnz w0, 85f
    mov x0, x20
    bl pk_free
    mov w0, #0
    b 99f

13: ; SETUP_COMPRESSION {threshold}: used once an options flag turns it on
    mov x0, sp
    bl _nb_varint
    mov w21, w0
    mov x0, sp
    bl _nb_done
    cbnz w0, 80f
    cmp w21, #0
    csinv w21, w21, wzr, ge         ; negative: off
    str w21, [x19, #NC_PENDT]
    b 8f

14: ; CUSTOM_QUERY {id, channel, data}: never understood, as in vanilla
    mov x0, sp
    bl _nb_varint
    mov w21, w0
    mov x0, sp
    add x1, sp, #LG_NAME
    mov x2, #256
    bl _nb_ident
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 80f
    add x0, x19, #NC_PKT
    mov w1, w21
    bl _nw_varint
    add x0, x19, #NC_PKT
    mov w1, #0
    bl _nw_u8
    mov w0, #2
    bl send_pkt
    b 8f

15: ; COOKIE_REQUEST
    mov x0, sp
    mov w1, #4
    bl cookie_request
    cbnz w0, 80f
    b 8f

16: ; APPLY_OPTIONS {flags}
    mov x0, sp
    bl _nb_u8
    mov w21, w0
    mov x0, sp
    bl _nb_done
    cbnz w0, 80f
    mov w0, w21
    mov w1, #5                      ; OPTIONS_APPLIED
    bl options
    cbnz w0, 85f
8:  mov x0, x20
    bl pk_free
    b 1b
80: ldr x0, [sp, #RB_ERR]
    bl failbad
85: mov x0, x20
    bl pk_free
90: mov w0, #-1
99: LEAVE

; options(w0 flags: 1 encryption, 2 compression, w1 id of the answer) -> 0 or -1. What arrives after this
; packet is in the new form; the answer still goes out in the old one.
options:
    ENTER
    mov w20, w0
    mov w21, w1
    tbz w20, #1, 1f
    ldr w9, [x19, #NC_PENDT]
    mov w10, #NO_THRESHOLD
    cmp w9, w10
    b.eq 7f
    str w9, [x19, #NC_ITHR]
1:  tbz w20, #0, 2f
    ldr w9, [x19, #NC_KEYS]
    cbz w9, 8f
    str wzr, [x19, #NC_KEYS]
    add x0, x19, #NC_CFIN
    FAR x9, NC_NK
    add x1, x9, #NK_A2B
    add x2, x9, #NK_IVIN
    bl _nc_cfb8_init
    ldr x9, [x19, #NC_IBUF]         ; bytes that came along with this packet
    ldp x10, x11, [x19, #NC_IPOS]
    add x0, x19, #NC_CFIN
    add x1, x9, x10
    sub x2, x11, x10
    bl _nc_cfb8_dec
    mov w9, #1
    str w9, [x19, #NC_ICRYPT]
2:  mov w0, w21
    bl send_pkt
    LOCK
    tbz w20, #1, 3f
    ldr w9, [x19, #NC_PENDT]
    str w9, [x19, #NC_OTHR]
3:  tbz w20, #0, 4f
    add x0, x19, #NC_CFOUT
    FAR x9, NC_NK
    add x1, x9, #NK_B2A
    add x2, x9, #NK_IVOUT
    bl _nc_cfb8_init
    mov w9, #1
    str w9, [x19, #NC_OCRYPT]
    FAR x0, NC_NK
    mov x1, #NK_SIZE
    bl _bzero
4:  UNLOCK
    mov w0, #0
    b 9f
7:  CSTR x0, "compression was enabled without a threshold"
    bl failbad
    b 9f
8:  CSTR x0, "encryption was enabled before the key exchange"
    bl failbad
9:  LEAVE

; key_packet(x0 RB) -> 0 or -1: agrees on a secret, tells the session service when asked to, and answers
key_packet:
    ENTER 16
    mov x20, x0
    bl _nb_i64
    mov x21, x0
    mov x0, x20
    mov w1, #20
    FAR x2, NC_SID
    mov x3, #64
    bl _nb_str_copy
    mov x22, x0
    mov x0, x20
    mov w1, #384
    mov x2, sp
    bl _nb_byte_array
    mov x23, x0
    mov x0, x20
    bl _nb_bool
    mov w24, w0
    mov x0, x20
    bl _nb_done
    cbnz w0, 7f
    FAR x0, NC_SDER
    mov x1, x23
    ldr x2, [sp]
    bl _memcpy
    FAR x0, NC_SDER
    ldr x1, [sp]
    bl _nc_spki_key
    mov x25, x0
    cbz x0, 6f
    FAR x0, NC_PRIV
    mov x1, #32
    bl _nc_random
    FAR x26, NC_NK
    mov x0, x26                     ; the public key passes through NK_SHARED
    FAR x1, NC_PRIV
    bl _nc_x25519_base
    FAR x0, NC_DER
    mov x1, x26
    bl _nc_spki
    mov x0, x26
    FAR x1, NC_PRIV
    mov x2, x25
    bl _nc_x25519
    mov w27, w0
    FAR x0, NC_PRIV
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    cbnz w27, 6f
    str x21, [x26, #NK_SALT]
    mov w9, #PROTOCOL
    stp w9, w24, [x26, #NK_PROTO]
    FAR x9, NC_SID
    stp x9, x22, [x26, #NK_ANAME]
    FAR x9, NC_SDER
    ldr x10, [sp]
    stp x9, x10, [x26, #NK_AKEY]
    FAR x0, NC_NAME
    bl _strlen
    FAR x9, NC_NAME
    stp x9, x0, [x26, #NK_BNAME]
    FAR x9, NC_DER
    mov x10, #44
    stp x9, x10, [x26, #NK_BKEY]
    mov x0, x26
    bl _nc_session
    cbnz w0, 6f
    cbz w24, 1f
    add x0, x26, #NK_JOIN
    bl join
    cbnz w0, 8f
1:  mov w9, #1
    str w9, [x19, #NC_KEYS]
    add x0, x19, #NC_PKT
    FAR x1, NC_DER
    mov x2, #44
    bl _nw_byte_array
    add x0, x19, #NC_PKT
    add x1, x26, #NK_DIGEST
    mov x2, #32
    bl _nw_bytes
    mov w0, #1
    bl send_pkt
    mov w0, #0
    b 9f
6:  CSTR x0, "a malformed public key"
    bl failbad
    b 9f
7:  ldr x0, [x20, #RB_ERR]
    bl failbad
    b 9f
8:  mov w0, #-1
9:  LEAVE

; join(x0 server hash) -> 0 or -1: tells the session service that this account joins (auth.rs join_server)
.set JN_HR, 0
.set JN_JV, 24
.set JN_URL, 48                     ; 512 bytes
.set JN_SIZE, 560
join:
    ENTER JN_SIZE
    mov x20, x0
    ldr x9, [x19, #NC_TOKEN]
    FAR x10, NC_JUUID
    ldrb w10, [x10]
    cbz x9, 10f
    cbz w10, 10f
    mov w21, #2                     ; a try without an answer is worth another
1:  ; the services' directory names the address
.ifdef TEST_ENDPOINTS
    ADR x9, _net_test_http
    ldr x9, [x9]
    cbz x9, 11f                     ; no port, no request: never the real servers instead
    str x9, [sp, #-16]!
    add x0, sp, #16 + JN_URL
    mov x1, #512
    CSTR x2, "http://127.0.0.1:%ld/minecraft/client"
    bl _snprintf
    add sp, sp, #16
    add x1, sp, #JN_URL
.else
    CSTR x1, "https://discovery.minecraftservices.com/minecraft/client"
.endif
    CSTR x0, "GET"
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    add x6, sp, #JN_HR
    bl _http_send
    cbnz w0, 7f
    strb wzr, [sp, #JN_URL]
    ldr w9, [sp, #JN_HR + HR_STATUS]
    cmp w9, #200
    b.ne 2f
    ldp x0, x1, [sp, #JN_HR + HR_BODY]
    CSTR x2, "discovery|session|endpoints|join|uri"
    add x3, sp, #JN_JV
    bl _json_find
    cmp w0, #1
    b.ne 2f
    add x0, sp, #JN_JV
    add x1, sp, #JN_URL
    mov x2, #512
    bl _json_str
2:  ldr x0, [sp, #JN_HR + HR_BODY]
    bl _free
    ldrb w9, [sp, #JN_URL]
    cbz w9, 7f
    ; {accessToken, selectedProfile, serverId}
    ldr x0, [x19, #NC_TOKEN]
    bl _strlen
    mov w9, #6
    madd x22, x0, x9, x9
    add x22, x22, #256
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    CSTR x1, "{\"accessToken\":"
    bl _strcpy
    add x0, x23, #15
    sub x1, x22, #15
    ldr x2, [x19, #NC_TOKEN]
    bl _json_quote
    tbnz x0, #63, 3f
    add x9, x23, x0
    add x0, x9, #15
    FAR x10, NC_JUUID
    stp x10, x20, [sp, #-16]!
    mov x1, #200
    CSTR x2, ",\"selectedProfile\":\"%s\",\"serverId\":\"%s\"}"
    bl _snprintf
    add sp, sp, #16
3:  mov x0, x23
    bl _strlen
    mov x5, x0
    CSTR x0, "POST"
    add x1, sp, #JN_URL
    CSTR x2, "application/json; charset=utf-8"
    mov x3, #0
    mov x4, x23
    add x6, sp, #JN_HR
    bl _http_send
    mov w24, w0
    mov x0, x23
    mov x1, x22
    mov w2, #0
    mov x3, x22
    bl _memset_s
    mov x0, x23
    bl _free
    cbnz w24, 7f
    ldr w24, [sp, #JN_HR + HR_STATUS]
    strb wzr, [sp, #JN_URL]
    ldp x0, x1, [sp, #JN_HR + HR_BODY]
    CSTR x2, "error"
    add x3, sp, #JN_JV
    bl _json_find
    cmp w0, #1
    b.ne 4f
    add x0, sp, #JN_JV
    add x1, sp, #JN_URL
    mov x2, #512
    bl _json_str
4:  ldr x0, [sp, #JN_HR + HR_BODY]
    bl _free
    sub w9, w24, #200
    cmp w9, #100
    b.lo 9f
.macro JERR text, label
    add x0, sp, #JN_URL
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \label
.endm
    JERR "ForbiddenOperationException", 12f
    JERR "multiplayer.access.banned", 13f
    JERR "FORCED_USERNAME_CHANGE", 13f
    JERR "InsufficientPrivilegesException", 14f
    cmp w24, #401
    b.eq 12f
    cmp w24, #429
    b.eq 15f
    cmp w24, #500
    b.hs 7f
    FAILTEXT "The Minecraft session service refused this account."
    b 99f
7:  ldr w9, [x19, #NC_CANCEL]
    cbnz w9, 98f
    subs w21, w21, #1
    b.eq 11f
    MOV32 w0, 500000
    bl _usleep
    b 1b
9:  mov w0, #0
    b 99f
10: FAILTEXT "This server only lets in players who are signed in to a Minecraft account. Sign in and try again."
    b 99f
11: FAILKEY "disconnect.loginFailedInfo.serversUnavailable", "The Minecraft session service does not answer. Try again later."
    b 99f
12: FAILKEY "disconnect.loginFailedInfo.invalidSession", "The sign-in has expired. Sign in again."
    b 99f
13: FAILKEY "disconnect.loginFailedInfo.userBanned", "This account may not play online."
    b 99f
14: FAILKEY "disconnect.loginFailedInfo.insufficientPrivileges", "Multiplayer is turned off for this account."
    b 99f
15: FAILTEXT "Too many sign-ins in a short time. Wait a moment and try again."
    b 99f
98: mov w0, #-1
99: LEAVE

; ---------------------------------------------------------------- cookies

; cookie_find(x0 key) -> its slot or 0
cookie_find:
    ENTER
    mov x20, x0
    ldr w21, [x19, #NC_COOKN]
    ldr x22, [x19, #NC_COOKIES]
1:  cbz w21, 8f
    ldr x0, [x22]
    mov x1, x20
    bl _strcmp
    cbz w0, 7f
    add x22, x22, #24
    sub w21, w21, #1
    b 1b
7:  mov x0, x22
    b 9f
8:  mov x0, #0
9:  LEAVE
; cookie_request(x0 RB, w1 id of the answer) -> 0, or -1 with the RB's error. Answers with the cookie or none.
cookie_request:
    ENTER 512
    mov x20, x0
    mov w21, w1
    mov x1, sp
    mov x2, #512
    bl _nb_ident
    mov x0, x20
    bl _nb_done
    cbnz w0, 9f
    add x0, x19, #NC_PKT
    mov x1, sp
    bl _nw_str
    mov x0, sp
    bl cookie_find
    mov x22, x0
    cmp x0, #0
    cset w1, ne
    add x0, x19, #NC_PKT
    bl _nw_bool
    cbz x22, 1f
    add x0, x19, #NC_PKT
    ldp x1, x2, [x22, #8]
    bl _nw_byte_array
1:  mov w0, w21
    bl send_pkt
    mov w0, #0
9:  LEAVE
; store_cookie(x0 RB) -> 0, -1 with the RB's error, or -2 with the reason kept: {Ident, bytes up to 5120}
store_cookie:
    ENTER 528
    mov x20, x0
    add x1, sp, #16
    mov x2, #512
    bl _nb_ident
    mov x0, x20
    mov w1, #5120
    mov x2, sp
    bl _nb_byte_array
    mov x21, x0
    mov x0, x20
    bl _nb_done
    cbnz w0, 9f
    add x0, sp, #16
    bl cookie_find
    mov x22, x0
    ldr x23, [x19, #NC_COOKBYTES]
    cbz x22, 1f
    ldr x9, [x22, #16]
    sub x23, x23, x9
    b 2f
1:  add x0, sp, #16
    bl _strlen
    add x23, x23, x0
2:  ldr x9, [sp]
    add x23, x23, x9
    mov x10, #COOKIE_TOTAL
    cmp x23, x10
    b.hi 8f
    cbnz x22, 4f
    ldr w9, [x19, #NC_COOKN]
    cmp w9, #COOKIES
    b.hs 8f
    ldr x24, [x19, #NC_COOKIES]
    cbnz x24, 3f
    mov x0, #COOKIES * 24
    bl _rt_alloc
    str x0, [x19, #NC_COOKIES]
    mov x24, x0
3:  add x0, sp, #16
    bl _strdup
    ldr w9, [x19, #NC_COOKN]
    mov w10, #24
    umaddl x22, w9, w10, x24
    add w9, w9, #1
    str w9, [x19, #NC_COOKN]
    stp x0, xzr, [x22]
4:  str x23, [x19, #NC_COOKBYTES]
    ldr x0, [x22, #8]
    bl _free
    ldr x0, [sp]
    add x0, x0, #1
    bl _rt_alloc
    ldr x2, [sp]
    stp x0, x2, [x22, #8]
    mov x1, x21
    bl _memcpy
    mov w0, #0
    b 9f
8:  FAILTEXT "The server stored more cookies than allowed."
    mov w0, #-2
9:  LEAVE

; ---------------------------------------------------------------- packets of configuration and play alike

; pack_push(x0 RB, w1 id of the answer) -> 0 or -1: a resource pack, for srvpack.s; declined in a program without it.
; {uuid, url, hash, required, optional text} (packets/configuration.rs ResourcePackPush; action 1 = declined)
pack_push:
    ENTER 32
    mov x20, x0
    mov w21, w1
    mov x1, #16
    bl _nb_bytes
    mov x22, x0
    mov x0, x20
    mov w1, #32767
    add x2, sp, #8
    bl _nb_str
    mov x23, x0
    mov x0, x20
    mov w1, #40
    add x2, sp, #16
    bl _nb_str
    mov x24, x0
    mov x0, x20
    bl _nb_bool
    mov w25, w0
    mov x26, #0                     ; the text as it comes: type, payload
    mov x27, #0
    mov x0, x20
    bl _nb_bool
    cbz w0, 1f
    ldr x26, [x20, #RB_PTR]
    mov x0, x20
    mov x1, #0
    bl _nb_nbt_trusted
    ldr x27, [x20, #RB_PTR]
    sub x27, x27, x26
1:  mov x0, x20
    bl _nb_done
    cbnz w0, 9f
    mov x0, x23
    ldr x1, [sp, #8]
    bl _strndup
    mov x23, x0
    mov x0, x24
    ldr x1, [sp, #16]
    bl _strndup
    mov x24, x0
    mov x0, x22
    mov x1, x23
    mov x2, x24
    mov w3, w25
    mov x4, x26
    mov x5, x27
    bl _srp_push
    mov w25, w0
    mov x0, x23
    bl _free
    mov x0, x24
    bl _free
    mov w0, #0
    cbz w25, 9f                     ; _net_poll sends the answers
    add x0, x19, #NC_PKT
    mov x1, x22
    mov x2, #16
    bl _nw_bytes
    add x0, x19, #NC_PKT
    mov w1, #1
    bl _nw_varint
    mov w0, w21
    bl send_pkt
    mov w0, #0
9:  LEAVE

; pack_pop(x0 RB) -> 0 or -1: {bool, uuid}, all of them without an id
pack_pop:
    ENTER
    mov x20, x0
    bl _nb_bool
    mov x21, #0
    cbz w0, 1f
    mov x0, x20
    mov x1, #16
    bl _nb_bytes
    mov x21, x0
1:  mov x0, x20
    bl _nb_done
    cbnz w0, 9f
    mov x0, x21
    bl _srp_pop
    mov w0, #0
9:  LEAVE

; pack_answers(): what the server may know by now about its resource packs. The main thread, or none at all in the login:
; the id depends on what the server has last heard from us
pack_answers:
    ENTER 32
1:  FAR x9, NC_OUT
    ldr w9, [x9]
    cbz w9, 9f
    mov x0, sp
    bl _srp_reply
    tbnz w0, #31, 9f
    strb w0, [sp, #16]
    LOCK
    FAR x9, NC_OUT
    ldr w9, [x9]
    cbz w9, 2f
    cmp w9, #2
    mov w0, #6
    mov w9, #50
    csel w0, w9, w0, eq
    mov x1, sp
    mov x2, #17
    bl send_raw
2:  UNLOCK
    b 1b
9:  LEAVE

; Without srvpack.s
.macro WEAKNO f
.globl \f
.weak_definition \f
\f:
    mov w0, #-1
    ret
.endm
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
net_filler:
    nop
    WEAKNO _srp_push
    WEAKNO _srp_pop
    WEAKNO _srp_reply
    WEAKNO _srp_connect
    WEAKNO _srp_disconnect
.text
.p2align 2

; echo(x0 RB, x1 bytes, w2 id) -> 0 or -1: sends a fixed-size body back: keep-alive and ping
echo:
    ENTER
    mov x20, x0
    mov x21, x1
    mov w22, w2
    bl _nb_bytes
    mov x23, x0
    mov x0, x20
    bl _nb_done
    cbnz w0, 9f
    add x0, x19, #NC_PKT
    mov x1, x23
    mov x2, x21
    bl _nw_bytes
    mov w0, w22
    bl send_pkt
    mov w0, #0
9:  LEAVE

; transfer(x0 RB) -> 0 with NC_HOST and NC_PORT set, or -1: {host, VarInt port}
transfer:
    ENTER 272
    mov x20, x0
    mov w1, #32767
    add x2, sp, #0
    mov x3, #HOST_CAP
    bl _nb_str_copy
    mov x21, x0
    mov x0, x20
    bl _nb_varint
    mov w22, w0
    mov x0, x20
    bl _nb_left                     ; nothing after the port matters to a reconnect
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 8f
    cbz x21, 7f
    cmp x21, #255
    b.hi 7f
    lsr w9, w22, #16
    cbnz w9, 7f
    FAR x0, NC_HOST
    mov x1, sp
    mov x2, #HOST_CAP
    bl _strlcpy
    str w22, [x19, #NC_PORT]
    mov w0, #0
    b 9f
7:  mov x0, x20
    CSTR x1, "a transfer to a bad address"
    bl _nb_fail
8:  mov w0, #-1
9:  LEAVE

; brand(x0 RB): keeps the server's name for itself when this custom payload is minecraft:brand
brand:
    ENTER 32 + 256
    ldp x1, x2, [x0]
    sub x2, x2, x1
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #32
    mov x2, #256
    bl _nb_ident
    add x0, sp, #32
    CSTR x1, "minecraft:brand"
    bl _strcmp
    cbnz w0, 9f
    mov x0, sp
    mov w1, #32767
    add x2, sp, #32
    mov x3, #128
    bl _nb_str_copy
    LOCK
    FAR x0, NC_BRAND
    add x1, sp, #32
    mov x2, #128
    bl _strlcpy
    UNLOCK
9:  LEAVE

; ---------------------------------------------------------------- configuration

; hello_config(): what a client sends right after its login: brand, an empty mod list, its settings
hello_config:
    ENTER
    add x0, x19, #NC_PKT
    CSTR x1, "minecraft:brand"
    bl _nw_str
    add x0, x19, #NC_PKT
    CSTR x1, "vanilla"
    bl _nw_str
    mov w0, #2
    bl send_pkt
    add x0, x19, #NC_PKT
    CSTR x1, "minecraft:mod_list"
    bl _nw_str
    add x0, x19, #NC_PKT
    mov w1, #0
    bl _nw_u8
    mov w0, #2
    bl send_pkt
    add x0, x19, #NC_PKT            ; ClientInformation
    CSTR x1, "en_us"
    bl _nw_str
    add x0, x19, #NC_PKT
    ADR x9, _net_view_distance
    ldr w1, [x9]
    bl _nw_u8
    add x0, x19, #NC_PKT
    ADR x1, client_info
    mov x2, #7
    bl _nw_bytes
    mov w0, #0
    bl send_pkt
    LEAVE
.section __TEXT,__const
client_info: .byte 0, 1, 0x7f, 1, 0, 1, 0 ; chat shown, colors, skin parts, right hand, no filter, listed, all particles
.text
.p2align 2

; configure() -> 0 when play starts, 1 for a transfer, -1 with the reason kept
.set CG_RB, 0
.set CG_NAME, 32                    ; 3 strings of 256 bytes
.set CG_WB, 800
.set CG_SIZE, 832
configure:
    ENTER CG_SIZE
    mov w0, #S_CONFIG
    bl setstate
    bl hello_config
    FAR x9, NC_OUT
    mov w10, #1
    str w10, [x9]
    b config_loop
reconfigure:                        ; the same after START_CONFIGURATION
    ENTER CG_SIZE
    mov w0, #S_CONFIG
    bl setstate
config_loop:
    add x0, sp, #CG_WB
    bl _nw_init
1:  bl read_packet
    cbz x0, 90f
    mov x20, x0
    ldp x1, x2, [x20, #PK_DATA]
    mov x0, sp
    bl _nb_init
    ldr w9, [x20, #PK_ID]
    cmp w9, #20
    b.hi 8f
    ADR x10, config_table
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    mov x0, sp
    br x10
.p2align 2
config_table:
    .long 10f - config_table        ; COOKIE_REQUEST
    .long 11f - config_table        ; CUSTOM_PAYLOAD
    .long 12f - config_table        ; DISCONNECT
    .long 13f - config_table        ; FINISH_CONFIGURATION
    .long 14f - config_table        ; KEEP_ALIVE
    .long 15f - config_table        ; PING
    .long 8f - config_table         ; RESET_CHAT
    .long 17f - config_table        ; REGISTRY_DATA
    .long 18f - config_table        ; RESOURCE_PACK_POP
    .long 19f - config_table        ; RESOURCE_PACK_PUSH
    .long 8f - config_table         ; POST_EFFECTS
    .long 21f - config_table        ; STORE_COOKIE
    .long 22f - config_table        ; TRANSFER
    .long 23f - config_table        ; UPDATE_ENABLED_FEATURES
    .long 24f - config_table        ; UPDATE_TAGS
    .long 25f - config_table        ; SELECT_KNOWN_PACKS
    .long 8f - config_table         ; CUSTOM_REPORT_DETAILS
    .long 8f - config_table         ; SERVER_LINKS
    .long 8f - config_table         ; CLEAR_DIALOG
    .long 8f - config_table         ; SHOW_DIALOG
    .long 30f - config_table        ; CODE_OF_CONDUCT
10: mov w1, #1
    bl cookie_request
    b 7f
11: bl brand
    b 8f
12: bl failnbt
    b 85f
14: mov x1, #8
    mov w2, #4
    bl echo
    b 7f
15: mov x1, #4
    mov w2, #5
    bl echo
    b 7f
17: ldp x0, x1, [x20, #PK_DATA]
    bl parse_registry
    cbnz w0, 85f
    b 8f
18: bl pack_pop
    b 7f
19: mov w1, #6
    bl pack_push
    b 7f
21: bl store_cookie
    cmn w0, #2
    b.eq 85f
    b 7f
22: bl transfer
    cbnz w0, 80f
    mov w21, #1
    b 95f
23: ldp x0, x1, [x20, #PK_DATA]
    bl parse_features
    cbnz w0, 85f
    b 8f
24: mov w0, #1
    bl newpart
    ldp x1, x2, [x20, #PK_DATA]
    bl parse_tags
    cbz x0, 8f
    bl failbad
    b 85f
25: ; the packs both sides have: only the game's own data pack of this version (net/known_packs.rs)
    add x9, sp, #CG_WB
    str xzr, [x9, #WB_LEN]
    bl _nb_list
    mov w21, w0
    mov w22, #0
26: cbz w21, 29f
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 80f
    sub w21, w21, #1
    mov w23, #0
    mov w24, #1
27: mov x0, sp
    mov w1, #32767
    add x2, sp, #CG_NAME
    mov w9, #256
    umaddl x2, w23, w9, x2
    mov x3, #256
    bl _nb_str_copy
    add x0, sp, #CG_NAME
    mov w9, #256
    umaddl x0, w23, w9, x0
    ADR x9, core_pack
    ldr x1, [x9, w23, uxtw #3]
    bl _strcmp
    cmp w0, #0
    csel w24, w24, wzr, eq
    add w23, w23, #1
    cmp w23, #3
    b.lo 27b
    cbz w24, 26b
    cmp w22, #64
    b.hs 26b
    add w22, w22, #1
    mov w23, #0
28: add x0, sp, #CG_WB
    ADR x9, core_pack
    ldr x1, [x9, w23, uxtw #3]
    bl _nw_str
    add w23, w23, #1
    cmp w23, #3
    b.lo 28b
    b 26b
29: mov x0, sp
    bl _nb_done
    cbnz w0, 80f
    add x0, x19, #NC_PKT
    mov w1, w22
    bl _nw_varint
    add x0, x19, #NC_PKT
    add x9, sp, #CG_WB
    ldp x1, x2, [x9]
    bl _nw_bytes
    mov w0, #7
    bl send_pkt
    b 8f
30: ; the player has to accept this: _net_conduct
    mov w1, #32767
    add x2, sp, #CG_NAME
    bl _nb_str
    cbz x0, 80f
    mov x21, x0
    ldr x0, [sp, #CG_NAME]
    mov w9, #3
    madd x22, x0, x9, x9            ; replaced bytes grow to three
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    mov x1, x22
    mov x2, x21
    ldr x3, [sp, #CG_NAME]
    bl _nb_utf8
    LOCK
    ldr x21, [x19, #NC_CONDUCT]
    str x23, [x19, #NC_CONDUCT]
    UNLOCK
    mov x0, x21
    bl _free
    b 8f
7:  cbnz w0, 80f
8:  mov x0, x20
    bl pk_free
    b 1b

13: ; FINISH_CONFIGURATION: what was not sent again stays as it was
    bl _nb_done
    cbnz w0, 80f
    MOV32 w0, EV_READY
    bl event
    mov x21, x0
    mov w22, #0
31: add x9, x19, #NC_NEW
    add x9, x9, w22, uxtw #3
    ldr x23, [x9]
    str xzr, [x9]
    ldr x0, [x9, #NC_LAST - NC_NEW]
    cbz x23, 32f
    str x23, [x9, #NC_LAST - NC_NEW]
    bl pt_release
    b 33f
32: mov x23, x0
33: cbz x23, 34f
    mov w9, #1
    ldaddal w9, w9, [x23]
34: add x9, x21, #PK_CFG
    str x23, [x9, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #3
    b.lo 31b
    LOCK
    mov w0, #3                      ; FINISH_CONFIGURATION
    mov x1, #0
    mov x2, #0
    bl send_raw
    FAR x9, NC_OUT
    mov w10, #2
    str w10, [x9]
    UNLOCK
    mov w0, #S_PLAY
    bl setstate
    mov x0, x21
    bl push
    mov w21, #0
    b 95f
80: ldr x0, [sp, #RB_ERR]
    cbz x0, 85f
    bl failbad
85: mov w21, #-1
95: mov x0, x20
    bl pk_free
    b 96f
90: mov w21, #-1
96: add x0, sp, #CG_WB
    bl _nw_free
    mov w0, w21
    LEAVE
.section __DATA,__const
.p2align 3
core_pack: .quad core_1, core_2, core_3
.section __TEXT,__cstring,cstring_literals
core_1: .asciz "minecraft"
core_2: .asciz "core"
core_3: .asciz "26.4.1"
.text
.p2align 2

; ---------------------------------------------------------------- play

; play() -> 1 for a transfer, else -1 with the reason kept. Answers what belongs to the connection and
; hands everything else to the main thread.
play:
    ENTER RB_SIZE
1:  bl read_packet
    cbz x0, 90f
    mov x20, x0
    ldp x1, x2, [x20, #PK_DATA]
    mov x0, sp
    bl _nb_init
    ldr w21, [x20, #PK_ID]
    ldr w22, [x19, #NC_BUNDLE]
    tbnz w22, #31, 2f
    add w22, w22, #1
    str w22, [x19, #NC_BUNDLE]
    cbz w21, 2f
    mov w9, #4096
    cmp w22, w9
    b.hi 83f
2:  mov x0, sp
.macro PKT id, label
    cmp w21, #\id
    b.eq \label
.endm
    PKT 0, 10f                      ; BUNDLE_DELIMITER
    PKT 46, 11f                     ; KEEP_ALIVE
    PKT 63, 12f                     ; PING
    PKT 22, 13f                     ; COOKIE_REQUEST
    PKT 123, 14f                    ; STORE_COOKIE
    PKT 83, 15f                     ; RESOURCE_PACK_PUSH
    PKT 82, 20f                     ; RESOURCE_PACK_POP
    PKT 133, 16f                    ; TRANSFER
    PKT 33, 17f                     ; DISCONNECT
    PKT 121, 18f                    ; START_CONFIGURATION
    PKT 25, 19f                     ; CUSTOM_PAYLOAD
3:  mov x0, x20
    bl push
    b 1b
10: mov w9, #0
    ldr w22, [x19, #NC_BUNDLE]
    cmp w22, #0
    csinv w9, w9, wzr, lt           ; it opens one, or closes the open one
    str w9, [x19, #NC_BUNDLE]
    b 3b
11: mov x1, #8
    mov w2, #28
    bl echo
.ifdef TEST_ENDPOINTS
    ADR x9, _net_test_alive
    mov x10, #1
    ldaddal x10, x10, [x9]
.endif
    b 7f
12: mov x1, #4
    mov w2, #45
    bl echo
    b 7f
13: mov w1, #21
    bl cookie_request
    b 7f
14: bl store_cookie
    cmn w0, #2
    b.eq 85f
    b 7f
15: mov w1, #50
    bl pack_push
    b 7f
20: bl pack_pop
    b 7f
16: bl transfer
    cbnz w0, 80f
    mov x0, x20
    bl pk_free
    mov w0, #1
    b 99f
17: bl failnbt
    b 85f
18: bl _nb_done
    cbnz w0, 80f
    ldr w9, [x19, #NC_BUNDLE]
    tbz w9, #31, 82f
    ; back to configuration: the acknowledgement is the last play packet, and the main thread may not
    ; send until it has read the new configuration
    LOCK
    mov w0, #16
    mov x1, #0
    mov x2, #0
    bl send_raw
    FAR x9, NC_OUT
    mov w10, #1
    str w10, [x9]
    ldr w9, [x19, #NC_EPOCH]
    add w9, w9, #1
    str w9, [x19, #NC_EPOCH]
    UNLOCK
    MOV32 w0, EV_CONFIG
    bl event
    bl push
    mov x0, x20
    bl pk_free
    bl reconfigure
    cbz w0, 1b
    b 99f
19: bl brand
    b 3b
7:  cbnz w0, 80f
8:  mov x0, x20
    bl pk_free
    b 1b
82: CSTR x0, "terminal packet in a bundle"
    bl failbad
    b 85f
83: CSTR x0, "too many packets in a bundle"
    bl failbad
    b 85f
80: ldr x0, [sp, #RB_ERR]
    bl failbad
85: mov x0, x20
    bl pk_free
90: mov w0, #-1
99: LEAVE

; ---------------------------------------------------------------- the main thread's side

; _net_connect(cstr host, w1 port, cstr name) -> 0: starts connecting and returns. Closes an open connection
; first. An online account comes from _net_join_token and _net_join_uuid. Follow it with _net_state and _net_poll.
FN _net_connect
    ENTER 16
    mov x20, x0
    mov w21, w1
    mov x22, x2
    bl _net_close
    mov x0, x20
    mov w1, w21
    mov w2, #0
    bl nc_new
    FAR x0, NC_NAME
    mov x1, x22
    mov x2, #64
    bl _strlcpy
    FAR x0, NC_NAME
    bl _strlen
    sub x0, x0, #1
    cmp x0, #16
    b.lo 1f
    FAILTEXT "A player name has 1 to 16 characters."
1:  add x0, x19, #NC_UUID
    FAR x1, NC_NAME
    bl _nc_offline_uuid
    ADR x9, _net_join_token
    ldr x0, [x9]
    ADR x10, _net_join_uuid
    ldr x20, [x10]
    cbz x20, 4f
    cbz x0, 2f
    bl _strdup
    str x0, [x19, #NC_TOKEN]
2:  ; 32 hex digits, dashes skipped
    FAR x21, NC_JUUID
    mov x9, #0
3:  ldrb w10, [x20], #1
    cbz w10, 35f
    cmp w10, #'-'
    b.eq 3b
    orr w11, w10, #0x20
    sub w12, w10, #'0'
    sub w13, w11, #'a' - 10
    sub w14, w11, #'a'
    cmp w14, #6
    csel w12, w13, w12, lo
    cmp w12, #16
    b.hs 34f
    cmp x9, #32
    b.hs 34f
    strb w11, [x21, x9]
    lsr x15, x9, #1
    add x15, x15, x19
    add x15, x15, #NC_UUID
    ldrb w16, [x15]
    orr w16, w12, w16, lsl #4
    strb w16, [x15]
    add x9, x9, #1
    b 3b
35: cmp x9, #32
    b.eq 4f
34: strb wzr, [x21]
    FAILTEXT "The account's id is not valid."
4:  ADR x9, cur
    str x19, [x9]
    mov w0, #0                      ; the player is asked about this server's resource packs
    FAR x1, NC_NAME
    add x2, x19, #NC_UUID
    bl _srp_connect
    bl nc_start
    mov w0, #0
    LEAVE

; _net_close(): ends the connection at once. Safe without one. Data from _net_poll and the registries goes with it.
FN _net_close
    ENTER
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 9f
    str xzr, [x9]
    bl abandon
    bl _srp_disconnect
9:  LEAVE
; abandon(x19): the main thread lets go of an NC
abandon:
    ENTER
    LOCK
    mov w9, #1
    str w9, [x19, #NC_CANCEL]
    ldr w0, [x19, #NC_FD]
    tbnz w0, #31, 1f
    mov w1, #2
    bl _shutdown
1:  add x0, x19, #NC_CROOM
    bl _pthread_cond_signal
    UNLOCK
    bl nc_drop
    LEAVE

; _net_state() -> w0: 0 none, 1 connecting, 2 login, 3 configuration, 4 play, 5 closed (see _net_error).
; 5 comes only after _net_poll has handed out everything.
FN _net_state
    ENTER
    ADR x9, cur
    ldr x19, [x9]
    mov w0, #S_IDLE
    cbz x19, 9f
    add x9, x19, #NC_STATE
    ldar w20, [x9]
    cmp w20, #S_CLOSED
    b.ne 1f
    LOCK
    ldr x21, [x19, #NC_QHEAD]
    UNLOCK
    cmp x21, #0
    mov w9, #S_PLAY
    csel w20, w20, w9, eq
1:  mov w0, w20
9:  LEAVE

; _net_error() -> cstr: why the connection ended; "" while it has not
FN _net_error
    ENTER
    bl _net_state
    CSTR x20, ""
    cmp w0, #S_CLOSED
    b.ne 9f
    ADR x9, cur
    ldr x9, [x9]
    mov x10, #NC_ERR
    add x20, x9, x10
9:  mov x0, x20
    LEAVE

; _net_poll(u32 *id, const u8 **data, u64 *len) -> 1 with the next play packet or event, 0 when none waits.
; The bytes stay valid until the next call. Never blocks. Events have no data: 0x10000 configuration
; finished (play starts; _net_reg_*, _net_tag_*, _net_feature now read its data), 0x10001 the server went
; back to configuration or sent us to another server: drop the world and wait for 0x10000.
FN _net_poll
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 8f
    bl pack_answers
    ldr x0, [x19, #NC_QCUR]
    str xzr, [x19, #NC_QCUR]
    bl pk_free
    LOCK
    ldr x23, [x19, #NC_QHEAD]
    cbz x23, 1f
    ldr x9, [x23, #PK_NEXT]
    str x9, [x19, #NC_QHEAD]
    ldr x10, [x23, #PK_LEN]
    add x10, x10, #PK_BYTES
    ldr x9, [x19, #NC_QBYTES]
    sub x9, x9, x10
    str x9, [x19, #NC_QBYTES]
    add x0, x19, #NC_CROOM
    bl _pthread_cond_signal
    ldr w9, [x23, #PK_ID]
    MOV32 w10, EV_READY
    cmp w9, w10
    b.ne 1f
    ldr w9, [x23, #PK_EPOCH]
    add w9, w9, #1                  ; 0 = no configuration read yet
    str w9, [x19, #NC_MAINEPOCH]
1:  UNLOCK
    cbz x23, 8f
    str x23, [x19, #NC_QCUR]
    ldr w9, [x23, #PK_ID]
    MOV32 w10, EV_READY
    cmp w9, w10
    b.ne 3f
    mov w24, #0                     ; its data replaces the old
2:  add x25, x19, #NC_MAIN
    add x25, x25, w24, uxtw #3
    ldr x0, [x25]
    add x9, x23, #PK_CFG
    add x9, x9, w24, uxtw #3
    ldr x10, [x9]
    str x10, [x25]
    str xzr, [x9]
    bl pt_release
    add w24, w24, #1
    cmp w24, #3
    b.lo 2b
3:  ldr w9, [x23, #PK_ID]
    str w9, [x20]
    ldp x9, x10, [x23, #PK_DATA]
    str x9, [x21]
    str x10, [x22]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _net_send(w0 id, const u8 *body, len) -> 0 queued, -1 refused: not in play, the last 0x10000 not read yet,
; or too large. Copies the body. Never blocks.
FN _net_send
    ENTER
    mov w20, w0
    mov x21, x1
    mov x22, x2
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 8f
    LOCK
    mov w23, #-1
    ldr w9, [x19, #NC_STATE]
    cmp w9, #S_PLAY
    b.ne 1f
    ldp w9, w10, [x19, #NC_EPOCH]
    add w9, w9, #1
    cmp w9, w10
    b.ne 1f
    mov w0, w20
    mov x1, x21
    mov x2, x22
    bl send_raw
    mov w23, w0
1:  UNLOCK
    mov w0, w23
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _net_uuid(u8 out[16]) -> 1: the id the server gave this player, big-endian; 0 before play
FN _net_uuid
    ADR x9, cur
    ldr x9, [x9]
    cbz x9, 1f
    ldr w10, [x9, #NC_MAINEPOCH]
    cbz w10, 1f
    ldr q0, [x9, #NC_UUID]
    str q0, [x0]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; _net_brand(char *out, x1 cap) -> length: what the server calls itself, "" when it did not say
FN _net_brand
    ENTER
    mov x20, x0
    mov x21, x1
    strb wzr, [x20]
    mov x22, #0
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 9f
    LOCK
    FAR x1, NC_BRAND
    mov x0, x20
    mov x2, x21
    bl _strlcpy
    UNLOCK
    mov x0, x20
    bl _strlen
    mov x22, x0
9:  mov x0, x22
    LEAVE
; _net_conduct() -> cstr or NULL: rules the server wants accepted before play. Valid until _net_conduct_accept
; or _net_close. The connection waits in configuration meanwhile.
FN _net_conduct
    ENTER
    mov x20, #0
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 9f
    LOCK
    ldr x20, [x19, #NC_CONDUCT]
    UNLOCK
9:  mov x0, x20
    LEAVE
; _net_conduct_accept(): the player agreed
FN _net_conduct_accept
    ENTER
    ADR x9, cur
    ldr x19, [x9]
    cbz x19, 9f
    LOCK
    ldr x20, [x19, #NC_CONDUCT]
    cbz x20, 1f
    str xzr, [x19, #NC_CONDUCT]
    ldr w9, [x19, #NC_STATE]
    cmp w9, #S_CONFIG
    b.ne 1f
    mov w0, #9                      ; ACCEPT_CODE_OF_CONDUCT
    mov x1, #0
    mov x2, #0
    bl send_raw
1:  UNLOCK
    mov x0, x20
    bl _free
9:  LEAVE

; mainpart: x0 = the PT of kind w0 the main thread reads, or 0
mainpart:
    ADR x9, cur
    ldr x9, [x9]
    cbz x9, 1f
    add x9, x9, #NC_MAIN
    ldr x9, [x9, w0, uxtw #3]
1:  mov x0, x9
    ret
; Registries of the last 0x10000 event. Names may leave out "minecraft:". Pointers stay valid until the next
; such event is polled or the connection closes. Main thread only.
; _net_reg_at(w0 i) -> RG* or NULL: every registry the server sent, in order
FN _net_reg_at
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    mov w0, #0
    bl mainpart
    ldr w10, [sp, #16]
    ldp x29, x30, [sp], #32
item_at:
    cbz x0, 1f
    ldr w9, [x0, #PT_COUNT]
    cmp w10, w9
    b.hs 1f
    ldr x0, [x0, #PT_ITEMS]
    add x0, x0, x10, lsl #5
    ret
1:  mov x0, #0
    ret
; _net_reg(cstr registry) -> RG* or NULL
FN _net_reg
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    mov w0, #0
    bl mainpart
    ldr x1, [sp, #16]
    bl find_registry
    ldp x29, x30, [sp], #32
    ret
; _net_reg_entry(const RG*, w1 id, NV *out) -> x0 the entry's name, NULL past the end; w1 1 when out holds its
; data, 0 when the server left it to the client's own data pack
FN _net_reg_entry
    cbz x0, 1f
    ldr w9, [x0, #RG_COUNT]
    cmp w1, w9
    b.hs 1f
    ldr x9, [x0, #RG_ENTRIES]
    mov w10, #RE_SIZE
    umaddl x9, w1, w10, x9
    ldr x0, [x9, #RE_ID]
    ldur q0, [x9, #RE_NV]
    ldur q1, [x9, #RE_NV + 16]
    ldur q2, [x9, #RE_NV + 32]
    stp q0, q1, [x2]
    str q2, [x2, #32]
    ldr w1, [x9, #RE_NV + NV_TYPE]
    cmp w1, #0
    cset w1, ne
    ret
1:  mov x0, #0
    mov w1, #0
    ret
; _net_reg_index(const RG*, cstr name) -> w0 the entry's id, or -1
FN _net_reg_index
    ENTER
    mov x20, x0
    mov x21, x1
    mov w22, #0
    cbz x20, 8f
1:  ldr w9, [x20, #RG_COUNT]
    cmp w22, w9
    b.hs 8f
    ldr x9, [x20, #RG_ENTRIES]
    mov w10, #RE_SIZE
    umaddl x9, w22, w10, x9
    ldr x0, [x9, #RE_ID]
    mov x1, x21
    bl sameid
    cbnz w0, 7f
    add w22, w22, #1
    b 1b
7:  mov w0, w22
    b 9f
8:  mov w0, #-1
9:  LEAVE
; _net_tag_at(w0 i) -> TG* or NULL past the end; skip those with TG_NAME 0
FN _net_tag_at
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    mov w0, #1
    bl mainpart
    ldr w10, [sp, #16]
    ldp x29, x30, [sp], #32
    b item_at
; _net_tag(cstr registry, cstr tag, u32 *count) -> u32 ids[count], or NULL and 0 when there is no such tag.
; Searches a list of over a thousand: look tags up once, after 0x10000 and _net_tags_apply.
FN _net_tag
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    str wzr, [x22]
    mov w0, #1
    bl mainpart
    cbz x0, 9f
    mov x23, x0
    ldr w24, [x23, #PT_COUNT]
1:  cbz w24, 8f
    sub w24, w24, #1
    ldr x25, [x23, #PT_ITEMS]
    add x25, x25, x24, lsl #5
    ldp x26, x0, [x25]
    cbz x0, 1b
    mov x1, x21
    bl sameid
    cbz w0, 1b
    mov x0, x26
    mov x1, x20
    bl sameid
    cbz w0, 1b
    ldr w9, [x25, #TG_COUNT]
    str w9, [x22]
    ldr x0, [x25, #TG_IDS]
    b 9f
8:  mov x0, #0
9:  LEAVE
; _net_tags_apply(const u8 *body, len) -> 0 or -1 malformed: the play packet UPDATE_TAGS (same layout)
FN _net_tags_apply
    ENTER
    mov x20, x0
    mov x21, x1
    ADR x9, cur
    ldr x9, [x9]
    cbz x9, 8f
    ldr x0, [x9, #NC_MAIN + 8]
    cbnz x0, 1f
    bl pt_new
    ADR x9, cur
    ldr x9, [x9]
    str x0, [x9, #NC_MAIN + 8]
1:  mov x1, x20
    mov x2, x21
    bl parse_tags
    cbz x0, 9f
8:  mov w0, #-1
9:  LEAVE
; _net_feature(cstr) -> 1 when the server turned that feature flag on
FN _net_feature
    ENTER
    mov x20, x0
    mov w0, #2
    bl mainpart
    cbz x0, 9f
    mov x21, x0
    mov w22, #0
1:  ldr w9, [x21, #PT_COUNT]
    cmp w22, w9
    b.hs 8f
    ldr x9, [x21, #PT_ITEMS]
    add x9, x9, x22, lsl #5
    add w22, w22, #1
    ldr x0, [x9]
    mov x1, x20
    bl sameid
    cbz w0, 1b
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- server list

; _net_status(cstr host, w1 port) -> handle: asks a server for its description, on its own thread. Any number at once.
FN _net_status
    ENTER
    mov w2, #1
    bl nc_new
    mov x20, x19
    bl nc_start
    mov x0, x20
    LEAVE
; _net_status_poll(handle, NSR *out) -> 0 still asking, 1 out is filled in, -1 failed and NSR_ERROR says why.
; Pointers in out live as long as the handle.
FN _net_status_poll
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    add x9, x19, #NC_STATE
    ldar w9, [x9]
    cmp w9, #S_CLOSED
    b.ne 9f
    mov x0, x20
    FAR x1, NC_NSR
    mov x2, #NSR_SIZE
    bl _memcpy
    mov w21, #1
    FAR x9, NC_ERR
    ldrb w10, [x9]
    cbz w10, 9f
    str x9, [x20, #NSR_ERROR]
    mov w21, #-1
9:  mov w0, w21
    LEAVE
; _net_status_free(handle or NULL): at any time
FN _net_status_free
    ENTER
    mov x19, x0
    cbz x19, 9f
    bl abandon
9:  LEAVE

.ifdef TEST_ENDPOINTS
; _net_test_feed(w0 0 login, 1 configuration, 2 play, 3 status; plus 256 * (compression threshold + 1), const
; u8 *stream, len) -> bytes left unread. Runs one state's packet loop over a stream from memory, without a
; socket or a thread, until it ends.
FN _net_test_feed
    ENTER
    mov w20, w0
    mov x21, x1
    mov x22, x2
    CSTR x0, "test"
    mov w1, #1
    mov w2, #0
    bl nc_new
    mov w9, #1
    str w9, [x19]                   ; no thread holds a reference
    FAR x0, NC_NAME
    CSTR x1, "Test"
    bl _strcpy
    lsr w9, w20, #8
    sub w9, w9, #1
    and w20, w20, #0xff
    stp w9, w9, [x19, #NC_ITHR]
    mov w9, #-1
    str w9, [x19, #NC_BUNDLE]
    mov w9, #NO_THRESHOLD
    str w9, [x19, #NC_PENDT]
    add x0, x22, #32768
    str x0, [x19, #NC_ICAP]
    bl _rt_alloc
    str x0, [x19, #NC_IBUF]
    str x22, [x19, #NC_ILEN]
    mov x1, x21
    mov x2, x22
    bl _memcpy
    cmp w20, #1
    b.lo 1f
    b.eq 2f
    cmp w20, #3
    b.eq 4f
    bl play
    b 3f
4:  bl status
    b 3f
1:  bl login
    b 3f
2:  bl configure
3:  ldp x9, x10, [x19, #NC_IPOS]
    sub x20, x10, x9
    bl nc_drop
    mov x0, x20
    LEAVE
.endif
