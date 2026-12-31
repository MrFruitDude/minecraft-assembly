"""What lies over the whole screen (src/overlay.s) in the game itself, on a real local server: vignette, pumpkin,
powder snow, the block around the eyes, water, portal, nausea. The pictures are to look at; the checks compare them.

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_over.py [OUTDIR]

Everything stays on 127.0.0.1 and in build/e2e_over."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, read_bmp, write_png

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_over'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
F5 = 96                                 # kVK_F5
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok:
        bad.append(what)


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '5', size=(854, 480))

    icy = {}
    def look(name):
        """The picture's mean color, of the whole and of the left edge"""
        g.send(f'shot {OUT}/{name}.bmp'); g.wait(1)
        w, h, px = read_bmp(f'{OUT}/{name}.bmp')[:3]
        n = len(px) // (w * h)
        def mean(xs, ys):
            t = [0, 0, 0]
            for y in ys:
                for x in xs:
                    for k in range(3): t[k] += px[(y * w + x) * n + k]
            return [v / (len(xs) * len(ys)) for v in t]
        r = mean(range(0, w, 7), range(0, h * 3 // 4, 7)), mean(range(0, 40, 3), range(0, h * 3 // 4, 7))
        t = [(y * w + x) * n for y in range(0, 60, 2) for x in range(0, 60, 2)]
        icy[name] = sum(px[i + 1] - px[i] for i in t) / len(t)          # how far green is above red in the corner: ice is
        g.shot(name)
        return r
    bright = lambda c: sum(c) / 3

    try:
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        for c in (f'gamemode survival {ME}', f'clear {ME}', f'effect clear {ME}', 'time set noon', 'weather clear', 'gamerule advance_time false',
                  'fill 0 150 0 8 156 8 minecraft:air', 'fill 0 149 0 8 149 8 minecraft:stone', f'tp {ME} 4.5 150 2.5 0 0'):
            s.command(c)
        g.wait(40)
        first = look('vignette_first')
        g.wait(400)
        day = look('day')
        check('the vignette leaves in daylight', bright(day[1]) > bright(first[1]) + 3, (first, day))
        s.command(f'item replace entity {ME} armor.head with minecraft:carved_pumpkin'); g.wait(20)
        c = look('pumpkin')
        check('a pumpkin darkens the edge', bright(c[1]) < bright(day[1]) * .3, (day, c))
        s.command(f'clear {ME}'); g.wait(20)
        # all around, or the player crawls or is pushed out
        s.command('fill 3 150 1 5 152 3 minecraft:stone'); g.wait(5)
        c = look('wall')
        check('inside stone it is dark', bright(c[0]) < 30, c)
        s.command('fill 3 150 1 5 152 3 minecraft:air'); s.command(f'effect give {ME} minecraft:instant_health 1 5'); g.wait(10)
        s.command('fill 4 150 2 4 151 2 minecraft:nether_portal[axis=x]'); g.wait(30)
        c = look('portal')
        check('the portal is purple', c[0][2] > c[0][1] + 8, (day, c))
        s.command('fill 4 150 2 4 151 2 minecraft:air'); g.wait(40)
        c = look('after_portal')
        check('and fades', abs(bright(c[0]) - bright(day[0])) < 12, (day, c))
        s.command('fill 4 150 2 4 151 2 minecraft:powder_snow'); g.wait(150)
        s.command('fill 4 150 2 4 151 2 minecraft:air'); g.wait(3)
        c = look('snow')
        check('frost at the edge', icy['snow'] > icy['day'] + 25, icy)
        g.wait(120)
        s.command('fill 3 150 1 5 152 3 minecraft:water'); g.wait(120)
        look('water')
        s.command('fill 3 150 1 5 152 3 minecraft:air'); g.wait(5)
        s.command('fill 0 150 0 8 156 8 minecraft:air replace minecraft:water'); g.wait(60)
        s.command(f'item replace entity {ME} weapon.mainhand with minecraft:spyglass'); s.command(f'tp {ME} 4.5 150 2.5 0 20'); g.wait(20)
        before = look('scope_before')
        g.buttons(2); g.wait(30)
        c = look('scope')
        check('black beside the scope', bright(c[1]) < 3 < bright(c[0]), (before, c))
        g.tap(F5); g.wait(5)
        c = look('scope_third')
        check('from behind there is no scope', bright(c[1]) > 40, c)
        g.tap(F5); g.tap(F5); g.wait(5)
        g.buttons(0); g.wait(30)
        c = look('scope_after')
        check('the scope goes', abs(bright(c[0]) - bright(before[0])) < 5, (before, c))
        s.command(f'effect give {ME} minecraft:nausea 60'); g.wait(200)
        look('nausea')
        s.command(f'effect clear {ME}')
        s.command('fill 0 150 0 8 156 8 minecraft:air')
        s.command(f'gamemode creative {ME}'); g.wait(5)
        for where, name in (('the_nether', 'to_nether'), ('overworld', 'from_nether'), ('the_end', 'to_end')):
            s.command(f'execute in minecraft:{where} run tp {ME} 4.5 150 2.5')
            for _ in range(60):
                g.send(f'shot {OUT}/t.bmp')
                if g.num('screen') == 24:
                    w, h, px = read_bmp(f'{OUT}/t.bmp'); write_png(f'{OUT}/{name}.png', w, h, px)
                    break
                g.wait(1)
            check(name + ': the loading screen', (OUT / (name + '.png')).exists())
            if (OUT / (name + '.png')).exists():
                at = [px[(y * w + x) * 4:(y * w + x) * 4 + 3] for y in range(10, h, 40) for x in range(10, w, 40)]
                c = [sum(p[k] for p in at) / len(at) for k in range(3)]
                check(name + ': its background', max(abs(v - 20) for v in c) < 4 if name == 'to_end' else c[2] > c[1] + 60 and c[0] > c[1] + 20, c)
            g.wait(40)
        (OUT / 't.bmp').unlink(missing_ok=True)
    finally:
        g.kill()
    print('e2e_over:', len(bad), 'failures', bad); sys.exit(bool(bad))


main()
