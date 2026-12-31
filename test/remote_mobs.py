"""What the data and events of each kind of entity make of the words entmodel.s draws from: packets written here, no
server, no window. The numbers are worked out by hand from Horizon's remote_mob_data.rs, remote_objects.rs and mobs/.
Names of the server's own registries (cow, pig, chicken, cat, wolf, frog) need a server: remote_live.py.

    python3 -B test/remote_mobs.py          (after build/t_remote/build.sh)
"""
import math, os, shutil, struct, subprocess, sys

import remote_live as live

FISHING = ' _fish_cast\n' in subprocess.run(['nm', '-gU', os.environ.get('RUN') or live.ROOT / 'build/t_remote/run'], capture_output=True, text=True).stdout
from remote_tags import add, data, var

FOLDER = live.ROOT / 'build/t_remote/mobs'
BYTE, INT, LONG, FLOAT, BOOL, ROT, DIR, STATE, VILLAGER, OPTINT, POSE, ARMADILLO, COPPER, RUST, ARM, DYE = \
    0, 1, 2, 3, 8, 9, 12, 14, 18, 19, 20, 36, 37, 38, 42, 43
OPTSTATE, OPTPOS = 15, 11
T, F = b'\1', b'\0'
# bit numbers of the own words' flags
LEFTY, USING, USEOFF, SHAKING, SITTING, SADDLE, TAME, CHEST, SHEARED, ANGRY, A, B, C = 1, 2, 3, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15
SPIN = 28


def f32(i):
    return struct.unpack('<f', struct.pack('<i', i))[0]


def near(a, b, by=2e-5):
    return abs(a - b) <= by


class Seen:                             # an entity: age, size, d EN_DATA0[10], x EN_EXTRA[20], u passive.s's WP_U
    def __init__(self, w, x):
        self.age, self.bits, self.size, self.d = w[1], w[2], [v / 10000 for v in w[4:7]], w[7:]
        self.yaw, self.body, self.head, self.pitch = (v / 1000 for v in x[1:5])
        self.x = x[5:]
        self.u = self.x[10:]
        self.fl = self.d[9]
        self.var, self.var2, self.color = self.d[0] >> 8 & 255, self.d[0] >> 16 & 255, self.d[1] & 255

    def has(self, *bits):
        return all(self.fl >> b & 1 for b in bits)

    def __repr__(self):
        return f'age {self.age} size {self.size} d {self.d} x {self.x} body {self.body}'


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)
    num, last = {}, [1000]

    def send(p):
        out = c.do('packet %d %s' % (p[0], p[1].hex()), quiet=True)[1]
        if out != ['packet 0']:
            check(f'packet {p[0]} is taken', False, out)

    def mob(kind, *entries, more=0):
        if kind not in num:
            num[kind] = int(c.do('type minecraft:' + kind, quiet=True)[1][0].split()[1])
            check(f'there is a {kind}', num[kind] >= 0) if num[kind] < 0 else None
        last[0] += 1
        i = last[0]
        p = add(i, num[kind], 8 * (i % 50), 5, 8 * (i // 50))
        send((p[0], p[1][:-1] + var(more)))
        if entries:
            send(data(i, *entries))
        return i

    def tell(i, *entries):
        send(data(i, *entries))

    def event(i, e):
        send((35, struct.pack('>iB', i, e)))

    def tick(n=1):
        for _ in range(n):
            c.do('tick', quiet=True)

    def see(i):
        def row(what):
            for line in c.do(what, quiet=True)[1]:
                v = [int(n) for n in line.split()[1:]]
                if v[0] == i:
                    return v
        return Seen(row('words'), row('extra'))

    def is_(what, i, test):
        s = see(i)
        try:
            good = bool(test(s))
        except IndexError:
            good = False
        check(what, good, s)

    def size(w, h):
        return lambda s: live.close(s.size[:2], [w, h], 2e-4)

    # ---- animals
    i = mob('glow_squid', (18, 1, var(3)))
    is_('a dark glow squid', i, lambda s: s.d[1] == 3)
    tick(2)
    is_('it gets brighter', i, lambda s: s.d[1] == 1)
    tick(3)
    is_('to the end', i, lambda s: s.d[1] == 0)
    tell(i, (18, 1, var(100)))
    is_('and is hit again', i, lambda s: s.d[1] == 100)
    i = mob('sheep', (18, BYTE, b'\x15'))
    is_('a shorn lime sheep', i, lambda s: s.color == 5 and s.d[2] & 1)
    event(i, 10)
    is_('it eats', i, lambda s: s.u[1] == 40)
    tick()
    is_('for a while', i, lambda s: s.u[1] == 39)
    tell(i, (18, BYTE, b'\x0e'))
    is_('its wool is back', i, lambda s: s.color == 14 and not s.d[2] & 1)
    i = mob('cat')
    is_('a collar is red', i, lambda s: s.color == 14)
    tell(i, (18, BYTE, b'\5'), (21, BOOL, T), (22, BOOL, T), (23, INT, var(3)))
    is_('a tame cat sits, blue collar', i, lambda s: s.color == 3 and s.d[2] & 0b1010 == 0b1010)
    tick(2)
    is_('it lies down', i, lambda s: all(near(f32(s.u[k]), v) for k, v in ((2, .3), (3, .15), (4, .16), (5, .08), (6, .2), (7, .1))))
    i = mob('wolf', (18, BYTE, b'\4'), (20, BOOL, T), (21, INT, var(11)))
    is_('a tame wolf begs, blue collar', i, lambda s: s.color == 11 and s.d[2] & 0b1010 == 2 and s.u[0] == 1)
    tick(2)
    is_('and tilts its head', i, lambda s: near(f32(s.u[5]), .64) and near(f32(s.u[6]), .4))
    event(i, 8)
    tick(2)
    is_('it shakes', i, lambda s: s.u[2] == 1 and near(f32(s.u[3]), .1) and near(f32(s.u[4]), .05))
    tick(41)
    is_('until it is dry', i, lambda s: s.u[2] == 0 and s.u[3] == 0)
    event(i, 8)
    event(i, 56)
    is_('or is stopped', i, lambda s: s.u[2] == 0)
    i = mob('rabbit', (18, INT, var(4)))
    is_('a rabbit', i, lambda s: s.var == 4)
    tell(i, (18, INT, var(99)))
    is_('the killer', i, lambda s: s.var == 99)
    tell(i, (18, INT, var(6)))
    is_('there is no sixth', i, lambda s: s.var == 99)
    event(i, 1)
    tick(5)
    is_('it hops', i, lambda s: s.u[7] == 5)
    tick(11)
    is_('and lands', i, lambda s: s.u[7] == 0)
    i = mob('horse', (18, BYTE, b'\x20'), (19, INT, var(4 | 3 << 8)))
    is_('a horse, its markings, and it rears', i, lambda s: (s.var, s.var2, s.u[1], s.u[3]) == (4, 3, 1, 0))
    tell(i, (18, BYTE, b'\x10'))
    is_('it eats', i, lambda s: (s.u[1], s.u[3]) == (0, 1))
    i = mob('donkey', (18, BYTE, b'\x10'), (19, BOOL, T))
    tick()
    is_('a donkey with a chest eats', i, lambda s: s.has(CHEST) and near(f32(s.d[4]), .45) and s.d[5] == 0)
    tell(i, (18, BYTE, b'\x20'))
    tick()
    is_('it rears', i, lambda s: s.d[4] == 0 and near(f32(s.d[6]), .45))
    tick()
    is_('higher', i, lambda s: near(f32(s.d[6]), .72) and near(f32(s.d[7]), .45))
    i = mob('llama', (19, BOOL, T), (21, INT, var(2)))
    is_('a brown llama with a chest', i, lambda s: s.has(CHEST) and s.d[0] == 2)
    i = mob('mooshroom', (18, INT, var(1)))
    is_('a brown mooshroom', i, lambda s: s.d[0] == 1)
    i = mob('fox', (18, INT, var(1)), (19, BYTE, bytes([1 | 4 | 8 | 32])))
    tick(2)
    is_('a snow fox', i, lambda s: s.d[0] == 1 and s.has(SITTING, A, B) and not s.has(C) and near(f32(s.d[4]), .64 * .11 * math.pi) and near(f32(s.d[5]), .4) and near(f32(s.d[6]), .2))
    i = mob('panda', (21, BYTE, b'\4'), (22, BYTE, b'\0'))
    is_('brown is recessive', i, lambda s: s.d[0] == 0)
    tell(i, (22, BYTE, b'\4'))
    is_('from both parents', i, lambda s: s.d[0] == 4)
    tell(i, (21, BYTE, b'\1'), (23, BYTE, b'\x08'), (18, INT, var(5)), (20, INT, var(3)))
    tick()
    is_('a lazy panda sits, sad and eating', i, lambda s: s.d[0] == 1 and near(f32(s.d[4]), .15) and s.has(SITTING, A, C) and s.d[5] == 0)
    tell(i, (23, BYTE, b'\x14'))
    tick(2)
    is_('it rolls on its back', i, lambda s: not s.has(SITTING) and s.d[4] == 0 and near(f32(s.d[5]), .3) and near(f32(s.d[6]), .3) and s.d[7] == 2)
    i = mob('polar_bear', (18, BOOL, T))
    tick(3)
    is_('a bear stands up', i, lambda s: near(f32(s.d[4]), .5) and near(f32(s.d[5]), 1 / 3) and size(1.4, 2.1)(s))
    tell(i, (18, BOOL, F))
    tick(4)
    is_('and comes down', i, lambda s: s.d[4] == 0 and size(1.4, 1.4)(s))
    i = mob('bat', (16, BYTE, T))
    is_('a bat hangs', i, lambda s: s.u[0] & 1)
    i = mob('snow_golem', (16, BYTE, b'\0'))
    is_('a golem without its pumpkin', i, lambda s: s.has(SHEARED))
    i = mob('turtle', (18, BOOL, T), (19, BOOL, T))
    is_('a turtle with an egg digs', i, lambda s: s.has(A, B))
    i = mob('goat', (19, BOOL, F))
    event(i, 58)
    tick(4)
    is_('a goat with one horn lowers its head', i, lambda s: s.has(A) and not s.has(B) and near(f32(s.d[4]), math.radians(6)))
    event(i, 59)
    tick()
    is_('and lifts it', i, lambda s: near(f32(s.d[4]), math.radians(3)))
    i = mob('axolotl', (18, INT, var(4)), (19, BOOL, T))
    tick(5)
    is_('a blue axolotl plays dead', i, lambda s: s.d[0] == 4 and near(f32(s.d[1]), .5) and s.d[2] == s.d[3] == 0)
    i = mob('axolotl', (16, BOOL, T), (19, BOOL, T))
    tick(2)
    is_('a small one', i, lambda s: s.d[5] == 6 and s.d[6] == s.age)
    i = mob('parrot', (18, BYTE, b'\5'), (20, INT, var(3)))
    tick()
    is_('a cyan parrot sits', i, lambda s: s.d[0] == 3 and s.has(SITTING) and s.d[1] == 3)
    i = mob('nautilus', (18, BYTE, b'\5'))
    is_('a tame nautilus', i, lambda s: s.has(SITTING, TAME))
    i = mob('frog', (6, POSE, var(8)))
    is_('a frog croaks', i, lambda s: s.d[2] == s.age + 1 and s.d[1] == 0)
    tell(i, (6, POSE, var(9)))
    is_('and eats', i, lambda s: s.d[3] == s.age + 1 and s.d[2] == 0)
    i = mob('armadillo', (18, ARMADILLO, var(1)))
    tick()
    is_('an armadillo rolls up', i, lambda s: s.d[2] == s.age + 1 and not s.has(A))
    tick(6)
    is_('and is a ball', i, lambda s: s.has(A) and s.d[2] == s.age - 5)
    tell(i, (18, ARMADILLO, var(3)))
    tick()
    is_('it unrolls', i, lambda s: s.d[1] == s.age + 1 and s.d[2] == 0 and s.has(A))
    tell(i, (18, ARMADILLO, var(0)))
    tick()
    is_('it walks', i, lambda s: s.d[1:4] == [0, 0, 0] and not s.has(A))
    i = mob('bee', (18, BYTE, b'\x0e'))
    tick()
    is_('a bee with nectar has stung and rolls', i, lambda s: s.has(A, B) and near(f32(s.d[4]), .2) and s.d[5] == 0)
    i = mob('allay', (16, BOOL, T))
    tick(3)
    is_('an allay dances', i, lambda s: s.has(A, B) and f32(s.d[6]) == 3 and f32(s.d[7]) == 2)
    i = mob('squid')
    tick(3)
    is_('a squid on land', i, lambda s: near(f32(s.u[3]), -90 * (1 - .98 ** 3), 1e-3) and f32(s.u[1]) > f32(s.u[2]) > 0)
    i = mob('salmon')
    is_('a salmon is of the middle size', i, lambda s: s.var == 1 and size(.7, .4)(s))
    tell(i, (17, INT, var(2)))
    is_('a large one', i, lambda s: s.var == 2 and size(1.05, .6)(s))
    i = mob('pufferfish')
    is_('a pufferfish', i, size(.35, .35))
    tell(i, (17, INT, var(2)))
    is_('puffs up', i, lambda s: s.d[0] == 2 and size(.7, .7)(s))
    i = mob('tropical_fish', (17, INT, var(1 | 5 << 8 | 3 << 16 | 14 << 24)))
    is_('a tropical fish', i, lambda s: s.d[:4] == [1, 3, 14, 5])
    tell(i, (17, INT, var(1 | 7 << 8 | 3 << 16)))
    is_('with a pattern nobody knows', i, lambda s: s.d[:4] == [0, 3, 0, 0])
    i = mob('strider')
    stack = lambda item: var(1) + var(item) + b'\0\0'
    send((105, var(i) + b'\7' + stack(1)))
    is_('a saddle', i, lambda s: s.has(SADDLE))
    send((105, var(i) + b'\7\0'))
    is_('is taken off', i, lambda s: not s.has(SADDLE))

    # ---- people
    i = mob('villager', (19, VILLAGER, var(0) + var(5) + var(3)))
    is_('a farmer from the desert', i, lambda s: (s.var, s.var2, s.color) == (1, 5, 3))
    tell(i, (18, INT, var(40)))
    is_('shakes its head', i, lambda s: s.x[12] == 40)
    i = mob('zombie_villager', (21, VILLAGER, var(4) + var(1) + var(0)))
    is_('an armorer from the snow', i, lambda s: (s.d[4], s.d[3], s.d[1]) == (4, 2, 1))
    i = mob('iron_golem')
    event(i, 4)
    event(i, 11)
    tick()
    is_('a golem hits and has a flower', i, lambda s: (s.u[0], s.u[1]) == (9, 399))
    event(i, 34)
    is_('which it gives away', i, lambda s: s.u[1] == 0)
    i = mob('mannequin')
    is_('no layers of a skin', i, lambda s: s.d[0] == 0x7f)
    tell(i, (15, ARM, var(0)), (16, BYTE, b'\x7e'), (8, BYTE, b'\3'))
    tick(3)
    is_('all but the cape, and it uses its left hand', i, lambda s: s.d[0] == 1 and s.has(LEFTY, USING, USEOFF) and s.d[8] == 3)
    is_('it does not spin', i, lambda s: not s.has(SPIN))
    tell(i, (8, BYTE, b'\4'))
    is_('Riptide spins it', i, lambda s: s.has(SPIN) and not s.has(USING))
    tell(i, (8, BYTE, b'\0'))
    is_('it stops', i, lambda s: not s.has(USING) and not s.has(SPIN) and s.d[8] == 0)
    tell(i, (12, INT, var(4)), (13, INT, var(2)))
    is_('four arrows and two stingers in it', i, lambda s: s.d[0] == 1 | 4 << 8 | 2 << 16)
    tell(i, (16, BYTE, b'\x7f'), (12, INT, var(70000)))
    is_('more arrows than one can count', i, lambda s: s.d[0] == 255 << 8 | 2 << 16)
    tell(i, (12, INT, var(0)), (13, INT, var(0)), (19, OPTINT, var(1)))
    is_('none, and no parrots on a mannequin', i, lambda s: s.d[0] == 0)
    send((72, b'\1' + var(1) + struct.pack('>QQ', 0x1234567890abcdef, last[0] + 1) + var(6) + b'Parrot' + var(0)))
    i = mob('player')                           # the list of players knows it, else it would not be there
    tell(i, (16, BYTE, b'\x7f'), (19, OPTINT, var(3)), (20, OPTINT, var(9)))
    is_('a green parrot and a grey one', i, lambda s: s.d[0] == (3 | 5 << 3) << 24)
    tell(i, (19, OPTINT, var(0)))
    is_('the green one is gone', i, lambda s: s.d[0] == 5 << 27)

    # ---- clouds: AreaEffectCloud.clientTick
    made = lambda n: int(c.do('made minecraft:' + n, quiet=True)[1][0].split()[1])
    made('entity_effect')
    i = mob('area_effect_cloud')
    tick()
    check('nothing further than 32 blocks from the camera', made('entity_effect') == 0)
    send((79, var(1) + var(i)))
    send(add(i, num['area_effect_cloud'], 3, 5, 3))
    is_('a cloud is 6 wide', i, size(6, .5))
    tick()
    n = made('entity_effect')
    check('29 particles a tick', n == math.ceil(math.pi * 9), n)
    tell(i, (8, FLOAT, struct.pack('>f', 1.5)))
    is_('a smaller one', i, size(3, .5))
    tick(2)
    n = made('entity_effect')
    check('8 a tick', n == 16, n)
    tell(i, (8, FLOAT, struct.pack('>f', float('nan'))))
    tick()
    n = made('entity_effect')
    check('none without a radius', n == 0 and see(i).size[0] == 0, n)
    tell(i, (8, FLOAT, struct.pack('>f', 2)), (9, BOOL, T))
    tick(200)
    n = made('entity_effect')
    check('while it waits, two in every second tick', 140 < n < 260 and n % 2 == 0, n)
    tell(i, (9, BOOL, F))
    for name, options in ('dragon_breath', struct.pack('>f', 1)), ('flame', b''):
        tell(i, (10, 16, var(int(c.do('made minecraft:' + name, quiet=True)[1][0].split()[2])) + options))
        tick()
        n, m = made(name), made('entity_effect')
        check(f'13 of {name}', n == 13 and m == 0, (n, m))
    send((79, var(1) + var(i)))
    tick()
    check('the cloud is gone', made('flame') == 0)

    # ---- a pig's saddle: PB_SADDLE for entmodel.s
    i, saddle = mob('pig'), int(c.do('itemid minecraft:saddle', quiet=True)[1][0].split()[1])
    wears = lambda what: send((105, var(i) + b'\7' + what))
    wears(var(1) + var(saddle) + b'\0\0')
    is_('a saddled pig', i, lambda s: s.d[2] == 1 << 12)
    wears(b'\0')
    is_('without it', i, lambda s: s.d[2] == 0)

    # ---- somebody's charged spear hits something: entity event 2, for every living kind
    spear = int(c.do('itemid minecraft:wooden_spear', quiet=True)[1][0].split()[1])
    struck = lambda: (lambda v: v[0] == v[1])(c.do('heard minecraft:item.spear_wood.hit', quiet=True)[1][0].split()[1:])
    struck()
    for kind in 'mannequin', 'zombie':
        i = mob(kind)
        send((105, var(i) + b'\1' + var(1) + var(spear) + b'\0\0')); event(i, 2)
        check(f'a {kind} that uses nothing is not heard', not struck())
        tell(i, (8, BYTE, b'\3')); event(i, 2)
        check('one with a spear in its off hand is', struck())
        tick(5); event(i, 2)
        check('not twice in ten ticks', not struck())
        tell(i, (8, BYTE, b'\1')); tick(9); event(i, 2)
        check('nor for the empty hand', not struck())

    # ---- a fishing hook: fish.inc, items/fishing.rs
    def at(i):                                  # the entity's place
        for line in c.do('where %d' % i, quiet=True)[1]:
            return [float(v) for v in line.split()[1:4]]

    angler, cow = mob('mannequin'), mob('cow')
    i = mob('fishing_bobber', more=angler)
    is_("another's hook", i, lambda s: s.d[:2] == [0, 0])
    hook = lambda who: int(c.do('angler %d' % who, quiet=True)[1][0].split()[1])          # _fish_of: whose rod is drawn cast
    if FISHING:
        check('known before its first tick', hook(angler) == i and hook(cow) == 0, (hook(angler), i))
    else:
        print('--   known before its first tick: not tested, this program is without fishing.s')
    tell(i, (9, BOOL, T))
    is_('a fish bites', i, lambda s: s.d[1] == 1)
    tell(i, (9, BOOL, F), (8, INT, var(cow + 1)))
    tick()
    is_('it holds a cow', i, lambda s: s.d[:2] == [cow + 1, 0])
    want = [a + b for a, b in zip(at(cow), (0, 1.4 * .8, 0))]
    check('at 0.8 of its height', live.close(at(i), want, 1e-4), (at(i), want))
    speed = lambda: [int(v) for v in c.do('body', quiet=True)[1][0].split()[4:6]]       # 1/1000 a tick, its y
    before = speed()
    event(i, 31)
    check('reeling in a cow does not pull us', speed() == before, (before, speed()))
    tell(i, (8, INT, var(1)))                   # we are 0
    tick()
    me = c.pos()
    check('or us, at 1.44', live.close(at(i), [me[0], me[1] + 1.8 * .8, me[2]], 1e-3), (at(i), me))
    before = speed()
    event(i, 31)
    d = [(a - b) * 100 for a, b in zip(at(angler), at(i))]
    check('and pulls us a tenth of the way', abs(speed()[0] - math.dist(d, (0, 0, 0))) < 2 and abs(speed()[1] - before[1] - d[1]) < 2, (before, speed(), d))
    was = speed()
    event(i, 30)
    check('no other event does', speed() == was, speed())
    send((79, var(1) + var(cow))); tell(i, (8, INT, var(cow + 1))); tick()
    is_('what it held is gone', i, lambda s: s.d[0] == 0)
    own = mob('fishing_bobber', more=0)
    tell(own, (8, INT, var(1)))
    was = speed()
    event(own, 31)
    check('our own hook does not pull us', speed() == was, speed())
    for n in angler, i, own:
        send((79, var(1) + var(n)))

    # it glides to where the server has it in three ticks, and its own motion carries that place along: HookLerp
    i, g = mob('fishing_bobber', more=angler), struct.unpack('f', struct.pack('f', .03))[0]
    x, y, z = at(i)
    there = lambda dx, dy, ground=0: send((36, var(i) + var(0) + struct.pack('>3d3fB', x + dx, y + dy, z, 0, 0, 0, ground)))
    pos, aim, vel, left, bad = [x, y], None, 0., 0, []
    for n in range(9):
        if n in (0, 1, 4):                      # 1: the same place again, with nothing of its own in between; 4: a new one while it glides
            new = {0: (.9, 0), 1: (.9, 0), 4: (1.5, 1.2)}[n]
            there(*new)
            new = [x + new[0], y + new[1]]
            if not left or new != aim:
                aim, left = new, 3
        if left:
            pos = [a + (b - a) / left for a, b in zip(pos, aim)]
            left -= 1
        if FISHING:                             # it flies: gravity, its way, drag; client_hook_step
            vel -= g
            pos[1] += vel
            if left:
                aim = [aim[0], aim[1] + vel]
            vel *= .92
        tick()
        if not live.close(at(i)[:2], pos, 2e-4):
            bad.append((n, at(i)[:2], pos))
    check('a hook glides, its aim goes along', not bad, bad[:3])
    if FISHING:
        x, y, z = at(i)
        send((104, var(i) + b'\0')); there(0, 0, 1); tick(3)
        there(0, 0, 0); tick(4)                 # the flag comes a tick late: it rests on
        check('a hook on the ground stays there', live.close(at(i), (x, y, z), 2e-3), (at(i), y))
        there(0, 1, 0); tick(5)
        check('until it is lifted', not live.close(at(i)[1:2], (y + 1,), .1), (at(i), y))
    send((79, var(1) + var(i)))

    # ---- monsters
    for kind, wide in ('slime', .52), ('magma_cube', .52):
        i = mob(kind)
        is_(f'a {kind}', i, lambda s: s.d[0] == 1 and size(wide, wide)(s))
        tell(i, (18, INT, var(4)))
        is_('a big one', i, lambda s: s.d[0] == 4 and size(4 * wide, 4 * wide)(s))
    i = mob('phantom', (16, INT, var(4)))
    is_('a phantom', i, lambda s: s.d[0] == 4 and size(1.44, .8)(s))
    i = mob('creeper', (17, BOOL, T))
    tick()
    is_('a charged creeper', i, lambda s: s.d[2] & 1 and s.d[0] == 0 and s.d[6] == 30)
    tell(i, (16, INT, var(1)))
    tick(3)
    is_('it swells', i, lambda s: s.d[:2] == [3, 2])
    tell(i, (16, INT, var(-1)))
    tick()
    is_('and calms down', i, lambda s: s.d[:2] == [2, 3])
    tell(i, (18, BOOL, T))
    tick(2)
    is_('lit, it goes on', i, lambda s: s.d[:2] == [4, 3])
    i = mob('enderman', (16, OPTSTATE, var(9)))
    is_('an enderman carries a block', i, lambda s: s.d[0] == 9)
    heard = lambda: [int(v) for v in c.do('heard minecraft:entity.enderman.stare', quiet=True)[1][0].split()[1:]]
    stare = heard()[0]
    tell(i, (17, BOOL, T))
    check('angry, but not stared at: no sound', (h := heard())[1] != stare > 0, h)
    tell(i, (18, BOOL, T))
    tell(i, (17, BOOL, T))
    check('stared at, it screams', (h := heard())[1] == stare, h)
    tell(i, (17, BOOL, T))
    check('not again within 400 ticks', (h := heard())[1] != stare, h)
    for kind, bit, *entry in ('blaze', 0, 16, BYTE, T), ('ghast', 0, 16, BOOL, T), ('drowned', 13, 0, BYTE, b'\x10'), ('bogged', 7, 16, BOOL, T), \
            ('hoglin', 20, 18, BOOL, T), ('piglin', 20, 16, BOOL, T), ('piglin', 9, 18, BOOL, T), ('witch', 14, 17, BOOL, T), \
            ('piglin', 24, 19, BOOL, T), ('vindicator', 25, 16, BOOL, T), \
            ('pillager', 9, 17, BOOL, T), ('guardian', 18, 16, BOOL, T), ('elder_guardian', 18, 16, BOOL, T), ('skeleton', 2, 15, BYTE, b'\2'):
        i = mob(kind, tuple(entry))
        is_(f'{kind}: bit {bit}', i, lambda s: s.d[2] == 1 << bit)
    for kind, word, at in ('zombie', 0, 18), ('zombie', 5, 19), ('husk', 0, 18), ('skeleton', 0, 16), ('zombie_villager', 0, 20):
        i = mob(kind, (at, BOOL, T))
        is_(f'a {kind} changes, word {word}', i, lambda s: s.d[word] == 1)
    i = mob('vex', (16, BYTE, T))
    is_('a vex charges', i, lambda s: s.has(4))
    i = mob('evoker', (16, BOOL, T), (17, BYTE, b'\2'))
    tick()
    is_('an evoker casts', i, lambda s: s.d[1] == 2)
    tell(i, (17, BYTE, b'\0'))
    tick()
    is_('and celebrates', i, lambda s: s.d[1] == 6)
    i = mob('hoglin')
    event(i, 4)
    tick()
    is_('a hoglin hits', i, lambda s: s.d[3] == 9)
    i = mob('ravager')
    event(i, 39)
    tick(39)
    is_('a stunned ravager', i, lambda s: (s.d[2], s.d[3]) == (1, 0))
    tick()
    is_('roars', i, lambda s: (s.d[2], s.d[3]) == (0, 20))
    i = mob('shulker')
    is_('a shulker without a color', i, lambda s: s.d[0] == 16)
    tell(i, (17, BYTE, b'\x64'), (18, BYTE, b'\5'))
    tick(2)
    is_('a lime one peeks', i, lambda s: s.d[:2] == [5, 0] and near(f32(s.d[4]), .1) and near(f32(s.d[5]), .05) and size(1, 1.1)(s))
    tell(i, (16, DIR, var(1)))
    tick()
    is_('at the ceiling', i, lambda s: s.d[1] == 1 and size(1, 1)(s))
    i = mob('creaking', (16, BOOL, F))
    event(i, 4)
    event(i, 66)
    tick()
    is_('a creaking stands still, hits and is hit', i, lambda s: s.has(A) and s.d[1] == s.d[2] == s.age + 1 and s.d[3] == 0)
    tick(8)
    is_('the hit ends', i, lambda s: s.d[2] == 0 and s.d[1] == s.age - 7)
    i = mob('warden', (6, POSE, var(13)))
    is_('a warden comes out of the ground', i, lambda s: s.d[4] == s.age + 1)
    tell(i, (6, POSE, var(0)))
    event(i, 61)
    event(i, 62)
    tick()
    is_('its ears move, it booms', i, lambda s: near(f32(s.d[0]), .9) and s.d[2] == s.age and s.d[4] == 0)
    i = mob('breeze', (6, POSE, var(17)))
    tick()
    is_('a breeze shoots', i, lambda s: s.d[5] == s.age + 1 and s.d[1] == s.age + 1)
    tell(i, (6, POSE, var(15)))
    tick()
    is_('slides', i, lambda s: s.d[5] == 0 and s.d[3] == s.age + 1)
    tell(i, (6, POSE, var(0)))
    tick()
    is_('and slides back', i, lambda s: s.d[3] == 0 and s.d[4] == s.age + 1)
    i = mob('copper_golem', (16, RUST, var(3)), (17, COPPER, var(2)))
    tick()
    is_('a rusty golem drops something', i, lambda s: s.d[0] == 3 and s.d[3] == s.age + 1 and s.d[2] == s.d[4] == s.d[5] == 0 and s.d[6] == 1)
    send((105, var(i) + b'\7' + stack(1)))       # minecraft:stone, state 1
    is_('it has a stone on its antenna', i, lambda s: s.d[7] == 1)
    send((105, var(i) + b'\7\0'))
    is_('and has none', i, lambda s: s.d[7] == 0)
    aim = mob('cow')
    i = mob('wither', (17, INT, var(aim)), (19, INT, var(100)))
    tick(2)
    is_('a wither turns a head', i, lambda s: s.d[1] == 100 and near(abs(f32(s.d[2])), 20) and s.d[3] == 0)
    i = mob('sulfur_cube', (18, INT, var(2)), (19, INT, var(9)))
    tick()
    is_('a sulfur cube', i, lambda s: s.d[1] == 2 and s.d[2] == 9)

    # ---- things
    i = mob('armor_stand')
    is_('an armor stand at rest', i, lambda s: [f32(v) for v in s.x[:18]] == [0, 0, 0, 0, 0, 0, -10, 0, -10, -15, 0, 10, -1, 0, -1, 1, 0, 1] and s.has(C))
    tell(i, (16, ROT, struct.pack('>fff', 10, 20, 30)), (21, ROT, struct.pack('>fff', 1, 2, 3)))
    is_('posed', i, lambda s: [f32(v) for v in s.x[:6] + s.x[15:18]] == [10, 20, 30, 0, 0, 0, 1, 2, 3])
    event(i, 32)
    tick(4)
    is_('it wobbles', i, lambda s: s.d[0] == 5)
    tick(2)
    is_('and stops', i, lambda s: s.d[0] == 0)
    i = mob('oak_boat', (11, BOOL, T), (8, INT, var(5)), (9, INT, var(-1)), (10, FLOAT, struct.pack('>f', 3)))
    tick(2)
    is_('a boat is rowed on one side', i, lambda s: s.has(A) and not s.has(B) and near(f32(s.d[5]), math.pi / 4) and s.d[6] == 0 and s.d[0] == 3 and s.d[1] == -1 and f32(s.d[4]) == 1)
    send((44, var(i) + struct.pack('>f', 0)))
    is_('it is hit', i, lambda s: s.d[0] == 10 and s.d[1] == 1 and f32(s.d[4]) == 11)
    i = mob('minecart', (11, OPTSTATE, var(77)), (12, INT, var(9)))
    is_('a cart shows a block', i, lambda s: s.d[1:4] == [1, 77, 9])
    tell(i, (12, INT, var(-3)))
    is_('it hangs', i, lambda s: s.d[3] == -3)
    tell(i, (12, INT, var(0)))
    is_('told 0 is not the same as not told', i, lambda s: s.d[3] == -1 << 31)
    i = mob('furnace_minecart', (13, BOOL, T))
    is_('a burning one', i, lambda s: s.d[2] > 0)
    i = mob('tnt_minecart')
    event(i, 70)
    tick()
    is_('a lit one', i, lambda s: s.d[5] == 80)
    i = mob('end_crystal')
    is_('a crystal has a base', i, lambda s: s.has(A))
    tell(i, (9, BOOL, F))
    is_('or none', i, lambda s: not s.has(A))
    is_('and no beam', i, lambda s: s.x[1] == 0)
    tell(i, (8, OPTPOS, T + struct.pack('>q', -5 << 38 | (7 & 0x3ffffff) << 12 | (-3 & 0xfff))))
    is_('until it has a target', i, lambda s: s.x[1:5] == [1, -5, -3, 7])
    tell(i, (8, OPTPOS, F))
    is_('and none again', i, lambda s: s.x[1] == 0)
    # ---- leads (apply_packet.rs SetEntityLink)
    def leads():
        return {int(a): int(b) for _, a, b in (line.split() for line in c.do('leads', quiet=True)[1])}
    cow, fence, boat = mob('cow'), mob('leash_knot'), mob('oak_boat')
    link = lambda a, b: send((103, struct.pack('>ii', a, b)))
    link(cow, fence)
    link(boat, cow + 1000)
    now = leads()
    check('a cow at a fence, a boat at nothing yet', (now[cow], now[boat], now[fence]) == (fence, cow + 1000, 0), now)
    link(cow, 0)
    link(boat, cow)
    link(cow + 1000, cow)
    now = leads()
    check('let go, and tied to another', (now[cow], now[boat]) == (0, cow), now)
    # ---- the dragon (dragon.rs tick_remote_dragon): pose, distance to the podium, flap now and before
    i = mob('ender_dragon')
    at = [8 * (i % 50) - .5, 5, 8 * (i // 50) - .5]
    is_('a dragon hovers', i, lambda s: s.d[0] == 1)
    tick(3)
    is_('and beats its wings', i, lambda s: near(f32(s.d[4]), .3) and near(f32(s.d[5]), .2))
    for phase, pose in (0, 0), (1, 0), (2, 0), (3, 2), (4, 2), (5, 1), (6, 1), (7, 1), (8, 0), (9, 0), (10, 1), (-1, 0), (33, 0), (42, 0):
        tell(i, (16, INT, var(phase)))
        is_(f'its phase {phase}', i, lambda s: s.d[0] == pose)
    tick()
    is_('faster in the air', i, lambda s: near(f32(s.d[4]), .5) and near(f32(s.d[5]), .3))
    word = 1 | sum(round((v + 1) / 2 * 32766) << 3 + 15 * n for n, v in enumerate((.3, .5, -.4)))
    send((104, var(i) + bytes([word & 255, word >> 8 & 255]) + struct.pack('>I', word >> 16)))
    tick()
    is_('slower while it flies on, faster while it climbs', i, lambda s: near(f32(s.d[4]), .5 + .2 / 6 * 2 ** .5, 1e-4))
    tell(i, (15, BYTE, b'\1'))
    tick()
    is_('without a mind its wings are still', i, lambda s: f32(s.d[4]) == .5)
    tell(i, (15, BYTE, b'\0'), (16, INT, var(3)))
    tick()
    far = f32(see(i).d[1])
    floor = [y for y in (0, -64) if near(math.hypot(at[0], at[1] - y, at[2]), far, 1e-3)]
    check('how far it is from the podium', len(floor) == 1, (far, at))
    tell(i, (9, FLOAT, struct.pack('>f', 0)))
    flap = see(i).d[4]
    tick(3)
    is_('dead it rises', i, lambda s: floor and near(math.hypot(at[0], at[1] + .3 - floor[0], at[2]), f32(s.d[1]), 1e-3))
    is_('and flaps no more', i, lambda s: s.d[4] == s.d[5] == flap)
    i = mob('evoker_fangs')
    tick()
    is_('fangs wait', i, lambda s: s.d[0] == 22)
    event(i, 4)
    tick(2)
    is_('and bite', i, lambda s: s.has(A) and s.d[0] == 20)
    i = mob('tnt', (8, INT, var(20)))
    tick()
    is_('a fuse', i, lambda s: s.d[0] == 19 and s.d[2] == 0)
    tell(i, (9, STATE, var(118)))
    is_('it looks like another block', i, lambda s: s.d[2] == 118 and s.d[0] == 19)
    i = mob('interaction')
    is_('a hit box', i, size(1, 1))
    tell(i, (8, FLOAT, struct.pack('>f', 2.5)))
    is_('a wide one', i, size(2.5, 1))
    tell(i, (9, FLOAT, struct.pack('>f', .5)), (10, BOOL, T))
    is_('a low one', i, size(2.5, .5))
    tell(i, (8, FLOAT, struct.pack('>f', float('nan'))), (9, FLOAT, struct.pack('>f', -1)))
    is_('none', i, size(0, 0))
    i = mob('happy_ghast', (18, BOOL, T))
    is_('a happy ghast holds one by four leads', i, lambda s: s.has(A))
    tell(i, (18, BOOL, F))
    is_('no longer', i, lambda s: not s.has(A))
    i = mob('falling_block', more=118)
    is_('a falling block', i, lambda s: s.d[0] == 118)
    i = mob('experience_orb', (8, INT, var(37)))
    is_('an orb', i, lambda s: s.d[0] == 37)
    i = mob('arrow', (8, BYTE, b'\1'), (10, BOOL, T), (11, INT, var(7)))
    tick()
    is_('a tipped arrow hits', i, lambda s: s.x[0] == 1 | 4 | 32 and s.x[1] == 6)
    i = mob('trident', (8, BYTE, b'\2'))
    is_('a trident goes through', i, lambda s: s.x[0] == 256)
    i = mob('wither_skull', (8, BOOL, T))
    is_('a blue skull', i, lambda s: s.x[0] == 128)

    print('client ended with', c.stop())
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    sys.exit(bool(live.bad))


if __name__ == '__main__':
    main()
