# Reference for test/t_sky.s: the sky, fog and light map of Horizon in Python, written from its Rust (names in the
# comments), every step in f32. Reads the timelines and dimension types from the player's pack with a reader of its
# own and writes cases with the expected SK to build/t_sky/ref.bin.
#   uv run --no-project --with numpy python3 test/sky_ref.py [build/pack/26.4.1.pack [src/inc/sky.inc]]
import ctypes, json, math, random, re, struct, sys, warnings
import numpy as np
warnings.simplefilter('ignore')
F = np.float32
libm = ctypes.CDLL('/usr/lib/libSystem.dylib')
for n, a in (('sinf', 1), ('cosf', 1), ('powf', 2), ('fmaf', 3)):
    getattr(libm, n).restype = ctypes.c_float
    getattr(libm, n).argtypes = [ctypes.c_float] * a
sin, cos = (lambda x: F(libm.sinf(float(x)))), (lambda x: F(libm.cosf(float(x))))
ONE, ZERO = F(1), F(0)
rad = lambda x: F(x) * F(math.pi / 180)
clamp = lambda x, a, b: min(max(x, a), b)
PACK = sys.argv[1] if len(sys.argv) > 1 else 'build/pack/26.4.1.pack'
INC = sys.argv[2] if len(sys.argv) > 2 else 'src/inc/sky.inc'
K = {k: int(v) for k, v in re.findall(r'^\.set (\w+), (\d+)', open(INC).read(), re.M)}

d = open(PACK, 'rb').read()
sec = lambda i: struct.unpack_from('<QQ', d, 16 + 16 * i)
def cstr(o):
    b = sec(0)[0] + o
    return d[b:d.index(b'\0', b)].decode()
o, n = sec(24)
files = {}
for i in range(n // 16):
    a, b, c, _ = struct.unpack_from('<IIII', d, o + 16 * i)
    files[cstr(a)] = d[sec(25)[0] + b:sec(25)[0] + b + c]
day, moon = json.loads(files['timeline/day']), json.loads(files['timeline/moon'])
DIMS = [json.loads(files['dimension_type/' + n]) for n in ('overworld', 'the_nether', 'the_end')]
PHASES = ['full_moon', 'waning_gibbous', 'third_quarter', 'waning_crescent', 'new_moon', 'waxing_crescent',
          'first_quarter', 'waxing_gibbous']

def value(v):                                       # environment_attributes.rs: a colour is r, g, b, a
    if isinstance(v, str):
        if v[0] != '#': return PHASES.index(v)
        x = int(v[1:], 16) | (0xff000000 if len(v) == 7 else 0)
        return [F(x >> s & 255) / F(255) for s in (16, 8, 0, 24)]
    return F(v)

# ---- environment_timeline.rs
class Curve:
    def __init__(s, v1, v2):
        v1, v2 = F(v1), F(v2)
        s.a = F(3) * v1 - F(3) * v2 + ONE; s.b = F(-6) * v1 + F(3) * v2; s.c = F(3) * v1
    def sample(s, t): return ((s.a * t + s.b) * t + s.c) * t
    def gradient(s, t): return (F(3) * s.a * t + F(2) * s.b) * t + s.c
def solve_t(c, x):
    t = x
    for _ in range(4):
        e = c.sample(t) - x
        if abs(e) < F(1e-5): return t
        g = c.gradient(t)
        if g < F(1e-5): break
        t = t - clamp(e / g, F(-.25), F(.25))
    t0, t1 = ZERO, ONE
    while t0 < t1:
        e = c.sample(t) - x
        if abs(e) < F(1e-5): return t
        if e < 0: t0 = t
        else: t1 = t
        t = (t1 + t0) / F(2)
    return t
def ease(e, x):
    if e in (None, 'linear'): return x
    x1, y1, x2, y2 = e['cubic_bezier']
    return Curve(y1, y2).sample(solve_t(Curve(x1, x2), x))
def lerp(t, a, b):
    if isinstance(a, list): return [lerp(t, p, q) for p, q in zip(a, b)]
    if isinstance(a, int): return a
    return a + (b - a) * t
def track(tl, name, ticks):                         # -> modifier, value
    tr, p = tl['tracks']['minecraft:visual/' + name], tl['period_ticks']
    k = [(q['ticks'], value(q['value'])) for q in tr['keyframes']]
    op = tr.get('modifier', 'override')
    if len(k) == 1: return op, k[0][1]
    seg = [((k[-1][0] - p, k[-1][1]), k[0])] + list(zip(k, k[1:])) + [(k[-1], (k[0][0] + p, k[0][1]))]
    t = ticks % p
    (f, fv), (g, gv) = next((s for s in seg if t < s[1][0]), seg[-1])
    if t <= f: return op, fv
    if t >= g: return op, gv
    return op, lerp(ease(tr.get('ease'), F(t - f) / F(g - f)), fv, gv)
def modify(base, m):
    op, v = m
    f = {'override': lambda a, b: b, 'multiply': lambda a, b: a * b, 'maximum': max}[op]
    if isinstance(v, list): return [f(a, b) for a, b in zip(base, v)]
    return f(base, v)

# ---- environment_system.rs
byte = lambda v: F(math.floor(F(v) * F(255))) / F(255)
def gray(s, br, fa):
    g = s[0] * F(.3) + s[1] * F(.59) + s[2] * F(.11)
    k = min(ONE, max(g * F(br), ZERO))
    return [(k - c) * F(fa) + c for c in s[:3]] + s[3:]
def weather(sky, gr, fog, blue, cloud, alpha):
    tint = [byte(fog), byte(fog), byte(blue), ONE]
    night = [byte(.48), byte(.48), ONE]
    r = dict(sky)
    r['sky_color'] = gray(sky['sky_color'], *gr)
    r['fog_color'] = [a * b for a, b in zip(sky['fog_color'], tint)]
    r['cloud_color'] = gray(sky['cloud_color'], *cloud)
    a = byte(alpha)
    r['sky_light_color'] = [s + (n - s) * a for s, n in zip(sky['sky_light_color'], night)] + [ONE]
    f = sky['sky_light_factor']
    r['sky_light_factor'] = f + (F(.24) - f) * F(alpha)
    r['star_brightness'] = ZERO
    r['sunrise_sunset_color'] = [a * b for a, b in zip(sky['sunrise_sunset_color'], tint)]
    return r
WEATHERS = [((.6, .75), .5, .6, (.24, .5), .3125), ((.24, .94), .25, .3, (.095, .94), .52734375)]

def sample(c):                                      # environment.rs, Sky at the camera
    dim = c['dim'] if c['dim'] < 3 else 0
    D = DIMS[dim]
    white = [ONE] * 4
    sky = dict(sky_color=[ZERO] * 4, fog_color=[ZERO] * 4, cloud_color=[ZERO] * 4, sky_light_color=white,
               ambient_light_color=[ZERO] * 3 + [ONE], sky_light_factor=ONE, star_brightness=ZERO,
               sunrise_sunset_color=[ZERO] * 4, sun_angle=ZERO, moon_angle=ZERO, star_angle=ZERO, moon_phase=0,
               fog_start_distance=ZERO, fog_end_distance=F(1024), cloud_fog_end_distance=F(2048), cloud_height=F(192.33))
    for k in sky:
        if 'minecraft:visual/' + k in D.get('attributes', {}): sky[k] = value(D['attributes']['minecraft:visual/' + k])
    if dim == 0: sky['sky_color'] = c['biomesky'] + [ONE]
    sky['fog_color'] = c['biomefog'] + [ONE]
    if D.get('timelines') == '#minecraft:in_overworld':
        for k in ('sky_color', 'fog_color', 'cloud_color', 'sky_light_color', 'sky_light_factor', 'star_brightness',
                  'sunrise_sunset_color', 'sun_angle', 'moon_angle', 'star_angle'):
            sky[k] = modify(sky[k], track(day, k, c['time']))
        sky['moon_phase'] = track(moon, 'moon_phase', c['time'])[1]
    rain, thunder = c['rain'], c['thunder']
    if not (D['has_skylight'] and not D['has_ceiling'] and dim != 2): rain = thunder = ZERO
    for level, w in zip((rain - thunder, thunder), WEATHERS):
        if level > 0:
            to = weather(sky, *w)
            sky = {k: lerp(level, sky[k], to[k]) for k in sky}
    for k in ('sky_light_factor', 'star_brightness'): sky[k] = clamp(sky[k], ZERO, ONE)
    if c['endlight'] or dim == 2:                       # end.rs end_flash_sky
        sky['sky_light_factor'] += c['endlight'] / F(3) if c['bossfog'] else c['endlight']
    if c['flash']:
        sky['sky_color'] = [a + (F(b) - a) * F(.22) for a, b in zip(sky['sky_color'], (.8, .8, 1))]
        sky['sky_light_factor'] = ONE
    return sky, D, dim, rain, thunder

# ---- fog.rs setup_fog
def setup_fog(c, sky, D, rain, thunder):
    rd, kind, chunks = F(c['distance']) * F(16), c['fogtype'], c['distance']
    box = D.get('skybox', 'overworld') == 'overworld'
    water = kind == 1
    if kind == 2: col = [F(v) / F(255) for v in (0x99, 0x1a, 0)]
    elif kind == 3: col = [F(v) / F(255) for v in (0x9f, 0xba, 0xcc)]
    elif water: col = list(c['waterfog'])
    else:
        fog = sky['fog_color'][:3]
        if box and chunks >= 4:
            look = c['forwardx'] * (F(-1) if sin(rad(sky['sun_angle'])) > 0 else ONE)
            s = sky['sunrise_sunset_color']
            if look > 0 and s[3] > 0: fog = [f + (s[i] - f) * (look * s[3]) for i, f in enumerate(fog)]
        k = sky['sky_color'][:3]
        if rain > 0:
            m, mb = ONE - rain * F(.5), ONE - rain * F(.4)
            k = [k[0] * m, k[1] * m, k[2] * mb]
        if thunder > 0: k = [v * (ONE - thunder * F(.5)) for v in k]
        mix = F(libm.fmaf(float(clamp(min(F(32), F(chunks)) / F(32), ZERO, ONE)), .75, .25))
        mix = ONE - F(libm.powf(float(mix), .25))
        col = [f + (v - f) * mix for f, v in zip(fog, k)]
    r = ONE if c['flat'] else F(32)
    dark = clamp((r + F(c['miny']) - F(c['camy'])) / r, ZERO, ONE)
    blind, blend = c['blind'], c['dark']
    if blind != -2: dark = max(dark, F(blind) / F(20)) if 0 <= blind < 20 else ONE
    elif blend >= 0: dark = max(dark, blend)
    if dark > 0 and kind < 2: col = [v * ((ONE - dark) * (ONE - dark)) for v in col]
    if c['boss'] > 0: col = [v + (v * F(m) - v) * c['boss'] for v, m in zip(col, (.7, .6, .6))]
    br = c['vision'] if water else c['night']
    if all(v != 0 for v in col):
        s = ONE / max(col)
        col = [v + (v * s - v) * br for v in col]
    env = (ZERO, F(1024))
    if kind == 2: env = (F(-8), rd * F(.5)) if c['spectator'] else (ZERO, F(5)) if c['fire'] else (F(.25), ONE)
    elif kind == 3: env = (F(-8), rd * F(.5)) if c['spectator'] else (ZERO, F(2))
    if kind >= 2: far = cloud = env[1]
    elif blind != -2:
        dist = F(5) if blind < 0 else rd + (F(5) - rd) * min(F(blind) / F(20), ONE)
        env = (dist * F(.25), dist); far = cloud = dist * F(.8)
    elif blend >= 0:
        dist = rd + (F(15) - rd) * blend
        env = (dist * F(.75), dist); far = cloud = dist
    elif water:
        env = (F(-8), c['waterend'] * max(c['vision'], F(.25))); far = cloud = env[1]
    else:
        end = sky['fog_end_distance']
        env = (sky['fog_start_distance'] + F(-160) * c['rainfog'], max(min(end, F(96)), end + F(-256) * c['rainfog']))
        far, cloud = min(rd, F(512)), min(F(c['cloudrange'] * 16), sky['cloud_fog_end_distance'])
        if c['bossfog']:
            env = (min(env[0], F(10)), min(env[1], F(96))); far = cloud = env[1]
    span = clamp(rd / F(10), F(4), F(64))
    return col + [ONE], env, (rd - span, rd), far, cloud

# ---- gfx.rs vanilla_lightmap_pixels, lightmap_table
def light_map(c, sky):
    out = bytearray()
    curve = lambda l: l / (F(4) - F(3) * l)
    mix = lambda a, b, t: a * (ONE - t) + b * t     # glam's Vec3::lerp
    tint = [F(v) / F(255) for v in (255, 216, 140)] # block_light_tint -10100
    for s in range(16):
        for b in range(16):
            bl = F(b) / F(15)
            bb = curve(bl) * (F(1.4) + c['flicker'])
            sb = curve(F(s) / F(15)) * sky['sky_light_factor']
            par = F(2) * bl - ONE; par = par * par
            col = [max(a, F(.6) * c['lightnight']) + l * sb for a, l in zip(sky['ambient_light_color'], sky['sky_light_color'])][:3]
            col = [v + mix(t, ONE, F(.9) * par) * bb for v, t in zip(col, tint)]
            col = [mix(v, v * F(m), c['boss']) for v, m in zip(col, (.7, .6, .6))]
            col = [clamp(v - c['pulse'], ZERO, ONE) for v in col]
            top = max(max(col), F(1e-6)); inv = ONE - top; inv = inv * inv
            k = (ONE - inv * inv) / top
            col = [mix(v, v * k, c['gamma']) for v in col]
            out += bytes([int(v * F(255)) for v in col] + [255])
    return bytes(out)

# ---- frame_geometry.rs celestial_geometry, sunrise_fan.rs vertices
def turn(angle):
    y, x = rad(-90), rad(angle)
    sy, cy, sx, cx = sin(y), cos(y), sin(x), cos(x)
    return [cy, 0, -sy, 0, sy * sx, cx, cy * sx, 0, sy * cx, -sx, cy * cx, 0, 0, 0, 0, 1]
def flash_pose(x_angle, y_angle):                       # end.rs, column by column
    y, x = rad(F(180) - y_angle), rad(F(-90) - x_angle)
    sy, cy, sx, cx = sin(y), cos(y), sin(x), cos(x)
    return [cy, 0, -sy, 0, sy * sx, cx, cy * sx, 0, sy * cx, -sx, cy * cx, 0, 0, 0, 0, 1]
def fan(alpha, sun):
    a = rad((F(180) if sin(rad(sun)) < 0 else ZERO) + F(90))
    s, c = sin(a), cos(a)
    rot = lambda x, y, z, w: [x, -z, y, w]
    v = rot(F(-100) * s, F(100) * c, ZERO, 1)
    for i in range(16):
        a = F(i) * F(2 * math.pi) / F(16)
        lx, ly, lz = sin(a) * F(120), cos(a) * F(120), -cos(a) * F(40) * alpha
        v += rot(lx * c - ly * s, lx * s + ly * c, lz, 0)
    return v

def expected(c):
    sky, D, dim, rain, thunder = sample(c)
    col, env, far_rd, skyend, cloudend = setup_fog(c, sky, D, rain, thunder)
    sk = bytearray(K['SK_SIZE'])
    put = lambda at, v: struct.pack_into('<%df' % len(v), sk, K[at], *map(float, v))
    put('SK_COLOR', sky['sky_color'][:3] + [sky['moon_phase'] + 1])
    k = []
    for a, b in (env, far_rd): q = ONE / (b - a); k += [q, -(a * q)]
    put('SK_FOGK', k)
    put('SK_SUNRISE', sky['sunrise_sunset_color'])
    cl = sky['cloud_color']
    put('SK_CLOUD', cl)                                 # clouds.rs shades it
    put('SK_SKYEND', [skyend, cloudend, sky['star_brightness'],
                      F(math.floor(clamp(ONE - rain, ZERO, ONE) * F(255) + F(.5))) / F(255)])
    put('SK_FOG', col)
    put('SK_FACES', [F(.9)] * 2 if c['cardinal'] else [F(.5), ONE])   # lighting.rs cardinal
    put('SK_CLOUDY', [sky['cloud_height']]); put('SK_FACTOR', [sky['sky_light_factor']])
    put('SK_DIST', list(env) + list(far_rd))
    put('SK_ANGLES', [sky['sun_angle'], sky['moon_angle'], sky['star_angle'], sky['moon_phase']])
    put('SK_LIGHT', sky['sky_light_color']); put('SK_AMBIENT', sky['ambient_light_color'])
    put('SK_TURN', turn(sky['sun_angle']) + turn(sky['moon_angle']) + turn(sky['star_angle']))
    # fog.rs sky_pass_skipped, render_tick.rs dark_disc
    box, draw = D.get('skybox', 'overworld'), 0
    if c['fogtype'] < 2 and c['blind'] == -2 and c['dark'] < 0 and not c['bossfog'] and box != 'none':
        if box == 'end': draw = K['DRAW_END'] if c['fogtype'] != 1 else 0
        if draw and c['endflash'] > F(1e-5):            # end.rs end_flash_geometry
            draw |= K['DRAW_FLASH']
            put('SK_BODY', [F(int(clamp(c['endflash'], ZERO, ONE) * F(255))) / F(255)])
            put('SK_FLASHTURN', flash_pose(c['endx'], c['endy']))
        if box == 'end': pass
        else:
            draw = K['DRAW_DISC']
            if sky['sunrise_sunset_color'][3] > F(.001): draw |= K['DRAW_FAN']
            if rain < 1: draw |= K['DRAW_BODY']
            if sky['star_brightness'] > 0: draw |= K['DRAW_STARS']
            if c['fogtype'] != 1 and c['camy'] < (c['miny'] if c['flat'] else 63): draw |= K['DRAW_DARK']
    if int(clamp(cl[3], ZERO, ONE) * F(255)) > 0 and not c['noclouds']: draw |= K['DRAW_CLOUDS']   # clouds.rs visible
    put('SK_CLEAR', [0] * 4 if draw & K['DRAW_END'] else col)
    struct.pack_into('<I', sk, K['SK_DRAW'], draw)
    if draw & K['DRAW_FAN']: put('SK_FAN', fan(sky['sunrise_sunset_color'][3], sky['sun_angle']))
    sk[K['SK_LIGHTMAP']:K['SK_LIGHTMAP'] + 1024] = light_map(c, sky)
    return bytes(sk)

def pack_in(c):
    b = bytearray(K['SI_SIZE'])
    for k, f in (('time', 'q'), ('camy', 'd'), ('dim', 'I'), ('distance', 'i'), ('cloudrange', 'i'), ('miny', 'i'), ('flash', 'I'),
                 ('fogtype', 'I'), ('flat', 'I'), ('blind', 'i'), ('dark', 'f'), ('boss', 'f'), ('bossfog', 'I'), ('spectator', 'I'),
                 ('fire', 'I'), ('night', 'f'), ('vision', 'f'), ('waterend', 'f'), ('rainfog', 'f'), ('lightnight', 'f'),
                 ('flicker', 'f'), ('gamma', 'f'), ('pulse', 'f'), ('forwardx', 'f'), ('noclouds', 'I'), ('rain', 'f'),
                 ('endlight', 'f'), ('endflash', 'f'), ('endx', 'f'), ('endy', 'f'), ('cardinal', 'I')):
        struct.pack_into('<' + f, b, K['SI_' + k.upper()], c[k])
    struct.pack_into('<f', b, K['SI_RAIN'] + 4, c['thunder'])
    for k in ('biomesky', 'biomefog', 'waterfog'): struct.pack_into('<4f', b, K['SI_' + k.upper()], *map(float, c[k]), 1)
    return bytes(b)

rgb = lambda x: [F(x >> s & 255) / F(255) for s in (16, 8, 0)]
BASE = dict(dim=0, time=6000, camy=70.0, distance=12, cloudrange=128, miny=-64, flash=0, fogtype=0, flat=0, blind=-2, dark=F(-1),
            boss=ZERO, bossfog=0, spectator=0, fire=0, night=ZERO, vision=ZERO, waterend=F(96), rainfog=ZERO, lightnight=ZERO,
            flicker=ZERO, gamma=F(.5), pulse=ZERO, forwardx=ZERO, noclouds=0, rain=ZERO, thunder=ZERO,
            endlight=ZERO, endflash=ZERO, endx=ZERO, endy=ZERO, cardinal=None,
            biomesky=rgb(0x78a7ff), biomefog=rgb(0xc0d8ff), waterfog=rgb(0x050533))
cases = []
def case(name, **kw):
    c = dict(BASE, **kw)
    if c['cardinal'] is None: c['cardinal'] = int(DIMS[c['dim'] % 3].get('cardinal_light') == 'nether')   # as dimension.s and remote.s set LVL_FLAGS
    cases.append((name, c))
TIMES = dict(noon=6000, dusk=12500, night=13500, midnight=18000, dawn=23000, sunrise=0)
for t, v in TIMES.items():
    for x in (-1, 1): case('%s looking %+d' % (t, x), time=v, forwardx=F(x))
    case(t + ' rain', time=v, rain=ONE, rainfog=ONE)
    case(t + ' thunder', time=v, rain=ONE, thunder=ONE, rainfog=ONE)
    case(t + ' half rain', time=v, rain=F(.5), thunder=F(.2), rainfog=F(.3), forwardx=F(.7))
for i in range(8): case('phase %d' % i, time=18000 + 24000 * i)
case('negative time', time=-5000)
for n, a in (('lava', dict(fogtype=2)), ('lava fire', dict(fogtype=2, fire=1)), ('lava spectator', dict(fogtype=2, spectator=1)),
             ('powder', dict(fogtype=3)), ('water', dict(fogtype=1)), ('water seen', dict(fogtype=1, vision=ONE, lightnight=ONE)),
             ('water half', dict(fogtype=1, vision=F(.6), waterend=F(81.6))), ('blind', dict(blind=-1)), ('blind end', dict(blind=7)),
             ('dark', dict(dark=F(.6), pulse=F(.2), gamma=ZERO)), ('boss', dict(boss=F(.8), bossfog=1)), ('void', dict(camy=-50.0)),
             ('flat', dict(flat=1, camy=-60.0)), ('low', dict(camy=40.0)), ('high', dict(camy=200.0)), ('vision', dict(night=F(.9), lightnight=F(.9), time=18000)),
             ('flash', dict(flash=2, time=18000, rain=ONE, thunder=ONE)), ('near', dict(distance=2, time=23000, forwardx=ONE)), ('far', dict(distance=48)),
             ('nether', dict(dim=1, biomefog=rgb(0x330808))), ('end', dict(dim=2, biomefog=rgb(0xa080a0))), ('end water', dict(dim=2, fogtype=1)),
             ('end flash', dict(dim=2, endlight=F(.7), endflash=F(.7), endx=F(-31.5), endy=F(77.25))),
             ('end flash, boss', dict(dim=2, endlight=ONE, endflash=ONE, endx=F(5), endy=F(-170), bossfog=1, boss=F(.4))),
             ('end flash hidden', dict(dim=2, endflash=F(.5), endx=F(-60), endy=F(3))), ('end flash weak', dict(dim=2, endlight=F(9e-6), endflash=F(9e-6))),
             ('no clouds', dict(noclouds=1)), ('gamma 1', dict(gamma=ONE, time=18000)), ('other', dict(dim=3)),
             ('other as nether', dict(dim=3, cardinal=1)), ('nether as others', dict(dim=1, cardinal=0))):
    case(n, **a)
R = random.Random(26)
f = lambda a=0, b=1: F(R.uniform(a, b))
for i in range(300):
    rain = R.choice([ZERO, ONE, f()])
    case('random %d' % i, time=R.randrange(0, 240000), forwardx=f(-1, 1), rain=rain, thunder=rain * R.choice([ZERO, ONE, f()]), rainfog=f(),
         camy=R.uniform(-80, 260), distance=R.randrange(2, 40), fogtype=R.choice([0, 0, 0, 1, 2, 3]), blind=R.choice([-2, -2, -2, -1, R.randrange(40)]),
         dark=R.choice([F(-1), F(-1), f()]), boss=R.choice([ZERO, f()]), bossfog=R.randrange(8) == 0, night=R.choice([ZERO, f()]), lightnight=R.choice([ZERO, f()]),
         vision=f(), flicker=f(-.05, .05), gamma=f(), pulse=R.choice([ZERO, f(0, .4)]), flash=R.choice([0, 0, 2]), dim=R.choice([0, 0, 0, 0, 1, 2]),
         biomesky=[f(), f(), f()], biomefog=[f(), f(), f()], waterfog=[f(), f(), f()])
for i in range(60):
    v = f()
    case('end %d' % i, dim=2, endflash=v, endlight=v if i % 3 else ZERO, endx=f(-60, 10), endy=f(-180, 180), bossfog=i % 7 == 0,
         boss=R.choice([ZERO, f()]), gamma=f(), lightnight=R.choice([ZERO, f()]), biomefog=[f(), f(), f()], fogtype=R.choice([0, 0, 0, 1]))

# ---- stars.rs star_triangles, with java.util.Random
class Rng:
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
    def next(s, b): s.s = (s.s * 0x5DEECE66D + 11) & (1 << 48) - 1; return s.s >> 48 - b
    def f(s): return F(s.next(24)) * F(2 ** -24)
    def d(s): a = s.next(26); return ((a << 27) + s.next(27)) * 2 ** -53
    def bound(s, n):
        if n & n - 1 == 0: return n * s.next(31) >> 31
        while True:
            b = s.next(31); v = b % n
            if b - v + n - 1 < 1 << 31: return v
# ---- end.rs EndFlash::tick: 24000 ticks from 0, 1500 before 0, then a jump, and a clock that stands
def flashes():
    seed, now, old, out = None, ZERO, ZERO, b''
    for t in list(range(24000)) + list(range(-1500, 0)) + [10 ** 12 + i for i in range(1300)] + [777] * 5:
        if seed != t // 600:
            seed = t // 600; r = Rng(seed & (1 << 64) - 1); r.f()
            off = r.bound(201); dur = r.bound(min(380, 600 - off) - 100 + 1) + 100
            x = r.f() * F(70) - F(60); y = r.f() * F(360) - F(180)
        old, t6 = now, t % 600
        now = sin(F(t6 - off) * F(math.pi) / F(dur)) if off <= t6 <= off + dur else ZERO
        out += struct.pack('<qii4fI4x', t, off, dur, old, now, x, y, int(now > 0 and old <= 0))
    return out
def stars():
    r, out = Rng(10842), []
    dot = lambda a, b: a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
    cross = lambda a, b: [a[1] * b[2] - b[1] * a[2], a[2] * b[0] - b[2] * a[0], a[0] * b[1] - b[0] * a[1]]
    def norm(v): q = ONE / np.sqrt(dot(v, v)); return [c * q for c in v]
    for _ in range(1500):
        v = [r.f() * F(2) - ONE for _ in range(3)]
        size = F(.15) + r.f() * F(.1)
        l = dot(v, v)
        if l <= F(.010000001) or l >= 1: continue
        c = [k * F(100) for k in norm(v)]
        z = F(r.d() * math.tau)
        fw = [-k for k in norm(c)]
        right = norm(cross([ZERO, ONE, ZERO], fw)); up = cross(fw, right)
        s, k = sin(-z), cos(-z)
        r2 = [(a * k + b * s) * size for a, b in zip(right, up)]
        u2 = [(b * k - a * s) * size for a, b in zip(right, up)]
        for a, b in ((1, -1), (1, 1), (-1, 1), (-1, -1)):
            for i in range(3): out.append(c[i] + r2[i] * F(a) + u2[i] * F(b))
    return out

st = stars()
with open('build/t_sky/ref.bin', 'wb') as out:
    out.write(struct.pack('<4I', len(cases), K['SI_SIZE'], K['SK_SIZE'], len(st) // 12))
    for name, c in cases: out.write(name.encode().ljust(32, b'\0') + pack_in(c) + expected(c))
    out.write(np.array(st, dtype=F).tobytes())
    fl = flashes(); out.write(struct.pack('<Q', len(fl) // 40) + fl)
print(len(cases), 'cases,', len(st) // 12, 'stars')
if '-v' in sys.argv or 1:
    for t in ('noon looking +1', 'dusk looking -1', 'dusk looking +1', 'midnight looking +1', 'dawn looking +1', 'dawn looking -1', 'noon rain', 'noon thunder'):
        sk = expected(next(c for n, c in cases if n == t)); g = lambda k, m: ' '.join('%.3f' % v for v in struct.unpack_from('<%df' % m, sk, K[k]))
        print('%-20s sky %s  fog %s  sunrise %s  factor %s stars %s' % (t, g('SK_COLOR', 3), g('SK_FOG', 3), g('SK_SUNRISE', 4), g('SK_FACTOR', 1), g('SK_STARS', 1)))
