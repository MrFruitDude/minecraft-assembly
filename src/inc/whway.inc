; A place within the wormhole and how it is left: whway.s, whcross.s, wormhole.s
.ifndef WHWAY_INC
.set WHWAY_INC, 1
.set WS_L, 0            ; f64 blocks from the middle: a at the end of the side he is on, -a at the other
.set WS_N, 8            ; f64[3] the direction from the centre, in the axes of the side he is on. Length 1
.set WS_F, 32           ; f64[9] rows: from the axes of him who came in to those of the world. His speed and view are in the former
.set WS_SIZE, 112
.set WQ_V, 0            ; f64[3] what he moves by in a whole tick, in his own axes, blocks
.set WQ_RHO, 24         ; f64 the throat's radius, blocks
.set WQ_DE, 32          ; f64 WALK: how much n rises in a whole tick, radians
.set WQ_WALK, 40        ; u32 1: he is on his feet: only his way along the level counts
.set WQ_UP, 48          ; f64[3] what turns his axes besides in a whole tick, radians about this axis
.set WQ_SIZE, 80
.endif
