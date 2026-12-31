"""What Horizon's server saved of its entities, loaded and saved by this game: which fields get lost or change?
usage: python3 -I test/entoracle.py RUN DIR FILE.mca...     RUN is test/t_entoracle.s with all modules; DIR gets in.bin and out.bin
Prints per kind and field: lost, new, another type, another value; and what a new one of that kind has not that Horizon writes. With LIVE set they live
for a tick in between: then positions and counters move, but nothing else may."""
import collections, gzip, os, struct, subprocess, sys, zlib


def read(b):
    """-> {name: (tag, value)}; numbers as their bits, lists as (tag, [...])"""
    p = 0
    def num(f, n):
        nonlocal p; v = struct.unpack_from('>' + f, b, p)[0]; p += n; return v
    def text():
        nonlocal p; n = num('H', 2); v = b[p:p + n]; p += n; return v
    def value(t):
        nonlocal p
        if t in (1, 2, 3, 4, 5, 6): f, n = {1: ('b', 1), 2: ('h', 2), 3: ('i', 4), 4: ('q', 8), 5: ('f', 4), 6: ('d', 8)}[t]; return num(f, n)
        if t == 7: n = num('i', 4); v = b[p:p + n]; p += n; return v
        if t == 8: return text().decode('utf8', 'replace')
        if t == 9: e, n = num('b', 1), num('i', 4); return e, [value(e) for _ in range(n)]
        if t == 10:
            d = {}
            while True:
                k = num('b', 1)
                if not k: return d
                n = text().decode('utf8', 'replace'); d[n] = k, value(k)
        n = num('i', 4); return [num('i' if t == 11 else 'q', 4 if t == 11 else 8) for _ in range(n)]
    t = num('b', 1); text(); return value(t)


def write(d):
    def text(s): s = s.encode(); return struct.pack('>H', len(s)) + s
    def value(t, v):
        if t in (1, 2, 3, 4, 5, 6): return struct.pack('>' + 'bhiqfd'[t - 1], v)
        if t == 7: return struct.pack('>i', len(v)) + v
        if t == 8: return text(v)
        if t == 9: return struct.pack('>bi', v[0], len(v[1])) + b''.join(value(v[0], e) for e in v[1])
        if t == 10: return b''.join(struct.pack('b', k) + text(n) + value(k, w) for n, (k, w) in v.items()) + b'\0'
        return struct.pack('>i%d%s' % (len(v), 'i' if t == 11 else 'q'), len(v), *v)
    return b'\x0a\0\0' + value(10, d)


def entities(path):
    b = open(path, 'rb').read()
    for i in range(1024):
        o = int.from_bytes(b[4 * i:4 * i + 3], 'big') * 4096
        if o:
            n, c = struct.unpack_from('>IB', b, o); d = b[o + 5:o + 4 + n]
            yield from read(zlib.decompress(d) if c == 2 else gzip.decompress(d) if c == 1 else d)['Entities'][1][1]


def compare(a, b, path, say):
    for k in a.keys() | b.keys():
        at = path + '.' + k if path else k
        if k not in b: say('lost', at, a[k], None)
        elif k not in a: say('new', at, None, b[k])
        elif a[k][0] != b[k][0]: say('type', at, a[k], b[k])
        elif a[k][0] == 10: compare(a[k][1], b[k][1], at, say)
        elif k == 'attributes':                             # in any order
            x, y = ({e['id'][1]: (10, e) for e in v[k][1][1]} for v in (a, b)); compare(x, y, at, say)
        elif a[k][0] == 9 and a[k][1][0] == b[k][1][0] == 10 and len(a[k][1][1]) == len(b[k][1][1]):
            for x, y in zip(a[k][1][1], b[k][1][1]): compare(x, y, at + '[]', say)
        elif a[k][1] != b[k][1] and not (a[k][0] == 9 and not a[k][1][1] and not b[k][1][1]): say('value', at, a[k], b[k])


run, out, files = sys.argv[1], sys.argv[2], sys.argv[3:]
LIVE = ['1'] * ('LIVE' in os.environ)                      # they live for a tick before they are saved
os.makedirs(out, exist_ok=True)
theirs = [e for f in files for e in entities(f)]


def made(kind, **more):                                     # what their files have none of, with the names of entity_nbt.rs
    n = len(theirs); follow = {'id': (8, 'minecraft:follow_range'), 'base': (6, 16.0), 'modifiers': (9, (10, [
        {'id': (8, 'minecraft:random_spawn_bonus'), 'amount': (6, 0.0625), 'operation': (8, 'add_multiplied_base')}]))}
    theirs.append({'id': (8, 'minecraft:' + kind), 'UUID': (11, [n, 1, 2, 3]), 'Pos': (9, (6, [100.5, 64.0, 100.5])), 'Health': (5, 7.0),
                   'LeftHanded': (1, 1), 'CanPickUpLoot': (1, 1), 'attributes': (9, (10, [follow])), **more})


for k in ('zombie husk drowned zombie_villager skeleton stray bogged wither_skeleton creeper spider cave_spider enderman witch blaze silverfish endermite '
          'slime magma_cube phantom ghast piglin piglin_brute hoglin zoglin zombified_piglin guardian shulker breeze pillager vindicator ravager giant '
          'creaking warden wither elder_guardian').split(): made(k)
made('evoker', SpellTicks=(3, 37)); made('illusioner', SpellTicks=(3, 12)); made('vex', life_ticks=(3, 500), bound_pos=(11, [1, -2, 3])); made('vex', life_ticks=(3, 9))
kinds = sorted({e['id'][1] for e in theirs})
fresh = [{'id': (8, k), 'Pos': (9, (6, [100.5, 64.0, 100.5])), **({'Item': (10, {'id': (8, 'minecraft:stone'), 'count': (3, 1)})} if k == 'minecraft:item' else {})} for k in kinds]
with open(out + '/in.bin', 'wb') as f:
    for e in theirs + fresh: b = write(e); f.write(struct.pack('<I', len(b)) + b)
subprocess.run([run, out + '/in.bin', out + '/out.bin'] + LIVE, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, timeout=60)
b = open(out + '/out.bin', 'rb').read(); p, ours = 0, []
while p < len(b): n, = struct.unpack_from('<I', b, p); ours.append(read(b[p + 4:p + 4 + n]) if n else None); p += 4 + n
assert len(ours) == len(theirs) + len(fresh), (len(ours), len(theirs))
seen = collections.OrderedDict(); none = collections.Counter()
for a, b in zip(theirs, ours):
    if b is None: none[a['id'][1]] += 1; continue
    def say(what, at, x, y, kind=a['id'][1][10:]): seen.setdefault((what, at), [collections.Counter(), x, y])[0][kind] += 1
    compare(a, b, '', say)
print('%d entities, %d kinds; not made: %s' % (len(theirs), len(kinds), dict(none) or 'none'))
for (what, at), (c, x, y) in sorted(seen.items()):
    print('%-5s %-34s %-60s %s -> %s' % (what, at, ' '.join('%s:%d' % i for i in c.most_common(6)), str(x)[:70], str(y)[:70]))
print('-- Horizon writes it for every one of the kind, a new one of ours has it not')
miss = collections.defaultdict(list)
for k, b in zip(kinds, ours[len(theirs):]):
    if b is None: print('not made:', k); continue
    for n in set.intersection(*(set(e) for e in theirs if e['id'][1] == k)) - set(b): miss[n].append(k[10:])
for n, k in sorted(miss.items()): print('%-24s %s' % (n, ' '.join(k)))
