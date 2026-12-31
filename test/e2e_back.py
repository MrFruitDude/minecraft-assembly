"""Pictures of the title's panorama, the blur behind a menu and the loading screens, in the game itself, to look at. No
server for these; test/e2e_over.py has the overlays.   usage: E2E_BIN=... e2e_back.py [OUTDIR]     Writes build/e2e_back."""
import os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'test'))
from e2e_play import *

ROOT = pathlib.Path(ROOT)                                          # e2e_play has a ROOT of its own, a string
OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_back'
assert 'build' in OUT.parts                                 # it is emptied first
TITLE, WORLDS, PAUSE, LOADING = 1, 2, 19, 24                      # SC_* of ui.inc
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/First'), '--seed', '7', '--radius', '8', size=(854, 480), name='back')
    w, h = 427, 240
    def press(x, y):
        g.send('mouse %d %d' % (x * 2, y * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)
    def detail(px, x0, x1, y0, y1):
        """Mean step between neighbours: how sharp a part of the picture is"""
        t = n = 0
        for y in range(y0, y1, 2):
            for x in range(x0, x1, 2):
                i = (y * 854 + x) * 4
                t += abs(px[i] - px[i + 4]) + abs(px[i + 1] - px[i + 5]); n += 1
        return t / n
    try:
        g.ready(); g.wait(40)
        sharp = g.shot('world')[2]
        g.tap(ESC); g.wait(2)
        check('Escape pauses', g.screen() == PAUSE, g.screen())
        soft = g.shot('pause')[2]
        a, b = detail(sharp, 20, 180, 20, 460), detail(soft, 20, 180, 20, 460)
        check('the world is blurred behind the menu', b < a * .5, (a, b))
        px, py = (w - 212) // 2, (h - 166) // 4
        press(px + 100, py + 156); g.wait(3)
        check('the title', g.screen() == TITLE, g.screen())
        for _ in range(60):
            time.sleep(.05); g.wait(1)
        t = g.shot('title')[2]
        check('the panorama is a picture', detail(t, 20, 180, 20, 460) > 1, detail(t, 20, 180, 20, 460))
        press(w // 2, h // 4 + 58); g.wait(1)
        check('the worlds', g.screen() == WORLDS, g.screen())
        g.shot('worlds')
        press(w // 2 + 20, 49 + 4 + 14)
        g.send('mouse %d %d' % ((w // 2 - 154 + 75) * 2, (h - 42) * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0')
        seen = 0
        for k in range(40):
            g.send(f'shot {OUT}/l.bmp')
            if g.screen() != LOADING: break
            seen += 1
            W, H, px_ = read_bmp(f'{OUT}/l.bmp'); write_png(f'{OUT}/loading{k:02}.png', W, H, px_)
            g.wait(1)
        check('the loading screen shows', seen > 0, g.screen())
        print('     frames of it:', seen)
        print('     ready after', g.ready(), 'ms')
    finally:
        g.kill(); (OUT / 'l.bmp').unlink(missing_ok=True)
    print('e2e_back:', len(bad), 'failures', bad); sys.exit(bool(bad))


main()
