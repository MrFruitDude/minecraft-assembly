#!/usr/bin/env python3
"""A model of how filled maps are painted, written from reference/horizon (game/blocks/maps/mod.rs: update_map, add_decoration,
decoration_rotation, to_nbt), for test/t_maps.s. Colours, fluids and faces come from the exported game data, not from our pack.
  maps_model.py make   writes the world, the maps and what they must look like to build/t_maps/
  maps_model.py check  reads back what the test saved"""
import gzip, json, math, os, random, struct, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'
O = R + 'build/t_maps/'
F = O + 'files/maps/'
MIN = -64


def states():
    e = R + 'build/pack/export/'
    blocks = [b['name'] for b in json.load(open(e + 'core.json'))['blocks']]
    st = json.load(open(e + 'states.json'))
    st = st['states'] if isinstance(st, dict) else st
    return blocks, st


# ------------------------------------------------ NBT
def nbt(v):
    t, x = v
    if t == 1: return struct.pack('>b', x)
    if t == 3: return struct.pack('>i', x)
    if t == 6: return struct.pack('>d', x)
    if t == 7: return struct.pack('>i', len(x)) + bytes(x)
    if t == 8: b = x.encode(); return struct.pack('>H', len(b)) + b
    if t == 9: return struct.pack('>bi', x[0][0] if x else 0, len(x)) + b''.join(nbt(e) for e in x)
    if t == 10: return b''.join(entry(k, e) for k, e in x) + b'\0'
    if t == 11: return struct.pack('>i', len(x)) + struct.pack('>%di' % len(x), *x)
    raise ValueError(t)


def entry(k, v):
    return struct.pack('>bH', v[0], len(k)) + k.encode() + nbt(v)


def read(b):
    p = [0]
    def take(n): p[0] += n; return b[p[0] - n:p[0]]
    def u(f): return struct.unpack(f, take(struct.calcsize(f)))[0]
    def val(t):
        if t in (1, 3, 6): return (t, u({1: '>b', 3: '>i', 6: '>d'}[t]))
        if t == 7: return (t, take(u('>i')))
        if t == 8: return (t, take(u('>H')).decode())
        if t == 9: e = u('>b'); return (t, [val(e) for _ in range(u('>i'))])
        if t == 10:
            o = []
            while (e := u('>b')): k = take(u('>H')).decode(); o.append((k, val(e)))
            return (t, o)
        if t == 11: n = u('>i'); return (t, [u('>i') for _ in range(n)])
        raise ValueError(t)
    t = u('>b'); take(u('>H')); v = val(t); assert p[0] == len(b)
    return v


# ------------------------------------------------ the world
class World:
    def __init__(s):
        s.blocks, s.st = states()
        first = {}
        for i, x in enumerate(s.st): first.setdefault(s.blocks[x['block']], []).append(i)
        s.first = first
        def pick(name, f=lambda x: True): return next(i for i in first['minecraft:' + name] if f(s.st[i]))
        dry = lambda x: x['fluid'] == 'empty'
        g = s.g = {k: pick(k, dry) for k in ('stone', 'dirt', 'grass_block', 'sand', 'gravel', 'glass', 'oak_leaves', 'snow', 'ice', 'oak_log',
                                              'short_grass', 'torch', 'bedrock', 'red_wool', 'lily_pad', 'barrier')}
        g['water'] = pick('water'); g['lava'] = pick('lava')
        wet = lambda x: x['fluid'] == 'water'
        g['wet_slab'] = pick('oak_slab', lambda x: wet(x) and not x['full'] >> 1 & 1)
        g['wet_slab_top'] = pick('oak_slab', lambda x: wet(x) and x['full'] >> 1 & 1)
        rnd = random.Random(26)
        s.cols, s.chunks = {}, {}
        for cx in range(-10, 11):
            for cz in range(-10, 11):
                k = rnd.random()
                if k < .06: continue
                s.chunks[cx, cz] = 1 if k < .08 else 2           # there, but not generated yet
                for x in range(16):
                    for z in range(16): s.cols[cx * 16 + x, cz * 16 + z] = s.column(rnd, cx * 16 + x, cz * 16 + z, k)
        s.memo = {}

    def column(s, r, x, z, k):
        g = s.g
        if k > .97: return []                                    # an empty chunk
        h = int(20 + 14 * math.sin(x / 19) * math.cos(z / 23) + 3 * math.sin((x + z) / 5))
        w = r.random()
        if w < .01: return []
        if w < .015: return [(MIN, MIN, g['red_wool'])]
        if w < .02: return [(MIN, 5, g['glass'])]
        if w < .025: return [(MIN, MIN, g['water'])]
        if w < .03: return [(MIN, 9, g['water'])]
        c = [(MIN, h - 4, g['stone']), (h - 3, h, g['grass_block'] if h > 14 else g['sand'])]
        if h < 14:
            top = 14
            c.append((h + 1, top, g['lava'] if (x // 16 + z // 16) % 7 == 0 else g['water']))
            if w < .2: c.append((top + 1, top + 1, g['ice']))
            elif w < .3: c[-1:] = [(h + 1, top - 1, g['water']), (top, top, g['wet_slab'])] if h + 1 < top else c[-1:]
            elif w < .4: c[-1:] = [(h + 1, top - 1, g['water']), (top, top, g['wet_slab_top'])] if h + 1 < top else c[-1:]
            elif w < .45: c.append((top + 1, top + 1, g['lily_pad']))
        elif w < .2: c.append((h + 1, h + 1, g['short_grass']))
        elif w < .3: c.append((h + 1, h + 1, g['snow']))
        elif w < .4: c += [(h + 1, h + 4, g['oak_log']), (h + 5, h + 6, g['oak_leaves'])]
        elif w < .45: c += [(h + 3, h + 3, g['glass']), (h + 5, h + 5, g['torch'])]
        elif w < .5: c.append((h + 9, h + 9, g['barrier']))
        return c

    def block(s, x, y, z):
        for a, b, st in s.cols.get((x, z), ()):
            if a <= y <= b: return st
        return 0

    def color(s, name): return s.st[s.first['minecraft:' + name][0]]['map']

    def look(s, x, z, miny):
        """update_map's inner part: colour, y, water depth of one column"""
        if (x, z, miny) in s.memo: return s.memo[x, z, miny]
        air = lambda st: s.blocks[s.st[st]['block']] in ('minecraft:air', 'minecraft:cave_air', 'minecraft:void_air')
        y, depth = miny, 0
        for a, b, st in s.cols.get((x, z), ()):
            if b >= miny and not air(st): y = max(y, b + 1)
        if y <= miny: c = s.color('bedrock')
        else:
            while True:
                y -= 1
                st = s.block(x, y, z)
                if s.st[st]['map'] != 0 or y <= miny: break
            f = s.st[st]
            if y > miny and f['fluid'] != 'empty':
                solid = y - 1
                while True:
                    below = s.st[s.block(x, solid, z)]
                    solid -= 1; depth += 1
                    if solid <= miny or below['fluid'] == 'empty': break
                if f['full'] >> 1 & 1 == 0: f = s.st[s.first['minecraft:' + f['fluid'].replace('flowing_', '')][0]]
            c = f['map']
        s.memo[x, z, miny] = c, y, depth
        return c, y, depth


def i32(v): return (v + 2**31) % 2**32 - 2**31
def tdiv(a, b): return int(a / b) if abs(a) < 2**50 else 0


class Map:
    def __init__(m, w, cx, cz, scale, dim, colors=None, locked=False, unlimited=False):
        m.w, m.c, m.s, m.dim, m.locked, m.unlimited = w, (cx, cz), scale, dim, locked, unlimited
        m.px = bytearray(colors or 16384); m.step = 0

    def tick(m, dim, ceiling, miny, x, z):
        if m.locked or m.dim != dim: return
        w, scale = m.w, 1 << m.s
        cx, cz = m.c
        px = tdiv(math.floor(x - cx), scale) + 64
        pz = tdiv(math.floor(z - cz), scale) + 64
        radius = 128 // scale
        if ceiling: radius //= 2
        m.step += 1
        consecutive = False
        for ix in range(px - radius + 1, px + radius):
            if (ix & 15) != (m.step & 15) and not consecutive: continue
            consecutive = False
            prev, changes = 0.0, []
            for iy in range(pz - radius - 1, pz + radius):
                if not 0 <= ix < 128 or not -1 <= iy < 128: continue
                d2 = (ix - px)**2 + (iy - pz)**2
                dither = d2 > (radius - 2)**2
                bx, bz = (tdiv(cx, scale) + ix - 64) * scale, (tdiv(cz, scale) + iy - 64) * scale
                if w.chunks.get((bx >> 4, bz >> 4)) != 2: continue
                counts, depth, height = {}, 0, 0.0
                if ceiling:
                    n = i32(bx + i32(bz * 231871))
                    n = i32(i32(i32(n * n) * 31287121) + i32(n * 11))
                    if n >> 20 & 1 == 0: counts[w.color('dirt')] = 10
                    else: counts[w.color('stone')] = 100
                    height = 100.0
                else:
                    for dx in range(scale):
                        for dz in range(scale):
                            c, y, d = w.look(bx + dx, bz + dz, miny)
                            depth += d
                            height += y / (scale * scale)
                            counts[c] = counts.get(c, 0) + 1
                depth //= scale * scale
                best = max(counts, key=lambda c: counts[c])      # the first of equals, as the fold
                parity = float((ix + iy) & 1)
                if best == 12:
                    diff = depth * 0.1 + parity * 0.2
                    b = 2 if diff < 0.5 else 0 if diff > 0.9 else 1
                else:
                    diff = (height - prev) * 4.0 / (scale + 4) + (parity - 0.5) * 0.4
                    b = 2 if diff > 0.6 else 0 if diff < -0.6 else 1
                prev = height
                if iy >= 0 and d2 < radius * radius and (not dither or (ix + iy) & 1): changes.append((ix, iy, best << 2 | b))
            for x_, y_, c in changes:
                if m.px[x_ + y_ * 128] != c: m.px[x_ + y_ * 128] = c; consecutive = True

    def player(m, dim, x, z, yaw, time):
        """type, x, z, rotation of the player's arrow, or None"""
        if m.dim != dim: return None
        f = lambda v: struct.unpack('f', struct.pack('f', v))[0]
        s = float(1 << m.s)
        dx, dz = f(f(x - m.c[0]) / s), f(f(z - m.c[1]) / s)
        if -63 <= dx <= 63 and -63 <= dz <= 63: t = 0
        elif abs(dx) < 320 and abs(dz) < 320: t = 6
        elif m.unlimited: t = 7
        else: return None
        def clamp(d): return -128 if d <= -63 else 127 if d >= 63 else int(f(f(d * 2) + 0.5))
        if m.dim == 1:
            q = tdiv(time, 10); r = i32(i32(i32(q * q) * 34187121) + i32(q * 121)) >> 15 & 15
        else: r = int((yaw - 8.0 if yaw < 0 else yaw + 8.0) * 16.0 / 360.0) & 15
        return t, clamp(dx), clamp(dz), r


DIMS = ['minecraft:overworld', 'minecraft:the_nether', 'minecraft:the_end']
BANNERS = (9, [(10, [('pos', (11, [40, 20, 30])), ('color', (8, 'red')), ('name', (8, 'Home'))]),
               (10, [('pos', (11, [-50, 20, 10])), ('color', (8, 'light_blue'))]),
               (10, [('pos', (11, [5000, 20, 10])), ('color', (8, 'black')), ('name', (10, [('text', (8, 'a')), ('bold', (1, 1))]))])])
FRAMES = (9, [(10, [('pos', (11, [12, 70, -9])), ('rotation', (3, 270)), ('entity_id', (3, 77))])])


def cases():
    r = random.Random(5)
    out = []
    #      dim ceil dmin  cx   cz scale ticks  px     pz    vx   vz  yaw  vyaw  time
    out.append((0, 0, MIN, 0, 0, 0, 40, 3.5, -7.25, .3, .1, 10., 7., 100))
    out.append((0, 0, MIN, 64, -64, 1, 40, -20.5, 11.5, -.4, .9, -170., 9.5, 5))
    out.append((0, 0, MIN, 192, 192, 2, 35, 10.1, 20.9, 1.3, 0., 359., 1., 5))
    out.append((0, 0, MIN, 448, 448, 3, 35, -31.1, -90.2, .9, .3, 721., -30., 5))
    out.append((0, 0, MIN, 960, 960, 4, 35, 0., 0., .1, .1, 0., 0., 5))
    out.append((0, 0, MIN, 5, -3, 2, 20, -4.5, 2.5, 0., 0., 90., 0., 5))          # not on the grid
    out.append((1, 1, 0, 0, 0, 0, 40, 30.5, 2.5, .2, -.2, 90., 0., 123456789))
    out.append((1, 1, 0, 64, 64, 1, 20, 30.5, 2.5, .2, -.2, 90., 0., -987654))
    out.append((2, 0, 0, 0, 0, 0, 20, 12.5, 2.5, .2, -.2, 90., 0., 7))
    out.append((0, 0, MIN, 0, 0, 0, 5, 63.0, -63.01, 0., 0., 188., 0., 7))        # at the rim
    out.append((0, 0, MIN, 0, 0, 0, 5, 319.9, 100., .06, 0., 188., 0., 7))        # off the map, then gone
    return out


def dat(m, extra):
    d = [('dimension', (8, DIMS[m.dim])), ('xCenter', (3, m.c[0])), ('zCenter', (3, m.c[1])), ('colors', (7, bytes(m.px)))]
    if m.s: d.append(('scale', (1, m.s)))
    if m.locked: d.append(('locked', (1, 1)))
    if m.unlimited: d.append(('unlimitedTracking', (1, 1)))
    return (10, [('data', (10, d + extra)), ('DataVersion', (3, 5141))])


def more(i, seen=False):
    # t_maps.s uses the first banner twice, which puts it last; the second is not in the world, so its marker goes as soon as its column is looked at
    if i == 1: return [('banners', (9, BANNERS[1][::-2]) if seen else BANNERS), ('frames', FRAMES)]
    if i == 2: return [('horizon_mod_data', (10, [('a:b', (10, [('n', (3, 4))]))]))]
    return []


def make():
    w = World()
    os.makedirs(F, exist_ok=True)
    for f in os.listdir(F): os.unlink(F + f)
    b = bytearray(struct.pack('<i', len(w.chunks)))
    for (cx, cz), st in w.chunks.items():
        b += struct.pack('<3i', cx, cz, st)
        for z in range(16):
            for x in range(16):
                c = w.cols[cx * 16 + x, cz * 16 + z]
                b += struct.pack('<h', len(c)) + b''.join(struct.pack('<2hH', *q) for q in c)
    open(O + 'world.bin', 'wb').write(b)
    cs, ex = bytearray(), bytearray()
    used = set()
    final = {}
    for i, (dim, ceil, dmin, cx, cz, sc, n, x, z, vx, vz, yaw, vy, t) in enumerate(cases()):
        m = Map(w, cx, cz, sc, dim, unlimited=i == 3)
        open(F + '%d.dat' % i, 'wb').write(gzip.compress(entry('', dat(m, more(i)))))
        cs += struct.pack('<8i4d2fq', i, dim, ceil, dmin, n, 0, 0, 0, x, z, vx, vz, yaw, vy, t)
        for _ in range(n):
            at = m.player(dim, x, z, yaw, t); m.tick(dim, ceil, dmin, x, z)
            x += vx; z += vz; yaw += vy; t += 1
        used |= set(c >> 2 for c in m.px)
        ex += m.px + (struct.pack('<BbbB', *at) if at else b'\xff' * 4)
        final[i] = dat(m, more(i, True))
    open(F + 'last_id.dat', 'wb').write(gzip.compress(entry('', (10, [('data', (10, [('map', (3, 10))])), ('DataVersion', (3, 5141))]))))
    open(O + 'cases.bin', 'wb').write(struct.pack('<i', len(cases())) + cs)
    open(O + 'expect.bin', 'wb').write(ex)
    open(O + 'final.txt', 'w').write(repr(final))
    print(len(w.chunks), 'chunks,', len(cases()), 'maps, colours', sorted(used), 'pixels painted', sum(1 for c in ex if c))


def check():
    import ast
    final = ast.literal_eval(open(O + 'final.txt').read())
    bad = 0
    for i, want in final.items():
        got = read(gzip.decompress(open(F + '%d.dat' % i, 'rb').read()))
        a = dict(want[1])['data'][1]; b = dict(got[1])['data'][1]
        if a != b or dict(got[1])['DataVersion'] != (3, 5141):
            bad += 1
            print('map', i, 'differs:', [(v, dict(b).get(k)) for k, v in a if k != 'colors' and dict(b).get(k) != v], [k for k, v in a if dict(b).get(k) != v], [k for k, _ in b])
    last = read(gzip.decompress(open(F + 'last_id.dat', 'rb').read()))
    if dict(dict(last[1])['data'][1])['map'] != (3, 15): bad += 1               # t_maps.s makes five
    print('files:', len(final), 'read back,', bad, 'wrong; last number', dict(dict(last[1])['data'][1])['map'][1])
    return bad != 0


if __name__ == '__main__': sys.exit(make() if sys.argv[1] == 'make' else check())
