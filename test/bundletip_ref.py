"""The pictures of test/t_bundletip.s against the places Horizon works out: horizon-items/src/bundle.rs tooltip_layout, blocks/stations/tooltip.rs layout,
draw_bundle_selected_name. Each sprite of the game's own files must stand there pixel for pixel where nothing lies over it.
    uv run --no-project --with pillow --with numpy python3 -I test/bundletip_ref.py"""
import io, json, os, pathlib, sys, zipfile
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
if 'tree' in ROOT.parts: ROOT = ROOT.parents[2]
MC = pathlib.Path(os.environ.get('MCASM_MINECRAFT_DIR') or pathlib.Path.home() / 'Library/Application Support/minecraft')
jars = [p for p in MC.glob('versions/*/*.jar') if '26.4.1' in p.name and 'rc' not in p.name]
if not jars: print('SKIP: no Minecraft install'); sys.exit()
jar = zipfile.ZipFile(jars[0])
def art(n, w, h):                                   # as large as it is drawn: nine slices, the inner ones repeated
    f = 'assets/minecraft/textures/gui/sprites/container/bundle/%s.png' % n
    a = np.asarray(Image.open(io.BytesIO(jar.read(f))).convert('RGBA')).astype(int)
    m = json.loads(jar.read(f + '.mcmeta'))['gui']['scaling'] if f + '.mcmeta' in jar.namelist() else {'type': 'stretch'}
    if m['type'] != 'nine_slice': assert a.shape[:2] == (h, w), (n, a.shape, m); return a
    b = m['border']; b = b if isinstance(b, dict) else dict.fromkeys(('left', 'top', 'right', 'bottom'), b)
    def run(size, full, lo, hi): return [i if i < lo else full - size + i if i >= size - hi else lo + (i - lo) % (full - lo - hi) for i in range(size)]
    return a[np.ix_(run(h, a.shape[0], b['top'], b['bottom']), run(w, a.shape[1], b['left'], b['right']))]
BACK, HIGH, FRONT = (art(n, 24, 24) for n in ('slot_background', 'slot_highlight_back', 'slot_highlight_front'))
EDGE = art('bundle_progressbar_border', 96, 13); FILL, FULL = (art('bundle_progressbar_' + n, 94, 13) for n in ('fill', 'full'))
W, H = 427, 240
bad = checked = 0


def shot(n):
    a = np.asarray(Image.open(ROOT / f'build/t_bundletip/{n}.bmp').convert('RGB')).astype(int)
    return a[::2, ::2]
def check(name, ok, *more):
    global bad, checked
    checked += 1
    if not ok: bad += 1; print('FAIL', name, *more)
def close(px, art, x, y, where):                    # share of the sprite's solid pixels (chosen by `where`) that are in the picture
    h, w = art.shape[:2]; m = (art[..., 3] == 255) & where[:h, :w]
    return (abs(px[y:y + h, x:x + w] - art[..., :3]).max(-1) <= 3)[m].mean()

def seen(px, art, x, y):                            # how far the cell's rim is from that sprite laid over the box
    a = art[..., 3:] / 255
    return round(float(abs(px[y:y + 24, x:x + 24] - (np.array([22, 7, 22]) * (1 - a) + art[..., :3] * a)).max(-1)[ring].mean()), 1)


ring = (BACK[..., 3] > 0) | (HIGH[..., 3] > 0) | (FRONT[..., 3] > 0); ring[4:20, 4:20] = False      # around the item
ring[20:, 8:] = False                               # its number and its bar
assert ring.sum() > 20
# name, menu slot, stacks inside, percent of the bar in 94ths, full, how many lines above, widest line at least, chosen
CASES = [('three', 10, 3, None, 0, -1), ('full', 11, 1, 94, 0, -1), ('twelve', 12, 12, 17, 0, -1), ('thirteen', 13, 13, None, 3, -1), ('nested', 15, 2, None, 0, -1), ('low', 36, 5, None, 0, -1),
         ('chosen', 10, 3, None, 0, 0), ('chosen_last', 10, 3, None, 0, 2), ('carried', 10, 3, None, 0, 0),
         ('whole', 19, 1, None, 0, -1), ('long_bundle', 20, 1, None, 0, -1)]
WIDE, TITLE = {'thirteen', 'whole', 'long_bundle'}, {'long_bundle': 2}                 # wider than the picture; lines of the name
for name, slot, n, fill, lines, chosen in CASES:
    px = shot(name)
    mx, my = (125 + 8 + slot % 9 * 18 + 8, 37 + 84 + (slot // 9 - 1) * 18 + 8) if slot < 36 else (125 + 8 + 8, 37 + 142 + 8)
    rows = -(-min(n, 12) // 4)
    shown = min(n, (11 if n > 12 else 12) - (-n % 4)); image = rows * 24 + 21
    title = 10 * TITLE.get(name, 1); height = title + image + 10 * lines
    x, y = mx + 12, my - 12
    if y + height + 3 > H: y = H - height - 3
    top = y + title + 2
    # its width is the text's: find the bar at each place the box allows, then hold every other thing to it
    at = [c for c in (range(x, x + 90) if name not in WIDE else range(4, W - 96)) if c + 96 <= W and close(px, EDGE, c, top + rows * 24 + 4, np.ones((13, 96), bool)) == 1]
    if name not in WIDE: check(name + ': bar', at == [x], at, x)
    else: check(name + ': bar once', len(at) == 1, at)
    if not at: continue
    x = at[0]
    cells = [(x + 72 - 24 * (c % 4), top + 24 * (rows - 1 - c // 4)) for c in range(rows * 4)]
    if n > shown: cells = cells[1:]
    for k, (cx, cy) in enumerate(cells):
        off = {n: seen(px, a, cx, cy) for n, a in (('none', BACK * 0), ('plain', BACK), ('chosen', HIGH))}
        kind = 'none' if k >= shown else 'chosen' if shown - 1 - k == chosen else 'plain'
        got = min(off, key=off.get)
        check(f'{name}: cell {k}', got == kind, 'want', kind, 'got', got, off)
    if fill is not None:
        art_ = FULL if fill == 94 else FILL
        row = px[top + rows * 24 + 4 + 2, x + 2:x + 94]
        # the bar's own colour from the left on
        same = (abs(row - art_[2, 8, :3]).max(-1) < 12).cumprod().sum()
        check(f'{name}: filled', abs(int(same) - min(fill - 1, 92)) <= 1, same, fill)
for name in ('hidden', 'plain', 'carried_plain', 'empty'):
    px = shot(name); found = [(c, r) for r in range(0, H - 13) for c in range(125, 260) if (abs(px[r, c + 20] - EDGE[0, 20, :3]) <= 3).all() and close(px, EDGE, c, r, np.ones((13, 96), bool)) == 1]
    check(name, bool(found) == (name == 'empty'), found)
    if name == 'empty': check('empty: under its words', found and found[0][0] >= 125 + 8 + 8 + 12 and (found[0][1] - (37 + 84 + 8 - 12) - 12 - 4) % 9 == 0, found)
print(f'bundletip_ref: {checked} things looked at, {bad} wrong'); sys.exit(bool(bad))
