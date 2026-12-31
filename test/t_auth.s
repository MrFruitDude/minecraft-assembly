; auth.s, in two builds. Nothing here leaves this Mac.
;
; Scripted: every request is checked against a list and answered from it, time is a variable.
;   ASFLAGS="-Wa,-defsym,NO_CLIENT_ID=1" tools/t.sh auth json aead
; The same with a built-in client ID instead of none:
;   mkdir -p build/t_auth/inc
;   echo '.asciz "0123abcd-0000-4000-8000-0000000000AA"' > build/t_auth/inc/client_id.inc
;   ASFLAGS="-I build/t_auth/inc" tools/t.sh auth json aead
; Whole chain with the real http.s against tools/mock_auth.py on 127.0.0.1 (about a minute):
;   ASFLAGS="-Wa,-defsym,NO_CLIENT_ID=1 -Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh auth json aead http
;
; The scripted build tests auth.s as it ships: this file defines time, usleep, fsync and free itself, and
; the linker prefers those over the system's (pthread_cond_wait too, to see when the thread is idle). Every run is a process of its own, so a second run on the
; same folder is a restart of the game. All tokens contain SECRET, and characters that need escaping.
.include "test.inc"

.zerofill __DATA,__bss,seen,AS_SIZE,3
.zerofill __DATA,__bss,juuid,40,3
.zerofill __DATA,__bss,jbytes,16,3
.zerofill __DATA,__bss,jhex,8,3
.zerofill __DATA,__bss,idle,8,3     ; the sign-in thread waits for the next command
.data
.p2align 3
dirname: .asciz "build/t_auth/home/data"
    .space 8
.p2align 3
dirmode: .quad 0700                 ; what the folder must have
.text

; nap(x0 nanoseconds): real time
nap:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp xzr, x0, [sp, #16]
    add x0, sp, #16
    mov x1, #0
    bl _nanosleep
    ldp x29, x30, [sp], #32
    ret

; Says when the sign-in thread is idle, then does what the system's does
FN _pthread_cond_wait
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, #-1                     ; RTLD_NEXT
    CSTR x1, "pthread_cond_wait"
    bl _dlsym
    mov x9, x0
    ldp x0, x1, [sp, #16]
    mov w10, #1
    ADR x11, idle
    stlr w10, [x11]
    blr x9
    ADR x11, idle
    stlr wzr, [x11]
    ldp x29, x30, [sp], #32
    ret

; finish(): waits until the sign-in thread has nothing left to do, in the background neither
finish:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    MOV32 w19, 200000
1:  ADR x9, idle
    ldar w9, [x9]
    cbnz w9, 2f
    MOV32 x0, 200000
    bl nap
    subs w19, w19, #1
    b.ne 1b
    mov x0, #0
    CHECK "the sign-in thread does not finish", #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; settle(w0 seconds): waits until the sign-in thread is neither working nor showing a code
settle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w9, #5000
    mul w19, w0, w9
1:  ADR x0, seen
    bl _auth_state
    ADR x9, seen
    ldr w9, [x9, #AS_STATE]
    cmp w9, #AST_WORKING
    b.eq 2f
    cmp w9, #AST_CODE
    b.ne 3f
2:  MOV32 x0, 200000
    bl nap
    subs w19, w19, #1
    b.ne 1b
    mov x0, #0
    CHECK "the sign-in thread hangs", #0
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

s_start:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, dirname
    CKCALL _auth_start
    mov w0, #40
    bl settle
    ldp x29, x30, [sp], #16
    ret
s_signin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl s_start
    CKCALL _auth_sign_in
    mov w0, #40
    bl settle
    ldp x29, x30, [sp], #16
    ret

; judge(w0 state, x1 message, x2 player name): what every finished run must look like
judge:
    ENTER
    mov w20, w0
    mov x21, x1
    mov x22, x2
    ADR x19, seen
    mov x0, x19
    CKCALL _auth_state
    ldr w9, [x19, #AS_STATE]
    cmp w9, w20
    cset x0, eq
    CHECK "final state", x9
    add x0, x19, #AS_MESSAGE
    mov x1, x21
    bl _strcmp
    cbz w0, 1f
    add x0, x19, #AS_MESSAGE
    bl _puts
    mov x0, #0
    CHECK "message", x20
1:  add x0, x19, #AS_NAME
    mov x1, x22
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "player name", x20
    CKCALL _auth_is_owner
    cmp w20, #AST_OWNER
    cset w9, eq
    cmp w0, w9
    cset x0, eq
    CHECK "is_owner", x20
    ; An owner has a token for servers and a UUID, nobody else has
    ADR x0, juuid
    CKCALL _auth_join
    mov x23, x0
    cmp x0, #0
    cset w9, ne
    cmp w20, #AST_OWNER
    cset w10, eq
    cmp w9, w10
    cset x0, eq
    CHECK "a token for servers only for an owner", x20
    ADR x0, juuid
    bl _strlen
    cmp w20, #AST_OWNER
    mov x10, #32
    csel x10, x10, xzr, eq
    cmp x0, x10
    cset x0, eq
    CHECK "the account's UUID as text", x20
    cbz x23, 11f
    mov x0, x23
.ifdef TEST_ENDPOINTS
    CSTR x1, "mock-minecraft-"              ; tools/mock_auth.py names its tokens by kind
.else
    CSTR x1, "SECRET"
.endif
    bl _strstr
    cmp x0, #0
    cset x0, ne
    CHECK "it is the Minecraft token", x20
    mov x0, x23
    CKCALL _auth_join_done
11: ADR x24, jbytes
    stp xzr, xzr, [x24]
    mov x0, x24
    CKCALL _auth_uuid
    cmp w20, #AST_OWNER
    cset w9, eq
    cmp w0, w9
    cset x0, eq
    CHECK "UUID in bytes only for an owner", x20
    cmp w20, #AST_OWNER
    b.ne 13f
    mov x25, #0                     ; the bytes are the digits
12: ldrb w3, [x24, x25]
    ADR x0, jhex
    str x3, [sp, #-16]!
    mov x1, #8
    CSTR x2, "%02x"
    bl _snprintf
    add sp, sp, #16
    ADR x0, jhex
    ADR x1, juuid
    add x1, x1, x25, lsl #1
    mov x2, #2
    bl _strncasecmp
    cmp w0, #0
    cset x0, eq
    CHECK "UUID byte", x25
    add x25, x25, #1
    cmp x25, #16
    b.lo 12b
13:
    ldr w9, [x19, #AS_PHASE]
    ldr x10, [x19, #AS_EXPIRES]
    ldrb w11, [x19, #AS_CODE]
    ldrb w12, [x19, #AS_URI]
    orr w9, w9, w11
    orr w9, w9, w12
    orr x9, x9, x10
    cmp x9, #0
    cset x0, eq
    CHECK "phase and code cleared at the end", x20
    mov x0, x19
    mov x1, #AS_SIZE
    bl no_secret
    CHECK "no token in AS", x20
    cmp w20, #AST_SIGNED_OUT        ; the test may have damaged the files
    b.eq 2f
    bl check_files
2:
    LEAVE

; no_secret(x0 p, x1 len) -> x0 = 1 when SECRET is not in there
no_secret:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x2, "SECRET"
    mov x3, #6
    bl _memmem
    cmp x0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret

; mode(x0 path) -> w0 st_mode without the type, or -1
mode:
    stp x29, x30, [sp, #-160]!
    mov x29, sp
    add x1, sp, #16
    bl _lstat
    cbnz w0, 1f
    ldrh w0, [sp, #20]
    and w0, w0, #07777
    b 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #160
    ret

.macro FILE r, name
    CSTR \r, "build/t_auth/home/data/\name"
.endm

; check_files(): private modes, no plain token or name, no temporary left over
check_files:
    ENTER 16
    FILE x0, "account-secrets.json"
    bl mode
    tbnz w0, #31, 9f
    cmp w0, #0600
    cset x0, eq
    CHECK "mode of the secrets", #0
    FILE x0, "account-secrets.key"
    bl mode
    cmp w0, #0600
    cset x0, eq
    CHECK "mode of the key", #0
    FILE x0, ""
    bl mode
    ADR x9, dirmode
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "mode of the folder", #0
    FILE x0, "account-secrets.json"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    cbz x0, 9f
    ldr x1, [sp]
    bl no_secret
    CHECK "no plain token on disk", #0
    mov x0, x19
    ldr x1, [sp]
    CSTR x2, "Steve"
    mov x3, #5
    bl _memmem
    cmp x0, #0
    cset x0, eq
    CHECK "no plain name on disk", #0
9:  FILE x0, "account-secrets.json.tmp"
    bl mode
    lsr w0, w0, #31
    CHECK "no temporary left", #0
    LEAVE

; exists(x0 path) -> x0
exists:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl mode
    lsr w0, w0, #31
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret

; fresh(): no saved account
fresh:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "chmod -R u+rwx build/t_auth/home 2>/dev/null; rm -rf build/t_auth/home"
    bl _system
    ldp x29, x30, [sp], #16
    ret

.ifndef TEST_ENDPOINTS
; =================================== Scripted ======================================================

.set T0, 1800000000
.set SP_METHOD, 0
.set SP_URL, 8
.set SP_TYPE, 16
.set SP_BEARER, 24
.set SP_BODY, 32                    ; 0: not checked
.set SP_STATUS, 40                  ; -1: no answer
.set SP_REPLY, 48
.set SP_GAP, 56                     ; seconds since the last request, -1: not checked
.set SP_HOOK, 64                    ; called before the answer
.set SP_PHASE, 72                   ; AS_PHASE while it runs

.zerofill __DATA,__bss,script,8,3   ; next entry of the list of steps
.zerofill __DATA,__bss,clock,8,3
.zerofill __DATA,__bss,micros,8,3
.zerofill __DATA,__bss,lastreq,8,3
.zerofill __DATA,__bss,leaks,8,3
.zerofill __DATA,__bss,naps,8,3     ; naphook runs when this many usleeps are over
.zerofill __DATA,__bss,naphook,8,3
.zerofill __DATA,__bss,synchook,8,3
.zerofill __DATA,__bss,syncfail,8,3
.zerofill __DATA,__bss,cancels,8,3
.zerofill __DATA,__bss,behind,8,3   ; this run asks after the start, behind the player's back
.zerofill __DATA,__bss,flying,8,3   ; a request that gets no answer yet is under way
.zerofill __DATA,__bss,bigreply,160000,3
.zerofill __DATA,__bss,hugereply,160000,3
.zerofill __DATA,__bss,bigbody,16000,3

.macro LOAD r, var
    adrp \r, \var@PAGE
    ldr \r, [\r, \var@PAGEOFF]
.endm
.macro STORE r, var, tmp=x9
    adrp \tmp, \var@PAGE
    str \r, [\tmp, \var@PAGEOFF]
.endm

; ----- The system functions auth.s gets instead of the real ones

FN _time
    LOAD x0, clock
    ret

FN _usleep
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LOAD x10, micros
    add x10, x10, w0, uxtw
    MOV32 x11, 1000000
    cmp x10, x11
    b.lo 1f
    sub x10, x10, x11
    LOAD x12, clock
    add x12, x12, #1
    STORE x12, clock
1:  STORE x10, micros
    LOAD x10, naps
    cbz x10, 2f
    sub x10, x10, #1
    STORE x10, naps
    cbnz x10, 2f
    LOAD x10, naphook
    blr x10
2:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

FN _fsync
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LOAD x10, synchook
    cbz x10, 1f
    blr x10
1:  LOAD x0, syncfail
    neg w0, w0
    ldp x29, x30, [sp], #16
    ret

; Looks for a token in everything auth.s frees
FN _free
    cbz x0, 2f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _malloc_size
    mov x1, x0
    mov x0, x19
    bl no_secret
    cbnz x0, 1f
    LOAD x10, leaks
    add x10, x10, #1
    STORE x10, leaks
1:  mov x0, x19
    bl _malloc_zone_from_ptr
    mov x1, x19
    bl _malloc_zone_free
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
2:  ret

FN _http_cancel_all
    LOAD x10, cancels
    add x10, x10, #1
    STORE x10, cancels
    ret

; same(x0 text or NULL, x1 expected, "" for NULL) -> x0
same:
    cbz x0, 1f
    ldrb w9, [x1]
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret
1:  ldrb w9, [x1]
    cmp w9, #0
    cset x0, eq
    ret
2:  mov x0, #0
    ret

FN _http_send
    ENTER AS_SIZE
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x24, x4
    mov x25, x5
    mov x26, x6
    stp xzr, xzr, [x26]
    str xzr, [x26, #16]
    LOAD x9, script
    ldr x19, [x9]
    cbnz x19, 1f
    mov x0, x21
    bl _puts
    mov x0, #0
    CHECK "a request too many", #0
    b 8f
1:  add x9, x9, #8
    STORE x9, script, x10
    mov x0, x20
    ldr x1, [x19, #SP_METHOD]
    bl same
    CHECK "method", #0
    mov x0, x21
    ldr x1, [x19, #SP_URL]
    bl same
    mov x20, x0
    cbnz x0, 2f
    mov x0, x21
    bl _puts
2:  mov x0, x20
    CHECK "url", #0
    mov x0, x22
    ldr x1, [x19, #SP_TYPE]
    bl same
    CHECK "content type", #0
    mov x0, x23
    ldr x1, [x19, #SP_BEARER]
    bl same
    CHECK "bearer", #0
    ldr x1, [x19, #SP_BODY]
    cbz x1, 3f
    mov x0, x24
    bl same
    mov x20, x0
    cbnz x0, 4f
    mov x0, x24
    cbz x0, 4f
    bl _puts
4:  mov x0, x20
    CHECK "body", #0
3:  mov x0, #0
    cbz x24, 5f
    mov x0, x24
    bl _strlen
5:  cmp x0, x25
    cset x0, eq
    CHECK "body length", #0
    LOAD x9, clock
    LOAD x10, lastreq
    STORE x9, lastreq, x11
    ldr x11, [x19, #SP_GAP]
    tbnz x11, #63, 6f
    sub x9, x9, x10
    cmp x9, x11
    cset x0, eq
    CHECK "seconds between requests", x9
6:  mov x0, sp
    bl _auth_state
    ldr w9, [sp, #AS_STATE]
    cmp w9, #AST_SIGNED_OUT
    b.eq 7f
    LOAD x10, behind
    cbz x10, 11f
    ; the owner is in already, and sees nothing of this
    ldr w10, [sp, #AS_PHASE]
    ldrb w11, [sp, #AS_MESSAGE]
    orr w10, w10, w11
    cmp w10, #0
    ccmp w9, #AST_OWNER, #0, eq
    cset x0, eq
    CHECK "the start does not wait for this", x9
    b 7f
11: cmp w9, #AST_OWNER
    cset x0, ne
    CHECK "no owner while asking", #0
    ldr w9, [sp, #AS_PHASE]
    ldr x10, [x19, #SP_PHASE]
    cmp x9, x10
    cset x0, eq
    CHECK "phase", x9
7:  ldr x9, [x19, #SP_HOOK]
    cbz x9, 9f
    blr x9
9:  ldr x20, [x19, #SP_STATUS]
    tbnz x20, #63, 8f
    str w20, [x26]
    ldr x0, [x19, #SP_REPLY]
    bl _strlen
    str x0, [x26, #16]
    ldr x0, [x19, #SP_REPLY]
    bl _strdup
    str x0, [x26, #8]
    mov w0, #0
    b 10f
8:  mov w0, #-1
10: LEAVE

; ----- Steps

.macro STEP name, method, url, type, bearer, body, status, reply, gap, hook, phase
    .section __TEXT,__cstring,cstring_literals
Lm\@: .asciz "\method"
Lu\@: .asciz "\url"
Lt\@: .asciz "\type"
Lb\@: .asciz "\bearer"
Lo\@: .asciz "\body"
Lr\@: .asciz "\reply"
    .section __DATA,__const
    .p2align 3
\name:
    .quad Lm\@, Lu\@, Lt\@, Lb\@, Lo\@, \status, Lr\@, \gap, \hook, \phase
.endm
.macro FORM name, url, body, status, reply, gap, hook
    STEP \name, "POST", "https://login.microsoftonline.com/consumers/oauth2/v2.0/\url", "application/x-www-form-urlencoded", "", "\body", \status, "\reply", \gap, \hook, 2
.endm
.macro DEVICE name, status, reply, hook=0
    FORM \name, "devicecode", "client_id=0123abcd-0000-4000-8000-0000000000AA&scope=XboxLive.signin%20offline_access", \status, "\reply", -1, \hook
.endm
.macro POLL name, status, reply, gap=-1, hook=0
    FORM \name, "token", "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code&client_id=0123abcd-0000-4000-8000-0000000000AA&device_code=SECRETd%20%2B%2F%3D%26%25%22%5C%C3%A9-._~", \status, "\reply", \gap, \hook
.endm
.macro REFRESH name, token, status, reply, hook=0
    FORM \name, "token", "grant_type=refresh_token&client_id=0123abcd-0000-4000-8000-0000000000AA&refresh_token=\token&scope=XboxLive.signin%20offline_access", \status, "\reply", -1, \hook
.endm
.macro XBOX name, status, reply, hook=0
    STEP \name, "POST", "https://user.auth.xboxlive.com/user/authenticate", "application/json", "", "{\"Properties\":{\"AuthMethod\":\"RPS\",\"SiteName\":\"user.auth.xboxlive.com\",\"RpsTicket\":\"d=SECRETa +/=&%\\\"\\\\\"},\"RelyingParty\":\"http://auth.xboxlive.com\",\"TokenType\":\"JWT\"}", \status, "\reply", -1, \hook, 3
.endm
.macro XSTS name, status, reply, hook=0
    STEP \name, "POST", "https://xsts.auth.xboxlive.com/xsts/authorize", "application/json", "", "{\"Properties\":{\"SandboxId\":\"RETAIL\",\"UserTokens\":[\"SECRETx\\\"\\\\\"]},\"RelyingParty\":\"rp://api.minecraftservices.com/\",\"TokenType\":\"JWT\"}", \status, "\reply", -1, \hook, 3
.endm
.macro LAUNCH name, status, reply, hook=0
    STEP \name, "POST", "https://api.minecraftservices.com/launcher/login", "application/json", "", "{\"xtoken\":\"XBL3.0 x=77;SECRETs\\\"\\\\\",\"platform\":\"PC_LAUNCHER\"}", \status, "\reply", -1, \hook, 4
.endm
.macro WITHX name, status, reply, hook=0
    STEP \name, "POST", "https://api.minecraftservices.com/authentication/login_with_xbox", "application/json", "", "{\"identityToken\":\"XBL3.0 x=77;SECRETs\\\"\\\\\"}", \status, "\reply", -1, \hook, 4
.endm
.macro ITEMS name, status, reply, token="SECRETm+/=", hook=0
    STEP \name, "GET", "https://api.minecraftservices.com/entitlements/mcstore", "", "\token", "", \status, "\reply", -1, \hook, 5
.endm
.macro PROFILE name, status, reply, token="SECRETm+/=", hook=0
    STEP \name, "GET", "https://api.minecraftservices.com/minecraft/profile", "", "\token", "", \status, "\reply", -1, \hook, 6
.endm

    DEVICE dev, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd +/=&%\\\"\\\\\\u00e9-._~\",\"verification_uri\":\"https://www.microsoft.com/devicelogin\",\"interval\":7,\"expires_in\":600,\"message\":\"hi\"}"
    DEVICE dev_plain, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd +/=&%\\\"\\\\\\u00e9-._~\"}"
    DEVICE dev_small, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd +/=&%\\\"\\\\\\u00e9-._~\",\"verification_uri\":\"http://example.com\",\"interval\":0,\"expires_in\":18446744073709551615}"
    DEVICE dev_large, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd +/=&%\\\"\\\\\\u00e9-._~\",\"verification_uri\":\"https://a.example/\\u0007\",\"interval\":100000,\"expires_in\":\"soon\"}"
    DEVICE dev_short, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd +/=&%\\\"\\\\\\u00e9-._~\",\"interval\":5,\"expires_in\":12}"
    DEVICE dev_none, -1, ""
    DEVICE dev_client, 401, "{\"error\":\"invalid_client\",\"error_description\":\"SECRET\"}"
    DEVICE dev_client2, 400, "{\"error\":\"unauthorized_client\"}"
    DEVICE dev_cut, 200, "{\"user_code\":\"ABCD-1234\",\"device_code\":\"SECRETd\""
    DEVICE dev_nocode, 200, "{\"user_code\":\"ABCD-1234\"}"
    DEVICE dev_odd, 200, "{\"user_code\":\"AB\\nCD\",\"device_code\":\"SECRETd\"}"
    DEVICE dev_long, 200, "{\"user_code\":\"12345678901234567890123456789012\",\"device_code\":\"SECRETd\"}"
    DEVICE dev_html, 503, "<html>SECRET</html>"

    POLL pend7, 400, "{\"error\":\"authorization_pending\"}", 7, h_code
    POLL pend5, 400, "{\"error\":\"authorization_pending\"}", 5
    POLL pend12, 400, "{\"error\":\"authorization_pending\"}", 12
    POLL pend60, 400, "{\"error\":\"authorization_pending\"}", 60
    POLL pend1, 400, "{\"error\":\"authorization_pending\"}", 1, h_code_small
    POLL pend60d, 400, "{\"error\":\"authorization_pending\"}", 60, h_code_large
    POLL slow7, 400, "{\"error\":\"slow_down\"}", 7
    POLL slow60, 429, "{\"error\":\"slow_down\"}", 60
    POLL none5, -1, "", 5
    POLL none40, -1, "", 40
    POLL busy10, 503, "<html>", 10
    POLL busy20, 429, "{\"error\":\"temporarily_unavailable\"}", 20
    POLL busy5, 500, "", 5
    POLL declined, 400, "{\"error\":\"authorization_declined\"}", 5
    POLL expired, 400, "{\"error\":\"expired_token\"}", 5
    POLL badcode, 400, "{\"error\":\"bad_verification_code\"}", 5
    POLL badclient, 401, "{\"error\":\"invalid_client\"}", 5
    POLL badclient2, 400, "{\"error\":\"unauthorized_client\"}", 5
    POLL odderror, 400, "{\"error\":\"SECRETerror\"}", 5
    POLL norefresh, 200, "{\"access_token\":\"SECRETa\"}", 5
    POLL cuttokens, 200, "{\"access_token\":\"SECRETa\",\"refresh_token\":\"SECRETr\"", 5
    POLL ok, 200, "{\"access_token\":\"SECRETa +/=&%\\\"\\\\\",\"refresh_token\":\"SECRETr +/=&%\\\"\\\\\",\"expires_in\":3600}"
    POLL ok_cancel, 200, "{\"access_token\":\"SECRETa\",\"refresh_token\":\"SECRETr\"}", 7, h_cancel
    POLL pend_cancel, 400, "{\"error\":\"authorization_pending\"}", 7, h_cancel
    POLL pend_nap, 400, "{\"error\":\"authorization_pending\"}", 7, h_nap_cancel

    REFRESH ref, "SECRETr%20%2B%2F%3D%26%25%22%5C", 200, "{\"access_token\":\"SECRETa +/=&%\\\"\\\\\",\"refresh_token\":\"SECRETq\"}"
    REFRESH ref_q, "SECRETq", 200, "{\"access_token\":\"SECRETa +/=&%\\\"\\\\\",\"refresh_token\":\"SECRETq\"}"
    REFRESH ref_cancel, "SECRETr%20%2B%2F%3D%26%25%22%5C", 200, "{\"access_token\":\"SECRETa +/=&%\\\"\\\\\",\"refresh_token\":\"SECRETq\"}"
    REFRESH ref_none, "SECRETr%20%2B%2F%3D%26%25%22%5C", -1, ""
    REFRESH ref_busy, "SECRETr%20%2B%2F%3D%26%25%22%5C", 503, "{\"error\":\"temporarily_unavailable\"}"
    REFRESH ref_dead, "SECRETr%20%2B%2F%3D%26%25%22%5C", 400, "{\"error\":\"invalid_grant\",\"error_description\":\"SECRET\"}"
    REFRESH ref_client, "SECRETr%20%2B%2F%3D%26%25%22%5C", 401, "{\"error\":\"invalid_client\"}"
    REFRESH ref_out, "SECRETr%20%2B%2F%3D%26%25%22%5C", 200, "{\"access_token\":\"SECRETa +/=&%\\\"\\\\\",\"refresh_token\":\"SECRETq\"}", h_sign_out

    XBOX xbl, 200, "{\"Token\":\"SECRETx\\\"\\\\\",\"DisplayClaims\":{\"xui\":[{\"uhs\":\"77\"}]}}"
    XBOX xbl_cancel, 200, "{\"Token\":\"SECRETx\\\"\\\\\"}", h_cancel
    XBOX xbl_none, -1, ""
    XBOX xbl_401, 401, "{\"Token\":\"SECRETx\"}"
    XBOX xbl_empty, 200, "{\"Token\":\"\"}"
    XBOX xbl_type, 200, "{\"Token\":[\"SECRETx\"]}"
    XSTS xsts, 200, "{\"Token\":\"SECRETs\\\"\\\\\",\"DisplayClaims\":{\"xui\":[{\"uhs\":\"77\",\"xid\":\"9\"}]}}"
    XSTS xsts_none, -1, ""
    XSTS xsts_33, 401, "{\"XErr\":2148916233,\"Message\":\"\"}"
    XSTS xsts_35, 401, "{\"XErr\":2148916235}"
    XSTS xsts_36, 401, "{\"XErr\":2148916236}"
    XSTS xsts_37, 401, "{\"XErr\":2148916237}"
    XSTS xsts_38, 401, "{\"XErr\":2148916238}"
    XSTS xsts_34, 401, "{\"XErr\":2148916234}"
    XSTS xsts_err200, 200, "{\"XErr\":2148916238,\"Token\":\"SECRETs\",\"DisplayClaims\":{\"xui\":[{\"uhs\":\"77\"}]}}"
    XSTS xsts_401, 401, "{\"Token\":\"SECRETs\",\"DisplayClaims\":{\"xui\":[{\"uhs\":\"77\"}]}}"
    XSTS xsts_nohash, 200, "{\"Token\":\"SECRETs\",\"DisplayClaims\":{\"xui\":[]}}"

    LAUNCH login, 200, "{\"access_token\":\"SECRETm+/=\",\"expires_in\":604800}"
    LAUNCH login_n, 200, "{\"access_token\":\"SECRETn\",\"expires_in\":604800}"
    LAUNCH login_10000, 200, "{\"access_token\":\"SECRETm+/=\",\"expires_in\":10000}"
    LAUNCH login_plain, 200, "{\"access_token\":\"SECRETm+/=\"}"
    LAUNCH login_ages, 200, "{\"access_token\":\"SECRETm+/=\",\"expires_in\":18446744073709551615}"
    LAUNCH login_none, -1, ""
    LAUNCH login_403, 403, "{\"error\":\"FORBIDDEN\"}"
    LAUNCH login_429, 429, "{}"
    LAUNCH login_500, 500, "<html>"
    LAUNCH login_empty, 200, "{}"
    WITHX withx, 200, "{\"access_token\":\"SECRETm+/=\",\"expires_in\":604800}"
    WITHX withx_none, -1, ""
    WITHX withx_403, 403, "{\"errorMessage\":\"Invalid app registration SECRET\"}"
    WITHX withx_429, 429, "{}"
    WITHX withx_500, 500, "{}"
    WITHX withx_empty, 200, "{\"access_token\":null}"

    ITEMS items, 200, "{\"items\":[{\"name\":\"product_minecraft_bedrock\"},{\"name\":\"product_minecraft\"},{\"name\":\"game_minecraft\"}]}"
    ITEMS items_game, 200, "{\"items\":[1,null,{},{\"name\":5},{\"name\":\"game_minecraft\"}]}"
    ITEMS items_n, 200, "{\"items\":[{\"name\":\"product_minecraft\"}]}", "SECRETn"
    ITEMS items_no, 200, "{\"items\":[]}"
    ITEMS items_no_n, 200, "{\"items\":[]}", "SECRETn"
    ITEMS items_other, 200, "{\"items\":[{\"name\":\"game_minecraft_bedrock\"},{\"name\":\"Game_Minecraft\"},{\"name\":\"game_minecraft\\u0000x\"},{\"name\":\"a_name_much_longer_than_any_that_this_game_has_room_for_game_minecraft\"},{\"sku\":\"game_minecraft\"}],\"name\":\"game_minecraft\"}"
    ITEMS items_none, -1, ""
    ITEMS items_none_n, -1, "", "SECRETn"
    ITEMS items_hang, -1, "", "SECRETm+/=", h_hang
    ITEMS items_out, 200, "{\"items\":[{\"name\":\"product_minecraft\"}]}", "SECRETm+/=", h_sign_out
    ITEMS items_no_nosave, 200, "{\"items\":[]}", "SECRETm+/=", h_nosave
    ITEMS items_401, 401, "{}"
    ITEMS items_401n, 401, "{}", "SECRETn"
    ITEMS items_500, 500, "{\"items\":[{\"name\":\"game_minecraft\"}]}"
    ITEMS items_cut, 200, "{\"items\":[{\"name\":\"game_minecraft\"}]"
    ITEMS items_missing, 200, "{\"error\":\"x\"}"
    ITEMS items_object, 200, "{\"items\":{\"0\":{\"name\":\"game_minecraft\"}}}"
    ITEMS items_cancel, 200, "{\"items\":[{\"name\":\"product_minecraft\"}]}", "SECRETm+/=", h_cancel

    PROFILE prof, 200, "{\"id\":\"0123ABCD-0123-4123-8123-0123456789AB\",\"name\":\"Steve\",\"skins\":[]}"
    PROFILE prof_n, 200, "{\"id\":\"0123abcd012341238123 \",\"id2\":1}", "SECRETn"
    PROFILE prof_new, 200, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"Steve2\"}", "SECRETn"
    PROFILE prof_other, 200, "{\"id\":\"99999999012341238123012345678999\",\"name\":\"Steve\"}"
    PROFILE prof_404_n, 404, "{}", "SECRETn"
    PROFILE prof_named, 200, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"Steve3\"}"
    PROFILE prof_404, 404, "{\"error\":\"NOT_FOUND\"}"
    PROFILE prof_none, -1, ""
    PROFILE prof_401, 401, "{}"
    PROFILE prof_500, 500, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"Steve\"}"
    PROFILE prof_badid, 200, "{\"id\":\"0123abcd0123412381230123456789ag\",\"name\":\"Steve\"}"
    PROFILE prof_longid, 200, "{\"id\":\"0123abcd0123412381230123456789abc\",\"name\":\"Steve\"}"
    PROFILE prof_noname, 200, "{\"id\":\"0123abcd0123412381230123456789ab\"}"
    PROFILE prof_oddname, 200, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"St\\u001beve\"}"
    PROFILE prof_cancel, 200, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"Steve\"}", "SECRETm+/=", h_cancel
    PROFILE prof_out, 200, "{\"id\":\"0123abcd0123412381230123456789ab\",\"name\":\"Steve\"}", "SECRETm+/=", h_sign_out

    ; an 8000 byte refresh token and a 60000 byte access token, then one that is too long
    POLL ok_big, 200, ""
    POLL ok_huge, 200, ""
    REFRESH ref_big, "", -1, ""
    XBOX xbl_big, 200, "{\"Token\":\"SECRETx\\\"\\\\\"}"

.macro LIST name, steps:vararg
    .section __DATA,__const
    .p2align 3
\name: .quad \steps, 0
    .text
.endm
.text

; ----- Hooks: run inside a request, on the sign-in thread

; The code on screen must be the one from the answer
.macro HCODE name, uri, expires
\name:
    ENTER AS_SIZE
    mov x0, sp
    bl _auth_state
    ldr w9, [sp, #AS_STATE]
    cmp w9, #AST_CODE
    cset x0, eq
    CHECK "state while the code shows", #0
    add x0, sp, #AS_CODE
    CSTR x1, "ABCD-1234"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "code", #0
    add x0, sp, #AS_URI
    CSTR x1, "\uri"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "address", #0
    ldr x9, [sp, #AS_EXPIRES]
    MOV32 x10, T0 + \expires
    cmp x9, x10
    cset x0, eq
    CHECK "time the code expires", #0
    mov x0, sp
    mov x1, #AS_SIZE
    bl no_secret
    CHECK "no token beside the code", #0
    LEAVE
.endm
    HCODE h_code, "https://www.microsoft.com/devicelogin", 600
    HCODE h_code_small, "https://www.microsoft.com/link", 3600
    HCODE h_code_large, "https://www.microsoft.com/link", 900

h_cancel:
    b _auth_cancel
h_sign_out:
    b _auth_sign_out
h_nap_cancel:                       ; in the middle of the next wait
    mov x10, #30
    STORE x10, naps
    ADR x10, h_cancel
    STORE x10, naphook
    ret
; In the middle of a save: a cancel is too late
h_sync_cancel:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    STORE xzr, synchook
    bl _auth_cancel
    ldp x29, x30, [sp], #16
    ret
; In the middle of a save: waits until the main thread is inside _auth_sign_out
h_sync_wait:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x10, #1
    STORE x10, naps                 ; tells it to go
1:  MOV32 x0, 1000000
    bl nap
    LOAD x10, cancels
    cbz x10, 1b
    MOV32 x0, 20000000
    bl nap
    STORE xzr, synchook
    ldp x29, x30, [sp], #16
    ret

h_nosave:                           ; the next save fails
    mov x10, #1
    STORE x10, syncfail
    ret
; A server that does not answer: until something cancels the request
h_hang:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x10, #1
    STORE x10, flying
1:  MOV32 x0, 1000000
    bl nap
    LOAD x10, cancels
    cbz x10, 1b
    STORE xzr, flying
    ldp x29, x30, [sp], #16
    ret

; ----- Scripts: what the player does

.macro SCRIPT name
    .p2align 2
\name:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro ENDSCRIPT
    ldp x29, x30, [sp], #16
    ret
.endm
SCRIPT s_signin_slash
    ADR x0, dirname
    CSTR x1, "build/t_auth/home/data//"
    bl _strcpy
    bl s_signin
    ENDSCRIPT
SCRIPT s_twice                      ; a second start and calls that make no sense for an owner
    bl s_start
    ADR x0, dirname
    CKCALL _auth_start
    CKCALL _auth_sign_in
    CKCALL _auth_cancel
    ENDSCRIPT
SCRIPT s_sign_out
    bl s_start
    bl finish
    CKCALL _auth_sign_out
    ENDSCRIPT
SCRIPT s_hang                       ; plays, while the request behind it hangs
    bl s_start
1:  MOV32 x0, 1000000
    bl nap
    LOAD x10, flying
    cbz x10, 1b
    ENDSCRIPT
SCRIPT s_hang_out
    bl s_hang
    CKCALL _auth_sign_out
    ADR x0, seen
    CKCALL _auth_state
    ADR x9, seen
    ldr w9, [x9, #AS_STATE]
    cmp w9, #AST_SIGNED_OUT
    cset x0, eq
    CHECK "signed out at once", #0
    FILE x0, "account-secrets.json"
    bl exists
    eor w0, w0, #1
    CHECK "file gone at once", #0
1:  MOV32 x0, 1000000
    bl nap
    LOAD x10, flying
    cbnz x10, 1b
    ENDSCRIPT
SCRIPT s_clear                      ; cancel takes an error off the screen
    bl s_signin
    CKCALL _auth_cancel
    ENDSCRIPT
SCRIPT s_again_after_cancel
    bl s_signin
    CKCALL _auth_sign_in
    mov w0, #10
    bl settle
    ENDSCRIPT
SCRIPT s_idle_cancel                ; before the start, nothing happens
    CKCALL _auth_sign_in
    CKCALL _auth_cancel
    CKCALL _auth_sign_out
    CKCALL _auth_is_owner
    eor w0, w0, #1
    CHECK "no owner before the start", #0
    bl s_start
    ENDSCRIPT
SCRIPT s_sync_cancel
    ADR x10, h_sync_cancel
    STORE x10, synchook
    bl s_signin
    ENDSCRIPT
SCRIPT s_sync_out                   ; sign-out while the finished sign-in is being written
    ADR x10, h_sync_wait
    STORE x10, synchook
    ADR x0, dirname
    CKCALL _auth_start
    mov w0, #10
    bl settle
    CKCALL _auth_sign_in
1:  MOV32 x0, 1000000
    bl nap
    LOAD x10, naps
    cbz x10, 1b
    CKCALL _auth_sign_out
    ENDSCRIPT
SCRIPT s_start_nosave
    mov x10, #1
    STORE x10, syncfail
    bl s_start
    ENDSCRIPT
SCRIPT s_signin_nosave
    mov x10, #1
    STORE x10, syncfail
    bl s_signin
    ENDSCRIPT

; ----- Running one

; run(x0 name, x1 steps, x2 script, w3 state, x4 message, x5 player name)
run:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x23, x4
    mov x24, x5
    mov x0, #0
    bl _fflush
    bl _fork
    cbnz w0, 5f
    ; the child
    mov w0, #60
    bl _alarm
    CSTR x0, "build/t_auth/stderr"
    MOV32 w1, 0x601
    mov x9, #0644
    str x9, [sp]
    bl _open
    mov w1, #2
    bl _dup2
    STORE x20, script
    STORE xzr, leaks
    adrp x9, _t_failures@PAGE
    str xzr, [x9, _t_failures@PAGEOFF]
    blr x21
    cmp w22, #AST_NOT_CONFIGURED    ; has no thread
    b.eq 7f
    LOAD x9, flying
    cbnz x9, 7f                     ; still waits for an answer, the game does not
    bl finish
7:  mov w0, w22
    mov x1, x23
    mov x2, x24
    bl judge
    LOAD x9, script
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "every step was asked", #0
    LOAD x9, leaks
    cmp x9, #0
    cset x0, eq
    CHECK "tokens freed without clearing", x9
    mov w0, #2
    mov x1, #0
    mov w2, #1                      ; SEEK_CUR
    bl _lseek
    cmp x0, #0
    cset x0, eq
    CHECK "nothing logged", #0
    adrp x9, _t_failures@PAGE
    ldr x19, [x9, _t_failures@PAGEOFF]
    mov x0, #0
    bl _fflush
    cmp x19, #0
    cset w0, ne
    bl __exit
5:  mov x1, sp
    mov w2, #0
    bl _waitpid
    ldr w9, [sp]
    cbz w9, 6f
    mov x20, x9
    mov x0, x19
    bl _puts
    mov x0, #0
    CHECK "   the run above", x20
6:  LEAVE

.macro RUN what, steps, script, state, message, who=""
    CSTR x0, "\what"
    ADR x1, \steps
    ADR x2, \script
    mov w3, #\state
    CSTR x4, "\message"
    CSTR x5, "\who"
    bl run
.endm
.macro CLOCK n
    MOV32 x10, T0 + \n
    STORE x10, clock
.endm
; A saved owner at T0+14, with a token for a week or for the given seconds
.macro OWNER_SAVED steps=l_owner
    bl fresh
    CLOCK 0
    RUN "sign in", \steps, s_signin, AST_OWNER, "", "Steve"
.endm
.macro HAS file, want
    FILE x0, "\file"
    bl exists
    cmp x0, #\want
    cset x0, eq
    CHECK "\file there or gone", #\want
.endm

    LIST l_none, 0
    LIST l_owner, dev, pend7, ok, xbl, xsts, login, items, prof
    LIST l_owner10000, dev, pend7, ok, xbl, xsts, login_10000, items, prof
    LIST l_owner_plain, dev_plain, ok, xbl, xsts, login_plain, items_game, prof
    LIST l_ages, dev_plain, ok, xbl, xsts, login_ages, items, prof
    LIST l_ask, items, prof

; bad(name, message, steps...): a sign-in that ends with an error and saves nothing
.macro BAD name, message, steps:vararg
    LIST Lbad\@, \steps
    RUN "\name", Lbad\@, s_signin, AST_ERROR, "\message"
    HAS "account-secrets.json", 0
.endm
; Same from the token on
.macro BADX name, message, steps:vararg
    BAD "\name", "\message", dev_plain, ok, \steps
.endm
.macro SAVED name, script, state, message, who, steps:vararg
    LIST Lsav\@, \steps
    RUN "\name", Lsav\@, \script, \state, "\message", "\who"
.endm
; A start on a trusted answer: the player is in before the first of these requests, whatever they say
.macro TRUSTED name, script, who, steps:vararg
    mov x10, #1
    STORE x10, behind
    LIST Ltru\@, \steps
    RUN "\name", Ltru\@, \script, AST_OWNER, "", "\who"
    STORE xzr, behind
.endm
.macro CLIENT text
    CSTR x0, "MCASM_MSA_CLIENT_ID"
    CSTR x1, "\text"
    mov w2, #1
    bl _setenv
.endm
.macro SH command
    CSTR x0, "cd build/t_auth/home/data && { \command; } 2>/dev/null"
    bl _system
.endm

; big_reply(x0 out, x1 length of the access token, x2 of the refresh token)
big_reply:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x1, "{\"access_token\":\"SECRET"
    bl _stpcpy
    mov w1, #'a'
    sub x2, x20, #6
    add x19, x0, x2
    bl _memset
    mov x0, x19
    CSTR x1, "\",\"refresh_token\":\"SECRET"
    bl _stpcpy
    mov w1, #'r'
    sub x2, x21, #6
    add x19, x0, x2
    bl _memset
    mov x0, x19
    CSTR x1, "\"}"
    bl _stpcpy
    LEAVE

; Writable copies of the steps with long texts
.zerofill __DATA,__bss,w_ok_big,80,3
.zerofill __DATA,__bss,w_ok_huge,80,3
.zerofill __DATA,__bss,w_ref_big,80,3
.zerofill __DATA,__bss,w_xbl_big,80,3

FN _main
    ENTER 32
    CSTR x0, "mkdir -p build/t_auth"
    bl _system

    ; ----- client ID
    bl fresh
    CLOCK 0
.macro UNCONFIGURED text
    CLIENT "\text"
    RUN "client id \text", l_none, s_signin, AST_NOT_CONFIGURED, "This build has no Microsoft sign-in (client ID), so the game can't start."
.endm
    UNCONFIGURED ""
    UNCONFIGURED "  "
    UNCONFIGURED "horizon"
    UNCONFIGURED "0123abcd-0000-4000-8000-0000000000A"
    UNCONFIGURED "0123abcd-0000-4000-8000-0000000000AAA"
    UNCONFIGURED "0123abcd-0000-4000-8000-0000000000AA x"
    UNCONFIGURED "0123abcd-0000-4000-8000-0000000000AG"
    UNCONFIGURED "0123abcd00000-4000-8000-0000000000AA"
.ifdef NO_CLIENT_ID
    CSTR x0, "MCASM_MSA_CLIENT_ID"
    bl _unsetenv
    RUN "no client id at all", l_none, s_signin, AST_NOT_CONFIGURED, "This build has no Microsoft sign-in (client ID), so the game can't start."
.else
    CSTR x0, "MCASM_MSA_CLIENT_ID"  ; the built-in ID, which must be the one in the steps
    bl _unsetenv
    RUN "built-in client id", l_owner, s_signin, AST_OWNER, "", "Steve"
    bl fresh
    CLOCK 0
.endif
    CLIENT " 0123abcd-0000-4000-8000-0000000000AA\n"
    RUN "nothing saved", l_none, s_start, AST_SIGNED_OUT, ""
    RUN "calls before the start", l_none, s_idle_cancel, AST_SIGNED_OUT, ""
    HAS "account-secrets.key", 0

    ; ----- sign-ins that work
    OWNER_SAVED
    CLOCK 20
    TRUSTED "restart", s_twice, "Steve", items_none
    bl fresh
    CLOCK 0
    RUN "defaults, a list with odd items", l_owner_plain, s_signin, AST_OWNER, "", "Steve"
    CLOCK 82804                     ; 5 + 86400 - 3601: one second before the renewal
    TRUSTED "default token life", s_start, "Steve", items_none
    bl fresh
    CLOCK 0
    RUN "absurd token life", l_ages, s_signin, AST_OWNER, "", "Steve"
    ; at most a week: 5 + 604800 - 3600 is due
    CLOCK 601205
    SAVED "absurd token life ends", s_start, AST_OWNER, "Could not reach Microsoft. Check your internet connection.", "Steve", ref_none

    ; ----- device code
    bl fresh
    CLOCK 0
    BAD "no network", "Could not reach Microsoft. Check your internet connection.", dev_none
    BAD "app unknown", "Microsoft refused this game's app registration (client ID).", dev_client
    BAD "app not allowed", "Microsoft refused this game's app registration (client ID).", dev_client2
    BAD "cut answer", "Microsoft sign-in failed.", dev_cut
    BAD "no device code", "Microsoft sign-in failed.", dev_nocode
    BAD "line break in the code", "Microsoft sign-in failed.", dev_odd
    BAD "code too long", "Microsoft sign-in failed.", dev_long
    BAD "HTML", "Microsoft sign-in failed.", dev_html

    ; ----- polling
    CLOCK 0
    BAD "bounds: 1 s, one hour, no http link", "Sign-in was declined in the browser.", dev_small, pend1, Ldeclined1
    CLOCK 0
    BAD "bounds: 60 s, odd link and time", "Sign-in was declined in the browser.", dev_large, pend60d, slow60, Ldeclined60
    CLOCK 0
    BAD "slow down, back off, recover", "Sign-in was declined in the browser.", dev_plain, none5, busy10, busy20, none40, pend60, pend5, declined
    CLOCK 0
    BAD "slow down stays", "Sign-in was declined in the browser.", dev, slow7, pend12, pend12, Ldeclined12
    BAD "declined", "Sign-in was declined in the browser.", dev_plain, declined
    BAD "expired_token", "The sign-in code expired. Start again.", dev_plain, expired
    BAD "bad_verification_code", "The sign-in code was not recognised. Start again.", dev_plain, badcode
    BAD "invalid_client", "Microsoft refused this game's app registration (client ID).", dev_plain, badclient
    BAD "unauthorized_client", "Microsoft refused this game's app registration (client ID).", dev_plain, badclient2
    BAD "unknown error", "Microsoft sign-in failed.", dev_plain, odderror
    BAD "no refresh token", "Microsoft sign-in failed.", dev_plain, norefresh
    BAD "cut tokens", "Microsoft sign-in failed.", dev_plain, cuttokens
    BAD "time runs out", "The sign-in code expired. Start again.", dev_short, pend5, pend5
    BAD "time runs out offline", "Could not reach Microsoft. Check your internet connection.", dev_short, none5
    BAD "time runs out while busy", "The sign-in code expired. Start again.", dev_short, busy5

    ; ----- Xbox Live
    BADX "no Xbox Live", "Could not reach Xbox Live. Check your internet connection.", xbl_none
    BADX "Xbox Live 401", "Xbox Live refused the sign-in.", xbl_401
    BADX "empty Xbox token", "Xbox Live refused the sign-in.", xbl_empty
    BADX "Xbox token of another type", "Xbox Live refused the sign-in.", xbl_type
    BADX "no XSTS", "Could not reach Xbox Live. Check your internet connection.", xbl, xsts_none
    BADX "no Xbox profile", "This Microsoft account has no Xbox profile yet (error 2148916233). Sign in once at xbox.com to create one, then try again.", xbl, xsts_33
    BADX "country", "Xbox Live is not available in your country or region (error 2148916235).", xbl, xsts_35
    BADX "adult check", "This account needs adult verification on xbox.com before it can play (error 2148916236).", xbl, xsts_36
    BADX "adult check 2", "This account needs adult verification on xbox.com before it can play (error 2148916237).", xbl, xsts_37
    BADX "child", "This is a child account (error 2148916238): an adult needs to add this account to a Microsoft family in Microsoft family settings (https://account.microsoft.com/family).", xbl, xsts_38
    BADX "other XErr", "Xbox Live refused the sign-in (error 2148916234).", xbl, xsts_34
    BADX "XErr beside a token", "This is a child account (error 2148916238): an adult needs to add this account to a Microsoft family in Microsoft family settings (https://account.microsoft.com/family).", xbl, xsts_err200
    BADX "XSTS 401", "Xbox Live refused the sign-in.", xbl, xsts_401
    BADX "no user hash", "Xbox Live refused the sign-in.", xbl, xsts_nohash

    ; ----- Minecraft services
    BADX "not approved", "The Minecraft services refused this game: its app is not approved by Mojang yet.", xbl, xsts, login_403, withx_403
    BADX "too many", "Too many sign-ins in a short time. Wait a minute and try again.", xbl, xsts, login_429, withx_429
    BADX "refused", "The Minecraft services refused the sign-in.", xbl, xsts, login_500, withx_500
    BADX "no token", "The Minecraft services refused the sign-in.", xbl, xsts, login_empty, withx_empty
    BADX "unreachable", "Could not reach the Minecraft services. Check your internet connection.", xbl, xsts, login_none, withx_none
.macro WORKS name, steps:vararg
    LIST Lwork\@, dev_plain, ok, xbl, xsts, \steps
    bl fresh
    RUN "\name", Lwork\@, s_signin, AST_OWNER, "", "Steve"
.endm
    WORKS "launcher login refused", login_403, withx, items, prof
    WORKS "launcher login unreachable", login_none, withx, items, prof
    WORKS "launcher login without token", login_empty, withx, items, prof
    bl fresh

    ; ----- ownership and profile: no answer is not a yes, and nothing is saved
.macro BADM name, message, steps:vararg
    BADX "\name", "\message", xbl, xsts, login, \steps
.endm
    BADM "items unreachable", "Could not reach the Minecraft services. Check your internet connection.", items_none
    BADM "items 401", "Could not check which games this account owns.", items_401
    BADM "items 500", "Could not check which games this account owns.", items_500
    BADM "items cut", "Could not check which games this account owns.", items_cut
    BADM "items missing", "Could not check which games this account owns.", items_missing
    BADM "items not a list", "Could not check which games this account owns.", items_object
    BADM "profile unreachable", "Could not reach the Minecraft services. Check your internet connection.", items, prof_none
    BADM "profile 401", "Could not read the Minecraft profile.", items, prof_401
    BADM "profile 500", "Could not read the Minecraft profile.", items, prof_500
    BADM "id not hex", "Could not read the Minecraft profile.", items, prof_badid
    BADM "id too long", "Could not read the Minecraft profile.", items, prof_longid
    BADM "no name", "Could not read the Minecraft profile.", items, prof_noname
    BADM "escape in the name", "Could not read the Minecraft profile.", items, prof_oddname

    ; ----- an account that may not play saves nothing, and leaves a saved one alone
    BADM "owns nothing", "This account doesn't own Minecraft: Java Edition.", items_no
    BADM "owns other games", "This account doesn't own Minecraft: Java Edition.", items_other
    BADM "no profile", "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again.", items, prof_404
.macro KEEPS name, message, steps:vararg
    OWNER_SAVED
    SH "cp account-secrets.json before; cp account-secrets.key keybefore"
    CLOCK 90000
    SAVED "\name", s_signin, AST_ERROR, "\message", "", items_cancel, dev_plain, ok, xbl, xsts, login_n, \steps
    SH "cmp -s before account-secrets.json && cmp -s keybefore account-secrets.key"
    cmp w0, #0
    cset x0, eq
    CHECK "the saved account is as it was", #0
    CLOCK 90100
    SAVED "\name, then the saved account", s_start, AST_OWNER, "", "Steve", items, prof
.endm
    KEEPS "another account owns nothing", "This account doesn't own Minecraft: Java Edition.", items_no_n
    KEEPS "another account has no profile", "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again.", items_n, prof_404_n
    KEEPS "another account, no answer", "Could not check which games this account owns.", items_401n

    ; ----- "no" about the saved account is remembered, and asked again each start until it is a yes
    OWNER_SAVED
    CLOCK 90000
    SAVED "sold", s_start, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_no
    SAVED "still not", s_start, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_no
    SAVED "still not, offline", s_start, AST_ERROR, "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "Steve", items_none
    SAVED "bought, no profile", s_start, AST_ERROR, "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again.", "Steve", items, prof_404
    SAVED "bought", s_start, AST_OWNER, "", "Steve", items, prof
    TRUSTED "bought, restart", s_start, "Steve", items_none

    ; ----- asked again behind a trusted start, for the next one
.macro BEHIND name, steps:vararg
    OWNER_SAVED
    CLOCK 80000
    TRUSTED "\name", s_start, "Steve", \steps
.endm
    BEHIND "yes", items, prof
    CLOCK 166399                    ; a day after that yes, less a second
    TRUSTED "that yes counts from its own time", s_start, "Steve", items_none
    CLOCK 166400
    RUN "and no longer", l_ask, s_start, AST_OWNER, "", "Steve"
    BEHIND "no", items_no
    SAVED "no, next start", s_start, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_no
    BEHIND "no, then offline", items_no
    SAVED "no, next start offline", s_start, AST_ERROR, "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "Steve", items_none
    BEHIND "profile gone behind", items, prof_404
    SAVED "profile gone, next start offline", s_start, AST_ERROR, "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "Steve", items_none
.macro CHANGES_NOTHING name, steps:vararg
    BEHIND "\name", \steps
    CLOCK 86413
    TRUSTED "\name, trusted as before", s_start, "Steve", items_none
    CLOCK 86414
    SAVED "\name, not longer than before", s_start, AST_OWNER, "Could not reach the Minecraft services. Check your internet connection.", "Steve", items_none
.endm
    CHANGES_NOTHING "no answer", items_none
    CHANGES_NOTHING "items 500 behind", items_500
    CHANGES_NOTHING "items cut behind", items_cut
    CHANGES_NOTHING "profile 500 behind", items, prof_500
    CHANGES_NOTHING "401, then offline", items_401, ref_none
    BEHIND "new name", items, prof_named
    TRUSTED "new name, next start", s_start, "Steve3", items_none
    BEHIND "another player behind", items, prof_other
    RUN "another player, next start", l_none, s_start, AST_SIGNED_OUT, "Your Microsoft sign-in expired. Sign in again.", "Steve"
    BEHIND "sign-in revoked behind", items_401, ref_dead
    RUN "sign-in revoked, next start", l_none, s_start, AST_SIGNED_OUT, "Your Microsoft sign-in expired. Sign in again.", "Steve"
    BEHIND "401, renewed behind", items_401, ref, xbl, xsts, login_n, items_n, prof_new
    CLOCK 80100
    TRUSTED "renewed, next start", s_start, "Steve2", items_none_n
    BEHIND "401, new refresh token, then offline", items_401, ref, xbl_none
    CLOCK 700000
    SAVED "the new refresh token was kept behind", s_start, AST_OWNER, "", "Steve", ref_q, xbl, xsts, login, items, prof
    BEHIND "a no that can't be saved behind", items_no_nosave
    HAS "account-secrets.json", 0
    OWNER_SAVED
    CLOCK 20
    TRUSTED "a request that hangs", s_hang, "Steve", items_hang
    TRUSTED "after quitting in the middle", s_start, "Steve", items_none
    mov x10, #1
    STORE x10, behind
    SAVED "sign-out while it hangs", s_hang_out, AST_SIGNED_OUT, "", "", items_hang
    STORE xzr, behind
    HAS "account-secrets.json", 0
    HAS "account-secrets.key", 0
    OWNER_SAVED
    CLOCK 20
    mov x10, #1
    STORE x10, behind
    SAVED "sign-out before the answer is saved", s_start, AST_SIGNED_OUT, "", "", items_out
    STORE xzr, behind
    HAS "account-secrets.json", 0

    ; ----- the folder: a new one is private, one that was there keeps its mode
.macro FOLDER name, mode
    bl fresh
    CLOCK 0
    CSTR x0, "mkdir -p build/t_auth/home/data && chmod \mode build/t_auth/home/data"
    bl _system
    mov x10, #0\mode
    STORE x10, dirmode
    RUN "\name", l_owner, s_signin, AST_OWNER, "", "Steve"
    CLOCK 20
    TRUSTED "\name, restart", s_start, "Steve", items, prof
.endm
    FOLDER "shared folder", 755
    FOLDER "group folder", 770
    FOLDER "private folder", 700
    mov x10, #0700
    STORE x10, dirmode
    bl fresh
    CLOCK 0
    RUN "new folder, slash at the end", l_owner, s_signin_slash, AST_OWNER, "", "Steve"

    ; ----- trust: 24 h, while the token needs no renewal, and never by a clock set back
    OWNER_SAVED
    CLOCK 86413
    TRUSTED "a second under a day", s_start, "Steve", items_none
    CLOCK 86414
    RUN "a day", l_ask, s_start, AST_OWNER, "", "Steve"
    CLOCK 86514
    TRUSTED "trusted again", s_start, "Steve", items_none
    CLOCK 86464
    RUN "clock behind the last start", l_ask, s_start, AST_OWNER, "", "Steve"
    CLOCK 86463
    RUN "clock behind the last answer", l_ask, s_start, AST_OWNER, "", "Steve"
    CLOCK 86470
    TRUSTED "the new answer counts from the new time", s_start, "Steve", items_none
    CLOCK 86600
    TRUSTED "trusted", s_start, "Steve", items_none
    CLOCK 86500
    SAVED "clock back, now it says no", s_start, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_no
    SAVED "and that stays, offline", s_start, AST_ERROR, "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "Steve", items_none
    OWNER_SAVED l_owner10000
    CLOCK 6413                      ; 14 + 10000 - 3601
    TRUSTED "token still long enough", s_start, "Steve", items_none
    CLOCK 6414
    SAVED "token due", s_start, AST_OWNER, "", "Steve2", ref, xbl, xsts, login_n, items_n, prof_new
    CLOCK 6500
    TRUSTED "new name kept", s_start, "Steve2", items_none_n
    CLOCK 611214
    SAVED "the new refresh token was kept", s_start, AST_OWNER, "", "Steve", ref_q, xbl, xsts, login, items, prof

    ; ----- saved account, no answer: the last one stands
.macro NOANSWER name, message, steps:vararg
    OWNER_SAVED l_owner10000
    CLOCK 90000
    SAVED "\name", s_start, AST_OWNER, "\message", "Steve", \steps
.endm
    NOANSWER "offline", "Could not reach Microsoft. Check your internet connection.", ref_none
    NOANSWER "Microsoft busy", "Microsoft sign-in failed.", ref_busy
    NOANSWER "app refused", "Microsoft refused this game's app registration (client ID).", ref_client
    NOANSWER "Xbox Live offline", "Could not reach Xbox Live. Check your internet connection.", ref, xbl_none
    SAVED "rotated token kept after that", s_start, AST_OWNER, "", "Steve", ref_q, xbl, xsts, login, items, prof
    NOANSWER "Minecraft offline", "Could not reach the Minecraft services. Check your internet connection.", ref, xbl, xsts, login_none, withx_none
    NOANSWER "items broken", "Could not check which games this account owns.", ref, xbl, xsts, login, items_500
    NOANSWER "profile broken", "Could not read the Minecraft profile.", ref, xbl, xsts, login, items, prof_500
    NOANSWER "refused after a renewal", "Could not check which games this account owns.", ref, xbl, xsts, login_n, items_401n
    NOANSWER "profile unreadable", "Could not read the Minecraft profile.", ref, xbl, xsts, login_n, items_n, prof_n

    ; ----- 401 before its time: renew once
    OWNER_SAVED
    CLOCK 90000
    SAVED "items 401, renewed", s_start, AST_OWNER, "", "Steve2", items_401, ref, xbl, xsts, login_n, items_n, prof_new
    OWNER_SAVED
    CLOCK 90000
    SAVED "profile 401, renewed", s_start, AST_OWNER, "", "Steve2", items, prof_401, ref, xbl, xsts, login_n, items_n, prof_new
    OWNER_SAVED
    CLOCK 90000
    SAVED "401 twice", s_start, AST_OWNER, "Could not check which games this account owns.", "Steve", items_401, ref, xbl, xsts, login_n, items_401n
    OWNER_SAVED
    CLOCK 90000
    SAVED "renewed, then no", s_start, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_401, ref, xbl, xsts, login_n, items_no_n

    ; ----- saved account that needs a new sign-in
    OWNER_SAVED l_owner10000
    CLOCK 90000
    SAVED "invalid_grant", s_start, AST_SIGNED_OUT, "Your Microsoft sign-in expired. Sign in again.", "Steve", ref_dead
    RUN "remembered", l_none, s_start, AST_SIGNED_OUT, "Your Microsoft sign-in expired. Sign in again.", "Steve"
    CLOCK 0
    RUN "signed in again", l_owner, s_signin, AST_OWNER, "", "Steve"
    OWNER_SAVED
    CLOCK 90000
    SAVED "another player", s_start, AST_SIGNED_OUT, "The Microsoft account now has another Minecraft profile. Sign in again.", "Steve", items, prof_other
    RUN "another player remembered", l_none, s_start, AST_SIGNED_OUT, "Your Microsoft sign-in expired. Sign in again.", "Steve"
    OWNER_SAVED
    CLOCK 90000
    SAVED "profile gone", s_start, AST_ERROR, "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again.", "Steve", items, prof_404
    SAVED "profile gone, offline", s_start, AST_ERROR, "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "Steve", items_none

    ; ----- cancel and sign-out
.macro CANCEL name, script, message, steps:vararg
    bl fresh
    CLOCK 0
    SAVED "\name", \script, AST_SIGNED_OUT, "\message", "", \steps
    HAS "account-secrets.json", 0
.endm
    CANCEL "cancel at a poll", s_signin, "Sign-in cancelled.", dev, pend_cancel
    CANCEL "cancel while waiting", s_signin, "Sign-in cancelled.", dev, pend_nap
    CANCEL "cancel with tokens under way", s_signin, "Sign-in cancelled.", dev, ok_cancel
    CANCEL "cancel at Xbox Live", s_signin, "Sign-in cancelled.", dev, ok, xbl_cancel
    CANCEL "cancel at the last answer", s_signin, "Sign-in cancelled.", dev, ok, xbl, xsts, login, items, prof_cancel
    CANCEL "sign-out at the last answer", s_signin, "", dev, ok, xbl, xsts, login, items, prof_out
    CANCEL "cancel clears an error", s_clear, "", dev_none
    CANCEL "sign-out during the save", s_sync_out, "", dev, pend7, ok, xbl, xsts, login, items, prof
    HAS "account-secrets.key", 0
    bl fresh
    CLOCK 0
    RUN "cancel during the save is too late", l_owner, s_sync_cancel, AST_OWNER, "", "Steve"
    bl fresh
    CLOCK 0
    SAVED "cancel, then sign in", s_again_after_cancel, AST_OWNER, "", "Steve", dev, pend_cancel, dev, ok, xbl, xsts, login, items, prof
    OWNER_SAVED l_owner10000
    CLOCK 90000
    SAVED "cancel during the check", s_start, AST_SIGNED_OUT, "Sign-in cancelled.", "", Lref_cancel
    SAVED "the account and its new token stay", s_start, AST_OWNER, "", "Steve", ref_q, xbl, xsts, login, items, prof
    OWNER_SAVED l_owner10000
    CLOCK 90000
    SAVED "sign-out during the check", s_start, AST_SIGNED_OUT, "", "", ref_out
    HAS "account-secrets.json", 0
    OWNER_SAVED
    CLOCK 20
    mov x10, #1
    STORE x10, behind
    SAVED "sign-out", s_sign_out, AST_SIGNED_OUT, "", "", items_none
    STORE xzr, behind
    HAS "account-secrets.json", 0
    HAS "account-secrets.key", 0
    RUN "after the sign-out", l_none, s_start, AST_SIGNED_OUT, ""

    ; ----- saves that fail
    bl fresh
    CLOCK 0
    RUN "owner, not saved", l_owner, s_signin_nosave, AST_OWNER, "Your sign-in couldn't be saved. You may have to sign in again next time.", "Steve"
    HAS "account-secrets.json", 0
    OWNER_SAVED
    CLOCK 100
    RUN "trust that can't be noted", l_ask, s_start_nosave, AST_OWNER, "Your sign-in couldn't be saved. You may have to sign in again next time.", "Steve"
    CLOCK 90000
    SAVED "a no that can't be saved", s_start_nosave, AST_ERROR, "This account doesn't own Minecraft: Java Edition.", "Steve", items_no
    HAS "account-secrets.json", 0

    ; ----- long tokens
    ADR x0, bigreply
    MOV32 x1, 60000
    mov x2, #8000
    bl big_reply
    ADR x0, hugereply
    MOV32 x1, 65536
    mov x2, #80
    bl big_reply
    ADR x0, bigbody
    CSTR x1, "grant_type=refresh_token&client_id=0123abcd-0000-4000-8000-0000000000AA&refresh_token=SECRET"
    bl _stpcpy
    mov w1, #'r'
    MOV32 x2, 7994
    add x19, x0, x2
    bl _memset
    mov x0, x19
    CSTR x1, "&scope=XboxLive.signin%20offline_access"
    bl _strcpy
.macro PATCH to, from
    ADR x0, \to
    ADR x1, \from
    mov x2, #80
    bl _memcpy
.endm
    PATCH w_ok_big, ok_big
    ADR x9, w_ok_big
    ADR x10, bigreply
    str x10, [x9, #SP_REPLY]
    PATCH w_ok_huge, ok_huge
    ADR x9, w_ok_huge
    ADR x10, hugereply
    str x10, [x9, #SP_REPLY]
    PATCH w_ref_big, ref_big
    ADR x9, w_ref_big
    ADR x10, bigbody
    str x10, [x9, #SP_BODY]
    PATCH w_xbl_big, xbl_big
    ADR x9, w_xbl_big
    str xzr, [x9, #SP_BODY]
    bl fresh
    CLOCK 0
    BAD "token too long", "Microsoft sign-in failed.", dev_plain, w_ok_huge
    SAVED "long tokens", s_signin, AST_OWNER, "", "Steve", dev_plain, w_ok_big, w_xbl_big, xsts, login, items, prof
    CLOCK 700000
    SAVED "long tokens come back whole", s_start, AST_OWNER, "Could not reach Microsoft. Check your internet connection.", "Steve", w_ref_big

    ; ----- damaged files: signed out, and a new sign-in repairs them
.macro DAMAGED name, command
    OWNER_SAVED
    CLOCK 20
    SH "\command"
    RUN "\name", l_none, s_start, AST_SIGNED_OUT, "The saved sign-in can't be read. Sign in again."
    CLOCK 0
    RUN "\name, repaired", l_owner, s_signin, AST_OWNER, "", "Steve"
.endm
    DAMAGED "plain JSON", "echo '{\\\"owns\\\":true,\\\"name\\\":\\\"Steve\\\"}' > account-secrets.json"
    DAMAGED "empty file", ": > account-secrets.json"
    DAMAGED "too large", "dd if=/dev/zero bs=1000 count=300 >> account-secrets.json"
    DAMAGED "a pipe", "rm account-secrets.json; mkfifo account-secrets.json"
    DAMAGED "a link", "mv account-secrets.json real; ln -s real account-secrets.json"
    DAMAGED "no key", "rm account-secrets.key"
    DAMAGED "short key", "head -c 31 account-secrets.key > k; mv k account-secrets.key"
    DAMAGED "long key", "echo >> account-secrets.key"
    DAMAGED "another key", "head -c 32 /dev/zero > account-secrets.key"
    DAMAGED "not readable", "chmod 000 account-secrets.json"
    OWNER_SAVED
    SH "cp account-secrets.json a; echo junk > account-secrets.json.tmp"
    CLOCK 21
    TRUSTED "left-over temporary", s_start, "Steve", items_none
    SH "! cmp -s a account-secrets.json && ! cmp -s -n 20 a account-secrets.json"
    cmp w0, #0
    cset x0, eq
    CHECK "new nonce for every save", #0
    SH "rm -f account-secrets.json; mkdir account-secrets.json"
    RUN "a folder", l_none, s_start, AST_SIGNED_OUT, "The saved sign-in can't be read. Sign in again."

    ; every byte changed, and every shorter length
    OWNER_SAVED
    CLOCK 20
    FILE x0, "account-secrets.json"
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp, #16]
    cmp x21, #100
    cset x0, hi
    CHECK "a file to damage", x21
    mov x22, #0
1:  ldrb w9, [x20, x22]
    eor w9, w9, #1
    strb w9, [x20, x22]
    FILE x0, "account-secrets.json"
    mov x1, x20
    mov x2, x21
    bl _rt_write_file
    FILE x0, "account-secrets.json"
    mov w1, #0600
    bl _chmod
    ldrb w9, [x20, x22]
    eor w9, w9, #1
    strb w9, [x20, x22]
    RUN "one bit changed", l_none, s_start, AST_SIGNED_OUT, "The saved sign-in can't be read. Sign in again."
    FILE x0, "account-secrets.json"
    mov x1, x20
    mov x2, x22
    bl _rt_write_file
    FILE x0, "account-secrets.json"
    mov w1, #0600
    bl _chmod
    RUN "cut file", l_none, s_start, AST_SIGNED_OUT, "The saved sign-in can't be read. Sign in again."
    add x22, x22, #1
    cmp x22, x21
    b.lo 1b
    FILE x0, "account-secrets.json"
    mov x1, x20
    mov x2, x21
    bl _rt_write_file
    FILE x0, "account-secrets.json"
    mov w1, #0600
    bl _chmod
    TRUSTED "the untouched file", s_start, "Steve", items_none
    bl fresh
    CSTR x0, "auth"
    bl _t_done
    LEAVE

    POLL Ldeclined1, 400, "{\"error\":\"authorization_declined\"}", 1
    POLL Ldeclined12, 400, "{\"error\":\"authorization_declined\"}", 12
    POLL Ldeclined60, 400, "{\"error\":\"authorization_declined\"}", 60
    REFRESH Lref_cancel, "SECRETr%20%2B%2F%3D%26%25%22%5C", 200, "{\"access_token\":\"SECRETa\",\"refresh_token\":\"SECRETq\"}", h_cancel

.else
; =================================== Against the mock ==============================================
.zerofill __DATA,__bss,hr,24,3
.zerofill __DATA,__bss,self,8,3
.zerofill __DATA,__bss,port,8,3
.text

; mock(x0 method, x1 path, x2 body or NULL) -> x0 the answer's text
mock:
    ENTER 144
    mov x19, x0
    mov x20, x2
    adrp x9, port@PAGE
    ldr x9, [x9, port@PAGEOFF]
    stp x9, x1, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "http://127.0.0.1:%ld%s"
    bl _snprintf
    mov x5, #0
    cbz x20, 1f
    mov x0, x20
    bl _strlen
    mov x5, x0
1:  mov x0, x19
    add x1, sp, #16
    mov x2, #0
    cbz x20, 2f
    CSTR x2, "text/plain"
2:  mov x3, #0
    mov x4, x20
    ADR x6, hr
    bl _http_send
    ADR x9, hr
    ldr w10, [x9]
    cmp w0, #0
    mov w11, #200
    ccmp w10, w11, #0, eq
    cset x0, eq
    CHECK "the mock answers", x10
    ADR x9, hr
    ldr x0, [x9, #8]
    LEAVE

; start_mock(x0 command)
start_mock:
    ENTER 256
    CSTR x1, "r"
    bl _popen
    mov x19, x0
1:  mov x0, sp
    mov w1, #256
    mov x2, x19
    bl _fgets
    cbz x0, 8f
    mov x0, sp
    CSTR x1, "ready"
    mov x2, #5
    bl _strncmp
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "port "
    mov x2, #5
    bl _strncmp
    cbnz w0, 1b
    add x0, sp, #5
    bl _atoi
    sxtw x0, w0
    adrp x9, port@PAGE
    str x0, [x9, port@PAGEOFF]
    add x0, sp, #5
    mov w1, #'\n'
    bl _strchr
    cbz x0, 2f
    strb wzr, [x0]
2:  CSTR x0, "MCASM_TEST_AUTH_PORT"
    add x1, sp, #5
    mov w2, #1
    bl _setenv
    b 1b
8:  mov x0, #0
    CHECK "the mock starts", #0
9:  LEAVE

; chain(x0 scenario or NULL, x1 "start" or "signin", x2 state digit, x3 message, x4 name)
chain:
    ENTER 80
    mov x19, x0
    mov x20, x1
    adrp x9, self@PAGE
    ldr x9, [x9, self@PAGEOFF]
    stp x9, x1, [sp]
    stp x2, x3, [sp, #16]
    stp x4, xzr, [sp, #32]
    cbz x19, 1f
    mov x2, x19
    CSTR x0, "POST"
    CSTR x1, "/mock/scenario"
    bl mock
1:  mov x0, #0
    bl _fflush
    bl __NSGetEnviron
    ldr x5, [x0]
    add x0, sp, #48
    ldr x1, [sp]
    mov x2, #0
    mov x3, #0
    mov x4, sp
    bl _posix_spawn
    cmp w0, #0
    cset x0, eq
    CHECK "spawn", #0
    ldr w0, [sp, #48]
    add x1, sp, #56
    mov w2, #0
    bl _waitpid
    ldr w21, [sp, #56]
    cbz w21, 2f
    mov x0, x19
    cbz x0, 3f
    bl _puts
3:  mov x0, #0
    CHECK "   the scenario above", x21
2:  cbz x19, 4f
    CSTR x0, "GET"
    CSTR x1, "/mock/log"
    mov x2, #0
    bl mock
    cbz x0, 4f
    mov x22, x0
    CSTR x1, "\"reason\""
    bl _strstr
    cbz x0, 4f
    mov x0, x22
    bl _puts
    mov x0, #0
    CHECK "the mock accepts every request", #0
4:  LEAVE

.macro CHAIN scenario, script, state, message, who=""
    CSTR x0, "\scenario"
    CSTR x1, "\script"
    CSTR x2, "\state"
    CSTR x3, "\message"
    CSTR x4, "\who"
    bl chain
.endm

FN _main
    ENTER
    ldr x9, [x1]
    adrp x10, self@PAGE
    str x9, [x10, self@PAGEOFF]
    cmp w0, #5
    b.ne 2f
    ; one run, in a process of its own
    mov x20, x1
    mov w0, #60
    bl _alarm
    ldr x9, [x20, #8]
    ldrb w9, [x9, #1]
    cmp w9, #'t'                    ; start
    b.ne 1f
    bl s_start
    b 3f
1:  bl s_signin
3:  bl finish                       ; what is asked behind the start too
    ldr x9, [x20, #16]
    ldrb w0, [x9]
    sub w0, w0, #'0'
    ldp x1, x2, [x20, #24]
    bl judge
    adrp x9, _t_failures@PAGE
    ldr x9, [x9, _t_failures@PAGEOFF]
    cmp x9, #0
    cset w0, ne
    b 9f

2:  CSTR x0, "MCASM_MSA_CLIENT_ID"
    CSTR x1, "0123abcd-0000-4000-8000-0000000000aa"
    mov w2, #1
    bl _setenv
    bl fresh
    ; without a port the test build asks nobody
    CSTR x0, "MCASM_TEST_AUTH_PORT"
    bl _unsetenv
    mov x0, #0
    CSTR x1, "signin"
    CSTR x2, "4"
    CSTR x3, "Could not reach Microsoft. Check your internet connection."
    CSTR x4, ""
    bl chain

    ; a Minecraft token for a day: a restart starts at once, and what the services say then counts next time
    CSTR x0, "exec python3 tools/mock_auth.py --exit-with-parent --interval 1"
    bl start_mock
    CHAIN "owner", "signin", "3", "", "MockPlayer"
    CHAIN "offline", "start", "3", "", "MockPlayer"
    CHAIN "truncated_json", "start", "3", "", "MockPlayer"
    CHAIN "unauthorized", "start", "3", "", "MockPlayer"
    CHAIN "owner", "start", "3", "", "MockPlayer"
    CHAIN "not_owned", "start", "3", "", "MockPlayer"
    CSTR x0, "GET"
    CSTR x1, "/mock/log"
    mov x2, #0
    bl mock
    CSTR x1, "entitlements"
    bl _strstr
    cmp x0, #0
    cset x0, ne
    CHECK "asked behind the start", #0
    CHAIN "offline", "start", "4", "Could not reach the Minecraft services. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "MockPlayer"
    CHAIN "not_owned", "start", "4", "This account doesn't own Minecraft: Java Edition.", "MockPlayer"
    CHAIN "not_owned", "signin", "4", "This account doesn't own Minecraft: Java Edition."
    CHAIN "owner", "start", "3", "", "MockPlayer"
    CSTR x0, "POST"
    CSTR x1, "/mock/stop"
    CSTR x2, ""
    bl mock

    ; a token that is always due: every start goes through the whole chain
    CSTR x0, "exec python3 tools/mock_auth.py --exit-with-parent --interval 1 --token-lifetime 3000"
    bl start_mock
    bl fresh
    CHAIN "owner", "signin", "3", "", "MockPlayer"
    CHAIN "owner", "start", "3", "", "MockPlayer"
    CHAIN "server_errors:1:token", "start", "3", "Microsoft sign-in failed.", "MockPlayer"
    CHAIN "offline", "start", "3", "Could not reach Microsoft. Check your internet connection.", "MockPlayer"
    CHAIN "offline:xsts", "start", "3", "Could not reach Xbox Live. Check your internet connection.", "MockPlayer"
    CHAIN "truncated_json:entitlements", "start", "3", "Could not check which games this account owns.", "MockPlayer"
    CHAIN "launcher_login_fails", "start", "3", "", "MockPlayer"
    CHAIN "unauthorized", "start", "3", "Could not check which games this account owns.", "MockPlayer"
    CHAIN "refresh_revoked", "start", "1", "Your Microsoft sign-in expired. Sign in again.", "MockPlayer"
    CHAIN "refresh_revoked", "signin", "3", "", "MockPlayer"
    CHAIN "not_owned", "start", "4", "This account doesn't own Minecraft: Java Edition.", "MockPlayer"
    CHAIN "offline", "start", "4", "Could not reach Microsoft. Check your internet connection. At the last check this account didn't own Minecraft: Java Edition.", "MockPlayer"
    CHAIN "owner", "start", "3", "", "MockPlayer"
    CHAIN "no_profile", "start", "4", "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again.", "MockPlayer"
    bl fresh
    CHAIN "pending", "signin", "3", "", "MockPlayer"
    bl fresh
    CHAIN "slow_down", "signin", "3", "", "MockPlayer"
    bl fresh
    CHAIN "server_errors:2:token", "signin", "3", "", "MockPlayer"
    bl fresh
    CHAIN "launcher_login_fails", "signin", "3", "", "MockPlayer"
    bl fresh
    CHAIN "declined", "signin", "4", "Sign-in was declined in the browser."
    CHAIN "expired", "signin", "4", "The sign-in code expired. Start again."
    CHAIN "invalid_client", "signin", "4", "Microsoft refused this game's app registration (client ID)."
    CHAIN "no_xbox_profile", "signin", "4", "This Microsoft account has no Xbox profile yet (error 2148916233). Sign in once at xbox.com to create one, then try again."
    CHAIN "country", "signin", "4", "Xbox Live is not available in your country or region (error 2148916235)."
    CHAIN "adult_check", "signin", "4", "This account needs adult verification on xbox.com before it can play (error 2148916236)."
    CHAIN "child", "signin", "4", "This is a child account (error 2148916238): an adult needs to add this account to a Microsoft family in Microsoft family settings (https://account.microsoft.com/family)."
    CHAIN "app_not_approved", "signin", "4", "The Minecraft services refused this game: its app is not approved by Mojang yet."
    CHAIN "rate_limited", "signin", "4", "Too many sign-ins in a short time. Wait a minute and try again."
    CHAIN "offline", "signin", "4", "Could not reach Microsoft. Check your internet connection."
    CHAIN "offline:profile", "signin", "4", "Could not reach the Minecraft services. Check your internet connection."
    CHAIN "truncated_json", "signin", "4", "Microsoft sign-in failed."
    CHAIN "truncated_json:xbox", "signin", "4", "Xbox Live refused the sign-in."
    CHAIN "bedrock_only", "signin", "4", "This account doesn't own Minecraft: Java Edition."
    CHAIN "no_profile", "signin", "4", "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again."
    FILE x0, "account-secrets.json"
    bl exists
    eor w0, w0, #1
    CHECK "failed sign-ins save nothing", #0
    CSTR x0, "POST"
    CSTR x1, "/mock/stop"
    CSTR x2, ""
    bl mock
    bl fresh
    CSTR x0, "auth with http.s and the mock"
    bl _t_done
9:  LEAVE
.endif
