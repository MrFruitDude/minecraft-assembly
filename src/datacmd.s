; Command storage with its files, /data merge|get|remove|modify, "execute if data" and "execute store ... storage". command.s
; parses and gives them to KC_HOOK and K_STORE; gamecmd.s passes them on. The trees, paths and texts are nbtree.s.
;   _data_run(CX*, w1 C_*) -> x0 result, HOOK_NO for another command
;   _data_store(CX*, const QA*) -> x0 1: K_STORE. What cannot take the value is passed over
;   _data_list(w2 i) -> x0 cstr, the i-th storage that holds something, or 0 (L_STORAGES)
;   _data_get(cstr id) -> x0 NT* what is stored there, an empty compound when nothing is. After _nt_begin
;   _data_load(): the storages of the world that _save_path knows. _data_save() -> w0 0 or -1. _data_clear(): forgets them
; A storage is kept as the bytes of its compound; a command reads them into a tree and writes a changed tree back.
; Rules, below reference/horizon/crates: horizon-gameplay/src/commands/data.rs, horizon-client/src/data_cmd.rs and
; command_storage.rs, execute.rs (store_value), game/administration/commands/data.rs (messages).
; Main thread. x28 is the CX of command.s, as in scorecmd.s: _cx_failk, _cx_failm and _cx_ents do not come back.
; Blocks and entities are read and written by gamecmd.s: _gc_be_put, _gc_be_get, _gc_ent_put, _gc_ent_get.
; Not here: "modify ... compute".
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "nbtree.inc"

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set PATH_CAP, 1024
.set FILE_MAX, 1<<30            ; of a file when it is unpacked

.set TAG_BYTE, 1
.set TAG_SHORT, 2
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set NW_BUF, 0                  ; of nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_SIZE, 48
.set NI_SIZE, 32
.set DE_NAME, 21                ; struct dirent of Darwin arm64

; PC: a place of data: a storage by its id, the block at POS of the dimension WHO, or the entity with the handle WHO
.set PC_KIND, 0
.set PC_WHO, 8
.set PC_POS, 16                 ; i32 x y z
.set PC_ID, 32                  ; NT* of an entity's type and UUID, which no command changes
.set PC_UUID, 40
.set PC_SIZE, 48
.set PC_STORAGE, 0
.set PC_BLOCK, 1
.set PC_ENTITY, 2
.set DA_NWS, 4                  ; a command reads two of them
.zerofill __DATA,__bss,da_nw,DA_NWS*NW_SIZE,3
.zerofill __DATA,__bss,da_nnw,4,2

; SG: one storage. BUF is 0 when nothing is stored any more; its namespace still has a file then
.set SG_ID, 0
.set SG_BUF, 8
.set SG_LEN, 16
.set SG_SIZE, 24
.zerofill __DATA,__bss,sg_tab,8,3
.zerofill __DATA,__bss,sg_n,4,2
.zerofill __DATA,__bss,sg_cap,4,2
.zerofill __DATA,__bss,sg_dirty,4,2
.zerofill __DATA,__bss,da_cx,8,3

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
.macro G name                   ; x0 = AV* of an argument, or 0
    CSTR x1, "\name"
    bl _cx_get
.endm
.macro IS reg, text             ; flags: eq when \reg is that word
    mov x0, \reg
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
.endm
.macro FAILK key
    CSTR x0, "\key"
    bl _cx_failk
.endm

.text
; ---------------------------------------------------------------- the storages

; sg_find(x0 id) -> x0 SG* or 0
sg_find:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    LD 20, sg_tab
    LDw 21, sg_n
1:  cbz w21, 8f
    ldr x0, [x20, #SG_ID]
    mov x1, x19
    bl _strcmp
    cbz w0, 7f
    add x20, x20, #SG_SIZE
    sub w21, w21, #1
    b 1b
7:  mov x0, x20
    b 9f
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; sg_put(x0 id, x1 bytes of an unnamed root compound, x2 length): what is stored there from now on
sg_put:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl sg_find
    mov x22, x0
    cbnz x0, 2f
    LDw 23, sg_n
    LDw 9, sg_cap
    cmp w23, w9
    b.lo 1f
    lsl w9, w9, #1
    add w9, w9, #16
    STw 9, sg_cap
    mov w10, #SG_SIZE
    umull x1, w9, w10
    LD 0, sg_tab
    bl _realloc
    ST 0, sg_tab
1:  LD 9, sg_tab
    mov w10, #SG_SIZE
    umaddl x22, w23, w10, x9
    add w23, w23, #1
    STw 23, sg_n
    mov x0, x19
    bl _strdup
    str x0, [x22, #SG_ID]
    stp xzr, xzr, [x22, #SG_BUF]
2:  mov x0, x21
    bl _malloc
    mov x23, x0
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr x0, [x22, #SG_BUF]
    stp x23, x21, [x22, #SG_BUF]
    bl _free
    LEAVE

FN _data_get
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl sg_find
    cbz x0, 1f
    ldp x0, x1, [x0, #SG_BUF]
    cbz x0, 1f
    bl _nt_parse
    cbnz x0, 2f
1:  mov w0, #TAG_COMPOUND
    mov x1, #0
    bl _nt_num                          ; an empty one: no entries, no room
2:  ldp x29, x30, [sp], #16
    ret

; sg_set(x0 id, x1 NT*): CommandStorage.set. An empty compound takes it away
sg_set:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w9, #1
    STw 9, sg_dirty
    mov x0, x1
    bl _nt_bytes
    mov x2, x1
    mov x1, x0
    mov x0, x19
    bl sg_put
    ldr w9, [x20, #NT_N]
    cbnz w9, 9f
    mov x0, x19
    bl sg_find
    mov x19, x0
    ldr x0, [x19, #SG_BUF]
    stp xzr, xzr, [x19, #SG_BUF]
    bl _free
9:  LEAVE

FN _data_list
    LD 9, sg_tab
    LDw 10, sg_n
1:  cbz w10, 8f
    ldp x0, x11, [x9]
    add x9, x9, #SG_SIZE
    sub w10, w10, #1
    cbz x11, 1b
    cbz w2, 9f
    sub w2, w2, #1
    b 1b
8:  mov x0, #0
9:  ret

FN _data_clear
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    LD 19, sg_tab
    LDw 20, sg_n
1:  cbz w20, 2f
    ldr x0, [x19, #SG_ID]
    bl _free
    ldr x0, [x19, #SG_BUF]
    bl _free
    add x19, x19, #SG_SIZE
    sub w20, w20, #1
    b 1b
2:  STw zr, sg_n
    STw zr, sg_dirty
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; sg_file(x0 buf[PATH_CAP], x1 namespace, w2 its length) -> x0 length or -1: data/<namespace>/command_storage.dat of the world
sg_file:
    ENTER 512
    mov x19, x0
    uxtw x9, w2
    stp x9, x1, [sp]
    add x0, sp, #16
    mov x1, #496
    CSTR x2, "data/%.*s/command_storage.dat"
    bl _snprintf
    cmp w0, #496
    b.hs 8f
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    add x3, sp, #16
    bl _save_path
    LEAVE
8:  mov x0, #-1
    LEAVE

.set DL_NV, PATH_CAP
.set DL_KV, DL_NV+NV_SIZE
.set DL_NI, DL_KV+NV_SIZE
.set DL_N, DL_NI+NI_SIZE        ; u64 length
.set DL_ID, DL_N+16             ; cstr id
.set DL_IDCAP, 768
FN _data_load
    ENTER DL_ID+DL_IDCAP
    bl _data_clear
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "data"
    bl _save_path
    tbnz x0, #63, 9f
    mov x0, sp
    bl _opendir
    cbz x0, 9f
    mov x19, x0
1:  mov x0, x19
    bl _readdir
    cbz x0, 8f
    add x20, x0, #DE_NAME               ; the namespace
    ldrb w9, [x20]
    cmp w9, #'.'
    b.eq 1b
    mov x0, x20
    bl _strlen
    mov w22, w0
    mov x2, x0
    mov x0, sp
    mov x1, x20
    bl sg_file
    tbnz x0, #63, 1b
    mov x0, sp
    add x1, sp, #DL_N
    bl _rt_read_file
    cbz x0, 1b
    mov x23, x0
    ldr x1, [sp, #DL_N]
    add x2, sp, #DL_N
    mov x3, #FILE_MAX
    bl _nbt_inflate
    mov x24, x0
    mov x0, x23
    bl _free
    cbz x24, 1b
    add x21, sp, #DL_NV
    mov x0, x21
    mov x1, x24
    ldr x2, [sp, #DL_N]
    bl _nbtr_root
    cbz w0, 7f
    mov x0, x21
    mov x1, x21
    CSTR x2, "data"
    bl _nbtr_get
    cbz w0, 7f
    mov x0, x21
    mov x1, x21
    CSTR x2, "contents"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    add x0, sp, #DL_NI
    mov x1, x21
    bl _nbtr_iter
2:  add x0, sp, #DL_NI
    add x1, sp, #DL_KV
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    ldr x9, [sp, #DL_KV+32]             ; NV_KEY, NV_KEYLEN
    ldr w10, [sp, #DL_KV+28]
    sub sp, sp, #32
    stp x20, x10, [sp]
    str x9, [sp, #16]
    add x0, sp, #32+DL_ID
    mov x1, #DL_IDCAP
    CSTR x2, "%s:%.*s"
    bl _snprintf
    add sp, sp, #32
    cmp w0, #DL_IDCAP
    b.hs 2b
    ldr x9, [sp, #DL_KV+NV_PTR]         ; the compound as a root of its own
    ldr x10, [sp, #DL_KV+NV_END]
    sub x25, x10, x9
    add x0, x25, #3
    bl _malloc
    mov x23, x0
    mov w9, #TAG_COMPOUND
    strh w9, [x0], #2
    strb wzr, [x0], #1
    ldr x1, [sp, #DL_KV+NV_PTR]
    mov x2, x25
    bl _memcpy
    add x0, sp, #DL_ID
    mov x1, x23
    add x2, x25, #3
    bl sg_put
    mov x0, x23
    bl _free
    b 2b
7:  mov x0, x24
    bl _free
    b 1b
8:  mov x0, x19
    bl _closedir
9:  LEAVE

; sg_space(x0 id) -> w0 length of its namespace. Leaf
sg_space:
    mov x9, x0
    mov w0, #0
1:  ldrb w10, [x9, w0, uxtw]
    cmp w10, #':'
    b.eq 2f
    cbz w10, 2f
    add w0, w0, #1
    b 1b
2:  ret

.set DS_NW, PATH_CAP
.set DS_N, DS_NW+NW_SIZE
FN _data_save
    ENTER DS_N+16
    mov w28, #0
    LDw 9, sg_dirty
    cbz w9, 9f
    LD 19, sg_tab
    LDw 20, sg_n
    mov w21, #0
1:  cmp w21, w20                        ; each namespace, at the first storage of it
    b.hs 8f
    mov w9, #SG_SIZE
    umaddl x22, w21, w9, x19
    ldr x22, [x22, #SG_ID]
    mov x0, x22
    bl sg_space
    mov w23, w0
    mov w24, #0
2:  cmp w24, w21
    b.hs 3f
    mov x0, x24
    bl same
    add w24, w24, #1
    cbz w0, 2b
    b 7f
3:  add x25, sp, #DS_NW
    mov x0, x25
    bl _nbtw_init
.irp k, "", "data", "contents"
    mov x0, x25
    CSTR x1, "\k"
    bl _nbtw_begin
.endr
    mov w24, w21
4:  cmp w24, w20
    b.hs 6f
    mov x0, x24
    bl same
    cbz w0, 5f
    mov w9, #SG_SIZE
    umaddl x26, w24, w9, x19
    ldr x9, [x26, #SG_BUF]
    cbz x9, 5f
    ldr x1, [x26, #SG_ID]
    add x1, x1, w23, uxtw
    add x1, x1, #1
    mov x0, x25
    bl _nbtw_begin
    ldp x1, x2, [x26, #SG_BUF]
    add x1, x1, #3                      ; behind the head of the root, with the end
    sub x2, x2, #3
    mov x0, x25
    bl _nbtw_raw
5:  add w24, w24, #1
    b 4b
6:  mov x0, x25
    bl _nbtw_end
    mov x0, x25
    bl _nbtw_end
    mov x0, x25
    CSTR x1, "DataVersion"
    mov x2, #DATA_VERSION
    bl _nbtw_int
    mov x0, x25
    bl _nbtw_end
    ldp x0, x1, [x25, #NW_BUF]
    add x2, sp, #DS_N
    mov w3, #1                          ; gzip
    mov x4, #0
    bl _nbt_deflate
    mov x26, x0
    mov x0, x25
    bl _nbtw_free
    cbz x26, 62f
    mov x0, sp
    mov x1, x22
    mov w2, w23
    bl sg_file
    tbnz x0, #63, 61f
    mov x0, sp                          ; its folder may not be there yet
    mov w1, #'/'
    bl _strrchr
    strb wzr, [x0]
    mov x27, x0
    mov x0, sp
    bl _rt_mkdirs
    mov w9, #'/'
    strb w9, [x27]
    mov x0, sp
    mov x1, x26
    ldr x2, [sp, #DS_N]
    bl _rt_write_file
    orr w28, w28, w0
    mov x0, x26
    bl _free
    b 7f
61: mov x0, x26
    bl _free
62: mov w28, #-1
7:  add w21, w21, #1
    b 1b
8:  cbnz w28, 9f                        ; else it is tried again with the next save
    STw zr, sg_dirty
9:  mov w0, w28
    LEAVE
; same(w0 i; x19 SG[], x22 an id, w23 the length of its namespace) -> w0 1 when the i-th has that namespace
same:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #SG_SIZE
    umaddl x9, w0, w9, x19
    ldr x0, [x9, #SG_ID]
    mov x1, x22
    add w2, w23, #1                     ; with the colon
    bl _strncmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the commands

; full(): no room for so much data. Does not come back
full:
    LD 28, da_cx
    FAILK "command.failed"
; nterr(): the error of nbtree.s ends the command
nterr:
    ADR x19, _nt_err
    ldr x0, [x19, #NE_KEY]
    bl _cx_msg
    ldp w20, w21, [x19, #NE_N]
    cbz w20, 1f
    ldr x1, [x19, #NE_A]
    mov w2, #A_STR
    cmp w21, #0
    mov w9, #A_INT
    csel w2, w9, w2, ne
    bl _cx_arg
1:  bl _cx_failm
; path(x0 AV* of a path) -> x0 PA*
path:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x0, #AV_I]
    bl _nt_path
    cbz x0, 1f
    ldp x29, x30, [sp], #16
    ret
1:  FAILK "arguments.nbtpath.node.invalid"
; place(w0 depth of the word entity, block or storage, x1 name of the argument) -> x0 PL_*, where data is kept. An entity must
; be there; whether a block has any is asked when it is read, "modify" reads its values first
place:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x20, x1
    bl _cx_wordat
    mov x19, x0
    mov x0, #PC_SIZE
    bl _cx_al
    mov x21, x0
    ldrb w9, [x19]                      ; the three words begin with different letters
    mov w10, #PC_STORAGE
    cmp w9, #'s'
    b.eq 1f
    mov w10, #PC_BLOCK
    cmp w9, #'b'
    b.eq 2f
    mov w10, #PC_ENTITY
    str w10, [x21, #PC_KIND]
    mov x0, x20
    mov w1, #0
    bl entof
    str x0, [x21, #PC_WHO]
    b 9f
1:  str w10, [x21, #PC_KIND]
    mov x1, x20
    bl _cx_get
    ldr x0, [x0, #AV_I]
    str x0, [x21, #PC_WHO]
    b 9f
2:  str w10, [x21, #PC_KIND]
    ldrb w9, [x20]                      ; "targetPos" or "sourcePos"
    CSTR x1, "targetPos"
    CSTR x10, "sourcePos"
    cmp w9, #'s'
    csel x1, x10, x1, eq
    bl _cx_get
    add x1, x21, #PC_POS
    mov x2, #0
    bl _cx_bpos_in
    bl _cx_src_dim
    str x0, [x21, #PC_WHO]
9:  mov x0, x21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; entof(x0 name of a selector argument) -> x0 the handle of the entity it finds
entof:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    bl _cx_get
    mov w1, #0
    bl _cx_ents
    ldr x0, [x0]
    ldp x29, x30, [sp], #16
    ret
; read(x0 PC_*) -> x0 NT*, its data now. 0 when it has none
read:
    ENTER
    mov x19, x0
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_STORAGE
    b.ne 1f
    ldr x0, [x19, #PC_WHO]
    bl _data_get
    b 9f
1:  ADR x20, da_nw                      ; the texts of the tree stay in these bytes, so they are kept until the next command
    LDw 9, da_nnw
    add w10, w9, #1
    STw 10, da_nnw
    and w9, w9, #DA_NWS-1
    add x20, x20, x9, lsl #5
    mov x0, x20
    bl _nbtw_free
    mov x0, x20
    bl _nbtw_init
    ldr w9, [x19, #PC_KIND]
    mov x2, x20
    cmp w9, #PC_BLOCK
    b.ne 2f
    ldr x0, [x19, #PC_WHO]
    add x1, x19, #PC_POS
    bl _gc_be_put
    b 3f
2:  ldr x0, [x19, #PC_WHO]
    mov x1, x20
    bl _gc_ent_put
3:  cbz w0, 9f
    ldp x0, x1, [x20, #NW_BUF]
    bl _nt_parse
    mov x21, x0
    cbz x0, 9f
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_BLOCK
    b.ne 4f
    CSTR x1, "keepPacked"               ; only a chunk has it
    bl drop
    mov x0, x21
    CSTR x1, "components"               ; BlockEntity.saveWithFullMetadata always has them
    bl _nt_get
    cbnz x0, 8f
    mov w0, #TAG_COMPOUND
    mov x1, #0
    bl _nt_num
    mov x2, x0
    mov x0, x21
    CSTR x1, "components"
    bl _nt_put
    b 8f
4:  mov x0, x21
    CSTR x1, "UUID"
    bl _nt_get
    cbz x0, 41f
    bl _nt_copy                         ; the command may write into the one in the tree
41: str x0, [x19, #PC_UUID]
    mov x0, x21
    CSTR x1, "id"                       ; Entity.saveWithoutId
    bl _nt_get
    str x0, [x19, #PC_ID]
    mov x0, x21
    CSTR x1, "id"
    bl drop
8:  mov x0, x21
9:  LEAVE
; _data_read(w0 PC_*, x1 the storage's id, the entity's handle or the block's dimension, x2 i32[3] of a block) -> x0 NT* or 0. For
; compres.s, after _nt_begin. The texts are good until four more were read
FN _data_read
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #PC_SIZE
    str w0, [sp, #PC_KIND]
    str x1, [sp, #PC_WHO]
    cmp w0, #PC_BLOCK
    b.ne 1f
    ldr x9, [x2]
    ldr w10, [x2, #8]
    str x9, [sp, #PC_POS]
    str w10, [sp, #PC_POS+8]
1:  mov x0, sp
    bl read
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; drop(x0 NT* compound, x1 cstr): that entry goes
drop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    bl _nt_path
    ldr x1, [sp, #16]
    bl _nt_remove
    ldp x29, x30, [sp], #32
    ret
; need(x0 PC_*) -> x0 NT*, or the command fails
need:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl read
    cbz x0, 1f
    ldp x29, x30, [sp], #32
    ret
1:  ldr x9, [sp, #16]
    ldr w9, [x9, #PC_KIND]
    cmp w9, #PC_BLOCK
    b.ne 2f
    FAILK "commands.data.block.invalid"
2:  FAILK "argument.entity.notfound.entity"
; write(x0 PC_*, x1 NT* its data from now on) -> w0 1, 0 when it cannot take that, -1 when it never takes any
write:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_STORAGE
    b.ne 1f
    ldr x0, [x19, #PC_WHO]
    bl sg_set
    mov w0, #1
    b 9f
1:  cmp w9, #PC_ENTITY
    b.ne 11f
    mov x0, x20                         ; data.rs, apply_entity_nbt: its type and UUID stay, and whoever rides it
    CSTR x1, "Passengers"
    bl drop
    mov x0, x20
    CSTR x1, "id"
    ldr x2, [x19, #PC_ID]
    cbz x2, 11f
    bl _nt_put
    mov x0, x20
    CSTR x1, "UUID"
    ldr x2, [x19, #PC_UUID]
    cbz x2, 11f
    bl _nt_put
11: mov x0, x20
    bl _nt_bytes
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_root
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_BLOCK
    b.ne 2f
    ldr x0, [x19, #PC_WHO]
    add x1, x19, #PC_POS
    mov x2, sp
    bl _gc_be_get
    b 9f
2:  ldr x0, [x19, #PC_WHO]
    mov x1, sp
    bl _gc_ent_get
9:  LEAVE
; say(x0 PC_*, w1 which): begins the message SAY_* of that kind of place
.section __DATA,__const
.p2align 3
da_says:
.irp k, storage, block, entity
    .quad 1f, 2f, 3f
    .section __TEXT,__cstring,cstring_literals
1:  .asciz "commands.data.\k\().modified"
2:  .asciz "commands.data.\k\().query"
3:  .asciz "commands.data.\k\().get"
    .section __DATA,__const
.endr
.text
says:
    ldr w9, [x0, #PC_KIND]
    add w9, w9, w9, lsl #1
    add w9, w9, w1
    ADR x10, da_says
    ldr x0, [x10, w9, uxtw #3]
    b _cx_msg
; who(x0 PC_*): the place itself goes into the message: an id, three coordinates, or a name
who:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_BLOCK
    b.eq 1f
    b.hi 2f
    ldr x1, [x19, #PC_WHO]
    bl _cx_arg_s
    b 9f
1:
.irp at, 0, 4, 8
    ldrsw x1, [x19, #PC_POS+\at]
    bl _cx_arg_i
.endr
    b 9f
2:  ldr x0, [x19, #PC_WHO]
    bl _cx_name
    bl _cx_arg
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; literal(x0 AV* of SNBT) -> x0 NT*
literal:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x0, #AV_I]
    bl _nt_snbt
    cbz x0, 1f
    ldp x29, x30, [sp], #16
    ret
1:  FAILK "command.failed"

; _data_run's frame: x19 PC_* the target, x20 its tree, x21 PA*
FN _data_run
    sub w9, w1, #C_DATA_MERGE
    cmp w9, #C_DATA_CAN - C_DATA_MERGE
    b.ls 1f
    cmp w1, #C_EXECUTE
    b.ne 2f
1:  ENTER 64
    mov x28, x0
    mov w27, w1
    ST 0, da_cx
    ADR x0, full
    bl _nt_begin
    cmp w27, #C_DATA_MERGE
    b.eq merge
    cmp w27, #C_DATA_GET
    b.eq get
    cmp w27, #C_DATA_REMOVE
    b.eq remove
    cmp w27, #C_DATA_MODIFY
    b.eq modify
    cmp w27, #C_DATA_CAN
    b.ne 11f
    mov w0, #4
    CSTR x1, "target"
    bl place
    bl need
    mov x0, #1
    LEAVE
11:
    mov w0, #3                          ; execute if data ...
    bl _cx_wordat
    mov x19, x0
    IS x19, "data"
    b.eq test
    MOV64 x0, HOOK_NO
    LEAVE
2:  MOV64 x0, HOOK_NO
    ret

; _data_with(x0 CX*) -> x0 bytes of a compound as a root, x1 how many, in the arena: what "function ... with" names, or the
; command fails. FunctionCommand.getArgumentTag; functions.rs, function_call
FN _data_with
    ENTER 64
    mov x28, x0
    ST 0, da_cx
    ADR x0, full
    bl _nt_begin
    mov w0, #4
    CSTR x1, "source"
    bl place
    bl need
    mov x20, x0
    G "path"
    cbz x0, 2f
    bl path
    mov x1, x20
    bl _nt_all
    cbz x0, nterr
    cmp w1, #1
    b.eq 1f
    FAILK "commands.data.get.multiple"
1:  ldr x20, [x0]
2:  ldr w19, [x20, #NT_TYPE]
    cmp w19, #TAG_COMPOUND
    b.ne 3f
    mov x0, x20
    bl _nt_bytes
    LEAVE
.section __DATA,__const
.p2align 3
da_tagnames:                            ; TagType.getName
.irp t, "END", "BYTE", "SHORT", "INT", "LONG", "FLOAT", "DOUBLE", "BYTE[]", "STRING", "LIST", "COMPOUND", "INT[]", "LONG[]"
    .section __TEXT,__cstring,cstring_literals
8:  .asciz "\t"
    .section __DATA,__const
    .quad 8b
.endr
.text
3:  CSTR x0, "commands.function.error.argument_not_compound"
    bl _cx_msg
    ADR x9, da_tagnames
    ldr x1, [x9, w19, uxtw #3]
    bl _cx_arg_s
    bl _cx_failm

; execute if|unless data entity|block|storage <source> <path> -> how many are there
test:
    mov w0, #4
    CSTR x1, "source"
    bl place
    mov x19, x0
    bl need
    mov x20, x0
    G "path"
    bl path
    mov x1, x20
    bl _nt_all
    uxtw x0, w1
    LEAVE

merge:
    mov w0, #3
    CSTR x1, "target"
    bl place
    mov x19, x0
    G "nbt"
    bl literal
    mov x22, x0
    mov x0, x19
    bl need
    mov x20, x0
    mov x0, x22
    mov w1, #0
    bl _nt_deep
    cbz w0, 1f
    FAILK "arguments.nbtpath.too_deep"
1:  mov x0, x20
    mov x1, x22
    bl _nt_merge
    cbz w0, nothing
    mov w22, #1
; the target has changed: x19 PC_*, x20 tree, w22 the result
changed:
    mov x0, x19
    mov x1, x20
    bl write
    cbnz w0, 1f
    FAILK "commands.data.block.invalid"
1:  tbz w0, #31, 2f
    FAILK "commands.data.entity.invalid"
2:  mov x0, x19
    mov w1, #0
    bl says
    mov x0, x19
    bl who
    bl _cx_ok
    sxtw x0, w22
    LEAVE
nothing:
    FAILK "commands.data.merge.failed"

remove:
    mov w0, #3
    CSTR x1, "target"
    bl place
    mov x19, x0
    G "path"
    bl path
    mov x21, x0
    mov x0, x19
    bl need
    mov x20, x0
    mov x0, x21
    mov x1, x20
    bl _nt_remove
    cbz w0, nothing
    mov w22, w0
    b changed

get:
    mov w0, #3
    CSTR x1, "target"
    bl place
    mov x19, x0
    bl need
    mov x20, x0
    mov w22, #1
    G "path"
    cbz x0, 5f
    bl path
    mov x21, x0
    mov x1, x20
    bl _nt_all
    cbz x0, nterr
    cmp w1, #1
    b.eq 1f
    FAILK "commands.data.get.multiple"
1:  ldr x20, [x0]
    G "scale"
    cbz x0, 3f
    ldr d8, [x0, #AV_I]
    mov x0, x20
    bl _nt_double
    cbnz w0, 2f
    CSTR x0, "commands.data.get.invalid"
    bl _cx_msg
    bl patharg
    bl _cx_failm
2:  fmul d0, d0, d8
    fcvtms w22, d0
    mov x0, #352
    bl _cx_al
    mov x23, x0
    fmov d0, d8
    mov w1, #2
    bl _num_fixed
    mov x0, x19
    mov w1, #2
    bl says
    bl patharg
    mov x0, x19
    bl who
    mov x1, x23
    bl _cx_arg_s
    sxtw x1, w22
    bl _cx_arg_i
    bl _cx_ok
    sxtw x0, w22
    LEAVE
3:  ldp w9, w22, [x20, #NT_TYPE]        ; its value: a number rounded down, or how long it is
    mov x0, x20
    bl _nt_double
    cbz w0, 4f
    fcvtms w22, d0
    b 5f
4:  ldr w9, [x20, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 5f
    ldr x0, [x20, #NT_V]
    mov w1, w22
    bl units
    mov w22, w0
5:  G "path"                            ; all of a block is written in the order it was made in
    mov w1, #NP_PRETTY
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_BLOCK
    ccmp x0, #0, #0, eq
    mov w9, #NP_PRETTY|NP_BLOCK
    csel w1, w9, w1, eq
    mov x0, x20
    mov x2, #0
    bl _nt_text
    mov x20, x0
    mov x0, x19
    mov w1, #1
    bl says
    mov x0, x19
    bl who
    mov x1, x20
    bl _cx_arg_s
    bl _cx_ok
    sxtw x0, w22
    LEAVE
; patharg(): the text of the argument "path" goes into the message
patharg:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    G "path"
    ldr x1, [x0, #AV_I]
    bl _cx_arg_s
    ldp x29, x30, [sp], #16
    ret

; units(x0 text as in NBT, w1 bytes) -> w0 its UTF-16 units: a byte that is no continuation begins one. Leaf
units:
    add x9, x0, w1, uxtw
    mov w10, #0
1:  cmp x0, x9
    b.hs 2f
    ldrb w11, [x0], #1
    and w11, w11, #0xc0
    cmp w11, #0x80
    cinc w10, w10, ne
    b 1b
2:  mov w0, w10
    ret

; modify: x22 how many sources, x23 NT*[] of them, w24 the operation
.set OP_INSERT, 0
.set OP_PREPEND, 1
.set OP_APPEND, 2
.set OP_SET, 3
.set OP_MERGE, 4
modify:
    mov w0, #3
    CSTR x1, "target"
    bl place
    mov x19, x0
    G "targetPath"
    bl path
    mov x21, x0
    mov w0, #6
    bl _cx_wordat
    mov x25, x0
.irp op, INSERT, PREPEND, APPEND, SET
    .if OP_\op == OP_INSERT
    IS x25, "insert"
    .elseif OP_\op == OP_PREPEND
    IS x25, "prepend"
    .elseif OP_\op == OP_APPEND
    IS x25, "append"
    .else
    IS x25, "set"
    .endif
    mov w24, #OP_\op
    b.eq 1f
.endr
    mov w24, #OP_MERGE
1:  cmp w24, #OP_INSERT                 ; from, string or value: behind the index
    mov w9, #7
    cinc w26, w9, eq
    mov w0, w26
    bl _cx_wordat
    mov x25, x0
    IS x25, "value"
    b.ne 2f
    G "value"
    bl literal
    str x0, [sp]
    mov x23, sp
    mov w22, #1
    b 5f
2:  IS x25, "compute"
    b.ne 3f
    FAILK "command.failed"
3:  add w0, w26, #1
    CSTR x1, "source"
    bl place
    bl need
    str x0, [sp]
    mov x23, sp
    mov w22, #1
    G "sourcePath"
    cbz x0, 4f
    bl path
    ldr x1, [sp]
    bl _nt_all
    cbz x0, nterr
    mov x23, x0
    mov w22, w1
4:  IS x25, "string"
    b.ne 5f
    mov w26, #0
41: cmp w26, w22
    b.hs 5f
    ldr x0, [x23, w26, uxtw #3]
    bl astext
    str x0, [x23, w26, uxtw #3]
    add w26, w26, #1
    b 41b
5:  mov x0, x19                         ; the target is read after the sources
    bl need
    mov x20, x0
    cmp w24, #OP_SET
    b.eq 6f
    cmp w24, #OP_MERGE
    b.eq 7f
    mov w25, #0
    cbnz w24, 51f
    G "index"
    ldr w25, [x0, #AV_I]
51: cmp w24, #OP_APPEND
    csinv w2, w25, wzr, ne
    mov x0, x21
    mov x1, x20
    mov x3, x23
    mov w4, w22
    bl _nt_insert
    b 8f
6:  sub w9, w22, #1                     ; the last one is set
    ldr x2, [x23, w9, uxtw #3]
    mov x0, x21
    mov x1, x20
    bl _nt_set
    b 8f
7:  mov w0, #TAG_COMPOUND               ; all of them in one
    mov x1, #0
    bl _nt_num
    mov x26, x0
    mov w25, #0
71: cmp w25, w22
    b.hs 73f
    ldr x27, [x23, w25, uxtw #3]
    add w25, w25, #1
    mov x0, x27
    mov w1, #0
    bl _nt_deep
    cbz w0, 72f
    FAILK "arguments.nbtpath.too_deep"
72: ldr w9, [x27, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    CSTR x1, "commands.data.modify.expected_object"
    b.ne badtag
    mov x0, x26
    mov x1, x27
    bl _nt_merge
    b 71b
73: mov x0, x21
    mov x1, x20
    mov x2, x26
    bl _nt_mergeat
8:  tbnz w0, #31, nterr
    mov w22, w0
    cbnz w0, changed
    ; nothing counted, but [] may have emptied an array that cannot take the value: a storage keeps that, though no save is due
    ldr w9, [x19, #PC_KIND]
    cmp w9, #PC_STORAGE
    b.ne nothing
    ldr x0, [x19, #PC_WHO]
    bl sg_find
    cbz x0, nothing
    ldr x9, [x0, #SG_BUF]
    cbz x9, nothing
    mov x0, x20
    bl _nt_bytes
    mov x2, x1
    mov x1, x0
    ldr x0, [x19, #PC_WHO]
    bl sg_put
    b nothing
; badtag(x1 key, x27 NT*): the command fails and says what it got
badtag:
    mov x0, x1
    bl _cx_msg
    mov x0, x27
    mov w1, #0
    mov x2, #0
    bl _nt_text
    mov x1, x0
    bl _cx_arg_s
    bl _cx_failm

; astext(x0 NT*) -> x0 NT* a string: the text of a string or a number, from "start" to "end" when they are given. Offsets are
; UTF-16 units, below 0 from the end (data_cmd.rs, as_text and substring)
astext:
    ENTER
    mov x27, x0
    ldp w9, w20, [x0, #NT_TYPE]
    ldr x19, [x0, #NT_V]
    cmp w9, #TAG_STRING
    b.eq 1f
    CSTR x1, "commands.data.modify.expected_value"
    b.hi badtag
    cmp w9, #TAG_DOUBLE
    b.hi badtag
    mov w1, #0
    mov x2, #64
    bl _nt_text
    mov x19, x0
    mov w20, w1
1:  G "start"
    cbz x0, 5f
    ldr w22, [x0, #AV_I]
    mov x0, x19
    mov w1, w20
    bl units
    mov w21, w0
    mov w23, w21
    G "end"
    cbz x0, 2f
    ldr w23, [x0, #AV_I]
    add w9, w23, w21
    cmp w23, #0
    csel w23, w9, w23, lt
2:  add w9, w22, w21
    cmp w22, #0
    csel w22, w9, w22, lt
    tbnz w22, #31, 4f
    cmp w23, w21
    b.gt 4f
    cmp w22, w23
    b.gt 4f
    mov w0, w22                         ; from there to there, in bytes
    bl 3f
    mov w22, w0
    mov w0, w23
    bl 3f
    add x19, x19, w22, uxtw
    sub w20, w0, w22
    b 5f
3:  mov w9, #0                          ; (w0 units; x19, w20) -> w0 bytes before that unit
31: cmp w9, w20
    b.hs 33f
    ldrb w10, [x19, w9, uxtw]
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.eq 32f
    cbz w0, 33f
    sub w0, w0, #1
32: add w9, w9, #1
    b 31b
33: mov w0, w9
    ret
4:  CSTR x0, "commands.data.modify.invalid_substring"
    bl _cx_msg
    sxtw x1, w22
    bl _cx_arg_i
    sxtw x1, w23
    bl _cx_arg_i
    bl _cx_failm
5:  mov x0, x19                         ; a copy, in which half a pair becomes U+FFFD
    mov w1, w20
    bl _nt_str
    bl _nt_whole
    LEAVE

; ---------------------------------------------------------------- execute store

; the words of the type, by tag type
.section __TEXT,__const
da_types: .asciz "byte", "short", "int", "long", "float", "double"
    .byte 0
.text
FN _data_store
    ENTER PC_SIZE
    mov x28, x0
    mov x19, x1
    ST 0, da_cx
    ADR x0, full
    bl _nt_begin
    ADR x20, da_types
    mov w21, #TAG_BYTE
1:  ldrb w9, [x20]
    cbz w9, 9f
    mov x0, x20
    ldr x1, [x19, #QA_T]
    bl _strcmp
    cbz w0, 2f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    b 1b
2:  ldr w9, [x19, #QA_A]
    scvtf d0, w9
    ldr d1, [x19, #QA_V]
    fmul d0, d0, d1
    fcvtzs w9, d0
    sxtb x1, w9
    cmp w21, #TAG_BYTE
    b.eq 3f
    sxth x1, w9
    cmp w21, #TAG_SHORT
    b.eq 3f
    sxtw x1, w9
    cmp w21, #TAG_INT
    b.eq 3f
    fcvtzs x1, d0
    cmp w21, #TAG_LONG
    b.eq 3f
    fcvt s1, d0
    fmov w1, s1
    cmp w21, #TAG_FLOAT
    b.eq 3f
    fmov x1, d0
3:  mov w0, w21
    bl _nt_num
    mov x22, x0
    ldr x0, [x19, #QA_S]
    bl _nt_path
    cbz x0, 9f
    mov x21, x0
    ldr w9, [x19, #QA_C]                ; 0 block, 1 entity, 2 storage
    mov w10, #PC_STORAGE
    ldr x11, [x19, #QA_R]
    cmp w9, #1
    b.hi 4f
    mov w10, #PC_ENTITY
    ldr x11, [x19, #QA_E]
    b.eq 4f
    mov w10, #PC_BLOCK
    ldr x11, [x19, #QA_D]
4:  str w10, [sp, #PC_KIND]
    str x11, [sp, #PC_WHO]
    ldp d0, d1, [x19, #QA_P]
    ldr d2, [x19, #QA_P+16]
    fcvtzs w9, d0
    fcvtzs w10, d1
    fcvtzs w11, d2
    stp w9, w10, [sp, #PC_POS]
    str w11, [sp, #PC_POS+8]
    mov x0, sp
    bl read
    cbz x0, 9f
    mov x20, x0
    mov x0, x21
    mov x1, x20
    mov x2, x22
    bl _nt_set
    tbnz w0, #31, 9f
    mov x0, sp                          ; also when nothing changed, which makes a save due
    mov x1, x20
    bl write
9:  mov x0, #1
    LEAVE
