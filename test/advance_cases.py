"""Second implementation of the conditions of the advancements, for test/t_advance_eval.s. It reads the game's own JSON, not the
row of the pack that src/advance.s reads. Rules: reference/horizon/crates/horizon-client/src/advancements.rs.

  python3 -I test/advance_cases.py gen [seed] [n]   writes build/t_advance/cases.bin: random events, made to fit a criterion and
                                                    then disturbed
  TN=advance_eval tools/t.sh item blocks json nbt netbuf pack
  python3 -I test/advance_cases.py cmp              compares its answers, build/t_advance/answers.bin
  python3 -I test/advance_cases.py names            the numbers in src/inc/advance.inc against those of tools/pack/advance.py"""
import collections, json, math, os, random, re, struct, sys, zipfile
sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT + '/tools/pack')
import export
W = os.environ.get('W', ROOT + '/build/t_advance') + '/'
core = json.load(open(ROOT + '/build/pack/export/core.json'))
full = lambda s: s if ':' in s else 'minecraft:' + s
jar = zipfile.ZipFile(export.client_jar())
P = 'data/minecraft/advancement/'
ADV = {'minecraft:' + n[len(P):-5]: json.loads(jar.read(n)) for n in jar.namelist() if n.startswith(P) and n.endswith('.json')}
CRIT, BY = [], collections.defaultdict(list)            # in the order of the row: ids and names by their bytes
for a in sorted(ADV, key=str.encode):
    for c in sorted(ADV[a]['criteria'], key=str.encode):
        d = ADV[a]['criteria'][c]
        BY[full(d['trigger'])[10:]].append(len(CRIT))
        CRIT.append((a, c, d.get('conditions', {})))
REG = core['registries']
TAG = {(t['reg'], t['name']): {i for i in t['ids']} for t in core['tags']}
RECIPE = [r['name'] for r in core['recipes']]
DIMS = ['minecraft:overworld', 'minecraft:the_nether', 'minecraft:the_end']
_states = json.load(open(ROOT + '/build/pack/export/states.json'))
BLOCK = {}
for b in core['blocks']:
    for s in _states[b['first']:b['first'] + b['count']]:
        BLOCK[s['id']] = (b['name'], {p['name']: p['values'][v] for p, v in zip(b['props'], s['v'])})
OF = collections.defaultdict(list)
for i, (n, _) in BLOCK.items():
    OF[n].append(i)
STONE = OF['minecraft:stone'][0]


def names(reg):
    reg = full(reg)
    return RECIPE if reg == 'minecraft:recipe' else LOOT if reg == 'minecraft:loot_table' else REG[reg]


LOOT = sorted((full(n[len('data/minecraft/loot_table/'):-5]) for n in jar.namelist()
               if n.startswith('data/minecraft/loot_table/') and n.endswith('.json')), key=str.encode)


def expand(reg, v):
    out = set()
    for s in [v] if isinstance(v, str) else v:
        if s.startswith('#'):
            out |= {names(reg)[i] for i in TAG[full(reg), full(s[1:])]}
        else:
            out.add(full(s))
    return out


memo = {}
def matches(v, reg, name):
    if v is None: return True
    k = json.dumps([reg, v])
    if k not in memo: memo[k] = expand(reg, v)
    return name in memo[k]


def rng(v, x):
    if v is None: return True
    if isinstance(v, dict): return x >= v.get('min', -math.inf) and x <= v.get('max', math.inf)
    return v == x


def sqr(v, x):
    if v is None: return True
    lo, hi = (v.get('min', -math.inf), v.get('max', math.inf)) if isinstance(v, dict) else (v, v)
    return (lo * lo if lo > -math.inf else lo) <= x <= hi * hi


f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]
fl = math.floor


class Item(dict): __getattr__ = dict.get
class Ent(dict): __getattr__ = dict.get
AIR = Item(id='minecraft:air', count=0, damage=0, comps={})
SLOTS = ['mainhand', 'offhand', 'feet', 'legs', 'chest', 'head', 'body']
MAXDMG = {}
for i in core['items']:
    MAXDMG[i['name']] = i['dmg']


def item(p, it):
    if p is None: return True
    known = {'items', 'components', 'predicates', 'count'}
    assert set(p) <= known, p
    if not matches(p.get('items'), 'item', it.id if it.count > 0 else 'minecraft:air') or not rng(p.get('count'), it.count): return False
    for k, v in p.get('components', {}).items():
        if full(k) == 'minecraft:damage':
            if it.damage != v or it.count == 0 or not MAXDMG[it.id]: return False
        elif it.comps.get(full(k)) != v: return False
    for k, v in p.get('predicates', {}).items():
        if full(k) == 'minecraft:enchantments':
            have = it.comps.get('minecraft:enchantments', {})
            for e in v:
                if not any(matches(e.get('enchantments'), 'enchantment', n) and rng(e.get('levels'), l) for n, l in have.items()): return False
        elif full(k) == 'minecraft:jukebox_playable':
            assert not v
            if not (it.count and ('music_disc' in it.id) and '!minecraft:jukebox_playable' not in it.comps or 'minecraft:jukebox_playable' in it.comps): return False
        else: raise KeyError(k)
    return True


class Case:
    def block(s, p): return s.blocks.get(tuple(p), 0)

    def smokey(s, p):
        lit = lambda y: 'campfire' in BLOCK[s.block((p[0], y, p[2]))][0] and BLOCK[s.block((p[0], y, p[2]))][1].get('lit') == 'true'
        for i in range(1, 6):
            if lit(p[1] - i): return True
            if s.block((p[0], p[1] - i, p[2])) == STONE: return lit(p[1] - i - 1)
            assert s.block((p[0], p[1] - i, p[2])) in (0, WATER) or 'campfire' not in BLOCK[s.block((p[0], p[1] - i, p[2]))][0] or 1
        return False

    def is_block(s, p, at):
        n, props = BLOCK[s.block(at)]
        return matches(p.get('blocks'), 'block', n) and all(props.get(k) == v for k, v in p.get('state', {}).items())

    def location(s, p, at):
        if p is None: return True
        assert set(p) <= {'position', 'dimension', 'biomes', 'structures', 'smokey', 'block'}, p
        pos = [fl(v) for v in at]
        for i, k in enumerate('xyz'):
            if not rng(p.get('position', {}).get(k), at[i]): return False
        return ((p.get('dimension') is None or full(p['dimension']) == DIMS[s.dim])
                and matches(p.get('biomes'), 'worldgen/biome', s.biome)
                and ('structures' not in p or s.structure is not None and matches(p['structures'], 'worldgen/structure', s.structure))
                and ('smokey' not in p or s.smokey(pos) == p['smokey'])
                and ('block' not in p or s.is_block(p['block'], pos)))

    def distance(s, p, a, b):
        if p is None: return True
        x, y, z = (f32(a[i] - b[i]) for i in range(3))
        return (rng(p.get('x'), abs(x)) and rng(p.get('y'), abs(y)) and rng(p.get('z'), abs(z))
                and sqr(p.get('horizontal'), f32(f32(x * x) + f32(z * z)))
                and sqr(p.get('absolute'), f32(f32(f32(x * x) + f32(y * y)) + f32(z * z))))

    def entity(s, p, e):
        if p is None: return True
        if e is None: return False
        for k, v in p.items():
            k = full(k)[10:]
            if k == 'entity_type': ok = matches(v, 'entity_type', e.kind)
            elif k == 'location': ok = s.location(v, e.pos)
            elif k == 'stepping_on': ok = e.ground and s.location(v, [fl(e.pos[0]) + .5, fl(e.pos[1] - 1e-5) + .5, fl(e.pos[2]) + .5])
            elif k == 'distance': ok = s.distance(v, e.pos, s.player.pos)
            elif k == 'flags':
                assert set(v) == {'is_baby'}; ok = bool(e.baby) == v['is_baby']
            elif k == 'equipment': ok = all(q in e.equip and item(w, e.equip[q]) for q, w in v.items())
            elif k == 'vehicle': ok = s.entity(v, s.ents[e.rides] if e.rides is not None else None)
            elif k == 'passenger': ok = any(s.entity(v, o) for o in [s.player] + s.ents if o and o.rides == e.at)
            elif k == 'effects': ok = all(not w for w in v.values()) and {full(n) for n in v} <= set(e.effects or ())
            elif k == 'type_specific/player':
                assert set(v) == {'looking_at'}
                ok = e is s.player and s.looked is not None and s.entity(v['looking_at'], s.looked)
            elif k == 'type_specific/lightning':
                assert set(v) == {'blocks_set_on_fire'}; ok = e.kind == 'minecraft:lightning_bolt' and rng(v['blocks_set_on_fire'], s.num)
            elif k == 'components':
                ok = True
                for q, w in v.items():
                    kind = full(q)[10:-len('/variant')]; assert q.endswith('/variant'), q
                    ok &= e.kind == 'minecraft:' + kind and e.variant == full(w)
            else: raise KeyError(k)
            if not ok: return False
        return True

    def cond(s, c, this, tool=None):
        if c is None: return True
        if isinstance(c, list): return all(s.cond(x, this, tool) for x in c)
        t = full(c.get('condition', c.get('type', '')))[10:] if 'condition' in c or 'type' in c else None
        if t == 'inverted': return not s.cond(c['term'], this, tool)
        if t == 'all_of': return all(s.cond(x, this, tool) for x in c['terms'])
        if t == 'any_of': return any(s.cond(x, this, tool) for x in c['terms'])
        if t == 'entity_properties':
            assert c['entity'] == 'this'; return this is not None and s.entity(c['predicate'], this)
        if t == 'location_check':
            return s.location(c['predicate'], [s.pos[i] + .5 + c.get('offset' + 'XYZ'[i], 0) for i in range(3)])
        if t == 'match_block':
            assert set(c) <= {'type', 'condition', 'blocks', 'state'}; return s.is_block(c, s.pos)
        if t == 'block_state_property': return s.is_block({'blocks': c['block'], 'state': c.get('properties', {})}, s.pos)
        if t == 'match_tool': return tool is not None and item(c['predicate'], tool)
        if t is None: return s.entity(c, this)
        raise KeyError(t)

    def source(s, p):
        if p is None: return True
        assert set(p) <= {'tags', 'direct_entity'}, p
        return (s.damage is not None and all((s.damage in expand('damage_type', '#' + t['id'].lstrip('#'))) == t['expected'] for t in p.get('tags', []))
                and ('direct_entity' not in p or s.entity(p['direct_entity'], s.direct)))

    def fits(s, c):
        E = s.ents
        for k, v in c.items():
            if k == 'player': ok = s.cond(v, s.player)
            elif k in ('entity', 'projectile', 'lightning', 'cause', 'source', 'villager'): ok = s.cond(v, E[1])
            elif k == 'parent':
                ok = any(s.cond(v, x) and s.cond(c.get('partner'), y) for x, y in ((E[1], E[2]), (E[2], E[1])))
            elif k == 'partner': ok = 'parent' in c
            elif k == 'child': ok = s.cond(v, E[3])
            elif k in ('item', 'fired_from_weapon'): ok = s.item is not None and item(v, s.item)
            elif k == 'killing_blow': ok = s.source(v)
            elif k == 'damage':
                assert set(v) <= {'dealt', 'type', 'blocked'}, v
                ok = rng(v.get('dealt'), s.num) and s.source(v.get('type')) and ('blocked' not in v or v['blocked'] == s.blocked)
            elif k == 'location': ok = s.cond(v, s.player, s.item)
            elif k == 'blocks': n, props = BLOCK[s.state]; ok = matches(v, 'block', n) and all(props.get(q) == w for q, w in c.get('state', {}).items())
            elif k == 'state': ok = 'blocks' in c
            elif k in ('signal_strength', 'levels', 'level', 'count', 'num_bees_inside'): ok = rng({'min': v} if k == 'count' else v, s.num)
            elif k == 'unique_entity_types': ok = rng(v, len({e.kind for e in s.list}))
            elif k == 'distance': ok = s.distance(v, s.start, s.player.pos)
            elif k == 'start_position': ok = s.location(v, s.start)
            elif k == 'loot_tables': ok = matches(v, 'loot_table', s.loot)
            elif k == 'recipes': ok = matches(v, 'recipe', s.recipe)
            elif k == 'ingredients':
                left = list(s.items); ok = True
                for p in v:
                    i = next((i for i, x in enumerate(left) if item(p, x)), None)
                    if i is None: ok = False; break
                    del left[i]
            elif k == 'to': ok = full(v) == DIMS[s.to]
            elif k == 'effects':
                assert not any(v.values()); ok = {full(n) for n in v} <= set(s.player.effects)
            elif k == 'victims':
                if s.trigger == 'channeled_lightning': ok = all(any(s.cond(p, e) for e in s.list) for p in v)
                else:
                    left = list(s.list); ok = True
                    for p in v:
                        i = next((i for i, x in enumerate(left) if s.cond(p, x)), None)
                        if i is None: ok = False; break
                        del left[i]
            elif k == 'bystander': ok = any(s.cond(v, e) for e in s.list)
            else: raise KeyError(k)
            if not ok: return False
        return True


WATER = OF['minecraft:water'][0]
PLAYER = 'minecraft:player'


class Maker:
    """Random situations; `want_*` makes one fit a predicate."""
    def __init__(m, seed): m.r = random.Random(seed)

    def pick(m, reg, v): return m.r.choice(sorted(expand(reg, v)))

    def stack(m, p=None):
        r, p = m.r, p or {}
        it = Item(id=m.pick('item', p['items']) if 'items' in p else r.choice(REG['minecraft:item'][1:]), count=r.choice((1, 1, 1, 64)), damage=0, comps={})
        if MAXDMG[it.id] and r.random() < .3: it['damage'] = r.randrange(1, 20)
        for k, v in p.get('components', {}).items():
            if full(k) == 'minecraft:damage': it['damage'] = v
            else: it['comps'][full(k)] = v
        for k, v in p.get('predicates', {}).items():
            if full(k) == 'minecraft:enchantments':
                for e in v: it['comps'].setdefault('minecraft:enchantments', {})[m.pick('enchantment', e['enchantments']) if 'enchantments' in e else 'minecraft:mending'] = e.get('levels', {}).get('min', 1) + r.choice((0, 0, -1, 1)) or 1
            else: it['id'] = 'minecraft:music_disc_cat'
        if not it.comps and r.random() < .1: it['comps']['minecraft:enchantments'] = {r.choice(REG['minecraft:enchantment']): r.randrange(1, 4)}
        return it

    def ent(m, at):
        r = m.r
        e = Ent(at=at, kind=r.choice(REG['minecraft:entity_type']), pos=[r.randrange(-400, 400) / 16 for _ in range(3)], baby=r.random() < .3,
                ground=r.random() < .7, equip={q: (m.stack() if r.random() < .2 else AIR) for q in SLOTS}, rides=None, variant=None, effects=[])
        if e.kind == PLAYER: e['kind'] = 'minecraft:zombie'
        return e

    def want_loc(m, p, at, c):
        """Changes `at` in place so that the place there fits."""
        r = m.r
        for i, k in enumerate('xyz'):
            v = p.get('position', {}).get(k)
            if v is not None:
                lo, hi = (v.get('min', v.get('max', 0) - 40), v.get('max', v.get('min', 0) + 40)) if isinstance(v, dict) else (v, v)
                at[i] = r.choice((lo, hi, (lo + hi) / 2))
        pos = tuple(fl(v) for v in at)
        if 'dimension' in p: c.dim = DIMS.index(full(p['dimension']))
        if 'biomes' in p: c.biome = m.pick('worldgen/biome', p['biomes'])
        if 'structures' in p: c.structure = m.pick('worldgen/structure', p['structures'])
        if 'block' in p: c.blocks[pos] = m.want_block(p['block'])
        if 'smokey' in p and p['smokey']:
            n = r.randrange(1, 7)
            c.blocks[pos[0], pos[1] - n, pos[2]] = r.choice(OF['minecraft:campfire'] + OF['minecraft:soul_campfire'])
            if n > 1 and r.random() < .5: c.blocks[pos[0], pos[1] - r.randrange(1, n), pos[2]] = r.choice((STONE, WATER))

    def want_block(m, p):
        ids = [i for b in (expand('block', p['blocks']) if 'blocks' in p else [m.r.choice(sorted(OF))]) for i in OF[b]
               if all(BLOCK[i][1].get(k) == v for k, v in p.get('state', {}).items())]
        return m.r.choice(sorted(ids))

    def want_ent(m, p, e, c):
        r = m.r
        for k, v in p.items():
            k = full(k)[10:]
            if k == 'entity_type':
                if e is not c.player: e['kind'] = m.pick('entity_type', v)
            elif k == 'location': m.want_loc(v, e.pos, c)
            elif k == 'stepping_on':
                e['ground'] = True; e.pos[1] = float(fl(e.pos[1])); q = [e.pos[0], e.pos[1] - .5, e.pos[2]]; m.want_loc(v, q, c)
            elif k == 'distance':
                (q, b), = v.items(); d = b.get('min', b.get('max')) * r.choice((1, 1, .9, 1.1))
                e['pos'] = list(c.player.pos); e.pos[1 if q == 'y' else 0] += r.choice((1, -1)) * d
            elif k == 'flags': e['baby'] = v['is_baby']
            elif k == 'equipment':
                for q, w in v.items(): e.equip[q] = m.stack(w)
            elif k in ('vehicle', 'passenger'):
                o = m.ent(0 if k == 'vehicle' else 11); c.ents[o.at] = o; m.want_ent(v, o, c)
                if k == 'vehicle': e['rides'] = o.at
                else: o['rides'] = e.at
            elif k == 'effects': e['effects'] = [full(n) for n in v]
            elif k == 'type_specific/player':
                c.looked = c.ents[5] = m.ent(5); m.want_ent(v['looking_at'], c.looked, c)
            elif k == 'type_specific/lightning':
                e['kind'] = 'minecraft:lightning_bolt'; w = v['blocks_set_on_fire']; c.num = (w if isinstance(w, (int, float)) else w.get('min', w.get('max'))) + r.choice((0, 0, 1))
            elif k == 'components':
                for q, w in v.items():
                    e['variant'] = full(w)
                    if r.random() < .95: e['kind'] = full(q)[:-len('/variant')]

    def want(m, v, e, c, tool=None):
        if v is None: return
        for x in v if isinstance(v, list) else [v]:
            t = full(x.get('condition', x.get('type', '')))[10:]
            if t == 'inverted':
                if m.r.random() < .3: m.want(x['term'], e, c, tool)
            elif t == 'all_of': [m.want(y, e, c, tool) for y in x['terms']]
            elif t == 'any_of': m.want(m.r.choice(x['terms']), e, c, tool)
            elif t == 'entity_properties': m.want_ent(x['predicate'], e, c)
            elif t == 'location_check':
                at = [c.pos[i] + .5 + x.get('offset' + 'XYZ'[i], 0) for i in range(3)]; m.want_loc(x['predicate'], at, c)
            elif t == 'match_block': c.blocks[tuple(c.pos)] = m.want_block(x)
            elif t == 'block_state_property': c.blocks[tuple(c.pos)] = m.want_block({'blocks': x['block'], 'state': x.get('properties', {})})
            elif t == 'match_tool': c.item = m.stack(x['predicate'])
            else: m.want_ent(x, e, c)

    def case(m, ci):
        r = m.r; c = Case(); _, _, k = CRIT[ci]
        c.trigger = next(t for t, l in BY.items() if ci in l)
        c.dim, c.biome, c.structure, c.blocks = r.randrange(3), r.choice(REG['minecraft:worldgen/biome']), None, {}
        c.player = Ent(at=-1, kind=PLAYER, pos=[r.randrange(-300, 300) / 16 for _ in range(3)], baby=False, ground=r.random() < .5, rides=None, effects=[],
                       variant=None, equip={q: (m.stack() if r.random() < .2 else AIR) for q in SLOTS[:6]})
        c.pos = [r.randrange(-20, 20) for _ in range(3)]
        c.ents = [None] * 12
        for i in (1, 2, 3, 4):
            if r.random() < .7: c.ents[i] = m.ent(i)
        c.looked, c.me = None, False; c.num = float(r.randrange(0, 16)); c.start = [r.randrange(-300, 300) / 16 for _ in range(3)]
        c.state, c.damage, c.blocked = r.choice(range(len(BLOCK))), r.choice(REG['minecraft:damage_type'] + [None]), r.random() < .5
        c.recipe, c.loot, c.to = r.choice(RECIPE), r.choice(LOOT), r.randrange(3)
        c.item = m.stack() if r.random() < .8 else None
        c.items = [r.choice((AIR, m.stack())) for _ in range(r.randrange(0, 5))]
        c.list = []; lists = []
        for q, v in k.items():
            who = {'player': -1, 'entity': 1, 'projectile': 1, 'lightning': 1, 'cause': 1, 'source': 1, 'villager': 1, 'parent': 1, 'partner': 2, 'child': 3}.get(q)
            if who is not None and q != 'source' or q == 'source':
                if who > 0 and c.ents[who] is None: c.ents[who] = m.ent(who)
                m.want(v, c.player if who < 0 else c.ents[who], c)
            elif q in ('item', 'fired_from_weapon'): c.item = m.stack(v)
            elif q in ('killing_blow', 'damage'):
                src = v if q == 'killing_blow' else v.get('type', {})
                if q == 'damage':
                    if 'blocked' in v: c.blocked = v['blocked']
                    if 'dealt' in v: c.num = v['dealt'].get('min', 0) + r.choice((0., 1., -1.))
                good = [d for d in REG['minecraft:damage_type'] if all((d in expand('damage_type', '#' + t['id'].lstrip('#'))) == t['expected'] for t in src.get('tags', []))]
                c.damage = r.choice(good)
                if 'direct_entity' in src:
                    c.me = src['direct_entity'].get('minecraft:entity_type') == PLAYER      # the player's own hand
                    c.ents[4] = m.ent(4); m.want_ent(src['direct_entity'], c.player if c.me else c.ents[4], c)
            elif q == 'location': m.want(v, c.player, c)
            elif q == 'blocks': c.state = m.want_block({'blocks': v, 'state': k.get('state', {})})
            elif q in ('signal_strength', 'levels', 'level', 'count', 'num_bees_inside'):
                c.num = float(v if isinstance(v, (int, float)) else v.get('min', v.get('max'))) + r.choice((0, 0, 0, 1, -1))
            elif q == 'distance':
                (w, b), = v.items(); d = b.get('min', b.get('max')) * r.choice((1, 1, .99, 1.01, 1.5)); c.start = list(c.player.pos)
                if w == 'y': c.start[1] += r.choice((1, -1)) * d
                else:
                    t = r.random() * 7; c.start[0] += d * math.cos(t); c.start[2] += d * math.sin(t)
            elif q == 'start_position': pass
            elif q == 'loot_tables': c.loot = m.pick('loot_table', v)
            elif q == 'recipes': c.recipe = m.pick('recipe', v)
            elif q == 'ingredients': c.items = [m.stack(p) for p in v] + c.items[:2]; r.shuffle(c.items)
            elif q == 'to': c.to = DIMS.index(full(v))
            elif q == 'effects': c.player['effects'] = [full(n) for n in v]
            elif q == 'victims': lists = v
            elif q == 'bystander': lists = [v]
            elif q == 'unique_entity_types': lists = [None] * (v if isinstance(v, int) else v.get('min', 1))
        if 'start_position' in k and r.random() < .5:
            v = k['start_position']['position']['y']; d = v.get('min', v.get('max', 0)) - c.start[1]
            c.start[1] += d; c.player.pos[1] += d
        for v in lists[:5]:
            e = m.ent(6 + len(c.list)); m.want(v, e, c); c.list.append(e)
        while len(c.list) < 5 and r.random() < .4: c.list.append(m.ent(6 + len(c.list)))
        r.shuffle(c.list)
        for i, e in enumerate(c.list): e['at'] = 6 + i; c.ents[6 + i] = e
        # one or two things that were right are changed
        for _ in range(r.choice((0, 0, 0, 1, 1, 2))):
            w = r.randrange(9)
            if w == 0: c.dim = r.randrange(3)
            elif w == 1: c.biome = r.choice(REG['minecraft:worldgen/biome'])
            elif w == 2 and c.blocks: q = r.choice(sorted(c.blocks)); c.blocks[q] = r.choice(OF[BLOCK[c.blocks[q]][0]] + [0])
            elif w == 3: c.item = r.choice((None, m.stack()))
            elif w == 4: c.damage = r.choice(REG['minecraft:damage_type'] + [None])
            elif w == 5 and c.ents[1]: c.ents[1]['kind'] = r.choice(REG['minecraft:entity_type'][1:]); c.ents[1]['baby'] ^= True
            elif w == 6: c.player['effects'] = c.player.effects[:-1]
            elif w == 7: c.player['ground'] ^= True
            elif w == 8 and c.list: c.list.pop(); c.ents[6 + len(c.list)] = None
        for e in c.ents:
            if e and e.kind == PLAYER: e['kind'] = 'minecraft:zombie'
        if c.trigger == 'lightning_strike' and c.ents[1]: c.ents[1]['kind'] = 'minecraft:lightning_bolt'     # the hook gets nothing else
        if c.trigger == 'killed_by_arrow': c.num = float(len({e.kind for e in c.list}))
        c.direct = c.player if c.me else c.ents[4]
        return c


def nbt(v):
    if isinstance(v, bool): return 1, bytes([v])
    if isinstance(v, int): return 3, struct.pack('>i', v)
    if isinstance(v, float): return 6, struct.pack('>d', v)
    if isinstance(v, str): b = v.encode(); return 8, struct.pack('>H', len(b)) + b
    if isinstance(v, dict):
        o = b''
        for k, x in v.items(): t, b = nbt(x); o += bytes([t]) + struct.pack('>H', len(k)) + k.encode() + b
        return 10, o + b'\0'
    t = [nbt(x) for x in v]
    return 9, bytes([t[0][0] if t else 0]) + struct.pack('>i', len(t)) + b''.join(b for _, b in t)


CASE, ENT = 3600, 240


def pack(cases, triggers):
    blob, out = bytearray(), bytearray(struct.pack('<4I', len(cases), 0, 0, 0))
    base = 16 + CASE * len(cases)

    def it(x):
        if x is None: x = AIR
        n = o = 0
        if x.comps: b = nbt(x.comps)[1]; o, n = base + len(blob), len(b); blob.extend(b + b'\0' * (-n % 8))
        return struct.pack('<3i2I', REG['minecraft:item'].index(x.id), x.count, x.damage, n, o)

    for c in cases:
        b = bytearray(CASE)
        struct.pack_into('<4I', b, 0, triggers.index(c.trigger), c.dim, REG['minecraft:worldgen/biome'].index(c.biome), len(c.blocks))
        assert len(c.blocks) <= 16
        for i, (p, s) in enumerate(c.blocks.items()): struct.pack_into('<4i', b, 16 + 16 * i, *p, s)
        eff = sum(1 << REG['minecraft:mob_effect'].index(e) for e in set(c.player.effects))
        struct.pack_into('<3dIiQd3d', b, 272, *c.player.pos, c.player.ground, -1 if c.player.rides is None else c.player.rides, eff, c.num, *c.start)
        struct.pack_into('<9i', b, 344, c.state, REG['minecraft:damage_type'].index(c.damage) if c.damage else -1, c.blocked, RECIPE.index(c.recipe),
                         LOOT.index(c.loot), c.to, len(c.list), len(c.items), c.looked is not None)
        struct.pack_into('<4i', b, 380, *c.pos, c.item is not None)
        b[396:416] = it(c.item)
        for i, x in enumerate(c.items): b[416 + 20 * i:436 + 20 * i] = it(x)
        struct.pack_into('<i', b, 596, REG['minecraft:worldgen/structure'].index(c.structure) if c.structure else -1)
        for i, q in enumerate(SLOTS[:6]): b[600 + 20 * i:620 + 20 * i] = it(c.player.equip[q])
        for i, e in enumerate(c.ents):
            if e is None: continue
            a = 720 + ENT * i
            struct.pack_into('<3Ii3d', b, a, 2 if i == 4 and c.me else 1, REG['minecraft:entity_type'].index(e.kind), 128 * e.baby | 2 * e.ground, -1 if e.rides is None else e.rides, *e.pos)
            for j, q in enumerate(SLOTS): b[a + 40 + 20 * j:a + 60 + 20 * j] = it(e.equip[q])
            v = (e.variant or '').encode(); b[a + 184:a + 184 + len(v)] = v
        out += b
    return bytes(out + blob)


def main():
    how = sys.argv[1]
    import importlib.util
    path = ROOT + '/tools/pack/advance.py'
    path = path if os.path.exists(path) else W + 'advance.py'
    sp = importlib.util.spec_from_file_location('advance', path); A = importlib.util.module_from_spec(sp); sp.loader.exec_module(A)
    if how == 'names':
        inc = dict(re.findall(r'\.set (\w+), (\d+)', open(ROOT + '/src/inc/advance.inc').read()))
        for pre, l in (('TR_', A.TRIGGERS), ('OP_', A.OPS)):
            want = {pre + n.upper(): str(i) for i, n in enumerate(l)}; want[pre + 'COUNT'] = str(len(l))
            assert {k: v for k, v in inc.items() if k.startswith(pre)} == want, pre
        print('names of', len(A.TRIGGERS), 'triggers and', len(A.OPS), 'nodes agree')
        return
    keep = [i for t, l in BY.items() if t not in ('recipe_unlocked', 'impossible', 'inventory_changed') for i in l]
    if how == 'gen':
        m = Maker(int(sys.argv[2]) if len(sys.argv) > 2 else 1); n = int(sys.argv[3]) if len(sys.argv) > 3 else 4000
        cases = [m.case(keep[i % len(keep)] if i < 3 * len(keep) else m.r.choice(keep)) for i in range(n)]
        open(W + 'cases.bin', 'wb').write(pack(cases, A.TRIGGERS))
        want = [[i for i in BY[c.trigger] if c.fits(CRIT[i][2])] for c in cases]
        json.dump((want, [{k: repr(v) for k, v in c.__dict__.items()} for c in cases]), open(W + 'want.json', 'w'))
        seen = {i for w in want for i in w}
        print(n, 'cases,', sum(map(bool, want)), 'with a hit;', len(seen), 'of', len(keep), 'criteria hit at least once; never:',
              [CRIT[i][:2] for i in keep if i not in seen][:8])
        return
    want, cases = json.load(open(W + 'want.json'))
    d = open(W + 'answers.bin', 'rb').read(); w = struct.unpack('<%dI' % (len(d) // 4), d); at = bad = 0
    for i, x in enumerate(want):
        n = w[at]; got = list(w[at + 1:at + 1 + n]); at += 1 + n
        if got != x:
            bad += 1
            if bad <= 5: print('case', i, cases[i]['trigger'], 'missing', [CRIT[c] for c in x if c not in got][:3], 'too many', [CRIT[c] for c in got if c not in x][:3], {k: v for k, v in cases[i].items() if k in ('player', 'ents', 'item', 'blocks', 'num', 'pos', 'damage', 'dim', 'biome')})
    assert at == len(w)
    print(len(want), 'cases,', bad, 'unequal'); sys.exit(bad > 0)


main()
