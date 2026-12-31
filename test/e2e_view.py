"""F5 in the real test build, as a player presses it: through the eyes, from behind, from the front and back, a wall behind
the player, and looking down. The camera's place comes from the script command `cam`; pictures in OUTDIR.
usage: E2E_BIN=<copy of the test build> e2e_view.py OUTDIR     exit 0 when every check passed"""
import math, os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y = 200                                 # one walks on y = 200, alone in the air
F5 = 96
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name='view', size=(854, 480))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cam():
    a = [float(v) for v in G.ask('cam').split()[1:]]
    return int(a[0]), a[1:4], a[4:6]


def seen(name, mode, far, yaw, pitch):
    """The camera stands `far` blocks against its own look from the eyes, 1.62 over the feet (camera.rs set_rotation)"""
    G.wait(3); G.shot(name)
    m, at, look = cam()
    y, p = math.radians(yaw), math.radians(pitch)
    d = (-math.sin(y) * math.cos(p), -math.sin(p), math.cos(y) * math.cos(p))
    e = G.pos(); e[1] += 1.62
    want = [a - far * b for a, b in zip(e, d)]
    check(name + ': mode', m == mode, m)
    check(name + ': place', max(abs(a - b) for a, b in zip(at, want)) < .02, (at, want))
    turn = (look[0] - yaw + 180) % 360 - 180
    check(name + ': look', abs(turn) < .01 and abs(look[1] - pitch) < .01, look)


try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    for c in ('time set noon', 'fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1), 'fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8)):
        G.send('chat /' + c)
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); G.wait(20)
    G.look(30, 10)
    seen('eyes', 0, 0, 30, 10)
    G.tap(F5); seen('behind', 1, 4, 30, 10)
    G.tap(F5); seen('front', 2, 4, 210, -10)
    G.tap(F5); seen('eyes_again', 0, 0, 30, 10)
    # a wall two blocks behind: the camera stops before it, in line with the look
    G.look(0, 0); G.send('chat /fill -8 %d -2 8 %d -2 minecraft:stone' % (Y, Y + 8)); G.wait(5)
    G.tap(F5); G.wait(3); G.shot('wall')
    m, at, _ = cam()
    check('wall: the camera is before it', m == 1 and -1 < at[2] < 0 and abs(at[0] - .5) < .02 and abs(at[1] - Y - 1.62) < .02, (m, at))
except Dead as e:
    check('the game runs', False, e)
finally:
    G.p.kill()
print('e2e_view: %d failures' % len(bad))
sys.exit(bool(bad))
