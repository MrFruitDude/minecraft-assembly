"""test/dpsel.sh: random and chosen sequences of clicks against a model of Horizon's SelectionModel, screen_packs, install and
for_recreate, and pack.mcmeta against its version rules (packs.rs validate_pack_range).
usage: dpsel.py PROGRAM FOLDER"""
import json, os, random, shutil, struct, subprocess, sys, time, zipfile, zlib
PROG, ROOT = sys.argv[1], sys.argv[2]
FORMAT, LAST_OLD = (129, 0), 81                     # horizon-core version.rs DATA_PACK_FORMAT, packs.rs last_pre_minor
EXPS = ['minecart_improvements', 'redstone_experiments', 'trade_rebalance']
bad = []


def check(name, ok, seen=''):
    if not ok: bad.append(name); print('FAIL  %s   %s' % (name, seen))


# ---- which version a pack is for: 0 fits, 1 old, 2 new, 3 unknown
class Bad(Exception): pass
def whole(v):
    if isinstance(v, bool) or not isinstance(v, int): raise Bad
    return v
def fmt(v, minor):
    if isinstance(v, list):
        if not 1 <= len(v) <= 256: raise Bad
        v = [whole(x) for x in v]
        if min(v) < 0: raise Bad
        return (v[0], v[1] if len(v) > 1 else minor)
    if whole(v) < 0: raise Bad
    return (v, minor)
def span(v):
    if isinstance(v, list):
        if len(v) != 2: raise Bad
        a, b = map(whole, v)
    elif isinstance(v, dict): a, b = whole(v.get('min_inclusive')), whole(v.get('max_inclusive'))
    else: a = b = whole(v)
    if a > b: raise Bad
    return a, b
def main_ok(m, a, b):
    if not a <= m <= b or m < 15: raise Bad
def compat(p):
    try:
        g = lambda k, f: None if k not in p else f(p[k])
        lo, hi = g('min_format', lambda v: fmt(v, 0)), g('max_format', lambda v: fmt(v, 2**31 - 1))
        m, old = g('pack_format', whole), g('supported_formats', span)
        if (lo is None) != (hi is None): raise Bad
        if lo is not None:
            if lo > hi: raise Bad
            if lo[0] > LAST_OLD:
                if old: raise Bad
                if m is not None: main_ok(m, lo[0], hi[0])
            else:
                if not old or old[0] != lo[0] or (old[1] != hi[0] and old[1] != LAST_OLD) or m is None: raise Bad
                main_ok(m, lo[0], hi[0])
        elif old:
            if old[1] > LAST_OLD or m is None: raise Bad
            main_ok(m, *old); lo, hi = (old[0], 0), (old[1], 0)
        else:
            if m is None or m > LAST_OLD: raise Bad
            lo = hi = (m, 0)
        return 1 if hi < FORMAT else 2 if FORMAT < lo else 0
    except Bad: return 3


FITS = {'min_format': 129, 'max_format': 129}
METAS = {
    'fits': FITS, 'minor': {'min_format': [129, 0], 'max_format': [129, 1]}, 'wide': {'min_format': 82, 'max_format': 200},
    'newminor': {'min_format': [129, 1], 'max_format': 130}, 'old': {'pack_format': 48}, 'old81': {'pack_format': 81},
    'bare82': {'pack_format': 82}, 'bare129': {'pack_format': 129}, 'new': {'min_format': 130, 'max_format': 131},
    'range': {'pack_format': 48, 'supported_formats': [40, 81]}, 'range82': {'pack_format': 48, 'supported_formats': [40, 82]},
    'dict': {'pack_format': 60, 'supported_formats': {'min_inclusive': 57, 'max_inclusive': 71}},
    'both': {'pack_format': 48, 'supported_formats': [48, 81], 'min_format': 48, 'max_format': 129},
    'both_no_old': {'pack_format': 48, 'min_format': 48, 'max_format': 129},
    'both_res': {'pack_format': 48, 'supported_formats': [48, 64], 'min_format': 48, 'max_format': 129},    # 64 is the resource packs' limit
    'deprecated': {'supported_formats': [82, 129], 'min_format': 82, 'max_format': 129}, 'half': {'min_format': 129},
    'text': {'pack_format': 'x'}, 'none': {}, 'resource': {'min_format': 104, 'max_format': 104}, 'low': {'pack_format': 14},
    'turned': {'min_format': 130, 'max_format': 129}}


def png(w, h):
    c = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    return b'\x89PNG\r\n\x1a\n' + c(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + c(b'IDAT', zlib.compress((b'\0' + b'\x10\x20\x30\xff' * w) * h)) + c(b'IEND', b'')
def pack(folder, name, meta=FITS, icon=0, zipped=False, describe=True):
    m = dict(meta)
    if describe: m['description'] = 'about ' + name
    files = {'pack.mcmeta': json.dumps({'pack': m}).encode(), 'data/t/function/%s.mcfunction' % name.split('.')[0].lower(): b'say hi\n'}
    if icon: files['pack.png'] = png(icon, icon)
    if zipped:
        with zipfile.ZipFile(os.path.join(folder, name), 'w', zipfile.ZIP_DEFLATED) as z:
            for n, b in files.items(): z.writestr(n, b)
    else:
        for n, b in files.items():
            p = os.path.join(folder, name, n); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'wb').write(b)


class Run:
    def __init__(s, tmp):
        s.p = subprocess.Popen([PROG], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env={'TMPDIR': tmp, 'PATH': '/usr/bin'})
    def ask(s, line):
        s.p.stdin.write(line + '\n.\n'); s.p.stdin.flush(); r = []
        while True:
            l = s.p.stdout.readline()
            if not l: raise SystemExit('%s: it ended (%s)' % (line, s.p.wait()))
            if l == '.\n': return r
            r.append(l.rstrip('\n'))
    def lists(s):
        r = s.ask('P'); s.dir = r[0][4:]; l = [x.split(' ', 4) for x in r[1:]]
        return [[x[4] for x in l if x[0] == k] for k in '01'], {x[4]: x for x in l}
    def end(s): s.p.stdin.close(); return s.p.wait()


class Model:                                        # both lists as they are shown, highest first
    def __init__(s, there, ids):
        s.on = [i for i in reversed(ids) if i in there]; s.off = sorted(i for i in there if i not in s.on)
    def toggle(s, a, b, i):
        if i >= len(a): return 0
        p = a.pop(i); b.insert(len(b) if p == 'vanilla' else 0, p); return 1
    def do(s, c, i):
        if c == 's': return s.toggle(s.off, s.on, i)
        if c == 'u': return s.toggle(s.on, s.off, i)
        j = i + (1 if c == 'd' else -1)
        if not (0 <= i < len(s.on) and 0 <= j < len(s.on)): return 0
        s.on.insert(j, s.on.pop(i)); return 1
    def ids(s): return ([] if 'vanilla' in s.on else ['vanilla']) + s.on[::-1]


shutil.rmtree(ROOT, ignore_errors=True); TMP = os.path.join(ROOT, 'tmp'); os.makedirs(TMP)
R = Run(TMP)
# ---- what the list shows
R.ask('F'); check('no folder before it is opened', os.listdir(TMP) == []); check('it opens', R.ask('O') == ['on 1'])
l, _ = R.lists(); D = R.dir
check('only the game', l == [[], ['vanilla']], l); check('a folder of its own', os.listdir(TMP) == [os.path.basename(D)] and os.path.basename(D).startswith('mcworld-'), D)
check('for nobody else', os.stat(D).st_mode & 0o777 == 0o700)
for n, m in METAS.items(): pack(D, n, m)
pack(D, 'Zip.ZIP', icon=64, zipped=True); pack(D, 'icon', icon=16); pack(D, '.hidden'); pack(D, 'mute', describe=False)
os.makedirs(D + '/nopack'); open(D + '/note.txt', 'w').write('x'); open(D + '/broken.zip', 'wb').write(b'PK no'); open(D + '/.zip', 'wb').write(b'')
pack(ROOT, 'outside'); os.symlink(ROOT + '/outside', D + '/link'); pack(D, 'inner'); os.symlink('/etc/hosts', D + '/inner/data/t/hosts')
R.ask('S'); l, i = R.lists(); want = sorted('file/' + n for n in list(METAS) + ['Zip.ZIP', 'icon'])
check('what counts as a pack', l == [want, ['vanilla']], set(l[0]) ^ set(want))
for n, m in METAS.items():
    check('version of ' + n, 'file/' + n in i and int(i['file/' + n][1]) == compat(m), (i.get('file/' + n), compat(m)))
check('all four kinds were there', {compat(m) for m in METAS.values()} == {0, 1, 2, 3})
check('pictures', [i.get('file/' + n, '0000')[3] for n in ('Zip.ZIP', 'icon', 'fits')] == ['64', '16', '0'], i.get('file/icon'))
check('flags', [int(i[k][2]) for k in ('vanilla', 'file/Zip.ZIP', 'file/icon')] == [8 | 16, 64 | 32, 64], [i[k] for k in ('vanilla', 'file/Zip.ZIP', 'file/icon')])
# ---- clicks
rnd = random.Random(7); m = Model(l[0] + ['vanilla'], ['vanilla']); there = set(want) | {'vanilla'}; steps = 0
for k in range(1500):
    c = rnd.choice('ssssuuUUddddd'); n = rnd.randrange(len(there) + 2)
    r = R.ask('%s %d' % (c, n)); w = m.do(c, n); steps += w
    if r != ['= %d' % w]: check('step %d %s %d' % (k, c, n), False, (r, w)); break
    if k % 25 == 0:
        l, _ = R.lists()
        if l != [m.off, m.on]: check('lists after step %d' % k, False, (l, m.off, m.on)); break
    if k % 311 == 310:                              # somebody changes the folder meanwhile
        n = 'late%d' % k; pack(D, n); there.add('file/' + n); gone = rnd.choice(sorted(there - {'vanilla', 'file/' + n}))
        p = os.path.join(D, gone[5:]); (shutil.rmtree if os.path.isdir(p) else os.remove)(p); there.discard(gone)
        R.ask('S'); m = Model(there, m.on[::-1]); l, _ = R.lists(); check('the folder has changed, step %d' % k, l == [m.off, m.on], l)
check('enough of them did something', steps > 700, steps)
# ---- agreed, opened again, cancelled
while 'vanilla' in m.on: R.ask('u %d' % m.on.index('vanilla')); m.do('u', m.on.index('vanilla'))
check('it closes', R.ask('C') == ['on 0']); ids = m.ids(); R.ask('O'); m = Model(there, ids); l, _ = R.lists()
check('as agreed, the game at the bottom', l == [m.off, m.on] and l[1][-1] == 'vanilla', l); check('the same folder', R.dir == D)
for c in ('s 0', 's 1', 'd 0', 'u 2'): R.ask(c)
R.ask('X'); R.ask('O'); l, _ = R.lists(); check('cancelled', l == [m.off, m.on], l); R.ask('C')
# ---- the world is made
W = ROOT + '/saves/New World'; os.makedirs(W); pack(D, 'after')
def tree(d): return sorted((os.path.relpath(os.path.join(a, x), d), os.path.islink(os.path.join(a, x)) or open(os.path.join(a, x), 'rb').read()) for a, _, f in os.walk(d) for x in f)
before = tree(D); r = R.ask('I ' + W); check('installed', r == ['install 0'], r)
check('all files are in the world', tree(W + '/datapacks') == before, len(before)); check('the folder has gone', os.listdir(TMP) == [])
check('nothing else was touched', os.path.isdir(ROOT + '/outside') and os.path.exists('/etc/hosts'))
r = R.ask('T'); on = [x[6:] for x in r if x[4] == '0']; off = [x[6:] for x in r if x[4] == '1']
check('on, lowest first', on == ids, on); check('all others off', off == EXPS + sorted((there | {'file/after'}) - set(ids)), off)
check('taken once', R.ask('T') == [])
# ---- nobody opened the screen; Create New World is left; a copy that fails
R.ask('F'); check('nothing to install', R.ask('I ' + W) == ['install 0'] and R.ask('T') == [])
R.ask('O'); R.lists(); d = R.dir; pack(d, 'x'); R.ask('C'); R.ask('D'); check('left: the folder goes', os.listdir(TMP) == [])
R.ask('F'); R.ask('O'); R.lists(); pack(R.dir, 'x'); R.ask('C'); V = ROOT + '/saves/Full'; os.makedirs(V); open(V + '/datapacks', 'w').write('in the way')
r = R.ask('I ' + V); check('a copy that fails says so', r == ['toast 11 pack.copyFailure Full', 'install -1'], r); check('and leaves nothing', os.listdir(TMP) == [] and R.ask('T') == [])
# ---- Re-Create
OLD = ROOT + '/saves/Old'; os.makedirs(OLD + '/datapacks')
for n in 'abcd': pack(OLD + '/datapacks', n)
pack(OLD + '/datapacks', 'e.zip', zipped=True); was = tree(OLD)
def again(on, off):
    """for_recreate: what is listed and there, in its order; then what nobody mentions; the game first unless it has a place"""
    there = ['file/' + n for n in ('a', 'b', 'c', 'd', 'e.zip')] + ['vanilla']; s = []
    for x in on:
        if x in there and x not in s: s.append(x)
    if 'vanilla' not in s: s.insert(0, 'vanilla')
    s += [x for x in there if x not in s and x not in off]
    R.ask('F'); R.ask('R %s %s %s' % (OLD, ','.join(on) or '-', ','.join(off) or '-')); R.ask('O'); l, _ = R.lists()
    check('re-created %s | %s' % (on, off), l == [sorted(x for x in there if x not in s), s[::-1]], (l, s)); check('a copy', tree(R.dir) == tree(OLD + '/datapacks'))
    r = R.ask('C') and R.ask('I ' + ROOT + '/saves/Copy') and [x[6:] for x in R.ask('T') if x[4] == '0']; check('the copy keeps it', r == s, r)
os.makedirs(ROOT + '/saves/Copy')
again(['vanilla', 'file/b', 'file/a'], ['file/c', 'file/d', 'file/e.zip']); again(['file/d', 'vanilla', 'file/e.zip', 'file/gone', 'file/d'], ['file/a'])
again([], []); again(['file/c'], ['vanilla', 'file/a']); check('the old world is as it was', tree(OLD) == was)
R.ask('F'); os.makedirs(ROOT + '/saves/Bare'); R.ask('R %s/saves/Bare vanilla -' % ROOT); check('a world without packs needs no folder', os.listdir(TMP) == [])
check('it ends cleanly', R.end() == 0)
print('dpsel: %d failures, %d clicks that did something' % (len(bad), steps)); sys.exit(bool(bad))
