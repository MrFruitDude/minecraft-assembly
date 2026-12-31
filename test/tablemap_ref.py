"""The map in the cartography table, worked out again: every pixel of build/t_station/<w>_map*.bmp (or .png) inside the preview against the made-up map of
test/t_station.s (red to the east, green to the south). Places and sizes from Horizon's cartography.rs.
    uv run --no-project --with pillow python3 test/tablemap_ref.py"""
import pathlib, sys
from PIL import Image

D = pathlib.Path(__file__).resolve().parent.parent / 'build/t_station'
SHOTS = {'map': [(71, 17, .45)], 'map_glass_pane': [(71, 17, .45)], 'map_paper': [(85, 31, .226)], 'map_map': [(70, 32, .34)]}
MARKS = [(-80, -80), (80, -80), (0, 60), (-90, 60)]
bad = 0
for w, h in ((1281, 722), (854, 480)):
    s = 2; left, top = (-(-w // s) - 176) // 2, (-(-h // s) - 166) // 2
    for name, places in SHOTS.items():
        px = Image.open(next(f for e in ('bmp', 'png') if (f := D / f'{w}_{name}.{e}').exists())).convert('RGB').load()
        for x, y, k in places:
            n = wrong = 0; x0, y0, z = (left + x) * s, (top + y) * s, k * s
            for j in range(int(128 * z)):
                for i in range(int(128 * z)):
                    u, v = (i + .5) / z, (j + .5) / z
                    if any(abs(u - a / 2 - 64) < 15 and -7 < v - b / 2 - 64 < 13 for a, b in MARKS) or name == 'map_glass_pane' and u > 95 and v > 85: continue
                    if min(u % 1, 1 - u % 1, v % 1, 1 - v % 1) < .02: continue          # on the edge of two
                    n += 1; got = px[x0 + i, y0 + j]
                    wrong += max(abs(a - b) for a, b in zip(got, (int(u) * 2, int(v) * 2, 128))) > 1
            print(f'{"ok  " if n > 500 and not wrong else "FAIL"} {w} {name}: {n} pixels, {wrong} wrong'); bad += wrong > 0 or n <= 500
print('tablemap_ref: %d failures' % bad); sys.exit(bool(bad))
