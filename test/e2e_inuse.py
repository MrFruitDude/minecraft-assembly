"""The slots show what the player does with an item, in the real game: a cast rod, a bow being drawn, a crossbow loaded or not.
needs fishing.s in the build.   usage: E2E_BIN=<test build> python3 test/e2e_inuse.py OUTDIR      exit 0 when every check passed. Pictures to look at in OUTDIR"""
import os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); assert 'build' in OUT.split(os.sep), OUT
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); bad = []
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '23', '--radius', '4', '--creative', name='game', size=(854, 480))
Y = 200


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def put(slot, item): cmd('item replace entity @s %s with minecraft:%s' % (slot, item))
def differ(a, b, x, y):
    """Pixels of the 16 by 16 picture at x, y of the GUI that are clearly different: the world shines through the hotbar a little"""
    s = G.gui_scale(); w, _, p = a; q = b[2]; n = 0
    for j in range(y * s, (y + 16) * s, s):
        for i in range(x * s, (x + 16) * s, s):
            o = (j * w + i) * 4
            n += max(abs(p[o + k] - q[o + k]) for k in range(3)) > 60
    return n
def bar(a, b, n): s = G.gui_scale(); return differ(a, b, -(-G.size[0] // s) // 2 - 88 + 20 * n, -(-G.size[1] // s) - 19)
def grid(a, b, slot): s = G.gui_scale(); x, y = G.slot_at('inventory', slot); return differ(a, b, x // s - 8, y // s - 8)


try:
    G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 5.5 %d 5.5' % (Y + 5)); G.ready()
    for c in ('gamerule send_command_feedback false', 'time set noon', 'weather clear', 'fill -6 %d -6 17 %d 24 minecraft:gray_concrete' % (Y, Y),
              'gamemode survival', 'clear'): cmd(c)
    G.send('fly 0'); G.send('tp 5.5 %d 1.5' % (Y + 1)); G.ready(); G.wait(5); G.look(0, 20)
    put('hotbar.0', 'fishing_rod[unbreakable={}]'); put('hotbar.1', 'bow[unbreakable={}]'); put('hotbar.2', 'bow');         # no bar of wear appears
    put('hotbar.3', 'crossbow'); put('hotbar.4', 'fishing_rod')
    put('hotbar.5', 'crossbow[charged_projectiles=[{id:"minecraft:firework_rocket",count:1}]]'); put('inventory.0', 'arrow 64')
    G.send('slot 0'); G.wait(50); before = G.shot('before')
    G.tap(KEY_E); G.wait(3); closed = G.shot('inventory_before'); G.tap(ESC); G.wait(3)

    G.buttons(RIGHT); G.wait(1); G.buttons(0); G.wait(20); check('a hook is out', len(G.ents('fishing_bobber')) == 1, G.ents('fishing_bobber'))
    cast = G.shot('cast'); n = [bar(before, cast, k) for k in range(6)]
    check('the hotbar shows the cast rod, and only that one', n[0] > 3 and not any(n[1:]), n)
    G.tap(KEY_E); G.wait(3); n = [grid(closed, G.shot('inventory_cast'), 36 + k) for k in range(6)]
    check('so does the inventory', n[0] > 3 and not any(n[1:]), n)
    G.tap(ESC); G.wait(3); G.buttons(RIGHT); G.wait(1); G.buttons(0); G.wait(10)
    n = bar(before, G.shot('taken_in'), 0); check('taken in, it is as before', not G.ents('fishing_bobber') and n == 0, n)

    G.send('slot 1'); G.wait(50); rest = G.shot('bow'); G.buttons(RIGHT); G.wait(25); drawn = G.shot('drawn')
    n = [bar(rest, drawn, k) for k in range(6)]; check('the drawn bow, not the one beside it', n[1] > 3 and not n[2], n)
    G.buttons(0); G.wait(50); n = bar(rest, G.shot('shot'), 1); check('let go, it rests', n == 0, n)

    G.send('slot 3'); G.wait(50); rest = G.shot('crossbow'); G.buttons(RIGHT); G.wait(12); n = bar(rest, G.shot('pulled'), 3)
    check('the crossbow being pulled', n > 3, n)
    G.wait(20); G.buttons(0); G.wait(10); n = bar(rest, G.shot('loaded'), 3); check('and loaded', n > 3, n)
    G.wait(3); check('closed', G.quit() == 0)
except Exception as e:
    import traceback; traceback.print_exc(); bad.append(repr(e))
finally:
    G.kill()
print('e2e_inuse:', len(bad), 'failures', bad); sys.exit(bool(bad))
