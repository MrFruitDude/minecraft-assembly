"""Contact sheets of what test/t_model.s dumped: build/t_model/sheet.bin -> blocks.png, items_N.png (build/ only).
uv run --no-project --with pillow --with numpy python3 -I test/model_sheet.py build/t_model
A plain software rasteriser: orthographic, nearest texel, depth buffer, one light per face."""
import struct
import sys

import numpy as np
from PIL import Image

QD = np.dtype([("pos", "<f4", (4, 3)), ("uv", "<f4", (4, 2)), ("tile", "<u2"), ("cull", "u1"), ("face", "u1"),
               ("tint", "i1"), ("shade", "u1"), ("flags", "u1"), ("layer", "u1"), ("emit", "u1"), ("pad", "u1", 7)])
BQ = np.dtype([("pos", "<i2", (4, 3)), ("uv", "u1", (4, 2)), ("face", "u1"), ("cull", "u1"), ("layer", "u1"),
               ("tint", "u1"), ("tile", "<u2"), ("flags", "u1"), ("emit", "u1"), ("pad", "u1", 8)])
SS = 2                                                          # samples per pixel and axis


def rot(ax, deg):
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    i, j = [(1, 2), (2, 0), (0, 1)][ax]
    m = np.eye(3)
    m[i, i] = m[j, j] = c
    m[i, j], m[j, i] = -s, s
    return m


def draw(col, dep, p, uv, tex, tint, light, blend):
    """p: 4x3 in cell pixels (y down, larger z nearer)"""
    n = len(dep)
    for a, b, c in ((0, 1, 2), (0, 2, 3)):
        d = (p[b, 0] - p[a, 0]) * (p[c, 1] - p[a, 1]) - (p[c, 0] - p[a, 0]) * (p[b, 1] - p[a, 1])
        if d > -1e-4:                                           # edge on or facing away
            continue
        t = p[[a, b, c]]
        x0, y0 = np.maximum(np.floor(t[:, :2].min(0)), 0).astype(int)
        x1, y1 = np.minimum(np.ceil(t[:, :2].max(0)), n).astype(int)
        if x0 >= x1 or y0 >= y1:
            continue
        y, x = np.mgrid[y0:y1, x0:x1] + 0.5
        wb = ((x - t[0, 0]) * (t[2, 1] - t[0, 1]) - (t[2, 0] - t[0, 0]) * (y - t[0, 1])) / d
        wc = ((t[1, 0] - t[0, 0]) * (y - t[0, 1]) - (x - t[0, 0]) * (t[1, 1] - t[0, 1])) / d
        wa = 1 - wb - wc
        z = wa * t[0, 2] + wb * t[1, 2] + wc * t[2, 2]
        D, C = dep[y0:y1, x0:x1], col[y0:y1, x0:x1]
        ok = (wa >= -1e-6) & (wb >= -1e-6) & (wc >= -1e-6) & (z >= D - 1e-4)
        s = tex.shape[0]
        q = wa[..., None] * uv[a] + wb[..., None] * uv[b] + wc[..., None] * uv[c]
        q = np.clip((q * s).astype(int), 0, s - 1)
        px = tex[q[..., 1], q[..., 0]].astype(float)
        al = px[..., 3] / 255
        ok &= al > (0.004 if blend else 0.1)
        al = np.where(ok, al if blend else 1.0, 0)[..., None]
        C[:] = C * (1 - al) + px[..., :3] * tint * light * al
        D[ok] = z[ok]


def main(out):
    buf = open(f"{out}/sheet.bin", "rb").read()
    cnt = struct.unpack_from("<3I", buf)
    o, arr = 12, []
    for n, side in zip(cnt, (16, 16, 64)):
        arr.append(np.frombuffer(buf, np.uint8, n * side * side * 4, o).reshape(n, side, side, 4))
        o += n * side * side * 4
    fixed = np.frombuffer(buf, "<i4", 64, o)
    o += 256
    biome = {1: 0x91BD59, 2: 0x77AB2F, 3: 0x3F76E4, 6: 0xA17448}
    rgb = lambda v: np.array([v >> 16 & 255, v >> 8 & 255, v & 255]) / 255
    cells = ({}, {})
    while o < len(buf):
        kind, cell, n = struct.unpack_from("<3I", buf, o)
        o += 12
        il = None
        if kind:
            il = buf[o:o + 160]
            o += 160
        q = np.frombuffer(buf, QD if kind else BQ, n, o)
        o += n * (96 if kind else 48)
        cells[kind].setdefault(cell, []).append((il, q))
    view = rot(0, 30) @ rot(1, 225) * 0.6

    def cell_img(kind, layers, size):
        n = size * SS
        col, dep = np.full((n, n, 3), 58.0), np.full((n, n), -1e9)
        todo = []
        for il, qs in layers:
            if kind:
                m = np.frombuffer(il, "<f4", 16, 16).reshape(4, 4).T
                tints = struct.unpack_from("<8I", il, 80)
                side = il[112]
            for q in qs:
                if kind:
                    p = q["pos"] @ m[:3, :3].T + m[:3, 3]
                    uv, tint = q["uv"], tints[q["tint"]] if q["tint"] >= 0 else 0xFFFFFF
                else:
                    p = (q["pos"] / 256 - 0.5) @ view.T
                    uv, t = q["uv"] / 128, int(q["tint"])
                    tint, side = (biome[t] if fixed[t] < 0 else int(fixed[t])), 1
                nr = np.cross(p[1] - p[0], p[2] - p[0])
                nr = nr / (np.linalg.norm(nr) or 1)
                light = 1.0
                if side and q["flags"] & 1 or kind and side:
                    light = 0.62 + 0.38 * max(nr[1], 0) + 0.2 * max(-nr[0], 0)
                p = np.stack([(p[:, 0] + 0.5) * n, (0.5 - p[:, 1]) * n, p[:, 2] * n], 1)
                t = int(q["tile"])
                todo.append((q["layer"] == 2, p, uv, arr[t >> 14][t & 0x3FFF], rgb(tint), min(light, 1.0)))
        for tr, p, uv, tex, tint, light in sorted(todo, key=lambda e: (e[0], e[1][:, 2].mean() if e[0] else 0)):
            draw(col, dep, p, uv, tex, tint, light, bool(tr))
        return np.clip(col.reshape(size, SS, size, SS, 3).mean((1, 3)), 0, 255).astype(np.uint8)

    def sheet(kind, ids, cols, size, name):
        rows = -(-len(ids) // cols)
        im = np.full((rows * (size + 2), cols * (size + 2), 3), 30, np.uint8)
        for i, c in enumerate(ids):
            y, x = divmod(i, cols)
            if c in cells[kind]:
                im[y * (size + 2):y * (size + 2) + size, x * (size + 2):x * (size + 2) + size] = \
                    cell_img(kind, cells[kind][c], size)
        Image.fromarray(im).save(f"{out}/{name}.png")

    part = sys.argv[2]
    if part == "blocks":
        sheet(0, range(max(cells[0]) + 1), 10, 96, "blocks")
    else:
        i = int(part)
        sheet(1, range(i * 422, min((i + 1) * 422, 1686)), 24, 48, f"items_{i}")


main(sys.argv[1])
