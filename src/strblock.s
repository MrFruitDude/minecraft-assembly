; Structure blocks, jigsaw blocks and the structure templates of a running world. The templates are kept in memory, read from and written to
; <world>/generated/<namespace>/structures/<path>.nbt, and placed into the level.
; Ported from reference/horizon/crates: horizon-client/src/game/administration/structure_blocks.rs (G),
; horizon-client-render/src/{structure_block,jigsaw_block}.rs (R, J), horizon-world/src/worldgen/structure/{template,processor}.rs (T, P),
; horizon-world/src/level/{bonemeal,feature_world}.rs (B, F).
;
; A structure block's entity is only saved data (BE_KIND 0). cmdblock.s passes its save and its end on to _sbk_be_save and
; _sbk_be_free. The record it works with (SB) hangs at SB_PTR and is made the first time somebody asks for it. Nothing here
; runs by itself: a change of the redstone signal beside the block comes as a block event, after the updates that made it.
;
; A template (TM) has one form in memory, whether an area of the level, a file or the pack it came from. Placing one may
; change the block that asked for it, or make another structure block forget or replace it. So the settings are copied
; before the first block changes, the template is pinned meanwhile, and the entity is looked up again by its place (sb_at).
;
; Registers of most things below: x19 LVL*, x20 TM*, x23 P of the block, x28 _bx. Main thread.
.include "blk.inc"
.include "command.inc"
.include "structure.inc"
.include "ui.inc"
.set TAG_BYTE, 1                    ; nbt.s
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set PATH_CAP, 1024
.set DATA_VERSION, 5141             ; crates/horizon-core/src/version.rs
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set SB_PTR, 64                     ; of the block entity: the record or 0
; SB: R StructureBlock. The same layout is what the edit screen shows and gives back (_sbk_view, _sbk_edit)
.set SB_NAME, 0                     ; cstr of its own, or 0: no name
.set SB_AUTHOR, 8                   ; cstr of its own or 0
.set SB_META, 16                    ; cstr of its own or 0
.set SB_POS, 24                     ; i32[3] offset of the area
.set SB_SIZE, 36                    ; i32[3]
.set SB_MODE, 48                    ; u32 SM_*
.set SB_MIRROR, 52                  ; u32 0 none, 1 left_right, 2 front_back
.set SB_ROT, 56                     ; u32 0 none, 1 clockwise 90, 2 180, 3 counterclockwise 90
.set SB_FLAGS, 60                   ; bits SF_*
.set SB_INTEG, 64                   ; f32
.set SB_SEED, 72                    ; i64
.set SB_SIZEOF, 80
.set SM_SAVE, 0
.set SM_LOAD, 1
.set SM_CORNER, 2
.set SM_DATA, 3
.set SBF_NOENT, 0                   ; bits: entities are left out
.set SBF_STRICT, 1                  ; nothing around reacts
.set SBF_POWERED, 2
.set SBF_AIR, 3                     ; show invisible blocks
.set SBF_BOX, 4                     ; show the bounding box
.set LIMIT, 48                      ; R MAX_OFFSET_PER_AXIS, MAX_SIZE_PER_AXIS
.set SCAN, 80                       ; R SCAN_CORNER_BLOCKS_RANGE
.set NAMEMAX, 512                   ; bytes of a structure's name, with the end

; TM: a template
.set TM_NEXT, 0
.set TM_NAME, 8                     ; cstr of its own
.set TM_AUTHOR, 16                  ; cstr of its own, or 0: "?"
.set TM_SIZE, 24                    ; i32[3]
.set TM_PINS, 36                    ; u32 who places it right now
.set TM_FLAGS, 40                   ; u32
.set TM_NPAL, 44                    ; u32 palettes
.set TM_N, 48                       ; u32 blocks
.set TM_NNBT, 52                    ; u32 of them with a block entity: the last ones
.set TM_BLOCKS, 56                  ; TB[palettes][n]
.set TM_NBT, 64                     ; TN[nnbt]
.set TM_POOL, 72                    ; the bytes TN and TE point to, or 0: they are the pack's
.set TM_NENT, 80                    ; u32
.set TM_ENTS, 88                    ; TY[nent]
.set TM_SIZEOF, 96
.set TMF_MISS, 0                    ; bits: there is no such template
.set TMF_DEAD, 1                    ; no longer in the list; goes with its last pin
; TB: i16 x, y, z, u16 state
; TN: u8* payload of a compound with its end, u64 length
; TY: an entity
.set TY_POS, 0                      ; f64[3]
.set TY_BLOCK, 24                   ; i32[3]
.set TY_NBT, 40                     ; TN
.set TY_SIZE, 64

; TS: how a template is placed (B TemplateSettings)
.set TS_POS, 0                      ; i32[3] where its corner goes; it turns around that
.set TS_MIRROR, 12
.set TS_ROT, 16
.set TS_FLAGS, 20                   ; bit 0 no entities, bit 1 strict: known shapes, nothing reacts
.set TS_INTEG, 24                   ; f32 share of the blocks that stay
.set TS_SEED, 32                    ; i64, 0 = the clock
.set TS_SIZE, 40

.zerofill __DATA,__bss,sb_type,4,2  ; block entity type
.zerofill __DATA,__bss,jb_type,4,2  ; and of the jigsaw block
.zerofill __DATA,__bss,jb_text,4*NAMEMAX+512,3 ; the texts of the last _sbk_jview
.zerofill __DATA,__bss,tm_head,8,3  ; TM* of this world, asked for or saved
.zerofill __DATA,__bss,sb_sec,8,3   ; section SEC_TPL of the pack or 0
.zerofill __DATA,__bss,sb_msg,1024,4

; JB: a jigsaw block for its screen (J JigsawBlock)
.set JB_NAME, 0                     ; cstr "namespace:path"
.set JB_TARGET, 8
.set JB_POOL, 16
.set JB_FINAL, 24                   ; cstr, a block state as text
.set JB_JOINT, 32                   ; u32 0 rollable, 1 aligned
.set JB_PLACE, 36                   ; i32 placement priority
.set JB_SELECT, 40                  ; i32 selection priority
.set JB_VERT, 44                    ; u32 1: it faces up or down. Only then the player chooses the joint
.set JB_SIZE, 48

.section __TEXT,__const
sb_modes: .asciz "SAVE"
    .asciz "LOAD"
    .asciz "CORNER"
    .asciz "DATA"
    .byte 0
sb_props: .asciz "save"
    .asciz "load"
    .asciz "corner"
    .asciz "data"
    .byte 0
sb_rots: .asciz "NONE"
    .asciz "CLOCKWISE_90"
    .asciz "CLOCKWISE_180"
    .asciz "COUNTERCLOCKWISE_90"
    .byte 0
sb_mirs: .asciz "NONE"
    .asciz "LEFT_RIGHT"
    .asciz "FRONT_BACK"
    .byte 0
; what saving leaves out of BE_RAW because it writes it
sb_keys:
.irp k, name, author, metadata, posX, posY, posZ, sizeX, sizeY, sizeZ, rotation, mirror, mode, ignoreEntities, strict, powered, showair, showboundingbox, integrity, seed
    .asciz "\k"
.endr
    .byte 0
cw3d: .byte 0,1,2,3,4,5,0,0, 0,1,5,4,2,3,0,0, 0,1,3,2,5,4,0,0, 0,1,4,5,3,2,0,0  ; [rotation][3d facing] (P turn_facing_3d)
jb_keys:
.irp k, name, target, pool, final_state, joint, placement_priority, selection_priority
    .asciz "\k"
.endr
    .byte 0
jb_joints: .asciz "rollable"
    .asciz "aligned"
    .byte 0
sb_axes: .byte 0,1,2,DN, 2,0,1,DD, 1,2,0,DW ; P update_shape_at_edge: the axes of a, b, c and the way against c
.text
.p2align 2

; Functions of modules that may be missing: 0. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _sulfur_init, _sulfur_be_save
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov x0, #0
    ret
.endr
.text
.p2align 2
; _sbk_init(): looks up what it needs. From _cb_init, after the pack is open. Again is fine
FN _sbk_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:structure_block"
    bl _reg_find
    ADR x9, sb_type
    str w0, [x9]
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:jigsaw"
    bl _reg_find
    ADR x9, jb_type
    str w0, [x9]
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:test_block"
    bl _reg_find
    ADR x9, tb_type
    str w0, [x9]
    mov w0, #SEC_TPL
    add x1, sp, #16
    bl _pack_sec
    ADR x9, sb_sec
    str x0, [x9]
    ldp x29, x30, [sp], #32
    b _sulfur_init                  ; sulfur.s: potent sulfur is only saved data too
; _sbk_leave(): the world is closed: its templates are forgotten
FN _sbk_leave
    ENTER
    ADR x19, tm_head
    ldr x20, [x19]
    str xzr, [x19]
1:  cbz x20, 9f
    mov x0, x20
    ldr x20, [x20, #TM_NEXT]
    bl tm_free
    b 1b
9:  LEAVE

; ================================================================ small things

; sb_find(x0 cstr, x1 strings after one another and an empty one, w2 what it is without) -> w0 its number
sb_find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
1:  ldrb w9, [x20]
    cbz w9, 8f
    mov x0, x20
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w22, w22, #1
    b 1b
2:  mov w21, w22
8:  mov w0, w21
    LEAVE
; sb_nth(x0 such strings, w1 number) -> x0 that one. Leaf
sb_nth:
    cbz w1, 2f
1:  ldrb w9, [x0], #1
    cbnz w9, 1b
    subs w1, w1, #1
    b.ne 1b
2:  ret
; sb_ident(x0 text, x1 out[NAMEMAX]) -> w0 1: "namespace:path", 0 the text is no identifier (R parse_identifier)
sb_ident:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w1, #':'
    bl _strchr
    CSTR x21, "minecraft"
    mov x22, #9
    mov x23, x19                    ; the path
    cbz x0, 1f
    add x23, x0, #1
    subs x9, x0, x19
    b.eq 1f
    mov x21, x19
    mov x22, x9
1:  mov x9, x21                     ; the namespace: no '/', and not ".."
    add x10, x21, x22
2:  cmp x9, x10
    b.eq 3f
    ldrb w11, [x9], #1
    cmp w11, #'/'
    b.eq 8f
    bl 7f
    cbnz w12, 2b
    b 8f
3:  cmp x22, #2
    b.ne 4f
    ldrh w9, [x21]
    mov w10, #'.' | '.' << 8
    cmp w9, w10
    b.eq 8f
4:  mov x9, x23
5:  ldrb w11, [x9], #1
    cbz w11, 6f
    bl 7f
    cbnz w12, 5b
    b 8f
6:  stp x22, x21, [sp]
    str x23, [sp, #16]
    mov x0, x20
    mov x1, #NAMEMAX
    CSTR x2, "%.*s:%s"
    bl _snprintf
    cmp w0, #NAMEMAX
    cset w0, lo
    LEAVE
8:  mov w0, #0
    LEAVE
7:  sub w12, w11, #'a'              ; w11 a byte -> w12 1 when it may stand in a path
    cmp w12, #26
    b.lo 71f
    sub w12, w11, #'-'              ; - . / 0..9
    cmp w12, #13
    b.lo 71f
    cmp w11, #'_'
    cset w12, eq
    ret
71: mov w12, #1
    ret
; sb_say(x0 translation key, x1 cstr that goes in or 0): into the player's chat
sb_say:
    ENTER KM_SIZE
    str x0, [sp, #KM_KEY]
    cmp x1, #0
    cset w9, ne
    mov w10, #-1
    stp w9, w10, [sp, #KM_N]
    mov x9, #A_STR
    stp x9, x1, [sp, #KM_A]
    mov x0, sp
    ADR x1, sb_msg
    mov x2, #1024
    bl _msg_text
    ADR x16, _gc_say_fn
    ldr x16, [x16]
    cbz x16, 9f
    ADR x0, sb_msg
    MOV32 w1, 0xffffff
    blr x16
9:  LEAVE

; ================================================================ the record

; sb_num(x0 const BE*, x1 key, x2 what it is without a number) -> x0
sb_num:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _bg_rawget
    cbz w0, 1f
    cmp w0, #TAG_DOUBLE
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_int
    ldp x29, x30, [sp], #80
    ret
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #80
    ret
; sb_dup(x0 const BE*, x1 key) -> x0 malloc'd copy of that text, 0 when it is empty or missing
sb_dup:
    ENTER NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _bg_rawget
    cmp w0, #TAG_STRING
    b.ne 8f
    ldp x9, x10, [sp, #NV_PTR]
    sub x19, x10, x9
    add x19, x19, #8
    mov x0, x19
    bl _rt_alloc
    mov x20, x0
    mov x0, sp
    mov x1, x20
    mov x2, x19
    bl _nbtr_str
    ldrb w9, [x20]
    mov x0, x20
    cbnz w9, 9f
    bl _rt_free
8:  mov x0, #0
9:  LEAVE
; sb_enum(x0 const BE*, x1 key, x2 strings, w3 what it is without) -> w0 number
sb_enum:
    ENTER
    mov x19, x2
    mov w20, w3
    bl sb_dup
    cbz x0, 8f
    mov x21, x0
    mov x1, x19
    mov w2, w20
    bl sb_find
    mov w20, w0
    mov x0, x21
    bl _rt_free
8:  mov w0, w20
    LEAVE

; sb_rec(x0 BE* of a structure block) -> x0 its record: R StructureBlock::load, or ::new for one without data
sb_rec:
    ldr x9, [x0, #SB_PTR]
    cbz x9, 1f
    mov x0, x9
    ret
1:  ENTER NV_SIZE+NAMEMAX
    mov x20, x0
    mov x0, #SB_SIZEOF
    bl _rt_alloc
    mov x21, x0
    str x21, [x20, #SB_PTR]
    ; mode: a new one has the state's, saved data without one DATA
    ldr x9, [x20, #BE_RAW]
    cbnz x9, 2f
    ldr w0, [x20, #BE_STATE]
    CSTR x1, "mode"
    bl _st_get_str
    mov w9, #SM_DATA
    cbz x0, 3f
    ADR x1, sb_props
    mov w2, #SM_DATA
    bl sb_find
    mov w9, w0
    b 3f
2:  mov x0, x20
    CSTR x1, "mode"
    ADR x2, sb_modes
    mov w3, #SM_DATA
    bl sb_enum
    mov w9, w0
3:  str w9, [x21, #SB_MODE]
    mov x0, x20
    CSTR x1, "rotation"
    ADR x2, sb_rots
    mov w3, #0
    bl sb_enum
    str w0, [x21, #SB_ROT]
    mov x0, x20
    CSTR x1, "mirror"
    ADR x2, sb_mirs
    mov w3, #0
    bl sb_enum
    str w0, [x21, #SB_MIRROR]
    mov x0, x20
    CSTR x1, "name"
    bl sb_dup
    mov x22, x0
    cbz x0, 4f
    add x1, sp, #NV_SIZE
    bl sb_setname
    mov x0, x22
    bl _rt_free
4:  mov x0, x20
    CSTR x1, "author"
    bl sb_dup
    str x0, [x21, #SB_AUTHOR]
    mov x0, x20
    CSTR x1, "metadata"
    bl sb_dup
    str x0, [x21, #SB_META]
.macro SBCLAMP key, at, def, lo
    mov x0, x20
    CSTR x1, "\key"
    mov x2, #\def
    bl sb_num
    mov w9, #\lo
    cmp w0, w9
    csel w0, w0, w9, gt
    mov w9, #LIMIT
    cmp w0, w9
    csel w0, w0, w9, lt
    str w0, [x21, #\at]
.endm
    SBCLAMP posX, SB_POS, 0, -LIMIT
    SBCLAMP posY, SB_POS+4, 1, -LIMIT
    SBCLAMP posZ, SB_POS+8, 0, -LIMIT
    SBCLAMP sizeX, SB_SIZE, 0, 0
    SBCLAMP sizeY, SB_SIZE+4, 0, 0
    SBCLAMP sizeZ, SB_SIZE+8, 0, 0
    mov w22, #0
.macro SBFLAG key, bit, def
    mov x0, x20
    CSTR x1, "\key"
    mov x2, #\def
    bl sb_num
    cmp x0, #0
    cset w0, ne
    orr w22, w22, w0, lsl #\bit
.endm
    SBFLAG ignoreEntities, SBF_NOENT, 1
    SBFLAG strict, SBF_STRICT, 0
    SBFLAG powered, SBF_POWERED, 0
    SBFLAG showair, SBF_AIR, 0
    SBFLAG showboundingbox, SBF_BOX, 1
    str w22, [x21, #SB_FLAGS]
    mov x0, sp
    mov x1, x20
    CSTR x2, "integrity"
    bl _bg_rawget
    fmov d0, #1.0
    cbz w0, 5f
    cmp w0, #TAG_DOUBLE
    b.hi 5f
    mov x0, sp
    bl _nbtr_num
5:  fcvt s0, d0
    str s0, [x21, #SB_INTEG]
    mov x0, x20
    CSTR x1, "seed"
    mov x2, #0
    bl sb_num
    str x0, [x21, #SB_SEED]
    mov x0, x21
    LEAVE
; sb_setname(x0 text, x1 room[NAMEMAX], x21 record): R set_structure_name: empty or no identifier is none. The text may be the
; record's own
sb_setname:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldr x9, [x21, #SB_NAME]
    stp x1, x9, [sp, #24]
    str xzr, [x21, #SB_NAME]
    cbz x0, 1f
    ldrb w9, [x0]
    cbz w9, 1f
    bl sb_ident
    cbz w0, 1f
    ldr x0, [sp, #24]
    bl _strdup
    str x0, [x21, #SB_NAME]
1:  ldr x0, [sp, #32]
    bl _rt_free
    ldp x29, x30, [sp], #48
    ret

sb_next:
    b _creak_be_free
; _sbk_be_free(BE*): its record goes. From _cb_be_free, for every record that is only saved data
FN _sbk_be_free
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sb_type
    ldr w10, [x10]
    cmp w9, w10
    b.ne sb_next
    ldr x9, [x0, #SB_PTR]
    cbz x9, 1f
    str xzr, [x0, #SB_PTR]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x9, [sp, #16]
    ldr x0, [x9, #SB_NAME]
    bl _rt_free
    ldr x9, [sp, #16]
    ldr x0, [x9, #SB_AUTHOR]
    bl _rt_free
    ldr x9, [sp, #16]
    ldr x0, [x9, #SB_META]
    bl _rt_free
    ldr x0, [sp, #16]
    bl _rt_free
    ldp x29, x30, [sp], #32
1:  ret
; _sbk_be_save(BE*): brings BE_RAW up to date. From _cb_be_save. What nobody asked for is saved as it was
FN _sbk_be_save
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sb_type
    ldr w10, [x10]
    cmp w9, w10
    b.ne 2f
    ldr x3, [x0, #SB_PTR]
    cbz x3, 1f
    ADR x1, sb_keys
    ADR x2, sb_write
    b _bg_rawput
1:  ret
2:  ADR x10, jb_type                ; a jigsaw block nobody gave data is saved with what it is, or its joint would be another
    ldr w10, [x10]
    cmp w9, w10
    b.ne 3f
    ldr x9, [x0, #BE_RAW]
    cbnz x9, 1b
    ADR x1, jb_keys
    ADR x2, jb_write
    ADR x3, jb_new
    b _bg_rawput
3:  ADR x10, tb_type
    ldr w10, [x10]
    cmp w9, w10
    b.eq tb_save
    b _sulfur_be_save
; sb_write(NW*, x1 record): R StructureBlock::save
sb_write:
    ENTER
    mov x19, x0
    mov x20, x1
.macro SBTEXT key, at
    mov x0, x19
    CSTR x1, "\key"
    ldr x2, [x20, #\at]
    CSTR x9, ""
    cmp x2, #0
    csel x2, x2, x9, ne
    bl _nbtw_string
.endm
.macro SBINT key, at
    mov x0, x19
    CSTR x1, "\key"
    ldrsw x2, [x20, #\at]
    bl _nbtw_int
.endm
.macro SBNAME key, at, list
    ADR x0, \list
    ldr w1, [x20, #\at]
    bl sb_nth
    mov x2, x0
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_string
.endm
.macro SBBIT key, bit
    mov x0, x19
    CSTR x1, "\key"
    ldr w2, [x20, #SB_FLAGS]
    ubfx x2, x2, #\bit, #1
    bl _nbtw_byte
.endm
    SBTEXT name, SB_NAME
    SBTEXT author, SB_AUTHOR
    SBTEXT metadata, SB_META
    SBINT posX, SB_POS
    SBINT posY, SB_POS+4
    SBINT posZ, SB_POS+8
    SBINT sizeX, SB_SIZE
    SBINT sizeY, SB_SIZE+4
    SBINT sizeZ, SB_SIZE+8
    SBNAME rotation, SB_ROT, sb_rots
    SBNAME mirror, SB_MIRROR, sb_mirs
    SBNAME mode, SB_MODE, sb_modes
    SBBIT ignoreEntities, SBF_NOENT
    SBBIT strict, SBF_STRICT
    SBBIT powered, SBF_POWERED
    SBBIT showair, SBF_AIR
    SBBIT showboundingbox, SBF_BOX
    mov x0, x19
    CSTR x1, "integrity"
    ldr s0, [x20, #SB_INTEG]
    bl _nbtw_float
    mov x0, x19
    CSTR x1, "seed"
    ldr x2, [x20, #SB_SEED]
    bl _nbtw_long
    LEAVE

; sb_at(x23 P) -> x0 BE*, x1 its record; 0 when no structure block's entity is there. x28 _bx
sb_at:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    UNP x23
    ldr x0, [x28, #BX_LVL]
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sb_type
    ldr w10, [x10]
    cmp w9, w10
    b.ne 2f
    str x0, [sp, #16]
    bl sb_rec
    mov x1, x0
    ldr x0, [sp, #16]
1:  ldp x29, x30, [sp], #32
    ret
2:  mov x0, #0
    ldp x29, x30, [sp], #32
    ret

; ================================================================ the list of templates (G template_entry)

; tm_free(TM*)
tm_free:
    ENTER
    mov x19, x0
.irp at, TM_NAME, TM_AUTHOR, TM_BLOCKS, TM_NBT, TM_POOL, TM_ENTS
    ldr x0, [x19, #\at]
    bl _rt_free
.endr
    mov x0, x19
    bl _rt_free
    LEAVE
; tm_unpin(TM*): placing it is over
tm_unpin:
    ldr w9, [x0, #TM_PINS]
    subs w9, w9, #1
    str w9, [x0, #TM_PINS]
    b.ne 1f
    ldr w9, [x0, #TM_FLAGS]
    tbnz w9, #TMF_DEAD, tm_free
1:  ret
; tm_forget(x0 name): the next one who asks reads the file again (unloadStructure)
tm_forget:
    ENTER
    mov x19, x0
    ADR x20, tm_head                ; what points to the one looked at. TM_NEXT is 0
1:  ldr x21, [x20]
    cbz x21, 9f
    ldr x0, [x21, #TM_NAME]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    mov x20, x21
    b 1b
2:  ldr x9, [x21, #TM_NEXT]
    str x9, [x20]
    ldr w9, [x21, #TM_PINS]
    cbnz w9, 3f
    mov x0, x21
    bl tm_free
    b 9f
3:  mov w9, #1<<TMF_DEAD
    str w9, [x21, #TM_FLAGS]
9:  LEAVE
; tm_put(TM*, x1 name): it is the template of that name from now on
tm_put:
    ENTER
    mov x19, x0
    mov x0, x1
    bl _strdup                      ; first: the name may be the old one's
    mov x20, x0
    bl tm_forget
    str x20, [x19, #TM_NAME]
    ADR x9, tm_head
    ldr x10, [x9]
    str x10, [x19, #TM_NEXT]
    str x19, [x9]
    LEAVE
; _tm_get(cstr name) -> TM* or 0: what is in memory, else the world's file, else the game's own. Also that there is none is
; kept. The pointer is good until the next call that may change the list
FN _tm_get
    ENTER
    mov x19, x0
    ADR x9, tm_head
    ldr x20, [x9]
1:  cbz x20, 2f
    ldr x0, [x20, #TM_NAME]
    mov x1, x19
    bl _strcmp
    cbz w0, 5f
    ldr x20, [x20, #TM_NEXT]
    b 1b
2:  mov x0, x19
    bl tm_file
    mov x20, x0
    cbnz x0, 4f
    mov x0, x19
    bl tm_pack
    mov x20, x0
    cbnz x0, 4f
    mov x0, #TM_SIZEOF
    bl _rt_alloc
    mov x20, x0
    mov w9, #1<<TMF_MISS
    str w9, [x20, #TM_FLAGS]
4:  mov x0, x20
    mov x1, x19
    bl tm_put
5:  ldr w9, [x20, #TM_FLAGS]
    tst w9, #1<<TMF_MISS
    csel x0, x20, xzr, eq
    LEAVE

; tm_path(x0 out[PATH_CAP], x1 name) -> w0 1, or 0: it may not be a file, or no world is open (G write_template_file, portable_path)
tm_path:
    ENTER NAMEMAX+64
    mov x19, x0
    mov x20, x1
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbz x0, 8f
    add x21, x0, #1                 ; the path
    sub x22, x0, x20                ; bytes of the namespace
    ; no part may be empty, "." or ".."
    mov x9, x20
1:  mov x10, x9                     ; the part starts here
2:  ldrb w11, [x9], #1
    cmp w11, #'/'
    b.eq 3f
    cmp w11, #':'
    b.eq 3f
    cbnz w11, 2b
3:  sub x12, x9, x10
    subs x12, x12, #1
    b.eq 8f
    cmp x12, #2
    b.hi 4f
    ldrb w13, [x10]
    cmp w13, #'.'
    b.ne 4f
    cmp x12, #1
    b.eq 8f
    ldrb w13, [x10, #1]
    cmp w13, #'.'
    b.eq 8f
4:  cbnz w11, 1b
    str x22, [sp]
    stp x20, x21, [sp, #8]
    add x0, sp, #32
    mov x1, #NAMEMAX+32
    CSTR x2, "generated/%.*s/structures/%s.nbt"
    bl _snprintf
    cmp w0, #NAMEMAX+32
    b.hs 8f
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    add x3, sp, #32
    bl _save_path
    tbnz x0, #63, 8f
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; tm_file(x0 name) -> TM* or 0: from <world>/generated
.set FI_NV, PATH_CAP
.set FI_N, PATH_CAP+NV_SIZE
tm_file:
    ENTER PATH_CAP+NV_SIZE+16
    mov x1, x0
    mov x0, sp
    bl tm_path
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #FI_N
    bl _rt_read_file
    cbz x0, 8f
    mov x19, x0
    ldr x1, [sp, #FI_N]
    add x2, sp, #FI_N
    mov x3, #1<<28                  ; Limits::templates
    bl _nbt_inflate
    mov x20, x0
    mov x0, x19
    bl _free
    cbz x20, 8f
    mov x21, #0
    add x0, sp, #FI_NV
    mov x1, x20
    ldr x2, [sp, #FI_N]
    bl _nbtr_root
    cbz w0, 1f
    add x0, sp, #FI_NV
    bl tm_parse
    mov x21, x0
1:  mov x0, x20
    bl _free
    mov x0, x21
    LEAVE
8:  mov x0, #0
    LEAVE

; tm_ints(x0 const NV *compound, x1 key, x2 i32 out[3]): T int_list
tm_ints:
    ENTER NV_SIZE*2+NI_SIZE
    mov x19, x2
    stp wzr, wzr, [x19]
    str wzr, [x19, #8]
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_iter
    mov w20, #3
1:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_DOUBLE
    b.hi 2f
    add x0, sp, #NV_SIZE
    bl tm_int
    str w0, [x19]
2:  add x19, x19, #4
    subs w20, w20, #1
    b.ne 1b
9:  LEAVE
; tm_int(x0 const NV *number) -> w0 T int_value: numbers with a fraction are rounded down
tm_int:
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_FLOAT
    b.eq 1f
    cmp w9, #TAG_DOUBLE
    b.eq 1f
    b _nbtr_int
1:  stp x29, x30, [sp, #-16]!
    bl _nbtr_num
    fcvtms w0, d0
    ldp x29, x30, [sp], #16
    ret

; tm_state(x0 const NV *palette entry) -> w0 T read_state: an unknown block is air, what is wrong with its properties is ignored
.set RS_V, 0
.set RS_P, 48
.set RS_NI, 96
.set RS_KEY, 128
.set RS_TEXT, 384
tm_state:
    ENTER 640
    mov x19, x0
    mov w20, #0                     ; air is the first state of all
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
.irp key, id, Name
    mov x0, sp
    mov x1, x19
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.eq 1f
.endr
    b 9f
1:  mov x0, sp
    add x1, sp, #RS_TEXT
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 9f
    add x0, sp, #RS_TEXT
    mov w1, #'['                    ; _st_find would read more than a name
    bl _strchr
    cbnz x0, 9f
    add x0, sp, #RS_TEXT
    bl _st_find
    tbnz w0, #31, 9f
    mov w20, w0
.irp key, properties, Properties
    add x0, sp, #RS_P
    mov x1, x19
    CSTR x2, "\key"
    bl _nbtr_get
    cbnz w0, 2f
.endr
    b 9f
2:  cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #RS_NI
    add x1, sp, #RS_P
    bl _nbtr_iter
3:  add x0, sp, #RS_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_STRING
    b.ne 3b
    ldr w2, [sp, #NV_KEYLEN]
    cmp w2, #255
    b.hi 3b
    add x9, sp, #RS_KEY
    strb wzr, [x9, x2]
    mov x0, x9
    ldr x1, [sp, #NV_KEY]
    bl _memcpy
    mov x0, sp
    add x1, sp, #RS_TEXT
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 3b
    mov w0, w20
    add x1, sp, #RS_KEY
    add x2, sp, #RS_TEXT
    bl _st_with
    mov w20, w0
    b 3b
9:  mov w0, w20
    LEAVE

; tm_class(w0 state) -> w0 0 a full block, 1 another. Leaf, x9, x10
tm_class:
    ADR x9, sb_sec
    ldr x9, [x9]
    cbz x9, 1f
    ldr w10, [x9, #TH_FLAGS]
    add x9, x9, x10
    ldrb w9, [x9, w0, uxtw]
    and w9, w9, #TF_FULL
    eor w0, w9, #TF_FULL
    ret
1:  mov w0, #1
    ret

; pool_take(x0 NW *pool, x1 const u8 *payload, x2 length, x3 TN *out): a copy. TN gets the place in the pool until pool_done
pool_take:
    ldr x9, [x0, #NW_LEN]
    stp x9, x2, [x3]
    b _nbtw_raw
; pool_done(x0 TM*, x1 NW *pool): the pool is the template's and the places become pointers
pool_done:
    ldr x9, [x1, #NW_BUF]
    str x9, [x0, #TM_POOL]
    ldr w10, [x0, #TM_NNBT]
    ldr x11, [x0, #TM_NBT]
1:  cbz w10, 2f
    ldr x12, [x11]
    add x12, x12, x9
    str x12, [x11], #16
    sub w10, w10, #1
    b 1b
2:  ldr w10, [x0, #TM_NENT]
    ldr x11, [x0, #TM_ENTS]
3:  cbz w10, 4f
    ldr x12, [x11, #TY_NBT]
    add x12, x12, x9
    str x12, [x11, #TY_NBT]
    add x11, x11, #TY_SIZE
    sub w10, w10, #1
    b 3b
4:  ret

; tm_parse(x0 const NV *root) -> TM*: T from_nbt
; RB: one block before it is sorted
.set RB_KEY, 0                      ; u64 class, y, x, z, each larger than the last
.set RB_AT, 8                       ; u32 its place in the file: equal ones stay in order
.set RB_STATE, 12                   ; i32 palette entry
.set RB_NBT, 16                     ; u8*, u8* end of the block entity's data, or 0
.set RB_SIZE, 32
.set PA_A, 0                        ; NV
.set PA_B, 48
.set PA_C, 96
.set PA_D, 144
.set PA_I, 192                      ; NI
.set PA_J, 224
.set PA_POOL, 256                   ; NW
.set PA_XYZ, 288                    ; i32[3]
.set PA_PALS, 304                   ; NI over the palettes
.set PA_MANY, 336                   ; u32 there is a list of palettes
.set PA_NST, 340                    ; u32 entries of the palette
.set PA_ST, 344                     ; u16* its states
.set PA_SIZE, 352
tm_parse:
    ENTER PA_SIZE
    mov x19, x0
    mov x0, #TM_SIZEOF
    bl _rt_alloc
    mov x20, x0
    stp xzr, xzr, [sp, #PA_POOL]
    stp xzr, xzr, [sp, #PA_POOL+16]
    mov x0, x19
    CSTR x1, "size"
    add x2, x20, #TM_SIZE
    bl tm_ints
    ; the blocks as they stand there
    mov x21, #0                     ; RB*
    mov w22, #0                     ; how many
    mov x0, sp
    mov x1, x19
    CSTR x2, "blocks"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 3f
    ldr w9, [sp, #NV_COUNT]
    cbz w9, 3f
    ldp x10, x11, [sp, #NV_PTR]     ; every compound takes a byte: a count that promises more is wrong
    sub x10, x11, x10
    cmp x10, x9
    b.lo 3f
    lsl x0, x9, #5
    bl _rt_alloc
    mov x21, x0
    mov x23, x0
    add x0, sp, #PA_I
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #PA_I
    add x1, sp, #PA_B
    bl _nbtr_next
    cbz w0, 3f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #PA_B
    CSTR x1, "pos"
    add x2, sp, #PA_XYZ
    bl tm_ints
    ldr w9, [sp, #PA_XYZ]
    ldr w10, [sp, #PA_XYZ+4]
    ldr w11, [sp, #PA_XYZ+8]
    mov w12, #0x8000
    add w9, w9, w12
    add w10, w10, w12
    add w11, w11, w12
    orr w12, w9, w10
    orr w12, w12, w11
    lsr w12, w12, #16
    cbnz w12, 1b                    ; further away than a world is high or anybody has loaded
    mov x24, x11
    bfi x24, x9, #16, #16
    bfi x24, x10, #32, #16
    str x24, [x23, #RB_KEY]
    str w22, [x23, #RB_AT]
    add x0, sp, #PA_C
    add x1, sp, #PA_B
    CSTR x2, "state"
    bl _nbtr_get
    mov w9, #0
    cbz w0, 2f
    cmp w0, #TAG_DOUBLE
    b.hi 2f
    add x0, sp, #PA_C
    bl tm_int
    mov w9, w0
2:  str w9, [x23, #RB_STATE]
    add x0, sp, #PA_C
    add x1, sp, #PA_B
    CSTR x2, "nbt"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 21f
    ldp x9, x10, [sp, #PA_C+NV_PTR]
    stp x9, x10, [x23, #RB_NBT]
    ldr w9, [x20, #TM_NNBT]
    add w9, w9, #1
    str w9, [x20, #TM_NNBT]
21: add x23, x23, #RB_SIZE
    add w22, w22, #1
    b 1b
3:  str w22, [x20, #TM_N]
    ; the palettes: a list of them, or one
    mov w9, #1
    str w9, [x20, #TM_NPAL]
    str wzr, [sp, #PA_MANY]
    mov x0, sp
    mov x1, x19
    CSTR x2, "palettes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 4f
    ldr w9, [sp, #NV_COUNT]
    ldp x10, x11, [sp, #NV_PTR]
    sub x10, x11, x10
    cmp x10, x9
    csel w9, w9, wzr, hs
    str w9, [x20, #TM_NPAL]
    mov w10, #1
    str w10, [sp, #PA_MANY]
    add x0, sp, #PA_PALS
    mov x1, sp
    bl _nbtr_iter
4:  ldr w9, [x20, #TM_NPAL]
    umull x9, w9, w22
    lsr x10, x9, #26                ; 512 MB: T MAX_LOADED_BYTES
    cbnz x10, 80f
    lsl x0, x9, #3
    add x0, x0, #8
    bl _rt_alloc
    str x0, [x20, #TM_BLOCKS]
    mov x27, x0                     ; the next block of the template
    ldr w0, [x20, #TM_NNBT]
    lsl x0, x0, #4
    add x0, x0, #16
    bl _rt_alloc
    str x0, [x20, #TM_NBT]
    ldr w26, [x20, #TM_NPAL]
5:  cbz w26, 10f
    ldr w9, [sp, #PA_MANY]
    cbz w9, 51f
    add x0, sp, #PA_PALS
    mov x1, sp
    bl _nbtr_next
    b 52f
51: mov x0, sp
    mov x1, x19
    CSTR x2, "palette"
    bl _nbtr_get
52: cmp w0, #TAG_LIST
    ldr w9, [sp, #NV_COUNT]
    csel w24, w9, wzr, eq
    ldp x10, x11, [sp, #NV_PTR]
    sub x10, x11, x10
    cmp x10, w24, uxtw
    csel w24, w24, wzr, hs
    str w24, [sp, #PA_NST]
    ubfiz x0, x24, #1, #32
    add x0, x0, #8
    bl _rt_alloc
    str x0, [sp, #PA_ST]
    cbz w24, 7f
    mov x23, x0
    add x0, sp, #PA_I
    mov x1, sp
    bl _nbtr_iter
6:  add x0, sp, #PA_I
    add x1, sp, #PA_B
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #PA_B
    bl tm_state
    strh w0, [x23], #2
    b 6b
7:  ; the class goes on top of the key, then they are sorted
    mov x23, x21
    mov w24, w22
71: cbz w24, 72f
    bl 9f                           ; w0 its state
    bl tm_class
    ldr x9, [x23, #RB_NBT]
    cmp x9, #0
    mov w10, #2
    csel w0, w10, w0, ne
    ldr x9, [x23, #RB_KEY]
    bfi x9, x0, #48, #16
    str x9, [x23, #RB_KEY]
    add x23, x23, #RB_SIZE
    sub w24, w24, #1
    b 71b
72: cbz w22, 8f
    mov x0, x21
    mov x1, x22
    mov x2, #RB_SIZE
    adr x3, rb_before
    bl _qsort
    mov x23, x21
    mov w24, w22
    ldr x25, [x20, #TM_NBT]
73: bl 9f
    ldr x9, [x23, #RB_KEY]          ; back from z, x, y
    mov x10, #0x8000
    ubfx x11, x9, #16, #16
    ubfx x12, x9, #32, #16
    sub w11, w11, w10
    sub w12, w12, w10
    sub w9, w9, w10
    strh w11, [x27], #2
    strh w12, [x27], #2
    strh w9, [x27], #2
    strh w0, [x27], #2
    ldp x1, x2, [x23, #RB_NBT]
    cbz x1, 74f
    ldr w9, [x20, #TM_NPAL]         ; the same ones in the same order for every palette
    cmp w9, w26
    b.ne 74f
    sub x2, x2, x1
    add x0, sp, #PA_POOL
    mov x3, x25
    add x25, x25, #16
    bl pool_take
74: add x23, x23, #RB_SIZE
    subs w24, w24, #1
    b.ne 73b
8:  ldr x0, [sp, #PA_ST]
    bl _rt_free
    sub w26, w26, #1
    b 5b
9:  ldr w9, [x23, #RB_STATE]        ; a number the palette does not have is air
    ldr w10, [sp, #PA_NST]
    mov w0, #0
    cmp w9, w10
    b.hs 91f
    ldr x10, [sp, #PA_ST]
    ldrh w0, [x10, w9, uxtw #1]
91: ret
80: str wzr, [x20, #TM_NPAL]        ; too much: nothing of it is placed
    stp wzr, wzr, [x20, #TM_N]
10: ; T entities_of
    mov x0, sp
    mov x1, x19
    CSTR x2, "entities"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 19f
    ldr w9, [sp, #NV_COUNT]
    ldp x10, x11, [sp, #NV_PTR]
    sub x10, x11, x10
    cmp x10, x9
    b.lo 19f
    cbz w9, 19f
    lsl x0, x9, #6
    bl _rt_alloc
    str x0, [x20, #TM_ENTS]
    mov x23, x0
    add x0, sp, #PA_I
    mov x1, sp
    bl _nbtr_iter
11: add x0, sp, #PA_I
    add x1, sp, #PA_B
    bl _nbtr_next
    cbz w0, 19f
    cmp w0, #TAG_COMPOUND
    b.ne 11b
    add x0, sp, #PA_C
    add x1, sp, #PA_B
    CSTR x2, "nbt"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 11b
    ldp x1, x2, [sp, #PA_C+NV_PTR]
    sub x2, x2, x1
    add x0, sp, #PA_POOL
    add x3, x23, #TY_NBT
    bl pool_take
    add x0, sp, #PA_B
    CSTR x1, "blockPos"
    add x2, x23, #TY_BLOCK
    bl tm_ints
    add x0, sp, #PA_C
    add x1, sp, #PA_B
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 14f
    add x0, sp, #PA_J
    add x1, sp, #PA_C
    bl _nbtr_iter
    mov x24, x23
    mov w25, #3
12: add x0, sp, #PA_J
    add x1, sp, #PA_D
    bl _nbtr_next
    cbz w0, 14f
    cmp w0, #TAG_DOUBLE
    b.hi 13f
    add x0, sp, #PA_D
    bl _nbtr_num
    str d0, [x24]
13: add x24, x24, #8
    subs w25, w25, #1
    b.ne 12b
14: ldr w9, [x20, #TM_NENT]
    add w9, w9, #1
    str w9, [x20, #TM_NENT]
    add x23, x23, #TY_SIZE
    b 11b
19: mov x0, x20
    add x1, sp, #PA_POOL
    bl pool_done
    mov x0, x21
    bl _rt_free
    mov x0, x20
    LEAVE
; rb_before(const RB*, const RB*): for qsort. Leaf
rb_before:
    ldr x9, [x0, #RB_KEY]
    ldr x10, [x1, #RB_KEY]
    ldr w11, [x0, #RB_AT]
    ldr w12, [x1, #RB_AT]
    cmp x9, x10
    b.ne 1f
    cmp w11, w12
1:  cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; tm_pack(x0 name) -> TM* or 0: one of the game's own, which the pack has in its order already
tm_pack:
    ENTER
    bl _tpl_find
    cbz x0, 9f
    mov x19, x0
    ADR x9, sb_sec
    ldr x21, [x9]
    mov x0, #TM_SIZEOF
    bl _rt_alloc
    mov x20, x0
    ldrh w9, [x19, #TPL_SIZE]
    ldrh w10, [x19, #TPL_SIZE+2]
    ldrh w11, [x19, #TPL_SIZE+4]
    stp w9, w10, [x20, #TM_SIZE]
    str w11, [x20, #TM_SIZE+8]
    ldrh w22, [x19, #TPL_NPAL]
    ldp w23, w24, [x19, #TPL_N]     ; and TPL_NNBT
    str w22, [x20, #TM_NPAL]
    stp w23, w24, [x20, #TM_N]
    mul w9, w22, w23
    lsl x0, x9, #3
    add x0, x0, #8
    bl _rt_alloc
    str x0, [x20, #TM_BLOCKS]
    ldp w9, w10, [x19, #TPL_BLOCKS] ; and TPL_STATES
    add x9, x21, x9
    add x10, x21, x10
    ldr w11, [x19, #TPL_PALN]
1:  cbz w22, 3f
    mov w12, w23
2:  cbz w12, 21f
    ldr w13, [x9], #4
    and w14, w13, #63
    ubfx w15, w13, #6, #6
    ubfx w16, w13, #12, #6
    lsr w13, w13, #18
    ldrh w13, [x10, x13, lsl #1]
    strh w14, [x0], #2
    strh w15, [x0], #2
    strh w16, [x0], #2
    strh w13, [x0], #2
    sub w12, w12, #1
    b 2b
21: add x10, x10, x11, lsl #1
    sub w22, w22, #1
    b 1b
3:  lsl x0, x24, #4
    add x0, x0, #16
    bl _rt_alloc
    str x0, [x20, #TM_NBT]
    ldr w9, [x19, #TPL_NBTS]
    add x9, x21, x9
4:  cbz w24, 5f
    ldr w10, [x9], #4
    add x10, x21, x10               ; NB: length, then a head of 3 bytes that it counts
    ldr w11, [x10], #7
    sub w11, w11, #3
    stp x10, x11, [x0], #16
    sub w24, w24, #1
    b 4b
5:  ldr w22, [x19, #TPL_NENT]
    str w22, [x20, #TM_NENT]
    lsl x0, x22, #6
    add x0, x0, #8
    bl _rt_alloc
    str x0, [x20, #TM_ENTS]
    ldr w9, [x19, #TPL_ENTS]
    add x9, x21, x9
6:  cbz w22, 8f
    ldp q0, q1, [x9]                ; TE_POS, TE_BLOCK as in TY; the fourth word is TE_NBT
    str q0, [x0]
    str q1, [x0, #16]
    ldr w10, [x9, #32]
    str w10, [x0, #32]
    ldr w10, [x9, #TE_NBT]
    add x10, x21, x10
    ldr w11, [x10], #7
    sub w11, w11, #3
    stp x10, x11, [x0, #TY_NBT]
    add x9, x9, #TE_BYTES
    add x0, x0, #TY_SIZE
    sub w22, w22, #1
    b 6b
8:  mov x0, x20
9:  LEAVE

; ================================================================ an area of the level as a template (G template_from_world)

.set SC_ORG, 0                      ; i32[3]
.set SC_DIM, 12                     ; i32[3]
.set SC_POOL, 32                    ; NW
.set SC_T, 64                       ; NW: one entity's data
.set SC_NV, 96
.set SC_E, 144
.set SC_NI, 192
.set SC_CAP, 224                    ; u32 room for entities
.set SC_WALK, 228                   ; i32 y, x, z: the cell the walk is at
.set SC_TM, 240                     ; TM*
.set SC_SIZE, 256
; pool_but(x0 frame of tm_scan, x1 cstrs of the keys to leave out, x2 TN *out): the compound in SC_T goes into the pool
pool_but:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x19, #SC_POOL+NW_LEN]
    add x0, x19, #SC_NV
    ldp x1, x2, [x19, #SC_T]        ; NW_BUF, NW_LEN
    bl _nbtr_root
    cbz w0, 5f
    add x0, x19, #SC_NI
    add x1, x19, #SC_NV
    bl _nbtr_iter
1:  add x0, x19, #SC_NI
    add x1, x19, #SC_E
    bl _nbtr_next
    cbz w0, 5f
    mov x23, x20
2:  ldrb w9, [x23]
    cbz w9, 4f
    mov x0, x23
    bl _strlen
    mov x24, x0
    ldr w9, [x19, #SC_E+NV_KEYLEN]
    cmp x0, x9
    b.ne 3f
    mov x0, x23
    ldr x1, [x19, #SC_E+NV_KEY]
    mov x2, x24
    bl _memcmp
    cbz w0, 1b
3:  add x23, x23, x24
    add x23, x23, #1
    b 2b
4:  add x0, x19, #SC_POOL
    add x1, x19, #SC_E
    bl _save_entry
    b 1b
5:  add x0, x19, #SC_POOL
    bl _nbtw_end
    ldr x9, [x19, #SC_POOL+NW_LEN]
    sub x9, x9, x22
    stp x22, x9, [x21]
    LEAVE
.section __TEXT,__const
sc_placekeys: .asciz "x"
    .asciz "y"
    .asciz "z"
    .asciz "keepPacked"
    .byte 0
sc_idkeys: .asciz "UUID"
    .byte 0
.text
.p2align 2

; tm_scan(LVL*, x1 i32 corner[3], x2 i32 size[3] all at least 1, w3 bit 0 entities too, bit 1 without air) -> TM*
tm_scan:
    BXENTER SC_SIZE
    mov x19, x0
    mov w27, w3
    ldr d0, [x1]
    ldr w9, [x1, #8]
    ldr d1, [x2]
    ldr w10, [x2, #8]
    str d0, [sp, #SC_ORG]
    str w9, [sp, #SC_ORG+8]
    str d1, [sp, #SC_DIM]
    str w10, [sp, #SC_DIM+8]
    stp xzr, xzr, [sp, #SC_POOL]
    stp xzr, xzr, [sp, #SC_POOL+16]
    str wzr, [sp, #SC_CAP]
    mov x0, #TM_SIZEOF
    bl _rt_alloc
    mov x20, x0
    ldr d1, [sp, #SC_DIM]
    ldr w10, [sp, #SC_DIM+8]
    str d1, [x20, #TM_SIZE]
    str w10, [x20, #TM_SIZE+8]
    mov w9, #1
    str w9, [x20, #TM_NPAL]
    ldp w9, w11, [sp, #SC_DIM]
    umull x9, w9, w11
    mul x21, x9, x10                ; cells
    ; states and classes in the order y, x, z. Class 3: not in the template
    add x0, x21, x21, lsl #1
    bl _rt_alloc
    mov x22, x0
    add x0, x21, #1
    lsl x0, x0, #3
    bl _rt_alloc
    str x0, [x20, #TM_BLOCKS]
    mov x25, #0
    bl 60f
1:  bl 62f                          ; x23 = P
    GET x23
    mov w24, w0
    mov w26, #3
    BEQB w24, structure_void, 4f
    tbz w27, #1, 2f
    BEQB w24, air, 4f
2:  mov w0, w24
    bl tm_class
    mov w26, w0
    ADR x9, sb_sec                  ; only some states can have an entity: asking for one takes a walk
    ldr x9, [x9]
    cbz x9, 3f
    ldr w10, [x9, #TH_BETYPE]
    add x9, x9, x10
    ldrb w9, [x9, x24]
    cbz w9, 4f
3:  UNP x23
    mov x0, x19
    bl _lvl_be
    cbz x0, 4f
    mov w26, #2
    ldr w9, [x20, #TM_NNBT]
    add w9, w9, #1
    str w9, [x20, #TM_NNBT]
4:  strh w24, [x22, x25, lsl #1]
    add x9, x22, x21, lsl #1
    strb w26, [x9, x25]
    add x25, x25, #1
    bl 61f
    b.lo 1b
    ldr w0, [x20, #TM_NNBT]
    lsl x0, x0, #4
    add x0, x0, #16
    bl _rt_alloc
    str x0, [x20, #TM_NBT]
    ; once for each class
    mov w26, #0
    ldr x24, [x20, #TM_BLOCKS]
5:  mov x25, #0
    bl 60f
6:  add x9, x22, x21, lsl #1
    ldrb w9, [x9, x25]
    cmp w9, w26
    b.ne 7f
    ldrh w10, [x22, x25, lsl #1]
    ldp w4, w5, [sp, #SC_WALK]
    ldr w6, [sp, #SC_WALK+8]
    strh w5, [x24], #2
    strh w4, [x24], #2
    strh w6, [x24], #2
    strh w10, [x24], #2
    ldr w9, [x20, #TM_N]
    add w9, w9, #1
    str w9, [x20, #TM_N]
    cmp w26, #2
    b.ne 7f
    bl 62f
    bl 70f
7:  add x25, x25, #1
    bl 61f
    b.lo 6b
    add w26, w26, #1
    cmp w26, #3
    b.ne 5b
    mov x0, x22
    bl _rt_free
    tbz w27, #0, 8f
    str x20, [sp, #SC_TM]
    mov x0, x19
    ADR x1, sc_entity
    mov x2, sp
    bl _ent_each
8:  mov x0, x20
    add x1, sp, #SC_POOL
    bl pool_done
    mov x0, x20
    LEAVE
60: stp wzr, wzr, [sp, #SC_WALK]    ; the walk begins
    str wzr, [sp, #SC_WALK+8]
    ret
61: ldp w4, w5, [sp, #SC_WALK]      ; and goes on; lo: x25 is another cell
    ldr w6, [sp, #SC_WALK+8]
    ldr w9, [sp, #SC_DIM]
    ldr w11, [sp, #SC_DIM+8]
    add w6, w6, #1
    cmp w6, w11
    b.lo 611f
    mov w6, #0
    add w5, w5, #1
    cmp w5, w9
    b.lo 611f
    mov w5, #0
    add w4, w4, #1
611: stp w4, w5, [sp, #SC_WALK]
    str w6, [sp, #SC_WALK+8]
    cmp x25, x21
    ret
62: ldp w4, w5, [sp, #SC_WALK]
    ldr w6, [sp, #SC_WALK+8]
    ldp w9, w10, [sp, #SC_ORG]
    ldr w11, [sp, #SC_ORG+8]
    add w9, w9, w5
    add w10, w10, w4
    add w11, w11, w6
    PK x23, w9, w10, w11
    ret
70: ; the block entity at x23
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x9, sp, #32
    str x9, [sp, #16]
    add x0, x9, #SC_T
    bl _nbtw_init
    UNP x23
    mov x0, x19
    bl _lvl_be
    ldr x9, [sp, #16]
    cbz x0, 71f
    add x1, x9, #SC_T
    CSTR x2, ""
    bl _be_write
71: ldr x0, [sp, #16]
    ADR x1, sc_placekeys
    ; the place of this block among those with data: how many are done
    ldr x2, [x20, #TM_NBT]
    ldr x9, [x20, #TM_POOL]         ; counts them until pool_done
    add x2, x2, x9, lsl #4
    add x9, x9, #1
    str x9, [x20, #TM_POOL]
    bl pool_but
    ldr x9, [sp, #16]
    add x0, x9, #SC_T
    bl _nbtw_free
    ldp x29, x30, [sp], #32
    ret
; sc_entity(EN*, x1 frame of tm_scan): one that stands in the box, without what rides on others and players
sc_entity:
    ENTER
    mov x19, x0
    mov x21, x1
    ldr x20, [x21, #SC_TM]
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_REMOTE|EF2_REMOVED)
    tst w9, w10
    b.ne 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp w9, w10, [x21, #SC_ORG]
    ldr w11, [x21, #SC_ORG+8]
    ldp w12, w13, [x21, #SC_DIM]
    ldr w14, [x21, #SC_DIM+8]
.irp i, 0, 1, 2
    .if \i == 0
    scvtf d3, w9
    scvtf d4, w12
    .elseif \i == 1
    scvtf d3, w10
    scvtf d4, w13
    .else
    scvtf d3, w11
    scvtf d4, w14
    .endif
    fsub d\i, d\i, d3
    fcmp d\i, #0.0
    b.lt 9f
    fcmp d\i, d4
    b.ge 9f
.endr
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x16, _entsave_inside_fn
    ldr x16, [x16]
    cbz x16, 1f
    mov x0, x19
    blr x16
    cbnz w0, 9f                     ; its vehicle brings it
1:  mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    add x0, x0, x9, lsl #6          ; ET_SIZE
    ldrb w9, [x0, #ET_FLAGS]
    tbz w9, #2, 9f                  ; the type is never saved
    ; room for one more
    ldr w9, [x20, #TM_NENT]
    ldr w10, [x21, #SC_CAP]
    cmp w9, w10
    b.lo 2f
    lsl w10, w10, #1
    add w10, w10, #16
    str w10, [x21, #SC_CAP]
    ldr x0, [x20, #TM_ENTS]
    lsl x1, x10, #6
    bl _realloc
    cbz x0, 9f
    str x0, [x20, #TM_ENTS]
2:  ldr w9, [x20, #TM_NENT]
    ldr x10, [x20, #TM_ENTS]
    add x22, x10, x9, lsl #6
    stp d8, d9, [x22, #TY_POS]
    str d10, [x22, #TY_POS+16]
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    stp w9, w10, [x22, #TY_BLOCK]
    str w11, [x22, #TY_BLOCK+8]
    add x0, x21, #SC_T
    bl _nbtw_init
    add x0, x21, #SC_T
    CSTR x1, ""
    mov x2, x19
    bl _entsave_put
    mov x0, x21
    ADR x1, sc_idkeys
    add x2, x22, #TY_NBT
    bl pool_but
    add x0, x21, #SC_T
    bl _nbtw_free
    ldr x9, [x22, #TY_NBT+8]
    cmp x9, #1                      ; nobody knows how to write it
    b.eq 9f
    ldr w9, [x20, #TM_NENT]
    add w9, w9, #1
    str w9, [x20, #TM_NENT]
9:  LEAVE

; ================================================================ a template as a file (T save_nbt, G write_template)

; tm_ilist(x0 NW*, x1 key, x2 i32 [3])
tm_ilist:
    ENTER
    mov x19, x0
    mov x20, x2
    mov w2, #TAG_INT
    mov w3, #3
    bl _nbtw_list
    mov w21, #3
1:  mov x0, x19
    mov x1, #0
    ldrsw x2, [x20], #4
    bl _nbtw_int
    subs w21, w21, #1
    b.ne 1b
    LEAVE
; tm_write(TM*, x1 name) -> w0 1 it is in its file, 0 it is not and what was there stays. Of several palettes the first
.set WR_NW, PATH_CAP
.set WR_XYZ, WR_NW+NW_SIZE
.set WR_N, WR_XYZ+16
.set WR_SIZE, WR_N+16
tm_write:
    ENTER WR_SIZE
    mov x20, x0
    mov x0, sp
    bl tm_path
    cbz w0, 8f
    add x19, sp, #WR_NW
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    ; palette: by state 1 + number, and the states in the order of their first use
    mov x0, #65536*4
    bl _rt_alloc
    mov x21, x0
    mov w22, #0                     ; entries
    ldr w23, [x20, #TM_N]
    ldr w9, [x20, #TM_NPAL]
    cmp w9, #0
    csel w23, w23, wzr, ne
    ldr x24, [x20, #TM_BLOCKS]
    ldr w9, [x20, #TM_NNBT]
    sub w25, w23, w9                ; blocks before the first with data
    ldr x26, [x20, #TM_NBT]
    mov x0, x19
    CSTR x1, "blocks"
    mov w2, #TAG_COMPOUND
    mov w3, w23
    bl _nbtw_list
1:  cbz w23, 4f
    mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    ldrsh w9, [x24]
    ldrsh w10, [x24, #2]
    ldrsh w11, [x24, #4]
    str w9, [sp, #WR_XYZ]
    str w10, [sp, #WR_XYZ+4]
    str w11, [sp, #WR_XYZ+8]
    mov x0, x19
    CSTR x1, "pos"
    add x2, sp, #WR_XYZ
    bl tm_ilist
    ldrh w9, [x24, #6]
    add x24, x24, #8
    ldrh w10, [x21, x9, lsl #1]
    cbnz w10, 2f
    add x11, x21, #32, lsl #12      ; the second half: the states
    strh w9, [x11, w22, uxtw #1]
    add w22, w22, #1
    mov w10, w22
    strh w10, [x21, x9, lsl #1]
2:  mov x0, x19
    CSTR x1, "state"
    sub w2, w10, #1
    bl _nbtw_int
    cbnz w25, 3f
    mov x0, x19
    CSTR x1, "nbt"
    bl _nbtw_begin
    mov x0, x19
    ldp x1, x2, [x26], #16
    bl _nbtw_raw
    b 31f
3:  sub w25, w25, #1
31: mov x0, x19
    bl _nbtw_end
    sub w23, w23, #1
    b 1b
4:  mov x0, x19
    CSTR x1, "palette"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    add x23, x21, #32, lsl #12
5:  cbz w22, 6f
    ldrh w1, [x23], #2
    mov x0, x19
    bl tm_putstate
    sub w22, w22, #1
    b 5b
6:  mov x0, x21
    bl _rt_free
    mov x0, x19
    CSTR x1, "entities"
    mov w2, #TAG_COMPOUND
    ldr w3, [x20, #TM_NENT]
    bl _nbtw_list
    ldr w21, [x20, #TM_NENT]
    ldr x22, [x20, #TM_ENTS]
7:  cbz w21, 71f
    mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
.irp i, 0, 8, 16
    mov x0, x19
    mov x1, #0
    ldr d0, [x22, #TY_POS+\i]
    bl _nbtw_double
.endr
    mov x0, x19
    CSTR x1, "blockPos"
    add x2, x22, #TY_BLOCK
    bl tm_ilist
    mov x0, x19
    CSTR x1, "nbt"
    bl _nbtw_begin
    mov x0, x19
    ldp x1, x2, [x22, #TY_NBT]
    bl _nbtw_raw
    mov x0, x19
    bl _nbtw_end
    add x22, x22, #TY_SIZE
    sub w21, w21, #1
    b 7b
71: mov x0, x19
    CSTR x1, "size"
    add x2, x20, #TM_SIZE
    bl tm_ilist
    mov x0, x19
    CSTR x1, "DataVersion"
    mov x2, #DATA_VERSION
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    ldp x0, x1, [x19]               ; NW_BUF, NW_LEN
    add x2, sp, #WR_N
    mov w3, #1                      ; gzip
    mov x4, #0
    bl _nbt_deflate
    mov x21, x0
    mov x0, x19
    bl _nbtw_free
    cbz x21, 8f
    mov x0, sp
    mov w1, #'/'
    bl _strrchr
    mov x22, x0
    strb wzr, [x22]
    mov x0, sp
    bl _rt_mkdirs
    mov w9, #'/'
    strb w9, [x22]
    mov x0, sp
    mov x1, x21
    ldr x2, [sp, #WR_N]
    bl _rt_write_file
    mov w22, w0
    mov x0, x21
    bl _free
    cmp w22, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
; tm_putstate(NW*, w1 state): an entry of a palette: NbtUtils.writeBlockState as of 26.3
tm_putstate:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x1, #0
    bl _nbtw_begin
    mov w0, w20
    bl _st_rec
    ldrh w21, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x21, x0, x21, lsl #6        ; BK
    ldr w0, [x21, #BK_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    ldrh w22, [x21, #BK_NPROPS]
    cbz w22, 9f
    mov x0, x19
    CSTR x1, "properties"
    bl _nbtw_begin
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x21, #BK_PROP0]
    add x23, x0, x9, lsl #4         ; PR
1:  ldr w0, [x23], #PR_SIZE
    bl _pack_str
    mov x24, x0
    mov x1, x0
    mov w0, w20
    bl _st_get_str
    mov x2, x0
    mov x0, x19
    mov x1, x24
    bl _nbtw_string
    subs w22, w22, #1
    b.ne 1b
    mov x0, x19
    bl _nbtw_end
9:  mov x0, x19
    bl _nbtw_end
    LEAVE

; ================================================================ a template into the level (P place_in_world, B place_template)

.set PL_TS, 0                       ; TS: a copy of the settings
.set PL_M, 40                       ; i32[4]: x = m0*x + m1*z, z = m2*x + m3*z
.set PL_ROLL, 304                    ; LR: which blocks stay
.set PL_LOOT, 336                    ; LR: seeds of loot
.set PL_PUT, 104                    ; P[] of what was set, in order
.set PL_SRC, 112                    ; P[] of the sources of a fluid among it
.set PL_WET, 120                    ; P[] of what may fill up with water
.set PL_NPUT, 128
.set PL_NSRC, 132
.set PL_NWET, 136
.set PL_UPD, 140                    ; u32 UPD_* its blocks are set with
.set PL_NW, 144
.set PL_NV, 176
.set PL_E, 224                      ; NV
.set PL_NI, 272
.set PL_LO, 56                     ; i32[3] corner of what was set
.set PL_DIM, 68                    ; i32[3]
.set PL_BITS, 96                   ; u8* a bit for each cell in it
.set PL_L, 80                      ; i32[4] a cell
.set PL_SIZE, 368

; _tm_place(LVL*, TM*, const TS*) -> w0 1 placed, 0 there is nothing to place. The template is pinned meanwhile
FN _tm_place
    BXENTER PL_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, sp
    ldp q0, q1, [x2]
    ldr x9, [x2, #32]
    stp q0, q1, [sp, #PL_TS]
    str x9, [sp, #PL_TS+32]
    ldr w9, [x20, #TM_PINS]
    add w9, w9, #1
    str w9, [x20, #TM_PINS]
    mov w27, #0
    ldr w9, [x20, #TM_NPAL]
    cbz w9, 99f
    ; both draw from the same seed, each for itself (B place_template)
    ldr x22, [sp, #PL_TS+TS_SEED]
    cbnz x22, 1f
    mov x0, #0                      ; G create_seed: the clock in ms
    bl _rt_epoch_ms
    mov x22, x0
1:  add x0, sp, #PL_ROLL
    mov x1, x22
    bl _lr_seed
    add x0, sp, #PL_LOOT
    mov x1, x22
    bl _lr_seed
    ; the palette
    ldr s0, [sp, #PL_TS+TS_INTEG]
    fmov s1, #1.0
    fcmp s0, s1
    b.mi 2f
    ldp w9, w10, [sp, #PL_TS+TS_POS]
    ldr w11, [sp, #PL_TS+TS_POS+8]
    MOV32 w12, 3129871              ; random/positional.rs position_seed
    mul w12, w12, w9
    sxtw x12, w12
    MOV32 w13, 116129781
    smull x13, w11, w13
    eor x12, x12, x13
    sxtw x13, w10
    eor x12, x12, x13
    MOV32 w13, 42317861
    mul x13, x13, x12
    add x13, x13, #11
    mul x12, x12, x13
    asr x1, x12, #16
    add x0, sp, #PL_NW
    bl _lr_seed
    add x0, sp, #PL_NW
    b 3f
2:  add x0, sp, #PL_ROLL
3:  ldr w1, [x20, #TM_NPAL]
    bl _lr_bound
    mov w24, w0
    ldr w9, [x20, #TM_N]
    ldr w10, [x20, #TM_NENT]
    ldr w11, [sp, #PL_TS+TS_FLAGS]
    tst w11, #1
    csel w10, wzr, w10, ne
    orr w10, w10, w9
    cbz w10, 99f
    ldp w10, w11, [x20, #TM_SIZE]
    ldr w12, [x20, #TM_SIZE+8]
    cmp w10, #1
    ccmp w11, #1, #8, ge
    ccmp w12, #1, #8, ge
    b.lt 99f
    mov w27, #1
    mul w10, w24, w9
    ldr x24, [x20, #TM_BLOCKS]
    add x24, x24, x10, lsl #3
    add w9, w9, #1
    add x0, x9, x9, lsl #1
    lsl x0, x0, #3
    bl _rt_alloc
    ldr w9, [x20, #TM_N]
    add w9, w9, #1
    str x0, [sp, #PL_PUT]
    add x0, x0, x9, lsl #3
    str x0, [sp, #PL_SRC]
    add x0, x0, x9, lsl #3
    str x0, [sp, #PL_WET]
    stp wzr, wzr, [sp, #PL_NPUT]
    ldr w9, [sp, #PL_TS+TS_FLAGS]
    mov w10, #UPD_CLIENTS
    mov w11, #UPD_CLIENTS|816       ; G load_settings
    tst w9, #2
    csel w10, w11, w10, ne
    stp wzr, w10, [sp, #PL_NWET]
    ; mirrored, then turned around its corner (T transform with the pivot 0)
    ldp w9, w10, [sp, #PL_TS+TS_MIRROR]
    mov w11, #1
    mov w12, #1
    cmp w9, #2
    cneg w11, w11, eq               ; x
    cmp w9, #1
    cneg w12, w12, eq               ; z
    neg w13, w11
    neg w14, w12
    stp w11, wzr, [sp, #PL_M]
    stp wzr, w12, [sp, #PL_M+8]
    cbz w10, 4f
    stp wzr, w14, [sp, #PL_M]
    stp w11, wzr, [sp, #PL_M+8]
    cmp w10, #2
    b.lo 4f
    stp w13, wzr, [sp, #PL_M]
    stp wzr, w14, [sp, #PL_M+8]
    b.eq 4f
    stp wzr, w12, [sp, #PL_M]
    stp w13, wzr, [sp, #PL_M+8]
4:  mov w25, #0
5:  ldr w9, [x20, #TM_N]
    cmp w25, w9
    b.hs 7f
    ldr s0, [sp, #PL_TS+TS_INTEG]
    fmov s1, #1.0
    fcmp s0, s1
    b.pl 6f
    add x0, sp, #PL_ROLL            ; BlockRotProcessor: every block draws
    bl _lr_float
    ldr s1, [sp, #PL_TS+TS_INTEG]
    fcmp s0, s1
    b.hi 61f
6:  bl tp_block
61: add x24, x24, #8
    add w25, w25, #1
    b 5b
7:  bl tp_flood
    ldr w9, [sp, #PL_TS+TS_FLAGS]
    tbnz w9, #1, 8f
    ldr w9, [sp, #PL_NPUT]
    cbz w9, 8f
    bl tp_shapes
8:  ldr w9, [sp, #PL_TS+TS_FLAGS]
    tbnz w9, #0, 9f
    bl tp_entities
9:  ldr x0, [sp, #PL_PUT]
    bl _rt_free
99: mov x0, x20
    bl tm_unpin
    mov w0, w27
    LEAVE
; the clock in milliseconds since 1970
_rt_epoch_ms:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, #0                      ; CLOCK_REALTIME
    add x1, sp, #16
    bl _clock_gettime
    ldp x9, x10, [sp, #16]
    mov x11, #1000
    mul x9, x9, x11
    MOV32 w11, 1000000
    udiv x10, x10, x11
    add x0, x9, x10
    ldp x29, x30, [sp], #32
    ret

; tp_block(x21 frame, x24 TB, w25 its number): one block. F set_block says 0 when nothing changed: then nothing follows
tp_block:
    ENTER 16
    ldrsh w9, [x24]
    ldrsh w10, [x24, #2]
    ldrsh w11, [x24, #4]
    ldp w1, w2, [x21, #PL_M]
    ldp w3, w4, [x21, #PL_M+8]
    mul w12, w1, w9
    madd w12, w2, w11, w12
    mul w13, w3, w9
    madd w13, w4, w11, w13
    ldp w1, w2, [x21, #PL_TS+TS_POS]
    ldr w3, [x21, #PL_TS+TS_POS+8]
    add w12, w12, w1
    add w10, w10, w2
    add w13, w13, w3
    PK x23, w12, w10, w13
    mov x26, #0                     ; its data
    ldp w9, w10, [x20, #TM_N]
    sub w9, w9, w10
    subs w9, w25, w9
    b.lo 1f
    ldr x10, [x20, #TM_NBT]
    add x26, x10, x9, lsl #4
1:  GET x23
    FLU w27, w0                     ; the fluid that was there
    ldrh w0, [x24, #6]
    ldp w9, w10, [x21, #PL_TS+TS_MIRROR]
    ADR x22, sb_sec
    ldr x22, [x22]
    cbz x22, 2f
    cbz w9, 11f
    ldr w11, [x22, #TH_MIR]
    add x11, x22, x11
    add x11, x11, w0, uxtw #2
    sub w9, w9, #1
    ldrh w0, [x11, w9, uxtw #1]
11: cbz w10, 2f
    ldr w11, [x22, #TH_ROT]
    add x11, x22, x11
    add w0, w0, w0, lsl #1
    add x11, x11, w0, uxtw #1
    sub w10, w10, #1
    ldrh w0, [x11, w10, uxtw #1]
2:  mov w25, w0
    cbz x26, 3f
    DEFN w1, barrier                ; clears what the old block had
    mov x0, x23
    mov w2, #820
    bl _bx_set
3:  mov x0, x23
    mov w1, w25
    ldr w2, [x21, #PL_UPD]
    bl _bx_set
    cbz w0, 9f
    ldr w9, [x21, #PL_NPUT]
    ldr x10, [x21, #PL_PUT]
    str x23, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x21, #PL_NPUT]
    cbz x26, 4f
    bl tp_data
4:  cbz x22, 9f
    ldr w9, [x22, #TH_FLAGS]
    add x9, x22, x9
    ldrb w9, [x9, w25, uxtw]
    tbz w9, #2, 5f                  ; TF_SOURCE
    ldr w9, [x21, #PL_NSRC]
    ldr x10, [x21, #PL_SRC]
    str x23, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x21, #PL_NSRC]
    b 9f
5:  ldr w9, [x22, #TH_WET]
    add x9, x22, x9
    ldrh w1, [x9, w25, uxtw #1]
    cbz w1, 9f
    and w10, w27, #0xff
    cmp w10, #1
    b.ne 6f
    bl tp_wet
    b 9f
6:  lsr w10, w27, #8
    cmp w10, #8                     ; a source, of lava then
    b.eq 9f
    ldr w9, [x21, #PL_NWET]
    ldr x10, [x21, #PL_WET]
    str x23, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x21, #PL_NWET]
9:  LEAVE
; tp_wet(x23 P, w1 waterlogged state): the water there stays
tp_wet:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x23
    mov w2, #3
    bl _bx_set
    UNP x23
    mov x0, x19
    mov w4, #1
    mov w5, #5
    bl _lvl_schedule_fluid
    ldp x29, x30, [sp], #16
    ret
; tp_data(x23 P, w25 its state, x26 TN, x21 frame): the saved data into the new entity (F set_block_entity). What holds loot gets a
; seed for it
tp_data:
    ENTER
    UNP x23
    mov x0, x19
    bl _lvl_be
    mov x24, x0
    ldp x9, x10, [x26]
    add x10, x10, x9
    add x27, x21, #PL_NV
    stp x9, x10, [x27, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [x27, #NV_TYPE]
    str xzr, [x21, #PL_NW]
    cbz x22, 4f
    ldr w9, [x22, #TH_FLAGS]
    add x9, x22, x9
    ldrb w9, [x9, w25, uxtw]
    tbz w9, #1, 4f                  ; TF_LOOT
    add x0, x21, #PL_NW
    bl _nbtw_init
    add x0, x21, #PL_NW
    CSTR x1, ""
    bl _nbtw_begin
    add x0, x21, #PL_NI
    mov x1, x27
    bl _nbtr_iter
1:  add x0, x21, #PL_NI
    add x1, x21, #PL_E
    bl _nbtr_next
    cbz w0, 3f
    ldr w9, [x21, #PL_E+NV_KEYLEN]
    cmp w9, #13
    b.ne 2f
    ldr x0, [x21, #PL_E+NV_KEY]
    CSTR x1, "LootTableSeed"
    mov x2, #13
    bl _memcmp
    cbz w0, 1b
2:  add x0, x21, #PL_NW
    add x1, x21, #PL_E
    bl _save_entry
    b 1b
3:  add x0, x21, #PL_LOOT
    bl _lr_long
    mov x2, x0
    add x0, x21, #PL_NW
    CSTR x1, "LootTableSeed"
    bl _nbtw_long
    add x0, x21, #PL_NW
    bl _nbtw_end
    mov x0, x27
    ldp x1, x2, [x21, #PL_NW]
    bl _nbtr_root
4:  cbz x24, 5f
    mov x0, x24
    mov x1, x27
    bl _be_load
    mov x0, x24
    bl _lvl_be_changed
5:  ldr x9, [x21, #PL_NW]
    cbz x9, 9f
    add x0, x21, #PL_NW
    bl _nbtw_free
9:  LEAVE

; tp_flood(x21 frame): blocks that can hold water take it from a source above or beside them that the template did not
; bring, until nothing changes any more
tp_flood:
    ENTER
    ADR x22, sb_sec
    ldr x22, [x22]
    ldr x27, [x21, #PL_WET]
1:  ldr w24, [x21, #PL_NWET]
    cbz w24, 9f
    str wzr, [x21, #PL_NWET]
    mov w20, #0                     ; one was filled (x20 comes back with LEAVE)
    mov x25, x27
2:  ldr x23, [x25], #8
    GET x23
    mov w26, w0
    ldr w9, [x22, #TH_WET]
    add x9, x22, x9
    ldrh w9, [x9, w0, uxtw #1]
    cbz w9, 6f
    ; P: up, north, east, south, west
    ldr x9, [x28, #DU*8]
    bl 7f
    cbnz w0, 3f
    ldr x9, [x28, #DN*8]
    bl 7f
    cbnz w0, 3f
    ldr x9, [x28, #DE*8]
    bl 7f
    cbnz w0, 3f
    ldr x9, [x28, #DS*8]
    bl 7f
    cbnz w0, 3f
    ldr x9, [x28, #DW*8]
    bl 7f
    cbz w0, 6f
3:  cmp w0, #1                      ; the first source decides, lava does not fill anything
    b.ne 6f
    ldr w9, [x22, #TH_WET]
    add x9, x22, x9
    ldrh w1, [x9, w26, uxtw #1]
    bl tp_wet
    mov w20, #1
    b 5f
6:  ldr w9, [x21, #PL_NWET]         ; it stays in the list
    str x23, [x27, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x21, #PL_NWET]
5:  subs w24, w24, #1
    b.ne 2b
    cbnz w20, 1b
9:  LEAVE
7:  ; x9 way -> w0 the fluid's kind when a source is there that is not the template's own
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x9, x9, x23
    str x9, [sp, #16]
    GET x9
    FLU w0, w0
    lsr w9, w0, #8
    cmp w9, #8
    b.ne 8f
    ldr x9, [sp, #16]
    ldr w10, [x21, #PL_NSRC]
    ldr x11, [x21, #PL_SRC]
71: cbz w10, 72f
    ldr x12, [x11], #8
    cmp x12, x9
    b.eq 8f
    sub w10, w10, #1
    b 71b
72: and w0, w0, #0xff
    ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; tp_shapes(x21 frame): what lies at the edge of the placed blocks and they themselves react to each other (P update_shape_at_edge,
; then F update_from_neighbour_shapes for each)
tp_shapes:
    ENTER 16
    ldr w9, [x21, #PL_UPD]
    and w9, w9, #~1
    str w9, [sp]
    ; the box around them
    ldr x24, [x21, #PL_PUT]
    ldr w25, [x21, #PL_NPUT]
    mov w4, #0x7fffffff
    mov w5, w4
    mov w6, w4
    mvn w7, w4
    mov w8, w7
    mov w9, w7
1:  ldr x10, [x24], #8
    UNP x10
    cmp w1, w4
    csel w4, w1, w4, lt
    cmp w2, w5
    csel w5, w2, w5, lt
    cmp w3, w6
    csel w6, w3, w6, lt
    cmp w1, w7
    csel w7, w1, w7, gt
    cmp w2, w8
    csel w8, w2, w8, gt
    cmp w3, w9
    csel w9, w3, w9, gt
    subs w25, w25, #1
    b.ne 1b
    sub w7, w7, w4
    sub w8, w8, w5
    sub w9, w9, w6
    add w7, w7, #1
    add w8, w8, #1
    add w9, w9, #1
    stp w4, w5, [x21, #PL_LO]
    str w6, [x21, #PL_LO+8]
    stp w7, w8, [x21, #PL_DIM]
    str w9, [x21, #PL_DIM+8]
    umull x0, w7, w8
    mul x0, x0, x9
    lsr x0, x0, #3
    add x0, x0, #8
    bl _rt_alloc
    str x0, [x21, #PL_BITS]
    ldr x24, [x21, #PL_PUT]
    ldr w25, [x21, #PL_NPUT]
2:  ldr x10, [x24], #8
    UNP x10
    ldp w4, w5, [x21, #PL_LO]
    ldr w6, [x21, #PL_LO+8]
    sub w1, w1, w4
    sub w2, w2, w5
    sub w3, w3, w6
    bl 8f
    mov w10, #1
    lsl w10, w10, w9
    ldrb w9, [x11]
    orr w9, w9, w10
    strb w9, [x11]
    subs w25, w25, #1
    b.ne 2b
    ; X-Y rows along Z, then Z-X along Y, then Y-Z along X
    ADR x22, sb_axes
    mov w20, #3                     ; comes back with LEAVE
3:  str xzr, [x21, #PL_L]
    str xzr, [x21, #PL_L+8]
    mov w24, #0                     ; a
31: mov w25, #0                     ; b
32: mov w26, #0                     ; c
    mov w27, #0                     ; the last cell was one of them
33: add x9, x21, #PL_L
    ldrb w10, [x22]
    ldrb w11, [x22, #1]
    ldrb w12, [x22, #2]
    str w24, [x9, x10, lsl #2]
    str w25, [x9, x11, lsl #2]
    str w26, [x9, x12, lsl #2]
    add x10, x21, #PL_DIM
    ldr w10, [x10, x12, lsl #2]
    mov w23, #0
    cmp w26, w10
    b.eq 34f
    ldp w1, w2, [x21, #PL_L]
    ldr w3, [x21, #PL_L+8]
    bl 8f
    ldrb w10, [x11]
    lsr w10, w10, w9
    and w23, w10, #1
34: cmp w23, w27
    b.eq 36f
    ldp w1, w2, [x21, #PL_L]
    ldr w3, [x21, #PL_L+8]
    ldp w4, w5, [x21, #PL_LO]
    ldr w6, [x21, #PL_LO+8]
    add w1, w1, w4
    add w2, w2, w5
    add w3, w3, w6
    PK x0, w1, w2, w3
    ldrb w1, [x22, #3]
    cbnz w23, 35f                   ; it begins here: its face against the way
    ldrb w10, [x22, #2]             ; it ended with the cell before: the other face of that
    ldr x11, [x28, w1, uxtw #3]
    add x0, x0, x11
    eor w1, w1, #1
35: ldr w2, [sp]
    bl tp_face
36: mov w27, w23
    ldrb w12, [x22, #2]
    add x10, x21, #PL_DIM
    ldr w10, [x10, x12, lsl #2]
    add w26, w26, #1
    cmp w26, w10
    b.le 33b
    ldrb w11, [x22, #1]
    add x10, x21, #PL_DIM
    ldr w10, [x10, x11, lsl #2]
    add w25, w25, #1
    cmp w25, w10
    b.lo 32b
    ldrb w11, [x22]
    add x10, x21, #PL_DIM
    ldr w10, [x10, x11, lsl #2]
    add w24, w24, #1
    cmp w24, w10
    b.lo 31b
    add x22, x22, #4
    subs w20, w20, #1
    b.ne 3b
    ldr x0, [x21, #PL_BITS]
    bl _rt_free
    ; each of them
    ldr x24, [x21, #PL_PUT]
    ldr w25, [x21, #PL_NPUT]
    ldr w26, [sp]
    orr w26, w26, #16
5:  ldr x23, [x24], #8
    GET x23
    mov w22, w0
    mov w1, w0
    mov x0, x23
    bl _bx_fromshapes
    mov w20, w0
    cmp w0, w22
    b.eq 6f
    mov x0, x23
    mov w1, w20
    mov w2, w26
    bl _bx_set
6:  BLKOF w1, w20
    mov x0, x23
    bl _bx_upd
    subs w25, w25, #1
    b.ne 5b
    LEAVE
8:  ; w1, w2, w3 a cell -> x11 its byte, w9 its bit
    ldp w10, w11, [x21, #PL_DIM]
    ldr w12, [x21, #PL_DIM+8]
    umull x9, w1, w11
    add x9, x9, w2, uxtw
    mul x9, x9, x12
    add x9, x9, w3, uxtw
    ldr x11, [x21, #PL_BITS]
    add x11, x11, x9, lsr #3
    and w9, w9, #7
    ret
; tp_face(x0 P of a placed block, w1 direction of the face, w2 flags): both sides of it look at each other (F
; update_shape_at_face)
tp_face:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    NB x23, x20, w21
    GET x20
    mov w24, w0
    GET x23
    mov w25, w0
    mov x0, x20
    mov w1, w24
    mov w2, w21
    mov x3, x23
    mov w4, w25
    bl _bx_shape
    mov w26, w0
    cmp w0, w24
    b.eq 1f
    mov x0, x20
    mov w1, w26
    mov w2, w22
    bl _bx_set
1:  mov x0, x23
    mov w1, w25
    eor w2, w21, #1
    mov x3, x20
    mov w4, w26
    bl _bx_shape
    cmp w0, w25
    b.eq 2f
    mov w1, w0
    mov x0, x23
    mov w2, w22
    bl _bx_set
2:  LEAVE

; tp_entities(x21 frame): P placed_entity for each, then it joins the level
.set EP_POS, 0                      ; f64[3]
.set EP_BLOCK, 24                   ; i32[4]
.set EP_ROT, 48                     ; NV its Rotation. Type 0: it has none
.set EP_PAINT, 96                   ; u32 it is a painting
.set EP_SIZE, 112
tp_entities:
    ENTER EP_SIZE
    ldr w24, [x20, #TM_NENT]
    ldr x25, [x20, #TM_ENTS]
Lnextent:
    cbz w24, 99f
    ; the exact place: mirrored and turned inside the first block's space (T transform_vec with the pivot 0)
    ldp d0, d1, [x25, #TY_POS]
    ldr d2, [x25, #TY_POS+16]
    fmov d3, #1.0
    ldp w9, w10, [x21, #PL_TS+TS_MIRROR]
    cmp w9, #1
    b.ne 2f
    fsub d2, d3, d2
2:  cmp w9, #2
    b.ne 3f
    fsub d0, d3, d0
3:  cbz w10, 6f
    cmp w10, #2
    b.lo 4f
    b.eq 5f
    fsub d4, d3, d0                 ; counterclockwise: (z, 1 - x)
    fmov d0, d2
    fmov d2, d4
    b 6f
4:  fsub d4, d3, d2                 ; clockwise: (1 - z, x)
    fmov d2, d0
    fmov d0, d4
    b 6f
5:  fsub d0, d3, d0
    fsub d2, d3, d2
6:  ldp w1, w2, [x21, #PL_TS+TS_POS]
    ldr w3, [x21, #PL_TS+TS_POS+8]
    scvtf d4, w1
    scvtf d5, w2
    scvtf d6, w3
    fadd d0, d0, d4
    fadd d1, d1, d5
    fadd d2, d2, d6
    stp d0, d1, [sp, #EP_POS]
    str d2, [sp, #EP_POS+16]
    ldp w9, w10, [x25, #TY_BLOCK]
    ldr w11, [x25, #TY_BLOCK+8]
    ldp w4, w5, [x21, #PL_M]
    ldp w6, w7, [x21, #PL_M+8]
    madd w1, w4, w9, w1
    madd w1, w5, w11, w1
    add w2, w2, w10
    madd w3, w6, w9, w3
    madd w3, w7, w11, w3
    stp w1, w2, [sp, #EP_BLOCK]
    str w3, [sp, #EP_BLOCK+8]
    str wzr, [sp, #EP_ROT+NV_TYPE]
    ; its data
    ldp x9, x10, [x25, #TY_NBT]
    add x10, x10, x9
    add x26, x21, #PL_NV
    stp x9, x10, [x26, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [x26, #NV_TYPE]
    str wzr, [sp, #EP_PAINT]
    add x0, x21, #PL_E
    mov x1, x26
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 7f
.irp id, minecraft:painting, painting
    add x0, x21, #PL_E
    CSTR x1, "\id"
    bl _nbtr_is
    ldr w9, [sp, #EP_PAINT]
    orr w9, w9, w0
    str w9, [sp, #EP_PAINT]
.endr
7:  add x27, x21, #PL_NW
    mov x0, x27
    bl _nbtw_init
    mov x0, x27
    CSTR x1, ""
    bl _nbtw_begin
    add x0, x21, #PL_NI
    mov x1, x26
    bl _nbtr_iter
Lentry:
    add x0, x21, #PL_NI
    add x1, x21, #PL_E
    bl _nbtr_next
    cbz w0, Lentries
.macro ENTKEY text, to
    add x0, x21, #PL_E
    CSTR x1, "\text"
    bl nv_key
    cbnz w0, \to
.endm
    ENTKEY "Pos", Lentry
    ENTKEY "UUID", Lentry
    ENTKEY "Rotation", Lrotation
    ENTKEY "block_pos", Lblockpos
    ENTKEY "TileX", Ltilex
    ENTKEY "TileY", Ltiley
    ENTKEY "TileZ", Ltilez
    ENTKEY "Facing", Lfacing
    ENTKEY "facing", Lpaintfacing
Lsame:
    mov x0, x27
    add x1, x21, #PL_E
    bl _save_entry
    b Lentry
Lrotation:
    ldp q0, q1, [x21, #PL_E]
    ldr q2, [x21, #PL_E+32]
    stp q0, q1, [sp, #EP_ROT]
    str q2, [sp, #EP_ROT+32]
    b Lentry
Lblockpos:
    mov x0, x27
    CSTR x1, "block_pos"
    add x2, sp, #EP_BLOCK
    mov w3, #3
    bl _nbtw_ints
    b Lentry
Ltilex:
    CSTR x1, "TileX"
    ldrsw x2, [sp, #EP_BLOCK]
    b 1f
Ltiley:
    CSTR x1, "TileY"
    ldrsw x2, [sp, #EP_BLOCK+4]
    b 1f
Ltilez:
    CSTR x1, "TileZ"
    ldrsw x2, [sp, #EP_BLOCK+8]
1:  mov x0, x27
    bl _nbtw_int
    b Lentry
Lfacing:                            ; a direction in space: turned, then mirrored
    ldr w9, [x21, #PL_E+NV_TYPE]
    cmp w9, #TAG_BYTE
    b.ne Lsame
    add x0, x21, #PL_E
    bl _nbtr_int
    sub w9, w0, #DN
    cmp w9, #4
    b.hs Lsame
    ldp w9, w10, [x21, #PL_TS+TS_MIRROR]
    ADR x11, cw3d
    add x11, x11, w10, uxtw #3
    ldrb w2, [x11, w0, uxtw]
    lsr w12, w2, #1                 ; 1 = north and south, 2 = west and east
    cmp w12, w9
    b.ne 2f
    eor w2, w2, #1
2:  mov x0, x27
    CSTR x1, "Facing"
    bl _nbtw_byte
    b Lentry
Lpaintfacing:                       ; south, west, north, east
    ldr w9, [sp, #EP_PAINT]
    cbz w9, Lsame
    ldr w9, [x21, #PL_E+NV_TYPE]
    cmp w9, #TAG_BYTE
    b.ne Lsame
    add x0, x21, #PL_E
    bl _nbtr_int
    cmp w0, #4
    b.hs Lsame
    ldp w9, w10, [x21, #PL_TS+TS_MIRROR]
    add w2, w0, w10
    and w2, w2, #3
    cbz w9, 2f
    sub w9, w9, #1
    and w10, w2, #1
    cmp w9, w10
    b.ne 2f
    eor w2, w2, #2
2:  mov x0, x27
    CSTR x1, "facing"
    bl _nbtw_byte
    b Lentry
Lentries:
    mov x0, x27
    CSTR x1, "Pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
.irp i, 0, 8, 16
    mov x0, x27
    mov x1, #0
    ldr d0, [sp, #EP_POS+\i]
    bl _nbtw_double
.endr
    ; Rotation: the yaw as Entity.rotate and Entity.mirror give it, the rest as it was
    movi d8, #0                     ; yaw
    movi d9, #0                     ; pitch
    ldr w9, [sp, #EP_ROT+NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 3f
    add x0, x21, #PL_NI
    add x1, sp, #EP_ROT
    bl _nbtr_iter
    add x0, x21, #PL_NI
    add x1, x21, #PL_E
    bl _nbtr_next
    cmp w0, #TAG_FLOAT
    b.ne 3f
    add x0, x21, #PL_E
    bl _nbtr_num
    fcvt s0, d0
    LF s1, 360.0
    bl _fmodf
    LF s1, 180.0
    LF s3, 360.0
    fneg s2, s1
    fcmp s0, s1
    b.lt 1f
    fsub s0, s0, s3
    b 2f
1:  fcmp s0, s2
    b.pl 2f
    fadd s0, s0, s3
2:  fmov s8, s0
    add x0, x21, #PL_NI
    add x1, x21, #PL_E
    bl _nbtr_next
    cmp w0, #TAG_FLOAT
    b.ne 3f
    add x0, x21, #PL_E
    bl _nbtr_num
    fcvt s9, d0
3:  ldp w9, w10, [x21, #PL_TS+TS_MIRROR]
    mov w11, #90
    mul w10, w10, w11
    scvtf s1, w10
    fadd s1, s8, s1                 ; turned
    fmov s2, s8                     ; mirrored
    cmp w9, #2
    b.ne 4f
    fneg s2, s8
4:  cmp w9, #1
    b.ne 5f
    LF s3, 180.0
    fsub s2, s3, s8
5:  fadd s1, s1, s2
    fsub s8, s1, s8
    mov x0, x27
    CSTR x1, "Rotation"
    mov w2, #TAG_FLOAT
    mov w3, #2
    bl _nbtw_list
    mov x0, x27
    mov x1, #0
    fmov s0, s8
    bl _nbtw_float
    mov x0, x27
    mov x1, #0
    fmov s0, s9
    bl _nbtw_float
    mov x0, x27
    bl _nbtw_end
    mov x0, x26
    ldp x1, x2, [x27]               ; NW_BUF, NW_LEN
    bl _nbtr_root
    cbz w0, 6f
    mov x0, x19
    mov x1, x26
    bl _entsave_summon
6:  mov x0, x27
    bl _nbtw_free
    add x25, x25, #TY_SIZE
    sub w24, w24, #1
    b Lnextent
99: LEAVE
; nv_key(x0 const NV *entry, x1 cstr) -> w0 1 when that is its key
nv_key:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    mov x2, x0
    ldp x9, x1, [sp, #16]
    ldr w10, [x9, #NV_KEYLEN]
    cmp x2, x10
    mov w0, #0
    b.ne 1f
    ldr x0, [x9, #NV_KEY]
    bl _memcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ the block

; sb_save(x23 P, w1 1 = into its file too) -> w0 1: saveStructure (G save_structure, save_structure_area)
sb_save:
    ENTER 32
    mov w24, w1
    bl sb_at
    cbz x0, 8f
    mov x21, x1
    ldr x22, [x21, #SB_NAME]
    cbz x22, 8f
    UNP x23
    ldp w9, w10, [x21, #SB_POS]
    ldr w11, [x21, #SB_POS+8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ldp w9, w10, [x21, #SB_SIZE]
    ldr w11, [x21, #SB_SIZE+8]
    cmp w9, #1
    ccmp w10, #1, #8, ge
    ccmp w11, #1, #8, ge
    b.lt 1f
    mov x0, x19
    mov x1, sp
    add x2, x21, #SB_SIZE
    ldr w3, [x21, #SB_FLAGS]
    mvn w3, w3
    and w3, w3, #1<<SBF_NOENT
    bl tm_scan
    mov x20, x0
    b 2f
1:  mov x0, x22                     ; a side of the area is empty: the template stays as it is, or is a new one
    bl _tm_get
    mov x20, x0
    cbnz x0, 3f
    mov x0, #TM_SIZEOF
    bl _rt_alloc
    mov x20, x0
    mov w9, #1
    str w9, [x20, #TM_NPAL]
2:  mov x0, x20
    mov x1, x22
    bl tm_put
3:  ldr x0, [x20, #TM_AUTHOR]
    bl _rt_free
    ldr x0, [x21, #SB_AUTHOR]
    CSTR x9, ""
    cmp x0, #0
    csel x0, x0, x9, ne
    bl _strdup
    str x0, [x20, #TM_AUTHOR]
    mov w0, #1
    cbz w24, 9f
    mov x0, x20
    ldr x1, [x20, #TM_NAME]
    bl tm_write
    b 9f
8:  mov w0, #0
9:  LEAVE
; sb_info(x20 TM*, x21 record, x22 BE*): the block takes its author and size (loadStructureInfo)
sb_info:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d0, [x20, #TM_SIZE]
    ldr w9, [x20, #TM_SIZE+8]
    str d0, [x21, #SB_SIZE]
    str w9, [x21, #SB_SIZE+8]
    ldr x0, [x21, #SB_AUTHOR]
    bl _rt_free
    ldr x0, [x20, #TM_AUTHOR]
    CSTR x9, "?"
    cmp x0, #0
    csel x0, x0, x9, ne
    bl _strdup
    str x0, [x21, #SB_AUTHOR]
    mov x0, x22
    bl _lvl_be_changed
    ldp x29, x30, [sp], #16
    ret
; sb_place(x23 P, x20 TM*, x21 record, x22 BE*): placeStructure
sb_place:
    ENTER TS_SIZE+8
    bl sb_info
    UNP x23
    ldp w9, w10, [x21, #SB_POS]
    ldr w11, [x21, #SB_POS+8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    stp w1, w2, [sp, #TS_POS]
    str w3, [sp, #TS_POS+8]
    ldp w9, w10, [x21, #SB_MIRROR]
    stp w9, w10, [sp, #TS_MIRROR]
    ldr w9, [x21, #SB_FLAGS]
    and w9, w9, #3                  ; SBF_NOENT and SBF_STRICT are the bits of TS_FLAGS
    str w9, [sp, #TS_FLAGS]
    ldr w9, [x21, #SB_INTEG]
    str w9, [sp, #TS_INTEG]
    ldr x9, [x21, #SB_SEED]
    str x9, [sp, #TS_SEED]
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl _tm_place
    LEAVE
; sb_same(x23 P) -> w0 0 there is no such template or it does not load (isStructureLoadable), 1 only its size was taken, 2 it was
; placed (placeStructureIfSameSize)
sb_same:
    ENTER
    bl sb_at
    cbz x0, 8f
    mov x22, x0
    mov x21, x1
    ldr w9, [x21, #SB_MODE]
    cmp w9, #SM_LOAD
    b.ne 8f
    ldr x0, [x21, #SB_NAME]
    cbz x0, 8f
    bl _tm_get
    cbz x0, 8f
    mov x20, x0
    ldr x9, [x20, #TM_SIZE]
    ldur x10, [x21, #SB_SIZE]
    ldr w11, [x20, #TM_SIZE+8]
    ldr w12, [x21, #SB_SIZE+8]
    cmp x9, x10
    ccmp w11, w12, #0, eq
    b.ne 1f
    bl sb_place
    mov w0, #2
    b 9f
1:  bl sb_info
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; sb_trigger(x23 P, x21 record, x22 BE*): StructureBlock.trigger: what a redstone signal starts
sb_trigger:
    ENTER
    ldr w9, [x21, #SB_MODE]
    ldr x0, [x21, #SB_NAME]
    cbz x0, 9f
    cmp w9, #SM_LOAD
    b.eq 1f
    cmp w9, #SM_CORNER
    b.eq 2f
    cbnz w9, 9f
    mov w1, #0                      ; SM_SAVE, only in memory
    bl sb_save
    b 9f
1:  bl _tm_get
    cbz x0, 9f
    mov x20, x0
    bl sb_place
    b 9f
2:  bl tm_forget                    ; unloadStructure
9:  LEAVE

; _sbk_signal(LVL*, x1 P): a neighbour of a structure block changed: a new signal starts it once. NF_STRUCTURE, after the
; updates around it are over
FN _sbk_signal
    BXENTER
    mov x19, x0
    mov x23, x1
    bl sb_at
    cbz x0, 9f
    mov x22, x0
    mov x21, x1
    mov x0, x23
    bl _bx_hassig
    ldr w9, [x21, #SB_FLAGS]
    ubfx w10, w9, #SBF_POWERED, #1
    cmp w0, w10
    b.eq 9f
    eor w9, w9, #1<<SBF_POWERED
    str w9, [x21, #SB_FLAGS]
    mov w24, w0
    mov x0, x22
    bl _lvl_be_changed
    cbz w24, 9f
    bl sb_trigger
9:  LEAVE

; _sbk_placed(LVL*, w1 x, w2 y, w3 z): somebody placed a block there. A structure block remembers who (StructureBlock.setPlacedBy)
FN _sbk_placed
    BXENTER
    PK x23, w1, w2, w3
    mov x19, x0
    bl sb_at
    cbz x0, 8f
    mov x22, x0
    mov x21, x1
    ldr x0, [x21, #SB_AUTHOR]
    bl _rt_free
    ADR x9, _ui
    ldr x0, [x9, #UI_NAME]
    CSTR x9, "Player"
    cmp x0, #0
    csel x0, x0, x9, ne
    bl _strdup
    str x0, [x21, #SB_AUTHOR]
    mov x0, x22
    bl _lvl_be_changed
    LEAVE
8:  mov x0, x19
    mov x1, x23
    bl tb_placed
    LEAVE

; sb_detect(x23 P) -> w0 1: detectSize: the corner blocks of its name around it say where the area is
sb_detect:
    ENTER 32
    bl sb_at
    cbz x0, 8f
    mov x22, x0
    mov x21, x1
    ldr w9, [x21, #SB_MODE]
    cbnz w9, 8f                     ; SM_SAVE
    mov w9, #0x7fffffff
    mvn w10, w9
    stp w9, w9, [sp]                ; smallest, then largest place
    stp w9, w10, [sp, #8]
    stp w10, w10, [sp, #16]
    mov w20, #0                     ; how many
    UNP x23
    sub w9, w1, #SCAN
    asr w24, w9, #4
    sub w9, w3, #SCAN
    asr w25, w9, #4
1:  mov x0, x19
    mov w1, w24
    mov w2, w25
    bl _lvl_chunk
    cbz x0, 6f
    ldr x26, [x0, #CH_BE]
2:  cbz x26, 6f
    ldr w9, [x26, #BE_TYPE]
    ADR x10, sb_type
    ldr w10, [x10]
    cmp w9, w10
    b.ne 5f
    UNP x23
    ldr w9, [x26, #BE_POS]
    ldr w10, [x26, #BE_POS+8]
    subs w9, w9, w1
    cneg w9, w9, mi
    subs w10, w10, w3
    cneg w10, w10, mi
    cmp w9, w10
    csel w9, w9, w10, gt
    cmp w9, #SCAN
    b.gt 5f
    mov x0, x26
    bl sb_rec
    ldr w9, [x0, #SB_MODE]
    cmp w9, #SM_CORNER
    b.ne 5f
    ldr x0, [x0, #SB_NAME]
    ldr x1, [x21, #SB_NAME]
    cmp x0, #0
    ccmp x1, #0, #4, ne
    b.ne 3f
    cmp x0, x1                      ; one without a name: both must be
    b.ne 5f
    b 4f
3:  bl _strcmp
    cbnz w0, 5f
4:  ldp w1, w2, [x26, #BE_POS]
    ldr w3, [x26, #BE_POS+8]
    bl 7f
    add w20, w20, #1
5:  ldr x26, [x26, #BE_NEXT]
    b 2b
6:  UNP x23
    add w24, w24, #1
    add w9, w1, #SCAN
    cmp w24, w9, asr #4
    b.le 1b
    sub w9, w1, #SCAN
    asr w24, w9, #4
    add w25, w25, #1
    add w9, w3, #SCAN
    cmp w25, w9, asr #4
    b.le 1b
    cbz w20, 8f
    cmp w20, #1
    b.ne 61f
    bl 7f                           ; a single corner: the block itself is the other one
61: UNP x23
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    ldp w13, w14, [sp, #16]
    sub w12, w12, w9
    sub w13, w13, w10
    sub w14, w14, w11
    cmp w12, #2
    ccmp w13, #2, #8, ge
    ccmp w14, #2, #8, ge
    b.lt 8f
    sub w9, w9, w1
    sub w10, w10, w2
    sub w11, w11, w3
    add w9, w9, #1
    add w10, w10, #1
    add w11, w11, #1
    stp w9, w10, [x21, #SB_POS]
    str w11, [x21, #SB_POS+8]
    sub w12, w12, #1
    sub w13, w13, #1
    sub w14, w14, #1
    stp w12, w13, [x21, #SB_SIZE]
    str w14, [x21, #SB_SIZE+8]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
7:  ; w1, w2, w3 into the box at sp
    mov x9, sp
.irp r, 1, 2, 3
    ldr w10, [x9]
    cmp w\r, w10
    csel w10, w\r, w10, lt
    ldr w11, [x9, #12]
    cmp w\r, w11
    csel w11, w\r, w11, gt
    str w11, [x9, #12]
    str w10, [x9], #4
.endr
    ret

; ---------------------------------------------------------------- the edit screen

; _sbk_view(LVL*, w1 x, w2 y, w3 z, x4 SB *out) -> w0 1: what the block there is set to. The texts are never 0 and stay until it
; changes. 0 none is there (then the screen closes)
FN _sbk_view
    BXENTER
    PK x23, w1, w2, w3
    mov x24, x4
    bl sb_at
    cbz x0, 9f
    mov x0, x24
    mov x2, #SB_SIZEOF
    bl _memcpy
    CSTR x11, ""
.irp at, SB_NAME, SB_AUTHOR, SB_META
    ldr x9, [x24, #\at]
    cmp x9, #0
    csel x9, x9, x11, ne
    str x9, [x24, #\at]
.endr
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _sbk_edit(LVL*, w1 x, w2 y, w3 z, x4 const SB*, w5 what: 0 Done or a change of the mode, 1 SAVE, 2 LOAD, 3 DETECT) -> w0 1:
; handleSetStructureBlock (G apply_set_structure_block). Of the SB the author and SBF_POWERED are not read; the name is the text
; as it was typed. It says in the chat what happened. 0 the player may not, or no structure block is there
FN _sbk_edit
    BXENTER NAMEMAX
    mov x19, x0
    PK x23, w1, w2, w3
    mov x24, x4
    mov w25, w5
    bl sb_may
    cbz w0, 9f
    ldp w9, w10, [x24, #SB_MODE]    ; and SB_MIRROR
    ldr w11, [x24, #SB_ROT]
    cmp w9, #3
    ccmp w10, #2, #2, ls
    ccmp w11, #3, #2, ls
    ccmp w25, #3, #2, ls
    b.hi 9f
    bl sb_at
    cbz x0, 9f
    mov x22, x0
    mov x21, x1
    ldr w9, [x24, #SB_MODE]
    str w9, [x21, #SB_MODE]
    ; the state shows the mode too. The entity stays, only a property changes
    GET x23
    mov w20, w0
    ADR x0, sb_props
    ldr w1, [x24, #SB_MODE]
    bl sb_nth
    mov x2, x0
    mov w0, w20
    CSTR x1, "mode"
    bl _st_with
    cmp w0, w20
    b.eq 1f
    mov w4, w0
    UNP x23
    mov x0, x19
    mov w5, #UPD_CLIENTS
    bl _lvl_set
    bl sb_at
    cbz x0, 9f
    mov x22, x0
    mov x21, x1
1:  ; the texts may be the record's own, as _sbk_view gave them
    ldr x20, [x21, #SB_META]
    str xzr, [x21, #SB_META]
    ldr x0, [x24, #SB_META]
    cbz x0, 2f
    ldrb w9, [x0]
    cbz w9, 2f
    bl _strdup
    str x0, [x21, #SB_META]
2:  mov x0, x20
    bl _rt_free
    ldr x26, [x21, #SB_NAME]        ; what was typed is said again when it is no name
    ldr x0, [x24, #SB_NAME]
    str xzr, [x21, #SB_NAME]
    mov x1, sp
    bl sb_setname
    ldr x9, [x21, #SB_NAME]
    cbnz x9, 3f
    CSTR x0, "structure_block.invalid_structure_name"
    ldr x1, [x24, #SB_NAME]
    CSTR x9, ""
    cmp x1, #0
    csel x1, x1, x9, ne
    bl sb_say
3:  mov x0, x26
    bl _rt_free
    movi v4.4s, #LIMIT              ; G clamp_structure_block_bounds
    neg v5.4s, v4.4s
    ldr d0, [x24, #SB_POS]
    ldr s1, [x24, #SB_POS+8]
    smin v0.2s, v0.2s, v4.2s
    smin v1.2s, v1.2s, v4.2s
    smax v0.2s, v0.2s, v5.2s
    smax v1.2s, v1.2s, v5.2s
    str d0, [x21, #SB_POS]
    str s1, [x21, #SB_POS+8]
    movi v5.4s, #0
    ldur d0, [x24, #SB_SIZE]
    ldr s1, [x24, #SB_SIZE+8]
    smin v0.2s, v0.2s, v4.2s
    smin v1.2s, v1.2s, v4.2s
    smax v0.2s, v0.2s, v5.2s
    smax v1.2s, v1.2s, v5.2s
    stur d0, [x21, #SB_SIZE]
    str s1, [x21, #SB_SIZE+8]
    ldp w9, w10, [x24, #SB_MIRROR]
    stp w9, w10, [x21, #SB_MIRROR]
    ldr w9, [x24, #SB_FLAGS]
    ldr w10, [x21, #SB_FLAGS]
    and w9, w9, #~(1<<SBF_POWERED)
    and w10, w10, #1<<SBF_POWERED
    orr w9, w9, w10
    ldr w10, [x24, #SB_INTEG]
    stp w9, w10, [x21, #SB_FLAGS]
    ldr x9, [x24, #SB_SEED]
    str x9, [x21, #SB_SEED]
    mov x0, x22
    bl _lvl_be_changed
    ldr x26, [x21, #SB_NAME]
    cbz x26, 8f
    cbz w25, 8f
    mov x0, sp                      ; the block may be gone when it is said
    mov x1, x26
    mov x2, #NAMEMAX
    bl _strlcpy
    cmp w25, #2
    b.eq 5f
    b.hi 6f
    ldr w9, [x21, #SB_MODE]
    mov w0, #0
    cbnz w9, 4f                     ; SM_SAVE
    mov w1, #1
    bl sb_save
4:  cmp w0, #0
    CSTR x0, "structure_block.save_success"
    CSTR x9, "structure_block.save_failure"
    csel x0, x0, x9, ne
    mov x1, sp
    b 7f
5:  bl sb_same
    cmp w0, #1
    CSTR x0, "structure_block.load_success"
    CSTR x9, "structure_block.load_prepare"
    csel x0, x0, x9, hi
    CSTR x9, "structure_block.load_not_found"
    csel x0, x0, x9, hs
    mov x1, sp
    b 7f
6:  bl sb_detect
    cbz w0, 61f
    mov x0, x22
    bl _lvl_be_changed
    CSTR x0, "structure_block.size_success"
    mov x1, sp
    b 7f
61: CSTR x0, "structure_block.size_failure"
    mov x1, #0
7:  bl sb_say
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _sbk_box(BE*, x1 i32 out[6]) -> w0 0 nothing to draw, 1 a box, 2 a box with marks for air, barriers, light and structure
; voids in it: R render_mode and renderable_box. out: offset from the block, size. For whoever draws it, within 96 blocks and
; for operators in creative mode and spectators only (G bounding_box_gizmos). -1 it is no structure block's entity
FN _sbk_box
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sb_type
    ldr w10, [x10]
    cmp w9, w10
    b.eq 1f
    mov w0, #-1
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl sb_rec
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    mov x2, x0
    mov w0, #0
    ldr w9, [x2, #SB_MODE]
    ldr w10, [x2, #SB_FLAGS]
    cmp w9, #SM_LOAD
    b.hi 9f
    b.eq 2f
    ubfx w0, w10, #SBF_AIR, #1
    add w0, w0, #1
    b 3f
2:  ubfx w0, w10, #SBF_BOX, #1
    cbz w0, 9f
3:  ldp w3, w4, [x2, #SB_POS]       ; x_origin, y0
    ldr w5, [x2, #SB_POS+8]         ; z_origin
    ldp w6, w7, [x2, #SB_SIZE]
    ldr w8, [x2, #SB_SIZE+8]
    str w4, [x1, #4]
    str w7, [x1, #16]
    ldp w9, w10, [x2, #SB_MIRROR]
    cmp w9, #1
    cneg w8, w8, eq                 ; z_diff
    cmp w9, #2
    cneg w6, w6, eq                 ; x_diff
    lsr w11, w6, #31                ; 1: below 0
    lsr w12, w8, #31
    cmp w10, #1
    b.eq 5f
    cmp w10, #2
    b.eq 6f
    b.hi 7f
    add w3, w3, w11
    add w5, w5, w12
    add w13, w3, w6
    add w14, w5, w8
    b 8f
5:  eor w12, w12, #1
    add w3, w3, w12
    add w5, w5, w11
    sub w13, w3, w8
    add w14, w5, w6
    b 8f
6:  eor w11, w11, #1
    eor w12, w12, #1
    add w3, w3, w11
    add w5, w5, w12
    sub w13, w3, w6
    sub w14, w5, w8
    b 8f
7:  eor w11, w11, #1
    add w3, w3, w12
    add w5, w5, w11
    add w13, w3, w8
    sub w14, w5, w6
8:  cmp w3, w13
    csel w9, w3, w13, lt
    csel w10, w13, w3, lt
    sub w10, w10, w9
    str w9, [x1]
    str w10, [x1, #12]
    cmp w5, w14
    csel w9, w5, w14, lt
    csel w10, w14, w5, lt
    sub w10, w10, w9
    str w9, [x1, #8]
    str w10, [x1, #20]
    cmp w10, #1                     ; a side below 1 draws nothing (R gizmos.rs bounding_box)
    b.lt 81f
    cmp w7, #1
    b.lt 81f
    ldr w10, [x1, #12]
    cmp w10, #1
    b.ge 9f
81: mov w0, #0
9:  ret

; ================================================================ jigsaw blocks (J)
; Their data stays in BE_RAW: only the screen asks for it. GENERATE is _sg_place_jigsaw of sgplace.s, called by opui.s

.section __DATA,__const
.p2align 3
jb_new: .quad jb_empty, jb_empty, jb_empty, jb_air
    .long 0, 0, 0, 0
.section __TEXT,__cstring,cstring_literals
jb_empty: .asciz "minecraft:empty"
jb_air: .asciz "minecraft:air"
.text
.p2align 2

; jb_write(NW*, x1 const JB*): J save
jb_write:
    ENTER
    mov x19, x0
    mov x20, x1
.macro JBTEXT key, at
    mov x0, x19
    CSTR x1, "\key"
    ldr x2, [x20, #\at]
    bl _nbtw_string
.endm
    JBTEXT name, JB_NAME
    JBTEXT target, JB_TARGET
    JBTEXT pool, JB_POOL
    JBTEXT final_state, JB_FINAL
    ADR x0, jb_joints
    ldr w1, [x20, #JB_JOINT]
    bl sb_nth
    mov x2, x0
    mov x0, x19
    CSTR x1, "joint"
    bl _nbtw_string
    SBINT placement_priority, JB_PLACE
    SBINT selection_priority, JB_SELECT
    LEAVE

; jb_at(x23 P) -> x0 BE* of the jigsaw block there or 0. x28 _bx
jb_at:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    UNP x23
    ldr x0, [x28, #BX_LVL]
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, jb_type
    ldr w10, [x10]
    cmp w9, w10
    csel x0, x0, xzr, eq
1:  ldp x29, x30, [sp], #16
    ret

; _sbk_jview(LVL*, w1 x, w2 y, w3 z, x4 JB *out) -> w0 1: the jigsaw block there. The texts stay until the next call. 0 none
FN _sbk_jview
    BXENTER
    PK x23, w1, w2, w3
    mov x24, x4
    bl jb_at
    cbz x0, 9f
    mov x22, x0
    GET x23
    CSTR x1, "orientation"
    bl _st_get_str
    mov w25, #0
    cbz x0, 1f
    ldrb w9, [x0]                   ; down_*, up_*, or a side
    mov w10, #'d'
    cmp w9, #'u'
    ccmp w9, w10, #4, ne
    cset w25, eq
1:  str w25, [x24, #JB_VERT]
    ADR x26, jb_text
.irp id, name, target, pool
    mov x0, x22
    CSTR x1, "\id"
    mov x2, x26
    bl jb_ident
    .ifc \id, name
    str x26, [x24, #JB_NAME]
    .endif
    .ifc \id, target
    str x26, [x24, #JB_TARGET]
    .endif
    .ifc \id, pool
    str x26, [x24, #JB_POOL]
    .endif
    add x26, x26, #NAMEMAX
.endr
    str x26, [x24, #JB_FINAL]
    mov x0, x22
    CSTR x1, "final_state"
    bl sb_dup
    mov x27, x0
    ADR x9, jb_air
    cmp x0, #0
    csel x1, x0, x9, ne
    mov x0, x26
    mov x2, #1024
    bl _strlcpy
    mov x0, x27
    bl _rt_free
    ; a new one is rollable; data without a joint takes the one of its facing
    ldr x9, [x22, #BE_RAW]
    cmp x9, #0
    csinc w3, wzr, wzr, eq
    bic w3, w3, w25
    mov x0, x22
    CSTR x1, "joint"
    ADR x2, jb_joints
    bl sb_enum
    str w0, [x24, #JB_JOINT]
    mov x0, x22
    CSTR x1, "placement_priority"
    mov x2, #0
    bl sb_num
    str w0, [x24, #JB_PLACE]
    mov x0, x22
    CSTR x1, "selection_priority"
    mov x2, #0
    bl sb_num
    str w0, [x24, #JB_SELECT]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; jb_ident(x0 BE*, x1 key, x2 out[NAMEMAX]): that identifier, or minecraft:empty
jb_ident:
    ENTER
    mov x20, x2
    bl sb_dup
    mov x21, x0
    cbz x0, 1f
    mov x1, x20
    bl sb_ident
    mov w22, w0
    mov x0, x21
    bl _rt_free
    cbnz w22, 9f
1:  mov x0, x20
    ADR x1, jb_empty
    mov x2, #NAMEMAX
    bl _strlcpy
9:  LEAVE

; _sbk_jedit(LVL*, w1 x, w2 y, w3 z, x4 const JB*) -> w0 1: Done in the screen (handleSetJigsawBlock). JB_VERT is not read. 0 the
; player may not, no jigsaw block is there, or name, target or pool is no identifier: then nothing changes
FN _sbk_jedit
    BXENTER JB_SIZE+3*NAMEMAX
    PK x23, w1, w2, w3
    mov x24, x4
    bl sb_may
    cbz w0, 9f
    ldr w9, [x24, #JB_JOINT]
    cmp w9, #1
    b.hi 9f
    bl jb_at
    cbz x0, 9f
    mov x22, x0
    ldp q0, q1, [x24]
    ldr q2, [x24, #32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
.irp i, 0, 1, 2
    ldr x0, [x24, #8*\i]
    cbz x0, 9f
    add x1, sp, #JB_SIZE
    add x1, x1, #\i*NAMEMAX
    str x1, [sp, #8*\i]
    bl sb_ident
    cbz w0, 9f
.endr
    ldr x9, [sp, #JB_FINAL]
    CSTR x10, ""
    cmp x9, #0
    csel x9, x9, x10, ne
    str x9, [sp, #JB_FINAL]
    mov x0, x22
    ADR x1, jb_keys
    ADR x2, jb_write
    mov x3, sp
    bl _bg_rawput
    mov x0, x22
    bl _lvl_be_changed
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; ================================================================ test blocks (horizon-client-render/src/test_block.rs = T,
; administration/test_blocks.rs = S). Their data stays in BE_RAW. Without the game test runner nothing starts a block in start
; mode, and nobody asks whether another one was triggered

; TV: a test block for its screen
.set TV_MSG, 0                      ; cstr
.set TV_MODE, 8                     ; u32 0 start, 1 log, 2 fail, 3 accept
.set TV_ON, 12                      ; u32 powered; _tb_edit does not read it
.set TV_SIZE, 16
.set TBM_LOG, 1
.set TBM_FAIL, 2

.section __TEXT,__const
tb_modes: .asciz "start"
    .asciz "log"
    .asciz "fail"
    .asciz "accept"
    .byte 0
tb_keys: .asciz "mode"
    .asciz "message"
    .asciz "powered"
    .byte 0
.section __TEXT,__cstring,cstring_literals
tb_nomsg: .asciz ""
.zerofill __DATA,__bss,tb_type,4,2
.zerofill __DATA,__bss,tb_text,8,3  ; malloc'd: the message of the last tb_read, or 0
.text
.p2align 2

; tb_write(NW*, x1 const TV*): T save
tb_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, tb_modes
    ldr w1, [x20, #TV_MODE]
    bl sb_nth
    mov x2, x0
    mov x0, x19
    CSTR x1, "mode"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "message"
    ldr x2, [x20, #TV_MSG]
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "powered"
    ldr w2, [x20, #TV_ON]
    bl _nbtw_byte
    LEAVE

; tb_put(x0 BE*, x1 const TV*)
tb_put:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x3, x1
    ADR x1, tb_keys
    ADR x2, tb_write
    bl _bg_rawput
    ldr x0, [sp, #16]
    bl _lvl_be_changed
    ldp x29, x30, [sp], #32
    ret

; tb_read(x0 const BE*, x1 TV *out): T load: without a mode it fails. The message stays until the next one
tb_read:
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "mode"
    ADR x2, tb_modes
    mov w3, #TBM_FAIL
    bl sb_enum
    str w0, [x20, #TV_MODE]
    mov x0, x19
    CSTR x1, "powered"
    mov x2, #0
    bl sb_num
    cmp w0, #0
    cset w0, ne
    str w0, [x20, #TV_ON]
    mov x0, x19
    CSTR x1, "message"
    bl sb_dup
    ADR x9, tb_nomsg
    cmp x0, #0
    csel x9, x0, x9, ne
    str x9, [x20, #TV_MSG]
    ADR x10, tb_text
    ldr x9, [x10]
    str x0, [x10]
    mov x0, x9
    bl _rt_free
    LEAVE

; tb_save(BE*): from _sbk_be_save. What its data lacks gets written: it fails until somebody gives it a mode (T load)
tb_save:
    ENTER NV_SIZE
    mov x19, x0
    ADR x20, tb_keys
1:  ldrb w9, [x20]
    cbz w9, 9f
    mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _bg_rawget
    cbz w0, 2f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
2:  mov x0, x19
    mov x1, sp
    bl tb_read
    mov x0, x19
    ADR x1, tb_keys
    ADR x2, tb_write
    mov x3, sp
    bl _bg_rawput
9:  LEAVE

; tb_at(LVL*, x1 P) -> x0 BE* of the test block there or 0
tb_at:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x9, x1
    UNP x9
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, tb_type
    ldr w10, [x10]
    cmp w9, w10
    csel x0, x0, xzr, eq
1:  ldp x29, x30, [sp], #16
    ret

; _tb_view(LVL*, w1 x, w2 y, w3 z, x4 TV *out) -> w0 1, 0 no test block is there. The message is never 0 and stays until the next call
FN _tb_view
    ENTER
    mov x19, x4
    PK x9, w1, w2, w3
    mov x1, x9
    bl tb_at
    cbz x0, 9f
    mov x1, x19
    bl tb_read
    mov w0, #1
9:  LEAVE

; _tb_edit(LVL*, w1 x, w2 y, w3 z, x4 const TV*) -> w0 1: Done in the screen (S apply_set_test_block). 0 the player may not, or no
; test block is there: then nothing changes. A mode that does not exist is start (T by_id)
FN _tb_edit
    BXENTER TV_SIZE
    mov x19, x0
    PK x23, w1, w2, w3
    mov x24, x4
    bl sb_may
    cbz w0, 9f
    mov x0, x19
    mov x1, x23
    bl tb_at
    cbz x0, 9f
    mov x22, x0
    CSTR x1, "powered"
    mov x2, #0
    bl sb_num
    cmp w0, #0
    cset w9, ne
    ldr w10, [x24, #TV_MODE]
    cmp w10, #3
    csel w10, w10, wzr, ls
    stp w10, w9, [sp, #TV_MODE]
    ldr x9, [x24, #TV_MSG]
    ADR x10, tb_nomsg
    cmp x9, #0
    csel x9, x9, x10, ne
    str x9, [sp, #TV_MSG]
    mov x0, x22
    mov x1, sp
    bl tb_put
    ; the state shows the mode too. The entity stays, only a property changes
    GET x23
    mov w20, w0
    ADR x0, tb_modes
    ldr w1, [sp, #TV_MODE]
    bl sb_nth
    mov x2, x0
    mov w0, w20
    CSTR x1, "mode"
    bl _st_with
    cmp w0, w20
    b.eq 1f
    mov w4, w0
    UNP x23
    mov x0, x19
    mov w5, #UPD_CLIENTS
    bl _lvl_set
1:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; tb_placed(LVL*, x1 P): placed by hand it has the mode of its state (S test_block_placed), whatever its data said
tb_placed:
    BXENTER TV_SIZE
    mov x23, x1
    bl tb_at
    cbz x0, 9f
    mov x22, x0
    mov x1, sp
    bl tb_read
    GET x23
    CSTR x1, "mode"
    bl _st_get_str
    cbz x0, 9f
    ADR x1, tb_modes
    mov w2, #TBM_FAIL
    bl sb_find
    str w0, [sp, #TV_MODE]
    mov x0, x22
    mov x1, sp
    bl tb_put
9:  LEAVE

; _tb_changed(LVL*, x1 P): NF_TEST, a neighbour changed: a signal that comes powers it and triggers it, unless it is one that starts
; (T neighbor_changed). Triggered, a log block says its message
FN _tb_changed
    BXENTER TV_SIZE
    mov x23, x1
    bl tb_at
    cbz x0, 9f
    mov x22, x0
    mov x1, sp
    bl tb_read
    ldr w9, [sp, #TV_MODE]
    cbz w9, 9f
    mov x0, x23
    bl _bx_hassig
    cmp w0, #0
    cset w20, ne
    ldr w9, [sp, #TV_ON]
    cmp w9, w20
    b.eq 9f
    str w20, [sp, #TV_ON]
    mov x0, x22
    mov x1, sp
    bl tb_put
    cbz w20, 9f
    ldr w9, [sp, #TV_MODE]
    cmp w9, #TBM_LOG
    b.ne 9f
    ldr x9, [sp, #TV_MSG]           ; not when it is blank (S apply_test_block_effects)
1:  ldrb w10, [x9], #1
    cbz w10, 9f
    cmp w10, #' '
    b.ls 1b
    UNP x23
    ldr x9, [sp, #TV_MSG]
    sub sp, sp, #32
    stp x1, x2, [sp]
    stp x3, x9, [sp, #16]
    ADR x0, sb_msg
    mov x1, #1024
    CSTR x2, "Test log (at %d, %d, %d): %s\n"
    bl _snprintf
    add sp, sp, #32
    ADR x0, sb_msg
    bl _rt_log
9:  LEAVE

; _tb_reset(LVL*, x1 P, w2 state): NF_TEST_TICK, its scheduled tick: one that starts has no power any more (T reset)
FN _tb_reset
    BXENTER TV_SIZE
    mov x23, x1
    BLKOF w24, w2
    bl tb_at
    cbz x0, 9f
    mov x22, x0
    mov x1, sp
    bl tb_read
    ldr w9, [sp, #TV_MODE]
    cbnz w9, 9f
    str wzr, [sp, #TV_ON]
    mov x0, x22
    mov x1, sp
    bl tb_put
    mov x0, x23
    mov w1, w24
    bl _bx_upd
9:  LEAVE

; _tb_signal(LVL*, x1 P, w2 state) -> w0 15 from a powered block whose state is start, else 0 (S own_signal). Changes nothing in _bx
FN _tb_signal
    ENTER
    mov x19, x0
    mov x20, x1
    mov w0, w2
    CSTR x1, "mode"
    bl _st_get_str
    cbz x0, 9f
    CSTR x1, "start"
    bl _strcmp
    cbnz w0, 8f
    mov x0, x19
    mov x1, x20
    bl tb_at
    cbz x0, 9f
    CSTR x1, "powered"
    mov x2, #0
    bl sb_num
    cmp w0, #0
    mov w9, #15
    csel w0, w9, wzr, ne
    LEAVE
8:  mov w0, #0
9:  LEAVE

; sb_may() -> w0 1: the player is an operator in creative mode (canUseGameMasterBlocks). Leaf
sb_may:
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    ADR x10, _save_ws
    ldr w10, [x10, #WS_COMMANDS]
    cmp w9, #GM_CREATIVE
    ccmp w10, #0, #4, eq
    cset w0, ne
    ret
1:  mov w0, #0
    ret

; a program without creaking.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _creak_be_free
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov w0, #0
    ret
.endr
.text
