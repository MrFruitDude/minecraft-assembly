; Jigsaw structures: villages, outposts, bastions, ancient cities, trail ruins, trial chambers, camps.
; Lays the pieces of a start out; template.s places them. Ported from
; horizon-world/src/worldgen/structure/jigsaw.rs (place_start, lay_out_children, Placer::children, vanilla draws only)
; and start.rs (generate, resolve_aliases). Every random draw stands in the order of the source.
;
; A list of taken boxes ("free" in the source) only ever holds boxes of pieces, so the lists run through the pieces:
; JP_NEXT links them. Free 0 is the space around the whole structure, free i+1 the inside of piece i.
; The array of pieces moves when it grows: across a call of _sg_piece only indexes are kept.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "structure.inc"

; own fields of a piece
.set JP_NEXT, PI_D+0        ; u32 next piece + 1 in the same free
.set JP_HEAD, PI_D+4        ; u32 first piece + 1 of the free inside this piece
.set JP_FREE, PI_D+8        ; u32 free its children go to when they do not start inside it
.set JP_PRIO, PI_D+12       ; i32 placement priority
.set JP_WAIT, PI_D+20       ; u32 1: its children are still to be placed

; JG: scratch of a worker (SW_JIG)
.set JG_CONT, 0             ; i32[6] box of free 0
.set JG_HEAD, 24            ; u32 first piece + 1 of free 0
.set JG_EMPTY, 28           ; u32 pool minecraft:empty
.set JG_FTJ, 32             ; TJ: the one jigsaw of a feature element
.set JG_SRC, 64             ; u8[64] order of the source's jigsaws
.set JG_TGT, 128            ; u8[64] and of the candidate's
.set JG_FIRST, 192          ; u32 no piece before this one waits
.set JG_SD, 208             ; SD of _jig_layout
.set JG_CAND, JG_SD + SD_BYTES  ; u16[]: candidates
.set MAXJIG, 64

.section __TEXT,__const
.p2align 2
steps:  .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
turned: .byte 0,1,2,3,4,5,0,0, 0,1,5,4,2,3,0,0, 0,1,3,2,5,4,0,0, 0,1,4,5,3,2,0,0   ; [rotation][direction]
.text

; x\r = EL* of w\i, x\s = section
.macro ELAT r, i, s
    ldr w\r, [x\s, #TH_ELEM]
    add x\r, x\s, x\r
    add x\r, x\r, x\i, lsl #5
.endm
; x\r = TPO* of w\i
.macro POOLAT r, i, s
    ldr w\r, [x\s, #TH_POOLS]
    add x\r, x\s, x\r
    add x\r, x\r, x\i, lsl #5
.endm

; turn(w0 x, w1 z, w2 rotation) -> w0, w1: StructureTemplate::transform around 0 without mirror. Clobbers x9.
turn:
    tst w2, #1
    mov w9, w0
    csneg w0, w0, w1, eq
    csel w1, w1, w9, eq
    tbz w2, #1, 1f
    neg w0, w0
    neg w1, w1
1:  ret

; elem_box(x0 section, x1 EL*, w2 rotation, x3 i32 out[6]): bounding_box at position 0
elem_box:
    ldrb w9, [x1, #EL_KIND]
    cmp w9, #1
    b.eq 1f
    cmp w9, #3
    b.eq 3f
    stp xzr, xzr, [x3]
    str xzr, [x3, #16]
    ret
1:  ldrh w9, [x1, #EL_TPL]
    ldr w10, [x0, #TH_TPL]
    add x10, x0, x10
    add x10, x10, x9, lsl #6
    ldrh w4, [x10, #TPL_SIZE]
    ldrh w5, [x10, #TPL_SIZE+2]
    ldrh w6, [x10, #TPL_SIZE+4]
    sub w4, w4, #1
    sub w5, w5, #1
    sub w6, w6, #1
    tst w2, #1
    csneg w7, w4, w6, eq
    csel w8, w6, w4, eq
    tbz w2, #1, 2f
    neg w7, w7
    neg w8, w8
2:  cmp w7, #0
    csel w9, w7, wzr, lt
    csel w10, w7, wzr, gt
    cmp w5, #0
    csel w11, w5, wzr, lt
    csel w12, w5, wzr, gt
    cmp w8, #0
    csel w13, w8, wzr, lt
    csel w14, w8, wzr, gt
    stp w9, w11, [x3]
    stp w13, w10, [x3, #8]
    stp w12, w14, [x3, #16]
    ret
3:  ; the boxes of its elements together, without empty ones
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov w20, w2
    mov x21, x3
    ldp w9, w22, [x1, #EL_SUB]
    ELAT 23, 9, 19
    mov w24, #0                     ; found one
    stp xzr, xzr, [x21]
    str xzr, [x21, #16]
4:  cbz w22, 7f
    ldrb w9, [x23, #EL_KIND]
    cbz w9, 6f
    mov x0, x19
    mov x1, x23
    mov w2, w20
    add x3, sp, #64
    cmp w24, #0
    csel x3, x21, x3, eq
    bl elem_box
    cbz w24, 5f
    ldr d0, [sp, #64]               ; min x, y
    ldr d1, [x21]
    smin v0.2s, v0.2s, v1.2s
    str d0, [x21]
    ldr w9, [sp, #72]
    ldr w10, [x21, #8]
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x21, #8]
    ldr w9, [sp, #76]
    ldr w10, [x21, #12]
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x21, #12]
    ldr d0, [sp, #80]
    ldr d1, [x21, #16]
    smax v0.2s, v0.2s, v1.2s
    str d0, [x21, #16]
5:  mov w24, #1
6:  add x23, x23, #EL_BYTES
    sub w22, w22, #1
    b 4b
7:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp], #96
    ret

; elem_jigs(x0 section, x1 EL*, x2 JG*) -> x0 TJ*, w1 how many, w2 mask for a rotation (0: they never turn). Leaf.
elem_jigs:
    ldrb w9, [x1, #EL_KIND]
    cmp w9, #3
    b.ne 1f
    ldp w9, w10, [x1, #EL_SUB]      ; a list has those of its first element
    cbz w10, 9f
    ELAT 1, 9, 0
    ldrb w9, [x1, #EL_KIND]
1:  cmp w9, #2
    b.eq 2f
    cmp w9, #1
    b.ne 9f
    ldrh w9, [x1, #EL_TPL]
    ldr w10, [x0, #TH_TPL]
    add x10, x0, x10
    add x10, x10, x9, lsl #6
    ldrh w11, [x10, #TPL_NPAL]
    cbz w11, 9f
    ldp w1, w9, [x10, #TPL_NJIG]
    add x0, x0, x9
    mov w2, #3
    ret
2:  add x0, x2, #JG_FTJ
    mov w1, #1
    mov w2, #0
    ret
9:  mov w1, #0
    mov w2, #0
    ret

; order(SW*, x1 TJ*, w2 n, x3 u8 out[MAXJIG]): shuffled_jigsaws, as places in the list. Shuffled, then stable by
; selection priority, highest first.
order:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    cmp w2, #MAXJIG
    b.hi Lbad
    add x19, x0, #SW_LR
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w9, #0
1:  cmp w9, w2
    b.hs 2f
    strb w9, [x3, w9, uxtw]
    add w9, w9, #1
    b 1b
2:  mov w23, w21
3:  cmp w23, #2
    b.lo 4f
    mov x0, x19
    mov w1, w23
    bl _lr_bound
    sub w23, w23, #1
    ldrb w9, [x22, w23, uxtw]
    ldrb w10, [x22, w0, uxtw]
    strb w10, [x22, w23, uxtw]
    strb w9, [x22, w0, uxtw]
    b 3b
4:  mov w9, #1                      ; insertion sort: nearly always there is nothing to move
5:  cmp w9, w21
    b.hs 8f
    ldrb w10, [x22, w9, uxtw]
    add x11, x20, x10, lsl #5
    ldr w11, [x11, #TJ_SELECT]
    mov w12, w9
6:  sub w13, w12, #1
    ldrb w14, [x22, w13, uxtw]
    add x15, x20, x14, lsl #5
    ldr w15, [x15, #TJ_SELECT]
    cmp w15, w11
    b.ge 7f
    strb w14, [x22, w12, uxtw]
    mov w12, w13
    cbnz w12, 6b
7:  strb w10, [x22, w12, uxtw]
    add w9, w9, #1
    b 5b
8:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr x23, [sp, #48]
    ldp x29, x30, [sp], #64
    ret
Lbad:
    brk #0x51

; cands(SW*, w1 pool, x2 u16 *out) -> x0 behind the last one: the pool's elements by weight, shuffled
cands:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ldr x9, [x0, #SW_SEC]
    POOLAT 10, 1, 9
    ldp w20, w11, [x10, #TPO_N]
    add x1, x9, x11
    add x19, x0, #SW_LR
    mov x21, x2
    lsl w2, w20, #1
    mov x0, x21
    cbz w20, 2f
    bl _memcpy
2:  mov w22, w20
1:  cmp w22, #2
    b.lo 3f
    mov x0, x19
    mov w1, w22
    bl _lr_bound
    sub w22, w22, #1
    ldrh w9, [x21, w22, uxtw #1]
    ldrh w10, [x21, w0, uxtw #1]
    strh w10, [x21, w22, uxtw #1]
    strh w9, [x21, w0, uxtw #1]
    b 1b
3:  add x0, x21, w20, uxtw #1
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; pool_of(SW*, w1 pool as written or 0xffff) -> w0 the pool it means after the aliases, or 0xffff. Leaf.
pool_of:
    mov w9, #0xffff
    cmp w1, w9
    b.eq 1f
    ldr x10, [x0, #SW_ALIAS]
    ldrh w1, [x10, w1, uxtw #1]
    cmp w1, w9
    b.eq 1f
    ldr x10, [x0, #SW_SEC]
    POOLAT 11, 1, 10
    ldrh w11, [x11, #TPO_EXISTS]
    cmp w11, #0
    csel w1, w9, w1, eq
1:  mov w0, w1
    ret

; pool_max(SW*, w1 pool or 0xffff) -> w0 greatest height. Leaf.
pool_max:
    mov w9, #0xffff
    cmp w1, w9
    b.eq 1f
    ldr x10, [x0, #SW_SEC]
    POOLAT 11, 1, 10
    ldr w0, [x11, #TPO_MAX]
    ret
1:  mov w0, #0
    ret

; fits(x0 PI* pieces, x1 JG*, w2 free, x3 i32 box[6]) -> w0. Leaf.
fits:
    cbz w2, 1f
    add x9, x0, x2, lsl #7
    sub x9, x9, #PI_BYTES           ; the free inside a piece: its box
    ldr w10, [x9, #JP_HEAD]
    b 2f
1:  mov x9, x1
    ldr w10, [x1, #JG_HEAD]
2:  ldp w4, w5, [x3]
    ldp w6, w7, [x3, #8]
    ldp w8, w11, [x3, #16]
    ldp w12, w13, [x9]
    cmp w4, w12
    ccmp w5, w13, #8, ge            ; else: N, "less"
    b.lt 9f
    ldp w12, w13, [x9, #8]
    cmp w6, w12
    b.lt 9f
    cmp w7, w13
    b.gt 9f
    ldp w12, w13, [x9, #16]
    cmp w8, w12
    b.gt 9f
    cmp w11, w13
    b.gt 9f
3:  cbz w10, 8f
    add x9, x0, x10, lsl #7
    sub x9, x9, #PI_BYTES
    ldr w10, [x9, #JP_NEXT]
    ldp w12, w13, [x9]              ; min x, y
    ldp w14, w15, [x9, #8]          ; min z, max x
    cmp w12, w7
    b.gt 3b
    cmp w15, w4
    b.lt 3b
    cmp w14, w11
    b.gt 3b
    ldp w16, w17, [x9, #16]         ; max y, z
    cmp w17, w6
    b.lt 3b
    cmp w13, w8
    b.gt 3b
    cmp w16, w5
    b.lt 3b
9:  mov w0, #0
    ret
8:  mov w0, #1
    ret

; _jig_sample(SW*) -> w0: the height provider SD_HEIGHT of SW_SD, drawn from SW_LR (anchor.rs, height_provider.rs)
FN _jig_sample
    ldr x9, [x0, #SW_SD]
    ldr x10, [x0, #SW_WG]
    ldp w11, w12, [x10, #WG_MINY]
    ldp w13, w14, [x9, #SD_HEIGHT]
    ldp w15, w16, [x9, #SD_HEIGHT+8]
    ldr w17, [x9, #SD_HEIGHT+16]
    add w12, w12, w11
    sub w12, w12, #1
    cbz w13, 2f
    cmp w13, #1
    b.ne 1f
    add w14, w14, w11
    b 2f
1:  sub w14, w12, w14
2:  cbz w17, 9f
    cbz w15, 4f
    cmp w15, #1
    b.ne 3f
    add w16, w16, w11
    b 4f
3:  sub w16, w12, w16
4:  cmp w14, w16
    b.gt 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w14, [sp, #16]
    add x0, x0, #SW_LR
    sub w1, w16, w14
    add w1, w1, #1
    bl _lr_bound
    ldr w14, [sp, #16]
    add w0, w0, w14
    ldp x29, x30, [sp], #32
    ret
9:  mov w0, w14
    ret

; jg_get(SW*) -> x0 JG*, with the alias table beside it
jg_get:
    ldr x9, [x0, #SW_JIG]
    cbz x9, 1f
    mov x0, x9
    ret
1:  ENTER
    mov x19, x0
    ldr x20, [x19, #SW_SEC]
    ; the longest pool decides how long a list of candidates can get
    ldr w21, [x20, #TH_NPOOLS]
    mov w22, #0
    mov w23, #0
2:  cmp w23, w21
    b.hs 3f
    POOLAT 9, 23, 20
    ldr w10, [x9, #TPO_N]
    cmp w10, w22
    csel w22, w10, w22, hi
    add w23, w23, #1
    b 2b
3:  mov w0, #1
    lsl w1, w22, #2
    add w1, w1, #JG_CAND + 16
    bl _wa_calloc
    cbz x0, Loom
    mov x24, x0
    lsl w0, w21, #1
    bl _wa_malloc
    cbz x0, Loom
    str x0, [x19, #SW_ALIAS]
    ; the pool minecraft:empty
    mov w23, #0
4:  cmp w23, w21
    b.hs Lbad
    POOLAT 9, 23, 20
    ldr w0, [x9, #TPO_NAME]
    bl _pack_str
    CSTR x1, "minecraft:empty"
    bl _strcmp
    cbz w0, 5f
    add w23, w23, #1
    b 4b
5:  str w23, [x24, #JG_EMPTY]
    ; a feature element's jigsaw: down, top south, rollable, fits any target
    POOLAT 9, 23, 20
    ldr w10, [x9, #TPO_NAME]
    mov w11, #(1 | 0<<1 | 3<<4)
    strb w11, [x24, #JG_FTJ+TJ_ROLL]
    str w23, [x24, #JG_FTJ+TJ_POOL]
    str w10, [x24, #JG_FTJ+TJ_TARGET]
    str x24, [x19, #SW_JIG]
    mov x0, x24
    LEAVE
Loom:
    brk #0x50

; binding(SW*, x1 u32* words, x2 GR*) -> x0 behind it: one pool alias (resolve_aliases, visit)
; direct {0, alias, target}, random {1, alias, n, total, {weight, target}[n]},
; random_group {2, n, total, {weight, bindings, words, those}[n]}; word 0 also holds the length << 8
binding:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w9, [x20]
    lsr w10, w9, #8
    add x22, x20, x10, lsl #2
    and w9, w9, #0xff
    cbz w9, 1f
    cmp w9, #1
    b.eq 2f
    ; group
    mov x0, x21
    ldr w1, [x20, #8]
    bl _gr_bound
    add x20, x20, #12
3:  ldp w9, w23, [x20]
    ldr w10, [x20, #8]
    add x20, x20, #12
    subs w0, w0, w9
    b.lt 4f
    add x20, x20, x10, lsl #2
    b 3b
4:  cbz w23, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl binding
    mov x20, x0
    sub w23, w23, #1
    b 4b
1:  ldp w10, w11, [x20, #4]
    b 6f
2:  mov x0, x21
    ldr w1, [x20, #12]
    bl _gr_bound
    ldr w10, [x20, #4]
    add x20, x20, #16
5:  ldp w9, w11, [x20], #8
    subs w0, w0, w9
    b.ge 5b
6:  ldr x9, [x19, #SW_ALIAS]
    strh w11, [x9, w10, uxtw #1]
9:  mov x0, x22
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr x23, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; _jig_start(SW*) -> w0 1: SW_PC holds the pieces of the jigsaw structure SW_SD at SW_CX, SW_CZ. 0: it does not stand there.
; _jig_layout(SW*, x1 cstr pool, x2 cstr target, w3 levels, x4 const i32 pos[3]) -> w0 1: SW_PC holds the SW_NPC pieces of a layout
; that hangs its first jigsaw named `target` on that block, whatever the biome (generator.rs jigsaw_pieces): jigsaw blocks
; and /place jigsaw. 0: no such pool, an empty element, or no jigsaw of that name. Between chunks only; places nothing.
.set F_BOX, 0               ; i32[6]
.set F_GR, 32               ; GR
.set F_PR, 80               ; PR
.set F_XZ, 128              ; i32 x, z of the start
.set F_TGT, 136             ; cstr of _jig_layout, or 0
FN _jig_layout
    b jig_run
FN _jig_start
    mov x2, #0
jig_run:
    ENTER 144
    mov x19, x0
    str x2, [sp, #F_TGT]
    ldr x21, [x19, #SW_SEC]
    cbnz x2, Ljr_layout
    ldr x22, [x19, #SW_SD]
    ldr x23, [x19, #SW_WG]
    bl jg_get
    mov x20, x0
    mov x0, x19
    bl _jig_sample
    mov w24, w0                     ; height
    ldp w9, w10, [x19, #SW_CX]
    lsl w9, w9, #4
    lsl w10, w10, #4
    stp w9, w10, [sp, #F_XZ]
Ljr_begin:
    ; aliases: every pool means itself
    ldr x9, [x19, #SW_ALIAS]
    ldr w10, [x21, #TH_NPOOLS]
    mov w11, #0
1:  strh w11, [x9], #2
    add w11, w11, #1
    cmp w11, w10
    b.lo 1b
    ldr w25, [x22, #SD_NALIAS]
    cbz w25, 3f
    add x0, sp, #F_GR
    ldr x1, [x23, #WG_SEED]
    mov w2, #1
    bl _gr_seed
    add x0, sp, #F_GR
    add x1, sp, #F_PR
    bl _gr_fork
    add x0, sp, #F_GR
    add x1, sp, #F_PR
    ldp w2, w4, [x19, #SW_CX]
    lsl w2, w2, #4
    mov w3, w24
    lsl w4, w4, #4
    bl _pr_at
    ldr w9, [x22, #SD_ALIAS]
    add x1, x21, x9
    add x25, x1, w25, uxtw #2
2:  mov x0, x19
    add x2, sp, #F_GR
    bl binding
    mov x1, x0
    cmp x1, x25
    b.lo 2b
3:  ; place_start
    mov x0, x19
    ldrh w1, [x22, #SD_POOL]
    bl pool_of
    mov w9, #0xffff
    cmp w0, w9
    b.eq 99f
    POOLAT 26, 0, 21
    add x0, x19, #SW_LR
    mov w1, #4
    bl _lr_bound
    mov w27, w0                     ; rotation
    ldr w1, [x26, #TPO_N]
    cbz w1, 99f
    add x0, x19, #SW_LR
    bl _lr_bound
    ldr w9, [x26, #TPO_LIST]
    add x9, x21, x9
    ldrh w28, [x9, w0, uxtw #1]     ; element
    ELAT 25, 28, 21
    ldrb w9, [x25, #EL_KIND]
    cbz w9, 99f
    ; the jigsaw the start hangs on: d8 = its x, y; w26 = its z, relative to the position
    movi d8, #0
    mov w26, #0
    ldr w9, [x22, #SD_SJIG]
    cbz w9, 6f
    mov x0, x21
    mov x1, x25
    mov x2, x20
    bl elem_jigs
    str x0, [sp, #F_BOX]
    stp w1, w2, [sp, #F_BOX+8]
    mov w2, w1
    mov x1, x0
    mov x0, x19
    add x3, x20, #JG_SRC
    bl order
    ldr x9, [sp, #F_TGT]
    cbz x9, 5f
    ldr x26, [sp, #F_BOX]           ; its name as the pack has it
    ldr w9, [sp, #F_BOX+8]
    str w9, [sp, #F_GR+4]
4:  ldr w9, [sp, #F_GR+4]
    cbz w9, 99f
    sub w9, w9, #1
    str w9, [sp, #F_GR+4]
    ldr w0, [x26, #TJ_NAME]
    add x26, x26, #32
    str w0, [x22, #SD_SJIG]
    cbz w0, 4b                      ; a feature's has no name
    bl _pack_str
    ldr x1, [sp, #F_TGT]
    bl _strcmp
    cbnz w0, 4b
5:  ldr x10, [sp, #F_BOX]
    ldp w11, w2, [sp, #F_BOX+8]
    ldr w9, [x22, #SD_SJIG]
    add x12, x20, #JG_SRC
4:  cbz w11, 99f
    sub w11, w11, #1
    ldrb w13, [x12], #1
    add x13, x10, x13, lsl #5
    ldr w14, [x13, #TJ_NAME]
    cmp w14, w9
    b.ne 4b
    ldrb w0, [x13, #TJ_X]
    ldrb w1, [x13, #TJ_X+2]
    ldrb w14, [x13, #TJ_X+1]
    and w2, w27, w2
    bl turn
    fmov s8, w0
    mov v8.s[1], w14
    mov w26, w1
6:  mov x0, x21
    mov x1, x25
    mov w2, w27
    add x3, sp, #F_BOX
    bl elem_box
    ; box at the adjusted position: d9 = x, y; w25 = z
    ldp w9, w10, [sp, #F_XZ]
    sub w25, w10, w26
    fmov s9, w9
    mov v9.s[1], w24
    sub v9.2s, v9.2s, v8.2s
    ldr d0, [sp, #F_BOX]
    ldr d1, [sp, #F_BOX+8]
    ldr d2, [sp, #F_BOX+16]
    add v0.2s, v0.2s, v9.2s
    str d0, [sp, #F_BOX]
    fmov s3, w25
    mov v3.s[1], v9.s[0]
    add v1.2s, v1.2s, v3.2s
    str d1, [sp, #F_BOX+8]
    mov v3.s[1], w25
    mov v3.s[0], v9.s[1]
    add v2.2s, v2.2s, v3.2s
    str d2, [sp, #F_BOX+16]
    ldr w9, [sp, #F_BOX]            ; middle, rounded to zero
    ldr w10, [sp, #F_BOX+12]
    add w9, w9, w10
    add w9, w9, w9, lsr #31
    asr w9, w9, #1
    ldr w10, [sp, #F_BOX+8]
    ldr w11, [sp, #F_BOX+20]
    add w10, w10, w11
    add w10, w10, w10, lsr #31
    asr w10, w10, #1
    fmov s10, w9                    ; cx, cz
    fmov s11, w10
    ldrb w11, [x22, #SD_HMAP]
    cbz w11, 7f
    mov x0, x19
    mov w1, w9
    mov w2, w10
    ldp w3, w4, [x23, #WG_DMINY]
    add w4, w4, w3
    sub w4, w4, #1
    bl _sg_column_ok
    cbz w0, 99f
    mov x0, x19
    fmov w1, s10
    fmov w2, s11
    ldrb w3, [x22, #SD_HMAP]
    bl _sg_height
    add w24, w24, w0                ; bottom
    b 8f
7:  mov w24, v9.s[1]
8:  ; the piece's ground, one above its lowest layer, comes to the bottom
    ldr w9, [sp, #F_BOX+4]
    add w9, w9, #1
    sub w9, w24, w9
    ldr w10, [sp, #F_BOX+4]
    ldr w11, [sp, #F_BOX+16]
    add w10, w10, w9
    add w11, w11, w9
    str w10, [sp, #F_BOX+4]
    str w11, [sp, #F_BOX+16]
    mov w12, v9.s[1]
    add w12, w12, w9
    mov v9.s[1], w12
    ldp w13, w14, [x22, #SD_PAD]
    ldp w15, w16, [x23, #WG_DMINY]
    add w16, w16, w15
    sub w16, w16, #1
    orr w17, w13, w14
    cbz w17, 1f
    add w17, w15, w13
    cmp w10, w17
    b.lt 99f
    sub w17, w16, w14
    cmp w11, w17
    b.gt 99f
1:  mov w9, v8.s[1]
    add w24, w24, w9                ; cy
    ldr x9, [sp, #F_TGT]
    cbnz x9, 2f
    mov x0, x19
    fmov w1, s10
    mov w2, w24
    fmov w3, s11
    bl _sg_biome_ok
    cbz w0, 99f
    ldrb w9, [x22, #SD_DEPTH]
    cbz w9, 99f
2:  ; lay_out_children: the space for all of it
    ldp w13, w14, [x22, #SD_PAD]
    ldp w15, w16, [x23, #WG_DMINY]
    add w16, w16, w15               ; max y + 1
    ldp w9, w10, [x22, #SD_DIST]
    sub w11, w24, w10               ; low
    add w12, w15, w13
    cmp w11, w12
    csel w11, w11, w12, gt
    add w12, w24, w10
    add w12, w12, #1
    sub w17, w16, w14
    cmp w12, w17
    csel w12, w12, w17, lt
    sub w12, w12, #1
    fmov w0, s10
    fmov w1, s11
    sub w2, w0, w9
    sub w3, w1, w9
    add w4, w0, w9
    add w5, w1, w9
    stp w2, w11, [x20, #JG_CONT]
    stp w3, w4, [x20, #JG_CONT+8]
    stp w12, w5, [x20, #JG_CONT+16]
    mov w9, #1
    str w9, [x20, #JG_HEAD]
    str wzr, [x20, #JG_FIRST]
    mov x0, x19
    bl _sg_piece
    ldr q0, [sp, #F_BOX]
    ldr d1, [sp, #F_BOX+16]
    str q0, [x0, #PI_BOX]
    str d1, [x0, #PI_BOX+16]
    strb w27, [x0, #PI_ROT]
    str d9, [x0, #PI_POS]
    str w25, [x0, #PI_POS+8]
    str w28, [x0, #PI_EL]
    mov w9, #1
    str w9, [x0, #PI_GLD]
    ldr w9, [x19, #SW_PEEK]
    cbnz w9, 98f                    ; it starts; nothing later can stop it
    ldrb w9, [x22, #SD_DEPTH]
    cbz w9, 98f
    mov w1, #0
    ; the waiting piece of the highest priority, the oldest among those
2:  mov x0, x19
    bl children
    ldr x9, [x19, #SW_PC]
    ldr w10, [x19, #SW_NPC]
    ldr w11, [x20, #JG_FIRST]
3:  cmp w11, w10
    b.hs 98f
    add x12, x9, x11, lsl #7
    ldr w13, [x12, #JP_WAIT]
    cbnz w13, 4f
    add w11, w11, #1
    b 3b
4:  str w11, [x20, #JG_FIRST]
    mov w1, w11
    ldr w14, [x12, #JP_PRIO]
5:  add w11, w11, #1
    cmp w11, w10
    b.hs 6f
    add x12, x12, #PI_BYTES
    ldp w15, w13, [x12, #JP_PRIO]
    ldr w13, [x12, #JP_WAIT]
    cbz w13, 5b
    cmp w15, w14
    b.le 5b
    mov w14, w15
    mov w1, w11
    b 5b
6:  add x12, x9, x1, lsl #7
    str wzr, [x12, #JP_WAIT]
    b 2b
98: mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE
Ljr_layout:                         ; a structure of its own: no aliases, no padding, no heightmap, 128 blocks each way
    mov x25, x1
    mov w26, w3
    mov x27, x4
    ldr x23, [x19, #SW_WG]
    bl _sg_untouched
    mov x0, x19
    bl jg_get
    mov x20, x0
    add x22, x20, #JG_SD
    str x22, [x19, #SW_SD]
    movi v0.16b, #0
    .irp at, 0, 32, 64, 96, 128, 160
    stp q0, q0, [x22, #\at]
    .endr
    mov w9, #128
    stp w9, w9, [x22, #SD_DIST]
    mov w9, #255
    cmp w26, #0
    csel w10, w26, wzr, gt
    cmp w10, w9
    csel w10, w10, w9, lo
    strb w10, [x22, #SD_DEPTH]
    mov w9, #1                      ; the name is found below
    str w9, [x22, #SD_SJIG]
    mov w28, #0
1:  ldr w9, [x21, #TH_NPOOLS]
    cmp w28, w9
    b.hs 99b
    POOLAT 9, 28, 21
    ldr w0, [x9, #TPO_NAME]
    bl _pack_str
    mov x1, x25
    bl _strcmp
    cbz w0, 2f
    add w28, w28, #1
    b 1b
2:  strh w28, [x22, #SD_POOL]
    ldp w9, w24, [x27]
    ldr w10, [x27, #8]
    stp w9, w10, [sp, #F_XZ]
    str wzr, [x19, #SW_NPC]
    str wzr, [x19, #SW_NJU]
    add x0, x19, #SW_LR
    ldr x1, [x23, #WG_SEED]
    asr w2, w9, #4
    asr w3, w10, #4
    bl _sg_large_seed
    b Ljr_begin

; children(SW*, w1 piece): Placer::children. Tries to hang one piece on every jigsaw of it.
.set C_BOX, 0               ; i32[6] of the source
.set C_NB, 24               ; i32[6] of the new piece
.set C_TB, 48               ; i32[6] the candidate's box around 0
.set C_JP, 72               ; i32[3] the source jigsaw
.set C_TP, 84               ; i32[3] the block in front of it
.set C_GROUND, 96           ; i32 ground level delta of the source
.set C_RIGID, 100           ; u32 projection of the source
.set C_JROT, 104            ; u32 rotation of its jigsaws
.set C_NSRC, 108
.set C_SRC, 112             ; TJ*
.set C_K, 120               ; u32 jigsaw
.set C_LOCALY, 124
.set C_STEPY, 128
.set C_FRONT, 132
.set C_TOP, 136
.set C_BH, 140              ; i32 height of the ground at the jigsaw, once asked for
.set C_BHOK, 144
.set C_FREE, 148
.set C_CAND, 152            ; u16* next candidate
.set C_CEND, 160
.set C_ROTS, 168            ; u8[4]
.set C_R, 172
.set C_TEL, 176             ; u32 element of the candidate
.set C_NT, 180
.set C_TJ, 184              ; TJ*
.set C_TROT, 192            ; u32 rotation for its jigsaws
.set C_EXP, 196
.set C_POS, 200             ; i32[3]
.set C_DY, 212
.set C_JY, 216
.set C_NEW, 220
.set C_FREE0, 224
.set C_BYTES, 240
children:
    ENTER C_BYTES
    mov x19, x0
    mov w22, w1
    ldr x20, [x19, #SW_JIG]
    ldr x21, [x19, #SW_SEC]
    ldr x9, [x19, #SW_PC]
    add x9, x9, x22, lsl #7
    ldr q0, [x9]
    ldr d1, [x9, #16]
    str q0, [sp, #C_BOX]
    str d1, [sp, #C_BOX+16]
    ldr d8, [x9, #PI_POS]           ; x, y
    ldr w23, [x9, #PI_POS+8]        ; z
    ldr w10, [x9, #PI_GLD]
    str w10, [sp, #C_GROUND]
    ldr w10, [x9, #JP_FREE]
    str w10, [sp, #C_FREE0]
    ldrb w24, [x9, #PI_ROT]
    ldr w10, [x9, #PI_EL]
    ELAT 1, 10, 21
    ldrb w10, [x1, #EL_PROJ]
    str w10, [sp, #C_RIGID]         ; 0 = rigid
    mov x0, x21
    mov x2, x20
    bl elem_jigs
    and w2, w24, w2
    str w2, [sp, #C_JROT]
    str w1, [sp, #C_NSRC]
    str x0, [sp, #C_SRC]
    mov w2, w1
    mov x1, x0
    mov x0, x19
    add x3, x20, #JG_SRC
    bl order
    mov w9, #-1
    str w9, [sp, #C_K]
Lnextjig:
    ldr w9, [sp, #C_K]
    ldr w10, [sp, #C_NSRC]
    add w9, w9, #1
    str w9, [sp, #C_K]
    cmp w9, w10
    b.hs Ldone
    add x10, x20, #JG_SRC
    ldrb w9, [x10, w9, uxtw]
    ldr x24, [sp, #C_SRC]
    add x24, x24, x9, lsl #5       ; the source jigsaw
    ldrb w0, [x24, #TJ_X]
    ldrb w1, [x24, #TJ_X+2]
    ldrb w4, [x24, #TJ_X+1]
    ldr w2, [sp, #C_JROT]
    bl turn
    fmov w9, s8
    add w0, w0, w9
    mov w9, v8.s[1]
    add w4, w4, w9
    add w1, w1, w23
    stp w0, w4, [sp, #C_JP]
    str w1, [sp, #C_JP+8]
    ldrb w9, [x24, #TJ_ROLL]
    ubfx w10, w9, #1, #3
    lsr w11, w9, #4
    ADR x12, turned
    add x12, x12, w2, uxtw #3
    ldrb w10, [x12, w10, uxtw]
    ldrb w11, [x12, w11, uxtw]
    stp w10, w11, [sp, #C_FRONT]
    ADR x12, steps
    add x12, x12, w10, uxtw #2
    ldrsb w13, [x12]
    ldrsb w14, [x12, #1]
    ldrsb w15, [x12, #2]
    str w14, [sp, #C_STEPY]
    add w0, w0, w13
    add w5, w4, w14
    add w1, w1, w15
    stp w0, w5, [sp, #C_TP]
    str w1, [sp, #C_TP+8]
    ldr w9, [sp, #C_BOX+4]
    sub w9, w4, w9
    str w9, [sp, #C_LOCALY]
    str wzr, [sp, #C_BHOK]
    ; the pool it asks for and that one's fallback
    mov x0, x19
    ldr w1, [x24, #TJ_POOL]
    bl pool_of
    mov w9, #0xffff
    cmp w0, w9
    b.eq Lnextjig
    mov w25, w0
    POOLAT 10, 0, 21
    ldr w11, [x10, #TPO_N]
    cbnz w11, 1f
    ldr w12, [x24, #TJ_POOL]
    ldr w13, [x20, #JG_EMPTY]
    cmp w12, w13
    b.ne Lnextjig
1:  ldrh w26, [x10, #TPO_FALL]
    mov x0, x19
    mov w1, w26
    bl pool_of
    mov w9, #0xffff
    cmp w0, w9
    b.eq Lnextjig
    mov w27, w0
    POOLAT 10, 0, 21
    ldr w11, [x10, #TPO_N]
    cbnz w11, 2f
    ldr w13, [x20, #JG_EMPTY]
    cmp w26, w13
    b.ne Lnextjig
2:  ; children go inside the source when they start there
    ldp w9, w10, [sp, #C_TP]
    ldr w11, [sp, #C_TP+8]
    ldp w12, w13, [sp, #C_BOX]
    ldp w14, w15, [sp, #C_BOX+8]
    ldp w16, w17, [sp, #C_BOX+16]
    add w28, w22, #1
    ldr w0, [sp, #C_FREE0]
    cmp w9, w12
    b.lt 3f
    cmp w9, w15
    b.gt 3f
    cmp w10, w13
    b.lt 3f
    cmp w10, w16
    b.gt 3f
    cmp w11, w14
    b.lt 3f
    cmp w11, w17
    b.gt 3f
    mov w0, w28
3:  str w0, [sp, #C_FREE]
    ; candidates: the pool's while there is depth left, then the fallback's
    add x2, x20, #JG_CAND
    str x2, [sp, #C_CAND]
    ldr x9, [x19, #SW_PC]
    add x9, x9, x22, lsl #7
    ldr w9, [x9, #PI_DEPTH]
    ldr x10, [x19, #SW_SD]
    ldrb w10, [x10, #SD_DEPTH]
    cmp w9, w10
    b.eq 4f
    mov x0, x19
    mov w1, w25
    bl cands
    mov x2, x0
4:  mov x0, x19
    mov w1, w27
    bl cands
    str x0, [sp, #C_CEND]
Lnextcand:
    ldr x9, [sp, #C_CAND]
    ldr x10, [sp, #C_CEND]
    cmp x9, x10
    b.hs Lnextjig
    ldrh w10, [x9], #2
    str x9, [sp, #C_CAND]
    str w10, [sp, #C_TEL]
    ELAT 25, 10, 21                 ; x25 = the candidate
    ldrb w9, [x25, #EL_KIND]
    cbz w9, Lnextjig                ; an empty one ends the search
    ; the rotations, shuffled
    MOV32 w9, 0x03020100
    str w9, [sp, #C_ROTS]
    mov w26, #4
1:  add x0, x19, #SW_LR
    mov w1, w26
    bl _lr_bound
    sub w26, w26, #1
    add x9, sp, #C_ROTS
    ldrb w10, [x9, w26, uxtw]
    ldrb w11, [x9, w0, uxtw]
    strb w11, [x9, w26, uxtw]
    strb w10, [x9, w0, uxtw]
    cmp w26, #2
    b.hs 1b
    mov w9, #-1
    str w9, [sp, #C_R]
Lnextrot:
    ldr w9, [sp, #C_R]
    add w9, w9, #1
    str w9, [sp, #C_R]
    cmp w9, #4
    b.hs Lnextcand
    add x10, sp, #C_ROTS
    ldrb w26, [x10, w9, uxtw]       ; w26 = the rotation
    mov x0, x21
    mov x1, x25
    mov x2, x20
    bl elem_jigs
    and w2, w26, w2
    str w2, [sp, #C_TROT]
    str w1, [sp, #C_NT]
    str x0, [sp, #C_TJ]
    mov w2, w1
    mov x1, x0
    mov x0, x19
    add x3, x20, #JG_TGT
    bl order
    mov x0, x21
    mov x1, x25
    mov w2, w26
    add x3, sp, #C_TB
    bl elem_box
    str wzr, [sp, #C_EXP]
    ldr x9, [x19, #SW_SD]
    ldrb w9, [x9, #SD_FLAGS]
    tbz w9, #0, Ltargets
    ldr w9, [sp, #C_TB+4]
    ldr w10, [sp, #C_TB+16]
    sub w9, w10, w9
    cmp w9, #15
    b.gt Ltargets
    ; expansion hack: room for the tallest piece that may stand inside the candidate
    mov w27, #0
    mov w28, #0
2:  ldr w9, [sp, #C_NT]
    cmp w27, w9
    b.hs 4f
    ldr x24, [sp, #C_TJ]
    add x24, x24, x27, lsl #5
    add w27, w27, #1
    ldrb w0, [x24, #TJ_X]
    ldrb w1, [x24, #TJ_X+2]
    ldrb w4, [x24, #TJ_X+1]
    ldr w2, [sp, #C_TROT]
    bl turn
    ldrb w9, [x24, #TJ_ROLL]
    ubfx w10, w9, #1, #3
    ADR x12, turned
    add x12, x12, w2, uxtw #3
    ldrb w10, [x12, w10, uxtw]
    ADR x12, steps
    add x12, x12, w10, uxtw #2
    ldrsb w13, [x12]
    ldrsb w14, [x12, #1]
    ldrsb w15, [x12, #2]
    add w0, w0, w13
    add w4, w4, w14
    add w1, w1, w15
    ldp w9, w10, [sp, #C_TB]
    ldp w11, w12, [sp, #C_TB+8]
    ldp w13, w14, [sp, #C_TB+16]
    cmp w0, w9
    b.lt 2b
    cmp w0, w12
    b.gt 2b
    cmp w4, w10
    b.lt 2b
    cmp w4, w13
    b.gt 2b
    cmp w1, w11
    b.lt 2b
    cmp w1, w14
    b.gt 2b
    mov x0, x19
    ldr w1, [x24, #TJ_POOL]
    bl pool_of
    mov w9, #0xffff
    cmp w0, w9
    b.eq 2b
    mov w24, w0
    mov w1, w0
    mov x0, x19
    bl pool_max
    cmp w0, w28
    csel w28, w0, w28, gt
    POOLAT 9, 24, 21
    ldrh w1, [x9, #TPO_FALL]
    mov x0, x19
    bl pool_of
    mov w1, w0
    mov x0, x19
    bl pool_max
    cmp w0, w28
    csel w28, w0, w28, gt
    b 2b
4:  str w28, [sp, #C_EXP]
Ltargets:
    ldr w9, [sp, #C_K]              ; the source jigsaw again
    add x10, x20, #JG_SRC
    ldrb w9, [x10, w9, uxtw]
    ldr x24, [sp, #C_SRC]
    add x24, x24, x9, lsl #5
    mov w27, #0
Lnexttarget:
    ldr w9, [sp, #C_NT]
    cmp w27, w9
    b.hs Lnextrot
    add x10, x20, #JG_TGT
    ldrb w9, [x10, w27, uxtw]
    add w27, w27, #1
    ldr x28, [sp, #C_TJ]
    add x28, x28, x9, lsl #5
    ; can_attach
    ldr w9, [x28, #TJ_NAME]
    ldr w10, [x24, #TJ_TARGET]
    cbz w9, 1f
    cmp w9, w10
    b.ne Lnexttarget
1:  ldrb w9, [x28, #TJ_ROLL]
    ubfx w10, w9, #1, #3
    lsr w11, w9, #4
    ldr w2, [sp, #C_TROT]
    ADR x12, turned
    add x12, x12, w2, uxtw #3
    ldrb w10, [x12, w10, uxtw]
    ldrb w11, [x12, w11, uxtw]
    ldp w13, w14, [sp, #C_FRONT]
    eor w10, w10, #1                ; the opposite direction
    cmp w10, w13
    b.ne Lnexttarget
    ldrb w9, [x24, #TJ_ROLL]
    tbnz w9, #0, 2f
    cmp w11, w14
    b.ne Lnexttarget
2:  ldrb w0, [x28, #TJ_X]
    ldrb w1, [x28, #TJ_X+2]
    ldrb w28, [x28, #TJ_X+1]        ; w28 = its local y
    bl turn
    ldp w9, w10, [sp, #C_TP]
    ldr w11, [sp, #C_TP+8]
    sub w9, w9, w0                  ; raw position
    sub w10, w10, w28
    sub w11, w11, w1
    stp w9, w10, [sp, #C_POS]
    str w11, [sp, #C_POS+8]
    ldr w12, [sp, #C_LOCALY]
    ldr w13, [sp, #C_STEPY]
    sub w12, w12, w28
    add w12, w12, w13
    str w12, [sp, #C_DY]
    ldrb w14, [x25, #EL_PROJ]
    ldr w15, [sp, #C_RIGID]
    orr w14, w14, w15
    cbnz w14, 3f
    ldr w0, [sp, #C_BOX+4]
    add w0, w0, w12
    b 4f
3:  bl ground
    sub w0, w0, w28
4:  ; w0 = the lowest layer it shall get. The raw box' is C_TB + raw position
    ldp w9, w10, [sp, #C_POS]
    ldr w11, [sp, #C_POS+8]
    ldr w12, [sp, #C_TB+4]
    add w12, w12, w10               ; raw y
    sub w12, w0, w12                ; offset
    add w10, w10, w12
    str w10, [sp, #C_POS+4]
    ldp w13, w14, [sp, #C_TB]
    ldp w15, w16, [sp, #C_TB+8]
    ldp w17, w0, [sp, #C_TB+16]
    add w13, w13, w9
    add w14, w14, w10
    add w15, w15, w11
    add w16, w16, w9
    add w17, w17, w10
    add w0, w0, w11
    ldr w1, [sp, #C_EXP]
    cmp w1, #0
    b.le 5f
    add w1, w1, #1
    sub w2, w17, w14
    cmp w1, w2
    csel w1, w1, w2, gt
    add w1, w1, w14
    cmp w17, w1
    csel w17, w17, w1, gt
5:  stp w13, w14, [sp, #C_NB]
    stp w15, w16, [sp, #C_NB+8]
    stp w17, w0, [sp, #C_NB+16]
    ldr x0, [x19, #SW_PC]
    mov x1, x20
    ldr w2, [sp, #C_FREE]
    add x3, sp, #C_NB
    bl fits
    cbz w0, Lnexttarget
    ; it stands. The height of the junction
    ldr w9, [sp, #C_RIGID]
    cbnz w9, 6f
    ldr w0, [sp, #C_JP+4]           ; source y + local y
    b 8f
6:  ldrb w9, [x25, #EL_PROJ]
    cbnz w9, 7f
    ldr w0, [sp, #C_NB+4]
    add w0, w0, w28
    b 8f
7:  bl ground
    ldr w9, [sp, #C_DY]
    add w9, w9, w9, lsr #31
    add w0, w0, w9, asr #1
8:  str w0, [sp, #C_JY]
    ldr w9, [sp, #C_LOCALY]
    ldr w10, [sp, #C_GROUND]
    sub w3, w0, w9
    add w3, w3, w10
    mov x0, x19
    mov w1, w22
    ldr w2, [sp, #C_TP]
    ldr w4, [sp, #C_TP+8]
    ldr w5, [sp, #C_DY]
    ldrb w6, [x25, #EL_PROJ]
    bl _sg_junction
    ldr w9, [x19, #SW_NPC]
    str w9, [sp, #C_NEW]
    mov x0, x19
    bl _sg_piece
    ldr q0, [sp, #C_NB]
    ldr d1, [sp, #C_NB+16]
    str q0, [x0, #PI_BOX]
    str d1, [x0, #PI_BOX+16]
    strb w26, [x0, #PI_ROT]
    ldr d0, [sp, #C_POS]
    ldr w9, [sp, #C_POS+8]
    str d0, [x0, #PI_POS]
    str w9, [x0, #PI_POS+8]
    ldr w9, [sp, #C_TEL]
    str w9, [x0, #PI_EL]
    ldrb w9, [x25, #EL_PROJ]        ; its ground
    mov w5, #1
    cbnz w9, 9f
    ldr w9, [sp, #C_GROUND]
    ldr w10, [sp, #C_DY]
    sub w5, w9, w10
9:  str w5, [x0, #PI_GLD]
    ldr w9, [x24, #TJ_PLACE]
    str w9, [x0, #JP_PRIO]
    ; into the list of its free
    ldr w9, [sp, #C_FREE]
    str w9, [x0, #JP_FREE]
    ldr w11, [sp, #C_NEW]
    add w11, w11, #1
    ldr x12, [x19, #SW_PC]
    add x13, x20, #JG_HEAD
    cbz w9, 1f
    add x13, x12, x9, lsl #7
    sub x13, x13, #PI_BYTES - JP_HEAD
1:  ldr w14, [x13]
    str w14, [x0, #JP_NEXT]
    str w11, [x13]
    add x12, x12, x22, lsl #7
    ldr w9, [x12, #PI_DEPTH]
    add w10, w9, #1
    str w10, [x0, #PI_DEPTH]
    ldr x11, [x19, #SW_SD]
    ldrb w11, [x11, #SD_DEPTH]
    cmp w9, w11
    cset w9, lt
    str w9, [x0, #JP_WAIT]
    ldr w3, [sp, #C_JY]
    sub w3, w3, w28
    add w3, w3, w5
    mov x0, x19
    ldr w1, [sp, #C_NEW]
    ldr w2, [sp, #C_JP]
    ldr w4, [sp, #C_JP+8]
    ldr w5, [sp, #C_DY]
    neg w5, w5
    ldr w6, [sp, #C_RIGID]
    bl _sg_junction
    b Lnextjig
Ldone:
    LEAVE

; the first free height at the source jigsaw -> w0. Called inside children, with its frame at sp.
ground:
    ldp w0, w9, [sp, #C_BH]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x0, x19
    ldr w1, [sp, #16+C_JP]
    ldr w2, [sp, #16+C_JP+8]
    mov w3, #1
    bl _sg_height
    mov w9, #1
    stp w0, w9, [sp, #16+C_BH]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- placing

; _jig_place(SW*, PI*): PoolElementStructurePiece.postProcess. SW_DW, SW_BOX and SW_PREF are set.
; _jig_put(SW*, x1 DW*, w2 piece of _jig_layout, x3 const i32 pos[3] given there, x4 const i32 box[6] it may write in, w5 1 jigsaw blocks
; stay) -> w0 1, 0 when it stopped early. Draws from DW_RND; for a DW with its chunks (_dc_begin), as _sg_place.
FN _jig_put
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x1, [x0, #SW_DW]
    ldr d0, [x3]
    ldr w9, [x3, #8]
    str d0, [x0, #SW_PREF]
    str w9, [x0, #SW_PREF+8]
    ldr q0, [x4]
    ldr d1, [x4, #16]
    str q0, [x0, #SW_BOX]
    str d1, [x0, #SW_BOX+16]
    cmp w5, #0
    mov w9, #1
    cinc w9, w9, ne
    str w9, [x0, #SW_LIVE]
    ldr x9, [x0, #SW_PC]
    ubfiz x2, x2, #7, #32
    add x9, x9, x2
    str x9, [x0, #SW_LIVE+8]
    mov x2, x0
    mov x0, x1
    ADR x1, jig_put1
    bl _dc_guard
    ldp x29, x30, [sp], #16
    ret
jig_put1:
    mov x0, x1
    ldr x1, [x0, #SW_LIVE+8]
    b _jig_place
FN _jig_place
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x22, [x19, #SW_SEC]
    ldr w9, [x20, #PI_EL]
    ELAT 1, 9, 22
    bl place_elem
    LEAVE

; place_elem(x1 EL*) -> w0 0 when a list must stop. x19 = SW, x20 = PI, x22 = section
.set F_TP, 0
.set F_OPS, TP_BYTES
.set F_BYTES, F_OPS + 8*OP_BYTES
place_elem:
    ENTER F_BYTES
    mov x21, x1
    ldrb w9, [x21, #EL_KIND]
    cmp w9, #2
    b.eq Lpfeature
    b.hi Lplist
    cbz w9, Lptrue
    ; single
    mov x23, sp                     ; TP
    movi v0.16b, #0
    stp q0, q0, [x23]
    stp q0, q0, [x23, #32]
    stp q0, q0, [x23, #64]
    ldr d0, [x20, #PI_POS]
    ldr w9, [x20, #PI_POS+8]
    str d0, [x23, #TP_POS]
    str w9, [x23, #TP_POS+8]
    ldr d0, [x19, #SW_PREF]
    ldr w9, [x19, #SW_PREF+8]
    str d0, [x23, #TP_REF]
    str w9, [x23, #TP_REF+8]
    ldr q0, [x19, #SW_BOX]
    ldr d1, [x19, #SW_BOX+16]
    stur q0, [x23, #TP_BOX]
    stur d1, [x23, #TP_BOX+16]
    ldrb w9, [x20, #PI_ROT]
    strb w9, [x23, #TP_ROT]
    mov w9, #18
    str w9, [x23, #TP_UPD]
    ldr x9, [x19, #SW_DW]
    add x9, x9, #DW_RND
    str x9, [x23, #TP_LOOT]
    ; the list of the element, for its TPF_WHOLE and its operations
    ldrh w9, [x21, #EL_PROCS]
    ldr w10, [x22, #TH_LISTS]
    add x10, x22, x10
    add x1, x10, x9, lsl #4
    mov x0, x23
    bl _tpl_use
    ldrb w9, [x23, #TP_FLAGS]
    mov w10, #TPF_BOX | TPF_KNOWN
    orr w9, w9, w10
    orr w9, w9, #TPF_FINAL
    ldrb w10, [x21, #EL_LIQUID]
    cbnz w10, 1f
    mov w10, #1
    ldr w11, [x19, #SW_LIVE]
    cbnz w11, 1f
    ldr x11, [x19, #SW_SR]          ; as the structure says
    ldr w11, [x11, #SR_SD]
    ldr x12, [x19, #SW_SG]
    ldr x12, [x12, #SG_SD]
    mov w13, #SD_BYTES
    umaddl x11, w11, w13, x12
    ldrb w11, [x11, #SD_FLAGS]
    tst w11, #SDF_DRY
    cinc w10, w10, ne
1:  cmp w10, #1
    b.ne 2f
    orr w9, w9, #TPF_WET
2:  strb w9, [x23, #TP_FLAGS]
    ; operations: [ignore structure_block], jigsaw, the list, [gravity], [ignore structure_block and air]
    add x24, x23, #F_OPS
    ldrb w25, [x21, #EL_LEGACY]
    cbnz w25, 3f
    mov w9, #OP_IGNORE
    mov w10, #1
    stp w9, w10, [x24], #OP_BYTES
3:  ldr w9, [x19, #SW_LIVE]
    cmp w9, #2
    b.eq 8f
    mov w9, #OP_JIGSAW
    stp w9, wzr, [x24], #OP_BYTES
8:
    ldr x9, [x23, #TP_OPS]
    ldr w10, [x23, #TP_NOPS]
    cmp w10, #4
    b.hi Lbad
4:  cbz w10, 5f
    ldr q0, [x9], #OP_BYTES
    str q0, [x24], #OP_BYTES
    sub w10, w10, #1
    b 4b
5:  ldrb w9, [x21, #EL_PROJ]
    cbz w9, 6f
    mov w9, #OP_GRAVITY
    mov w10, #PH_SURFACE_WG
    stp w9, w10, [x24]
    mov w9, #-1
    str w9, [x24, #8]
    add x24, x24, #OP_BYTES
6:  cbz w25, 7f
    mov w9, #OP_IGNORE
    mov w10, #3
    stp w9, w10, [x24], #OP_BYTES
7:  add x9, x23, #F_OPS
    str x9, [x23, #TP_OPS]
    sub x9, x24, x9
    lsr x9, x9, #4
    str w9, [x23, #TP_NOPS]
    ldr x0, [x19, #SW_DW]
    ldrh w9, [x21, #EL_TPL]
    ldr w10, [x22, #TH_TPL]
    add x10, x22, x10
    add x1, x10, x9, lsl #6
    mov x2, x23
    bl _tpl_place
    LEAVE
Lptrue:
    mov w0, #1
    LEAVE
Lplist:
    ldp w9, w24, [x21, #EL_SUB]
    ELAT 23, 9, 22
1:  cbz w24, Lptrue
    mov x1, x23
    bl place_elem
    cbz w0, Lpend
    add x23, x23, #EL_BYTES
    sub w24, w24, #1
    b 1b
Lpfeature:
    ; placed features are compiled when a piece first needs one
    ldr x23, [x19, #SW_SG]
    ldr w9, [x22, #TH_ELEM]
    add x9, x22, x9
    sub x24, x21, x9
    lsr x24, x24, #5                ; number of the element
    add x0, x23, #SG_LOCK
    bl _pthread_mutex_lock
    ldr x9, [x23, #SG_FEAT]
    ldr x25, [x9, x24, lsl #3]
    cbnz x25, 2f
    ldr w0, [x21, #EL_FEAT]
    bl _pack_str
    mov x1, x0
    ldr x0, [x19, #SW_DW]
    ldr x0, [x0, #DW_DD]
    bl _fc_find_placed
    cmp x0, #0
    csinc x25, x0, xzr, ne
    ldr x9, [x23, #SG_FEAT]
    str x25, [x9, x24, lsl #3]
2:  add x0, x23, #SG_LOCK
    bl _pthread_mutex_unlock
    mov w0, #0
    cmp x25, #1
    b.eq Lpend
    ldr x0, [x19, #SW_DW]
    add x1, x0, #DW_RND
    mov x2, x25
    ldp w3, w4, [x20, #PI_POS]
    ldr w5, [x20, #PI_POS+8]
    bl _fe_place
Lpend:
    LEAVE

; _jig_save(const PI*, x1 const SR*, x2 NW*, x3 const SG*): the fields of a pool piece into the compound that is open.
; Horizon: jigsaw.rs, PlacedPiece::save
.macro TAGI src, name
    ldrsw x2, \src
    mov x0, x21
    CSTR x1, "\name"
    bl _nbtw_int
.endm
FN _jig_save
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr x23, [x22, #SG_SEC]
    CSTR x1, "id"
    CSTR x2, "minecraft:jigsaw"
    mov x0, x21
    bl _nbtw_string
    mov x0, x21
    CSTR x1, "BB"
    add x2, x19, #PI_BOX
    mov w3, #6
    bl _nbtw_ints
    mov x0, x21
    CSTR x1, "O"
    mov x2, #-1
    bl _nbtw_int
    mov x0, x21
    CSTR x1, "GD"
    mov x2, #0
    bl _nbtw_int
    TAGI "[x19, #PI_POS]", "PosX"
    TAGI "[x19, #PI_POS+4]", "PosY"
    TAGI "[x19, #PI_POS+8]", "PosZ"
    TAGI "[x19, #PI_GLD]", "ground_level_delta"
    ; the element as the pack holds it
    mov x0, x21
    CSTR x1, "pool_element"
    bl _nbtw_begin
    ldr w9, [x19, #PI_EL]
    ELAT 24, 9, 23
    ldp w9, w2, [x24, #EL_SAVE]
    add x1, x23, x9
    mov x0, x21
    bl _nbtw_raw
    ldrb w9, [x19, #PI_ROT]
    CSTR x2, "NONE"
    cbz w9, 1f
    CSTR x2, "CLOCKWISE_90"
    cmp w9, #2
    b.lo 1f
    CSTR x2, "CLOCKWISE_180"
    b.eq 1f
    CSTR x2, "COUNTERCLOCKWISE_90"
1:  mov x0, x21
    CSTR x1, "rotation"
    bl _nbtw_string
    ; junctions
    ldr x24, [x20, #SR_JU]
    mov w25, #JU_BYTES
    mov w3, #0
    ldr w9, [x19, #PI_JHEAD]
2:  cbz w9, 3f
    add w3, w3, #1
    sub w9, w9, #1
    umaddl x10, w9, w25, x24
    ldr w9, [x10, #JU_NEXT]
    b 2b
3:  mov x0, x21
    CSTR x1, "junctions"
    cmp w3, #0
    mov w2, #10
    csel w2, w2, wzr, ne            ; an empty list has no type
    bl _nbtw_list
    ldr w9, [x19, #PI_JHEAD]
4:  cbz w9, 5f
    sub w9, w9, #1
    umaddl x26, w9, w25, x24
    TAGI "[x26, #JU_X]", "source_x"
    TAGI "[x26, #JU_Y]", "source_ground_y"
    TAGI "[x26, #JU_Z]", "source_z"
    TAGI "[x26, #JU_DELTA]", "delta_y"
    ldr w9, [x26, #JU_PROJ]
    CSTR x2, "rigid"
    CSTR x10, "terrain_matching"
    cmp w9, #0
    csel x2, x2, x10, eq
    mov x0, x21
    CSTR x1, "dest_proj"
    bl _nbtw_string
    mov x0, x21
    bl _nbtw_end
    ldr w9, [x26, #JU_NEXT]
    b 4b
5:  ldr w9, [x20, #SR_SD]
    ldr x10, [x22, #SG_SD]
    mov w11, #SD_BYTES
    umaddl x9, w9, w11, x10
    ldrb w9, [x9, #SD_FLAGS]
    tst w9, #SDF_DRY
    b.eq 9f
    mov x0, x21
    CSTR x1, "liquid_settings"
    CSTR x2, "ignore_waterlogging"
    bl _nbtw_string
9:  LEAVE
