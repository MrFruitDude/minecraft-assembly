; Microsoft sign-in and the ownership answer that lets the game start. The steps and rules are those of
; Horizon's launcher/src/account.rs: device code, Xbox Live, XSTS, Minecraft services, entitlements,
; profile.
;
; One thread of its own does all requests and file work. The rest of the game sees only the AS block,
; copied out under au_lock. Every sign-in, cancel and sign-out raises G_GEN. A run of the thread
; remembers the value it started with and changes the AS block only while that is still the current one,
; so an answer that comes late can never undo a cancel or a sign-out.
;
; Tokens live in memory from malloc for one run and are cleared before they are freed. No token, code
; or server text reaches a message or a log. On disk there is one file, sealed with ChaCha20-Poly1305,
; that holds the tokens together with the ownership answer and its time. Anyone who changes a byte of it
; is signed out.
.include "macros.inc"
.include "contract.inc"

; HR from http.s
.set HR_STATUS, 0
.set HR_BODY, 8
.set HR_LEN, 16

.set RENEW_BEFORE, 3600             ; renew a Minecraft token with less than this left
.set TRUST_TIME, 86400              ; how long an "owns" answer is not asked again
.set MAX_TOKEN, 65536
.set MAX_ITEMS, 1000                ; entitlements looked at
.set FILE_MAX, 262144
.set DIR_CAP, 960
.set PATH_CAP, 1024

; State. The first part belongs to the sign-in thread, the part from G_AS on is guarded by au_lock.
.set G_RUN, 0                       ; u64, G_GEN and G_OUTS when this run started
.set G_RUNOUTS, 8
.set G_ANS, 16                      ; HR, the last answer
.set G_MSACC, 40                    ; Microsoft access token, refresh token, Minecraft token (cstr)
.set G_MSREF, 48
.set G_MCTOK, 56
.set G_MCEXP, 64                    ; u64, unix time the Minecraft token expires
.set G_DEAD, 72                     ; u32, Microsoft said invalid_grant
.set G_CHANGED, 76                  ; u32, the record's tokens are newer than the file
.set RC_REFRESH, 80                 ; the saved account: cstr
.set RC_TOKEN, 88                   ; cstr
.set RC_EXPIRES, 96
.set RC_CHECKED, 104                ; when the services last said whether it owns the game
.set RC_SEEN, 112                   ; latest time the answer was used, to notice a clock set back
.set RC_FLAGS, 120                  ; u32
.set G_QUIET, 124                   ; u32, this run published its result and only checks for the next start
.set RC_UUID, 128                   ; char[40]
.set RC_NAME, 168                   ; char[32]
.set G_PUUID, 200                   ; char[40], the profile just read
.set G_PNAME, 240                   ; char[32]
.set G_WHY, 272                     ; char[256], why the last step failed
.set G_CLIENT, 528                  ; char[40]
.set G_PORT, 568                    ; u64, TEST_ENDPOINTS only
.set G_AS, 576
.set G_GEN, 1088                    ; u64, see above
.set G_OUTS, 1096                   ; u64, sign-outs so far: nothing older may be saved after one
.set G_CMD, 1104                    ; u32, for the thread: 1 check the saved account, 2 sign in
.set G_COMMIT, 1108                 ; u32, a finished sign-in is being saved: too late to cancel
.set G_STARTED, 1112                ; u32
.set G_DIR, 1120                    ; char[DIR_CAP]
.set G_HELD, 1120+DIR_CAP           ; cstr: Minecraft token of the owner who is playing, for servers. NULL otherwise
.set G_HELDUUID, G_HELD+8           ; char[40]
.set G_SIZE, G_HELDUUID+40
.set NAMES, 72                      ; RC_UUID and RC_NAME, G_PUUID and G_PNAME, PL_UUID and PL_NAME

.set F_OWNS, 1
.set F_SIGNIN, 2                    ; only a new sign-in helps

; The sealed file: 8 bytes magic, 12 nonce, then this and the tag
.set PL_VERSION, 0
.set PL_EXPIRES, 8
.set PL_CHECKED, 16
.set PL_SEEN, 24
.set PL_FLAGS, 32
.set PL_RLEN, 36
.set PL_TLEN, 40
.set PL_UUID, 48
.set PL_NAME, 88
.set PL_DATA, 120                   ; refresh token, Minecraft token
.set FH_SIZE, 20

.zerofill __DATA,__bss,au,G_SIZE,4
.globl _auth_profile_fn
.zerofill __DATA,__bss,_auth_profile_fn,8,3     ; fn(const char *json, len) or 0: the services' answer about the
                                                ; profile, id, name, skins and capes; called on the thread of this module
.data
.p2align 3
au_lock:                            ; PTHREAD_MUTEX_INITIALIZER
    .quad 0x32AAABA7
    .space 56
au_files:                           ; held while the saved files are written or removed
    .quad 0x32AAABA7
    .space 56
au_cond:                            ; PTHREAD_COND_INITIALIZER
    .quad 0x3CB0B1BB
    .space 40

; Addresses. The test build talks to 127.0.0.1 at the port in MCASM_TEST_AUTH_PORT and to nothing else.
.macro URL label, host, path
.ifdef TEST_ENDPOINTS
\label: .asciz "\path"
.else
\label: .asciz "\host\path"
.endif
.endm
.section __TEXT,__cstring,cstring_literals
    URL url_device, "https://login.microsoftonline.com", "/consumers/oauth2/v2.0/devicecode"
    URL url_token, "https://login.microsoftonline.com", "/consumers/oauth2/v2.0/token"
    URL url_xbox, "https://user.auth.xboxlive.com", "/user/authenticate"
    URL url_xsts, "https://xsts.auth.xboxlive.com", "/xsts/authorize"
    URL url_launcher, "https://api.minecraftservices.com", "/launcher/login"
    URL url_withxbox, "https://api.minecraftservices.com", "/authentication/login_with_xbox"
    URL url_items, "https://api.minecraftservices.com", "/entitlements/mcstore"
    URL url_profile, "https://api.minecraftservices.com", "/minecraft/profile"
s_link: .asciz "https://www.microsoft.com/link"
s_get:  .asciz "GET"
s_post: .asciz "POST"
s_form: .asciz "application/x-www-form-urlencoded"
s_json: .asciz "application/json"
s_ms:   .asciz "Microsoft"
s_xbl:  .asciz "Xbox Live"
s_mc:   .asciz "the Minecraft services"
s_again: .asciz "Your Microsoft sign-in expired. Sign in again."
s_expired: .asciz "The sign-in code expired. Start again."
s_xrefused: .asciz "Xbox Live refused the sign-in."
s_nocheck: .asciz "Could not check which games this account owns."
s_noprofile: .asciz "Could not read the Minecraft profile."

; OAuth error codes the player gets a message for
.section __TEXT,__const
oauth_codes:
    .asciz "authorization_declined"
    .asciz "Sign-in was declined in the browser."
    .asciz "expired_token"
    .asciz "The sign-in code expired. Start again."
    .asciz "bad_verification_code"
    .asciz "The sign-in code was not recognised. Start again."
    .asciz "invalid_grant"
    .asciz "Your Microsoft sign-in expired. Sign in again."
    .asciz "invalid_client"
    .asciz "Microsoft refused this game's app registration (client ID)."
    .asciz "unauthorized_client"
    .asciz "Microsoft refused this game's app registration (client ID)."
    .byte 0
    .asciz "Microsoft sign-in failed."  ; any other code: the server's text is not shown

; The built-in client ID, one .asciz written by the Makefile into build/gen. A build without that
; folder on its include path stops here, unless it says NO_CLIENT_ID: then only the variable counts.
builtin_client:
.ifdef NO_CLIENT_ID
    .asciz ""
.else
    .include "client_id.inc"
.endif
magic: .ascii "MCASEC1\n"
hexdigits: .ascii "0123456789ABCDEF"
.text

; r = &au + offset
.macro AT r, offset
    ADR \r, au
    add \r, \r, #\offset
.endm
.macro LOCK which=au_lock
    ADR x0, \which
    bl _pthread_mutex_lock
.endm
.macro UNLOCK which=au_lock
    ADR x0, \which
    bl _pthread_mutex_unlock
.endm
.macro WHY text
    CSTR x0, "\text"
    bl set_why
.endm

; ----- Memory ------------------------------------------------------------------------------------

; wipe(p, len): clears memory in a way that is never skipped
wipe:
    cbz x0, 1f
    cbz x1, 1f
    mov x3, x1
    mov w2, #0
    b _memset_s
1:  ret

; zap(cstr or NULL): clears and frees
zap:
    cbz x0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    bl wipe
    ldr x0, [sp, #16]
    bl _free
    ldp x29, x30, [sp], #32
1:  ret

; drop_answer(): clears and frees the last answer
drop_answer:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    ldp x0, x1, [x19, #G_ANS+HR_BODY]
    bl wipe
    ldr x0, [x19, #G_ANS+HR_BODY]
    bl _free
    stp xzr, xzr, [x19, #G_ANS+HR_BODY]
    str wzr, [x19, #G_ANS+HR_STATUS]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; forget(): clears every secret of this run
forget:
    ENTER
    ADR x19, au
    bl drop_answer
    ldr x0, [x19, #G_MSACC]
    bl zap
    ldr x0, [x19, #G_MSREF]
    bl zap
    ldr x0, [x19, #G_MCTOK]
    bl zap
    ldr x0, [x19, #RC_REFRESH]
    bl zap
    ldr x0, [x19, #RC_TOKEN]
    bl zap
    add x0, x19, #G_MSACC
    mov x1, #G_WHY - G_MSACC        ; tokens, record, profile
    bl wipe
    LEAVE

; ----- The shared state --------------------------------------------------------------------------

; set_why(cstr)
set_why:
    mov x1, x0
    AT x0, G_WHY
    mov x2, #256
    b _strlcpy

; put_state(w0 AST_*, w1 phase, x2 message or NULL): keeps the name. au_lock is held.
put_state:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x2
    AT x19, G_AS
    stp w0, w1, [x19, #AS_STATE]
    str xzr, [x19, #AS_EXPIRES]
    add x0, x19, #AS_CODE
    mov x1, #AS_SIZE - AS_CODE
    bl _bzero
    cbz x20, 1f
    add x0, x19, #AS_MESSAGE
    mov x1, x20
    mov x2, #256
    bl _strlcpy
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; hold(): the record's player is the one who plays. au_lock is held.
hold:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    bl unhold
    ldr x0, [x19, #RC_TOKEN]
    cbz x0, 1f
    bl _strdup
    str x0, [x19, #G_HELD]
1:  add x0, x19, #G_HELDUUID
    add x1, x19, #RC_UUID
    mov x2, #40
    bl _strlcpy
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; unhold(): nobody plays with an account. au_lock is held.
unhold:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    ldr x0, [x19, #G_HELD]
    bl zap
    str xzr, [x19, #G_HELD]
    strb wzr, [x19, #G_HELDUUID]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; stale() -> w0 = 1 once the player cancelled, signed out or started again since this run began
stale:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    LOCK
    ADR x9, au
    ldr x10, [x9, #G_GEN]
    ldr x11, [x9, #G_RUN]
    cmp x10, x11
    cset w19, ne
    UNLOCK
    mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; publish(w0 AST_*, x1 message or NULL): shows this state and the record's name. In a quiet run nothing shows, but an
; owner's token that was renewed meanwhile is the one for servers from now on.
publish:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w20, w0
    mov x21, x1
    ADR x19, au
    LOCK
    ldr x10, [x19, #G_GEN]
    ldr x11, [x19, #G_RUN]
    cmp x10, x11
    b.ne 1f
    ldr w9, [x19, #G_QUIET]
    cbz w9, 2f
    cmp w20, #AST_OWNER
    b.ne 1f
    bl hold
    b 1f
2:  bl unhold
    cmp w20, #AST_OWNER
    b.ne 3f
    bl hold
3:  str wzr, [x19, #G_COMMIT]
    mov w0, w20
    mov w1, #0
    mov x2, x21
    bl put_state
    add x0, x19, #G_AS+AS_NAME
    add x1, x19, #RC_NAME
    mov x2, #32
    bl _strlcpy
1:  UNLOCK
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; phase(w0): not in a quiet run
phase:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
    LOCK
    ADR x9, au
    ldr w10, [x9, #G_QUIET]
    cbnz w10, 1f
    ldr x10, [x9, #G_GEN]
    ldr x11, [x9, #G_RUN]
    cmp x10, x11
    b.ne 1f
    str w19, [x9, #G_AS+AS_PHASE]
1:  UNLOCK
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; show_code(x0 code, x1 address, x2 unix time it expires)
show_code:
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    ADR x19, au
    LOCK
    ldr x10, [x19, #G_GEN]
    ldr x11, [x19, #G_RUN]
    cmp x10, x11
    b.ne 1f
    mov w0, #AST_CODE
    mov w1, #2
    mov x2, #0
    bl put_state
    str x22, [x19, #G_AS+AS_EXPIRES]
    add x0, x19, #G_AS+AS_CODE
    mov x1, x20
    mov x2, #32
    bl _strlcpy
    add x0, x19, #G_AS+AS_URI
    mov x1, x21
    mov x2, #176
    bl _strlcpy
1:  UNLOCK
    LEAVE

; hide_code(): the code did its job
hide_code:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LOCK
    ADR x9, au
    ldr x10, [x9, #G_GEN]
    ldr x11, [x9, #G_RUN]
    cmp x10, x11
    b.ne 1f
    mov w0, #AST_WORKING
    mov w1, #3
    mov x2, #0
    bl put_state
1:  UNLOCK
    ldp x29, x30, [sp], #16
    ret

; begin_commit() -> w0 = 1, and from here a cancel comes too late, or 0 when it already came
begin_commit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    LOCK
    ADR x9, au
    ldr x10, [x9, #G_GEN]
    ldr x11, [x9, #G_RUN]
    cmp x10, x11
    cset w19, eq
    b.ne 1f
    str w19, [x9, #G_COMMIT]
    mov w10, #7
    str w10, [x9, #G_AS+AS_PHASE]
1:  UNLOCK
    mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ----- Called by the game --------------------------------------------------------------------------

; _auth_start(cstr data_dir): starts the sign-in thread, which first looks at the saved account
FN _auth_start
    ENTER 80
    mov x20, x0
    ADR x19, au
    LOCK
    ldr w21, [x19, #G_STARTED]
    mov w9, #1
    str w9, [x19, #G_STARTED]
    UNLOCK
    cbnz w21, 9f
    add x0, x19, #G_DIR
    mov x1, x20
    mov x2, #DIR_CAP
    bl _strlcpy
    cmp x0, #DIR_CAP
    b.lo 1f
    strb wzr, [x19, #G_DIR]         ; too long to use: nothing gets loaded or saved
1:
.ifdef TEST_ENDPOINTS
    CSTR x0, "MCASM_TEST_AUTH_PORT"
    bl _getenv
    cbz x0, 2f
    bl _atoi
    sxtw x0, w0
    cmp x0, #1
    b.lt 2f
    lsr x9, x0, #16
    cbnz x9, 2f
    str x0, [x19, #G_PORT]
2:
.endif
    CSTR x0, "MCASM_MSA_CLIENT_ID"
    bl _getenv
    cbnz x0, 3f
    ADR x0, builtin_client
3:  bl take_client_id
    cbnz w0, 5f
    LOCK
    mov w0, #AST_NOT_CONFIGURED
    mov w1, #0
    CSTR x2, "This build has no Microsoft sign-in (client ID), so the game can't start."
    bl put_state
    UNLOCK
    b 9f
5:  LOCK
    mov w9, #1
    str w9, [x19, #G_CMD]
    str w9, [x19, #G_AS+AS_PHASE]
    UNLOCK
    mov x0, sp
    mov x1, #0
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbnz w0, 6f
    ldr x0, [sp]
    bl _pthread_detach
    b 9f
6:  LOCK
    mov w0, #AST_NOT_CONFIGURED     ; no thread will ever answer a sign-in
    mov w1, #0
    CSTR x2, "The sign-in could not start. Restart the game."
    bl put_state
    UNLOCK
9:  LEAVE

; take_client_id(cstr) -> w0 = 1 if it is a GUID, spaces around it aside. Keeps it in G_CLIENT.
take_client_id:
    AT x9, G_CLIENT
1:  ldrb w2, [x0], #1
    cbz w2, 8f
    cmp w2, #' '
    b.ls 1b
    sub x0, x0, #1
    mov x3, #0
2:  ldrb w2, [x0, x3]
    cmp x3, #8                      ; dashes at 8, 13, 18, 23
    b.eq 3f
    cmp x3, #13
    b.eq 3f
    cmp x3, #18
    b.eq 3f
    cmp x3, #23
    b.eq 3f
    sub w4, w2, #'0'
    cmp w4, #10
    b.lo 4f
    orr w4, w2, #0x20
    sub w4, w4, #'a'
    cmp w4, #6
    b.hs 8f
    b 4f
3:  cmp w2, #'-'
    b.ne 8f
4:  strb w2, [x9, x3]
    add x3, x3, #1
    cmp x3, #36
    b.ne 2b
    strb wzr, [x9, x3]
5:  ldrb w2, [x0, x3]
    add x3, x3, #1
    cbz w2, 6f
    cmp w2, #' '
    b.ls 5b
8:  strb wzr, [x9]
    mov w0, #0
    ret
6:  mov w0, #1
    ret

; _auth_state(AS *out)
FN _auth_state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    LOCK
    ldr x0, [sp, #16]
    AT x1, G_AS
    mov x2, #AS_SIZE
    bl _memcpy
    UNLOCK
    ldp x29, x30, [sp], #32
    ret

; _auth_is_owner() -> 1 only while the state is AST_OWNER
FN _auth_is_owner
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    LOCK
    AT x9, G_AS
    ldr w9, [x9, #AS_STATE]
    cmp w9, #AST_OWNER
    cset w19, eq
    UNLOCK
    mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _auth_uuid(u8 out[16]) -> 1 and the owner's UUID, big-endian. 0, and nothing written, when nobody is signed in or
; the services sent something else than 32 hex digits.
FN _auth_uuid
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    stp xzr, xzr, [sp, #32]
    mov w19, #0
    LOCK
    AT x9, G_AS
    ldr w9, [x9, #AS_STATE]
    cmp w9, #AST_OWNER
    b.ne 9f
    AT x10, G_HELDUUID
    add x11, sp, #32
    mov x12, #0                     ; digits so far
1:  ldrb w13, [x10], #1
    cbz w13, 2f
    cmp w13, #'-'
    b.eq 1b
    sub w14, w13, #'0'
    cmp w14, #10
    b.lo 3f
    orr w13, w13, #0x20
    sub w14, w13, #'a'
    cmp w14, #6
    b.hs 9f
    add w14, w14, #10
3:  cmp x12, #32
    b.hs 9f
    lsr x15, x12, #1
    ldrb w16, [x11, x15]
    orr w16, w14, w16, lsl #4
    strb w16, [x11, x15]
    add x12, x12, #1
    b 1b
2:  cmp x12, #32
    b.ne 9f
    ldp x9, x10, [x11]
    stp x9, x10, [x20]
    mov w19, #1
9:  UNLOCK
    mov w0, w19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _auth_join(char uuid[40]) -> x0 = a copy of the owner's Minecraft token, and the UUID as text; NULL when nobody is
; signed in. For joining a server only. Give it back to _auth_join_done at once.
FN _auth_join
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    strb wzr, [x20]
    mov x19, #0
    LOCK
    AT x9, G_AS
    ldr w9, [x9, #AS_STATE]
    cmp w9, #AST_OWNER
    b.ne 9f
    AT x9, G_HELD
    ldr x0, [x9]
    cbz x0, 9f
    bl _strdup
    mov x19, x0
    cbz x0, 9f
    mov x0, x20
    AT x1, G_HELDUUID
    mov x2, #40
    bl _strlcpy
9:  UNLOCK
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _auth_join_done(token from _auth_join or NULL): clears and frees it
FN _auth_join_done
    b zap

; _auth_sign_in(): asks for a new code. Only from AST_SIGNED_OUT and AST_ERROR, otherwise nothing.
FN _auth_sign_in
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    LOCK
    ldr w9, [x19, #G_AS+AS_STATE]
    cmp w9, #AST_SIGNED_OUT
    b.eq 1f
    cmp w9, #AST_ERROR
    b.ne 2f
1:  ldr x9, [x19, #G_GEN]
    add x9, x9, #1
    str x9, [x19, #G_GEN]
    mov w9, #2
    str w9, [x19, #G_CMD]
    mov w0, #AST_WORKING
    mov w1, #2
    mov x2, #0
    bl put_state
    strb wzr, [x19, #G_AS+AS_NAME]
    ADR x0, au_cond
    bl _pthread_cond_signal
2:  UNLOCK
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _auth_cancel(): stops a sign-in or a check of the saved account, which stays saved. Clears an error.
; Does nothing for an owner, or once a finished sign-in is being saved.
FN _auth_cancel
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, au
    mov w20, #0
    LOCK
    ldr w9, [x19, #G_STARTED]
    cbz w9, 3f
    ldr w9, [x19, #G_COMMIT]
    cbnz w9, 3f
    ldr w9, [x19, #G_AS+AS_STATE]
    mov x2, #0
    cmp w9, #AST_ERROR
    b.eq 2f
    cmp w9, #AST_WORKING
    b.eq 1f
    cmp w9, #AST_CODE
    b.ne 3f
1:  mov w20, #1
    str wzr, [x19, #G_CMD]
    ldr x9, [x19, #G_GEN]
    add x9, x9, #1
    str x9, [x19, #G_GEN]
    CSTR x2, "Sign-in cancelled."
2:  mov w0, #AST_SIGNED_OUT
    mov w1, #0
    bl put_state
3:  UNLOCK
    cbz w20, 4f
    bl _http_cancel_all             ; the thread need not wait out a slow answer
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _auth_sign_out(): forgets the account here and on disk, whatever is going on
FN _auth_sign_out
    ENTER PATH_CAP
    ADR x19, au
    LOCK
    ldr x9, [x19, #G_GEN]
    add x9, x9, #1
    str x9, [x19, #G_GEN]
    ldr x9, [x19, #G_OUTS]
    add x9, x9, #1
    str x9, [x19, #G_OUTS]
    str wzr, [x19, #G_CMD]
    str wzr, [x19, #G_COMMIT]
    ldr w20, [x19, #G_STARTED]
    ldr w9, [x19, #G_AS+AS_STATE]
    cbz w20, 1f
    cmp w9, #AST_NOT_CONFIGURED
    b.eq 1f
    mov w0, #AST_SIGNED_OUT
    mov w1, #0
    mov x2, #0
    bl put_state
    strb wzr, [x19, #G_AS+AS_NAME]
    bl unhold
1:  UNLOCK
    cbz w20, 2f
    bl _http_cancel_all
    LOCK au_files                   ; a save that is under way ends first, then its file goes
    bl remove_secrets
    mov x0, sp
    CSTR x1, "account-secrets.key"
    bl path
    cbz x0, 3f
    bl _unlink
3:  UNLOCK au_files
2:  LEAVE

; ----- The thread ----------------------------------------------------------------------------------

worker:
    ENTER
    ADR x19, au
1:  LOCK
2:  ldr w20, [x19, #G_CMD]
    cbnz w20, 3f
    ADR x0, au_cond
    ADR x1, au_lock
    bl _pthread_cond_wait
    b 2b
3:  str wzr, [x19, #G_CMD]
    ldr x9, [x19, #G_GEN]
    ldr x10, [x19, #G_OUTS]
    stp x9, x10, [x19, #G_RUN]
    UNLOCK
    str xzr, [x19, #G_DEAD]         ; and G_CHANGED
    cmp w20, #1
    b.ne 4f
    bl check_saved
    b 5f
4:  bl sign_in
5:  bl forget
    b 1b

; check_saved(): what the saved account says about playing. A recent "owns" is taken as it is: the game
; starts, and the services are asked behind its back for the next start. Else they are asked first, and
; only when they do not answer the last answer stands.
check_saved:
    ENTER 256
    ADR x19, au
    bl load_record
    cmp w0, #0
    b.gt 1f
    mov x1, #0
    b.eq Lsignedout
    CSTR x1, "The saved sign-in can't be read. Sign in again."
    b Lsignedout
1:  ldr w22, [x19, #RC_FLAGS]
    ADR x1, s_again
    tbnz w22, #1, Lsignedout        ; F_SIGNIN
    mov x0, #0
    bl _time
    mov x20, x0
    mov w21, #0                     ; renewed already
    ldr x9, [x19, #RC_EXPIRES]
    add x10, x20, #RENEW_BEFORE
    cmp x9, x10
    b.ls Lrenew
    ; A clock behind the last use was set back. Then the age of the answer means nothing.
    tbz w22, #0, Lask
    ldp x10, x11, [x19, #RC_CHECKED]
    cmp x20, x11
    b.lo Lask
    subs x10, x20, x10
    b.lo Lask
    MOV32 x11, TRUST_TIME
    cmp x10, x11
    b.hs Lask
    str x20, [x19, #RC_SEEN]
    bl save_record
    tbnz w0, #31, Lask              ; not noted, so not trusted
    mov w0, #AST_OWNER
    mov x1, #0
    bl publish
    ; From here on nothing shows. What follows only changes the saved record.
    mov w9, #1
    str w9, [x19, #G_QUIET]
    b Lask
Lrenew:
    mov w21, #1
    bl renew
    cbz w0, Lnoanswer
Lask:
    ldr x0, [x19, #RC_TOKEN]
    bl verdict
    cmp w0, #-1
    b.lt Lnoanswer
    b.gt 2f
    cbz w21, Lrenew                 ; the token was refused before its time
    b Lnoanswer
2:  mov w20, w0
    mov x0, #0
    bl _time
    mov x23, x0
    cmp w20, #2
    b.ne 4f
    ; It owns the game. Is it still the same player?
    add x0, x19, #RC_UUID
    add x1, x19, #G_PUUID
    bl _strcmp
    cbz w0, 3f
    orr w22, w22, #F_SIGNIN
    str w22, [x19, #RC_FLAGS]
    bl save_record
    CSTR x1, "The Microsoft account now has another Minecraft profile. Sign in again."
    b Lsignedout
3:  bl keep_profile
    mov w9, #F_OWNS
    str w9, [x19, #RC_FLAGS]
    stp x23, x23, [x19, #RC_CHECKED]
    bl save_record
    mov x1, #0
    tbz w0, #31, 5f
    CSTR x1, "Your sign-in couldn't be saved. You may have to sign in again next time."
5:  mov w0, #AST_OWNER
    bl publish
    b Lcheckdone
    ; The services said no
4:  str wzr, [x19, #RC_FLAGS]
    stp x23, x23, [x19, #RC_CHECKED]
    bl save_record
    mov w0, #AST_ERROR
    add x1, x19, #G_WHY
    bl publish
    b Lcheckdone
Lnoanswer:
    ldr w9, [x19, #G_DEAD]
    cbz w9, 6f
    orr w22, w22, #F_SIGNIN
    str w22, [x19, #RC_FLAGS]
    bl save_record
    ADR x1, s_again
    b Lsignedout
6:  ldr w9, [x19, #G_CHANGED]       ; Microsoft may have replaced its token before a later step failed
    cbz w9, 7f
    bl save_record
7:  add x1, x19, #G_WHY
    mov w0, #AST_OWNER
    tbnz w22, #0, 8f
    str x1, [sp]
    add x0, sp, #16
    mov x1, #240
    CSTR x2, "%s At the last check this account didn't own Minecraft: Java Edition."
    bl _snprintf
    add x1, sp, #16
    mov w0, #AST_ERROR
8:  bl publish
    b Lcheckdone
Lsignedout:
    mov w0, #AST_SIGNED_OUT
    bl publish
Lcheckdone:
    LEAVE

; keep_profile(): the profile just read becomes the record's
keep_profile:
    AT x0, RC_UUID
    AT x1, G_PUUID
    mov x2, #NAMES
    b _memcpy

; renew() -> w0 = 1: new Microsoft and Minecraft tokens in the record. 0: G_WHY says why not, and
; G_DEAD is set when only a new sign-in helps.
renew:
    ENTER
    ADR x19, au
    mov w0, #2
    bl phase
    CSTR x0, "grant_type=refresh_token&client_id=\001&refresh_token=\001&scope=XboxLive.signin%20offline_access"
    add x1, x19, #G_CLIENT
    ldr x2, [x19, #RC_REFRESH]
    bl build
    mov x4, x0
    ADR x0, s_post
    ADR x1, url_token
    ADR x2, s_form
    mov x3, #0
    ADR x5, s_ms
    bl request
    cbz w0, 9f
    bl take_ms_tokens
    cbz w0, 9f
    ldr x0, [x19, #RC_REFRESH]
    bl zap
    ldr x9, [x19, #G_MSREF]
    str x9, [x19, #RC_REFRESH]
    str xzr, [x19, #G_MSREF]
    mov w9, #1
    str w9, [x19, #G_CHANGED]
    bl minecraft_login
    cbz w0, 9f
    bl keep_minecraft
    mov w0, #1
9:  LEAVE

; keep_minecraft(): the new Minecraft token becomes the record's
keep_minecraft:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    ldr x0, [x19, #RC_TOKEN]
    bl zap
    ldp x9, x10, [x19, #G_MCTOK]
    stp x9, x10, [x19, #RC_TOKEN]   ; and RC_EXPIRES
    str xzr, [x19, #G_MCTOK]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; sign_in(): the device-code flow from the start
sign_in:
    ENTER 256
.set L_CODE, 0                      ; char[32]
.set L_URI, 32                      ; char[176]
    ADR x19, au
    mov x23, #0
    CSTR x0, "client_id=\001&scope=XboxLive.signin%20offline_access"
    add x1, x19, #G_CLIENT
    bl build
    mov x4, x0
    ADR x0, s_post
    ADR x1, url_device
    ADR x2, s_form
    mov x3, #0
    ADR x5, s_ms
    bl request
    cbz w0, Lsignfail
    cmp w0, #200
    b.ne 1f
    CSTR x0, "user_code"
    add x1, sp, #L_CODE
    mov x2, #32
    mov w3, #' '
    bl get_text
    cbz w0, 1f
    CSTR x0, "device_code"
    bl get_string
    mov x23, x0
    cbnz x0, 2f
1:  bl oauth_why
    b Lsignfail
    ; The gate opens this address, so it must be a web page
2:  CSTR x0, "verification_uri"
    add x1, sp, #L_URI
    mov x2, #176
    mov w3, #'!'
    bl get_text
    cbz w0, 3f
    add x0, sp, #L_URI
    CSTR x1, "https://"
    mov x2, #8
    bl _strncmp
    cbz w0, 4f
3:  add x0, sp, #L_URI
    ADR x1, s_link
    mov x2, #176
    bl _strlcpy
4:  CSTR x0, "interval"
    mov x1, #5
    bl get_number
    cmp x0, #1
    csinc x0, x0, xzr, hs
    mov x9, #60
    cmp x0, x9
    csel x21, x0, x9, lo            ; the interval asked for
    mov x20, x21                    ; the one in use, longer after a failed poll
    CSTR x0, "expires_in"
    mov x1, #900
    bl get_number
    mov x9, #3600
    cmp x0, x9
    csel x22, x0, x9, lo
    bl drop_answer
    mov x0, #0
    bl _time
    add x22, x22, x0
    add x0, sp, #L_CODE
    add x1, sp, #L_URI
    mov x2, x22
    bl show_code
    mov w24, #0                     ; the last poll got no answer, G_WHY says so
Lwait:
    mov w10, #10
    mul w25, w20, w10               ; tenths of a second
5:  bl stale
    cbnz w0, Lsigndone
    mov x0, #0
    bl _time
    cmp x0, x22
    b.lo 6f
    cbnz w24, Lsignfail
    ADR x0, s_expired
    bl set_why
    b Lsignfail
6:  cbz w25, 7f
    MOV32 w0, 100000
    bl _usleep
    sub w25, w25, #1
    b 5b
7:  CSTR x0, "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code&client_id=\001&device_code=\001"
    add x1, x19, #G_CLIENT
    mov x2, x23
    bl build
    mov x4, x0
    ADR x0, s_post
    ADR x1, url_token
    ADR x2, s_form
    mov x3, #0
    ADR x5, s_ms
    bl request
    mov w26, w0
    cmp w0, #0
    cset w24, eq
    b.eq Lslower
    CSTR x0, "authorization_pending"
    bl error_is
    cbz w0, 8f
    mov x20, x21
    b Lwait
8:  CSTR x0, "slow_down"
    bl error_is
    cbz w0, 10f
    add x21, x21, #5
    mov x9, #60
    cmp x21, x9
    csel x21, x21, x9, lo
    mov x20, x21
    b Lwait
10: cmp w26, #429
    b.eq Lslower
    cmp w26, #500
    b.lo 11f
Lslower:                            ; the player may still be in the browser
    lsl x20, x20, #1
    mov x9, #60
    cmp x20, x9
    csel x20, x20, x9, lo
    b Lwait
11: mov w0, w26
    bl take_ms_tokens
    cbz w0, Lsignfail
    bl hide_code

    bl minecraft_login
    cbz w0, Lsignfail
    ldr x0, [x19, #G_MCTOK]
    bl verdict
    tbnz w0, #31, Lsignfail
    cmp w0, #2
    b.ne Lsignfail                  ; may not play: nothing is saved, and a saved account stays
    ; The new account replaces the saved one
    ldr x9, [x19, #G_MSREF]
    str x9, [x19, #RC_REFRESH]
    str xzr, [x19, #G_MSREF]
    bl keep_minecraft
    bl keep_profile
    mov x0, #0
    bl _time
    stp x0, x0, [x19, #RC_CHECKED]
    mov w9, #F_OWNS
    str w9, [x19, #RC_FLAGS]
    bl begin_commit
    cbz w0, Lsigndone
    bl save_record
    mov x1, #0
    tbz w0, #31, 12f
    CSTR x1, "Your sign-in couldn't be saved. You may have to sign in again next time."
12: mov w0, #AST_OWNER
    bl publish
    b Lsigndone
Lsignfail:
    add x1, x19, #G_WHY
    mov w0, #AST_ERROR
    bl publish
Lsigndone:
    mov x0, x23
    bl zap
    LEAVE

; ----- Steps of the sign-in ------------------------------------------------------------------------

; take_ms_tokens(w0 status) -> w0 = 1: G_MSACC and G_MSREF. 0: G_WHY.
take_ms_tokens:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, au
    cmp w0, #200
    b.ne 1f
    CSTR x0, "access_token"
    bl get_string
    str x0, [x19, #G_MSACC]
    CSTR x0, "refresh_token"
    bl get_string
    str x0, [x19, #G_MSREF]
    cbz x0, 1f
    ldr x9, [x19, #G_MSACC]
    mov w0, #1
    cbnz x9, 2f
1:  bl oauth_why
    mov w0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; oauth_why(): G_WHY from the answer's `error`. Sets G_DEAD for invalid_grant.
oauth_why:
    ENTER 64
    CSTR x0, "error"
    mov x1, sp
    mov x2, #64
    mov w3, #'!'
    bl get_text                     ; empty when there is none
    mov x0, sp
    CSTR x1, "invalid_grant"
    bl _strcmp
    cbnz w0, 1f
    ADR x9, au
    mov w10, #1
    str w10, [x9, #G_DEAD]
1:  ADR x19, oauth_codes
2:  ldrb w9, [x19]
    cbz w9, 3f
    mov x0, x19
    mov x1, sp
    bl _strcmp
    mov w20, w0
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1                ; its message
    cbz w20, 4f
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1                ; the next code
    b 2b
3:  add x19, x19, #1
4:  mov x0, x19
    bl set_why
    LEAVE

; minecraft_login() -> w0 = 1: G_MCTOK and G_MCEXP from G_MSACC, through Xbox Live and XSTS. 0: G_WHY.
minecraft_login:
    ENTER 16
    ADR x19, au
    mov x20, #0                     ; Xbox Live token, then the XSTS one
    mov x21, #0                     ; user hash
    mov x22, #0                     ; what the Minecraft services get
    mov w0, #3
    bl phase
    CSTR x0, "d=\003"
    ldr x1, [x19, #G_MSACC]
    bl build
    mov x23, x0
    ldr x0, [x19, #G_MSACC]
    bl zap
    str xzr, [x19, #G_MSACC]
    CSTR x0, "{\"Properties\":{\"AuthMethod\":\"RPS\",\"SiteName\":\"user.auth.xboxlive.com\",\"RpsTicket\":\002},\"RelyingParty\":\"http://auth.xboxlive.com\",\"TokenType\":\"JWT\"}"
    mov x1, x23
    bl build
    mov x24, x0
    mov x0, x23
    bl zap
    mov x4, x24
    ADR x0, s_post
    ADR x1, url_xbox
    ADR x2, s_json
    mov x3, #0
    ADR x5, s_xbl
    bl request
    cbz w0, Llogindone
    cmp w0, #200
    b.ne Lxrefused
    CSTR x0, "Token"
    bl get_string
    cbz x0, Lxrefused
    mov x20, x0
    CSTR x0, "{\"Properties\":{\"SandboxId\":\"RETAIL\",\"UserTokens\":[\002]},\"RelyingParty\":\"rp://api.minecraftservices.com/\",\"TokenType\":\"JWT\"}"
    mov x1, x20
    bl build
    mov x23, x0
    mov x0, x20
    bl zap
    mov x20, #0
    mov x4, x23
    ADR x0, s_post
    ADR x1, url_xsts
    ADR x2, s_json
    mov x3, #0
    ADR x5, s_xbl
    bl request
    cbz w0, Llogindone
    mov w25, w0
    CSTR x0, "XErr"
    mov x1, #0
    bl get_number
    cbz x0, 1f
    bl xsts_why
    b Lloginfail
1:  cmp w25, #200
    b.ne Lxrefused
    CSTR x0, "Token"
    bl get_string
    mov x20, x0
    CSTR x0, "DisplayClaims|xui|0|uhs"
    bl get_string
    mov x21, x0
    cbz x20, Lxrefused
    cbz x21, Lxrefused
    mov w0, #4
    bl phase
    CSTR x0, "XBL3.0 x=\003;\003"
    mov x1, x21
    mov x2, x20
    bl build
    mov x22, x0

    ; launcher/login first: the token of a new account from login_with_xbox may name no profile.
    ; Whatever goes wrong with it, login_with_xbox decides.
    CSTR x0, "{\"xtoken\":\002,\"platform\":\"PC_LAUNCHER\"}"
    mov x1, x22
    bl build
    mov x4, x0
    ADR x0, s_post
    ADR x1, url_launcher
    ADR x2, s_json
    mov x3, #0
    ADR x5, s_mc
    bl request
    cmp w0, #200
    b.ne 2f
    CSTR x0, "access_token"
    bl get_string
    cbnz x0, 4f
2:  CSTR x0, "{\"identityToken\":\002}"
    mov x1, x22
    bl build
    mov x4, x0
    ADR x0, s_post
    ADR x1, url_withxbox
    ADR x2, s_json
    mov x3, #0
    ADR x5, s_mc
    bl request
    cbz w0, Llogindone
    mov w25, w0
    cmp w0, #200
    b.ne 3f
    CSTR x0, "access_token"
    bl get_string
    cbnz x0, 4f
3:  cmp w25, #403
    b.ne 5f
    WHY "The Minecraft services refused this game: its app is not approved by Mojang yet."
    b Lloginfail
5:  cmp w25, #429
    b.ne 6f
    WHY "Too many sign-ins in a short time. Wait a minute and try again."
    b Lloginfail
6:  WHY "The Minecraft services refused the sign-in."
    b Lloginfail
4:  str x0, [x19, #G_MCTOK]
    CSTR x0, "expires_in"
    MOV32 x1, 86400
    bl get_number
    MOV32 x9, 7*86400
    cmp x0, x9
    csel x23, x0, x9, lo
    mov x0, #0
    bl _time
    add x0, x0, x23
    str x0, [x19, #G_MCEXP]
    mov w0, #1
    b Llogindone
Lxrefused:
    ADR x0, s_xrefused
    bl set_why
Lloginfail:
    mov w0, #0
Llogindone:
    str w0, [sp]
    mov x0, x20
    bl zap
    mov x0, x21
    bl zap
    mov x0, x22
    bl zap
    bl drop_answer
    ldr w0, [sp]
    LEAVE

; xsts_why(x0 XErr): G_WHY as the official launcher explains the codes
xsts_why:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    MOV64 x9, 2148916233
    sub x9, x0, x9
    CSTR x2, "This Microsoft account has no Xbox profile yet (error %llu). Sign in once at xbox.com to create one, then try again."
    cbz x9, 1f
    CSTR x2, "Xbox Live is not available in your country or region (error %llu)."
    cmp x9, #2
    b.eq 1f
    CSTR x2, "This account needs adult verification on xbox.com before it can play (error %llu)."
    cmp x9, #3
    b.eq 1f
    cmp x9, #4
    b.eq 1f
    CSTR x2, "This is a child account (error %llu): an adult needs to add this account to a Microsoft family in Microsoft family settings (https://account.microsoft.com/family)."
    cmp x9, #5
    b.eq 1f
    CSTR x2, "Xbox Live refused the sign-in (error %llu)."
1:  sub sp, sp, #16
    str x0, [sp]
    AT x0, G_WHY
    mov x1, #256
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; verdict(x0 Minecraft token) -> w0: 2 owns the game, profile in G_PUUID and G_PNAME. 1 owns it, has no
; profile. 0 does not own it. -1 the token was refused. -2 no usable answer. G_WHY for all but 2.
verdict:
    ENTER 112
.set L_JV, 0
.set L_PATH, 32                     ; char[32]
.set L_TEXT, 64                     ; char[48]
    ADR x19, au
    mov x20, x0
    mov w0, #5
    bl phase
    ADR x0, s_get
    ADR x1, url_items
    mov x2, #0
    mov x3, x20
    mov x4, #0
    ADR x5, s_mc
    bl request
    cbz w0, Lverdictnone
    mov w21, w0
    ADR x0, s_nocheck
    bl set_why
    cmp w21, #401
    b.eq Lrefused
    cmp w21, #200
    b.ne Lverdictnone
    ; "No" takes a real list without the game in it. Anything else is no answer.
    ldp x0, x1, [x19, #G_ANS+HR_BODY]
    CSTR x2, "items"
    add x3, sp, #L_JV
    bl _json_find
    cmp w0, #1
    b.ne Lverdictnone
    ldr w9, [sp, #L_JV+JV_TYPE]
    cmp w9, #'a'
    b.ne Lverdictnone
    ldp x22, x23, [sp, #L_JV]
    mov x24, #0
1:  cmp x24, #MAX_ITEMS
    b.hs Lverdictnone
    add x0, sp, #L_PATH
    mov x1, x24
    bl _rt_itoa
    add x25, sp, #L_PATH
    add x25, x25, x0
    mov x0, x22
    mov x1, x23
    add x2, sp, #L_PATH
    add x3, sp, #L_JV
    bl _json_find
    cmp w0, #1
    b.ne 3f
    mov x0, x25
    CSTR x1, "|name"
    bl _strcpy
    mov x0, x22
    mov x1, x23
    add x2, sp, #L_PATH
    add x3, sp, #L_JV
    bl _json_find
    cmp w0, #1
    b.ne 2f
    add x0, sp, #L_JV
    add x1, sp, #L_TEXT
    mov x2, #48
    bl _json_str
    tbnz x0, #63, 2f
    add x0, sp, #L_TEXT
    CSTR x1, "game_minecraft"
    bl _strcmp
    cbz w0, 4f
    add x0, sp, #L_TEXT
    CSTR x1, "product_minecraft"
    bl _strcmp
    cbz w0, 4f
2:  add x24, x24, #1
    b 1b
3:  WHY "This account doesn't own Minecraft: Java Edition."
    mov w0, #0
    b Lverdictdone

4:  mov w0, #6
    bl phase
    ADR x0, s_get
    ADR x1, url_profile
    mov x2, #0
    mov x3, x20
    mov x4, #0
    ADR x5, s_mc
    bl request
    cbz w0, Lverdictnone
    mov w21, w0
    ADR x0, s_noprofile
    bl set_why
    cmp w21, #401
    b.eq Lrefused
    cmp w21, #404
    b.ne 5f
    WHY "This account has no Minecraft profile yet. Create one at minecraft.net, then sign in again."
    mov w0, #1
    b Lverdictdone
5:  cmp w21, #200
    b.ne Lverdictnone
    CSTR x0, "name"
    add x1, x19, #G_PNAME
    mov x2, #32
    mov w3, #' '
    bl get_text
    cbz w0, Lverdictnone
    CSTR x0, "id"
    add x1, sp, #L_TEXT
    mov x2, #48
    mov w3, #'!'
    bl get_text
    cbz w0, Lverdictnone
    ADR x9, _auth_profile_fn
    ldr x9, [x9]
    cbz x9, 51f
    ldp x0, x1, [x19, #G_ANS+HR_BODY]
    blr x9
51:
    ; 32 hex digits, without dashes and in lower case
    add x0, sp, #L_TEXT
    add x1, x19, #G_PUUID
    mov w2, #0
6:  ldrb w3, [x0], #1
    cbz w3, 8f
    cmp w3, #'-'
    b.eq 6b
    sub w4, w3, #'0'
    cmp w4, #10
    b.lo 7f
    orr w3, w3, #0x20
    sub w4, w3, #'a'
    cmp w4, #6
    b.hs Lverdictnone
7:  cmp w2, #32
    b.eq Lverdictnone
    strb w3, [x1], #1
    add w2, w2, #1
    b 6b
8:  cmp w2, #32
    b.ne Lverdictnone
    strb wzr, [x1]
    mov w0, #2
    b Lverdictdone
Lrefused:
    mov w0, #-1
    b Lverdictdone
Lverdictnone:
    mov w0, #-2
Lverdictdone:
    LEAVE

; ----- Requests and answers ------------------------------------------------------------------------

; request(x0 method, x1 url, x2 content type or NULL, x3 bearer or NULL, x4 body or NULL, x5 service)
; -> w0 HTTP status with the answer in G_ANS, or 0 without one, and G_WHY names the service. Clears and
; frees the body, which must come from malloc. An answer that is not JSON counts as empty.
request:
    ENTER 144
    ADR x19, au
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x24, x4
    mov x25, x5
    bl drop_answer
    bl stale                        ; nothing more is asked after a cancel
    cbnz w0, 2f
.ifdef TEST_ENDPOINTS
    ldr x9, [x19, #G_PORT]
    cbz x9, 2f                      ; no port, no request: never the real servers instead
    stp x9, x21, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "http://127.0.0.1:%ld%s"
    bl _snprintf
    add x21, sp, #16
.endif
    mov x5, #0
    cbz x24, 1f
    mov x0, x24
    bl _strlen
    mov x5, x0
1:  mov x0, x20
    mov x1, x21
    mov x2, x22
    mov x3, x23
    mov x4, x24
    add x6, x19, #G_ANS
    bl _http_send
    cbz w0, 3f
    stp xzr, xzr, [x19, #G_ANS+HR_BODY]
2:  str x25, [sp]
    add x0, x19, #G_WHY
    mov x1, #256
    CSTR x2, "Could not reach %s. Check your internet connection."
    bl _snprintf
    mov w20, #0
    b 4f
3:  ldr w20, [x19, #G_ANS+HR_STATUS]
    ldp x0, x1, [x19, #G_ANS+HR_BODY]
    bl _json_valid
    cbnz w0, 4f
    bl drop_answer
4:  mov x0, x24
    bl zap
    mov w0, w20
    LEAVE

; build(x0 template, x1, x2, x3 cstr arguments) -> malloc'd cstr. In the template \001 stands for the
; next argument percent-encoded, \002 for it as a JSON string with quotes, \003 for it as it is.
build:
    ENTER 32
    mov x20, x0
    stp x1, x2, [sp]
    str x3, [sp, #16]
    ; room for every argument at its longest: 6 bytes for one, and quotes
    bl _strlen
    add x22, x0, #1
    mov x24, sp
    mov x21, x20
1:  ldrb w9, [x21], #1
    cbz w9, 2f
    cmp w9, #3
    b.hi 1b
    ldr x0, [x24], #8
    bl _strlen
    mov w9, #6
    madd x22, x0, x9, x22
    add x22, x22, #3
    b 1b
2:  mov x0, x22
    bl _rt_alloc
    mov x23, x0                     ; the result
    mov x25, x0                     ; the next byte
    add x26, x0, x22
    mov x24, sp
3:  ldrb w9, [x20], #1
    cbz w9, 9f
    cmp w9, #3
    b.ls 4f
    strb w9, [x25], #1
    b 3b
4:  ldr x21, [x24], #8
    cmp w9, #2
    b.lo 6f
    b.hi 5f
    mov x0, x25
    sub x1, x26, x25
    mov x2, x21
    bl _json_quote
    add x25, x25, x0                ; there is always room
    b 3b
5:  ldrb w9, [x21], #1
    cbz w9, 3b
    strb w9, [x25], #1
    b 5b
6:  ADR x12, hexdigits
7:  ldrb w9, [x21], #1
    cbz w9, 3b
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 8f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    b.lo 8f
    cmp w9, #'-'
    b.eq 8f
    cmp w9, #'.'
    b.eq 8f
    cmp w9, #'_'
    b.eq 8f
    cmp w9, #'~'
    b.eq 8f
    mov w10, #'%'
    strb w10, [x25], #1
    lsr w10, w9, #4
    ldrb w10, [x12, x10]
    strb w10, [x25], #1
    and w10, w9, #15
    ldrb w9, [x12, x10]
8:  strb w9, [x25], #1
    b 7b
9:  strb wzr, [x25]
    mov x0, x23
    LEAVE

; look(x0 path, x1 JV *out) -> w0 as _json_find, in the last answer
look:
    mov x2, x0
    mov x3, x1
    ADR x9, au
    ldp x0, x1, [x9, #G_ANS+HR_BODY]
    b _json_find

; get_string(x0 path) -> malloc'd cstr, or NULL when it is absent, empty, no string or far too long
get_string:
    ENTER 32
    mov x19, #0
    mov x1, sp
    bl look
    cmp w0, #1
    b.ne 9f
    ldr x20, [sp, #JV_LEN]
    cmp x20, #MAX_TOKEN >> 12, lsl #12
    b.hs 9f
    add x20, x20, #1                ; escapes only get shorter
    mov x0, x20
    bl _rt_alloc
    mov x19, x0
    mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _json_str
    cmp x0, #0
    b.gt 9f
    mov x0, x19
    mov x1, x20
    bl wipe
    mov x0, x19
    bl _free
    mov x19, #0
9:  mov x0, x19
    LEAVE

; get_text(x0 path, x1 out, x2 cap, w3 lowest byte allowed) -> w0 = 1 if it is a string that fits, is not
; empty and has only ASCII characters from w3 to '~'. Otherwise 0 and out is empty.
get_text:
    ENTER 32
    mov x19, x1
    mov x20, x2
    mov w21, w3
    strb wzr, [x19]
    mov x1, sp
    bl look
    cmp w0, #1
    b.ne 8f
    mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _json_str
    cmp x0, #0
    b.le 8f
    mov x9, x19
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, w21
    b.lo 8f
    cmp w10, #'~'
    b.ls 1b
8:  strb wzr, [x19]
    mov w0, #0
    b 9f
2:  mov w0, #1
9:  LEAVE

; get_number(x0 path, x1 default) -> x0
get_number:
    ENTER 48
    str x1, [sp, #32]
    mov x1, sp
    bl look
    cmp w0, #1
    b.ne 1f
    mov x0, sp
    add x1, sp, #32                 ; left alone when it is no whole number
    bl _json_u64
1:  ldr x0, [sp, #32]
    LEAVE

; error_is(x0 cstr) -> w0 = 1 if the answer's OAuth error is this one
error_is:
    ENTER 64
    mov x19, x0
    CSTR x0, "error"
    mov x1, sp
    mov x2, #64
    mov w3, #'!'
    bl get_text
    mov x0, sp
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE

; ----- The saved account ---------------------------------------------------------------------------

; path(x0 out[PATH_CAP], x1 name) -> x0 = out, or 0 without a usable folder
path:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    sub sp, sp, #16
    AT x9, G_DIR
    ldrb w10, [x9]
    cbz w10, 1f
    stp x9, x1, [sp]
    mov x1, #PATH_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    ldr x0, [x29, #16]
    b 2f
1:  mov x0, #0
2:  mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; read_private(x0 path, x1 buf, x2 cap) -> x0 length, -2 if there is no such file, -1 if it is not a
; plain file, too long or not readable. Never waits on a pipe and never follows a link.
read_private:
    ENTER 160
    mov x20, x1
    mov x21, x2
    MOV32 w1, 0x1000104             ; O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_NONBLOCK
    str xzr, [sp]
    bl _open
    mov w19, w0
    tbz w0, #31, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    mov x22, #-2
    mov x9, #-1
    csel x22, x22, x9, eq
    b 9f
1:  mov x22, #-1
    mov w0, w19
    mov x1, sp
    bl _fstat
    cbnz w0, 8f
    ldrh w9, [sp, #4]               ; st_mode
    and w9, w9, #0xf000
    mov w10, #0x8000                ; S_IFREG
    cmp w9, w10
    b.ne 8f
    ldr x9, [sp, #96]               ; st_size
    cmp x9, x21
    b.hi 8f
    mov x23, #0
2:  subs x2, x21, x23
    b.eq 3f
    mov w0, w19
    add x1, x20, x23
    bl _read
    cbz x0, 3f
    tbnz x0, #63, 8f
    add x23, x23, x0
    b 2b
3:  mov x22, x23
8:  mov w0, w19
    bl _close
9:  mov x0, x22
    LEAVE

; write_private(x0 path, x1 buf, x2 len) -> w0 = 0, or -1. For the player only (0600), and whole or not
; at all: a new temporary file, then a rename.
write_private:
    ENTER PATH_CAP+16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    str x0, [sp]
    add x0, sp, #16
    mov x1, #PATH_CAP
    CSTR x2, "%s.tmp"
    bl _snprintf
    cmp w0, #PATH_CAP
    b.ge 9f
    add x0, sp, #16
    bl _unlink                      ; left over from a crash
    mov x9, #0600
    str x9, [sp]
    add x0, sp, #16
    MOV32 w1, 0x1000b01             ; O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC
    bl _open
    tbnz w0, #31, 9f
    mov w22, w0
    mov w1, #0600                   ; whatever the umask is
    bl _fchmod
    cbnz w0, 7f
1:  cbz x21, 2f
    mov w0, w22
    mov x1, x20
    mov x2, x21
    bl _write
    cmp x0, #0
    b.le 7f
    add x20, x20, x0
    sub x21, x21, x0
    b 1b
2:  mov w0, w22
    bl _fsync
    cbnz w0, 7f
    mov w0, w22
    bl _close
    cbnz w0, 8f
    add x0, sp, #16
    mov x1, x19
    bl _rename
    cbz w0, 10f
    b 8f
7:  mov w0, w22
    bl _close
8:  add x0, sp, #16
    bl _unlink
9:  mov w0, #-1
10: LEAVE

; load_key(x0 out[32]) -> w0 = 1, or 0 when the key is missing or damaged
load_key:
    ENTER PATH_CAP+48
    mov x19, x0
    add x0, sp, #48
    CSTR x1, "account-secrets.key"
    bl path
    cbz x0, 1f
    mov x1, sp
    mov x2, #33                     ; one more, to see that it ends
    bl read_private
    cmp x0, #32
    b.ne 1f
    ldp q0, q1, [sp]
    stp q0, q1, [x19]
    mov w20, #1
    b 2f
1:  mov w20, #0
2:  mov x0, sp
    mov x1, #48
    bl wipe
    mov w0, w20
    LEAVE

; load_record() -> w0 = 1: the saved account is in RC. 0: there is none. -1: it can't be read.
load_record:
    ENTER PATH_CAP+32
    ADR x19, au
    mov w20, #0
    mov x21, #0                     ; the file
    mov x22, #0                     ; its content
    add x0, sp, #32
    CSTR x1, "account-secrets.json"
    bl path
    cbz x0, Lloaddone
    mov x23, x0
    MOV32 x0, FILE_MAX
    bl _rt_alloc
    mov x21, x0
    mov x0, x23
    mov x1, x21
    MOV32 x2, FILE_MAX
    bl read_private
    cmn x0, #2
    b.eq Lloaddone
    mov w20, #-1
    mov x24, x0
    cmp x0, #FH_SIZE + PL_DATA + 16
    b.lt Lloaddone
    ldr x9, [x21]
    ADR x10, magic
    ldr x10, [x10]
    cmp x9, x10
    b.ne Lloaddone
    mov x0, sp
    bl load_key
    cbz w0, Lloaddone
    sub x24, x24, #FH_SIZE
    mov x0, x24
    bl _rt_alloc
    mov x22, x0
    mov x1, sp
    add x2, x21, #8
    add x3, x21, #FH_SIZE
    mov x4, x24
    bl _aead_open
    cbnz w0, Lloaddone
    ; Written by this game. The lengths are checked all the same.
    ldr x9, [x22, #PL_VERSION]
    cmp x9, #1
    b.ne Lloaddone
    ldp w25, w26, [x22, #PL_RLEN]
    cbz w25, Lloaddone
    cbz w26, Lloaddone
    add x9, x25, x26
    add x9, x9, #PL_DATA + 16
    cmp x9, x24
    b.ne Lloaddone
    ldp x9, x10, [x22, #PL_EXPIRES]
    ldr x11, [x22, #PL_SEEN]
    ldr w12, [x22, #PL_FLAGS]
    stp x9, x10, [x19, #RC_EXPIRES]
    str x11, [x19, #RC_SEEN]
    str w12, [x19, #RC_FLAGS]
    strb wzr, [x22, #PL_UUID+39]
    strb wzr, [x22, #PL_NAME+31]
    add x0, x19, #RC_UUID
    add x1, x22, #PL_UUID
    mov x2, #NAMES
    bl _memcpy
    add x0, x25, #1
    bl _rt_alloc
    str x0, [x19, #RC_REFRESH]
    add x1, x22, #PL_DATA
    mov x2, x25
    bl _memcpy
    add x0, x26, #1
    bl _rt_alloc
    str x0, [x19, #RC_TOKEN]
    add x1, x22, #PL_DATA
    add x1, x1, x25
    mov x2, x26
    bl _memcpy
    mov w20, #1
Lloaddone:
    mov x0, sp
    mov x1, #32
    bl wipe
    cbz x22, 1f
    mov x0, x22
    mov x1, x24
    bl wipe
    mov x0, x22
    bl _free
1:  mov x0, x21
    bl _free
    mov w0, w20
    LEAVE

; make_folder(): the data folder, for the player only. One that exists keeps its mode, because the player
; may share it. The saved files are private either way. When this fails, writing them does too.
make_folder:
    ENTER DIR_CAP
    AT x0, G_DIR
    mov w1, #0700
    bl _mkdir
    cbz w0, 3f
    ; perhaps the folders above are missing: everything before the last name
    mov x0, sp
    AT x1, G_DIR
    mov x2, #DIR_CAP
    bl _strlcpy
    mov x9, sp
    add x10, x9, x0
1:  cmp x10, x9
    b.ls 3f
    ldrb w11, [x10, #-1]!
    cmp w11, #'/'
    b.ne 2f
    strb wzr, [x10]                 ; slashes at the end
    b 1b
2:  mov x0, sp
    mov w1, #'/'
    bl _strrchr
    cbz x0, 3f
    mov x9, sp
    cmp x0, x9
    b.eq 3f
    strb wzr, [x0]
    mov x0, sp
    bl _rt_mkdirs
    AT x0, G_DIR
    mov w1, #0700
    bl _mkdir
3:  LEAVE

; save_record() -> w0 = 0: saved. 1: not saved, because the player signed out meanwhile. -1: it failed.
; An account that may not play leaves no older, better answer behind when it can't be saved.
save_record:
    ENTER PATH_CAP+48
    ADR x19, au
    mov x21, #0
    LOCK au_files
    LOCK
    ldr x9, [x19, #G_OUTS]
    ldr x10, [x19, #G_RUNOUTS]
    cmp x9, x10
    cset w20, ne
    UNLOCK
    cbnz w20, Lsavedone
    mov w20, #-1
    add x0, sp, #48
    CSTR x1, "account-secrets.json"
    bl path
    cbz x0, Lsavedone
    bl make_folder

    ; the key, a new one if there is none that can be used
    mov x0, sp
    bl load_key
    cbnz w0, 1f
    mov x0, sp
    mov x1, #32
    bl _arc4random_buf
    add x0, sp, #48
    CSTR x1, "account-secrets.key"
    bl path
    mov x1, sp
    mov x2, #32
    bl write_private
    cbnz w0, Lsavefail
1:
    ldr x0, [x19, #RC_REFRESH]
    bl _strlen
    mov x25, x0
    ldr x0, [x19, #RC_TOKEN]
    bl _strlen
    mov x26, x0
    add x22, x25, x26
    add x22, x22, #PL_DATA          ; content
    add x23, x22, #FH_SIZE + 16     ; file
    mov x0, x22
    bl _rt_alloc
    mov x21, x0
    mov x9, #1
    ldr x10, [x19, #RC_EXPIRES]
    stp x9, x10, [x21, #PL_VERSION]
    ldp x9, x10, [x19, #RC_CHECKED]
    stp x9, x10, [x21, #PL_CHECKED]
    ldr w9, [x19, #RC_FLAGS]
    str w9, [x21, #PL_FLAGS]
    stp w25, w26, [x21, #PL_RLEN]
    add x0, x21, #PL_UUID
    add x1, x19, #RC_UUID
    mov x2, #NAMES
    bl _memcpy
    add x0, x21, #PL_DATA
    ldr x1, [x19, #RC_REFRESH]
    mov x2, x25
    bl _memcpy
    add x0, x21, #PL_DATA
    add x0, x0, x25
    ldr x1, [x19, #RC_TOKEN]
    mov x2, x26
    bl _memcpy
    mov x0, x23
    bl _rt_alloc
    mov x24, x0
    ADR x9, magic
    ldr x9, [x9]
    str x9, [x24]
    add x0, x24, #8
    mov x1, #12
    bl _arc4random_buf
    add x0, x24, #FH_SIZE
    mov x1, sp
    add x2, x24, #8
    mov x3, x21
    mov x4, x22
    bl _aead_seal
    add x0, sp, #48
    CSTR x1, "account-secrets.json"
    bl path
    mov x1, x24
    mov x2, x23
    bl write_private
    mov w20, w0
    mov x0, x24
    bl _free
    cbz w20, Lsavedone
Lsavefail:
    ldr w9, [x19, #RC_FLAGS]
    cmp w9, #F_OWNS
    b.eq Lsavedone
    bl remove_secrets
Lsavedone:
    mov x0, sp
    mov x1, #48
    bl wipe
    cbz x21, 2f
    mov x0, x21
    mov x1, x22
    bl wipe
    mov x0, x21
    bl _free
2:  UNLOCK au_files
    mov w0, w20
    LEAVE

; remove_secrets(): deletes the sealed file. au_files is held.
remove_secrets:
    ENTER PATH_CAP
    mov x0, sp
    CSTR x1, "account-secrets.json"
    bl path
    cbz x0, 1f
    bl _unlink
1:  LEAVE
