; What animal_land_skelhorse.s keeps in a skeleton horse and skeltrap.s reads too. Needs animal_land.s's LAND_DEFS_ONLY part.
.set LX_TRAPT, LX_OWN           ; i32 SkeletonTrapTime
.set LX_TEMPER, LX_OWN+4        ; i32 Temper
.set LX_EAT, LX_OWN+8           ; u8 ticks it has eaten
.set LX_STAND, LX_OWN+9         ; u8 ticks it still rears
.set LX_SHIELD, LX_OWN+10       ; u16 its EN_AGE from which it can be hurt again (invulnerable_time)
.set LX_JUMP, LX_OWN+12         ; f64 jump strength drawn when it spawned, 0 = whatever the file has
.set LXB_TRAP, LXB_USER         ; SkeletonTrap
.set LXB_EATING, LXB_USER*2     ; EatingHaystack
.set LXB_BRED, LXB_USER*4       ; Bred
.set LXB_TAIL, 12               ; bit number: 4 bits, ticks its tail swishes
.ifndef LSF_NOAGEUP
.set LSF_NOAGEUP, 64            ; canAgeUp is false: a young one stays young (animal_land.s looks at it)
.endif
