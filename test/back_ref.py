"""The title's panorama and the blur behind menus, worked out again from the game's own pictures and compared with
what the renderer drew (test/t_back.s, build/t_back/*.bmp).
    uv run --no-project --with pillow --with numpy python3 test/back_ref.py
CubeMap: 85 degrees, rotationX(pi), rotateX(10), rotateY(yaw); box_blur.fsh three times each way."""
import json, os, pathlib, sys
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
MC = pathlib.Path(os.environ.get('MCASM_MINECRAFT_DIR') or pathlib.Path.home() / 'Library/Application Support/minecraft')
index = MC / 'assets/indexes/36.json'
if not index.exists():
    print('SKIP: no Minecraft install'); sys.exit()
objects = json.loads(index.read_text())['objects']


def face(n):
    h = objects[f'minecraft/textures/gui/title/background/panorama_{n}.png']['hash']
    return np.asarray(Image.open(MC / 'assets/objects' / h[:2] / h).convert('RGB'), np.float64)[::-1]


def shot(n): return np.asarray(Image.open(ROOT / f'build/t_back/{n}.bmp').convert('RGB'), np.float64)
def turn(axis, a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]] if axis == 'x' else [[c, 0, s], [0, 1, 0], [-s, 0, c]])


sharp = shot('sharp'); H, W, _ = sharp.shape
def panorama(yaw, pitch):
    view = turn('x', np.pi) @ turn('x', pitch) @ turn('y', yaw)
    x, y = np.meshgrid((np.arange(W) + .5) / W * 2 - 1, 1 - (np.arange(H) + .5) / H * 2)
    t = np.tan(np.radians(42.5))
    d = np.stack([x * t * W / H, y * t, -np.ones_like(x)], -1) @ view          # the inverse of a turn is its transpose
    a = np.abs(d); big = a.argmax(-1); neg = np.take_along_axis(d, big[..., None], -1)[..., 0] < 0
    k = big * 2 + neg
    # the cube's own axes on each face: the table of every graphics API
    sx, sy, sz = d[..., 0], d[..., 1], d[..., 2]
    u = np.select([k == i for i in range(6)], [-sz, sz, sx, sx, sx, -sx]); v = np.select([k == i for i in range(6)], [-sy, -sy, sz, -sz, -sy, -sy])
    m = a.max(-1)
    faces = np.stack([face(n) for n in (1, 3, 5, 4, 0, 2)]); N = faces.shape[1]
    u = (u / m + 1) / 2 * N - .5; v = (v / m + 1) / 2 * N - .5
    u0, v0 = np.floor(u).astype(int), np.floor(v).astype(int); fu, fv = (u - u0)[..., None], (v - v0)[..., None]
    at = lambda i, j: faces[k, np.clip(j, 0, N - 1), np.clip(i, 0, N - 1)]
    ref = (at(u0, v0) * (1 - fu) + at(u0 + 1, v0) * fu) * (1 - fv) + (at(u0, v0 + 1) * (1 - fu) + at(u0 + 1, v0 + 1) * fu) * fv
    inside = (u > 1) & (u < N - 2) & (v > 1) & (v < N - 2)                   # seams are joined by the hardware
    return ref, inside, set(k[inside].tolist())


bad = 0


def check(what, diff, most, mean):
    global bad
    ok = diff.max() <= most and diff.mean() <= mean
    bad += not ok
    print(('ok   ' if ok else 'FAIL ') + '%s: largest difference %.2f, mean %.3f of 255' % (what, diff.max(), diff.mean()))


seen = set()
for name, yaw, pitch in (('sharp', np.radians(-24.0), np.radians(10)), ('far', 3, np.radians(10)), ('other', 1, -1)):
    ref, inside, k = panorama(yaw, pitch); seen |= k
    print(name, 'shows faces', sorted(k))
    check('panorama ' + name, np.abs(ref - shot(name))[inside], 6, .6)
check('faces never seen', np.array([6 - len(seen)]), 0, 0)


def box(p, r):
    for axis in (1, 0) * 3:
        q = np.moveaxis(p, axis, 0); n = len(q); s = np.zeros_like(q)
        for i in range(-r, r + 1):
            s += q[np.clip(np.arange(n) + i, 0, n - 1)]
        p = np.moveaxis(np.round(s / (2 * r + 1)), 0, axis)
    return p


for r in (5, 10):
    check(f'blur {r}', np.abs(box(sharp, r) - shot(f'blur{r}')), 4, .8)
check('no trace of it afterwards', np.abs(shot('again') - sharp), 0, 0)
print('back_ref: %d failures' % bad)
sys.exit(bool(bad))
