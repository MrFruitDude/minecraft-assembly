; Block placement and survival, and the core every block behaviour file shares: names resolved once, state
; properties, class dispatch. Ported from reference/horizon crates/horizon-world/src/level/{states,data,query,
; survive,place,interact,buckets,bonemeal}.rs. Notes, tables and the list of what is missing: docs/PARITY-blocks.md.
; Main thread only. Every function named _bx_* is private to blockplace, blocktick, fluidtick and redstone and
; needs x28 = _bx.
.include "blk.inc"
.include "ge.inc"
.include "sculkweak.inc"

.zerofill __DATA,__bss,_bx,BX_SIZE,4
.globl _bx
.set MAXLIST, 128
.set MAXSHAPE, 2048
.set MAXI, 4096                 ; items
.zerofill __DATA,__bss,bp_ptab,MAXB*NK*4,4
.zerofill __DATA,__bss,bp_i2c,MAXLIST*32,4
.zerofill __DATA,__bss,bp_c2i,MAXLIST*32,4
.zerofill __DATA,__bss,bp_lists,MAXLIST*8,4        ; {u32 val0, u32 n}
.zerofill __DATA,__bss,bp_bcls,MAXB*2,4
.zerofill __DATA,__bss,bp_isa,MAXCLS*ISAW,4
.zerofill __DATA,__bss,bp_rcls,NC*4,4              ; class index by C_, -1 unknown
.zerofill __DATA,__bss,bp_ht,NM*MAXCLS*8,4
.zerofill __DATA,__bss,bp_shf,MAXSHAPE*4,4
.zerofill __DATA,__bss,bp_tags,NT*TAGW,4
.zerofill __DATA,__bss,bp_keyoff,NK*4,4            ; string offset of each property name
.set MAXUPD, 1000000
.zerofill __DATA,__bss,bp_stk,MAXUPD*48,4          ; touched only as deep as updates nest
.zerofill __DATA,__bss,bp_add,MAXUPD*48,4
.zerofill __DATA,__bss,_blk_fx,NFX*8,3
.globl _blk_fx
.globl _bx_client
.zerofill __DATA,__bss,_bx_client,4,2    ; 1 during _blk_client_event and _blk_client_pistons (redstone.s)
; nothing of this for a server's client
.macro NOTCLIENT
    adrp x16, _bx_client@PAGE
    ldr w16, [x16, _bx_client@PAGEOFF]
    cbz w16, 98f
    mov w0, #0
    ret
98:
.endm
.zerofill __DATA,__bss,_blk_snd,NSND*2,3           ; u16 sound event ids by SND_
.globl _blk_snd

.section __TEXT,__const
bp_delta: .quad -1, 1, -(1<<12), 1<<12, -(1<<38), 1<<38
bp_cw:    .byte 0, 1, 5, 4, 2, 3, 0, 0
bp_ccw:   .byte 0, 1, 4, 5, 3, 2, 0, 0
bp_f2d:   .byte DS, DW, DN, DE, 0, 0, 0, 0
bp_t2d:   .byte -1, -1, 2, 0, 1, 3, 0, 0
bp_dirs:  .asciz "down"
          .asciz "up"
          .asciz "north"
          .asciz "south"
          .asciz "west"
          .asciz "east"
bp_cnames: BLK_CLASSES SLIST
bp_knames: BLK_KEYS SLIST
bp_nnames: BLK_NAMED SLIST
bp_tnames: BLK_TAGS SLIST
bp_fnames: BLK_FTAGS SLIST
bp_snames: BLK_SOUNDS SNDS
bp_mc:    .asciz "minecraft:%s"
.text
EXITS

; bp_next(x0 cstr) -> x0 the string after it. Leaf, x1.
bp_next:
    ldrb w1, [x0], #1
    cbnz w1, bp_next
    ret

; bp_name(x0 short name) -> x0 "minecraft:<name>" in a static buffer
bp_name:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #-16]!
    ADR x0, bp_buf
    mov x1, #128
    ADR x2, bp_mc
    bl _snprintf
    add sp, sp, #16
    ADR x0, bp_buf
    ldp x29, x30, [sp], #32
    ret
.zerofill __DATA,__bss,bp_buf,128,3

; _blk_init() -> 0, or -1 when the pack has no blocks or no behaviour section. Call once after _pack_open.
FN _blk_init
    ENTER 32
    ADR x28, _bx
    str wzr, [x28, #BX_READY]
    ADR x0, bp_delta
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [x28, #BX_DELTA]
    str q2, [x28, #BX_DELTA+32]
    ADR x0, bp_cw
    ldp q0, q1, [x0]
    stp q0, q1, [x28, #BX_CW]
.macro TBL off, sym
    ADR x0, \sym
    str x0, [x28, #\off]
.endm
    TBL BX_PTAB, bp_ptab
    TBL BX_I2C, bp_i2c
    TBL BX_C2I, bp_c2i
    TBL BX_BCLS, bp_bcls
    TBL BX_ISA, bp_isa
    TBL BX_SHF, bp_shf
    TBL BX_TAGB, bp_tags
    TBL BX_STK, bp_stk
    TBL BX_ADD, bp_add
    ; pack sections
.macro PSEC sec, off
    mov w0, #\sec
    add x1, sp, #16
    bl _pack_sec
    cbz x0, Lbad
    str x0, [x28, #\off]
.endm
    PSEC SEC_STATES, BX_ST
    ldr x1, [sp, #16]
    mov x2, #ST_SIZE
    udiv x1, x1, x2
    str w1, [x28, #BX_NST]
    PSEC SEC_BLOCKS, BX_BK
    ldr x1, [sp, #16]
    lsr x1, x1, #6
    cmp x1, #MAXB
    b.hi Lbad
    str w1, [x28, #BX_NB]
    PSEC SEC_SHAPES, BX_SH
    ldr x1, [sp, #16]
    lsr x26, x1, #3             ; shapes
    cmp x26, #MAXSHAPE
    b.hi Lbad
    PSEC SEC_BOXES, BX_BOX
    ; behaviour section: header {magic, 0, classes, blocks, signals, items, strings as offset and count}
    mov w0, #28
    mov x1, #0
    bl _pack_sec
    cbnz x0, 1f
    ADR x0, _blk_behave         ; a test may point this at build/t_blocks/behave.bin
    ldr x0, [x0]
    cbz x0, Lbad
1:  mov x19, x0
    ldr w1, [x19]
    MOV32 w2, 0x31484542
    cmp w1, w2
    b.ne Lbad
    ldp w1, w20, [x19, #8]      ; classes
    cmp w20, #MAXCLS
    b.hi Lbad
    add x1, x19, x1
    str x1, [x28, #BX_PAR]
    ldp w1, w2, [x19, #16]
    ldr w3, [x28, #BX_NB]
    cmp w2, w3
    b.ne Lbad
    add x1, x19, x1
    str x1, [x28, #BX_BEH]
    ldr w1, [x19, #24]
    add x1, x19, x1
    str x1, [x28, #BX_SIG]
    ldp w1, w2, [x19, #32]
    str w2, [x28, #BX_NI]
    add x1, x19, x1
    str x1, [x28, #BX_ITB]
    ldr w1, [x19, #40]
    add x1, x19, x1
    str x1, [x28, #BX_BSTR]

    ; class of every block
    ldr x9, [x28, #BX_BEH]
    ldr x10, [x28, #BX_BCLS]
    ldr w11, [x28, #BX_NB]
2:  ldrh w12, [x9], #BH_SIZE
    strh w12, [x10], #2
    subs w11, w11, #1
    b.ne 2b

    ; C_ number -> class index, by name with "Block" cut off (but "Block" itself stays)
    ADR x21, bp_cnames
    mov w22, #0
3:  mov w23, #0
4:  ldr x9, [x28, #BX_PAR]
    add x9, x9, w23, uxtw #3
    ldr w10, [x9]
    ldr x9, [x28, #BX_BSTR]
    add x24, x9, x10
    mov x0, x24
    bl _strlen
    mov x25, x0
    sub x2, x25, #5             ; length without the suffix
    cbz x2, 5f                  ; "Block"
    b 6f
5:  mov x2, #5
6:  mov x25, x2
    mov x0, x21
    mov x1, x24
    bl _strncmp
    cbnz w0, 7f
    ldrb w9, [x21, x25]
    cbz w9, 8f
7:  add w23, w23, #1
    cmp w23, w20
    b.lo 4b
    mov w23, #-1
8:  ADR x9, bp_rcls
    str w23, [x9, w22, uxtw #2]
    mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NC
    b.lo 3b

    ; instanceof bits: each class index gets the C_ bits of itself and its parents
    mov w22, #0
10: ADR x9, bp_rcls
    ldr w10, [x9, w22, uxtw #2] ; class index of this C_
    cmn w10, #1
    b.eq 13f
    lsr w11, w22, #3
    and w12, w22, #7
    mov w13, #1
    lsl w13, w13, w12           ; its bit
    ldr x14, [x28, #BX_PAR]
    ldr x15, [x28, #BX_ISA]
    mov w16, #0                 ; every class that has it as an ancestor
11: mov w17, w16
12: cmp w17, w10
    b.eq 14f
    add x9, x14, w17, uxtw #3
    ldr w17, [x9, #4]
    tbz w17, #31, 12b
    b 15f
14: mov w9, #ISAW
    umaddl x9, w16, w9, x15
    ldrb w17, [x9, x11]
    orr w17, w17, w13
    strb w17, [x9, x11]
15: add w16, w16, #1
    cmp w16, w20
    b.lo 11b
13: add w22, w22, #1
    cmp w22, #NC
    b.lo 10b

    ; handler tables: zero, defaults on the root class, registrations, then inheritance
    ADR x9, bp_ht
    mov w10, #0
16: mov w11, #MAXCLS*8
    umaddl x12, w10, w11, x9
    add x13, x28, #BX_HT
    str x12, [x13, w10, uxtw #3]
    add w10, w10, #1
    cmp w10, #NM
    b.lo 16b
    ADR x0, bp_ht
    mov w1, #0
    MOV32 x2, NM*MAXCLS*8
    bl _memset
    ADR x9, bp_rcls
    ldr w10, [x9, #4*C_Block]
    ADR x11, bp_none
    mov w12, #0
17: add x13, x28, #BX_HT
    ldr x13, [x13, w12, uxtw #3]
    str x11, [x13, w10, uxtw #3]
    add w12, w12, #1
    cmp w12, #NM
    b.lo 17b
    ADR x11, section$start$__DATA$__blkreg
    ADR x12, section$end$__DATA$__blkreg
18: cmp x11, x12
    b.hs 20f
    ldr x13, [x11], #8          ; function
    ldp w14, w15, [x11], #8     ; method, C_
    ldr w15, [x9, w15, uxtw #2]
    tbnz w15, #31, 18b          ; a class this version does not have
    add x16, x28, #BX_HT
    ldr x16, [x16, w14, uxtw #3]
    str x13, [x16, w15, uxtw #3]
    b 18b
20: mov w10, #0                 ; method
21: add x16, x28, #BX_HT
    ldr x11, [x16, w10, uxtw #3]
    mov w12, #0
22: mov w13, w12
    ldr x14, [x28, #BX_PAR]
23: ldr x15, [x11, w13, uxtw #3]
    cbnz x15, 24f
    add x16, x14, w13, uxtw #3
    ldr w13, [x16, #4]
    tbz w13, #31, 23b
    ADR x15, bp_none
24: str x15, [x11, w12, uxtw #3]
    add w12, w12, #1
    cmp w12, w20
    b.lo 22b
    add w10, w10, #1
    cmp w10, #NM
    b.lo 21b

    bl bp_props
    cbnz w0, Lbad
    bl bp_shapes

    ; named blocks
    ADR x21, bp_nnames
    mov w22, #0
    mov w23, #0                 ; missing
30: mov x0, x21
    bl bp_name
    bl _blk_find
    cmn w0, #1
    csel w0, wzr, w0, eq
    cinc w23, w23, eq
    add x9, x28, #BX_NBL
    strh w0, [x9, w22, uxtw #1]
    mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NN
    b.lo 30b
    ADR x9, _blk_missing
    str w23, [x9]
    DEFN w0, air
    str w0, [x28, #BX_AIRST]

    ; block tags as bit sets
    ADR x0, bp_tags
    mov w1, #0
    MOV32 x2, NT*TAGW
    bl _memset
    ADR x21, bp_tnames
    mov w22, #0
31: mov x0, x21
    bl bp_name
    mov x1, x0
    ldr x2, [x28, #BX_TAGB]
    mov w3, #TAGW
    umaddl x2, w22, w3, x2
    bl bp_tagset
    mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NT
    b.lo 31b

    ; fluid tags as masks of still and flowing water and lava
    ADR x21, bp_fnames
    mov w22, #0
32: mov x0, x21
    bl bp_name
    mov x1, x0
    mov w0, #3
    bl _tag_find
    mov w23, w0
    mov w24, #0                 ; mask
    mov w25, #0
33: ADR x1, bp_fluids
    ldr x1, [x1, w25, uxtw #3]
    CSTR x0, "minecraft:fluid"
    bl _reg_find
    mov w1, w0
    mov w0, w23
    bl _tag_has
    lsl w0, w0, w25
    orr w24, w24, w0
    add w25, w25, #1
    cmp w25, #4
    b.lo 33b
    add x9, x28, #BX_FTM
    strb w24, [x9, w22, uxtw]
    mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NFT
    b.lo 32b

    ; sounds
    ADR x21, bp_snames
    mov w22, #0
34: mov x0, x21
    bl bp_name
    bl _snd_find
    ADR x9, _blk_snd
    strh w0, [x9, w22, uxtw #1]
    cmn w0, #1
    b.ne 35f
    ADR x9, _blk_missing
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
35: mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NSND
    b.lo 34b

    bl _jm_init
    bl _bx_init_redstone
    bl _bx_init_tick
    bl bp_init_place
    bl bp_init_use
    tbnz w0, #31, Lbad
    str xzr, [x28, #BX_GEN]
    ; the pairs of _bx_growpair, so that nothing writes there later: world generation asks from several threads
    ldr w20, [x28, #BX_NB]
20: cbz w20, 22f
    sub w20, w20, #1
    DEFB w21, w20
    BNISA w21, GrowingPlant, 20b
    mov w0, w21
    bl _bx_growpair
    b 20b
22: mov w0, #1
    str w0, [x28, #BX_READY]
    str wzr, [x28, #BX_CNT]
    str wzr, [x28, #BX_NSTK]
    str wzr, [x28, #BX_NADD]
    str w0, [x28, #BX_WIRESIG]
    mov w0, #0
    LEAVE
Lbad:
    mov w0, #-1
    LEAVE
.data
.p2align 3
.globl _blk_behave
_blk_behave: .quad 0            ; section 28 from elsewhere when the pack has none (tests)
bp_fluids: .quad bp_f0, bp_f1, bp_f2, bp_f3
.globl _blk_missing
_blk_missing: .long 0           ; names of blk.inc the pack does not know
bp_f0: .asciz "minecraft:water"
bp_f1: .asciz "minecraft:water"          ; 26.4 has no flowing fluids of their own in the registry
bp_f2: .asciz "minecraft:lava"
bp_f3: .asciz "minecraft:lava"
.text

; the handler of a method no class implements
bp_none:
    mov w0, #0
    ret
ON bp_keepstate, SHAPE, Block
    mov w0, w1
    ret
ON bp_true, SURVIVE, Block
    mov w0, #1
    ret
ON bp_default, PLACE, Block
    mov w0, w1
    ret

; bp_tagset(x1 name, x2 bit set): sets the bits of a block tag's members; nothing for an unknown tag
bp_tagset:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x2
    mov w0, #0
    bl _tag_find
    tbnz w0, #31, 9f
    mov w20, w0
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    add x20, x0, x20, lsl #4
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    ldp w9, w10, [x20, #TG_FIRST]
    add x9, x0, x9, lsl #2
1:  cbz w10, 9f
    ldr w11, [x9], #4
    lsr w12, w11, #3
    and w11, w11, #7
    mov w13, #1
    lsl w13, w13, w11
    ldrb w14, [x19, x12]
    orr w14, w14, w13
    strb w14, [x19, x12]
    sub w10, w10, #1
    b 1b
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; bp_dirof(x0 cstr) -> w0 direction or -1
bp_dirof:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    ADR x20, bp_dirs
    mov w21, #0
1:  mov x0, x19
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    mov x0, x20
    bl bp_next
    mov x20, x0
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w21, #-1
2:  mov w0, w21
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; bp_props() -> 0: builds the property tables. x28 = _bx
bp_props:
    ENTER 16
    ADR x28, _bx
    ADR x0, bp_c2i
    mov w1, #0xff
    mov x2, #MAXLIST*32
    bl _memset
    ADR x0, bp_ptab
    mov w1, #0
    MOV32 x2, MAXB*NK*4
    bl _memset
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    mov x19, x0
    ldr x20, [sp]
    lsr x20, x20, #4            ; property records
    ; string offset of every K_ name (the pack interns strings, so offsets compare)
    ADR x21, bp_knames
    mov w22, #0
1:  mov w23, #0
2:  add x9, x19, x23, lsl #4
    ldr w0, [x9, #PR_NAME]
    mov w24, w0
    bl _pack_str
    mov x1, x21
    bl _strcmp
    cbz w0, 3f
    add w23, w23, #1
    cmp w23, w20
    b.lo 2b
    mov w24, #-1
3:  ADR x9, bp_keyoff
    str w24, [x9, w22, uxtw #2]
    mov x0, x21
    bl bp_next
    mov x21, x0
    add w22, w22, #1
    cmp w22, #NK
    b.lo 1b
    ; every property of every block
    mov w21, #0                 ; block
    mov w27, #0                 ; lists so far
4:  ldr x9, [x28, #BX_BK]
    add x22, x9, x21, lsl #6
    ldr w23, [x22, #BK_PROP0]
    ldrh w24, [x22, #BK_NPROPS]
5:  cbz w24, 12f
    add x25, x19, x23, lsl #4   ; PR
    ldr w9, [x25, #PR_NAME]
    ADR x10, bp_keyoff
    mov w26, #0
6:  ldr w11, [x10, w26, uxtw #2]
    cmp w11, w9
    b.eq 7f
    add w26, w26, #1
    cmp w26, #NK
    b.lo 6b
    b 11f
    ; its value list: known already?
7:  ldr w9, [x25, #PR_VAL0]
    ldrh w10, [x25, #PR_NVALS]
    ADR x11, bp_lists
    mov w12, #0
8:  cmp w12, w27
    b.hs 9f
    ldp w13, w14, [x11], #8
    cmp w13, w9
    ccmp w14, w10, #0, eq
    b.eq 10f
    add w12, w12, #1
    b 8b
9:  cmp w27, #MAXLIST
    b.hs 13f
    cmp w10, #32
    b.hi 13f
    stp w9, w10, [x11]
    mov w0, w27
    mov w1, w9
    mov w2, w10
    bl bp_list
    mov w12, w27
    add w27, w27, #1
10: mov w9, #NK
    madd w9, w21, w9, w26
    ldr x10, [x28, #BX_PTAB]
    add x10, x10, w9, uxtw #2
    ldrh w11, [x25, #PR_STRIDE]
    strh w11, [x10]
    ldrh w11, [x25, #PR_NVALS]
    strb w11, [x10, #2]
    strb w12, [x10, #3]
11: add w23, w23, #1
    sub w24, w24, #1
    b 5b
12: add w21, w21, #1
    ldr w9, [x28, #BX_NB]
    cmp w21, w9
    b.lo 4b
    mov w0, #0
    LEAVE
13: mov w0, #-1
    LEAVE

; bp_list(w0 list, w1 first value, w2 values): fills the two maps of one value list. x28 = _bx
bp_list:
    ENTER
    ADR x28, _bx
    ldr x9, [x28, #BX_I2C]
    ubfiz x10, x0, #5, #16
    add x19, x9, x10
    ldr x9, [x28, #BX_C2I]
    add x20, x9, x10
    mov w23, w1
    mov w21, w2
    mov w0, #SEC_PVALS
    mov x1, #0
    bl _pack_sec
    add x22, x0, x23, lsl #2
    ; all values directions?
    mov w23, #0
1:  ldr w0, [x22, w23, uxtw #2]
    bl _pack_str
    bl bp_dirof
    tbnz w0, #31, 2f
    add w23, w23, #1
    cmp w23, w21
    b.lo 1b
    mov w25, #1
    b 3f
2:  mov w25, #0
3:  mov w23, #0
4:  ldr w0, [x22, w23, uxtw #2]
    bl _pack_str
    mov x24, x0
    cbz w25, 5f
    bl bp_dirof
    b 8f
5:  ldrb w9, [x24]
    ldrb w10, [x24, #1]
    sub w11, w9, #'0'
    cmp w11, #9
    b.hi 6f
    mov x0, x24
    bl _atoi
    b 8f
6:  cbnz w10, 7f
    sub w0, w9, #'x'            ; x y z
    cmp w0, #2
    b.ls 8f
7:  mov w0, #1
    MOV32 w11, 0x65757274       ; "true"
    ldr w12, [x24]              ; strings live in one big pool, so this stays inside it
    cmp w11, w12
    b.eq 8f
    mov w0, #0
    MOV32 w11, 0x736c6166       ; "fals"
    cmp w11, w12
    b.eq 8f
    mov w0, w23
8:  strb w0, [x19, w23, uxtw]
    cmp w0, #31
    b.hi 9f
    strb w23, [x20, w0, uxtw]
9:  add w23, w23, #1
    cmp w23, w21
    b.lo 4b
    LEAVE

; ---------------------------------------------------------------- shape facts (level/data.rs analyse_shape)
; bp_rects(w0 shape, w1 dir, x2 out f64[4]..., w3 merged) -> w0 rects of the shape's face towards dir: the
; boxes crossing the plane just inside that side, as (a0, b0, a1, b1) with a, b the other two axes in x, y, z order.
; merged 1: none unless the shape's own bounds reach the block's side exactly (Shapes.mergedFaceOccludes).
; Leaf. Uses x4-x15, d16-d23.
bp_rects:
    ldr x4, [x28, #BX_SH]
    add x4, x4, w0, uxtw #3
    ldp w5, w6, [x4]            ; first box, boxes
    ldr x4, [x28, #BX_BOX]
    mov w7, #48
    umaddl x4, w5, w7, x4
    mov w0, #0
    cbz w6, 9f
    lsr w7, w1, #1              ; 0 y, 1 z, 2 x
    mov w8, #1
    cmp w7, #1
    csinc w8, w8, w7, ne        ; y -> 1, z -> 2
    csel w8, wzr, w8, hi        ; x -> 0
    ldr d20, bp_eps
    fmov d21, #1.0
    fsub d22, d21, d20
    cbz w3, 2f
    ; bounds of the whole shape on that axis
    mov x9, x4
    mov w10, w6
    ldr d16, [x9, w8, uxtw #3]
    add w11, w8, #3
    ldr d17, [x9, w11, uxtw #3]
1:  ldr d18, [x9, w8, uxtw #3]
    fmin d16, d16, d18
    ldr d18, [x9, w11, uxtw #3]
    fmax d17, d17, d18
    add x9, x9, #48
    subs w10, w10, #1
    b.ne 1b
    tst w1, #1
    fsub d18, d17, d21
    fcsel d18, d18, d16, ne
    fabs d18, d18
    fcmp d18, d20
    b.gt 9f
2:  tst w1, #1
    fcsel d19, d22, d20, ne     ; the plane: 0.9999999 or 1e-7
    mov w12, #0                 ; the other axes
    cmp w8, #0
    cinc w12, w12, eq
    mov w13, #2
    cmp w8, #2
    csinc w13, w13, wzr, ne
    add w11, w8, #3
3:  ldr d16, [x4, w8, uxtw #3]
    ldr d17, [x4, w11, uxtw #3]
    fcmp d16, d19
    b.gt 4f
    fcmp d17, d19
    b.le 4f
    ldr d16, [x4, w12, uxtw #3]
    ldr d17, [x4, w13, uxtw #3]
    stp d16, d17, [x2], #16
    add w14, w12, #3
    add w15, w13, #3
    ldr d16, [x4, w14, uxtw #3]
    ldr d17, [x4, w15, uxtw #3]
    stp d16, d17, [x2], #16
    add w0, w0, #1
4:  add x4, x4, #48
    subs w6, w6, #1
    b.ne 3b
9:  ret
.p2align 3
bp_eps: .double 1.0e-7

; bp_cover(x0 rects, w1 count, d0 a0, d1 b0, d2 a1, d3 b1) -> 1 when the rects cover that area. Cuts the area
; at the first rect it meets and asks for the rest.
bp_cover:
    ldr d20, bp_eps
    fsub d21, d2, d0
    fcmp d21, d20
    b.le 8f
    fsub d21, d3, d1
    fcmp d21, d20
    b.le 8f
1:  cbz w1, 9f
    ldp d4, d5, [x0]
    ldp d6, d7, [x0, #16]
    add x0, x0, #32
    sub w1, w1, #1
    fmaxnm d16, d4, d0          ; the common part
    fmaxnm d17, d5, d1
    fminnm d18, d6, d2
    fminnm d19, d7, d3
    fsub d21, d18, d16
    fcmp d21, d20
    b.le 1b
    fsub d21, d19, d17
    fcmp d21, d20
    b.le 1b
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    stp d2, d3, [sp, #32]
    stp d16, d17, [sp, #48]
    stp d18, d19, [sp, #64]
    stp x0, x1, [sp, #80]
    fmov d2, d16                ; left of it
    bl bp_cover
    cbz w0, 7f
    ldp x0, x1, [sp, #80]       ; right of it
    ldr d0, [sp, #64]
    ldp d2, d3, [sp, #32]
    ldr d1, [sp, #24]
    bl bp_cover
    cbz w0, 7f
    ldp x0, x1, [sp, #80]       ; below
    ldr d0, [sp, #48]
    ldr d1, [sp, #24]
    ldr d2, [sp, #64]
    ldr d3, [sp, #56]
    bl bp_cover
    cbz w0, 7f
    ldp x0, x1, [sp, #80]       ; above
    ldr d0, [sp, #48]
    ldr d1, [sp, #72]
    ldr d2, [sp, #64]
    ldr d3, [sp, #40]
    bl bp_cover
7:  ldp x29, x30, [sp], #112
    ret
8:  mov w0, #1
    ret
9:  mov w0, #0
    ret

; bp_shapes(): fills BX_SHF for every shape
.set RECTMAX, 128
bp_shapes:
    ENTER RECTMAX*32
    ADR x28, _bx
    mov w0, #SEC_SHAPES
    ADR x1, bp_buf
    bl _pack_sec
    ADR x1, bp_buf
    ldr x20, [x1]
    lsr x20, x20, #3
    mov w19, #0
1:  cmp w19, w20
    b.hs 9f
    ldr x9, [x28, #BX_SH]
    add x9, x9, x19, lsl #3
    ldr w9, [x9, #4]
    mov w21, #0                 ; full
    mov w22, #0                 ; not empty
    mov w23, #0                 ; wall cover
    cmp w9, #RECTMAX
    b.hi 6f
    mov w24, #0
2:  mov w0, w19
    mov w1, w24
    mov x2, sp
    mov w3, #0
    bl bp_rects
    cbz w0, 3f
    mov w9, #1
    lsl w9, w9, w24
    orr w22, w22, w9
    mov w1, w0
    mov w25, w0
    mov x0, sp
    fmov d0, xzr
    fmov d1, xzr
    fmov d2, #1.0
    fmov d3, #1.0
    bl bp_cover
    lsl w0, w0, w24
    orr w21, w21, w0
    cbnz w24, 3f
    ; the wall tests look at the down face
    ADR x26, bp_walltests
    mov w27, #0
4:  add x9, x26, x27, lsl #5
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    mov x0, sp
    mov w1, w25
    bl bp_cover
    lsl w0, w0, w27
    orr w23, w23, w0
    add w27, w27, #1
    cmp w27, #5
    b.lo 4b
3:  add w24, w24, #1
    cmp w24, #6
    b.lo 2b
6:  ldr x9, [x28, #BX_SHF]
    add x9, x9, x19, lsl #2
    strb w21, [x9]
    strb w22, [x9, #1]
    strb w23, [x9, #2]
    add w19, w19, #1
    b 1b
9:  LEAVE
.section __TEXT,__const
.p2align 3
bp_walltests:                   ; x0, z0, x1, z1: post, north, east, south, west
    .double 0.4375, 0.4375, 0.5625, 0.5625
    .double 0.4375, 0.0, 0.5625, 0.5625
    .double 0.4375, 0.4375, 1.0, 0.5625
    .double 0.4375, 0.4375, 0.5625, 1.0
    .double 0.0, 0.4375, 0.5625, 0.5625
.text

; ---------------------------------------------------------------- positions and states
; _bx_get(x0 P) -> w0 state. An ordinary call: clobbers what _lvl_get may.
FN _bx_get
    GENF 0
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_get

; _bx_pget(w0 state, w1 K_) -> w0 canonical value, -1 without the property. Uses x1-x5, x16, x17.
FN _bx_pget
    STREC x3, w0
    ldrh w3, [x3]
    mov w4, #NK
    madd w4, w3, w4, w1
    ldr x5, [x28, #BX_PTAB]
    ldr w5, [x5, w4, uxtw #2]   ; stride | values << 16 | list << 24
    cbz w5, 9f
    ldr x4, [x28, #BX_BK]
    add x4, x4, x3, lsl #6
    ldr w4, [x4, #BK_FIRST]
    sub w0, w0, w4
    and w1, w5, #0xffff
    udiv w0, w0, w1
    ubfx w1, w5, #16, #8
    udiv w2, w0, w1
    msub w0, w2, w1, w0
    lsr w1, w5, #24
    add w0, w0, w1, lsl #5
    ldr x2, [x28, #BX_I2C]
    ldrb w0, [x2, w0, uxtw]
    ret
9:  mov w0, #-1
    ret

; _bx_pset(w0 state, w1 K_, w2 canonical value) -> w0 state; unchanged without that property or value.
; Uses x1-x7, x16, x17.
FN _bx_pset
    STREC x3, w0
    ldrh w3, [x3]
    mov w4, #NK
    madd w4, w3, w4, w1
    ldr x5, [x28, #BX_PTAB]
    ldr w5, [x5, w4, uxtw #2]
    cbz w5, 9f
    cmp w2, #31
    b.hi 9f
    lsr w1, w5, #24
    add w2, w2, w1, lsl #5
    ldr x4, [x28, #BX_C2I]
    ldrb w2, [x4, w2, uxtw]     ; wanted index
    cmp w2, #0xff
    b.eq 9f
    ldr x4, [x28, #BX_BK]
    add x4, x4, x3, lsl #6
    ldr w4, [x4, #BK_FIRST]
    sub w3, w0, w4
    and w1, w5, #0xffff
    udiv w3, w3, w1
    ubfx w6, w5, #16, #8
    udiv w7, w3, w6
    msub w3, w7, w6, w3         ; present index
    sub w2, w2, w3
    madd w0, w2, w1, w0
9:  ret

; _bx_cycle(w0 state, w1 K_) -> w0 state with the next value of the list
FN _bx_cycle
    STREC x3, w0
    ldrh w3, [x3]
    mov w4, #NK
    madd w4, w3, w4, w1
    ldr x5, [x28, #BX_PTAB]
    ldr w5, [x5, w4, uxtw #2]
    cbz w5, 9f
    ldr x4, [x28, #BX_BK]
    add x4, x4, x3, lsl #6
    ldr w4, [x4, #BK_FIRST]
    sub w3, w0, w4
    and w1, w5, #0xffff
    udiv w3, w3, w1
    ubfx w6, w5, #16, #8
    udiv w7, w3, w6
    msub w3, w7, w6, w3
    add w0, w0, w1
    add w3, w3, #1
    cmp w3, w6
    b.lo 9f
    msub w0, w6, w1, w0
9:  ret

; _bx_like(w0 block, w1 state) -> w0 the block's default state with every property it shares with state
; (Block.withPropertiesOf)
FN _bx_like
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w20, w1
    DEFB w19, w0
    mov w21, #0
1:  mov w0, w20
    mov w1, w21
    bl _bx_pget
    tbnz w0, #31, 2f
    mov w2, w0
    mov w0, w19
    mov w1, w21
    bl _bx_pset
    mov w19, w0
2:  add w21, w21, #1
    cmp w21, #NK
    b.lo 1b
    mov w0, w19
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _bx_isa(w0 state, w1 C_) -> w0 1 when its block is that class or a subclass. Uses x2-x4, x16, x17.
FN _bx_isa
    BLKOF w2, w0
    ldr x3, [x28, #BX_BCLS]
    ldrh w2, [x3, w2, uxtw #1]
    ldr x3, [x28, #BX_ISA]
    mov w4, #ISAW
    umaddl x3, w2, w4, x3
    lsr w2, w1, #3
    ldrb w0, [x3, w2, uxtw]
    and w1, w1, #7
    lsr w0, w0, w1
    and w0, w0, #1
    ret

; _bx_tag(w0 state, w1 T_) -> w0 1 when its block is in the tag. Uses x2-x4, x16, x17.
FN _bx_tag
    BLKOF w2, w0
; _bx_tagb: the same for block w2
_bx_tagb:
    ldr x3, [x28, #BX_TAGB]
    mov w4, #TAGW
    umaddl x3, w1, w4, x3
    lsr w4, w2, #3
    ldrb w0, [x3, w4, uxtw]
    and w2, w2, #7
    lsr w0, w0, w2
    and w0, w0, #1
    ret

; _bx_fmask(w0 state) -> w0 its fluid as a tag mask bit, 0 without one. Uses x16, x17.
FN _bx_fmask
    FLU w0, w0
    ands w16, w0, #0xff
    b.eq 1f
    sub w16, w16, #1
    lsl w16, w16, #1            ; 0 water, 2 lava
    lsr w0, w0, #8
    cmp w0, #8
    cinc w16, w16, ne
    mov w0, #1
    lsl w0, w0, w16
1:  ret

; _bx_legacy(w0 fluid as FLU gives it) -> w0 the block state that shows it (FluidState.createLegacyBlock)
FN _bx_legacy
    ands w2, w0, #0xff
    b.eq 3f
    lsr w3, w0, #8
    NBLK w4, water
    NBLK w5, lava
    cmp w2, #1
    csel w4, w4, w5, eq
    DEFB w0, w4
    mov w2, #0
    cmp w3, #8
    b.eq 2f                     ; source
    and w4, w3, #0x7f
    mov w2, #8
    sub w2, w2, w4
    tst w3, #0x80
    b.eq 2f
    add w2, w2, #8
2:  mov w1, #K_level
    b _bx_pset
3:  ldr w0, [x28, #BX_AIRST]
    ret

; _bx_inworld(x0 P) -> w0 1 inside the build height and 30,000,000 blocks. Uses x1-x5, x16.
FN _bx_inworld
    UNP x0
    ldr x5, [x28, #BX_LVL]
    ldp w4, w5, [x5, #LVL_DMINY]
    subs w2, w2, w4
    b.lt 1f
    cmp w2, w5
    b.ge 1f
    MOV32 w4, 30000000
    cmp w1, w4
    b.ge 1f
    cmp w3, w4
    b.ge 1f
    adds wzr, w1, w4
    b.lt 1f
    adds wzr, w3, w4
    b.lt 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; _bx_loaded(x0 P) -> w0
FN _bx_loaded
    GENF 8
    UNP x0
    mov w2, w3
    ldr x0, [x28, #BX_LVL]
    b _lvl_loaded

; _bx_bright(x0 P, w1 darken) -> w0 max(sky - darken, block) (Level.getRawBrightness)
FN _bx_bright
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ldr x16, [x28, #BX_GEN]
    cbz x16, 1f
    ldr x16, [x16, #16]
    blr x16
    b 2f
1:  UNP x0
    ldr x0, [x28, #BX_LVL]
    bl _lvl_light
2:  ldr w1, [sp, #16]
    ubfx w2, w0, #4, #4
    sub w2, w2, w1
    and w0, w0, #15
    cmp w0, w2
    csel w0, w0, w2, gt
    ldp x29, x30, [sp], #32
    ret

; _bx_darken() -> w0 how much the sky is darkened now
FN _bx_darken
    FXP SKYDARKEN, 1f
    ldr x0, [x28, #BX_LVL]
    br x16
1:  mov w0, #0
    ret

; _bx_maxbright(x0 P) -> w0 getMaxLocalRawBrightness
FN _bx_maxbright
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _bx_darken
    mov w1, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _bx_bright

; _bx_rule(w1 GR_) -> w0 game rule; block drops, water sources, TNT and fire are on, lava sources off,
; one snow layer, by default
FN _bx_rule
    FXP GAMERULE, 1f
    ldr x0, [x28, #BX_LVL]
    br x16
1:  ADR x0, bp_rules
    ldrb w0, [x0, w1, uxtw]
    ret
.section __TEXT,__const
bp_rules: .byte 1, 1, 0, 1, 1, 1, 1, 3
.text

; _bx_super(method arguments, x16 the running handler, w17 method): calls the handler of the first ancestor class
; that is not this one. Java's super.method(...).
FN _bx_super
    ldr x13, [x28, #BX_ST]
    mov w14, #ST_SIZE
    umaddl x13, w1, w14, x13
    ldrh w9, [x13]
    ldr x10, [x28, #BX_BCLS]
    ldrh w9, [x10, w9, uxtw #1]
    add x10, x28, #BX_HT
    ldr x10, [x10, w17, uxtw #3]
    ldr x11, [x28, #BX_PAR]
1:  ldr x12, [x10, w9, uxtw #3]     ; up to where the running handler starts
    cmp x12, x16
    b.eq 2f
    add x12, x11, w9, uxtw #3
    ldr w9, [x12, #4]
    tbz w9, #31, 1b
    b 3f
2:  add x12, x11, w9, uxtw #3       ; and past it
    ldr w9, [x12, #4]
    tbnz w9, #31, 3f
    ldr x12, [x10, w9, uxtw #3]
    cmp x12, x16
    b.eq 2b
    br x12
3:  mov w0, #0
    ret

; Dispatchers. Arguments as listed at the M_ numbers in blk.inc.
.macro DISPATCH name, m
FN _bx_\name
    DISP \m
.endm
DISPATCH survive, SURVIVE
DISPATCH mayplace, MAYPLACE
DISPATCH replace, REPLACE
DISPATCH place, PLACE
DISPATCH onplace, ONPLACE
DISPATCH removed, REMOVED
DISPATCH neighbor, NEIGHBOR
DISPATCH tick, TICK
DISPATCH random, RANDOM
DISPATCH signal, SIGNAL
DISPATCH direct, DIRECT
DISPATCH analog, ANALOG
DISPATCH setplaced, SETPLACED
DISPATCH event, EVENT
DISPATCH use, USE
DISPATCH useitem, USEITEM
DISPATCH bmvalid, BMVALID
DISPATCH bonemeal, BONEMEAL

; ---------------------------------------------------------------- support (level/query.rs)
; bp_supst(x0 P) -> w0 the state whose support facts count at P: the block there, or what a moving piston
; block will be (PistonMovingBlockEntity.getCollisionShape). x1 kept? no.
bp_supst:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _bx_get
    BNEB w0, moving_piston, 1f
    mov w1, w0
    ldr x0, [sp, #16]
    bl _bx_piston_support
1:  ldp x29, x30, [sp], #32
    ret
; bp_supfor(x0 P, w1 state) -> w0: the same for a state handed over by a shape update
bp_supfor:
    mov w2, w1
    BNEB w2, moving_piston, 1f
    b _bx_piston_support
1:  mov w0, w2
    ret

; _bx_shulker(x0 P, w1 state) -> w0 1 when it is a shulker box whose lid is not closed
FN _bx_shulker
    BLKOF w2, w1
    mov x5, x0
    mov w1, #T_shulker_boxes
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _bx_tagb
    cbz w0, 1f
    mov w0, #0                      ; closed in world generation
    ldr x16, [x28, #BX_GEN]
    cbnz x16, 1f
    FXP SHULKER, 2f
    mov x9, x16
    UNP x5
    ldr x0, [x28, #BX_LVL]
    blr x9
    fcmp s0, #0.0
    cset w0, gt
1:  ldp x29, x30, [sp], #16
    ret
2:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; _bx_sturdy(x0 P, w1 dir) -> isFaceSturdy(FULL) of the block at P. _bx_rigid(x0 P): RIGID, up.
; _bx_center(x0 P, w1 dir): Block.canSupportCenter.
FN _bx_sturdy
    mov w2, #ST_STURDY
    b bp_support
FN _bx_rigid
    mov w1, #DU
    mov w2, #ST_RIGID
    b bp_support
FN _bx_center
    mov w2, #ST_CENTER
bp_support:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp w1, w2, [sp, #32]
    mov x19, x0
    bl bp_supst
bp_sup2:
    mov w20, w0
    ldp w1, w2, [sp, #32]
    cmp w2, #ST_CENTER
    ccmp w1, #DD, #0, eq
    b.ne 1f
    mov w1, #T_unstable_bottom_center
    bl _bx_tag
    cbnz w0, 3f
1:  mov x0, x19
    mov w1, w20
    bl _bx_shulker
    ldp w1, w2, [sp, #32]
    cbnz w0, 4f
    STREC x3, w20
    ldrb w0, [x3, w2, uxtw]
    lsr w0, w0, w1
    and w0, w0, #1
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
3:  mov w0, #0
    b 2b
4:  GP w20, facing              ; an open box is only its base plate
    ldr w1, [sp, #32]
    eor w0, w0, #1
    cmp w0, w1
    cset w0, eq
    b 2b
; _bx_rigidst(x0 P, w1 state): RIGID up of a neighbour state handed over by a shape update
FN _bx_rigidst
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w2, #DU
    mov w3, #ST_RIGID
    stp w2, w3, [sp, #32]
    mov x19, x0
    bl bp_supfor
    b bp_sup2

; _bx_sturdyst(x0 P, w1 state, w2 dir): isFaceSturdy(FULL) of such a state
FN _bx_sturdyst
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w3, #ST_STURDY
    stp w2, w3, [sp, #32]
    mov x19, x0
    bl bp_supfor
    b bp_sup2

; _bx_facefull(w0 state, w1 dir) -> Block.isFaceFull of its collision shape; shapes that depend on the level
; count as empty. _bx_facefullat: the same with those shapes. _bx_facesome: whether that face is not empty.
; _bx_wallcover(w0 state) -> bits post, n, e, s, w
FN _bx_facefull
    BEH x2, w0
    ldrb w2, [x2, #BH_FLAGS]
    tbz w2, #BF_DYNAMIC, _bx_facefullat
    mov w0, #0
    ret
FN _bx_facefullat
    mov w2, #0
    b 1f
FN _bx_facesome
    mov w2, #1
1:  STREC x3, w0
    ldrh w3, [x3, #ST_COLL]
    ldr x4, [x28, #BX_SHF]
    add x4, x4, x3, lsl #2
    ldrb w0, [x4, w2, uxtw]
    lsr w0, w0, w1
    and w0, w0, #1
    ret
FN _bx_wallcover
    STREC x3, w0
    ldrh w3, [x3, #ST_COLL]
    ldr x4, [x28, #BX_SHF]
    add x4, x4, x3, lsl #2
    ldrb w0, [x4, #2]
    ret

; _bx_attach(w0 neighbour state, w1 dir towards it) -> MultifaceBlock.canAttachTo. Uses x1-x5, x16, x17.
FN _bx_attach
    eor w1, w1, #1
    STREC x3, w0
    ldrb w2, [x3, #ST_STURDY]
    ldrh w3, [x3, #ST_COLL]
    ldr x4, [x28, #BX_SHF]
    lsl w3, w3, #2
    ldrb w3, [x4, w3, uxtw]
    orr w2, w2, w3
    lsr w0, w2, w1
    and w0, w0, #1
    ret

; _bx_exception(w0 state) -> Block.isExceptionForConnection
FN _bx_exception
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
    BISA w19, Leaves, 1f
    BEQB w19, barrier, 1f
    BEQB w19, carved_pumpkin, 1f
    BEQB w19, jack_o_lantern, 1f
    BEQB w19, melon, 1f
    BEQB w19, pumpkin, 1f
    mov w0, w19
    mov w1, #T_shulker_boxes
    bl _bx_tag
    b 2f
1:  mov w0, #1
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _bx_free(w0 state) -> FallingBlock.isFree: air, fire, a liquid or replaceable (level/tick.rs is_free)
FN _bx_free
    FLGS w1, w0
    tst w1, #SF_AIR
    b.ne 1f
    tst w1, #SF_REPLACEABLE
    b.ne 1f
    BLKOF w2, w0
    mov w1, #T_fire
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl _bx_tagb
    cbnz w0, 2f
    ldr w0, [sp, #16]
    mov w1, #C_Liquid
    bl _bx_isa
2:  ldp x29, x30, [sp], #32
    ret
1:  mov w0, #1
    ret

; ---------------------------------------------------------------- effects on the level
; _bx_ltick(x0 P, w1 state, w2 delay): schedules a tick for the state's block
FN _bx_ltick
    NOTCLIENT
    BLKOF w4, w1
    mov w5, w2
    mov w1, w4
    GENF 24
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_schedule
; _bx_ltickp(x0 P, w1 state, w2 delay, w3 priority)
FN _bx_ltickp
    NOTCLIENT
    BLKOF w4, w1
    mov w5, w2
    mov w6, w3
    mov w1, w4
    GENF 24
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_schedule_pri
; _bx_wtick(x0 P): the tick of water at P. _bx_ftick(x0 P, w1 fluid, w2 delay)
FN _bx_wtick
    mov w1, #1
    mov w2, #5
FN _bx_ftick
    NOTCLIENT
    GENF 32
    mov w4, w1
    mov w5, w2
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_schedule_fluid
; _bx_wltick(x0 P, w1 state): water's tick when the state is waterlogged. Keeps nothing.
FN _bx_wltick
    FLGS w2, w1
    tst w2, #SF_WATERLOGGED
    b.eq 1f
    b _bx_wtick
1:  ret
; _bx_levent(x0 P, w1 event, w2 data)
FN _bx_levent
    mov w6, w1
    mov w5, w2
    UNP x0
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w6
    ldr x0, [x28, #BX_LVL]
    b _lvl_event
; _bx_sound(x0 P, w1 sound id, s0 volume, s1 pitch): at the block's middle
FN _bx_sound
    NOTCLIENT
    and w4, w1, #0xffff
    UNP x0
    ldr x0, [x28, #BX_LVL]
    adrp x16, _blk_fx@PAGE
    add x16, x16, _blk_fx@PAGEOFF
    ldr x16, [x16, #8*FX_SOUND]
    cbz x16, 1f
    br x16
1:  fmov s3, s0
    fmov s4, s1
    fmov d5, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    mov w1, w4
    b _lvl_sound
; _bx_snd(x0 P, w1 SND_): volume and pitch 1
FN _bx_snd
    fmov s0, #1.0
    fmov s1, #1.0
; _bx_sndv(x0 P, w1 SND_, s0 volume, s1 pitch)
FN _bx_sndv
    ADR x2, _blk_snd
    ldrh w1, [x2, w1, uxtw #1]
    b _bx_sound
; _bx_drop(x0 P, w1 state): Block.dropResources
FN _bx_drop
    NOTCLIENT
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    mov w1, #GR_BLOCKDROPS
    bl _bx_rule
    cbz w0, 1f
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    BNEB w1, moving_piston, 2f
    bl _bx_piston_carried       ; a moving piston drops what it carries
    tbnz w0, #31, 1f
    mov w1, w0
    ldr x0, [sp, #16]
2:  mov w4, w1
    FXP DROP, 1f
    mov x5, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    blr x5
1:  ldp x29, x30, [sp], #32
    ret
; _bx_pop(x0 P, w1 item, w2 count, w3 direction or -1): Block.popResource
FN _bx_pop
    mov w4, w1
    mov w5, w2
    mov w6, w3
    FXP POP, 1f
    mov x7, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  ret
; _bx_notify(x0 P, w1 state, w2 NF_)
FN _bx_notify
    NOTCLIENT
    ldr x16, [x28, #BX_GEN]
    cbnz x16, 1f
    mov w4, w1
    mov w5, w2
    FXP NOTIFY, 1f
    mov x7, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  ret
; _bx_rand(w1 bound) -> w0 level.random.nextInt(bound)
FN _bx_rand
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    b _lr_bound
; _bx_randf() -> s0 nextFloat, _bx_randd() -> d0 nextDouble, _bx_randb() -> w0 nextBoolean
FN _bx_randf
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    b _lr_float
FN _bx_randd
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    b _lr_double
FN _bx_randb
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    b _lr_bool

; ================================================================ canSurvive (level/survive.rs)
.macro SURV name, cls:vararg
    ON \name, SURVIVE, \cls
    PRO
    mov x19, x0
    mov w20, w1
.endm
; super.canSurvive for a handler that keeps only x19 and w20
.macro SUPS name
    mov x0, x19
    mov w1, w20
    adrp x16, \name@PAGE
    add x16, x16, \name@PAGEOFF
    mov w17, #M_SURVIVE
    bl _bx_super
.endm

; the block behind is sturdy towards us
SURV bs_facing, AbstractCrystalCluster, AmethystCluster, ShelfMushroom, BaseCoralWallFan, Ladder, RedstoneWallTorch, WallTorch, TripWireHook
    GP w20, facing
    mov w1, w0
    eor w2, w0, #1
    NB x0, x19, w2
    bl _bx_sturdy
    b Lret
.macro SURVTAG name, tag, cls:vararg     ; the block below is in a tag
    SURV \name, \cls
    GETI x19, DD
    mov w1, #T_\tag
    bl _bx_tag
    b Lret
.endm
SURVTAG bs_bamboo, supports_bamboo, BambooSapling, BambooStalk
SURVTAG bs_soulfire, soul_fire_base_blocks, SoulFire
SURV bs_solidbelow, Banner, Cake, CandleCake, StandingSign
    GETI x19, DD
    BSF w0, SF_LEGACYSOLID, Lret1
    b Lret0
SURV bs_sturdybelow, BaseCoralPlantType, LeafLitter
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_sturdy
    b Lret
SURV bs_plate, BasePressurePlate
    NBI x0, x19, DD
    bl _bx_rigid
    cbnz w0, Lret1
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_center
    b Lret
SURV bs_rigidbelow, BaseRail, Diode
    NBI x0, x19, DD
    bl _bx_rigid
    b Lret
SURV bs_centerbelow, BaseTorch, Candle, Mushroom
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_center
    b Lret
SURV bs_bell, Bell
    mov w0, w20
    bl _bx_belldir
    eor w21, w0, #1
    NB x0, x19, w21
    cmp w21, #DU
    b.ne 1f
    mov w1, #DD
    bl _bx_center
    b Lret
1:  eor w1, w21, #1
    bl _bx_sturdy
    b Lret
SURV bs_dripleaf, BigDripleaf
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.eq Lret1
    BEQB w21, big_dripleaf_stem, Lret1
    BTAG w21, supports_big_dripleaf, Lret1
    b Lret0
SURV bs_dripstem, BigDripleafStem
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.eq 1f
    BNTAG w21, supports_big_dripleaf, Lret0
1:  GETI x19, DU
    mov w21, w0
    SAMEB w21, w20
    b.eq Lret1
    BEQB w21, big_dripleaf, Lret1
    b Lret0
SURV bs_bubble, BubbleColumn
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.eq Lret1
    BTAG w21, enables_bubble_column_push_up, Lret1
    BTAG w21, enables_bubble_column_drag_down, Lret1
    b Lret0
SURV bs_cactus, Cactus
    mov w21, #DN
1:  GETN x19, w21
    mov w22, w0
    BSF w22, SF_LEGACYSOLID, Lret0
    BFTAG w22, lava, Lret0
    add w21, w21, #1
    cmp w21, #DE
    b.ls 1b
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.eq 2f
    BNTAG w21, supports_cactus, Lret0
2:  GETI x19, DU
    BISA w0, Liquid, Lret0
    b Lret1
SURV bs_carpet, Carpet
    GETI x19, DD
    BSF w0, SF_AIR, Lret0
    b Lret1
SURV bs_ceilsign, CeilingHangingSign
    GETI x19, DU
    STREC x1, w0
    ldrb w0, [x1, #ST_CENTER]
    and w0, w0, #1
    b Lret
SURV bs_chorusflower, ChorusFlower
    GETI x19, DD
    mov w21, w0
    BEQB w21, chorus_plant, Lret1
    BTAG w21, supports_chorus_flower, Lret1
    BNSF w21, SF_AIR, Lret0
    mov w22, #0                 ; plants beside
    mov w21, #DN
1:  GETN x19, w21
    mov w23, w0
    BEQB w23, chorus_plant, 2f
    BNSF w23, SF_AIR, Lret0
    b 3f
2:  cbnz w22, Lret0
    mov w22, #1
3:  add w21, w21, #1
    cmp w21, #DE
    b.ls 1b
    mov w0, w22
    b Lret
SURV bs_chorusplant, ChorusPlant
    GETI x19, DU
    mov w21, w0
    GETI x19, DD
    mov w22, w0
    mov w23, #0                 ; blocks above and below
    BSF w21, SF_AIR, 1f
    BSF w22, SF_AIR, 1f
    mov w23, #1
1:  ADR x24, _bx_horiz
2:  ldrb w1, [x24], #1
    cmp w1, #0xff
    b.eq 5f
    NB x25, x19, w1
    GET x25
    SAMEB w0, w20
    b.ne 2b
    cbnz w23, Lret0
    GETI x25, DD
    mov w26, w0
    SAMEB w26, w20
    b.eq Lret1
    BTAG w26, supports_chorus_plant, Lret1
    b 2b
5:  SAMEB w22, w20
    b.eq Lret1
    mov w0, w22
    mov w1, #T_supports_chorus_plant
    bl _bx_tag
    b Lret
.section __TEXT,__const
.globl _bx_horiz
_bx_horiz: .byte DN, DE, DS, DW, 0xff, 0, 0, 0  ; Direction.Plane.HORIZONTAL
.text
SURV bs_cocoa, Cocoa
    GP w20, facing
    GETN x19, w0
    mov w1, #T_supports_cocoa
    bl _bx_tag
    b Lret
SURV bs_crop, Crop
    mov x0, x19
    mov w1, #0
    bl _bx_bright
    cmp w0, #8
    b.lt Lret0
    SUPS bs_crop
    b Lret
SURV bs_door, Door
    GETI x19, DD
    mov w21, w0
    GP w20, half
    cmp w0, #HALF_LOWER
    b.eq 1f
    SAMEB w21, w20
    cset w0, eq
    b Lret
1:  BSTUR w21, #DU, Lret1
    b Lret0
SURV bs_double, DoublePlant
    GP w20, half
    cmp w0, #HALF_UPPER
    b.eq 1f
    SUPS bs_double
    b Lret
1:  GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.ne Lret0
    GP w21, half
    cmp w0, #HALF_LOWER
    cset w0, eq
    b Lret
; the plant's own mayPlaceOn asked about the block below
bs_maybelow:
    GETI x19, DD
    mov w2, w0
    NBI x0, x19, DD
    mov w1, w20
    bl _bx_mayplace
    b Lret
SURV bs_smalldrip, SmallDripleaf
    GP w20, half
    cmp w0, #HALF_UPPER
    b.ne bs_maybelow
    SUPS bs_smalldrip
    b Lret
SURV bs_vegetation, Vegetation, SeaPickle
    b bs_maybelow
SURV bs_tallseagrass, TallSeagrass
    GP w20, half
    cmp w0, #HALF_UPPER
    b.ne 1f
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.ne Lret0
    GP w21, half
    cmp w0, #HALF_LOWER
    cset w0, eq
    b Lret
1:  SUPS bs_tallseagrass
    cbz w0, Lret0
    GET x19
    mov w21, w0
    BNFTAG w21, water, Lret0
    FLU w0, w21
    lsr w0, w0, #8
    and w0, w0, #0x7f
    cmp w0, #8
    cset w0, eq
    b Lret
SURV bs_pitcher, PitcherCrop
    BNEB w20, pitcher_crop, 1f
    GP w20, half
    cmp w0, #HALF_LOWER
    b.ne 1f
    mov x0, x19
    mov w1, #0
    bl _bx_bright
    cmp w0, #8
    b.lt Lret0
1:  SUPS bs_pitcher
    b Lret
SURV bs_faceattached, FaceAttachedHorizontalDirectional
    mov w0, w20
    bl _bx_facedir
    mov w1, w0
    eor w2, w0, #1
    NB x0, x19, w2
    bl _bx_sturdy
    b Lret
ON bs_always, SURVIVE, Grindstone
    mov w0, #1
    ret
SURV bs_farmland, Farmland
    GETI x19, DU
    mov w21, w0
    BNSF w21, SF_LEGACYSOLID, Lret1
    mov w0, w21
    mov w1, #T_maintains_farmland
    bl _bx_tag
    b Lret
SURV bs_path, Path
    GETI x19, DU
    mov w21, w0
    BNSF w21, SF_LEGACYSOLID, Lret1
    mov w0, w21
    mov w1, #C_FenceGate
    bl _bx_isa
    b Lret
SURV bs_fire, Fire
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_sturdy
    cbnz w0, Lret1
    mov x0, x19
    bl _bx_firespot
    b Lret
SURV bs_frogspawn, Frogspawn
    GET x19                     ; the fluid of the spawn's own cell must be empty
    FLU w0, w0
    cbnz w0, Lret0
    GETI x19, DD
    mov w21, w0
    BTAG w21, supports_frogspawn, Lret1
    FLU w0, w21
    lsr w0, w0, #8
    cmp w0, #8
    b.ne Lret0
    BFTAG w21, supports_frogspawn, Lret1
    b Lret0
SURV bs_growing, GrowingPlant
    BEH x1, w20
    ldrb w1, [x1, #BH_FLAGS]
    mov w21, #DU
    tst w1, #1<<BF_GROWDOWN
    csel w21, wzr, w21, ne      ; growth direction
    eor w1, w21, #1
    GETN x19, w1
    mov w22, w0                 ; what it hangs from
    BISA w20, Kelp, 1f
    BNISA w20, KelpPlant, 2f
1:  BTAG w22, cannot_support_kelp, Lret0
2:  mov w0, w20
    bl _bx_growpair
    BLKOF w2, w22
    cmp w2, w0
    ccmp w2, w1, #4, ne
    b.eq Lret1
    BSTUR w22, w21, Lret1
    b Lret0
SURV bs_hangmoss, HangingMoss
    GETI x19, DU
    mov w21, w0
    SAMEB w21, w20
    b.eq Lret1
    mov w0, w21
    mov w1, #DU
    bl _bx_attach
    b Lret
SURV bs_hangroots, HangingRoots
    NBI x0, x19, DU
    mov w1, #DD
    bl _bx_sturdy
    b Lret
SURV bs_lantern, Lantern
    GP w20, hanging
    cmp w0, #1
    cset w2, eq
    eor w1, w2, #1
    NB x0, x19, w2
    bl _bx_center
    b Lret
SURV bs_propagule, MangrovePropagule
    GP w20, hanging
    cmp w0, #1
    b.eq 1f
    SUPS bs_propagule
    b Lret
1:  GETI x19, DU
    mov w1, #T_supports_hanging_mangrove_propagule
    bl _bx_tag
    b Lret
SURV bs_mossy, MossyCarpet
    GETI x19, DD
    mov w21, w0
    GP w20, bottom
    cmp w0, #1
    b.eq 1f
    SAMEB w21, w20
    b.ne Lret0
    GP w21, bottom
    cmp w0, #1
    cset w0, eq
    b Lret
1:  BSF w21, SF_AIR, Lret0
    b Lret1
SURV bs_multiface, Multiface
    mov w21, #0                 ; direction
    mov w22, #0                 ; any face
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbz w0, 2f
    GETN x19, w21
    mov w1, w21
    bl _bx_attach
    cbz w0, Lret0
    mov w22, #1
2:  add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w0, w22
    b Lret
SURV bs_wire, RedstoneWire
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_sturdy
    cbnz w0, Lret1
    GETI x19, DD
    BEQB w0, hopper, Lret1
    b Lret0
SURV bs_scaffold, Scaffolding
    mov x0, x19
    bl _bx_scafdist
    cmp w0, #7
    cset w0, lt
    b Lret
SURV bs_snow, SnowLayer
    GETI x19, DD
    mov w21, w0
    BTAG w21, cannot_support_snow_layer, Lret0
    BTAG w21, support_override_snow_layer, Lret1
    mov w0, w21
    mov w1, #DU
    bl _bx_facefullat
    cbnz w0, Lret1
    SAMEB w21, w20
    b.ne Lret0
    GP w21, layers
    cmp w0, #8
    cset w0, eq
    b Lret
SURV bs_speleothem, Speleothem
    GP w20, vertical_direction
    mov w2, #DU
    cmp w0, #0
    csel w2, w2, w0, lt
    BLKOF w1, w20
    mov x0, x19
    bl _bx_spelvalid
    b Lret
SURV bs_spore, SporeBlossom
    NBI x0, x19, DU
    mov w1, #DD
    bl _bx_center
    cbz w0, Lret0
    GET x19
    BFTAG w0, water, Lret0
    b Lret1
SURV bs_sugarcane, SugarCane
    GETI x19, DD
    mov w21, w0
    SAMEB w21, w20
    b.eq Lret1
    BNTAG w21, supports_sugar_cane, Lret0
    NBI x22, x19, DD
    mov w23, #DN
1:  GETN x22, w23
    mov w24, w0
    BFTAG w24, supports_sugar_cane_adjacently, Lret1
    BTAG w24, supports_sugar_cane_adjacently, Lret1
    add w23, w23, #1
    cmp w23, #DE
    b.ls 1b
    b Lret0
SURV bs_vine, Vine
    mov w0, w20
    mov x1, x19
    bl _bx_vineupd
    bl _bx_vinefaces
    cmp w0, #0
    cset w0, ne
    b Lret
SURV bs_wallsign, WallBanner, WallSign
    GP w20, facing
    eor w1, w0, #1
    GETN x19, w1
    BSF w0, SF_LEGACYSOLID, Lret1
    b Lret0

; ---- mayPlaceOn: x0 = P of the ground, w1 plant state, w2 ground state
.macro MAYTAG name, tag, cls:vararg
    ON \name, MAYPLACE, \cls
    mov w0, w2
    mov w1, #T_\tag
    b _bx_tag
.endm
MAYTAG bm_azalea, supports_azalea, Azalea
MAYTAG bm_crop, supports_crops, Crop, PitcherCrop
MAYTAG bm_dry, supports_dry_vegetation, DryVegetation
MAYTAG bm_propagule, supports_mangrove_propagule, MangrovePropagule
MAYTAG bm_sprouts, supports_nether_sprouts, NetherSprouts
MAYTAG bm_wart, supports_nether_wart, NetherWart
MAYTAG bm_rose, supports_wither_rose, WitherRose
MAYTAG bm_veg, supports_vegetation, Vegetation
ON bm_mushroom, MAYPLACE, Mushroom
    FLGS w1, w2
    ubfx w0, w1, #3, #1         ; SF_SOLIDRENDER
    ret
ON bm_support, MAYPLACE, AttachedStem, NetherFungus, NetherRoots, Stem      ; the tag the block names itself
    PRO
    mov w20, w2
    BEH x1, w1
    ldr w1, [x1, #BH_SUP]
    cbz w1, Lret0
    ldr x2, [x28, #BX_BSTR]
    add x1, x2, x1
    mov w0, #0
    bl _tag_find
    BLKOF w1, w20
    bl _tag_has
    b Lret
ON bm_cactusflower, MAYPLACE, CactusFlower
    PRO
    mov x19, x0
    GET x19
    BTAG w0, support_override_cactus_flower, Lret1
    mov x0, x19
    mov w1, #DU
    bl _bx_center
    b Lret
ON bm_lilypad, MAYPLACE, LilyPad
    PRO
    ARGS
    GETI x19, DU
    FLU w0, w0
    cbnz w0, Lret0
    BTAG w21, supports_lily_pad, Lret1
    GET x19
    mov w22, w0
    FLU w0, w22
    lsr w0, w0, #8
    cmp w0, #8
    b.ne Lret0
    BFTAG w22, supports_lily_pad, Lret1
    b Lret0
ON bm_seapickle, MAYPLACE, SeaPickle
    PRO
    ARGS
    BSTUR w21, #DU, Lret1
    mov w0, w21
    mov w1, #DU
    bl _bx_facesome
    b Lret
ON bm_seagrass, MAYPLACE, Seagrass, TallSeagrass
    PRO
    ARGS
    BNSTUR w21, #DU, Lret0
    BTAG w21, cannot_support_seagrass, Lret0
    b Lret1
ON bm_smalldrip, MAYPLACE, SmallDripleaf
    PRO
    ARGS
    BTAG w21, supports_small_dripleaf, Lret1
    GETI x19, DU
    FLU w0, w0
    cmp w0, #0x801              ; a water source
    b.ne Lret0
    mov w0, w21
    mov w1, #T_supports_vegetation
    bl _bx_tag
    b Lret

; ---------------------------------------------------------------- queries of single families
; _bx_belldir(w0 bell) -> BellBlock.getConnectedDirection. _bx_facedir(w0) -> the same of buttons and levers.
FN _bx_belldir
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w1, #K_attachment
    bl _bx_pget
    mov w1, #DU
    cmp w0, #BELL_FLOOR
    b.eq 1f
    mov w1, #DD
    cmp w0, #BELL_CEILING
    b.eq 1f
    ldr w0, [sp, #16]
    mov w1, #K_facing
    bl _bx_pget
    eor w1, w0, #1
1:  mov w0, w1
    ldp x29, x30, [sp], #32
    ret
FN _bx_facedir
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w1, #K_face
    bl _bx_pget
    mov w1, #DU
    cmp w0, #FACE_FLOOR
    b.eq 1f
    mov w1, #DD
    cmp w0, #FACE_CEILING
    b.eq 1f
    ldr w0, [sp, #16]
    mov w1, #K_facing
    bl _bx_pget
    mov w1, w0
1:  mov w0, w1
    ldp x29, x30, [sp], #32
    ret

; _bx_dirkey(w0 dir) -> w0 K_ of the property named after it. Leaf, x1.
FN _bx_dirkey
    ADR x1, bp_dirkeys
    ldrb w0, [x1, w0, uxtw]
    ret
.section __TEXT,__const
bp_dirkeys: .byte K_down, K_up, K_north, K_south, K_west, K_east, 0, 0
.text
; _bx_dirval(w0 state, w1 dir) -> w0 that property, -1 missing. _bx_dirbool: 1 when it is true.
; _bx_dirset(w0 state, w1 dir, w2 value) -> w0 state
FN _bx_dirval
    ADR x2, bp_dirkeys
    ldrb w1, [x2, w1, uxtw]
    b _bx_pget
FN _bx_dirbool
    ADR x2, bp_dirkeys
    ldrb w1, [x2, w1, uxtw]
    str x30, [sp, #-16]!
    bl _bx_pget
    ldr x30, [sp], #16
    cmp w0, #1
    cset w0, eq
    ret
FN _bx_dirset
    ADR x3, bp_dirkeys
    ldrb w1, [x3, w1, uxtw]
    b _bx_pset

; _bx_growpair(w0 state) -> w0 head block, w1 body block of a growing plant: "x" and "x_plant"
FN _bx_growpair
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    BLKOF w19, w0
    ldr x9, [x28, #BX_BEH]
    add x10, x19, x19, lsl #1
    add x9, x9, x10, lsl #4
    ldrh w10, [x9, #BH_LINK]    ; behave.py gives the other half where it knows it
    ADR x20, bp_pairs           ; {block + 1, head, body, 0}, all there after _blk_init
1:  ldrh w11, [x20]
    cbz w11, 2f
    sub w12, w11, #1
    cmp w12, w19
    b.eq 4f
    add x20, x20, #8
    b 1b
2:  add w11, w19, #1
    strh w11, [x20]
    ldr x9, [x28, #BX_BK]
    add x9, x9, x19, lsl #6
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x1, x0
    ADR x0, bp_buf
    mov x2, #100
    bl _strlcpy
    ADR x9, bp_buf
    sub x10, x0, #6             ; "_plant"
    add x10, x9, x10
    str x10, [sp, #32]
    mov x0, x10
    CSTR x1, "_plant"
    bl _strcmp
    cbnz w0, 3f
    ldr x10, [sp, #32]
    strb wzr, [x10]
3:  ADR x0, bp_buf
    bl _blk_find
    cmn w0, #1
    csel w0, w19, w0, eq
    strh w0, [x20, #2]
    ADR x0, bp_buf
    CSTR x1, "_plant"
    mov x2, #128
    bl _strlcat
    ADR x0, bp_buf
    bl _blk_find
    cmn w0, #1
    csel w0, w19, w0, eq
    strh w0, [x20, #4]
4:  ldrh w0, [x20, #2]
    ldrh w1, [x20, #4]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.zerofill __DATA,__bss,bp_pairs,64*8,3

; _bx_odds(w0 state) -> w0 ignite odds, w1 burn odds (FireBlock's table; 0 when waterlogged). Uses x2, x16, x17
FN _bx_odds
    FLGS w1, w0
    tst w1, #SF_WATERLOGGED
    b.ne 1f
    BLKOF w1, w0
    ldr x2, [x28, #BX_BK]
    add x2, x2, x1, lsl #6
    ldrh w0, [x2, #BK_FIRECATCH]
    ldrh w1, [x2, #BK_FIREBURN]
    ret
1:  mov w0, #0
    mov w1, #0
    ret
; _bx_firespot(x0 P) -> 1 when any neighbour can burn (FireBlock.isValidFireLocation)
FN _bx_firespot
    PRO
    mov x19, x0
    mov w20, #0
1:  GETN x19, w20
    bl _bx_odds
    cbnz w0, Lret1
    add w20, w20, #1
    cmp w20, #6
    b.lo 1b
    b Lret0

; _bx_scafdist(x0 P) -> 0..7 (ScaffoldingBlock.getDistance)
FN _bx_scafdist
    PRO
    mov x19, x0
    mov w21, #7
    GETI x19, DD
    mov w20, w0
    BNEB w20, scaffolding, 1f
    GP w20, distance
    mov w21, w0
    b 2f
1:  BSTUR w20, #DU, Lret0
2:  mov w22, #DN
3:  GETN x19, w22
    mov w20, w0
    BNEB w20, scaffolding, 4f
    GP w20, distance
    add w0, w0, #1
    cmp w0, w21
    csel w21, w0, w21, lt
4:  add w22, w22, #1
    cmp w22, #DE
    b.ls 3b
    mov w0, w21
    b Lret

; _bx_spelvalid(x0 P, w1 block, w2 tip) -> SpeleothemBlock.isValidSpeleothemPlacement
FN _bx_spelvalid
    PRO
    mov w20, w1
    mov w21, w2
    eor w2, w2, #1
    GETN x0, w2
    mov w22, w0
    BSTUR w22, w21, Lret1
    BLKOF w0, w22
    cmp w0, w20
    b.ne Lret0
    GP w22, vertical_direction
    cmp w0, w21
    cset w0, eq
    b Lret

; _bx_vineupd(w0 vine, x1 P) -> w0 the vine without the sides that lost their support (VineBlock.getUpdatedState)
FN _bx_vineupd
    PRO
    mov w20, w0
    mov x19, x1
    GETI x19, DU
    mov w22, w0                 ; above
    mov w0, w20
    mov w1, #DU
    bl _bx_dirbool
    cbz w0, 1f
    mov w0, w22
    mov w1, #DD                 ; as Horizon asks it: the neighbour's own up face
    bl _bx_attach
    mov w2, w0
    mov w0, w20
    mov w1, #DU
    bl _bx_dirset
    mov w20, w0
1:  mov w21, #DN
2:  mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbz w0, 3f
    mov w0, w20
    mov x1, x19
    mov w2, w21
    bl _bx_vineside
    mov w2, w0
    mov w0, w20
    mov w1, w21
    bl _bx_dirset
    mov w20, w0
3:  add w21, w21, #1
    cmp w21, #DE
    b.ls 2b
    b LretS
; _bx_vineside(w0 vine, x1 P, w2 dir) -> VineBlock.canSupportAtFace
FN _bx_vineside
    PRO
    mov w20, w0
    mov x19, x1
    mov w21, w2
    cbz w21, Lret0
    GETN x19, w21
    mov w1, w21
    bl _bx_attach
    cbnz w0, Lret1
    cmp w21, #DU
    b.eq Lret0
    GETI x19, DU
    mov w22, w0
    SAMEB w22, w20
    b.ne Lret0
    mov w0, w22
    mov w1, w21
    bl _bx_dirbool
    b Lret
; _bx_vinefaces(w0 vine) -> w0 number of attached faces
FN _bx_vinefaces
    PRO
    mov w20, w0
    mov w21, #DU
    mov w22, #0
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    add w22, w22, w0
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w0, w22
    b Lret

; ================================================================ placement (level/place.rs)
; Handler of getStateForPlacement: x19 = PC*, w20 = the block's default state, x21 = P, w22 = horizontal direction.
.macro PLC name, cls:vararg
    ON \name, PLACE, \cls
    PRO
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #PC_POS]
    ldr w22, [x19, #PC_HDIR]
.endm
; w0 = super.getStateForPlacement, -1 for null
.macro PSUP name
    mov x0, x19
    mov w1, w20
    adrp x16, \name@PAGE
    add x16, x16, \name@PAGEOFF
    mov w17, #M_PLACE
    bl _bx_super
.endm
; the same, taking null straight out and the state into w20
.macro PSUPS name
    PSUP \name
    tbnz w0, #31, Lret
    mov w20, w0
.endm
.macro PFACE wd                         ; w20 facing = wd
    mov w2, \wd
    mov w0, w20
    mov w1, #K_facing
    bl _bx_pset
    mov w20, w0
.endm

; _bx_wl(w0 state, x1 P) -> w0 state, waterlogged exactly when still water is there
FN _bx_wl
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov x0, x1
    bl _bx_get
    FLU w2, w0
    mov w1, #0x801
    cmp w2, w1
    cset w2, eq
    ldr w0, [sp, #16]
    mov w1, #K_waterlogged
    ldp x29, x30, [sp], #32
    b _bx_pset
bpl_wl:                                 ; leaves a placement with w20 waterlogged as needed
    mov w0, w20
    mov x1, x21
    bl _bx_wl
    b Lret
; bp_fullwater(x0 P) -> w0 1 when the water there has the amount of a source. bp_waterat(x0 P): any water
bp_fullwater:
    PRO
    bl _bx_get
    mov w20, w0
    BNFTAG w20, water, Lret0
    FLU w0, w20
    ubfx w0, w0, #8, #7
    cmp w0, #8
    cset w0, eq
    b Lret
FN _bx_waterat
    PRO
    bl _bx_get
    mov w20, w0
    BFTAG w20, water, Lret1
    b Lret0
; bp_axis(w0 dir) -> w0 canonical axis value: x 0, y 1, z 2. Leaf.
bp_axis:
    lsr w0, w0, #1
    add w0, w0, #1
    cmp w0, #3
    csel w0, wzr, w0, eq
    ret

PLC pl_opposite, AbstractFurnace, Beehive, CarvedPumpkin, ChiseledBookShelf, Diode, GlazedTerracotta, Loom, Stonecutter, Vault, EndPortalFrame, Lectern
    eor w2, w22, #1
    PFACE w2
    b LretS
PLC pl_repeater, Repeater
    PSUPS pl_repeater
    mov x0, x21
    mov w1, w20
    bl _bx_diode_locked
    mov w3, w0
    SP w20, locked, w3
    b LretS
PLC pl_bed, AbstractBed
    NB x23, x21, w22
    GET x23
    mov w1, w0
    mov x0, x23
    mov x2, x19
    bl _bx_replace
    cbz w0, LretN
    PFACE w22
    b LretS
PLC pl_askull, AbstractSkull
    mov x0, x21
    bl _bx_hassig
    mov w3, w0
    SP w20, powered, w3
    b LretS
PLC pl_skull, Skull
    PSUPS pl_skull
    ldr s0, [x19, #PC_ROT]
    b bpl_rot
; w20 with rotation from the angle s0
bpl_rot:
    bl bp_segment
    mov w3, w0
    SP w20, rotation, w3
    b LretS
; bp_segment(s0 degrees) -> w0 RotationSegment.convertToSegment
bp_segment:
    ldr s1, bp_seg
    fmul s0, s0, s1
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w0, s0
    and w0, w0, #15
    ret
.p2align 2
bp_seg: .float 0.044444446              ; 16/360 as f32
bp_180: .float 180.0
PLC pl_wallskull, WallSkull
    PSUPS pl_wallskull
    mov w24, #0
1:  add x9, x19, #PC_NEAR
    ldrb w23, [x9, w24, uxtw]
    cmp w23, #DN
    b.lo 2f
    eor w2, w23, #1
    PFACE w2
    NB x25, x21, w23
    GET x25
    mov w1, w0
    mov x0, x25
    mov x2, x19
    bl _bx_replace
    cbz w0, LretS
2:  add w24, w24, #1
    cmp w24, #6
    b.lo 1b
    b LretN
PLC pl_cluster, AbstractCrystalCluster, AmethystCluster, LightningRod
    ldr w2, [x19, #PC_FACE]
    PFACE w2
    b bpl_wl
PLC pl_shulker, ShulkerBox
    ldr w2, [x19, #PC_FACE]
    PFACE w2
    b LretS
PLC pl_anvil, Anvil
    CW w2, w22
    PFACE w2
    b LretS
PLC pl_bamboo, BambooStalk
    GET x21
    FLU w0, w0
    cbnz w0, LretN
    GETI x21, DD
    mov w23, w0
    BNTAG w23, supports_bamboo, LretN
    mov w24, #0
    BEQB w23, bamboo_sapling, 2f
    BNEB w23, bamboo, 1f
    GP w23, age
    cmp w0, #0
    cset w24, gt
    b 2f
1:  GETI x21, DU
    mov w23, w0
    BNEB w23, bamboo, 3f
    GP w23, age
    mov w24, w0
2:  SP w20, age, w24
    b LretS
3:  DEFN w0, bamboo_sapling
    b Lret
PLC pl_banner, Banner
    ldr s0, [x19, #PC_ROT]
    ldr s1, bp_180
    fadd s0, s0, s1
    b bpl_rot
PLC pl_standsign, StandingSign
    ldr s0, [x19, #PC_ROT]
    ldr s1, bp_180
    fadd s0, s0, s1
    bl bp_segment
    mov w3, w0
    SP w20, rotation, w3
    b bpl_wl
PLC pl_away, Barrel, Command, Dispenser, PistonBase
    ldr w2, [x19, #PC_NEAR0]
    eor w2, w2, #1
    PFACE w2
    b LretS
PLC pl_observer, Observer
    ldr w2, [x19, #PC_NEAR0]
    PFACE w2
    b LretS
PLC pl_wl, Barrier, HeavyCore, SculkSensor, SculkShrieker
    b bpl_wl
PLC pl_supwl, Chain, MangroveRoots, WaterloggedTransparent, HangingRoots
    PSUPS pl_supwl
    b bpl_wl
PLC pl_calibrated, CalibratedSculkSensor
    PSUPS pl_calibrated
    PFACE w22
    b LretS
PLC pl_coralplant, BaseCoralPlantType, Conduit
    mov x0, x21
    bl bp_fullwater
    mov w3, w0
    SP w20, waterlogged, w3
    b LretS

; Blocks on a wall: the first horizontal looking direction whose block survives.
; w23 = 1 water after, x24 = bit 0 facing towards the wall
bpl_wall:
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cmp w26, #DN
    b.lo 2f
    eor w2, w26, #1
    cmp w24, #0
    csel w2, w2, w26, eq
    PFACE w2
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, 3f
2:  add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    b LretN
3:  cbnz w23, bpl_wl
    b LretS
PLC pl_wall, WallBanner, WallTorch, ShelfMushroom, TripWireHook
    mov w23, #0
    mov w24, #0
    b bpl_wall
PLC pl_wallsign, WallSign
    mov w23, #1
    mov w24, #0
    b bpl_wall
PLC pl_wallfan, BaseCoralWallFan
    PSUPS pl_wallfan
    mov w23, #0
    mov w24, #0
    b bpl_wall
PLC pl_cocoa, Cocoa
    mov w23, #0
    mov w24, #1
    b bpl_wall
PLC pl_ladder, Ladder
    ldr w0, [x19, #PC_FLAGS]
    tbnz w0, #PCF_REPLACE, 1f
    ldr w1, [x19, #PC_FACE]
    eor w1, w1, #1
    GETN x21, w1
    mov w23, w0
    SAMEB w23, w20
    b.ne 1f
    GP w23, facing
    ldr w1, [x19, #PC_FACE]
    cmp w0, w1
    b.eq LretN
1:  mov w23, #1
    mov w24, #0
    b bpl_wall
PLC pl_redwalltorch, RedstoneWallTorch       ; where a plain wall torch would hang
    mov w23, w20
    DEFN w20, wall_torch
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cmp w26, #DN
    b.lo 2f
    eor w2, w26, #1
    PFACE w2
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, 3f
2:  add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    b LretN
3:  mov w20, w23
    eor w2, w26, #1
    PFACE w2
    b LretS
PLC pl_wallhang, WallHangingSign
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cmp w26, #DN
    b.lo 2f
    ldr w9, [x19, #PC_FACE]
    lsr w9, w9, #1
    cmp w9, w26, lsr #1
    b.eq 2f
    eor w2, w26, #1
    PFACE w2
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbz w0, 2f
    mov w0, w20
    mov x1, x21
    bl bp_hangplace
    cbnz w0, bpl_wl
2:  add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    b LretN
; bp_hangplace(w0 wall hanging sign, x1 P) -> WallHangingSignBlock.canPlace
bp_hangplace:
    PRO
    mov w20, w0
    mov x19, x1
    GP w20, facing
    mov w21, w0
    CW w22, w21
    mov w23, #2
1:  GETN x19, w22               ; the block at the sign's end
    mov w24, w0
    BNTAG w24, wall_hanging_signs, 2f
    GP w24, facing
    lsr w0, w0, #1
    cmp w0, w21, lsr #1
    b.eq Lret1
    b 3f
2:  eor w1, w22, #1
    BSTUR w24, w1, Lret1
3:  eor w22, w22, #1
    subs w23, w23, #1
    b.ne 1b
    b Lret0
; bp_from2drot(s0 yaw) -> w0 Direction.fromYRot
bp_fromyrot:
    fcvt d0, s0
    ldr d1, bp_90
    fdiv d0, d0, d1
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms x0, d0
    and w0, w0, #3
    add x1, x28, #BX_FROM2D
    ldrb w0, [x1, w0, uxtw]
    ret
.p2align 3
bp_90: .double 90.0
PLC pl_ceilhang, CeilingHangingSign
    GETI x21, DU
    mov w23, w0                 ; above
    ldr s0, [x19, #PC_ROT]
    bl bp_fromyrot
    mov w24, w0                 ; direction
    mov w0, w23
    mov w1, #DD
    bl _bx_facefull
    eor w25, w0, #1             ; attached to the middle
    ldr w1, [x19, #PC_FLAGS]
    tbz w1, #PCF_SNEAK, 1f
    mov w25, #1
    b 4f
1:  BNTAG w23, all_hanging_signs, 4f
    BNISA w23, WallHangingSign, 2f
    GP w23, facing
    b 3f
2:  GP w23, rotation
    tst w0, #3                  ; also skips -1
    b.ne 4f
    lsr w0, w0, #2              ; 0 north 1 east 2 south 3 west
    ubfiz w0, w0, #3, #2
    MOV32 w1, 0x04030502
    lsr w0, w1, w0
    and w0, w0, #7
3:  lsr w0, w0, #1
    cmp w0, w24, lsr #1
    csel w25, wzr, w25, eq
4:  SP w20, attached, w25
    cbnz w25, 5f
    eor w1, w24, #1             ; along the sign above
    add x2, x28, #BX_TO2D
    ldrb w0, [x2, w1, uxtw]
    lsl w0, w0, #2
    b 6f
5:  ldr s0, [x19, #PC_ROT]
    ldr s1, bp_180
    fadd s0, s0, s1
    bl bp_segment
6:  mov w3, w0
    SP w20, rotation, w3
    b bpl_wl
PLC pl_fire, BaseFire, Fire, SoulFire
    mov x0, x21
    bl _bx_fireat
    b Lret
PLC pl_rail, BaseRail
    cmp w22, #DW
    cset w3, hs                 ; RAIL_NS 0, RAIL_EW 1
    SP w20, shape, w3
    b bpl_wl
PLC pl_bell, Bell
    ldr w23, [x19, #PC_FACE]
    cmp w23, #DN
    b.hs 1f
    cmp w23, #DD
    mov w3, #BELL_FLOOR
    mov w4, #BELL_CEILING
    csel w3, w4, w3, eq
    SP w20, attachment, w3
    PFACE w22
    b 5f
1:  mov w24, #DN                ; the two walls of the clicked axis
    cmp w23, #DW
    mov w9, #DW
    csel w24, w9, w24, hs
    NB x0, x21, w24
    eor w1, w24, #1
    bl _bx_sturdy
    cbz w0, 2f
    eor w1, w24, #1
    NB x0, x21, w1
    mov w1, w24
    bl _bx_sturdy
2:  add w3, w0, #BELL_SINGLE
    SP w20, attachment, w3
    eor w2, w23, #1
    PFACE w2
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, LretS
    NBI x0, x21, DD
    mov w1, #DU
    bl _bx_sturdy
    eor w3, w0, #1              ; BELL_FLOOR 0, BELL_CEILING 1
    SP w20, attachment, w3
5:  mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, LretS
    b LretN
PLC pl_dripleaf, BigDripleaf
    GETI x21, DD
    mov w23, w0
    eor w24, w22, #1
    BEQB w23, big_dripleaf, 1f
    BNEB w23, big_dripleaf_stem, 2f
1:  GP w23, facing
    mov w24, w0
2:  PFACE w24
    b bpl_wl
PLC pl_campfire, Campfire
    PFACE w22
    GETI x21, DD
    bl _bx_smoke
    mov w3, w0
    SP w20, signal_fire, w3
    mov w0, w20
    mov x1, x21
    bl _bx_wl
    mov w20, w0
    GP w20, waterlogged
    eor w3, w0, #1
    SP w20, lit, w3
    b LretS
; one more of the same in one block: name, class, property, most
.macro PILE name, key, most, water, cls:vararg
    PLC \name, \cls
    GET x21
    mov w23, w0
    SAMEB w23, w20
    b.eq 1f
    PSUPS \name
.if \water
    b bpl_wl
.else
    b LretS
.endif
1:  GP w23, \key
    add w3, w0, #1
    cmp w3, #\most
    mov w4, #\most
    csel w3, w3, w4, lo
    SP w23, \key, w3
    mov w0, w23
    b Lret
.endm
PILE pl_candle, candles, 4, 1, Candle
PILE pl_pickle, pickles, 4, 1, SeaPickle
PILE pl_eggs, eggs, 4, 0, TurtleEgg
PILE pl_snow, layers, 8, 0, SnowLayer
.macro BED name, key, cls
    PLC \name, \cls
    GET x21
    mov w23, w0
    SAMEB w23, w20
    b.eq 1f
    eor w2, w22, #1
    PFACE w2
    b LretS
1:  GP w23, \key
    add w3, w0, #1
    cmp w3, #4
    mov w4, #4
    csel w3, w3, w4, lo
    SP w23, \key, w3
    mov w0, w23
    b Lret
.endm
BED pl_flowerbed, flower_amount, FlowerBed
BED pl_litter, segment_amount, LeafLitter
; bp_partner(w0 chest, x1 P, w2 dir) -> w0 facing of a single chest there that can join, -1 none
bp_partner:
    PRO
    mov w20, w0
    GETN x1, w2
    mov w21, w0
    mov w0, w20
    mov w1, w21
    bl _bx_chestcan
    cbz w0, LretN
    GP w21, type
    cmp w0, #CHEST_SINGLE
    b.ne LretN
    GP w21, facing
    b Lret
PLC pl_chest, Chest
    eor w23, w22, #1            ; facing
    mov w24, #CHEST_SINGLE
    ldr w25, [x19, #PC_FACE]
    ldr w26, [x19, #PC_FLAGS]
    tbz w26, #PCF_SNEAK, 2f
    cmp w25, #DN
    b.lo 4f
    mov w0, w20
    mov x1, x21
    eor w2, w25, #1
    bl bp_partner
    tbnz w0, #31, 4f
    lsr w1, w0, #1
    cmp w1, w25, lsr #1
    b.eq 4f
    mov w23, w0
    CCW w1, w23
    eor w2, w25, #1
    cmp w1, w2
    mov w24, #CHEST_LEFT
    mov w3, #CHEST_RIGHT
    csel w24, w3, w24, eq
    b 4f
bp_side:
2:  mov w0, w20
    mov x1, x21
    CW w2, w23
    bl bp_partner
    cmp w0, w23
    mov w9, #CHEST_LEFT
    csel w24, w9, w24, eq
    b.eq 4f
    mov w0, w20
    mov x1, x21
    CCW w2, w23
    bl bp_partner
    cmp w0, w23
    mov w9, #CHEST_RIGHT
    csel w24, w9, w24, eq
4:  PFACE w23
    SP w20, type, w24
    mov w0, w20
    mov x1, x21
    bl _bx_wl
    mov x1, x21
    bl bp_oxidized
    b Lret
; _copper_chest(LVL*, w1 x, w2 y, w3 z, w4 0..3 its weathering, + 4 waxed, w5 facing) -> w0 state: getFromCopperBlock: the
; chest that a copper block there becomes, joined to its neighbour
FN _copper_chest
    BXENTER
    mov w23, w5
    mov w24, #CHEST_SINGLE
    PK x21, w1, w2, w3
    ADR x9, bp_cchest
    ldrh w9, [x9, w4, uxtw #1]
    DEFB w20, w9
    bl bp_ccjoin
    LEAVE
bp_ccjoin:                      ; pl_chest's second half: w20 chest, x21 P, w23 facing, w24 CHEST_SINGLE
    PRO
    b bp_side
; bp_oxidized(w0 chest, x1 P) -> w0: a copper chest joining another becomes the less weathered of the two, unwaxed
; when only one was waxed
bp_oxidized:
    PRO
    mov w20, w0
    mov x19, x1
    BNISA w20, CopperChest, LretS
    GP w20, type
    cmp w0, #CHEST_SINGLE
    b.eq LretS
    mov w0, w20
    bl _bx_chestdir
    GETN x19, w0
    mov w21, w0
    BNISA w21, CopperChest, LretS
    ; place of both in the list plain, exposed, weathered, oxidized, then the same waxed
    BLKOF w0, w20
    bl bp_ccfind
    mov w22, w0
    BLKOF w0, w21
    bl bp_ccfind
    mov w23, w0
    and w1, w22, #3
    and w2, w23, #3
    cmp w1, w2
    csel w24, w22, w23, ls
    eor w3, w22, w23
    tst w3, #4
    and w4, w24, #3
    csel w24, w4, w24, ne
    ADR x9, bp_cchest
    ldrh w0, [x9, w24, uxtw #1]
    mov w1, w20
    bl _bx_like
    b Lret
bp_ccfind:                      ; w0 block -> w0 index. Leaf
    ADR x9, bp_cchest
    mov w10, #0
1:  ldrh w11, [x9, w10, uxtw #1]
    cmp w11, w0
    b.eq 2f
    add w10, w10, #1
    cmp w10, #8
    b.lo 1b
    mov w10, #0
2:  mov w0, w10
    ret
.zerofill __DATA,__bss,bp_cchest,16,3
; bp_init_place(): blocks placement finds by name
bp_init_place:
    PRO
    ADR x19, bp_ccnames
    mov w20, #0
1:  mov x0, x19
    bl bp_name
    bl _blk_find
    ADR x9, bp_cchest
    strh w0, [x9, w20, uxtw #1]
    mov x0, x19
    bl bp_next
    mov x19, x0
    add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    b Lret0
.section __TEXT,__const
bp_ccnames: .asciz "copper_chest"
    .asciz "exposed_copper_chest"
    .asciz "weathered_copper_chest"
    .asciz "oxidized_copper_chest"
    .asciz "waxed_copper_chest"
    .asciz "waxed_exposed_copper_chest"
    .asciz "waxed_weathered_copper_chest"
    .asciz "waxed_oxidized_copper_chest"
.text
PLC pl_chorus, ChorusPlant
    mov w23, #0
1:  GETN x21, w23
    mov w24, w0
    mov w25, #1
    SAMEB w24, w20
    b.eq 2f
    BEQB w24, chorus_flower, 2f
    mov w25, #0
    cbnz w23, 2f
    mov w0, w24
    mov w1, #T_supports_chorus_plant
    bl _bx_tag
    mov w25, w0
2:  mov w0, w20
    mov w1, w23
    mov w2, w25
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    b LretS
PLC pl_powder, ConcretePowder
    mov x0, x21
    bl _bx_waterat
    cbnz w0, 1f
    mov x0, x21
    bl _bx_concwater
    cbnz w0, 1f
    PSUP pl_powder
    b Lret
1:  BEH x1, w20
    ldrh w1, [x1, #BH_LINK]
    cbz w1, LretS
    sub w1, w1, #1
    DEFB w0, w1
    b Lret
PLC pl_statue, CopperGolemStatue, EnderChest
    eor w2, w22, #1
    PFACE w2
    b bpl_wl
PLC pl_shelf, Shelf
    eor w2, w22, #1
    PFACE w2
    mov x0, x21
    bl _bx_hassig
    mov w3, w0
    SP w20, powered, w3
    b bpl_wl
PLC pl_coral, Coral
    mov x0, x21
    bl _bx_coralscan
    cbnz w0, LretS
    mov w1, #40
    bl _bx_rand
    add w2, w0, #60
    mov x0, x21
    mov w1, w20
    bl _bx_ltick
    b LretS
; bp_orient(w0 front, w1 top) -> w0 place in the orientation list. Leaf.
bp_orient:
    cmp w0, #DN
    b.lo 1f
    ADR x2, bp_orients
    ldrb w0, [x2, w0, uxtw]
    ret
1:  add w0, w1, w0, lsl #3
    ADR x2, bp_orientv
    ldrb w0, [x2, w0, uxtw]
    ret
.section __TEXT,__const
bp_orients: .byte 0, 0, 10, 11, 8, 9, 0, 0      ; north_up south_up west_up east_up
bp_orientv: .byte 0, 0, 1, 2, 3, 0, 0, 0        ; down_ east north south west
            .byte 0, 0, 5, 6, 7, 4, 0, 0        ; up_
.text
PLC pl_crafter, Crafter
    ldr w0, [x19, #PC_NEAR0]
    eor w0, w0, #1
    mov w1, w22                 ; facing up: top towards the player's view
    eor w2, w22, #1
    cmp w0, #DD
    csel w1, w2, w1, eq
    bl bp_orient
    mov w3, w0
    SP w20, orientation, w3
    mov x0, x21
    bl _bx_hassig
    mov w3, w0
    SP w20, triggered, w3
    b LretS
PLC pl_jigsaw, Jigsaw
    ldr w0, [x19, #PC_FACE]
    eor w1, w22, #1
    bl bp_orient
    mov w3, w0
    SP w20, orientation, w3
    b LretS
PLC pl_pillar, RotatedPillar, InfestedRotatedPillar
    ldr w0, [x19, #PC_FACE]
    bl bp_axis
    mov w3, w0
    SP w20, axis, w3
    b LretS
PLC pl_heart, CreakingHeart
    ldr w0, [x19, #PC_FACE]
    bl bp_axis
    mov w3, w0
    SP w20, axis, w3
    mov w0, w20
    mov x1, x21
    bl _bx_heart
    b Lret
PLC pl_pot, DecoratedPot
    PFACE w22
    b bpl_wl
; bp_abovefree(x0 PC) -> 1 when the block above fits in the world and can be replaced
bp_abovefree:
    PRO
    mov x19, x0
    ldr x21, [x19, #PC_POS]
    UNP x21
    ldr x9, [x28, #BX_LVL]
    ldp w10, w11, [x9, #LVL_DMINY]
    add w10, w10, w11
    sub w10, w10, #1
    cmp w2, w10
    b.ge Lret0
    NBI x22, x21, DU
    GET x22
    mov w1, w0
    mov x0, x22
    mov x2, x19
    bl _bx_replace
    b Lret
PLC pl_door, Door
    mov x0, x19
    bl bp_abovefree
    cbz w0, LretN
    mov x0, x21
    bl _bx_hassig
    cbnz w0, 1f
    NBI x0, x21, DU
    bl _bx_hassig
1:  mov w23, w0
    SP w20, powered, w23
    SP w20, open, w23
    PFACE w22
    mov x0, x19
    bl bp_hinge
    mov w3, w0
    SP w20, hinge, w3
    SP w20, half, #HALF_LOWER
    b LretS
; bp_hinge(x0 PC) -> w0 DoorBlock.getHinge
bp_hinge:
    PRO
    mov x19, x0
    ldr x21, [x19, #PC_POS]
    ldr w22, [x19, #PC_HDIR]
    mov w24, #0                 ; balance
    mov w25, #0                 ; bit 0 door on the left, bit 1 on the right
    CCW w23, w22
    mov w26, #0
1:  GETN x21, w23
    mov w27, w0
    FLGS w1, w27
    and w1, w1, #SF_FULLCOLL
    lsr w1, w1, #1
    str w1, [sp, #-16]!
    NBI x9, x21, DU
    GETN x9, w23
    FLGS w1, w0
    and w1, w1, #SF_FULLCOLL
    ldr w2, [sp], #16
    add w1, w2, w1, lsr #1
    cmp w26, #0
    cneg w1, w1, eq
    add w24, w24, w1
    BNISA w27, Door, 2f
    GP w27, half
    cmp w0, #HALF_LOWER
    b.ne 2f
    mov w1, #1
    lsl w1, w1, w26
    orr w25, w25, w1
2:  eor w23, w23, #1
    add w26, w26, #1
    cmp w26, #2
    b.lo 1b
    cmp w25, #1
    b.eq 8f
    cmp w24, #0
    b.gt 8f
    cmp w25, #2
    b.eq 9f
    cmp w24, #0
    b.lt 9f
    UNP x21                     ; where in the block it was clicked
    scvtf d0, w1
    scvtf d1, w3
    ldr d2, [x19, #PC_HIT]
    ldr d3, [x19, #PC_HIT+16]
    fsub d2, d2, d0
    fsub d3, d3, d1
    fmov d4, #0.5
    cmp w22, #DW
    fcsel d2, d3, d2, hs        ; z when facing west or east
    fcmp d2, d4
    b.eq 9f
    cset w0, gt                 ; beyond the middle
    ; west and south want beyond the middle for a left hinge, east and north before it
    cmp w22, #DW
    ccmp w22, #DS, #4, ne
    cset w1, eq
    cmp w0, w1
    b.eq 9f
8:  mov w0, #HINGE_RIGHT
    b Lret
9:  mov w0, #HINGE_LEFT
    b Lret
PLC pl_double, DoublePlant
    mov x0, x19
    bl bp_abovefree
    cbz w0, LretN
    PSUP pl_double
    b Lret
PLC pl_plain, PitcherCrop
    b LretS
PLC pl_smalldrip, SmallDripleaf
    PSUPS pl_smalldrip
    eor w2, w22, #1
    PFACE w2
    mov x0, x21
    bl _bx_waterat
    mov w3, w0
    SP w20, waterlogged, w3
    b LretS
PLC pl_tallsea, TallSeagrass
    PSUPS pl_tallsea
    NBI x0, x21, DU
    bl bp_fullwater
    cbz w0, LretN
    b LretS
PLC pl_ghast, DriedGhast
    PSUPS pl_ghast
    eor w2, w22, #1
    PFACE w2
    b bpl_wl
PLC pl_endrod, EndRod
    ldr w23, [x19, #PC_FACE]
    eor w1, w23, #1
    GETN x21, w1
    mov w24, w0
    SAMEB w24, w20
    b.ne 1f
    GP w24, facing
    cmp w0, w23
    b.ne 1f
    eor w23, w23, #1
1:  PFACE w23
    b LretS
PLC pl_faceatt, FaceAttachedHorizontalDirectional
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cmp w26, #DN
    b.hs 2f
    mov w3, #FACE_FLOOR
    mov w4, #FACE_CEILING
    cmp w26, #DU
    csel w3, w4, w3, eq
    SP w20, face, w3
    PFACE w22
    b 3f
2:  SP w20, face, #FACE_WALL
    eor w2, w26, #1
    PFACE w2
3:  mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, LretS
    add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    b LretN
PLC pl_farmland, Farmland
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbz w0, 1f
    PSUP pl_farmland
    b Lret
1:  BEH x1, w20
    ldrh w1, [x1, #BH_LINK]
    cbz w1, 2f
    sub w1, w1, #1
    DEFB w0, w1
    b Lret
2:  DEFN w0, dirt
    b Lret
PLC pl_path, Path
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbz w0, 2b
    PSUP pl_path
    b Lret
PLC pl_fence, Fence
    mov w24, w20
    PSUPS pl_fence
    mov w23, #DN
1:  GETN x21, w23
    mov w1, w0
    mov w0, w24
    eor w2, w23, #1
    bl _bx_fenceconn
    mov w2, w0
    mov w0, w20
    mov w1, w23
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #DE
    b.ls 1b
    b bpl_wl
PLC pl_bars, IronBars
    mov w23, #DN
1:  GETN x21, w23
    eor w1, w23, #1
    bl _bx_barsconn
    mov w2, w0
    mov w0, w20
    mov w1, w23
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #DE
    b.ls 1b
    b bpl_wl
PLC pl_wallblock, Wall
    ADR x23, _bx_horiz          ; north, east, south, west: bits 0 to 3
    mov w24, #0
    mov w25, #0
1:  ldrb w26, [x23, w25, uxtw]
    GETN x21, w26
    eor w1, w26, #1
    bl _bx_wallconn
    lsl w0, w0, w25
    orr w24, w24, w0
    add w25, w25, #1
    cmp w25, #4
    b.lo 1b
    GETI x21, DU
    mov w2, w0
    mov w0, w20
    NBI x1, x21, DU
    mov w3, w24
    bl _bx_wallshape
    mov w20, w0
    b bpl_wl
PLC pl_gate, FenceGate
    PFACE w22
    mov x0, x21
    bl _bx_hassig
    mov w23, w0
    SP w20, open, w23
    SP w20, powered, w23
    CW w23, w22
    GETN x21, w23
    mov w1, #T_walls
    bl _bx_tag
    cbnz w0, 1f
    eor w23, w23, #1
    GETN x21, w23
    mov w1, #T_walls
    bl _bx_tag
1:  mov w3, w0
    SP w20, in_wall, w3
    b LretS
PLC pl_growing, GrowingPlant
    BEH x1, w20
    ldrb w1, [x1, #BH_FLAGS]
    tst w1, #1<<BF_GROWDOWN
    mov w2, #DU
    csel w2, wzr, w2, ne
    GETN x21, w2
    mov w23, w0
    mov w0, w20
    bl _bx_growpair
    mov w24, w1
    BLKOF w2, w23
    cmp w2, w0
    ccmp w2, w1, #4, ne
    b.eq 1f
    BNISA w20, GrowingPlantHead, LretS
    mov w1, #25
    bl _bx_rand
    mov w3, w0
    SP w20, age, w3
    b LretS
1:  DEFB w0, w24
    b Lret
PLC pl_inwater, Kelp, Seagrass
    mov x0, x21
    bl bp_fullwater
    cbz w0, LretN
    PSUP pl_inwater
    b Lret
PLC pl_hopper, Hopper
    ldr w2, [x19, #PC_FACE]
    eor w2, w2, #1
    cmp w2, #DN
    csel w2, wzr, w2, lo
    PFACE w2
    b LretS
PLC pl_hugemush, HugeMushroom
    mov w23, #0
1:  GETN x21, w23
    mov w24, w0
    SAMEB w24, w20
    cset w2, ne
    mov w0, w20
    mov w1, w23
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    b LretS
PLC pl_lantern, Lantern
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cmp w26, #DU
    b.hi 2f
    SP w20, hanging, w26        ; up 1
    mov x0, x21
    mov w1, w20
    bl _bx_survive
    cbnz w0, bpl_wl
2:  add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    b LretN
PLC pl_leaves, Leaves
    SP w20, persistent, #1
    mov w23, #7
    mov w24, #0
1:  GETN x21, w24
    bl _bx_leafdist
    add w0, w0, #1
    cmp w0, w23
    csel w23, w0, w23, lt
    add w24, w24, #1
    cmp w24, #6
    b.lo 1b
    SP w20, distance, w23
    b bpl_wl
PLC pl_propagule, MangrovePropagule
    PSUPS pl_propagule
    SP w20, age, #4
    b bpl_wl
PLC pl_mossy, MossyCarpet
    mov w0, w20
    mov x1, x21
    mov w2, #1
    bl _bx_mossyupd
    b Lret
PLC pl_multiface, Multiface
    GET x21
    mov w23, w0                 ; what is there now
    SAMEB w23, w20
    cset w24, eq
    b.ne 1f
    mov w20, w23
    b 2f
1:  mov w0, w20
    mov x1, x21
    bl _bx_wl
    mov w20, w0
2:  mov w25, #0
3:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cbz w24, 4f
    mov w0, w23
    mov w1, w26
    bl _bx_dirbool
    cbnz w0, 5f
4:  GETN x21, w26
    mov w1, w26
    bl _bx_attach
    cbz w0, 5f
    mov w0, w20
    mov w1, w26
    mov w2, #1
    bl _bx_dirset
    b Lret
5:  add w25, w25, #1
    cmp w25, #6
    b.lo 3b
    b LretN
PLC pl_note, Note
    mov x0, x21
    mov w1, w20
    bl _bx_instrument
    b Lret
PLC pl_lamp, RedstoneLamp
    mov x0, x21
    bl _bx_hassig
    mov w3, w0
    SP w20, lit, w3
    b LretS
PLC pl_wire, RedstoneWire
    mov w0, #0
    bl _bx_wirecross
    mov x1, x21
    bl _bx_wireconn
    b Lret
PLC pl_scaffold, Scaffolding
    mov x0, x21
    bl _bx_scafdist
    mov w23, w0
    SP w20, distance, w23
    cbz w23, 1f
    GETI x21, DD
    mov w23, #1
    BNEB w0, scaffolding, 1f
    mov w23, #0
1:  SP w20, bottom, w23
    b bpl_wl
; bp_lowhalf(x0 PC) -> w0 1 when a slab or stair goes into the lower half
bp_lowhalf:
    ldr w1, [x0, #PC_FACE]
    cbz w1, 1f
    cmp w1, #DU
    b.eq 2f
    ldr x2, [x0, #PC_POS]
    and x2, x2, #0xfff
    sub w2, w2, #2048
    scvtf d0, w2
    ldr d1, [x0, #PC_HIT+8]
    fsub d1, d1, d0
    fmov d0, #0.5
    fcmp d1, d0
    b.ls 2f
1:  mov w0, #0
    ret
2:  mov w0, #1
    ret
PLC pl_slab, Slab
    GET x21
    mov w23, w0
    SAMEB w23, w20
    b.ne 1f
    SP w23, type, #SLAB_DOUBLE
    SP w23, waterlogged, #0
    mov w0, w23
    b Lret
1:  mov x0, x19
    bl bp_lowhalf
    mov w3, w0                  ; SLAB_BOTTOM 1, SLAB_TOP 0
    SP w20, type, w3
    b bpl_wl
PLC pl_stair, Stair
    PFACE w22
    mov x0, x19
    bl bp_lowhalf
    mov w3, w0                  ; HALF_BOTTOM 1, HALF_TOP 0
    SP w20, half, w3
    mov w0, w20
    mov x1, x21
    bl _bx_stairs
    mov w3, w0
    SP w20, shape, w3
    b bpl_wl
PLC pl_trapdoor, TrapDoor
    ldr w23, [x19, #PC_FACE]
    ldr w9, [x19, #PC_FLAGS]
    tbnz w9, #PCF_REPLACE, 1f
    cmp w23, #DN
    b.lo 1f
    PFACE w23
    mov x0, x19
    bl bp_lowhalf               ; on a side face: by the height of the click
    mov w3, w0
    b 2f
1:  eor w2, w22, #1
    PFACE w2
    cmp w23, #DU
    cset w3, eq
2:  SP w20, half, w3
    mov x0, x21
    bl _bx_hassig
    cbz w0, bpl_wl
    SP w20, open, #1
    SP w20, powered, #1
    b bpl_wl
PLC pl_snowy, Snowy
    GETI x21, DU
    mov w1, #T_snow
    bl _bx_tag
    mov w3, w0
    SP w20, snowy, w3
    b LretS
PLC pl_speleothem, Speleothem
    ldr w9, [x19, #PC_FLAGS]
    tbnz w9, #PCF_DIRECT, LretN
    ldr s0, [x19, #PC_PITCH]
    fcmp s0, #0.0
    cset w23, pl                ; looking down or level: the tip points up. NaN too, as in Java
    BLKOF w24, w20
    mov x0, x21
    mov w1, w24
    mov w2, w23
    bl _bx_spelvalid
    cbnz w0, 1f
    eor w23, w23, #1
    mov x0, x21
    mov w1, w24
    mov w2, w23
    bl _bx_spelvalid
    cbz w0, LretN
1:  SP w20, vertical_direction, w23
    mov w0, w24
    mov x1, x21
    mov w2, w23
    ldr w3, [x19, #PC_FLAGS]
    ubfx w3, w3, #PCF_SNEAK, #1
    eor w3, w3, #1
    bl _bx_spelthick
    mov w3, w0
    SP w20, thickness, w3
    b bpl_wl
PLC pl_icicle, Icicle
    PSUPS pl_icicle
    GP w20, vertical_direction
    eor w1, w0, #1              ; is the block at its base another one?
    GETN x21, w1
    mov w23, w0
    SAMEB w23, w20
    cset w3, ne
    SP w20, attached, w3
    b LretS
PLC pl_tripwire, TripWire
    mov w23, #DN
1:  GETN x21, w23
    mov w1, w23
    bl _bx_tripconn
    mov w2, w0
    mov w0, w20
    mov w1, w23
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #DE
    b.ls 1b
    b LretS
PLC pl_vine, Vine
    GET x21
    mov w23, w0
    SAMEB w23, w20
    cset w24, eq
    csel w20, w23, w20, eq
    mov w25, #0
1:  add x9, x19, #PC_NEAR
    ldrb w26, [x9, w25, uxtw]
    cbz w26, 3f
    cbz w24, 2f
    mov w0, w23
    mov w1, w26
    bl _bx_dirbool
    cbnz w0, 3f
2:  mov w0, w20
    mov x1, x21
    mov w2, w26
    bl _bx_vineside
    cbz w0, 3f
    mov w0, w20
    mov w1, w26
    mov w2, #1
    bl _bx_dirset
    b Lret
3:  add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    cbnz w24, LretS
    b LretN
PLC pl_sulfur, PotentSulfur
    mov w0, w20
    mov x1, x21
    bl _bx_sulfur
    b Lret

; ---------------------------------------------------------------- canBeReplaced: x0 P, w1 state, x2 PC*
; bp_itemis(w0 state, x1 PC) -> 1 when the item in hand is that block's own item. Uses x2, x16, x17
bp_itemis:
    BLKOF w2, w0
bp_itemisb:                     ; w2 block
    ldr w0, [x1, #PC_ITEM]
    cbz w0, 1f
    ldr x16, [x28, #BX_BK]
    add x16, x16, x2, lsl #6
    ldrh w2, [x16, #BK_ITEM]
    cmp w0, w2
    cset w0, eq
1:  ret
ON rp_block, REPLACE, Block
    FLGS w3, w1
    tst w3, #SF_REPLACEABLE
    b.eq 1f
    str x30, [sp, #-16]!
    mov w0, w1
    mov x1, x2
    bl bp_itemis
    eor w0, w0, #1
    ldr x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; more of the same fit in, up to 4
.macro RPILE name, key, cls
    ONF \name, REPLACE, \cls
    ldr w0, [x21, #PC_FLAGS]
    tbnz w0, #PCF_SNEAK, rp_default
    mov w0, w20
    mov x1, x21
    bl bp_itemis
    cbz w0, rp_default
    GP w20, \key
    cmp w0, #4
    b.lt Lret1
    b rp_default
.endm
rp_default:
    mov w1, w20
    mov x2, x21
    bl rp_block
    b Lret
RPILE rp_candle, candles, Candle
RPILE rp_pickle, pickles, SeaPickle
RPILE rp_eggs, eggs, TurtleEgg
RPILE rp_flowerbed, flower_amount, FlowerBed
RPILE rp_litter, segment_amount, LeafLitter
ONF rp_plantbody, REPLACE, GrowingPlantBody
    mov w1, w20
    mov x2, x21
    bl rp_block
    cbz w0, Lret0
    mov w0, w20
    bl _bx_growpair
    mov w2, w0
    mov x1, x21
    bl bp_itemisb
    eor w0, w0, #1
    b Lret
ONF rp_multiface, REPLACE, Multiface
    mov w0, w20
    mov x1, x21
    bl bp_itemis
    cbz w0, Lret1
    mov w22, #0
1:  mov w0, w20
    mov w1, w22
    bl _bx_dirbool
    cbz w0, Lret1
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    b Lret0
ON rp_never, REPLACE, PitcherCrop
    mov w0, #0
    ret
ON rp_scaffold, REPLACE, Scaffolding
    mov w0, w1
    mov x1, x2
    b bp_itemis
ONF rp_slab, REPLACE, Slab
    GP w20, type
    mov w22, w0
    cmp w22, #SLAB_DOUBLE
    b.eq Lret0
    mov w0, w20
    mov x1, x21
    bl bp_itemis
    cbz w0, Lret0
    ldr w1, [x21, #PC_FLAGS]
    tbz w1, #PCF_REPLACE, Lret1
    ldr w23, [x21, #PC_FACE]
    ldr x2, [x21, #PC_HITPOS]
    and x2, x2, #0xfff
    sub w2, w2, #2048
    scvtf d0, w2
    ldr d1, [x21, #PC_HIT+8]
    fsub d1, d1, d0
    fmov d0, #0.5
    fcmp d1, d0
    cset w1, gt                 ; upper half clicked
    cmp w23, #DN
    b.hs 1f
    cmp w22, #SLAB_BOTTOM       ; from above onto a lower slab, from below onto an upper one
    cset w0, eq
    cmp w0, w23
    cset w0, eq
    b Lret
1:  cmp w22, #SLAB_BOTTOM
    cset w0, eq
    cmp w0, w1
    cset w0, eq
    b Lret
ONF rp_snow, REPLACE, SnowLayer
    GP w20, layers
    mov w22, w0
    mov w0, w20
    mov x1, x21
    bl bp_itemis
    cmp w0, #0
    ccmp w22, #8, #2, ne
    b.hs 1f                     ; not snow in hand, or full
    ldr w1, [x21, #PC_FLAGS]
    tbz w1, #PCF_REPLACE, Lret1
    ldr w1, [x21, #PC_FACE]
    cmp w1, #DU
    cset w0, eq
    b Lret
1:  cmp w22, #1
    cset w0, eq
    b Lret
ONF rp_vine, REPLACE, Vine
    ldr x0, [x21, #PC_POS]
    bl _bx_get
    mov w22, w0
    SAMEB w22, w20
    b.ne rp_default
    mov w0, w22
    bl _bx_vinefaces
    cmp w0, #5
    cset w0, lt
    b Lret

; ---------------------------------------------------------------- the item's part
; bp_near(x0 PC): fills PC_NEAR0, PC_NEAR, PC_HDIR and PC_ROT from yaw and pitch or the direction
; (Direction.orderedByNearest, BlockPlaceContext and DirectionalPlaceContext)
bp_near:
    PRO 48
    mov x19, x0
    ldr w20, [x19, #PC_FLAGS]
    tbnz w20, #PCF_DIRECT, 7f
    ldr s0, [x19, #PC_YAW]
    str s0, [x19, #PC_ROT]
    bl bp_fromyrot
    str w0, [x19, #PC_HDIR]
    ldr s0, [x19, #PC_PITCH]
    ldr s1, bp_rad
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [sp]
    bl _jm_sin
    str s0, [sp, #16]
    ldr d0, [sp]
    bl _jm_cos
    str s0, [sp, #20]
    ldr s0, [x19, #PC_YAW]
    fneg s0, s0
    ldr s1, bp_rad
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [sp]
    bl _jm_sin
    str s0, [sp, #24]
    ldr d0, [sp]
    bl _jm_cos
    ldr s3, [sp, #24]           ; yaw sine
    ldp s1, s2, [sp, #16]       ; pitch sine, cosine
    mov w21, #DW                ; ax
    fcmp s3, #0.0
    cinc w21, w21, gt
    fneg s4, s3
    fcsel s3, s3, s4, gt        ; x by yaw
    mov w22, #DD                ; ay
    fcmp s1, #0.0
    cinc w22, w22, mi
    fneg s4, s1
    fcsel s1, s4, s1, mi        ; y
    mov w23, #DN                ; az
    fcmp s0, #0.0
    cinc w23, w23, gt
    fneg s4, s0
    fcsel s0, s0, s4, gt        ; z by yaw
    fmul s5, s3, s2             ; x
    fmul s6, s0, s2             ; z
    fcmp s3, s0
    b.gt 1f
    ; z is the larger
    fcmp s1, s6
    b.gt 2f
    fcmp s5, s1
    b.gt 3f
    mov w0, w23                 ; z y x
    mov w1, w22
    mov w2, w21
    b 6f
2:  mov w0, w22                 ; y z x
    mov w1, w23
    mov w2, w21
    b 6f
3:  mov w0, w23                 ; z x y
    mov w1, w21
    mov w2, w22
    b 6f
1:  fcmp s1, s5
    b.gt 4f
    fcmp s6, s1
    b.gt 5f
    mov w0, w21                 ; x y z
    mov w1, w22
    mov w2, w23
    b 6f
4:  mov w0, w22                 ; y x z
    mov w1, w21
    mov w2, w23
    b 6f
5:  mov w0, w21                 ; x z y
    mov w1, w23
    mov w2, w22
6:  add x9, x19, #PC_NEAR
    str w0, [x19, #PC_NEAR0]
    strb w0, [x9]
    strb w1, [x9, #1]
    strb w2, [x9, #2]
    eor w2, w2, #1
    eor w1, w1, #1
    eor w0, w0, #1
    strb w2, [x9, #3]
    strb w1, [x9, #4]
    strb w0, [x9, #5]
    b Lret0
7:  ldr w1, [x19, #PC_DIR]
    str wzr, [x19, #PC_NEAR0]
    cmp w1, #DN
    mov w2, #DN
    csel w2, w1, w2, hs
    str w2, [x19, #PC_HDIR]
    add x2, x28, #BX_TO2D
    ldrsb w2, [x2, w1, uxtw]
    mov w3, #90
    mul w2, w2, w3
    scvtf s0, w2
    str s0, [x19, #PC_ROT]
    ADR x2, bp_dirnear
    ldr x2, [x2, w1, uxtw #3]
    str x2, [x19, #PC_NEAR]     ; 6 bytes and two spare
    b Lret0
.p2align 2
bp_rad: .float 0.017453292              ; PI/180 as f32
.section __TEXT,__const
.p2align 3
bp_dirnear:                             ; by direction (DirectionalPlaceContext.getNearestLookingDirections)
    .byte DD, DN, DE, DS, DW, DU, 0, 0
    .byte DD, DU, DN, DE, DS, DW, 0, 0
    .byte DD, DN, DE, DW, DU, DS, 0, 0
    .byte DD, DS, DE, DW, DU, DN, 0, 0
    .byte DD, DW, DS, DU, DN, DE, 0, 0
    .byte DD, DE, DS, DU, DN, DW, 0, 0
.text
; the clicked face's opposite comes first unless the clicked block is replaced
bp_nearfix:                             ; x0 PC. Leaf
    ldr w1, [x0, #PC_FLAGS]
    tbnz w1, #PCF_DIRECT, 9f
    tbnz w1, #PCF_REPLACE, 9f
    ldr w1, [x0, #PC_FACE]
    eor w1, w1, #1
    add x2, x0, #PC_NEAR
    mov w3, #0
1:  ldrb w4, [x2, w3, uxtw]
    cmp w4, w1
    b.eq 2f
    add w3, w3, #1
    cmp w3, #6
    b.lo 1b
    ret
2:  cbz w3, 9f
    sub w3, w3, #1
    ldrb w4, [x2, w3, uxtw]
    add w5, w3, #1
    strb w4, [x2, w5, uxtw]
    b 2b
9:  ret
; the loop above ends with place 0 free
bp_nearput:
    ldr w1, [x0, #PC_FLAGS]
    tbnz w1, #PCF_DIRECT, 9b
    tbnz w1, #PCF_REPLACE, 9b
    ldr w1, [x0, #PC_FACE]
    eor w1, w1, #1
    strb w1, [x0, #PC_NEAR]
    ret

; _bx_resolve(x0 PC*) with HITPOS, HIT, FACE, FLAGS, YAW/PITCH or DIR, ITEM set -> w0 1 when it may be placed
; (BlockPlaceContext constructor and canPlace); fills the rest
FN _bx_resolve
    PRO
    mov x19, x0
    bl bp_near
    ldr x20, [x19, #PC_HITPOS]
    str x20, [x19, #PC_POS]
    ldr w21, [x19, #PC_FLAGS]
    orr w21, w21, #1<<PCF_REPLACE
    str w21, [x19, #PC_FLAGS]
    GET x20
    mov w1, w0
    mov x0, x20
    mov x2, x19
    bl _bx_replace
    cbnz w0, Lret1
    and w21, w21, #~(1<<PCF_REPLACE)
    str w21, [x19, #PC_FLAGS]
    tbnz w21, #PCF_DIRECT, Lret0
    ldr w1, [x19, #PC_FACE]
    NB x20, x20, w1
    str x20, [x19, #PC_POS]
    mov x0, x19
    bl bp_nearfix
    mov x0, x19
    bl bp_nearput
    GET x20
    mov w1, w0
    mov x0, x20
    mov x2, x19
    bl _bx_replace
    b Lret

; bp_stateof(w0 block, x1 PC) -> Block.getStateForPlacement, -1 null
bp_stateof:
    mov w2, w0
    mov x0, x1
    DEFB w1, w2
    b _bx_place

; bp_scaffold(x0 PC) -> 1, moving the context along the scaffolding that was clicked
; (ScaffoldingBlockItem.updatePlacementContext)
bp_scaffold:
    PRO
    mov x19, x0
    ldr x21, [x19, #PC_POS]
    GET x21
    BEQB w0, scaffolding, 1f
    mov x0, x21
    bl _bx_scafdist
    cmp w0, #7
    cset w0, ne
    b Lret
1:  ldr w22, [x19, #PC_FACE]
    ldr w9, [x19, #PC_FLAGS]
    tbz w9, #PCF_SNEAK, 2f
    ubfx w1, w9, #PCF_INSIDE, #1
    eor w22, w22, w1
    b 3f
2:  cmp w22, #DU
    mov w22, #DU
    ldr w1, [x19, #PC_HDIR]
    csel w22, w1, w22, eq
3:  mov w23, #0
    NB x21, x21, w22
4:  mov x0, x21
    bl _bx_inworld
    cbnz w0, 5f
    UNP x21                     ; above the world: the player is told
    ldr x9, [x28, #BX_LVL]
    ldp w10, w11, [x9, #LVL_DMINY]
    add w10, w10, w11
    cmp w2, w10
    b.lt Lret0
    ADR x9, _place_limit
    sub w10, w10, #1
    str w10, [x9]
    b Lret0
5:  GET x21
    mov w24, w0
    BEQB w24, scaffolding, 6f
    mov x0, x21
    mov w1, w24
    mov x2, x19
    bl _bx_replace
    cbz w0, Lret0
    str x21, [x19, #PC_POS]
    str x21, [x19, #PC_HITPOS]
    str w22, [x19, #PC_FACE]
    ldr w9, [x19, #PC_FLAGS]
    orr w9, w9, #1<<PCF_REPLACE
    and w9, w9, #~(1<<PCF_INSIDE)
    str w9, [x19, #PC_FLAGS]
    b Lret1                     ; the hit point is not read again for scaffolding
6:  NB x21, x21, w22
    cmp w22, #DN
    cinc w23, w23, hs
    cmp w23, #7
    b.lo 4b
    b Lret0

; bp_choose(x0 PC*) -> w0 state to place or -1 (BlockItem.getPlacementState and its overrides)
bp_choose:
    PRO
    mov x19, x0
    ldr w0, [x19, #PC_ITEM]
    ldr w1, [x28, #BX_NI]
    cmp w0, w1
    b.hs LretN
    ldr x1, [x28, #BX_ITB]
    add x22, x1, w0, uxtw #3
    ldrh w23, [x22, #IB_BLOCK]
    cbz w23, LretN
    sub w23, w23, #1
    mov x0, x19
    bl _bx_resolve
    cbz w0, LretN
    ldrb w24, [x22, #IB_KIND]
    cmp w24, #IBK_SCAFFOLD
    b.ne 1f
    mov x0, x19
    bl bp_scaffold
    cbz w0, LretN
1:  ldrb w1, [x22, #IB_MASTER]
    cbz w1, 2f
    ldr w1, [x19, #PC_FLAGS]
    tbz w1, #PCF_MASTER, LretN
2:  cmp w24, #IBK_WALL
    b.eq 5f
    cmp w24, #IBK_HANGING
    b.eq 5f
    mov w0, w23
    mov x1, x19
    bl bp_stateof
    tbnz w0, #31, Lret
    mov w20, w0
    cmp w24, #IBK_SCAFFOLD
    b.eq 8f
    ldr x0, [x19, #PC_POS]
    mov w1, w20
    bl _bx_survive
    cbz w0, LretN
    b 8f
    ; a standing and a wall block: the first looking direction that works
5:  mov w25, #-1                ; the wall block's state
    ldrh w0, [x22, #IB_WALL]
    cbz w0, 6f
    sub w0, w0, #1
    mov x1, x19
    bl bp_stateof
    mov w25, w0
6:  ldrb w26, [x22, #IB_ATTACH]
    cmp w26, #255
    csel w26, wzr, w26, eq
    mov w27, #0
7:  add x9, x19, #PC_NEAR
    ldrb w21, [x9, w27, uxtw]
    eor w1, w26, #1
    cmp w21, w1
    b.eq 9f
    mov w20, w25
    cmp w21, w26
    b.ne 10f
    mov w0, w23
    mov x1, x19
    bl bp_stateof
    mov w20, w0
10: tbnz w20, #31, 9f
    cmp w24, #IBK_HANGING
    b.ne 11f
    BNISA w20, WallHangingSign, 11f
    mov w0, w20
    ldr x1, [x19, #PC_POS]
    bl bp_hangplace
    cbz w0, 9f
11: ldr x0, [x19, #PC_POS]
    mov w1, w20
    bl _bx_survive
    cbnz w0, 8f
9:  add w27, w27, #1
    cmp w27, #6
    b.lo 7b
    b LretN
8:  FXP UNOBSTRUCTED, LretS
    mov x9, x16
    ldr x10, [x19, #PC_POS]
    UNP x10
    mov w4, w20
    ldr x0, [x28, #BX_LVL]
    blr x9
    cbz w0, LretN
    b LretS

; bp_companion(x0 P, w1 state) -> x0 P of the second half, w1 its state; w1 = -1 for blocks without one
bp_companion:
    PRO
    mov x19, x0
    mov w20, w1
    BNISA w20, AbstractBed, 1f
    GP w20, facing
    NB x19, x19, w0
    SP w20, part, #PART_HEAD
    b 9f
1:  BNISA w20, Door, 2f
    SP w20, half, #HALF_UPPER
    NBI x19, x19, DU
    b 9f
2:  BNISA w20, DoublePlant, 8f
    BISA w20, PitcherCrop, 8f
    BNISA w20, SmallDripleaf, 3f
    GP w20, facing
    mov w21, w0
    BLKOF w1, w20
    DEFB w20, w1
    PFACE w21
    b 4f
3:  BLKOF w1, w20
    DEFB w20, w1
4:  SP w20, half, #HALF_UPPER
    NBI x19, x19, DU
    mov x0, x19
    bl _bx_waterat
    mov w3, w0
    SP w20, waterlogged, w3
9:  mov x0, x19
    mov w1, w20
    b Lret
8:  mov w1, #-1
    b Lret

; _bx_setplacedby(x0 P, w1 state): Block.setPlacedBy
FN _bx_setplacedby
    PRO
    mov x19, x0
    mov w20, w1
    bl bp_companion
    tbnz w1, #31, 1f
    str x0, [x28, #BX_COMPAN]
    mov w2, #3
    bl _bx_set
    str xzr, [x28, #BX_COMPAN]
    b Lret
1:  mov x0, x19
    mov w1, w20
    mov x2, #0
    bl _bx_setplaced
    b Lret
ONF sp_crafter, SETPLACED, Crafter
    GP w20, triggered
    cmp w0, #1
    b.ne Lret
    mov x0, x19
    mov w1, w20
    mov w2, #4
    bl _bx_ltick
    b Lret
ONF sp_diode, SETPLACED, Diode
    mov x0, x19
    mov w1, w20
    bl _bx_diode_on
    cbz w0, Lret
    mov x0, x19
    mov w1, w20
    mov w2, #1
    bl _bx_ltick
    b Lret
ONF sp_ghast, SETPLACED, DriedGhast
    FLGS w9, w20
    tst w9, #SF_WATERLOGGED
    mov w1, #SND_block_dried_ghast_place
    mov w2, #SND_block_dried_ghast_place_in_water
    csel w1, w2, w1, ne
    mov x0, x19
    bl _bx_snd
    b Lret
ONF sp_skull, SETPLACED, AbstractSkull
    BEQB w20, wither_skeleton_skull, 1f
    BNEB w20, wither_skeleton_wall_skull, Lret
1:  mov x0, x19
    mov w1, w20
    mov w2, #NF_WITHER
    bl _bx_notify
    b Lret
ONF sp_mossy, SETPLACED, MossyCarpet
    mov x0, x19
    bl bp_topper
    cbz w0, Lret
    mov w1, w0
    NBI x0, x19, DU
    mov w2, #3
    bl _bx_set
    b Lret
; bp_topper(x0 P of a mossy carpet) -> w0 the carpet to put above it, 0 none
; (MossyCarpetBlock.createTopperWithSideChance with random::nextBoolean)
FN bp_topper
    PRO
    NBI x19, x0, DU
    bl _bx_get
    mov w20, w0
    GET x19
    mov w21, w0                 ; above
    SAMEB w21, w20
    b.eq 1f
    BNSF w21, SF_REPLACEABLE, Lret0
    b 2f
1:  GP w21, bottom
    cbnz w0, Lret0
2:  BLKOF w1, w20
    DEFB w20, w1
    SP w20, bottom, #0
    mov w0, w20
    mov x1, x19
    mov w2, #1
    bl _bx_mossyupd
    mov w20, w0
    ADR x22, _bx_horiz
3:  ldrb w23, [x22], #1
    cmp w23, #0xff
    b.eq 4f
    mov w0, w20
    mov w1, w23
    bl _bx_dirval
    cbz w0, 3b                  ; WALL_NONE
    bl _bx_randb
    cbnz w0, 3b
    mov w0, w20
    mov w1, w23
    mov w2, #WALL_NONE
    bl _bx_dirset
    mov w20, w0
    b 3b
4:  mov w0, w20
    bl _bx_mossyfaces
    cbz w0, Lret0
    cmp w20, w21
    b.eq Lret0
    b LretS

; bp_commit(x0 PC*, w1 state) -> w0 placed state or -1: the rest of BlockItem.place
bp_commit:
    PRO
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #PC_POS]
    mov x0, x21
    bl _bx_inworld
    cbz w0, LretN
    ldr w0, [x19, #PC_ITEM]
    ldr x1, [x28, #BX_ITB]
    add x1, x1, w0, uxtw #3
    ldrb w0, [x1, #IB_KIND]
    cmp w0, #IBK_DOUBLE
    b.ne 1f
    NBI x22, x21, DU            ; a door clears the block above first
    mov x0, x22
    bl _bx_waterat
    DEFN w1, water
    ldr w2, [x28, #BX_AIRST]
    cmp w0, #0
    csel w1, w1, w2, ne
    mov x0, x22
    mov w2, #27
    bl _bx_set
1:  mov x0, x21
    mov w1, w20
    mov w2, #11
    bl _bx_set
    cbz w0, LretN
    GET x21
    mov w22, w0
    SAMEB w22, w20
    b.ne 2f
    mov x0, x21
    mov w1, w22
    bl _bx_setplacedby
2:  GET x21
    mov w20, w0
    ldr w9, [x19, #PC_ITEM]
    ADR x10, bu_ids
    ldrh w10, [x10, #2*I_powder_snow_bucket]
    mov w6, #SND_item_bucket_empty_powder_snow
    cmp w9, w10
    csel w6, w6, wzr, eq                ; SolidBucketItem.getPlaceSound
    mov x0, x21
    mov w1, w20
    bl bp_placesound
    GEV x21, block_place, w20
    b LretS
; _bx_placesound(x0 P, w1 state): SoundType's place sound as BlockItem plays it
FN _bx_placesound
    mov w6, #0
bp_placesound:                          ; w6 another SND_ in its place, or 0
    mov x5, x0
    BLKOF w2, w1
    ldr x3, [x28, #BX_BK]
    add x3, x3, x2, lsl #6
    ldrh w1, [x3, #BK_SNDPLACE]
    cbz w6, 1f
    ADR x2, _blk_snd
    ldrh w1, [x2, w6, uxtw #1]
1:  ldr s0, [x3, #BK_VOLUME]
    ldr s1, [x3, #BK_PITCH]
    fmov s2, #1.0
    fadd s0, s0, s2
    fmov s2, #0.5
    fmul s0, s0, s2
    ldr s2, bp_08
    fmul s1, s1, s2
    b _bx_sound
.p2align 2
bp_08: .float 0.8

; bp_context(x9 PC*, w1 item, x2 HT*, x3 PL*, w4 flags): fills a player's context. Leaf
bp_context:
    str w1, [x9, #PC_ITEM]
    ldp w10, w11, [x2, #HT_X]
    ldr w12, [x2, #HT_Z]
    PK x13, w10, w11, w12
    str x13, [x9, #PC_HITPOS]
    ldp d0, d1, [x2, #HT_POINT]
    ldr d2, [x2, #HT_POINT+16]
    stp d0, d1, [x9, #PC_HIT]
    str d2, [x9, #PC_HIT+16]
    ldr w10, [x2, #HT_FACE]
    str w10, [x9, #PC_FACE]
    ldr s0, [x3, #PL_YAW]
    str s0, [x9, #PC_YAW]
    ldr s0, [x3, #PL_PITCH]
    str s0, [x9, #PC_PITCH]
    ldr w10, [x3, #PL_FLAGS]
    tst w10, #PF_SNEAK
    cset w10, ne                        ; bit PCF_SNEAK
    and w11, w4, #1
    orr w10, w10, w11, lsl #PCF_MASTER
    ubfx w11, w4, #1, #1
    orr w10, w10, w11, lsl #PCF_INSIDE
    str w10, [x9, #PC_FLAGS]
    ret
bp_putpos:                              ; x0 P -> _place_pos. Leaf
    UNP x0
    ADR x9, _place_pos
    stp w1, w2, [x9]
    str w3, [x9, #8]
    ret
.zerofill __DATA,__bss,_place_pos,12,3
.globl _place_pos
.zerofill __DATA,__bss,_place_limit,4,2
.globl _place_limit, _place_limit_fn
.zerofill __DATA,__bss,_place_limit_fn,8,3 ; fn(w0 top y), or 0: tells the player (blkgame.s). Not asked on a client's level

; _place_state(LVL*, w1 item, const HT*, const PL*, w4 flags: 1 operator in creative, 2 clicked from inside) ->
; w0 the state the item would place, -1 when it cannot. _place_pos i32[3] says where. Writes no blocks (dead coral
; schedules its tick and some plants draw their age, as in vanilla). _place_limit is set to the top y when
; scaffolding would pass it, else 0.
FN _place_state
    BXENTER PC_SIZE
    ADR x9, _place_limit
    str wzr, [x9]
    mov x9, sp
    bl bp_context
    mov x0, sp
    bl bp_choose
    mov w19, w0
    ldr x0, [sp, #PC_POS]
    bl bp_putpos
    mov w0, w19
    LEAVE
; _place_block(LVL*, w1 item, const HT*, const PL*, w4 flags) -> w0 placed state or -1: BlockItem.place with its
; second halves, neighbour updates and sound. The caller takes the item away.
FN _place_block
    BXENTER PC_SIZE
    ADR x9, _place_limit
    str wzr, [x9]
    mov x9, sp
    bl bp_context
bp_do:
    mov x0, sp
    bl bp_choose
    tbnz w0, #31, 1f
    mov w1, w0
    mov x0, sp
    bl bp_commit
1:  mov w19, w0
    ldr x0, [sp, #PC_POS]
    bl bp_putpos
    ADR x9, _place_limit            ; use_hand.rs: PlaceOutcome::FailedTooHigh
    ldr w0, [x9]
    cbz w0, 2f
    ADR x9, _place_limit_fn
    ldr x9, [x9]
    cbz x9, 2f
    ldr x10, [x28, #BX_LVL]
    ldr w10, [x10, #LVL_AUTH]
    cbz w10, 2f
    blr x9
2:  mov w0, w19
    LEAVE
; bp_dircontext(x9 PC*, w1 item, w2 x, w3 y, w4 z, w5 face, w6 dir). Leaf
bp_dircontext:
    str w1, [x9, #PC_ITEM]
    PK x13, w2, w3, w4
    str x13, [x9, #PC_HITPOS]
    fmov d3, #0.5
    scvtf d0, w2
    scvtf d1, w3
    scvtf d2, w4
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x9, #PC_HIT]           ; Vec3.atBottomCenterOf
    str d2, [x9, #PC_HIT+16]
    str w5, [x9, #PC_FACE]
    str w6, [x9, #PC_DIR]
    str xzr, [x9, #PC_YAW]
    mov w10, #1<<PCF_DIRECT
    str w10, [x9, #PC_FLAGS]
    ret
; _place_dirstate(as _place_dir) -> w0 the state _place_dir would set, -1 when it cannot; writes nothing
FN _place_dirstate
    BXENTER PC_SIZE
    mov x9, sp
    bl bp_dircontext
    mov x0, sp
    bl bp_choose
    mov w19, w0
    ldr x0, [sp, #PC_POS]
    bl bp_putpos
    mov w0, w19
    LEAVE
; _place_dir(LVL*, w1 item, w2 x, w3 y, w4 z, w5 face, w6 dir) -> w0 placed state or -1: a dispenser or a falling
; block places it (DirectionalPlaceContext)
FN _place_dir
    BXENTER PC_SIZE
    mov x9, sp
    bl bp_dircontext
    b bp_do

; ================================================================ blocks used by hand
; What a click does (level/interact.rs), buckets (level/buckets.rs), axes, hoes, shovels and honeycomb (data
; block_transformer json files), flint and steel (horizon-client game.rs use_tool) and bone meal (level/bonemeal.rs).
; The caller decides what sneaking with something in hand means, takes items away and does the UE_ effects.
.macro SET3
    mov x0, x19
    mov w1, w20
    bl _bx_set3
.endm
.macro SETF f
    mov x0, x19
    mov w1, w20
    mov w2, #\f
    bl _bx_set
.endm
.macro RND n
    mov w1, #\n
    bl _bx_rand
.endm
.macro CYC k                            ; w20 = w20 with the next value
    mov w0, w20
    mov w1, #K_\k
    bl _bx_cycle
    mov w20, w0
.endm
.macro SNDH snd                         ; a sound at P with volume and pitch 1
    mov x0, x19
    mov w1, #SND_\snd
    bl _bx_snd
.endm
.macro SNDR snd, base, spread           ; and with pitch base + nextFloat * spread
    bl _bx_randf
    LF s1, \spread
    fmul s0, s0, s1
    LF s1, \base
    fadd s1, s0, s1
    fmov s0, #1.0
    mov x0, x19
    mov w1, #SND_\snd
    bl _bx_sndv
.endm
.macro MAY bit                          ; passes unless the player may
    ldr w9, [x21, #UC_FLAGS]
    TBZ w9, #UCF_\bit, Lret0
.endm
.macro RET n
    mov w0, #\n
    b Lret
.endm
.macro HELD wd, n                       ; the id of a named item
    ADR x16, bu_ids
    ldrh \wd, [x16, #2*I_\n]
.endm
.macro EFF code, xp, ws, arg=wzr        ; tells the caller what to do for the player
    mov w3, \arg
    mov w2, \ws
    mov x1, \xp
    mov w0, #UE_\code
    bl bu_eff
.endm
.macro INH xp, lab                      ; branch when \xp is outside the build height
    mov x0, \xp
    bl _bx_inheight
    cbz w0, \lab
.endm
.macro NAIR xp, dir, lab                ; branch when the block beside \xp is not air
    GETI \xp, \dir
    BNSF w0, SF_AIR, \lab
.endm
.set ITF_AXE, 0                         ; item kinds from the item tags, bit numbers
.set ITF_HOE, 1
.set ITF_SHOVEL, 2
.set ITF_DOUSE, 3
.set ITF_HEAD, 4

; bu_eff(w0 UE_, x1 P, w2 state, w3 argument), x21 = UC*. Leaf
bu_eff:
    ldr x9, [x21, #UC_OUT]
    stp w0, w3, [x9, #UR_EFFECT]
    str w2, [x9, #UR_STATE]
    mov x10, x1
    UNP x10
    stp w1, w2, [x9, #UR_X]
    str w3, [x9, #UR_Z]
    ret
; bu_loot(x0 P, w1 state, x2 cstr table, w3 direction or -1): rolls an interaction's loot table
bu_loot:
    mov w4, w1
    mov x5, x2
    mov w6, w3
    FXP ILOOT, 1f
    mov x7, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  ret
; bu_feature(x0 P, x1 cstr) -> 1 placed
bu_feature:
    mov x4, x1
    FXP FEATURE, 1f
    mov x7, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  mov w0, #0
    ret
; bu_ask(x0 P, w1 state, w2 FX_ number, w3 answer without a hook) -> w0
bu_ask:
    mov w4, w1
    adrp x16, _blk_fx@PAGE
    add x16, x16, _blk_fx@PAGEOFF
    ldr x7, [x16, w2, uxtw #3]
    cbz x7, 1f
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  mov w0, w3
    ret

; ---------------------------------------------------------------- useWithoutItem
ONF uh_door, USE, Door
    BEH x9, w20
    ldrb w9, [x9, #BH_FLAGS]
    TBZ w9, #BF_HAND, Lret0             ; iron
    CYC open
    SETF 10
uh_opened:
    GP w20, open
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl _bx_opensnd
    b Lret1
ONF uh_trapdoor, USE, TrapDoor
    BEH x9, w20
    ldrb w9, [x9, #BH_FLAGS]
    TBZ w9, #BF_HAND, Lret0
    CYC open
    SETF 2
    mov x0, x19
    mov w1, w20
    bl _bx_wltick
    b uh_opened
ONF uh_gate, USE, FenceGate             ; opens away from the player
    GP w20, open
    cbz w0, 1f
    SP w20, open, #0
    b 3f
1:  ldr s0, [x21, #UC_YAW]
    bl bp_fromyrot
    mov w22, w0
    GP w20, facing
    eor w1, w22, #1
    cmp w0, w1
    b.ne 2f
    SP w20, facing, w22
2:  SP w20, open, #1
3:  SETF 10
    b uh_opened
ONF uh_button, USE, Button
    GP w20, powered
    cmp w0, #1
    b.eq bu_consume
    mov x0, x19
    mov w1, w20
    bl _bx_buttonpress
    b Lret1
bu_consume:
    RET USE_CONSUME
ONF uh_lever, USE, Lever
    mov x0, x19
    mov w1, w20
    bl _bx_leverpull
    b Lret1
ONF uh_repeater, USE, Repeater
    MAY BUILD
    CYC delay
    SET3
    b Lret1
ONF uh_comparator, USE, Comparator
    MAY BUILD
    CYC mode
    GP w20, mode
    LF s1, 0.55
    LF s2, 0.5
    cmp w0, #MODE_SUBTRACT
    fcsel s1, s1, s2, eq
    LF s0, 0.3
    mov x0, x19
    mov w1, #SND_block_comparator_click
    bl _bx_sndv
    SETF 2
    GET x19
    SAMEB w0, w20
    b.ne Lret1
    mov x0, x19
    mov w1, w20
    bl _bx_cmprefresh
    b Lret1
ONF uh_note, USE, Note
    CYC note
    SET3
    mov x0, x19
    mov w1, w20
    bl _bx_noteplay
    b Lret1
; bu_wiredirs(w0 wire) -> w0 bit per direction it leads to
bu_wiredirs:
    PRO
    mov w20, w0
    mov w21, #DN
    mov w22, #0
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirval
    cmp w0, #WIRE_NONE
    cset w0, ne
    lsl w0, w0, w21
    orr w22, w22, w0
    add w21, w21, #1
    cmp w21, #DE
    b.ls 1b
    mov w0, w22
    b Lret
ONF uh_wire, USE, RedstoneWire          ; a dot becomes a cross and the other way round
    MAY BUILD
    mov w0, w20
    bl bu_wiredirs
    mov w22, w0
    GP w20, power
    mov w23, w0
    cbz w22, 1f
    cmp w22, #0x3c
    b.ne Lret0
    DEFN w24, redstone_wire
    SP w24, power, w23
    b 2f
1:  mov w0, w23
    bl _bx_wirecross
    mov w24, w0
2:  mov w0, w24
    mov x1, x19
    bl _bx_wireconn
    cmp w0, w20
    b.eq Lret0
    mov w20, w0
    bl bu_wiredirs
    eor w22, w22, w0                    ; directions that changed
    SET3
    ADR x23, _bx_horiz
3:  ldrb w24, [x23], #1
    cmp w24, #0xff
    b.eq Lret1
    lsr w9, w22, w24
    tbz w9, #0, 3b
    NB x25, x19, w24
    GET x25
    mov w1, w0
    mov x0, x25
    bl _bx_conductor
    cbz w0, 3b
    mov x0, x25
    BLKOF w1, w20
    eor w2, w24, #1
    bl _bx_updexc
    b 3b
ONF uh_daylight, USE, DaylightDetector
    MAY BUILD
    CYC inverted
    SETF 2
    GEV x19, block_change
    UNP x19
    ldr x0, [x28, #BX_LVL]
    bl _lvl_light
    ubfx w4, w0, #4, #4
    UNP x19
    ldr x0, [x28, #BX_LVL]
    bl _blk_daylight
    b Lret1
ONF uh_cake, USE, Cake
    MAY EAT
    EFF CAKE, x19, w20
    GEV x19, eat
    GP w20, bites
    cmp w0, #6
    b.ge 1f
    add w0, w0, #1
    SP w20, bites, w0
    SET3
    b Lret1
1:  mov x0, x19
    mov w1, #0
    bl _bx_remove
    GEV x19, block_destroy
    b Lret1
ONF uh_candlecake, USE, CandleCake      ; the first slice; the candle falls off
    MAY EAT
    EFF CAKE, x19, w20
    GEV x19, eat
    mov w22, w20
    DEFN w20, cake
    SP w20, bites, #1
    SET3
    mov x0, x19
    mov w1, w22
    bl _bx_drop
    b Lret1
ONF uh_composter, USE, Composter
    GP w20, level
    cmp w0, #8
    b.ne Lret0
    HELD w1, bone_meal
    mov x0, x19
    mov w2, #1
    mov w3, #-1
    bl _bx_pop
    SP w20, level, #0
    SET3
    GEV x19, block_change
    SNDH block_composter_empty
    b Lret1
ONF uh_cavevines, USE, CaveVines, CaveVinesPlant
    GP w20, berries
    cmp w0, #1
    b.ne Lret0
    mov x0, x19
    mov w1, w20
    CSTR x2, "minecraft:harvest/cave_vine"
    mov w3, #-1
    bl bu_loot
    SNDR block_cave_vines_pick_berries, 0.8, 0.4
    SP w20, berries, #0
    SETF 2
    GEV x19, block_change
    b Lret1
ONF uh_berrybush, USE, SweetBerryBush
    GP w20, age
    cmp w0, #1
    b.le Lret0
    mov x0, x19
    mov w1, w20
    CSTR x2, "minecraft:harvest/sweet_berry_bush"
    mov w3, #-1
    bl bu_loot
    SNDR block_sweet_berry_bush_pick_berries, 0.8, 0.4
    SP w20, age, #1
    SETF 2
    GEV x19, block_change
    b Lret1
; bu_potcontent(w0 flower pot) -> w0 block of the plant in it, 0 when empty (air is block 0)
bu_potcontent:
    BEH x9, w0
    ldrh w0, [x9, #BH_LINK]
    cbz w0, 2f
    sub w0, w0, #1
    DEFB w9, w0
    BSF w9, SF_AIR, 1f
    ret
1:  mov w0, #0
2:  ret
ONF uh_pot, USE, FlowerPot              ; takes the plant out
    mov w0, w20
    bl bu_potcontent
    cbz w0, bu_consume
    ldr x9, [x28, #BX_BK]
    add x9, x9, x0, lsl #6
    ldrh w22, [x9, #BK_ITEM]
    EFF GIVE, x19, w20, w22
    DEFN w20, flower_pot
    SET3
    GEV x19, block_change
    b Lret1
ONF uh_dragonegg, USE, DragonEgg
    mov x0, x19
    mov w1, w20
    bl bu_teleport
    b Lret1
; bu_teleport(x0 P, w1 dragon egg): DragonEggBlock.teleport
bu_teleport:
    PRO
    ARGS
    mov w26, #1000
.macro SPREAD wd, n
    RND \n
    mov \wd, w0
    RND \n
    sub \wd, \wd, w0
.endm
1:  SPREAD w22, 16
    SPREAD w23, 8
    SPREAD w24, 16
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _bx_offs
    mov x25, x0
    GET x25
    BNSF w0, SF_AIR, 2f
    GETI x25, DD
    BSF w0, SF_AIR, 2f
    mov x0, x25
    mov w1, #0
    mov w2, #FX_BORDER
    mov w3, #1
    bl bu_ask
    cbz w0, 2f
    INH x25, 2f
    add w22, w22, #16                   ; BlockUtil.packDifferenceInPosition
    add w23, w23, #8
    add w24, w24, #16
    orr w2, w24, w23, lsl #8
    orr w2, w2, w22, lsl #16
    mov x0, x19
    mov w1, #2015
    bl _bx_levent
    mov x0, x25
    mov w1, w20
    mov w2, #2
    bl _bx_set
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
2:  subs w26, w26, #1
    b.ne 1b
    b Lret
ONF uh_bed, USE, AbstractBed
    GP w20, part
    mov w22, w0
    GP w20, facing
    mov w23, w0
    cmp w22, #PART_FOOT
    eor w9, w23, #1
    csel w9, w23, w9, eq                ; where the other half is
    NB x24, x19, w9
    GET x24
    mov w25, w0
    SAMEB w25, w20
    b.ne bu_consume
    GP w25, part
    cmp w0, w22
    b.eq bu_consume
    cmp w22, #PART_HEAD
    csel x24, x19, x24, eq
    csel w25, w20, w25, eq
    EFF SLEEP, x24, w25
    b Lret1
ONF uh_anchor, USE, RespawnAnchor
    GP w20, charges
    cbz w0, Lret0
    EFF ANCHOR, x19, w20
    ldr w9, [x21, #UC_FLAGS]
    tbnz w9, #UCF_RESPAWN, bu_consume
    b Lret1
ONF uh_light, USE, Light
    ldr w9, [x21, #UC_FLAGS]
    tbz w9, #UCF_MASTER, bu_consume
    CYC level
    SETF 2
    b Lret1
; Which of the six books was clicked (SelectableSlotContainer.getHitSlot): Success when one is there, Consume when
; the slot is empty; the slot is in UR_ARG
ONF uh_shelf, USE, ChiseledBookShelf
    GP w20, facing
    ldr w9, [x21, #UC_FACE]
    cmp w0, w9
    b.ne Lret0
    cmp w9, #DU
    b.ls Lret0
    UNP x19
    ldp d0, d1, [x21, #UC_HIT]
    ldr d2, [x21, #UC_HIT+16]
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmov d6, #1.0
    fsub d3, d6, d0                     ; north
    cmp w9, #DS
    fcsel d3, d0, d3, eq
    cmp w9, #DW
    fcsel d3, d2, d3, eq
    fsub d4, d6, d2
    cmp w9, #DE
    fcsel d3, d4, d3, eq
    fcvt s0, d3                         ; along the face
    fcvt s1, d1                         ; up
    fmov s4, #1.0
    fmov s5, #16.0
    fmov s6, #3.0
    fmov s7, #2.0
    fsub s1, s4, s1
    fdiv s6, s5, s6
    fdiv s7, s5, s7
    fmul s0, s0, s5
    fmul s1, s1, s5
    fdiv s0, s0, s6
    fdiv s1, s1, s7
    fcvtms w10, s0
    fcvtms w11, s1
    mov w12, #2
    cmp w10, #0
    csel w10, w10, wzr, gt
    cmp w10, #2
    csel w10, w10, w12, lt              ; column
    cmp w11, #0
    cset w11, gt                        ; row
    add w22, w11, w11, lsl #1
    add w22, w22, w10
    EFF BOOK, x19, w20, w22
    mov w0, w20
    add w1, w22, #K_slot_0_occupied
    bl _bx_pget
    cmp w0, #1
    b.ne bu_consume
    b Lret1
ONF uh_bell, USE, Bell
    UNP x19
    scvtf d1, w2
    ldr d0, [x21, #UC_HIT+8]
    fsub d0, d0, d1
    mov x0, x19
    mov w1, w20
    ldr w2, [x21, #UC_FACE]
    bl _bx_bellhit
    b Lret
ONF uh_menu, USE, AbstractFurnace, Anvil, Barrel, Beacon, BrewingStand, CartographyTable, Chest, CopperChest, Crafter, CraftingTable, Dispenser, Dropper, EnchantingTable, EnderChest, Grindstone, Hopper, Loom, ShulkerBox, Sign, SmithingTable, Stonecutter, TrappedChest, Lectern
bu_menu:
    EFF MENU, x19, w20
    b Lret1
ONF uh_opmenu, USE, Command, Structure, Jigsaw, Test, TestInstance
    MAY MASTER
    b bu_menu
ONF uh_decpot, USE, DecoratedPot
    EFF POT, x19, w20
    b Lret1
ONF uh_moving, USE, MovingPiston        ; one left behind without its block entity goes away
    mov x0, x19
    bl _bx_piston_carried
    TBZ w0, #31, Lret0
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b bu_consume
ONF uh_jukebox, USE, Jukebox
    GP w20, has_record
    cmp w0, #1
    b.ne Lret0
    EFF DISC, x19, w20
    b Lret1

; ---------------------------------------------------------------- useItemOn: w22 = the item, 0 an empty hand
.macro UITEM name, cls:vararg
ONF \name, USEITEM, \cls
    ldr w22, [x21, #UC_ITEM]
.endm
UITEM ui_berrybush, SweetBerryBush      ; bone meal grows it before it is picked
    HELD w9, bone_meal
    cmp w22, w9
    b.ne Lret0
    GP w20, age
    cmp w0, #3
    b.ge Lret0
bu_useitem:
    RET USE_ITEM
UITEM ui_ore, RedStoneOre               ; useItemOn: it lights up whatever the hand holds; only a block that fits is placed
    ldr x0, [x28, #BX_LVL]
    UNP x19
    bl _blk_oredust
    ldr x0, [x28, #BX_LVL]
    UNP x19
    bl _blk_attack
    mov w0, #USE_SUCCESS
    cbz w22, Lret
    ldr x9, [x28, #BX_ITB]
    add x9, x9, x22, lsl #3
    ldrh w9, [x9, #IB_BLOCK]
    mov w0, #USE_SUCCESS
    cbz w9, Lret
    sub sp, sp, #PC_SIZE
    str w22, [sp, #PC_ITEM]
    str x19, [sp, #PC_HITPOS]
    ldp d0, d1, [x21, #UC_HIT]
    ldr d2, [x21, #UC_HIT+16]
    stp d0, d1, [sp, #PC_HIT]
    str d2, [sp, #PC_HIT+16]
    ldr w9, [x21, #UC_FACE]
    str w9, [sp, #PC_FACE]
    str wzr, [sp, #PC_DIR]
    str xzr, [sp, #PC_YAW]              ; and the pitch: neither decides whether something fits
    ldr s0, [x21, #UC_YAW]
    str s0, [sp, #PC_YAW]
    ldr w9, [x21, #UC_FLAGS]
    ubfx w9, w9, #UCF_SNEAK, #1
    str w9, [sp, #PC_FLAGS]             ; PCF_SNEAK
    mov x0, sp
    bl _bx_resolve
    cbnz w0, bu_useitem
    RET USE_SUCCESS
UITEM ui_pot, FlowerPot
    cbz w22, Lret0
    ldr x9, [x28, #BX_ITB]
    add x9, x9, x22, lsl #3
    ldrh w9, [x9, #IB_BLOCK]
    cbz w9, Lret0
    sub w9, w9, #1
    ADR x10, bu_potted
    ldrh w22, [x10, w9, uxtw #1]
    cbz w22, Lret0                      ; nothing that goes into a pot
    mov w0, w20
    bl bu_potcontent
    cbnz w0, bu_consume
bu_putitem:                             ; the block w22 - 1, for one of the item
    sub w22, w22, #1
    DEFB w20, w22
    SET3
    GEV x19, block_change
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_CONSUME]
    b Lret1
UITEM ui_cake, Cake                     ; a candle on a whole cake
    cbz w22, Lret0
    GP w20, bites
    cbnz w0, Lret0
    ldr x9, [x28, #BX_ITB]
    add x9, x9, x22, lsl #3
    ldrh w9, [x9, #IB_BLOCK]
    cbz w9, Lret0
    sub w9, w9, #1
    ADR x10, bu_ccake
    ldrh w22, [x10, w9, uxtw #1]
    cbz w22, Lret0
    SNDH block_cake_add_candle
    b bu_putitem
UITEM ui_statue, CopperGolemStatue      ; anything but an axe or wax turns it
    ADR x9, bu_itf
    ldrb w9, [x9, w22, uxtw]
    tbnz w9, #ITF_AXE, bu_useitem
    HELD w9, honeycomb
    cmp w22, w9
    b.ne 1f
    BLKOF w9, w20
    ADR x10, _bx_unwax
    ldrh w9, [x10, w9, uxtw #1]
    cbz w9, bu_useitem
1:  SNDH entity_copper_golem_become_statue
    CYC copper_golem_pose
    SET3
    GEV x19, block_change
    b Lret1
UITEM ui_anchor, RespawnAnchor
    HELD w9, glowstone
    cmp w22, w9
    b.ne Lret0
    GP w20, charges
    cmp w0, #4
    b.ge Lret0
    add w0, w0, #1
    SP w20, charges, w0
    SET3
    GEV x19, block_change
    SNDH block_respawn_anchor_charge
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_CONSUME]
    b Lret1
UITEM ui_note, Note                     ; a head on top is placed, not played
    ldr w9, [x21, #UC_FACE]
    cmp w9, #DU
    b.ne Lret0
    ADR x9, bu_itf
    ldrb w9, [x9, w22, uxtw]
    tbnz w9, #ITF_HEAD, bu_useitem
    b Lret0
UITEM ui_candlecake, CandleCake
    HELD w9, flint_and_steel
    cmp w22, w9
    b.eq bu_useitem
    HELD w9, fire_charge
    cmp w22, w9
    b.eq bu_useitem
    cbnz w22, Lret0
    UNP x19
    scvtf d1, w2
    ldr d0, [x21, #UC_HIT+8]
    fsub d0, d0, d1
    fmov d1, #0.5
    fcmp d0, d1
    b.gt bu_snuff
    b Lret0
UITEM ui_candle, Candle
    cbnz w22, Lret0
    MAY BUILD
bu_snuff:                               ; an empty hand puts the candle out
    mov x0, x19
    mov w1, w20
    bl bu_candleout
    cbz w0, Lret0
    mov w2, #NF_CANDLE_SMOKE
    mov w1, w0
    mov x0, x19
    bl _bx_notify
    b Lret1
; bu_candleout(x0 P, w1 candle or candle cake) -> w0 its unlit state, 0 when it was not lit
; (AbstractCandleBlock.extinguish)
bu_candleout:
    PRO
    ARGS
    GP w20, lit
    cmp w0, #1
    b.ne Lret0
    SP w20, lit, #0
    SETF 11
    SNDH block_candle_extinguish
    GEV x19, block_change
    b LretS
UITEM ui_campfire, Campfire             ; a shovel puts it out (horizon-client game/blocks/campfire_douse.rs)
    ADR x9, bu_itf
    ldrb w9, [x9, w22, uxtw]
    TBZ w9, #ITF_DOUSE, Lret0
    GP w20, lit
    cmp w0, #1
    b.ne Lret0
    mov x0, x19
    mov w1, #1009
    mov w2, #0
    bl _bx_levent
    GEV x19, block_change
    SP w20, lit, #0
    SET3
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_DAMAGE]
    b Lret1

; bu_context(x9 UC*, x1 HT*, w2 item, w3 UCF_ flags, s0 yaw, x4 UR* or 0) -> x19 P. Leaf
bu_context:
    cbnz x4, 1f
    ADR x4, bu_ur
1:  str s0, [x9, #UC_YAW]
    stp w3, w2, [x9, #UC_FLAGS]
    ldr w10, [x1, #HT_FACE]
    str w10, [x9, #UC_FACE]
    ldp d1, d2, [x1, #HT_POINT]
    ldr d3, [x1, #HT_POINT+16]
    stp d1, d2, [x9, #UC_HIT]
    str d3, [x9, #UC_HIT+16]
    str x4, [x9, #UC_OUT]
    stp xzr, xzr, [x4]
    stp xzr, xzr, [x4, #16]
    str xzr, [x4, #32]
    ldp w10, w11, [x1, #HT_X]
    ldr w12, [x1, #HT_Z]
    PK x19, w10, w11, w12
    ret
.zerofill __DATA,__bss,bu_ur,UR_SIZE,3

; _use_block(LVL*, const HT*, w2 item or 0, w3 UCF_ flags, s0 yaw, x4 UR*) -> w0 USE_PASS (now use the item: _use_tool,
; _use_bucket or _place_block), USE_SUCCESS or USE_CONSUME: BlockState.useItemOn, then useWithoutItem in the main hand
FN _use_block
    BXENTER UC_SIZE
    mov x9, sp
    bl bu_context
    GET x19
    mov w20, w0
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _bx_useitem
    cbnz w0, 1f
    ldr w9, [sp, #UC_FLAGS]
    tbnz w9, #UCF_OFFHAND, 2f
    ldr x9, [sp, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_BRANCH]
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _bx_use
    b 2f
1:  cmp w0, #USE_ITEM
    csel w0, wzr, w0, eq
2:  LEAVE

; _blk_attack(LVL*, w1 x, w2 y, w3 z) -> 1 for a note block (a statistic): a player starts to mine it
; (BlockBehaviour.attack)
FN _blk_attack
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BNISA w20, DragonEgg, 1f
    mov x0, x19
    mov w1, w20
    bl bu_teleport
    b 8f
1:  BNISA w20, Note, 2f
    mov x0, x19
    mov w1, w20
    bl _bx_noteplay
    mov w0, #1
    LEAVE
2:  BNISA w20, RedStoneOre, 8f
    GP w20, lit
    cmp w0, #1
    b.eq 8f
    SP w20, lit, #1
    SET3
8:  mov w0, #0
    LEAVE
; _blk_oredust(LVL*, w1 x, w2 y, w3 z): the dust of redstone ore the local player hits, uses or steps on, lit or not
; (RedStoneOreBlock.interact; sculk.rs redstone_ore_particles). partwire.s fills _blk_ore_fn
.comm _blk_ore_fn,8,3                   ; fn(LVL *, w1 x, w2 y, w3 z), 0 without particles
FN _blk_oredust
    adrp x9, _blk_ore_fn@PAGE
    ldr x9, [x9, _blk_ore_fn@PAGEOFF]
    cbz x9, 1f
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    BNISA w0, RedStoneOre, 2f
    UNP x19
    ldr x0, [x28, #BX_LVL]
    adrp x9, _blk_ore_fn@PAGE
    ldr x9, [x9, _blk_ore_fn@PAGEOFF]
    blr x9
2:  LEAVE
1:  ret
; _blk_compost(LVL*, w1 x, w2 y, w3 z, w4 layers) -> w0 1 when its level rose: an item went into a composter; layers is
; what its chance gave, 0 or more (ComposterBlock.addLayer and event 1500)
FN _blk_compost
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    mov w22, w0
    cmp w21, #0
    b.le 1f
    GP w20, level
    add w0, w0, w21
    mov w9, #7
    cmp w0, #7
    csel w21, w0, w9, lt
    SP w20, level, w21
    SET3
    GEV x19, block_change
    cmp w21, #7
    b.ne 1f
    mov x0, x19
    mov w1, w20
    mov w2, #20
    bl _bx_ltick
1:  cmp w20, w22
    cset w21, ne
    mov x0, x19
    mov w1, #1500
    mov w2, w21
    bl _bx_levent
    mov w0, w21
    LEAVE
; _blk_door_open(LVL*, w1 x, w2 y, w3 z, w4 open) -> 1 changed: a mob opens or closes a door (DoorBlock.setOpen)
FN _blk_door_open
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    BNISA w20, Door, 8f
    GP w20, open
    cmp w0, w21
    b.eq 8f
    SP w20, open, w21
    SETF 10
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _bx_opensnd
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; _blk_candle_out(LVL*, w1 x, w2 y, w3 z) -> 1 when a lit candle went out there: a water bottle broke
FN _blk_candle_out
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BISA w20, AbstractCandle, 1f
    mov w0, #0
    LEAVE
1:  mov x0, x19
    mov w1, w20
    bl bu_candleout
    cmp w0, #0
    cset w0, ne
    LEAVE

; ---------------------------------------------------------------- buckets
; bu_filled(w0 state) -> w0 I_ number of what a bucket becomes there, w1 the sound of it
bu_filled:
    FLU w9, w0
    and w9, w9, #0xff
    BEQB w0, powder_snow, 1f
    cmp w9, #2
    mov w0, #I_water_bucket
    mov w10, #I_lava_bucket
    csel w0, w10, w0, eq
    mov w1, #SND_item_bucket_fill
    mov w10, #SND_item_bucket_fill_lava
    csel w1, w10, w1, eq
    ret
1:  mov w0, #I_powder_snow_bucket
    mov w1, #SND_item_bucket_fill_powder_snow
    ret
; _blk_bucket_fill(LVL*, w1 x, w2 y, w3 z, w4 creative player) -> w0 the filled bucket's item id, -1 when the block gives
; nothing. No sound: a dispenser makes none (BucketPickup.pickupBlock)
FN _blk_bucket_fill
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    mov w1, w20
    mov w2, w21
    mov x0, x19
    bl _bx_pickup
    cbz w0, 8f
    mov w0, w20
    bl bu_filled
    ADR x9, bu_ids
    ldrh w0, [x9, w0, uxtw #1]
    LEAVE
8:  mov w0, #-1
    LEAVE

; bu_content(w0 item) -> w0 fluid as FLU has it, 1 powder snow, 0 nothing, -1 no full bucket; w1 its SND_
bu_content:
    ADR x9, bu_ids + 2*I_water_bucket
    ADR x10, bu_cont
    mov w11, #I_sulfur_cube_bucket - I_water_bucket + 1
1:  ldrh w12, [x9], #2
    cmp w12, w0
    b.eq 2f
    add x10, x10, #4
    subs w11, w11, #1
    b.ne 1b
    mov w0, #-1
    ret
2:  ldrh w0, [x10]
    ldrh w1, [x10, #2]
    ret
.section __TEXT,__const
.p2align 1
bu_cont: .short 0x801, SND_item_bucket_empty, 0x802, SND_item_bucket_empty_lava, 1, SND_item_bucket_empty_powder_snow
    .short 0x801, SND_item_bucket_empty_fish, 0x801, SND_item_bucket_empty_fish, 0x801, SND_item_bucket_empty_fish
    .short 0x801, SND_item_bucket_empty_fish, 0x801, SND_item_bucket_empty_axolotl
    .short 0x801, SND_item_bucket_empty_tadpole, 0, SND_item_bucket_empty_sulfur_cube
.text
; bu_empty(x0 P, x1 P beside the clicked face or 0, w2 content as bu_content, w3 SND_, w4 UCF_ flags) -> x0 P where it
; went, 0 when nowhere (BucketItem.emptyContents)
bu_empty:
    PRO
    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    cbz w22, 8f
    GET x19
    mov w20, w0
    cmp w22, #1
    b.ne 1f
    BNSF w20, SF_AIR, Lret0             ; powder snow goes into air only
    mov x0, x19
    bl _bx_inworld
    cbz w0, Lret0
    DEFN w20, powder_snow
    SET3
    b 8f
1:  mov w25, #0                         ; may replace: replaceable or not solid, never a portal
    BISA w20, EndPortal, 2f
    BISA w20, EndGateway, 2f
    FLGS w9, w20
    tst w9, #SF_LEGACYSOLID
    cset w25, eq
    tst w9, #SF_REPLACEABLE
    csinc w25, w25, wzr, eq
2:  mov w0, w20
    bl _bx_container
    mov w26, w0
    BSF w20, SF_AIR, 3f
    ubfx w9, w24, #UCF_SNEAK, #1
    cmp x21, #0
    csel w9, wzr, w9, eq
    cbnz w9, 6f                         ; sneaking: on to the block beside
    cbnz w25, 3f
    cbz w26, 6f
    mov w0, w20
    mov w1, w22
    ubfx w2, w24, #UCF_CREATIVE, #1
    bl _bx_canplaceliq
    cbz w0, 6f
3:  mov w9, #0x801
    cmp w22, w9
    b.ne 4f
    bl _bx_evap
    cbnz w0, 7f
    cbz w26, 4f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    ubfx w3, w24, #UCF_CREATIVE, #1
    bl _bx_placeliquid                  ; the bucket empties even when it refuses
    b 8f
4:  mov x0, x19
    bl _bx_inworld
    cbz w0, Lret0
    mov x0, x19
    bl _bx_loaded
    cbz w0, Lret0
    mov w26, w20                        ; what is there before the fluid
    cbz w25, 5f
    BSF w20, SF_AIR, 5f
    BISA w20, Liquid, 5f
    BEQB w20, bubble_column, 5f
    mov x0, x19
    mov w1, #1
    bl _bx_destroy
    FLU w0, w20
    bl _bx_legacy
    mov w26, w0
5:  mov w0, w22
    bl _bx_legacy
    mov w20, w0
    cmp w20, w26
    b.eq 8f
    SETF 11
    cbnz w0, 8f
    GET x19
    FLU w9, w0
    lsr w9, w9, #8
    cmp w9, #8
    b.eq 8f
    b Lret0
6:  cbz x21, Lret0                      ; refused: the block beside, without a hit result
    mov x0, x21
    mov x1, #0
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl bu_empty
    b Lret
7:  bl _bx_randf                        ; water hisses away in the nether
    str s0, [sp, #-16]!
    bl _bx_randf
    ldr s1, [sp], #16
    fsub s0, s1, s0
    LF s1, 0.8
    fmul s0, s0, s1
    LF s1, 2.6
    fadd s1, s1, s0
    fmov s0, #0.5
    mov x0, x19
    mov w1, #SND_block_fire_extinguish
    bl _bx_sndv
    b 9f
8:  mov x0, x19
    mov w1, w23
    bl _bx_snd
    GEV x19, fluid_place
9:  mov x0, x19
    b Lret
; _blk_bucket_empty(LVL*, w1 x, w2 y, w3 z, w4 item, w5 clicked face or -1, w6 UCF_ flags) -> 1 when the bucket is empty
; now; _place_pos says where it went. A dispenser has no face; a mob in the bucket is the caller's.
FN _blk_bucket_empty
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w5
    mov w22, w6
    mov w0, w4
    bl bu_content
    tbnz w0, #31, 8f
    mov w2, w0
    mov w3, w1
    mov w4, w22
    mov x1, #0
    tbnz w21, #31, 1f
    NB x1, x19, w21
1:  mov x0, x19
    bl bu_empty
    cbz x0, 8f
    bl bp_putpos
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _use_bucket(LVL*, const HT* of the bucket's own ray, w2 item, w3 UCF_ flags, s0 yaw, x4 UR*) -> USE_SUCCESS with UR_ITEM
; the bucket it becomes and UR_X.. where, USE_FAIL, or USE_PASS for another item (BucketItem.use). Powder snow passes too:
; its bucket is placed like a block (SolidBucketItem), so _place_block does it and the caller hands back a bucket
FN _use_bucket
    BXENTER UC_SIZE
    mov x9, sp
    bl bu_context
    mov x21, sp
    GET x19
    mov w20, w0
    ldr w22, [x21, #UC_ITEM]
    ldr w24, [x21, #UC_FLAGS]
    HELD w9, bucket
    cmp w22, w9
    b.ne 1f
    tbz w24, #UCF_BUILD, 7f             ; BucketItem.use refuses before it touches anything
    mov x0, x19
    mov w1, w20
    ubfx w2, w24, #UCF_CREATIVE, #1
    bl _bx_pickup
    cbz w0, 7f
    mov w0, w20
    bl bu_filled
    ADR x9, bu_ids
    ldrh w22, [x9, w0, uxtw #1]
    mov x0, x19
    bl _bx_snd
    GEV x19, fluid_pickup
    mov x25, x19
    b 6f
1:  mov w0, w22
    bl bu_content
    tbnz w0, #31, 8f
    cmp w0, #1
    b.eq 8f                             ; powder snow
    tbz w24, #UCF_BUILD, 7f
    mov w22, w0
    mov w23, w1
    ldr w9, [x21, #UC_FACE]
    NB x25, x19, w9                     ; beside
    mov x26, x25
    mov w9, #0x801
    cmp w22, w9
    b.ne 3f
    mov w0, w20
    bl _bx_container
    cbz w0, 3f
    mov w0, w20
    mov w1, w22
    ubfx w2, w24, #UCF_CREATIVE, #1
    bl _bx_canplaceliq
    cmp w0, #0
    csel x26, x19, x25, ne
3:  mov x0, x26
    mov x1, x25
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl bu_empty
    cbz x0, 7f
    mov x25, x0
    HELD w22, bucket
6:  EFF NONE, x25, w20
    ldr x9, [x21, #UC_OUT]
    str w22, [x9, #UR_ITEM]
    mov w0, #USE_SUCCESS
    LEAVE
7:  mov w0, #USE_FAIL
    LEAVE
8:  mov w0, #USE_PASS
    LEAVE

; ---------------------------------------------------------------- tools
; The functions below take (x0 P, w1 state, x2 UC*) and give a USE_ result
bu_axe:                                 ; strips, scrapes one copper stage or the wax off
    PRO
    ARGS
    mov w25, #UR_DAMAGE
    BLKOF w22, w20
    ADR x9, bu_strip
    ldrh w0, [x9, w22, uxtw #1]
    mov w23, #SND_item_axe_strip
    mov w24, #0
    cbnz w0, bu_copy
    ADR x9, _bx_copprev
    ldrh w0, [x9, w22, uxtw #1]
    mov w23, #SND_item_axe_scrape
    mov w24, #3005
    cbnz w0, bu_copy
    ADR x9, _bx_unwax
    ldrh w0, [x9, w22, uxtw #1]
    mov w23, #SND_item_axe_wax_off
    mov w24, #3004
    cbnz w0, bu_copy
    ldr x0, [x28, #BX_LVL]              ; a statue without a trace of weathering comes alive
    UNP x19
    mov w4, w20
    bl _golem_unstatue
    cbz w0, Lret0
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_DAMAGE]
    b Lret1
bu_wax:                                 ; honeycomb
    PRO
    ARGS
    mov w25, #UR_CONSUME
    BLKOF w22, w20
    ADR x9, _bx_wax
    ldrh w0, [x9, w22, uxtw #1]
    cbz w0, Lret0
    mov w23, #SND_item_honeycomb_wax_on
    mov w24, #3003
bu_copy:                                ; w0 = the new block + 1, with the properties of the old one
    sub w0, w0, #1
    mov w1, w20
    bl _bx_like
    mov w22, w0
    BISA w20, CopperChest, bu_apply
    BISA w20, Door, bu_apply
bu_fit:
    mov x0, x19
    mov w1, w22
    bl _bx_fromshapes
    mov w22, w0
; w20 old state, w22 new, w23 SND_, w24 particle event or 0, w25 UR_ field that becomes 1 (BlockTransformer.transformBlock)
bu_apply:
    mov x0, x19
    mov w1, w22
    bl _bx_set3
    GEV x19, block_change, w22
    cbz w24, 1f
    mov x0, x19
    mov w1, w24
    mov w2, #0
    bl _bx_levent
1:  mov x0, x19
    mov w1, w23
    bl _bx_snd
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, w25, uxtw]
    BNISA w20, CopperChest, Lret1       ; the other half of a double chest gets the particles too
    GP w20, type
    cmp w0, #CHEST_SINGLE
    b.eq Lret1
    mov w0, w20
    bl _bx_chestdir
    NB x19, x19, w0
    GET x19
    mov w20, w0
    GEV x19, block_change, w20
    mov x0, x19
    mov w1, w24
    mov w2, #0
    bl _bx_levent
    b Lret1
bu_hoe:
    PRO
    ARGS
    mov w23, #SND_item_hoe_till
    mov w24, #0
    mov w25, #UR_DAMAGE
    ldr w26, [x21, #UC_FACE]
    cbz w26, 1f                         ; not from below
    NAIR x19, DU, 1f
    DEFN w22, farmland
    SP w22, moisture, #0
    BTAG w20, turns_into_farmland, bu_fit
    DEFN w22, dirt
    BEQB w20, coarse_dirt, bu_fit
1:  BNEB w20, rooted_dirt, Lret0
    DEFN w22, dirt
    mov x0, x19
    mov w1, w20
    CSTR x2, "minecraft:till/rooted_dirt"
    mov w3, w26
    bl bu_loot
    b bu_fit
bu_shovel:
    PRO
    ARGS
    mov w23, #SND_item_shovel_flatten
    mov w24, #0
    mov w25, #UR_DAMAGE
    ldr w9, [x21, #UC_FACE]
    cbz w9, Lret0
    NAIR x19, DU, Lret0
    DEFN w22, dirt_path
    BTAG w20, turns_into_dirt_path, bu_fit
    b Lret0
bu_shears:                              ; a kelp or vine head stops growing (GrowingPlantHeadBlock, game/blocks/growth.rs)
    PRO
    ARGS
    BNISA w20, GrowingPlantHead, Lret0
    GP w20, age
    cmp w0, #25
    b.eq Lret0
    SP w20, age, #25
    SNDH block_growing_plant_crop
    SET3
    GEV x19, block_change, w20
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_DAMAGE]
    b Lret1
; bu_flint, bu_charge: flint and steel, a fire charge: lights the block or sets fire to the clicked face
bu_flint:
    PRO
    ARGS
    mov w25, #0
    b 1f
bu_charge:
    PRO
    ARGS
    mov w25, #1
1:  ldr w9, [x21, #UC_FLAGS]
    tbz w9, #UCF_BUILD, bu_fail
    mov x0, x19
    mov w1, w20
    bl bu_canlight
    cbz w0, 2f
    SP w20, lit, #1
    SET3
    GEV x19, block_change
    b 3f
2:  ldr w9, [x21, #UC_FACE]
    mov x24, x19
    NB x19, x19, w9
    ldr s0, [x21, #UC_YAW]
    bl bp_fromyrot
    mov w1, w0
    mov x0, x19
    bl bu_fire
    cbz w0, bu_fail
    cmp w25, #0                         ; flint and steel names the clicked block, a fire charge the fire (game.rs)
    csel x24, x24, x19, eq
    GEV x24, block_place
3:  ldr x9, [x21, #UC_OUT]
    mov w10, #1
    cbnz w25, 4f
    str w10, [x9, #UR_DAMAGE]
    SNDR item_flintandsteel_use, 0.8, 0.4
    b Lret1
4:  str w10, [x9, #UR_CONSUME]
    bl _bx_randf
    str s0, [sp, #-16]!
    bl _bx_randf
    ldr s1, [sp], #16
    fsub s0, s1, s0
    LF s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s1, s0, s1
    fmov s0, #1.0
    mov x0, x19
    mov w1, #SND_item_firecharge_use
    bl _bx_sndv
    b Lret1
bu_fail:
    RET USE_FAIL
; bu_canlight(x0 P, w1 state) -> 1 a dry unlit campfire or candle, or an unlit candle cake (dispenser.rs can_light)
bu_canlight:
    PRO
    ARGS
    GP w20, lit
    cbnz w0, Lret0
    BTAG w20, candle_cakes, Lret1
    GP w20, waterlogged
    cbnz w0, Lret0
    BTAG w20, campfires, Lret1
    BTAG w20, candles, Lret1
    b Lret0
; bu_fire(x0 P, w1 forward) -> 1 when fire burns there now: BaseFireBlock.canBePlacedAt, then the fire, whose onPlace
; fills a nether portal
FN _bx_fireplace
bu_fire:
    PRO
    ARGS
    mov w21, w1
    GET x19
    BNSF w0, SF_AIR, Lret0
    mov x0, x19
    bl _bx_fireat
    mov w20, w0
    mov x0, x19
    bl _bx_inworld
    cbz w0, 1f
    mov x0, x19
    mov w1, w20
    bl _bx_survive
    cbnz w0, 4f
1:  ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #1
    b.hi Lret0                          ; portals burn in the overworld and the nether
    mov w22, #0
2:  GETN x19, w22
    BTAG w0, nether_portal_frame, 3f
    add w22, w22, #1
    cmp w22, #6
    b.lo 2b
    b Lret0
3:  lsr w9, w21, #1                     ; 1 north and south: along x
    cmp w9, #1
    cset w1, eq
    cbnz w9, 31f
    RND 2                               ; a dispenser that looks up or down
    cmp w0, #0
    cset w1, eq
31: mov x0, x19
    bl _bx_portal_empty
    cbz w0, Lret0
4:  SET3
    b Lret1
; _blk_ignite(LVL*, w1 x, w2 y, w3 z, w4 forward direction) -> 0 nothing, 1 fire set there, 2 a campfire or candle lit: what
; a dispenser's flint and steel does to the block in front of it. No sound
FN _blk_ignite
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    mov w1, w0
    mov x0, x19
    bl bu_canlight
    cbz w0, 1f
    SP w20, lit, #1
    SET3
    GEV x19, block_change
    mov w0, #2
    LEAVE
1:  mov x0, x19
    mov w1, w21
    bl bu_fire
    cbz w0, 2f
    GEV x19, block_place
    mov w0, #1
2:  LEAVE

; _use_tool(LVL*, const HT*, w2 item, w3 UCF_ flags, s0 yaw, x4 UR*) -> w0 USE_: axe, hoe, shovel, honeycomb, flint and steel,
; fire charge, bone meal on the clicked block (Item.useOn). USE_PASS: none of these, or nothing to do. In adventure
; mode ask can_place_on first. A shield in the off hand stops axe, hoe, shovel and honeycomb: UCF_SHIELD.
FN _use_tool
    BXENTER UC_SIZE
    mov x9, sp
    bl bu_context
    GET x19
    mov w20, w0
    ldr w22, [sp, #UC_ITEM]
    cbz w22, 8f
    ldr w9, [sp, #UC_FLAGS]
    tbnz w9, #UCF_SHIELD, 2f
    ADR x9, bu_itf
    ldrb w23, [x9, w22, uxtw]
    ADR x24, bu_axe
    tbnz w23, #ITF_AXE, 1f
    ADR x24, bu_hoe
    tbnz w23, #ITF_HOE, 1f
    ADR x24, bu_shovel
    tbnz w23, #ITF_SHOVEL, 1f
    HELD w9, honeycomb
    cmp w22, w9
    b.eq bu_t_honeycomb
2:
.irp i, flint_and_steel, fire_charge, bone_meal, shears
    HELD w9, \i
    cmp w22, w9
    b.eq bu_t_\i
.endr
8:  mov w0, #USE_PASS
    LEAVE
bu_t_honeycomb:
    ADR x24, bu_wax
    b 1f
bu_t_flint_and_steel:
    ADR x24, bu_flint
    b 1f
bu_t_fire_charge:
    ADR x24, bu_charge
    b 1f
bu_t_shears:
    ADR x24, bu_shears
    b 1f
bu_t_bone_meal:
    ADR x24, bu_meal
1:  mov x0, x19
    mov w1, w20
    mov x2, sp
    blr x24
    LEAVE

; ---------------------------------------------------------------- bone meal (level/bonemeal.rs)
bu_meal:                                ; BoneMealItem.useOn
    PRO
    ARGS
    mov x0, x19
    ldr w1, [x21, #UC_FACE]
    bl bu_mealon
    cbz w0, Lret0
    ldr x9, [x21, #UC_OUT]
    mov w10, #1
    str w10, [x9, #UR_CONSUME]
    b Lret1
; bu_mealon(x0 P, w1 clicked face or -1) -> 1 used up. Without a face (a dispenser) water plants grow at P itself
bu_mealon:
    PRO
    mov x19, x0
    mov w21, w1
    bl bu_crop
    cbnz w0, 2f
    mov x0, x19
    mov w1, w21
    tbnz w21, #31, 1f
    GET x19
    BNSTUR w0, w21, Lret0
    NB x19, x19, w21
    mov x0, x19
    mov w1, w21
1:  bl bu_waterplant
    cbz w0, Lret0
2:  mov x0, x19
    mov w1, #1505
    mov w2, #15
    bl _bx_levent
    b Lret1
; _blk_bonemeal(LVL*, w1 x, w2 y, w3 z, w4 clicked face or -1) -> 1 when the bone meal is used up
FN _blk_bonemeal
    BXENTER
    PK x0, w1, w2, w3
    mov w1, w4
    bl bu_mealon
    LEAVE
; bu_crop(x0 P) -> 1 when the block there takes bone meal, whether or not it grows (BoneMealItem.growCrop)
bu_crop:
    PRO
    mov x19, x0
    bl _bx_get
    mov w20, w0
    BEH x9, w20
    ldrh w9, [x9, #BH_IFACE]
    TBZ w9, #BI_BONEMEAL, Lret0
    mov x0, x19
    mov w1, w20
    bl _bx_bmvalid
    cbz w0, Lret0
    mov x0, x19
    mov w1, w20
    bl _bx_bonemeal
    b Lret1

.macro CHANCE v                         ; isBonemealSuccess: leaves when nextFloat is not below v
    bl _bx_randf
    LF s1, \v
    fcmp s0, s1
    b.pl Lret
.endm
.macro VALIDIF cond                     ; the answer of BMVALID from the flags
    cset w0, \cond
    b Lret
.endm
; bu_shuffle(x0 u8*, w1 n): Util.shuffle
bu_shuffle:
    PRO
    mov x19, x0
    mov w20, w1
1:  cmp w20, #2
    b.lo Lret
    mov w1, w20
    bl _bx_rand
    sub w20, w20, #1
    ldrb w9, [x19, w20, uxtw]
    ldrb w10, [x19, w0, uxtw]
    strb w10, [x19, w20, uxtw]
    strb w9, [x19, w0, uxtw]
    b 1b
; bu_hop(x0 P) -> x0 P up to one step away: bone meal's wandering
bu_hop:
    PRO
    mov x19, x0
    RND 3
    sub w20, w0, #1
    RND 3
    sub w21, w0, #1
    RND 3
    mul w21, w21, w0
    add w21, w21, w21, lsr #31
    asr w21, w21, #1                    ; divided by 2 towards zero
    RND 3
    sub w3, w0, #1
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _bx_offs
    b Lret
; bu_oftag(w0 T_) -> w0 default state of a random member, -1 of an empty tag (Registry.getRandomElementOf). The tags asked
; for list their members in registry order
bu_oftag:
    PRO
    mov w9, #TAGW
    ldr x19, [x28, #BX_TAGB]
    umaddl x19, w0, w9, x19
    mov w20, #0
    mov w21, #0
1:  ldrb w9, [x19, w21, uxtw]
    fmov s0, w9
    cnt v0.8b, v0.8b
    fmov w9, s0
    add w20, w20, w9
    add w21, w21, #1
    cmp w21, #TAGW
    b.lo 1b
    cbz w20, LretN
    mov w1, w20
    bl _bx_rand
    mov w21, #0
2:  lsr w9, w21, #3
    ldrb w9, [x19, w9, uxtw]
    and w10, w21, #7
    lsr w9, w9, w10
    tbz w9, #0, 3f
    cbz w0, 4f
    sub w0, w0, #1
3:  add w21, w21, #1
    b 2b
4:  DEFB w0, w21
    b Lret

; saplings, propagules, azaleas, mushrooms, fungi
ONF bv_sapling, BMVALID, Sapling, Mushroom
    mov x0, x19
    mov w1, w20
    mov w2, #FX_TREECAN
    mov w3, #-1
    bl bu_ask
    TBNZ w0, #31, Lret0a
    add x0, x19, w0, uxtw
    bl _bx_inheight
    b Lret
Lret0a:
    b Lret0
ONF bg_sapling, BONEMEAL, Sapling
    CHANCE 0.45
bg_tree:
    mov x0, x19
    mov w1, w20
    bl _bx_treestep
    b Lret
ONF bv_propagule, BMVALID, MangrovePropagule
    GP w20, hanging
    cbz w0, Lret1
    GP w20, age
    cmp w0, #4
    VALIDIF ne
ONF bg_propagule, BONEMEAL, MangrovePropagule
    GP w20, hanging
    cbz w0, 1f
    CYC age
    SETF 2
    b Lret
1:  CHANCE 0.45
    b bg_tree
ONF bg_mushroom, BONEMEAL, Mushroom
    CHANCE 0.4
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    mov w0, w20
    bl bu_featname
    mov x1, x0
    mov x0, x19
    bl bu_feature
    cbnz w0, Lret
    SET3
    b Lret
bu_featname:                            ; (w0 state) -> x0 cstr the feature its behaviour record names. Leaf
    BEH x9, w0
    ldr w9, [x9, #BH_FEATURE]
    ldr x0, [x28, #BX_BSTR]
    add x0, x0, x9
    ret
ONF bv_fungus, BMVALID, NetherFungus    ; only on its own nylium
    NBI x0, x19, DU
    bl _bx_inheight
    cbz w0, Lret
    BEH x9, w20
    ldrh w22, [x9, #BH_LINK]
    GETI x19, DD
    BLKOF w9, w0
    add w9, w9, #1
    cmp w9, w22
    VALIDIF eq
ONF bg_fungus, BONEMEAL, NetherFungus
    CHANCE 0.4
    mov x22, x19
bu_place:                               ; its feature at x22
    mov w0, w20
    bl bu_featname
    mov x1, x0
    mov x0, x22
    bl bu_feature
    b Lret
ONF bv_azalea, BMVALID, Azalea
    mov x0, x19
    mov w1, w20
    mov w2, #FX_TREECAN
    mov w3, #-1
    bl bu_ask
    TBNZ w0, #31, Lret0a
    add w0, w0, #2
    add x0, x19, w0, uxtw
    bl _bx_inheight
    cbz w0, Lret
    GETI x19, DU
    FLU w9, w0
    cmp w9, #0
    VALIDIF eq
ONF bg_azalea, BONEMEAL, Azalea
    CHANCE 0.45
    mov x0, x19
    mov w1, w20
    mov w2, #FX_TREE
    mov w3, #0
    bl bu_ask
    b Lret
; ground that spreads what grows on it
ONF bv_grass, BMVALID, Grass, Nylium, BambooSapling
    NAIR x19, DU, Lret0
    NBI x0, x19, DU
    bl _bx_inheight
    b Lret
ONF bg_grass, BONEMEAL, Grass
    NBI x21, x19, DU
    mov w22, #0
1:  mov x23, x21
    lsr w24, w22, #4
2:  cbz w24, 3f
    mov x0, x23
    bl bu_hop
    mov x23, x0
    GETI x23, DD
    SAMEB w0, w20
    b.ne 4f
    GET x23
    BSF w0, SF_FULLCOLL, 4f
    sub w24, w24, #1
    b 2b
3:  mov x0, x23
    bl bu_grassfx
4:  add w22, w22, #1
    cmp w22, #128
    b.lo 1b
    b Lret
bu_grassfx:                             ; (x0 P): GrassBlock.placeBonemealEffect
    PRO
    mov x19, x0
    bl _bx_get
    mov w20, w0
    BNEB w20, short_grass, 1f
    CHANCE 0.1
    mov x0, x19
    mov w1, w20
    bl _bx_bmvalid
    cbz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_bonemeal
    b Lret
1:  BNSF w20, SF_AIR, Lret
    INH x19, Lret
    bl _bx_randf
    fmov s1, #0.125
    fcmp s0, s1
    b.pl 2f
    mov x0, x19
    mov w1, #0
    mov w2, #FX_BIOMEFLOWER
    mov w3, #0
    bl bu_ask
    b Lret
2:  mov x0, x19
    CSTR x1, "minecraft:grass_bonemeal"
    bl bu_feature
    b Lret
ONF bg_nylium, BONEMEAL, Nylium
    NBI x0, x19, DU
    CSTR x1, "minecraft:nylium_bonemeal"
    bl bu_feature
    b Lret
ONF bg_bamboosprout, BONEMEAL, BambooSapling
    mov x0, x19
    bl _bx_bamboosprout
    b Lret
; bu_nylium(x0 P) -> w0 1 warped | 2 crimson nylium within a block of P
bu_nylium:
    PRO
    mov x19, x0
    mov w20, #0
    mov w21, #-1
1:  mov w22, #-1
2:  mov w23, #-1
3:  mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _bx_offs
    bl _bx_get
    mov w24, w0
    BNTAG w24, nylium, 6f
    BNEB w24, warped_nylium, 5f
    orr w20, w20, #1
    b 6f
5:  BNEB w24, crimson_nylium, 6f
    orr w20, w20, #2
6:  add w23, w23, #1
    cmp w23, #1
    b.le 3b
    add w22, w22, #1
    cmp w22, #1
    b.le 2b
    add w21, w21, #1
    cmp w21, #1
    b.le 1b
    b LretS
ONF bv_netherrack, BMVALID, Netherrack
    GETI x19, DU
    BNSF w0, SF_SKYDOWN, Lret0
    mov x0, x19
    bl bu_nylium
    cmp w0, #0
    VALIDIF ne
ONF bg_netherrack, BONEMEAL, Netherrack
    mov x0, x19
    bl bu_nylium
    cbz w0, Lret
    mov w22, w0
    cmp w0, #3
    b.ne 1f
    bl _bx_randb
    mov w9, #2
    cmp w0, #0
    csinc w22, w9, wzr, eq
1:  DEFN w20, warped_nylium
    cmp w22, #1
    b.eq 2f
    DEFN w20, crimson_nylium
2:  SET3
    b Lret
ONF bv_placer, BMVALID, BonemealableFeaturePlacer
    NAIR x19, DU, Lret0
    b Lret1
ONF bg_placer, BONEMEAL, BonemealableFeaturePlacer
    NBI x22, x19, DU
    b bu_place
ONF bv_rooted, BMVALID, RootedDirt
    NAIR x19, DD, Lret0
    NBI x0, x19, DD
    bl _bx_inheight
    b Lret
ONF bg_rooted, BONEMEAL, RootedDirt
    NBI x19, x19, DD
    DEFN w20, hanging_roots
    SET3
    b Lret
ONF bv_mangrove, BMVALID, MangroveLeaves
    NAIR x19, DD, Lret0
    b Lret1
ONF bg_mangrove, BONEMEAL, MangroveLeaves
    NBI x19, x19, DD
    DEFN w20, mangrove_propagule
    SP w20, hanging, #1
    SP w20, age, #0
    SETF 2
    b Lret
; crops
ONF bv_crop, BMVALID, Crop
    mov w0, w20
    bl _bx_cropmax
    mov w22, w0
    GP w20, age
    cmp w0, w22
    VALIDIF lt
ONF bg_crop, BONEMEAL, Crop
    mov w22, #1
    BISA w20, TorchflowerCrop, 1f
    RND 4
    add w22, w0, #2
    BNISA w20, Beetroot, 1f
    mov w9, #3
    udiv w22, w22, w9
1:  mov w0, w20
    bl _bx_cropmax
    mov w23, w0
    GP w20, age
    add w1, w0, w22
    cmp w1, w23
    csel w1, w1, w23, lt
    mov w0, w20
    bl _bx_cropage
    mov w20, w0
    SETF 2
    b Lret
ONF bv_stem, BMVALID, Stem
    GP w20, age
    cmp w0, #7
    VALIDIF ne
ONF bg_stem, BONEMEAL, Stem
    RND 4
    add w22, w0, #2
    GP w20, age
    add w22, w22, w0
    mov w9, #7
    cmp w22, #7
    csel w22, w22, w9, lt
    SP w20, age, w22
    SETF 2
    cmp w22, #7
    b.ne Lret
    mov x0, x19
    mov w1, w20
    bl _bx_random
    b Lret
; bu_pitcherlow(x0 P, w1 state) -> x0 P of its lower half, 0 without one; w1 its state
bu_pitcherlow:
    PRO
    ARGS
    BNEB w20, pitcher_crop, 1f
    GP w20, half
    cmp w0, #HALF_LOWER
    b.eq 2f
1:  NBI x19, x19, DD
    GET x19
    mov w20, w0
    BNEB w20, pitcher_crop, Lret0x
    GP w20, half
    cmp w0, #HALF_LOWER
    b.ne Lret0x
2:  mov x0, x19
    mov w1, w20
    b Lret
Lret0x:
    mov x0, #0
    b Lret
ONF bv_pitcher, BMVALID, PitcherCrop
    mov x0, x19
    mov w1, w20
    bl bu_pitcherlow
    cbz x0, Lret0
    mov x19, x0
    mov w20, w1
    GP w20, age
    mov w22, w0
    cmp w22, #4
    b.ge Lret0
    mov x0, x19
    mov w1, #0
    bl _bx_bright
    cmp w0, #8
    b.lt Lret0
    NBI x23, x19, DU
    INH x23, Lret0
    cmp w22, #2
    b.lt Lret1
    GET x23
    BSF w0, SF_AIR, Lret1
    BEQB w0, pitcher_crop, Lret1
    b Lret0
ONF bg_pitcher, BONEMEAL, PitcherCrop
    mov x0, x19
    mov w1, w20
    bl bu_pitcherlow
    cbz x0, Lret
    mov w2, #1
    bl _bx_pitchergrow
    b Lret
.macro OLDER name, key, cls:vararg      ; one step of a number property
ONF \name, BONEMEAL, \cls
    GP w20, \key
    add w0, w0, #1
    SP w20, \key, w0
    SETF 2
    b Lret
.endm
.macro YOUNGER name, key, max, cls:vararg
ONF \name, BMVALID, \cls
    GP w20, \key
    cmp w0, #\max
    VALIDIF lt
.endm
YOUNGER bv_cocoa, age, 2, Cocoa
YOUNGER bv_berry, age, 3, SweetBerryBush
YOUNGER bv_shelfm, age, 1, ShelfMushroom
OLDER bg_age, age, Cocoa, SweetBerryBush, ShelfMushroom
; bu_bamboo(x0 P) -> w0 bamboo above P, w1 height of the whole row
bu_bamboo:
    PRO
    mov x19, x0
    mov w1, #1
    bl _bx_bambooheight
    mov w20, w0
    mov x0, x19
    mov w1, #-1
    bl _bx_bambooheight
    add w1, w0, w20
    add w1, w1, #1
    mov w0, w20
    b Lret
; bu_bamboocan(x0 P of the top, w1 height) -> 1 it can grow on
bu_bamboocan:
    PRO
    ARGS
    cmp w20, #16
    b.ge Lret0
    GET x19
    mov w1, #K_stage
    bl _bx_pget
    cmp w0, #1
    b.eq Lret0
    NAIR x19, DU, Lret0
    NBI x0, x19, DU
    bl _bx_inheight
    b Lret
ONF bv_bamboo, BMVALID, BambooStalk
    mov x0, x19
    bl bu_bamboo
    add x0, x19, w0, uxtw
    bl bu_bamboocan
    b Lret
ONF bg_bamboo, BONEMEAL, BambooStalk
    mov x0, x19
    bl bu_bamboo
    add x19, x19, w0, uxtw              ; top
    mov w22, w1
    RND 2
    add w23, w0, #1
1:  mov x0, x19
    mov w1, w22
    bl bu_bamboocan
    cbz w0, Lret
    GET x19
    mov w1, w0
    mov x0, x19
    mov w2, w22
    bl _bx_bamboogrow
    NBI x19, x19, DU
    add w22, w22, #1
    subs w23, w23, #1
    b.ne 1b
    b Lret
; grass and flowers
bu_grown:                               ; (w0 short grass or fern) -> w0 the tall one. Leaf
    BEQB w0, fern, 1f
    DEFN w0, tall_grass
    ret
1:  DEFN w0, large_fern
    ret
ONF bv_shortgrass, BMVALID, TallGrass
    mov w0, w20
    bl bu_grown
    mov w1, w0
    mov x0, x19
    bl _bx_survive
    cbz w0, Lret
    NAIR x19, DU, Lret0
    NBI x0, x19, DU
    bl _bx_inheight
    b Lret
ONF bg_shortgrass, BONEMEAL, TallGrass  ; DoublePlantBlock.placeAt
    mov w0, w20
    bl bu_grown
    mov w20, w0
    mov w22, #HALF_LOWER
1:  SP w20, half, w22
    mov x0, x19
    bl _bx_waterat
    SP w20, waterlogged, w0
    SETF 2
    cbz w22, Lret                       ; HALF_UPPER
    mov w22, #HALF_UPPER
    NBI x19, x19, DU
    b 1b
ON bv_always, BMVALID, TallFlower, FlowerBed, ShortDryGrass
    mov w0, #1
    ret
ONF bg_tallflower, BONEMEAL, TallFlower
bu_popself:
    BLKOF w9, w20
    ldr x10, [x28, #BX_BK]
    add x10, x10, x9, lsl #6
    ldrh w1, [x10, #BK_ITEM]
    mov x0, x19
    mov w2, #1
    mov w3, #-1
    bl _bx_pop
    b Lret
ONF bg_flowerbed, BONEMEAL, FlowerBed
    GP w20, flower_amount
    cmp w0, #4
    b.ge bu_popself
    add w0, w0, #1
    SP w20, flower_amount, w0
    SETF 2
    b Lret
; bu_spread(x0 P, w1 state to put there, w2 shuffled) -> x0 a side where it can grow, 0 none
; (BonemealableBlock.getSpreadableNeighbourPos)
bu_spread:
    PRO 16
    ARGS
    ADR x9, _bx_horiz
    ldr w9, [x9]
    str w9, [sp]
    cbz w21, 1f
    mov x0, sp
    mov w1, #4
    bl bu_shuffle
1:  mov w22, #0
2:  ldrb w9, [sp, w22, uxtw]
    NB x23, x19, w9
    GET x23
    BNSF w0, SF_AIR, 3f
    mov x0, x23
    mov w1, w20
    bl _bx_survive
    cbz w0, 3f
    mov x0, x23
    b Lret
3:  add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    b Lret0x
ONF bv_bush, BMVALID, Bush, FireflyBush
    mov w1, w20
1:  mov x0, x19
    mov w2, #0
    bl bu_spread
    cmp x0, #0
    VALIDIF ne
ONF bv_drytall, BMVALID, TallDryGrass
    DEFN w1, short_dry_grass
    b 1b
ONF bg_bush, BONEMEAL, Bush, FireflyBush
1:  mov x0, x19
    mov w1, w20
    mov w2, #1
    bl bu_spread
    cbz x0, Lret
    mov x19, x0
    BLKOF w9, w20
    DEFB w20, w9
    SET3
    b Lret
ONF bg_drytall, BONEMEAL, TallDryGrass
    DEFN w20, short_dry_grass
    b 1b
ONF bg_dryshort, BONEMEAL, ShortDryGrass
    DEFN w20, tall_dry_grass
    SET3
    b Lret
; vines and kelp
bu_growdir:                             ; (w0 state) -> w0 the way it grows. Leaf
    BEH x9, w0
    ldrb w9, [x9, #BH_FLAGS]
    ubfx w9, w9, #BF_GROWDOWN, #1
    eor w0, w9, #1                      ; DU is 1
    ret
; bu_growinto(x0 P, w1 head) -> 1 when a head of that kind can grow into the block at P
bu_growinto:
    PRO
    ARGS
    GET x19
    mov w21, w0
    BISA w20, Kelp, 1f
    BNSF w21, SF_AIR, Lret0
    b 2f
1:  BNEB w21, water, Lret0
2:  mov x0, x19
    bl _bx_inheight
    b Lret
ONF bv_head, BMVALID, GrowingPlantHead
bu_headvalid:                           ; x19 head, w20 its state
    mov w0, w20
    bl bu_growdir
    NB x0, x19, w0
    mov w1, w20
    bl bu_growinto
    b Lret
ONF bg_head, BONEMEAL, GrowingPlantHead
    mov x0, x19
    mov w1, w20
    bl bu_headgrow
    b Lret
bu_headgrow:                            ; (x0 P, w1 head): GrowingPlantHeadBlock.performBonemeal
    PRO 16
    ARGS
    mov w0, w20
    bl bu_growdir
    mov w22, w0
    NB x23, x19, w22
    GP w20, age
    mov w24, w0
    mov w25, #1
    BISA w20, TwistingVines, 1f
    BNISA w20, WeepingVines, 3f
1:  mov w25, #0                         ; NetherVines.getBlocksToGrowWhenBonemealed
    fmov d0, #1.0
    str d0, [sp]
2:  bl _bx_randd
    ldr d1, [sp]
    fcmp d0, d1
    b.pl 3f
    ldr d2, bu_vine
    fmul d1, d1, d2
    str d1, [sp]
    add w25, w25, #1
    b 2b
3:  cbz w25, Lret
    mov x0, x23
    mov w1, w20
    bl bu_growinto
    cbz w0, Lret
    add w24, w24, #1
    mov w9, #25
    cmp w24, #25
    csel w24, w24, w9, lt
    SP w20, age, w24
    mov x0, x23
    mov w1, w20
    bl _bx_set3
    NB x23, x23, w22
    sub w25, w25, #1
    b 3b
.p2align 3
bu_vine: .double 0.826
ONF bv_berries, BMVALID, CaveVines, CaveVinesPlant
    GP w20, berries
    cmp w0, #1
    VALIDIF ne
ONF bg_berries, BONEMEAL, CaveVines, CaveVinesPlant
    SP w20, berries, #1
    SETF 2
    b Lret
; bu_connected(x0 P, w1 body block, w2 dir, w3 head block) -> x0 the head at the end of the row, 0 none
; (BlockUtil.getTopConnectedBlock)
bu_connected:
    PRO
    ARGS
    mov w22, w3
1:  NB x19, x19, w21
    GET x19
    BLKOF w9, w0
    cmp w9, w20
    b.ne 2f
    mov x0, x19
    bl _bx_loaded
    cbz w0, Lret0x
    mov x0, x19
    bl _bx_inworld
    cbz w0, Lret0x
    b 1b
2:  cmp w9, w22
    b.ne Lret0x
    mov x0, x19
    b Lret
bu_headof:                              ; (x0 P, w1 body) -> x0 its head or 0
    PRO
    ARGS
    mov w0, w20
    bl _bx_growpair
    mov w22, w0
    mov w0, w20
    bl bu_growdir
    mov w2, w0
    mov w3, w22
    BLKOF w1, w20
    mov x0, x19
    bl bu_connected
    b Lret
ONF bv_body, BMVALID, GrowingPlantBody
    mov x0, x19
    mov w1, w20
    bl bu_headof
    cbz x0, Lret0
    mov x19, x0
    GET x19
    mov w20, w0
    b bu_headvalid
ONF bg_body, BONEMEAL, GrowingPlantBody
    mov x0, x19
    mov w1, w20
    bl bu_headof
    cbz x0, Lret
    mov x19, x0
    GET x19
    mov w1, w0
    mov x0, x19
    bl bu_headgrow
    b Lret
; under water
ONF bv_seagrass, BMVALID, Seagrass
    GETI x19, DU
    BEQB w0, water, Lret1
    b Lret0
ONF bg_seagrass, BONEMEAL, Seagrass
    DEFN w20, tall_seagrass
    SP w20, half, #HALF_LOWER
    SETF 2
    SP w20, half, #HALF_UPPER
    NBI x19, x19, DU
    SETF 2
    b Lret
ONF bv_pickle, BMVALID, SeaPickle
    GP w20, waterlogged
    cmp w0, #1
    b.ne Lret0
    GETI x19, DD
    BTAG w0, coral_blocks, Lret1
    b Lret0
ONF bg_pickle, BONEMEAL, SeaPickle      ; a diamond of 13 columns, two blocks high
    mov w22, #0                         ; x + 2
    mov w23, #1                         ; columns in this row
    mov w24, #0                         ; first z, negated
1:  mov w25, #0
2:  mov w26, #-1                        ; y
3:  sub w1, w22, #2
    mov w2, w26
    sub w3, w25, w24
    mov x0, x19
    bl _bx_offs
    mov x27, x0
    cmp x27, x19
    b.eq 4f
    RND 6
    cbnz w0, 4f
    GET x27
    BNEB w0, water, 4f
    GETI x27, DD
    BNTAG w0, coral_blocks, 4f
    RND 4
    add w21, w0, #1
    BLKOF w9, w20
    DEFB w1, w9
    SP w1, pickles, w21
    mov x0, x27
    bl _bx_set3
4:  adds w26, w26, #1
    b.eq 3b
    add w25, w25, #1
    cmp w25, w23
    b.lo 2b
    cmp w22, #2
    b.hs 5f
    add w23, w23, #2
    add w24, w24, #1
    b 6f
5:  sub w23, w23, #2
    sub w24, w24, #1
6:  add w22, w22, #1
    cmp w22, #5
    b.lo 1b
    SP w20, pickles, #4
    SETF 2
    b Lret
; dripleaves
bu_leafinto:                            ; (x0 P) -> 1 when a big dripleaf can grow there
    PRO
    mov x19, x0
    INH x19, Lret0
    GET x19
    BSF w0, SF_AIR, Lret1
    BEQB w0, water, Lret1
    BEQB w0, small_dripleaf, Lret1
    b Lret0
bu_leafset:                             ; (x0 P, w1 the plant's state, w2 facing), wet where a source is
    PRO
    ARGS
    GET x19
    FLU w9, w0
    mov w10, #0x801
    cmp w9, w10
    cset w9, eq
    SP w20, waterlogged, w9
    SP w20, facing, w21
    SET3
    b Lret
.macro LEAF xp, n                       ; w22 = facing
    DEFN w1, \n
    mov x0, \xp
    mov w2, w22
    bl bu_leafset
.endm
ONF bv_bigleaf, BMVALID, BigDripleaf
    NBI x0, x19, DU
    bl bu_leafinto
    b Lret
ONF bg_bigleaf, BONEMEAL, BigDripleaf
bu_leafup:                              ; the leaf at x19 becomes stem, a new one on top
    GP w20, facing
    mov w22, w0
    LEAF x19, big_dripleaf_stem
    NBI x19, x19, DU
    LEAF x19, big_dripleaf
    b Lret
.macro LEAFHEAD                         ; x0 = the leaf on top of the stem at x19
    BLKOF w1, w20
    NBLK w3, big_dripleaf
    mov w2, #DU
    mov x0, x19
    bl bu_connected
.endm
ONF bv_leafstem, BMVALID, BigDripleafStem
    LEAFHEAD
    cbz x0, Lret0
    NBI x0, x0, DU
    bl bu_leafinto
    b Lret
ONF bg_leafstem, BONEMEAL, BigDripleafStem
    LEAFHEAD
    cbz x0, Lret
    mov x19, x0
    b bu_leafup
ONF bv_smallleaf, BMVALID, SmallDripleaf ; hasOtherHalf
    GP w20, half
    mov w22, w0
    mov w9, #DU
    cmp w22, #HALF_LOWER
    csel w9, w9, wzr, eq
    GETN x19, w9
    mov w23, w0
    SAMEB w23, w20
    b.ne Lret0
    GP w23, half
    cmp w0, w22
    VALIDIF ne
ONF bg_smallleaf, BONEMEAL, SmallDripleaf
    mov x0, x19
    mov w1, w20
    bl bv_smallleaf
    cbz w0, Lret
    GP w20, half
    cmp w0, #HALF_LOWER
    b.eq 1f
    NBI x19, x19, DD
    GET x19
    mov w20, w0
1:  GETI x19, DU
    FLU w0, w0
    bl _bx_legacy
    mov w1, w0
    NBI x0, x19, DU
    mov w2, #18
    bl _bx_set
    GP w20, facing
    mov w22, w0
    RND 4                               ; BigDripleafBlock.placeWithRandomHeight
    add w23, w0, #2
    mov w24, #0
    mov x25, x19
2:  cmp w24, w23
    b.hs 3f
    mov x0, x25
    bl bu_leafinto
    cbz w0, 3f
    add w24, w24, #1
    NBI x25, x25, DU
    b 2b
3:  subs w24, w24, #1
    b.le 4f
    LEAF x19, big_dripleaf_stem
    NBI x19, x19, DU
    b 3b
4:  LEAF x19, big_dripleaf
    b Lret
; glow lichen: MultifaceSpreader
; bu_lichen(x0 P, w1 state, w2 face it spreads from, w3 direction) -> x0 P, w1 face of the new patch; x0 0 none
bu_lichen:
    PRO
    ARGS
    mov w22, w3
    lsr w9, w21, #1
    cmp w9, w22, lsr #1
    b.eq Lret0x
    mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbz w0, Lret0x
    mov w0, w20
    mov w1, w22
    bl _bx_dirbool
    cbnz w0, Lret0x
    mov w23, #0
1:  mov x24, x19                        ; the same block, the same plane, around the corner
    mov w25, w22
    cbz w23, 2f
    NB x24, x19, w22
    mov w25, w21
    cmp w23, #1
    b.eq 2f
    NB x24, x24, w21
    eor w25, w22, #1
2:  GET x24
    mov w26, w0
    BSF w26, SF_AIR, 3f
    SAMEB w26, w20
    b.ne 21f
    mov w0, w26
    mov w1, w25
    bl _bx_dirbool
    cbnz w0, 4f
    b 3f
21: BNEB w26, water, 4f
    FLU w9, w26
    mov w10, #0x801
    cmp w9, w10
    b.ne 4f
3:  GETN x24, w25
    mov w1, w25
    bl _bx_attach
    cbz w0, 4f
    mov x0, x24
    mov w1, w25
    b Lret
4:  add w23, w23, #1
    cmp w23, #3
    b.lo 1b
    b Lret0x
ONF bv_lichen, BMVALID, GlowLichen
    mov w22, #0
1:  mov w23, #0
2:  mov x0, x19
    mov w1, w20
    mov w2, w22
    mov w3, w23
    bl bu_lichen
    cbnz x0, Lret1
    add w23, w23, #1
    cmp w23, #6
    b.lo 2b
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    b Lret0
ON bg_lichen, BONEMEAL, GlowLichen      ; spreadFromRandomFaceTowardRandomDirection
    PRO 16
    ARGS
.macro ALLDIRS off
    MOV32 w9, 0x03020100
    str w9, [sp, #\off]
    mov w9, #0x0504
    strh w9, [sp, #\off+4]
    add x0, sp, #\off
    mov w1, #6
    bl bu_shuffle
.endm
    ALLDIRS 0
    mov w22, #0
1:  ldrb w23, [sp, w22, uxtw]
    mov w0, w20
    mov w1, w23
    bl _bx_dirbool
    cbz w0, 5f
    ALLDIRS 8
    mov w24, #0
2:  add x9, sp, #8
    ldrb w3, [x9, w24, uxtw]
    mov x0, x19
    mov w1, w20
    mov w2, w23
    bl bu_lichen
    cbz x0, 4f
    mov x25, x0
    mov w26, w1
    GET x25
    mov w27, w0
    SAMEB w27, w20
    b.eq 3f
    FLU w10, w27
    BLKOF w9, w20
    DEFB w27, w9
    mov w9, #0x801
    cmp w10, w9
    b.ne 3f
    SP w27, waterlogged, #1
3:  mov w0, w27
    mov w1, w26
    mov w2, #1
    bl _bx_dirset
    mov w1, w0
    mov x0, x25
    mov w2, #2
    bl _bx_set
    cbnz w0, Lret
4:  add w24, w24, #1
    cmp w24, #6
    b.lo 2b
5:  add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    b Lret
; moss
bu_mosstip:                             ; (x0 P, w1 hanging moss) -> x0 the block under its tip
    PRO
    ARGS
1:  NBI x19, x19, DD
    GET x19
    SAMEB w0, w20
    b.ne 2f
    UNP x19
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DMINY]
    cmp w2, w9
    b.ge 1b
2:  mov x0, x19
    b Lret
ONF bv_hangmoss, BMVALID, HangingMoss
    mov x0, x19
    mov w1, w20
    bl bu_mosstip
    mov x19, x0
    GET x19
    BNSF w0, SF_AIR, Lret0
    mov x0, x19
    bl _bx_inheight
    b Lret
ONF bg_hangmoss, BONEMEAL, HangingMoss
    mov x0, x19
    mov w1, w20
    bl bu_mosstip
    mov x19, x0
    GET x19
    BNSF w0, SF_AIR, Lret
    SP w20, tip, #1
    SET3
    b Lret
; bu_topper(x0 P, w1 pale moss carpet) -> w0 the climbing part that fits above it on every side, air when none
; (MossyCarpetBlock.createTopperWithSideChance)
bu_topper:
    PRO
    ARGS
    NBI x22, x19, DU
    GET x22
    mov w23, w0
    SAMEB w23, w20
    b.eq 1f
    BNSF w23, SF_REPLACEABLE, LretA
    b 2f
1:  GP w23, bottom
    cmp w0, #1
    b.eq LretA
2:  BLKOF w9, w20
    DEFB w24, w9
    SP w24, bottom, #0
    mov w0, w24
    mov x1, x22
    mov w2, #1
    bl _bx_mossyupd
    mov w20, w0
    bl _bx_mossyfaces
    cbz w0, LretA
    cmp w20, w23
    b.eq LretA
    b LretS
ONF bv_mossy, BMVALID, MossyCarpet
    GP w20, bottom
    cmp w0, #1
    b.ne Lret0
    mov x0, x19
    mov w1, w20
    bl bu_topper
    BSF w0, SF_AIR, Lret0
    b Lret1
ONF bg_mossy, BONEMEAL, MossyCarpet
    mov x0, x19
    mov w1, w20
    bl bu_topper
    mov w20, w0
    BSF w20, SF_AIR, Lret
    NBI x19, x19, DU
    SET3
    b Lret

; bu_waterplant(x0 P, w1 clicked face or -1) -> 1 when P is full water: seagrass, and corals in warm oceans, around it
; (BoneMealItem.growWaterPlant)
bu_waterplant:
    PRO
    ARGS
    GET x19
    bl bu_fullblock
    cbz w0, Lret0
    mov w21, #0
1:  mov x22, x19
    DEFN w23, seagrass
    lsr w24, w21, #4
2:  cbz w24, 3f
    mov x0, x22
    bl bu_hop
    mov x22, x0
    GET x22
    BSF w0, SF_FULLCOLL, 9f
    sub w24, w24, #1
    b 2b
3:  mov x0, x22
    mov w1, #0
    mov w2, #FX_CORALS
    mov w3, #0
    bl bu_ask
    cbz w0, 6f
    cbnz w21, 4f
    sub w9, w20, #DN                    ; the first one goes on the clicked wall
    cmp w9, #3
    b.hi 4f
    mov w0, #T_wall_corals
    bl bu_oftag
    tbnz w0, #31, 6f
    mov w23, w0
    SP w23, facing, w20
    b 6f
4:  RND 4
    cbnz w0, 6f
    mov w0, #T_underwater_bonemeals
    bl bu_oftag
    tbnz w0, #31, 6f
    mov w23, w0
6:  BNTAG w23, wall_corals, 7f
    mov w24, #4
61: mov x0, x22
    mov w1, w23
    bl _bx_survive
    cbnz w0, 7f
    RND 4
    ADR x9, _bx_horiz
    ldrb w9, [x9, w0, uxtw]
    SP w23, facing, w9
    subs w24, w24, #1
    b.ne 61b
7:  mov x0, x22
    mov w1, w23
    bl _bx_survive
    cbz w0, 9f
    GET x22
    mov w25, w0
    bl bu_fullblock
    cbz w0, 8f
    mov x0, x22
    mov w1, w23
    bl _bx_set3
    b 9f
8:  BNEB w25, seagrass, 9f
    GETI x22, DU
    BNEB w0, water, 9f
    RND 10
    cbnz w0, 9f
    mov x0, x22
    mov w1, w25
    bl _bx_bonemeal
9:  add w21, w21, #1
    cmp w21, #128
    b.lo 1b
    b Lret1
bu_fullblock:                           ; (w0 state) -> 1 the water block with the amount of a source. Leaf
    BNEB w0, water, 1f
    FLU w9, w0
    ubfx w9, w9, #8, #7
    cmp w9, #8
    cset w0, eq
    ret
1:  mov w0, #0
    ret

; ---------------------------------------------------------------- what hand use finds by name at init
.zerofill __DATA,__bss,bu_ids,NIT*2,3           ; u16 item ids by I_, 0xffff missing
.zerofill __DATA,__bss,bu_itf,MAXI,3            ; ITF_ bits by item
.zerofill __DATA,__bss,bu_potted,MAXB*2,3       ; block -> its potted block + 1
.zerofill __DATA,__bss,bu_ccake,MAXB*2,3        ; candle -> its candle cake + 1
.zerofill __DATA,__bss,bu_strip,MAXB*2,3        ; log -> its stripped block + 1
.section __TEXT,__const
bu_inames: BLK_ITEMS SLIST
.text
bp_init_use:
    PRO 128
    ldr w9, [x28, #BX_NI]
    cmp w9, #MAXI
    b.hi LretN
    ADR x19, bu_inames
    mov w20, #0
1:  mov x0, x19
    bl bp_name
    bl _item_find
    ADR x9, bu_ids
    strh w0, [x9, w20, uxtw #1]
    cmn w0, #1
    b.ne 2f
    ADR x9, _blk_missing
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
2:  mov x0, x19
    bl bp_next
    mov x19, x0
    add w20, w20, #1
    cmp w20, #NIT
    b.lo 1b
.macro ITAG name, bit
    CSTR x1, "minecraft:\name"
    mov w2, #1<<\bit
    bl bu_itag
.endm
    ITAG axes, ITF_AXE
    ITAG hoes, ITF_HOE
    ITAG shovels, ITF_SHOVEL
    ITAG douses_campfires, ITF_DOUSE
    ITAG noteblock_top_instruments, ITF_HEAD
    mov w20, #0                         ; the blocks
3:  DEFB w21, w20
    BEH x9, w21
    ldrh w22, [x9, #BH_LINK]
    add w23, w20, #1
    cbz w22, 5f
    sub w22, w22, #1
    BNISA w21, FlowerPot, 4f
    ADR x9, bu_potted
    strh w23, [x9, w22, uxtw #1]
    b 5f
4:  BNISA w21, CandleCake, 5f
    ADR x9, bu_ccake
    strh w23, [x9, w22, uxtw #1]
5:  ldr x9, [x28, #BX_BK]
    lsl w10, w20, #6
    add x9, x9, w10, uxtw
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x24, x0
    CSTR x1, "minecraft:stripped_"
    mov x2, #19
    bl _strncmp
    cbnz w0, 6f
    add x0, x24, #19
    bl bp_name
    bl _blk_find
    tbnz w0, #31, 6f
    ADR x9, bu_strip
    strh w23, [x9, w0, uxtw #1]
6:  add w20, w20, #1
    ldr w9, [x28, #BX_NB]
    cmp w20, w9
    b.lo 3b
    ADR x9, bu_potted                   ; an empty pot is no plant's
    strh wzr, [x9]
    b Lret0
bu_itag:                                ; (x1 cstr tag, w2 bit): sets it for the tag's items
    PRO
    mov w21, w2
    mov w0, #1
    bl _tag_find
    mov w19, w0
    mov w20, #0
1:  mov w0, w19
    mov w1, w20
    bl _tag_has
    cbz w0, 2f
    ADR x9, bu_itf
    ldrb w10, [x9, w20, uxtw]
    orr w10, w10, w21
    strb w10, [x9, w20, uxtw]
2:  add w20, w20, #1
    ldr w9, [x28, #BX_NI]
    cmp w20, w9
    b.lo 1b
    b Lret

; animal_land_golem.s has the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _golem_unstatue
.weak_definition _golem_unstatue
_golem_unstatue:
    mov w0, #0
    ret
.text
