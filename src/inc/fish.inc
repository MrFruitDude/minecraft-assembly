; The hook of a fishing rod: an EN of type minecraft:fishing_bobber. Rules in fishing.s. What others may read or write:
; EN_OWNER is the network id of who fishes; *_xpl_player_id for the local player. EN_POS, EN_PREV, EN_VEL, EN_UUID as always.
.ifndef FISH_INC
.set FISH_INC, 1
.set FH_HOOKED, EN_DATA0+0      ; i32 as entity data 8 on the wire: network id of what hangs on it + 1, 0 nothing
.set FH_BITING, EN_DATA0+4      ; u32 as entity data 9: 1 while a fish bites
; The rest belongs to fishing.s
.set FH_STATE, EN_DATA0+8       ; u32 FS_
.set FH_LEFT, EN_DATA0+12       ; u32 1 = has left who cast it and what they ride (Projectile.leftOwner)
.set FH_DEFL, EN_DATA0+16       ; i32 id + 1 of the breeze that turned it back last, 0 none
.set FH_LIFE, EN_DATA0+20       ; i32 ticks on the ground
.set FH_NIBBLE, EN_DATA0+24     ; i32 ticks the fish still bites
.set FH_LURED, EN_DATA0+28      ; i32 timeUntilLured
.set FH_WAIT, EN_DATA0+32       ; i32 timeUntilHooked
.set FH_ANGLE, EN_DATA0+36      ; f32 where the fish comes from, degrees
.set FH_OUT, EN_EXTRA+0         ; i32 outOfWaterTime
.set FH_OPEN, EN_EXTRA+4        ; u32 1 = open water
.set FH_LUCK, EN_EXTRA+8        ; i32 Luck of the Sea
.set FH_LURE, EN_EXTRA+12       ; i32 ticks Lure takes off the wait
.set FS_FLYING, 0
.set FS_BOBBING, 1
.set FS_HOOKED, 2
.endif
