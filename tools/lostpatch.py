# lostpatch.py: added code lines of build/patches/*.applied that are no longer in their file: later work, or an old copy written over it
import glob, os, re, time
norm = lambda l: ' '.join(l.split(';')[0].split())
have = {}; rows = []
for p in sorted(glob.glob('build/patches/*.applied'), key=os.path.getmtime):
    cur = None; add = {}
    for l in open(p, errors='replace').read().split('\n'):
        if l.startswith('+++ '):
            cur = re.sub(r'^(b/|\./)', '', l[4:].split('\t')[0].split('  ')[0].strip())
        elif cur and l.startswith('+'): 
            n = norm(l[1:])
            if len(n) > 6: add.setdefault(cur, []).append(n)
    for f, ls in add.items():
        if not f.startswith('src/'): continue
        if f not in have: have[f] = set(norm(x) for x in open(f, errors='replace').read().split('\n')) if os.path.exists(f) else None
        if have[f] is None: rows.append((p, f, len(ls), len(ls), 'no such file')); continue
        miss = [x for x in ls if x not in have[f]]
        if miss: rows.append((p, f, len(miss), len(ls), ' | '.join(miss[:3])))
for p, f, m, n, s in rows: print('%s %-46s %-22s %3d of %3d  %s' % (time.strftime('%H:%M', time.localtime(os.path.getmtime(p))), os.path.basename(p)[:-8], f[4:], m, n, s[:150]))
