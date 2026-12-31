"""Blocks the generator marked ("PostProcessing" of a chunk) in the real test build: they take their shape and fluids run once the
neighbours are there, and until then the marks stay in the file.
usage: E2E_BIN=<copy of the test build> e2e_marks.py OUTDIR     exit 0 when every check passed. About fifteen seconds"""
from dimgame import *

OUT = os.path.abspath(sys.argv[1]); shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT + '/home')


def marks(c):
    """the places that wait in a record: a list for each section from the dimension's lowest up, x | y << 4 | z << 8"""
    return {(c['xPos'][1] * 16 + (p & 15), (c['yPos'][1] + s) * 16 + (p >> 4 & 15), c['zPos'][1] * 16 + (p >> 8 & 15))
            for s, l in enumerate(c.get('PostProcessing', (0, []))[1]) for _, p in l[1]}


def mark(world, dim, places):
    R = records(world, dim); chunks = {}
    for p in places: chunks.setdefault((p[0] >> 4, p[2] >> 4), []).append(p)
    for k, ps in chunks.items():
        f, i, c = R[k]; lists = [[] for _ in range(24 if dim == 'overworld' else 16)]
        for x, y, z in ps: lists[(y >> 4) - c['yPos'][1]].append((x & 15) | (y & 15) << 4 | (z & 15) << 8)
        c['PostProcessing'] = ('L', [('L', [('h', v) for v in l]) for l in lists]); put_record(f, i, c)


for dim in ('overworld', 'the_nether'):
    W = OUT + '/' + dim; g = Game(OUT, W, 7); g('ready', 'fly 1', 'spawning 0', 'chat /gamerule spawn_mobs false', 'chat /gamerule random_tick_speed 0'); g.go(dim, 104.5, 106, 104.5)
    g('fly 1', 'wait 20', 'chat /fill 98 99 98 111 99 111 minecraft:stone', 'chat /fill 98 100 98 111 106 111 minecraft:air')
    def put(x, y, z, b): return g.put(x, y, z, b + ' strict')                   # without telling its neighbours
    lone = put(100, 100, 100, 'oak_fence'); put(101, 100, 100, 'stone'); put(100, 100, 102, 'oak_fence'); put(101, 100, 102, 'stone')
    put(103, 100, 106, 'stone'); put(104, 100, 106, 'oak_fence'); put(108, 101, 108, 'water' if dim == 'overworld' else 'lava'); put(108, 100, 108, 'stone')
    g('wait 3'); check(g.at(100, 100, 100) == lone and g.at(104, 100, 106) == lone, dim + ': the fences stand alone'); check(g.end() == 0, 'ends well')
    P = [(100, 100, 100), (104, 100, 106), (108, 101, 108)]; mark(W, dim, P); check(marks(records(W, dim)[6, 6][2]) == set(P), 'marked in the file')
    g = Game(OUT, W); g('ready', 'fly 1', 'wait 2'); a, b, c = g.at(100, 100, 100), g.at(100, 100, 102), g.at(104, 100, 106)
    check(a != lone and c != lone and a != c, 'marked fences join their neighbours', lone, a, c); check(b == lone, 'one without a mark does not', b)
    g('wait 60'); check(g.at(109, 101, 108) or g.at(109, 100, 108), 'the marked fluid runs'); check(g.end() == 0, 'ends well')
    left = marks(records(W, dim)[6, 6][2]); check(not left, 'the marks are gone from the file', left)
    # at the rim the neighbours are not there: the marks wait, and are saved again with the chunk when it changes
    N = [x for x in range(6, 14) if (x, 6) in records(W, dim)]; mark(W, dim, [(x * 16 + 4, 90, 104) for x in N]); g = Game(OUT, W); g('ready', 'fly 1', 'wait 5')
    for x in N: g('chat /setblock %d 110 104 minecraft:gold_block' % (x * 16 + 5))
    g('wait 2'); on = [x for x in N if g.at(x * 16 + 5, 110, 104)]; check(g.at(100, 100, 100) == a and g.at(104, 100, 106) == c, 'the fences were saved joined'); check(g.end() == 0, 'ends well')
    R = records(W, dim); left = [x for x in on if marks(R[x, 6][2])]; check(6 not in left and left and left == on[-len(left):] and len(left) < len(on), 'only chunks at the rim keep their marks, through a save', on, left)
done(OUT)
