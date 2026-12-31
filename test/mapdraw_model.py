"""The biome picture of treasure maps (MapItem.renderBiomePreviewMap), written from reference/horizon's maps/mod.rs on its own.
usage: mapdraw_model.py OUT     writes {u8 wet[128][128], u8 colours[128][128]} for three made-up coasts and for the
map t_mapfind.s asks for: middle 1088, -2112, four blocks a pixel, water where (x >> 5 ^ z >> 6) is odd"""
import math, random, struct, sys
SCALE = 65536 / (2 * math.pi)
def f32(v): return struct.unpack('f', struct.pack('f', v))[0]
def sin(a):                                     # a >= 0; the four cardinal entries are exact
    i = int(a * SCALE + .5) & 65535
    return {0: 0., 16384: 1., 32768: 0., 49152: -1.}.get(i, f32(math.sin(i / SCALE)))
def tdiv(a, b): return int(a / b)               # small numbers: exact
def draw(wet):
    px = bytearray(16384)
    for x in range(1, 127):
        for z in range(1, 127):
            n = sum(wet[(z + b) * 128 + x + a] for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b)
            colour, bright = 0, 3
            if wet[z * 128 + x]:
                colour = 15
                if n > 7 and z % 2 == 0:
                    k = math.fmod(tdiv(x + int(f32(sin(float(z)) * 7.0)), 8), 5)
                    bright = {0: 0, 4: 0, 1: 1, 3: 1, 2: 2}.get(k, 3)
                elif n > 7: colour = 0
                elif n > 5: bright = 1
                elif n > 1: bright = 0
            elif n > 0:
                colour, bright = 26, 1 if n > 3 else 3
            if colour: px[z * 128 + x] = colour << 2 | bright
    return px
r = random.Random(9)
out = b''
for kind in range(4):
    if kind == 0: wet = bytes(int((x - 50) ** 2 + (z - 70) ** 2 < 1900) for z in range(128) for x in range(128))
    if kind == 1: wet = bytes(int(r.random() < .5) for _ in range(16384))
    if kind == 2: wet = bytes([1]) * 16384
    if kind == 3: wet = bytes(((272 - 64 + x) * 4 >> 5 ^ (-528 - 64 + z) * 4 >> 6) & 1 for z in range(128) for x in range(128))
    out += wet + draw(wet)
open(sys.argv[1], 'wb').write(out)
