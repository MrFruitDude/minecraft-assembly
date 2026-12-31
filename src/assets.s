; Textures and font from the player's own Minecraft install, read at run time and kept in memory only.
; Finds the official 26.4.1 client jar by its SHA-1, reads zip entries, decodes PNGs and lays the
; pictures out as our tiles. File contents are untrusted: every offset is checked before it is used.
;
; Beyond docs/API.md this exports
;   _assets_jar() -> path of the jar in use, or ""
;   _assets_missing: u32, tiles (and the font) that kept their generated picture since _assets_open
;   _zip_read(base, len, cstr entry, u64 *size): _assets_read for any zip in memory
.include "macros.inc"
.include "contract.inc"

; Error codes of _assets_open
.set AE_FOLDER, 1       ; no Minecraft folder
.set AE_VERSION, 2      ; folder found, the right version is not in it
.set AE_DAMAGED, 3      ; the right file is there but unreadable or altered

.set JAR_SIZE, 42629497
.set PATH_CAP, 1024
.set MAX_ENTRY, 64 << 20            ; largest zip entry we unpack
.set MAX_SIDE, 4096                 ; largest PNG side
.set MAX_LAX, 16384                 ; the same with resource packs: long strips of large frames
.set MAX_TEXELS, 0x2000000
.set MAX_RATIO, 1040                ; deflate cannot expand more than 1032 times

; z_stream of zlib
.set Z_IN, 0
.set Z_NIN, 8
.set Z_OUT, 24
.set Z_NOUT, 32
.set Z_TOTAL, 40
.set Z_SIZE, 112

; struct stat and struct dirent
.set ST_MODE, 4
.set ST_FSIZE, 96
.set ST_SIZE, 144
.set D_NAME, 21

.zerofill __DATA,__bss,as_map,8,3
.zerofill __DATA,__bss,as_len,8,3
.zerofill __DATA,__bss,as_error,4,2
.zerofill __DATA,__bss,as_damaged,4,2
.zerofill __DATA,__bss,_assets_missing,4,2
.globl _assets_missing
.zerofill __DATA,__bss,as_dir,PATH_CAP,3
.zerofill __DATA,__bss,as_jar,PATH_CAP,3

.section __TEXT,__const
jar_sha1:
    .byte 0xc5,0x1e,0xe7,0x11,0xa0,0x1f,0xe0,0x83,0x67,0x40
    .byte 0x32,0x48,0xf5,0x7a,0xb6,0xbe,0x85,0xb3,0x72,0xac

; ---------------------------------------------------------------- finding the jar

; Joins two names with a slash into a buffer of PATH_CAP bytes at \out. Goes to \long if they do not fit.
.macro JOIN out, a, b, long
    stp \a, \b, [sp]
    add x0, sp, #\out
    mov x1, #PATH_CAP
    CSTR x2, "%s/%s"
    bl _snprintf
    cmp w0, #PATH_CAP
    b.hs \long
.endm

; _assets_open() -> 0 or AE_*. Searches again on every call.
FN _assets_open
    ENTER 16+ST_SIZE
    bl _assets_close
    ADR x9, _assets_missing
    str wzr, [x9]
    ADR x9, as_damaged
    str wzr, [x9]
    ADR x19, as_dir
    strb wzr, [x19]
    CSTR x0, "MCASM_MINECRAFT_DIR"
    bl _getenv
    cbz x0, 1f
    ldrb w9, [x0]
    cbz w9, 1f
    mov x1, x0
    mov x0, x19
    mov x2, #PATH_CAP
    bl _strlcpy
    cmp x0, #PATH_CAP
    b.hs 7f
    b 2f
1:  CSTR x0, "HOME"
    bl _getenv
    cbz x0, 7f
    str x0, [sp]
    mov x0, x19
    mov x1, #PATH_CAP
    CSTR x2, "%s/Library/Application Support/minecraft"
    bl _snprintf
    cmp w0, #PATH_CAP
    b.hs 7f
2:  mov x0, x19
    add x1, sp, #16
    bl _stat
    cbnz w0, 7f
    ldrh w9, [sp, #16+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #0x4000                 ; a directory
    b.ne 7f
    CSTR x0, "versions"
    CSTR x1, ""
    CSTR x2, ".jar"
    bl Lscan
    cbnz w0, 9f
    CSTR x0, "libraries/com/mojang/minecraft"
    CSTR x1, "minecraft-"
    CSTR x2, "-client.jar"
    bl Lscan
    cbnz w0, 9f
    ADR x9, as_damaged
    ldr w9, [x9]
    cmp w9, #0
    mov w20, #AE_DAMAGED
    mov w9, #AE_VERSION
    csel w20, w20, w9, ne
    b 8f
7:  mov w20, #AE_FOLDER
    b 8f
9:  mov w20, #0
8:  ADR x9, as_error
    str w20, [x9]
    mov w0, w20
    LEAVE

; Lscan(x0 folder, x1 prefix, x2 suffix) -> 1 once a file prefix...suffix in a subfolder of folder
; is the jar. Goes on after unsuitable files.
.set S_OUTER, 16
.set S_INNER, S_OUTER+PATH_CAP
.set S_FILE, S_INNER+PATH_CAP
Lscan:
    ENTER S_FILE+PATH_CAP
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov w28, #0                     ; found
    ADR x19, as_dir
    JOIN S_OUTER, x19, x20, 9f
    mov x0, x21
    bl _strlen
    mov x25, x0
    mov x0, x22
    bl _strlen
    mov x26, x0
    add x0, sp, #S_OUTER
    bl _opendir
    mov x23, x0
    cbz x0, 9f
1:  mov x0, x23
    bl _readdir
    cbz x0, 8f
    add x20, x0, #D_NAME
    ldrb w9, [x20]
    cmp w9, #'.'
    b.eq 1b
    add x19, sp, #S_OUTER
    JOIN S_INNER, x19, x20, 1b
    add x0, sp, #S_INNER            ; fails for anything but a folder
    bl _opendir
    mov x24, x0
    cbz x0, 1b
2:  mov x0, x24
    bl _readdir
    cbz x0, 7f
    add x20, x0, #D_NAME
    ldrb w9, [x20]
    cmp w9, #'.'
    b.eq 2b
    mov x0, x20
    bl _strlen
    add x9, x25, x26
    cmp x0, x9
    b.lo 2b
    add x27, x20, x0
    sub x27, x27, x26
    mov x0, x20
    mov x1, x21
    mov x2, x25
    bl _strncmp
    cbnz w0, 2b
    mov x0, x27
    mov x1, x22
    bl _strcmp
    cbnz w0, 2b
    add x19, sp, #S_INNER
    JOIN S_FILE, x19, x20, 2b
    add x0, sp, #S_FILE
    mov x1, x20
    bl Lcandidate
    mov w28, w0
    cbz w0, 2b
7:  mov x0, x24
    bl _closedir
    cbz w28, 1b
8:  mov x0, x23
    bl _closedir
9:  mov w0, w28
    LEAVE

; Lcandidate(x0 path, x1 file name) -> 1 if this is the official jar, which is then mapped
Lcandidate:
    ENTER 32+ST_SIZE
    mov x19, x0
    mov x20, x1
    add x1, sp, #32
    bl _stat
    cbnz w0, 8f
    ldrh w9, [sp, #32+ST_MODE]
    and w9, w9, #0xf000
    cmp w9, #0x8000                 ; a regular file
    b.ne 8f
    ldr x9, [sp, #32+ST_FSIZE]
    MOV32 w21, JAR_SIZE
    cmp x9, x21
    b.eq 1f
    mov x0, x20                     ; another version, or a broken download of this one
    CSTR x1, "26.4.1.jar"
    bl _strcmp
    cbz w0, 7f
    b 8f
1:  mov x0, x19
    MOV32 w1, 0x1000000             ; O_RDONLY|O_CLOEXEC
    str xzr, [sp]
    bl _open
    tbnz w0, #31, 7f
    mov w22, w0
    mov x0, #0
    mov x1, x21
    mov w2, #1                      ; PROT_READ
    mov w3, #2                      ; MAP_PRIVATE
    mov w4, w22
    mov x5, #0
    bl _mmap
    mov x23, x0
    mov w0, w22
    bl _close
    cmn x23, #1
    b.eq 7f
    mov x0, x23
    mov w1, w21
    mov x2, sp
    bl _CC_SHA1
    mov x0, sp
    ADR x1, jar_sha1
    mov x2, #20
    bl _memcmp
    cbnz w0, 6f
    ADR x9, as_map
    str x23, [x9]
    ADR x9, as_len
    str x21, [x9]
    ADR x0, as_jar
    mov x1, x19
    mov x2, #PATH_CAP
    bl _strlcpy
    mov w0, #1
    b 9f
6:  mov x0, x23
    mov x1, x21
    bl _munmap
7:  ADR x9, as_damaged
    mov w10, #1
    str w10, [x9]
8:  mov w0, #0
9:  LEAVE

; _assets_close(): gives the jar back. Pictures already copied stay valid.
FN _assets_close
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, as_jar
    strb wzr, [x9]
    ADR x9, as_map
    ldr x0, [x9]
    str xzr, [x9]
    ADR x9, as_len
    ldr x1, [x9]
    str xzr, [x9]
    cbz x0, 1f
    bl _munmap
1:  ldp x29, x30, [sp], #16
    ret

; _assets_error() -> what the player should do about the last _assets_open, "" when it worked
FN _assets_error
    ADR x9, as_error
    ldr w9, [x9]
    CSTR x0, ""
    cmp w9, #AE_FOLDER
    b.ne 1f
    CSTR x0, "No Minecraft folder was found on this Mac. Install Minecraft: Java Edition, open the Minecraft Launcher and start version 26.4.1 once."
1:  cmp w9, #AE_VERSION
    b.ne 2f
    CSTR x0, "Minecraft 26.4.1 is not installed. In the Minecraft Launcher, add an installation with version 26.4.1 and start it once. Then open this game again."
2:  cmp w9, #AE_DAMAGED
    b.ne 3f
    CSTR x0, "The Minecraft 26.4.1 file is damaged or cannot be read. In the Minecraft Launcher, start version 26.4.1 again to repair it. Then open this game again."
3:  ret

; _assets_dir() -> the Minecraft folder that was searched
FN _assets_dir
    ADR x0, as_dir
    ret

FN _assets_jar
    ADR x0, as_jar
    ret

; ---------------------------------------------------------------- zip

; _assets_read(cstr entry, u64 *size) -> malloc'd bytes with a NUL after them, or NULL. MT.
; Asks _assets_over instead when resource packs are active (respack.s); it is 0 otherwise.
.globl _assets_over
.zerofill __DATA,__bss,_assets_over,8,3
FN _assets_read
    ADR x9, _assets_over
    ldr x9, [x9]
    cbz x9, _assets_read_jar
    br x9
; _assets_read_jar: the same, always the player's own jar
FN _assets_read_jar
    mov x3, x1
    mov x2, x0
    ADR x9, as_map
    ldr x0, [x9]
    ADR x9, as_len
    ldr x1, [x9]
    b _zip_read

; Lzip_end(x0 base, x1 len) -> x0 start and x1 end of the central directory, w2 entries. x0 = -1 if
; there is no sound end record. Leaf.
Lzip_end:
    cmp x1, #22
    b.lo 9f
    sub x3, x1, #22
    mov w4, #0xffff                 ; longest comment
    subs x4, x3, x4
    csel x4, x4, xzr, hs
    MOV32 w5, 0x06054b50
1:  ldr w6, [x0, x3]
    cmp w6, w5
    b.eq 3f
2:  cmp x3, x4
    b.eq 9f
    sub x3, x3, #1
    b 1b
3:  add x7, x0, x3                  ; the comment must reach exactly to the end of the file
    ldrh w6, [x7, #20]
    add x6, x6, x3
    add x6, x6, #22
    cmp x6, x1
    b.ne 2b
    ldr w6, [x7, #4]                ; one disk only
    cbnz w6, 9f
    ldrh w6, [x7, #8]
    ldrh w2, [x7, #10]
    cmp w6, w2
    b.ne 9f
    ldr w6, [x7, #12]
    ldr w5, [x7, #16]
    add x1, x5, x6
    cmp x1, x3
    b.hi 9f
    mov x0, x5
    ret
9:  mov x0, #-1
    ret

; _zip_read(base or NULL, len, cstr entry, u64 *size or NULL) -> malloc'd bytes with a NUL after
; them, or NULL when absent or damaged. MT.
.set R_CRC, Z_SIZE
FN _zip_read
    ENTER Z_SIZE+16
    mov x19, x0
    mov x20, x3
    mov x21, x2
    cbz x3, 1f
    str xzr, [x3]
1:  cbz x0, 9f
    bl Lzip_end
    tbnz x0, #63, 9f
    mov x22, x0                     ; also the end of the file data
    mov x23, x0
    mov x24, x1
    mov w25, w2
    mov x0, x21
    bl _strlen
    mov x26, x0
    MOV32 w8, 0x02014b50
    ; Walk the directory. Names are compared from their ends, where they differ soonest.
2:  cbz w25, 9f
    sub w25, w25, #1
    add x9, x23, #46
    cmp x9, x24
    b.hi 9f
    add x10, x19, x23
    ldr w11, [x10]
    cmp w11, w8
    b.ne 9f
    ldrh w12, [x10, #28]
    ldrh w13, [x10, #30]
    ldrh w14, [x10, #32]
    add x9, x9, x12
    add x9, x9, x13
    add x9, x9, x14
    cmp x9, x24
    b.hi 9f
    mov x23, x9
    cmp x12, x26
    b.ne 2b
    add x13, x10, #46
3:  cbz x12, 4f
    sub x12, x12, #1
    ldrb w14, [x13, x12]
    ldrb w15, [x21, x12]
    cmp w14, w15
    b.eq 3b
    b 2b
4:  ldrh w11, [x10, #8]
    tbnz w11, #0, 9f                ; encrypted
    ldrh w28, [x10, #10]            ; method
    ldr w9, [x10, #16]
    str w9, [sp, #R_CRC]
    ldr w25, [x10, #20]             ; packed size
    ldr w26, [x10, #24]             ; size
    ldur w23, [x10, #42]            ; local header
    mov w9, #MAX_ENTRY
    cmp w26, w9
    b.hi 9f
    mov w9, #MAX_RATIO
    umull x9, w25, w9
    cmp x26, x9                     ; a lie, or empty with nothing packed
    b.hi 9f
    ; The local header repeats the sizes, often as 0. Only its own length matters.
    add x9, x23, #30
    cmp x9, x22
    b.hi 9f
    add x10, x19, x23
    ldr w11, [x10]
    MOV32 w12, 0x04034b50
    cmp w11, w12
    b.ne 9f
    ldrh w11, [x10, #26]
    ldrh w12, [x10, #28]
    add x9, x9, x11
    add x9, x9, x12
    add x10, x9, x25
    cmp x10, x22
    b.hi 9f
    add x24, x19, x9
    add x0, x26, #1
    bl _malloc
    cbz x0, 9f
    mov x21, x0
    strb wzr, [x21, x26]
    cbz w28, 5f
    cmp w28, #8
    b.ne 8f
    ; Deflate: the stream must end exactly at the announced size
    movi v0.2d, #0
.irp i, 0, 32, 64
    stp q0, q0, [sp, #\i]
.endr
    str q0, [sp, #96]
    str x24, [sp, #Z_IN]
    str w25, [sp, #Z_NIN]
    str x21, [sp, #Z_OUT]
    str w26, [sp, #Z_NOUT]
    mov x0, sp
    mov w1, #-15                    ; no zlib header
    CSTR x2, "1.2.12"
    mov w3, #Z_SIZE
    bl _inflateInit2_
    cbnz w0, 8f
    mov x0, sp
    mov w1, #4                      ; Z_FINISH
    bl _inflate
    mov w27, w0
    mov x0, sp
    bl _inflateEnd
    cmp w27, #1                     ; Z_STREAM_END
    b.ne 8f
    ldr x9, [sp, #Z_TOTAL]
    cmp x9, x26
    b.ne 8f
    b 6f
5:  cmp w25, w26                    ; stored
    b.ne 8f
    mov x0, x21
    mov x1, x24
    mov x2, x26
    bl _memcpy
6:  mov x0, #0
    mov x1, x21
    mov w2, w26
    bl _crc32
    ldr w9, [sp, #R_CRC]
    cmp w0, w9
    b.ne 8f
    cbz x20, 7f
    str x26, [x20]
7:  mov x0, x21
    b 10f
8:  mov x0, x21
    bl _free
9:  mov x0, #0
10: LEAVE

; ---------------------------------------------------------------- png

.set P_KEY, Z_SIZE                  ; 3 u32: the transparent gray or RGB sample values, or -1
.set P_OUTW, P_KEY+16               ; where the caller wants width and height
.set P_SEEN, P_OUTW+16              ; PS_* bits
.set P_CHAN, P_SEEN+4               ; samples per pixel, then bytes per row with the filter byte
.set P_PAL, P_CHAN+12               ; 256 RGBA colors
.set P_LAX, P_PAL+1024               ; resource packs are on: as forgiving as the game's own reader
.set P_LACE, P_LAX+4                ; interlaced
.set P_PW, P_LAX+8                  ; columns and rows of the pass
.set P_X0, P_LAX+16                 ; its first column and row, and the steps
.set P_MAP, P_LAX+32                ; the pixels get pages of their own
.set P_RAW, P_LAX+40                ; bytes of the raw rows' own pages, or 0: they are malloc's
.set P_LOCALS, P_LAX+48
.set PS_PLTE, 1
.set PS_IDAT, 2
.set PS_AFTER, 4                    ; another chunk followed the IDATs
.set PS_DONE, 8                     ; the zlib stream ended, its checksum was right
.if P_LOCALS & 15
.error "png locals are not aligned"
.endif

.section __TEXT,__const
.p2align 2
; By color type 0..6: allowed depths as bits, and samples per pixel
png_depths:   .long 0x10116, 0, 0x10100, 0x116, 0x10100, 0, 0x10100
png_channels: .byte 1, 0, 3, 1, 2, 0, 4
; The seven passes of an interlaced picture, then the only one of the others: first column and row, steps
png_passes: .byte 0,0,8,8, 4,0,8,8, 0,4,4,8, 2,0,4,4, 0,2,2,4, 1,0,2,2, 0,1,1,2, 0,0,1,1
.text

; Lpass(w0 pass 0..7) -> w1 first column, w2 first row, w3 and w4 steps, w5 columns, w6 rows, w7 bytes of a row with the
; filter byte, 0 when the pass has no pixels. w22 and w23 the picture's size, w24 depth, w27 samples a pixel
Lpass:
    ADR x8, png_passes
    add x8, x8, w0, uxtw #2
    ldrb w1, [x8]
    ldrb w2, [x8, #1]
    ldrb w3, [x8, #2]
    ldrb w4, [x8, #3]
    mov w7, #0
    subs w5, w22, w1
    b.ls 1f
    subs w6, w23, w2
    b.ls 1f
    add w5, w5, w3
    sub w5, w5, #1
    udiv w5, w5, w3
    add w6, w6, w4
    sub w6, w6, #1
    udiv w6, w6, w4
    mul w7, w27, w24
    mul w7, w7, w5
    add w7, w7, #7
    lsr w7, w7, #3
    add w7, w7, #1
1:  ret

; Next sample of a row. x9 row, x15 sample number (counted up), w24 depth -> \r. Clobbers w1, w2.
Lsample:
    cmp w24, #8
    b.eq 1f
    b.hi 2f
    mul w1, w15, w24                ; packed from the high bits down
    lsr w2, w1, #3
    ldrb w0, [x9, w2, uxtw]
    and w1, w1, #7
    add w1, w1, w24
    mov w2, #8
    sub w1, w2, w1
    lsr w0, w0, w1
    mov w2, #-1
    lsl w2, w2, w24
    bic w0, w0, w2
    add x15, x15, #1
    ret
1:  ldrb w0, [x9, x15]
    add x15, x15, #1
    ret
2:  ldrh w0, [x9, x15, lsl #1]
    rev16 w0, w0
    add x15, x15, #1
    ret

; _png_decode(const u8 *data, len, u32 *w, u32 *h) -> malloc'd RGBA8, or NULL. Every color type and
; depth, interlaced or not. 16-bit samples keep their high byte. Checks all checksums; while resource packs are on
; wrong ones do not matter and pictures may be larger, as in the game. MT.
; _png_decode_map(the same) -> the same, but in pages of their own: the caller gives them back with munmap(pixels, w * h * 4).
; For large pictures that are soon let go: malloc keeps what is freed, and it stays the game's memory for good.
FN _png_decode_map
    mov w4, #1
    b Lpng_go
FN _png_decode
    mov w4, #0
Lpng_go:
    ENTER P_LOCALS
    str w4, [sp, #P_MAP]
    mov x19, x0
    mov x20, x1
    stp x2, x3, [sp, #P_OUTW]
    str wzr, [x2]
    str wzr, [x3]
    str wzr, [sp, #P_SEEN]
    ADR x9, _assets_over
    ldr x9, [x9]
    cmp x9, #0
    cset w9, ne
    str w9, [sp, #P_LAX]
    mov x26, #0                     ; raw rows. Also says that zlib is set up
    cmp x20, #8
    b.lo Lpng_bad
    ldr x9, [x19]
    MOV64 x10, 0x0a1a0a0d474e5089
    cmp x9, x10
    b.ne Lpng_bad
    mov x21, #8

    ; One chunk: x27 its data, w28 length
Lchunk:
    sub x9, x20, x21
    subs x9, x9, #12
    b.lo Lpng_bad
    add x27, x19, x21
    ldr w28, [x27]
    rev w28, w28
    cmp x28, x9
    b.hi Lpng_bad
    add x21, x21, x28
    add x21, x21, #12
    ldr w9, [sp, #P_LAX]
    cbnz w9, 1f
    mov x0, #0
    add x1, x27, #4
    add w2, w28, #4
    bl _crc32
    add x9, x27, #8
    ldr w9, [x9, x28]
    rev w9, w9
    cmp w0, w9
    b.ne Lpng_bad
1:  add x27, x27, #8
    ldur w9, [x27, #-4]
    ldr w11, [sp, #P_SEEN]
    MOV32 w10, 0x52444849           ; IHDR: first and only once
    cmp w9, w10
    b.eq Lihdr
    cbz x26, Lpng_bad
    MOV32 w10, 0x54414449           ; IDAT
    cmp w9, w10
    b.eq Lidat
    tbz w11, #1, 1f                 ; the IDATs must be in one run
    orr w11, w11, #PS_AFTER
    str w11, [sp, #P_SEEN]
1:  MOV32 w10, 0x45544c50           ; PLTE
    cmp w9, w10
    b.eq Lplte
    MOV32 w10, 0x534e5274           ; tRNS
    cmp w9, w10
    b.eq Ltrns
    MOV32 w10, 0x444e4549           ; IEND
    cmp w9, w10
    b.eq Liend
    tbz w9, #5, Lpng_bad            ; an unknown chunk we may not skip
    b Lchunk

Lihdr:
    cbnz x26, Lpng_bad
    cmp w28, #13
    b.ne Lpng_bad
    ldp w22, w23, [x27]
    rev w22, w22
    rev w23, w23
    ldr w10, [sp, #P_LAX]
    cmp w10, #0
    mov w10, #MAX_SIDE
    mov w11, #MAX_LAX
    csel w10, w10, w11, eq
    sub w9, w22, #1
    cmp w9, w10
    b.hs Lpng_bad
    sub w9, w23, #1
    cmp w9, w10
    b.hs Lpng_bad
    umull x9, w22, w23
    MOV32 w10, MAX_TEXELS
    cmp x9, x10
    b.hi Lpng_bad
    ldrb w24, [x27, #8]             ; depth
    ldrb w25, [x27, #9]             ; color type
    ldrh w9, [x27, #10]             ; compression and filter method
    ldrb w10, [x27, #12]            ; interlacing
    cbnz w9, Lpng_bad
    cmp w10, #1
    b.hi Lpng_bad
    str w10, [sp, #P_LACE]
    cmp w25, #6
    b.hi Lpng_bad
    cmp w24, #16
    b.hi Lpng_bad
    ADR x9, png_depths
    ldr w9, [x9, w25, uxtw #2]
    lsr w9, w9, w24
    tbz w9, #0, Lpng_bad
    ADR x9, png_channels
    ldrb w9, [x9, w25, uxtw]
    str w9, [sp, #P_CHAN]
    mul w9, w9, w24                 ; bits per pixel
    mul w9, w9, w22
    add w9, w9, #7
    lsr w9, w9, #3
    add w9, w9, #1                  ; a row with its filter byte
    str w9, [sp, #P_CHAN+4]
    umull x10, w9, w23
    ldr w0, [sp, #P_LACE]
    cbz w0, 2f
    ldr w27, [sp, #P_CHAN]          ; the passes one after another; w27 is read no more here
    mov x10, #0
    mov w0, #0
1:  bl Lpass
    cbz w7, 11f
    umaddl x10, w7, w6, x10
11: add w0, w0, #1
    cmp w0, #7
    b.lo 1b
    ldr w9, [sp, #P_CHAN+4]
2:  mov w11, #MAX_RATIO
    mul x11, x20, x11
    cmp x10, x11
    b.hi Lpng_bad                   ; more than this file could hold
    movi v0.2d, #0
.irp i, 0, 32, 64
    stp q0, q0, [sp, #\i]
.endr
    str q0, [sp, #96]
    str w10, [sp, #Z_NOUT]
    add x0, x10, x9                 ; one zero row above, for the filters
    cmp x0, #256, lsl #12
    csel x9, x0, xzr, hs
    str x9, [sp, #P_RAW]            ; 1 MB and more: pages of their own
    b.hs 3f
    bl _malloc
    b 4f
3:  bl Lpages
4:  cbz x0, Lpng_bad
    mov x26, x0
    ldr w1, [sp, #P_CHAN+4]
    add x9, x26, x1
    str x9, [sp, #Z_OUT]
    bl _bzero
    mov x0, sp
    mov w1, #15
    CSTR x2, "1.2.12"
    mov w3, #Z_SIZE
    bl _inflateInit2_
    cbz w0, 1f
    bl Lraw_free                    ; not set up, so nothing to end
    mov x26, #0
    b Lpng_bad
1:  mov w9, #0xff000000             ; colors the palette lacks are black
    dup v0.4s, w9
    add x9, sp, #P_PAL
    mov w10, #32
2:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 2b
    movi v0.2d, #0xffffffffffffffff
    str q0, [sp, #P_KEY]
    b Lchunk

Lplte:
    tst w11, #(PS_PLTE|PS_IDAT)
    b.ne Lpng_bad
    orr w11, w11, #PS_PLTE
    str w11, [sp, #P_SEEN]
    cbz w28, Lpng_bad
    cmp w28, #768
    b.hi Lpng_bad
    mov w9, #3
    udiv w10, w28, w9
    msub w9, w10, w9, w28
    cbnz w9, Lpng_bad
    tbz w25, #0, Lchunk             ; only a hint for RGB
    add x9, sp, #P_PAL
1:  ldrb w12, [x27]
    ldrb w13, [x27, #1]
    ldrb w14, [x27, #2]
    add x27, x27, #3
    orr w12, w12, w13, lsl #8
    orr w12, w12, w14, lsl #16
    orr w12, w12, #0xff000000
    str w12, [x9], #4
    subs w10, w10, #1
    b.ne 1b
    b Lchunk

Ltrns:
    tst w11, #PS_IDAT
    b.ne Lpng_bad
    tbnz w25, #2, Lchunk            ; types with an alpha channel ignore it
    tbnz w25, #0, 2f
    mov w9, #1                      ; one key, or three for RGB
    mov w10, #3
    cmp w25, #0
    csel w9, w9, w10, eq
    cmp w28, w9, lsl #1
    b.ne Lpng_bad
    mov w12, #1                     ; keys are in the image's own depth
    lsl w12, w12, w24
    sub w12, w12, #1
    add x13, sp, #P_KEY
1:  ldrh w10, [x27], #2
    rev16 w10, w10
    and w10, w10, w12
    str w10, [x13], #4
    subs w9, w9, #1
    b.ne 1b
    b Lchunk
2:  tbz w11, #0, Lpng_bad           ; palette alphas need the palette
    cmp w28, #256
    b.hi Lpng_bad
    add x9, sp, #P_PAL+3
    mov w10, #0
3:  cmp w10, w28
    b.hs Lchunk
    ldrb w12, [x27, w10, uxtw]
    strb w12, [x9], #4
    add w10, w10, #1
    b 3b

Lidat:
    tbnz w11, #2, Lpng_bad
    cmp w25, #3
    ccmp w11, #0, #0, eq
    b.eq Lpng_bad                   ; a palette image without palette
    orr w11, w11, #PS_IDAT
    str w11, [sp, #P_SEEN]
    tbnz w11, #3, Lchunk            ; nothing more is expected
    cbz w28, Lchunk
    str x27, [sp, #Z_IN]
    str w28, [sp, #Z_NIN]
    mov x0, sp
    mov w1, #0
    bl _inflate
    cmp w0, #1
    b.eq 2f
    cbz w0, Lchunk
    cmn w0, #5                      ; Z_BUF_ERROR: wants more input or has too much output
    b.eq Lchunk
    cmn w0, #3                      ; Z_DATA_ERROR with everything there: only the checksum is wrong
    b.ne Lpng_bad
    ldr w9, [sp, #P_LAX]
    cbz w9, Lpng_bad
    ldr w9, [sp, #Z_NOUT]
    cbnz w9, Lpng_bad
2:  ldr w11, [sp, #P_SEEN]
    orr w11, w11, #PS_DONE
    str w11, [sp, #P_SEEN]
    b Lchunk

    ; All chunks read. Undo the row filters in place.
Liend:
    ldr w9, [sp, #P_SEEN]
    tbz w9, #3, Lpng_bad
    ldr w9, [sp, #Z_NOUT]
    cbnz w9, Lpng_bad
    umull x0, w22, w23
    lsl x0, x0, #2
    ldr w9, [sp, #P_MAP]
    cbnz w9, 1f
    bl _malloc
    b 2f
1:  bl Lpages
2:  cbz x0, Lpng_bad
    mov x28, x0
    ldr w27, [sp, #P_CHAN]
    ldr w9, [sp, #P_CHAN+4]
    add x19, x26, x9                ; the rows; what is before them is a row of zeros
    ldr w9, [sp, #P_LACE]
    cmp w9, #0
    mov w20, #7
    csel w20, w20, wzr, eq
    cinc w21, w20, eq               ; the pass after the last
    mov w9, #7
    csel w21, w21, w9, eq

Lpng_pass:
    mov w0, w20
    bl Lpass
    cbz w7, Lpng_next
    add x9, sp, #P_PW
    stp w5, w6, [x9]
    stp w1, w2, [x9, #8]            ; P_X0
    stp w3, w4, [x9, #16]
    mov w11, w7
    mul w8, w27, w24
    lsr w8, w8, #3
    cmp w8, #1
    csinc w8, w8, wzr, hs           ; bytes from a pixel to its left neighbour, at least 1
    sub x12, x11, #1                ; bytes per row
    add x9, x19, #1                 ; row
    add x10, x26, #1                ; row above
    mov w13, w6
Lrow:
    ldurb w0, [x9, #-1]
    cmp w0, #4
    b.hi Lpng_bad2
    mov x14, #0
    cbz w0, 8f
    cmp w0, #2
    b.eq 3f
    b.hi 4f
    mov x14, x8                     ; 1: left
    b 2f
1:  ldrb w1, [x9, x14]
    sub x2, x14, x8
    ldrb w2, [x9, x2]
    add w1, w1, w2
    strb w1, [x9, x14]
    add x14, x14, #1
2:  cmp x14, x12
    b.lo 1b
    b 8f
3:  ldrb w1, [x9, x14]              ; 2: above
    ldrb w2, [x10, x14]
    add w1, w1, w2
    strb w1, [x9, x14]
    add x14, x14, #1
    cmp x14, x12
    b.lo 3b
    b 8f
4:  mov w3, #0                      ; 3: average, 4: Paeth. w3 left, w4 above, w5 above left
    mov w5, #0
    ldrb w4, [x10, x14]
    cmp x14, x8
    b.lo 5f
    sub x2, x14, x8
    ldrb w3, [x9, x2]
    ldrb w5, [x10, x2]
5:  cmp w0, #4
    b.eq 6f
    add w2, w3, w4
    lsr w2, w2, #1
    b 7f
6:  sub w6, w4, w5                  ; distances of left + above - corner to each of the three
    sub w7, w3, w5
    add w15, w6, w7
    cmp w6, #0
    cneg w6, w6, mi
    cmp w7, #0
    cneg w7, w7, mi
    cmp w15, #0
    cneg w15, w15, mi
    cmp w7, w15
    csel w2, w4, w5, ls             ; above or corner
    cmp w6, w7
    ccmp w6, w15, #2, ls            ; left wins ties
    csel w2, w3, w2, ls
7:  ldrb w1, [x9, x14]
    add w1, w1, w2
    strb w1, [x9, x14]
    add x14, x14, #1
    cmp x14, x12
    b.lo 4b
8:  mov x10, x9
    add x9, x9, x11
    subs w13, w13, #1
    b.ne Lrow

    ; To RGBA
    add x9, x19, #1
    ldp w5, w6, [sp, #P_KEY]
    ldr w7, [sp, #P_KEY+8]
    mov w3, #1                      ; gray levels times w3 span 0..255
    cmp w24, #8
    b.hs 1f
    lsl w4, w3, w24
    sub w4, w4, #1
    mov w3, #255
    udiv w3, w3, w4
1:  lsr w4, w24, #4
    lsl w4, w4, #3                  ; 16 bits lose their low byte
    mov w10, #0
Lout_row:
    mov x15, #0
    add x13, sp, #P_X0
    ldp w0, w1, [x13]
    ldr w2, [x13, #12]
    madd w1, w10, w2, w1
    umaddl x1, w1, w22, x0          ; w0 was written alone, so x0 is it too
    add x13, x28, x1, lsl #2
    ldr w12, [sp, #P_PW]
Lout_pixel:
    bl Lsample
    tbnz w25, #0, 4f                ; palette
    tbnz w25, #1, 2f                ; RGB, RGBA
    ; Gray
    cmp w0, w5
    csetm w14, ne
    mul w0, w0, w3
    lsr w0, w0, w4
    orr w16, w0, w0, lsl #8
    orr w16, w16, w0, lsl #16
    b 3f
2:  mov w16, w0
    bl Lsample
    mov w17, w0
    bl Lsample
    cmp w16, w5
    ccmp w17, w6, #0, eq
    ccmp w0, w7, #0, eq
    csetm w14, ne
    lsr w16, w16, w4
    lsr w17, w17, w4
    lsr w0, w0, w4
    orr w16, w16, w17, lsl #8
    orr w16, w16, w0, lsl #16
3:  tbz w25, #2, 5f
    bl Lsample                      ; an alpha channel replaces the key
    lsr w14, w0, w4
5:  orr w16, w16, w14, lsl #24
    b 6f
4:  add x16, sp, #P_PAL
    ldr w16, [x16, w0, uxtw #2]
6:  str w16, [x13]
    ldr w16, [sp, #P_X0+8]
    add x13, x13, w16, uxtw #2
    subs w12, w12, #1
    b.ne Lout_pixel
    add x9, x9, x11
    add w10, w10, #1
    ldr w12, [sp, #P_PW+4]
    cmp w10, w12
    b.lo Lout_row
    sub x19, x9, #1                 ; the next pass
Lpng_next:
    add w20, w20, #1
    cmp w20, w21
    b.lo Lpng_pass
    ldp x9, x10, [sp, #P_OUTW]
    str w22, [x9]
    str w23, [x10]
    b 1f

Lpng_bad2:
    mov x0, x28
    ldr w9, [sp, #P_MAP]
    cbnz w9, 3f
    bl _free
    b Lpng_bad
3:  umull x1, w22, w23
    lsl x1, x1, #2
    bl _munmap
Lpng_bad:
    mov x28, #0
1:  cbz x26, 2f
    mov x0, sp
    bl _inflateEnd
    bl Lraw_free
2:  mov x0, x28
    LEAVE

; Lpages(x0 bytes) -> x0 pages of zeros, 0 without memory
Lpages:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    mov x0, #0
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                 ; MAP_PRIVATE | MAP_ANON
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    csel x0, xzr, x0, eq
    ldp x29, x30, [sp], #16
    ret

; Lraw_free(): x26, as P_RAW of the caller's frame says
Lraw_free:
    ldr x1, [sp, #P_RAW]
    mov x0, x26
    cbz x1, 1f
    b _munmap
1:  b _free

; ---------------------------------------------------------------- tiles

; What makes up a tile: a box of a picture, scaled to a box of the tile with nearest neighbour.
; Steps for one tile follow each other. Paths are below textures/, without .png.
.set TF_TINT, 1         ; multiply by the grass color
.set TF_OVER, 2         ; only the visible pixels, over the step before
.set TF_TURN, 4         ; swap x and y of the source
.set TF_HEART, 8        ; 9x9 at twice the size, the outermost row and column at half of it
.set TF_SKY, 16         ; sun and moon, see Lsky
.set TF_FAINT, 32       ; alpha 1 becomes 0
.set STEP, 24

.macro TILE tile, path, flags=0, sx=0, sy=0, sw=16, sh=16, dx=0, dy=0, dw=16, dh=16
    .section __TEXT,__cstring,cstring_literals
Lpath\@: .asciz "\path"
    .section __DATA,__const
    .byte \tile, \flags, \sx, \sy, \sw, \sh, \dx, \dy, \dw, \dh, 0, 0, 0, 0, 0, 0
    .quad Lpath\@
.endm

.section __DATA,__const
.p2align 3
steps:
    TILE T_STONE, "block/stone"
    TILE T_DIRT, "block/dirt"
    TILE T_GRASS_TOP, "block/grass_block_top"
    ; Neither the shader nor the HUD tints the sides of a grass block, so their green goes in here
    TILE T_GRASS_SIDE, "block/grass_block_side"
    TILE T_GRASS_SIDE, "block/grass_block_side_overlay", TF_TINT|TF_OVER
    TILE T_COBBLESTONE, "block/cobblestone"
    TILE T_OAK_PLANKS, "block/oak_planks"
    TILE T_BEDROCK, "block/bedrock"
    TILE T_WATER, "block/water_still"
    TILE T_SAND, "block/sand"
    TILE T_GRAVEL, "block/gravel"
    TILE T_OAK_LOG_SIDE, "block/oak_log"
    TILE T_OAK_LOG_TOP, "block/oak_log_top"
    TILE T_OAK_LEAVES, "block/oak_leaves"
    TILE T_GLASS, "block/glass"
    TILE T_COAL_ORE, "block/coal_ore"
    TILE T_IRON_ORE, "block/iron_ore"
    TILE T_GOLD_ORE, "block/gold_ore"
    TILE T_DIAMOND_ORE, "block/diamond_ore"
    TILE T_REDSTONE_ORE, "block/redstone_ore"
    TILE T_LAPIS_ORE, "block/lapis_ore"
    TILE T_SANDSTONE_SIDE, "block/sandstone"
    TILE T_SANDSTONE_TOP, "block/sandstone_top"
    TILE T_SANDSTONE_BOTTOM, "block/sandstone_bottom"
    TILE T_SNOW, "block/snow"
    TILE T_ICE, "block/ice"
    TILE T_CLAY, "block/clay"
    TILE T_DEEPSLATE_SIDE, "block/deepslate"
    TILE T_DEEPSLATE_TOP, "block/deepslate_top"
    TILE T_LAVA, "block/lava_still"
    TILE T_BRICKS, "block/bricks"
    TILE T_STONE_BRICKS, "block/stone_bricks"
    TILE T_TORCH, "block/torch"
    TILE T_SHORT_GRASS, "block/short_grass"
    TILE T_DANDELION, "block/dandelion"
    TILE T_POPPY, "block/poppy"
    TILE T_CACTUS_SIDE, "block/cactus_side"
    TILE T_CACTUS_TOP, "block/cactus_top"
    TILE T_CACTUS_BOTTOM, "block/cactus_bottom"
    TILE T_SLAB_SIDE, "block/oak_planks"    ; slabs show its lower half
    TILE T_GLOWSTONE, "block/glowstone"
    TILE T_CRAFTING_TOP, "block/crafting_table_top"
    TILE T_CRAFTING_SIDE, "block/crafting_table_side"
    TILE T_CRAFTING_FRONT, "block/crafting_table_front"
    TILE T_WHITE_WOOL, "block/white_wool"
    TILE T_RED_WOOL, "block/red_wool"
    TILE T_BLUE_WOOL, "block/blue_wool"
    TILE T_GREEN_WOOL, "block/green_wool"
    TILE T_YELLOW_WOOL, "block/yellow_wool"
    TILE T_BIRCH_LOG_SIDE, "block/birch_log"
    TILE T_BIRCH_LOG_TOP, "block/birch_log_top"
    TILE T_BIRCH_LEAVES, "block/birch_leaves"
    TILE T_SPRUCE_LOG_SIDE, "block/spruce_log"
    TILE T_SPRUCE_LOG_TOP, "block/spruce_log_top"
    TILE T_SPRUCE_LEAVES, "block/spruce_leaves"
    TILE T_SNOWY_GRASS_SIDE, "block/grass_block_snow"
    TILE T_OBSIDIAN, "block/obsidian"
    TILE T_BOOKSHELF, "block/bookshelf"
    TILE T_COPPER_ORE, "block/copper_ore"
    TILE T_PUMPKIN_SIDE, "block/pumpkin_side"
    TILE T_PUMPKIN_TOP, "block/pumpkin_top"
    TILE T_PUMPKIN_FACE, "block/carved_pumpkin"
    ; The game has two sets of cracks. These are meant for plain alpha blending, which is what we do.
.irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
    TILE T_BREAK_0+\n, "block/destroy_oit_stage_\n", TF_FAINT
.endr
    ; Bodies lie on their side in the entity pictures: turned, the front of the animal is at x 0
    ; and its belly at the bottom
    TILE T_PIG_SKIN, "entity/pig/pig_temperate", TF_TURN, 28, 16, 8, 16
    TILE T_PIG_FACE, "entity/pig/pig_temperate", 0, 8, 8, 8, 8
    TILE T_PIG_FACE, "entity/pig/pig_temperate", TF_OVER, 17, 17, 4, 3, 4, 8, 8, 6    ; the snout
    TILE T_SHEEP_WOOL, "entity/sheep/sheep_wool", TF_TURN, 28, 14, 6, 16
    TILE T_SHEEP_FACE, "entity/sheep/sheep", 0, 8, 8, 6, 6
    TILE T_HOOF, "entity/sheep/sheep", 0, 4, 24, 4, 8       ; the leg below the wool
    TILE T_SUN, "environment/celestial/sun", TF_SKY, 8, 8
    TILE T_MOON, "environment/celestial/moon/full_moon", TF_SKY, 8, 8
    TILE T_CLOUD, "environment/clouds", 0, 32, 16    ; any part with some of both: the shader draws its own
    TILE T_HEART, "gui/sprites/hud/heart/full", TF_HEART, 0, 0, 9, 9
    TILE T_HEART_EMPTY, "gui/sprites/hud/heart/container", TF_HEART, 0, 0, 9, 9
    .quad 255, 0, 0
.text

; Lpicture(x0 path, x1 u32 *w, x2 u32 *h) -> malloc'd RGBA or NULL
Lpicture:
    ENTER 256
    mov x20, x1
    mov x21, x2
    str x0, [sp]
    add x0, sp, #32
    mov x1, #224
    CSTR x2, "assets/minecraft/textures/%s.png"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _assets_read
    mov x19, x0
    cbz x0, 1f
    ldr x1, [sp, #16]
    mov x2, x20
    mov x3, x21
    bl _png_decode
    mov x22, x0
    mov x0, x19
    bl _free
    ADR x9, _assets_over
    ldr x9, [x9]
    cbz x9, 2f
    cbz x22, 2f
    ; A resource pack's picture may be larger: back to the size of the game's own, nearest texel
    add x0, sp, #32
    add x1, sp, #16
    bl _assets_read_jar
    cbz x0, 2f
    mov x19, x0
    ldr x1, [sp, #16]
    add x2, sp, #20
    add x3, sp, #24
    bl _png_decode
    mov x23, x0
    mov x0, x19
    bl _free
    cbz x23, 2f
    mov x0, x23
    bl _free
    ldr w23, [x20]                  ; its size
    ldr w24, [x21]
    ldp w25, w26, [sp, #20]         ; the game's
    cmp w23, w25
    ccmp w24, w26, #0, eq
    b.eq 2f
    umull x0, w25, w26
    lsl x0, x0, #2
    bl _rt_alloc
    mov w9, #0                      ; y
3:  mul w10, w9, w24
    udiv w10, w10, w26
    mul w10, w10, w23
    mov w11, #0                     ; x
4:  mul w12, w11, w23
    udiv w12, w12, w25
    add w12, w12, w10
    ldr w12, [x22, w12, uxtw #2]
    madd w13, w9, w25, w11
    str w12, [x0, w13, uxtw #2]
    add w11, w11, #1
    cmp w11, w25
    b.lo 4b
    add w9, w9, #1
    cmp w9, w26
    b.lo 3b
    str w25, [x20]
    str w26, [x21]
    mov x19, x0
    mov x0, x22
    bl _free
    mov x22, x19
2:  mov x0, x22
1:  LEAVE

; Lstep(x0 step, x1 tile) -> 1, or 0 if the picture is missing, damaged or too small
Lstep:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #16]
    mov x1, sp
    add x2, sp, #4
    bl Lpicture
    cbz x0, 9f
    mov x21, x0
    ldp w22, w23, [sp]
    ldrb w24, [x19, #1]             ; flags
    ldrb w25, [x19, #2]             ; source box
    ldrb w26, [x19, #3]
    ldrb w27, [x19, #4]
    ldrb w28, [x19, #5]
    mov w0, #0
    add w9, w25, w27
    cmp w9, w22
    b.hi 8f
    add w9, w26, w28
    cmp w9, w23
    b.hi 8f
    ldrb w6, [x19, #8]              ; size in the tile
    ldrb w7, [x19, #9]
    mov w2, #0                      ; y
1:  mov w1, #0                      ; x
2:  tbnz w24, #3, 3f
    tst w24, #TF_TURN
    csel w3, w1, w2, eq             ; tile position along the source's x and y, and the box size there
    csel w4, w2, w1, eq
    csel w8, w6, w7, eq
    csel w9, w7, w6, eq
    lsl w3, w3, #1                  ; the source texel under the middle of the tile's texel
    add w3, w3, #1
    mul w3, w3, w27
    lsl w8, w8, #1
    udiv w3, w3, w8
    lsl w4, w4, #1
    add w4, w4, #1
    mul w4, w4, w28
    lsl w9, w9, #1
    udiv w4, w4, w9
    b 4f
3:  add w3, w1, #1                  ; 0 1 1 2 2 ... 7 7 8, the same from both ends
    lsr w3, w3, #1
    add w4, w2, #1
    lsr w4, w4, #1
4:  add w3, w3, w25
    add w4, w4, w26
    madd w3, w4, w22, w3
    ldr w0, [x21, w3, uxtw #2]
    lsr w9, w0, #24
    tbz w24, #1, 5f
    cbz w9, 7f                      ; an overlay's clear pixel
5:  tbz w24, #5, 5f
    cmp w9, #1
    csel w0, wzr, w0, ls
5:  tbz w24, #0, 5f
    ADR x9, grass_color             ; rounded product, channel by channel
    mov w10, #0
    mov w11, #0
6:  lsr w12, w0, w11
    and w12, w12, #0xff
    ldrb w13, [x9], #1
    mov w14, #127
    madd w12, w12, w13, w14
    mov w14, #255
    udiv w12, w12, w14
    lsl w12, w12, w11
    orr w10, w10, w12
    add w11, w11, #8
    cmp w11, #24
    b.ne 6b
    and w0, w0, #0xff000000
    orr w0, w0, w10
5:  tbz w24, #4, 5f
    bl Lsky
5:  ldrb w9, [x19, #6]
    ldrb w10, [x19, #7]
    add w9, w9, w1
    add w10, w10, w2
    add w9, w9, w10, lsl #4
    str w0, [x20, w9, uxtw #2]
7:  add w1, w1, #1
    cmp w1, w6
    b.lo 2b
    add w2, w2, #1
    cmp w2, w7
    b.lo 1b
    mov w0, #1
8:  mov w19, w0
    mov x0, x21
    bl _free
    mov w0, w19
9:  LEAVE

; Lsky(w0 RGBA, w1 x, w2 y) -> w0. The game adds these pictures to the sky, black background and all.
; Our shader draws alpha 255 as it is and adds 0.6 * alpha * color for less. So the body in the middle
; 8x8 stays opaque and the glow becomes 5/3 as bright. It fades out over the 4 pixels around the
; body, because the tile ends long before the game's glow does. Keeps w1, w2, w6, w7.
Lsky:
    sub w9, w1, #4                  ; distance to the body
    cmp w9, #0
    mov w10, #4
    sub w10, w10, w1
    csel w9, w10, wzr, lt
    sub w10, w1, #11
    cmp w10, w9
    csel w9, w10, w9, gt
    mov w10, #4
    sub w10, w10, w2
    cmp w10, w9
    csel w9, w10, w9, gt
    sub w10, w2, #11
    cmp w10, w9
    csel w9, w10, w9, gt
    cbz w9, 2f
    mov w10, #255
    mov w11, #51
    msub w10, w9, w11, w10          ; alpha 204, 153, 102, 51
    lsl w10, w10, #24
    mov w11, #0
    mov w14, #3
    mov w15, #255
1:  lsr w12, w0, w11
    and w12, w12, #0xff
    add w12, w12, w12, lsl #2
    add w12, w12, #1
    udiv w12, w12, w14
    cmp w12, w15
    csel w12, w12, w15, lo
    lsl w12, w12, w11
    orr w10, w10, w12
    add w11, w11, #8
    cmp w11, #24
    b.ne 1b
    mov w0, w10
2:  ret

.section __TEXT,__const
grass_color: .byte 0x91, 0xbd, 0x59 ; plains, from colormap/grass.png at temperature 0.8, rain 0.4
.text

; _assets_tiles(u8 *rgba): replaces every tile whose pictures are all there -> _assets_missing
FN _assets_tiles
    ENTER 1024
    mov x19, x0
    ADR x20, steps
1:  ldrb w21, [x20]
    cmp w21, #NUM_TILES
    b.hs 9f
    mov x0, sp                      ; built aside, so that a failure leaves the old tile whole
    mov x1, #1024
    bl _bzero
    mov w22, #1
2:  cbz w22, 3f
    mov x0, x20
    mov x1, sp
    bl Lstep
    mov w22, w0
3:  add x20, x20, #STEP
    ldrb w9, [x20]
    cmp w9, w21
    b.eq 2b
    cbz w22, 4f
    add x0, x19, x21, lsl #10
    mov x1, sp
    mov x2, #1024
    bl _memcpy
    b 1b
4:  bl Lmissed
    b 1b
9:  ADR x9, _assets_missing
    ldr w0, [x9]
    LEAVE

Lmissed:
    ADR x9, _assets_missing
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; _assets_font(u8 *r8): the game's glyphs in place of those _font_build drew, and their widths.
; Cells the game leaves empty (127, its missing character) keep ours.
FN _assets_font
    ENTER 16
    mov x19, x0
    CSTR x0, "font/ascii"
    mov x1, sp
    add x2, sp, #4
    bl Lpicture
    mov x20, x0
    cbz x0, 8f
    ldp w9, w10, [sp]
    cmp w9, w10
    b.ne 8f
    cmp w9, #128
    b.ne 8f
    ADR x21, _font_widths
    add x20, x20, #16*128*4         ; two rows of cells come before the space
    mov w22, #0
1:  ubfx w9, w22, #4, #3
    and w10, w22, #15
    lsl w9, w9, #10
    add w23, w9, w10, lsl #3        ; first pixel of the cell in both images
    mov w11, #0                     ; width: columns up to the last with ink
    mov w12, #0
2:  and w13, w12, #7
    lsr w14, w12, #3
    add w15, w23, w13
    add w15, w15, w14, lsl #7
    add x15, x20, w15, uxtw #2
    ldrb w15, [x15, #3]
    cbz w15, 3f
    add w13, w13, #1
    cmp w13, w11
    csel w11, w13, w11, hi
3:  add w12, w12, #1
    cmp w12, #64
    b.ne 2b
    add w16, w11, #1
    cbnz w11, 4f
    cbnz w22, 6f                    ; nothing in it
    mov w16, #4                     ; the space
4:  strb w16, [x21, w22, uxtw]
    mov w12, #0
5:  and w13, w12, #7
    lsr w14, w12, #3
    add w15, w23, w13
    add w15, w15, w14, lsl #7
    add x16, x20, w15, uxtw #2
    ldrb w16, [x16, #3]
    strb w16, [x19, w15, uxtw]
    add w12, w12, #1
    cmp w12, #64
    b.ne 5b
6:  add w22, w22, #1
    cmp w22, #96
    b.ne 1b
    sub x0, x20, #16*128*4
    bl _free
    b 9f
8:  mov x0, x20
    bl _free
    bl Lmissed
9:  LEAVE
