#!/usr/bin/env python3
"""test/t_gendim.s at many places: random ones in all three dimensions, and those where an end city may stand (the rule of
structure_set/end_cities.json with Horizon's set_large_feature_with_salt). About 100 MB, one process.
  X="structure jigsaw pieces" sh test/t_feat.sh t_gendim; python3 test/gendim_many.py [part of parts, as 0/2]"""
import random, re, subprocess, sys
class Legacy:
    def __init__(s, v): s.s = (v ^ 0x5DEECE66D) & (2**48-1)
    def next(s, m):                                 # nextInt(m), m no power of two
        while True:
            s.s = (s.s*0x5DEECE66D+11) & (2**48-1); u = s.s >> 17
            if u - u % m + m - 1 < 2**31: return u % m
r = random.Random(11); jobs = []
for d, n, a in ((0, 48, 60), (1, 48, 40), (2, 48, 170)):
    for _ in range(n): jobs.append((d, r.choice((42, 1234, -99)), r.randint(-a, a), r.randint(-a, a)))
city = []
for s in (42, 1234, -99):
    for gx in range(-9, 9):
        for gz in range(-9, 9):
            q = Legacy((gx*341873128712 + gz*132897987541 + s + 10387313) & (2**64-1))
            x = gx*20 + (q.next(9) + q.next(9))//2; z = gz*20 + (q.next(9) + q.next(9))//2
            if x*x + z*z > 64*64: city.append((2, s, x, z))
jobs += city[::4]
if len(sys.argv) > 1: i, n = map(int, sys.argv[1].split('/')); jobs = jobs[i::n]
P = re.compile(r'seed (-?\d+), chunk (-?\d+) (-?\d+): 9 chunks, (\d+) blocks not air, (\d+) unequal, (\d+) biomes unequal')
bad = {0: 0, 1: 0, 2: 0}; num = {0: 0, 1: 0, 2: 0}
for i in range(0, len(jobs), 12):
    L = jobs[i:i+12]; p = subprocess.run(['build/t_feat/t_gendim'] + [str(v) for q in L for v in q], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    o = p.stdout.decode(); m = P.findall(o)
    if p.returncode or len(m) != len(L) or 'gendim: 0 failures' not in o: raise SystemExit('stopped or failed at %s\n%s' % (L, o[-800:]))
    for q, v in zip(L, m): num[q[0]] += 1; bad[q[0]] += int(v[4]) + int(v[5])
print('places', num, 'unequal', bad)
