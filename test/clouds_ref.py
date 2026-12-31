# Reference for test/t_clouds.s: Horizon's list of cloud faces in Python, written from clouds.rs (names in the comments).
# Two made-up pictures, one of them no power of two. Writes build/t_clouds/ref.bin.
#   uv run --no-project --with numpy python3 test/clouds_ref.py
import math, os, random, struct
import numpy as np
F = np.float32
SNAP, MARGIN = 4, 6                                     # SNAP_CELLS, MARGIN_CELLS

def cells(radius):                                      # CellIter: rings of |x| + |z|, x upwards, -z before z
    r = range(-radius, radius + 1)
    return sorted(((x, z) for x in r for z in r if x * x + z * z <= radius * radius),
                  key=lambda c: (abs(c[0]) + abs(c[1]), c[0], c[1]))

def state(c, w, h):                                     # Input::state
    offset = float(c['time'] % (w * 400)) + float(F(c['partial']))
    x, z = c['x'] + offset * 0.030_000_001, c['z'] + 3.96
    x -= math.floor(x / (w * 12.0)) * (w * 12.0)
    z -= math.floor(z / (h * 12.0)) * (h * 12.0)
    ix, iz = math.floor(x / 12.0), math.floor(z / 12.0)
    cx, cz = ix // SNAP * SNAP, iz // SNAP * SNAP
    bottom = F(float(F(c['height'])) - c['y'])
    top, low, sx, sz = False, False, 0, 0
    if not c['fast']:
        top, low = bool(bottom <= 0), bool(bottom + F(4) >= 0)
        if top and low: sx, sz = ix - cx, iz - cz
    colors = []
    for s in (1.0, .7, .8, .9):
        for v in [F(v) * F(s) for v in c['color'][:3]] + [F(c['color'][3])]:
            colors.append(F(int(min(max(v, F(0)), F(1)) * F(255))) / F(255))
    key = (cx, cz, math.ceil(F(c['range'] * 16) / F(12)) + MARGIN, c['fast'], top, low, sx, sz)
    return key, [F(-(x - cx * 12.0)), bottom, F(-(z - cz * 12.0)), F(0)] + colors

rings = {}
def faces(key, full):                                   # prepare_on, emit_fancy_cell, emit_flat_cell
    cx, cz, radius, fast, top, low, sx, sz = key
    h, w = full.shape
    if radius not in rings: rings[radius] = cells(radius)
    out = []
    for x, z in rings[radius]:
        at = lambda dx, dz: full[(cz + z + dz) % h, (cx + x + dx) % w]
        if not at(0, 0): continue
        if fast: f = [12, 13]
        else:
            rx, rz = x - sx, z - sz
            f = [n for n, on in enumerate((top, low, rz > 0 and not at(0, -1), rz < 0 and not at(0, 1),
                                           rx > 0 and not at(-1, 0), rx < 0 and not at(1, 0))) if on]
            if abs(rx) <= 1 and abs(rz) <= 1: f += range(6, 12)
        out += [(x & 0x3fff) << 18 | (z & 0x3fff) << 4 | n for n in f]      # Quad::packed
    return out

random.seed(7)
def picture(w, h, share):
    a = np.array([[random.choice((10, 11, 255)) if random.random() < share else random.choice((0, 9))
                   for _ in range(w)] for _ in range(h)], np.uint8)
    p = np.zeros((h, w, 4), np.uint8); p[..., 3] = a
    return p
white = (1.0, 1.0, 1.0, .8)
def case(x, y, z, time=0, partial=0.0, fast=0, range=16, height=192.33, color=white):
    return dict(x=x, y=y, z=z, time=time, partial=partial, fast=fast, range=range, height=height, color=color)
def journey():
    c = [case(.5, 100, .5), case(.6, 100, .5, 1, .5), case(30.5, 100, .5), case(60.5, 100, .5),
         case(60.5, 192.33, .5), case(60.5, 194, .5), case(60.5, 194, 12.5), case(48.5, 194, 12.5),
         case(60.5, 196.33, .5), case(60.5, 196.34, .5), case(60.5, 250, .5), case(60.5, 250, .5, fast=1),
         case(60.5, 194, .5, fast=1), case(60.5, 100, .5, fast=1), case(-7.25, 194, -3.97), case(-7.25, 194, -3.96),
         case(-1000.5, 194, -2000.5, -5), case(29999000.3, 193, -29999000.7, 123456789012, .25),
         case(.5, 100, .5, 102399, .9), case(.5, 100, .5, 102400), case(.5, 100, .5, range=2),
         case(.5, 300, .5, height=400.0, color=(1.2, -.1, .5, 1.5)), case(.5, 194, .5, range=128),
         case(.5, 100, .5, range=128), case(.5, 100, .5, range=128, fast=1)]
    for _ in range(40):
        c.append(case(random.uniform(-9e3, 9e3), random.choice((60, 191, 193, 195, 197, 320)), random.uniform(-9e3, 9e3),
                      random.randrange(1 << 40), random.random(), random.randrange(2), random.choice((2, 7, 12, 32)),
                      color=tuple(random.random() for _ in range(4))))
    return c

os.makedirs('build/t_clouds', exist_ok=True)
n = quads = 0
with open('build/t_clouds/ref.bin', 'wb') as f:
    for w, h, share in ((256, 256, .3), (37, 21, .6)):
        p = picture(w, h, share); full = p[..., 3] >= 10          # load_clouds in game.rs
        cs, last = journey(), None
        f.write(struct.pack('<IIII', w, h, len(cs), 0) + p.tobytes() + bytes(-p.nbytes % 16))
        for c in cs:
            key, uniform = state(c, w, h)
            q = faces(key, full)
            f.write(struct.pack('<dddqfIIf4f', c['x'], c['y'], c['z'], c['time'], c['partial'], c['fast'], c['range'],
                                c['height'], *c['color']))
            f.write(struct.pack('<20fIIII', *map(float, uniform), len(q), key != last, 0, 0))
            f.write(np.array(q, np.uint32).tobytes() + bytes(-4 * len(q) % 16))
            last = key; n += 1; quads += len(q)
    f.write(bytes(16))
print(n, 'cases,', quads, 'faces')
