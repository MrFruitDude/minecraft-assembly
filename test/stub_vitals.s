; What t_vitals.s and t_combat.s need around the two modules: the entity functions, recording their calls,
; and helpers that build enchanted stacks. Includes the lead's small level. The pack, items, NBT and JSON are
; the real modules.
.include "test/stub_level.s"

.zerofill __DATA,__bss,_sv_ents,8*8,4     ; EN*[8] that _ent_in_box answers with
.zerofill __DATA,__bss,_sv_nents,4,2
.zerofill __DATA,__bss,_sv_refuse,4,2     ; 1: _ent_hurt says no
.zerofill __DATA,__bss,_sv_hits,4,2       ; calls of _ent_hurt
.zerofill __DATA,__bss,_sv_hit,8*32,4     ; each: EN*, i32 type, f32 amount, attacker, spare
.zerofill __DATA,__bss,_sv_drops,4,2      ; calls of _ent_drop
.zerofill __DATA,__bss,_sv_drop,8*64,4    ; each: i32 item, i32 count
.zerofill __DATA,__bss,_sv_dropen,EN_SIZE,4
.globl _sv_ents, _sv_nents, _sv_refuse, _sv_hits, _sv_hit, _sv_drops, _sv_drop, _sv_dropen

; _sv_reset(): forgets every recorded call and entity
FN _sv_reset
    ADR x9, _sv_nents
    str wzr, [x9]
    ADR x9, _sv_refuse
    str wzr, [x9]
    ADR x9, _sv_hits
    str wzr, [x9]
    ADR x9, _sv_drops
    str wzr, [x9]
    ret

.ifndef REAL_ENT                    ; t_vitent.s links the real entity.s
; _ent_in_box(LVL*, box, EN **out, w3 cap) -> every entity in _sv_ents, whatever the box
FN _ent_in_box
    ADR x9, _sv_ents
    ADR x10, _sv_nents
    ldr w0, [x10]
    mov w11, #0
1:  cmp w11, w0
    b.hs 2f
    ldr x12, [x9, w11, uxtw #3]
    str x12, [x2, w11, uxtw #3]
    add w11, w11, #1
    b 1b
2:  ret

; _ent_hurt(EN*, w1 type, s0 amount, x2 attacker) -> 1 unless _sv_refuse
FN _ent_hurt
    ADR x9, _sv_hits
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, _sv_hit
    and w10, w10, #7
    add x9, x9, x10, lsl #5
    str x0, [x9]
    str w1, [x9, #8]
    str s0, [x9, #12]
    str x2, [x9, #16]
    ADR x9, _sv_refuse
    ldr w9, [x9]
    eor w0, w9, #1
    ret

.endif
.ifndef REAL_DROP                   ; and itement.s
; _ent_drop(LVL*, const SK*, d0, d1, d2) -> the same EN every time
FN _ent_drop
    ADR x9, _sv_drops
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #63
    ADR x9, _sv_drop
    ldr x11, [x1]
    str x11, [x9, w10, uxtw #3]
    ADR x0, _sv_dropen
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    ret
.endif

; _sv_ench(SK*, cstr enchantment, w2 level): the stack gets exactly this enchantment
FN _sv_ench
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    mov x0, sp
    mov x1, x20
    sxtw x2, w21
    bl _nbtw_int
    b 1f
; _sv_potion(SK*, cstr potion): the stack holds this potion
FN _sv_potion
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "potion"
    mov x2, x20
    bl _nbtw_string
1:  mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #64
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- the scene both tests play in: include after test.inc
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,foe,EN_SIZE,4
.zerofill __DATA,__bss,ei,EI_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4
.zerofill __DATA,__bss,sk,SK_SIZE,4

; x19 vt, x20 pl, x21 level, x22 iv throughout

.macro FK reg, value                ; f32 constant
    .section __TEXT,__literal4,4byte_literals
Lf\@: .float \value
    .text
    adrp x9, Lf\@@PAGE
    ldr \reg, [x9, Lf\@@PAGEOFF]
.endm
.macro DK reg, value
    .section __TEXT,__literal8,8byte_literals
Ld\@: .double \value
    .text
    adrp x9, Ld\@@PAGE
    ldr \reg, [x9, Ld\@@PAGEOFF]
.endm
.macro ISI name, off, want          ; an integer field of VT
    ldr w10, [x19, #\off]
    ldr w11, =\want
    cmp w10, w11
    cset w0, eq
    sxtw x10, w10
    CHECK "\name", x10
.endm
.macro ISF name, off, want          ; a float field, to 1e-5
    ldr s0, [x19, #\off]
    NEAR "\name", \want
.endm
.macro NEAR name, want              ; s0
    FK s1, \want
    fabd s1, s0, s1
    FK s2, 0.00001
    fcmp s1, s2
    cset w0, ls
    fmov w10, s0
    CHECK "\name", x10
.endm
.macro NEARD name, want             ; d0
    DK d1, \want
    fabd d1, d0, d1
    DK d2, 0.000001
    fcmp d1, d2
    cset w0, ls
    fmov x10, d0
    CHECK "\name", x10
.endm
.macro IS name, reg, want
    ldr w11, =\want
    cmp \reg, w11
    cset w0, eq
    mov w10, \reg
    sxtw x10, w10
    CHECK "\name", x10
.endm
.macro IS0 name, want               ; w0
    mov w12, w0
    IS "\name", w12, \want
.endm
.macro SETI off, value
    ldr w9, =\value
    str w9, [x19, #\off]
.endm
.macro SETF off, value
    FK s0, \value
    str s0, [x19, #\off]
.endm
.macro HURT type, amount, from=xzr
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    FK s0, \amount
    mov x2, \from
    CKCALL _vit_hurt
.endm
.macro EFF name, amp, dur, flags=6
    CSTR x0, "minecraft:\name"
    mov w1, #\amp
    ldr w2, =\dur
    mov w3, #\flags
    bl Addeffect
.endm
.macro AMP name                     ; -> w0
    CSTR x0, "minecraft:\name"
    bl _eff_find
    mov w1, w0
    mov x0, x19
    bl _vit_effect
.endm
.macro ITEM slot, name, count
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    mov w2, #\count
    add x0, x22, #(\slot*SK_SIZE)
    bl _item_set
.endm
.macro ENCH slot, name, level
    add x0, x22, #(\slot*SK_SIZE)
    CSTR x1, "minecraft:\name"
    mov w2, #\level
    bl _sv_ench
.endm
.macro BLOCK name, x, y, z
    CSTR x0, "minecraft:\name"
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl Setblock
.endm
.macro TICKS n
    mov w0, #\n
    bl Ticks
.endm
.macro FLAGS f
    mov w9, #(\f)
    str w9, [x20, #PL_FLAGS]
.endm
.macro POSY y
    DK d0, \y
    str d0, [x20, #PL_POS+8]
    str d0, [x20, #PL_PREV+8]
.endm
.macro DIFF n
    mov w9, #\n
    str w9, [x21, #LVL_DIFFICULTY]
.endm
.macro LAND state, dist
    CSTR x0, "minecraft:\state"
    bl _st_find
    mov w1, w0
    mov w2, #0
    mov w3, #59
    mov w4, #0
    mov x0, x19
    DK d0, \dist
    CKCALL _vit_land
.endm

.text
; Addeffect(x0 name, w1 amplifier, w2 duration, w3 flags) -> w0 of _vit_effect_add
Addeffect:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, ei
    str w1, [x9, #EI_AMP]
    stp w2, w3, [x9, #EI_DUR]
    bl _eff_find
    ADR x1, ei
    str w0, [x1]
    mov x0, x19
    CKCALL _vit_effect_add
    ldp x29, x30, [sp], #32
    ret
Setblock:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl _st_find
    mov w4, w0
    mov x0, x21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w5, #3
    bl _lvl_set
    mvn w0, w0                      ; -1: outside the small level, the block would be lost
    CHECK "block placed", x0
    ldp x29, x30, [sp], #32
    ret
; Ticks(w0): that many ticks without moving further: the previous position follows
Ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x23, [sp, #16]
    mov w23, w0
1:  mov x0, x19
    mov x1, x20
    mov x2, x21
    CKCALL _vit_tick
    ldp q0, q1, [x20]
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    stp d0, d1, [x20, #PL_PREV]
    str d2, [x20, #PL_PREV+16]
    subs w23, w23, #1
    b.ne 1b
    ldr x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Fresh(): a new player at (0.5, 60, 0.5) in empty air, empty pockets, normal difficulty
Fresh:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x23, [sp, #16]
    bl _stub_reset
    bl _sv_reset
    mov w23, #0
1:  add x0, x22, x23, lsl #5
    bl _item_clear
    add w23, w23, #1
    cmp w23, #41
    b.lo 1b
    str wzr, [x22, #IV_SELECTED]
    mov x0, x20
    mov w1, #0
    mov x2, #PL_SIZE
    bl _memset
    fmov d0, #0.5
    DK d1, 60.0
    stp d0, d1, [x20, #PL_POS]
    str d0, [x20, #PL_POS+16]
    stp d0, d1, [x20, #PL_PREV]
    str d0, [x20, #PL_PREV+16]
    FK s0, 1.62
    str s0, [x20, #PL_EYE]
    DIFF 2
    mov w0, #0
    bl _vit_rules
    mov x0, x20
    mov x1, x21
    mov x2, x22
    bl _vit_bind
    mov x0, x19
    mov x1, x20
    CKCALL _vit_respawn
    ldr x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Foe(d0 x, d1 z, w0 type name): a living attacker
Foe:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    ADR x0, foe
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    mov w10, #EF2_ALIVE
    str w10, [x9, #EN_FLAGS]
    ldp d0, d1, [sp, #16]
    str d0, [x9, #EN_POS]
    str d1, [x9, #EN_POS+16]
    DK d0, 60.0
    ADR x9, foe
    str d0, [x9, #EN_POS+8]
    FK s0, 20.0
    ADR x9, foe
    stp s0, s0, [x9, #EN_HEALTH]
    ldp x29, x30, [sp], #32
    ret

.macro BEGIN
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x23, x24, [sp, #16]
.endm
.macro END
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.endm

; ---------------------------------------------------------------- knockback
.ifndef REAL_ENT
; _ent_knockback(EN*, d0 power, d1 xd, d2 zd): stand-in for entity.s, away from (xd, zd), only the type's
; resistance. hw/living_motion.rs knockback
FN _ent_knockback
    ENTER 0
    mov x19, x0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    cbz x0, 1f
    ldr w9, [x19, #EN_TYPE]
    add x0, x0, x9, lsl #6          ; ET_SIZE = 64
    ldr s0, [x0, #ET_KBRES]
    fcvt d0, s0
    fmov d1, #1.0
    fsub d0, d1, d0
    fmul d8, d8, d0
1:  fcmp d8, #0.0
    b.le 9f
1:  fmul d0, d9, d9
    fmul d1, d10, d10
    fadd d0, d0, d1
    DK d1, 9.999999747378752e-06
    fcmp d0, d1
    b.pl 2f
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d9, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fsub d9, d9, d0
    DK d1, 0.01
    fmul d9, d9, d1
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d10, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fsub d10, d10, d0
    DK d1, 0.01
    fmul d10, d10, d1
    b 1b
2:  fsqrt d0, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    fmul d9, d9, d8
    fmul d10, d10, d8
    fmov d3, #2.0
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fdiv d0, d0, d3
    fsub d0, d0, d9
    fdiv d2, d2, d3
    fsub d2, d2, d10
    ldr w10, [x19, #EN_FLAGS]
    tbz w10, #1, 3f                  ; EF2_GROUND
    fdiv d1, d1, d3
    fadd d1, d1, d8
    DK d3, 0.4
    fmin d1, d3, d1
3:  stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
9:  LEAVE
.endif

; ---------------------------------------------------------------- Horizon's recordings
; Record(x0 path, w1 record size) -> x0 bytes, x1 end; x0 = 0 and a SKIP line when the file is not there.
; A size that is no multiple of the record is a failure.
Record:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x1, sp, #32
    bl _rt_read_file
    ldp x9, x10, [sp, #16]
    cbnz x0, 1f
    stp x9, xzr, [sp, #-16]!
    CSTR x0, "SKIP: no %s\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
    b 2f
1:  ldr x11, [sp, #32]
    str x0, [sp, #40]
    mov w10, w10
    udiv x12, x11, x10
    msub x12, x12, x10, x11
    cmp x12, #0
    cset w0, eq
    CHECK "whole records", x12
    ldr x0, [sp, #40]
    ldr x1, [sp, #32]
    add x1, x0, x1
2:  ldp x29, x30, [sp], #48
    ret
; Recording(x0 path, w1 record size, w2 how many): the same, and a SKIP line when the file has another layout: the
; recorder was rewritten once, with other layouts under the same names. Its first files are kept under build/t_vitals/first.
Recording:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    umull x9, w1, w2
    str x9, [sp, #24]
    mov w1, #1
    bl Record
    cbz x0, 2f
    sub x9, x1, x0
    ldr x10, [sp, #24]
    cmp x9, x10
    b.eq 2f
    ldr x9, [sp, #16]
    stp x9, xzr, [sp, #-16]!
    CSTR x0, "SKIP: %s has another layout\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
2:  ldp x29, x30, [sp], #32
    ret
; Unlock(x0 address, x1 bytes): the test may write there. The pack is mapped privately, so the file stays as it is.
Unlock:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    and x9, x0, #0x3fff
    sub x0, x0, x9
    add x1, x1, x9
    mov w2, #3
    bl _mprotect
    cmp w0, #0
    cset w0, eq
    CHECK "pack copy is writable", #0
    ldp x29, x30, [sp], #16
    ret
; Told(x0 format, x1, x2): what of a recording was compared
Told:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    stp x1, x2, [sp, #-16]!
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; the bits of a VT field or register against a field of the record at x23, index x25
.macro RECV name, vt, rec
    ldr w10, [x19, #\vt]
    ldr w11, [x23, #\rec]
    cmp w10, w11
    cset w0, eq
    CHECK "\name", x25
.endm
.macro RECS name, rec               ; s0
    fmov w10, s0
    ldr w11, [x23, #\rec]
    cmp w10, w11
    cset w0, eq
    CHECK "\name", x25
.endm
.macro PUT vt, rec
    ldr w9, [x23, #\rec]
    str w9, [x19, #\vt]
.endm

; entity.s's, without the boxes of frames and paintings: (const EN*, x1 f64 out[6])
.text
.p2align 2
.globl _ent_box
.weak_definition _ent_box
_ent_box:
    ldp s0, s1, [x0, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d6, d3, d0
    fsub d7, d5, d0
    fadd d3, d3, d0
    fadd d1, d4, d1
    fadd d5, d5, d0
    stp d6, d4, [x1]
    stp d7, d3, [x1, #16]
    stp d1, d5, [x1, #32]
    ret
