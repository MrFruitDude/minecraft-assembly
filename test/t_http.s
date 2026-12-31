; Tests src/http.s and the owner path of tools/mock_auth.py. Run both builds with
;   tools/t.sh http && ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh http
; The first is the normal build, where plain http must be refused. The test starts the mock itself and
; stops it at the end. The mock also stops by itself when the test dies. Needs python3 and curl, and
; no request leaves this Mac: every URL below names this machine.
.include "test.inc"

.set HR_STATUS, 0
.set HR_BODY, 8
.set HR_LEN, 16

; RQ: one request and what must come of it
.set RQ_NAME, 0
.set RQ_METHOD, 8
.set RQ_URL, 16                         ; printf format: %1$d is the http port, %2$d the https port
.set RQ_TYPE, 24
.set RQ_BEARER, 32
.set RQ_BODY, 40                        ; cstr or 0
.set RQ_RC, 48
.set RQ_STATUS, 56
.set RQ_WANT, 64                        ; text the answer must contain, or 0
.set RQ_FORBID, 72                      ; text it must not contain, or 0
.set RQ_LEN, 80                         ; body length, or -1 for any
.set RQ_SIZE, 88

.macro STR text
.ifeqs "\text", ""
    .quad 0
.else
    .section __TEXT,__cstring,cstring_literals
Lstr\@: .asciz "\text"
    .section __DATA,__const
    .quad Lstr\@
.endif
.endm
.macro REQ name, method, url, type="", bearer="", body=0, rc=0, status=200, want="", forbid="", len=-1
    STR "\name"
    STR "\method"
    STR "\url"
    STR "\type"
    STR "\bearer"
    .quad \body, \rc, \status
    STR "\want"
    STR "\forbid"
    .quad \len
.endm
.macro REFUSE name, url, method="GET", type="", bearer=""
    REQ "\name", "\method", "\url", "\type", "\bearer", 0, -1, 0
.endm
.macro FORM name, url, body, want, status=200
    REQ "\name", "POST", "http://127.0.0.1:%1$d\url", "application/x-www-form-urlencoded", "", \body, 0, \status, "\want"
.endm
.macro JSON name, url, body, want, status=200
    REQ "\name", "POST", "http://127.0.0.1:%1$d\url", "application/json", "", \body, 0, \status, "\want"
.endm

.section __DATA,__const
.p2align 3
; Must fail before anything is sent, in every build
refused:
    REFUSE "http to a name", "http://localhost:%1$d/test/echo"
    REFUSE "http to another loopback address", "http://127.0.0.2:%1$d/test/echo"
    REFUSE "http with a longer host", "http://127.0.0.1.localhost:%1$d/test/echo"
    REFUSE "http with a user name", "http://a@127.0.0.1:%1$d/test/echo"
    REFUSE "https with a user name", "https://a@127.0.0.1:%2$d/test/echo"
    REFUSE "https without a host", "https:///test/echo"
    REFUSE "no scheme", "127.0.0.1:%1$d/test/echo"
    REFUSE "file", "file:///etc/hosts"
    REFUSE "data", "data:text/plain,hello"
    REFUSE "ftp", "ftp://127.0.0.1:%1$d/"
    REFUSE "space in the URL", "https://127.0.0.1:%2$d/test/echo a"
    REFUSE "line break in the URL", "https://127.0.0.1:%2$d/\r\nX: y"
    REFUSE "line break in the method", "https://127.0.0.1:%2$d/", "GET / HTTP/1.1\r\nX:"
    REFUSE "line break in the type", "https://127.0.0.1:%2$d/", "POST", "text/plain\r\nX: y"
    REFUSE "line break in the token", "https://127.0.0.1:%2$d/", "GET", "", "a\r\nX: y"
    REFUSE "non-ASCII token", "https://127.0.0.1:%2$d/", "GET", "", "\303\251"
.ifndef TEST_ENDPOINTS
    REFUSE "http to the mock in a normal build", "http://127.0.0.1:%1$d/test/echo"
    REFUSE "http in capitals", "HTTP://127.0.0.1:%1$d/test/echo"
.endif
    .quad 0
distrusted:
    REFUSE "self-signed certificate", "https://127.0.0.1:%2$d/test/echo"
    REFUSE "self-signed certificate, with a token", "https://127.0.0.1:%2$d/minecraft/profile", "GET", "", "SECRET-TOKEN"
    .quad 0

.ifdef TEST_ENDPOINTS
; The whole sign-in of an owner. The mock numbers its tokens from 1, so this must run first.
chain:
    FORM "devicecode", "/consumers/oauth2/v2.0/devicecode", b_device, "mock-device-1"
    REQ "wait for the poll interval", "GET", "http://127.0.0.1:%1$d/test/status/200"
    FORM "token", "/consumers/oauth2/v2.0/token", b_token, "mock-ms-2"
    JSON "user/authenticate", "/user/authenticate", b_user, "mock-xbl-4"
    JSON "xsts/authorize", "/xsts/authorize", b_xsts, "mock-xsts-5"
    JSON "launcher/login", "/launcher/login", b_launcher, "mock-minecraft-6"
    JSON "login_with_xbox", "/authentication/login_with_xbox", b_xlogin, "mock-minecraft-7"
    REQ "entitlements", "GET", "http://127.0.0.1:%1$d/entitlements/mcstore", "", "mock-minecraft-6", 0, 0, 200, "game_minecraft"
    REQ "profile", "GET", "http://127.0.0.1:%1$d/minecraft/profile", "", "mock-minecraft-6", 0, 0, 200, "MockPlayer"
    FORM "refresh", "/consumers/oauth2/v2.0/token", b_refresh, "mock-refresh-9"
    REQ "wrong bearer", "GET", "http://127.0.0.1:%1$d/minecraft/profile", "", "nope", 0, 0, 400, "mock_rejected"
    REQ "no bearer", "GET", "http://127.0.0.1:%1$d/minecraft/profile", "", "", 0, 0, 400, "Authorization must be"
    REQ "all of them logged", "GET", "http://127.0.0.1:%1$d/mock/log", "", "", 0, 0, 200, "not a Minecraft token"
    .quad 0

pages:
    REQ "request line", "GET", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "GET /test/echo\n", "Authorization"
    REQ "user agent", "GET", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "User-Agent: minecraft-asm/0.1\n", "Cookie"
    REQ "accept", "GET", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "Accept: application/json\n", "Content-Type"
    REQ "no language list", "GET", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "Accept-Language: en\n"
    REQ "bearer", "GET", "http://127.0.0.1:%1$d/test/echo", "", "SECRET-TOKEN", 0, 0, 200, "Authorization: Bearer SECRET-TOKEN\n"
    REQ "body", "POST", "http://127.0.0.1:%1$d/test/echo", "text/x-mock; a=b", "", b_text, 0, 200, "\n\nhello body"
    REQ "content type", "POST", "http://127.0.0.1:%1$d/test/echo", "text/x-mock; a=b", "", b_text, 0, 200, "Content-Type: text/x-mock; a=b\n"
    REQ "empty POST", "POST", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "Content-Length: 0\n"
    REQ "404", "GET", "http://127.0.0.1:%1$d/test/status/404", "", "", 0, 0, 404, "status page"
    REQ "503", "GET", "http://127.0.0.1:%1$d/test/status/503", "", "", 0, 0, 503, "status page"
    REQ "204", "GET", "http://127.0.0.1:%1$d/test/status/204", "", "", 0, 0, 204, "", "", 0
    REQ "401 with a password prompt", "GET", "http://127.0.0.1:%1$d/test/login", "", "", 0, 0, 401, "who are you"
    REQ "sets a cookie", "GET", "http://127.0.0.1:%1$d/test/cookie", "", "", 0, 0, 200, "cookie set"
    REQ "cookie not sent back", "GET", "http://127.0.0.1:%1$d/test/echo", "", "", 0, 0, 200, "GET /test/echo\n", "Cookie"
    REQ "cacheable", "GET", "http://127.0.0.1:%1$d/test/cached", "", "", 0, 0, 200, "copy 1"
    REQ "not cached", "GET", "http://127.0.0.1:%1$d/test/cached", "", "", 0, 0, 200, "copy 2"
    REQ "redirect on the same host", "GET", "http://127.0.0.1:%1$d/test/redirect/302/same", "", "", 0, 0, 200, "GET /test/echo\n"
    REQ "307 on the same host", "POST", "http://127.0.0.1:%1$d/test/redirect/307/same", "text/plain", "", b_text, 0, 200, "\n\nhello body"
    REQ "redirect to another host", "GET", "http://127.0.0.1:%1$d/test/redirect/302/host", "", "SECRET-TOKEN", 0, 0, 302, "redirect page", "GET /test/echo"
    REQ "307 to another host", "POST", "http://127.0.0.1:%1$d/test/redirect/307/host", "text/plain", "SECRET-TOKEN", b_text, 0, 307, "redirect page", "hello body"
    REQ "redirect to another port", "GET", "http://127.0.0.1:%1$d/test/redirect/301/port", "", "", 0, 0, 301, "redirect page"
    REQ "redirect to another scheme", "GET", "http://127.0.0.1:%1$d/test/redirect/308/scheme", "", "", 0, 0, 308, "redirect page"
    REQ "redirect in circles", "GET", "http://127.0.0.1:%1$d/test/redirect/302/loop", "", "", 0, -1, 0
    REQ "4 MB", "GET", "http://127.0.0.1:%1$d/test/size/4194304", "", "", 0, 0, 200, "xxx", "", 4194304
    REQ "4 MB and a byte", "GET", "http://127.0.0.1:%1$d/test/size/4194305", "", "", 0, -1, 0
    REQ "endless body", "GET", "http://127.0.0.1:%1$d/test/endless", "", "", 0, -1, 0
    REQ "compressed 64 MB", "GET", "http://127.0.0.1:%1$d/test/bomb", "", "", 0, -1, 0
    REQ "connection reset", "GET", "http://127.0.0.1:%1$d/test/reset", "", "", 0, -1, 0
    REQ "connection reset on POST", "POST", "http://127.0.0.1:%1$d/test/reset", "text/plain", "", b_text, -1, 0
    REQ "body cut off", "GET", "http://127.0.0.1:%1$d/test/truncated", "", "", 0, -1, 0
    REQ "port without a server", "GET", "http://127.0.0.1:1/", "", "", 0, -1, 0
    REQ "mock goes offline", "POST", "http://127.0.0.1:%1$d/mock/scenario", "text/plain", "", b_offline, 0, 200, "offline"
    REQ "offline", "GET", "http://127.0.0.1:%1$d/minecraft/profile", "", "mock-minecraft-6", 0, -1, 0
    .quad 0

; Run with a timeout of 1 s
slow:
    REQ "server never answers", "GET", "http://127.0.0.1:%1$d/test/hang", "", "", 0, -1, 0
    REQ "server never ends", "GET", "http://127.0.0.1:%1$d/test/drip", "", "", 0, -1, 0
    .quad 0

.section __TEXT,__cstring,cstring_literals
b_device:   .asciz "client_id=mock-client&scope=XboxLive.signin%20offline_access"
b_token:    .asciz "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code&client_id=mock-client&device_code=mock-device-1"
b_refresh:  .asciz "grant_type=refresh_token&client_id=mock-client&refresh_token=mock-refresh-3&scope=XboxLive.signin%20offline_access"
b_user:     .asciz "{\"Properties\":{\"AuthMethod\":\"RPS\",\"SiteName\":\"user.auth.xboxlive.com\",\"RpsTicket\":\"d=mock-ms-2\"},\"RelyingParty\":\"http://auth.xboxlive.com\",\"TokenType\":\"JWT\"}"
b_xsts:     .asciz "{\"Properties\":{\"SandboxId\":\"RETAIL\",\"UserTokens\":[\"mock-xbl-4\"]},\"RelyingParty\":\"rp://api.minecraftservices.com/\",\"TokenType\":\"JWT\"}"
b_launcher: .asciz "{\"xtoken\":\"XBL3.0 x=1234567890123456789;mock-xsts-5\",\"platform\":\"PC_LAUNCHER\"}"
b_xlogin:   .asciz "{\"identityToken\":\"XBL3.0 x=1234567890123456789;mock-xsts-5\"}"
b_text:     .asciz "hello body"
b_offline:  .asciz "offline"
.endif

.zerofill __DATA,__bss,port,8,3         ; u32 http port, u32 https port
.zerofill __DATA,__bss,stats,16,3       ; u32 connections, requests, and the same two for https
.zerofill __DATA,__bss,threads,8 * 64,4 ; per thread: HR, i64 result, i64 ns, i64 index, pthread_t
.set TH_RC, 24
.set TH_NS, 32
.set TH_INDEX, 40
.set TH_ID, 48
.set TH_SIZE, 64
.text

; read_ports(FILE*): reads the mock's start lines up to "ready". Stops the test if it never comes.
.p2align 2
read_ports:
    ENTER 272
    mov x19, x0
1:  add x0, sp, #16
    mov w1, #256
    mov x2, x19
    bl _fgets
    cbnz x0, 2f
    CSTR x0, "the mock did not start"
    bl _rt_panic
2:  ADR x9, port
    str x9, [sp]
    add x0, sp, #16
    CSTR x1, "port %d"
    bl _sscanf
    ADR x9, port + 4
    str x9, [sp]
    add x0, sp, #16
    CSTR x1, "tls-port %d"
    bl _sscanf
    add x0, sp, #16
    CSTR x1, "ready\n"
    bl _strcmp
    cbnz w0, 1b
    LEAVE

; read_stats(): asks the mock with curl what it has seen, into `stats`. curl itself adds one
; connection and one request.
.p2align 2
read_stats:
    ENTER 288
    adrp x9, port@PAGE
    ldr w9, [x9, port@PAGEOFF]
    str x9, [sp]
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "curl -s --noproxy '*' http://127.0.0.1:%d/mock/stats"
    bl _snprintf
    add x0, sp, #32
    CSTR x1, "r"
    bl _popen
    mov x19, x0
    ADR x9, stats
    add x10, x9, #4
    stp x9, x10, [sp]
    add x9, x9, #8
    add x10, x10, #8
    stp x9, x10, [sp, #16]
    CSTR x1, "{\"connections\": %d, \"requests\": %d, \"tls_connections\": %d, \"tls_requests\": %d"
    bl _fscanf
    cmp w0, #4
    cset x20, eq
    mov x0, x19
    bl _pclose
    mov x0, x20
    CHECK "mock statistics", #0
    LEAVE

; run_table(RQ*, x1 milliseconds each request may take): sends every request and checks the results
.p2align 2
run_table:
    ENTER 560
    mov x19, x0
    MOV32 x9, 1000000
    mul x20, x1, x9
    add x21, sp, #16                    ; HR
    mov x22, #0
1:  ldr x9, [x19, #RQ_NAME]
    cbz x9, 9f
    ADR x9, port
    ldp w10, w11, [x9]
    stp x10, x11, [sp]
    add x0, sp, #48
    mov x1, #512
    ldr x2, [x19, #RQ_URL]
    bl _snprintf
    mov x9, #-1                         ; HR must be written even on failure
    stp x9, x9, [x21]
    str x9, [x21, #HR_LEN]
    ldr x0, [x19, #RQ_BODY]
    cbz x0, 2f
    bl _strlen
2:  mov x23, x0
    bl _rt_time_ns
    mov x24, x0
    ldr x0, [x19, #RQ_METHOD]
    add x1, sp, #48
    ldp x2, x3, [x19, #RQ_TYPE]
    ldr x4, [x19, #RQ_BODY]
    mov x5, x23
    mov x6, x21
    CKCALL _http_send
    sxtw x25, w0
    bl _rt_time_ns
    sub x24, x0, x24

    mov x26, #1                         ; all fine so far
    ldp x9, x10, [x19, #RQ_RC]
    cmp x25, x9
    csel x26, xzr, x26, ne
    ldr w11, [x21, #HR_STATUS]
    cmp x11, x10
    csel x26, xzr, x26, ne
    cmp x24, x20
    csel x26, xzr, x26, hi
    ldp x27, x28, [x21, #HR_BODY]
    cbz x25, 3f
    orr x9, x27, x28                    ; no answer: no body either
    cmp x9, #0
    csel x26, xzr, x26, ne
    b 7f
3:  cbz x27, 6f
    ldrb w9, [x27, x28]                 ; NUL-terminated
    cbnz w9, 6f
    ldr x9, [x19, #RQ_LEN]
    cmn x9, #1
    ccmp x9, x28, #4, ne
    b.ne 6f
    ldr x1, [x19, #RQ_WANT]
    cbz x1, 4f
    mov x0, x27
    bl _strstr
    cbz x0, 6f
4:  ldr x1, [x19, #RQ_FORBID]
    cbz x1, 5f
    mov x0, x27
    bl _strstr
    cbnz x0, 6f
5:  b 7f
6:  mov x26, #0
7:  mov x0, x26
    ldr x1, [x19, #RQ_NAME]
    mov x2, x22
    bl _t_check
    mov x0, x27
    bl _free
    ; The device code may be polled after a second: wait where the table says so
    ldr x0, [x19, #RQ_NAME]
    CSTR x1, "wait for the poll interval"
    bl _strcmp
    cbnz w0, 8f
    MOV32 w0, 1000000
    bl _usleep
8:  add x19, x19, #RQ_SIZE
    add x22, x22, #1
    b 1b
9:  LEAVE

.ifdef TEST_ENDPOINTS
; thread_get(TH*, cstr path format taking the number in x2): one GET on a thread
.p2align 2
thread_get:
    ENTER 288
    mov x19, x0
    mov x3, x1
    stp xzr, x2, [sp]
    adrp x9, port@PAGE
    ldr w9, [x9, port@PAGEOFF]
    str x9, [sp]
    mov x2, x3
    add x0, sp, #32
    mov x1, #256
    bl _snprintf
    bl _rt_time_ns
    mov x20, x0
    CSTR x0, "GET"
    add x1, sp, #32
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    mov x6, x19
    bl _http_send
    sxtw x9, w0
    str x9, [x19, #TH_RC]
    bl _rt_time_ns
    sub x0, x0, x20
    str x0, [x19, #TH_NS]
    LEAVE

; Thread: a request that never gets an answer
.p2align 2
hang_thread:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "http://127.0.0.1:%d/test/hang"
    bl thread_get
    mov x0, #0
    ldp x29, x30, [sp], #16
    ret

; Thread: 10 bodies whose length depends on the thread and the round. Leaves the number of right ones
; in TH_RC.
.p2align 2
size_thread:
    ENTER
    mov x19, x0
    mov x20, #0
    mov x21, #0
1:  ldr x9, [x19, #TH_INDEX]
    mov x10, #1000
    madd x22, x9, x10, x20
    mov x10, #37
    mul x22, x22, x10
    mov x0, x19
    CSTR x1, "http://127.0.0.1:%d/test/size/%ld"
    mov x2, x22
    bl thread_get
    ldr x9, [x19, #TH_RC]
    cbnz x9, 2f
    ldr x9, [x19, #HR_LEN]
    cmp x9, x22
    cinc x21, x21, eq
    ldr x0, [x19, #HR_BODY]
    bl _free
2:  add x20, x20, #1
    cmp x20, #10
    b.lo 1b
    str x21, [x19, #TH_RC]
    mov x0, #0
    LEAVE

; start_threads(x0 function), join_threads(): all 8
.p2align 2
start_threads:
    ENTER
    mov x21, x0
    ADR x19, threads
    mov x20, #0
1:  mov x9, #77
    str x9, [x19, #TH_RC]
    str x20, [x19, #TH_INDEX]
    add x0, x19, #TH_ID
    mov x1, #0
    mov x2, x21
    mov x3, x19
    bl _pthread_create
    add x19, x19, #TH_SIZE
    add x20, x20, #1
    cmp x20, #8
    b.lo 1b
    LEAVE
.p2align 2
join_threads:
    ENTER
    ADR x19, threads
    mov x20, #8
1:  ldr x0, [x19, #TH_ID]
    mov x1, #0
    bl _pthread_join
    add x19, x19, #TH_SIZE
    subs x20, x20, #1
    b.ne 1b
    LEAVE
.endif

FN _main
    ENTER 64
    ; What the code or the system writes to stderr goes to a file, which must stay empty
    CSTR x0, "build/t_http"
    bl _rt_mkdirs
    mov w0, #2
    bl _dup
    mov w27, w0
    mov x9, #0644
    str x9, [sp]
    CSTR x0, "build/t_http/stderr.txt"
    mov w1, #0x602                      ; O_RDWR|O_CREAT|O_TRUNC
    bl _open
    mov w28, w0
    CSTR x0, "exec python3 tools/mock_auth.py --tls --exit-with-parent"
    CSTR x1, "r"
    bl _popen
    mov x19, x0
    bl read_ports
    mov w0, w28
    mov w1, #2
    bl _dup2

    ; NULL arguments
    CSTR x1, "https://127.0.0.1/"
    mov x0, #0
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    add x6, sp, #16
    CKCALL _http_send
    cmn w0, #1
    cset x0, eq
    CHECK "no method", #0
    CSTR x0, "GET"
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    add x6, sp, #16
    CKCALL _http_send
    cmn w0, #1
    cset x0, eq
    CHECK "no URL", #0

    ; Refusals happen before any connection
    bl read_stats
    ADR x9, stats
    ldp w20, w21, [x9]
    ldp w22, w23, [x9, #8]
    ADR x0, refused
    mov x1, #500
    bl run_table
    bl read_stats
    ADR x9, stats
    ldp w10, w11, [x9]
    sub w10, w10, w20
    cmp w10, #1                         ; only curl
    cset x0, eq
    CHECK "refused without a connection", #0
    ADR x9, stats
    ldr w10, [x9, #8]
    cmp w10, w22
    cset x0, eq
    CHECK "refused without an https connection", #0

    ; The certificate stops the request after the connection and before anything is sent
    ADR x0, distrusted
    mov x1, #5000
    bl run_table
    bl read_stats
    ADR x9, stats
    ldp w10, w11, [x9, #8]
    cmp w10, w22
    cset x0, hi
    CHECK "https reached the server", #0
    cmp w11, w23
    cset x0, eq
    CHECK "nothing sent to a distrusted server", #0

    ; Cancelling with nothing running is harmless
    CKCALL _http_cancel_all

.ifdef TEST_ENDPOINTS
    ADR x0, chain
    mov x1, #3000
    bl run_table
    ADR x0, pages
    mov x1, #5000
    bl run_table

    ; Timeouts, both for silence and for a trickle
    ADR x9, _http_test_timeout
    fmov d0, #1.0
    str d0, [x9]
    bl _rt_time_ns
    mov x20, x0
    ADR x0, slow
    mov x1, #1800
    bl run_table
    bl _rt_time_ns
    sub x20, x0, x20
    MOV32 x9, 1800000000                ; two of them, so close to 2 s
    cmp x20, x9
    cset x0, hi
    CHECK "timeout not too early", x20
    ADR x9, _http_test_timeout
    fmov d0, #20.0
    str d0, [x9]

    ; 8 requests hang, then all are cancelled
    ADR x0, hang_thread
    bl start_threads
    MOV32 w0, 700000
    bl _usleep
    ADR x20, threads
    mov x21, #0
1:  ldr x9, [x20, #TH_RC]
    cmp x9, #77
    cset x0, eq
    CHECK "still running", x21
    add x20, x20, #TH_SIZE
    add x21, x21, #1
    cmp x21, #8
    b.lo 1b
    CKCALL _http_cancel_all
    bl join_threads
    ADR x20, threads
    mov x21, #0
2:  ldp x9, x10, [x20, #TH_RC]
    MOV32 x11, 1500000000
    cmn x9, #1
    ccmp x10, x11, #2, eq
    cset x0, lo
    CHECK "cancelled soon", x21
    ldr x9, [x20, #HR_BODY]
    cmp x9, #0
    cset x0, eq
    CHECK "nothing returned", x21
    add x20, x20, #TH_SIZE
    add x21, x21, #1
    cmp x21, #8
    b.lo 2b

    ; Requests after that work, also 8 at once
    ADR x0, size_thread
    bl start_threads
    bl join_threads
    ADR x20, threads
    mov x21, #0
3:  ldr x9, [x20, #TH_RC]
    cmp x9, #10
    cset x0, eq
    CHECK "parallel requests", x21
    add x20, x20, #TH_SIZE
    add x21, x21, #1
    cmp x21, #8
    b.lo 3b
.endif

    ; Nothing may have reached stderr
    mov w0, w28
    mov x1, #0
    mov w2, #2                          ; SEEK_END
    bl _lseek
    cmp x0, #0
    cset x20, eq
    mov w0, w27
    mov w1, #2
    bl _dup2
    mov x0, x20
    CHECK "silent on stderr (build/t_http/stderr.txt)", #0

    ; Stop the mock
    adrp x9, port@PAGE
    ldr w9, [x9, port@PAGEOFF]
    str x9, [sp]
    ADR x0, threads
    mov x1, #256
    CSTR x2, "curl -s --noproxy '*' -o /dev/null -X POST http://127.0.0.1:%d/mock/stop"
    bl _snprintf
    ADR x0, threads
    bl _system
    mov x0, x19
    bl _pclose
    cmp w0, #0
    cset x0, eq
    CHECK "mock stopped", #0
.ifdef TEST_ENDPOINTS
    CSTR x0, "http with TEST_ENDPOINTS"
.else
    CSTR x0, "http"
.endif
    bl _t_done
    LEAVE
