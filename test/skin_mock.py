#!/usr/bin/env python3
"""The services and the texture host for test/t_skin.s, on 127.0.0.1 alone, with pictures and a key made here.

    python3 -I test/skin_mock.py build/t_skin      writes cases.bin, vectors.inc and at last port; ends after 120 s
What a case must look like is worked out here from the rules in Horizon's skins.rs, not by the code under test."""
import base64, hashlib, http.server, json, os, random, struct, subprocess, sys, threading, uuid, zlib

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
rnd = random.Random(7)
SSL = '/usr/bin/openssl'
HOST = 'https://textures.minecraft.net/texture/'

# ---- key and signatures
key = os.path.join(out, 'key.pem')
def ssl(*a, data=None): return subprocess.run([SSL, *a], input=data, capture_output=True, check=True).stdout
def newkey(path): open(path, 'wb').write(ssl('genrsa', '2048'))
newkey(key); newkey(key + '2')
def public(path): return base64.b64encode(ssl('rsa', '-in', path, '-pubout', '-outform', 'DER')).decode()
def sign(text, path=key): return base64.b64encode(ssl('dgst', '-sha1', '-sign', path, data=text.encode())).decode()

# ---- pictures
def png(w, h, px):
    raw = b''.join(b'\0' + bytes(px[y*w*4:(y+1)*w*4]) for y in range(h))
    def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b'')
def noise(w, h, alpha=None):
    p = bytearray(rnd.randbytes(w*h*4))
    if alpha is not None: p[3::4] = bytes([alpha])*(w*h)
    return p
def fill(p, x0, y0, x1, y1, a):
    for y in range(y0, y1):
        for x in range(x0, x1): p[(y*64+x)*4+3] = a
def skin(h, src):                                   # process_legacy_skin
    p = bytearray(64*64*4); p[:len(src)] = src
    if h == 32:
        def copy(sx, sy, ox, oy, w, hh):            # mirrored left to right
            for y in range(hh):
                for x in range(w):
                    a = ((sy+y)*64+sx+x)*4; b = ((sy+oy+y)*64+sx+ox+w-1-x)*4
                    p[b:b+4] = p[a:a+4]
        for r in ((4,16,16,32,4,4),(8,16,16,32,4,4),(0,20,24,32,4,12),(4,20,16,32,4,12),(8,20,8,32,4,12),(12,20,16,32,4,12),
                  (44,16,-8,32,4,4),(48,16,-8,32,4,4),(40,20,0,32,4,12),(44,20,-8,32,4,12),(48,20,-16,32,4,12),(52,20,-8,32,4,12)): copy(*r)
    fill(p, 0, 0, 32, 16, 255)
    if h == 32 and all(p[(y*64+x)*4+3] >= 128 for y in range(32) for x in range(32, 64)): fill(p, 32, 0, 64, 32, 0)
    fill(p, 0, 16, 64, 32, 255); fill(p, 16, 48, 48, 64, 255)
    return bytes(p)
def fit(w, h, src, tw, th):
    p = bytearray(64*64*4)
    for y in range(th):
        for x in range(tw):
            a = ((y*h//th)*w + x*w//tw)*4; b = (y*64+x)*4
            p[b:b+4] = src[a:a+4]
    return bytes(p)
served, skins, capes = {}, {}, {}
def add(name, w, h, px, kind):
    served['/texture/' + name] = (200, png(w, h, px))
    if kind == 's': skins[name] = skin(h, px)
    else: capes[name] = fit(w, h, px, *((w, h) if w <= 64 and h <= 32 else (64, 32)))
for n in ('wide', 'slim', 'own', 'acc', 'npc', 'head', 'byname', 'byid', 'late'): add(n, 64, 64, noise(64, 64), 's')
add('old', 64, 32, noise(64, 32), 's'); add('oldhat', 64, 32, noise(64, 32, 200), 's')
add('cape', 64, 32, noise(64, 32), 'c'); add('cape22', 22, 17, noise(22, 17), 'c'); add('capehd', 128, 64, noise(128, 64), 'c')
add('acape', 64, 32, noise(64, 32), 'c')
served['/texture/gone'] = (404, b'no'); served['/texture/junk'] = (200, b'not a picture at all, but long enough to look')
served['/texture/large'] = (200, png(128, 128, noise(128, 128))); served['/texture/cut'] = (200, served['/texture/wide'][1][:300])
served['/texture/unsigned_x'] = served['/texture/forged'] = served['/texture/evilmate'] = served['/texture/wide']
patch = noise(32, 32)
open(os.path.join(out, 'patch.png'), 'wb').write(png(32, 32, patch))
skins['patch'] = fit(32, 32, patch, 64, 64)

# ---- profiles
def value(**k):
    t = {}
    for kind, v in k.items():
        if isinstance(v, tuple): t[kind] = {'url': v[0], 'metadata': {'model': v[1]}}
        else: t[kind] = {'url': v}
    return base64.b64encode(json.dumps({'timestamp': 1, 'profileName': 'a "b" {', 'textures': t}, indent=1).encode()).decode()
def var(n):
    b = b''
    while True:
        b += bytes([n & 127 | (128 if n > 127 else 0)]); n >>= 7
        if not n: return b
def S(s): s = s.encode(); return var(len(s)) + s
def prop(v, sig=None, name='textures'): return S(name) + S(v) + (b'\1' + S(sig) if sig else b'\0')
def J(s): b = s.encode(); return struct.pack('>H', len(b)) + b
class Ints(list): pass
def tag(v):
    if isinstance(v, str): return 8, J(v)
    if isinstance(v, Ints): return 11, struct.pack('>i', len(v)) + b''.join(struct.pack('>i', x) for x in v)
    if isinstance(v, list): return 9, bytes([tag(v[0])[0] if v else 0]) + struct.pack('>i', len(v)) + b''.join(tag(x)[1] for x in v)
    return 10, b''.join(bytes([tag(x)[0]]) + J(k) + tag(x)[1] for k, x in v.items()) + b'\0'

cases = []
PLAYER, OWN, HEAD, WIRE, KEPT = range(5)
def default(u):
    n = u.int; hi = n >> 64; lo = n & (1 << 64) - 1; x = hi ^ lo; h = (x >> 32 ^ x) & 0xffffffff
    return (h - (1 << 32) if h >> 31 else h) % 18
def offline(name):
    b = bytearray(hashlib.md5(('OfflinePlayer:' + name).encode()).digest()); b[6] = b[6] & 15 | 48; b[8] = b[8] & 63 | 128
    return uuid.UUID(bytes=bytes(b))
def case(name, how, data, u=None, kind=0, sk=None, slim=None, cape=None, d=None):
    u = u or uuid.UUID(int=rnd.getrandbits(128))
    d = default(u) if d is None else d
    slim = d < 9 if slim is None else slim
    cases.append(struct.pack('<40sIIII16sIIII', name.encode(), how, kind, len(data), d, struct.pack('<QQ', u.int >> 64, u.int & (1 << 64) - 1),
        int(slim), sk is not None, cape is not None, 0) + (skins[sk] if sk else bytes(16384)) + (capes[cape] if cape else bytes(16384)) + data + bytes(-len(data) % 16))
want = set()                                        # every address that may be asked for, and must be
def ask(*n): want.update('/texture/' + x for x in n)
def signed(**k): v = value(**k); return prop(v, sign(v))
W = lambda n: HOST + n

case('wide', PLAYER, signed(SKIN=W('wide')), sk='wide', slim=False); ask('wide')
case('slim and cape', PLAYER, prop('x', None, 'other') + signed(SKIN=(W('slim'), 'slim'), CAPE=W('cape')), sk='slim', slim=True, cape='cape'); ask('slim', 'cape')
case('another model', PLAYER, signed(SKIN=(W('wide'), 'Slim')), sk='wide', slim=False)
case('http and a query', PLAYER, signed(SKIN='http://textures.minecraft.net/texture/npc.png?x=1'), sk='npc', slim=False); want.add('/texture/npc.png?x=1')
served['/texture/npc.png?x=1'] = served['/texture/npc']
case('64 x 32', PLAYER, signed(SKIN=W('old')), sk='old', slim=False); ask('old')
case('64 x 32, opaque hat', PLAYER, signed(SKIN=W('oldhat')), sk='oldhat', slim=False); ask('oldhat')
case('cape alone, 22 x 17', PLAYER, signed(CAPE=W('cape22')), cape='cape22'); ask('cape22')
case('cape 128 x 64', PLAYER, signed(SKIN=W('wide'), CAPE=W('capehd')), sk='wide', slim=False, cape='capehd'); ask('capehd')
case('elytra must be there too', PLAYER, signed(SKIN=W('wide'), ELYTRA=W('gone'))); ask('gone')
case('no properties', PLAYER, b'')
case('unsigned', PLAYER, prop(value(SKIN=W('unsigned_x'))))
v = value(SKIN=W('forged'))
case('signed by another', PLAYER, prop(v, sign(v, key + '2')))
case('signature of another value', PLAYER, prop(v, sign(v + ' ')))
case('signature is junk', PLAYER, prop(v, '!!!'))
for n, u in (('another host', 'https://evil.example/texture/a'), ('host with a tail', 'https://textures.minecraft.net.evil.example/texture/a'),
             ('user in the address', 'https://textures.minecraft.net@evil.example/texture/a'), ('another path', 'https://textures.minecraft.net/other/a'),
             ('another scheme', 'file:///texture/a'), ('capitals', 'HTTPS://textures.minecraft.net/texture/a')):
    case(n, PLAYER, signed(SKIN=u))
case('evil cape voids the skin', PLAYER, signed(SKIN=W('evilmate'), CAPE='https://evil.example/texture/cape1'))
case('evil unknown kind', PLAYER, signed(SKIN=W('evilmate'), HAT='https://evil.example/texture/hat'))
case('404', PLAYER, signed(SKIN=W('gone')))
case('not a picture', PLAYER, signed(SKIN=W('junk'))); ask('junk')
case('128 x 128 skin', PLAYER, signed(SKIN=W('large'))); ask('large')
case('picture cut off', PLAYER, signed(SKIN=W('cut'))); ask('cut')
case('properties cut off', PLAYER, signed(SKIN=W('evilmate'))[:-40])
case('value is no base64', PLAYER, prop('***', sign('***')))
j = base64.b64encode(b'{"textures":{').decode()
case('value is no JSON', PLAYER, prop(j, sign(j)))
case('kept after the list', KEPT, signed(SKIN=W('npc')), sk='npc', slim=False)  # the same picture as above, by its name
case('own, unsigned; cape of the account', OWN, prop(value(SKIN=W('own'))), sk='own', slim=False, cape='acape'); ask('own', 'acape')
case('own, nothing sent', OWN, b'', sk='acc', slim=True, cape='acape'); ask('acc')
ident = uuid.UUID(int=0x123456789abcdef00fedcba987654321)
ints = Ints(struct.unpack('>4i', ident.bytes))
def nbt(name, v, **k):
    t, b = tag(v)
    if t == 8: b = b[2:]
    case(name, HEAD, b, kind=t, **k)
P = lambda val, **k: [{'name': 'textures', 'value': val, **k}]
nbt('head with a picture, unsigned', {'id': ints, 'name': 'Somebody', 'properties': P(value(SKIN=(W('head'), 'slim'), CAPE=W('evilmate')))}, u=ident, sk='head', slim=True); ask('head')
nbt('head, id as text', {'id': str(ident), 'properties': P(value(SKIN=W('head')))}, u=ident, sk='head', slim=False)
nbt('head, first textures counts', {'id': ints, 'properties': [{'name': 'x', 'value': 'y'}] + P(value(SKIN=W('head'))) + P(value(SKIN=W('evilmate')))}, u=ident, sk='head', slim=False)
nbt('head, evil picture', {'id': ints, 'properties': P(value(SKIN='https://evil.example/a'))}, u=ident)
nbt('head by name', 'ByName', u=offline('ByName'), sk='byname', slim=True); ask('byname')
nbt('head by name in a compound', {'name': 'ByName'}, u=offline('ByName'), sk='byname', slim=True)
nbt('head by id', {'id': ints}, u=ident, sk='byid', slim=False); ask('byid')
nbt('head, name and id are not looked up', {'id': ints, 'name': 'ByName'}, u=ident)
nbt('head, name not found', 'Nobody_1', u=offline('Nobody_1'))
nbt('head, name with a space', 'a b', u=offline('a b'))
nbt('head, name of 17', 'a'*17, u=offline('a'*17))
nbt('head, odd name', 'A/..%?#', u=offline('A/..%?#'))
nbt('head, empty profile', {}, d=default(uuid.UUID(int=0)))
nbt('head, texture of the game', {'id': ints, 'texture': 'entity/x', 'model': 'slim'}, u=ident, sk='patch', slim=True)
nbt('head, ":path"', {'id': ints, 'texture': ':entity/x', 'properties': P(value(SKIN=W('evilmate')))}, u=ident, sk='patch', slim=False)
nbt('head, texture leaves the folder', {'id': ints, 'name': 'q', 'texture': 'a/../../x'}, u=ident)
nbt('head, texture with an empty piece', {'id': ints, 'name': 'q', 'texture': 'a//x'}, u=ident)
nbt('head, texture in capitals', {'id': ints, 'name': 'q', 'texture': 'Entity/x'}, u=ident)
nbt('head, two colons', {'id': ints, 'name': 'q', 'texture': ':a:x'}, u=ident)
nbt('head, texture not there', {'id': ints, 'name': 'q', 'texture': 'other:entity/x'}, u=ident)
nbt('head, model wide', {'id': ints, 'model': 'wide', 'properties': P(value(SKIN=(W('head'), 'slim')))}, u=ident, sk='head', slim=False)
nbt('head, no such model', {'id': ints, 'model': 'thin', 'properties': P(value(SKIN=(W('head'), 'slim')))}, u=ident, sk='head', slim=True)
def wire(full, name, u, props=(), texture=None, model=None):
    b = b'\1' + u.bytes + S(name) if full else b'\0' + (b'\1' + S(name) if name else b'\0') + (b'\1' + u.bytes if u else b'\0')
    b += var(len(props)) + b''.join(props) + (b'\1' + S(texture) if texture else b'\0') + b'\0\0'
    return b + (b'\0' if model is None else bytes([1, model]))
v = value(SKIN=(W('head'), 'slim'))
case('wire, whole profile', WIRE, wire(True, 'Somebody', ident, [prop('y', None, 'x'), prop(v, 'sig')]), u=ident, sk='head', slim=True)
case('wire, by name', WIRE, wire(False, 'ByName', None), u=offline('ByName'), sk='byname', slim=True)
case('wire, by id', WIRE, wire(False, None, ident), u=ident, sk='byid', slim=False)
case('wire, nothing', WIRE, wire(False, None, None), d=default(uuid.UUID(int=0)))
case('wire, texture and wide', WIRE, wire(True, 'q', ident, [], 'minecraft:entity/x', 0), u=ident, sk='patch', slim=False)
case('wire, slim', WIRE, wire(True, 'q', ident, [prop(value(SKIN=W('head')))], None, 1), u=ident, sk='head', slim=True)
case('wire, cut off', WIRE, wire(True, 'Somebody', ident, [prop(v)])[:30], u=ident)
case('wire, 17 properties', WIRE, wire(True, 'Somebody', ident, [prop('y', None, 'x')]*17), u=ident)
case('late', PLAYER, signed(SKIN=W('late')), sk='late', slim=False)  # 503 first; must be the last case
want.add('/texture/late')
fails = {'/texture/late': 1}                        # 'gone' is asked for as a skin and as elytra

ids = {'byname': '00000000000000010000000000000002'}
want |= {'/minecraft/client', '/keys', '/name/byname', '/name/nobody_1', '/name/a%2F%2E%2E%25%3F%23', '/session/%s?unsigned=false' % ids['byname'], '/session/%s?unsigned=false' % ident.hex}
def page(o): return 200, json.dumps(o).encode()
served['/minecraft/client'] = page({'discovery': {
    'authentication': {'endpoints': {'getPublicKeys': {'uri': 'https://keys.example/keys'}}},
    'profiles': {'endpoints': {'getByName': {'uri': 'https://names.example/name/{name}'}}},
    'session': {'endpoints': {'getProfileById': {'uri': 'https://ids.example/session/{profileId}'}}}}})
served['/keys'] = page({'playerCertificateKeys': [], 'profilePropertyKeys': [{'publicKey': public(key)}]})
served['/name/byname'] = page({'id': ids['byname'], 'name': 'ByName'})
served['/session/%s?unsigned=false' % ids['byname']] = page({'id': ids['byname'], 'name': 'ByName', 'properties': [{'name': 'x', 'value': 'y'}] + P(value(SKIN=(W('byname'), 'slim')), signature='x')})
served['/session/%s?unsigned=false' % ident.hex] = page({'id': ident.hex, 'name': 'Other', 'properties': P(value(SKIN=W('byid')))})
account = json.dumps({'id': 'x', 'name': 'Me', 'skins': [
    {'id': '1', 'state': 'INACTIVE', 'url': W('evilmate'), 'variant': 'CLASSIC'}, {'id': '2', 'state': 'ACTIVE', 'url': 'http://textures.minecraft.net/texture/acc', 'variant': 'SLIM'}],
    'capes': [{'id': '3', 'state': 'ACTIVE', 'url': W('acape'), 'alias': 'x'}]}).encode()
open(os.path.join(out, 'account.json'), 'wb').write(account)
open(os.path.join(out, 'keys.json'), 'wb').write(served['/keys'][1])
open(os.path.join(out, 'cases.bin'), 'wb').write(struct.pack('<IIII', len(cases), 0, 0, 0) + b''.join(cases))
q = lambda t: ''.join('\\%03o' % c for c in t.encode())
with open(os.path.join(out, 'vectors.inc'), 'w') as f:
    for u in ('http://textures.minecraft.net/texture/abc.png?x=1', W('abc'), W('a.b.c#d'), 'https://h/a\\b.c'):
        n = {W('a.b.c#d'): 'a.b', 'https://h/a\\b.c': 'b'}.get(u, 'abc')
        f.write('.asciz "%s"\n.space %d\n.byte %s\n' % (q(u), 79 - len(u), ','.join(map(str, hashlib.sha1(n.encode('utf-16-le')).digest()))))

log, bad, lock = {}, [], threading.Lock()
class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def do_GET(self):
        p = self.path
        if p == '/mock/check':
            twice = [k for k, n in log.items() if n != 1 + (k in ('/texture/late', '/texture/gone'))]
            t = json.dumps({'not expected': sorted(set(log) - want), 'missing': sorted(want - set(log)), 'more than once': twice, 'bad': bad})
            code, body = 200, (b'ok' if not (set(log) ^ want or twice or bad) else t.encode())
        elif p == '/mock/quit':
            code, body = 200, b'bye'; threading.Timer(.1, lambda: os._exit(0)).start()
        else:
            with lock:
                log[p] = log.get(p, 0) + 1
                for h in self.headers:
                    if h.lower() not in ('host', 'user-agent', 'accept', 'accept-language', 'accept-encoding', 'connection', 'cache-control', 'pragma', 'priority'): bad.append(h)
                f = fails.get(p, 0); fails[p] = f - 1
            code, body = (503, b'later') if f > 0 else served.get(p, (404, b'nothing here'))
        self.send_response(code); self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)
class Server(http.server.ThreadingHTTPServer): daemon_threads = True; request_queue_size = 64
s = Server(('127.0.0.1', 0), Handler)
threading.Timer(120, lambda: os._exit(1)).start()
open(os.path.join(out, 'port.tmp'), 'w').write(str(s.server_port)); os.rename(os.path.join(out, 'port.tmp'), os.path.join(out, 'port'))
s.serve_forever()
