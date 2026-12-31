#!/usr/bin/env python3
"""Players join a world that src/serve.s, servechunk.s and serveent.s have opened, on 127.0.0.1.

    python3 -B test/e2e_serve.py [build | PART...]

Builds test/t_serve.s with all modules of the game but main, starts it for each part and sends players written in Python
(test/serve_client.py). What they are told is compared with Horizon's recorded join of a LAN guest,
build/fixtures2/session_lan_stand.bin, and with rules read from horizon-client/src/lan.
SERVE_SRC: a folder that is looked at before src/, for a changed copy of a module.
"""
import bisect, collections, json, math, os, pathlib, random, re, struct, subprocess, sys, threading, time, traceback
from concurrent.futures import ThreadPoolExecutor
import serve_client as S
from serve_client import M, Reader, IDS, varint, string, check, nbt_json

ROOT, OUT = S.ROOT, S.ROOT / os.environ.get('SERVE_OUT', 'build/t_serve/run')
SRC = os.environ.get('SERVE_SRC')
LIBS = '-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics ' \
       '-framework AudioToolbox -framework Security'.split()
NAME = {v: k for k, v in IDS['play', 'c'].items()}


def build():
    mk = re.sub(r'\\\n', ' ', (ROOT / 'Makefile').read_text())
    mods = [m for m in re.search(r'^MODS := (.*)', mk, re.M).group(1).split() if m != 'main'] + ['rt']
    OUT.mkdir(parents=True, exist_ok=True)
    inc = max(p.stat().st_mtime for p in (ROOT / 'src/inc').iterdir())

    def one(job):
        path, obj = job
        if SRC and (ROOT / SRC / path.name).exists():
            path = ROOT / SRC / path.name
        if obj.exists() and obj.stat().st_mtime > max(path.stat().st_mtime, inc) and not path.stem.startswith(('serve', 't_serve')):
            return obj, None
        r = subprocess.run(['clang', '-arch', 'arm64', *(['-I', f'{SRC}/inc'] if SRC else []), '-I', 'src/inc', '-I', 'src', '-I', 'build/gen',
                            '-Wa,-defsym,HARNESS=1', '-c', path, '-o', f'{obj}.new'], capture_output=True, text=True, cwd=ROOT)
        if r.returncode:
            return obj, None if obj.exists() and not path.stem.startswith(('serve', 't_serve')) else f'{path}: {r.stderr[:800]}'
        os.replace(f'{obj}.new', obj)
        return obj, None
    jobs = [(ROOT / f'src/{m}.s', OUT / f'{m}.o') for m in dict.fromkeys(mods)] + \
           [(ROOT / f'test/{t}.s', OUT / f'{t}.o') for t in ('t_serve', 'harness', 'memdiff')]
    with ThreadPoolExecutor(4) as pool:
        done = list(pool.map(one, jobs))
    if any(e for _, e in done):
        sys.exit('\n'.join(e for _, e in done if e))
    r = subprocess.run(['clang', '-arch', 'arm64', *[o for o, _ in done], '-o', OUT / 'serve', f'-Wl,-map,{OUT}/serve.map', *LIBS], capture_output=True, text=True, cwd=ROOT)
    if r.returncode:
        sys.exit(r.stderr[-3000:])
    # the game itself
    main = ROOT / (SRC or 'src') / 'main.s'
    main = main if main.exists() else ROOT / 'src/main.s'
    e = one((main, OUT / 'main.o'))[1]
    r = subprocess.run(['clang', '-arch', 'arm64', OUT / 'main.o', *[o for o, _ in done if o.stem not in ('t_serve', 'harness', 'memdiff')],
                        '-o', OUT / 'game', *LIBS], capture_output=True, text=True, cwd=ROOT)
    if e or r.returncode:
        sys.exit(e or r.stderr[-3000:])


class Host:
    """the game that has opened its world"""
    def __init__(self, seconds=60):
        self.p = subprocess.Popen([OUT / 'serve', str(seconds)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
        self.lines, self.new, self.bad = [], threading.Condition(), []
        threading.Thread(target=self.read, daemon=True).start()
        self.port = int(self.wait('port ').split()[1])

    def read(self):
        for line in self.p.stdout:
            with self.new:
                self.lines.append(line.rstrip('\n'))
                if line.startswith('FAIL'):
                    self.bad.append(line.rstrip('\n'))
                self.new.notify_all()
        with self.new:
            self.lines.append(f'ended {self.p.wait()}')
            self.new.notify_all()

    def wait(self, start, seconds=10):
        """the next line that begins so; earlier ones are dropped"""
        end = time.time() + seconds
        with self.new:
            while True:
                while self.lines:
                    line = self.lines.pop(0)
                    if line.startswith(start):
                        return line
                    if line.startswith('ended'):
                        self.lines.append(line)
                        raise RuntimeError('the host ' + line)
                if not self.new.wait(end - time.time()) and time.time() > end:
                    raise RuntimeError(f'the host did not say "{start}"')

    def do(self, line, answer=None):
        self.p.stdin.write(line + '\n')
        self.p.stdin.flush()
        return self.wait(answer) if answer else None

    def __enter__(self):
        return self

    def __exit__(self, *_):
        try:
            self.do('quit')
            self.p.wait(5)
        except (OSError, subprocess.TimeoutExpired):
            self.p.kill()
            self.p.wait()
        if self.p.returncode:
            check('the host exited cleanly', False, self.p.returncode)
        if self.bad:
            check('the host has nothing to complain about', False, (len(self.bad), self.bad[0]))


class Guest(S.Client):
    """a player that answers as a client has to, in a thread of its own"""
    def __init__(self, host, name, view=7, answers=True, rate=20.0):
        super().__init__(host.port)
        self.login(name)
        self.wants = view
        self.seen, self.cond, self.over, self.pos, self.answers = [], threading.Condition(), None, None, answers
        self.look, self.ground, self.teleports, self.rate, self.lock = [0.0, 0.0], 1, 0, rate, threading.Lock()
        self.configure()
        threading.Thread(target=self.listen, daemon=True).start()

    def info(self, listed=1, lang='de_de', view=None):
        super().info(listed, lang, self.wants if view is None else view)

    def tell(self, name, body=b''):
        with self.lock:
            self.send(name, body)

    def listen(self):
        self.sock.settimeout(30)
        try:
            while True:
                self.flush()
                ident, r = self.read()
                data = r.data[r.pos:]
                name = NAME[ident]
                if self.answers:
                    self.answer(name, r)
                with self.cond:
                    self.seen.append((time.time(), name, bytes(data)))
                    self.cond.notify_all()
        except Exception as e:                          # the end of the connection, whatever its kind
            with self.cond:
                self.over = f'{type(e).__name__} {e}'
                self.cond.notify_all()

    def answer(self, name, r):
        if name == 'player_position':
            ident = r.varint()
            self.pos = list(struct.unpack('>3d', r.take(24)))
            r.take(24)
            self.look = list(struct.unpack('>2f', r.take(8)))
            self.teleports += 1
            self.tell('accept_teleportation', varint(ident) + struct.pack('>3d2f', *self.pos, *self.look))
            if self.teleports == 1:
                self.tell('player_loaded')
        elif name == 'chunk_batch_finished':
            self.tell('chunk_batch_received', struct.pack('>f', self.rate))
        elif name == 'keep_alive':
            self.tell('keep_alive', r.take(8))

    def wait(self, name, count=1, seconds=8, since=0, that=lambda d: True):
        """the count-th packet of that name since number `since`"""
        end, at, n = time.time() + seconds, since, 0
        with self.cond:
            while True:
                while at < len(self.seen):
                    if self.seen[at][1] == name and that(self.seen[at][2]):
                        n += 1
                        if n == count:
                            return self.seen[at][2]
                    at += 1
                if self.over or time.time() > end:
                    raise RuntimeError(f'{self.name}: no {name} ({self.over}), but ' + ' '.join(f'{n}:{d[:90] if n == "disconnect" else d.hex()[:40]}' for _, n, d in self.seen[since:][-12:]))
                self.cond.wait(0.1)

    def move(self, x=None, y=None, z=None, yaw=None, pitch=None, ground=None, end=True):
        """one tick of a client that has moved so"""
        self.ground = self.ground if ground is None else ground
        if x is not None:
            self.pos = [x, y, z]
        if yaw is not None:
            self.look = [yaw, pitch]
        flags = bytes([self.ground])
        if x is not None and yaw is not None:
            self.tell('move_player_pos_rot', struct.pack('>3d2f', *self.pos, *self.look) + flags)
        elif x is not None:
            self.tell('move_player_pos', struct.pack('>3d', *self.pos) + flags)
        elif yaw is not None:
            self.tell('move_player_rot', struct.pack('>2f', *self.look) + flags)
        else:
            self.tell('move_player_status_only', flags)
        if end:
            self.tell('client_tick_end')

    def leave(self):
        self.sock.close()

    def count(self):
        with self.cond:
            return len(self.seen)

    def names(self, since=0):
        with self.cond:
            return [n for _, n, _ in self.seen[since:]]

    def kicked(self, seconds=8):
        return nbt_json(Reader(self.wait('disconnect', seconds=seconds)))


def recorded():
    return [(NAME[i], d) for state, i, d in S.recording() if state == 4]


def attributes(d):
    r, out = Reader(d), {}
    r.varint()
    for _ in range(r.varint()):
        k, v = r.varint(), r.take(8)
        out[k] = v, sorted((r.string(), r.take(8), r.take(1)) for _ in range(r.varint()))
    r.end()
    return out


def part_join():
    """what a guest is told, packet by packet beside the recording"""
    rec = recorded()
    rec = rec[:next(i for i, (n, _) in enumerate(rec) if n == 'chunk_batch_start')]
    with Host() as h:
        g = Guest(h, 'ReCorder')
        g.wait('chunk_batch_start')
        ours = [(n, d) for _, n, d in g.seen]
        ours = ours[:next(i for i, (n, _) in enumerate(ours) if n == 'chunk_batch_start')]
        # the recorded guest had recipes in its book, advancements, a waypoint and other players' things around it
        other = {'update_advancements', 'waypoint', 'keep_alive', 'ping', 'custom_payload'}
        a, b = [n for n, _ in ours if n not in other], [n for n, _ in rec if n not in other]
        print('  ours    ', ' '.join(a))
        print('  recorded', ' '.join(b))
        check('the order of the join', a == b[:len(a)] and len(a) > 20, [(i, x, y) for i, (x, y) in enumerate(zip(a, b)) if x != y][:3])
        mine, theirs = collections.defaultdict(list), collections.defaultdict(list)
        for n, d in ours:
            mine[n].append(d)
        for n, d in rec:
            theirs[n].append(d)
        me, he = varint(struct.unpack('>i', mine['login'][0][:4])[0]), varint(struct.unpack('>i', theirs['login'][0][:4])[0])
        other_name = Reader(theirs['player_info_update'][1][18:]).string()

        def usual(n, d, own, name, uuid):
            """the packet without what has to differ: his id, name and uuid, and the state of the world"""
            if n in ('login', 'entity_event'):
                return d[4:]
            if n == 'set_entity_data':
                assert d.startswith(own)
                return d[len(own):]
            if n == 'update_attributes':
                return attributes(d)
            if n == 'player_info_update':
                return d.replace(string(name), b'NAME').replace(uuid, b'UUID')
            if n == 'set_time':                         # game time, clocks: {id, varlong ticks, f32 part, f32 rate}
                r = Reader(d)
                r.take(8)
                clocks = [(r.varint(), r.varint() and 0, r.take(8)) for _ in range(r.varint())]
                r.end()
                return clocks
            if n in ('player_position', 'set_default_spawn_position'):
                return d.replace(struct.pack('>d', 65), struct.pack('>d', 64)).replace(b'\0\x41', b'\0\x40')
            return d
        gaps = {'update_recipes': b'\0\0', 'commands': b'\1\0\0\0'}           # PARITY-serve.md
        for n in dict.fromkeys(a):
            for i, (x, y) in enumerate(zip(mine[n], theirs[n])):
                if n in gaps:
                    check(f'{n}: empty', x == gaps[n], x.hex())
                else:
                    x, y = usual(n, x, me, 'ReCorder', g.profile[0]), usual(n, y, he, other_name, theirs['player_info_update'][1][2:18])
                    check(f'{n} {i} as recorded', x == y, (x, y))
        g.leave()


# ---------------------------------------------------------------- chunks, read as horizon-protocol/src/chunk.rs has them
def longs(r, bits, n):
    per, out = 64 // bits, []
    mask = (1 << bits) - 1
    for v in struct.unpack(f'>{-(-n // per)}Q', r.take(-(-n // per) * 8)):
        out += [v >> k * bits & mask for k in range(per)]
    return out[:n]


def paletted(r, blocks, wide):
    bits = r.take(1)[0]
    if bits == 0:
        return [r.varint()] * 4096
    if bits > 8:
        return longs(r, wide, 4096)
    bits = max(bits, 4) if blocks else bits
    names = [r.varint() for _ in range(r.varint())]
    return [names[i] for i in longs(r, bits, 4096)]


class Chunk:
    WIDE = [16, 7]          # bits of a state and a biome without a palette; the recording tells whether they are right

    def __init__(self, data):
        r = Reader(data)
        self.x, self.z = struct.unpack('>2i', r.take(8))
        self.heights = {}
        for _ in range(r.varint()):
            k, n = r.varint(), r.varint()
            self.heights[k] = longs(Reader(r.take(n * 8)), 9, 256)
        b = Reader(r.take(r.varint()))
        self.counts, self.states, self.biomes = [], [], []
        for _ in range(24):
            self.counts.append(struct.unpack('>2h', b.take(4)))
            self.states += paletted(b, True, self.WIDE[0])
            self.biomes += paletted(b, False, self.WIDE[1])
        b.end()
        self.entities = {}
        for _ in range(r.varint()):
            xz, y, kind = struct.unpack('>Bh', r.take(3)) + (r.varint(),)
            self.entities[xz >> 4, y, xz & 15] = kind, nbt(r)
        self.light = lights(r)


def lights(r):
    masks = [int.from_bytes(r.take(r.varint()), 'little') for _ in range(4)]
    both = []
    for k in (0, 1):
        layers, some, none = {}, masks[k], masks[k + 2]
        n = r.varint()
        for i in range(26):
            if some >> i & 1:
                size = r.varint()
                layers[i] = r.take(size)
                n -= size == 2048
            elif none >> i & 1:
                layers[i] = bytes(2048)
        check('as many layers as the mask says', n == 0)
        both.append(layers)
    r.end()
    return both


def nbt(r, kind=None):
    """a value as horizon-protocol/src/buf.rs Reader::nbt reads it"""
    kind = r.take(1)[0] if kind is None else kind
    if kind == 0:
        return None
    if kind in (1, 2, 3, 4, 5, 6):
        f = ' bhiqfd'[kind]
        return struct.unpack('>' + f, r.take(struct.calcsize('>' + f)))[0]
    if kind == 8:
        return r.take(struct.unpack('>H', r.take(2))[0]).decode()
    if kind in (7, 11, 12):
        n, f = struct.unpack('>i', r.take(4))[0], {7: 'b', 11: 'i', 12: 'q'}[kind]
        return list(struct.unpack(f'>{n}{f}', r.take(n * struct.calcsize('>' + f))))
    if kind == 9:
        of = r.take(1)[0]
        return [nbt(r, of) for _ in range(struct.unpack('>i', r.take(4))[0])]
    out = {}
    while (k := r.take(1)[0]):
        name = r.take(struct.unpack('>H', r.take(2))[0]).decode()
        out[name] = nbt(r, k)
    return out


def dump(h, cx, cz):
    """the chunk as the host has it: states, and light as (sky, block) per cell"""
    f = OUT / f'chunk{os.getpid()}.bin'
    h.do(f'chunk {cx} {cz} {f}', 'written')
    d = f.read_bytes()
    f.unlink()
    n = 384 * 256
    return struct.unpack(f'<{n}H', d[:2 * n]), d[2 * n:3 * n]


def nibbles(layer):
    return [v for b in layer for v in (b & 15, b >> 4)]


def block_pos(d):
    v = struct.unpack('>q', d[:8])[0]
    return v >> 38, (v & 0xfff) - ((v & 0x800) << 1), ((v >> 12 & 0x3ffffff) ^ 0x2000000) - 0x2000000


def part_chunks():
    """what a guest receives beside what the host has, decoded by the code above; the same code reads Horizon's own"""
    theirs = [Chunk(d) for n, d in recorded() if n == 'level_chunk_with_light']
    check("Horizon's chunks are read to their last byte", len(theirs) > 200, len(theirs))
    check('... every layer of height, light and biome has its size', all(max(c.biomes) < 128 and set(c.heights) == {1, 4, 5} for c in theirs))
    build_ = ['setblock 3 64 3 oak_sign[rotation=4]{front_text:{messages:["one","two","",""]}}', 'setblock 4 64 3 chest', 'setblock 5 66 5 oak_leaves[persistent=true]',
              'setblock 7 63 7 water', 'setblock 9 64 9 torch', 'setblock 1 200 1 glowstone', 'setblock 15 -64 15 bedrock', 'setblock 0 319 15 stone',
              'fill 18 64 2 22 68 6 oak_stairs[facing=west,half=top]', 'setblock 20 70 4 skeleton_skull', 'setblock -3 63 -3 lava']
    kinds = 'stone granite andesite diorite oak_log[axis=x] birch_planks dirt podzol clay tnt bookshelf obsidian ice pumpkin melon sponge cobweb glass'.split()
    build_ += [f'setblock {i % 16 - 16} {80 + i // 16} 3 {k}' for i, k in enumerate(kinds)]
    with Host() as h:
        for line in build_:
            h.do('/' + line, 'host ')
        time.sleep(0.2)
        g = Guest(h, 'Looker')
        want = 13 * 13
        g.wait('level_chunk_with_light', want, 20)
        time.sleep(0.3)
        got = [Chunk(d) for _, n, d in g.seen if n == 'level_chunk_with_light']
        at = {(c.x, c.z): c for c in got}
        check('every chunk that is there comes once', len(got) == len(at) == want, (len(got), len(at)))
        first = [max(abs(c.x), abs(c.z)) for c in got]
        check('the nearest first', first[0] == 0 and first[:9] == sorted(first[:9]) and first[-1] == 6, first[:20])
        for cx, cz in ((0, 0), (1, 0), (-1, 0), (-1, -1), (3, -2), (-6, 6)):
            c, (states, light) = at[cx, cz], dump(h, cx, cz)
            check(f'chunk {cx} {cz}: states', c.states == list(states), sum(a != b for a, b in zip(c.states, states)))
            for k, name in ((0, 'sky'), (1, 'block')):
                layers = c.light[k]
                wrong = [i for i, l in layers.items() if 1 <= i <= 24 and nibbles(l) != [(v >> 4 if k == 0 else v & 15) for v in light[(i - 1) * 4096:i * 4096]]]
                check(f'chunk {cx} {cz}: {name} light', not wrong and len(layers) >= 3, (sorted(layers), wrong))
            air = [sum(1 for v in states[i * 4096:i * 4096 + 4096] if v) for i in range(24)]
            check(f'chunk {cx} {cz}: blocks counted', [a for a, _ in c.counts] == air, (c.counts, air))
            check(f'chunk {cx} {cz}: one biome all over', len(set(c.biomes)) >= 1 and max(c.biomes) < 128)
        c = at[0, 0]
        for (x, z), (top, motion, leaves), what in (((0, 0), (128, 128, 128), 'stone'), ((5, 5), (131, 131, 128), 'leaves'), ((7, 7), (128, 128, 128), 'water'),
                                                    ((9, 9), (129, 128, 128), 'a torch'), ((1, 1), (265, 265, 265), 'high up'), ((0, 15), (384, 384, 384), 'the highest')):
            i = z * 16 + x
            check(f'heights over {what}', (c.heights[1][i], c.heights[4][i], c.heights[5][i]) == (top, motion, leaves), [c.heights[k][i] for k in (1, 4, 5)])
        check('the water is counted', c.counts[7] == (1024, 1), c.counts[7])
        sign = c.entities.get((3, 64, 3))
        check('the sign and its text', sign and sign[1] and sign[1]['front_text']['messages'][:2] == ['one', 'two'], c.entities)
        check('the chest, which tells nothing', c.entities.get((4, 64, 3), (0, 1))[1] in (None, {}), c.entities)
        check('the skull', (4, 70, 4) in at[1, 0].entities, at[1, 0].entities)
        batches = [n for _, n, _ in g.seen if n.startswith('chunk_batch')]
        check('batches open and close', batches[::2] == ['chunk_batch_start'] * (len(batches) // 2) and batches[1::2] == ['chunk_batch_finished'] * (len(batches) // 2), batches)

        # what changes
        n = g.count()
        h.do('/setblock 2 64 2 stone', 'host ')
        d = g.wait('block_update', since=n)
        check('one block', block_pos(d) == (2, 64, 2) and Reader(d[8:]).varint() == 1, (block_pos(d), d.hex()))
        n = g.count()
        h.do('/fill 0 90 0 3 90 3 glass', 'host ')
        d = Reader(g.wait('section_blocks_update', since=n))
        v = struct.unpack('>q', d.take(8))[0]
        cells = [d.varint() for _ in range(d.varint())]
        states, _ = dump(h, 0, 0)
        told = sorted((c >> 8 & 15, c & 15, c >> 4 & 15) for c in cells)
        check('sixteen blocks in one packet', told == sorted((x, 10, z) for x in range(4) for z in range(4)) and (v >> 42, v & 0xfffff, v >> 20 & 0x3fffff) == (0, 5, 0), (hex(v), told))
        check('... with their state', {c >> 12 for c in cells} == {states[(90 + 64) << 8]}, {c >> 12 for c in cells})
        n = g.count()
        h.do('/setblock 6 64 3 oak_sign{front_text:{messages:["new","","",""]}}', 'host ')
        d = g.wait('block_entity_data', since=n)
        r = Reader(d[8:])
        r.varint()
        check("a new sign's text comes after it", block_pos(d) == (6, 64, 3) and nbt(r)['front_text']['messages'][0] == 'new' and
              g.names(n).index('block_update') < g.names(n).index('block_entity_data'), g.names(n))
        # light: told where the guest cannot work it out, at the edge of what he has, and nowhere else
        n = g.count()
        h.do('/setblock 40 70 4 glowstone', 'host ')
        h.do('/setblock 104 70 4 glowstone', 'host ')
        time.sleep(0.4)
        told = {edge(d)[0]: edge(d)[1] for _, k, d in g.seen[n:] if k == 'light_update'}
        check('light at the edge only', told and all(max(abs(x), abs(z)) == 6 for x, z in told) and (6, 0) in told, sorted(told))
        for (x, z), both in told.items():
            light = dump(h, x, z)[1]
            wrong = [(k, i) for k in (0, 1) for i, l in both[k].items() if nibbles(l) != [(v >> 4 if k == 0 else v & 15) for v in light[(i - 1) * 4096:i * 4096]]]
            check(f'the light of chunk {x} {z}', not wrong and both[1], wrong)
        g.leave()


def part_data():
    """what is told of the things in blocks: chunks.rs entity_tag, name by name, and nothing a guest may not know"""
    secret = 'LootTable:"minecraft:chests/simple_dungeon",LootTableSeed:7L'
    apple = '{Slot:0b,id:"minecraft:apple",count:1}'
    rows = [                                            # block, its data, the names told in the chunk (None = nothing)
        ('spawner', 'SpawnData:{entity:{id:"minecraft:pig"}},SpawnPotentials:[{weight:1,data:{entity:{id:"minecraft:cow"}}}]',
         {'SpawnData', 'Delay', 'MinSpawnDelay', 'MaxSpawnDelay', 'SpawnCount', 'MaxNearbyEntities', 'RequiredPlayerRange', 'SpawnRange'}),
        ('suspicious_sand', secret, None),
        ('suspicious_gravel', 'item:{id:"minecraft:emerald",count:1}', {'item'}),
        ('oak_shelf', f'Items:[{apple}],align_items_to_bottom:1b', {'Items', 'align_items_to_bottom'}),
        ('white_banner', 'patterns:[{pattern:"minecraft:cross",color:"red"}]', {'patterns'}),
        ('vault', 'server_data:{rewarded_players:[[I;1,2,3,4]]},shared_data:{display_item:{id:"minecraft:apple",count:1}}', {'shared_data'}),
        ('trial_spawner[trial_spawner_state=inactive]', 'spawn_data:{entity:{id:"minecraft:breeze"}},registered_players:[[I;1,2,3,4]]', {'spawn_data'}),
        ('trial_spawner[trial_spawner_state=inactive]', 'registered_players:[[I;1,2,3,4]]', None),
        ('player_head', 'profile:{name:"Somebody"}', {'profile'}),
        ('beacon', 'primary_effect:"minecraft:speed",lock:{}', {'primary_effect', 'Levels'}),
        ('end_gateway', 'Age:150L,exit_portal:[I;8,100,0]', {'Age', 'exit_portal'}),
        ('conduit', 'Target:[I;1,2,3,4]', {'Target'}),
        ('campfire[lit=false]', f'Items:[{apple}],CookingTimes:[I;5,0,0,0]', {'Items'}),
        ('decorated_pot', 'sherds:["minecraft:angler_pottery_sherd","minecraft:brick","minecraft:brick","minecraft:brick"]', {'sherds'}),
        ('chest', f'Items:[{apple}]', None),
        ('barrel', secret, None),
        ('jukebox', 'RecordItem:{id:"minecraft:music_disc_cat",count:1}', None),
        ('furnace', f'Items:[{apple}]', None),
        ('command_block', 'Command:"say secret"', None),
        ('creaking_heart', '', None),
        ('oak_sign', 'front_text:{messages:["a","b","",""]}', {'front_text', 'back_text', 'is_waxed'}),
        ('structure_block', 'name:"minecraft:here"', {'name'}),
        ('jigsaw', 'pool:"minecraft:empty"', {'pool'}),
    ]
    where = {i: (1 + 2 * (i % 7), 64, 1 + 2 * (i // 7)) for i in range(len(rows))}
    with Host(60) as h:
        for i, (block, data, _) in enumerate(rows):
            said = h.do('/setblock %d %d %d minecraft:%s{%s}' % (*where[i], block, data), 'host ')
            check(f'{block} is set', 'Changed' in said, said)
        time.sleep(0.2)
        g = Guest(h, 'Looker')
        g.wait('level_chunk_with_light', 169, 20)
        c = next(c for c in (Chunk(d) for _, n, d in g.seen if n == 'level_chunk_with_light') if (c.x, c.z) == (0, 0))
        def fits(got, want):
            return not got if want is None else got is not None and (set(got) == want or want <= set(got) and block in ('structure_block', 'jigsaw', 'white_banner') and not {'id', 'x', 'y', 'z', 'keepPacked'} & set(got))
        for i, (block, data, want) in enumerate(rows):
            x, y, z = where[i]
            told_ = c.entities.get((x, y, z), (0, 'not there'))[1]
            check(f'{block}{{{data[:30]}}} in the chunk', fits(told_, want), told_)

        # as single packets, when it is set and when only the data is another
        def packets(since, but=()):
            out = []
            for _, d in l_told(g, 'block_entity_data', since):
                r = Reader(d[8:])
                r.varint()
                out.append((block_pos(d), nbt(r)))
                r.end()
            return out
        def after(line, say='host '):
            n = g.count()
            said = h.do(line, say)
            time.sleep(0.25)
            return packets(n), said, g.names(n)
        at = where[12]
        got, said, _ = after('/data merge block %d %d %d {Items:[{Slot:1b,id:"minecraft:potato",count:1}]}' % at)
        got = [p for p in got if p[0] == at]            # the trial spawners choose their mobs meanwhile
        check('another thing on the campfire is told', len(got) == 1 and set(got[0][1]) == {'Items'} and 'potato' in str(got[0][1]), (got, said))
        got, said, _ = after('/data merge block %d %d %d {CookingTimes:[I;9,9,9,9]}' % at)
        check('how long it cooks is not', at not in [p for p, _ in got], (got, said))
        got, said, _ = after('/data merge block %d %d %d {Items:[]}' % where[14])
        check('what is in the chest neither', not got, (got, said))
        got, said, _ = after('/data merge block %d %d %d {LootTableSeed:8L}' % where[1])
        check('nor what the sand hides', all(not t for _, t in got), (got, said))
        got, said, _ = after('/data merge block %d %d %d {spawn_data:{entity:{id:"minecraft:slime"}}}' % where[6])
        check('the trial spawner has another mob', len(got) == 1 and set(got[0][1]) == {'spawn_data'} and 'slime' in str(got), (got, said))
        h.do('/gamemode survival @s', 'host ')            # a spawner only sees those who can die
        got, said, _ = after('/setblock 1 70 1 minecraft:trial_spawner[trial_spawner_state=active]{next_mob_spawns_at:123456789L,registered_players:[[I;1,2,3,4]],spawn_data:{entity:{id:"minecraft:pig"}}}')
        check('an active one says when the next comes', got and 'next_mob_spawns_at' in got[0][1], (got, said))
        got, said, _ = after('/setblock 3 70 1 minecraft:conduit')
        check('an empty compound is sent on its own', got == [((3, 70, 1), {})], (got, said))
        got, said, _ = after('/setblock 5 70 1 minecraft:chest')
        check('a chest has nothing to say', not got, (got, said))
        n = g.count()
        time.sleep(2)
        got = [p for p in packets(n) if p[0] not in ((1, 70, 1),)]
        check('and then it is quiet', not got, got)


def edge(d):
    r = Reader(d)
    return (signed(r.varint()), signed(r.varint())), lights(r)


def signed(v):
    return v - (1 << 32) if v >> 31 else v


def look(h, n=0):
    w = h.do(f'look {n}', 'guest ').split()
    return {'pos': [float(v) for v in w[1:4]], 'look': [float(v) for v in w[4:6]], 'body': float(w[7]), 'flags': int(w[9]), 'float': int(w[11])}


def steps(g, to, size=0.2):
    """walks there on the ground, a tick for each step"""
    a = list(g.pos)
    n = max(1, math.ceil(math.dist(a, to) / size))
    for i in range(1, n + 1):
        g.move(*[p + (q - p) * i / n for p, q in zip(a, to)])
        time.sleep(0.05)


def part_move():
    """walking, and what the rules of hub.rs move_player do to a player who does not walk"""
    with Host() as h:
        h.do('/fill 6 64 -3 6 66 3 stone', 'host ')
        h.do('/setblock 1 63 -4 air', 'host ')
        g = Guest(h, 'Walker')
        g.wait('level_chunk_with_light', 60)
        check('one teleport at the start', g.teleports == 1 and look(h)['pos'] == g.pos, (g.teleports, look(h), g.pos))
        steps(g, [2.123456789, 64.0, 1.987654321])
        time.sleep(0.15)
        there = look(h)
        check('the host has the place to the last digit', there['pos'] == g.pos, (there, g.pos))
        check('... and its body', there['body'] == g.pos[0], there)
        check('... without a correction', g.teleports == 1, g.teleports)
        g.move(yaw=123.5, pitch=-33.25)
        time.sleep(0.15)
        check('and the look', look(h)['look'] == [123.5, -33.25], look(h))

        old, n = list(g.pos), g.count()
        g.move(old[0] + 30, old[1], old[2])
        d = g.wait('player_position', since=n)
        check('thirty blocks at once: put back', list(struct.unpack('>3d', d[1:25])) == old, (d.hex(), old))
        time.sleep(0.15)
        check('... on both sides', look(h)['pos'] == g.pos == old, (look(h), g.pos))

        steps(g, [5.6, 64.0, 0.5])
        time.sleep(0.15)
        old, n = list(g.pos), g.count()
        check('up to the wall', look(h)['pos'] == old and g.teleports == 2, (look(h), old, g.teleports))
        g.move(7.6, 64.0, 0.5)
        d = g.wait('player_position', since=n)
        check('through the wall: put back', list(struct.unpack('>3d', d[1:25])) == old, (struct.unpack('>3d', d[1:25]), old))
        time.sleep(0.15)

        # a teleport nobody answers comes again after more than 20 ticks, and moves count for nothing until then
        g.answers, n = False, g.count()
        g.move(old[0] - 40, 64.0, 0.5)
        g.wait('player_position', since=n)
        t = time.time()
        g.pos = [old[0] - 0.5, 64.0, 0.5]
        g.move(*g.pos)
        time.sleep(0.15)
        check('not moved before the answer', look(h)['pos'] == old, look(h))
        while time.time() - t < 1.6:
            g.move(*g.pos)
            time.sleep(0.05)
        again = [(w, d) for w, name, d in g.seen[n:] if name == 'player_position']
        check('it comes again after a second', len(again) == 2 and 0.95 < again[1][0] - again[0][0] < 1.3, [w - t for w, _ in again])
        g.answers = True
        g.answer('player_position', Reader(again[-1][1]))
        time.sleep(0.15)
        steps(g, [3.5, 64.0, 0.5])
        time.sleep(0.15)
        check('then he walks on', look(h)['pos'] == [3.5, 64.0, 0.5], look(h))

        # the air: more than 80 ticks without falling is flying
        n = g.count()
        for i in range(1, 6):
            g.move(3.5, 64 + i * 0.4, 0.5, ground=0)
            time.sleep(0.05)
        for i in range(100):
            if g.over:
                break
            g.move(3.5, 66.0, 0.5, ground=0)
            time.sleep(0.05)
        why = g.kicked(2)
        check('who floats is sent away', why == {'translate': 'multiplayer.disconnect.flying'}, why)

        g = Guest(h, 'Broken')
        g.wait('player_position')
        time.sleep(0.2)
        n = g.count()
        g.tell('move_player_pos', struct.pack('>3d', 0, math.inf, 0) + b'\1')
        d = g.wait('player_position', since=n)
        check('an endless place: put back', struct.unpack('>3d', d[1:25]) == (0.5, 64.0, 0.5), d.hex())
        time.sleep(0.2)
        g.tell('client_tick_end')
        g.tell('move_player_pos', struct.pack('>3d', math.nan, 64, 0) + b'\1')
        why = g.kicked()
        check('a place that is no number: sent away', why == {'translate': 'multiplayer.disconnect.invalid_player_movement'}, why)
        g.leave()
        check('the host is still well', h.do('say hello') is None and h.p.poll() is None)


def added(d):
    r = Reader(d)
    out = {'id': r.varint(), 'uuid': r.take(16), 'kind': r.varint(), 'pos': struct.unpack('>3d', r.take(24))}
    out['rest'] = r.rest()
    return out


def part_players():
    """two guests and the host see each other; the host's own packets as in the recording"""
    rec = recorded()
    one = next(d for n, d in rec if n == 'add_entity' and d[1:17] == HOST)
    with Host() as h:
        h.do('put -3.5 64 0.5 -90 0')
        time.sleep(0.3)
        a = Guest(h, 'Anna')
        d = a.wait('add_entity')
        mine, theirs = added(d), added(one)
        check('the host appears', mine['uuid'] == HOST and mine['kind'] == theirs['kind'] and mine['pos'] == (-3.5, 64.0, 0.5) and mine['rest'] == theirs['rest'], (mine, theirs))
        meta = next(d for n, d in rec if n == 'set_entity_data' and d[:1] == one[:1])
        check('... with the data of the recording', a.wait('set_entity_data', that=lambda d: d[0] == mine['id'])[1:] == meta[1:], (meta.hex(),))
        attr = attributes(next(d for n, d in rec if n == 'update_attributes' and d[:1] == one[:1]))
        ours = attributes(a.wait('update_attributes', that=lambda d: d[0] == mine['id']))
        check('... and its attributes', ours == attr, (ours, attr))
        b = Guest(h, 'Berta')
        n = a.count()
        d = a.wait('add_entity', 2)
        second = added(d)
        check('the first sees the second', second['uuid'] == b.profile[0] and second['kind'] == mine['kind'], second)
        info = [d for _, name, d in a.seen if name == 'player_info_update' and b.profile[0] in d]
        names = a.names()
        check('... whose name came before', info and names.index('add_entity') < len(names) and
              next(i for i, (_, k, d) in enumerate(a.seen) if k == 'player_info_update' and b.profile[0] in d) <
              next(i for i, (_, k, d) in enumerate(a.seen) if k == 'add_entity' and b.profile[0] in d), names[-12:])
        b.wait('add_entity', 2)
        seen = {added(d)['uuid'] for _, k, d in b.seen if k == 'add_entity'}
        check('the second sees the first and the host, not himself', seen == {HOST, a.profile[0]}, seen)
        joined = [nbt_json(Reader(d)) for _, k, d in a.seen if k == 'system_chat']
        check('the first reads that he came', any(j.get('translate') == 'multiplayer.player.joined' for j in joined), joined)

        # his steps, added up from what the first is told
        for g in (a, b):
            g.wait('level_chunk_with_light', 30)
        n = a.count()
        steps(b, [4.25, 64.0, -2.75])
        b.move(yaw=90.0, pitch=45.0)
        time.sleep(0.4)
        at, turned, head = list(second['pos']), None, None
        for _, k, d in a.seen:
            r = Reader(d)
            if k in ('move_entity_pos', 'move_entity_pos_rot', 'move_entity_rot') and r.varint() == second['id']:
                r.take(1)                               # on the ground, for the first two
                if k != 'move_entity_rot':
                    at = [p + q / 4096 for p, q in zip(at, struct.unpack('>3h', r.take(6)))]
                if k != 'move_entity_pos':
                    turned = tuple(r.take(2))
            elif k == 'entity_position_sync' and r.varint() == second['id']:
                r.take(1)
                at = struct.unpack('>3d', r.take(24))
            elif k == 'rotate_head' and Reader(d).varint() == second['id']:
                head = d[-1]
        check('the first sees him walk', max(abs(p - q) for p, q in zip(at, b.pos)) < 1 / 4096, (at, b.pos))
        check('... and look', turned == (64, 32) and head == 64, (turned, head))
        n = a.count()
        b.tell('player_input', b'\x20')
        d = a.wait('set_entity_data', since=n, that=lambda d: d[0] == second['id'])
        check('... and sneak', b'\x06' in d[1:2] or d[-1] == 255, d.hex())
        n = a.count()
        b.tell('punch')
        d = a.wait('swing_animation', since=n)
        swung = next(d for i, d in ((NAME[i], d) for s, i, d in S.recording('session_other_player') if s == 4) if i == 'swing_animation')
        check('... and swing his arm', d == varint(second['id']) + swung[2:], (d.hex(), swung.hex()))
        n = a.count()
        h.do('put -0.5 64 0.5 -90 0')
        time.sleep(0.3)
        told = [(k, d) for _, k, d in a.seen[n:] if k in ('move_entity_pos', 'entity_position_sync') and d[0] == mine['id'] and any(d[2:])]
        check('the host walks too, as a step or, off the ground, as a place', told and (told[0][1][1:] == b'\1' + struct.pack('>3h', 3 * 4096, 0, 0) if
              told[0][0] == 'move_entity_pos' else told[0][1][2:26] == struct.pack('>3d', -0.5, 64, 0.5)), told)

        # far away he is gone, near he is back
        n = a.count()
        b.leave()
        d = a.wait('remove_entities', since=n)
        check('gone when he leaves', d == b'\1' + varint(second['id']), d.hex())
        a.wait('system_chat', since=n)
        k = a.names(n)
        check('... in the order of the recording', [w for w in k if w in ('player_info_remove', 'remove_entities', 'system_chat')] [:3] ==
              ['player_info_remove', 'remove_entities', 'system_chat'], k)
        c = Guest(h, 'Berta')
        c.wait('level_chunk_with_light')
        d = a.wait('add_entity', since=n)
        check('and he can come again', added(d)['uuid'] == c.profile[0] and added(d)['id'] != second['id'], added(d))
        a.leave()
        c.leave()


HOST = bytes.fromhex('a5316c882c083763a815ea730b4e4b7f')


def said(d):
    r = Reader(d)
    r.varint()
    who = r.take(16)
    r.varint()
    assert r.take(1) == b'\0'
    text = r.string()
    r.take(16)
    assert r.take(3) == b'\0\0\0', d.hex()
    return who, text, r.varint(), nbt(r), r.take(1)


def part_chat():
    """talking, commands, leaving; names twice, a full house, closing"""
    chat = lambda t: string(t) + struct.pack('>2q', 1, 2) + b'\0' + b'\0' + bytes(3) + b'\0'
    rec = next(d for n, d in ((NAME[i], d) for s, i, d in S.recording('session_other_player') if s == 4) if n == 'player_chat')
    with Host() as h:
        a, b = Guest(h, 'Anna'), Guest(h, 'Berta')
        for g in (a, b):
            g.wait('chunk_batch_start')
        time.sleep(0.3)
        a.tell('chat', chat('hello <all> of "you"'))
        for g in (a, b):
            who, text, kind, name, _ = said(g.wait('player_chat'))
            check(f'{g.name} reads it', (who, text, kind) == (a.profile[0], 'hello <all> of "you"', said(rec)[2]), (who, text, kind, said(rec)))
            check('... under the name', set(name) == set(said(rec)[3]) and name['insertion'] == 'Anna', (name, said(rec)[3]))
        line = next(l for l in iter(lambda: h.wait('host '), None) if 'joined' not in l)
        check('the host reads it', line == 'host ffffff <Anna> hello <all> of "you"', line)
        h.do('say good evening')
        r = Reader(b.wait('disguised_chat'))
        check("the host's words", nbt(r) == 'good evening', r)
        n = b.count()
        b.tell('chat_command', string('gamemode creative'))
        t = nbt_json(Reader(b.wait('system_chat', since=n)))
        check('no commands for guests yet', 'command.unknown.command' in json.dumps(t), t)
        n = b.count()
        a.tell('chat', b'\6a\xe2\x82A\xff!' + chat('')[1:])      # buf.rs packet_strings_replace_malformed_utf8_like_java
        check('broken text is mended', said(b.wait('player_chat', since=n))[1] == 'a\ufffdA\ufffd!', b.names(n))
        for bad, why in (('a\nb', 'multiplayer.disconnect.illegal_characters'), ('a\u00a7b', 'multiplayer.disconnect.illegal_characters'), ('a\0b', 'multiplayer.disconnect.illegal_characters')):
            c = Guest(h, 'Carl')
            c.wait('chunk_batch_start')
            c.tell('chat', chat(bad))
            check(f'{bad!r}', c.kicked().get('translate') == why, c.over)
            c.leave()
            time.sleep(0.3)
        try:
            Guest(h, 'Host')
            check('nobody comes under the name of the host', False)
        except Exception as e:
            print('   name of the host:', str(e)[:150])
        try:
            twice = Guest(h, 'Anna')
            time.sleep(0.5)
            print('   the same name twice: old', a.over, 'new', twice.over)
            check('of two with one name the new one stays', a.kicked().get('translate') == 'multiplayer.disconnect.duplicate_login' and not twice.over, (a.over, twice.over))
        except Exception as e:
            print('   the same name twice:', str(e)[:200])
        n = b.count()
        h.do('close', 'closed')
        why = b.kicked()
        check('closing tells everybody', why == {'translate': 'multiplayer.disconnect.server_shutdown'}, why)
        port = int(h.do('open', 'port ').split()[1])
        h.port = port
        c = Guest(h, 'Dora')
        c.wait('chunk_batch_finished')
        check('and it can be opened again', True)
        c.leave()


def part_host():
    """the host's own variables before the guests, and after they have come, walked and gone"""
    with Host() as h:
        h.port = int(h.do('guests 1', 'port').split()[1])
        log = int(h.do('id minecraft:item minecraft:oak_log', 'id').split()[1])
        time.sleep(0.5)
        h.do('take!', 'taken')
        time.sleep(1.5)
        h.do('diff quiet', 'different')
        h.do('take', 'taken')
        a, b = Guest(h, 'Anna'), Guest(h, 'Berta')
        for g in (a, b):
            g.wait('level_chunk_with_light', 60)
        steps(a, [3.5, 64.0, 2.5])
        a.tell('player_loaded')
        for action, wait in ((0, 0.6), (2, 0.1)):               # he digs, and gives up: the world stays as it is
            a.tell('player_action', varint(action) + pack_pos(4, 63, 3) + b'\1' + varint(action))
            time.sleep(wait)
        b.wait('block_destruction')
        # his inventory: two creative slots, wood into the grid, planks out, hands change, a block is picked, another slot
        for slot in (36, 5):
            a.tell('set_creative_mode_slot', struct.pack('>h', slot) + varint(9) + varint(log) + b'\0\0')
        for slot, button in ((36, 0), (1, 1), (37, 0), (0, 0), (9, 0), (37, 0)):
            a.tell('container_click', varint(0) + varint(1) + struct.pack('>hb', slot, button) + varint(0) + varint(0) + b'\0')
        a.tell('container_close', varint(0))
        a.tell('player_action', varint(8) + pack_pos(0, 0, 0) + b'\0' + varint(0))
        a.tell('pick_item_from_block', pack_pos(4, 63, 3) + b'\0')
        a.tell('set_carried_item', struct.pack('>h', 3))
        a.wait('set_held_slot')
        time.sleep(0.2)
        check('he has made planks', '_planks' in str(listed(h, 'inv 0')), listed(h, 'inv 0'))
        a.leave()
        b.leave()
        time.sleep(0.6)
        h.do('diff guests', 'different')
    names, part, found = symbols(), None, collections.defaultdict(collections.Counter)
    for line in (ROOT / 'build/t_serve/changed.txt').read_text().splitlines():
        w = line.split()
        if w[0] == '=':
            part = w[1]
            continue
        at = int(w[0], 16)
        k = bisect.bisect_right(names, (at, chr(0x10ffff))) - 1
        found[part][f'{names[k][1]}+{at - names[k][0]}'] += int(w[1], 16)
    more = {k: v for k, v in found['guests'].items() if k not in found['quiet']}
    print('   while nobody was there', len(found['quiet']), 'with guests', len(found['guests']), 'only then', len(more))
    # the server's own, the lists of the world's entities, and what others only work with
    own = re.compile(r'(serve\.|servechunk\.|serveent\.|servenet\.|t_serve\.|_sn_|_srv_|_ent_g\+(104|296|300|304|312)|_lvl_main\+104|_lvl_sim_more|_spawn_ctx|vehicle\.veh_near|blockplace\.bp_stk)')
    bad = {k: v for k, v in more.items() if not own.match(k)}
    print('   the server\'s own:', ' '.join(sorted({k.split('+')[0] for k in more if own.match(k)})))
    check('nothing of the host has changed', len(found['guests']) > 40 and not bad, bad)


def part_far():
    """a guest who sees little walks away and back: chunks come and go, and so does the host"""
    def tracked(cx, cz, r, x, z):                       # hub.rs tracked, ChunkTrackingView
        a, b = max(abs(x - cx) - 2, 0), max(abs(z - cz) - 2, 0)
        return a * a + b * b < r * r

    def has(g):
        out, twice = set(), 0
        for _, k, d in g.seen:
            if k == 'level_chunk_with_light':
                c = struct.unpack('>2i', d[:8])
                twice += c in out
                out.add(c)
            elif k == 'forget_level_chunk':
                v = struct.unpack('>2i', d)             # ChunkPos is one long, z in its upper half
                out.remove((v[1], v[0]))
        return out, twice

    def should(cx, cz, r):
        return {(x, z) for x in range(-6, 7) for z in range(-6, 7) if tracked(cx, cz, r, x, z)}
    with Host() as h:
        g = Guest(h, 'Walker', view=2)
        time.sleep(1)
        check('a view of two', has(g) == (should(0, 0, 2), 0), sorted(has(g)[0] ^ should(0, 0, 2)))
        appeared = added(g.wait('add_entity'))
        n = g.count()
        steps(g, [90.5, 64.0, 40.5], 5)
        time.sleep(0.8)
        check('the host agrees where he is', look(h)['pos'] == [90.5, 64.0, 40.5] and g.teleports == 1, (look(h), g.teleports))
        check('other chunks there, the old ones forgotten', has(g) == (should(5, 2, 2), 0), sorted(has(g)[0] ^ should(5, 2, 2)))
        centers = [(signed(r.varint()), signed(r.varint())) for r in (Reader(d) for _, k, d in g.seen if k == 'set_chunk_cache_center')]
        check('told where the middle is', centers[-1] == (5, 2) and len(set(centers)) == len(centers), centers)
        check('the host is out of sight', g.wait('remove_entities', since=n) == b'\1' + varint(appeared['id']))
        n = g.count()
        g.info(view=5)                                  # and sees further from now on
        time.sleep(1)
        check('a longer view', has(g) == (should(5, 2, 5), 0), sorted(has(g)[0] ^ should(5, 2, 5)))
        steps(g, [0.5, 64.0, 0.5], 5)
        time.sleep(0.5)
        check('back, he sees the host again', added(g.wait('add_entity', since=n))['id'] == appeared['id'])
        # a tick's worth of chunks waits for the client's word
        q = Guest(h, 'Slow', answers=False)
        time.sleep(1)
        k = q.names().count('chunk_batch_finished')
        check('who does not answer gets one batch', k == 1, k)
        q.leave()
        # thrown far: a teleport by the game's own hand has to come out the same way
        g.leave()


def part_noise():
    """broken packets of every kind: whoever sends them may be thrown out, the host and the others stay"""
    rng = random.Random(7)
    good = {'chat': string('hey') + struct.pack('>2q', 1, 2) + b'\0' + b'\0' + bytes(3) + b'\0', 'chat_command': string('help'),
            'client_information': string('de_de') + b'\5\0\1\x7f\1\0\1\2', 'move_player_pos': struct.pack('>3d', 0.5, 64, 0.5) + b'\1',
            'move_player_pos_rot': struct.pack('>3d2f', 0.5, 64, 0.5, 9, 9) + b'\1', 'move_player_rot': struct.pack('>2f', 1, 2) + b'\1',
            'accept_teleportation': b'\1' + bytes(32), 'chunk_batch_received': struct.pack('>f', 9), 'player_command': b'\1\1\0', 'set_carried_item': b'\0\3',
            'ping_request': bytes(8), 'player_input': b'\x20'}
    bad = [struct.pack('>f', v) for v in (math.nan, math.inf, -5, 0)]
    with Host(100) as h:
        still = Guest(h, 'Still')
        still.wait('chunk_batch_finished')
        todo = [(k, v) for v in bad for k in ('chunk_batch_received',)]
        for k in IDS['play', 's']:
            g = good.get(k, b'')
            todo += [(k, b''), (k, bytes(rng.randrange(256) for _ in range(rng.randrange(1, 60)))), (k, g[:-1]), (k, g + b'\0'), (k, b'\xff' * 12)]
            todo += [(k, bytes(b ^ (rng.randrange(256) if rng.random() < 0.2 else 0) for b in g)) for _ in range(4 if g else 0)]
        rng.shuffle(todo)
        g, out, reasons = None, 0, collections.Counter()
        for k, body in todo:
            if g is None or g.over:
                g = Guest(h, f'N{out}')
                g.wait('player_position')
                n = 0
            before = g.count()
            try:
                g.tell(k, body)
                g.tell('ping_request', struct.pack('>q', 77))
                end = time.time() + 2
                while not g.over and time.time() < end and not any(n == 'pong_response' for n in g.names(before)):
                    time.sleep(0.004)
            except OSError:
                pass
            if g.over or 'disconnect' in g.names(before):
                out += 1
                why = [nbt_json(Reader(d)) for _, n, d in g.seen[before:] if n == 'disconnect']
                reasons[json.dumps(why)[:110]] += 1
                g.leave()
                g = None
            if h.p.poll() is not None:
                check(f'the host survives {k} {body.hex()}', False)
                return
        for r, n in reasons.most_common():
            print('   ', n, r)
        check('hundreds of broken packets', len(todo) > 350, len(todo))
        check('the host and the quiet guest are still there', not still.over and look(h)['pos'] == [0.5, 64.0, 0.5], still.over)
        still.leave()


def part_ours():
    """net.s and play.s, our own client, as test/t_netplay.s drives them: joins, sees, walks, talks, leaves"""
    mods = 'net play chunkwire netbuf netcrypt nbt rng json http pack item itemwire entity jmath rt'.split()
    objs = []
    for path in [ROOT / f'src/{m}.s' for m in mods] + [ROOT / f'test/{t}.s' for t in ('t_netplay', 'stub_piston', 'harness')]:
        o = OUT / f'np_{path.stem}.o'
        if not o.exists() or o.stat().st_mtime < path.stat().st_mtime:
            subprocess.run(['clang', '-arch', 'arm64', '-I', 'src/inc', '-I', 'src', '-I', 'build/gen', '-Wa,-defsym,TEST_ENDPOINTS=1', '-c', path, '-o', o], check=True, cwd=ROOT)
        objs.append(o)
    r = subprocess.run(['clang', '-arch', 'arm64', *objs, '-o', OUT / 'netplay', *LIBS], capture_output=True, text=True, cwd=ROOT)
    if r.returncode:
        raise RuntimeError(r.stderr[-1200:])
    with Host() as h:
        for line in ('setblock 3 64 3 oak_stairs[facing=west,half=top]', 'setblock -5 70 9 glowstone', 'setblock 90 80 -90 birch_planks'):
            h.do('/' + line, 'host ')
        p = subprocess.Popen([OUT / 'netplay'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT,
                             env=dict(os.environ, MP_PORT=str(h.port), MCASM_NET_NAME='Ours'))
        lines = []
        threading.Thread(target=lambda: [lines.append(x.rstrip('\n')) for x in p.stdout] + [lines.append('(end)')], daemon=True).start()

        def do(line, answer='done', seconds=8):
            at = len(lines)
            if line:
                p.stdin.write(line + '\n')
                p.stdin.flush()
            end = time.time() + seconds
            while time.time() < end:
                for x in lines[at if line else 0:]:
                    if x.startswith(answer):
                        return x
                time.sleep(0.02)
            return None
        check('our client is in the world', do('', 'state 0 ', 10) is not None, lines[-8:])
        time.sleep(1.5)
        for (x, y, z), want in (((3, 64, 3), 'minecraft:oak_stairs[facing=west,half=top,shape=straight,waterlogged=false]'), ((-5, 70, 9), 'minecraft:glowstone'),
                                  ((90, 80, -90), 'minecraft:birch_planks'), ((0, 63, 0), 'minecraft:stone'), ((0, 64, 0), 'minecraft:air')):
            told = do(f'block {x} {y} {z}', 'block')
            check(f'the block at {x} {y} {z}', told == f'block {want}', told)
        told = do('goto 4.5 64 -2.25')
        time.sleep(0.2)
        there = look(h)
        check('it walks, and the host agrees', there['pos'] == [4.5, 64.0, -2.25], (told, there))
        print('   ', do('where', 'where'), '|', do('players', 'player'), '|', [x for x in lines if 'teleport' in x][:3])
        g = Guest(h, 'Anna')
        g.wait('chunk_batch_finished')
        do('chat good day', 'done', 1)
        who, text, *_ = said(g.wait('player_chat'))
        check('its words', text == 'good day', text)
        n = len(lines)
        g.tell('chat', string('and to you') + struct.pack('>2q', 1, 2) + b'\0' + b'\0' + bytes(3) + b'\0')
        time.sleep(0.4)
        check('it reads the other', any('and to you' in x for x in lines[n:]), lines[n:])
        n = g.count()
        do('leave', '(end)', 4)
        check('and leaves', g.wait('remove_entities', since=n) is not None)
        print('   ', lines[-4:])
        p.kill()


class Port:
    def __init__(self, port):
        self.port = port


class Played:
    """the real game, offscreen, with ticks of 50 ms while nobody asks it anything"""
    def __init__(self, name, *args):
        import e2e_play, shutil
        self.out = ROOT / 'build/t_serve/world' / name
        shutil.rmtree(self.out, ignore_errors=True)
        self.g = e2e_play.Game(str(self.out), str(self.out / 'w'), *args, size=(320, 240), binary=str(OUT / 'game'))
        self.lock, self.on = threading.RLock(), False
        threading.Thread(target=self.beat, daemon=True).start()

    def beat(self):
        next_ = time.time()
        while self.g.p.poll() is None:
            next_ = max(next_ + 0.05, time.time())
            time.sleep(max(0, next_ - time.time()))
            if self.on:
                try:
                    with self.lock:
                        self.g.wait(1)
                except Exception:
                    return

    def ask(self, line):
        with self.lock:
            return self.g.ask(line)

    def send(self, line):
        with self.lock:
            self.g.send(line)
            self.g.wait(1)

    def pos(self):
        with self.lock:
            return self.g.pos()


def block_at(g, x, y, z, since=0):
    """what the guest was last told about that block, from whole chunks and single changes"""
    state = None
    with g.cond:
        seen = list(g.seen[since:])
    for _, n, d in seen:
        if n == 'level_chunk_with_light' and struct.unpack('>2i', d[:8]) == (x >> 4, z >> 4):
            state = Chunk(d).states[(y + 64) * 256 + (z & 15) * 16 + (x & 15)]
        elif n == 'block_update':
            r = Reader(d)
            v = struct.unpack('>q', r.take(8))[0]
            if (v >> 38, (v << 52 & (1 << 64) - 1) >> 52, (v << 26 & (1 << 64) - 1) >> 38) == (x, y & 0xfff, z & (1 << 26) - 1):
                state = r.varint()
    return state


def part_game():
    """the real game opens its world: ticks, chat, saving, another dimension, a new life, closing, leaving"""
    p = Played('game', '--creative', '--seed', '7', '--radius', '4')
    ask, send = p.ask, p.send
    ask('ready')
    check('nothing listens before the owner opens it', subprocess.run(['lsof', '-nP', '-a', '-p', str(p.g.p.pid), '-i'], capture_output=True, text=True).stdout == '')
    port = int(ask('share 0 0').split()[1])
    check('it opens', port > 0, port)
    where = subprocess.run(['lsof', '-nP', '-a', '-p', str(p.g.p.pid), '-i'], capture_output=True, text=True).stdout
    check('on this machine only', where.count('127.0.0.1:') == len(where.splitlines()) - 1 and '*:' not in where, where)
    check('a second time not', int(ask('share 0 0').split()[1]) == -1)
    p.on = True
    g = Guest(Port(port), 'Anna')
    g.wait('level_chunk_with_light', 25, 20)
    login = Reader(g.wait('login'))
    x, y, z = [math.floor(v) for v in p.pos()]
    for dx, dy, dz in ((0, -1, 0), (3, -1, 2), (-5, -2, 7), (2, -20, 2)):
        told, real = block_at(g, x + dx, y + dy, z + dz), int(ask(f'state {x + dx} {y + dy} {z + dz}').split()[1])
        check(f'the block at {dx} {dy} {dz} from the host', told == real, (told, real))
    send(f'chat /setblock {x + 2} {y + 6} {z} minecraft:gold_block')
    time.sleep(0.3)
    check('a block the host sets', block_at(g, x + 2, y + 6, z) == int(ask(f'state {x + 2} {y + 6} {z}').split()[1]) != 0)
    send('chat hello out there')
    check('the host talks', b'hello out there' in g.wait('disguised_chat'))
    n = g.count()
    send(f'tp {x + 6}.5 {y + 8} {z}.5')
    time.sleep(0.5)
    check('the host moves', {'entity_position_sync', 'teleport_entity', 'move_entity_pos', 'move_entity_pos_rot'} & set(g.names(n)), g.names(n))
    # what the host and the world do to his body: he stays, once, and drops nothing
    def bodies():
        with p.lock:
            return p.g.ents('player')
    first, things = bodies(), {e['id'] for e in p.g.ents('item')} if p.lock.acquire() else 0
    p.lock.release()
    check('one body', len(first) == 1, first)
    gx, gy, gz = g.pos
    for what, line in (('a blow', None), ('/kill', 'chat /kill @e[type=minecraft:player,distance=0.5..]'), ('/damage', 'chat /damage @e[type=minecraft:player,distance=0.5..,limit=1] 100'),
                       ('/tp', 'chat /tp @e[type=minecraft:player,distance=0.5..] ~ ~3 ~'), ('a portal', f'chat /setblock {math.floor(gx)} {math.floor(gy)} {math.floor(gz)} minecraft:nether_portal')):
        if line is None:
            send('chat /gamemode survival')
            send(f'tp {gx} {gy} {gz - 2}')
            send('look 0 0')
            for _ in range(8):
                send('attack')
                time.sleep(0.1)
            send('chat /gamemode creative')
        else:
            send(line)
        time.sleep(0.6 if what != 'a portal' else 5)
        now = bodies()
        check(f'{what}: he is there, once, and connected', [e['id'] for e in now] == [first[0]['id']] and not g.over, (now, g.over))
        with p.lock:
            more = [e for e in p.g.ents('item') if e['id'] not in things and math.dist(e['pos'], g.pos) < 8]
        check(f'{what}: nothing is dropped', more == [], more)
        check(f'{what}: his body is where he is', now and math.dist(now[0]['pos'], g.pos) < 0.1, (now, g.pos))
    send(f'chat /setblock {math.floor(gx)} {math.floor(gy)} {math.floor(gz)} minecraft:air')
    send(f'tp {x + 6}.5 {y + 8} {z}.5')
    # saving with a guest there: his body is not of this world
    send(f'chat /summon minecraft:pig {x} {y + 1} {z}')
    send('save')
    time.sleep(0.5)
    import gzip, zlib
    found = saved = 0
    for f in (p.out / 'w').rglob('*.mca'):
        data = f.read_bytes()
        if 'entities' in f.parts:
            for i in range(1024):
                at = int.from_bytes(data[i * 4:i * 4 + 3], 'big') * 4096
                if at:
                    size, kind = struct.unpack('>IB', data[at:at + 5])
                    body = data[at + 5:at + 4 + size]
                    body = zlib.decompress(body) if kind == 2 else gzip.decompress(body) if kind == 1 else body
                    saved += 1
                    found += b'minecraft:player' in body
    check('no guest in the saved entities', saved > 0 and found == 0, (saved, found))
    # another dimension: not with him there
    n = g.count()
    send('chat /execute in minecraft:the_nether run tp @s 0.5 90 0.5')
    time.sleep(0.5)
    check('the host stays in his dimension', p.pos()[0] > x + 5 and not g.over, p.pos())
    g.wait('keep_alive', seconds=20)
    time.sleep(1)
    check('after 15 seconds he is still there', not g.over, g.over)
    n = g.count()
    g.tell('chat', string('bye') + struct.pack('>2q', 1, 2) + b'\0' + b'\0' + bytes(3) + b'\0')
    g.wait('player_chat', since=n)
    g.leave()
    time.sleep(0.5)
    ents = [e for e in p.g.ents('player')] if p.lock.acquire() else []
    p.lock.release()
    check('nothing of him is left', ents == [], ents)
    # alone the host may go, and the world stays open
    send('chat /execute in minecraft:the_nether run tp @s 0.5 90 0.5')
    ask('ready')
    time.sleep(0.5)
    g = Guest(Port(port), 'Bert')
    g.wait('level_chunk_with_light', 9, 20)
    check('who joins now is in the Nether', b'minecraft:the_nether' in g.wait('login').split(b'minecraft:the_nether', 1)[1], g.wait('login'))
    host = p.pos()
    check('beside the host', math.dist(g.pos, host) < 3, (g.pos, host))
    x, y, z = [math.floor(v) for v in host]
    check('with the blocks there', block_at(g, x + 1, 32, z + 1) == int(ask(f'state {x + 1} 32 {z + 1}').split()[1]))
    # a new life is in the overworld
    send('chat /gamemode survival')
    send('chat /kill @s')
    time.sleep(0.3)
    n = g.count()
    send('respawn')
    said = json.dumps(g.kicked())
    check('he is told why he has to go', 'another dimension' in said, said)
    ask('ready')
    time.sleep(0.5)
    g = Guest(Port(port), 'Bert')
    g.wait('level_chunk_with_light', 25, 20)
    check('and comes back in the overworld', b'minecraft:the_nether' not in g.wait('login').split(b'minecraft:the_nether', 1)[1])
    # closing and opening again
    send('unshare')
    said = json.dumps(g.kicked())
    check('closing says so', 'multiplayer.disconnect.server_shutdown' in said, said)
    port = int(ask('share 0 1').split()[1])
    check('it opens again', port > 0)
    g = Guest(Port(port), 'Cleo')
    g.wait('level_chunk_with_light', 9, 20)
    # leaving the world
    p.on = False
    with p.lock:
        left = p.g.num('leave')
    check('the host leaves the world', left == 0, left)
    end = time.time() + 5
    while not g.over and time.time() < end:
        time.sleep(0.05)
    check('and the guest is sent away', bool(g.over), g.names()[-3:])
    check('nothing listens any more', 'LISTEN' not in subprocess.run(['lsof', '-nP', '-a', '-p', str(p.g.p.pid), '-i'], capture_output=True, text=True).stdout)
    check('the game ends well', p.g.quit() == 0)
    err = (p.out / 'w.err').read_text()
    check('without a complaint', err == '', err[-500:])


def told_light(g, only=None):
    """{chunk: [sky, block]} from whole chunks and what came after them; the same as the chunks came; and those beside which
    a block has changed since: there a client works the light out itself"""
    out, first, own = {}, {}, set()
    with g.cond:
        seen = list(g.seen)
    for _, n, d in seen:
        if n == 'level_chunk_with_light':
            if only and struct.unpack('>2i', d[:8]) not in only:
                continue
            c = Chunk(d)
            out[c.x, c.z], first[c.x, c.z] = [dict(l) for l in c.light], [dict(l) for l in c.light]
            own.discard((c.x, c.z))
        elif n == 'light_update':
            at, new = edge(d)
            if only and at not in only:
                continue
            for mine, l in zip(out[at], new):
                mine.update(l)
        elif n in ('block_update', 'section_blocks_update'):
            v = struct.unpack('>q', d[:8])[0]
            x, z = (v >> 42, v << 26) if n == 'block_update' else (v >> 42, v << 22)
            z = ((z & (1 << 64) - 1) ^ 1 << 63) - (1 << 63) >> (42 if n == 'block_update' else 42)
            own |= {(x + i, z + k) for i in (-1, 0, 1) for k in (-1, 0, 1)} & out.keys()
    return out, first, own


def layer(told, i, sky):
    """a section's light. Sky light that is not told is the lowest layer of the next section above, or full"""
    if i in told or not sky:
        return told.get(i, bytes(2048))
    above = next((told[k] for k in range(i + 1, 26) if k in told), None)
    return above[:128] * 16 if above else b'\xff' * 2048


def part_light():
    """the real game: a chunk whose light is still being worked out when it is sent gets the light afterwards"""
    p = Played('light', '--creative', '--seed', '7', '--radius', '6')
    for rule in 'random_tick_speed 0', 'spawn_mobs false', 'advance_time false':    # nothing else changes light
        p.g.send('chat /gamerule ' + rule)
    p.ask('ready')
    p.g.wait(300)                                       # what flows since the chunks are there comes to rest
    port = int(p.ask('share 0 0').split()[1])
    cx, cz = math.floor(p.pos()[0]) >> 4, math.floor(p.pos()[2]) >> 4
    p.on = True
    late = compared = 0
    for turn in range(5):
        g = Guest(Port(port), f'Eve{turn}', rate=4.0)   # chunks a tick: they come over many ticks
        g.wait('level_chunk_with_light', 9 + turn * 9, 20)
        block = 'glowstone' if turn % 2 == 0 else 'air'
        with p.lock:
            for i in range(-4, 5):
                for k in range(-4, 5):
                    p.g.send(f'chat /setblock {(cx + i) * 16 + 7} 150 {(cz + k) * 16 + 8} minecraft:{block}')
            p.g.wait(1)
        time.sleep(2)
        h = Guest(Port(port), f'Late{turn}')
        h.wait('level_chunk_with_light', 81, 20)
        time.sleep(0.3)
        for _ in range(5):                              # lava flows on beyond the host's chunks, and both hear of it later
            (mine, first, own), (true, _, _) = told_light(g), told_light(h)
            if all(layer(mine[at][k], i, k == 0) == layer(true[at][k], i, k == 0)
                   for at in mine if at in true and at not in own for k in (0, 1) for i in range(1, 25)):
                break
            time.sleep(1)
        for at in mine:
            if at in true and at not in own:
                compared += 1
                came, now, then = [[[layer(of[at][k], i, k == 0) for i in range(1, 25)] for k in (0, 1)] for of in (first, mine, true)]
                late += came != now
                check(f'turn {turn}: the light of chunk {at}', now == then, [(k, i + 1) for k in (0, 1) for i in range(24) if now[k][i] != then[k][i]])
        g.leave()
        h.leave()
        time.sleep(0.3)
    print(f'  {compared} chunks compared, {late} had been sent before their light was done')
    check('some came before their light', late > 0)
    p.on = False
    with p.lock:
        check('the game ends well', p.g.quit() == 0)


def part_edge():
    """the real game: a guest flies away from the host. The chunks around him are loaded, with the same blocks and the same
    light as when the host is there himself. Further away than that is possible he gets nothing, but stays connected, and
    everything is there again when he comes back"""
    p = Played('edge', '--creative', '--seed', '7', '--radius', '3')
    for rule in 'random_tick_speed 0', 'spawn_mobs false', 'advance_time false':
        p.g.send('chat /gamerule ' + rule)
    p.ask('ready')
    port = int(p.ask('share 0 1').split()[1])
    p.on = True
    g = Guest(Port(port), 'Wanda')
    g.wait('level_chunk_with_light', 25, 20)
    g.tell('player_abilities', b'\2')
    x0, y0, z0 = g.pos
    y = 200
    def fly(to, step=4, g=g):                           # two such steps may arrive within one tick
        for _ in range(5):                              # and if more did, he is put back and flies on from there
            a, n = list(g.pos), g.teleports
            for i in range(1, (steps := math.ceil(math.dist(a, to) / step)) + 1):
                g.move(*[u + (v - u) * i / steps for u, v in zip(a, to)], ground=0)
                time.sleep(0.05)
                if g.teleports != n:
                    break
            time.sleep(0.2)
            if g.teleports == n:
                return
            print('  put back at', [round(v) for v in g.pos], 'on the way to', [round(v) for v in to])
    def around(x, z, r):
        """what ChunkTrackingView holds for a view of r chunks: up to r + 1 away, without the corners"""
        return {((math.floor(x) >> 4) + i, (math.floor(z) >> 4) + k) for i in range(-r - 1, r + 2) for k in range(-r - 1, r + 2)
                if max(0, abs(i) - 1) ** 2 + max(0, abs(k) - 1) ** 2 < r * r}
    def has(g=g):
        """the chunks he holds now"""
        out = {}
        with g.cond:
            seen = list(g.seen)
        for _, k, d in seen:
            if k == 'level_chunk_with_light':
                out[struct.unpack('>2i', d[:8])] = d
            elif k == 'forget_level_chunk':
                b, a = struct.unpack('>2i', d[:8])
                out.pop((a, b), None)
        return out
    def until(want, seconds=25, g=g):
        t = time.time()
        while time.time() < t + seconds and not g.over and not want <= has(g).keys():
            time.sleep(0.2)
        return time.time() - t
    def settled():
        n = -1
        while n != (n := sum(k == 'light_update' for k in g.names())):
            time.sleep(1.5)
    fly([x0, y, z0])
    jumps = g.teleports
    X = x0 + 480                                        # 30 chunks, the host has 3
    fly([X, y, z0])
    want = around(X, z0, 7)
    t = until(want)
    check('he gets the chunks around him, far from the host', want <= has().keys(), sorted(want - has().keys())[:9])
    settled()
    host = [math.floor(v) >> 4 for v in p.pos()[::2]]
    print(f'  {len(want)} chunks around him {(math.floor(X) >> 4) - host[0]} chunks from the host after {t:.1f} s, put back {g.teleports - jumps} times')
    check('the host is where he was', max(abs(a - (math.floor(b) >> 4)) for a, b in zip(host, (x0, z0))) < 3, host)
    inner = around(X, z0, 3)
    far, blocks = told_light(g, inner)[0], {at: Chunk(has()[at]).states for at in inner}
    check('there are blocks', all(any(b) for b in blocks.values()))
    check('sky light at his height', all(layer(far[at][0], (200 + 64) // 16 + 1, True) == b'\xff' * 2048 for at in inner))
    # blocks there: the host's command, and the guest's hand
    at = math.floor(X) + 1, 200, math.floor(z0) + 1
    p.send('chat /setblock %d %d %d minecraft:stone' % at)
    time.sleep(0.3)
    stone = block_at(g, *at)
    g.tell('player_action', varint(0) + pack_pos(*at) + b'\1' + varint(1))
    time.sleep(0.3)
    print('  a block set there and dug again:', stone, block_at(g, *at))
    check('he sees the block the host sets there', stone not in (0, None), stone)
    check('and digs it', block_at(g, *at) == 0, block_at(g, *at))
    # another guest somewhere else
    h = Guest(Port(port), 'Xaver')
    h.wait('level_chunk_with_light', 25, 20)
    h.tell('player_abilities', b'\2')
    fly([x0, y, z0], g=h)
    fly([x0, y, z0 - 320], g=h)
    until(around(x0, z0 - 320, 7), g=h)
    check('another guest has his chunks elsewhere', around(x0, z0 - 320, 7) <= has(h).keys())
    check('and the first keeps his', want <= has().keys())
    h.leave()
    # out of reach
    fly([x0 + 976, y, z0])
    time.sleep(2)
    check('he is still connected out of reach', not g.over, g.over)
    check('and has nothing there', not around(x0 + 976, z0, 1) & has().keys())
    fly([x0, y, z0])
    home = around(x0, z0, 7)
    until(home)
    check('he gets the chunks at home again', home <= has().keys(), sorted(home - has().keys())[:9])
    with p.lock:
        there = p.g.ents('player')
    check('his body is with him', len(there) == 1 and math.dist(there[0]['pos'], g.pos) < 0.1, (there, g.pos))
    # the same place, now with the host there
    p.send(f'chat /tp {X} {y} {z0}')
    p.on = False
    p.ask('ready')
    p.on = True
    n = g.count()
    fly([X, y, z0])
    until(want)
    settled()
    check('the host is there now', abs(p.pos()[0] - X) < 1, p.pos())
    near, here = told_light(g, inner)[0], has()
    check('all there', inner <= here.keys())
    # Water and lava flow on in the meantime and wash plants away, and sand and gravel fall: that is all that may differ,
    # and light beside or below it
    kinds = {v['id']: k.split(':')[1] for k, b in json.loads((ROOT / 'build/pack/export/report_blocks.json').read_text()).items() for v in b['states']}
    loose = re.compile('air|cave_air|water|lava|(red_)?sand|gravel|obsidian|cobblestone|stone|.*seagrass|kelp.*|bubble_column')
    moved, odd = set(), collections.Counter()
    for at in inner & here.keys():
        for i, (a, b) in enumerate(zip(blocks[at], Chunk(here[at]).states)):
            if a != b:
                moved.add((*at, i // 4096))
                if kinds[b] not in ('water', 'lava') and not (loose.fullmatch(kinds[a]) and loose.fullmatch(kinds[b])):
                    odd[at, i // 256 - 64, kinds[a], kinds[b]] += 1
    check('the blocks are the same', not odd, odd.most_common(9))
    same = 0
    for x, z in sorted(inner):
        for k in (0, 1):
            for i in range(1, 25):
                if (not {(x + a, z + b) for a in (-1, 0, 1) for b in (-1, 0, 1)} <= inner or
                        moved & {(x + a, z + b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in range(i - 2, i + 1 if k else 25)}):
                    continue
                same += 1
                check(f'the {["sky", "block"][k]} light of {x, z}, section {i - 1} is the same', layer(far[x, z][k], i, k == 0) == layer(near[x, z][k], i, k == 0))
    print(f'  {len(inner)} chunks as when the host is there, {same} layers of light; water or lava had flowed in {len(moved)} sections')
    p.on = False
    with p.lock:
        check('the game ends well', p.g.quit() == 0)


def pack_pos(x, y, z):
    return struct.pack('>Q', (x & 0x3ffffff) << 38 | (z & 0x3ffffff) << 12 | y & 0xfff)


def part_seats():
    """every variable that docs/seat.txt gives to the player is in the seat of the linked game: a module without its table,
    or with a wrong name for it, would leave its part to the host"""
    import seat
    with Host() as h:
        h.p.stdin.write('seats\n')
        h.p.stdin.flush()
        parts = []
        while (line := h.wait('')) != 'all':
            if line.startswith('part '):
                parts.append((int(line.split()[1], 16), int(line.split()[2])))
    have = set()
    for at, n in parts:
        have.update(range(at, at + n))
    check('no byte twice', len(have) == sum(n for _, n in parts), (len(have), sum(n for _, n in parts)))
    at, names = collections.defaultdict(list), symbols()
    for a, name in names:
        at[name].append(a)
        if '.' in name:
            at[name.split('.', 1)[1]].append(a)
    # a table that serve.s had to stand in for: its module has none. Names with L are not in the map: their module's table counts
    empty = {name for name in (OUT / 'serve.map').read_text(errors='replace').split() if name.endswith('_seat')}
    owner = {}
    for path in sorted((ROOT / 'src').glob('*.s')):
        for name in re.findall(r'^(_\w+_seat):', path.read_text(), re.M):
            owner[path.stem] = name
    missing = set()
    for name, off, n, letter in seat.lines_of():
        if letter != 'P' or name == 'ts_pl':
            continue
        if '.L' in name:
            if owner.get(name.split('.')[0]) not in empty:
                missing.add(name)
        elif not any(a + (off or 0) in have for a in at[name]):
            missing.add(name)
    print('   parts', len(parts), 'bytes', len(have), 'not in the seat:', ' '.join(sorted(missing)) or 'nothing')
    # asked for, not there yet: the calls that change these are not made in a guest's turn until they are
    wait = {'itemuse.Liu', 'gc_dead', 'gc_nar', '_book_known', 'tk_seen', 'tk_has', '_boss_hurt_time', '_sculk_warn', '_veh_ride', 'veh_pending', 'gl_soul'}
    check('only the known ones are missing', missing <= wait, missing - wait)


def part_dig():
    """digging: ServerPlayerGameMode as lan_actions/mining.rs and packets.rs have it"""
    def dig(g, action, pos, seq, face=1):
        g.tell('player_action', varint(action) + pack_pos(*pos) + bytes([face]) + varint(seq))
    def ack(g, seq, since=0):
        return Reader(g.wait('block_changed_ack', since=since, that=lambda d: Reader(d).varint() == seq)).varint()
    def state(h, pos):
        return int(h.do('state %d %d %d' % pos, 'state').split()[1])
    def put(h, pos, block):
        h.do('/setblock %d %d %d minecraft:%s' % (*pos, block), 'host')
        time.sleep(0.12)
        return state(h, pos)
    def cracks(g, since):
        with g.cond:
            seen = [d for _, n, d in g.seen[since:] if n == 'block_destruction']
        out = []
        for d in seen:
            r = Reader(d)
            r.varint()
            out.append((block_pos(r.take(8)), r.take(1)[0]))
        return out
    def events(g, since):
        with g.cond:
            return [(struct.unpack('>i', d[:4])[0], block_pos(d[4:12])) for _, n, d in g.seen[since:] if n == 'level_event']
    def ready(h, *names):
        gs = [Guest(h, n) for n in names]
        for g in gs:
            g.wait('level_chunk_with_light', 60)
            g.tell('player_loaded')
            steps(g, [2.5 if g is gs[0] else -2.5, 64.0, 2.5])
        return gs

    with Host(90) as h:
        a, b = ready(h, 'Anna', 'Berta')
        # one block with the hand: dirt has hardness 0.5, 1 / (0.5 * 30) a tick
        pos = (3, 64, 3)
        dirt = put(h, pos, 'dirt')
        na, nb = a.count(), b.count()
        dig(a, 0, pos, 1)
        check('a start is acknowledged', ack(a, 1) == 1)
        time.sleep(0.4)
        check('and the block is still there', state(h, pos) == dirt)
        time.sleep(0.5)
        dig(a, 3, pos, 2)
        ack(a, 2, na)
        check('dug out', state(h, pos) == 0, state(h, pos))
        check('both were told', block_at(a, *pos, na) == 0 and block_at(b, *pos, nb) == 0)
        with a.cond:
            order = [n for _, n, d in a.seen[na:] if n == 'block_update' or n == 'block_changed_ack' and Reader(d).varint() == 2]
        check('the change before the acknowledgement', order == ['block_update', 'block_changed_ack'], order)
        seen = cracks(b, nb)
        check('the other sees the cracks grow, then none', [s for _, s in seen] == sorted({s for _, s in seen[:-1]}) + [255] and len(seen) > 7 and {p for p, _ in seen} == {pos}, seen)
        check('he does not get his own', cracks(a, na) == [])
        ea, eb = events(a, na), events(b, nb)
        check('the other hears the break, he not', (2001, pos) in eb and not [e for e in ea if e[0] in (2001, 2019, 2020)], (ea, eb))
        check('and the digging', len([e for e in eb if e[0] == 2019]) > 8 and len([e for e in eb if e[0] == 2020]) > 2, eb)
        said_ = h.do('/kill @e[type=item]', 'host')
        check('one lump of dirt lay there', 'Killed' in said_ and '2' not in said_, said_)
        check('it does not count for the host', h.do('mined minecraft:dirt', 'mined') == 'mined 0')
        # too early: his count goes on without him, as rate * (start + 1)
        put(h, pos, 'dirt')
        dig(a, 0, pos, 20)
        dig(a, 3, pos, 21)
        time.sleep(0.25)
        check('a stop too early breaks it soon after', state(h, pos) == 0)
        put(h, pos, 'obsidian')                                 # 1 / 5000 a tick
        nb = b.count()
        dig(a, 0, pos, 22)
        dig(a, 3, pos, 23)
        time.sleep(0.4)
        check('but not a block that takes for ever', state(h, pos) != 0 and {p for p, _ in cracks(b, nb)} == {pos}, cracks(b, nb))
        put(h, pos, 'air')
        # one hit
        put(h, pos, 'torch')
        dig(a, 0, pos, 3)
        ack(a, 3)
        time.sleep(0.15)
        check('a torch breaks at the start', state(h, pos) == 0)
        # given up
        put(h, pos, 'dirt')
        nb = b.count()
        dig(a, 0, pos, 4)
        time.sleep(0.3)
        dig(a, 2, pos, 5)
        time.sleep(1.0)
        check('given up, it stays', state(h, pos) == dirt)
        check('the crack goes', cracks(b, nb)[-1] == (pos, 255), cracks(b, nb))
        # what must not work
        dig(a, 3, (4, 63, 3), 6)
        time.sleep(0.2)
        check('a stop without a start does nothing', state(h, (4, 63, 3)) != 0)
        far = (3, 64, 10)
        put(h, far, 'torch')
        dig(a, 0, far, 7)
        ack(a, 7)
        time.sleep(0.2)
        check('too far away', state(h, far) != 0)
        near = (3, 64, 7)                                       # its edge 4.79 from the eyes: 4.5 + 1 is allowed
        put(h, near, 'torch')
        dig(a, 0, near, 8)
        time.sleep(0.2)
        check('just near enough', state(h, near) == 0)
        put(h, pos, 'bedrock')
        dig(a, 0, pos, 9)
        time.sleep(0.6)
        dig(a, 3, pos, 10)
        time.sleep(0.3)
        check('bedrock stays', state(h, pos) != 0)
        put(h, pos, 'dirt')
        for seq in (11, 12, 13):
            dig(a, 0, pos, seq)
        check('several in a tick: the last number', ack(a, 13) == 13)
        dig(a, 2, pos, 14)
        # he changes his mind: digging two places at once, both given back
        dig(a, 0, (4, 63, 4), 15)
        a.leave()
        time.sleep(0.4)
        check('leaving while digging', len(h.do('/list', 'host')) > 0)
        # the host's chest
        put(h, pos, 'chest')
        c, = ready(h, 'Clara')
        check('the host looks into a chest', h.do('use 3.5 64.9 3.5', 'open') == 'open 1')
        dig(c, 0, pos, 1)
        time.sleep(4.2)                                         # hardness 2.5: 75 ticks
        dig(c, 3, pos, 2)
        ack(c, 2)
        check('a guest digs it out', state(h, pos) == 0)
        check('the host does not look into it any more', h.do('menu', 'open') == 'open 0')

        port = int(h.do('guests 1', 'port').split()[1])
        h.port = port
        a, b = ready(h, 'Anna', 'Berta')
        put(h, pos, 'obsidian')
        nb = b.count()
        dig(a, 0, pos, 1)
        ack(a, 1)
        time.sleep(0.1)
        check('creative: at once', state(h, pos) == 0)
        check('the other hears it', (2001, pos) in events(b, nb))
        na = a.count()
        dig(a, 0, (3, 320, 3), 2)
        time.sleep(0.2)
        check('above the world: too far', 'block_update' not in a.names(na))
        port = int(h.do('guests 3', 'port').split()[1])
        h.port = port
        a, = ready(h, 'Anna')
        put(h, pos, 'torch')
        dig(a, 0, pos, 1)
        ack(a, 1)
        time.sleep(0.2)
        check('a spectator digs nothing', state(h, pos) != 0)
        port = int(h.do('guests 2', 'port').split()[1])
        h.port = port
        a, = ready(h, 'Anna')
        dig(a, 0, pos, 1)
        ack(a, 1)
        time.sleep(0.2)
        check('nor does somebody in adventure mode', state(h, pos) != 0)


def listed(h, line):
    """the stacks a command of t_serve.s prints: {number: (item, count, damage, bytes of components, hash)}, and the rest"""
    with_end = []
    h.p.stdin.write(line + '\n')
    h.p.stdin.flush()
    while (text := h.wait('')) != 'end':
        with_end.append(text)
    out = {}
    for w in (t.split() for t in with_end if t.startswith('stack ')):
        out[int(w[1])] = (w[2].split(':')[1], int(w[3]), int(w[4]), int(w[5]), w[6])
    held = [int(t.split()[1]) for t in with_end if t.startswith('held ')]
    return (out, held[0]) if held else out


def slot_of(r):
    """a stack as the network has it -> None or (item, count, the rest as it is); only one is in the packet, or the last"""
    n = r.varint()
    if n <= 0:
        return None
    item = r.varint()
    at = r.pos
    add, rem = r.varint(), r.varint()
    if not add and not rem:
        return item, n, b''
    return item, n, bytes(r.data[at:])


def part_things():
    """what a guest has: held slot, creative slots, throwing, swapping hands, picking blocks, and who sees it"""
    with Host(90) as h:
        def ident(reg, name):
            return int(h.do(f'id minecraft:{reg} minecraft:{name}', 'id').split()[1])
        item = {n: ident('item', n) for n in ('stone', 'dirt', 'diamond_sword', 'iron_helmet', 'shield', 'ender_pearl', 'air', 'iron_pickaxe')}
        def creative(g, slot, name, n=1, parts=()):
            """parts: (component type, its value)"""
            if name is None:
                body = varint(0)
            else:
                body = varint(n) + varint(item[name] if isinstance(name, str) else name) + varint(len(parts)) + varint(0)
                for t, v in parts:
                    body += varint(ident('data_component_type', t)) + varint(len(v)) + v
            g.tell('set_creative_mode_slot', struct.pack('>h', slot) + body)
        def slots(g, since):
            with g.cond:
                seen = [d for _, n, d in g.seen[since:] if n == 'container_set_slot']
            out = []
            for d in seen:
                r = Reader(d)
                assert r.varint() == 0
                r.varint()
                out.append((struct.unpack('>h', r.take(2))[0], slot_of(r)))
            return out
        def worn(g, who, since):
            with g.cond:
                seen = [d for _, n, d in g.seen[since:] if n == 'set_equipment']
            out = []
            for d in seen:
                r = Reader(d)
                if r.varint() != who:
                    continue
                more = 128
                while more:
                    k = r.take(1)[0]
                    more, k = k & 128, k & 127
                    s = slot_of(r)
                    out.append((k, s))
                    if s and s[2]:
                        break
            return out
        def inv(n):
            return listed(h, f'inv {n}')
        def act(g, action):
            g.tell('player_action', varint(action) + pack_pos(0, 0, 0) + b'\0' + varint(0))
        def mode(n):
            h.do(f'mode {n}')
        def ready(name):
            g = Guest(h, name)
            g.wait('level_chunk_with_light', 30)
            g.tell('player_loaded')
            g.id = struct.unpack('>i', g.wait('login')[:4])[0]
            return g
        def rest():
            time.sleep(0.2)
        h.port = int(h.do('guests 1', 'port').split()[1])
        a = ready('Anna')
        steps(a, [2.5, 64.0, 2.5])
        b = ready('Berta')
        steps(b, [-2.5, 64.0, 2.5])
        whole = Reader(a.wait('container_set_content'))
        check('a new player has nothing', (whole.varint(), whole.varint(), whole.varint(), set(whole.data[whole.pos:])) == (0, 1, 46, {0}), whole.data.hex())

        # creative slots. An own numbering in window 0: 5..8 armour, 9..35, 36..44 hotbar, 45 off hand
        na, nb = a.count(), b.count()
        creative(a, 36, 'stone', 64)
        creative(a, 38, 'dirt', 5)
        creative(a, 9, 'ender_pearl', 16)
        creative(a, 5, 'iron_helmet')
        creative(a, 45, 'shield')
        rest()
        have, held = inv(0)
        check('creative slots arrive', {k: v[:2] for k, v in have.items()} == {0: ('stone', 64), 2: ('dirt', 5), 9: ('ender_pearl', 16), 39: ('iron_helmet', 1), 40: ('shield', 1)} and held == 0, have)
        check('he is not told what he said', slots(a, na) == [], slots(a, na))
        check('the other sees what he wears and holds', sorted(worn(b, a.id, nb)) == sorted([(0, (item['stone'], 64, b'')), (5, (item['iron_helmet'], 1, b'')), (1, (item['shield'], 1, b''))]), worn(b, a.id, nb))
        check('he is not told of himself', worn(a, a.id, na) == [])
        check('his body has it on', {k: v[:2] for k, v in listed(h, 'gear 0').items()} == {0: ('stone', 64), 1: ('shield', 1), 5: ('iron_helmet', 1)}, listed(h, 'gear 0'))
        check('the host has nothing of it', inv(1)[0] == {}, inv(1))
        nb = b.count()
        a.tell('set_carried_item', struct.pack('>h', 2))
        rest()
        check('another slot in the hand', inv(0)[1] == 2 and worn(b, a.id, nb) == [(0, (item['dirt'], 5, b''))], (inv(0)[1], worn(b, a.id, nb)))
        a.tell('set_carried_item', struct.pack('>h', 9))
        a.tell('set_carried_item', struct.pack('>h', -1))
        rest()
        check('no slot 9 and no slot -1', inv(0)[1] == 2)
        c = ready('Carla')                      # who comes later is told too
        steps(c, [0.5, 64.0, 3.5])
        check('who comes later sees it too', sorted(worn(c, a.id, 0)) == sorted([(0, (item['dirt'], 5, b'')), (1, (item['shield'], 1, b'')), (5, (item['iron_helmet'], 1, b''))]), worn(c, a.id, 0))
        c.leave()

        # components: sharpness 3 and a damage, compared with the same item of the host's own commands
        sharp = varint(1) + varint(ident('enchantment', 'sharpness')) + varint(3)
        nb = b.count()
        creative(a, 38, 'diamond_sword', 1, [('enchantments', sharp), ('damage', varint(7))])
        rest()
        got = inv(0)[0][2]
        h.do('/summon item 4 64 4 {Item:{id:"minecraft:diamond_sword",count:1,components:{"minecraft:enchantments":{"minecraft:sharpness":3},"minecraft:damage":7}},PickupDelay:32767}', 'host')
        own = [v for v in listed(h, 'items').values() if v[0] == 'diamond_sword']
        check('components become ours', own and got == own[0] and got[2] == 7 and got[3] > 0, (got, own))
        seen = worn(b, a.id, nb)
        want = varint(2) + varint(0)
        parts = {ident('data_component_type', 'enchantments'): sharp, ident('data_component_type', 'damage'): varint(7)}
        check('and go out again', len(seen) == 1 and seen[0][1][:2] == (item['diamond_sword'], 1) and seen[0][1][2] in
              [want + b''.join(varint(t) + parts[t] for t in o) for o in (sorted(parts), sorted(parts, reverse=True))], seen)
        h.do('/kill @e[type=item]', 'host')

        # throwing
        a.tell('set_carried_item', struct.pack('>h', 0))
        rest()
        na = a.count()
        act(a, 5)
        rest()
        check('one is thrown', inv(0)[0][0][:2] == ('stone', 63) and [v[:2] for v in listed(h, 'items').values()] == [('stone', 1)], (inv(0), listed(h, 'items')))
        check('he knows that already', slots(a, na) == [], slots(a, na))
        act(a, 4)
        rest()
        check('and all of them', 0 not in inv(0)[0] and sorted(v[1] for v in listed(h, 'items').values()) in ([1, 63], [64]), listed(h, 'items'))
        act(a, 5)
        rest()
        check('nothing from an empty hand', sum(v[1] for v in listed(h, 'items').values()) == 64)
        h.do('/kill @e[type=item]', 'host')
        creative(a, -1, 'dirt', 3)
        rest()
        check('out of the creative screen', [v[:2] for v in listed(h, 'items').values()] == [('dirt', 3)], listed(h, 'items'))
        h.do('/kill @e[type=item]', 'host')
        # 20 for each, no more from 1480 on, one less every tick
        for _ in range(90):
            creative(a, -1, 'dirt', 1)
        rest()
        n = sum(v[1] for v in listed(h, 'items').values())
        check('not without an end', 70 <= n <= 78, n)
        h.do('/kill @e[type=item]', 'host')

        # hands
        na = a.count()
        a.tell('set_carried_item', struct.pack('>h', 2))
        act(a, 8)
        rest()
        have = inv(0)[0]
        check('hands change places', have[2][0] == 'shield' and have[40][0] == 'diamond_sword', have)
        told = slots(a, na)
        check('he is told of both', [(s, i[0]) for s, i in told] == [(38, item['shield']), (45, item['diamond_sword'])], told)

        # picking blocks: found in the inventory, or new in creative mode; the slot comes back
        h.do('/setblock 3 64 3 minecraft:dirt', 'host')
        h.do('/setblock 3 65 3 minecraft:ender_chest', 'host')
        rest()
        na = a.count()
        a.tell('pick_item_from_block', pack_pos(3, 64, 3) + b'\0')
        d = a.wait('set_held_slot', since=na)
        rest()
        have, held = inv(0)
        check('a picked block is in the hand', have[held][:2] == ('dirt', 1) and Reader(d).varint() == held, (have, held, d))
        check('and he is told the slot', (36 + held, (item['dirt'], 1, b'')) in slots(a, na), slots(a, na))
        na = a.count()
        a.tell('pick_item_from_block', pack_pos(3, 64, 40) + b'\0')
        a.tell('pick_item_from_block', pack_pos(3, 70, 3) + b'\0')
        rest()
        check('not from far away, and no air', 'set_held_slot' not in a.names(na))

        # what a creative player may say
        have = inv(0)[0]
        for slot, name, n in ((0, 'dirt', 1), (46, 'dirt', 1), (300, 'dirt', 1), (-300, None, 0), (40, 'dirt', 65), (40, 'diamond_sword', 2), (40, 'ender_pearl', 17)):
            creative(a, slot, name, n)
        rest()
        check('no other slots, no larger stacks', inv(0)[0] == have and not listed(h, 'items'), inv(0)[0])
        creative(a, 40, 'air', 1)
        creative(a, 36 + held, None)
        rest()
        check('an empty slot', held not in inv(0)[0] and 4 not in inv(0)[0], inv(0)[0])
        for name, bad in (('Dora', ('dirt', 100)), ('Emma', (99999, 1))):
            g = ready(name)
            creative(g, 36, *bad)
            why = g.kicked()
            check(f'{bad} is no packet', 'Internal Exception' in json.dumps(why), why)
        g = ready('Frida')
        g.tell('set_creative_mode_slot', struct.pack('>h', 36) + varint(1) + varint(item['dirt']) + varint(1) + varint(0) + varint(100000))
        check('nor an unknown component', 'Internal Exception' in json.dumps(g.kicked()))

        # the host's gear, and a survival player
        nb = b.count()
        h.do('/item replace entity @s weapon.mainhand with minecraft:iron_pickaxe', 'host')
        rest()
        host = ({Reader(d).varint() for _, n, d in b.seen if n == 'add_entity'} - {a.id, c.id}).pop()
        seen = [d for _, n, d in b.seen[nb:] if n == 'set_equipment']
        check('they see what the host holds', seen == [varint(host) + b'\0' + varint(1) + varint(item['iron_pickaxe']) + b'\0\0'], [d.hex() for d in seen])
        h.do('/gamemode survival Anna', 'host')
        a.leave()
        b.leave()
        rest()
        h.port = int(h.do('guests 0', 'port ').split()[1])
        s = Guest(h, 'Sina')
        s.wait('level_chunk_with_light', 30)
        s.tell('player_loaded')
        creative(s, 36, 'stone', 64)
        rest()
        check('only in creative mode', inv(0)[0] == {}, inv(0))
        na = s.count()
        s.tell('pick_item_from_block', pack_pos(0, 63, 0) + b'\0')
        rest()
        check('a pick gives nothing in survival mode', inv(0)[0] == {} and 'set_held_slot' in s.names(na), (inv(0), s.names(na)))


def part_menus():
    """clicks of a guest in his own inventory: handleContainerClick, AbstractContainerMenu"""
    with Host(90) as h:
        def ident(reg, name):
            return int(h.do(f'id minecraft:{reg} minecraft:{name}', 'id').split()[1])
        names = ('stone', 'dirt', 'oak_log', 'oak_planks', 'crafting_table', 'diamond_sword', 'iron_helmet', 'stick')
        item = {n: ident('item', n) for n in names}
        back = {v: k for k, v in item.items()}
        h.port = int(h.do('guests 1', 'port').split()[1])
        g = Guest(h, 'Anna')
        g.wait('level_chunk_with_light', 30)
        g.tell('player_loaded')
        steps(g, [2.5, 64.0, 2.5])
        state = [Reader(g.wait('container_set_content'))]
        state[0].varint()
        state[0] = state[0].varint()

        def fill(slot, name, n=1, parts=()):
            body = varint(0) if name is None else varint(n) + varint(item[name]) + varint(len(parts)) + varint(0) + \
                b''.join(varint(ident('data_component_type', t)) + varint(len(v)) + v for t, v in parts)
            g.tell('set_creative_mode_slot', struct.pack('>h', slot) + body)

        def hashed(s, extra=b'\0\0'):
            return b'\0' if s is None else b'\1' + varint(item[s[0]]) + varint(s[1]) + extra

        def click(slot, button, mode, changed, carried, window=0, number=None):
            """-> what the server said to it: [('content',) | ('cursor', stack) | (slot, stack)]"""
            n = g.count()
            g.tell('container_click', varint(window) + varint(state[0] if number is None else number) + struct.pack('>hb', slot, button) + varint(mode) +
                   varint(len(changed)) + b''.join(struct.pack('>h', k) + hashed(v) for k, v in changed.items()) + hashed(carried))
            time.sleep(0.17)
            return told(n)

        def told(n):
            with g.cond:
                seen = [(k, d) for _, k, d in g.seen[n:]]
            out = []
            for k, d in seen:
                r = Reader(d)
                if k == 'container_set_slot':
                    w, state[0] = r.varint(), r.varint()
                    at, s = struct.unpack('>h', r.take(2))[0], slot_of(r)
                    out.append((at if w == 0 else (w, at), s and (back.get(s[0]), s[1])))
                elif k == 'set_cursor_item':
                    s = slot_of(r)
                    out.append(('cursor', s and (back.get(s[0]), s[1])))
                elif k == 'container_set_content':
                    r.varint()
                    state[0] = r.varint()
                    out.append(('content',))
            return out

        def have():
            return {k: v[:2] for k, v in listed(h, 'inv 0')[0].items()}

        def dropped():
            out = sorted(v[:2] for v in listed(h, 'items').values())
            h.do('/kill @e[type=item]', 'host')
            return out
        fill(36, 'stone', 64)
        fill(37, 'dirt', 10)
        time.sleep(0.15)
        # what he guessed right is not told again
        check('a stack is taken', click(36, 0, 0, {36: None}, ('stone', 64)) == [] and have() == {1: ('dirt', 10)}, have())
        check('half of another is put down one by one', click(9, 1, 0, {9: ('stone', 1)}, ('stone', 63)) == [] and have()[9] == ('stone', 1), have())
        check('and the rest', click(10, 0, 0, {10: ('stone', 63)}, None) == [] and have() == {1: ('dirt', 10), 9: ('stone', 1), 10: ('stone', 63)}, have())
        check('half of a stack is taken', click(37, 1, 0, {37: ('dirt', 5)}, ('dirt', 5)) == [] and have()[1] == ('dirt', 5), have())
        # what he guessed wrong is
        t = click(38, 0, 0, {38: ('dirt', 4), 40: ('stone', 2)}, ('dirt', 1))
        check('wrong guesses are put right', sorted(t, key=str) == sorted([(38, ('dirt', 5)), (40, None), ('cursor', None)], key=str) and have()[2] == ('dirt', 5), t)
        t = click(9, 0, 1, {}, None)
        check('what he does not guess he is told', sorted(t) == [(9, None), (36, ('stone', 1))], (t, have()))
        now = have()
        t = click(38, 0, 0, {38: None}, ('dirt', 5), number=state[0] + 7)
        check('an old state gets everything again', t == [('content',)] and 2 not in have(), (t, have()))
        click(38, 0, 0, {38: ('dirt', 5)}, None)
        check('put back', have() == now, (now, have()))
        # swap, double click, drag
        check('a number key', click(37, 5, 2, {37: None, 41: ('dirt', 5)}, None) == [] and have()[5] == ('dirt', 5), have())
        check('the off hand key', click(41, 40, 2, {41: None, 45: ('dirt', 5)}, None) == [] and have()[40] == ('dirt', 5), have())
        click(45, 0, 0, {45: None}, ('dirt', 5))
        check('a double click gathers', click(45, 0, 6, {38: None}, ('dirt', 10)) == [] and not any(v[0] == 'dirt' for v in have().values()), have())
        click(-999, 0, 5, {}, ('dirt', 10))
        for k in (20, 21, 22):
            click(k, 1, 5, {}, ('dirt', 10))
        t = click(-999, 2, 5, {20: ('dirt', 3), 21: ('dirt', 3), 22: ('dirt', 3)}, ('dirt', 1))
        check('a drag shares it out', t == [] and [have()[k] for k in (20, 21, 22)] == [('dirt', 3)] * 3, (t, have()))
        # out of the window, and by key
        check('thrown out of the window', click(-999, 0, 0, {}, None) == [] and dropped() == [('dirt', 1)])
        check('one by key', click(20, 0, 4, {20: ('dirt', 2)}, None) == [] and dropped() == [('dirt', 1)] and have()[20] == ('dirt', 2), have())
        check('the stack by key', click(21, 1, 4, {21: None}, None) == [] and dropped() == [('dirt', 3)] and 21 not in have(), have())
        # his crafting grid
        for k in list(have()):
            fill(k + 36 if k < 9 else k, None)
        fill(9, 'oak_log', 3)
        time.sleep(0.15)
        click(9, 0, 0, {9: None}, ('oak_log', 3))
        t = click(1, 1, 0, {1: ('oak_log', 1)}, ('oak_log', 2))
        check('the result of the grid comes from here', t == [(0, ('oak_planks', 4))], t)
        t = click(0, 0, 0, {}, ('oak_log', 2))
        check('not taken with something else on the mouse', t == [] and have() == {}, (t, have()))
        click(9, 0, 0, {9: ('oak_log', 2)}, None)
        t = click(0, 0, 0, {0: None, 1: None}, ('oak_planks', 4))
        check('taken', t == [], t)
        for k in (1, 2, 3, 4):
            t = click(k, 1, 0, {k: ('oak_planks', 1)}, ('oak_planks', 4 - k) if k < 4 else None)
        check('a table', (0, ('crafting_table', 1)) in t, t)
        click(9, 0, 0, {9: None}, ('oak_log', 2))
        n = g.count()
        g.tell('container_close', varint(0))
        time.sleep(0.2)
        t = told(n)
        check('a closing inventory gives back', sorted(have().values()) == [('oak_log', 2), ('oak_planks', 4)] and ('cursor', None) in t, (have(), t))
        # what the grid held is his again on both sides
        check('and tells where', sorted((k - 36 if k >= 36 else k, v) for k, v in t if k != 'cursor' and k > 4) == sorted(have().items()) and {k for k, v in t if k != 'cursor' and k < 5 and not v} == {0, 1, 2, 3, 4}, (t, have()))
        # armour
        fill(20, 'iron_helmet')
        time.sleep(0.12)
        t = click(20, 0, 1, {20: None, 5: ('iron_helmet', 1)}, None)
        check('armour goes where it belongs', t == [] and have()[39] == ('iron_helmet', 1), (t, have()))
        # components: his hash of them is not worked out here in every case; then he is told again
        fill(21, 'diamond_sword', 1, [('enchantments', varint(1) + varint(ident('enchantment', 'sharpness')) + varint(3))])
        time.sleep(0.12)
        t = click(21, 0, 0, {21: None}, ('diamond_sword', 1))
        check('a stack that he describes wrongly comes again', t == [('cursor', ('diamond_sword', 1))], t)
        click(21, 0, 0, {21: ('diamond_sword', 1)}, None)
        # what is no click
        now = have()
        check('another window', click(20, 0, 0, {20: None}, None, window=5) == [] and have() == now)
        click(46, 0, 0, {}, None)
        click(-1, 0, 0, {}, None)
        click(-7, 0, 0, {}, None)
        click(32767, 1, 2, {}, None)
        click(9, 77, 2, {}, None)
        click(9, -5, 2, {}, None)
        check('slots that are not there', have() == now and dropped() == [], have())
        click(21, 0, 0, {}, None)               # leaves with it on the mouse
        g.leave()
        time.sleep(0.3)
        g = Guest(h, 'Bo')
        g.wait('level_chunk_with_light', 30)
        g.tell('container_click', varint(0) + varint(1) + struct.pack('>hb', 9, 0) + varint(7) + varint(0) + b'\0')
        check('no seventh kind', 'Internal Exception' in json.dumps(g.kicked()))
        g = Guest(h, 'Cy')
        g.wait('level_chunk_with_light', 30)
        g.tell('container_click', varint(0) + varint(1) + struct.pack('>hb', 9, 0) + varint(0) + varint(129) + b'\0' * 400)
        check('no more than 128 slots', 'Internal Exception' in json.dumps(g.kicked()))


def worn_of(r):
    """a stack among others in one packet -> None or (item, count, damage); knows no component but the damage and a plain potion"""
    n = r.varint()
    if n <= 0:
        return None
    item, add, rem, damage = r.varint(), r.varint(), r.varint(), 0
    for _ in range(add):
        kind = r.varint()
        assert kind in (Eyes.DAMAGE, Eyes.POTION), 'a component the test does not know'
        if kind == Eyes.DAMAGE:
            damage = r.varint()
        else:
            assert r.take(1) == b'\x01'
            r.varint()
            assert r.take(3) == bytes(3), 'a colour, effects or a name of its own'
    assert not rem
    return item, n, damage


class Eyes:
    """what a client makes of the packets about entities: nothing is known but by them"""
    READ = {0: lambda r: struct.unpack('b', r.take(1))[0], 2: lambda r: r.varlong(), 3: lambda r: struct.unpack('>f', r.take(4))[0], 4: lambda r: r.string(),
            5: lambda r: nbt(r), 6: lambda r: nbt(r) if r.take(1)[0] else None, 7: worn_of, 8: lambda r: r.take(1)[0] != 0,
            9: lambda r: struct.unpack('>3f', r.take(12)), 10: lambda r: r.take(8), 11: lambda r: r.take(8) if r.take(1)[0] else None,
            13: lambda r: r.take(16) if r.take(1)[0] else None, 16: lambda r: (r.varint(), r.take(4)), 18: lambda r: (r.varint(), r.varint(), r.varint())}

    DAMAGE = POTION = None      # their numbers among the component types

    def __init__(self, g):
        self.g, self.at, self.all, self.wrong = g, 0, {}, []
        self.heard, self.on, self.lead = [], {}, {}             # what happened, who sits on what, who is on whose lead

    def look(self):
        with self.g.cond:
            new, self.at = self.g.seen[self.at:], len(self.g.seen)
        for _, n, d in new:
            try:
                self.one(n, d)
            except Exception as e:
                raise AssertionError(f'{n} {d.hex()}: {e!r}')
        return self.all

    def one(self, n, d):
        for _ in (0,):
            r = Reader(d)
            if n == 'add_entity':
                e = {'id': r.varint(), 'uuid': r.take(16), 'kind': r.varint(), 'pos': list(struct.unpack('>3d', r.take(24)))}
                e['vel'] = lpvec(r)
                e['pitch'], e['yaw'], e['head'] = r.take(3)
                e['data'], e['meta'], e['gear'], e['said'] = r.varint(), {}, {}, collections.Counter()
                r.end()
                if e['id'] in self.all or any(e['uuid'] == o['uuid'] for o in self.all.values()):
                    self.wrong.append(f'twice: {e}')
                self.all[e['id']] = e
                continue
            if n == 'remove_entities':
                for _ in range(r.varint()):
                    if not self.all.pop(i := r.varint(), None):
                        self.wrong.append(f'not there: {i}')
                continue
            if n in ('set_passengers', 'set_entity_link', 'damage_event', 'entity_event', 'swing_animation', 'take_item_entity', 'projectile_power'):
                i, *more = {'set_passengers': lambda: (r.varint(), [r.varint() for _ in range(r.varint())]),
                            'set_entity_link': lambda: struct.unpack('>2i', r.take(8)),
                            'damage_event': lambda: (r.varint(), r.varint(), r.varint(), r.varint(), r.take(1)[0]),
                            'entity_event': lambda: struct.unpack('>iB', r.take(5)),
                            'swing_animation': lambda: (r.varint(), r.varint(), r.varint(), r.varint()),
                            'take_item_entity': lambda: (r.varint(), r.varint(), r.varint()),
                            'projectile_power': lambda: (r.varint(), *struct.unpack('>d', r.take(8)))}[n]()
                r.end()
                if i not in self.all and i != self.g.me:
                    self.wrong.append(f'{n} of {i}, who is not there')
                self.heard.append((n, i, *more))
                if n == 'set_passengers':
                    self.on[i] = more[0]
                if n == 'set_entity_link':
                    self.lead[i] = more[0]
                continue
            if n not in ('move_entity_pos', 'move_entity_pos_rot', 'move_entity_rot', 'entity_position_sync', 'rotate_head', 'set_entity_motion', 'set_entity_data', 'set_equipment'):
                continue
            i = r.varint()
            e = self.all.get(i)
            if not e:
                if i != self.g.me:
                    self.wrong.append(f'{n} of {i}, who is not there')
                continue
            e['said'][n] += 1
            if n in ('move_entity_pos', 'move_entity_pos_rot'):
                e['ground'] = r.varint()
                # a client keeps the place on the grid and adds to it: VecDeltaCodec.decode
                e['pos'] = [math.floor(p * 4096 + 0.5) / 4096 + q / 4096 if q else p for p, q in zip(e['pos'], struct.unpack('>3h', r.take(6)))]
            if n == 'move_entity_rot':
                e['ground'] = r.take(1)[0]
            if n in ('move_entity_rot', 'move_entity_pos_rot'):
                e['yaw'], e['pitch'] = r.take(2)
            if n == 'entity_position_sync':
                assert r.varint() == 0
                e['pos'] = list(struct.unpack('>3d', r.take(24)))
                a, b, c = struct.unpack('>3f', r.take(12))
                e['yaw'], e['pitch'], e['ground'] = pack(a), pack(b), r.take(1)[0]
            if n == 'rotate_head':
                e['head'] = r.take(1)[0]
            if n == 'set_entity_motion':
                e['vel'] = lpvec(r)
            if n == 'set_entity_data':
                while (k := r.take(1)[0]) != 255:
                    t = r.varint()
                    e['meta'][k] = self.READ.get(t, lambda r: r.varint())(r)
            if n == 'set_equipment':
                more = 128
                while more:
                    k = r.take(1)[0]
                    more, k = k & 128, k & 127
                    e['gear'][k] = worn_of(r)
            r.end()


def pack(degrees):
    return math.floor(degrees * 256 / 360) & 255


def lpvec(r):
    """lpvec3 of horizon-protocol/src/buf.rs"""
    a = r.take(1)[0]
    if a == 0:
        return (0.0, 0.0, 0.0)
    b = r.take(1)[0]
    v = struct.unpack('>I', r.take(4))[0] << 16 | b << 8 | a
    scale = v & 3 | (r.varint() << 2 if v & 4 else 0)
    return tuple(min((v >> k & 32767), 32766) * 2 / 32766 * scale - scale for k in (3, 18, 33))


def entities(h):
    """the entities of the host that are no players, as after its last tick"""
    h.p.stdin.write('ents\n')
    h.p.stdin.flush()
    out = {}
    while (text := h.wait('')) != 'end':
        w = text.split()
        if w[0] == 'ent':
            v = [float(x) for x in w[3:13]]
            out[int(w[1])] = dict(kind=w[2].split(':')[1], pos=v[:3], yaw=pack(v[3]), pitch=pack(v[4]), head=pack(v[5]), vel=v[6:9], health=v[9], flags=int(w[13]))
    return out


def part_mobs():
    """items, orbs and mobs: a guest who adds up what he is told has each where the host has it"""
    with Host(120) as h:
        def ident(reg, name):
            return int(h.do(f'id minecraft:{reg} minecraft:{name}', 'id').split()[1])
        def types():
            return {ident('entity_type', n): n for n in sorted({e['kind'] for e in entities(h).values()})}
        def same(g, near=1 / 4096, what=('yaw', 'pitch', 'ground')):
            """what is different between the host's entities and those g knows"""
            real, mine, kinds = entities(h), g.eyes.look(), types()
            mine = {i: e for i, e in mine.items() if e['kind'] != player}
            out = [f'only here {sorted((i, real[i]["kind"]) for i in real.keys() - mine.keys())}, only there {sorted(mine.keys() - real.keys())}'] if real.keys() != mine.keys() else []
            for i in real.keys() & mine.keys():
                a, b = real[i], mine[i]
                if kinds.get(b['kind']) != a['kind']:
                    out.append(f'{i} is a {a["kind"]}, not {b["kind"]}')
                if max(abs(p - q) for p, q in zip(a['pos'], b['pos'])) > near:
                    out.append(f'{a["kind"]} {i} is at {a["pos"]}, not {b["pos"]}')
                for k in ('yaw', 'pitch'):
                    if k in what and a[k] != b[k]:
                        out.append(f'{a["kind"]} {i}: {k} {a[k]}, not {b[k]}')
                if a['health'] > 0 and a['head'] != b['head']:
                    out.append(f'{a["kind"]} {i}: head {a["head"]}, not {b["head"]}')
                if a['kind'] not in ('item', 'experience_orb') and abs(b['meta'].get(9, 1.0) - a['health']) > 1e-6:
                    out.append(f'{a["kind"]} {i}: health {a["health"]}, not {b["meta"].get(9)}')
                if 'ground' in what and 'ground' in b and b['ground'] != a['flags'] >> 1 & 1:
                    out.append(f'{a["kind"]} {i}: ground {b["ground"]}')
            return out + g.eyes.wrong
        def guest(name):
            g = Guest(h, name)
            g.me = struct.unpack('>i', g.wait('login')[:4])[0]
            g.eyes = Eyes(g)
            g.wait('chunk_batch_finished', 1)
            return g
        def one(g, name):
            kind = ident('entity_type', name)
            return next((e for e in g.eyes.look().values() if e['kind'] == kind), None)
        def soon(what, limit=4):
            """what() as soon as it is true, or what it is after the limit"""
            end = time.time() + limit
            while not (r := what()) and time.time() < end:
                time.sleep(0.05)
            return r
        def agree(g, limit=6, *how):
            """the differences that are still there after the limit; none as soon as there are none in two looks"""
            end = time.time() + limit
            while (r := same(g, *how) or (time.sleep(0.15), same(g, *how))[1]) and time.time() < end:
                time.sleep(0.05)
            return r
        player, Eyes.DAMAGE = ident('entity_type', 'player'), ident('data_component_type', 'damage')
        item = {n: ident('item', n) for n in ('diamond', 'stick', 'iron_helmet', 'iron_sword', 'stone')}
        h.do('put 0.5 64 0.5 0 0')
        h.do('/gamerule spawn_mobs false')
        h.do('/kill @e[type=!player]')
        # still ones that were there before he came
        h.do('/summon item 3.3 64 3.7 {Item:{id:"minecraft:diamond",count:3},Motion:[0.0,0.0,0.0]}')
        h.do('/summon experience_orb 5.25 64 -6.5 {Value:17}')
        h.do('/summon cow -5.5 64 -5.5 {NoAI:1b,Rotation:[90f,10f]}')
        h.do('/summon zombie -6.5 64 5.5 {NoAI:1b,IsBaby:1b,CustomName:"Anton",CustomNameVisible:1b,equipment:{head:{id:"minecraft:iron_helmet",count:1},mainhand:{id:"minecraft:iron_sword",count:1}}}')
        time.sleep(0.3)
        a = guest('Anna')
        wrong = agree(a)
        by = {e['kind']: e for e in entities(h).values()}
        check('all four are there, where they are', len(by) == 4 and not wrong, wrong or by)
        check('the item is three diamonds', one(a, 'item')['meta'].get(8) == (item['diamond'], 3, 0), one(a, 'item'))
        check('the orb has its value', one(a, 'experience_orb')['meta'].get(8) == 17, one(a, 'experience_orb'))
        z = one(a, 'zombie')
        check('a baby with a name that shows and no wits', (z['meta'].get(16), z['meta'].get(2), z['meta'].get(3), z['meta'].get(15, 0) & 1) == (True, 'Anton', True, 1), z)
        check('... in a helmet, with a sword', {k: v and v[:2] for k, v in z['gear'].items()} == {5: (item['iron_helmet'], 1), 0: (item['iron_sword'], 1)}, z['gear'])
        check('a cow has nothing but what cows have', set(one(a, 'cow')['meta']) == {9, 15}, one(a, 'cow'))
        # what falls and slides, told in steps; and somebody who comes while it moves
        h.do('/summon item 1.1 80 2.2 {Item:{id:"minecraft:stick",count:1},Motion:[0.21,0.1,0.13]}')
        h.do('/summon pig 7.3 75 7.7 {NoAI:0b}')
        for k in range(6):
            h.do(f'/summon item {k / 3} {70 + k} -4.4 {{Item:{{id:"minecraft:stone",count:{k + 1}}},Motion:[0.0{k},0.1,-0.1{k}]}}')
        time.sleep(0.35)
        b = guest('Berta')
        far = max((max(abs(p - q) for p, q in zip(e['pos'], b.eyes.look()[i]['pos'])) for i, e in entities(h).items() if i in b.eyes.all), default=99)
        time.sleep(1.5)
        for n, g in (('who was there', a), ('who came later', b)):
            h.do('/tick freeze')
            wrong = agree(g, 4, 1.0, ())
            check(f'items that fell are where they lie, for the one {n}', not wrong, wrong)
            h.do('/tick unfreeze')
        # mobs that walk: at rest they are where they are
        for k in range(12):
            h.do(f'/summon {("sheep", "chicken", "cow", "spider")[k % 4]} {-8 + k * 1.4:.2f} 64 8.5')
        time.sleep(4)
        said = sum((e['said'] for e in a.eyes.look().values()), collections.Counter())
        check('they move in steps', said['move_entity_pos'] + said['move_entity_pos_rot'] > 60 and said['rotate_head'] > 10 and said['set_entity_motion'] > 10, said)
        h.do('/execute as @e[type=!player] run data merge entity @s {NoAI:1b,Motion:[0.0,0.0,0.0]}')
        for n, g in (('one', a), ('other', b)):
            wrong = agree(g)
            check(f'when they stand still the {n} has all where they are', not wrong, wrong)
        # changes
        h.do('/data merge entity @e[type=pig,limit=1] {CustomName:"Berta",Glowing:1b,Health:3f}')
        p = soon(lambda: (e := one(a, 'pig')) and e['meta'].get(2) and e)
        check('a name, a glow and less health are told', (p['meta'].get(2), p['meta'].get(0), p['meta'].get(9)) == ('Berta', 64, 3.0), p)
        h.do('/item replace entity @e[type=zombie] weapon.mainhand with minecraft:stick')
        h.do('/item replace entity @e[type=zombie] armor.head with minecraft:air')
        soon(lambda: one(a, 'zombie')['gear'].get(5, 1) is None)
        check('another thing in the hand, the helmet off', {k: v and v[:2] for k, v in one(a, 'zombie')['gear'].items()} == {5: None, 0: (item['stick'], 1)}, one(a, 'zombie')['gear'])
        # gone, one that takes its place in the memory, out of reach and back
        ids = set(entities(h))
        h.do('/kill @e[type=item]')
        h.do('/summon item 2.5 64 4.5 {Item:{id:"minecraft:stone",count:9}}')
        wrong = agree(a)
        check('killed items are gone, a new one has a new number', not wrong and one(a, 'item')['id'] not in ids, wrong or one(a, 'item'))
        # an item is shown up to 6 chunks away (EntityType.ITEM, clientTrackingRange): 96 blocks along x and z
        lone = one(a, 'item')['id']
        for z, there in ((95.0, True), (98.5, False), (90.5, True)):
            h.do(f'/tp @e[type=item,limit=1] 0.5 90 {z}')
            if there:
                ok = soon(lambda: lone in a.eyes.look() and lone in b.eyes.look() and abs(a.eyes.all[lone]['pos'][2] - z) < 1)
            else:
                ok = soon(lambda: lone not in a.eyes.look() and lone not in b.eyes.look())
            check(f'an item {z} blocks away is {"there" if there else "gone"}', ok, a.eyes.all.get(lone))
        wrong = a.eyes.wrong + b.eyes.wrong
        check('nothing was told of what is not there, nothing came twice', not wrong, wrong[:5])
        a.leave()
        time.sleep(0.3)
        c = guest('Carla')
        wrong = agree(c)
        check('who takes a place that was free sees all of it', not wrong, wrong)
        b.leave()
        c.leave()


# what a guest reads of each species: how it is summoned, then index: value. From lan/mod.rs mob_variant_meta, mob_meta_sync,
# mob_raider_meta. A name instead of a number: (registry, name)
LOOKS = {
    'pig': ('variant:"minecraft:cold",Age:-20000,AgeLocked:1b', {16: True, 17: True, 19: ('pig_variant', 'cold')}),
    'cow': ('variant:"minecraft:warm"', {18: ('cow_variant', 'warm')}),
    'chicken': ('variant:"minecraft:cold"', {18: ('chicken_variant', 'cold')}),
    'sheep': ('Color:11b,Sheared:1b', {18: 27}),
    'rabbit': ('RabbitType:4', {18: 4}),
    'cat': ('variant:"minecraft:jellie",CollarColor:3b,Owner:[I;1,2,3,4],Sitting:1b', {18: 5, 19: struct.pack('>4i', 1, 2, 3, 4), 20: ('cat_variant', 'jellie'), 23: 3}),
    'wolf': ('variant:"minecraft:rusty",CollarColor:9b,Owner:[I;5,6,7,8]', {18: 4, 19: struct.pack('>4i', 5, 6, 7, 8), 21: 9, 23: ('wolf_variant', 'rusty')}),
    'horse': ('Variant:772,Tame:1b', {18: 2, 19: 772}),
    'squid': ('LeftHanded:1b', {15: 3}),
    'bat': ('BatFlags:1b', {16: 1}),
    'salmon': ('type:"large"', {17: 2}),
    'villager': ('VillagerData:{type:"minecraft:snow",profession:"minecraft:librarian",level:3}', {19: (('villager_type', 'snow'), ('villager_profession', 'librarian'), 3)}),
    'snow_golem': ('Pumpkin:0b', {16: 0}),
    'mooshroom': ('Type:"brown"', {18: 1}),
    'fox': ('Type:"snow",Sleeping:1b,LeftHanded:1b', {15: 3, 18: 1, 19: 32}),
    'panda': ('MainGene:"playful",HiddenGene:"weak"', {21: 3, 22: 5}),
    'turtle': ('has_egg:1b', {18: True}),
    'goat': ('HasLeftHorn:0b', {19: False}),
    'axolotl': ('Variant:3', {18: 3}),
    'parrot': ('Variant:2,Owner:[I;9,8,7,6]', {18: 4, 19: struct.pack('>4i', 9, 8, 7, 6), 20: 2}),
    'nautilus': ('Owner:[I;9,8,7,6]', {18: 4, 19: struct.pack('>4i', 9, 8, 7, 6)}),
    'zombie_nautilus': ('variant:"minecraft:warm"', {21: ('zombie_nautilus_variant', 'warm')}),
    'frog': ('variant:"minecraft:cold"', {18: ('frog_variant', 'cold')}),
    'armadillo': ('state:"scared"', {18: 2}),
    'ocelot': ('Trusting:1b', {18: True}),
    'bee': ('HasNectar:1b,HasStung:1b', {18: 12}),
    'glow_squid': ('DarkTicksRemaining:20000', {18: range(19000, 20001)}),
    'pufferfish': ('PuffState:2', {17: 2}),
    'tropical_fish': ('Variant:67371265', {17: 67371265}),
    'copper_golem': ('weather_state:"oxidized"', {16: 3}),
    'slime': ('Size:2', {18: 3}),
    'magma_cube': ('Size:3', {18: 4}),
    'phantom': ('size:5', {16: 5}),
    'creeper': ('powered:1b', {16: -1 & 0xffffffff, 17: True}),
    'enderman': ('carriedBlockState:{Name:"minecraft:melon"}', {16: ('state', 'melon')}),
    'zombie': ('IsBaby:1b,LeftHanded:1b,DrownedConversionTime:300', {15: 3, 16: True, 18: True}),
    'husk': ('IsBaby:1b', {16: True}),
    'skeleton': ('StrayConversionTime:200', {16: True}),
    'bogged': ('sheared:1b', {16: True}),
    'zombie_villager': ('VillagerData:{type:"minecraft:taiga",profession:"minecraft:farmer",level:2},ConversionTime:3000', {20: True, 21: (('villager_type', 'taiga'), ('villager_profession', 'farmer'), 2)}),
    'hoglin': ('IsImmuneToZombification:1b,Age:-20000', {16: True, 18: True}),
    'piglin': ('IsImmuneToZombification:1b,IsBaby:1b', {16: True, 17: True}),
    'shulker': ('Color:5b,Peek:30b', {17: 30, 18: 5}),
    'wither': ('Invul:150', {19: 150}),
}


# not in the game yet: their modules are written, but not linked
NEEDS = {'nautilus': 'animal_water_nautilus', 'zombie_nautilus': 'animal_water_nautilus', 'copper_golem': 'animal_land_golem'}


def part_looks():
    """each species with values of its own, as a guest reads them"""
    with Host(60) as h:
        def ident(reg, name):
            return int(h.do(f'id minecraft:{reg} minecraft:{name}', 'id').split()[1])
        h.do('put 0.5 64 0.5 0 0')
        for c in ('gamerule spawn_mobs false', 'difficulty normal', 'time set midnight', 'kill @e[type=!player]'):
            h.do('/' + c)
        linked = re.search(r'MODS := ((?:.*\\\n)*.*)', (ROOT / 'Makefile').read_text()).group(1).split()
        names = [n for n in LOOKS if n not in NEEDS or NEEDS[n] in linked]
        print('      not in the game yet: ' + ', '.join(n for n in LOOKS if n not in names))
        for k, n in enumerate(names):
            h.do(f'/summon {n} {k % 10 * 4 - 18} 64 {k // 10 * 4 + 6} {{NoAI:1b,{LOOKS[n][0]}}}')
        g = Guest(h, 'Anna')
        g.me, g.eyes = struct.unpack('>i', g.wait('login')[:4])[0], Eyes(g)
        g.wait('chunk_batch_finished', 1)
        Eyes.DAMAGE = ident('data_component_type', 'damage')
        end = time.time() + 5
        while len(g.eyes.look()) < len(names) and time.time() < end:
            time.sleep(0.05)
        time.sleep(0.2)
        mine = {e['kind']: e for e in g.eyes.look().values()}
        def number(v):
            if isinstance(v, tuple) and v[0] == 'state':
                return v
            return ident(*v) if isinstance(v, tuple) and isinstance(v[0], str) else tuple(number(x) for x in v) if isinstance(v, tuple) else v
        for n in names:
            e = mine.get(ident('entity_type', n))
            want = {k: number(v) for k, v in LOOKS[n][1].items()}
            have = {k: e['meta'].get(k) for k in want} if e else None
            if n == 'enderman':                                 # the number a melon has in the world
                at = g.count()
                h.do('/setblock 3 70 3 minecraft:melon')
                r = Reader(g.wait('block_update', since=at))
                r.take(8)
                want = {16: r.varint()}
            good = have and all(have[k] in v if isinstance(v, range) else have[k] == v for k, v in want.items())
            check(f'{n}: {LOOKS[n][0][:50]}', good, (have, want, e and e['meta']))
        # a shulker holds on to a block behind it
        h.do('/setblock 20 70 19 minecraft:stone')
        h.do('/kill @e[type=shulker]')
        h.do('/summon shulker 20.5 70 20.5 {NoAI:1b,AttachFace:2b}')
        kind = ident('entity_type', 'shulker')
        end = time.time() + 3
        while not (e := [e['meta'].get(16) for e in g.eyes.look().values() if e['kind'] == kind and e['pos'][1] > 69]) and time.time() < end:
            time.sleep(0.05)
        check('a shulker at a wall', e == [2], e)
        # and one that comes with nothing of its own says nothing but what is always told
        always = {'salmon': 17, 'creeper': 16}
        h.do('/kill @e[type=!player]')
        plain = ('pig', 'cow', 'chicken', 'panda', 'goat', 'turtle', 'bee', 'allay', 'creeper', 'spider', 'zombie', 'skeleton', 'witch', 'pillager', 'evoker', 'vex',
                 'ravager', 'vindicator', 'guardian', 'breeze', 'warden', 'sniffer', 'happy_ghast', 'dolphin', 'cod', 'iron_golem', 'polar_bear', 'blaze', 'ghast', 'strider', 'camel', 'llama')
        time.sleep(1.5)
        for k, n in enumerate(plain):
            h.do(f'/summon {n} {k % 8 * 5 - 18} 64 {k // 8 * 5 + 6} {{NoAI:1b}}')
        end = time.time() + 5
        while len(g.eyes.look()) < len(plain) and time.time() < end:
            time.sleep(0.05)
        time.sleep(0.2)
        mine = {e['kind']: e for e in g.eyes.look().values()}
        for n in plain:
            e = mine.get(ident('entity_type', n))
            check(f'{n} as it comes: nothing out of place', e and max(e['meta'], default=0) <= 23, e and e['meta'])
        print('      ' + ', '.join(f'{n} {({k: v for k, v in mine[ident("entity_type", n)]["meta"].items() if k not in (9, 15)})}' for n in plain if ident('entity_type', n) in mine))
        check('nothing wrong was told', not g.eyes.wrong, g.eyes.wrong[:3])
        g.leave()


# what is no mob: its tags, then the number that comes with add_entity, or None, and the entries of its data a guest reads
SPEED = '{Item:{id:"minecraft:%s",count:1,components:{"minecraft:potion_contents":{potion:"minecraft:swiftness"}}}}'
OBJECTS = {
    'oak_boat': ('{}', 0, {}),
    'minecart': ('{DisplayState:{Name:"minecraft:tnt"},DisplayOffset:9}', 0, {11: ('state', 'tnt'), 12: 9}),
    'chest_minecart': ('{}', 0, {}),
    'furnace_minecart': ('{Fuel:3000s}', 0, {13: True}),
    'armor_stand': ('{Small:1b,ShowArms:1b,NoBasePlate:1b,Marker:1b,Invisible:1b,Pose:{Head:[10f,20f,30f]},CustomNameVisible:1b,CustomName:"Hi"}', 0,
                    {0: 32, 2: 'Hi', 3: True, 9: 20.0, 15: 29, 16: (10.0, 20.0, 30.0)}),
    'item_frame': ('{Fixed:1b,Facing:5b,Item:{id:"minecraft:stone",count:1},ItemRotation:3b}', 5, {8: 5, 9: ('item', 'stone'), 10: 3}),
    'glow_item_frame': ('{Fixed:1b,Facing:1b}', 1, {8: 1}),
    'painting': ('{facing:0b,variant:"minecraft:aztec"}', 3, {9: ('painting_variant', 'aztec', 1)}),
    'tnt': ('{fuse:2000s}', 0, {8: range(1000, 2001)}),
    'falling_block': ('{BlockState:{Name:"minecraft:sand"},NoGravity:1b,Time:1}', ('state', 'sand'), {5: True}),
    'arrow': ('{crit:1b,PierceLevel:2b,NoGravity:1b,Motion:[0d,0.05d,0d],item:%s}' % (SPEED[6:-1] % 'tipped_arrow'), 0, {5: True, 8: 1, 9: 2, 11: 0xff33ebff}),
    'spectral_arrow': ('{NoGravity:1b,Motion:[0d,0.05d,0d]}', 0, {5: True}),
    'trident': ('{NoGravity:1b,Motion:[0d,0.05d,0d],item:{id:"minecraft:trident",count:1,components:{"minecraft:enchantments":{"minecraft:loyalty":2}}}}', 0, {5: True, 12: True}),
    'wither_skull': ('128 0', 'host', {8: True}),
    'dragon_fireball': ('0 0', 'host', {}),
    'wind_charge': ('0 0', 'host', {}),
    'snowball': ('{NoGravity:1b}', 0, {5: True}),
    'egg': ('{NoGravity:1b,Item:{id:"minecraft:blue_egg",count:1}}', 0, {5: True, 8: ('item', 'blue_egg')}),
    'splash_potion': (SPEED[:1] + 'NoGravity:1b,' + SPEED[1:] % 'splash_potion', 0, {5: True, 8: ('item', 'splash_potion')}),
    'fireball': ('0 0', 'host', {}),
    'firework_rocket': ('512 0', 'host', {10: True}),
    'end_crystal': ('{ShowBottom:0b,beam_target:[I;1,70,-3]}', 0, {8: pack_pos(1, 70, -3), 9: False}),
    'area_effect_cloud': ('0 0', 0, {8: ('from', 3.0, 6.0), 10: ('puff', 'dragon_breath', 0x3f800000)}),
    'ender_dragon': ('{DragonPhase:6}', 0, {9: 200.0, 16: 6}),
    'evoker_fangs': ('{Warmup:1000}', 0, {}),
}


def part_objects():
    """what is no mob, who sits on what, and what happens to somebody: as a guest reads it"""
    with Host(120) as h:
        def ident(reg, name):
            return int(h.do(f'id minecraft:{reg} minecraft:{name}', 'id').split()[1])
        def until(f, seconds=3):
            end = time.time() + seconds
            while not (v := f()) and time.time() < end:
                time.sleep(0.03)
            return v
        h.do('put 0.5 64 0.5 0 0')
        for c in ('gamerule spawn_mobs false', 'difficulty normal', 'time set midnight', 'kill @e[type=!player]'):
            h.do('/' + c)
        for k, (n, (tags, _, _)) in enumerate(OBJECTS.items()):
            at = f'{k % 8 * 5 - 18}.5 {90 if n == "ender_dragon" else 70 if "NoGravity" in tags or tags[0] != "{" else 64} {k // 8 * 5 + 6}.5'
            h.do(f'/summon {n} {at} {tags}' if tags[0] == '{' else f'fly {at} {tags} minecraft:{n}')
        g = Guest(h, 'Anna')
        g.me, g.eyes = struct.unpack('>i', g.wait('login')[:4])[0], Eyes(g)
        g.wait('chunk_batch_finished', 1)
        Eyes.DAMAGE = ident('data_component_type', 'damage')
        Eyes.POTION = ident('data_component_type', 'potion_contents')
        until(lambda: len(g.eyes.look()) >= len(OBJECTS), 5)
        time.sleep(0.2)
        def state(block):
            at = g.count()
            h.do('/setblock 3 70 3 minecraft:' + block)
            r = Reader(g.wait('block_update', since=at))
            r.take(8)
            return r.varint()
        me = next(e['id'] for e in g.eyes.look().values() if e['kind'] == ident('entity_type', 'player'))
        def number(v):
            if v == 'host':
                return me
            if isinstance(v, tuple) and v[0] == 'state':
                return state(v[1])
            if isinstance(v, tuple) and v[0] == 'puff':
                return ident('particle_type', v[1]), struct.pack('>I', v[2])
            if isinstance(v, tuple) and v[0] == 'painting_variant':
                return ident(*v[:2]) + v[2]
            return v
        mine = {e['kind']: e for e in g.eyes.look().values()}
        for n, (tags, data, want) in OBJECTS.items():
            e = mine.get(ident('entity_type', n))
            want = {k: number(v) for k, v in want.items()}
            have = {k: v for k, v in e['meta'].items()} if e else {}
            def right(k, v):
                w = want.get(k)
                if isinstance(w, tuple) and w[0] == 'item':
                    return v and v[0] == ident('item', w[1])
                if isinstance(w, tuple) and w[0] == 'from':
                    return w[1] <= v <= w[2]
                return v in w if isinstance(w, range) else v == w
            check(f'{n}: {tags[:60]}', e and e['data'] == number(data) and have.keys() == want.keys() and all(right(k, v) for k, v in have.items()), (e, want))
        e = mine[ident('entity_type', 'item_frame')]
        check('a frame is told by its block, turned to where it looks', e['pos'] == [7, 64, 6] and (e['yaw'], e['pitch']) == (pack(270), 0), e)
        e = mine[ident('entity_type', 'glow_item_frame')]
        check('and one on the floor', e['pos'] == [12, 64, 6] and (e['yaw'], e['pitch']) == (0, pack(-90)), e)
        e = mine[ident('entity_type', 'painting')]
        check('a painting too', e['pos'] == [17, 64, 6] and (e['yaw'], e['pitch']) == (0, 0), e)
        # changes
        frame = mine[ident('entity_type', 'item_frame')]
        h.do('/data merge entity @e[type=item_frame,limit=1] {ItemRotation:6b}')
        until(lambda: g.eyes.look()[frame['id']]['meta'].get(10) == 6)
        check('its item is turned: only that is told', frame['meta'].get(10) == 6 and frame['said'].keys() == {'set_entity_data'} and frame['pos'] == [7, 64, 6], frame)
        h.do('/data merge entity @e[type=armor_stand,limit=1] {Pose:{Head:[0f,0f,0f]},Marker:0b}')
        stand = mine[ident('entity_type', 'armor_stand')]
        until(lambda: g.eyes.look()[stand['id']]['meta'].get(15) == 13)
        check("an armor stand's pose goes back", stand['meta'].get(16) == (0.0, 0.0, 0.0) and stand['meta'].get(15) == 13, stand)
        h.do('/data merge entity @e[type=end_crystal,limit=1] {ShowBottom:1b}')
        glass = mine[ident('entity_type', 'end_crystal')]
        check('a crystal gets its base', until(lambda: g.eyes.look()[glass['id']]['meta'].get(9) is True), glass)
        # a fireball under way: motion and power in one bundle
        at = g.count()
        g.eyes.look()
        g.eyes.heard.clear()
        h.do('fly 0.5 90 30.5 0 0.05 minecraft:small_fireball')
        until(lambda: any(x[0] == 'projectile_power' and x[2] for x in g.eyes.look() and g.eyes.heard))
        ball = next((x[1] for x in g.eyes.heard if x[0] == 'projectile_power' and x[2]), -1)
        with g.cond:
            new = [(n, d) for _, n, d in g.seen[at:]]
        k = next((k for k, (n, d) in enumerate(new) if n == 'projectile_power' and Reader(d).varint() == ball), 2)
        said = [n for n, _ in new[k - 2:k + 2]]
        check('a fireball: its motion and its power in one bundle', said == ['bundle_delimiter', 'set_entity_motion', 'projectile_power', 'bundle_delimiter'] and
              any(x[0] == 'projectile_power' and x[2] == 0.05 for x in g.eyes.heard), (said, g.eyes.heard[-3:]))
        # one on the other
        h.do('/kill @e[type=!player]')
        until(lambda: all(e['kind'] == ident('entity_type', 'player') for e in g.eyes.look().values()))
        time.sleep(1.2)
        h.do('/summon pig 5.5 64 5.5 {NoAI:1b,Tags:["a"],Passengers:[{id:"minecraft:zombie",NoAI:1b,Tags:["b"]}]}')
        def by(name):
            i = ident('entity_type', name)
            return next((e for e in g.eyes.look().values() if e['kind'] == i), None)
        until(lambda: by('pig') and by('zombie') and g.eyes.on.get(by('pig')['id']))
        pig, rider = by('pig'), by('zombie')
        check('a zombie on a pig', g.eyes.on.get(pig['id']) == [rider['id']], (g.eyes.on, pig, rider))
        g2 = Guest(h, 'Berta')
        g2.me, g2.eyes = struct.unpack('>i', g2.wait('login')[:4])[0], Eyes(g2)
        g2.wait('chunk_batch_finished', 1)
        until(lambda: g2.eyes.look() and g2.eyes.on.get(pig['id']))
        check('also for one who comes later', g2.eyes.on.get(pig['id']) == [rider['id']] and not g2.eyes.wrong, (g2.eyes.on, g2.eyes.wrong[:3]))
        said = dict(rider['said'])
        h.do('/tp @e[type=pig] 9.5 64 5.5')
        until(lambda: abs(g.eyes.look()[pig['id']]['pos'][0] - 9.5) < 0.01)
        time.sleep(0.3)
        g.eyes.look()
        gone = {k: v - said.get(k, 0) for k, v in rider['said'].items() if v != said.get(k, 0)}
        check('the pig moves: nothing is told of the place of its rider', not gone.keys() & {'move_entity_pos', 'move_entity_pos_rot', 'entity_position_sync'}, gone)
        h.do(f'mount 0 {rider["id"]}')
        until(lambda: g.eyes.look() and g.eyes.on.get(pig['id']) == [])
        until(lambda: g.eyes.look() and rider['said']['entity_position_sync'] > said.get('entity_position_sync', 0))
        real = entities(h)[rider['id']]['pos']
        check('it gets off: the pig is free, and it is where it is', g.eyes.on.get(pig['id']) == [] and max(abs(p - q) for p, q in zip(real, rider['pos'])) < 0.01, (g.eyes.on, real, rider))
        h.do(f'mount {pig["id"]} 0')
        until(lambda: g.eyes.look() and g.eyes.on.get(pig['id']))
        check('the host sits on the pig', g.eyes.on.get(pig['id']) == [me], (g.eyes.on, me))
        said = dict(g.eyes.all[me]['said'])
        h.do('/tp @e[type=pig] 5.5 64 5.5')
        time.sleep(0.5)
        g.eyes.look()
        gone = {k: v - said.get(k, 0) for k, v in g.eyes.all[me]['said'].items() if v != said.get(k, 0)}
        check('and is moved by the pig alone', not gone.keys() & {'move_entity_pos', 'move_entity_pos_rot', 'entity_position_sync'}, gone)
        g3 = Guest(h, 'Cora')
        g3.me, g3.eyes = struct.unpack('>i', g3.wait('login')[:4])[0], Eyes(g3)
        g3.wait('chunk_batch_finished', 1)
        until(lambda: g3.eyes.look() and g3.eyes.on.get(pig['id']))
        check('a third one sees the host sit there', g3.eyes.on.get(pig['id']) == [me] and not g3.eyes.wrong, (g3.eyes.on, g3.eyes.wrong[:3]))
        h.do('mount 0 0')
        until(lambda: g.eyes.look() and g.eyes.on.get(pig['id']) == [])
        # hits and death
        g.eyes.heard.clear()
        h.do('/damage @e[type=pig,limit=1] 3 minecraft:on_fire')
        until(lambda: g.eyes.look() and any(x[0] == 'damage_event' for x in g.eyes.heard))
        hit = [x for x in g.eyes.heard if x[0] == 'damage_event']
        check('a hit, and what it was', hit == [('damage_event', pig['id'], ident('damage_type', 'on_fire'), 0, 0, 0)], (hit, pig['id'], ident('damage_type', 'on_fire')))
        h.do('/kill @e[type=pig]')
        until(lambda: pig['id'] not in g.eyes.look(), 4)
        after = [x for x in g.eyes.heard if x[0] == 'entity_event' and x[1] == pig['id']]
        check('it dies (3), and after a second there is a puff (60) and it is gone', [x[2] for x in after] == [3, 60] and pig['id'] not in g.eyes.all, after)
        h.do('/summon armor_stand 4.5 64 7.5')
        until(lambda: by('armor_stand'))
        # what is there for a moment
        h.do('/summon lightning_bolt 8.5 64 12.5')
        bolt = ident('entity_type', 'lightning_bolt')
        def struck(d):
            r = Reader(d)
            r.varint(), r.take(16)
            return r.varint() == bolt
        check('lightning', g.wait('add_entity', that=struck), None)
        # the host picks something up. In front of guests it flies to them
        g.eyes.look()
        g.eyes.heard.clear()
        h.do('mode 0')
        h.do('/summon item 0.5 64 0.5 {PickupDelay:20s,Item:{id:"minecraft:stick",count:5}}')
        thing = until(lambda: next((e for e in g.eyes.look().values() if e['kind'] == ident('entity_type', 'item') and (e['meta'].get(8) or [0, 0])[1] == 5), None))
        until(lambda: thing['id'] not in g.eyes.look())
        check('the host picks up five sticks: they fly to them', [x for x in g.eyes.heard if x[0] == 'take_item_entity'] == [('take_item_entity', thing['id'], me, 5)], (g.eyes.heard, thing, me))
        check('nothing wrong was told', not any(x.eyes.wrong or not x.eyes.look() for x in (g, g2, g3)), [x.eyes.wrong[:3] for x in (g, g2, g3)])
        for x in (g, g2, g3):
            x.leave()


def part_crowd():
    """many mobs and four guests: what it costs the host's tick, and that it is still right"""
    with Host(120) as h:
        h.do('put 0.5 64 0.5 0 0')
        h.do('/gamerule spawn_mobs false')
        h.do('/kill @e[type=!player]')
        for k in range(300):
            h.do(f'/summon {("sheep", "chicken", "cow", "pig")[k % 4]} {k % 20 * 2 - 19} 64 {k // 20 * 2 + 4}')
        n = len(entities(h))
        def cost():
            w = h.do('cost', 'cost').split()
            return int(w[1]), int(w[5])
        time.sleep(1)
        cost()
        time.sleep(2)
        alone = cost()
        gs = [Guest(h, f'Gast{k}') for k in range(4)]
        for g in gs:
            g.me, g.eyes = struct.unpack('>i', g.wait('login')[:4])[0], Eyes(g)
            g.wait('chunk_batch_finished', 1)
        Eyes.DAMAGE = int(h.do('id minecraft:data_component_type minecraft:damage', 'id').split()[1])
        time.sleep(2)
        cost()
        time.sleep(4)
        full = cost()
        print(f'      {n} mobs: {alone[0]} us a tick without guests, {full[0]} us with four, at most {full[1]}')
        check('300 mobs, told to four guests, cost less than 5 ms a tick', n == 300 and full[0] < 5000, (n, alone, full))
        def apart():
            # all of one and the same tick, but for what is still under way: a step of a walking mob, three ticks at most
            real = entities(h)
            return [(i, g.eyes.look().keys() ^ real.keys() if i not in g.eyes.look() else (real[i]['pos'], g.eyes.all[i]['pos'])) for g in gs for i in real
                    if i not in g.eyes.look() or max(abs(p - q) for p, q in zip(real[i]['pos'], g.eyes.all[i]['pos'])) > 1.5]
        end = time.time() + 3
        while (wrong := apart()) and time.time() < end:
            time.sleep(0.1)
        check('each guest has all of them, nearly where they are', not wrong, wrong[:3])
        check('nothing came twice, nothing of what is not there', not any(g.eyes.wrong for g in gs), [g.eyes.wrong[:2] for g in gs])
        for g in gs:
            g.leave()


def l_start(h):
    h.do('put 0.5 64 -24.5 0 0')                        # out of the reach of experience
    h.do('/kill @e[type=!player]')
    h.do('/gamerule spawn_mobs false')
    a, b = Guest(h, 'Anna'), Guest(h, 'Berta')
    for g, x in (a, 4.5), (b, -4.5):
        g.me = struct.unpack('>i', g.wait('login')[:4])[0]
        g.wait('level_chunk_with_light', 60)
        g.tell('player_loaded')
        steps(g, [x, 64.0, 4.5], 0.6)
    time.sleep(0.3)
    check('nobody was hurt so far', set(l_healths(a)) == {(20.0, 20, 5.0)} and len(l_healths(a)) == 1 and not l_hurts(a, a.me), l_healths(a))
    return a, b, l_host_life(h)


def l_told(g, name, since=0):
    with g.cond:
        return [(at, d) for at, n, d in g.seen[since:] if n == name]
def l_healths(g, since=0):
    out = []
    for _, d in l_told(g, 'set_health', since):
        r = Reader(d)
        out.append((struct.unpack('>f', r.take(4))[0], r.varint(), struct.unpack('>f', r.take(4))[0]))
    return out
def l_data(g, who, since=0):
    """the entity data he was told of `who`: [(index, value)]"""
    out = []
    for _, d in l_told(g, 'set_entity_data', since):
        r = Reader(d)
        if r.varint() != who:
            continue
        while (k := r.take(1)[0]) != 255:
            kind = r.varint()
            if kind in (0, 8):
                v = r.take(1)[0]
            elif kind in (1, 20, 42):
                v = r.varint()
            elif kind == 3:
                v = struct.unpack('>f', r.take(4))[0]
            else:
                break
            out.append((k, v))
    return out
def l_hurts(g, who, since=0):
    rs = [Reader(d) for _, d in l_told(g, 'damage_event', since)]
    return [kind for i, kind in [(r.varint(), r.varint()) for r in rs] if i == who]
def l_events(g, who, since=0):
    return [d[4] for _, d in l_told(g, 'entity_event', since) if struct.unpack('>i', d[:4])[0] == who]
def l_up(g, h, by=3.0):
    x, y, z = g.pos
    n = math.ceil(h / by)
    for i in range(1, n + 1):
        g.move(x, y + h * i / n, z, ground=0)
        time.sleep(0.05)
def l_down(g, h, n=1, end=True, land=1):
    x, y, z = g.pos
    for i in range(1, n + 1):
        g.move(x, y - h * i / n, z, ground=int(i == n and land), end=end)
        if n > 1:
            time.sleep(0.05)
def l_host_life(h):
    return [h.do(f'/data get entity @s {k}', 'host ffffff Player has') for k in ('Health', 'foodLevel', 'Air', 'Fire', 'XpTotal')]


def part_falls():
    """falling, landing, healing: vitals.s in a guest's own turn, told as hub.rs sync_player_state has it"""
    with Host(60) as h:
        kind = {k: int(h.do(f'id minecraft:damage_type minecraft:{k}', 'id').split()[1]) for k in ('fall', 'in_fire', 'on_fire', 'drown', 'lava', 'wither', 'freeze')}
        a, b, was = l_start(h)
        # falls
        l_up(a, 3)
        na, nb = a.count(), b.count()
        l_down(a, 3)
        time.sleep(0.3)
        check('three blocks do not hurt', not l_healths(a, na) and not l_hurts(a, a.me, na), l_healths(a, na))
        l_up(a, 10)
        na, nb = a.count(), b.count()
        l_down(a, 9, 3, land=0)
        x, y, z = a.pos
        a.move(x, 64.0, z, ground=1)
        a.wait('set_health', since=na)
        check('ten blocks cost 7', l_healths(a, na)[0][0] == 13.0, l_healths(a, na))
        time.sleep(0.2)
        check('he and the other hear of the fall', l_hurts(a, a.me, na) == [kind['fall']] == l_hurts(b, a.me, nb), (l_hurts(a, a.me, na), l_hurts(b, a.me, nb), kind))
        check('the other learns of his health', (9, 13.0) in l_data(b, a.me, nb), l_data(b, a.me, nb))
        check('he learns how fast he is', len([1 for _, d in l_told(a, 'set_entity_motion', na) if Reader(d).varint() == a.me]) == 1)
        time.sleep(1.6)
        seen = l_healths(a, na)
        steps_ = [round(q[0] - p[0], 3) for p, q in zip(seen, seen[1:])]
        check('he heals from what he ate: min(saturation, 6) / 6 every 10 ticks', steps_[:3] == [0.833, 0.667, 0.5], seen)
        # landing and jumping off again before the next tick
        l_up(b, 8)
        nb = b.count()
        x, y, z = b.pos
        b.move(x, 64.0, z, ground=1)
        b.move(x, 64.4, z, ground=0)
        b.wait('set_health', since=nb)
        check('down and up again between two ticks is a landing', l_healths(b, nb)[0][0] == 15.0, l_healths(b, nb))
        b.move(x, 64.0, z, ground=1)

        check('the host has felt nothing of all that', l_host_life(h) == was, (was, l_host_life(h)))


def part_glide():
    """gliding, a guest falls while the host sits in a boat, and the host is hurt and dies: START_FALL_FLYING, updateFallFlying"""
    with Host(60) as h:
        a, b, was = l_start(h)
        fall = int(h.do('id minecraft:damage_type minecraft:fall', 'id').split()[1])
        n = a.count()
        h.do('/summon item 4.5 64 4.5 {Item:{id:"minecraft:elytra",count:1}}', 'host')
        a.wait('container_set_slot', since=n)
        a.tell('container_click', varint(0) + varint(0) + struct.pack('>hb', 36, 0) + varint(1) + varint(0) + b'\0')
        time.sleep(0.2)
        l_up(a, 24)
        na, nb = a.count(), b.count()
        a.tell('player_command', varint(a.me) + varint(6) + varint(0))
        x, y, z = a.pos
        for k in range(46):                             # flat, never faster down than half a block
            a.move(x + 0.3 * k, y - 0.4 * k, z, ground=0)
            time.sleep(0.05)
        flags = [v for k, v in l_data(b, a.me, nb) if k == 0]
        check('the other sees him glide', flags and flags[-1] & 0x80 and (6, 1) in l_data(b, a.me, nb), l_data(b, a.me, nb))
        check('he is told it himself', any(k == 0 and v & 0x80 for k, v in l_data(a, a.me, na)) and (6, 1) in l_data(a, a.me, na), l_data(a, a.me, na))
        x, y, z = a.pos
        while y > 64.0:
            y = max(64.0, y - 0.45)
            a.move(x, y, z, ground=int(y == 64.0))
            time.sleep(0.05)
        time.sleep(0.25)
        check('a flat landing does not hurt', not l_hurts(a, a.me, na) and not l_healths(a, na), l_healths(a, na))
        check('on the ground it is over', [v for k, v in l_data(b, a.me, nb) if k == 0][-1] & 0x80 == 0 and [v for k, v in l_data(b, a.me, nb) if k == 6][-1] == 0, l_data(b, a.me, nb))
        slots = []
        for _, d in l_told(a, 'container_set_slot', na):
            r = Reader(d)
            r.varint(), r.varint()
            slots.append(struct.unpack('>h', r.take(2))[0])
        check('it has worn the elytra, once in 20 ticks', slots in ([6, 6], [6, 6, 6]), slots)
        # the second start ends it
        l_up(a, 9)
        nb = b.count()
        for _ in range(2):
            a.tell('player_command', varint(a.me) + varint(6) + varint(0))
            time.sleep(0.15)
        flags = [v & 0x80 for k, v in l_data(b, a.me, nb) if k == 0]
        check('a second start ends it', flags == [0x80, 0], flags)
        l_down(a, 9, 3)

        # the host in a boat is none of a guest's business
        h.do('/summon oak_boat 0.5 64 -24.5', 'host')
        boat = next(i for i, e in entities(h).items() if e['kind'] == 'oak_boat')
        h.do(f'mount 0 {boat}')
        time.sleep(0.2)
        l_up(b, 10)
        nb = b.count()
        x, y, z = b.pos
        l_down(b, 9, 3, land=0)
        b.move(x, 64.0, z, ground=1)
        b.wait('set_health', since=nb)
        check('while the host sits in a boat a guest falls as ever', l_healths(b, nb)[0][0] == 13.0, l_healths(b, nb))
        h.do('mount 0 0')
        check('the host has felt nothing of all that', l_host_life(h) == was, (was, l_host_life(h)))

        # the host himself
        host = [Reader(d).varint() for _, d in l_told(a, 'add_entity')]
        nb = b.count()
        said_ = h.do('/gamemode survival @s', 'host') + h.do('/damage @s 3', 'host')
        time.sleep(0.3)
        rs = [Reader(d).varint() for _, d in l_told(b, 'damage_event', nb)]
        check('guests see the host hurt', len(rs) == 1 and rs[0] in host and rs[0] not in (a.me, b.me), (rs, host))
        h.do('/kill @s', 'host')
        time.sleep(1.4)
        check('and die', l_events(b, rs[0], nb) == [3] and any(rs[0] in S_ids(d) for _, d in l_told(b, 'remove_entities', nb)), l_events(b, rs[0], nb))
        nb = b.count()
        h.do('again')
        n = Reader(b.wait('add_entity', since=nb)).varint()
        time.sleep(0.3)
        check('and live again, in a new body', n == rs[0] and l_events(b, n, nb) == [], (n, rs[0]))
        check('the guests live on', not b.over and l_healths(b, nb)[-1:] != [(0.0, 20, 5.0)])


def part_harm():
    """fire, water, frost, effects"""
    with Host(60) as h:
        kind = {k: int(h.do(f'id minecraft:damage_type minecraft:{k}', 'id').split()[1]) for k in ('fall', 'in_fire', 'on_fire', 'drown', 'lava', 'wither', 'freeze')}
        a, b, was = l_start(h)
        fx = int(h.do('id minecraft:mob_effect minecraft:wither', 'id').split()[1])
        # fire, water, lava
        def at(block, y=64, x=4, z=4):
            h.do(f'/setblock {x} {y} {z} minecraft:{block}', 'host')
        at('netherrack', 63)
        na, nb = a.count(), b.count()
        at('fire')
        time.sleep(1.2)
        seen = l_hurts(a, a.me, na)
        check('fire burns', kind['in_fire'] in seen, seen)
        check('both see him burn', any(k == 0 and v & 1 for k, v in l_data(a, a.me, na)) and any(k == 0 and v & 1 for k, v in l_data(b, a.me, nb)), (l_data(a, a.me, na), l_data(b, a.me, nb)))
        at('water')
        time.sleep(0.5)
        check('water puts it out', [v for k, v in l_data(b, a.me, nb) if k == 0][-1] & 1 == 0, l_data(b, a.me, nb))
        at('air')
        time.sleep(0.6)
        na = a.count()
        h.do('/fill 3 64 3 5 66 5 minecraft:glass', 'host')
        h.do('/fill 4 64 4 4 65 4 minecraft:water', 'host')
        time.sleep(2.0)
        air = [v for k, v in l_data(a, a.me, na) if k == 1]
        check('under water his air runs out, tick by tick', len(air) > 25 and air == list(range(299, 299 - len(air), -1)), air)
        h.do('/fill 3 64 3 5 66 5 minecraft:air', 'host')
        time.sleep(1.0)
        air = [v for k, v in l_data(a, a.me, na) if k == 1]
        check('and comes back four at a time', air[-1] == 300 and air[-3] - air[-4] == 4, air[-6:])
        na = a.count()
        at('powder_snow')
        time.sleep(0.8)
        check('powder snow freezes him', [v for k, v in l_data(a, a.me, na) if k == 7][:5] == [1, 2, 3, 4, 5], [v for k, v in l_data(a, a.me, na) if k == 7][:9])
        at('air')
        time.sleep(1.0)
        check('and he thaws', [v for k, v in l_data(a, a.me, na) if k == 7][-1] == 0)

        # an effect
        at('grass_block', 63)
        na = a.count()
        at('wither_rose')
        time.sleep(0.3)
        at('air')
        first = Reader(l_told(a, 'update_mob_effect', na)[0][1])
        first = [first.varint() for _ in range(4)] + [first.take(1)[0]]
        check('a wither rose gives him Wither, blended in', first[:3] == [a.me, fx, 0] and first[3] in (39, 40) and first[4] & 8, first)
        a.wait('remove_mob_effect', since=na)
        with a.cond:
            n = len([1 for _, n, _ in a.seen[na:] if n == 'update_mob_effect'])
        check('it is told once while he counts it down himself, and its end', n < 8, n)

        check('the host has felt nothing of all that', l_host_life(h) == was, (was, l_host_life(h)))


def part_death():
    """a guest picks up, gets hungry, dies and lives again"""
    with Host(60) as h:
        kind = {k: int(h.do(f'id minecraft:damage_type minecraft:{k}', 'id').split()[1]) for k in ('fall', 'in_fire', 'on_fire', 'drown', 'lava', 'wither', 'freeze')}
        a, b, was = l_start(h)
        # what lies there, experience
        na = a.count()
        h.do('/summon item 4.5 64 4.5 {Item:{id:"minecraft:diamond",count:3}}', 'host')
        got = a.wait('container_set_slot', since=na)
        check('he picks up what lies there', bool(got))
        h.do('/summon experience_orb 4.5 64 4.5 {Value:7}', 'host')
        d = a.wait('set_experience', since=na)
        r = Reader(d)
        check('and experience: 7 points are a level', (struct.unpack('>f', r.take(4))[0], r.varint(), r.varint()) == (0.0, 1, 7), d.hex())

        # sprinting makes hungry, and is told as a modifier of his speed
        na = a.count()
        a.tell('player_command', varint(a.me) + varint(1) + varint(0))
        a.wait('update_attributes', since=na)
        speed = [v for v in attributes(l_told(a, 'update_attributes', na)[0][1]).values() if v[1]]
        check('the sprint is told', speed and speed[0][1][0][0] == 'minecraft:sprinting', speed)
        for k in range(12):
            for x in list(range(4, -20, -3)) + list(range(-20, 4, 3)):
                a.move(x + 0.5, 64.0, 8.5, ground=1)
                time.sleep(0.02)
        time.sleep(0.2)
        check('576 blocks of it empty the stomach', l_healths(a, na) and l_healths(a, na)[-1][1] < 20, l_healths(a, na)[-3:])
        a.tell('player_command', varint(a.me) + varint(2) + varint(0))
        check('the host has felt nothing of all that', l_host_life(h) == was, (was, l_host_life(h)))

        # death
        steps(a, [4.5, 64.0, 4.5], 0.8)
        for _ in range(11):
            l_up(a, 3)
        time.sleep(0.2)
        na, nb = a.count(), b.count()
        l_down(a, a.pos[1] - 64.0 - 8.0, 3)
        a.move(4.5, 64.0, 4.5, ground=1)
        kill = Reader(a.wait('player_combat_kill', since=na))
        check('the packet is about him', kill.varint() == a.me)
        said = nbt_json(kill)
        check('his screen says how', 'death.' in json.dumps(said) and 'Anna' in json.dumps(said), said)
        time.sleep(0.3)
        check('everybody reads it', all(any('Anna' in json.dumps(nbt_json(Reader(d))) and 'death.' in json.dumps(nbt_json(Reader(d))) for _, d in l_told(g, 'system_chat', n)) for g, n in ((a, na), (b, nb))))
        check('health 0', l_healths(a, na)[-1][0] == 0.0, l_healths(a, na))
        check('both see him fall over', l_events(a, a.me, na) == [3] == l_events(b, a.me, nb), (l_events(a, a.me, na), l_events(b, a.me, nb)))
        lies = [e for e in entities(h).values() if e['kind'] in ('item', 'experience_orb')]
        check('the diamonds and his experience lie there', {e['kind'] for e in lies} == {'item', 'experience_orb'}, lies)
        n = a.count()
        a.move(5.5, 64.0, 4.5, ground=1)
        a.tell('container_click', varint(0) + varint(0) + struct.pack('>h', 36) + bytes([0]) + varint(0) + varint(0) + b'\0')
        a.wait('container_set_content', since=n)
        time.sleep(1.0)
        check('after a second he is gone in smoke', l_events(b, a.me, nb) == [3, 60] and any(a.me in S_ids(d) for _, d in l_told(b, 'remove_entities', nb)), l_events(b, a.me, nb))
        check('the host lives on', l_host_life(h) == was, l_host_life(h))
        mine = h.do('/data get entity @s LastDeathLocation', 'host')
        check("and has not died anywhere: the place is the guest's", 'overworld' not in mine, mine)
        # and a new life
        na, nb = a.count(), b.count()
        a.tell('client_command', varint(0))
        r = Reader(a.wait('respawn', since=na))
        # l_down says he stands when he is at 72: there he dies
        where = (r.varint(), r.string(), r.varint(), r.varint(), r.take(1), r.take(1), r.string(), struct.unpack('>q', r.take(8))[0], r.varint(), r.varint(), r.take(1))
        check('where he died: his compass needs it', where[1:9] == ('minecraft:overworld', 0, 0, b'\0', b'\1', 'minecraft:overworld', 4 << 38 | 4 << 12 | 72, 0) and r.pos == len(r.data), where)
        a.wait('level_chunk_with_light', 60, since=na)
        a.tell('player_loaded')
        names = a.names(na)
        order = [n for n in names if n in ('player_abilities', 'respawn', 'player_position', 'change_difficulty', 'set_experience', 'post_effects', 'initialize_border',
                                           'commands', 'set_chunk_cache_center', 'container_set_content', 'set_health')]
        check("the packets in PlayerList.respawn's order", order[:11] == ['player_abilities', 'respawn', 'player_position', 'change_difficulty', 'set_experience', 'post_effects',
              'initialize_border', 'commands', 'set_chunk_cache_center', 'container_set_content', 'set_health'], order[:14])
        check('he is well', l_healths(a, na)[0] == (20.0, 20, 5.0), l_healths(a, na))
        b.wait('add_entity', since=nb, that=lambda d: Reader(d).varint() == a.me)
        a.wait('add_entity', since=na, that=lambda d: Reader(d).varint() == b.me)
        x, y, z = a.pos
        n = a.count()
        steps(a, [x + 2, y, z], 0.2)
        time.sleep(0.2)
        check('he walks again', 'player_position' not in a.names(n) and not l_hurts(a, a.me, na), a.names(n)[:5])
        def land(g, since, to=None):
            with g.cond:
                return {struct.unpack('>2i', d[:8]) for _, n, d in g.seen[since:to] if n == 'level_chunk_with_light'}
        first = land(a, 0, na)
        end = time.time() + 8
        while land(a, na) != first and time.time() < end:
            time.sleep(0.1)
        check('and has the land again', land(a, na) == first and len(first) > 100, (len(land(a, na)), len(first)))
        check('two lives need no second death message', not l_told(b, 'system_chat', nb))


def S_ids(d):
    r = Reader(d)
    return [r.varint() for _ in range(r.varint())]


def symbols():
    """address and name of all data, from the linker's map: a name that is not exported has its module in front, and data
    without any name goes by its module"""
    files, out = {}, []
    for line in (OUT / 'serve.map').read_text(errors='replace').splitlines():
        if m := re.match(r'\[\s*(\d+)\] (.*)', line):
            files[m[1]] = pathlib.Path(m[2]).stem
        elif m := re.match(r'0x([0-9A-F]+)\s+0x[0-9A-F]+\s+\[\s*(\d+)\] (?!ltmp)(.*)', line):
            out.append((int(m[1], 16), m[3] if m[3].startswith('_') else f'{files.get(m[2])}.{m[3]}'))
    return sorted(out)


PARTS = dict((k[5:], v) for k, v in list(globals().items()) if k.startswith('part_'))


def main():
    os.chdir(ROOT)
    if sys.argv[1:2] == ['alone']:                      # one part, for the caller below
        name = sys.argv[2]
        try:
            PARTS[name]()
        except Exception:
            print(traceback.format_exc()[-2500:])
            check(f'{name} runs to its end', False)
        print(f'{name}: {S.checks} checks, {S.fails} failures', flush=True)
        sys.exit(1 if S.fails else 0)
    build()
    todo = sys.argv[1:] or list(PARTS)
    if todo == ['build']:
        return
    with ThreadPoolExecutor(5) as pool:                 # each has its own host and port
        runs = list(pool.map(lambda n: subprocess.run([sys.executable, '-B', __file__, 'alone', n], capture_output=True, text=True), todo))
    for r in runs:
        print(r.stdout + r.stderr, end='')
    sys.exit(1 if any(r.returncode for r in runs) else 0)


if __name__ == '__main__':
    main()
