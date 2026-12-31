"""What remote.s makes of a server's own dimension types: a small server in this file on 127.0.0.1 sends one and logs the client in.

    python3 -B test/remote_dims.py          (after build/t_remote/build.sh)
"""
import json, random, shutil, socket, struct, sys, threading

import remote_live as live
sys.path.insert(0, str(live.ROOT / 'tools'))
from mock_mc_server import IDS, Conn, string, varint

FOLDER = live.ROOT / 'build/t_remote/dims'


def dimension(**own):                   # an entry of dimension_type with data, as network NBT
    def num(kind, form):
        return lambda k, v: bytes([kind]) + struct.pack('>H', len(k)) + k.encode() + struct.pack(form, v)
    i, b, d = num(3, '>i'), num(1, '>b'), num(6, '>d')
    out = b'\x0a'
    for k, v in (dict(min_y=0, height=256, logical_height=256, has_skylight=True, has_ceiling=False, coordinate_scale=1.0) | own).items():
        if isinstance(v, str):
            out += b'\x08' + struct.pack('>H', len(k)) + k.encode() + struct.pack('>H', len(v)) + v.encode()
        else:
            out += (b if isinstance(v, bool) else d if isinstance(v, float) else i)(k, v)
    return out + b'\0'


BIOMES = 'minecraft:the_end', 'minecraft:desert', 'minecraft:the_void'


def container(value):                   # one value everywhere
    return b'\0' + varint(value)


def chunk(x, z, biomes, stone=()):      # by section: number of its biome; which are full of stone
    data = b''.join((struct.pack('>hh', 4096 * (i in stone), 0) + container(i in stone) + container(b)) for i, b in enumerate(biomes))
    return struct.pack('>ii', x, z) + b'\0' + varint(len(data)) + data + b'\0' + b'\0' * 6


def only_biomes(x, z, biomes):
    data = b''.join(map(container, biomes))
    return varint(1) + struct.pack('>ii', z, x) + varint(len(data)) + data


def place(op, uuid, kind=0, *at, color=None, style='minecraft:default'):    # packet waypoint; kind 1 a block, 2 a chunk, 3 a direction
    return (varint(op) + b'\1' + uuid + string(style) + (b'\0' if color is None else b'\1' + bytes(color)) + varint(kind)
            + (struct.pack('>f', *at) if kind == 3 else b''.join(map(varint, at))))


def serve(sock, entries, chosen, play=None, more=()):
    s = Conn(sock)
    s.want('intention')
    s.state = 'login'
    s.hello()
    s.finished()
    s.send('registry_data', string('minecraft:dimension_type') + varint(len(entries))
           + b''.join(string(n) + (b'\0' if v is None else b'\1' + v) for n, v in entries))
    if play:
        s.send('registry_data', string('minecraft:worldgen/biome') + varint(len(BIOMES)) + b''.join(string(n) + b'\0' for n in BIOMES))
    for name, own in more:
        s.send('registry_data', string(name) + varint(len(own)) + b''.join(string(n) + (b'\0' if v is None else b'\1' + v) for n, v in own))
    s.send('finish_configuration')
    while s.read()[0] != 3:             # finish_configuration of the client, after its greeting
        pass
    s.state = 'play'
    s.send('login', struct.pack('>i', 7) + b'\0' + varint(0) + varint(20) + varint(10) + varint(8) + b'\0\1\0'
           + varint(chosen) + string('minecraft:overworld') + varint(0) + varint(0) + b'\0\0' + varint(0) + varint(63) + b'\0\0')
    if play:
        play(s)
    try:
        while True:
            s.read()
    except (EOFError, OSError):
        pass


def biomes():                           # an End from y 0: the store below that has nothing of the server
    go, listen = threading.Event(), socket.create_server(('127.0.0.1', 0))

    def play(s):
        s.send('level_chunk_with_light', chunk(0, 0, [0] + [1] * 15))
        s.send('level_chunk_with_light', chunk(1, 0, [0] + [1] * 15, stone=[3]))
        go.wait(60)
        s.send('chunks_biomes', only_biomes(0, 0, [2] + [1] * 15))
        s.send('chunks_biomes', only_biomes(1, 0, [1] + [0] * 15))
        s.send('chunks_biomes', only_biomes(5, 5, [1] * 16))           # one that is not here changes nothing

    threading.Thread(target=lambda: serve(listen.accept()[0], [('minecraft:the_end', dimension())], 0, play), daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
    end, desert, void = (int(c.do('biomeid ' + n, quiet=True)[1][0].split()[1]) for n in BIOMES)
    live.check('the pack has the three biomes', len({end, desert, void}) == 3 and min(end, desert, void) >= 10, (end, desert, void))

    def become(what, *want):
        for _ in range(60):
            c.do('wait 2', quiet=True)
            got = [[int(v) for line in c.do(f'biomes {x} 0', quiet=True)[1] for v in line.split()[1:]] for x in (0, 1)]
            if got == [[w, w] for w in want]:
                break
        live.check(what, got == [[w, w] for w in want], (got, want))

    become("an empty column has the lowest section's biome, stone the one at its top", end, desert)
    go.set()
    become('a packet with biomes only', void, end)
    live.check('both chunks are still there', c.do('block 16 50 0', quiet=True)[1][0].split()[1] == 'minecraft:stone', c.do('block 16 50 0', quiet=True))
    c.stop()


def bar(path):                          # the colours that are pure on the row through the bar's middle, from left to right
    b = path.read_bytes()
    at, w, h, bits = *struct.unpack_from('<I4xii', b, 10), struct.unpack_from('<H', b, 28)[0]
    pad, seen = (w * bits // 8 + 3) & ~3, []
    y = abs(h) - 53
    row = at + pad * (y if h < 0 else h - 1 - y)
    for x in range(w // 2 - 182, w // 2 + 182):
        c = b[row + x * bits // 8:][:3][::-1]
        name = {(255, 0, 0): 'red', (0, 255, 0): 'green', (0, 0, 255): 'blue', (255, 255, 255): 'white'}.get(tuple(c))
        if name and (not seen or seen[-1][0] != name):
            seen.append((name, x - w // 2))
    return [n for n, _ in seen] == ['green', 'red', 'blue'] and abs(seen[1][1]) < 8, seen


def places():                           # locator.s: a red place ahead, a green chunk to the left, a blue direction, and the player itself
    go, listen = threading.Event(), socket.create_server(('127.0.0.1', 0))
    who = [bytes([i]) * 16 for i in range(1, 4)]

    def play(s):
        for x in range(-1, 2):
            for z in range(-1, 2):
                s.send('level_chunk_with_light', chunk(x, z, [0] * 24, stone=[7]))
        s.send('player_position', varint(1) + struct.pack('>6d2fi', 8, 64, 8, 0, 0, 0, 0, 0, 0))
        s.send('game_event', b'\x0d' + struct.pack('>f', 0))          # the chunks around the player are on their way
        s.send('waypoint', place(0, who[0], 1, 8, 64, 58, color=(255, 0, 0)))
        s.send('waypoint', place(0, who[1], 2, 1, 3, color=(0, 255, 0)))
        s.send('waypoint', place(0, who[2], 3, .6, color=(0, 0, 255)))
        s.send('waypoint', place(0, s.uuid, 1, 10, 64, 30, color=(255, 255, 255)))
        go.wait(60)
        s.send('start_configuration')

    threading.Thread(target=lambda: serve(listen.accept()[0], [('minecraft:overworld', None)], 0, play), daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)

    def become(what, test):
        for _ in range(60):
            c.do('wait 2', quiet=True)
            got = [int(v) for v in c.do('places', quiet=True)[1][0].split()[1:]]
            if test(*got):
                break
        live.check(what, test(*got), got)

    become('four places, and the clock goes', lambda n, t: n == 4 and t > 5)
    c.do('wait 10', quiet=True)
    c.do(f'shot {FOLDER}/bar.bmp', quiet=True)
    live.check('the bar: green left, red ahead, blue right, and not the player itself', *bar(FOLDER / 'bar.bmp'))
    print('    ', c.pos())
    go.set()
    become('configuration again takes them away', lambda n, t: n == 0)
    c.stop()


def rules():                            # what the World Options of somebody else's server send and get
    got, listen = [], socket.create_server(('127.0.0.1', 0))
    names = [('minecraft:keep_inventory', 'true'), ('minecraft:random_tick_speed', '3'), ('mymod:rule', '')]

    def play(s):
        s.send('change_difficulty', varint(2) + b'\0')
        while True:
            ident, r = s.read()
            if ident not in (4, 12, 29, 58):
                continue
            got.append((ident, r.take(len(r.data) - r.pos)))
            if got[-1] == (12, b'\2'):
                s.send('game_rule_values', varint(len(names)) + b''.join(string(n) + string(v) for n, v in names))
            if ident == 29:
                s.send('change_difficulty', varint(3) + b'\1')

    def run():
        try:
            serve(listen.accept()[0], [('minecraft:overworld', None)], 0, play)
        except (OSError, EOFError, Exception):
            pass                        # the client has left
    threading.Thread(target=run, daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)

    def become(what, line, want):
        for _ in range(60):
            c.do('wait 2', quiet=True)
            if (seen := c.do(line, quiet=True)[1]) == [want]:
                break
        live.check(what, seen == [want], seen)

    become('the difficulty of the server', 'difficulty -1', 'difficulty 2 0')
    c.do('grules 1', quiet=True)
    become('its game rules', 'grules', ''.join(f'{n}={v};' for n, v in names))
    c.do('setrule minecraft:keep_inventory true', quiet=True); c.do('difficulty 1', quiet=True); c.do('difficulty 3', quiet=True)
    become('changed and locked', 'difficulty -1', 'difficulty 3 1')
    want = [(12, b'\2'), (58, b'\x02\x12\x04true\x3b\x0amymod:rule\x011'), (4, b'\1'), (4, b'\3'), (29, b'\1')]
    live.check('what was sent, byte for byte', got == want, got)
    c.stop()


def party():                            # level events 1010 and 1011: the parrots within three blocks of a jukebox dance
    listen = socket.create_server(('127.0.0.1', 0))
    kinds = json.load(open(live.ROOT / 'build/pack/export/report_registries.json'))['minecraft:entity_type']['entries']
    states = json.load(open(live.ROOT / 'build/pack/export/report_blocks.json'))['minecraft:jukebox']['states']
    empty, full = (next(s['id'] for s in states if s['properties']['has_record'] == v) for v in ('false', 'true'))

    def play(s):
        s.send('level_chunk_with_light', chunk(0, 0, [0] * 24, stone=[7]))

    def run():
        try:
            serve(listen.accept()[0], [('minecraft:overworld', None)], 0, play)
        except OSError:
            pass                        # the client has left
    threading.Thread(target=run, daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
    for _ in range(60):
        c.do('wait 2', quiet=True)
        if 'air' not in c.do('block 8 63 8', quiet=True)[1][0]:
            break
    at = struct.pack('>Q', 8 << 38 | 8 << 12 | 64)
    send = lambda name, body: c.do('packet %d %s' % (IDS['play', 'c'][name], body.hex()), quiet=True)
    block = lambda state: send('block_update', at + varint(state))
    music = lambda event: send('level_event', struct.pack('>i', event) + at + struct.pack('>i', 0) + b'\0')
    for i, x in (1001, 10.5), (1002, 12.5), (1003, 11.9):   # 2 blocks off, 4, and 3.4 from the middle but in the box
        send('add_entity', varint(i) + struct.pack('>QQ', 0x1234567890abcdef, i) + varint(kinds['minecraft:parrot']['protocol_id'])
             + struct.pack('>ddd', x, 64, 8.5) + b'\0\0\0\0' + varint(0))

    def dances(what, *want):
        c.do('wait 3', quiet=True)
        got = {}
        for line in c.do('words', quiet=True)[1]:
            v = [int(n) for n in line.split()[1:]]
            got[v[0]] = v[8] == 4       # EN_DATA0+4
        live.check(what, [i for i in sorted(got) if got[i]] == list(want), got)

    block(full)
    dances('a record alone does nothing')
    music(1010)
    dances('music: those near dance', 1001, 1003)
    music(1011)
    dances('it ends')
    music(1010)
    dances('again', 1001, 1003)
    block(empty)
    dances('an empty jukebox is one, too', 1001, 1003)
    block(0)
    dances('it is gone')
    block(full)
    dances('and it begins only with music')
    c.stop()


def spears():                           # the left button with a spear is a stab (action 9), and what is heard of it
    got, listen = [], socket.create_server(('127.0.0.1', 0))
    ids = json.load(open(live.ROOT / 'build/pack/export/report_registries.json'))['minecraft:item']['entries']
    items = [ids['minecraft:' + n]['protocol_id'] for n in ('iron_spear', 'wooden_spear', 'stick')]

    def play(s):
        for x in range(-1, 2):
            for z in range(-1, 2):
                s.send('level_chunk_with_light', chunk(x, z, [0] * 24, stone=[7]))
        s.send('player_position', varint(1) + struct.pack('>6d2fi', 8, 64, 8, 0, 0, 0, 0, 90, 0))
        s.send('game_event', b'\x0d' + struct.pack('>f', 0))
        for i, item in enumerate(items):
            s.send('container_set_slot', varint(0) + varint(0) + struct.pack('>h', 36 + i) + varint(1) + varint(item) + b'\0\0')
        while True:
            ident, r = s.read()
            if ident in (1, 41, 46, 67):
                got.append((ident, r.take(len(r.data) - r.pos)[:1 if ident == 67 else 99]))

    def run():
        try:
            serve(listen.accept()[0], [('minecraft:overworld', None)], 0, play)
        except (OSError, EOFError, Exception):
            pass                        # the client has left
    threading.Thread(target=run, daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
    for _ in range(60):
        c.do('wait 2', quiet=True)
        if 'air' not in c.do('block 8 63 8', quiet=True)[1][0]:
            break
    c.do('wait 40', quiet=True)

    def heard(name):                    # was it the last sound since the call before
        want, last = (int(v) for v in c.do('heard minecraft:item.' + name, quiet=True)[1][0].split()[1:])
        return want == last >= 0

    def after(what, want, *lines):
        got.clear()
        for line in lines:
            c.do(line, quiet=True)
        c.do('wait 4', quiet=True)
        live.check(what, got == want, got)

    stab, none = (41, b'\x09' + b'\0' * 10), heard('spear.attack')
    after('a spear stabs, breaks nothing and sends no swing', [stab], 'mine 8')
    live.check('its sound', heard('spear.attack'))
    c.do('wait 40', quiet=True)
    after('not again before it has its strength', [stab], 'mine 1', 'mine 1')
    c.do('select 1', quiet=True); c.do('wait 40', quiet=True); heard('spear.attack')
    after('one of wood', [stab], 'mine 1')
    live.check('sounds of wood', heard('spear_wood.attack'))
    c.do('select 2', quiet=True); c.do('wait 40', quiet=True)
    got.clear(); c.do('mine 3', quiet=True); c.do('wait 4', quiet=True)
    live.check('a stick digs and swings', any(i == 41 and b[0] == 0 for i, b in got) and any(i == 46 for i, b in got) and stab not in got, got)
    c.do('select 0', quiet=True); c.do('look 0 0', quiet=True); c.do('wait 20', quiet=True); heard('spear.use')
    after('the right button charges it', [(67, b'\0')], 'use')
    live.check('which is heard', heard('spear.use'))
    hit = lambda: c.do('packet 35 ' + struct.pack('>iB', 7, 2).hex(), quiet=True)
    hit(); live.check('it hits something', heard('spear.hit'))
    c.do('wait 3', quiet=True); hit(); live.check('not heard again at once', not heard('spear.hit'))
    c.do('wait 14', quiet=True); hit(); live.check('but after ten ticks', heard('spear.hit'))
    c.do('useend', quiet=True); c.do('wait 14', quiet=True); hit(); live.check('and not once it is let go', not heard('spear.hit'))
    c.stop()


def stand(stacks, kinds):               # a player on stone with these stacks in the hotbar; which packets of theirs to note
    got, conn, listen = [], [], socket.create_server(('127.0.0.1', 0))

    def play(s):
        conn.append(s)
        for x in range(-1, 2):
            for z in range(-1, 2):
                s.send('level_chunk_with_light', chunk(x, z, [0] * 24, stone=[7]))
        s.send('player_position', varint(1) + struct.pack('>6d2fi', 8, 64, 8, 0, 0, 0, 0, 0, 0))
        s.send('game_event', b'\x0d' + struct.pack('>f', 0))
        s.send('set_health', struct.pack('>f', 20) + varint(10) + struct.pack('>f', 0))
        for i, it in enumerate(stacks):
            s.send('container_set_slot', varint(0) + varint(0) + struct.pack('>h', 36 + i) + it)
        while True:
            ident, r = s.read()
            if ident in kinds:
                got.append((ident, r.take(len(r.data) - r.pos)[:1 if ident == 67 else 99]))

    def run():
        try:
            serve(listen.accept()[0], [('minecraft:overworld', None)], 0, play)
        except (OSError, EOFError):
            pass                        # the client has left
    threading.Thread(target=run, daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
    for _ in range(60):
        c.do('wait 2', quiet=True)
        if 'air' not in c.do('block 8 63 8', quiet=True)[1][0]:
            break
    c.do('wait 10', quiet=True)

    def after(what, want, *lines):
        c.do('wait 4', quiet=True); got.clear()
        out = [c.do(line, quiet=True)[1] for line in lines]
        for _ in range(20):             # the server's thread reads them a moment later
            c.do('wait 4', quiet=True)
            if len(got) >= len(want):
                break
        live.check(what, got == want, (got, out))
    return c, conn[0], after


def number(registry, name):
    r = json.load(open(live.ROOT / 'build/pack/export/report_registries.json'))
    return r['minecraft:' + registry]['entries']['minecraft:' + name]['protocol_id']


def item(name, count=1, comps=b'\0\0'):
    return varint(count) + varint(number('item', name)) + comps


def throws():                           # which uses move the arm: remote_use_swings of Horizon
    names = 'snowball', 'ender_pearl', 'fishing_rod', 'ender_eye', 'bow', 'iron_chestplate', 'bundle', 'stick'
    c, _, after = stand([item(n) for n in names], (46, 67))
    for i, name in enumerate(names):
        c.do(f'select {i}', quiet=True); c.do('wait 3', quiet=True)
        swings = name in ('snowball', 'ender_pearl', 'fishing_rod', 'iron_chestplate', 'bundle')
        after(f'{name}: the arm {"swings" if swings else "is still"}', [(67, b'\0')] + [(46, b'')] * swings, 'use')
        c.do('useend', quiet=True)
    c.stop()


def aims():                             # use_finds_no_target of Horizon: what needs something in front of it. An egg in the
    names = 'bucket', 'water_bucket', 'cod_bucket', 'powder_snow_bucket', 'glass_bottle', 'oak_boat'        # other hand
    c, conn, after = stand([item(n) for n in names], (46, 67))
    conn.send('container_set_slot', varint(0) + varint(0) + struct.pack('>h', 45) + item('egg', 16))
    states = json.load(open(live.ROOT / 'build/pack/export/report_blocks.json'))
    at = struct.pack('>Q', 8 << 38 | 9 << 12 | 63)
    first = lambda n, **want: next(s['id'] for s in states['minecraft:' + n]['states'] if want.items() <= s.get('properties', {}).items())
    asks = lambda f, word: word in (live.ROOT / 'src' / f).read_text()        # patches aims-vitals and aims-vehicle
    later = {n for n, there in (('cod_bucket', asks('vitals.s', 'a bucket with a fish in it')),
                                ('oak_boat', asks('vehicle.s', '_veh_aims'))) if not there}
    for n in later:
        print(f'skip {n}: its patch is not in the source yet')
    full, boat = ('water_bucket', 'cod_bucket'), ('oak_boat',)        # no room for a boat on a pool of one block
    for where, state, look, finds in (
            ('the sky', first('stone'), '0 -60', ()), ('stone', first('stone'), '0 45', full + boat),
            ('water', first('water', level='0'), '0 45', full + ('bucket', 'glass_bottle')),
            ('flowing water', first('water', level='3'), '0 45', full),
            ('lava', first('lava', level='0'), '0 45', full + ('bucket',)),
            ('a wet slab', first('oak_slab', type='top', waterlogged='true'), '0 45', full + boat + ('bucket', 'glass_bottle')),
            ('powder snow', first('powder_snow'), '0 45', full + boat + ('bucket',))):
        conn.send('block_update', at + varint(state)); c.do('look ' + look, quiet=True); c.do('wait 6', quiet=True)
        for i, name in enumerate(names):
            if name in later or name == 'powder_snow_bucket' and look != '0 -60':
                continue                # there it is put down like a block
            c.do(f'select {i}', quiet=True); c.do('wait 2', quiet=True)
            after(f'{name} at {where}: {"swings" if name in finds else "the egg in the other hand flies"}',
                  [(67, b'\0')] + [(67, b'\1')] * (name not in finds) + [(46, b'')], 'use')
    c.stop()


def bundles():                          # what is told of a loom's buttons, a bundle's choice and a use that ends
    inside = b''.join(varint(number('item', n)) + varint(k) + b'\0\0' for n, k in (('stone', 12), ('dirt', 3), ('stick', 1)))
    bundle = item('bundle', 1, b'\1\0' + varint(number('data_component_type', 'bundle_contents')) + varint(3) + inside)
    # choose in a bundle, button, player action, use
    c, conn, after = stand((bundle, item('apple', 5), item('apple', 5), item('bundle')), (3, 17, 41, 67))
    use = 67, b'\0'
    done = 'packet 35 ' + struct.pack('>iB', 7, 9).hex()
    let_go = (41, b'\x06' + b'\0' * 10)
    after('a bundle is held open', [use, let_go], 'use', 'wait 230', 'useend')
    after('until the server says it is done', [use], 'use', 'wait 20', done, 'wait 2', 'useend')
    c.do('select 1', quiet=True); c.do('wait 3', quiet=True)
    after('an apple is let go', [use, let_go], 'use', 'wait 5', 'useend')
    after('but not after another slot was chosen, with the same item', [use], 'use', 'wait 5', 'select 2', 'wait 3', 'useend')
    c.do('select 1', quiet=True); c.do('wait 3', quiet=True)
    after('nor an apple the server has taken away', [use], 'use', 'wait 5', 'packet 21 ' + (varint(0) + varint(0) + struct.pack('>h', 37) + b'\0').hex(), 'wait 2', 'useend')

    c.do('openinv', quiet=True)
    after('the wheel over a bundle chooses its first stack', [(3, varint(36) + varint(0))], 'wheel 36 -1')
    after('and then the second', [(3, varint(36) + varint(1))], 'wheel 36 -1')
    after('nothing in an empty one', [], 'wheel 39 -1')
    c.do('close', quiet=True); c.do('wait 3', quiet=True)

    conn.send('open_screen', varint(5) + varint(number('menu', 'loom')) + b'\x08' + struct.pack('>H', 4) + b'Loom')
    for i, it in enumerate((item('white_banner'), item('red_dye'))):
        conn.send('container_set_slot', varint(5) + varint(1) + struct.pack('>h', i) + it)
    c.do('wait 10', quiet=True)
    after('a pattern of the loom', [(17, varint(5) + varint(3))], 'button 3')
    live.check('shows at once', c.do('button 4', quiet=True)[1][0] == 'button 1 4')
    c.do('wait 10', quiet=True)          # the packet of that button is on its way
    after('one it does not have is not sent', [], 'button 200')
    c.stop()


def chats():                            # how a message reads is its type's to say; the game's own types come without content
    text = lambda t: struct.pack('>H', len(t)) + t.encode()
    own = (b'\x0a\x0a' + text('chat') + b'\x08' + text('translation_key') + text('commands.message.display.outgoing') + b'\x09' + text('parameters')
           + b'\x08' + struct.pack('>i', 2) + text('sender') + text('content') + b'\0\0')
    # type, what is seen of "hi" from Bob to Reds
    want = [('minecraft:chat', '<Bob> hi'), ('minecraft:say_command', '[Bob] hi'), ('minecraft:emote_command', '* Bob hi'),
            ('minecraft:msg_command_incoming', 'Bob whispers to you: hi'), ('minecraft:msg_command_outgoing', 'You whisper to Reds: hi'),
            ('minecraft:team_msg_command_incoming', 'Reds <Bob> hi'), ('my:own', 'You whisper to Bob: hi')]
    listen = socket.create_server(('127.0.0.1', 0))
    types = [(n, own if n == 'my:own' else None) for n, _ in want]

    def run():
        try:
            serve(listen.accept()[0], [('minecraft:overworld', None)], 0, None, [('minecraft:chat_type', types)])
        except (OSError, EOFError):
            pass                        # the client has left
    threading.Thread(target=run, daemon=True).start()
    c = live.Client()
    c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
    c.do('wait 20', quiet=True); c.do('said', quiet=True)
    nbt = lambda t: b'\x08' + text(t)
    for i, (name, seen) in enumerate(want):
        c.do('packet 34 ' + (nbt('hi') + varint(i + 1) + nbt('Bob') + b'\1' + nbt('Reds')).hex(), quiet=True)
        c.do('wait 2', quiet=True)
        said = c.do('said', quiet=True)[1][0]
        live.check(f'a message of type {name}', said == 'said ' + seen, said)
    c.stop()


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    if sys.argv[1:]:                    # only the parts named
        for part in sys.argv[1:]:
            globals()[part]()
        raise SystemExit(bool(live.bad))
    own = [('minecraft:overworld', None), ('minecraft:the_nether', None), ('minecraft:the_end', None),
           ('a:plain', dimension(cardinal_light='default')), ('a:red', dimension(cardinal_light='nether', has_ceiling=True)),
           ('a:silent', dimension()), ('minecraft:overworld', dimension(cardinal_light='nether', min_y=-64, height=384)),
           ('minecraft:the_nether', dimension(cardinal_light='default')), ('a:other', dimension(cardinal_light='netherish'))]
    # flags: 1 sky, 2 ceiling, 4 water evaporates, 8 the Nether's shades
    want = [(0, 1), (1, 14), (2, 1), (3, 1), (3, 11), (3, 1), (0, 9), (1, 5), (3, 1)]
    for i, (name, _) in enumerate(own):
        listen = socket.create_server(('127.0.0.1', 0))
        threading.Thread(target=lambda: serve(listen.accept()[0], own, i), daemon=True).start()
        c = live.Client()
        c.do(f'connect 127.0.0.1:{listen.getsockname()[1]} Tester', quiet=True)
        for _ in range(60):
            c.do('wait 2', quiet=True)
            w = c.do('clock', quiet=True)[1][0].split()
            got = int(w[9]), int(w[13])
            if got == want[i]:
                break
        live.check(f'{i} {name}: dimension and flags', got == want[i], got)
        limits = int(w[15]), int(w[17]) # of what may be built, not of the store
        live.check('and its limits', limits == ((-64, 384) if i in (0, 6) else (0, 256)), limits)
        c.stop()
    biomes()
    places()
    rules()
    spears()
    chats()
    bundles()
    throws()
    aims()
    party()
    print('remote_dims: %d failures' % len(live.bad))
    raise SystemExit(bool(live.bad))


main()
