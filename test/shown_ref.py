#!/usr/bin/env python3
"""The totem on the screen worked out again, for test/t_shown.s: item_activation.rs animation_pose, the light of game/items/totem.rs.
  shown_ref.py make   writes build/t_shown/cases.bin
  shown_ref.py        every quad back in the camera's space must lie in the item's box, and the box's corners must all be there."""
import pathlib, random, struct, sys
import numpy as np
D = pathlib.Path(__file__).resolve().parent.parent / 'build/t_shown'


def rot(axis, a):
    c, s = np.cos(a), np.sin(a); m = np.eye(4); i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m[i, i] = m[j, j] = c; m[i, j] = -s; m[j, i] = s; return m


def move(x, y, z): m = np.eye(4); m[:3, 3] = x, y, z; return m


SCALE = 10430.378350470453                                              # horizon-core geometry/trig.rs, angles from 0 up
def msin(x): x = float(np.float32(x)); return np.copysign(1, x) * np.sin(int(abs(x) * SCALE + .5) % 65536 / SCALE)
def mcos(x): return np.sin(int(float(np.float32(x)) * SCALE + 16384.5) % 65536 / SCALE)


def make():
    D.mkdir(exist_ok=True); r = random.Random(3); b = b''
    for i in range(40):
        t = (i + r.random()) / 40; a = [r.uniform(-1, 1) for _ in range(2)]
        bob = move(r.uniform(-.1, .1), r.uniform(-.1, 0), 0) @ rot(2, r.uniform(-.1, .1)) @ rot(0, r.uniform(-.1, .1))
        view = rot(0, r.uniform(-1.5, 1.5)) @ rot(1, r.uniform(-3, 3))
        if i == 0: bob = view = np.eye(4)
        b += struct.pack('<4f', t, *a, r.uniform(1, 2.5)) + bob.T.astype('<f4').tobytes() + view.T.astype('<f4').tobytes()
    (D / 'cases.bin').write_bytes(b)


def check():
    c = (D / 'cases.bin').read_bytes(); o = (D / 'out.bin').read_bytes(); at = bad = 0; worst = 0
    lights = [np.array(v) for v in ((-0.93343929, -0.26269471, -0.24430018), (-0.10357137, -0.97660684, 0.18844643))]
    for i in range(len(c) // 144):
        t, x, y, asp = struct.unpack_from('<4f', c, i * 144)
        bv = np.frombuffer(c, '<f4', 16, i * 144 + 16).reshape(4, 4).T.astype(float) @ np.frombuffer(c, '<f4', 16, i * 144 + 80).reshape(4, 4).T
        a = np.pi * (10.25 * t ** 5 - 24.95 * t ** 4 + 25.5 * t ** 3 - 13.8 * t ** 2 + 4 * t); s = msin(a); w = abs(msin(2 * a))
        rock = np.radians(6 * mcos(8 * t))
        pose = move(x * .3 * asp * w, y * .3 * w, -10 + 9 * s) @ np.diag([.8, .8, .8, 1]) @ rot(1, np.radians(900 * abs(s))) @ rot(0, rock) @ rot(2, rock)
        n, = struct.unpack_from('<I', o, at); at += 16
        v = np.frombuffer(o, '<f4', n * 16, at).reshape(-1, 4); col = np.frombuffer(o, np.uint8, n * 64, at).reshape(-1, 16)[:, 12:15]; at += n * 64
        p = np.c_[v[:, :3], np.ones(len(v))] @ bv.T                         # camera's space
        q = p @ np.linalg.inv(pose).T                                       # the item's own
        box = np.array([.5, .5, 1 / 32]); inset = .01 / 16; out = (abs(q[:, :3]) - box).max()
        miss = max(min(np.abs(q[:, :3] - box * k).max(axis=1)) for k in np.array(np.meshgrid([-1, 1], [-1, 1], [-1, 1])).reshape(3, -1).T)
        big = [f for f in p[:, :3].reshape(-1, 4, 3) if np.linalg.norm(np.cross(f[1] - f[0], f[2] - f[0])) > .5]
        shade = []
        for f in big:
            m = np.cross(f[1] - f[0], f[2] - f[0]); m /= np.linalg.norm(m); shade.append(min(1, .4 + .6 * sum(max(0, m @ l) for l in lights)) * 255)
        got = [col[4 * k][0] for k, f in enumerate(p[:, :3].reshape(-1, 4, 3)) if np.linalg.norm(np.cross(f[1] - f[0], f[2] - f[0])) > .5]
        off = max([abs(float(g) - s) for g, s in zip(got, shade)] or [99]); miss -= inset; worst = max(worst, out, miss)
        if out > 1e-4 or miss > 1e-4 or len(big) != 2 or off > 1.5:
            bad += 1; print('case', i, 'outside', round(out, 5), 'corner', round(miss, 5), 'faces', len(big), 'light', got, [round(z, 1) for z in shade])
    print(f'shown: {len(c) // 144} cases, {bad} bad, worst {worst:.6f} of a block'); return bad != 0


if __name__ == '__main__': sys.exit(make() if sys.argv[1:] == ['make'] else check())
