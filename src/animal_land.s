; Land animals without a place in passive.s: what bee, fox, panda, parrot, goat and the others share. Each
; species is one LS record in its own file src/animal_land_<name>.s. docs/PARITY-animal_land.md has the layout,
; the order of the random draws and what is missing.
; Ported from reference/horizon crates/horizon-client/src/mobs: ai.rs (ageable_animal_step, feed_animal,
; ambient), finalize.rs, species.rs, entity_nbt.rs and game/mobs/creatures/{mod,breeding}.rs.
; Main thread only.
;
; A species file gets the constants and macros of the first part with
;     .set LAND_DEFS_ONLY, 1
;     .include "../animal_land.s"
.set AI_DEFS_ONLY, 1
.set ENT_DEFS_ONLY, 1
.set PASSIVE_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"
.include "../entity.s"
.include "../passive.s"             ; PG_*, PR_*

.ifndef LAND_INC
.set LAND_INC, 1
; ---------------------------------------------------------------- state
; EN_DATA0 is what entmodel.s draws: words whose meaning depends on the type, then the flags
.set LD_D0, EN_DATA0
.set LD_D1, EN_DATA0+4
.set LD_D2, EN_DATA0+8
.set LD_D3, EN_DATA0+12
.set LD_D4, EN_DATA0+16         ; f32 from here on, as far as they are amounts
.set LD_D5, EN_DATA0+20
.set LD_D6, EN_DATA0+24
.set LD_D7, EN_DATA0+28
.set LD_FLAGS, EN_DATA0+36      ; u32 LDF_*
.set LDF_LEFT, 2
.set LDF_SITTING, 0x80
.set LDF_TAME, 0x200
.set LDF_SHEARED, 0x800
.set LDF_ANGRY, 0x1000
.set LDF_A, 0x2000
.set LDF_B, 0x4000
.set LDF_C, 0x8000
.set LDF_PICKUP, 0x40000        ; CanPickUpLoot
; EN_EXTRA: saved, common to all of them
.set LX_U1, EN_EXTRA            ; 16 bytes: a UUID of the species' (owner, first trusted, anger)
.set LX_CAUSE, EN_EXTRA+16      ; 16 bytes: who fed it, valid with LXB_CAUSE
.set LX_FOLLOW, EN_EXTRA+32     ; f64 random_spawn_bonus of the follow range. entsave.s saves it
.set LX_AGE, EN_EXTRA+40        ; i32 below 0 baby, above 0 breeding pause
.set LX_LOVE, EN_EXTRA+44       ; i32
.set LX_FORCED, EN_EXTRA+48     ; i32 ForcedAge
.set LX_SPEC, EN_EXTRA+52       ; u8 LI_* + 1, 0 = not constructed yet
.set LX_FTIMER, EN_EXTRA+54     ; u8, with LX_LOCKT one halfword: particles after a forced age-up
.set LX_LOCKT, EN_EXTRA+55      ; u8 golden dandelion timer
.set LX_AMB, EN_EXTRA+56        ; i16 ambient sound timer
.set LX_BITS, EN_EXTRA+58       ; u16 LXB_*
.set LX_OWN, EN_EXTRA+60        ; 20 bytes for the species
.set LXB_LOCKED, 1              ; AgeLocked
.set LXB_CAUSE, 2
.set LXB_U1, 4                  ; LX_U1 is set
.set LXB_USER, 256              ; the first bit that is the species' own

; ---------------------------------------------------------------- LS: one species
.set LS_NAME, 0                 ; cstr without namespace
.set LS_FOODN, 8                ; cstr item tag, 0 none
.set LS_SOUNDN, 16              ; cstr[3] ambient, hurt, death, 0 none
.set LS_AI, 40                  ; const SP*
.set LS_NEW, 48                 ; fn(EN*): the constructor's draws and first values, after _ai_new
.set LS_FINALIZE, 56            ; fn(EN*, LVL*, w2 reason, x3 PG*): 0 = AgeableMob or Mob.finalizeSpawn
.set LS_CLICK, 64               ; fn(EN*, w1 item, LVL*, x3 SK* or 0) -> PR_*, or -1: go on with its food
.set LS_PRE, 72                 ; fn(EN*): in place of _ai_step, which it calls itself
.set LS_STEP, 80                ; fn(EN*): after the living tick, age and love
.set LS_HURT, 88                ; fn(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 0 refuses, s0 amount
.set LS_HURTEND, 96             ; fn(EN*, w1 damage type, w2 1 when it hurt, x3 attacker)
.set LS_HSOUND, 104             ; fn(EN*) -> w0 hurt, w1 death sound id. 0 = LS_SND
.set LS_AMBIENT, 112            ; fn(EN*) -> w0 sound id or -1. 0 = LS_SND
.set LS_EAT, 120                ; fn(EN*): its eating sound
.set LS_CHILD, 128              ; fn(EN *child, EN *parent, EN *partner): inheritance, before the child's age
.set LS_GROWN, 136              ; fn(EN*): ageBoundaryReached when it grows up
.set LS_XP, 144                 ; fn(EN*) -> w0. 0 = 1 to 3 for an adult
.set LS_WRITE, 152              ; fn(EN*, NW*)
.set LS_READ, 160               ; fn(EN*, const NV*)
.set LS_LOOT, 168               ; fn(EN*, LE*, w2 LC_FLAGS of its own death, 0 = it is only the attacker)
.set LS_SYNC, 176               ; fn(EN*): what else the goals read. x0 must stay
.set LS_SHEAR, 184              ; fn(EN*, LVL*) -> w0 1 when shears took something off it. 0 = never
.set LS_STRUCK, 192             ; fn(EN*, w1 damage type, x2 attacker): after health and push, before the hurt sound
.set LS_BEGIN, 200              ; fn(EN*) -> w0 0 = it is gone: before the living tick, without AI too
.set LS_GONE, 208               ; fn(EN*): its dead body just went
.set LS_BUCKET, 216             ; fn(EN*, const SK *bucket), AO_BUCKET
.set LS_FLAGS, 224              ; u32 LSF_*
.set LS_INTERVAL, 228           ; i32 ambient interval
.set LS_VOLUME, 232             ; f32
.set LS_BABYW, 236              ; f32 baby width, height, eye. With LSF_SCALE factors of the adult's, eye 0 = the factor
.set LS_BABYH, 240
.set LS_BABYE, 244
.set LS_BABYAGE, 248            ; i32
.set LS_AOFLAGS, 252            ; u32 AOF_*
.set LS_TYPE, 256               ; from here on filled in by _land_init. i32
.set LS_FOOD, 260               ; i32 tag index or -1
.set LS_W, 264                  ; f32 adult width, height, eye
.set LS_H, 268
.set LS_E, 272
.set LS_ATTACK, 276             ; f32
.set LS_SND, 280                ; i32[3]
.set LS_TEMPT, 296              ; TL of its food: count, at most 31 items
.set LS_SIZE, 424
.set LSF_AGEABLE, 1             ; has young, saves Age
.set LSF_ANIMAL, 2              ; breeds, eats, saves InLove
.set LSF_SCALE, 4
.set LSF_ORBLATE, 8             ; breeding: the experience comes after the child
.set LSF_BRAIN, 16              ; LS_WRITE puts a Brain of its own
.set LSF_NOBABY, 32             ; it is never one, whatever its age says
.set LSF_NOAGEUP, 64            ; canAgeUp is false: a young one stays young (skeleton horse)
.set LSF_FIRST, 128             ; LS_CLICK is asked before the golden dandelion too
.set PR_BRUSH, 6                ; besides those of passive.s: the brush wears by 16

; name, food tag, the three sounds, SP
.macro LAND_ROW sym, name, food, s0, s1, s2, spec
    .section __TEXT,__cstring,cstring_literals
Lln\@: .asciz "\name"
Llf\@: .asciz "\food"
Ll0\@: .asciz "\s0"
Ll1\@: .asciz "\s1"
Ll2\@: .asciz "\s2"
    .data
    .p2align 3
    .globl \sym
\sym: .quad Lln\@, Llf\@, Ll0\@, Ll1\@, Ll2\@, \spec
.endm
; the rest of the record: hooks in LS order, then the numbers
.macro LAND_HOOKS new=0, finalize=0, click=0, pre=0, step=0, hurt=0, hurtend=0, hsound=0, ambient=0, eat=0, child=0, grown=0, xp=0, write=0, read=0, loot=0, sync=0, shear=0, struck=0, begin=0, gone=0, bucket=0
    .quad \new, \finalize, \click, \pre, \step, \hurt, \hurtend, \hsound, \ambient, \eat, \child, \grown, \xp, \write, \read, \loot, \sync, \shear, \struck, \begin, \gone, \bucket
.endm
.macro LAND_NUM flags, interval, volume, bw, bh, be, babyage=-24000, ao=0
    .long \flags, \interval
    .float \volume, \bw, \bh, \be
    .long \babyage, \ao
    .space LS_SIZE - LS_TYPE
.endm
; x = its LS, clobbers x16
.macro LROW x, e
    ldrb w16, [\e, #LX_SPEC]
    adrp \x, _land_rows@PAGE
    add \x, \x, _land_rows@PAGEOFF
    add \x, \x, x16, lsl #3
    ldur \x, [\x, #-8]
.endm
; x = its AI, or a dead one when it got none
.macro LAI x, e
    ldr \x, [\e, #EN_AI]
    cbnz \x, 7770f
    adrp \x, _land_noai@PAGE
    add \x, \x, _land_noai@PAGEOFF
7770:
.endm
; ldp and stp at an offset their own field cannot hold; clobber x16
.macro LLDP a, b, e, off
    add x16, \e, #\off
    ldp \a, \b, [x16]
.endm
.macro LSTP a, b, e, off
    add x16, \e, #\off
    stp \a, \b, [x16]
.endm
.macro LDW w, e, off                       ; one word at such an offset
    add x16, \e, #\off
    ldr \w, [x16]
.endm
.macro STW w, e, off
    add x16, \e, #\off
    str \w, [x16]
.endm
; f32 and f64 constants, clobber w16 and x16
.macro LFS s, bits
    movz w16, #((\bits) & 0xffff)
    movk w16, #(((\bits) >> 16) & 0xffff), lsl #16
    fmov \s, w16
.endm
.macro LFD d, bits
    MOV64 x16, (\bits)
    fmov \d, x16
.endm
.macro LBEGIN locals=0                  ; a goal's function: x19 EN*, x20 AI*, x21 state, x22 params
    ENTER ((\locals + 15) & ~15)
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
.macro LREG sym, reg, name                 ; sym = the id in a registry of the game
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    adrp x9, \sym@PAGE
    str w0, [x9, \sym@PAGEOFF]
.endm
; WP: the parameters of a goal that wraps another one (LWRAP)
.set WP_GOAL, 0                 ; const GL*
.set WP_PARAMS, 8               ; its own parameters
.set WP_WHEN, 16                ; fn(EN*) -> w0: asked before it starts, 0 = always
.set WP_START, 24               ; fn(EN*): before its start, 0 = nothing
.set WP_BOTH, 32                ; u32 1 = WP_WHEN is asked while it runs too
.macro LWRAP sym, flags                    ; flags as those of the goal inside
    GOALDEF \sym, \flags, _land_wrap_use, _land_wrap_cont, _land_wrap_start, _land_wrap_stop, _land_wrap_tick
.endm
; LSAY e, sym: a sound at its feet at 1/1
.macro LSAY e, sym
    mov x0, \e
    LDG w1, \sym
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
.endm
.macro LTYPES tl, names                    ; tl = the ids of the names
    ADR x0, \tl
    ADR x1, \names
    bl _ai_types
.endm
.macro LNAMES sym, names:vararg            ; the names for it. sym must not repeat
    .section __TEXT,__cstring,cstring_literals
    .irp n, \names
\sym\()_\n: .asciz "minecraft:\n"
    .endr
    .section __DATA,__const
    .p2align 3
\sym:
    .irp n, \names
    .quad \sym\()_\n
    .endr
    .quad 0
.endm
.macro LRND bound                          ; w0 = a draw of its own random, x19 EN*
    add x0, x19, #EN_RNG
    mov w1, #\bound
    bl _lr_bound
.endm
.macro LFLOAT                              ; s0 = the same between 0 and 1
    add x0, x19, #EN_RNG
    bl _lr_float
.endm
; goal parameters
.macro LMALUS type, cost
    .long \type
    .float \cost
.endm
.macro LFIND sym, fn, text                 ; sym = fn(text)
    CSTR x0, "\text"
    bl \fn
    adrp x9, \sym@PAGE
    str w0, [x9, \sym@PAGEOFF]
.endm
.macro LTAG sym, reg, text
    mov w0, #\reg
    CSTR x1, "\text"
    bl _tag_find
    adrp x9, \sym@PAGE
    str w0, [x9, \sym@PAGEOFF]
.endm
.macro LDG w, sym                          ; w = *sym
    adrp x16, \sym@PAGE
    ldr \w, [x16, \sym@PAGEOFF]
.endm
.macro LNUM fn, key                        ; x20 NW*, x2 the value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
.endif

.ifndef LAND_DEFS_ONLY
.include "advance.inc"
; loot.s
.set LC_LEVEL, 0
.set LC_TOOL, 48                ; const SK* or 0
.set LC_POS, 8
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set LE_SIZE, 48
; the ops of animal_land_ops.s, whose constants come without its fallback
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"

.set LI_COUNT, 22
.section __DATA,__const
.p2align 3
.globl _land_rows
_land_rows:
    .quad _land_bee, _land_fox, _land_panda, _land_parrot, _land_goat, _land_turtle, _land_polar_bear
    .quad _land_mooshroom, _land_ocelot, _land_armadillo, _land_sulfur_cube, _land_sniffer, _land_copper_golem
    .quad _land_donkey, _land_mule, _land_skeleton_horse, _land_zombie_horse, _land_camel, _land_camel_husk     ; vehicles
    .quad _land_llama, _land_trader_llama, _land_strider
; a species whose file is not linked is left out
.macro NOROW names:vararg
    .irp n, \names
    .weak_definition \n
    .globl \n
\n: .quad 0
    .endr
.endm
.section __DATA,__fallback
.p2align 3
    .quad 0
NOROW _land_bee, _land_fox, _land_panda, _land_parrot, _land_goat, _land_turtle, _land_polar_bear
NOROW _land_mooshroom, _land_ocelot, _land_armadillo, _land_sulfur_cube, _land_sniffer, _land_copper_golem
NOROW _land_donkey, _land_mule, _land_skeleton_horse, _land_zombie_horse, _land_camel, _land_camel_husk
NOROW _land_llama, _land_trader_llama, _land_strider
; and without particle.s nothing flies
.text
    .long 0                         ; ld takes the first symbol of a section for a strong one
.globl _pt_on_particles
.weak_definition _pt_on_particles
_pt_on_particles:
    ret

.zerofill __DATA,__bss,_land_noai,AI_SIZE,4
.globl _land_noai
.zerofill __DATA,__bss,ld_ops,LI_COUNT*AO_SIZE,3
.zerofill __DATA,__bss,ld_golden,4,2
.zerofill __DATA,__bss,ld_lock,4,2
.zerofill __DATA,__bss,ld_unlock,4,2
.zerofill __DATA,__bss,ld_nolock,4,2
.zerofill __DATA,__bss,ld_mobattack,4,2
.zerofill __DATA,__bss,ld_item,4,2
.zerofill __DATA,__bss,ld_victim,8,3    ; EN* whose LS_STRUCK waits
.comm _ent_struck_fn,8,3                ; fn(EN*, w1 damage type, x2 attacker), 0 most of the time. entity.s has it too
.text

; _land_init(): finds ids and sizes, registers every species that is linked in. After _passive_init and
; _entsave_init.
FN _land_init
    ENTER 128
    LFIND ld_golden, _item_find, "minecraft:golden_dandelion"
    LFIND ld_item, _ent_find, "minecraft:item"
    LFIND ld_lock, _snd_find, "minecraft:item.golden_dandelion.use"
    LFIND ld_unlock, _snd_find, "minecraft:item.golden_dandelion.unuse"
    LTAG ld_nolock, 2, "minecraft:cannot_be_age_locked"
    bl _wolf_init                       ; animal_land_wolfarmor.s
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    ADR x9, ld_mobattack
    str w0, [x9]
    mov w20, #0
1:  ADR x9, _land_rows
    ldr x19, [x9, w20, uxtw #3]
    ldr x1, [x19, #LS_NAME]
    cbz x1, 8f
    mov w9, #-1
    str w9, [x19, #LS_TYPE]
    mov x0, sp
    bl Lfull
    mov x0, sp
    bl _ent_find
    tbnz w0, #31, 8f
    str w0, [x19, #LS_TYPE]
    mov w21, w0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w21, w9, x0
    ldp s0, s1, [x9, #ET_WIDTH]
    ldr s2, [x9, #ET_EYE]
    ldr s3, [x9, #ET_ATTACK]
    LSTP s0, s1, x19, LS_W
    LSTP s2, s3, x19, LS_E
    ldr w9, [x19, #LS_FLAGS]
    tst w9, #LSF_SCALE
    b.eq 2f
    ldr s4, [x19, #LS_BABYW]
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    stp s0, s1, [x19, #LS_BABYW]
    ldr s3, [x19, #LS_BABYE]
    fcmp s3, #0.0
    fcsel s3, s2, s3, eq
    str s3, [x19, #LS_BABYE]
2:  mov w9, #-1                         ; food
    str w9, [x19, #LS_FOOD]
    ldr x1, [x19, #LS_FOODN]
    ldrb w9, [x1]
    cbz w9, 3f
    mov x0, sp
    bl Lfull
    mov w0, #1
    mov x1, sp
    bl _tag_find
    str w0, [x19, #LS_FOOD]
    add x1, x19, #LS_TEMPT
    mov w2, #31
    bl _land_tag_list
3:  mov w22, #0                         ; sounds
4:  mov w0, #-1
    add x9, x19, #LS_SOUNDN
    ldr x1, [x9, w22, uxtw #3]
    ldrb w9, [x1]
    cbz w9, 5f
    mov x0, sp
    bl Lfull
    mov x0, sp
    bl _snd_find
5:  add x9, x19, #LS_SND
    str w0, [x9, w22, uxtw #2]
    add w22, w22, #1
    cmp w22, #3
    b.lo 4b
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 6f
    LLDP w10, w11, x19, LS_SND+4
    add x9, x9, w21, uxtw #3
    stp w10, w11, [x9]
6:  mov w0, w21
    ADR x1, _land_tick
    ADR x2, _land_hurt
    mov x3, #0
    bl _ent_register
    ; the ops: the same functions for all, less what a species lacks
    ADR x1, ld_ops
    mov w9, #AO_SIZE
    umaddl x1, w20, w9, x1
.macro OP off, fn
    ADR x9, \fn
    str x9, [x1, #\off]
.endm
    OP AO_NEW, _land_new
    OP AO_FINALIZE, _land_finalize
    OP AO_INTERACT, _land_interact
    OP AO_XP, _land_xp
    OP AO_LOOT, _land_loot
    OP AO_AMBIENT, _land_call
    ldr w10, [x19, #LS_FLAGS]
    tst w10, #LSF_AGEABLE
    b.eq 7f
    OP AO_SETAGE, _land_set_age
    tst w10, #LSF_NOBABY
    b.ne 7f
    OP AO_EGGBABY, _land_egg_baby
7:  ldr x9, [x19, #LS_BUCKET]
    str x9, [x1, #AO_BUCKET]
    ldr w9, [x19, #LS_AOFLAGS]
    str x9, [x1, #AO_FLAGS]
    mov w0, w21
    bl _animal_ops_set
    mov w0, w21
    ADR x1, _land_nbt_read
    ADR x2, _land_nbt_write
    ldr w3, [x19, #LS_FLAGS]
    ubfx w3, w3, #4, #1
    lsl w3, w3, #6
    orr w3, w3, #32                     ; ESF_ANIMAL, ESF_BRAIN
    bl _entsave_register
8:  add w20, w20, #1
    cmp w20, #LI_COUNT
    b.lo 1b
    bl _cube_init                       ; the slots these two save under a name of their own
    bl _golem_init
    LEAVE
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _cube_init, _golem_init
.weak_definition _cube_init
.weak_definition _golem_init
_cube_init:
_golem_init:
    ret
.text
.p2align 2

; full(x0 buf, x1 name): "minecraft:" and the name
Lfull:
    CSTR x2, "minecraft:"
1:  ldrb w9, [x2], #1
    cbz w9, 2f
    strb w9, [x0], #1
    b 1b
2:  ldrb w9, [x1], #1
    strb w9, [x0], #1
    cbnz w9, 2b
    ret

; _land_tag_list(w0 tag index or -1, x1 TL*, w2 most): the tag's ids as the list the shared goals take
FN _land_tag_list
    str wzr, [x1]
    tbz w0, #31, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str w2, [sp, #32]
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    add x9, x0, w9, uxtw #4             ; TG_SIZE
    ldp w10, w11, [x9, #TG_FIRST]
    stp w10, w11, [sp, #36]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    ldp w9, w10, [sp, #32]
    ldr w11, [sp, #40]
    ldr x1, [sp, #24]
    add x0, x0, w10, uxtw #2
    cmp w11, w9
    csel w11, w11, w9, lo
    str w11, [x1], #4
2:  cbz w11, 3f
    ldr w9, [x0], #4
    str w9, [x1], #4
    sub w11, w11, #1
    b 2b
3:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- the constructor
; _land_new(EN*) -> x0 the entity: what the type's constructor does, once. Safe to repeat.
FN _land_new
    ldrb w9, [x0, #LX_SPEC]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    ldr w9, [x0, #EN_TYPE]
    ADR x10, _land_rows
    mov w20, #0
2:  ldr x21, [x10], #8
    add w20, w20, #1
    ldr x11, [x21]
    cbz x11, 3f
    ldr w11, [x21, #LS_TYPE]
    cmp w11, w9
    b.eq 4f
3:  cmp w20, #LI_COUNT
    b.lo 2b
    CSTR x0, "animal_land: entity type is not one of these"
    bl _rt_panic
4:  movi v0.2d, #0
    add x9, x19, #EN_DATA0
    stp q0, q0, [x9]
    str d0, [x9, #32]
    stp q0, q0, [x19, #EN_EXTRA]
    stp q0, q0, [x19, #EN_EXTRA+32]
    str q0, [x19, #EN_EXTRA+64]
    strb w20, [x19, #LX_SPEC]
    ldr x1, [x21, #LS_AI]
    mov x0, x19
    bl _ai_new
    ldr x9, [x21, #LS_NEW]
    cbz x9, 5f
    mov x0, x19
    blr x9
5:  mov x0, x19
    bl _land_sync
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _land_sync(EN*): what the shared goals read: age, love, tame, sitting, eye height. Keeps x0
FN _land_sync
    ldr x12, [x0, #EN_AI]
    cbz x12, 9f
    LLDP w10, w11, x0, LX_AGE
    stp w10, w11, [x12, #AI_GROWTH]     ; and AI_INLOVE
    ldr s0, [x0, #E_EYE]
    str s0, [x12, #AI_EYE]
    ldr w10, [x0, #LD_FLAGS]
    ldr w11, [x12, #AI_FLAGS]
    mov w13, #(AIF_TAME | AIF_SITTING)
    bic w11, w11, w13
    ubfx w13, w10, #9, #1               ; LDF_TAME
    orr w11, w11, w13, lsl #14
    ubfx w13, w10, #7, #1               ; LDF_SITTING
    orr w11, w11, w13, lsl #15
    str w11, [x12, #AI_FLAGS]
    LROW x9, x0
    ldr x9, [x9, #LS_SYNC]
    cbz x9, 9f
    br x9
9:  ret

; ---------------------------------------------------------------- draws and sounds
; _land_between(EN*, w1 least, w2 most) -> w0: Mth.nextInt of its own random, both ends included
FN _land_between
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    sub w1, w2, w1
    add w1, w1, #1
    add x0, x0, #EN_RNG
    bl _lr_bound
    ldr w1, [sp, #16]
    add w0, w0, w1
    ldp x29, x30, [sp], #32
    ret

; draws(x19 EN*, w1 n): n doubles of its random, for particles nobody shows
Ldraws:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w1
1:  add x0, x19, #EN_RNG
    bl _lr_double
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _land_play(EN*, w1 sound id or -1, s0 volume, s1 pitch): at its feet; nothing from a silent one
FN _land_play
    ldr w9, [x0, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    tbnz w1, #31, 1f
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_sound
1:  ret

; _land_voice(EN*, w1 sound id or -1): at the species' volume and a drawn pitch (Mob.makeSound). Without a
; sound nothing is drawn
FN _land_voice
    tbnz w1, #31, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    str w1, [sp, #24]
    mov x19, x0
    bl _ent_voice_pitch
    fmov s1, s0
    LROW x9, x19
    ldr s0, [x9, #LS_VOLUME]
    mov x0, x19
    ldr w1, [sp, #24]
    bl _land_play
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; _land_call(EN*): its ambient sound, now (Mob.playAmbientSound)
FN _land_call
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _land_new
    LROW x9, x19
    ldr w0, [x9, #LS_SND]
    ldr x9, [x9, #LS_AMBIENT]
    cbz x9, 1f
    mov x0, x19
    blr x9
1:  mov w1, w0
    mov x0, x19
    bl _land_voice
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ambient(x19 EN*): Mob.baseTick's part: one draw of 1000 every tick while it lives
Lambient:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldrsh w9, [x19, #LX_AMB]
    add w10, w9, #1
    strh w10, [x19, #LX_AMB]
    cmp w0, w9
    b.ge 1f
    bl Lquiet
    mov x0, x19
    bl _land_call
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; quiet(x19 EN*): the wait for the next ambient sound starts again
Lquiet:
    LROW x9, x19
    ldr w9, [x9, #LS_INTERVAL]
    neg w9, w9
    strh w9, [x19, #LX_AMB]
    ret

; event(EN*, w1 entity event): tells the renderer, if it listens
FN _land_event
    adrp x9, _passive_event_fn@PAGE
    ldr x9, [x9, _passive_event_fn@PAGEOFF]
    cbz x9, 1f
    br x9
1:  ret

; ---------------------------------------------------------------- for the species
; _land_wrap_*: a goal around another one, parameters WP
FN _land_wrap_use
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr x9, [x22, #WP_WHEN]
    cbz x9, 1f
    blr x9
    cbz w0, 9f
1:  ldr x10, [x22, #WP_GOAL]
    ldr x9, [x10, #GL_USE]
2:  mov x0, x19
    mov x1, x20
    mov x2, x21
    ldr x3, [x22, #WP_PARAMS]
    blr x9
9:  LEAVE
FN _land_wrap_cont
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr w9, [x22, #WP_BOTH]
    ldr x10, [x22, #WP_WHEN]
    cbz w9, 1f
    cbz x10, 1f
    blr x10
    cbz w0, 9f
1:  ldr x10, [x22, #WP_GOAL]
    ldp x11, x9, [x10, #GL_USE]
    cmp x9, #0
    csel x9, x11, x9, eq
    mov x0, x19
    mov x1, x20
    mov x2, x21
    ldr x3, [x22, #WP_PARAMS]
    blr x9
9:  LEAVE
FN _land_wrap_start
    ldr x9, [x3, #WP_START]
    cbz x9, 1f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    blr x9
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
1:  mov w10, #GL_START
    b Lwrapped
FN _land_wrap_stop
    mov w10, #GL_STOP
    b Lwrapped
FN _land_wrap_tick
    mov w10, #GL_TICK
Lwrapped:
    ldp x11, x3, [x3]
    ldr x9, [x11, x10]
    cbz x9, 1f
    br x9
1:  ret

; _land_any(EN*, x1 pred fn(EN* self, EN* it) -> w0, d0 sideways, d1 up and down) -> EN* or 0: the first, in
; the order they joined, of the living entities that touch its box grown by that and that pred takes
.set ANY_CAP, 200
FN _land_any
    ENTER 48 + ANY_CAP*8
    mov x19, x0
    mov x20, x1
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    ldp s16, s17, [x19, #EN_WIDTH]
    fcvt d16, s16
    fcvt d17, s17
    fmov d18, #0.5
    fmul d16, d16, d18
    fadd d16, d16, d0
    fadd d6, d3, d17
    fadd d6, d6, d1
    fsub d3, d3, d1
    fadd d5, d2, d16
    fsub d2, d2, d16
    fadd d7, d4, d16
    fsub d4, d4, d16
    stp d2, d3, [sp]
    stp d4, d5, [sp, #16]
    stp d6, d7, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #ANY_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x23, [x22], #8
    cmp x23, x19
    b.eq 1b
    ldr w9, [x23, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 1b
    mov x0, x19
    mov x1, x23
    blr x20
    cbz w0, 1b
    mov x0, x23
    LEAVE
8:  mov x0, #0
    LEAVE

; _land_block(EN*, w1 x, w2 y, w3 z) -> w0 state, w1 block id, x2 ST*
FN _land_block
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    str w0, [sp, #16]
    bl _st_rec
    mov x2, x0
    ldrh w1, [x0]                       ; ST_BLOCK
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _land_feet(EN*) -> w1 x, w2 y, w3 z of the block it is in. x0 stays. Leaf
FN _land_feet
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; _land_thunder(EN*) -> w0 1: Level.isThundering. Leaf
FN _land_thunder
    ldr x9, [x0, #EN_LEVEL]
    ldr s0, [x9, #LVL_THUNDER]
    fcvt d0, s0
    LFD d1, 0x3feccccccccccccd          ; 0.9
    fcmp d0, d1
    cset w0, gt
    ret

; _land_bite(EN*, who, s0 amount) -> w0 1 if it hurt: damage "mob_attack" by it
FN _land_bite
    LDG w2, ld_mobattack
; _land_bite_as(EN*, who, s0 amount, w2 damage type) -> w0 1 if it hurt
FN _land_bite_as
    mov x9, x0
    mov x0, x1
    mov w1, w2
    mov x2, x9
    cmp x0, #1
    b.lo 2f
    b.eq 1f
    b _ent_hurt
1:
    adrp x9, _passive_hurt_player_fn@PAGE
    ldr x9, [x9, _passive_hurt_player_fn@PAGEOFF]
    cbz x9, 2f
    br x9
2:  mov w0, #0
    ret

; _land_tgt(EN*, TI*) -> x0 who, 0 when it has none that lives. TI is filled in when x0 is set
FN _land_tgt
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, xzr, [sp, #16]
    bl _ai_target
    cbz x0, 9f
    str x0, [sp, #24]
    ldr x1, [sp, #16]
    bl _ai_info
    ldp x1, x9, [sp, #16]
    cbz w0, 8f
    ldr w10, [x1, #TI_FLAGS]
    tst w10, #TIF_ALIVE
    csel x0, x9, xzr, ne
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret
; _land_dist2(EN*, const f64[3]) -> d0 squared distance. Leaf
FN _land_dist2
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d0, d3, d4
    fadd d0, d0, d5
    ret
; _land_look_eyes(EN*, const TI*): looks at the target's eyes with the head's own speed
FN _land_look_eyes
    ldr d0, [x1, #TI_POS]
    ldr d1, [x1, #TI_EYEY]
    ldr d2, [x1, #TI_POS+16]
    b _ai_look_at

; _land_drop_hand(EN*): what it holds falls at its feet
FN _land_drop_hand
    ldr w9, [x0, #EN_EQUIP + SK_ITEM]
    cbz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x1, x0, #EN_EQUIP
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    bl _ent_drop
    ldr x0, [sp, #16]
    add x0, x0, #EN_EQUIP
    bl _item_clear
    ldp x29, x30, [sp], #32
1:  ret

; roll(EN*, cstr table, const SK *tool or 0, fn(x4, const SK*), x4): every stack a loot table gives about it
Lroll:
    ENTER LC_SIZE + LE_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x0, sp
    bl _loot_ctx_init
    add x0, sp, #LC_SIZE
    mov x1, x19
    bl _loot_entity
    add x9, sp, #LC_SIZE
    str x9, [sp, #LC_THIS]
    str x21, [sp, #LC_TOOL]
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #LC_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    mov x0, x20
    bl _loot_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, sp
    mov x2, x22
    mov x3, x23
    bl _loot_run
9:  LEAVE

; _land_gift(EN*, cstr table) -> w0 stacks: Entity.dropFromGiftLootTable: what the table gives falls at its feet
; _land_gift_at(EN*, cstr table, d0, d1, d2): the same somewhere else
FN _land_gift
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
FN _land_gift_at
    ENTER 48
    stp x0, xzr, [sp]
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    mov x2, #0
    ADR x3, Lgiven
    mov x4, sp
    bl Lroll
    ldr w0, [sp, #8]
    LEAVE
Lgiven:                                 ; ({EN*, count, f64[3]}*, const SK*)
    ldr w9, [x0, #8]
    add w9, w9, #1
    str w9, [x0, #8]
    ldr x9, [x0]
    ldp d0, d1, [x0, #16]
    ldr d2, [x0, #32]
    ldr x0, [x9, #EN_LEVEL]
    b _ent_drop

; _land_shed(EN*, cstr loot table, const SK *tool or 0, d0 how far above its feet, w3 ticks until it can be picked up) ->
; w0 how many: what shears or a brush take off it, one by one
FN _land_shed
    ENTER 32
    stp x0, xzr, [sp]
    str d0, [sp, #16]
    str w3, [sp, #24]
    mov x4, sp
    ADR x3, Lshed
    bl Lroll
    ldr w0, [sp, #8]
    LEAVE
Lshed:                                  ; ({EN*, i32 count, -, f64 up, i32 delay}*, const SK*)
    ENTER SK_SIZE
    mov x19, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    bl _item_copy
    ldr w20, [sp, #SK_COUNT]
    mov w9, #1
    str w9, [sp, #SK_COUNT]
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr x9, [x19]
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldr d3, [x19, #16]
    fadd d1, d1, d3
    ldr x0, [x9, #EN_LEVEL]
    mov x1, sp
    bl _ent_drop
    cbz x0, 1b
    ldr w9, [x19, #24]
    str w9, [x0, #EN_PICKUP]
    ldr w9, [x19, #8]
    add w9, w9, #1
    str w9, [x19, #8]
    b 1b
9:  mov x0, sp
    bl _item_clear
    LEAVE

; _animal_shear(EN*, LVL*) -> w0 1 when it was shorn: by a dispenser (blkgame.s) or by one of the species' clicks
FN _animal_shear
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr w0, [x0, #EN_TYPE]
    bl _animal_ops_of
    cbnz x0, 1f
    ldr x0, [sp, #16]                   ; passive.s owns sheep, which have no AO record
    ADR x1, Lsheep_sequence
    ldp x29, x30, [sp], #32
    b _passive_try_shear
1:
    ldr x9, [x0, #AO_NEW]
    ADR x10, _land_new
    cmp x9, x10
    mov w0, #0
    b.ne 9f
    ldr x0, [sp, #16]
    bl _land_new
    ldp x0, x1, [sp, #16]
    LROW x9, x0
    ldr x9, [x9, #LS_SHEAR]
    mov x2, x0
    mov w0, #0
    cbz x9, 9f
    mov x0, x2
    blr x9
9:  ldp x29, x30, [sp], #32
    ret

; Only a successful shear needs the world's named sequence. Keep world access out of passive.s.
Lsheep_sequence:                        ; (const char *name) -> XR*
    stp x0, x30, [sp, #-16]!
    bl _sv_seqs
    ldp x1, x30, [sp], #16
    b _loot_seq_get

; _land_particles(cstr type, w1 count, x2 const f64 at[3], s0 spread in x and z, s1 in y, s2 speed): as
; ServerLevel.sendParticles. An effect is white, at full power
FN _land_particles
    ENTER 144
    mov w19, w1
    mov x20, x2
    fmov w21, s0
    fmov w22, s1
    fmov w23, s2
    mov x1, x0
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    tbnz w0, #31, 9f
    mov w9, #-1                         ; color, power
    str w9, [sp, #128]
    MOV32 w9, 0x0000803f                ; 1.0f as the network has it
    str w9, [sp, #132]
    add x9, sp, #128
    mov x10, #8
    stp x0, x9, [sp]
    stp x10, xzr, [sp, #16]
    ldp x9, x10, [x20]
    ldr x11, [x20, #16]
    stp xzr, x9, [sp, #32]
    stp x10, x11, [sp, #48]
    stp x21, x22, [sp, #64]
    stp x21, x23, [sp, #80]
    stp x23, x23, [sp, #96]
    stp x19, xzr, [sp, #112]
    mov x0, #0
    mov x1, sp
    mov w2, #0
    adrp x16, _pt_on_particles@GOTPAGE
    ldr x16, [x16, _pt_on_particles@GOTPAGEOFF]
    blr x16
9:  LEAVE

; _land_flies(EN* with an AI block) -> w0: it finds its way through the air. Leaf
FN _land_flies
    ldr x9, [x0, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr w9, [x9, #SP_NAV]
    cmp w9, #NAV_FLY
    cset w0, eq
    ret

; _land_loose(EN*, EN *it) -> w0: an item that may be picked up. A pred for _land_any. Leaf
FN _land_loose
    ldr w9, [x1, #EN_TYPE]
    LDG w10, ld_item
    ldr w11, [x1, #EN_PICKUP]
    cmp w9, w10
    ccmp w11, #0, #0, eq
    cset w0, eq
    ret

; _land_afflict(who, w1 effect id or -1, w2 ticks): a level 1 effect with particles and icon
FN _land_afflict
    tbnz w1, #31, 9f
    cmp x0, #1
    b.lo 9f
    b.eq 1f
    mov w3, w2
    mov w2, #0
    mov w4, #6
    b _ent_add_effect
1:  adrp x9, _hostile_vt@PAGE
    ldr x0, [x9, _hostile_vt@PAGEOFF]   ; the VT* of the local player
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w9, #6
    stp w1, wzr, [sp, #16]
    stp w2, w9, [sp, #24]
    add x1, sp, #16
    bl _vit_effect_add
    ldp x29, x30, [sp], #32
9:  ret

; ---------------------------------------------------------------- age and love
; canageup(EN*) -> w0: a baby no golden dandelion holds back. Leaf
Lcanageup:
    LROW x11, x0
    ldr w11, [x11, #LS_FLAGS]
    ldr w9, [x0, #LX_AGE]
    ldrh w10, [x0, #LX_BITS]
    lsr w0, w9, #31
    and w10, w10, #LXB_LOCKED
    and w11, w11, #LSF_NOAGEUP
    orr w10, w10, w11
    cmp w10, #0
    csel w0, w0, wzr, eq
    ret

; _land_set_age(EN*, w1 age): AgeableMob.setAge. Keeps the baby flag, the size and the AI in step. Also for one that
; _ent_spawn just made (an egg that hatches) and that has had no tick yet
FN _land_set_age
    ldrb w9, [x0, #LX_SPEC]
    cbnz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _land_new
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
1:
    str w1, [x0, #LX_AGE]
    LROW x9, x0
    ldr w10, [x9, #LS_FLAGS]
    mov w11, #(LSF_AGEABLE | LSF_NOBABY)
    and w10, w10, w11
    cmp w10, #LSF_AGEABLE
    b.ne _land_sync
    ldr w10, [x0, #EN_FLAGS]
    lsr w11, w10, #7                    ; EF2_BABY
    eor w11, w11, w1, lsr #31
    tbz w11, #0, _land_sync             ; no change of size
    eor w10, w10, #EF2_BABY
    str w10, [x0, #EN_FLAGS]
    LLDP s0, s1, x9, LS_W
    ldr s2, [x9, #LS_E]
    tbz w1, #31, 1f
    ldp s0, s1, [x9, #LS_BABYW]
    ldr s2, [x9, #LS_BABYE]
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    str w1, [x29, #28]                  ; the row is not needed whole: it is read again
    bl _ent_set_size
    ldr x0, [sp, #16]
    bl _land_sync
    ldr x0, [sp, #16]
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 2f
    LROW x9, x0
    ldr x9, [x9, #LS_GROWN]
    cbz x9, 2f
    blr x9
2:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _land_age_up(EN*, w1 seconds, w2 forced): AgeableMob.ageUp
FN _land_age_up
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x0, #LX_AGE]
    mov w9, #20
    madd w1, w1, w9, w20
    cmp w1, #0
    csel w1, w1, wzr, lt                ; min(age + 20 s, 0)
    cbz w2, 1f
    ldr w9, [x0, #LX_FORCED]
    sub w10, w1, w20
    add w9, w9, w10
    str w9, [x0, #LX_FORCED]
    ldrb w9, [x0, #LX_FTIMER]
    cbnz w9, 1f
    mov w9, #40
    strb w9, [x0, #LX_FTIMER]
1:  bl _land_set_age
    ldr w9, [x19, #LX_AGE]
    cbnz w9, 2f
    mov x0, x19                         ; grown up: the forced share becomes a breeding pause
    ldr w1, [x19, #LX_FORCED]
    bl _land_set_age
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; agestep(x19 EN*): AgeableMob.aiStep and Animal.aiStep (ai.rs ageable_animal_step), with the draws of the
; particles in vanilla's order
Lagestep:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    LLDP w9, w10, x19, LX_AGE
    ldrh w11, [x19, #LX_FTIMER]         ; both timers
    orr w9, w9, w10
    orr w9, w9, w11
    cbz w9, 99f
    ldrb w11, [x19, #LX_FTIMER]
    cbz w11, 2f
    tst w11, #3
    b.ne 1f
    mov w1, #3
    bl Ldraws
1:  ldrb w9, [x19, #LX_FTIMER]
    sub w9, w9, #1
    strb w9, [x19, #LX_FTIMER]
2:  LROW x9, x19
    ldr w20, [x9, #LS_FLAGS]
    tbz w20, #0, 6f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 4f
    mov x0, x19
    bl Lcanageup
    ldr w1, [x19, #LX_AGE]
    cbz w0, 3f
    add w1, w1, #1
    mov x0, x19
    bl _land_set_age
    b 4f
3:  cmp w1, #0
    b.le 4f
    sub w1, w1, #1
    str w1, [x19, #LX_AGE]
4:  ldrb w9, [x19, #LX_LOCKT]
    cbz w9, 6f
    tbnz w9, #0, 5f
    mov w1, #3
    bl Ldraws
5:  ldrb w9, [x19, #LX_LOCKT]
    sub w9, w9, #1
    strb w9, [x19, #LX_LOCKT]
6:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    LLDP w9, w10, x19, LX_AGE
    cmp w9, #0
    csel w10, w10, wzr, eq
    cmp w10, #0
    b.le 8f
    sub w10, w10, #1
    str w10, [x19, #LX_LOVE]
    mov w11, #10
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 9f
    mov w20, #3                         ; a heart: its speed, then its place
7:  add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w20, w20, #1
    b.ne 7b
    mov w1, #3
    bl Ldraws
    b 9f
8:  str w10, [x19, #LX_LOVE]
9:  mov x0, x19
    bl _land_sync
99: ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _land_takes_food(EN*) -> 1 if its food breeds or grows it now (ai.rs takes_food). Leaf
FN _land_takes_food
    LLDP w9, w10, x0, LX_AGE
    cbnz w9, Lcanageup
    cmp w10, #0
    cset w0, le
    ret

; _land_feed(EN*) -> 1 if it took its food: a baby grows a tenth of what is left, an adult falls in love for
; 600 ticks (ai.rs feed_animal)
FN _land_feed
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _land_takes_food
    cbz w0, 9f
    ldr w9, [x19, #LX_AGE]
    cbz w9, 1f
    neg w9, w9
    mov w10, #20
    sdiv w9, w9, w10
    scvtf s0, w9
    LFS s1, 0x3dcccccd                  ; 0.1f
    fmul s0, s0, s1
    fcvtzs w1, s0
    mov x0, x19
    mov w2, #1
    bl _land_age_up
    b 2f
1:  mov x0, x19
    bl _land_love
2:  LROW x9, x19
    ldr x9, [x9, #LS_EAT]
    cbz x9, 3f
    mov x0, x19
    blr x9
3:  ldr w9, [x19, #LX_LOVE]
    cmp w9, #0
    b.le 4f
    mov x0, x19
    mov w1, #18
    bl _land_event
4:  mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _land_love(EN*): Animal.setInLove by the local player
FN _land_love
    mov w9, #600
    str w9, [x0, #LX_LOVE]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    LSTP x10, x11, x0, LX_CAUSE
    ldrh w9, [x0, #LX_BITS]
    orr w9, w9, #LXB_CAUSE
    strh w9, [x0, #LX_BITS]
    b _land_sync

; ---------------------------------------------------------------- the player's click
; _land_interact(EN*, SK *held or NULL, LVL*) -> PR_*, as _passive_interact: golden dandelion, the species,
; food (game/mobs/creatures/mod.rs interact_mob)
FN _land_interact
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _land_new
    mov w22, #0                         ; the held item, 0 for an empty hand
    cbz x20, 1f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr w22, [x20, #SK_ITEM]
1:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, Lpass
    LROW x23, x19

    ; golden dandelion on a baby: growth stops, or starts again from the beginning
    LDG w9, ld_golden
    cmp w22, w9
    b.ne 3f
    ldr w9, [x23, #LS_FLAGS]
    tst w9, #LSF_FIRST
    b.eq 11f
    ldr x9, [x23, #LS_CLICK]
    mov x0, x19
    mov w1, w22
    mov x2, x21
    mov x3, x20
    blr x9
    tbz w0, #31, Lanswer
11: ldr w9, [x19, #LX_AGE]
    tbz w9, #31, 3f
    ldrb w9, [x19, #LX_LOCKT]
    cbnz w9, 3f
    LDG w0, ld_nolock
    tbnz w0, #31, 2f
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbnz w0, 3f
2:  ldrh w25, [x19, #LX_BITS]
    eor w25, w25, #LXB_LOCKED
    strh w25, [x19, #LX_BITS]
    mov x0, x19
    ldr w1, [x23, #LS_BABYAGE]
    bl _land_set_age
    mov w9, #40
    strb w9, [x19, #LX_LOCKT]
    LDG w1, ld_unlock
    tbz w25, #0, 21f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    LDG w1, ld_lock
21: tbnz w1, #31, Lconsumed
    ldp d0, d1, [x19, #EN_POS]          ; from the middle of its block
    ldr d2, [x19, #EN_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x21
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    b Lconsumed

3:  ldr x9, [x23, #LS_CLICK]
    cbz x9, 4f
    mov x0, x19
    mov w1, w22
    mov x2, x21
    mov x3, x20
    blr x9
    tbz w0, #31, Lanswer
    ; Animal.mobInteract: its food. A click with food it does not want still ends here
4:  cbz w22, Lpass
    ldr w9, [x23, #LS_FLAGS]
    tst w9, #LSF_ANIMAL
    b.eq Lpass
    mov x0, x19
    mov w1, w22
    bl _land_is_food
    cbz w0, Lpass
    mov x0, x19
    bl _land_feed
    cbnz w0, Lconsumed
    mov w0, #PR_HANDLED
Lanswer:
    LEAVE
Lpass:
    mov w0, #PR_PASS
    LEAVE
Lconsumed:
    mov w0, #PR_CONSUMED
    LEAVE

; _land_is_food(EN*, w1 item) -> w0
FN _land_is_food
    LROW x9, x0
    ldr w0, [x9, #LS_FOOD]
    orr w9, w0, w1
    tbnz w9, #31, 1f
    cbz w1, 1f
    b _tag_has
1:  mov w0, #0
    ret

; ---------------------------------------------------------------- spawning
; _land_finalize(EN*, LVL*, w2 reason, x3 PG* or NULL): Mob.finalizeSpawn. The caller zeroes the group before
; the first member of a pack. Draws from the level's random in the order of mobs/finalize.rs
FN _land_finalize
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w22, w2
    mov x21, x3
    cbnz x21, 1f
    mov x21, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
1:  bl _land_new
    LROW x23, x19
    mov x0, x19
    mov x1, x20
    mov w2, w22
    mov x3, x21
    ldr x9, [x23, #LS_FINALIZE]
    cbz x9, 2f
    blr x9
    b 9f
2:  ldr w9, [x23, #LS_FLAGS]
    tbz w9, #0, 3f
    bl _land_fin_age
    b 9f
3:  bl _land_fin_mob
9:  LEAVE

; _land_fin_group(PG*, w1 babies allowed, s0 chance): the first member's AgeableMobGroupData. A later one
; finds what the first left. Leaf
FN _land_fin_group
    ldr w9, [x0, #PG_KIND]
    cbnz w9, 1f
    mov w9, #1
    stp w9, w1, [x0, #PG_KIND]
    str s0, [x0, #PG_CHANCE]
1:  ret

; _land_fin_age(EN*, LVL*, -, PG*): AgeableMob.finalizeSpawn, then Mob's
FN _land_fin_age
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x3
    mov x0, x3
    mov w1, #1
    LFS s0, 0x3d4ccccd                  ; 0.05f
    bl _land_fin_group
    ldp w9, w10, [x21, #PG_BABIES-8]    ; size, kind
    ldr w10, [x21, #PG_BABIES]
    cbz w10, 1f
    cmp w9, #0
    b.le 1f
    add x0, x20, #LVL_RNG
    bl _lr_float
    ldr s1, [x21, #PG_CHANCE]
    fcmp s0, s1
    b.hi 1f
    LROW x9, x19
    ldr w1, [x9, #LS_BABYAGE]
    mov x0, x19
    bl _land_set_age
1:  ldr w9, [x21, #PG_SIZE]
    add w9, w9, #1
    str w9, [x21, #PG_SIZE]
    mov x0, x19
    mov x1, x20
    bl _land_fin_mob
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _land_fin_mob(EN*, LVL*): Mob.finalizeSpawn: the follow range's bonus and which hand
FN _land_fin_mob
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    add x0, x20, #LVL_RNG
    bl _lr_double
    str d0, [sp, #32]
    add x0, x20, #LVL_RNG
    bl _lr_double
    ldr d1, [sp, #32]
    fsub d0, d1, d0
    LFD d1, 0x3fbd66cf41f212d8          ; 0.11485000000000001
    fmul d0, d0, d1
    str d0, [x19, #LX_FOLLOW]
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    fmov d1, #1.0
    fadd d0, d1, d0
    ldr d1, [x9, #AI_FOLLOW]
    fmul d0, d1, d0
    str d0, [x9, #AI_FOLLOW]
    mov x0, x19
    bl _nav_visits
1:  add x0, x20, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3d4ccccd                  ; 0.05f
    ldr w9, [x19, #LD_FLAGS]
    orr w10, w9, #LDF_LEFT
    fcmp s0, s1
    csel w9, w10, w9, mi
    str w9, [x19, #LD_FLAGS]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- breeding
; _land_breed(EN *parent, EN *partner) -> EN *child or NULL: the end of BreedGoal and
; Animal.spawnChildFromBreeding. One to seven experience from the parent's random, before the child unless
; the species says otherwise; the child draws its constructor's values, then inherits (LS_CHILD).
FN _land_breed
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x21, [x0, #EN_LEVEL]
    LROW x22, x19
    mov w23, #0
    ldr w9, [x22, #LS_FLAGS]
    tst w9, #LSF_ORBLATE
    b.ne 1f
    bl Lorb
1:  mov x0, x19
    mov x1, x20
    bl _land_credit
    mov w25, w0
    bl Lrested                          ; both rest for 6000 ticks
    mov x0, x21
    ldr w1, [x19, #EN_TYPE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    mov x24, x0
    cbz x24, 9f
    bl _land_new
    movi v0.2d, #0
    add x9, x24, #EN_YAW                ; all eight angles
    stp q0, q0, [x9]
    ldr x9, [x22, #LS_CHILD]
    cbz x9, 2f
    mov x0, x24
    mov x1, x19
    mov x2, x20
    blr x9
2:  mov x0, x24
    ldr w1, [x22, #LS_BABYAGE]
    bl _land_set_age
    ldr w9, [x22, #LS_FLAGS]
    tst w9, #LSF_ORBLATE
    b.eq 3f
    bl Lorb
3:  cbz w25, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x24
    bl _adv_bred
9:  mov x0, x24
    LEAVE
; _land_credit(EN *parent, EN *partner) -> w0 1: the local player fed them: who fed the parent counts, else who fed the partner
; (breeding_credit). Asked before they rest, which forgets it. Leaf, x9-x12
FN _land_credit
    ldrh w9, [x0, #LX_BITS]
    add x10, x0, #LX_CAUSE
    tst w9, #LXB_CAUSE
    b.ne 1f
    ldrh w9, [x1, #LX_BITS]
    add x10, x1, #LX_CAUSE
    tst w9, #LXB_CAUSE
    b.ne 1f
    mov w0, #0
    ret
1:  ldp x11, x12, [x10]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    ret
; _land_view(double out[3], s0 pitch, s1 yaw): Entity.calculateViewVector with Horizon's own steps of the sine table. _jm_look
; turns by pi first and may meet the neighbouring one
FN _land_view
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    stp d10, d11, [sp, #48]
    mov x19, x0
    MOV32 w9, 0x3c8efa35                ; pi / 180
    fmov s2, w9
    fmul s0, s0, s2
    fcvt d8, s0
    fneg s1, s1
    fmul s1, s1, s2
    fcvt d9, s1
    fmov d0, d8
    bl _jm_cos
    fmov s10, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d0, s0
    str d0, [x19, #8]
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s10
    fcvt d0, s0
    str d0, [x19]
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s10
    fcvt d0, s0
    str d0, [x19, #16]
    ldp d10, d11, [sp, #48]
    ldp d8, d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret
; _land_picked(EN *item, EN *animal): LivingEntity.onItemPickup: tells the advancements when the player threw it. Before
; anything is taken off the stack
FN _land_picked
    ldr w9, [x0, #EN_DATA0+4]           ; IE_BITS of itement.s
    tbz w9, #0, 9f
    LLDP x9, x10, x0, EN_EXTRA          ; IE_THROWER
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 9f
    mov x2, x1
    add x1, x0, #EN_STACK
    mov w0, #TR_THROWN_ITEM_PICKED_UP_BY_ENTITY
    b _adv_item_entity
9:  ret
; rested(x19, x20): finalizeSpawnChildFromBreeding: the pause, no love, hearts
Lrested:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #6000
    LSTP w9, wzr, x19, LX_AGE
    LSTP w9, wzr, x20, LX_AGE
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_CAUSE
    strh w9, [x19, #LX_BITS]
    ldrh w9, [x20, #LX_BITS]
    and w9, w9, #~LXB_CAUSE
    strh w9, [x20, #LX_BITS]
    mov x0, x19
    bl _land_sync
    mov x0, x20
    bl _land_sync
    mov x0, x19
    mov w1, #18
    bl _land_event
    ldp x29, x30, [sp], #16
    ret
; _land_rest(EN*, EN *partner): that alone, for those that lay an egg
FN _land_rest
    ENTER
    mov x19, x0
    mov x20, x1
    bl _land_credit
    cbz w0, 1f
    mov x0, x19
    mov x1, x20
    mov x2, #0
    bl _adv_bred
1:  bl Lrested
    LEAVE
; _land_orb(EN*): Animal.finalizeSpawnChildFromBreeding's experience alone
FN _land_orb
    ENTER
    mov x19, x0
    ldr x21, [x0, #EN_LEVEL]
    bl Lorb
    LEAVE
; orb(x19 EN*, x21 LVL*): experience at the parent; no draw when mobs drop nothing
Lorb:
    ADR x9, _passive_mob_drops
    ldr w9, [x9]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    add w1, w0, #1
    adrp x9, _passive_orb_fn@PAGE
    ldr x9, [x9, _passive_orb_fn@PAGEOFF]
    cbz x9, 2f
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    blr x9
2:  ldp x29, x30, [sp], #16
1:  ret

; _land_egg_baby(EN *child, const EN *parent): a spawn egg on its own kind: AgeableMob.getBreedOffspring
; with itself as the partner
FN _land_egg_baby
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    bl _land_new
    LROW x9, x19
    ldr x9, [x9, #LS_CHILD]
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    mov x2, x20
    blr x9
1:  LROW x9, x19
    ldr w1, [x9, #LS_BABYAGE]
    mov x0, x19
    bl _land_set_age
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- death
; _land_xp(EN*) -> w0: drops.rs base_experience: 1 to 3 from its own random, nothing for the young
FN _land_xp
    ldr w9, [x0, #LX_AGE]
    tbnz w9, #31, 8f
    LROW x9, x0
    ldr x9, [x9, #LS_XP]
    cbz x9, 1f
    br x9
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

; _land_loot(EN*, LT*): what the loot tables may ask about it
FN _land_loot
    ldrb w9, [x0, #LX_SPEC]
    cbz w9, 1f
    LROW x9, x0
    ldr x9, [x9, #LS_LOOT]
    cbz x9, 1f
    br x9
1:  ret

; ---------------------------------------------------------------- the tick and damage
; _land_tick(EN*): one tick of an animal simulated here, called by the entity module
FN _land_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _land_new
    LROW x9, x19
    ldr x9, [x9, #LS_BEGIN]
    cbz x9, 0f
    mov x0, x19
    blr x9
    cbz w0, 9f
0:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 1f
    ADR x10, Lambient                   ; drawn inside the living tick, after the base tick's own draws
    ADR x9, _ent_ambient_fn
    str x10, [x9]
1:  mov x0, x19
    LROW x9, x19
    ldr x1, [x9, #LS_PRE]
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    csel x1, x1, xzr, ne
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #15, 3f                    ; EF2_REMOVED
    bl Lagestep
    LROW x9, x19
    ldr x9, [x9, #LS_STEP]
2:  cbz x9, 9f
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    br x9
3:  tbnz w9, #0, 9f                     ; it went with its death, not to nothing
    ldr w10, [x19, #EN_DEATHTIME]
    cmp w10, #20
    b.lt 9f
    LROW x9, x19
    ldr x9, [x9, #LS_GONE]
    b 2b
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _land_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> 1 if it took damage
FN _land_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    bl _land_new
    LROW x22, x19
    ldr x9, [x22, #LS_HURT]
    cbz x9, 1f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    fmov s0, s8
    blr x9
    cbz w0, 99f
    cmp w0, #2
    csinc w0, w0, wzr, ne               ; 2: it took nothing, but the blow landed
    b.eq 99f
    fmov s8, s0
1:  mov x24, #0                         ; a voice of its own takes the type's place for this hit
    ldr x9, [x22, #LS_HSOUND]
    cbz x9, 2f
    mov x0, x19
    blr x9
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 2f
    ldr w10, [x19, #EN_TYPE]
    add x24, x9, x10, lsl #3
    ldr x26, [x24]
    stp w0, w1, [x24]
2:  ldr x9, [x22, #LS_STRUCK]
    cbz x9, 21f
    ADR x9, ld_victim
    str x19, [x9]
    ADR x9, _ent_struck_fn
    ADR x10, Lstruck
    str x10, [x9]
21: ldr w25, [x19, #EN_HURTTIME]        ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x19, #EN_HURTTIME]
    mov x0, x19
    mov w1, w20
    mov x2, x21
    fmov s0, s8
    bl _ent_living_hurt
    mov w23, w0
    ADR x9, _ent_struck_fn
    str xzr, [x9]
    ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 3f
    str w25, [x19, #EN_HURTTIME]
    b 4f
3:  ldr s0, [x19, #EN_HEALTH]           ; Mob.playHurtSound: the wait for the ambient sound starts again
    fcmp s0, #0.0
    b.ls 4f
    bl Lquiet
4:  cbz x24, 5f
    str x26, [x24]
5:  ldr x9, [x22, #LS_HURTEND]
    cbz x9, 6f
    mov x0, x19
    mov w1, w20
    mov w2, w23
    mov x3, x21
    blr x9
6:  mov w0, w23
99: LEAVE
; struck(EN*, w1 damage type, x2 attacker): entity.s calls it through _ent_struck_fn; what it changes may change the voice
Lstruck:
    ADR x9, ld_victim
    ldr x9, [x9]
    cmp x9, x0
    b.eq 1f
    ret
1:  ENTER
    mov x19, x0
    ADR x9, _ent_struck_fn
    str xzr, [x9]
    LROW x20, x19
    ldr x9, [x20, #LS_STRUCK]
    blr x9
    ldr x9, [x20, #LS_HSOUND]
    cbz x9, 9f
    mov x0, x19
    blr x9
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 9f
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #3
    stp w0, w1, [x9]
9:  LEAVE

; ---------------------------------------------------------------- saving
; _land_nbt_write(EN*, NW*): its own fields into the open compound (entity_nbt.rs)
FN _land_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    bl _land_new
    LROW x21, x19
    ldr w22, [x21, #LS_FLAGS]
    tbz w22, #0, 1f
    ldrsw x2, [x19, #LX_AGE]
    LNUM _nbtw_int, "Age"
    ldrh w2, [x19, #LX_BITS]
    and w2, w2, #LXB_LOCKED
    LNUM _nbtw_byte, "AgeLocked"
    ldrsw x2, [x19, #LX_FORCED]
    LNUM _nbtw_int, "ForcedAge"
1:  tbz w22, #1, 2f
    ldrsw x2, [x19, #LX_LOVE]
    LNUM _nbtw_int, "InLove"
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_CAUSE
    b.eq 2f
    mov x0, x20
    CSTR x1, "LoveCause"
    add x2, x19, #LX_CAUSE
    bl _land_uuid_write
2:  ldr x9, [x21, #LS_WRITE]
    cbz x9, 3f
    mov x0, x19
    mov x1, x20
    blr x9
3:  LEAVE

; _land_uuid_write(NW*, x1 name or NULL in a list, const u64[2]): as four ints
FN _land_uuid_write
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x2]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
    ret

; _land_uuid_read(const NV*, x1 key, u64[2] out) -> w0 1 when it is an int[4]
FN _land_uuid_read
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #64]
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    add x1, sp, #16
    ldr x2, [sp, #64]
    ldp x29, x30, [sp], #80
    cmp w0, #11
    b.eq _land_uuid_of
    mov w0, #0
    ret
; _land_uuid_of(-, const NV *int array, u64[2] out) -> w0 1. Leaf
FN _land_uuid_of
    ldr w9, [x1, #20]                   ; NV_COUNT
    cmp w9, #4
    b.ne 1f
    ldr x9, [x1]                        ; NV_PTR: big-endian in place
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    stp x10, x11, [x2]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; _land_nbt_int(const NV*, x1 key, w2 when missing) -> w0
FN _land_nbt_int
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w2, [sp, #64]
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    cbz w0, 1f
    cmp w0, #6                          ; numbers only
    b.hi 1f
    add x0, sp, #16
    bl _nbtr_int
    b 2f
1:  ldr w0, [sp, #64]
2:  ldp x29, x30, [sp], #80
    ret

; _land_nbt_pos(const NV*, x1 key, i32[3] out) -> w0 1 when it is an int[3]
FN _land_nbt_pos
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #64]
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    mov w9, w0
    mov w0, #0
    cmp w9, #11
    b.ne 1f
    ldr w9, [sp, #16+20]
    cmp w9, #3
    b.ne 1f
    ldr x9, [sp, #16]
    ldr x2, [sp, #64]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x2]
    str w12, [x2, #8]
    mov w0, #1
1:  ldp x29, x30, [sp], #80
    ret

; _land_nbt_name(const NV*, x1 key, const cstr *names) -> w0 index of its text in the list, with or without
; "minecraft:", or -1
FN _land_nbt_name
    stp x29, x30, [sp, #-208]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x2
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    add x0, sp, #32
    add x1, sp, #80
    mov x2, #120
    bl _nbtr_str
    cmp w0, #0
    b.le 8f
    add x20, sp, #80
    mov x0, x20
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x20, #10
    cmp w0, #0
    csel x20, x9, x20, eq
    mov w9, #0
1:  str w9, [sp, #200]
    ldr x0, [x19, w9, uxtw #3]
    cbz x0, 8f
    mov x1, x20
    bl _strcmp
    ldr w9, [sp, #200]
    cbz w0, 9f
    add w9, w9, #1
    b 1b
8:  mov w9, #-1
9:  mov w0, w9
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #208
    ret

; _land_nbt_read(EN*, const NV *compound): the same fields back. Missing numbers are 0
FN _land_nbt_read
    ENTER
    mov x19, x0
    mov x20, x1
    bl _land_new
    LROW x21, x19
    ldr w22, [x21, #LS_FLAGS]
.macro LRINT key
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #0
    bl _land_nbt_int
.endm
    tbz w22, #0, 1f
    LRINT "ForcedAge"
    str w0, [x19, #LX_FORCED]
    LRINT "AgeLocked"
    ldrh w9, [x19, #LX_BITS]
    tst w0, #0xff
    cset w0, ne
    bfi w9, w0, #0, #1
    strh w9, [x19, #LX_BITS]
    LRINT "Age"
    mov w1, w0
    mov x0, x19
    bl _land_set_age
1:  tbz w22, #1, 2f
    LRINT "InLove"
    str w0, [x19, #LX_LOVE]
    mov x0, x20
    CSTR x1, "LoveCause"
    add x2, x19, #LX_CAUSE
    bl _land_uuid_read
    ldrh w9, [x19, #LX_BITS]
    bfi w9, w0, #1, #1
    strh w9, [x19, #LX_BITS]
2:  ldr x9, [x21, #LS_READ]
    cbz x9, 3f
    mov x0, x19
    mov x1, x20
    blr x9
3:  mov x0, x19
    bl _land_sync
    LEAVE
.include "leadweak.inc"
.globl _lead_move
.weak_definition _lead_move
_lead_move:                             ; lead.s
    ret
.endif
