"""Where a dimension ends, in the real test build: blocks, pistons, water, sand, a sapling and a huge fungus at the bottom and at the top of the
Nether, the End and the overworld. Nothing may be written past the end, and the saved chunks have the sections of their dimension.
usage: E2E_BIN=<copy of the test build> e2e_heights.py OUTDIR     exit 0 when every check passed. Half a minute
The dimensions are opened for this test with DIM_OPEN=1, which only the test build reads (dimension.s)."""
import glob, gzip, os, shutil, struct, sys, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []
names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); os.environ['DIM_OPEN'] = '1'
DIMS = {'the_nether': (0, 256), 'the_end': (0, 256), 'overworld': (-64, 320)}
X = Z = 104                                  # the middle of a chunk: the rooms, 9 wide, stay inside it


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line): G.send('chat /' + line)
def put(x, y, z, b): cmd('setblock %d %d %d minecraft:%s' % (X + x, y, Z + z, b))
def block(x, y, z): return names.name(G.state(X + x, y, Z + z))
def out(y): return G.states([(X + x, y, Z + z) for x in range(-5, 6) for z in range(-5, 6)])
def stand(d, y, n=10): cmd('execute in minecraft:%s run tp @s %s %s %s' % (d, X + .5, y, Z - 2.5)); G.ready(); G.send('fly 1'); G.wait(n); G.ready()


def room(lo, hi):                            # glass around it, so that no lava and no water of the world comes in
    cmd('fill %d %d %d %d %d %d minecraft:glass' % (X - 5, lo, Z - 5, X + 5, hi, Z + 5))
    cmd('fill %d %d %d %d %d %d minecraft:air' % (X - 4, lo, Z - 4, X + 4, hi, Z + 4)); G.wait(3)


def piston(x, y, facing, load):              # -> did it push what stands before it
    d = 1 if facing == 'up' else -1
    put(x, y, 3, 'piston[facing=%s]' % facing); put(x, y + d, 3, load); G.wait(2); put(x, y, 4, 'redstone_block'); G.wait(8)
    return block(x, y + 2 * d, 3) == load and block(x, y + d, 3) == 'piston_head', [block(x, y + k * d, 3) for k in range(3)]


def feed(x, y, z, n):                        # bone meal on it, from the side
    cmd('item replace entity @s hotbar.0 with minecraft:bone_meal 64'); G.wait(2); b = block(x, y, z)
    for _ in range(n):
        G.aim(X + x + .5, y + .4, Z + z + .5); G.wait(1); G.click(RIGHT); G.wait(5)
        if block(x, y, z) != b: return True
    return False


G = Game(OUT, W, '--seed', '42', '--creative', size=(160, 90), name='one'); G.ready(); G.send('fly 1'); G.send('spawning 0')
cmd('gamerule spawn_mobs false'); cmd('gamerule random_tick_speed 0')
for d, (lo, end) in DIMS.items():
    top = end - 1
    stand(d, lo + 40 if d == 'overworld' else 100); room(lo, lo + 8); stand(d, lo + 4); before = out(lo - 1)
    put(0, lo, 0, 'gold_block'); put(0, lo - 1, 0, 'gold_block'); G.wait(2)
    check('%s: a block at %d and none at %d' % (d, lo, lo - 1), block(0, lo, 0) == 'gold_block' and out(lo - 1) == before, (block(0, lo, 0), block(0, lo - 1, 0)))
    a = piston(-3, lo + 2, 'down', 'stone'); b = piston(-1, lo + 1, 'down', 'stone')
    check('%s: a piston pushes down to %d, no further' % (d, lo), a[0] and b[1][:2] == ['piston', 'stone'], (a, b))
    put(3, lo, 2, 'sand'); G.wait(20); check('%s: sand on the last block falls out' % d, block(3, lo, 2) == 'air', block(3, lo, 2))
    if d != 'the_nether':
        put(2, lo + 3, -3, 'water'); G.wait(60)
        check('%s: water runs down to %d' % (d, lo), block(2, lo, -3) == 'water', [block(2, lo + k, -3) for k in range(4)])
    check('%s: still nothing below' % d, out(lo - 1) == before)
    stand(d, end - 12); room(end - 16, top); stand(d, end - 6); before = out(end)
    put(0, top, 0, 'gold_block'); put(0, end, 0, 'gold_block'); G.wait(2)
    check('%s: a block at %d and none at %d' % (d, top, end), block(0, top, 0) == 'gold_block' and out(end) == before, (block(0, top, 0), block(0, end, 0)))
    a = piston(-3, top - 2, 'up', 'stone'); b = piston(-1, top - 1, 'up', 'stone')
    check('%s: a piston pushes up to %d, no further' % (d, top), a[0] and b[1][:2] == ['piston', 'stone'], (a, b))
    cmd('item replace entity @s hotbar.0 with minecraft:stone 64'); G.wait(2); G.aim(X + .5, top + .5, Z + .02); G.wait(1); h = G.hit()   # the player: the gold's lower side, then its north side
    G.click(RIGHT); G.wait(2); check('%s: a player builds at %d' % (d, top), h['hit'] and block(0, top, -1) == 'stone', (h, block(0, top, -1)))
    cmd('tp @s %s %s %s' % (X + 2.5, end + 1, Z - 2.5)); G.wait(2); G.send('fly 1'); G.aim(X + .5, end, Z + .5); G.wait(1); h = G.hit(); G.click(RIGHT); G.wait(2)
    check('%s: and not on top of it' % d, h['hit'] and h['at'] == (X, top, Z) and out(end) == before, (h, block(0, end, 0)))
    stand(d, end - 6); put(3, end - 5, 2, 'dirt'); put(3, end - 4, 2, 'oak_sapling'); G.wait(2)
    grew = feed(3, end - 4, 2, 25); check('%s: an oak with 4 blocks of room does not grow' % d, not grew and block(3, end - 4, 2) == 'oak_sapling', block(3, end - 4, 2))
    if d == 'the_nether':
        put(-3, end - 8, -1, 'warped_nylium'); put(-3, end - 7, -1, 'warped_fungus'); G.wait(2); grew = feed(-3, end - 7, -1, 60)
        check('a huge fungus grows under the top', grew and block(-3, end - 7, -1) == 'warped_stem', (grew, block(-3, end - 7, -1)))
        print('      it stands from', end - 7, 'to', max([y for y in range(end - 7, end) if block(-3, y, -1) in ('warped_stem', 'warped_wart_block', 'shroomlight')] or [0]))
    check('%s: still nothing above' % d, out(end) == before)
stand('overworld', 200); check('ends well', G.quit() == 0)


def chunks(f):
    b = open(f, 'rb').read()
    for i in range(1024):
        o, = struct.unpack_from('>I', b, 4 * i)
        if o:
            p = (o >> 8) * 4096; n, k = struct.unpack_from('>IB', b, p)
            yield nbtfile.read({1: gzip.decompress, 2: zlib.decompress, 3: bytes}[k & 127](b[p + 5:p + 4 + n]))


for d, (lo, end) in DIMS.items():
    all_, wrong, gold = 0, [], set()
    for t in (t for f in glob.glob(W + '/dimensions/minecraft/%s/region/*.mca' % d) for t in chunks(f)):
        if 'sections' not in t: continue
        all_ += 1; s = [q[1] for q in t['sections'][1]]; ys = [q['Y'][1] for q in s]
        if t['yPos'] != ('i', lo >> 4) or not all(lo >> 4 <= y < end >> 4 for y in ys): wrong.append((t['xPos'], t['zPos'], ys))
        for q in s:
            if b'gold_block' in repr(q.get('block_states')).encode() and (t['xPos'][1], t['zPos'][1]) == (X >> 4, Z >> 4): gold.add(q['Y'][1])
    check('%s: %d saved chunks from section %d to %d, the gold in the first and the last' % (d, all_, lo >> 4, (end >> 4) - 1), all_ and not wrong and gold == {lo >> 4, (end >> 4) - 1}, (wrong[:3], gold))
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
