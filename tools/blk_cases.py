#!/usr/bin/env python3
"""Block behaviour cases for the tests of blockplace, blocktick, fluidtick and redstone (docs/oracle/blocks.md).

  blk_cases.py gen [use]      writes build/fixtures2/blocks/<family>.jsonl
  blk_cases.py pack [family]  joins them with Horizon's answers (<family>.txt) into <family>.bin for the tests
  blk_cases.py hand           writes hand.bin: cases from Horizon's unit tests and from the block_transformer data

The cases come from the generators of Horizon's own parity harnesses, with fixed seeds, plus fluid scenes made
here. The answers come from Horizon's `world_probe` example, never from the code under test. Only state ids leave
this script, and only into build/.
"""
import json, os, random, re, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'build/bench/horizon/horizon-macos-arm64/.local/horizon-client/26.4.1')
OUT = os.path.join(ROOT, 'build/fixtures2/blocks')


def harness():
    sys.dont_write_bytecode = True  # leaves no __pycache__ in the reference checkout
    sys.path.insert(0, os.path.join(ROOT, 'reference/horizon/tools'))
    import block_update_harness, test_block_update_parity, test_level_place_parity
    import test_level_shape_parity, test_random_tick_parity, test_redstone_parity
    return (block_update_harness, test_level_place_parity, test_block_update_parity, test_random_tick_parity,
            test_redstone_parity, test_level_shape_parity)


def even_pool(facts, seed, rounds):
    """Every block equally often, with a random state each time; then every state once."""
    rng = random.Random(seed)
    pool = [rng.choice(facts.by_block[n]) for _ in range(rounds) for n in facts.names]
    return pool + list(range(len(facts.states)))


# What stands in the way of a fluid: full blocks, partial shapes, waterloggable, washed away, special reactions.
OBSTACLES = ['stone', 'stone', 'stone', 'oak_slab', 'oak_stairs', 'oak_fence', 'glass_pane', 'cobblestone_wall', 'torch',
             'short_grass', 'redstone_wire', 'rail', 'oak_door', 'oak_trapdoor', 'ladder', 'oak_sign', 'sugar_cane',
             'kelp', 'seagrass', 'snow', 'white_carpet', 'soul_soil', 'blue_ice', 'magma_block', 'oak_leaves',
             'copper_grate', 'scaffolding', 'candle', 'campfire', 'sea_pickle', 'cauldron', 'chest', 'barrier',
             'oak_fence_gate', 'lever', 'cobweb', 'white_concrete_powder', 'sand', 'sponge', 'mangrove_roots']


def fluid_scene(facts, rng, lava):
    stone = facts.defaults['minecraft:stone']
    names = ['minecraft:' + n for n in OBSTACLES if 'minecraft:' + n in facts.by_block]
    cells, r = {}, 6
    # A floor with holes over a second floor, and scattered obstacles on it.
    hole, clutter = rng.choice([0.0, 0.06, 0.15]), rng.choice([0.0, 0.15, 0.35])
    for x in range(-r, r + 1):
        for z in range(-r, r + 1):
            cells[x, -3, z] = stone
            if rng.random() >= hole:
                cells[x, -1, z] = stone
            if rng.random() < clutter:
                cells[x, 0, z] = rng.choice(facts.by_block[rng.choice(names)])
            if abs(x) == r or abs(z) == r:
                cells[x, 0, z] = cells[x, 1, z] = cells[x, -2, z] = stone
    kinds = ['minecraft:lava' if lava else 'minecraft:water']
    if rng.random() < 0.35:
        kinds.append('minecraft:water' if lava else 'minecraft:lava')
    ops, placed = [], []
    for kind in kinds + kinds[:1] * rng.randrange(2):
        at = [rng.randrange(-3, 4), rng.choice([0, 0, 1, 2]), rng.randrange(-3, 4)]
        cells.pop(tuple(at), None)
        placed.append(at)
        ops.append({'op': 'set', 'pos': at, 'state': facts.defaults[kind], 'flags': 3})
    if lava or len(kinds) > 1:
        for _ in range(8):
            ops += [{'op': 'ticks', 'n': 9, 'snap': False}, {'op': 'ticks', 'n': 1, 'snap': True}]
    else:
        ops.append({'op': 'ticks', 'n': 30, 'snap': True})
    ops.append({'op': 'set', 'pos': placed[0], 'state': facts.defaults['minecraft:air'], 'flags': 3})
    ops += [{'op': 'ticks', 'n': 19, 'snap': False}, {'op': 'ticks', 'n': 1, 'snap': True}] * (6 if lava else 2)
    return {'seed': rng.randrange(1 << 40), 'time': rng.randrange(100000), 'light': [15, 0], 'mode': 'run',
            'pos': [0, -1, 0], 'cells': [[*p, s] for p, s in cells.items()], 'ops': ops}


def fluid_cases(h, facts, seed):
    """Every fluid and waterlogged state ticks once in random surroundings, then whole scenes."""
    rng = random.Random(seed)
    fluids = facts.by_block['minecraft:water'] + facts.by_block['minecraft:lava']
    logged = [i for i, s in enumerate(facts.states) if s[4].get('properties', {}).get('waterlogged') == 'true']
    for n in range(12000):
        state = rng.choice(fluids) if n % 4 else rng.choice(logged)
        yield {**h.environment(rng), 'mode': 'ftick', 'pos': [0, 0, 0], 'cells': facts.cells(rng, state)}
    for n in range(1500):
        yield fluid_scene(facts, rng, n % 3 == 2)


# Blocks bone meal works on, by the class that says so (level/bonemeal.rs kind_of)
BONEMEAL = """MangrovePropagule Sapling Mushroom NetherFungus Azalea Grass Nylium Netherrack BonemealableFeaturePlacer
 RootedDirt MangroveLeaves Crop Stem PitcherCrop BambooSapling BambooStalk Cocoa SweetBerryBush TallGrass TallFlower Bush
 FireflyBush FlowerBed CaveVines GrowingPlantHead CaveVinesPlant GrowingPlantBody Seagrass SeaPickle BigDripleaf
 BigDripleafStem SmallDripleaf GlowLichen HangingMoss MossyCarpet ShortDryGrass TallDryGrass ShelfMushroom""".split()
# Blocks a click does something to (level/interact.rs)
USED = """Door TrapDoor FenceGate Button Lever Repeater Comparator Note RedstoneWire DaylightDetector Cake CandleCake
 Composter CaveVines CaveVinesPlant SweetBerryBush FlowerPot DragonEgg AbstractBed RespawnAnchor Light ChiseledBookShelf
 Bell AbstractFurnace Chest Sign Lectern DecoratedPot MovingPiston Jukebox Command Structure Jigsaw Candle
 CopperGolemStatue""".split()
HELD = """bone_meal glowstone flint_and_steel fire_charge honeycomb iron_axe wooden_axe stick dirt candle red_candle
 oak_sapling dandelion poppy cactus bamboo crimson_fungus azalea torchflower fern zombie_head player_head dragon_head
 skeleton_skull stone water_bucket mangrove_propagule closed_eyeblossom""".split()


def hand_cases(h, facts, seed, counts=(14000, 1000, 16000, 2500, 6000, 2500)):
    """Blocks used by hand, struck, fertilised, bucketed and set on fire, in random surroundings."""
    rng = random.Random(seed)
    chains = {b['name']: [c.split('.')[-1] for c in b['class']]
              for b in json.load(open(os.path.join(RES, 'block-behaviours.json')))['blocks']}

    def of(classes):
        want = {c + 'Block' for c in classes}
        return [n for n in facts.names if want & set(chains.get(n, ()))]
    bone, used = of(BONEMEAL), of(USED)
    fluids = [n for n in facts.names if n in ('minecraft:water', 'minecraft:lava', 'minecraft:bubble_column',
                                              'minecraft:powder_snow')]
    logged = [i for i, s in enumerate(facts.states) if 'waterlogged' in s[4].get('properties', {})]
    st = lambda n: facts.defaults['minecraft:' + n]
    any_of = lambda names: rng.choice(facts.by_block[rng.choice(names)])

    def base(state, mode):
        case = {**h.environment(rng), 'mode': mode}
        roll = rng.random()
        name = facts.states[state][0]
        if roll < 0.4:
            cells = facts.cells(rng, state)
        else:                                   # open ground, little in the way
            cells = facts.cells(rng, state, 0.04, 0.12)
            for x in range(-2, 3):
                for z in range(-2, 3):
                    h.put(cells, (x, -1, z), st(rng.choice(['stone', 'stone', 'dirt', 'grass_block'])))
        if roll > 0.6 and mode in ('bonemeal', 'use'):  # a column of the plant and what belongs to it
            kin = [n for n in facts.names if n.startswith(name.removesuffix('_plant').removesuffix('_stem'))]
            for d in (1, -1):
                for y in range(1, rng.choice([1, 2, 3, 9, 17]) + 1):
                    h.put(cells, (0, d * y, 0), any_of([name] * 3 + kin))
        cells = [c for c in cells if c[:3] == [0, 0, 0] or c[3] != st('air')]
        case['cells'], case['pos'] = cells, [0, 0, 0]
        return case

    def flood(case, share):                     # still water instead of air
        there = {tuple(c[:3]) for c in case['cells']}
        for x in range(-3, 4):
            for y in range(-2, 4):
                for z in range(-3, 4):
                    if (x, y, z) not in there and rng.random() < share:
                        case['cells'].append([x, y, z, st('water')])

    def finish(case):
        y = rng.choice([0] * 12 + [64, 200, 319, 318, 317, -64, -63])
        case['pos'][1] += y
        for c in case['cells']:
            c[1] += y
        case['cells'] = [c for c in case['cells'] if -64 <= c[1] < 320]
        case['face'] = rng.choice([1, 1, rng.randrange(6)])
        case['hit'] = [case['pos'][i] + rng.random() for i in range(3)]
        n = [(1, 0), (1, 1), (2, 0), (2, 1), (0, 0), (0, 1)][case['face']]
        case['hit'][n[0]] = case['pos'][n[0]] + float(n[1])
        return case

    even = lambda names, n: [rng.choice(facts.by_block[names[i % len(names)]]) for i in range(n)]
    for state in even(used, counts[0] * 5 // 6) + even(facts.names, counts[0] // 6):
        case = base(state, 'use')
        item = None if rng.random() < 0.6 else 'minecraft:' + rng.choice(HELD)
        case.update(item=item, yaw=rng.uniform(-400, 400), may_build=rng.random() < 0.85, can_eat=rng.random() < 0.7,
                    master=rng.random() < 0.3, respawn=rng.random() < 0.3)
        yield finish(case)
    for state in even(['minecraft:' + n for n in ('dragon_egg', 'note_block', 'redstone_ore', 'deepslate_redstone_ore')],
                      counts[1] * 3 // 4) + even(facts.names, counts[1] // 4):
        yield finish(base(state, 'attack'))
    for state in even(bone, counts[2] * 7 // 8) + even(facts.names, counts[2] // 8):
        case = base(state, 'bonemeal')
        name = facts.states[state][0][10:]
        if name in ('seagrass', 'sea_pickle', 'kelp', 'kelp_plant', 'small_dripleaf', 'big_dripleaf_stem', 'big_dripleaf',
                    'glow_lichen') and rng.random() < 0.7 or rng.random() < 0.05:
            flood(case, rng.choice([0.5, 0.95]))
        if name == 'sea_pickle':
            for c in case['cells']:
                if c[1] < 0 and rng.random() < 0.7:
                    c[3] = any_of(['minecraft:tube_coral_block', 'minecraft:brain_coral_block'])
        if name == 'netherrack':
            for c in case['cells'][1:]:
                if max(map(abs, c[:3])) == 1 and rng.random() < 0.15:
                    c[3] = any_of(['minecraft:crimson_nylium', 'minecraft:warped_nylium'])
        if name == 'grass_block' and rng.random() < 0.8:
            case['cells'] = [[x, y + (x > 3), z, st('grass_block')] for x in range(-6, 7) for z in range(-6, 7)
                             for y in (0,) if (x, z) != (0, 0)]
            case['cells'] += [[x, 1, z, any_of(['minecraft:short_grass', 'minecraft:fern', 'minecraft:stone', 'minecraft:torch'])]
                              for x in range(-6, 4) for z in range(-6, 7) if rng.random() < 0.4]
            case['cells'].append([0, 0, 0, state])
        yield finish(case)
    for i in range(counts[3]):
        state = any_of(fluids) if i % 3 == 0 else rng.choice(logged) if i % 3 == 1 else any_of(facts.names)
        yield finish({**base(state, 'pickup'), 'creative': rng.random() < 0.5})
    for i in range(counts[4]):
        state = rng.choice(logged) if i % 3 == 0 else any_of(facts.names)
        case = base(state, 'empty')
        case.update(content=rng.choice([1, 1, 1, 2, 2, 3, 4]), sneak=rng.random() < 0.3, creative=rng.random() < 0.5,
                    hit_result=rng.random() < 0.75)
        yield finish(case)
    for i in range(counts[5]):
        if i % 5:
            yield finish({**base(st('air') if i % 5 > 1 else any_of(facts.names), 'fire'), 'forward': rng.randrange(2, 6)})
            continue
        # an obsidian frame, now and then with a flaw
        w, t, ax = rng.randrange(1, 6), rng.randrange(2, 6), rng.randrange(2)
        cells = {}
        for a in range(-1, w + 1):
            for y in range(-1, t + 1):
                if (a in (-1, w) or y in (-1, t)) and rng.random() > 0.01:
                    cells[(a, y)] = st('obsidian')
        a0 = rng.randrange(w)
        case = {**h.environment(rng), 'mode': 'fire', 'pos': [0, 0, 0], 'forward': rng.randrange(2, 6),
                'cells': [[a - a0 if ax else 0, y, 0 if ax else a - a0, s] for (a, y), s in cells.items()]}
        yield finish(case)


def gen(only=None):
    from pathlib import Path
    h, place, update, ticks, redstone, shape = harness()
    res = Path(RES)
    facts = h.Facts(res)
    os.makedirs(OUT, exist_ok=True)

    def write(name, cases):
        n = 0
        with open(os.path.join(OUT, name + '.jsonl.tmp'), 'w') as f:
            for c in cases:
                f.write(json.dumps(c, separators=(',', ':')) + '\n')
                n += 1
        os.replace(os.path.join(OUT, name + '.jsonl.tmp'), os.path.join(OUT, name + '.jsonl'))
        print(name, n, 'cases')

    if only in (None, 'use'):
        write('use', hand_cases(h, facts, 17))
    if only:
        return
    write('place', [*place.directional_cases(res), *place.build_limit_cases(res), *place.generate(res, 30000, 11)])
    h.state_pool = lambda f, only: even_pool(f, 12, 8)
    write('update', update.cases(facts, 48000, 12, None))
    h.state_pool = lambda f, only: even_pool(f, 13, 8)
    write('random', ticks.cases(facts, 48000, 13, None))
    write('redstone', redstone.cases(facts, 3000, 14, None))
    write('fluid', fluid_cases(h, facts, 15))
    write('survive', shape.generate(res, 30000, 16))


# ---------------------------------------------------------------- .bin for the tests
# File: u32 count, then per case: u32 record bytes, u32 mode, i32 pos[3], u32 a, u32 b, u32 light (sky<<4 | block),
# u32 weather (1 rain, 2 thunder), u32 ncells, u32 nops, u32 text bytes, i64 seed, i64 time, f64 v[6],
# cells {i16 x, y, z, pad; u32 state}, ops {u32 op, i16 x, y, z, pad; u32 a, u32 b}, text padded to 4.
MODES = {'place': 0, 'shape': 1, 'neighbor': 2, 'random': 3, 'tick': 4, 'ftick': 5, 'run': 6, 'piston_event': 7,
         'shulker_conductor': 8, 'survive': 9, 'use': 10, 'attack': 11, 'bonemeal': 12, 'pickup': 13, 'empty': 14, 'fire': 15,
         'tool': 16, 'bucket': 17, 'put': 18, 'call': 19}


def answers(path):
    text = open(path).read()
    if path.endswith(('place.txt', 'survive.txt')):
        return [l + '\n' for l in text.splitlines()]
    out = []
    for block in re.split(r'^case \d+\n', text, flags=re.M)[1:]:
        # Game events (vibrations) are not part of this port.
        out.append(''.join(l + '\n' for l in block.splitlines() if not l.startswith('G ')))
    return out


def hand_answers(path):
    """The probe writes a player's effects among the level's events; here they come back in UR, right after the result."""
    out = []
    for t in answers(path):
        first, *rest = t.splitlines(True)
        if first == 'panic\n':
            out.append(None)
            continue
        effect = []
        for i, l in enumerate(rest):
            if 'DropItem(' in l or l == 'X pop_block_item\n':
                rest[i] = 'E minecraft:item\n'
            elif l.startswith('P ') and 'InteractLoot' not in l:
                effect.append(l)
                rest[i] = ''
        # the probe was given the wrong name for the sound of a powder snow bucket
        rest = [l.replace('minecraft:block.powder_snow.place', 'minecraft:item.bucket.empty_powder_snow') for l in rest]
        out.append(''.join([first, *effect, *rest]))
    return out


def ore_answers(cases, text):
    """Redstone ore answers a click in Horizon's client (game/blocks/sculk.rs use_redstone_ore), above what the probe
    called: it lights up, whatever is in the hand; without a block to place there that is all. Written by hand."""
    report = json.load(open(os.path.join(ROOT, 'build/pack/export/report_blocks.json')))
    lit = {}
    for n in ('minecraft:redstone_ore', 'minecraft:deepslate_redstone_ore'):
        on = next(s['id'] for s in report[n]['states'] if s['properties']['lit'] == 'true')
        lit.update({s['id']: on for s in report[n]['states']})
    n = 0
    for i, c in enumerate(cases):
        state = next((s for x, y, z, s in c['cells'] if [x, y, z] == c['pos']), None)
        if c['mode'] != 'use' or state not in lit:
            continue
        assert (c['item'] or 'minecraft:wooden_axe') == 'minecraft:wooden_axe' and text[i].startswith('use Pass WithoutItem\n'), c
        change = '' if state == lit[state] else 'set %d,%d,%d %d\n' % (*c['pos'], lit[state])
        text[i] = 'use Success ItemOn\n' + change + text[i].split('\n', 1)[1]
        n += 1
    print('use', n, 'answers of redstone ore by hand')


def item_ids():
    data = json.load(open(os.path.join(RES, 'registries.json')))
    reg = data.get('minecraft:item') or data.get('item')
    full = lambda n: n if ':' in n else 'minecraft:' + n
    if isinstance(reg, dict):
        return {full(k): v['protocol_id'] if isinstance(v, dict) else v for k, v in reg.get('entries', reg).items()}
    return {full(n): i for i, n in enumerate(reg)}


def pack(name):
    items = item_ids()
    cases = [json.loads(l) for l in open(os.path.join(OUT, name + '.jsonl'))]
    text = hand_answers(os.path.join(OUT, '..', 'blocks_use.txt')) if name == 'use' else answers(os.path.join(OUT, name + '.txt'))
    assert len(cases) == len(text), (name, len(cases), len(text))
    if name == 'use':
        ore_answers(cases, text)
    if None in text:
        print(name, text.count(None), 'cases without an answer')
        cases, text = zip(*[(c, t) for c, t in zip(cases, text) if t is not None])
    out = bytearray(struct.pack('<I', len(cases)))
    for c, t in zip(cases, text):
        a = b = 0
        v = [0.0] * 6
        mode = c.get('mode', name)
        if mode == 'place':
            a = items[c['item']]
            b = c['face'] | (c.get('sneak', False) << 4) | ((c['direction'] + 1) << 8 if 'direction' in c else 0)
            v = [*c['hit'], c.get('yaw', 0.0), c.get('pitch', 0.0), 0.0]
        elif mode == 'shape':
            a, b = c['dir'], c['neighbor']
        elif mode in ('neighbor', 'survive'):
            a = c['dir']
        elif mode == 'piston_event':
            a, b, v = c['event'], c['dir'], [*c['border'], 0.0, 0.0, 0.0]
        elif mode in ('use', 'attack', 'bonemeal', 'pickup', 'empty', 'fire'):
            f = lambda *names: sum(bool(c.get(n)) << i for i, n in enumerate(names))
            b, v = c['face'], [*c['hit'], c.get('yaw', 0.0), 0.0, 0.0]
            if mode == 'use':
                a, b = items[c['item']] if c['item'] else 0, b | f('may_build', 'can_eat', 'master', 'respawn') << 4
            elif mode == 'empty':
                a, b = c['content'], b | f('sneak', 'creative', 'hit_result') << 4
            elif mode in ('pickup', 'fire'):
                a = int(c['creative']) if mode == 'pickup' else c['forward']
        elif 'entity_box' in c:
            a, v = 1, c['entity_box']
        elif mode == 'shulker_conductor':
            v[0] = c['lid_progress']
        light = c.get('light', [15, 0])
        if not isinstance(light, list):
            light = [light, light]
        raw = t.encode()
        body = struct.pack('<I3i7Iqq6d', MODES[mode], *c['pos'], a, b, light[0] << 4 | light[1],
                           c.get('raining', False) | c.get('thundering', False) << 1, len(c['cells']), len(c.get('ops', [])),
                           len(raw), c['seed'], c.get('time', 0), *v)
        body += b''.join(struct.pack('<4hI', x, y, z, 0, s) for x, y, z, s in c['cells'])
        for o in c.get('ops', []):
            if o['op'] == 'set':
                body += struct.pack('<I4h2I', 0, *o['pos'], 0, o['state'], o['flags'])
            else:
                body += struct.pack('<I4h2I', 1, 0, 0, 0, 0, o['n'], o.get('snap', False))
        body += raw + b'\0' * (-len(raw) % 4)
        out += struct.pack('<I', len(body) + 4) + body
    tmp = os.path.join(OUT, name + '.bin.tmp')
    open(tmp, 'wb').write(out)
    os.replace(tmp, tmp[:-4])
    print(name, len(cases), 'cases,', len(out), 'bytes')


# ---------------------------------------------------------------- hand-written cases
# Expected text that starts with '~' lists lines that must be among ours; '!x' says that no line may start with x.
# The first group is taken from Horizon's own tests (level/tests.rs, cake_tests.rs, tests/respawn_anchor), the second
# works out what the game's block_transformer data says for every state an axe, a hoe, a shovel or honeycomb changes.
def hand_family():
    report = json.load(open(os.path.join(ROOT, 'build/pack/export/report_blocks.json')))
    items = item_ids()

    def st(text):                               # name[a=b,...], the rest as in the default state
        name, _, props = text.partition('[')
        want = dict(p.split('=') for p in props.rstrip(']').split(',') if p)
        states = report['minecraft:' + name]['states']
        base = {**next(s for s in states if s.get('default')).get('properties', {}), **want}
        return next(s['id'] for s in states if s.get('properties', {}) == base)
    out = []

    def add(mode, cells, want, item=None, a=0, flags=0, face=2, dy=0.5, yaw=0.0, seed=5, y=0):
        """cells {(x, y, z): state}, clicked at 0,y,0; want: lines, '=pos state' for the state there afterwards."""
        cells = {k: st(v) if isinstance(v, str) else v for k, v in cells.items()}
        lines = []
        for w in want:
            if w[0] == '=':
                pos, state = w[1:].split(' ', 1)
                pos = tuple(map(int, pos.split(',')))
                w = f'set {pos[0]},{pos[1]},{pos[2]} {int(state) if state.isdigit() else st(state)}'
            lines.append(w)
        out.append((mode, cells, '~\n' + ''.join(l + '\n' for l in lines), items['minecraft:' + item] if item else a,
                    face | flags << 4, [0.5, y + dy, 0.0, yaw, 0.0, 0.0], seed, y))
    O = (0, 0, 0)
    BUILD, EAT, RESPAWN = 1, 2, 8
    use = lambda block, want, item=None, flags=BUILD | EAT, **k: add('use', {O: block}, want, item, 0, flags, **k)
    ok, consume, passed = 'use Success', 'use Consume', 'use Pass'
    # use_on_a_block_says_which_branch_answered
    for item in (None, 'stick'):
        use('lever[face=floor]', [ok + ' WithoutItem'], item, BUILD)
    use('respawn_anchor', [ok + ' ItemOn'], 'glowstone', BUILD)
    use('candle[lit=true]', [ok + ' ItemOn'], None, BUILD)
    use('sweet_berry_bush', [passed + ' ItemOn'], 'bone_meal', BUILD)
    # glowstone_charges_a_respawn_anchor_up_to_four, a_click_on_your_own_respawn_anchor_does_not_swing
    for n in range(4):
        use(f'respawn_anchor[charges={n}]', [ok + ' ItemOn', f'=0,0,0 respawn_anchor[charges={n + 1}]'], 'glowstone')
    use('respawn_anchor[charges=4]', ['!set'], 'glowstone')
    use('respawn_anchor', [passed + ' WithoutItem', '!set'], 'stone')
    use('respawn_anchor[charges=2]', [ok + ' WithoutItem'])
    use('respawn_anchor[charges=2]', [consume + ' WithoutItem'], None, BUILD | EAT | RESPAWN)
    use('respawn_anchor', [passed + ' WithoutItem'], None, BUILD | EAT | RESPAWN)
    # cake_tests.rs
    for cake in ('cake', 'candle_cake'):
        use(cake, [passed + ' WithoutItem', '!set'], None, BUILD)
    use('cake', [ok, '=0,0,0 candle_cake'], 'candle')
    use('cake', [ok, '=0,0,0 red_candle_cake'], 'red_candle')
    use('cake', [ok, '=0,0,0 cake[bites=1]'])
    use('cake', [ok, '=0,0,0 cake[bites=1]'], 'stone')
    use('cake[bites=1]', ['=0,0,0 cake[bites=2]'], 'candle')
    # an_empty_hand_snuffs_a_lit_candle, an_empty_hand_on_a_lit_candle_cake_eats_it_or_snuffs_its_candle
    snuff = 'S 0,0,0 minecraft:block.candle.extinguish'
    use('candle[lit=true]', [ok, '=0,0,0 candle', snuff, 'X candle_smoke', '!D'])
    use('candle[lit=true]', [passed, '!set'], 'stick')
    use('candle', [passed, '!set'])
    use('candle_cake[lit=true]', [ok, '=0,0,0 cake[bites=1]'])
    use('candle_cake[lit=true]', [ok, '=0,0,0 candle_cake', snuff], dy=0.75)
    use('candle_cake[lit=true]', [passed, '!set'], 'flint_and_steel')
    # flowers_and_saplings_can_be_placed_in_flower_pots
    for plant in ('poppy', 'dandelion', 'oak_sapling', 'cactus', 'red_mushroom', 'fern'):
        use('flower_pot', [ok, '=0,0,0 potted_' + plant], plant)
        use('potted_' + plant, [consume, '!set'], 'poppy')
        use('potted_' + plant, [ok, '=0,0,0 flower_pot'])
    use('flower_pot', [consume, '!set'])
    use('flower_pot', [consume, '!set'], 'stone')
    # a_moving_piston_without_a_block_entity_is_removed_by_a_click
    use('moving_piston[facing=east,type=normal]', [consume, '=0,0,0 air'])
    # mining_lights_redstone_ore_until_its_random_tick
    for ore in ('redstone_ore', 'deepslate_redstone_ore'):
        add('attack', {O: ore}, [f'=0,0,0 {ore}[lit=true]'])
        add('attack', {O: ore + '[lit=true]'}, ['!set'])
    add('attack', {O: 'stone'}, ['!set'])
    # dispenser_buckets_pick_up_and_empty
    pick = lambda block, got, *want, creative=0: add('pickup', {O: block}, ['pickup ' + got, *want], a=creative)
    pick('water', 'minecraft:water_bucket', '=0,0,0 air')
    pick('water[level=3]', 'none')
    pick('oak_slab[waterlogged=true]', 'minecraft:water_bucket', '=0,0,0 oak_slab')
    pick('powder_snow', 'minecraft:powder_snow_bucket')
    pick('barrier[waterlogged=true]', 'none')
    pick('barrier[waterlogged=true]', 'minecraft:water_bucket', '=0,0,0 barrier', creative=1)
    SNEAK, CREATIVE, BESIDE = 1, 2, 4

    def pour(block, went, *want, content=1, flags=0, **more):
        cells = {O: block} if block else {}
        cells.update({(0, 1, 0): v for v in more.values()})
        add('empty', cells, ['empty ' + went, *want], a=content, flags=flags, face=1)
    pour('barrier', 'none', '!set')
    pour('barrier', '0,0,0', '=0,0,0 barrier[waterlogged=true]', flags=CREATIVE)
    pour(None, '0,0,0', '=0,0,0 water')
    pour('stone', 'none', '!set')
    pour('oak_slab', '0,0,0', '=0,0,0 oak_slab[waterlogged=true]')
    pour(None, '0,0,0', '=0,0,0 powder_snow', content=3)
    # a_bucket_replaces_a_bubble_column_and_breaks_a_flower
    pour('bubble_column', '0,0,0', '=0,0,0 water', '!L 2001')
    pour('dandelion', '0,0,0', '=0,0,0 water', 'L 2001 0,0,0 %d' % st('dandelion'))
    # clicked_bucket_pours_beside_a_refusing_block
    pour('oak_slab', '0,1,0', '=0,1,0 water', '!set 0,0,0', flags=SNEAK | BESIDE)
    pour('oak_slab[type=double]', '0,1,0', '=0,1,0 water', '!set 0,0,0', flags=BESIDE)
    pour('oak_slab[type=double]', 'none', '!set', flags=BESIDE, above='stone')
    # water_douses_a_lit_candle_with_the_candle_sound
    pour('candle[lit=true]', '0,0,0', '=0,0,0 candle[waterlogged=true]', snuff)

    # ---- bone meal: growth_tests.rs, then what level/bonemeal.rs does where chance plays no part. Seeds: a plant that asks
    # chance first is tried with many, and must give one of two answers
    def meal(cells, got, *want, face=1, **k):
        cells = cells if isinstance(cells, dict) else {O: cells}
        y = k.get('y', 0)
        add('bonemeal', cells, ['bonemeal ' + ('true' if got else 'false'), *want] +
            ([f'L 1505 0,{y},0 15'] if got and 'L' not in k.get('skip', '') else [] if got else ['!set', '!L 1505']),
            face=face, **{n: v for n, v in k.items() if n != 'skip'})
    D, U, E = (0, -1, 0), (0, 1, 0), (1, 0, 0)
    soil = {D: 'farmland'}
    # crops_age_with_bone_meal
    meal({O: 'wheat[age=6]', **soil}, 1, '=0,0,0 wheat[age=7]')
    meal({O: 'wheat[age=5]', **soil}, 1, '=0,0,0 wheat[age=7]')
    meal({O: 'wheat[age=7]', **soil}, 0)
    meal({O: 'torchflower_crop[age=0]', **soil}, 1, '=0,0,0 torchflower_crop[age=1]')
    meal({O: 'torchflower_crop[age=1]', **soil}, 1, '=0,0,0 torchflower')
    meal({O: 'torchflower', **soil}, 0)
    meal({O: 'beetroots[age=3]', **soil}, 0)
    # tall_flowers_and_seagrass
    meal({O: 'fern', D: 'dirt'}, 1, '=0,0,0 large_fern[half=lower]', '=0,1,0 large_fern[half=upper]')
    meal({O: 'short_grass', D: 'dirt'}, 1, '=0,0,0 tall_grass[half=lower]', '=0,1,0 tall_grass[half=upper]')
    meal({O: 'fern', D: 'dirt', U: 'stone'}, 0)
    meal({O: 'lilac[half=lower]', U: 'lilac[half=upper]', D: 'dirt'}, 1, 'E minecraft:item', '!set')
    # a_settled_grow_crop_answer_skips_the_growth: stone takes none, the water beside the clicked face does
    # (growWaterPlant puts seagrass there first of all)
    meal('stone', 0)
    meal({O: 'cocoa[age=0,facing=east]', E: 'jungle_log'}, 1, '=0,0,0 cocoa[age=1,facing=east]')
    meal({O: 'cocoa[age=2,facing=east]', E: 'jungle_log'}, 0)
    meal({O: 'sweet_berry_bush[age=1]', D: 'dirt'}, 1, '=0,0,0 sweet_berry_bush[age=2]')
    meal({O: 'sweet_berry_bush[age=3]', D: 'dirt'}, 0)
    meal({O: 'melon_stem[age=7]', **soil}, 0)
    meal({O: 'pumpkin_stem[age=2]', **soil}, 1, '!set 0,1,0')
    meal({O: 'cave_vines[berries=false,age=3]', U: 'stone'}, 1, '=0,0,0 cave_vines[berries=true,age=3]')
    meal({O: 'cave_vines[berries=true]', U: 'stone'}, 0)
    meal({O: 'cave_vines_plant[berries=false]', U: 'stone', D: 'cave_vines'}, 1, '=0,0,0 cave_vines_plant[berries=true]')
    meal({O: 'pink_petals[flower_amount=1]', D: 'dirt'}, 1, '=0,0,0 pink_petals[flower_amount=2]')
    meal({O: 'pink_petals[flower_amount=4]', D: 'dirt'}, 1, 'E minecraft:item', '!set')
    meal('rooted_dirt', 1, '=0,-1,0 hanging_roots')
    meal({O: 'rooted_dirt', D: 'stone'}, 0)
    meal('mangrove_leaves', 1, '=0,-1,0 mangrove_propagule[hanging=true,age=0]')
    meal({O: 'mangrove_leaves', D: 'stone'}, 0)
    meal({O: 'mangrove_propagule[hanging=true,age=1]', U: 'mangrove_leaves'}, 1,
         '=0,0,0 mangrove_propagule[hanging=true,age=2]')
    meal({O: 'mangrove_propagule[hanging=true,age=4]', U: 'mangrove_leaves'}, 0)
    for near in ('crimson', 'warped'):
        meal({O: 'netherrack', (1, -1, 1): near + '_nylium'}, 1, f'=0,0,0 {near}_nylium')
        meal({O: 'netherrack', U: 'stone', E: near + '_nylium'}, 0)
    meal({O: 'netherrack', (2, 0, 0): 'crimson_nylium'}, 0)
    meal({O: 'short_dry_grass', D: 'sand'}, 1, '=0,0,0 tall_dry_grass')
    meal({O: 'seagrass', D: 'sand', U: 'water'}, 1, '=0,0,0 tall_seagrass[half=lower]', '=0,1,0 tall_seagrass[half=upper]')
    meal({O: 'seagrass', D: 'sand'}, 0, face=3)
    meal({O: 'big_dripleaf[facing=west]', D: 'clay'}, 1, '=0,0,0 big_dripleaf_stem[facing=west]', '=0,1,0 big_dripleaf[facing=west]')
    meal({O: 'big_dripleaf', D: 'clay', U: 'stone'}, 0)
    meal({O: 'big_dripleaf_stem[facing=west]', D: 'clay', U: 'big_dripleaf[facing=west]'}, 1,
         '=0,1,0 big_dripleaf_stem[facing=west]', '=0,2,0 big_dripleaf[facing=west]')
    meal({O: 'kelp[age=4]', D: 'sand', U: 'water'}, 1, '=0,1,0 kelp[age=5]')
    meal({O: 'kelp[age=25]', D: 'sand', U: 'water'}, 1, '=0,1,0 kelp[age=25]')
    meal({O: 'kelp', D: 'sand', U: 'stone'}, 0)
    meal({O: 'kelp_plant', D: 'sand', U: 'kelp[age=4]', (0, 2, 0): 'water'}, 1, '=0,2,0 kelp[age=5]')
    for vine, side in (('twisting_vines', 1), ('weeping_vines', -1)):
        # NetherVines: the first draw is always below 1, so it grows by one at least
        meal({O: vine + '[age=4]', (0, -side, 0): 'stone', (0, 2 * side, 0): 'stone'}, 1, f'=0,{side},0 {vine}[age=5]')
        meal({O: vine, (0, -side, 0): 'stone', (0, side, 0): 'stone'}, 0)
    meal({O: 'pale_hanging_moss[tip=true]', U: 'stone'}, 1, '=0,-1,0 pale_hanging_moss[tip=true]')
    meal({O: 'pale_hanging_moss[tip=true]', U: 'stone', D: 'stone'}, 0)
    meal({O: 'bamboo_sapling', D: 'dirt'}, 1, '=0,1,0 bamboo[leaves=small]')
    meal({O: 'bamboo_sapling', D: 'dirt', U: 'stone'}, 0)
    meal({O: 'bamboo[stage=1]', D: 'dirt'}, 0)
    meal({O: 'moss_block'}, 1, 'X feature minecraft:moss_patch_bonemeal')
    meal({O: 'moss_block', U: 'stone'}, 0)
    meal('crimson_nylium', 1, 'X feature minecraft:nylium_bonemeal')
    meal({O: 'crimson_nylium', U: 'stone'}, 0)
    meal({O: 'grass_block', U: 'stone'}, 0)
    meal({O: 'pitcher_crop[age=0,half=lower]', **soil}, 1, '=0,0,0 pitcher_crop[age=1,half=lower]')
    meal({O: 'pitcher_crop[age=4,half=lower]', **soil, U: 'pitcher_crop[age=4,half=upper]'}, 0)
    # what asks chance: the use counts either way. 0.45 and 0.4 of the seeds grow; the first float of each seed says which
    def first_float(seed):                      # java.util.Random, the level's (horizon-core random)
        s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
        s = s * 0x5DEECE66D + 11 & (1 << 48) - 1
        return (s >> 24) / (1 << 24)
    for seed in range(40):
        f = first_float(seed)
        meal({O: 'oak_sapling[stage=0]', D: 'dirt'}, 1, *(['=0,0,0 oak_sapling[stage=1]'] if f < 0.45 else ['!set']), seed=seed)
        meal({O: 'oak_sapling[stage=1]', D: 'dirt'}, 1, '!set', *(['X grow_tree'] if f < 0.45 else ['!X']), seed=seed)
        meal({O: 'azalea', D: 'dirt'}, 1, *(['X grow_tree'] if f < 0.45 else ['!X', '!set']), seed=seed)
        for kind in ('crimson', 'warped'):
            meal({O: kind + '_fungus', D: kind + '_nylium'}, 1,
                 *([f'X feature minecraft:{kind}_fungus_planted'] if f < 0.4 else ['!X', '!set']), seed=seed)
    meal({O: 'crimson_fungus', D: 'warped_nylium'}, 0)
    meal({O: 'crimson_fungus', D: 'dirt'}, 0)
    meal({O: 'red_mushroom', D: 'mycelium'}, 0)            # the hook refuses, as without features
    meal({O: 'azalea', D: 'dirt', U: 'water'}, 0, face=2)   # from above its full top lets the water take it
    meal({O: 'azalea', D: 'dirt', U: 'water'}, 1, '=0,1,0 seagrass', 'L 1505 0,1,0 15', skip='L')
    # room for the tree: 5 above y 314 is 319, the last block of the world
    meal({(0, 314, 0): 'oak_sapling', (0, 313, 0): 'dirt'}, 1, y=314)
    meal({(0, 315, 0): 'oak_sapling', (0, 314, 0): 'dirt'}, 0, y=315)
    meal({(0, 319, 0): 'grass_block'}, 0, y=319)

    # ---- fire: BaseFireBlock.canBePlacedAt (level/portal.rs)
    def fire(cells, got, *want, forward=2):
        add('fire', cells, ['fire ' + ('true' if got else 'false'), *want, *([] if got else ['!set'])], a=forward)
    fire({D: 'stone'}, 1, '=0,0,0 fire')
    fire({D: 'soul_sand'}, 1, '=0,0,0 soul_fire')
    fire({D: 'soul_soil'}, 1, '=0,0,0 soul_fire')
    fire({}, 0)
    fire({D: 'stone', O: 'water'}, 0)
    fire({D: 'stone', O: 'short_grass'}, 0)
    fire({E: 'oak_planks'}, 1, '=0,0,0 fire[east=true]')
    for forward, along in ((2, 'x'), (3, 'x'), (4, 'z'), (5, 'z')):
        at = (lambda i, y: (i, y, 0)) if along == 'x' else (lambda i, y: (0, y, i))
        frame = {at(i, y): 'obsidian' for i in range(-1, 3) for y in range(-1, 4) if i in (-1, 2) or y in (-1, 3)}
        inside = [at(i, y) for i in (0, 1) for y in range(3)]
        fire(frame, 1, *('=%d,%d,%d nether_portal[axis=%s]' % (*p, along) for p in inside), forward=forward)
        # one block of it missing: only fire
        fire({k: v for k, v in frame.items() if k != at(2, 1)}, 1, '=0,0,0 fire', forward=forward)
    # ---- flint and steel, fire charges and bone meal in hand (use_tool)
    tool = lambda cells, item, want, face=1, flags=BUILD, **k: add('tool', cells if isinstance(cells, dict) else {O: cells},
                                                                  want, item, flags=flags, face=face, **k)
    lit, burned, spent, refused = 'tool 1 1 0', 'tool 1 0 1', 'tool 1 0 1', 'tool 3 0 0'
    for item, done, snd in (('flint_and_steel', lit, 'minecraft:item.flintandsteel.use'),
                            ('fire_charge', burned, 'minecraft:item.firecharge.use')):
        tool({O: 'campfire[lit=false]', D: 'stone'}, item, [done, '=0,0,0 campfire[lit=true]', 'S 0,0,0 ' + snd])
        tool({O: 'soul_campfire[lit=false]', D: 'stone'}, item, [done, '=0,0,0 soul_campfire[lit=true]'])
        tool({O: 'candle[candles=3]', D: 'stone'}, item, [done, '=0,0,0 candle[candles=3,lit=true]'])
        tool({O: 'candle_cake', D: 'stone'}, item, [done, '=0,0,0 candle_cake[lit=true]'])
        tool({O: 'campfire[lit=false,waterlogged=true]', D: 'stone', U: 'stone'}, item, [refused, '!set', '!S'])
        tool('stone', item, [done, '=0,1,0 fire', 'S 0,1,0 ' + snd])
        tool('soul_sand', item, [done, '=0,1,0 soul_fire'])
        tool('stone', item, [refused, '!set'], flags=0)
        tool({O: 'stone', U: 'water'}, item, [refused, '!set'])
    tool({O: 'wheat[age=6]', D: 'farmland'}, 'bone_meal', [spent, '=0,0,0 wheat[age=7]', 'L 1505 0,0,0 15'])
    tool('stone', 'bone_meal', ['tool 0 0 0', '!set'])
    tool('stone', 'stick', ['tool 0 0 0', '!set'])

    # ---- buckets in hand (game.rs use_item, items/buckets.rs bucket_target); flags 1 sneaking, 2 creative
    def bucket(cells, item, want, *more, flags=0, face=1):
        add('bucket', cells if isinstance(cells, dict) else {O: cells}, ['bucket ' + want, *more], item, flags=flags, face=face)
    B = '1 minecraft:%s_bucket %s'
    bucket('water', 'bucket', B % ('water', '0,0,0'), '=0,0,0 air', 'S 0,0,0 minecraft:item.bucket.fill')
    bucket('lava', 'bucket', B % ('lava', '0,0,0'), '=0,0,0 air', 'S 0,0,0 minecraft:item.bucket.fill_lava')
    bucket('powder_snow', 'bucket', B % ('powder_snow', '0,0,0'), '=0,0,0 air')
    bucket('water[level=3]', 'bucket', '3', '!set')
    bucket('stone', 'bucket', '3', '!set')
    empty = '1 minecraft:bucket '
    bucket('stone', 'water_bucket', empty + '0,1,0', '=0,1,0 water', '!set 0,0,0', 'S 0,1,0 minecraft:item.bucket.empty')
    bucket('oak_slab', 'water_bucket', empty + '0,0,0', '=0,0,0 oak_slab[waterlogged=true]', '!set 0,1,0')
    bucket('oak_slab', 'water_bucket', empty + '0,1,0', '=0,1,0 water', '!set 0,0,0', flags=1)
    bucket('oak_slab', 'lava_bucket', empty + '0,1,0', '=0,1,0 lava', '!set 0,0,0')
    bucket('oak_slab[type=double]', 'water_bucket', empty + '0,1,0', '=0,1,0 water', '!set 0,0,0')
    bucket({O: 'stone', U: 'stone'}, 'water_bucket', '3', '!set')
    bucket('barrier', 'water_bucket', empty + '0,1,0', '=0,1,0 water', '!set 0,0,0')
    bucket('barrier', 'water_bucket', empty + '0,0,0', '=0,0,0 barrier[waterlogged=true]', flags=2)
    bucket('stone', 'cod_bucket', empty + '0,1,0', '=0,1,0 water', 'S 0,1,0 minecraft:item.bucket.empty_fish')
    bucket('stone', 'powder_snow_bucket', '0', '!set')
    bucket('water', 'stick', '0', '!set')

    # ---- whole placements: second halves and sounds (place.rs)
    def put(cells, item, state, *want, face=1, yaw=0.0, flags=0):
        add('put', cells if isinstance(cells, dict) else {O: cells}, [f'put {st(state) if state else -1}', *want], item,
            face=face, yaw=yaw, flags=flags)
    snowed = 'minecraft:item.bucket.empty_powder_snow'
    put('stone', 'powder_snow_bucket', 'powder_snow', '=0,1,0 powder_snow', 'S 0,1,0 ' + snowed)
    put({O: 'short_grass', D: 'dirt'}, 'powder_snow_bucket', 'powder_snow', '=0,0,0 powder_snow', 'S 0,0,0 ' + snowed)
    put({O: 'stone', U: 'stone'}, 'powder_snow_bucket', None, '!set', '!S')
    put('stone', 'stone', 'stone', '=0,1,0 stone', 'S 0,1,0 minecraft:block.stone.place')
    put('stone', 'oak_door', 'oak_door[facing=south,half=lower,hinge=left]', '=0,1,0 oak_door[facing=south,half=lower,hinge=left]',
        '=0,2,0 oak_door[facing=south,half=upper,hinge=left]')
    put({O: 'stone', (0, 1, 1): 'air'}, 'red_bed', 'red_bed[facing=south,part=foot]', '=0,1,0 red_bed[facing=south,part=foot]',
        '=0,1,1 red_bed[facing=south,part=head]')
    put({O: 'grass_block'}, 'sunflower', 'sunflower[half=lower]', '=0,1,0 sunflower[half=lower]', '=0,2,0 sunflower[half=upper]')

    # ---- exports for the rest of the game, by their number in stub_blocks.s
    def call(cells, which, arg, got, *want):
        cells = cells if isinstance(cells, dict) else {O: cells}
        add('call', cells, ([f'call {got}'] if got is not None else []) + list(want), a=which)
        out[-1] = out[-1][:4] + (arg,) + out[-1][5:]
    BOOK, PAGE, COMPOST, DOOR, CANDLE, IGNITE = range(6)
    call('lectern[has_book=false]', BOOK, 1, None, '=0,0,0 lectern[has_book=true]')
    call('lectern[has_book=true,powered=true]', BOOK, 0, None, '=0,0,0 lectern[has_book=false]')
    call('stone', BOOK, 1, None, '!set')
    call('lectern[has_book=true]', PAGE, 0, None, '=0,0,0 lectern[has_book=true,powered=true]', 'L 1043 0,0,0 0')
    call('composter[level=0]', COMPOST, 1, 1, '=0,0,0 composter[level=1]', 'L 1500 0,0,0 1')
    call('composter[level=0]', COMPOST, 0, 0, '!set', 'L 1500 0,0,0 0')
    call('composter[level=6]', COMPOST, 1, 1, '=0,0,0 composter[level=7]')
    call({O: 'oak_door[half=lower]', U: 'oak_door[half=upper]', D: 'stone'}, DOOR, 1, 1, '=0,0,0 oak_door[half=lower,open=true]',
         '=0,1,0 oak_door[half=upper,open=true]')
    call({O: 'oak_door[half=lower]', U: 'oak_door[half=upper]', D: 'stone'}, DOOR, 0, 0, '!set')
    call('candle[lit=true]', CANDLE, 0, 1, '=0,0,0 candle', snuff)
    call('candle', CANDLE, 0, 0, '!set')
    call('stone', CANDLE, 0, 0, '!set')
    call({D: 'stone'}, IGNITE, 2, 1, '=0,0,0 fire')
    call('campfire[lit=false]', IGNITE, 2, 2, '=0,0,0 campfire[lit=true]')
    call('stone', IGNITE, 2, 0, '!set')

    # ---- the transformers
    data = os.path.join(RES, 'data/minecraft')

    def tag(name):
        got = set()
        for v in json.load(open(os.path.join(data, 'tags/block', name.removeprefix('minecraft:') + '.json')))['values']:
            v = v if isinstance(v, str) else v['id']
            got |= tag(v[1:]) if v[0] == '#' else {v}
        return got

    def holds(p, name, above):
        kind = p['type'].removeprefix('minecraft:')
        if kind == 'all_of':
            return all(holds(q, name, above) for q in p['predicates'])
        there = above if p.get('offset', [0, 0, 0]) == [0, 1, 0] else name
        assert p.get('offset', [0, 0, 0]) in ([0, 0, 0], [0, 1, 0])
        if kind == 'matching_blocks':
            blocks = p['blocks'] if isinstance(p['blocks'], list) else [p['blocks']]
            return any(there in tag(b[1:]) if b[0] == '#' else there == b for b in blocks)
        assert kind == 'matching_block_tag', kind
        return there in tag(p['tag'])
    events = {'none': None, 'wax_on': 3003, 'wax_off': 3004, 'scrape': 3005}
    for tool, item in (('axe', 'iron_axe'), ('hoe', 'iron_hoe'), ('shovel', 'iron_shovel'), ('honeycomb', 'honeycomb')):
        transforms = json.load(open(os.path.join(data, 'block_transformer', tool + '.json')))
        for name, block in report.items():
            for s in block['states']:
                props = s.get('properties', {})
                for above in ('air', 'stone'):
                    for face in (0, 1) if tool != 'axe' else (1,):
                        want = None
                        for t in transforms:
                            if ('down', 'up')[face] in t.get('disallowed_faces', []):
                                continue
                            rule = next((r for r in t['block_state_provider']['rules']
                                         if holds(r['if_true'], name, 'minecraft:' + above)), None)
                            if rule:
                                then = rule['then']
                                to = then.get('source', then)
                                new = dict(next(x for x in report[to['id']]['states'] if x.get('default')).get('properties', {}))
                                new.update(to.get('properties', {}))
                                if 'source' in then:
                                    new.update({k: v for k, v in props.items() if k in new})
                                want = t, to['id'], new
                                break
                        if want is None:
                            # nothing to do: a sample of the rest is enough
                            if s.get('default') and tool != 'axe' or s['id'] % 97 == 0:
                                add('tool', {O: s['id'], (0, 1, 0): above, (0, -1, 0): 'stone'},
                                    ['tool 0 0 0', '!set', '!S'], item, flags=BUILD, face=face)
                            continue
                        t, to, new = want
                        if t.get('update_from_neighbors', True) and to.endswith('_bars'):
                            new.update({d: 'false' for d in ('north', 'south', 'west', 'east')})
                        # what standing alone does to it: straight stairs, no power, no block to hang from
                        if to.endswith('_stairs'):
                            new['shape'] = 'straight'
                        if to.endswith('_bulb'):
                            new['powered'] = 'false'
                        if to.endswith('_lantern') and new['hanging'] == 'true' and above == 'air':
                            to, new = 'minecraft:air', {}
                        text = to[10:] + '[' + ','.join(f'{k}={v}' for k, v in new.items()) + ']'
                        lines = ['tool 1 %d %d' % ((0, 1) if tool == 'honeycomb' else (1, 0)), '=0,0,0 ' + text,
                                 'S 0,0,0 ' + (t['sound'] if isinstance(t['sound'], str) else t['sound']['sound_id'])]
                        event = events[t.get('particle', 'none').removeprefix('minecraft:')]
                        lines.append(f'L {event} 0,0,0 0' if event else '!L 300')
                        if 'loot' in t:
                            lines.append(f'P 0,0,0 {s["id"]} InteractLoot("{t["loot"]}")')
                        add('tool', {O: s['id'], (0, 1, 0): above, (0, -1, 0): 'stone'}, lines, item, flags=BUILD, face=face)
    blob = bytearray(struct.pack('<I', len(out)))
    for mode, cells, want, a, b, v, seed, y in out:
        raw = want.encode()
        body = struct.pack('<I3i7Iqq6d', MODES[mode], 0, y, 0, a, b, 15 << 4, 0, len(cells), 0, len(raw), seed, 0, *v)
        body += b''.join(struct.pack('<4hI', x, y, z, 0, s) for (x, y, z), s in cells.items()) + raw + b'\0' * (-len(raw) % 4)
        blob += struct.pack('<I', len(body) + 4) + body
    open(os.path.join(OUT, 'hand.bin'), 'wb').write(blob)
    print('hand', len(out), 'cases,', len(blob), 'bytes')


if __name__ == '__main__':
    if sys.argv[1:2] == ['gen']:
        gen(*sys.argv[2:3])
    elif sys.argv[1:2] == ['pack']:
        for f in sys.argv[2:] or ['place', 'update', 'random', 'redstone', 'fluid', 'survive', 'use']:
            pack(f)
    elif sys.argv[1:2] == ['hand']:
        hand_family()
    else:
        raise SystemExit(__doc__)
