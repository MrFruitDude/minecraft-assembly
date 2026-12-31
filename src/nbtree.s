; A tree of NBT that can be edited, with the paths of /data (NbtPathArgument), comparing, merging and printing. Everything lies
; in one arena that _nt_begin empties, so nothing is freed and a tree is good until the next command. Main thread.
;   _nt_begin(x0 fn): empties the arena. fn is called, and must not come back, when a gigabyte is full
;   _nt_read(const NV*) -> NT*, _nt_parse(bytes, x1 len) -> NT* the root compound or 0. Texts and keys stay in those bytes
;   _nt_snbt(cstr) -> NT* any value of SNBT or 0, _nt_bytes(NT* compound) -> x0 bytes of an unnamed root, x1 length
;   _nt_alloc(x0 bytes) -> x0 room that lives as long as the trees, 16-aligned, not zeroed. Clobbers x9-x11, x17
;   _nt_num(w0 type, x1 value) -> NT* a number: integers as i64, floats as their bits. _nt_str(ptr, x1 len) -> NT* a string
;   _nt_whole(NT* string) -> NT* a copy in which half a surrogate pair is U+FFFD
;   _nt_get(const NT* compound, cstr) -> NT* or 0, _nt_copy(NT*) -> NT* all of it once more
;   _nt_put(NT* compound, cstr key, NT* value): sets it; the value is taken as it is
;   _nt_eq(a, b) -> w0 1 the same type and content, _nt_match(expected, actual or 0) -> w0 compareNbt, partly
;   _nt_merge(NT* target, const NT* source) -> w0 1 when it changed, _nt_deep(NT*, w1 depth) -> w0 1 deeper than 512
;   _nt_double(const NT*) -> w0 1 and d0 when it is a number
;   _nt_text(NT*, w1 NP_*, x2 bytes at most) -> x0 cstr, x1 length: Tag.toString, or with NP_PRETTY the coloured form
; Paths. PA* is a path that was compiled; -1 is an error, then _nt_err has its key and arguments.
;   _nt_path(cstr) -> PA* or 0
;   _nt_all(PA*, NT* root) -> x0 NT*[], w1 how many, or x0 0 and an error: nothing there
;   _nt_set(PA*, root, NT* value) -> w0 how many changed, _nt_remove(PA*, root) -> w0 how many were removed
;   _nt_insert(PA*, root, w2 index, x3 NT*[], w4 n) -> w0 how many lists changed, _nt_mergeat(PA*, root, NT* compound) -> w0
; Rules, below reference/horizon/crates: horizon-client-core/src/nbt_path.rs and snbt.rs, horizon-world/src/snbt_text.rs,
; horizon-core/src/nbt.rs (comparing, lists of mixed types), horizon-client/src/data_cmd.rs (merging).
.include "macros.inc"
.include "nbtree.inc"

.set ARENA, 1<<30               ; of address space; only what is used becomes memory
.set KEEP, 16<<20               ; more than this is given back
.set MAXDEEP, 512

.set TAG_BYTE, 1
.set TAG_SHORT, 2
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_BYTES, 7
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set TAG_LONGS, 12
.set COLLS, 1<<TAG_BYTES | 1<<TAG_LIST | 1<<TAG_INTS | 1<<TAG_LONGS

; of nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

; PA: how many nodes, the text, then the nodes. PN: one of them
.set PA_N, 0
.set PA_TEXT, 8
.set PA_NODE, 16
.set PN_KIND, 0
.set PN_I, 4                    ; [i]
.set PN_KEY, 8                  ; name, as in NBT
.set PN_KL, 16
.set PN_END, 20                 ; where its text ends
.set PN_PAT, 24                 ; NT* {pattern}
.set PN_SIZE, 32
.set PK_CHILD, 0                ; name
.set PK_MCHILD, 1               ; name{pattern}
.set PK_ALL, 2                  ; []
.set PK_INDEX, 3                ; [i]
.set PK_MELEM, 4                ; [{pattern}]
.set PK_MROOT, 5                ; {pattern}

.zerofill __DATA,__bss,nt_base,8,3
.zerofill __DATA,__bss,nt_at,8,3
.zerofill __DATA,__bss,nt_end,8,3
.zerofill __DATA,__bss,nt_full,8,3
.globl _nt_err
.zerofill __DATA,__bss,_nt_err,NE_SIZE,3
; the walk that is going on
.zerofill __DATA,__bss,ds_path,8,3
.zerofill __DATA,__bss,ds_fn,8,3
.zerofill __DATA,__bss,ds_to,4,2
.zerofill __DATA,__bss,ds_make,4,2      ; 0: nothing is made, else the type of what is missing at the end of the path
.zerofill __DATA,__bss,ds_val,8,3       ; what ds_fn needs, and counts
.zerofill __DATA,__bss,ds_vals,8,3
.zerofill __DATA,__bss,ds_n,4,2
.zerofill __DATA,__bss,ds_i,4,2
.zerofill __DATA,__bss,ds_count,4,2
; the text being printed
.zerofill __DATA,__bss,pr_at,8,3
.zerofill __DATA,__bss,pr_end,8,3
.zerofill __DATA,__bss,pr_flags,4,2
.zerofill __DATA,__bss,pr_col,4,2

.macro LD r, sym
    adrp x\r, \sym@PAGE
    ldr x\r, [x\r, \sym@PAGEOFF]
.endm
.macro LDw r, sym
    adrp x\r, \sym@PAGE
    ldr w\r, [x\r, \sym@PAGEOFF]
.endm
.macro ST r, sym                ; clobbers x17
    adrp x17, \sym@PAGE
    str x\r, [x17, \sym@PAGEOFF]
.endm
.macro STw r, sym
    adrp x17, \sym@PAGE
    str w\r, [x17, \sym@PAGEOFF]
.endm
; to \l when the type in \w is a list or an array. Clobbers w16, w17
.macro IFCOLL w, l
    mov w16, #1
    lsl w16, w16, \w
    mov w17, #COLLS
    tst w16, w17
    b.ne \l
.endm
.macro IFNUM w, l               ; to \l when it is a number
    sub w16, \w, #1
    cmp w16, #TAG_DOUBLE
    b.lo \l
.endm

.macro CSTRQ text               ; .quad of a C string
    .section __TEXT,__cstring,cstring_literals
Lq\@: .asciz "\text"
    .section __DATA,__const
    .quad Lq\@
.endm

; ---------------------------------------------------------------- the arena and its nodes

FN _nt_begin
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ST 0, nt_full
    LD 0, nt_base
    cbz x0, 2f
    LD 1, nt_at
    ST 0, nt_at
    sub x1, x1, x0
    mov w9, #KEEP
    cmp x1, x9
    b.ls 9f
    mov w2, #5                          ; MADV_FREE
    bl _madvise
    b 9f
2:  mov x1, #ARENA
    mov w2, #3                          ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                     ; MAP_ANON | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 3f
    ST 0, nt_base
    ST 0, nt_at
    mov x9, #ARENA
    add x9, x0, x9
    ST 9, nt_end
    b 9f
3:  LD 9, nt_full
    blr x9
9:  ldp x29, x30, [sp], #32
    ret

; _nt_swap(x0 u64[4]): the arena in use and the one kept there change places; four zeros are one that _nt_begin makes. What is in
; the other one stays as it is. Leaf: x9-x13
FN _nt_swap
.irp f, nt_base, nt_at, nt_end, nt_full
    ADR x9, \f
    ldr x10, [x9]
    ldr x11, [x0]
    str x11, [x9]
    str x10, [x0], #8
.endr
    ret

; nt_al(x0 bytes) -> x0, 16-aligned, not zeroed. Clobbers x9-x11, x17
FN _nt_alloc
nt_al:
    LD 9, nt_at
    add x10, x0, #15
    and x10, x10, #~15
    LD 11, nt_end
    sub x11, x11, x9
    cmp x10, x11
    b.hi 1f
    add x10, x9, x10
    ST 10, nt_at
    mov x0, x9
    ret
1:  LD 9, nt_full
    blr x9

; nt_new(w0 type, x1 value, w2 n) -> x0 NT* without a key. Clobbers x9-x11, x17
nt_new:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, #NT_SIZE
    bl nt_al
    ldp x9, x1, [sp, #16]
    stp w9, w2, [x0, #NT_TYPE]
    str x1, [x0, #NT_V]
    stp wzr, wzr, [x0, #NT_CAP]
    str xzr, [x0, #NT_KEY]
    ldp x29, x30, [sp], #32
    ret
FN _nt_num
    mov w2, #0
    b nt_new
FN _nt_str
    mov w2, w1
    mov x1, x0
    mov w0, #TAG_STRING
    b nt_new

; the bytes of half a pair are ED A0..BF xx, those of U+FFFD EF BF BD, so the length stays
FN _nt_whole
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w0, [x0, #NT_N]
    bl nt_al
    ldr x9, [sp, #16]
    ldr w2, [x9, #NT_N]
    ldr x9, [x9, #NT_V]
    mov x1, x0
    mov w10, #0
1:  cmp w10, w2
    b.hs 4f
    ldrb w11, [x9, w10, uxtw]
    strb w11, [x1, w10, uxtw]
    add w10, w10, #1
    cmp w11, #0xed
    b.ne 1b
    ldrb w12, [x9, w10, uxtw]
    lsr w13, w12, #4
    cmp w13, #0xa
    b.lo 1b
    b.hi 2f
    add w13, w10, #2                    ; a first half: its second one behind it?
    add w14, w10, #4
    cmp w14, w2
    b.hi 2f
    ldrb w14, [x9, w13, uxtw]
    add w13, w13, #1
    ldrb w15, [x9, w13, uxtw]
    lsr w15, w15, #4
    cmp w14, #0xed
    ccmp w15, #0xb, #0, eq
    b.ne 2f
    mov w14, #5                         ; both stay
3:  ldrb w11, [x9, w10, uxtw]
    strb w11, [x1, w10, uxtw]
    add w10, w10, #1
    subs w14, w14, #1
    b.ne 3b
    b 1b
2:  add x12, x1, w10, uxtw
    mov w11, #0xef
    sturb w11, [x12, #-1]
    mov w11, #0xbf
    strb w11, [x12]
    mov w11, #0xbd
    strb w11, [x12, #1]
    add w10, w10, #2
    b 1b
4:  mov w1, w2
    ldp x29, x30, [sp], #32
    b _nt_str

; nt_head(const NT*) -> x0 a second node with the same content, so that it can have another key. Clobbers x9-x11, x17
nt_head:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, #NT_SIZE
    bl nt_al
    ldr x9, [sp, #16]
    ldp x10, x11, [x9]
    stp x10, x11, [x0]
    ldp x10, x11, [x9, #16]
    stp x10, x11, [x0, #16]
    ldp x29, x30, [sp], #32
    ret

; nt_ins(x0 NT* list or compound, w1 at, x2 NT* child): makes room and puts it there
nt_ins:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ldr w22, [x19, #NT_N]
    ldr w9, [x19, #NT_CAP]
    cmp w22, w9
    b.lo 2f
    lsl w9, w22, #1
    add w9, w9, #4
    str w9, [x19, #NT_CAP]
    lsl x0, x9, #3
    bl nt_al
    ldr x1, [x19, #NT_V]
    str x0, [x19, #NT_V]
    lsl x2, x22, #3
    cbz x2, 2f
    bl _memcpy
2:  ldr x9, [x19, #NT_V]
    add x1, x9, w20, uxtw #3
    add x0, x1, #8
    sub w2, w22, w20
    lsl x2, x2, #3
    add w9, w22, #1
    str w9, [x19, #NT_N]
    mov x22, x1
    cbz x2, 3f
    bl _memmove
3:  str x21, [x22]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; nt_cut(x0 NT* list or compound, w1 at): takes that one out. Leaf
nt_cut:
    ldr w9, [x0, #NT_N]
    ldr x10, [x0, #NT_V]
    sub w9, w9, #1
    str w9, [x0, #NT_N]
1:  cmp w1, w9
    b.hs 2f
    add x11, x10, w1, uxtw #3
    ldr x12, [x11, #8]
    str x12, [x11]
    add w1, w1, #1
    b 1b
2:  ret

; keycmp(x1 key, w2 len, x3 key, w4 len) -> flags of comparing them as Java does, by UTF-16 units: the bytes of NBT's UTF-8 have
; that order but for U+0000, which is C0 80. Leaf, keeps x0-x8
keycmp:
    mov x9, #0
    cmp w2, w4
    csel w10, w2, w4, lo
1:  cmp w9, w10
    b.hs 3f
    ldrb w11, [x1, x9]
    ldrb w12, [x3, x9]
    add x9, x9, #1
    cmp w11, w12
    b.eq 1b
    cmp w11, #0xc0
    csel w11, wzr, w11, eq
    cmp w12, #0xc0
    csel w12, wzr, w12, eq
    cmp w11, w12
    ret
3:  cmp w2, w4
    ret

; nt_find(x0 compound, x1 key, w2 len) -> x0 NT* or 0, w5 where it is or would be. Keeps x1, x2; else clobbers x3-x13
nt_find:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x13, [x0, #NT_V]
    ldr w6, [x0, #NT_N]
    mov w5, #0
1:  cmp w5, w6
    b.hs 8f
    add w7, w5, w6
    lsr w7, w7, #1
    ldr x8, [x13, w7, uxtw #3]
    ldr x3, [x8, #NT_KEY]
    ldr w4, [x8, #NT_KL]
    bl keycmp
    b.eq 7f
    csel w6, w7, w6, lo
    b.lo 1b
    add w5, w7, #1
    b 1b
7:  mov w5, w7
    mov x0, x8
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

; nt_putk(x0 compound, x1 NT* child, its key set) -> x0 the one that was there or 0
nt_putk:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x9, x1
    ldr x1, [x9, #NT_KEY]
    ldr w2, [x9, #NT_KL]
    bl nt_find
    ldp x9, x2, [sp, #16]
    cbz x0, 1f
    ldr x9, [x9, #NT_V]
    str x2, [x9, w5, uxtw #3]
    b 2f
1:  mov x0, x9
    mov w1, w5
    bl nt_ins
    mov x0, #0
2:  ldp x29, x30, [sp], #48
    ret
FN _nt_put
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    mov x0, x1
    bl _strlen
    ldr x9, [sp, #32]
    str w0, [x9, #NT_KL]
    ldp x0, x1, [sp, #16]
    str x1, [x9, #NT_KEY]
    mov x1, x9
    bl nt_putk
    ldp x29, x30, [sp], #48
    ret
FN _nt_get
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr w9, [x0, #NT_TYPE]
    mov x0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    ldr x0, [sp, #24]
    bl _strlen
    mov w2, w0
    ldp x0, x1, [sp, #16]
    bl nt_find
9:  ldp x29, x30, [sp], #32
    ret

FN _nt_copy
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    bl nt_head
    mov x19, x0
    ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    IFCOLL w9, 1f
    b 9f
1:  ldr w20, [x19, #NT_N]
    str w20, [x19, #NT_CAP]
    lsl x0, x20, #3
    bl nt_al
    ldr x21, [x19, #NT_V]
    str x0, [x19, #NT_V]
2:  cbz w20, 9f
    sub w20, w20, #1
    ldr x0, [x21, w20, uxtw #3]
    bl _nt_copy
    ldr x9, [x19, #NT_V]
    str x0, [x9, w20, uxtw #3]
    b 2b
9:  mov x0, x19
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- from bytes and back

FN _nt_read
    ENTER NV_SIZE+NI_SIZE
    mov x19, x0
    ldr w20, [x19, #NV_TYPE]
    mov x1, #0
    mov w2, #0
    cmp w20, #TAG_FLOAT
    b.eq 2f
    cmp w20, #TAG_DOUBLE
    b.eq 3f
    b.lo 1f
    cmp w20, #TAG_STRING
    b.ne 4f
    ldr x1, [x19, #NV_PTR]
    ldr w2, [x19, #NV_COUNT]
    b 4f
1:  bl _nbtr_int
    mov x1, x0
    b 4f
2:  ldr x9, [x19, #NV_PTR]
    ldr w1, [x9]
    rev w1, w1
    b 4f
3:  ldr x9, [x19, #NV_PTR]
    ldr x1, [x9]
    rev x1, x1
4:  mov w0, w20
    bl nt_new
    mov x21, x0
    ldr w9, [x19, #NV_KEYLEN]
    str w9, [x21, #NT_KL]
    ldr x9, [x19, #NV_KEY]
    str x9, [x21, #NT_KEY]
    cmp w20, #TAG_LIST
    b.eq 5f
    cmp w20, #TAG_COMPOUND
    b.eq 5f
    IFCOLL w20, 6f
    b 9f
5:  add x0, sp, #NV_SIZE
    mov x1, x19
    bl _nbtr_iter
51: add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, sp
    bl _nt_read
    mov x1, x0
    mov x0, x21
    cmp w20, #TAG_COMPOUND
    b.ne 52f
    bl nt_putk                          ; the last of two with one key stays
    b 51b
52: mov x2, x1
    ldr w1, [x21, #NT_N]
    bl nt_ins
    b 51b
6:  ldr w22, [x19, #NV_COUNT]           ; an array: a node for each number
    ldr x23, [x19, #NV_PTR]
    mov w24, #0
    lsl x0, x22, #3
    bl nt_al
    str x0, [x21, #NT_V]
    str w22, [x21, #NT_N]
    str w22, [x21, #NT_CAP]
    mov x25, x0
61: cmp w24, w22
    b.hs 9f
    cmp w20, #TAG_INTS
    b.eq 62f
    b.hi 63f
    ldrsb x1, [x23], #1
    mov w0, #TAG_BYTE
    b 64f
62: ldr w1, [x23], #4
    rev w1, w1
    sxtw x1, w1
    mov w0, #TAG_INT
    b 64f
63: ldr x1, [x23], #8
    rev x1, x1
    mov w0, #TAG_LONG
64: mov w2, #0
    bl nt_new
    str x0, [x25, w24, uxtw #3]
    add w24, w24, #1
    b 61b
9:  mov x0, x21
    LEAVE

FN _nt_parse
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_root
    cbz w0, 9f
    add x0, sp, #16
    bl _nt_read
    b 10f
9:  mov x0, #0
10: ldp x29, x30, [sp], #80
    ret

FN _nt_snbt
    ENTER NW_SIZE
    mov x20, x0
    mov x21, #0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    mov x1, sp
    CSTR x2, "v"
    bl _snbt_value
    cbz w0, 8f
    mov x0, sp
    bl _nbtw_end
    ldr x0, [sp, #NW_LEN]
    bl nt_al                            ; the writer's buffer must not outlive this function
    ldr x1, [sp, #NW_BUF]
    ldr x2, [sp, #NW_LEN]
    bl _memcpy
    ldr x1, [sp, #NW_LEN]
    bl _nt_parse
    cbz x0, 8f
    CSTR x1, "v"
    bl _nt_get
    mov x21, x0
    cbz x0, 8f
    str wzr, [x21, #NT_KL]
    str xzr, [x21, #NT_KEY]
8:  mov x0, sp
    bl _nbtw_free
    mov x0, x21
    LEAVE

; wr(x0 bytes, x1 n): appends to what lies at the end of the arena
wr:
    LD 9, nt_at
    LD 11, nt_end
    sub x11, x11, x9
    cmp x1, x11
    b.hi 2f
    add x10, x9, x1
    ST 10, nt_at
1:  cbz x1, 3f
    ldrb w10, [x0], #1
    strb w10, [x9], #1
    sub x1, x1, #1
    b 1b
2:  LD 9, nt_full
    blr x9
3:  ret
; wrn(x0 value, w1 bytes): a number, big-endian
wrn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    rev x0, x0
    str x0, [sp, #16]
    mov w9, #8
    sub w9, w9, w1
    add x0, sp, #16
    add x0, x0, x9
    uxtw x1, w1
    bl wr
    ldp x29, x30, [sp], #32
    ret

FN _nt_bytes
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    LD 20, nt_at
    mov x0, #TAG_COMPOUND
    mov w1, #1
    bl wrn
    mov x0, #0
    mov w1, #2
    bl wrn
    mov x0, x19
    bl wrval
    LD 1, nt_at
    sub x19, x1, x20
    add x1, x1, #15                     ; aligned again for the next node
    and x1, x1, #~15
    ST 1, nt_at
    mov x0, x20
    mov x1, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; wrval(x0 NT*): what it holds
.section __TEXT,__const
nt_bytes: .byte 0, 1, 2, 4, 8, 4, 8, 0
.text
wrval:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    ldp w20, w21, [x19, #NT_TYPE]
    cmp w20, #TAG_DOUBLE
    b.hi 1f
    ADR x9, nt_bytes
    ldrb w1, [x9, w20, uxtw]
    ldr x0, [x19, #NT_V]
    bl wrn
    b 9f
1:  cmp w20, #TAG_STRING
    b.ne 2f
    mov w0, w21
    mov w1, #2
    bl wrn
    ldr x0, [x19, #NT_V]
    mov w1, w21
    bl wr
    b 9f
2:  mov w22, #0
    cmp w20, #TAG_COMPOUND
    b.ne 4f
3:  cmp w22, w21                        ; entries: type, name, content
    b.hs 31f
    ldr x9, [x19, #NT_V]
    ldr x23, [x9, w22, uxtw #3]
    ldr w0, [x23, #NT_TYPE]
    mov w1, #1
    bl wrn
    ldr w0, [x23, #NT_KL]
    mov w1, #2
    bl wrn
    ldr x0, [x23, #NT_KEY]
    ldr w1, [x23, #NT_KL]
    bl wr
    mov x0, x23
    bl wrval
    add w22, w22, #1
    b 3b
31: mov x0, #0
    mov w1, #1
    bl wrn
    b 9f
4:  mov w23, #0                         ; a list or an array
    cmp w20, #TAG_LIST
    b.ne 5f
    mov x0, x19
    bl listtype
    mov w23, w0
    mov w1, #1
    bl wrn
5:  mov w0, w21
    mov w1, #4
    bl wrn
6:  cmp w22, w21
    b.hs 9f
    ldr x9, [x19, #NT_V]
    ldr x20, [x9, w22, uxtw #3]
    add w22, w22, #1
    cmp w23, #TAG_COMPOUND
    b.ne 7f
    ldr w9, [x20, #NT_TYPE]             ; {"": it} for what is no compound among compounds, and for one that looks like that
    cmp w9, #TAG_COMPOUND
    b.ne 61f
    ldr w9, [x20, #NT_N]
    cmp w9, #1
    b.ne 7f
    ldr x9, [x20, #NT_V]
    ldr x9, [x9]
    ldr w9, [x9, #NT_KL]
    cbnz w9, 7f
61: ldr w0, [x20, #NT_TYPE]
    mov w1, #1
    bl wrn
    mov x0, #0
    mov w1, #2
    bl wrn
    mov x0, x20
    bl wrval
    mov x0, #0
    mov w1, #1
    bl wrn
    b 6b
7:  mov x0, x20
    bl wrval
    b 6b
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr x23, [sp, #48]
    ldp x29, x30, [sp], #64
    ret
; listtype(x0 NT* list) -> w0 the type its elements are written as: their own, or compounds when they differ. Leaf
listtype:
    ldr w9, [x0, #NT_N]
    ldr x10, [x0, #NT_V]
    mov w0, #0
    cbz w9, 2f
    ldr x11, [x10], #8
    ldr w0, [x11, #NT_TYPE]
1:  subs w9, w9, #1
    b.eq 2f
    ldr x11, [x10], #8
    ldr w11, [x11, #NT_TYPE]
    cmp w11, w0
    b.eq 1b
    mov w0, #TAG_COMPOUND
2:  ret

; ---------------------------------------------------------------- comparing, merging, numbers

FN _nt_eq
nt_eq:
    ldp w9, w10, [x0, #NT_TYPE]
    ldp w11, w12, [x1, #NT_TYPE]
    cmp w9, w11
    b.ne 8f
    cmp w9, #TAG_DOUBLE
    b.hi 1f
    ldr x9, [x0, #NT_V]
    ldr x10, [x1, #NT_V]
    cmp x9, x10
    cset w0, eq
    ret
1:  cmp w10, w12
    b.ne 8f
    cbz w10, 7f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w21, w10
    mov w22, w9
    ldr x19, [x0, #NT_V]
    ldr x20, [x1, #NT_V]
    cmp w9, #TAG_STRING
    b.ne 2f
    mov x0, x19
    mov x1, x20
    mov w2, w21
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    b 9f
2:  ldr x0, [x19], #8                   ; entries lie in the order of their keys
    ldr x5, [x20], #8
    cmp w22, #TAG_COMPOUND
    b.ne 3f
    ldr x1, [x0, #NT_KEY]
    ldr w2, [x0, #NT_KL]
    ldr x3, [x5, #NT_KEY]
    ldr w4, [x5, #NT_KL]
    bl keycmp
    mov w9, #0
    b.ne 4f
3:  mov x1, x5
    bl _nt_eq
    mov w9, w0
4:  mov w0, w9
    cbz w0, 9f
    subs w21, w21, #1
    b.ne 2b
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

FN _nt_match
    cbz x1, 8b
    ldp w9, w10, [x0, #NT_TYPE]
    ldp w11, w12, [x1, #NT_TYPE]
    cmp w9, w11
    b.ne 8b
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    cmp w9, #TAG_LIST
    b.ne nt_eq
    cbnz w10, 1f
    cmp w12, #0                         ; an empty list only fits an empty one
    cset w0, eq
    ret
1:  cmp w12, w10
    b.lo 8b
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x20, x1
    ldr x19, [x0, #NT_V]
    mov w21, w10
    mov w22, w9
2:  cbz w21, 7f
    sub w21, w21, #1
    ldr x23, [x19], #8
    cmp w22, #TAG_COMPOUND
    b.ne 3f
    mov x0, x20
    ldr x1, [x23, #NT_KEY]
    ldr w2, [x23, #NT_KL]
    bl nt_find
    mov x1, x0
    mov x0, x23
    bl _nt_match
    cbnz w0, 2b
    b 9f
3:  mov w24, #0                         ; any element will do, also for two that are asked for
4:  ldr w9, [x20, #NT_N]
    mov w0, #0
    cmp w24, w9
    b.hs 9f
    ldr x9, [x20, #NT_V]
    ldr x1, [x9, w24, uxtw #3]
    add w24, w24, #1
    mov x0, x23
    bl _nt_match
    cbz w0, 4b
    b 2b
7:  mov w0, #1
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

FN _nt_merge
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov w22, #0
1:  ldr w9, [x20, #NT_N]
    cmp w22, w9
    b.hs 9f
    ldr x9, [x20, #NT_V]
    ldr x23, [x9, w22, uxtw #3]
    add w22, w22, #1
    mov x0, x19
    ldr x1, [x23, #NT_KEY]
    ldr w2, [x23, #NT_KL]
    bl nt_find
    mov x24, x0
    cbz x24, 2f
    ldr w9, [x24, #NT_TYPE]
    ldr w10, [x23, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    ccmp w10, #TAG_COMPOUND, #0, eq
    b.ne 11f
    mov x1, x23
    bl _nt_merge
    orr w21, w21, w0
    b 1b
11: mov x1, x23
    bl _nt_eq
    cbnz w0, 1b
2:  mov x0, x23
    bl _nt_copy                         ; what is merged next may change this one
    mov x1, x0
    mov x0, x19
    bl nt_putk
    mov w21, #1
    b 1b
9:  mov w0, w21
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

FN _nt_deep
    cmp w1, #MAXDEEP
    b.hs 3f
    ldr w9, [x0, #NT_TYPE]
    sub w9, w9, #TAG_LIST               ; lists and compounds; arrays only have numbers
    cmp w9, #1
    b.hi 4f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ldr w19, [x0, #NT_N]
    ldr x20, [x0, #NT_V]
    add w21, w1, #1
    mov w0, #0
1:  cbz w19, 2f
    sub w19, w19, #1
    ldr x0, [x20], #8
    mov w1, w21
    bl _nt_deep
    cbz w0, 1b
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
3:  mov w0, #1
    ret
4:  mov w0, #0
    ret

FN _nt_double
    ldr w9, [x0, #NT_TYPE]
    ldr x10, [x0, #NT_V]
    mov w0, #1
    cmp w9, #TAG_FLOAT
    b.eq 1f
    cmp w9, #TAG_DOUBLE
    b.eq 2f
    b.hi 3f
    scvtf d0, x10
    ret
1:  fmov s0, w10
    fcvt d0, s0
    ret
2:  fmov d0, x10
    ret
3:  mov w0, #0
    ret

; conv(x0 const NT* number, w1 type of the list or array it goes into) -> x0 a node for it: in a list it stays as it is, an array
; narrows it. NumericTag.byteValue and so on: whole numbers keep their low bits, the others are rounded down and stay in range
conv:
    cmp w1, #TAG_LIST
    b.eq nt_head
    ldr w9, [x0, #NT_TYPE]
    ldr x2, [x0, #NT_V]
    cmp w9, #TAG_FLOAT
    b.lo 4f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nt_double
    ldp x29, x30, [sp], #16
    fcvtms x2, d0
    cmp w1, #TAG_LONGS
    b.eq 4f
    mov w9, #127
    MOV32 w10, 0x7fffffff
    cmp w1, #TAG_INTS
    csel w9, w10, w9, eq
    cmp x2, x9
    csel x2, x2, x9, lt
    mvn x9, x9
    cmp x2, x9
    csel x2, x2, x9, gt
4:  mov w0, #TAG_LONG
    cmp w1, #TAG_LONGS
    b.eq 6f
    mov w0, #TAG_INT
    cmp w1, #TAG_INTS
    b.eq 5f
    mov w0, #TAG_BYTE
    sxtb x2, w2
    b 6f
5:  sxtw x2, w2
6:  mov x1, x2
    mov w2, #0
    b nt_new

; ---------------------------------------------------------------- paths

; fail(x0 key, w1 how many arguments, w2 0 cstr 1 i64, x3, x4) -> x0 -1: into _nt_err. Leaf
fail:
    ADR x9, _nt_err
    str x0, [x9, #NE_KEY]
    stp w1, w2, [x9, #NE_N]
    stp x3, x4, [x9, #NE_A]
    mov x0, #-1
    ret
; missing(x0 PN*) -> x0 -1: nothing there, with the path up to this node
missing:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ldr w20, [x0, #PN_END]
    add x0, x20, #1
    bl nt_al
    mov x19, x0
    LD 1, ds_path
    ldr x1, [x1, #PA_TEXT]
    mov x2, x20
    bl _memcpy
    strb wzr, [x19, x20]
    CSTR x0, "arguments.nbtpath.nothing_found"
    mov w1, #1
    mov w2, #0
    mov x3, x19
    bl fail
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
toodeep:
    CSTR x0, "arguments.nbtpath.too_deep"
    mov w1, #0
    b fail

; _nt_path(cstr) -> PA* or 0. command.s has checked the text already and reports what is wrong with it
FN _nt_path
    ENTER 16
    mov x19, x0
    bl _strlen
    mov x20, x0
    lsl x0, x20, #5                     ; no node is shorter than a byte
    add x0, x0, #PA_NODE
    bl nt_al
    mov x21, x0
    str x19, [x21, #PA_TEXT]
    add x22, x21, #PA_NODE
    mov x23, x19                        ; where it reads
    mov w24, #0
1:  ldrb w9, [x23]
    cbz w9, 8f
    stp wzr, wzr, [x22, #PN_KIND]
    str xzr, [x22, #PN_KEY]
    str wzr, [x22, #PN_KL]
    str xzr, [x22, #PN_PAT]
    cmp w9, #'['
    b.eq 4f
    cmp w9, #'{'
    b.eq 3f
    ; a name, in quotes or up to a character that ends it
    mov x0, x20
    add x0, x0, #1
    bl nt_al                            ; the name without its quotes
    mov x25, x0
    mov x10, x0
    ldrb w11, [x23]
    cmp w11, #'"'
    b.eq 21f
    cmp w11, #'\''
    b.eq 21f
2:  ldrb w9, [x23]
    cbz w9, 23f
    ADR x12, nt_stops
20: ldrb w13, [x12], #1
    cbz w13, 201f
    cmp w13, w9
    b.eq 23f
    b 20b
201: strb w9, [x10], #1
    add x23, x23, #1
    b 2b
21: add x23, x23, #1
22: ldrb w9, [x23], #1
    cbz w9, 9f
    cmp w9, w11
    b.eq 23f
    cmp w9, #'\\'
    b.ne 221f
    ldrb w9, [x23], #1
    cbz w9, 9f
221: strb w9, [x10], #1
    b 22b
23: cmp x10, x25
    b.eq 9f
    strb wzr, [x10]
    sub x26, x10, x25
    add x26, x26, x26, lsl #1           ; NBT's own UTF-8 needs at most three bytes for two
    mov x0, x26
    bl nt_al
    str x0, [x22, #PN_KEY]
    mov x1, x25
    mov x2, x26
    bl _nbt_mutf8
    str w0, [x22, #PN_KL]
    ldrb w9, [x23]
    cmp w9, #'{'
    b.ne 7f
    mov w9, #PK_MCHILD
    str w9, [x22, #PN_KIND]
    b 31f
3:  mov w9, #PK_MROOT
    str w9, [x22, #PN_KIND]
31: bl pattern
    cbz x0, 9f
    str x0, [x22, #PN_PAT]
    b 7f
4:  ldrb w9, [x23, #1]!
    cmp w9, #'{'
    b.eq 5f
    mov w10, #PK_ALL
    cmp w9, #']'
    b.eq 6f
    mov x0, x23
    mov x1, sp
    mov w2, #10
    bl _strtol
    ldr x9, [sp]
    cmp x9, x23
    b.eq 9f
    mov x23, x9
    str w0, [x22, #PN_I]
    mov w10, #PK_INDEX
    b 6f
5:  bl pattern
    cbz x0, 9f
    str x0, [x22, #PN_PAT]
    mov w10, #PK_MELEM
6:  str w10, [x22, #PN_KIND]
    ldrb w9, [x23], #1
    cmp w9, #']'
    b.ne 9f
7:  sub x9, x23, x19
    str w9, [x22, #PN_END]
    add x22, x22, #PN_SIZE
    add w24, w24, #1
    ldrb w9, [x23]
    cmp w9, #'.'
    cinc x23, x23, eq
    b 1b
8:  str w24, [x21, #PA_N]
    mov x0, x21
    LEAVE
9:  mov x0, #0
    LEAVE
.section __TEXT,__const
nt_stops: .asciz " \"'[].{}"
.text

; pattern(x23 at a {) -> x0 NT* of the compound that begins there or 0, x23 behind it
pattern:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x23
    mov w9, #0                          ; depth
    mov w10, #0                         ; the quote it is in
1:  ldrb w11, [x23]
    cbz w11, 8f
    add x23, x23, #1
    cbz w10, 3f
    cmp w11, #'\\'
    b.ne 2f
    ldrb w11, [x23]
    cbz w11, 8f
    add x23, x23, #1
    b 1b
2:  cmp w11, w10
    csel w10, wzr, w10, eq
    b 1b
3:  cmp w11, #'"'
    mov w12, #'\''
    ccmp w11, w12, #4, ne
    csel w10, w11, w10, eq
    b.eq 1b
    cmp w11, #'{'
    mov w12, #'['
    ccmp w11, w12, #4, ne
    cinc w9, w9, eq
    b.eq 1b
    cmp w11, #'}'
    mov w12, #']'
    ccmp w11, w12, #4, ne
    b.ne 1b
    subs w9, w9, #1
    b.ne 1b
    sub x20, x23, x19
    add x0, x20, #1
    bl nt_al
    mov x1, x19
    mov x19, x0
    mov x2, x20
    bl _memcpy
    strb wzr, [x19, x20]
    mov x0, x19
    bl _nt_snbt
    cbz x0, 9f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    csel x0, x0, xzr, eq
    b 9f
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; index(x0 NT* list, w1 i) -> w0 the element [i] is, or -1. Leaf
index:
    ldr w9, [x0, #NT_N]
    sxtw x1, w1
    add x10, x1, x9
    cmp x1, #0
    csel x1, x10, x1, lt
    cmp x1, x9
    csinv w0, w1, wzr, lo
    ret

; _nt_all(PA*, NT* root) -> x0 NT*[], w1 how many
FN _nt_all
    ENTER
    ST 0, ds_path
    ldr w20, [x0, #PA_N]
    add x19, x0, #PA_NODE
    mov x21, x1
    mov x0, #8
    bl nt_al
    str x21, [x0]
    mov x21, x0
    mov w22, #1
1:  cbz w20, 9f
    ; the next list grows at the end of the arena: nothing here takes from it before the list is finished
    LD 23, nt_at
    mov x24, x23
2:  cbz w22, 7f
    sub w22, w22, #1
    ldr x25, [x21], #8
    ldp w9, w10, [x25, #NT_TYPE]
    ldr w11, [x19, #PN_KIND]
    cmp w11, #PK_MROOT
    b.eq 5f
    cmp w11, #PK_MELEM
    b.eq 4f
    cmp w11, #PK_ALL
    b.hs 3f
    cmp w9, #TAG_COMPOUND               ; name, name{..}
    b.ne 2b
    mov x0, x25
    ldr x1, [x19, #PN_KEY]
    ldr w2, [x19, #PN_KL]
    bl nt_find
    mov x25, x0
    cbz x0, 2b
    ldr w11, [x19, #PN_KIND]
    cbz w11, 6f
    b 51f
3:  IFCOLL w9, 31f
    b 2b
31: cmp w11, #PK_ALL
    b.ne 33f
    ldr x26, [x25, #NT_V]
    mov w27, w10
32: cbz w27, 2b
    sub w27, w27, #1
    ldr x0, [x26], #8
    bl found
    b 32b
33: mov x0, x25
    ldr w1, [x19, #PN_I]
    bl index
    tbnz w0, #31, 2b
    ldr x9, [x25, #NT_V]
    ldr x25, [x9, w0, uxtw #3]
    b 6f
4:  cmp w9, #TAG_LIST
    b.ne 2b
    ldr x26, [x25, #NT_V]
    mov w27, w10
41: cbz w27, 2b
    sub w27, w27, #1
    ldr x25, [x26], #8
    ldr x0, [x19, #PN_PAT]
    mov x1, x25
    bl _nt_match
    cbz w0, 41b
    mov x0, x25
    bl found
    b 41b
5:  cmp w9, #TAG_COMPOUND
    b.ne 2b
51: ldr x0, [x19, #PN_PAT]
    mov x1, x25
    bl _nt_match
    cbz w0, 2b
6:  mov x0, x25
    bl found
    b 2b
7:  mov x21, x23
    sub x22, x24, x23
    lsr x22, x22, #3
    add x9, x24, #15
    and x9, x9, #~15
    ST 9, nt_at
    cbz w22, 8f
    add x19, x19, #PN_SIZE
    sub w20, w20, #1
    b 1b
8:  mov x0, x19
    bl missing
    mov x0, #0
    mov w1, #0
    LEAVE
9:  mov x0, x21
    mov w1, w22
    LEAVE
; found(x0 NT*; x24 where the list ends)
found:
    LD 9, nt_end
    sub x9, x9, x24
    cmp x9, #64
    b.lo 1f
    str x0, [x24], #8
    ret
1:  LD 9, nt_full
    blr x9

; walk(w0 node, x1 NT* here) -> w0 0, or -1 an error: goes along the path to node ds_to and calls ds_fn(x0 NT*) for all it
; comes to -> w0 0 or -1. With ds_make what is missing is made on the way (getOrCreateParents, getOrCreate)
walk:
    LDw 9, ds_to
    cmp w0, w9
    b.lo 1f
    LD 9, ds_fn
    mov x0, x1
    br x9
1:  ENTER
    mov w19, w0
    mov x20, x1
    LD 9, ds_path
    ldr w21, [x9, #PA_N]
    add x22, x9, #PA_NODE
    ubfiz x10, x19, #5, #32
    add x22, x22, x10
    add w19, w19, #1                    ; the next node
    mov w23, #0                         ; found something
    LDw 24, ds_make
    cbz w24, 2f
    cmp w19, w21                        ; what is made here is what the next node looks into
    b.hs 2f
    ldr w9, [x22, #PN_SIZE + PN_KIND]
    mov w24, #TAG_COMPOUND
    sub w9, w9, #PK_ALL
    cmp w9, #PK_MELEM - PK_ALL
    mov w10, #TAG_LIST
    csel w24, w10, w24, ls
2:  ldr w25, [x20, #NT_TYPE]
    ldr w9, [x22, #PN_KIND]
    cmp w9, #PK_ALL
    b.eq 5f
    cmp w9, #PK_INDEX
    b.eq 6f
    cmp w9, #PK_MELEM
    b.eq 7f
    cmp w25, #TAG_COMPOUND
    b.ne 8f
    mov x26, x20
    cmp w9, #PK_MROOT
    b.eq 41f
    mov x0, x20                         ; name, name{..}
    ldr x1, [x22, #PN_KEY]
    ldr w2, [x22, #PN_KL]
    bl nt_find
    mov x26, x0
    ldr w9, [x22, #PN_KIND]
    cbnz x0, 4f
    cbz w24, 8f
    cbnz w9, 3f
    mov w0, w24
    mov x1, #0
    mov w2, #0
    bl nt_new
    b 31f
3:  ldr x0, [x22, #PN_PAT]
    bl _nt_copy
31: mov x26, x0
    ldr x9, [x22, #PN_KEY]
    str x9, [x0, #NT_KEY]
    ldr w9, [x22, #PN_KL]
    str w9, [x0, #NT_KL]
    mov x1, x0
    mov x0, x20
    bl nt_putk
    b 42f
4:  cbz w9, 42f
41: ldr x0, [x22, #PN_PAT]
    mov x1, x26
    bl _nt_match
    cbz w0, 8f
42: mov x0, x26
    bl step
    b 8f
5:  IFCOLL w25, 51f
    b 8f
51: ldr w27, [x20, #NT_N]
    mov w28, #0
    cbnz w27, 52f
    cbz w24, 8f
    cmp w25, #TAG_LIST                  ; what is made is no number, so an array does not take it
    b.ne 8f
    mov w0, w24
    mov x1, #0
    mov w2, #0
    bl nt_new
    mov x2, x0
    mov x0, x20
    mov w1, #0
    bl nt_ins
    mov w27, #1
52: cmp w28, w27
    b.hs 8f
    ldr x9, [x20, #NT_V]
    ldr x0, [x9, w28, uxtw #3]
    add w28, w28, #1
    bl step
    b 52b
6:  IFCOLL w25, 61f
    b 8f
61: mov x0, x20
    ldr w1, [x22, #PN_I]
    bl index
    tbnz w0, #31, 8f
    ldr x9, [x20, #NT_V]
    ldr x0, [x9, w0, uxtw #3]
    bl step
    b 8f
7:  cmp w25, #TAG_LIST
    b.ne 8f
    ldr w27, [x20, #NT_N]
    mov w28, #0
71: cmp w28, w27
    b.hs 72f
    ldr x9, [x20, #NT_V]
    ldr x26, [x9, w28, uxtw #3]
    add w28, w28, #1
    ldr x0, [x22, #PN_PAT]
    mov x1, x26
    bl _nt_match
    cbz w0, 71b
    mov x0, x26
    bl step
    b 71b
72: cbnz w23, 8f
    cbz w24, 8f
    ldr x0, [x22, #PN_PAT]
    bl _nt_copy
    mov x26, x0
    mov x2, x0
    mov x0, x20
    mov w1, w27
    bl nt_ins
    mov x0, x26
    bl step
8:  mov w0, #0
    cbnz w23, 9f
    cmp w19, w21                        ; at the end of the path nothing is no error: it only changes nothing
    b.hs 9f
    mov x0, x22
    bl missing
9:  LEAVE
; step(x0 NT*): goes on from there. walk ends with its error
step:
    stp x29, x30, [sp, #-16]!
    mov w23, #1
    mov x1, x0
    mov w0, w19
    bl walk
    ldp x29, x30, [sp], #16
    tbnz w0, #31, 9b
    ret

; begin(x0 PA*, x2 fn, w3 1 = up to the node before the last, w4 what is made) -> w0 how many nodes it has
begin:
    ST 0, ds_path
    ST 2, ds_fn
    ldr w0, [x0, #PA_N]
    sub w9, w0, w3
    STw 9, ds_to
    STw 4, ds_make
    STw zr, ds_count
    ret
; last() -> x1 the last PN*. Leaf
last:
    LD 9, ds_path
    ldr w10, [x9, #PA_N]
    add x1, x9, x10, lsl #5
    sub x1, x1, #PN_SIZE - PA_NODE
    ret
; add(w0): more has changed. Leaf
add:
    LDw 9, ds_count
    add w9, w9, w0
    STw 9, ds_count
    ret

FN _nt_set
    ENTER
    mov x19, x0
    mov x20, x1
    ST 2, ds_val
    mov x0, x2
    ldr w1, [x19, #PA_N]
    bl _nt_deep
    cbz w0, 1f
    bl toodeep
    LEAVE
1:  mov x0, x19
    ADR x2, set1
    mov w3, #1
    mov w4, #TAG_COMPOUND
    bl begin
    cbz w0, 9f
    mov w0, #0
    mov x1, x20
    bl walk
    tbnz w0, #31, 9f
    LDw 0, ds_count
9:  LEAVE

; set1(x0 NT* the parent) -> w0 0: the last node of the path gets a copy of ds_val there (setTag)
set1:
    ENTER
    mov x19, x0
    LD 20, ds_val
    bl last
    mov x21, x1
    ldr w22, [x19, #NT_TYPE]
    ldr w9, [x21, #PN_KIND]
    cmp w9, #PK_MROOT
    b.eq 8f
    cmp w9, #PK_ALL
    b.eq 3f
    cmp w9, #PK_INDEX
    b.eq 5f
    cmp w9, #PK_MELEM
    b.eq 6f
    cmp w22, #TAG_COMPOUND              ; name, name{..}
    b.ne 8f
    mov x0, x19
    ldr x1, [x21, #PN_KEY]
    ldr w2, [x21, #PN_KL]
    bl nt_find
    mov x23, x0
    ldr w9, [x21, #PN_KIND]
    cbz w9, 1f
    mov x1, x0
    ldr x0, [x21, #PN_PAT]
    bl _nt_match
    cbz w0, 8f
1:  cbz x23, 2f
    mov x0, x23
    mov x1, x20
    bl _nt_eq
    cbnz w0, 8f
2:  mov x0, x20
    bl nt_head
    ldr x9, [x21, #PN_KEY]
    str x9, [x0, #NT_KEY]
    ldr w9, [x21, #PN_KL]
    str w9, [x0, #NT_KL]
    mov x1, x0
    mov x0, x19
    bl nt_putk
    b 7f
3:  IFCOLL w22, 31f                     ; []
    b 8f
31: ldr w23, [x19, #NT_N]
    cbnz w23, 32f
    bl takes
    cbz w0, 7f                          ; counts, though an array does not take it
    bl value
    mov x2, x0
    mov x0, x19
    mov w1, #0
    bl nt_ins
    b 7f
32: mov w24, #0                         ; which differ, before they are numbers of an array
    mov w25, #0
33: ldr x9, [x19, #NT_V]
    ldr x0, [x9, w25, uxtw #3]
    mov x1, x20
    bl _nt_eq
    eor w0, w0, #1
    add w24, w24, w0
    add w25, w25, #1
    cmp w25, w23
    b.lo 33b
    cbz w24, 8f
    str wzr, [x19, #NT_N]
    bl takes
    cbz w0, 8f                          ; the array is empty now and nothing counts
34: bl value
    mov x2, x0
    mov x0, x19
    ldr w1, [x19, #NT_N]
    bl nt_ins
    subs w23, w23, #1
    b.ne 34b
    mov w0, w24
    b 71f
5:  IFCOLL w22, 51f                     ; [i]
    b 8f
51: mov x0, x19
    ldr w1, [x21, #PN_I]
    bl index
    tbnz w0, #31, 8f
    mov w23, w0
    ldr x9, [x19, #NT_V]
    ldr x0, [x9, w23, uxtw #3]
    mov x1, x20
    bl _nt_eq
    cbnz w0, 8f
    bl takes
    cbz w0, 8f
    bl value
    ldr x9, [x19, #NT_V]
    str x0, [x9, w23, uxtw #3]
    b 7f
6:  cmp w22, #TAG_LIST                  ; [{..}]
    b.ne 8f
    ldr w23, [x19, #NT_N]
    mov w24, #0
    mov w25, #0
    cbnz w23, 61f
    bl value
    mov x2, x0
    mov x0, x19
    mov w1, #0
    bl nt_ins
    b 7f
61: ldr x9, [x19, #NT_V]
    ldr x26, [x9, w25, uxtw #3]
    ldr x0, [x21, #PN_PAT]
    mov x1, x26
    bl _nt_match
    cbz w0, 62f
    mov x0, x26
    mov x1, x20
    bl _nt_eq
    cbnz w0, 62f
    bl value
    ldr x9, [x19, #NT_V]
    str x0, [x9, w25, uxtw #3]
    add w24, w24, #1
62: add w25, w25, #1
    cmp w25, w23
    b.lo 61b
    mov w0, w24
    b 71f
7:  mov w0, #1
71: bl add
8:  mov w0, #0
    LEAVE
; takes(x20 NT*, w22 type of a list or array) -> w0 1 when it may have that as an element: lists all, arrays numbers. Leaf
takes:
    mov w0, #1
    cmp w22, #TAG_LIST
    b.eq 1f
    ldr w9, [x20, #NT_TYPE]
    IFNUM w9, 1f
    mov w0, #0
1:  ret
; value(x20 NT*, w22 as above) -> x0 the node to put in
value:
    mov x0, x20
    mov w1, w22
    b conv

FN _nt_remove
    ENTER
    mov x20, x1
    ADR x2, remove1
    mov w3, #1
    mov w4, #0
    bl begin
    cbz w0, 9f
    mov w0, #0
    mov x1, x20
    bl walk                             ; an error here only means that there is nothing more
    LDw 0, ds_count
9:  LEAVE
; remove1(x0 NT* the parent) -> w0 0 (removeTag)
remove1:
    ENTER
    mov x19, x0
    bl last
    mov x21, x1
    ldr w22, [x19, #NT_TYPE]
    ldr w9, [x21, #PN_KIND]
    cmp w9, #PK_MROOT
    b.eq 8f
    cmp w9, #PK_ALL
    b.eq 3f
    cmp w9, #PK_INDEX
    b.eq 4f
    cmp w9, #PK_MELEM
    b.eq 5f
    cmp w22, #TAG_COMPOUND
    b.ne 8f
    mov x0, x19
    ldr x1, [x21, #PN_KEY]
    ldr w2, [x21, #PN_KL]
    bl nt_find
    cbz x0, 8f
    mov w23, w5
    ldr w9, [x21, #PN_KIND]
    cbz w9, 2f
    mov x1, x0
    ldr x0, [x21, #PN_PAT]
    bl _nt_match
    cbz w0, 8f
2:  mov x0, x19
    mov w1, w23
    bl nt_cut
    mov w0, #1
    b 7f
3:  IFCOLL w22, 31f
    b 8f
31: ldr w0, [x19, #NT_N]
    str wzr, [x19, #NT_N]
    b 7f
4:  IFCOLL w22, 41f
    b 8f
41: mov x0, x19
    ldr w1, [x21, #PN_I]
    bl index
    tbnz w0, #31, 8f
    mov w23, w0
    b 2b
5:  cmp w22, #TAG_LIST
    b.ne 8f
    ldr w23, [x19, #NT_N]
    mov w24, #0                         ; read, kept
    mov w25, #0
51: cmp w24, w23
    b.hs 52f
    ldr x9, [x19, #NT_V]
    ldr x26, [x9, w24, uxtw #3]
    add w24, w24, #1
    ldr x0, [x21, #PN_PAT]
    mov x1, x26
    bl _nt_match
    cbnz w0, 51b
    ldr x9, [x19, #NT_V]
    str x26, [x9, w25, uxtw #3]
    add w25, w25, #1
    b 51b
52: str w25, [x19, #NT_N]
    sub w0, w23, w25
7:  bl add
8:  mov w0, #0
    LEAVE

FN _nt_insert
    ENTER
    mov x19, x0
    mov x20, x1
    STw 2, ds_i
    ST 3, ds_vals
    STw 4, ds_n
    mov x21, x3
    mov w22, w4
1:  cbz w22, 2f
    sub w22, w22, #1
    ldr x0, [x21], #8
    ldr w1, [x19, #PA_N]
    bl _nt_deep
    cbz w0, 1b
    bl toodeep
    LEAVE
2:  mov w4, #TAG_LIST
    ADR x2, insert1
3:  mov x0, x19                         ; for _nt_mergeat too
    mov w3, #0
    bl begin
    mov w0, #0
    mov x1, x20
    bl walk
    tbnz w0, #31, 9f
    LDw 0, ds_count
9:  LEAVE
FN _nt_mergeat
    ENTER
    mov x19, x0
    mov x20, x1
    ST 2, ds_val
    mov w4, #TAG_COMPOUND
    ADR x2, merge1
    b 3b

; insert1(x0 NT* what is there) -> w0 0 or -1: the values go into it
insert1:
    ENTER
    mov x19, x0
    ldr w22, [x19, #NT_TYPE]
    IFCOLL w22, 1f
    mov w1, #0
    mov x2, #0
    bl _nt_text
    mov x3, x0
    CSTR x0, "commands.data.modify.expected_list"
    b 7f
1:  LDw 9, ds_i
    sxtw x23, w9
    ldr w10, [x19, #NT_N]
    add x11, x23, x10
    add x11, x11, #1
    cmp x23, #0
    csel x23, x11, x23, lt
    LD 24, ds_vals
    LDw 25, ds_n
    mov w26, #0
2:  cbz w25, 3f
    sub w25, w25, #1
    ldr x20, [x24], #8
    bl takes
    cbz w0, 2b
    ldr w9, [x19, #NT_N]
    cmp x23, x9
    b.hi 6f                             ; also below 0
    bl value
    mov x2, x0
    mov x0, x19
    mov w1, w23
    bl nt_ins
    add x23, x23, #1
    mov w26, #1
    b 2b
3:  mov w0, w26
    bl add
    mov w0, #0
    LEAVE
6:  CSTR x0, "commands.data.modify.invalid_index"
    sxtw x3, w23
    mov w2, #1
    b 8f
7:  mov w2, #0
8:  mov w1, #1
    bl fail
    LEAVE
; merge1(x0 NT* what is there) -> w0 0 or -1
merge1:
    ENTER
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 1f
    LD 1, ds_val
    bl _nt_merge
    bl add
    mov w0, #0
    LEAVE
1:  mov w1, #0
    mov x2, #0
    bl _nt_text
    mov x3, x0
    CSTR x0, "commands.data.modify.expected_object"
    b 7b

; ---------------------------------------------------------------- printing

; put(x0 bytes, x1 n): all of them or, when there is no room, none and nothing after them. Leaf
put:
    LD 9, pr_at
    LD 10, pr_end
    sub x11, x10, x9
    cmp x1, x11
    b.hi 2f
    add x12, x9, x1
    ST 12, pr_at
1:  cbz x1, 3f
    ldrb w13, [x0], #1
    strb w13, [x9], #1
    sub x1, x1, #1
    b 1b
2:  strb wzr, [x9]
    ST 9, pr_end
3:  ret
; putc(w0 byte), puts(x0 cstr)
putc:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    add x0, sp, #16
    mov x1, #1
    bl put
    ldp x29, x30, [sp], #32
    ret
puts:
    mov x1, #0
1:  ldrb w9, [x0, x1]
    cbz w9, put
    add x1, x1, #1
    b 1b
; col(w0 letter of a colour, 0 for none): what follows has it. Only in the pretty form
col:
    LDw 9, pr_flags
    tbz w9, #0, 1f
    LDw 9, pr_col
    cmp w0, w9
    b.eq 1f
    STw 0, pr_col
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cmp w0, #0
    mov w9, #'r'
    csel w0, w9, w0, eq
    mov w9, #0xa7c2                     ; the section sign
    bfi w9, w0, #16, #8
    str w9, [sp, #16]
    add x0, sp, #16
    mov x1, #3
    bl put
    ldp x29, x30, [sp], #32
1:  ret
; sign(w0 byte): a bracket or the like, without a colour
sign:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #0
    bl col
    ldr w0, [sp, #16]
    bl putc
    ldp x29, x30, [sp], #32
    ret
; dots(): <...> for what is left out
dots:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #'7'
    bl col
    CSTR x0, "<...>"
    bl puts
    ldp x29, x30, [sp], #16
    ret
; comma()
comma:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #','
    bl sign
    LDw 9, pr_flags
    tbz w9, #0, 1f
    mov w0, #' '
    bl putc
1:  ldp x29, x30, [sp], #16
    ret

; _nt_text(NT*, w1 NP_*, x2 bytes at most, 0 for 16384) -> x0 cstr, x1 length
FN _nt_text
    ENTER
    mov x19, x0
    STw 1, pr_flags
    STw zr, pr_col
    mov x9, #16384
    cmp x2, #0
    csel x20, x9, x2, eq
    mov x0, x20
    bl nt_al
    mov x21, x0
    ST 0, pr_at
    add x9, x0, x20
    sub x9, x9, #1
    ST 9, pr_end
    mov x0, x19
    mov w1, #0
    bl show
    mov w0, #0
    bl col
    LD 1, pr_at
    strb wzr, [x1]
    sub x1, x1, x21
    mov x0, x21
    LEAVE

; num(x0 NT* number, x1 cstr behind it)
num:
    ENTER 64
    mov x20, x1
    ldr w9, [x0, #NT_TYPE]
    ldr x10, [x0, #NT_V]
    add x0, sp, #16
    cmp w9, #TAG_FLOAT
    b.eq 1f
    cmp w9, #TAG_DOUBLE
    b.eq 2f
    str x10, [sp]
    mov x1, #32
    CSTR x2, "%lld"
    bl _snprintf
    b 3f
1:  fmov s0, w10
    bl _num_ftoa
    b 3f
2:  fmov d0, x10
    bl _num_dtoa
3:  sxtw x19, w0
    mov w0, #'6'
    bl col
    add x0, sp, #16
    mov x1, x19
    bl put
    ldrb w9, [x20]
    cbz w9, 4f
    mov w0, #'c'
    bl col
    mov x0, x20
    bl puts
4:  LEAVE

.section __DATA,__const
.p2align 3
nt_suffix:                              ; by type; then those of an array's numbers in the short form
.irp s, "", "b", "s", "", "L", "f", "d"
    CSTRQ "\s"
.endr
nt_suffix2:
.irp s, "", "B", "", "", "L"
    CSTRQ "\s"
.endr
.text

; show(x0 NT*, w1 depth): TextComponentTagVisitor or StringTagVisitor
show:
    ENTER
    mov x19, x0
    mov w20, w1
    ldp w21, w22, [x19, #NT_TYPE]
    LDw 23, pr_flags
    cmp w21, #TAG_DOUBLE
    b.hi 1f
    ADR x9, nt_suffix
    ldr x1, [x9, w21, uxtw #3]
    bl num
    LEAVE
1:  cmp w21, #TAG_STRING
    b.ne 2f
    ldr x0, [x19, #NT_V]
    mov w1, w22
    mov w2, #'a'
    bl quoted
    LEAVE
2:  cmp w21, #TAG_COMPOUND
    b.eq 5f
    mov w0, #'['
    bl sign
    mov w24, #0
    cmp w21, #TAG_LIST
    b.eq 4f
    mov w0, #'c'                        ; an array: its letter, then the numbers
    bl col
    mov w9, #'I'
    cmp w21, #TAG_INTS
    mov w10, #'B'
    csel w9, w9, w10, eq
    mov w10, #'L'
    csel w0, w10, w9, hi
    bl putc
    mov w0, #';'
    bl sign
3:  cmp w24, w22
    b.hs 48f
    tbz w23, #0, 31f
    cmp w24, #128
    b.eq 47f
    mov w0, #' '
    bl sign
31: ldr x9, [x19, #NT_V]
    ldr x0, [x9, w24, uxtw #3]
    ldr w10, [x0, #NT_TYPE]
    ADR x9, nt_suffix
    ADR x11, nt_suffix2
    tst w23, #NP_PRETTY
    csel x9, x11, x9, eq
    ldr x1, [x9, w10, uxtw #3]
    bl num
    add w24, w24, #1
    cmp w24, w22
    b.hs 3b
    mov w0, #','
    bl sign
    b 3b
4:  cbz w22, 48f
    tbz w23, #0, 41f
    cmp w20, #64
    b.hs 47f
41: cmp w24, w22
    b.hs 48f
    cbz w24, 42f
    bl comma
42: ldr x9, [x19, #NT_V]
    ldr x0, [x9, w24, uxtw #3]
    add w1, w20, #1
    bl show
    add w24, w24, #1
    b 41b
47: bl dots
48: mov w0, #']'
    bl sign
    LEAVE
5:  mov w0, #'{'
    bl sign
    cbz w22, 58f
    ldr x24, [x19, #NT_V]
    mov w25, #8                         ; from one to the next
    tbz w23, #0, 51f
    cmp w20, #64
    b.hs 57f
    mov x0, x19
    ands w1, w23, #NP_BLOCK
    ccmp w20, #0, #0, ne                ; only the outermost one
    cset w1, eq
    bl javaorder
    mov x24, x0
    mov w25, #16
51: ldr x26, [x24]
    add x24, x24, x25
    ldr x0, [x26, #NT_KEY]
    ldr w1, [x26, #NT_KL]
    mov w2, w23
    bl plain
    cbz w0, 52f
    mov w0, #'b'
    bl col
    ldr x0, [x26, #NT_KEY]
    ldr w1, [x26, #NT_KL]
    bl put
    b 53f
52: ldr x0, [x26, #NT_KEY]
    ldr w1, [x26, #NT_KL]
    mov w2, #'b'
    bl quoted
53: mov w0, #':'
    bl sign
    tbz w23, #0, 54f
    mov w0, #' '
    bl putc
54: mov x0, x26
    add w1, w20, #1
    bl show
    subs w22, w22, #1
    b.eq 58f
    bl comma
    b 51b
57: bl dots
58: mov w0, #'}'
    bl sign
    LEAVE

; plain(x0 key, w1 len, w2 NP_*) -> w0 1 when it needs no quotes: letters, digits and . _ + -; in the short form it must not begin
; with a digit or a sign and must not be true or false. Leaf
plain:
    cbz w1, 8f
    mov w9, #0
1:  ldrb w10, [x0, w9, uxtw]
    orr w11, w10, #32
    sub w11, w11, #'a'
    cmp w11, #26
    b.lo 3f
    cmp w10, #'.'
    b.eq 3f
    cmp w10, #'_'
    b.eq 3f
    tbnz w2, #0, 2f
    cbz w9, 8f
2:  cmp w10, #'+'
    b.eq 3f
    cmp w10, #'-'
    b.eq 3f
    sub w11, w10, #'0'
    cmp w11, #10
    b.hs 8f
3:  add w9, w9, #1
    cmp w9, w1
    b.lo 1b
    tbnz w2, #0, 7f
    sub w9, w1, #4
    cmp w9, #1
    b.hi 7f
    ADR x9, nt_bools
    cmp w1, #5
    b.ne 4f
    add x9, x9, #4
4:  mov w10, #0
5:  ldrb w11, [x0, w10, uxtw]
    ldrb w12, [x9, w10, uxtw]
    orr w11, w11, #32
    cmp w11, w12
    b.ne 7f
    add w10, w10, #1
    cmp w10, w1
    b.lo 5b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret
.section __TEXT,__const
nt_bools: .ascii "truefalse"
.text

; quoted(x0 text as in NBT, w1 bytes, w2 colour): StringTag.quoteAndEscape. The quotes are those that do not come first in it
quoted:
    ENTER 32
    mov x19, x0
    add x20, x0, w1, uxtw
    mov w21, w2
    mov w22, #'"'
1:  cmp x0, x20
    b.hs 2f
    ldrb w9, [x0], #1
    cmp w9, #'"'
    mov w10, #'\''
    csel w22, w10, w22, eq
    ccmp w9, w10, #4, ne
    b.ne 1b
2:  mov w0, w22
    bl sign
    cmp x19, x20
    b.hs 8f
    mov w0, w21
    bl col
3:  cmp x19, x20
    b.hs 8f
    mov x0, x19
    ldrb w9, [x19], #1
    mov x1, #1
    cmp w9, #'\\'
    b.eq 4f
    cmp w9, w22
    b.eq 4f
    cmp w9, #' '
    b.lo 5f
    tbz w9, #7, 7f
    cmp w9, #0xc0
    b.eq 41f
    cmp w9, #0xe0
    b.hs 6f
    add x19, x19, #1
    mov x1, #2
    b 7f
41: add x19, x19, #1                    ; U+0000
    mov w9, #0
    b 5f
4:  lsl w9, w9, #8                      ; a backslash before it
    add w9, w9, #'\\'
    str w9, [sp, #16]
    add x0, sp, #16
    mov x1, #2
    b 7f
5:  ADR x10, nt_escapes                 ; below a space: a letter, or x and two digits
51: ldrb w11, [x10], #2
    cbz w11, 52f
    cmp w11, w9
    b.ne 51b
    ldurb w9, [x10, #-1]
    b 4b
52: str x9, [sp]
    CSTR x2, "\\x%02X"
    b 63f
6:  add x19, x19, #2                    ; three bytes, or half of a pair
    mov x1, #3
    cmp w9, #0xed
    b.ne 7f
    ldrb w10, [x0, #1]
    tbz w10, #5, 7f
    ldrb w11, [x0, #2]
    and w12, w10, #0x1f                 ; its low 11 bits
    and w13, w11, #0x3f
    orr w12, w13, w12, lsl #6           ; bit 10: the second half. bit 11 went with the mask
    tbnz w10, #4, 62f
    sub x14, x20, x19
    cmp x14, #3
    b.lo 62f
    ldrb w13, [x19]
    ldrb w14, [x19, #1]
    ldrb w15, [x19, #2]
    lsr w16, w14, #4
    cmp w13, #0xed
    ccmp w16, #0xb, #0, eq
    b.ne 62f
    add x19, x19, #3
    and w12, w12, #0x3ff                ; both: one character of four bytes
    and w14, w14, #0xf
    and w15, w15, #0x3f
    orr w14, w15, w14, lsl #6
    orr w12, w14, w12, lsl #10
    add w12, w12, #0x10, lsl #12
    mov w9, #0x80
    orr w10, w9, #0x70
    orr w10, w10, w12, lsr #18
    strb w10, [sp, #16]
    ubfx w10, w12, #12, #6
    orr w10, w10, w9
    strb w10, [sp, #17]
    ubfx w10, w12, #6, #6
    orr w10, w10, w9
    strb w10, [sp, #18]
    and w10, w12, #0x3f
    orr w10, w10, w9
    strb w10, [sp, #19]
    add x0, sp, #16
    mov x1, #4
    b 7f
62: mov w9, #0xd800                     ; half of one alone
    and w12, w12, #0x7ff
    orr w9, w9, w12
    str x9, [sp]
    CSTR x2, "\\u%04X"
63: add x0, sp, #16
    mov x1, #16
    bl _snprintf
    sxtw x1, w0
    add x0, sp, #16
7:  bl put
    b 3b
8:  mov w0, w22
    bl sign
    LEAVE
.section __TEXT,__const
nt_escapes: .ascii "\bb\ff\nn\rr\tt\0\0"
.text

; javaorder(x0 NT* compound, w1 1 = NP_BLOCK) -> x0 {NT*, u64 key}[] as a Java HashMap of that size gives them: by bucket, and in one
; bucket in the order they were put in, as far as it is known (snbt.rs, java_hash_order)
javaorder:
    ENTER
    mov x19, x0
    mov w28, w1
    ldr w20, [x19, #NT_N]
    lsl x0, x20, #4
    bl nt_al
    mov x21, x0
    mov w22, #16                        ; the map doubles when it is more than three quarters full
1:  sub w9, w22, w22, lsr #2
    cmp w20, w9
    b.ls 2f
    lsl w22, w22, #1
    b 1b
2:  bl istext
    ADR x23, nt_order
    ADR x9, nt_text_order
    cmp w0, #0
    csel x23, x23, x9, eq
    csel w24, wzr, w0, eq
    mov w25, #0
3:  ldr x9, [x19, #NT_V]
    ldr x26, [x9, w25, uxtw #3]
    ldr x0, [x26, #NT_KEY]
    ldr w1, [x26, #NT_KL]
    bl bucket
    lsl x27, x0, #32
    mov x0, x23
    bl nth
    csel w9, w1, w0, lt
    orr x27, x27, x9
    b.ge 4f
    cbnz w24, 4f
    ADR x0, nt_after
    bl nth
    b.lt 4f
    add w0, w0, #1
    add x27, x27, w0, uxtw
4:  cbz w28, 5f
    ADR x0, nt_meta
    bl nth
    b.lt 5f
    add w0, w0, #1
    orr x27, x27, x0, lsl #16
5:  add x9, x21, w25, uxtw #4
    stp x26, x27, [x9]
    add w25, w25, #1
    cmp w25, w20
    b.lo 3b
    mov x0, x21
    mov x1, x20
    mov x2, #16
    ADR x3, bykey
    bl _mergesort                       ; equals stay sorted by name
    mov x0, x21
    LEAVE
bykey:
    ldr x9, [x0, #8]
    ldr x10, [x1, #8]
    cmp x9, x10
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret
; bucket(x0 key, w1 len, w22 how many there are) -> x0: HashMap.hash(String.hashCode()), over UTF-16 units. Leaf
bucket:
    add x9, x0, w1, uxtw
    mov w10, #0
    mov w13, #31
1:  cmp x0, x9
    b.hs 3f
    ldrb w11, [x0], #1
    tbz w11, #7, 2f
    ldrb w12, [x0], #1
    and w12, w12, #0x3f
    tbnz w11, #5, 11f
    bfi w12, w11, #6, #5
    mov w11, w12
    b 2f
11: ldrb w14, [x0], #1
    and w14, w14, #0x3f
    bfi w14, w12, #6, #6
    bfi w14, w11, #12, #4
    mov w11, w14
2:  madd w10, w10, w13, w11
    b 1b
3:  eor w10, w10, w10, lsr #16
    sub w9, w22, #1
    and w0, w10, w9
    ret
; nth(x0 list of names, x26 NT*) -> w0 which is its key and ge, or -1, w1 how many there are and lt. Leaf
nth:
    ldr x9, [x26, #NT_KEY]
    ldr w10, [x26, #NT_KL]
    mov w1, #0
1:  ldrb w11, [x0]
    cbz w11, 7f
    mov w12, #0
2:  ldrb w11, [x0], #1
    cmp w12, w10
    b.hs 4f
    ldrb w13, [x9, w12, uxtw]
    add w12, w12, #1
    cmp w11, w13
    b.eq 2b
3:  cbz w11, 5f                         ; another one: to its end
    ldrb w11, [x0], #1
    b 3b
4:  cbnz w11, 3b
    mov w0, w1
    cmp w0, #0
    ret
5:  add w1, w1, #1
    b 1b
7:  mov w0, #-1
    cmp w0, #0
    ret
; istext(x19 NT* compound) -> w0 1 when it is a text component: a key of its contents, and none that a component has not
istext:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x22, x26, [sp, #32]
    ldr w20, [x19, #NT_N]
    ldr x21, [x19, #NT_V]
    mov w22, #0
1:  cbz w20, 8f
    sub w20, w20, #1
    ldr x26, [x21], #8
    ADR x0, nt_text_order
    bl nth
    b.lt 7f
    ADR x0, nt_contents
    bl nth
    csinc w22, w22, wzr, lt
    b 1b
7:  mov w22, #0
8:  mov w0, w22
    ldp x20, x21, [sp, #16]
    ldp x22, x26, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

.section __TEXT,__const
; the order in which the game writes what it saves; only for keys that share a bucket
nt_order:
    .asciz "id", "count", "components", "Pos", "Motion", "Rotation", "fall_distance", "Fire", "Air", "OnGround"
    .asciz "Invulnerable", "PortalCooldown", "invulnerable_time", "UUID", "CustomName", "CustomNameVisible"
    .asciz "Silent", "NoGravity", "Glowing", "TicksFrozen", "HasVisualFire", "Tags", "data", "Health", "HurtTime"
    .asciz "DeathTime", "AbsorptionAmount", "current_impulse_context_reset_grace_time"
    .asciz "current_explosion_impact_pos", "attributes", "active_effects", "FallFlying", "sleeping_pos", "Brain"
    .asciz "last_hurt_by_player", "last_hurt_by_player_memory_time", "last_hurt_by_mob"
    .asciz "ticks_since_last_hurt_by_mob", "equipment", "locator_bar_icon", "CanPickUpLoot", "PersistenceRequired"
    .asciz "drop_chances", "leash", "home_radius", "home_pos", "LeftHanded", "DeathLootTable"
    .asciz "DeathLootTableSeed", "NoAI", "Age", "ForcedAge", "AgeLocked", "InLove", "LoveCause", "PickupDelay"
    .asciz "Thrower", "Warmup", "Owner", "Sitting", "anger_end_time", "angry_at", "LeftOwner", "HasBeenShot"
    .asciz "can_break", "acceleration_power", "facing", "block_pos", "variant", "Item", "ItemRotation"
    .asciz "ItemDropChance", "Facing", "ExplosionPower", "dangerous", "Invisible", "Fixed", "Small", "ShowArms"
    .asciz "DisabledSlots", "NoBasePlate", "Marker", "Pose", "profile", "hidden_layers", "main_hand", "pose"
    .asciz "immovable", "description", "hide_description", "transformation", "billboard", "interpolation_duration"
    .asciz "teleport_duration", "view_range", "shadow_radius", "shadow_strength", "width", "height"
    .asciz "glow_color_override", "brightness", "attack", "interaction", "response", "IsBaby", "CanBreakDoors"
    .asciz "InWaterTime", "DrownedConversionTime", "powered", "Fuse", "ExplosionRadius", "ignited", "Value"
    .asciz "Count", "fuse", "block_state", "explosion_power", "explosion_speed_factor", "owner", "BlockState"
    .asciz "Time", "DropItem", "HurtEntities", "FallHurtAmount", "FallHurtMax", "TileEntityData", "CancelDrop"
    .asciz "life", "inBlockState", "shake", "inGround", "pickup", "damage", "crit", "PierceLevel", "SoundEvent"
    .asciz "item", "weapon", "DealtDamage", "spawn_item_after_ticks", "Life", "LifeTime", "FireworksItem"
    .asciz "ShotAtAngle", "Target", "Dir", "Steps", "TXD", "TYD", "TZD", "DisplayState", "DisplayOffset"
    .asciz "FlippedRotation", "HasTicked", "Passengers"
    .byte 0
; and a text component; what its contents may begin with
nt_text_order:
    .asciz "text", "translate", "atlas", "sprite", "player", "hat", "fallback", "with", "keybind", "score"
    .asciz "selector", "nbt", "interpret", "plain", "separator", "block", "entity", "storage", "extra", "color"
    .asciz "shadow_color", "bold", "italic", "underlined", "strikethrough", "obfuscated", "click_event"
    .asciz "hover_event", "insertion", "font"
    .byte 0
nt_contents:
    .asciz "text", "translate", "sprite", "player", "keybind", "score", "selector", "nbt"
    .byte 0
nt_after: .asciz "x", "y", "z"          ; BlockEntity.saveMetadata writes the place after the rest
    .byte 0
nt_meta: .asciz "components", "id", "x", "y", "z"
    .byte 0
