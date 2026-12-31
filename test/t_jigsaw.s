; jigsaw.s: every jigsaw start a real Horizon server saved (test/sg_saves.py) is made again from its seed and chunk
; through _sg_begin, and all pieces, their boxes, turns, grounds and junctions are compared.
.include "test.inc"
.include "worldgen.inc"
.include "structure.inc"
.include "test/wgtest.inc"
.set F_PIECE, 56                ; bytes of a piece in the file, without junctions
.text
Linit:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x19, x0
    mov x1, #0                      ; the report in the pack
    CKCALL _cm_init
    mov x0, x19
    CKCALL _sg_make
    mov x0, x19
    CKCALL _dc_make                 ; ruined portals ask for the temperature
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl Tsaved
    CSTR x0, "jigsaw"
    bl _t_done
    LEAVE

; hash of the C string x0 -> w0, Java's
jhash:
    mov w9, #0
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    lsl w11, w9, #5
    sub w9, w11, w9
    add w9, w9, w10
    b 1b
2:  mov w0, w9
    ret

; the start of structure w25 (SD x24) that x21 = SW has in the chunk of record x20, once more: through _sg_start, and, when it is
; one at a fixed height with a first jigsaw and no aliases (ancient cities), through _jig_layout
.zerofill __DATA,__bss,again,8*4,3       ; starts equal, unequal, layouts equal, unequal
Tagain:
    ENTER 32
    ldr w9, [x21, #SW_NREF]
    ldr x10, [x21, #SW_REF]
1:  cbz w9, 9f
    sub w9, w9, #1
    ldr x22, [x10], #8
    ldr w11, [x22, #SR_SD]
    ldr x12, [x22, #SR_CX]
    ldur x13, [x20, #12]
    cmp w11, w25
    ccmp x12, x13, #0, eq
    b.ne 1b
    ADR x28, again
    mov x0, x21
    mov w1, w25
    ldp w2, w3, [x20, #12]
    CKCALL _sg_start
    mov x23, x0
    cbz x0, 2f
    ldr w9, [x23, #SR_NPC]
    ldr w10, [x22, #SR_NPC]
    cmp w9, w10
    b.ne 2f
    ldr x0, [x23, #SR_PC]
    ldr x1, [x22, #SR_PC]
    lsl w2, w9, #7
    bl _memcmp
    cbnz w0, 2f
    ldr x9, [x28]
    add x9, x9, #1
    str x9, [x28]
    b 3f
2:  ldr x9, [x28, #8]
    add x9, x9, #1
    str x9, [x28, #8]
    mov w10, #-1
    cbz x23, 21f
    ldr w10, [x23, #SR_NPC]
21: sxtw x10, w10
    ldr w11, [x22, #SR_NPC]
    ldr w0, [x24, #SD_NAME]
    stp x10, x11, [sp, #8]
    bl _pack_str
    str x0, [sp]
    CSTR x0, "      %s differs: %ld pieces, %ld in the start\n"
    bl _printf
3:  cbz x23, 4f
    mov x0, x23
    CKCALL _sg_start_free
4:  ldrb w9, [x24, #SD_KIND]
    ldrb w10, [x24, #SD_HMAP]
    ldr w11, [x24, #SD_NALIAS]
    orr w9, w9, w10
    orr w9, w9, w11
    ldr w11, [x24, #SD_HEIGHT+16]
    orr w9, w9, w11
    ldr w11, [x24, #SD_HEIGHT]
    orr w9, w9, w11
    cbnz w9, 9f
    ldr w0, [x24, #SD_SJIG]
    cbz w0, 9f
    bl _pack_str
    str x0, [sp, #16]
    ldr x9, [x21, #SW_SEC]
    ldr w10, [x9, #TH_POOLS]
    add x9, x9, x10
    ldrh w10, [x24, #SD_POOL]
    add x9, x9, x10, lsl #5
    ldr w0, [x9, #TPO_NAME]
    bl _pack_str
    mov x1, x0
    ldp w9, w10, [x20, #12]
    lsl w9, w9, #4
    lsl w10, w10, #4
    ldr w11, [x24, #SD_HEIGHT+4]
    stp w9, w11, [sp]
    str w10, [sp, #8]
    mov x0, x21
    ldr x2, [sp, #16]
    ldrb w3, [x24, #SD_DEPTH]
    mov x4, sp
    CKCALL _jig_layout
    cbz w0, 5f
    ; a layout may reach 128 blocks far: the start as it would be with that
    ldr x26, [x21, #SW_PC]
    ldr w27, [x21, #SW_NPC]
    lsl w0, w27, #7
    bl _malloc
    mov x1, x26
    mov x26, x0
    lsl w2, w27, #7
    bl _memcpy
    ldr x9, [x21, #SW_SG]           ; in a copy of the pack's table
    ldr w22, [x9, #SG_NSD]
    mov w10, #SD_BYTES
    mul w22, w22, w10
    mov w0, w22
    bl _malloc
    ldr x9, [x21, #SW_SG]
    ldr x1, [x9, #SG_SD]
    str x1, [sp, #24]
    str x0, [x9, #SG_SD]
    mov w2, w22
    bl _memcpy
    mov w9, #SD_BYTES
    umaddl x9, w25, w9, x0
    mov w10, #128
    stp w10, w10, [x9, #SD_DIST]
    mov x0, x21
    mov w1, w25
    ldp w2, w3, [x20, #12]
    CKCALL _sg_start
    mov x22, x0
    ldr x9, [sp, #24]
    ldr x10, [x21, #SW_SG]
    str x9, [x10, #SG_SD]
    cbz x0, 5f
    mov w9, w27
    ldr w10, [x22, #SR_NPC]
    cmp w9, w10
    b.ne 5f
    mov x0, x26
    ldr x1, [x22, #SR_PC]
    lsl w2, w9, #7
    bl _memcmp
    cbnz w0, 5f
    ldr x9, [x28, #16]
    add x9, x9, #1
    str x9, [x28, #16]
    b 9f
5:  ldr x9, [x28, #24]
    add x9, x9, #1
    str x9, [x28, #24]
    ldr w9, [x21, #SW_NPC]
    ldr w10, [x22, #SR_NPC]
    stp x9, x10, [sp]
    CSTR x0, "      a city's layout differs: %ld pieces, %ld in the start\n"
    bl _printf
9:  LEAVE

Tsaved:
    ENTER 80
    CSTR x0, "build/fixtures2/sg_saved.bin"
    add x1, sp, #64
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP sg_saved.bin\n"
    bl _printf
    LEAVE
1:  ldr w28, [x0], #4           ; starts left
    mov x20, x0
    stp xzr, xzr, [sp, #32]     ; equal, unequal
    stp xzr, xzr, [sp, #48]     ; pieces equal, starts of other kinds
Lstart:
    cbz w28, Lend
    sub w28, w28, #1
    ldr x0, [x20]
    ldr w1, [x20, #8]
    bl Lworld
    mov x19, x1
    ldp w1, w2, [x20, #12]
    mov x0, x19
    CKCALL _sg_begin
    ldr x21, [x19, #WT_STRUCT]
    ; the structure of that name
    ldr x22, [x21, #SW_SG]
    ldr w23, [x22, #SG_NSD]
    ldr x24, [x22, #SG_SD]
    mov w25, #0
2:  cmp w25, w23
    b.hs Lnone
    ldr w0, [x24, #SD_NAME]
    bl _pack_str
    mov x26, x0
    bl jhash
    ldr w9, [x20, #20]
    cmp w0, w9
    b.eq 3f
    add x24, x24, #SD_BYTES
    add w25, w25, #1
    b 2b
3:  bl Tagain
    ldrb w9, [x24, #SD_KIND]
    cbnz w9, Lother
    ldr w9, [x21, #SW_NREF]
    ldr x10, [x21, #SW_REF]
4:  cbz w9, Lnone
    sub w9, w9, #1
    ldr x22, [x10], #8
    ldr w11, [x22, #SR_SD]
    ldp w12, w13, [x22, #SR_CX]
    ldp w14, w15, [x20, #12]
    cmp w11, w25
    ccmp w12, w14, #0, eq
    ccmp w13, w15, #0, eq
    b.ne 4b
    ; x22 = our start
    ldr w23, [x22, #SR_NPC]
    ldr x24, [x22, #SR_PC]
    ldr w25, [x20, #24]
    add x27, x20, #32
    mov w21, #0
Lpiece:
    cmp w21, w25
    b.hs 6f
    cmp w21, w23
    b.hs Lbadpiece
    ldp x9, x10, [x27]          ; box
    ldr x11, [x27, #16]
    ldp x12, x13, [x24, #PI_BOX]
    ldr x14, [x24, #PI_BOX+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    b.ne Lbadpiece
    ldr x9, [x27, #24]
    ldr w10, [x27, #32]
    ldr x12, [x24, #PI_POS]
    ldr w13, [x24, #PI_POS+8]
    cmp x9, x12
    ccmp w10, w13, #0, eq
    b.ne Lbadpiece
    ldp w9, w10, [x27, #36]
    ldrb w12, [x24, #PI_ROT]
    ldr w13, [x24, #PI_GLD]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    b.ne Lbadpiece
    ; element
    ldr x9, [x19, #WT_STRUCT]
    ldr x9, [x9, #SW_SEC]
    ldr w10, [x9, #TH_ELEM]
    add x10, x9, x10
    ldr w11, [x24, #PI_EL]
    add x11, x10, x11, lsl #5
    ldrb w12, [x11, #EL_PROJ]
    ldr w13, [x27, #48]
    cmp w12, w13
    b.ne Lbadpiece
    ldrb w12, [x11, #EL_KIND]
    cmp w12, #3
    b.ne 5f
    ldr w11, [x11, #EL_SUB]
    add x11, x10, x11, lsl #5
    ldrb w12, [x11, #EL_KIND]
5:  ldr w0, [x11, #EL_FEAT]
    cmp w12, #2
    b.eq 5f
    ldrh w12, [x11, #EL_TPL]
    ldr w13, [x9, #TH_TPL]
    add x13, x9, x13
    add x13, x13, x12, lsl #6
    ldr w0, [x13, #TPL_NAME]
5:  bl _pack_str
    bl jhash
    ldr w9, [x27, #44]
    cmp w0, w9
    b.ne Lbadpiece
    ; junctions
    ldr w9, [x27, #52]
    add x27, x27, #F_PIECE
    ldr w10, [x24, #PI_JHEAD]
    ldr x11, [x22, #SR_JU]
5:  cbz w9, 5f
    cbz w10, Lbadpiece
    sub w10, w10, #1
    mov w12, #JU_BYTES
    umaddl x12, w10, w12, x11
    ldp x13, x14, [x12]
    ldp w15, w10, [x12, #JU_PROJ]
    ldp x16, x17, [x27]
    ldr w8, [x27, #16]
    cmp x13, x16
    ccmp x14, x17, #0, eq
    ccmp w15, w8, #0, eq
    b.ne Lbadpiece
    add x27, x27, #20
    sub w9, w9, #1
    b 5b
5:  cbnz w10, Lbadpiece
    ldr x9, [sp, #48]
    add x9, x9, #1
    str x9, [sp, #48]
    add x24, x24, #PI_BYTES
    add w21, w21, #1
    b Lpiece
6:  cmp w23, w25
    b.ne Lbadpiece
    ldr x9, [sp, #32]
    add x9, x9, #1
    str x9, [sp, #32]
    b Lnextstart
Lbadpiece:
    ldp w12, w13, [x20, #12]
    stp x26, x12, [sp, #-48]!
    stp x13, x21, [sp, #16]
    stp x23, x25, [sp, #32]
    CSTR x0, "FAIL %s at chunk %d %d: piece %ld differs (%ld here, %ld there)\n"
    bl _printf
    add sp, sp, #48
    b 7f
Lnone:
    ldp w12, w13, [x20, #12]
    stp x26, x12, [sp, #-32]!
    str x13, [sp, #16]
    CSTR x0, "FAIL %s at chunk %d %d: no such start here\n"
    bl _printf
    add sp, sp, #32
7:  ldr x9, [sp, #40]
    add x9, x9, #1
    str x9, [sp, #40]
    b Lnextstart
Lother:
    ldr x9, [sp, #56]
    add x9, x9, #1
    str x9, [sp, #56]
Lnextstart:
    ldr w9, [x20, #28]
    add x20, x20, #32
    add x20, x20, x9
    b Lstart
Lend:
    ldp x9, x10, [sp, #32]
    ldp x11, x12, [sp, #48]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    CSTR x0, "ran  saved jigsaw starts: %ld equal, %ld unequal, %ld pieces equal, %ld starts of other kinds left out\n"
    bl _printf
    ADR x28, again
    ldp x9, x10, [x28]
    ldp x11, x12, [x28, #16]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    CSTR x0, "ran  _sg_start once more: %ld equal, %ld unequal; _jig_layout: %ld equal, %ld unequal\n"
    bl _printf
    ldp x9, x10, [x28]
    ldp x11, x12, [x28, #16]
    cmp x9, #0
    ccmp x10, #0, #0, ne
    ccmp x11, #0, #4, eq
    ccmp x12, #0, #0, ne
    cset w0, eq
    CHECK "the same starts outside of a chunk", x10
    ldr x9, [sp, #40]
    cmp x9, #0
    cset w0, eq
    CHECK "saved jigsaw starts", x9
    LEAVE
