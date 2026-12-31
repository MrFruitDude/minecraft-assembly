#!/usr/bin/env python3
"""FeatureSorter.buildFeaturesPerStep written as the recursive search of the published algorithm, on the biomes of
build/pack: compares with build/t_decorate/order_<dimension>.txt that test/t_decorate.s wrote.
Run after the test: python3 test/deco_order.py"""
import struct, json, sys
sys.setrecursionlimit(10000)
d = open('build/pack/26.4.1.pack', 'rb').read()
sec = [struct.unpack_from('<QQ', d, 16 + 16*i) for i in range(32)]
def st(o):
    a = sec[0][0] + o; return d[a:d.index(b'\0', a)].decode()
J = {}
for i in range(sec[24][1]//16):
    n, a, b, _ = struct.unpack_from('<4I', d, sec[24][0] + 16*i); J[st(n)] = (a, b)
def js(n):
    a, b = J[n]; return json.loads(d[sec[25][0]+a:sec[25][0]+a+b])
END = ['the_end', 'end_highlands', 'end_midlands', 'small_end_islands', 'end_barrens']
bad = 0
for dim, name in enumerate(('overworld', 'nether', 'end')):
    bs = ['minecraft:'+b for b in END] if dim == 2 else list(dict.fromkeys(
        e['biome'] for e in js('reports/biome_parameters/'+name)['biomes']))
    index, edges, steps = {}, {}, 0
    for b in bs:
        fs = js('worldgen/biome/'+b.split(':')[1])['features']; steps = max(steps, len(fs))
        chain = [(s, index.setdefault(f, len(index))) for s, l in enumerate(fs) for f in l]
        for a, n in zip(chain, chain[1:]+[None]):
            e = edges.setdefault(a, set())
            if n: e.add(n)
    done, active, out = set(), set(), []
    def visit(v):
        if v in done: return
        assert v not in active, 'cycle'
        active.add(v)
        for w in sorted(edges[v]): visit(w)
        active.discard(v); done.add(v); out.append(v)
    for v in sorted(edges): visit(v)
    names = {i: f for f, i in index.items()}
    want = [f'{s} {names[i]}' for s in range(steps) for q, i in reversed(out) if q == s]
    got = open(f'build/t_decorate/order_{dim}.txt').read().split('\n')[:-1]
    print(name, len(want), 'features', 'equal' if want == got else 'DIFFERENT'); bad += want != got
sys.exit(bad)
