; HTTPS requests for the sign-in, over NSURLSession. Every call has its own ephemeral session, so
; nothing (cookies, cache, credentials, connections) survives it. TLS checks are the system's.
; Nothing here logs: the caller only learns "no answer", never a URL, a token or the system's error.
;
; The session gets a delegate instead of a completion handler. That allows stopping at the body limit
; while it still downloads and judging each redirect. The CX record of a call lives inside the
; delegate object, which the session retains, so a callback that comes after the call gave up still
; finds valid memory.
.include "macros.inc"

.set HR_STATUS, 0                       ; u32
.set HR_BODY, 8                         ; malloc'd, NUL-terminated, NULL when the call failed
.set HR_LEN, 16
.set MAX_BODY, 4 << 20

.set CX_SEM, 0                          ; signalled when the task ends or is cancelled
.set CX_BODY, 8
.set CX_LEN, 16
.set CX_STATUS, 24                      ; u32, 0 while there is no response
.set CX_FAILED, 28                      ; u32, transport error or body over the limit
.set CX_CANCEL, 32                      ; u32, guarded by http_lock
.set CX_NEXT, 40                        ; list of running calls, guarded by http_lock
.set CX_SIZE, 48

.zerofill __DATA,__bss,http_lock,4,2
.zerofill __DATA,__bss,http_running,8,3
.zerofill __DATA,__bss,http_once,8,3
.zerofill __DATA,__bss,http_class,8,3

; Seconds from start to end of one call
.ifdef TEST_ENDPOINTS
.data
.p2align 3
.globl _http_test_timeout
_http_test_timeout:
http_timeout: .double 20.0
.else
.section __TEXT,__const
.p2align 3
http_timeout: .double 20.0
.endif
.text

; http_make_class(unused): registers the delegate class. Runs once.
.p2align 2
http_make_class:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    CLS x0, NSObject
    CSTR x1, "MCASMHttpDelegate"
    mov x2, #0
    bl _objc_allocateClassPair
    mov x19, x0
.macro METHOD name, types, imp
    CSTR x0, "\name"
    bl _sel_registerName
    mov x1, x0
    mov x0, x19
    ADR x2, \imp
    CSTR x3, "\types"
    bl _class_addMethod
.endm
    METHOD "URLSession:dataTask:didReceiveData:", "v@:@@@", http_on_data
    METHOD "URLSession:task:didCompleteWithError:", "v@:@@@", http_on_done
    METHOD "URLSession:task:willPerformHTTPRedirection:newRequest:completionHandler:", "v@:@@@@@?", http_on_redirect
    METHOD "dealloc", "v@:", http_dealloc
    mov x0, x19
    bl _objc_registerClassPair
    adrp x9, http_class@PAGE
    str x19, [x9, http_class@PAGEOFF]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; -dealloc: frees what the call did not hand to its caller
.p2align 2
http_dealloc:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl _object_getIndexedIvars
    mov x20, x0
    ldr x0, [x20, #CX_BODY]
    bl _free
    ldr x0, [x20, #CX_SEM]
    cbz x0, 1f
    bl _dispatch_release
1:  mov x0, x19
    bl _object_dispose                  ; what -[NSObject dealloc] does
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; -URLSession:dataTask:didReceiveData: appends to the body, or stops the task at the limit
.p2align 2
http_on_data:
    ENTER
    mov x21, x3                         ; task
    mov x22, x4                         ; data
    bl _object_getIndexedIvars
    mov x19, x0
    ldr w9, [x19, #CX_FAILED]
    cbnz w9, 9f
    mov x0, x22
    MSG "length"
    mov x23, x0
    ldr x24, [x19, #CX_LEN]
    mov x9, #MAX_BODY
    sub x9, x9, x24
    cmp x23, x9
    b.hi 8f
    ldr x0, [x19, #CX_BODY]
    add x1, x24, x23
    add x1, x1, #1
    bl _realloc
    cbz x0, 8f
    str x0, [x19, #CX_BODY]
    add x2, x0, x24
    mov x3, x23
    mov x0, x22
    MSG "getBytes:length:"
    ldr x9, [x19, #CX_BODY]
    add x24, x24, x23
    strb wzr, [x9, x24]
    str x24, [x19, #CX_LEN]
    b 9f
8:  mov w9, #1
    str w9, [x19, #CX_FAILED]
    mov x0, x21
    MSG "cancel"
9:  LEAVE

; -URLSession:task:didCompleteWithError: the last callback of a task
.p2align 2
http_on_done:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x3
    mov x19, x4
    bl _object_getIndexedIvars
    cbz x19, 1f
    mov w9, #1
    str w9, [x0, #CX_FAILED]
1:  mov x19, x0
    mov x0, x20
    MSG "response"
    MSG "statusCode"                    ; nil gives 0
    str w0, [x19, #CX_STATUS]
    ldr x0, [x19, #CX_SEM]
    bl _dispatch_semaphore_signal
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; -URLSession:task:willPerformHTTPRedirection:newRequest:completionHandler: follows only within the
; scheme, host and port the caller asked for. Otherwise the 3xx answer itself is the result.
.p2align 2
http_on_redirect:
    ENTER
    mov x19, x5                         ; new request
    mov x20, x6                         ; handler block
    mov x0, x3
    MSG "originalRequest"
    MSG "URL"
    mov x21, x0
    mov x0, x19
    MSG "URL"
    mov x22, x0
    mov x0, x21
    MSG "scheme"
    mov x23, x0
    mov x0, x22
    MSG "scheme"
    mov x1, x23
    bl http_same_text
    cbz x0, 7f
    mov x0, x21
    MSG "host"
    mov x23, x0
    mov x0, x22
    MSG "host"
    mov x1, x23
    bl http_same_text
    cbz x0, 7f
    mov x0, x21
    bl http_port
    mov x23, x0
    mov x0, x22
    bl http_port
    cmp x0, x23
    b.eq 8f
7:  mov x19, #0                         ; nil: do not follow
8:  mov x0, x20
    mov x1, x19
    ldr x9, [x20, #16]                  ; a block's code pointer
    blr x9
    LEAVE

; http_same_text(NSString *a, NSString *b) -> 1 when neither is nil and they match, ignoring case
.p2align 2
http_same_text:
    cbz x0, 1f
    cbz x1, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    MSG "caseInsensitiveCompare:"
    cmp x0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    ret

; http_port(NSURL*) -> port, 443 when the URL names none
.p2align 2
http_port:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MSG "port"
    cbz x0, 1f
    MSG "integerValue"
    b 2f
1:  mov x0, #443
2:  ldp x29, x30, [sp], #16
    ret

; http_clean(cstr or NULL, w1 lowest byte allowed) -> 1 when all bytes are printable ASCII. Keeps a
; token or type with a line break from adding headers. NULL passes.
.p2align 2
http_clean:
    cbz x0, 2f
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    cmp w9, w1
    b.lo 3f
    cmp w9, #0x7e
    b.ls 1b
3:  mov x0, #0
    ret
2:  mov x0, #1
    ret

; http_string(cstr) -> autoreleased NSString
.p2align 2
http_string:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    ldp x29, x30, [sp], #16
    ret

; http_header(NSMutableURLRequest*, cstr name, NSString *value)
.p2align 2
http_header:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov x0, x1
    bl http_string
    mov x3, x0
    ldp x0, x2, [sp, #16]
    MSG "setValue:forHTTPHeaderField:"
    ldp x29, x30, [sp], #32
    ret

; http_url(cstr) -> NSURL, or nil when this build must not ask for it
.p2align 2
http_url:
    ENTER
    bl http_string
    mov x2, x0
    CLS x0, NSURL
    MSG "URLWithString:"
    mov x19, x0
    MSG "user"                          ; name@host only serves to disguise a host
    cbnz x0, 8f
    mov x0, x19
    MSG "host"
    mov x20, x0
    MSG "length"
    cbz x0, 8f
    mov x0, x19
    MSG "scheme"
    mov x21, x0
    CSTR x0, "https"
    bl http_string
    mov x1, x21
    bl http_same_text
    cbnz x0, 7f
.ifdef TEST_ENDPOINTS
    CSTR x0, "http"
    bl http_string
    mov x1, x21
    bl http_same_text
    cbz x0, 8f
    CSTR x0, "127.0.0.1"
    bl http_string
    mov x1, x20
    bl http_same_text
    cbnz x0, 7f
.endif
8:  mov x19, #0
7:  mov x0, x19
    LEAVE

; http_config() -> session configuration without any memory
.p2align 2
http_config:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    CLS x0, NSURLSessionConfiguration
    MSG "ephemeralSessionConfiguration"
    mov x19, x0
    mov x2, #0
    MSG "setHTTPCookieStorage:"
    mov x0, x19
    mov x2, #1                          ; NSHTTPCookieAcceptPolicyNever
    MSG "setHTTPCookieAcceptPolicy:"
    mov x0, x19
    mov w2, #0
    MSG "setHTTPShouldSetCookies:"
    mov x0, x19
    mov x2, #0
    MSG "setURLCache:"
    mov x0, x19
    mov x2, #0
    MSG "setURLCredentialStorage:"
    mov x0, x19
    mov x2, #1                          ; NSURLRequestReloadIgnoringLocalCacheData
    MSG "setRequestCachePolicy:"
    ADR x9, http_timeout
    ldr d0, [x9]
    mov x0, x19
    MSG "setTimeoutIntervalForRequest:"
    ADR x9, http_timeout
    ldr d0, [x9]
    mov x0, x19
    MSG "setTimeoutIntervalForResource:"
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _http_send(cstr method, cstr url, cstr content_type or NULL, cstr bearer or NULL, const u8 *body,
; len, HR *out) -> 0 with status and body, whatever the status is, or -1 without an answer (refused
; URL, no connection, bad certificate, timeout, body over 4 MB or cut off, cancelled). Free
; HR_BODY after a 0. After a -1 HR is all zero. Blocks for at most the timeout. Any number of
; threads may call it at once.
FN _http_send
    ENTER 32
    stp xzr, xzr, [x6]
    str xzr, [x6, #HR_LEN]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    mov x25, x6
    mov w28, #-1                        ; the result
    bl _objc_autoreleasePoolPush
    str x0, [sp, #16]

    cbz x19, 9f
    cbz x20, 9f
    mov x0, x19
    mov w1, #'!'
    bl http_clean
    cbz x0, 9f
    mov x0, x20
    mov w1, #'!'
    bl http_clean
    cbz x0, 9f
    mov x0, x21
    mov w1, #' '
    bl http_clean
    cbz x0, 9f
    mov x0, x22
    mov w1, #' '
    bl http_clean
    cbz x0, 9f
    mov x0, x20
    bl http_url
    cbz x0, 9f
    mov x20, x0

    ; The request
    CLS x0, NSMutableURLRequest
    mov x2, x20
    MSG "requestWithURL:"
    mov x20, x0
    mov w2, #0
    MSG "setHTTPShouldHandleCookies:"
    mov x0, x19
    bl http_string
    mov x2, x0
    mov x0, x20
    MSG "setHTTPMethod:"
    CSTR x0, "minecraft-asm/0.1"
    bl http_string
    mov x2, x0
    mov x0, x20
    CSTR x1, "User-Agent"
    bl http_header
    CSTR x0, "application/json"
    bl http_string
    mov x2, x0
    mov x0, x20
    CSTR x1, "Accept"
    bl http_header
    CSTR x0, "en"                       ; else the system sends the player's own language list
    bl http_string
    mov x2, x0
    mov x0, x20
    CSTR x1, "Accept-Language"
    bl http_header
    cbz x21, 1f
    mov x0, x21
    bl http_string
    mov x2, x0
    mov x0, x20
    CSTR x1, "Content-Type"
    bl http_header
1:  cbz x22, 2f
    CSTR x0, "Bearer "
    bl http_string
    mov x19, x0
    mov x0, x22
    bl http_string
    mov x2, x0
    mov x0, x19
    MSG "stringByAppendingString:"
    mov x2, x0
    mov x0, x20
    CSTR x1, "Authorization"
    bl http_header
2:  cbz x24, 3f
    CLS x0, NSData
    mov x2, x23
    mov x3, x24
    MSG "dataWithBytes:length:"
    mov x2, x0
    mov x0, x20
    MSG "setHTTPBody:"
3:
    ; The delegate and its record
    ADR x0, http_once
    mov x1, #0
    ADR x2, http_make_class
    bl _dispatch_once_f
    adrp x9, http_class@PAGE
    ldr x0, [x9, http_class@PAGEOFF]
    mov x1, #CX_SIZE
    bl _class_createInstance
    cbz x0, 9f
    mov x26, x0
    bl _object_getIndexedIvars
    mov x27, x0
    mov x0, #0
    bl _dispatch_semaphore_create
    str x0, [x27, #CX_SEM]
    cbz x0, 8f

    ; List it, so that _http_cancel_all finds it from here on
    ADR x0, http_lock
    bl _os_unfair_lock_lock
    ADR x9, http_running
    ldr x10, [x9]
    str x10, [x27, #CX_NEXT]
    str x27, [x9]
    ADR x0, http_lock
    bl _os_unfair_lock_unlock

    bl http_config
    mov x2, x0
    CLS x0, NSURLSession
    mov x3, x26
    mov x4, #0
    MSG "sessionWithConfiguration:delegate:delegateQueue:"
    mov x21, x0
    mov x2, x20
    MSG "dataTaskWithRequest:"
    MSG "resume"
    ; Our own deadline as well: the system's two timeouts leave room for retries
    ADR x9, http_timeout
    ldr d0, [x9]
    MOV64 x9, 1000000000
    scvtf d1, x9
    fmul d0, d0, d1
    fcvtzs x1, d0
    mov x0, #0
    bl _dispatch_time
    mov x1, x0
    ldr x0, [x27, #CX_SEM]
    bl _dispatch_semaphore_wait
    mov x22, x0                         ; not 0 after a timeout

    ; Unlist it. After this nobody signals the record any more except the session.
    ADR x0, http_lock
    bl _os_unfair_lock_lock
    ADR x9, http_running
4:  ldr x10, [x9]
    cmp x10, x27
    b.eq 5f
    add x9, x10, #CX_NEXT
    b 4b
5:  ldr x10, [x27, #CX_NEXT]
    str x10, [x9]
    ldr w23, [x27, #CX_CANCEL]
    ADR x0, http_lock
    bl _os_unfair_lock_unlock

    ; Only when the task itself ended may the other fields be read
    orr x9, x22, x23
    cbnz x9, 7f
    ldr w9, [x27, #CX_FAILED]
    cbnz w9, 7f
    ldr w24, [x27, #CX_STATUS]
    cbz w24, 7f
    ldr x0, [x27, #CX_BODY]
    cbnz x0, 6f
    mov x0, #1                          ; an empty body is still a string
    bl _rt_alloc
6:  str xzr, [x27, #CX_BODY]
    str w24, [x25, #HR_STATUS]
    str x0, [x25, #HR_BODY]
    ldr x9, [x27, #CX_LEN]
    str x9, [x25, #HR_LEN]
    mov w28, #0
7:  mov x0, x21
    MSG "invalidateAndCancel"           ; also makes the session let go of the delegate
8:  mov x0, x26
    bl _objc_release
9:  ldr x0, [sp, #16]
    bl _objc_autoreleasePoolPop
    mov w0, w28
    LEAVE

; _http_cancel_all(): every _http_send that is running returns -1 soon. Later calls are unaffected.
; Any thread.
FN _http_cancel_all
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x0, http_lock
    bl _os_unfair_lock_lock
    adrp x9, http_running@PAGE
    ldr x19, [x9, http_running@PAGEOFF]
1:  cbz x19, 2f
    mov w9, #1
    str w9, [x19, #CX_CANCEL]
    ldr x0, [x19, #CX_SEM]
    bl _dispatch_semaphore_signal
    ldr x19, [x19, #CX_NEXT]
    b 1b
2:  ADR x0, http_lock
    bl _os_unfair_lock_unlock
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
