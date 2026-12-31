; Game rules another module asks: bit RB_* of the u32 _gc_off is set while that rule is off. All of these are on in a new world
; (gamerules.rs RULES), so 0, which a build without gamecmd.s has, is the usual. gamecmd.s keeps it: on entering a world, with
; every change, and 0 again when the world is left. In a module:
;     .include "rules.inc"
;     RULE_OFF 9, RB_PVP, 1f        ; x9 is spoilt; goes to 1f when the rule is off
.ifndef RULES_INC
.set RULES_INC, 1
.comm _gc_off,4,2
.set RB_FORGIVE, 0              ; forgive_dead_players
.set RB_SHOTS_BREAK, 1          ; projectiles_can_break_blocks
.set RB_PVP, 2                  ; pvp
.set RB_PEARLS_VANISH, 3        ; ender_pearls_vanish_on_death
.set RB_GLOBAL_SOUNDS, 4        ; global_sound_events
.macro RULE_OFF r, bit, to
    adrp x\r, _gc_off@PAGE
    ldr w\r, [x\r, _gc_off@PAGEOFF]
    tbnz w\r, #\bit, \to
.endm
.endif
