; play.s: packets that Horizon encoded with known field values (build/fixtures2/play_packets.bin and
; play_packets2.bin), chunks with every palette width (play_chunks.bin, through chunkwire.s), byte vectors
; of Horizon's own tests, whole recorded server sessions, what is sent and when, digging and predictions,
; the movement of other entities, and broken packets at the edge of readable memory.
;   tools/t.sh play netbuf nbt pack item entity ../test/stub_piston chunkwire jmath rng
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.include "test.inc"
.include "../../test/stub_net.s"
.include "../../test/stub_level.s"

; itemwire.s has its own test (t_remote, remote_items.py): here a stack keeps what the packet said
.include "needle.inc"
.text
.globl _iw_item, _iw_net
.p2align 2
_iw_net:
    mov w0, #1
_iw_item:
    ret

.set RB_SIZE, 32
.set MAXF, 64
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm

.zerofill __DATA,__bss,pcb,PCB_SIZE,3
.zerofill __DATA,__bss,on,145*8,3
.zerofill __DATA,__bss,cwc,96,3
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,fields,MAXF*8,4
.zerofill __DATA,__bss,ints,1024*8,3
.zerofill __DATA,__bss,floats,256*8,3
.zerofill __DATA,__bss,texts,4096,3
.zerofill __DATA,__bss,chat,1024,3              ; the last chat line and its kind
.zerofill __DATA,__bss,text,9*256,3             ; the last text of each PT_*
.zerofill __DATA,__bss,setlog,64*16,3           ; x, y, z, state of the last PCB_SET calls
.zerofill __DATA,__bss,v,256,3
.set V_NI, 0            ; flattened integers, floats, text bytes
.set V_NF, 8
.set V_NT, 16
.set V_ODD, 24          ; something the flattening does not know
.set V_CHATKIND, 32
.set V_NSET, 40
.set V_CHUNKS, 48
.set V_MOVED, 56        ; last PV_* + 1
.set V_STATE, 64        ; u8[8]: how often each PS_* came
.set V_HITS, 72
.set V_SPAWNED, 80
.set V_REMOVED, 88
.set V_META, 96
.set V_SETKIND, 104
.set V_SEED, 112
.set V_GUARD, 120       ; first unreadable byte
.set V_COMPARED, 128
.set V_FORGOT, 136
.set V_SLOTS, 144
.set V_TAKEN, 152       ; the listener of TakeItem found the item
.set V_NEW, 160         ; flatten as play_packets2.bin does
.set V_BANG, 168        ; the letter before a condition: 1 !, 2 *
.set V_END, 176         ; end of the packet that is flattened
.set V_AT, 184          ; what `take` reads next, and the bytes left
.set V_LAST, 200        ; the last scalar of `take`

; ---------------------------------------------------------------- the recorded world
; Every chunk of a session as the packets left it, to compare with the server's facts and with itself:
; the counts and height maps that came along, and the light, which the blocks alone decide.
.set W_USED, 0
.set W_CX, 4
.set W_CZ, 8
.set W_SKYM, 12                 ; bit i: light section i - 1 has sky data
.set W_BLKM, 16
.set W_NHEIGHT, 20
.set W_SURF, 64                 ; u16[256] WORLD_SURFACE
.set W_STATES, 576              ; u16[24 * 4096], y z x
.set W_SKY, W_STATES + 24*8192  ; u8[26 * 4096], from the section below the world
.set W_LAYERS, 26*4096
.set W_BLK, W_SKY + W_LAYERS
.set W_SIZE, W_BLK + W_LAYERS
.set WT_SHAPE, 16               ; bits of wtab: damping, emission << 8, then these
.set WT_AIR, 17
.set WT_FLUID, 18
.set WT_ENTITY, 19
.zerofill __DATA,__bss,world,8,3
.zerofill __DATA,__bss,wcur,8,3
.zerofill __DATA,__bss,wtab,65536*4,3
.zerofill __DATA,__bss,wv,128,3
.set WV_CELLS, 0
.set WV_SKIP, 8
.set WV_WRONG, 16
.set WV_FIRST, 24               ; i32 x, y, z, then kind << 16 | is << 8 | should be
.set WV_NBE, 40
.set WV_NBIOME, 48
.set WV_RELIT, 56               ; cells the client has to light anew after a change
.set MAXRELIT, 16384
.zerofill __DATA,__bss,relit,MAXRELIT*12,3      ; x, y, z of blocks whose light properties changed
.zerofill __DATA,__bss,nrelit,8,3
.zerofill __DATA,__bss,bare,96,3        ; a CWC with sizes only

; the server's facts: what the packets have shown so far
.zerofill __DATA,__bss,fv,512,3
.set F_JSON, 0
.set F_OTHERU, 8
.set F_OTHER, 24                ; 1 = there is another player in the facts
.set F_OTHERID, 28              ; -1 not seen yet
.set F_TOP, 32
.set F_LAST, 40                 ; f64[3], then yaw and pitch
.set F_HITS, 72                 ; bit per point of the path
.set F_NPATH, 76
.set F_JOIN, 80                 ; f64[3], yaw, pitch
.set F_JOINED, 112
.set F_NSPAWN, 116
.set F_NHEALTH, 120
.set F_CHEST, 124               ; 1 contents came, 2 compared
.set F_LIDS, 128                ; how often, first, last
.set F_NCHG, 140
.set F_JOINAT, 144
.set F_PATH, 168                ; f64[3][8]
.set F_ZID, 360
.set F_GONE, 364
.set F_ZLATER, 368              ; f64[3]
.set F_ZMIN, 392
.set F_ZOMBIE, 400
.set F_CHESTAT, 404             ; i32[3]
.set F_TMP, 416                 ; f64[4]
.set F_NAME, 448                ; 64 bytes
.zerofill __DATA,__bss,spawns,1024*48,3         ; type, id, position, uuid
.zerofill __DATA,__bss,healths,512*4,3
.zerofill __DATA,__bss,box,64*8,3               ; item, count of the open container
.zerofill __DATA,__bss,chatlog,16384,3
.zerofill __DATA,__bss,changes,16*40,3          ; from[3], to[3], block, how often seen, cells

.text
; projectile.s is not linked here: its table version of atan2, close enough for these tests
.globl _proj_atan2
.p2align 2
_proj_atan2:
    b _atan2

; the chunk's place in the table -> x9. Clobbers x10
.macro WAT cx, cz
    and w9, \cx, #31
    and w10, \cz, #31
    orr w9, w10, w9, lsl #5
    MOV32 w10, W_SIZE
    umull x9, w9, w10
    ADR x10, world
    ldr x10, [x10]
    add x9, x10, x9
.endm
.macro WORLD_OR_RET
    ADR x9, world
    ldr x9, [x9]
    cbnz x9, 77f
    mov w0, #0
    ret
77:
.endm
; 2048 bytes of nibbles at src, the low one first, to bytes at x11. Clobbers x13-x15
.macro NIBBLES src
    mov w13, #2048
78: ldrb w14, [\src], #1
    and w15, w14, #15
    lsr w14, w14, #4
    strb w15, [x11], #1
    strb w14, [x11], #1
    subs w13, w13, #1
    b.ne 78b
.endm
.section __TEXT,__const
.p2align 3
a_uuid: .quad 0x0102030405060708, 0x090a0b0c0d0e0f10
.text
.set CTXMAGIC, 0x123456789a
.zerofill __DATA,__bss,ctxbad,8,3
on_wbegin: ; (ctx, cx, cz, what)
    ldr x9, =CTXMAGIC
    cmp x0, x9
    b.eq 1f
    ADR x9, ctxbad
    str x9, [x9]
1:
    WORLD_OR_RET
    WAT w1, w2
    ADR x10, wcur
    str x9, [x10]
    cbz w3, 2f
    ldr w10, [x9, #W_USED]          ; light for a chunk that is not here
    ldp w11, w12, [x9, #W_CX]
    cmp w10, #1
    ccmp w11, w1, #0, eq
    ccmp w12, w2, #0, eq
    cset w0, ne
    ret
2:  mov w10, #1
    stp w10, w1, [x9]
    stp w2, wzr, [x9, #W_CZ]
    stp wzr, wzr, [x9, #W_BLKM]
    mov w0, #0
    ret
on_wforget:
    ADR x9, v
    ldr x10, [x9, #V_FORGOT]
    add x10, x10, #1
    str x10, [x9, #V_FORGOT]
    WORLD_OR_RET
    WAT w1, w2
    str wzr, [x9]
    ret
on_wsection: ; (ctx, index, states, not air, fluids)
    WORLD_OR_RET
    ENTER
    mov w19, w1
    mov x20, x2
    mov w21, w3
    mov w22, w4
    ldr x9, =CTXMAGIC
    cmp x0, x9
    ADR x9, ctxbad
    ldr x9, [x9]
    ccmp x9, #0, #0, eq
    cset w0, eq
    CHECK "the chunk ctx is the one set after _play_init", x19
    ADR x9, wcur
    ldr x0, [x9]
    add x0, x0, #W_STATES
    add x0, x0, x19, lsl #13
    mov x1, x20
    mov x2, #8192
    bl _memcpy
    ADR x9, wtab
    mov w10, #4096
    mov w11, #0
    mov w12, #0
1:  ldrh w13, [x20], #2
    ldr w13, [x9, x13, lsl #2]
    ubfx w14, w13, #WT_AIR, #1
    add w11, w11, w14
    ubfx w14, w13, #WT_FLUID, #1
    add w12, w12, w14
    subs w10, w10, #1
    b.ne 1b
    mov w10, #4096
    sub w11, w10, w11
    cmp w11, w21
    ccmp w12, w22, #0, eq
    cset w0, eq
    CHECK "blocks and fluids of a section as counted by the server", x19
    LEAVE
on_wbiome:
    ADR x9, wv
    ldr x10, [x9, #WV_NBIOME]
    add x10, x10, #1
    str x10, [x9, #WV_NBIOME]
    ret
on_wlight: ; (ctx, index -1.., sky, block)
    WORLD_OR_RET
    ADR x9, wcur
    ldr x9, [x9]
    add w1, w1, #1
    mov w10, #1
    lsl w10, w10, w1
    cbz x2, 1f
    ldr w11, [x9, #W_SKYM]
    orr w11, w11, w10
    str w11, [x9, #W_SKYM]
    MOV32 w12, W_SKY
    add x11, x9, x12
    add x11, x11, x1, lsl #12
    NIBBLES x2
1:  cbz x3, 2f
    ldr w11, [x9, #W_BLKM]
    orr w11, w11, w10
    str w11, [x9, #W_BLKM]
    MOV32 w12, W_BLK
    add x11, x9, x12
    add x11, x11, x1, lsl #12
    NIBBLES x3
2:  ret
on_wheight: ; (ctx, type, heights)
    WORLD_OR_RET
    ADR x9, wcur
    ldr x9, [x9]
    ldr w10, [x9, #W_NHEIGHT]
    add w10, w10, #1
    str w10, [x9, #W_NHEIGHT]
    cmp w1, #1
    b.ne 1f
    add x0, x9, #W_SURF
    mov x1, x2
    mov x2, #512
    b _memcpy
1:  ret
on_wblockent: ; (ctx, x, y, z, ...)
    WORLD_OR_RET
    PUSH
    bl wcell
    mov w9, #0
    cbz x0, 1f
    ldrh w9, [x0]
    ADR x10, wtab
    ldr w9, [x10, x9, lsl #2]
    ubfx w9, w9, #WT_ENTITY, #1
1:  mov w0, w9
    ADR x9, wv
    ldr x10, [x9, #WV_NBE]
    add x10, x10, #1
    str x10, [x9, #WV_NBE]
    CHECK "a block entity stands on a block that has one", x10
    POP
; (w1 x, w2 y, w3 z) -> x0 its u16 or 0
wcell:
    asr w4, w1, #4
    asr w5, w3, #4
    WAT w4, w5
    mov x0, #0
    ldp w10, w11, [x9]
    ldr w12, [x9, #W_CZ]
    cmp w10, #1
    ccmp w11, w4, #0, eq
    ccmp w12, w5, #0, eq
    b.ne 1f
    add w2, w2, #64
    cmp w2, #384
    b.hs 1f
    and w1, w1, #15
    and w3, w3, #15
    orr w1, w1, w3, lsl #4
    orr w1, w1, w2, lsl #8
    add x0, x9, #W_STATES
    add x0, x0, x1, lsl #1
1:  ret
; the highest block of each column against the height map that came along
surface: ; (x0 W*)
    ENTER
    mov x19, x0
    ADR x20, wtab
    mov w21, #0
    mov w22, #0                     ; columns that differ
1:  MOV32 w9, 383*256
    add w9, w9, w21
    add x10, x19, #W_STATES
2:  ldrh w11, [x10, w9, uxtw #1]
    ldr w11, [x20, x11, lsl #2]
    tbz w11, #WT_AIR, 3f
    subs w9, w9, #256
    b.pl 2b
3:  asr w9, w9, #8
    add w9, w9, #1
    add x10, x19, #W_SURF
    ldrh w11, [x10, w21, uxtw #1]
    cmp w9, w11
    cinc w22, w22, ne
    add w21, w21, #1
    cmp w21, #256
    b.lo 1b
    ldr w9, [x19, #W_NHEIGHT]
    cmp w9, #0
    ccmp w22, #0, #0, ne
    cset w0, eq
    CHECK "the height map fits the blocks", x22
    LEAVE
wtab_init:
    ENTER 16
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x20, x9, x10
    ADR x21, wtab
    mov w19, #0
1:  mov w0, w19
    bl _st_rec
    ldrb w9, [x0, #ST_DAMP]
    ldrb w10, [x0, #ST_LIGHT]
    orr w9, w9, w10, lsl #8
    ldr w10, [x0, #ST_FLAGS]
    MOV32 w11, SF_SHAPEOCC
    tst w10, w11
    cset w11, ne
    orr w9, w9, w11, lsl #WT_SHAPE
    tst w10, #SF_AIR
    cset w11, ne
    orr w9, w9, w11, lsl #WT_AIR
    tst w10, #SF_BLOCKENT
    cset w11, ne
    orr w9, w9, w11, lsl #WT_ENTITY
    ldrb w10, [x0, #ST_FLUID]
    cmp w10, #0
    cset w11, ne
    orr w9, w9, w11, lsl #WT_FLUID
    str w9, [x21, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, w20
    b.lo 1b
    ADR x9, bare
    ADR x10, cwc
    mov w11, #24
    mov w12, #68                    ; biomes the recorded servers registered
    stp w20, w12, [x9, #80]
    str w11, [x9, #88]
    stp w20, w12, [x10, #80]
    str w11, [x10, #88]
    LEAVE

; Light of the whole world. A light field is right exactly when every cell obeys the rule: the block's own
; light or the brightest neighbour less max(1, damping), and 15 for the sky down to the first block that
; damps. There is only one such field, since light always loses at least 1 on the way. Cells next to a
; block whose shape stops light (slabs, stairs, snow layers) are left out, and chunks without all neighbours.
wlight:
    ENTER 64
    ADR x9, wv
    stp xzr, xzr, [x9, #WV_CELLS]
    str xzr, [x9, #WV_WRONG]
    ; sections that were never sent: the sky above them, no block light
    mov w28, #0
1:  mov w0, w28
    bl wslot
    ldr w9, [x0]
    cbz w9, 5f
    mov x19, x0
    MOV32 w9, W_SKY
    add x20, x19, x9
    mov w21, #25
2:  ldr w9, [x19, #W_SKYM]
    lsr w9, w9, w21
    tbnz w9, #0, 4f
    add x22, x20, x21, lsl #12
    cmp w21, #25
    b.ne 3f
    mov x0, x22
    mov w1, #15
    mov x2, #4096
    bl _memset
    b 4f
3:  mov w23, #0
31: add x0, x22, x23, lsl #8
    add x1, x22, #4096
    mov x2, #256
    bl _memcpy
    add w23, w23, #1
    cmp w23, #16
    b.lo 31b
4:  ldr w9, [x19, #W_BLKM]
    lsr w9, w9, w21
    tbnz w9, #0, 41f
    MOV32 w9, W_BLK
    add x0, x19, x9
    add x0, x0, x21, lsl #12
    mov x1, #4096
    bl _bzero
41: subs w21, w21, #1
    b.pl 2b
5:  add w28, w28, #1
    cmp w28, #1024
    b.lo 1b
    mov w28, #0
6:  mov w0, w28
    bl wslot
    ldr w9, [x0]
    cbz w9, 8f
    mov x19, x0
    ldp w21, w22, [x19, #W_CX]
    sub w1, w21, #1
    mov w2, w22
    bl whas
    cbz x0, 8f
    mov x23, x0
    add w1, w21, #1
    mov w2, w22
    bl whas
    cbz x0, 8f
    mov x24, x0
    mov w1, w21
    sub w2, w22, #1
    bl whas
    cbz x0, 8f
    mov x25, x0
    mov w1, w21
    add w2, w22, #1
    bl whas
    cbz x0, 8f
    mov x26, x0
    mov w27, #0
7:  mov w20, w27
    bl wcolumn
    add w27, w27, #1
    cmp w27, #256
    b.lo 7b
8:  add w28, w28, #1
    cmp w28, #1024
    b.lo 6b
    LEAVE
wslot: ; (w0 number) -> x0
    MOV32 w9, W_SIZE
    umull x0, w0, w9
    ADR x9, world
    ldr x9, [x9]
    add x0, x9, x0
    ret
whas: ; (w1 cx, w2 cz) -> x0 W* or 0
    WAT w1, w2
    ldp w10, w11, [x9]
    ldr w12, [x9, #W_CZ]
    cmp w10, #1
    ccmp w11, w1, #0, eq
    ccmp w12, w2, #0, eq
    csel x0, x9, xzr, eq
    ret
; the brightest of the six -> w14. x8 is the own light at cell 0, x0..x3 the neighbours'
.macro BRIGHTEST
    ldrb w14, [x0, x10]
.irp r, x1, x2, x3
    ldrb w15, [\r, x10]
    cmp w15, w14
    csel w14, w15, w14, hi
.endr
    add x17, x8, x10
    ldrb w15, [x17, #256]
    cmp w15, w14
    csel w14, w15, w14, hi
    ldurb w15, [x17, #-256]
    cmp w15, w14
    csel w14, w15, w14, hi
    subs w14, w14, w16
    csel w14, w14, wzr, gt
    ldrb w15, [x17]
.endm
; x19 the chunk, x23 west, x24 east, x25 north, x26 south, w20 column z << 4 | x
wcolumn:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x26, [sp, #48]
    str x27, [sp, #64]
    and w9, w20, #15
    lsr w10, w20, #4
.macro SIDE to, chunk, at, edge, inside, outside
    mov x11, #\inside
    mov x12, #\outside
    cmp \at, #\edge
    csel \to, \chunk, x19, eq
    csel x11, x12, x11, eq
    add \to, \to, x11, lsl #1       ; for the u16 states
    str x11, [sp, #72]
.endm
    ; states: x4..x7, light: x0..x3
    MOV32 w13, W_SKY + 4096
.macro BOTH light, states, chunk, at, edge, inside, outside
    SIDE \states, \chunk, \at, \edge, \inside, \outside
    sub \light, \states, x11
    add \light, \light, x13
    add \states, \states, #W_STATES
.endm
    BOTH x0, x4, x23, w9, 0, -1, 15
    BOTH x1, x5, x24, w9, 15, 1, -15
    BOTH x2, x6, x25, w10, 0, -16, 240
    BOTH x3, x7, x26, w10, 15, 16, -240
    add x8, x19, x13
    add x9, x19, #W_STATES
    ADR x11, wtab
    MOV32 w10, 383*256
    add w10, w10, w20
    mov w12, #1                     ; under the open sky; 2 = perhaps
    mov w27, #0                     ; the block above
    MOV32 w25, W_LAYERS
    ADR x26, wv
1:  ldrh w13, [x9, x10, lsl #1]
    ldr w13, [x11, x13, lsl #2]
    orr w21, w13, w27
    ; what the sky sees
    tst w13, #255
    csel w12, wzr, w12, ne
    cmp w12, #1
    b.ne 2f
    tbz w21, #WT_SHAPE, 2f
    mov w12, #2
2:  mov w27, w13
.irp r, x4, x5, x6, x7
    ldrh w14, [\r, x10, lsl #1]
    ldr w14, [x11, x14, lsl #2]
    orr w21, w21, w14
.endr
    subs w14, w10, #256
    b.lt 3f
    ldrh w14, [x9, x14, lsl #1]
    ldr w14, [x11, x14, lsl #2]
    orr w21, w21, w14
3:  tbz w21, #WT_SHAPE, 4f
    ldr x14, [x26, #WV_SKIP]
    add x14, x14, #1
    str x14, [x26, #WV_SKIP]
    b 9f
4:  ldr x14, [x26, #WV_CELLS]
    add x14, x14, #1
    str x14, [x26, #WV_CELLS]
    and w16, w13, #255
    cmp w16, #1
    csinc w16, w16, wzr, hs         ; max(1, damping)
    BRIGHTEST
    mov w22, #0
    cmp w12, #1
    mov w17, #15
    csel w14, w17, w14, eq
    cmp w15, w14
    b.eq 5f
    cmp w12, #2
    ccmp w15, #15, #0, eq
    b.eq 5f
    bl wwrong
5:  ; block light
    and w16, w13, #255
    cmp w16, #1
    csinc w16, w16, wzr, hs
.irp r, x0, x1, x2, x3, x8
    add \r, \r, x25
.endr
    BRIGHTEST
    ubfx w17, w13, #8, #8
    cmp w17, w14
    csel w14, w17, w14, hi
    mov w22, #1
    cmp w15, w14
    b.eq 6f
    bl wwrong
6:
.irp r, x0, x1, x2, x3, x8
    sub \r, \r, x25
.endr
9:  subs w10, w10, #256
    b.ge 1b
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x25, x26, [sp, #48]
    ldr x27, [sp, #64]
    ldp x29, x30, [sp], #80
    ret
; A cell that does not obey: w15 is, w14 should be, w22 0 sky 1 block, w10 cell, w20 column. The server sends
; new light only for chunks on the border of the view (lan/hub/block_changes.rs broadcast_light_changes), so
; within 15 steps of a block that changed its light the client has to do it, for the sky also below that.
; Anywhere else it is wrong. Keeps everything but x16, x17
wwrong:
    stp x0, x1, [sp, #-64]!
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    ldp w0, w1, [x19, #W_CX]
    and w2, w20, #15
    add w0, w2, w0, lsl #4          ; x
    lsr w2, w20, #4
    add w1, w2, w1, lsl #4          ; z
    lsr w2, w10, #8
    sub w2, w2, #64                 ; y
    ADR x3, relit
    ADR x4, nrelit
    ldr w4, [x4]
1:  cbz w4, 3f
    ldp w5, w16, [x3]
    ldr w17, [x3, #8]
    add x3, x3, #12
    sub w4, w4, #1
    subs w5, w5, w0
    cneg w5, w5, mi
    subs w17, w17, w1
    cneg w17, w17, mi
    add w5, w5, w17
    subs w16, w2, w16               ; how far above the change
    cneg w17, w16, mi
    cbnz w22, 2f
    cmp w16, #0
    csel w17, w16, wzr, gt
2:  add w5, w5, w17
    cmp w5, #15
    b.hi 1b
    ldr x16, [x26, #WV_RELIT]
    add x16, x16, #1
    str x16, [x26, #WV_RELIT]
    b 4f
3:  ldr x17, [x26, #WV_WRONG]
    add x16, x17, #1
    str x16, [x26, #WV_WRONG]
    cbnz x17, 4f
    stp w0, w2, [x26, #WV_FIRST]
    orr w16, w14, w15, lsl #8
    orr w16, w16, w22, lsl #16
    stp w1, w16, [x26, #WV_FIRST+8]
4:  ldp x2, x3, [sp, #16]
    ldp x4, x5, [sp, #32]
    ldp x0, x1, [sp], #64
    ret

; A chunk whose section data is one byte shorter must be refused: then nothing was left over behind the
; last section. (x0 packet, x1 bytes)
tight:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _rt_alloc
    mov x21, x0
    add x9, x19, #8
    bl leb
    mov w22, w0
1:  cbz w22, 2f
    bl leb
    bl leb
    add x9, x9, x0, lsl #3
    sub w22, w22, #1
    b 1b
2:  mov x23, x9                     ; the length
    bl leb
    mov x24, x9                     ; the sections
    mov w25, w0
    sub x26, x23, x19
    mov x0, x21
    mov x1, x19
    mov x2, x26
    bl _memcpy
    sub w9, w25, #1
    add x10, x21, x26
    sub x11, x24, x23
3:  and w12, w9, #127
    lsr w9, w9, #7
    subs x11, x11, #1
    orr w13, w12, #128
    csel w12, w12, w13, eq
    strb w12, [x10], #1
    b.ne 3b
    mov x0, x10
    mov x1, x24
    sub x2, x25, #1
    mov x27, x10
    bl _memcpy
    add x0, x27, x25
    sub x0, x0, #1
    add x1, x24, x25                ; the rest behind the sections
    add x2, x19, x20
    sub x2, x2, x1
    bl _memcpy
    ADR x0, bare
    mov x1, x21
    sub x2, x20, #1
    CKCALL _cw_chunk
    cmn w0, #1
    cset w0, eq
    CHECK "nothing is left behind the last section", x25
    mov x0, x21
    bl _rt_free
    LEAVE
leb: ; x9 -> w0, x9 behind it
    mov w0, #0
    mov w10, #0
1:  ldrb w11, [x9], #1
    and w12, w11, #127
    lsl w12, w12, w10
    orr w0, w0, w12
    add w10, w10, #7
    tbnz w11, #7, 1b
    ret

; ---------------------------------------------------------------- the server's facts
; after(cstr text, cstr pattern) -> behind the pattern, or 0
after:
    PUSH
    stp x1, x1, [sp, #-16]!
    cbz x0, 1f
    bl _strstr
    cbz x0, 1f
    str x0, [sp, #8]
    ldr x0, [sp]
    bl _strlen
    ldr x9, [sp, #8]
    add x0, x9, x0
1:  add sp, sp, #16
    POP
.macro AFTER text
    CSTR x1, "\text"
    bl after
.endm
; FACT "key" -> x0 behind the key in the facts, or 0
.macro FACT text
    ADR x9, fv
    ldr x0, [x9]
    AFTER "\text"
.endm
; numbers(x0 text, x1 f64 out[], w2 n) -> x0 behind them
numbers:
    ENTER 16
    mov x19, x1
    mov w20, w2
1:  ldrb w9, [x0], #1
    cbz w9, 3f
    sub w10, w9, #'0'
    cmp w10, #9
    b.ls 2f
    cmp w9, #'-'
    b.ne 1b
2:  sub x0, x0, #1
    mov x1, sp
    bl _strtod
    str d0, [x19], #8
    ldr x0, [sp]
    subs w20, w20, #1
    b.ne 1b
3:  LEAVE
; word(x0 text, x1 out): the next quoted text, at most 63 bytes -> x0 behind it
word:
1:  ldrb w9, [x0], #1
    cbz w9, 3f
    cmp w9, #'"'
    b.ne 1b
    add x10, x1, #63
2:  ldrb w9, [x0], #1
    cmp w9, #'"'
    b.eq 3f
    cbz w9, 3f
    strb w9, [x1], #1
    cmp x1, x10
    b.lo 2b
3:  strb wzr, [x1]
    ret
; uuid(x0 text, x1 out u64[2]): 32 hex digits after the next quote
uuid:
1:  ldrb w9, [x0], #1
    cmp w9, #'"'
    b.ne 1b
    mov w10, #2
2:  mov x11, #0
    mov w12, #16
3:  ldrb w9, [x0], #1
    sub w13, w9, #'0'
    sub w14, w9, #'a' - 10
    cmp w13, #10
    csel w13, w13, w14, lo
    orr x11, x13, x11, lsl #4
    subs w12, w12, #1
    b.ne 3b
    str x11, [x1], #8
    subs w10, w10, #1
    b.ne 2b
    ret
; dist(x0 a, x1 b) -> d0
dist:
    movi d0, #0
    mov w9, #3
1:  ldr d1, [x0], #8
    ldr d2, [x1], #8
    fsub d1, d1, d2
    fmul d1, d1, d1
    fadd d0, d0, d1
    subs w9, w9, #1
    b.ne 1b
    fsqrt d0, d0
    ret
; w0 = 1 if d0 is below the constant
.macro BELOW bits
    MOV64 x9, \bits
    fmov d1, x9
    fcmp d0, d1
    cset w0, mi
.endm
.set E_6, 0x3eb0c6f7a0b5ed8d    ; 1e-6
.set E_2048, 0x3f40000000000000 ; 1/2048: half the step of a short move, and more
.set E_1, 0x3ff0000000000000

facts_begin: ; (x0 json or 0)
    ENTER
    ADR x19, fv
    mov x20, x0
    mov x0, x19
    mov x1, #512
    bl _bzero
    str x20, [x19]
    mov w9, #-1
    str w9, [x19, #F_OTHERID]
    str w9, [x19, #F_ZID]
    MOV64 x9, 0x4059000000000000    ; 100
    str x9, [x19, #F_ZMIN]
    ADR x0, chatlog
    strb wzr, [x0]
    ADR x0, box
    mov x1, #64*8
    bl _bzero
    cbz x20, 9f
    FACT "\"other\":"
    cbz x0, 2f
    mov w9, #1
    str w9, [x19, #F_OTHER]
    AFTER "\"uuid\":"
    add x1, x19, #F_OTHERU
    bl uuid
    FACT "\"other_path\":"
    mov x21, x0
    AFTER "]\n ]"
    mov x22, x0
    add x23, x19, #F_PATH
1:  mov x0, x21
    mov x1, x23
    mov w2, #3
    bl numbers
    mov x21, x0
    add x23, x23, #24
    ldr w9, [x19, #F_NPATH]
    add w9, w9, #1
    str w9, [x19, #F_NPATH]
    cmp w9, #8
    b.hs 2f
    add x9, x21, #16                ; the last one's brackets
    cmp x9, x22
    b.lo 1b
2:  FACT "\"zombie_later\":"
    cbz x0, 3f
    AFTER "\"position\":"
    add x1, x19, #F_ZLATER
    mov w2, #3
    bl numbers
    mov w9, #1
    str w9, [x19, #F_ZOMBIE]
3:  FACT "\"chest_at\":"
    cbz x0, 4f
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    ldp d0, d1, [x19, #F_TMP]
    ldr d2, [x19, #F_TMP+16]
    fcvtzs w9, d0
    fcvtzs w10, d1
    fcvtzs w11, d2
    str w9, [x19, #F_CHESTAT]
    str w10, [x19, #F_CHESTAT+4]
    str w11, [x19, #F_CHESTAT+8]
    ADR x23, changes                ; it is a change like the others
    bl store3
    add x23, x23, #12
    bl store3
    CSTR x0, "minecraft:chest"
    bl _st_find
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    stp w9, wzr, [x23, #12]
    mov w9, #1
    str w9, [x23, #20]
    str w9, [x19, #F_NCHG]
4:  ; the changed blocks: "pos" or "from" and "to", "after"
    FACT "\"blocks_changed\":"
    cbz x0, 9f
    mov x21, x0
    AFTER "\n ]"
    mov x22, x0
    ADR x23, changes
5:  mov x0, x21
    AFTER "{"
    cbz x0, 9f
    cmp x0, x22
    b.hs 9f
    mov x24, x0
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    mov x25, x0
    bl store3
    add x23, x23, #12
    mov x0, x24
    mov x1, x25
    bl is_from
    cbz w0, 6f
    mov x0, x25
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
6:  bl store3
    sub x23, x23, #12
    mov x0, x24
    AFTER "\"after\":"
    add x1, x19, #F_NAME
    bl word
    mov x21, x0
    add x0, x19, #F_NAME
    bl _st_find
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    stp w9, wzr, [x23, #24]
    ldp w10, w11, [x23]
    ldp w12, w13, [x23, #8]
    ldp w14, w15, [x23, #16]
    sub w10, w13, w10
    sub w11, w14, w11
    sub w12, w15, w12
    add w10, w10, #1
    madd w10, w10, w11, w10
    madd w10, w10, w12, w10
    str w10, [x23, #32]
    add x23, x23, #40
    ldr w9, [x19, #F_NCHG]
    add w9, w9, #1
    str w9, [x19, #F_NCHG]
    b 5b
9:  LEAVE
store3: ; x23 <- F_TMP as integers
    ldp d0, d1, [x19, #F_TMP]
    ldr d2, [x19, #F_TMP+16]
    fcvtzs w9, d0
    fcvtzs w10, d1
    fcvtzs w11, d2
    stp w9, w10, [x23]
    str w11, [x23, #8]
    ret
is_from: ; (x0 entry, x1 behind its first numbers) -> 1 if it has a "from"
    PUSH
    str x1, [sp, #-16]!
    AFTER "\"from\":"
    ldr x1, [sp], #16
    cmp x0, #0
    ccmp x0, x1, #2, ne
    cset w0, lo
    POP

; a block changed: into the world, and into the list of changes the facts know. (w1 x, w2 y, w3 z, w4 state)
wset:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    bl wcell
    cbz x0, 1f
    ldrh w9, [x0]
    strh w22, [x0]
    ADR x10, wtab
    ldr w11, [x10, x9, lsl #2]
    ldr w12, [x10, x22, lsl #2]
    eor w11, w11, w12
    tst w11, #0x1ffff               ; damping, own light, shape
    b.eq 1f
    ADR x9, nrelit
    ldr w10, [x9]
    MOV32 w11, MAXRELIT
    cmp w10, w11
    cset w0, lo
    b.hs 11f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, relit
    add w10, w10, w10, lsl #1
    add x9, x9, w10, uxtw #2
    stp w19, w20, [x9]
    str w21, [x9, #8]
    b 1f
11: CHECK "room for the changes", #0
1:  mov w0, w22
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    ADR x9, fv
    ldr w24, [x9, #F_NCHG]
    ADR x25, changes
2:  cbz w24, 9f
    ldp w10, w11, [x25]
    ldp w12, w13, [x25, #8]
    ldp w14, w15, [x25, #16]
    cmp w19, w10
    b.lt 3f
    cmp w19, w13
    b.gt 3f
    cmp w20, w11
    b.lt 3f
    cmp w20, w14
    b.gt 3f
    cmp w21, w12
    b.lt 3f
    cmp w21, w15
    b.gt 3f
    ldp w9, w10, [x25, #24]
    cmp w9, w23
    cinc w10, w10, eq
    str w10, [x25, #28]
3:  add x25, x25, #40
    sub w24, w24, #1
    b 2b
9:  LEAVE

facts_packet: ; (w0 id) after it was applied
    ENTER
    ADR x19, fv
    ldr x9, [x19]
    cbz x9, 9f
    ; health
    ADR x9, vt
    ldr w10, [x9, #VT_HEALTH]
    ldr w11, [x19, #F_NHEALTH]
    ADR x12, healths
    cbz w11, 1f
    sub w13, w11, #1
    ldr w13, [x12, w13, uxtw #2]
    cmp w13, w10
    b.eq 2f
1:  cmp w11, #512
    b.hs 2f
    str w10, [x12, w11, uxtw #2]
    add w11, w11, #1
    str w11, [x19, #F_NHEALTH]
2:  ; the chest, as soon as it is open
    ldr w9, [x19, #F_CHEST]
    cmp w9, #1
    b.ne 3f
    mov w9, #2
    str w9, [x19, #F_CHEST]
    FACT "\"chest\":"
    AFTER "\"items\":"
    ADR x1, box
    mov w2, #8
    mov w3, #27
    bl items_are
    CHECK "what the chest holds when it opens", #0
3:  ; those who move: far enough to reach where the packets sent them
    ldr w9, [x19, #F_OTHERID]
    ldr w10, [x19, #F_GONE]
    cmp w9, #0
    ccmp w10, #0, #0, ge
    cset w20, eq
    ldr w9, [x19, #F_ZID]
    cmp w9, #0
    cset w21, ge
    orr w9, w20, w21
    cbz w9, 9f
    mov w22, #8
4:  bl _play_tick_entities
    subs w22, w22, #1
    b.ne 4b
    cbz w20, 7f
    ldr w0, [x19, #F_OTHERID]
    bl _play_ent
    cbz x0, 7f
    mov x22, x0
    ldp x9, x10, [x22, #EN_POS]
    ldr x11, [x22, #EN_POS+16]
    stp x9, x10, [x19, #F_LAST]
    str x11, [x19, #F_LAST+16]
    ldr x9, [x22, #EN_YAW]
    str x9, [x19, #F_LAST+24]
    ldr d0, [x19, #F_TOP]
    ldr d1, [x22, #EN_POS+8]
    fmaxnm d0, d0, d1
    str d0, [x19, #F_TOP]
    mov w23, #0
    add x24, x19, #F_PATH
5:  ldr w9, [x19, #F_NPATH]
    cmp w23, w9
    b.hs 7f
    add x0, x22, #EN_POS
    mov x1, x24
    bl dist
    BELOW E_2048
    lsl w0, w0, w23
    ldr w9, [x19, #F_HITS]
    orr w9, w9, w0
    str w9, [x19, #F_HITS]
    add w23, w23, #1
    add x24, x24, #24
    b 5b
7:  cbz w21, 9f
    ldr w0, [x19, #F_ZID]
    bl _play_ent
    cbz x0, 9f
    add x0, x0, #EN_POS
    add x1, x19, #F_ZLATER
    bl dist
    ldr d1, [x19, #F_ZMIN]
    fminnm d0, d0, d1
    str d0, [x19, #F_ZMIN]
9:  LEAVE

; items_are(x0 "[{count: 5, Slot: 0b, id: \"..\"}..]", x1 first {item, count}, w2 bytes per slot, w3 slots)
; -> 1 if these stacks and no others are there
items_are:
    ENTER 80
    cbz x0, 8f
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
    AFTER "}]"
    mov x24, x0
1:  mov x0, x19
    AFTER "count: "
    cbz x0, 3f
    cmp x0, x24
    b.hs 3f
    mov x1, #0
    mov w2, #10
    mov x19, x0
    bl _strtol
    mov w25, w0
    mov x0, x19
    AFTER "Slot: "
    mov x19, x0
    mov x1, #0
    mov w2, #10
    bl _strtol
    mov w26, w0
    mov x0, x19
    AFTER "id: \\\""
    mov x19, x0
    mov x9, sp
2:  ldrb w10, [x0], #1
    cmp w10, #'\\'
    b.eq 21f
    strb w10, [x9], #1
    b 2b
21: strb wzr, [x9]
    mov x0, sp
    bl _item_find
    umull x9, w26, w21
    add x9, x20, x9
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, w25, #0, eq
    b.ne 8f
    add w23, w23, #1
    b 1b
3:  cbz w23, 8f                     ; no other stacks
4:  ldr w9, [x20, #4]
    cmp w9, #0
    cset w9, gt
    sub w23, w23, w9
    add x20, x20, w21, uxtw
    subs w22, w22, #1
    b.ne 4b
    cmp w23, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE

; closest(w0 type, x1 f64 at[3]) -> d0 how near an entity of that type appeared
closest:
    ENTER
    mov w19, w0
    mov x20, x1
    MOV64 x9, 0x4059000000000000
    fmov d8, x9
    ADR x21, spawns
    ADR x9, fv
    ldr w22, [x9, #F_NSPAWN]
1:  cbz w22, 3f
    ldr w9, [x21]
    cmp w9, w19
    b.ne 2f
    add x0, x21, #8
    mov x1, x20
    bl dist
    fminnm d8, d8, d0
2:  add x21, x21, #48
    sub w22, w22, #1
    b 1b
3:  fmov d0, d8
    LEAVE
.macro APPEARS what, key, type, bits
    FACT "\key"
    cbz x0, 88f
    AFTER "\"position\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    CSTR x0, "\type"
    bl _ent_find
    add x1, x19, #F_TMP
    bl closest
    BELOW \bits
    CHECK "\what", #0
88:
.endm

facts_end: ; (x0 session)
    ENTER 32
    mov x20, x0
    ADR x19, fv
    ldr x9, [x19]
    cbz x9, 99f
    FACT "\"player\":"
    cbz x0, 99f                     ; the other side: no facts of its own
    mov x21, x0
    ADR x22, _play_me
    ; who and where
    AFTER "\"position\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    add x0, x19, #F_TMP
    add x1, x19, #F_JOIN
    bl dist
    BELOW E_6
    CHECK "where the player joined", #0
    mov x0, x21
    AFTER "\"rotation\":"
    cbz x0, 12f                     ; the LAN recording has none
    add x1, x19, #F_TMP
    mov w2, #2
    bl numbers
    ldp d0, d1, [x19, #F_TMP]
    ldp s2, s3, [x19, #F_JOIN+24]
    fcvt d2, s2
    fcvt d3, s3
    fcmp d0, d2
    fccmp d1, d3, #0, eq
    cset w0, eq
    CHECK "where the player looks", #0
12:
    mov x0, x21
    AFTER "\"game_mode\":"
    add x1, x19, #F_TMP
    mov w2, #1
    bl numbers
    ldr d0, [x19, #F_TMP]
    fcvtzs w9, d0
    ldr w10, [x22, #PM_MODE]
    cmp w9, w10
    cset w0, eq
    CHECK "the game mode", x10
    mov x0, x21
    AFTER "\"uuid\":"
    mov x1, sp
    bl uuid
    mov x0, sp
    bl _play_info
    mov x23, x0
    cbz x0, 1f
    mov x0, x21
    AFTER "\"name\":"
    add x1, x19, #F_NAME
    bl word
    add x0, x19, #F_NAME
    add x1, x23, #PI_NAME
    bl is
1:  CHECK "the player's name under the player's uuid", #0
    ; the arena: 25 by 25 of stone, eight blocks of air above
    FACT "\"floor_is_stone\": true"
    cbz x0, 4f
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w28, w0
    FACT "\"arena_middle\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    ldp d0, d1, [x19, #F_TMP]
    ldr d2, [x19, #F_TMP+16]
    fcvtzs w23, d0
    fcvtzs w24, d1
    fcvtzs w25, d2
    mov w26, #0                     ; cells of 625
    mov w27, #0                     ; floor blocks | others << 16
2:  mov w9, #25
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    sub w10, w10, #12
    sub w11, w11, #12
    add w10, w10, w23
    add w11, w11, w25
    stp w10, w11, [sp, #16]
    mov w1, w10
    sub w2, w24, #1
    mov w3, w11
    bl wcell
    cbz x0, 21f
    ldrh w9, [x0]
    cmp w9, w28
    cinc w27, w27, eq
21: mov w21, #0
3:  ldp w1, w3, [sp, #16]
    add w2, w24, w21
    bl wcell
    cbz x0, 31f
    ldrh w9, [x0]
    ADR x10, wtab
    ldr w9, [x10, x9, lsl #2]
    tbnz w9, #WT_AIR, 31f
    add w27, w27, #1, lsl #12
31: add w21, w21, #1
    cmp w21, #8
    b.lo 3b
    add w26, w26, #1
    cmp w26, #625
    b.lo 2b
    and w9, w27, #0xfff
    cmp w9, #625
    cset w0, eq
    CHECK "the floor is stone", x9
    ; the recorder clears it at the end
    lsr w9, w27, #12
    cmp w9, #0
    cset w0, eq
    CHECK "nothing stands on it", x9
4:  FACT "\"floor_block\":"
    cbz x0, 5f
    AFTER "\"pos\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    CSTR x0, "minecraft:stone"
    bl block_there
    CHECK "the block under the player", #0
    FACT "\"chunks\":"
    add x1, x19, #F_TMP
    mov w2, #1
    bl numbers
    bl chunks_held
    ldr d0, [x19, #F_TMP]
    fcvtzs w9, d0
    cmp w9, w0
    cset w0, eq
    CHECK "as many chunks as the client held", x9
    FACT "\"tracked\":"
    add x1, x19, #F_TMP
    mov w2, #1
    bl numbers
    mov w0, #2
    bl _play_count
    ldr d0, [x19, #F_TMP]
    fcvtzs w9, d0
    cmp w9, w0
    cset w0, eq
    CHECK "as many entities as the client tracked", x9
5:  ; changed blocks: each cell got that block at some time, and the last ones still have it
    ldr w23, [x19, #F_NCHG]
    ADR x24, changes
    mov w25, #0
6:  cmp w25, w23
    b.hs 7f
    ldp w9, w10, [x24, #28]
    cmp w9, w10
    cset w0, hs
    CHECK "a change the server made", x25
    add x24, x24, #40
    add w25, w25, #1
    b 6b
7:
8:  APPEARS "the zombie appears where it was summoned", "\"zombie_at_start\":", "minecraft:zombie", E_1
    APPEARS "the item appears where it was summoned", "\"item_at_start\":", "minecraft:item", E_1
    APPEARS "the dropped diamond", "\"dropped\":", "minecraft:item", 0x4000000000000000
    ldr w9, [x19, #F_ZOMBIE]
    cbz w9, 9f
    ldr d0, [x19, #F_ZMIN]
    BELOW 0x3fd0000000000000        ; a quarter: the server looked between two packets
    CHECK "the zombie walks where the server saw it", #0
9:  FACT "\"item_picked_up\":"
    cbz x0, 10f
    AFTER "\"inventory\":"
    ADR x1, iv
    mov w2, #SK_SIZE
    mov w3, #36
    bl items_are
    CHECK "the apples are in the inventory", #0
    ADR x9, v
    ldr x9, [x9, #V_TAKEN]
    cmp x9, #0
    cset w0, ne
    CHECK "the item was there when it was taken", #0
10: ldr w9, [x19, #F_OTHER]
    cbz w9, 11f
    ldr w9, [x19, #F_OTHERID]
    mvn w0, w9
    lsr w0, w0, #31
    CHECK "the other player came", x9
    FACT "\"joined_at\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    add x0, x19, #F_TMP
    add x1, x19, #F_JOINAT
    bl dist
    BELOW E_6
    CHECK "where it joined", #0
    ldp w9, w10, [x19, #F_HITS]
    mov w11, #1
    lsl w11, w11, w10
    sub w11, w11, #1
    cmp w10, #3
    ccmp w9, w11, #0, eq
    cset w0, eq
    CHECK "it walks its path", x9
    FACT "\"top\":"
    add x1, x19, #F_TMP
    mov w2, #1
    bl numbers
    ldr d0, [x19, #F_TMP]
    ldr d1, [x19, #F_TOP]
    fabd d0, d0, d1
    BELOW 0x3fb999999999999a        ; 0.1: not every tick is sent
    CHECK "it jumps", #0
    FACT "\"other_end\":"
    add x1, x19, #F_TMP
    mov w2, #3
    bl numbers
    add x0, x19, #F_TMP
    add x1, x19, #F_LAST
    bl dist
    BELOW E_2048
    CHECK "where it ends", #0
    FACT "\"other_end\":"
    AFTER "\"rotation\":"
    add x1, x19, #F_TMP
    mov w2, #2
    bl numbers
    ldp d0, d1, [x19, #F_TMP]
    ldp s2, s3, [x19, #F_LAST+24]
    fcvt d2, s2
    fcvt d3, s3
    fabd d0, d0, d2
    fabd d1, d1, d3
    fmaxnm d0, d0, d1
    BELOW 0x3ff6800000000000        ; one step of a byte angle, 1.40625
    CHECK "where it looks at the end", #0
    ldr w0, [x19, #F_GONE]
    CHECK "it leaves", #0
11: ; every chat line
    FACT "\"chat\":"
    cbz x0, 13f
    mov x21, x0
    mov w23, #0
12: mov x0, x21
    AFTER "\"text\":"
    cbz x0, 12f
    add x1, x19, #F_NAME
    bl word
    mov x21, x0
    ADR x0, chatlog
    add x1, x19, #F_NAME
    bl _strstr
    cmp x0, #0
    cset w0, ne
    CHECK "a chat line", x23
    add w23, w23, #1
    b 12b
12: cmp w23, #2
    cset w0, eq
    CHECK "both chat lines", x23
13: ldr w9, [x19, #F_CHESTAT+4]
    cbz w9, 14f
    FACT "\"chest_contents_at_end\":"
    ADR x1, box
    mov w2, #8
    mov w3, #27
    bl items_are
    CHECK "what the chest holds at the end", #0
    ldr w9, [x19, #F_CHEST]
    cmp w9, #2
    cset w0, eq
    CHECK "it was opened", x9
    ldp w9, w10, [x19, #F_LIDS]
    ldr w11, [x19, #F_LIDS+8]
    cmp w9, #2
    ccmp w10, #1, #0, eq
    ccmp w11, #0, #0, eq
    cset w0, eq
    CHECK "the lid opens and closes", x9
14: FACT "\"health_samples\":"
    cbz x0, 17f
    mov x21, x0
    AFTER "]"
    mov x23, x0
    mov w24, #0
15: mov x0, x21
    add x1, x19, #F_TMP
    mov w2, #1
    bl numbers
    cmp x0, x23
    b.hs 16f
    mov x21, x0
    ldr d0, [x19, #F_TMP]
    ldr w9, [x19, #F_NHEALTH]
    ADR x10, healths
    mov w0, #0
151: cbz w9, 152f
    ldr s1, [x10], #4
    fcvt d1, s1
    fabd d1, d1, d0
    MOV64 x11, 0x3f50624dd2f1a9fc   ; 0.001
    fmov d2, x11
    fcmp d1, d2
    csinc w0, w0, wzr, pl
    sub w9, w9, #1
    b 151b
152: CHECK "a health the server saw", x24
    add w24, w24, #1
    b 15b
16: cmp w24, #14
    cset w0, eq
    CHECK "all of them", x24
    ADR x0, text + PT_DEATH*256
    CSTR x1, "RecDeath was slain by Zombie"
    bl is
    CHECK "the death message", #0
    ADR x9, v + V_STATE
    ldrb w9, [x9, #PS_DEAD]
    cmp w9, #0
    cset w0, ne
    CHECK "it died", x9
17:
99: LEAVE
; block_there(x0 name): the block at F_TMP -> 1
block_there:
    ENTER
    bl _st_find
    bl _st_rec
    ldrh w20, [x0, #ST_BLOCK]
    ADR x19, fv
    ldp d0, d1, [x19, #F_TMP]
    ldr d2, [x19, #F_TMP+16]
    fcvtzs w1, d0
    fcvtzs w2, d1
    fcvtzs w3, d2
    bl wcell
    cbz x0, 1f
    ldrh w0, [x0]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, w20
    cset w0, eq
1:  LEAVE
chunks_held: ; -> w0
    ENTER
    mov w19, #0
    mov w20, #0
1:  mov w0, w19
    bl wslot
    ldr w9, [x0]
    add w20, w20, w9
    add w19, w19, #1
    cmp w19, #1024
    b.lo 1b
    mov w0, w20
    LEAVE

; ---------------------------------------------------------------- the game's side
.text
on_enter:
    ret                             ; ctx is the level
on_set: ; (level, x, y, z, state, kind)
    ADR x9, v
    str x5, [x9, #V_SETKIND]
    ldr x10, [x9, #V_NSET]
    add x11, x10, #1
    str x11, [x9, #V_NSET]
    and x10, x10, #63
    ADR x9, setlog
    add x9, x9, x10, lsl #4
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    ADR x9, world
    ldr x9, [x9]
    cbnz x9, wset
    b _lvl_set
on_hits:
    ADR x9, v
    ldr w0, [x9, #V_HITS]
    ret
on_chat: ; (ctx, kind, text, len, uuid)
    ADR x9, v
    str x1, [x9, #V_CHATKIND]
    ADR x0, chat
    mov x1, x2
    mov x2, #1024
    PUSH
    str x1, [sp, #-16]!
    bl _strlcpy
    ADR x0, chatlog                 ; and all of them, for the sessions
    ldr x1, [sp], #16
    mov x2, #16384
    bl _strlcat
    POP
on_text: ; (ctx, which, text, len)
    ADR x0, text
    add x0, x0, x1, lsl #8
    mov x1, x2
    mov x2, #256
    b _strlcpy
.macro COUNTER name, at
\name:
    ADR x9, v
    ldr x10, [x9, #\at]
    add x10, x10, #1
    str x10, [x9, #\at]
    ret
.endm
COUNTER count_spawn, V_SPAWNED
COUNTER count_remove, V_REMOVED
on_spawn: ; (ctx, EN*, data)
    PUSH
    bl count_spawn
    ADR x9, fv
    ldr w10, [x9, #F_NSPAWN]
    cmp w10, #1024
    b.hs 2f
    add w11, w10, #1
    str w11, [x9, #F_NSPAWN]
    mov w11, #48
    ADR x12, spawns
    umaddl x12, w10, w11, x12
    ldr w10, [x1, #EN_TYPE]
    ldr w11, [x1, #EN_ID]
    stp w10, w11, [x12]
    ldp x13, x14, [x1, #EN_POS]
    ldr x15, [x1, #EN_POS+16]
    stp x13, x14, [x12, #8]
    str x15, [x12, #24]
    ldp x16, x17, [x1, #EN_UUID]
    ldr w0, [x9, #F_OTHER]
    ldp x2, x3, [x9, #F_OTHERU]
    cmp w0, #1
    ccmp x2, x16, #0, eq
    ccmp x3, x17, #0, eq
    b.ne 1f
    str w11, [x9, #F_OTHERID]
    stp x13, x14, [x9, #F_JOINAT]
    str x15, [x9, #F_JOINAT+16]
1:  ldr w0, [x9, #F_ZOMBIE]
    cbz w0, 2f
    ldr w0, [x9, #F_ZID]
    tbz w0, #31, 2f
    ; the zombie of the facts is the first one that appears within a block of where it was seen
    stp w10, w11, [sp, #-16]!
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    ldp w10, w11, [sp], #16
    cmp w0, w10
    b.ne 2f
    ADR x9, fv
    str w11, [x9, #F_ZID]
2:  POP
on_remove: ; (ctx, EN*)
    PUSH
    bl count_remove
    ADR x9, fv
    ldr w10, [x9, #F_OTHERID]
    ldr w11, [x1, #EN_ID]
    cmp w10, w11
    b.ne 1f
    mov w10, #1
    str w10, [x9, #F_GONE]
1:  POP
on_slot: ; (ctx, container, slot, SK*, state)
    PUSH
    bl count_slot
    cmp w1, #0
    b.le 1f
    cmp w2, #64
    b.hs 1f
    ldr x10, [x3]
    ADR x9, box
    str x10, [x9, w2, uxtw #3]
    ADR x9, fv
    ldr w10, [x9, #F_CHEST]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9, #F_CHEST]
1:  POP
on_data: ; the listener of SetEntityData: no serializer was unknown, so the list ran to its end mark
    WORLD_OR_RET
    PUSH
    ldp x9, x10, [x1, #8]
    add x9, x9, x10
    ldrb w9, [x9]                   ; the fields stop in front of it
    cmp w9, #255
    cset w0, eq
    CHECK "entity data ends with its mark", x10
    POP
on_lid: ; the listener of BlockEvent: x, y, z, what, value
    ADR x9, fv
    ldr w10, [x9, #F_CHESTAT]
    ldr w11, [x9, #F_CHESTAT+4]
    ldr w12, [x9, #F_CHESTAT+8]
    ldr w13, [x1]
    ldr w14, [x1, #8]
    ldr w15, [x1, #16]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    b.ne 2f
    ldr w12, [x1, #32]
    ldr w10, [x9, #F_LIDS]
    cbnz w10, 1f
    str w12, [x9, #F_LIDS+4]
1:  str w12, [x9, #F_LIDS+8]
    add w10, w10, #1
    str w10, [x9, #F_LIDS]
2:  ret
COUNTER on_meta, V_META
COUNTER count_slot, V_SLOTS
on_end: ; (ctx, cx, cz, what)
    cbnz w3, 1f
    ADR x9, v
    ldr x10, [x9, #V_CHUNKS]
    add x10, x10, #1
    str x10, [x9, #V_CHUNKS]
    ADR x9, world
    ldr x9, [x9]
    cbz x9, 1f
    ADR x9, wcur
    ldr x0, [x9]
    b surface
1:  ret
on_moved:
    ADR x9, fv
    ldr w10, [x9, #F_JOINED]
    cbnz w10, 1f
    cbnz w1, 1f
    mov w10, #1
    str w10, [x9, #F_JOINED]
    ADR x10, _play_me
    ldp x11, x12, [x10, #PM_POS]
    ldr x13, [x10, #PM_POS+16]
    stp x11, x12, [x9, #F_JOIN]
    str x13, [x9, #F_JOIN+16]
    ldr x13, [x10, #PM_YAW]
    str x13, [x9, #F_JOIN+24]
1:  ADR x9, v
    add x1, x1, #1
    str x1, [x9, #V_MOVED]
    ret
on_state:
    ADR x9, v + V_STATE
    ldrb w10, [x9, x1]
    add w10, w10, #1
    strb w10, [x9, x1]
    ret
on_take: ; the item is still there for the listener
    PUSH
    ldr w0, [x1]
    bl _play_ent
    ADR x9, v
    str x0, [x9, #V_TAKEN]
    POP

; nothing here moves on its own, so entity.s never gets to use it
FN _phys_collide
    b _abort

set_up:
    ENTER 16
    ADR x19, pcb
.macro HOOK at, fn
    ADR x9, \fn
    str x9, [x19, #\at]
.endm
    HOOK PCB_CTX, _stub_level
    HOOK PCB_ENTER, on_enter
    HOOK PCB_GET, _lvl_get
    HOOK PCB_SET, on_set
    HOOK PCB_HITS, on_hits
    HOOK PCB_CHAT, on_chat
    HOOK PCB_TEXT, on_text
    HOOK PCB_SLOT, on_slot
    HOOK PCB_SPAWN, on_spawn
    HOOK PCB_REMOVE, on_remove
    HOOK PCB_META, on_meta
    HOOK PCB_MOVED, on_moved
    HOOK PCB_STATE, on_state
    HOOK PCB_CWC, cwc
    HOOK PCB_VT, vt
    HOOK PCB_IV, iv
    HOOK PCB_ON, on
    ADR x19, on
    HOOK 128*8, on_take
    HOOK 8*8, on_lid
    HOOK 102*8, on_data
    ADR x19, cwc
    HOOK 56, on_end
    HOOK 72, on_wforget
    HOOK 8, on_wbegin
    HOOK 16, on_wsection
    HOOK 24, on_wbiome
    HOOK 32, on_wlight
    HOOK 40, on_wheight
    HOOK 48, on_wblockent
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x9, x9, x10
    mov w20, w9
    ADR x0, pcb
    CKCALL _play_init
    str w20, [x19, #80]             ; only now: a server's biomes and world height come after the start
    mov w9, #65
    str w9, [x19, #84]
    ldr x9, =CTXMAGIC
    str x9, [x19]                   ; and the ctx, which may be the world
    LEAVE

; ---------------------------------------------------------------- helpers
; PACKET id, "bytes" -> w0 the result of _play_packet
.macro PACKET id, bytes:vararg
    .section __TEXT,__const
Lpa\@: .byte \bytes
Lpb\@:
    .text
    mov w0, #\id
    ADR x1, Lpa\@
    ADR x2, Lpb\@
    sub x2, x2, x1
    bl _play_packet
.endm
.macro GOOD what, id, bytes:vararg
    PACKET \id, \bytes
    cmp w0, #0
    cset w0, eq
    CHECK "\what", #\id
.endm
.macro BAD what, id, bytes:vararg
    PACKET \id, \bytes
    cmn w0, #1
    cset w0, eq
    CHECK "\what", #\id
.endm
.macro EMPTY id
    mov w0, #\id
    ADR x1, fields
    mov x2, #0
    bl _play_packet
.endm
; SENT "what", n, id, bytes: the n-th packet since _stub_clear
.macro SENT what, n, id, bytes:vararg
    .section __TEXT,__const
Lsa\@: .byte \bytes
Lsb\@:
    .text
    mov w0, #\n
    mov w1, #\id
    ADR x2, Lsa\@
    ADR x3, Lsb\@
    sub x3, x3, x2
    bl sent_is
    CHECK "\what", #\n
.endm
.macro SENTN what, n
    ADR x9, _stub_nout
    ldr x9, [x9]
    cmp x9, #\n
    cset w0, eq
    CHECK "\what", x9
.endm
.section __TEXT,__cstring,cstring_literals
b_a: .asciz "a"
b_b: .asciz ""
.section __DATA,__const
.p2align 3
b_pages: .quad b_a, b_b
.text
; sent_at(w0 n) -> x0 the record {id, len, bytes} or 0
sent_at:
    ADR x9, _stub_nout
    ldr x9, [x9]
    cmp x0, x9
    b.hs 3f
    ADR x9, _stub_out
1:  cbz w0, 2f
    ldr w10, [x9, #4]
    add x10, x10, #8 + 3
    and x10, x10, #~3
    add x9, x9, x10
    sub w0, w0, #1
    b 1b
2:  mov x0, x9
    ret
3:  mov x0, #0
    ret
sent_is: ; (w0 n, w1 id, x2 bytes, x3 len) -> 1
    ENTER
    mov w19, w1
    mov x20, x2
    mov x21, x3
    bl sent_at
    cbz x0, 9f
    ldp w9, w10, [x0]
    cmp w9, w19
    ccmp w10, w21, #0, eq
    b.ne 8f
    add x0, x0, #8
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
9:  LEAVE
; is(cstr a, cstr b) -> 1
is:
    PUSH
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    POP
.macro TEXTIS what, buf, at, want
    ADR x0, \buf
    add x0, x0, #\at
    CSTR x1, "\want"
    bl is
    CHECK "\what", #0
.endm
; x0 = f64 / f32 equal to the constant
.macro F64IS what, reg, at, bits
    ldr x9, [\reg, #\at]
    MOV64 x10, \bits
    cmp x9, x10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro F32IS what, reg, at, bits
    ldr w9, [\reg, #\at]
    MOV32 w10, \bits
    cmp w9, w10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro U32IS what, reg, at, value
    ldr w9, [\reg, #\at]
    MOV32 w10, \value
    cmp w9, w10
    cset w0, eq
    CHECK "\what", x9
.endm

; a new connection: login as entity 7 in survival, in dimension type 0, loaded
fresh:
    PUSH
    bl _play_reset
    ; id 7, hardcore no, worlds [], 20 players, distance 10, simulation 8, reduced no, death screen yes,
    ; limited no, then type 0, "a:b", mode 0, previous none, flat no, no death, cooldown 0, sea 63,
    ; secure no, last flag no
    GOOD "login", 51, 0,0,0,7, 0, 0, 20, 10, 8, 0, 1, 0, 0, 3,'a',':','b', 0, 0, 0, 0, 0, 63, 0, 0
    ADR x9, _play_me
    ldr w10, [x9, #PM_FLAGS]
    orr w10, w10, #PMF_LOADED
    str w10, [x9, #PM_FLAGS]
    bl _stub_clear
    POP

; ---------------------------------------------------------------- Horizon's packets with known fields
; Flattens the fields of a packet as docs/FIXTURES2.md writes them.
; x20 layout, x21 fields, w22 whether to write, x23 the remembered scalar, x24 the last scalar
emit_int: ; (x0). Leaf
    cbz w22, 1f
    ADR x9, v
    ldr x10, [x9]
    cmp x10, #1023
    b.hs 1f
    add x11, x10, #1
    str x11, [x9]
    ADR x9, ints
    str x0, [x9, x10, lsl #3]
1:  ret
emit_float: ; (d0)
    cbz w22, 1f
    ADR x9, v
    ldr x10, [x9, #V_NF]
    cmp x10, #255
    b.hs 1f
    add x11, x10, #1
    str x11, [x9, #V_NF]
    ADR x9, floats
    str d0, [x9, x10, lsl #3]
1:  ret
emit_text: ; (x0 bytes, x1 len), then a 0
    cbz w22, 3f
    ADR x9, v
    ldr x10, [x9, #V_NT]
    ADR x11, texts
1:  cmp x10, #4000
    b.hs 2f
    cbz x1, 2f
    ldrb w12, [x0], #1
    strb w12, [x11, x10]
    add x10, x10, #1
    sub x1, x1, #1
    b 1b
2:  strb wzr, [x11, x10]
    add x10, x10, #1
    str x10, [x9, #V_NT]
3:  ret
flat_seq:
    PUSH
1:  ldrb w9, [x20]
    cbz w9, 2f
    cmp w9, #')'
    b.eq 2f
    cmp w9, #']'
    b.eq 2f
    cmp w9, #'|'
    b.eq 2f
    cmp w9, #'}'
    b.eq 2f
    bl flat
    b 1b
2:  POP
flat:
    PUSH
    ldrb w9, [x20], #1
    mov w12, #0                     ; the number after the letter
1:  ldrb w10, [x20]
    sub w11, w10, #'0'
    cmp w11, #9
    b.hi 2f
    add w12, w12, w12, lsl #2
    add w12, w11, w12, lsl #1
    add x20, x20, #1
    b 1b
2:
.macro ON ch, label
    cmp w9, #\ch
    b.eq \label
.endm
    ON 'v', 10f
    ON 'V', 10f
    ON 'b', 10f
    ON 'B', 10f
    ON 'c', 10f
    ON 'h', 10f
    ON 'i', 10f
    ON 'l', 10f
    ON 'f', 11f
    ON 'd', 12f
    ON 'S', 13f
    ON 'I', 13f
    ON 'N', 14f
    ON 'P', 15f
    ON 'U', 16f
    ON 'L', 17f
    ON 'o', 18f
    ON 'K', 19f
    ON 'X', 20f
    ON '?', 30f
    ON '(', 31f
    ON '[', 32f
    ON '@', 33f
    ON '$', 34f
    ON '&', 35f
    ON '=', 36f
    ON '~', 37f
    b flat2
flat_odd:
    ADR x9, v                       ; not known here
    mov x10, #1
    str x10, [x9, #V_ODD]
    POP
10: ldr x0, [x21], #8
    mov x24, x0
    bl emit_int
    POP
11: ldr s0, [x21], #8
    fcvt d0, s0
    bl emit_float
    POP
12: ldr d0, [x21], #8
    bl emit_float
    POP
13: ldp x0, x1, [x21], #16
    bl emit_text
    POP
14: ldp x0, x1, [x21], #16          ; a string tag: 8, u16 length, bytes
    cbz w22, 181f
    ldrb w9, [x0]
    cmp w9, #8                      ; any other tag: only its number of bytes
    b.eq 141f
    mov x0, x1
    bl emit_int
    POP
141:
    add x0, x0, #3
    subs x1, x1, #3
    csel x1, xzr, x1, lt
    bl emit_text
    POP
15: bl 40f
16: bl 40f
    bl 40f
    POP
40: ldr x0, [x21], #8
    b emit_int
17: ldr d0, [x21], #8
    bl emit_float
    ldr d0, [x21], #8
    bl emit_float
    b 12b
18: ldr x25, [x21], #8              ; optional VarInt
    cmn x25, #1
    cset w0, ne
    bl emit_int
    cmn x25, #1
    b.eq 181f
    mov x0, x25
    bl emit_int
181:
    POP
19: ldp x0, x1, [x21], #16
    cbz w22, 181b
    mov w2, w12                     ; K1 is always there
    ADR x3, _nb_slot
    bl flat_stack
    POP
20: ; the steps of an entity move: count or 0, then the steps and the flag, or the delta
    ldp x25, x26, [x21]             ; count, at once
    mov x0, x25
    bl emit_int
    cbz x25, 21f
    CSTR x0, "vhhh"
    ldp x1, x2, [x21, #16]
    mov w3, w25
    ADR x4, flat_step
    mov x5, #0
    mov x6, #0
    bl _play_each
    mov x0, x26
    bl emit_int
    add x21, x21, #7*8
    POP
21: add x21, x21, #4*8
    b 15b
30: ldr x25, [x21], #8              ; present?
    mov x0, x25
    bl emit_int
    str x22, [sp, #-16]!
    cmp x25, #0
    csel w22, w22, wzr, ne
    bl flat
    ldr x22, [sp], #16
    POP
31: bl flat_seq
    add x20, x20, #1
    POP
32: ldr x3, [x21], #8               ; list
    ldp x1, x2, [x21], #16
    mov x0, x3
    stp x1, x2, [sp, #-32]!
    str x3, [sp, #16]
    bl emit_int
    ldr x3, [sp, #16]
    ldp x1, x2, [sp], #32
    stp x20, x23, [sp, #-16]!
    mov x0, x20
    mov x6, x23
    cbz w22, 321f
    bl each
321:
    add sp, sp, #16
    mov w9, #1                      ; to the bracket that ends it
322:
    ldrb w10, [x20], #1
    cmp w10, #'['
    cinc w9, w9, eq
    cmp w10, #']'
    b.ne 322b
    subs w9, w9, #1
    b.ne 322b
    POP
33: ldr x25, [x21], #8              ; holder: the id, or -1 and the value
    mov x0, x25
    bl emit_int
    ADR x9, v
    ldr x9, [x9, #V_NEW]
    cbnz x9, 331f
    cmn x25, #1
    cset w0, eq
    bl emit_int
331:
    str x22, [sp, #-16]!
    cmn x25, #1
    csel w22, w22, wzr, eq
    bl flat
    ldr x22, [sp], #16
    POP
34: mov x23, x24
    POP
35: tst x23, x12
    cset w9, ne
    b 38f
36: lsr x9, x12, x23
    and w9, w9, #1
    b 38f
37: lsr x9, x12, x23
    mvn w9, w9
    and w9, w9, #1
38: ADR x10, v
    ldr x11, [x10, #V_BANG]
    str xzr, [x10, #V_BANG]
    str x9, [sp, #-16]!
    mov x0, x9
    cmp x11, #2                     ; * writes the 0 of a list that is not there
    ccmp x9, #0, #0, eq
    ccmp x11, #1, #4, ne
    b.ne 381f
    bl emit_int
381:
    ldr x9, [sp], #16
    str x22, [sp, #-16]!
    cmp w9, #0
    csel w22, w22, wzr, ne
    bl flat
    ldr x22, [sp], #16
    POP
flat_step: ; ticks, dx, dy, dz -> dx, dy, dz, ticks
    ENTER
    mov x19, x1
    mov w22, #1
.irp at, 8, 16, 24, 0
    ldr x0, [x19, #\at]
    bl emit_int
.endr
    LEAVE
flat_element: ; (x0 {layout, remembered scalar}, x1 fields)
    ENTER
    mov x21, x1
    ldp x20, x23, [x0]
    mov w22, #1
    bl flat_seq
    LEAVE
flat_stack: ; (x0 bytes, x1 len, w2 1 = always there, x3 reader): 0, or 1, item, count, damage; without the 1
    ENTER RB_SIZE + SK_SIZE
    mov w21, w2
    mov x23, x3
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #RB_SIZE
    blr x23
    ldp w19, w20, [sp, #RB_SIZE]
    mov w22, #1
    cbnz w21, 2f
    cmp w20, #0
    cset w0, gt
    bl emit_int
    cmp w20, #0
    b.le 1f
2:  mov x0, x19
    bl emit_int
    sxtw x0, w20
    bl emit_int
    ldrsw x0, [sp, #RB_SIZE + SK_DAMAGE]
    cmp x0, #0
    csinv x0, x0, xzr, ne           ; none is written as -1
    bl emit_int
1:  ldr x0, [sp, #RB_SIZE + SK_COMP]
    bl _item_comp_release
    LEAVE

; ---- the rest of the layout language, as play_packets2.bin has it
; Some values are recorded in another way than they stand on the wire. For those the test has a reading of its
; own of the same fields, with more letters. `strip` turns a reading back into the layout of play.s:
;   !=m !&m  writes the condition first, 0 or 1      *=m  writes the 0 of a list that is not there
;   _e  reads e and writes nothing      ^  writes the remembered scalar      :m  writes whether the last one has a bit of m
; j  l as the x and z of a chunk
;   O  o as the raw value, 0 for none      W  (bbb) as one colour      p  a profile's name and id, whole or not
.macro READING text, as
    .section __TEXT,__cstring,cstring_literals
Lra\@: .asciz "\text"
Lrb\@: .asciz "\as"
    .section __DATA,__const
    .quad Lra\@, Lrb\@
.endm
.section __DATA,__const
.p2align 3
packet_readings:
READING "vcB?[vccc?N]b$&255(bbby)", "vcB?[vccc?N]_b$!&255(^bbby)"
READING "Sb$=5(Nv?(v{|N|N}))", "Sb$!=5(Nv?(v{|N|N}))"
READING "Sb$=5(NNNvv?vb)=25[S]", "Sb$!=5(NNNvv?vb)*=25[S]"
READING "b$&1(v{||||||||||})&2S", "_b$!&1(v{||||||||||})!&2S"
READING "v{||}B{S|U}I?(bbb)v{|vvv|vv|f}", "v{||}B{S|U}I?Wv{|vvv|vv|f}"
READING "B[S?S?(NNTvi$&1S)[[S]]Bff][S][S[S?l]]B", "B[S?S?(NNTv_i$:2:4!&1S)[[S]]Bff][S][S[S?l]]B"
READING "[v%rov?[#]b]B", "[v%rOv?[#]b]B"
READING "lD?R", "jD?R"
READING "Uv{Nfvvb||f|N|vv|b}", "Uv{Nfvv_b:1:2:4||f|N|vv|_b:1:2:4}"
    .quad 0
value_readings:
READING "b", "c"                        ; the signed byte of the recording
READING "B{?S16?U|US16}[16S64S?S1024]?S?S?S?B", "p[16S64S?S1024]?S?S?S?B"
    .quad 0
argument_readings:
READING "b", "_b:1:2"
READING "b$&1i&2i", "_b$!&1i!&2i"
READING "b$&1l&2l", "_b$!&1l!&2l"
READING "b$&1f&2f", "_b$!&1f!&2f"
READING "b$&1d&2d", "_b$!&1d!&2d"
    .quad 0
.text
; reading(x0 layout, x1 table) -> x0
reading:
    ENTER
    mov x19, x0
    mov x20, x1
1:  ldp x0, x21, [x20], #16
    cbz x0, 2f
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    mov x19, x21
2:  mov x0, x19
    LEAVE

; strip(x0 reading, x1 out): the layout up to the end, or to a bracket that was not opened -> x1 its end. Leaf
strip:
    mov w9, #0
1:  ldrb w10, [x0], #1
    cbz w10, 9f
    cmp w10, #'!'
    b.eq 1b
    cmp w10, #'*'
    b.eq 1b
    cmp w10, #'_'
    b.eq 1b
    cmp w10, #'^'
    b.eq 1b
    cmp w10, #':'
    b.eq 4f
    cmp w10, #'O'
    b.eq 5f
    cmp w10, #'j'
    b.eq 7f
    ADR x11, 81f
    cmp w10, #'W'
    b.eq 6f
    ADR x11, 82f
    cmp w10, #'p'
    b.eq 6f
    cmp w10, #'['
    cinc w9, w9, eq
    cmp w10, #']'
    b.ne 3f
    cbz w9, 9f
    sub w9, w9, #1
3:  strb w10, [x1], #1
    b 1b
4:  ldrb w10, [x0]
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 1b
    add x0, x0, #1
    b 4b
5:  mov w10, #'o'
    b 3b
7:  mov w10, #'l'
    b 3b
6:  ldrb w10, [x11], #1
    cbz w10, 1b
    strb w10, [x1], #1
    b 6b
9:  strb wzr, [x1]
    ret
.section __TEXT,__const
81: .asciz "(bbb)"
82: .asciz "B{?S16?U|US16}"
.text

; each(x0 reading, x1 bytes, x2 len, w3 count, x6 remembered scalar): flattens the elements of a list
each:
    ENTER 272
    stp x0, x6, [sp]
    mov x19, x1
    mov x20, x2
    mov w21, w3
    add x1, sp, #16
    bl strip
    add x0, sp, #16
    mov x1, x19
    mov x2, x20
    mov w3, w21
    ADR x4, flat_element
    mov x5, sp
    ldr x6, [sp, #8]
    bl _play_each
    cbz w0, 1f
    ADR x9, v
    mov x10, #2
    str x10, [x9, #V_ODD]
1:  LEAVE

; take(x0 reading, w22 write): flattens it from the bytes at V_AT and goes behind them -> x0 its last scalar
take:
    ENTER 272
    stp x0, x22, [sp]
    add x1, sp, #16
    bl strip
    mov w9, #'R'
    strh w9, [x1]
    ADR x9, v
    add x0, sp, #16
    ldp x1, x2, [x9, #V_AT]
    mov w3, #1
    ADR x4, taken
    mov x5, sp
    mov x6, #0
    bl _play_each
    ADR x9, v
    cbz w0, 1f
    mov x10, #3
    str x10, [x9, #V_ODD]
    stp xzr, xzr, [x9, #V_AT]
1:  ldr x0, [x9, #V_LAST]
    LEAVE
taken: ; (x0 {reading, write}, x1 fields)
    ENTER
    mov x21, x1
    ldp x20, x22, [x0]
    mov x23, #0
    mov x24, #0
    bl flat_seq
    ADR x9, v
    ldp x10, x11, [x21]
    stp x10, x11, [x9, #V_AT]
    str x24, [x9, #V_LAST]
    LEAVE
.macro TAKE text
    CSTR x0, "\text"
    bl take
.endm

flat2: ; w9 letter, w12 number
    ON '{', 10f
    ON '!', 11f
    ON '*', 12f
    ON '_', 13f
    ON '^', 14f
    ON ':', 15f
    ON 'O', 16f
    ON 'j', 19f
    ON 'W', 17f
    ON 'p', 18f
    ON 'D', 20f
    ON 'R', 21f
    ON 'y', 21f
    ON 'F', 22f
    ON 'A', 23f
    ON 'T', 24f
    ON '#', 25f
    ON 'g', 26f
    ON 'Q', 27f
    ON '%', 28f
    ON 'k', 29f
    ON 'E', 30f
    ON 'C', 40f
    b flat_odd
10: stp x22, x24, [sp, #-32]!       ; a switch: only the chosen part is written
    str x24, [sp, #16]
1:  ldr x9, [sp, #16]
    ldr x22, [sp]
    cmp x9, #0
    csel w22, w22, wzr, eq
    sub x9, x9, #1
    str x9, [sp, #16]
    bl flat_seq
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 1b
    ldp x22, x24, [sp], #32
    POP
11: mov x10, #1
    b 1f
12: mov x10, #2
1:  ADR x9, v
    str x10, [x9, #V_BANG]
    POP
13: str x22, [sp, #-16]!
    mov w22, #0
    bl flat
    ldr x22, [sp], #16
    POP
14: mov x0, x23
2:  bl emit_int
    POP
15: tst x24, x12
    cset w0, ne
    b 2b
16: ldr x0, [x21], #8
    add x0, x0, #1
    b 2b
17: ldp x0, x1, [x21], #16
    ldr x2, [x21], #8
    orr w0, w1, w0, lsl #8
    orr w0, w2, w0, lsl #8
    orr w0, w0, #0xff000000
    sxtw x0, w0
    b 2b
18: ldr x25, [x21], #8              ; the name and the id if there, else both
    mov x26, x21
    add x21, x21, #10*8
    cbz w22, 9f
    cbnz x25, 3f
    ldr x25, [x26]
    mov x0, x25
    bl emit_int
    cbz x25, 1f
    ldp x0, x1, [x26, #8]
    bl emit_text
1:  ldr x25, [x26, #24]
    mov x0, x25
    bl emit_int
    cbz x25, 9f
    ldr x0, [x26, #32]
    bl emit_int
    ldr x0, [x26, #40]
    b 2b
3:  mov w0, #1
    bl emit_int
    ldp x0, x1, [x26, #64]
    bl emit_text
    mov w0, #1
    bl emit_int
    ldr x0, [x26, #48]
    bl emit_int
    ldr x0, [x26, #56]
    b 2b
19: ldr x25, [x21], #8
    sxtw x0, w25
    bl emit_int
    asr x0, x25, #32
    b 2b
20: ldr x0, [x21], #8
    b 2b
21: ldp x9, x0, [x21], #16
    b 2b
22: add x21, x21, #8
    mov x0, x12
    b 2b
23: ldp x25, x26, [x21], #16
    mov x0, x26
    bl emit_int
1:  cbz x26, 9f
    ldr x0, [x25], #8
    rev x0, x0
    bl emit_int
    sub x26, x26, #1
    b 1b
24: ldp x0, x1, [x21], #16
    cbz w22, 9f
    mov w2, #1
    ADR x3, _nb_template
    bl flat_stack
9:  POP
25: ldr x25, [x21], #8              ; holder set
    mov x0, x25
    bl emit_int
    ldp x1, x2, [x21], #16
    cbz w22, 9b
    subs w3, w25, #1
    b.eq 9b
    CSTR x0, "v"
    b.hi 1f
    CSTR x0, "S"
    mov w3, #1
1:  bl each
    POP
26: ldp x0, x25, [x21], #16         ; packed signature
    bl emit_int
    cbz x25, 9b
    mov x0, #256
    b 2b
27: ldr x25, [x21], #8              ; particle
    mov x0, x25
    bl emit_int
    ldp x1, x2, [x21], #16
    cbz w22, 9b
    stp x1, x2, [sp, #-16]!
    mov w0, #0
    mov w1, w25
    bl _play_sublayout
    ldp x1, x2, [sp], #16
    cbz x0, 9b
    mov w3, #1
    bl each
    POP
28: ldrb w0, [x20], #1              ; a display
    ldp x1, x2, [x21], #16
    cbz w22, 9b
    stp x1, x2, [sp, #-16]!
    cmp w0, #'r'
    mov w0, #3
    cinc w0, w0, ne
    bl _play_sublayout
    ldp x1, x2, [sp], #16
    mov w3, #1
    bl each
    POP
29: ldp x1, x2, [x21], #16          ; typed components, all of them damage
    cbz w22, 9b
    CSTR x0, "[vv]"
    mov w3, #1
    bl each
    POP
30: ldp x25, x26, [x21], #16        ; entity data: how many, then index, serializer, value of each
    cbz w22, 9b
    stp x27, x28, [sp, #-16]!
    mov w27, #0
    mov w28, #0
31: ADR x9, v
    stp x25, x26, [x9, #V_AT]
    mov w22, w28
32: ADR x9, v
    ldr x10, [x9, #V_AT + 8]
    cbz x10, 33f
    TAKE "bv"
    mov w1, w0
    mov w0, #1
    bl _play_sublayout
    ADR x1, value_readings
    bl reading
    bl take
    cmp w28, #0
    cinc w27, w27, eq
    b 32b
33: cbnz w28, 34f
    mov w28, #1
    mov w22, #1
    mov w0, w27
    bl emit_int
    b 31b
34: ldp x27, x28, [sp], #16
    POP
40: ldp x25, x9, [x21], #16         ; the command tree
    ldr x26, [x21], #8
    cbz w22, 9b
    ADR x10, v
    ldr x11, [x10, #V_END]
    sub x11, x11, x9
    stp x9, x11, [x10, #V_AT]
    stp x27, x28, [sp, #-16]!
    mov x0, x25
    bl emit_int
41: cbz x25, 49f
    sub x25, x25, #1
    TAKE "_b"
    mov w27, w0
    and x0, x27, #3
    bl emit_int
    ubfx x0, x27, #2, #1
    bl emit_int
    ubfx x0, x27, #5, #1
    bl emit_int
    TAKE "[v]"
    ubfx x0, x27, #3, #1
    bl emit_int
    tbz w27, #3, 42f
    TAKE "v"
42: tst w27, #3
    b.eq 43f
    TAKE "S"
    tbz w27, #1, 44f
    TAKE "v"
    mov w1, w0
    mov w0, #2
    bl _play_sublayout
    cbz x0, 44f
    ADR x1, argument_readings
    bl reading
    bl take
    b 44f
43: mov x1, #0
    bl emit_text
44: ubfx x0, x27, #4, #1
    bl emit_int
    tbz w27, #4, 41b
    TAKE "v"
    cmp w0, #4
    b.ne 41b
    TAKE "[S]"
    b 41b
49: mov x0, x26
    bl emit_int
    ldp x27, x28, [sp], #16
    POP

.set OP_SIZE, 1024
.set OP_NAME, 0
.set OP_STATE, 32
.set OP_DIR, 33
.set OP_ID, 34
.set OP_LEN, 36
.set OP_NI, 38
.set OP_NF, 39
.set OP_INTS, 40
.set OP_FLOATS, 232
.set OP_TEXT, 328
.set OP_BODY, 488
t_oracle:
    ENTER 48
    CSTR x0, "build/fixtures2/play_packets.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 90f
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov w28, #0
1:  cmp x19, x20
    b.hs 80f
    ldrb w9, [x19, #OP_STATE]
    cmp w9, #4
    b.ne 9f
    ldrh w21, [x19, #OP_ID]
    ldrh w23, [x19, #OP_LEN]
    add x22, x19, #OP_BODY
2:  ldrb w9, [x22], #1              ; past the packet id
    sub w23, w23, #1
    tbnz w9, #7, 2b
    ldrb w9, [x19, #OP_DIR]
    cbnz w9, 50f
    bl fresh
    ; the chunk packets are applied and compared by their effect
    cmp w21, #9
    b.eq 40f
    cmp w21, #87
    b.eq 41f
    cmp w21, #39
    b.eq 42f
    mov w0, w21
    mov x1, x22
    mov w2, w23
    ADR x3, fields
    CKCALL _play_decode
    cmp x0, #0
    cset w0, ge
    CHECK "Horizon's packet is read", x21
    ADR x9, v
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ; the two moves write "on ground" as a bool
    cmp w21, #55
    b.lo 3f
    cmp w21, #56
    b.hi 3f
    ADR x9, fields
    ldr x10, [x9, #8]
    and x10, x10, #1
    str x10, [x9, #8]
3:  cmp w21, #105
    b.eq 5f
    mov w0, w21
    bl _play_layout
    stp x19, x20, [sp]
    stp x21, x22, [sp, #16]
    str x23, [sp, #32]
    mov x20, x0
    ADR x21, fields
    mov w22, #1
    mov x23, #0
    bl flat_seq
    ldp x19, x20, [sp]
    ldp x21, x22, [sp, #16]
    ldr x23, [sp, #32]
    ADR x9, v
    ldr x9, [x9, #V_ODD]
    cmp x9, #0
    cset w0, eq
    CHECK "the test knows the layout", x21
    ; as many values as there are, all equal
    ADR x9, v
    ldr x10, [x9]
    ldrb w11, [x19, #OP_NI]
    ldrb w12, [x19, #OP_NF]
    ldr x13, [x9, #V_NF]
    cmp x10, x11
    ccmp x12, x13, #0, eq
    cset w0, eq
    CHECK "number of values", x21
    ADR x0, ints
    add x1, x19, #OP_INTS
    ldrb w2, [x19, #OP_NI]
    lsl x2, x2, #3
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "integers", x21
    ADR x0, floats
    add x1, x19, #OP_FLOATS
    ldrb w2, [x19, #OP_NF]
    lsl x2, x2, #3
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "floats", x21
    ADR x0, texts
    add x1, x19, #OP_TEXT
    ADR x9, v
    ldr x2, [x9, #V_NT]
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "texts", x21
5:  add w28, w28, #1
    ; and applying it is no error, also twice, but for a few that cannot stand alone
    bl fresh
    mov w0, w21
    mov x1, x22
    mov w2, w23
    CKCALL _play_packet
    cmn w0, #1
    cset w0, ne
    CHECK "it is applied", x21
    b 9f
40: ; block update: x, y, z, state
    bl 45f
    mov x24, #0
401:
    ADR x9, setlog
    ldr w9, [x9, x24, lsl #2]
    add x10, x19, x24, lsl #3
    ldr w10, [x10, #OP_INTS]
    cmp w9, w10
    cset w0, eq
    CHECK "block update", x21
    add x24, x24, #1
    cmp x24, #4
    b.lo 401b
    add w28, w28, #1
    b 9f
41: ; section update: sx, sy, sz, count, (state << 12 | x << 8 | z << 4 | y)...
    bl 45f
    ADR x9, v
    ldr x9, [x9, #V_NSET]
    ldr x10, [x19, #OP_INTS + 24]
    cmp x9, x10
    cset w0, eq
    CHECK "section update: number", x9
    mov x24, #0
411:
    ldr x9, [x19, #OP_INTS + 24]
    cmp x24, x9
    b.hs 412f
    add x9, x19, x24, lsl #3
    ldr x9, [x9, #OP_INTS + 32]
    ADR x10, setlog
    add x10, x10, x24, lsl #4
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    lsr x15, x9, #12
    cmp w15, w14
    ldr w16, [x19, #OP_INTS]
    ubfx w17, w9, #8, #4
    add w16, w17, w16, lsl #4
    ccmp w11, w16, #0, eq
    ldr w16, [x19, #OP_INTS + 8]
    and w17, w9, #15
    add w16, w17, w16, lsl #4
    ccmp w12, w16, #0, eq
    ldr w16, [x19, #OP_INTS + 16]
    ubfx w17, w9, #4, #4
    add w16, w17, w16, lsl #4
    ccmp w13, w16, #0, eq
    cset w0, eq
    CHECK "section update: block", x24
    add x24, x24, #1
    b 411b
412:
    add w28, w28, #1
    b 9f
42: bl 45f
    add w28, w28, #1
    b 9f
45: ; applies it with an empty log
    PUSH
    ADR x9, v
    str xzr, [x9, #V_NSET]
    mov w0, w21
    mov x1, x22
    mov w2, w23
    CKCALL _play_packet
    cmp w0, #0
    cset w0, eq
    CHECK "chunk packet is applied", x21
    POP
50: ; what the client sends: the same bytes from the same values
    ADR x9, senders
51: ldp x10, x11, [x9], #16
    cbz x11, 9f
    cmp x10, x21
    b.ne 51b
    str x11, [sp, #8]
    bl fresh
    mov x0, x19
    ldr x11, [sp, #8]
    blr x11                         ; -> which packet it is, -1 not this one
    tbnz w0, #31, 9f
    mov w1, w21
    mov x2, x22
    mov w3, w23
    bl sent_is
    CHECK "sends what Horizon sends", x21
    ADR x9, v
    ldr x10, [x9, #V_COMPARED]
    add x10, x10, #1
    str x10, [x9, #V_COMPARED]
9:  add x19, x19, #OP_SIZE
    b 1b
80: CSTR x0, "play: %d packets to the client and %d from it are as Horizon has them\n"
    ADR x9, v
    ldr x9, [x9, #V_COMPARED]
    str x9, [sp, #8]
    str x28, [sp]
    bl _printf
    LEAVE
90: CSTR x0, "SKIP play_packets.bin"
    bl _puts
    LEAVE

; ---------------------------------------------------------------- the second recording of packets
.set O2_SIZE, 8192
.set O2_ID, 34
.set O2_LEN, 36
.set O2_NI, 38
.set O2_NF, 40
.set O2_NT, 42
.set O2_INTS, 48
.set O2_FLOATS, 2096
.set O2_TEXT, 2608
.set O2_BODY, 3632
; the first value that is not as recorded -> x0 packet * 1000 + its place, or -1 when all are equal
; (x0 ours, x1 theirs, x2 how many there, x3 how many here, w4 packet, w5 bytes of each). Leaf
differs:
    mov w9, #1000
    umull x9, w4, w9
    mov x10, #0
1:  cmp x10, x2
    ccmp x10, x3, #2, lo
    b.hs 2f
    ldrb w11, [x0]
    ldrb w12, [x1]
    cmp w5, #1
    b.eq 11f
    ldr x11, [x0]
    ldr x12, [x1]
11: cmp x11, x12
    b.ne 3f
    add x0, x0, x5
    add x1, x1, x5
    add x10, x10, #1
    b 1b
2:  cmp x2, x3
    b.ne 3f
    mov x0, #-1
    ret
3:  add x0, x9, x10
    ret
.macro SAMEAS what, ours, theirs, there, here, bytes
    ADR x0, \ours
    add x1, x19, #\theirs
    ldrh w2, [x19, #\there]
    ADR x9, v
    ldr x3, [x9, #\here]
    mov w4, w21
    mov x5, #\bytes
    bl differs
    cmn x0, #1
    mov x9, x0
    cset w0, eq
    CHECK "\what", x9
.endm
.zerofill __DATA,__bss,cw2,96,3         ; a CWC of its own
.zerofill __DATA,__bss,bio,32,3
.set BI_LEFT, 0
.set BI_AT, 8
.set BI_WRONG, 16
t_oracle2:
    ENTER 304
    ; the test's own readings have the fields that play.s reads
    ADR x19, packet_readings
    mov w21, #3                     ; three tables, one after the other
1:  ldp x20, x0, [x19], #16
    cbnz x20, 11f
    sub x19, x19, #8                ; each ends with one 0
    subs w21, w21, #1
    b.ne 1b
    b 2f
11: ldrb w9, [x0]                   ; but for the signed byte
    ldrb w10, [x0, #1]
    cmp w9, #'c'
    ccmp w10, #0, #0, eq
    b.eq 1b
    add x1, sp, #48
    bl strip
    add x0, sp, #48
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "a reading of the test fits its layout", x20
    b 1b
2:  CSTR x0, "build/fixtures2/play_packets2.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 90f
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov w28, #0                     ; records that pass
    mov w27, #0
    ADR x9, v
    mov x10, #1
    str x10, [x9, #V_NEW]
1:  cmp x19, x20
    b.hs 80f
    add w27, w27, #1
    ADR x9, _t_failures
    ldr x9, [x9]
    str x9, [sp, #40]               ; failures before this record
    ldrh w21, [x19, #O2_ID]
    ldrh w23, [x19, #O2_LEN]
    add x22, x19, #O2_BODY
2:  ldrb w9, [x22], #1              ; past the packet id
    sub w23, w23, #1
    tbnz w9, #7, 2b
    bl fresh
    ADR x9, v
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    str xzr, [x9, #V_BANG]
    add x10, x22, x23
    str x10, [x9, #V_END]
    cmp w21, #14
    b.eq 50f
    mov w0, w21
    mov x1, x22
    mov w2, w23
    ADR x3, fields
    CKCALL _play_decode
    cmp x0, #0
    cset w0, ge
    mov w25, w0
    CHECK "2: Horizon's packet is read", x21
    cbz w25, 9f
    mov w0, w21
    bl _play_layout
    ADR x1, packet_readings
    bl reading
    stp x19, x20, [sp]
    stp x21, x22, [sp, #16]
    str x23, [sp, #32]
    mov x20, x0
    ADR x21, fields
    mov w22, #1
    mov x23, #0
    mov x24, #0
    bl flat_seq
    ldp x19, x20, [sp]
    ldp x21, x22, [sp, #16]
    ldr x23, [sp, #32]
    ADR x9, v
    ldr x9, [x9, #V_ODD]
    cmp x9, #0
    cset w0, eq
    CHECK "2: the test can read the layout", x21
    SAMEAS "2: integers", ints, O2_INTS, O2_NI, V_NI, 8
    SAMEAS "2: floats", floats, O2_FLOATS, O2_NF, V_NF, 8
    SAMEAS "2: texts", texts, O2_TEXT, O2_NT, V_NT, 1
    ; applying it is no error
    bl fresh
    mov w0, w21
    mov x1, x22
    mov w2, w23
    CKCALL _play_packet
    cmn w0, #1
    cset w0, ne
    CHECK "2: it is applied", x21
    ; and one byte less or more is not that packet
    cbz w23, 3f
    mov w0, w21
    mov x1, x22
    add w2, w23, #1
    ADR x3, fields
    CKCALL _play_decode
    cmn x0, #1
    cset w0, eq
    ldrh w9, [x19, #O2_ID]          ; but where the rest is taken as it is
    mov w10, #1
    cmp w9, #25
    csel w0, w10, w0, eq
    cmp w9, #30
    csel w0, w10, w0, eq
    sub w11, w9, #27
    cmp w11, #2
    csel w0, w10, w0, ls
    CHECK "2: one byte more is refused", x21
3:
9:  ADR x9, _t_failures
    ldr x9, [x9]
    ldr x10, [sp, #40]
    cmp x9, x10
    cinc w28, w28, eq
    add x19, x19, #O2_SIZE
    b 1b
50: ; biomes of chunks with one section, at most three different ones, given by their ids 0, 1, 2
    ADR x24, bio
    ldr x9, [x19, #O2_INTS]
    str x9, [x24, #BI_LEFT]
    add x9, x19, #O2_INTS + 8
    stp x9, xzr, [x24, #BI_AT]
    ADR x0, cw2
    ADR x9, on_bio_at
    ADR x10, on_bio
    str x9, [x0, #8]
    str x10, [x0, #24]
    mov w9, #68
    mov w10, #1
    stp w9, w10, [x0, #84]
    mov x1, x22
    mov w2, w23
    CKCALL _cw_biomes
    cmp w0, #0
    cset w0, eq
    CHECK "2: biomes are read", x21
    ldp x9, x10, [x24, #BI_LEFT]
    ldr x11, [x24, #BI_WRONG]
    ldrh w12, [x19, #O2_NI]
    add x12, x19, x12, lsl #3
    add x12, x12, #O2_INTS
    cmp x9, #0
    ccmp x10, x12, #0, eq
    ccmp x11, #0, #0, eq
    cset w0, eq
    CHECK "2: biomes: every chunk with its place", x11
    b 9b
80: ADR x9, v
    str xzr, [x9, #V_NEW]
    stp x28, x27, [sp]
    CSTR x0, "play: %d of %d packets of the second recording are as Horizon has them\n"
    bl _printf
    LEAVE
90: CSTR x0, "SKIP play_packets2.bin"
    bl _puts
    LEAVE

on_bio_at: ; (ctx, x, z, what)
    ADR x9, bio
    ldp x10, x11, [x9]
    ldp x12, x13, [x11]
    add x11, x11, #24               ; x, z, bytes
    sub x10, x10, #1
    stp x10, x11, [x9]
    cmp x12, w1, sxtw
    b.ne 1f
    cmp x13, w2, sxtw
    b.ne 1f
    cmp w3, #2
    b.eq 2f
1:  mov w10, #1
    str w10, [x9, #BI_WRONG]
2:  mov w0, #0
    ret
on_bio: ; (ctx, section, biomes)
    mov w9, #512
    movi v0.8h, #0
1:  ldr q1, [x2], #16
    umax v0.8h, v0.8h, v1.8h
    subs w9, w9, #1
    b.ne 1b
    umaxv h0, v0.8h
    umov w9, v0.h[0]
    cmp w9, #2
    ccmp w1, #0, #0, ls
    b.eq 2f
    ADR x9, bio
    mov w10, #2
    str w10, [x9, #BI_WRONG]
2:  ret

; ---------------------------------------------------------------- chunks with every palette width
.set CH_BODY, 0
.set CH_NSECT, 4
.set CH_AT, 8
.set CH_SKYM, 16
.set CH_BLKM, 20
.set CH_NBE, 24
.set CH_STATES, 32
.zerofill __DATA,__bss,ch,64,3
.set C_REC, 0                   ; the record
.set C_BIOMES, 8
.set C_SKY, 16
.set C_BLK, 24
.set C_SEEN, 32                 ; u32 sections, biomes, sky layers, block layers: a bit for each
.set C_NBE, 48
.set C_HEIGHTS, 52              ; bit 1 << type
.set C_ENDS, 56
t_chunks:
    ENTER 16
    CSTR x0, "build/fixtures2/play_chunks.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 90f
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov w28, #0
    mov w27, #0
    ADR x9, cwc                     ; the block states of the pack
    ldr w9, [x9, #80]
    ADR x0, cw2
    str w9, [x0, #80]
    mov w10, #68
    mov w11, #4
    stp w10, w11, [x0, #84]
.irp at, 8, 16, 24, 32, 40, 48, 56
    ADR x9, on_ch\at
    str x9, [x0, #\at]
.endr
1:  cmp x19, x20
    b.hs 80f
    ADR x9, _t_failures
    ldr x26, [x9]
    ADR x21, ch
    str x19, [x21]
    ldr w9, [x19, #CH_NSECT]
    lsl x9, x9, #13
    add x10, x19, #CH_STATES
    add x10, x10, x9
    add x11, x10, x9
    add x12, x11, #6*2048
    stp x10, x11, [x21, #C_BIOMES]
    str x12, [x21, #C_BLK]
    add x22, x12, #6*2048           ; the packet
    stp xzr, xzr, [x21, #C_SEEN]
    stp xzr, xzr, [x21, #C_NBE]
    ADR x0, cw2
    add x1, x22, #1
    ldr w2, [x19, #CH_BODY]
    sub w2, w2, #1
    CKCALL _cw_chunk
    cmp w0, #0
    cset w0, eq
    CHECK "chunk is read", x27
    ldp w9, w10, [x21, #C_SEEN]
    cmp w9, #15
    ccmp w10, #15, #0, eq
    cset w0, eq
    CHECK "chunk: four sections of blocks and biomes", x27
    ldp w9, w10, [x21, #C_SEEN + 8]
    ldp w11, w12, [x19, #CH_SKYM]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "chunk: the light layers that were sent", x27
    ldp w9, w10, [x21, #C_NBE]
    ldr w11, [x19, #CH_NBE]
    cmp w9, w11
    mov w12, #0x12
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "chunk: block entities and height maps", x27
    ldr w9, [x21, #C_ENDS]
    cmp w9, #1
    cset w0, eq
    CHECK "chunk: ends once", x27
    ; one byte less is not a chunk
    ADR x0, cw2
    add x1, x22, #1
    ldr w2, [x19, #CH_BODY]
    sub w2, w2, #2
    CKCALL _cw_chunk
    cmn w0, #1
    cset w0, eq
    CHECK "chunk: a byte less is refused", x27
    ADR x9, _t_failures
    ldr x9, [x9]
    cmp x9, x26
    cinc w28, w28, eq
    add w27, w27, #1
    ldr w9, [x19, #CH_BODY]
    add x19, x22, x9
    add x19, x19, #7                ; the file lies at a multiple of 8, as its records do
    and x19, x19, #~7
    b 1b
80: stp x28, x27, [sp]
    CSTR x0, "play: %d of %d chunks with every palette width are as Horizon has them\n"
    bl _printf
    LEAVE
90: CSTR x0, "SKIP play_chunks.bin"
    bl _puts
    LEAVE
on_ch8: ; begin(ctx, x, z, what)
    PUSH
    ADR x9, ch
    ldr x9, [x9]
    ldp w10, w11, [x9, #CH_AT]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w3, #0, #0, eq
    cset w0, eq
    CHECK "chunk: its place", x1
    mov w0, #0
    POP
.macro SEEN at, bit
    ADR x9, ch
    ldr w10, [x9, #C_SEEN + \at]
    mov w11, #1
    lsl w11, w11, \bit
    orr w10, w10, w11
    str w10, [x9, #C_SEEN + \at]
.endm
on_ch16: ; section(ctx, index, states, not air, fluids)
    ENTER
    mov w19, w1
    mov x20, x2
    mov w21, w3
    SEEN 0, w1
    ldr x9, [x9]
    add x1, x9, #CH_STATES
    add x1, x1, x19, lsl #13
    mov x0, x20
    mov x2, #8192
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "chunk: the blocks", x19
    mov w9, #4096                   ; all but state 0 are counted here
    mov w10, #0
1:  ldrh w11, [x20], #2
    cmp w11, #0
    cinc w10, w10, ne
    subs w9, w9, #1
    b.ne 1b
    cmp w10, w21
    cset w0, eq
    CHECK "chunk: its count of blocks", x19
    LEAVE
on_ch24: ; biomes(ctx, index, biomes)
    ENTER
    mov w19, w1
    mov x0, x2
    SEEN 4, w1
    ldr x1, [x9, #C_BIOMES]
    add x1, x1, x19, lsl #13
    mov x2, #8192
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "chunk: the biomes", x19
    LEAVE
on_ch32: ; light(ctx, index -1.., sky, block)
    ENTER
    add w19, w1, #1
    mov x20, x3
    cbz x2, 1f
    mov x0, x2
    SEEN 8, w19
    ldr x1, [x9, #C_SKY]
    add x1, x1, x19, lsl #11
    mov x2, #2048
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "chunk: sky light", x19
1:  cbz x20, 2f
    mov x0, x20
    SEEN 12, w19
    ldr x1, [x9, #C_BLK]
    add x1, x1, x19, lsl #11
    mov x2, #2048
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "chunk: block light", x19
2:  LEAVE
on_ch40: ; heights(ctx, type, heights)
    PUSH
    ADR x9, ch
    ldr w10, [x9, #C_HEIGHTS]
    mov w11, #1
    lsl w11, w11, w1
    orr w10, w10, w11
    str w10, [x9, #C_HEIGHTS]
    mov w9, w1                      ; (cell * 7 + type) % 65
    mov w10, #256
    mov w0, #1
    mov w13, #65
1:  udiv w11, w9, w13
    msub w11, w11, w13, w9
    ldrh w12, [x2], #2
    cmp w11, w12
    csel w0, w0, wzr, eq
    add w9, w9, #7
    subs w10, w10, #1
    b.ne 1b
    CHECK "chunk: heights", x1
    POP
on_ch48: ; block entity(ctx, x, y, z, type, nbt, bytes)
    PUSH
    ADR x9, ch
    ldr w10, [x9, #C_NBE]
    add w10, w10, #1
    str w10, [x9, #C_NBE]
    ldr x9, [x9]
    ldp w10, w11, [x9, #CH_AT]
    asr w12, w1, #4
    asr w13, w3, #4
    cmp w10, w12
    ccmp w11, w13, #0, eq
    mov w12, #64
    ccmp w2, w12, #2, eq            ; y of the record: 0..63
    mov w12, #49
    ccmp w4, w12, #2, lo
    ldrb w9, [x5]                   ; {n: int}: 10, 3, 0, 1, 'n', 4 bytes, 0
    ccmp w9, #10, #0, lo
    ccmp x6, #10, #0, eq
    cset w0, eq
    CHECK "chunk: a block entity", x4
    POP
on_ch56: ; end(ctx, x, z, what)
    ADR x9, ch
    ldr w10, [x9, #C_ENDS]
    add w10, w10, #1
    add w10, w10, w3, lsl #8
    str w10, [x9, #C_ENDS]
    ret

; each: (x0 record) -> w0 which of the packets that go out is it, -1 when these values cannot be sent
.macro I r, n
    ldr \r, [x0, #OP_INTS + 8*\n]
.endm
.macro FD r, n
    ldr \r, [x0, #OP_FLOATS + 8*\n]
.endm
s_attack:
    PUSH
    I x0, 0
    CKCALL _play_attack
    mov w0, #0
    POP
s_command:
    PUSH
    add x0, x0, #OP_TEXT
    CKCALL _play_chat_command
    mov w0, #0
    POP
s_client_command:
    PUSH
    I x0, 0
    CKCALL _play_client_command
    mov w0, #0
    POP
s_end:
    PUSH
    CKCALL _play_tick_end
    mov w0, #0
    POP
s_button:
    PUSH
    ADR x9, _play_me
    I x10, 0
    str w10, [x9, #PM_MENU]
    I x0, 1
    CKCALL _play_button
    mov w0, #0
    POP
s_close:
    PUSH
    ADR x9, _play_me
    I x10, 0
    str w10, [x9, #PM_MENU]
    CKCALL _play_close
    mov w0, #0
    POP
s_interact:
    PUSH
    I x9, 2
    cbnz x9, 1f
    FD d0, 0
    FD d1, 1
    FD d2, 2
    I x1, 1
    I x0, 0
    CKCALL _play_interact
    mov w0, #0
    POP
1:  mov w0, #-1
    POP
; the movement of the player: floats and flags of the packet into _play_me
s_pos:
    PUSH
    bl put_pos
    I x10, 0
    str w10, [x9, #PM_GROUND]
    b send_state
s_posrot:
    PUSH
    bl put_pos
    FD d0, 3
    FD d1, 4
    b put_rot
s_rot:
    PUSH
    ADR x9, _play_me
    FD d0, 0
    FD d1, 1
put_rot:
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x9, #PM_YAW]
    I x10, 0
    str w10, [x9, #PM_GROUND]
send_state:
    CKCALL _play_send_state
    mov w0, #0
    POP
s_status:
    PUSH
    ADR x9, _play_me
    I x10, 0
    str w10, [x9, #PM_GROUND]
    cbnz w10, send_state
    CKCALL _play_send_state
    SENTN "nothing changed, nothing sent", 0
    mov w0, #-1
    POP
put_pos:
    ADR x9, _play_me
    ldr q0, [x0, #OP_FLOATS]
    ldr d1, [x0, #OP_FLOATS + 16]
    str q0, [x9, #PM_POS]
    str d1, [x9, #PM_POS + 16]
    ret
s_vehicle:
    PUSH
    ADR x9, _play_me
    ldr q0, [x0, #OP_FLOATS]
    ldr d1, [x0, #OP_FLOATS + 16]
    stur q0, [x9, #PM_VPOS]
    str d1, [x9, #PM_VPOS + 16]
    FD d0, 3
    FD d1, 4
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x9, #PM_VYAW]
    I x10, 0
    str w10, [x9, #PM_VGROUND]
    mov w10, #1
    str w10, [x9, #PM_DRIVING]
    str w10, [x9, #PM_VEHICLE]
    CKCALL _play_send_state
    mov w0, #1                      ; after the player's rotation
    POP
s_paddle:
    PUSH
    ADR x9, _play_me
    I x10, 0
    I x11, 1
    orr w10, w10, w11, lsl #1
    orr w10, w10, #4
    str w10, [x9, #PM_PADDLES]
    str wzr, [x9, #PM_VEHICLE]
    b send_state
s_pick:
    ENTER 16
    I x9, 0
    I x10, 1
    I x11, 2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    I x1, 3
    mov x0, sp
    CKCALL _play_pick_block
    mov w0, #0
    LEAVE
s_pick_entity:
    PUSH
    I x1, 1
    I x0, 0
    CKCALL _play_pick_entity
    mov w0, #0
    POP
s_player_command:
    PUSH
    ADR x9, _play_me
    I x10, 0
    str w10, [x9, #PM_ID]
    I x1, 2
    I x0, 1
    CKCALL _play_command
    mov w0, #0
    POP
s_input:
    PUSH
    ADR x9, _play_me
    I x10, 0
    str w10, [x9, #PM_INPUT]
    cbnz w10, send_state
    mov w0, #-1
    POP
s_swing:
    PUSH
    CKCALL _play_swing
    mov w0, #0
    POP
s_rename:
    PUSH
    add x0, x0, #OP_TEXT
    CKCALL _play_rename
    mov w0, #0
    POP
s_trade:
    PUSH
    I x0, 0
    CKCALL _play_trade
    mov w0, #0
    POP
s_held:
    PUSH
    I x10, 0
    ADR x9, _play_me
    str w10, [x9, #PM_SEL]
    cbz w10, 1f
    CKCALL _play_tick_start
    mov w0, #0
    POP
1:  mov w0, #-1
    POP
s_creative:
    ENTER SK_SIZE
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    I x9, 1
    cbz x9, 1f
    I x9, 2
    I x10, 3
    stp w9, w10, [sp]
    I x11, 4
    cmp x11, #0
    csel x11, x11, xzr, gt
    str w11, [sp, #SK_DAMAGE]
1:  I x0, 0
    mov x1, sp
    CKCALL _play_creative
    mov w0, #0
    LEAVE
s_sign:
    ENTER 64
    I x9, 0
    I x10, 1
    I x11, 2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    I x2, 3
    add x9, x0, #OP_TEXT
    add x10, sp, #16
    mov w11, #4
1:  str x9, [x10], #8
2:  ldrb w12, [x9], #1
    cbnz w12, 2b
    subs w11, w11, #1
    b.ne 1b
    mov x0, sp
    add x1, sp, #16
    CKCALL _play_sign
    mov w0, #0
    LEAVE
s_use_on:
    ENTER 16
    I x9, 6                         ; "hit the world border" never leaves here
    cbnz x9, 1f
    I x9, 1
    I x10, 2
    I x11, 3
    stp w9, w10, [sp]
    str w11, [sp, #8]
    I x10, 7
    sub w10, w10, #1
    ADR x9, _play_me
    str w10, [x9, #PM_SEQ]
    FD d0, 0
    FD d1, 1
    FD d2, 2
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    I x2, 4
    I x3, 5
    I x0, 0
    mov x1, sp
    CKCALL _play_use_on
    mov w0, #0
    LEAVE
1:  mov w0, #-1
    LEAVE
s_use:
    PUSH
    ADR x9, _play_me
    I x10, 1
    sub w10, w10, #1
    str w10, [x9, #PM_SEQ]
    FD d0, 0
    FD d1, 1
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x9, #PM_YAW]
    I x0, 0
    CKCALL _play_use
    mov w0, #0
    POP
s_settings: ; colours on, no filter, listed: the three that are fixed
    PUSH
    I x9, 2
    I x10, 5
    I x11, 6
    cmp x9, #1
    ccmp x10, #0, #0, eq
    ccmp x11, #1, #0, eq
    b.ne 1f
    I x1, 0
    I x2, 1
    I x3, 3
    I x4, 4
    I x5, 7
    add x0, x0, #OP_TEXT
    CKCALL _play_settings
    mov w0, #0
    POP
1:  mov w0, #-1
    POP
.section __DATA,__const
.p2align 3
senders:
    .quad 1, s_attack, 7, s_command, 12, s_client_command, 13, s_end, 14, s_settings, 17, s_button
    .quad 19, s_close, 26, s_interact, 30, s_pos, 31, s_posrot, 32, s_rot, 33, s_status, 34, s_vehicle
    .quad 35, s_paddle, 36, s_pick, 37, s_pick_entity, 42, s_player_command, 43, s_input, 46, s_swing
    .quad 49, s_rename, 52, s_trade, 54, s_held, 57, s_creative, 62, s_sign, 66, s_use_on, 67, s_use
    .quad 0, 0
.text

; ---------------------------------------------------------------- vectors of Horizon's own tests
.macro DATA name
    .section __TEXT,__const
\name:
.endm
.macro ENDD name
\name\()_end:
.set \name\()_size, \name\()_end - \name
    .text
.endm
; feeds a DATA block: result in w0
.macro FEED id, name
    mov w0, #\id
    ADR x1, \name
    mov x2, #\name\()_size
    bl _play_packet
.endm
.macro FEEDGOOD what, id, name
    FEED \id, \name
    cmp w0, #0
    cset w0, eq
    CHECK "\what", #\id
.endm
; every shorter piece of it is refused
.macro CUTS what, id, name
    mov w0, #\id
    ADR x1, \name
    mov x2, #\name\()_size
    bl cuts
    CHECK "\what", x1
.endm
cuts:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
1:  cbz x21, 2f
    sub x21, x21, #1
    mov w0, w19
    mov x1, x20
    mov x2, x21
    ADR x3, fields
    bl _play_decode
    cmn x0, #1
    b.eq 1b
    mov w0, #0
    mov x1, x21
    LEAVE
2:  mov w0, #1
    LEAVE
; x0 = 1 when field n of `fields` is the value
.macro FIELD what, n, value
    ADR x9, fields
    ldr x9, [x9, #\n*8]
    MOV64 x10, \value
    cmp x9, x10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro DEC what, id, name, count
    mov w0, #\id
    ADR x1, \name
    mov x2, #\name\()_size
    ADR x3, fields
    CKCALL _play_decode
    cmp x0, #\count
    cset w0, eq
    CHECK "\what", x0
.endm

DATA v_completions                      ; action 1, "a", "bc" (play/tests.rs)
    .byte 1, 2, 1, 'a', 2, 'b', 'c'
ENDD v_completions
DATA v_rules
    .byte 1, 0x18
    .ascii "minecraft:keep_inventory"
    .byte 4
    .ascii "true"
ENDD v_rules
DATA v_waypoint
    .byte 0, 1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17
    .ascii "minecraft:default"
    .byte 1, 0xFF, 0x55, 0x55, 1, 1, 0xFE, 0xFF, 0xFF, 0xFF, 0x0F, 0xAC, 0x02
ENDD v_waypoint
.macro STYLE name, text, len
DATA \name
    .byte 0, 0, 4
    .ascii "home"
    .byte \len
    .ascii "\text"
    .byte 0, 0
ENDD \name
.endm
STYLE w_good1, "bowtie", 6
STYLE w_good2, ":bowtie", 7
STYLE w_bad1, "minecraft:UPPER", 15
STYLE w_bad2, "..:default", 10
STYLE w_bad3, "a:b:c", 5
STYLE w_bad4, "bad style", 9
DATA v_attributes
    .byte 5, 1, 1
    .quad 0
    .byte 1, 22
    .ascii "minecraft:armor.helmet"
    .byte 0x40, 8, 0, 0, 0, 0, 0, 0, 0
ENDD v_attributes
DATA v_time                             ; captured from a vanilla server
    .byte 0, 0, 0, 0, 0, 0, 0x33, 0x0f, 2
    .byte 0, 0xf6, 0x88, 4, 0, 0, 0, 0, 0x3f, 0x80, 0, 0
    .byte 1, 0x8f, 0x66, 0, 0, 0, 0, 0x3f, 0x80, 0, 0
ENDD v_time
DATA v_map                              ; map 2147483647, scale 1, locked, no icons, the patch 2 x 1
    .byte 0xff, 0xff, 0xff, 0xff, 7, 1, 1, 0
    .byte 2, 1, 3, 4, 2, 1, 2
ENDD v_map
DATA v_debug_sample
    .byte 2, 0, 0, 0, 0, 0, 0, 0, 1, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe, 0
ENDD v_debug_sample
DATA v_steps                            ; the immediate flag stands before the steps
    .byte 7, 3, 1, 2, 0, 4, 0xff, 0xfe, 0, 6
ENDD v_steps
DATA v_dialog
    .byte 4
ENDD v_dialog
DATA v_boss                             ; add: "Wither", 0.5, colour 5, overlay 0, darken and fog
    .byte 1, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef, 0xfe, 0xdc, 0xba, 0x98, 0x76, 0x54, 0x32, 0x10
    .byte 0, 8, 0, 6
    .ascii "Wither"
    .byte 0x3f, 0, 0, 0, 5, 0, 5
ENDD v_boss
DATA v_recipes                          ; update_recipes
    .byte 1, 9
    .ascii "mod:input"
    .byte 2, 4, 7, 1, 2, 4, 0
ENDD v_recipes
DATA v_ids
    .byte 1, 2, 3
ENDD v_ids
DATA v_query                            ; no tag at all
    .byte 1, 0
ENDD v_query
DATA v_offer                            ; container 3, one offer, level 1, xp 0, no, no
    .byte 3
    .byte 1, 7, 1, 1, 0x36, 1, 0, 0, 0, 0, 1, 8, 0, 0, 1, 9, 2, 0, 0
    .long 0, 0, 0, 0
    .byte 1, 0, 0, 0
ENDD v_offer
t_vectors:
    ENTER
    bl fresh
    DEC "chat completions", 24, v_completions, 4
    FIELD "action", 0, 1
    FIELD "two of them", 1, 2
    CUTS "chat completions cut", 24, v_completions
    DEC "game rules", 41, v_rules, 3
    CUTS "game rules cut", 41, v_rules
    FEEDGOOD "waypoint", 142, v_waypoint
    CUTS "waypoint cut", 142, v_waypoint
    FEEDGOOD "a style without a namespace", 142, w_good1
    FEEDGOOD "an empty namespace", 142, w_good2
.irp n, w_bad1, w_bad2, w_bad3, w_bad4
    FEED 142, \n
    cmn w0, #1
    cset w0, eq
    CHECK "a bad style is refused", #0
.endr
    FEEDGOOD "attributes", 135, v_attributes
    CUTS "attributes cut", 135, v_attributes
    FEEDGOOD "time", 116, v_time
    ADR x19, _play_me
    ldr x9, [x19, #PM_TIME]
    mov x10, #13071
    cmp x9, x10
    cset w0, eq
    CHECK "game time", x9
    ldr x9, [x19, #PM_DAYTIME]
    MOV32 w10, 66678
    cmp x9, x10
    cset w0, eq
    CHECK "the first clock", x9
    CUTS "time cut", 116, v_time
    FEEDGOOD "map", 53, v_map
    CUTS "map cut", 53, v_map
    FEEDGOOD "debug sample", 31, v_debug_sample
    FEEDGOOD "dialog", 144, v_dialog
    FEEDGOOD "boss bar", 10, v_boss
    CUTS "boss bar cut", 10, v_boss
    FEEDGOOD "recipes", 137, v_recipes
    CUTS "recipes cut", 137, v_recipes
    FEEDGOOD "report details stay as they are", 140, v_ids
    FEEDGOOD "tag query without a tag", 127, v_query
    CUTS "offers cut", 54, v_offer
    ; bytes by hand from Horizon's write functions, every branch
    GOOD "objective added", 109, 1, 111, 0, 8, 0, 1, 65, 1, 1, 2, 8, 0, 1, 65
    BAD "objective added, one byte more", 109, 1, 111, 0, 8, 0, 1, 65, 1, 1, 2, 8, 0, 1, 65, 0
    GOOD "objective added, blank numbers", 109, 1, 111, 0, 8, 0, 1, 65, 0, 1, 0
    BAD "objective added, blank numbers, one byte more", 109, 1, 111, 0, 8, 0, 1, 65, 0, 1, 0, 0
    GOOD "objective removed", 109, 1, 111, 1
    BAD "objective removed, one byte more", 109, 1, 111, 1, 0
    GOOD "objective changed", 109, 1, 111, 2, 8, 0, 1, 65, 0, 0
    BAD "objective changed, one byte more", 109, 1, 111, 2, 8, 0, 1, 65, 0, 0, 0
    GOOD "objective method 32", 109, 1, 111, 32
    BAD "objective method 32, one byte more", 109, 1, 111, 32, 0
    BAD "objective with number format 3", 109, 1, 111, 0, 8, 0, 1, 65, 0, 1, 3
    GOOD "team added", 112, 1, 116, 0, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 1, 15, 3, 2, 1, 97, 1, 98
    BAD "team added, one byte more", 112, 1, 116, 0, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 1, 15, 3, 2, 1, 97, 1, 98, 0
    GOOD "team removed", 112, 1, 116, 1
    BAD "team removed, one byte more", 112, 1, 116, 1, 0
    GOOD "team changed", 112, 1, 116, 2, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 1, 15, 3
    BAD "team changed, one byte more", 112, 1, 116, 2, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 1, 15, 3, 0
    GOOD "team joined", 112, 1, 116, 3, 1, 1, 97
    BAD "team joined, one byte more", 112, 1, 116, 3, 1, 1, 97, 0
    GOOD "team left", 112, 1, 116, 4, 1, 1, 97
    BAD "team left, one byte more", 112, 1, 116, 4, 1, 1, 97, 0
    GOOD "team without a colour", 112, 1, 116, 2, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 0, 3
    BAD "team without a colour, one byte more", 112, 1, 116, 2, 8, 0, 1, 65, 8, 0, 1, 65, 8, 0, 1, 65, 0, 0, 0, 3, 0
    GOOD "score", 113, 1, 97, 1, 111, 5, 1, 8, 0, 1, 65, 1, 1, 8, 0, 1, 65
    BAD "score, one byte more", 113, 1, 97, 1, 111, 5, 1, 8, 0, 1, 65, 1, 1, 8, 0, 1, 65, 0
    GOOD "score, plain", 113, 1, 97, 1, 111, 5, 0, 0
    BAD "score, plain, one byte more", 113, 1, 97, 1, 111, 5, 0, 0, 0
    GOOD "stop all sounds", 122, 0
    BAD "stop all sounds, one byte more", 122, 0, 0
    GOOD "stop a source", 122, 1, 10
    BAD "stop a source, one byte more", 122, 1, 10, 0
    GOOD "stop a sound", 122, 2, 1, 115
    BAD "stop a sound, one byte more", 122, 2, 1, 115, 0
    GOOD "stop a sound of a source", 122, 3, 0, 1, 115
    BAD "stop a sound of a source, one byte more", 122, 3, 0, 1, 115, 0
    BAD "stop source 11", 122, 1, 11
    GOOD "explosion, silent and without particles", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    BAD "explosion, silent and without particles, one byte more", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    GOOD "explosion with a sound by name", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 115, 1, 0, 0, 0, 0, 0
    BAD "explosion with a sound by name, one byte more", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 115, 1, 0, 0, 0, 0, 0, 0
    GOOD "explosion with a sound by id", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 5, 0
    BAD "explosion with a sound by id, one byte more", 37, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 5, 0, 0
    GOOD "minecart steps", 57, 9, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 0, 0, 0, 0
    BAD "minecart steps, one byte more", 57, 9, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 0, 0, 0, 0, 0
    GOOD "server links", 141, 2, 1, 3, 1, 104, 0, 8, 0, 1, 65, 1, 104
    BAD "server links, one byte more", 141, 2, 1, 3, 1, 104, 0, 8, 0, 1, 65, 1, 104, 0
    GOOD "test block status", 130, 8, 0, 1, 65, 1, 1, 2, 3
    BAD "test block status, one byte more", 130, 8, 0, 1, 65, 1, 1, 2, 3, 0
    GOOD "test block status without a size", 130, 8, 0, 1, 65, 0
    BAD "test block status without a size, one byte more", 130, 8, 0, 1, 65, 0, 0
    GOOD "map without changes", 53, 1, 0, 0, 0, 0
    BAD "map without changes, one byte more", 53, 1, 0, 0, 0, 0, 0
    GOOD "map with a patch", 53, 1, 0, 0, 1, 1, 2, 3, 4, 5, 0, 2, 1, 7, 8, 2, 9, 9
    BAD "map with a patch, one byte more", 53, 1, 0, 0, 1, 1, 2, 3, 4, 5, 0, 2, 1, 7, 8, 2, 9, 9, 0
    GOOD "an offer", 54, 1, 1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1
    BAD "an offer without a result", 54, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1
    GOOD "combat enter", 69
    GOOD "combat end", 68, 0xAD, 2
    GOOD "no effects", 84, 0
    ; signatures: 0 and 256 bytes, a cached one, never below zero
    mov w0, #32
    ADR x1, setlog                  ; 257 zero bytes: a signature in full
    mov x2, #0
    ADR x9, big_zero
    mov x1, x9
    mov x2, #257
    ADR x3, fields
    bl _play_decode
    cmp x0, #2
    cset w0, eq
    CHECK "a full signature", x0
    FIELD "is number -1", 0, -1
    DEC "a cached signature", 32, v_dialog, 2
    FIELD "is one less than written", 0, 3
    BAD "a signature below zero", 32, 0xff, 0xff, 0xff, 0xff, 0x0f
    ; camera
    GOOD "camera at nobody", 96, 0xAC, 2
    ldr w9, [x19, #PM_CAMERA]
    ldr w10, [x19, #PM_ID]
    cmp w9, w10
    cset w0, eq
    CHECK "an entity that is not here changes nothing", x9
    GOOD "somebody comes", 1, 0xAC,2, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2, 30, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0, 0,0,0, 0
    GOOD "camera", 96, 0xAC, 2
    U32IS "camera is entity 300", x19, PM_CAMERA, 300
    GOOD "camera at nobody else", 96, 0xAD, 2
    U32IS "camera is still entity 300", x19, PM_CAMERA, 300
    ; what a spectator and an operator ask for
    bl _stub_clear
    mov w0, #300
    CKCALL _play_spectate
    SENT "a click at an entity", 0, 63, 0xAD, 2
    mov w0, #-1
    CKCALL _play_spectate
    SENT "a click at nothing", 1, 63, 0
    ADR x0, a_uuid
    CKCALL _play_spectate_to
    SENT "to a player", 2, 64, 1,2,3,4,5,6,7,8, 9,10,11,12,13,14,15,16
    mov w0, #3
    CKCALL _play_change_mode
    SENT "another mode", 3, 5, 3
    ; what is written into a book: Horizon's own bytes (packets/play/tests.rs), signed and not
    mov w0, #40
    ADR x1, b_pages
    mov w2, #2
    CSTR x3, "T"
    CKCALL _play_edit_book
    SENT "a signed book", 4, 24, 40, 2, 1, 'a', 0, 1, 1, 'T'
    mov w0, #3
    ADR x1, b_pages
    mov w2, #1
    mov x3, #0
    CKCALL _play_edit_book
    SENT "one that is only written in", 5, 24, 3, 1, 1, 'a', 0
    mov w0, #0
    ADR x1, b_pages
    mov w2, #0
    mov x3, #0
    CKCALL _play_edit_book
    SENT "an empty one", 6, 24, 0, 0, 0
    SENTN "no more than that", 7
    ; an unknown id is left alone
    PACKET 145, 1, 2
    cmp w0, #1
    cset w0, eq
    CHECK "an unknown packet", #145
    ; bytes left over
    ; tests.rs debug_values_reject_the_tick_time_subscription
    BAD "tick time as an event", 30, 0, 9
    BAD "tick time as a block value", 27, 0, 0, 0, 0x40, 0, 0, 0x30, 2, 0, 1, 5
    GOOD "another event", 30, 1, 9
    GOOD "a sample of kind 0", 31, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0
    BAD "left over", 107, 0x41, 0xa0, 0, 0, 20, 0, 0, 0, 0, 9
    ; the pointer to the steps: count, at once
    DEC "steps", 55, v_steps, 9
    FIELD "one step", 2, 1
    FIELD "at once", 3, 1
    LEAVE
.zerofill __DATA,__bss,big_zero,512,3

; ---------------------------------------------------------------- the player
t_player:
    ENTER
    ADR x19, _play_me
    ADR x20, vt
    bl fresh
    GOOD "health", 107, 0x41, 0x20, 0, 0, 7, 0x3f, 0x80, 0, 0
    F32IS "health 10", x20, VT_HEALTH, 0x41200000
    U32IS "food 7", x20, VT_FOOD, 7
    F32IS "saturation 1", x20, VT_SAT, 0x3f800000
    GOOD "experience", 106, 0x3f, 0, 0, 0, 5, 0x37
    F32IS "progress", x20, VT_XPPROG, 0x3f000000
    U32IS "level", x20, VT_XPLEVEL, 5
    U32IS "points", x20, VT_XPTOTAL, 55
    GOOD "abilities", 66, 6, 0x3d, 0x4c, 0xcc, 0xcd, 0x3d, 0xcc, 0xcc, 0xcd
    U32IS "flying", x19, PM_FLYING, 1
    F32IS "fly speed", x19, PM_FLYSPEED, 0x3d4ccccd
    ; an effect on the player and on another
    GOOD "effect", 136, 7, 3, 1, 100, 6
    GOOD "another's effect", 136, 9, 4, 1, 100, 6
    U32IS "one effect", x20, VT_NEFF, 1
    U32IS "its type", x20, VT_EFF + EI_ID, 3
    U32IS "its level", x20, VT_EFF + EI_AMP, 1
    U32IS "its time", x20, VT_EFF + EI_DUR, 100
    GOOD "effect ends", 80, 7, 3
    U32IS "none left", x20, VT_NEFF, 0
    ; teleport: x by 2 more, y and z in full, yaw by 10 more; confirmed with the result
    bl fresh
    fmov d0, #1.0
    fmov d1, #2.0
    fmov d2, #3.0
    stp d0, d1, [x19, #PM_POS]
    str d2, [x19, #PM_POS + 16]
    fmov s0, #20.0
    str s0, [x19, #PM_YAW]
    GOOD "teleport", 74, 5, 0x40,0,0,0,0,0,0,0, 0x40,0x50,0,0,0,0,0,0, 0xc0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0x41,0x20,0,0, 0x42,0x34,0,0, 0,0,0,9
    F64IS "x is 3", x19, PM_POS, 0x4008000000000000
    F64IS "y is 64", x19, PM_POS + 8, 0x4050000000000000
    F64IS "z is -2", x19, PM_POS + 16, 0xc000000000000000
    F32IS "yaw is 30", x19, PM_YAW, 0x41f00000
    F32IS "pitch is 45", x19, PM_PITCH, 0x42340000
    SENT "confirmed", 0, 0, 5, 0x40,8,0,0,0,0,0,0, 0x40,0x50,0,0,0,0,0,0, 0xc0,0,0,0,0,0,0,0, 0x41,0xf0,0,0, 0x42,0x34,0,0
    SENTN "nothing else", 1
    ; the pitch cannot pass straight up
    GOOD "rotation", 75, 0x41,0x20,0,0, 1, 0x42,0xc8,0,0, 0
    F32IS "yaw is 40", x19, PM_YAW, 0x42200000
    F32IS "pitch is 90", x19, PM_PITCH, 0x42b40000
    SENT "rotation is answered", 1, 32, 0x42,0x20,0,0, 0x42,0xb4,0,0, 0
    ; look at a point straight to the east at eye height, from the eyes
    fmov d0, xzr
    stp d0, d0, [x19, #PM_POS]
    str d0, [x19, #PM_POS + 16]
    str wzr, [x19, #PM_EYE]
    GOOD "look at", 73, 1, 0x40,0x14,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0
    F32IS "east is -90", x19, PM_YAW, 0xc2b40000
    ; keep alive and ping come back
    bl _stub_clear
    GOOD "keep alive", 46, 1, 2, 3, 4, 5, 6, 7, 8
    SENT "keep alive back", 0, 28, 1, 2, 3, 4, 5, 6, 7, 8
    GOOD "ping", 63, 1, 2, 3, 4
    SENT "pong", 1, 45, 1, 2, 3, 4
    ; dead: the state once, and no screen when respawning is immediate
    GOOD "immediate respawn", 40, 11, 0x3f, 0x80, 0, 0
    ADR x9, v + V_STATE
    strb wzr, [x9, #PS_DEAD]
    GOOD "dead", 107, 0, 0, 0, 0, 7, 0, 0, 0, 0
    GOOD "still dead", 107, 0, 0, 0, 0, 7, 0, 0, 0, 0
    ADR x9, v + V_STATE
    ldrb w9, [x9, #PS_DEAD]
    cmp w9, #1
    cset w0, eq
    CHECK "death is told once", x9
    SENT "respawn", 2, 12, 0
    SENTN "once", 3
    ; respawn in another world: 20 health, everything of the old one gone
    GOOD "respawn packet", 85, 1, 3,'c',':','d', 1, 0, 0, 0, 0, 63, 0
    F32IS "health 20", x20, VT_HEALTH, 0x41a00000
    U32IS "creative", x19, PM_MODE, 1
    LEAVE

; ---------------------------------------------------------------- when movement goes out
; the vehicle, input and sprint; position after 2.0e-4 or for the 20th tick
t_moves:
    ENTER
    ADR x19, _play_me
    bl fresh
    fmov d8, #1.0
    str d8, [x19, #PM_POS]
    CKCALL _play_send_state
    SENT "it moved", 0, 30, 0x3f,0xf0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0
    SENTN "one packet", 1
    ; 19 ticks of standing: nothing. The 20th: a reminder
    mov w20, #19
1:  CKCALL _play_send_state
    subs w20, w20, #1
    b.ne 1b
    SENTN "standing is silent", 1
    CKCALL _play_send_state
    SENTN "the reminder", 2
    ; 1.9e-4 is too little, 2.1e-4 is enough
    MOV64 x9, 0x3f28e757928e0c9e    ; 1.9e-4
    fmov d0, x9
    fadd d0, d0, d8
    str d0, [x19, #PM_POS]
    CKCALL _play_send_state
    SENTN "too small a step", 2
    MOV64 x9, 0x3f2b866e43aa79bc    ; 2.1e-4
    fmov d0, x9
    fadd d0, d0, d8
    str d0, [x19, #PM_POS]
    CKCALL _play_send_state
    SENTN "a step", 3
    ; only the rotation; both; only the ground
    fmov s0, #2.0
    str s0, [x19, #PM_YAW]
    CKCALL _play_send_state
    SENT "it turned", 3, 32, 0x40,0,0,0, 0,0,0,0, 0
    mov w9, #1
    str w9, [x19, #PM_GROUND]
    CKCALL _play_send_state
    SENT "it landed", 4, 33, 1
    str d8, [x19, #PM_POS]
    str wzr, [x19, #PM_YAW]
    CKCALL _play_send_state
    SENT "both", 5, 31, 0x3f,0xf0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0, 0,0,0,0, 1
    ; input once per change, sprint as a command
    mov w9, #IN_FWD | IN_SPRINT
    str w9, [x19, #PM_INPUT]
    mov w9, #1
    str w9, [x19, #PM_SPRINT]
    CKCALL _play_send_state
    SENT "input", 6, 43, 65
    SENT "sprint", 7, 42, 7, 1, 0
    CKCALL _play_send_state
    SENTN "both once", 8
    str wzr, [x19, #PM_SPRINT]
    CKCALL _play_send_state
    SENT "sprint ends", 8, 42, 7, 2, 0
    ; flying and gliding
    mov w9, #1
    str w9, [x19, #PM_FLYING]
    str w9, [x19, #PM_GLIDING]
    CKCALL _play_send_state
    SENT "flying", 9, 40, 2
    SENT "gliding", 10, 42, 7, 6, 0
    str wzr, [x19, #PM_FLYING]
    str wzr, [x19, #PM_GLIDING]
    CKCALL _play_send_state
    SENT "not flying", 11, 40, 0
    SENTN "the end of gliding is the server's", 12
    ; looking through another entity: no position
    mov w9, #99
    str w9, [x19, #PM_CAMERA]
    fmov d0, #5.0
    str d0, [x19, #PM_POS]
    CKCALL _play_send_state
    SENTN "a camera elsewhere", 12
    ; the held slot goes ahead of an attack, once
    bl fresh
    mov w0, #4
    CKCALL _play_select
    mov w0, #9
    CKCALL _play_attack
    SENT "held slot", 0, 54, 0, 4
    SENT "attack", 1, 1, 9
    SENT "swing", 2, 46
    mov w0, #9
    CKCALL _play_attack
    SENTN "held slot once", 5
    ; sneaking while interacting is what the server last heard
    mov w9, #IN_SNEAK
    str w9, [x19, #PM_INPUT]
    CKCALL _play_send_state
    bl _stub_clear
    mov w0, #9
    mov w1, #1
    movi d0, #0
    movi d1, #0
    movi d2, #0
    CKCALL _play_interact
    SENT "interact", 0, 26, 9, 1, 0, 1
    ; what the compasses need: the names of the dimensions, the last death
    bl _play_reset
    GOOD "login after a death", 51, 0,0,0,7, 0, 0, 20, 10, 8, 0, 1, 0, 0, 3,'a',':','b', 0, 0, 0, 1, 3,'a',':','c', 0,0,0,0x7f,0xff,0xff,0xf0,0x02, 0, 63, 0, 0
    ADR x25, _play_dims
.macro DIM name, at, v
    ldr w9, [x25, #\at]
    MOV32 w10, \v
    cmp w9, w10
    cset w0, eq
    CHECK "\name", #0
.endm
    DIM "the dimension", 0, 146638145
    DIM "no spawn yet", 4, 0
    DIM "died in", 8, 163415763
    DIM "died at x", 12, 1
    DIM "died at y", 16, 2
    DIM "died at z", 20, 0xffffffff
    GOOD "spawn", 100, 9,'o','v','e','r','w','o','r','l','d', 0,0,0,0x7f,0xff,0xff,0xf0,0x02, 0,0,0,0, 0,0,0,0
    DIM "the spawn is in", 4, 3333606793
    ; loading: nothing moves before the chunks are there, then PlayerLoaded once
    bl _play_reset
    GOOD "login", 51, 0,0,0,7, 0, 0, 20, 10, 8, 0, 1, 0, 0, 3,'a',':','b', 0, 0, 0, 0, 0, 63, 0, 0
    bl _stub_clear
    CKCALL _play_tick_start
    cmp w0, #0
    cset w0, eq
    CHECK "still loading", #0
    str d8, [x19, #PM_POS]
    CKCALL _play_send_state
    SENTN "silent while loading", 0
    CKCALL _play_tick_end
    SENT "but ticks end", 0, 13
    GOOD "chunks are coming", 40, 13, 0, 0, 0, 0
    CKCALL _play_tick_start
    SENTN "not without the own chunk", 1
    ldr w9, [x19, #PM_FLAGS]
    orr w9, w9, #PMF_OWNCHUNK
    str w9, [x19, #PM_FLAGS]
    CKCALL _play_tick_start
    cmp w0, #1
    cset w0, eq
    CHECK "loaded", #0
    SENT "player loaded", 1, 44
    CKCALL _play_tick_start
    SENTN "once", 2
    LEAVE

; ---------------------------------------------------------------- digging and predictions
.macro DIG start, x, face, bits
    mov w9, #\x
    mov w10, #2
    stp w9, w10, [sp]
    mov w9, #3
    str w9, [sp, #8]
    MOV32 w9, \bits
    fmov s0, w9
    mov w0, #\start
    mov x1, sp
    mov w2, #\face
    CKCALL _play_dig
.endm
.macro STATEAT what, x, want
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #2
    mov w3, #3
    bl _lvl_get
    cmp w0, #\want
    cset w9, eq
    mov w10, w0
    mov w0, w9
    CHECK "\what", x10
.endm
.macro PUTAT x, state
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #2
    mov w3, #3
    mov w4, #\state
    mov w5, #0
    bl _lvl_set
.endm
; position (x, 2, 3) on the wire: x << 38 | z << 12 | y
.set AT1, 0x40
t_dig:
    ENTER 16
    ADR x19, _play_me
    bl fresh
    PUTAT 1, 1
    PUTAT 2, 1
    ; three ticks at 0.4: start 1, then stop 2 with the block gone
    DIG 1, 1, 1, 0x3ecccccd
    cmp w0, #1
    cset w0, eq
    CHECK "swing", #0
    SENT "start", 0, 41, 0, 0,0,0,0x40,0,0,0x30,2, 1, 1
    DIG 0, 1, 1, 0x3ecccccd
    DIG 0, 1, 1, 0x3ecccccd
    SENTN "digging is silent", 1
    STATEAT "still there", 1, 1
    DIG 0, 1, 4, 0x3ecccccd
    cmp w0, #3
    cset w0, eq
    CHECK "broken", #0
    SENT "stop", 1, 41, 3, 0,0,0,0x40,0,0,0x30,2, 4, 2
    STATEAT "gone ahead of the server", 1, 0
    mov w0, #4
    bl _play_count
    cmp x0, #1
    cset w0, eq
    CHECK "one prediction", x0
    ; what the server says of that block waits for the acknowledgement
    GOOD "server's word", 9, 0,0,0,0x40,0,0,0x30,2, 5
    STATEAT "is not shown yet", 1, 0
    GOOD "ack of the start", 5, 1
    STATEAT "nor now", 1, 0
    GOOD "ack of the stop", 5, 2
    STATEAT "but now", 1, 5
    mov w0, #4
    bl _play_count
    cmp x0, #0
    cset w0, eq
    CHECK "no prediction", x0
    GOOD "server's word", 9, 0,0,0,0x40,0,0,0x30,2, 6
    STATEAT "at once again", 1, 6
    ; five ticks of rest after a break, then another block; it is given up for a third
    bl _stub_clear
    mov w20, #5
1:  DIG 0, 2, 1, 0x3dcccccd
    subs w20, w20, #1
    b.ne 1b
    SENTN "five ticks of rest", 0
    DIG 0, 2, 1, 0x3dcccccd
    SENT "start 2", 0, 41, 0, 0,0,0,0x80,0,0,0x30,2, 1, 3
    DIG 0, 2, 3, 0x3dcccccd
    SENT "another face", 1, 41, 1, 0,0,0,0x80,0,0,0x30,2, 3, 0
    CKCALL _play_dig_progress
    MOV32 w9, 0x3dcccccd
    fmov s1, w9
    fcmp s0, s1
    cset w0, eq
    CHECK "progress", #0
    DIG 0, 1, 2, 0x3dcccccd
    SENT "abort", 2, 41, 2, 0,0,0,0x80,0,0,0x30,2, 2, 0
    SENT "start 3", 3, 41, 0, 0,0,0,0x40,0,0,0x30,2, 2, 4
    CKCALL _play_dig_stop
    SENT "let go", 4, 41, 2, 0,0,0,0x40,0,0,0x30,2, 0, 0
    CKCALL _play_dig_stop
    SENTN "once", 5
    ; at once in creative: one packet
    mov w9, #GM_CREATIVE
    str w9, [x19, #PM_MODE]
    DIG 1, 2, 1, 0
    SENT "creative", 5, 41, 0, 0,0,0,0x80,0,0,0x30,2, 1, 5
    STATEAT "gone", 2, 0
    ; refused by the server: the old block returns and pushes the player back
    ADR x9, v
    mov w10, #1
    str x10, [x9, #V_HITS]
    str xzr, [x9, #V_MOVED]
    fmov d0, #3.0
    str d0, [x19, #PM_POS]
    GOOD "ack", 5, 5
    STATEAT "back", 2, 1
    ADR x9, v
    ldr x9, [x9, #V_MOVED]
    cmp x9, #PV_UNDO + 1
    cset w0, eq
    CHECK "player put back", x9
    F64IS "to where it was", x19, PM_POS, 0
    U32IS "undone", x19, PM_SEQ, 5
    ; drop, swap, release
    bl _stub_clear
    mov w0, #4
    CKCALL _play_hand
    SENT "drop all", 0, 41, 4, 0,0,0,0,0,0,0,0, 0, 0
    mov w0, #8
    CKCALL _play_hand
    SENT "swap", 1, 41, 8, 0,0,0,0,0,0,0,0, 0, 0
    LEAVE

; ---------------------------------------------------------------- menus, chat, players
t_menus:
    ENTER 80
    ADR x19, _play_me
    ADR x20, iv
    bl fresh
    ; window 0: slot 36 is the first of the hotbar, 5 the head, 45 the other hand
.macro INV slot, want
    mov w0, #\slot
    CKCALL _play_inv_slot
    cmp w0, #\want
    cset w9, eq
    mov w10, w0
    mov w0, w9
    CHECK "inventory slot", #\slot
.endm
    INV 0, -1
    INV 4, -1
    INV 5, 39
    INV 8, 36
    INV 9, 9
    INV 35, 35
    INV 36, 0
    INV 44, 8
    INV 45, 40
    INV 46, -1
    ; container 0, state 9, slot 36: 3 of item 5, no components
    GOOD "slot", 21, 0, 9, 0, 36, 3, 5, 0, 0
    U32IS "item", x20, IV_SLOTS + SK_ITEM, 5
    U32IS "count", x20, IV_SLOTS + SK_COUNT, 3
    U32IS "state id", x19, PM_ISTATE, 9
    GOOD "player inventory", 111, 38, 1, 6, 0, 0
    U32IS "chest slot", x20, IV_SLOTS + 38*SK_SIZE + SK_ITEM, 6
    ; a slot of a container that is not open
    GOOD "a stranger's slot", 21, 4, 11, 0, 36, 1, 7, 0, 0
    U32IS "is left out", x20, IV_SLOTS + SK_ITEM, 5
    GOOD "open", 61, 4, 2, 8, 0, 2, 'h', 'i'
    TEXTIS "title", text, PT_MENU*256, "hi"
    U32IS "is open", x19, PM_MENU, 4
    ADR x9, v
    str xzr, [x9, #V_SLOTS]
    GOOD "content", 19, 4, 12, 3, 0, 1, 7, 0, 0, 0, 2, 8, 0, 0
    U32IS "its own state id", x19, PM_MSTATE, 12
    U32IS "the inventory keeps its", x19, PM_ISTATE, 9
    ADR x9, v
    ldr x9, [x9, #V_SLOTS]
    cmp x9, #4
    cset w0, eq
    CHECK "three slots and the cursor", x9
    ; a click: slot 1, left, pick up; slot 1 becomes empty, the cursor has 1 of item 7
    bl _stub_clear
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov w9, #7
    mov w10, #1
    stp w9, w10, [sp, #48]
    str xzr, [sp, #56]
    stp xzr, xzr, [sp, #64]
    mov x9, #1
    add x10, sp, #16
    stp x9, x10, [sp]
    mov w0, #1
    mov w1, #0
    mov w2, #0
    mov x3, sp
    mov w4, #1
    add x5, sp, #48
    mov w6, #4
    CKCALL _play_click
    SENT "click", 0, 18, 4, 12, 0, 1, 0, 0, 1, 0, 1, 0, 1, 7, 1, 0, 0
    GOOD "close", 18, 4
    U32IS "closed", x19, PM_MENU, 0
    ; players and chat: add "Bob" with everything, then a message from there
    GOOD "player info", 72, 0xff, 1, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2, 3,'B','o','b', 0, 0, 1, 1, 50, 0, 7, 1
    CKCALL _play_count
    mov w0, #3
    bl _play_count
    cmp x0, #1
    cset w0, eq
    CHECK "one player", x0
    mov x9, #1
    mov x10, #2
    stp x9, x10, [sp]
    mov x0, sp
    CKCALL _play_info
    mov x21, x0
    cbz x21, 9f
    add x0, x21, #PI_NAME
    CSTR x1, "Bob"
    bl is
    CHECK "name", #0
9:  GOOD "latency only", 72, 0x10, 1, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2, 0x90, 3
    cbz x21, 8f
    U32IS "latency", x21, PI_LATENCY, 400
    U32IS "mode stays", x21, PI_MODE, 1
8:  GOOD "system chat", 125, 8, 0, 2, 'h', 'i', 0
    TEXTIS "text", chat, 0, "hi"
    GOOD "action bar", 125, 8, 0, 2, 'y', 'o', 1
    TEXTIS "text above the hotbar", text, PT_ACTIONBAR*256, "yo"
    ; type 0 as the server names it: the player's name and the message
    mov w0, #0
    CSTR x1, "chat.type.text"
    mov w2, #0x38                   ; sender, content, end
    CKCALL _play_chat_type
    DEC "player chat", 67, v_chat, 39
    FEEDGOOD "player chat is taken", 67, v_chat
    TEXTIS "player chat text", chat, 0, "<Bob> hey"
    GOOD "player leaves", 71, 1, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2
    mov w0, #3
    bl _play_count
    cmp x0, #0
    cset w0, eq
    CHECK "nobody", x0
    ; what is said: the time and the salt differ, everything else is fixed
    bl _stub_clear
    CSTR x0, "hello"
    CKCALL _play_chat
    mov w0, #0
    bl sent_at
    ldp w9, w10, [x0]
    cmp w9, #9
    ccmp w10, #28, #0, eq
    cset w0, eq
    CHECK "chat: 28 bytes", x10
    mov w0, #0
    bl sent_at
    add x9, x0, #8
    ldr x10, [x9]
    MOV64 x11, 0x6f6c6c656805
    and x10, x10, #0xffffffffffff
    cmp x10, x11
    ldr w10, [x9, #22]
    ccmp w10, #0, #0, eq            ; no signature, offset 0, two empty bytes
    ldrh w10, [x9, #26]
    mov w11, #0x100                 ; the third, checksum 1
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "chat bytes", x10
    CSTR x0, "/time set day"
    CKCALL _play_chat
    SENT "a command", 1, 7, 12, 't','i','m','e',' ','s','e','t',' ','d','a','y'
    LEAVE
DATA v_chat ; number 0, sender 1:2, index 0, unsigned, "hey", time, salt, nothing seen, no other text,
    ; not filtered, type 0 (+ 1), "Bob", no target
    .byte 0
    .byte 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2
    .byte 0, 0, 3, 'h', 'e', 'y'
    .quad 0, 0
    .byte 0, 0, 0, 1, 8, 0, 3, 'B', 'o', 'b', 0
ENDD v_chat

; ---------------------------------------------------------------- other entities
.zerofill __DATA,__bss,wb,32,3
.macro WR fn, reg, val
    ADR x0, wb
.ifnb \reg
    mov \reg, \val
.endif
    bl _nw_\fn
.endm
send_wb: ; (w0 id) -> the packet in wb goes in
    PUSH
    ADR x9, wb
    ldp x1, x2, [x9]
    CKCALL _play_packet
    POP
; spawn(w0 id, x1 type name, d0 x): at (x, 0, 0), UUID (0, id) -> w0 result
spawn:
    ENTER
    mov w19, w0
    fmov d8, d0
    mov x0, x1
    bl _ent_find
    mov w20, w0
    ADR x0, wb
    bl _nw_reset
    WR varint, w1, w19
    WR i64, x1, #0
    WR i64, x1, x19
    WR varint, w1, w20
    fmov d0, d8
    WR f64
    WR i64, x1, #0
    WR i64, x1, #0
    WR i32, w1, #0                  ; no motion, pitch, yaw, head yaw 0
    WR varint, w1, #0
    mov w0, #1
    bl send_wb
    LEAVE
; sync(w0 id, d0 x, w1 ticks: 0 = a straight move, else one step of that many ticks)
sync:
    ENTER
    mov w19, w0
    mov w20, w1
    fmov d8, d0
    ADR x0, wb
    bl _nw_reset
    WR varint, w1, w19
    cmp w20, #0
    cset w1, ne
    WR varint
    cbz w20, 1f
    WR varint, w1, #1
1:  fmov d0, d8
    WR f64
    WR i64, x1, #0
    WR i64, x1, #0
    cbz w20, 2f
    WR varint, w1, w20
    WR bool, w1, #0
2:  WR i64, x1, #0
    WR i32, w1, #0
    WR bool, w1, #1
    mov w0, #36
    bl send_wb
    LEAVE
; x = EN_POS x of w0 within 1e-6 of d0
near_x:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #16]
    bl _play_ent
    cbz x0, 1f
    ldr d0, [x0, #EN_POS]
    ldr d1, [sp, #16]
    fabd d0, d0, d1
    MOV64 x9, 0x3eb0c6f7a0b5ed8d
    fmov d1, x9
    fcmp d0, d1
    cset w0, lo
1:  ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
.p2align 3
smooth3: .double 0.1, 0.2, 0.3, 0.3
player_x: .double 1.0, 2.0, 3.3333333333333335, 4.666666666666667, 6.0, 6.0
.text
t_entities:
    ENTER 48
    ADR x19, _play_me
    ADR x0, wb
    bl _nw_init
    bl fresh
    movi d0, #0
    mov w0, #20
    CSTR x1, "minecraft:zombie"
    bl spawn
    cmp w0, #0
    cset w0, eq
    CHECK "zombie comes", #0
    mov w0, #20
    CKCALL _play_ent
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "it is there", #0
    cbz x20, 99f
    ldr w9, [x20, #EN_FLAGS]
    tst w9, #EF2_REMOTE
    cset w0, ne
    CHECK "moved by packets", x9
    ldr w9, [x20, #EN_ID]
    cmp w9, #20
    cset w0, eq
    CHECK "the server's id", x9
    ; 0.3 over its three ticks (stepped_interpolation.rs)
    MOV64 x9, 0x3fd3333333333333
    fmov d0, x9
    mov w0, #20
    mov w1, #0
    bl sync
    mov w21, #0
1:  CKCALL _play_tick_entities
    ADR x9, smooth3
    ldr d0, [x9, w21, uxtw #3]
    mov w0, #20
    bl near_x
    CHECK "0.3 over three ticks", x21
    add w21, w21, #1
    cmp w21, #4
    b.lo 1b
    ; 1, 2, 3, 4, one per tick: it follows and ends at 4
    mov w21, #1
2:  scvtf d0, w21
    mov w0, #20
    mov w1, #0
    bl sync
    CKCALL _play_tick_entities
    add w21, w21, #1
    cmp w21, #5
    b.lo 2b
    ldr d8, [x20, #EN_POS]
    fmov d0, #4.0
    fcmp d8, d0
    cset w0, lt
    CHECK "still behind", #0
    mov w21, #8
3:  CKCALL _play_tick_entities
    subs w21, w21, #1
    b.ne 3b
    fmov d0, #4.0
    mov w0, #20
    bl near_x
    CHECK "ends at 4", #0
    ; further than 64 blocks: there at once, also for drawing
    MOV64 x9, 0x4059000000000000    ; 100
    fmov d0, x9
    mov w0, #20
    mov w1, #0
    bl sync
    F64IS "100 at once", x20, EN_POS, 0x4059000000000000
    F64IS "and before", x20, EN_PREV, 0x4059000000000000
    ; the head: 64 / 256 of a turn, 30 degrees a tick
    GOOD "head", 86, 20, 64
    CKCALL _play_tick_entities
    F32IS "head at 30", x20, EN_HEADYAW, 0x41f00000
    CKCALL _play_tick_entities
    CKCALL _play_tick_entities
    F32IS "head at 90", x20, EN_HEADYAW, 0x42b40000
    ; swings: ticks | length << 8 | kind << 16 | hand << 18 (ai.rs start_swing, tick_swing)
    GOOD "a jab with the off hand", 124, 20, 1, 2, 13
    U32IS "just come", x20, EN_SWING, 0x60dff
    CKCALL _play_tick_entities
    U32IS "its first tick is 0", x20, EN_SWING, 0x60d00
    mov w21, #5
4:  CKCALL _play_tick_entities
    subs w21, w21, #1
    b.ne 4b
    GOOD "another in the first half", 124, 20, 0, 1, 6
    U32IS "is not taken", x20, EN_SWING, 0x60d05
    CKCALL _play_tick_entities
    GOOD "another in the second half", 124, 20, 0, 1, 6
    U32IS "is taken", x20, EN_SWING, 0x106ff
    mov w21, #7
5:  CKCALL _play_tick_entities
    subs w21, w21, #1
    b.ne 5b
    U32IS "all six ticks", x20, EN_SWING, 0x10606
    CKCALL _play_tick_entities
    U32IS "and over", x20, EN_SWING, 0
    GOOD "no length", 124, 20, 0, 0, 0
    U32IS "is one tick", x20, EN_SWING, 0x001ff
    GOOD "a stranger's swing", 124, 99, 0, 1, 6
    str wzr, [x20, #EN_SWING]
    ; entity data: burning and crouching, health 7.5, no gravity
    ADR x9, v
    str xzr, [x9, #V_META]
    GOOD "data", 102, 20, 0, 0, 3, 9, 3, 0x40, 0xf0, 0, 0, 5, 8, 1, 0xff
    F32IS "health 7.5", x20, EN_HEALTH, 0x40f00000
    ldr w9, [x20, #EN_FLAGS]
    mov w10, #EF2_SNEAK | EF2_NOGRAV
    and w9, w9, w10
    cmp w9, w10
    cset w0, eq
    CHECK "crouching, no gravity", x9
    ADR x9, v
    ldr x9, [x9, #V_META]
    cmp x9, #3
    cset w0, eq
    CHECK "three values told", x9
    BAD "data without its end", 102, 20, 0, 0, 3
    GOOD "an unknown serializer ends the list", 102, 20, 0, 44, 3, 0xff
    ; equipment: head 2 of item 9, more follows; main hand 1 of item 8
    GOOD "equipment", 105, 20, 0x85, 2, 9, 0, 0, 0, 1, 8, 0, 0
    U32IS "helmet", x20, EN_EQUIP + 5*SK_SIZE, 9
    U32IS "weapon", x20, EN_EQUIP, 8
    GOOD "velocity", 104, 20, 0
    GOOD "hurt", 44, 20, 0, 0, 0, 0
    U32IS "red for ten ticks", x20, EN_HURTTIME, 10
    ; riding: the player on the zombie and off again
    GOOD "mount", 110, 20, 1, 7
    U32IS "rides", x19, PM_VEHICLE, 20
    GOOD "dismount", 110, 20, 0
    U32IS "walks", x19, PM_VEHICLE, -1
    GOOD "it dies", 35, 0, 0, 0, 20, 3
    F32IS "no health", x20, EN_HEALTH, 0
    ; a second entity with the same UUID and another id is refused: UUID (0, 20) with id 21
    mov w0, #20
    GOOD "mount again", 110, 20, 1, 7
    GOOD "remove", 79, 1, 20
    mov w0, #20
    bl _play_ent
    cmp x0, #0
    cset w0, eq
    CHECK "gone", #0
    U32IS "and its rider is off", x19, PM_VEHICLE, -1
    ; short deltas count from the quantised place: -2.5 / 4096 and one more is -1 / 4096
    MOV64 x9, 0xbf44000000000000
    fmov d0, x9
    mov w0, #22
    CSTR x1, "minecraft:item"
    bl spawn
    GOOD "a short step", 55, 22, 1, 0, 1, 0, 0, 0, 0
    mov w0, #22
    bl _play_ent
    mov x20, x0
    cbz x20, 99f
    F64IS "-1 / 4096", x20, EN_POS, 0xbf30000000000000
    ; its stack
    GOOD "a stack", 102, 22, 8, 7, 3, 5, 0, 0, 0xff
    U32IS "item 5", x20, EN_STACK + SK_ITEM, 5
    U32IS "three", x20, EN_STACK + SK_COUNT, 3
    LEAVE
99: LEAVE
t_entities2:
    ENTER
    bl fresh
    movi d0, #0
    mov w0, #22
    CSTR x1, "minecraft:item"
    bl spawn
    GOOD "a stack", 102, 22, 8, 7, 3, 5, 0, 0, 0xff
    GOOD "take", 128, 22, 7, 2
    mov w0, #22
    bl _play_ent
    cbz x0, 9f
    U32IS "one left", x0, EN_STACK + SK_COUNT, 1
    ADR x9, v
    str xzr, [x9, #V_TAKEN]
    GOOD "take the last", 128, 22, 7, 1
    mov w0, #22
    bl _play_ent
    cmp x0, #0
    cset w0, eq
    CHECK "taken", #0
    ADR x9, v
    ldr x9, [x9, #V_TAKEN]
    cmp x9, #0
    cset w0, ne
    CHECK "the listener still saw it", #0
    ; a player needs an entry in the list
    movi d0, #0
    mov w0, #30
    CSTR x1, "minecraft:player"
    bl spawn
    mov w0, #30
    bl _play_ent
    cmp x0, #0
    cset w0, eq
    CHECK "an unlisted player", #0
    GOOD "player info", 72, 1, 1, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,30, 1,'A', 0
    movi d0, #0
    mov w0, #30
    CSTR x1, "minecraft:player"
    bl spawn
    ; the same UUID under another id
    ADR x0, wb
    ldr x9, [x0]
    mov w10, #31
    strb w10, [x9]
    mov w0, #1
    bl send_wb
    mov w0, #31
    bl _play_ent
    cmp x0, #0
    cset w0, eq
    CHECK "a second one with that UUID", #0
    ; players take steps of 3 ticks: 3, -, 6, -, -, - gives 1, 2, 3.3, 4.7, 6, 6
    mov w21, #0
1:  tbnz w21, #0, 2f
    cmp w21, #2
    b.hi 2f
    fmov d0, #3.0
    fmov d1, #6.0
    cmp w21, #0
    fcsel d0, d0, d1, eq
    mov w0, #30
    mov w1, #3
    bl sync
2:  CKCALL _play_tick_entities
    ADR x9, player_x
    ldr d0, [x9, w21, uxtw #3]
    mov w0, #30
    bl near_x
    CHECK "a player's steps", x21
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    ; bundles: nothing before the end, then all; a configuration start inside ends the connection
    bl fresh
    GOOD "bundle", 0
    GOOD "in it", 108, 3
    ADR x9, _play_me
    U32IS "not yet", x9, PM_SEL, 0
    GOOD "bundle end", 0
    ADR x9, _play_me
    U32IS "now", x9, PM_SEL, 3
    GOOD "bundle", 0
    EMPTY 121
    cmn w0, #2
    cset w0, eq
    CHECK "configuration inside a bundle", #0
9:  LEAVE

; the receive loop over net.s's interface: packets, its events, the end
t_loop:
    ENTER
    bl _play_reset
    ADR x9, queue
    ADR x10, _stub_in
    str x9, [x10]
    mov x9, #4
    ADR x10, _stub_nin
    str x9, [x10]
    ADR x9, v + V_STATE
    str xzr, [x9]
    mov w0, #3
    CKCALL _play_poll
    cmp w0, #3
    cset w0, eq
    CHECK "three at most", #0
    mov w0, #100
    CKCALL _play_poll
    cmp w0, #1
    cset w0, eq
    CHECK "the fourth", #0
    ADR x9, v + V_STATE
    ldrb w10, [x9, #PS_REGISTRIES]
    ldrb w11, [x9, #PS_CONFIGURE]
    cmp w10, #1
    ccmp w11, #2, #0, eq            ; as an event and as the packet
    cset w0, eq
    CHECK "configuration over and back", #0
    ADR x9, _play_me
    U32IS "difficulty", x9, PM_DIFF, 2
    ADR x9, _stub_closed
    mov x10, #1
    str x10, [x9]
    mov w0, #100
    CKCALL _play_poll
    cmn w0, #1
    cset w0, eq
    CHECK "closed", #0
    TEXTIS "why", text, PT_DISCONNECT*256, "stub closed"
    ADR x9, _stub_closed
    str xzr, [x9]
    LEAVE
.section __TEXT,__const
q_diff: .byte 2, 0
.section __DATA,__const
.p2align 3
queue:
    .long 0x10000, 0
    .quad 0
    .long 11, 2
    .quad q_diff
    .long 0x10001, 0
    .quad 0
    .long 121, 0
    .quad 0
.text

; ---------------------------------------------------------------- recorded sessions
; Every play packet of a real server is taken, the state at the end is what the server says it is, and
; the answers are the ones the recording client gave
.macro SESSION name
    CSTR x0, "\name"
    bl session
.endm
t_sessions:
    ENTER
    bl wtab_init
    SESSION "stand"
    SESSION "lan_stand"
    SESSION "chest"
    SESSION "death"
    SESSION "full_registries"
    SESSION "other_player"
    SESSION "other_player_by_other"
    SESSION "zombie_item"
    LEAVE
.set SE_PATH, 64
read_session: ; (x0 name, x1 format, x2 size*) -> bytes or 0
    ENTER 288
    mov x19, x2
    str x0, [sp]
    mov x2, x1
    add x0, sp, #32
    mov x1, #256
    bl _snprintf
    add x0, sp, #32
    mov x1, x19
    bl _rt_read_file
    LEAVE
; count(x0 bytes, x1 len, w2 id) -> x0 how many play packets have that id
count:
    add x1, x0, x1
    mov x9, #0
1:  cmp x0, x1
    b.hs 2f
    ldp w10, w11, [x0]
    ldr w12, [x0, #8]
    add x0, x0, #12
    add x0, x0, x12
    cmp w10, #4
    ccmp w11, w2, #0, eq
    cinc x9, x9, eq
    b 1b
2:  mov x0, x9
    ret
session:
    ENTER 96
    mov x19, x0
    CSTR x1, "build/fixtures2/session_%s.bin"
    add x2, sp, #32
    bl read_session
    mov x20, x0
    cbz x20, 90f
    mov x0, x19
    CSTR x1, "build/fixtures2/session_%s.sent.bin"
    add x2, sp, #40
    bl read_session
    mov x26, x0
    bl _play_reset
    bl _stub_clear
    ADR x9, v
    str xzr, [x9, #V_CHUNKS]
    str xzr, [x9, #V_FORGOT]
    str xzr, [x9, #V_SPAWNED]
    str xzr, [x9, #V_REMOVED]
    ADR x0, chat
    strb wzr, [x0]
    mov x0, #1024
    MOV32 w1, W_SIZE
    bl _calloc                      ; only the pages that chunks use become real
    ADR x9, world
    str x0, [x9]
    ADR x9, wv
    stp xzr, xzr, [x9, #WV_NBE]
    str xzr, [x9, #WV_RELIT]
    ADR x9, nrelit
    str xzr, [x9]
    mov x0, x19
    CSTR x1, "build/fixtures2/session_%s.json"
    add x2, sp, #56
    bl read_session
    cbz x0, 11f
    ldr x9, [sp, #56]
    strb wzr, [x0, x9]
11: bl facts_begin
    ldr x21, [sp, #32]
    add x21, x20, x21
    mov x22, x20
    mov w23, #0
1:  cmp x22, x21
    b.hs 3f
    ldp w9, w0, [x22]
    ldr w2, [x22, #8]
    add x1, x22, #12
    add x22, x1, x2
    cmp w9, #4
    b.ne 1b
    str w0, [sp, #48]
    cmp w0, #47
    b.ne 12f
    stp x1, x2, [sp, #64]
    mov x0, x1
    mov x1, x2
    bl tight
    ldp x1, x2, [sp, #64]
    ldr w0, [sp, #48]
12: CKCALL _play_packet
    cmp w0, #0
    cset w0, eq
    ldr w9, [sp, #48]
    CHECK "a packet of a session", x9
    ldr w0, [sp, #48]
    bl facts_packet
    add w23, w23, #1
    tst w23, #31
    b.ne 1b
    CKCALL _play_tick_start         ; some time passes now and then
    CKCALL _play_tick_entities
    CKCALL _play_tick_end
    b 1b
3:  ; the end
    mov x0, x19
    bl facts_end
    bl wlight
    ADR x9, wv
    ldr x0, [x9, #WV_WRONG]
    cmp x0, #0
    cset w0, eq
    ldr x9, [x9, #WV_WRONG]
    CHECK "light that does not follow from the blocks", x9
    ADR x9, wv
    ldr x10, [x9, #WV_NBE]
    ldr x11, [x9, #WV_CELLS]
    ldr x12, [x9, #WV_SKIP]
    ldr x13, [x9, #WV_RELIT]
    ldr x14, [x9, #WV_WRONG]
    ldpsw x15, x16, [x9, #WV_FIRST]
    ldrsw x17, [x9, #WV_FIRST+8]
    ldr w8, [x9, #WV_FIRST+12]
    sub sp, sp, #80
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    stp x16, x17, [sp, #48]
    str x8, [sp, #64]
    CSTR x0, "play:   %ld block entities; light checked in %ld cells (%ld beside shaped blocks left out): %ld to light anew after changes, %ld wrong (first %ld %ld %ld, %lx)\n"
    bl _printf
    add sp, sp, #80
    ADR x9, world
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
    ADR x9, fv
    ldr x0, [x9]
    str xzr, [x9]
    bl _rt_free
    mov x0, x19
    CSTR x1, "build/fixtures2/session_%s.json"
    add x2, sp, #56
    bl read_session
    mov x24, x0
    cbz x24, 5f
    ldr x9, [sp, #56]
    strb wzr, [x24, x9]
    CSTR x1, "\"player_at_end\""
    bl _strstr
    mov x24, x0
    cbz x24, 5f
    ADR x25, _play_me
    CSTR x1, "\"position\""
    bl _strstr
    cbz x0, 5f
    add x0, x0, #10
    mov w28, #0
4:  ldrb w9, [x0], #1               ; the next number
    sub w10, w9, #'0'
    cmp w10, #9
    b.ls 42f
    cmp w9, #'-'
    b.ne 4b
42:
    sub x0, x0, #1
    add x1, sp, #64
    bl _strtod
    add x9, x25, w28, uxtw #3
    ldr d1, [x9, #PM_POS]
    fcmp d0, d1
    cset w0, eq
    CHECK "position at the end", x28
    ldr x0, [sp, #64]
    add w28, w28, #1
    cmp w28, #3
    b.lo 4b
    mov x0, x24
    CSTR x1, "\"health\""
    bl _strstr
    cbz x0, 5f
    add x0, x0, #10
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    ADR x9, vt
    ldr s1, [x9, #VT_HEALTH]
    fcmp s0, s1
    cset w0, eq
    ldr w10, [x9, #VT_HEALTH]
    CHECK "health at the end", x10
    mov x0, x24
    CSTR x1, "\"food\""
    bl _strstr
    cbz x0, 5f
    add x0, x0, #7
41: ldrb w9, [x0], #1
    sub w10, w9, #'0'
    cmp w10, #9
    b.hi 41b
    sub x0, x0, #1
    mov x1, #0
    bl _strtod
    fcvtzs w9, d0
    ADR x10, vt
    ldr w10, [x10, #VT_FOOD]
    cmp w9, w10
    cset w0, eq
    CHECK "food at the end", x10
5:  ; 213 chunks came per world and none was dropped
    ADR x9, v
    ldr x9, [x9, #V_CHUNKS]
    str x9, [sp, #64]
    ldr x1, [sp, #32]
    mov x0, x20
    mov w2, #47
    bl count
    ldr x9, [sp, #64]
    cmp x0, x9
    cset w0, eq
    CHECK "every chunk is taken", x9
    cbz x26, 8f
    ; the answers: teleports with the same bytes, one word per batch of chunks
    mov x0, x26
    ldr x1, [sp, #40]
    mov w2, #11
    bl count
    mov x24, x0
    mov w0, #11
    bl sent_count
    cmp x0, x24
    cset w0, eq
    CHECK "chunk batches answered", x0
    mov x0, x26
    ldr x1, [sp, #40]
    bl same_teleports
    CHECK "teleports confirmed as recorded", #0
8:  mov w0, #2
    bl _play_count
    ADR x9, v
    ldp x10, x11, [x9, #V_SPAWNED]
    str x0, [sp, #24]
    sub x10, x10, x11
    cmp x10, x0
    cset w0, eq
    CHECK "spawned less removed", x10
    ldr x0, [sp, #24]
    stp x19, x23, [sp]
    str x0, [sp, #16]
    ADR x9, chat
    str x9, [sp, #24]
    CSTR x0, "play: session %s: %d packets, %d entities at the end, last chat \"%s\"\n"
    bl _printf
    mov x0, x20
    bl _rt_free
    mov x0, x26
    bl _rt_free
    LEAVE
90: str x19, [sp]
    CSTR x0, "SKIP session %s\n"
    bl _printf
    LEAVE
sent_count: ; (w0 id) -> x0
    ADR x9, _stub_out
    ADR x10, _stub_nout
    ldr x10, [x10]
    mov x11, #0
1:  cbz x10, 2f
    ldp w12, w13, [x9]
    cmp w12, w0
    cinc x11, x11, eq
    add x13, x13, #8 + 3
    and x13, x13, #~3
    add x9, x9, x13
    sub x10, x10, #1
    b 1b
2:  mov x0, x11
    ret
same_teleports: ; (x0 recording, x1 len) -> 1: packet 0 in the same order with the same bytes
    ENTER
    mov x19, x0
    add x20, x0, x1
    ADR x21, _stub_out
    ADR x22, _stub_nout
    ldr x22, [x22]
1:  cmp x19, x20
    b.hs 5f
    ldp w9, w10, [x19]
    ldr w23, [x19, #8]
    add x24, x19, #12
    add x19, x24, x23
    cmp w9, #4
    ccmp w10, #0, #0, eq
    b.ne 1b
2:  cbz x22, 9f
    ldp w9, w10, [x21]
    add x0, x21, #8
    add x11, x10, #8 + 3
    and x11, x11, #~3
    add x21, x21, x11
    sub x22, x22, #1
    cbnz w9, 2b
    cmp w10, w23
    b.ne 9f
    mov x1, x24
    mov x2, x23
    bl _memcmp
    cbz w0, 1b
9:  mov w0, #0
    LEAVE
5:  mov w0, #1
    LEAVE

; ---------------------------------------------------------------- broken packets
.set MAXSEEDS, 1024
.zerofill __DATA,__bss,seeds,MAXSEEDS*16,3      ; {u32 id, u32 len, ptr}
.zerofill __DATA,__bss,nseeds,8,3
.zerofill __DATA,__bss,perid,256*4,3
guard: ; 1 MB, the page after it cannot be read
    ENTER
    mov x0, #0
    MOV32 w1, 0x104000
    mov w2, #3
    mov w3, #0x1002
    mov w4, #-1
    mov x5, #0
    bl _mmap
    add x19, x0, #0x100000
    mov x0, x19
    mov x1, #0x4000
    mov w2, #0
    bl _mprotect
    ADR x9, v
    str x19, [x9, #V_GUARD]
    LEAVE
rnd: ; -> x0. Leaf, xorshift
    ADR x9, v
    ldr x0, [x9, #V_SEED]
    eor x0, x0, x0, lsl #13
    eor x0, x0, x0, lsr #7
    eor x0, x0, x0, lsl #17
    str x0, [x9, #V_SEED]
    MOV64 x10, 0x9e3779b97f4a7c15
    mul x0, x0, x10
    eor x0, x0, x0, lsr #29
    ret
add_seed: ; (w0 id, x1 bytes, w2 len): at most 8 of a kind
    cmp w0, #145
    b.hs 1f
    cbz w2, 1f
    ADR x9, perid
    ldr w10, [x9, w0, uxtw #2]
    cmp w10, #8
    b.hs 1f
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, nseeds
    ldr x10, [x9]
    cmp x10, #MAXSEEDS
    b.hs 1f
    add x11, x10, #1
    str x11, [x9]
    ADR x9, seeds
    add x9, x9, x10, lsl #4
    stp w0, w2, [x9]
    str x1, [x9, #8]
1:  ret
seeds_from: ; (x0 session)
    ENTER 16
    CSTR x1, "build/fixtures2/session_%s.bin"
    mov x2, sp
    bl read_session
    cbz x0, 9f
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
1:  cmp x19, x20
    b.hs 9f
    ldp w9, w0, [x19]
    ldr w2, [x19, #8]
    add x1, x19, #12
    add x19, x1, x2
    cmp w9, #4
    b.ne 1b
    bl add_seed
    b 1b
9:  LEAVE
mutate: ; (x0 bytes, x1 len) -> x0 copy at the guard page, x1 len: 1..8 changes, one in four cut short
    ENTER
    mov x19, x0
    mov x20, x1
    bl rnd
    tst x0, #0x30
    b.ne 1f
    ubfx x0, x0, #8, #32
    udiv x1, x0, x20
    msub x20, x1, x20, x0
1:  ADR x9, v
    ldr x21, [x9, #V_GUARD]
    sub x21, x21, x20
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl _memcpy
    cbz x20, 3f
    bl rnd
    ubfx x22, x0, #3, #3
    add x22, x22, #1
2:  bl rnd
    and x1, x0, #0xffffffff
    lsr x2, x0, #40
    tst x0, #0x700000000
    mov x4, #64                     ; most of them near the start, where the counts are
    cmp x20, x4
    csel x4, x20, x4, lo
    tst x0, #0x700000000
    csel x4, x20, x4, eq
    udiv x3, x1, x4
    msub x1, x3, x4, x1
    ldrb w3, [x21, x1]
    tbz x0, #39, 21f
    and w5, w2, #7                  ; one bit
    mov w6, #1
    lsl w6, w6, w5
    eor w2, w3, w6
21: strb w2, [x21, x1]
    subs x22, x22, #1
    b.ne 2b
3:  mov x0, x21
    mov x1, x20
    LEAVE
.set FUZZ, 200000
t_fuzz:
    ENTER 64
    bl guard
    MOV64 x9, 0x243f6a8885a308d3
    ADR x10, v
    str x9, [x10, #V_SEED]
    ; every layout on nothing at all: no packet has more than MAXF fields
    mov w19, #0
1:  mov w0, w19
    ADR x10, v
    ldr x1, [x10, #V_GUARD]
    mov x2, #0
    sub x3, x1, #MAXF*8
    CKCALL _play_decode
    add w19, w19, #1
    cmp w19, #146
    b.lo 1b
    CSTR x0, "lan_stand"
    bl seeds_from
    CSTR x0, "death"
    bl seeds_from
    CSTR x0, "other_player"
    bl seeds_from
    CSTR x0, "chest"
    bl seeds_from
    CSTR x0, "zombie_item"
    bl seeds_from
    CSTR x0, "build/fixtures2/play_packets.bin"
    add x1, sp, #48
    bl _rt_read_file
    cbz x0, 3f
    mov x19, x0
    ldr x20, [sp, #48]
    add x20, x19, x20
2:  cmp x19, x20
    b.hs 3f
    ldrb w9, [x19, #OP_STATE]
    ldrb w10, [x19, #OP_DIR]
    cmp w9, #4
    ccmp w10, #0, #0, eq
    b.ne 22f
    ldrh w0, [x19, #OP_ID]
    ldrh w2, [x19, #OP_LEN]
    add x1, x19, #OP_BODY
21: ldrb w9, [x1], #1
    sub w2, w2, #1
    tbnz w9, #7, 21b
    bl add_seed
22: add x19, x19, #OP_SIZE
    b 2b
3:  CSTR x0, "build/fixtures2/play_packets2.bin"
    add x1, sp, #48
    bl _rt_read_file
    cbz x0, 3f
    mov x19, x0
    ldr x20, [sp, #48]
    add x20, x19, x20
2:  cmp x19, x20
    b.hs 3f
    ldrh w0, [x19, #O2_ID]
    ldrh w2, [x19, #O2_LEN]
    add x1, x19, #O2_BODY
21: ldrb w9, [x1], #1
    sub w2, w2, #1
    tbnz w9, #7, 21b
    bl add_seed
    add x19, x19, #O2_SIZE
    b 2b
3:
.macro SEED id, name
    mov w0, #\id
    ADR x1, \name
    mov w2, #\name\()_size
    bl add_seed
.endm
    SEED 24, v_completions
    SEED 41, v_rules
    SEED 142, v_waypoint
    SEED 135, v_attributes
    SEED 53, v_map
    SEED 31, v_debug_sample
    SEED 10, v_boss
    SEED 137, v_recipes
    SEED 54, v_offer
    SEED 67, v_chat
    ADR x9, nseeds
    ldr x28, [x9]
    MOV32 w19, FUZZ
    stp xzr, xzr, [sp]              ; results: taken, unknown, refused, ended
    stp xzr, xzr, [sp, #16]
    bl fresh
4:  bl rnd
    ubfx x9, x0, #7, #32
    udiv x10, x9, x28
    msub x9, x10, x28, x9
    ADR x10, seeds
    add x20, x10, x9, lsl #4
    ldr x0, [x20, #8]
    ldr w1, [x20, #4]
    bl mutate
    mov x2, x1
    mov x1, x0
    ldr w0, [x20]
    CKCALL _play_packet
    mov w9, w0
    cmp w9, #1
    b.gt 5f
    cmn w9, #2
    b.lt 5f
    and x10, x9, #3                 ; 0, 1, 3 = -1, 2 = -2
    ldr x11, [sp, x10, lsl #3]
    add x11, x11, #1
    str x11, [sp, x10, lsl #3]
    cmn w9, #2
    b.eq 6f
    tst w19, #31
    b.ne 7f
    CKCALL _play_tick_start
    CKCALL _play_tick_entities
    CKCALL _play_send_state
    CKCALL _play_tick_end
    MOV32 w9, 4095
    tst w19, w9
    b.ne 7f
6:  bl fresh
    b 7f
5:  mov w0, #0
    ldr w9, [x20]
    CHECK "result of a broken packet", x9
7:  subs w19, w19, #1
    b.ne 4b
    ldp x9, x10, [sp]
    ldp x11, x12, [sp, #16]
    stp x9, x12, [sp, #16]
    str x11, [sp, #32]
    MOV32 w9, FUZZ
    stp x9, x28, [sp]
    CSTR x0, "play: %d broken packets from %d: %d still valid, %d refused, %d ended the connection\n"
    bl _printf
    LEAVE

; ---------------------------------------------------------------- a trace of moving entities
; build/fixtures2/play_interp.bin (docs/FIXTURES2.md): the packet, then one tick, for a zombie, a player, a
; boat and an arrow. Every number is compared bit for bit; the detail of a failure is the record.
.set IR_KIND, 0
.set IR_TICK, 4
.set IR_LEN, 8
.set IR_ID, 12
.set IR_POS, 16
.set IR_YAW, 40                 ; yaw, pitch, head, body, walk position, walk speed
.set IR_BODY, 64
.set IR_SIZE, 128
.section __TEXT,__const
.p2align 2
ir_at: .long EN_YAW, EN_PITCH, EN_HEADYAW, EN_BODYYAW, EN_LIMB, EN_LIMBSPD
.section __DATA,__const
.p2align 3
ir_types: .quad ir_zombie, ir_player, ir_boat, ir_arrow
.section __TEXT,__cstring,cstring_literals
ir_zombie: .asciz "minecraft:zombie"
ir_player: .asciz "minecraft:player"
ir_boat: .asciz "minecraft:oak_boat"
ir_arrow: .asciz "minecraft:arrow"
.text
t_interp:
    ENTER 64
    CSTR x0, "build/fixtures2/play_interp.bin"
    add x1, sp, #48
    bl _rt_read_file
    cbz x0, 90f
    mov x19, x0
    ldr x22, [sp, #48]
    lsr x22, x22, #7                ; records
    mov w23, #0                     ; this one
    mov w28, #0                     ; numbers that are not the same bits
1:  cmp w23, w22
    b.hs 80f
    ldr w9, [x19, #IR_TICK]
    cbnz w9, 2f
    bl fresh                        ; tick 0: a new entity 77
    GOOD "the player's entry", 72, 1, 1, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,77, 3,'B','o','b', 0
    ldr w9, [x19, #IR_KIND]
    ADR x0, ir_types
    ldr x0, [x0, w9, uxtw #3]
    bl _ent_find
    mov w20, w0
    ADR x0, wb
    bl _nw_reset
    WR varint, w1, #77
    WR i64, x1, #0
    WR i64, x1, #77
    WR varint, w1, w20
    fmov d0, #10.5
    WR f64
    MOV64 x9, 0x4050000000000000    ; 64
    fmov d0, x9
    WR f64
    fmov d0, #-3.25
    WR f64
    MOV32 w1, 0x00087068            ; no motion, pitch 8, yaw 112, head 104 of 256
    WR i32
    WR varint, w1, #0
    mov w0, #1
    bl send_wb
    cmp w0, #0
    cset w0, eq
    CHECK "trace: it comes", x23
2:  ldr w0, [x19, #IR_ID]
    tbnz w0, #31, 4f
    add x1, x19, #IR_BODY
    ldr w2, [x19, #IR_LEN]
3:  ldrb w9, [x1], #1               ; past the packet id
    sub w2, w2, #1
    tbnz w9, #7, 3b
    CKCALL _play_packet
    cmp w0, #0
    cset w0, eq
    CHECK "trace: the packet is taken", x23
4:  CKCALL _play_tick_entities
    mov w0, #77
    bl _play_ent
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "trace: it is there", x23
    cbz x20, 7f
    mov w24, #0
5:  add x9, x19, w24, uxtw #3
    ldr x25, [x9, #IR_POS]
    add x9, x20, w24, uxtw #3
    ldr x26, [x9, #EN_POS]
    cmp x25, x26
    cset w0, eq
    cinc w28, w28, ne
    CHECK "trace: position", x23
    cmp x25, x26
    b.eq 51f
    fmov d0, x25
    fmov d1, x26
    bl ir_differ
51: add w24, w24, #1
    cmp w24, #3
    b.lo 5b
    mov w24, #0
6:  ldr w9, [x19, #IR_KIND]
    cmp w9, #2                      ; boat, arrow: no head, body and legs
    ccmp w24, #2, #0, hs
    b.hs 7f
    add x9, x19, w24, uxtw #2
    ldr w25, [x9, #IR_YAW]
    ADR x9, ir_at
    ldr w9, [x9, w24, uxtw #2]
    ldr w26, [x20, w9, uxtw]
    ldr w9, [x19, #IR_KIND]
    cmp w9, #3
    ccmp w24, #0, #0, eq
    b.ne 62f
    fmov s0, w25                    ; an arrow's yaw may be whole turns away: ours goes the short way
    fmov s1, w26
    fsub s2, s0, s1
    fmov s3, #1.0
    MOV32 w9, 0x43b40000            ; 360
    fmov s4, w9
    fdiv s3, s2, s4
    frintn s3, s3
    fmsub s2, s3, s4, s2
    fcmp s2, #0.0
    csel w26, w25, w26, eq
62: cmp w25, w26
    cset w0, eq
    cinc w28, w28, ne
    CHECK "trace: turn or walk", x23
    cmp w25, w26
    b.eq 61f
    fmov s0, w25
    fmov s1, w26
    fcvt d0, s0
    fcvt d1, s1
    add w24, w24, #3
    bl ir_differ
    sub w24, w24, #3
61: add w24, w24, #1
    cmp w24, #6
    b.lo 6b
7:  add x19, x19, #IR_SIZE
    add w23, w23, #1
    b 1b
80: stp x22, x28, [sp]
    CSTR x0, "play: play_interp.bin, %d ticks, %d numbers differ\n"
    bl _printf
    LEAVE
90: CSTR x0, "SKIP play_interp.bin"
    bl _puts
    LEAVE
ir_differ: ; d0 Horizon's, d1 ours, w23 record, w24 which: x y z yaw pitch head body walk speed
    PUSH
    sub sp, sp, #32
    mov w9, w23
    mov w10, w24
    stp x9, x10, [sp]
    stp d0, d1, [sp, #16]
    CSTR x0, "  record %d number %d: %.9g, ours %.9g\n"
    bl _printf
    add sp, sp, #32
    POP

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 9f
    bl _jm_init
    bl _ent_init
    bl set_up
    bl t_vectors
    bl t_player
    bl t_moves
    bl t_dig
    bl t_menus
    bl t_entities
    bl t_entities2
    bl t_interp
    bl t_loop
    bl t_oracle
    bl t_oracle2
    bl t_chunks
    bl t_sessions
    bl t_fuzz
    CSTR x0, "play"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP play: no pack in build/pack"
    bl _puts
    mov w0, #0
    LEAVE
