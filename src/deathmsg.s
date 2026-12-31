; The local player's combat history (CombatTracker) and the death message made from it: who or what killed them,
; with which named item, and what a deadly fall began with. Main thread only.
; Ported from reference/horizon: crates/horizon-client/src/game/items/combat.rs (record_combat, recheck_combat,
; most_significant_fall, fall_location, combat_death_message_for), crates/horizon-client-core/src/scoreboard.rs
; (death_message_args), text.rs (format_translation), crates/horizon-world/src/climbing.rs (on_climbable).
;
; vitals.s calls in through _vit_hooks once _dm_init has filled them; nothing else has to run per tick.
;   _dm_init()                                  once, after _pack_open and the language
;   _dm_message(char *out, x1 cap, cstr player) the finished line. Ends the fight: ask once per death
;   _dm_parts(DP *out, cstr player)             the same as translation key and arguments
;   _dm_tag(NW *out)                            the line _dm_message has just made as a component, as in a packet, with
;                                               the hover and click of its parts. out from _nbtw_init. Call it right after
;   _dm_say(cstr, w1 flags) -> w0 1            the line _dm_message has just made goes into the chat with its colors and links;
;                                               0 = there is no chatlink.s, _ui_chat is the way
;   _dm_known()                                 0: the world was opened with a dead player, show nothing
;   _dm_mob_hit(EN*, w1 damage type, s0 what comes through, x2 attacker: EN*, 1 the player, 0)
;                                               entity.s, _ent_hit_fn: keeps the fights of the player's pets
;   _dm_seat                                    what belongs to the player whose turn it is, for serve.s
;   _dm_say_fn                                  fn(cstr): the owner is told how their pet died
; The lines carry section-sign codes: a named item has its rarity's color, a pet's name its own style. The player's name is
; shown as it is given: pass it in the style of its team. A killer's name is plain, as Horizon has it.
; Names are copied when the hit lands: the attacker may be gone by the time the player dies. A mob's named item is
; read when the message is made, as in vanilla.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"

.set NAMECAP, 256

; one hit
.set E_TYPE, 0          ; u32 damage type
.set E_DMG, 4           ; f32 what came through armour and absorption
.set E_FDIST, 8         ; f32 fall distance at the hit
.set E_LOC, 12          ; u32 FL_*
.set E_WHO, 16          ; u32 W_*
.set E_ID, 20           ; i32 network id of the attacker
.set E_HASITEM, 24      ; u32 E_ITEM is set
.set E_NAME, 32         ; char[NAMECAP] attacker, or the direct entity
.set E_ITEM, E_NAME + NAMECAP
.set E_SIZE, E_ITEM + NAMECAP

.set W_NONE, 0
.set W_ENTITY, 1        ; an entity caused it
.set W_SELF, 2          ; the player did
.set W_DIRECT, 3        ; nobody did, but this entity dealt it

; fall locations, the order of Lplaces
.set FL_NONE, 0
.set FL_LADDER, 1
.set FL_VINES, 2
.set FL_WEEPING, 3
.set FL_TWISTING, 4
.set FL_SCAFFOLD, 5
.set FL_OTHER, 6
.set FL_WATER, 7

; The fight. Only three hits of it can matter for the message, so only those are kept: a fight in lava has hundreds.
.set M_NOW, 0           ; i64 ticks
.set M_LAST, 8          ; i64 when the last hit landed
.set M_HURTAT, 16       ; i64 when M_HURTNAME hurt the player
.set M_INCOMBAT, 24     ; u32
.set M_N, 28            ; u32 0 no hits, else 1
.set M_HASFALL, 32      ; u32 M_FALL is set
.set M_HASALT, 36       ; u32 M_ALT is set
.set M_BEST, 40         ; f32 fall distance behind M_FALL
.set M_CLIMB, 44        ; u32 M_CX.. is set: the last thing climbed since standing on the ground
.set M_CX, 48           ; i32[3]
.set M_HURTWHO, 60      ; u32 W_NONE, W_ENTITY or W_SELF: lastHurtByMob
.set M_HURTNAME, 64
.set M_LASTHIT, M_HURTNAME + NAMECAP    ; E: the newest
.set M_FALL, M_LASTHIT + E_SIZE         ; E: the hit before the farthest fall
.set M_ALT, M_FALL + E_SIZE             ; E: the hardest hit that has a fall location
.set M_NEW, M_ALT + E_SIZE              ; E: being filled
.set M_WET, M_NEW + E_SIZE              ; u32 a pet: it is in water
.set M_SIZE, M_WET + 16

; the fight of a pet
.set PT_UUID, 0
.set PT_USED, 16        ; i64 the clock at its last hit
.set PT_M, 32
.set PT_SIZE, PT_M + M_SIZE
.set PETS, 16           ; the one hit longest ago goes when all are taken

; passive.s, for a wolf, a cat and a parrot
.set P_BITS, EN_DATA0 + 8
.set PB_TAME, 2
.set PB_OWNED, 64
.set P_OWNER, EN_EXTRA

; per damage type
.set TF_FALL, 1         ; #is_fall
.set TF_FAKE, 2         ; #always_most_significant_fall
.set TF_BLAST, 4        ; #is_explosion
.set TF_VARIANTS, 8     ; death_message_type fall_variants
.set TF_DESIGN, 16      ; intentional_game_design
.set NTYPES, 128        ; DT_MAX of vitals.s

; per block: FL_* in bits 0-2
.set BF_CLIMB, 8
.set BF_TRAPDOOR, 16
.set BF_LADDER, 32
.set NBLOCKS, 4096

; DP: a message in parts
.set DP_KEY, 0          ; char[128]
.set DP_N, 128          ; u32 arguments
.set DP_ARGS, 136       ; cstr[3], valid until the next call
.set DP_SIZE, 160

; nbt.s
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_SIZE, 48
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32

; vitals.s
.set VH_HIT, 0
.set VH_TICK, 8
.set VH_LANDED, 16
.set VH_RESET, 24

.macro LITF s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm

.zerofill __DATA,__common,_dm_say_fn,8,3
.globl _dm_say_fn
.zerofill __DATA,__bss,dm_clock,8,3         ; i64 ticks
.set STYLED, 1024
.zerofill __DATA,__bss,dm_selfname,STYLED,3
.zerofill __DATA,__bss,dm_whoname,STYLED,3
.zerofill __DATA,__bss,dm_self,8,3          ; cstr the player's name in the message being made
.zerofill __DATA,__bss,dm_petids,12,2       ; u32 entity types: wolf, cat, parrot
.zerofill __DATA,__bss,dm_shots,12,2        ; u32 damage types: arrow, trident, fireworks
.zerofill __DATA,__bss,dm_pets,PETS*PT_SIZE,4
.zerofill __DATA,__bss,dm_petline,1024,3
.zerofill __DATA,__bss,dm_petname,NAMECAP,3
.zerofill __DATA,__bss,dm,M_SIZE,4
.zerofill __DATA,__bss,dm_types,NTYPES,3
.zerofill __DATA,__bss,dm_blocks,NBLOCKS,3
.zerofill __DATA,__bss,dm_ids,8,3           ; u32 entity types whose blast names them: end_crystal, tnt_minecart
.zerofill __DATA,__bss,dm_item,NAMECAP,3    ; a mob's item
.zerofill __DATA,__bss,dm_link,NAMECAP,3
.zerofill __DATA,__bss,dm_last,DP_SIZE,3    ; the parts of the last _dm_message
.zerofill __DATA,__bss,dm_own,SK_SIZE,3     ; the named item the player held at their last hit against themselves
.zerofill __DATA,__bss,dm_shown,SK_SIZE,3   ; the item in the last line

.section __TEXT,__cstring,cstring_literals
Lp0: .asciz "generic"
Lp1: .asciz "ladder"
Lp2: .asciz "vines"
Lp3: .asciz "weeping_vines"
Lp4: .asciz "twisting_vines"
Lp5: .asciz "scaffolding"
Lp6: .asciz "other_climbable"
Lp7: .asciz "water"
Lb0: .asciz "minecraft:ladder"
Lb1: .asciz "minecraft:vine"
Lb2: .asciz "minecraft:weeping_vines"
Lb3: .asciz "minecraft:weeping_vines_plant"
Lb4: .asciz "minecraft:twisting_vines"
Lb5: .asciz "minecraft:twisting_vines_plant"
Lb6: .asciz "minecraft:scaffolding"
.comm _srv_who, 4, 2                 ; serve.s: 0 = the turn of the player at the screen, else of a guest
.section __DATA,__const
.p2align 3
.globl _dm_seat                     ; docs/seat.txt
_dm_seat:
    .quad dm, M_SIZE
    .quad dm_own, SK_SIZE
    .quad 0
Lplaces: .quad Lp0, Lp1, Lp2, Lp3, Lp4, Lp5, Lp6, Lp7
Lblocks:                                    ; name, what the byte becomes
    .quad Lb0, FL_LADDER | BF_LADDER
    .quad Lb1, FL_VINES
    .quad Lb2, FL_WEEPING
    .quad Lb3, FL_WEEPING
    .quad Lb4, FL_TWISTING
    .quad Lb5, FL_TWISTING
    .quad Lb6, FL_SCAFFOLD | BF_CLIMB
    .quad 0
.text

; ---------------------------------------------------------------- start

; _dm_init(): reads the tags and damage types, and hooks into vitals.s. May run again.
FN _dm_init
    ENTER 176
    ; damage types
    mov w0, #5
    CSTR x1, "minecraft:is_fall"
    bl _tag_find
    mov w21, w0
    mov w0, #5
    CSTR x1, "minecraft:always_most_significant_fall"
    bl _tag_find
    mov w22, w0
    mov w0, #5
    CSTR x1, "minecraft:is_explosion"
    bl _tag_find
    mov w23, w0
    ADR x20, dm_types
    mov w19, #0
1:  CSTR x0, "minecraft:damage_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 2f
    mov x24, x0
    mov w0, w21
    mov w1, w19
    bl _tag_has
    mov w25, w0
    mov w0, w22
    mov w1, w19
    bl _tag_has
    orr w25, w25, w0, lsl #1
    mov w0, w23
    mov w1, w19
    bl _tag_has
    orr w25, w25, w0, lsl #2
    mov x0, x24
    bl Lmsgtype
    orr w25, w25, w0
    strb w25, [x20, x19]
    add w19, w19, #1
    cmp w19, #NTYPES
    b.lo 1b
2:  ; blocks
    ADR x20, dm_blocks
    mov w0, #0
    CSTR x1, "minecraft:climbable"
    bl _tag_find
    mov w21, w0
    mov w0, #0
    CSTR x1, "minecraft:trapdoors"
    bl _tag_find
    mov w22, w0
    mov w19, #0
3:  mov w0, w21
    mov w1, w19
    bl _tag_has
    mov w9, #FL_OTHER
    orr w23, w9, w0, lsl #3
    mov w0, w22
    mov w1, w19
    bl _tag_has
    and w9, w23, #BF_CLIMB
    orr w9, w9, #BF_TRAPDOOR
    orr w9, w9, #FL_LADDER
    cmp w0, #0
    csel w23, w9, w23, ne
    strb w23, [x20, x19]
    add w19, w19, #1
    cmp w19, #NBLOCKS
    b.lo 3b
    ADR x19, Lblocks
4:  ldr x0, [x19]
    cbz x0, 5f
    bl _blk_find
    ldr w9, [x19, #8]
    add x19, x19, #16
    cmp w0, #NBLOCKS
    b.hs 4b
    ldrb w10, [x20, w0, uxtw]
    and w10, w10, #BF_CLIMB
    orr w10, w10, w9
    strb w10, [x20, w0, uxtw]
    b 4b
5:  ADR x19, dm_ids
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    str w0, [x19]
    CSTR x0, "minecraft:tnt_minecart"
    bl _ent_find
    str w0, [x19, #4]
    ADR x19, dm_petids
.irp n, wolf, cat, parrot
    CSTR x0, "minecraft:\n"
    bl _ent_find
    str w0, [x19], #4
.endr
    ADR x19, dm_shots
.irp n, arrow, trident, fireworks
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    str w0, [x19], #4
.endr
    ADR x0, dm_pets
    mov w1, #0
    MOV32 w2, PETS*PT_SIZE
    bl _memset
    bl _dm_reset
    ADR x9, _vit_hooks
    ADR x10, _dm_hit
    ADR x11, _dm_tick
    stp x10, x11, [x9, #VH_HIT]
    ADR x10, _dm_landed
    ADR x11, _dm_reset
    stp x10, x11, [x9, #VH_LANDED]
    LEAVE

; Lmsgtype(cstr "minecraft:fall") -> w0 TF_VARIANTS, TF_DESIGN or 0: death_message_type of its file
Lmsgtype:
    ENTER 224
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x19, x19, x0, eq
    str x19, [sp]
    add x0, sp, #32
    mov x1, #128
    CSTR x2, "damage_type/%s"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _json_file
    cbz x0, 9f
    ldr x1, [sp, #16]
    CSTR x2, "death_message_type"
    add x3, sp, #160
    bl _json_find
    cmp w0, #1
    b.ne 9f
    add x0, sp, #160
    add x1, sp, #32
    mov x2, #64
    bl _json_str
    add x0, sp, #32
    CSTR x1, "fall_variants"
    bl _strcmp
    cbz w0, 1f
    add x0, sp, #32
    CSTR x1, "intentional_game_design"
    bl _strcmp
    cbnz w0, 9f
    mov w0, #TF_DESIGN
    LEAVE
1:  mov w0, #TF_VARIANTS
    LEAVE
9:  mov w0, #0
    LEAVE

; _dm_reset(): a new life
FN _dm_reset
    ADR x0, dm
    mov w1, #0
    mov x2, #M_SIZE
    b _memset

; ---------------------------------------------------------------- every tick

; _dm_tick(const PL*, LVL*): before the movement, once for each player in their turn
FN _dm_tick
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ADR x9, _srv_who                ; the pets' clock is the world's: once a tick, however many players
    ldr w9, [x9]
    cbnz w9, 1f
    ADR x19, dm_clock
    ldr x9, [x19]
    add x9, x9, #1
    str x9, [x19]
1:  ADR x19, dm
    ldr x9, [x19, #M_NOW]
    add x9, x9, #1
    str x9, [x19, #M_NOW]
    cbz x0, 9f
    cbz x1, 9f
    mov x20, x1
    ldp d0, d1, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS + 16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp, #48]
    str w3, [sp, #56]
    mov x0, x20
    bl _lvl_get
    mov w21, w0
    bl Lblockbits
    tbnz w0, #3, 7f                 ; BF_CLIMB
    tbz w0, #4, 9f                  ; BF_TRAPDOOR
    ; an open trapdoor continues the ladder below when both face the same way
    mov w0, w21
    CSTR x1, "open"
    bl _st_get_str
    cbz x0, 9f
    CSTR x1, "true"
    bl _strcmp
    cbnz w0, 9f
    ldp w1, w2, [sp, #48]
    ldr w3, [sp, #56]
    sub w2, w2, #1
    mov x0, x20
    bl _lvl_get
    mov w22, w0
    bl Lblockbits
    tbz w0, #5, 9f                  ; BF_LADDER
    mov w0, w22
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 9f
    mov x22, x0
    mov w0, w21
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 9f
    mov x1, x22
    bl _strcmp
    cbnz w0, 9f
7:  mov w9, #1
    str w9, [x19, #M_CLIMB]
    ldr x9, [sp, #48]
    ldr w10, [sp, #56]
    str x9, [x19, #M_CX]
    str w10, [x19, #M_CX + 8]
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; Lblockbits(w0 state) -> w0 its byte of dm_blocks
Lblockbits:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    cbz x0, 1f
    ldrh w9, [x0, #ST_BLOCK]
    mov w0, #0
    cmp w9, #NBLOCKS
    b.hs 1f
    ADR x10, dm_blocks
    ldrb w0, [x10, w9, uxtw]
1:  ldp x29, x30, [sp], #16
    ret

; _dm_landed(): the player stands on the ground, and any damage of the fall is dealt. Leaf.
FN _dm_landed
    ADR x9, dm
    str wzr, [x9, #M_CLIMB]
    ret

; ---------------------------------------------------------------- a hit

; _dm_hit(w0 damage type, s0 what comes through, x1 EN *attacker, 1 = the player, 0 = nobody, x2 EN *direct or 0,
; x3 const IV* or 0, x4 const PL* or 0, x5 LVL* or 0, d1 fall distance): every hit the player did not evade, before
; the health drops. One that a shield or absorption took whole (s0 = 0) only says who hurt the player last.
FN _dm_hit
    ADR x6, dm
; Lhit(x6 M*, and the same)
Lhit:
    ENTER
    mov x28, x6
    mov w19, w0
    fmov s8, s0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    fcvt s9, d1
    bl Lrecheck
    add x27, x28, #M_NEW
    str w19, [x27, #E_TYPE]
    str s8, [x27, #E_DMG]
    str s9, [x27, #E_FDIST]
    str wzr, [x27, #E_ID]
    str wzr, [x27, #E_HASITEM]
    strb wzr, [x27, #E_NAME]
    mov w25, #W_NONE
    mov w26, #0                     ; the attacker lives
    ADR x9, dm_types
    mov w10, #0
    cmp w19, #NTYPES
    b.hs 1f
    ldrb w10, [x9, w19, uxtw]
1:  mov w19, w10                    ; TF_*
    cbz x20, 4f
    cmp x20, #1
    b.ne 2f
    ; the player: their named item as it is now
    mov w25, #W_SELF
    mov w26, #1
    cbz x22, 6f
    ldr w9, [x22, #IV_SELECTED]
    cmp w9, #9
    b.hs 6f
    lsl w9, w9, #5                  ; SK_SIZE
    add x0, x22, x9
    add x1, x27, #E_ITEM
    bl Litem
    str w0, [x27, #E_HASITEM]
    cbz w0, 6f
    ADR x9, dm
    cmp x28, x9
    b.ne 6f                         ; a pet's fight
    ldrsw x9, [x22, #IV_SELECTED]
    add x1, x22, x9, lsl #5
    ADR x0, dm_own
    bl _item_copy
    b 6f
2:  mov w25, #W_ENTITY
    ldr w9, [x20, #EN_ID]
    str w9, [x27, #E_ID]
    ldr s0, [x20, #EN_MAXHP]
    fcmp s0, #0.0
    cset w26, gt
    mov x0, x20
    b 5f
4:  cbz x21, 44f
    ; nobody did it. Of blasts only a crystal's and a TNT minecart's are named
    tbz w19, #2, 41f
    ADR x9, dm_ids
    ldp w9, w10, [x9]
    ldr w11, [x21, #EN_TYPE]
    cmp w11, w9
    ccmp w11, w10, #4, ne
    b.ne 6f
41: mov w25, #W_DIRECT
    mov x0, x21
5:  add x1, x27, #E_NAME
    bl Lentname
    b 6f
44: ; a pet's hits do not say what struck it: only of a shot it is known. combat.rs mob_death_message
    ADR x9, dm
    cmp x28, x9
    b.eq 6f
    ldr w9, [x27, #E_TYPE]
    ADR x10, dm_shots
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    CSTR x0, "entity.minecraft.arrow"
    cmp w9, w11
    b.eq 45f
    CSTR x0, "entity.minecraft.trident"
    cmp w9, w12
    b.eq 45f
    CSTR x0, "entity.minecraft.firework_rocket"
    cmp w9, w13
    b.ne 6f
45: mov w25, #W_DIRECT
    bl _gui_trd
    mov x1, x0
    add x0, x27, #E_NAME
    bl Lcopy
6:  str w25, [x27, #E_WHO]
    ; lastHurtByMob. A mob that is gone, or goes with its own blast, can not be credited later
    cbz w26, 7f
    mov w9, w25
    cmp w25, #W_SELF
    b.eq 61f
    ldr w10, [x20, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    csel w9, wzr, w9, ne
    tbz w19, #2, 61f
    cmp x20, x21
    csel w9, wzr, w9, eq
61: ADR x10, dm                     ; a pet's death goes to the player's credit before another mob's
    cmp x28, x10
    b.eq 62f
    cmp w9, #W_SELF
    b.eq 62f
    ldr w10, [x28, #M_HURTWHO]
    cmp w10, #W_SELF
    b.ne 62f
    ldr x10, [x28, #M_NOW]
    ldr x11, [x28, #M_HURTAT]
    sub x10, x10, x11
    cmp x10, #100
    b.lt 7f
62: str w9, [x28, #M_HURTWHO]
    ldr x9, [x28, #M_NOW]
    str x9, [x28, #M_HURTAT]
    add x0, x28, #M_HURTNAME
    add x1, x27, #E_NAME
    mov x2, #NAMECAP
    bl _memcpy
7:  fcmp s8, #0.0
    b.eq 9f
    ldr x9, [x28, #M_NOW]
    str x9, [x28, #M_LAST]
    ldr w9, [x28, #M_INCOMBAT]
    orr w9, w9, w26
    str w9, [x28, #M_INCOMBAT]
    mov x0, x23
    mov x1, x24
    bl Lwhere
    str w0, [x27, #E_LOC]
    ; getMostSignificantFall, kept up to date
    tst w19, #(TF_FALL | TF_FAKE)
    b.eq 8f
    tbz w19, #1, 71f
    LITF s9, 0x7f7fffff
71: fcmp s9, #0.0
    b.le 8f
    ldr w9, [x28, #M_HASFALL]
    cbz w9, 72f
    ldr s0, [x28, #M_BEST]
    fcmp s9, s0
    b.le 8f
72: str s9, [x28, #M_BEST]
    mov w9, #1
    str w9, [x28, #M_HASFALL]
    ldr w9, [x28, #M_N]
    cmp w9, #0
    add x9, x28, #M_LASTHIT
    csel x1, x27, x9, eq            ; the hit before it, or itself when it is the first
    add x0, x28, #M_FALL
    mov x2, #E_SIZE
    bl _memcpy
8:  ldr w9, [x27, #E_LOC]
    cbz w9, 82f
    ldr w9, [x28, #M_HASALT]
    cbz w9, 81f
    ldr s0, [x28, #M_ALT + E_DMG]
    fcmp s8, s0
    b.le 82f
81: mov w9, #1
    str w9, [x28, #M_HASALT]
    add x0, x28, #M_ALT
    mov x1, x27
    mov x2, #E_SIZE
    bl _memcpy
82: mov w9, #1
    str w9, [x28, #M_N]
    add x0, x28, #M_LASTHIT
    mov x1, x27
    mov x2, #E_SIZE
    bl _memcpy
9:  LEAVE

; Lrecheck(x28 dm): recheckStatus, forgets a fight that is over: 300 ticks after the last hit, or 100 when no living
; thing took part. Leaf.
Lrecheck:
    ldr w9, [x28, #M_N]
    cbz w9, 1f
    ldr w9, [x28, #M_INCOMBAT]
    mov w10, #100
    mov w11, #300
    cmp w9, #0
    csel w10, w10, w11, eq
    ldp x11, x12, [x28, #M_NOW]
    sub x11, x11, x12
    cmp x11, x10
    b.le 1f
; Lforget(x28 dm): the fight is over
Lforget:
    stp wzr, wzr, [x28, #M_INCOMBAT]
    stp wzr, wzr, [x28, #M_HASFALL]
1:  ret

; Lwhere(x0 PL*, x1 LVL*) -> w0 FL_*: FallLocation.getCurrentFallLocation
Lwhere:
    cbz x0, 8f
    ldr w9, [x28, #M_CLIMB]
    cbz w9, 1f
    cbz x1, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x1
    ldp w1, w2, [x28, #M_CX]
    ldr w3, [x28, #M_CX + 8]
    bl _lvl_get
    bl Lblockbits
    and w0, w0, #7
    ldp x29, x30, [sp], #16
    ret
1:  ldr w9, [x0, #PL_FLAGS]
    mov w0, #FL_WATER
    tst w9, #PF_INWATER
    csel w0, w0, wzr, ne
    ret
8:  ldr w9, [x28, #M_WET]           ; a mob's place is only ever the water
    mov w0, #FL_WATER
    cmp w9, #0
    csel w0, w0, wzr, ne
    ret

; ---------------------------------------------------------------- the player's pets: combat.rs tell_owner_pet_died

FN _dm_mob_hit
    ldr w9, [x0, #EN_TYPE]
    ADR x10, dm_petids
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    b.ne 1f
    ldr w9, [x0, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED)
    and w9, w9, w10
    cmp w9, w10
    b.ne 1f
    add x9, x0, #P_OWNER
    ldp x9, x10, [x9]
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 2f
1:  ret
2:  ENTER DP_SIZE
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    mov x21, x2
    ; its record, or the one that was not needed for the longest time
    ldp x9, x10, [x19, #EN_UUID]
    ADR x22, dm_pets
    mov x23, x22
    mov w11, #PETS
3:  ldp x12, x13, [x22, #PT_UUID]
    cmp x12, x9
    ccmp x13, x10, #0, eq
    b.eq 5f
    ldr x12, [x22, #PT_USED]
    ldr x13, [x23, #PT_USED]
    cmp x12, x13
    csel x23, x22, x23, lt
    add x22, x22, #PT_SIZE
    subs w11, w11, #1
    b.ne 3b
    mov x22, x23
    mov x0, x22
    mov w1, #0
    mov x2, #PT_SIZE
    bl _memset
    ldp x9, x10, [x19, #EN_UUID]
    stp x9, x10, [x22, #PT_UUID]
5:  add x28, x22, #PT_M
    ADR x9, dm_clock
    ldr x9, [x9]
    str x9, [x22, #PT_USED]
    str x9, [x28, #M_NOW]
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_INWATER
    str w9, [x28, #M_WET]
    mov w0, w20
    fmov s0, s8
    mov x1, x21
    mov x2, #0
    ADR x3, _sv_inv
    mov x4, #0
    mov x5, #0
    ldr d1, [x19, #EN_FALL]
    mov x6, x28
    bl Lhit
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.hi 9f
    ; dead
    ADR x9, _dm_say_fn
    ldr x24, [x9]
    cbz x24, 8f
    ADR x0, _sb_me
    mov x1, x0
    bl _sb_name
    mov x25, x0
    mov x0, x19
    bl _name_get                    ; its own name with its style
    cbz x0, 6f
    ldr x26, [x0, #CT_TEXT]
    ldrb w9, [x26]
    cbnz w9, 7f
6:  ADR x26, dm_petname
    mov x0, x19
    mov x1, x26
    bl Lentname
7:  mov x0, sp
    mov x1, x26
    mov x2, x28
    mov x3, x25
    bl Lparts
    mov x0, sp
    ADR x1, dm_petline
    mov x2, #1024
    bl Lline
    ADR x0, dm_petline
    blr x24
8:  stp xzr, xzr, [x22, #PT_UUID]
    str xzr, [x22, #PT_USED]
9:  LEAVE

; ---------------------------------------------------------------- names

; Lcopy(x0 char out[NAMECAP], x1 cstr): cut between two characters
Lcopy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x2, #NAMECAP
    bl _strlcpy
    ldr x9, [sp, #16]
    cmp x0, #NAMECAP
    b.lo 2f
    add x10, x9, #NAMECAP - 1
1:  ldrb w11, [x10, #-1]!
    strb wzr, [x10]
    and w11, w11, #0xc0
    cmp w11, #0x80
    b.eq 1b
2:  ldp x29, x30, [sp], #32
    ret

; Lentname(x0 EN*, x1 char out[NAMECAP]): Entity.getPlainTextName: its custom name or the name of its type
Lentname:
    mov x2, #NAMECAP
    b _name_display

; Litem(x0 const SK*, x1 char out[NAMECAP]) -> w0 1 when the stack has a custom name: ItemStack.getDisplayName: that name
; in italics and in brackets, in the color of the item's rarity
Litem:
    ENTER NV_SIZE + NW_SIZE
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr w9, [x0, #SK_ITEM]
    cbz w9, 9f
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    mov w22, w0
    mov x23, #2                     ; what stands before the first element: the length of a string
    cmp w0, #8
    b.eq 1f
    mov x23, #5                     ; type and length of a list
    cmp w0, #9
    b.eq 1f
    mov x23, #0
    cmp w0, #10
    b.ne 9f
1:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    mov w24, #0
    cbz x0, 2f
    ldrb w24, [x0, #IT_RARITY]
    mov x0, x19
    bl _item_enchanted
    cbz w0, 2f
    cmp w24, #2                     ; common and uncommon become rare, rare becomes epic
    mov w9, #2
    mov w10, #3
    csel w24, w9, w10, lo
2:  add x21, sp, #NV_SIZE
    mov x0, x21
    bl _nbtw_init
    mov x0, x21
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x21
    CSTR x1, "translate"
    CSTR x2, "chat.square_brackets"
    bl _nbtw_string
    ADR x9, Lrarities
    and w10, w24, #3
    ldr x2, [x9, w10, uxtw #3]
    mov x0, x21
    CSTR x1, "color"
    bl _nbtw_string
    mov x0, x21
    CSTR x1, "with"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    mov x0, x21
    CSTR x1, "text"
    CSTR x2, ""
    bl _nbtw_string
    mov x0, x21
    CSTR x1, "italic"
    mov x2, #1
    bl _nbtw_byte
    mov x0, x21
    CSTR x1, "extra"
    mov w2, w22
    mov w3, #1
    bl _nbtw_list
    ldp x1, x2, [sp, #NV_PTR]
    sub x1, x1, x23
    sub x2, x2, x1
    mov x0, x21
    bl _nbtw_raw
    mov x0, x21
    bl _nbtw_end
    mov x0, x21
    bl _nbtw_end
    ldp x0, x1, [x21, #NW_BUF]      ; as in a packet: the type, then what follows the empty name
    add x0, x0, #2
    sub x1, x1, #2
    mov w9, #10
    strb w9, [x0]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x24, x0
    mov x0, x20
    ldr x1, [x24, #CT_TEXT]
    bl Lcopy
    mov x0, x24
    bl _sb_comp_free
    mov x0, x21
    bl _nbtw_free
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
.section __TEXT,__cstring,cstring_literals
Lr0: .asciz "white"
Lr1: .asciz "yellow"
Lr2: .asciz "aqua"
Lr3: .asciz "light_purple"
.section __DATA,__const
.p2align 3
Lrarities: .quad Lr0, Lr1, Lr2, Lr3
.text
.p2align 2

; Lbrackets(x0 char out[NAMECAP], x1 cstr *arg): ComponentUtils.wrapInSquareBrackets
Lbrackets:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    CSTR x0, "chat.square_brackets"
    bl _gui_trd
    mov x2, x0
    ldp x0, x3, [sp, #16]
    mov x1, #NAMECAP
    mov w4, #1
    bl Lformat
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the message

; _dm_known() -> w0 1 when a hit of this life is on record. 0 at a death: the player was saved dead, and the death
; screen has no line then (player_spawn.rs: "a saved death"). Leaf.
FN _dm_known
    ADR x9, dm
    ldr w0, [x9, #M_N]
    ret

; _dm_parts(DP *out, cstr player): getDeathMessage. The fight ends with it.
FN _dm_parts
    ADR x2, dm
    mov x3, x1
; Lparts(x0 DP*, x1 cstr who died, x2 M* the fight, x3 cstr the player)
Lparts:
    ENTER 32
    mov x28, x2
    mov x19, x0
    mov x20, x1
    mov x0, x3
    ADR x1, dm_selfname
    bl Lclosed
    ADR x9, dm_self
    str x0, [x9]
    mov x0, x20
    ADR x1, dm_whoname
    bl Lclosed
    mov x1, x0
    CSTR x20, ""
    cmp x1, #0
    csel x20, x1, x20, ne
    str x20, [x19, #DP_ARGS]
    mov w9, #1
    str w9, [x19, #DP_N]
    bl Lrecheck
    ldr w9, [x28, #M_N]
    cbnz w9, 1f
    CSTR x0, "generic"
    str x0, [sp]
    CSTR x2, "death.attack.%s"
    bl Lkey
    b 99f
1:  add x21, x28, #M_LASTHIT        ; the killing hit
    ldr w0, [x21, #E_TYPE]
    bl Ltypeflags
    mov w22, w0
    mov x0, x21
    bl Lkiller
    mov x23, x0                     ; the killer's name or 0
    tbz w22, #3, 5f                 ; TF_VARIANTS
    ; which hit made the player fall
    ldr w9, [x28, #M_HASFALL]
    cbz w9, 2f
    ldr s0, [x28, #M_BEST]
    fmov s1, #5.0
    add x24, x28, #M_FALL
    fcmp s0, s1
    b.gt 3f
2:  ldr w9, [x28, #M_HASALT]
    cbz w9, 5f
    ldr s0, [x28, #M_ALT + E_DMG]
    fmov s1, #5.0
    add x24, x28, #M_ALT
    fcmp s0, s1
    b.le 5f
3:  ldr w0, [x24, #E_TYPE]
    bl Ltypeflags
    tst w0, #(TF_FALL | TF_FAKE)
    b.eq 4f
    ; a fall before the fall: only the place matters
    ldr w9, [x24, #E_LOC]
    ADR x10, Lplaces
    ldr x9, [x10, w9, uxtw #3]
    str x9, [sp]
    CSTR x2, "death.fell.accident.%s"
    bl Lkey
    b 99f
4:  mov x0, x24
    bl Lkiller
    mov x25, x0
    cbz x25, 42f
    cbz x23, 41f
    mov x1, x23
    bl _strcmp
    cbz w0, 42f                     ; the same name: the killer finished it
41: CSTR x2, "death.fell.assist"
    bl Lkey
    mov x0, x24
    mov x1, x25
    bl Lwith
    b 99f
42: cbz x23, 43f
    CSTR x2, "death.fell.finish"
    bl Lkey
    mov x0, x21
    mov x1, x23
    bl Lwith
    b 99f
43: CSTR x2, "death.fell.killer"
    bl Lkey
    b 99f

5:  ldr w0, [x21, #E_TYPE]
    bl _vit_cause
    mov x26, x0
    str x26, [sp]
    tbz w22, #4, 6f                 ; TF_DESIGN
    CSTR x2, "death.attack.%s.link"
    bl Lkey
    mov x0, x19
    bl _gui_trd
    str x0, [sp, #16]
    ADR x0, dm_link
    add x1, sp, #16
    bl Lbrackets
    CSTR x2, "death.attack.%s.message"
    bl Lkey
    ADR x9, dm_link
    b 8f
6:  CSTR x2, "death.attack.%s"
    bl Lkey
    cbz x23, 7f
    mov x0, x21
    mov x1, x23
    bl Lwith
    b 99f
7:  ldr w9, [x21, #E_WHO]
    cmp w9, #W_DIRECT
    add x9, x21, #E_NAME
    b.eq 8f
    ; getKillCredit: whoever hurt the player in the last 5 seconds
    ldr w9, [x28, #M_HURTWHO]
    cbz w9, 99f
    ldr x10, [x28, #M_NOW]
    ldr x11, [x28, #M_HURTAT]
    sub x10, x10, x11
    cmp x10, #100
    b.gt 99f
    cmp w9, #W_SELF
    add x9, x28, #M_HURTNAME
    ADR x10, dm_self
    ldr x10, [x10]
    csel x23, x10, x9, eq
    CSTR x2, "death.attack.%s.player"
    bl Lkey
    mov x9, x23
8:  str x9, [x19, #DP_ARGS + 8]
    mov w9, #2
    str w9, [x19, #DP_N]
99: bl Lforget
    LEAVE

; Lclosed(x0 cstr or 0, x1 char out[STYLED]) -> x0: a name whose style ends with it: only the argument has the team's
; color, not the words after it. One without codes, or that ends with a reset, comes back as it is
Lclosed:
    cbz x0, 9f
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "\302\247"
    bl _strstr
    cbz x0, 1f
    mov x0, x19
    bl _strlen
    cmp x0, #3
    b.lo 1f
    add x0, x0, x19
    sub x0, x0, #3
    CSTR x1, "\302\247r"
    bl _strcmp
    cbz w0, 1f
    mov x0, x20
    mov x1, x19
    mov x2, #STYLED - 3
    bl _strlcpy
    mov x0, x20
    CSTR x1, "\302\247r"
    mov x2, #STYLED
    bl _strlcat
    mov x19, x20
1:  mov x0, x19
    LEAVE
9:  ret

; Lkey(x2 format; the caller's [sp] its argument): writes DP_KEY of x19
Lkey:
    mov x0, x19
    mov x1, #128
    b _snprintf

; Ltypeflags(w0 damage type) -> w0 TF_*. Leaf.
Ltypeflags:
    ADR x9, dm_types
    cmp w0, #NTYPES
    b.hs 1f
    ldrb w0, [x9, w0, uxtw]
    ret
1:  mov w0, #0
    ret

; Lkiller(x0 E*) -> x0 the name of who caused it, or 0. Leaf.
Lkiller:
    ldr w9, [x0, #E_WHO]
    add x10, x0, #E_NAME
    ADR x11, dm_self
    ldr x11, [x11]
    cmp w9, #W_SELF
    csel x10, x11, x10, eq
    cmp w9, #W_NONE
    ccmp w9, #W_DIRECT, #4, ne
    csel x0, xzr, x10, eq
    ret

; Lwith(x0 E*, x1 cstr attacker): death_message_args: the attacker, and with a named item ".item" and that
Lwith:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [x19, #DP_ARGS + 8]
    mov w9, #2
    str w9, [x19, #DP_N]
    ldr w9, [x0, #E_HASITEM]
    cbz w9, 1f
    add x9, x0, #E_ITEM
    str x9, [sp, #16]
    ADR x1, dm_own
    b 2f
1:  ldr w9, [x0, #E_WHO]
    cmp w9, #W_ENTITY
    b.ne 9f
    ldr w0, [x0, #E_ID]             ; a mob: what it holds now, if it is still there
    bl _ent_by_id
    cbz x0, 9f
    ldr s0, [x0, #EN_MAXHP]         ; other entities use the field for something else
    fcmp s0, #0.0
    b.le 9f
    add x0, x0, #EN_EQUIP
    str x0, [sp, #24]
    ADR x1, dm_item
    str x1, [sp, #16]
    bl Litem
    cbz w0, 9f
    ldr x1, [sp, #24]
2:  ADR x0, dm_shown
    bl _item_copy
    ldr x9, [sp, #16]
    str x9, [x19, #DP_ARGS + 16]
    mov w9, #3
    str w9, [x19, #DP_N]
    mov x0, x19
    CSTR x1, ".item"
    mov x2, #128
    bl _strlcat
9:  ldp x29, x30, [sp], #32
    ret

; _dm_message(char *out, x1 cap, cstr player) -> x0 length: why the player died, in their language
FN _dm_message
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, dm_last
    mov x0, x21
    mov x1, x2
    bl _dm_parts
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl Lline
    LEAVE

; _dm_tag(NW *out): {translate, with: [{text}, ...]}. As in combat.rs and stack_display_name: the bug of the "intentional
; game design" can be opened, a named item shows its tooltip, names have nothing.
FN _dm_tag
    ENTER
    mov x19, x0
    ADR x20, dm_last
    mov w9, #10                     ; as in a packet: no name
    str w9, [sp, #-16]!
    mov x1, sp
    mov x2, #1
    bl _nbtw_raw
    add sp, sp, #16
    mov x0, x19
    CSTR x1, "translate"
    mov x2, x20
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "with"
    mov w2, #10
    ldr w3, [x20, #DP_N]
    bl _nbtw_list
    mov w21, #0
1:  ldr w9, [x20, #DP_N]
    cmp w21, w9
    b.hs 9f
    add x9, x20, #DP_ARGS
    ldr x22, [x9, w21, uxtw #3]
    mov x0, x19
    CSTR x1, "text"
    mov x2, x22
    bl _nbtw_string
    ADR x9, dm_link
    cmp x22, x9
    b.ne 2f
    mov x0, x19
    CSTR x1, "hover_event"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "action"
    CSTR x2, "show_text"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "value"
    CSTR x2, "MCPE-28723"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "click_event"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "action"
    CSTR x2, "open_url"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "url"
    CSTR x2, "https://bugs.mojang.com/browse/MCPE-28723"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
2:  cmp w21, #2                     ; only an item is third
    b.ne 3f
    ADR x2, dm_shown
    ldp w9, w10, [x2]
    cbz w9, 3f
    cmp w10, #0
    b.le 3f
    mov x0, x19
    CSTR x1, "hover_event"
    bl _item_nbt_write
    ldr x9, [x19, #NW_LEN]          ; one more in that compound
    sub x9, x9, #1
    str x9, [x19, #NW_LEN]
    mov x0, x19
    CSTR x1, "action"
    CSTR x2, "show_item"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
3:  mov x0, x19
    bl _nbtw_end
    add w21, w21, #1
    b 1b
9:  mov x0, x19
    bl _nbtw_end
    LEAVE

; _dm_say(cstr line, w1 flags of _ui_chat) -> w0 1: it is in the chat, with what its parts say when pointed at or clicked
.comm _ui_link, 8, 3                ; screens.s
.set LQ_SAY, 2
.set PP_N, 0                        ; chatlink.s
.set PP_LIST, 8
.set PE_TAG, 0
.set PE_LEN, 8
.set PE_START, 12
.set PE_END, 16
.set PP_SIZE, 8 + 4*24
FN _dm_say
    ENTER (NW_SIZE + PP_SIZE + 15) & ~15
    mov x19, x0
    mov w20, w1
    ADR x9, _ui_link
    ldr x21, [x9]
    cbz x21, 9f
    bl _strlen
    mov x22, x0
    cbz x22, 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    bl _dm_tag
    ldp x9, x10, [sp]
    mov w11, #1
    str w11, [sp, #NW_SIZE + PP_N]
    str x9, [sp, #NW_SIZE + PP_LIST + PE_TAG]
    str w10, [sp, #NW_SIZE + PP_LIST + PE_LEN]
    str wzr, [sp, #NW_SIZE + PP_LIST + PE_START]
    str w22, [sp, #NW_SIZE + PP_LIST + PE_END]
    mov w0, #LQ_SAY
    mov x1, x19
    mov w2, w20
    add x3, sp, #NW_SIZE
    blr x21
    mov x0, sp
    bl _nbtw_free
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lline(x0 DP*, x1 out, x2 cap) -> x0 length: the parts in the player's language
Lline:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    bl _gui_trd
    mov x2, x0
    ldp x3, x0, [sp, #16]
    ldr x1, [sp, #32]
    ldr w4, [x3, #DP_N]
    add x3, x3, #DP_ARGS
    bl Lformat
    ldp x29, x30, [sp], #48
    ret

; Lformat(x0 out, x1 cap, x2 cstr template, x3 cstr args[], w4 n) -> x0 length. TranslatableContents: %s, %1$s, %%.
; A template that asks for an argument that is not there, or for anything else, is shown as written. (_gui_fmt leaves
; such places empty.) Leaf.
Lformat:
    mov x5, #0                      ; first pass: only look
1:  mov x6, x2
    mov w7, #0                      ; next argument
    mov x8, x0
    add x9, x0, x1
    sub x9, x9, #1                  ; room for the NUL
2:  ldrb w10, [x6], #1
    cbz w10, 7f
    cmp w10, #'%'
    b.eq 4f
3:  cbz x5, 2b
    cmp x8, x9
    b.hs 8f
    strb w10, [x8], #1
    b 2b
4:  ldrb w11, [x6]
    cmp w5, #2
    b.eq 3b                         ; as written
    cmp w11, #'%'
    b.ne 42f
    add x6, x6, #1
    b 3b
42: cmp w11, #'s'
    b.ne 43f
    mov w12, w7
    add w7, w7, #1
    add x6, x6, #1
    b 5f
43: sub w12, w11, #'1'
    cmp w12, #9
    b.hs 6f
    ldrb w11, [x6, #1]
    cmp w11, #'$'
    b.ne 6f
    ldrb w11, [x6, #2]
    cmp w11, #'s'
    b.ne 6f
    add x6, x6, #3
5:  cmp w12, w4
    b.hs 6f
    cbz x5, 2b
    ldr x13, [x3, w12, uxtw #3]
51: ldrb w11, [x13], #1
    cbz w11, 2b
    cmp x8, x9
    b.hs 8f
    strb w11, [x8], #1
    b 51b
6:  mov x5, #2                      ; not a template: written as it is
    b 1b
7:  cbnz x5, 9f
    mov x5, #1
    b 1b
8:  ; full: no half character at the end
    cmp x8, x0
    b.eq 9f
    ldrb w10, [x8, #-1]!
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.eq 8b
9:  strb wzr, [x8]
    sub x0, x8, x0
    ret
