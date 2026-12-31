; maps.inc: filled maps, kept by maps.s. Owner: the workstations agent.
;
; Everything runs on the main thread. A map is found by the number in the stack's `minecraft:map_id`.
;
;   _maps_get(w0 id) -> const MD* or 0   loads data/minecraft/maps/<id>.dat on first use; 0: nobody knows this map.
;                                        The pointer stays valid until the world is left.
;   _maps_rgba(const MD*, u8 *out)       128 * 128 * 4 bytes, R G B A, row by row from the north west corner
;   _maps_palette                        u8[256][4]: R G B A for each colour byte, for those who expand by themselves
;   _maps_sprite(w0 type) -> cstr        "player", "white_banner"...: textures/map/decorations/<it>.png
;   _maps_onframe(w0 type) -> 0 or 1     whether a map in an item frame shows this decoration
;   _maps_name(const DC*, NV *out) -> its NBT type or 0: the text component under a named banner
;   _maps_unframed(w0 id, x1 const i32 pos[3], w2 entity)   a map left its item frame: out of it, broken or removed
;   _maps_crowded(w0 id) -> 1 when it follows more than 256 markers: an item frame does not take it
;
; Colours: one byte a pixel, MapColor id * 4 + shade. Pixel (x, z) is at MD_COLORS + z * 128 + x. Ids 0, 62 and 63 are
; clear (all four bytes 0), every other pixel is opaque.
; A texture is current while MD_REV is what it was at the upload. MD_REV is never 0 and never the same for two maps, so
; (id, MD_REV) or MD_REV alone can be the key of a cache.

.set MD_ID, 0           ; i32
.set MD_REV, 4          ; u32: new whenever a pixel or the lock changes
.set MD_DREV, 8         ; u32: new whenever the decorations change
.set MD_FLAGS, 12       ; u32 MDF_*
.set MD_CX, 16          ; i32: the block in the middle
.set MD_CZ, 20
.set MD_SCALE, 24       ; i32 0..4: a pixel is 1 << scale blocks
.set MD_NDECO, 28       ; i32
.set MD_DECO, 32        ; DC*: in drawing order
.set MD_COLORS, 40      ; u8*: 16384

.set MDF_LOCKED, 1
.set MDF_TRACK, 2       ; shows where players are
.set MDF_UNLIMITED, 4   ; also from far away

; DC: a decoration. Its middle on the map is (DC_X / 2 + 64, DC_Z / 2 + 64) in pixels, turned by DC_ROT * 22.5 degrees.
.set DC_TYPE, 0         ; u8: for _maps_sprite
.set DC_X, 1            ; i8: half pixels
.set DC_Z, 2            ; i8
.set DC_ROT, 3          ; u8 0..15
.set DC_KIND, 4         ; u8: whose it is, maps.s only
.set DC_KEY, 8          ; i32[3], maps.s only
.set DC_NAME, 24        ; NULL, or its name: read it with _maps_name
.set DC_SIZE, 32
