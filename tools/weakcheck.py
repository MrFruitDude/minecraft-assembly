# weakcheck.py FILE...: L labels that belong to a weak definition's atom: when another file defines the function, an address taken of them (adrp, .quad; not a branch, which the assembler resolves) points into the other function
import re, sys, os
bad = 0
for f in sys.argv[1:]:
    weak = set(); cur = None; sect = 'text'; atom = {}; hits = []
    text = open(f).read().split('\n')
    for l in text:
        for m in re.finditer(r'\.weak_definition\s+(\S+)', l): weak.add(m.group(1))
        m = re.match(r'\s*WEAK\w*\s+(\w+)', l)
        if m: weak.add(m.group(1))
    for n, l in enumerate(text, 1):
        s = l.split(';')[0]
        m = re.match(r'\s*(?:FN|WEAK\w*)\s+(\w+)', s)
        if m: atom[sect] = m.group(1); continue
        if re.match(r'\s*\.(text|section|data)\b', s): sect = s.strip().split()[0] + ' '.join(s.split()[1:2]).split(',')[0] + s; sect = 'text' if '.text' in s else sect
        m = re.match(r'([A-Za-z_.$][\w.$]*):', s)
        if not m: continue
        k = m.group(1)
        if k[0] == 'L':
            if atom.get(sect) in weak: hits.append((n, k, atom[sect]))
        else: atom[sect] = k
    for n, k, w in hits:
        uses = [i for i, l in enumerate(text, 1) if re.search(r'(?<!\w)' + re.escape(k) + r'(?!\w)', l.split(';')[0]) and i != n and not re.match(r'\s*(?:\d+:\s*)?(bl?|b\.\w+|c?bn?z|tbn?z)\s', l)]
        if not uses: continue
        strong = [g for g in sys.argv[1:] if g != f and re.search(r'(?m)^\s*(FN\s+%s\b|%s:)' % (w, w), open(g).read()) and not re.search(r'weak_definition\s+%s\b|WEAK\w*\s+%s\b' % (w, w), open(g).read())]
        print('%s:%d %s behind weak %s; used at %s; defined in %s' % (f, n, k, w, uses[:6], strong)); bad += 1
print(bad, 'labels')
