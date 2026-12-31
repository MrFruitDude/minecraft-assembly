#!/usr/bin/env python3
"""A scripted Minecraft server for test/t_net.s: protocol 779, 127.0.0.1 only, standard library only.

The player's name picks the script (the methods named on_<name>, in lower case). Every script checks what
the client sends and ends with a disconnect whose text is the verdict: "OK <packets> <crc>" with the
number and CRC-32 of the play packets the client's main thread must have seen, or "BAD <why>".

Prints one line with its ports, then serves until its parent process is gone:
  game, broken status, nobody listens, session service, name server

Layouts: horizon-protocol/src/frame.rs, packets/*.rs, crypto/session.rs. Ids are read from ids.rs.
Nothing here is Mojang's: names, texts and data are made up.
"""
import ctypes, hashlib, hmac, http.server, json, os, pathlib, random, re, socket, struct, sys, threading, time, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
IDS_RS = ROOT / 'reference/horizon/crates/horizon-protocol/src/ids.rs'
RECORDING = ROOT / 'build/fixtures2/session_lan_stand.bin'
PROTOCOL = 779
P = 2 ** 255 - 19


def load_ids():
    out, state, way = {}, None, None
    for m in re.finditer(r'pub mod (\w+) \{|NAMES: &\[&str\] = &\[(.*?)\];', IDS_RS.read_text(), re.S):
        if m.group(1) in ('clientbound', 'serverbound'):
            way = m.group(1)[0]
        elif m.group(1):
            state = m.group(1)
        else:
            out[state, way] = {n: i for i, n in enumerate(re.findall(r'"([^"]+)"', m.group(2)))}
    return out


IDS = load_ids()


# ---------------------------------------------------------------- wire types
def varint(v):
    v &= 0xFFFFFFFF
    out = bytearray()
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)
    return bytes(out)


def string(s):
    s = s.encode() if isinstance(s, str) else s
    return varint(len(s)) + s


def nbt_text(s):
    s = s.encode()
    return b'\x08' + struct.pack('>H', len(s)) + s


class Bad(Exception):
    pass


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def take(self, n):
        if self.pos + n > len(self.data):
            raise Bad('a packet ends early')
        self.pos += n
        return self.data[self.pos - n:self.pos]

    def varint(self):
        v = shift = 0
        while True:
            b = self.take(1)[0]
            v |= (b & 127) << shift
            if b < 128:
                return v
            shift += 7

    def string(self):
        return self.take(self.varint()).decode()

    def rest(self):
        return self.take(len(self.data) - self.pos)

    def end(self):
        if self.pos != len(self.data):
            raise Bad('a packet is longer than expected')


# ---------------------------------------------------------------- crypto, from its definitions
def x25519(k, u):
    k = bytearray(k)
    k[0] &= 248
    k[31] = k[31] & 127 | 64
    k, u = int.from_bytes(k, 'little'), int.from_bytes(u, 'little') & 2 ** 255 - 1
    x2, z2, x3, z3, swap = 1, 0, u, 1, 0
    for t in range(254, -1, -1):
        bit = k >> t & 1
        if swap ^ bit:
            x2, x3, z2, z3 = x3, x2, z3, z2
        swap = bit
        a, b, c, d = x2 + z2, x2 - z2, x3 + z3, x3 - z3
        aa, bb, da, cb = a * a % P, b * b % P, d * a % P, c * b % P
        e = aa - bb
        x3, z3, x2, z2 = (da + cb) ** 2 % P, u * (da - cb) ** 2 % P, aa * bb % P, e * (aa + 121665 * e) % P
    if swap:
        x2, z2 = x3, z3
    return (x2 * pow(z2, P - 2, P) % P).to_bytes(32, 'little')


def make_sbox():
    exp, log, v = [0] * 256, [0] * 256, 1
    for i in range(255):
        exp[i], log[v] = v, i
        v ^= (v << 1) ^ (0x11B if v & 128 else 0)
        v &= 255
    box = []
    for i in range(256):
        q = exp[(255 - log[i]) % 255] if i else 0
        r = q
        for n in range(1, 5):
            r ^= (q << n | q >> 8 - n) & 255
        box.append(r ^ 0x63)
    return box


SBOX = make_sbox()
TIMES2 = [i << 1 ^ (0x11B if i & 128 else 0) for i in range(256)]


class Cfb8:
    """AES-128 CFB8, one direction."""

    def __init__(self, key, iv, decrypt):
        words = [list(key[i:i + 4]) for i in range(0, 16, 4)]
        rcon = 1
        for i in range(4, 44):
            w = list(words[-1])
            if i % 4 == 0:
                w = [SBOX[b] for b in w[1:] + w[:1]]
                w[0] ^= rcon
                rcon = TIMES2[rcon]
            words.append([a ^ b for a, b in zip(words[i - 4], w)])
        self.keys = [sum(words[i:i + 4], []) for i in range(0, 44, 4)]
        self.reg, self.decrypt = bytes(iv), decrypt

    def block(self, s):
        s = [a ^ b for a, b in zip(s, self.keys[0])]
        for n in range(1, 11):
            s = [SBOX[s[(i + 4 * (i % 4)) % 16]] for i in range(16)]
            if n < 10:
                m = []
                for c in range(0, 16, 4):
                    a, b, d, e = s[c:c + 4]
                    x = a ^ b ^ d ^ e
                    m += [a ^ x ^ TIMES2[a ^ b], b ^ x ^ TIMES2[b ^ d], d ^ x ^ TIMES2[d ^ e], e ^ x ^ TIMES2[e ^ a]]
                s = m
            s = [a ^ b for a, b in zip(s, self.keys[n])]
        return s

    def run(self, data):
        out = bytearray()
        for b in data:
            c = b ^ self.block(self.reg)[0]
            out.append(c)
            self.reg = self.reg[1:] + bytes([b if self.decrypt else c])
        return bytes(out)


def hkdf(salt, secret, info, n):
    key = hmac.new(salt, secret, 'sha256').digest()
    return hmac.new(key, info.encode() + b'\1', 'sha256').digest()[:n]


class Session:
    """SessionKeys (crypto/session.rs), the server's side."""
    SALT = bytes.fromhex('2c57d311d9daf28773382f892c0a48fc5e4ac355533c9a90')
    PREFIX = bytes.fromhex('302a300506032b656e032100')

    def __init__(self):
        self.secret = os.urandom(32)
        self.der = self.PREFIX + x25519(self.secret, (9).to_bytes(32, 'little'))
        self.name = 'mock'
        self.salt = random.getrandbits(63) - 2 ** 62

    def finish(self, client_name, client_der, auth):
        if len(client_der) != 44 or client_der[:12] != self.PREFIX:
            raise Bad('the client key is no X25519 key')
        shared = x25519(self.secret, client_der[12:])
        salt = struct.pack('>q', self.salt) + self.SALT
        who = f'a={self.name};b={client_name}'
        self.out_key = hkdf(salt, shared, f'a_to_b;{who};protocol={PROTOCOL}', 16)
        self.in_key = hkdf(salt, shared, f'b_to_a;{who};protocol={PROTOCOL}', 16)
        auth_key, check = hkdf(salt, shared, f'authenticate;{who}', 32), hkdf(salt, shared, f'verify;{who}', 32)
        self.digest = hmac.new(check, b'+'.join([
            struct.pack('>i', PROTOCOL), struct.pack('>q', self.salt), b'\1' if auth else b'\2',
            self.name.encode(), self.der, client_name.encode(), client_der]), 'sha256').digest()
        d = hmac.new(auth_key, self.der + b'+' + client_der, 'sha256').digest()[:25]
        n = int.from_bytes(d, 'big')
        self.join = ''.join('0123456789ABCDEFGHIJKLMNOPQRSTUV'[n >> 195 - 5 * i & 31] for i in range(40))
        h = 1
        for b in self.digest:
            h = h * 31 + (b - 256 if b > 127 else b) & 0xFFFFFFFF
        seed = (h - 2 ** 32 if h >> 31 else h) ^ 0x5DEECE66D
        words = []
        for _ in range(8):
            seed = seed * 0x5DEECE66D + 11 & 2 ** 48 - 1
            words.append(seed >> 16 & 0xFFFFFFFF)
        ivs = struct.pack('<8I', *words)
        self.out_iv, self.in_iv = ivs[:16], ivs[16:]


class FastCfb8:
    """The same through CommonCrypto (macOS), for megabytes. Goes on where a fresh Cfb8 stopped."""
    lib = ctypes.CDLL('/usr/lib/libSystem.B.dylib') if sys.platform == 'darwin' else None

    def __init__(self, key, slow):
        self.ref, self.slow = ctypes.c_void_p(), slow
        # encrypt, kCCModeCFB8, AES, no padding (CommonCryptor.h)
        if self.lib.CCCryptorCreateWithMode(0, 10, 0, 0, slow.reg, key, ctypes.c_size_t(16), None, ctypes.c_size_t(0),
                                            0, 0, ctypes.byref(self.ref)):
            raise RuntimeError('CommonCrypto')

    def run(self, data):
        out, n = ctypes.create_string_buffer(len(data) + 16), ctypes.c_size_t()
        if self.lib.CCCryptorUpdate(self.ref, data, ctypes.c_size_t(len(data)), out, ctypes.c_size_t(len(data) + 16),
                                    ctypes.byref(n)):
            raise RuntimeError('CommonCrypto')
        out = out.raw[:n.value]
        if self.slow:                       # our own implementation has to agree
            if out[:300] != self.slow.run(data[:300]):
                raise Bad('the two ciphers of the mock disagree')
            self.slow = None
        return out


# ---------------------------------------------------------------- one connection
KNOWN = [('minecraft', 'core', '26.4.1'), ('mock', 'extra', '1')]
JOINS = {}                                  # serverId: (token, profile), from the session service
COOKIE = b'\0\1cookie\xff'


class Conn:
    def __init__(self, sock):
        self.sock, self.buf, self.state = sock, b'', 'handshake'
        self.threshold, self.enc, self.dec = None, None, None
        self.mode, self.held = 'plain', b''
        self.seen, self.crc = 0, 0          # what the client's main thread gets
        sock.settimeout(20)
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)

    # ---- frame.rs
    def frame(self, body):
        if self.threshold is not None:
            body = varint(0) + body if len(body) < self.threshold else varint(len(body)) + zlib.compress(body, 1)
        return varint(len(body)) + body

    def raw(self, data):
        if self.enc:
            data = self.enc.run(data)
        if self.mode == 'merged':
            self.held += data
        elif self.mode == 'odd':            # pieces that ignore where packets and compressed data end
            pos = 0
            while pos < len(data):
                n = random.choice((1, 2, 3, 15, 16, 17, 700, 5000, 32768, 40000))
                self.sock.sendall(data[pos:pos + n])
                pos += n
        elif self.mode == 'split':
            for i in range(len(data)):
                self.sock.sendall(data[i:i + 1])
        else:
            self.sock.sendall(data)

    def flush(self):
        if self.held:
            self.sock.sendall(self.held)
            self.held = b''

    def send(self, name, body=b'', count=True):
        ident = IDS[self.state, 'c'][name]
        if self.state == 'play' and count:
            self.expect(ident, body)
        self.raw(self.frame(varint(ident) + body))

    def expect(self, ident, body):
        self.seen += 1
        self.crc = zlib.crc32(struct.pack('<IQ', ident, len(body)) + body, self.crc)

    def fill(self):
        self.flush()
        data = self.sock.recv(65536)
        if not data:
            raise EOFError
        self.buf += self.dec.run(data) if self.dec else data

    def exact(self, n):
        while len(self.buf) < n:
            self.fill()
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def read(self):
        """(id, Reader) of the next packet"""
        size = shift = 0
        while True:
            b = self.exact(1)[0]
            size |= (b & 127) << shift
            if b < 128:
                break
            shift += 7
            if shift > 14:
                raise Bad('a length of more than 21 bits')
        r = Reader(self.exact(size))
        if self.threshold is not None:
            full = r.varint()
            body = r.rest()
            if full:
                if full < self.threshold:
                    raise Bad('compressed below the threshold')
                body = zlib.decompress(body)
                if len(body) != full:
                    raise Bad('wrong data length')
            elif len(body) >= self.threshold:
                raise Bad('not compressed above the threshold')
            r = Reader(body)
        return r.varint(), r

    def want(self, name):
        ident, r = self.read()
        if ident != IDS[self.state, 's'][name]:
            raise Bad(f'{self.state} packet {ident} instead of {name}')
        return r

    # ---- login
    def hello(self, name=None):
        r = self.want('hello')
        self.name = r.string()
        self.uuid = r.take(16)
        r.end()

    def key(self, auth=False):
        s = self.session = Session()
        self.send('key', struct.pack('>q', s.salt) + string(s.name) + string(s.der) + bytes([auth]))
        r = self.want('key')
        der, signature = r.take(r.varint()), r.take(32)
        r.end()
        s.finish(self.name, der, auth)
        if signature != s.digest:
            raise Bad('wrong integrity digest')

    def encrypt_out(self):
        self.enc = Cfb8(self.session.out_key, self.session.out_iv, False)

    def encrypt_in(self):
        self.dec = Cfb8(self.session.in_key, self.session.in_iv, True)
        self.buf = self.dec.run(self.buf)

    def finished(self, options=0, extra=None):
        self.send('login_finished', self.uuid + string(self.name) + varint(1) + string('textures') + string('v')
                  + b'\1' + string('sig') + os.urandom(16) + bytes([options]))
        if options & 2:
            old, self.threshold = self.threshold, self.pending
        if options & 1:
            self.encrypt_out()
        self.state = 'configuration'
        if extra:                           # goes out in the new form before the client has answered
            extra()
        # the acknowledgement still comes in the old form
        self.state, new = 'login', self.threshold
        self.threshold = old if options & 2 else new
        self.want('login_acknowledged').end()
        self.threshold, self.state = new, 'configuration'
        if options & 1:
            self.encrypt_in()

    # ---- configuration
    def greeting(self):
        r = self.want('custom_payload')
        if (r.string(), r.string()) != ('minecraft:brand', 'vanilla'):
            raise Bad('wrong brand')
        r = self.want('custom_payload')
        if (r.string(), r.rest()) != ('minecraft:mod_list', b'\0'):
            raise Bad('wrong mod list')
        r = self.want('client_information')
        if (r.string(), r.rest()) != ('en_us', b'\x07\0\1\x7f\1\0\1\0'):
            raise Bad('wrong client information')

    def config_data(self):
        """What configure() expects: everything a server sends"""
        self.send('custom_payload', string('minecraft:brand') + string('mockery'))
        self.send('update_enabled_features', varint(1) + string('minecraft:vanilla'))
        self.send('select_known_packs', varint(2) + b''.join(string(s) for k in KNOWN for s in k))
        self.send('registry_data', string('mock:colors') + varint(3) + string('red') + b'\1' + b'\x0a\3' + b'\0\1v'
                  + struct.pack('>i', 7) + b'\0' + string('mock:green') + b'\0' + string('blue') + b'\1' + nbt_text('b'))
        self.send('registry_data', string('mock:colors') + varint(1) + string('late') + b'\0')
        self.send('registry_data', string('dimension_type') + varint(1) + string('overworld') + b'\0')
        self.send('update_tags', varint(2) + string('block') + varint(2) + string('logs') + varint(3) + varint(5)
                  + varint(300) + varint(7) + string('mock:none') + varint(0) + string('item') + varint(1)
                  + string('logs') + varint(1) + varint(9))
        self.send('keep_alive', struct.pack('>q', -5))
        self.send('ping', struct.pack('>i', 77))
        self.send('cookie_request', string('mock:absent'))
        self.send('store_cookie', string('mock:c') + string(b'first'))
        self.send('store_cookie', string('mock:c') + string(COOKIE))
        self.send('cookie_request', string('mock:c'))
        self.send('resource_pack_push', bytes(range(16)) + string('http://127.0.0.1/none') + string('') + b'\1\1' + nbt_text('?'))
        self.send('resource_pack_pop', b'\0')
        self.send('server_links', varint(1) + b'\1' + varint(0) + string('http://127.0.0.1/'))
        self.send('reset_chat')

    def config_answers(self):
        r = self.want('select_known_packs')
        if (r.varint(), r.string(), r.string(), r.string()) != (1, *KNOWN[0]):
            raise Bad('wrong known packs')
        r.end()
        if self.want('keep_alive').rest() != struct.pack('>q', -5):
            raise Bad('wrong keep-alive')
        if self.want('pong').rest() != struct.pack('>i', 77):
            raise Bad('wrong pong')
        self.cookie_answer('mock:absent', None)
        self.cookie_answer('mock:c', COOKIE)
        self.pack_answer(bytes(range(16)))

    def cookie_answer(self, key, value):
        r = self.want('cookie_response')
        if r.string() != key or r.rest() != (b'\0' if value is None else b'\1' + string(value)):
            raise Bad(f'wrong cookie {key}')

    def pack_answer(self, uuid):
        r = self.want('resource_pack')
        if r.take(16) != uuid or r.varint() != 1:
            raise Bad('resource pack not declined')
        r.end()

    def finish(self):
        self.send('finish_configuration')
        self.want('finish_configuration').end()
        self.state = 'play'

    def configure(self):
        self.greeting()
        self.config_data()
        self.config_answers()
        self.finish()

    # ---- play
    def echo(self, sizes):
        """The client's main thread sends the body of set_time packets back as chat_ack."""
        for n in sizes:
            body = (os.urandom(min(n, 3000)) + bytes(n))[:n]
            self.send('set_time', body)
            ident, r = self.read()
            if ident != IDS['play', 's']['chat_ack'] or r.rest() != body:
                raise Bad(f'wrong echo of {n} bytes')

    def controls(self):
        self.send('bundle_delimiter')
        self.send('keep_alive', struct.pack('>q', 1 << 40), False)
        self.send('set_health', b'abc')
        self.send('ping', b'\1\2\3\4', False)
        self.send('bundle_delimiter')
        self.send('cookie_request', string('mock:c'), False)
        self.send('resource_pack_push', bytes(16) + string('http://127.0.0.1/none') + string('') + b'\0\0', False)
        self.send('resource_pack_pop', b'\0', False)
        self.send('custom_payload', string('minecraft:brand') + string('renamed'))
        if self.want('keep_alive').rest() != struct.pack('>q', 1 << 40):
            raise Bad('wrong keep-alive')
        if self.want('pong').rest() != b'\1\2\3\4':
            raise Bad('wrong pong')
        self.cookie_answer('mock:c', COOKIE)
        self.pack_answer(bytes(16))

    def bye(self, text=None):
        self.mode = 'plain'
        self.flush()
        text = text or f'OK {self.seen} {self.crc:08x}'
        if self.state == 'login':
            self.send('login_disconnect', string(json.dumps({'text': text})))
        else:
            self.send('disconnect', nbt_text(text), False)
        self.linger()

    def linger(self):
        """Lets the client read everything: closing with unread input would reset the connection."""
        self.flush()
        try:
            self.sock.shutdown(socket.SHUT_WR)
            self.sock.settimeout(5)
            while self.sock.recv(65536):
                pass
        except OSError:
            pass

    # ---- scripts
    def on_plain(self):
        self.finished()
        self.configure()
        self.controls()
        self.echo([0, 1, 127, 128, 5000, 300000])
        self.bye()

    def on_comp(self):
        self.pending = 64
        self.send('setup_compression', varint(64))
        self.finished(2)
        self.configure()
        self.controls()
        self.echo([0, 1, 62, 63, 64, 65, 5000, 300000, 8000000])
        self.bye()

    def on_zero(self):
        self.pending = 0
        self.send('setup_compression', varint(0))
        self.finished(2)
        self.configure()
        self.echo([0, 1, 100])
        self.bye()

    def on_negative(self):                  # a negative threshold keeps compression off
        self.pending = None
        self.send('setup_compression', varint(-1))
        self.finished(2)
        self.configure()
        self.echo([0, 1, 100])
        self.bye()

    def on_enc(self):
        self.key()
        self.finished(1)
        self.configure()
        self.controls()
        self.echo([0, 1, 15, 16, 17, 700])
        self.bye()

    def on_both(self):
        self.pending = 64
        self.send('setup_compression', varint(64))
        self.key()
        self.finished(3)
        self.configure()
        self.controls()
        self.echo([0, 63, 64, 5000])
        self.bye()

    def on_options(self):                   # turned on one by one, before the login finishes
        self.key()
        self.send('apply_options', b'\1')
        self.want('options_applied').end()
        self.encrypt_out()
        self.encrypt_in()
        self.pending = 40
        self.send('setup_compression', varint(40))
        self.send('apply_options', b'\2')
        self.want('options_applied').end()
        self.threshold = 40
        self.send('custom_query', varint(300) + string('mock:q') + b'data')
        r = self.want('custom_query_answer')
        if (r.varint(), r.rest()) != (300, b'\0'):
            raise Bad('wrong query answer')
        self.send('cookie_request', string('mock:none'))
        self.cookie_answer('mock:none', None)
        self.finished()
        self.configure()
        self.echo([0, 100])
        self.bye()

    def on_split(self):
        self.mode = 'split'
        self.on_comp_small()

    def on_encsplit(self):                  # the same with both layers, a byte at a time
        self.pending = 64
        self.send('setup_compression', varint(64))
        self.key()
        self.mode = 'split'
        self.finished(3)
        self.configure()
        self.controls()
        self.echo([0, 63, 64, 700])
        self.bye()

    def on_comp_small(self):
        self.pending = 64
        self.send('setup_compression', varint(64))
        self.finished(2)
        self.configure()
        self.controls()
        self.echo([0, 64, 700])
        self.bye()

    def on_merged(self):
        self.mode = 'merged'
        self.pending = 64
        self.send('setup_compression', varint(64))
        self.finished(2, lambda: (self.config_data(), self.send('finish_configuration')))
        self.greeting()
        self.config_answers()
        self.want('finish_configuration').end()
        self.state = 'play'
        for i in range(500):
            self.send('set_health', bytes([i & 255]) * (i % 90))
        self.controls()
        self.bye()

    def on_encmerged(self):                 # encrypted bytes in the same segment as the packet that starts it
        self.mode = 'merged'
        self.key()
        self.finished(1, lambda: (self.config_data(), self.send('finish_configuration')))
        self.greeting()
        self.config_answers()
        self.want('finish_configuration').end()
        self.state = 'play'
        self.controls()
        self.echo([0, 64, 700])
        self.bye()

    def on_reconf(self):
        self.finished()
        self.configure()
        for i in range(3):
            self.echo([10])
            self.send('start_configuration', b'', False)
            while True:                     # play packets the client had on the way
                ident, r = self.read()
                if ident == IDS['play', 's']['configuration_acknowledged']:
                    break
            self.state = 'configuration'
            self.send('keep_alive', bytes(8))
            if self.want('keep_alive').rest() != bytes(8):
                raise Bad('wrong keep-alive')
            if i == 1:
                self.send('update_enabled_features', varint(1) + string('mock:second'))
            self.finish()
        self.echo([10])
        self.bye()

    def on_transfer(self):
        if self.intent == 2:
            self.finished()
            self.configure()
            self.echo([10])
            KEEP['transfer'] = self.seen, self.crc
            self.send('transfer', string('127.0.0.1') + varint(self.port), False)
            self.linger()
            return
        self.seen, self.crc = KEEP.pop('transfer')
        self.send('cookie_request', string('mock:c'))
        self.cookie_answer('mock:c', COOKIE)
        self.finished()
        self.configure()
        self.echo([10])
        self.bye()

    def on_conftransfer(self):
        if self.intent == 2:
            self.finished()
            self.greeting()
            self.send('transfer', string('127.0.0.1') + varint(self.port))
            self.linger()
            return
        self.finished()
        self.configure()
        self.bye()

    def on_conduct(self):
        self.finished()
        self.greeting()
        self.send('code_of_conduct', string('be nice'))
        self.want('accept_code_of_conduct').end()
        self.finish()
        self.bye()

    def on_flood(self):                     # more than the client keeps while its main thread is busy
        self.pending = 256
        self.send('setup_compression', varint(256))
        self.finished(2)
        self.configure()
        body = bytes(4000000)
        for i in range(30):
            self.send('set_health', bytes([i]) + body)
        self.bye()

    def on_encreplay(self):                 # the same as every online server sends it: encrypted, in any pieces
        self.on_replay(True)

    def on_replay(self, encrypt=False):     # a session recorded from a real Horizon server
        if not RECORDING.exists():
            self.finished()
            self.bye('SKIP no recording')
            return
        data = RECORDING.read_bytes()
        hidden = {IDS['play', 'c'][n] for n in ('keep_alive', 'ping', 'cookie_request', 'store_cookie',
                                                 'resource_pack_push', 'resource_pack_pop')}
        self.pending = 256
        self.send('setup_compression', varint(256))
        if encrypt:
            self.key()
        self.finished(3 if encrypt else 2)
        if encrypt:
            self.enc = FastCfb8(self.session.out_key, self.enc)
            self.mode = 'odd'
        pos, out = 0, bytearray()
        while pos < len(data):
            state, ident, size = struct.unpack_from('<3I', data, pos)
            body = data[pos + 12:pos + 12 + size]
            pos += 12 + size
            if state == 2:
                continue
            out += self.frame(varint(ident) + body)
            if state == 3 and ident == IDS['configuration', 'c']['finish_configuration']:
                self.raw(bytes(out))
                out.clear()
                while self.read()[0] != IDS['configuration', 's']['finish_configuration']:
                    pass
                self.state = 'play'
            elif state == 4 and ident not in hidden:
                self.expect(ident, body)
        threading.Thread(target=self.drain, daemon=True).start()
        self.raw(bytes(out))
        self.raw(self.frame(varint(IDS['play', 'c']['disconnect']) + nbt_text(f'OK {self.seen} {self.crc:08x}')))
        time.sleep(0.3)

    def drain(self):
        try:
            while self.sock.recv(65536):
                pass
        except OSError:
            pass

    def on_auth(self):
        self.key(True)
        token, profile = JOINS.pop(self.session.join, (None, None))
        if token != 'mock "token"' or profile != self.uuid.hex():
            raise Bad('the session service was not told')
        self.finished(1)
        self.greeting()
        self.finish()
        self.bye()
    on_denied = on_auth

    # ---- the connection ends early
    def on_drophello(self):
        pass

    def on_dropkey(self):
        self.key()

    def on_dropfinished(self):
        self.finished()

    def on_dropconfig(self):
        self.finished()
        self.greeting()
        self.config_data()

    def on_dropready(self):
        self.finished()
        self.greeting()
        self.finish()

    def on_dropplay(self):
        self.finished()
        self.configure()
        self.echo([10])
        self.raw(varint(100) + b'half a packet')

    def on_droplength(self):
        self.finished()
        self.greeting()
        self.raw(b'\xff')

    def on_silent(self):
        self.finished()
        self.greeting()
        time.sleep(4)

    def on_kicklogin(self):
        self.send('login_disconnect', string('{"text":"No ","extra":[{"text":"entry","bold":true}],"color":"red"}'))
        self.linger()

    def on_kickraw(self):
        self.send('login_disconnect', string('just words'))
        self.linger()

    def on_kickconf(self):
        self.finished()
        self.send('disconnect', b'\x0a\x08\0\4text' + struct.pack('>H', 4) + b'Full' + b'\0')
        self.linger()

    # ---- packets that break the rules
    def broken(self, data):
        self.finished()
        self.greeting()
        self.raw(data)
        self.linger()

    def broken_zip(self, data):
        self.pending = 256
        self.send('setup_compression', varint(256))
        self.finished(2)
        self.greeting()
        self.raw(varint(len(data)) + data)
        self.linger()

    def on_badzero(self):
        self.broken(b'\0')

    def on_badlength(self):
        self.broken(b'\xff\xff\xff\1')

    def on_badsmall(self):
        self.broken_zip(varint(10) + zlib.compress(bytes(10)))

    def on_badhuge(self):
        self.broken_zip(varint(8388609) + zlib.compress(bytes(8388609)))

    def on_badbomb(self):
        self.broken_zip(varint(8000000) + zlib.compress(bytes(300)))

    def on_badzip(self):
        self.broken_zip(varint(300) + b'garbage that is no zlib stream')

    def on_badsize(self):
        self.broken_zip(varint(300) + zlib.compress(os.urandom(299)))

    def on_badover(self):
        self.broken_zip(varint(300) + zlib.compress(os.urandom(301)))

    def on_badtrail(self):
        self.broken(self.frame(varint(4) + bytes(9)))

    def on_badkey(self):
        self.send('key', bytes(8) + string('mock') + string(bytes(44)) + b'\0')
        self.linger()

    def on_badpoint(self):
        self.send('key', bytes(8) + string('mock') + string(Session.PREFIX + bytes(32)) + b'\0')
        self.linger()

    def on_badoptions(self):
        self.send('apply_options', b'\1')
        self.linger()

    def on_badcomp(self):
        self.send('apply_options', b'\2')
        self.linger()

    def on_badbundle(self):
        self.finished()
        self.configure()
        self.send('bundle_delimiter')
        self.send('start_configuration')
        self.linger()

    def on_badcookies(self):
        self.finished()
        self.greeting()
        for i in range(300):
            self.send('store_cookie', string(f'mock:{i}') + string(b'x'))
        self.linger()


KEEP = {}


def play(sock, port):
    c = Conn(sock)
    c.port = port
    try:
        r = c.want('intention')
        if r.varint() != PROTOCOL:
            raise Bad('wrong protocol')
        c.host, c.told_port, c.intent = r.string(), struct.unpack('>H', r.take(2))[0], r.varint()
        r.end()
        if c.intent == 1:
            status(c)
            return
        c.state = 'login'
        c.hello()
        if c.name == 'Srv' and (c.host, c.told_port) != ('localhost.', port):
            raise Bad(f'the handshake names {c.host}:{c.told_port}')
        script = {'Srv': 'plain', 'SrvTcp': 'plain'}.get(c.name, c.name.lower())
        if c.uuid != offline_uuid(c.name) and script not in ('auth', 'denied'):
            raise Bad('wrong offline id')
        getattr(c, 'on_' + script)()
        if script.startswith('drop'):
            c.linger()
    except Bad as e:
        try:
            c.bye(f'BAD {e}')
        except OSError:
            pass
    except (EOFError, OSError):
        pass                                # the client left; its own error says why
    finally:
        sock.close()


def offline_uuid(name):
    b = bytearray(hashlib.md5(b'OfflinePlayer:' + name.encode()).digest())
    b[6], b[8] = b[6] & 15 | 0x30, b[8] & 63 | 0x80
    return bytes(b)


def want_status(c):
    c.state = 'status'
    c.want('status_request').end()


Conn.want_status = want_status


def status(c, text=None):
    c.state = 'status'
    c.want('status_request').end()
    c.send('status_response', string(text or json.dumps({
        'version': {'name': 'mock 1', 'protocol': PROTOCOL}, 'players': {'online': 3, 'max': 20},
        'description': ['A ', {'text': 'mock', 'color': 'gold'}, f' for {c.host}'],
        'favicon': 'data:image/png;base64,AAAA'}).replace('/', '\\/')))
    ident, r = c.read()
    time.sleep(0.03)
    c.send('pong_response', r.take(8))
    c.linger()


# ---------------------------------------------------------------- the other services
BROKEN = iter(range(1 << 30))               # what the next request to the second port gets, in this order
LONG = json.dumps({'version': {'name': 'x' + '\u00e9' * 100, 'protocol': PROTOCOL}, 'players': {'online': 1 << 40, 'max': -5},
                   'description': [{'text': f'{i} \u20ac ', 'color': f'#{i:06x}'} for i in range(400)]}, ensure_ascii=False)


def broken_status(sock, port):
    c, n = Conn(sock), next(BROKEN)
    try:
        if n == 1:                          # hangs up at once
            return
        c.want('intention')
        if n == 2:                          # hangs up instead of answering
            c.want_status()
        elif n == 3:                        # answers, but not the ping
            c.want_status()
            c.send('status_response', string('{}'))
            c.want('ping_request')          # read it: closing with it unread sends a reset instead of an end
        elif n == 4:                        # more text than there is room for
            status(c, LONG)
        else:
            status(c, 'this is no JSON')
    except (Bad, EOFError, OSError):
        pass
    finally:
        sock.close()


class Web(http.server.BaseHTTPRequestHandler):
    """The services' directory and the session service's join (auth.rs)"""
    protocol_version = 'HTTP/1.1'
    busy = 1

    def answer(self, code, data=None):
        body = b'' if data is None else json.dumps(data).encode()
        self.send_response(code)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        uri = f'http://127.0.0.1:{self.server.server_port}/join'
        self.answer(200, {'discovery': {'session': {'endpoints': {'join': {'uri': uri}}}}})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if body['accessToken'] == 'expired':
            self.answer(403, {'error': 'ForbiddenOperationException'})
        elif body['accessToken'] == 'mock "token"':
            if Web.busy:                    # no answer the first time
                Web.busy -= 1
                self.answer(503)
                return
            JOINS[body['serverId']] = body['accessToken'], body['selectedProfile']
            self.answer(204)
        else:
            self.answer(400, {'errorMessage': 'who?'})

    def log_message(self, *args):
        pass


def dns_answer(query, port, tcp):
    """SRV for srv.localhost and tcp.localhost, the second only over TCP; anything else does not exist"""
    labels, pos = [], 12
    while query[pos]:
        labels.append(query[pos + 1:pos + 1 + query[pos]].decode())
        pos += 1 + query[pos]
    question = query[12:pos + 5]
    if labels[:2] != ['_minecraft', '_tcp'] or labels[3:] != ['localhost'] or labels[2] not in ('srv', 'tcp'):
        return query[:2] + bytes.fromhex('8183 0001 0000 0000 0000') + question
    if labels[2] == 'tcp' and not tcp:
        return query[:2] + bytes.fromhex('8380 0001 0000 0000 0000') + question
    # the target points back at "localhost" in the question
    at = 12 + question.index(b'\x09localhost')
    data = struct.pack('>HHH', 0, 5, port) + struct.pack('>H', 0xC000 | at)
    return (query[:2] + bytes.fromhex('8180 0001 0001 0000 0000') + question + b'\xc0\x0c'
            + struct.pack('>HHIH', 33, 1, 60, len(data)) + data)


def serve_dns(udp, tcp, port):
    def over_tcp():
        while True:
            s, _ = tcp.accept()
            q = s.recv(2000)
            a = dns_answer(q[2:], port, True)
            s.sendall(struct.pack('>H', len(a)) + a[:5])
            time.sleep(0.01)
            s.sendall(a[5:])
            s.close()
    threading.Thread(target=over_tcp, daemon=True).start()
    while True:
        q, who = udp.recvfrom(2000)
        udp.sendto(dns_answer(q, port, False), who)


def listen(handler):
    s = socket.create_server(('127.0.0.1', 0), backlog=128)
    port = s.getsockname()[1]

    def loop():
        while True:
            c, _ = s.accept()
            threading.Thread(target=handler, args=(c, port), daemon=True).start()
    threading.Thread(target=loop, daemon=True).start()
    return port


def main():
    parent = os.getppid()
    game, broken = listen(play), listen(broken_status)
    web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Web)
    threading.Thread(target=web.serve_forever, daemon=True).start()
    while True:                             # UDP and TCP on the same number
        udp, tcp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM), socket.socket()
        udp.bind(('127.0.0.1', 0))
        try:
            tcp.bind(udp.getsockname())
            break
        except OSError:
            udp.close()
    tcp.listen()
    threading.Thread(target=serve_dns, args=(udp, tcp, game), daemon=True).start()
    # Nobody listens here: connections are refused. The port is released again, because macOS drops
    # connections to a port that is bound without listening, and they time out instead.
    with socket.socket() as closed:
        closed.bind(('127.0.0.1', 0))
        refused = closed.getsockname()[1]
    print(game, broken, refused, web.server_port, udp.getsockname()[1], flush=True)
    while os.getppid() == parent:
        time.sleep(0.2)


# ---------------------------------------------------------------- the assembly client against a real server
class Relay:
    """Passes one connection on to a server and reads along, by its own rules (frame.rs, ids.rs). An offline
    server: nothing is encrypted. With `mute` the client's keep-alive answers in play are left out."""

    def __init__(self, port, mute=False):
        self.mute, self.start = mute, time.time()
        self.seen = {'c': [], 's': []}      # (seconds, state, name, first 8 bytes of the body, size)
        self.ends = []                      # who stopped sending, in order: (seconds, 'c' or 's', how)
        self.state = {'c': 'login', 's': 'handshake'}
        self.threshold, self.pending = {'c': None, 's': None}, None
        self.names = {k: {i: n for n, i in v.items()} for k, v in IDS.items()}
        self.listener = socket.create_server(('127.0.0.1', 0))
        self.port, self.target = self.listener.getsockname()[1], port
        threading.Thread(target=self.serve, daemon=True).start()

    def serve(self):
        while True:                         # the client's status request comes first, the join second
            client, _ = self.listener.accept()
            server = socket.create_connection(('127.0.0.1', self.target))
            first = client.recv(4096)
            size, = first[:1]
            intent = first[size] if len(first) > size else 0
            if intent == 1:
                for a, b, d in (client, server, b''), (server, client, b''):
                    threading.Thread(target=self.copy, args=(a, b, first if a is client else d), daemon=True).start()
                continue
            for a, b, side, d in (client, server, 's', first), (server, client, 'c', b''):
                threading.Thread(target=self.watch, args=(a, b, side, d), daemon=True).start()

    @staticmethod
    def copy(a, b, data):
        try:
            while True:
                if data:
                    b.sendall(data)
                data = a.recv(65536)
                if not data:
                    break
            b.shutdown(socket.SHUT_WR)
        except OSError:
            pass

    def watch(self, a, b, side, data):
        buf, how = bytearray(), 'closed'
        try:
            while True:
                buf += data
                while True:
                    size = shift = pos = 0
                    while pos < len(buf):
                        size |= (buf[pos] & 127) << shift
                        shift, pos = shift + 7, pos + 1
                        if buf[pos - 1] < 128:
                            break
                    else:
                        break
                    if len(buf) < pos + size:
                        break
                    frame = bytes(buf[:pos + size])
                    del buf[:pos + size]
                    if self.packet(side, frame[pos:]):
                        b.sendall(frame)
                data = a.recv(65536)
                if not data:
                    break
        except OSError as e:
            how = e.strerror
        self.ends.append((time.time() - self.start, {'s': 'client', 'c': 'server'}[side], how, len(buf)))
        try:
            b.shutdown(socket.SHUT_WR)
        except OSError:
            pass

    def packet(self, side, body):
        if self.threshold[side] is not None:
            r = Reader(body)
            full = r.varint()
            body = zlib.decompress(r.rest()) if full else r.rest()
        r = Reader(body)
        state = self.state[side]
        name = self.names[state, side].get(r.varint(), '?')
        body = r.rest()
        self.seen[side].append((time.time() - self.start, state, name, body[:8], len(body)))
        if side == 'c' and name == 'setup_compression':
            self.pending = Reader(body).varint()
        if side == 'c' and name == 'login_finished':
            if body[-1] & 1:
                raise OSError(0, 'the server encrypts')
            if body[-1] & 2:
                self.threshold['c'] = self.pending
            self.state['c'] = 'configuration'
        if side == 's' and name == 'login_acknowledged':
            self.threshold['s'] = self.threshold['c']
        after = {('c', 'finish_configuration'): 'play', ('c', 'start_configuration'): 'configuration',
                 ('s', 'intention'): 'login', ('s', 'login_acknowledged'): 'configuration',
                 ('s', 'finish_configuration'): 'play', ('s', 'configuration_acknowledged'): 'configuration'}
        self.state[side] = after.get((side, name), self.state[side])
        return not (self.mute and side == 's' and state == 'play' and name == 'keep_alive')

    def count(self, side, state, name):
        return [(t, b) for t, s, n, b, _ in self.seen[side] if (s, n) == (state, name)]


def live_run():
    """tools/mpserver/start.sh --seed 5 -- python3 -B tools/mock_mc_server.py live [seconds]
    Needs build/t_net/run. Two clients at once: AsmLive stays and leaves; the relay drops the keep-alive answers of
    AsmMute, which the server therefore has to kick. That shows that staying connected means something."""
    import subprocess
    sys.path.insert(0, str(ROOT / 'tools/mpserver'))
    import server as mp
    seconds = int(sys.argv[2]) if len(sys.argv) > 2 else 50
    console = mp.Server(os.environ['MP_NAME'])
    good, bad = [], []

    def check(what, ok, more=''):
        (good if ok else bad).append(what)
        print('ok  ' if ok else 'FAIL', what, more, flush=True)
    runs = {}
    for name, mute in ('AsmLive', False), ('AsmMute', True):
        relay = Relay(int(os.environ['MP_PORT']), mute)
        env = dict(os.environ, MP_PORT=str(relay.port), MCASM_NET_PART='live', MCASM_NET_NAME=name,
                   MCASM_NET_SECONDS=str(seconds))
        runs[name] = relay, subprocess.Popen([str(ROOT / 'build/t_net/run')], env=env, stdin=subprocess.DEVNULL,
                                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    relay, child = runs['AsmLive']
    time.sleep(12)
    check('the server lists the player', 'AsmLive' in console.online(), console.online())
    print('    the server has it at', console.player('AsmLive'), flush=True)
    time.sleep(max(0, seconds - 17))
    check('... and still does shortly before the end', 'AsmLive' in console.online(), console.online())
    out = {name: r[1].communicate(timeout=60)[0] for name, r in runs.items()}
    time.sleep(1)
    check('... and no longer after it left', 'AsmLive' not in console.online(), console.online())
    for name in out:
        print(f'---- {name}, exit {runs[name][1].returncode}\n{out[name].rstrip()}', flush=True)
    print('---- on the wire', flush=True)
    check('the client is content', child.returncode == 0)
    order = []
    for side in 's', 'c':
        for t, state, name, _, size in relay.seen[side]:
            if state != 'play' or name in ('login', 'player_position', 'accept_teleportation', 'player_loaded', 'keep_alive'):
                order.append((t, side, state, name, size))
    last = None
    for t, side, state, name, size in sorted(order):
        if (side, state, name) != last:
            print(f'    {t:7.3f} s {"client" if side == "s" else "server"}: {state} {name} ({size})')
        last = side, state, name
    asked, answered = relay.count('c', 'play', 'keep_alive'), relay.count('s', 'play', 'keep_alive')
    check('every keep-alive was answered with its number', len(asked) >= 2 and [b for _, b in asked] == [b for _, b in answered],
          f'{len(asked)} asked, {len(answered)} answered, slowest {max([b[0] - a[0] for a, b in zip(asked, answered)] or [0]) * 1000:.1f} ms')
    first, end = relay.count('c', 'play', 'login')[0][0], relay.ends[0]
    check('at least 30 s in play', end[0] - first >= 30, f'{end[0] - first:.1f} s')
    chunks = relay.count('c', 'play', 'level_chunk_with_light')
    check('chunks arrived', len(chunks) > 100, f'{len(chunks)}, the first {chunks[0][0] - first if chunks else 0:.2f} s after play began')
    told = re.search(r'(\d+) play packets, (\d+) chunks', out['AsmLive'])
    check('the client counts the same chunks', bool(told) and int(told[2]) == len(chunks), told and told[0])
    check('the client ended it, between two packets', end[1:] == ('client', 'closed', 0), end)
    kicked, child = runs['AsmMute']
    text = [s for s in out['AsmMute'].splitlines() if s.startswith('before leaving')]
    check('without its answers the server kicks', child.returncode != 0 and 'state 5' in text[0], text)
    print('---- the server\'s log')
    print('\n'.join('    ' + s for s in console.log().splitlines() if 'AsmLive' in s or 'AsmMute' in s))
    print(f'{len(good)} ok, {len(bad)} failed', flush=True)
    return len(bad)


class Asm:
    """build/t_netplay/run: net.s and play.s as a player that takes commands (test/t_netplay.s)."""

    def __init__(self, port, name):
        import subprocess
        self.name, self.lines, self.more = name, [], threading.Condition()
        self.child = subprocess.Popen([str(ROOT / 'build/t_netplay/run')], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True, bufsize=1, errors='replace',
                                      env=dict(os.environ, MP_PORT=str(port), MCASM_NET_NAME=name))
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        for line in self.child.stdout:
            with self.more:
                self.lines.append(line.rstrip('\n'))
                self.more.notify_all()
        with self.more:
            self.lines.append('(end)')
            self.more.notify_all()

    def wait(self, what, start=0, seconds=20):
        """The first line from number `start` on that begins with `what` (or matches, when it is a pattern)."""
        test = what.search if hasattr(what, 'search') else lambda line: line.startswith(what)
        end = time.time() + seconds
        with self.more:
            while True:
                for i in range(start, len(self.lines)):
                    if test(self.lines[i]):
                        return self.lines[i]
                if '(end)' in self.lines[start:] or time.time() > end:
                    return None
                self.more.wait(max(0.01, end - time.time()))

    def do(self, command, answer='done', seconds=20):
        at = len(self.lines)
        self.child.stdin.write(command + '\n')
        self.child.stdin.flush()
        return self.wait(answer, at, seconds)

    def where(self):
        w = self.do('where', 'where').split()
        return {'position': [float(v) for v in w[1:4]], 'health': float(w[5]), 'food': int(w[7]), 'game_mode': int(w[9]),
                'teleports': int(w[11]), 'count': int(w[13]), 'item': w[14]}


def play_session(console, n, check):
    """One join. Every fact is asked from the server's console, never from the client."""
    from player import Player
    x, y, z = console.info['arena']
    name = f'AsmPlay{n}'
    relay = Relay(int(os.environ['MP_PORT']))
    a = Asm(relay.port, name)
    try:
        check('the world loads', a.wait('state 0 ', 0, 60) is not None, a.lines[-1:])
        check('the server lists the player', name in console.online(), console.online())
        me, there = a.where(), console.player(name)
        check('position, health, food and mode as on the server',
              [me[k] for k in ('position', 'health', 'food', 'game_mode')] == [there[k] for k in ('position', 'health', 'food', 'game_mode')],
              (me, there))
        # the position is accepted: the server has it to the last digit and does not put us back
        goal = [x + 2.5 + n / 8, float(y), z - 1.25]
        a.do('goto {} {} {}'.format(*goal))
        console.wait(4)
        got = console.player(name)['position']
        check('the server took our walk', max(abs(p - q) for p, q in zip(got, goal)) < 1e-9, got)
        check('... without a correction', a.where()['teleports'] == 1, a.where()['teleports'])
        # chunks: any block, by its full state, has to be what the server has there
        rng, wrong, names, solid = random.Random(n), [], set(), 0
        for i in range(130):
            p = (x + rng.randint(-70, 70), y + rng.randint(-60, 6), z + rng.randint(-70, 70))
            for again in range(3):          # water may be flowing just there
                ours = a.do('block {} {} {}'.format(*p), 'block').split(' ', 1)[1]
                if ours != 'none' and console.is_block(p, ours):
                    break
                time.sleep(0.1)
            else:
                wrong.append((p, ours))
            names.add(ours)
            solid += ours != 'minecraft:air'
        check('130 blocks within 70 of the spawn are the server\'s', not wrong, wrong or f'{solid} not air, {len(names)} states')
        # break one
        p = (x + 3, y, z + n % 3)
        a.do('watch {} {} {}'.format(*p))
        at = len(a.lines)
        console.command('setblock {} {} {} minecraft:dirt'.format(*p))
        check('a block the server sets arrives', a.wait('set {} {} {} minecraft:dirt kind 0'.format(*p), at) is not None)
        console.command(f'item replace entity {name} weapon.mainhand with minecraft:air')
        console.wait(4)
        at = len(a.lines)
        done = a.do('dig {} {} {}'.format(*p))
        console.wait(2)
        check('we break it', done is not None and console.is_block(p, 'minecraft:air'), a.lines[at:])
        check('... and still see it gone', a.do('block {} {} {}'.format(*p), 'block') == 'block minecraft:air')
        # place one
        console.command(f'item replace entity {name} weapon.mainhand with minecraft:oak_planks 5')
        console.wait(6)
        me = a.where()
        check('the item in the hand arrives', (me['item'], me['count']) == ('minecraft:oak_planks', 5), me)
        at = len(a.lines)
        done = a.do('place {} {} {} minecraft:oak_planks'.format(*p))
        console.wait(2)
        check('we place one', done is not None and console.is_block(p, 'minecraft:oak_planks'), a.lines[at:])
        check('... and still see it', a.do('block {} {} {}'.format(*p), 'block') == 'block minecraft:oak_planks')
        left = '\n'.join(console.command(f'data get entity {name} SelectedItem'))
        check('... and the server took it from the hand', 'oak_planks' in left and re.search(r'count: ?4\b', left) is not None, left)
        # one the server cannot accept: too far away. The prediction has to come back
        far = (x - 11, y, z + 11)
        a.do('watch {} {} {}'.format(*far))
        at = len(a.lines)
        a.do('place {} {} {} minecraft:oak_planks'.format(*far))
        check('a block out of reach is refused and undone',
              console.is_block(far, 'minecraft:air') and a.do('block {} {} {}'.format(*far), 'block') == 'block minecraft:air'
              and a.wait('set {} {} {} minecraft:oak_planks kind 1'.format(*far), at, 1) is not None, a.lines[at:])
        # somebody else
        at = len(a.lines)
        other = Player(console, 'Other')
        try:
            other.step(f'goto {x - 3.5} {y} {z + 2.25}')
            check('the second player appears by name', a.wait(re.compile(r'^player appears \d+ Other$'), at) is not None)
            console.wait(8)
            there = console.player('Other')['position']
            at = len(a.lines)
            a.do('players')
            a_line = a.wait(re.compile(r'^player \d+ Other '), at, 1)
            ours = [float(v) for v in a_line.split()[3:6]] if a_line else [0, 0, 0]
            check('... and stands where the server has it', max(abs(p - q) for p, q in zip(ours, there)) < 1 / 2048, (ours, there))
            at = len(a.lines)
            other.step(f'chat hello {n} from the other side')
            check('its chat arrives', a.wait(re.compile(f'^chat 1 .*Other.*hello {n} from the other side'), at) is not None, a.lines[at:])
            a.do(f'chat greetings {n} from assembly')
            time.sleep(0.5)
            check('ours reaches the server', any(name in s and f'greetings {n} from assembly' in s for s in console.log().splitlines()))
            check('... and comes back', a.wait(re.compile(f'^chat 1 .*{name}.*greetings {n} from assembly'), at) is not None)
            console.act_say(f'round {n}')
            check('the server\'s own line arrives', a.wait(re.compile(f'^chat [02] .*round {n}'), at) is not None)
            at = len(a.lines)
        finally:
            other.leave()
        check('the second player goes', a.wait('player goes', at) is not None)
        me, there = a.where(), console.player(name)
        check('we stand where we stood', me['position'] == goal and me['teleports'] == 1 and there['position'] == me['position'], (me, there))
        at = len(a.lines)
        a.child.stdin.write('leave\n')
        a.child.stdin.flush()
        a.child.wait(20)
        a.wait('(end)', at)
        print('    ' + '\n    '.join(a.lines[at:]))
        check('the client is content', a.child.returncode == 0)
        time.sleep(0.5)
        check('the client ended it, between two packets', relay.ends[0][1:] == ('client', 'closed', 0), relay.ends[:1])
        check('the server lists it no more', name not in console.online(), console.online())
        print('\n'.join('    ' + s for s in console.log().splitlines() if name in s and 'System chat' not in s))
    finally:
        if a.child.poll() is None:
            a.child.kill()
            print('    the client said:\n    ' + '\n    '.join(a.lines[-40:]))


def play_run(rounds=3):
    """net.s and play.s together against the real server, `rounds` joins one after the other."""
    sys.path.insert(0, str(ROOT / 'tools/mpserver'))
    import server as mp
    console = mp.Server(os.environ['MP_NAME'])
    console.info = json.loads(console.info_file.read_text())
    good, bad = [], []

    def check(what, ok, more=''):
        (good if ok else bad).append(what)
        print('ok  ' if ok else 'FAIL', what, '' if ok and len(str(more)) > 160 else more, flush=True)
    for n in range(1, rounds + 1):
        print(f'==== session {n}', flush=True)
        try:
            play_session(console, n, check)
        except Exception as e:
            import traceback
            traceback.print_exc()
            check('the session ran to its end', False, repr(e))
    print(f'{len(good)} ok, {len(bad)} failed', flush=True)
    return len(bad)


if __name__ == '__main__':
    if sys.argv[1:2] == ['live']:           # both in one go, because the server takes a while to start
        failed = live_run()
        if (ROOT / 'build/t_netplay/run').exists():
            failed += play_run()
        sys.exit(bool(failed))
    if sys.argv[1:2] == ['play']:
        sys.exit(bool(play_run()))
    main()
