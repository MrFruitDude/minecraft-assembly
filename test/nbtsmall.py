"""Small worlds for tests: dicts as NBT, with byte B, int I, long L, float, str, list and dict; and the generator settings that
decide what kind of world it is (names of the format only)"""
import gzip, os, struct
class B(int): pass                                        # tags: byte, int, long; str, dict, list, float
class I(int): pass
class L(int): pass
def s(t): b = t.encode(); return struct.pack('>H', len(b)) + b
def tid(v): return 1 if type(v) is B else 3 if type(v) is I else 4 if type(v) is L else 6 if type(v) is float else 8 if type(v) is str else 9 if type(v) is list else 10
def body(v):
    t = tid(v)
    if t == 1: return struct.pack('>b', v)
    if t == 3: return struct.pack('>i', v)
    if t == 4: return struct.pack('>q', v)
    if t == 6: return struct.pack('>d', v)
    if t == 8: return s(v)
    if t == 9: return struct.pack('>bi', tid(v[0]) if v else 0, len(v)) + b''.join(map(body, v))
    return b''.join(bytes([tid(x)]) + s(k) + body(x) for k, x in v.items()) + b'\0'
def dat(path, root):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'wb').write(root if type(root) is bytes else gzip.compress(b'\x0a\0\0' + body(root)))
def gen(settings='minecraft:overworld', source='minecraft:multi_noise', kind='minecraft:noise'):
    return {'minecraft:overworld': {'type': 'minecraft:overworld', 'generator': {'type': kind, 'settings': settings, 'biome_source': {'type': source}}},
            'minecraft:the_nether': {'type': 'minecraft:the_nether', 'generator': {'type': 'minecraft:noise', 'settings': 'minecraft:nether', 'biome_source': {'type': 'minecraft:multi_noise'}}}}
FLAT = {'minecraft:overworld': {'type': 'minecraft:overworld', 'generator': {'type': 'minecraft:flat', 'settings': {'biome': 'minecraft:plains', 'layers': [{'block': 'minecraft:stone', 'height': I(1)}]}}}}
