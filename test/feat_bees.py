#!/usr/bin/env python3
"""The bees in nests of out.bin against fc_case.bin, which lists every bee as one effect (kind 8: a = index, b = ticks in the hive).
Run by test/feat_fc.sh, in the folder with build/fixtures2 and build/t_feat."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import feat_cases as C
F = 'build/fixtures2/f2_'; names = C.tab(F + 'names.bin', 64); eq = ne = nests = 0
for (r, b, e), (o, ob, oe) in zip(C.recs(F + 'cases.bin'), C.recs('build/t_feat/out.bin', True)):
    if 'bees' not in names[r['feature']]: continue
    want = sorted(q[1:] for q in e if q[0] == 8); got = []; marks = [q for q in oe if q[0] in (1, 2, 3)]
    for k, x, y, z, a, d in oe:
        if k in (1, 2, 3): continue
        nests += 1; got += [(x, y, z, i, q.get('ticks_in_hive')) for i, q in enumerate(C.nbt(d)[0].get('bees', []))]
    ok = want == sorted(got) and set(C.effects(marks)) == {q for q in e if q[0] in (1, 2, 3)}
    eq += ok; ne += not ok
    if not ok: print(names[r['feature']], r['seed'], want, got)
print('trees with bees: %d equal, %d unequal, %d nests' % (eq, ne, nests)); sys.exit(bool(ne))
