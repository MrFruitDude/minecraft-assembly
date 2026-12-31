; Scenes of src/piglin.s with the real modules around it: piglins, piglin brutes and hoglins on a stone floor. The helpers
; (Lw_*, Lspawn, AT, WFILL) are those of t_hostile.s, which this file includes; it is built like that test's real scenes:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   tools/t.sh piglin hostile entity ../test/stub_piston aicore path projectile explode vitals combat item player ray blocks \
;     rng nbt json pack jmath ../test/stub_level ../test/stub_hostile
; Expected numbers are Horizon's rules (mobs/piglin.rs, mobs/finalize.rs) or worked out next to the check.
.set PIGLIN_SCENES, 1
.include "t_hostile.s"
.include "piglin.inc"
.set BRUTE, 30          ; in Lnames
.set PIGLIN, 22
.set HOGLIN, 23
.set ZPIGLIN, 21

; Lp_reset(w0 LVL_DIM): a new scene at night; nobody wears gold
Lp_reset:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    ADR x9, _stub_level
    ldr w10, [sp, #16]
    str w10, [x9, #LVL_DIM]
    ADR x9, _hostile_gold
    str wzr, [x9]
    ldp x29, x30, [sp], #32
    ret
; Lp_mob(w0 species, d0-d2) -> EN*, finalised, with a mind
Lp_mob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lw_mob
    str x0, [sp, #16]
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lp_adult(w0 species, d0-d2) -> EN*: the first grown one of some tries, with nothing in its hands
Lp_adult:
    ENTER 32
    mov w19, w0
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov w20, #1
1:  mov w0, w19
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl Lw_mob
    mov x21, x0
    add x0, x21, #EN_RNG
    mov w1, w20
    bl _lr_seed
    mov x0, x21
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    ldr w9, [x21, #EN_FLAGS]
    tbz w9, #7, 2f                      ; EF2_BABY
    mov x0, x21
    bl _ent_remove
    add w20, w20, #1
    b 1b
2:  str xzr, [x21, #EN_EQUIP]
    mov x0, x21
    LEAVE
; Lp_hit(x0 EN*, s0 amount, x2 attacker)
Lp_hit:
    ENTER 16
    mov x19, x0
    mov x20, x2
    str s0, [sp]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    ldr s0, [sp]
    mov x2, x20
    CKCALL _ent_hurt
    LEAVE
; Lp_ticks(w0 n)
Lp_ticks:
    ENTER
    mov w19, w0
1:  cbz w19, 2f
    bl Lw_tick
    sub w19, w19, #1
    b 1b
2:  LEAVE
; Lp_heal(): the player is whole again
Lp_heal:
    ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ret

; ---------------------------------------------------------------- brutes
; Attack damage 7 and a golden axe: the first hit is printed. It attacks who wears gold as well
Lp_brutefight:
    ENTER 32
    mov w0, #1
    bl Lp_reset
    AT 6.5, 1.0, 0.5
    bl Lw_player
    ADR x9, _hostile_gold
    mov w10, #1
    str w10, [x9]
    AT 0.5, 1.0, 0.5
    mov w0, #BRUTE
    bl Lp_mob
    mov x19, x0
    CSTR x0, "minecraft:golden_axe"
    bl _item_find
    ldr w9, [x19, #EN_EQUIP]
    cmp w0, w9
    cset w0, eq
    CHECK "a brute holds a golden axe", x9
    mov x0, x19
    bl _piglin_rec
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a brute has a mind", x20
    ldr w9, [x20, #PR_HOME]
    ldr w10, [x20, #PR_HOME + 4]
    ldr w11, [x20, #PR_HOME + 8]
    ldr w12, [x20, #PR_HASHOME]
    cmp w9, #0
    ccmp w10, #1, #0, eq
    ccmp w11, #0, #0, eq
    ccmp w12, #2, #0, eq                ; the nether
    cset w0, eq
    CHECK "it lives where it came into the world", x12
    mov x0, x19
    CKCALL _hostile_xp
    cmp w0, #20                         ; and 1 to 3 for the axe, unless that is sure to drop
    ccmp w0, #23, #2, hi
    cset w9, ls
    mov x10, x0
    mov w0, w9
    CHECK "it is worth 21 to 23", x10
    bl Lp_heal
    mov w22, #0
    movi d9, #0
1:  bl Lw_tick
    add w22, w22, #1
    bl Lw_health
    fmov s1, #20.0
    fcmp s0, s1
    b.mi 2f
    cmp w22, #300
    b.ne 1b
2:  fsub s9, s1, s0
    fcvtzs w23, s9
    CSTR x0, "  brute: first hit on tick %d, %d damage\n"
    mov w1, w22
    mov w2, w23
    bl Lsay
    cmp w22, #300
    cset w0, ne
    CHECK "a brute hits a player in gold", x22
    ldr w9, [x20, #PR_ACT]
    cmp w9, #PA_FIGHT
    cset w0, eq
    CHECK "and its activity is the fight", x9
    ldr w9, [x19, #EN_FLAGS]
    ubfx w0, w9, #10, #1
    CHECK "and shows it", x9
    LEAVE

; Outside the nether it turns into a zombified piglin on tick 301, and keeps the axe
Lp_bruteturn:
    ENTER
    mov w0, #0
    bl Lp_reset
    AT 30.5, 1.0, 30.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #BRUTE
    bl Lp_mob
    mov x19, x0
    CSTR x0, "minecraft:zombified_piglin"
    bl _ent_find
    mov w20, w0
    mov w22, #0
1:  bl Lw_tick
    add w22, w22, #1
    ldr w9, [x19, #EN_TYPE]
    cmp w9, w20
    b.eq 2f
    mov w9, #400
    cmp w22, w9
    b.ne 1b
2:  mov w9, #301
    cmp w22, w9
    cset w0, eq
    CHECK "a brute turns on tick 301", x22
    CSTR x0, "minecraft:golden_axe"
    bl _item_find
    ldr w9, [x19, #EN_EQUIP]
    cmp w0, w9
    cset w0, eq
    CHECK "and keeps its axe", x9
    mov x0, x19
    bl _piglin_rec
    cmp x0, #0
    cset w0, eq
    CHECK "and has lost its mind", xzr
    LEAVE

; A brute the player hits tells the piglins around it (AbstractPiglin, broadcastAngerTarget); a baby is told nothing
Lp_brutecalls:
    ENTER
    mov w0, #1
    bl Lp_reset
    AT 0.5, 1.0, 12.5
    bl Lw_player
    ADR x9, _hostile_gold               ; piglins leave them alone, brutes do not
    mov w10, #1
    str w10, [x9]
    AT 0.5, 1.0, 0.5
    mov w0, #BRUTE
    bl Lp_mob
    mov x19, x0
    AT 4.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov x20, x0
    AT -4.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov x21, x0
    mov w0, #45                         ; the sensors have run twice
    bl Lp_ticks
    ldr x9, [x20, #EN_TARGET]
    ldr x10, [x21, #EN_TARGET]
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    CHECK "piglins leave a player in gold alone", x9
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    bl Lp_hit
    mov w0, #5
    bl Lp_ticks
    ldr x9, [x20, #EN_TARGET]
    ldr x10, [x21, #EN_TARGET]
    cmp x9, #1
    ccmp x10, #1, #0, eq
    cset w0, eq
    CHECK "until a brute calls them", x9
    LEAVE

; ---------------------------------------------------------------- piglins
; one piglin and the player eight blocks away; w0 1 = in gold, w1 the difficulty. -> x0 EN*
Lp_pair:
    ENTER
    mov w19, w0
    mov w0, #1
    bl Lp_reset
    AT 8.5, 1.0, 0.5
    bl Lw_player
    ADR x9, _hostile_gold
    str w19, [x9]
    AT 0.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    LEAVE
Lp_gold:
    ENTER
    mov w0, #1
    bl Lp_pair
    mov x19, x0
    mov w21, #0
    mov w20, #0
1:  bl Lw_tick
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #0
    cinc w21, w21, ne
    add w20, w20, #1
    cmp w20, #300
    b.ne 1b
    cmp w21, #0
    cset w0, eq
    CHECK "gold on the player: no attack in 300 ticks", x21
    ADR x9, _hostile_gold
    str wzr, [x9]
    mov w20, #0
2:  bl Lw_tick
    add w20, w20, #1
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    b.eq 3f
    cmp w20, #100
    b.ne 2b
3:  CSTR x0, "  piglin: after the player on tick %d without gold\n"
    mov w1, w20
    bl Lsay
    cmp w20, #60                        ; its sensor every 20 ticks, the goal every tenth on average
    cset w0, ls
    CHECK "without it soon", x20
    ADR x9, _hostile_gold               ; and now it goes on: only a new look would stop it
    mov w10, #1
    str w10, [x9]
    mov w0, #10
    bl Lp_ticks
    ldr x9, [x19, #EN_TARGET]
    CSTR x0, "  piglin: target %d ten ticks after the gold is back\n"
    mov w1, w9
    bl Lsay
    LEAVE

; it runs from a zombified piglin nearer than 6 blocks, and from a soul torch it does not come near
Lp_flight:
    ENTER
    mov w0, #1
    bl Lp_reset
    AT 0.5, 1.0, 30.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov x19, x0
    AT 4.5, 1.0, 0.5
    mov w0, #ZPIGLIN
    bl Lp_mob
    mov x20, x0
    mov x0, x19
    bl _piglin_rec
    mov x21, x0
    mov w22, #0
    mov w23, #0
    movi d8, #0
1:  bl Lw_tick
    add w22, w22, #1
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    ccmp w23, #0, #0, eq
    csel w23, w22, w23, eq
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 16]
    ldr d2, [x20, #EN_POS]
    ldr d3, [x20, #EN_POS + 16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    fmaxnm d8, d8, d0
    cmp w22, #200
    b.ne 1b
    CSTR x0, "  piglin: runs from a zombified piglin on tick %d, up to %d blocks away\n"
    mov w1, w23
    fcvtzs w2, d8
    bl Lsay
    sub w9, w23, #1
    cmp w9, #45
    cset w0, lo
    CHECK "a piglin avoids a zombified piglin", x23
    fmov d0, #8.0
    fcmp d8, d0
    cset w0, gt
    fcvtzs w9, d8
    CHECK "and gets away from it", x9
    LEAVE

; a soul torch between it and nothing else: over 400 ticks it is never within 3 blocks once it has seen it
Lp_repel:
    ENTER
    mov w0, #1
    bl Lp_reset
    AT 0.5, 1.0, 30.5
    bl Lw_player
    CSTR x0, "minecraft:soul_torch"
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #1
    mov w3, #0
    mov w5, #0
    bl _lvl_set
    AT 0.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov x19, x0
    mov x0, x19
    bl _piglin_rec
    mov x21, x0
    mov w22, #0
    movi d8, #0
1:  bl Lw_tick
    add w22, w22, #1
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 16]
    fmov d2, #3.5
    fmov d3, #0.5
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    fmaxnm d8, d8, d0
    cmp w22, #40
    b.ne 2f
    ldr w9, [x21, #PR_HASREP]
    ldp w10, w11, [x21, #PR_REP]
    ldr w12, [x21, #PR_REP + 8]
    cmp w9, #1
    ccmp w10, #3, #0, eq
    ccmp w11, #1, #0, eq
    ccmp w12, #0, #0, eq
    cset w0, eq
    CHECK "it finds the soul torch", x9
2:  cmp w22, #200
    b.ne 1b
    CSTR x0, "  piglin: up to %d blocks from a soul torch\n"
    fcvtzs w1, d8
    bl Lsay
    fmov d0, #7.0
    fcmp d8, d0
    cset w0, gt
    fcvtzs w9, d8
    CHECK "and walks away from it", x9
    LEAVE

; ---------------------------------------------------------------- hoglins
; it hits one of three piglins, which are more than hoglins: it runs, and does not fight on
Lp_hog:
    ENTER
    mov w0, #1
    bl Lp_reset
    AT 30.5, 1.0, 30.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #HOGLIN
    bl Lp_adult
    mov x19, x0
    AT 3.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov x20, x0
    AT 3.5, 1.0, 3.5
    mov w0, #PIGLIN
    bl Lp_adult
    AT 3.5, 1.0, -3.5
    mov w0, #PIGLIN
    bl Lp_adult
    mov w0, #45
    bl Lp_ticks
    mov x0, x19
    bl _piglin_rec
    mov x21, x0
    ldp w9, w10, [x21, #PR_NPIG]
    cmp w9, #3
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "a hoglin counts three piglins", x9
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    cset w22, eq
    mov x0, x19
    mov x1, x20
    CKCALL _piglin_hoghit
    mov w0, #1
    bl Lp_ticks
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    cset w0, eq
    CHECK "it strikes one and runs", x9
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #0
    cset w0, eq
    CHECK "with no target", x9
    ldr w9, [x21, #PR_AVOIDTTL]
    sub w9, w9, #100
    cmp w9, #301
    cset w0, ls
    CHECK "for 5 to 20 seconds", x9
    LEAVE

; what a save keeps comes back
.zerofill __DATA,__bss,Lpnw,256,4
Lp_saves:
    ENTER 128
    mov w0, #1
    bl Lp_reset
    AT 30.5, 1.0, 30.5
    bl Lw_player
    mov w22, #0
1:  AT -7.5, 1.0, 9.5
    mov w0, #PIGLIN
    mov w9, #BRUTE
    cmp w22, #1
    csel w0, w9, w0, eq
    bl Lp_adult
    mov x19, x0
    bl _piglin_rec
    mov x20, x0
    mov w9, #2
    str w9, [x20, #PR_GUARDED]
    mov w9, #333
    str w9, [x20, #PR_ANGER]
    MOV64 x9, 0x0102030405060708
    MOV64 x10, 0x1112131415161718
    str x9, [x20, #PR_UUID]
    str x10, [x20, #PR_UUID + 8]
    mov x9, #0x7fffffffffffffff
    str x9, [x20, #PR_HUNT]
    mov w9, #77
    str w9, [x20, #PR_UNIV]
    ADR x0, Lpnw
    bl _nbtw_init
    ADR x0, Lpnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lpnw
    CKCALL _hostile_nbt_write
    ADR x0, Lpnw
    bl _nbtw_end
    AT 3.5, 1.0, 3.5
    ldr w9, [x19, #EN_TYPE]
    mov w1, w9
    ADR x0, _stub_level
    bl _ent_spawn
    mov x21, x0
    ADR x9, Lpnw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    CKCALL _hostile_nbt_read
    mov x0, x21
    bl _piglin_rec
    mov x23, x0
    cmp x0, #0
    cset w0, ne
    CHECK "one from a save has a mind", x22
    cbz x23, 9f
    ldr w9, [x23, #PR_ANGER]
    ldr x10, [x23, #PR_ANGRY]
    ldr x11, [x20, #PR_UUID]
    ldr x12, [x23, #PR_UUID]
    ldr x13, [x20, #PR_UUID + 8]
    ldr x14, [x23, #PR_UUID + 8]
    cmp w9, #333
    ccmp x10, #1, #0, eq
    ccmp x11, x12, #0, eq
    ccmp x13, x14, #0, eq
    cset w0, eq
    CHECK "its anger comes back", x9
    cbnz w22, 2f
    ldr x9, [x23, #PR_HUNT]
    mov x10, #0x7fffffffffffffff
    ldr w11, [x23, #PR_UNIV]
    cmp x9, x10
    mov w12, #77
    ccmp w11, w12, #0, eq
    cset w0, eq
    CHECK "a piglin's hunt and universal anger", x9
    b 3f
2:  ldr w9, [x23, #PR_HOME]
    ldr w10, [x23, #PR_HOME + 4]
    ldr w11, [x23, #PR_HOME + 8]
    ldr w12, [x23, #PR_HASHOME]
    cmn w9, #8                          ; -7.5, 1.0, 9.5
    ccmp w10, #1, #0, eq
    ccmp w11, #9, #0, eq
    ccmp w12, #2, #0, eq
    cset w0, eq
    CHECK "a brute's home", x12
3:  ADR x0, Lpnw
    bl _nbtw_free
    add w22, w22, #1
    cmp w22, #2
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- gold
.set OFFHAND, EN_EQUIP + SK_SIZE
.set HD_FLAGS, EN_DATA0+8       ; hostile.s
.set HDF_LOOT, 16
.set IE_BITS, EN_DATA0+4        ; itement.s
.set IE_THROWER, EN_EXTRA
.weak_definition _save_path     ; entsave.s names it, nothing here is saved to a file
.globl _save_path
_save_path:
    mov x0, #0
    ret
.weak_definition _mobench       ; mobgear.s: no enchanted gear at a spawn
.globl _mobench
_mobench:
    ret
.zerofill __DATA,__bss,Lgseqs,32,4
.globl _sv_seqs                 ; the world's random sequences
_sv_seqs:
    ADR x0, Lgseqs
    ret
.zerofill __DATA,__bss,Lgn,4,2      ; item entities, how many things they hold, and of these ingots
.zerofill __DATA,__bss,Lgsum,4,2
.zerofill __DATA,__bss,Lglast,8,3
.zerofill __DATA,__bss,Lgtype,4,2
; Lg_drop(x0 item name, w1 count, d0-d2) -> EN* on the ground, to be taken at once and at rest
Lg_drop:
    ENTER 48
    stp d0, d1, [sp, #32]
    fmov d8, d2
    mov w20, w1
    bl _item_find
    mov w1, w0
    mov w2, w20
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    bl _item_set
    ADR x0, _stub_level
    mov x1, sp
    ldp d0, d1, [sp, #32]
    fmov d2, d8
    CKCALL _ent_drop
    cbz x0, 1f
    str wzr, [x0, #EN_PICKUP]
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL + 16]
1:  LEAVE
; Lg_count(): what lies around -> Lgn, Lgsum, Lglast
Lg_count:
    ENTER
    ADR x9, Lgn
    str wzr, [x9]
    ADR x9, Lgsum
    str wzr, [x9]
    ADR x9, Lglast
    str xzr, [x9]
    CSTR x0, "minecraft:item"
    bl _ent_find
    ADR x9, Lgtype
    str w0, [x9]
    ADR x0, _stub_level
    ADR x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, Lgn
    ldr w0, [x9]
    LEAVE
1:  ldp w9, w10, [x0, #EN_TYPE]
    ADR x11, Lgtype
    ldr w11, [x11]
    cmp w9, w11
    b.ne 2f
    MOV32 w11, EF2_REMOVED
    tst w10, w11
    b.ne 2f
    ADR x9, Lgn
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, Lgsum
    ldr w10, [x9]
    ldr w11, [x0, #EN_STACK + SK_COUNT]
    add w10, w10, w11
    str w10, [x9]
    ADR x9, Lglast
    str x0, [x9]
2:  ret
; Lg_is(x0 const SK*, x1 name, w2 count) -> w0 1
Lg_is:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    ldp w9, w10, [x19]
    cmp w9, w0
    ccmp w10, w20, #0, eq
    cset w0, eq
    LEAVE
; Lg_put(x0 SK*, x1 name, w2 count)
Lg_put:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, w20
    bl _item_set
    LEAVE
; Lg_pig(w0 baby) -> x0 EN* with nothing on, x1 PR*. The player stands at 8.5, 1, 0.5 in gold; it cannot turn (overworld
; piglins would), and its children are grown ones made small
Lg_pig:
    ENTER
    mov w20, w0
    mov w0, #1
    bl Lp_pair
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w20, #7, #1                 ; EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov w22, #6
    add x21, x19, #EN_EQUIP
1:  mov x0, x21
    bl _item_clear
    add x21, x21, #SK_SIZE
    subs w22, w22, #1
    b.ne 1b
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_LOOT
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    bl _piglin_rec
    mov x1, x0
    mov x0, x19
    LEAVE

; an ingot on the ground, and one handed over: 119 ticks in the other hand, then a trade for the player
Lg_barter:
    ENTER 32
    mov w22, #0
1:  mov w0, #0
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    cbnz w22, 2f
    CSTR x0, "minecraft:gold_ingot"
    mov w1, #3
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    mov x21, x0
    bl Lw_tick
    ldr w9, [x21, #EN_STACK + SK_COUNT]
    cmp w9, #2
    cset w0, eq
    CHECK "it takes one ingot of three", x9
    mov x0, x21
    bl _ent_remove
    b 3f
2:  mov x0, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #5
    bl Lg_put
    mov x0, x19
    mov x1, sp
    ADR x2, _stub_level
    CKCALL _piglin_give
    mov w21, w0
    ldr w9, [sp, #SK_COUNT]
    cmp w21, #2                         ; PR_CONSUMED, and the stack is the caller's
    ccmp w9, #5, #0, eq
    cset w0, eq
    CHECK "it takes an ingot from the player", x21
    mov x0, x19
    mov x1, sp
    ADR x2, _stub_level
    CKCALL _piglin_give
    mov w9, w0
    cmp w0, #0
    cset w0, eq
    CHECK "but no second one while it admires", x9
3:  add x0, x19, #OFFHAND
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_is
    CHECK "the ingot is in its other hand", x22
    mov w23, #0
4:  bl Lg_count
    cbnz w0, 5f
    bl Lw_tick
    add w23, w23, #1
    cmp w23, #200
    b.ne 4b
5:  CSTR x0, "  piglin: way %d, the trade flies after %d ticks\n"
    mov w1, w22
    mov w2, w23
    bl Lsay
    sub w9, w23, #118                   ; 119 of its own ticks, the first may be the one it took it in
    cmp w9, #3
    cset w0, lo
    CHECK "after 119 ticks", x23
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    cset w0, eq
    CHECK "its other hand is empty then", x9
    ADR x9, Lglast
    ldr x24, [x9]
    cbz x24, 8f
    ldp d0, d1, [x24, #EN_VEL]
    fcmp d0, #0.0
    cset w0, gt
    CHECK "towards the player", x22
    ldr w9, [x24, #IE_BITS]
    add x10, x24, #IE_THROWER
    ldp x10, x11, [x10]
    ldp x12, x13, [x19, #EN_UUID]
    and w9, w9, #1
    cmp w9, #1
    ccmp x10, x12, #0, eq
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "and it is known as the thrower", x9
    ldr w0, [x24, #EN_STACK]
    CSTR x1, "minecraft:gold_ingot"
    mov w25, w0
    mov x0, x1
    bl _item_find
    cmp w0, w25
    cset w0, ne
    CHECK "not the ingot again", x25
8:  add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    LEAVE

; many trades: each gives one kind of thing the table has, and no trade is empty
Lg_trades:
    ENTER
    mov w0, #0
    bl Lg_pig
    mov x19, x0
    mov w22, #0
    mov w23, #0
1:  add x0, x19, #OFFHAND
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_put
    mov x0, x19
    CKCALL _piglin_admired
    bl Lg_count
    cmp w0, #1
    cinc w23, w23, eq
    ADR x9, Lglast
    ldr x0, [x9]
    cbz x0, 2f
    bl _ent_remove
2:  add w22, w22, #1
    cmp w22, #100
    b.ne 1b
    cmp w23, #100
    cset w0, eq
    CHECK "100 ingots give 100 trades", x23
    LEAVE

; a hit ends the admiring: a grown one's ingot is lost, a child keeps it in its hand. piglin_admire_tests.rs,
; piglin_admire_hit_keeps_baby_gold_and_cancels_adult_barter
Lg_hit:
    ENTER
    mov w22, #0
1:  mov w0, w22
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:gold_ingot"
    mov w1, #1
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    bl Lw_tick
    add x0, x19, #OFFHAND
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_is
    CHECK "both kinds admire an ingot", x22
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    bl Lp_hit
    mov w0, #2
    bl Lp_ticks
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    cset w0, eq
    CHECK "a hit empties that hand", x22
    add x0, x19, #EN_EQUIP
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_is
    cmp w0, w22
    cset w0, eq
    CHECK "a child keeps it", x22
    bl Lg_count
    mov w9, w0
    cmp w0, #0
    cset w0, eq
    CHECK "and there is no trade", x9
    add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    LEAVE

; how far it reaches, without its brain: a_piglin_without_a_brain_turn_picks_up_by_box_reach
.section __DATA,__const
.p2align 3
Lgreach: .double 1.0, 1.85, 1.0
    .quad 1
    .double 1.0, 2.0, 1.0
    .quad 0
    .double 1.0, 1.5, 2.5
    .quad 1
    .double 1.5, 1.5, 1.0
    .quad 0
.text
Lg_reach:
    ENTER
    mov w22, #0
1:  mov w0, #0
    bl Lg_pig
    mov x19, x0
    str wzr, [x1, #PR_TURN]
    ADR x23, Lgreach
    add x23, x23, x22, lsl #5
    ldr d0, [x23]
    str d0, [x19, #EN_POS + 8]
    CSTR x0, "minecraft:gold_ingot"
    mov w1, #1
    ldp d0, d1, [x23, #8]
    fmov d2, #0.5
    bl Lg_drop
    ADR x9, _stub_level                 ; the list of what lies around is made once a tick
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, x22
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    mov x0, x19
    CKCALL _piglin_look
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    ldr w10, [x23, #24]
    cmp w9, w10
    cset w0, eq
    CHECK "takes what its box, a block wider, touches", x22
    add w22, w22, #1
    cmp w22, #4
    b.ne 1b
    ; piglin_without_can_pick_up_loot_leaves_gold
    mov w0, #0
    bl Lg_pig
    mov x19, x0
    ldr w9, [x19, #HD_FLAGS]
    bic w9, w9, #HDF_LOOT
    str w9, [x19, #HD_FLAGS]
    CSTR x0, "minecraft:gold_ingot"
    mov w1, #1
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    mov w0, #30
    bl Lp_ticks
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    cset w0, eq
    CHECK "without CanPickUpLoot gold stays", x9
    LEAVE

; it walks to gold it sees, and to none it cannot want
Lg_walk:
    ENTER
    mov w22, #0
1:  mov w0, #0
    bl Lg_pig
    mov x19, x0
    CSTR x0, "minecraft:gold_block"
    CSTR x9, "minecraft:cobblestone"
    cmp w22, #0
    csel x0, x0, x9, eq
    mov w1, #1
    AT -5.5, 1.0, 0.5
    bl Lg_drop
    mov x21, x0
    mov w23, #0
2:  bl Lw_tick
    add w23, w23, #1
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cbnz w9, 3f
    cmp w23, #200
    b.ne 2b
3:  CSTR x0, "  piglin: %d: has it after %d ticks\n"
    mov w1, w22
    mov w2, w23
    bl Lsay
    cmp w22, #0
    b.ne 4f
    cmp w23, #100
    cset w0, ls
    CHECK "fetches a gold block six blocks away", x23
    b 5f
4:  cmp w23, #200
    cset w0, eq
    CHECK "and leaves cobblestone", x23
5:  add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    LEAVE

; where things go: nuggets whole into its pack, food eaten and then not wanted for 200 ticks, gold armour on, a crossbow in
; hand, repellents never
Lg_goes:
    ENTER
    mov w0, #0
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:gold_nugget"
    mov w1, #40
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    bl Lw_tick
    add x0, x20, #PR_PACK
    CSTR x1, "minecraft:gold_nugget"
    mov w2, #40
    bl Lg_is
    CHECK "40 nuggets go into its pack", x19
    CSTR x0, "minecraft:gold_nugget"
    mov w1, #40
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    bl Lw_tick
    ldr w9, [x20, #PR_PACK + SK_COUNT]
    ldr w10, [x20, #PR_PACK + SK_SIZE + SK_COUNT]
    cmp w9, #64
    ccmp w10, #16, #0, eq
    cset w0, eq
    CHECK "40 more fill the stack up", x9
    CSTR x0, "minecraft:porkchop"
    mov w1, #2
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    mov x21, x0
    mov w0, #100
    bl Lp_ticks
    ldr w9, [x21, #EN_STACK + SK_COUNT]
    cmp w9, #1
    cset w0, eq
    CHECK "it eats one porkchop and leaves the next", x9
    mov w23, #100
    b 2f
1:  bl Lw_tick
    add w23, w23, #1
2:  bl Lg_count
    cbz w0, 3f
    cmp w23, #600
    b.ne 1b
3:  CSTR x0, "  piglin: eats again after %d ticks\n"
    mov w1, w23
    bl Lsay
    mov w9, w23
    sub w10, w23, #200
    cmp w10, #100
    cset w0, ls
    CHECK "200 ticks later that one too", x9
    mov w0, #0
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:golden_helmet"
    mov w1, #1
    AT 0.5, 1.0, 0.5
    bl Lg_drop
    bl Lw_tick
    add x0, x19, #OFFHAND
    CSTR x1, "minecraft:golden_helmet"
    mov w2, #1
    bl Lg_is
    CHECK "a golden helmet is admired first", x19
    mov w0, #125
    bl Lp_ticks
    add x0, x19, #EN_EQUIP + 5*SK_SIZE
    CSTR x1, "minecraft:golden_helmet"
    mov w2, #1
    bl Lg_is
    CHECK "then on its head", x19
    CSTR x0, "minecraft:crossbow"
    mov w1, #1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl Lg_drop
    bl Lw_tick
    add x0, x19, #EN_EQUIP
    CSTR x1, "minecraft:crossbow"
    mov w2, #1
    bl Lg_is
    CHECK "a crossbow is taken in hand at once", x19
    CSTR x0, "minecraft:soul_torch"
    mov w1, #1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl Lg_drop
    mov x21, x0
    mov w0, #5
    bl Lp_ticks
    ldr w9, [x21, #EN_STACK + SK_COUNT]
    cmp w9, #1
    cset w0, eq
    CHECK "a soul torch never", x9
    LEAVE

; a full pack: the thing it admired is thrown away. Death and a change of kind: the pack falls. And a save keeps it
Lg_pack:
    ENTER 128
    mov w0, #0
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    mov w22, #0
1:  add x0, x20, #PR_PACK
    add x0, x0, x22, lsl #5
    CSTR x1, "minecraft:gold_block"
    mov w2, #64
    bl Lg_put
    add w22, w22, #1
    cmp w22, #8
    b.ne 1b
    add x0, x19, #OFFHAND
    CSTR x1, "minecraft:bell"
    mov w2, #1
    bl Lg_put
    add x0, x19, #EN_EQUIP              ; a better thing in hand, so the bell is for the pack
    CSTR x1, "minecraft:golden_sword"
    mov w2, #1
    bl Lg_put
    mov x0, x19
    CKCALL _piglin_admired
    bl Lg_count
    ADR x9, Lglast
    ldr x0, [x9]
    cbz x0, 2f
    add x0, x0, #EN_STACK
    CSTR x1, "minecraft:bell"
    mov w2, #1
    bl Lg_is
2:  CHECK "a full pack: the bell flies away", x0
    ADR x9, Lglast
    ldr x0, [x9]
    cbz x0, 3f
    bl _ent_remove
3:  ; the save
    ADR x0, Lpnw
    bl _nbtw_init
    ADR x0, Lpnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lpnw
    CKCALL _hostile_nbt_write
    ADR x0, Lpnw
    bl _nbtw_end
    AT 3.5, 1.0, 3.5
    ldr w1, [x19, #EN_TYPE]
    ADR x0, _stub_level
    bl _ent_spawn
    mov x21, x0
    ADR x9, Lpnw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    CKCALL _hostile_nbt_read
    mov x0, x21
    bl _piglin_rec
    mov x23, x0
    cbz x0, 9f
    add x0, x23, #PR_PACK + 7*SK_SIZE
    CSTR x1, "minecraft:gold_block"
    mov w2, #64
    bl Lg_is
    CHECK "a save keeps all eight stacks", x23
    ADR x0, Lpnw
    bl _nbtw_free
    ; a change of kind with something in its other hand
    add x0, x21, #OFFHAND
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_put
    mov w9, #50
    str w9, [x23, #PR_USING]
    mov x0, x21
    CKCALL _piglin_drops
    bl Lg_count
    ADR x9, Lgsum
    ldr w9, [x9]
    cmp w0, #9
    mov w10, #513
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "a change of kind drops ingot and pack", x9
    mov x0, x21
    CKCALL _piglin_drops
    bl Lg_count
    mov w9, w0
    cmp w0, #9
    cset w0, eq
    CHECK "only once", x9
    mov x0, x19
    CKCALL _piglin_death
    bl Lg_count
    mov w9, w0
    cmp w0, #17
    cset w0, eq
    CHECK "a death drops the pack", x9
9:  LEAVE

; the player mines gold ore, or opens a chest: every idle grown piglin within 16 blocks is after them, gold or not. A chest
; only those that see it: a wall hides one. piglins.rs anger_piglins
Lg_anger:
    ENTER 32
    mov w22, #0                         ; 0 gold ore is mined, 1 a chest is opened behind a wall, 2 without the wall, 3 stone is
1:  mov w0, #0                          ; mined, 4 in creative mode, 5 it stands 17 blocks away, 6 a baby, 7 it admires gold
    cmp w22, #6
    cset w0, eq
    bl Lg_pig
    mov x19, x0
    mov x20, x1
    cmp w22, #1
    b.ne 2f
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 4, 1, -8, 4, 6, 8
2:  cmp w22, #4
    b.ne 3f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    orr w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
3:  cmp w22, #5
    b.ne 4f
    AT -8.51, 1.0, 0.5
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS + 16]
4:  cmp w22, #7
    b.ne 5f
    add x0, x19, #OFFHAND
    CSTR x1, "minecraft:gold_ingot"
    mov w2, #1
    bl Lg_put
    mov w9, #50
    str w9, [x20, #PR_USING]
5:  CSTR x0, "minecraft:nether_gold_ore"
    CSTR x9, "minecraft:chest"
    CSTR x10, "minecraft:stone"
    sub w11, w22, #1
    cmp w11, #2
    cset w23, lo
    csel x0, x9, x0, lo
    cmp w22, #3
    csel x0, x10, x0, eq
    bl _st_find
    mov w1, w0
    ADR x0, _stub_level
    mov w2, w23
    CKCALL _piglin_guarded
    ldr x9, [x19, #EN_TARGET]
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_TGT]
    ldr w10, [x20, #PR_ANGER]
    cmp w22, #0
    ccmp w22, #2, #4, ne
    cset w11, eq                        ; expected
    mov w12, #600
    mul w12, w12, w11
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "who hears of their gold", x22
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    bic w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    cbnz w22, 6f
    ; the anger lasts although the player wears gold
    mov w0, #100
    bl Lp_ticks
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_TGT]
    cmp x9, #1
    cset w0, eq
    CHECK "100 ticks later it still is", x9
6:  add w22, w22, #1
    cmp w22, #8
    b.ne 1b
    LEAVE

; three piglins that may hunt and one hoglin: one begins, the others join, all wait for the next hunt, and they celebrate
; where it died
.zerofill __DATA,__bss,Lghunt,32,3
Lg_hunt:
    ENTER 32
    mov w0, #1
    bl Lp_reset
    AT 30.5, 1.0, 30.5
    bl Lw_player
    ADR x9, _hostile_gold
    mov w10, #1
    str w10, [x9]
    ADR x24, Lghunt
    mov w22, #0
1:  scvtf d0, w22
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, #PIGLIN
    bl Lp_adult
    str x0, [x24, w22, uxtw #3]
    mov x23, x0
    add x0, x0, #EN_EQUIP
    CSTR x1, "minecraft:golden_sword"
    mov w2, #1
    bl Lg_put
    mov x0, x23
    bl _piglin_rec
    mov x9, #-1
    str x9, [x0, #PR_HUNT]
    add w22, w22, #1
    cmp w22, #3
    b.ne 1b
    AT 6.5, 1.0, 0.5
    mov w0, #HOGLIN
    bl Lp_adult
    mov x19, x0
    fmov s0, #12.0
    str s0, [x19, #EN_HEALTH]
    mov w20, #0
    mov w25, #0                         ; most hunters at once
    mov w26, #0                         ; hunts that wait
2:  bl Lw_tick
    add w20, w20, #1
    mov w22, #0
    mov w23, #0
    mov w26, #0
3:  ldr x0, [x24, w22, uxtw #3]
    ldr x9, [x0, #EN_AI]
    ldr x9, [x9, #AI_TGT]
    cmp x9, x19
    cinc w23, w23, eq
    bl _piglin_rec
    ldr x9, [x0, #PR_HUNT]
    sub x9, x9, #1
    mov w10, #2400
    cmp x9, x10
    cinc w26, w26, lo
    add w22, w22, #1
    cmp w22, #3
    b.ne 3b
    cmp w23, w25
    csel w25, w23, w25, hi
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 4f                      ; EF2_ALIVE
    cmp w20, #600
    b.ne 2b
4:  CSTR x0, "  piglin: %d hunters, the hoglin falls on tick %d, %d wait for the next\n"
    mov w1, w25
    mov w2, w20
    mov w3, w26
    bl Lsay
    cmp w25, #3
    cset w0, eq
    CHECK "all three hunt", x25
    cmp w26, #3
    cset w0, eq
    CHECK "and will not hunt again for a while", x26
    cmp w20, #600
    cset w0, lo
    CHECK "the hoglin falls", x20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fcvtms w9, d0
    fcvtms w10, d2
    stp w9, w10, [sp]
    mov w0, #2
    bl Lp_ticks
    mov w22, #0
    mov w23, #0
5:  ldr x0, [x24, w22, uxtw #3]
    bl _piglin_rec
    ldr w9, [x0, #PR_CELEB]
    ldr w10, [x0, #PR_HASHOME]
    cmp w9, #290
    ccmp w10, #1, #0, gt
    cinc w23, w23, eq
    add w22, w22, #1
    cmp w22, #3
    b.ne 5b
    cmp w23, #0
    cset w0, ne
    CHECK "who had it as a target celebrates", x23
    mov w0, #305
    bl Lp_ticks
    mov w22, #0
    mov w23, #0
6:  ldr x0, [x24, w22, uxtw #3]
    bl _piglin_rec
    ldr w9, [x0, #PR_CELEB]
    cmp w9, #0
    cinc w23, w23, ne
    add w22, w22, #1
    cmp w22, #3
    b.ne 6b
    cmp w23, #0
    cset w0, eq
    CHECK "for 300 ticks", x23
    LEAVE

; ---------------------------------------------------------------- babies that ride: who rides whom is a small table here
; ({i32 vehicle, rider}[16]); vehicle.s has the real one
.zerofill __DATA,__bss,Lvl,16*8,3
.zerofill __DATA,__bss,Lvoff,4,2        ; how often somebody got off
.globl _veh_of, _veh_link, _veh_riders, _veh_count, _veh_off
_veh_of:
    ADR x9, Lvl
    mov w10, #16
1:  ldp w11, w12, [x9], #8
    cmp w12, w0
    ccmp w11, #0, #4, eq
    b.ne 2f
    subs w10, w10, #1
    b.ne 1b
    mov w11, #0
2:  mov w0, w11
    ret
_veh_count:
    ADR x9, Lvl
    mov w10, #16
    mov w2, #0
1:  ldp w11, w12, [x9], #8
    cmp w11, w0
    cinc w2, w2, eq
    subs w10, w10, #1
    b.ne 1b
    mov w0, w2
    mov w1, #0
    ret
_veh_link:
    ADR x9, Lvl
1:  ldr w10, [x9], #8
    cbnz w10, 1b
    stp w0, w1, [x9, #-8]
    mov w0, #1
    ret
_veh_riders:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr w0, [x0, #EN_ID]
    ADR x9, Lvl
    mov w10, #16
1:  ldp w11, w12, [x9], #8
    cmp w11, w0
    b.eq 2f
    subs w10, w10, #1
    b.ne 1b
    mov w0, #0
    b 3f
2:  mov w0, w12
    bl _ent_by_id
    ldr x1, [sp, #16]
    str x0, [x1]
    mov w0, #1
3:  ldp x29, x30, [sp], #32
    ret
_veh_off:
    ldr w0, [x0, #EN_ID]
    ADR x9, Lvl
    mov w10, #16
1:  ldp w11, w12, [x9], #8
    cmp w12, w0
    b.eq 2f
    subs w10, w10, #1
    b.ne 1b
    ret
2:  str xzr, [x9, #-8]
    ADR x9, Lvoff
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
; Lg_small(w0 species, d0-d2) -> EN* a baby of it
Lg_small:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lp_adult
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #128                    ; EF2_BABY
    str w9, [x0, #EN_FLAGS]
    ldp x29, x30, [sp], #32
    ret
; Two baby piglins and a baby hoglin: they wait 10 to 40 seconds, walk there, one gets on the hoglin, the other on top
; of it or not at all, and after 10 to 30 seconds they get off. A hit takes one down at once
Lg_ride:
    ENTER 16
    ADR x9, Lvl
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    stp q0, q0, [x9, #64]
    stp q0, q0, [x9, #96]
    ADR x9, Lvoff
    str wzr, [x9]
    mov w0, #1
    bl Lp_reset
    AT 24.5, 1.0, 0.5                   ; near enough that they do not stand around: 32 blocks
    bl Lw_player
    ADR x9, _hostile_gold
    mov w10, #1
    str w10, [x9]
    AT 0.5, 1.0, 0.5
    mov w0, #PIGLIN
    bl Lg_small
    mov x19, x0
    bl _piglin_rec
    mov x20, x0
    AT 4.5, 1.0, 0.5
    mov w0, #HOGLIN
    bl Lg_small
    mov x21, x0
    mov w22, #0
    mov w23, #0                         ; when it wants to
1:  str wzr, [x19, #EN_NOACTION]        ; spawn.s does it for whoever a player is near
    str wzr, [x21, #EN_NOACTION]
    bl Lw_tick
    add w22, w22, #1
    ldr w9, [x20, #PR_RIDETTL]
    cmp w9, #0
    ccmp w23, #0, #0, gt
    csel w23, w22, w23, eq
    cbz w23, 11f                        ; it has walked up to it for 60 ticks: now the hoglin takes a step towards it,
    sub w9, w22, w23                    ; for it gets on only from nearer than a block
    cmp w9, #60
    b.ne 11f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr d3, [x21, #EN_POS]
    fsub d3, d3, d0
    str d3, [sp]
    fmov d3, #0.75
    fadd d0, d0, d3
    stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS + 16]
    mov x0, x21
    bl _ent_moved
11: ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbnz w0, 2f
    mov w9, #2000
    cmp w22, w9
    b.ne 1b
2:  mov w24, w0
    CSTR x0, "  piglin: a baby wants to ride on tick %d and does on tick %d\n"
    mov w1, w23
    mov w2, w22
    bl Lsay
    ldr w9, [x21, #EN_ID]
    cmp w9, w24
    cset w0, eq
    CHECK "a baby gets on the baby hoglin", x24
    ldp d0, d1, [x19, #EN_POS]
    ldp d2, d3, [x21, #EN_POS]
    ldr d1, [x19, #EN_POS + 16]
    ldr d3, [x21, #EN_POS + 16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmov d1, #1.5
    fcmp d0, d1
    cset w0, lt
    CHECK "from where it stands beside it", x22
    ldr d0, [sp]
    fmov d1, #2.0
    fcmp d0, d1
    cset w0, mi
    CHECK "it had walked up to it, from 4 blocks away", x22
    ldr w9, [x20, #PR_ACT]
    cmp w9, #PA_RIDE
    cset w0, eq
    CHECK "that is what it does", x9
    ; another one: onto the first
    AT 0.0, 1.0, 0.0
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS + 16]
    fmov d3, #0.5
    fadd d0, d0, d3
    mov w0, #PIGLIN
    bl Lg_small
    mov x25, x0
    bl _piglin_rec
    mov x26, x0
    mov w9, #300
    str w9, [x26, #PR_RIDETTL]
    mov w9, #PA_RIDE
    str w9, [x26, #PR_ACT]
    add x0, x26, #PR_RIDE
    mov x1, x21
    bl _ai_remember
    mov w22, #0
3:  bl Lw_tick
    add w22, w22, #1
    ldr w0, [x25, #EN_ID]
    bl _veh_of
    cbnz w0, 4f
    cmp w22, #100
    b.ne 3b
4:  mov w24, w0
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    cset w0, eq
    CHECK "a second baby sits on the first", x24
    ; hit the upper one
    mov x0, x25
    fmov s0, #1.0
    mov x2, #0
    bl Lp_hit
    mov w0, #25
    bl Lp_ticks
    ldr w0, [x25, #EN_ID]
    bl _veh_of
    mov w9, w0
    cmp w0, #0
    cset w0, eq
    CHECK "a hit takes it down", x9
    ; the time is over
    ldr w23, [x20, #PR_RIDETTL]
    mov w22, #0
5:  bl Lw_tick
    add w22, w22, #1
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 6f
    cmp w22, #700
    b.ne 5b
6:  sub w9, w23, w22
    CSTR x0, "  piglin: gets off after %d ticks, %d were left\n"
    mov w1, w22
    mov w2, w23
    mov w24, w9
    bl Lsay
    add w9, w24, #1
    cmp w9, #3
    cset w0, lo
    CHECK "and gets off when its time is over", x24
    LEAVE

; ---------------------------------------------------------------- hoglins that are fed: ai.rs feed_animal, breeding
.data
.p2align 3
.globl _passive_orb_fn, _passive_event_fn, _passive_mob_drops
_passive_orb_fn: .quad Lgorb
_passive_event_fn: .quad Lgevent
_passive_mob_drops: .quad 1
.zerofill __DATA,__bss,Lgxp,4,2
.zerofill __DATA,__bss,Lghearts,4,2
.zerofill __DATA,__bss,Lgbred,4,2
.zerofill __DATA,__bss,Lgkid,8,3
.zerofill __DATA,__bss,Lgfood,32,4
.text
Lgorb:
    ADR x9, Lgxp
    str w1, [x9]
    ret
Lgevent:
    cmp w1, #18
    b.ne 1f
    ADR x9, Lghearts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ret
.globl _adv_bred
_adv_bred:
    ADR x9, Lgbred
    mov w10, #1
    str w10, [x9]
    ret
; Lg_feed(x0 hoglin, x1 item name) -> w0 PR_*
Lg_feed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x0, Lgfood
    mov w2, #3
    bl Lg_put
    ldr x0, [sp, #16]
    ADR x1, Lgfood
    ADR x2, _stub_level
    CKCALL _hoglin_give
    ldp x29, x30, [sp], #32
    ret
; each: a baby hoglin, and not one of the two in Lghunt
Lg_kid:
    ldr w9, [x0, #EN_TYPE]
    ldr x10, [x1]
    ldr w11, [x10, #EN_TYPE]
    cmp w9, w11
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #7, 1f
    ADR x9, Lgkid
    str x0, [x9]
1:  ret
Lg_love:
    ENTER 128
    mov w0, #1
    bl Lp_reset
    AT 24.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #HOGLIN
    bl Lp_adult
    mov x19, x0
    ADR x9, Lghunt
    str x0, [x9]
    AT 4.5, 1.0, 0.5
    mov w0, #HOGLIN
    bl Lp_adult
    mov x20, x0
    mov x0, x19
    CSTR x1, "minecraft:warped_fungus"
    bl Lg_feed
    mov w9, w0
    cmp w0, #0
    cset w0, eq
    CHECK "a warped fungus is no food", x9
    mov x0, x19
    CSTR x1, "minecraft:crimson_fungus"
    bl Lg_feed
    mov w9, w0
    ldr x10, [x19, #EN_AI]
    ldr w10, [x10, #AI_INLOVE]
    mov w11, #600
    cmp w0, #2
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "a crimson one makes it fall in love", x9
    mov x0, x19
    CSTR x1, "minecraft:crimson_fungus"
    bl Lg_feed
    mov w9, w0
    cmp w0, #5
    cset w0, eq
    CHECK "and it takes no second one", x9
    ; a save keeps that
    ADR x0, Lpnw
    bl _nbtw_init
    ADR x0, Lpnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lpnw
    CKCALL _hostile_nbt_write
    ADR x0, Lpnw
    bl _nbtw_end
    AT -9.5, 1.0, 9.5
    ldr w1, [x19, #EN_TYPE]
    ADR x0, _stub_level
    bl _ent_spawn
    mov x21, x0
    ADR x9, Lpnw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    CKCALL _hostile_nbt_read
    ldr x9, [x21, #EN_AI]
    ldr w22, [x9, #AI_INLOVE]
    mov x0, x21
    bl _piglin_rec
    cbz x0, 1f
    ldr w9, [x0, #PR_FED]
    mov w10, #600
    cmp w22, w10
    ccmp w9, #1, #0, eq
1:  cset w0, eq
    CHECK "a save keeps its love and who fed it", x22
    ADR x0, Lpnw
    bl _nbtw_free
    mov x0, x21
    bl _ent_remove
    ; alone its love is over after 600 ticks
    mov w0, #599
    bl Lp_ticks
    ldr x9, [x19, #EN_AI]
    ldr w22, [x9, #AI_INLOVE]
    cmp w22, #1
    cset w0, eq
    CHECK "for 600 ticks", x22
    bl Lw_tick
    ; both: a child
    ADR x9, Lghearts
    str wzr, [x9]
    mov x0, x19
    CSTR x1, "minecraft:crimson_fungus"
    bl Lg_feed
    mov x0, x20
    CSTR x1, "minecraft:crimson_fungus"
    bl Lg_feed
    mov w23, #0
2:  bl Lw_tick
    add w23, w23, #1
    ADR x0, _stub_level
    ADR x1, Lg_kid
    ADR x2, Lghunt
    bl _ent_each
    ADR x9, Lgkid
    ldr x24, [x9]
    cbnz x24, 3f
    cmp w23, #500
    b.ne 2b
3:  CSTR x0, "  piglin: hoglins have a child on tick %d, %d experience\n"
    mov w1, w23
    ADR x9, Lgxp
    ldr w2, [x9]
    bl Lsay
    cmp x24, #0
    cset w0, ne
    CHECK "two in love have a child", x23
    cbz x24, 9f
    ADR x9, Lgxp
    ldr w9, [x9]
    sub w10, w9, #1
    cmp w10, #7
    cset w0, lo
    CHECK "1 to 7 experience", x9
    ADR x9, Lghearts
    ldr w9, [x9]
    cmp w9, #3
    cset w0, eq
    CHECK "hearts at each meal and at the end", x9
    ADR x9, Lgbred
    ldr w9, [x9]
    cmp w9, #1
    cset w0, eq
    CHECK "the player bred them", x9
    ldr x9, [x19, #EN_AI]
    ldr x10, [x20, #EN_AI]
    ldp w11, w12, [x9, #AI_GROWTH]
    ldp w13, w14, [x10, #AI_GROWTH]
    orr w12, w12, w14
    mov w9, #5000
    sub w11, w11, w9
    sub w13, w13, w9
    cmp w12, #0
    mov w9, #1000
    ccmp w11, w9, #2, eq
    ccmp w13, w9, #2, ls
    cset w0, ls
    CHECK "both rest for 6000 ticks", x23
    ldr s0, [x24, #EN_HEIGHT]
    ldr s1, [x19, #EN_HEIGHT]
    ldr x9, [x24, #EN_AI]
    ldr w22, [x9, #AI_GROWTH]
    ldr w10, [x24, #EN_FLAGS]
    fcmp s0, s1
    mov w11, #EF2_PERSIST
    and w10, w10, w11
    ccmp w10, w11, #0, mi
    cset w0, eq
    CHECK "the child is small and stays", x22
    ldr x9, [x24, #EN_AI]
    mov w10, #-24000
    str w10, [x9, #AI_GROWTH]
    mov x0, x24
    CSTR x1, "minecraft:crimson_fungus"
    bl Lg_feed
    mov w9, w0
    ldr x10, [x24, #EN_AI]
    ldr w10, [x10, #AI_GROWTH]
    mov w11, #-21600                    ; 1200 seconds left: 120 less
    cmp w0, #2
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "food makes it grow by a tenth", x9
    ldr x9, [x24, #EN_AI]
    mov w10, #-1
    str w10, [x9, #AI_GROWTH]
    mov w0, #2
    bl Lp_ticks
    ldr s0, [x24, #EN_HEIGHT]
    ldr s1, [x19, #EN_HEIGHT]
    ldr w9, [x24, #EN_FLAGS]
    fcmp s0, s1
    ubfx w9, w9, #7, #1
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "and then it is grown up", x9
9:  LEAVE

; ---------------------------------------------------------------- one rule at a time: the scenes and the expected values of
; the unit tests in mobs/piglin.rs and game/mobs/piglins.rs, or of the Rust code next to them. No level tick runs in most:
; the mind is set, one function is called, and the mind is read
.set NREP, 8             ; cases in Lqrep
.set NLOOK, 11           ; and in Lqlook
.zerofill __DATA,__bss,Lqm,16*8,3
; \reg = a grown \sp at (\x, 1, \z)
.macro MOB reg, sp, x, z=0.5
    AT \x, 1.0, \z
    mov w0, #\sp
    bl Lq_mob
    mov \reg, x0
.endm
.macro MINDOF reg, en
    mov x0, \en
    bl _piglin_rec
    mov \reg, x0
.endm
; \reg = the target of \en
.macro TGT reg, en
    ldr \reg, [\en, #EN_AI]
    ldr \reg, [\reg, #AI_TGT]
.endm
; w0 = the \nth of the goals \goal of \en, function \field
.macro CALL en, goal, field, nth=0
    mov x0, \en
    ADR x1, \goal
    mov w2, #\field
    mov w3, #\nth
    bl Lq_call
.endm
.macro EXPECT reg, val, name, idx=xzr
    mov w9, #\val
    cmp \reg, w9
    cset w0, eq
    CHECK "\name", \idx
.endm
.macro WITHIN reg, lo, hi, name, idx=xzr
    mov w9, #\lo
    sub w9, \reg, w9
    mov w10, #(\hi - \lo)
    cmp w9, w10
    cset w0, ls
    CHECK "\name", \idx
.endm
; \d = \v
.macro FD d, v
    ldr \d, 7782f
    b 7783f
    .p2align 3
7782: .double \v
7783:
.endm
; Lq_new(): the nether, the player out of the way
Lq_new:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #1
    bl Lp_reset
    AT 30.5, 1.0, 30.5
    bl Lw_player
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    bic w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    ldp x29, x30, [sp], #16
    ret
; Lq_mob(w0 species, d0-d2) -> EN* on the ground, that has not hunted lately
Lq_mob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lp_adult
    str x0, [sp, #16]
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x0, #EN_FLAGS]
    bl _piglin_rec
    cbz x0, 1f
    mov x9, #-1
    str x9, [x0, #PR_HUNT]
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lq_at(x0 EN*, d0 x): moves it there, and what it saw this tick is forgotten. Leaf
Lq_at:
    str d0, [x0, #EN_POS]
; Lq_blink(x0 EN*). Leaf
Lq_blink:
    ldr x9, [x0, #EN_AI]
    str wzr, [x9, #AI_NSEEN]
    ret
; Lq_call(x0 EN*, x1 goal, w2 field, w3 which of the same) -> x0, x1 its GS*
Lq_call:
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    str wzr, [x20, #AI_NSEEN]
    mov w24, w2
    add x21, x20, #AI_GOALS
    ldr w22, [x20, #AI_NGOALS]
    mov w23, #0
1:  cbz w22, 2f
    ldr x9, [x21, #GS_GOAL]
    cmp x9, x1
    b.eq 3f
11: add x21, x21, #GS_SIZE
    sub w22, w22, #1
    b 1b
3:  subs w3, w3, #1
    b.pl 11b
    b 4f
2:  cbnz w23, 9f
    mov w23, #1
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr w22, [x20, #AI_NTARGETS]
    b 1b
4:  ldr x9, [x21, #GS_GOAL]
    ldr x9, [x9, w24, uxtw]
    mov x0, x19
    mov x1, x20
    add x2, x21, #GS_STATE
    ldr x3, [x21, #GS_PARAMS]
    blr x9
    mov x1, x21
    LEAVE
9:  mov w0, #0
    CHECK "it has this goal", x19
    LEAVE
; Lq_sense(x0 EN*): its turn, with its sensor
Lq_sense:
    ENTER
    mov x19, x0
    bl Lq_blink
    MINDOF x20, x19
    mov w9, #1
    str w9, [x20, #PR_SENSE]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    CKCALL _piglin_step
    LEAVE
; Lq_hit(x0 EN*, x1 who): that one has just hit it. -> x0 AI_HURTBY after its mind has dealt with it
Lq_hit:
    ENTER
    mov x19, x0
    mov x21, x1
    bl Lq_blink
    MINDOF x20, x19
    ldr w9, [x20, #PR_HURTSEEN]
    add w9, w9, #1
    ldr x10, [x19, #EN_AI]
    str w9, [x10, #AI_HURTBYAGE]
    add x0, x10, #AI_HURTBY
    mov x1, x21
    bl _ai_remember
    mov x0, x19
    CKCALL _piglin_before
    ldr x9, [x19, #EN_AI]
    ldr x0, [x9, #AI_HURTBY]
    LEAVE
; Lq_angry(x0 EN*, x1 who or 0, w2 anger): it goes for that one and is angry at it
Lq_angry:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    bl _ai_set_target
    mov x0, x19
    bl _piglin_rec
    str w21, [x0, #PR_ANGER]
    add x0, x0, #PR_ANGRY
    mov x1, x20
    bl _ai_remember
    LEAVE

; an_anger_broadcast_retargets_only_a_closer_attacker. Per recipient: species, x, which zombie it is angry at (0 nobody),
; for how long, and whether it goes for the attacker
.section __TEXT,__const
.p2align 3
Lqzx: .double 3.5, 30.5, 5.5, 4.9, 30.4   ; the attacker, one far, one near, a dead one near, a dead one far
Lqtold:
    .long PIGLIN, 4, 0, 0, 1
    .long PIGLIN, 4, 2, 500, 1
    .long PIGLIN, 6, 3, 500, 0
    .long PIGLIN, 4, 1, 500, 0
    .long PIGLIN, 4, 2, 0, 1
    .long BRUTE, 4, 2, 500, 1
    .long PIGLIN, 4, 3, 500, 1            ; as near: the attacker
    .long PIGLIN, 4, 4, 500, 0            ; dead, but nearer
    .long PIGLIN, 4, 5, 500, 1
.set NTOLD, 9
.text
Lq_told:
    ENTER
    bl Lq_new
    ADR x24, Lqm
    mov w22, #0
1:  ADR x9, Lqzx
    ldr d0, [x9, w22, uxtw #3]
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, #0
    bl Lq_mob
    str x0, [x24, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #5
    b.ne 1b
    MOB x19, PIGLIN, 0.5
    mov w22, #0
    ADR x23, Lqtold
    add x25, x24, #40
2:  ldp w0, w9, [x23]
    scvtf d0, w9
    fmov d2, #0.5
    fadd d0, d0, d2
    fmov d1, #1.0
    bl Lq_mob
    str x0, [x25, w22, uxtw #3]
    add x23, x23, #20
    add w22, w22, #1
    cmp w22, #NTOLD
    b.ne 2b
    mov x0, x19
    bl Lq_sense
    MINDOF x20, x19
    ldr w9, [x20, #PR_NNEAR]
    EXPECT w9, NTOLD, "it knows the piglins and brutes around it", x9
    ldr w9, [x20, #PR_NPIG]
    EXPECT w9, NTOLD, "and sees them", x9
    mov w22, #0
    ADR x23, Lqtold
3:  ldr x0, [x25, w22, uxtw #3]
    ldp w9, w2, [x23, #8]
    mov x1, #0
    cbz w9, 4f
    sub w9, w9, #1
    ldr x1, [x24, w9, uxtw #3]
4:  bl Lq_angry
    add x23, x23, #20
    add w22, w22, #1
    cmp w22, #NTOLD
    b.ne 3b
    ldp x9, x10, [x24, #24]                 ; the two dead ones
    ldr w11, [x9, #EN_FLAGS]
    bic w11, w11, #EF2_ALIVE
    str w11, [x9, #EN_FLAGS]
    str wzr, [x9, #EN_HEALTH]
    ldr w11, [x10, #EN_FLAGS]
    bic w11, w11, #EF2_ALIVE
    str w11, [x10, #EN_FLAGS]
    str wzr, [x10, #EN_HEALTH]
    mov x0, x19
    ldr x1, [x24]
    bl Lq_hit
    ldr x9, [x24]
    cmp x0, x9
    cset w0, eq
    CHECK "who was hit answers", xzr
    ldr w9, [x20, #PR_ANGER]
    EXPECT w9, 600, "and is angry for 600 ticks", x9
    mov w22, #0
    ADR x23, Lqtold
5:  ldr x26, [x25, w22, uxtw #3]
    MINDOF x27, x26
    ldr w9, [x27, #PR_ANGER]
    TGT x10, x26
    ldr x11, [x24]
    cmp w9, #600
    ccmp x10, x11, #0, eq
    cset w9, eq
    ldr w10, [x23, #16]
    cmp w9, w10
    cset w0, eq
    CHECK "a call to arms turns only whom the attacker is nearer to", x22
    add x23, x23, #20
    add w22, w22, #1
    cmp w22, #NTOLD
    b.ne 5b
    LEAVE

; an_anger_broadcast_skips_recipients_that_cannot_hunt_the_hoglin, a_piglin_hit_by_a_hoglin_waits_before_hunting_again
Lq_hoglincall:
    ENTER
    bl Lq_new
    MOB x19, PIGLIN, 0.5
    MOB x22, PIGLIN, 4.5
    MOB x23, PIGLIN, 4.5
    MOB x24, BRUTE, 4.5
    MOB x25, HOGLIN, 3.5
    ldr w9, [x23, #HD_FLAGS]
    orr w9, w9, #(1 << 21)                 ; HDF_NOHUNT
    str w9, [x23, #HD_FLAGS]
    mov x0, x19
    bl Lq_sense
    MINDOF x20, x19
    mov x9, #42
    str x9, [x20, #PR_HUNT]
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    cmp x0, x25
    cset w0, eq
    CHECK "one hoglin against so many: it answers", xzr
    ldr w9, [x20, #PR_HUNT]
    WITHIN w9, 600, 2400, "who was hit waits before it hunts again", x9
    TGT x9, x22
    cmp x9, x25
    cset w0, eq
    CHECK "a piglin that hunts is called", x9
    MINDOF x21, x22
    ldr w9, [x21, #PR_HUNT]
    WITHIN w9, 600, 2400, "and waits as well", x9
    TGT x9, x23
    TGT x10, x24
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    CHECK "not one that does not hunt, nor a brute", x9
    ; the same by a hoglin that cannot be hunted calls nobody
    ldr w9, [x25, #HD_FLAGS]
    orr w9, w9, #(1 << 21)                 ; HDF_NOHUNT
    str w9, [x25, #HD_FLAGS]
    mov x0, x22
    mov x1, #0
    mov w2, #0
    bl Lq_angry
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    TGT x9, x22
    cmp x9, #0
    cset w0, eq
    CHECK "a hoglin that cannot be hunted calls nobody", x9
    mov x9, #42
    str x9, [x20, #PR_HUNT]
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #(1 << 21)                 ; HDF_NOHUNT
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    ldr w9, [x20, #PR_HUNT]
    EXPECT w9, 42, "who cannot hunt starts no wait", x9
    LEAVE

; a_players_hit_under_universal_anger_angers_every_adult_piglin_around, who cannot see the player excepted
Lq_universal:
    ENTER
    bl Lq_new
    AT 2.5, 1.0, 0.5
    bl Lw_player
    ADR x9, _hostile_gold
    mov w10, #1
    str w10, [x9]
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL -6, 1, -1, -6, 3, 1
    ADR x24, Lqm
    MOB x19, PIGLIN, 0.5
    MOB x0, PIGLIN, 3.5
    str x0, [x24]
    MOB x0, PIGLIN, 0.5, 3.5
    str x0, [x24, #8]
    MOB x0, BRUTE, -2.5
    str x0, [x24, #16]
    MOB x0, PIGLIN, -7.5                    ; behind the wall
    str x0, [x24, #24]
    MOB x0, PIGLIN, 1.5, 2.5                ; a baby, when it is called
    str x0, [x24, #32]
    MOB x25, 0, 6.5, 6.5
    mov x0, x19
    bl Lq_sense
    ldr x0, [x24, #8]
    mov x1, x25
    mov w2, #0
    bl Lq_angry
    ldr x9, [x24, #32]
    ldr w10, [x9, #EN_FLAGS]
    orr w10, w10, #EF2_BABY
    str w10, [x9, #EN_FLAGS]
    ADR x9, _ai_world
    ldr w10, [x9, #AW_FLAGS]
    orr w10, w10, #AWF_UNIANGER
    str w10, [x9, #AW_FLAGS]
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    cmp x0, #1
    cset w0, eq
    CHECK "it answers the player", x0
    MINDOF x20, x19
    ldr w9, [x20, #PR_UNIV]
    EXPECT w9, 600, "and is angry at everybody", x9
    ldr w9, [x20, #PR_ADMOFF]
    EXPECT w9, 400, "and admires nothing for 400 ticks", x9
    mov w22, #0
1:  ldr x26, [x24, w22, uxtw #3]
    MINDOF x27, x26
    cmp w22, #3
    cset w23, lo                            ; who is told
    TGT x9, x26
    cmp x9, #1
    cset w9, eq
    cmp w9, w23
    cset w0, eq
    CHECK "every adult piglin that sees the player", x22
    ldr w9, [x27, #PR_ANGER]
    mov w10, #600
    mul w10, w10, w23
    cmp w9, w10
    cset w0, eq
    CHECK "is angry for 600 ticks", x22
    ldr w9, [x27, #PR_GUARDED]
    cmp w9, #2
    cset w9, eq
    cmp w9, w23
    cset w0, eq
    CHECK "with the player's name in a save", x22
    ldr w9, [x27, #PR_UNIV]
    cmp w22, #2
    csel w10, w10, wzr, ne
    cmp w9, w10
    cset w0, eq
    CHECK "and at everybody, but for a brute", x22
    add w22, w22, #1
    cmp w22, #5
    b.ne 1b
    ; universal_anger_makes_a_piglin_hostile_to_a_gold_wearer: the anger is over, UNIVERSAL_ANGER lasts
    ldr x26, [x24]
    MINDOF x27, x26
    mov w23, #0
2:  mov x0, x26
    mov x1, #0
    mov w2, #0
    bl Lq_angry
    mov w9, #600
    cmp w23, #0
    csel w9, w9, wzr, eq
    str w9, [x27, #PR_UNIV]
    mov w22, #0
    mov w25, #0
3:  CALL x26, _gl_pl_angry, GL_USE
    cbz w0, 4f
    ldr x9, [x1, #GS_STATE]
    cmp x9, #1
    cinc w25, w25, eq
4:  add w22, w22, #1
    cmp w22, #100
    b.ne 3b
    cmp w25, #0
    cset w9, eq
    cmp w9, w23
    cset w0, eq
    CHECK "gold does not help while it is angry at everybody", x25
    add w23, w23, #1
    cmp w23, #2
    b.ne 2b
    LEAVE

; an_anger_broadcast_calls_the_sensed_list_not_who_is_near_now
Lq_sensed:
    ENTER
    bl Lq_new
    AT 2.5, 1.0, 0.5
    bl Lw_player
    MOB x19, PIGLIN, 0.5
    MOB x22, PIGLIN, 3.5
    mov x0, x19
    bl Lq_sense
    mov x0, x22
    fmov d0, #-9.5
    bl Lq_at
    MOB x23, PIGLIN, 1.5
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    TGT x9, x22
    TGT x10, x23
    cmp x9, #1
    ccmp x10, #0, #0, eq
    cset w0, eq
    CHECK "it calls whom its sensor found, not who is near now", x9
    mov x0, x22
    mov x1, #0
    mov w2, #0
    bl Lq_angry
    mov x0, x22
    fmov d0, #28.0
    bl Lq_at
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    TGT x9, x22
    cmp x9, #0
    cset w0, eq
    CHECK "but nobody too far from the attacker", x9
    LEAVE

; what a hit does to a piglin (PiglinAi.wasHurtBy)
Lq_pighurt:
    ENTER 32
    bl Lq_new
    MOB x19, PIGLIN, 0.5
    MOB x22, 0, 4.5
    MOB x23, 0, 5.5
    MOB x24, ZPIGLIN, 6.5
    MOB x25, PIGLIN, 2.5, 2.5
    mov x0, x19
    bl Lq_sense
    MINDOF x20, x19
    mov w9, #77
    str w9, [x20, #PR_SEENADM]
    str w9, [x20, #PR_CELEB]
    mov w9, #1
    str w9, [x20, #PR_DANCE]
    str w9, [x20, #PR_HASHOME]
    mov w9, #50
    str w9, [x20, #PR_AVOIDTTL]
    add x0, x20, #PR_AVOID
    mov x1, x23
    bl _ai_remember
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    EXPECT w9, 50, "it still runs from another of the same sort", x9
    ldr w9, [x20, #PR_SEENADM]
    ldr w10, [x20, #PR_CELEB]
    ldr w11, [x20, #PR_DANCE]
    ldr w12, [x20, #PR_HASHOME]
    ldr w13, [x20, #PR_ADMOFF]
    orr w9, w9, w10
    orr w9, w9, w11
    orr w9, w9, w12
    orr w9, w9, w13
    cmp w9, #0
    cset w0, eq
    CHECK "it stops to admire, to celebrate and to dance", x9
    add x0, x20, #PR_AVOID
    mov x1, x24
    bl _ai_remember
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    EXPECT w9, 0, "but not from another sort", x9
    mov w9, #50
    str w9, [x20, #PR_AVOIDTTL]
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    EXPECT w9, 0, "nor from a mob when the player hits it", x9
    mov w9, #50
    str w9, [x20, #PR_AVOIDTTL]
    add x0, x20, #PR_AVOID
    mov x1, #1
    bl _ai_remember
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    EXPECT w9, 50, "but still from the player", x9
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    cmp x0, x25
    mov w10, #50
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "a piglin's hit changes nothing", x9
    ; who runs away does not strike back
    str wzr, [x20, #PR_ANGER]
    mov w9, #PA_AVOID
    str w9, [x20, #PR_ACT]
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    ldr w9, [x20, #PR_ANGER]
    cmp x0, #0
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "who runs away does not strike back", x9
    ; nor at somebody much further away than its target: 16 more than the square of 2 is a distance of 4.47
    str wzr, [x20, #PR_ACT]
    mov x0, x23
    fmov d0, #2.5
    bl Lq_at
    mov x0, x19
    mov x1, x23
    bl _ai_set_target
    mov x0, x22
    AT 4.9, 1.0, 0.5
    bl Lq_at
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    cmp x0, x22
    cset w0, eq
    CHECK "a second enemy 4.4 blocks away", xzr
    mov x0, x22
    fmov d0, #5.0
    bl Lq_at
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    cmp x0, #0
    cset w0, eq
    CHECK "but not one 4.5 away while its target is at 2", x0
    ; a baby runs five seconds and calls the others
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov x0, x25
    mov x1, #0
    mov w2, #0
    bl Lq_angry
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    mov x27, x0
    TGT x9, x25
    cmp x9, x22
    ccmp x27, #0, #0, eq
    cset w0, eq
    CHECK "a baby calls the others", x9
    ldr w9, [x20, #PR_AVOIDTTL]
    ldr x10, [x20, #PR_AVOID]
    ldr d0, [x20, #PR_AVOIDAT]
    fmov d1, #5.0
    fcmp d0, d1
    ccmp x10, x22, #0, eq
    mov w11, #101
    ccmp w9, w11, #0, eq
    cset w0, eq
    CHECK "and runs for 100 ticks", x9
    ; a brute keeps its home, and no brute is angry at another
    MOB x26, BRUTE, 0.5, 4.5
    MOB x27, BRUTE, 0.5, 6.5
    MINDOF x28, x26
    mov x0, x26
    mov x1, x27
    bl Lq_hit
    ldr w9, [x28, #PR_ANGER]
    cmp x0, x27
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "a brute does not mind a brute", x9
    mov x0, x26
    mov x1, x22
    bl Lq_hit
    ldr w9, [x28, #PR_ANGER]
    ldr w10, [x28, #PR_HASHOME]
    mov w11, #600
    cmp w9, w11
    ccmp w10, #2, #0, eq
    cset w0, eq
    CHECK "but a zombie, and still knows its home", x9
    LEAVE

; more hoglins than piglins: it runs, and so do the others, from the nearest enemy (retreatFromNearestTarget)
Lq_retreat:
    ENTER
    bl Lq_new
    MOB x19, PIGLIN, 0.5
    MOB x22, PIGLIN, 0.5, 2.5
    MOB x23, HOGLIN, 5.5
    MOB x24, HOGLIN, 6.5
    MOB x25, HOGLIN, 7.5
    MOB x26, 0, 3.5, 2.5
    MOB x28, BRUTE, 0.5, -2.5
    mov x0, x19
    bl Lq_sense
    MINDOF x20, x19
    MINDOF x21, x22
    ldp w9, w10, [x20, #PR_NPIG]
    cmp w9, #2
    ccmp w10, #3, #0, eq
    cset w0, eq
    CHECK "two piglins with it, three hoglins", x9
    mov x0, x19
    mov x1, x23
    bl Lq_hit
    cmp x0, x23
    cset w0, eq
    CHECK "as many of either: it stands", xzr
    str wzr, [x20, #PR_NPIG]
    mov w9, #2
    str w9, [x20, #PR_NHOG]
    mov w9, #1
    str w9, [x20, #PR_ANGER]
    mov x0, x19
    mov x1, x23
    bl Lq_hit
    ldr w9, [x20, #PR_ANGER]
    TGT x10, x19
    orr x0, x0, x10
    cmp x0, #0
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "outnumbered: it forgets whom it was after", x9
    ldr w9, [x20, #PR_AVOIDTTL]
    WITHIN w9, 101, 401, "and runs for 5 to 20 seconds", x9
    ldr x9, [x20, #PR_AVOID]
    cmp x9, x23
    cset w0, eq
    CHECK "from the hoglin", x9
    ldr w9, [x20, #PR_HUNT]
    WITHIN w9, 600, 2400, "and does not hunt for a while", x9
    MINDOF x9, x28
    ldr w9, [x9, #PR_NRET]
    ldr w10, [x21, #PR_NRET]
    cmp w9, #0
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "the other piglin hears of it, a brute does not", x10
    ; that one avoids somebody nearer already
    mov w9, #30
    str w9, [x21, #PR_AVOIDTTL]
    add x0, x21, #PR_AVOID
    mov x1, x24
    bl _ai_remember
    AT 4.5, 1.0, 2.5
    add x9, x21, #PR_AVOIDAT
    stp d0, d1, [x9]
    str d2, [x9, #16]
    mov x0, x22
    CKCALL _piglin_before
    ldr x9, [x21, #PR_AVOID]
    cmp x9, x24
    cset w0, eq
    CHECK "it runs from the nearer of the two", x9
    ldr w9, [x21, #PR_NRET]
    ldr w10, [x21, #PR_AVOIDTTL]
    sub w10, w10, #101
    cmp w9, #0
    mov w11, #300
    ccmp w10, w11, #2, eq
    cset w0, ls
    CHECK "for a new 5 to 20 seconds", x10
    ; and from its target, if that is nearer still
    mov x0, x22
    mov x1, x26
    bl _ai_set_target
    mov w9, #1
    str w9, [x21, #PR_NRET]
    add x0, x21, #PR_RET
    mov x1, x23
    bl _ai_remember
    ldp x9, x10, [x23, #EN_POS]
    ldr x11, [x23, #EN_POS + 16]
    add x12, x21, #PR_RET + 16
    stp x9, x10, [x12]
    str x11, [x12, #16]
    mov x0, x22
    CKCALL _piglin_before
    ldr x9, [x21, #PR_AVOID]
    ldr d0, [x21, #PR_AVOIDAT]
    fmov d1, #3.5
    fcmp d0, d1
    ccmp x9, x26, #0, eq
    TGT x10, x22
    ccmp x10, #0, #0, eq
    cset w0, eq
    CHECK "or from its target, the nearest of all", x9
    LEAVE

; hoglin_broadcast_selection_proposes_without_mutating, a_hit_hoglin_forgets_its_breed_target_but_stays_in_love
Lq_hogs:
    ENTER
    bl Lq_new
    ADR x24, Lqm
    MOB x19, HOGLIN, 0.5
    MOB x22, 0, 4.5                         ; the attacker
    MOB x23, 0, 3.5                         ; somebody nearer
    MOB x28, 0, 12.5                        ; and further away
    mov w25, #0                             ; who has no target, is pacified, is after the nearer one, after the other
1:  AT 0.5, 1.0, 3.5
    mov w0, #HOGLIN
    bl Lq_mob
    str x0, [x24, w25, uxtw #3]
    add w25, w25, #1
    cmp w25, #4
    b.ne 1b
    mov x0, x19
    bl Lq_sense
    MINDOF x20, x19
    ldr w9, [x20, #PR_NHOG]
    ldr w10, [x20, #PR_NADULT]
    cmp w9, #4
    ccmp w10, #4, #0, eq
    cset w0, eq
    CHECK "a hoglin sees the others", x9
    ldr x0, [x24, #16]
    mov x1, x23
    bl _ai_set_target
    ldr x0, [x24, #24]
    mov x1, x28
    bl _ai_set_target
    mov w25, #0
2:  ldr x0, [x24, w25, uxtw #3]
    bl _piglin_rec
    mov x1, x28
    str x28, [x0, #PR_BREED]
    str wzr, [x0, #PR_PACIFIED]
    cmp w25, #1
    b.ne 3f
    mov w9, #1
    str w9, [x0, #PR_PACIFIED]
3:  add w25, w25, #1
    cmp w25, #4
    b.ne 2b
    str x28, [x20, #PR_BREED]
    mov w9, #200
    str w9, [x20, #PR_PACIFIED]
    ldr x9, [x19, #EN_AI]
    mov w10, #600
    str w10, [x9, #AI_INLOVE]
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    ldr x9, [x19, #EN_AI]
    ldr w10, [x9, #AI_INLOVE]
    ldr w11, [x20, #PR_PACIFIED]
    ldr x12, [x20, #PR_BREED]
    cmp x0, x22
    ccmp w11, #0, #0, eq
    ccmp x12, #0, #0, eq
    mov w13, #600
    ccmp w10, w13, #0, eq
    cset w0, eq
    CHECK "a hit hoglin forgets its partner and its peace, not its love", x10
    mov w25, #0
4:  ldr x26, [x24, w25, uxtw #3]
    MINDOF x27, x26
    TGT x9, x26
    ldr x10, [x27, #PR_BREED]
    cmp w25, #1
    csel x11, xzr, x22, eq
    csel x12, x28, xzr, eq
    cmp w25, #2
    csel x11, x23, x11, eq
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "the others take the nearer enemy", x25
    add w25, w25, #1
    cmp w25, #4
    b.ne 4b
    ; no answer to a hoglin, nor to a piglin while it runs, nor to one much further away than its target
    mov x0, x19
    ldr x1, [x24]
    bl Lq_hit
    cmp x0, #0
    cset w0, eq
    CHECK "a hoglin does not mind a hoglin", x0
    MOB x25, PIGLIN, 2.5, 2.5
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    cmp x0, x25
    cset w0, eq
    CHECK "but a piglin", x0
    mov w9, #PA_AVOID
    str w9, [x20, #PR_ACT]
    mov x0, x19
    mov x1, x25
    bl Lq_hit
    cmp x0, #0
    cset w0, eq
    CHECK "unless it runs away", x0
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    cmp x0, x22
    cset w0, eq
    CHECK "it still minds a zombie then", x0
    mov x0, x19
    mov x1, x23
    bl _ai_set_target
    mov x0, x19
    mov x1, x28
    bl Lq_hit
    cmp x0, #0
    cset w0, eq
    CHECK "but none much further away than its target", x0
    ; a baby runs
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    mov x1, x22
    bl Lq_hit
    ldr w9, [x20, #PR_AVOIDTTL]
    ldr x10, [x20, #PR_AVOID]
    cmp x0, #0
    ccmp x10, x23, #0, eq                   ; its target was nearer
    sub w9, w9, #101
    mov w11, #300
    ccmp w9, w11, #2, eq
    cset w0, ls
    CHECK "a baby runs from the nearest", x9
    LEAVE

; pacification_outlives_the_repellent_by_200_ticks; which block it finds (BlockPos.findClosestMatch)
Lq_repel:
    ENTER
    bl Lq_new
    CSTR x0, "minecraft:warped_fungus"
    bl _st_find
    mov w22, w0
    mov w6, w0
    WFILL 3, 1, 0, 3, 1, 0
    MOB x19, HOGLIN, 0.5
    MOB x23, 0, 0.5, 6.5
    MINDOF x20, x19
    mov x0, x19
    mov x1, x23
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    ldr w9, [x20, #PR_HASREP]
    ldp w10, w11, [x20, #PR_REP]
    cmp w9, #1
    ccmp w10, #3, #0, eq
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "a hoglin finds the fungus", x10
    TGT x9, x19
    ldr w10, [x20, #PR_PACIFIED]
    cmp x9, #0
    mov w11, #200
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "it is at peace for 200 ticks and lets its target go", x10
    CALL x19, _gl_pl_repel, GL_USE
    EXPECT w0, 1, "and leaves", x0
    mov x0, x19
    fmov d0, #-16.0
    bl Lq_at
    mov x0, x19
    bl Lq_sense
    ldr w9, [x20, #PR_HASREP]
    ldr w10, [x20, #PR_PACIFIED]
    cmp w9, #0
    mov w11, #199
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "far from it the peace lasts on", x10
    CALL x19, _gl_pl_repel, GL_USE
    EXPECT w0, 0, "there is nothing to leave", x0
    mov w24, #0
1:  mov x0, x19
    bl Lq_sense
    add w24, w24, #1
    ldr w9, [x20, #PR_PACIFIED]
    cbz w9, 2f
    cmp w24, #400
    b.ne 1b
2:  EXPECT w24, 199, "until it is over", x24
    ; the walk away starts nearer than 8 blocks
    mov w9, #1
    str w9, [x20, #PR_HASREP]
    mov w9, #-9
    str w9, [x20, #PR_REP]
    mov w9, #1
    stp w9, wzr, [x20, #PR_REP + 4]
    CALL x19, _gl_pl_repel, GL_USE
    EXPECT w0, 1, "7.5 blocks away it goes", x0
    mov w9, #-8
    str w9, [x20, #PR_REP]
    CALL x19, _gl_pl_repel, GL_USE
    EXPECT w0, 0, "8.5 blocks away it stays", x0
    mov w9, #-9
    str w9, [x20, #PR_REP]
    mov w9, #PA_AVOID
    str w9, [x20, #PR_ACT]
    CALL x19, _gl_pl_repel, GL_USE
    EXPECT w0, 0, "who runs away does not care", x0
    ; piglins and their blocks: per case two blocks {dx, dy, dz}, and which it takes (2 none)
    CSTR x0, "minecraft:soul_torch"
    bl _st_find
    mov w22, w0
    MOB x19, PIGLIN, 0.5, 10.5
    MINDOF x20, x19
    mov w24, #0
3:  ADR x25, Lqrep
    mov w9, #28
    umaddl x25, w24, w9, x25
    mov w26, #0
4:  mov w9, #12
    umaddl x9, w26, w9, x25
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ADR x0, _stub_level
    add w2, w2, #1
    add w3, w3, #10
    mov w4, w22
    mov w5, #0
    bl _lvl_set
    add w26, w26, #1
    cmp w26, #2
    b.ne 4b
    mov x0, x19
    bl Lq_sense
    ldr w9, [x25, #24]
    ldr w10, [x20, #PR_HASREP]
    cmp w9, #2
    cset w0, eq
    eor w0, w0, w10
    b.eq 5f
    mov w10, #12
    umaddl x9, w9, w10, x25
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    add w11, w11, #1
    add w12, w12, #10
    ldp w13, w14, [x20, #PR_REP]
    ldr w15, [x20, #PR_REP + 8]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    csel w0, w0, wzr, eq
5:  CHECK "the nearest block it cannot stand", x24
    mov w26, #0
6:  mov w9, #12
    umaddl x9, w26, w9, x25
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ADR x0, _stub_level
    add w2, w2, #1
    add w3, w3, #10
    mov w4, #0
    mov w5, #0
    bl _lvl_set
    add w26, w26, #1
    cmp w26, #2
    b.ne 6b
    add w24, w24, #1
    cmp w24, #NREP
    b.ne 3b
    ; a soul campfire counts while it burns
    CSTR x0, "minecraft:soul_campfire"
    bl _st_find
    mov w22, w0
    mov w24, #0
7:  CSTR x2, "true"
    CSTR x9, "false"
    cmp w24, #0
    csel x2, x2, x9, eq
    mov w0, w22
    CSTR x1, "lit"
    bl _st_with
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #2
    mov w2, #1
    mov w3, #10
    mov w5, #0
    bl _lvl_set
    mov x0, x19
    bl Lq_sense
    ldr w9, [x20, #PR_HASREP]
    eor w9, w9, #1
    cmp w9, w24
    cset w0, eq
    CHECK "a soul campfire only while it burns", x24
    add w24, w24, #1
    cmp w24, #2
    b.ne 7b
    LEAVE
.section __TEXT,__const
.p2align 2
Lqrep:
    .long 3, 0, 0,  2, 0, 2,  0             ; by the steps, not the straight line
    .long 2, 0, 0,  -2, 0, 0,  1            ; west before east
    .long 0, 0, -2,  0, 0, 2,  1            ; south before north
    .long 0, 1, 1,  0, 0, 2,  1             ; low before high
    .long 8, 0, 0,  9, 0, 0,  0             ; 8 to the side
    .long 9, 0, 0,  0, 0, -9,  2
    .long 0, 5, 0,  0, 0, 9,  2             ; 4 up
    .long 0, 4, 0,  0, 5, 0,  0
.text

; the fight: a_brute_with_a_crossbow_still_melees_but_a_piglin_does_not, an_unreachable_target_is_given_up_after_200_ticks,
; reaching_the_target_erases_the_cant_reach_time_without_a_path, a_brute_holding_a_crossbow_keeps_walking_beyond_melee_range,
; and melee_cooldown_tests.rs: a hit every 21 ticks
.section __DATA,__const
.p2align 3
Lqarm:  .quad Lqa0, Lqa1                ; spears: spear.s is not in this test
.text
.section __TEXT,__cstring,cstring_literals
Lqa0: .asciz "minecraft:golden_sword"
Lqa1: .asciz "minecraft:crossbow"
.text
; w25 PIGLIN or BRUTE
Lq_fight:
    ENTER
    mov w25, w0
    bl Lq_new
    AT 1.5, 1.0, 0.5
    bl Lw_player
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, w25
    bl Lq_mob
    mov x19, x0
    MINDOF x20, x19
    CALL x19, _gl_pl_fight, GL_USE
    EXPECT w0, 0, "no fight without a target", x0
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    CALL x19, _gl_pl_fight, GL_USE
    EXPECT w0, 1, "it fights with its hands", x0
    mov w22, #0
1:  ADR x9, Lqarm
    ldr x1, [x9, w22, uxtw #3]
    add x0, x19, #EN_EQUIP
    mov w2, #1
    bl Lg_put
    CALL x19, _gl_pl_fight, GL_USE
    cmp w22, #0
    ccmp w25, #BRUTE, #4, ne
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    CHECK "a piglin does not hit with a crossbow, a brute does", x22
    add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    orr w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    add x0, x19, #EN_EQUIP
    bl _item_clear
    CALL x19, _gl_pl_fight, GL_USE
    EXPECT w0, 0, "nobody fights a player in creative mode", x0
    CALL x19, _gl_pl_fight, GL_STOP
    TGT x9, x19
    cmp x9, #0
    cset w0, eq
    CHECK "and forgets that one", x9
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    bic w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    ; 200 ticks without a way
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    ADR x9, _stub_level
    ldr x21, [x9, #LVL_TIME]
    add x21, x21, #1                        ; as PR_CANT has it
    sub x9, x21, #200
    str x9, [x20, #PR_CANT]
    CALL x19, _gl_pl_fight, GL_CONT
    EXPECT w0, 1, "200 ticks without a way", x0
    CALL x19, _gl_pl_fight, GL_STOP
    TGT x9, x19
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1                  ; EF2_AGGRESSIVE
    cmp x9, #1
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "a fight that stops for another reason keeps the target", x9
    sub x9, x21, #201
    str x9, [x20, #PR_CANT]
    CALL x19, _gl_pl_fight, GL_CONT
    EXPECT w0, 0, "201 are too many", x0
    CALL x19, _gl_pl_fight, GL_STOP
    TGT x9, x19
    cmp x9, #0
    cset w0, eq
    CHECK "it gives up", x9
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    CALL x19, _gl_pl_fight, GL_START
    ldr x9, [x20, #PR_CANT]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1
    cmp x9, #0
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "a new fight starts afresh", x9
    mov w9, #50                             ; setAngerTarget erases it too
    str x9, [x20, #PR_CANT]
    mov x0, x19
    mov x1, #1
    bl Lq_hit
    ldr x9, [x20, #PR_CANT]
    cmp x9, #0
    cset w0, eq
    CHECK "a new anger forgets that there was no way", x9
    ; a hit every 21 ticks, and the arm swings
    mov w22, #0
    mov w23, #0
    mov w26, #0
2:  bl Lp_heal
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    mov w9, #0
    cmp w23, #1                             ; before the second hit its arm goes up, before the third it comes down
    cinc w9, w9, eq
    cinc w9, w9, eq
    cmp w23, #2
    mov w10, #4
    csel w9, w10, w9, eq
    mov w27, w9
    str w9, [x19, #EN_SWING]
    CALL x19, _gl_pl_fight, GL_TICK
    add w22, w22, #1
    bl Lw_health
    fmov s1, #20.0
    fcmp s0, s1
    b.pl 3f
    add w23, w23, #1
    sub w9, w22, w26
    mov w26, w22
    cmp w23, #1
    b.eq 31f
    EXPECT w9, 21, "21 ticks from hit to hit", x9
31: ldr w9, [x19, #EN_SWING]
    cmp w23, #2
    mov w10, #1
    cinc w10, w10, eq
    cmp w9, w10
    cset w0, eq
    CHECK "the arm swings, unless it is going up", x23
3:  cmp w23, #3
    b.eq 4f
    cmp w22, #200
    b.ne 2b
4:  EXPECT w23, 3, "three hits", x23
    LEAVE

; the way to the target: MoveToTargetSink
Lq_pursuit:
    ENTER
    bl Lq_new
    AT 10.5, 1.0, 0.5
    bl Lw_player
    MOB x19, PIGLIN, 0.5
    MINDOF x20, x19
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    bl Lp_heal
    CALL x19, _gl_pl_fight, GL_TICK
    add x21, x1, #GS_STATE
    ldr w9, [x21]                           ; FM_WALK
    ldr x10, [x21, #16]                     ; FM_END
    cmp w9, #1
    ccmp x10, #0, #0, eq
    cset w0, eq
    CHECK "it wants to walk first", x9
    CALL x19, _gl_pl_fight, GL_TICK
    ADR x9, _stub_level
    ldr x22, [x9, #LVL_TIME]
    ldr x9, [x21, #16]
    sub x9, x9, x22
    WITHIN w9, 150, 250, "then it goes, for 150 to 250 ticks", x9
    mov x0, x19
    bl _nav_done
    ldp w9, w10, [x21, #4]
    cmp w0, #0
    ccmp w9, #10, #0, eq
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "to the player", x9
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_NSPD]
    fmov d1, #1.0
    fcmp d0, d1
    cset w0, eq
    CHECK "at its full speed", xzr
    ldr x9, [x20, #PR_CANT]
    cmp x9, #0
    cset w0, eq
    CHECK "there is a way", x9
    AT 12.5, 1.0, 0.5
    bl Lw_player
    CALL x19, _gl_pl_fight, GL_TICK
    ldr w9, [x21, #4]
    EXPECT w9, 10, "two blocks do not matter", x9
    AT 13.5, 1.0, 0.5
    bl Lw_player
    CALL x19, _gl_pl_fight, GL_TICK
    ldp w9, w10, [x21, #4]
    ldr w11, [x21, #12]
    cmp w9, #13
    ccmp w10, #1, #0, eq
    ccmp w11, #0, #0, eq
    cset w0, eq
    CHECK "three do", x9
    AT 13.5, 1.0, 3.5
    bl Lw_player
    CALL x19, _gl_pl_fight, GL_TICK
    ldr w9, [x21, #12]
    EXPECT w9, 3, "to the side as well", x9
    str x22, [x21, #16]                     ; the time is up, but only after this tick
    CALL x19, _gl_pl_fight, GL_TICK
    ldr x9, [x21, #16]
    cmp x9, x22
    cset w0, eq
    CHECK "it walks on until its time is over", x9
    sub x9, x22, #1
    str x9, [x21, #16]
    CALL x19, _gl_pl_fight, GL_TICK
    mov x0, x19
    bl _nav_done
    ldr x9, [x21, #16]
    ldr w10, [x21]
    cmp w0, #1
    ccmp x9, #0, #0, eq
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "then it stops", x9
    ; after a way on which it got stuck it waits up to 40 turns
    mov w23, #0
    mov w24, #99
    mov w25, #0
1:  mov w9, #1
    str w9, [x21]
    sub x9, x22, #1
    str x9, [x21, #16]
    ldr x9, [x19, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    orr w10, w10, #AIF_STUCK
    str w10, [x9, #AI_FLAGS]
    CALL x19, _gl_pl_fight, GL_TICK
    ldr w9, [x21, #24]                      ; FM_RETRY
    cmp w9, w24
    csel w24, w9, w24, lt
    cmp w9, w25
    csel w25, w9, w25, gt
    add w23, w23, #1
    cmp w23, #400
    b.ne 1b
    cmp w24, #0
    mov w9, #39
    ccmp w25, w9, #0, eq
    cset w0, eq
    CHECK "0 to 39 turns", x25
    mov w9, #2
    str w9, [x21, #24]
    mov w23, #0
2:  mov w9, #1
    str w9, [x21]
    CALL x19, _gl_pl_fight, GL_TICK
    add w23, w23, #1
    ldr x9, [x21, #16]
    cbnz x9, 3f
    cmp w23, #9
    b.ne 2b
3:  EXPECT w23, 3, "it goes in the third turn", x23
    ; where the target is out of reach that is noted, with the time, once
    CALL x19, _gl_pl_fight, GL_STOP
    AT 8.5, 1.0, 0.5
    bl Lw_player
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 7, 1, -1, 7, 3, 1
    WFILL 9, 1, -1, 9, 3, 1
    WFILL 8, 1, -1, 8, 3, -1
    WFILL 8, 1, 1, 8, 3, 1
    WFILL 8, 3, 0, 8, 3, 0
    CALL x19, _gl_pl_fight, GL_TICK
    CALL x19, _gl_pl_fight, GL_TICK
    ldr x9, [x20, #PR_CANT]
    add x10, x22, #1
    cmp x9, x10
    cset w0, eq
    CHECK "there is no way to a player in a stone box", x9
    ADR x9, _stub_level
    add x10, x22, #50
    str x10, [x9, #LVL_TIME]
    CALL x19, _gl_pl_fight, GL_STOP
    CALL x19, _gl_pl_fight, GL_TICK
    CALL x19, _gl_pl_fight, GL_TICK
    ldr x9, [x20, #PR_CANT]
    add x10, x22, #1
    cmp x9, x10
    cset w0, eq
    CHECK "the first time counts", x9
    ldp d0, d1, [x19, #EN_POS]              ; and it stands where the target is
    ldr d2, [x19, #EN_POS + 16]
    bl Lw_player
    CALL x19, _gl_pl_fight, GL_TICK
    ldr x9, [x20, #PR_CANT]
    cmp x9, #0
    cset w0, eq
    CHECK "until it reaches the target", x9
    LEAVE

; StartHuntingHoglin: who may begin a hunt, and what the others learn of it
Lq_hunt:
    ENTER
    bl Lq_new
    MOB x19, PIGLIN, 0.5
    MOB x22, HOGLIN, 6.5
    MOB x23, PIGLIN, 0.5, 3.5
    MOB x24, PIGLIN, 0.5, 4.5
    MOB x25, PIGLIN, 0.5, 5.5
    MOB x26, 0, -4.5
    MINDOF x20, x19
    MINDOF x21, x23
    mov x0, x19
    bl Lq_sense
    CALL x19, _gl_pl_hunt, GL_USE
    ldr x9, [x1, #GS_STATE]
    cmp w0, #1
    ccmp x9, x22, #0, eq
    cset w0, eq
    CHECK "it may hunt the hoglin", x9
    ; one obstacle at a time
    mov w27, #0
1:  ldr w28, [x19, #EN_FLAGS]
    cmp w27, #0
    b.ne 2f
    orr w9, w28, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
2:  mov x9, #-1
    cmp w27, #1
    csinc x9, x9, xzr, ne                   ; 1: its last hunt is not long enough ago
    cmp w27, #8
    csel x9, xzr, x9, eq                    ; 8: the last tick of that, which is over
    str x9, [x20, #PR_HUNT]
    cmp w27, #2
    cset w9, eq
    str w9, [x20, #PR_ANGER]
    cmp w27, #3
    mov w9, #PA_AVOID
    csel w9, w9, wzr, eq
    str w9, [x20, #PR_ACT]
    cmp w27, #4
    csel x1, x26, xzr, eq
    mov x0, x19
    bl _ai_set_target
    cmp w27, #5
    cset w9, eq
    ldr w10, [x19, #HD_FLAGS]
    bfi w10, w9, #21, #1                    ; HDF_NOHUNT
    str w10, [x19, #HD_FLAGS]
    cmp w27, #6
    cset w9, eq
    ldr w10, [x22, #HD_FLAGS]
    bfi w10, w9, #21, #1
    str w10, [x22, #HD_FLAGS]
    cmp w27, #7                             ; 7: another has hunted, 9: a baby, 10: one 17 blocks away, 11: one 15 away
    ccmp w27, #9, #0, lo
    mov x9, #-1
    cmp w27, #7
    mov w10, #5
    csel x9, x10, x9, hs
    cmp w27, #8
    csinv x9, x9, xzr, ne
    str x9, [x21, #PR_HUNT]
    ldr w9, [x23, #EN_FLAGS]
    cmp w27, #9
    cset w10, eq
    bfi w9, w10, #7, #1
    str w9, [x23, #EN_FLAGS]
    mov x0, x23
    fmov d0, #0.5
    cmp w27, #10
    b.lo 3f
    cmp w27, #10
    AT -16.5, 1.0, 0.5
    b.eq 3f
    fmov d0, #-14.5
3:  bl Lq_at
    CALL x19, _gl_pl_hunt, GL_USE
    cmp w27, #8
    ccmp w27, #9, #4, ne
    ccmp w27, #10, #4, ne
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    CHECK "who may hunt", x27
    str w28, [x19, #EN_FLAGS]
    add w27, w27, #1
    cmp w27, #12
    b.ne 1b
    ; it begins: of three others one joins in, one has a target and one does not hunt
    mov x9, #-1
    str x9, [x20, #PR_HUNT]
    str x9, [x21, #PR_HUNT]
    mov x0, x23
    fmov d0, #0.5
    bl Lq_at
    mov x0, x24
    mov x1, x26
    bl _ai_set_target
    ldr w9, [x25, #HD_FLAGS]
    orr w9, w9, #(1 << 21)                 ; HDF_NOHUNT
    str w9, [x25, #HD_FLAGS]
    CALL x19, _gl_pl_hunt, GL_USE
    CALL x19, _gl_pl_hunt, GL_START
    TGT x9, x19
    ldr w10, [x20, #PR_ANGER]
    ldr x11, [x20, #PR_ANGRY]
    cmp x9, x22
    ccmp x11, x22, #0, eq
    mov w12, #600
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "the hunt begins", x10
    ldr w9, [x20, #PR_HUNT]
    WITHIN w9, 600, 2400, "the hunter waits for the next one", x9
    TGT x9, x23
    ldr w10, [x21, #PR_ANGER]
    cmp x9, x22
    mov w12, #600
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "another joins in", x9
    TGT x9, x24
    cmp x9, x26
    cset w0, eq
    CHECK "who has a target keeps it", x9
    TGT x9, x25
    cmp x9, #0
    cset w0, eq
    CHECK "who does not hunt stays", x9
    MINDOF x9, x24
    ldr w27, [x9, #PR_HUNT]
    MINDOF x9, x25
    ldr w28, [x9, #PR_HUNT]
    WITHIN w27, 600, 2400, "but all it sees wait too", x27
    WITHIN w28, 600, 2400, "whether they hunt or not", x28
    LEAVE

; whom it chooses: a_piglin_picks_its_anger_then_a_nemesis_then_a_goldless_player and its likes. Lq_first(x0 EN*) -> x0 the
; target of the first target goal that finds one, asked in turns like the selector does
Lq_first:
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    bl Lq_blink
    mov w23, #0
1:  mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr w22, [x20, #AI_NTARGETS]
2:  cbz w22, 4f
    ldr x24, [x21, #GS_GOAL]
    ldr x9, [x24, #GL_USE]
    mov x0, x19
    mov x1, x20
    add x2, x21, #GS_STATE
    ldr x3, [x21, #GS_PARAMS]
    blr x9
    cbnz w0, 3f
    add x21, x21, #GS_SIZE
    sub w22, w22, #1
    b 2b
4:  add w23, w23, #1
    cmp w23, #200
    b.ne 1b
    mov x0, #0
    LEAVE
3:  ldr x9, [x24, #GL_START]
    mov x0, x19
    mov x1, x20
    add x2, x21, #GS_STATE
    ldr x3, [x21, #GS_PARAMS]
    blr x9
    TGT x22, x19
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x22
    LEAVE
Lq_choice:
    ENTER
    bl Lq_new
    AT 2.5, 1.0, 0.5
    bl Lw_player
    MOB x19, PIGLIN, 0.5
    MOB x25, BRUTE, 0.5, 2.5
    MOB x22, 24, 3.5                        ; a wither skeleton
    MINDOF x20, x19
    MINDOF x26, x25
    mov x0, x19
    bl Lq_sense
    mov x0, x19                             ; its turn may have taken a look already
    mov x1, #0
    bl _ai_set_target
    ldr w9, [x20, #PR_GOLDLESS]
    ldr x10, [x20, #PR_NEMESIS]
    cmp w9, #0
    ccmp x10, x22, #0, ne
    cset w0, eq
    CHECK "it notices the player without gold and the wither skeleton", x9
    mov x0, x19
    bl Lq_first
    cmp x0, x22
    cset w0, eq
    CHECK "a piglin goes for the skeleton first", x0
    mov x0, x25
    bl Lq_first
    cmp x0, #1
    cset w0, eq
    CHECK "a brute for the player", x0
    mov x0, x19
    mov x1, #1
    mov w2, #600
    bl Lq_angry
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl Lq_first
    cmp x0, #1
    cset w0, eq
    CHECK "a piglin's anger comes before both", x0
    mov x0, x25
    mov x1, x22
    mov w2, #600
    bl Lq_angry
    mov x0, x25
    mov x1, #0
    bl _ai_set_target
    mov x0, x25
    bl Lq_first
    cmp x0, x22
    cset w0, eq
    CHECK "and a brute's", x0
    ; the same choice is made again for the target it has (check_target): the piglin's anger is over
    str wzr, [x20, #PR_ANGER]
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    TGT x9, x19
    cmp x9, #0
    cset w0, eq
    CHECK "it lets the player go for the skeleton", x9
    mov x0, x19
    mov x1, x22
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    TGT x9, x19
    cmp x9, x22
    cset w0, eq
    CHECK "and keeps after that", x9
    str wzr, [x26, #PR_ANGER]
    mov x0, x25
    mov x1, x22
    bl _ai_set_target
    mov x0, x25
    bl Lq_sense
    TGT x9, x25
    cmp x9, #0
    cset w0, eq
    CHECK "a brute lets the skeleton go for the player", x9
    ; a zombified piglin nearer than 6 blocks: no fight
    MOB x23, ZPIGLIN, 0.5, 6.4
    mov x0, x19
    mov x1, x22
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    TGT x9, x19
    ldr w27, [x20, #PR_AVOIDTTL]
    cmp x9, #0
    cset w0, eq
    CHECK "with a zombified piglin 5.9 blocks away it lets everybody go", x9
    WITHIN w27, 101, 141, "and runs for 5 to 7 seconds", x27
    str wzr, [x20, #PR_AVOIDTTL]
    str wzr, [x20, #PR_ACT]
    AT 0.5, 1.0, 6.6
    str d2, [x23, #EN_POS + 16]
    mov x0, x19
    mov x1, x22
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    TGT x9, x19
    ldr w10, [x20, #PR_AVOIDTTL]
    cmp x9, x22
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "6.1 blocks away it does not care", x9
    ; babyAvoidNemesis
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl Lq_sense
    ldr w9, [x20, #PR_AVOIDTTL]
    ldr x10, [x20, #PR_AVOID]
    cmp x10, x22
    sub w9, w9, #101
    mov w11, #40
    ccmp w9, w11, #2, eq
    cset w0, ls
    CHECK "a baby runs from the skeleton", x9
    LEAVE

; update_activity_syncs_aggressive_from_the_attack_target; when it stops to run
Lq_activity:
    ENTER
    bl Lq_new
    MOB x19, PIGLIN, 0.5
    MOB x22, 0, 4.5
    MOB x23, ZPIGLIN, 0.5, 5.5
    MOB x24, HOGLIN, 0.5, -6.5
    MINDOF x20, x19
    mov w9, #10
    str w9, [x20, #PR_SEENADM]
    mov x0, x19
    mov x1, x22
    mov w2, #600
    bl Lq_angry
    mov w9, #200                            ; its sensor sleeps
    str w9, [x20, #PR_SENSE]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    CKCALL _piglin_step
    ldr w9, [x20, #PR_ACT]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1
    cmp w9, #PA_ADMIRE
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "who admires with a target is aggressive", x9
    ldr w9, [x20, #PR_SEENADM]
    ldr w10, [x20, #PR_ANGER]
    mov w11, #599
    cmp w9, #9
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "a turn takes one tick off", x9
    str wzr, [x20, #PR_SEENADM]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    bl _piglin_step
    ldr w9, [x20, #PR_ACT]
    ldr w10, [x19, #HD_FLAGS]
    ubfx w10, w10, #23, #1                  ; HDF_FIGHT
    cmp w9, #PA_FIGHT
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "then it fights", x9
    mov w9, #1                              ; the last tick of its anger
    str w9, [x20, #PR_ANGER]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    bl _piglin_step
    ldr w9, [x20, #PR_ACT]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1
    TGT x11, x19
    cmp w9, #PA_IDLE
    ccmp w10, #0, #0, eq
    ccmp x11, #0, #0, eq
    cset w0, eq
    CHECK "no longer than it is angry", x9
    ; it runs: until the time is up, the zombified piglin is out of its mind, or the hoglins are no more
    mov w25, #0
1:  mov w9, #PA_AVOID
    str w9, [x20, #PR_ACT]
    mov w9, #50
    str w9, [x20, #PR_AVOIDTTL]
    cmp w25, #2
    csel x1, x23, x24, lo
    csel x9, x23, xzr, eq
    cmp w25, #0
    csel x9, x23, xzr, eq                   ; 0: it still sees the zombified piglin, 1: not any more
    str x9, [x20, #PR_ZOMB]
    ldr w10, [x23, #EN_ID]
    str w10, [x20, #PR_ZOMB + 8]
    add x0, x20, #PR_AVOID
    bl _ai_remember
    cmp w25, #2                             ; 2: more hoglins than piglins, 3: as many
    mov w9, #1
    cinc w9, w9, eq
    stp wzr, w9, [x20, #PR_NPIG]
    mov x0, x23                             ; 6.4 away: it is not near enough to run anew
    ldr x1, [x19, #EN_AI]
    AT 0.5, 1.0, 6.9
    str d2, [x23, #EN_POS + 16]
    mov x0, x19
    CKCALL _piglin_step
    ldr w9, [x20, #PR_AVOIDTTL]
    ldr d0, [x20, #PR_AVOIDAT + 16]
    fcvtms w12, d0
    tst w25, #1
    mov w10, #49
    csel w10, w10, wzr, eq
    cmp w9, w10
    cset w0, eq
    CHECK "when it stops to run", x25
    cmp w25, #2
    mov w10, #6
    mov w11, #-7
    csel w10, w10, w11, lo
    cmp w12, w10
    cset w0, eq
    CHECK "it knows where that one is", x25
    add w25, w25, #1
    cmp w25, #4
    b.ne 1b
    LEAVE

; a_brute_that_wanders_off_walks_back_home, a_brute_tries_the_way_home_once_every_80_ticks, a_brute_visits_a_nearby_piglin_or_brute
.section __TEXT,__const
.p2align 2
Lqhome: .long 24, 2, 1,  5, 2, 0,  120, 2, 0,  24, 0, 0,  24, 1, 0,  10, 2, 0,  11, 2, 1   ; x, PR_HASHOME, whether it goes
.set NHOME, 7
; the brute's x and the other's in 1/100, who that is, then whether it visits piglins and brutes
Lqvisit: .long 50, 550, PIGLIN, 1, 0
    .long 50, 550, BRUTE, 0, 1
    .long 50, 2050, PIGLIN, 0, 0
    .long 50, 200, PIGLIN, 0, 0
    .long 350, 599, PIGLIN, 0, 0            ; 2.49 away, but near enough by the blocks
    .long 50, 850, PIGLIN, 1, 0
    .long 50, 860, PIGLIN, 0, 0
.set NVISIT, 7
.text
; Lq_hundredth(w0) -> d0
Lq_hundredth:
    scvtf d0, w0
    mov w9, #100
    scvtf d1, w9
    fdiv d0, d0, d1
    ret
Lq_home:
    ENTER
    bl Lq_new
    MOB x19, BRUTE, 0.5
    MINDOF x20, x19
    mov w22, #0
1:  ADR x23, Lqhome
    mov w9, #12
    umaddl x23, w22, w9, x23
    ldp w9, w10, [x23]
    str w9, [x20, #PR_HOME]
    mov w9, #1
    str w9, [x20, #PR_HOME + 4]
    str wzr, [x20, #PR_HOME + 8]
    str w10, [x20, #PR_HASHOME]
    CALL x19, _gl_pl_home, GL_USE
    str xzr, [x1, #GS_STATE]
    ldr w9, [x23, #8]
    cmp w0, w9
    cset w0, eq
    CHECK "a brute walks home from 10 to 100 blocks away", x22
    add w22, w22, #1
    cmp w22, #NHOME
    b.ne 1b
    CALL x19, _gl_pl_home, GL_USE
    ldr x9, [x19, #EN_AI]
    mov w10, #AI_PEND
    add x9, x9, x10
    ldr w9, [x9, #PH_TARGET]
    cmp w0, #1
    ccmp w9, #11, #0, eq
    cset w0, eq
    CHECK "and there", x9
    CALL x19, _gl_pl_home, GL_USE
    EXPECT w0, 0, "it does not look for a way twice", x0
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #79
    str x10, [x9, #LVL_TIME]
    CALL x19, _gl_pl_home, GL_USE
    EXPECT w0, 0, "nor 79 ticks later", x0
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    CALL x19, _gl_pl_home, GL_USE
    EXPECT w0, 1, "but after 80", x0
    CALL x19, _gl_pl_home, GL_START
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_NSPD]
    FD d1, 0.6
    fcmp d0, d1
    cset w0, eq
    CHECK "it walks there slowly", xzr
    CALL x19, _gl_pl_home, GL_CONT
    EXPECT w0, 1, "and goes on", x0
    CALL x19, _gl_pl_home, GL_STOP
    CALL x19, _gl_pl_home, GL_CONT
    EXPECT w0, 0, "until it stops", x0
    ; visits
    mov w22, #0
2:  bl Lq_new
    ADR x23, Lqvisit
    mov w9, #20
    umaddl x23, w22, w9, x23
    ldr w0, [x23]
    bl Lq_hundredth
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, #BRUTE
    bl Lq_mob
    mov x19, x0
    ldr w0, [x23, #4]
    bl Lq_hundredth
    fmov d1, #1.0
    fmov d2, #0.5
    ldr w0, [x23, #8]
    bl Lq_mob
    mov x24, x0
    CALL x19, _gl_pl_visit, GL_USE, 0
    mov w25, w0
    CALL x19, _gl_pl_visit, GL_USE, 1
    ldp w9, w10, [x23, #12]
    cmp w25, w9
    ccmp w0, w10, #0, eq
    cset w0, eq
    CHECK "a brute visits a piglin or a brute", x22
    cbnz w22, 3f
    CALL x19, _gl_pl_visit, GL_USE, 0
    CALL x19, _gl_pl_visit, GL_START, 0
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_NSPD]
    FD d1, 0.6
    fcmp d0, d1
    cset w0, eq
    CHECK "it goes there slowly", xzr
    CALL x19, _gl_pl_visit, GL_CONT, 0
    EXPECT w0, 1, "until it is there", x0
    mov x0, x24
    AT 2.4, 1.0, 0.5
    bl Lq_at
    CALL x19, _gl_pl_visit, GL_CONT, 0
    EXPECT w0, 0, "two blocks from the other", x0
    mov x0, x24
    fmov d0, #5.5
    bl Lq_at
    MOB x25, PIGLIN, 2.0
    CALL x19, _gl_pl_visit, GL_USE, 0
    EXPECT w0, 0, "the nearest is near enough: no visit to another", x0
    ; the same goal is a piglin's
    CALL x25, _gl_pl_visit, GL_USE
    EXPECT w0, 1, "a piglin visits a piglin", x0
3:  add w22, w22, #1
    cmp w22, #NVISIT
    b.ne 2b
    LEAVE

; a_piglin_and_hoglin_walk_toward_what_they_look_at, inside the RunOne of the idle movement.
; Lq_look(x0 EN*) -> w0 1: in 60 tries it wants to walk to whom it looks at; x1 GS*
Lq_look:
    ENTER
    mov x19, x0
    mov w22, #60
1:  CALL x19, _gl_pl_idle, GL_USE
    ldr w9, [x1, #GS_STATE + 36]            ; IM_RUN
    cmp w9, #2
    b.eq 2f
    subs w22, w22, #1
    b.ne 1b
    mov w0, #0
    LEAVE
2:  mov w0, #1
    LEAVE
Lq_idle:
    ENTER
    bl Lq_new
    MOB x19, HOGLIN, 0.5
    MOB x22, PIGLIN, 5.5
    MINDOF x20, x19
    mov x0, x19
    bl Lq_look
    mov x21, x1
    ldr x9, [x21, #GS_STATE + 72]           ; IM_WHO
    ldr w10, [x21, #GS_STATE + 88]          ; IM_AT
    cmp w0, #1
    ccmp x9, x22, #0, eq
    ccmp w10, #5, #0, eq
    cset w0, eq
    CHECK "a hoglin walks to whom it looks at", x10
    CALL x19, _gl_pl_idle, GL_START
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_NSPD]
    FD d1, 0.4
    fcmp d0, d1
    cset w0, eq
    CHECK "at 0.4", xzr
    mov x0, x19
    fmov d0, #4.5
    bl Lq_at
    CALL x19, _gl_pl_idle, GL_CONT
    EXPECT w0, 0, "within 3 blocks it is there", x0
    AT 2.9, 1.0, 1.9
    str d2, [x19, #EN_POS + 16]
    mov x0, x19
    bl Lq_at
    CALL x19, _gl_pl_idle, GL_CONT
    EXPECT w0, 1, "but not 4 blocks off by the steps", x0
    mov x0, x19
    fmov d0, #0.5
    str d0, [x19, #EN_POS + 16]
    bl Lq_at
    CALL x19, _gl_pl_idle, GL_CONT
    EXPECT w0, 1, "from 5 blocks away it goes on", x0
    ; whom it walks to walks as well
    mov x0, x22
    fmov d0, #7.5
    bl Lq_at
    CALL x19, _gl_pl_idle, GL_TICK
    ldr w9, [x21, #GS_STATE + 88]
    EXPECT w9, 5, "two blocks further: the same way", x9
    mov x0, x22
    fmov d0, #8.0
    bl Lq_at
    fmov d0, #1.5
    str d0, [x22, #EN_POS + 16]
    CALL x19, _gl_pl_idle, GL_TICK
    ldp w9, w10, [x21, #GS_STATE + 88]
    ldr w11, [x21, #GS_STATE + 96]
    cmp w9, #8
    ccmp w10, #1, #0, eq
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "more: a new way", x9
    CALL x19, _gl_pl_idle, GL_STOP
    ldr w9, [x21, #GS_STATE + 36]
    ldr x10, [x21, #GS_STATE + 72]
    mov x0, x19
    mov w24, w9
    mov x25, x10
    bl _nav_done
    cmp w0, #1
    ccmp w24, #0, #0, eq
    ccmp x25, #0, #0, eq
    cset w0, eq
    CHECK "and then it stands", x24
    ; per case: x of one, x of another (0 none), what is different, whether it goes
    mov w23, #0
1:  bl Lq_new
    ADR x24, Lqlook
    add x24, x24, w23, uxtw #4
    ldp w25, w26, [x24, #8]
    cmp w25, #1                             ; 1: a piglin looks, 2: that sees gold in a hand
    mov w0, #PIGLIN
    mov w9, #HOGLIN
    csel w0, w9, w0, lo
    cmp w25, #3
    csel w0, w9, w0, hs
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    bl Lq_mob
    mov x19, x0
    MINDOF x20, x19
    cmp w25, #2
    cset w9, eq
    str w9, [x20, #PR_LOVED]
    cmp w25, #3                             ; 3: in a fight, 4: a wall, 5: it rides
    cset w9, eq
    cmp w25, #5
    mov w10, #PA_RIDE
    csel w9, w10, w9, eq
    str w9, [x20, #PR_ACT]
    cmp w25, #4
    b.ne 2f
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 2, 1, -32, 2, 1, 31               ; low enough to look over, and too long to walk around
    WFILL 3, 1, -32, 3, 2, 31
2:  ldr w0, [x24]
    bl Lq_hundredth
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, #PIGLIN
    bl Lq_mob
    ldr w0, [x24, #4]
    cbz w0, 3f
    bl Lq_hundredth
    fmov d1, #1.0
    fmov d2, #0.5
    mov w0, #PIGLIN
    bl Lq_mob
3:  mov x0, x19
    bl Lq_look
    cmp w0, w26
    cset w0, eq
    CHECK "to whom it walks", x23
    add w23, w23, #1
    cmp w23, #NLOOK
    b.ne 1b
    ; the pause: 30 to 60 ticks
    bl Lq_new
    MOB x19, HOGLIN, 0.5
    CALL x19, _gl_pl_idle, GL_USE
    mov x21, x1
    mov w9, #3
    str w9, [x21, #GS_STATE + 36]
    mov w23, #0
    mov w24, #999
    mov w25, #0
4:  CALL x19, _gl_pl_idle, GL_START
    ldr w9, [x21, #GS_STATE + 68]           ; IM_UNTIL
    ldr w10, [x19, #EN_AGE]
    sub w9, w9, w10
    cmp w9, w24
    csel w24, w9, w24, lt
    cmp w9, w25
    csel w25, w9, w25, gt
    add w23, w23, #1
    cmp w23, #400
    b.ne 4b
    cmp w24, #30
    mov w9, #60
    ccmp w25, w9, #0, eq
    cset w0, eq
    CHECK "it pauses for 30 to 60 ticks", x25
    ldr w9, [x21, #GS_STATE + 68]
    sub w9, w9, #1
    str w9, [x19, #EN_AGE]
    CALL x19, _gl_pl_idle, GL_CONT
    EXPECT w0, 1, "to its last tick", x0
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    CALL x19, _gl_pl_idle, GL_CONT
    EXPECT w0, 0, "and no longer", x0
    LEAVE
.section __TEXT,__const
.p2align 2
Lqlook:
    .long 550, 0, 0, 1
    .long 550, 0, 1, 1
    .long 550, 0, 2, 0
    .long 550, 0, 3, 0
    .long 550, 0, 5, 0
    .long 200, 0, 0, 0
    .long 2050, 0, 0, 0
    .long 200, 550, 0, 0
    .long 860, 0, 0, 0
    .long 840, 0, 0, 1
    .long 550, 0, 4, 0
.text

.globl _main
_main:
    ENTER
    mov w28, w0                         ; argc: with an argument only the scenes of one rule each
    GOT x9, ___stdoutp                  ; a crash loses no line
    ldr x0, [x9]
    mov x1, #0
    mov w2, #2
    mov x3, #0
    bl _setvbuf
    CSTR x0, "build/pack/26.4.1.pack"
    bl _access_ok
    cbnz w0, 1f
    CSTR x0, "SKIP piglin: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl Lr_start
    cmp w28, #1
    b.gt 3f
    bl Lp_brutefight
    bl Lp_bruteturn
    bl Lp_brutecalls
    bl Lp_gold
    bl Lp_flight
    bl Lp_repel
    bl Lp_hog
    bl Lp_saves
    bl _loot_init
    mov w9, w0
    cmp w0, #0
    cset w0, eq
    CHECK "loot tables", x9
    CSTR x0, "minecraft:gameplay/piglin_bartering"
    CKCALL _loot_find
    mov w9, w0
    cmp w0, #0
    cset w0, ge
    CHECK "the trade's table", x9
    ADR x0, Lgseqs
    mov x1, #7
    bl _loot_seq_init
    bl Lg_barter
    bl Lg_trades
    bl Lg_hit
    bl Lg_reach
    bl Lg_walk
    bl Lg_goes
    bl Lg_pack
    bl Lg_anger
    bl Lg_hunt
    bl Lg_ride
    bl Lg_love
3:
    bl Lq_told
    bl Lq_hoglincall
    bl Lq_universal
    bl Lq_sensed
    bl Lq_pighurt
    bl Lq_retreat
    bl Lq_hogs
    bl Lq_repel
    mov w0, #PIGLIN
    bl Lq_fight
    mov w0, #BRUTE
    bl Lq_fight
    bl Lq_pursuit
    bl Lq_hunt
    bl Lq_choice
    bl Lq_activity
    bl Lq_home
    bl Lq_idle
    CSTR x0, "piglin"
    bl _t_done
    LEAVE
