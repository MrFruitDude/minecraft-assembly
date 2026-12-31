; entmodel.s: _entm_reload and resource packs' pictures of any size. All pictures of the game are replaced by one of
; test/reload_ref.py's; what goes to the GPU is written to build/t_entreload/N.bin, which that script checks.
;   sh build/t_entmodel/reload.sh, or: python3 -I test/reload_ref.py make; MCASM_MINECRAFT_DIR=... TN=entreload tools/t.sh
;   entmodel assets font jmath rng pack model item nbt gui text json; python3 -I test/reload_ref.py check
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.set LAY_SKIN, 1<<30
.set LAY_SOLID, 1<<17
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,first,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,4096,4
.zerofill __DATA,__bss,mode,4,2
.zerofill __DATA,__bss,asked,4,2
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,ups,4,2
.zerofill __DATA,__bss,skin,64*64*4,4
.zerofill __DATA,__bss,fake,4,2             ; _skin_player answers
.zerofill __DATA,__bss,slotup,4,2           ; uploads of the skin
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xf0
    ret
; what respack.s puts into _assets_over
over:
    ENTER 80
    mov x19, x0
    mov x20, x1
    ADR x9, mode
    ldr w21, [x9]
    cbz w21, 1f
    CSTR x1, ".png"
    bl _strstr
    cbz x0, 1f
    ADR x9, asked
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str x21, [sp, #-16]!
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "build/t_entreload/%d.png"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    mov x1, x20
    bl _rt_read_file
    LEAVE
1:  mov x0, x19
    mov x1, x20
    bl _assets_read_jar
    LEAVE
up:
    ENTER 32
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    str w4, [sp, #16]
    mov x19, x5
    mul w20, w3, w4
    ADR x9, ups
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldr w9, [sp, #12]
    cmp w9, #64
    b.ne 2f
    ldr w9, [sp, #16]
    cmp w9, #64
    b.ne 2f
    mov x0, x19
    ADR x1, skin
    mov x2, #64*64*4
    bl _memcmp
    cbnz w0, 2f
    ADR x9, slotup
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
2:  ADR x9, file
    ldr x21, [x9]
    cbz x21, 1f
    mov x0, sp
    mov x1, #20
    mov x2, #1
    mov x3, x21
    bl _fwrite
    mov x0, x19
    mov x1, #4
    mov x2, x20
    mov x3, x21
    bl _fwrite
1:  LEAVE
player:                                     ; (uuid, w1, SO*)
    stp xzr, xzr, [x2]
    stp xzr, xzr, [x2, #16]
    ADR x9, fake
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, skin
    mov w10, #7
    str x9, [x2]
    str w10, [x2, #8]
1:  ret
; draw(w0 type) -> w0 quads, w1 corners without a picture
draw:
    ENTER
    mov w20, w0
    ADR x19, ent
    mov x0, x19
    mov x1, #4096
    bl _bzero
    str w20, [x19, #EN_TYPE]
    mov w9, #77
    str w9, [x19, #EN_ID]
    fmov s0, #1.0
    str s0, [x19, #EN_WIDTH]
    str s0, [x19, #EN_HEIGHT]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #1.0
    mov x4, #0
    CKCALL _entm_build
    lsl w9, w0, #2
    mov w1, #0
    ADR x10, verts
1:  cbz w9, 2f
    ldr w11, [x10, #EV_LAYER]
    tst w11, #LAY_SOLID
    cinc w1, w1, ne
    add x10, x10, #EV_SIZE
    sub w9, w9, #1
    b 1b
2:  LEAVE
drawn:                                      ; (cstr type)
    ENTER
    bl _ent_find
    bl draw
    LEAVE
send:                                       ; -> w0 how many
    ENTER
    ADR x9, ups
    str wzr, [x9]
    ADR x0, up
    CKCALL _entm_uploads
    ADR x9, ups
    ldr w0, [x9]
    LEAVE
.macro IS text, w, want
    cmp \w, \want
    cset w0, eq
    mov w9, \w
    CHECK "\text", x9
.endm
.macro PIG
    CSTR x0, "minecraft:pig"
    bl drawn
    mov w23, w0
    mov w24, w1
.endm
; the pig as at first: w0 1
same:
    ADR x0, first
    ADR x1, verts
    lsl w2, w23, #7
    b _memcmp
FN _main
    ENTER 80
    GOT x9, ___stdoutp
    ldr x0, [x9]
    mov x1, #0
    mov w2, #2
    mov x3, #0
    bl _setvbuf
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 88f
    bl _assets_open
    cbnz w0, 88f
    bl _model_init
    cbnz w0, 88f
    bl _entm_init
    cbnz w0, 88f
    ADR x0, player
    mov x1, #0
    mov x2, #0
    bl _entm_set_skins
    ADR x0, skin
    mov w1, #0x5a
    mov x2, #64*64*4
    bl _memset
    PIG
    mov w25, w23
    IS "the pig has its picture", w24, #0
    ADR x0, first
    ADR x1, verts
    lsl w2, w23, #7
    bl _memcpy
    bl send
    mov w26, w0
    IS "with the two of the shine", w26, #3
    PIG
    bl send
    IS "nothing twice", w0, #0
    CKCALL _entm_reload
    PIG
    bl same
    IS "after a reload the same", w0, #0
    bl send
    IS "read again", w0, w26
    PIG
    CKCALL _entm_reload                     ; before they went to the GPU
    bl send
    IS "what waited is gone", w0, #0
    ; a player's own skin gets its place again
    ADR x9, fake
    mov w10, #1
    str w10, [x9]
    CSTR x0, "minecraft:player"
    bl drawn
    bl send
    ADR x9, slotup
    ldr w9, [x9]
    IS "the skin of a player", w9, #1
    CSTR x0, "minecraft:player"
    bl drawn
    CKCALL _entm_reload
    CSTR x0, "minecraft:player"
    bl drawn
    bl send
    ADR x9, slotup
    ldr w9, [x9]
    IS "and once more after a reload", w9, #2
    ADR x9, fake
    str wzr, [x9]

    ; packs
    ADR x9, _assets_over
    ADR x10, over
    str x10, [x9]
    mov w27, #1
1:  ADR x9, mode
    str w27, [x9]
    CKCALL _entm_reload
    str x27, [sp, #-16]!
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "build/t_entreload/%d.bin"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    CSTR x1, "wb"
    bl _fopen
    ADR x9, file
    str x0, [x9]
    PIG
    IS "as many quads", w23, w25
    IS "all with a picture", w24, #0
    mov w28, #0                             ; everything there is
    mov w21, #0
    mov w22, #0
2:  mov w0, w28
    bl draw
    add w21, w21, w1
    add w22, w22, w0
    add w28, w28, #1
    cmp w28, #150
    b.lo 2b
    IS "every entity has its picture", w21, #0
    cmp w22, #1000
    cset w0, hi
    CHECK "and there are many", x22
    bl send
    cmp w0, #100
    cset w0, hi
    CHECK "of many pictures", #0
    ADR x9, file
    ldr x0, [x9]
    str xzr, [x9]
    bl _fclose
    add w27, w27, #1
    cmp w27, #8
    b.lo 1b

    ADR x9, mode                            ; the pack is taken off
    str wzr, [x9]
    CKCALL _entm_reload
    PIG
    bl same
    IS "without a pack as at first", w0, #0
    CSTR x0, "entreload"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entreload: no assets\n"
    bl _printf
    mov w0, #0
    LEAVE
