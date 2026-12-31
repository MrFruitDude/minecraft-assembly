; What the rest of the game asks an animal module about, by entity type: spawning, clicks, ages, loot, experience.
; animal_land*.s and animal_water*.s register their types here; alive.s, spawn.s, itemuse.s and blkgame.s ask.
; For a type that passive.s owns an empty entry means "what passive.s does", for every other type "nothing".
;
; Another file gets the constants, and stand-ins for a program without this module, with
;     .set ANIMAL_DEFS_ONLY, 1
;     .include "../animal_land_ops.s"
.include "macros.inc"

.ifndef AO_INC
.set AO_INC, 1
; AO: constant data, one per type or shared
.set AO_NEW, 0          ; fn(EN*): the constructor, for one that is never finalized (bred, young)
.set AO_FINALIZE, 8     ; fn(EN*, LVL*, w2 reason, x3 PG* or 0), as _passive_finalize_g
.set AO_INTERACT, 16    ; fn(EN*, SK *held or 0, LVL*) -> w0 PR_*, as _passive_interact; exchange stack in _passive_give
.set AO_SETAGE, 24      ; fn(EN*, w1 age)
.set AO_XP, 32          ; fn(EN*) -> w0 experience
.set AO_LOOT, 40        ; fn(EN*, LE*, w2): colour, variant, size and flags for the loot tables. w2 = LC_FLAGS of its own
                        ; death, just before its loot; 0 = it is only the attacker of another
.set AO_EGGBABY, 48     ; fn(EN *child, const EN *parent): a spawn egg on its own kind: draws, inheritance, age. 0 = no young
.set AO_AMBIENT, 56     ; fn(EN*): its call, now
.set AO_BUCKET, 64      ; fn(EN*, const SK *bucket): let out of a bucket: its data, and that it came from one
.set AO_FLAGS, 72       ; u64 AOF_*
.set AO_SIZE, 80
.set AOF_BABYLOOT, 1    ; the young leave loot too
.endif

.ifdef ANIMAL_DEFS_ONLY
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
    .globl _animal_ops_of
    .weak_definition _animal_ops_of
_animal_ops_of:
    mov x0, #0
    ret
.text
.p2align 2
.else

.set AO_TYPES, 256
.zerofill __DATA,__bss,ao_table,AO_TYPES*8,3
.text

; _animal_ops_set(w0 entity type, const AO*). A type the pack does not have (-1) is left out. Leaf.
FN _animal_ops_set
    cmp w0, #AO_TYPES
    b.hs 1f
    ADR x9, ao_table
    str x1, [x9, w0, uxtw #3]
1:  ret

; _animal_ops_of(w0 entity type) -> const AO* or 0. Leaf, changes only x0 and x9.
FN _animal_ops_of
    cmp w0, #AO_TYPES
    b.hs 1f
    ADR x9, ao_table
    ldr x0, [x9, w0, uxtw #3]
    ret
1:  mov x0, #0
    ret
.endif
