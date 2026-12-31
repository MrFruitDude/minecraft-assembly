"""Pack section 28 (SEC_BEHAVE): what vanilla's block classes know and the other sections do not.

Hook for build.py: compile(ctx) -> bytes. Run alone, it writes build/t_blocks/behave.bin for the tests.
Layout: docs/PARITY-blocks.md. Source: Horizon's block-behaviours.json; field precedence as in
horizon-world/src/level/data.rs. The section is self-contained: names live in its own string pool.
"""
import json, os, struct

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PREPARED = os.path.join(ROOT, 'build/bench/horizon/horizon-macos-arm64/.local/horizon-client/26.4.1/block-behaviours.json')
MAGIC = 0x31484542  # "BEH1"
INTERFACES = ['SimpleWaterloggedBlock', 'LiquidBlockContainer', 'BucketPickup', 'BonemealableBlock', 'Fallable',
              'EntityBlock', 'WeatheringCopper', 'CaveVines']
LINKS = ['concrete', 'fruit', 'potted', 'deadBlock', 'base', 'candleBlock', 'requiredBlock', 'baseBlock']
# data.rs is_no_loot_block
NO_LOOT = ('air bedrock water lava piston_head moving_piston end_portal end_portal_frame command_block barrier light '
           'end_gateway repeating_command_block chain_command_block structure_void void_air cave_air bubble_column '
           'structure_block jigsaw test_block test_instance_block').split()
KINDS = ['BlockItem', 'DoubleHighBlockItem', 'StandingAndWallBlockItem', 'ScaffoldingBlockItem', 'PlaceOnWaterBlockItem',
         'HangingSignItem', 'SolidBucketItem']  # kind number = index, 7 = other
KIND_ORDER = [5, 2, 1, 3, 4, 6, 0]


def build(j, block, item, sound, first_states):
    """block, item, sound: name -> id. first_states: first state id of every block, ascending."""
    pool, at = bytearray(1), {'': 0}

    def s(t):
        if t not in at:
            at[t] = len(pool)
            pool.extend(t.encode() + b'\0')
        return at[t]

    # Class tree. Every class has one parent in the export; that is checked here.
    parent = {}
    for b in j['blocks']:
        chain = b['class']
        for c, p in zip(chain, chain[1:] + [None]):
            assert parent.setdefault(c, p) == p, c
    names = sorted(parent)
    cid = {c: i for i, c in enumerate(names)}
    classes = b''.join(struct.pack('<Ii', s(c), cid[parent[c]] if parent[c] else -1) for c in names)

    def snd(name):
        return sound[name] + 1 if name else 0

    blocks = bytearray()
    for i, b in enumerate(j['blocks']):
        assert block[b['name']] == i, b['name']
        f, chain = b['fields'], b['class']

        def link(key):
            v = f.get(key)
            return block.get(v) if isinstance(v, str) else None

        one = next((v for v in map(link, LINKS) if v is not None), None)
        if one is None and isinstance(f.get('blockToGrowOn'), dict) and isinstance(f['blockToGrowOn'].get('state'), int):
            state = f['blockToGrowOn']['state']
            one = sum(1 for q in first_states if q <= state) - 1
        two = next((v for v in map(link, ('attachedStem', 'stem')) if v is not None), None)
        tag1 = next((f[k] for k in ('stemSupportBlocks', 'supportBlocks', 'connectsTo') if isinstance(f.get(k), str)), '')
        tag2 = f.get('fruitSupportBlocks') if isinstance(f.get('fruitSupportBlocks'), str) else ''
        feature = f.get('feature') if isinstance(f.get('feature'), str) else (f.get('treeGrower') or {}).get('name', '')
        kind = f.get('type') if isinstance(f.get('type'), dict) else {}
        wood = kind if 'setType' in kind else {}
        st = kind.get('setType', kind)
        st = st if 'canOpenByHand' in st else {}
        on = off = ''
        if 'DoorBlock' in chain:
            on, off = st['doorOpen'], st['doorClose']
        elif 'TrapDoorBlock' in chain:
            on, off = st['trapdoorOpen'], st['trapdoorClose']
        elif 'FenceGateBlock' in chain:
            on, off = wood['fenceGateOpen'], wood['fenceGateClose']
        elif 'BasePressurePlateBlock' in chain:
            on, off = st['pressurePlateClickOn'], st['pressurePlateClickOff']
        elif 'ButtonBlock' in chain:
            on, off = st['buttonClickOn'], st['buttonClickOff']
        elif isinstance(f.get('openSound'), str):
            on, off = f['openSound'], f['closeSound']
        flags = (1 if b.get('dynamic_shape') else 0) | (2 if f.get('scheduleFluidTicks') is True else 0) \
            | (4 if str(f.get('growthDirection')).lower() == 'down' else 0) \
            | (8 if b['name'].split(':')[1] in NO_LOOT else 0) | (16 if st.get('canOpenByHand') else 0) \
            | (32 if st.get('canOpenByWindCharge') else 0) | (64 if st.get('canButtonBeActivatedByArrows') else 0) \
            | (128 if st.get('pressurePlateSensitivity') == 'MOBS' else 0)
        age = {'EXPOSED': 1, 'WEATHERED': 2, 'OXIDIZED': 3}.get(f.get('weatherState', f.get('weatheringState')), 0)
        mask = sum(1 << k for k, n in enumerate(INTERFACES) if n in b['interfaces'])
        r = struct.pack('<4HII2B3H2iId', cid[chain[0]], mask, 0 if one is None else one + 1, 0 if two is None else two + 1,
                        s(tag1.lstrip('#')), s(tag2.lstrip('#')), flags, age, snd(on), snd(off), 0,
                        f.get('ticksToStayPressed') or 0, f.get('maxWeight') or 0, s(feature),
                        f.get('growPerTickProbability') or 0.0)
        assert len(r) == 44
        blocks += r + b'\0' * 4

    signals = b''.join(struct.pack('<2I', q[5], q[6]) for q in j['states'])
    items = bytearray(8 * len(item))
    for name, it in j['items'].items():
        f, chain = it['fields'], it['class']
        if f.get('block') not in block:
            continue
        kind = next((k for k in KIND_ORDER if KINDS[k] in chain), 7)
        wall = block.get(f.get('wallBlock'))
        struct.pack_into('<2H4B', items, 8 * item[name], block[f['block']] + 1, 0 if wall is None else wall + 1, kind,
                         {'DOWN': 0, 'UP': 1}.get(f.get('attachmentDirection'), 255), 'GameMasterBlockItem' in chain, 0)

    head = 48
    out, table = bytearray(), []
    for part, n in ((classes, len(names)), (blocks, len(j['blocks'])), (signals, len(j['states'])), (items, len(item)),
                    (pool, len(pool))):
        out += b'\0' * (-(head + len(out)) % 8)
        table += [head + len(out), n]
        out += part
    return struct.pack('<12I', MAGIC, 0, *table) + bytes(out)


def compile(ctx):
    try:
        j = ctx.export('block-behaviours.json')
    except FileNotFoundError:
        with open(PREPARED) as f:
            j = json.load(f)
    ids = ctx.ids
    return build(j, ids['minecraft:block'], ids['minecraft:item'], ids['minecraft:sound_event'],
                 [b['first'] for b in ctx.core['blocks']])


if __name__ == '__main__':
    core = json.load(open(os.path.join(ROOT, 'build/pack/export/core.json')))
    ids = {r: {n: i for i, n in enumerate(v)} for r, v in core['registries'].items()}
    data = build(json.load(open(PREPARED)), ids['minecraft:block'], ids['minecraft:item'], ids['minecraft:sound_event'],
                 [b['first'] for b in core['blocks']])
    os.makedirs(os.path.join(ROOT, 'build/t_blocks'), exist_ok=True)
    with open(os.path.join(ROOT, 'build/t_blocks/behave.bin'), 'wb') as f:
        f.write(data)
    print(len(data), 'bytes', struct.unpack('<12I', data[:48]))
