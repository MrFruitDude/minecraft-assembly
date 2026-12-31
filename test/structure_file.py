"""Structure files beside blkgame's unit test, read and written without any code of the game.
structure_file.py make WORLD    writes generated/old/structures/two.nbt as older games did: palettes, Name, Properties,
                                and bare.nbt: a chest without data
structure_file.py check WORLD   reads what the test saved: generated/my/structures/file.nbt. Exit 0 when it is right"""
import json, gzip, os, struct, sys


def text(s): b = s.encode(); return struct.pack('>H', len(b)) + b
def put(v):                                     # -> type, payload. A list takes the type of its first element
    if isinstance(v, bool): return 1, struct.pack('>b', v)
    if isinstance(v, int): return 3, struct.pack('>i', v)
    if isinstance(v, float): return 6, struct.pack('>d', v)
    if isinstance(v, str): return 8, text(v)
    if isinstance(v, list):
        e = [put(x) for x in v]
        return 9, struct.pack('>bi', e[0][0] if e else 0, len(e)) + b''.join(p for _, p in e)
    out = b''
    for k, x in v.items(): t, p = put(x); out += bytes([t]) + text(k) + p
    return 10, out + b'\0'


class Reader:
    def __init__(self, b): self.b, self.i = b, 0
    def n(self, f): v = struct.unpack_from('>' + f, self.b, self.i); self.i += struct.calcsize('>' + f); return v[0]
    def s(self): n = self.n('H'); self.i += n; return self.b[self.i - n:self.i].decode()
    def get(self, t):
        if t in (1, 2, 3, 4, 5, 6): return self.n('?bhiqfd'[t])
        if t == 8: return self.s()
        if t in (7, 11, 12): return [self.n({7: 'b', 11: 'i', 12: 'q'}[t]) for _ in range(self.n('i'))]
        if t == 9: e = self.n('b'); return [self.get(e) for _ in range(self.n('i'))]
        out = {}
        while True:
            t = self.n('b')
            if t == 0: return out
            k = self.s(); out[k] = self.get(t)


def make(world):
    d = os.path.join(world, 'generated/old/structures'); os.makedirs(d, exist_ok=True)
    stairs = {'Name': 'minecraft:oak_stairs', 'Properties': {'facing': 'west', 'half': 'top', 'bogus': '1'}}
    root = {'size': [3, 1, 1], 'entities': [], 'DataVersion': 3955,
            'blocks': [{'pos': [2, 0, 0], 'state': 1}, {'pos': [1, 0, 0], 'state': 7}, {'pos': [0, 0, 0], 'state': 0}],
            'palettes': [[{'Name': 'minecraft:gold_block'}, stairs], [{'Name': 'minecraft:diamond_block'}, stairs]]}
    with open(os.path.join(d, 'two.nbt'), 'wb') as f: f.write(gzip.compress(b'\x0a\0\0' + put(root)[1]))
    root = {'size': [1, 1, 1], 'entities': [], 'DataVersion': 5141, 'blocks': [{'pos': [0, 0, 0], 'state': 0}],
            'palette': [{'id': 'minecraft:chest', 'properties': {'facing': 'east'}}]}
    with open(os.path.join(d, 'bare.nbt'), 'wb') as f: f.write(gzip.compress(b'\x0a\0\0' + put(root)[1]))
    # data packs with configurations of trial spawners: b comes after a, so of the same id its file counts
    def pack(name, files):
        for path, v in [('pack.mcmeta', {'pack': {'description': '', 'min_format': 101, 'max_format': 101}})] + files:
            path = os.path.join(world, 'datapacks', name, path); os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, 'w') as f: f.write(v if isinstance(v, str) else json.dumps(v))
    def config(mob, ticks): return {'ticks_between_spawn': ticks, 'total_mobs': 3.0, 'spawn_potentials': [{'weight': 1, 'data': {'entity': {'id': mob}}}]}
    pack('a', [('data/own/trial_spawner/deep/one.json', config('minecraft:cow', 7)), ('data/own/trial_spawner/two.json', config('minecraft:cow', 7)),
               ('data/own/trial_spawner/bad.json', '[1]'),
               ('data/minecraft/trial_spawner/trial_chamber/breeze/normal.json', config('minecraft:pig', 9))])
    pack('b', [('data/own/trial_spawner/two.json', config('minecraft:chicken', 8))])


def check(world):
    raw = open(os.path.join(world, 'generated/my/structures/file.nbt'), 'rb').read(); bad = []
    def ok(what, v):
        if not v: bad.append(what); print('FAIL structure file: ' + what)
    ok('gzip', raw[:2] == b'\x1f\x8b'); r = Reader(gzip.decompress(raw))
    ok('a root compound without a name', (r.n('b'), r.s()) == (10, '')); t = r.get(10); ok('nothing after it', r.i == len(r.b))
    ok('its keys %s' % sorted(t), sorted(t) == ['DataVersion', 'blocks', 'entities', 'palette', 'size'])
    ok('version', t['DataVersion'] == 5141); ok('size', t['size'] == [3, 2, 2])
    cells = {tuple(b['pos']): (t['palette'][b['state']], b.get('nbt')) for b in t['blocks']}
    ok('eleven cells, no void', len(cells) == 11 and (2, 1, 1) not in cells)
    ok('a block', cells[0, 0, 0] == ({'id': 'minecraft:gold_block'}, None))
    st = cells[2, 0, 0][0]; ok('its properties %s' % st, st['id'] == 'minecraft:oak_stairs' and st['properties'] == {'facing': 'east', 'half': 'bottom', 'shape': 'straight', 'waterlogged': 'false'})
    n = cells[0, 0, 1][1]; ok('data without its place %s' % n, n['id'] == 'minecraft:barrel' and n['Items'][0]['count'] == 3 and not {'x', 'y', 'z'} & set(n))
    ok('that block last', t['blocks'][-1]['pos'] == [0, 0, 1])
    ok('each state once', len({str(p) for p in t['palette']}) == len(t['palette']))
    e = t['entities']; ok('one entity', len(e) == 1)
    ok('its place %s' % e[0]['pos'], e[0]['pos'] == [1.25, 0.0, 1.5] and e[0]['blockPos'] == [1, 0, 1])
    ok('its data', e[0]['nbt']['id'] == 'minecraft:armor_stand' and 'UUID' not in e[0]['nbt'])
    print('structure file: %d failures' % len(bad)); return 1 if bad else 0


if __name__ == '__main__': sys.exit(make(sys.argv[2]) if sys.argv[1] == 'make' else check(sys.argv[2]))
