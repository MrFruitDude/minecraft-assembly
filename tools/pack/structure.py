"""Pack section 29 (SEC_TEMPLATES): vanilla's structure templates, what every block state does under rotation, and
the template pools, processor lists, structures and structure sets as tables.

Hook for build.py: compile(ctx) -> bytes. Layout: docs/PARITY-structure.md. Sources: the client jar's
data/minecraft/structure/*.nbt, and Horizon's VanillaStructureBlockExporter (structure-blocks.json).
Order of blocks, reading of states and jigsaw defaults as in horizon-world/src/worldgen/structure/template.rs.
"""
import gzip, json, struct

MAGIC = 0x314C5054  # "TPL1"
HDR, REC, JIG, ENT = 128, 64, 32, 40
DROP = 0xFFFF       # a jigsaw block that leaves nothing behind
PREFIX = 'data/minecraft/structure/'
WG = 'data/minecraft/worldgen/'
NONE = 0xFFFF
NUM = {1: ('>b', 1), 2: ('>h', 2), 3: ('>i', 4), 4: ('>q', 8), 5: ('>f', 4), 6: ('>d', 8)}


class Raw:
    """A compound that also keeps its bytes."""
    def __init__(self, d, b):
        self.d, self.b = d, b


def tag(b, o, t):
    """Payload of type t at o -> (value, end). Compounds are Raw."""
    if t in NUM:
        return struct.unpack_from(NUM[t][0], b, o)[0], o + NUM[t][1]
    if t == 8:
        n = struct.unpack_from('>H', b, o)[0]
        return b[o + 2:o + 2 + n].decode(), o + 2 + n
    if t == 9:
        e, n = struct.unpack_from('>bi', b, o)
        o, r = o + 5, []
        for _ in range(n):
            v, o = tag(b, o, e)
            r.append(v)
        return r, o
    if t == 10:
        at, r = o, {}
        while b[o]:
            e, n = b[o], struct.unpack_from('>H', b, o + 1)[0]
            k = b[o + 3:o + 3 + n].decode()
            r[k], o = tag(b, o + 3 + n, e)
        return Raw(r, b[at:o + 1]), o + 1
    if t in (7, 11, 12):
        n = struct.unpack_from('>i', b, o)[0]
        end = o + 4 + n * {7: 1, 11: 4, 12: 8}[t]
        return b[o + 4:end], end
    raise ValueError('tag type %d' % t)


class States:
    """Block states by name and properties."""
    def __init__(self, ctx):
        self.b = {b['name']: b for b in ctx.core['blocks']}
        self.v = [s['v'] for s in ctx.export('states.json')]
        self.at = {}
        for i, b in enumerate(ctx.core['blocks']):
            for s in range(b['first'], b['first'] + b['count']):
                self.at[i, tuple(self.v[s])] = s
        self.i = {b['name']: i for i, b in enumerate(ctx.core['blocks'])}

    def find(self, name, props, strict=False):
        """Unknown properties and values are skipped (template.rs read_state), or give None when strict."""
        b = self.b.get(name)
        if b is None:
            return None if strict else self.b['minecraft:air']['default']
        v = list(self.v[b['default']])
        for k, x in props.items():
            p = next((i for i, q in enumerate(b['props']) if q['name'] == k), -1)
            if p >= 0 and x in b['props'][p]['values']:
                v[p] = b['props'][p]['values'].index(x)
            elif strict:
                return None
        return self.at[self.i[name], tuple(v)]

    def read(self, t):
        d = t.d
        name = d.get('id', d.get('Name'))
        p = d.get('properties', d.get('Properties'))
        return self.find(name, p.d if p else {})

    def text(self, s):
        """'minecraft:oak_log[axis=x]{..}' -> state or None (template.rs parse_state_string)."""
        s = s.split('{')[0].strip()
        name, _, rest = s.partition('[')
        assert not rest or rest.endswith(']'), s
        props = dict((a.strip() for a in q.split('=', 1)) for q in rest[:-1].split(',') if q.strip())
        return self.find(name if ':' in name else 'minecraft:' + name, props, True)


def full_id(s):
    return s if ':' in s else 'minecraft:' + s


def to_nbt(v):
    """processor.rs json_to_nbt -> (tag type, payload)"""
    if isinstance(v, bool):
        return 1, struct.pack('>b', v)
    if isinstance(v, int):
        return (3, struct.pack('>i', v)) if -1 << 31 <= v < 1 << 31 else (4, struct.pack('>q', v))
    if isinstance(v, float):
        return 6, struct.pack('>d', v)
    if isinstance(v, str):
        b = v.encode()
        return 8, struct.pack('>H', len(b)) + b
    if isinstance(v, list):
        r = [to_nbt(q) for q in v]
        assert len({t for t, _ in r}) < 2
        return 9, struct.pack('>bi', r[0][0] if r else 0, len(r)) + b''.join(b for _, b in r)
    out = b''
    for k, q in v.items():
        t, b = to_nbt(q)
        out += struct.pack('>bH', t, len(k)) + k.encode() + b
    return 10, out + b'\0'


class Tables:
    """Everything of worldgen/ that structures need. Unknown shapes stop the build: nothing is left out silently."""
    PROJ = {'rigid': 0, 'terrain_matching': 1}
    HMAP = {None: 0, 'WORLD_SURFACE_WG': 1, 'OCEAN_FLOOR_WG': 2}
    KINDS = ['jigsaw', 'buried_treasure', 'igloo', 'swamp_hut', 'desert_pyramid', 'jungle_temple', 'ruined_portal',
             'woodland_mansion', 'ocean_monument', 'shipwreck', 'ocean_ruin', 'mineshaft', 'stronghold', 'fortress',
             'nether_fossil', 'end_city']
    ADAPT = {None: 0, 'none': 0, 'bury': 1, 'beard_thin': 2, 'beard_box': 3, 'encapsulate': 4}
    STEPS = ['raw_generation', 'lakes', 'local_modifications', 'underground_structures', 'surface_structures',
             'strongholds', 'underground_ores', 'underground_decoration', 'fluid_springs', 'vegetal_decoration',
             'top_layer_modification']
    VERT = ['on_land_surface', 'partly_buried', 'on_ocean_floor', 'in_mountain', 'underground', 'in_nether']

    def __init__(self, ctx, st, put, templates):
        self.ctx, self.st, self.put = ctx, st, put
        self.tpl = {n: i for i, n in enumerate(templates)}
        self.lists, self.list_at, self.sets, self.elems = [], {}, {}, []
        self.json = {}
        for kind in ('template_pool', 'processor_list', 'structure', 'structure_set'):
            at = WG + kind + '/'
            self.json[kind] = {'minecraft:' + n[len(at):-5]: json.loads(ctx.read(n)) for n in ctx.names(at)
                               if n.endswith('.json')}
        self.pools = sorted(self.json['template_pool'], key=str.encode)
        aliases = set()
        self.walk(self.json['structure'], aliases)
        self.pools_real = len(self.pools)
        self.pools += sorted(aliases - set(self.pools))     # names only an alias gives a meaning
        self.pool_at = {n: i for i, n in enumerate(self.pools)}

    def walk(self, v, out):
        for q in v.values() if isinstance(v, dict) else v if isinstance(v, list) else ():
            self.walk(q, out)
        if isinstance(v, dict) and 'alias' in v:
            out.add(v['alias'])

    def pool(self, name):
        return self.pool_at.get(full_id(name), NONE)

    def ids(self, reg, table, v):
        """'#tag', 'id' or a list -> ids"""
        if isinstance(v, list):
            return sorted({i for q in v for i in self.ids(reg, table, q)})
        if v.startswith('#'):
            return self.tags(reg, full_id(v[1:]))
        return [self.ctx.reg(table, full_id(v))]

    def tags(self, reg, name):
        i = self.ctx.tag_at.get((reg, name))
        if i is None:
            return []
        first, n = struct.unpack_from('<2I', self.ctx.sec['TAGS'], i * 16 + 8)
        return struct.unpack_from('<%dI' % n, self.ctx.sec['TAGIDS'], first * 4)

    def blocks(self, v):
        """Offset of a bitmap over block ids"""
        ids = tuple(self.ids(0, 'minecraft:block', v))
        if ids not in self.sets:
            m = 0
            for i in ids:
                m |= 1 << i
            self.sets[ids] = self.put(m.to_bytes((len(self.ctx.core['blocks']) + 63) // 64 * 8, 'little'), 8)
        return self.sets[ids]

    def biomes(self, v):
        m = 0
        for i in self.ids(4, 'minecraft:worldgen/biome', v):
            m |= 1 << i
        assert m < 1 << 256
        return m.to_bytes(32, 'little')

    def state(self, v):
        r = self.st.find(full_id(v), {}, True) if isinstance(v, str) else self.st.find(full_id(v['id']), v.get('properties', {}), True)
        assert r is not None, v
        return r

    def rule(self, r):
        """RL, 48 bytes"""
        def test(t):
            k = t['predicate_type'].split(':')[-1]
            if k == 'always_true':
                return 0, 0, 0.
            if k == 'block_match':
                return 1, self.blocks(t['block']), 0.
            if k == 'random_block_match':
                return 2, self.blocks(t['block']), t['probability']
            if k == 'tag_match':
                return 1, self.blocks('#' + t['tag']), 0.
            assert k == 'blockstate_match', k
            return 3, self.state(t['block_state']), 0.
        a, b = test(r['input_predicate']), test(r['location_predicate'])
        p = r.get('position_predicate', {'predicate_type': 'minecraft:always_true'})
        axis = 0
        if p['predicate_type'] != 'minecraft:always_true':
            assert p['predicate_type'] == 'minecraft:axis_aligned_linear_pos'
            axis = 1 + 'xyz'.index(p.get('axis', 'y'))
        m = r.get('block_entity_modifier')
        assert m is None or m['type'] == 'minecraft:append_loot'
        assert set(r) <= {'input_predicate', 'location_predicate', 'position_predicate', 'block_entity_modifier', 'output_state'}
        return struct.pack('<4B4I2f2f2i2I', a[0], b[0], axis, 0, a[1], b[1], self.state(r['output_state']),
                           self.ctx.s(m['loot_table']) if m else 0, a[2], b[2], p.get('min_chance', 0.),
                           p.get('max_chance', 0.), p.get('min_dist', 0), p.get('max_dist', 0), 0, 0)[:48]

    def procs(self, v, name=''):
        """Index of a processor list: a name, an array or an object"""
        if isinstance(v, str):
            v = full_id(v)
            return self.list_at[v] if v in self.list_at else self.procs(self.json['processor_list'][v], v)
        key = name or json.dumps(v, sort_keys=True)
        if key in self.list_at:
            return self.list_at[key]
        ops, whole = b'', 0
        for p in v['processors'] if isinstance(v, dict) else v:
            k = p['processor_type'].split(':')[-1]
            limit = 0
            if k == 'capped':
                assert set(p) == {'processor_type', 'delegate', 'limit'} and isinstance(p['limit'], int) and p['limit'] > 0
                limit, whole, p = p['limit'], 1, p['delegate']
                k = p['processor_type'].split(':')[-1]
                assert k == 'rule'
            if k == 'rule':
                assert set(p) == {'processor_type', 'rules'}
                at = self.put(b''.join(self.rule(r) for r in p['rules']))
                ops += struct.pack('<4I', 4 if limit else 3, at, len(p['rules']), limit)
            elif k == 'block_rot':
                q = p.get('rottable_blocks')
                ops += struct.pack('<IIfI', 1, self.blocks(q) if q is not None else 0, p['integrity'], 0)
            elif k == 'protected_blocks':
                ops += struct.pack('<4I', 2, self.blocks(p['value']), 0, 0)
            else:
                raise ValueError(k)
        self.list_at[key] = len(self.lists)
        self.lists.append(struct.pack('<4I', self.ctx.s(name), self.put(ops) if ops else 0, len(ops) // 16, whole))
        return self.list_at[key]

    def saved(self, e, proj=None):
        """PoolElement::save"""
        k = full_id(e['element_type'])
        if k == 'minecraft:empty_pool_element':
            return {'element_type': k}
        r = {'element_type': k}
        if 'location' in e:
            r.update(location=e['location'], processors=e['processors'])
        if 'feature' in e:
            r['feature'] = e['feature']
        if 'elements' in e:
            r['elements'] = [self.saved(q, e['projection']) for q in e['elements']]
        r['projection'] = proj or e['projection']
        if 'override_liquid_settings' in e:
            r['override_liquid_settings'] = e['override_liquid_settings']
        return r

    def element(self, e, proj=None):
        """EL, 32 bytes -> its index"""
        k = e['element_type'].split(':')[-1]
        i = len(self.elems)
        self.elems.append(None)
        rec = [0, 1, 0, 0, 0, 0, 0, 0, 0]       # kind, projection, legacy, liquid, template, processors, feature, first, count
        if k != 'empty_pool_element':
            rec[1] = self.PROJ[proj or e['projection']]
        if k in ('single_pool_element', 'legacy_single_pool_element'):
            rec[0], rec[2] = 1, k.startswith('legacy')
            rec[3] = {None: 0, 'apply_waterlogging': 1, 'ignore_waterlogging': 2}[e.get('override_liquid_settings')]
            # A template vanilla does not ship (ancient_city names some) is empty: the record behind the last one.
            rec[4], rec[5] = self.tpl.get(full_id(e['location']), len(self.tpl)), self.procs(e['processors'])
        elif k == 'feature_pool_element':
            rec[0], rec[6] = 2, self.ctx.s(full_id(e['feature']))
        elif k == 'list_pool_element':
            assert not any(q['element_type'].endswith('list_pool_element') for q in e['elements'])
            sub = [self.element(q, e['projection']) for q in e['elements']]
            assert sub == list(range(i + 1, i + 1 + len(sub)))
            rec[0], rec[7], rec[8] = 3, sub[0], len(sub)
        else:
            assert k == 'empty_pool_element', k
        t, b = to_nbt(self.saved(e, proj))
        self.elems[i] = struct.pack('<4B2H5I', *rec[:6], rec[6], rec[7], rec[8], self.put(b), len(b))[:32].ljust(32, b'\0')
        return i

    def height(self, i):
        """min_y, max_y of an element that is not empty, unrotated: bounding_box([0;3])"""
        k, _, _, _, tpl, _, _, first, n = struct.unpack_from('<4B2H3I', self.elems[i])
        if k == 1:
            top = self.sizes[tpl][1] - 1
            return min(0, top), max(0, top)
        if k == 3:
            r = [self.height(q) for q in range(first, first + n) if self.elems[q][0]]
            return min(q[0] for q in r), max(q[1] for q in r)
        return 0, 0

    def make(self, sizes):
        self.sizes = sizes
        put, s = self.put, self.ctx.s
        for n in sorted(self.json['processor_list'], key=str.encode):
            self.procs(n)
        pools = b''
        for n in self.pools:
            p = self.json['template_pool'].get(n)
            if p is None:
                pools += struct.pack('<IHHIIiI', s(n), NONE, 0, 0, 0, 0, 0).ljust(32, b'\0')
                continue
            order, top = [], 0
            for e in p['elements']:
                i = self.element(e['element'])
                assert 1 <= e['weight'] <= 150
                order += [i] * e['weight']
                if self.elems[i][0]:
                    lo, hi = self.height(i)
                    top = max(top, hi - lo + 1)
            pools += struct.pack('<IHHIIiI', s(n), self.pool(p['fallback']), 1, len(order),
                                 put(struct.pack('<%dH' % len(order), *order)), top, 0).ljust(32, b'\0')
        names = sorted(self.json['structure'], key=str.encode)
        structs = b''.join(self.structure(n, self.json['structure'][n]) for n in names)
        snames = sorted(self.json['structure_set'], key=str.encode)
        sets = b''.join(self.set(n, self.json['structure_set'][n], names, snames) for n in snames)
        # features that place templates: lists written into them, as "first template#key", or "feature#key" without one
        def walk(v, name):
            if isinstance(v, dict):
                for k in ('processors', 'fossil_processors', 'overlay_processors'):
                    if isinstance(v.get(k), (dict, list)):
                        t = v.get('templates')
                        self.procs(v[k], '%s#%s' % (full_id(t[0]['data']['id']) if t else name, k))
                for k, q in v.items():
                    if 'processors' not in k:
                        walk(q, name)
            elif isinstance(v, list):
                for q in v:
                    walk(q, name)
        for n in self.ctx.names(WG + 'feature/'):
            walk(json.loads(self.ctx.read(n)), 'minecraft:' + n[len(WG + 'feature/'):-5])
        self.coded()
        return [self.pools_real, len(self.pools), put(pools), len(self.elems), put(b''.join(self.elems)),
                len(self.lists), put(b''.join(self.lists)), len(names), put(structs, 8), len(snames), put(sets, 8),
                self.blocks('#minecraft:stairs'), self.blocks('#minecraft:slabs'), self.blocks('#minecraft:walls')]

    def coded(self):
        """Processor lists that pieces built by code use: ocean_ruin.rs and ruined_portal.rs, processors. What depends on
        the piece (integrity, mossiness, blocks to ignore) is added by src/pieces.s"""
        always = {'predicate_type': 'minecraft:always_true'}
        for temp, block in ('warm', 'sand'), ('cold', 'gravel'):
            self.procs([{'processor_type': 'minecraft:capped', 'limit': 5, 'delegate': {
                'processor_type': 'minecraft:rule', 'rules': [{
                    'input_predicate': {'predicate_type': 'minecraft:block_match', 'block': 'minecraft:' + block},
                    'location_predicate': always, 'output_state': {'id': 'minecraft:suspicious_' + block},
                    'block_entity_modifier': {'type': 'minecraft:append_loot',
                                              'loot_table': 'minecraft:archaeology/ocean_ruin_' + temp}}]}}],
                       'horizon:ocean_ruin/' + temp)

        def rule(block, p, out):
            t = {'predicate_type': 'minecraft:block_match', 'block': 'minecraft:' + block}
            if p:
                t = {'predicate_type': 'minecraft:random_block_match', 'block': 'minecraft:' + block, 'probability': p}
            return {'input_predicate': t, 'location_predicate': always, 'output_state': {'id': 'minecraft:' + out}}
        for name, ocean, cold in ('warm', 0, 0), ('cold', 0, 1), ('ocean', 1, 0), ('ocean_cold', 1, 1):
            rules = [rule('gold_block', .3, 'air'), rule('lava', 0, 'magma_block') if ocean
                     else rule('lava', 0, 'netherrack') if cold else rule('lava', .2, 'magma_block')]
            if not cold:
                rules.append(rule('netherrack', .07, 'magma_block'))
            self.procs([{'processor_type': 'minecraft:rule', 'rules': rules},
                        {'processor_type': 'minecraft:protected_blocks', 'value': '#minecraft:features_cannot_replace'}],
                       'horizon:ruined_portal/' + name)

    def anchor(self, v):
        (k, y), = v.items()
        return ['absolute', 'above_bottom', 'below_top'].index(k), y

    def provider(self, v):
        """kind of low, low, kind of high, high, drawn"""
        if 'type' not in v:
            return (*self.anchor(v), 0, 0, 0)
        assert v['type'] == 'minecraft:uniform' and set(v) == {'type', 'min_inclusive', 'max_inclusive'}, v
        return (*self.anchor(v['min_inclusive']), *self.anchor(v['max_inclusive']), 1)

    def binding(self, b):
        """Words: kind | length of all words << 8, then per kind"""
        k = b['type'].split(':')[-1]
        if k == 'direct':
            w = [0, self.pool(b['alias']), self.pool(b['target'])]
        elif k == 'random':
            t = b['targets']
            w = [1, self.pool(b['alias']), len(t), sum(q['weight'] for q in t)]
            for q in t:
                w += [q['weight'], self.pool(q['data'])]
        else:
            assert k == 'random_group', k
            t = b['groups']
            w = [2, len(t), sum(q['weight'] for q in t)]
            for q in t:
                sub = [x for c in q['data'] for x in self.binding(c)]
                w += [q['weight'], len(q['data']), len(sub)] + sub
        w[0] |= len(w) << 8
        return w

    def structure(self, n, v):
        """SD, 192 bytes"""
        kind = self.KINDS.index(v['type'].split(':')[-1])
        flags, extra, pad, dist, sjig, pool, depth = 0, [0] * 8, (0, 0), (0, 0), 0, NONE, 0
        height, ali = (0, 0, 0, 0, 0), []
        f = lambda x: struct.unpack('<I', struct.pack('<f', x))[0]
        known = {'type', 'biomes', 'step', 'terrain_adaptation', 'spawn_overrides'}
        if kind == 0:
            known |= {'max_distance_from_center', 'project_start_to_heightmap', 'size', 'start_height', 'start_pool',
                      'use_expansion_hack', 'start_jigsaw_name', 'dimension_padding', 'liquid_settings', 'pool_aliases'}
            flags = (1 if v['use_expansion_hack'] else 0) | (2 if v.get('liquid_settings') == 'ignore_waterlogging' else 0)
            pad = v.get('dimension_padding', 0)
            pad = (pad, pad) if isinstance(pad, int) else (pad.get('bottom', 0), pad.get('top', 0))
            d = v.get('max_distance_from_center', 80)
            dist = (d, d) if isinstance(d, int) else (d.get('horizontal', 0), d.get('vertical', 4064))
            sjig = self.ctx.s(v['start_jigsaw_name']) if 'start_jigsaw_name' in v else 0
            pool, depth, height = self.pool(v['start_pool']), v['size'], self.provider(v['start_height'])
            ali = [x for b in v.get('pool_aliases', []) for x in self.binding(b)]
        elif kind == 14:
            known |= {'height'}
            height = self.provider(v['height'])
        elif kind == 9:
            known |= {'is_beached'}
            flags = 1 if v['is_beached'] else 0
        elif kind == 10:
            known |= {'biome_temp', 'large_probability', 'cluster_probability'}
            flags = ['cold', 'warm'].index(v['biome_temp'])
            extra[:2] = f(v['large_probability']), f(v['cluster_probability'])
        elif kind == 11:
            known |= {'mineshaft_type'}
            flags = ['normal', 'mesa'].index(v['mineshaft_type'])
        elif kind == 6:
            known |= {'setups'}
            r = b''
            for q in v['setups']:
                r += struct.pack('<4B3f', self.VERT.index(q['placement']), q['can_be_cold'],
                                 q['overgrown'] | q['vines'] << 1 | q['replace_with_blackstone'] << 2, 0,
                                 q['air_pocket_probability'], q['mossiness'], q['weight'])
                assert len(q) == 8
            extra[:2] = len(v['setups']), self.put(r)
        assert set(v) <= known, (n, set(v) - known)
        around = {8: '#minecraft:required_ocean_monument_surrounding', 11: '#minecraft:mineshaft_blocking'}.get(kind)
        return struct.pack('<I4B2BH', self.ctx.s(n), kind, self.STEPS.index(v['step']), self.ADAPT[v.get('terrain_adaptation')],
                           self.HMAP[v.get('project_start_to_heightmap')], flags, depth, pool) \
            + struct.pack('<5i', *height) + self.biomes(v['biomes']) + (self.biomes(around) if around else bytes(32)) \
            + struct.pack('<4i3I', *dist, *pad, sjig, len(ali), self.put(struct.pack('<%dI' % len(ali), *ali)) if ali else 0) \
            + struct.pack('<8I', *extra) + bytes(36)

    def set(self, n, v, names, snames):
        """SS, 96 bytes"""
        p = v['placement']
        kind = ['random_spread', 'concentric_rings'].index(p['type'].split(':')[-1])
        assert set(p) <= {'type', 'salt', 'separation', 'spacing', 'spread_type', 'frequency', 'frequency_reduction_method',
                          'exclusion_zone', 'locate_offset', 'count', 'distance', 'preferred_biomes', 'spread'}
        red = ['default', 'legacy_type_1', 'legacy_type_2', 'legacy_type_3'].index(p.get('frequency_reduction_method', 'default'))
        ex = p.get('exclusion_zone')
        l = b''.join(struct.pack('<2H', names.index(q['structure']), q['weight']) for q in v['structures'])
        a = (p['distance'], p['spread'], p['count']) if kind else (p['spacing'], p['separation'], 0)
        return struct.pack('<I4B3iifHHI', self.ctx.s(n), kind, p.get('spread_type') == 'triangular', red, len(v['structures']),
                           *a, p['salt'], p.get('frequency', 1.), snames.index(ex['other_set']) if ex else NONE,
                           ex['chunk_count'] if ex else 0, self.put(l)).ljust(40, b'\0') \
            + (self.biomes(p['preferred_biomes']) if kind else bytes(32)) + struct.pack('<3i', *p.get('locate_offset', (0, 0, 0))) + bytes(12)


def compile(ctx):
    t = ctx.export('structure-blocks.json')
    st = States(ctx)
    n = t['states']
    assert n == len(st.v) < DROP and len(t['rotate']) == len(t['mirror']) == len(t['full_block']) == n
    full = t['full_block']
    src = ctx.export('states.json')
    flags, wet, betype = bytearray(n), [0] * n, bytearray(n)
    for s in range(n):
        q = src[s]
        flags[s] = (1 if full[s] else 0) | (4 if q['fluid'] != 'empty' and q['famount'] == 8 and not q['ffall'] else 0)
    for s in t['loot_containers']:
        flags[s] |= 2
    jb = st.b['minecraft:jigsaw']
    names = next(p for p in jb['props'] if p['name'] == 'orientation')['values']
    ori = [p['name'] for p in jb['props']].index('orientation')
    for s in range(jb['first'], jb['first'] + jb['count']):
        flags[s] |= 8 | (0 if names[st.v[s][ori]].split('_')[0] in ('up', 'down') else 16)
    for name, b in st.b.items():
        props = [p['name'] for p in b['props']]
        if 'waterlogged' not in props:
            continue
        w = props.index('waterlogged')
        for s in range(b['first'], b['first'] + b['count']):
            val = {p['name']: p['values'][i] for p, i in zip(b['props'], st.v[s])}
            if val['waterlogged'] == 'false' and not (name.endswith('_slab') and val.get('type') == 'double'):
                v = list(st.v[s])
                v[w] = b['props'][w]['values'].index('true')
                wet[s] = st.at[st.i[name], tuple(v)]
    for name, ids in t['block_entities'].items():
        k = ctx.reg('minecraft:block_entity_type', name) + 1
        assert k < 256
        for s in ids:
            betype[s] = k

    out = bytearray(HDR)

    def put(data, align=4):
        out.extend(b'\0' * (-len(out) % align))
        o = len(out)
        out.extend(data)
        return o

    rot = put(struct.pack('<%dH' % (3 * n), *(v for r in t['rotate'] for v in r)))
    mir = put(struct.pack('<%dH' % (2 * n), *(v for r in t['mirror'] for v in r)))
    wets = put(struct.pack('<%dH' % n, *wet))
    fl, bt = put(flags), put(betype)

    void = st.b['minecraft:structure_void']['default']
    recs = []
    entries = [n for n in ctx.names(PREFIX) if n.endswith('.nbt')]
    entries.sort(key=lambda n: ('minecraft:' + n[len(PREFIX):-4]).encode())
    tab = Tables(ctx, st, put, ['minecraft:' + n[len(PREFIX):-4] for n in entries])
    sizes = []
    shared = {}     # equal block entities and entities are stored once

    def nbt(raw):
        if raw.b not in shared:
            shared[raw.b] = put(struct.pack('<I', len(raw.b) + 3) + b'\x0a\0\0' + raw.b)
        return shared[raw.b]

    for entry in entries:
        name = 'minecraft:' + entry[len(PREFIX):-4]
        b = gzip.decompress(ctx.read(entry))
        r = tag(b, 3 + struct.unpack_from('>H', b, 1)[0], 10)[0].d
        assert r['DataVersion'] == 5141, name       # else Horizon's datafix would run
        size, blocks = r['size'], r['blocks']
        assert max(size) <= 64
        pals = r['palettes'] if 'palettes' in r else [r['palette']]
        npal = len(pals[0])
        assert all(len(p) == npal for p in pals) and npal < 1 << 14
        lists, states = [], []
        for p in pals:
            ids = [st.read(e) for e in p]
            cls = ([], [], [])
            for q in blocks:
                d = q.d
                cls[2 if 'nbt' in d else 0 if full[ids[d['state']]] else 1].append(d)
            for c in cls:
                c.sort(key=lambda d: (d['pos'][1], d['pos'][0], d['pos'][2]))
            order = cls[0] + cls[1] + cls[2]
            lists.append([d['pos'][0] | d['pos'][1] << 6 | d['pos'][2] << 12 | d['state'] << 18 for d in order])
            states += ids
            tail = cls[2]       # the same blocks in the same order for every palette
        with_nbt = [nbt(d['nbt']) for d in tail]
        jigs = bytearray()
        for i, d in enumerate(tail):
            s = states[d['state']]
            if not flags[s] & 8:
                continue
            assert all(states[k * npal + d['state']] == s for k in range(len(pals)))
            j = d['nbt'].d
            final = st.text(j.get('final_state', 'minecraft:air'))
            joint = j.get('joint')
            roll = joint == 'rollable' or (joint != 'aligned' and not flags[s] & 16)
            front, top = (['down', 'up', 'north', 'south', 'west', 'east'].index(q) for q in names[st.v[s][ori]].split('_'))
            jigs += struct.pack('<4B2H3I2iI', *d['pos'], roll | front << 1 | top << 4, s, DROP if final in (None, void) else final,
                                ctx.s(j.get('name', 'minecraft:empty')), tab.pool(j.get('pool', 'minecraft:empty')),
                                ctx.s(j.get('target', 'minecraft:empty')),
                                j.get('placement_priority', 0), j.get('selection_priority', 0), len(tail) - 1 - i)
        ents = bytearray()
        for e in r['entities']:
            e = e.d
            ents += struct.pack('<3d3iI', *e['pos'], *e['blockPos'], nbt(e['nbt']))
        rec = struct.pack('<I3H H IIIIII IIII', ctx.s(name), *size, len(pals), len(blocks), len(tail), npal,
                          put(b''.join(struct.pack('<%dI' % len(l), *l) for l in lists)),
                          put(struct.pack('<%dH' % len(states), *states)),
                          put(struct.pack('<%dI' % len(with_nbt), *with_nbt)),
                          len(ents) // ENT, put(ents, 8), len(jigs) // JIG, put(jigs))
        recs.append(rec.ljust(REC, b'\0'))
        sizes.append(size)
    recs.append(bytes(REC))
    sizes.append([0, 0, 0])
    at = put(b''.join(recs))
    struct.pack_into('<23I', out, 0, MAGIC, len(entries), at, n, rot, mir, wets, fl, bt, *tab.make(sizes))
    return bytes(out)
