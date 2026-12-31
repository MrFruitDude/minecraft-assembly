"""The tooltip of a bundle in the real game: its contents, the wheel's choice, what a click then takes, and that the choice goes with the mouse.
usage: E2E_BIN=<test build> python3 test/e2e_bundletip.py OUTDIR      exit 0 when every check passed"""
import os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); assert 'build' in OUT.split(os.sep), OUT
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); bad = []
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '23', '--radius', '4', '--creative', name='game', size=(854, 480))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def carried(): return G.menu()['carried']


try:
    G.ready(); G.send('chat /gamemode survival'); G.send('chat /clear'); G.wait(5)
    G.send('chat /give @s minecraft:bundle[bundle_contents=[{id:"minecraft:stone",count:16},{id:"minecraft:apple",count:3},{id:"minecraft:stick",count:2}]]'); G.wait(5)
    at = 36 + list(G.inv())[0]; I = 'inventory'
    G.tap(KEY_E); G.wait(3); G.point(I, at); G.wait(3); G.shot('contents')
    G.send('wheel -1'); G.wait(2); G.send('wheel -1'); G.wait(2); G.shot('second')
    G.press(I, at, 1); got = carried(); check('the right button takes the chosen one', got[0] != 0 and got[1] == 3, got)
    G.shot('carried'); G.press(I, at); check('and it goes back', not carried()[0], carried())
    G.send('wheel -1'); G.wait(2); G.send('wheel -1'); G.wait(2); G.point(I, 9); G.wait(3)
    G.press(I, at, 1); got = carried(); check('moved away, nothing is chosen: the first comes out', got[0] != 0 and got[1] == 3, got)
    G.press(I, at); G.tap(ESC); G.wait(2)
    check('closed', G.quit() == 0)
except Exception as e:
    check('played to the end', False, repr(e)); G.kill()
print('%d failed' % len(bad)); sys.exit(bool(bad))
