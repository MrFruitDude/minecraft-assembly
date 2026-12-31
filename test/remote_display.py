"""Text, block and item displays as a server tells of them: packets written here, no server, no window.
The numbers are worked out by hand from Horizon's text_displays.rs (metadata, tick, move_to) and text_display.rs.

    python3 -B test/remote_display.py       (after build/t_remote/build.sh)
"""
import shutil, struct, sys

import remote_live as live
from remote_tags import add, data, nbt, var

FOLDER = live.ROOT / 'build/t_remote/display'
BYTE, INT, FLOAT, TEXT, STACK, STATE, VEC, QUAT = 0, 1, 3, 5, 7, 14, 39, 40
NAMES = 'kind bright state ctx linew back opac flags glow item count'.split()


class Shown:
    def __init__(self, line):
        w = line.split(' ', 37)
        v = [int(x) for x in w[2:37]]
        for n, x in zip(NAMES, v):
            setattr(self, n, x)
        v = [x / 10000 for x in v[len(NAMES):]]
        self.pos, self.mx = v[:3], v[3:19]
        self.srad, self.sstr, self.range, self.width, self.height = v[19:24]
        self.text = w[37]

    def __repr__(self):
        return str(vars(self))


def f(*v):
    return struct.pack('>%df' % len(v), *v)


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)

    def send(p):
        out = c.do('packet %d %s' % (p[0], p[1].hex()), quiet=True)[1]
        if out != ['packet 0']:
            check(f'packet {p[0]} is taken', False, out)

    def tick(n=1):
        for _ in range(n):
            c.do('tick', quiet=True)

    def see(i):
        for line in c.do('disp', quiet=True)[1]:
            if line.split()[1] == str(i):
                return Shown(line)

    def number(name):
        return int(c.do('type minecraft:' + name, quiet=True)[1][0].split()[1])

    def is_(what, i, test):
        s = see(i)
        check(what, bool(s and test(s)), s)

    def near(a, b, by=2e-4):
        return len(a) == len(b) and all(abs(x - y) <= by for x, y in zip(a, b))

    def go(i, x, y, z, yaw=0):
        send((129, var(i) + struct.pack('>6d', x, y, z, 0, 0, 0) + f(yaw, 0) + struct.pack('>i', 0) + b'\0'))

    text, block, item = map(number, ('text_display', 'block_display', 'item_display'))
    check('there are three kinds', len({text, block, item} - {-1}) == 3)

    send(add(1, text, 8, 5, 8))
    tick()
    is_('a text with nothing said of it', 1, lambda s: s.kind == 0 and s.linew == 200 and s.back == 0x40000000
        and s.opac == -1 and s.flags == 0 and s.bright == s.glow == -1 and s.range == s.sstr == 1 and s.srad == 0)
    is_('where it was put', 1, lambda s: near(s.pos, (8, 5, 8)))
    is_('in no other shape', 1, lambda s: near(s.mx, (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)))
    send(data(1, (23, TEXT, nbt({'text': 'Hello'})), (24, INT, var(80)), (25, INT, var(0x102030)),
              (26, BYTE, b'\x64'), (27, BYTE, b'\x0b'), (16, INT, var(7 << 4 | 12 << 20)), (22, INT, var(0xff00)),
              (17, FLOAT, f(2)), (18, FLOAT, f(.5)), (19, FLOAT, f(.25)), (20, FLOAT, f(3)), (21, FLOAT, f(4))))
    tick()
    is_('its words', 1, lambda s: s.text == 'Hello')
    is_('its width, background, opacity and flags', 1, lambda s: (s.linew, s.back, s.opac, s.flags) == (80, 0x102030, 100, 1 | 2 | 8))
    is_('its light and glow', 1, lambda s: (s.bright, s.glow) == (0x00C00070, 0xff00))
    is_('range, shadow and size', 1, lambda s: near((s.range, s.srad, s.sstr, s.width, s.height), (2, .5, .25, 3, 4)))

    # a change of shape: from 0 to 2 up and from 1 to 3 times as large, in four ticks
    send(data(1, (8, INT, var(0)), (9, INT, var(4)), (11, VEC, f(0, 2, 0)), (12, VEC, f(3, 3, 3))))
    for n in (1, 2, 3, 4, 4):
        tick()
        is_(f'{n} of 4 on its way', 1, lambda s: near((s.mx[13], s.mx[0], s.mx[5], s.mx[10]), (n / 2, 1 + n / 2, 1 + n / 2, 1 + n / 2)))
    half = .5 ** .5
    send(data(1, (9, INT, var(0)), (13, QUAT, f(0, 0, half, half)), (12, VEC, f(1, 2, 3)), (11, VEC, f(0, 0, 0))))
    tick()
    is_('a quarter turn, at once', 1, lambda s: near(s.mx, (0, 1, 0, 0, -2, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 1), 3e-4))

    # moves: at once, or in teleport_duration ticks
    go(1, 9, 5, 8)
    tick()
    is_('there at once', 1, lambda s: near(s.pos, (9, 5, 8)))
    send(data(1, (10, INT, var(4))))
    go(1, 13, 7, 8)
    for n in (1, 2, 3, 4, 4):
        tick()
        is_(f'{n} of 4 on the way there', 1, lambda s: near(s.pos, (9 + n, 5 + n / 2, 8)))
    send(data(1, (10, INT, var(0)), (13, QUAT, f(0, 0, 0, 1)), (12, VEC, f(1, 1, 1))))
    go(1, 13, 7, 8, 90)
    tick()
    is_('it turns with the entity', 1, lambda s: near(s.mx[:12], (0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0)))
    send(data(1, (15, BYTE, b'\3')))
    tick()
    is_('and faces the camera when told to', 1, lambda s: near(s.mx[:12], (-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, -1, 0)))

    send(add(2, block, 16, 5, 8))
    send(data(2, (23, STATE, var(1))))
    tick()
    is_('a block', 2, lambda s: (s.kind, s.state, s.text) == (1, 1, '-'))
    send(add(3, item, 24, 5, 8))
    send(data(3, (23, STACK, var(5) + var(1) + var(0) + var(0)), (24, BYTE, b'\x08')))
    tick()
    is_('an item in its frame', 3, lambda s: (s.kind, s.item, s.count, s.ctx) == (2, 1, 5, 8))
    send(data(3, (24, INT, var(2))))
    is_('a value of another kind is not taken', 3, lambda s: s.ctx == 8)

    # it rides: at its seat at once, whatever its duration
    boat = number('oak_boat')
    send(add(9, boat, 40, 5, 8))
    send(data(2, (10, INT, var(20))))
    send((110, var(9) + var(1) + var(2)))
    tick(2)
    is_('a rider sits', 2, lambda s: near((s.pos[0], s.pos[2]), (40, 8), .6))

    print('client ended with', c.stop())
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    sys.exit(bool(live.bad))


if __name__ == '__main__':
    main()
