.ifndef BEAMS_INC
.set BEAMS_INC, 1
; What beams.s hands to the renderer: Beam and Portal of world.metal
.set BI_AT, 0           ; f32[3] the block's corner, seen from the camera
.set BI_VSCALE, 12      ; f32
.set BI_LOW, 16         ; f32 lower and upper end above the block's corner
.set BI_HIGH, 20
.set BI_COLOR, 24       ; u32 0xRRGGBB, BI_GATE: the gateway's picture
.set BI_TIME, 28        ; f32
.set BI_CORE, 32        ; f32 half widths: the turning core, the glow
.set BI_GLOW, 36
.set BI_SIZE, 40
.set BI_GATE, 0x1000000
.set PI_AT, 0           ; f32[3]
.set PI_TIME, 12        ; f32 GameTime
.set PI_LOW, 16         ; f32, f32
.set PI_FACES, 24       ; u32 1 << Direction
.set PI_LAYERS, 28      ; u32
.set PI_SIZE, 32
; pictures of _gfx_set_beam
.set BT_BEACON, 0
.set BT_GATE, 1
.set BT_SKY, 2
.set BT_PORTAL, 3
.set BT_BORDER, 4        ; the wall of the world border (border.s)
.endif
