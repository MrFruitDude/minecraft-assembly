"""What lies over the whole screen, worked out again from the game's own pictures and compared with what the renderer
drew (test/t_over.s, build/t_over/*.bmp).
    uv run --no-project --with pillow --with numpy python3 test/over_ref.py
Blends and quads: horizon-client-render/src/screen_effects.rs, hud_overlays.rs."""
import io, os, pathlib, sys, zipfile
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
MC = pathlib.Path(os.environ.get('MCASM_MINECRAFT_DIR') or pathlib.Path.home() / 'Library/Application Support/minecraft')
jars = [p for p in MC.glob('versions/*/*.jar') if '26.4.1' in p.name]
if not jars or not (ROOT / 'build/t_over/vignette.bmp').exists():
    print('SKIP: no Minecraft install, or t_over has not run'); sys.exit()
jar = zipfile.ZipFile(jars[0])
def tex(n): return np.asarray(Image.open(io.BytesIO(jar.read(f'assets/minecraft/textures/{n}.png'))).convert('RGBA'), np.float64) / 255
def shot(n): return np.asarray(Image.open(ROOT / f'build/t_over/{n}.bmp').convert('RGB'), np.float64)


H, W, _ = shot('vignette').shape
under = np.broadcast_to(np.array([128, 64, 191]) / 255, (H, W, 3))
X, Y = np.meshgrid(np.arange(W) + .5, np.arange(H) + .5)
def look(t, u, v, smooth):
    """The picture at texels u, v; it goes on beyond its edges"""
    n = t.shape[0]
    if not smooth: return t[np.floor(v).astype(int) % n, np.floor(u).astype(int) % n]
    u, v = u - .5, v - .5
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, g = (u - i)[..., None], (v - j)[..., None]
    at = lambda b, a: t[b % n, a % n]
    return (at(j, i) * (1 - f) + at(j, i + 1) * f) * (1 - g) + (at(j + 1, i) * (1 - f) + at(j + 1, i + 1) * f) * g
def mix(c, color):
    c = c * np.array(color)
    return under * (1 - c[..., 3:]) + c[..., :3] * c[..., 3:]


full = lambda t: (X / W * t.shape[1], Y / H * t.shape[0])
k = H / 2 / (.5 * np.tan(np.radians(35)))                   # what -1..1 of the hands' projection covers, in pixels
hu, hv = (X - W / 2) / k, (Y - H / 2) / k                   # there, v down
bad = 0
def check(name, want, limit=1.01, edges=0):
    global bad
    d = np.abs(np.clip(want, 0, 1) * 255 - shot(name)).max(-1)
    off = (d > limit).mean()                                # pixels right on the edge between two texels may go either way
    ok = off <= edges
    bad += not ok
    print('ok  ' if ok else 'FAIL', f'{name}: at most {d.max():.2f} of 255 off, {d.mean():.3f} on average, {off * 100:.2f}% on an edge')


v = tex('misc/vignette')
check('vignette', under * (1 - look(v, *full(v), True)[..., :3]))
check('border', under * (1 - look(v, *full(v), True)[..., :3] * np.array([127, 254, 254]) / 255))
p = tex('misc/pumpkinblur'); check('pumpkin', mix(look(p, *full(p), True), (1, 1, 1, 1)), 1.6)
s = tex('misc/powder_snow_outline'); check('snow', mix(look(s, *full(s), False), (1, 1, 1, 127 / 255)))
t = tex('block/stone'); check('wall', look(t, (1 - hu) * 8, (1 + hv) * 8, False)[..., :3] * 0x19 / 255)
w = tex('misc/underwater')
b = 1.0                                                     # full light at the eyes
check('water', mix(look(w, (-30 / 64 + 2 - 2 * hu) * 16, (20 / 64 + 2 + 2 * hv) * 16, False), (b, b, b, 26 / 255)))
n = tex('misc/nausea'); f = .5 * .75; z = 2 - f
nu, nv = ((X - W / 2) / W / z + .5) * n.shape[1], ((Y - H / 2) / H / z + .5) * n.shape[0]
c = np.array([int(.2 * f * 255), int(.4 * f * 255), int(.2 * f * 255)]) / 255
check('nausea', under + look(n, nu, nv, True)[..., :3] * c)
q = tex('block/nether_portal')[:16]; a = int((.5 ** 4 * .8 + .2) * 255) / 255
check('portal', mix(look(q, X / W * 16, Y / H * 16, False), (1, 1, 1, a)))
g = tex('misc/spyglass_scope')
for name, ticks in (('scope', 1), ('scoped', 11)):
    e = .5
    for _ in range(ticks): e += .5 * (1.125 - e)
    gw, gh = W // 2, H // 2; side = int(gh * e); x0, y0 = int((gw - side) / 2) * 2, int((gh - side) / 2) * 2
    u, v = (X - x0) / (side * 2) * 256, (Y - y0) / (side * 2) * 256
    inside = (u >= 0) & (u < 256) & (v >= 0) & (v < 256)
    want = np.where(inside[..., None], mix(look(g, u, v, False), (1, 1, 1, 1)), 0)
    check(name, want, edges=.004)
print('over_ref:', bad, 'failures'); sys.exit(bad > 0)
