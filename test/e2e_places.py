"""Finds a place for test/e2e_survival.py in a world the game has just made, whatever the generator put there: a
single tree with a trunk of five or more beside level ground, with soil over solid stone close by.
Reads the region files (the game saves a chunk as soon as it is made). Standard library only.
usage: e2e_places.py WORLD [X Z]     prints the nearest places to X Z"""
import glob, gzip, os, struct, sys, zlib

THIN = ('air', 'snow', 'short_grass', 'tall_grass', 'fern', 'large_fern', 'poppy', 'dandelion', 'cornflower', 'azure_bluet',
        'oxeye_daisy', 'allium', 'lily_of_the_valley', 'leaf_litter', 'bush', 'firefly_bush', 'brown_mushroom', 'red_mushroom',
        'orange_tulip', 'red_tulip', 'pink_tulip', 'white_tulip', 'blue_orchid', 'pink_petals', 'wildflowers')
WOODS = ('oak', 'birch', 'spruce', 'jungle', 'acacia', 'cherry')


def nbt(b):
    """The root compound of uncompressed NBT as dicts and lists"""
    num = {1: ('>b', 1), 2: ('>h', 2), 3: ('>i', 4), 4: ('>q', 8), 5: ('>f', 4), 6: ('>d', 8)}
    arr = {7: ('b', 1), 11: ('i', 4), 12: ('Q', 8)}
    p = 0

    def text():
        nonlocal p
        n = struct.unpack_from('>H', b, p)[0]
        v = b[p + 2:p + 2 + n].decode('utf8', 'replace'); p += 2 + n
        return v

    def value(t):
        nonlocal p
        if t in num:
            f, n = num[t]; v = struct.unpack_from(f, b, p)[0]; p += n
            return v
        if t in arr:
            c, w = arr[t]; n = struct.unpack_from('>i', b, p)[0]; p += 4
            v = struct.unpack_from('>%d%s' % (n, c), b, p); p += n * w
            return v
        if t == 8:
            return text()
        if t == 9:
            e = b[p]; n = struct.unpack_from('>i', b, p + 1)[0]; p += 5
            return [value(e) for _ in range(n)]
        if t != 10:
            raise ValueError('no NBT tag %d at %d' % (t, p))
        d = {}
        while b[p]:
            k = b[p]; p += 1
            n = text(); d[n] = value(k)
        p += 1
        return d
    t = b[0]; p = 1; text()
    return value(t)


class World:
    """Block names of a saved overworld, without `minecraft:`; None where nothing is saved"""
    def __init__(self, folder):
        self.at, self.done = {}, {}
        for f in glob.glob(os.path.join(folder, 'dimensions/minecraft/overworld/region/r.*.mca')):
            b = open(f, 'rb').read()
            _, rx, rz, _ = os.path.basename(f).split('.')
            for i in range(1024 if len(b) >= 8192 else 0):
                o = int.from_bytes(b[4 * i:4 * i + 3], 'big') * 4096
                if o:
                    self.at[int(rx) * 32 + i % 32, int(rz) * 32 + i // 32] = b, o

    def chunk(self, c):
        """-> {section y: 4096 names}"""
        if c not in self.done:
            self.done[c] = None
            if c in self.at:
                b, o = self.at[c]
                n, kind = struct.unpack_from('>IB', b, o)
                d = b[o + 5:o + 4 + n]
                d = nbt(zlib.decompress(d) if kind == 2 else gzip.decompress(d) if kind == 1 else d)
                if (d.get('Status') or d.get('status', '')).endswith('full'):
                    self.done[c] = {s['Y']: self.names(s['block_states']) for s in d['sections'] if 'block_states' in s}
        return self.done[c]

    @staticmethod
    def names(s):
        pal = [(e if isinstance(e, str) else e.get('Name') or e.get('id') or e['']).split('[')[0].split(':')[-1] for e in s['palette']]
        if 'data' not in s:
            return pal * 4096 if len(pal) == 1 else None
        bits = max(4, (len(pal) - 1).bit_length())
        per, mask = 64 // bits, (1 << bits) - 1
        return [pal[w >> k * bits & mask] for w in s['data'] for k in range(per)][:4096]

    def __call__(self, x, y, z):
        c = self.chunk((x >> 4, z >> 4))
        if c is None:
            return None
        s = c.get(y >> 4)
        return s[(y & 15) << 8 | (z & 15) << 4 | x & 15] if s else 'air'


def fits(w, x, y, z):
    """The tree with its foot at x, y, z -> the block where the player stands, or None"""
    log = w(x, y, z)
    if any(w(x, y + k, z) != log for k in range(5)) or w(x, y - 1, z) not in ('dirt', 'grass_block'):
        return None
    if any(str(w(x + a, y + k, z + b)).endswith('_log') for k in range(6) for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b):
        return None                                                 # two trees, a thick one, or one with branches
    if not any(str(w(x + 1, y + k, z)).endswith('_leaves') for k in (3, 4)):
        return None                                                 # the test wants some in the way
    free = lambda a, b, c: w(a, b, c) in THIN
    firm = lambda a, b, c: w(a, b, c) in ('grass_block', 'dirt', 'podzol', 'coarse_dirt', 'stone')
    for s in (y, y - 1):
        # between tree and player, where the player stands, and the three places for table, furnace and chest
        if not all(free(x + 2, s + k, z) and free(x + 3, s + k, z + b) and free(x + 4, s + k, z + b) for k in (0, 1) for b in (-1, 0, 1)):
            continue
        if not (firm(x + 2, s - 1, z) and all(firm(x + a, s - 1, z + b) and w(x + 4, s, z + b) == 'air' for a in (3, 4) for b in (-1, 0, 1))):
            continue
        if not (free(x + 1, y, z) and free(x + 1, y + 1, z) and (firm(x + 1, y - 1, z) or firm(x + 1, s - 1, z))):
            continue
        # the quarry: open sky up to 90 where the test looks from, soil, then stone without a cave, water or lava beside it
        a, c = x + 2, z - 3
        top = next((h for h in range(90, 40, -1) if not free(a, h, c)), None)
        if top is None or w(a, top, c) != 'grass_block' or abs(top + 1 - s) > 3:
            continue
        h = top
        while w(a, h, c) in ('grass_block', 'dirt'):
            h -= 1
        if h == top or not all(w(a, h - k, c) == 'stone' for k in range(11)):
            continue
        if any(w(a + i, h - k, c + j) in ('air', 'water', 'lava', 'cave_air', 'gravel', None) for i in (-1, 0, 1) for j in (-1, 0, 1) for k in range(1, 11)):
            continue
        if any(w(x + i, y + k, z + j) in ('water', 'lava') for k in range(-3, 9) for i in range(-10, 13) for j in range(-10, 11)):
            continue                                                # it would run over the place
        return a, s, z
    return None


def places(folder, x, z, enough=1):
    """[(tree, site, wood)], nearest chunks first"""
    w, found = World(folder), []
    for c in sorted(w.at, key=lambda c: (c[0] * 16 + 8 - x) ** 2 + (c[1] * 16 + 8 - z) ** 2):
        s = w.chunk(c)
        for y, names in sorted((s or {}).items()):
            if not 3 <= y <= 7 or not names:
                continue
            for i, n in enumerate(names):
                if n[-4:] == '_log' and n[:-4] in WOODS:
                    t = c[0] * 16 + i % 16, y * 16 + i // 256, c[1] * 16 + i // 16 % 16
                    if w(t[0], t[1] - 1, t[2]) != n:
                        site = fits(w, *t)
                        if site:
                            found.append((t, site, n[:-4]))
        if len(found) >= enough:
            break
    return found


if __name__ == '__main__':
    at = [int(float(v)) for v in sys.argv[2:4]] or [0, 0]
    for p in places(sys.argv[1], *at, enough=8):
        print(*p)
