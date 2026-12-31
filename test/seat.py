#!/usr/bin/env python3
"""Which variables does a player's turn change, and is each of them known?

  python3 -B test/seat.py            builds test/t_seat.s with all modules of the game, runs it and compares
  python3 -B test/seat.py list       prints every changed variable with the calls that change it
  python3 -B test/seat.py new        only those docs/seat.txt does not know
  python3 -B test/seat.py forget     leaves each part of the seat out once: would the test notice?

docs/seat.txt has one line per variable, or per part of it as name[offset:bytes] with the module's own constants: its
name, a letter and a remark.
  P  the player's: goes into the seat          W  the world's: stays
  S  scratch: nothing is read from it later    H  the host's screen or file: a guest's turn must not get there
Names that begin with L are local to their module and get its name in front: vitals.Lvst.
The build works on copies in build/t_seat/src, where those names are changed so that the linker keeps them.
"""
import bisect, glob, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

PARTS = []                                                       # of the seat, in its order
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = 'build/t_seat'
LIBS = '-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics ' \
       '-framework AudioToolbox -framework Security'.split()


def modules():
    mk = re.sub(r'\\\n', ' ', open('Makefile').read())
    return [m for m in re.search(r'^MODS := (.*)', mk, re.M).group(1).split() if m != 'main']


ROOM = r'^\s*\.(?:zerofill\s+\w+\s*,\s*\w+\s*,|lcomm\s+)\s*(\w+)'


def twice(texts):
    """{module: its variables whose name another module has too}: bg is in blkgame.s and in blockent.s"""
    has = {mod: set(re.findall(ROOM, text, re.M)) - set(re.findall(r'\w+', ' '.join(re.findall(r'^\s*\.globl\s+(.*)', text, re.M))))
           for mod, text in texts.items()}
    count = {}
    for names in has.values():
        for n in names:
            count[n] = count.get(n, 0) + 1
    return {mod: {n for n in names if count[n] > 1} for mod, names in has.items()}


def named(text, mod, more):
    """The labels in data that begin with L, and those in more, renamed to z$<module>$<label>."""
    found, data = set(more), False
    for line in text.split('\n'):
        t = line.split(';')[0].strip()
        m = re.match(r'\.(?:zerofill\s+\w+\s*,\s*\w+\s*,|lcomm\s+|comm\s+)\s*(L\w+)', t)
        if m:
            found.add(m.group(1))
        elif re.match(r'\.data\b|\.section\s+__DATA\s*,\s*__data', t):
            data = True
        elif re.match(r'\.text\b|\.section\b|\.const\b|FN\b|\.cstring\b', t):
            data = False
        elif data and re.match(r'L\w+:', t):
            found.add(t.split(':')[0])
    if not found:
        return text
    return re.sub(r'("(?:[^"\\\n]|\\.)*")|(?<![\w.$\\])([A-Za-z_]\w*)\b',
                  lambda m: 'z$%s$%s' % (mod, m.group(2)) if m.group(2) in found else m.group(0), text)


def table(texts):
    """The seat's parts from docs/seat.txt, as an assembly file; and which module has to export which name"""
    where, lines, consts = {}, [], constants()
    for mod, text in texts.items():
        for m in re.finditer(r'\.(?:zerofill\s+\w+\s*,\s*\w+\s*,|lcomm\s+)\s*([\w$]+)\s*,\s*([^,;\n]+)|^([\w$]+):|^\s*(?:VAR|GLO)\s+(\w+)\s*,\s*([^,;\n]+)', text, re.M):
            name = m.group(1) or m.group(3) or m.group(4)
            where.setdefault(name, []).append((mod, m.group(2) or m.group(5)))
    for path in glob.glob('src/inc/*.inc'):             # .comm in a file that several modules include: one variable
        for m in re.finditer(r'^\s*\.comm\s+(\w+)\s*,\s*([^,;\n]+)', open(path).read(), re.M):
            for mod, text in texts.items():
                if '"%s"' % os.path.basename(path) in text:
                    where.setdefault(m.group(1), []).append((mod, m.group(2)))
    exports = {}
    for name, off, n, letter in lines_of():
        if letter != 'P':
            continue
        label = 'z$' + name.replace('.', '$') if '.' in name else name
        if label not in where:
            sys.exit('docs/seat.txt: no variable %s, or more than one: then it needs its module in front' % name)
        mod, size = where[label][0]
        exports.setdefault(mod, set()).add(label)
        if off is None:
            own = dict(consts, **{k: v.strip() for k, v in re.findall(r'^\.set\s+(\w+)\s*,\s*([^;\n]+)', texts[mod], re.M)})
            off, n = 0, value(size, own) if size else 4
        lines.append('    .quad %s + %d, %d' % (label, off, n))
        PARTS.append(name if off == 0 else '%s + %d' % (name, off))
    return '.data\n.p2align 3\n.globl _seat_table\n_seat_table:\n%s\n    .quad 0\n' % '\n'.join(lines), exports


def build():
    os.makedirs(OUT + '/src', exist_ok=True)
    jobs = [('src/%s.s' % m, m) for m in modules()] + [('src/rt.s', 'rt')] + \
           [('test/%s.s' % t, t) for t in ('t_seat', 'harness', 'memdiff')] + \
           [('src/%s.s' % m, m) for m in ('serve', 'servechunk', 'serveent', 'itemwire')]
    jobs = list(dict((m, (p, m)) for p, m in jobs).values())

    own = os.environ.get('SERVE_SRC', '')                       # a folder that is looked at before src/ and test/, as in e2e_serve.py
    first = lambda path: os.path.join(own, os.path.basename(path)) if own and os.path.exists(os.path.join(own, os.path.basename(path))) else path
    texts = {mod: open(first(path)).read() for path, mod in jobs}
    more = twice(texts)
    texts = {mod: named(text, mod, more[mod]) for mod, text in texts.items()}
    seats, exports = table(texts)
    texts['seattab'] = seats
    jobs.append(('docs/seat.txt', 'seattab'))

    def one(job):
        path, mod = job
        text, obj = texts[mod], '%s/%s.o' % (OUT, mod)
        for name in exports.get(mod, ()):
            text += '\n.globl %s\n' % name
        copy = '%s/src/%s.s' % (OUT, mod)
        open(copy, 'w').write(text)
        r = subprocess.run(['clang', '-arch', 'arm64', '-I', (own or 'src') + '/inc', '-I', 'src/inc', '-I', 'src', '-I', 'build/gen', '-Wa,-defsym,HARNESS=1', '-Wa,-defsym,SEAT_TEST=1', '-c', copy, '-o', obj + '.new'],
                           capture_output=True, text=True)
        if not r.returncode:
            os.replace(obj + '.new', obj)
        elif os.path.exists(obj) and path.startswith('src/') and not mod.startswith('serve'):                               # somebody is editing it: the last one that was in order
            print('seat: %s does not assemble now, the last good one is used' % path)
            return obj, None
        return obj, r.returncode and '%s: %s' % (path, r.stderr[:600])
    with ThreadPoolExecutor(3) as pool:
        done = list(pool.map(one, jobs))
    bad = [e for _, e in done if e]
    if bad:
        sys.exit('\n'.join(bad))
    r = subprocess.run(['clang', '-arch', 'arm64', *[o for o, _ in done], '-o', OUT + '/run', *LIBS], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stderr[-3000:])
    long = too_long(seats)
    if long:
        sys.exit('seat: longer than the variable: ' + ', '.join(long))


def too_long(seats):
    """The parts of the seat that reach into the variable behind them: a constant that means something else elsewhere"""
    at = {}
    for line in subprocess.run(['nm', '-n', OUT + '/run'], capture_output=True, text=True).stdout.split('\n'):
        f = line.split()
        if len(f) == 3 and f[1] in 'DdBbSs' and not f[2].startswith('ltmp'):
            at[f[2]] = int(f[0], 16)
    ends = sorted(set(at.values()))
    out = []
    for name, off, n in re.findall(r'\.quad (\S+) \+ (\d+), (\d+)', seats):
        i = bisect.bisect_right(ends, at[name])
        if i < len(ends) and at[name] + int(off) + int(n) > ends[i]:
            out.append('%s (%d of %d bytes)' % (name, int(off) + int(n), ends[i] - at[name]))
    return out


def names():
    """[(address, name)] of the variables, sorted"""
    out = []
    for line in subprocess.run(['nm', '-n', OUT + '/run'], capture_output=True, text=True).stdout.split('\n'):
        f = line.split()
        if len(f) == 3 and f[1] in 'bBdDsS' and not f[2].startswith('ltmp'):
            n = f[2]
            out.append((int(f[0], 16), n[2:].replace('$', '.') if n.startswith('z$') else n))
    return out


def forget():
    """Each part of the seat left out once. Noticed: a variable of the host's is different, or a check of t_seat.s fails."""
    know = known()
    calls = forget_all(know, dict(os.environ, SEAT_NOFLIP='1'))
    flip = forget_all(know, os.environ)
    print('forget: %d parts of the seat, left out one by one: noticed %d times' % (len(PARTS), len(PARTS) - sum(map(len, flip))))
    print('  without making the guest different in every byte at the end: %d' % (len(PARTS) - sum(map(len, calls))))
    for what, lists in ('the calls end in the same values', calls), ('not even with that', flip):
        if lists[0]:
            print('  not noticed, %s: %s' % (what, ', '.join(lists[0])))
        if lists[1]:
            print('  the test did not get to its end: ' + ', '.join(lists[1]))
    sys.exit(1 if any(flip) else 0)


def forget_all(know, env):
    """-> the parts that could be left out unnoticed, and those without which the test does not get to its end"""
    blind, crashed = [], []

    def one(i):
        out = '%s/forget%d.txt' % (OUT, i)
        r = subprocess.run([OUT + '/run'], capture_output=True, text=True, timeout=90, env=dict(env, SEAT_SKIP=str(i), SEAT_OUT=out))
        ended = 'failures' in r.stdout
        hit = ended and r.returncode != 0
        if ended:
            for name, calls in changed(out).items():
                hit = hit or bool(letters(name, calls.get("a guest's turn", ()), know) - set('WS?'))
        os.path.exists(out) and os.unlink(out)
        return PARTS[i], hit, ended
    with ThreadPoolExecutor(3) as pool:
        for part, hit, ended in pool.map(one, range(len(PARTS))):
            (crashed if not ended else [] if hit else blind).append(part)
    return blind, crashed


def changed(path=OUT + '/changed.txt'):
    """{variable: {call: [(offset, bytes)]}}"""
    table = names()
    at, res, call = [a for a, _ in table], {}, ''
    for line in open(path):
        if line.startswith('= '):
            call = line[2:].strip()
            continue
        a, n = (int(x, 16) for x in line.split())
        end = a + n
        while a < end:
            i = bisect.bisect_right(at, a) - 1
            stop = min(end, at[i + 1] if i + 1 < len(at) else end)
            res.setdefault(table[i][1], {}).setdefault(call, []).append((a - at[i], stop - a))
            a = stop
    return res


def constants():
    """name -> expression of every .set in the modules; what two files call the same is the contract's, then an .inc's"""
    out, first = {}, ['src/inc/contract.inc', 'src/inc/parity.inc']
    for path in first + sorted(glob.glob('src/inc/*.inc')) + sorted(glob.glob('src/*.s')):
        for m in re.finditer(r'^\.set\s+(\w+)\s*,\s*([^;\n]+)', open(path).read(), re.M):
            out.setdefault(m.group(1), m.group(2).strip())
    return out


def value(expr, consts):
    for _ in range(40):
        new = re.sub(r'[A-Za-z_]\w*', lambda m: '(%s)' % consts[m.group(0)], expr)
        if new == expr:
            return int(eval(new, {'__builtins__': {}}))
        expr = new
    raise ValueError(expr)


def lines_of():
    """[(variable, offset or None, bytes or None, letter)] of docs/seat.txt, the numbers by the constants of its module"""
    out, consts, own = [], constants(), {}
    texts = {os.path.basename(p)[:-2]: open(p).read() for p in glob.glob('src/*.s')}
    for line in open('docs/seat.txt'):
        f = line.split(None, 2)
        if len(f) < 2 or line.startswith('#'):
            continue
        m = re.match(r'([^\[]+)(?:\[(.+):(.+)\])?$', f[0])
        name = m.group(1)
        if not m.group(2):
            out.append((name, None, None, f[1]))
            continue
        label = name.split('.')[-1]
        mod = name.split('.')[0] if '.' in name else \
            next(k for k, t in texts.items() if re.search(r'^\s*\.zerofill[^;\n]*,\s*%s\s*,' % re.escape(label), t, re.M))
        if mod not in own:
            own[mod] = dict(consts, **{k: v.strip() for k, v in re.findall(r'^\.set\s+(\w+)\s*,\s*([^;\n]+)', texts[mod], re.M)})
        out.append((name, value(m.group(2), own[mod]), value(m.group(3), own[mod]), f[1]))
    return out


def owners():
    """What the modules' own tables _<module>_seat say, against docs/seat.txt: a list of differences, and how many tables"""
    want, have, done, consts = {}, {}, [], constants()
    game = set(modules()) | {'serve', 'servechunk', 'serveent'}
    texts = {m: open('src/%s.s' % m).read() for m in sorted(game) if os.path.exists('src/%s.s' % m)}     # a module on its way is not in the game yet
    rooms = {mod: {m[0]: m[1] for m in re.findall(r'\.(?:zerofill\s+\w+\s*,\s*\w+\s*,|lcomm\s+)\s*(\w+)\s*,\s*([^,;\n]+)', t)} for mod, t in texts.items()}
    own = {}

    def con(mod):
        if mod not in own:
            own[mod] = dict(consts, **{k: v.strip() for k, v in re.findall(r'^\.set\s+(\w+)\s*,\s*([^;\n]+)', texts[mod], re.M)})
        return own[mod]
    for mod, text in texts.items():
        m = re.search(r'^(_\w+_seat):[^\n]*\n((?:\s*(?:;[^\n]*)?\n|\s*\.quad[^\n]*\n)+)', text, re.M)
        if not m or mod == 'serve':
            continue
        done.append(mod)
        for line in m.group(2).split('\n'):
            q = re.match(r'\s*\.quad\s+(\w+)\s*(?:\+\s*([^,;]+))?,\s*([^;]+)', line)
            if q:
                off = value(q.group(2) or '0', con(mod))
                have.setdefault((mod, q.group(1)), []).append((off, off + value(q.group(3), con(mod))))
    for name, off, n, letter in lines_of():
        label = name.split('.')[-1]
        for mod in done:
            if ('.' not in name or name.split('.')[0] == mod) and (label in rooms[mod] or (mod, label) in have):
                if off is None:
                    off, n = 0, value(rooms[mod][label], con(mod)) if label in rooms[mod] else have[mod, label][0][1]
                if letter == 'P':
                    want.setdefault((mod, label), []).append((off, off + n))
    out = []
    for key in sorted(set(want) | set(have)):
        a = {x for lo, hi in want.get(key, ()) for x in range(lo, hi)}
        b = {x for lo, hi in have.get(key, ()) for x in range(lo, hi)}
        if a != b:
            out.append('%s.s %s: %d bytes only in docs/seat.txt, %d only in its table' % (*key, len(a - b), len(b - a)))
    return out, sorted(done)


def known():
    """{variable: [(first, behind the last, letter)]}"""
    out = {}
    for name, off, n, letter in lines_of():
        out.setdefault(name, []).append((0, 1 << 40, letter) if off is None else (off, off + n, letter))
    return out


def letters(name, ranges, know):
    """The letters of these ranges; '?' for a word that no line covers"""
    out = set()
    for off, n in ranges:
        for o in range(off, off + n, 4):
            out.add(next((c for lo, hi, c in know.get(name, ()) if lo <= o < hi), '?'))
    return out


def main():
    os.chdir(ROOT)
    build()
    if sys.argv[1:] == ['forget']:
        return forget()
    r = subprocess.run([OUT + '/run'], capture_output=True, text=True, timeout=90)
    print((r.stdout[-3000:] + r.stderr[-500:]).strip())
    if r.returncode:
        sys.exit('t_seat ended with %d' % r.returncode)
    know, mode, count, new, wrong, host = known(), sys.argv[1] if len(sys.argv) > 1 else '', 0, [], [], []
    for name, calls in sorted(changed().items()):
        calls = {c: v for c, v in calls.items() if c not in ('nothing', 'one bit')}
        if not calls or name.startswith('md_') or name in ('ts_last', 'ts_seat', 'ts_left', '_md_off'):
            continue
        count += 1
        every = sorted({x for v in calls.values() for x in v})
        got = letters(name, every, know)
        if 'H' in got:
            host.append('%s (%s)' % (name, ', '.join(calls)))
        if '?' in got:
            new.append(name)
        left = letters(name, calls.get("a guest's turn", ()), know) - set('WS')
        if left - {'?'}:
            wrong.append('%s (%s)' % (name, ''.join(sorted(left))))
        if mode == 'list' or mode == 'new' and '?' in got:
            print('%-24s %s  %s\n    %s' % (name, ''.join(sorted(got)), ' '.join('%d:%d' % x for x in every[:14]), ', '.join(calls)))
    print('seat: %d variables change, %d of them in part or as a whole unknown to docs/seat.txt' % (count, len(new)))
    if new and not mode:
        print('  ' + ' '.join(new))
    print('seat: after a guest\'s turn %d of the host\'s variables are different%s' % (len(wrong), ': ' + ', '.join(wrong) if wrong else ''))
    if host:
        print('seat: still open, a guest gets to the host\'s screen or files: ' + '; '.join(host))
    apart, done = owners()
    print('seat: tables in the modules: %s; %d differences to docs/seat.txt' % (', '.join(done), len(apart)))
    for line in apart:
        print('  ' + line)
    sys.exit(1 if new or wrong or apart else 0)


if __name__ == "__main__":
    main()
