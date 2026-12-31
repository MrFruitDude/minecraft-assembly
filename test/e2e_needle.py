"""Compass, recovery compass and clock in the hotbar of the game itself, in a world of our own and on a real local server: which of the
pictures of the install lies in the slot, against the one the angle asks for. src/gui.s needle, src/overlay.s world_of.

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_needle.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_needle). A world that passed is deleted."""
import io, math, os, pathlib, shutil, sys, zipfile, zlib, struct

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_needle'
assert 'build' in OUT.parts                                 # it is emptied first
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def png(b):
    """16 x 16 pictures of the install, 8 bits a channel or a palette -> RGBA rows"""
    w, h, depth, kind = struct.unpack('>IIBB', b[16:26]); at = 8; data = b''; pal = trns = b''
    while at < len(b):
        n, k = struct.unpack('>I4s', b[at:at + 8]); body = b[at + 8:at + 8 + n]; at += n + 12
        if k == b'IDAT': data += body
        elif k == b'PLTE': pal = body
        elif k == b'tRNS': trns = body
    ch = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[kind]; raw = zlib.decompress(data); bits = ch * depth; line = (w * bits + 7) // 8; bpp = max(1, bits // 8)
    prev = bytearray(line); out = []
    for y in range(h):
        f = raw[y * (line + 1)]; r = bytearray(raw[y * (line + 1) + 1:(y + 1) * (line + 1)])
        for i in range(line):
            a = r[i - bpp] if i >= bpp else 0; u = prev[i]; c = prev[i - bpp] if i >= bpp else 0
            p = a + u - c; pa, pb, pc = abs(p - a), abs(p - u), abs(p - c)
            r[i] = (r[i] + (0, a, u, (a + u) // 2, a if pa <= pb and pa <= pc else u if pb <= pc else c)[f]) & 255
        prev = r
        for x in range(w):
            if depth < 8:
                v = r[x * depth // 8] >> (8 - depth - x * depth % 8) & (1 << depth) - 1; s = (v,)
                if kind == 0: s = (v * 255 // ((1 << depth) - 1),)
            else: s = tuple(r[x * ch:x * ch + ch])
            if kind == 3: q = tuple(pal[s[0] * 3:s[0] * 3 + 3]) + (trns[s[0]] if s[0] < len(trns) else 255,)
            elif kind == 0: q = (s[0],) * 3 + (0 if len(trns) == 2 and trns[1] == s[0] else 255,)
            elif kind == 4: q = (s[0],) * 3 + (s[1],)
            elif kind == 2: q = s + (255,)
            else: q = s
            out.append(q)
    return out


def pictures():
    for p in sorted((pathlib.Path.home() / 'Library/Application Support/minecraft/versions').glob('*26.4.1*/*.jar')):
        z = zipfile.ZipFile(p)
        if 'assets/minecraft/lang/deprecated.json' in z.namelist():
            get = lambda n, k: [png(z.read(f'assets/minecraft/textures/item/{n}_{i:02}.png')) for i in range(k)]
            return {'compass': get('compass', 32), 'recovery_compass': get('recovery_compass', 32), 'clock': get('clock', 64)}
    print('SKIP: no install'); sys.exit(0)


class Slots:
    def __init__(self, g): self.g = g; self.pics = pictures()
    def seen(self, slot, item, name='slot'):
        """the number of the picture in a slot of the hotbar, and how far off it is"""
        w, h, px = self.g.shot(name); k = self.g.gui_scale()
        x0, y0 = (w // k - 182) // 2 + 3 + 20 * slot, h // k - 19
        x0 = (w - 182 * k) // 2 // k + 3 + 20 * slot if w % k else x0
        best = []
        for i, pic in enumerate(self.pics[item]):
            d = n = 0
            for y in range(16):
                for x in range(16):
                    q = pic[y * 16 + x]
                    if q[3] < 255: continue
                    at = (((y0 + y) * k + k // 2) * w + (x0 + x) * k + k // 2) * 4
                    d += sum(abs(px[at + c] - q[c]) for c in range(3)); n += 3
            best.append((d / max(n, 1), i))
        return min(best)


def turn(a, b, n): return min((a - b) % n, (b - a) % n)


def part(where, g, cmd, sl, death):
    me = 'Player' if where == 'server' else '@s'
    do = lambda line, n=6: (cmd(line.replace('@s', me)), g.wait(n))
    do('gamerule advance_time false'); do('gamemode creative @s'); do('clear @s')
    do('fill -8 149 -8 24 149 24 minecraft:stone'); do('fill -8 150 -8 24 153 24 minecraft:air')
    do('setworldspawn 20 150 4')
    for i, what in enumerate(('compass', 'clock', 'recovery_compass')): do(f'item replace entity @s hotbar.{i} with minecraft:{what}')
    do('item replace entity @s hotbar.3 with minecraft:compass[minecraft:lodestone_tracker={target:{dimension:"minecraft:overworld",pos:[I;4,150,20]},tracked:0b}]')
    def points(slot, item, to, yaw, pos=(4.5, 4.5)):
        a = math.atan2(to[1] + .5 - pos[1], to[0] + .5 - pos[0]) / (2 * math.pi)
        v = (a + .5 - ((yaw / 360) % 1 - .25)) % 1
        want = (16 + math.floor(v * 32 + .5)) % 32
        off, got = sl.seen(slot, item, f'{where}_{item}_{slot}_{yaw}')
        check(f'{where}: {item} {slot} looking to {yaw}', off < 12 and turn(got, want, 32) <= 1, (got, 'wanted', want, 'off', round(off, 1)))
        return got
    seen = set()
    for yaw in (0, 90, -90, 180, 37):
        do(f'tp @s 4.5 150 4.5 {yaw} 10'); g.wait(110)
        seen.add(points(0, 'compass', (20, 4), yaw)); points(3, 'compass', (4, 20), yaw)
    check(f'{where}: it moves', len(seen) > 3, seen)
    for when, want in ((6000, 0), (18000, 32)):
        do(f'time set {when}'); g.wait(160)
        off, got = sl.seen(1, 'clock', f'{where}_clock_{when}')
        check(f'{where}: the clock at {when}', off < 12 and turn(got, want, 64) <= 1, (got, 'wanted', want, 'off', round(off, 1)))
    spins = {sl.seen(2, 'recovery_compass', f'{where}_spin')[1] for _ in range(6) if not g.wait(9)}
    check(f'{where}: without a death it spins', len(spins) > 1 or death is None, spins)
    if death:
        do('gamerule keep_inventory true'); do('tp @s 4.5 150 -4.5'); do('kill @s', 20); death(); g.wait(20)
        do('gamemode creative @s'); do('tp @s 4.5 150 4.5 90 10'); g.wait(110)
        points(2, 'recovery_compass', (4, -5), 90)
    # to look at: in the hand, in a frame, on the ground
    do('setblock 4 151 8 minecraft:stone'); do('summon minecraft:item_frame 4 151 7 {Facing:2b,Item:{id:"minecraft:compass",count:1}}')
    do('summon minecraft:item 3.5 150 6.5 {Item:{id:"minecraft:compass",count:1},PickupDelay:32767}'); do('tp @s 4.5 150 5.5 0 5'); g.wait(30); g.shot(where + '_look')


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach(); sl = Slots(g)
    def respawn():
        g.send('respawn'); g.wait(20)
    try:
        g.ready(); g.send('spawning 0')
        g.send('chat /tp @s 4.5 150 4.5'); g.wait(3); g.ready()    # the land there first: he starts far from it
        part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)), sl, respawn)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20); part('server', g, s.command, sl, respawn)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_needle: %d failures' % len(bad)); sys.exit(bool(bad))


if __name__ == '__main__': main()
