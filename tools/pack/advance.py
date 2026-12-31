"""The jar's advancements, compiled for src/advance.s as the row mcasm/advancements of the JSON section. All u32,
offsets count words from the start of the row. src/advance.s has the same names for the numbers (AD_*, CR_*, OP_*).

Strict: a field, trigger or predicate this file does not know raises Unsupported, so a new game version cannot
lose a condition silently. Ids and tags are resolved here. Rules: crates/horizon-client/src/advancements.rs."""
import json
import math
import struct

MAGIC = 0x31564441   # 'ADV1'
AH_WORDS = 16         # the place of the row's length in the header
INF = float('inf')
# Triggers in the order of the numbers TR_* in src/advance.s.
TRIGGERS = '''inventory_changed recipe_unlocked impossible tick location player_killed_entity entity_killed_player
kill_mob_near_sculk_catalyst killed_by_arrow player_hurt_entity entity_hurt_player consume_item used_totem shot_crossbow
using_item filled_bucket enchanted_item item_durability_changed brewed_potion villager_trade
player_interacted_with_entity thrown_item_picked_up_by_entity thrown_item_picked_up_by_player player_sheared_equipment
bred_animals tame_animal summoned_entity cured_zombie_villager fishing_rod_hooked placed_block item_used_on_block
allay_drop_item_on_block enter_block slide_down_block bee_nest_destroyed target_hit lightning_strike channeled_lightning
recipe_crafted crafter_recipe_crafted player_generates_container_loot changed_dimension nether_travel fall_from_height
ride_entity_in_lava levitation fall_after_explosion effects_changed construct_beacon slept_in_bed hero_of_the_village
avoid_vibration started_riding spear_mobs'''.split()
OPS = '''end all any not on this vehicle passenger looking_at type baby dist equip location stepping variant bolt
y dim biome structure smokey state offset item damage_is component has_component ench num span dtag blocked start
to recipe ingredients loot effects victims each items pair'''.split()
OP = {n: i for i, n in enumerate(OPS)}
# Whom OP_ON asks: the numbers AX_* of the arguments in src/advance.s.
WHO = {'player': 0, 'entity': 1, 'other': 2, 'child': 3, 'direct': 4, 'bolt': 1, 'cause': 1, 'source': 1}
SLOT = {'mainhand': 0, 'offhand': 1, 'feet': 2, 'legs': 3, 'chest': 4, 'head': 5, 'body': 6}
DIMS = {'minecraft:overworld': 0, 'minecraft:the_nether': 1, 'minecraft:the_end': 2}
FRAMES = {'task': 0, 'challenge': 1, 'goal': 2}      # AdvancementType's own order, also in the packet
F_DISPLAY, F_HIDDEN, F_TOAST, F_ANNOUNCE, F_FRAME = 1, 2, 4, 8, 4  # the frame starts at bit 4


class Unsupported(Exception):
    pass


def full(s):
    return s if ':' in s else 'minecraft:' + s


def only(d, *keys):
    if not isinstance(d, dict) or set(d) - set(keys):
        raise Unsupported('%r: only %s are known' % (d, ', '.join(keys)))


def f32(v):
    return struct.unpack('<f', struct.pack('<f', v))[0]


def exact(v):
    """The bits of a bound that f32 holds exactly; src/advance.s compares in f64."""
    if f32(v) != v:
        raise Unsupported('bound %r is not exact' % v)
    return struct.unpack('<I', struct.pack('<f', v))[0]


def bounds(v, square=False):
    if isinstance(v, dict):
        only(v, 'min', 'max')
        lo, hi = v.get('min'), v.get('max')
    else:
        lo = hi = v
    if square:
        lo, hi = (None if b is None else float(b) * b for b in (lo, hi))
    return [exact(-INF if lo is None else lo), exact(INF if hi is None else hi)]


class Compiler:
    def __init__(self, x):
        self.x, self.w, self.memo = x, [], {}
        self.tags = {}
        for t in x.core['tags']:
            self.tags[t['reg'], t['name']] = t['ids']
        self.recipes = {r['name']: i for i, r in enumerate(x.core['recipes'])}
        self.states = x.export('states.json')

    def put(self, words):
        """Appends a list of words once and returns its offset."""
        key = tuple(words)
        if key not in self.memo:
            self.memo[key] = len(self.w)
            self.w += key
        return self.memo[key]

    # ---- sets
    def ids(self, reg, v):
        reg, out = full(reg), set()
        for s in [v] if isinstance(v, str) else v:
            if s.startswith('#'):
                out |= set(self.tags[reg, full(s[1:])])
            elif reg == 'minecraft:recipe':
                out.add(self.recipes[full(s)])
            elif reg == 'minecraft:loot_table':
                out.add(self.x.loot_at[full(s)])
            else:
                out.add(self.x.reg(reg, full(s)))
        return sorted(out)

    def idset(self, reg, v):
        ids = self.ids(reg, v)
        return self.put([len(ids)] + ids)

    def stateset(self, blocks, state):
        """The states of a block predicate as ranges {first, last}, ascending."""
        core, hit = self.x.core['blocks'], []
        for i in range(len(core)) if blocks is None else self.ids('block', blocks):
            b = core[i]
            names = [p['name'] for p in b['props']]
            if any(k not in names for k in state or {}):
                continue
            for s in self.states[b['first']:b['first'] + b['count']]:
                have = {p['name']: p['values'][v] for p, v in zip(b['props'], s['v'])}
                for k, want in (state or {}).items():
                    if not isinstance(want, str):
                        raise Unsupported('state %r' % want)
                    if have[k] != want:
                        break
                else:
                    hit.append(s['id'])
        out = []
        for s in sorted(hit):
            if out and out[-1][1] == s - 1:
                out[-1][1] = s
            else:
                out.append([s, s])
        return self.put([len(out)] + [v for r in out for v in r])

    # ---- nodes: {op | words << 16, ...}
    def node(self, op, *words):
        return [OP[op] | (len(words) + 1) << 16] + list(words)

    def group(self, op, parts, *head):
        body = [w for p in parts for w in p]
        return self.node(op, *head, *body)

    # ---- items
    def item(self, p):
        only(p, 'items', 'components', 'predicates')
        out = []
        if 'items' in p:
            out += self.node('item', self.idset('item', p['items']))
        for k, v in p.get('components', {}).items():
            if full(k) == 'minecraft:damage':
                out += self.node('damage_is', v)
            else:
                out += self.node('component', self.x.s(full(k)), *self.component(v))
        for k, v in p.get('predicates', {}).items():
            if full(k) == 'minecraft:enchantments':
                for e in v:
                    only(e, 'enchantments', 'levels')
                    out += self.node('ench', self.idset('enchantment', e['enchantments']), *bounds(e.get('levels', {})))
            elif full(k) == 'minecraft:jukebox_playable':
                only(v)
                discs = ['minecraft:music_disc_' + n.rsplit('/', 1)[1][:-5]     # the items that have it by default
                         for n in self.x.names('data/minecraft/jukebox_song/') if n.endswith('.json')]
                out += self.node('has_component', self.x.s(full(k)), self.idset('item', discs))
            else:
                raise Unsupported(k)
        return out

    def component(self, v):
        """An exact component: {type, bytes, offset} of its NBT payload, padded to words."""
        t, raw = nbt_payload(v)
        raw += b'\0' * (-len(raw) % 4)
        return [t, len(nbt_payload(v)[1]), self.put(struct.unpack('<%dI' % (len(raw) // 4), raw))]

    # ---- places
    def location(self, p):
        only(p, 'position', 'dimension', 'biomes', 'structures', 'smokey', 'block')
        out = []
        if 'position' in p:
            only(p['position'], 'y')
            out += self.node('y', *bounds(p['position']['y']))
        if 'dimension' in p:
            out += self.node('dim', DIMS[p['dimension']])
        if 'biomes' in p:
            out += self.node('biome', self.idset('worldgen/biome', p['biomes']))
        if 'structures' in p:
            out += self.node('structure', self.idset('worldgen/structure', p['structures']))
        if 'smokey' in p:
            out += self.node('smokey', int(p['smokey']))
        if 'block' in p:
            only(p['block'], 'blocks', 'state')
            out += self.node('state', self.stateset(p['block'].get('blocks'), p['block'].get('state')))
        return out

    def distance(self, p):
        """{which, low, high}: 1 y, 4 horizontal squared, 5 absolute squared."""
        only(p, 'y', 'horizontal', 'absolute')
        out = []
        for k, which in (('y', 1), ('horizontal', 4), ('absolute', 5)):
            if k in p:
                out.append((which, *bounds(p[k], which > 3)))
        return out

    # ---- entities
    def entity(self, p):
        out = []
        for k, v in p.items():
            k = full(k)
            if k == 'minecraft:entity_type':
                out += self.node('type', self.idset('entity_type', v))
            elif k == 'minecraft:location':
                out += self.group('location', [self.location(v)])
            elif k == 'minecraft:stepping_on':
                out += self.group('stepping', [self.location(v)])
            elif k == 'minecraft:distance':
                for d in self.distance(v):
                    out += self.node('dist', *d)
            elif k == 'minecraft:flags':
                only(v, 'is_baby')
                out += self.node('baby', int(v['is_baby']))
            elif k == 'minecraft:equipment':
                for s, it in v.items():
                    out += self.group('equip', [self.item(it)], SLOT[s])
            elif k == 'minecraft:vehicle':
                out += self.group('vehicle', [self.entity(v)])
            elif k == 'minecraft:passenger':
                out += self.group('passenger', [self.entity(v)])
            elif k == 'minecraft:type_specific/player':
                only(v, 'looking_at')
                out += self.group('looking_at', [self.entity(v['looking_at'])])
            elif k == 'minecraft:type_specific/lightning':
                only(v, 'blocks_set_on_fire')
                out += self.node('bolt', *bounds(v['blocks_set_on_fire']))
            elif k == 'minecraft:components':
                for c, want in v.items():
                    c = full(c)
                    if not c.endswith('/variant'):
                        raise Unsupported(c)
                    kind = c[len('minecraft:'):-len('/variant')]
                    out += self.node('variant', self.x.ent('minecraft:' + kind),
                                     self.x.reg('minecraft:%s_variant' % kind, full(want)), self.x.s(full(want)))
            else:
                raise Unsupported(k)
        return out

    def condition(self, c):
        """A loot condition, or a list of them."""
        if isinstance(c, list):
            return [w for one in c for w in self.condition(one)]
        t = full(c['type'])
        if t == 'minecraft:entity_properties':
            only(c, 'type', 'entity', 'predicate')
            if c['entity'] != 'this':
                raise Unsupported(c['entity'])
            return self.group('this', [self.entity(c['predicate'])])
        if t == 'minecraft:inverted':
            only(c, 'type', 'term')
            return self.group('not', [self.condition(c['term'])])
        if t in ('minecraft:all_of', 'minecraft:any_of'):
            only(c, 'type', 'terms')
            # A term of several nodes stays one: each is a condition of one node.
            return self.group(t[len('minecraft:'):][:3], [self.condition(one) for one in c['terms']])
        if t == 'minecraft:location_check':
            only(c, 'type', 'predicate', 'offsetX', 'offsetY', 'offsetZ')
            off = [c.get('offset' + a, 0) & 0xffffffff for a in 'XYZ']
            return self.group('offset', [self.location(c['predicate'])], *off)
        if t == 'minecraft:match_block':
            only(c, 'type', 'blocks', 'state')
            return self.node('state', self.stateset(c.get('blocks'), c.get('state')))
        if t == 'minecraft:match_tool':
            only(c, 'type', 'predicate')
            return self.group('all', [self.item(c['predicate'])])
        raise Unsupported(t)

    def on(self, who, body):
        return self.group('on', [body], WHO[who])

    def source(self, p):
        """A damage source: tags of its type and the entity that did it."""
        only(p, 'tags', 'direct_entity')
        out = []
        for t in p.get('tags', []):
            only(t, 'id', 'expected')
            out += self.node('dtag', self.idset('damage_type', t['id']), int(t.get('expected', True)))
        if 'direct_entity' in p:
            out += self.on('direct', self.entity(p['direct_entity']))
        return out

    def criterion(self, trigger, c):
        """The program of one criterion: nodes that all have to hold."""
        c, out = dict(c), []
        take = lambda k: c.pop(k, None)     # noqa: E731
        if trigger == 'recipe_unlocked':
            return [self.recipes[full(take('recipes'))]], c
        if (v := take('player')) is not None:
            out += self.on('player', self.condition(v))
        if trigger == 'bred_animals':
            if (v := take('child')) is not None:
                out += self.on('child', self.condition(v))
            a, b = take('parent'), take('partner')
            if a is not None or b is not None:   # in either order
                pa, pb = self.condition(a or []), self.condition(b or [])
                out += self.group('pair', [self.group('all', [pa]), self.group('all', [pb])])
        for k in ('entity', 'projectile', 'lightning', 'cause', 'source'):
            if (v := take(k)) is not None:
                out += self.on('entity', self.condition(v))
        if (v := take('bystander')) is not None:
            out += self.group('each', [self.condition(v)])
        for k in ('item', 'fired_from_weapon'):
            if (v := take(k)) is not None:
                out += self.item(v)
        if (v := take('location')) is not None:
            out += self.condition(v)
        if (v := take('killing_blow')) is not None:
            out += self.source(v)
        if (v := take('damage')) is not None:
            only(v, 'type', 'dealt', 'blocked')
            if 'dealt' in v:
                out += self.node('num', *bounds(v['dealt']))
            if 'blocked' in v:
                out += self.node('blocked', int(v['blocked']))
            out += self.source(v.get('type', {}))
        if (v := take('start_position')) is not None:
            out += self.group('start', [self.location(v)])
        if (v := take('distance')) is not None:
            for d in self.distance(v):
                out += self.node('span', *d)
        for k in ('level', 'signal_strength', 'num_bees_inside', 'unique_entity_types'):
            if (v := take(k)) is not None:
                out += self.node('num', *bounds(v))
        if (v := take('count')) is not None:
            out += self.node('num', *bounds({'min': v}))
        if (v := take('to')) is not None:
            out += self.node('to', DIMS[v])
        if (v := take('blocks')) is not None:
            out += self.node('state', self.stateset(v, take('state')))
        if (v := take('loot_tables')) is not None:
            out += self.node('loot', self.idset('loot_table', v))
        if (v := take('recipes')) is not None:
            out += self.node('recipe', self.idset('recipe', v))
        if (v := take('ingredients')) is not None:
            out += self.group('ingredients', [self.group('all', [self.item(i)]) for i in v])
        if (v := take('victims')) is not None:
            out += self.group('victims', [self.group('all', [self.condition(i)]) for i in v],
                              int(trigger == 'channeled_lightning'))    # 1: a victim may answer twice
        if (v := take('effects')) is not None:
            mask = 0
            for e, how in v.items():
                only(how)
                mask |= 1 << self.x.reg('minecraft:mob_effect', full(e))
            out += self.node('effects', mask & 0xffffffff, mask >> 32)
        if (v := take('items')) is not None:
            for i in v:
                only(i, 'items')
            out += self.group('items', [self.node('item', self.idset('item', i['items'])) for i in v], len(v))
        if (v := take('slots')) is not None:
            only(v, 'occupied')
            out += self.node('num', *bounds(v['occupied']))
        return out, c


def nbt_payload(v):
    """JSON -> (NBT type, payload), as crates/horizon-core/src/json_nbt.rs reads a component."""
    s = lambda t: struct.pack('>H', len(t.encode())) + t.encode()    # noqa: E731
    if isinstance(v, bool):
        return 1, struct.pack('>b', v)
    if isinstance(v, int):
        return 3, struct.pack('>i', v)
    if isinstance(v, str):
        return 8, s(v)
    if isinstance(v, list):
        kinds = {nbt_payload(i)[0] for i in v}
        if len(kinds) != 1:
            raise Unsupported('list %r' % v)
        return 9, struct.pack('>bi', kinds.pop(), len(v)) + b''.join(nbt_payload(i)[1] for i in v)
    if isinstance(v, dict):
        out = b''
        for k in sorted(v, key=lambda t: t.encode()):
            t, p = nbt_payload(v[k])
            out += bytes([t]) + s(k) + p
        return 10, out + b'\0'
    raise Unsupported(repr(v))


# ---------------------------------------------------------------- the tree
def children(parents):
    """AdvancementTree.addAll: a parent listed after its child puts it in a pass later."""
    kids, done, left = [[] for _ in parents], set(), list(range(len(parents)))
    while left:
        later = []
        for i in left:
            p = parents[i]
            if p is not None and p not in done:
                later.append(i)
                continue
            if p is not None:
                kids[p].append(i)
            done.add(i)
        assert len(later) < len(left), 'advancements without a root'
        left = later
    return kids


class Place:
    def __init__(self, adv, parent, previous, index, x):
        self.adv, self.parent, self.previous, self.index, self.x = adv, parent, previous, index, x
        self.kids, self.ancestor, self.thread = [], self, None
        self.y, self.mod, self.change, self.shift = -1.0, 0.0, 0.0, 0.0


def layout(root, kids, shown):
    """TreeNodePosition: every step in f32."""
    nodes = []

    def build(adv, parent, previous, index, x):
        me = Place(adv, parent, previous, index, x)
        nodes.append(me)
        prev = None
        for c in kids[adv]:
            prev = add(me, c, prev)
        return me

    def add(me, adv, prev):
        if shown[adv]:
            c = build(adv, me, prev, len(me.kids) + 1, me.x + 1)
            me.kids.append(c)
            return c
        for g in kids[adv]:
            prev = add(me, g, prev)
        return prev

    left = lambda v: v.thread or (v.kids[0] if v.kids else None)      # noqa: E731
    right = lambda v: v.thread or (v.kids[-1] if v.kids else None)    # noqa: E731

    def apportion(v, default):
        if v.previous is None:
            return default
        vir, vor, vil, vol = v, v, v.previous, v.parent.kids[0]
        sir = sor = v.mod
        sil, sol = vil.mod, vol.mod
        while right(vil) and left(vir):
            vil, vir = right(vil), left(vir)
            vol, vor = left(vol) or vol, right(vor) or vor
            vor.ancestor = v
            shift = f32(f32(f32(vil.y + sil) - f32(vir.y + sir)) + 1.0)
            if shift > 0.0:
                a = vil.ancestor if vil.ancestor in v.parent.kids else default
                n = v.index - a.index
                if n:
                    part = f32(shift / n)
                    v.change, a.change = f32(v.change - part), f32(a.change + part)
                v.shift, v.y, v.mod = f32(v.shift + shift), f32(v.y + shift), f32(v.mod + shift)
                sir, sor = f32(sir + shift), f32(sor + shift)
            sil, sir = f32(sil + vil.mod), f32(sir + vir.mod)
            sol, sor = f32(sol + vol.mod), f32(sor + vor.mod)
        if right(vil) and not right(vor):
            vor.thread, vor.mod = right(vil), f32(vor.mod + f32(sil - sor))
        else:
            if left(vir) and not left(vol):
                vol.thread, vol.mod = left(vir), f32(vol.mod + f32(sir - sol))
            default = v
        return default

    def first(v):
        if not v.kids:
            v.y = f32(v.previous.y + 1.0) if v.previous else 0.0
            return
        default = None
        for c in v.kids:
            first(c)
            default = apportion(c, default or c)
        shift = change = 0.0
        for c in reversed(v.kids):
            c.y, c.mod = f32(c.y + shift), f32(c.mod + shift)
            change = f32(change + c.change)
            shift = f32(shift + f32(c.shift + change))
        mid = f32(f32(v.kids[0].y + v.kids[-1].y) / 2.0)
        if v.previous:
            v.y = f32(v.previous.y + 1.0)
            v.mod = f32(v.y - mid)
        else:
            v.y = mid

    def second(v, total, depth, low):
        v.y, v.x = f32(v.y + total), depth
        low = min(low, v.y)
        for c in v.kids:
            low = second(c, f32(total + v.mod), depth + 1, low)
        return low

    top = build(root, None, None, 1, 0)
    first(top)
    low = second(top, 0.0, 0, top.y)
    if low < 0.0:
        for n in nodes:
            n.y = f32(n.y - low)
    return {n.adv: (n.x, n.y) for n in nodes}


# ---------------------------------------------------------------- the row
HEADER = 20
AD_SIZE, CR_SIZE = 16, 4     # words


def compile(x):     # noqa: A001, the name the pack builder looks for
    prefix = 'data/minecraft/advancement/'
    source = sorted((('minecraft:' + n[len(prefix):-5], json.loads(x.read(n))) for n in x.names(prefix)
                     if n.endswith('.json')), key=lambda r: r[0].encode())
    at = {n: i for i, (n, _) in enumerate(source)}
    c = Compiler(x)
    kids = children([at[full(a['parent'])] if 'parent' in a else None for _, a in source])
    shown = ['display' in a for _, a in source]
    places = {}
    for i, (_, a) in enumerate(source):
        if 'parent' not in a and shown[i]:
            places.update(layout(i, kids, shown))
    ncrit = sum(len(a['criteria']) for _, a in source)
    adv_at, crit_at = HEADER, HEADER + AD_SIZE * len(source)
    c.w = [0] * (crit_at + CR_SIZE * ncrit)
    triggers, by_item, by_recipe, nc = [[] for _ in TRIGGERS], {}, {}, 0
    for i, (name, a) in enumerate(source):
        only(a, 'parent', 'criteria', 'requirements', 'rewards', 'display', 'sends_telemetry_event')
        names = sorted(a['criteria'], key=lambda s: s.encode())
        num = {n: nc + k for k, n in enumerate(names)}
        for n in names:
            one = a['criteria'][n]
            only(one, 'trigger', 'conditions')
            trigger = full(one['trigger'])[len('minecraft:'):]
            if trigger not in TRIGGERS:
                raise Unsupported(trigger)
            t = TRIGGERS.index(trigger)
            code, rest = c.criterion(trigger, one.get('conditions', {}))
            if rest:
                raise Unsupported('%s %s: %r' % (name, n, rest))
            if trigger == 'recipe_unlocked':
                arg = code[0]
                by_recipe.setdefault(arg, []).append(nc)
            else:
                arg = c.put(code + [0]) if code else 0
            extra = 0
            if trigger == 'inventory_changed':
                items = one.get('conditions', {}).get('items')
                for item in c.ids('item', items[0]['items']) if items else [-1]:
                    by_item.setdefault(item, []).append(nc)
            if trigger == 'location':   # 1: asks for nothing but the biome or the dimension
                ops = set()
                walk(code, ops)
                extra = int(ops <= {OP[o] for o in ('on', 'this', 'location', 'biome', 'dim')})
            triggers[t].append(nc)
            c.w[crit_at + CR_SIZE * nc:crit_at + CR_SIZE * (nc + 1)] = [x.s(n), i, t | extra << 8, arg]
            nc += 1
        groups = a.get('requirements') or [[n] for n in names]
        assert {n for g in groups for n in g} == set(names), name
        req = c.put([len(groups)] + [w for g in groups for w in [len(g)] + [num[n] for n in g]])
        r = a.get('rewards', {})
        only(r, 'experience', 'recipes')      # no loot and no function in the game's own
        rec = [0] * AD_SIZE
        recipes = [c.recipes[full(n)] for n in r.get('recipes', [])]
        rec[0:7] = [x.s(name), at[full(a['parent'])] + 1 if 'parent' in a else 0, num[names[0]], len(names), req,
                    r.get('experience', 0), c.put([len(recipes)] + recipes) if recipes else 0]
        if shown[i]:
            d = a['display']
            only(d, 'icon', 'title', 'description', 'frame', 'background', 'show_toast', 'announce_to_chat', 'hidden')
            assert ('background' in d) == ('parent' not in a), name
            only(d['icon'], 'id', 'components', 'count')
            assert d['icon'].get('count', 1) == 1
            for k in ('title', 'description'):
                only(d[k], 'translate')
            comps = d['icon'].get('components')
            rec[7] = (F_DISPLAY | F_HIDDEN * d.get('hidden', False) | F_TOAST * d.get('show_toast', True)
                      | F_ANNOUNCE * d.get('announce_to_chat', True) | FRAMES[d.get('frame', 'task')] << F_FRAME)
            rec[8] = x.item(full(d['icon']['id']))
            rec[9] = c.put(c.component(comps)) if comps else 0      # {10, bytes, offset} of the compound's payload
            rec[10], rec[11] = x.s(d['title']['translate']), x.s(d['description']['translate'])
            rec[12] = x.s(full(d['background'])) if 'background' in d else 0
            rec[13], rec[14] = places[i][0], struct.unpack('<I', struct.pack('<f', places[i][1]))[0]
        rec[15] = c.put([len(kids[i])] + kids[i])
        c.w[adv_at + AD_SIZE * i:adv_at + AD_SIZE * (i + 1)] = rec
    assert nc == ncrit

    def index(lists):
        """{starts[n + 1], members}: list k is members[starts[k]..starts[k + 1]]."""
        starts, members = [0], []
        for one in lists:
            members += one
            starts.append(len(members))
        a = len(c.w)
        c.w += starts
        b = len(c.w)
        c.w += members
        return [a, b]

    head = [MAGIC, len(source), adv_at, ncrit, crit_at, len(TRIGGERS)]
    head += index(triggers)
    nitems, nrec = len(x.regs['minecraft:item']), len(x.core['recipes'])
    head += [nitems] + index([by_item.get(i, []) for i in range(nitems)] + [by_item.get(-1, [])])   # the last: any item
    head += [nrec] + index([by_recipe.get(i, []) for i in range(nrec)])
    roots = [i for i, (_, a) in enumerate(source) if 'parent' not in a]
    quiet = [i for i, r in enumerate(x.core['recipes'])
             if not json.loads(x.read('data/minecraft/recipe/%s.json' % r['name'].split(':')[1])).get('show_notification', True)]
    head += [len(roots), c.put(roots), 0, c.put([len(quiet)] + quiet), c.stateset('#minecraft:campfires', {'lit': 'true'}),
             c.stateset('minecraft:powder_snow', {})]
    head[AH_WORDS] = len(c.w)
    assert len(head) <= HEADER
    c.w[:len(head)] = head
    return struct.pack('<%dI' % len(c.w), *c.w)


NESTED = {'all': 0, 'any': 0, 'not': 0, 'on': 1, 'this': 0, 'vehicle': 0, 'passenger': 0, 'looking_at': 0, 'equip': 1,
          'location': 0, 'stepping': 0, 'start': 0, 'offset': 3, 'ingredients': 0, 'victims': 1, 'each': 0, 'items': 1, 'pair': 0}


def walk(code, ops):
    """Every op of a program."""
    p = 0
    while p < len(code):
        op, size = code[p] & 0xffff, code[p] >> 16
        ops.add(op)
        if OPS[op] in NESTED:
            walk(code[p + 1 + NESTED[OPS[op]]:p + size], ops)
        p += size
