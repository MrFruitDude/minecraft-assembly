"""A server's maps (packet 53, map_item_data) through play.s and remote.s into maps.s, against a second reading in this file. No server.

    RUN=.../run python3 -B test/remote_maps.py          (test/remote.sh builds it)
"""
import random, shutil, struct

import remote_live as live
from remote_tags import nbt, var

FOLDER = live.ROOT / 'build/t_remote/maps'
check = live.check


def packet(ident, scale=0, locked=False, decos=None, patch=None):   # decos: (type, x, z, turn, name or None); patch: x, z, w, h, colours
    out = var(ident) + struct.pack('>bB', scale, locked)
    if decos is None:
        out += b'\0'
    else:
        out += b'\1' + var(len(decos)) + b''.join(var(t) + struct.pack('>bbb', x, z, r) + (b'\0' if n is None else b'\1' + n) for t, x, z, r, n in decos)
    if patch is None:
        return out + b'\0'
    x, z, w, h, c = patch
    return out + bytes([w, h, x, z]) + var(len(c)) + bytes(c)


class Map:                              # MapItemSavedData as a client has it
    def __init__(self):
        self.c = bytearray(16384)

    def patch(self, x, z, w, h, c):
        for i, v in enumerate(c[:w * h]):
            px, pz = x + i % w, z + i // w
            if px < 128 and pz < 128:
                self.c[px + pz * 128] = v

    def sum(self):
        return sum((i + 1) * v for i, v in enumerate(self.c)) & 0xffffffff


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    c = live.Client()
    c.do('bare', quiet=True)

    def send(body, want=0):
        out = c.do('packet 53 ' + body.hex(), quiet=True)[1]
        if out != [f'packet {want}']:
            check('the packet is taken', False, out)

    def seen(ident):
        out = c.do(f'map {ident}', quiet=True)[1]
        return ([int(v) & (1 if i == 1 else -1) for i, v in enumerate(out[0].split()[1:])], [tuple(l.split(' ', 6)[1:]) for l in out[1:]]) if out else None

    check('nobody knows map 7', seen(7) is None, seen(7))
    m, rnd = Map(), random.Random(5)
    whole = (0, 0, 128, 128, rnd.randbytes(16384))
    send(packet(7, 2, True, [], whole)); m.patch(*whole)
    check('a whole map, scale 2, locked', seen(7) == ([2, 1, 0, m.sum()], []), seen(7))

    text = nbt('Home')
    decos = [(0, -128, 127, 3, None), (10, 5, -6, 8, text), (26, 0, 0, 19, nbt({'text': 'x', 'bold': True})), (39, 1, 2, -1, None), (40, 1, 1, 1, None), (6, 9, 9, 0, None)]
    send(packet(7, 2, False, decos))
    want = [('player', '-128', '127', '3', '0', ''), ('white_banner', '5', '-6', '8', '8', 'Home'), ('red_x', '0', '0', '3', '10', ''),
            ('warm_ocean_ruins', '1', '2', '15', '0', ''), ('player_off_map', '9', '9', '0', '0', '')]
    got = seen(7)
    check('decorations, two with names; a type nobody has is left out; no pixel changes, no lock', got == ([2, 0, 5, m.sum()], want), got)
    p = (100, 120, 40, 20, rnd.randbytes(800)); m.patch(*p)
    send(packet(7, 2, False, None, p)); got = seen(7)
    check('a rectangle over the edge, the decorations stay', got == ([2, 0, 5, m.sum()], want), got)
    for i in range(200):                # any size, with too few or too many colours
        w = rnd.randint(1, 255); h = rnd.randint(0, min(255, 30000 // w))   # the harness takes lines of 64 KB
        n = rnd.choice((w * h, rnd.randint(0, w * h), w * h + 3, w - 1, 0))
        p = (rnd.randint(0, 255) if i % 2 else rnd.randint(0, 100), rnd.randint(0, 130), w, h, rnd.randbytes(n)); m.patch(*p)
        send(packet(7, 2, False, None, p))
    got = seen(7)
    check('200 rectangles, some with colours missing', got == ([2, 0, 5, m.sum()], want), got)
    send(packet(7, 2, False, [])); check('an empty list takes them away', seen(7) == ([2, 0, 0, m.sum()], []), seen(7))
    send(packet(-3, -1, False, [(1, 0, 0, 0, None)] * 300)); got = seen(-3)
    check('a negative number, 300 frames', got is not None and got[0][:3] == [0, 0, 300] and seen(7)[0][3] == m.sum(), got and got[0])
    whole = packet(7, 2, False, decos, (0, 0, 9, 9, bytes(81)))
    for n in range(len(whole)):         # cut anywhere: refused, nothing lost
        c.do('packet 53 ' + whole[:n].hex(), quiet=True)
    check('cut packets change nothing', seen(7) == ([2, 0, 0, m.sum()], []), seen(7))
    check('no file is written', not [p for p in (FOLDER / 'home').rglob('*') if 'map' in p.name], list((FOLDER / 'home').rglob('*'))[:9])
    c.stop()
    print('all passed' if not live.bad else f'{len(live.bad)} failures')
    raise SystemExit(bool(live.bad))


if __name__ == '__main__':
    main()
