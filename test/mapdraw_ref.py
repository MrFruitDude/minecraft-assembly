#!/usr/bin/env python3
# Where maps are drawn, a port of its own from Horizon's first_person.rs (map_arm_poses, one_handed_map_pose,
# two_handed_map_base), blocks/maps/mod.rs (held_map, map_vertices, decoration_pose_at) and frames.rs (framed_maps).
# The arms are first compared with the matrices of vanilla that first_person.rs keeps in its tests.
#   uv run --no-project --with numpy python3 test/mapdraw_ref.py     writes build/t_mapdraw/ref.bin
import math, os, random, struct
import numpy as np
r = random.Random(11); D = math.pi / 180

def T(x, y, z): m = np.eye(4); m[:3, 3] = x, y, z; return m
def S(x): return np.diag([x, x, x, 1.0])
def R(axis, a):
    a *= D; c, s = math.cos(a), math.sin(a); m = np.eye(4); i, j = {'x': (1, 2), 'y': (2, 0), 'z': (0, 1)}[axis]
    m[i, i] = m[j, j] = c; m[i, j] = -s; m[j, i] = s; return m
def clamp(v, a, b): return min(max(v, a), b)

def player_arm(left, inv, at):
    f = -1 if left else 1; root = math.sqrt(at)
    x = -0.3 * math.sin(root * math.pi); y = 0.4 * math.sin(root * 2 * math.pi); z = -0.4 * math.sin(at * math.pi)
    return (T(f * (x + 0.64000005), y - 0.6 - inv * 0.6, z - 0.71999997) @ R('y', f * 45) @ R('y', f * math.sin(root * math.pi) * 70)
            @ R('z', f * math.sin(at * at * math.pi) * -20) @ T(-f, 3.6, 3.5) @ R('z', f * 120) @ R('x', 200) @ R('y', f * -135) @ T(f * 5.6, 0, 0))
def base(pitch, inv, at):
    t = clamp(1 - pitch / 45 + 0.1, 0, 1); t = -math.cos(t * math.pi) * 0.5 + 0.5
    return T(0, 0.1 * math.sin(at * math.pi), -0.4 * math.sin(math.sqrt(at) * math.pi)) @ T(0, 0.04 - inv * 1.2 - t * 0.5, -0.72) @ R('x', t * -85)
def one_arm(left, inv, at): f = -1 if left else 1; return T(f * 0.125, -0.125, 0) @ R('z', f * 10) @ player_arm(left, inv, at)
def two_arm(left, pitch, inv, at):
    f = -1 if left else 1; return base(pitch, inv, at) @ R('y', 90) @ R('y', 92) @ R('x', 45) @ R('z', f * -41) @ T(f * 0.3, -1.1, 0.45)
def one_map(left, inv, at):
    f = -1 if left else 1; root = math.sqrt(at); xs = math.sin(root * math.pi)
    return (T(f * 0.125, -0.125, 0) @ T(f * 0.51, -0.08 - inv * 1.2, -0.75)
            @ T(f * -0.5 * xs, 0.4 * math.sin(root * 2 * math.pi) - 0.3 * xs, -0.3 * math.sin(at * math.pi)) @ R('x', xs * -45) @ R('y', f * xs * -30))
def two_map(pitch, inv, at): return base(pitch, inv, at) @ R('x', math.sin(math.sqrt(at) * math.pi) * 20) @ S(2)

# vanilla's, from the tests in first_person.rs (columns)
for got, want in (
    (one_arm(False, 0, 0), [-0.2350201, -0.7860474, -0.5717472, 0, 0.24694103, 0.52063686, -0.8172866, 0, 0.9400987, -0.33326668, 0.07174723, 0, 0.65913033, -1.1543381, -0.73980355, 1]),
    (one_arm(True, .25, .3), [-0.496764183, 0.842899859, -0.206748933, 0, 0.720257163, 0.267488271, -0.640062213, 0, -0.484205425, -0.466872513, -0.73998332, 0, -0.597159564, -1.41607976, -0.732875586, 1]),
    (one_arm(False, .6, .85), [-0.47355181, -0.840320408, -0.263837963, 0, 0.0816560537, 0.256377965, -0.963121355, 0, 0.876972735, -0.477631807, -0.0527910516, 0, 0.618886769, -1.64829361, -0.722987831, 1]),
    (two_arm(False, 0, 0, 0), [-0.7380599, 0.44766384, 0.50484115, 0, -0.67428374, -0.46198538, -0.57611704, 0, -0.024677532, -0.76561517, 0.64282537, 0, 0.5091893, -0.16204369, 0.3544525, 1]),
    (two_arm(True, 0, 0, 0), [-0.77043974, -0.3951866, -0.50025004, 0, 0.637035, -0.5076031, -0.58010805, 0, -0.024677532, -0.76561517, 0.64282537, 0, -0.48071152, -0.12760738, 0.35746527, 1]),
    (two_arm(False, 30, .2, .5), [-0.7380599, -0.11453738, 0.6649426, 0, -0.67428374, 0.16124588, -0.72065324, 0, -0.024677532, -0.98024535, -0.1962398, 0, 0.5091893, -0.9508533, -0.13439482, 1]),
    (two_arm(True, 30, .2, .5), [-0.77043974, 0.14373614, -0.6210978, 0, 0.637035, 0.13586378, -0.75876695, 0, -0.024677532, -0.98024535, -0.1962398, 0, -0.48071152, -0.9316926, -0.1056232, 1])):
    assert abs(got.T.ravel() - np.array(want)).max() < 1e-4, got.T

DECO = [(0, 10, -20, 5), (1, -127, 127, 8), (4, 0, 0, 0), (7, 60, -61, 15), (30, 33, 77, 11)]     # type, x, z, turn, as in t_mapdraw.s
ONFRAME = {1, 4, 30}
def at(m, x, y, z): return (m @ np.array([x, y, z, 1.0]))[:3]
def rect(m, x0, y0, x1, y1, z): return [at(m, *p, z) for p in ((x0, y1), (x1, y1), (x1, y0), (x0, y0))]
def pixels(m, framed):
    q = rect(m, 0, 0, 128, 128, -0.01); n = 0
    for t, x, y, rot in DECO:
        if framed and t not in ONFRAME: continue
        d = m @ T(x / 2 + 64, y / 2 + 64, -0.02 - n * 0.001) @ R('z', rot * 22.5) @ S(4) @ T(-0.125, 0.125, 0); n += 1
        q += rect(d, -1, -1, 1, 1, 0)
    return q
def held(m, known):
    m = m @ R('y', 180) @ R('z', 180) @ S(0.38) @ T(-0.5, -0.5, 0) @ S(0.0078125)
    return rect(m, -7, -7, 135, 135, 0) + (pixels(m, False) if known else [])
def arm(m, left):      # the pose of the arm's part: its pivot in the player's model, turned by a tenth (first_person_arm)
    return m @ T((5 if left else -5) / 16, 2 / 16, 0) @ R('z', (-0.1 if left else 0.1) / D)

def view(pitch):       # looking south: Mat4 of the camera turned back; x to the right is west
    return R('y', 180) @ R('x', -pitch)
out = bytearray()
def put(kind, a, b, c, d, floats, verts, matrix):
    out.extend(struct.pack('<6i4f', kind, a, b, c, d, len(verts), *floats)); out.extend(np.array(matrix.T, '<f4').tobytes())
    for v in verts: out.extend(struct.pack('<3f', *v))
# hands: which hand, main hand is the left one, what the other hand holds, map known
for i in range(400):
    hand, lefty, other, known = r.randrange(2), r.randrange(2), r.randrange(2), int(r.random() < .85)
    pitch = r.choice([0, 30, 45, 49.5, 90, -90, r.uniform(-90, 90)]); inv = r.choice([0, 0, 1, r.random()]); sw = r.choice([0, 0, r.random()])
    left = bool(lefty) != bool(hand); W = view(pitch)
    if hand == 0 and not other: m, a, left = W @ two_map(pitch, inv, sw), two_arm(True, pitch, inv, sw), True
    else: m, a = W @ one_map(left, inv, sw), one_arm(left, inv, sw)
    put(0, hand, lefty, other, known, (pitch, inv, sw, 0), held(m, known), arm(W @ a, left))
# frames: side, turn, glow, invisible
for face in range(6):
    for turn in range(8):
        for glow in (0, 1):
            for inv in (0, 1):
                rot = R('x', 90 if face == 0 else -90) @ R('y', 180) if face < 2 else R('y', 180 - {2: 180, 3: 0, 4: 90, 5: 270}[face])     # frame_facing_rotation_for
                cam = (3.25, 65.5, -4.75); pos = (5, 64, -3)
                m = T(*(p + .5 - c for p, c in zip(pos, cam))) @ rot @ T(0, 0, 0.5 if inv else 0.4375) @ R('z', turn % 4 * 90) @ R('z', 180) @ S(0.0078125) @ T(-64, -64, -1)
                put(1, face, turn, glow, inv, (0, 0, 0, 0), pixels(m, True), np.eye(4))
out.extend(struct.pack('<i', -1))
os.makedirs('build/t_mapdraw', exist_ok=True); open('build/t_mapdraw/ref.bin', 'wb').write(out); print(len(out), 'bytes')
