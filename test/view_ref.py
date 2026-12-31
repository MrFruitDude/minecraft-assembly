# What test/t_view.s expects, worked out from the rules of Horizon's camera.rs (max_zoom, near_plane), world.rs
# (visual_shape) and perspective.rs (tick_player_model) in another way than src/view.s does it: every ray is tried
# against every box of the world, and the shapes are typed in by hand. Usage: view_ref.py OUT
import math, random, struct, sys
f = lambda x: struct.unpack('f', struct.pack('f', x))[0]
R = random.Random(26041)
N = 32
AIR, STONE, GLASS, FENCE, SOUL, SNOW, SLAB, BARS, TINTED, POWDER, MUD, WATER = range(12)
FULL = (0, 0, 0, 1, 1, 1)
VISUAL = {STONE: FULL, FENCE: (.375, 0, .375, .625, 1, .625), SOUL: FULL, SNOW: (0, 0, 0, 1, .5, 1), SLAB: (0, 0, 0, 1, .5, 1), MUD: FULL}
world = bytearray(N**3)
def put(x, y, z, k): world[(y * N + z) * N + x] = k
def at(x, y, z): return world[(y * N + z) * N + x] if 0 <= x < N and 0 <= y < N and 0 <= z < N else 0
for x in range(N):
    for z in range(N): put(x, 4, z, STONE)              # a floor
for i in range(900):
    put(R.randrange(N), R.randrange(5, N), R.randrange(N), R.randrange(1, 12))
for x in range(12, 21):                                 # an empty room in the middle
    for y in range(5, 14):
        for z in range(12, 21): put(x, y, z, AIR)
for x in range(14, 18):                                 # and a pool
    for z in range(14, 18): put(x, 5, z, WATER)
boxes = []
for y in range(N):
    for z in range(N):
        for x in range(N):
            b = VISUAL.get(at(x, y, z))
            if b: boxes.append((x + b[0], y + b[1], z + b[2], x + b[3], y + b[4], z + b[5]))
def ray(a, b):
    d = [b[i] - a[i] for i in range(3)]
    if sum(v * v for v in d) < 1e-7: return None          # shape.rs clip_boxes, COLLISION_EPSILON
    n = [a[i] + .001 * d[i] for i in range(3)]
    best = None
    for q in boxes:
        if all(q[i] <= n[i] < q[i + 3] for i in range(3)): return .001**2 * sum(v * v for v in d)
        lo, hi = 0., 1.
        for i in range(3):
            if d[i] == 0:
                if not q[i] < a[i] < q[i + 3]: lo = 2.
                continue
            s, t = (q[i] - a[i]) / d[i], (q[i + 3] - a[i]) / d[i]
            lo, hi = max(lo, min(s, t)), min(hi, max(s, t))
        if 0 < lo < hi and (best is None or lo < best): best = lo
    return None if best is None else best * best * sum(v * v for v in d)
def camera(eye, yaw, pitch, mode, fov, aspect, option, far):
    if mode == 0: return eye, yaw, pitch
    if mode == 2: yaw, pitch = yaw + 180, -pitch
    a, b = math.radians(yaw), math.radians(pitch)
    fwd = (-math.sin(a) * math.cos(b), -math.sin(b), math.cos(a) * math.cos(b))
    h = math.tan(max(fov, math.radians(option)) / 2) * .05
    half = max(.1, math.sqrt(.05**2 + h * h + (h * aspect)**2))
    dist = far
    for i in range(8):
        o = [eye[k] + (half if i >> k & 1 else -half) for k in range(3)]
        t = ray(o, [o[k] - fwd[k] * dist for k in range(3)])
        if t is not None and t < dist * dist: dist = math.sqrt(t)
    return [eye[k] - fwd[k] * dist for k in range(3)], yaw, pitch
def wet(p):
    c = [math.floor(v) for v in p]
    return at(*c) == WATER and p[1] < c[1] + 8 / 9
out = bytes(world)
cams = []
for i in range(400):
    eye = [R.uniform(12.3, 20.7), R.uniform(5.2, 13.7), R.uniform(12.3, 20.7)] if i % 4 else [R.uniform(5, 27) for _ in range(3)]
    if i in (8, 9): eye = [15.5, 5.5, 15.5]
    mode, far = (1, 2, 1, 2, 0)[i % 5], (4, 4, 8, 16)[i % 4]
    yaw, pitch = R.uniform(-400, 400), (R.uniform(-90, 90), 90., -90., R.uniform(-30, 30))[R.randrange(4)]
    yaw, pitch = f(yaw), f(pitch)
    option, zoom, aspect = R.choice((30, 70, 110)), R.choice((1., 1.1, 1.5, .7)), R.choice((854 / 480, 1., 3.))
    w = wet(eye)
    fov = math.radians(option) * zoom * (60 / 70 if w else 1)
    c, y, p = camera(eye, yaw, pitch, mode, fov, aspect, option, far)
    v = wet(c)
    cams.append((*eye, yaw, pitch, mode, fov, aspect, option, far, w, *c, y, p, math.radians(option) * zoom * (60 / 70 if v else 1), v))
out += struct.pack('<q', len(cams)) + b''.join(struct.pack('<18d', *c) for c in cams)
# the body
def wrap(a):
    a = math.fmod(a, 360)
    return a - 360 if a >= 180 else a + 360 if a < -180 else a
x = z = yaw = body = limb = spd = swim = 0.
ticks = []
speed = way = 0.
for i in range(600):
    if i % 20 == 0: speed, way = R.choice((0, 0, .04, .06, .13, .21, .6)), R.uniform(0, 360)
    yaw = f(yaw + R.choice((0, 0, 3, -7, 40, -95, 47)))
    nx, nz = x + speed * math.cos(math.radians(way)), z + speed * math.sin(math.radians(way))
    swings, ride = int(i // 15 % 5 == 0), (0, 0, 0, 1, 2)[i // 30 % 5]
    mount = R.uniform(-180, 180)
    pose, glide = R.choice(((0, 0), (0, 0), (3, 0), (1, 1), (1, 0), (5, 0)))
    dx, dz = nx - x, nz - z
    if ride == 1: body = f(mount)
    else:
        target = body
        if dx * dx + dz * dz > .0025000002:
            walk = math.degrees(math.atan2(dz, dx)) - 90
            target = walk - 180 if 95 < abs(wrap(yaw) - walk) < 265 else walk
        if swings: target = yaw
        body += wrap(target - body) * .3
        d = wrap(yaw - body)
        if abs(d) > 50: body += d - math.copysign(50, d)
    if ride: limb = spd = 0.
    else:
        spd += (min(math.hypot(dx, dz) * 4, 1) - spd) * .4
        limb += spd
    lies = pose == 3 or (pose == 1 and not glide)
    swim = min(1, swim + .09) if lies else max(0, swim - .09)
    ticks.append((x, z, nx, nz, yaw, swings, ride, mount, pose, glide, body, limb, spd, swim))
    x, z = nx, nz
out += struct.pack('<q', len(ticks)) + b''.join(struct.pack('<14d', *t) for t in ticks)
open(sys.argv[1], 'wb').write(out)
print(len(boxes), 'boxes', len(cams), 'cameras', sum(1 for c in cams if c[5] and math.dist(c[:3], c[11:14]) < c[9] - .01), 'pulled in', sum(1 for c in cams if c[10] != c[17]), 'other water', len(ticks), 'ticks')
