"""The advancements screen in the game itself: in a world of our own (a pack with the row mcasm/advancements), then on a real local
server. The key opens and closes it, the pause menu has it, and an advancement that is granted shows.

    E2E_BIN=... [E2E_PACK=...] tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_adv.py [OUTDIR]

Everything stays on 127.0.0.1 and in build/e2e_adv."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, read_bmp, ESC

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_adv'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
PAUSE, ADV, KEY_L = 19, 28, 37           # SC_* of ui.inc, kVK_ANSI_L
W, H = 427, 240
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok:
        bad.append(what)


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    pack = os.environ.get('E2E_PACK')
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', *(['--pack', pack] if pack else []),
             size=(854, 480), name='own')

    def inside():
        """How many of the window's inner pixels are not black: without any advancement it is black with two lines of text"""
        g.send(f'shot {OUT}/t.bmp'); g.wait(1)
        w, h, px = read_bmp(f'{OUT}/t.bmp')[:3]
        x0, y0 = (W - 252) // 2 + 9, (H - 140) // 2 + 18
        at = [px[(y * 2 * w + x * 2) * 4:(y * 2 * w + x * 2) * 4 + 3] for y in range(y0 + 2, y0 + 111, 3) for x in range(x0 + 2, x0 + 232, 3)]
        return sum(max(p) > 8 for p in at) / len(at)

    def round_(where, grant):
        g.tap(KEY_L); g.wait(5)
        check(where + ': the key opens it', g.screen() == ADV, g.screen())
        g.shot(where + '_before'); before = inside()
        g.tap(KEY_L); g.wait(2)
        check(where + ': and closes it', g.screen() == 0, g.screen())
        grant(); g.wait(30)
        g.shot(where + '_granted')
        g.tap(ESC); g.wait(2)
        check(where + ': paused', g.screen() == PAUSE, g.screen())
        px, py = (W - 212) // 2, (H - 166) // 4
        g.send('mouse %d %d' % ((px + 50) * 2, (py + 84) * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(5)
        check(where + ': from the pause menu', g.screen() == ADV, g.screen())
        g.shot(where + '_after')
        check(where + ': something is there', inside() > .9, (before, inside()))
        g.tap(ESC); g.wait(2)
        check(where + ': back to the pause menu', g.screen() == PAUSE, g.screen())
        g.tap(ESC); g.wait(2)
        check(where + ': and on', g.screen() == 0, g.screen())

    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.wait(20)
        if pack:
            round_('own', lambda: g.send('chat /advancement grant @s through minecraft:story/mine_diamond'))
        else:
            print('SKIP own world: no E2E_PACK')
        s.command(f'advancement revoke {ME} everything')
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        g.wait(30)
        s.command(f'advancement revoke {ME} everything'); g.wait(20)
        round_('server', lambda: s.command(f'advancement grant {ME} through minecraft:story/mine_diamond'))
    finally:
        g.kill(); (OUT / 't.bmp').unlink(missing_ok=True)
    print('e2e_adv:', len(bad), 'failures', bad); sys.exit(bool(bad))


main()
