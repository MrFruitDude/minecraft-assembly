# Checks what t_biomecol.s wrote, with a second implementation of Horizon's rules (biome.rs, mesher.rs Tints, game.rs,
# fog.rs): the noise from its definition, the blend by brute force, the camera's weights over all 6x6x6 cells.
import json, struct, sys
from math import floor
blob = open('build/pack/26.4.1.pack', 'rb').read()
SEC = [struct.unpack_from('<2Q', blob, 16 + 16 * i) for i in range(32)]
text = lambda at: blob[SEC[STR][0] + at:].split(b'\0', 1)[0].decode()
STR = next(i for i in range(32) if b'minecraft:stone\0' in blob[SEC[i][0]:SEC[i][0] + SEC[i][1]] and i not in (18, 24, 25))
B, name = [], []
for i in range(SEC[18][1] // 64):
    r = struct.unpack_from('<I2f9I', blob, SEC[18][0] + 64 * i)
    name.append(text(r[0])); B.append(dict(zip(('flags', 'grass', 'foliage', 'water', 'waterfog', 'fog', 'sky', 'grass2', 'dry'), r[3:])))
files = {}
for i in range(SEC[24][1] // 16):
    n, off, ln = struct.unpack_from('<3I', blob, SEC[24][0] + 16 * i)
    if text(n).startswith('worldgen/biome/'): files['minecraft:' + text(n)[15:]] = json.loads(blob[SEC[25][0] + off:][:ln])
for b, n in zip(B, name):
    v = files[n].get('attributes', {}).get('minecraft:visual/water_fog_end_distance')
    b['end'] = v['argument'] if isinstance(v, dict) and v.get('modifier') == 'multiply' else 1.0
OURS = 'ocean beach plains forest birch_forest taiga desert snowy_plains windswept_hills swamp'.split()
kind = [B[name.index('minecraft:' + n)] for n in OURS] + B
assert B[name.index('minecraft:swamp')]['grass'] == 0x6A7039 and B[name.index('minecraft:swamp')]['grass2'] == 0x4C763C

# Java's Random and SimplexNoise
seed = (2345 ^ 0x5DEECE66D) & (1 << 48) - 1
def nxt(bits):
    global seed
    seed = (seed * 0x5DEECE66D + 11) & (1 << 48) - 1; return seed >> 48 - bits
def bound(n):
    if n & n - 1 == 0: return n * nxt(31) >> 31
    while True:
        u = nxt(31); r = u % n
        if u - r + n - 1 < 1 << 31: return r
for _ in range(3): nxt(26), nxt(27)
p = list(range(256))
for i in range(256):
    j = i + bound(256 - i); p[i], p[j] = p[j], p[i]
G = [(1,1),(-1,1),(1,-1),(-1,-1),(1,0),(-1,0),(1,0),(-1,0),(0,1),(0,-1),(0,1),(0,-1)]
F2, G2 = .5 * (3 ** .5 - 1), (3 - 3 ** .5) / 6
def noise(x, y):
    s = (x + y) * F2; i, j = floor(x + s), floor(y + s); t = (i + j) * G2
    x0, y0 = x - (i - t), y - (j - t); a, b = (1, 0) if x0 > y0 else (0, 1)
    v = 0
    for dx, dy, q, w in ((0, 0, x0, y0), (a, b, x0 - a + G2, y0 - b + G2), (1, 1, x0 - 1 + 2 * G2, y0 - 1 + 2 * G2)):
        g = G[p[(i + dx + p[(j + dy) & 255]) & 255] % 12]; c = .5 - q * q - w * w
        if c > 0: v += c ** 4 * (g[0] * q + g[1] * w)
    return 70 * v

d = open('build/t_biomecol/out.bin', 'rb').read(); at = 0
def take(n):
    global at
    at += n; return d[at - n:at]
CX, CZ = -3, 5
K = [0, 1, 4, 6, 4, 1, 0]
f32 = lambda v: struct.unpack('<f', struct.pack('<f', v))[0]
rgb = lambda c: [(c >> s & 255) / 255 for s in (16, 8, 0)]
def biome(x, z):
    c = (x >> 4) - CX + 1 + ((z >> 4) - CZ + 1) * 3 if 0 <= (x >> 4) - CX + 1 < 3 and 0 <= (z >> 4) - CZ + 1 < 3 else None
    return kind[2 if c is None else maps[c][(z & 15) * 16 + (x & 15)]]
def camera(eye, vision):
    q = [c / 4 - .5 for c in eye]; f = [floor(c) for c in q]; r = [a - b for a, b in zip(q, f)]
    w = lambda a, i: K[i + 1] + r[a] * (K[i] - K[i + 1])
    met = {}
    for z in range(6):
        for x in range(6):
            for y in range(6):
                b = biome((f[0] - 2 + x) * 4 + 2, (f[2] - 2 + z) * 4 + 2); e = met.setdefault(id(b), [b, 0]); e[1] += w(2, z) * w(0, x) * w(1, y)
    out = []
    for k in ('sky', 'fog', 'waterfog'):
        c, sofar = None, 0
        for b, v in met.values():
            sofar += v; n = rgb(b[k]); c = n if c is None else [a + (m - a) * v / sofar for a, m in zip(c, n)]
        out.append(c)
    v = 1 if vision >= 600 else min(vision / 100, 1) * .6 + max(vision - 100, 0) / 500 * .39999998
    c = out[2]
    if all(c): out[2] = [a + (a / max(c) - a) * v for a in c]
    return out, 96 * biome(floor(eye[0]), floor(eye[2]))['end'] * max(v, .25)
EYES = [(-41.3, 70.2, 88.9), (-48., 64., 80.), (-33.99, 12.5, 95.5), (-2000.5, 70., 3.)]
worst = 0
def same_camera(eye, vision):
    global worst
    got = struct.unpack('<12f', take(48)); (sky, fog, water), end = camera(eye, vision)
    for g, w in zip(got[:3] + got[4:7] + got[8:11] + (got[11] / 96,), sky + fog + water + [end / 96]): worst = max(worst, abs(g - w))
blocks = low = swamps = 0
vision = 0
for kinds in (1, 2, 10, 75):
    maps = [take(256) for _ in range(9)]
    x0, z0 = CX * 16 - 7, CZ * 16 - 7
    cell = {}
    for z in range(30):
        for x in range(30):
            b = biome(x0 + x, z0 + z); g = b['grass']
            if b['flags'] & 4:
                swamps += 1
                if noise((x0 + x) * .0225, (z0 + z) * .0225) < -.1: g = b['grass2']; low += 1
            cell[x, z] = [g, b['foliage'], b['water'], b['dry']]
    for r in range(8):
        for plane in range(4):
            got = take(1024)
            for i in range(256):
                x, z = 7 + i % 16, 7 + i // 16
                sq = [cell[x + a, z + b][plane] for a in range(-r, r + 1) for b in range(-r, r + 1)]
                want = [sum(c >> s & 255 for c in sq) // len(sq) for s in (16, 8, 0)] + [255]
                assert list(got[4 * i:4 * i + 4]) == want, (kinds, r, plane, i, list(got[4 * i:4 * i + 4]), want)
                blocks += 1
    for eye in EYES: same_camera(eye, vision); vision = min(vision + 50, 600)
    vision = max(vision - 200, 0)
same_camera(EYES[0], 600)
assert at == len(d) and worst < 2e-6, (at, len(d), worst)
print(f'biomecol: {blocks} tints equal, {low} of {swamps} swamp blocks in the second colour, camera within {worst:.1e}; '
      f'water fog ends: {sorted(set(b["end"] for b in B))}')
