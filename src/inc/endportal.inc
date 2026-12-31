; The exit portal of the End and the platform where players arrive (endportal.s). It reads and changes blocks only through
; these calls, so it works on the running level and on chunks that are not in it yet.
.ifndef ENDPORTAL_INC
.set ENDPORTAL_INC, 1
.set EO_CTX, 0      ; first argument of every call below, not looked at
.set EO_GET, 8      ; (ctx, w1 x, w2 y, w3 z) -> w0 state; air where nothing is
.set EO_SET, 16     ; (ctx, w1 x, w2 y, w3 z, w4 state, w5 flags): Level.setBlock with all updates
.set EO_TOP, 24     ; (ctx, w1 x, w2 z) -> w0 MOTION_BLOCKING_NO_LEAVES, first free y. NULL: found with EO_GET, from y 255 down
.set EO_SIZE, 32
.set EOF_DROP, 1    ; of EO_SET: first destroy what stands there, with its drops (destroy_block(.., true)), then set
.endif
