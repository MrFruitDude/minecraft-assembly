; Between wormhole.s and whcross.s: the two mouths, here where the player is and there
.ifndef WHCROSS_INC
.set WHCROSS_INC, 1
.set WP_HOME, 0         ; u32 LVL_DIM here
.set WP_DEST, 4         ; and there
.set WP_AXIS, 8         ; u32 RC_AXIS of both portals
.set WP_AXIS2, 12
.set WP_RHO, 16         ; f32 radius of both mouths
.set WP_CENTRE, 32      ; f64[3]
.set WP_FAR, 56         ; f64[3]
.set WP_EXIT, 80        ; i32[3] a block of the portal there
.set WP_VE, 96          ; const VE*: what is hidden there
.set WP_OWN, 104        ; and here
.set WP_FLOOR, 112      ; i32 height of the lowest portal blocks here
.set WP_FLOOR2, 116     ; and there
.set WP_AT, 120         ; i32[3] a block of the portal here
.set WP_SIZE, 144
.endif
