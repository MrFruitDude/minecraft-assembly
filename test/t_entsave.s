; Tests of src/entsave.s on the real entity.s, item.s and pack.s:
;   tools/t.sh entsave entity item pack rng nbt json jmath ../test/stub_level
; and with the real hostile mobs and everything they pull in:
;   R=-Wa,-defsym; ASFLAGS="$R,HOSTILE=1 $R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_PROJ=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1" \
;   tools/t.sh entsave hostile entity aicore path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath ../test/stub_level ../test/stub_hostile
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Tag names, types and defaults are those of Horizon's entity_nbt.rs (Base::tag, mob_to_nbt, item_entity_*,
; arrow_*), written down here by hand. Files go to build/t_entsave/world.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/save_path.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"

.set NW_LEN, 8
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_SIZE, 48
.set T_BYTE, 1
.set T_SHORT, 2
.set T_INT, 3
.set T_LONG, 4
.set T_FLOAT, 5
.set T_DOUBLE, 6
.set T_STRING, 8
.set T_LIST, 9
.set T_COMPOUND, 10
.set T_INTS, 11
.set PJ, EN_EXTRA

.data
.p2align 3
Llvl:                               ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
Lzombie: .long 0
Litem: .long 0
Larrow: .long 0
Lnfound: .long 0
Lwanted: .quad 0
Lcomp: .quad 0, 0
.zerofill __DATA,__bss,Lsnap,E_STRIDE*64,4
.zerofill __DATA,__bss,Lbuf,65536,4
.zerofill __DATA,__bss,Ltagw,32,3
.zerofill __DATA,__bss,Lnfreed,8,3          ; sum of the converted names given back
.section __TEXT,__const
.p2align 2
Lthree: .long 1, 2, 3
.text
.p2align 2
.zerofill __DATA,__bss,Lrec,NV_SIZE,3       ; root of the record read last
.zerofill __DATA,__bss,Lrecbytes,16,3

.macro FOLDER r
    CSTR \r, "build/t_entsave/world"
.endm
.macro PUTN kind, name, v                    ; on the writer at x19
    mov x2, #\v
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_\kind
.endm
.macro PUTS name, v
    mov x0, x19
    CSTR x1, "\name"
    CSTR x2, "\v"
    bl _nbtw_string
.endm
.macro OPEN name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro CLOSE
    mov x0, x19
    bl _nbtw_end
.endm
.macro LIST name, type, n
    mov x0, x19
    CSTR x1, "\name"
    mov w2, #\type
    mov w3, #\n
    bl _nbtw_list
.endm
.macro DBL name, bits
    MOV64 x9, \bits
    fmov d0, x9
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_double
.endm
.macro DBLE bits                            ; as a list element
    MOV64 x9, \bits
    fmov d0, x9
    mov x0, x19
    mov x1, #0
    bl _nbtw_double
.endm

.ifndef HOSTILE
; entity.s takes its address; nothing moves in these tests, so a call is a mistake
FN _phys_collide
    brk #1
.endif

FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP entsave: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    CKCALL _entsave_init
    cmp w0, #0
    cset w0, eq
    CHECK "init", #0
.macro TYPE name, at
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, \at
    str w0, [x9]
.endm
    TYPE zombie, Lzombie
    TYPE item, Litem
    TYPE arrow, Larrow
.irp f, "r.0.0", "r.-1.-1", "r.1.-3", "r.2.2"
    CSTR x0, "build/t_entsave/world/entities/\f\().mca"
    bl _unlink
.endr
    bl Lopen
.ifdef HOSTILE
    bl _jm_init
.ifdef REAL_AI
    bl _ai_init
.endif
    bl _hostile_init
    CSTR x0, "zombie husk drowned skeleton creeper"
    GOT x1, _hostile_nbt_read
    GOT x2, _hostile_nbt_write
    mov w3, #1
    CKCALL _entsave_register_named
    cmp w0, #5
    cset w0, eq
    CHECK "five hostile names", #0
.endif
    bl Lt_round
    bl Lt_tags
    CSTR x0, "build/t_entsave/world/entities/r.-1.-1.mca" ; kept for a look with another reader
    add x1, sp, #0
    bl _rt_read_file
    mov x19, x0
    mov x1, x0
    ldr x2, [sp]
    CSTR x0, "build/t_entsave/detail.mca"
    bl _rt_write_file
    mov x0, x19
    bl _free
    bl Lt_more
.ifdef HOSTILE
    bl Lt_spawned
.endif
    bl Lt_moved
    bl Lt_guest
    bl Lt_vanilla
    bl Lt_falling
    bl Lt_empty
    bl Lt_named
    bl Lt_dying
    bl Lt_damaged
    bl Lt_unloaded
    bl Lt_own
    bl Lt_many
    bl Lt_time
    bl Lt_shots
    CSTR x0, "entsave"
    bl _t_done
    LEAVE

Lopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    FOLDER x1
    ADR x9, Lsp_root
    str x1, [x9]
    ADR x0, Llvl
    CKCALL _entsave_open
    cmp w0, #0
    cset w0, eq
    CHECK "folder", #0
    ldp x29, x30, [sp], #16
    ret
; Lreopen: like leaving the world and coming back: nothing is left in memory
Lreopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Llvl
    bl _ent_clear
    CKCALL _entsave_reset
    cmp w0, #0
    cset w0, eq
    CHECK "reset wrote all", #0
    bl Lopen
    ldp x29, x30, [sp], #16
    ret

; Lcount() -> x0 entities in the level
Lcount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lnfound
    str wzr, [x9]
    ADR x0, Llvl
    adr x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, Lnfound
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
1:  ADR x9, Lnfound
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
; Lfind(x0 first half of the UUID) -> EN* or 0
Lfind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lwanted
    str x0, [x9]
    ADR x0, Llvl
    adr x1, 1f
    ADR x2, Lbuf
    str xzr, [x2]
    bl _ent_each
    ADR x2, Lbuf
    ldr x0, [x2]
    ldp x29, x30, [sp], #16
    ret
1:  ADR x9, Lwanted
    ldr x9, [x9]
    ldr x10, [x0, #EN_UUID]
    cmp x9, x10
    b.ne 2f
    ADR x9, Lbuf
    str x0, [x9]
2:  ret

; ---------------------------------------------------------------- a saved zombie, item and arrow come back equal

; Lsame(x0 snapshot, x1 EN*, x2 table of {u32 offset, u32 bytes}, ends with 0, 0) -> offset of the first
; difference or -1
Lsame:
    ldp w9, w10, [x2], #8
    cbz w10, 3f
1:  ldrb w11, [x0, x9]
    ldrb w12, [x1, x9]
    cmp w11, w12
    b.ne 2f
    add w9, w9, #1
    subs w10, w10, #1
    b.ne 1b
    b Lsame
2:  mov w0, w9
    ret
3:  mov w0, #-1
    ret
.section __TEXT,__const
.p2align 2
Lf_all:
    .long EN_TYPE, 8, EN_UUID, 40, EN_VEL, 32, EN_FALL, 24, EN_MAXHP, 12, EN_DEATHTIME, 4, EN_PICKUP, 4
    .long E_PF, 4, E_FROZEN, 4, 0, 0
Lf_item:
    .long EN_DATA0, 8, EN_EXTRA, 32, EN_STACK, 16, 0, 0
Lf_orb:
    .long EN_DATA0, 12, 0, 0
Lf_fall:
    .long EN_AGE, 4, EN_DATA0, 16, 0, 0
Lf_tnt:
    .long EN_DATA0, 4, 0, 0
Lf_arrow:
    .long EN_STACK, 16, EN_DATA0, 40, PJ, 8, PJ+12, 36, 0, 0
Lf_zombie:
    .long EN_EQUIP, 16, EN_EQUIP+32, 16, EN_EQUIP+64, 16, EN_EQUIP+96, 16, EN_EQUIP+128, 16, EN_EQUIP+160, 16
    .long E_NEFF, 4, E_EFF, 128
.ifdef HOSTILE
    .long EN_DATA0, 4, EN_DATA0+8, 4, EN_DATA0+20, 4
.endif
    .long 0, 0
Lf_spawned:                         ; what finalizeSpawn rolls: flags, attributes, gear
    .long EN_TYPE, 8, EN_UUID, 40, EN_FLAGS, 4, EN_HEALTH, 8, EN_DATA0+8, 4, EN_EXTRA, 28, E_KBRES, 4
    .long EN_EQUIP, 16, EN_EQUIP+32, 16, EN_EQUIP+64, 16, EN_EQUIP+96, 16, EN_EQUIP+128, 16, EN_EQUIP+160, 16
    .long 0, 0
.text

; Lkeep_copy(x0 EN*, w1 slot)
Lkeep_copy:
    ADR x9, Lsnap
    mov w10, #E_STRIDE
    umaddl x9, w1, w10, x9
    mov x1, x0
    mov x0, x9
    mov x2, #E_STRIDE
    b _memcpy

Lt_round:
    ENTER 64
    ; the zombie: at (-5.25, 10.5, -17.75), in chunk (-1, -2)
    ADR x0, Llvl
    ADR x9, Lzombie
    ldr w1, [x9]
    fmov d0, #-5.25
    fmov d1, #10.5
    MOV64 x9, 0xc031c00000000000    ; -17.75
    fmov d2, x9
    bl _ent_spawn
    mov x19, x0
    bl Lfill
    fmov s0, #13.5
    fmov s1, #26.0
    fmov s2, #3.5
    stp s0, s1, [x19, #EN_HEALTH]
    str s2, [x19, #EN_ABSORB]
    mov w9, #7
    str w9, [x19, #EN_HURTTIME]
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, EF2_PERSIST|EF2_GLOWING|EF2_NOGRAV|EF2_GROUND
    orr w9, w9, w10
    str w9, [x19, #EN_FLAGS]
    ldr w9, [x19, #E_PF]
    MOV32 w10, PF_INVULN|PF_NOAI|PF_SILENT
    orr w9, w9, w10
    str w9, [x19, #E_PF]
    mov w9, #77
    str w9, [x19, #E_FROZEN]
.ifdef HOSTILE
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov w9, #101                    ; turns into a drowned in 100 ticks (docs/PARITY-hostile.md)
    str w9, [x19, #EN_DATA0]
    mov w9, #4+8+16                 ; left handed, breaks doors, picks up loot
    str w9, [x19, #EN_DATA0+8]
    mov w9, #201                    ; and freezes in 200
    str w9, [x19, #EN_DATA0+20]
.endif
    CSTR x0, "minecraft:speed"
    bl _eff_find
    mov w1, w0
    mov x0, x19
    mov w2, #2
    mov w3, #600
    mov w4, #7
    bl _ent_add_effect
    CSTR x0, "minecraft:poison"
    bl _eff_find
    mov w1, w0
    mov x0, x19
    mov w2, #0
    mov w3, #-1
    mov w4, #0
    bl _ent_add_effect
    CSTR x0, "minecraft:iron_sword"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP
    mov w2, #1
    bl _item_set
    mov w9, #41
    str w9, [x19, #EN_EQUIP+SK_DAMAGE]
    CSTR x0, "minecraft:leather_helmet"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP+160
    mov w2, #1
    bl _item_set
    mov x0, x19
    mov w1, #0
    bl Lkeep_copy

    ; the item: three named diamonds
    ADR x0, Llvl
    ADR x9, Litem
    ldr w1, [x9]
    fmov d0, #-1.0
    fmov d1, #-3.0
    fmov d2, #-31.0
    bl _ent_spawn
    mov x20, x0
    mov x19, x0
    bl Lfill
    CSTR x0, "minecraft:diamond"
    bl _item_find
    mov w1, w0
    add x0, x20, #EN_STACK
    mov w2, #3
    bl _item_set
    add x19, sp, #0
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    PUTS "minecraft:custom_name", "Shiny"
    CLOSE
    ldp x1, x2, [x19]
    add x0, sp, #0
    sub sp, sp, #48
    mov x0, sp
    bl _nbtr_root
    add x0, x20, #EN_STACK
    mov x1, sp
    bl _item_comp_set
    add sp, sp, #48
    mov x0, sp
    bl _nbtw_free
    mov w9, #1234                   ; as itement.s keeps it: age, who threw it, the only one who may take it
    mov w10, #3
    add x11, x20, #EN_DATA0
    stp w9, w10, [x11]
    MOV64 x9, 0x8000000112345678
    MOV64 x10, 0x00000000ffffffff
    add x11, x20, #EN_EXTRA
    stp x9, x10, [x11]
    stp x10, x9, [x11, #16]
    mov w9, #-9
    str w9, [x20, #EN_PICKUP]
    fmov s0, #3.0
    str s0, [x20, #EN_HEALTH]
    mov x0, x20
    mov w1, #1
    bl Lkeep_copy
    ldr x9, [x20, #EN_STACK+SK_COMP]    ; the block goes when the level is cleared
    ldr w10, [x9, #CM_LEN]
    ldr x9, [x9, #CM_HASH]
    ADR x11, Lcomp
    stp x9, x10, [x11]

    ; the arrow, stuck in a log that lies along x; the zombie shot it
    ADR x0, Llvl
    ADR x9, Larrow
    ldr w1, [x9]
    fmov d0, #-16.0
    fmov d1, #2.5
    MOV64 x9, 0xc030800000000000    ; -16.5
    fmov d2, x9
    bl _ent_spawn
    mov x19, x0
    bl Lfill
    ADR x9, Lsnap
    ldr w9, [x9, #EN_ID]
    str w9, [x19, #EN_OWNER]
    CSTR x0, "minecraft:tipped_arrow"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_STACK
    mov w2, #1
    bl _item_set
    mov w9, #1+2+4+16               ; in the ground, left its owner, critical, first tick over
    str w9, [x19, #PJ]
    mov w9, #5
    str w9, [x19, #PJ+4]            ; shake
    mov w9, #321
    str w9, [x19, #PJ+12]           ; life
    fmov d0, #3.75
    str d0, [x19, #PJ+16]           ; damage
    mov w9, #4
    mov w10, #2
    add x11, x19, #PJ+32
    stp w9, w10, [x11]      ; piercing, punch
    CSTR x0, "minecraft:oak_log[axis=x]"
    bl _st_find
    str w0, [x19, #PJ+44]
    mov w9, #1
    str w9, [x19, #EN_PICKUP]
    mov w9, #3                      ; the effect of a stray's arrow
    mov w10, #0
    add x11, x19, #EN_DATA0
    stp w9, w10, [x11]
    mov w9, #600
    mov w10, #6
    stp w9, w10, [x11, #8]
    mov x0, x19
    mov w1, #2
    bl Lkeep_copy

    ADR x0, Llvl
    CKCALL _entsave_save_all
    cmp w0, #0
    cset w0, eq
    CHECK "save_all", #0
    CKCALL _entsave_flush
    cmp w0, #0
    cset w0, eq
    CHECK "flush", #0
    bl Lreopen
    bl Lcount
    cmp w0, #0
    cset w0, eq
    CHECK "the level is empty", #0
    ADR x0, Llvl
    mov w1, #-1
    mov w2, #-2
    CKCALL _entsave_load
    cmp w0, #3
    cset w0, eq
    CHECK "three come back", #0
    ADR x0, Llvl
    mov w1, #-1
    mov w2, #-2
    CKCALL _entsave_load
    cmp w0, #0
    cset w0, eq
    CHECK "a second load gives nothing", #0
    mov w22, #0
1:  ADR x9, Lsnap
    mov w10, #E_STRIDE
    umaddl x20, w22, w10, x9
    ldr x0, [x20, #EN_UUID]
    bl Lfind
    mov x21, x0
    cmp x0, #0
    cset w0, ne
    CHECK "found by UUID", x22
    cbz x21, 2f
    mov x0, x20
    mov x1, x21
    ADR x2, Lf_all
    bl Lsame
    mov w23, w0
    cmn w0, #1
    cset w0, eq
    CHECK "common fields (the offset that differs)", x23
    ADR x2, Lf_zombie
    ADR x9, Lf_item
    cmp w22, #1
    csel x2, x9, x2, eq
    ADR x9, Lf_arrow
    csel x2, x9, x2, hi
    mov x0, x20
    mov x1, x21
    bl Lsame
    mov w23, w0
    cmn w0, #1
    cset w0, eq
    CHECK "fields of the kind (the offset that differs)", x23
    ldr s0, [x20, #EN_HEALTH]
    ldr s1, [x21, #EN_HEALTH]
    fcmp s0, s1
    cset w0, eq
    cmp w22, #2                     ; an arrow has none
    csinc w0, w0, wzr, ne
    CHECK "health", x22
2:  add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    ; the name of the diamonds, and who shot the arrow
    ADR x20, Lsnap
    ldr x0, [x20, #E_STRIDE+EN_UUID]
    bl Lfind
    ldr x9, [x0, #EN_STACK+SK_COMP]
    mov x0, #0
    cbz x9, 3f
    ldr w10, [x9, #CM_LEN]
    ldr x9, [x9, #CM_HASH]
    ADR x11, Lcomp
    ldp x12, x13, [x11]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    cset w0, eq
3:  CHECK "components", #0
    ldr x0, [x20, #EN_UUID]
    bl Lfind
    ldr w21, [x0, #EN_ID]
    mov x10, #E_STRIDE*2+EN_UUID
    ldr x0, [x20, x10]
    bl Lfind
    ldr w9, [x0, #EN_OWNER]
    cmp w9, w21
    cset w0, eq
    CHECK "the arrow knows its shooter", #0
    LEAVE

; Lfill(x19 EN*): values of its own in what every entity has
Lfill:
    fmov d0, #0.125
    fmov d1, #-0.75
    fmov d2, #2.5
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    fmov s0, #-31.0
    fmov s1, #12.5
    stp s0, s1, [x19, #EN_YAW]
    fmov d0, #1.75
    str d0, [x19, #EN_FALL]
    mov w9, #-20
    mov w10, #250
    stp w9, w10, [x19, #EN_FIRE]
    ret

; ---------------------------------------------------------------- the bytes of a record

; Lrecord(x0 file, w1 slot) -> w0 bytes of NBT or 0; Lrec is its root. Follows the region format from
; scratch: big-endian (first sector << 8 | sectors), then length, compression, data.
Lrecord:
    ENTER 16
    mov w20, w1
    ADR x21, Lrecbytes
    ldr x9, [x21]
    str x0, [sp, #8]
    mov x0, x9
    bl _free
    str xzr, [x21]
    ldr x0, [sp, #8]
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x19, x0
    ldr w9, [x19, w20, uxtw #2]
    rev w9, w9
    mov w22, #0
    cbz w9, 8f
    lsr w10, w9, #8
    and w23, w9, #255
    lsl x10, x10, #12
    ldr x11, [sp]
    add x12, x10, x23, lsl #12
    cmp x12, x11
    b.hi 8f
    add x10, x19, x10
    ldr w1, [x10]
    rev w1, w1
    sub w1, w1, #1
    ldrb w9, [x10, #4]
    cmp w9, #2
    cset w0, eq
    stp x10, x1, [sp, #-16]!
    CHECK "zlib record", #0
    ldp x10, x1, [sp], #16
    add x0, x10, #5
    mov x2, sp
    mov x3, #1<<24
    bl _nbt_inflate
    str x0, [x21]
    cbz x0, 8f
    mov x1, x0
    ldr x2, [sp]
    mov w22, w2
    ADR x0, Lrec
    bl _nbtr_root
    cmp w0, #0
    csel w22, w22, wzr, ne
8:  mov x0, x19
    bl _free
    mov w0, w22
9:  LEAVE

; Lentity(x0 NV *out, x1 id) -> w0 1: the first compound of the record with that id
Lentity:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x0, sp
    ADR x1, Lrec
    CSTR x2, "Entities"
    bl _nbtr_get
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    mov x1, x19
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #80
    mov x1, x19
    CSTR x2, "id"
    bl _nbtr_get
    add x0, sp, #80
    mov x1, x20
    bl _nbtr_is
    cbz w0, 1b
9:  LEAVE

.section __TEXT,__const
Ltags_all:
.macro TAGROW type, name
    .byte \type
    .asciz "\name"
.endm
    TAGROW T_STRING, "id"
    TAGROW T_INTS, "UUID"
    TAGROW T_LIST, "Pos"
    TAGROW T_LIST, "Motion"
    TAGROW T_LIST, "Rotation"
    TAGROW T_BYTE, "OnGround"
    TAGROW T_DOUBLE, "fall_distance"
    TAGROW T_SHORT, "Fire"
    TAGROW T_SHORT, "Air"
    TAGROW T_BYTE, "Invulnerable"
    TAGROW T_INT, "PortalCooldown"
    .byte 0
Ltags_mob:
    TAGROW T_FLOAT, "Health"
    TAGROW T_SHORT, "HurtTime"
    TAGROW T_SHORT, "DeathTime"
    TAGROW T_FLOAT, "AbsorptionAmount"
    TAGROW T_BYTE, "CanPickUpLoot"
    TAGROW T_BYTE, "PersistenceRequired"
    TAGROW T_BYTE, "LeftHanded"
    TAGROW T_BYTE, "FallFlying"
    TAGROW T_COMPOUND, "Brain"
    TAGROW T_INT, "current_impulse_context_reset_grace_time"
    TAGROW T_INT, "TicksFrozen"
    TAGROW T_BYTE, "NoAI"
    TAGROW T_BYTE, "Silent"
    TAGROW T_BYTE, "Glowing"
    TAGROW T_BYTE, "NoGravity"
    TAGROW T_LIST, "active_effects"
    TAGROW T_COMPOUND, "equipment"
    TAGROW T_LIST, "attributes"
.ifdef HOSTILE
    TAGROW T_BYTE, "IsBaby"
    TAGROW T_BYTE, "CanBreakDoors"
    TAGROW T_INT, "DrownedConversionTime"
    TAGROW T_INT, "InWaterTime"
    TAGROW T_INT, "FrostbiteConversionTime"
    TAGROW T_INT, "FreezingTime"
.endif
    .byte 0
Ltags_item:
    TAGROW T_COMPOUND, "Item"
    TAGROW T_SHORT, "Health"
    TAGROW T_SHORT, "Age"
    TAGROW T_SHORT, "PickupDelay"
    TAGROW T_INTS, "Thrower"
    TAGROW T_INTS, "Owner"
    .byte 0
Ltags_arrow:
    TAGROW T_SHORT, "life"
    TAGROW T_BYTE, "shake"
    TAGROW T_BYTE, "inGround"
    TAGROW T_BYTE, "pickup"
    TAGROW T_DOUBLE, "damage"
    TAGROW T_BYTE, "crit"
    TAGROW T_BYTE, "PierceLevel"
    TAGROW T_BYTE, "HasBeenShot"
    TAGROW T_BYTE, "LeftOwner"
    TAGROW T_COMPOUND, "item"
    TAGROW T_STRING, "SoundEvent"
    TAGROW T_COMPOUND, "inBlockState"
    TAGROW T_INTS, "Owner"
    .byte 0
.text
.p2align 2
; Ltypes(x0 const NV*, x1 rows): every row's tag is there once and of that type
Ltypes:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldrb w22, [x20], #1
    cbz w22, 9f
    add x0, sp, #48
    mov x1, x19
    bl _nbtr_iter
    mov w23, #0
    mov w24, #0
2:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    mov w24, w0
    ldr w25, [sp, #80+28]           ; key length
    mov x0, x20
    bl _strlen
    cmp x0, x25
    b.ne 2b
    mov x0, x20
    ldr x1, [sp, #80+32]
    mov x2, x25
    bl _memcmp
    cbnz w0, 2b
    add w23, w23, #1
    str w24, [sp]
    b 2b
3:  ldr w24, [sp]
    cmp w23, #1
    ccmp w24, w22, #0, eq
    cset w25, eq
    cbnz w25, 4f
    mov x0, x20
    bl _puts
4:  mov w0, w25
    CHECK "tag and its type", x21
    add w21, w21, #1
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
9:  LEAVE

; Lnumis(x0 const NV *compound, x1 key, x2 value) -> 1
Lnumis:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    add x0, sp, #32
    bl _nbtr_int
    ldr x9, [sp, #16]
    cmp x0, x9
    cset w0, eq
    ldp x29, x30, [sp], #80
    ret
.macro NUMIS at, name, value
    add x0, sp, #\at
    CSTR x1, "\name"
    mov x2, #\value
    bl Lnumis
    CHECK "value of \name", #0
.endm

; What Lt_round wrote, tag by tag. Chunk (-1, -2) is slot 31 + 30 * 32 of r.-1.-1.
Lt_tags:
    ENTER 208
    CSTR x0, "build/t_entsave/world/entities/r.-1.-1.mca"
    mov w1, #31+30*32
    bl Lrecord
    cmp w0, #0
    cset w0, ne
    CHECK "the record is in r.-1.-1", #0
    ADR x0, Lrec
    CSTR x1, "DataVersion"
    mov x2, #5141
    bl Lnumis
    CHECK "DataVersion", #0
    mov x0, sp
    ADR x1, Lrec
    CSTR x2, "Position"
    bl _nbtr_get
    cmp w0, #T_INTS
    cset w0, eq
    ldr x9, [sp]
    ldr x9, [x9]
    rev x9, x9
    MOV64 x10, 0xfffffffffffffffe   ; -1, -2
    cmp x9, x10
    csel w0, w0, wzr, eq
    CHECK "Position", #0
    mov x0, sp
    CSTR x1, "minecraft:zombie"
    bl Lentity
    CHECK "a zombie", #0
    mov x0, sp
    ADR x1, Ltags_all
    bl Ltypes
    mov x0, sp
    ADR x1, Ltags_mob
    bl Ltypes
    NUMIS 0, "Fire", -20
    NUMIS 0, "Air", 250
    NUMIS 0, "HurtTime", 7
    NUMIS 0, "TicksFrozen", 77
    NUMIS 0, "PersistenceRequired", 1
.ifdef HOSTILE
    NUMIS 0, "IsBaby", 1
    NUMIS 0, "CanBreakDoors", 1
    NUMIS 0, "CanPickUpLoot", 1
    NUMIS 0, "LeftHanded", 1
    NUMIS 0, "DrownedConversionTime", 100
    NUMIS 0, "FrostbiteConversionTime", 200
.endif
    add x0, sp, #48                 ; only the health: hostile.s has not set this one up
    mov x1, sp
    CSTR x2, "attributes"
    bl _nbtr_get
    ldr w9, [sp, #48+NV_COUNT]
    cmp w9, #1
    cset w0, eq
    CHECK "one attribute", x9
    ; the UUID as big-endian ints is the record's bytes in reading order
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "UUID"
    bl _nbtr_get
    ldr x9, [sp, #48]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    ADR x9, Lsnap
    ldp x12, x13, [x9, #EN_UUID]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "UUID", #0
    ; first effect: speed, amplifier 2, 600 ticks, icon; second: poison, no amplifier, hidden
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "active_effects"
    bl _nbtr_get
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
    add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    NUMIS 128, "amplifier", 2
    NUMIS 128, "duration", 600
    NUMIS 128, "ambient", 1
    NUMIS 128, "show_icon", 1
    add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "amplifier"
    bl _nbtr_get
    cmp w0, #0
    cset w0, eq
    CHECK "an amplifier of 0 is left out", #0
    NUMIS 128, "duration", -1
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "show_particles"
    bl _nbtr_get
    cmp w0, #T_BYTE
    cset w0, eq
    CHECK "hidden particles", #0
    ; equipment has the two filled slots and no other
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "equipment"
    bl _nbtr_get
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
    mov w19, #0
1:  add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 2f
    add w19, w19, #1
    b 1b
2:  cmp w19, #2
    cset w0, eq
    CHECK "two slots", x19
    add x0, sp, #128
    add x1, sp, #48
    CSTR x2, "mainhand"
    bl _nbtr_get
    add x0, sp, #48
    add x1, sp, #128
    CSTR x2, "components"
    bl _nbtr_get
    NUMIS 48, "minecraft:damage", 41

    mov x0, sp
    CSTR x1, "minecraft:item"
    bl Lentity
    CHECK "an item", #0
    mov x0, sp
    ADR x1, Ltags_all
    bl Ltypes
    mov x0, sp
    ADR x1, Ltags_item
    bl Ltypes
    NUMIS 0, "Age", 1234
    NUMIS 0, "PickupDelay", -9
    NUMIS 0, "Health", 3
    mov x0, sp
    CSTR x1, "minecraft:arrow"
    bl Lentity
    CHECK "an arrow", #0
    mov x0, sp
    ADR x1, Ltags_all
    bl Ltypes
    mov x0, sp
    ADR x1, Ltags_arrow
    bl Ltypes
    NUMIS 0, "life", 321
    NUMIS 0, "shake", 5
    NUMIS 0, "PierceLevel", 4
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "inBlockState"
    bl _nbtr_get
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "properties"
    bl _nbtr_get
    add x0, sp, #144
    add x1, sp, #96
    CSTR x2, "axis"
    bl _nbtr_get
    add x0, sp, #144
    CSTR x1, "x"
    bl _nbtr_is
    CHECK "the log's axis", #0
    LEAVE

; ---------------------------------------------------------------- an orb, a falling anvil and burning TNT

.section __TEXT,__const
Ltags_orb:
    TAGROW T_SHORT, "Health"
    TAGROW T_SHORT, "Age"
    TAGROW T_SHORT, "Value"
    TAGROW T_INT, "Count"
    .byte 0
Ltags_fall:
    TAGROW T_COMPOUND, "BlockState"
    TAGROW T_INT, "Time"
    TAGROW T_BYTE, "DropItem"
    TAGROW T_BYTE, "HurtEntities"
    TAGROW T_BYTE, "CancelDrop"
    TAGROW T_FLOAT, "FallHurtAmount"
    TAGROW T_INT, "FallHurtMax"
    .byte 0
Ltags_tnt:
    TAGROW T_SHORT, "fuse"
    TAGROW T_STRING, "block_state"
    .byte 0
.section __DATA,__const
.p2align 3
Lmore:                              ; type, compared fields, expected tags
    .quad Lm_orb, Lf_orb, Ltags_orb, Lm_fall, Lf_fall, Ltags_fall, Lm_tnt, Lf_tnt, Ltags_tnt
.section __TEXT,__const
Lm_orb: .asciz "minecraft:experience_orb"
Lm_fall: .asciz "minecraft:falling_block"
Lm_tnt: .asciz "minecraft:tnt"
.text
.p2align 2
Lt_more:
    ENTER 64
    bl Lreopen
    mov w22, #0
1:  ADR x9, Lmore
    mov w10, #24
    umaddl x9, w22, w10, x9
    ldr x0, [x9]
    bl _ent_find
    mov w1, w0
    ADR x0, Llvl
    fmov d0, #1.0
    fmov d1, #2.0
    fmov d2, #15.0
    bl _ent_spawn
    mov x19, x0
    add x21, x19, #EN_DATA0
    cbnz w22, 2f
    mov w9, #37                     ; orb: value, how many, age
    mov w10, #3
    stp w9, w10, [x21]
    mov w9, #5999
    str w9, [x21, #8]
    b 4f
2:  cmp w22, #1
    b.ne 3f
    CSTR x0, "minecraft:anvil[facing=west]"
    bl _st_find
    mov w10, #1+2                   ; drops, hurts
    stp w0, w10, [x21]
    fmov s0, #2.0
    mov w9, #40
    str s0, [x21, #8]
    str w9, [x21, #12]
    mov w9, #17
    str w9, [x19, #EN_AGE]
    b 4f
3:  mov w9, #33
    str w9, [x21]
4:  mov x0, x19
    mov w1, w22
    bl Lkeep_copy
    add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    ADR x0, Llvl
    mov w1, #0
    mov w2, #0
    CKCALL _entsave_load
    cmp w0, #3
    cset w0, eq
    CHECK "orb, anvil and TNT come back", #0
    CSTR x0, "build/t_entsave/world/entities/r.0.0.mca"
    mov w1, #0
    bl Lrecord
    mov w22, #0
5:  ADR x20, Lsnap
    mov w10, #E_STRIDE
    umaddl x20, w22, w10, x20
    ADR x23, Lmore
    mov w10, #24
    umaddl x23, w22, w10, x23
    ldr x0, [x20, #EN_UUID]
    bl Lfind
    mov x1, x0
    mov x0, #0
    cbz x1, 6f
    mov x0, x20
    ldr x2, [x23, #8]
    bl Lsame
    cmn w0, #1
    cset w0, eq
6:  CHECK "its fields", x22
    mov x0, sp
    ldr x1, [x23]
    bl Lentity
    CHECK "its compound", x22
    mov x0, sp
    ldr x1, [x23, #16]
    bl Ltypes
    add w22, w22, #1
    cmp w22, #3
    b.lo 5b
    ADR x0, Llvl
    mov w1, #0
    mov w2, #0
    CKCALL _entsave_unload
    LEAVE

; ---------------------------------------------------------------- a record as another program writes it

; Lbase(id in x20, w21 last int of the UUID; writer x19): the tags every entity has. At (520.5, 70, -1500.25)
Lbase:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x19
    CSTR x1, "id"
    mov x2, x20
    bl _nbtw_string
    mov w9, #0x4000
    stp w9, w9, [sp, #16]
    MOV32 w9, 0x80000000
    stp w9, w21, [sp, #24]
    mov x0, x19
    CSTR x1, "UUID"
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    LIST "Pos", T_DOUBLE, 3
    DBLE 0x4080440000000000         ; 520.5
    DBLE 0x4051800000000000         ; 70
    DBLE 0xc097710000000000         ; -1500.25
    LIST "Motion", T_DOUBLE, 3
    DBLE 0x4026000000000000         ; 11: too fast, 0 when loaded
    DBLE 0xbfe0000000000000         ; -0.5
    DBLE 0x4024000000000000         ; 10
    LIST "Rotation", T_FLOAT, 2
    MOV32 w9, 0x43b90000            ; 370
    fmov s0, w9
    mov x0, x19
    mov x1, #0
    bl _nbtw_float
    MOV32 w9, 0x42c80000            ; 100
    fmov s0, w9
    mov x0, x19
    mov x1, #0
    bl _nbtw_float
    ldp x29, x30, [sp], #32
    ret

; Lput_record(x19 NW*, x0 file, w1 slot): the only record of a new file, stored without compression
Lput_record:
    ENTER
    mov x20, x0
    mov w21, w1
    ldp x22, x23, [x19]
    add x24, x23, #5
    add x24, x24, #4095
    lsr x24, x24, #12               ; sectors
    lsl x0, x24, #12
    add x0, x0, #8192
    bl _rt_alloc
    mov x25, x0
    orr w9, w24, #2<<8
    rev w9, w9
    str w9, [x25, w21, uxtw #2]
    add x10, x25, #8192
    add w9, w23, #1
    rev w9, w9
    str w9, [x10]
    mov w9, #3
    strb w9, [x10, #4]
    add x0, x10, #5
    mov x1, x22
    mov x2, x23
    bl _memcpy
    mov x0, x20
    mov x1, x25
    lsl x2, x24, #12
    add x2, x2, #8192
    bl _rt_write_file
    mov x0, x25
    bl _free
    LEAVE

; ---------------------------------------------------------------- fireballs, skulls, spit, bullets, rockets, eyes, clouds
; Tags and defaults as in entity_nbt.rs fireball_from_nbt, spit_or_bullet_from_nbt, firework_rocket_from_nbt, potions.rs
; potion_cloud_from_nbt and end.rs. Written by hand, loaded, changed, saved, looked at in the file and loaded again.
.set SH_N, 12
.set SH_ACCEL, EN_EXTRA+24
.set SH_POWER, EN_EXTRA+16
.set SH_LOYAL, EN_EXTRA+36
; w1 = last int of the UUID wanted -> x20 EN*
Lshot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, Lnfound
    str w1, [x9]
    ADR x9, Lbuf
    str xzr, [x9]
    ADR x0, Llvl
    adr x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, Lbuf
    ldr x20, [x9]
    cmp x20, #0
    cset w0, ne
    CHECK "a shot is in the level", #0
    cbnz x20, 2f
    ADR x20, Lbuf                   ; goes on with nonsense instead of falling over
2:  ldp x29, x30, [sp], #32
    ret
1:  ldr w9, [x0, #EN_UUID+12]
    ldr w11, [x0, #EN_UUID+8]
    ADR x10, Lnfound
    ldr w10, [x10]
    cmp w11, w10
    b.ne 3f
    ADR x9, Lbuf
    str x0, [x9]
3:  ret
.macro SHOT n
    mov w1, #\n
    bl Lshot
.endm
.macro ISW off, v, what
    ldr w9, [x20, #\off]
    MOV32 w10, \v
    cmp w9, w10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro ISX off, v, what
    ldr x9, [x20, #\off]
    MOV64 x10, \v
    cmp x9, x10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro ISFLAGS v, what
    ISW EN_EXTRA, \v, "\what"
.endm
; Lshots_same(): what does not change between the first load and the second
Lshots_same:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    SHOT 1
    ISX SH_ACCEL, 0x3fd0000000000000, "fireball: acceleration 0.25"
    ISX SH_POWER, 0xc000000000000000, "fireball: power, a signed byte: -2"
    ISW EN_STACK, 0, "fireball: no item"
    SHOT 2
    ISX SH_ACCEL, 0x3fb999999999999a, "small fireball: acceleration 0.1 without a tag"
    ISFLAGS 0, "small fireball: flags"
    SHOT 3
    ISFLAGS 128+16+2, "skull: dangerous, shot and away from its owner"
    SHOT 4
    ISX SH_ACCEL, 0, "wind charge: acceleration 0"
    ISFLAGS 0, "wind charge: not dangerous"
    SHOT 5
    ISFLAGS 16, "spit: has been shot"
    ldr w21, [x20, #EN_ID]
    SHOT 7
    ldr w22, [x20, #EN_ID]
    SHOT 6
    ldr w9, [x20, #EN_OWNER]
    cmp w9, w21
    cset w0, eq
    CHECK "bullet: its owner is the spit", x9
    ldr w9, [x20, #EN_DATA0]
    cmp w9, w22
    cset w0, eq
    CHECK "bullet: its target is the rocket", x9
    ISW EN_DATA0+4, 4, "bullet: direction -10 is 4"
    ISX EN_DATA0+16, 0x3fe0000000000000, "bullet: TXD"
    ISX EN_DATA0+24, 0xbfd0000000000000, "bullet: TYD"
    ISX EN_DATA0+32, 0x3fc0000000000000, "bullet: TZD"
    SHOT 12
    ISW EN_DATA0, 0, "second bullet: no target"
    ISW EN_DATA0+4, -1, "second bullet: no direction"
    ISW EN_OWNER, 0, "second bullet: no owner"
    SHOT 7
    ISW EN_DATA0+4, 31, "rocket: LifeTime"
    ISW EN_DATA0+8, 2, "rocket: two stars"
    ISW EN_DATA0+12, 0, "rocket: tied to nobody"
    ISFLAGS 512, "rocket: shot at an angle"
    SHOT 8
    CSTR x0, "minecraft:ender_eye"
    bl _item_find
    ldp w9, w10, [x20, #EN_STACK]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "eye: one eye of ender without a tag", x9
    SHOT 9
    ISW EN_DATA0, 0x42000000, "cloud: radius at most 32"
    ISW EN_WIDTH, 0x42800000, "cloud: 64 wide"
    ISW EN_HEIGHT, 0x3f000000, "cloud: 0.5 high"
    ISW EN_DATA0+12, 0xbe000000, "cloud: radius per tick -0.125"
    sub sp, sp, #NV_SIZE
    add x0, x20, #EN_STACK
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #T_COMPOUND
    cset w0, eq
    CHECK "cloud: its item has the contents", #0
    add sp, sp, #NV_SIZE
    SHOT 10
    ISW EN_DATA0, 0x40400000, "plain cloud: radius 3"
    ISW EN_DATA0+4, 20, "plain cloud: waits 20"
    ISW EN_DATA0+8, 1<<30, "plain cloud: no end"
    ISW EN_DATA0+12, 0, "plain cloud: radius per tick 0"
    ISW EN_DATA0+16, 0, "plain cloud: radius on use 0"
    ISW EN_DATA0+20, 20, "plain cloud: again after 20"
    ISW EN_DATA0+24, 0x3f800000, "plain cloud: full durations"
    ISW EN_STACK, 0, "plain cloud: no potion"
    SHOT 11
    ISW SH_LOYAL, 2, "trident: Loyalty of its item"
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro SHOTREC id
    CSTR x20, "minecraft:\id"
    add w23, w23, #1
    mov w21, w23
    bl Lbase
.endm
.macro UUIDOF name, n               ; as Lbase writes it
    mov w9, #0x4000
    stp w9, w9, [sp, #32]
    MOV32 w9, 0x80000000
    mov w10, #\n
    stp w9, w10, [sp, #40]
    mov x0, x19
    CSTR x1, "\name"
    add x2, sp, #32
    mov w3, #4
    bl _nbtw_ints
.endm
.macro FLT name, bits
    MOV32 w9, \bits
    fmov s0, w9
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_float
.endm
.macro RECIS id                     ; its compound of the record at sp + 48
    add x0, sp, #48
    CSTR x1, "minecraft:\id"
    bl Lentity
    CHECK "\id in the record", #0
.endm
.macro RECHAS rows
    add x0, sp, #48
    ADR x1, \rows
    bl Ltypes
.endm
.section __TEXT,__const
Lrows_fire: TAGROW T_DOUBLE, "acceleration_power"
    TAGROW T_BYTE, "ExplosionPower"
    TAGROW T_BYTE, "HasBeenShot"
    .byte 0
Lrows_skull: TAGROW T_DOUBLE, "acceleration_power"
    TAGROW T_BYTE, "dangerous"
    TAGROW T_BYTE, "LeftOwner"
    .byte 0
Lrows_bullet: TAGROW T_INTS, "Owner"
    TAGROW T_INTS, "Target"
    TAGROW T_BYTE, "Dir"
    TAGROW T_INT, "Steps"
    TAGROW T_DOUBLE, "TXD"
    TAGROW T_DOUBLE, "TYD"
    TAGROW T_DOUBLE, "TZD"
    .byte 0
Lrows_rocket: TAGROW T_INT, "Life"
    TAGROW T_INT, "LifeTime"
    TAGROW T_COMPOUND, "FireworksItem"
    TAGROW T_BYTE, "ShotAtAngle"
    .byte 0
Lrows_eye: TAGROW T_COMPOUND, "Item"
    .byte 0
Lrows_cloud: TAGROW T_INT, "Age"
    TAGROW T_INT, "Duration"
    TAGROW T_INT, "WaitTime"
    TAGROW T_INT, "ReapplicationDelay"
    TAGROW T_INT, "DurationOnUse"
    TAGROW T_FLOAT, "Radius"
    TAGROW T_FLOAT, "RadiusPerTick"
    TAGROW T_FLOAT, "RadiusOnUse"
    TAGROW T_FLOAT, "potion_duration_scale"
    TAGROW T_COMPOUND, "potion_contents"
    .byte 0
.text
.p2align 2
Lt_shots:
    ENTER 128
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    PUTN int, "DataVersion", 5141
    mov w9, #32
    mov w10, #-94
    stp w9, w10, [sp, #32]
    mov x0, x19
    CSTR x1, "Position"
    add x2, sp, #32
    mov w3, #2
    bl _nbtw_ints
    LIST "Entities", T_COMPOUND, SH_N
    mov w23, #0
    SHOTREC fireball                ; 1
    DBL "acceleration_power", 0x3fd0000000000000
    PUTN int, "ExplosionPower", 254 ; any number, as a byte
    CLOSE
    SHOTREC small_fireball          ; 2
    CLOSE
    SHOTREC wither_skull            ; 3
    PUTN byte, "dangerous", 1
    PUTN byte, "HasBeenShot", 1
    PUTN byte, "LeftOwner", 1
    CLOSE
    SHOTREC wind_charge             ; 4
    DBL "acceleration_power", 0
    PUTN byte, "dangerous", 1       ; means nothing here
    CLOSE
    SHOTREC llama_spit              ; 5
    PUTN byte, "HasBeenShot", 1
    CLOSE
    SHOTREC shulker_bullet          ; 6
    UUIDOF "Owner", 5
    UUIDOF "Target", 7
    PUTN byte, "Dir", -10
    PUTN int, "Steps", 17
    DBL "TXD", 0x3fe0000000000000
    DBL "TYD", 0xbfd0000000000000
    DBL "TZD", 0x3fc0000000000000
    CLOSE
    SHOTREC firework_rocket         ; 7
    PUTN int, "Life", 3
    PUTN int, "LifeTime", 31
    PUTN byte, "ShotAtAngle", 1
    OPEN "FireworksItem"
    PUTS "id", "minecraft:firework_rocket"
    PUTN int, "count", 1
    OPEN "components"
    OPEN "minecraft:fireworks"
    PUTN byte, "flight_duration", 1
    LIST "explosions", T_COMPOUND, 2
    PUTS "shape", "small_ball"
    CLOSE
    PUTS "shape", "burst"
    CLOSE
    CLOSE
    CLOSE
    CLOSE
    CLOSE
    SHOTREC eye_of_ender            ; 8
    CLOSE
    SHOTREC area_effect_cloud       ; 9
    PUTN int, "Age", 7
    PUTN int, "Duration", 500
    PUTN int, "WaitTime", 5
    PUTN int, "DurationOnUse", 9
    FLT "Radius", 0x42200000        ; 40
    FLT "RadiusPerTick", 0xbe000000
    OPEN "potion_contents"
    PUTS "potion", "minecraft:swiftness"
    CLOSE
    CLOSE
    SHOTREC area_effect_cloud       ; 10
    CLOSE
    SHOTREC trident                 ; 11
    OPEN "item"
    PUTS "id", "minecraft:trident"
    PUTN int, "count", 1
    OPEN "components"
    OPEN "minecraft:enchantments"
    PUTN int, "minecraft:loyalty", 2
    CLOSE
    CLOSE
    CLOSE
    CLOSE
    SHOTREC shulker_bullet          ; 12
    CLOSE
    CLOSE
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lput_record
    mov x0, x19
    bl _nbtw_free
    bl Lreopen
    bl Lshots_load
    bl Lshots_same
    SHOT 6
    ISW EN_DATA0+8, 17, "bullet: Steps"
    mov w9, #18
    str w9, [x20, #EN_DATA0+8]
    SHOT 7
    ISW EN_DATA0, 3, "rocket: Life"
    mov w9, #4
    str w9, [x20, #EN_DATA0]
    SHOT 9
    ISW EN_AGE, 7, "cloud: Age"
    ISW EN_DATA0+4, 5, "cloud: WaitTime"
    ISW EN_DATA0+8, 500, "cloud: Duration"
    mov w9, #8
    str w9, [x20, #EN_AGE]
    mov w9, #400
    str w9, [x20, #EN_DATA0+8]
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen                      ; writes it
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lrecord
    RECIS fireball
    RECHAS Lrows_fire
    NUMIS 48, "ExplosionPower", -2
    RECIS wither_skull
    RECHAS Lrows_skull
    RECIS shulker_bullet
    RECHAS Lrows_bullet
    NUMIS 48, "Steps", 18
    NUMIS 48, "Dir", 4
    RECIS firework_rocket
    RECHAS Lrows_rocket
    NUMIS 48, "Life", 4
    RECIS eye_of_ender
    RECHAS Lrows_eye
    RECIS area_effect_cloud
    RECHAS Lrows_cloud
    NUMIS 48, "Age", 8
    NUMIS 48, "Duration", 400
    NUMIS 48, "DurationOnUse", 9
    bl Lshots_load
    bl Lshots_same
    ; one that never ends is written with -1, and dragon's breath not at all
    SHOT 9
    mov w9, #1024
    str w9, [x20, #EN_EXTRA]
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lrecord
    RECIS area_effect_cloud
    NUMIS 48, "Duration", -1
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    cmp w0, #SH_N-1
    cset w0, eq
    CHECK "dragon's breath is not saved", #0
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_unload
    LEAVE
Lshots_load:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    cmp w0, #SH_N
    cset w0, eq
    CHECK "every shot comes back", #0
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- which falling blocks hurt
; falling_block.rs saved_flags_are_read_as_bytes: the byte value of any number counts, and without the tag
; an anvil hurts. Others do not. One row a block: name, kind of number (0 = no tag), number, hurts.
.section __DATA,__const
.p2align 3
.macro FALLROW name, kind, num, hurts
    .section __TEXT,__cstring,cstring_literals
Lfr\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lfr\@
    .long \kind, \num, \hurts, 0
.endm
Lfall_rows:
    FALLROW anvil, 0, 0, 1
    FALLROW chipped_anvil, 0, 0, 1
    FALLROW damaged_anvil, 0, 0, 1
    FALLROW sand, 0, 0, 0
    FALLROW pointed_dripstone, 0, 0, 0
    FALLROW anvil, T_BYTE, 0, 0
    FALLROW anvil, T_BYTE, 1, 1
    FALLROW anvil, T_INT, 1, 1
    FALLROW anvil, T_INT, 256, 0
    FALLROW anvil, T_INT, 257, 1
    FALLROW sand, T_BYTE, 1, 1
Lfall_end:
.set FALLROWS, 11
.text
Lt_falling:
    ENTER 64
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    PUTN int, "DataVersion", 5141
    mov w9, #32
    mov w10, #-94
    stp w9, w10, [sp, #32]
    mov x0, x19
    CSTR x1, "Position"
    add x2, sp, #32
    mov w3, #2
    bl _nbtw_ints
    LIST "Entities", T_COMPOUND, FALLROWS
    ADR x22, Lfall_rows
    mov w23, #1
1:  CSTR x20, "minecraft:falling_block"
    mov w21, w23
    bl Lbase
    OPEN "BlockState"
    mov x0, x19
    CSTR x1, "Name"
    ldr x2, [x22]
    bl _nbtw_string
    CLOSE
    ldp w24, w2, [x22, #8]
    cbz w24, 3f
    mov x0, x19
    CSTR x1, "HurtEntities"
    cmp w24, #T_BYTE
    b.eq 2f
    bl _nbtw_int
    b 3f
2:  bl _nbtw_byte
3:  CLOSE
    add x22, x22, #24
    add w23, w23, #1
    cmp w23, #FALLROWS
    b.ls 1b
    CLOSE
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lput_record
    bl Lreopen
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    cmp w0, #FALLROWS
    cset w0, eq
    CHECK "every falling block comes back", #0
    CSTR x0, "minecraft:falling_block"
    bl _ent_find
    mov w2, w0
    ADR x9, Lnfound
    str wzr, [x9]
    ADR x0, Llvl
    adr x1, 5f
    bl _ent_each
    ADR x9, Lnfound
    ldr w9, [x9]
    cmp w9, #FALLROWS
    cset w0, eq
    CHECK "and is in the level once", x9
    cbz w0, 6f
    ADR x20, Lbuf
    mov w22, #0
4:  ldr x9, [x20], #8
    ldr w10, [x9, #EN_UUID+8]       ; the row, from the UUID's last int
    sub w23, w10, #1
    ldr w24, [x9, #EN_DATA0+4]
    ADR x11, Lfall_rows
    mov w12, #24
    umaddl x11, w23, w12, x11
    ldr w11, [x11, #16]
    ubfx w9, w24, #1, #1
    cmp w9, w11
    cset w0, eq
    CHECK "a falling block hurts, row", x23
    add w22, w22, #1
    cmp w22, #FALLROWS
    b.lo 4b
6:  ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_unload
    LEAVE
5:  ldr w9, [x0, #EN_TYPE]          ; collects every one of type w1
    cmp w9, w1
    b.ne 7f
    ADR x9, Lnfound
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, Lbuf
    str x0, [x9, w10, uxtw #3]
7:  ret

.set VN_ZOMBIE, 0
; The player had another UUID when this was saved (entity_nbt/tests.rs a_players_offline_uuid_becomes_the_accounts_
; everywhere_in_an_entity: old = 1 2 3 4, new = 5 6 7 8, and the same tags), as an entity that stays NBT; and an arrow
; and an item, which do not.
.data
.p2align 3
Lmv_old: .long 1, 2, 3, 4, 5        ; the fifth is for an array that only starts like it
Lmv_new: .long 5, 6, 7, 8
Lmv_3: .long 3, 3, 3, 3
Lmv_ids: .long 0x05000000, 0x06000000, 0x07000000, 0x08000000, 0x01000000, 0x02000000, 0x03000000, 0x04000000
Lmv_same: .long 0x05000000, 0x06000000, 0x07000000, 0x08000000, 0x05000000, 0x06000000, 0x07000000, 0x08000000
.text
.macro INTS name, at, n             ; name 0: a list element
    mov x0, x19
.ifc \name,0
    mov x1, #0
.else
    CSTR x1, "\name"
.endif
    ADR x2, \at
    mov w3, #\n
    bl _nbtw_ints
.endm
; Lmv_count(x0 int[4], x1 bytes, x2 end) -> w0 how often the bytes hold them, big-endian
Lmv_count:
    ldp w9, w10, [x0]
    ldp w11, w12, [x0, #8]
    rev w9, w9
    rev w10, w10
    rev w11, w11
    rev w12, w12
    mov w0, #0
1:  add x13, x1, #16
    cmp x13, x2
    b.hi 2f
    ldp w13, w14, [x1]
    ldp w15, w16, [x1, #8]
    cmp w13, w9
    ccmp w14, w10, #0, eq
    ccmp w15, w11, #0, eq
    ccmp w16, w12, #0, eq
    cinc w0, w0, eq
    add x1, x1, #1
    b 1b
2:  ret
Lmv_arrow:                          ; an item has -1 there: its Thrower stays NBT
    ldr w9, [x0, #EN_OWNER]
    cmp w9, #0
    b.le 1f
    str w9, [x1]
1:  ret
; With more than one player (_entsave_owner_fn): an arrow of a guest and one of the host, both with the local player as owner.
; Both are saved and read three times: with the hooks, without the reading one, and with both
.set LOCAL, 0x7fffffff
.data
.p2align 3
Lgu_host:  .quad 0x1111, 0x2222
Lgu_guest: .quad 0x3333, 0x4444
Lgu_ids:   .quad 0, 0                  ; EN_UUID+0 of the two arrows
Lgu_read:  .long 0, 0                  ; how often the reading hook knew the owner
.text
Lgu_out:                            ; (EN*, out)
    ldr x9, [x0, #EN_UUID]
    ADR x10, Lgu_ids
    ldr x10, [x10]
    mov w0, #0
    cmp x9, x10
    b.ne 1f
    ADR x9, Lgu_guest
    ldp x9, x10, [x9]
    stp x9, x10, [x1]
    mov w0, #1
1:  ret
Lgu_in:                             ; (EN*, uuid)
    ADR x9, Lgu_guest
    ldp x9, x10, [x9]
    cmp x1, x9
    ccmp x2, x10, #0, eq
    mov w0, #0
    b.ne 1f
    ADR x9, Lgu_read
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    MOV32 w0, LOCAL
1:  ret
.macro GLOAD what, guest
    bl Lreopen
    ADR x0, Llvl
    mov w1, #40
    mov w2, #-90
    CKCALL _entsave_load
    cmp w0, #2
    cset w0, eq
    CHECK "\what: two arrows", #0
    ldr x0, [x19]
    bl Lfind
    ldr w9, [x0, #EN_OWNER]
    MOV32 w10, \guest
    cmp w9, w10
    cset w0, eq
    CHECK "\what: the guest's", #0
    ldr x0, [x19, #8]
    bl Lfind
    ldr w9, [x0, #EN_OWNER]
    MOV32 w10, LOCAL
    cmp w9, w10
    cset w0, eq
    CHECK "\what: the host's", #0
.endm
Lt_guest:
    ENTER
    ADR x19, Lgu_ids
    bl Lreopen
    ADR x9, _entsave_player_uuid
    ldp x21, x22, [x9]
    ADR x10, Lgu_host
    ldp x10, x11, [x10]
    stp x10, x11, [x9]
    ADR x0, Llvl
    mov w1, #40
    mov w2, #-90
    CKCALL _entsave_load
    mov w20, #0
1:  ADR x0, Llvl
    ADR x9, Larrow
    ldr w1, [x9]
    mov w9, #648
    scvtf d0, w9
    fmov d1, #20.0
    mov w9, #-1432
    scvtf d2, w9
    bl _ent_spawn
    MOV32 w9, LOCAL
    str w9, [x0, #EN_OWNER]
    ldr x9, [x0, #EN_UUID]
    str x9, [x19, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    ADR x9, _entsave_owner_fn
    ADR x10, Lgu_out
    stp x10, xzr, [x9]
    ADR x0, Llvl
    mov w1, #40
    mov w2, #-90
    CKCALL _entsave_save
    GLOAD "without the reading hook", 0
    ADR x9, _entsave_owner_fn
    ADR x10, Lgu_in
    str x10, [x9, #8]
    GLOAD "with both", LOCAL
    ADR x9, Lgu_read
    ldr w9, [x9]
    cmp w9, #1
    cset w0, eq
    CHECK "asked for the guest's only", #0
    ADR x9, _entsave_owner_fn
    stp xzr, xzr, [x9]
    ADR x9, _entsave_player_uuid
    stp x21, x22, [x9]
    ADR x0, Llvl
    mov w1, #40
    mov w2, #-90
    CKCALL _entsave_unload
    LEAVE
Lt_moved:
    ENTER 64                        ; [sp] NW, [sp,#32] int[2], a record
    mov w28, #0                     ; 0: the two differ, 1: they are the same
1:  bl Lreopen                      ; what the case before left in the queue goes to disk first
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    PUTN int, "DataVersion", 5141
    mov w9, #32
    mov w10, #-94
    stp w9, w10, [sp, #32]
    mov x0, x19
    CSTR x1, "Position"
    add x2, sp, #32
    mov w3, #2
    bl _nbtw_ints
    LIST "Entities", T_COMPOUND, 3
    CSTR x20, "othermod:wolf"
    mov w21, #1
    bl Lbase
    INTS Owner, Lmv_old, 4
    INTS Thrower, Lmv_old, 4
    INTS angry_at, Lmv_old, 4
    LIST "Trusted", T_INTS, 2
    INTS 0, Lmv_old, 4
    INTS 0, Lmv_3, 4
    OPEN "leash"
    INTS UUID, Lmv_old, 4
    CLOSE
    INTS longer, Lmv_old, 5
    CLOSE
    CSTR x20, "minecraft:arrow"
    mov w21, #2
    bl Lbase
    INTS Owner, Lmv_old, 4
    CLOSE
    CSTR x20, "minecraft:item"
    mov w21, #3
    bl Lbase
    OPEN "Item"
    PUTS "id", "minecraft:stone"
    PUTN int, "count", 1
    CLOSE
    INTS Thrower, Lmv_old, 4
    CLOSE
    CLOSE
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lput_record
    bl Lreopen
    ADR x0, Lmv_ids
    ADR x9, Lmv_same
    cmp w28, #0
    csel x0, x0, x9, eq
    CKCALL _entsave_player
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    mov w24, w0
    cmp w0, #2
    cset w0, eq
    CHECK "arrow and item appear", x24
    str wzr, [sp, #40]
    ADR x0, Llvl
    adr x1, Lmv_arrow
    add x2, sp, #40
    bl _ent_each
    ldr w9, [sp, #40]
    ADR x10, _entsave_player_id
    ldr w10, [x10]
    cmp w28, #0
    csel w10, w10, wzr, eq
    cmp w9, w10
    cset w0, eq
    CHECK "whose arrow", x28
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    add x2, sp, #32
    CKCALL _entsave_record
    cmp w0, #1
    cset w0, eq
    CHECK "a record", x28
    ldp x22, x23, [sp, #32]
    add x23, x22, x23
    ADR x0, Lmv_old
    mov x1, x22
    mov x2, x23
    bl Lmv_count
    mov w24, w0
    mov w9, #1                      ; the longer one; or all eight
    mov w10, #8
    cmp w28, #0
    csel w9, w9, w10, eq
    cmp w24, w9
    cset w0, eq
    CHECK "old UUIDs left", x24
    ADR x0, Lmv_new
    mov x1, x22
    mov x2, x23
    bl Lmv_count
    mov w24, w0
    mov w9, #7
    cmp w28, #0
    csel w9, w9, wzr, eq
    cmp w24, w9
    cset w0, eq
    CHECK "new UUIDs", x24
    ADR x0, Lmv_3
    mov x1, x22
    mov x2, x23
    bl Lmv_count
    mov w24, w0
    cmp w24, #1
    cset w0, eq
    CHECK "somebody else's stays", x24
    mov x0, x22
    bl _free
    add w28, w28, #1
    cmp w28, #2
    b.lo 1b
    LEAVE

Lt_vanilla:
    ENTER 224                       ; [sp] NW, [sp,#32] offsets, [sp,#96] NV
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    PUTN int, "DataVersion", 5141
    mov w9, #32                     ; chunk (32, -94), slot 0 + 2 * 32 of r.1.-3
    mov w10, #-94
    stp w9, w10, [sp, #32]
    mov x0, x19
    CSTR x1, "Position"
    add x2, sp, #32
    mov w3, #2
    bl _nbtw_ints
    LIST "Entities", T_COMPOUND, 7

    ; 1: a leader zombie with tags this game does not know
    CSTR x20, "minecraft:zombie"
    mov w21, #1
    bl Lbase
    PUTN byte, "Health", 25         ; the wrong kind of number is a number too
    PUTN int, "Fire", 40
    LIST "attributes", T_COMPOUND, 2
    PUTS "id", "minecraft:max_health"
    DBL "base", 0x4034000000000000  ; 20
    LIST "modifiers", T_COMPOUND, 2
    PUTS "id", "minecraft:leader_zombie_bonus"
    DBL "amount", 0x3ff8000000000000 ; 1.5
    PUTS "operation", "add_multiplied_total"
    CLOSE
    PUTS "id", "test:more"
    DBL "amount", 0x4000000000000000 ; 2
    PUTS "operation", "add_value"
    CLOSE
    CLOSE
    PUTS "id", "minecraft:follow_range"
    DBL "base", 0x4041800000000000
    CLOSE
    ldr x9, [x19, #NW_LEN]
    str x9, [sp, #40]
    OPEN "test:unknown"
    PUTS "deep", "kept"
    LIST "list", T_LIST, 1
    mov x0, x19
    mov x1, #0
    mov w2, #T_LONG
    mov w3, #1
    bl _nbtw_list
    mov x0, x19
    mov x1, #0
    MOV64 x2, 0x0123456789abcdef
    bl _nbtw_long
    CLOSE
    ldr x9, [x19, #NW_LEN]
    str x9, [sp, #48]
    PUTN byte, "NoAI", 0
    LIST "HandItems", T_COMPOUND, 0
    OPEN "equipment"
    OPEN "saddle"
    PUTS "id", "minecraft:saddle"
    PUTN int, "count", 1
    CLOSE
    OPEN "head"
    PUTS "id", "othermod:hat"
    PUTN int, "count", 1
    CLOSE
    CLOSE
    CLOSE

    ; 2: a type of another mod
    ldr x9, [x19, #NW_LEN]
    str x9, [sp, #56]
    CSTR x20, "othermod:dragonfly"
    mov w21, #2
    bl Lbase
    PUTN long, "wings", 4
    CLOSE
    ldr x9, [x19, #NW_LEN]
    str x9, [sp, #64]
    ; 3: a painting: the type is known, but nothing here runs one
    CSTR x20, "minecraft:painting"
    mov w21, #3
    bl Lbase
    PUTN byte, "facing", 2
    CLOSE
    ; 4: an item this game does not have
    CSTR x20, "minecraft:item"
    mov w21, #4
    bl Lbase
    OPEN "Item"
    PUTS "id", "othermod:gem"
    PUTN int, "count", 5
    CLOSE
    CLOSE
    ; 5: an arrow of somebody who is not here, with nothing but the base tags
    CSTR x20, "minecraft:arrow"
    mov w21, #5
    bl Lbase
    mov w9, #7
    stp w9, w9, [sp, #80]
    stp w9, w9, [sp, #88]
    mov x0, x19
    CSTR x1, "Owner"
    add x2, sp, #80
    mov w3, #4
    bl _nbtw_ints
    CLOSE
    ; 6: no position
    PUTS "id", "minecraft:zombie"
    CLOSE
    ; 7: an item with the plain name and no numbers
    CSTR x20, "item"
    mov w21, #7
    bl Lbase
    OPEN "Item"
    PUTS "id", "stone"
    CLOSE
    CLOSE
    CLOSE
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lput_record

    bl Lreopen
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    mov w22, w0
    cmp w0, #3
    cset w0, eq
    CHECK "zombie, arrow and stone appear", x22
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_kept
    mov w22, w0
    cmp w0, #4
    cset w0, eq
    CHECK "four wait as NBT", x22

    ADR x0, Llvl
    adr x1, Lpick
    ADR x9, Lzombie
    ldr w2, [x9]
    bl _ent_each
    ADR x9, Lbuf
    ldr x22, [x9]
    ldr s0, [x22, #EN_MAXHP]        ; (20 + 2) * 2.5
    MOV32 w9, 0x425c0000
    fmov s1, w9
    fcmp s0, s1
    cset w0, eq
    CHECK "highest health 55", #0
    ldr s0, [x22, #EN_HEALTH]
    fmov s1, #25.0
    fcmp s0, s1
    cset w0, eq
    CHECK "health 25", #0
    ldr w9, [x22, #EN_FIRE]
    cmp w9, #40
    cset w0, eq
    CHECK "fire", #0
    ldp x9, x10, [x22, #EN_VEL]
    ldr x11, [x22, #EN_VEL+16]
    MOV64 x12, 0xbfe0000000000000
    MOV64 x13, 0x4024000000000000
    cmp x9, #0
    ccmp x10, x12, #0, eq
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "a component over 10 is 0", #0
    ldp s0, s1, [x22, #EN_YAW]
    fmov s2, #10.0
    fcmp s0, s2
    MOV32 w9, 0x42b40000
    fmov s2, w9
    fccmp s1, s2, #0, eq
    cset w0, eq
    CHECK "370 is 10, 100 is 90", #0
    ldr w9, [x22, #EN_AIR]
    cmp w9, #300
    cset w0, eq
    CHECK "air without a tag", #0
    ldr x9, [x22, #EN_UUID]
    MOV64 x10, 0x0000400000004000
    cmp x9, x10
    cset w0, eq
    CHECK "UUID from ints", #0
    ADR x0, Llvl
    adr x1, Lpick
    ADR x9, Larrow
    ldr w2, [x9]
    bl _ent_each
    ADR x9, Lbuf
    ldr x23, [x9]
    ldr d0, [x23, #PJ+16]
    fmov d1, #2.0
    fcmp d0, d1
    cset w0, eq
    CHECK "an arrow's damage without a tag", #0
    CSTR x0, "minecraft:arrow"
    bl _item_find
    ldp w9, w10, [x23, #EN_STACK]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "an arrow's item without a tag", #0
    ldr w9, [x23, #EN_OWNER]
    cmp w9, #0
    cset w0, eq
    CHECK "nobody here shot it", #0

    ; saved again
    mov w9, #60
    str w9, [x22, #EN_FIRE]
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_save
    CKCALL _entsave_flush
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lrecord
    mov w24, w0
    cmp w0, #0
    cset w0, ne
    CHECK "saved again", #0
    ldp x9, x10, [sp, #56]          ; the stranger, byte for byte
    ldr x11, [x19]
    add x2, x11, x9
    sub x3, x10, x9
    ADR x0, Lrecbytes
    ldr x0, [x0]
    mov w1, w24
    bl _memmem
    cmp x0, #0
    cset w0, ne
    CHECK "the unknown type is the same bytes", #0
    ldp x9, x10, [sp, #40]
    ldr x11, [x19]
    add x2, x11, x9
    sub x3, x10, x9
    ADR x0, Lrecbytes
    ldr x0, [x0]
    mov w1, w24
    bl _memmem
    cmp x0, #0
    cset w0, ne
    CHECK "the zombie's unknown tag is the same bytes", #0
    add x0, sp, #96
    ADR x1, Lrec
    CSTR x2, "Entities"
    bl _nbtr_get
    ldr w22, [sp, #96+NV_COUNT]
    cmp w22, #7
    cset w0, eq
    CHECK "seven again", x22
    add x0, sp, #96
    CSTR x1, "minecraft:zombie"
    bl Lentity
    NUMIS 96, "Fire", 60
.irp k, "NoAI", "HandItems"
    add x0, sp, #144
    add x1, sp, #96
    CSTR x2, "\k"
    bl _nbtr_get
    cmp w0, #0
    cset w0, eq
    CHECK "\k is gone", #0
.endr
    add x0, sp, #144
    add x1, sp, #96
    CSTR x2, "attributes"
    bl _nbtr_get
    ldr w9, [sp, #144+NV_COUNT]
    cmp w9, #2
    cset w0, eq
    CHECK "both attributes", #0
    add x0, sp, #144
    add x1, sp, #96
    CSTR x2, "equipment"
    bl _nbtr_get
.irp k, "saddle", "head"
    add x0, sp, #96
    add x1, sp, #144
    CSTR x2, "\k"
    bl _nbtr_get
    cmp w0, #T_COMPOUND
    cset w0, eq
    CHECK "\k is still worn", #0
.endr
    add x0, sp, #96
    CSTR x1, "minecraft:arrow"
    bl Lentity
    add x0, sp, #144
    add x1, sp, #96
    CSTR x2, "Owner"
    bl _nbtr_get
    cmp w0, #T_INTS
    cset w0, eq
    ldr x9, [sp, #144]
    ldr w9, [x9]
    MOV32 w10, 0x07000000
    cmp w9, w10
    csel w0, w0, wzr, eq
    CHECK "the arrow's absent owner stays", #0
    mov x0, x19
    bl _nbtw_free
    LEAVE
Lpick:                              ; (EN*, w1 type)
    ldr w9, [x0, #EN_TYPE]
    cmp w9, w1
    b.ne 1f
    ADR x9, Lbuf
    str x0, [x9]
1:  ret

; ---------------------------------------------------------------- mobs as they spawn
.ifdef HOSTILE
.section __DATA,__const
.p2align 3
Lkinds: .quad Lk0, Lk1, Lk2, Lk3
.section __TEXT,__const
Lk0: .asciz "minecraft:zombie"
Lk1: .asciz "minecraft:husk"
Lk2: .asciz "minecraft:skeleton"
Lk3: .asciz "minecraft:creeper"
.text
.p2align 2
.set SPAWNED, 60
Lt_spawned:
    ENTER 32
    bl Lreopen
    ADR x9, Llvl
    mov w10, #3
    str w10, [x9, #LVL_DIFFICULTY]
    MOV64 x10, 7200000              ; an old world and chunk: the highest local difficulty, so that leaders come
    str x10, [x9, #LVL_TIME]
    str x10, [x9, #LVL_DAYTIME]
    GOT x9, _hostile_inhabited
    str x10, [x9]
    mov w22, #0
    mov w24, #0                     ; how many have a health of their own
    mov w25, #0                     ; and a chance to call for help
1:  ADR x9, Lkinds
    and w10, w22, #3
    ldr x0, [x9, w10, uxtw #3]
    bl _ent_find
    mov w1, w0
    ADR x0, Llvl
    fmov d0, #-20.0
    fmov d1, #5.0
    fmov d2, #20.0
    bl _ent_spawn
    mov x19, x0
    ADR x1, Llvl
    mov w2, #0
    CKCALL _hostile_finalize
    mov x0, x19
    mov w1, w22
    bl Lkeep_copy
    ldr s0, [x19, #EN_MAXHP]
    fmov s1, #20.0
    fcmp s0, s1
    cinc w24, w24, ne
    ldr d0, [x19, #EN_EXTRA+16]
    fcmp d0, #0.0
    cinc w25, w25, ne
    add w22, w22, #1
    cmp w22, #SPAWNED
    b.lo 1b
    cmp w25, #SPAWNED/4
    cset w0, hs
    CHECK "enough of them have rolled attributes", x25
    stp x24, x25, [sp, #-16]!
    CSTR x0, "  spawned: %d with a health of their own, %d with a chance to call for help\n"
    bl _printf
    add sp, sp, #16
    mov w25, #0                     ; first and second generation
2:  ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    ADR x0, Llvl
    mov w1, #-2
    mov w2, #1
    CKCALL _entsave_load
    cmp w0, #SPAWNED
    cset w0, hs                     ; and what they ride
    CHECK "the spawned are back", x25
    mov w22, #0
3:  ADR x20, Lsnap
    mov w10, #E_STRIDE
    umaddl x20, w22, w10, x20
    ldr x0, [x20, #EN_UUID]
    bl Lfind
    mov x21, x0
    cbz x0, 4f
    mov x0, x20
    mov x1, x21
    ADR x2, Lf_spawned
    bl Lsame
    mov w23, w0
    cmn w0, #1
    cset w0, eq
    CHECK "a spawned mob is the same (the offset that differs)", x23
    ldr x9, [x21, #EN_AI]           ; and its AI looks as far
    mov x0, #1
    cbz x9, 5f
    ldr d0, [x9, #AI_FOLLOW]
    ldr d1, [x20, #EN_EXTRA]
    fcmp d0, d1
    cset w0, eq
    b 5f
4:  mov w0, #0
5:  CHECK "its follow range", x22
    ; a zombie that called for help: the chance has fallen, the loaded entry is out of date
    cbnz w22, 6f
    ldr d0, [x21, #EN_EXTRA+16]
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x21, #EN_EXTRA+16]
    str d0, [x20, #EN_EXTRA+16]
6:  add w22, w22, #1
    cmp w22, #SPAWNED
    b.lo 3b
    add w25, w25, #1
    cmp w25, #3
    b.lo 2b
    ADR x0, Llvl
    mov w1, #-2
    mov w2, #1
    CKCALL _entsave_unload
    LEAVE
.endif

; ---------------------------------------------------------------- a species that writes attributes itself

; as passive.s does for a horse
Lown_write:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x1
    PUTN int, "Before", 1
    LIST "attributes", T_COMPOUND, 2
    PUTS "id", "minecraft:movement_speed"
    DBL "base", 0x3fd0000000000000  ; 0.25
    CLOSE
    PUTS "id", "minecraft:max_health"
    DBL "base", 0x4036000000000000  ; 22
    CLOSE
    PUTN int, "After", 2
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
Ltags_own:
    TAGROW T_INT, "Before"
    TAGROW T_LIST, "attributes"
    TAGROW T_INT, "After"
    TAGROW T_LONG, "Kept"
    .byte 0
.text
.p2align 2
Lt_own:
    ENTER 208                       ; [sp] NW, [sp,#40] position, [sp,#48] NV, [sp,#96] NV, [sp,#144] NI
    CSTR x0, "cow"
    mov x1, #0
    adr x2, Lown_write
    mov w3, #0
    CKCALL _entsave_register_named
    mov x19, sp
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    PUTN int, "DataVersion", 5141
    mov w9, #32
    mov w10, #-94
    stp w9, w10, [sp, #40]
    mov x0, x19
    CSTR x1, "Position"
    add x2, sp, #40
    mov w3, #2
    bl _nbtw_ints
    LIST "Entities", T_COMPOUND, 1
    CSTR x20, "minecraft:cow"
    mov w21, #77
    bl Lbase
    LIST "attributes", T_COMPOUND, 3
    PUTS "id", "minecraft:movement_speed" ; out of date: the species writes its own
    DBL "base", 0x3ff0000000000000
    CLOSE
    PUTS "id", "minecraft:follow_range" ; nobody keeps a cow's: stays with its modifier
    DBL "base", 0x4030000000000000
    LIST "modifiers", T_COMPOUND, 1
    PUTS "id", "test:bonus"
    DBL "amount", 0x3fb0000000000000
    PUTS "operation", "add_multiplied_base"
    CLOSE
    CLOSE
    PUTS "id", "minecraft:max_health"
    DBL "base", 0x4024000000000000
    CLOSE
    PUTN long, "Kept", 5
    CLOSE
    CLOSE
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lput_record
    bl Lreopen
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    cmp w0, #1
    cset w0, eq
    CHECK "a cow", #0
    ADR x0, Llvl
    adr x1, 5f
    mov x2, #0
    bl _ent_each
    ADR x0, Llvl
    CKCALL _entsave_save_all
    CKCALL _entsave_flush
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov w1, #64
    bl Lrecord
    add x0, sp, #48
    CSTR x1, "minecraft:cow"
    bl Lentity
    CHECK "the cow is saved", #0
    add x0, sp, #48
    ADR x1, Ltags_own
    bl Ltypes
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "attributes"
    bl _nbtr_get
    ldr w9, [sp, #96+NV_COUNT]
    cmp w9, #3
    cset w0, eq
    CHECK "three attributes", x9
    add x0, sp, #144
    add x1, sp, #96
    bl _nbtr_iter
    mov w22, #0
1:  add x0, sp, #144
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "base"
    bl _nbtr_get
    add x0, sp, #96
    bl _nbtr_num
    ADR x9, Lown_want
    ldr d1, [x9, w22, uxtw #3]
    fcmp d0, d1
    cset w0, eq
    CHECK "attribute", x22
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "modifiers"
    bl _nbtr_get
    cmp w0, #0
    cset w9, ne
    cmp w22, #2
    cset w10, eq
    cmp w9, w10
    cset w0, eq
    CHECK "modifiers", x22
    add w22, w22, #1
    b 1b
3:  mov x0, x19
    bl _nbtw_free
    LEAVE
5:  mov w9, #9                      ; so that the record is written again
    str w9, [x0, #EN_FIRE]
    ret
.section __TEXT,__const
.p2align 3
Lown_want: .double 0.25, 22, 16
.text

; ---------------------------------------------------------------- the last one leaves

Lt_empty:
    ENTER
    bl Lreopen
    ADR x0, Llvl
    mov w1, #-1
    mov w2, #-2
    CKCALL _entsave_load
    ADR x0, Llvl
    bl _ent_clear
    ADR x0, Llvl
    CKCALL _entsave_save_all
    CKCALL _entsave_flush
    CSTR x0, "build/t_entsave/world/entities/r.-1.-1.mca"
    mov w1, #31+30*32
    bl Lrecord
    cmp w0, #0
    cset w0, eq
    CHECK "an empty chunk has no record", #0
    bl Lreopen
    ADR x0, Llvl
    mov w1, #-1
    mov w2, #-2
    CKCALL _entsave_load
    cmp w0, #0
    cset w0, eq
    CHECK "and loads empty", #0
    ADR x0, Llvl                    ; a chunk that never had anything writes no file
    mov w1, #64
    mov w2, #64
    CKCALL _entsave_load
    ADR x0, Llvl
    mov w1, #64
    mov w2, #64
    CKCALL _entsave_unload
    CKCALL _entsave_flush
    CSTR x0, "build/t_entsave/world/entities/r.2.2.mca"
    mov w1, #0
    bl _access
    cmp w0, #0
    cset w0, ne
    CHECK "no file for nothing", #0
    LEAVE

; ---------------------------------------------------------------- _entsave_tag: a name given in the game

; Lval(x0 NV *out, x1 key): a value of the writer in Ltagw
Lval:
    ENTER NV_SIZE
    mov x21, x0
    mov x22, x1
    ADR x9, Ltagw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    mov x2, x22
    bl _nbtr_get
    LEAVE
Lfreed_name:
    ADR x9, Lnfreed
    ldr x10, [x9]
    add x0, x0, x10
    str x0, [x9]
    ret
.macro SETTAG key, val                      ; on the entity in x20, the value under \val; 0 = take it away
.ifnc \val, 0
    add x0, sp, #0
    CSTR x1, "\val"
    bl Lval
    mov x2, sp
.else
    mov x2, #0
.endif
    mov x0, x20
    CSTR x1, "\key"
    CKCALL _entsave_tag
.endm
.macro HASTYPE key, t, what                 ; x20's tag has this type, NV at sp
    mov x0, x20
    CSTR x1, "\key"
    mov x2, sp
    bl _entsave_nbt
    cmp w0, #\t
    cset w0, eq
    CHECK "\what", #\t
.endm
.macro NAMEBITS v, what
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #16, #2
    cmp w9, #\v
    cset w0, eq
    CHECK "\what", x9
.endm
.macro FREED v, what
    ADR x9, Lnfreed
    ldr x9, [x9]
    cmp x9, #\v
    cset w0, eq
    CHECK "\what", x9
.endm
Lt_named:
    ENTER NV_SIZE*2
    bl Lreopen
    ADR x9, _entsave_name_free
    ADR x10, Lfreed_name
    str x10, [x9]
    ADR x19, Ltagw
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    PUTS "str", "Bob"
    PUTN byte, "yes", 1
    PUTN byte, "no", 0
    OPEN "comp"
    PUTS "text", "Hi"
    CLOSE
    LIST "list", T_INT, 2
    mov x0, x19
    mov x1, #0
    mov x2, #5
    bl _nbtw_int
    mov x0, x19
    mov x1, #0
    mov x2, #6
    bl _nbtw_int
    mov x0, x19
    CSTR x1, "ints"
    ADR x2, Lthree
    mov w3, #3
    bl _nbtw_ints
    CLOSE
    ADR x9, Lzombie
    ldr w1, [x9]
    ADR x0, Llvl
    fmov d0, #20.0
    fmov d1, #5.0
    fmov d2, #20.0
    bl _ent_spawn
    mov x20, x0
    ldr x23, [x0, #EN_UUID]
    CKCALL _entsave_name_slot
    cmp x0, #0
    cset w0, eq
    CHECK "a mob that spawned has no compound", #0
    SETTAG "CustomName", 0
    NAMEBITS 0, "taking away what is not there"
    SETTAG "CustomName", str
    HASTYPE "CustomName", T_STRING, "a name on a mob that never was loaded"
    mov x0, sp
    CSTR x1, "Bob"
    bl _nbtr_is
    CHECK "and it reads so", #0
    NAMEBITS 1, "it has a name"
    mov x0, x20
    CKCALL _entsave_name_slot
    cmp x0, #0
    cset w21, ne
    ldr x9, [x0]
    cmp x9, #0
    csel w21, w21, wzr, eq
    mov x10, #70
    str x10, [x0]
    mov w0, w21
    CHECK "an empty place for the converted name", #0
    SETTAG "CustomNameVisible", yes
    NAMEBITS 3, "and it is shown"
    FREED 70, "the converted name went back"
    SETTAG "CustomNameVisible", no
    NAMEBITS 1, "shown no longer"
    SETTAG "Kept", list
    SETTAG "Three", ints
    SETTAG "CustomName", comp
    HASTYPE "CustomName", T_COMPOUND, "another name in its place"
    HASTYPE "Three", T_INTS, "an array"
    ; a value out of the entity's own compound
    HASTYPE "Kept", T_LIST, "a list"
    mov x2, sp
    mov x0, x20
    CSTR x1, "Copy"
    CKCALL _entsave_tag
    mov w24, #0                     ; saved and loaded twice
1:  ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    ADR x0, Llvl
    mov w1, #1
    mov w2, #1
    CKCALL _entsave_load
    mov x0, x23
    bl Lfind
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "the named one is back", x24
    cbz x20, 9f
    NAMEBITS 1, "with its name"
    HASTYPE "CustomName", T_COMPOUND, "the whole component"
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "text"
    bl _nbtr_get
    add x0, sp, #NV_SIZE
    CSTR x1, "Hi"
    bl _nbtr_is
    CHECK "its text", #0
    HASTYPE "Copy", T_LIST, "the copied list"
    ldp w9, w10, [sp, #NV_COUNT]
    ldr x11, [sp]
    ldr w11, [x11, #4]
    rev w11, w11
    cmp w9, #2
    ccmp w10, #T_INT, #0, eq
    ccmp w11, #6, #0, eq
    cset w0, eq
    CHECK "two ints, 6 the last", x11
    HASTYPE "Three", T_INTS, "the array again"
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    cset w0, eq
    CHECK "of three", x9
    add w24, w24, #1
    cmp w24, #2
    b.lo 1b
    SETTAG "CustomName", 0
    NAMEBITS 0, "no name"
    HASTYPE "CustomName", 0, "nothing left of it"
    HASTYPE "Kept", T_LIST, "the rest stays"
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    ADR x0, Llvl
    mov w1, #1
    mov w2, #1
    CKCALL _entsave_load
    mov x0, x23
    bl Lfind
    mov x20, x0
    cbz x20, 9f
    NAMEBITS 0, "still none after loading"
    HASTYPE "Kept", T_LIST, "and still the rest"
9:  ADR x0, Llvl
    mov w1, #1
    mov w2, #1
    CKCALL _entsave_unload
    ADR x9, _entsave_name_free
    str xzr, [x9]
    ADR x0, Ltagw
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- damage

; a zombie saved in the middle of dying (Mob::alive is health above 0): it goes on dying, with its clock
Lt_dying:
    ENTER
    bl Lreopen
    ADR x9, Lzombie
    ldr w1, [x9]
    ADR x0, Llvl
    fmov d0, #20.0
    fmov d1, #5.0
    fmov d2, #20.0
    bl _ent_spawn
    ldr x23, [x0, #EN_UUID]
    str wzr, [x0, #EN_HEALTH]
    mov w9, #7
    str w9, [x0, #EN_DEATHTIME]
    ldr w9, [x0, #EN_FLAGS]
    bic w9, w9, #EF2_ALIVE
    str w9, [x0, #EN_FLAGS]
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    ADR x0, Llvl
    mov w1, #1
    mov w2, #1
    CKCALL _entsave_load
    mov x0, x23
    bl Lfind
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "the dying one is back", #0
    cbz x20, 9f
    ldr w9, [x20, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    cset w0, eq
    CHECK "and not alive", x9
    ldr w9, [x20, #EN_DEATHTIME]
    cmp w9, #7
    cset w0, eq
    CHECK "its clock", x9
9:  ADR x0, Llvl
    mov w1, #1
    mov w2, #1
    CKCALL _entsave_unload
    LEAVE

Lt_damaged:
    ENTER 32
    bl Lreopen
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    ldr w9, [x19, #64*4]
    rev w9, w9
    lsr w9, w9, #8
    add x9, x19, x9, lsl #12
    ldr w10, [x9, #40]              ; inside the compressed bytes
    mvn w10, w10
    str w10, [x9, #40]
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    mov x1, x19
    ldr x2, [sp]
    bl _rt_write_file
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_load
    cmn w0, #1
    cset w0, eq
    CHECK "a damaged record says so", #0
    ADR x0, Llvl
    ADR x9, Lzombie
    ldr w1, [x9]
    MOV64 x9, 0x4080440000000000
    fmov d0, x9
    fmov d1, #5.0
    MOV64 x9, 0xc097710000000000
    fmov d2, x9
    bl _ent_spawn
    ADR x0, Llvl
    mov w1, #32
    mov w2, #-94
    CKCALL _entsave_save
    cmn w0, #1
    cset w0, eq
    CHECK "nothing is saved over it", #0
    CKCALL _entsave_flush
    CSTR x0, "build/t_entsave/world/entities/r.1.-3.mca"
    add x1, sp, #8
    bl _rt_read_file
    mov x20, x0
    mov x1, x19
    ldp x2, x9, [sp]
    cmp x2, x9
    b.ne 1f
    bl _memcmp
    cmp w0, #0
1:  cset w0, eq
    CHECK "the file is untouched", #0
    mov x0, x19
    bl _free
    mov x0, x20
    bl _free
    LEAVE

; ---------------------------------------------------------------- a chunk whose entities were never loaded

; Lzat(w0 cx, w1 cz) -> EN*: a zombie in the middle of a chunk
Lzat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    lsl w0, w0, #4
    lsl w1, w1, #4
    add w0, w0, #8
    add w1, w1, #8
    scvtf d0, w0
    scvtf d2, w1
    fmov d1, #5.0
    ADR x0, Llvl
    ADR x9, Lzombie
    ldr w1, [x9]
    bl _ent_spawn
    ldp x29, x30, [sp], #16
    ret
Lt_unloaded:
    ENTER
    bl Lreopen
    mov w0, #3
    mov w1, #4
    bl Lzat
    ADR x0, Llvl
    CKCALL _entsave_save_all
    bl Lreopen
    mov w0, #3                      ; a second one goes in before the chunk's own are loaded
    mov w1, #4
    bl Lzat
    ADR x0, Llvl
    CKCALL _entsave_save_all
    CKCALL _entsave_flush
    ADR x0, Llvl
    mov w1, #3
    mov w2, #4
    CKCALL _entsave_load
    cmp w0, #1
    cset w0, eq
    CHECK "only the one that is not here yet appears", #0
    bl Lcount
    cmp w0, #2
    cset w0, eq
    CHECK "both live", #0
    ADR x0, Llvl
    mov w1, #3
    mov w2, #4
    CKCALL _entsave_unload
    bl Lcount
    cmp w0, #0
    cset w0, eq
    CHECK "unload takes them out", #0
    ADR x0, Llvl                    ; while the record still waits to be written
    mov w1, #3
    mov w2, #4
    CKCALL _entsave_load
    cmp w0, #2
    cset w0, eq
    CHECK "and load reads what waits", #0
    LEAVE

; ---------------------------------------------------------------- many chunks in one file, growing and shrinking

.set MANY, 40
Lt_many:
    ENTER 32
    bl Lreopen
    mov x0, sp
    mov x1, #99
    bl _lr_seed
    mov w19, #0
1:  mov x0, sp                      ; 40 rounds: a few zombies more or one chunk emptied
    mov w1, #6
    bl _lr_bound
    mov w20, w0
    mov x0, sp
    mov w1, #30
    bl _lr_bound
    add w21, w0, #1
2:  mov w0, w20
    mov w1, #9
    bl Lzat
    subs w21, w21, #1
    b.ne 2b
    ADR x0, Llvl
    CKCALL _entsave_save_all
    CKCALL _entsave_flush
    tst w19, #3
    b.ne 3f
    ADR x0, Llvl
    mov w1, w20
    mov w2, #9
    CKCALL _entsave_unload
    ADR x0, Llvl
    mov w1, w20
    mov w2, #9
    CKCALL _entsave_load
3:  add w19, w19, #1
    cmp w19, #MANY
    b.lo 1b
    bl Lcount
    mov w22, w0
    bl Lreopen
    mov w19, #0
    mov w23, #0
4:  ADR x0, Llvl
    mov w1, w19
    mov w2, #9
    CKCALL _entsave_load
    add w23, w23, w0
    add w19, w19, #1
    cmp w19, #6
    b.lo 4b
    cmp w22, w23
    cset w0, eq
    CHECK "every zombie is back", x23
    cmp w23, #300                   ; 40 rounds of 1..30
    cset w0, hi
    CHECK "and there were many", x23
    LEAVE

Lt_time:
    ENTER 32
    mov w9, #0                      ; the zombies of Lt_many are still here
    bl Lcount
    mov w19, w0
    ADR x0, Llvl
    adr x1, 5f
    mov x2, #0
    bl _ent_each
    bl _rt_time_ns
    mov x20, x0
    ADR x0, Llvl
    bl _entsave_save_all
    bl _rt_time_ns
    sub x21, x0, x20
    bl _entsave_flush
    bl _rt_time_ns
    sub x22, x0, x20
    sub x22, x22, x21
    udiv x21, x21, x19
    mov x9, #1000
    udiv x22, x22, x9
    stp x19, x21, [sp, #-32]!
    str x22, [sp, #16]
    CSTR x0, "  %d zombies in 6 chunks: %d ns each to encode, %d us to write\n"
    bl _printf
    add sp, sp, #32
    LEAVE
5:  mov w9, #1
    str w9, [x0, #EN_FIRE]
    ret
