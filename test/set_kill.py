#!/usr/bin/env python3
"""Kills the game at many moments of a whole save and of finishing one (docs/WORMHOLES.md, "Saving"), and counts afterwards what is where.
usage: set_kill.py NEW OLD WORK [part ...]     from the folder with build/pack; NEW and OLD are from test/setjobs.sh, WORK is an empty folder
parts: one kill finish time control order aside full old bytes. EACH=20: so many moments of every kind; FULL=40: so many times a full disk while a set
is finished; KEEP=folder: worlds that end wrong are left there, each in one of its own. No graphics, but many starts and writes."""
import atexit, collections, os, random, re, shutil, signal, subprocess, sys, time
NEW, OLD, WORK = sys.argv[1:4]
PARTS = sys.argv[4:] or 'one kill finish time control order aside full old bytes'.split()
EACH = int(os.environ.get('EACH', '20'))
KIND = {1: 'before the moment (in the set)', 6: 'after the moment, set not complete', 2: 'before the marker, all written', 3: 'at the marker',
        4: 'after the marker, going to its place', 5: 'throwing away'}
TOTAL = (200, 64)
rng = random.Random(int(os.environ.get('SEED', '1')))
bad, hits = [], collections.Counter()
base = WORK + '/base'

def say(*a):
    print(*a, flush=True)

def run(world, mode, prog=NEW, mod=True, **env):
    e = {k: v for k, v in os.environ.items() if not k.startswith(('MCASM', 'SET', 'DIM'))}
    e.update(SETDIR=world, SETMODE=str(mode), MCASM_HOME=WORK + '/home', SETSEED=str(rng.randrange(1, 1 << 30)))
    if mod:
        e['MCASM_WORMHOLES'] = '1'
    e.update({k: str(v) for k, v in env.items()})
    r = subprocess.run([prog], env=e, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=200)
    return r.returncode, r.stdout.decode(errors='replace'), r.stderr.decode(errors='replace')

LINE = re.compile(r'^(made|moment|whole|there) (-?\d+) in (\d+): diamonds (\d+) chests (\d+) (\d+) ground (\d+) (\d+) gold (\d+) walls (\d+) (\d+)$', re.M)
def states(out):
    return [(m[1], tuple(map(int, m.groups()[1:]))) for m in LINE.finditer(out)]
def total(s):
    return sum(s[2:7]), sum(s[7:10])

def fresh(name='w'):
    w = f'{WORK}/{name}'
    shutil.rmtree(w, ignore_errors=True)
    subprocess.run(['cp', '-cR', base, w], check=True)
    return w

def wrong(what, *more):
    bad.append(what)
    say('FAIL', what, *more)

def look(w, prog=NEW, mod=True, what=''):
    c, out, err = run(w, 3, prog, mod)
    s = [x for k, x in states(out) if k == 'there']
    if c or not s:
        wrong(f'{what}: does not open (exit {c})', out[-600:], err[-600:])
        return None
    return s[0]

def leftover(w):
    return [d for d in os.listdir(w) if d.startswith('horizon_asm_set')]

def allowed(out):
    """what the world may be after a run that was cut short: the strictest that its output tells"""
    ss = [x for k, x in states(out) if k == 'moment' or k == 'whole']
    d = re.search(r'died kind (\d+) step (\d+)', out)
    kind = int(d[1]) if d else 0
    at = [m.start() for m in LINE.finditer(out) if m[1] == 'moment']
    if not at:
        return kind, ss[:1]
    last = [x for k, x in states(out) if k == 'moment'][-1]
    before = [x for k, x in states(out)[:-1] if k == 'moment' or k == 'whole'][-1:]
    if kind == 4 or re.search(r'^whole', out[at[-1]:], re.M):
        return kind, [last]                            # that one was whole already: what it died in is the next, whose moment is told only after its first writes
    if kind in (2, 3, 6):
        return kind, before
    return kind, before + [last]

def keep(w, what, **texts):
    if not os.environ.get('KEEP'):
        return
    d = os.path.join(os.environ['KEEP'], time.strftime('%H%M%S-') + re.sub(r'\W+', '-', what))
    shutil.copytree(w, d + '/world')
    for k, v in texts.items():
        open(f'{d}/{k}.txt', 'w').write(v)

def files(w):
    return '\n'.join(sorted('%9d %s' % (os.path.getsize(os.path.join(d, f)), os.path.relpath(os.path.join(d, f), w)) for d, _, fs in os.walk(w) for f in fs))

def check(w, out, what, prog=NEW):
    kind, ok = allowed(out)
    was = files(w)
    n = len(bad)
    judge(w, out, what, prog, kind, ok)
    if len(bad) > n:
        keep(w, what, out=out, files_before_the_start=was, files_after=files(w))

def judge(w, out, what, prog, kind, ok):
    s = look(w, prog, what=what)
    if s is None:
        return
    if not ok or s not in ok:
        wrong(f'{what}: another state', '\n  is     ', s, total(s), '\n  allowed', ok)
    elif total(s) != TOTAL:
        wrong(f'{what}: total {total(s)}', s)
    if leftover(w):
        wrong(f'{what}: left {leftover(w)}')

def count(out):
    m = re.search(r'^steps (.*)$', out, re.M)
    return dict(zip(range(1, 7), map(int, m[1].split())))

def pick(n, k):
    return sorted(rng.sample(range(1, n + 1), min(n, k)))

os.makedirs(WORK + '/home', exist_ok=True)
t0 = time.time()
if not os.path.isdir(base):
    c, out, err = run(base, 1)
    say(f'made in {time.time() - t0:.1f} s, exit {c}\n' + out[-900:], err[-900:])
    if c:
        sys.exit(1)
w = fresh()
t1 = time.time()
c, out, err = run(w, 2, SETSETS=3)
steps = count(out) if not c else None
ns = lambda o, p: [int(x) / 1e3 for x in re.findall(p + r' (\d+) ns', o)]
say('main thread, us: frames of the moment', ns(out, 'moment'), 'longest others', ns(out, 'other frame'))
say(f'three saves without a kill: exit {c}, {time.time() - t1:.1f} s, steps {steps}\n' + out[-1800:], err[-900:])
if c:
    sys.exit(1)
_, oo, _ = run(fresh('o'), 2, OLD, SETSETS=3)
say('main thread, us, before sets: frames of the save', ns(oo, 'moment'), 'longest others', ns(oo, 'other frame'))
if any(total(s) != TOTAL for _, s in states(out)):
    wrong('the total changes without a kill')
check(w, out, 'no kill')

if 'kill' in PARTS:
    for kind in (1, 6, 2, 3, 4, 5):
        for n in pick(max(steps[kind], 1), EACH):
            w = fresh()
            c, out, err = run(w, 2, SETSETS=3, SETKIND=kind, SETSTEP=n)
            if c != -signal.SIGKILL:                   # moments vary a little from run to run
                hits['not reached: ' + KIND[kind]] += 1
                continue
            hits[KIND[kind]] += 1
            check(w, out, f'killed at {kind}/{n}')
if 'finish' in PARTS:                                  # killed after the marker, then again and again while it is finished at the start
    for n in pick(steps[4], EACH):
        w = fresh()
        c, out, err = run(w, 2, SETSETS=3, SETKIND=4, SETSTEP=n)
        if c != -signal.SIGKILL:
            continue
        for again in range(rng.randrange(1, 6)):
            k = rng.choice((4, 4, 4, 5))
            c, o, err = run(w, 3, SETKIND=k, SETSTEP=rng.choice((1, 1, 2, 3)))
            if c == -signal.SIGKILL:
                hits['at the start: ' + KIND[k]] += 1
        check(w, out, f'killed at 4/{n} and while finishing')
if 'time' in PARTS:                                    # at any time at all
    t1 = time.time()
    run(fresh(), 2, SETSETS=3)
    long = int((time.time() - t1) * 1e6)
    for n in range(EACH * 3):
        w = fresh()
        c, out, err = run(w, 2, SETSETS=3, SETKILL=rng.randrange(long // 20, long))
        if c != -signal.SIGALRM or not states(out):
            hits['at any time: before it was open or after the end'] += 1
            continue
        hits['at any time'] += 1
        check(w, out, 'killed at any time')
if 'control' in PARTS:                                 # the way before sets, killed the same: it has to be noticed
    seen = collections.Counter()
    t1 = time.time()
    run(fresh(), 2, OLD, SETSETS=3)
    span = int((time.time() - t1) * 1e6)               # so long it takes when nobody kills it
    for n in range(EACH * 3):
        w = fresh()
        c, out, err = run(w, 2, OLD, SETSETS=3, SETKILL=rng.randrange(span // 20, span))
        if c != -signal.SIGALRM or not states(out):
            continue
        c, o, err = run(w, 3, OLD)
        s = [x for k, x in states(o) if k == 'there']
        d, g = total(s[0]) if s else (0, 0)
        seen['does not open' if not s else 'lost' if (d < 200 or g < 64) and not (d > 200 or g > 64) else 'doubled' if d > 200 or g > 64
             else 'as it was at a moment' if s[0] in allowed(out)[1] else 'right number, mixed state'] += 1
    say('control, the old way killed at any time:', dict(seen))
    if not seen['lost'] + seen['doubled']:
        wrong('the test does not notice the fault that sets are for')
if 'order' in PARTS:                                   # whatever is left of a complete set still goes to its place, also when level.dat is there already
    for n in pick(steps[4] // 3, EACH):
        w = fresh()
        c, out, err = run(w, 2, SETSETS=3, SETKIND=4, SETSTEP=n)
        d = w + '/horizon_asm_set/'
        if c != -signal.SIGKILL or not os.path.exists(d + 'level.dat'):
            continue
        os.replace(d + 'level.dat', w + '/level.dat')
        hits['level.dat in its place before the others'] += 1
        check(w, out, f'killed at 4/{n}, level.dat went first')
        w = fresh()
        c, out, err = run(w, 2, SETSETS=3, SETKIND=4, SETSTEP=n)
        if c != -signal.SIGKILL or not os.path.exists(d + '!was'):
            continue
        os.unlink(d + '!was')
        was = files(w + '/horizon_asm_set')
        if not was:                                    # all of it was in its place, only !was was left: nothing to refuse
            hits['!was gone, and nothing else left'] += 1
            check(w, out, f'killed at 4/{n}, everything in its place')
            continue
        c, o, err = run(w, 3)
        hits['nobody knows what it follows'] += 1
        if 'refused -6' not in o or files(w + '/horizon_asm_set') != was:
            wrong(f'killed at 4/{n}, without !was: it has to refuse and to touch nothing', o[-200:], leftover(w))
if 'aside' in PARTS:                                   # an older version plays on, then this one opens the world
    def asides(w):
        return sorted(d for d in os.listdir(w) if d.startswith('horizon_asm_unplaced_save_'))
    def inside(d):
        return {f: open(os.path.join(d, f), 'rb').read() for f in os.listdir(d)}
    def outrun(w, n):                                  # -> what lies in the set, what the older version left, or None
        c, out, err = run(w, 2, SETSETS=1, SETKIND=4, SETSTEP=n)
        if c != -signal.SIGKILL or not os.path.exists(w + '/horizon_asm_set/level.dat'):
            return None
        had = inside(w + '/horizon_asm_set')
        c, o, err = run(w, 2, OLD, SETSETS=1)
        so = [x for k, x in states(o) if k == 'whole']
        if c or not so:
            wrong(f'the older version does not play on, killed at 4/{n}', o[-300:], err[-300:])
            return None
        return had, so[-1]
    for n in [1, 1, 1] + pick(12, EACH):               # at 1 nothing of it is in its place yet
        w = fresh()
        got = outrun(w, n)
        if not got:
            continue
        had, old = got
        what = f'an older version played on, killed at 4/{n}'
        hits['put aside, ' + ('whole' if n == 1 else 'what was not in its place yet')] += 1
        c, o, err = run(w, 3)
        s = [x for k, x in states(o) if k == 'there']
        a = asides(w)
        if s != [old]:
            wrong(what + ': not the state of the older version', s, old)
        if leftover(w) or len(a) != 1 or not re.fullmatch(r'horizon_asm_unplaced_save_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d', a[0]) or inside(w + '/' + a[0]) != had:
            wrong(what + ': the set does not lie aside as it was', leftover(w), a)
        if err.count('\n') != 1 or not a or a[0] not in err:
            wrong(what + ': not one line in the log', err)
        c, o, err = run(w, 2, SETSETS=1)               # and this version plays on, and saves
        s1 = [x for k, x in states(o) if k == 'whole']
        if c or look(w, what=what) != s1[-1] or not a or inside(w + '/' + a[0]) != had:
            wrong(what + ': afterwards it does not go on', c, s1[-1:], err)
    w, all_ = fresh(), []                              # one after the other in the same world: the newest two stay
    for k in range(4):
        got = outrun(w, 1)
        time.sleep(1.1)
        s = look(w, what='several asides')
        if not got or s != got[1]:
            wrong('several asides: not the state of the older version', k, s, got and got[1])
            continue
        all_.append((asides(w)[-1:], got[0]))
        hits['aside, one after the other'] += 1
        if asides(w) != [a[0] for a, _ in all_[-2:]] or any(inside(w + '/' + a[0]) != had for a, had in all_[-2:]):
            wrong('several asides: not the newest two, whole', asides(w), [a for a, _ in all_])
    w = fresh()                                        # it cannot be moved
    got = outrun(w, 1)
    if got:
        d = w + '/horizon_asm_set'
        subprocess.run(['chflags', 'uchg', d], check=True)
        try:
            s = look(w, what='it cannot be moved')
            if s != got[1] or inside(d) != got[0] or asides(w):
                wrong('it cannot be moved: another state, or the set is touched', s, got[1], asides(w))
            c, o, err = run(w, 2, SETSETS=2)
            s1 = [x for k, x in states(o) if k == 'whole']
            s = look(w, what='it cannot be moved, and he plays on')
            if c or s != s1[-1] or inside(d) != got[0] or leftover(w) != ['horizon_asm_set']:
                wrong('it cannot be moved, and he plays on: what he saved is not there, or the set is touched', c, s, s1[-1:], leftover(w), err[-300:])
        finally:
            subprocess.run(['chflags', 'nouchg', d])
        s = look(w, what='it can be moved again')
        if s != s1[-1] or leftover(w) or len(asides(w)) != 1 or inside(w + '/' + asides(w)[0]) != got[0]:
            wrong('it can be moved again', s, s1[-1:], leftover(w), asides(w))
        hits['it could not be moved'] += 1
if 'full' in PARTS:                                    # a disk of its own that is full
    img, mnt = WORK + '/disk.dmg', WORK + '/disk'
    os.makedirs(mnt, exist_ok=True)
    size = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(base) for f in fs)
    def off():
        for _ in range(5):
            if not os.path.ismount(mnt) or not subprocess.run(['hdiutil', 'detach', '-quiet', '-force', mnt]).returncode:
                return
            time.sleep(1)
        say('STILL MOUNTED', mnt)
    atexit.register(off)
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(1))
    subprocess.run(['hdiutil', 'create', '-quiet', '-ov', '-size', f'{size * 2 // 1048576 + 40}m', '-fs', 'APFS', '-volname', 'setfull', img], check=True)
    subprocess.run(['hdiutil', 'attach', '-quiet', '-nobrowse', '-mountpoint', mnt, img], check=True)
    assert os.path.ismount(mnt) and shutil.disk_usage(mnt).total < 1 << 30        # never the real disk
    def fill(leave):
        with open(mnt + '/filler', 'wb', buffering=0) as f:
            try:
                while shutil.disk_usage(mnt).free > leave:
                    f.write(os.urandom(min(1 << 20, max(4096, shutil.disk_usage(mnt).free - leave))))
                    os.fsync(f.fileno())
            except OSError:
                pass
    def free():
        if os.path.exists(mnt + '/filler'):
            os.truncate(mnt + '/filler', 0)
            os.unlink(mnt + '/filler')
        os.sync()
    try:
        w = mnt + '/w'
        for leave in (0, 0, 65536, 262144, 1 << 20, 2 << 20, 4 << 20):
            shutil.rmtree(w, ignore_errors=True)
            subprocess.run(['cp', '-R', base, w], check=True)
            fill(leave)
            c, out, err = run(w, 2, SETSETS=2)
            failed = out.count('failed save')
            good = [i for i, l in enumerate(out.splitlines()) if l == 'whole save']
            free()
            hits[f'full disk, {leave >> 10} KiB left: failed saves'] += failed
            hits[f'full disk, {leave >> 10} KiB left: whole saves'] += len(good)
            s, ms = look(w, what=f'full disk, {leave} left'), [x for k, x in states(out) if k in ('moment', 'whole')]
            if s and (s not in ms or total(s) != TOTAL):
                wrong(f'full disk, {leave} left: another state', s, ms)
            if s and not good and 'whole ' not in out.split('failed save')[-1] and s != ms[0]:
                wrong(f'full disk, {leave} left: the old state is gone', s, ms[0])
            say(f'full disk, {leave} left: exit {c}, {failed} failed, {len(good)} whole, is state {ms.index(s) if s in ms else None} of {len(ms)}')
        for n in [rng.randrange(1, steps[4] + 1) for _ in range(int(os.environ.get('FULL', '6')))]:   # complete, but the disk is full when it is to be finished
            shutil.rmtree(w, ignore_errors=True)
            subprocess.run(['cp', '-R', base, w], check=True)
            c, out, err = run(w, 2, SETSETS=3, SETKIND=4, SETSTEP=n)
            if c != -signal.SIGKILL:
                continue
            fill(0)
            c, o, err = run(w, 3)
            why = re.search(r'refused (-?\d+)', o)
            say(f'finishing on a full disk, killed at 4/{n}: exit {c}', why[0] if why else 'opened', '| still there', leftover(w))
            if why and (why[1] != '-5' or leftover(w) != ['horizon_asm_set']):
                wrong('full disk: it says something else, or the set is gone', why[0], leftover(w))
            free()
            hits['refused with a full disk' if why else 'finished with a full disk'] += 1
            check(w, out, f'killed at 4/{n}, full disk at the start')
        if 'aside' in PARTS:                           # an older version played on, and then the disk is full
            for n in [1] * 6:
                shutil.rmtree(w, ignore_errors=True)
                subprocess.run(['cp', '-R', base, w], check=True)
                got = outrun(w, n)
                if not got:
                    continue
                fill(0)
                c, o, err = run(w, 3)
                s = [x for k, x in states(o) if k == 'there']
                free()
                a = asides(w)
                moved = len(a) == 1 and not leftover(w)
                hits['played on, full disk: ' + ('put aside' if moved else 'it stays')] += 1
                if s != [got[1]] or inside(w + '/' + a[0] if moved else w + '/horizon_asm_set') != got[0]:
                    wrong('played on, full disk: another state, or the set is not whole', c, s, got[1], a, leftover(w), err[-300:])
    finally:
        off()
        if not os.path.ismount(mnt):
            os.unlink(img)
if 'old' in PARTS:
    w = fresh('old')
    shutil.rmtree(w)
    c, out, err = run(w, 1, OLD)
    s0 = [x for k, x in states(out) if k == 'whole'][-1]
    s = look(w, what='a world of the old version')
    if s != s0:
        wrong('a world of the old version changes', s, s0)
    c, out, err = run(w, 2, SETSETS=2)
    s1 = [x for k, x in states(out) if k == 'whole'][-1]
    s = look(w, OLD, what='the old version opens it')
    if s != s1:
        wrong('the old version sees something else', s, s1)
    found = collections.Counter()
    for kind, n in [(k, n) for k in (1, 6, 2, 3) for n in pick(max(steps[k], 1), 4)] + [(4, n) for n in range(1, steps[4] + 1)]:
        w = fresh()
        c, out, err = run(w, 2, SETSETS=3, SETKIND=kind, SETSTEP=n)
        if c != -signal.SIGKILL:
            continue
        left = 'complete set' if 'horizon_asm_set' in leftover(w) else 'unfinished set' if leftover(w) else 'no set'
        before = [x for k, x in states(out)[:-1] if k in ('moment', 'whole')][-1:]
        at = [x for k, x in states(out) if k == 'moment'][-1:]
        two = f'{WORK}/two'
        shutil.rmtree(two, ignore_errors=True)
        subprocess.run(['cp', '-cR', w, two], check=True)
        c, o, err = run(w, 2, OLD, SETSETS=0)          # the old version opens it, goes on and saves
        so = [x for k, x in states(o) if k == 'whole']
        if c or not so:
            wrong(f'the old version does not open it, killed at {kind}/{n}', o[-300:], err[-300:])
            continue
        d, g = total(so[0])
        found[f'{left}, old version sees: ' + ('the new state' if so[0] in at else 'the state before' if so[0] in before
              else f'a mix, diamonds {d - 200:+d}, gold {g - 64:+d}')] += 1
        if kind in (2, 3, 6) and so[0] not in before:
            wrong(f'old version, killed at {kind}/{n}: not the state before', so[0], before)
        s = look(w, what=f'new after old went on, killed at {kind}/{n}')
        if s != so[-1] or leftover(w):
            wrong('the new version does not go on where the old one stopped', kind, n, s, so[-1], leftover(w))
        check(two, out, f'without the old one in between, killed at {kind}/{n}')
    say('an open set and the version without sets:')
    for k, v in sorted(found.items()):
        say(f'  {v:4} {k}')
    hits['old and new'] += 1
if 'bytes' in PARTS:                                   # with the mod off: the files of today
    def tree(d):
        r = {}
        for p, _, fs in os.walk(d):
            for f in fs:
                q = os.path.join(p, f)
                b = open(q, 'rb').read()
                r[os.path.relpath(q, d)] = b[:4096] + bytes(4096) + b[8192:] if f.endswith('.mca') and len(b) >= 8192 else b
        return r
    ts = []
    for i, prog in enumerate((OLD, OLD, NEW, NEW)):
        d = f'{WORK}/b{i}'
        shutil.rmtree(d, ignore_errors=True)
        c, out, err = run(d, 1, prog, mod=False)
        if c:
            wrong(f'mod off: exit {c}', err[-300:])
        ts.append(tree(d))
    def differ(a, b):
        return sorted(k for k in a.keys() | b.keys() if a.get(k) != b.get(k))
    say('mod off, files that differ (region time stamps left out):\n  old and old', differ(ts[0], ts[1]), '\n  new and new', differ(ts[2], ts[3]),
        '\n  old and new', differ(ts[0], ts[2]), differ(ts[1], ts[3]))
    if ts[0].keys() != ts[2].keys():
        wrong('mod off: other files', ts[0].keys() ^ ts[2].keys())
say('\nhow often each step was hit:')
for k, v in sorted(hits.items()):
    say(f'  {v:4} {k}')
if 'kill' in PARTS:
    for kind in (1, 6, 2, 3, 4):
        if not hits[KIND[kind]]:
            wrong(f'never hit: {KIND[kind]}')
say(f'{len(bad)} failures, {time.time() - t0:.0f} s')
sys.exit(bool(bad))
