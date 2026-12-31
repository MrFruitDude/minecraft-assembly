#!/usr/bin/env python3
# Boxes of item frames and paintings, which paintings fit a wall, and the order of the creative inventory: a port of its own
# from Horizon's entities.rs (ItemFrame::bounds, Painting::bounds), game/entities/paintings.rs (place_painting) and
# creative.rs. Sizes and the tag placeable come from the player's own jar.
#   python3 -I test/hanging_ref.py        writes build/t_hanging/ref.bin (names and sizes of the game's data: stays in build/)
import json, os, random, struct, sys, zipfile
sys.dont_write_bytecode = True
ROOT = os.environ.get('ROOT', os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT + '/tools/pack')
import export
jar = zipfile.ZipFile(export.client_jar()); P = 'data/minecraft/painting_variant/'
V = {n[len(P):-5]: json.loads(jar.read(n)) for n in jar.namelist() if n.startswith(P) and n.endswith('.json')}
names = sorted(V); size = [(V[n]['width'], V[n]['height']) for n in names]
def tag(t):
    out = []
    for v in json.loads(jar.read(f'data/minecraft/tags/painting_variant/{t}.json'))['values']:
        v = v if isinstance(v, str) else v['id']
        out += tag(v[1:].split(':')[-1]) if v[0] == '#' else [names.index(v.split(':')[-1])]
    return out
place = list(dict.fromkeys(tag('placeable')))
STEP = [(0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)]        # down up north south west east
LEFT = {3: (1, 0, 0), 4: (0, 0, 1), 2: (-1, 0, 0), 5: (0, 0, -1)}
def centre(pos, f): return [pos[i] + 0.5 - STEP[f][i] * 0.46875 for i in range(3)]
def around(c, f, w, h):
    s = [0.0625 if STEP[f][0] else w, 0.0625 if STEP[f][1] else h, 0.0625 if STEP[f][2] else w]
    return [c[i] - s[i] / 2 for i in range(3)] + [c[i] + s[i] / 2 for i in range(3)]
def frame(pos, f, framed): d = 1.0 if framed else 0.75; return around(centre(pos, f), f, d, d)
def painting(pos, f, w, h):
    c = centre(pos, f); a = 0.5 if w % 2 == 0 else 0; b = 0.5 if h % 2 == 0 else 0
    return around([c[0] + LEFT[f][0] * a, c[1] + b, c[2] + LEFT[f][2] * a], f, w, h)
r = random.Random(26); boxes = []
for f in range(6):
    for m in (0, 1):
        for _ in range(4):
            p = [r.randint(-28, 27), r.randint(-60, 60), r.randint(-28, 27)]; boxes.append((1, f, m, 0, p, frame(p, f, m)))
for f in LEFT:
    for i, (w, h) in enumerate(size):
        p = [r.randint(-20, 19), r.randint(-50, 50), r.randint(-20, 19)]; boxes.append((3, f, 0, i, p, painting(p, f, w, h)))
walls = []                                              # cells of a wall by (left, up) from the clicked one, both ends included
def span(n): lo = -((n - 1) // 2); return lo, lo + n - 1
for k in range(160):
    if k < 100: a, b, c, d = -r.randint(0, 2), r.randint(0, 3), -r.randint(0, 2), r.randint(0, 3)
    else: a, b, c, d = -r.randint(0, 4), r.randint(0, 5), -r.randint(0, 3), r.randint(0, 4)
    fit = [i for i in place if a <= span(size[i][0])[0] and span(size[i][0])[1] <= b and c <= span(size[i][1])[0] and span(size[i][1])[1] <= d]
    top = max((size[i][0] * size[i][1] for i in fit), default=0)
    walls.append((r.choice(list(LEFT)), a, b, c, d, [i for i in fit if size[i][0] * size[i][1] == top]))
key = lambda i: (size[i][0] * size[i][1], size[i][0])
shown = [sorted(place, key=lambda i: (key(i), i)), sorted((i for i in range(len(names)) if i not in place), key=lambda i: (key(i), i))]
out = struct.pack('<8i', len(boxes), len(walls), len(names), len(place), len(shown[0]), len(shown[1]), 0, 0)
for k, f, m, i, p, b in boxes: out += struct.pack('<8i6d', k, f, m, i, *p, 0, *b)
for f, a, b, c, d, n in walls: out += struct.pack('<48i', f, a, b, c, d, len(n), *(n + [-1] * (42 - len(n))))
for l in ([list(s) for s in size], ): out += b''.join(struct.pack('<2i', *s) for s in l)
for l in (place, *shown): out += struct.pack(f'<{len(l)}i', *l)
os.makedirs(ROOT + '/build/t_hanging', exist_ok=True); open(ROOT + '/build/t_hanging/ref.bin', 'wb').write(out)
print(len(names), 'paintings,', len(place), 'placeable,', len(boxes), 'boxes,', len(walls), 'walls,', sum(not w[5] for w in walls), 'of them too small,', len(out), 'bytes')
