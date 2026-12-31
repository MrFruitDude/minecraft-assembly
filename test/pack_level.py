"""For test/t_func.s: a level.dat whose DataPacks has the zip "two" off, an experiment on and one off.  pack_level.py FILE"""
import gzip, struct, sys


def name(s): return struct.pack('>H', len(s)) + s.encode()
def strings(key, *v): return b'\x09' + name(key) + b'\x08' + struct.pack('>i', len(v)) + b''.join(map(name, v))


packs = b'\x0a' + name('DataPacks') + strings('Enabled', 'vanilla', 'file/own', 'trade_rebalance', 'file/gone') + strings('Disabled', 'file/two.zip', 'redstone_experiments') + b'\0'
version = b'\x03' + name('version') + struct.pack('>i', 19133) + b'\x04' + name('Time') + bytes(8)
version += b'\x0a' + name('WorldGenSettings') + b'\x04' + name('seed') + bytes(8) + b'\0'
open(sys.argv[1], 'wb').write(gzip.compress(b'\x0a' + name('') + b'\x0a' + name('Data') + version + packs + b'\0\0'))
