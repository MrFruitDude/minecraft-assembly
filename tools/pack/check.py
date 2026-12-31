#!/usr/bin/env python3
"""Checks build/pack/26.4.1.pack against sources the builder does not use, and writes the values test/t_pack.s
compares with (build/pack/t_pack.fix). Its own reader with its own offsets: nothing is shared with build.py.
Sources: Mojang's data reports, the jar's tag and JSON files, and Horizon's prepared facts when they exist."""
import collections, functools, json, os, random, re, struct, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'build/pack')
HORIZON = os.path.join(ROOT, 'build/bench/horizon/horizon-macos-arm64/.local/horizon-client/26.4.1')
bad = collections.Counter()


def check(what, got, want, where=''):
    if got != want:
        bad[what] += 1
        if bad[what] <= 3:
            print('MISMATCH', what, where, 'pack', str(got)[:200], 'expected', str(want)[:200])


def f32(v):
    return struct.unpack('<f', struct.pack('<f', v))[0]


def fnv(data):
    h = 0xcbf29ce484222325
    for b in data:
        h = (h ^ b) * 0x100000001b3 & (1 << 64) - 1
    return h


def read_nbt(b):
    p = 0

    def u(f, n=1):
        nonlocal p
        r = struct.unpack_from('>%d%s' % (n, f), b, p)
        p += struct.calcsize('>%d%s' % (n, f))
        return r

    def s():
        nonlocal p
        n = u('H')[0]
        p += n
        return b[p - n:p].decode()

    def val(t):
        if t <= 6:
            return u(' bhiqfd'[t])[0]
        if t in (7, 11, 12):
            return u({7: 'b', 11: 'i', 12: 'q'}[t], u('i')[0])
        if t == 8:
            return s()
        if t == 9:
            e, n = u('b')[0], u('i')[0]
            return [val(e) for _ in range(n)]
        d = {}
        while e := u('b')[0]:
            k = s()
            d[k] = val(e)
        return d
    t = u('b')[0]
    s()
    return val(t)


def report(name):
    with open(os.path.join(PACK, 'export', name)) as f:
        return json.load(f)


blob = open(os.path.join(PACK, '26.4.1.pack'), 'rb').read()
assert blob[:8] == b'MCMSAPK1' and struct.unpack_from('<Q', blob, 8)[0] == 1
SEC = [struct.unpack_from('<2Q', blob, 16 + 16 * i) for i in range(32)]


def recs(sec, fmt, size):
    off, n = SEC[sec]
    assert n % size == 0
    return [struct.unpack_from('<' + fmt, blob, off + i) for i in range(0, n, size)]


@functools.cache
def text(off):
    a = SEC[0][0] + off
    return blob[a:blob.index(b'\0', a)].decode()


states = recs(1, 'HHI5fHH8BI4B', 48)
blocks = recs(2, '5IHHII5HH2fHH2f', 64)
props = recs(3, 'IHHI', 16)
pvals = [v for v, in recs(4, 'I', 4)]
shapes = recs(5, '2I', 8)
boxes = recs(6, '6d', 48)
items = recs(7, 'IHHIHH5fBBHIIIHH', 64)
ents = recs(8, 'I3fBBHHH7f', 64)
tags = recs(9, '4I', 16)
tagids = [v for v, in recs(10, 'I', 4)]
sounds = [text(v) for v, in recs(15, 'I', 4)]
regs = {text(r[0]): r for r in recs(22, '4I', 16)}
regnames = [v for v, in recs(23, 'I', 4)]
foods = recs(19, 'ifIII', 32)
foodx = [struct.unpack_from('<I4BI', blob, SEC[19][0] + 32 * i + 20) for i in range(len(foods))]
tools = recs(20, 'f3I', 16)
rules = recs(21, '2IfI', 16)
item_names = [text(i[0]) for i in items]
block_names = [text(b[0]) for b in blocks]
jar = zipfile.ZipFile(next(l for l in [sys.argv[1]] if l)) if len(sys.argv) > 1 else None
if jar is None:
    import importlib.util
    sp = importlib.util.spec_from_file_location('ex', os.path.join(ROOT, 'tools/pack/export.py'))
    ex = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(ex)
    jar = zipfile.ZipFile(ex.client_jar())  # only finds the verified jar


def registry(name):
    _, first, count, _ = regs[name]
    return [text(v) for v in regnames[first:first + count]]


def shape(i):
    a, n = shapes[i]
    return [list(b) for b in boxes[a:a + n]]


# ---- every state's id, block and properties, against Mojang's block report
named = []
seen = 0
for name, r in report('report_blocks.json').items():
    b = blocks[block_names.index(name)]
    for s in r['states']:
        st = states[s['id']]
        check('state block', block_names[st[0]], name, s['id'])
        rel, got = s['id'] - b[1], {}
        for p in props[b[4]:b[4] + b[5]]:
            got[text(p[0])] = text(pvals[p[3] + rel // p[2] % p[1]])
        check('state properties', got, s.get('properties', {}), s['id'])
        named.append((s['id'], name, s.get('properties', {})))
        if s.get('default'):
            check('default state', b[3], s['id'], name)
        seen += 1
check('state count', len(states), seen)
named.sort()

# ---- registries, against Mojang's registry report
order = {}
for name, r in report('report_registries.json').items():
    want = [n for n, _ in sorted(r['entries'].items(), key=lambda e: e[1]['protocol_id'])]
    order[name] = want
    check('registry', registry(name) if name in regs else None, want, name)
check('item order', item_names, order['minecraft:item'])
check('entity order', [text(e[0]) for e in ents], order['minecraft:entity_type'])
check('sound order', sounds, order['minecraft:sound_event'])
check('block order', block_names, order['minecraft:block'])

# ---- every tag, resolved from the jar's own files
DIRS = {'minecraft:' + d: k for k, d in enumerate(('block', 'item', 'entity_type', 'fluid', 'worldgen/biome', 'damage_type', 'enchantment'))}
raw = collections.defaultdict(dict)
for n in jar.namelist():
    if n.startswith('data/minecraft/tags/') and n.endswith('.json'):
        rest = n[len('data/minecraft/tags/'):-5]
        reg = max((r for r in regs if rest.startswith(r.split(':')[1] + '/')), key=len, default=None)
        if reg is None:
            check('tag registry', None, rest)
            continue
        raw[reg]['minecraft:' + rest[len(reg.split(':')[1]) + 1:]] = [v if isinstance(v, str) else v['id'] for v in json.loads(jar.read(n))['values']]


# The registries read from data files are numbered by name (path, then namespace)
for name in regs:
    if name in order or name.startswith('mcasm:'):
        continue
    d = 'data/minecraft/%s/' % name.split(':')[1]
    check('data registry', registry(name), sorted('minecraft:' + n[len(d):-5] for n in jar.namelist() if n.startswith(d) and n.endswith('.json')), name)


def resolve(reg, name):
    """Members in file order, nested tags in place, the first mention counts."""
    out = {}
    for v in raw[reg][name]:
        out.update(resolve(reg, v[1:]) if v.startswith('#') else {v: 0})
    return out


ids = {r: {n: i for i, n in enumerate(registry(r))} for r in regs}
want_tags, want_order = {}, {}
for reg, t in raw.items():
    for name in t:
        k = DIRS.get(reg, 7)
        n = name if k < 7 else reg + '#' + name
        want_order[k, n] = [ids[reg][m] for m in resolve(reg, name)]
        want_tags[k, n] = sorted(want_order[k, n])
got_tags = {(t[0], text(t[1])): tagids[t[2]:t[2] + t[3]] for t in tags}
check('tag names', sorted(set(got_tags) ^ set(want_tags)), [])
for k, v in want_tags.items():
    check('tag members', got_tags.get(k), v, k)
words = [v for v, in recs(12, 'I', 4)]
lists = lambda at: words[at + 1:at + 1 + words[at]]
check('tag file order count', len(lists(words[2])), len(tags))
for t, at in zip(tags, lists(words[2])):
    k = t[0], text(t[1])
    check('tag file order', lists(at) if at else got_tags[k], want_order.get(k), k)
keys = [(t[0], text(t[1]).encode()) for t in tags]
check('tag order', keys, sorted(keys))

# ---- JSON files, language
lang = json.loads(jar.read('assets/minecraft/lang/en_us.json'))
old = json.loads(jar.read('assets/minecraft/lang/deprecated.json'))    # Minecraft's own list of removed and renamed keys
lang = {k: v for k, v in lang.items() if k not in old['removed']}
for k, new in old['renamed'].items():
    moved = lang.pop(k, None)
    lang.pop(new, None)
    if moved is not None:
        lang[new] = moved
lg = recs(26, '2I', 8)
check('language', {text(k): text(v) for k, v in lg}, lang)
jf = recs(24, '4I', 16)
for n, o, l, _ in jf:
    a = SEC[25][0] + o
    if text(n).startswith('reports/'):  # not in the jar: made by Mojang's generator, compared with Horizon's run of it
        f = os.path.join(HORIZON, '../../datagen/out', text(n).replace('parameters/', 'parameters/minecraft/') + '.json')
        if os.path.exists(f):
            check('biome report', json.loads(blob[a:a + l]), json.load(open(f)), text(n))
        continue
    if text(n).startswith('horizon/'):  # from the exporter: the tests of spawn.s compare the use
        check('spawn tables', (text(n), l == 2 * len(states)), (text(n), text(n) == 'horizon/spawn_states'), text(n))
        continue
    if text(n) == 'mcasm/recipe_unlocks':   # u32 {recipe, kind, value}: tools/pack/unlocks.py
        rows = list(struct.iter_unpack('<3I', blob[a:a + l]))
        check('recipe unlocks', len({r[0] for r in rows}),
              sum(bool(json.loads(jar.read(f)).get('rewards', {}).get('recipes')) for f in jar.namelist()
                  if f.startswith('data/minecraft/advancement/recipes/') and f.endswith('.json')), text(n))
        continue
    if text(n) == 'mcasm/bounce':           # {u32 block, f32 restitution, f32 fall reduction}, for player.s
        rows = {block_names[b]: (r, f) for b, r, f in struct.iter_unpack('<I2f', blob[a:a + l])}
        check('bouncing blocks', rows, {k: v for k, v in [('minecraft:slime_block', (1.0, 0.0)), ('minecraft:shelf_mushroom', (0.75, 0.5))]
                                        + [(k, (0.75, 0.5)) for k in block_names if k.endswith('_bed') and k != 'minecraft:straw_bed']}, text(n))
        continue
    if text(n) == 'mcasm/advancements':     # tools/pack/advance.py; test/t_advance.s and test/advance_cases.py compare the use
        w = struct.unpack_from('<20I', blob, a)
        names = {f[len('data/minecraft/advancement/'):-5] for f in jar.namelist()
                 if f.startswith('data/minecraft/advancement/') and f.endswith('.json')}
        check('advancements', {text(struct.unpack_from('<I', blob, a + 4 * (w[2] + 16 * i))[0])[10:] for i in range(w[1])}, names, text(n))
        check('advancement table', (a % 16, 4 * w[16]), (0, l), text(n))
        continue
    check('json', json.loads(blob[a:a + l]), json.loads(jar.read('data/minecraft/%s.json' % text(n))), text(n))
check('biome reports', {text(j[0]) for j in jf if text(j[0]).startswith('reports/')},
      {'reports/biome_parameters/overworld', 'reports/biome_parameters/nether'})
check('worldgen files', {text(j[0]) for j in jf if text(j[0]).startswith('worldgen/')},
      {n[len('data/minecraft/'):-5] for n in jar.namelist() if n.startswith('data/minecraft/worldgen/') and n.endswith('.json')})

# ---- state facts, items and entities, against Horizon's exports from the same game
PUSH = ['PUSH_PULL', 'PUSH', 'POPPED', 'IMMOVEABLE', 'IGNORE_ENTITY']
if os.path.exists(HORIZON + '/gameplay-facts.json'):
    snd = lambda i: {} if i == 65535 else {'id': sounds[i]}
    varied = set()
    for g in json.load(open(HORIZON + '/gameplay-facts.json'))['states']:
        i, s = g['id'], states[g['id']]
        b = blocks[s[0]]
        fl = s[2]
        for bit, k in ((2, 'full_collision'), (4, 'can_occlude'), (8, 'solid_render'), (16, 'replaceable'), (32, 'requires_tool'),
                       (64, 'random_ticks'), (128, 'block_entity'), (256, 'skylight_down'), (512, 'shape_occlusion'),
                       (8192, 'ignited_by_lava'), (16384, 'offset'), (32768, 'outline_offset')):
            check(k, bool(fl & bit), g[k], i)
        for at, k in ((3, 'hardness'), (4, 'explosion_resistance'), (5, 'friction'), (6, 'speed_factor'), (7, 'jump_factor')):
            check(k, s[at], f32(g[k]), i)
        check('emission', s[10], g['emission'], i)
        check('dampening', s[11], g['dampening'], i)
        check('push', PUSH[s[15]], g['push'], i)
        check('invisible', s[16] != 0, g['render_shape'] == 'INVISIBLE' or s[16] == 2, i)
        check('state item', item_names[s[1]], g['item'], i)
        check('outline', [[round(v, 9) for v in q] for q in shape(s[9])], [[round(v, 9) for v in q] for q in g['outline']], i)
        so = g['sound']
        got = [snd(e) for e in b[9:14]] + [b[15], b[16]]
        want = [so[k] for k in ('break', 'step', 'place', 'hit', 'fall')] + [f32(so['volume']), f32(so['pitch'])]
        if got != want and i != b[3]:
            varied.add(block_names[s[0]])
        else:
            check('block sounds', got, want, i)
    print('sounds that vary by state:', sorted(varied))
    bb = json.load(open(HORIZON + '/block-behaviours.json'))
    own_rule = set()
    smother = set(want_tags[0, 'minecraft:causes_suffocation'])
    for i, g in enumerate(bb['states']):
        s = states[i]
        check('sturdy', s[14] | s[20] << 6 | s[19] << 12, (g[0] & 63) | (g[0] >> 6 & 63) << 6 | (g[0] >> 12 & 63) << 12, i)
        check('legacy solid', bool(s[2] & 4096), bool(g[1] & 1), i)
        check('air', bool(s[2] & 2048), bool(g[1] & 2), i)
        check('conductor, source, analog', s[21] & 7, g[1] >> 2 & 7, i)
        # Horizon exports this one without tags loaded, but the default rule asks #causes_suffocation. So its flag
        # is a lower bound, and tag plus full collision box an upper one that blocks with their own rule can miss.
        default = s[0] in smother and bool(s[2] & 2)
        if s[21] & 8:
            check('suffocates', bool(g[1] & 64) or default, True, i)
        else:
            check('suffocates', bool(g[1] & 64), False, i)
            if default:
                own_rule.add(block_names[s[0]])
        check('collides', bool(s[2] & 1), not g[1] & 32, i)
        f = bb['fluids'][g[2]].split(':')[1]
        kind = 0 if f == 'empty' else 1 if 'water' in f else 2
        check('fluid', (s[12], s[13]), (kind, (g[3] | (128 if g[4] else 0)) if kind else 0), i)
    print('never suffocate despite the tag:', len(own_rule), 'blocks,', sorted(own_rule)[::6])
    for i, g in enumerate(bb['blocks']):
        check('block class', text(blocks[i][7]), next(c for c in g['class'] if c), g['name'])
        # setFlammable(block, ignite odds, burn odds)
        check('fire', (blocks[i][17], blocks[i][18]), (bb['fire']['igniteOdds'].get(g['name'], 0), bb['fire']['burnOdds'].get(g['name'], 0)), g['name'])
    CAT = ['monster', 'creature', 'ambient', 'axolotls', 'underground_water_creature', 'water_creature', 'water_ambient', 'misc']
    et = json.load(open(HORIZON + '/entity-types.json'))
    for e in ents:
        n = text(e[0])
        g = et[n]
        a = g.get('attributes', {})
        check('entity size', e[1:4], (f32(g['width']), f32(g['height']), f32(g['eye_height'])), n)
        check('entity category', CAT[e[4]], g['category'], n)
        check('fire immune', e[5] & 1, int(g['fire_immune']), n)
        check('attributes', e[9:16], tuple(f32(a.get('minecraft:' + k, 0)) for k in ('max_health', 'movement_speed', 'attack_damage', 'follow_range', 'armor', 'knockback_resistance', 'step_height')), n)
    it = json.load(open(HORIZON + '/items.json'))
    RAR = ['common', 'uncommon', 'rare', 'epic']
    SLOT = ['', 'feet', 'legs', 'chest', 'head', 'body', 'offhand', 'saddle']
    for i, r in enumerate(items):
        n = item_names[i]
        c = {k.split(':')[1]: v for k, v in it[n].items()}
        check('stack limit', r[2], c.get('max_stack_size', 64), n)
        check('durability', r[3], c.get('max_damage', 0), n)
        check('rarity', RAR[r[12]], c.get('rarity', 'common'), n)
        check('slot', SLOT[r[11]], c.get('equippable', {}).get('slot', SLOT[r[11]] if r[11] == 0 else ''), n)
        check('enchantable', r[17], c.get('enchantable', {}).get('value', 0), n)
        check('glint', bool(r[15] & 2), c.get('enchantment_glint_override', False), n)
        m = collections.Counter()
        for q in c.get('attribute_modifiers', []):
            if q['operation'] == 'add_value':
                m[q['type'].split(':')[1]] += q['amount']
        check('item attributes', r[6:11], tuple(f32(m[k]) for k in ('attack_damage', 'attack_speed', 'armor', 'armor_toughness', 'knockback_resistance')), n)
        check('has consumable or food', bool(r[4]), 'food' in c or 'consumable' in c, n)
        if 'food' in c:
            fd = foods[r[4]]
            check('food', fd[:3], (c['food']['nutrition'], f32(c['food']['saturation']), int(c['food'].get('can_always_eat', False))), n)
        if 'consumable' in c:
            q, fx, w = c['consumable'], foodx[r[4]], foods[r[4]][4]
            check('consumable', (sounds[fx[0] - 1], fx[2], fx[3]), (q.get('sound', 'minecraft:entity.generic.eat'), int(q.get('has_consume_particles', True)), int('food' in c)), n)
            check('left over', item_names[fx[5]] if fx[5] else None, c.get('use_remainder', {}).get('id'), n)
            eff = registry('minecraft:mob_effect')
            got = []
            for _ in range(words[w] if w else 0):
                w = w + 1 if not got else w
                kind, size = words[w:w + 2]
                got.append((kind, words[w + 2:w + 2 + size]))
                w += 2 + size
            want = []
            for e in q.get('on_consume_effects', []):
                t = e['type'].split(':')[1]
                if t == 'apply_effects':
                    want.append((1, [struct.unpack('<I', struct.pack('<f', e.get('probability', 1)))[0], len(e['effects'])] + [v for f in e['effects'] for v in (
                        eff.index(f['id']), f['duration'], f.get('amplifier', 0), f.get('ambient', False) | f.get('show_particles', True) * 2 | f['show_icon'] * 4)]))
                elif t == 'remove_effects':
                    l = [e['effects']] if isinstance(e['effects'], str) else e['effects']
                    want.append((2, [len(l)] + [eff.index(v) for v in l]))
                elif t == 'clear_all_effects':
                    want.append((3, []))
                elif t == 'teleport_randomly':
                    want.append((4, [struct.unpack('<I', struct.pack('<f', e.get('diameter', 16)))[0], int(e.get('directional_particles', True))]))
                else:
                    want.append((5, [sounds.index(e['sound'])]))
            check('consume effects', got, want, n)
            check('eat ticks', foods[r[4]][3], int(f32(c['consumable'].get('consume_seconds', 1.6)) * 20), n)
        check('has tool', bool(r[5]), 'tool' in c, n)
        if 'tool' in c:
            t, w = tools[r[5]], c['tool']
            check('tool', t[:2], (f32(w.get('default_mining_speed', 1)), w.get('damage_per_block', 1)), n)
            want = []
            for q in w['rules']:
                bl = q['blocks']
                sp, dr = f32(q.get('speed', -1)), {None: 0, False: 1, True: 2}[q.get('correct_for_drops')]
                want += [(z, sp, dr) for z in ([bl] if isinstance(bl, str) else bl)]
            got = [('#' + text(tags[q[0] - 1][1]) if q[0] else block_names[q[1]], q[2], q[3]) for q in rules[t[2]:t[2] + t[3]]]
            check('tool rules', got, want, n)
    for t in json.load(open(HORIZON + '/creative-inventory.json'))['tabs']:
        name = 'mcasm:creative/' + t['id'].split(':')[1]
        shown = [re.search(r'(?:^\{|,)id:"([^"]+)"\}$', v)[1] for v in t['items']]
        if name.endswith('/search'):  # Horizon has operator rights, which appends the operator tab here
            op = registry('mcasm:creative/op_blocks')
            check('operator tab in search', bool(op) and shown[-len(op):] == op, True)
            shown = shown[:-len(op)] if op else shown
        check('creative tab', registry(name), shown, name)
    # Collision boxes, as filled cells of Horizon's grid for the same shape (the boxes may be cut differently)
    nbt = read_nbt(open(HORIZON + '/cached-collision.nbt', 'rb').read())
    grids, dynamic, done = nbt['shapes'], set(), {}
    real = lambda q: struct.unpack('>d', struct.pack('>q', q))[0]
    for i, k in enumerate(nbt['cached_shapes']):
        if k < 0:
            dynamic.add(block_names[states[i][0]])
            continue
        c = states[i][8]
        if (k, c) not in done:
            q = grids[k]
            ax = [[real(v) for v in q[a]] for a in 'xyz']
            n = [len(a) - 1 for a in ax]
            got = [0] * len(q['occupied'])
            edges = all(any(abs(b[m + e] - v) < 1e-7 for v in ax[m]) for b in shape(c) for m in range(3) for e in (0, 3))
            for b in shape(c):
                cells = [[j for j in range(n[m]) if b[m] < (ax[m][j] + ax[m][j + 1]) / 2 < b[m + 3]] for m in range(3)]
                for u in cells[0]:
                    for v in cells[1]:
                        for w in cells[2]:
                            got[(u * n[1] + v) * n[2] + w] = 1
            done[k, c] = edges and got == list(q['occupied'])
        check('collision boxes', done[k, c], True, (i, block_names[states[i][0]]))
    print(len(done), 'collision shapes compared; no fixed shape in Horizon:', sorted(dynamic))
else:
    print('SKIP Horizon facts: not prepared on this machine')

# ---- enchantments and biomes, against the jar
SLOTS = ['mainhand', 'offhand', 'feet', 'legs', 'chest', 'head', 'body', 'saddle']
GROUP = {'any': SLOTS, 'hand': SLOTS[:2], 'armor': SLOTS[2:7]}
rec = [v for v, in recs(12, 'I', 4)]


def listed(w, names):
    if w == 0:
        return None
    if w >> 31:
        return '#' + text(tags[w & 0x7fffffff][1])
    n = [names[v] for v in rec[w + 1:w + 1 + rec[w]]]
    return n[0] if len(n) == 1 else n


en = SEC[17][1] // 68
for i, n in enumerate(registry('minecraft:enchantment')):
    j = json.loads(jar.read('data/minecraft/enchantment/%s.json' % n.split(':')[1]))
    check('enchantment name', text(struct.unpack_from('<I', blob, SEC[17][0] + 4 * i)[0]), n)
    e = struct.unpack_from('<2I4iI6I', blob, SEC[17][0] + 4 * en + 64 * i)
    c = [j[k][q] for k in ('min_cost', 'max_cost') for q in ('base', 'per_level_above_first')]
    check('enchantment', e[:7], (j['weight'], j['max_level'], *c, j['anvil_cost']), n)
    want = {q for g in j['slots'] for q in GROUP.get(g, [g])}
    check('enchantment slots', {q for b, q in enumerate(SLOTS) if e[7] >> b & 1}, want, n)
    check('enchantment items', [listed(w, item_names) for w in e[8:10]], [j['supported_items'], j.get('primary_items')], n)
    check('enchantment exclusive', listed(e[10], registry('minecraft:enchantment')), j.get('exclusive_set'), n)
    check('enchantment text', text(e[11]), j['description']['translate'], n)
hexc = lambda v: int(v[1:], 16) if isinstance(v, str) else v & 0xffffff
KEYS = {5: 'foliage_color', 6: 'water_color', 11: 'dry_foliage_color'}
ATTR = {7: 'water_fog_color', 8: 'fog_color', 9: 'sky_color'}
for i, r in enumerate(recs(18, 'I2f9I16x', 64)):
    n = text(r[0])
    j = json.loads(jar.read('data/minecraft/worldgen/biome/%s.json' % n.split(':')[1]))
    check('biome order', n, registry('minecraft:worldgen/biome')[i])
    check('biome climate', (r[1], r[2], r[3] & 3), (f32(j['temperature']), f32(j['downfall']),
          int(j['has_precipitation']) | 2 * (j.get('temperature_modifier') == 'frozen')), n)
    for at, k in KEYS.items():
        if k in j['effects']:
            check('biome ' + k, r[at], hexc(j['effects'][k]), n)
    if 'grass_color' in j['effects'] and 'grass_color_modifier' not in j['effects']:
        check('biome grass', r[4], hexc(j['effects']['grass_color']), n)
    for at, k in ATTR.items():
        v = j.get('attributes', {}).get('minecraft:visual/' + k)
        if v is not None:
            check('biome ' + k, r[at], hexc(v), n)

# ---- burning and composting: the values every furnace and composter guide lists
extra = [struct.unpack_from('<3B', blob, SEC[7][0] + 64 * i + 56) for i in range(len(items))]
for n, v in dict(coal=1600, charcoal=1600, coal_block=16000, lava_bucket=20000, blaze_rod=2400, dried_kelp_block=4001, stick=100,
                 oak_planks=300, oak_log=300, oak_slab=150, bamboo=50, wooden_pickaxe=200, white_wool=100, white_carpet=67,
                 oak_boat=1200, oak_sapling=100, stone=0, crimson_planks=0).items():
    check('burn ticks', items[item_names.index('minecraft:' + n)][14], v, n)
for n, v in dict(wheat_seeds=30, oak_leaves=30, melon_slice=50, sugar_cane=50, apple=65, wheat=65, bread=85, hay_block=85,
                 cake=100, pumpkin_pie=100, stone=0).items():
    check('compost chance', extra[item_names.index('minecraft:' + n)][0], v, n)
check('brewing fuel', {item_names[i]: e[2] for i, e in enumerate(extra) if e[2]}, {'minecraft:blaze_powder': 20})

# ---- recipes: names, results, ingredients against the jar
rec = [v for v, in recs(12, 'I', 4)]
rc = recs(11, 'I4BIIIfIIIII', 48)


def ingredient(w):
    if w == 0:
        return None
    if w >> 31:
        return '#' + text(tags[w & 0x7fffffff][1])
    n = [item_names[v] for v in rec[w + 1:w + 1 + rec[w]]]
    return n[0] if len(n) == 1 else n


kinds = collections.Counter()
for r in rc:
    n = text(r[0])
    j = json.loads(jar.read('data/minecraft/recipe/%s.json' % n.split(':')[1]))
    ing = [ingredient(w) for w in rec[r[5]:r[5] + r[4]]]
    res = j.get('result', j.get('output'))
    if res and 'id' in res:
        check('recipe result', (item_names[r[6]], r[7]), (res['id'], res.get('count', 1)), n)
    if j['type'] == 'minecraft:crafting_shaped':
        cells = {(y, x): j['key'][c] for y, row in enumerate(j['pattern']) for x, c in enumerate(row) if c != ' '}
        y0, x0 = min(y for y, _ in cells), min(x for _, x in cells)
        got = {(i // r[2] + y0, i % r[2] + x0): v for i, v in enumerate(ing) if v is not None}
        check('shaped recipe', got, cells, n)
    elif j['type'] == 'minecraft:crafting_shapeless':
        check('shapeless recipe', ing, j['ingredients'], n)
    elif 'ingredient' in j:
        check('single recipe', (ing, r[9], r[8]), ([j['ingredient']], j.get('cookingtime', r[9]), f32(j.get('experience', 0))), n)
    # after the ingredients: the result's components as JSON, then what the type adds
    w = rec[r[5] + r[4]:]
    if isinstance(res, dict) and 'id' in res:
        check('recipe components', json.loads(text(w[0])) if w[0] else None, res.get('components'), n)
    if j['type'].startswith('minecraft:smithing'):
        check('smithing', ing, [j.get(k) for k in ('template', 'base', 'addition')], n)
        if 'pattern' in j:
            check('trim pattern', registry('minecraft:trim_pattern')[w[1]], j['pattern'], n)
    elif j['type'] == 'minecraft:crafting_transmute':
        check('transmute', ing, [j['input'], j['material']], n)
    elif j['type'] == 'minecraft:brewing':
        pot = registry('minecraft:potion')
        check('brewing items', ing, [j['input']['item'], j['reagent']['item']], n)
        check('brewing potions', [pot[v - 1] if v else None for v in w[1:4]],
              [j[k].get('potion_contents', {}).get('potions') for k in ('input', 'reagent')]
              + [res.get('components', {}).get('minecraft:potion_contents', {}).get('potion')], n)
    kinds[j['type'].split(':')[1]] += 1
print(dict(kinds))
check('recipe count', len(rc), sum(n.startswith('data/minecraft/recipe/') and n.endswith('.json') for n in jar.namelist()))

# ---- fixture for t_pack.s. u32 magic, then tables of {u32 count, records}; strings are offsets into a blob.
rng = random.Random(26041)
blobs, at = bytearray(1), {}


def st(t):
    if t not in at:
        at[t] = len(blobs)
        blobs.extend(t.encode() + b'\0')
    return at[t]


tables = []
# 1: every state: text form, id; one property and value to read; the state after changing it
rows = []
value_order = {b: r.get('properties', {}) for b, r in report('report_blocks.json').items()}
bypropid = {(n, tuple(sorted(p.items()))): i for i, n, p in named}
for i, n, p in named:
    full = n + ('[' + ','.join('%s=%s' % kv for kv in rng.sample(sorted(p.items()), len(p))) + ']' if p else '')
    if p:
        k = rng.choice(sorted(p))
        vals = value_order[n][k]
        v = rng.choice(vals)
        rows.append((st(full), i, st(k), st(p[k]), vals.index(p[k]), st(v), bypropid[n, tuple(sorted({**p, k: v}.items()))]))
    else:
        rows.append((st(full), i, 0, 0, 0xffffffff, 0, i))
tables.append((7, rows))
# 2: names -> ids: domain 0 block 1 item 2 entity 3 sound 4 effect 5 enchantment 6 biome
rows = []
for d, r in enumerate(('block', 'item', 'entity_type', 'sound_event', 'mob_effect', 'enchantment', 'worldgen/biome')):
    rows += [(d, st(n), i) for i, n in enumerate(order.get('minecraft:' + r) or registry('minecraft:' + r))]
tables.append((3, rows))
# 3: registry entries, a sample
rows = [(st(r), st(n), i) for r, names in order.items() for i, n in rng.sample(list(enumerate(names)), min(6, len(names)))
        if names.index(n) == i]
tables.append((3, rows))
# 4: tag membership: half members, half not
rows = []
picks = sorted(want_tags)
size = {k: len(ids[r]) for r, k in DIRS.items()}
while len(rows) < 400:
    k = rng.choice(picks)
    n = size[k[0]] if k[0] < 7 else len(ids[k[1].split('#')[0]])
    i = rng.choice(want_tags[k]) if len(rows) % 2 and want_tags[k] else rng.randrange(n)
    rows.append((k[0], st(k[1]), i, int(i in want_tags[k])))
tables.append((4, rows))
# 5: outlines of sampled states as box count and FNV-1a of the f64 boxes, from Horizon's facts
rows = []
if os.path.exists(HORIZON + '/gameplay-facts.json'):
    gf = json.load(open(HORIZON + '/gameplay-facts.json'))['states']
    for i in rng.sample(range(len(states)), 400):
        if not gf[i]['outline_offset']:
            h = fnv(struct.pack('<%dd' % (6 * len(gf[i]['outline'])), *(v for q in gf[i]['outline'] for v in q)))
            rows.append((i, len(gf[i]['outline']), h & 0xffffffff, h >> 32))
tables.append((4, rows))
# 6: items: id, stack limit, durability, language key, English name
rows = []
if os.path.exists(HORIZON + '/items.json'):
    for i, n in enumerate(order['minecraft:item']):
        c = it[n]
        # potions, tipped arrows and the like are named by their contents, not by a fixed key
        key = c['minecraft:item_name'].get('translate') if isinstance(c.get('minecraft:item_name'), dict) else None
        if key in lang:
            rows.append((i, c.get('minecraft:max_stack_size', 64), c.get('minecraft:max_damage', 0), st(key), st(lang[key])))
tables.append((5, rows))
# 7: JSON files: name, length and FNV-1a of the text (compared with the jar above)
rows = []
for n, o, l, _ in jf[::37]:
    h = fnv(blob[SEC[25][0] + o:SEC[25][0] + o + l])
    rows.append((st(text(n)), l, h & 0xffffffff, h >> 32))
tables.append((4, rows))
out = bytearray(b'TPK1')
for w, rows in tables:
    out += struct.pack('<I', len(rows))
    for r in rows:
        assert len(r) == w
        out += struct.pack('<%dI' % w, *r)
with open(os.path.join(PACK, 't_pack.fix'), 'wb') as f:
    f.write(struct.pack('<I', len(blobs)) + blobs + out)
print('%d states, %d blocks, %d items, %d entity types, %d sounds, %d tags, %d recipes, %d shapes, %d json, %d lang' % (
    len(states), len(blocks), len(items), len(ents), len(sounds), len(tags), len(rc), len(shapes), len(jf), len(lg)))
print('OK' if not bad else 'FAILED: ' + ', '.join('%s x%d' % kv for kv in bad.items()))
sys.exit(1 if bad else 0)
