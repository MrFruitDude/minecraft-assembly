; Which mobs structures bring: _sg_spawns (what the main thread asks, without a lock) against _sg_refs, _sg_inside and
; _spawn_structure_pick (which search and lock) at every block of 25 chunks around each place, for all 8 categories, over nether
; bricks and not. First while the chunks are made, then again after the world was closed and the chunks came from the disk.
;   sh test/sg_build.sh t_sgspawn      SG_DIR (new) SG_SEED SG_DIM SG_PLACES="cx,cz cx,cz", chunks
; SG_LISTS="id id": prints the lists of these structures; test/sg_spawns.py runs both and compares the lists with the game's data.
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.zerofill __DATA,__bss,path,1024,3
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,dir,8,3
.zerofill __DATA,__bss,places,8*32,3
.zerofill __DATA,__bss,lists,8*64,3     ; SO* per structure, read by this test
.zerofill __DATA,__bss,asked,64,3       ; per place: positions where 0 monsters, 1 over bricks, 2 anything else has a list
.zerofill __DATA,__bss,shown,4,2
.text
Lnum:
    ENTER
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoll
1:  LEAVE
Lnow:
    mov w0, #8
    b _clock_gettime_nsec_np
; w24 dimension, w25, w26 centre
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
    mov w0, w25
    mov w1, w26
    mov w2, #3
    bl _gen_center
    LEAVE

; same(w0 cx, w1 cz): every block of the chunk
.set F_POS, 0
.set F_WT, 16
.set F_H, 24
.set F_WG, 32
.set F_N, 40
.set F_REF, 48          ; {structure, cx, cz}[64], at x28
.set F_IN, 816          ; {SO*, piece, box}[64]
.set F_BYTES, 1840
Lsame:
    ENTER F_BYTES
    mov w19, w0
    mov w20, w1
    add x28, sp, #F_REF
    CKCALL _gen_world
    str x0, [sp, #F_WG]
    CKCALL _gen_lend
    stp x0, x1, [sp, #F_WT]
    mov w1, w19
    mov w2, w20
    mov x3, x28
    mov w4, #64
    CKCALL _sg_refs
    ; those with lists
    mov w21, w0
    mov w22, #0
    mov w23, #0
1:  cmp w22, w21
    b.hs 3f
    mov w9, #12
    umaddl x24, w22, w9, x28
    add w22, w22, #1
    ldr w25, [x24]
    ADR x26, lists
    add x26, x26, x25, lsl #3
    ldr x0, [x26]
    cbnz x0, 2f
    ldr x0, [sp, #F_WG]
    mov w1, w25
    CKCALL _sg_name
    CKCALL _spawn_structure
    str x0, [x26]
2:  ldrh w9, [x0]
    cbz w9, 1b
    mov w9, #12
    umaddl x9, w23, w9, x28
    ldr x10, [x24]
    ldr w11, [x24, #8]
    str x10, [x9]
    str w11, [x9, #8]
    add x9, sp, #F_IN
    add x9, x9, x23, lsl #4
    str x0, [x9]
    add w23, w23, #1
    ldr x0, [sp, #F_WT]
    ldp w1, w2, [x24]
    ldr w3, [x24, #8]
    CKCALL _sg_hold
    CHECK "held", x25
    b 1b
3:  str w23, [sp, #F_N]
    ldr x0, [sp, #F_H]
    CKCALL _gen_return
    mov w21, #-64                   ; y
Lsame_y:
    mov w22, #0                     ; z, x
Lsame_b:
    and w9, w22, #15
    add w9, w9, w19, lsl #4
    lsr w10, w22, #4
    add w10, w10, w20, lsl #4
    stp w9, w21, [sp, #F_POS]
    str w10, [sp, #F_POS+8]
    mov w23, #0
4:  ldr w9, [sp, #F_N]
    cmp w23, w9
    b.hs 5f
    mov w9, #12
    umaddl x9, w23, w9, x28
    ldr x0, [sp, #F_WG]
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    add x4, sp, #F_POS
    bl _sg_inside
    add x9, sp, #F_IN
    add x9, x9, x23, lsl #4
    and w10, w0, #1
    ubfx w11, w0, #1, #1
    stp w11, w10, [x9, #8]
    add w23, w23, #1
    b 4b
5:  mov w23, #0                     ; category, + 8 over bricks
6:  add x0, sp, #F_IN
    ldr w1, [sp, #F_N]
    and w2, w23, #7
    lsr w3, w23, #3
    bl _spawn_structure_pick
    mov x25, x0
    mov w26, w1
    mov x0, #0
    and w1, w23, #7
    ldp w2, w3, [sp, #F_POS]
    ldr w4, [sp, #F_POS+8]
    lsr w5, w23, #3
    bl _sg_spawns
    mov x27, x0
    cmp x0, #0
    cset w9, eq
    cmp x25, #0
    cset w10, eq
    cmp w9, w10
    ccmp w1, w26, #0, eq
    b.ne 8f
    cbz x25, 7f
    mov w10, #2
    tst w23, #7
    lsr w9, w23, #3
    csel w9, w9, w10, eq
    ADR x10, asked
    add x10, x10, x9, lsl #3
    ldr x11, [x10]
    add x11, x11, #1
    str x11, [x10]
    ldp w9, w10, [sp, #F_POS]       ; where: both sessions must give the same number
    ldr w11, [sp, #F_POS+8]
    eor w9, w9, w10, lsl #10
    eor w9, w9, w11, lsl #20
    add w9, w9, w23, lsl #5
    mul w10, w9, w9
    eor x9, x10, x9, lsl #17
    ADR x10, asked+40
    ldr x11, [x10]
    add x11, x11, x9
    str x11, [x10]
    cbz w26, 7f
    mov x1, x25
    mov w9, #20                     ; SW_SIZE
    umull x2, w26, w9
    bl _memcmp
    cbnz w0, 8f
7:  add w23, w23, #1
    cmp w23, #16
    b.ne 6b
    add w22, w22, #1
    cmp w22, #256
    b.ne Lsame_b
    add w21, w21, #1
    cmp w21, #320
    b.ne Lsame_y
    mov x0, #1
    CHECK "a chunk's lists are the same", x19
    LEAVE
8:  ADR x9, shown
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    cmp w10, #10
    b.hi 9f
    ldp w9, w10, [sp, #F_POS]
    ldr w11, [sp, #F_POS+8]
    sub sp, sp, #64
    stp x9, x10, [sp]
    stp x11, x23, [sp, #16]
    stp x25, x26, [sp, #32]
    stp x27, xzr, [sp, #48]
    CSTR x0, "  %d %d %d category %d: expected %p %d, got %p\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    CHECK "the same list", x23
    b 7b
9:  LEAVE

; the 25 chunks: w0 0 make and save, 1 load
Lround:
    ENTER
    mov w19, w0
    mov w20, #0
1:  mov w9, #5
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    add w22, w25, w11
    sub w22, w22, #2
    add w23, w26, w10
    sub w23, w23, #2
    mov w0, w22
    mov w1, w23
    bl _chunk_new
    mov x21, x0
    cbnz w19, 2f
    CKCALL _gen_chunk
    CHECK "made", x20
    mov x0, x21
    bl _save_chunk
    CKCALL _sg_flush
    b 3f
2:  bl _save_load_chunk
    cmp w0, #1
    cset w0, eq
    CHECK "loaded", x20
    bl Lnow
    mov x27, x0
    mov x0, x21
    CKCALL _sg_loaded
    bl Lnow
    sub x27, x0, x27
    ADR x9, asked
    ldr x10, [x9, #24]
    cmp x27, x10
    csel x10, x27, x10, hi
    ldr x11, [x9, #32]
    add x11, x11, x27
    stp x10, x11, [x9, #24]
3:  mov x0, x21
    bl _chunk_free
    mov w0, w22
    mov w1, w23
    bl Lsame
    add w20, w20, #1
    cmp w20, #25
    b.ne 1b
    LEAVE
; what a call costs: w0 block x, w1 z, x2 text
Lcost:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov x23, x2
    MOV32 w21, 2000000
    bl Lnow
    mov x22, x0
1:  mov x0, #0
    mov w1, #0
    mov w2, w19
    mov w3, #60
    mov w4, w20
    mov w5, #0
    bl _sg_spawns
    subs w21, w21, #1
    b.ne 1b
    bl Lnow
    sub x0, x0, x22
    MOV32 w9, 20000
    udiv x0, x0, x9
    mov w9, #100
    udiv x10, x0, x9
    msub x11, x10, x9, x0
    stp x23, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "  %s: %ld.%02ld ns\n"
    bl _printf
    LEAVE

FN _main
    ENTER 64
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    bl _spawn_init
    CSTR x0, "SG_LISTS"
    bl _getenv
    cbnz x0, Llists
    CSTR x0, "SG_SEED"
    bl Lnum
    ADR x9, seed
    str x0, [x9]
    CSTR x0, "SG_DIR"
    bl _getenv
    cbz x0, 9f
    ADR x9, dir
    str x0, [x9]
    bl _save_init
    CSTR x0, "SG_DIM"
    bl Lnum
    mov w24, w0
    bl _save_dim
    ADR x9, _lvl_main               ; its chunks are of that dimension
    str w24, [x9, #LVL_DIM]
    CSTR x0, "SG_PLACES"
    bl _getenv
    cbz x0, 9f
    mov x19, x0
    str xzr, [sp, #8]
1:  str xzr, [sp]
    mov x0, x19
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w25, w0
    ldr x9, [sp]
    ldrb w10, [x9]
    cmp w10, #','
    b.ne 5f
    add x0, x9, #1
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w26, w0
    ldr x19, [sp]
    mov w20, #0                     ; session
2:  bl Lstart
    ADR x0, asked
    mov w1, #64
    bl _bzero
    mov w0, w20
    bl Lround
    ADR x9, asked
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ldr x14, [x9, #32]
    sub sp, sp, #64
    sxtw x15, w25
    sxtw x16, w26
    stp x15, x16, [sp]
    stp x20, x10, [sp, #16]
    stp x11, x12, [sp, #32]
    mov x15, #25
    udiv x14, x14, x15
    stp x13, x14, [sp, #48]
    CSTR x0, "%ld,%ld session %d: lists for monsters at %ld blocks, over bricks %ld, other categories %ld; _sg_loaded at most %ld ns, mean %ld\n"
    bl _printf
    add sp, sp, #64
    ADR x9, asked+40
    ldr x9, [x9]
    ldr x10, [sp, #16]
    str x9, [sp, #16]
    cbz w20, 3f
    cmp x9, x10
    cset w0, eq
    CHECK "the same blocks after loading", x19
    ldr x9, [sp, #8]
    cbnz x9, 3f
    str x20, [sp, #8]
    lsl w0, w25, #4
    add w0, w0, #1600
    lsl w1, w26, #4
    CSTR x2, "a call where no structure is"
    bl Lcost
    lsl w0, w25, #4
    add w0, w0, #8
    lsl w1, w26, #4
    add w1, w1, #8
    CSTR x2, "a call in the chunk of a start"
    bl Lcost
3:  bl _gen_free
    ; without a world there is no answer
    mov x0, #0
    mov w1, #0
    mov w2, #8
    mov w3, #60
    mov w4, #8
    mov w5, #1
    bl _sg_spawns
    cmp x0, #0
    cset x0, eq
    CHECK "no world, no list", x20
    add w20, w20, #1
    cmp w20, #2
    b.ne 2b
    b 1b
5:  bl _save_close
    CSTR x0, "sgspawn"
    bl _t_done
    LEAVE
9:  mov w0, #1
    LEAVE
; per structure "id fortress", per category with a list "category piece", per entry "type constant weight min max"
Llists:
    mov x19, x0
    CSTR x1, " "
    bl _strtok
    mov x19, x0
1:  cbz x19, 9f
    mov x0, x19
    CKCALL _spawn_structure
    mov x20, x0
    cbz x20, 5f
    ldrb w9, [x20, #2]
    stp x19, x9, [sp]
    CSTR x0, "S %s %d\n"
    bl _printf
    mov w21, #0
2:  ldrb w9, [x20]
    lsr w9, w9, w21
    tbz w9, #0, 4f
    ldrb w9, [x20, #1]
    lsr w9, w9, w21
    and w9, w9, #1
    stp x21, x9, [sp]
    CSTR x0, "C %d %d\n"
    bl _printf
    add x9, x20, x21, lsl #4
    ldr x22, [x9, #8]
    ldr w23, [x9, #16]
3:  cbz w23, 4f
    ldp w9, w10, [x22]
    ldp w11, w12, [x22, #8]
    ldr w13, [x22, #16]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    CSTR x0, "E %d %d %d %d %d\n"
    bl _printf
    add x22, x22, #20
    sub w23, w23, #1
    b 3b
4:  add w21, w21, #1
    cmp w21, #8
    b.ne 2b
5:  mov x0, #0
    CSTR x1, " "
    bl _strtok
    mov x19, x0
    b 1b
9:  mov w0, #0
    bl _spawn_fortress              ; the list over nether bricks
    mov x22, x0
    mov w23, w1
    CSTR x0, "S bricks 1\nC 0 0\n"
    bl _printf
6:  cbz w23, 7f
    ldp w9, w10, [x22]
    ldp w11, w12, [x22, #8]
    ldr w13, [x22, #16]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    CSTR x0, "E %d %d %d %d %d\n"
    bl _printf
    add x22, x22, #20
    sub w23, w23, #1
    b 6b
7:  mov w0, #0
    LEAVE
