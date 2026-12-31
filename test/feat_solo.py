#!/usr/bin/env python3
"""Compares what test/t_feat_solo.s wrote (build/t_fc/) with Horizon's fc_{solo,chunks,maps,order,math}.bin (docs/oracle/features.md).
Usage, from the project's folder: python3 -I test/feat_solo.py"""
import struct, os, sys, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from feat_cases import tab, effects, norm
F, O = 'build/fixtures2/fc_', 'build/t_fc/'
M = [m for m in struct.unpack('<%dI' % (os.path.getsize(O+'map.bin')//4), open(O+'map.bin', 'rb').read())]
IDS = tab('build/t_fc/build/t_feat/ids.bin', 128) if os.path.exists('build/t_fc/build/t_feat/ids.bin') else None
name = lambda s: None if s is None else IDS[s].replace('minecraft:', '') if IDS else s
def recs(path, head, at, raw, tail=0):
    d = open(path, 'rb').read(); o = 0
    while o < len(d):
        h = struct.unpack_from(head, d, o); nb, ne = struct.unpack_from('<II', d, o+at); o += 48
        b = {}
        for x, y, s, z in struct.iter_unpack('<ihHi', d[o:o+12*nb]): b[y, z, x] = s if raw else M[s]
        o += 12*nb; e = []
        for i in range(ne):
            if raw:
                k, n, x, y, z, a = struct.unpack_from('<IIiiiI', d, o); o += 24
                e.append((k, x, y, z, a, d[o:o+n])); o += (n+7) & ~7
            else:
                k, _, x, y, z, a, bb = struct.unpack_from('<HHiiiqq', d, o); o += 32; e.append((k, x, y, z, a, bb))
        yield h, b, e, d[o:o+tail]; o += tail
def compare(what, title, pairs, keys, checks):
    """keys: header fields that must agree; checks: {name: field} that ought to"""
    t = collections.Counter(); bad = []; diff = collections.Counter(); kinds = collections.Counter()
    for i, ((h, b, e, _), (g, ob, oe, _)) in enumerate(pairs):
        assert all(h[k] == g[k] for k in keys), 'other records: run t_feat_solo again'
        ks = [k for k in b.keys() | ob.keys() if b.get(k) != ob.get(k)]
        w, v = norm(e), norm(effects(oe))
        r = dict(cases=1, equal=len(b)-sum(k in b for k in ks), unequal=len(ks), effects=len(w), effects_wrong=len(set(w) ^ set(v)))
        for n, k in checks.items(): r[n+'_wrong'] = int(h[k] != g[k])
        kinds.update((q[0], 'missing' if q in w else 'extra') for q in set(w) ^ set(v))
        diff.update((title(h), name(b.get(k)), name(ob.get(k))) for k in ks)
        t.update(r); wrong = {k: n for k, n in r.items() if n and (k == 'unequal' or k.endswith('wrong'))}
        if wrong: t['bad'] += 1; bad.append((title(h), h[:8], wrong, min(ks) if ks else None))
    print(what, dict(t)); print(*bad[:15], sep='\n')
    if diff: print('  blocks (feature, Horizon, ours):', *diff.most_common(12), sep='\n    ')
    if kinds: print('  effects:', dict(kinds))
    return t['bad']
def order():
    r = lambda p: [struct.unpack('<HHI72s', x) for x in struct.iter_unpack('80s', open(p, 'rb').read()) for x in x]
    f = lambda p: {(d, s, i): n.split(b'\0')[0].decode() for d, s, i, n in r(p)}
    a, b = f(F+'order.bin'), f(O+'order.bin'); bad = [(k, a.get(k), b.get(k)) for k in sorted(a.keys() | b.keys()) if a.get(k) != b.get(k)]
    print('order:', len(a), 'features,', len(bad), 'wrong', *bad[:10]); return a, len(bad)
def maths():
    n = collections.Counter()
    for (f, _, x, w), (_, _, _, g) in zip(*(struct.iter_unpack('<IIdQ', open(p, 'rb').read()) for p in (F+'math.bin', O+'math.bin'))): n[f, w == g] += 1
    print('maths, (function, equal): count', dict(sorted(n.items()))); return sum(v for (f, e), v in n.items() if not e)
def maps():
    want = collections.defaultdict(dict)
    for s, d, c, x, z, *h in struct.iter_unpack('<qHHii4iI', open(F+'maps.bin', 'rb').read()): want[s, d, c, x >> 4, z >> 4][x & 15, z & 15] = h[:4]
    n = bad = 0
    for h, _, _, m in recs(O+'chunks.bin', '<qHHiiIII4I', 20, True, 3072):
        w = want.pop((h[0], h[1], h[2], h[3], h[4])); m = struct.unpack('<1536h', m)
        for (x, z), v in w.items():
            for k, p in zip(v, (1, 3, 4, 5)): n += 1; bad += m[p*256+z*16+x] != k
    print('heights:', n, 'compared,', bad, 'wrong,', len(want), 'chunks without ours'); return bad + len(want)
if __name__ == '__main__':
    a, bad = order(); bad += maths()
    S = '<qqHHIiiIIII'; C = '<qHHiiIII4I'
    bad += compare('alone:', lambda h: a[h[2], h[3], h[4]].replace('minecraft:', ''), zip(recs(F+'solo.bin', S, 36, False), recs(O+'solo.bin', S, 36, True)), (0, 2, 3, 4, 5, 6), {'next': 1, 'result': 7})
    bad += compare('chunks:', lambda h: 'case ' + 'AB'[h[2]], zip(recs(F+'chunks.bin', C, 20, False), recs(O+'chunks.bin', C, 20, True, 3072)), (0, 1, 2, 3, 4), {'failed': 7})
    bad += maps(); print('all equal' if not bad else '%d records differ' % bad); sys.exit(bool(bad))
