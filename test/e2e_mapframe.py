"""Maps and item frames in the real test build: a map that leaves its frame loses the frame's marker, and a frame does not
take a map that follows more than 256 markers. In our own worlds a frame puts no marker on its map (as in Horizon), so the
markers are written into the map files between two sessions, the way a shared world leaves them.
usage: E2E_BIN=<copy of the test build> e2e_mapframe.py OUTDIR     exit 0 when every check passed."""
import gzip, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); WORLD = os.path.join(OUT, 'world'); MAPS = os.path.join(WORLD, 'data/minecraft/maps')
Y, bad = 200, []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
start = lambda name: Game(OUT, WORLD, '--seed', '42', '--radius', '4', '--creative', name=name, size=(854, 480))
G = start('one')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def hold(item): cmd('clear'); cmd('item replace entity @s weapon.mainhand with minecraft:' + item); G.wait(3)
def click(button, x): G.send('tp %.1f %d 1.5' % (x + .5, Y)); G.wait(2); G.aim(x + .5, Y + 1.5, 3.95); G.wait(1); G.click(button); G.wait(5)
def frames(): return [e for e in G.ents() if e['type'] == 'item_frame']
def load(i): return nbtfile.read(gzip.open(os.path.join(MAPS, '%d.dat' % i)).read())
def store(i, d):
    with gzip.open(os.path.join(MAPS, '%d.dat' % i), 'wb') as f: f.write(nbtfile.write(d))
def entry(x, y, z, n): return ('C', {'pos': ('I', [x, y, z]), 'rotation': ('i', 180), 'entity_id': ('i', n)})
def noted(i): return [e[1]['pos'][1] for e in load(i)['data'][1].get('frames', ('L', []))[1]]


X, FAR = (-2, 0, 2), [90, 70, 90]                   # three frames, and one somewhere else that must stay
try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    cmd('gamerule spawn_mobs false'); cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8))
    cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); cmd('fill -4 %d 4 4 %d 4 minecraft:stone' % (Y, Y + 5)); G.wait(2)
    G.send('fly 0'); G.send('tp 0.5 %d 1.5' % Y); cmd('gamemode survival'); cmd('clear'); G.wait(15)
    for i in range(3): hold('map'); G.look(0, -60); G.wait(1); G.click(RIGHT); G.wait(20)
    for i, x in enumerate(X):
        hold('item_frame'); click(RIGHT, x); hold('filled_map[map_id=%d]' % i); click(RIGHT, x)
        check('map %d is in its frame' % i, G.inv() == {} and len(frames()) == i + 1, (G.inv(), frames()))
    check('saved', G.quit() == 0)

    check('our own world notes no frame', [noted(i) for i in range(3)] == [[]] * 3, [noted(i) for i in range(3)])
    for i, x in enumerate(X):
        d = load(i); d['data'][1]['frames'] = ('L', [entry(x, Y + 1, 3, 1000 + i), entry(*FAR, 2000)]); store(i, d)
    for i, n in ((3, 256), (4, 255)):               # banners; the player who carries it is one more. Locked, so none is looked for
        d = load(0); m = d['data'][1]; cx, cz = m['xCenter'][1], m['zCenter'][1]; m.pop('frames'); m['locked'] = ('b', 1)
        m['banners'] = ('L', [('C', {'pos': ('I', [cx - 56 + 7 * (k % 16), 70, cz - 56 + 7 * (k // 16)]), 'color': ('s', 'red')}) for k in range(n)]); store(i, d)

    G = start('two'); G.ready(); G.wait(10)
    check('three frames are back', len(frames()) == 3, frames()); cmd('gamemode survival'); G.wait(2)
    click(LEFT, X[0]); check('the first map falls out, its frame stays', len(frames()) == 3, frames())
    cmd('setblock %d %d 4 minecraft:air' % (X[1], Y + 1)); G.wait(110)
    check('one lost its wall', len(frames()) == 2, frames())
    cmd('kill @e[type=item_frame,x=%d,y=%d,z=3,distance=..1.5]' % (X[2], Y + 1)); G.wait(3)
    check('one was killed', len(frames()) == 1, frames())
    cmd('setblock %d %d 4 minecraft:stone' % (X[1], Y + 1)); cmd('kill @e[type=item]'); G.wait(3)
    hold('filled_map[map_id=3]'); G.wait(5); click(RIGHT, X[0])
    check('a map with 257 markers stays in the hand', [v[0] for v in G.inv().values()] == ['filled_map'], G.inv())
    hold('filled_map[map_id=4]'); G.wait(5); click(RIGHT, X[0])
    check('one with 256 goes in', G.inv() == {}, G.inv()); G.shot('crowded')
    check('saved', G.quit() == 0)
    for i, what in enumerate(('taken out', 'its wall gone', 'killed')):
        check('%s: that frame is forgotten, the other is not' % what, noted(i) == [FAR], noted(i))
    check('no banner was lost', [len(load(i)['data'][1]['banners'][1]) for i in (3, 4)] == [256, 255])
except Dead as e:
    check('the game runs', False, e)
G.kill()
print('%d failed' % len(bad) if bad else 'all passed')
sys.exit(bool(bad))
