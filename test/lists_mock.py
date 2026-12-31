#!/usr/bin/env python3
"""Worlds, a server list and status servers for test/t_lists.s. Everything is made up and stays in
build/t_lists; the servers listen on 127.0.0.1 only.

  lists_mock.py serve           makes the folders, prints the ports, serves until its parent is gone
  lists_mock.py check STEP      looks at the files after a step (exit code 0 = right), or changes them
"""
import fcntl, gzip, json, os, pathlib, shutil, socket, struct, sys, threading, time, zlib, base64

ROOT = pathlib.Path(__file__).resolve().parent.parent / 'build/t_lists'
HOME, SAVES, ORIG = ROOT / 'home', ROOT / 'home/saves', ROOT / 'orig'


# ---- NBT, independent of nbt.s
class Byte(int): pass
class Long(int): pass
class Flt(float): pass


def mutf8(text):                            # Java's: a character of four bytes is a surrogate pair of three each
    units = text.encode('utf-16-be')
    return b''.join(chr(units[i] << 8 | units[i + 1]).encode('utf-8', 'surrogatepass') for i in range(0, len(units), 2))


def text8(data):
    assert not any(b >= 0xf0 for b in data), 'plain UTF-8 where Java wants a pair'
    return data.decode('utf-8', 'surrogatepass').encode('utf-16-be', 'surrogatepass').decode('utf-16-be')


def tag(v):
    if isinstance(v, Byte): return 1, struct.pack('>b', v)
    if isinstance(v, Long): return 4, struct.pack('>q', v)
    if isinstance(v, Flt): return 6, struct.pack('>d', v)
    if isinstance(v, int): return 3, struct.pack('>i', v)
    if isinstance(v, str): return 8, struct.pack('>H', len(mutf8(v))) + mutf8(v)
    if isinstance(v, list):
        items = [tag(x) for x in v]
        return 9, bytes([items[0][0] if items else 0]) + struct.pack('>i', len(items)) + b''.join(b for _, b in items)
    return 10, b''.join(bytes([t]) + tag(k)[1] + b for k, (t, b) in ((k, tag(x)) for k, x in v.items())) + b'\0'


def dump(v):
    return b'\x0a\0\0' + tag(v)[1]


def load(data):
    pos = 0

    def take(n):
        nonlocal pos
        pos += n
        assert pos <= len(data)
        return data[pos - n:pos]

    def text():
        return text8(take(struct.unpack('>H', take(2))[0]))

    def value(t):
        if t == 1: return Byte(struct.unpack('>b', take(1))[0])
        if t == 3: return struct.unpack('>i', take(4))[0]
        if t == 4: return Long(struct.unpack('>q', take(8))[0])
        if t == 6: return Flt(struct.unpack('>d', take(8))[0])
        if t == 8: return text()
        if t == 9:
            e, n = take(1)[0], struct.unpack('>i', take(4))[0]
            return [value(e) for _ in range(n)]
        assert t == 10, t
        out = {}
        while (k := take(1)[0]):
            name = text()
            out[name] = value(k)
        return out

    assert take(1) == b'\x0a'
    text()
    out = value(10)
    assert pos == len(data)
    return out


def png(w, h, color):
    row = b'\0' + bytes(color) * w
    chunk = lambda k, d: struct.pack('>I', len(d)) + k + d + struct.pack('>I', zlib.crc32(k + d))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + \
        chunk(b'IDAT', zlib.compress(row * h)) + chunk(b'IEND', b'')


RED, BLUE = base64.b64encode(png(64, 64, (255, 0, 0, 255))).decode(), base64.b64encode(png(64, 64, (0, 0, 255, 255))).decode()
WIDE = base64.b64encode(png(100, 20, (1, 2, 3, 255))).decode()


# ---- folders
def world(folder, data, mtime=None, name='level.dat'):
    p = SAVES / folder
    p.mkdir(parents=True, exist_ok=True)
    raw = data if isinstance(data, bytes) else gzip.compress(dump({'Data': data}))
    (p / name).write_bytes(raw)
    if mtime:
        os.utime(p / name, (mtime, mtime))
    return p


def level(**more):
    return {'DataVersion': 5141, 'version': 19133, **more, 'Player': {'Pos': [Flt(1.5), Flt(70), Flt(-3)]}, 'odd': [1, 2, 3]}


def prepare():
    for d in (HOME, ORIG, ROOT / 'names', ROOT / 'many', ROOT / 'canary'):
        if d.exists():
            shutil.rmtree(d)
    for d in (SAVES, ORIG, ROOT / 'many', ROOT / 'canary'):
        d.mkdir(parents=True)
    a = world('Alpha', level(LevelName='\u00c4lpha one', GameType=1, LastPlayed=Long(1700000000000), allowCommands=Byte(1),
              difficulty_settings={'difficulty': 'hard', 'hardcore': Byte(1), 'locked': Byte(0)},
              Version={'Name': '26.4.1', 'Id': 5141, 'Snapshot': Byte(0), 'Series': 'main'}))
    (a / 'icon.png').write_bytes(png(64, 64, (10, 20, 30, 255)))
    (a / 'region').mkdir()
    (a / 'region/r.0.0.mca').write_bytes(b'x' * 5000)
    b = world('Beta', level(LevelName='Beta', GameType=0, LastPlayed=Long(1800000000000)))
    (b / 'icon.png').write_bytes(png(32, 32, (9, 9, 9, 255)))
    world('NoName', level(GameType=2), 1600000000.5)
    world('Empty name', level(LevelName='', GameType=77, hardcore=Byte(1), LastPlayed=Long(1550000000000)))
    cut = gzip.compress(dump({'Data': level(LevelName='Cut')}))
    world('Cut', cut[:-20], 1500000000)
    world('OldOnly', level(LevelName='Old'), 1450000000, 'level.dat_old')
    world('BadTime', level(LevelName='Bad time', LastPlayed=Long(-5)), 1400000000)
    world('Format', {**level(LevelName='Format'), 'version': 5}, 1300000000)
    (SAVES / 'Nothing').mkdir()
    (SAVES / 'file.txt').write_text('no world')
    (ROOT / 'canary/keep.txt').write_text('canary')
    (ROOT / 'canary/level.dat').write_bytes(gzip.compress(dump({'Data': level(LevelName='Canary')})))
    (SAVES / 'Link').symlink_to('../../canary')
    i = world('Inner', level(LevelName='Inner', LastPlayed=Long(1250000000000)))
    (i / 'deep/er').mkdir(parents=True)
    (i / 'deep/er/data').symlink_to('../../../../../canary')
    (i / 'deep/file').symlink_to('../../../../canary/keep.txt')
    for n in range(300):
        (i / f'deep/f{n}').write_text('x')
    (SAVES / 'Fifo').mkdir()
    os.mkfifo(SAVES / 'Fifo/level.dat')
    world('Held', level(LevelName='Held', LastPlayed=Long(1200000000000)))
    for f in ('Alpha', 'NoName'):
        shutil.copy(SAVES / f / 'level.dat', ORIG / f)
    for n in range(805):
        d = ROOT / f'many/w{n}'
        d.mkdir()
        (d / 'level.dat').write_bytes(gzip.compress(dump({'Data': {'version': 19133, 'LevelName': f'w{n}', 'LastPlayed': Long(n * 7919 % 805 * 1000)}}), 1))


# ---- status servers
def varint(v):
    out = bytearray()
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    return bytes(out + bytes([v]))


def frame(sock):
    def exact(n):
        out = b''
        while len(out) < n:
            part = sock.recv(n - len(out))
            if not part:
                raise EOFError
            out += part
        return out
    n = shift = 0
    while True:
        b = exact(1)[0]
        n |= (b & 127) << shift
        shift += 7
        if b < 128:
            return exact(n)


def reply(sock, status, wait=0.0):
    frame(sock), frame(sock)
    time.sleep(wait)
    if status is None:
        time.sleep(30)
        return
    text = json.dumps(status).encode()
    body = b'\0' + varint(len(text)) + text
    sock.sendall(varint(len(body)) + body)
    ping = frame(sock)
    sock.sendall(varint(len(ping)) + ping)
    time.sleep(0.2)


PLAYERS = {'online': 3, 'max': 20}
OK = {'name': 'any', 'protocol': 779}
ANSWERS = {
    'good': {'version': OK, 'players': PLAYERS, 'favicon': 'data:image/png;base64,' + RED[:40] + '\n' + RED[40:],
             'description': ['plain ', {'text': 'gold', 'color': 'gold', 'bold': True}, {'text': '\u20ac', 'color': '#fe5454', 'italic': True}, '\nend']},
    'other': {'version': {'name': 'Newer 99', 'protocol': 4242}, 'players': PLAYERS, 'description': 'other', 'favicon': 'data:image/png;base64,' + WIDE},
    'old': {'description': 'old', 'players': {'online': 0, 'max': 1}},
    'noplayers': {'version': OK, 'description': 'nobody'},
    'badpic': {'version': OK, 'players': PLAYERS, 'description': 'bad', 'favicon': 'data:image/png;base64,AAAA'},
    'quiet': None,
}


def serve():
    parent = os.getppid()
    prepare()
    ports = {}
    for name, status in ANSWERS.items():
        listener = socket.create_server(('127.0.0.1', 0))
        ports[name] = listener.getsockname()[1]

        def loop(listener=listener, status=status):
            def one(c):
                try:
                    reply(c, status)
                except (OSError, EOFError):
                    pass
                c.close()
            while True:
                threading.Thread(target=one, args=(listener.accept()[0],), daemon=True).start()
        threading.Thread(target=loop, daemon=True).start()
    with socket.socket() as closed:
        closed.bind(('127.0.0.1', 0))
        ports['refused'] = closed.getsockname()[1]
    rows = [{'name': n, 'ip': f'127.0.0.1:{p}', 'hidden': Byte(0)} for n, p in ports.items()]
    rows[0].update(acceptTextures=Byte(1), acceptedCodeOfConduct=1234, icon=BLUE)
    rows[4].update(icon=BLUE)
    rows.insert(3, {'name': 'secret', 'ip': '127.0.0.1:1', 'icon': RED, 'acceptTextures': Byte(0), 'hidden': Byte(1)})
    rows.append({'name': 'bad address', 'ip': 'a..b:77'})
    (HOME / 'servers.dat').write_bytes(dump({'servers': rows}))
    shutil.copy(HOME / 'servers.dat', ORIG / 'servers.dat')
    held = open(SAVES / 'Held/session.lock', 'w')
    fcntl.flock(held, fcntl.LOCK_EX)
    print(*ports.values(), flush=True)
    while os.getppid() == parent:
        time.sleep(0.2)


# ---- checks
def servers():
    return load((HOME / 'servers.dat').read_bytes())['servers']


def names():
    return [r['name'] for r in servers()]


def renamed(folder, name, before):
    new, old = gzip.decompress((SAVES / folder / 'level.dat').read_bytes()), gzip.decompress((ORIG / folder).read_bytes())
    if before is None:                      # there was none: it comes first in Data
        want = dump({'Data': {'LevelName': name, **load(old)['Data']}})
    else:
        want = old.replace(tag(before)[1], tag(name)[1])
    assert new == want
    assert sorted(p.name for p in (SAVES / folder).iterdir() if 'level' in p.name) == ['level.dat']


def check(step):
    first = [n for n in ANSWERS] + ['refused', 'bad address', 'secret']
    if step == 'rename':
        renamed('Alpha', 'New \u540d', '\u00c4lpha one')
        renamed('NoName', 'Named \U0001f600', None)
    elif step == 'deleted':
        for f in ('Alpha', 'Inner', 'Cut', 'Fifo'):
            assert not os.path.lexists(SAVES / f), f
        for f in ('Beta', 'Held', 'NoName', 'Link', 'Nothing', 'file.txt'):
            assert os.path.lexists(SAVES / f), f
        assert (ROOT / 'canary/keep.txt').read_text() == 'canary' and len(list((ROOT / 'canary').iterdir())) == 2
    elif step == 'icons':                   # after the answers: pictures kept, everything else as it was
        rows, old = servers(), load((ORIG / 'servers.dat').read_bytes())['servers']
        assert [r['name'] for r in rows] == first
        assert rows[0] == {**old[0], 'icon': RED}
        assert rows[1]['icon'] == WIDE
        assert 'icon' not in rows[4]
        assert rows[8] == old[3]
        assert rows[7]['hidden'] == 0
    elif step == 'edited':
        rows = servers()
        assert [r['name'] for r in rows] == ['other', 'good', 'old', 'noplayers', 'badpic', 'bad address', 'fresh', 'back'], names()
        assert rows[1]['acceptTextures'] == 1 and rows[1]['acceptedCodeOfConduct'] == 1234
        assert rows[7] == {'name': 'back', 'ip': '127.0.0.1:1', 'acceptTextures': 0, 'hidden': 0}
        assert rows[6]['ip'].endswith('/') is False and 'icon' not in rows[6]
    elif step == 'touch':                   # another game adds one
        (HOME / 'servers.dat').write_bytes(dump({'servers': servers() + [{'name': 'theirs', 'ip': '127.0.0.1:2'}]}))
    elif step == 'touched':
        assert names()[-1] == 'theirs' and 'lost' not in names()
    elif step == 'badrow':
        (HOME / 'servers.dat').write_bytes(dump({'servers': [{'name': 'one', 'ip': '127.0.0.1:1'}, {'name': 'no address'}, {'name': 'two', 'ip': '127.0.0.1:2'}]}))
        shutil.copy(HOME / 'servers.dat', ORIG / 'now')
    elif step == 'corrupt':
        (HOME / 'servers.dat').write_bytes(b'\x0a\0\0\x09this is not NBT')
        shutil.copy(HOME / 'servers.dat', ORIG / 'now')
    elif step == 'same':
        assert (HOME / 'servers.dat').read_bytes() == (ORIG / 'now').read_bytes()
    elif step == 'gone':
        (HOME / 'servers.dat').unlink()
    elif step == 'new':
        assert servers() == [{'name': 'first', 'ip': '127.0.0.1', 'hidden': 0}]
        assert [p.name for p in HOME.iterdir() if 'servers' in p.name] == ['servers.dat']
    elif step == 'link':                    # a list that is a link is not ours to write
        (HOME / 'servers.dat').rename(ROOT / 'canary/servers.dat')
        (HOME / 'servers.dat').symlink_to('../canary/servers.dat')
        shutil.copy(ROOT / 'canary/servers.dat', ORIG / 'now')
    else:
        raise SystemExit(f'no step {step}')


if __name__ == '__main__':
    serve() if sys.argv[1] == 'serve' else check(sys.argv[2])
