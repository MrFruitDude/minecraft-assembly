; bundle.s through the menu as a player clicks: plays the lines of a file and prints what everything holds after each.
; test/bundle_model.py writes the lines, plays them in a model of its own and compares. Lines:
;   g SLOT KIND COUNT   puts a stack there (slot 90 = the hand)       c SLOT RIGHT   a click
;   w SLOT STEPS        the wheel                 u SLOT  _bdl_unselect    h SLOT  _bdl_hover    v SLOT  what is drawn of it
;   d SLOT              _bdl_drop                 t SLOT TICKS  _bdl_tick with so many left      k SLOT  _bdl_spill
.include "test.inc"
.include "parity.inc"
.include "bundle.inc"
.set NKINDS, 20
.set PLSZ, 1024
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,pl,PLSZ,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,kinds,NKINDS*SK_SIZE,4
.zerofill __DATA,__bss,line,256,4
.zerofill __DATA,__bss,num,32,4
.text
.p2align 2
; ---------------------------------------------------------------- stand-ins
FN _iu_who
    ADR x0, pl
    ADR x1, lvl
    ret
; the length of the name of a sound of the pack: 26, 31, 30, 33
FN snd_len
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
.irp n, insert, insert_fail, remove_one, drop_contents
    CSTR x0, "minecraft:item.bundle.\n"
    bl _snd_find
    ldr w9, [sp, #16]
    cmp w0, w9
    b.ne 1f
    CSTR x0, "minecraft:item.bundle.\n"
    bl _strlen
    b 9f
1:
.endr
    mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
FN _lvl_sound                   ; sound and volume, pitch, place
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov w9, w1
    fcvt d3, s3
    fcvt d4, s4
    str x9, [sp, #16]
    stp d3, d4, [sp, #24]
    stp d0, d1, [sp, #40]
    str d2, [sp, #56]
    mov w0, w1
    bl snd_len
    str x0, [sp, #16]
    sub sp, sp, #48
    ldr x9, [x29, #16]
    str x9, [sp]
    ldp d3, d4, [x29, #24]
    stp d3, d4, [sp, #8]
    ldp d0, d1, [x29, #40]
    stp d0, d1, [sp, #24]
    ldr d2, [x29, #56]
    str d2, [sp, #40]
    CSTR x0, " sound:%d,%.3f,%.6f,%.2f,%.2f,%.2f"
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #80
    ret
FN _rm_bundle
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sxtw x0, w0
    sxtw x1, w1
    stp x0, x1, [sp, #-16]!
    CSTR x0, " told:%ld,%ld"
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
FN _sv_toss
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x0, " thrown:"
    bl say
    ldr x0, [sp, #16]
    bl show
    ldp x29, x30, [sp], #32
    ret
FN _stat_used
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x0, " used"
    bl say
    ldp x29, x30, [sp], #32
    ret
FN _ent_drop
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    CSTR x0, " fell:"
    bl say
    ldr x0, [sp, #16]
    bl show
    mov x0, #0
    ldp x29, x30, [sp], #32
    ret
say:                            ; say(cstr)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, xzr, [sp, #-16]!
    CSTR x0, "%s"
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
; show(const SK*): item*count/damage[what is inside]@chosen
show:
    ENTER 48
    ; [sp] arguments, [sp,#16] BC
    mov x19, x0
    ldp w9, w10, [x19]
    cbnz w9, 1f
    CSTR x0, "-"
    bl say
    LEAVE
1:  mov w0, w9
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    ldr w9, [x19, #SK_COUNT]
    stp x0, x9, [sp]
    CSTR x0, "%s*%d"
    bl _printf
    ldr w9, [x19, #SK_DAMAGE]
    cbz w9, 2f
    str x9, [sp]
    CSTR x0, "/%d"
    bl _printf
2:  add x0, sp, #16
    mov x1, x19
    bl _bdl_open
    cbz w0, 9f
    CSTR x0, "["
    bl say
    mov w20, #0
3:  ldr w9, [sp, #16+8]
    cmp w20, w9
    b.hs 4f
    cbz w20, 31f
    CSTR x0, " "
    bl say
31: ldr x0, [sp, #16]
    add x0, x0, x20, lsl #5
    bl show
    add w20, w20, #1
    b 3b
4:  ldr w9, [sp, #16+12]
    sxtw x9, w9
    str x9, [sp]
    CSTR x0, "]@%ld"
    bl _printf
    add x0, sp, #16
    bl _bdl_free
9:  LEAVE
; slot(w0) -> x0 SK*
slot:
    ADR x9, mn
    cmp w0, #90
    b.ne 1f
    add x0, x9, #MN_CARRIED
    ret
1:  tbnz w0, #31, 2f             ; no slot: any stack
    add x9, x9, w0, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    ret
2:  add x0, x9, #MN_CARRIED
    ret
; make(w0 kind, cstr item, cstr component SNBT-free: x2 key, x3 bytes, x4 length, w5 type), or none with x2 0
make:
    ENTER 32
    ADR x19, kinds
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    stp x2, x3, [sp]
    stp x4, x5, [sp, #16]
    mov x20, x2
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, #1
    bl _item_set
    cbz x20, 9f
    mov x0, x19
    mov x1, sp
    mov w2, #1
    bl _work_edit
9:  mov x0, x19
    LEAVE
.macro KIND n, item
    mov w0, #\n
    CSTR x1, "minecraft:\item"
    mov x2, #0
    bl make
.endm
; fill(w0 bundle's kind, w1 kind, w2 count): puts so many of that in
fill:
    ENTER 64
    ADR x9, kinds
    ubfiz x0, x0, #5, #32
    ubfiz x1, x1, #5, #32
    add x19, x9, x0
    add x1, x9, x1
    mov w20, w2
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x0, sp, #32
    bl _item_copy
    str w20, [sp, #32+SK_COUNT]
    mov x0, sp
    mov x1, x19
    bl _bdl_open
    mov x0, sp
    add x1, sp, #32
    bl _bdl_put
    mov x0, sp
    mov x1, x19
    bl _bdl_store
    mov x0, sp
    bl _bdl_free
    LEAVE

FN _main
    ENTER 32
    mov x27, x1
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _recipe_init
    bl _bdl_init
    KIND 0, "stone"
    KIND 1, "dirt"
    KIND 2, "ender_pearl"
    KIND 3, "egg"
    KIND 4, "diamond_sword"
    KIND 5, "shulker_box"
    KIND 6, "bundle"
    KIND 7, "red_bundle"
    KIND 8, "blue_bundle"
    KIND 9, "iron_sword"
    KIND 10, "iron_sword"
    mov w9, #7
    str w9, [x0, #SK_DAMAGE]
    mov w0, #11                 ; with a bee in it
    CSTR x1, "minecraft:beehive"
    CSTR x2, "minecraft:bees"
    adr x3, bees
    mov x4, #26                 ; the bytes of bees
    mov w5, #9
    bl make
    mov w0, #12                 ; 99 in a stack
    CSTR x1, "minecraft:stick"
    CSTR x2, "minecraft:max_stack_size"
    adr x3, much
    mov x4, #4
    mov w5, #3
    bl make
    KIND 13, "white_bundle"     ; 16 stone in it: 5/16
    mov w0, #13
    mov w1, #0
    mov w2, #16
    bl fill
    KIND 14, "black_bundle"     ; that one, and 3 pearls: 9/16
    mov w0, #14
    mov w1, #13
    mov w2, #1
    bl fill
    mov w0, #14
    mov w1, #2
    mov w2, #3
    bl fill
    KIND 15, "cobblestone"
    KIND 16, "oak_log"
    KIND 17, "sand"
    KIND 18, "gravel"
    KIND 19, "snowball"
    ADR x0, lvl+LVL_RNG
    mov x1, #42
    bl _lr_seed
    ADR x9, pl
    adr x10, place
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    ADR x0, mn
    mov w1, #MK_INVENTORY
    ADR x2, iv
    mov x3, #0
    mov x4, #0
    bl _menu_open
    ldr x0, [x27, #8]
    CSTR x1, "r"
    bl _fopen
    mov x26, x0
1:  ADR x0, line
    mov w1, #255
    mov x2, x26
    bl _fgets
    cbz x0, 9f
    ADR x25, num
    stp xzr, xzr, [x25]
    ADR x0, line
    add x0, x0, #1
    add x9, x25, #4
    add x10, x25, #8
    stp x25, x9, [sp]
    str x10, [sp, #16]
    CSTR x1, "%d%d%d"
    bl _sscanf
    ldr w0, [x25]
    bl slot
    mov x20, x0                 ; the stack
    ldp w21, w22, [x25]
    ldr w23, [x25, #8]
    ADR x19, mn
    ADR x9, line
    ldrb w24, [x9]
    cmp w24, #'g'
    b.ne 2f
    ADR x1, kinds
    add x1, x1, x22, lsl #5
    mov x0, x20
    bl _item_copy
    str w23, [x20, #SK_COUNT]
    mov x0, x20
    bl _item_tidy
    b 1b
2:  cmp w24, #'c'
    b.ne 2f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, #CK_PICKUP
    CKCALL _menu_click
    b 8f
2:  cmp w24, #'w'
    b.ne 2f
    mov x0, x19
    mov w1, w21
    movi d0, #0
    scvtf d1, w22
    fmov d2, #0.5
    fmul d1, d1, d2
    CKCALL _bdl_scroll
    str x0, [sp]
    CSTR x0, " took:%d"
    bl _printf
    b 8f
2:  cmp w24, #'u'
    b.ne 2f
    mov x0, x19
    mov w1, w21
    CKCALL _bdl_unselect
    b 8f
2:  cmp w24, #'h'
    b.ne 2f
    mov x0, x19
    mov w1, w21
    CKCALL _bdl_hover
    b 8f
2:  cmp w24, #'d'
    b.ne 2f
    mov x0, x20
    CKCALL _bdl_drop
    b 8f
2:  cmp w24, #'t'
    b.ne 2f
    mov x0, x20
    mov w1, w22
    CKCALL _bdl_tick
    b 8f
2:  cmp w24, #'k'
    b.ne 2f
    ADR x23, ent
    add x0, x23, #EN_STACK
    mov x1, x20
    bl _item_copy
    mov x0, x23
    CKCALL _bdl_spill
    b 8f
2:  ; v: what is drawn
    mov x0, x20
    CKCALL _bdl_bar
    stp x0, x1, [sp]
    fcvt d0, s0
    str d0, [sp, #16]
    CSTR x0, " bar:%d,%x,%.5f"
    bl _printf
    mov x0, x20
    CKCALL _bdl_item
    str x0, [sp]
    cbz w0, 21f
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    str x0, [sp]
    CSTR x0, " item:%s"
    bl _printf
21: mov x0, x20
    CKCALL _bdl_view
    cbz x0, 8f
    mov x23, x0
    ldp w9, w10, [x23, #BV_N]
    stp x9, x10, [sp]
    ldp w9, w10, [x23, #BV_HIDDEN]
    sxtw x10, w10
    stp x9, x10, [sp, #16]
    CSTR x0, " view:%d,%d,%d,%ld"
    bl _printf
    ldp w9, w10, [x23, #BV_FILL]
    ldr w11, [x23, #BV_ROWS]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, ",%d,%d,%d("
    bl _printf
    mov w24, #0
22: cmp w24, #12
    b.hs 23f
    ldr w9, [x23, #BV_SHOWN]
    cmp w24, w9
    b.hs 23f
    add x0, x23, x24, lsl #5
    add x0, x0, #BV_ITEMS
    bl show
    CSTR x0, " "
    bl say
    add w24, w24, #1
    b 22b
23: CSTR x0, ")"
    bl say
8:  ; the hand and the slots of the test
    CSTR x0, " |"
    bl say
    adr x21, places
81: ldrb w0, [x21], #1
    cmp w0, #255
    b.eq 82f
    bl slot
    bl show
    CSTR x0, ";"
    bl say
    b 81b
82: CSTR x0, "\n"
    bl say
    b 1b
9:  mov x0, #0
    bl _fflush
    mov w0, #0
    LEAVE
bees:   .byte 10, 0, 0, 0, 1
        .byte 3, 0, 13
        .ascii "ticks_in_hive"
        .long 0
        .byte 0
bees_end:
much:   .byte 0, 0, 0, 99
places: .byte 90, 9, 10, 36, 45, 1, 6, 255
.p2align 3
place:  .double -3.25, 64.5, 7.75
