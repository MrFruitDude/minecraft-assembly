"""Holds what test/t_creative.s wrote (build/t_creative/tabs.bin, tips.txt) against the list the game itself made for Horizon: every stack of every
tab with its components, and the tooltip of every stack the search knows.   python3 -I test/creative_ref.py CREATIVE-INVENTORY.JSON"""
import json, pathlib, re, struct, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'build/t_creative'
IDS = json.load(open(ROOT / 'build/pack/export/core.json'))['registries']['minecraft:item']
TABS = 'building_blocks colored_blocks natural_blocks functional_blocks redstone_blocks hotbar search tools_and_utilities combat food_and_drinks ingredients spawn_eggs op_blocks inventory'.split()


def snbt(t):
    """The SNBT of that list: numbers with a type letter become plain ones"""
    at = 0
    def value():
        nonlocal at
        c = t[at]
        if c == '{':
            at += 1; d = {}
            while t[at] != '}':
                k = word(); at += 1; d[k] = value()
                if t[at] == ',': at += 1
            at += 1; return d
        if c == '[':
            at += 1; l = []
            m = re.match(r'[IBL];', t[at:])
            if m: at += 2
            while t[at] != ']':
                l.append(value())
                if t[at] == ',': at += 1
            at += 1; return l
        if c in '"\'': return word()
        w = word(); m = re.fullmatch(r'(-?[\d.]+)[bslfd]?', w)
        return (float(m[1]) if '.' in m[1] else int(m[1])) if m else w
    def word():
        nonlocal at
        if t[at] in '"\'':
            q, r = t[at], ''; at += 1
            while t[at] != q:
                if t[at] == '\\': at += 1
                r += t[at]; at += 1
            at += 1; return r
        m = re.match(r'[^\s:,\]}]+', t[at:]); at += len(m[0]); return m[0]
    return value()


def nbt(b):
    at = 0
    def take(f):
        nonlocal at
        v, = struct.unpack_from('>' + f, b, at); at += struct.calcsize('>' + f); return v
    def text():
        nonlocal at
        n = take('H'); s = b[at:at + n].decode(); at += n; return s
    def value(k):
        if k in (1, 2, 3, 4, 5, 6): return take('.bhiqfd'[k])
        if k == 8: return text()
        if k == 9: e = take('B'); return [value(e) for _ in range(take('i'))]
        if k == 10:
            d = {}
            while (e := take('B')): n = text(); d[n] = value(e)
            return d
        return [take({7: 'b', 11: 'i', 12: 'q'}[k]) for _ in range(take('i'))]
    k = take('B'); text(); return value(k)


want = {t['id'].split(':')[1]: t for t in json.load(open(sys.argv[1]))['tabs']}
d, at, bad, n, comps = (OUT / 'tabs.bin').read_bytes(), 0, 0, 0, 0
got = {}
while at < len(d):
    tab, count = struct.unpack_from('<2I', d, at); at += 8; l = got[TABS[tab]] = []
    for _ in range(count):
        item, damage, num, size = struct.unpack_from('<4I', d, at); at += 16
        l.append((IDS[item], num, nbt(d[at:at + size]) if size else {})); at += size
for name in TABS:
    w = [(v['id'], v['count'], v.get('components', {})) for v in map(snbt, want[name]['items'])]
    if len(w) != len(got[name]): print(f'{name}: {len(got[name])} stacks, should be {len(w)}'); bad += 1
    for i, (a, b) in enumerate(zip(got[name], w)):
        n += 1; comps += bool(b[2])
        if a != b:
            bad += 1
            if bad < 12: print(name, i, 'is', a, 'should be', b)
print(f'{n} stacks, {comps} with components, {bad} wrong')

tips = [t.split('\n')[:-1] for t in (OUT / 'tips.txt').read_text().split('\1')[:-1]]
wrong, told = {}, 0
for (item, _, _), have, lines in zip(got['search'], tips, want['search']['lines']):
    have = [re.sub('§.', '', l).strip() for l in have]; have = [l for l in have if l]
    lines = [l.strip() for l in lines if l.strip()]
    if any(l.startswith('When in Main Hand') for l in lines):       # that list was made without a player: +6 in place of 7 in all
        have, lines = ([l for l in x if not re.search('Attack (Damage|Speed)$', l)] for x in (have, lines))
    told += len(lines)
    if have != lines: wrong.setdefault(item, []).append((have, lines))
for item, l in list(wrong.items())[:int(sys.argv[2]) if sys.argv[2:] else 25]: print(f'{item} x{len(l)}: says {l[0][0]}, should say {l[0][1]}')
print(f'{len(tips)} tooltips, {told} lines, {sum(map(len, wrong.values()))} differ')
print('creative_ref: %d failures' % (bad + sum(map(len, wrong.values())))); sys.exit(bool(bad or wrong))
