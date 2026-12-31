; take.inc: LivingEntity.take: what somebody picks up flies to them (entmodel.s), guests hear of it (serveent.s), and it pops
; (ClientPacketListener.handleTakeItemEntity; horizon-client/src/game/entities/pickups.rs, network/remote/apply_packet.rs).
; Through variables, so that no module needs a stand-in for these; 0 without the module that fills them.
;   _take_fn   fn(const EN *taken, w1 the taker's network id, 0 = the player at the screen, const SK *stack or 0,
;              w3 how many of it, 0 = all). While the taken thing is still as it was, or with stack = what it held
;   _take_pop  fn(const EN *taken): the sound of it, at the taken thing
; The macros are calls: x0 to x18, v0 to v7 and v16 to v31 are gone after them. Their arguments are registers from x19 on,
; x0/x1 as in TAKENBY x0, x1 are not allowed; xzr and wzr are.
.ifndef TAKE_INC
.set TAKE_INC, 1
.comm _take_fn, 8, 3
.comm _take_pop, 8, 3
.comm _srv_who, 4, 2                ; serve.s: whose turn it is, 0 = the player at the screen
; TAKEN item, by, stack, count: without the sound
.macro TAKEN item, by, stack=xzr, count=wzr
    ADR x9, _take_fn
    ldr x9, [x9]
    cbz x9, Ltk\@
    mov x0, \item
    mov w1, \by
    mov x2, \stack
    mov w3, \count
    blr x9
Ltk\@:
.endm
.macro TAKEPOP item
    ADR x9, _take_pop
    ldr x9, [x9]
    cbz x9, Ltp\@
    mov x0, \item
    blr x9
Ltp\@:
.endm
; TAKENBY item, mob, count, stack: a mob takes it, with the sound
.macro TAKENBY item, mob, count=wzr, stack=xzr
    TAKEPOP \item
    ldr w1, [\mob, #EN_ID]
    TAKEN \item, w1, \stack, \count
.endm
; TAKENME item, stack: the player whose turn it is, without the sound
.macro TAKENME item, stack=xzr
    ADR x10, _srv_who
    ldr w1, [x10]
    TAKEN \item, w1, \stack
.endm
.endif
