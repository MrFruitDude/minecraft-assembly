; The wormhole's shared layouts (whgeo.s, wormhole.s, src/shaders/wormhole.metal), and what it has the mesher draw differently (mesher.s)
.ifndef WORMHOLE_INC
.set WORMHOLE_INC, 1
.set WG_RHO, 0          ; WhGeo: f32 throat radius
.set WG_A, 4            ; f32 half its length
.set WG_M, 8            ; f32 lensing width / 1.42953
.set WG_ROUT, 12        ; f32
.set WG_S, 16           ; f32
.set WG_SIZE, 32
.set WM_VIEWPROJ, 0     ; WhMouth
.set WM_CENTRE, 64      ; f32[3], then how much of the bend is drawn: it comes in within a second
.set WM_GEO, 80         ; rho in blocks, a and M in rho
.set WM_M, 112          ; float4[3]
.set WM_INVVP, 160
.set WM_FAR, 224        ; f32 near and far plane of the cube map over there, 1; the same of the own side, 1 if there is one
.set WM_OWN, 240
.set WM_AT, 256         ; f32[4]: who is within the throat: his n, his l in radii. 0 for one outside
.set WM_LIGHT, 272       ; u64 address of WhLight while there are rays, else 0; which six of it are the own side's and which the far side's
.set WM_HALF, 280
.set WM_ATFAR, 288       ; f32[4]: from where the cube map over there is drawn, in radii from its centre; the same of the own side
.set WM_ATOWN, 304
.set WM_SIZE, 320
.set WL_NOW, 72          ; WhLight: f32 how much light the eye let in when each face was drawn, 3 x 6; and what it lets in now, on his side and over there
.set WL_SIZE, 80
.set WT_ROWS, 161 + 201 ; the table of bends: rows and floats a row
.set WT_FLOATS, 65*(WT_ROWS)
.set WT_PATH, 64         ; texels of a row in the picture of the paths, which has as many rows
; VE: blocks of one level that are drawn as others. _mesh_veil points to two VE*, each may be 0. What it holds does not change while it
; is listed there
.set VE_DIM, 0          ; u32 as CH_DIM
.set VE_N, 4            ; u32
.set VE_STEP, 8         ; u32 1: their plane's normal is x, 0: z. From there a hidden block takes its light
.set VE_SOFT, 12         ; u32 1: whole blocks stand under its lowest row
.set VE_CELLS, 16       ; {i32 x, y, z; u16 the state it must have, u16 the one that is drawn}
.set VE_CELL, 16
.set VE_MAX, 23*24      ; the largest portal with its frame and what that stands on
.set VE_SIZE, VE_CELLS + VE_MAX*VE_CELL
.endif
