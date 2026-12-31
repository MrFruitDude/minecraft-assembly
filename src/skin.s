; Skins and capes of players and of player heads: which picture a profile names, its download in the
; background, and the 64 x 64 pixels to draw. Knows nothing of the renderer. docs/PARITY-skin.md.
; Sources: horizon-client-render/src/skins.rs, horizon-client/src/game/network/remote/skins.rs.
;
; Pictures come over HTTPS from textures.minecraft.net alone. A request holds the address of a picture, or, for a
; head that has only a name or an id, that name or id. Never anything about the account that plays.
; Everything here belongs to the main thread except the worker functions, which touch their own JO, the
; list of finished ones (sk_lock) and the services' addresses (sk_discm).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; SO: what to draw. The pixels are good until the next _skin_frame; copy them then
.set SO_SKIN, 0         ; const u8* 64 x 64 RGBA, or 0: the default skin SO_DEF
.set SO_SKINID, 8       ; u32 never used twice, for the copies on the GPU
.set SO_DEF, 12         ; u32 0..8 slim/NAME, 9..17 wide/NAME in the order of tab_list.rs default_skin
.set SO_SLIM, 16        ; u32 1 = slim arms
.set SO_CAPEID, 20
.set SO_CAPE, 24        ; const u8* the same, a cape in the upper half, or 0: none
.set SO_SIZE, 32

; TX: one picture
.set TX_STATE, 0        ; u32
.set TXS_FREE, 0
.set TXS_PENDING, 1
.set TXS_READY, 2
.set TXS_FAILED, 3
.set TX_ID, 4           ; u32 as SO_SKINID
.set TX_KIND, 8         ; u32
.set KIND_SKIN, 0
.set KIND_CAPE, 1
.set KIND_ELYTRA, 2
.set KIND_PATCH, 3      ; from the game's own pictures
.set JOB_KEYS, 4
.set JOB_PROFILE, 5
.set TX_NEXT, 12        ; u32 number + 1 in the same chain
.set TX_USED, 16        ; u32 frame
.set TX_PIX, 24
.set TX_RETRY, 32       ; u64 ns
.set TX_HASH, 40        ; SHA-1
.set TX_SIZE, 64

; ST: one profile as it was sent, taken apart once
.set ST_NEXT, 0         ; u32 number + 1
.set ST_USED, 4         ; u32 frame, 0 = free
.set ST_HASH, 8
.set ST_KEY, 16         ; malloc'd copy
.set ST_KLEN, 24        ; u32
.set ST_KIND, 28        ; u32
.set STK_PROPS, 256     ; the property list of a player's list entry
.set STK_VALUE, 257     ; a textures property's value alone
.set STK_WIRE, 258      ; minecraft:profile as a server sends it
                        ; below 256: NBT of that type
.set ST_VAL, 32         ; the textures property: pointers into ST_KEY
.set ST_SIG, 40         ; 0 = unsigned
.set ST_VLEN, 48        ; u32
.set ST_SLEN, 52        ; u32
.set ST_URL, 56         ; malloc'd cstr[3] by KIND_*, or 0
.set ST_TX, 80          ; {u32 number, u32 TX_ID}[3]
.set ST_SLIM, 104       ; u32
.set ST_SIGNED, 108     ; u32 0 no, 1 yes, 2 not known yet
.set ST_ID, 112         ; u64[2] most, least: whose default skin
.set ST_DYN, 128        ; u32 0, DYN_NAME or DYN_ID: to be asked for at the services
.set DYN_NAME, 1
.set DYN_ID, 2
.set ST_MODEL, 132      ; u32 0, 1 slim, 2 wide: the profile's own word
.set ST_PATCH, 136      ; malloc'd "namespace:path", or 0
.set ST_PTX, 144        ; {u32, u32} for it
.set ST_NAME, 152       ; cstr
.set ST_SIZE, 176

; RS: a profile the services were asked for
.set RS_STATE, 0        ; u32 0 free, 1 pending, 2 answered
.set RS_ID, 4           ; u32
.set RS_USED, 8         ; ns
.set RS_VAL, 16         ; malloc'd cstr, or 0: none
.set RS_DYN, 24
.set RS_UUID, 32
.set RS_NAME, 48
.set RS_SIZE, 72

; JO: work for one thread
.set JO_NEXT, 0
.set JO_KIND, 8
.set JO_AT, 12          ; u32 number of the TX or RS
.set JO_ID, 16          ; u32 its id
.set JO_OK, 20
.set JO_OUT, 24         ; pixels, value or the keys
.set JO_UUID, 32        ; for a profile: RS_UUID, or RS_NAME in JO_URL when JO_DYN is DYN_NAME
.set JO_DYN, 48
.set JO_NKEYS, 52
.set JO_URL, 56
.set URL_MAX, 768
.set JO_SIZE, JO_URL + URL_MAX

.set KP_UUID, 0
.set KP_PTR, 16
.set KP_LEN, 24
.set KP_SIZE, 32

.set MAX_TX, 1024               ; skins.rs MAX_SKIN_IMAGES
.set MAX_ST, 1024
.set MAX_KEYBYTES, 8 << 20      ; what the copies in ST_KEY may take together
.set MAX_KEY, 1 << 20
.set MAX_RS, 256                ; skins.rs MAX_PROFILES
.set MAX_KP, 256
.set MAX_JOBS, 16               ; skins.rs BOUNDS.downloads and MAX_FETCHES, each
.set MAX_PKEYS, 16
.set BUDGET, 8                  ; profiles taken apart or checked in one frame
.set RETRY_S, 60                ; skins.rs retry_after
.set PROFILE_S, 600             ; skins.rs PROFILE_TTL
.set SKIN_BYTES, 64*64*4
.set MAX_SIDE, 2048             ; skins.rs MAX_SKIN_IMAGE_SIDE
.set DEF_STEVE, 6               ; slim/steve

; nbt.s, netbuf.s, play.s, http.s
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set RB_PTR, 0
.set RB_END, 8
.set RB_SIZE, 32
.set PI_UUID, 8
.set PI_PROPS, 112
.set PI_PROPLEN, 120
.set HR_STATUS, 0
.set HR_BODY, 8
.set HR_LEN, 16
.set HR_SIZE, 24

.zerofill __DATA,__bss,sk_tx,MAX_TX*TX_SIZE,4
.zerofill __DATA,__bss,sk_st,MAX_ST*ST_SIZE,4
.zerofill __DATA,__bss,sk_rs,MAX_RS*RS_SIZE,4
.zerofill __DATA,__bss,sk_kp,MAX_KP*KP_SIZE,4
.zerofill __DATA,__bss,sk_txh,1024*4,4
.zerofill __DATA,__bss,sk_sth,1024*4,4
.zerofill __DATA,__bss,sk_acc,ST_SIZE,4         ; the skin and cape the sign-in named, ST_USED 1 when there
.zerofill __DATA,__bss,sk_pkeys,MAX_PKEYS*8,3   ; SecKeyRef[]
.zerofill __DATA,__bss,sk_npkeys,4,2
.zerofill __DATA,__bss,sk_keystate,4,2          ; 0 not asked, 1 asked, 2 there, 3 failed
.zerofill __DATA,__bss,sk_keyretry,8,3
.zerofill __DATA,__bss,sk_on,4,2
.zerofill __DATA,__bss,sk_frame,4,2
.zerofill __DATA,__bss,sk_budget,4,2
.zerofill __DATA,__bss,sk_nextid,4,2
.zerofill __DATA,__bss,sk_ntex,4,2              ; pictures on their way
.zerofill __DATA,__bss,sk_nprof,4,2             ; and profiles
.zerofill __DATA,__bss,sk_keybytes,8,3
.zerofill __DATA,__bss,sk_nextkp,4,2
.zerofill __DATA,__bss,sk_ctype,4,2             ; id of minecraft:profile + 1
.zerofill __DATA,__bss,sk_lock,4,2
.zerofill __DATA,__bss,sk_post,16,3             ; the account's answer on its way to the main thread, under sk_lock
.zerofill __DATA,__bss,sk_done,8,3              ; JO list, under sk_lock
.zerofill __DATA,__bss,sk_disc,4,2              ; 1 when sk_uris are there
.zerofill __DATA,__bss,sk_uris,3*URL_MAX,4      ; getPublicKeys, getByName, getProfileById
.data
.p2align 3
sk_discm: .quad 0x32AAABA7              ; PTHREAD_MUTEX_INITIALIZER, around sk_disc and the writing of sk_uris
    .space 56
.ifdef TEST_ENDPOINTS
.globl _skin_test_port, _skin_test_retry, _skin_test_forget, _skin_test_read
.data
.p2align 3
_skin_test_port: .quad 0        ; no port, no request: never the real servers instead
_skin_test_retry: .quad RETRY_S * 1000000000
_skin_test_read: .quad _assets_read
.endif
.text

.macro LDW r, s
    adrp \r, \s@PAGE
    ldr \r, [\r, \s@PAGEOFF]
.endm
.macro LDG w, x, s              ; w = the u32 s, x a scratch register
    adrp \x, \s@PAGE
    ldr \w, [\x, \s@PAGEOFF]
.endm
.macro LOCK
    ADR x0, sk_lock
    bl _os_unfair_lock_lock
.endm
.macro UNLOCK
    ADR x0, sk_lock
    bl _os_unfair_lock_unlock
.endm

; ---------------------------------------------------------------- small readers
; Lvar(x0 at, x1 end) -> w2 a VarInt, x0 behind it or 0
.p2align 2
Lvar:
    mov w2, #0
    mov w3, #0
1:  cmp x0, x1
    b.hs 9f
    ldrb w4, [x0], #1
    and w5, w4, #0x7f
    lsl w5, w5, w3
    orr w2, w2, w5
    tbz w4, #7, 2f
    add w3, w3, #7
    cmp w3, #35
    b.lo 1b
9:  mov x0, #0
2:  ret
; Lwstr(x0 at, x1 end) -> x2 text, w3 bytes, x0 behind it or 0
Lwstr:
    mov x15, x30
    bl Lvar
    cbz x0, 1f
    sub x4, x1, x0
    tbnz w2, #31, 2f
    cmp x4, w2, uxtw
    b.lo 2f
    mov w3, w2
    mov x2, x0
    add x0, x0, w3, uxtw
1:  ret x15
2:  mov x0, #0
    ret x15
; Lwbool(x0 at, x1 end) -> w2, x0 behind it or 0
Lwbool:
    cmp x0, x1
    b.hs 1f
    ldrb w2, [x0], #1
    ret
1:  mov x0, #0
    ret

; Lis(x0 text, w1 bytes, x2 cstr) -> w0 1 when they are the same. Leaf, clobbers x9, x10
Lis:
    cbz w1, 2f
    ldrb w9, [x0], #1
    ldrb w10, [x2], #1
    sub w1, w1, #1
    cmp w9, w10
    b.ne 3f
    cbnz w10, Lis
3:  mov w0, #0
    ret
2:  ldrb w10, [x2]
    cmp w10, #0
    cset w0, eq
    ret

; Lcopy(x0 text, w1 bytes) -> malloc'd cstr
Lcopy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add w0, w1, #1
    bl _rt_alloc
    ldp x1, x2, [sp, #16]
    mov w2, w2
    bl _memcpy
    ldp x29, x30, [sp], #32
    ret

; Lbase64(x0 text, w1 bytes, x2 u64 *len) -> malloc'd bytes and a NUL, or 0. java.util.Base64: the '=' at the end
; complete or left out, spare bits ignored (skins.rs base64_decode)
Lbase64:
    ENTER
    mov x19, x0
    mov w21, w1
    mov x20, x2
    str xzr, [x20]
    mov w22, #0
1:  cbz w21, 2f
    add x9, x19, w21, uxtw
    ldurb w9, [x9, #-1]
    cmp w9, #'='
    b.ne 2f
    sub w21, w21, #1
    add w22, w22, #1
    cmp w22, #2
    b.ls 1b
    b 8f
2:  and w9, w21, #3
    cmp w9, #1
    b.eq 8f
    cbz w22, 3f
    add w10, w9, w22
    cmp w10, #4
    b.ne 8f
3:  add w0, w21, #4
    bl _rt_alloc
    mov x23, x0
    mov x26, x0
    mov w24, #0
    mov w25, #0
4:  cbz w21, 6f
    ldrb w9, [x19], #1
    sub w21, w21, #1
    sub w10, w9, #'A'
    cmp w10, #26
    b.lo 5f
    sub w10, w9, #'a'
    cmp w10, #26
    add w10, w10, #26
    b.lo 5f
    sub w10, w9, #'0'
    cmp w10, #10
    add w10, w10, #52
    b.lo 5f
    mov w10, #62
    cmp w9, #'+'
    b.eq 5f
    mov w10, #63
    cmp w9, #'/'
    b.ne 7f
5:  orr w24, w10, w24, lsl #6
    add w25, w25, #6
    cmp w25, #8
    b.lo 4b
    sub w25, w25, #8
    lsr w9, w24, w25
    strb w9, [x26], #1
    b 4b
6:  sub x9, x26, x23
    str x9, [x20]
    strb wzr, [x26]
    mov x0, x23
    LEAVE
7:  mov x0, x23
    bl _free
8:  mov x0, #0
    LEAVE

; Lmember(x0 at, x1 end) -> x0 behind the next member of a JSON object or 0 at its end, x2 key, w3 its bytes,
; x4 value, w5 its bytes. The text is known to be valid. x0 starts behind the '{'. Leaf
Lmember:
    mov w9, #0
1:  cmp x0, x1
    b.hs 9f
    ldrb w9, [x0], #1
    cmp w9, #'}'
    b.eq 9f
    cmp w9, #'"'
    b.ne 1b
    mov x2, x0
2:  ldrb w9, [x0], #1
    cmp w9, #'\\'
    b.ne 3f
    add x0, x0, #1
    b 2b
3:  cmp w9, #'"'
    b.ne 2b
    sub x3, x0, x2
    sub w3, w3, #1
4:  ldrb w9, [x0], #1               ; the colon and white space
    cmp w9, #':'
    b.eq 4b
    cmp w9, #' '
    b.ls 4b
    sub x0, x0, #1
    mov x4, x0
    mov w10, #0                     ; open containers
5:  cmp x0, x1
    b.hs 8f
    ldrb w9, [x0]
    cmp w9, #'"'
    b.eq 6f
    cmp w9, #','
    ccmp w10, #0, #0, eq
    b.eq 8f
    orr w11, w9, #0x20              ; [ { and ] }
    cmp w11, #'{'
    cinc w10, w10, eq
    cmp w11, #'}'
    b.ne 7f
    cbz w10, 8f
    sub w10, w10, #1
7:  add x0, x0, #1
    b 5b
6:  add x0, x0, #1                  ; a string
    ldrb w9, [x0]
    cmp w9, #'\\'
    b.ne 61f
    add x0, x0, #1
    b 6b
61: cmp w9, #'"'
    b.ne 6b
    b 7b
8:  sub x5, x0, x4
    ret
9:  mov x0, #0
    ret

; Lurl(x0 cstr) -> malloc'd https address of the picture, or 0 when it is outside textures.minecraft.net/texture/.
; Production's validUris (skins.rs TEXTURE_URIS) allow http as well; https is what is asked for then
Lurl:
    ENTER
    mov x19, x0
    CSTR x1, "https://textures.minecraft.net/texture/"
    mov x2, #39
    bl _strncmp
    add x20, x19, #39
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "http://textures.minecraft.net/texture/"
    mov x2, #38
    bl _strncmp
    add x20, x19, #38
    cbz w0, 1f
    mov x0, #0
    LEAVE
1:  mov x0, x20
    bl _strlen
    mov x21, x0
    add x0, x0, #40
    bl _rt_alloc
    mov x22, x0
    CSTR x1, "https://textures.minecraft.net/texture/"
    mov x2, #39
    bl _memcpy
    add x0, x22, #39
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov x0, x22
    LEAVE

; Lsha(x0 text, w1 bytes, x2 u8 out[20]): SHA-1 of the text's UTF-16 units (skins.rs location_of). ASCII, 1023 at most
Lsha:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #2048
    mov w9, #1023
    cmp w1, w9
    csel w1, w1, w9, lo
    mov x9, sp
    lsl w10, w1, #1
1:  cbz w1, 2f
    ldrb w11, [x0], #1
    strh w11, [x9], #2
    sub w1, w1, #1
    b 1b
2:  mov x0, sp
    mov w1, w10
    bl _CC_SHA1
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; _skin_hash(cstr url, u8 out[20]): MinecraftProfileTexture.getHash, the base name of the address, as the SHA-1 the
; texture manager names it by (skins.rs texture_hash)
FN _skin_hash
    mov x2, x1
    mov x9, x0
1:  ldrb w10, [x9]                  ; behind "://"
    cbz w10, 3f
    add x9, x9, #1
    cmp w10, #'/'
    b.ne 1b
    ldrb w10, [x9]
    cmp w10, #'/'
    b.ne 1b
    add x0, x9, #1
3:  mov x9, x0
    mov x11, #0                     ; the last dot
    mov w12, #0                     ; in the path
4:  ldrb w10, [x9]
    cbz w10, 6f
    cmp w10, #'?'
    b.eq 6f
    cmp w10, #'#'
    b.eq 6f
    add x9, x9, #1
    cmp w10, #'.'
    b.ne 5f
    sub x11, x9, #1
5:  cmp w10, #'/'
    mov w13, #'\\'
    ccmp w10, w13, #4, ne
    b.ne 4b
    mov x0, x9
    mov x11, #0
    mov w12, #1
    b 4b
6:  cbnz w12, 7f                    ; no path: an empty name
    mov x0, x9
    mov x11, x9
7:  cmp x11, #0
    csel x9, x9, x11, eq
    sub x1, x9, x0
    b Lsha

; Luuid(x0 text, w1 bytes, x2 u64 out[2]) -> w0 1: 32 hex digits, dashes anywhere (auth.rs parse_uuid). Leaf
Luuid:
    mov x9, #0
    mov x10, #0
    mov w11, #0
1:  cbz w1, 3f
    ldrb w12, [x0], #1
    sub w1, w1, #1
    cmp w12, #'-'
    b.eq 1b
    sub w13, w12, #'0'
    cmp w13, #10
    b.lo 2f
    orr w12, w12, #0x20
    sub w13, w12, #'a'
    cmp w13, #6
    b.hs 4f
    add w13, w13, #10
2:  extr x9, x9, x10, #60
    orr x10, x13, x10, lsl #4
    add w11, w11, #1
    b 1b
3:  cmp w11, #32
    b.ne 4f
    stp x9, x10, [x2]
    mov w0, #1
    ret
4:  mov w0, #0
    ret

; Lgood_name(x0 cstr) -> w0 1: StringUtil.isValidPlayerName, and not empty. Leaf
Lgood_name:
    mov w10, #0
1:  ldrb w9, [x0, x10]
    cbz w9, 2f
    sub w11, w9, #33
    cmp w11, #126-33
    b.hi 3f
    add x10, x10, #1
    cmp w10, #16
    b.ls 1b
3:  mov w0, #0
    ret
2:  cmp w10, #0
    cset w0, ne
    ret

; ---------------------------------------------------------------- pictures
; _skin_legacy(const u8 *rgba, w1 height 32 or 64) -> malloc'd 64 x 64: skins.rs process_legacy_skin. MT
FN _skin_legacy
    ENTER
    mov x19, x0
    mov w20, w1
    mov w0, #SKIN_BYTES
    bl _rt_alloc
    mov x21, x0
    mov x1, x19
    lsl w2, w20, #8
    bl _memcpy
    cmp w20, #32
    b.ne 4f
    ADR x9, legacy_rects
    mov w10, #12
1:  ldrsb w11, [x9], #1             ; sx sy ox oy w h
    ldrsb w12, [x9], #1
    ldrsb w13, [x9], #1
    ldrsb w14, [x9], #1
    ldrsb w15, [x9], #1
    ldrsb w16, [x9], #1
    add w13, w13, w11               ; target
    add w14, w14, w12
    add w13, w13, w15
    sub w13, w13, #1                ; its right edge: mirrored
2:  add x0, x21, x12, lsl #8
    add x0, x0, w11, uxtw #2
    add x1, x21, x14, lsl #8
    add x1, x1, w13, uxtw #2
    mov w2, w15
3:  ldr w3, [x0], #4
    str w3, [x1], #-4
    subs w2, w2, #1
    b.ne 3b
    add w12, w12, #1
    add w14, w14, #1
    subs w16, w16, #1
    b.ne 2b
    subs w10, w10, #1
    b.ne 1b
4:  mov w0, #0
    mov w1, #0
    mov w2, #32
    mov w3, #16
    mov w4, #255
    bl Lalpha
    cmp w20, #32
    b.ne 7f
    add x0, x21, #32*4              ; doNotchTransparencyHack: a hat that is opaque everywhere is none
    mov w1, #32
5:  mov w2, #32
6:  ldrb w3, [x0, #3]
    tbz w3, #7, 7f
    add x0, x0, #4
    subs w2, w2, #1
    b.ne 6b
    add x0, x0, #32*4
    subs w1, w1, #1
    b.ne 5b
    mov w0, #32
    mov w1, #0
    mov w2, #32
    mov w3, #32
    mov w4, #0
    bl Lalpha
7:  mov w0, #0
    mov w1, #16
    mov w2, #64
    mov w3, #16
    mov w4, #255
    bl Lalpha
    mov w0, #16
    mov w1, #48
    mov w2, #32
    mov w3, #16
    mov w4, #255
    bl Lalpha
    mov x0, x21
    LEAVE
; Lalpha(w0 x, w1 y, w2 w, w3 h, w4 alpha) in the picture x21. Leaf
Lalpha:
    add x9, x21, x1, lsl #8
    add x9, x9, w0, uxtw #2
    add x9, x9, #3
1:  mov x10, x9
    mov w11, w2
2:  strb w4, [x10], #4
    subs w11, w11, #1
    b.ne 2b
    add x9, x9, #256
    subs w3, w3, #1
    b.ne 1b
    ret
.section __TEXT,__const
legacy_rects:
    .byte 4, 16, 16, 32, 4, 4,      8, 16, 16, 32, 4, 4
    .byte 0, 20, 24, 32, 4, 12,     4, 20, 16, 32, 4, 12
    .byte 8, 20, 8, 32, 4, 12,      12, 20, 16, 32, 4, 12
    .byte 44, 16, -8, 32, 4, 4,     48, 16, -8, 32, 4, 4
    .byte 40, 20, 0, 32, 4, 12,     44, 20, -8, 32, 4, 12
    .byte 48, 20, -16, 32, 4, 12,   52, 20, -8, 32, 4, 12
.text

; Lfit(x0 rgba, w1 w, w2 h, w3 to w, w4 to h) -> malloc'd 64 x 64 with the picture scaled to that size in its corner,
; nearest texel (skins.rs process_cape, resample_64). MT
Lfit:
    ENTER 16
    mov x19, x0
    stp w1, w2, [sp]
    mov w21, w3
    mov w22, w4
    mov w0, #SKIN_BYTES
    bl _rt_alloc
    ldp w1, w2, [sp]
    mov w9, #0
1:  mul w10, w9, w2
    udiv w10, w10, w22
    umull x10, w10, w1
    add x10, x19, x10, lsl #2
    add x11, x0, x9, lsl #8
    mov w12, #0
2:  mul w13, w12, w1
    udiv w13, w13, w21
    ldr w13, [x10, w13, uxtw #2]
    str w13, [x11], #4
    add w12, w12, #1
    cmp w12, w21
    b.lo 2b
    add w9, w9, #1
    cmp w9, w22
    b.lo 1b
    LEAVE

; _skin_picture(const u8 *png, len, w2 KIND_*) -> malloc'd 64 x 64 RGBA, or 0. The size is judged before
; anything is unpacked (skins.rs decode_checked). MT
FN _skin_picture
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, w2
    cmp x20, #33
    b.lo 8f
    ldp w9, w10, [x19, #12]         ; IHDR and the width
    MOV32 w11, 0x52444849
    cmp w9, w11
    b.ne 8f
    rev w22, w10
    ldr w10, [x19, #20]
    rev w23, w10
    cbnz w21, 1f
    cmp w22, #64
    b.ne 8f
    cmp w23, #32
    mov w9, #64
    ccmp w23, w9, #4, ne
    b.ne 8f
    b 2f
1:  sub w9, w22, #1
    cmp w9, #MAX_SIDE
    b.hs 8f
    sub w9, w23, #1
    cmp w9, #MAX_SIDE
    b.hs 8f
2:  mov x0, x19
    mov x1, x20
    mov x2, sp
    add x3, sp, #4
    bl _png_decode
    cbz x0, 8f
    mov x24, x0
    cbnz w21, 3f
    mov w1, w23
    bl _skin_legacy
    b 6f
3:  mov w1, w22
    mov w2, w23
    mov w3, #64
    mov w4, #32
    cmp w21, #KIND_CAPE
    b.ne 4f
    cmp w22, #64                    ; the older 22 x 17 has the same layout
    b.hi 5f
    cmp w23, #32
    b.hi 5f
    mov w3, w22
    mov w4, w23
    b 5f
4:  mov w4, #64
5:  bl Lfit
6:  mov x25, x0
    mov x0, x24
    bl _free
    mov x0, x25
    LEAVE
8:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- the threads
; Lget(x0 url, x1 HR*) -> w0 1 with a body when the answer was 2xx; free HR_BODY then
Lget:
    ENTER URL_MAX+64
    mov x19, x1
    mov x20, x0
.ifdef TEST_ENDPOINTS
    ADR x9, _skin_test_port
    ldr x21, [x9]
    cbz x21, 8f
    CSTR x1, "://"                  ; the same path at the mock
    bl _strstr
    cbz x0, 8f
    add x0, x0, #3
    mov w1, #'/'
    bl _strchr
    cbz x0, 8f
    stp x21, x0, [sp]
    add x0, sp, #16
    mov x1, #URL_MAX
    CSTR x2, "http://127.0.0.1:%ld%s"
    bl _snprintf
    cmp w0, #URL_MAX
    b.ge 8f
    add x20, sp, #16
.endif
    CSTR x0, "GET"
    mov x1, x20
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    mov x6, x19
    bl _http_send
    cbnz w0, 8f
    ldr w9, [x19, #HR_STATUS]
    sub w9, w9, #200
    cmp w9, #100
    b.lo 7f
    ldr x0, [x19, #HR_BODY]
    bl _free
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; Lservices() -> w0 1 when sk_uris hold the services' addresses: auth.rs discovery, once per game. The others wait
; for the one who asks
Lservices:
    ENTER HR_SIZE+JV_SIZE+3*URL_MAX+16
    ADR x0, sk_discm
    bl _pthread_mutex_lock
    ADR x19, sk_disc
    ldr w20, [x19]
    cbnz w20, 9f
    CSTR x0, "https://discovery.minecraftservices.com/minecraft/client"
    mov x1, sp
    bl Lget
    cbz w0, 9f
    ADR x21, disc_paths
    add x22, sp, #HR_SIZE+JV_SIZE
    mov w23, #3
1:  strb wzr, [x22]
    ldp x0, x1, [sp, #HR_BODY]
    ldr x2, [x21], #8
    add x3, sp, #HR_SIZE
    bl _json_find
    tbnz w0, #31, 3f
    cbz w0, 2f
    add x0, sp, #HR_SIZE
    mov x1, x22
    mov x2, #URL_MAX
    bl _json_str
2:  add x22, x22, #URL_MAX
    subs w23, w23, #1
    b.ne 1b
    ADR x0, sk_uris
    add x1, sp, #HR_SIZE+JV_SIZE
    mov x2, #3*URL_MAX
    bl _memcpy
    mov w20, #1
    str w20, [x19]
3:  ldr x0, [sp, #HR_BODY]
    bl _free
9:  ADR x0, sk_discm
    bl _pthread_mutex_unlock
    mov w0, w20
    LEAVE
.section __TEXT,__cstring,cstring_literals
Ldp0: .asciz "discovery|authentication|endpoints|getPublicKeys|uri"
Ldp1: .asciz "discovery|profiles|endpoints|getByName|uri"
Ldp2: .asciz "discovery|session|endpoints|getProfileById|uri"
.section __DATA,__const
.p2align 3
disc_paths: .quad Ldp0, Ldp1, Ldp2
.text

; Ltemplate(x0 text, x1 the part to replace, x2 with this, x3 out, w4 room) -> w0 1
Ltemplate:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    bl _strstr
    cbz x0, 8f
    mov x24, x0
    mov x0, x20
    bl _strlen
    add x9, x24, x0
    sub x10, x24, x19
    stp x10, x19, [sp]
    stp x21, x9, [sp, #16]
    mov x0, x22
    mov w1, w23
    CSTR x2, "%.*s%s%s"
    bl _snprintf
    cmp w0, w23
    cset w0, lt
    LEAVE
8:  mov w0, #0
    LEAVE

; Lder(x0 at, x1 end, w2 tag) -> x3 content, x4 behind it, or x3 = 0. Leaf
Lder:
    sub x9, x1, x0
    cmp x9, #2
    b.lo 9f
    ldrb w9, [x0], #1
    cmp w9, w2
    b.ne 9f
    ldrb w9, [x0], #1
    tbz w9, #7, 2f
    and w10, w9, #0x7f
    sub w11, w10, #1
    cmp w11, #3
    b.hs 9f
    mov w9, #0
1:  cmp x0, x1
    b.hs 9f
    ldrb w11, [x0], #1
    orr w9, w11, w9, lsl #8
    subs w10, w10, #1
    b.ne 1b
2:  sub x10, x1, x0
    cmp x10, w9, uxtw
    b.lo 9f
    mov x3, x0
    add x4, x0, w9, uxtw
    ret
9:  mov x3, #0
    ret

; Lpublic_key(x0 DER SubjectPublicKeyInfo, x1 bytes) -> SecKeyRef or 0. Security wants the RSAPublicKey inside
Lpublic_key:
    ENTER 32
    add x1, x0, x1
    mov w2, #0x30
    bl Lder
    cbz x3, 8f
    mov x0, x3
    mov x1, x4
    mov w2, #0x30                   ; the algorithm
    bl Lder
    cbz x3, 8f
    mov x0, x4
    mov w2, #0x03
    bl Lder
    cbz x3, 8f
    cmp x3, x4
    b.hs 8f
    ldrb w9, [x3], #1               ; no spare bits
    cbnz w9, 8f
    mov x2, x3
    sub x3, x4, x3
    CLS x0, NSData
    MSG "dataWithBytes:length:"
    mov x19, x0
    GOT x9, _kSecAttrKeyTypeRSA
    ldr x9, [x9]
    GOT x10, _kSecAttrKeyClassPublic
    ldr x10, [x10]
    stp x9, x10, [sp]
    GOT x9, _kSecAttrKeyType
    ldr x9, [x9]
    GOT x10, _kSecAttrKeyClass
    ldr x10, [x10]
    stp x9, x10, [sp, #16]
    CLS x0, NSDictionary
    mov x2, sp
    add x3, sp, #16
    mov x4, #2
    MSG "dictionaryWithObjects:forKeys:count:"
    mov x1, x0
    mov x0, x19
    mov x2, #0
    bl _SecKeyCreateWithData
    LEAVE
8:  mov x0, #0
    LEAVE

; Lkeys_of(x0 JSON, x1 bytes, x2 SecKeyRef out[MAX_PKEYS]) -> w0 how many: profilePropertyKeys. One that is broken
; makes the whole answer void (skins.rs parse_profile_property_keys)
Lkeys_of:
    ENTER JV_SIZE+8+64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, #0
1:  cmp w22, #MAX_PKEYS
    b.hs 9f
    str x22, [sp]
    add x0, sp, #32
    mov x1, #64
    CSTR x2, "profilePropertyKeys|%ld"
    bl _snprintf
    mov x0, x19
    mov x1, x20
    add x2, sp, #32
    add x3, sp, #8
    bl _json_find
    tbnz w0, #31, 7f
    cbz w0, 9f
    ldp x0, x1, [sp, #8+JV_PTR]
    CSTR x2, "publicKey"
    add x3, sp, #8
    bl _json_find
    cmp w0, #1
    b.ne 7f
    ldr w9, [sp, #8+JV_TYPE]
    cmp w9, #'s'
    b.ne 7f
    ldp x0, x1, [sp, #8+JV_PTR]
    mov x2, sp
    bl Lbase64
    cbz x0, 7f
    mov x23, x0
    ldr x1, [sp]
    bl Lpublic_key
    mov x24, x0
    mov x0, x23
    bl _free
    cbz x24, 7f
    str x24, [x21, w22, uxtw #3]
    add w22, w22, #1
    b 1b
7:  cbz w22, 9f
    sub w22, w22, #1
    ldr x0, [x21, w22, uxtw #3]
    bl _CFRelease
    b 7b
9:  mov w0, w22
    LEAVE

; Ldo_keys(x19 JO), Ldo_profile, Ldo_texture: fill JO_OUT and JO_OK
Ldo_keys:
    ENTER HR_SIZE+8
    mov x20, x19
    bl Lservices
    cbz w0, 9f
    ADR x0, sk_uris
    mov x1, sp
    bl Lget
    cbz w0, 9f
    mov w0, #MAX_PKEYS*8
    bl _rt_alloc
    str x0, [x20, #JO_OUT]
    mov x2, x0
    ldp x0, x1, [sp, #HR_BODY]
    bl Lkeys_of
    str w0, [x20, #JO_NKEYS]
    cmp w0, #0
    cset w9, ne
    str w9, [x20, #JO_OK]
    ldr x0, [sp, #HR_BODY]
    bl _free
9:  LEAVE

.set DP_HR, 16
.set DP_JV, DP_HR+HR_SIZE
.set DP_TEXT, DP_JV+JV_SIZE         ; 64 bytes
.set DP_URL, DP_TEXT+64
Ldo_profile:                        ; resolve_profile
    ENTER DP_URL+URL_MAX+32
    mov x20, x19
    bl Lservices
    cbz w0, 9f
    ldr w9, [x20, #JO_DYN]
    cmp w9, #DYN_NAME
    b.ne 3f
    add x0, x20, #JO_URL            ; in lower case, and nothing but letters, digits and _ as it is
    add x1, sp, #DP_TEXT
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    sub w10, w9, #'A'
    add w11, w9, #32
    cmp w10, #26
    csel w9, w11, w9, lo
    sub w10, w9, #'a'
    cmp w10, #26
    sub w10, w9, #'0'
    ccmp w10, #10, #0, hs
    mov w11, #'_'
    ccmp w9, w11, #4, hs
    b.eq 12f
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 12f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 12f
    mov w10, #'%'
    strb w10, [x1], #1
    ADR x11, hexdigits
    lsr w10, w9, #4
    ldrb w10, [x11, w10, uxtw]
    strb w10, [x1], #1
    and w9, w9, #15
    ldrb w9, [x11, w9, uxtw]
12: strb w9, [x1], #1
    b 1b
2:  strb wzr, [x1]
    ADR x0, sk_uris
    add x0, x0, #URL_MAX
    CSTR x1, "{name}"
    add x2, sp, #DP_TEXT
    add x3, sp, #DP_URL
    mov w4, #URL_MAX
    bl Ltemplate
    cbz w0, 9f
    add x0, sp, #DP_URL
    add x1, sp, #DP_HR
    bl Lget
    cbz w0, 9f
    ldp x0, x1, [sp, #DP_HR+HR_BODY]
    CSTR x2, "id"
    add x3, sp, #DP_JV
    bl _json_find
    mov w21, w0
    ldr w9, [sp, #DP_JV+JV_TYPE]
    cmp w9, #'s'
    csel w21, w21, wzr, eq
    cmp w21, #1
    b.ne 25f
    ldp x0, x1, [sp, #DP_JV+JV_PTR]
    add x2, x20, #JO_UUID
    bl Luuid
    mov w21, w0
25: ldr x0, [sp, #DP_HR+HR_BODY]
    bl _free
    cmp w21, #1
    b.ne 9f
3:  ldp x9, x10, [x20, #JO_UUID]
    stp x9, x10, [sp]
    add x0, sp, #DP_TEXT
    mov x1, #64
    CSTR x2, "%016llx%016llx"
    bl _snprintf
    ADR x0, sk_uris
    add x0, x0, #2*URL_MAX
    CSTR x1, "{profileId}"
    add x2, sp, #DP_TEXT
    add x3, sp, #DP_URL
    mov w4, #URL_MAX
    bl Ltemplate
    cbz w0, 9f
    add x0, sp, #DP_URL
    mov w1, #'?'
    bl _strchr
    CSTR x1, "?unsigned=false"
    CSTR x9, "&unsigned=false"
    cmp x0, #0
    csel x1, x1, x9, eq
    add x0, sp, #DP_URL
    mov x2, #URL_MAX+32
    bl _strlcat
    add x0, sp, #DP_URL
    add x1, sp, #DP_HR
    bl Lget
    cbz w0, 9f
    mov w22, #0
4:  str x22, [sp]                   ; the first property of that name
    add x0, sp, #DP_TEXT
    mov x1, #64
    CSTR x2, "properties|%ld|name"
    bl _snprintf
    ldp x0, x1, [sp, #DP_HR+HR_BODY]
    add x2, sp, #DP_TEXT
    add x3, sp, #DP_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #DP_JV+JV_TYPE]
    cmp w9, #'s'
    b.ne 8f
    ldp x0, x1, [sp, #DP_JV+JV_PTR]
    CSTR x2, "textures"
    bl Lis
    cbnz w0, 5f
    add w22, w22, #1
    cmp w22, #16
    b.lo 4b
    b 8f
5:  str x22, [sp]
    add x0, sp, #DP_TEXT
    mov x1, #64
    CSTR x2, "properties|%ld|value"
    bl _snprintf
    ldp x0, x1, [sp, #DP_HR+HR_BODY]
    add x2, sp, #DP_TEXT
    add x3, sp, #DP_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #DP_JV+JV_TYPE]
    cmp w9, #'s'
    b.ne 8f
    ldp x0, x1, [sp, #DP_JV+JV_PTR]
    bl Lcopy
    str x0, [x20, #JO_OUT]
    mov w9, #1
    str w9, [x20, #JO_OK]
8:  ldr x0, [sp, #DP_HR+HR_BODY]
    bl _free
9:  LEAVE
.section __TEXT,__const
hexdigits: .ascii "0123456789ABCDEF"
.text

Ldo_texture:
    ENTER HR_SIZE+8
    mov x20, x19
    add x0, x20, #JO_URL
    mov x1, sp
    bl Lget
    cbz w0, 9f
    ldp x0, x1, [sp, #HR_BODY]
    ldr w2, [x20, #JO_KIND]
    bl _skin_picture
    str x0, [x20, #JO_OUT]
    cmp x0, #0
    cset w9, ne
    str w9, [x20, #JO_OK]
    ldr x0, [sp, #HR_BODY]
    bl _free
9:  LEAVE

; Lworker(JO*): the thread of one JO
.p2align 2
Lworker:
    ENTER
    mov x19, x0
    CSTR x0, "skin"
    bl _pthread_setname_np
    bl _objc_autoreleasePoolPush
    mov x21, x0
    ldr w9, [x19, #JO_KIND]
    cmp w9, #JOB_KEYS
    b.eq 1f
    b.hi 2f
    bl Ldo_texture
    b 3f
1:  bl Ldo_keys
    b 3f
2:  bl Ldo_profile
3:  mov x0, x21
    bl _objc_autoreleasePoolPop
    mov x0, x19
    bl Lfinish
    mov x0, #0
    LEAVE
; Lfinish(x0 JO): onto the list for _skin_frame
Lfinish:
    ENTER
    mov x19, x0
    LOCK
    ADR x9, sk_done
    ldr x10, [x9]
    str x10, [x19, #JO_NEXT]
    str x19, [x9]
    UNLOCK
    LEAVE

; Lstart(x0 JO): a thread for it. One the system refuses counts as a failure
Lstart:
    ENTER 80
    mov x19, x0
    mov x0, sp
    bl _pthread_attr_init
    mov x0, sp
    mov w1, #2                      ; PTHREAD_CREATE_DETACHED
    bl _pthread_attr_setdetachstate
    mov x0, sp
    mov w1, #0x11                   ; QOS_CLASS_UTILITY
    mov w2, #0
    bl _pthread_attr_set_qos_class_np
    add x0, sp, #64
    mov x1, sp
    ADR x2, Lworker
    mov x3, x19
    bl _pthread_create
    mov w20, w0
    mov x0, sp
    bl _pthread_attr_destroy
    cbz w20, 1f
    mov x0, x19
    bl Lfinish
1:  LEAVE

; ---------------------------------------------------------------- start, frames, end
; _skin_init(): from here on pictures are fetched. Without it everyone has a default skin and nothing is asked for
FN _skin_init
    ENTER
.ifdef TEST_ENDPOINTS
    CSTR x0, "MCASM_TEST_SKIN_PORT"
    bl _getenv
    cbz x0, 0f
    bl _atoi
    ADR x9, _skin_test_port
    sxtw x0, w0
    str x0, [x9]
0:
.endif
    ADR x9, sk_on
    mov w10, #1
    str w10, [x9]
    ADR x9, sk_frame
    ldr w10, [x9]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9]
1:  CSTR x0, "minecraft:data_component_type"
    CSTR x1, "minecraft:profile"
    bl _reg_find
    add w0, w0, #1
    ADR x9, sk_ctype
    str w0, [x9]
    ADR x9, sk_budget
    mov w10, #BUDGET
    str w10, [x9]
    LEAVE

; Lretry() -> x0 the time of the next try after a failure now
Lretry:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _rt_time_ns
.ifdef TEST_ENDPOINTS
    ADR x9, _skin_test_retry
    ldr x9, [x9]
.else
    MOV64 x9, RETRY_S * 1000000000
.endif
    add x0, x0, x9
    ldp x29, x30, [sp], #16
    ret

; _skin_frame(): once a frame before anything is drawn: takes in what the threads have finished. The pixels handed
; out before it are no longer good
FN _skin_frame
    ENTER
    ADR x9, sk_frame
    ldr w10, [x9]
    add w10, w10, #1
    cmp w10, #0
    cinc w10, w10, eq
    str w10, [x9]
    ADR x9, sk_budget
    mov w10, #BUDGET
    str w10, [x9]
    LDW x9, sk_post                 ; nothing there, nothing to lock; seen a frame later at worst
    cbz x9, 0f
    LOCK
    ADR x9, sk_post
    ldp x20, x21, [x9]
    stp xzr, xzr, [x9]
    UNLOCK
    mov x0, x20
    mov x1, x21
    bl _skin_account
    mov x0, x20
    bl _free
0:  LDW x9, sk_done
    cbz x9, 9f
    LOCK
    ADR x9, sk_done
    ldr x19, [x9]
    str xzr, [x9]
    UNLOCK
1:  cbz x19, 9f
    ldr w20, [x19, #JO_KIND]
    ldr w21, [x19, #JO_AT]
    ldr w22, [x19, #JO_ID]
    ldr w23, [x19, #JO_OK]
    cmp w20, #JOB_KEYS
    b.eq 4f
    b.hi 6f
    ADR x9, sk_ntex
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ADR x24, sk_tx
    add x24, x24, x21, lsl #6
    ldr w9, [x24, #TX_ID]
    cmp w9, w22
    b.ne 7f                         ; cannot be: one on its way keeps its place
    cbz w23, 2f
    ldr x9, [x19, #JO_OUT]
    str x9, [x24, #TX_PIX]
    mov w9, #TXS_READY
    str w9, [x24, #TX_STATE]
    b 8f
2:  bl Lretry
    str x0, [x24, #TX_RETRY]
    mov w9, #TXS_FAILED
    str w9, [x24, #TX_STATE]
    b 8f
4:  ADR x24, sk_keystate            ; the keys
    cbz w23, 5f
    ADR x0, sk_pkeys
    ldr x1, [x19, #JO_OUT]
    mov x2, #MAX_PKEYS*8
    bl _memcpy
    ldr w9, [x19, #JO_NKEYS]
    ADR x10, sk_npkeys
    str w9, [x10]
    mov w9, #2
    str w9, [x24]
    b 7f
5:  bl Lretry
    ADR x9, sk_keyretry
    str x0, [x9]
    mov w9, #3
    str w9, [x24]
    b 7f
6:  ADR x9, sk_nprof                ; a profile
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ADR x24, sk_rs
    mov w9, #RS_SIZE
    umaddl x24, w21, w9, x24
    ldr w9, [x24, #RS_ID]
    cmp w9, w22
    b.ne 7f
    ldr x9, [x19, #JO_OUT]
    str x9, [x24, #RS_VAL]
    mov w9, #2
    str w9, [x24, #RS_STATE]
    bl _rt_time_ns
    str x0, [x24, #RS_USED]
    b 8f
7:  ldr x0, [x19, #JO_OUT]
    bl _free
8:  mov x0, x19
    ldr x19, [x19, #JO_NEXT]
    bl _free
    b 1b
9:  LEAVE

; _skin_reload(): another resource pack: the pictures that came from the game's own are read again when they are needed.
; Main thread; nobody may still hold an SO
FN _skin_reload
    ENTER
    ADR x19, sk_tx
    mov w20, #MAX_TX
1:  ldr w9, [x19, #TX_KIND]
    ldr w10, [x19, #TX_STATE]
    cmp w9, #KIND_PATCH
    ccmp w10, #TXS_READY, #8, eq
    b.lt 2f                         ; another kind, or free: TXS_FAILED and TXS_READY stay
    ldr x0, [x19, #TX_PIX]
    str xzr, [x19, #TX_PIX]
    str wzr, [x19, #TX_STATE]
    bl _free
2:  add x19, x19, #TX_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; _skin_reset(): the server or world is left. Pictures stay, what was kept of its players goes
FN _skin_reset
    ENTER
    ADR x19, sk_kp
    mov w20, #MAX_KP
1:  ldr x0, [x19, #KP_PTR]
    bl _free
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #KP_PTR]
    add x19, x19, #KP_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; _skin_busy() -> w0 how many threads are at work
FN _skin_busy
    LDG w0, x9, sk_ntex
    LDG w1, x9, sk_nprof
    add w0, w0, w1
    LDG w1, x9, sk_keystate
    cmp w1, #1
    cinc w0, w0, eq
    ret

.ifdef TEST_ENDPOINTS
; every failure so far may be tried again at once
_skin_test_forget:
    ADR x9, sk_tx
    mov w10, #MAX_TX
1:  str xzr, [x9, #TX_RETRY]
    add x9, x9, #TX_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret
.endif

; ---------------------------------------------------------------- pictures by name
; Ltake(x0 number, x1 TX_ID it had) -> x0 TX* or 0: the one a profile remembers, unless its place was given away
Ltake:
    cbz w1, 1f
    ADR x9, sk_tx
    add x0, x9, x0, lsl #6
    ldr w9, [x0, #TX_ID]
    cmp w9, w1
    b.ne 1f
    LDG w9, x10, sk_frame
    str w9, [x0, #TX_USED]
    ret
1:  mov x0, #0
    ret

; Lfind_tx(x0 const u8 hash[20], w1 KIND_*) -> x0 TX*, new ones TXS_FREE with a new id, or 0 while every place is in use
Lfind_tx:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr w9, [x19]
    add w9, w9, w20
    and w21, w9, #1023
    ADR x22, sk_txh
    ADR x23, sk_tx
    ldr w24, [x22, w21, uxtw #2]
1:  cbz w24, 3f
    sub w9, w24, #1
    add x24, x23, x9, lsl #6
    ldr w9, [x24, #TX_KIND]
    cmp w9, w20
    b.ne 2f
    ldp x9, x10, [x24, #TX_HASH]
    ldp x11, x12, [x19]
    ldr w13, [x24, #TX_HASH+16]
    ldr w14, [x19, #16]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ccmp w13, w14, #0, eq
    b.eq 8f
2:  ldr w24, [x24, #TX_NEXT]
    b 1b
3:  mov w25, #0                     ; a free place, else the one not asked for the longest
    mov x24, #0
    mov w26, #0
    LDG w27, x9, sk_frame
4:  add x9, x23, x25, lsl #6
    ldr w10, [x9, #TX_ID]
    cbz w10, 5f
    ldr w10, [x9, #TX_STATE]
    cmp w10, #TXS_PENDING
    b.eq 41f
    ldr w10, [x9, #TX_USED]
    sub w10, w27, w10               ; frames ago
    cmp w10, #2
    b.lo 41f
    cmp w10, w26
    b.ls 41f
    mov w26, w10
    mov x24, x9
41: add w25, w25, #1
    cmp w25, #MAX_TX
    b.lo 4b
    cbz x24, 9f
    ldr w9, [x24, #TX_HASH]         ; out of its chain
    ldr w10, [x24, #TX_KIND]
    add w9, w9, w10
    and w9, w9, #1023
    add x9, x22, w9, uxtw #2
    sub x10, x24, x23
    lsr x10, x10, #6
    add w10, w10, #1
42: ldr w11, [x9]
    cmp w11, w10
    b.eq 43f
    sub w11, w11, #1
    add x9, x23, x11, lsl #6
    add x9, x9, #TX_NEXT
    b 42b
43: ldr w11, [x24, #TX_NEXT]
    str w11, [x9]
    ldr x0, [x24, #TX_PIX]
    bl _free
    b 6f
5:  mov x24, x9
6:  stp xzr, xzr, [x24]
    stp xzr, xzr, [x24, #16]
    stp xzr, xzr, [x24, #32]
    ADR x9, sk_nextid
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str w10, [x24, #TX_ID]
    str w20, [x24, #TX_KIND]
    ldp x9, x10, [x19]
    stp x9, x10, [x24, #TX_HASH]
    ldr w9, [x19, #16]
    str w9, [x24, #TX_HASH+16]
    add x9, x22, w21, uxtw #2
    ldr w10, [x9]
    str w10, [x24, #TX_NEXT]
    sub x10, x24, x23
    lsr x10, x10, #6
    add w10, w10, #1
    str w10, [x9]
8:  LDG w9, x10, sk_frame
    str w9, [x24, #TX_USED]
    mov x0, x24
    LEAVE
9:  mov x0, #0
    LEAVE

; Ltx(x0 ST*, w1 KIND_* below 3) -> w0 TXS_PENDING, _READY or _FAILED, x1 TX*: skins.rs Downloader.state for the
; address the profile gives that kind; starts the download
Ltx:
    ENTER 32
    mov x19, x0
    mov w20, w1
    add x21, x19, #ST_TX
    add x21, x21, w20, uxtw #3
    ldp w0, w1, [x21]
    bl Ltake
    cbnz x0, 1f
    add x9, x19, #ST_URL
    ldr x0, [x9, w20, uxtw #3]
    mov x1, sp
    bl _skin_hash
    mov x0, sp
    mov w1, w20
    bl Lfind_tx
    cbz x0, 7f
    ADR x9, sk_tx
    sub x9, x0, x9
    lsr x9, x9, #6
    ldr w10, [x0, #TX_ID]
    stp w9, w10, [x21]
1:  mov x22, x0
    ldr w0, [x22, #TX_STATE]
    cmp w0, #TXS_READY
    b.eq 9f
    cmp w0, #TXS_PENDING
    b.eq 9f
    cbz w0, 2f
    bl _rt_time_ns                  ; failed: once more after a while
    ldr x9, [x22, #TX_RETRY]
    cmp x0, x9
    mov w0, #TXS_FAILED
    b.lo 9f
2:  ADR x23, sk_ntex
    ldr w9, [x23]
    cmp w9, #MAX_JOBS
    b.hs 6f                         ; its turn comes when one has finished
    add x9, x19, #ST_URL
    ldr x24, [x9, w20, uxtw #3]
    mov x0, x24
    bl _strlen
    cmp x0, #URL_MAX
    b.hs 5f
    ldr w9, [x23]
    add w9, w9, #1
    str w9, [x23]
    mov w0, #JO_SIZE
    bl _rt_alloc
    mov x23, x0
    ADR x9, sk_tx
    sub x9, x22, x9
    lsr x9, x9, #6
    stp w20, w9, [x23, #JO_KIND]
    ldr w9, [x22, #TX_ID]
    str w9, [x23, #JO_ID]
    add x0, x23, #JO_URL
    mov x1, x24
    bl _strcpy
    mov w9, #TXS_PENDING
    str w9, [x22, #TX_STATE]
    mov x0, x23
    bl Lstart
    b 7f
5:  bl Lretry
    str x0, [x22, #TX_RETRY]
    mov w0, #TXS_FAILED
    str w0, [x22, #TX_STATE]
    b 9f
6:  ldr w0, [x22, #TX_STATE]
    cmp w0, #TXS_FAILED
    b.eq 9f
7:  mov w0, #TXS_PENDING
9:  mov x1, x22
    LEAVE

; Lpatch(x0 ST*) -> x0 TX* or 0: the picture of the game's that the profile's own texture names (skins.rs patch_skin,
; Downloader.resource), sampled at 64 x 64
Lpatch:
    ENTER 432
    mov x19, x0
    ldp w0, w1, [x19, #ST_PTX]
    bl Ltake
    cbnz x0, 4f
    ldr x20, [x19, #ST_PATCH]
    mov x0, x20
    bl _strlen
    cmp x0, #255
    b.hi 8f
    mov w1, w0
    mov x0, x20
    add x2, sp, #400
    bl Lsha
    add x0, sp, #400
    mov w1, #KIND_PATCH
    bl Lfind_tx
    cbz x0, 8f
    ADR x9, sk_tx
    sub x9, x0, x9
    lsr x9, x9, #6
    ldr w10, [x0, #TX_ID]
    stp w9, w10, [x19, #ST_PTX]
4:  mov x21, x0
    ldr w9, [x21, #TX_STATE]
    cbnz w9, 6f
    mov w9, #TXS_FAILED
    str w9, [x21, #TX_STATE]
    ldr x20, [x19, #ST_PATCH]
    mov x0, x20
    mov w1, #':'
    bl _strchr
    add x9, x0, #1
    sub x10, x0, x20
    stp x10, x20, [sp]
    str x9, [sp, #16]
    add x0, sp, #32
    mov x1, #360
    CSTR x2, "assets/%.*s/textures/%s.png"
    bl _snprintf
    add x0, sp, #32
    mov x1, sp
.ifdef TEST_ENDPOINTS
    ADR x9, _skin_test_read
    ldr x9, [x9]
    blr x9
.else
    bl _assets_read
.endif
    cbz x0, 8f
    mov x22, x0
    ldr x1, [sp]
    mov w2, #KIND_PATCH
    bl _skin_picture
    str x0, [x21, #TX_PIX]
    cbz x0, 5f
    mov w9, #TXS_READY
    str w9, [x21, #TX_STATE]
5:  mov x0, x22
    bl _free
6:  ldr w9, [x21, #TX_STATE]
    cmp w9, #TXS_READY
    csel x0, x21, xzr, eq
    LEAVE
8:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- profiles taken apart
; Lprops(x0 at, x1 end, w2 how many or -1 = up to the end, x19 ST*) -> x0 behind them or 0: name, value, ?signature.
; The first of the name textures counts
Lprops:
    ENTER
    mov x20, x1
    mov w21, w2
1:  cbz w21, 9f
    tbz w21, #31, 2f
    cmp x0, x20
    b.hs 9f
    b 3f
2:  sub w21, w21, #1
3:  mov x1, x20
    bl Lwstr
    cbz x0, 9f
    mov x22, x2
    mov w23, w3
    bl Lwstr
    cbz x0, 9f
    mov x24, x2
    mov w25, w3
    bl Lwbool
    cbz x0, 9f
    mov x26, #0
    mov w27, #0
    cbz w2, 4f
    bl Lwstr
    cbz x0, 9f
    mov x26, x2
    mov w27, w3
4:  mov x28, x0
    mov x0, x22
    mov w1, w23
    CSTR x2, "textures"
    bl Lis
    cbz w0, 5f
    ldr x9, [x19, #ST_VAL]
    cbnz x9, 5f
    stp x24, x26, [x19, #ST_VAL]
    stp w25, w27, [x19, #ST_VLEN]
5:  mov x0, x28
    b 1b
9:  LEAVE

; Lunpack(x19 ST*): authlib's unpackTextures of ST_VAL (skins.rs unpack): one address that is not allowed voids all
Lunpack:
    ENTER 16+2*JV_SIZE+1024
    ldr x0, [x19, #ST_VAL]
    cbz x0, 9f
    ldr w1, [x19, #ST_VLEN]
    mov x2, sp
    bl Lbase64
    cbz x0, 9f
    mov x20, x0
    ldr x1, [sp]
    bl _json_valid
    cbz w0, 8f
    mov x0, x20
    ldr x1, [sp]
    CSTR x2, "textures"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'o'
    b.ne 8f
    ldp x21, x22, [sp, #16+JV_PTR]
    add x22, x21, x22
    add x21, x21, #1
1:  mov x0, x21
    mov x1, x22
    bl Lmember
    cbz x0, 8f
    mov x21, x0
    mov x23, x2
    mov w24, w3
    mov x25, x4
    mov w26, w5
    mov x0, x25
    mov x1, x26
    CSTR x2, "url"
    add x3, sp, #16+JV_SIZE
    bl _json_find
    cmp w0, #1
    b.ne 7f
    add x0, sp, #16+JV_SIZE
    add x1, sp, #16+2*JV_SIZE
    mov x2, #1024
    bl _json_str
    tbnz x0, #63, 7f
    add x0, sp, #16+2*JV_SIZE
    bl Lurl
    cbz x0, 7f
    mov x27, x0
    mov w28, #KIND_SKIN
.irp name, SKIN, CAPE, ELYTRA
    mov x0, x23
    mov w1, w24
    CSTR x2, "\name"
    bl Lis
    cbnz w0, 2f
    add w28, w28, #1
.endr
    mov x0, x27                     ; some other kind: checked, not used
    bl _free
    b 1b
2:  add x9, x19, #ST_URL
    add x9, x9, w28, uxtw #3
    ldr x0, [x9]
    str x27, [x9]
    bl _free
    cbnz w28, 1b
    str wzr, [x19, #ST_SLIM]
    mov x0, x25
    mov x1, x26
    CSTR x2, "metadata|model"
    add x3, sp, #16+JV_SIZE
    bl _json_find
    cmp w0, #1
    b.ne 1b
    ldr w9, [sp, #16+JV_SIZE+JV_TYPE]
    cmp w9, #'s'
    b.ne 1b
    ldp x0, x1, [sp, #16+JV_SIZE+JV_PTR]
    CSTR x2, "slim"
    bl Lis
    str w0, [x19, #ST_SLIM]
    b 1b
7:  mov x0, x19
    bl Lno_urls
8:  mov x0, x20
    bl _free
9:  LEAVE
; Lno_urls(x0 ST*)
Lno_urls:
    ENTER
    mov x19, x0
    str wzr, [x19, #ST_SLIM]
.irp k, 0, 8, 16
    ldr x0, [x19, #ST_URL+\k]
    str xzr, [x19, #ST_URL+\k]
    bl _free
.endr
    LEAVE

; Lnamed(x19 ST*, x20 0 or 1: an id was given): ST_ID of the name when there is none (createPartialProfile)
Lnamed:
    ENTER 16
    cbnz w20, 9f
    ldrb w9, [x19, #ST_NAME]
    cbz w9, 9f
    mov x0, sp
    add x1, x19, #ST_NAME
    bl _nc_offline_uuid
    ldp x9, x10, [sp]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x19, #ST_ID]
9:  LEAVE

; Lset_name(x19 ST*, x0 text, w1 bytes): one that is too long for a player is none that can be asked for
Lset_name:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #23
    cmp w1, w9
    csel w2, w1, w9, lo
    mov x1, x0
    add x0, x19, #ST_NAME
    strb wzr, [x0, x2]
    bl _memcpy
    ldp x29, x30, [sp], #16
    ret

; Lset_patch(x19 ST*, x0 text, w1 bytes): Identifier.parse, and no empty, "." or ".." piece (valid_texture_id)
Lset_patch:
    ENTER 288
    cmp w1, #240
    b.hi 9f
    cbz w1, 9f
    mov x20, x0
    mov w21, w1
    mov x1, x0
    mov x0, sp
    mov w2, w21
    bl _memcpy
    strb wzr, [sp, w21, uxtw]
    mov x20, sp
    mov w23, #1                     ; 1 behind the colon
    ldrb w9, [x20]
    cmp w9, #':'                    ; ":path" is minecraft's
    b.ne 1f
    add x20, x20, #1
    b 2f
1:  mov x0, x20
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    cset w23, eq
2:  mov w24, #0                     ; bytes in this piece
    mov w25, #1                     ; only dots in it
    mov x26, x20
4:  ldrb w9, [x26], #1
    cbz w9, 6f
    cmp w9, #':'
    b.eq 5f
    cmp w9, #'/'
    b.eq 51f
    add w24, w24, #1
    cmp w9, #'.'
    b.eq 4b
    mov w25, #0
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 4b
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 4b
    cmp w9, #'_'
    b.eq 4b
    cmp w9, #'-'
    b.eq 4b
    b 9f
5:  cbnz w23, 9f
    mov w23, #1
    b 52f
51: cbz w23, 9f
52: bl 7f
    cbz w0, 9f
    mov w24, #0
    mov w25, #1
    b 4b
6:  cbz w23, 9f
    bl 7f
    cbz w0, 9f
    mov x0, x20
    bl _strlen
    mov x21, x0
    add x0, x0, #16
    bl _rt_alloc
    str x0, [x19, #ST_PATCH]
    mov x22, x0
    mov x0, x20
    mov w1, #':'
    bl _strchr
    mov x23, x0
    mov x0, x22
    cbnz x23, 61f
    CSTR x1, "minecraft:"
    bl _strcpy
61: mov x0, x22
    mov x1, x20
    bl _strcat
9:  LEAVE
7:  cbz w24, 8f                     ; a piece: not empty, "." or ".."
    cmp w24, #2
    ccmp w25, #0, #4, ls
    cset w0, eq
    ret
8:  mov w0, #0
    ret

; Lset_model(x19 ST*, x0 text, w1 bytes)
Lset_model:
    ENTER
    mov x20, x0
    mov w21, w1
    CSTR x2, "slim"
    bl Lis
    mov w22, w0
    mov x0, x20
    mov w1, w21
    CSTR x2, "wide"
    bl Lis
    add w9, w22, w0, lsl #1
    str w9, [x19, #ST_MODEL]
    LEAVE

; Lparse_nbt(x19 ST*): a profile in an item's or a block's NBT (parse_profile, profile_patch_nbt)
.set PN_ROOT, 0
.set PN_V, NV_SIZE
.set PN_E, 2*NV_SIZE
.set PN_IT, 3*NV_SIZE
.set PN_SIZE, PN_IT+NI_SIZE
.macro FIELD key
    add x0, sp, #PN_V
    add x1, sp, #PN_ROOT
    CSTR x2, "\key"
    bl _nbtr_get
.endm
Lparse_nbt:
    ENTER PN_SIZE
    ldr x9, [x19, #ST_KEY]
    ldr w10, [x19, #ST_KLEN]
    ldr w11, [x19, #ST_KIND]
    add x12, x9, x10
    stp x9, x12, [sp]
    stp w11, w10, [sp, #NV_TYPE]
    stp xzr, xzr, [sp, #NV_ELEM]
    str xzr, [sp, #NV_KEY+8]
    cmp w11, #TAG_STRING
    b.ne 1f
    mov x0, x9                      ; a bare name
    mov w1, w10
    bl Lset_name
    mov w20, #0
    bl Lnamed
    ldr w9, [x19, #ST_KLEN]
    cmp w9, #16
    b.hi 9f
    add x0, x19, #ST_NAME
    bl Lgood_name
    str w0, [x19, #ST_DYN]          ; DYN_NAME or none
    b 9f
1:  cmp w11, #TAG_COMPOUND
    b.ne 9f
    mov w20, #0                     ; an id
    mov w21, #0                     ; a name
    mov w22, #0                     ; properties
    FIELD "name"
    cmp w0, #TAG_STRING
    b.ne 2f
    ldr x0, [sp, #PN_V+NV_PTR]
    ldr w1, [sp, #PN_V+NV_COUNT]
    bl Lset_name
    mov w21, #1
2:  FIELD "id"
    cmp w0, #TAG_INTS
    b.eq 3f
    cmp w0, #TAG_STRING
    b.ne 4f
    ldr x0, [sp, #PN_V+NV_PTR]
    ldr w1, [sp, #PN_V+NV_COUNT]
    add x2, x19, #ST_ID
    bl Luuid
    mov w20, w0
    b 4f
3:  ldr w9, [sp, #PN_V+NV_COUNT]
    cmp w9, #4
    b.ne 4f
    ldr x9, [sp, #PN_V+NV_PTR]
    ldp x9, x10, [x9]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x19, #ST_ID]
    mov w20, #1
4:  bl Lnamed
    FIELD "properties"
    cmp w0, #TAG_LIST
    b.ne 6f
    ldr w22, [sp, #PN_V+NV_COUNT]
    add x0, sp, #PN_IT
    add x1, sp, #PN_V
    bl _nbtr_iter
5:  add x0, sp, #PN_IT
    add x1, sp, #PN_E
    bl _nbtr_next
    cbz w0, 6f
    cmp w0, #TAG_COMPOUND
    b.ne 5b
    add x0, sp, #PN_V
    add x1, sp, #PN_E
    CSTR x2, "name"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 5b
    add x0, sp, #PN_V
    CSTR x1, "textures"
    bl _nbtr_is
    cbz w0, 5b
    add x0, sp, #PN_V
    add x1, sp, #PN_E
    CSTR x2, "value"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 6f
    ldr x9, [sp, #PN_V+NV_PTR]
    ldr w10, [sp, #PN_V+NV_COUNT]
    str x9, [x19, #ST_VAL]
    str w10, [x19, #ST_VLEN]
6:  cbnz w22, 7f                    ; ResolvableProfile.create: Dynamic with a name or an id alone
    eor w9, w20, w21
    cbz w9, 7f
    mov w9, #DYN_ID
    str w9, [x19, #ST_DYN]
    cbnz w20, 7f
    add x0, x19, #ST_NAME
    bl Lgood_name
    str w0, [x19, #ST_DYN]
7:  FIELD "texture"
    cmp w0, #TAG_STRING
    b.ne 8f
    ldr x0, [sp, #PN_V+NV_PTR]
    ldr w1, [sp, #PN_V+NV_COUNT]
    bl Lset_patch
8:  FIELD "model"
    cmp w0, #TAG_STRING
    b.ne 9f
    ldr x0, [sp, #PN_V+NV_PTR]
    ldr w1, [sp, #PN_V+NV_COUNT]
    bl Lset_model
9:  LEAVE

; Lparse_wire(x19 ST*): B{?name ?id | id name} properties ?texture ?cape ?elytra ?slim (play.s, serializer 41)
Lparse_wire:
    ENTER
    ldr x0, [x19, #ST_KEY]
    ldr w1, [x19, #ST_KLEN]
    add x1, x0, x1
    mov x22, x1
    mov w20, #0
    mov w21, #0
    bl Lwbool
    cbz x0, 9f
    cbnz w2, 2f
    bl Lwbool
    cbz x0, 9f
    cbz w2, 1f
    bl 7f
    cbz x0, 9f
1:  mov x1, x22
    bl Lwbool
    cbz x0, 9f
    cbz w2, 3f
    bl 8f
    cbz x0, 9f
    b 3f
2:  bl 8f
    cbz x0, 9f
    bl 7f
    cbz x0, 9f
3:  mov x23, x0
    bl Lnamed
    mov x0, x23
    mov x1, x22
    bl Lvar
    cbz x0, 9f
    mov w24, w2
    cmp w24, #16
    b.hi 9f
    mov x1, x22
    bl Lprops
    cbz x0, 9f
    mov x23, x0
    cbnz w24, 4f
    eor w9, w20, w21
    cbz w9, 4f
    mov w9, #DYN_ID
    str w9, [x19, #ST_DYN]
    cbnz w20, 4f
    add x0, x19, #ST_NAME
    bl Lgood_name
    str w0, [x19, #ST_DYN]
4:  mov w24, #0                     ; texture, cape, elytra
5:  mov x0, x23
    mov x1, x22
    bl Lwbool
    cbz x0, 9f
    cbz w2, 6f
    bl Lwstr
    cbz x0, 9f
    mov x23, x0
    cbnz w24, 65f
    mov x0, x2
    mov w1, w3
    bl Lset_patch
    b 65f
6:  mov x23, x0
65: add w24, w24, #1
    cmp w24, #3
    b.lo 5b
    mov x0, x23
    mov x1, x22
    bl Lwbool
    cbz x0, 9f
    cbz w2, 9f
    bl Lwbool
    cbz x0, 9f
    cmp w2, #0
    mov w9, #2
    csinc w9, w9, wzr, eq
    str w9, [x19, #ST_MODEL]
9:  LEAVE
7:  mov x25, x30                    ; a name
    mov x1, x22
    bl Lwstr
    cbz x0, 71f
    mov x23, x0
    mov x0, x2
    mov w1, w3
    bl Lset_name
    mov w21, #1
    mov x0, x23
71: ret x25
8:  sub x9, x22, x0                 ; an id
    cmp x9, #16
    b.lo 81f
    ldp x9, x10, [x0], #16
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x19, #ST_ID]
    mov w20, #1
    ret
81: mov x0, #0
    ret

; Ldrop(x0 ST*): out of its chain and empty
Ldrop:
    ENTER
    mov x19, x0
    ADR x20, sk_st
    sub x9, x19, x20
    mov w10, #ST_SIZE
    udiv x21, x9, x10
    add w21, w21, #1
    ldr x9, [x19, #ST_HASH]
    and x9, x9, #1023
    ADR x11, sk_sth
    add x11, x11, x9, lsl #2
1:  ldr w9, [x11]
    cmp w9, w21
    b.eq 2f
    sub w9, w9, #1
    umaddl x11, w9, w10, x20        ; ST_NEXT is its first field
    b 1b
2:  ldr w9, [x19, #ST_NEXT]
    str w9, [x11]
    ldr w9, [x19, #ST_KLEN]
    ADR x10, sk_keybytes
    ldr x11, [x10]
    sub x11, x11, x9
    str x11, [x10]
    ldr x0, [x19, #ST_KEY]
    bl _free
    ldr x0, [x19, #ST_PATCH]
    bl _free
    mov x0, x19
    bl Lno_urls
    mov x0, x19
    mov w1, #0
    mov x2, #ST_SIZE
    bl _memset
    LEAVE

; Lset(w0 kind, x1 bytes, w2 how many) -> x0 ST* or 0: what this profile says, taken apart the first time. 0 as long
; as too much is new in this frame, and for one that is too large
Lset:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov x0, x1
    mov w1, w2
    bl _rt_hash64
    add x22, x0, x19
    ADR x23, sk_st
    and x9, x22, #1023
    ADR x24, sk_sth
    add x24, x24, x9, lsl #2
    ldr w25, [x24]
1:  cbz w25, 3f
    sub w9, w25, #1
    mov w10, #ST_SIZE
    umaddl x25, w9, w10, x23
    ldr x9, [x25, #ST_HASH]
    cmp x9, x22
    b.ne 2f
    ldp w9, w10, [x25, #ST_KLEN]
    cmp w9, w21
    ccmp w10, w19, #0, eq
    b.ne 2f
    ldr x0, [x25, #ST_KEY]
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cbz w0, 8f
2:  ldr w25, [x25, #ST_NEXT]
    b 1b
3:  MOV32 w9, MAX_KEY
    cmp w21, w9
    b.hi 9f
    ADR x9, sk_budget
    ldr w10, [x9]
    cbz w10, 9f
    sub w10, w10, #1
    str w10, [x9]
4:  mov w26, #0                     ; a free one, else the one not asked for the longest
    mov x25, #0                     ; the free one
    mov x27, #0                     ; the old one
    mov w28, #0
    LDG w13, x9, sk_frame
    mov x9, x23
5:  ldr w10, [x9, #ST_USED]
    cbnz w10, 51f
    cmp x25, #0
    csel x25, x9, x25, eq
    b 52f
51: sub w10, w13, w10
    cmp w10, w28
    b.ls 52f
    mov w28, w10
    mov x27, x9
52: add x9, x9, #ST_SIZE
    add w26, w26, #1
    cmp w26, #MAX_ST
    b.lo 5b
    LDW x9, sk_keybytes
    add x9, x9, x21
    MOV32 w10, MAX_KEYBYTES
    cmp x9, x10
    ccmp x25, #0, #4, ls
    b.ne 6f
    cbz x27, 9f
    mov x0, x27
    bl Ldrop
    b 4b
6:  ADR x10, sk_keybytes
    str x9, [x10]
    str x22, [x25, #ST_HASH]
    stp w21, w19, [x25, #ST_KLEN]
    ldr w9, [x24]
    str w9, [x25, #ST_NEXT]
    sub x9, x25, x23
    mov w10, #ST_SIZE
    udiv x9, x9, x10
    add w9, w9, #1
    str w9, [x24]
    mov x0, x20
    mov w1, w21
    bl Lcopy
    str x0, [x25, #ST_KEY]
    mov w9, #2
    str w9, [x25, #ST_SIGNED]
    mov w26, w19
    mov x19, x25
    cmp w26, #STK_VALUE
    b.eq 61f
    b.hi 62f
    cmp w26, #STK_PROPS
    b.eq 63f
    bl Lparse_nbt
    b 7f
61: str x0, [x25, #ST_VAL]
    str w21, [x25, #ST_VLEN]
    b 7f
62: bl Lparse_wire
    b 7f
63: add x1, x0, x21
    mov w2, #-1
    bl Lprops
7:  bl Lunpack
8:  LDG w9, x10, sk_frame
    str w9, [x25, #ST_USED]
    mov x0, x25
    LEAVE
9:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- signatures
; Lsigned(x0 ST*) -> w0 1 when one of the services' keys signed the textures (skins.rs verify_property): 0 too as long
; as the keys are not there or too much is new in this frame
Lsigned:
    ENTER 16
    mov x19, x0
    ldr w0, [x19, #ST_SIGNED]
    cmp w0, #2
    b.ne 9f
    ldr x9, [x19, #ST_SIG]
    cbnz x9, 1f
    str wzr, [x19, #ST_SIGNED]
    b 8f
1:  ADR x20, sk_keystate
    ldr w9, [x20]
    cmp w9, #2
    b.eq 3f
    cmp w9, #1
    b.eq 8f
    cbz w9, 2f
    bl _rt_time_ns
    LDW x9, sk_keyretry
    cmp x0, x9
    b.lo 8f
2:  mov w9, #1
    str w9, [x20]
    mov w0, #JO_SIZE
    bl _rt_alloc
    mov w9, #JOB_KEYS
    str w9, [x0, #JO_KIND]
    bl Lstart
    b 8f
3:  ADR x9, sk_budget
    ldr w10, [x9]
    cbz w10, 8f
    sub w10, w10, #1
    str w10, [x9]
    str wzr, [x19, #ST_SIGNED]
    ldr x0, [x19, #ST_SIG]
    ldr w1, [x19, #ST_SLEN]
    mov x2, sp
    bl Lbase64
    cbz x0, 8f
    mov x21, x0
    bl _objc_autoreleasePoolPush
    mov x22, x0
    CLS x0, NSData
    mov x2, x21
    ldr x3, [sp]
    MSG "dataWithBytes:length:"
    mov x23, x0
    CLS x0, NSData
    ldr x2, [x19, #ST_VAL]
    ldr w3, [x19, #ST_VLEN]
    MSG "dataWithBytes:length:"
    mov x24, x0
    ADR x25, sk_pkeys
    LDG w26, x9, sk_npkeys
4:  cbz w26, 6f
    sub w26, w26, #1
    ldr x0, [x25], #8
    GOT x9, _kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA1
    ldr x1, [x9]
    mov x2, x24
    mov x3, x23
    mov x4, #0
    bl _SecKeyVerifySignature
    and w0, w0, #0xff
    cbz w0, 4b
    mov w9, #1
    str w9, [x19, #ST_SIGNED]
6:  mov x0, x22
    bl _objc_autoreleasePoolPop
    mov x0, x21
    bl _free
    ldr w0, [x19, #ST_SIGNED]
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- who looks how
; Ldefault(x0 SO*, x1 most, x2 least): nothing but the default skin of that id (tab_list.rs default_skin). Leaf
Ldefault:
    eor x1, x1, x2
    lsr x2, x1, #32
    eor w1, w1, w2
    mov w2, #18
    sdiv w9, w1, w2
    msub w1, w9, w2, w1             ; Math.floorMod
    add w9, w1, w2
    cmp w1, #0
    csel w1, w9, w1, lt
Ldefault_is:                        ; w1 which
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    str w1, [x0, #SO_DEF]
    cmp w1, #9
    cset w1, lo
    str w1, [x0, #SO_SLIM]
    ret

; Lwhole(x0 ST *const from[3] by KIND_*, or 0, x1 SO*) -> w0 1: skins.rs lookup. Every picture named must be there, or
; none counts
Lwhole:
    ENTER 32
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [sp]
    mov w21, #0
    mov w22, #1
1:  ldr x0, [x19, w21, uxtw #3]
    cbz x0, 2f
    add x9, x0, #ST_URL
    ldr x9, [x9, w21, uxtw #3]
    cbz x9, 2f
    mov w1, w21
    bl Ltx
    cmp w0, #TXS_FAILED
    b.eq 8f
    cmp w0, #TXS_READY
    csel w22, w22, wzr, eq
    mov x9, sp
    str x1, [x9, w21, uxtw #3]
2:  add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    cbz w22, 8f
    ldp x9, x10, [sp]
    cbz x9, 3f
    ldr x11, [x9, #TX_PIX]
    ldr w12, [x9, #TX_ID]
    str x11, [x20, #SO_SKIN]
    str w12, [x20, #SO_SKINID]
    ldr x11, [x19]
    ldr w12, [x11, #ST_SLIM]
    str w12, [x20, #SO_SLIM]
3:  cbz x10, 4f
    ldr x11, [x10, #TX_PIX]
    ldr w12, [x10, #TX_ID]
    str x11, [x20, #SO_CAPE]
    str w12, [x20, #SO_CAPEID]
4:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _skin_player(const u64 uuid[2], w1 1 = the one who plays here, SO *out): PlayerInfo.getSkin. Other players' textures
; must be signed. Starts what is missing, so ask only for somebody who is drawn
FN _skin_player
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x0, x2
    ldp x1, x2, [x19]
    bl Ldefault
    LDG w9, x9, sk_on
    cbz w9, 9f
    mov x22, #0
    mov x0, x19
    bl _play_info
    cbz x0, 1f
    ldr x1, [x0, #PI_PROPS]
    ldr x2, [x0, #PI_PROPLEN]
    cbz x1, 1f
    cbz x2, 1f
    mov w0, #STK_PROPS
    bl Lset
    mov x22, x0
    cbz x0, 9f
    ldr x9, [x0, #ST_VAL]
    cbnz x9, 3f
    mov x22, #0
1:  ADR x9, sk_kp                   ; not in the list, or without a picture there: as it was when it left
    mov w10, #MAX_KP
    ldp x11, x12, [x19]
2:  ldp x13, x14, [x9]
    cmp x13, x11
    ccmp x14, x12, #0, eq
    b.eq 25f
    add x9, x9, #KP_SIZE
    subs w10, w10, #1
    b.ne 2b
    b 3f
25: ldp x1, x2, [x9, #KP_PTR]
    cbz x1, 3f
    mov w0, #STK_PROPS
    bl Lset
    mov x22, x0
3:  cbnz w20, 4f
    cbz x22, 9f
    mov x0, x22
    bl Lsigned
    cbz w0, 9f
    stp x22, x22, [sp]
    str x22, [sp, #16]
    b 6f
4:  ADR x23, sk_acc                 ; what the server left out comes from the sign-in (fill_from_account)
    ldr w9, [x23, #ST_USED]
    cmp w9, #0
    csel x23, x23, xzr, ne
    stp x23, x23, [sp]
    str x22, [sp, #16]
    cbz x22, 6f
    ldp x9, x10, [x22, #ST_URL]
    cmp x9, #0
    csel x9, x23, x22, eq
    cmp x10, #0
    csel x10, x23, x22, eq
    stp x9, x10, [sp]
6:  mov x0, sp
    mov x1, x21
    bl Lwhole
9:  LEAVE

; Lask(x0 ST*) -> x0 cstr, the textures the services give its name or id, or 0 (skins.rs Resolver.state_for_game)
Lask:
    ENTER
    mov x19, x0
    bl _rt_time_ns
    mov x20, x0
    ADR x21, sk_rs
    mov w22, #0
    mov x23, #0                     ; a free one, or the oldest that is answered
    mov x24, #-1
    ldr w25, [x19, #ST_DYN]
1:  ldr w9, [x21, #RS_STATE]
    cbz w9, 5f
    cmp w9, #2
    b.ne 2f
    ldr x10, [x21, #RS_USED]
    sub x11, x20, x10
    MOV64 x12, PROFILE_S * 1000000000
    cmp x11, x12
    b.hs 4f
    cmp x10, x24
    b.hs 2f
    mov x24, x10
    mov x23, x21
2:  ldr w9, [x21, #RS_DYN]
    cmp w9, w25
    b.ne 6f
    cmp w9, #DYN_NAME
    b.eq 3f
    ldp x9, x10, [x21, #RS_UUID]
    ldp x11, x12, [x19, #ST_ID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 6f
    b 35f
3:  add x0, x21, #RS_NAME
    add x1, x19, #ST_NAME
    bl _strcmp
    cbnz w0, 6f
35: ldr w9, [x21, #RS_STATE]
    cmp w9, #2
    b.ne 9f
    str x20, [x21, #RS_USED]
    ldr x0, [x21, #RS_VAL]
    LEAVE
4:  ldr x0, [x21, #RS_VAL]          ; nobody asked for ten minutes
    bl _free
    stp xzr, xzr, [x21]
    str xzr, [x21, #RS_VAL]
5:  cbz x24, 6f
    mov x23, x21
    mov x24, #0
6:  add x21, x21, #RS_SIZE
    add w22, w22, #1
    cmp w22, #MAX_RS
    b.lo 1b
    cbz x23, 9f
    ADR x9, sk_nprof
    ldr w10, [x9]
    cmp w10, #MAX_JOBS
    b.hs 9f
    add w10, w10, #1
    str w10, [x9]
    mov x21, x23
    ldr x0, [x21, #RS_VAL]
    bl _free
    str xzr, [x21, #RS_VAL]
    mov w9, #1
    ADR x10, sk_nextid
    ldr w22, [x10]
    add w22, w22, #1
    str w22, [x10]
    stp w9, w22, [x21]
    str x20, [x21, #RS_USED]
    str w25, [x21, #RS_DYN]
    ldp x9, x10, [x19, #ST_ID]
    stp x9, x10, [x21, #RS_UUID]
    ldp x9, x10, [x19, #ST_NAME]
    ldr x11, [x19, #ST_NAME+16]
    stp x9, x10, [x21, #RS_NAME]
    str x11, [x21, #RS_NAME+16]
    mov w0, #JO_SIZE
    bl _rt_alloc
    mov w9, #JOB_PROFILE
    ADR x10, sk_rs
    sub x10, x21, x10
    mov w11, #RS_SIZE
    udiv x10, x10, x11
    stp w9, w10, [x0, #JO_KIND]
    str w22, [x0, #JO_ID]
    str w25, [x0, #JO_DYN]
    ldp x9, x10, [x21, #RS_UUID]
    stp x9, x10, [x0, #JO_UUID]
    add x9, x0, #JO_URL
    ldp x10, x11, [x21, #RS_NAME]
    ldr x12, [x21, #RS_NAME+16]
    stp x10, x11, [x9]
    str x12, [x9, #16]
    bl Lstart
9:  mov x0, #0
    LEAVE

; _skin_head(w0 STK_* or a tag type, x1 bytes, w2 how many, SO *out): PlayerSkinRenderCache.getOrDefault of a head's
; profile (skins.rs head_skin). Its cape is nobody's business. The next two are for those who have an item
FN _skin_head
    ENTER
    mov x21, x3
    mov w22, w0
    mov x23, x1
    mov w24, w2
    mov x0, x3
    mov w1, #DEF_STEVE
    bl Ldefault_is
    LDG w9, x9, sk_on
    cbz w9, 9f
    mov w0, w22
    mov x1, x23
    mov w2, w24
    bl Lset
    cbz x0, 9f
    mov x19, x0
    mov x0, x21
    ldp x1, x2, [x19, #ST_ID]
    bl Ldefault
    ldr w9, [x19, #ST_MODEL]        ; the profile's word on the arms, for a mannequin
    cbz w9, 1f
    cmp w9, #1
    cset w9, eq
    str w9, [x21, #SO_SLIM]
1:  ldr x9, [x19, #ST_PATCH]
    cbz x9, 2f
    mov x0, x19
    bl Lpatch
    cbz x0, 2f
    ldr w9, [x19, #ST_MODEL]
    cmp w9, #1
    cset w9, eq
    b 5f
2:  mov x20, x19
    ldr w9, [x19, #ST_DYN]
    cbz w9, 3f
    ldr x9, [x19, #ST_VAL]
    cbnz x9, 3f
    mov x0, x19
    bl Lask
    cbz x0, 9f
    mov x23, x0
    bl _strlen
    mov w2, w0
    mov w0, #STK_VALUE
    mov x1, x23
    bl Lset
    cbz x0, 9f
    mov x20, x0
3:  ldr x9, [x20, #ST_URL]
    cbz x9, 9f
    mov x0, x20
    mov w1, #KIND_SKIN
    bl Ltx
    cmp w0, #TXS_READY
    b.ne 9f
    mov x0, x1
    ldr w9, [x19, #ST_MODEL]
    ldr w10, [x20, #ST_SLIM]
    cmp w9, #1
    cset w11, eq
    cmp w9, #0
    csel w9, w10, w11, eq
5:  str w9, [x21, #SO_SLIM]
    ldr x9, [x0, #TX_PIX]
    ldr w10, [x0, #TX_ID]
    str x9, [x21, #SO_SKIN]
    str w10, [x21, #SO_SKINID]
9:  LEAVE

; _skin_head_nbt(const NV *profile or 0, SO *out): a skull block's
FN _skin_head_nbt
    mov x3, x1
    cbz x0, 1f
    ldp x1, x9, [x0, #NV_PTR]
    sub x2, x9, x1
    ldr w0, [x0, #NV_TYPE]
    cmp w0, #TAG_STRING
    ccmp w0, #TAG_COMPOUND, #4, ne
    b.eq _skin_head
1:  mov x0, x3
    mov w1, #DEF_STEVE
    b Ldefault_is

; _skin_head_item(const SK*, SO *out): an item's minecraft:profile, its own or a server's
FN _skin_head_item
    ENTER NV_SIZE+RB_SIZE
    mov x19, x0
    mov x20, x1
    CSTR x1, "minecraft:profile"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    mov x1, x20
    bl _skin_head_nbt
    LEAVE
1:  ldr x9, [x19, #SK_COMP]
    cbz x9, 2f
    LDG w1, x9, sk_ctype
    cbz w1, 2f
    sub w1, w1, #1
    mov x0, x19
    add x2, sp, #NV_SIZE
    bl _nb_comp_find
    cmp w0, #1
    b.ne 2f
    ldp x1, x9, [sp, #NV_SIZE+RB_PTR]
    sub x2, x9, x1
    mov w0, #STK_WIRE
    mov x3, x20
    bl _skin_head
    LEAVE
2:  mov x0, #0
    mov x1, x20
    bl _skin_head_nbt
    LEAVE

; _skin_keep(const PI*): a player leaves the list; whoever still stands in the world keeps the look (a server's own
; figures are listed for a moment only). _play_gone points here
FN _skin_keep
    ENTER
    mov x19, x0
    ldr x20, [x19, #PI_PROPS]
    ldr x21, [x19, #PI_PROPLEN]
    cbz x20, 9f
    cbz x21, 9f
    MOV32 w9, 65536
    cmp x21, x9
    b.hi 9f
    ldp x11, x12, [x19, #PI_UUID]
    ADR x22, sk_kp
    mov w10, #MAX_KP
1:  ldp x13, x14, [x22]
    cmp x13, x11
    ccmp x14, x12, #0, eq
    b.eq 2f
    add x22, x22, #KP_SIZE
    subs w10, w10, #1
    b.ne 1b
    ADR x9, sk_nextkp               ; the oldest makes room
    ldr w10, [x9]
    and w10, w10, #MAX_KP-1
    add w11, w10, #1
    str w11, [x9]
    ADR x22, sk_kp
    add x22, x22, x10, lsl #5
2:  ldr x0, [x22, #KP_PTR]
    bl _free
    ldp x9, x10, [x19, #PI_UUID]
    stp x9, x10, [x22]
    mov x0, x20
    mov w1, w21
    bl Lcopy
    stp x0, x21, [x22, #KP_PTR]
9:  LEAVE

; _skin_account_post(const char *json, len): _skin_account for other threads; it happens in the next frame. MT
FN _skin_account_post
    ENTER
    mov x20, x1
    bl Lcopy
    mov x19, x0
    LOCK
    ADR x9, sk_post
    ldr x21, [x9]
    stp x19, x20, [x9]
    UNLOCK
    mov x0, x21
    bl _free
    LEAVE

; _skin_account(const char *json, len) or (0, 0): the services' answer about the account's profile, which the sign-in
; has anyway: its ACTIVE skin and cape (skins.rs services_profile_textures), for the one who plays here where a server
; names none and in worlds of one's own. Nothing is sent for it but the address of the picture. Main thread
.set AC_JV, 16
.set AC_TEXT, AC_JV+JV_SIZE
FN _skin_account
    ENTER AC_TEXT+1024+8
    mov x20, x0
    mov x21, x1
    ADR x19, sk_acc
    mov x0, x19
    bl Lno_urls
    mov x0, x19
    mov w1, #0
    mov x2, #ST_SIZE
    bl _memset
    cbz x20, 9f
    mov w9, #1
    str w9, [x19, #ST_USED]
    mov w22, #KIND_SKIN
1:  mov w23, #0
2:  CSTR x25, "state"
    bl 7f
    cmp w0, #1
    b.ne 5f
    ldp x0, x1, [sp, #AC_JV+JV_PTR]
    CSTR x2, "ACTIVE"
    bl Lis
    cbnz w0, 3f
    add w23, w23, #1
    cmp w23, #64
    b.lo 2b
    b 5f
3:  CSTR x25, "url"
    bl 7f
    cmp w0, #1
    b.ne 5f
    add x0, sp, #AC_JV
    add x1, sp, #AC_TEXT
    mov x2, #1024
    bl _json_str
    tbnz x0, #63, 5f
    add x0, sp, #AC_TEXT
    bl Lurl
    add x9, x19, #ST_URL
    str x0, [x9, w22, uxtw #3]
    cbnz w22, 5f
    CSTR x25, "variant"
    bl 7f
    cmp w0, #1
    b.ne 5f
    add x0, sp, #AC_JV
    add x1, sp, #AC_TEXT
    mov x2, #64
    bl _json_str
    add x0, sp, #AC_TEXT
    CSTR x1, "slim"
    bl _strcasecmp
    cmp w0, #0
    cset w9, eq
    str w9, [x19, #ST_SLIM]
5:  add w22, w22, #1
    cmp w22, #2
    b.lo 1b
9:  LEAVE
7:  mov x24, x30                    ; field x25 of entry w23
    CSTR x9, "skins"
    CSTR x10, "capes"
    cmp w22, #0
    csel x9, x9, x10, eq
    stp x23, x25, [sp, #-32]!
    str x9, [sp]
    str x23, [sp, #8]
    str x25, [sp, #16]
    add x0, sp, #32+AC_TEXT
    mov x1, #64
    CSTR x2, "%s|%ld|%s"
    bl _snprintf
    add sp, sp, #32
    mov x0, x20
    mov x1, x21
    add x2, sp, #AC_TEXT
    add x3, sp, #AC_JV
    bl _json_find
    ret x24
