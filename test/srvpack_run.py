#!/usr/bin/env python3
"""Runs t_srvpack.s against a web server on this Mac and packs made here, and compares with a second version of Horizon's
rules (server_packs.rs) written below. Usage: python3 -I test/srvpack_run.py [rounds]. Nothing leaves this Mac."""
import hashlib, http.server, io, json, os, random, shutil, socket, subprocess, sys, threading, time, uuid, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'build', 't_srvpack')
RUN = os.environ.get('SRV_RUN') or os.path.join(OUT, 'run')
LOADED, DECLINED, FAILED, ACCEPTED, DOWNLOADED, BAD_URL, FAILED_RELOAD, DISCARDED = range(8)
failures = checks = 0


def check(name, got, want):
    global failures, checks
    checks += 1
    if got != want:
        failures += 1
        if failures < 30: print('FAIL %s\n  got  %r\n  want %r' % (name, got, want))


def pack(text, meta=True, fail=False, extra=b''):
    b = io.BytesIO()
    with zipfile.ZipFile(b, 'w') as z:
        if meta: z.writestr('pack.mcmeta', json.dumps({'pack': {'description': text, 'min_format': 104, 'max_format': 104}}))
        z.writestr('assets/minecraft/%s.txt' % text, text)
        z.writestr('assets/minecraft/all.txt', text)
        if fail: z.writestr('assets/fail/fail.txt', 'x')
        if extra: z.writestr('assets/extra.bin', extra)
    return b.getvalue()


def sha(b): return hashlib.sha1(b).hexdigest()


class Web(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    files, seen, lock = {}, [], threading.Lock()

    def log_message(self, *a): pass

    def do_GET(self):
        with self.lock: self.seen.append((self.path, dict(self.headers)))
        kind, _, name = self.path[1:].partition('/')
        body = self.files.get(name, b'')
        self.close_connection = True
        if kind == 'silent':
            time.sleep(3); return
        if kind == 'hop':                       # hop/N/name
            n, _, name = name.partition('/')
            return self.redirect('/hop/%d/%s' % (int(n) - 1, name) if int(n) > 1 else '/ok/' + name)
        if kind == 'away': return self.redirect('file:///etc/hosts')
        if kind == 'missing': self.send_response(404); self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body); return
        self.send_response(200)
        self.send_header('Connection', 'close')
        if kind == 'open': pass                 # no length
        elif kind == 'liar': self.send_header('Content-Length', str(len(body) + 1000))
        else: self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try:
            if kind == 'slow':
                for i in range(0, len(body), 200):
                    self.wfile.write(body[i:i + 200]); self.wfile.flush(); time.sleep(0.05)
            else: self.wfile.write(body)
        except OSError: pass

    def redirect(self, to):
        self.send_response(302); self.send_header('Location', to); self.send_header('Content-Length', '0'); self.end_headers()


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 64
    def handle_error(self, *a): pass


class Home:
    def __init__(self, name):
        self.path = os.path.join(OUT, name)
        shutil.rmtree(self.path, ignore_errors=True)
        os.makedirs(os.path.join(self.path, 'resourcepacks'))
        self.down = os.path.join(self.path, 'downloads')

    def run(self, lines):
        r = subprocess.run([RUN], input='\n'.join('\t'.join(map(str, x)) if isinstance(x, tuple) else x for x in lines) + '\n',
                           capture_output=True, text=True, errors='replace', timeout=120, env={**os.environ, 'RP_HOME': self.path})
        self.err = r.stderr
        if r.returncode:
            print(r.stdout[-2000:], r.stderr[-2000:]); raise SystemExit('the test program ended with %d' % r.returncode)
        out = []
        for line in r.stdout.splitlines():
            if ' =' in line: out.append(tuple(line.split(' =', 1)))
        return out

    def files(self):
        return sorted(os.path.relpath(os.path.join(d, f), self.down) for d, _, fs in os.walk(self.down) for f in fs)


def ident(c): return str(uuid.UUID(bytes=c.encode() * 16))
def hexid(c): return uuid.UUID(bytes=c.encode() * 16).hex
def replies(text): return [(x[0], int(x[1])) for x in text.split()[1:]]
def each(l): return {i: [a for j, a in l if j == i] for i, _ in l}         # the order between packs hangs on the wait after a pop
def shown(text):
    """-> reloads, the server's packs lowest first"""
    p = text.split(); return int(p[0]), [x.rsplit(':', 1)[0] for x in reversed(p[2:]) if x.startswith('server/')]


def cases(base):
    P, W = Web.files, lambda kind, name: base + kind + '/' + name
    for n in 'one two three'.split(): P[n] = pack(n)
    P['nometa'], P['broken'], P['fail'] = pack('nometa', meta=False), pack('broken')[:-30], pack('fail', fail=True)
    P['big'] = pack('big', extra=random.Random(1).randbytes(5000))
    ok = lambda c, n: 'server/%s/%s' % (hexid(c), sha(P[n]))

    h = Home('basic')
    a = h.run([('connect', 0, 'Alex'), ('push', 'a', W('ok', 'one'), sha(P['one']).upper(), 'Hello there'), 'ask', 'settle', 'replies', ('push', 'b', W('ok', 'two'), '-', 'Another'),
               'ask', 'progress', ('answer', 1), 'ask', 'settle', 'replies', 'show', ('read', 'assets/minecraft/all.txt'), ('read', 'assets/minecraft/one.txt'), 'progress',
               ('push', 'c', W('ok', 'three'), sha(P['three'])), 'ask', 'settle', 'replies', 'show', ('pop', 'c'), 'settle', 'replies', 'show',
               'leave', 'settle', 'replies', 'show', ('read', 'assets/minecraft/all.txt')])
    check('basic', a, [('ask', '0 1 11 Hello there'), ('replies', '0'), ('ask', '0 2 7 Another'), ('progress', '-'), ('answer', '0'), ('ask', '-'),
                       ('replies', '1 a3 b3 a4 b4 a0 b0'), ('show', '1 2 %s:55 %s:55 vanilla:25' % (ok('b', 'two'), ok('a', 'one'))), ('read', 'two'), ('read', 'one'),
                       ('progress', '2/2 0 2 %d/%d' % (len(P['two']), len(P['two']))), ('ask', '-'), ('replies', '1 c3 c4 a0 b0 c0'),
                       ('show', '2 3 %s:55 %s:55 %s:55 vanilla:25' % (ok('c', 'three'), ok('b', 'two'), ok('a', 'one'))), ('replies', '1 a0 b0'),
                       ('show', '3 2 %s:55 %s:55 vanilla:25' % (ok('b', 'two'), ok('a', 'one'))), ('replies', '0'), ('show', '4 0 vanilla:25'), ('read', '-')])
    check('files', h.files(), sorted('%s/%s' % (ident(c), sha(P[n])) for c, n in (('a', 'one'), ('b', 'two'), ('c', 'three'))))
    head = {k.lower(): v for k, v in Web.seen[0][1].items()}
    check('headers', {k: head.get(k) for k in ('x-minecraft-username', 'x-minecraft-uuid', 'x-minecraft-version', 'x-minecraft-version-id', 'x-minecraft-pack-format', 'user-agent', 'accept-encoding', 'cookie')},
          {'x-minecraft-username': 'Alex', 'x-minecraft-uuid': '11' * 16, 'x-minecraft-version': '26.4.1', 'x-minecraft-version-id': '26.4.1',
           'x-minecraft-pack-format': '104.0', 'user-agent': 'Minecraft Java/26.4.1', 'accept-encoding': 'identity', 'cookie': None})

    # The file is there: no request. A damaged one is fetched again
    n = len(Web.seen)
    again = [('connect', 1), ('push', 'a', W('ok', 'one'), sha(P['one'])), 'settle', 'replies', ('read', 'assets/minecraft/all.txt')]
    want = [('replies', '1 a3 a4 a0'), ('read', 'one')]
    check('from the folder', h.run(again), want); check('no request', len(Web.seen), n)
    f = os.path.join(h.down, ident('a'), sha(P['one']))
    with open(f, 'r+b') as x: x.write(b'XX')
    check('a damaged file', h.run(again), want); check('one request', len(Web.seen), n + 1)
    os.unlink(f); os.symlink('/etc/hosts', f)
    check('a link', h.run(again), want); check('a link is replaced', os.path.islink(f), False)

    def one(name, url, want, sum='-', first=(), said=None, left=[]):
        h = Home('one')
        a = h.run([*first, ('connect', 1), ('push', 'a', url, sum), 'settle', 'replies', 'show'])
        good = want[-1] == LOADED
        check(name, (replies(a[0][1]), bool(shown(a[1][1])[1])), ([('a', x) for x in want], good))
        if not good: check(name + ': nothing stays', h.files(), left)
        if said: check(name + ': log', said in h.err, True)
    one('another hash', W('ok', 'one'), [3, 2], sha(b'x'), said='another hash')
    one('no such file', W('missing', 'one'), [3, 2])
    one('no server', 'http://127.0.0.1:9/x', [3, 2])
    one('no length', W('open', 'one'), [3, 4, 0], sha(P['one']))
    one('no length, no hash', W('open', 'one'), [3, 4, 0])
    one('cut off', W('liar', 'one'), [3, 2])
    one('five hops', W('hop', '5/one'), [3, 4, 0])
    one('six hops', W('hop', '6/one'), [3, 2])
    one('to a file', W('away', 'one'), [3, 2])
    one('too long, said', W('ok', 'big'), [3, 2], first=[('max', 3000)])
    one('too long, not said', W('open', 'big'), [3, 2], first=[('max', 3000)])
    one('just fits', W('ok', 'big'), [3, 4, 0], first=[('max', len(P['big']))])
    one('silence', W('silent', 'one'), [3, 2], first=[('quiet', 300)])
    one('a file address', 'file:///etc/hosts', [5])
    one('no address', 'nothing', [5])
    one('an address with spaces', 'http://127.0.0.1:9/a b%zz', [3, 2])
    name = lambda n: ['%s/%s' % (ident('a'), sha(P[n]))]
    one('no metadata', W('ok', 'nometa'), [3, 4, 6], left=name('nometa'))
    one('a broken archive', W('ok', 'broken'), [3, 4, 6], left=name('broken'))
    one('models fail', W('ok', 'fail'), [3, 4, 6], left=name('fail'))

    # Leaving stops a slow download at once, and what comes next is not touched by it
    h = Home('cancel'); t = time.time(); P['long'] = pack('long', extra=bytes(40000))
    a = h.run([('connect', 1), ('push', 'a', W('slow', 'long'), '-'), ('wait', 300), 'progress', 'leave', ('connect', 0), ('push', 'b', W('ok', 'one'), '-'), ('answer', 1), 'settle', 'replies', 'show'])
    check('cancel', (a[0][1][:6], replies(a[2][1]), shown(a[3][1])[1]), ('1/1 0 ', [('b', 3), ('b', 4), ('b', 0)], [ok('b', 'one')]))
    check('cancel is quick', time.time() - t < 4, True); check('cancel leaves nothing', h.files(), ['%s/%s' % (ident('b'), sha(P['one']))])

    # A name that could change the request
    n = len(Web.seen); h = Home('name'); h.run([('connect', 1, 'a\rX: y'), ('push', 'a', W('ok', 'one'), '-'), 'settle'])
    check('a bad name', [k for k in Web.seen[n][1] if k.lower() in ('x', 'x-minecraft-username')], [])

    # Above the player's own; the world's own pack without a question, and nothing is reported
    h = Home('own')
    for n in ('one', 'two'):
        with open(os.path.join(h.path, 'resourcepacks', n + '.zip'), 'wb') as f: f.write(P[n])
    os.makedirs(os.path.join(h.path, 'w', 'resourcepacks'))
    with open(os.path.join(h.path, 'w', 'resourcepacks', 'resources.zip'), 'wb') as f: f.write(P['three'])
    all_ = ('read', 'assets/minecraft/all.txt')
    a = h.run([('select', 0), 'settle', all_, ('connect', 1), ('push', 'a', W('ok', 'two'), '-'), 'settle', all_, 'show', ('push', 'b', W('ok', 'fail'), '-'), 'settle', 'replies', all_, 'leave', 'settle', all_,
               ('world', '-', os.path.join(h.path, 'w')), 'settle', all_, 'replies', 'leave', 'settle', all_, 'show'])
    check('with own packs', [x for x in a if x[0] != 'show'], [('read', 'one'), ('read', 'two'), ('replies', '1 a3 a4 a0 b3 b4 b6 a0'), ('read', 'two'), ('read', 'one'), ('read', 'three'), ('replies', '0'), ('read', 'one')])
    check('order', [x.split(':')[0] for x in a[2][1].split()[2:]], [ok('a', 'two'), 'file/one.zip', 'vanilla'])

    # Only 20 files stay
    h = Home('clean'); now = time.time()
    for i in range(30):
        d = os.path.join(h.down, str(uuid.UUID(int=i // 3))); os.makedirs(d, exist_ok=True)
        f = os.path.join(d, sha(b'%d' % i))
        with open(f, 'wb') as x: x.write(b'x')
        os.utime(f, (now - 1000 + i, now - 1000 + i))
    keepme = os.path.join(h.down, 'mine', 'something'); os.makedirs(os.path.dirname(keepme)); open(keepme, 'w').close()
    h.run([('connect', 1), ('push', 'a', W('ok', 'one'), '-'), 'settle'])
    left = {f for f in h.files() if not f.startswith(ident('a')) and f != 'mine/something'}
    # ten folders of three: the newest and the second of each
    check('cleaning', left, {'%s/%s' % (uuid.UUID(int=i // 3), sha(b'%d' % i)) for i in range(30) if i % 3})
    check('cleaning leaves others', os.path.exists(keepme), True)


class Model:
    """server_packs.rs, settled after each step: downloads and reloads end before anything else happens"""
    def __init__(self, files): self.files, self.packs, self.out, self.policy, self.ask, self.req, self.on, self.reporting = files, [], [], 0, [], 0, [], False
    def report(self, i, a):
        if self.reporting: self.out.append((i, a))
    def raw(self, i, name):
        if self.policy == 2: return self.report(i, DECLINED)
        for p in self.packs:
            if p['id'] == i: p['rem'] = p['rem'] or 'server'
        self.packs.append(dict(id=i, name=name, rem=None, dl=0, act=0, acc=False))
        if self.policy == 1: self.packs[-1]['acc'] = True; self.report(i, ACCEPTED)
    def push(self, i, name, need):
        if name == 'badurl': return self.report(i, BAD_URL)
        if self.policy and (not need or self.policy != 2): return self.raw(i, name)
        self.ask.append((i, name)); self.req = need
    def answer(self, yes):
        if not self.ask: return 0
        ask, self.ask = self.ask, []
        if yes:
            self.policy = 1
            for p in self.packs:
                if not p['acc'] and not p['rem']: p['acc'] = True; self.report(p['id'], ACCEPTED)
        else:
            self.policy = 2
            for p in self.packs:
                if not p['acc']: p['rem'] = p['rem'] or 'declined'
            if self.req: return 1
        for i, n in ask: self.raw(i, n)
        return 0
    def pop(self, i):
        for p in self.packs:
            if (i is None or p['id'] == i) and not p['rem']:
                p['rem'] = 'server'
                if i: break
    def connect(self, policy):
        self.ask, self.reporting, self.out, self.policy = [], True, [], policy
        if policy == 1:
            for p in self.packs:
                if not p['acc'] and not p['rem']: p['acc'] = True; self.report(p['id'], ACCEPTED)
        if policy == 2:
            for p in self.packs:
                if not p['acc']: p['rem'] = p['rem'] or 'declined'
    def leave(self): self.pop(None); self.ask, self.reporting, self.out, self.policy = [], False, [], 0
    def wanted(self, p): return p['acc'] and p['dl'] == 2 and not p['rem']
    def sweep(self):
        why = dict(download=FAILED, reload=FAILED_RELOAD, declined=DECLINED, discarded=DISCARDED)
        for p in self.packs:
            if not p['act'] and p['rem'] in why: self.report(p['id'], why[p['rem']])
        self.packs = [p for p in self.packs if p['act'] or not p['rem']]
    def settle(self):
        new = [p for p in self.packs if p['acc'] and not p['rem'] and p['dl'] == 0]
        for p in new: p['dl'] = 1
        self.sweep()
        if new:
            bad = [p for p in new if p['name'] in ('missing', 'wrong')]
            for p in new: p['dl'] = p['dl'] if p in bad else 2
            for p in bad: p['rem'] = 'download'
            if bad:
                for p in self.packs:
                    if p['act'] != 2: p['rem'] = p['rem'] or 'discarded'
            for p in new:
                if p['dl'] == 2 and not p['rem']: self.report(p['id'], DOWNLOADED)
        loaded, wanted = [p for p in self.packs if p['act'] == 2], [p for p in self.packs if self.wanted(p)]
        if [(p['id'], p['name']) for p in loaded] == [(p['id'], p['name']) for p in wanted]:
            changed = any(p['act'] != 2 for p in wanted)
            for p in self.packs: p['act'] = 2 if p in wanted else 0
            if changed:
                for p in wanted: self.report(p['id'], LOADED)
        elif any(p['name'] in ('nometa', 'fail', 'broken') for p in wanted):
            for p in self.packs:
                if self.wanted(p) != (p['act'] == 2): p['act'] = 0; p['rem'] = p['rem'] or 'reload'
                elif p['act'] == 0: p['rem'] = p['rem'] or 'discarded'
            self.sweep()                        # with the next tick, before the packs from before are back
            for p in self.packs:
                if p['act'] == 2 and not p['rem']: self.report(p['id'], LOADED)
        else:
            for p in self.packs: p['act'] = 2 if p in wanted else 0
            for p in wanted: self.report(p['id'], LOADED)
        self.sweep()
        self.on = ['server/%s/%s' % (hexid(p['id']), sha(self.files[p['name']])) for p in self.packs if p['act'] == 2]


def rounds(base, count):
    names = ['one', 'two', 'three', 'one', 'two', 'three', 'nometa', 'broken', 'fail', 'missing', 'wrong', 'badurl']
    def session(seed):
        r = random.Random(seed); m = Model(Web.files); lines, want, log = [('connect', 0)], [], []
        m.connect(0)
        for _ in range(12):
            for _ in range(r.choice([1, 1, 2, 3, 5])):
                k, i = r.random(), r.choice('abcd')
                if k < .55:
                    n = r.choice(names if r.random() < .5 else names[:3]); need = r.random() < .3
                    url = 'ftp://x/y' if n == 'badurl' else base + ('missing/' if n == 'missing' else 'ok/') + ('one' if n in ('missing', 'wrong') else n)
                    lines.append(('need' if need else 'push', i, url, sha(b'no') if n == 'wrong' else '-' if n in ('missing', 'badurl') or r.random() < .3 else sha(Web.files[n]))); m.push(i, n, int(need))
                elif k < .7: lines.append(('pop', i)); m.pop(i)
                elif k < .74: lines.append('popall'); m.pop(None)
                elif k < .96: y = int(r.random() < .85); lines.append(('answer', y)); want.append(('answer', str(m.answer(y))))
                elif k < .98: lines.append('leave'); m.leave(); p = r.choice([0, 1]); lines.append(('connect', p)); m.connect(p)
                else: p = r.choice([0, 1, 1, 2]); lines.append(('connect', p)); m.connect(p)
            lines += ['settle', 'replies', 'show']; m.settle(); want += [('replies', each(m.out)), ('show', m.on)]; m.out = []
        got = [(k, each(replies(v)) if k == 'replies' else shown(v)[1] if k == 'show' else v) for k, v in Home('r%d' % (seed % 8)).run(lines)]
        if got != want:
            at = next((i for i, (a, b) in enumerate(zip(got, want)) if a != b), -1)
            return seed, got[at], want[at], lines[:80] if os.environ.get('LINES') else ''
    from concurrent.futures import ThreadPoolExecutor
    lanes = [list(range(k, count, 8)) for k in range(8)]    # each lane has its own folder
    with ThreadPoolExecutor(8) as e:
        for bad in e.map(lambda lane: [session(s) for s in lane], lanes):
            for b in bad: check('sequence', b, None)


if __name__ == '__main__':
    if not os.environ.get('SRV_RUN'):
        subprocess.run(['tools/t.sh', 'srvpack', 'respack', 'assets', 'font', 'options', 'json'], cwd=ROOT, check=True)
    os.makedirs(OUT, exist_ok=True)
    web = Server(('127.0.0.1', 0), Web); threading.Thread(target=web.serve_forever, daemon=True).start()
    base = 'http://127.0.0.1:%d/' % web.server_address[1]
    t = time.time(); cases(base)
    rounds(base, int(sys.argv[1]) if len(sys.argv) > 1 else 40)
    print('srvpack_run: %d checks, %d failures, %.1f s' % (checks, failures, time.time() - t))
    sys.exit(failures != 0)
