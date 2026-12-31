#!/usr/bin/env python3
"""Writes build/pack/26.4.1.pack (layout: src/inc/parity.inc, notes: docs/PARITY-pack.md)."""
import fcntl, importlib.util, json, os, re, struct, subprocess, sys, time, traceback, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'build/pack')
TARGET = os.path.join(PACK, '26.4.1.pack')
HERE = os.path.join(ROOT, 'tools/pack')
U32 = 0xffffffff


def load(name):
    """Imports a sibling script by path: -I keeps this folder off sys.path."""
    spec = importlib.util.spec_from_file_location('pack_' + name, os.path.join(HERE, name + '.py'))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def constants():
    """Section numbers and record sizes come from parity.inc, so the two cannot drift apart."""
    c = {}
    with open(os.path.join(ROOT, 'src/inc/parity.inc')) as f:
        for m in re.finditer(r'^\.set (\w+), (0x[0-9a-fA-F]+|\d+)', f.read(), re.M):
            c[m[1]] = int(m[2], 0)
    return c


C = constants()
C.setdefault('SEC_BEHAVE', 28)  # until parity.inc names it (docs/PARITY-blocks.md)
C.setdefault('SEC_TEMPLATES', 29)  # likewise (docs/PARITY-structure.md)
TAG_REG = {'minecraft:block': 0, 'minecraft:item': 1, 'minecraft:entity_type': 2, 'minecraft:fluid': 3,
           'minecraft:worldgen/biome': 4, 'minecraft:damage_type': 5, 'minecraft:enchantment': 6}
# Data folders that stay out of SEC_JSON: compiled elsewhere, or not needed at run time.
JSON_SKIP = {'advancement', 'loot_table', 'recipe', 'structure', 'tags', 'datapacks'}
RT = {'crafting_shaped': 0, 'crafting_shapeless': 1, 'smelting': 2, 'blasting': 3, 'smoking': 4, 'campfire_cooking': 5,
      'stonecutting': 6, 'smithing_transform': 7, 'smithing_trim': 8, 'crafting_transmute': 9, 'brewing': 11}
# Ingredient order of the special recipes (RT_SPECIAL): their JSON fields, in this order.
SPECIAL = {'crafting_special_bannerduplicate': ['banner'], 'crafting_dye': ['target', 'dye'],
           'crafting_special_bookcloning': ['source', 'material'],
           'crafting_decorated_pot': ['back', 'left', 'right', 'front'],
           'crafting_special_firework_star_fade': ['target', 'dye'],
           'crafting_special_firework_rocket': ['shell', 'fuel', 'star'], 'crafting_special_repairitem': [],
           'crafting_imbue': ['source', 'material'],
           'crafting_special_firework_star': ['fuel', 'dye', 'trail', 'twinkle', 'shapes.burst', 'shapes.creeper',
                                              'shapes.large_ball', 'shapes.star'],
           'crafting_special_mapextending': ['map', 'material'],
           'crafting_special_shielddecoration': ['banner', 'target']}


def fbits(v):
    return struct.unpack('<I', struct.pack('<f', v))[0]


def squeeze(raw):
    """JSON text without the whitespace between tokens. Strings and numbers keep their exact bytes."""
    return b''.join(re.findall(rb'"(?:[^"\\]|\\.)*"|[^\s"]+', raw))


class Rec:
    """One fixed-size record; fields are written by offset, each checked against its width."""
    def __init__(self, size):
        self.b = bytearray(size)

    def put(self, fmt, off, v):
        struct.pack_into('<' + fmt, self.b, off, v)


class Ctx:
    def __init__(self, core, jar):
        self.core, self.jar = core, jar
        self.strings, self.str_at = bytearray(1), {'': 0}
        self.recdata = [0] * 8  # word 0 is reserved, 1..7 are the directory (docs/PARITY-pack.md)
        self.sec = {}
        self.regs = core['registries']
        self.ids = {r: {n: i for i, n in enumerate(names)} for r, names in self.regs.items()}
        self.tags, self.tag_at = [], {}
        self.all_names = sorted(n for n in jar.namelist() if not n.endswith('/'))
        self.loot_names = sorted(('minecraft:' + n[len('data/minecraft/loot_table/'):-5] for n in
                                  self.names('data/minecraft/loot_table/')), key=lambda s: s.encode())
        self.loot_at = {n: i for i, n in enumerate(self.loot_names)}

    def s(self, text):
        at = self.str_at.get(text)
        if at is None:
            assert '\0' not in text
            at = self.str_at[text] = len(self.strings)
            self.strings += text.encode() + b'\0'
        return at

    def reg(self, registry, name):
        return self.ids[registry][name]

    def block(self, name):
        return self.reg('minecraft:block', name)

    def item(self, name):
        return self.reg('minecraft:item', name)

    def ent(self, name):
        return self.reg('minecraft:entity_type', name)

    def tag(self, reg, name):
        return self.tag_at[reg, name]

    def words(self, w):
        at = len(self.recdata)
        self.recdata += [x & U32 for x in w]
        return at

    def read(self, entry):
        return self.jar.read(entry)

    def names(self, prefix):
        return [n for n in self.all_names if n.startswith(prefix)]

    def loot_json(self, name):
        return json.loads(self.read('data/minecraft/loot_table/%s.json' % name.split(':', 1)[1]))

    def export(self, file):
        with open(os.path.join(PACK, 'export', file)) as f:
            return json.load(f)

    def ingredient(self, v, reg=1):
        """'#tag', 'id' or a list of ids -> ingredient word. reg is the TG_REG the names belong to."""
        if v is None:
            return 0
        if isinstance(v, str) and v.startswith('#'):
            return self.tag(reg, v[1:]) | 1 << 31
        names = [v] if isinstance(v, str) else v
        key = {1: 'minecraft:item', 6: 'minecraft:enchantment'}[reg]
        return self.words([len(names)] + [self.reg(key, n) for n in names])


def strings_first(x):
    """Tags, sorted by (registry number, name bytes). TG_REG 7 names carry their registry: 'registry#name'."""
    rows = []
    for t in x.core['tags']:
        reg = TAG_REG.get(t['reg'], 7)
        name = t['name'] if reg < 7 else t['reg'] + '#' + t['name']
        assert len(set(t['ids'])) == len(t['ids'])
        rows.append((reg, name, t['ids']))
    rows.sort(key=lambda r: (r[0], r[1].encode()))
    out, ids, order = bytearray(), [], []
    for i, (reg, name, listed) in enumerate(rows):
        members = sorted(listed)
        order.append(x.words([len(listed)] + listed) if listed != members else 0)
        x.tag_at[reg, name] = i
        out += struct.pack('<4I', reg, x.s(name), len(ids), len(members))
        ids += members
    x.recdata[2] = x.words([len(order)] + order)  # tag file order, where it is not ascending
    x.sec['TAGS'], x.sec['TAGIDS'] = out, struct.pack('<%dI' % len(ids), *ids)


def empty_models(x):
    """Blocks whose blockstate models draw nothing: a block entity renderer draws them instead."""
    memo = {}

    def elements(m):
        m = m.split(':')[-1]
        if m not in memo:
            memo[m] = False
            j = json.loads(x.read('assets/minecraft/models/%s.json' % m))
            memo[m] = bool(j['elements']) if 'elements' in j else 'parent' in j and elements(j['parent'])
        return memo[m]

    def models(j):
        if isinstance(j, dict):
            for k, v in j.items():
                if k == 'model' and isinstance(v, str):
                    yield v
                else:
                    yield from models(v)
        elif isinstance(j, list):
            for v in j:
                yield from models(v)

    empty = set()
    for n in x.names('assets/minecraft/blockstates/'):
        if not any(elements(m) for m in models(json.loads(x.read(n)))):
            empty.add('minecraft:' + n.rsplit('/', 1)[1][:-5])
    return empty


def blocks(x):
    core, sets = x.core, x.core['sound_sets']
    states = x.export('states.json')
    assert [s['id'] for s in states] == list(range(len(states)))
    empty = empty_models(x)
    bk, pr, pvals, pv_at, strides, varied = bytearray(), bytearray(), [], {}, [], []
    for i, b in enumerate(core['blocks']):
        assert x.block(b['name']) == i
        first, n = b['first'], b['count']
        # Strides are read off the real ids, then every state is checked against the formula.
        mine = states[first:first + n]
        st = []
        for p in range(len(b['props'])):
            one = [s['id'] - first for s in mine if s['v'] == [1 if q == p else 0 for q in range(len(b['props']))]]
            assert len(one) == 1, b['name']
            st.append(one[0])
        for s in mine:
            assert s['block'] == i and s['id'] == first + sum(v * k for v, k in zip(s['v'], st)), b['name']
        strides.append(st)
        r = Rec(C['BK_SIZE'])
        r.put('I', C['BK_NAME'], x.s(b['name']))
        r.put('I', C['BK_FIRST'], first)
        r.put('I', C['BK_COUNT'], n)
        r.put('I', C['BK_DEFAULT'], b['default'])
        r.put('I', C['BK_PROP0'], len(pr) // C['PR_SIZE'])
        r.put('H', C['BK_NPROPS'], len(b['props']))
        r.put('H', C['BK_ITEM'], x.item(b['item']))
        r.put('I', C['BK_CLASS'], x.s(b['class']))
        r.put('I', C['BK_LOOT'], x.loot_at[b['loot']] + 1 if 'loot' in b else 0)
        kinds = {s.get('sounds', -1) for s in mine}
        if len(kinds) > 1:
            varied.append(b['name'])
        k = states[b['default']].get('sounds', -1)
        ss = sets[k] if k >= 0 else {'events': [-1] * 5, 'volume': 1.0, 'pitch': 1.0}
        for f, e in zip(('BREAK', 'STEP', 'PLACE', 'HIT', 'FALL'), ss['events']):
            r.put('H', C['BK_SND' + f], e if e >= 0 else 65535)  # 65535: silent
        r.put('H', C['BK_BETYPE'], b.get('betype', -1) + 1)
        r.put('f', C['BK_VOLUME'], ss['volume'])
        r.put('f', C['BK_PITCH'], ss['pitch'])
        r.put('H', C['BK_FIRECATCH'], b['ignite'])
        r.put('H', C['BK_FIREBURN'], b['burn'])
        r.put('f', 56, b.get('offset_h', 0.0))
        r.put('f', 60, b.get('offset_v', 0.0))
        bk += r.b
        for p, k in zip(b['props'], st):
            v = tuple(x.s(t) for t in p['values'])
            if v not in pv_at:
                pv_at[v] = len(pvals)
                pvals += v
            q = Rec(C['PR_SIZE'])
            q.put('I', C['PR_NAME'], x.s(p['name']))
            q.put('H', C['PR_NVALS'], len(v))
            q.put('H', C['PR_STRIDE'], k)
            q.put('I', C['PR_VAL0'], pv_at[v])
            pr += q.b
    x.sec['BLOCKS'], x.sec['PROPS'] = bk, pr
    x.sec['PVALS'] = struct.pack('<%dI' % len(pvals), *pvals)

    out = bytearray()
    fluids = {'empty': 0, 'water': 1, 'flowing_water': 1, 'lava': 2, 'flowing_lava': 2}
    for s in states:
        b = core['blocks'][s['block']]
        r = Rec(C['ST_SIZE'])
        r.put('H', C['ST_BLOCK'], s['block'])
        r.put('H', C['ST_ITEM'], x.item(b['item']))
        r.put('I', C['ST_FLAGS'], s['f'])
        for f, k in (('HARD', 'hard'), ('RESIST', 'resist'), ('FRICTION', 'fric'), ('SPEED', 'speed'), ('JUMP', 'jump')):
            r.put('f', C['ST_' + f], s[k])
        r.put('H', C['ST_COLL'], s['coll'])
        r.put('H', C['ST_OUTL'], s['outl'])
        r.put('B', C['ST_LIGHT'], s['light'])
        r.put('B', C['ST_DAMP'], s['damp'])
        fl = fluids[s['fluid']]
        r.put('B', C['ST_FLUID'], fl)
        r.put('B', C['ST_FLEVEL'], (s['famount'] | (128 if s['ffall'] else 0)) if fl else 0)
        r.put('B', C['ST_STURDY'], s['full'])
        r.put('B', C['ST_PUSH'], s['push'])
        be = s['f'] & C['SF_BLOCKENT'] and b['name'] in empty
        r.put('B', C['ST_RENDER'], 2 if be else 1 if s['render'] == 'INVISIBLE' else 0)
        r.put('B', C['ST_MAPCOLOR'], s['map'])
        r.put('I', C['ST_SOUND'], s.get('sounds', -1) + 1)
        r.b[44:48] = bytes((s['rigid'], s['center'], s['x'], s['instrument']))
        out += r.b
    x.sec['STATES'] = out
    sh, boxes = bytearray(), []
    for shape in core['shapes']:
        sh += struct.pack('<2I', len(boxes) // 6, len(shape))
        for b in shape:
            boxes += b
    assert len(core['shapes']) < 65536
    x.sec['SHAPES'], x.sec['BOXES'] = sh, struct.pack('<%dd' % len(boxes), *boxes)
    if varied:
        print('sounds differ between states of:', ' '.join(varied))


def provider(x, v, kind):
    """A number provider's value for a plain furnace: constants, div, and the 'not a fast cooker' branch."""
    if isinstance(v, (int, float)):
        return v
    if isinstance(v, str):
        return provider(x, json.loads(x.read('data/minecraft/context_%s_provider/%s.json' % (kind, v.split(':')[-1]))), kind)
    t = v['type']
    if t == 'minecraft:div':
        return provider(x, v['left'], kind) // provider(x, v['right'], kind)
    if t == 'minecraft:conditional' and v['condition'] == 'minecraft:block/fast_cooking':
        return provider(x, v['on_false'], kind)
    raise ValueError('number provider ' + t)


def compost(x, v):
    """Chance in percent that one item raises a composter that already holds something."""
    j = json.loads(x.read('data/minecraft/context_int_provider/%s.json' % v.split(':')[-1])) if isinstance(v, str) else v
    if isinstance(j, int):
        return 100 if j else 0
    d = {e['data']: e['weight'] for e in j['default']['distribution']}
    assert set(d) <= {0, 1} and sum(d.values()) == 100
    return d[1]


def consume_effects(x, effects):
    w = [len(effects)]
    for e in effects:
        k = e['kind']
        if k == 1:
            p = [fbits(e['probability']), len(e['effects'])] + [v for f in e['effects'] for v in f]
        elif k == 2:
            p = [len(e['ids'])] + e['ids']
        elif k == 4:
            p = [fbits(e['diameter']), int(e['directional'])]
        elif k == 5:
            p = [e['sound']]
        else:
            assert e['class'] == 'ClearAllStatusEffectsConsumeEffect', e
            p = []
        w += [k, len(p)] + p
    return x.words(w)


def items(x):
    core = x.core
    tabs, skipped = {}, {}
    for i, t in enumerate(core['tabs']):
        if t['type'] == 'CATEGORY':
            for name in t['items']:
                tabs.setdefault(name, i + 1)
    slots = {'FEET': 1, 'LEGS': 2, 'CHEST': 3, 'HEAD': 4, 'BODY': 5, 'OFFHAND': 6, 'SADDLE': 7}
    out, fd, tl, tr = bytearray(), bytearray(C['FD_SIZE']), bytearray(C['TL_SIZE']), bytearray()
    for i, it in enumerate(core['items']):
        assert x.item(it['name']) == i
        r = Rec(C['IT_SIZE'])
        r.put('I', C['IT_NAME'], x.s(it['name']))
        r.put('H', C['IT_BLOCK'], it.get('block', -1) + 1)
        r.put('H', C['IT_MAXSTACK'], it['max'])
        r.put('I', C['IT_MAXDMG'], it['dmg'])
        flags = (C['IF_FIRERESIST'] if it.get('fireproof') else 0) | (C['IF_GLINT'] if it['glint'] else 0)
        # Attributes: the base attack modifiers, and what armour adds in its own slot.
        val = {}
        for m in it.get('mods', []):
            if m['op'] != 0:  # e.g. a head hiding its wearer from the locator bar
                skipped.setdefault((m['attr'], m['op'], m['amount']), []).append(it['name'])
                continue
            val[m['attr']] = val.get(m['attr'], 0.0) + m['amount']
        for f, a in (('ATKDMG', 'attack_damage'), ('ATKSPD', 'attack_speed'), ('ARMOR', 'armor'),
                     ('TOUGH', 'armor_toughness'), ('KBRES', 'knockback_resistance')):
            r.put('f', C['IT_' + f], val.pop('minecraft:' + a, 0.0))
        for k, v in val.items():
            skipped.setdefault((k, 0, v), []).append(it['name'])
        r.put('B', C['IT_EQSLOT'], slots.get(it.get('slot'), 0))
        r.put('B', C['IT_RARITY'], it['rarity'])
        r.put('H', C['IT_REMAINDER'], x.item(it['remainder']) if 'remainder' in it else 0)
        if 'fuel' in it:
            r.put('I', C['IT_BURN'], provider(x, it['fuel']['burn_time'], 'int'))
        r.put('I', C['IT_LANGKEY'], x.s(it['lang']))
        r.put('H', C['IT_ENCHVAL'], it.get('ench', 0))
        r.put('H', C['IT_CREATIVE'], tabs.get(it['name'], 0))
        food, cons = it.get('food'), it.get('consumable')
        if food or cons:
            r.put('H', C['IT_FOOD'], len(fd) // C['FD_SIZE'])
            f = Rec(C['FD_SIZE'])
            if food:
                f.put('i', C['FD_NUTRITION'], food['nutrition'])
                f.put('f', C['FD_SATURATION'], food['saturation'])
            f.put('I', C['FD_ALWAYS'], int(not food or food['always']))
            if cons:
                f.put('I', C['FD_TICKS'], cons['ticks'])
                f.put('I', C['FD_EFFECTS'], consume_effects(x, cons['effects']) if cons['effects'] else 0)
                f.put('I', 20, cons.get('sound', -1) + 1)
                f.put('B', 24, cons['anim'])
                f.put('B', 25, int(cons['particles']))
                f.put('I', 28, x.item(cons['remainder']) if 'remainder' in cons else 0)
            f.put('B', 26, int(bool(food)))
            fd += f.b
        if 'tool' in it:
            t = it['tool']
            r.put('H', C['IT_TOOL'], len(tl) // C['TL_SIZE'])
            if not t['creative']:
                flags |= 4
            first = len(tr) // C['TR_SIZE']
            for rule in t['rules']:
                speed, drops = rule.get('speed', -1.0), {None: 0, False: 1, True: 2}[rule.get('drops')]
                b = rule['blocks']
                for tag, block in ([(x.tag(0, b[1:]) + 1, 0)] if isinstance(b, str) else [(0, x.block(q)) for q in b]):
                    tr += struct.pack('<2IfI', tag, block, speed, drops)
            tl += struct.pack('<f3I', t['speed'], t['per'], first, len(tr) // C['TR_SIZE'] - first)
        r.put('I', C['IT_FLAGS'], flags)
        if 'compost' in it:
            r.put('B', 56, compost(x, it['compost']['layers'] if isinstance(it['compost'], dict) else it['compost']))
        r.put('B', 57, it.get('weapon', 0))
        if 'brewfuel' in it:
            r.put('B', 58, provider(x, it['brewfuel']['uses'], 'int'))
        r.put('B', C['IT_VFOOD'], it.get('vfood', 0))
        out += r.b
    for k, v in skipped.items():
        print('attribute without an IT field:', k, len(v), 'items,', v[0])
    x.sec['ITEMS'], x.sec['FOODS'], x.sec['TOOLS'], x.sec['TOOLRULES'] = out, fd, tl, tr


def entities(x):
    out = bytearray()
    for i, e in enumerate(x.core['entities']):
        assert x.ent(e['name']) == i
        a = e.get('attrs', {})
        r = Rec(C['ET_SIZE'])
        r.put('I', C['ET_NAME'], x.s(e['name']))
        for f, k in (('WIDTH', 'w'), ('HEIGHT', 'h'), ('EYE', 'eye')):
            r.put('f', C['ET_' + f], e[k])
        r.put('B', C['ET_CATEGORY'], e['cat'])
        r.put('B', C['ET_FLAGS'], e['flags'])
        r.put('H', C['ET_TRACK'], e['track'])
        r.put('H', C['ET_INTERVAL'], min(e['interval'], 65535))
        r.put('H', C['ET_LOOT'], x.loot_at[e['loot']] + 1 if 'loot' in e else 0)
        for f, k in (('HEALTH', 'max_health'), ('SPEED', 'movement_speed'), ('ATTACK', 'attack_damage'),
                     ('FOLLOW', 'follow_range'), ('ARMOR', 'armor'), ('KBRES', 'knockback_resistance'),
                     ('STEP', 'step_height')):
            r.put('f', C['ET_' + f], a.get('minecraft:' + k, 0.0))
        out += r.b
    x.sec['ENTTYPES'] = out


def sounds(x):
    n = x.regs['minecraft:sound_event']
    x.sec['SOUNDS'] = struct.pack('<%dI' % len(n), *map(x.s, n))


def registries(x):
    regs = dict(x.regs)
    for t in x.core['tabs']:  # what each creative tab shows, in order
        regs['mcasm:creative/' + t['name'].split(':')[1]] = t['items']
    out, names = bytearray(), []
    for k in sorted(regs, key=lambda s: s.encode()):
        out += struct.pack('<4I', x.s(k), len(names), len(regs[k]), 0)
        names += map(x.s, regs[k])
    x.sec['REGISTRIES'], x.sec['REGNAMES'] = out, struct.pack('<%dI' % len(names), *names)


def effects(x):
    out = bytearray()
    cat = {'BENEFICIAL': 0, 'HARMFUL': 1, 'NEUTRAL': 2}
    for e in x.core['effects']:
        w = [int(e['instant']), len(e['mods'])]
        for attr, amount, op in e['mods']:
            w += [attr, op, *struct.unpack('<2I', struct.pack('<d', amount))]
        out += struct.pack('<4I', x.s(e['name']), e['color'], cat[e['category']], x.words(w))
    x.sec['EFFECTS'] = out
    lists = [x.words([len(p)] + [v for e in p for v in e]) for p in x.core['potions']]
    x.recdata[1] = x.words([len(lists)] + lists)


def enchantments(x):
    names, recs = [], bytearray()
    for e in x.core['enchantments']:
        names.append(x.s(e['name']))
        short = e['name'].split(':')[1]
        j = json.loads(x.read('data/minecraft/enchantment/%s.json' % short))
        recs += struct.pack('<16I', e['weight'], e['max'], *(int(c) & U32 for c in e['cost']), e['anvil'], e['slots'],
                            x.ingredient(e['supported']), x.ingredient(e.get('primary')),
                            x.ingredient(e['exclusive'], 6) if e['exclusive'] else 0,
                            x.s(j['description']['translate']), x.s('enchantment/' + short), 0, 0, 0)
    x.sec['ENCHANTS'] = struct.pack('<%dI' % len(names), *names) + recs


def biomes(x):
    out = bytearray()
    tag = {t['name']: set(t['ids']) for t in x.core['tags'] if t['reg'] == 'minecraft:worldgen/biome'}
    dims = {d: json.loads(x.read('data/minecraft/dimension_type/%s.json' % d))['attributes']
            for d in ('overworld', 'the_nether', 'the_end')}
    defaults = x.core['attribute_defaults']

    def color(attrs, i, key):
        """The biome's own colour, else its dimension's, else the attribute's default."""
        dim = 'the_nether' if i in tag['minecraft:is_nether'] else 'the_end' if i in tag['minecraft:is_end'] else 'overworld'
        for a in (attrs, dims[dim]):
            v = a.get(key)
            if v is not None:
                assert isinstance(v, str) and len(v) == 7, v
                return int(v[1:], 16)
        r, g, b = (int(c * 255 + 0.5) for c in defaults[key])
        return r << 16 | g << 8 | b

    for i, b in enumerate(x.core['biomes']):
        assert x.reg('minecraft:worldgen/biome', b['name']) == i
        j = json.loads(x.read('data/minecraft/worldgen/biome/%s.json' % b['name'].split(':')[1]))
        swamp = b['grassmod'] == 'SWAMP'
        assert len(b['grass']) == (2 if swamp else 1), b
        r = Rec(C['BI_SIZE'])
        r.put('I', C['BI_NAME'], x.s(b['name']))
        r.put('f', C['BI_TEMP'], b['temp'])
        r.put('f', C['BI_DOWNFALL'], j['downfall'])
        r.put('I', C['BI_FLAGS'], int(b['precip']) | (2 if j.get('temperature_modifier') == 'frozen' else 0) | (4 if swamp else 0))
        r.put('I', C['BI_GRASS'], b['grass'][0])
        r.put('I', C['BI_FOLIAGE'], b['foliage'])
        r.put('I', C['BI_WATER'], b['water'])
        a = j.get('attributes', {})
        r.put('I', C['BI_WATERFOG'], color(a, i, 'minecraft:visual/water_fog_color'))
        r.put('I', C['BI_FOG'], color(a, i, 'minecraft:visual/fog_color'))
        r.put('I', C['BI_SKY'], color(a, i, 'minecraft:visual/sky_color'))
        r.put('I', 40, b['grass'][-1])
        r.put('I', 44, b['dry'])
        out += r.b
    x.sec['BIOMES'] = out


def recipes(x):
    out = bytearray()
    core = x.core['recipes']
    order = {}
    for i, r in enumerate(core):
        order[r['name']] = i
    for t, names in x.core['recipes_by_type'].items():
        got = [order[n] for n in names]
        assert got == sorted(got), 'recipe order differs within ' + t
    for r in core:
        j = json.loads(x.read('data/minecraft/recipe/%s.json' % r['name'].split(':', 1)[1]))
        t = j['type'].split(':')[1]
        kind = RT.get(t, C['RT_SPECIAL'])
        w = h = 0
        extra, res = [], j.get('result')
        if t == 'crafting_shaped':
            rows = j['pattern']
            while rows and not rows[0].strip():
                rows = rows[1:]
            while rows and not rows[-1].strip():
                rows = rows[:-1]
            lo = min(len(q) - len(q.lstrip()) for q in rows if q.strip())
            hi = max(len(q.rstrip()) for q in rows)
            rows = [q[lo:hi] for q in rows]
            w, h = r['w'], r['h']
            assert (len(rows[0]), len(rows)) == (w, h), r['name']
            keys = {k: x.ingredient(v) for k, v in j['key'].items()}
            ing = [keys[c] if c != ' ' else 0 for q in rows for c in q]
        elif t == 'crafting_shapeless':
            ing = [x.ingredient(v) for v in j['ingredients']]
        elif 2 <= kind <= 6:
            ing = [x.ingredient(j['ingredient'])]
        elif kind in (7, 8):
            ing = [x.ingredient(j.get(k)) for k in ('template', 'base', 'addition')]
            if kind == 8:
                extra = [x.reg('minecraft:trim_pattern', j['pattern'])]
        elif t == 'crafting_transmute':
            ing = [x.ingredient(j['input']), x.ingredient(j['material'])]
            extra = [r['min'], r['max'], int(r['add'])]
        elif t == 'brewing':
            res = j['output']
            pot = []
            for part in (j['input'], j['reagent']):
                assert set(part) <= {'item', 'potion_contents'} and set(part.get('potion_contents', {})) <= {'potions'}, j
                p = part.get('potion_contents', {}).get('potions')
                pot.append(x.reg('minecraft:potion', p) + 1 if p else 0)
            p = res.get('components', {}).get('minecraft:potion_contents', {}).get('potion')
            pot.append(x.reg('minecraft:potion', p) + 1 if p else 0)
            ing = [x.ingredient(j['input']['item']), x.ingredient(j['reagent']['item'])]
            extra = pot
        else:
            ing = []
            for f in SPECIAL[t]:
                v = j
                for k in f.split('.'):
                    v = v[k]
                ing.append(x.ingredient(v))
        res = res or {}
        comps = res.get('components')
        at = x.words(ing + [x.s(json.dumps(comps, separators=(',', ':'), ensure_ascii=False)) if comps else 0] + extra)
        q = Rec(C['RC_SIZE'])
        q.put('I', C['RC_NAME'], x.s(r['name']))
        q.put('B', C['RC_TYPE'], kind)
        q.put('B', C['RC_W'], w)
        q.put('B', C['RC_H'], h)
        q.put('B', C['RC_NING'], len(ing))
        q.put('I', C['RC_ING'], at)
        q.put('I', C['RC_RESULT'], x.item(res['id']) if 'id' in res else 0)
        q.put('I', C['RC_COUNT'], res.get('count', 1) if res else 0)
        q.put('f', C['RC_XP'], r.get('xp', 0.0))
        q.put('I', C['RC_TIME'], r.get('time', 0))
        q.put('I', C['RC_GROUP'], x.s(r['group']))
        q.put('I', C['RC_CATEGORY'], r.get('category', 0))
        q.put('I', C['RC_SPECIAL'], x.s(j['type']) if kind == C['RT_SPECIAL'] else 0)
        out += q.b
    x.sec['RECIPES'] = out


def jsons(x):
    rows = []
    for n in x.names('data/minecraft/'):
        short = n[len('data/minecraft/'):]
        if n.endswith('.json') and '/' in short and short.split('/')[0] not in JSON_SKIP:
            rows.append((short[:-5], squeeze(x.read(n))))
    for d in ('overworld', 'nether'):   # from Mojang's reports, for climate.s
        with open(os.path.join(PACK, 'export', 'report_biomes_%s.json' % d), 'rb') as f:
            rows.append(('reports/biome_parameters/' + d, squeeze(f.read())))
    # Spawn answers of the game itself, for spawn.s (docs/PARITY-spawn.md). The first is u16 per state, not JSON.
    mobs = x.export('mob-data.json')
    rows.append(('horizon/spawn_states', struct.pack('<%dH' % len(mobs['states']), *(s[1] for s in mobs['states']))))
    rows.append(('horizon/spawn_placements', json.dumps(
        {k: {'placement': v['placement'].lower(), 'heightmap': v['heightmap'].lower()} for k, v in mobs['placements'].items()},
        separators=(',', ':')).encode()))
    rows.append(('mcasm/recipe_unlocks', load('unlocks').compile(x)))   # for book.s, not JSON either
    rows.append(('mcasm/advancements', load('advance').compile(x)))     # for advance.s
    # What throws back whoever lands on it, for player.s: {u32 block, f32 restitution, f32 share taken off the fall}
    rows.append(('mcasm/bounce', b''.join(struct.pack('<I2f', i, b.get('bounce', 0.0), b.get('fallred', 0.0))
                                          for i, b in enumerate(x.core['blocks']) if 'bounce' in b or 'fallred' in b)))
    rows.sort(key=lambda r: r[0].encode())
    out, data = bytearray(), bytearray()
    for name, text in rows:
        if name in ('horizon/spawn_states', 'mcasm/recipe_unlocks', 'mcasm/advancements', 'mcasm/bounce'):
            data += b'\0' * (-len(data) % 16)       # tables of words
        else:
            json.loads(text)
        out += struct.pack('<4I', x.s(name), len(data), len(text), 0)
        data += text + b'\0'
    x.sec['JSON'], x.sec['JSONDATA'] = out, data


def lang(x):
    j = json.loads(x.read('assets/minecraft/lang/en_us.json'))
    j = load('lang_fix').lang_fix(j, json.loads(x.read('assets/minecraft/lang/deprecated.json')))
    x.sec['LANG'] = b''.join(struct.pack('<2I', x.s(k), x.s(j[k])) for k in sorted(j, key=lambda s: s.encode()))


def loot(x):
    spans, data = [(0, 0)] * len(x.loot_names), b''
    if os.path.exists(os.path.join(HERE, 'loot.py')):
        data, spans = load('loot').compile(x)
        assert len(spans) == len(x.loot_names) and all(0 <= o and o + n <= len(data) for o, n in spans)
    return data, spans


def write(x, spans):
    x.sec['LOOT'] = b''.join(struct.pack('<4I', x.s(n), o, l, 0) for n, (o, l) in zip(x.loot_names, spans))
    x.sec['RECDATA'] = struct.pack('<%dI' % len(x.recdata), *x.recdata)
    x.sec['STRINGS'] = bytes(x.strings)
    at = C['PK_HDR'] + 16 * C['PK_NSEC']
    table, body = [(0, 0)] * C['PK_NSEC'], []
    for name, data in sorted(x.sec.items(), key=lambda s: C['SEC_' + s[0]]):
        pad = -at % 16
        body.append(b'\0' * pad + bytes(data))
        at += pad
        table[C['SEC_' + name]] = (at, len(data))
        at += len(data)
    tmp = TARGET + '.tmp%d' % os.getpid()
    with open(tmp, 'wb') as f:
        f.write(struct.pack('<QQ', C['PK_MAGIC'], C['PK_VERSION']))
        for t in table:
            f.write(struct.pack('<2Q', *t))
        f.write(b''.join(body))
        f.flush()
        os.fsync(f.fileno())
    os.rename(tmp, TARGET)
    print('%s: %d bytes' % (os.path.relpath(TARGET, ROOT), at))


def main():
    t0 = time.time()
    os.makedirs(PACK, exist_ok=True)
    ex = load('export')

    def lock(name):  # one export and one build at a time; released when the process ends
        f = open(os.path.join(PACK, name), 'w')
        fcntl.flock(f, fcntl.LOCK_EX)
        return f

    if '--no-export' not in sys.argv and ex.stale():
        exporting = lock('export.lock')
        cmd = [sys.executable, '-I', os.path.join(HERE, 'export.py')]
        if ex.stale():
            subprocess.run(cmd, check=True)
        exporting.close()
    building = lock('build.lock')
    with open(os.path.join(PACK, 'export/core.json')) as f:
        core = json.load(f)
    failed = dict(core['errors'])
    x = Ctx(core, zipfile.ZipFile(ex.client_jar()))
    for f in (strings_first, blocks, items, entities, sounds, registries, effects, enchantments, biomes, recipes, jsons, lang):
        try:
            f(x)
        except Exception:
            # Stage by stage: what works is published, what does not is an empty section and a loud line.
            if f in (strings_first, blocks, items, entities, sounds):
                raise
            traceback.print_exc()
            failed[f.__name__] = 'see above'
    spans = [(0, 0)] * len(x.loot_names)
    try:
        x.sec['LOOTDATA'], spans = loot(x)
    except Exception:
        traceback.print_exc()
        failed['loot.py'] = 'HOOK FAILED'
    for hook, sec in (('entmodel', 'ENTMODELS'), ('behave', 'BEHAVE'), ('structure', 'TEMPLATES')):
        try:
            if os.path.exists(os.path.join(HERE, hook + '.py')):
                m = load(hook)
                if hook == 'entmodel' and not hasattr(m, 'compile'):
                    x.sec[sec] = m.build(x.export('entity-models.json'), x.export('mob-data.json')['animations'])[0]
                else:
                    x.sec[sec] = m.compile(x)
        except Exception:
            traceback.print_exc()
            failed[hook + '.py'] = 'HOOK FAILED'
    write(x, spans)
    building.close()
    for k, v in failed.items():
        print('INCOMPLETE:', k, v)
    print('%.1f s' % (time.time() - t0))
    sys.exit(2 if failed else 0)


if __name__ == '__main__':
    main()
