; Files of the player's own Minecraft install: reads the asset index, checks a file's SHA-1 against it and decodes
; Ogg Vorbis with AudioToolbox, piece by piece. The JSON scanner is here too. Used by soundev.s. Everything
; stays in memory. The index and the files are untrusted: every read is bounded, no text from the index gets
; into a path, and whatever looks wrong is refused.
.include "macros.inc"
.include "contract.inc"
.include "sound.inc"

.set PATH_BYTES, 1024
.set PIECE, 16384                   ; bytes read at a time for the SHA-1

; What the index says about a file: SHA-1, size in bytes
.set E_HASH, 0
.set E_SIZE, 20

; ---- Objects ----

; object_path(cstr minecraft_dir, const u8 sha1[20], out[PATH_BYTES]) -> 1, or 0 when it is too long
.set OP_HEX, 32                     ; 41 bytes. The first 32 hold the arguments of snprintf.
.p2align 2
object_path:
    ENTER 80
    ; objects/<first byte>/<hash>, spelled from the 20 bytes
    ADR x9, hex_digits
    add x10, sp, #OP_HEX
    mov x11, #0
2:  ldrb w12, [x1, x11]
    lsr w13, w12, #4
    and w12, w12, #15
    ldrb w13, [x9, x13]
    ldrb w12, [x9, x12]
    strb w13, [x10], #1
    strb w12, [x10], #1
    add x11, x11, #1
    cmp x11, #20
    b.lo 2b
    strb wzr, [x10]
    ldrb w9, [x1]
    add x10, sp, #OP_HEX
    stp x0, x9, [sp]
    str x10, [sp, #16]
    mov x0, x2
    mov x1, #PATH_BYTES
    CSTR x2, "%s/assets/objects/%02x/%s"
    bl _snprintf
    cmp w0, #PATH_BYTES
    cset w0, lo
    LEAVE

.section __TEXT,__const
hex_digits: .ascii "0123456789abcdef"

; Locals of _sounds_object
.set SO_SIZE, 0
.set SO_SHA, 8                      ; 20 bytes
.set SO_PATH, 32

; _sounds_object(cstr minecraft_dir, const u8 sha1[20], w2 size) -> the asset with this hash and size, malloc'd,
; or NULL when it is missing or its bytes do not have them. Any thread.
FN _sounds_object
    ENTER SO_PATH+PATH_BYTES
    mov x21, x1
    mov w22, w2
    add x2, sp, #SO_PATH
    bl object_path
    cbz w0, 8f
    add x0, sp, #SO_PATH
    mov x1, x22
    add x2, sp, #SO_SIZE
    bl _sounds_file
    cbz x0, 8f
    mov x20, x0
    ; Size and SHA-1 must be those of the index
    ldr x1, [sp, #SO_SIZE]
    cmp x1, x22
    b.ne 7f
    add x2, sp, #SO_SHA
    bl _CC_SHA1
    add x0, sp, #SO_SHA
    mov x1, x21
    mov x2, #20
    bl _memcmp
    cbnz w0, 7f
    mov x0, x20
    b 9f
7:  mov x0, x20
    bl _free
8:  mov x0, #0
9:  LEAVE

; _sounds_file(path, x1 most bytes, u64 *size) -> malloc'd bytes and a 0 behind them, or NULL unless it is a
; regular file of 1 to x1 bytes that can be read in full. Unlike _rt_read_file it neither blocks on a pipe
; nor stops the game when a file claims to be huge. Any thread.
FN _sounds_file
    ENTER 160                       ; struct stat, 144 bytes
    mov x19, x1
    mov x20, x2
    MOV32 w1, 0x1000004             ; O_RDONLY|O_NONBLOCK|O_CLOEXEC
    str xzr, [sp]
    bl _open
    tbnz w0, #31, 8f
    mov w21, w0
    mov x1, sp
    bl _fstat
    cbnz w0, 7f
    ldrh w9, [sp, #4]               ; st_mode
    and w9, w9, #0xf000
    cmp w9, #0x8000                 ; S_IFREG
    b.ne 7f
    ldr x22, [sp, #96]              ; st_size
    sub x9, x22, #1
    cmp x9, x19
    b.hs 7f
    add x0, x22, #1
    bl _malloc
    cbz x0, 7f
    mov x23, x0
    strb wzr, [x23, x22]
    mov x24, #0
1:  mov w0, w21
    add x1, x23, x24
    sub x2, x22, x24
    bl _read
    cmp x0, #0
    b.le 6f
    add x24, x24, x0
    cmp x24, x22
    b.lo 1b
    mov w0, w21
    bl _close
    str x22, [x20]
    mov x0, x23
    b 9f
6:  mov x0, x23
    bl _free
7:  mov w0, w21
    bl _close
8:  mov x0, #0
9:  LEAVE

; ---- The index ----
; {"objects": {"minecraft/sounds/dig/stone1.ogg": {"hash": "<40 hex>", "size": 7434}, ...}}
; A scanner over [x19, x20). The _sc_ functions share these two registers, move x19 forward and never
; read at or past x20. No recursion, so nesting depth costs nothing. Brackets are only counted, not
; matched by kind: a sloppy index does no harm.

; _sc_ws(): skips white space -> w0 the next character, not consumed, or 0 at the end
FN _sc_ws
1:  cmp x19, x20
    b.hs 2f
    ldrb w0, [x19]
    cmp w0, #' '
    ccmp w0, #'\n', #4, ne
    ccmp w0, #'\r', #4, ne
    ccmp w0, #'\t', #4, ne
    b.ne 3f
    add x19, x19, #1
    b 1b
2:  mov w0, #0
3:  ret

; _sc_str(): takes the string at x19 -> x0 its first byte, x1 its length, escapes left as they are.
; x0 = NULL if there is no string or it does not end.
FN _sc_str
    cmp x19, x20
    b.hs 8f
    ldrb w9, [x19]
    cmp w9, #'"'
    b.ne 8f
    add x0, x19, #1
    mov x10, x0
1:  cmp x10, x20
    b.hs 8f
    ldrb w9, [x10], #1
    cmp w9, #'\\'
    b.eq 2f
    cmp w9, #'"'
    b.ne 1b
    mov x19, x10
    sub x1, x10, x0
    sub x1, x1, #1
    ret
2:  add x10, x10, #1                ; the escaped character
    b 1b
8:  mov x0, #0
    ret

; _sc_skip(): takes one value of any kind -> 1, or 0 if it is malformed or does not end
FN _sc_skip
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x21, [sp, #16]
    mov x21, #0                     ; open brackets
1:  bl _sc_ws
    cbz w0, 8f
    cmp w0, #'"'
    b.eq 3f
    cmp w0, #'{'
    b.eq 4f
    cmp w0, #'['
    b.eq 4f
    cmp w0, #'}'
    b.eq 5f
    cmp w0, #']'
    b.eq 5f
    cmp w0, #','
    b.eq 6f
    cmp w0, #':'
    b.eq 6f
    ; Number, true, false or null: up to the next character that cannot belong to it
2:  add x19, x19, #1
    cmp x19, x20
    b.hs 7f
    ldrb w9, [x19]
    cmp w9, #' '
    b.ls 7f
.irp c, 0x2c, 0x3a, 0x22, 0x7b, 0x7d, 0x5b, 0x5d    ; , : " { } [ ]
    cmp w9, #\c
    b.eq 7f
.endr
    b 2b
3:  bl _sc_str
    cbz x0, 8f
    b 7f
4:  add x19, x19, #1
    add x21, x21, #1
    b 1b
5:  cbz x21, 8f
    add x19, x19, #1
    sub x21, x21, #1
    b 7f
6:  cbz x21, 8f
    add x19, x19, #1
    b 1b
7:  cbnz x21, 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _sc_key(): inside an object, takes the next key and its colon -> x0 key, x1 length. At the closing
; bracket, which it takes too, x0 = NULL and x2 = 1. On anything else x0 = NULL and x2 = 0.
FN _sc_key
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _sc_ws
    cmp w0, #','
    b.ne 1f
    add x19, x19, #1
    bl _sc_ws
1:  cmp w0, #'}'
    b.eq 2f
    bl _sc_str
    cbz x0, 8f
    stp x0, x1, [sp, #16]
    bl _sc_ws
    cmp w0, #':'
    b.ne 8f
    add x19, x19, #1
    ldp x0, x1, [sp, #16]
    b 9f
2:  add x19, x19, #1
    mov x0, #0
    mov x2, #1
    b 9f
8:  mov x0, #0
    mov x2, #0
9:  ldp x29, x30, [sp], #32
    ret

; _sounds_index(const char *text, length, context, find, w4 most bytes of a file): reads an asset index. Calls
; find(x0 key, x1 length, x2 context) -> E_ record or NULL for every asset and fills the records: SHA-1 in 20
; bytes, then the size as u32. An asset with a malformed hash, or a size not from 1 to w4 (at most
; 99999999), is left alone. What was found before a malformed part stays, since the files must match their
; SHA-1 anyway.
FN _sounds_index
    ENTER 16
    stp x3, x4, [sp]
    mov x19, x0
    add x20, x0, x1
    mov x21, x2
    bl _sc_ws
    cmp w0, #'{'
    b.ne 9f
    add x19, x19, #1
1:  bl _sc_key                       ; members of the root
    cbz x0, 9f
    cmp x1, #7
    b.ne 2f
    CSTR x1, "objects"
    mov x2, #7
    bl _memcmp
    cbnz w0, 2f
    bl _sc_ws
    cmp w0, #'{'
    b.eq 3f
2:  bl _sc_skip
    cbnz w0, 1b
    b 9f

3:  add x19, x19, #1
4:  bl _sc_key                       ; one asset
    cbnz x0, 5f
    cbnz x2, 1b
    b 9f
5:  mov x2, x21
    ldr x9, [sp]
    blr x9
    cbz x0, 6f
    mov x22, x0                     ; its record
    bl _sc_ws
    cmp w0, #'{'
    b.eq 7f
6:  bl _sc_skip
    cbnz w0, 4b
    b 9f

7:  add x19, x19, #1
    mov x23, #0                     ; first character of the hash value
    mov x24, #0                     ; behind it
    mov x25, #0                     ; the same for the size
    mov x26, #0
1:  bl _sc_key                       ; members of the asset
    cbnz x0, 2f
    cbz x2, 9f
    mov x0, x22
    ldr w1, [sp, #8]
    bl take_asset
    b 4b
2:  mov w27, #0                     ; 1 = hash, 2 = size
    cmp x1, #4
    b.ne 3f
    ldr w9, [x0]
    MOV32 w10, 0x68736168           ; "hash"
    cmp w9, w10
    cset w27, eq
    MOV32 w10, 0x657a6973           ; "size"
    cmp w9, w10
    b.ne 3f
    mov w27, #2
3:  bl _sc_ws
    mov x28, x19
    bl _sc_skip
    cbz w0, 9f
    cmp w27, #1
    csel x23, x28, x23, eq
    csel x24, x19, x24, eq
    cmp w27, #2
    csel x25, x28, x25, eq
    csel x26, x19, x26, eq
    b 1b
9:  LEAVE

; take_asset(x0 E_ record, w1 most bytes), part of _sounds_index: stores the hash x23..x24 and the size x25..x26 if
; they are a string of exactly 40 lower-case hex digits and a whole number from 1 to w1
.p2align 2
take_asset:
    sub x9, x24, x23
    cmp x9, #42                     ; with the quotes
    b.ne 9f
    ldrb w9, [x23]
    cmp w9, #'"'
    b.ne 9f
    sub x9, x26, x25
    sub x9, x9, #1
    cmp x9, #8                      ; 1 to 8 digits
    b.hs 9f
    mov w10, #0
    mov w11, #10
1:  ldrb w9, [x25], #1
    sub w9, w9, #'0'
    cmp w9, #9
    b.hi 9f
    madd w10, w10, w11, w9
    cmp x25, x26
    b.lo 1b
    sub w9, w10, #1
    cmp w9, w1
    b.hs 9f
    str wzr, [x0, #E_SIZE]          ; not valid while half written
    mov x11, #0
2:  add x23, x23, #1
    ldrb w12, [x23]                 ; high digit into the low four bits, then the low digit
    sub w13, w12, #'0'
    sub w12, w12, #'a'
    add w14, w12, #10
    cmp w13, #10
    csel w13, w13, w14, lo
    ccmp w12, #6, #0, hs            ; a digit, or a to f
    b.hs 9f
    tbnz x11, #0, 3f
    lsl w15, w13, #4
    b 4f
3:  orr w13, w13, w15
    lsr x9, x11, #1
    strb w13, [x0, x9]
4:  add x11, x11, #1
    cmp x11, #40
    b.lo 2b
    str w10, [x0, #E_SIZE]
9:  ret

; ---- Decoding ----
; A DS keeps the file open and remembers where it is, so that a long one never is in memory as a whole. Any
; thread with an autorelease pool, one at a time for each DS. It must not move while it is open.

; Locals of _sounds_open
.set SD_FMT, 0                      ; AudioStreamBasicDescription, 40 bytes
.set SD_U32, 40
.set SD_VAL, 48
.set SD_CTX, 64                     ; CC_SHA1_CTX, 96 bytes
.set SD_SHA, 160                    ; 20 bytes
.set SD_STAT, 192                   ; struct stat, 144 bytes
.set SD_PIECE, 336                  ; PIECE bytes, or the path
.set SD_LOCALS, SD_PIECE + PIECE

; _sounds_open(DS *out, cstr minecraft_dir, const u8 sha1[20], w3 size) -> 1, or 0 with nothing left open if the
; asset is missing, does not have this hash and size, or is not a sound Ogg Vorbis file with one or two channels
; and 8 to 192 kHz
FN _sounds_open
    ENTER SD_LOCALS
    mov x19, x0
    mov x20, x2
    mov w21, w3
    stp xzr, xzr, [x19]
    stp x21, xzr, [x19, #DS_SIZE]
    stp xzr, xzr, [x19, #DS_EXT]
    str xzr, [x19, #DS_MEM]
    mov w9, #-1
    str w9, [x19, #DS_FD]
    mov x0, x1
    mov x1, x20
    add x2, sp, #SD_PIECE
    bl object_path
    cbz w0, 8f
    add x0, sp, #SD_PIECE
    MOV32 w1, 0x1000004             ; O_RDONLY|O_NONBLOCK|O_CLOEXEC
    str xzr, [sp]
    bl _open
    tbnz w0, #31, 8f
    str w0, [x19, #DS_FD]
    add x1, sp, #SD_STAT
    bl _fstat
    cbnz w0, 8f
    ldrh w9, [sp, #SD_STAT+4]       ; st_mode
    and w9, w9, #0xf000
    cmp w9, #0x8000                 ; S_IFREG
    b.ne 8f
    ldr x9, [sp, #SD_STAT+96]       ; st_size
    cmp x9, x21
    b.ne 8f

    add x0, sp, #SD_CTX
    bl _CC_SHA1_Init
    mov x22, #0
1:  cmp x22, x21
    b.hs 2f
    ldr w0, [x19, #DS_FD]
    add x1, sp, #SD_PIECE
    mov x2, #PIECE
    mov x3, x22
    bl _pread
    cmp x0, #0
    b.le 8f
    cbnz x22, 3f
    cmp x0, #4                      ; only Ogg gets as far as the system's parsers
    b.lo 8f
    ldr w9, [sp, #SD_PIECE]
    MOV32 w10, 0x5367674f           ; "OggS"
    cmp w9, w10
    b.ne 8f
3:  add x22, x22, x0
    mov w2, w0
    add x0, sp, #SD_CTX
    add x1, sp, #SD_PIECE
    bl _CC_SHA1_Update
    b 1b
2:  add x0, sp, #SD_SHA
    add x1, sp, #SD_CTX
    bl _CC_SHA1_Final
    add x0, sp, #SD_SHA
    mov x1, x20
    mov x2, #20
    bl _memcmp
    cbnz w0, 8f
    b opened

; _sounds_open_mem(DS *out, u8 *bytes, x2 size) -> the same for a file in memory, from a resource pack. The bytes come from
; malloc and belong to the DS from now on, also when this fails
FN _sounds_open_mem
    ENTER SD_LOCALS
    mov x19, x0
    stp xzr, xzr, [x19]
    stp x2, xzr, [x19, #DS_SIZE]
    stp xzr, xzr, [x19, #DS_EXT]
    str x1, [x19, #DS_MEM]
    mov w9, #-1
    str w9, [x19, #DS_FD]
    cbz x1, 8f
    cmp x2, #4                      ; only Ogg gets as far as the system's parsers
    b.lo 8f
    ldr w9, [x1]
    MOV32 w10, 0x5367674f           ; "OggS"
    cmp w9, w10
    b.ne 8f
opened:                             ; both: the frame, x19 = DS
    mov x0, x19
    ADR x1, source_read
    mov x2, #0
    ADR x3, source_size
    mov x4, #0
    MOV32 w5, 0x4f676766            ; 'Oggf'
    add x6, x19, #DS_FILE
    bl _AudioFileOpenWithCallbacks
    cbnz w0, 8f
    mov w9, #4
    str w9, [sp, #SD_U32]
    ldr x0, [x19, #DS_FILE]
    MOV32 w1, 0x66666d74            ; 'ffmt', kAudioFilePropertyFileFormat
    add x2, sp, #SD_U32
    add x3, sp, #SD_VAL
    bl _AudioFileGetProperty
    cbnz w0, 8f
    ldr w9, [sp, #SD_VAL]
    MOV32 w10, 0x4f676766
    cmp w9, w10
    b.ne 8f
    ldr x0, [x19, #DS_FILE]
    mov w1, #0
    add x2, x19, #DS_EXT
    bl _ExtAudioFileWrapAudioFileID
    cbnz w0, 8f
    mov w9, #40
    str w9, [sp, #SD_U32]
    ldr x0, [x19, #DS_EXT]
    MOV32 w1, 0x66666d74            ; 'ffmt', kExtAudioFileProperty_FileDataFormat
    add x2, sp, #SD_U32
    add x3, sp, #SD_FMT
    bl _ExtAudioFileGetProperty
    cbnz w0, 8f
    ldr w9, [sp, #SD_FMT+8]
    MOV32 w10, 0x766f7262           ; 'vorb': only Vorbis gets as far as a codec
    cmp w9, w10
    b.ne 8f
    ldr w22, [sp, #SD_FMT+28]       ; channels
    sub w9, w22, #1
    cmp w9, #2
    b.hs 8f
    ldr d0, [sp, #SD_FMT]           ; 8000 to 192000 Hz, false for a NaN
    mov w9, #8000
    scvtf d1, w9
    fcmp d0, d1
    b.lt 8f
    MOV32 w9, 192000
    scvtf d1, w9
    fcmp d0, d1
    b.hi 8f
    fcvtzu w9, d0
    stp w22, w9, [x19, #DS_CH]
    mov w9, #8
    str w9, [sp, #SD_U32]
    ldr x0, [x19, #DS_EXT]
    MOV32 w1, 0x2366726d            ; '#frm', kExtAudioFileProperty_FileLengthFrames
    add x2, sp, #SD_U32
    add x3, x19, #DS_FRAMES
    bl _ExtAudioFileGetProperty
    cbnz w0, 8f

    ; Ask for i16 at the rate and with the channels of the file
    MOV32 w9, 0x6c70636d            ; 'lpcm', signed | packed
    mov w10, #12
    stp w9, w10, [sp, #SD_FMT+8]
    lsl w23, w22, #1                ; bytes per frame
    mov w10, #1
    stp w23, w10, [sp, #SD_FMT+16]
    stp w23, w22, [sp, #SD_FMT+24]
    mov w10, #16
    stp w10, wzr, [sp, #SD_FMT+32]
    ldr x0, [x19, #DS_EXT]
    MOV32 w1, 0x63666d74            ; 'cfmt', client data format
    mov w2, #40
    add x3, sp, #SD_FMT
    bl _ExtAudioFileSetProperty
    cbnz w0, 8f
    mov w0, #1
    b 9f
8:  mov x0, x19
    bl _sounds_close
    mov w0, #0
9:  LEAVE

; _sounds_read(DS*, i16 *out, w2 frames) -> frames written: fewer only at the end of the file, 0 behind it, -1 when
; it is damaged. Two channels are interleaved.
FN _sounds_read
    ENTER 32                        ; AudioBufferList with one buffer, 24 bytes, and the count
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
1:  subs w9, w21, w22
    b.eq 8f
    str w9, [sp, #24]
    ldr w10, [x19, #DS_CH]
    lsl w11, w10, #1
    mul w12, w9, w11
    mov w13, #1
    stp w13, wzr, [sp]
    stp w10, w12, [sp, #8]
    umaddl x12, w22, w11, x20
    str x12, [sp, #16]
    ldr x0, [x19, #DS_EXT]
    add x1, sp, #24
    mov x2, sp
    bl _ExtAudioFileRead
    cbnz w0, 7f
    ldr w9, [sp, #24]
    cbz w9, 8f                      ; the end
    sub w10, w21, w22
    cmp w9, w10
    b.hi 7f
    add w22, w22, w9
    b 1b
7:  mov w22, #-1
8:  mov w0, w22
    LEAVE

; _sounds_rewind(DS*) -> 1, or 0 when it cannot: the next read starts with the first frame
FN _sounds_rewind
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x0, #DS_EXT]
    mov x1, #0
    bl _ExtAudioFileSeek
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; _sounds_close(DS*): also one that is closed already
FN _sounds_close
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #DS_EXT]
    cbz x0, 1f
    bl _ExtAudioFileDispose         ; leaves the AudioFileID open
1:  ldr x0, [x19, #DS_FILE]
    cbz x0, 2f
    bl _AudioFileClose
2:  stp xzr, xzr, [x19, #DS_FILE]
    ldr w0, [x19, #DS_FD]
    tbnz w0, #31, 3f
    bl _close
3:  mov w9, #-1
    str w9, [x19, #DS_FD]
    ldr x0, [x19, #DS_MEM]
    str xzr, [x19, #DS_MEM]
    bl _free
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; source_read(DS*, i64 position, w2 count, void *out, u32 *actual) -> 0: AudioFile_ReadProc. Reads past the end
; are cut short.
.p2align 2
source_read:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x4, [sp, #16]
    ldr x10, [x0, #DS_SIZE]
    cmp x1, x10
    csel x1, x1, x10, lo            ; unsigned, so a negative position becomes the end
    sub x10, x10, x1
    mov w2, w2
    cmp x2, x10
    csel x2, x2, x10, lo
    ldr x9, [x0, #DS_MEM]
    cbnz x9, 5f
    ldr w0, [x0, #DS_FD]
    mov x9, x1
    mov x1, x3
    mov x3, x9
    bl _pread
    cmp x0, #0
    csel x0, x0, xzr, gt
6:  ldr x4, [sp, #16]
    str w0, [x4]
    mov w0, #0
    ldp x29, x30, [sp], #32
    ret
5:  add x1, x9, x1
    mov x0, x3
    str x2, [sp, #24]
    bl _memcpy
    ldr x0, [sp, #24]
    b 6b

; source_size(DS*) -> bytes: AudioFile_GetSizeProc
.p2align 2
source_size:
    ldr x0, [x0, #DS_SIZE]
    ret
