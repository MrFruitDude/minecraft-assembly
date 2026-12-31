; What sky.s works out for a frame (SK, FP_SKY points to it) and from what (SI, its own and the test's).
.ifndef SKY_INC
.set SKY_INC, 1

; SK. The first SK_GPU bytes go to the shader as they are: struct Sky of world.metal
.set SK_COLOR, 0            ; f32[3] sky, f32 layer of the moon's phase in the sky pictures
.set SK_FOGK, 16            ; f32[4] fog of the air: k, o, then of the render distance; how much = max(saturate(d * k + o))
.set SK_SUNRISE, 32         ; f32[4]
.set SK_CLOUD, 48           ; f32[4] as the weather leaves it, before the faces' shades
.set SK_SKYEND, 64          ; f32 where the sky and
.set SK_CLOUDEND, 68        ; f32 the clouds are all fog
.set SK_STARS, 72           ; f32 brightness
.set SK_BODY, 76            ; f32 what the rain leaves of sun and moon
.set SK_SUNVP, 80           ; f32[16] each: view-projection times their turn. Sun
.set SK_MOONVP, 144
.set SK_STARVP, 208
.set SK_FAN, 272            ; f32[17][4] the sunrise: place, share of its alpha
.set SK_LIGHTMAP, 544       ; u8[16][16][4] by sky and block light: red, green, blue, 255
.set SK_FACES, 1568         ; f32[4] shade of faces that look down and up: 0.5 and 1, the Nether 0.9 both; two spare
.set SK_GPU, 1584
; For the encoder and others
.set SK_CLEAR, 1584         ; f32[4] what the frame starts from
.set SK_FOG, 1600           ; f32[4]
.set SK_DRAW, 1616          ; u32 DRAW_*
.set SK_CLOUDY, 1620        ; f32 height of the clouds
.set SK_FACTOR, 1624        ; f32 sky light factor
.set SK_DIST, 1632          ; f32[4] fog of the air: start, end; of the render distance: start, end
.set SK_ANGLES, 1648        ; f32[4] degrees: sun, moon, stars; phase of the moon 0..7
.set SK_LIGHT, 1664         ; f32[4] colour of the sky light
.set SK_AMBIENT, 1680       ; f32[4]
.set SK_TURN, 1696          ; f32[3][16] turns of sun, moon, stars
.set SK_FLASHTURN, 1888      ; f32[16] turn of the End flash
.set SK_SIZE, 1952

.set DRAW_DISC, 1
.set DRAW_FAN, 2
.set DRAW_FAN_BIT, 1
.set DRAW_BODY, 4
.set DRAW_STARS, 8
.set DRAW_DARK, 16
.set DRAW_END, 32
.set DRAW_CLOUDS, 64
.set DRAW_FLASH, 128         ; the End flash: SK_SUNVP and SK_BODY are its own then

.set FOG_AIR, 0
.set FOG_WATER, 1
.set FOG_LAVA, 2
.set FOG_POWDER, 3

; CD: what clouds.s hands to the renderer (FP_CLOUD). The first CD_GPU bytes go to the shader: struct Clouds of world.metal
.set CD_AT, 0               ; f32[4] where the cell 0, 0 of the list is, from the eye
.set CD_COLORS, 16          ; f32[4][4] top, bottom, north and south, west and east
.set CD_GPU, 80
.set CD_QUADS, 80           ; u32* cell x << 18 | (cell z & 0x3fff) << 4 | face
.set CD_NQUADS, 88          ; u32 to draw
.set CD_GEN, 92             ; u32 changes when the list does
.set CD_COUNT, 96           ; u32 in the list
.set CD_SIZE, 112

; SI
.set SI_BIOMESKY, 0         ; f32[4] biomes around the eye
.set SI_BIOMEFOG, 16
.set SI_WATERFOG, 32
.set SI_TIME, 48            ; i64 day time
.set SI_CAMY, 56            ; f64
.set SI_DIM, 64             ; u32
.set SI_DISTANCE, 68        ; i32 render distance in chunks
.set SI_CLOUDRANGE, 72      ; i32 chunks
.set SI_MINY, 76            ; i32
.set SI_RAIN, 80            ; f32 rain, f32 thunder * rain
.set SI_FLASH, 88           ; u32
.set SI_FOGTYPE, 92         ; u32 FOG_*
.set SI_FLAT, 96            ; u32
.set SI_BLIND, 100          ; i32 ticks, -1 for ever, -2 without
.set SI_DARKTICKS, 104      ; i32 as before
.set SI_DARK, 108           ; f32 how far darkness has come, below 0 without
.set SI_BOSS, 112           ; f32
.set SI_BOSSFOG, 116        ; u32
.set SI_SPECTATOR, 120      ; u32
.set SI_FIRE, 124           ; u32 fire resistance
.set SI_NIGHT, 128          ; f32 night vision in the fog
.set SI_VISION, 132         ; f32 water vision
.set SI_WATEREND, 136       ; f32 blocks
.set SI_RAINFOG, 140        ; f32
.set SI_LIGHTNIGHT, 144     ; f32 night vision in the light map
.set SI_FLICKER, 148        ; f32
.set SI_GAMMA, 152          ; f32
.set SI_PULSE, 156          ; f32 what darkness takes from the light map
.set SI_FORWARDX, 160       ; f32
.set SI_NOCLOUDS, 164       ; u32
.set SI_ENDLIGHT, 168       ; f32 what the End flash gives the sky light, 0 outside the End and when the player hides flashes
.set SI_ENDFLASH, 172       ; f32 how bright its picture is
.set SI_ENDX, 176           ; f32 degrees: up and
.set SI_ENDY, 180           ; f32 round
.set SI_CARDINAL, 184     ; u32 the dimension has the Nether's shades of faces (cardinal_light)
.set SI_SIZE, 192

; EF: the End flash, _sky_endflash
.set EF_SEED, 0             ; i64 which 600 ticks
.set EF_KNOWN, 8            ; u32 1: EF_SEED is one
.set EF_OFFSET, 12          ; i32 ticks until it starts
.set EF_DURATION, 16        ; i32
.set EF_OLD, 20             ; f32 intensity a tick ago
.set EF_NOW, 24             ; f32
.set EF_X, 28               ; f32 degrees
.set EF_Y, 32
.set EF_SIZE, 40

; lightning.s: faces of one bolt, 4 layers of 14 pieces with 4 sides
.set BOLT_QUADS, 224
.endif
