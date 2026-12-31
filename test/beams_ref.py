#!/usr/bin/env python3
# What beams.s must hand to the renderer, a port of its own from Horizon's block_entity_render.rs (gateway_beam,
# beacon_beam) and beacon.rs (beacon_geometry). Writes build/t_beams/ref.bin.
#   uv run --no-project --with numpy python3 test/beams_ref.py
import math, os, random, struct
import numpy as np
f = np.float32
r = random.Random(7)
MAXY = -64 + 384 - 1                    # the test's level

def gateway(age, cool, partial, time):
    if age >= 200 and cool <= 0: return 0, f(0), 0
    if age < 200: p = min(max((f(age) + partial) / f(200), f(0)), f(1))
    else: p = f(1) - min(max((f(cool) - partial) / f(40), f(0)), f(1))
    scale = f(math.sin(float(p * f(math.pi))))
    h = math.floor(float(scale) * (float(MAXY) if age < 200 else 50.0))
    return h, scale, 0xC74EBD if age < 200 else 0x8932B8

def anim(time, partial): return f(time % 40) + partial
def gametime(time, partial): return (f(time % 24000) + partial) / f(24000)

out = []
cases = [(a, 0) for a in (0, 1, 2, 50, 99, 100, 101, 198, 199, 200, 201, 5000)] + [(300, c) for c in (1, 2, 19, 20, 21, 39)]
cases += [(r.randrange(200), 0) for _ in range(100)] + [(r.randrange(200, 9000), r.randrange(40)) for _ in range(100)]
g = b''
for age, cool in cases:
    partial, time = f(r.random()), r.choice((0, 39, 40, 23999, 24000, r.randrange(10**7)))
    h, s, c = gateway(age, cool, partial, time)
    g += struct.pack('<qifqifIff', age, cool, partial, time, max(h, 0), s, c, anim(time, partial), gametime(time, partial))
b = b''
nb = 200
for _ in range(nb):
    n = r.randrange(1, 5)
    cam = [r.uniform(-200, 200), r.uniform(-60, 300), r.uniform(-200, 200)]
    sec = [(r.randrange(1 << 24), r.randrange(1, 60)) for _ in range(n)] + [(0, 0)] * (4 - n)
    d = math.hypot(3 + .5 - cam[0], 9 + .5 - cam[2])
    shown = d < 8 * 16
    scale = max(f(d) / f(96), f(1))
    at = [f(3 - cam[0]), f(70 - cam[1]), f(9 - cam[2])]
    b += struct.pack('<3dII', *cam, n, int(shown)) + b''.join(struct.pack('<Ii', *s) for s in sec)
    lo = 0
    for i in range(4):
        h = 2048 if i == n - 1 else sec[i][1]
        b += struct.pack('<3f3fI3f', *at, 1.0, lo, lo + h, sec[i][0], 7.25, f(0.2) * scale, f(0.25) * scale)
        lo += h
os.makedirs('build/t_beams', exist_ok=True)
open('build/t_beams/ref.bin', 'wb').write(struct.pack('<IIII', len(cases), nb, 0, 0) + g + b)
