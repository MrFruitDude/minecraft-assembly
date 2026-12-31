#!/usr/bin/env python3
"""Players, scanners and a session service against src/servenet.s, all on 127.0.0.1.

    python3 -B test/serve_client.py [PART...]

Builds servenet.s with TEST_ENDPOINTS as a library, opens it from here and calls the _sn_* functions the way serve.s does.
The client side is written from horizon-protocol (login.rs, frame.rs, crypto/session.rs) and uses the ciphers of
tools/mock_mc_server.py. What the server sends in the configuration is compared with Horizon's recorded join
build/fixtures2/session_lan_stand.bin. Names, keys and ids are made up.
"""
import ctypes, http.server, json, os, pathlib, random, re, socket, struct, subprocess, sys, threading, time, urllib.parse, uuid, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tools'))
import mock_mc_server as M
from mock_mc_server import varint, string, Reader, IDS, Bad

OUT = ROOT / os.environ.get('SERVE_OUT', 'build/t_serveclient')      # SERVE_OUT, SERVE_SRC: for a changed copy of servenet.s
MODS = 'src/rt src/servenet src/netbuf src/netcrypt src/nbt src/rng src/json src/http src/pack src/item src/net test/stub_owner'.split()
NONE, JOIN, PLAY, LEFT = range(4)
SEC = 10 ** 9
fails = checks = 0


def check(name, ok, info=''):
    global fails, checks
    checks += 1
    if not ok:
        fails += 1
        print(f'FAIL  {name}  {str(info)[:300]}', flush=True)
    return ok


def build(name='servenet', mods=MODS, flags=('TEST_ENDPOINTS',)):
    OUT.mkdir(parents=True, exist_ok=True)
    objs = []
    for m in mods:
        o = OUT / f'{name}_{pathlib.Path(m).name}.o'
        subprocess.run(['clang', '-arch', 'arm64', *[f'-Wa,-defsym,{f}=1' for f in flags], '-I', 'src/inc', '-c', os.environ.get('SERVE_SRC', m + '.s') if m == 'src/servenet' else m + '.s', '-o', o], check=True, cwd=ROOT)
        objs.append(o)
    lib = OUT / f'{name}.dylib'
    subprocess.run(['clang', '-arch', 'arm64', '-dynamiclib', *objs, '-o', lib, '-lz', '-framework', 'Foundation', '-framework', 'Security',
                    '-framework', 'AppKit'], check=True, cwd=ROOT)
    return ctypes.CDLL(str(lib))


class SO(ctypes.Structure):
    _fields_ = [('port', ctypes.c_uint32), ('flags', ctypes.c_uint32), ('max', ctypes.c_uint32), ('threshold', ctypes.c_int32),
                ('motd', ctypes.c_char_p), ('hname', ctypes.c_char_p), ('huuid', ctypes.c_uint8 * 16)]


class WB(ctypes.Structure):
    _fields_ = [('buf', ctypes.c_void_p), ('len', ctypes.c_size_t), ('cap', ctypes.c_size_t), ('more', ctypes.c_size_t)]


HOST_UUID = bytes(range(1, 17))


class Server:
    """What serve.s will be: the main thread's side."""
    NAMES = 'login check admit conf silence write alive room close status'.split()

    def __init__(self, lib):
        self.lib, self.port = lib, 0
        lib.sn_conn.restype = ctypes.c_void_p
        lib.sn_send.argtypes = [ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t]
        self.times = (ctypes.c_int64 * 10).in_dll(lib, 'sn_times')
        self.usual = list(self.times)
        self.http = ctypes.c_int64.in_dll(lib, 'sn_test_http')
        self.public = ctypes.c_int64.in_dll(lib, 'sn_test_public')
        self.why = ctypes.c_char_p.in_dll(lib, 'sn_error')
        self.owner = ctypes.c_int32.in_dll(lib, 'owner')
        self.wb = WB()

    def open(self, offline=True, max=8, threshold=256, motd='A test world', host='Host', port=0, **times):
        so = SO(port, 1 if offline else 0, max, threshold, motd.encode(), host.encode() if host else None, (ctypes.c_uint8 * 16)(*HOST_UUID))
        self.times[:] = self.usual
        for k, v in times.items():
            self.times[self.NAMES.index(k)] = int(v * SEC)
        self.port = self.lib.sn_open(ctypes.byref(so))
        return self.port

    def close(self):
        self.lib.sn_close()
        self.times[:] = self.usual
        self.public.value = 0

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    def states(self):
        return [self.lib.sn_state(i) for i in range(128)]

    def wait(self, state, seconds=5, but=()):
        end = time.time() + seconds
        while time.time() < end:
            for i, s in enumerate(self.states()):
                if s == state and i not in but:
                    return i
            time.sleep(0.002)
        return None

    def take(self, i):
        self.wb.len = 0
        n = self.lib.sn_take(i, ctypes.byref(self.wb))
        data = ctypes.string_at(self.wb.buf, self.wb.len) if self.wb.len else b''
        out, p = [], 0
        while p < len(data):
            ident, size = struct.unpack_from('<II', data, p)
            out.append((ident, data[p + 8:p + 8 + size]))
            p += 8 + size
        assert len(out) == n, (len(out), n)
        return out

    def field(self, i, at, size):
        return ctypes.string_at(self.lib.sn_conn(i) + at, size)

    def name(self, i):
        return self.field(i, 304, 24).split(b'\0')[0].decode()

    def send(self, i, ident, body):
        p = varint(ident) + body
        self.lib.sn_send(i, p, len(p))

    def idle(self, seconds=3):
        """nothing left but what the main thread holds"""
        end = time.time() + seconds
        while time.time() < end and any(self.states()):
            for i, s in enumerate(self.states()):
                if s == LEFT:
                    self.lib.sn_release(i)
            time.sleep(0.005)
        return not any(self.states())


class CC:
    """AES-128 CFB8 through CommonCrypto, op 0 encrypts, 1 decrypts"""
    lib = ctypes.CDLL('/usr/lib/libSystem.B.dylib')

    def __init__(self, op, key, iv):
        self.ref = ctypes.c_void_p()
        assert not self.lib.CCCryptorCreateWithMode(op, 10, 0, 0, iv, key, ctypes.c_size_t(16), None, ctypes.c_size_t(0), 0, 0, ctypes.byref(self.ref))

    def run(self, data):
        out, n = ctypes.create_string_buffer(len(data) + 16), ctypes.c_size_t()
        assert not self.lib.CCCryptorUpdate(self.ref, data, ctypes.c_size_t(len(data)), out, ctypes.c_size_t(len(data) + 16), ctypes.byref(n))
        return out.raw[:n.value]


def nbt_json(r):
    """a text component as the network has it, as Python values"""
    def value(t):
        if t == 8:
            return r.take(struct.unpack('>H', r.take(2))[0]).decode('utf-8', 'surrogatepass').encode('utf-16', 'surrogatepass').decode('utf-16')
        if t == 9:
            t = r.take(1)[0]
            return [value(t) for _ in range(struct.unpack('>i', r.take(4))[0])]
        if t == 10:
            out = {}
            while (t := r.take(1)[0]):
                k = r.take(struct.unpack('>H', r.take(2))[0]).decode()
                out[k] = value(t)
            return out[''] if set(out) == {''} else out     # an element of a mixed list, as NbtOps wraps it
        raise Bad(f'tag {t}')
    return value(r.take(1)[0])


class Client(M.Conn):
    def __init__(self, port, mode='plain', source=None):
        s = socket.create_connection(('127.0.0.1', port), 5)
        super().__init__(s)
        s.settimeout(8)
        self.mode, self.config, self.options, self.profile = mode, [], [], None

    def send(self, name, body=b''):
        self.raw(self.frame(varint(IDS[self.state, 's'][name]) + body))

    def hand(self, intent=2, protocol=M.PROTOCOL, host='localhost'):
        self.state = 'handshake'
        self.send('intention', varint(protocol) + string(host) + struct.pack('>H', 25565) + varint(intent))
        self.state = 'status' if intent == 1 else 'login'

    def get(self, name=None):
        """the next packet: its name, or the Reader when it has to be `name`"""
        self.flush()
        ident, r = self.read()
        names = {v: k for k, v in IDS[self.state, 'c'].items()}
        if name is None:
            return names[ident], r
        if names[ident] != name:
            raise Bad(f'{names[ident]} instead of {name}: {self.text(names[ident], r)}')
        return r

    def text(self, name, r):
        if 'disconnect' not in name:
            return ''
        return json.loads(r.string()) if self.state == 'login' else nbt_json(r)

    def end(self):
        try:
            return self.ending()
        finally:
            self.sock.close()

    def ending(self):
        """what ended it: the text of a disconnect, '' for a plain end, 'reset' for a rude one"""
        try:
            while True:
                name, r = self.get()
                if 'disconnect' in name:
                    t = self.text(name, r)
                    try:
                        if self.sock.recv(1):
                            return 'more after the end'
                    except ConnectionResetError:
                        return 'reset after ' + str(t)
                    return (t['translate'] + ''.join('|' + w for w in t.get('with', []))) if 'translate' in t else t['text']
        except EOFError:
            return ''
        except (ConnectionResetError, BrokenPipeError):
            return 'reset'
        except socket.timeout:
            return 'nothing'

    def key(self, name, spoil=None):
        r = self.get('key')
        s = M.Session()
        s.salt = struct.unpack('>q', r.take(8))[0]
        s.name = r.string()
        s.der = r.take(r.varint())
        auth = r.take(1)[0]
        r.end()
        mine = os.urandom(32)
        der = M.Session.PREFIX + M.x25519(mine, (9).to_bytes(32, 'little'))
        shared = M.x25519(mine, s.der[12:])
        real, M.x25519 = M.x25519, lambda *_: shared
        try:
            s.finish(name, der, bool(auth))
        finally:
            M.x25519 = real
        self.session, digest = s, s.digest
        if spoil == 'digest':
            digest = bytes([digest[0] ^ 1]) + digest[1:]
        if spoil == 'der':
            der = der[:5] + b'\0' + der[6:]
        if spoil == 'zero':
            der = M.Session.PREFIX + bytes(32)
        return der, digest, auth

    def login(self, name, online=None, spoil=None):
        """up to LoginFinished"""
        self.name = name
        self.hand()
        self.send('hello', string(name) + os.urandom(16))
        if online is not None:
            der, digest, auth = self.key(name, spoil)
            if auth != 1:
                raise Bad('no session check wanted')
            online.joined[name, self.session.join] = online.profile(name)
            self.send('key', varint(len(der)) + der + digest)
        while True:
            what, r = self.get()
            if what == 'setup_compression':
                self.pending = r.varint()               # holds from LoginFinished on (login_server.rs)
                r.end()
            elif what == 'apply_options':
                self.options.append(r.take(1)[0])
                r.end()
                s = self.session
                self.raw(self.frame(varint(IDS['login', 's']['options_applied'])))
                self.enc, self.dec = CC(0, s.in_key, s.in_iv), CC(1, s.out_key, s.out_iv)
                self.buf = self.dec.run(self.buf)
            elif what == 'login_finished':
                self.profile = (r.take(16), r.string(), [])
                for _ in range(r.varint()):
                    self.profile[2].append((r.string(), r.string(), r.string() if r.take(1)[0] else None))
                self.sid, opt = r.take(16), r.take(1)[0]
                self.options.append(opt)
                r.end()
                if opt & 2:
                    self.threshold = self.pending
                self.state = 'configuration'            # what comes from here on
                return self
            else:
                raise Bad(what + ' ' + str(self.text(what, r)))

    def ack(self, more=b''):
        # LoginAcknowledged is the last packet in the old form
        t, self.threshold = self.threshold, None
        data = self.frame(varint(IDS['login', 's']['login_acknowledged']))
        self.threshold = t
        self.state = 'configuration'
        self.raw(data)

    def info(self, listed=1, lang='de_de', view=7):
        self.send('client_information', string(lang) + struct.pack('>b', view) + varint(0) + b'\1' + b'\x7f' + varint(1) + b'\0' + bytes([listed]) + varint(2))

    def configure(self, packs=(('minecraft', 'core', '26.4.1'),), listed=1):
        self.ack()
        self.send('custom_payload', string('minecraft:brand') + string('test brand'))
        self.info(listed)
        while True:
            what, r = self.get()
            self.config.append((IDS['configuration', 'c'][what], r.data))
            if what == 'select_known_packs':
                self.send('select_known_packs', varint(len(packs)) + b''.join(string(s) for p in packs for s in p))
            elif what == 'finish_configuration':
                self.send('finish_configuration')
                self.state = 'play'
                self.flush()
                return self
            elif what == 'disconnect':
                raise Bad(str(self.text(what, r)))


class Service:
    """the session service of the mock: joined has (name, join id): answer"""

    def __init__(self):
        self.joined, self.asked, self.delay, self.find = {}, [], 0, True
        me = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                u = urllib.parse.urlparse(self.path)
                me.asked.append(self.path)
                code, body = 404, b'{}'
                if u.path == '/minecraft/client' and me.find:
                    code = 200
                    body = json.dumps({'discovery': {'session': {'endpoints': {'verify': {'uri': f'http://127.0.0.1:{me.port}/verify'}, 'join': {'uri': f'http://127.0.0.1:{me.port}/join'}}}}}).encode()
                elif u.path == '/verify':
                    q = urllib.parse.parse_qs(u.query)
                    time.sleep(me.delay)
                    k = q['username'][0], q['serverId'][0]
                    a = me.joined.get(k, (204, b''))
                    if a:                       # a request without an answer is sent again by the system
                        me.joined.pop(k, None)
                    if a is None:
                        self.close_connection = True
                        self.connection.shutdown(socket.SHUT_RDWR)
                        return
                    code, body = a
                try:
                    self.send_response(code)
                    self.send_header('Content-Length', str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                except OSError:
                    pass

            def do_POST(self):                  # a client tells which game it joins
                b = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
                name = me.accounts.get((b['accessToken'], b['selectedProfile'].replace('-', '')))
                if name:
                    me.joined[name, b['serverId']] = me.profile(name)
                self.send_response(204 if name else 403)
                self.send_header('Content-Length', '0')
                self.end_headers()

            def log_message(self, *_):
                pass

        self.http = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
        self.http.daemon_threads = True
        self.port = self.http.server_address[1]
        self.answer, self.accounts = None, {}
        threading.Thread(target=self.http.serve_forever, daemon=True).start()

    def profile(self, name):
        if self.answer is not None:
            return self.answer[0]
        return 200, json.dumps({'id': self.uuid(name).hex(), 'name': name, 'properties': [
            {'name': 'textures', 'value': 'dGVzdA==' * 40, 'signature': 'c2ln' * 100}, {'name': 'plain', 'value': 'v'},
            {'name': 'x' * 65, 'value': 'too long a name'}, {'name': 'umlaut', 'value': '\u00e4\u20ac'}]}).encode()

    @staticmethod
    def uuid(name):
        return uuid.uuid5(uuid.NAMESPACE_DNS, name).bytes


def ended(f, *a, **k):
    """the text of the disconnect a login ran into"""
    try:
        f(*a, **k)
        return 'went through'
    except Bad as e:
        m = re.search(r"\{'translate': '([^']+)'(?:, 'with': \['(.*)'\])?\}|\{'text': '(.*)'\}", str(e))
        return (m.group(1) or m.group(3)) + ('|' + m.group(2) if m.group(2) else '') if m else str(e)
    except EOFError:
        return ''
    except (ConnectionResetError, BrokenPipeError):
        return 'reset'
    except socket.timeout:
        return 'nothing'


# ---------------------------------------------------------------- the parts
def part_status(sv, web):
    with sv:
        check('opens', sv.open(motd='A "quoted" \u00e4 world \\ \u20ac', max=5, status=0.05) > 0, sv.why.value)

        def ask(ping=True):
            c = Client(sv.port)
            c.hand(1)
            c.send('status_request')
            j = json.loads(c.get('status_response').string())
            if ping:
                c.send('ping_request', b'\1\2\3\4\5\6\7\x88')
                check('the pong has the same number', c.get('pong_response').rest() == b'\1\2\3\4\5\6\7\x88')
                check('... and is the end', c.end() == '')
            return j
        want = {'description': 'A "quoted" \u00e4 world \\ \u20ac', 'version': {'name': '26.4.1', 'protocol': 779},
                'players': {'max': 5, 'online': 1, 'sample': [{'id': str(uuid.UUID(bytes=HOST_UUID)), 'name': 'Host'}]}}
        got = ask()
        check('the answer for the server list', got == want, got)
        stay = []
        for listed in (1, 0):
            c = Client(sv.port).login(f'Listed{listed}').configure(listed=listed)
            stay.append(c)
            sv.lib.sn_accept(sv.wait(JOIN))
        time.sleep(0.1)
        p = ask()['players']
        names = sorted((s['name'], s['id']) for s in p['sample'])
        check('players in the list', p['online'] == 3 and names == sorted([
            ('Host', str(uuid.UUID(bytes=HOST_UUID))), ('Listed1', str(uuid.UUID(bytes=M.offline_uuid('Listed1')))),
            ('Anonymous Player', str(uuid.UUID(int=0)))]), p)
        sv.lib.sn_motd(b'another')
        time.sleep(0.1)
        check('a new text', ask()['description'] == 'another')
        c = Client(sv.port)
        c.hand(1)
        c.send('status_request')
        c.send('status_request')
        c.get('status_response')
        check('asked twice: the end', c.end() == '')
        c = Client(sv.port)
        c.hand(1)
        c.send('ping_request', bytes(8))
        check('ping without a question', c.get('pong_response').rest() == bytes(8) and c.end() == '')
        c = Client(sv.port, 'split')
        c.hand(1)
        c.send('status_request')
        check('byte by byte', json.loads(c.get('status_response').string())['players']['max'] == 5)
        c = Client(sv.port, 'merged')
        c.hand(1)
        c.send('status_request')
        c.send('ping_request', bytes(8))
        c.get('status_response')
        check('all at once', c.get('pong_response').rest() == bytes(8))
    with sv:
        sv.open(host=None, max=3)
        check('without a host nobody is there', ask(False)['players'] == {'max': 3, 'online': 0})


def part_hand(sv, web):
    with sv:
        sv.open(login=0.5)
        for name, protocol, want in (('older', 700, 'multiplayer.disconnect.outdated_client|26.4.1'),
                                     ('newer', 780, 'multiplayer.disconnect.incompatible|26.4.1'),
                                     ('old but known', 754, 'multiplayer.disconnect.incompatible|26.4.1')):
            c = Client(sv.port)
            c.hand(2, protocol)
            got = c.end()
            check(name, got == want, got)
        c = Client(sv.port)
        c.hand(3)
        got = c.end()
        check('a transfer', got == 'multiplayer.disconnect.transfers_disabled', got)
        for name, raw in (('an unknown packet', b'\1\5'), ('length 0', b'\0'), ('a length of four bytes', b'\xff\xff\xff\1'),
                          ('longer than any packet here', varint(200000) + bytes(100)), ('intent 4', varint(8) + b'\0' + varint(779) + b'\1a' + b'\0\0' + b'\4'),
                          ('cut off inside', b'\3\0\x8b\6'), ('more than it should have', varint(10) + b'\0' + varint(779) + b'\1a' + b'\0\0' + b'\1' + b'xx')):
            c = Client(sv.port)
            c.sock.sendall(raw)
            t = time.time()
            got = c.end()
            check(name, got in ('', 'reset') and time.time() - t < 0.4, (got, time.time() - t))
        c = Client(sv.port)
        t = time.time()
        got = c.end()
        check('silence before the handshake', got == '' and 0.4 < time.time() - t < 1, (got, time.time() - t))
        for name in ('', 'a b', 'x' * 17, 'n\u00e4me', 'tab\t'):
            c = Client(sv.port)
            got = ended(c.login, name)
            check(f'the name {name!r}', got in ('disconnect.genericReason|Internal Exception: java.lang.IllegalStateException: Invalid characters in username', ''), got)
        check('nothing is left', sv.idle())


def recording(name='session_lan_stand'):
    data, p, out = (ROOT / f'build/fixtures2/{name}.bin').read_bytes(), 0, []
    while p < len(data):
        state, ident, size = struct.unpack_from('<3I', data, p)
        out.append((state, ident, data[p + 12:p + 12 + size]))
        p += 12 + size
    return out


def registries(packets):
    """{registry: [names]} and {registry: {tag: [ids]}}"""
    regs, tags = [], {}
    for ident, data in packets:
        r = Reader(data)
        r.varint()
        if ident == 7:
            name, names = r.string(), []
            for _ in range(r.varint()):
                names.append(r.string())
                if r.take(1)[0]:
                    skip_nbt(r)
            r.end()
            regs.append((name, names))
        elif ident == 14:
            for _ in range(r.varint()):
                reg = tags.setdefault(r.string(), {})
                for _ in range(r.varint()):
                    t = r.string()
                    assert t not in reg
                    reg[t] = [r.varint() for _ in range(r.varint())]
            r.end()
    return regs, tags


def skip_nbt(r):
    fixed = {1: 1, 2: 2, 3: 4, 4: 8, 5: 4, 6: 8}

    def value(t):
        if t in fixed:
            r.take(fixed[t])
        elif t == 8:
            r.take(struct.unpack('>H', r.take(2))[0])
        elif t in (7, 11, 12):
            r.take(struct.unpack('>i', r.take(4))[0] * {7: 1, 11: 4, 12: 8}[t])
        elif t == 9:
            t = r.take(1)[0]
            for _ in range(struct.unpack('>i', r.take(4))[0]):
                value(t)
        elif t == 10:
            while (t := r.take(1)[0]):
                r.take(struct.unpack('>H', r.take(2))[0])
                value(t)
    value(r.take(1)[0])


def part_offline(sv, web):
    from collections import Counter
    everything = recording()
    first = next(k for k, (s, i, d) in enumerate(everything) if i == 7)     # the state's number is the one of the first registry
    rec = [(i, varint(i) + d) for s, i, d in everything if s == everything[first][0]]
    for threshold in (256, -1, 0):
        for mode in ('plain', 'merged', 'split', 'odd'):
            with sv:
                sv.open(threshold=threshold)
                c = Client(sv.port, mode).login('Offline')
                check('the profile', c.profile == (M.offline_uuid('Offline'), 'Offline', []) and c.sid == c.profile[0], c.profile)
                check('no encryption', c.enc is None and c.options == [2 if threshold >= 0 else 0], c.options)
                c.configure()
                i = sv.wait(JOIN)
                if not check(f'arrives {threshold} {mode}', i is not None and sv.name(i) == 'Offline', sv.states()):
                    continue
                check('the settings', sv.field(i, 360, 5) == b'de_de' and struct.unpack('<9i', sv.field(i, 360 + 52, 36))[:8] == (7, 0, 1, 127, 1, 0, 1, 2), struct.unpack('<9i', sv.field(i, 412, 36)))
                check('the brand', sv.field(i, 448, 11) == b'test brand\0', sv.field(i, 448, 20))
                check('accept', sv.lib.sn_accept(i) == 1 and sv.lib.sn_accept(i) == 0 and sv.lib.sn_state(i) == PLAY)
                traffic(sv, c, i, f'{threshold} {mode}', 60 if mode == 'split' else 600)
                c.sock.close()
                check('gone', sv.wait(LEFT) == i)
                check('release', sv.lib.sn_release(i) == 1 and sv.lib.sn_release(i) == 0 and sv.lib.sn_state(i) == NONE)
            if threshold == 256 and mode == 'plain':
                check('the order of the configuration', [i for i, _ in c.config] == [1, 13, 15] + [7] * 34 + [14, 3], [i for i, _ in c.config])
                (mine, tags), (theirs, want) = registries(c.config), registries(rec)
                check('34 registries as recorded', len(theirs) == 34 and [n for n, _ in mine] == [n for n, _ in theirs], [n for n, _ in theirs])
                for (n, a), (_, b) in zip(mine, theirs):
                    check('names of ' + n, a == b, (a[:3], b[:3]))
                check('the tags\' registries, both ways', set(tags) == set(want), set(tags) ^ set(want))
                for n in want:
                    check('the tags of ' + n + ', both ways', set(tags.get(n, {})) == set(want[n]), set(tags.get(n, {})) ^ set(want[n]))
                    bad = [t for t in want[n] if tags.get(n, {}).get(t) != want[n][t]]
                    check('their members in order: ' + n, not bad, bad[:5])
                known = set(json.loads((ROOT / 'build/pack/export/report_registries.json').read_text())) | {n for n, _ in mine}
                check('only registries a client has: built in or sent', set(tags) <= known, set(tags) - known)
                check('807 tags', sum(map(len, want.values())) == 807)
    with sv:
        sv.open()
        for packs in ((), (('minecraft', 'core', '26.4'),), (('minecraft', 'core', '26.4.1'), ('other', 'x', '1'))):
            got = ended(Client(sv.port).login('NoPack').configure, packs)
            check('other packs', got.startswith('This world can only be joined'), got)
        c = Client(sv.port).login('Twice')
        c.ack()
        c.info()
        c.send('select_known_packs', varint(1) + string('minecraft') + string('core') + string('26.4.1'))
        c.send('select_known_packs', varint(1) + string('minecraft') + string('core') + string('26.4.1'))
        got = c.end()
        check('packs twice', 'Unexpected request for task finish' in got, got)
        c = Client(sv.port).login('Cookie')
        c.ack()
        c.send('cookie_response', string('minecraft:a') + b'\0')
        got = c.end()
        check('a cookie nobody asked for', got == 'multiplayer.disconnect.unexpected_query_response', got)
        c = Client(sv.port).login('Broken')
        c.ack()
        c.raw(c.frame(varint(0) + b'\xff\xff'))
        got = c.end()
        check('a broken packet in the configuration', got.startswith('disconnect.genericReason|Internal Exception: '), got)
        check('nothing is left', sv.idle())


def traffic(sv, c, i, name, n):
    """n packets each way, of every size, in order and unchanged"""
    rng = random.Random(n)
    size = lambda: rng.choice((0, 1, 5, 127, 128, 254, 255, 256, 257, 900, rng.randint(0, 3000), rng.randint(0, 60000) if n > 100 else 40))
    there = [(rng.choice((0, 5, 20, 29, 40, 60)), rng.randbytes(size() // 2) + bytes(size() // 2)) for _ in range(n)]
    back = [(rng.choice((1, 5, 32, 34, 45, 47, 100, 130)), rng.randbytes(size() // 2) + bytes(size() // 2)) for _ in range(n)]
    got = []

    def write():
        for ident, body in there:
            c.raw(c.frame(varint(ident) + body))
        c.sock.sendall(whole)
    whole = b''
    if c.mode == 'merged':                      # one piece, made before the other thread reads (reading sends what is held)
        write()
        whole, c.held = c.held, b''
        write = lambda: c.sock.sendall(whole)
    t = threading.Thread(target=write)
    for k, (ident, body) in enumerate(back):
        sv.send(i, ident, body)
        if k % 50 == 49:
            sv.lib.sn_flush()
    sv.lib.sn_flush()
    t.start()
    mode, c.mode = c.mode, c.mode
    seen = []
    try:
        for _ in back:
            ident, r = c.read()
            seen.append((ident, r.rest()))
    except Exception as e:
        check('reading ' + name, False, repr(e))
    end = time.time() + 10
    while len(got) < n and time.time() < end:
        got += sv.take(i)
        time.sleep(0.001)
    t.join()
    check(f'{n} packets out {name}', seen == back, (len(seen), n))
    check(f'{n} packets in {name}', got == there, (len(got), n))


def part_online(sv, web):
    sv.http.value = web.port
    for threshold in (256, -1):
        for mode in ('plain', 'merged', 'split', 'odd'):
            with sv:
                sv.open(offline=False, threshold=threshold)
                c = Client(sv.port, mode).login('Online_1', web)
                want = (web.uuid('Online_1'), 'Online_1', [('textures', 'dGVzdA==' * 40, 'c2ln' * 100), ('plain', 'v', None), ('umlaut', '\u00e4\u20ac', None)])
                check('the profile of the service', c.profile == want and c.sid == want[0], c.profile)
                check('the steps', c.enc is not None and c.options == [1, 2 if threshold >= 0 else 0], c.options)
                c.configure()
                i = sv.wait(JOIN)
                if check(f'online {threshold} {mode}', i is not None and sv.field(i, 288, 16) == want[0]):
                    sv.lib.sn_accept(i)
                    traffic(sv, c, i, f'online {threshold} {mode}', 60 if mode == 'split' else 600)
    check('what was asked', web.asked[-1].startswith('/verify?username=Online_1&serverId=') and '/minecraft/client' in web.asked, web.asked[-2:])
    with sv:
        sv.open(offline=False, check=5)
        no, down = 'multiplayer.disconnect.unverified_username', 'multiplayer.disconnect.authservers_down'
        err = lambda e: json.dumps({'error': e}).encode()
        for name, answer, want in (('204', (204, b''), no), ('an empty object', (200, b'{}'), no), ('a bad id', (200, b'{"id":"12"}'), no),
                                   ('403', (403, err('ForbiddenOperationException')), no), ('banned', (403, err('multiplayer.access.banned')), no),
                                   ('401', (401, b''), no), ('404', (404, b'x'), no), ('500', (500, b'<html>'), down), ('503', (503, err('x')), down),
                                   ('503 that means no', (503, err('InsufficientPrivilegesException')), no), ('no answer', None, down)):
            web.answer = (answer,)
            got = ended(Client(sv.port).login, 'Refused', web)
            check('the service says ' + name, got == want, got)
        web.answer = ((200, json.dumps({'id': str(uuid.UUID(bytes=web.uuid('Dash'))), 'name': 'x'}).encode()),)
        c = Client(sv.port).login('Dash', web)
        check('an id with dashes, no properties', c.profile == (web.uuid('Dash'), 'Dash', []), c.profile)
        c.sock.close()
        web.answer = None
        web.find = False
        got = ended(Client(sv.port).login, 'NoService', web)
        check('no service in the list of services', got == down, got)
        web.find = True
        for spoil in ('digest', 'der', 'zero'):
            asked = len(web.asked)
            got = ended(Client(sv.port).login, 'Spoilt', web, spoil)
            check('a wrong ' + spoil, got in ('', 'reset') and len(web.asked) == asked, got)
        # what is encrypted comes in one piece with the packet that says so
        c = Client(sv.port)
        c.name = 'Eager'
        c.hand()
        c.send('hello', string('Eager') + bytes(16))
        der, digest, _ = c.key('Eager')
        web.joined['Eager', c.session.join] = web.profile('Eager')
        c.send('key', varint(len(der)) + der + digest)
        c.get('apply_options')
        s = c.session
        enc = CC(0, s.in_key, s.in_iv)
        c.sock.sendall(c.frame(varint(IDS['login', 's']['options_applied'])) + enc.run(c.frame(varint(IDS['login', 's']['login_acknowledged']))))
        c.dec = CC(1, s.out_key, s.out_iv)
        c.get('setup_compression')
        c.get('login_finished')
        c.state, c.threshold = 'configuration', 256
        check('encrypted bytes behind the switch', c.get('custom_payload').string() == 'minecraft:brand')
        c.sock.close()
        # somebody who never told the service
        c = Client(sv.port)
        c.hand()
        c.send('hello', string('Liar') + bytes(16))
        der, digest, _ = c.key('Liar')
        c.send('key', varint(len(der)) + der + digest)
        got = c.end()
        check('somebody else\'s name', got == no, got)
        # gone while the service thinks
        web.delay = 0.4
        for _ in range(5):
            c = Client(sv.port)
            c.hand()
            c.send('hello', string('Hasty') + bytes(16))
            der, digest, _ = c.key('Hasty')
            web.joined['Hasty', c.session.join] = web.profile('Hasty')
            c.send('key', varint(len(der)) + der + digest)
            time.sleep(0.05)
            c.sock.close()
        time.sleep(0.7)
        check('gone meanwhile', sv.idle(1))
        c = Client(sv.port)
        c.hand()
        c.send('hello', string('Closing') + bytes(16))
        der, digest, _ = c.key('Closing')
        c.send('key', varint(len(der)) + der + digest)
        time.sleep(0.1)
        t = time.time()
        sv.lib.sn_close()
        got = c.end()
        check('closed while the service thinks', got == 'multiplayer.disconnect.server_shutdown' and time.time() - t < 1.5, (got, time.time() - t))
        time.sleep(0.5)
        web.delay = 0
    with sv:
        sv.open(offline=False, check=0.3)
        web.delay = 1
        got = ended(Client(sv.port).login, 'Slow', web)
        check('a service that takes too long', got == down, got)
        time.sleep(0.9)
        web.delay = 0
    sv.http.value = 0
    with sv:
        sv.open(offline=False)
        got = ended(Client(sv.port).login, 'NoPort', web)
        check('without a service nobody is let in', got == down, got)


def join(sv, name, accept=True):
    but = [i for i, s in enumerate(sv.states()) if s == JOIN]
    c = Client(sv.port).login(name).configure()
    i = sv.wait(JOIN, but=but)
    if accept:
        sv.lib.sn_accept(i)
    return c, i


def part_places(sv, web):
    with sv:
        sv.open(max=4, admit=0.6)
        for name in ('Host', 'hOST'):
            got = ended(Client(sv.port).login, name)
            check('the host\'s name', got == 'multiplayer.disconnect.name_taken', got)
        a, ia = join(sv, 'Alpha')
        b, ib = join(sv, 'Beta')
        # the same player again: the first one goes, the second waits until it is released
        box = []
        t = threading.Thread(target=lambda: box.append(ended(lambda: box.append(Client(sv.port).login('Alpha')))))
        t.start()
        got = a.end()
        check('the first one is told', got == 'multiplayer.disconnect.duplicate_login', got)
        time.sleep(0.1)
        check('the second one waits', not box and sv.lib.sn_state(ia) == LEFT, box)
        sv.lib.sn_release(ia)
        t.join()
        check('... and is in', box[-1] == 'went through', box)
        a = box[0]
        got = ended(Client(sv.port).login, 'Alpha')
        check('while that one still configures', got == 'multiplayer.disconnect.duplicate_login', got)
        a.configure()
        ia = sv.wait(JOIN)
        sv.lib.sn_accept(ia)
        t0 = time.time()
        got = ended(Client(sv.port).login, 'Alpha')
        check('never released: too slow', got == 'multiplayer.disconnect.slow_login' and 0.5 < time.time() - t0 < 1.2, (got, time.time() - t0))
        got = ended(Client(sv.port).login, 'Gamma')
        check('a place that was not released counts, three guests fit', got == 'went through', got)
        got = ended(Client(sv.port).login, 'Delta')
        time.sleep(0.05)
        check('one that left while it configured frees its place', got == 'went through', got)
        c, ic = join(sv, 'Gamma')
        got = ended(Client(sv.port).login, 'Delta')
        check('full', got == 'multiplayer.disconnect.server_full', got)
        c.sock.close()
        sv.wait(LEFT, but=(ia,))
        for i, s in enumerate(sv.states()):
            if s == LEFT:
                sv.lib.sn_release(i)
        got = ended(Client(sv.port).login, 'Delta')
        check('free again', got == 'went through', got)
    with sv:
        sv.open(room=0.3, login=20)
        sv.public.value = 1
        lot = [Client(sv.port) for _ in range(3)]
        time.sleep(0.1)
        got = Client(sv.port).end()
        check('a fourth before play from one address', got in ('', 'reset'), got)
        lot.pop().sock.close()
        time.sleep(0.1)
        more = [join(sv, f'P{k}') for k in range(5)]
        check('those that play do not count among them', sv.states().count(PLAY) == 5)
        lot.append(Client(sv.port))
        got = Client(sv.port).end()
        check('three again', got in ('', 'reset'), got)
        for x in lot:
            x.sock.close()
        time.sleep(0.1)
        more += [join(sv, f'P{k}') for k in (5, 6)]
        lot = [Client(sv.port) for _ in range(3)]       # 7 play, 3 wait: ten
        lot.pop().sock.close()
        time.sleep(0.1)
        lot.append(Client(sv.port))
        lot[-1].hand(1)
        lot[-1].send('status_request')
        lot[-1].get('status_response')
        sv.public.value = 0
    with sv:
        sv.open(max=4, room=0.3, login=20)
        lot = [Client(sv.port) for _ in range(68)]
        time.sleep(0.05)
        got = Client(sv.port).end()
        check('full of sockets', got in ('', 'reset'), got)
        time.sleep(0.4)
        c = Client(sv.port)
        c.hand(1)
        c.send('status_request')
        check('later the oldest makes room', json.loads(c.get('status_response').string())['players']['max'] == 4)
        got = lot[0].end()
        check('... it is closed', got in ('', 'reset'), got)
        lot[1].sock.settimeout(0.1)
        got = lot[1].end()
        check('... and no other', got == 'nothing', got)


def part_time(sv, web):
    with sv:
        sv.open(alive=0.3, silence=1.0, conf=0.5)
        c, i = join(sv, 'Alive')
        for k in range(4):
            t = time.time()
            r = c.get('keep_alive')
            n = r.take(8)
            r.end()
            check('every 0.3 s', k == 0 or 0.2 < time.time() - t < 0.5, time.time() - t)
            time.sleep(0.05)
            c.send('keep_alive', n)
        time.sleep(0.05)
        ms = struct.unpack('<i', sv.field(i, 284, 4))[0]
        # (3 * latency + ms) / 4 four times from 0, with 50 ms: about 34
        check('the latency', 25 <= ms <= 60, ms)
        c.get('keep_alive')
        c.send('keep_alive', bytes(8))
        got = c.end()
        check('a wrong answer', got == 'disconnect.timeout', got)
        sv.idle()
        c, i = join(sv, 'NoAnswer')
        t = time.time()
        got = c.end()
        check('no answer', got == 'disconnect.timeout' and 0.5 < time.time() - t < 0.9, (got, time.time() - t))
        sv.idle()
        c = Client(sv.port).login('Lazy')
        t = time.time()
        got = c.end()
        check('never acknowledges', got == 'disconnect.timeout' and 0.4 < time.time() - t < 0.8, (got, time.time() - t))
        c = Client(sv.port).login('Lazy2')
        c.ack()
        got = c.end()
        check('never says its packs', got == 'disconnect.timeout', got)
        check('nothing is left', sv.idle())
    with sv:
        sv.open(alive=5, silence=0.5)
        c, i = join(sv, 'Silent')
        t = time.time()
        got = c.end()
        check('silence', got == 'disconnect.timeout' and 0.4 < time.time() - t < 0.8, (got, time.time() - t))
    with sv:
        sv.open(alive=5, silence=0.7)
        c, i = join(sv, 'Behind')               # the main thread is behind: nothing is lost and nobody blamed
        want = []
        for k in range(9000):
            c.sock.sendall(c.frame(varint(5) + struct.pack('>I', k)))
        time.sleep(1.5)
        check('it stopped listening, and holds that against nobody', sv.lib.sn_state(i) == PLAY)
        got = []
        end = time.time() + 5
        while len(got) < 9000 and time.time() < end:
            new = sv.take(i)
            check('never much more than 4000 at once', len(new) <= 4000 + 65536 // 7, len(new))
            got += new
            time.sleep(0.01)
        check('all 9000 in order', got == [(5, struct.pack('>I', k)) for k in range(9000)], len(got))
    with sv:
        sv.open(write=0.6, alive=20, silence=20)
        c, i = join(sv, 'Deaf')
        body = random.Random(1).randbytes(60000)
        for _ in range(100):
            sv.send(i, 45, body)
        sv.lib.sn_flush()
        t = time.time()
        check('a socket that takes nothing', sv.wait(LEFT, 3) == i and time.time() - t > 0.5, time.time() - t)
        sv.idle()
        c, i = join(sv, 'Reader')               # one that reads slowly but reads gets everything
        for _ in range(200):
            sv.send(i, 45, body)
        sv.lib.sn_flush()
        n = 0
        for k in range(200):
            ident, r = c.read()
            n += r.rest() == body
            if k % 20 == 0:
                time.sleep(0.05)
        check('12 MB to a slow reader', n == 200, n)


    with sv:
        sv.open(write=60, alive=60, silence=60)     # nothing but the limit of the queue can end it
        c, i = join(sv, 'Slow')
        for _ in range(250):
            sv.send(i, 45, body)
        sv.lib.sn_flush()
        time.sleep(0.3)
        check('15 MB waiting are fine', sv.lib.sn_state(i) == PLAY)
        for _ in range(300):                        # 16 MiB in the queue; what was framed already does not count
            sv.send(i, 45, body)
        sv.lib.sn_flush()
        check('more than 16 MiB waiting end it', sv.wait(LEFT, 4) == i)


def part_end(sv, web):
    with sv:
        sv.open()
        c, i = join(sv, 'Kicked')
        for k in range(50):
            sv.send(i, 45, bytes([k]) * 999)
        sv.lib.sn_kick(i, b'{"translate":"multiplayer.disconnect.kicked"}')
        sv.lib.sn_kick(i, b'{"text":"a second one"}')
        n = 0
        while True:
            what, r = c.get()
            if what == 'disconnect':
                break
            n += r.rest() == bytes([n]) * 999
        check('what was sent before arrives before', n == 50, n)
        t = c.text(what, r)
        check('the reason', t.get('translate') == 'multiplayer.disconnect.kicked', t)
        c.sock.close()
        check('left', sv.wait(LEFT) == i)
        sv.idle()
        c, i = join(sv, 'Html')
        sv.lib.sn_kick(i, '{"text":"a \u00e4 \u20ac \\" \U0001F600","color":"red","extra":[{"text":"b"}]}'.encode())
        what, r = c.get()
        check('any text component', c.text(what, r) == {'text': 'a \u00e4 \u20ac " \U0001F600', 'color': 'red', 'extra': [{'text': 'b'}]}, r.data)
        sv.idle()
        a, b = join(sv, 'A')[0], join(sv, 'B')[0]
        d = Client(sv.port).login('Halfway')
        e = Client(sv.port)
        port, t = sv.port, time.time()
        got = []
        th = [threading.Thread(target=lambda x=x: got.append(x.end())) for x in (a, b, d, e)]
        [x.start() for x in th]
        sv.lib.sn_close()
        took = time.time() - t
        [x.join() for x in th]
        check('everybody is told that it closes', sorted(got) == ['', *['multiplayer.disconnect.server_shutdown'] * 3] and took < 1.2, (got, took))
        check('nobody listens', sv.lib.sn_running() == 0)
        try:
            Client(port)
            check('the port is closed', False)
        except ConnectionRefusedError:
            pass
        check('the same port again', sv.open(port=port) == port, sv.why.value)
        check('a second game', sv.lib.sn_open(ctypes.byref(SO())) == -1 % 2 ** 32 or sv.why.value is not None, sv.why.value)
        s = socket.socket()
        s.bind(('127.0.0.1', 0))
        s.listen()
        sv.lib.sn_close()
        check('a port in use', sv.open(port=s.getsockname()[1]) == -1 and b'port' in sv.why.value, sv.why.value)
        check('nothing runs then', sv.lib.sn_running() == 0)
        s.close()
    with sv:
        sv.open()
        addresses = set(re.findall(r'inet (\d+\.\d+\.\d+\.\d+)', subprocess.run(['ifconfig'], capture_output=True, text=True).stdout)) - {'127.0.0.1'}
        for a in addresses:                     # this machine's own addresses: nothing leaves it
            s = socket.socket()
            s.settimeout(1)
            check('only 127.0.0.1 in a test build', s.connect_ex((a, sv.port)) != 0)
            s.close()
        # the owner signs out
        c, i = join(sv, 'Guest')
        sv.owner.value = 0
        t = time.time()
        got = c.end()
        check('no owner any more: it closes', got == 'multiplayer.disconnect.server_shutdown' and time.time() - t < 1.3, (got, time.time() - t))
        time.sleep(0.2)
        check('... by itself, with a reason', sv.lib.sn_running() == 0 and b'ownership' in (sv.why.value or b''), sv.why.value)
    for v in (0, 2, -1):
        sv.owner.value = v
        check('nobody hosts without owning the game', sv.open() == -1 and sv.lib.sn_running() == 0 and b'owns' in sv.why.value, sv.why.value)
    sv.owner.value = 1


def part_noise(sv, web):
    """rubbish, half logins and quick goodbyes; then a normal player still gets in, and nothing leaked"""
    rng = random.Random(7)
    fds = lambda: len(os.listdir('/dev/fd'))
    with sv:
        sv.open(login=0.5, conf=0.5, max=50)
        join(sv, 'Before')
        sv.idle(0.1)
        before = None
        for k in range(600):
            c = Client(sv.port, rng.choice(('plain', 'odd')))
            try:
                kind = k % 6
                if kind == 0:
                    c.sock.sendall(rng.randbytes(rng.randint(1, 400)))
                elif kind == 1:
                    c.hand(rng.choice((1, 2)))
                    c.sock.sendall(rng.randbytes(rng.randint(1, 60)))
                elif kind == 2:
                    c.login(f'N{k}')
                    c.ack()
                    c.raw(c.frame(rng.randbytes(rng.randint(1, 60))))
                elif kind == 3:
                    c.login(f'N{k}')
                    c.ack()
                    c.sock.sendall(rng.randbytes(rng.randint(1, 60)))
                elif kind == 4:                 # flipped bits in a compressed packet
                    c.login(f'N{k}')
                    c.ack()
                    d = bytearray(c.frame(varint(2) + string('minecraft:x') + bytes(3000)))
                    for _ in range(3):
                        d[rng.randrange(3, len(d))] ^= 1 << rng.randrange(8)
                    c.sock.sendall(d)
                else:
                    c.login(f'N{k}').configure()
                    c.raw(c.frame(rng.randbytes(rng.randint(1, 60))))
            except (OSError, Bad, EOFError):
                pass
            c.sock.close()
            if k % 20 == 19:
                sv.idle(0.02)
            if k == 119:
                sv.idle(2)
                before = fds()
        check('all gone', sv.idle(3), sv.states()[:20])
        check('no file is left open', fds() <= before, (before, fds()))
        c, i = join(sv, 'After')
        traffic(sv, c, i, 'after the noise', 300)
    import resource
    size = lambda: resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    m = None
    for k in range(60):
        with sv:
            sv.open()
            c, i = join(sv, 'Again')
            sv.send(i, 45, bytes(200000))
            sv.lib.sn_flush()
            c.read()
            c.sock.close()
        if k == 20:
            m, f = size(), fds()
    check('opening and closing 60 times costs nothing', size() - m < 6 << 20 and fds() <= f, (size() - m, fds() - f))


def part_builds(sv, web):
    """what the other builds can not do, and the real auth.s"""
    def opened(lib):
        lib.pack_open(str(PACK).encode())
        so = SO(0, 1, 8, 256, b'x', b'Host', (ctypes.c_uint8 * 16)())
        r = lib.sn_open(ctypes.byref(so))
        lib.sn_close()
        return r, ctypes.c_char_p.in_dll(lib, 'sn_error').value
    # the interim build hosts for nobody, whatever the sign-in says
    r = opened(build('local', flags=('LOCAL_INSTALL',)))
    check('LOCAL_INSTALL never hosts', r[0] == -1 and b'local installation' in r[1], r)
    for flags in (('LOCAL_INSTALL', 'HARNESS'), ('LOCAL_INSTALL', 'TEST_ENDPOINTS')):
        r = opened(build('local2', flags=flags))
        check(f'... with {flags[1]} neither', r[0] == -1 and b'local installation' in r[1], r)
    needs = lambda name: subprocess.run(['nm', '-u', str(OUT / f'{name}_servenet.o')], capture_output=True, text=True).stdout.split()
    build('harness', flags=('HARNESS',))
    check('the harness has no way to ask a session service', '_http_send' not in needs('harness'))
    check('... and does not look at the ownership', '_auth_is_owner' not in needs('harness'))
    subprocess.run(['clang', '-arch', 'arm64', '-I', 'src/inc', '-c', 'src/servenet.s', '-o', OUT / 'normal_servenet.o'], check=True, cwd=ROOT)
    check('the normal build asks both', {'_http_send', '_auth_is_owner'} <= set(needs('normal')))
    names = subprocess.run(['nm', str(OUT / 'normal_servenet.o')], capture_output=True, text=True).stdout
    check('... and has none of the test switches', '_sn_test' not in names and '_sn_times' not in names)
    # auth.s itself against the mock of the sign-in services
    for scenario, owns in (('owner', True), ('not_owned', False)):
        r = subprocess.run([sys.executable, '-B', __file__, '--auth', scenario], capture_output=True, text=True, timeout=60)
        check('with the real auth.s: ' + scenario, r.returncode == 0 and 'fine' in r.stdout, r.stdout[-300:] + r.stderr[-300:])


def auth_run(scenario):
    import shutil
    m = subprocess.Popen([sys.executable, '-B', str(ROOT / 'tools/mock_auth.py'), '--scenario', scenario, '--interval', '1', '--exit-with-parent'], stdout=subprocess.PIPE, text=True)
    os.environ['MCASM_TEST_AUTH_PORT'] = next(l for l in m.stdout if l.startswith('port ')).split()[1]
    os.environ['MCASM_MSA_CLIENT_ID'] = '0123abcd-0000-4000-8000-0000000000aa'
    lib = build('auth', [x for x in MODS if 'stub' not in x] + ['src/auth', 'src/aead'], ('TEST_ENDPOINTS', 'NO_CLIENT_ID'))
    lib.pack_open(str(PACK).encode())
    folder = OUT / ('home_' + scenario)
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir()
    lib.auth_start(str(folder).encode())
    AS = (ctypes.c_uint8 * 4096)()

    def state(want, seconds=20):
        end = time.time() + seconds
        while time.time() < end:
            lib.auth_state(AS)
            s = struct.unpack_from('<I', AS)[0]
            if s in want:
                return s
            time.sleep(0.05)
        raise SystemExit(f'state {s} instead of {want}')
    so = SO(0, 1, 8, 256, b'x', b'Host', (ctypes.c_uint8 * 16)())
    why = ctypes.c_char_p.in_dll(lib, 'sn_error')
    state([1])
    assert lib.sn_open(ctypes.byref(so)) == -1 and b'owns' in why.value, 'opened without a sign-in'
    lib.auth_sign_in()
    s = state([3, 4])
    if scenario != 'owner':
        said = ctypes.string_at(ctypes.addressof(AS) + 256, 256).split(b'\0')[0]
        assert s == 4 and b'reach' not in said, said        # the services answered, and the answer was no
        assert lib.sn_open(ctypes.byref(so)) == -1 and b'owns' in why.value, 'opened for somebody without the game'
        print(said)
    else:
        assert s == 3, ctypes.string_at(ctypes.addressof(AS) + 256, 256).split(b'\0')[0]
        assert lib.sn_open(ctypes.byref(so)) > 0, why.value
        time.sleep(1.5)
        assert lib.sn_running() == 1
        lib.auth_sign_out()
        time.sleep(1.5)
        assert lib.sn_running() == 0 and b'ownership' in why.value, 'still open after signing out'
        lib.sn_close()
    m.kill()
    print('fine')


def part_ours(sv, web):
    """net.s, our own client, against our own server"""
    lib = sv.lib
    lib.net_error.restype = ctypes.c_char_p
    lib.net_send.argtypes = [ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t]
    ident, data, size = ctypes.c_uint32(), ctypes.c_void_p(), ctypes.c_uint64()

    def poll():
        if lib.net_poll(ctypes.byref(ident), ctypes.byref(data), ctypes.byref(size)) != 1:
            return None
        return ident.value, ctypes.string_at(data, size.value) if size.value else b''

    def until(state, seconds=8):
        end = time.time() + seconds
        while lib.net_state() != state and time.time() < end and lib.net_state() != 5:
            poll()
            time.sleep(0.005)
        return lib.net_state() == state
    token, account = ctypes.c_char_p.in_dll(lib, 'net_join_token'), ctypes.c_char_p.in_dll(lib, 'net_join_uuid')
    ctypes.c_int64.in_dll(lib, 'net_test_http').value = web.port
    sv.http.value = web.port
    web.accounts['made up', web.uuid('Ours').hex()] = 'Ours'
    for offline in (True, False):
        for threshold in (256, -1):
            what = f'{"offline" if offline else "online"} {threshold}'
            with sv:
                sv.open(offline=offline, threshold=threshold, alive=0.2)
                token.value, account.value = (None, None) if offline else (b'made up', web.uuid('Ours').hex().encode())
                lib.net_connect(b'127.0.0.1', sv.port, b'Ours')
                if not check('our client joins ' + what, until(4), (lib.net_state(), lib.net_error())):
                    lib.net_close()
                    continue
                i = sv.wait(JOIN)
                check('... under its name and id', sv.name(i) == 'Ours' and sv.field(i, 288, 16) == (M.offline_uuid('Ours') if offline else web.uuid('Ours')))
                sv.lib.sn_accept(i)
                rng = random.Random(3)
                out = [(125, rng.randbytes(rng.choice((3, 255, 256, 5000)))) for _ in range(200)]
                back = [(rng.choice((29, 40)), rng.randbytes(rng.choice((0, 3, 255, 256, 5000)))) for _ in range(200)]
                for a in out:
                    sv.send(i, *a)
                sv.lib.sn_flush()
                got, there, end = [], [], time.time() + 1.5     # and seven keep-alives meanwhile
                while (g := poll()):                            # it sends only after it has read that play began
                    got.append(g)
                check('it sends', all(lib.net_send(n, b, len(b)) == 0 for n, b in back))
                while time.time() < end:
                    while (g := poll()):
                        got.append(g)
                    there += sv.take(i)
                    time.sleep(0.002)
                mine = {b for _, b in back}
                check('200 packets to our client ' + what, [g for g in got if g[0] == 125] == out, len(got))
                check('200 packets from it ' + what, [t for t in there if t in back] == back, len(there))
                check('still there after the keep-alives', lib.net_state() == 4 and sv.lib.sn_state(i) == PLAY)
                sv.lib.sn_kick(i, b'{"text":"Good bye \\ud83d\\ude00"}')
                check('our client ends', not until(9, 2) and lib.net_state() == 5)
                check('... and has the reason', 'Good bye \U0001F600' in lib.net_error().decode(), lib.net_error())
                lib.net_close()
    with sv:
        sv.open(offline=False)
        token.value = b'wrong'
        lib.net_connect(b'127.0.0.1', sv.port, b'Ours')
        until(4)
        check('without the right account it stays out', lib.net_state() == 5 and not any(s for s in sv.states()), lib.net_error())
        lib.net_close()
    sv.http.value = 0


def part_v6(sv, web):
    """the listener of the normal build, on addresses of this machine only"""
    v6 = ctypes.c_int64.in_dll(sv.lib, 'sn_test_v6')
    for how, family, to in ((1, socket.AF_INET6, '::1'), (2, socket.AF_INET, '127.0.0.1')):
        v6.value = how
        with sv:
            check('opens on ' + to, sv.open() > 0, sv.why.value)
            s = socket.socket(family)
            s.settimeout(3)
            s.connect((to, sv.port))
            s.sendall(b'\x08\0' + varint(779) + b'\1a\0\0\1' + b'\1\0')
            got = s.recv(4000)
            check('answers on ' + to, b'A test world' in got, got)
            a = sv.field(0, 104, 16)
            check('the address it counts', a == (bytes(16) if how == 1 else bytes(10) + b'\xff\xff\x7f\0\0\1'), a)
            s.close()
    v6.value = 0
    # the rule itself (mod.rs shared_address, address_key)
    key = (ctypes.c_uint8 * 16)()

    def rule(text):
        if ':' in text:
            raw = b'\x1c\x1e\0\0' + bytes(4) + socket.inet_pton(socket.AF_INET6, text) + bytes(4)
        else:
            raw = b'\x10\2\0\0' + socket.inet_aton(text) + bytes(8)
        r = sv.lib.sn_address(raw, key)
        return r, bytes(key)
    for text, public in (('127.0.0.1', 0), ('127.255.0.9', 0), ('10.0.0.1', 0), ('10.255.255.255', 0), ('11.0.0.1', 1), ('9.255.255.255', 1),
                         ('172.15.255.255', 1), ('172.16.0.0', 0), ('172.31.255.255', 0), ('172.32.0.0', 1), ('192.168.0.1', 0), ('192.169.0.1', 1),
                         ('192.167.255.255', 1), ('169.254.1.1', 0), ('169.253.1.1', 1), ('8.8.8.8', 1), ('0.0.0.0', 1), ('128.0.0.1', 1)):
        want = bytes(10) + b'\xff\xff' + socket.inet_aton(text)
        check(text, rule(text) == (public, want), rule(text))
        check('::ffff:' + text, rule('::ffff:' + text) == (public, want), rule('::ffff:' + text))
    for text, public in (('::1', 0), ('::2', 1), ('::', 1), ('fc00::1', 0), ('fdff:1::5', 0), ('fbff::1', 1), ('fe80::1', 0), ('febf::1', 0), ('fec0::1', 1),
                         ('fe7f::1', 1), ('2001:db8:1:2:3:4:5:6', 1), ('1::1', 1), ('::1:0:0:1', 1), ('::fffe:127.0.0.1', 1)):
        want = socket.inet_pton(socket.AF_INET6, text)[:8] + bytes(8)
        check(text, rule(text) == (public, want), rule(text))


def main():
    if sys.argv[1:2] == ['--auth']:
        return auth_run(sys.argv[2])
    if '--built' in sys.argv:                   # several at once: one builds, the others wait for it
        sys.argv.remove('--built')
        lib = ctypes.CDLL(str(OUT / 'servenet.dylib'))
    else:
        lib = build()
    lib.pack_open.argtypes = [ctypes.c_char_p]
    r = lib.pack_open(str(PACK).encode())
    sv, web = Server(lib), Service()
    parts = sys.argv[1:] or [n[5:] for n in globals() if n.startswith('part_')]
    for p in parts:
        t, n = time.time(), checks
        try:
            globals()['part_' + p](sv, web)
        except Exception:
            import traceback
            traceback.print_exc()
            check(p + ' ran to its end', False)
            sv.lib.sn_close()
        print(f'{p}: {checks - n} checks, {time.time() - t:.1f} s', flush=True)
    print(f'serve_client: {fails} failures, {checks} checks')
    sys.exit(fails > 0)


PACK = ROOT / 'build/pack/26.4.1.pack'
if __name__ == '__main__':
    main()
