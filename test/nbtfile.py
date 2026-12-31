# An NBT reader and writer for the tests, apart from nbt.s. A value is (type letter, content): b h i l f d numbers, B I J
# arrays, s text, L list, C dict. Text is Java's modified UTF-8, so a pair of surrogates stands for one character.
import struct
def untext(b): return b.decode('utf-8', 'surrogatepass').encode('utf-16', 'surrogatepass').decode('utf-16')
def totext(s):
    u = s.encode('utf-16-be'); return b''.join(chr(u[i] << 8 | u[i+1]).encode('utf-8', 'surrogatepass') for i in range(0, len(u), 2))
def read(b):
    p = 0
    def take(f):
        nonlocal p
        v = struct.unpack_from('>' + f, b, p); p += struct.calcsize('>' + f); return v[0]
    def text():
        nonlocal p
        n = take('H'); s = b[p:p+n]; p += n; assert not any(c >= 0xf0 for c in s), s; return untext(s)
    def val(t):
        nonlocal p
        if t in (1, 2, 3, 4, 5, 6): return ('xbhilfd'[t], take('xbhiqfd'[t]))
        if t == 7: n = take('i'); v = b[p:p+n]; p += n; return ('B', v)
        if t == 8: return ('s', text())
        if t == 9: e = take('b'); n = take('i'); return ('L', [val(e) for _ in range(n)])
        if t == 10:
            d = {}
            while (k := take('b')): n = text(); assert n not in d, n; d[n] = val(k)
            return ('C', d)
        if t in (11, 12): n = take('i'); return ('IJ'[t-11], [take('iq'[t-11]) for _ in range(n)])
        raise ValueError(t)
    t = take('b'); text(); v = val(t); assert p == len(b), 'bytes behind the root'
    return v[1]
TAGS = {'b': 1, 'h': 2, 'i': 3, 'l': 4, 'f': 5, 'd': 6, 'B': 7, 's': 8, 'L': 9, 'C': 10, 'I': 11, 'J': 12}
def write(root):
    def text(s): s = totext(s); return struct.pack('>H', len(s)) + s
    def val(v):
        t, c = v
        if t in 'bhilfd': return struct.pack('>' + {'l': 'q'}.get(t, t), c)
        if t == 'B': return struct.pack('>i', len(c)) + c
        if t == 's': return text(c)
        if t == 'L': return struct.pack('>bi', TAGS[c[0][0]] if c else 0, len(c)) + b''.join(map(val, c))
        if t == 'C': return b''.join(bytes([TAGS[e[0]]]) + text(k) + val(e) for k, e in c.items()) + b'\0'
        return struct.pack('>i%d%s' % (len(c), 'iq'['IJ'.index(t)]), len(c), *c)
    return b'\n\0\0' + val(('C', root))
