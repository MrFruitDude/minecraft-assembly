; Spears: what holding the use button does with one (KineticWeapon: everything along the view is stabbed when the speed
; allows it), the jab of a left click (PiercingWeapon) with Lunge, and the mobs that charge with one. How a spear looks
; is entmodel.s's. The manual is docs/PARITY-spear.md.
; Ported from reference/horizon crates/horizon-client/src: spear.rs, game/items/spear.rs, spear_dragon.rs,
; enchant_effects.rs (post_piercing_attack), mobs/spear_use.rs. Everything runs on the main thread.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.include "stats.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; KN: one kind of spear, in ticks and blocks per second
.set KN_DELAY, 0        ; i32 ticks until the first stab
.set KN_MULT, 4         ; f32 damage for each block per second
.set KN_DIS, 8          ; i32 ticks and f32 speed of the attacker: throws a rider off
.set KN_PUSH, 16        ; the same: knocks back
.set KN_HURT, 24        ; the same, but the speed is relative to the target: damages
.set KN_SIZE, 32
.set NSPEARS, 7
.set CONTACT, 10        ; ticks until the same target can be stabbed again
.set FEEDBACK, 10       ; HIT_FEEDBACK_TICKS

; SQ: a stab's way
.set SQ_LVL, 0
.set SQ_EYE, 8          ; f64[3]
.set SQ_LOOK, 32        ; f64[3] unit
.set SQ_MOVE, 56        ; f64[3] what the attacker moves by itself: the reach grows with it
.set SQ_MIN, 80         ; f32 reach
.set SQ_MAX, 84
.set SQ_MARGIN, 88      ; f32
.set SQ_FROM, 96        ; f64[3] from here
.set SQ_TO, 120         ; f64[3] to there
.set SQ_BOX, 144        ; f64[6] what lies outside cannot be met
.set SQ_T1, 192         ; scratch
.set SQ_T2, 216
.set SQ_RH, 240         ; RH of explode.s, its place comes first
.set SQ_GROWN, 288      ; f64[6]
.set SQ_SIZE, 336

; SPS: what the player's use remembers. Its place is in itemuse.s's Liu, which a guest's turn exchanges
.set SPS_FELT, 0        ; i64 game time of the last jolt + 1, 0 = none
.set SPS_N, 8           ; u32 entries
.set SPS_LIST, 16       ; {i32 entity, u32 1 = living, i64 game time}
.set SPS_CAP, 32
.set SPS_SIZE, SPS_LIST + 16*SPS_CAP

; Lq: ids and values, once
.set Q_READY, 0
.set Q_ITEM, 4          ; i32[NSPEARS]
.set Q_DMG, 32
.set Q_CRYSTAL, 36
.set Q_REDIR, 40        ; tags
.set Q_KEEP, 44
.set Q_SND, 48          ; i32[7] QS_*
.set Q_PLAYER, 76
.set Q_HORSE, 80
.set Q_CAMEL, 84
.set Q_KNOCK, 88        ; f32[2] of the enchantment: base, per level above the first
.set Q_FIRE, 96
.set Q_NLUNGE, 104
.set Q_SIZE, 112
.set QS_USE, 0          ; + 1 for wood
.set QS_HIT, 2
.set QS_JAB, 4
.set QS_NODAMAGE, 6
.zerofill __DATA,__bss,Lq,Q_SIZE,3
.zerofill __DATA,__bss,Lkn,KN_SIZE*NSPEARS,3

; LG: one effect of Lunge
.set LG_KIND, 0         ; u32 1 wear, 2 exhaustion, 3 impulse, 4 sound
.set LG_VAL, 4          ; f32[2] base, per level above the first
.set LG_SND, 12         ; i32[3]
.set LG_VOL, 24         ; f32 volume, pitch
.set LG_DIR, 32         ; f64[3]
.set LG_SCALE, 56       ; f64[3]
.set LG_SIZE, 80
.set NLUNGE, 8
.zerofill __DATA,__bss,Llunge,LG_SIZE*NLUNGE,3

; Lc: the player's stab in progress: the four pointers of itemuse.s's Liu, then
.set C_PL, 0
.set C_LVL, 8
.set C_VT, 16
.set C_IV, 24
.set C_SK, 32           ; SK* it is done with
.set C_SCALE, 40        ; f32 attack strength that scales it, negative = it does not
.set C_SIZE, 48
.zerofill __DATA,__bss,Lc,C_SIZE,3
.set MAXFOUND, 128
.zerofill __DATA,__bss,Lfound,8*MAXFOUND,3

; whom the mobs stabbed: {i32 mob, i32 target, i64 game time}. Older than CONTACT it means nothing, so a ring is enough
.set NMEM, 256
.zerofill __DATA,__bss,Lmem,16*NMEM,3
.zerofill __DATA,__bss,Lmemat,4,2
.set MEM_FELT, -2       ; as the target: the mob's own jolt

.set EQ_MAIN, EN_EQUIP
.set AT_ATTACK, 2       ; vitals.s
.set NV_SIZE, 48        ; nbt.s
.set OW_HIT, 24         ; passive.s: whom the player struck last: EN*, i32 its id
.set ITX_WEAPON, 57     ; u8 item_damage_per_attack (tools/pack/build.py)
.ifndef PLAYER_ID
.set PLAYER_ID, 0x7fffffff
.endif

.macro NAME text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
; three doubles
.macro LD3 a, b, c, base, off
    ldr \a, [\base, #\off]
    ldr \b, [\base, #\off + 8]
    ldr \c, [\base, #\off + 16]
.endm
.macro ST3 a, b, c, base, off
    str \a, [\base, #\off]
    str \b, [\base, #\off + 8]
    str \c, [\base, #\off + 16]
.endm
.set F_RAD, 0x3c8efa35          ; 0.017453292f
.set F_0_3, 0x3e99999a

.section __TEXT,__const
.p2align 3
Lk04:     .double 0.4
Lk04f:    .double 0.4000000059604645    ; 0.4f
Lk06:     .double 0.6
Lk02f:    .double 0.20000000298023224   ; 0.2f
Lk14f:    .double 1.399999976158142     ; 1.4f
; spear.rs Kinetic::of: damage multiplier, delay, then time and speed of dismounting, knockback, damage. Seconds
.p2align 2
Lkinds:
    .single 0.7,   0.75, 5.0, 14.0, 10.0, 5.1, 15.0,  4.6   ; wooden
    .single 0.82,  0.7,  4.5, 13.0, 9.0,  5.1, 13.75, 4.6   ; stone
    .single 0.82,  0.65, 4.0, 12.0, 8.25, 5.1, 12.5,  4.6   ; copper
    .single 0.95,  0.6,  2.5, 11.0, 6.75, 5.1, 11.25, 4.6   ; iron
    .single 0.7,   0.7,  3.5, 13.0, 8.5,  5.1, 13.75, 4.6   ; golden
    .single 1.075, 0.5,  3.0, 10.0, 6.5,  5.1, 10.0,  4.6   ; diamond
    .single 1.2,   0.4,  2.5, 9.0,  5.5,  5.1, 8.75,  4.6   ; netherite

.section __DATA,__const
.p2align 3
Lnames:
    NAME "minecraft:wooden_spear"
    NAME "minecraft:stone_spear"
    NAME "minecraft:copper_spear"
    NAME "minecraft:iron_spear"
    NAME "minecraft:golden_spear"
    NAME "minecraft:diamond_spear"
    NAME "minecraft:netherite_spear"
Lsounds:
    NAME "minecraft:item.spear.use"
    NAME "minecraft:item.spear_wood.use"
    NAME "minecraft:item.spear.hit"
    NAME "minecraft:item.spear_wood.hit"
    NAME "minecraft:item.spear.attack"
    NAME "minecraft:item.spear_wood.attack"
    NAME "minecraft:entity.player.attack.nodamage"
    .quad 0
Leffects:                               ; LG_KIND - 1
    NAME "minecraft:change_item_damage"
    NAME "minecraft:apply_exhaustion"
    NAME "minecraft:apply_impulse"
    NAME "minecraft:play_sound"
    .quad 0

.text
.p2align 2
; ================================================================ setup

; _spear_init(): ids and what the pack says about the enchantments. After _pack_open; safe to repeat
FN _spear_init
    ENTER
    ADR x28, Lq
    ldr w9, [x28, #Q_READY]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x28, #Q_READY]
    ADR x19, Lnames
    ADR x20, Lkinds
    ADR x21, Lkn
    mov w22, #0
    fmov s8, #20.0
1:  ldr x0, [x19, w22, uxtw #3]
    bl _item_find
    add x9, x28, #Q_ITEM
    str w0, [x9, w22, uxtw #2]
    ldp s0, s1, [x20], #8               ; multiplier, delay
    fmul s1, s1, s8
    fcvtzs w9, s1
    str w9, [x21, #KN_DELAY]
    str s0, [x21, #KN_MULT]
    add x10, x21, #KN_DIS
    mov w11, #3
2:  ldp s0, s1, [x20], #8               ; time, speed
    fmul s0, s0, s8
    fcvtzs w9, s0
    str w9, [x10], #4
    str s1, [x10], #4
    subs w11, w11, #1
    b.ne 2b
    add x21, x21, #KN_SIZE
    add w22, w22, #1
    cmp w22, #NSPEARS
    b.lo 1b
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:spear"
    bl _reg_find
    str w0, [x28, #Q_DMG]
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    str w0, [x28, #Q_CRYSTAL]
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x28, #Q_PLAYER]
    CSTR x0, "minecraft:zombie_horse"
    bl _ent_find
    str w0, [x28, #Q_HORSE]
    CSTR x0, "minecraft:camel_husk"
    bl _ent_find
    str w0, [x28, #Q_CAMEL]
    mov w0, #2
    CSTR x1, "minecraft:redirectable_projectile"
    bl _tag_find
    str w0, [x28, #Q_REDIR]
    mov w0, #2
    CSTR x1, "minecraft:cannot_be_dismounted_by_item_usage"
    bl _tag_find
    str w0, [x28, #Q_KEEP]
    ADR x19, Lsounds
    add x20, x28, #Q_SND
3:  ldr x0, [x19], #8
    cbz x0, 4f
    bl _snd_find
    str w0, [x20], #4
    b 3b
4:  CSTR x0, "enchantment/knockback"
    CSTR x1, "effects|minecraft:knockback|0|effect|value"
    add x2, x28, #Q_KNOCK
    bl Lvalue_of
    CSTR x0, "enchantment/fire_aspect"
    CSTR x1, "effects|minecraft:post_attack|0|effect|duration"
    add x2, x28, #Q_FIRE
    bl Lvalue_of
    bl Lread_lunge
9:  LEAVE

; Lvalue_of(cstr file, cstr path, f32 out[2])
Lvalue_of:
    ENTER 16
    mov x20, x1
    mov x21, x2
    mov x1, sp
    bl _json_file
    ldr x1, [sp]
    mov x2, x20
    mov x3, x21
    bl Lvalue
    LEAVE

; Lnumber(x0 text, x1 its length, cstr path) -> w0 1 and d0 when a number is there
Lnumber:
    ENTER JV_SIZE + 40
    movi d8, #0
    cbz x0, 8f
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 8f
    ldp x1, x2, [sp, #JV_PTR]
    cmp x2, #30
    b.hi 8f
    add x0, sp, #JV_SIZE
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #JV_SIZE
    mov x1, #0
    bl _strtod
    mov w0, #1
    LEAVE
8:  mov w0, #0
    movi d0, #0
    LEAVE

; Lpath(char out[128], cstr path, cstr more) : out = path|more
.macro PATH more, val
    sub sp, sp, #16
    mov x9, x\val
    str x9, [sp, #8]
    str x21, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "\more"
    bl _snprintf
    add sp, sp, #16
.endm
; Lvalue(x0 text, x1 its length, cstr path, f32 out[2]): a value by level: a number, or a base and what each further
; level adds
Lvalue:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    bl Lnumber
    cbz w0, 1f
    fcvt s0, d0
    str s0, [x22]
    str wzr, [x22, #4]
    LEAVE
1:  PATH "%s|base", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    fcvt s0, d0
    str s0, [x22]
    PATH "%s|per_level_above_first", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    fcvt s0, d0
    str s0, [x22, #4]
    LEAVE

; Lby_level(x0 f32[2], w1 level) -> s0, 0 for level 0. Leaf
Lby_level:
    movi d0, #0
    cmp w1, #0
    b.le 1f
    ldp s0, s1, [x0]
    sub w1, w1, #1
    scvtf s2, w1
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  ret

; Lread_lunge(): the effects of Lunge after a jab: one, or a list under all_of
Lread_lunge:
    ENTER 128 + 128 + JV_SIZE + 8 + 16
.set RL_PATH, 128                       ; the effect's own path
.set RL_JV, 256
.set RL_LEN, RL_JV + JV_SIZE
    CSTR x0, "enchantment/lunge"
    add x1, sp, #RL_LEN
    bl _json_file
    cbz x0, 9f
    mov x19, x0
    ldr x20, [sp, #RL_LEN]
    ADR x28, Lq
    ADR x27, Llunge
    mov w26, #0                         ; entry of the list
    mov w25, #0                         ; how many are kept
1:  mov w9, w26
    sub sp, sp, #16
    str x9, [sp]
    add x0, sp, #16 + RL_PATH
    mov x1, #128
    CSTR x2, "effects|minecraft:post_piercing_attack|0|effect|effects|%d"
    bl _snprintf
    add sp, sp, #16
    add x21, sp, #RL_PATH
    bl Lone
    cbnz w0, 2f
    cbnz w26, 8f
    CSTR x21, "effects|minecraft:post_piercing_attack|0|effect"
    bl Lone                             ; no list
    cbz w0, 8f
    mov w26, #NLUNGE
2:  add w26, w26, #1
    cmp w25, #NLUNGE
    ccmp w26, #NLUNGE, #0, lo
    b.lo 1b
8:  str w25, [x28, #Q_NLUNGE]
9:  LEAVE

; Lone(x19 text, x20 length, x21 path, x27 LG*, w25 count; sp of the caller: 128 bytes) -> w0 1 when an effect is
; there. x27 and w25 go on when it is one we know
Lone:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    sub sp, sp, #160
    PATH "%s|type", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    add x3, sp, #128
    bl _json_find
    cmp w0, #1
    mov w0, #0
    b.ne 9f
    ADR x22, Leffects
    mov w23, #0
1:  ldr x0, [x22, w23, uxtw #3]
    cbz x0, 8f
    add w23, w23, #1
    ldp x1, x2, [sp, #128 + JV_PTR]
    ldrb w9, [x0, x2]
    cbnz w9, 1b
    bl _strncmp
    cbnz w0, 1b
    str w23, [x27, #LG_KIND]
    cmp w23, #3
    b.eq 3f
    b.hi 4f
    PATH "%s|amount", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    add x3, x27, #LG_VAL
    bl Lvalue
    b 7f
3:  PATH "%s|magnitude", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    add x3, x27, #LG_VAL
    bl Lvalue
    mov x22, #0
31: PATH "%s|direction|%d", 22
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    add x9, x27, #LG_DIR
    str d0, [x9, x22, lsl #3]
    PATH "%s|coordinate_scale|%d", 22
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    add x9, x27, #LG_SCALE
    str d0, [x9, x22, lsl #3]
    add x22, x22, #1
    cmp x22, #3
    b.lo 31b
    b 7f
4:  mov x22, #0
41: PATH "%s|sound|%d", 22              ; one for each level, or a single name
    bl Lsound_name
    cbnz w0, 42f
    PATH "%s|sound", 22
    bl Lsound_name
    cbnz w0, 42f
    sub x9, x22, #1                     ; beyond the last the last
    add x10, x27, #LG_SND
    mov w1, #-1
    cbz x22, 42f
    ldr w1, [x10, x9, lsl #2]
42: add x10, x27, #LG_SND
    str w1, [x10, x22, lsl #2]
    add x22, x22, #1
    cmp x22, #3
    b.lo 41b
    fmov s0, #1.0
    stp s0, s0, [x27, #LG_VOL]
    PATH "%s|volume", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    cbz w0, 43f
    fcvt s0, d0
    str s0, [x27, #LG_VOL]
43: PATH "%s|pitch", 21
    mov x0, x19
    mov x1, x20
    mov x2, sp
    bl Lnumber
    cbz w0, 7f
    fcvt s0, d0
    str s0, [x27, #LG_VOL + 4]
7:  add x27, x27, #LG_SIZE
    add w25, w25, #1
8:  mov w0, #1
9:  mov sp, x29
    ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsound_name(x19 text, x20 length, the path at the caller's sp) -> w0 1 and w1 the sound of that name
Lsound_name:
    mov x2, sp
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    mov x0, x19
    mov x1, x20
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #16 + JV_TYPE]
    cmp w9, #'s'
    b.ne 8f
    ldp x1, x2, [sp, #16 + JV_PTR]
    cmp x2, #80
    b.hs 8f
    add x0, sp, #40
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #40
    bl _snd_find
    mov w1, w0
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #128
    ret

; _spear_of(const SK* or 0) -> KN* or 0: the spear it is. Leaf, x9-x12
FN _spear_of
    cbz x0, 3f
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w10, #0
    b.le 3f
    cbz w9, 3f
    ADR x11, Lq + Q_ITEM
    mov w12, #0
1:  ldr w10, [x11, w12, uxtw #2]
    cmp w9, w10
    b.eq 2f
    add w12, w12, #1
    cmp w12, #NSPEARS
    b.lo 1b
3:  mov x0, #0
    ret
2:  ADR x0, Lkn
    add x0, x0, x12, lsl #5
    ret

; Lspear_snd(x0 KN*, w1 QS_USE, QS_HIT or QS_JAB) -> w1 the sound of this kind. Leaf
Lspear_snd:
    ADR x9, Lkn
    cmp x0, x9
    cinc w1, w1, eq                     ; the wooden one is the first
    ADR x9, Lq + Q_SND
    ldr w1, [x9, w1, uxtw #2]
    ret

; ================================================================ who is met: spear.rs hits_in_reach, hits_along

; _spear_reach(SQ*, const SK*, w2 0 a mob, 1 a player, 3 one in creative mode): SQ_MIN, SQ_MAX and SQ_MARGIN. The
; stack's own attack_range replaces a spear's, and without any it is the plain reach. AttackRange, mob_reach
FN _spear_reach
    ENTER 2*NV_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, x1
    CSTR x1, "minecraft:attack_range"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10                         ; TAG_COMPOUND
    b.eq 3f
    mov x0, x20
    CSTR x1, "!minecraft:attack_range"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 2f
    fmov s0, #2.0                       ; spear.rs REACH
    fmov s1, #4.5
    fmov s2, #6.5
    tst w21, #2
    fcsel s1, s2, s1, ne
    fmov s2, #0.125
    fmov s3, #0.5
    tbnz w21, #0, 1f
    fmul s0, s0, s3
    fmul s1, s1, s3
1:  stp s0, s1, [x19, #SQ_MIN]
    str s2, [x19, #SQ_MARGIN]
    LEAVE
2:  movi d0, #0                         ; AttackRange.defaultFor
    movi d2, #0
    fmov s1, #3.0
    fmov s3, #5.0
    tst w21, #2
    fcsel s1, s3, s1, ne
    b 1b
.macro FIELD name, def
    fmov s0, \def
    CSTR x0, "\name"
    bl Lfield
.endm
3:  movi d9, #0
    fmov s10, #3.0
    fmov s11, #5.0
    fmov s12, #1.0
    tbnz w21, #1, 4f
    FIELD "min_reach", s9
    fmov s8, s0
    FIELD "max_reach", s10
    b 5f
4:  FIELD "min_creative_reach", s9
    fmov s8, s0
    FIELD "max_creative_reach", s11
5:  fmov s10, s0
    LITS s0, F_0_3
    fmov s9, s0
    FIELD "hitbox_margin", s9
    fmov s9, s0
    tbnz w21, #0, 6f
    FIELD "mob_factor", s12
    fmul s8, s8, s0
    fmul s10, s10, s0
6:  stp s8, s10, [x19, #SQ_MIN]
    str s9, [x19, #SQ_MARGIN]
    LEAVE
; Lfield(cstr key, s0 else; the caller's sp: NV compound, NV scratch) -> s0
Lfield:
    mov x1, sp
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    mov x2, x0
    add x0, x1, #NV_SIZE
    str x0, [sp, #24]
    bl _nbtr_get
    sub w0, w0, #1                      ; a byte to a double
    cmp w0, #6
    ldr s0, [sp, #16]
    b.hs 1f
    ldr x0, [sp, #24]
    bl _nbtr_num
    fcvt s0, d0
1:  ldp x29, x30, [sp], #32
    ret

; Ldist2(x0 f64 a[3], x1 f64 b[3]) -> d0. Leaf, d0-d5
Ldist2:
    LD3 d0, d1, d2, x0, 0
    LD3 d3, d4, d5, x1, 0
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; _spear_ray(SQ*) -> w0 1 with SQ_FROM, SQ_TO and SQ_BOX, 0 when a block nearer than the least reach takes the stab
FN _spear_ray
    ENTER
    mov x19, x0
    LD3 d8, d9, d10, x19, SQ_EYE
    LD3 d11, d12, d13, x19, SQ_LOOK
    ldr s0, [x19, #SQ_MIN]
    fcvt d0, s0
    fmul d1, d11, d0
    fmul d2, d12, d0
    fmul d3, d13, d0
    fadd d1, d8, d1
    fadd d2, d9, d2
    fadd d3, d10, d3
    ST3 d1, d2, d3, x19, SQ_FROM
    LD3 d1, d2, d3, x19, SQ_MOVE
    fmul d1, d1, d11
    fmul d2, d2, d12
    fmul d3, d3, d13
    fadd d1, d1, d2
    fadd d1, d1, d3
    movi d2, #0
    fmaxnm d1, d1, d2
    ldr s0, [x19, #SQ_MAX]
    fcvt d0, s0
    fadd d0, d0, d1
    fmul d1, d11, d0
    fmul d2, d12, d0
    fmul d3, d13, d0
    fadd d1, d8, d1
    fadd d2, d9, d2
    fadd d3, d10, d3
    ST3 d1, d2, d3, x19, SQ_TO
    ldr x0, [x19, #SQ_LVL]
    add x1, x19, #SQ_EYE
    add x2, x19, #SQ_TO
    add x3, x19, #SQ_RH
    bl _xpl_ray
    cbz w0, 1f
    LD3 d0, d1, d2, x19, SQ_RH
    ST3 d0, d1, d2, x19, SQ_TO
    add x0, x19, #SQ_EYE
    add x1, x19, #SQ_TO
    bl Ldist2
    fmov d8, d0
    add x0, x19, #SQ_EYE
    add x1, x19, #SQ_FROM
    bl Ldist2
    fcmp d8, d0
    mov w0, #0
    b.mi 9f
1:  LD3 d0, d1, d2, x19, SQ_FROM
    LD3 d3, d4, d5, x19, SQ_TO
    fmov d6, #1.0                       ; more than any margin a stack is likely to ask for
    ldr s7, [x19, #SQ_MARGIN]
    fcvt d7, s7
    fmaxnm d6, d6, d7
    fminnm d16, d0, d3
    fminnm d17, d1, d4
    fminnm d18, d2, d5
    fmaxnm d19, d0, d3
    fmaxnm d20, d1, d4
    fmaxnm d21, d2, d5
    fsub d16, d16, d6
    fsub d17, d17, d6
    fsub d18, d18, d6
    fadd d19, d19, d6
    fadd d20, d20, d6
    fadd d21, d21, d6
    ST3 d16, d17, d18, x19, SQ_BOX
    ST3 d19, d20, d21, x19, SQ_BOX + 24
    mov w0, #1
9:  LEAVE

; _spear_meets(SQ*, const f64 box[6]) -> w0 1 when the way of _spear_ray meets the box, or comes within the margin of
; it with no block between
FN _spear_meets
    ENTER
    mov x19, x0
    mov x20, x1
    LD3 d0, d1, d2, x19, SQ_FROM
    LD3 d3, d4, d5, x20, 0
    LD3 d6, d7, d16, x20, 24
    fcmp d0, d3
    fccmp d1, d4, #8, ge
    fccmp d2, d5, #8, ge
    b.lt 1f
    fcmp d0, d6
    b.pl 1f
    fcmp d1, d7
    b.pl 1f
    fcmp d2, d16
    b.mi 8f                             ; it begins inside
1:  mov x0, x20
    add x1, x19, #SQ_FROM
    add x2, x19, #SQ_TO
    add x3, x19, #SQ_T1
    bl _aabb_clip
    tbz w0, #31, 8f
    ldr s0, [x19, #SQ_MARGIN]
    fcmp s0, #0.0
    b.le 7f
    fcvt d0, s0
    LD3 d1, d2, d3, x20, 0
    LD3 d4, d5, d6, x20, 24
    fsub d16, d1, d0
    fsub d17, d2, d0
    fsub d18, d3, d0
    fadd d19, d4, d0
    fadd d20, d5, d0
    fadd d21, d6, d0
    ST3 d16, d17, d18, x19, SQ_GROWN
    ST3 d19, d20, d21, x19, SQ_GROWN + 24
    fmov d7, #0.5
    fadd d1, d1, d4
    fadd d2, d2, d5
    fadd d3, d3, d6
    fmul d1, d1, d7
    fmul d2, d2, d7
    fmul d3, d3, d7
    ST3 d1, d2, d3, x19, SQ_T2          ; the middle
    add x0, x19, #SQ_GROWN
    add x1, x19, #SQ_FROM
    add x2, x19, #SQ_TO
    add x3, x19, #SQ_T1
    bl _aabb_clip
    tbnz w0, #31, 7f
    ldr x0, [x19, #SQ_LVL]
    add x1, x19, #SQ_T1
    add x2, x19, #SQ_T2
    add x3, x19, #SQ_RH
    bl _xpl_ray
    cbz w0, 2f
    LD3 d0, d1, d2, x19, SQ_RH
    ST3 d0, d1, d2, x19, SQ_T2
2:  mov x0, x20
    add x1, x19, #SQ_T1
    add x2, x19, #SQ_T2
    add x3, x19, #SQ_T1
    bl _aabb_clip
    tbz w0, #31, 8f
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; Lroot(EN*) -> EN*: the living thing at the bottom of what it rides, itself when it rides nothing or a boat
Lroot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _veh_root
    cbz w0, 1f
    bl _ent_by_id
    cbz x0, 1f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 2f
1:  ldr x0, [sp, #16]
2:  ldp x29, x30, [sp], #32
    ret

; Lspeed(EN*) -> d0 d1 d2 blocks per second of it or of what carries it: KineticWeapon.getMotion
Lspeed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lroot
    LD3 d0, d1, d2, x0, EN_POS
    LD3 d3, d4, d5, x0, EN_PREV
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    ldp x29, x30, [sp], #16
; Lby20(d0 d1 d2) -> the same, per second. Leaf, d3
Lby20:
    fmov d3, #20.0
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    ret

; Ldot(x0 f64 v[3]; d0 d1 d2) -> d0. Leaf, d3-d5
Ldot:
    LD3 d3, d4, d5, x0, 0
    fmul d0, d3, d0
    fmul d1, d4, d1
    fmul d2, d5, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; Lwhat(x0 KN*, w1 ticks since the delay, d0 attacker's speed, d1 speed relative to the target, d2 factor) -> w0 bits: 1 damages,
; 2 knocks back, 4 throws off. KineticWeapon.Condition.test. Leaf
Lwhat:
    mov w2, #0
    ldr w9, [x0, #KN_HURT]
    ldr s3, [x0, #KN_HURT + 4]
    fcvt d3, s3
    fmul d3, d3, d2
    cmp w1, w9
    b.gt 1f
    fcmp d1, d3
    b.lt 1f
    orr w2, w2, #1
1:  ldr w9, [x0, #KN_PUSH]
    ldr s3, [x0, #KN_PUSH + 4]
    fcvt d3, s3
    fmul d3, d3, d2
    cmp w1, w9
    b.gt 2f
    fcmp d0, d3
    b.lt 2f
    orr w2, w2, #2
2:  ldr w9, [x0, #KN_DIS]
    ldr s3, [x0, #KN_DIS + 4]
    fcvt d3, s3
    fmul d3, d3, d2
    cmp w1, w9
    b.gt 3f
    fcmp d0, d3
    b.lt 3f
    orr w2, w2, #4
3:  mov w0, w2
    ret

; ================================================================ the player

; Lat_player(x28 Lc, w1 sound): at the feet, volume and pitch 1
Lat_player:
    tbnz w1, #31, 1f
    ldp x9, x0, [x28, #C_PL]
    cbz x0, 1f
    LD3 d0, d1, d2, x9, PL_POS
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
1:  ret

; Lbegin(x0 the four pointers of Liu, w1 hand) -> x28 Lc, x0 KN* of the spear in that hand or 0
Lbegin:
    ADR x28, Lc
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    stp x9, x10, [x28, #C_PL]
    stp x11, x12, [x28, #C_VT]
    ldr w9, [x12, #IV_SELECTED]
    add x9, x12, x9, lsl #5
    add x10, x12, #40*SK_SIZE
    cmp w1, #0
    csel x0, x9, x10, eq
    str x0, [x28, #C_SK]
    b _spear_of

; _spear_use(SPS*, x1 the four pointers of Liu, w2 hand) : the use begins: nobody is stabbed yet, and it is heard
FN _spear_use
    ENTER
    mov x19, x0
    str wzr, [x19, #SPS_N]
    mov x0, x1
    mov w1, w2
    bl Lbegin
    cbz x0, 9f
    mov w1, #QS_USE
    bl Lspear_snd
    bl Lat_player
9:  LEAVE

; Lway(x0 SQ*, x28 Lc) -> w0 how many the player's stab meets, in Lfound. stab_targets
Lway:
    ENTER 48
    mov x19, x0
    ldp x20, x9, [x28, #C_PL]
    str x9, [x19, #SQ_LVL]
    LD3 d0, d1, d2, x20, PL_POS
    LD3 d3, d4, d5, x20, PL_PREV
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    ST3 d3, d4, d5, x19, SQ_MOVE
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ST3 d0, d1, d2, x19, SQ_EYE
    add x0, x19, #SQ_LOOK
    ldr s0, [x20, #PL_PITCH]
    ldr s1, [x20, #PL_YAW]
    bl _jm_look
    mov x0, x19
    ldr x1, [x28, #C_SK]
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_CREATIVE
    mov w2, #1
    mov w9, #3
    csel w2, w9, w2, eq
    bl _spear_reach
    mov x0, x19
    bl _spear_ray
    cbz w0, 9f
    ldr x0, [x19, #SQ_LVL]
    add x1, x19, #SQ_BOX
    ADR x2, Lfound
    mov w3, #MAXFOUND
    mov w4, #1                          ; the parts of a dragon in its place
    bl _drg_in_box
    mov w21, w0
    ADR x22, Lfound                     ; read
    mov x23, x22                        ; write
1:  cbz w21, 2f
    sub w21, w21, #1
    ldr x24, [x22], #8
    mov x0, x24
    bl Lcan_hit
    cbz w0, 1b
    mov x0, x24
    mov x1, sp
    bl _ent_box
    mov x0, x19
    mov x1, sp
    bl _spear_meets
    cbz w0, 1b
    str x24, [x23], #8
    b 1b
2:  ADR x9, Lfound
    sub x0, x23, x9
    lsr x0, x0, #3
9:  LEAVE

; Lcan_hit(EN*) -> w0 1: PiercingWeapon.canHitEntity for the player: the living, End crystals and what a blow turns
; round, but nothing invulnerable and nothing the player rides with
Lcan_hit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lopen
    cbz w0, 9f
    mov x0, x19
    bl Lwith
    eor w0, w0, #1
    cbz w0, 9f
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 9f
    ADR x9, Lq
    ldr w10, [x9, #Q_CRYSTAL]
    ldr w1, [x19, #EN_TYPE]
    cmp w1, w10
    b.eq 9f
    ldr w0, [x9, #Q_REDIR]
    bl _tag_has
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lwith(EN* or a dragon's part) -> w0 1 when the player rides and both have the same vehicle at the bottom:
; isPassengerOfSameVehicle
Lwith:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _drg_whole
    str x0, [sp, #16]
    ADR x9, _veh_ride
    ldr w0, [x9]                        ; VR_ID
    cbz w0, 1f
    bl _ent_by_id
    cbz x0, 1f
    bl _veh_root
    str w0, [sp, #24]
    ldr x0, [sp, #16]
    bl _veh_root
    ldr w9, [sp, #24]
    cmp w0, w9
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; Lopen(EN*) -> w0 1 when it is there, alive and not invulnerable. What has no health counts as alive
Lopen:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _drg_whole
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 8f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
1:  ldr w9, [x0, #E_PF]                 ; Invulnerable:1, or it was made so for a time
    tst w9, #PF_INVULN
    b.ne 8f
    bl _hostile_shielded
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; _spear_charge(SPS*, x1 the four pointers of Liu, w2 ticks the spear is in use, w3 hand) -> w0 1 when somebody was
; affected: every tick of the use. KineticWeapon.damageEntities, spear_tick
FN _spear_charge
    ENTER SQ_SIZE
    mov x19, x0
    mov w20, w2
    mov x0, x1
    mov w1, w3
    bl Lbegin
    cbz x0, 9f
    mov x21, x0                         ; KN
    ldr w9, [x21, #KN_DELAY]
    subs w20, w20, w9
    b.lt 8f
    ldr x9, [x28, #C_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 8f
    fmov s0, #-1.0                      ; it is the hand in use: the attack strength does not matter
    str s0, [x28, #C_SCALE]
    mov x0, sp
    bl Lway
    mov w22, w0
    ldr x9, [x28, #C_LVL]
    ldr x23, [x9, #LVL_TIME]
    LD3 d0, d1, d2, sp, SQ_MOVE
    fmov d3, #20.0
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    add x0, sp, #SQ_LOOK
    bl Ldot
    fmov d8, d0                         ; the player's speed along the view
    mov w0, #AT_ATTACK
    fmov d0, #1.0
    bl _gc_attr
    fcvt s9, d0                         ; the attack damage without the weapon
    ADR x24, Lfound
    mov w27, #0                         ; affected
1:  cbz w22, 7f
    sub w22, w22, #1
    ldr x25, [x24], #8
    mov x0, x25
    bl _drg_whole                       ; a charge meets the dragon, however many of its parts are in the way
    mov x26, x0
    ldr w1, [x26, #EN_ID]
    mov x0, x19
    bl Lentry
    cbz x0, 2f
    ldr x9, [x0, #8]
    sub x9, x23, x9
    cmp x9, #CONTACT
    b.lt 1b
2:  ; its speed: what flies has its own, a crystal none
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 3f
    mov x0, x26
    bl Lspeed
    b 5f
3:  ADR x9, Lq
    ldr w9, [x9, #Q_CRYSTAL]
    ldr w10, [x26, #EN_TYPE]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    cmp w9, w10
    b.eq 5f
    LD3 d0, d1, d2, x26, EN_VEL
    fmov d3, #20.0
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
5:  add x0, sp, #SQ_LOOK
    bl Ldot
    fsub d10, d8, d0
    movi d0, #0
    fmaxnm d10, d10, d0
    mov x0, x21
    mov w1, w20
    fmov d0, d8
    fmov d1, d10
    fmov d2, #1.0
    bl Lwhat
    cbz w0, 1b                          ; too slow for anything: no stab, and no contact to remember either
    mov w1, w0
    ldr s0, [x21, #KN_MULT]
    fcvt d0, s0
    fmul d0, d10, d0
    frintm d0, d0
    fcvt s0, d0
    fadd s0, s9, s0
    ldr s1, [x26, #EN_MAXHP]
    fcmp s1, #0.0
    cset w9, gt
    str w9, [sp, #SQ_T1]
    ldr w9, [x26, #EN_ID]
    str w9, [sp, #SQ_T1 + 4]
    mov x0, x26
    bl Lstab
    cbnz w0, 6f
    ldr w9, [sp, #SQ_T1]                ; a shot too slow to be turned is a contact all the same, felt by nobody
    cbnz w9, 1b
    ADR x9, Lq
    ldr w9, [x9, #Q_CRYSTAL]
    ldr w10, [x26, #EN_TYPE]
    cmp w9, w10
    b.eq 1b
6:  orr w27, w27, w0
    mov x0, x19
    ldp w2, w1, [sp, #SQ_T1]
    mov x3, x23
    bl Lremember
    b 1b
7:  cbz w27, 8f
    ; everybody around feels and hears it, at most every ten ticks. onKineticHit
    ldr x9, [x19, #SPS_FELT]
    cbz x9, 71f
    sub x9, x9, #1
    sub x9, x23, x9
    cmp x9, #FEEDBACK
    b.le 72f
71: add x9, x23, #1
    str x9, [x19, #SPS_FELT]
    mov x0, x21
    mov w1, #QS_HIT
    bl Lspear_snd
    bl Lat_player
    ADR x0, _sv_hand
    bl _hand_speared
72: ldr w9, [x19, #SPS_N]               ; how many living things this use stabbed so far
    add x10, x19, #SPS_LIST
    mov w1, #0
73: cbz w9, 74f
    ldr w11, [x10, #4]
    add w1, w1, w11
    add x10, x10, #16
    sub w9, w9, #1
    b 73b
74: mov w0, #TR_SPEAR_MOBS
    bl _adv_num
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; Lentry(SPS*, w1 entity) -> its entry or 0. Leaf
Lentry:
    ldr w9, [x0, #SPS_N]
    add x0, x0, #SPS_LIST
1:  cbz w9, 2f
    ldr w10, [x0]
    cmp w10, w1
    b.eq 3f
    add x0, x0, #16
    sub w9, w9, #1
    b 1b
2:  mov x0, #0
3:  ret

; Lremember(SPS*, w1 entity, w2 1 = living, x3 game time): the oldest makes room when the list is full
Lremember:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lentry
    cbnz x0, 3f
    ldr x9, [sp, #16]
    ldr w10, [x9, #SPS_N]
    cmp w10, #SPS_CAP
    b.hs 1f
    add w11, w10, #1
    str w11, [x9, #SPS_N]
    add x0, x9, #SPS_LIST
    add x0, x0, w10, uxtw #4
    b 3f
1:  add x0, x9, #SPS_LIST
    mov x11, x0
2:  ldr x12, [x11, #8]
    ldr x13, [x0, #8]
    cmp x12, x13
    csel x0, x11, x0, lt
    add x11, x11, #16
    subs w10, w10, #1
    b.ne 2b
3:  stp w1, w2, [x0]
    str x3, [x0, #8]
    ldp x29, x30, [sp], #32
    ret

; Lslow(x28 Lc): what pushing costs the attacker: special_attack_slowdown. Leaf
Lslow:
    ldr x9, [x28, #C_PL]
    LITD d2, Lk06
    ldr d0, [x9, #PL_VEL]
    ldr d1, [x9, #PL_VEL + 16]
    fmul d0, d0, d2
    fmul d1, d1, d2
    str d0, [x9, #PL_VEL]
    str d1, [x9, #PL_VEL + 16]
    ldr w10, [x9, #PL_FLAGS]
    and w10, w10, #~PF_SPRINT
    str w10, [x9, #PL_FLAGS]
    ret

; Ltoward(s0 yaw) -> d1 d2: where a push comes from: the target flies where the attacker looks
Ltoward:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [sp, #16]
    bl _jm_sin
    fcvt d0, s0
    str d0, [sp, #24]
    ldr d0, [sp, #16]
    bl _jm_cos
    fcvt d0, s0
    fneg d2, d0
    ldr d1, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; Lstab(EN *or a dragon's part, s0 damage, w1 bits of Lwhat, x28 Lc) -> w0 1 when it was affected: Player.stabAttack.
; stab_mob, stab_projectile, stab_crystal, stab_dragon_part
Lstab:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    bl _drg_whole
    mov x21, x0
    ldr w22, [x21, #EN_TYPE]
    ldr s0, [x21, #EN_MAXHP]
    fcmp s0, #0.0
    cset w23, gt                        ; living
    cmp x19, x21
    csel w26, w23, wzr, eq              ; and no part of a dragon, whose push the next tick undoes
    ADR x27, Lq
    ldr s10, [x21, #EN_HEALTH]
    ldr x0, [x28, #C_SK]
    CSTR x1, "minecraft:knockback"
    bl _item_ench_level
    mov w1, w0
    add x0, x27, #Q_KNOCK
    bl Lby_level
    fmov s1, #0.5
    fmul s11, s0, s1                    ; the second push
    cbnz w23, 1f
    ldr w9, [x27, #Q_CRYSTAL]
    cmp w9, w22
    b.ne Lstab_shot
1:  ldr x0, [x28, #C_SK]
    mov w1, w22
    bl _combat_enchant_bonus
    fmov s9, s0
    ldr s0, [x28, #C_SCALE]
    fcmp s0, #0.0
    b.lt 2f
    fmul s9, s9, s0
    bl _combat_factor
    fmul s8, s8, s0
2:  mov w24, #0                         ; hurt
    tbz w20, #0, 3f
    mov x0, x19
    ldr w1, [x27, #Q_DMG]
    fadd s0, s8, s9
    mov x2, #1
    bl _ent_hurt
    mov w24, w0
3:  tbz w20, #1, 5f
    cbz w26, 4f
    ldr x9, [x28, #C_PL]
    ldr s0, [x9, #PL_YAW]
    bl Ltoward
    fmov d12, d1
    fmov d13, d2
    mov x0, x21
    LITD d0, Lk04
    bl _ent_knockback
4:  bl Lslow
    fcmp s11, #0.0
    b.le 5f
    cbz w26, 41f
    mov x0, x21
    fcvt d0, s11
    fmov d1, d12
    fmov d2, d13
    bl _ent_knockback
41: bl Lslow
5:  mov w25, #0                         ; thrown off
    tbz w20, #2, 6f
    cbz w23, 6f
    ldr w0, [x27, #Q_KEEP]
    mov w1, w22
    bl _tag_has
    cbnz w0, 6f
    ldr w0, [x21, #EN_ID]
    bl _veh_of
    cbz w0, 6f
    mov x0, x21
    bl _veh_off                         ; also puts it beside what it rode
    mov w25, #1
6:  orr w9, w24, w25
    ubfx w10, w20, #1, #1
    orr w9, w9, w10
    mov w0, #0
    cbz w9, 9f
    fcmp s9, #0.0
    b.le 61f
    mov x0, x21
    mov w1, #2                          ; the sparks of an enchanted blow
    bl _pw_hit
61: cbz w26, 62f
    mov x0, x21
    bl _al_hit
    b 63f
62: bl Lnobody
63: cbz w23, 7f
    bl Lwear
7:  ; what the hit leaves behind
    cbz w24, 8f
    ldr x0, [x28, #C_SK]
    bl Lfire
    ldr w10, [x21, #EN_FIRE]
    cmp w0, w10
    csel w0, w0, w10, gt
    str w0, [x21, #EN_FIRE]
8:  cbz w26, 81f
    ldr s0, [x21, #EN_HEALTH]
    fsub s0, s10, s0
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtas w1, s0
    mov w0, #STC_DAMAGE_DEALT
    bl _stat_custom
81: ldr x0, [x28, #C_VT]
    LITS s0, 0x3dcccccd                 ; 0.1
    bl _vit_exhaust
    mov w0, #1
9:  LEAVE
; a fireball or a wind charge: turned where the player looks, and that is all. One that is not turned still costs the push
Lstab_shot:
    mov w0, #0
    tbz w20, #1, 9b
    mov x0, x19
    ldr w1, [x27, #Q_DMG]
    fmov s0, #1.0
    mov x2, #1
    bl _ent_hurt
    cbz w0, 1f
    ldr w1, [x27, #Q_SND + 4*QS_NODAMAGE]
    bl Lat_player
    mov w0, #1
    LEAVE
1:  bl Lslow
    fcmp s11, #0.0
    b.le 2f
    bl Lslow
2:  bl Lnobody
    b 81b

; Lnobody(): setLastHurtMob for what does not live: the player struck nobody, and the pets have no one to help against. Leaf
Lnobody:
    ADR x9, _passive_owner
    stp xzr, xzr, [x9, #OW_HIT]
    ret

; Lfire(SK*) -> w0 ticks its Fire Aspect burns
Lfire:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:fire_aspect"
    bl _item_ench_level
    mov w1, w0
    ADR x0, Lq + Q_FIRE
    bl Lby_level
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtms w0, s0
    ldp x29, x30, [sp], #16
    ret

; Lwear(x28 Lc): the weapon was used on something living, and wears
Lwear:
    ENTER
    ldr x19, [x28, #C_SK]
    ldr w20, [x19, #SK_ITEM]
    mov w0, w20
    bl _stat_used
    mov w0, w20
    bl _item_rec
    ldrb w0, [x0, #ITX_WEAPON]
    bl Lwear_by
    LEAVE

; Lwear_by(w0 how much, x28 Lc): the stack loses that many uses, not in creative mode
Lwear_by:
    ENTER
    mov w21, w0
    cbz w0, 9f
    ldr x9, [x28, #C_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 9f
    ldr x19, [x28, #C_SK]
    ldr w20, [x19, #SK_ITEM]
    bl _vit_random
    mov x2, x0
    mov x0, x19
    mov w1, w21
    mov w3, #0
    bl _combat_durability
    cbz w0, 1f
    mov w0, w20
    bl _stat_broke
1:  ldr x10, [x28, #C_IV]
    ldr w9, [x10, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x10, #IV_CHANGED]
9:  LEAVE

; _spear_jab(x0 the four pointers of Liu) -> w0 0 no spear in the main hand, 1 jabbed: the arm swings, 2 nothing at all: the
; attack has not gathered its strength. PiercingWeapon.attack for a left click; Minecraft.startAttack
FN _spear_jab
    ENTER SQ_SIZE
    mov w1, #0
    bl Lbegin
    cbz x0, 9f
    mov x21, x0
    ldr x9, [x28, #C_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 8f
    ldr x0, [x28, #C_VT]                ; minimum_attack_charge 1: Player.cannotAttackWithItem
    movi d0, #0
    bl _combat_scale
    fmov s1, #1.0
    fcmp s0, s1
    b.lt 8f
    ldr x0, [x28, #C_VT]
    fmov s0, #0.5
    bl _combat_scale
    str s0, [x28, #C_SCALE]
    ldr x0, [x28, #C_VT]
    mov w1, #AT_ATTACK
    bl _vit_attr
    fcvt s8, d0
    mov x0, sp
    bl Lway
    mov w22, w0
    ADR x24, Lfound
    mov w27, #0
1:  cbz w22, 2f
    sub w22, w22, #1
    ldr x0, [x24], #8
    fmov s0, s8
    mov w1, #3                          ; damage and knockback, but nobody is thrown off
    bl Lstab
    orr w27, w27, w0
    b 1b
2:  bl Llunge_now
    cbz w27, 3f
    mov x0, x21
    mov w1, #QS_HIT
    bl Lspear_snd
    bl Lat_player
3:  mov x0, x21
    mov w1, #QS_JAB
    bl Lspear_snd
    bl Lat_player
    ldr x9, [x28, #C_VT]                ; swingAndResetAttackStrength
    str wzr, [x9, #VT_ATKSTR]
    mov w0, #1
    LEAVE
8:  mov w0, #2
9:  LEAVE

; Llunge_now(x28 Lc): post_piercing_attack: the player darts forward. Not riding, gliding or in water, and not hungry
Llunge_now:
    ENTER 32
    ldr x0, [x28, #C_SK]
    ldr w9, [x0, #SK_COUNT]             ; it broke
    cmp w9, #0
    b.le 9f
    CSTR x1, "minecraft:lunge"
    bl _item_ench_level
    cbz w0, 9f
    mov w20, w0
    ldr x19, [x28, #C_PL]
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cbnz w0, 9f
    ldr w9, [x19, #PL_FLAGS]
    MOV32 w10, (PF_GLIDE | PF_INWATER)
    tst w9, w10
    b.ne 9f
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 1f
    ldr x9, [x28, #C_VT]
    ldr w9, [x9, #VT_FOOD]
    cmp w9, #7
    b.lt 9f
1:  ADR x21, Llunge
    ADR x9, Lq
    ldr w22, [x9, #Q_NLUNGE]
2:  cbz w22, 9f
    sub w22, w22, #1
    add x0, x21, #LG_VAL
    mov w1, w20
    bl Lby_level
    fmov s8, s0
    ldr w9, [x21, #LG_KIND]
    cmp w9, #2
    b.eq 4f
    b.hi 5f
    fcvtzu w0, s8
    bl Lwear_by
    b 8f
4:  ldr x0, [x28, #C_VT]
    bl _vit_exhaust
    b 8f
5:  cmp w9, #3
    b.ne 6f
    mov x0, sp
    add x1, x21, #LG_DIR
    add x2, x21, #LG_SCALE
    fcvt d0, s8
    ldr s1, [x19, #PL_YAW]
    ldr s2, [x19, #PL_PITCH]
    bl _spear_impulse
    LD3 d0, d1, d2, sp, 0
    LD3 d3, d4, d5, x19, PL_VEL
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    ST3 d0, d1, d2, x19, PL_VEL
    b 8f
6:  add x9, x21, #LG_SND                ; one for each level
    sub w10, w20, #1
    mov w11, #2
    cmp w10, w11
    csel w10, w10, w11, lo
    ldr w1, [x9, w10, uxtw #2]
    tbnz w1, #31, 8f
    LD3 d0, d1, d2, x19, PL_POS
    ldp s3, s4, [x21, #LG_VOL]
    ldr x0, [x28, #C_LVL]
    bl _lvl_sound
8:  add x21, x21, #LG_SIZE
    b 2b
9:  LEAVE

; _spear_impulse(f64 out[3], const f64 direction[3], const f64 scale[3], d0 magnitude, s1 yaw, s2 pitch): the direction
; turned by the look. enchant_effects.rs look_impulse: the quaternion and its matrix are floats, as JOML's
FN _spear_impulse
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    fmov d15, d0
    LITS s3, F_RAD
    fmov s4, #0.5
    fneg s1, s1
    fmul s1, s1, s3
    fmul s8, s1, s4                     ; half y
    fmul s2, s2, s3
    fmul s9, s2, s4                     ; half x
    fcvt d0, s8
    bl _fj_sin
    fcvt s10, d0                        ; sy
    fcvt d0, s9
    bl _fj_sin
    fcvt s11, d0                        ; sx
    fmov s0, s10
    fmov s1, s8
    bl Lcos_of
    fmov s12, s0                        ; cy
    fmov s0, s11
    fmov s1, s9
    bl Lcos_of                          ; cx
    fmul s1, s12, s11                   ; x = cy * sx
    fmul s2, s10, s0                    ; y = sy * cx
    fneg s3, s10
    fmul s3, s3, s11                    ; z = -sy * sx
    fmul s4, s12, s0                    ; w = cy * cx
    fmul s5, s1, s1                     ; xx
    fmul s6, s2, s2                     ; yy
    fmul s7, s3, s3                     ; zz
    fmul s16, s1, s2                    ; xy
    fmul s17, s1, s3                    ; xz
    fmul s18, s2, s3                    ; yz
    fmul s19, s1, s4                    ; xw
    fmul s20, s2, s4                    ; yw
    fmul s21, s3, s4                    ; zw
    fmov s22, #1.0
    fmov s23, #2.0
.macro DIAG out, a, b
    fadd s24, \a, \b
    fmul s24, s23, s24
    fsub \out, s22, s24
.endm
.macro OFFD out, op, a, b
    \op s24, \a, \b
    fmul \out, s23, s24
.endm
.macro ROW i, a, b, c
    fcvt d24, \a
    fcvt d25, \b
    fcvt d26, \c
    LD3 d27, d28, d29, x20, 0
    fmul d24, d24, d27
    fmul d25, d25, d28
    fmul d26, d26, d29
    fadd d24, d24, d25
    fadd d24, d24, d26
    ldr d25, [x21, #8*\i]
    fmul d24, d24, d25
    fmul d24, d24, d15
    str d24, [x19, #8*\i]
.endm
    DIAG s0, s6, s7
    OFFD s1, fsub, s16, s21
    OFFD s2, fadd, s17, s20
    ROW 0, s0, s1, s2
    OFFD s0, fadd, s16, s21
    DIAG s1, s5, s7
    OFFD s2, fsub, s18, s19
    ROW 1, s0, s1, s2
    OFFD s0, fsub, s17, s20
    OFFD s1, fadd, s18, s19
    DIAG s2, s5, s6
    ROW 2, s0, s1, s2
    LEAVE
; Lcos_of(s0 sine, s1 angle) -> s0: math.rs cos_from_sin. Leaf
Lcos_of:
    fmul s2, s0, s0
    fmov s3, #1.0
    fsub s2, s3, s2
    fsqrt s0, s2
    LITS s3, 0x40c90fdb                 ; 2 pi
    LITS s4, 0x3fc90fdb                 ; pi / 2
    fadd s1, s1, s4
    fdiv s2, s1, s3
    fcvtzs w9, s2
    scvtf s2, w9
    fmul s2, s2, s3
    fsub s1, s1, s2
    fcmp s1, #0.0
    b.pl 1f
    fadd s1, s1, s3
1:  LITS s3, 0x40490fdb                 ; pi
    fcmp s1, s3
    b.lt 2f
    fneg s0, s0
2:  ret

; ================================================================ mobs: mobs/spear_use.rs

; Lmet(w0 mob, w1 target, x2 game time, w3 how long it counts) -> w0 1 when that stab is younger than w3. Leaf
Lmet:
    ADR x9, Lmem
    mov w10, #NMEM
1:  ldp w11, w12, [x9]
    ldr x13, [x9, #8]
    add x9, x9, #16
    cmp w11, w0
    ccmp w12, w1, #0, eq
    b.ne 2f
    sub x13, x2, x13
    cmp x13, w3, sxtw
    b.hs 2f                             ; a time in the future is from another world
    mov w0, #1
    ret
2:  subs w10, w10, #1
    b.ne 1b
    mov w0, #0
    ret

; Lmark(w0 mob, w1 target, x2 game time): rememberStabbedEntity. Leaf
Lmark:
    ADR x9, Lmemat
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #NMEM - 1
    ADR x9, Lmem
    add x9, x9, w10, uxtw #4
    stp w0, w1, [x9]
    str x2, [x9, #8]
    ret

; Lforget(w0 mob): a new use begins with nobody stabbed. Its jolt stays. Leaf
Lforget:
    ADR x9, Lmem
    mov w10, #NMEM
1:  ldp w11, w12, [x9]
    cmp w11, w0
    b.ne 2f
    cmn w12, #-MEM_FELT
    b.eq 2f
    str wzr, [x9]
2:  add x9, x9, #16
    subs w10, w10, #1
    b.ne 1b
    ret

; _spear_mob_tick(EN*, const f64 moved[3] or 0): one tick of the spear a mob charges with, before its AI. moved: its last
; move, the speed that counts, when EN_PREV is written anew already. update_using_item, damage_entities. AI_USING counts from 1
FN _spear_mob_tick
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldp w10, w11, [x9, #AI_USING]
    cmp w10, #0
    b.le 1f
    cbz w11, 2f
1:  ret
2:  ENTER SQ_SIZE + TI_SIZE + 32
.set MT_TI, SQ_SIZE
.set MT_ROOT, SQ_SIZE + TI_SIZE
.set MT_MOVED, SQ_SIZE + TI_SIZE + 8
    str x1, [sp, #MT_MOVED]
    mov x19, x0
    mov w20, w10
    mov x21, x9
    add x0, x19, #EQ_MAIN
    bl _spear_of
    cbz x0, 9f                          ; a bow, or it lost the spear: the goal ends the use
    mov x22, x0
    add w9, w20, #1
    str w9, [x21, #AI_USING]
    ldr w9, [x22, #KN_DELAY]
    sub w20, w20, #1
    subs w20, w20, w9
    b.lt 9f
    add x0, sp, #SQ_LOOK                ; the speeds are along the body's look
    ldr s0, [x19, #EN_PITCH]
    ldr s1, [x19, #EN_YAW]
    bl _jm_look
    LD3 d13, d14, d15, sp, SQ_LOOK
    mov x0, x19
    bl Lroot
    cmp x0, x19                         ; what carries it has its own last move
    mov x0, x19
    ldr x9, [sp, #MT_MOVED]
    ccmp x9, #0, #4, eq
    b.eq 21f
    LD3 d0, d1, d2, x9, 0
    bl Lby20
    b 22f
21: bl Lspeed
22: add x0, sp, #SQ_LOOK
    bl Ldot
    fmov d8, d0                         ; its own speed
    add x0, sp, #SQ_LOOK                ; what is met lies along the head's
    ldr s0, [x19, #EN_PITCH]
    ldr s1, [x19, #EN_HEADYAW]
    bl _jm_look
    mov x0, sp
    add x1, x19, #EQ_MAIN
    mov w2, #0
    bl _spear_reach
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #SQ_LVL]
    ldr x23, [x9, #LVL_TIME]
    mov x0, x19
    bl _ent_eye_y
    fmov d1, d0
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ST3 d0, d1, d2, sp, SQ_EYE
    LD3 d0, d1, d2, x19, EN_VEL
    ST3 d0, d1, d2, sp, SQ_MOVE
    mov x0, sp
    bl _spear_ray
    cbz w0, 9f
    mov x0, x19
    bl _veh_root
    str w0, [sp, #MT_ROOT]
    ; who is met, before anybody is hurt: the player first
    ADR x24, Lfound
    mov w25, #0
    mov x0, #1
    add x1, sp, #MT_TI
    bl _ai_info
    cbz w0, 1f
    ldr w9, [sp, #MT_TI + TI_FLAGS]
    mov w10, #(TIF_ALIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 1f
    ADR x9, _hostile_vt
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    bl Lwith
    cbnz w0, 1f
    mov x0, sp
    add x1, sp, #MT_TI + TI_BOX
    bl _spear_meets
    cbz w0, 1f
    mov x9, #1
    str x9, [x24]
    mov w25, #1
1:  ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #SQ_BOX
    add x2, x24, w25, uxtw #3
    mov w3, #MAXFOUND - 1
    bl _ent_in_box
    add x26, x24, w25, uxtw #3
    mov w27, w0
2:  cbz w27, 3f
    sub w27, w27, #1
    ldr x28, [x26], #8
    cmp x28, x19
    b.eq 2b
    ldr s0, [x28, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2b
    mov x0, x28
    bl Lopen
    cbz w0, 2b
    mov x0, x28
    bl _veh_root
    ldr w9, [sp, #MT_ROOT]
    cmp w0, w9
    b.eq 2b
    mov x0, x28
    add x1, sp, #MT_TI
    bl _ent_box
    mov x0, sp
    add x1, sp, #MT_TI
    bl _spear_meets
    cbz w0, 2b
    str x28, [x24, w25, uxtw #3]
    add w25, w25, #1
    b 2b
3:  ST3 d13, d14, d15, sp, SQ_LOOK
    mov w27, #0                         ; affected
4:  cbz w25, 7f
    sub w25, w25, #1
    ldr x26, [x24], #8
    MOV32 w28, PLAYER_ID
    cmp x26, #1
    b.eq 5f
    ldr w28, [x26, #EN_ID]
5:  ldr w0, [x19, #EN_ID]
    mov w1, w28
    mov x2, x23
    mov w3, #CONTACT
    bl Lmet
    cbnz w0, 4b
    ldr w0, [x19, #EN_ID]               ; a mob remembers a contact that was too slow, too
    mov w1, w28
    mov x2, x23
    bl Lmark
    cmp x26, #1
    b.ne 51f
    mov x0, #1
    add x1, sp, #MT_TI
    bl _ai_info
    LD3 d0, d1, d2, sp, MT_TI + TI_VEL
    fmov d3, #20.0
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    b 52f
51: mov x0, x26
    bl Lspeed
52: add x0, sp, #SQ_LOOK
    bl Ldot
    fsub d10, d8, d0
    movi d0, #0
    fmaxnm d10, d10, d0
    mov x0, x22
    mov w1, w20
    fmov d0, d8
    fmov d1, d10
    LITD d2, Lk02f                      ; a mob's conditions are a fifth of a player's
    bl Lwhat
    cbz w0, 4b
    mov w2, w0
    ldr s0, [x22, #KN_MULT]
    fcvt d0, s0
    fmul d0, d10, d0
    frintm d0, d0
    fcvt s0, d0
    mov x0, x19
    mov x1, x26
    bl Lmob_stab
    orr w27, w27, w0
    b 4b
7:  cbz w27, 9f                         ; entity event 2: it is heard, at most every ten ticks
    ldr w0, [x19, #EN_ID]
    mov w1, #MEM_FELT
    mov x2, x23
    mov w3, #FEEDBACK + 1
    bl Lmet
    cbnz w0, 9f
    ldr w0, [x19, #EN_ID]
    mov w1, #MEM_FELT
    mov x2, x23
    bl Lmark
    mov x0, x22
    mov w1, #QS_HIT
    bl Lspear_snd
    tbnz w1, #31, 9f
    ldr x0, [x19, #EN_LEVEL]
    LD3 d0, d1, d2, x19, EN_POS
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
9:  LEAVE

; Lmob_stab(EN*, x1 whom, w2 bits of Lwhat, s0 what the speed adds) -> w0 1 when it was affected: LivingEntity.stabAttack. A
; blow that the target's cooldown swallows counts
Lmob_stab:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    fmov s8, s0
    ADR x28, Lq
    mov x0, x19
    bl _hostile_attack                  ; the attack damage without the weapon
    fadd s8, s8, s0
    ldr w22, [x28, #Q_PLAYER]
    cmp x20, #1
    b.eq 1f
    ldr w22, [x20, #EN_TYPE]
1:  mov w24, #0
    tbz w21, #0, 3f
    add x0, x19, #EQ_MAIN
    mov w1, w22
    bl _combat_enchant_bonus
    fadd s0, s8, s0
    ldr w1, [x28, #Q_DMG]
    mov x2, x19
    cmp x20, #1
    b.ne 11f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    bl _vit_hurt
    b 12f
11: mov x0, x20
    bl _ent_hurt
12: mov w24, #1
    cbz w0, 3f
    add x0, x19, #EQ_MAIN               ; it burns only when the blow landed
    bl Lfire
    ADR x9, _hostile_vt
    ldr x9, [x9]
    add x9, x9, #VT_FIRE
    add x10, x20, #EN_FIRE
    cmp x20, #1
    csel x9, x9, x10, eq
    ldr w10, [x9]
    cmp w0, w10
    csel w0, w0, w10, gt
    str w0, [x9]
3:  tbz w21, #1, 5f
    mov w24, #1
    LITD d9, Lk04f
    bl Lmob_push
    add x0, x19, #EQ_MAIN
    CSTR x1, "minecraft:knockback"
    bl _item_ench_level
    scvtf d9, w0
    fmov d0, #0.5
    fmul d9, d9, d0
    fcmp d9, #0.0
    b.le 5f
    bl Lmob_push
5:  tbz w21, #2, 7f
    ldr w0, [x28, #Q_KEEP]
    mov w1, w22
    bl _tag_has
    cbnz w0, 7f
    cmp x20, #1
    b.ne 6f
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cbz w0, 7f
    mov w0, #0
    bl _veh_leave
    mov w24, #1
    b 7f
6:  ldr w0, [x20, #EN_ID]
    bl _veh_of
    cbz w0, 7f
    mov x0, x20
    bl _veh_off
    mov w24, #1
7:  mov w0, w24
    LEAVE

; Lmob_push(x19 EN*, x20 whom, d9 power): causeExtraKnockback: where it faces, and it gets slower itself
Lmob_push:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr s0, [x19, #EN_YAW]
    bl Ltoward
    fmov d0, d9
    cmp x20, #1
    b.ne 1f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    bl _vit_knockback
    b 2f
1:  mov x0, x20
    bl _ent_knockback
2:  LITD d2, Lk06
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL + 16]
    fmul d0, d0, d2
    fmul d1, d1, d2
    str d0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL + 16]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the goals
.macro GBEGIN locals=0
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
.endm

; Lable(x19 EN*, x20 AI*) -> x0 KN* when it has a target and a spear, else 0: able_to_attack
Lable:
    ldr x9, [x19, #EN_TARGET]
    mov x0, #0
    cbz x9, 1f
    add x0, x19, #EQ_MAIN
    b _spear_of
1:  ret

; Lraise(x19 EN*, x20 AI*): startUsingItem of the main hand
Lraise:
    ldr w9, [x20, #AI_USING]
    cmp w9, #0
    b.gt 1f
    mov w9, #1
    stp w9, wzr, [x20, #AI_USING]
    ldr w0, [x19, #EN_ID]
    b Lforget
1:  ret

; Llower(x20 AI*): stopUsingItem
Llower:
    str wzr, [x20, #AI_USING]
    ret

; Laggressive(x19 EN*, w1 0 or 1)
Laggressive:
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w1, #10, #1                 ; EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
    ret

; Lfaster(x19 EN*) -> d0 what its charge is multiplied with, w0 how much farther it keeps away: what it rides decides.
; charge_speed_modifier, passenger_distance
Lfaster:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _veh_root
    bl _ent_by_id
    fmov d0, #1.0
    cbz x0, 1f
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lq
    ldp w11, w12, [x10, #Q_HORSE]
    cmp w9, w11
    b.ne 2f
    LITD d0, Lk14f
2:  cmp w9, w12
    b.ne 1f
    fmov d0, #4.0
1:  ldr w0, [x19, #EN_ID]
    bl _veh_of                          ; keeps the floating point registers
    cmp w0, #0
    cset w0, ne
    lsl w0, w0, #1
    ldp x29, x30, [sp], #16
    ret

; Ltarget(x19 EN*, x1 TI*) -> x0 who or 0, d0 the square of its distance
Ltarget:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 1f
    bl _ai_info
    cbz w0, 1f
    add x0, x19, #EN_POS
    ldr x1, [sp, #16]
    bl Ldist2                           ; TI_POS is its first field
    ldr x0, [x19, #EN_TARGET]
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #32
    ret

; Laway(x19 EN*, x1 TI*, x2 f64 out[3], d0 and d1 from how far to how far) -> w0 1: land_random_pos_away_between
Laway:
    mov x4, x2
    mov x3, x1                          ; TI_POS
    mov w1, #7
    mov w2, #7
    mov x0, x19
    b _ai_rand_land_between

; SpearUseGoal of zombies and zombified piglins: up to ten blocks, the spear down and at the target until its time is over,
; back 9 to 11 blocks, again. Its state:
.set SU_ENGAGE, 0       ; i32 goal ticks of the charge left, -1 before it
.set SU_FLEE, 4         ; i32 goal ticks it has backed off, -1 before
.set SU_DONE, 8         ; u32
.set SU_HASPOS, 12      ; u32 SU_POS is where it goes
.set SU_POS, 16         ; f64[3]
GOALDEF _gl_spear, GF_MOVE | GF_LOOK, Lsu_use, Lsu_cont, Lsu_start, Lsu_stop, Lsu_tick
Lsu_use:
    GBEGIN
    bl Lable
    cbz x0, 9f
    ldr w9, [x20, #AI_USING]
    cmp w9, #0
    cset w0, le
9:  LEAVE
Lsu_cont:
    GBEGIN
    mov x0, #0
    ldr w9, [x21, #SU_DONE]
    cbnz w9, 9f
    bl Lable
    cmp x0, #0
    cset w0, ne
9:  LEAVE
Lsu_start:
    GBEGIN
    mov w1, #1
    bl Laggressive
    mov w9, #-1
    stp w9, w9, [x21, #SU_ENGAGE]
    str xzr, [x21, #SU_DONE]
    LEAVE
Lsu_stop:
    GBEGIN
    mov x0, x19
    bl _nav_stop
    mov w1, #0
    bl Laggressive
    bl Llower
    LEAVE
Lsu_tick:
    GBEGIN TI_SIZE
    ldr w9, [x21, #SU_DONE]
    cbnz w9, 99f
    mov x1, sp
    bl Ltarget
    cbz x0, 99f
    mov x22, x0
    fmov d8, d0
    bl Lfaster
    mov w23, w0
    fmov d9, d0
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_turn_to
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
    ldr w9, [x21, #SU_ENGAGE]
    tbz w9, #31, 2f
    LITD d0, Lk100
    fcmp d8, d0
    b.le 1f
    bl Lrun_at                          ; still too far
    b 99f
1:  bl Lable
    mov w9, #0
    cbz x0, 11f
    ldr w9, [x0, #KN_DELAY]
    ldr w10, [x0, #KN_HURT]
    add w9, w9, w10
    add w9, w9, #1
    asr w9, w9, #1                      ; the goal has its turn every other tick
11: str w9, [x21, #SU_ENGAGE]
    bl Lraise
2:  ldr w9, [x21, #SU_ENGAGE]
    cmp w9, #0
    b.le 3f
    sub w9, w9, #1
    str w9, [x21, #SU_ENGAGE]
    cbnz w9, 3f
    bl Llower                           ; the time is over: away
    mov w9, #9
    mov w10, #11
    bl Lback_off
    str w0, [x21, #SU_HASPOS]
    mov w9, #1
    str w9, [x21, #SU_FLEE]
3:  ldr w9, [x21, #SU_FLEE]
    cmp w9, #0
    b.le 4f
    add w9, w9, #1
    str w9, [x21, #SU_FLEE]
    cmp w9, #50                         ; MAX_FLEEING_TIME
    b.gt 8f
4:  ldr w9, [x21, #SU_HASPOS]
    cbz w9, 5f
    LD3 d0, d1, d2, x21, SU_POS
    fmov d3, d9
    mov x0, x19
    bl _nav_move_to
    mov x0, x19
    bl _nav_done
    cbz w0, 99f
    ldr w9, [x21, #SU_FLEE]
    cmp w9, #0
    b.gt 8f
    str wzr, [x21, #SU_HASPOS]
    b 99f
5:  bl Lrun_at
    fmov d0, #4.0                       ; two blocks: past it, and at it again from there
    fcmp d8, d0
    b.mi 6f
    mov x0, x19
    bl _nav_done
    cbz w0, 99f
6:  mov x1, sp
    add x2, x21, #SU_POS
    bl Lpast
    str w0, [x21, #SU_HASPOS]
    b 99f
8:  mov w9, #1
    str w9, [x21, #SU_DONE]
99: LEAVE

; Lrun_at(x19 EN*, x22 who, d9 speed)
Lrun_at:
    mov x0, x19
    mov x1, x22
    mov w2, #1
    fmov d0, d9
    b _nav_move_who

; Lpast(x19, x1 TI*, x2 out, w23 farther, d8 square of the distance) -> w0 1: 6 to 7 blocks from the target
Lpast:
    add w9, w23, #6
    add w10, w23, #7
    fsqrt d2, d8
    scvtf d0, w9
    scvtf d1, w10
    fsub d0, d0, d2
    fsub d1, d1, d2
    b Laway

; Lback_off(x19, w9 and w10 blocks, w23 farther, d8, the caller's sp: TI; to SU_POS of x21) -> w0 1
Lback_off:
    mov x1, sp
    add x2, x21, #SU_POS
; Lback_to: the same with x1 TI* and x2 out
Lback_to:
    add w9, w9, w23
    add w10, w10, w23
    fsqrt d2, d8
    scvtf d0, w9
    scvtf d1, w10
    fsub d0, d0, d2
    fsub d1, d1, d2
    movi d3, #0
    fmov d4, #1.0
    fmaxnm d0, d0, d3
    fmaxnm d1, d1, d4
    b Laway

; SpearApproach, SpearAttack and SpearRetreat of a piglin, in the order its brain runs them. The state is its memories: they
; outlast the goal.
.set PS_STATUS, 0       ; u32 0 none, 1 approach, 2 charging, 3 retreat
.set PS_RUN, 4          ; u32 bits of the behaviours that run: 1, 2, 4
.set PS_ENGAGE, 8       ; i32 ticks of the charge left
.set PS_TIME, 12        ; i32 ticks spent backing off
.set PS_END, 16         ; i64 when that times out
.set PS_HASPOS, 24      ; u32 PS_POS is where the charge goes
.set PS_POS, 32         ; f64[3]
.set PS_FLEE, 56        ; f64[3] where it backs off to
GOALDEF _gl_piglin_spear, GF_MOVE | GF_LOOK | GF_EVERY, Lps_use, Lps_use, 0, Lps_stop, Lps_tick
Lps_use:
    GBEGIN
    bl Lable
    cmp x0, #0
    cset w0, ne
    LEAVE
Lps_stop:
    GBEGIN
    ldr w22, [x21, #PS_RUN]
    tbz w22, #0, 1f
    bl Lps_end1
1:  tbz w22, #1, 2f
    bl Lps_end2
2:  tbz w22, #2, 3f
    bl Lps_end3
3:  LEAVE
; the ends of the three behaviours, x19 x20 x21
Lps_end1:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _nav_stop
    mov w9, #2
    mov w10, #1
    b Lps_ended
Lps_end2:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _nav_stop
    bl Llower
    str wzr, [x21, #PS_HASPOS]
    str wzr, [x21, #PS_ENGAGE]
    mov w9, #3
    mov w10, #2
    b Lps_ended
Lps_end3:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _nav_stop
    mov w1, #0
    bl Laggressive
    bl Llower
    mov w9, #0
    mov w10, #4
Lps_ended:
    str w9, [x21, #PS_STATUS]
    ldr w9, [x21, #PS_RUN]
    bic w9, w9, w10
    str w9, [x21, #PS_RUN]
    ldp x29, x30, [sp], #16
    ret
; Lps_begin(w9 bit): it runs, and is angry to look at
Lps_begin:
    ldr w10, [x21, #PS_RUN]
    orr w10, w10, w9
    str w10, [x21, #PS_RUN]
    mov w1, #1
    b Laggressive
Lps_tick:
    GBEGIN TI_SIZE
    mov x1, sp
    bl Ltarget
    cbz x0, 99f
    mov x22, x0
    fmov d8, d0
    bl Lfaster
    mov w23, w0
    fmov d9, d0
    bl Lable
    mov x24, x0
    ldr x9, [x19, #EN_LEVEL]
    ldr x25, [x9, #LVL_TIME]
    ; those that do not run may start, one after the other
    cbz x24, 4f
    ldr w9, [x20, #AI_USING]
    cmp w9, #0
    b.gt 4f
    ldr w9, [x21, #PS_STATUS]
    cbnz w9, 2f
    mov w9, #1
    str w9, [x21, #PS_STATUS]
    bl Lps_begin
    b 4f                                ; the other two want another status
2:  cmp w9, #2
    b.ne 3f
    ldr w9, [x21, #PS_RUN]
    tbnz w9, #1, 4f
    ldr w9, [x24, #KN_DELAY]
    ldr w10, [x24, #KN_HURT]
    add w9, w9, w10
    str w9, [x21, #PS_ENGAGE]
    str wzr, [x21, #PS_HASPOS]
    bl Lraise
    mov w9, #2
    bl Lps_begin
    b 4f
3:  cmp w9, #3
    b.ne 4f
    ldr w9, [x21, #PS_RUN]
    tbnz w9, #2, 4f
    mov w9, #9
    mov w10, #11
    mov x1, sp
    add x2, x21, #PS_FLEE
    bl Lback_to
    cbz w0, 4f
    str wzr, [x21, #PS_TIME]
    add x9, x25, #100
    str x9, [x21, #PS_END]
    mov w9, #4
    bl Lps_begin
4:  ; those that run go on or end
    ldr w9, [x21, #PS_RUN]
    tbz w9, #0, 6f
    LITD d0, Lk100
    fcmp d8, d0
    ccmp x24, #0, #4, gt
    b.eq 5f
    bl Llook_at
    bl Lrun_at
    b 6f
5:  bl Lps_end1
6:  ldr w9, [x21, #PS_RUN]
    tbz w9, #1, 10f
    ldr w9, [x21, #PS_ENGAGE]
    cmp w9, #0
    ccmp x24, #0, #4, gt
    b.eq 9f
    sub w9, w9, #1
    str w9, [x21, #PS_ENGAGE]
    bl Llook_at
    ldr w9, [x21, #PS_HASPOS]
    cbz w9, 7f
    LD3 d0, d1, d2, x21, PS_POS
    fmov d3, d9
    mov x0, x19
    bl _nav_move_to
    mov x0, x19
    bl _nav_done
    cbz w0, 10f
    str wzr, [x21, #PS_HASPOS]
    b 10f
7:  bl Lrun_at
    fmov d0, #4.0
    fcmp d8, d0
    b.mi 8f
    mov x0, x19
    bl _nav_done
    cbz w0, 10f
8:  mov x1, sp
    add x2, x21, #PS_POS
    bl Lpast
    str w0, [x21, #PS_HASPOS]
    b 10f
9:  bl Lps_end2
10: ldr w9, [x21, #PS_RUN]
    tbz w9, #2, 99f
    cbz x24, 11f
    ldr x9, [x21, #PS_END]
    cmp x25, x9
    b.gt 11f
    ldr w9, [x21, #PS_TIME]
    cmp w9, #100
    b.ge 11f
    mov x0, x19                         ; it stands before its first step too: Horizon asks the same
    bl _nav_done
    cbnz w0, 11f
    bl Llook_at
    ldr w9, [x21, #PS_TIME]
    add w9, w9, #1
    str w9, [x21, #PS_TIME]
    LD3 d0, d1, d2, x21, PS_FLEE
    fmov d3, d9
    mov x0, x19
    bl _nav_move_to
    b 99f
11: bl Lps_end3
99: LEAVE

; Llook_at(x19 EN*, the caller's sp: TI): its eyes follow the target's
Llook_at:
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    mov x0, x19
    b _ai_look_at
.section __TEXT,__const
.p2align 3
Lk100: .double 100.0
.text
