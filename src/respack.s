; respack.s: resource packs. Follows crates/horizon-client-render/src/packs.rs and horizon-assets/src/zip.rs.
;
; Files. A path is "assets/<name space>/...". Any thread.
;   _rp_read(cstr path, u64 *size) -> malloc'd bytes and a NUL, or 0: the file of the highest pack, else the jar's.
;       _assets_read ends here while a pack is active. A .mcmeta counts only from the pack that has the file it
;       belongs to, or from one above. A pack's file that cannot be read, or a picture that cannot be decoded, is
;       passed over for the one below.
;   _rp_over(cstr path, u64 *size) -> the same without the jar: 0 and w1 = 1 when the jar's file counts
;   _rp_image(cstr path, u32 *w, u32 *h) -> _rp_over's picture, decoded: RGBA from malloc
;   _rp_layers(cstr path) -> w0 n, _rp_layer(cstr path, w1 i, u64 *size) -> malloc'd bytes or 0: for files that add
;       up. 0 is the jar, n - 1 the highest pack. Any of them may be 0: pass it over.
;   _rp_list(cstr prefix, fn, ctx): fn(ctx, cstr path) for each file of the packs below it, each path once, in no order.
;       fn must not ask anything here
;   _rp_spaces(cstr rest, char *out[RP_SPACES]) -> w0 n: every "assets/<name space>/<rest>" the packs have, malloc'd, in
;       the order of the name spaces
;   _rp_hides(cstr path) -> w0 1 when a pack's filter hides the jar's file
;   _rp_jar_size(cstr path, u32 *w, u32 *h) -> w0 1: the size of the jar's picture
;   _rp_active() -> w0 packs active besides the jar
;
; Choice. Main thread.
;   _rp_init(cstr data folder, OPT*) -> w0 active packs. Reads what options.txt has chosen. Without a choice it looks at
;       no folder.
;   _rp_scan(): reads the folder again, keeps the lists as they are being edited
;   _rp_count(w0 side), _rp_info(w0 side, w1 row) -> RI* or 0 (inc/respack.inc). Side 0 = not chosen, 1 = chosen, highest first
;   _rp_icon(w0 side, w1 row, u32 *w, u32 *h) -> RGBA from malloc or 0
;   _rp_select(w0 row), _rp_unselect(w0 row), _rp_move(w0 row, w1 -1 or +1) -> w0 1 when the lists changed
;   _rp_cancel(): the lists show what is active again
;   _rp_commit() -> w0 1 when that is another choice. It is in the options then, not in the file. _rp_apply makes it active
;   _rp_apply() -> w0 active packs. Nobody may still hold what was read before: see _rp_step in the reload
;   _rp_clear() -> w0 1 when a pack was chosen: takes all off, also in the options
;   _rp_folder() -> cstr
;   _rp_server(RS*, w1 how many) -> w0 0, or -1 when one of them is no pack, then nothing changed: the packs a server
;       gives, the lowest first, above all others. Not in the options. RS = {cstr file, cstr id}. _rp_apply makes them
;       active; _rp_server_bad is 1 then when one could not be opened. _rp_servers() -> w0 how many there are
;
; Nothing here trusts a pack. Its files are read with pread, never mapped: one that is replaced while the game runs
; would end it. Symbolic links are refused.
.include "macros.inc"
.include "contract.inc"
.include "respack.inc"

; PK: a pack that was found. The start is what _rp_info shows
.set PK_PATH, 32            ; cstr, owned, 0 for the jar
.set PK_META, 40            ; pack.mcmeta, owned
.set PK_MLEN, 48
.set PK_SIZE, 64
.set MAXP, 512

; AP: an active pack
.set AP_FD, 0               ; i32, -1 for a folder
.set AP_NF, 4               ; u32 filters
.set AP_LEN, 8              ; length of the archive
.set AP_FILT, 16            ; FL*
.set AP_SIZE, 32
.set MAXA, 128
; FL: one filter, each regex_t* or 0 = everything
.set FL_NS, 0
.set FL_PATH, 8
.set FL_SIZE, 16
.set MAXF, 256

; FE: one file of a pack
.set FE_NAME, 0             ; cstr
.set FE_DOWN, 8             ; the same path further below
.set FE_HN, 16              ; next in the hash chain
.set FE_SEQ, 24             ; next in the order they were found
.set FE_FILE, 32            ; cstr: file of a folder
.set FE_OFF, 40             ; u64 local header in an archive
.set FE_CSIZE, 48           ; u32
.set FE_METHOD, 52          ; u16
.set FE_PACK, 54            ; u16
.set FE_STATE, 56           ; u8 FES_*
.set FE_SIZE, 64
.set FES_GOOD, 1
.set FES_BAD, 2
.set MAXFE, 1000000

; SN: everything that is active. Read under the lock
.set SN_AP, 0               ; AP[MAXA]
.set SN_N, MAXA*AP_SIZE     ; u32
.set SN_FILTERS, SN_N+4     ; u32 of all packs
.set SN_TAB, SN_N+8         ; FE*[]
.set SN_MASK, SN_N+16
.set SN_CHUNKS, SN_N+24
.set SN_BUDGET, SN_N+32     ; i64 bytes that may still be unpacked
.set SN_SIZE, SN_N+48

; BS: a SN being built
.set BS_PTR, 0
.set BS_END, 8
.set BS_CHUNK, 16
.set BS_HEAD, 24
.set BS_TAIL, 32
.set BS_COUNT, 40
.set BS_PACK, 48
.set BS_SIZE, 64

; ZC: an open archive
.set ZC_FD, 0
.set ZC_LEN, 8
.set ZC_CD, 16              ; central directory, owned
.set ZC_CDN, 24
.set ZC_ADJ, 32             ; added to every offset
.set ZC_SIZE, 48

.set NAMEMAX, 1000
.set O_CLOEXEC, 0x1000000
.set O_NOFOLLOW, 0x100

.section __DATA,__data
.p2align 3
rp_lock:
    .quad 0x2DA8B3B4                ; PTHREAD_RWLOCK_INITIALIZER
    .zero 192
; For tests: what stands below the packs
.globl _rp_jar_fn
.p2align 3
_rp_jar_fn: .quad _assets_read_jar
van:                                ; the jar as a pack
    .quad v_id, v_title, v_desc
    .long RIC_FITS, RIF_REQUIRED | RIF_BUILTIN | RIF_KEY
    .quad 0, 0, 0, 0
.section __TEXT,__cstring,cstring_literals
v_id: .asciz "vanilla"
v_title: .asciz "resourcePack.vanilla.name"
v_desc: .asciz "{\"translate\":\"resourcePack.vanilla.description\"}"
.text
.zerofill __DATA,__bss,rp_cur,8,3           ; SN* or 0
.zerofill __DATA,__bss,bs,BS_SIZE,3
.zerofill __DATA,__bss,rp_opt,8,3
.zerofill __DATA,__bss,rp_folder,1088,3
.zerofill __DATA,__bss,rp_scanned,4,2
.zerofill __DATA,__bss,pks,MAXP*8,3         ; PK*, by id
.zerofill __DATA,__bss,npk,4,2
.zerofill __DATA,__bss,lists,MAXP*16,3      ; PK*[2][MAXP]
.zerofill __DATA,__bss,nlist,8,3            ; u32[2]
.zerofill __DATA,__bss,chosen,MAXP*8,3      ; cstr, owned: the ids in the options, lowest first
.zerofill __DATA,__bss,nchosen,4,2
.zerofill __DATA,__bss,srv,MAXA*16,3        ; RS[], owned: the packs of a server, lowest first
.zerofill __DATA,__bss,nsrv,4,2
.globl _rp_server_bad
.zerofill __DATA,__bss,_rp_server_bad,4,2
.zerofill __DATA,__bss,mt_text,8,3          ; the metadata being read
.zerofill __DATA,__bss,mt_len,8,3
.zerofill __DATA,__bss,mt_path,256,3
.zerofill __DATA,__bss,wbuf,2048,3          ; the path of a folder walk

.macro SPF dst, cap, fmt, a=xzr, b=xzr
    stp \a, \b, [sp, #-16]!
    mov x0, \dst
    mov x1, #\cap
    CSTR x2, "\fmt"
    bl _snprintf
    add sp, sp, #16
.endm

; ---------------------------------------------------------------- archives

; pread_all(w0 fd, x1 to, x2 bytes, x3 offset) -> w0 0 or -1
pread_all:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
1:  cbz x21, 2f
    mov w0, w19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    bl _pread
    cmp x0, #0
    b.le 9f
    add x20, x20, x0
    add x22, x22, x0
    sub x21, x21, x0
    b 1b
2:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; zip_open(x0 path, x1 ZC*) -> w0 0 or -1 with nothing left open. As java.util.zip: neither the counts nor the disk
; numbers of the end record matter, the directory ends where that record begins.
zip_open:
    ENTER 160
    mov x19, x1
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    stp xzr, xzr, [x19, #32]
    mov x23, #0
    mov w1, #O_CLOEXEC
    bl _open
    mov w20, w0
    str w0, [x19, #ZC_FD]
    tbnz w0, #31, 9f
    mov x1, sp
    bl _fstat
    cbnz w0, 8f
    ldrh w9, [sp, #4]               ; st_mode
    and w9, w9, #0xf000
    cmp w9, #0x8000                 ; a file
    b.ne 8f
    ldr x21, [sp, #96]              ; st_size
    str x21, [x19, #ZC_LEN]
    cmp x21, #22
    b.lt 8f
    MOV32 x22, 65557
    cmp x22, x21
    csel x22, x22, x21, lo
    mov x0, x22
    bl _malloc
    cbz x0, 8f
    mov x23, x0
    sub x24, x21, x22               ; where the tail begins
    mov w0, w20
    mov x1, x23
    mov x2, x22
    mov x3, x24
    bl pread_all
    cbnz w0, 8f
    sub x25, x22, #22
    MOV32 w12, 0x06054b50
1:  add x10, x23, x25
    ldr w9, [x10]
    cmp w9, w12
    b.ne 2f
    ldrh w11, [x10, #20]
    add x11, x11, x25
    add x11, x11, #22
    cmp x11, x22
    b.ls 3f
2:  subs x25, x25, #1
    b.pl 1b
    b 8f
3:  ldr w26, [x10, #12]             ; length and offset of the directory
    ldr w27, [x10, #16]
    add x28, x24, x25               ; where it ends
    cmp x25, #20
    b.lo 4f
    ldur w9, [x10, #-20]            ; Zip64
    MOV32 w12, 0x07064b50
    cmp w9, w12
    b.ne 4f
    ldur x9, [x10, #-12]
    str x9, [sp, #144]
    cmp x9, x28
    b.hs 4f
    mov w0, w20
    mov x1, sp
    mov x2, #56
    mov x3, x9
    bl pread_all
    cbnz w0, 4f
    ldr w9, [sp]
    MOV32 w12, 0x06064b50
    cmp w9, w12
    b.ne 4f
    ldr x26, [sp, #40]
    ldr x27, [sp, #48]
    ldr x28, [sp, #144]
4:  cmp x26, x28
    b.hi 8f
    MOV32 x9, 0x10000000
    cmp x26, x9
    b.hi 8f
    sub x28, x28, x26
    cmp x27, x28
    b.hi 8f
    sub x9, x28, x27
    str x9, [x19, #ZC_ADJ]
    add x0, x26, #64
    bl _malloc
    cbz x0, 8f
    str x0, [x19, #ZC_CD]
    str x26, [x19, #ZC_CDN]
    mov x1, x0
    mov w0, w20
    mov x2, x26
    mov x3, x28
    bl pread_all
    cbnz w0, 8f
    mov x0, x23
    bl _free
    mov w0, #0
    LEAVE
8:  mov x0, x23
    bl _free
    mov x0, x19
    bl zip_close
9:  mov w0, #-1
    LEAVE

; zip_close(x0 ZC*)
zip_close:
    ENTER
    mov x19, x0
    ldr x0, [x19, #ZC_CD]
    bl _free
    str xzr, [x19, #ZC_CD]
    ldr w0, [x19, #ZC_FD]
    tbnz w0, #31, 1f
    bl _close
1:  mov w9, #-1
    str w9, [x19, #ZC_FD]
    LEAVE

; cd_next(x0 entry, x1 end) -> x0 the entry after it, or 0 when there is none at x0; x1 name, x2 its length. Leaf
cd_next:
    sub x3, x1, x0
    cmp x3, #46
    b.lt 9f
    ldr w4, [x0]
    MOV32 w5, 0x02014b50
    cmp w4, w5
    b.ne 9f
    ldrh w2, [x0, #28]
    ldrh w4, [x0, #30]
    ldrh w5, [x0, #32]
    add x4, x4, x5
    add x4, x4, x2
    add x4, x4, #46
    cmp x4, x3
    b.hi 9f
    add x1, x0, #46
    add x0, x0, x4
    ret
9:  mov x0, #0
    ret

; ze_read(w0 fd, x1 length of the archive, x2 local header, w3 packed bytes, w4 method, x5 u64 *size) -> malloc'd bytes
; and a NUL, or 0. As Java: the stream says how long the file is, not the header, and no checksum counts. MT
.set ZR_STRM, 0             ; z_stream, 112 bytes
.set ZR_HEAD, 112
.set ZR_SIZE, 144
ze_read:
    ENTER ZR_SIZE
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    mov x25, #0                     ; packed
    mov x26, #0                     ; unpacked
    add x9, x21, #30
    cmp x9, x20
    b.hi 9f
    add x1, sp, #ZR_HEAD
    mov x2, #30
    mov x3, x21
    bl pread_all
    cbnz w0, 9f
    ldr w9, [sp, #ZR_HEAD]
    MOV32 w10, 0x04034b50
    cmp w9, w10
    b.ne 9f
    ldrh w9, [sp, #ZR_HEAD+26]
    ldrh w10, [sp, #ZR_HEAD+28]
    add x21, x21, #30
    add x21, x21, x9
    add x21, x21, x10
    subs x9, x20, x21
    b.lo 9f
    cmp x22, x9
    csel x22, x22, x9, lo
    MOV32 x9, RP_MAXFILE
    cmp x22, x9
    b.hi 9f
    add x0, x22, #1
    bl _malloc
    cbz x0, 9f
    mov x25, x0
    mov x1, x0
    mov w0, w19
    mov x2, x22
    mov x3, x21
    bl pread_all
    cbnz w0, 9f
    cbnz w23, 1f
    strb wzr, [x25, x22]
    str x22, [x24]
    mov x0, x25
    LEAVE
1:  cmp w23, #8
    b.ne 9f
    mov x0, sp
    mov x1, #112
    bl _bzero
    mov x0, sp
    mov w1, #-15                    ; raw deflate
    CSTR x2, "1.2.12"
    mov w3, #112
    bl _inflateInit2_
    cbnz w0, 9f
    str x25, [sp]
    str w22, [sp, #8]
    lsl x27, x22, #2                ; room
    mov x9, #4096
    cmp x27, x9
    csel x27, x27, x9, hi
    MOV32 x9, RP_MAXFILE
    cmp x27, x9
    csel x27, x27, x9, lo
2:  mov x0, x26
    add x1, x27, #1
    bl _realloc
    cbz x0, 8f
    mov x26, x0
3:  ldr x9, [sp, #40]               ; written so far
    add x10, x26, x9
    str x10, [sp, #24]
    sub x11, x27, x9
    str w11, [sp, #32]
    mov x0, sp
    mov w1, #0
    bl _inflate
    cmp w0, #1                      ; the end of the stream
    b.eq 5f
    cmp w0, #0
    ccmn w0, #5, #4, ne             ; or no room
    b.ne 8f
    ldr w9, [sp, #32]
    cbnz w9, 4f
    MOV32 x9, RP_MAXFILE
    cmp x27, x9
    b.hs 8f
    lsl x27, x27, #1
    cmp x27, x9
    csel x27, x27, x9, lo
    b 2b
4:  ldr w9, [sp, #8]                ; room, but nothing to read: cut off
    cbz w9, 8f
    cbz w0, 3b
    b 8f
5:  ldr x27, [sp, #40]
    mov x0, sp
    bl _inflateEnd
    mov x0, x25
    bl _free
    strb wzr, [x26, x27]
    str x27, [x24]
    mov x0, x26
    add x1, x27, #1
    bl _realloc
    cmp x0, #0
    csel x0, x26, x0, eq
    LEAVE
8:  mov x0, sp
    bl _inflateEnd
9:  mov x0, x25
    bl _free
    mov x0, x26
    bl _free
    mov x0, #0
    LEAVE

; dirfile_read(x0 path, x1 u64 *size) -> malloc'd bytes and a NUL, or 0. MT
dirfile_read:
    ENTER 144
    mov x19, x1
    mov x21, #0
    MOV32 w1, (O_CLOEXEC | O_NOFOLLOW)
    bl _open
    mov w20, w0
    tbnz w0, #31, 9f
    mov x1, sp
    bl _fstat
    cbnz w0, 8f
    ldrh w9, [sp, #4]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 8f
    ldr x22, [sp, #96]
    MOV32 x9, RP_MAXFILE
    cmp x22, x9
    b.hi 8f
    add x0, x22, #1
    bl _malloc
    cbz x0, 8f
    mov x21, x0
    mov x1, x0
    mov w0, w20
    mov x2, x22
    mov x3, #0
    bl pread_all
    cbnz w0, 7f
    strb wzr, [x21, x22]
    str x22, [x19]
    b 8f
7:  mov x0, x21
    bl _free
    mov x21, #0
8:  mov w0, w20
    bl _close
9:  mov x0, x21
    LEAVE

; root_read(x0 PK*, x1 name, x2 u64 *size) -> malloc'd bytes or 0: a file beside assets/. Some archives have it as a
; folder "name/" with contents; Java reads those too.
root_read:
    ENTER ZC_SIZE+1104
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x9, [x19, #PK_PATH]
    cbnz x9, 1f
    ADR x9, _rp_jar_fn
    ldr x9, [x9]
    mov x0, x1
    mov x1, x2
    blr x9
    LEAVE
1:  ldr w10, [x19, #RI_FLAGS]
    tst w10, #RIF_ZIP
    b.ne 2f
    add x22, sp, #ZC_SIZE
    SPF x22, 1100, "%s/%s", x9, x20
    mov x0, x22
    mov x1, x21
    bl dirfile_read
    LEAVE
2:  mov x0, x9
    mov x1, sp
    bl zip_open
    mov x26, #0
    cbnz w0, 9f
    mov x0, x20
    bl _strlen
    mov x22, x0
    ldr x23, [sp, #ZC_CD]
    ldr x24, [sp, #ZC_CDN]
    add x24, x23, x24
    mov x25, #0                     ; the file, else the folder
3:  mov x0, x23
    mov x1, x24
    bl cd_next
    cbz x0, 6f
    mov x27, x23
    mov x23, x0
    cmp x2, x22
    b.lo 3b
    sub x9, x2, x22
    cmp x9, #1
    b.hi 3b
    mov x28, x9
    b.ne 4f
    ldrb w10, [x1, x22]
    cmp w10, #'/'
    b.ne 3b
    cbnz x25, 3b
4:  mov x0, x1
    mov x1, x20
    mov x2, x22
    bl _memcmp
    cbnz w0, 3b
    mov x25, x27
    b 3b
6:  cbz x25, 8f
    ldr w0, [sp, #ZC_FD]
    ldr x1, [sp, #ZC_LEN]
    ldr w2, [x25, #42]
    ldr x9, [sp, #ZC_ADJ]
    add x2, x2, x9
    ldr w3, [x25, #20]
    ldrh w4, [x25, #10]
    mov x5, x21
    bl ze_read
    mov x26, x0
8:  mov x0, sp
    bl zip_close
9:  mov x0, x26
    LEAVE

; ---------------------------------------------------------------- pack.mcmeta

; first_json(x0 text, x1 length) -> x0, x1 its first JSON value: no byte order mark, nothing behind it. Leaf.
; Packs leave remarks and signatures there.
first_json:
    add x2, x0, x1
    cmp x1, #3
    b.lo 1f
    ldrh w3, [x0]
    MOV32 w4, 0xBBEF
    ldrb w5, [x0, #2]
    cmp w3, w4
    mov w6, #0xBF
    ccmp w5, w6, #0, eq
    b.ne 1f
    add x0, x0, #3
1:  mov x3, x0
    mov w4, #0                      ; depth
2:  cmp x3, x2
    b.hs 9f
    ldrb w5, [x3], #1
    cmp w5, #'"'
    b.eq 5f
    cmp w5, #'{'
    b.eq 3f
    cmp w5, #'['
    b.eq 3f
    cmp w5, #'}'
    b.eq 4f
    cmp w5, #']'
    b.ne 2b
4:  subs w4, w4, #1
    b.gt 2b
9:  sub x1, x3, x0
    ret
3:  add w4, w4, #1
    b 2b
5:  cmp x3, x2
    b.hs 9b
    ldrb w5, [x3], #1
    cmp w5, #'"'
    b.eq 2b
    cmp w5, #'\\'
    b.ne 5b
    cmp x3, x2
    cinc x3, x3, lo
    b 5b

; mt_find(x0 base path, x1 key or 0, x2 index or -1, x3 JV*) -> w0 its JV_TYPE, or 0: absent or null
mt_find:
    ENTER
    mov x19, x3
    ADR x20, mt_path
    mov x21, x2
    cbz x1, 1f
    SPF x20, 200, "%s|%s", x0, x1
    b 2f
1:  mov x9, x0
    SPF x20, 200, "%s", x9
2:  tbnz x21, #63, 3f
    mov x0, x20
    bl _strlen
    add x9, x20, x0
    SPF x9, 24, "|%d", x21
3:  ADR x0, mt_text
    ldr x0, [x0]
    ADR x1, mt_len
    ldr x1, [x1]
    mov x2, x20
    mov x3, x19
    bl _json_find
    cmp w0, #1
    mov w0, #0
    b.ne 4f
    ldr w0, [x19, #JV_TYPE]
    cmp w0, #'z'
    csel w0, wzr, w0, eq
4:  LEAVE

; mt_int(x0 JV*) -> x0 whole number, w1 1, or w1 0 (packs.rs codec_int, within 32 bits)
mt_int:
    ENTER 64
    ldr w9, [x0, #JV_TYPE]
    cmp w9, #'n'
    b.ne 9f
    ldp x1, x2, [x0]
    cmp x2, #60
    b.hi 9f
    mov x19, x2
    mov x0, sp
    bl _memcpy
    mov x9, sp
    strb wzr, [x9, x19]
    mov x0, sp
    mov x1, #0
    bl _strtod
    fcvtzs x0, d0
    cmp x0, w0, sxtw
    fccmp d0, d0, #0, eq            ; not a number
    cset w1, eq
    LEAVE
9:  mov w1, #0
    LEAVE

; mt_format(x0 base, x1 key, x2 minor when none is given, x3 i64 out[2]) -> w0 0 absent, 1, or -1 unreadable: a number or a
; list of 1 to 256 (packs.rs format_codec)
mt_format:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x3
    stp xzr, x2, [x21]
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 9f
    cmp w0, #'a'
    b.eq 1f
    mov x0, sp
    bl mt_int
    cbz w1, 8f
    tbnz x0, #63, 8f
    str x0, [x21]
    b 7f
1:  mov w22, #0
2:  mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, sp
    bl mt_find
    cbz w0, 3f
    cmp w22, #256
    b.hs 8f
    mov x0, sp
    bl mt_int
    cbz w1, 8f
    tbnz x0, #63, 8f
    cmp w22, #2
    b.hs 21f
    str x0, [x21, w22, uxtw #3]
21: add w22, w22, #1
    b 2b
3:  cbz w22, 8f
7:  mov w0, #1
9:  LEAVE
8:  mov w0, #-1
    LEAVE

; mt_range(x0 base, x1 key, x2 i64 out[2]) -> w0 0, 1 or -1: [min, max] or {min_inclusive, max_inclusive}
mt_range:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 9f
    cmp w0, #'a'
    b.eq 1f
    cmp w0, #'o'
    b.ne 8f
    ADR x22, mt_path
    add x22, x22, #200              ; "<base>|<key>"
    SPF x22, 56, "%s|%s", x19, x20
    mov x0, x22
    CSTR x1, "min_inclusive"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    mov x0, sp
    cbz w0, 8f
    bl mt_int
    cbz w1, 8f
    str x0, [x21]
    mov x0, x22
    CSTR x1, "max_inclusive"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 8f
    b 2f
1:  mov x0, x19
    mov x1, x20
    mov x2, #2
    mov x3, sp
    bl mt_find
    cbnz w0, 8f
    mov x0, x19
    mov x1, x20
    mov x2, #0
    mov x3, sp
    bl mt_find
    cbz w0, 8f
    mov x0, sp
    bl mt_int
    cbz w1, 8f
    str x0, [x21]
    mov x0, x19
    mov x1, x20
    mov x2, #1
    mov x3, sp
    bl mt_find
    cbz w0, 8f
2:  mov x0, sp
    bl mt_int
    cbz w1, 8f
    str x0, [x21, #8]
    ldr x9, [x21]
    cmp x9, x0
    b.gt 8f
    mov w0, #1
9:  LEAVE
8:  mov w0, #-1
    LEAVE

; Lmain(x0 main format, x1 min, x2 max) -> eq when validate_pack_format_for_range allows it. Leaf
Lmain:
    cmp x0, x1
    ccmp x0, x2, #0, ge
    b.gt 1f
    cmp x0, x1
    b.lt 1f
    cmp x0, #15
    b.lt 1f
    cmp x0, x0
    ret
1:  cmp sp, #0
    ret

; compat_of() -> w0 RIC_* of the metadata in mt_text (packs.rs validate_pack_range, compatibility_for)
.set LAST_OLD, 64                   ; the last format without a minor
.set CO_MIN, 0
.set CO_MAX, 16
.set CO_OLD, 32
.set CO_FMT, 48
.set CO_JV, 64
compat_of:
    ENTER 96
    CSTR x22, "pack"
    mov x0, x22
    CSTR x1, "min_format"
    mov x2, #0
    add x3, sp, #CO_MIN
    bl mt_format
    mov w23, w0
    mov x0, x22
    CSTR x1, "max_format"
    MOV32 x2, 0x7fffffff
    add x3, sp, #CO_MAX
    bl mt_format
    mov w24, w0
    mov x0, x22
    CSTR x1, "supported_formats"
    add x2, sp, #CO_OLD
    bl mt_range
    mov w25, w0
    mov x0, x22
    CSTR x1, "pack_format"
    mov x2, #-1
    add x3, sp, #CO_JV
    bl mt_find
    mov w26, w0
    cbz w0, 1f
    add x0, sp, #CO_JV
    bl mt_int
    str x0, [sp, #CO_FMT]
    cmp w1, #0
    csinv w26, w1, wzr, ne
1:  orr w9, w23, w24
    orr w9, w9, w25
    orr w9, w9, w26
    tbnz w9, #31, 9f
    cmp w23, w24
    b.ne 9f
    ldp x19, x20, [sp, #CO_MIN]
    ldp x21, x22, [sp, #CO_MAX]
    ldp x27, x28, [sp, #CO_OLD]
    ldr x0, [sp, #CO_FMT]
    cbz w23, 3f
    cmp x19, x21
    b.gt 9f
    ccmp x20, x22, #4, eq
    b.gt 9f
    cmp x19, #LAST_OLD
    b.le 2f
    cbnz w25, 9f
    cbz w26, 5f
    mov x1, x19
    mov x2, x21
    bl Lmain
    b.ne 9f
    b 5f
2:  cbz w25, 9f
    cbz w26, 9f
    cmp x27, x19
    b.ne 9f
    mov x9, #LAST_OLD
    cmp x28, x21
    ccmp x28, x9, #4, ne
    b.ne 9f
    mov x1, x19
    mov x2, x21
    bl Lmain
    b.ne 9f
    b 5f
3:  mov x20, #0
    mov x22, #0
    cbz w26, 9f
    mov x19, x0
    mov x21, x0
    cbz w25, 4f
    mov x19, x27
    mov x21, x28
    mov x1, x27
    mov x2, x28
    bl Lmain
    b.ne 9f
4:  cmp x21, #LAST_OLD
    b.gt 9f
5:  mov w0, #RIC_OLD                ; highest below ours
    cmp x21, #RP_FORMAT
    b.lt 8f
    mov w0, #RIC_NEW
    cmp x19, #RP_FORMAT
    b.gt 8f
    ccmp x20, #0, #4, eq
    b.gt 8f
    mov w0, #RIC_FITS
8:  LEAVE
9:  mov w0, #RIC_UNKNOWN
    LEAVE

; overlays(x0 cstr out[MAXOV]) -> w0 count: the folders that apply to this version, in order (packs.rs overlays_of). The
; names are in the memory of the SN being built.
.set MAXOV, 64
.set OV_JV, 0
.set OV_A, 32
.set OV_B, 48
.set OV_BASE, 64
.set OV_NAME, 128
overlays:
    ENTER 400
    mov x19, x0
    mov w20, #0                     ; found
    mov w21, #0
    mov x22, #RP_FORMAT
1:  add x23, sp, #OV_BASE
    SPF x23, 60, "overlays|entries|%d", x21
    mov x0, x23
    mov x1, #0
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 8f
    cmp w0, #'o'
    b.ne 7f
    mov x0, x23
    CSTR x1, "min_format"
    mov x2, #0
    add x3, sp, #OV_A
    bl mt_format
    mov w24, w0
    mov x0, x23
    CSTR x1, "max_format"
    mov x2, #0
    add x3, sp, #OV_B
    bl mt_format
    cmp w24, #1
    ccmp w0, #1, #0, eq
    b.ne 2f
    ldp x9, x10, [sp, #OV_A]
    ldr x11, [sp, #OV_B]
    cmp x9, x22
    b.gt 7f
    ccmp x10, #0, #4, eq
    b.gt 7f
    cmp x11, x22
    b.lt 7f
    b 3f
2:  mov x0, x23
    CSTR x1, "formats"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cmp w0, #'n'
    b.ne 21f
    mov x0, sp
    bl mt_int
    cbz w1, 7f
    cmp x0, x22
    b.ne 7f
    b 3f
21: mov x0, x23
    CSTR x1, "formats"
    add x2, sp, #OV_A
    bl mt_range
    cmp w0, #1
    b.ne 7f
    ldp x9, x10, [sp, #OV_A]
    cmp x9, x22
    b.gt 7f
    cmp x10, x22
    b.lt 7f
3:  mov x0, x23
    CSTR x1, "directory"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    mov x0, sp
    add x1, sp, #OV_NAME
    mov x2, #256
    bl _json_str
    cmp x0, #0
    b.le 7f
    mov x24, x0
    add x9, sp, #OV_NAME
    mov w11, #1                     ; nothing but dots
4:  ldrb w10, [x9], #1
    cbz w10, 5f
    cmp w10, #'.'
    b.eq 4b
    mov w11, #0
    cmp w10, #'-'
    b.eq 4b
    cmp w10, #'_'
    b.eq 4b
    sub w12, w10, #'0'
    cmp w12, #10
    b.lo 4b
    orr w12, w10, #0x20
    sub w12, w12, #'a'
    cmp w12, #26
    b.lo 4b
    b 7f
5:  cbnz w11, 7f
    cmp w20, #MAXOV
    b.hs 8f
    add x0, sp, #OV_NAME
    mov x1, x24
    bl keep
    str x0, [x19, w20, uxtw #3]
    add w20, w20, #1
7:  add w21, w21, #1
    cmp w21, #1024
    b.lo 1b
8:  mov w0, w20
    LEAVE

; ---------------------------------------------------------------- building what is active

; bal(x0 bytes) -> x0 zeroed memory of the SN being built
bal:
    add x0, x0, #15
    and x0, x0, #~15
    ADR x9, bs
    ldp x10, x11, [x9]
    add x12, x10, x0
    cmp x12, x11
    b.hi 1f
    str x12, [x9]
    mov x0, x10
    ret
1:  ENTER
    mov x19, x0
    add x20, x0, #16
    mov x9, #0x40000
    cmp x20, x9
    csel x20, x20, x9, hi
    mov x0, x20
    bl _rt_alloc
    ADR x9, bs
    ldr x10, [x9, #BS_CHUNK]
    str x10, [x0]
    str x0, [x9, #BS_CHUNK]
    add x20, x0, x20
    add x0, x0, #16
    add x19, x0, x19
    stp x19, x20, [x9]
    LEAVE

; keep(x0 bytes, x1 length) -> x0 a copy with a NUL
keep:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #1
    bl bal
    mov x1, x19
    mov x2, x20
    mov x19, x0
    bl _memcpy
    mov x0, x19
    LEAVE

; name_ok(x0 path, x1 length) -> w0 1: no empty part, no "." and "..", no NUL. Leaf
name_ok:
    cmp x1, #NAMEMAX
    b.hi 9f
    add x4, x0, x1
    mov x2, #0                      ; length of the part, and whether it is only dots
    mov w3, #1
1:  cmp x0, x4
    b.hs 3f
    ldrb w5, [x0], #1
    cbz w5, 9f
    cmp w5, #'/'
    b.eq 3f
    add x2, x2, #1
    cmp w5, #'.'
    csel w3, w3, wzr, eq
    b 1b
3:  cbz x2, 9f
    cmp x2, #2
    ccmp w3, #0, #4, ls
    b.ne 9f
    mov x2, #0
    mov w3, #1
    cmp x0, x4
    b.lo 1b
    ldurb w5, [x0, #-1]
    cmp w5, #'/'
    cset w0, ne
    ret
9:  mov w0, #0
    ret

; add_file(x0 path, x1 length, x2 full path of the file or 0) -> x0 FE*, or 0 when there are too many
add_file:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ADR x22, bs
    ldr x9, [x22, #BS_COUNT]
    MOV32 x10, MAXFE
    cmp x9, x10
    b.hs 9f
    add x9, x9, #1
    str x9, [x22, #BS_COUNT]
    mov x0, #FE_SIZE
    bl bal
    mov x23, x0
    cbz x21, 1f
    mov x0, x21
    bl _strlen
    mov x24, x0
    mov x1, x0
    mov x0, x21
    bl keep
    str x0, [x23, #FE_FILE]
    add x0, x0, x24
    sub x0, x0, x20
    b 2f
1:  mov x0, x19
    mov x1, x20
    bl keep
2:  str x0, [x23, #FE_NAME]
    ldr w9, [x22, #BS_PACK]
    strh w9, [x23, #FE_PACK]
    ldr x9, [x22, #BS_TAIL]
    str x23, [x22, #BS_TAIL]
    cbz x9, 3f
    str x23, [x9, #FE_SEQ]
    b 4f
3:  str x23, [x22, #BS_HEAD]
4:  mov x0, x23
    LEAVE
9:  mov x0, #0
    LEAVE

; walk(x0 length of the path in wbuf, w1 depth, x2 where the resource path begins in it, or 0) -> w0 1 when there is a
; symbolic link below it. With x2 every file is added.
walk:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
    ADR x23, wbuf
    mov x0, x23
    bl _opendir
    cbz x0, 9f
    mov x24, x0
1:  mov x0, x24
    bl _readdir
    cbz x0, 8f
    ldrh w25, [x0, #18]             ; length, type, name
    ldrb w26, [x0, #20]
    add x27, x0, #21
    ldrb w9, [x27]
    cmp w9, #'.'
    b.ne 2f
    ldrb w9, [x27, #1]
    cbz w9, 1b
    cmp w9, #'.'
    b.ne 2f
    cmp w25, #2
    b.eq 1b
2:  add x9, x19, x25
    cmp x9, #1600
    b.hi 1b
    add x0, x23, x19
    mov w9, #'/'
    strb w9, [x0], #1
    mov x1, x27
    add x2, x25, #1
    bl _memcpy
    add x28, x19, x25
    add x28, x28, #1                ; length with the name
    cmp w26, #10                    ; DT_LNK
    b.ne 3f
    mov w22, #1
    b 7f
3:  cmp w26, #4                     ; DT_DIR
    b.ne 4f
    cmp w20, #32
    b.hs 7f
    mov x0, x28
    add w1, w20, #1
    mov x2, x21
    bl walk
    orr w22, w22, w0
    b 7f
4:  cmp w26, #8                     ; DT_REG
    b.ne 7f
    cbz x21, 7f
    add x0, x23, x21
    sub x1, x28, x21
    cmp x1, #NAMEMAX
    b.hi 7f
    mov x2, x23
    bl add_file
7:  strb wzr, [x23, x19]
    b 1b
8:  mov x0, x24
    bl _closedir
9:  mov w0, w22
    LEAVE

; index_zip(x0 AP*, x1 path, x2 cstr overlays[], w3 how many) -> w0 0 or -1
index_zip:
    ENTER ZC_SIZE+1024
    mov x19, x0
    mov x20, x2
    mov w21, w3
    mov x0, x1
    mov x1, sp
    bl zip_open
    cbnz w0, 9f
    ldr w9, [sp, #ZC_FD]
    str w9, [x19, #AP_FD]
    ldr x9, [sp, #ZC_LEN]
    str x9, [x19, #AP_LEN]
    mov w22, #0                     ; 0 the pack itself, then its overlays
1:  mov x28, #0                     ; length of the overlay's name
    cbz w22, 2f
    sub w9, w22, #1
    ldr x0, [x20, w9, uxtw #3]
    bl _strlen
    mov x28, x0
2:  ldp x23, x24, [sp, #ZC_CD]
    add x24, x23, x24
3:  mov x0, x23
    mov x1, x24
    bl cd_next
    cbz x0, 7f
    mov x25, x23                    ; entry
    mov x23, x0
    mov x26, x2
    cmp x26, #NAMEMAX
    b.hi 3b
    ldrh w9, [x25, #8]              ; encrypted
    tbnz w9, #0, 3b
    add x27, sp, #ZC_SIZE           ; the name with / for a backslash
    mov x9, #0
4:  cmp x9, x26
    b.hs 5f
    ldrb w10, [x1, x9]
    cmp w10, #'\\'
    mov w11, #'/'
    csel w10, w11, w10, eq
    strb w10, [x27, x9]
    add x9, x9, #1
    b 4b
5:  strb wzr, [x27, x9]
    cbz w22, 6f
    cmp x26, x28
    b.ls 3b
    ldrb w9, [x27, x28]
    cmp w9, #'/'
    b.ne 3b
    sub w9, w22, #1
    ldr x1, [x20, w9, uxtw #3]
    mov x0, x27
    mov x2, x28
    bl _memcmp
    cbnz w0, 3b
    add x9, x28, #1
    add x27, x27, x9
    sub x26, x26, x9
6:  cmp x26, #8
    b.lo 3b
    ldr x9, [x27]
    and x9, x9, #0x00ffffffffffffff
    MOV64 x10, 0x002f737465737361   ; "assets/"
    cmp x9, x10
    b.ne 3b
    mov x0, x27
    mov x1, x26
    bl name_ok
    cbz w0, 3b
    mov x0, x27
    mov x1, x26
    mov x2, #0
    bl add_file
    cbz x0, 7f
    ldr w9, [x25, #42]
    ldr x10, [sp, #ZC_ADJ]
    add x9, x9, x10
    str x9, [x0, #FE_OFF]
    ldr w9, [x25, #20]
    str w9, [x0, #FE_CSIZE]
    ldrh w9, [x25, #10]
    strh w9, [x0, #FE_METHOD]
    b 3b
7:  add w22, w22, #1
    cmp w22, w21
    b.ls 1b
    ldr x0, [sp, #ZC_CD]
    bl _free
    mov w0, #0
9:  LEAVE

; index_dir(x0 path, x1 cstr overlays[], w2 how many)
index_dir:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
    ADR x23, wbuf
1:  cbnz w22, 2f
    SPF x23, 1500, "%s/", x19
    b 3f
2:  sub w9, w22, #1
    ldr x9, [x20, w9, uxtw #3]
    SPF x23, 1500, "%s/%s/", x19, x9
3:  mov w24, w0
    cmp w24, #1400
    b.hi 9f
    add x0, x23, x24
    CSTR x1, "assets"
    bl _strcpy
    add x0, x24, #6
    mov w1, #0
    mov x2, x24
    bl walk
    add w22, w22, #1
    cmp w22, w21
    b.ls 1b
9:  LEAVE

; pattern(x0 JV* of a string) -> x0 regex_t* in the memory of the SN, 0 = everything: empty, or not a
; pattern.
; Java looks for a match anywhere, as regexec does.
pattern:
    ENTER 1040
    mov x1, sp
    mov x2, #1024
    bl _json_str
    cmp x0, #0
    b.le 8f
    mov x0, #64
    bl bal
    mov x19, x0
    mov x1, sp
    mov w2, #(1 | 4 | 0x100)        ; REG_EXTENDED | REG_NOSUB | REG_ENHANCED (\d and \w)
    bl _regcomp
    cbnz w0, 8f
    mov x0, x19
    LEAVE
8:  mov x0, #0
    LEAVE

; filters(x0 AP*): filter.block of the metadata. As Horizon, one that is no pattern matches
; everything.
filters:
    ENTER 96
    mov x19, x0
    mov w20, #0
    mov w21, #0
1:  add x22, sp, #32
    SPF x22, 60, "filter|block|%d", x21
    mov x0, x22
    mov x1, #0
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 9f
    cmp w0, #'o'
    b.ne 7f
    mov x23, #0
    mov x24, #0
    mov x0, x22
    CSTR x1, "namespace"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 2f
    mov x0, sp
    bl pattern
    mov x23, x0
2:  mov x0, x22
    CSTR x1, "path"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 3f
    mov x0, sp
    bl pattern
    mov x24, x0
3:  ldr x9, [x19, #AP_FILT]
    cbnz x9, 4f
    mov x0, #MAXF*FL_SIZE
    bl bal
    str x0, [x19, #AP_FILT]
    mov x9, x0
4:  add x9, x9, w20, uxtw #4
    stp x23, x24, [x9]
    add w20, w20, #1
    str w20, [x19, #AP_NF]
7:  add w21, w21, #1
    cmp w21, #MAXF
    b.lo 1b
9:  LEAVE

; sn_free(x0 SN* or 0)
sn_free:
    cbz x0, 1f
    ENTER
    mov x19, x0
    mov w20, #0
2:  ldr w9, [x19, #SN_N]
    cmp w20, w9
    b.hs 5f
    add x21, x19, x20, lsl #5
    ldr w0, [x21, #AP_FD]
    tbnz w0, #31, 3f
    bl _close
3:  ldr w22, [x21, #AP_NF]
    ldr x23, [x21, #AP_FILT]
    lsl w22, w22, #1
4:  cbz w22, 45f
    sub w22, w22, #1
    ldr x0, [x23], #8
    cbz x0, 4b
    bl _regfree
    b 4b
45: add w20, w20, #1
    b 2b
5:  ldr x0, [x19, #SN_TAB]
    bl _free
    ldr x20, [x19, #SN_CHUNKS]
6:  cbz x20, 7f
    mov x0, x20
    ldr x20, [x20]
    bl _free
    b 6b
7:  mov x0, x19
    bl _free
    LEAVE
1:  ret

; use_meta(x0 PK*): its metadata is what mt_find reads
use_meta:
    ldp x1, x2, [x0, #PK_META]
    ADR x9, mt_text
    str x1, [x9]
    ADR x9, mt_len
    str x2, [x9]
    ret

; _rp_apply() -> w0 active packs: opens the chosen ones and puts them in place of what was active
FN _rp_apply
    ENTER MAXOV*8
    ADR x9, _rp_server_bad
    str wzr, [x9]
    ADR x0, bs
    mov x1, #BS_SIZE
    bl _bzero
    MOV32 x0, SN_SIZE
    bl _rt_alloc
    mov x19, x0
    MOV64 x9, 0x100000000
    str x9, [x19, #SN_BUDGET]
    ADR x9, nlist
    ldr w9, [x9, #4]
    ADR x21, lists
    add x21, x21, #MAXP*8
    mov w20, #0                     ; those above the jar: it has every file one below could give
0:  cmp w20, w9
    b.hs 99f
    ldr x10, [x21, w20, uxtw #3]
    ldr x10, [x10, #PK_PATH]
    cbz x10, 99f
    add w20, w20, #1
    b 0b
99: mov w22, #0                     ; active so far
1:  cbz w20, 5f                     ; from the lowest
    sub w20, w20, #1
    ldr x23, [x21, w20, uxtw #3]
    ldr x24, [x23, #PK_PATH]
    cmp w22, #MAXA
    b.hs 5f
    add x25, x19, x22, lsl #5
    mov w9, #-1
    str w9, [x25, #AP_FD]
    ADR x9, bs
    str w22, [x9, #BS_PACK]
    mov x0, x23
    bl use_meta
    mov x0, sp
    bl overlays
    mov w26, w0
    ldr w9, [x23, #RI_FLAGS]
    tst w9, #RIF_ZIP
    b.eq 2f
    mov x0, x25
    mov x1, x24
    mov x2, sp
    mov w3, w26
    bl index_zip
    cbz w0, 3f
    ldr w9, [x23, #RI_FLAGS]
    ubfx w9, w9, #2, #1             ; RIF_SERVER
    ADR x10, _rp_server_bad
    ldr w11, [x10]
    orr w9, w9, w11
    str w9, [x10]
    CSTR x0, "a resource pack cannot be opened and is left out\n"
    bl _rt_log
    b 1b
2:  mov x0, x24
    mov x1, sp
    mov w2, w26
    bl index_dir
3:  mov x0, x25
    bl filters
    ldr w9, [x25, #AP_NF]
    ldr w10, [x19, #SN_FILTERS]
    add w10, w10, w9
    str w10, [x19, #SN_FILTERS]
    add w22, w22, #1
    str w22, [x19, #SN_N]
    b 1b
5:  ; the table: a later file goes on top of an earlier one with the same path
    ADR x23, bs
    ldr x9, [x23, #BS_CHUNK]
    str x9, [x19, #SN_CHUNKS]
    ldr x9, [x23, #BS_COUNT]
    mov x24, #64
51: cmp x24, x9, lsl #1
    b.hs 52f
    lsl x24, x24, #1
    b 51b
52: lsl x0, x24, #3
    bl _rt_alloc
    str x0, [x19, #SN_TAB]
    mov x25, x0
    sub x24, x24, #1
    str x24, [x19, #SN_MASK]
    ldr x26, [x23, #BS_HEAD]
6:  cbz x26, 8f
    ldr x0, [x26, #FE_NAME]
    bl _strlen
    mov x1, x0
    ldr x0, [x26, #FE_NAME]
    bl _rt_hash64
    and x27, x0, x24
    add x27, x25, x27, lsl #3       ; where the pointer is
61: ldr x28, [x27]
    cbz x28, 7f
    ldr x0, [x28, #FE_NAME]
    ldr x1, [x26, #FE_NAME]
    bl _strcmp
    cbz w0, 62f
    add x27, x28, #FE_HN
    b 61b
62: str x28, [x26, #FE_DOWN]
    ldr x9, [x28, #FE_HN]
    str x9, [x26, #FE_HN]
7:  str x26, [x27]
    ldr x26, [x26, #FE_SEQ]
    b 6b
8:  cbnz w22, 81f
    mov x0, x19
    bl sn_free
    mov x19, #0
81: ADR x9, _assets_over
    cbnz x19, 82f
    str xzr, [x9]
82: ADR x0, rp_lock
    bl _pthread_rwlock_wrlock
    ADR x9, rp_cur
    ldr x20, [x9]
    str x19, [x9]
    ADR x0, rp_lock
    bl _pthread_rwlock_unlock
    cbz x19, 83f
    ADR x9, _assets_over
    ADR x10, _rp_read
    str x10, [x9]
83: mov x0, x20
    bl sn_free
    mov w0, w22
    LEAVE

; ---------------------------------------------------------------- finding files

; hides(x0 AP*, x1 path) -> w0 1 when one of its filters blocks it. MT
hides:
    ENTER 1040
    mov x19, x0
    mov w0, #0
    ldr w20, [x19, #AP_NF]
    cbz w20, 9f
    ldr x21, [x19, #AP_FILT]
    mov x22, x1
    add x1, x22, #7                 ; behind "assets/"
    mov x9, sp
    mov w10, #0
1:  ldrb w11, [x1], #1
    cbz w11, 7f
    cmp w11, #'/'
    b.eq 2f
    strb w11, [x9], #1
    add w10, w10, #1
    cmp w10, #1024
    b.lo 1b
    b 7f
2:  strb wzr, [x9]
    mov x22, x1                     ; the rest
3:  ldr x0, [x21]
    cbz x0, 4f
    mov x1, sp
    bl match
    cbz w0, 5f
4:  ldr x0, [x21, #FL_PATH]
    cbz x0, 6f
    mov x1, x22
    bl match
    cbnz w0, 6f
5:  add x21, x21, #FL_SIZE
    subs w20, w20, #1
    b.ne 3b
7:  mov w0, #0
9:  LEAVE
6:  mov w0, #1
    LEAVE
match:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #0
    mov x3, #0
    mov w4, #0
    bl _regexec
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; floor(x0 SN*, x1 path) -> w0 the lowest pack that may give this file, -1 = the jar may too. MT
floor:
    ldr w9, [x0, #SN_FILTERS]
    cbnz w9, 1f
    mov w0, #-1
    ret
1:  ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #SN_N]
    CSTR x1, "assets/"
    mov x0, x20
    mov x2, #7
    bl _strncmp
    cbz w0, 2f
    mov w21, #0
2:  subs w21, w21, #1
    b.lt 3f
    add x0, x19, x21, lsl #5
    mov x1, x20
    bl hides
    cbz w0, 2b
3:  mov w0, w21
    LEAVE

; find(x0 SN*, x1 path) -> x0 its highest FE or 0. MT
find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _strlen
    mov x1, x0
    mov x0, x20
    bl _rt_hash64
    ldr x9, [x19, #SN_TAB]
    ldr x10, [x19, #SN_MASK]
    and x0, x0, x10
    ldr x21, [x9, x0, lsl #3]
1:  cbz x21, 2f
    ldr x0, [x21, #FE_NAME]
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    ldr x21, [x21, #FE_HN]
    b 1b
2:  mov x0, x21
    LEAVE

; fe_read(x0 SN*, x1 FE*, x2 u64 *size, x3 0) -> malloc'd bytes or 0. A file that fails once is not tried again. MT
; With x3 = u32[2] the picture in it and its sides
fe_read:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x24, x3
    ldrb w9, [x20, #FE_STATE]
    cmp w9, #FES_BAD
    b.eq 9f
    ldr x0, [x20, #FE_FILE]
    cbz x0, 1f
    mov x1, sp
    bl dirfile_read
    b 2f
1:  ldrh w9, [x20, #FE_PACK]
    add x9, x19, x9, lsl #5
    ldr w0, [x9, #AP_FD]
    ldr x1, [x9, #AP_LEN]
    ldr x2, [x20, #FE_OFF]
    ldr w3, [x20, #FE_CSIZE]
    ldrh w4, [x20, #FE_METHOD]
    mov x5, sp
    bl ze_read
2:  mov x22, x0
    cbz x0, 8f
    ldr x23, [sp]
    ldrb w9, [x20, #FE_STATE]
    cbnz w9, 45f
    MOV32 x9, SN_BUDGET
    add x9, x19, x9
    neg x10, x23
    ldaddal x10, x11, [x9]
    cmp x11, x23
    b.lt 7f
    ldr x0, [x20, #FE_NAME]
    CSTR x1, ".png"
    bl ends
    cbz w0, 4f
    mov x0, x22
    mov x1, x23
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    cbz x0, 7f
    mov w9, #FES_GOOD
    strb w9, [x20, #FE_STATE]
    cbnz x24, 47f
    bl _free
    b 5f
4:  mov w9, #FES_GOOD
    strb w9, [x20, #FE_STATE]
45: cbz x24, 5f
    mov x0, x22
    mov x1, x23
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    cbz x0, 7f
47: ldr x9, [sp, #8]
    str x9, [x24]
    mov x23, x0
    mov x0, x22
    bl _free
    mov x0, x23
    LEAVE
5:  ldr x0, [x20, #FE_NAME]
    CSTR x1, ".mcmeta"
    bl ends
    cbz w0, 6f
    mov x0, x22                     ; only its first value
    mov x1, x23
    bl first_json
    mov x23, x1
    mov x1, x0
    mov x0, x22
    mov x2, x23
    bl _memmove
    strb wzr, [x22, x23]
6:  cbz x21, 61f
    str x23, [x21]
61: mov x0, x22
    LEAVE
7:  mov x0, x22
    bl _free
8:  mov w9, #FES_BAD
    strb w9, [x20, #FE_STATE]
9:  mov x0, #0
    LEAVE

; ends(x0 text, x1 ending) -> w0 1
ends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x9, x21, x0
    b.lo 9f
    add x0, x19, x9
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
9:  mov w0, #0
    LEAVE

; best(x0 SN*, x1 path, w2 lowest pack allowed, x3 u64 *size, x4 as fe_read's x3) -> malloc'd bytes or 0. MT
best:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x21, x3
    mov x24, x4
    bl find
    mov x22, x0
1:  cbz x22, 9f
    ldrh w23, [x22, #FE_PACK]
    cmp w23, w20
    b.lt 9f
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov x3, x24
    bl fe_read
    cbnz x0, 2f
    ldr x22, [x22, #FE_DOWN]
    b 1b
9:  mov x0, #0
2:  LEAVE

; jar(x0 path, x1 u64 *size) -> malloc'd bytes or 0
jar:
    ADR x9, _rp_jar_fn
    ldr x9, [x9]
    br x9

; enter() -> x0 SN* or 0, under the lock
enter:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, rp_lock
    bl _pthread_rwlock_rdlock
    ADR x0, rp_cur
    ldr x0, [x0]
    ldp x29, x30, [sp], #16
    ret
leave:
    ADR x0, rp_lock
    b _pthread_rwlock_unlock

FN _rp_image
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    mov x1, #0
    add x2, sp, #32
    bl over
    cbz x0, 1f
    ldp x9, x10, [sp, #16]
    ldp w11, w12, [sp, #32]
    str w11, [x9]
    str w12, [x10]
1:  ldp x29, x30, [sp], #48
    ret
FN _rp_over
    mov x2, #0
; over(x0 path, x1 size, x2 as fe_read's x3)
over:
    ENTER 1040
    mov x19, x0
    mov x20, x1
    mov x25, x2
    cbz x1, 1f
    str xzr, [x1]
1:  bl enter
    mov x21, x0
    mov x22, #0
    cbz x0, 5f
    mov x1, x19
    bl floor
    mov w23, w0
    mov x0, x19
    CSTR x1, ".mcmeta"
    bl ends
    cbz w0, 3f
    ; who has the file it belongs to
    mov x0, x19
    bl _strlen
    sub x24, x0, #7
    cmp x24, #NAMEMAX
    b.hi 6f
    mov x0, sp
    mov x1, x19
    mov x2, x24
    bl _memcpy
    mov x9, sp
    strb wzr, [x9, x24]
    mov x0, x21
    mov x1, sp
    bl floor
    mov w2, w0
    mov x0, x21
    mov x1, sp
    mov x3, #0
    bl owner
    cmp w0, w23
    csel w23, w0, w23, gt
3:  mov x0, x21
    mov x1, x19
    mov w2, w23
    mov x3, x20
    mov x4, x25
    bl best
    mov x22, x0
    cbnz x0, 6f
    tbz w23, #31, 6f
5:  bl leave
    mov x0, #0
    mov w1, #1
    LEAVE
6:  bl leave
    mov x0, x22
    mov w1, #0
    LEAVE

FN _rp_read
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _rp_over
    cbz w1, 1f
    ldp x0, x1, [sp, #16]           ; the jar needs no lock
    ldp x29, x30, [sp], #32
    b jar
1:  ldp x29, x30, [sp], #32
    ret

; owner(x0 SN*, x1 path, w2 lowest pack allowed) -> w0 the pack this file comes from, or -1. MT
owner:
    ENTER 16
    mov x19, x0
    mov w20, w2
    bl find
    mov x21, x0
1:  mov w0, #-1
    cbz x21, 9f
    ldrh w22, [x21, #FE_PACK]
    cmp w22, w20
    b.lt 9f
    ldrb w9, [x21, #FE_STATE]
    cmp w9, #FES_BAD
    b.eq 2f
    cbnz w9, 8f
    mov x0, x19                     ; read it once to know
    mov x1, x21
    mov x2, sp
    mov x3, #0
    bl fe_read
    cbz x0, 2f
    bl _free
8:  mov w0, w22
9:  LEAVE
2:  ldr x21, [x21, #FE_DOWN]
    b 1b

; Packs count from 1 here, each once, only those that may give the file
FN _rp_layers
    ENTER
    mov x19, x0
    bl enter
    mov w22, #1
    mov x20, x0
    cbz x0, 9f
    mov x1, x19
    bl floor
    mov w21, w0
    mov x0, x20
    mov x1, x19
    bl find
    mov w23, #-1
1:  cbz x0, 9f
    ldrh w9, [x0, #FE_PACK]
    cmp w9, w21
    b.lt 9f
    cmp w9, w23
    cinc w22, w22, ne
    mov w23, w9
    ldr x0, [x0, #FE_DOWN]
    b 1b
9:  bl leave
    mov w0, w22
    LEAVE

FN _rp_layer
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    cbz x2, 1f
    str xzr, [x2]
1:  mov x0, x19
    bl _rp_layers
    sub w22, w0, #1                 ; the highest
    bl enter
    mov x23, x0
    mov w0, #-1
    cbz x23, 2f
    mov x0, x23
    mov x1, x19
    bl floor
2:  mov w24, w0
    mov x25, #0
    cbnz w20, 3f
    bl leave
    tbz w24, #31, 8f
    mov x0, x19
    mov x1, x21
    bl jar
    LEAVE
3:  cbz x23, 7f
    mov x0, x23
    mov x1, x19
    bl find
    mov x26, x0
    mov w27, #-1
    add w22, w22, #1
4:  cbz x26, 7f
    ldrh w9, [x26, #FE_PACK]
    cmp w9, w24
    b.lt 7f
    cmp w9, w27
    cset w10, ne
    sub w22, w22, w10
    mov w27, w9
    cmp w22, w20
    b.lo 7f
    b.hi 5f
    mov x0, x23                     ; an overlay's that cannot be read leaves the pack's own
    mov x1, x26
    mov x2, x21
    mov x3, #0
    bl fe_read
    mov x25, x0
    cbnz x0, 7f
5:  ldr x26, [x26, #FE_DOWN]
    b 4b
7:  bl leave
8:  mov x0, x25
    LEAVE

FN _rp_list
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _strlen
    mov x22, x0
    bl enter
    mov x23, x0
    cbz x0, 9f
    ldr x24, [x23, #SN_TAB]
    ldr x25, [x23, #SN_MASK]
    add x25, x25, #1
1:  ldr x26, [x24], #8
2:  cbz x26, 4f
    ldr x0, [x26, #FE_NAME]
    mov x1, x19
    mov x2, x22
    bl _strncmp
    cbnz w0, 3f
    mov x0, x23
    ldr x1, [x26, #FE_NAME]
    bl floor
    ldrh w9, [x26, #FE_PACK]
    cmp w9, w0
    b.lt 3f
    mov x0, x21
    ldr x1, [x26, #FE_NAME]
    blr x20
3:  ldr x26, [x26, #FE_HN]
    b 2b
4:  subs x25, x25, #1
    b.ne 1b
9:  bl leave
    LEAVE

; ns_cmp(x0, x1: "assets/<name space>/...") -> w0 order of the name spaces
ns_cmp:
    add x0, x0, #7
    add x1, x1, #7
1:  ldrb w9, [x0], #1
    ldrb w10, [x1], #1
    cmp w9, #'/'
    csel w9, w9, wzr, ne
    cmp w10, #'/'
    csel w10, w10, wzr, ne
    cmp w9, w10
    b.ne 2f
    cbnz w9, 1b
2:  sub w0, w9, w10
    ret

; ns_one(x0 u64[3] {rest, out, count}, x1 path): for _rp_list
ns_one:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #7
    mov w1, #'/'
    bl _strchr
    cbz x0, 9f
    add x0, x0, #1
    ldr x1, [x19]
    bl _strcmp
    cbnz w0, 9f
    ldp x21, x22, [x19, #8]
    cmp x22, #RP_SPACES
    b.hs 9f
    mov x0, x20
    bl _strdup
    cbz x0, 9f
    mov x23, x0
    add x9, x22, #1
    str x9, [x19, #16]
1:  cbz x22, 2f
    add x24, x21, x22, lsl #3
    ldr x0, [x24, #-8]
    mov x1, x23
    bl ns_cmp
    cmp w0, #0
    b.le 2f
    ldr x9, [x24, #-8]
    str x9, [x24]
    sub x22, x22, #1
    b 1b
2:  str x23, [x21, x22, lsl #3]
9:  LEAVE

FN _rp_spaces
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str xzr, [sp, #32]
    CSTR x0, "assets/"
    ADR x1, ns_one
    add x2, sp, #16
    bl _rp_list
    ldr w0, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

FN _rp_hides
    ENTER
    mov x19, x0
    bl enter
    mov w20, #0
    cbz x0, 1f
    mov x1, x19
    bl floor
    mvn w9, w0
    lsr w9, w9, #31
    mov w20, w9
1:  bl leave
    mov w0, w20
    LEAVE

FN _rp_active
    ENTER
    bl enter
    mov w19, #0
    cbz x0, 1f
    ldr w19, [x0, #SN_N]
1:  bl leave
    mov w0, w19
    LEAVE

FN _rp_jar_size
    ENTER 16
    mov x19, x1
    mov x20, x2
    mov x1, sp
    bl jar
    cbz x0, 9f
    ldr x9, [sp]
    mov w21, #0
    cmp x9, #24
    b.lo 1f
    ldr w9, [x0, #12]
    MOV32 w10, 0x52444849           ; "IHDR"
    cmp w9, w10
    b.ne 1f
    ldp w9, w10, [x0, #16]
    rev w9, w9
    rev w10, w10
    str w9, [x19]
    str w10, [x20]
    mov w21, #1
1:  bl _free
    mov w0, w21
9:  LEAVE

; ---------------------------------------------------------------- which packs there are

; pk_free(x0 PK*)
pk_free:
    ENTER
    mov x19, x0
    ADR x9, van
    cmp x0, x9
    b.eq 9f
    ldr x0, [x19, #RI_ID]
    bl _free
    ldr x0, [x19, #RI_DESC]
    bl _free
    ldp x0, x20, [x19, #PK_PATH]
    bl _free
    mov x0, x20
    bl _free
    mov x0, x19
    bl _free
9:  LEAVE

; pk_new(x0 path, x1 id, x2 title in the id or a literal, w3 RIF_*) -> w0 1 when it is a pack: readable metadata with a pack
; section and a description. It goes to the end of pks.
pk_new:
    ENTER 32
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x23, x0
    ADR x24, npk
    ldr w9, [x24]
    cmp w9, #MAXP-2                 ; room for the jar
    b.hs 9f
    mov x0, #PK_SIZE
    bl _rt_alloc
    mov x19, x0
    str w22, [x19, #RI_FLAGS]
    mov x0, x23
    bl _strdup
    str x0, [x19, #PK_PATH]
    mov x0, x20
    bl _strdup
    str x0, [x19, #RI_ID]
    sub x9, x21, x20                ; a title within the id
    tst w22, #RIF_KEY
    add x10, x0, x9
    csel x10, x10, x21, eq
    str x10, [x19, #RI_TITLE]
    mov x0, x19
    CSTR x1, "pack.mcmeta"
    mov x2, sp
    bl root_read
    str x0, [x19, #PK_META]
    cbz x0, 8f
    ldr x1, [sp]
    mov x25, x0
    bl first_json
    mov x26, x1
    str x1, [x19, #PK_MLEN]
    mov x1, x0
    mov x0, x25
    mov x2, x26
    bl _memmove
    strb wzr, [x25, x26]
    mov x0, x25
    mov x1, x26
    bl _json_valid
    cbz w0, 8f
    mov x0, x19
    bl use_meta
    CSTR x0, "pack"
    mov x1, #0
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cmp w0, #'o'
    b.ne 8f
    CSTR x0, "pack"
    CSTR x1, "description"
    mov x2, #-1
    mov x3, sp
    bl mt_find
    cbz w0, 8f
    ldp x26, x25, [sp]
    cmp w0, #'s'
    b.ne 1f
    sub x26, x26, #1                ; with its quotes
    add x25, x25, #2
1:  mov x0, x26
    mov x1, x25
    bl _strndup
    str x0, [x19, #RI_DESC]
    bl compat_of
    str w0, [x19, #RI_COMPAT]
    ldr w9, [x24]
    ADR x10, pks
    str x19, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x24]
    mov w0, #1
    LEAVE
8:  mov x0, x19
    bl pk_free
9:  mov w0, #0
    LEAVE

; builtin(x0 id, x1 title key): a pack among the launcher's own assets
builtin:
    ENTER 1104
    mov x19, x0
    mov x20, x1
    bl _assets_dir
    mov x21, x0
    ldrb w9, [x0]
    cbz w9, 9f
    add x22, sp, #64
    SPF x22, 1030, "%s/assets/indexes/36.json", x21     ; index of 26.4.1, as in sounds.s
    mov x0, x22
    add x1, sp, #8
    bl _rt_read_file
    cbz x0, 9f
    mov x23, x0
    SPF x22, 200, "objects|minecraft/resourcepacks/%s.zip|hash", x19
    mov x0, x23
    ldr x1, [sp, #8]
    mov x2, x22
    add x3, sp, #16
    bl _json_find
    mov w24, #0
    cmp w0, #1
    b.ne 1f
    add x0, sp, #16
    mov x1, x22
    mov x2, #48
    bl _json_str
    cmp x0, #40
    cset w24, eq
1:  mov x0, x23
    bl _free
    cbz w24, 9f
    mov x9, x22                     ; nothing but hexadecimal digits gets into a path
2:  ldrb w10, [x9], #1
    cbz w10, 3f
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 2b
    sub w11, w10, #'a'
    cmp w11, #6
    b.lo 2b
    b 9f
3:  mov x0, x22
    bl _strdup
    mov x25, x0
    ldrb w9, [x25]
    ldrb w10, [x25, #1]
    sub sp, sp, #32
    stp x21, x9, [sp]
    stp x10, x25, [sp, #16]
    mov x0, x22
    mov x1, #1030
    CSTR x2, "%s/assets/objects/%c%c/%s"
    bl _snprintf
    add sp, sp, #32
    mov x0, x25
    bl _free
    mov x0, x22
    mov x1, x19
    mov x2, x20
    mov w3, #RIF_ZIP | RIF_BUILTIN | RIF_KEY
    bl pk_new
9:  LEAVE

cmp_pk:
    ldr x0, [x0]
    ldr x1, [x1]
    ldr x0, [x0, #RI_ID]
    ldr x1, [x1, #RI_ID]
    b _strcmp

; discover(): pks anew, by id. Their number is in npk.
.set DI_STAT, 0
.set DI_PATH, 144
.set DI_ID, 1360
.set DI_SIZE, 1744
discover:
    ENTER DI_SIZE
    ADR x19, npk
    ADR x20, pks
    ldr w21, [x19]
1:  cbz w21, 2f
    sub w21, w21, #1
    ldr x0, [x20, w21, uxtw #3]
    bl pk_free
    b 1b
2:  str wzr, [x19]
    ADR x22, srv
    ADR x23, nsrv
    ldr w23, [x23]
21: cbz w23, 22f
    sub w23, w23, #1
    ldp x0, x1, [x22], #16
    CSTR x2, "resourcePack.server.name"
    mov w3, #RIF_ZIP | RIF_SERVER | RIF_REQUIRED | RIF_FIXED | RIF_KEY
    bl pk_new
    b 21b
22: ADR x22, rp_folder
    mov x0, x22
    bl _opendir
    cbz x0, 6f
    mov x23, x0
3:  mov x0, x23
    bl _readdir
    cbz x0, 5f
    add x24, x0, #21
    ldrb w9, [x24]
    cmp w9, #'.'
    b.eq 3b
    ldrh w9, [x0, #18]
    cmp w9, #300
    b.hi 3b
    add x25, sp, #DI_PATH
    SPF x25, 1200, "%s/%s", x22, x24
    add x26, sp, #DI_ID
    SPF x26, 380, "file/%s", x24
    mov x0, x25
    mov x1, sp
    bl _lstat
    cbnz w0, 3b
    ldrh w9, [sp, #4]
    and w9, w9, #0xf000
    cmp w9, #0x8000
    b.ne 4f
    mov x0, x26
    bl _strlen
    cmp x0, #9
    b.ls 3b
    add x0, x26, x0
    sub x0, x0, #4
    CSTR x1, ".zip"
    bl _strcasecmp
    cbnz w0, 3b
    mov w3, #RIF_ZIP
    b 45f
4:  cmp w9, #0x4000                 ; a folder. A link is neither
    b.ne 3b
    ADR x0, wbuf
    mov x1, x25
    bl _strcpy
    ADR x0, wbuf
    bl _strlen
    mov w1, #0
    mov x2, #0
    bl walk
    cbnz w0, 47f
    mov w3, #0
45: mov x0, x25
    mov x1, x26
    add x2, x26, #5
    bl pk_new
    b 3b
47: CSTR x0, "a resource pack with symbolic links in it is left out\n"
    bl _rt_log
    b 3b
5:  mov x0, x23
    bl _closedir
6:  CSTR x0, "programmer_art"
    CSTR x1, "resourcePack.programmer_art.name"
    bl builtin
    CSTR x0, "high_contrast"
    CSTR x1, "resourcePack.high_contrast.name"
    bl builtin
    ldr w9, [x19]
    ADR x10, van
    str x10, [x20, w9, uxtw #3]
    add w1, w9, #1
    str w1, [x19]
    mov x0, x20
    mov x2, #8
    ADR x3, cmp_pk
    bl _qsort
    ADR x9, rp_scanned
    mov w10, #1
    str w10, [x9]
    LEAVE

; pk_find(x0 id) -> x0 PK* or 0
pk_find:
    ENTER
    mov x19, x0
    ADR x20, pks
    ADR x21, npk
    ldr w21, [x21]
1:  mov x22, #0
    cbz w21, 2f
    sub w21, w21, #1
    ldr x22, [x20], #8
    ldr x0, [x22, #RI_ID]
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
2:  mov x0, x22
    LEAVE

; ---------------------------------------------------------------- the lists

; put(x0 PK*, w1 side, w2 row): makes room there
put:
    ADR x9, nlist
    ldr w10, [x9, w1, uxtw #2]
    add w11, w10, #1
    str w11, [x9, w1, uxtw #2]
    ADR x9, lists
    ubfiz x11, x1, #12, #32
    add x9, x9, x11
.if MAXP*8 - 4096
    .error "MAXP"
.endif
1:  cmp w10, w2
    b.ls 2f
    sub w11, w10, #1
    ldr x12, [x9, w11, uxtw #3]
    str x12, [x9, w10, uxtw #3]
    mov w10, w11
    b 1b
2:  str x0, [x9, w10, uxtw #3]
    ret

; take(w0 side, w1 row) -> x0 PK* or 0: out of that list. Leaf
take:
    ADR x9, nlist
    ldr w10, [x9, w0, uxtw #2]
    cmp w1, w10
    b.hs 9f
    sub w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, lists
    ubfiz x11, x0, #12, #32
    add x9, x9, x11
    ldr x0, [x9, w1, uxtw #3]
1:  cmp w1, w10
    b.hs 2f
    add w11, w1, #1
    ldr x12, [x9, w11, uxtw #3]
    str x12, [x9, w1, uxtw #3]
    mov w1, w11
    b 1b
9:  mov x0, #0
2:  ret

; fixed_top(w0 side) -> w0 how many at its start are fixed there. Leaf
fixed_top:
    ADR x9, nlist
    ldr w10, [x9, w0, uxtw #2]
    ADR x9, lists
    ubfiz x11, x0, #12, #32
    add x9, x9, x11
    mov w0, #0
1:  cmp w0, w10
    b.hs 2f
    ldr x11, [x9, w0, uxtw #3]
    ldr w11, [x11, #RI_FLAGS]
    tbz w11, #1, 2f                 ; RIF_FIXED
    add w0, w0, #1
    b 1b
2:  ret

; in_list(x0 PK*, w1 side) -> w0 1. Leaf
in_list:
    ADR x9, nlist
    ldr w10, [x9, w1, uxtw #2]
    ADR x9, lists
    ubfiz x11, x1, #12, #32
    add x9, x9, x11
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr x11, [x9, w10, uxtw #3]
    cmp x11, x0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; rebuild(x0 cstr ids[], w1 count, w2 1 = only packs that fit or were confirmed): the lists from ids, lowest first
; (packs.rs SelectionModel::new)
rebuild:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w23, w2
    ADR x9, nlist
    str xzr, [x9]
1:  cbz w20, 3f
    sub w20, w20, #1
    ldr x0, [x19], #8
    bl pk_find
    cbz x0, 1b
    mov x21, x0
    mov w1, #1
    bl in_list
    cbnz w0, 1b
    cbz w23, 2f
    ldr w9, [x21, #RI_COMPAT]
    cbz w9, 2f
    ldr x0, [x21, #RI_ID]
    bl confirmed
    cbz w0, 1b
2:  mov x0, x21
    mov w1, #1
    mov w2, #0
    bl put
    b 1b
3:  ADR x19, pks                    ; what must be there
    ADR x20, npk
    ldr w20, [x20]
4:  cbz w20, 5f
    sub w20, w20, #1
    ldr x21, [x19], #8
    ldr w22, [x21, #RI_FLAGS]
    tbnz w22, #2, 4b                ; those of a server come after this
    mov x0, x21
    mov w1, #1
    bl in_list
    cbnz w0, 4b
    tbz w22, #0, 45f                ; RIF_REQUIRED
    mov w2, #0
    tbnz w22, #1, 41f               ; fixed: at the top, the jar at the bottom
    ADR x9, nlist
    ldr w2, [x9, #4]
41: mov x0, x21
    mov w1, #1
    bl put
    b 4b
45: ADR x9, nlist
    ldr w2, [x9]
    mov x0, x21
    mov w1, #0
    bl put
    b 4b
5:  ADR x19, srv                    ; each on top of the one before
    ADR x20, nsrv
    ldr w20, [x20]
6:  cbz w20, 7f
    sub w20, w20, #1
    ldr x0, [x19, #8]
    add x19, x19, #16
    bl pk_find
    cbz x0, 6b
    mov x21, x0
    mov w1, #1
    bl in_list
    cbnz w0, 6b
    mov x0, x21
    mov w1, #1
    mov w2, #0
    bl put
    b 6b
7:  LEAVE

; opt_list(x0 option name, w1 i, x2 char out[512]) -> w0 1, or 0 past the end
opt_list:
    ENTER 48
    mov w19, w1
    mov x20, x2
    mov x1, x0
    ADR x21, rp_opt
    ldr x21, [x21]
    cbz x21, 9f
    mov x0, x1
    bl _opt_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x21
    bl _opt_s
    cbz x0, 9f
    mov x22, x0
    add x23, sp, #24
    SPF x23, 16, "%d", x19
    mov x0, x22
    bl _strlen
    mov x1, x0
    mov x0, x22
    mov x2, x23
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 9f
    strb wzr, [x20]
    mov x0, sp
    mov x1, x20
    mov x2, #512
    bl _json_str
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; confirmed(x0 id) -> w0 1 when the player took it although it does not fit
confirmed:
    ENTER 512
    mov x19, x0
    mov w20, #0
1:  CSTR x0, "incompatibleResourcePacks"
    mov w1, w20
    mov x2, sp
    bl opt_list
    cbz w0, 9f
    add w20, w20, #1
    mov x0, sp
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    mov w0, #1
9:  LEAVE

; remember(): the ids of the chosen list into chosen, lowest first, without a server's -> w0 1 when they are others
remember:
    ENTER
    ADR x19, lists
    add x19, x19, #MAXP*8
    ADR x20, nlist
    ldr w20, [x20, #4]
    ADR x21, chosen
    ADR x22, nchosen
    ldr w23, [x22]
    mov w24, #0                     ; written
    mov w25, #0                     ; another one
1:  cbz w20, 4f
    sub w20, w20, #1
    ldr x26, [x19, w20, uxtw #3]
    ldr w9, [x26, #RI_FLAGS]
    tbnz w9, #2, 1b                 ; RIF_SERVER
    ldr x26, [x26, #RI_ID]
    cmp w24, w23
    b.hs 2f
    ldr x0, [x21, w24, uxtw #3]
    mov x1, x26
    bl _strcmp
    cbz w0, 3f
    ldr x0, [x21, w24, uxtw #3]
    bl _free
2:  mov w25, #1
    mov x0, x26
    bl _strdup
    str x0, [x21, w24, uxtw #3]
3:  add w24, w24, #1
    b 1b
4:  str w24, [x22]
5:  cmp w24, w23
    b.hs 6f
    mov w25, #1
    ldr x0, [x21, w24, uxtw #3]
    str xzr, [x21, w24, uxtw #3]
    bl _free
    add w24, w24, #1
    b 5b
6:  mov w0, w25
    LEAVE

; opt_write(x0 option name, w1 1 = only those that do not fit): the chosen list, lowest first
opt_write:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, rp_opt
    ldr x9, [x9]
    cbz x9, 9f
    ADR x21, lists
    add x21, x21, #MAXP*8
    ADR x22, nlist
    ldr w22, [x22, #4]
    MOV32 x23, 1600                 ; an id is at most 306 bytes, six for each in JSON
    umull x23, w22, w23
    lsl x23, x23, #1
    add x23, x23, #16
    mov x0, x23
    bl _rt_alloc
    mov x24, x0
    mov x25, x0
    mov w9, #'['
    strb w9, [x25], #1
1:  cbz w22, 3f
    sub w22, w22, #1
    ldr x26, [x21, w22, uxtw #3]
    ldp w10, w9, [x26, #RI_COMPAT]
    tbnz w9, #2, 1b
    cbz w20, 2f
    cbz w10, 1b
2:  ldurb w9, [x25, #-1]
    cmp w9, #'['
    b.eq 21f
    mov w9, #','
    strb w9, [x25], #1
21: mov x0, x25
    MOV32 x1, 3000
    ldr x2, [x26, #RI_ID]
    bl _json_quote
    cmp x0, #0
    csel x0, xzr, x0, lt
    add x25, x25, x0
    b 1b
3:  mov w9, #']'
    strb w9, [x25], #1
    strb wzr, [x25]
    mov x0, x19
    bl _opt_find
    tbnz w0, #31, 4f
    mov w1, w0
    ADR x0, rp_opt
    ldr x0, [x0]
    mov x2, x24
    bl _opt_set_s
4:  mov x0, x24
    bl _free
9:  LEAVE

FN _rp_init
    ENTER 512
    mov x19, x0
    ADR x9, rp_opt
    str x1, [x9]
    ADR x20, rp_folder
    SPF x20, 1088, "%s/resourcepacks", x19
    mov w21, #0
1:  CSTR x0, "resourcePacks"
    mov w1, w21
    mov x2, sp
    bl opt_list
    cbz w0, 8f                      ; nothing chosen but the jar
    add w21, w21, #1
    mov x0, sp
    ADR x1, v_id
    bl _strcmp
    cbz w0, 1b
    bl discover
    bl from_options
    bl _rp_apply
    LEAVE
8:  mov w0, #0
    LEAVE

; from_options(): the lists as options.txt has them. An id without "file/" from old times is looked for with it as well;
; a pack that does not fit counts only when it is in the second list too.
from_options:
    ENTER 528
    ADR x20, chosen
    mov w21, #0                     ; ids
    mov w22, #0
1:  CSTR x0, "resourcePacks"
    mov w1, w22
    add x2, sp, #8
    bl opt_list
    cbz w0, 3f
    add w22, w22, #1
    cmp w21, #MAXP
    b.hs 3f
    add x0, sp, #8
    bl pk_find
    cbnz x0, 2f
    add x0, sp, #8
    CSTR x1, "file/"
    mov x2, #5
    bl _strncmp
    cbz w0, 1b
    mov x9, #5                      ; "file/" before it
    MOV64 x10, 0x2f656c6966000000
    str x10, [sp]
    add x0, sp, #3
    bl pk_find
    cbz x0, 1b
2:  ldr x0, [x0, #RI_ID]
    bl _strdup
    ldr x9, [x20, w21, uxtw #3]
    str x0, [x20, w21, uxtw #3]
    mov x0, x9
    bl _free
    add w21, w21, #1
    b 1b
3:  ADR x9, nchosen
    str w21, [x9]
    mov x0, x20
    mov w1, w21
    mov w2, #1
    bl rebuild
    bl remember
    LEAVE

FN _rp_folder
    ADR x0, rp_folder
    ret

FN _rp_scan
    ENTER
    ADR x0, rp_folder
    bl _rt_mkdirs
    ADR x9, rp_scanned
    ldr w9, [x9]
    cbnz w9, 1f
    bl discover
    ADR x0, chosen
    ADR x1, nchosen
    ldr w1, [x1]
    mov w2, #0
    bl rebuild
    LEAVE
1:  ; the ids of the list as it is now
    ADR x19, nlist
    ldr w19, [x19, #4]
    lsl x0, x19, #3
    add x0, x0, #8
    bl _rt_alloc
    mov x20, x0
    mov x21, x0
    ADR x22, lists
    add x22, x22, #MAXP*8
    mov w23, w19
2:  cbz w23, 3f
    sub w23, w23, #1
    ldr x0, [x22, w23, uxtw #3]
    ldr x0, [x0, #RI_ID]
    bl _strdup
    str x0, [x21], #8
    b 2b
3:  bl discover
    mov x0, x20
    mov w1, w19
    mov w2, #0
    bl rebuild
4:  cbz w19, 5f
    sub w19, w19, #1
    ldr x0, [x20, w19, uxtw #3]
    bl _free
    b 4b
5:  mov x0, x20
    bl _free
    LEAVE

FN _rp_count
    ADR x9, nlist
    ldr w0, [x9, w0, uxtw #2]
    ret

FN _rp_info
    ADR x9, nlist
    ldr w10, [x9, w0, uxtw #2]
    ADR x9, lists
    ubfiz x11, x0, #12, #32
    add x9, x9, x11
    mov x0, #0
    cmp w1, w10
    b.hs 1f
    ldr x0, [x9, w1, uxtw #3]
1:  ret

FN _rp_icon
    ENTER 16
    mov x19, x2
    mov x20, x3
    bl _rp_info
    cbz x0, 9f
    CSTR x1, "pack.png"
    mov x2, sp
    bl root_read
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    mov x2, x19
    mov x3, x20
    bl _png_decode
    mov x22, x0
    mov x0, x21
    bl _free
    mov x0, x22
9:  LEAVE

FN _rp_select
    ENTER
    mov w1, w0
    mov w0, #0
    bl take
    cbz x0, 9f
    mov x19, x0
    mov w0, #1
    bl fixed_top
    mov w2, w0
    mov x0, x19
    mov w1, #1
    bl put
    mov w0, #1
9:  LEAVE

FN _rp_unselect
    ENTER
    mov w19, w0
    mov w1, w0
    mov w0, #1
    bl _rp_info
    cbz x0, 9f
    ldr w9, [x0, #RI_FLAGS]
    mov w0, #0
    tbnz w9, #0, 9f
    mov w0, #1
    mov w1, w19
    bl take
    mov w1, #0
    mov w2, #0
    bl put
    mov w0, #1
9:  LEAVE

FN _rp_move
    ENTER
    mov w19, w0
    add w20, w0, w1
    mov w1, w0
    mov w0, #1
    bl _rp_info
    cbz x0, 9f
    ldr w21, [x0, #RI_FLAGS]
    mov w0, #1
    mov w1, w20
    bl _rp_info
    cbz x0, 9f
    ldr w9, [x0, #RI_FLAGS]
    orr w9, w9, w21
    mov w0, #0
    tbnz w9, #1, 9f
    mov w0, #1
    mov w1, w19
    bl take
    mov w1, #1
    mov w2, w20
    bl put
    mov w0, #1
9:  LEAVE

FN _rp_cancel
    ADR x0, chosen
    ADR x1, nchosen
    ldr w1, [x1]
    mov w2, #0
    b rebuild

FN _rp_commit
    ENTER
    bl remember
    mov w19, w0
    cbz w0, 9f
    CSTR x0, "resourcePacks"
    mov w1, #0
    bl opt_write
    CSTR x0, "incompatibleResourcePacks"
    mov w1, #1
    bl opt_write
9:  mov w0, w19
    LEAVE

FN _rp_clear
    ENTER
    mov x0, #0
    mov w1, #0
    mov w2, #0
    bl rebuild
    bl _rp_commit
    LEAVE

FN _rp_servers
    ADR x9, nsrv
    ldr w0, [x9]
    ret

FN _rp_server
    ENTER MAXA*16
    mov x19, x0
    mov w20, w1
    ADR x21, srv
    ADR x22, nsrv
    ldr w23, [x22]
    orr w9, w20, w23
    cbz w9, 8f                      ; none before, none now
    cmp w20, #MAXA
    b.hi 9f
    mov x0, sp
    mov x1, x21
    lsl x2, x23, #4
    bl _memcpy
    mov w24, #0
1:  cmp w24, w20
    b.hs 2f
    add x25, x21, x24, lsl #4
    add x26, x19, x24, lsl #4
    ldr x0, [x26]
    bl _strdup
    str x0, [x25]
    ldr x0, [x26, #8]
    bl _strdup
    str x0, [x25, #8]
    add w24, w24, #1
    b 1b
2:  str w20, [x22]
    bl discover
    ADR x9, pks                     ; is each of them there?
    ADR x10, npk
    ldr w10, [x10]
    mov w24, w20
3:  cbz w10, 4f
    sub w10, w10, #1
    ldr x11, [x9], #8
    ldr w11, [x11, #RI_FLAGS]
    ubfx w11, w11, #2, #1
    sub w24, w24, w11
    b 3b
4:  cbz w24, 5f
    mov x0, x21                     ; no: as it was
    mov w1, w20
    bl rs_free
    mov x0, x21
    mov x1, sp
    lsl x2, x23, #4
    bl _memcpy
    str w23, [x22]
    bl discover
    b 6f
5:  mov x0, sp
    mov w1, w23
    bl rs_free
6:  bl _rp_cancel
    cbnz w24, 9f
8:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; rs_free(x0 RS*, w1 n): their texts
rs_free:
    ENTER
    mov x19, x0
    lsl w20, w1, #1
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x19], #8
    bl _free
    b 1b
2:  LEAVE
