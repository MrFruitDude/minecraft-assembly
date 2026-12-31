; Chunks with structures through the generator and the files of save.s, as stream.s does it: _gen_chunk, _save_chunk, _sg_flush.
; test/sg_save.py runs it twice, once in one go and once with the world closed after the first of 25 chunks, and compares the
; files. SG_LOSE=1 throws the saved structures away before the second session, which must make a difference. The first chunk has the nine around it decorated, so a structure that crosses
; from ring 1 to ring 2 is built in both sessions.
;   sh test/sg_build.sh t_sgsave       SG_DIR (new) SG_SEED SG_DIM SG_X SG_Z SG_SPLIT SG_LOSE
; Without SG_DIR: _save_entry_set and _save_entry_get by themselves, and how fast a search stops, in SG_TMP.
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.zerofill __DATA,__bss,path,1024,3
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,dir,8,3
.data
.p2align 3
entry_a: .byte 10, 0, 1, 'k', 1, 0, 1, 'v', 7, 0   ; k: {v: 7b}
entry_b: .byte 10, 0, 1, 'k', 1, 0, 1, 'v', 9, 0
born:   .byte 9, 0, 8, 'e', 'n', 't', 'i', 't', 'i', 'e', 's', 10, 0, 0, 0, 1, 1, 0, 1, 'v', 7, 0     ; entities: [{v: 7b}]
.set BORN, 22
.p2align 2
stopw: .long 0
.text
Lnum:                                   ; x0 name -> x0
    ENTER
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoll
1:  LEAVE
; start(): w24 dimension, w25, w26 the centre
Lstart:
    ENTER 16
    ADR x0, seed
    ldr x0, [x0]
    mov w1, w24
    CKCALL _gen_init_dim
    CHECK "a generator", x24
    ADR x9, dir
    ldr x9, [x9]
    str x9, [sp]
    ADR x0, path
    mov x1, #1024
    CSTR x2, "%s/unfinished.bin"
    bl _snprintf
    ADR x0, path
    CKCALL _gen_store
    cmp w0, #0
    cset w0, eq
    CHECK "its file", x24
    mov w0, w25
    mov w1, w26
    mov w2, #3
    bl _gen_center
    LEAVE
; place(w0 0..24) -> w0 cx, w1 cz, w2 1 for the one in the middle. Leaf
Lplace:
    mov w9, #5
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    add w0, w25, w11
    sub w0, w0, #2
    add w1, w26, w10
    sub w1, w1, #2
    cmp w10, #2
    ccmp w11, #2, #0, eq
    cset w2, eq
    ret
; session(w0 1: the one in the middle, 0: the others). x28 += ns in _gen_chunk, x27 += in _sg_flush
Lsession:
    ENTER
    mov w19, w0
    mov w20, #0
1:  mov w0, w20
    bl Lplace
    cmp w2, w19
    b.ne 2f
    bl _chunk_new
    mov x21, x0
    bl Lnow
    sub x28, x28, x0
    mov x0, x21
    CKCALL _gen_chunk
    CHECK "made", x20
    bl Lnow
    add x28, x28, x0
    mov x0, x21
    bl _save_chunk
    cmp w0, #0
    cset w0, eq
    CHECK "saved", x20
    bl Lnow
    sub x27, x27, x0
    CKCALL _sg_flush
    bl Lnow
    add x27, x27, x0
    mov x0, x21
    bl _chunk_free
2:  add w20, w20, #1
    cmp w20, #25
    b.ne 1b
    stp x27, x28, [x29, #80]         ; the caller's
    LEAVE
Lnow:
    mov w0, #8
    b _clock_gettime_nsec_np

FN _main
    ENTER 64
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    CSTR x0, "SG_SEED"
    bl Lnum
    ADR x9, seed
    str x0, [x9]
    CSTR x0, "SG_TMP"
    bl _getenv
    cbnz x0, Lentries
    CSTR x0, "SG_DIR"
    bl _getenv
    cbz x0, 9f
    ADR x9, dir
    str x0, [x9]
    bl _save_init
    cmp w0, #0
    cset x0, eq
    CHECK "the world opens", xzr
    CSTR x0, "SG_DIM"
    bl Lnum
    mov w24, w0
    CSTR x0, "SG_X"
    bl Lnum
    mov w25, w0
    CSTR x0, "SG_Z"
    bl Lnum
    mov w26, w0
    mov w0, w24
    bl _save_dim
    ADR x9, _lvl_main               ; its chunks are of that dimension
    str w24, [x9, #LVL_DIM]
    bl Lstart
    mov x27, #0
    mov x28, #0
    mov w0, #1
    bl Lsession
    CSTR x0, "SG_SPLIT"
    bl Lnum
    cbz w0, 3f
    cmp w0, #2                      ; 2: only the first session, for a server that makes the rest
    b.eq 5f
    bl _gen_free
    CSTR x0, "SG_LOSE"
    bl Lnum
    cbz w0, 2f
    ; the area any start of these chunks can lie in
    mov w19, #-16
1:  mov w20, #-16
11: add w0, w25, w19
    add w1, w26, w20
    CSTR x2, "structures"
    mov x3, #0
    mov x4, #0
    mov w5, #0
    CKCALL _save_entry_set
    add w20, w20, #1
    cmp w20, #16
    b.le 11b
    add w19, w19, #1
    cmp w19, #16
    b.le 1b
2:  bl Lstart
3:  mov w0, #0
    bl Lsession
    ; what the structures of a chunk cost
    CKCALL _gen_lend
    mov x19, x0
    mov x20, x1
    mov w0, w25
    mov w1, w26
    bl _chunk_new
    mov x21, x0
    bl _save_load_chunk
    bl Lnow
    mov x22, x0
    mov w23, #100
4:  mov x0, x19
    mov x1, x21
    CKCALL _sg_chunk
    subs w23, w23, #1
    b.ne 4b
    bl Lnow
    sub x22, x0, x22
    mov w9, #100
    udiv x22, x22, x9
    mov w9, #25
    udiv x28, x28, x9
    udiv x27, x27, x9
    stp x28, x22, [sp]
    str x27, [sp, #16]
    CSTR x0, "a chunk: %ld ns, of these _sg_chunk %ld; and _sg_flush %ld\n"
    bl _printf
    mov x0, x20
    CKCALL _gen_return
5:  bl _gen_free
    bl _save_close
    CSTR x0, "sgsave"
    bl _t_done
    LEAVE

Lborn:                                  ; -> x0 the list or 0 (the caller frees it), x1 its bytes
    mov w0, #3
    mov w1, #-5
    CSTR x2, "entities"
    b _save_entry_get
Lsetborn:                               ; x3, x4 the list or 0
    ENTER
    mov w0, #3
    mov w1, #-5
    CSTR x2, "entities"
    mov w5, #0
    bl _save_entry_set
    cmp w0, #0
    cset x0, eq
    CHECK "their list", xzr
    LEAVE
; the entries of a record, and the word that stops a search
Lentries:
    bl _save_init
    cmp w0, #0
    cset x0, eq
    CHECK "a world opens", xzr
    mov w0, #0
    bl _save_dim
.macro SETK e, len, make
    mov w0, #3
    mov w1, #-5
    CSTR x2, "k"
.ifc \e, 0
    mov x3, #0
.else
    ADR x3, \e
.endif
    mov x4, #\len
    mov w5, #\make
    CKCALL _save_entry_set
    cmp w0, #0
    cset x0, eq
    CHECK "set", x4
.endm
.macro GETK e, what
    mov w0, #3
    mov w1, #-5
    CSTR x2, "k"
    CKCALL _save_entry_get
.ifc \e, 0
    cmp x0, #0
    cset x0, eq
    CHECK "\what", xzr
.else
    mov x19, x0
    mov x20, x1
    cmp x0, #0
    ccmp x1, #10, #0, ne
    cset x0, eq
    CHECK "\what: there", x20
    cbz x19, 8f
    mov x0, x19
    ADR x1, \e
    mov x2, #10
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\what: the bytes", xzr
    mov x0, x19
    bl _free
8:
.endif
.endm
    GETK 0, "nothing in a world without the chunk"
    SETK entry_a, 10, 0
    GETK 0, "not made unasked"
    SETK entry_a, 10, 1
    GETK entry_a, "made"
    SETK entry_a, 10, 0
    GETK entry_a, "the same again"
    SETK entry_b, 10, 0
    GETK entry_b, "replaced"
    ; still no finished chunk
    mov w0, #3
    mov w1, #-5
    bl _chunk_new
    mov x21, x0
    bl _save_load_chunk
    cmp w0, #0
    cset x0, eq
    CHECK "it is not taken for a chunk", xzr
    ; a finished chunk keeps it
    mov x0, x21
    bl _save_chunk
    cmp w0, #0
    cset x0, eq
    CHECK "a chunk over it", xzr
    SETK entry_a, 10, 0
    GETK entry_a, "in a chunk"
    mov w0, #3
    mov w1, #-5
    bl _chunk_new
    mov x22, x0
    bl _save_load_chunk
    cmp w0, #1
    cset x0, eq
    CHECK "the chunk is there", xzr
    SETK 0, 0, 0
    GETK 0, "gone"
    mov x0, x22
    bl _save_load_chunk
    cmp w0, #1
    cset x0, eq
    CHECK "the chunk is still there", xzr
    ; who it was born with stays through every new save of the chunk, until entworld.s takes the list out
    bl Lborn
    cmp x0, #0
    cset x0, eq
    CHECK "nobody was born in it", xzr
    ADR x3, born
    mov x4, #BORN
    bl Lsetborn
    mov w23, #2
1:  mov x0, x22
    bl _save_chunk
    cmp w0, #0
    cset x0, eq
    CHECK "saved over them", x23
    bl Lborn
    mov x19, x0
    cmp x0, #0
    ccmp x1, #BORN, #0, ne
    cset x0, eq
    CHECK "they are still there", x23
    cbz x19, 2f
    mov x0, x19
    ADR x1, born
    mov x2, #BORN
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "byte for byte", x23
    mov x0, x19
    bl _free
2:  subs w23, w23, #1
    b.ne 1b
    mov x3, #0
    mov x4, #0
    bl Lsetborn
    mov x0, x22
    bl _save_chunk
    cmp w0, #0
    cset x0, eq
    CHECK "saved once they are gone", xzr
    bl Lborn
    cmp x0, #0
    cset x0, eq
    CHECK "they do not come back", xzr
    bl _save_close
    ; every mansion is skipped, so it goes on: 1 s, then the word is set
    ADR x0, seed
    ldr x0, [x0]
    mov w1, #0
    CKCALL _gen_init_dim
    CHECK "a generator", xzr
    CKCALL _gen_world
    CSTR x1, "minecraft:mansion"
    CKCALL _sg_find
    mov w19, w0
    CKCALL _gen_world
    mov x21, x0
    mov x0, #1
    mov x1, #1024
    bl _calloc
    mov x20, x0
    mov w9, #1
    strb w9, [x20, w19, sxtw]
    add x0, sp, #8
    mov x1, #0
    ADR x2, thread
    mov x3, #0
    bl _pthread_create
    CKCALL _gen_lend
    mov x22, x0
    mov x23, x1
    ADR x1, stopw
    CKCALL _sg_locate_stop
    mov x0, x22
    mov x1, x20
    mov w2, #0
    mov w3, #0
    mov w4, #100
    ADR x5, never
    mov x6, #0
    add x7, sp, #16
    CKCALL _sg_locate
    mov w19, w0
    bl Lnow
    ADR x9, when
    ldr x9, [x9]
    sub x20, x0, x9
    cmn w19, #1
    cset x0, eq
    CHECK "stopped", x19
    stp x19, x20, [sp]
    CSTR x0, "a search of a mansion: %d, %ld ns after the word was set\n"
    bl _printf
    mov x0, x23
    CKCALL _gen_return
    bl _gen_free
    CSTR x0, "sgsave"
    bl _t_done
    LEAVE
.zerofill __DATA,__bss,when,8,3
never:
    mov w0, #1
    ret
thread:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MOV32 w0, 1000000
    bl _usleep
    bl Lnow
    ADR x9, when
    str x0, [x9]
    ADR x9, stopw
    mov w10, #1
    stlr w10, [x9]
    mov x0, #0
    ldp x29, x30, [sp], #16
    ret
9:  CSTR x0, "SKIP sgsave: no pack or no SG_DIR\n"
    bl _printf
    mov w0, #0
    LEAVE
