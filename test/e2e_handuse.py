"""Hands at work in the real test build, seen through the player's eyes and from outside: a spear held, lowered for a charge
and thrust, a fishing rod with its line to the hook, a brush and what it
finds, a decorated pot that wobbles when something goes in.
usage: E2E_BIN=<copy of the test build> e2e_handuse.py OUTDIR     exit 0 when every check passed. Pictures in OUTDIR"""
import os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y, W, H = 200, 854, 480
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def differ(a, b, x0=0, y0=70, x1=W, y1=H - 50):
    """how many pixels are not the same, without the hotbar and the messages at the top right"""
    p, q = a[2], b[2]
    return sum(any(abs(p[k + c] - q[k + c]) > 24 for c in range(3)) for j in range(y0, y1) for k in range((j * W + x0) * 4, (j * W + x1) * 4, 4))
def dark(pic, x0, y0, x1, y1):
    """the rows in which something black is seen before the white wall"""
    p = pic[2]
    return sum(any(max(p[(j * W + i) * 4:(j * W + i) * 4 + 3]) < 90 for i in range(x0, x1)) for j in range(y0, y1))


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name='hands', size=(W, H))
try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    for rule in ('send_command_feedback', 'show_advancement_messages'): cmd('gamerule %s false' % rule)      # no text over the picture
    cmd('time set noon'); cmd('fill -24 %d -8 24 %d 14 minecraft:white_concrete' % (Y - 1, Y - 1))
    cmd('fill -24 %d 14 24 %d 14 minecraft:white_concrete' % (Y, Y + 16))      # wide enough to hide the clouds, which move
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); G.look(0, 0); cmd('clear')
    G.wait(230); bare = G.shot('bare')
    cmd('give @s minecraft:iron_spear'); G.wait(60); held = G.shot('spear_held')
    check('a spear in the hand', differ(held, bare) > 800, differ(held, bare))
    G.buttons(RIGHT); G.wait(6); raised = G.shot('spear_raised'); G.wait(24); low = G.shot('spear_charge')
    check('it is lowered', differ(low, held) > 800, differ(low, held))
    G.buttons(0); G.wait(30); after = G.shot('spear_after')
    check('and held again', differ(after, held) < 60, differ(after, held))
    G.click(LEFT); G.wait(3); early = G.shot('spear_jab3'); G.wait(4); late = G.shot('spear_jab7')
    check('it thrusts', differ(early, held) > 800 or differ(late, held) > 800, (differ(early, held), differ(late, held)))
    G.wait(40); rest = G.shot('spear_rest')
    check('and comes back', differ(rest, held) < 60, differ(rest, held))
    cmd('clear'); cmd('give @s minecraft:fishing_rod'); G.wait(60); G.look(0, -10); G.wait(40); rod = G.shot('rod')
    G.click(RIGHT); G.wait(12); cast = G.shot('rod_cast'); hooks = len(G.ents('fishing_bobber')); check('one hook', hooks == 1, hooks)
    n = differ(cast, rod); check('the rod is cast', n > 200, n)
    rows = dark(cast, W // 2 + 10, 70, W // 2 + 180, 400) - dark(rod, W // 2 + 10, 70, W // 2 + 180, 400); check('a line hangs from it', rows > 5, rows)
    G.wait(30); G.look(0, 20); G.wait(3); G.shot('rod_down')
    G.click(RIGHT); G.wait(20); G.look(0, -10); G.wait(40); back = G.shot('rod_back')
    check('all is taken in', differ(back, rod) < 60, differ(back, rod))
    # suspicious sand before the feet: after a few strokes the diamond in it sticks out of the brushed side, and it goes back in
    def blue(pic):
        p = pic[2]
        return sum(p[k + 1] > 60 and p[k] * 1.6 < min(p[k + 1], p[k + 2]) for j in range(60, H - 60) for k in range((j * W + W // 4) * 4, (j * W + W * 5 // 8) * 4, 4))
    cmd('clear'); cmd('setblock 0 %d 2 minecraft:suspicious_sand{item:{id:"minecraft:diamond",count:1}}' % Y); cmd('give @s minecraft:brush'); G.look(0, 40); G.wait(60)
    n = blue(G.shot('brush_before')); G.buttons(RIGHT); G.wait(66); m = blue(G.shot('brush_out')); G.buttons(0)
    check('nothing sticks out of the sand', n < 10, n); check('brushed, its diamond does', m > 100, m)
    G.wait(140); n = blue(G.shot('brush_after')); check('left alone, it is hidden again', n < 10, n)
    cmd('clear'); cmd('setblock 0 %d 2 minecraft:decorated_pot' % Y); cmd('give @s minecraft:stick 3'); G.wait(60)
    part = lambda a, b: differ(a, b, W // 4, 60, W * 5 // 8, 285)
    still = G.shot('pot_still'); G.click(RIGHT); moved = []
    for i in range(4):
        moved.append(part(G.shot('pot_%d' % i), still)); G.wait(2)
    check('a pot that gets something wobbles', max(moved) > 300, moved)
    G.wait(60); n = part(G.shot('pot_after'), still); check('and stands still again', n < 60, n)
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_handuse: %d failures' % len(bad))
sys.exit(bool(bad))
