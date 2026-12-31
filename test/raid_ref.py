#!/usr/bin/env python3
"""A second implementation of the rules of raids, and the comparison with src/raid.s.

  D=build/t_raid; for m in raid rng jmath nbt; do clang -arch arm64 -I src/inc -I build/gen -c src/$m.s -o $D/$m.o; done
  printf '.globl _rt_panic\n_rt_panic: b _abort\n.globl _rt_alloc\n_rt_alloc: mov x1, x0 %%%% mov x0, #1 %%%% b _calloc\n' > $D/stub.s
  clang -arch arm64 -c $D/stub.s -o $D/stub.o
  clang -arch arm64 -dynamiclib $D/{raid,rng,jmath,nbt,stub}.o -lz -o $D/libraid.dylib
  python3 test/raid_ref.py $D/libraid.dylib [raids] [files]

The level is made up: heights, loaded and ticking chunks and places for ravagers come from a hash of the position,
villages are lists of sections. Both sides get the same omens, kills, moves and changes of the level; after every tick
every field of every raid, the list of what the game has to do and the order of the raids have to be equal. The second
part gives both the same raids.dat, good ones and broken ones, and compares what they read and write.
"""
import ctypes as C
import math
import multiprocessing
import random
import struct
import sys

M64 = (1 << 64) - 1


def f32(x):
    if x != x or math.isinf(x):
        return x
    try:
        return struct.unpack('<f', struct.pack('<f', x))[0]
    except OverflowError:
        return math.copysign(math.inf, x)


def bits(x):
    return 'nan' if x != x else struct.pack('>f', x).hex()


def i32(x):
    x &= 0xffffffff
    return x - (1 << 32) if x >> 31 else x


def sat(x, n):
    """Java's cast of a floating value to an integer of n bits."""
    if x != x:
        return 0
    lo, hi = -(1 << (n - 1)), (1 << (n - 1)) - 1
    return lo if x <= lo else hi if x >= hi else int(x)


SINE = [f32(math.sin(i / (65536 / (2 * math.pi)))) for i in range(65536)]
SINE[0], SINE[16384], SINE[32768], SINE[49152] = 0.0, 1.0, 0.0, -1.0


def cos(a):
    return SINE[int(abs(a) * (65536 / (2 * math.pi)) + 16384.0 + 0.5) & 65535]


def sin(a):
    v = SINE[int(abs(a) * (65536 / (2 * math.pi)) + 0.5) & 65535]
    return v if a >= 0 else -v


class Rand:
    """java.util.Random"""

    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & ((1 << 48) - 1)

    def next(self, n):
        self.s = (self.s * 0x5DEECE66D + 11) & ((1 << 48) - 1)
        return i32(self.s >> (48 - n)) if n == 32 else self.s >> (48 - n)

    def below(self, n):
        if n & (n - 1) == 0:
            return n * self.next(31) >> 31
        while True:
            b = self.next(31)
            v = b % n
            if b - v + n - 1 < 1 << 31:
                return v

    def float(self):
        return self.next(24) / (1 << 24)

    def long(self):
        a = self.next(32)
        v = ((a << 32) + self.next(32)) & M64
        return v - (1 << 64) if v >> 63 else v


class OpenMap:
    """fastutil's Int2ObjectOpenHashMap, as far as its order goes"""

    def __init__(self):
        self.key, self.null, self.size = [0] * 32, False, 0

    @staticmethod
    def mix(k):
        h = (k * 0x9E3779B9) & 0xffffffff
        return h ^ (h >> 16)

    @staticmethod
    def fill(n):
        return min(math.ceil(n * 0.75), n - 1)

    @staticmethod
    def room(e):
        n = 2
        while n < math.ceil(e / 0.75):
            n *= 2
        return n

    def find(self, k):
        if k == 0:
            return len(self.key) if self.null else -1
        m = len(self.key) - 1
        p = self.mix(k) & m
        while self.key[p]:
            if self.key[p] == k:
                return p
            p = (p + 1) & m
        return -1

    def lay(self, table, k):
        m = len(table) - 1
        p = self.mix(k) & m
        while table[p]:
            p = (p + 1) & m
        table[p] = k

    def put(self, k):
        if self.find(k) >= 0:
            return
        if k == 0:
            self.null = True
        else:
            self.lay(self.key, k)
        self.size += 1
        if self.size - 1 >= self.fill(len(self.key)):
            self.rehash(self.room(self.size + 1))

    def rehash(self, n):
        new = [0] * n
        for k in reversed(self.key):
            if k:
                self.lay(new, k)
        self.key = new

    def shift(self, p, wrapped):
        m = len(self.key) - 1
        while True:
            last = p
            p = (p + 1) & m
            while True:
                k = self.key[p]
                if not k:
                    self.key[last] = 0
                    return
                s = self.mix(k) & m
                if (last >= s or s > p) if last <= p else (last >= s > p):
                    break
                p = (p + 1) & m
            if p < last:
                wrapped.append(k)
            self.key[last] = k

    def order(self):
        return ([0] if self.null else []) + [k for k in reversed(self.key) if k]

    def stream(self):
        return ([0] if self.null else []) + [k for k in self.key if k]

    def visit(self, fn):
        """values().iterator() with remove() where fn says so"""
        n, c, null, wrapped = len(self.key), self.size, self.null, []
        pos = n
        while c:
            c -= 1
            if null:
                null, k, last = False, 0, n
            else:
                while True:
                    pos -= 1
                    if pos < 0:
                        k, last = wrapped[-pos - 1], -1
                        break
                    if self.key[pos]:
                        k, last = self.key[pos], pos
                        break
            if not fn(k):
                continue
            if last == n:
                self.null = False
                self.size -= 1
            elif last >= 0:
                self.size -= 1
                self.shift(last, wrapped)
            else:
                self.size -= 1
                self.shift(self.find(k), [])
                n2 = len(self.key)
                if n2 > 32 and self.size < self.fill(n2) // 4:
                    self.rehash(n2 // 2)


def set_order(items, table):
    """HashSet<UUID>: buckets, each in the order its entries came"""
    while len(items) > table * 0.75:
        table *= 2
    buckets = {}
    for u in items:
        h = 0
        for w in u:
            h ^= w & 0xffffffff
        h ^= h >> 16
        buckets.setdefault(h & (table - 1), []).append(u)
    return [u for b in sorted(buckets) for u in buckets[b]]


WAVES = {0: 0, 1: 3, 2: 5, 3: 7}
KINDS = [  # health, may lead, how many in each wave
    (24.0, True, (0, 0, 2, 0, 1, 4, 2, 5)), (24.0, True, (0, 0, 0, 0, 0, 1, 1, 2)), (24.0, True, (0, 4, 3, 3, 4, 4, 4, 2)),
    (26.0, False, (0, 0, 0, 0, 3, 0, 0, 1)), (100.0, False, (0, 0, 0, 1, 0, 1, 0, 2))]
VINDICATOR, EVOKER, PILLAGER, WITCH, RAVAGER = range(5)
ONGOING, VICTORY, LOSS, STOPPED = range(4)
STATUS = ['ongoing', 'victory', 'loss', 'stopped']


def d2(a, b):
    return sum((float(x) - float(y)) ** 2 for x, y in zip(a, b))


def share(part, whole):
    if whole == 0:
        v = math.nan if part == 0 or part != part else math.copysign(math.inf, part) * math.copysign(1, whole)
    else:
        v = f32(part / whole)
    return v if v != v else 0.0 if v < 0 else 1.0 if v > 1 else v


class Raid:
    def __init__(self, rid, center, difficulty, seed):
        self.id, self.center, self.rng = rid, tuple(center), Rand(seed)
        self.started, self.active, self.omen, self.ticks, self.groups = 0, 1, 0, 0, 0
        self.cooldown, self.post, self.health, self.count = 300, 0, 0.0, WAVES[difficulty]
        self.status, self.celeb, self.spawn = ONGOING, 0, None
        self.name, self.left, self.progress, self.visible, self.players, self.first = 0, 0, 0.0, 1, [], 0
        self.heroes, self.leaders = [], {}

    def stop(self):
        self.active, self.players, self.first, self.status = 0, [], 0, STOPPED

    def all_came(self):
        return self.groups > self.count if self.omen > 1 else self.groups == self.count

    def bonus(self, alive):
        return self.groups == self.count and alive == 0 and self.omen > 1

    def state(self):
        return (self.id, self.started, self.active, self.omen, self.ticks, self.groups, self.cooldown, self.post,
                bits(self.health), self.count, self.status, self.center, self.celeb, self.spawn, self.name,
                self.left if self.name == 1 else 0, bits(self.progress), self.visible, tuple(self.players), self.first,
                tuple(set_order(self.heroes, 16)), tuple(sorted(self.leaders.items())), self.rng.s)

    def number(self, kind, wave, difficulty, bonus):
        i = self.count if bonus else wave
        n = KINDS[kind][2][i if 0 <= i <= 7 else 7]
        more = 0
        if kind in (VINDICATOR, PILLAGER):
            more = self.rng.below(2) if difficulty == 1 else 1 if difficulty == 2 else 2
        elif kind == WITCH:
            more = 1 if difficulty != 1 and wave > 2 and wave != 4 else 0
        elif kind == RAVAGER:
            more = 1 if difficulty != 1 and bonus else 0
        return n + (self.rng.below(more + 1) if more > 0 else 0)

    def place(self, lv, tries):
        sec = int(self.cooldown / 20)
        far = f32(f32(f32(0.22) * sec) - f32(0.24))
        start = f32(self.rng.float() * f32(2 * math.pi))
        step = math.floor(far)
        for i in range(tries):
            a = f32(start + f32(f32(f32(math.pi) * i) / 8))
            x = self.center[0] + math.floor(f32(f32(cos(a) * 32) * far)) + self.rng.below(3) * step
            z = self.center[2] + math.floor(f32(f32(sin(a) * 32) * far)) + self.rng.below(3) * step
            y = lv.surface(x, z)
            if abs(y - self.center[1]) > 96 or (sec > 7 and lv.sections(x, y, z) <= 1):
                continue
            if lv.chunks(x - 10, z - 10, x + 10, z + 10) and lv.ticking(x, y, z) and lv.ravager(x, y, z):
                return (x, y, z)
        return None

    def bar(self, lv, raids):
        self.players = [p['uuid'] for p in lv.players if p['alive'] and raids.near(p['block']) is self][:8]
        self.first = int(bool(lv.players) and lv.players[0]['uuid'] in self.players)

    def tick(self, lv, raids, out):
        if self.status == STOPPED:
            return
        if self.status != ONGOING:
            self.celeb += 1
            if self.celeb >= 600:
                self.stop()
            elif self.celeb % 20 == 0:
                self.bar(lv, raids)
                self.visible = 1
                self.name = 3
                if self.status == VICTORY:
                    self.name, self.progress = 2, 0.0
            return
        was, self.active = self.active, int(lv.chunk(self.center[0], self.center[2]))
        if lv.difficulty == 0:
            return self.stop()
        if was != self.active:
            self.visible = self.active
        if not self.active:
            return
        if lv.sections(*self.center) > 1:
            best = None
            s = [c >> 4 for c in self.center]
            for z in range(s[2] - 2, s[2] + 3):
                for y in range(s[1] - 2, s[1] + 3):
                    for x in range(s[0] - 2, s[0] + 3):
                        p = (x * 16 + 8, y * 16 + 8, z * 16 + 8)
                        if lv.sections(*p) <= 1 and (best is None or d2(p, self.center) < best[0]):
                            best = (d2(p, self.center), p)
            if best:
                self.center = best[1]
        if lv.sections(*self.center) > 1:
            if self.groups > 0:
                self.status = LOSS
            else:
                self.stop()
        self.ticks += 1
        if self.ticks >= 48000:
            return self.stop()
        here = [dict(m) for m in lv.members(self.id)]
        alive = len(here)
        if alive == 0 and not self.all_came():
            if self.cooldown == 0 and self.groups > 0:
                self.cooldown, self.name = 300, 0
                return
            if self.cooldown > 0:
                look = self.spawn is None and self.cooldown % 5 == 0
                if self.spawn is not None and not lv.ticking(*self.spawn):
                    look = True
                if look:
                    self.spawn = self.place(lv, 8)
                if self.cooldown == 300 or self.cooldown % 20 == 0:
                    self.bar(lv, raids)
                self.cooldown -= 1
                self.progress = share(float(300 - self.cooldown), 300.0)
        if self.ticks % 20 == 0:
            self.bar(lv, raids)
            here = self.look_after(lv, here, out)
            self.name = 1 if 0 < alive <= 2 else 0
            self.left = alive
        n, horn, tries = len(here), False, 0
        while self.cooldown == 0 and n == 0 and (self.groups < self.count or self.bonus(n)):
            pos = self.spawn or self.place(lv, 20)
            if pos:
                self.started = 1
                n = self.group(lv, pos, n, out)
                if not horn:
                    out.append(('horn', self.id, pos, self.rng.long()))
                    horn = True
            else:
                tries += 1
            if tries > 5:
                self.stop()
                break
        if self.started and alive == 0 and self.all_came():
            if self.post < 40:
                self.post += 1
            else:
                self.status = VICTORY
                out.append(('victory', self.id, i32(self.omen - 1)))

    def group(self, lv, pos, alive, out):
        wave, bonus, units, led = self.groups + 1, self.bonus(alive), [], False
        for kind in range(5):
            for i in range(self.number(kind, wave, lv.difficulty, bonus)):
                leads = not led and KINDS[kind][1]
                led |= leads
                rider = -1
                if kind == RAVAGER:
                    rider = PILLAGER if wave == 5 else (EVOKER if i == 0 else VINDICATOR) if wave >= 7 else -1
                units.append((kind, int(leads), rider))
        out.append(('spawn', self.id, pos, wave, units))
        total = 0.0
        for kind, _, rider in units:
            total = f32(total + KINDS[kind][0])
            if rider >= 0:
                total = f32(total + KINDS[rider][0])
        self.spawn, self.groups, self.health = None, wave, total
        self.progress = share(total, total)
        return len(units) + sum(u[2] >= 0 for u in units)

    def look_after(self, lv, here, out):
        go = []
        for m in here:
            if m['removed'] or m['otherdim'] or d2(self.center, m['pos']) >= 12544:
                go.append(m)
            elif m['age'] > 600:
                if lv.sections(*m['pos']) > 1 and m['idle'] > 2400:
                    m['outside'] += 1
                    out.append(('outside', self.id, m['id'], m['outside']))
                if not m['inlevel'] or m['outside'] >= 30:
                    go.append(m)
        for m in go:
            here.remove(m)
            self.leave(m['health'], True, here)
            out.append(('remove', self.id, m['id']))
            if m['leader']:
                self.leaders.pop(m['wave'], None)
        return here

    def leave(self, health, off, others):
        if off:
            self.health = f32(self.health - health)
        self.progress = share(living(others), self.health)

    def join(self, health, counts, everyone):
        if counts:
            self.health = f32(self.health + health)
        self.progress = share(living(everyone), self.health)


def living(ms):
    t = 0.0
    for m in ms:
        t = f32(t + m['health'])
    return t


class Raids:
    def __init__(self):
        self.all, self.map, self.next, self.tick, self.dirty = {}, OpenMap(), 1, 0, 1

    def near(self, pos):
        best, r = 9216.0, None
        for i in self.map_order():
            q = self.all[i]
            if q.active and d2(q.center, pos) < best:
                best, r = d2(q.center, pos), q
        return r

    def map_order(self):
        return getattr(self, 'frozen', None) or self.map.order()

    def put(self, raid):
        self.all[raid.id] = raid
        self.map.put(raid.id)

    def begin(self, center, difficulty, amp, seed):
        r = self.near(center)
        if r is None:
            self.next += 1
            r = Raid(self.next, center, difficulty, seed)
            self.put(r)
        trig = 0
        if amp >= 0 and (not r.started or r.omen < 5):
            r.omen = max(0, min(5, i32(r.omen + amp + 1)))
            trig = int(r.groups <= 0)
        self.dirty = 1
        return r.id, trig

    def run(self, lv, rule):
        self.tick += 1
        out, gone = [], []
        self.frozen = self.map.order()

        def one(k):
            r = self.all[k]
            if not rule:
                r.stop()
            if r.status == STOPPED:
                gone.append(k)
                return True
            r.tick(lv, self, out)
            return False
        self.map.visit(one)
        self.frozen = None
        for k in gone:
            del self.all[k]
        if gone or self.tick % 200 == 0 or any(r.status == ONGOING and r.active for r in self.all.values()):
            self.dirty = 1
        return out


# ---------------------------------------------------------------- the made-up level
def h(salt, *v):
    x = salt & M64
    for a in v:
        x = ((x ^ (a & M64)) * 0x9E3779B97F4A7C15) & M64
        x ^= x >> 29
    return x >> 8


class Level:
    def __init__(self, rng):
        self.salt = rng.getrandbits(40)
        self.difficulty = rng.choice([1, 2, 3, 2, 3])
        self.villages, self.unloaded, self.still, self.players, self.mobs = set(), set(), set(), [], []
        self.rough = rng.choice([1, 3, 6, 40])
        self.high = rng.choice([1000, 5])

    def chunk(self, x, z):
        return (x >> 4, z >> 4) not in self.unloaded

    def chunks(self, x0, z0, x1, z1):
        return all((a, b) not in self.unloaded for a in range(x0 >> 4, (x1 >> 4) + 1) for b in range(z0 >> 4, (z1 >> 4) + 1))

    def sections(self, x, y, z):
        s = (x >> 4, y >> 4, z >> 4)
        return min([7] + [max(abs(a - b) for a, b in zip(s, v)) for v in self.villages])

    def surface(self, x, z):
        return 60 + h(self.salt, x, z) % 12 + (130 if h(self.salt + 1, x, z) % self.high == 0 else 0)

    def ticking(self, x, y, z):
        return (x >> 4, z >> 4) not in self.still

    def ravager(self, x, y, z):
        return h(self.salt + 2, x, y, z) % self.rough == 0

    def members(self, rid):
        return [m for m in self.mobs if m['raid'] == rid]


# ---------------------------------------------------------------- the assembly
class RI(C.Structure):
    _fields_ = [('id', C.c_uint32), ('wave', C.c_int32), ('health', C.c_float), ('pos', C.c_int32 * 3),
                ('age', C.c_int32), ('idle', C.c_int32), ('outside', C.c_int32), ('flags', C.c_uint32)]


class RP(C.Structure):
    _fields_ = [('uuid', C.c_int32 * 4), ('pos', C.c_double * 3), ('block', C.c_int32 * 3), ('alive', C.c_uint32)]


F2 = C.CFUNCTYPE(C.c_int32, C.c_void_p, C.c_int32, C.c_int32)
F3 = C.CFUNCTYPE(C.c_int32, C.c_void_p, C.c_int32, C.c_int32, C.c_int32)
F4 = C.CFUNCTYPE(C.c_int32, C.c_void_p, C.c_int32, C.c_int32, C.c_int32, C.c_int32)
FM = C.CFUNCTYPE(C.c_int32, C.c_void_p, C.c_int32, C.POINTER(RI), C.c_int32)


class RL(C.Structure):
    _fields_ = [('ctx', C.c_void_p), ('diff', C.c_int32), ('nplay', C.c_int32), ('players', C.POINTER(RP)), ('chunk', F2),
                ('chunks', F4), ('sect', F3), ('surf', F2), ('ticking', F3), ('ravager', F3), ('members', FM)]


class RD(C.Structure):
    _fields_ = [(n, C.c_int32) for n in 'id started active omen'.split()] + [('ticks', C.c_int64)] + \
        [(n, C.c_int32) for n in 'groups cooldown post'.split()] + [('health', C.c_float), ('count', C.c_int32),
         ('status', C.c_int32), ('center', C.c_int32 * 3), ('celeb', C.c_int32), ('spawn', C.c_int32 * 3),
         ('hasspawn', C.c_int32), ('name', C.c_int32), ('left', C.c_int32), ('progress', C.c_float),
         ('visible', C.c_int32), ('nplay', C.c_int32), ('first', C.c_int32), ('heroes', C.c_void_p),
         ('nhero', C.c_int32), ('hcap', C.c_int32), ('rng', C.c_uint64 * 4), ('nlead', C.c_int32), ('pad', C.c_int32),
         ('lead', C.c_int32 * 32), ('players', (C.c_int32 * 4) * 8)]


class AC(C.Structure):
    _fields_ = [('kind', C.c_int32), ('raid', C.c_int32), ('a', C.c_int32), ('b', C.c_int32), ('c', C.c_int32),
                ('d', C.c_int32), ('seed', C.c_int64)]


class RR(C.Structure):
    _fields_ = [('list', C.POINTER(C.POINTER(RD))), ('n', C.c_int32), ('cap', C.c_int32), ('next', C.c_int32),
                ('tick', C.c_int32), ('dirty', C.c_int32), ('tn', C.c_int32), ('keys', C.POINTER(C.c_int32)),
                ('tsize', C.c_int32), ('null', C.c_int32), ('acts', C.POINTER(AC)), ('nact', C.c_int32),
                ('acap', C.c_int32), ('ord', C.POINTER(C.POINTER(RD)))]


def load(path):
    lib = C.CDLL(path)
    lib.jm_init()
    p, i, f = C.c_void_p, C.c_int32, C.c_float
    for name, res, args in [
            ('init', None, [p]), ('free', None, [p]), ('get', C.POINTER(RD), [p, i]), ('near', C.POINTER(RD), [p, i, i, i]),
            ('begin', C.POINTER(RD), [p, p, i, i, C.c_int64]), ('run', i, [p, p, i]), ('stop', None, [p, p]),
            ('add_hero', None, [p, p]), ('heroes', i, [p, p, i]), ('join', None, [p, f, i, f]), ('leave', None, [p, f, i, f]),
            ('set_leader', None, [p, i, i]), ('leader', i, [p, i]), ('drop_leader', None, [p, i]), ('odds', f, [p]),
            ('horn', i, [p, p, C.c_double, C.c_double, i]), ('center', None, [p, p, p, i]), ('write', None, [p, p]),
            ('read', i, [p, p, C.c_int64])]:
        fn = getattr(lib, 'raid_' + name)
        fn.restype, fn.argtypes = res, args
    return lib


def ints(v):
    return (C.c_int32 * len(v))(*v)


def their_state(lib, r):
    hs = ((C.c_int32 * 4) * max(1, r.nhero))()
    n = lib.raid_heroes(C.byref(r), hs, r.nhero)
    return (r.id, r.started, r.active, r.omen, r.ticks, r.groups, r.cooldown, r.post, bits(r.health), r.count, r.status,
            tuple(r.center), r.celeb, tuple(r.spawn) if r.hasspawn else None, r.name, r.left if r.name == 1 else 0,
            bits(r.progress), r.visible, tuple(tuple(r.players[k]) for k in range(r.nplay)), r.first,
            tuple(tuple(hs[k]) for k in range(n)),
            tuple(sorted((r.lead[2 * k], r.lead[2 * k + 1]) for k in range(r.nlead))), r.rng[0])


def their_acts(rr):
    out, k = [], 0
    while k < rr.nact:
        a = rr.acts[k]
        k += 1
        if a.kind == 1:
            n = a.seed & 0xffffffff
            out.append(('spawn', a.raid, (a.a, a.b, a.c), a.d, [(u.a, u.b, u.c) for u in rr.acts[k:k + n]]))
            k += n
        elif a.kind == 3:
            out.append(('horn', a.raid, (a.a, a.b, a.c), a.seed))
        elif a.kind == 4:
            out.append(('remove', a.raid, a.a))
        elif a.kind == 5:
            out.append(('outside', a.raid, a.a, a.b))
        elif a.kind == 6:
            out.append(('victory', a.raid, a.a))
        else:
            out.append(('?', a.kind))
    return out


class Fail(Exception):
    pass


def same(what, a, b):
    if a != b:
        if isinstance(a, (tuple, list)) and isinstance(b, (tuple, list)) and len(a) == len(b):
            k = next(k for k in range(len(a)) if a[k] != b[k])
            raise Fail(f'{what}: entry {k}: model {a[k]} assembly {b[k]}')
        raise Fail(f'{what}: model {a} assembly {b}')


def compare(lib, m, rr, what):
    same(what + ' order', m.map.order(), [rr.ord[k].contents.id for k in range(rr.n)])
    same(what + ' table', (m.next, m.tick, m.dirty, m.map.key, m.map.size), (rr.next, rr.tick, rr.dirty, rr.keys[:rr.tn], rr.tsize))
    for i in m.map.order():
        same(f'{what} raid {i}', m.all[i].state(), their_state(lib, lib.raid_get(C.byref(rr), i).contents))


def play(lib, seed, seen):
    rng = random.Random(seed)
    lv, m, rr = Level(rng), Raids(), RR()
    lib.raid_init(C.byref(rr))
    many = rng.random() < 0.25
    centers = [(rng.randrange(-2000, 2000), 64, rng.randrange(-2000, 2000)) for _ in range(rng.randrange(20, 60) if many else rng.choice([1, 1, 1, 2, 3]))]
    if rng.random() < 0.3:  # near each other
        c = centers[0]
        centers += [(c[0] + rng.randrange(-120, 120), 64, c[2] + rng.randrange(-120, 120)) for _ in range(3)]
    for c in centers:
        s = [v >> 4 for v in c]
        lv.villages.add(tuple(s))
        for _ in range(rng.randrange(0, 4)):
            lv.villages.add((s[0] + rng.randrange(-2, 3), s[1] + rng.randrange(-1, 2), s[2] + rng.randrange(-2, 3)))
        for _ in range(rng.choice([0, 0, 0, 8])):
            rng.choice([lv.unloaded, lv.still]).add((s[0] + rng.randrange(-7, 8), s[2] + rng.randrange(-7, 8)))
    for k in range(rng.choice([0, 1, 1, 3, 10])):
        c = rng.choice(centers)
        lv.players.append({'uuid': tuple(i32(rng.getrandbits(32)) for _ in range(4)), 'alive': rng.random() < 0.9,
                           'block': (c[0] + rng.randrange(-100, 100), 64, c[2] + rng.randrange(-100, 100))})

    def members(_, rid, out, cap):
        ms = lv.members(rid)[:cap]
        for k, x in enumerate(ms):
            out[k] = RI(x['id'], x['wave'], x['health'], tuple(x['pos']), x['age'], x['idle'], x['outside'],
                        x['removed'] | x['otherdim'] << 1 | x['inlevel'] << 2 | x['leader'] << 3)
        return len(ms)
    rl = RL(None, 0, 0, None, F2(lambda _, x, z: lv.chunk(x, z)), F4(lambda _, a, b, c, d: lv.chunks(a, b, c, d)),
            F3(lambda _, x, y, z: lv.sections(x, y, z)), F2(lambda _, x, z: lv.surface(x, z)),
            F3(lambda _, x, y, z: lv.ticking(x, y, z)), F3(lambda _, x, y, z: lv.ravager(x, y, z)), FM(members))
    ids = [100]
    rule = 1

    def mob(rid, wave, health, pos, leader=0):
        ids[0] += 1
        lv.mobs.append(dict(id=ids[0], raid=rid, wave=wave, health=health, pos=list(pos), age=0, idle=0, outside=0,
                            removed=0, otherdim=0, inlevel=1, leader=leader))
        return lv.mobs[-1]

    def omen(c, amp):
        s = rng.getrandbits(63)
        a = m.begin(c, lv.difficulty, amp, s)
        t = lib.raid_begin(C.byref(rr), ints(c), lv.difficulty, amp, s)
        same('omen', a[0], t.contents.id)

    def drop(x, off):
        """a raider dies, or is taken out"""
        lv.mobs.remove(x)
        if x['raid'] not in m.all:
            return
        r, t = m.all[x['raid']], lib.raid_get(C.byref(rr), x['raid'])
        rest = lv.members(x['raid'])
        r.leave(x['health'], off, rest)
        lib.raid_leave(t, x['health'], off, living(rest))
        if x['leader']:
            r.leaders.pop(x['wave'], None)
            lib.raid_drop_leader(t, x['wave'])
        if rng.random() < 0.5:
            u = tuple(i32(rng.getrandbits(32)) for _ in range(4)) if rng.random() < 0.3 or not lv.players else rng.choice(lv.players)['uuid']
            if u not in r.heroes:
                r.heroes.append(u)
            lib.raid_add_hero(t, ints(u))
    for c in centers:
        omen(c, rng.choice([-1, 0, 0, 1, 2, 4]))
    compare(lib, m, rr, 'start')
    style = rng.choice(['win', 'win', 'win', 'lose', 'mess', 'mess', 'lazy'])
    ticks = rng.choice([700, 1500, 4000]) if not many else 340
    every = rng.choice([1, 7, 30, 90]) if ticks < 4000 else rng.choice([1, 7])
    razed = rng.randrange(310, 600) if style == 'lose' else -1
    for t in range(ticks):
        rl.diff, rl.nplay = lv.difficulty, len(lv.players)
        rl.players = (RP * max(1, len(lv.players)))(*[RP(p['uuid'], (0, 0, 0), p['block'], p['alive']) for p in lv.players])
        a = m.run(lv, rule)
        lib.raid_run(C.byref(rr), C.byref(rl), rule)
        same(f'tick {t} acts', a, their_acts(rr))
        compare(lib, m, rr, f'tick {t}')
        for x in a:
            seen[x[0]] = seen.get(x[0], 0) + 1
            if x[0] == 'spawn':
                r, q = m.all[x[1]], lib.raid_get(C.byref(rr), x[1])
                for kind, leads, rider in x[4]:
                    seen[f'{kind}/{rider}'] = seen.get(f'{kind}/{rider}', 0) + 1
                    b = mob(x[1], x[3], KINDS[kind][0], x[2], leads)
                    if leads:
                        r.leaders[x[3]] = b['id']
                        lib.raid_set_leader(q, x[3], b['id'])
                        same('leader', b['id'], lib.raid_leader(q, x[3]))
                    if rider >= 0:
                        mob(x[1], x[3], KINDS[rider][0], x[2])
            elif x[0] == 'remove':
                lv.mobs = [y for y in lv.mobs if y['id'] != x[2]]
            elif x[0] == 'outside':
                next(y for y in lv.mobs if y['id'] == x[2])['outside'] = x[3]
        for x in lv.mobs:
            x['age'] += 1
            x['idle'] += 1
        if t == razed:
            lv.villages.clear()
        if style in ('win', 'lose') and t % every == 0:
            for x in list(lv.mobs):
                if rng.random() < 0.6:
                    drop(x, rng.random() < 0.2)
        elif style in ('mess', 'lazy') and rng.random() < 0.05:
            what = rng.randrange(14)
            c = rng.choice(centers)
            if what == 0:
                lv.difficulty = rng.choice([0, 1, 2, 3, 3, 2])
            elif what == 1:
                rule = int(rng.random() < 0.8)
            elif what == 2:
                k = (c[0] >> 4, c[2] >> 4)
                (lv.unloaded.discard if k in lv.unloaded else lv.unloaded.add)(k)
            elif what == 3 and lv.villages:
                lv.villages.discard(rng.choice(sorted(lv.villages)))
            elif what == 4:
                lv.villages.add((c[0] // 16 + rng.randrange(-3, 4), 4, c[2] // 16 + rng.randrange(-3, 4)))
            elif what == 5:
                omen((c[0] + rng.randrange(-200, 200), 64, c[2] + rng.randrange(-200, 200)), rng.choice([-1, 0, 1, 3]))
            elif what == 6 and lv.players:
                p = rng.choice(lv.players)
                p['block'] = (c[0] + rng.randrange(-120, 120), 64, c[2] + rng.randrange(-120, 120))
                p['alive'] = rng.random() < 0.8
            elif what == 7 and m.all:
                i = rng.choice(sorted(m.all))
                m.all[i].stop()
                m.dirty = 1
                lib.raid_stop(C.byref(rr), lib.raid_get(C.byref(rr), i))
            elif what in (8, 9, 10) and lv.mobs:
                x = rng.choice(lv.mobs)
                x['pos'] = [c[0] + rng.randrange(-130, 130), 64, c[2] + rng.randrange(-130, 130)]
                x['age'], x['idle'] = rng.choice([10, 601, 900]), rng.choice([0, 2400, 2401, 5000])
                x[rng.choice(['removed', 'otherdim'])] = int(rng.random() < 0.2)
                x['inlevel'] = int(rng.random() < 0.8)
                x['health'] = f32(rng.random() * 30)
            elif what == 11 and m.all:
                i = rng.choice(sorted(m.all))
                x = mob(i, rng.randrange(0, 9), rng.choice([24.0, 26.0, 100.0, 3.3]), c)
                x['health'] = f32(x['health'])
                m.all[i].join(x['health'], True, lv.members(i))
                lib.raid_join(lib.raid_get(C.byref(rr), i), x['health'], 1, living(lv.members(i)))
            else:
                for x in list(lv.mobs):
                    drop(x, False)
        lv.mobs = [x for x in lv.mobs if x['raid'] in m.all]
        for r in m.all.values():
            seen[STATUS[r.status]] = seen.get(STATUS[r.status], 0) + 1
        m.dirty = rr.dirty = 0
        if not m.all:
            break
    text = nbt_raids(m)
    same('written', text, written(lib, rr))
    lib.raid_free(C.byref(rr))


# ---------------------------------------------------------------- raids.dat
def pstr(s):
    return struct.pack('>H', len(s)) + s.encode()


class T(tuple):
    """(tag type, value): lists are (element type, [values])"""


def enc(t, v):
    if t in (1, 2, 3, 4):
        return struct.pack('>' + ' bhiq'[t], v)
    if t == 5:
        return struct.pack('>f', v)
    if t == 6:
        return struct.pack('>d', v)
    if t == 8:
        return pstr(v)
    if t in (7, 11, 12):
        return struct.pack('>i', len(v)) + b''.join(enc({7: 1, 11: 3, 12: 4}[t], x) for x in v)
    if t == 9:
        return struct.pack('>bi', v[0], len(v[1])) + b''.join(enc(v[0], x) for x in v[1])
    return b''.join(bytes([a]) + pstr(k) + enc(a, b) for k, (a, b) in v) + b'\0'


def dec(b, p, t):
    n = {1: 1, 2: 2, 3: 4, 4: 8, 5: 4, 6: 8}.get(t)
    if n:
        raw = b[p:p + n]
        return (raw.hex() if t in (5, 6) else int.from_bytes(raw, 'big', signed=True)), p + n
    if t == 8:
        n = int.from_bytes(b[p:p + 2], 'big')
        return b[p + 2:p + 2 + n].decode(), p + 2 + n
    if t in (7, 11, 12):
        n, p, out = int.from_bytes(b[p:p + 4], 'big'), p + 4, []
        for _ in range(n):
            v, p = dec(b, p, {7: 1, 11: 3, 12: 4}[t])
            out.append(v)
        return out, p
    if t == 9:
        e, n, p, out = b[p], int.from_bytes(b[p + 1:p + 5], 'big'), p + 5, []
        for _ in range(n):
            v, p = dec(b, p, e)
            out.append(v)
        return (e, out), p
    out = {}
    while b[p]:
        t = b[p]
        k, p = dec(b, p + 1, 8)
        v, p = dec(b, p, t)
        out[k] = (t, v)
    return out, p + 1


def nbt_raids(m):
    out = {'next_id': (3, m.next), 'tick': (3, m.tick)}
    rs = []
    for i in m.map.stream():
        r = m.all[i]
        hs = [list(u) for u in set_order(r.heroes, 16)]
        rs.append({'id': (3, i), 'started': (1, r.started), 'active': (1, r.active), 'ticks_active': (4, r.ticks),
                   'raid_omen_level': (3, r.omen), 'groups_spawned': (3, r.groups), 'cooldown_ticks': (3, r.cooldown),
                   'post_raid_ticks': (3, r.post), 'total_health': (5, struct.pack('>f', r.health).hex()),
                   'group_count': (3, r.count), 'status': (8, STATUS[r.status]), 'center': (11, list(r.center)),
                   'heroes_of_the_village': (9, (11 if hs else 0, hs))})
    if rs:
        out['raids'] = (9, (10, rs))
    return out


def written(lib, rr):
    nw = (C.c_uint64 * 4)()
    lib.nbtw_init(nw)
    lib.nbtw_begin(nw, b'')
    lib.raid_write(nw, C.byref(rr))
    lib.nbtw_end(nw)
    b = C.string_at(nw[0], nw[1])
    lib.nbtw_free(nw)
    v, p = dec(b, 3, 10)
    if p != len(b):
        raise Fail(f'written: {len(b) - p} bytes left over')
    return v


def as_number(t, v, to):
    if t not in (1, 2, 3, 4, 5, 6):
        return None
    if to == 'bool':
        return int(v != 0)
    if to == 'float':
        return f32(float(v)) if t > 4 or abs(v) < 1 << 53 else C.c_float(v).value
    n = 64 if to == 'long' else 32
    if t < 5:
        return v if n == 64 else i32(v)
    return sat(v, n)


def stream(t, v):
    if t in (7, 11, 12):
        return [i32(x) for x in v]
    if t != 9:
        return None
    out = [as_number(v[0], x, 'int') for x in v[1]]
    return None if None in out else out


FIELDS = [('started', 'started', 'bool'), ('active', 'active', 'bool'), ('ticks_active', 'ticks', 'long'),
          ('raid_omen_level', 'omen', 'int'), ('groups_spawned', 'groups', 'int'), ('cooldown_ticks', 'cooldown', 'int'),
          ('post_raid_ticks', 'post', 'int'), ('total_health', 'health', 'float'), ('group_count', 'count', 'int')]


def read_raid(c, seed):
    d = dict(c)
    center = stream(*d['center']) if 'center' in d else None
    if center is None or len(center) < 3 or d.get('status', (0, 0))[0] != 8 or d['status'][1] not in STATUS:
        return None
    r = Raid(0, center[:3], 0, seed)
    for key, attr, to in FIELDS:
        v = as_number(*d[key], to) if key in d else None
        if v is None:
            return None
        setattr(r, attr, v)
    r.status, r.progress = STATUS.index(d['status'][1]), 1.0
    if 'heroes_of_the_village' not in d:
        return None
    t, v = d['heroes_of_the_village']
    if t not in (7, 9, 11, 12):
        return None
    good = [s[:4] for s in (stream(v[0], x) for x in v[1]) if s is not None and len(s) >= 4] if t == 9 else []
    uniq = list(dict.fromkeys(tuple(x) for x in good))
    table = 1
    while table < math.ceil(max(len(good), 12) / 0.75):
        table *= 2
    r.heroes = set_order(uniq, table)
    return r


def read_raids(root, seed):
    d, m = dict(root), Raids()
    head = [as_number(*d[k], 'int') if k in d else None for k in ('next_id', 'tick')]
    if None in head:
        return None
    m.next, m.tick, m.dirty = head[0], head[1], 0
    t, v = d.get('raids', (0, 0))
    for c in v[1] if t == 9 and v[0] == 10 else []:
        i = dict(c).get('id')
        i = as_number(*i, 'int') if i else None
        r = read_raid(c, seed) if i is not None else None
        if r is not None:
            seed += 1
            r.id = i
            m.put(r)
    return m


def some_number(rng, v, t):
    if rng.random() < 0.85:
        return (t, float(v) if t == 5 else v)
    t = rng.randrange(1, 7)
    lim = {1: 7, 2: 15, 3: 31, 4: 63}.get(t)
    if lim:
        return (t, max(-(1 << lim), min((1 << lim) - 1, v)))
    return (t, rng.choice([float(v), v + 0.75, -v - 0.5, 1e12, -3e20, math.inf, 0.0]) if t == 6 else f32(rng.choice([float(v), v + 0.5, 3e9, -1e30])))


def some_raid(rng, i):
    uuid = lambda: [i32(rng.getrandbits(32)) if rng.random() < 0.9 else rng.randrange(3) for _ in range(4)]
    hs = [uuid() for _ in range(rng.choice([0, 1, 3, 12, 13, 20, 50]))]
    if hs and rng.random() < 0.3:
        hs += [rng.choice(hs) for _ in range(4)]
    c = [rng.randrange(-30000, 30000), rng.randrange(-64, 320), rng.randrange(-30000, 30000)]
    small = [rng.randrange(-100, 100) for _ in range(3)]
    d = {'id': some_number(rng, i, 3), 'started': some_number(rng, rng.randrange(2), 1), 'active': some_number(rng, rng.randrange(2), 1),
         'ticks_active': some_number(rng, rng.randrange(50000), 4), 'raid_omen_level': some_number(rng, rng.randrange(6), 3),
         'groups_spawned': some_number(rng, rng.randrange(9), 3), 'cooldown_ticks': some_number(rng, rng.randrange(301), 3),
         'post_raid_ticks': some_number(rng, rng.randrange(41), 3), 'total_health': some_number(rng, rng.randrange(500), 5),
         'group_count': some_number(rng, rng.choice([0, 3, 5, 7]), 3), 'status': (8, rng.choice(STATUS)),
         'center': rng.choice([(11, c), (11, c), (9, (3, c)), (12, [x + (5 << 32) for x in c]), (7, small), (9, (6, [x + 0.5 for x in c])), (11, c + [9])]),
         'heroes_of_the_village': (9, (11, hs)) if hs else (9, (0, []))}
    roll = rng.random()
    if roll < 0.08:
        del d[rng.choice(sorted(d))]
    elif roll < 0.18:
        d[rng.choice(sorted(d))] = rng.choice([(8, 'text'), (10, []), (9, (0, [])), (11, [1, 2]), (9, (8, ['a', 'b', 'c', 'd']))])
    elif roll < 0.21:
        d['status'] = (8, rng.choice(['won', '', 'ongoin', 'ongoingg']))
    elif roll < 0.27:
        d['heroes_of_the_village'] = rng.choice([(9, (11, [[1, 2, 3, 4], [1, 2], [5, 6, 7, 8, 9]])), (11, [1, 2, 3, 4]), (12, []),
                                                 (9, (9, [(3, [1, 2, 3, 4]), (8, ['x'] * 4), (1, [5, 6, 7, 8])]))])
    elif roll < 0.3:
        d['extra'] = (1, 1)
    items = list(d.items())
    rng.shuffle(items)
    return items


def files(lib, seed, seen):
    rng = random.Random(seed)
    n = rng.choice([0, 1, 1, 2, 5, 12, 40, 120])
    rs = [some_raid(rng, rng.choice([rng.randrange(1, 60), rng.randrange(-5, 5), rng.getrandbits(31)])) for _ in range(n)]
    root = {'raids': (9, (10, rs)) if rs else (9, (0, [])), 'next_id': some_number(rng, rng.randrange(100), 3), 'tick': some_number(rng, rng.randrange(10**6), 3)}
    roll = rng.random()
    if roll < 0.05:
        del root[rng.choice(sorted(root))]
    elif roll < 0.1:
        root[rng.choice(sorted(root))] = rng.choice([(8, 'none'), (9, (3, [1, 2, 3])), (11, [1, 2])])
    b = b'\x0a\0\0' + enc(10, list(root.items()))
    buf, nv, rr, s = C.create_string_buffer(b, len(b)), (C.c_uint64 * 6)(), RR(), rng.getrandbits(62)
    if not lib.nbtr_root(nv, buf, C.c_uint64(len(b))):
        raise Fail('the reader refuses the file')
    lib.raid_init(C.byref(rr))
    m = read_raids(root.items(), s)
    same('readable', int(m is not None), lib.raid_read(C.byref(rr), nv, s))
    m = m or Raids()
    compare(lib, m, rr, 'read')
    same('written', nbt_raids(m), written(lib, rr))
    seen['raids in files'] = seen.get('raids in files', 0) + n
    seen['kept'] = seen.get('kept', 0) + len(m.all)
    lib.raid_free(C.byref(rr))


def known(lib):
    """Values worked out by hand (and those of raid.rs's own tests)."""
    out = (C.c_double * 3)()
    for p, x, z, inside, want in [((0, 70, 0), 32, 0, 0, (13, 70, 0)), ((32, 70, 0), 0, 0, 0, (19, 70, 0)), ((80, 70, 0), 0, 0, 0, None),
                                  ((80, 70, 0), 0, 0, 1, (67, 70, 0)), ((5, 1, 5), 5, 5, 0, (5, 1, 5)), ((64, 1, 0), 0, 0, 0, (51, 1, 0))]:
        got = lib.raid_horn(out, (C.c_double * 3)(*p), x, z, inside)
        same('horn', want, tuple(out) if got else None)
    c = (C.c_int32 * 3)()
    for o, ps, want in [((0, 64, 0), [], (0, 64, 0)), ((0, 64, 0), [(10, 64, 10), (11, 65, 10), (200, 64, 0)], (10, 64, 10)),
                        ((0, 64, 0), [(64, 64, 0)], (64, 64, 0)), ((0, 64, 0), [(64, 65, 0)], (0, 64, 0)), ((0, 0, 0), [(-1, 0, 0), (0, 0, 0)], (-1, 0, 0))]:
        lib.raid_center(c, ints(o), ints([v for p in ps for v in p] or [0]), len(ps))
        same('center', want, tuple(c))
    r = RD()
    for level, want in [(-1, 0), (0, 0), (1, 0), (2, 0.1), (3, 0.25), (4, 0.5), (5, 0.75), (6, 0)]:
        r.omen = level
        same('odds', f32(want), lib.raid_odds(C.byref(r)))


WANTED = ['0/-1', '1/-1', '2/-1', '3/-1', '4/-1', '4/2', '4/1', '4/0', 'horn', 'remove', 'outside', 'victory', 'loss', 'stopped', 'ongoing', 'kept']


def batch(job):
    path, name, seeds = job
    lib, seen, bad = load(path), {}, []
    for s in seeds:
        try:
            (play if name == 'play' else files)(lib, s, seen)
        except Fail as e:
            bad.append(f'{name} {s}: {e}')
    return seen, bad


def main():
    path = sys.argv[1]
    raids, reads = (int(x) for x in (sys.argv[2:4] if len(sys.argv) > 3 else ('100', '2000')))
    known(load(path))
    jobs = [(path, 'play', range(k, raids, 16)) for k in range(16)] + [(path, 'file', range(k, reads, 4)) for k in range(4)]
    seen, bad = {}, []
    with multiprocessing.Pool(4) as pool:
        for a, b in pool.imap_unordered(batch, jobs):
            bad += b
            for k, v in a.items():
                seen[k] = seen.get(k, 0) + v
    print('\n'.join(bad[:8]))
    print(f'{raids} levels, {reads} files, {len(bad)} with a difference')
    print(' '.join(f'{k}={v}' for k, v in sorted(seen.items())))
    missing = [k for k in WANTED if not seen.get(k)]
    if missing:
        print('never happened:', *missing)
    return bool(bad or missing)


if __name__ == '__main__':
    sys.exit(main())
