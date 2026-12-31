"""The statistics screen in the game itself: in a world of our own, then on a real local server, which is asked for its numbers.

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_statscreen.py [OUTDIR]

Everything stays on 127.0.0.1 and in build/e2e_statscreen."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, read_bmp, ESC

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_statscreen'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
PAUSE, STATS = 19, 26                    # SC_* of ui.inc
W, H = 427, 240
bad = []


KEY_Q = 12                                                  # Events.h kVK_ANSI_Q


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok:
        bad.append(what)


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(854, 480), name='own')

    def press(x, y):
        g.send('mouse %d %d' % (x * 2, y * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)

    def tab():
        """The tab whose white line shows, 124 wide each from 27 on; the picture's rows of light text"""
        g.send(f'shot {OUT}/t.bmp'); g.wait(1)
        w, h, px = read_bmp(f'{OUT}/t.bmp')[:3]
        at = lambda x, y: tuple(px[(y * w + x) * 4:(y * w + x) * 4 + 3])
        return [i for i in range(3) if at((27 + 124 * i + 8) * 2, 21 * 2 + 1) == (255, 255, 255)]

    def round_(where, wait):
        g.tap(ESC); g.wait(2)
        check(where + ': paused', g.screen() == PAUSE, g.screen())
        px, py = (W - 212) // 2, (H - 166) // 4
        press(px + 150, py + 84); g.wait(wait)
        check(where + ': the statistics', g.screen() == STATS, g.screen())
        check(where + ': general', tab() == [0], tab())
        g.shot(where + '_general')
        for i, name in ((1, 'items'), (2, 'mobs')):
            press(27 + 124 * i + 62, 12); g.wait(1)
            # without cheats nothing was killed in our own world: no mobs, so that tab can't be chosen
            check(f'{where}: {name}', tab() == [i] if (where, i) != ('own', 2) else 1 in tab(), tab())
            g.shot(f'{where}_{name}')
        press(W // 2, H - 17); g.wait(1)
        check(where + ': done', g.screen() == PAUSE, g.screen())
        g.tap(ESC); g.wait(2)
        check(where + ': and on', g.screen() == 0, g.screen())

    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.wait(20)
        g.send('give minecraft:stick 5'); g.wait(2); g.send('drop 1'); g.wait(2)
        g.send('chat /summon minecraft:cow ~ ~ ~2'); g.wait(5)
        g.send('chat /damage @e[type=minecraft:cow,limit=1,sort=nearest] 100 minecraft:player_attack by @s'); g.wait(30)
        round_('own', 5)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        for c in (f'gamemode survival {ME}', f'clear {ME}', 'fill 0 150 0 8 156 8 minecraft:air', 'fill 0 149 0 8 149 8 minecraft:stone',
                  f'tp {ME} 4.5 150 2.5 0 0', f'item replace entity {ME} weapon.mainhand with minecraft:apple 7'):
            s.command(c)
        g.wait(30)
        g.tap(KEY_Q); g.wait(5)                                # the command drop does not tell a server
        s.command('summon minecraft:pig 4 150 6'); g.wait(10)
        s.command(f'damage @e[type=minecraft:pig,limit=1,x=4,y=150,z=6,sort=nearest] 100 minecraft:player_attack by {ME}'); g.wait(30)
        round_('server', 20)
    finally:
        g.kill(); (OUT / 't.bmp').unlink(missing_ok=True)
    print('e2e_statscreen:', len(bad), 'failures', bad); sys.exit(bool(bad))


main()
