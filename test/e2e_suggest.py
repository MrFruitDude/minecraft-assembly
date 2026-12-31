"""Command suggestions in the game itself, in a world of our own: the list comes while typing, Tab takes the command
and the game runs it. E2E_BIN=... python3 -B test/e2e_suggest.py; pictures in build/e2e_suggest."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'test')]
from e2e_play import Game

OUT = ROOT / 'build/e2e_suggest'
SLASH, TAB, RETURN = 44, 48, 36


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    pack = os.environ.get('E2E_PACK')
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '3', '--creative', *(['--pack', pack] if pack else []), size=(854, 480))
    try:
        g.ready(); g.wait(5)
        before = g.vit()
        g.tap(SLASH); g.wait(3)
        g.send('type kil'); g.wait(3)
        g.shot('list')
        g.tap(TAB); g.wait(2)                               # /kil alone is no command: without the list nothing happens
        g.shot('taken')
        g.tap(RETURN); g.wait(5)
        after = g.vit()
        g.shot('done')
    finally:
        g.p.kill()
    print('before:', before, '| after:', after)
    ok = before['health'] == 20 and after['health'] == 0
    print('e2e_suggest: %d failures' % (not ok))
    sys.exit(not ok)


main()
