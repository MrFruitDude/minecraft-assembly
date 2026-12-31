"""Expected flight of a thrown ender eye for test/t_itemuse.s (Teye*): prints its tables:
pitch, drops; then for ticks 2, 40, 80, 81 the tick, position and velocity; then the item's velocity or the event's block.
A transcription of EyeOfEnder in horizon-client/src/game/world/end.rs (signalTo in throw_ender_eye, update_delta,
tick_eyes) and of java.util.Random, independent of src/itemuse.s. Run: python3 test/t_itemuse_eye_ref.py"""
import math, struct
f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]
b64 = lambda x: '0x%016x' % struct.unpack('<Q', struct.pack('<d', x))[0]
b32 = lambda x: '0x%08x' % struct.unpack('<I', struct.pack('<f', x))[0]
M = (1 << 48) - 1
class R:
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & M
    def next(s, n):
        s.s = (s.s * 0x5DEECE66D + 11) & M
        return s.s >> (48 - n)
    def bound(s, n):                    # not for powers of two
        while True:
            u = s.next(31); r = u % n
            if u - r + n - 1 < 1 << 31: return r
    def flt(s): return f32(s.next(24) / (1 << 24))
    def dbl(s): return ((s.next(26) << 27) + s.next(27)) / (1 << 53)
def throw(name, seed, tx, tz, feet=(8.5, 64.0, 8.5)):
    r = R(seed)
    p = [feet[0], feet[1] + f32(1.8) * 0.5, feet[2]]
    dx, dz = tx - p[0], tz - p[2]
    h = math.sqrt(dx * dx + dz * dz)
    t = [p[0] + dx / h * 12.0, p[1] + 8.0, p[2] + dz / h * 12.0] if h > 12.0 else [float(tx), 0.0, float(tz)]
    live = r.bound(5) > 0
    pitch = f32(f32(0.33) + f32(r.flt() * f32(f32(0.5) - f32(0.33))))
    v = [0.0, 0.0, 0.0]
    rows = []
    for tick in range(1, 82):
        n = [p[i] + v[i] for i in range(3)]
        hx, hz = t[0] - n[0], t[2] - n[2]
        ln = math.sqrt(hx * hx + hz * hz)
        old = math.sqrt(v[0] * v[0] + v[2] * v[2])
        want, y = old + 0.0025 * (ln - old), v[1]
        if ln < 1.0: want *= 0.8; y *= 0.8
        up = 1.0 if n[1] - v[1] < t[1] else -1.0
        v = [hx * (want / ln), y + (up - y) * 0.015, hz * (want / ln)]
        p = n
        if tick in (2, 40, 80, 81): rows.append((tick, p, v, ln))
    print('; %s: seed %d, corner %d %d, %s, %s' % (name, seed, tx, tz, 'drops' if live else 'shatters',
        'nearest %.2f' % rows[-1][3]))
    print('%s:' % name)
    print('    .quad %s, %s' % (b32(pitch), int(live)))
    for tick, q, w, _ in rows:
        print('    .quad %-3d, %s' % (tick, ', '.join(map(b64, q))))
        print('    .quad      %s        ; at %.3f %.3f %.3f' % (', '.join(map(b64, w)), *q))
    if live:
        a = r.dbl() * 0.2 - 0.1; c = r.dbl() * 0.2 - 0.1
        print('    .quad %s, %s, %s ; the item: %.4f %.4f' % (b64(a), b64(0.2), b64(c), a, c))
    else:
        print('    .quad %d, %d, %d ; event 2003' % tuple(math.floor(x) for x in p))
throw('Teye_far', 1, -960, 1440)
throw('Teye_near', 2, 16, 16)
throw('Teye_west', next(s for s in range(3, 99) if R(s).bound(5) == 0), -1600, -32, (-3.25, 66.0, -1.75))
