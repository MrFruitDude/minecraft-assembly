# The files t_dimgo.s leaves: each dimension has its own block at 3, 200, 3 and its own animal, and no other dimension has them.
import glob, gzip, struct, sys, zlib
from nbtfile import read
W = sys.argv[1]
def chunks(f):
    b = open(f, 'rb').read()
    for i in range(1024):
        o, = struct.unpack_from('>I', b, 4 * i)
        if o:
            p = (o >> 8) * 4096; n, k = struct.unpack_from('>IB', b, p)
            yield {1: gzip.decompress, 2: zlib.decompress, 3: bytes}[k & 127](b[p+5:p+4+n])
MARK = {'overworld': ('gold_block', 'pig', -4, 24), 'the_nether': ('diamond_block', 'strider', 0, 16), 'the_end': ('emerald_block', 'endermite', 0, 16)}
bad = 0
for d, (block, mob, low, count) in MARK.items():
    dirs = W + '/dimensions/minecraft/' + d
    raw = [c for f in glob.glob(dirs + '/region/*.mca') for c in chunks(f)]; ents = [c for f in glob.glob(dirs + '/entities/*.mca') for c in chunks(f)]
    for c in raw:
        t = read(c)
        if 'sections' not in t and t['status'] == ('s', 'minecraft:structure_starts'): continue      # nothing but where structures begin
        if t['yPos'] != ('i', low) or len(t['sections'][1]) != count: bad += 1; print(d, 'a chunk with', t['yPos'], len(t['sections'][1]))
    for e, (b2, m2, _, _) in MARK.items():
        n = sum(b'minecraft:' + b2.encode() in c for c in raw); m = sum(c.count(struct.pack('>H', 10 + len(m2)) + b'minecraft:' + m2.encode()) for c in ents)
        if n != (d == e): bad += 1; print(d, 'has', n, 'chunks with', b2)
        if (m != 1 if d == e and d != 'overworld' else d != e and m): bad += 1; print(d, 'has', m, m2)
    print('%s: %d chunks, %d with entities' % (d, len(raw), len(ents)))
p = [read(gzip.open(f).read()) for f in glob.glob(W + '/players/data/*.dat')]
if len(p) != 1 or p[0]['Dimension'] != ('s', 'minecraft:the_end'): bad += 1; print('player', [q.get('Dimension') for q in p])
sys.exit(bad > 0)
