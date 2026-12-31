#!/usr/bin/env python3
"""A second port of Horizon's path.rs, written from the Rust and not from src/path.s, for test/t_path.s.

Writes path_states.bin, path_terrain.bin and path_cases.bin in the format of docs/oracle/path.md to the folder
given. It agrees with Horizon only as far as both ports read the Rust the same way: Horizon's own files, once
they exist in build/fixtures2, are the proof. Reads build/pack/export (written by tools/pack/build.sh).
Usage: python3 -I test/path_ref.py build/t_path [terrains]
"""
import json, math, os, random, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAMES = ('Blocked Open Walkable WalkableDoor Trapdoor PowderSnow OnTopOfPowderSnow Fence Lava Water WaterBorder Rail '
         'UnpassableRail FireInNeighbor Fire DamagingInNeighbor Damaging DoorOpen DoorWoodClosed DoorIronClosed Breach '
         'Leaves StickyHoney Cocoa DamageCautious OnTopOfTrapdoor BigMobsCloseToDanger').split()
for _i, _n in enumerate(NAMES):
    globals()['T_' + _n] = _i
MALUS = [0.0] * 27
for _n in 'Blocked PowderSnow Fence Lava UnpassableRail Damaging DoorWoodClosed DoorIronClosed Leaves'.split():
    MALUS[NAMES.index(_n)] = -1.0
for _n in 'Water WaterBorder FireInNeighbor DamagingInNeighbor StickyHoney'.split():
    MALUS[NAMES.index(_n)] = 8.0
MALUS[T_Fire], MALUS[T_Breach], MALUS[T_BigMobsCloseToDanger] = 16.0, 4.0, 4.0
WALK, SWIM, FLY, AMPHI = 0, 2, 3, 4
LAND, WATERP, AIRP = 1, 2, 4
FMAX = struct.unpack('<f', b'\xff\xff\x7f\x7f')[0]


def f32(v):
    return struct.unpack('<f', struct.pack('<f', v))[0]


class LegacyRandom:
    """java.util.Random, crates/horizon-core/src/random"""
    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & ((1 << 48) - 1)

    def bits(self, n):
        self.s = (self.s * 0x5DEECE66D + 11) & ((1 << 48) - 1)
        v = self.s >> (48 - n)
        return v - (1 << n) if n == 32 and v >> 31 else v

    def bound(self, n):
        if n & (n - 1) == 0:
            return (n * self.bits(31)) >> 31
        while True:
            u = self.bits(31)
            r = u % n
            if u - r + (n - 1) < 1 << 31:
                return r

    def long(self):
        a = self.bits(32)
        v = ((a << 32) + self.bits(32)) & ((1 << 64) - 1)
        return v - (1 << 64) if v >> 63 else v


class States:
    def __init__(self):
        with open(os.path.join(ROOT, 'build/pack/export/states.json')) as f:
            states = json.load(f)
        with open(os.path.join(ROOT, 'build/pack/export/core.json')) as f:
            core = json.load(f)
        blocks, shapes = core['blocks'], core['shapes']
        self.tags = self.load_tags(core)
        self.type, self.flags, self.top, self.fluid, self.air, self.adj, self.shape, self.name = ([] for _ in range(8))
        self.first = {b['name']: b['first'] for b in blocks}
        self.blocks = {b['name']: b for b in blocks}
        for s in states:
            b = blocks[s['block']]
            name = b['name'][10:]
            props = {p['name']: p['values'][v] for p, v in zip(b['props'], s['v'])} if b['props'] else {}
            air = bool(s['f'] & 2048)
            pf = (s['x'] >> 4) & 7
            t = self.classify(name, b['class'], props, s, air, pf)
            boxes = shapes[s['coll']]
            self.type.append(t)
            self.flags.append(pf)
            self.top.append(f32(max((q[4] for q in boxes), default=0.0)))
            self.fluid.append(s['fluid'])
            self.air.append(air)
            self.shape.append(boxes)
            self.name.append(name)
            burning = self.burning(name, s)
            adj = None
            if name == 'sweet_berry_bush':
                adj = T_DamagingInNeighbor
            elif burning:
                adj = T_FireInNeighbor
            elif t == T_Damaging:
                adj = T_DamagingInNeighbor
            elif t in (T_Fire, T_Lava):
                adj = T_FireInNeighbor
            elif t == T_Water:
                adj = T_WaterBorder
            elif t == T_DamageCautious:
                adj = T_DamageCautious
            self.adj.append(adj)
        self.large = [any(min(q[:3]) < 0 or max(q[3:]) > 1 for q in boxes) for boxes in self.shape]

    def load_tags(self, core):
        out = {}
        for t in core['tags']:
            name = t['name'].replace('minecraft:', '')
            if t['reg'] == 'minecraft:block' and name in ('trapdoors', 'fire', 'fences', 'walls', 'doors', 'fence_gates'):
                out[name] = {core['blocks'][i]['name'][10:] for i in t['ids']}
        return out

    def burning(self, name, s):
        return (name in self.tags['fire'] or name in ('lava', 'magma_block', 'lava_cauldron')
                or name in ('campfire', 'soul_campfire') and s['light'] > 0)

    def classify(self, name, cls, props, s, air, pf):
        """WalkNodeEvaluator.getPathTypeFromState"""
        if air:
            return T_Open
        if name in self.tags['trapdoors'] or name in ('lily_pad', 'big_dripleaf'):
            return T_Trapdoor
        if name == 'powder_snow':
            return T_PowderSnow
        if name in ('cactus', 'sweet_berry_bush'):
            return T_Damaging
        if name == 'honey_block':
            return T_StickyHoney
        if name == 'cocoa':
            return T_Cocoa
        if name in ('wither_rose', 'pointed_dripstone', 'icicle', 'sulfur_spike'):
            return T_DamageCautious
        if s['fluid'] == 'lava':
            return T_Lava
        if self.burning(name, s):
            return T_Fire
        if cls.endswith('DoorBlock') and not cls.endswith('TrapDoorBlock'):
            if props['open'] == 'true':
                return T_DoorOpen
            return T_DoorIronClosed if name == 'iron_door' else T_DoorWoodClosed
        if cls in ('RailBlock', 'PoweredRailBlock', 'DetectorRailBlock'):
            return T_Rail
        if cls.endswith('LeavesBlock'):
            return T_Leaves
        if name in self.tags['fences'] or name in self.tags['walls'] or cls == 'FenceGateBlock' and props['open'] == 'false':
            return T_Fence
        if not pf & LAND:
            return T_Blocked
        return T_Water if s['fluid'] == 'water' else T_Open

    def find(self, text):
        name, _, rest = text.partition('[')
        b = self.blocks['minecraft:' + name]
        want = dict(kv.split('=') for kv in rest.rstrip(']').split(',')) if rest else {}
        idx = b['default'] - b['first']
        vals, strides, n = [], [], 1
        for p in reversed(b['props']):
            k = len(p['values'])
            vals.append((p, (idx // n) % k, n))
            n *= k
        return b['first'] + sum((p['values'].index(want[p['name']]) if p['name'] in want else v) * st for p, v, st in vals)


class Terrain:
    def __init__(self, cells):
        self.cells = cells              # (x, y, z) -> state
        self.bottom = -64

    def get(self, x, y, z):
        return self.cells.get((x, y, z), 0)


class Node:
    __slots__ = 'x y z heap g h f src closed walked malus kind'.split()

    def __init__(self, x, y, z):
        self.x, self.y, self.z, self.heap = x, y, z, -1
        self.g = self.h = self.f = self.walked = self.malus = 0.0
        self.src, self.closed, self.kind = None, False, T_Blocked

    def dist(self, x, y, z):
        dx, dy, dz = f32(x - self.x), f32(y - self.y), f32(z - self.z)
        return f32(math.sqrt(f32(f32(f32(dx * dx) + f32(dy * dy)) + f32(dz * dz))))

    def dist_xz(self, x, z):
        dx, dz = f32(x - self.x), f32(z - self.z)
        return f32(math.sqrt(f32(f32(dx * dx) + f32(dz * dz))))

    def manhattan(self, p):
        return abs(p[0] - self.x) + abs(p[1] - self.y) + abs(p[2] - self.z)


class Heap:
    def __init__(self):
        self.a = []

    def up(self, i):
        a, n = self.a, self.a[i]
        while i > 0:
            p = (i - 1) >> 1
            if n.f >= a[p].f:
                break
            a[i] = a[p]
            a[i].heap = i
            i = p
        a[i] = n
        n.heap = i

    def down(self, i):
        a, n = self.a, self.a[i]
        while True:
            left = 1 + 2 * i
            if left >= len(a):
                break
            right = left + 1
            rc = a[right].f if right < len(a) else math.inf
            if a[left].f < rc:
                c = left
            else:
                c = right
            if (a[left].f if c == left else rc) >= n.f:
                break
            a[i] = a[c]
            a[i].heap = i
            i = c
        a[i] = n
        n.heap = i

    def insert(self, n):
        self.a.append(n)
        n.heap = len(self.a) - 1
        self.up(n.heap)

    def pop(self):
        top = self.a[0]
        last = self.a.pop()
        if self.a:
            self.a[0] = last
            last.heap = 0
            self.down(0)
        top.heap = -1
        return top

    def change(self, n, cost):
        old, n.f = n.f, cost
        self.up(n.heap) if cost < old else self.down(n.heap)


def fl(v):
    return math.floor(v)


class Finder:
    def __init__(self, st, w, c):
        self.st, self.w, self.c = st, w, c
        self.kind = c['kind']
        self.types, self.statics, self.nodes = {}, {}, {}
        self.width, self.height = c['width'], c['height']
        self.ew, self.eh = fl(f32(self.width + 1.0)), fl(f32(self.height + 1.0))
        self.malus = list(MALUS)
        for t, v in c.get('malus', ()):
            self.malus[NAMES.index(t)] = v
        if not math.isnan(c['water_malus']):
            self.malus[T_Water] = c['water_malus']
        if self.kind == AMPHI:
            self.malus[T_Water], self.malus[T_Walkable], self.malus[T_WaterBorder] = 0.0, 6.0, 4.0
        self.pos = c['pos']
        h = self.width / 2.0
        self.lo = [self.pos[0] - h, self.pos[1], self.pos[2] - h]
        self.hi = [self.pos[0] + h, self.pos[1] + self.height, self.pos[2] + h]
        self.blk = tuple(fl(v) for v in self.pos)
        self.rail = None
        self.jump_height = max(c['step'], 1.125)
        self.rng = LegacyRandom(c['seed'])

    def flag(self, bit):
        return bool(self.c['flags'] & bit)

    def raw(self, x, y, z):
        return self.st.type[self.w.get(x, y, z)]

    def fluid(self, x, y, z):
        return self.st.fluid[self.w.get(x, y, z)]

    def near(self, x, y, z, t):
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    if dx or dz:
                        a = self.st.adj[self.w.get(x + dx, y + dy, z + dz)]
                        if a is not None:
                            return a
        return t

    def walk_type(self, x, y, z):
        t = self.raw(x, y, z)
        if t != T_Open or y <= self.w.bottom:
            return t
        b = self.raw(x, y - 1, z)
        if b in (T_Open, T_Water, T_Lava, T_Walkable):
            return T_Open
        if b in (T_Fire, T_Damaging, T_StickyHoney, T_DamageCautious):
            return b
        if b == T_PowderSnow:
            return T_OnTopOfPowderSnow
        if b == T_Trapdoor:
            return T_OnTopOfTrapdoor
        return self.near(x, y, z, T_Walkable)

    def fly_type(self, x, y, z):
        t = self.raw(x, y, z)
        if t == T_Open and y > self.w.bottom:
            b = self.raw(x, y - 1, z)
            if b in (T_Fire, T_Lava):
                t = T_Fire
            elif b in (T_Damaging, T_Cocoa):
                t = b
            elif b == T_Fence:
                t = t if (x, y - 1, z) == self.blk else T_Fence
            elif b in (T_Walkable, T_Open, T_Water):
                t = T_Open
            else:
                t = T_Walkable
        return self.near(x, y, z, t) if t in (T_Walkable, T_Open) else t

    def static(self, x, y, z):
        k = (x, y, z)
        if k not in self.statics:
            self.statics[k] = self.static_now(x, y, z)
        return self.statics[k]

    def static_now(self, x, y, z):
        if self.flag(128):
            home = self.c['home']
            d = sum((a - b) ** 2 for a, b in zip(home, (x, y, z)))
            if d > 1024 and d >= sum((a - b) ** 2 for a, b in zip(home, self.blk)):
                return T_Blocked
        if self.kind == FLY:
            return self.fly_type(x, y, z)
        if self.kind == AMPHI and self.raw(x, y, z) == T_Water:
            for dx, dy, dz in ((0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)):
                if self.raw(x + dx, y + dy, z + dz) == T_Blocked:
                    return T_WaterBorder
            return T_Water
        return self.walk_type(x, y, z)

    def on_rail(self):
        if self.rail is None:
            x, y, z = self.blk
            self.rail = self.static(x, y, z) == T_Rail or self.static(x, y - 1, z) == T_Rail
        return self.rail

    def mob_type(self, x, y, z):
        k = (x, y, z)
        if k not in self.types:
            self.types[k] = self.swim_type(x, y, z) if self.kind == SWIM else self.bb_type(x, y, z)
        return self.types[k]

    def bb_type(self, x, y, z):
        found = set()
        for dx in range(self.ew):
            for dy in range(self.eh):
                for dz in range(self.ew):
                    t = self.static(x + dx, y + dy, z + dz)
                    if t == T_DoorWoodClosed and self.flag(8) and self.flag(16):
                        t = T_WalkableDoor
                    if t == T_DoorOpen and not self.flag(16):
                        t = T_Blocked
                    if t == T_Rail and not self.on_rail():
                        t = T_UnpassableRail
                    found.add(t)
        if len(found) == 1:
            return found.pop()
        for t in (T_Fence, T_UnpassableRail):
            if t in found:
                return t
        high, cost = T_Blocked, self.malus[T_Blocked]
        for t in sorted(found):
            m = self.malus[t]
            if m < 0:
                return t
            if m >= cost:
                high, cost = t, m
        cur = self.static(x, y, z)
        if self.ew > 1:
            if self.malus[cur] < cost and self.malus[T_BigMobsCloseToDanger] < cost:
                return T_BigMobsCloseToDanger
            return high
        if cur == T_Open and high != T_Open and cost == 0:
            return T_Open
        return high

    def swim_type(self, x, y, z):
        for xx in range(x, x + self.ew):
            for yy in range(y, y + self.eh):
                for zz in range(z, z + self.ew):
                    s = self.w.get(xx, yy, zz)
                    if self.st.fluid[s] == 'water':
                        continue
                    if self.st.fluid[s] == 'empty' and self.st.flags[self.w.get(xx, yy - 1, zz)] & WATERP and self.st.air[s]:
                        return T_Breach
                    return T_Blocked
        return T_Water if self.st.flags[self.w.get(x, y, z)] & WATERP else T_Blocked

    def floor(self, x, y, z):
        if (self.flag(4) or self.kind == AMPHI) and self.fluid(x, y, z) == 'water':
            return y + 0.5
        return (y - 1) + self.st.top[self.w.get(x, y - 1, z)]

    def hits(self, b):
        """BlockCollisionScan::any_collision"""
        lo = [fl(b[i] - 1e-7) - 1 for i in range(3)]
        hi = [fl(b[i + 3] + 1e-7) + 1 for i in range(3)]
        for x in range(lo[0], hi[0] + 1):
            for y in range(lo[1], hi[1] + 1):
                for z in range(lo[2], hi[2] + 1):
                    outer = (x in (lo[0], hi[0])) + (y in (lo[1], hi[1])) + (z in (lo[2], hi[2]))
                    s = self.w.get(x, y, z)
                    boxes = self.st.shape[s]
                    if not boxes or outer > 1 or outer == 1 and not self.st.large[s]:
                        continue
                    at = (x, y, z)
                    if boxes == [[0.0, 0.0, 0.0, 1.0, 1.0, 1.0]]:
                        if all(b[i] < at[i] + 1.0 and b[i + 3] > at[i] for i in range(3)):
                            return True
                        continue
                    for q in boxes:
                        if all(min(q[i + 3] + at[i], b[i + 3]) - max(q[i] + at[i], b[i]) > 1e-7 for i in range(3)):
                            return True
        return False

    def node(self, x, y, z):
        k = (x, y, z)
        if k not in self.nodes:
            self.nodes[k] = Node(x, y, z)
        return self.nodes[k]

    def node_max(self, x, y, z, t, cost):
        n = self.node(x, y, z)
        n.kind, n.malus = t, max(n.malus, cost)
        return n

    def node_no(self, x, y, z):
        n = self.node(x, y, z)
        n.kind, n.malus = T_Blocked, -1.0
        return n

    def start_node(self, x, y, z):
        n = self.node(x, y, z)
        n.kind = self.mob_type(x, y, z)
        n.malus = self.malus[n.kind]
        return n

    def can_start(self, x, y, z):
        t = self.mob_type(x, y, z)
        return self.malus[t] >= 0 and (self.kind == FLY or t != T_Open)

    def corners(self, y):
        for x in (self.lo[0], self.hi[0]):
            for z in (self.lo[2], self.hi[2]):
                if self.can_start(fl(x), y, fl(z)):
                    return fl(x), y, fl(z)

    def start(self):
        p, lo, hi = self.pos, self.lo, self.hi
        if self.kind == SWIM:
            return self.node(fl(lo[0]), fl(lo[1] + 0.5), fl(lo[2]))
        if self.kind == AMPHI and self.flag(2):
            return self.start_node(fl(lo[0]), fl(lo[1] + 0.5), fl(lo[2]))
        bx, bz = fl(p[0]), fl(p[2])
        if self.kind == FLY:
            if self.flag(4) and self.flag(2):
                y = fl(p[1])
                while self.st.name[self.w.get(bx, y, bz)] == 'water':
                    y += 1
            else:
                y = fl(p[1] + 0.5)
            if not self.can_start(bx, y, bz):
                c = self.fly_candidate()
                if c:
                    return self.start_node(*c)
            return self.start_node(bx, y, bz)
        y = fl(p[1])
        fluid = self.fluid(bx, y, bz)
        if self.flag(64) and fluid == 'lava' or self.flag(4) and fluid == 'water':
            while self.fluid(bx, y, bz) == fluid:
                y += 1
            y -= 1
        elif self.flag(1):
            y = fl(p[1] + 0.5)
        else:
            yy = fl(p[1] + 1.0)
            while yy > self.w.bottom:
                y = yy
                yy -= 1
                s = self.w.get(bx, yy, bz)
                if not self.st.air[s] and not self.st.flags[s] & LAND:
                    break
        if not self.can_start(bx, y, bz):
            c = self.corners(y)
            if c:
                return self.start_node(*c)
        return self.start_node(bx, y, bz)

    def fly_candidate(self):
        side = [h - l for h, l in zip(self.hi, self.lo)]
        if (side[0] + side[1] + side[2]) / 3.0 >= 1.0:
            return self.corners(fl(self.pos[1]))
        pad = [max(f32(1.1) - s, 0.0) for s in side]
        lo = [fl(l - p) for l, p in zip(self.lo, pad)]
        hi = [fl(h + p) for h, p in zip(self.hi, pad)]
        for _ in range(10):
            c = tuple(l + self.rng.bound(h - l + 1) for l, h in zip(lo, hi))
            if self.can_start(*c):
                return c

    def reach(self, n):
        lo, hi, p = self.lo, self.hi, self.pos
        side = [h - l for h, l in zip(hi, lo)]
        size = (side[0] + side[1] + side[2]) / 3.0
        d = [float(v) - p[i] + side[i] / 2.0 for i, v in enumerate((n.x, n.y, n.z))]
        length = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
        steps = int(max(math.ceil(length / size), 1.0))
        d = [v / steps for v in d]
        b = lo + hi
        for _ in range(steps):
            b = [v + d[i % 3] for i, v in enumerate(b)]
            if self.hits(b):
                return False
        return True

    PARTIAL = (T_Fence, T_DoorWoodClosed, T_DoorIronClosed)

    def accept(self, x, y, z, jump, height, d, cur):
        if self.floor(x, y, z) - height > self.jump_height:
            return None
        t = self.mob_type(x, y, z)
        cost, best = self.malus[t], None
        if cost >= 0:
            best = self.node_max(x, y, z, t, cost)
        if cur in self.PARTIAL and best and best.malus >= 0 and not self.reach(best):
            best = None
        amphi = self.kind == AMPHI
        if t == T_Walkable or amphi and t == T_Water:
            return best
        if ((best is None or best.malus < 0) and jump > 0 and (t != T_Fence or self.flag(32))
                and t not in (T_UnpassableRail, T_Trapdoor, T_PowderSnow)):
            return self.jump_on(x, y, z, jump, height, d, cur)
        if not amphi and t == T_Water and not self.flag(4):
            yy = y - 1
            while yy > self.w.bottom:
                t = self.mob_type(x, yy, z)
                if t != T_Water:
                    return best
                best = self.node_max(x, yy, z, t, self.malus[t])
                yy -= 1
            return best
        if t == T_Open:
            for yy in range(y - 1, self.w.bottom - 1, -1):
                if y - yy > self.c['fall']:
                    return self.node_no(x, yy, z)
                t = self.mob_type(x, yy, z)
                if t != T_Open:
                    if self.malus[t] >= 0:
                        return self.node_max(x, yy, z, t, self.malus[t])
                    return self.node_no(x, yy, z)
            return self.node_no(x, y, z)
        if t in self.PARTIAL and best is None:
            best = self.node(x, y, z)
            best.closed, best.kind, best.malus = True, t, MALUS[t]
        return best

    def jump_on(self, x, y, z, jump, height, d, cur):
        n = self.accept(x, y + 1, z, jump - 1, height, d, cur)
        if n is None or self.width >= 1.0 or n.kind not in (T_Open, T_Walkable):
            return n
        cx, cz, half = (x - d[0]) + 0.5, (z - d[1]) + 0.5, self.width / 2.0
        y0 = self.floor(fl(cx), y + 1, fl(cz)) + 0.001
        y1 = self.height + self.floor(n.x, n.y, n.z) - 0.002
        b = [cx - half, min(y0, y1), cz - half, cx + half, max(y0, y1), cz + half]
        return None if self.hits(b) else n

    def valid(self, n, cur):
        return n is not None and not n.closed and (n.malus >= 0 or cur.malus < 0)

    def walk_neighbors(self, p):
        out = []
        above = self.mob_type(p.x, p.y + 1, p.z)
        cur = self.mob_type(p.x, p.y, p.z)
        jump = fl(max(self.c['step'], 1.0)) if self.malus[above] >= 0 and cur != T_StickyHoney else 0
        height = self.floor(p.x, p.y, p.z)
        dirs = ((0, -1), (1, 0), (0, 1), (-1, 0))
        side = []
        for d in dirs:
            n = self.accept(p.x + d[0], p.y, p.z + d[1], jump, height, d, cur)
            side.append(n)
            if self.valid(n, p):
                out.append(n)
        for i, d in enumerate(dirs):
            a, b, e = side[i], side[(i + 1) % 4], dirs[(i + 1) % 4]
            if a is None or b is None or a.y > p.y or b.y > p.y or T_WalkableDoor in (a.kind, b.kind):
                continue
            if self.width > 1 and (a.malus > 0 or b.malus > 0):
                continue
            posts = a.kind == T_Fence and b.kind == T_Fence and self.width < 0.5
            if not all(n.y < p.y or n.malus >= 0 or posts for n in (a, b)):
                continue
            n = self.accept(p.x + d[0] + e[0], p.y, p.z + d[1] + e[1], jump, height, d, cur)
            if n is not None and not n.closed and n.kind != T_WalkableDoor and n.malus >= 0:
                out.append(n)
        if self.kind == AMPHI:
            up = self.accept(p.x, p.y + 1, p.z, max(jump - 1, 0), height, (0, 0), cur)
            down = self.accept(p.x, p.y - 1, p.z, jump, height, (0, 0), cur)
            if self.valid(up, p) and up.kind == T_Water:
                out.append(up)
            if self.valid(down, p) and down.kind == T_Water and cur != T_Trapdoor:
                out.append(down)
            if self.flag(1024):
                for n in out:
                    if n.kind == T_Water and n.y < 63 - 10:
                        n.malus = f32(n.malus + 1.0)
        return out

    def swim_accept(self, x, y, z):
        t = self.mob_type(x, y, z)
        if (t == T_Water or t == T_Breach and self.flag(512)) and self.malus[t] >= 0:
            n = self.node_max(x, y, z, t, self.malus[t])
            if self.fluid(x, y, z) == 'empty':
                n.malus = f32(n.malus + 8.0)
            return n

    def swim_neighbors(self, p):
        out, got = [], {}
        for d in ((0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)):
            got[d] = n = self.swim_accept(p.x + d[0], p.y + d[1], p.z + d[2])
            if n and not n.closed:
                out.append(n)
        ring = ((0, 0, -1), (1, 0, 0), (0, 0, 1), (-1, 0, 0))
        for i in range(4):
            a, b = ring[i], ring[(i + 1) % 4]
            if got[a] and got[b]:
                n = self.swim_accept(p.x + a[0] + b[0], p.y, p.z + a[2] + b[2])
                if n and not n.closed:
                    out.append(n)
        return out

    def fly_neighbors(self, p):
        out, got = [], {}

        def look(d, need):
            t = self.mob_type(p.x + d[0], p.y + d[1], p.z + d[2])
            n = None
            if self.malus[t] >= 0:
                n = self.node_max(p.x + d[0], p.y + d[1], p.z + d[2], t, self.malus[t])
                if t == T_Walkable:
                    n.malus = f32(n.malus + 1.0)
            got[d] = n
            if n and not n.closed and all(got[k] for k in need):
                out.append(n)
        S, W, E, N, U, D = (0, 0, 1), (-1, 0, 0), (1, 0, 0), (0, 0, -1), (0, 1, 0), (0, -1, 0)

        def plus(*v):
            return tuple(map(sum, zip(*v)))
        for d in (S, W, E, N, U, D):
            look(d, ())
        for v in (U, D):
            for d in (S, W, E, N):
                look(plus(d, v), (d, v))
        pairs = ((N, E), (S, E), (N, W), (S, W))
        for a, b in pairs:
            look(plus(a, b), (a, b))
        for v in (U, D):
            for a, b in pairs:
                look(plus(a, b, v), (plus(a, b), a, b, v, plus(a, v), plus(b, v)))
        return out

    def best_h(self, n, targets):
        best = FMAX
        for t in targets:
            h = n.dist(*t['pos'])
            if h < t['h']:
                t['h'], t['best'] = h, n
            best = min(best, h)
        return best

    def find(self):
        c = self.c
        src = self.start()
        self.started = (src.x, src.y, src.z)
        targets = [{'pos': tuple(p), 'h': FMAX, 'best': None, 'hit': False} for p in c['targets']]
        src.g = 0.0
        src.h = src.f = self.best_h(src, targets)
        heap = Heap()
        heap.insert(src)
        count = 0
        step = {SWIM: self.swim_neighbors, FLY: self.fly_neighbors}.get(self.kind, self.walk_neighbors)
        while heap.a:
            count += 1
            if count >= c['visit']:
                break
            cur = heap.pop()
            cur.closed = True
            for t in targets:
                if cur.manhattan(t['pos']) <= c['reach']:
                    t['hit'] = True
            if any(t['hit'] for t in targets):
                break
            if cur.dist(src.x, src.y, src.z) >= c['len']:
                continue
            for n in step(cur):
                d = n.dist_xz(cur.x, cur.z) if self.flag(256) else n.dist(cur.x, cur.y, cur.z)
                n.walked = f32(cur.walked + d)
                g = f32(f32(cur.g + d) + n.malus)
                if n.walked < c['len'] and (n.heap < 0 or g < n.g):
                    n.src, n.g = cur, g
                    n.h = f32(self.best_h(n, targets) * 1.5)
                    if n.heap >= 0:
                        heap.change(n, f32(g + n.h))
                    else:
                        n.f = f32(g + n.h)
                        heap.insert(n)
        self.visited = count
        hit = any(t['hit'] for t in targets)
        best = None
        for t in targets:
            if t['hit'] != hit or t['best'] is None:
                continue
            nodes, n = [], t['best']
            while n:
                nodes.append(n)
                n = n.src
            key = len(nodes) if hit else (t['best'].manhattan(t['pos']), len(nodes))
            if best is None or key < best[0]:
                best = (key, nodes[::-1], t)
        if best is None:
            return None
        return best[1], best[2]['pos'], hit, best[1][-1].manhattan(best[2]['pos'])


PALETTE = ('air stone water[level=0] lava[level=0] stone_slab[type=bottom] oak_leaves cactus fire oak_fence '
           'oak_fence_gate[open=false] oak_door[half=lower,open=false] oak_door[half=upper,open=false] '
           'iron_door[half=lower,open=false] iron_door[half=upper,open=false] magma_block white_carpet rail honey_block '
           'powder_snow oak_trapdoor[open=false,half=bottom] cobblestone_wall campfire[lit=true] sweet_berry_bush[age=3] '
           'oak_door[half=lower,open=true]').split()


def terrain(r):
    a = {}
    row = [3 + r.randint(0, 3) for _ in range(32)]
    top = {}
    for z in range(32):
        for x in range(32):
            left = top.get((x - 1, z), row[z])
            back = top.get((x, z - 1), left)
            h = min(8, max(1, (left + back) // 2 + r.choice((-1, 0, 0, 0, 0, 1))))
            top[x, z] = h
            for y in range(h):
                a[x, y, z] = 1
            if r.random() < 0.12:
                p = r.choice([2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23])
                a[x, h, z] = p
                if p in (10, 12):
                    a[x, h + 1, z] = p + 1
    for i in range(4):
        w, d = r.randint(3, 6), r.randint(3, 6)
        x0, z0 = r.randint(0, 31 - w), r.randint(0, 31 - d)
        y0 = min(top[x, z] for x in range(x0, x0 + w) for z in range(z0, z0 + d))
        for x in range(x0, x0 + w):
            for z in range(z0, z0 + d):
                for y in range(max(0, y0 - 2), 16):
                    a.pop((x, y, z), None)
                for y in range(max(0, y0 - 2), y0):
                    a[x, y, z] = 3 if i == 3 else 2
    if r.random() < 0.6:                # a lake with a few pillars and plants
        x0, z0, w, d = r.randint(0, 12), r.randint(0, 12), r.randint(8, 18), r.randint(8, 18)
        for x in range(x0, x0 + w):
            for z in range(z0, z0 + d):
                top[x, z] = 7
                for y in range(16):
                    a.pop((x, y, z), None)
                    if y < 7:
                        a[x, y, z] = 1 if y == 0 or r.random() < 0.06 else 2
    for _ in range(40):
        x, z = r.randint(0, 31), r.randint(0, 31)
        h = top[x, z]
        for y in (h, h + 1):
            a[x, y, z] = 1
    return a


def case(r, ti, cells, i):
    kind = (WALK, SWIM, FLY, AMPHI)[i % 4]
    flags = r.getrandbits(8) & 0x7F | (r.getrandbits(1) << 9) | (r.getrandbits(1) << 10)
    if r.random() < 0.2:
        flags |= 256
    if r.random() < 0.2:
        flags |= 128
    if r.random() < 0.6:
        flags |= 1

    def spot(p):
        wet = kind == SWIM or kind == AMPHI and r.random() < 0.6
        fits = [k for k in ((x, y, z) for x in range(32) for y in range(1, 15) for z in range(32))
                if (cells.get(k, 0) == 2 if wet
                    else cells.get(k, 0) in (0, 15) and cells.get((k[0], k[1] - 1, k[2]), 0) != 0)] if r.random() < p else None
        if fits:
            return r.choice(fits)
        return r.randint(0, 31), r.randint(0, 15), r.randint(0, 31)
    s = spot(0.67)
    pos = [s[0] - 16 + r.choice((0.5, r.random())), float(s[1]) + r.choice((0, 0, 0.5)), s[2] - 16 + r.choice((0.5, r.random()))]
    targets = []
    for _ in range(r.choice((1, 1, 1, 2))):
        t = spot(0.8)
        targets.append((t[0] - 16, t[1], t[2] - 16))
    wm = math.nan
    if kind in (SWIM, AMPHI):
        wm = 0.0
    elif kind == FLY and i & 4:
        wm = -1.0
    if cells.get(s, 0) == 2:
        flags |= 2
    return dict(terrain=ti, kind=kind, flags=flags, reach=r.choice((0, 0, 1, 2)), len=f32(r.choice((8.0, 16.0, 32.0, 48.0))),
                visit=r.choice((64, 256, 560)), width=f32(r.choice((0.4, 0.6, 0.9, 1.4, 2.0))),
                height=f32(r.choice((0.6, 0.9, 1.8, 2.7))), step=f32(r.choice((0.6, 0.6, 0.6, 1.0, 1.5, 2.1))),
                fall=r.choice((3, 3, 4, 12)), water_malus=wm, targets=targets, seed=r.getrandbits(62), pos=pos,
                home=(r.randint(-30, 30), r.randint(0, 12), r.randint(-30, 30)))


def record(c, f, got):
    b = struct.pack('<4if i 3f i f I'.replace(' ', ''), c['terrain'], c['kind'], c['flags'], c['reach'], c['len'], c['visit'],
                    c['width'], c['height'], c['step'], c['fall'], c['water_malus'], len(c['targets']))
    t = [v for p in c['targets'] for v in p] + [0] * 6
    b += struct.pack('<q3d3i6ii', c['seed'], *c['pos'], *c['home'], *t[:6], 0)
    if got:
        nodes, tgt, hit, dist = got
        b += struct.pack('<3If3iI', 1, hit, len(nodes), dist, *tgt, 0)
    else:
        nodes = []
        b += bytes(32)
    b += struct.pack('<q', f.rng.long())
    for n in nodes[:64]:
        b += struct.pack('<3iI', n.x, n.y, n.z, n.kind)
    assert len(b) <= 1184
    return b.ljust(1184, b'\0')


def resolve(found, cur, width, malus):
    """WalkNodeEvaluator.getPathTypeOfMob over a set of types"""
    f = Finder.__new__(Finder)
    f.ew, f.eh, f.malus, f.c = width, 1, malus, {'flags': 0}
    cells = sorted(found)
    f.rail = True
    f.ew = 1 if width == 1 else 2
    seq = iter(cells + [cells[0]] * 8)
    f.eh = max(1, len(cells))
    first = {}

    def static(x, y, z):
        if (x, y, z) == (0, 0, 0) and first.get('used'):
            return cur
        first['used'] = True
        t = next(seq, cells[0])
        return t
    f.static = static
    f.flag = lambda bit: bit == 16
    return f.bb_type(0, 0, 0)


def resolve_file(path):
    big = list(MALUS)
    big[T_BigMobsCloseToDanger] = 2.0
    wet = list(MALUS)
    wet[T_Water], wet[T_Walkable], wet[T_WaterBorder] = 0.0, 6.0, 4.0
    r = random.Random(5)
    sets = [{a, b} for a in range(27) for b in range(a, 27)]
    sets += [set(r.sample(range(27), r.randint(2, 6))) for _ in range(3000)]
    with open(path, 'wb') as f:
        for found in sets:
            for k, malus in enumerate((MALUS, wet, big)):
                for width in (1, 2):
                    for cur in {min(found), T_Open, r.choice(sorted(found))}:
                        f.write(struct.pack('<5I', sum(1 << t for t in found), cur, width, k, resolve(found, cur, width, malus)))


def one(ti):
    """Everything about terrain ti; its own random, so the files do not depend on how the work is split."""
    st = one.st = getattr(one, 'st', None) or States()
    palette = [st.find(p) for p in PALETTE]
    r = random.Random(20261228 + ti)
    cells = terrain(r)
    blocks = bytes(cells.get((x, y, z), 0) for y in range(16) for z in range(32) for x in range(32))
    w = Terrain({(x - 16, y, z - 16): palette[p] for (x, y, z), p in cells.items() if p})
    recs, stats = [], []
    for i in range(40):
        c = case(r, ti, cells, i)
        f = Finder(st, w, c)
        got = f.find()
        recs.append(record(c, f, got))
        stats.append((c['kind'], bool(got and got[2]), len(got[0]) if got else 0, f.visited))
    return blocks, b''.join(recs), stats


def main():
    from multiprocessing import Pool
    out, count = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 48
    os.makedirs(out, exist_ok=True)
    st = States()
    with open(os.path.join(out, 'path_states.bin'), 'wb') as f:
        for t, pf, top in zip(st.type, st.flags, st.top):
            f.write(struct.pack('<BBHf', t, pf, 0, top))
    resolve_file(os.path.join(out, 'path_resolve.bin'))
    with Pool(4) as pool:
        done = pool.map(one, range(count), chunksize=2)
    with open(os.path.join(out, 'path_terrain.bin'), 'wb') as f:
        f.writelines(d[0] for d in done)
    with open(os.path.join(out, 'path_cases.bin'), 'wb') as f:
        f.writelines(d[1] for d in done)
    for kind in (WALK, SWIM, FLY, AMPHI):
        k = [s for d in done for s in d[2] if s[0] == kind]
        print('kind %d: %d searches, %d reached, %d nodes, %d visited' % (kind, len(k), *(sum(s[i] for s in k) for i in (1, 2, 3))))


if __name__ == '__main__':
    main()
