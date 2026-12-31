; Resource packs a server offers: the question to the player, the download, the check of its hash, and the answers for
; the server. After horizon-client/src/server_packs.rs, server_packs/download.rs and game/world/server_packs.rs.
; respack.s puts them above the player's own packs, rpload.s reads everything again.
;
; Any thread:
;   _srp_connect(w0 0 ask / 1 take all / 2 refuse, cstr player's name or 0, const u8 uuid[16] or 0): a new connection. The
;       game asks with every connection (0). Not for a transfer to another server: there everything stays
;   _srp_push(const u8 id[16], cstr url, cstr hash, w3 required, x4 text or 0, x5 its bytes): the packet. The text is only
;       kept for the screen, in whatever form the caller likes
;   _srp_pop(const u8 id[16] or 0 = all)
;   _srp_reply(u8 id[16]) -> w0 the next answer for the server, SRA_*, or -1. Wants to be asked again until -1
;   _srp_can_ask: u32, 1 from the one who shows the question. Without it 0 means refuse: a server waits for the answer
;   _srp_wake: a function(void) or 0, called when there is a new answer. From any thread, must not wait
;   _srp_disconnect(): all of them go, downloads stop
; Main thread:
;   _srp_world(cstr folder of a world): its own resourcepacks/resources.zip, without a question. _srp_disconnect after it
;   _srp_ask(SRQ *out or 0, void *text, x2 room) -> w0 0, or a number: the player is asked. Another number = other
;       contents. The text is cut to the room
;   _srp_answer(w0 1 yes / 0 no) -> w0 1: leave the server, with multiplayer.requiredTexturePrompt.disconnect
;   _srp_progress(SRG *out) -> w0 0, or a number for this download: for the toast
;   _srp_tick(): once a frame; _rl_step does it
;   _srp_busy() -> w0 1 while downloads or a reload are on their way
;
; Nothing here trusts the server: a file is named by numbers only, is at most _srp_max bytes long, is written beside its
; place and gets there only with the right hash. Nothing is sent but what the game itself sends: the player's name and id.
.include "macros.inc"
.include "srvpack.inc"

.set MAXS, 128              ; packs at once; the lists take no more
.set MAXR, 512              ; answers that wait
.set MAXKEEP, 20            ; files that stay in the folder
.set MAXSEEN, 4096          ; files looked at for that
.set PATHCAP, 1280
.set GRACE_NS, 250000000    ; a server that sends its packs again takes the old ones off just before

; SP: one pack
.set SP_ID, 0
.set SP_GEN, 16             ; u64, one for each push
.set SP_URL, 24             ; cstr, owned; 0 for a world's own
.set SP_PATH, 32            ; cstr, owned
.set SP_SHA, 40             ; 40 digits and 0, or just 0
.set SP_REM, 88             ; u8 why it goes: 0 = it stays
.set SP_DL, 89              ; u8 0 wanted, 1 on its way, 2 there
.set SP_ACT, 90             ; u8 0 off, 1 changing, 2 on
.set SP_ACC, 91             ; u8 the player agreed
.set SP_LOAD, 92            ; u8 belongs to the reload that runs
.set SP_UNLOAD, 93
.set SP_SIZE, 96
.set REM_DOWNLOAD, 1
.set REM_RELOAD, 2
.set REM_DECLINED, 3
.set REM_DISCARDED, 4
.set REM_SERVER, 5

; BT: a batch of downloads, from malloc, BT_N BI behind it
.set BT_NEXT, 0
.set BT_N, 8                ; u32
.set BT_CANCEL, 12          ; u32
.set BT_UUID, 16            ; 32 digits or empty
.set BT_NAME, 56
.set BT_SIZE, 128
.set BI_ID, 0
.set BI_GEN, 16
.set BI_URL, 24             ; owned
.set BI_PATH, 32            ; the result, owned
.set BI_SHA, 40
.set BI_SIZE, 88

; SX: one transfer, inside the delegate object
.set SX_SEM, 0
.set SX_CTX, 8              ; CC_SHA1_CTX, 96 bytes
.set SX_LEN, 104            ; bytes so far
.set SX_WANT, 112           ; Content-Length or -1
.set SX_CHECK, 120          ; at this length look at the free space again
.set SX_FD, 128             ; i32
.set SX_STATUS, 132
.set SX_FAIL, 136
.set SX_HOPS, 140
.set SX_SIZE, 144

.set FREE_KEEP, 512 << 20   ; bytes the disk keeps
.set CHECK_STEP, 16 << 20

.data
.p2align 3
.globl _srp_max, _srp_quiet, _srp_wake, _srp_can_ask
_srp_max: .quad 262144000               ; DownloadedPackSource MAX_PACK_SIZE_BYTES
_srp_quiet: .double 30.0                ; seconds without a byte
_srp_wake: .quad 0
sr_longest: .double 3600.0
_srp_can_ask: .long 0

.zerofill __DATA,__bss,sr_lock,4,2
.zerofill __DATA,__bss,sr_woke,4,2          ; an answer came in under the lock
.zerofill __DATA,__bss,sr_update,4,2
.zerofill __DATA,__bss,sr_policy,4,2
.zerofill __DATA,__bss,sr_report,4,2
.zerofill __DATA,__bss,sr_rel,4,2           ; 0 none, 1 a reload runs, 2 one after a failure
.zerofill __DATA,__bss,sr_gen,8,3
.zerofill __DATA,__bss,sr_after,8,3         ; no reload before this time
.zerofill __DATA,__bss,pk,MAXS*SP_SIZE,3
.zerofill __DATA,__bss,npk,4,2
.zerofill __DATA,__bss,ask,MAXS*SP_SIZE,3   ; only id, URL and hash
.zerofill __DATA,__bss,nask,4,2
.zerofill __DATA,__bss,ask_no,4,2
.zerofill __DATA,__bss,ask_open,4,2
.zerofill __DATA,__bss,ask_req,4,2
.zerofill __DATA,__bss,ask_text,8,3
.zerofill __DATA,__bss,ask_len,8,3
.zerofill __DATA,__bss,rq,MAXR*20,3         ; id, u32
.zerofill __DATA,__bss,rq_head,4,2
.zerofill __DATA,__bss,rq_n,4,2
.zerofill __DATA,__bss,me_name,64,3
.zerofill __DATA,__bss,me_uuid,40,3
.zerofill __DATA,__bss,dq_head,8,3          ; to do
.zerofill __DATA,__bss,dq_tail,8,3
.zerofill __DATA,__bss,dd_head,8,3          ; done
.zerofill __DATA,__bss,dd_tail,8,3
.zerofill __DATA,__bss,dq_now,8,3           ; the one being worked on
.zerofill __DATA,__bss,dq_live,4,2          ; there is a thread
.zerofill __DATA,__bss,dq_swept,4,2
.zerofill __DATA,__bss,prog,SRG_SIZE,3      ; bytes and size are written without the lock
.zerofill __DATA,__bss,sr_once,8,3
.zerofill __DATA,__bss,sr_class,8,3

.macro SNP dst, cap, fmt, a=xzr, b=xzr, c=xzr
    stp \c, xzr, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    mov x0, \dst
    mov x1, #\cap
    CSTR x2, "\fmt"
    bl _snprintf
    add sp, sp, #32
.endm
; r = &pk[i]
.macro PKAT r, i
    mov w9, #SP_SIZE
    ADR \r, pk
    umaddl \r, \i, w9, \r
.endm
.text
.p2align 2

lock:
    ADR x0, sr_lock
    b _os_unfair_lock_lock
; unlock(): keeps x0
unlock:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, sr_woke
    ldr w10, [x9]
    str wzr, [x9]
    stp x0, x10, [sp, #16]
    ADR x0, sr_lock
    bl _os_unfair_lock_unlock
    ldr x10, [sp, #24]
    cbz w10, 1f
    ADR x9, _srp_wake
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; dirty(): there is something for the next tick. Leaf, only x9, x10
dirty:
    ADR x9, sr_update
    mov w10, #1
    stlr w10, [x9]
    ret

; report(x0 id, w1 SRA_*). Locked
report:
    ADR x9, sr_report
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, rq_n
    ldr w10, [x9]
    cmp w10, #MAXR
    b.hs 9f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, rq_head
    ldr w9, [x9]
    add w9, w9, w10
    and w9, w9, #MAXR-1
    mov w10, #20
    ADR x11, rq
    umaddl x11, w9, w10, x11
    ldp x9, x10, [x0]
    stp x9, x10, [x11]
    str w1, [x11, #16]
    ADR x9, sr_woke
    mov w10, #1
    str w10, [x9]
9:  ret

FN _srp_reply
    ENTER
    mov x19, x0
    bl lock
    mov w20, #-1
    ADR x9, rq_n
    ldr w10, [x9]
    cbz w10, 1f
    sub w10, w10, #1
    str w10, [x9]
    ADR x9, rq_head
    ldr w10, [x9]
    add w11, w10, #1
    and w11, w11, #MAXR-1
    str w11, [x9]
    mov w12, #20
    ADR x11, rq
    umaddl x11, w10, w12, x11
    ldp x9, x10, [x11]
    stp x9, x10, [x19]
    ldr w20, [x11, #16]
1:  bl unlock
    mov w0, w20
    LEAVE

; hex(x0 bytes, x1 n, x2 out): digits and a 0. Leaf
hex:
    cbz x1, 2f
1:  ldrb w9, [x0], #1
    lsr w10, w9, #4
    and w9, w9, #15
    add w11, w10, #'0'
    add w12, w10, #'a'-10
    cmp w10, #10
    csel w10, w11, w12, lo
    add w11, w9, #'0'
    add w12, w9, #'a'-10
    cmp w9, #10
    csel w9, w11, w12, lo
    strb w10, [x2], #1
    strb w9, [x2], #1
    subs x1, x1, #1
    b.ne 1b
2:  strb wzr, [x2]
    ret

; take_sha(x0 cstr or 0, x1 out[48]): 40 digits in small letters, or nothing (tryParseSha1Hash). Leaf
take_sha:
    strb wzr, [x1]
    cbz x0, 9f
    mov x2, #0
1:  ldrb w9, [x0, x2]
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w9, w9, #0x20
    sub w10, w9, #'a'
    cmp w10, #6
    b.hs 8f
2:  strb w9, [x1, x2]
    add x2, x2, #1
    cmp x2, #40
    b.lo 1b
    ldrb w9, [x0, x2]
    cbnz w9, 8f
    strb wzr, [x1, x2]
9:  ret
8:  strb wzr, [x1]
    ret

; good_url(x0 cstr) -> w0 1: http or https
good_url:
    ENTER
    mov x19, x0
    CSTR x1, "http:"
    mov x2, #5
    bl _strncasecmp
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "https:"
    mov x2, #6
    bl _strncasecmp
1:  cmp w0, #0
    cset w0, eq
    LEAVE

; ---------------------------------------------------------------- the packs of the server

; accept(x0 SP*). Locked
accept:
    mov w9, #1
    strb w9, [x0, #SP_ACC]
    mov w1, #SRA_ACCEPTED
    b report

; push(x0 id, x1 url, owned from now on, or 0, x2 sha, x3 path, owned, or 0). Locked
push:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ADR x23, sr_policy
    ldr w23, [x23]
    mov w1, #SRA_DECLINED
    cmp w23, #2
    b.eq 8f
    ADR x24, npk
    ldr w25, [x24]
    mov w1, #SRA_FAILED_DOWNLOAD
    cmp w25, #MAXS
    b.hs 8f
    ADR x9, pk                      ; the same one again takes the place of the old one
    ldp x10, x11, [x19]
    mov w12, w25
1:  cbz w12, 3f
    sub w12, w12, #1
    ldp x13, x14, [x9, #SP_ID]
    cmp x13, x10
    ccmp x14, x11, #0, eq
    b.ne 2f
    ldrb w13, [x9, #SP_REM]
    cbnz w13, 2f
    mov w13, #REM_SERVER
    strb w13, [x9, #SP_REM]
2:  add x9, x9, #SP_SIZE
    b 1b
3:  PKAT x26, w25
    add w25, w25, #1
    str w25, [x24]
    mov x0, x26
    mov x1, #SP_SIZE
    bl _bzero
    ldp x10, x11, [x19]
    stp x10, x11, [x26, #SP_ID]
    ADR x9, sr_gen
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    str x10, [x26, #SP_GEN]
    stp x20, x22, [x26, #SP_URL]
    cbz x22, 4f
    mov w9, #2
    strb w9, [x26, #SP_DL]
4:  cbz x21, 5f
    add x0, x26, #SP_SHA
    mov x1, x21
    mov x2, #41
    bl _memcpy
5:  cmp w23, #1
    b.ne 6f
    mov x0, x26
    bl accept
6:  bl dirty
    LEAVE
8:  mov x0, x19
    bl report
    mov x0, x20
    bl _free
    mov x0, x22
    bl _free
    LEAVE

; ask_clear(): no question. Locked
ask_clear:
    ENTER
    ADR x19, nask
    ldr w20, [x19]
    str wzr, [x19]
    ADR x21, ask
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x21, #SP_URL]
    bl _free
    add x21, x21, #SP_SIZE
    b 1b
2:  ADR x19, ask_text
    ldr x0, [x19]
    str xzr, [x19]
    bl _free
    ADR x9, ask_len
    str xzr, [x9]
    ADR x9, ask_open
    str wzr, [x9]
    LEAVE

FN _srp_push
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov w22, w3
    mov x23, x4
    mov x24, x5
    mov x0, x2
    mov x1, sp
    bl take_sha
    bl lock
    mov x0, x20
    bl good_url
    cbnz w0, 1f
    mov x0, x19
    mov w1, #SRA_INVALID_URL
    bl report
    b 9f
1:  mov x0, x20
    bl _strdup
    mov x20, x0
    ADR x9, sr_policy
    ldr w9, [x9]
    cbz w9, 3f
    cbz w22, 2f
    cmp w9, #2
    b.eq 3f
2:  mov x0, x19
    mov x1, x20
    mov x2, sp
    mov x3, #0
    bl push
    b 9f
3:  ADR x10, _srp_can_ask
    ldr w10, [x10]
    cbnz w10, 35f
    mov x0, x19
    mov w1, #SRA_DECLINED
    bl report
    mov x0, x20
    bl _free
    b 9f
35: ; one question for all that come before the answer
    ADR x25, nask
    ldr w26, [x25]
    cmp w26, #MAXS
    b.lo 4f
    mov x0, x19
    mov w1, #SRA_FAILED_DOWNLOAD
    bl report
    mov x0, x20
    bl _free
    b 9f
4:  mov w9, #SP_SIZE
    ADR x10, ask
    umaddl x10, w26, w9, x10
    add w26, w26, #1
    str w26, [x25]
    ldp x11, x12, [x19]
    stp x11, x12, [x10, #SP_ID]
    str x20, [x10, #SP_URL]
    add x0, x10, #SP_SHA
    mov x1, sp
    mov x2, #41
    bl _memcpy
    ADR x9, ask_req
    str w22, [x9]
    ADR x25, ask_text
    ldr x0, [x25]
    str xzr, [x25]
    bl _free
    ADR x26, ask_len
    str xzr, [x26]
    cbz x23, 5f
    cbz x24, 5f
    mov x0, x24
    bl _malloc
    cbz x0, 5f
    str x0, [x25]
    str x24, [x26]
    mov x1, x23
    mov x2, x24
    bl _memcpy
5:  ADR x9, ask_open
    mov w10, #1
    str w10, [x9]
    ADR x9, ask_no
    ldr w10, [x9]
    add w10, w10, #1
    orr w10, w10, #1                ; never 0
    str w10, [x9]
9:  bl unlock
    mov w0, #0                      ; net.s: there is somebody who answers
    LEAVE

; later(): a server that takes packs off may send them again at once
later:
    ENTER
    bl _rt_time_ns
    MOV32 x9, GRACE_NS
    add x0, x0, x9
    ADR x9, sr_after
    str x0, [x9]
    bl dirty
    LEAVE

; pop_all(). Locked
pop_all:
    ADR x9, npk
    ldr w10, [x9]
    ADR x9, pk
1:  cbz w10, 3f
    sub w10, w10, #1
    ldrb w11, [x9, #SP_REM]
    cbnz w11, 2f
    mov w11, #REM_SERVER
    strb w11, [x9, #SP_REM]
2:  add x9, x9, #SP_SIZE
    b 1b
3:  b dirty

FN _srp_pop
    ENTER
    mov x19, x0
    bl lock
    cbnz x19, 1f
    bl pop_all
    b 8f
1:  ADR x9, npk
    ldr w10, [x9]
    ADR x9, pk
    ldp x11, x12, [x19]
2:  cbz w10, 9f
    sub w10, w10, #1
    ldp x13, x14, [x9, #SP_ID]
    ldrb w15, [x9, #SP_REM]
    cmp x13, x11
    ccmp x14, x12, #0, eq
    ccmp w15, #0, #0, eq
    b.eq 3f
    add x9, x9, #SP_SIZE
    b 2b
3:  mov w10, #REM_SERVER
    strb w10, [x9, #SP_REM]
8:  bl later
9:  bl unlock
    LEAVE

; allow(), reject(): what the player said counts for all. Locked
allow:
    ENTER
    ADR x9, sr_policy
    mov w10, #1
    str w10, [x9]
    ADR x19, npk
    ldr w19, [x19]
    ADR x20, pk
1:  cbz w19, 3f
    sub w19, w19, #1
    ldrb w9, [x20, #SP_ACC]
    ldrb w10, [x20, #SP_REM]
    orr w9, w9, w10
    cbnz w9, 2f
    mov x0, x20
    bl accept
2:  add x20, x20, #SP_SIZE
    b 1b
3:  bl dirty
    LEAVE
reject:
    ADR x9, sr_policy
    mov w10, #2
    str w10, [x9]
    ADR x9, npk
    ldr w10, [x9]
    ADR x9, pk
1:  cbz w10, 3f
    sub w10, w10, #1
    ldrb w11, [x9, #SP_ACC]
    ldrb w12, [x9, #SP_REM]
    orr w11, w11, w12
    cbnz w11, 2f
    mov w11, #REM_DECLINED
    strb w11, [x9, #SP_REM]
2:  add x9, x9, #SP_SIZE
    b 1b
3:  b dirty

FN _srp_connect
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    bl lock
    bl ask_clear
    ADR x9, sr_report
    mov w10, #1
    str w10, [x9]
    ADR x9, rq_n
    str wzr, [x9]
    ADR x22, me_name
    strb wzr, [x22]
    cbz x20, 2f
    mov x0, x22                     ; a name that could change the request is left out
    mov x1, x20
    mov x2, #64
    bl _strlcpy
    mov x9, x22
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    sub w10, w10, #0x21
    cmp w10, #0x5e
    b.lo 1b
    strb wzr, [x22]
2:  ADR x2, me_uuid
    strb wzr, [x2]
    cbz x21, 3f
    mov x0, x21
    mov x1, #16
    bl hex
3:  cmp w19, #1
    b.eq 4f
    b.hi 5f
    ADR x9, sr_policy
    str wzr, [x9]
    b 9f
4:  bl allow
    b 9f
5:  bl reject
9:  bl unlock
    LEAVE

FN _srp_disconnect
    ENTER
    bl lock
    bl ask_clear
    bl pop_all
    ADR x9, sr_report
    str wzr, [x9]
    ADR x9, rq_n
    str wzr, [x9]
    ADR x9, sr_policy
    str wzr, [x9]
    ADR x9, sr_after
    str xzr, [x9]
    mov w10, #1                     ; nobody waits for the downloads any more
    ADR x9, dq_now
    ldr x9, [x9]
    cbz x9, 1f
    str w10, [x9, #BT_CANCEL]
1:  ADR x9, dq_head
2:  ldr x9, [x9]
    cbz x9, 3f
    str w10, [x9, #BT_CANCEL]
    b 2b                            ; BT_NEXT is at 0
3:  ADR x9, prog+SRG_STATE
    str wzr, [x9]
    bl unlock
    LEAVE

.section __TEXT,__const
world_id: .byte 0x64,0x0a,0x6a,0x92,0xb6,0xcb,0x48,0xa0,0xb3,0x91,0x83,0x15,0x86,0x50,0x03,0x59
.text
FN _srp_world
    ENTER PATHCAP+144
    mov x19, x0
    add x20, sp, #144
    SNP x20, PATHCAP, "%s/resourcepacks/resources.zip", x19
    mov x0, x20
    mov x1, sp
    bl _lstat
    cbnz w0, 9f
    ldrh w9, [sp, #4]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 9f
    bl lock
    bl ask_clear
    ADR x9, sr_report
    str wzr, [x9]
    bl allow
    mov x0, x20
    bl _strdup
    mov x3, x0
    ADR x0, world_id
    mov x1, #0
    mov x2, #0
    bl push
    bl unlock
9:  LEAVE

FN _srp_ask
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl lock
    mov w22, #0
    ADR x9, ask_open
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, ask_no
    ldr w22, [x9]
    cbz x19, 9f
    ADR x9, ask_req
    ldr w9, [x9]
    str w9, [x19, #SRQ_REQUIRED]
    ADR x9, nask
    ldr w9, [x9]
    str w9, [x19, #SRQ_COUNT]
    ADR x9, ask_len
    ldr x2, [x9]
    str x2, [x19, #SRQ_LEN]
    cbz x20, 9f
    cmp x2, x21
    csel x2, x2, x21, lo
    cbz x2, 9f
    ADR x9, ask_text
    ldr x1, [x9]
    mov x0, x20
    bl _memcpy
9:  bl unlock
    mov w0, w22
    LEAVE

FN _srp_answer
    ENTER
    mov w19, w0
    mov w20, #0
    bl lock
    ADR x9, ask_open
    ldr w9, [x9]
    cbz w9, 9f
    cbz w19, 1f
    bl allow
    b 2f
1:  bl reject
    ADR x9, ask_req
    ldr w20, [x9]
    cbnz w20, 8f                    ; the server gets no answer: the player leaves
2:  ADR x21, nask
    ldr w22, [x21]
    str wzr, [x21]                  ; push takes the texts over
    ADR x23, ask
3:  cbz w22, 8f
    sub w22, w22, #1
    mov x0, x23
    ldr x1, [x23, #SP_URL]
    add x2, x23, #SP_SHA
    mov x3, #0
    bl push
    add x23, x23, #SP_SIZE
    b 3b
8:  bl ask_clear
9:  bl unlock
    cmp w20, #0
    cset w0, ne
    LEAVE

FN _srp_progress
    ENTER
    mov x19, x0
    bl lock
    ADR x9, prog
    ldp x10, x11, [x9]
    stp x10, x11, [x19]
    ldp x10, x11, [x9, #16]
    stp x10, x11, [x19, #16]
    ldr w20, [x9, #SRG_NO]
    ldr w9, [x9, #SRG_STATE]
    cmp w9, #0
    csel w20, wzr, w20, eq
    bl unlock
    mov w0, w20
    LEAVE

; ---------------------------------------------------------------- once a frame

; wanted(x0 SP*) -> w0 1. Leaf, only w9
wanted:
    ldrb w9, [x0, #SP_REM]
    cbnz w9, 1f
    ldrb w9, [x0, #SP_ACC]
    cbz w9, 1f
    ldrb w9, [x0, #SP_DL]
    cmp w9, #2
    cset w0, eq
    ret
1:  mov w0, #0
    ret

; remove(x0 SP*, w1 REM_*): the first reason counts. Leaf, only w9
remove:
    ldrb w9, [x0, #SP_REM]
    cbnz w9, 1f
    strb w1, [x0, #SP_REM]
1:  ret

FN _srp_tick
    ENTER
    ADR x9, sr_update
    ldar w9, [x9]
    ADR x10, sr_rel
    ldr w10, [x10]
    orr w9, w9, w10
    cbz w9, 99f
    bl _rl_state
    mov w19, w0                     ; packs are being read, for whomever
    bl lock
    ADR x9, sr_rel
    ldr w9, [x9]
    cbnz w9, 1f
    bl _rl_server_failed            ; another reload found them useless
    cbz w0, 2f
    bl all_failed
    b 2f
1:  cbnz w19, 2f
    bl _rl_server_failed
    eor w0, w0, #1
    bl reloaded
2:  ADR x20, dd_head
    ldr x21, [x20]
    cbz x21, 3f
    ldr x9, [x21, #BT_NEXT]
    str x9, [x20]
    mov x0, x21
    bl downloaded
    b 2b
3:  ADR x9, sr_update
    str wzr, [x9]
    bl start_downloads
    cbnz w0, 7f                     ; some are still coming
    ADR x9, sr_rel
    ldr w9, [x9]
    cbnz w9, 7f                     ; it wakes us when it ends
    bl _rl_state
    cbnz w0, 5f
    bl _rt_time_ns
    ADR x9, sr_after
    ldr x9, [x9]
    cmp x0, x9
    b.lo 5f
    bl keep_loaded
    bl reload_if_needed
    b 7f
5:  bl dirty                        ; look again with the next frame
7:  bl sweep
    bl unlock
99: LEAVE

FN _srp_busy
    ENTER
    bl lock
    ADR x9, sr_update
    ldr w9, [x9]
    ADR x10, sr_rel
    ldr w10, [x10]
    orr w9, w9, w10
    ADR x10, dq_live
    ldr w10, [x10]
    orr w9, w9, w10
    cmp w9, #0
    cset w0, ne
    bl unlock
    LEAVE

; start_downloads() -> w0 1 when an accepted pack is not there yet. Locked
start_downloads:
    ENTER
    ADR x19, npk
    ldr w19, [x19]
    mov w20, #0                     ; not there
    mov w21, #0                     ; to ask for
    ADR x22, pk
    mov w23, w19
1:  cbz w23, 3f
    sub w23, w23, #1
    ldrb w9, [x22, #SP_REM]
    cbnz w9, 2f
    ldrb w9, [x22, #SP_ACC]
    cbz w9, 2f
    ldrb w9, [x22, #SP_DL]
    cmp w9, #2
    b.eq 2f
    mov w20, #1
    cmp w9, #0
    cinc w21, w21, eq
2:  add x22, x22, #SP_SIZE
    b 1b
3:  cbz w21, 9f
    mov w9, #BI_SIZE
    umull x0, w21, w9
    add x0, x0, #BT_SIZE
    bl _rt_alloc
    mov x24, x0
    str w21, [x24, #BT_N]
    add x0, x24, #BT_UUID
    ADR x1, me_uuid
    mov x2, #33
    bl _strlcpy
    add x0, x24, #BT_NAME
    ADR x1, me_name
    mov x2, #64
    bl _strlcpy
    add x25, x24, #BT_SIZE
    ADR x22, pk
4:  cbz w19, 6f
    sub w19, w19, #1
    ldrb w9, [x22, #SP_REM]
    ldrb w10, [x22, #SP_DL]
    orr w9, w9, w10
    ldrb w10, [x22, #SP_ACC]
    eor w10, w10, #1
    orr w9, w9, w10
    cbnz w9, 5f
    mov w9, #1
    strb w9, [x22, #SP_DL]
    ldp x9, x10, [x22, #SP_ID]
    stp x9, x10, [x25, #BI_ID]
    ldr x9, [x22, #SP_GEN]
    str x9, [x25, #BI_GEN]
    ldr x0, [x22, #SP_URL]
    bl _strdup
    str x0, [x25, #BI_URL]
    add x0, x25, #BI_SHA
    add x1, x22, #SP_SHA
    mov x2, #41
    bl _memcpy
    add x25, x25, #BI_SIZE
5:  add x22, x22, #SP_SIZE
    b 4b
6:  mov x0, x24
    ADR x1, dq_head
    bl enqueue
    ADR x21, dq_live
    ldr w9, [x21]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x21]
    sub sp, sp, #16
    mov x0, sp
    mov x1, #0
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    mov w22, w0
    ldr x0, [sp]
    add sp, sp, #16
    cbnz w22, 7f
    bl _pthread_detach
    b 9f
7:  str wzr, [x21]                  ; no thread: all of them failed
    ADR x9, dq_head
    ldr x0, [x9]
    stp xzr, xzr, [x9]
    ADR x1, dd_head
    bl enqueue
    bl dirty
9:  mov w0, w20
    LEAVE

; enqueue(x0 BT*, x1 the queue's head, its tail follows). Locked, leaf
enqueue:
    str xzr, [x0, #BT_NEXT]
    ldp x9, x10, [x1]
    cbz x9, 1f
    str x0, [x10, #BT_NEXT]
    str x0, [x1, #8]
    ret
1:  stp x0, x0, [x1]
    ret

; downloaded(x0 BT*): its results, and frees it. Locked. A batch is told apart by the pushes it was made for: what a server
; replaced or took off meanwhile changes nothing for the others
downloaded:
    ENTER
    mov x19, x0
    ldr w20, [x19, #BT_N]
    ldr w9, [x19, #BT_CANCEL]
    cbnz w9, 6f
    add x21, x19, #BT_SIZE
    mov w22, w20
    mov w23, #0                     ; one that is still wanted failed
1:  cbz w22, 3f
    sub w22, w22, #1
    ldr x0, [x21, #BI_GEN]
    bl by_gen
    cbz x0, 2f
    ldr x9, [x21, #BI_PATH]
    cbz x9, 15f
    mov w10, #2
    strb w10, [x0, #SP_DL]
    str x9, [x0, #SP_PATH]
    str xzr, [x21, #BI_PATH]
    b 2f
15: ldrb w9, [x0, #SP_REM]
    cbnz w9, 2f
    mov w1, #REM_DOWNLOAD
    bl remove
    mov w23, #1
2:  add x21, x21, #BI_SIZE
    b 1b
3:  cbz w23, 4f                     ; one failed: none of the new ones is used
    ADR x9, npk
    ldr w22, [x9]
    ADR x0, pk
35: cbz w22, 4f
    sub w22, w22, #1
    ldrb w9, [x0, #SP_ACT]
    cmp w9, #2
    b.eq 36f
    mov w1, #REM_DISCARDED
    bl remove
36: add x0, x0, #SP_SIZE
    b 35b
4:  add x21, x19, #BT_SIZE          ; what is there and stays
    mov w22, w20
5:  cbz w22, 6f
    sub w22, w22, #1
    ldr x0, [x21, #BI_GEN]
    bl by_gen
    cbz x0, 55f
    ldrb w9, [x0, #SP_REM]
    ldrb w10, [x0, #SP_DL]
    cmp w10, #2
    ccmp w9, #0, #0, eq
    b.ne 55f
    mov w1, #SRA_DOWNLOADED
    bl report
55: add x21, x21, #BI_SIZE
    b 5b
6:  add x21, x19, #BT_SIZE
7:  cbz w20, 8f
    sub w20, w20, #1
    ldp x0, x22, [x21, #BI_URL]
    bl _free
    mov x0, x22
    bl _free
    add x21, x21, #BI_SIZE
    b 7b
8:  mov x0, x19
    bl _rt_free
    bl dirty
    LEAVE

; by_gen(x0) -> x0 SP* or 0. Leaf
by_gen:
    ADR x9, npk
    ldr w10, [x9]
    ADR x9, pk
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr x11, [x9, #SP_GEN]
    cmp x11, x0
    b.eq 3f
    add x9, x9, #SP_SIZE
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret

; keep_loaded(): the server sent the very files again that are on (Horizon's own rule, for #29072): nothing to read. Locked
keep_loaded:
    ENTER
    ADR x19, npk
    ldr w19, [x19]
    ADR x20, pk
    mov w9, #SP_SIZE
    umaddl x21, w19, w9, x20        ; the end
    mov x22, x20                    ; the next one that is on
    mov x23, x20                    ; the next one that is wanted
1:  cmp x22, x21
    b.hs 2f
    ldrb w9, [x22, #SP_ACT]
    cmp w9, #2
    b.eq 2f
    add x22, x22, #SP_SIZE
    b 1b
2:  cmp x23, x21
    b.hs 3f
    mov x0, x23
    bl wanted
    cbnz w0, 25f
    add x23, x23, #SP_SIZE
    b 2b
25: ldr x9, [x23, #SP_URL]          ; a world's own file may have been edited
    cbnz x9, 3f
    ldrb w9, [x23, #SP_ACT]
    cmp w9, #2
    b.ne 9f
3:  cmp x22, x21
    b.hs 4f
    cmp x23, x21
    b.hs 9f
    ldp x9, x10, [x22, #SP_ID]
    ldp x11, x12, [x23, #SP_ID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 9f
    ldr x0, [x22, #SP_PATH]
    ldr x1, [x23, #SP_PATH]
    bl _strcmp
    cbnz w0, 9f
    add x22, x22, #SP_SIZE
    add x23, x23, #SP_SIZE
    b 1b
4:  cmp x23, x21
    b.lo 9f
    mov w24, #0                     ; the same: hand over
    mov x22, x20
5:  cmp x22, x21
    b.hs 6f
    mov x0, x22
    bl wanted
    ldrb w9, [x22, #SP_ACT]
    lsl w10, w0, #1
    strb w10, [x22, #SP_ACT]
    cbz w0, 55f
    cmp w9, #2
    cinc w24, w24, ne
55: add x22, x22, #SP_SIZE
    b 5b
6:  cbz w24, 9f
    mov x22, x20
7:  cmp x22, x21
    b.hs 9f
    ldrb w9, [x22, #SP_ACT]
    cbz w9, 75f
    mov x0, x22
    mov w1, #SRA_LOADED
    bl report
75: add x22, x22, #SP_SIZE
    b 7b
9:  LEAVE

; reload_if_needed(). Locked, no reload runs
reload_if_needed:
    ENTER
    ADR x19, npk
    ldr w19, [x19]
    ADR x20, pk
    mov w21, #0                     ; something changes
    mov x22, x20
    mov w23, w19
1:  cbz w23, 3f
    sub w23, w23, #1
    mov x0, x22
    bl wanted
    ldrb w9, [x22, #SP_ACT]
    cmp w9, #2
    cset w10, eq
    bic w11, w10, w0                ; on, but not wanted
    strb w0, [x22, #SP_LOAD]
    strb w11, [x22, #SP_UNLOAD]
    eor w10, w10, w0
    orr w21, w21, w10
    cbz w10, 2f
    mov w9, #1
    strb w9, [x22, #SP_ACT]
2:  add x22, x22, #SP_SIZE
    b 1b
3:  cbz w21, 9f
    ADR x9, sr_rel
    mov w10, #1
    str w10, [x9]
    bl start_reload
9:  LEAVE

; start_reload(): with the packs that have SP_LOAD, in their order. Locked
.set SL_ID, 384
start_reload:
    ENTER
    mov w9, #MAXS                   ; {path, id} and the ids
    mov w10, #16+SL_ID
    umull x0, w9, w10
    bl _rt_alloc
    mov x19, x0
    add x20, x19, #MAXS*16
    mov w21, #0
    ADR x22, npk
    ldr w22, [x22]
    ADR x23, pk
1:  cbz w22, 3f
    sub w22, w22, #1
    ldrb w9, [x23, #SP_LOAD]
    cbz w9, 2f
    mov x0, x20
    CSTR x1, "server/"
    bl _strcpy
    mov x0, x23
    mov x1, #16
    add x2, x20, #7
    bl hex
    mov w9, #'/'
    strb w9, [x20, #39]
    ldr x24, [x23, #SP_PATH]
    mov x0, x24
    mov w1, #'/'
    bl _strrchr
    cmp x0, #0
    csinc x1, x24, x0, eq           ; behind it
    add x0, x20, #40
    mov x2, #SL_ID-40
    bl _strlcpy
    add x9, x19, x21, lsl #4
    stp x24, x20, [x9]
    add x20, x20, #SL_ID
    add w21, w21, #1
2:  add x23, x23, #SP_SIZE
    b 1b
3:  mov x0, x19
    mov w1, w21
    bl _rp_server
    mov w24, w0
    mov x0, x19
    bl _rt_free
    cbnz w24, 4f
    bl _rl_start
    LEAVE
4:  CSTR x0, "a resource pack of the server has no readable pack.mcmeta, none of the new ones is used\n"
    bl _rt_log
    mov w0, #0
    bl reloaded
    LEAVE

; reloaded(w0 1 = it worked). Locked. After a first failure what was on before is read again
reloaded:
    ENTER
    mov w19, w0
    ADR x20, sr_rel
    ldr w21, [x20]
    ADR x22, npk
    ldr w22, [x22]
    ADR x23, pk
    bl dirty
    cbz w19, 3f
    str wzr, [x20]
1:  cbz w22, 9f
    sub w22, w22, #1
    ldrb w9, [x23, #SP_LOAD]
    cbz w9, 2f
    mov w9, #2
    strb w9, [x23, #SP_ACT]
    ldrb w9, [x23, #SP_REM]
    cbnz w9, 25f
    mov x0, x23
    mov w1, #SRA_LOADED
    bl report
    b 25f
2:  ldrb w9, [x23, #SP_UNLOAD]
    cbz w9, 25f
    strb wzr, [x23, #SP_ACT]
25: strh wzr, [x23, #SP_LOAD]
    add x23, x23, #SP_SIZE
    b 1b
3:  cmp w21, #2
    b.eq 7f
4:  cbz w22, 6f
    sub w22, w22, #1
    strh wzr, [x23, #SP_LOAD]
    ldrb w9, [x23, #SP_ACT]
    mov x0, x23
    mov w1, #REM_DISCARDED
    cbz w9, 45f
    cmp w9, #2
    b.eq 5f
    strb wzr, [x23, #SP_ACT]
    mov w1, #REM_RELOAD
45: bl remove
    b 55f
5:  mov w9, #1
    strb w9, [x23, #SP_LOAD]
55: add x23, x23, #SP_SIZE
    b 4b
6:  mov w9, #2
    str w9, [x20]
    bl start_reload
    b 9f
7:  str wzr, [x20]                  ; again: none of the server's
    bl all_failed
    bl _rp_servers
    cbz w0, 9f
    mov x0, #0
    mov w1, #0
    bl _rp_server
    bl _rl_start
9:  LEAVE

; all_failed(): none of them is on, and none will be. Locked
all_failed:
    ENTER
    ADR x19, npk
    ldr w19, [x19]
    ADR x20, pk
1:  cbz w19, 3f
    sub w19, w19, #1
    ldrb w9, [x20, #SP_ACT]
    cbz w9, 2f
    strb wzr, [x20, #SP_ACT]
    mov x0, x20
    mov w1, #REM_RELOAD
    bl remove
2:  strh wzr, [x20, #SP_LOAD]
    add x20, x20, #SP_SIZE
    b 1b
3:  bl dirty
    LEAVE

; sweep(): forgets those that are gone, and tells the server why. Locked
.section __TEXT,__const
rem_reply: .byte 0, SRA_FAILED_DOWNLOAD, SRA_FAILED_RELOAD, SRA_DECLINED, SRA_DISCARDED, 0
.text
sweep:
    ENTER
    ADR x19, npk
    ldr w20, [x19]
    ADR x21, pk
    mov x22, x21                    ; where the next one goes
    mov w23, #0
1:  cbz w20, 5f
    sub w20, w20, #1
    ldrb w9, [x21, #SP_ACT]
    ldrb w10, [x21, #SP_REM]
    cbnz w9, 3f
    cbz w10, 3f
    ADR x11, rem_reply
    ldrb w1, [x11, w10, uxtw]
    cbz w1, 2f
    mov x0, x21
    bl report
2:  ldp x0, x24, [x21, #SP_URL]
    bl _free
    mov x0, x24
    bl _free
    b 4f
3:  add w23, w23, #1
    cmp x21, x22
    b.eq 35f
    mov x0, x22
    mov x1, x21
    mov x2, #SP_SIZE
    bl _memcpy
35: add x22, x22, #SP_SIZE
4:  add x21, x21, #SP_SIZE
    b 1b
5:  str w23, [x19]
    LEAVE

; ---------------------------------------------------------------- the download thread

worker:
    ENTER PATHCAP
    CSTR x0, "resource pack download"
    bl _pthread_setname_np
1:  bl lock
    ADR x19, dq_head
    ldr x20, [x19]
    ADR x21, dq_now
    str x20, [x21]
    cbnz x20, 2f
    ADR x9, dq_live
    str wzr, [x9]
    bl unlock
    mov x0, #0
    LEAVE
2:  ldr x9, [x20, #BT_NEXT]
    str x9, [x19]
    ADR x22, prog
    ldr w23, [x20, #BT_N]
    ldr w9, [x22, #SRG_NO]
    add w9, w9, #1
    orr w9, w9, #1
    str w9, [x22, #SRG_NO]
    stp wzr, w23, [x22, #SRG_COUNT] ; and SRG_TOTAL
    str wzr, [x22, #SRG_FAILED]
    mov w9, #SRGS_LOADING
    ldr w10, [x20, #BT_CANCEL]
    cmp w10, #0
    csel w9, w9, wzr, eq
    str w9, [x22, #SRG_STATE]
    bl unlock
    ADR x9, dq_swept
    ldr w10, [x9]
    cbnz w10, 3f
    mov w10, #1
    str w10, [x9]
    mov x24, sp
    mov x0, x24
    bl folder
    mov x0, x24
    bl clean
3:  add x24, x20, #BT_SIZE
    mov w25, #0                     ; failed
4:  cbz w23, 6f
    sub w23, w23, #1
    bl lock
    ldr w9, [x22, #SRG_COUNT]
    add w9, w9, #1
    str w9, [x22, #SRG_COUNT]
    mov x9, #-1
    stp x9, x9, [x22, #SRG_BYTES]   ; no answer yet
    bl unlock
    mov x0, #0
    ldr w9, [x20, #BT_CANCEL]
    cbnz w9, 5f
    mov x0, x20
    mov x1, x24
    bl fetch
5:  str x0, [x24, #BI_PATH]
    cmp x0, #0
    cinc w25, w25, eq
    add x24, x24, #BI_SIZE
    b 4b
6:  bl lock
    str xzr, [x21]
    str w25, [x22, #SRG_FAILED]
    ldr w9, [x20, #BT_CANCEL]
    cbnz w9, 7f
    cmp w25, #0
    mov w9, #SRGS_DONE
    mov w10, #SRGS_FAILED
    csel w9, w9, w10, eq
    str w9, [x22, #SRG_STATE]
7:  mov x0, x20
    ADR x1, dd_head
    bl enqueue
    bl dirty
    bl unlock
    b 1b

; folder(x0 out[PATHCAP]): downloads/ beside resourcepacks/
folder:
    ENTER
    mov x19, x0
    bl _rp_folder
    mov x1, x0
    mov x0, x19
    mov x2, #PATHCAP-128
    bl _strlcpy
    mov x0, x19
    mov w1, #'/'
    bl _strrchr
    cmp x0, #0
    csel x0, x19, x0, eq
    CSTR x1, "/downloads"
    bl _strcpy
    LEAVE

; hash_file(x0 path, x1 out[41]) -> w0 0, or -1: not a file
hash_file:
    ENTER 256                       ; 0 context, 96 digest, 112 stat
    mov x19, x1
    MOV32 w1, 0x1000100             ; O_CLOEXEC | O_NOFOLLOW
    bl _open
    mov w20, w0
    tbnz w0, #31, 9f
    mov w21, #-1
    add x1, sp, #112
    bl _fstat
    cbnz w0, 8f
    ldrh w9, [sp, #116]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 8f
    mov x0, #0x10000
    bl _malloc
    mov x22, x0
    cbz x0, 8f
    mov x0, sp
    bl _CC_SHA1_Init
1:  mov w0, w20
    mov x1, x22
    mov x2, #0x10000
    bl _read
    cmp x0, #0
    b.lt 7f
    b.eq 2f
    mov x2, x0
    mov x1, x22
    mov x0, sp
    bl _CC_SHA1_Update
    b 1b
2:  add x0, sp, #96
    mov x1, sp
    bl _CC_SHA1_Final
    add x0, sp, #96
    mov x1, #20
    mov x2, x19
    bl hex
    mov w21, #0
7:  mov x0, x22
    bl _free
8:  mov w0, w20
    bl _close
    mov w0, w21
    LEAVE
9:  mov w0, #-1
    LEAVE

; fetch(x0 BT*, x1 BI*) -> x0 malloc'd path of the pack, or 0
.set FT_SUM, 0
.set FT_DIR, 64
.set FT_FILE, FT_DIR+PATHCAP
.set FT_TMP, FT_FILE+PATHCAP
fetch:
    ENTER FT_TMP+PATHCAP
    mov x19, x0
    mov x20, x1
    add x21, sp, #FT_DIR
    mov x0, x21
    bl folder
    mov x0, x21
    bl _strlen
    add x22, x21, x0                ; /xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
    mov w9, #'/'
    strb w9, [x22], #1
    mov x23, #0
1:  add x0, x20, x23
    mov x1, #1
    mov x2, x22
    bl hex
    add x22, x22, #2
    add x23, x23, #1
    cmp x23, #16
    b.hs 2f
    mov w9, #0x550                  ; behind bytes 4, 6, 8 and 10
    lsr w9, w9, w23
    tbz w9, #0, 1b
    mov w9, #'-'
    strb w9, [x22], #1
    b 1b
2:  add x24, sp, #FT_FILE
    ldrb w9, [x20, #BI_SHA]
    cbz w9, 3f
    add x25, x20, #BI_SHA
    SNP x24, PATHCAP, "%s/%s", x21, x25
    mov x0, x24
    mov x1, sp
    bl hash_file
    cbnz w0, 3f
    mov x0, sp
    mov x1, x25
    bl _strcmp
    cbz w0, 8f                      ; it is here already
    CSTR x0, "a resource pack in downloads/ is damaged and is fetched again\n"
    bl _rt_log
    mov x0, x24
    bl _unlink
3:  mov x0, x21
    bl _rt_mkdirs
    mov x0, sp
    mov x1, #8
    bl _arc4random_buf
    ldr x23, [sp]
    add x26, sp, #FT_TMP
    SNP x26, PATHCAP, "%s/download%016llx.tmp", x21, x23
    sub sp, sp, #16
    mov w9, #0600
    str x9, [sp]
    mov x0, x26
    MOV32 w1, 0x1000B01             ; O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC
    bl _open
    add sp, sp, #16
    mov w27, w0
    tbnz w0, #31, 7f
    mov x0, x19
    ldr x1, [x20, #BI_URL]
    mov w2, w27
    mov x3, sp
    bl pull
    mov w28, w0
    mov w0, w27
    bl _close
    orr w28, w28, w0
    cbnz w28, 6f
    ldrb w9, [x20, #BI_SHA]
    cbz w9, 4f
    mov x0, sp
    add x1, x20, #BI_SHA
    bl _strcmp
    cbz w0, 4f
    CSTR x0, "a resource pack of the server has another hash than it said and is thrown away\n"
    bl _rt_log
    b 65f
4:  mov x25, sp
    SNP x24, PATHCAP, "%s/%s", x21, x25
    mov x0, x26
    mov x1, x24
    bl _rename
    cbnz w0, 6f
    b 9f
6:  CSTR x0, "a resource pack of the server could not be downloaded\n"
    bl _rt_log
65: mov x0, x26
    bl _unlink
7:  mov x0, x21
    bl _rmdir                       ; only when it is empty
    mov x0, #0
    LEAVE
8:  mov x0, x24                     ; used now: it stays longest
    mov x1, #0
    bl _utimes
9:  mov x0, x24
    bl _strdup
    LEAVE

; clean(x0 downloads/): only the files that are most worth keeping stay: the newest, and one of each pack before a second
; of any (DownloadCacheCleaner). It touches nothing that does not look like our own.
.set CF_PATH, 0
.set CF_TIME, 8
.set CF_DIR, 16                     ; u32 length of the folder's part
.set CF_RANK, 20
.set CF_SIZE, 24
clean:
    ENTER PATHCAP*2+144
    mov x19, x0
    bl _opendir
    cbz x0, 9f
    mov x20, x0
    mov w9, #CF_SIZE
    MOV32 w10, MAXSEEN
    umull x0, w9, w10
    bl _malloc
    mov x21, x0
    mov w22, #0
    cbz x0, 8f
1:  mov x0, x20
    bl _readdir
    cbz x0, 4f
    ldrh w9, [x0, #18]
    cmp w9, #36
    b.ne 1b
    add x23, x0, #21
    add x24, sp, #144
    SNP x24, PATHCAP, "%s/%s", x19, x23
    mov x0, x24
    bl _strlen
    mov x25, x0
    mov x0, x24
    bl _opendir
    cbz x0, 1b
    mov x23, x0
2:  mov x0, x23
    bl _readdir
    cbz x0, 3f
    ldrh w9, [x0, #18]
    cmp w9, #40                     ; a hash
    ccmp w9, #28, #4, ne            ; download0123456789abcdef.tmp
    b.ne 2b
    add x26, x0, #21
    add x27, sp, #144+PATHCAP
    SNP x27, PATHCAP, "%s/%s", x24, x26
    mov x0, x27
    mov x1, sp
    bl _lstat
    cbnz w0, 2b
    ldrh w9, [sp, #4]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 2b
    cmp w22, #MAXSEEN
    b.hs 2b
    mov x0, x27
    bl _strdup
    mov w9, #CF_SIZE
    umaddl x10, w22, w9, x21
    str x0, [x10, #CF_PATH]
    ldp x11, x12, [sp, #48]         ; st_mtimespec
    MOV32 w13, 1000000000
    madd x11, x11, x13, x12
    str x11, [x10, #CF_TIME]
    str w25, [x10, #CF_DIR]
    str wzr, [x10, #CF_RANK]
    add w22, w22, #1
    b 2b
3:  mov x0, x23
    bl _closedir
    b 1b
4:  cmp w22, #MAXKEEP
    b.ls 7f
    mov x0, x21
    mov w1, w22
    mov x2, #CF_SIZE
    ADR x3, by_folder
    bl _qsort
    mov w23, #1                     ; the place in its folder, 0 = the newest
    add x24, x21, #CF_SIZE
5:  ldur w2, [x24, #CF_DIR-CF_SIZE]
    ldr w9, [x24, #CF_DIR]
    cmp w9, w2
    b.ne 55f
    ldr x0, [x24, #CF_PATH]
    ldur x1, [x24, #CF_PATH-CF_SIZE]
    bl _strncmp
    cbnz w0, 55f
    ldur w9, [x24, #CF_RANK-CF_SIZE]
    add w9, w9, #1
    str w9, [x24, #CF_RANK]
55: add x24, x24, #CF_SIZE
    add w23, w23, #1
    cmp w23, w22
    b.lo 5b
    mov x0, x21
    mov w1, w22
    mov x2, #CF_SIZE
    ADR x3, by_worth
    bl _qsort
    sub w23, w22, #MAXKEEP
    mov x24, x21
6:  ldr x0, [x24, #CF_PATH]
    bl _unlink
    ldr w9, [x24, #CF_RANK]
    cbnz w9, 65f
    ldr x0, [x24, #CF_PATH]
    ldr w9, [x24, #CF_DIR]
    strb wzr, [x0, x9]
    bl _rmdir
65: add x24, x24, #CF_SIZE
    subs w23, w23, #1
    b.ne 6b
7:  mov x24, x21
75: cbz w22, 76f
    sub w22, w22, #1
    ldr x0, [x24], #CF_SIZE
    bl _free
    b 75b
76: mov x0, x21
    bl _free
8:  mov x0, x20
    bl _closedir
9:  LEAVE
; by folder, there the newest first
by_folder:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w2, [x19, #CF_DIR]          ; all as long
    ldr x0, [x19]
    ldr x1, [x20]
    bl _strncmp
    cbnz w0, 9f
    ldr x9, [x19, #CF_TIME]
    ldr x10, [x20, #CF_TIME]
    cmp x10, x9
    cset w0, gt
    csinv w0, w0, wzr, ge
9:  LEAVE
; the highest place first, there the oldest
by_worth:
    ldr w9, [x0, #CF_RANK]
    ldr w10, [x1, #CF_RANK]
    cmp w10, w9
    b.ne 1f
    ldr x10, [x0, #CF_TIME]
    ldr x9, [x1, #CF_TIME]
    cmp x10, x9
1:  cset w0, gt
    csinv w0, w0, wzr, ge
    ret

; ---------------------------------------------------------------- the transfer. NSURLSession, as in http.s; here into a file

str: ; str(x0 cstr) -> NSString
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    ldp x29, x30, [sp], #16
    ret

; header(x0 request, x1 cstr name, x2 cstr value)
header:
    ENTER
    mov x19, x0
    mov x20, x2
    mov x0, x1
    bl str
    mov x21, x0
    mov x0, x20
    bl str
    mov x2, x0
    mov x3, x21
    cbz x2, 1f
    mov x0, x19
    MSG "setValue:forHTTPHeaderField:"
1:  LEAVE

.macro METHOD name, types, imp
    CSTR x0, "\name"
    bl _sel_registerName
    mov x1, x0
    mov x0, x19
    ADR x2, \imp
    CSTR x3, "\types"
    bl _class_addMethod
.endm
make_class:
    ENTER
    CLS x0, NSObject
    CSTR x1, "MCASMPackDelegate"
    mov x2, #0
    bl _objc_allocateClassPair
    mov x19, x0
    METHOD "URLSession:dataTask:didReceiveResponse:completionHandler:", "v@:@@@@?", on_response
    METHOD "URLSession:dataTask:didReceiveData:", "v@:@@@", on_data
    METHOD "URLSession:task:didCompleteWithError:", "v@:@@@", on_done
    METHOD "URLSession:task:willPerformHTTPRedirection:newRequest:completionHandler:", "v@:@@@@@?", on_redirect
    METHOD "dealloc", "v@:", on_dealloc
    mov x0, x19
    bl _objc_registerClassPair
    ADR x9, sr_class
    str x19, [x9]
    LEAVE

on_dealloc:
    ENTER
    mov x19, x0
    bl _object_getIndexedIvars
    ldr x0, [x0, #SX_SEM]
    cbz x0, 1f
    bl _dispatch_release
1:  mov x0, x19
    bl _object_dispose
    LEAVE

; Only an answer 200 that is not too long is read at all
on_response:
    ENTER
    mov x19, x4
    mov x20, x5
    bl _object_getIndexedIvars
    mov x21, x0
    mov x0, x19
    MSG "statusCode"
    str w0, [x21, #SX_STATUS]
    mov x0, x19
    MSG "expectedContentLength"
    str x0, [x21, #SX_WANT]
    mov x22, #0                     ; NSURLSessionResponseCancel
    ldr w9, [x21, #SX_STATUS]
    cmp w9, #200
    b.ne 1f
    ADR x9, _srp_max
    ldr x9, [x9]
    cmp x0, x9
    b.gt 1f
    ADR x9, prog
    str x0, [x9, #SRG_BYTES+8]      ; its size
    str xzr, [x9, #SRG_BYTES]
    mov x0, x21
    bl room
    cbnz w0, 1f
    mov x22, #1
1:  cbnz x22, 2f
    mov w9, #1
    str w9, [x21, #SX_FAIL]
2:  mov x0, x20
    mov x1, x22
    ldr x9, [x20, #16]
    blr x9
    LEAVE

; room(x0 SX*) -> w0 0, or -1 when the disk would get too full
room:
    ENTER 2176
    mov x19, x0
    ldr x9, [x19, #SX_LEN]
    MOV32 x10, CHECK_STEP
    add x9, x9, x10
    str x9, [x19, #SX_CHECK]
    ldr w0, [x19, #SX_FD]
    mov x1, sp
    bl _fstatfs
    cbnz w0, 9f
    ldr w9, [sp]                    ; f_bsize
    ldr x10, [sp, #24]              ; f_bavail
    mul x9, x9, x10
    ldp x10, x11, [x19, #SX_LEN]    ; what is still to come
    subs x11, x11, x10
    csel x11, x11, xzr, gt
    MOV32 x10, FREE_KEEP
    add x11, x11, x10
    mov w0, #0
    cmp x9, x11
    b.hs 1f
    CSTR x0, "too little free space for the server's resource pack\n"
    bl _rt_log
9:  mov w0, #-1
1:  LEAVE

on_data:
    ENTER
    mov x21, x3                     ; task
    mov x22, x4                     ; data
    bl _object_getIndexedIvars
    mov x19, x0
    ldr w9, [x19, #SX_FAIL]
    cbnz w9, 9f
    mov x0, x22
    MSG "length"
    mov x23, x0
    ldr x24, [x19, #SX_LEN]
    add x24, x24, x23
    ADR x9, _srp_max
    ldr x9, [x9]
    cmp x24, x9
    b.hi 8f
    mov x0, x22
    MSG "bytes"
    mov x25, x0
    add x0, x19, #SX_CTX
    mov x1, x25
    mov w2, w23
    bl _CC_SHA1_Update
    mov x26, x23
1:  cbz x26, 2f
    ldr w0, [x19, #SX_FD]
    mov x1, x25
    mov x2, x26
    bl _write
    cmp x0, #0
    b.le 15f
    add x25, x25, x0
    sub x26, x26, x0
    b 1b
15: bl ___error
    ldr w9, [x0]
    cmp w9, #4                      ; EINTR
    b.eq 1b
    b 8f
2:  str x24, [x19, #SX_LEN]
    ADR x9, prog
    str x24, [x9, #SRG_BYTES]
    ldr x9, [x19, #SX_CHECK]
    cmp x24, x9
    b.lo 9f
    mov x0, x19
    bl room
    cbz w0, 9f
8:  mov w9, #1
    str w9, [x19, #SX_FAIL]
    mov x0, x21
    MSG "cancel"
9:  LEAVE

on_done:
    ENTER
    mov x19, x4
    bl _object_getIndexedIvars
    mov x20, x0
    cbz x19, 1f
    mov w9, #1
    str w9, [x20, #SX_FAIL]
1:  ldr x0, [x20, #SX_SEM]
    bl _dispatch_semaphore_signal
    LEAVE

; Five times at most, and only to http and https
on_redirect:
    ENTER
    mov x19, x5
    mov x20, x6
    bl _object_getIndexedIvars
    mov x21, x0
    ldr w9, [x21, #SX_HOPS]
    add w9, w9, #1
    str w9, [x21, #SX_HOPS]
    cmp w9, #5
    b.hi 7f
    mov x0, x19
    MSG "URL"
    MSG "absoluteString"
    MSG "UTF8String"
    cbz x0, 7f
    bl good_url
    cbnz w0, 8f
7:  mov x19, #0                     ; the 3xx itself is the answer then
8:  mov x0, x20
    mov x1, x19
    ldr x9, [x20, #16]
    blr x9
    LEAVE

; pull(x0 BT*, x1 url, w2 fd, x3 out[41]) -> w0 0 with the hash of what is in the file, or -1. Stops when BT_CANCEL is set
pull:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w28, #-1
    bl _objc_autoreleasePoolPush
    str x0, [sp, #24]
    mov x0, x20
    bl str
    cbz x0, 9f
    mov x2, x0
    CLS x0, NSURL
    MSG "URLWithString:"
    cbz x0, 9f
    mov x2, x0
    CLS x0, NSMutableURLRequest
    MSG "requestWithURL:"
    cbz x0, 9f
    mov x20, x0
    mov w2, #0
    MSG "setHTTPShouldHandleCookies:"
.macro HEAD name, value
    mov x0, x20
    CSTR x1, "\name"
    CSTR x2, "\value"
    bl header
.endm
    HEAD "X-Minecraft-Version", "26.4.1"        ; horizon-core/src/version.rs
    HEAD "X-Minecraft-Version-ID", "26.4.1"
    HEAD "X-Minecraft-Pack-Format", "104.0"
    HEAD "User-Agent", "Minecraft Java/26.4.1"
    HEAD "Accept", "*/*"
    HEAD "Accept-Language", "en"                ; else the system sends the player's own languages
    HEAD "Accept-Encoding", "identity"          ; the hash is that of the file
    ldrb w9, [x19, #BT_NAME]
    cbz w9, 1f
    mov x0, x20
    CSTR x1, "X-Minecraft-Username"
    add x2, x19, #BT_NAME
    bl header
1:  ldrb w9, [x19, #BT_UUID]
    cbz w9, 2f
    mov x0, x20
    CSTR x1, "X-Minecraft-UUID"
    add x2, x19, #BT_UUID
    bl header
2:  ADR x0, sr_once
    mov x1, #0
    ADR x2, make_class
    bl _dispatch_once_f
    ADR x9, sr_class
    ldr x0, [x9]
    mov x1, #SX_SIZE
    bl _class_createInstance
    cbz x0, 9f
    mov x26, x0
    bl _object_getIndexedIvars
    mov x27, x0
    str w21, [x27, #SX_FD]
    add x0, x27, #SX_CTX
    bl _CC_SHA1_Init
    mov x0, #0
    bl _dispatch_semaphore_create
    str x0, [x27, #SX_SEM]
    cbz x0, 8f
    CLS x0, NSURLSessionConfiguration
    MSG "ephemeralSessionConfiguration"
    mov x24, x0
    mov x2, #0
    MSG "setHTTPCookieStorage:"
    mov x0, x24
    mov x2, #1                      ; NSHTTPCookieAcceptPolicyNever
    MSG "setHTTPCookieAcceptPolicy:"
    mov x0, x24
    mov w2, #0
    MSG "setHTTPShouldSetCookies:"
    mov x0, x24
    mov x2, #0
    MSG "setURLCache:"
    mov x0, x24
    mov x2, #0
    MSG "setURLCredentialStorage:"
    ADR x9, _srp_quiet
    ldr d0, [x9]
    mov x0, x24
    MSG "setTimeoutIntervalForRequest:"
    ADR x9, sr_longest
    ldr d0, [x9]
    mov x0, x24
    MSG "setTimeoutIntervalForResource:"
    CLS x0, NSURLSession
    mov x2, x24
    mov x3, x26
    mov x4, #0
    MSG "sessionWithConfiguration:delegate:delegateQueue:"
    mov x23, x0
    cbz x0, 8f
    mov x2, x20
    MSG "dataTaskWithRequest:"
    mov x25, x0
    MSG "resume"
    mov w24, #0                     ; told to stop
3:  mov x0, #0
    MOV32 x1, 50000000
    bl _dispatch_time
    mov x1, x0
    ldr x0, [x27, #SX_SEM]
    bl _dispatch_semaphore_wait
    cbz x0, 4f                      ; it always ends with on_done, and nothing touches the file after that
    cbnz w24, 3b
    ldr w9, [x19, #BT_CANCEL]
    cbz w9, 3b
    mov w24, #1
    mov x0, x25
    MSG "cancel"
    b 3b
4:  ldr w9, [x27, #SX_FAIL]
    cbnz w9, 7f
    ldr w9, [x27, #SX_STATUS]
    cmp w9, #200
    b.ne 7f
    ldp x9, x10, [x27, #SX_LEN]
    cmp x9, x10                     ; cut off
    b.lt 7f
    mov x0, sp
    add x1, x27, #SX_CTX
    bl _CC_SHA1_Final
    mov x0, sp
    mov x1, #20
    mov x2, x22
    bl hex
    mov w28, #0
7:  mov x0, x23
    MSG "invalidateAndCancel"
8:  mov x0, x26
    bl _objc_release
9:  ldr x0, [sp, #24]
    bl _objc_autoreleasePoolPop
    mov w0, w28
    LEAVE
