#!/usr/bin/env python3
"""Did an edit redirect an old branch?  tools/labelcheck.py OLD_DIR NEW_DIR
Numeric labels (46: / 46f / 46b) bind to the nearest one, so a patch that puts a
second 46: in between silently sends an untouched branch elsewhere. For every
line that is in both versions, the label it resolves to must be the same line."""
import difflib, os, re, sys
REF = re.compile(r'\b(\d+)([fb])\b'); LAB = re.compile(r'^\s*(\d+):')
def code(l): return re.split(r';|//', l, maxsplit=1)[0]
def targets(lines):
    at = {}
    for i, l in enumerate(lines):
        m = LAB.match(l)
        if m: at.setdefault(m[1], []).append(i)
    out = {}
    for i, l in enumerate(lines):
        c = code(l)
        if '"' in c or not re.search(r'\b(b|b\.\w+|bl|cbn?z|tbn?z|adr|ADR)\b', c): continue
        for n, d in REF.findall(c):
            ps = at.get(n, [])
            t = [p for p in ps if p > i][:1] if d == 'f' else [p for p in ps if p <= i][-1:]
            out[(i, n + d)] = t[0] if t else None
    return out
def main(old, new):
    bad = 0
    for f in sorted(os.listdir(new)):
        a, b = os.path.join(old, f), os.path.join(new, f)
        if not f.endswith('.s') or not os.path.exists(a): continue
        A, B = open(a, errors='replace').read().split('\n'), open(b, errors='replace').read().split('\n')
        if A == B: continue
        m = {}
        for x, y, n in difflib.SequenceMatcher(None, A, B, autojunk=False).get_matching_blocks():
            for k in range(n): m[x + k] = y + k
        ta, tb = targets(A), targets(B)
        for (i, r), t in ta.items():
            if i not in m or t is None: continue
            t2 = tb.get((m[i], r))
            if t in m and t2 != m[t] and (t2 is None or A[t:t+3] != B[t2:t2+3]):   # the same lines elsewhere: moved code
                bad += 1
                print(f'{f}:{m[i]+1}: "{B[m[i]].strip()[:60]}" went to line {m[t]+1}, now goes to {t2+1 if t2 is not None else None}')
    print(f'labels: {bad} redirected'); return bad > 0
if __name__ == '__main__': sys.exit(main(*sys.argv[1:3]))
