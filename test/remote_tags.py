"""Names, teams, scores, riders and poses of remote.s with packets written here: no server, no window.

    python3 -B test/remote_tags.py          (after build/t_remote/build.sh)
"""
import json, pathlib, shutil, struct, sys

import remote_live as live

FOLDER = live.ROOT / 'build/t_remote/tags'


def var(v):
    v &= 0xffffffff
    out = b''
    while v > 127:
        out += bytes([v & 127 | 128])
        v >>= 7
    return out + bytes([v])


def string(s):
    return var(len(s.encode())) + s.encode()


def nbt(v):                             # a text component; only strings, flags and compounds
    def body(v):
        if isinstance(v, str):
            return struct.pack('>H', len(v.encode())) + v.encode()
        if isinstance(v, bool):
            return bytes([v])
        return b''.join(bytes([kind(x)]) + body(k) + body(x) for k, x in v.items()) + b'\0'

    def kind(v):
        return 8 if isinstance(v, str) else 1 if isinstance(v, bool) else 10
    return bytes([kind(v)]) + body(v)


def team(name, method, prefix='', suffix='', vis=0, color=None, options=0, who=()):
    out = string(name) + bytes([method])
    if method in (0, 2):
        out += nbt(name) + nbt(prefix) + nbt(suffix) + var(vis) + var(0)
        out += (b'\0' if color is None else b'\1' + var(color)) + bytes([options])
    if method in (0, 3, 4):
        out += var(len(who)) + b''.join(map(string, who))
    return 112, out


def objective(name, method, title='', fmt=None):
    return 109, string(name) + bytes([method]) + (nbt(title) + var(0) + form(fmt) if method != 1 else b'')


def form(fmt):                          # None, 0, {style} or a text
    return b'\0' if fmt is None else b'\1' + (var(0) if fmt == 0 else var(1) + nbt(fmt) if isinstance(fmt, dict) else var(2) + nbt(fmt))


def score(who, name, value, fmt=None):
    return 113, string(who) + string(name) + var(value) + b'\0' + form(fmt)


def add(ident, kind, x, y, z):
    return 1, var(ident) + struct.pack('>QQ', 0x1234567890abcdef, ident) + var(kind) + struct.pack('>ddd', x, y, z) + b'\0\0\0\0' + var(0)


def data(ident, *entries):
    return 102, var(ident) + b''.join(bytes([i]) + var(s) + v for i, s, v in entries) + b'\xff'


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)

    def send(p, want=0):
        ok, out = c.do('packet %d %s' % (p[0], p[1].hex()), quiet=True)
        if out != [f'packet {want}']:
            check(f'packet {p[0]} is taken', False, out)

    def names():
        out = {}
        for line in c.do('names', quiet=True)[1]:
            head, name, below = line.split('|')
            _, what, flags, height, swim, bits = head.split()
            out[what.removeprefix('minecraft:')] = name, int(flags), float(height), below, bool(int(bits) & 2048)
        return out

    def expect(what, kind, *want):
        got = names().get(kind)
        check(what, got is not None and all(w is ... or w == g or isinstance(w, str) and live.drawn(w) == live.drawn(g) for w, g in zip(want, got)), got)

    x, y, z = c.pos()
    num = {k: int(c.do('type minecraft:' + k, quiet=True)[1][0].split()[1]) for k in ('cow', 'pig', 'player', 'mannequin', 'camel', 'warden', 'sniffer', 'goat')}
    uid = '12345678-90ab-cdef-0000-%012x'
    S = '\u00a7'

    for i, kind in enumerate(('cow', 'pig', 'mannequin', 'camel', 'warden', 'sniffer', 'goat')):
        send(add(100 + i, num[kind], x + i, y, z))
    own = {k: v[2] for k, v in names().items()}
    expect('no name', 'cow', '-', 0)
    send(data(100, (2, 6, b'\1' + nbt({'text': 'Bessie', 'bold': True, 'color': 'red'}))))
    expect('a styled name', 'cow', f'{S}c{S}lBessie{S}r', 0)
    send(data(100, (3, 8, b'\1')))
    expect('always visible', 'cow', ..., 2)
    send(data(100, (2, 6, b'\1' + nbt({'text': 'hex', 'color': '#f05050'}))))
    expect('the nearest of the 16 colors', 'cow', f'{S}chex{S}r')
    send(data(100, (2, 6, b'\1' + nbt('Bess'))))
    expect('a plain name', 'cow', 'Bess', 2)

    cow = uid % 100
    send(team('r', 0, '<', '>', color=9, who=[cow]))
    expect('a team', 'cow', f'{S}9<{S}9Bess{S}9>', 10)
    send(team('r', 2, {'text': 'P', 'color': 'gold'}, '', color=None))
    expect('changed, without a color', 'cow', f'{S}r{S}6P{S}r{S}r{S}rBess{S}r', 10)
    send(team('b', 0, '', '', color=1))
    send(team('b', 3, who=[cow]))
    expect('joins another one', 'cow', f'{S}1{S}1Bess{S}1', 10)
    send(team('r', 4, who=[cow]))
    expect('leaving the old one changes nothing', 'cow', f'{S}1{S}1Bess{S}1', 10)
    send(team('b', 2, vis=1))
    expect('never', 'cow', '-', 0)
    send(team('b', 2, vis=2))
    expect('hidden from other teams, we have none', 'cow', ..., 10)
    send(data(100, (0, 0, b'\x20')))
    expect('invisible', 'cow', '-', 0)
    send(data(100, (0, 0, b'\0')))
    send(team('b', 4, who=[cow]))
    expect('leaves', 'cow', 'Bess', 2)
    send(team('unknown', 3, who=[cow]))
    expect('a team nobody knows', 'cow', 'Bess', 2)
    send(team('b', 1))
    send(team('r', 1))

    send(objective('o', 0, {'text': 'Pts', 'color': 'green'}))
    send(score(cow, 'o', -12))
    expect('a score that is not shown', 'cow', ..., ..., ..., '-')
    send((101, var(2) + string('o')))
    expect('a score', 'cow', ..., ..., ..., f'-12 {S}aPts{S}r')
    send(score(cow, 'o', 5, 'five'))
    expect('its own text', 'cow', ..., ..., ..., f'five {S}aPts{S}r')
    send(score(cow, 'o', 6))
    send(objective('o', 2, 'P', {'color': 'red', 'bold': True}))
    expect('a style for all', 'cow', ..., ..., ..., f'{S}c{S}l6{S}r P')
    send(objective('o', 2, 'P', {}))
    expect('an empty style', 'cow', ..., ..., ..., '6 P')
    send(objective('o', 2, 'P', 0))
    expect('blank', 'cow', ..., ..., ..., ' P')
    expect('nothing below the others', 'pig', ..., ..., ..., '-')
    send((81, string(cow) + b'\1' + string('o')))
    expect('reset', 'cow', ..., ..., ..., '-')
    send(score(cow, 'o', 6))
    send((81, string(cow) + b'\0'))
    expect('all reset', 'cow', ..., ..., ..., '-')
    send(score(cow, 'o', 6))
    send(objective('o', 1))
    send(objective('o', 0, 'P'))
    send((101, var(2) + string('o')))
    expect('an objective of the same name starts empty', 'cow', ..., ..., ..., '-')

    send((110, var(100) + var(1) + var(101)))
    expect('ridden', 'cow', ..., 6)
    send((110, var(100) + var(0)))
    expect('alone', 'cow', ..., 2)
    send((110, var(100) + var(1) + var(101)))
    send((79, var(1) + var(101)))
    expect('the rider is gone', 'cow', ..., 2)

    def pose(kind, ident, p, height, sneaks=False):
        send(data(ident, (6, 20, var(p))))
        expect(f'{kind} in pose {p}', kind, ..., ..., round(height, 3), ..., sneaks)
    for p, h in (5, 1.5), (3, .6), (1, .6), (4, .6), (2, .2), (7, .2), (0, 1.8):
        pose('mannequin', 102, p, h, p == 5)
    for kind, ident, p, h in (('cow', 100, 2, .2), ('camel', 103, 10, .945), ('warden', 104, 13, 1), ('warden', 104, 14, 1),
                              ('sniffer', 105, 14, own['sniffer']), ('goat', 106, 6, own['goat'] * .7)):
        pose(kind, ident, p, h)
        pose(kind, ident, 0, own[kind])
    # Entity.lookAt with Mth.atan2's table: (3, 4) ahead and 5 down. The own player stands at 0 0 0
    send((73, var(0) + struct.pack('>ddd', 3, -5, 4) + b'\0'))
    look = [float(v) for v in c.do('pos', quiet=True)[1][0].split()[4:6]]
    check('told to look somewhere', live.close(look, (-36.87, 45), 0.011), look)

    send(data(100, (2, 6, b'\0')))
    expect('the name is taken away', 'cow', '-', 0)

    print('- what hangs and what aims')
    num.update({k: int(c.do('type minecraft:' + k, quiet=True)[1][0].split()[1])
                for k in ('item_frame', 'glow_item_frame', 'painting', 'guardian', 'elder_guardian')})

    def facts(ident):                   # words 0..4, target, invisible, name
        for line in c.do('data', quiet=True)[1]:
            w = line.split()
            if w[2] == str(ident):
                return [int(v) for v in w[3:8]], int(w[8]), bool(int(w[9]) & 8192), w[10].removeprefix('minecraft:')

    def spawn(ident, kind, x, y, z, value):
        head, body = add(ident, num[kind], x, y, z)
        send((head, body[:-1] + var(value)))
    spawn(200, 'item_frame', -3, 5.5, 2.9, 4)
    check('a frame', facts(200) == ([-3, 5, 2, 4, 0], 0, False, '-'), facts(200))
    send(data(200, (0, 0, b'\x20'), (8, 12, var(1)), (10, 1, var(-3))))
    check('turned and invisible', facts(200) == ([-3, 5, 2, 1, 5], 0, True, '-'), facts(200))
    for want, got in (9, 5), (-1, 0):
        send(data(200, (8, 12, var(want))))
        check(f'direction {want}', facts(200)[0][3] == got, facts(200))
    send(data(200, (0, 0, b'\0'), (9, 7, var(3) + var(1) + var(0) + var(0))))
    check('its item', facts(200)[3] != '-' and not facts(200)[2], facts(200))
    send(data(200, (9, 7, var(0))))
    check('taken out', facts(200)[3] == '-', facts(200))
    # where the crosshair finds it: ItemFrame::bounds, 12 by 12 by 1 pixels, 16 by 16 with a map
    STEP = (0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)

    def hangs(block, face, w, h):
        mid = [b + .5 - s * .46875 for b, s in zip(block, STEP[face])]
        half = [.03125 if s else (h if a == 1 or face < 2 and a == 2 else w) / 2 for a, s in enumerate(STEP[face])]
        return [m - k for m, k in zip(mid, half)] + [m + k for m, k in zip(mid, half)]

    def box(ident):                     # its box, 1 for a frame, the name of the item
        for line in c.do('boxes', quiet=True)[1]:
            head, name = line.split('|')
            w = [int(v) for v in head.split()[1:]]
            if w[0] == ident:
                return [v / 100000 for v in w[1:7]], w[7], name

    def found(ident, what, want):
        got = box(ident)
        check(what, got[0] == want, (got, want))
        mid = [(a + b) / 2 for a, b in zip(want, want[3:])]
        for side in range(6):           # looked at from a block away, towards it
            eye = [m - s for m, s in zip(mid, STEP[side])]
            seen = c.do('pick6 %f %f %f %d' % (*eye, side), quiet=True)[1]
            check(f'{what}, found from side {side}', seen == [f'pick6 {ident}'], seen)
        eye = [mid[0], want[4] + .01, mid[2]]
        check(what + ', nothing above it', c.do('pick6 %f %f %f 5' % tuple(eye), quiet=True)[1] == ['pick6 0'])
    report = json.load(open(live.ROOT / 'build/pack/export/report_registries.json'))
    kinds, items = ({n: e['protocol_id'] for n, e in report['minecraft:' + k]['entries'].items()} for k in ('data_component_type', 'item'))
    apple, chart = items['minecraft:apple'], items['minecraft:filled_map']

    def item(ident, what, *parts):
        send(data(ident, (9, 7, var(1) + var(what) + var(len(parts)) + var(0) + b''.join(var(kinds['minecraft:' + k]) + v for k, v in parts))))
    for ident, kind in (210, 'item_frame'), (211, 'glow_item_frame'):
        for face in range(6):
            spawn(ident + 10 * face, kind, 40 + 4 * face, 70, -20, face)
            found(ident + 10 * face, f'{kind} {face}', hangs((40 + 4 * face, 70, -20), face, .75, .75))
            item(ident + 10 * face, chart, ('map_id', var(7)))
            found(ident + 10 * face, f'{kind} {face} with a map', hangs((40 + 4 * face, 70, -20), face, 1, 1))
            send((79, var(1) + var(ident + 10 * face)))
    spawn(212, 'item_frame', 40, 70, -20, 2)
    send(data(212, (8, 12, var(4))))
    found(212, 'turned to the west', hangs((40, 70, -20), 4, .75, .75))
    check('it is a frame without a name', box(212)[1:] == (1, ''), box(212))
    item(212, apple, ('custom_name', nbt({'text': 'Golden Fang', 'color': 'gold'})))
    check('the name of its item, plain', box(212)[1:] == (1, 'Golden Fang'), box(212))
    item(212, apple)
    check('an item without a name', box(212)[1:] == (1, ''), box(212))
    send((79, var(1) + var(212)))
    for face in 2, 3, 4, 5:
        spawn(213, 'painting', 60, 70, -20, face)
        found(213, f'painting {face}', hangs((60, 70, -20), face, 1, 1))
        check('a painting is no frame', box(213)[1] == 0, box(213))
        send((79, var(1) + var(213)))
    for value, face in (0, 3), (1, 3), (2, 2), (3, 3), (4, 4), (5, 5), (6, 3):
        spawn(201, 'painting', -.5, 64, -.5, value)
        check(f'a painting with {value}', facts(201)[0][:4] == [-1, 64, -1, face] and facts(201)[3] == 'kebab', facts(201))
    for value, face in (4, 4), (0, 4), (1, 4), (6, 4), (5, 5):
        send(data(201, (8, 12, var(value))))
        check(f'its direction {value}', facts(201)[0][3] == face, facts(201))
    for ident, kind in (202, 'guardian'), (203, 'elder_guardian'):
        spawn(ident, kind, 5, 5, 5, 0)
        send(data(ident, (17, 1, var(100))))
        check(f'{kind} aims at the cow', facts(ident)[0][1] == 0 and facts(ident)[0][2] & 1 and facts(ident)[1] == 100, facts(ident))
    send((79, var(1) + var(100)))
    check('the cow is gone', facts(202)[1] == facts(203)[1] == 0 and facts(202)[0][2] & 1, facts(202))
    send(data(202, (17, 1, var(0))))
    check('no target', facts(202)[1] == 0 and not facts(202)[0][2] & 1, facts(202))

    print('- sounds')
    def heard(name):
        return [int(v) for v in c.do(f'heard {name}', quiet=True)[1][0].split()[1:]]

    def sound(holder):
        send((120, holder + var(0) + struct.pack('>iiiffq', 8, 8, 8, 1, 1, 0)))

    pig = heard('minecraft:entity.pig.ambient')[0]
    sound(var(0) + string('minecraft:entity.pig.ambient') + b'\0')
    check('a sound by its name', heard('minecraft:entity.pig.ambient') == [pig, pig] and pig > 0, pig)
    sound(var(pig + 1))
    check('by its number', heard('minecraft:entity.pig.ambient')[1] == pig)
    sound(var(0) + string('mypack:horn') + b'\0')
    check('one that nobody has', heard('minecraft:entity.pig.ambient')[1] == -1)

    print('- small, angry, silent, and what a sniffer does')
    young = {}                          # name: width, height, eyes; Horizon's can_be_a_baby and Baby sizes, by hand here
    for line in """pig .45 .45 .40625|cow .45 .7 .69|bee .275 .25 .15|zombie .49 .98 .775|zombie_villager .49 .98 .67
piglin .49 .98 .78|zombified_piglin .49 .98 .78|wolf .3 .425 .34375|horse .97755 1.12 1.064|turtle .36 .12 .102
panda .65 .625 .28125|happy_ghast .95 .95 .46875|villager .49 .98 .63|sniffer .95 .875 .525|hoglin .75 .85 .625""".replace('\n', '|').split('|'):
        k, *v = line.split()
        young[k] = [float(n) for n in v]
    grown = 'parrot', 'slime', 'creeper', 'frog', 'piglin_brute', 'camel_husk'
    more = 'enderman', 'creaking', 'armor_stand', 'text_display', 'skeleton'
    num.update({k: int(c.do('type minecraft:' + k, quiet=True)[1][0].split()[1]) for k in (*young, *grown, *more)})
    PF_SILENT, BABY, AGGRESSIVE, ANGRY, A, B = 32768, 128, 1024, 1 << 12, 1 << 13, 1 << 14

    def words(ident):                   # age, flags, silent, (width, height, eyes), EN_DATA0
        for line in c.do('words', quiet=True)[1]:
            w = [int(v) for v in line.split()[1:]]
            if w[0] == ident:
                return w[1], w[2], bool(w[3] & PF_SILENT), [v / 10000 for v in w[4:7]], w[7:]

    def small(ident):
        w = words(ident)
        return bool(w[1] & BABY), w[3]

    for i, (k, size) in enumerate(young.items()):
        ident, at = 300 + i, 17 if k == 'piglin' else 16
        send(add(ident, num[k], 20, 5, 20 + i))
        before = small(ident)
        send(data(ident, (at, 8, b'\1')))
        got = small(ident)
        check(f'a small {k}', not before[0] and got[0] and live.close(got[1], size, 2e-4), got)
        send(data(ident, (33 - at, 8, b'\1')))
        same = small(ident)
        send(data(ident, (at, 8, b'\0')))
        check(f'only by its own entry, and it grows up: {k}', same == got and small(ident) == before, (same, small(ident)))
    for i, k in enumerate(grown):
        send(add(330 + i, num[k], 25, 5, 20 + i))
        before = small(330 + i)
        send(data(330 + i, (16, 8, b'\1')))
        check(f'{k} is never small', small(330 + i) == before and not before[0], small(330 + i))

    ident = {k: 300 + i for i, k in enumerate(young)}
    cow = ident['cow']
    send(data(cow, (4, 8, b'\1')))
    on = words(cow)[2]
    send(data(cow, (4, 8, b'\0')))
    check('silent, and not', on and not words(cow)[2])

    bee, wolf = ident['bee'], ident['wolf']

    def clock(now):                     # game time, no clocks
        send((116, struct.pack('>q', now) + b'\0'))
    clock(1000)
    send(data(bee, (18, 0, b'\0'), (19, 2, var(1400))))
    send(data(wolf, (22, 2, var(1400))))
    check('angry until 1400', words(bee)[4][9] & ANGRY and words(wolf)[4][9] > 0, (words(bee), words(wolf)))
    clock(1398)
    c.do('tick', quiet=True)
    check('still at 1399', words(bee)[4][9] & ANGRY and words(wolf)[4][9] > 0, (words(bee), words(wolf)))
    c.do('tick', quiet=True)
    check('then no more', not words(bee)[4][9] & ANGRY and words(wolf)[4][9] == 0, (words(bee), words(wolf)))
    clock(-5)
    send(data(bee, (19, 2, b'\xff' * 9 + b'\1')), 0)
    check('-1 is not angry', not words(bee)[4][9] & ANGRY, words(bee))
    for i, (k, at, word, bit) in enumerate((('enderman', 17, 2, 32), ('creaking', 17, 9, ANGRY))):
        send(add(340 + i, num[k], 30, 5, 20 + i))
        send(data(340 + i, (at, 8, b'\1')))
        on = words(340 + i)[4][word]
        send(data(340 + i, (at, 8, b'\0')))
        check(f'an angry {k}', on == bit and words(340 + i)[4][word] == 0, on)
    zombie = ident['zombie']
    send(data(zombie, (15, 0, b'\4')))
    on = words(zombie)[1] & AGGRESSIVE
    send(data(zombie, (15, 0, b'\3')))
    check('a zombie raises its arms', on and not words(zombie)[1] & AGGRESSIVE, words(zombie))
    send(add(345, num['text_display'], 30, 5, 30))
    send(data(345, (15, 0, b'\7')))
    check('a display is not aggressive', not words(345)[1] & AGGRESSIVE, words(345))

    sniffer = ident['sniffer']
    tall = words(sniffer)[3]
    for state, word in (1, 4), (2, 5), (3, 2), (4, None), (5, 1), (6, 3), (0, None), (9, 3), (0, None):
        c.do('tick', quiet=True)
        age = words(sniffer)[0]
        send(data(sniffer, (18, 35, var(state))))
        now, _, _, size, w = words(sniffer)
        began = [w[i] for i in range(1, 6)]
        want = word is not None and age == now and w[word] == age + 1 and sum(1 for v in began if v) == 1 or word is None and not any(began)
        low = state == 5
        check(f'a sniffer in state {state}', want and bool(w[9] & A) == (state == 4)
              and live.close(size, [tall[0], tall[1] - .4, .81] if low else tall, 2e-4), (age, now, w, size))
        c.do('tick', quiet=True)
        send(data(sniffer, (18, 35, var(state))))
        check('told again, it goes on', words(sniffer)[4] == w, words(sniffer)[4])

    send(add(350, num['armor_stand'], x, y, z))
    for flags, size, bits in (1, [.25, .9875, .9875], 0), (4, [.5, 1.975, 1.7775], A), (9, [.25, .9875, .9875], B), (17, [0, 0, 0], 0), (0, [.5, 1.975, 1.7775], 0):
        send(data(350, (15, 0, bytes([flags]))))
        w = words(350)
        check(f'an armor stand with {flags}', bool(w[1] & BABY) == (size[1] < 1) and live.close(w[3], size, 2e-4)
              and w[4][9] & (A | B) == bits and not w[1] & AGGRESSIVE, w)
    send(data(350, (2, 6, b'\1' + nbt('Stand'))))
    expect('its name does not show by itself', 'armor_stand', '-')
    send(data(350, (3, 8, b'\1')))
    send(team('h', 0, '<', '>', vis=1, color=9, who=[uid % 350]))
    expect('a team that hides names does not hide it', 'armor_stand', f'{S}9<{S}9Stand{S}9>', 2)
    send(data(350, (0, 0, b'\x20')))
    expect('nor does being invisible', 'armor_stand', f'{S}9<{S}9Stand{S}9>', 2)

    # one more than Horizon keeps ends the connection. All written first, or each would wait for a tick
    many = [objective(f'x{n}', 0, 'x') for n in range(1100)]
    for at in range(0, len(many), 50):
        c.p.stdin.write(''.join('packet %d %s\n' % (p, b.hex()) for p, b in many[at:at + 50]))
        for _ in many[at:at + 50]:
            c.answer(20)
    out = c.do('error', quiet=True)[1]
    check('too many objectives end it', 'teams and scores' in out[0], out)
    print('client ended with', c.stop())
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    sys.exit(bool(live.bad))


if __name__ == '__main__':
    main()
