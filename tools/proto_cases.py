# A world for test/t_proto.s from the unfinished chunks of another one, which is only read: proto_cases.py REGION_FOLDER OUT
# Every chunk is there as it was and, 320 chunks farther east, once more as a finished one, for the loader of those to read.
import glob, gzip, os, re, struct, sys, zlib
SRC, OUT = sys.argv[1:]; R = OUT + '/dimensions/minecraft/overworld/region'; os.makedirs(R); regions = {}; cases = []
def put(x, z, data, broken=False): regions.setdefault((x >> 5, z >> 5), {})[(x & 31) + (z & 31) * 32] = data if broken else zlib.compress(data, 1)
def status(d, new):
    m = re.search(rb'\x08\x00\x06[Ss]tatus(..)', d, re.S); n, = struct.unpack('>H', m[1]); return d[:m.end()-2] + struct.pack('>H', len(new)) + new.encode() + d[m.end()+n:]
def number(d, key, v): i = d.index(b'\x03\0' + bytes([len(key)]) + key.encode()) + 3 + len(key); assert d.count(b'\x03\0' + bytes([len(key)]) + key.encode()) == 1; return d[:i] + struct.pack('>i', v) + d[i+4:]
def case(x, z, kind, d=b''): cases.append(struct.pack('<iiiiI', x, z, kind, len(d) if kind else 0, zlib.crc32(d) if kind else 0))
found = []
for f in sorted(glob.glob(SRC + '/*.mca')):
    b = open(f, 'rb').read(); rx, rz = map(int, os.path.basename(f).split('.')[1:3])
    for i in range(1024 if len(b) >= 8192 else 0):
        o, = struct.unpack_from('>I', b, 4 * i)
        if not o: continue
        q = (o >> 8) * 4096; n, k = struct.unpack_from('>IB', b, q); d = b[q+5:q+4+n]; d = zlib.decompress(d) if k == 2 else gzip.decompress(d) if k == 1 else d
        m = re.search(rb'\x08\x00\x06[Ss]tatus\x00.minecraft:(\w+)', d, re.S); found.append((rx * 32 + i % 32, rz * 32 + i // 32, m[1].decode(), d))
n = {}
for x, z, s, d in found:
    kind = {'terrain': 1, 'features': 2}.get(s, 0); n[s] = n.get(s, 0) + 1
    if n[s] > (20 if s == 'full' else 150): continue
    put(x, z, d); case(x, z, kind, d)
    if kind: put(x + 320, z, number(status(d, 'minecraft:full'), 'xPos', x + 320))
base = next(d for x, z, s, d in found if s == 'features')
for j, (s, kind) in enumerate((('minecraft:empty', 0), ('minecraft:biomes', 0), ('minecraft:noise_biomes', 0), ('minecraft:terrain', 1), ('minecraft:initialize_light', 2), ('minecraft:light', 2), ('minecraft:spawn', 2), ('spawn', 2), ('terrain', 1), ('minecraft:nonsense', 0), ('other:features', 0))):
    d = number(number(status(base, s), 'xPos', 1000 + j), 'zPos', 0); put(1000 + j, 0, d); case(1000 + j, 0, kind, d); put(1320 + j, 0, number(status(d, 'minecraft:full'), 'xPos', 1320 + j))
d = number(number(number(base, 'xPos', 1020), 'zPos', 0), 'DataVersion', 1); put(1020, 0, d); case(1020, 0, 0)
put(1021, 0, zlib.compress(base)[:900], True); case(1021, 0, 0); put(1022, 0, base); case(1022, 0, 0)   # cut off; at another chunk's place
case(1023, 0, 0); case(5000, 5000, 0)                                                                  # not there: no record, no file
for (rx, rz), c in regions.items():
    head = bytearray(8192); body = b''
    for i, z in sorted(c.items()):
        p = struct.pack('>IB', len(z) + 1, 2) + z; p += bytes(-len(p) % 4096); struct.pack_into('>I', head, 4 * i, (2 + len(body) // 4096) << 8 | len(p) // 4096); body += p
    open(R + '/r.%d.%d.mca' % (rx, rz), 'wb').write(head + body)
open(OUT + '/cases', 'wb').write(b''.join(cases)); print(len(cases), 'cases, statuses found', n)
