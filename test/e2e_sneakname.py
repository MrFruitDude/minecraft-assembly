"""The name over another player on a real local server: standing and sneaking, near and far, in the open and behind a wall.

    E2E_BIN=... tools/mpserver/start.sh --name sneakname --seed 5 --distance 6 -- python3 -B test/e2e_sneakname.py [FOLDER]

Each picture is compared with the same scene while the player's team hides its names, above the head only. Everything stays on 127.0.0.1."""
import os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
while not (ROOT / 'Makefile').exists() or not (ROOT / 'tools').exists(): ROOT = ROOT.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from player import Player
from e2e_play import Game

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_sneakname'
ME, OTHER, Y = 'Player', 'Bobby', 150
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    (OUT / 'home/options.txt').write_text('renderClouds:"false"\n')                            # they drift between two pictures
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '5', size=(854, 480), name='sneakname')
    other = None
    try:
        g.ready(); g.wait(5); g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20)
        for c in ('forceload add 0 0 15 63', f'fill 0 {Y - 1} 0 8 {Y - 1} 50 stone', f'fill 0 {Y} 0 8 {Y + 7} 50 air', f'fill 0 {Y} 51 8 {Y + 9} 51 stone',
                  'gamerule minecraft:spawn_mobs false', 'gamerule minecraft:advance_time false', 'time set noon', 'weather clear', f'gamemode creative {ME}', 'team add t'):
            s.command(c)
        s.command(f'tp {ME} 4.5 {Y} 2.5 0 0'); g.wait(40)
        other = Player(s, OTHER); s.command(f'gamemode creative {OTHER}'); s.command(f'team join t {OTHER}')

        def stand(z):
            s.command(f'tp {OTHER} 4.5 {Y} {z} 180 0'); s.command(f'fill 0 {Y} {int(z) + 2} 8 {Y + 6} {int(z) + 2} stone')     # a plain back
            other.c.until('being there', lambda: abs(other.c.position[2] - z) < .01, 10); g.wait(30)
        def seen(name, z, crouch):
            """Pixels above the head that the name changes, and by how much at the most"""
            g.aim(4.5, Y + (1.9 if crouch else 2.2), z); r = []
            other.c.input(32 if crouch else 0); s.wait(4); g.wait(20)
            for rule in ('never', 'always'):
                s.command(f'team modify t nametagVisibility {rule}'); g.wait(12); r.append(g.shot(f'{name}_{rule}'))
            (w, h, a), (_, _, b) = r; n = most = 0
            for y in range(h // 4, h // 2 + 12):
                for x in range(w // 4, w * 3 // 4):
                    d = max(abs(a[(y * w + x) * 4 + c] - b[(y * w + x) * 4 + c]) for c in range(3))
                    n += d > 8; most = max(most, d)
            return n, most
        stand(8.5)
        up = seen('near', 8.5, False); check('standing: a name', up[0] > 300, up)
        low = seen('near_sneak', 8.5, True); check('sneaking: a name too', low[0] > 300, low); check('  fainter', low[1] < up[1], (low, up))
        s.command(f'fill 2 {Y} 5 6 {Y + 4} 5 stone'); g.wait(20)
        v = seen('wall', 8.5, False); check('standing behind a wall: seen through it', v[0] > 300, v)
        v = seen('wall_sneak', 8.5, True); check('sneaking behind a wall: not seen', v[0] < 20, v)
        s.command(f'fill 2 {Y} 5 6 {Y + 4} 5 air'); s.command(f'fill 0 {Y} 10 8 {Y + 6} 10 air')
        stand(30.5)
        v = seen('at28_sneak', 30.5, True); check('sneaking, 28 away: a name', v[0] > 15, v)
        s.command(f'fill 0 {Y} 32 8 {Y + 6} 32 air'); stand(40.5)
        v = seen('at38', 40.5, False); check('standing, 38 away: a name', v[0] > 15, v)
        v = seen('at38_sneak', 40.5, True); check('sneaking, 38 away: none', v[0] < 6, v)
    finally:
        if other: other.c.close()
        g.p.kill()
    print('e2e_sneakname: %d failures' % len(bad)); sys.exit(bool(bad))


main()
