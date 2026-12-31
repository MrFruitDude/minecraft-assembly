#!/usr/bin/env python3
"""The test commands written in the heads of test/t_*.s and in docs/: do they still link, and do they pass?

  python3 -B test/heads.py                 assembles each file once and compares symbols: what is missing, what is there twice
  python3 -B test/heads.py run [NAME...]   builds and runs them one after another

Objects, programs and logs go to build/t_all. The run works on a copy of the sources, so that a file someone is
editing meanwhile does not change the result halfway.
"""
import glob, os, re, shlex, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = ROOT + '/build/t_all'
LIBS = '-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics ' \
       '-framework AudioToolbox -framework Security'.split()

MC = os.environ.get('MCASM_MINECRAFT_DIR') or ROOT + '/build/bench/mc'      # an install of the player's, for the heads that name one
# what a test reads and its head tells to make first
BEFORE = {
    'path': 'python3 -I test/path_ref.py build/t_path',
    'aicore': 'python3 -I test/path_ref.py build/t_path && python3 -I test/ai_ref.py build/t_path',
    'scoresave': 'rm -rf build/t_score/world',
    'skin': 'rm -f build/t_skin/port; (python3 -I test/skin_mock.py build/t_skin >/dev/null 2>&1 &); '
            'for i in $(seq 100); do [ -e build/t_skin/port ] && exit 0; sleep 0.1; done; exit 1',
    'feat': 'python3 -I test/feat_pset.py',
    'entmodel': 'python3 -I test/entm_ref.py build/pack/export/entity-models.json build/t_entmodel/ref.bin',
    'hand': 'python3 -I test/hand_ref.py build/pack/export/entity-models.json build/t_entmodel/hand.bin',
    'entblock': 'python3 -I test/block_ref.py build/pack/export/entity-models.json %s/versions/26.4.1/26.4.1.jar build/t_entmodel/blocks.bin' % MC,
}
# linked but not run, and why
SKIP = {'win': 'opens a window', 'netplay': 'needs a server, see its head', 'golden': 'prints hashes to compare, no test',
        'remote': 'needs a server, see its head'}
# tests with a way of their own to be built or checked; they come last and use the tree as it is then
OWN = {'serve': 'python3 -B test/e2e_serve.py', 
    'blkgame': 'sh build/t_blkgame/build.sh',
    'decorate': 'sh test/t_decorate.sh t_decorate && build/t_decorate/t_decorate',
    'feat': 'sh test/t_feat.sh t_feat && build/t_feat/t_feat',
    'entreload': 'sh build/t_entmodel/reload.sh',
    'mip': 'tools/t.sh mip && python3 -I test/mip_ref.py',
    'name': 'sh build/t_entmodel/names.sh',
    'slot': 'sh build/t_entmodel/slot.sh',
    'weather': 'sh test/weather.sh',
    'respack_run': 'python3 -I test/respack_run.py',
    'serve_client': 'python3 -B test/serve_client.py',
    'seat': 'python3 -B test/seat.py',
}
LIMIT = 300                                                     # seconds for one program


def comments(path):
    """The comment lines of a test (or all of a document) as text, lines ending in \\ joined."""
    text = open(path).read()
    if path.endswith('.s'):
        text = '\n'.join(l.lstrip('; ') if l.startswith(';') else '' for l in text.split('\n'))
    return re.sub(r'\s*\\\n\s*', ' ', text)


def commands():
    """[(where, name, flags, modules)] of every tools/t.sh line"""
    mods = re.sub(r'\\\n', ' ', re.search(r'^MODS := ((?:.*\\\n)*.*)', open('Makefile').read(), re.M).group(1)).split()
    found = []
    for path in sorted(glob.glob('test/t_*.s')) + ['README.md', 'PORTING.md'] + sorted(glob.glob('docs/**/*.md', recursive=True)):
        text = comments(path)
        for m in re.finditer(r'((?:\w+=(?:"[^"]*"|[^\s;"]*);?\s+)*)(?:sh )?tools/t\.sh ([^`#&()\n]*)', text):
            env = dict(re.findall(r'(\w+)=("[^"]*"|[^\s;]*)', m.group(1)))
            env = {k: v.strip('"') for k, v in env.items()}
            flags = env.get('ASFLAGS', '').replace('$R', env.get('R', ''))
            if '...' in m.group(2): continue
            words = m.group(2).split('  ')[0].rstrip('.,: ')
            d = re.search(r'\bD="([^"]*)"', text)
            if d: words = words.replace('$D', d.group(1))
            words = re.sub(r'<MODS without main[^>]*>|\bMODS\b', ' '.join(x for x in mods if x != 'main'), words).split()
            if not words or words[0].startswith('<') or '<deps>' in words: continue
            found.append((path, env.get('TN', words[0]), flags, words))
    seen, out = set(), []
    for c in found:                                             # the same line in a head and in a document counts once
        key = (c[1], c[2], tuple(sorted(set(c[3]))))
        if key not in seen: seen.add(key); out.append(c)
    return out


def files(name, words):
    test = 'test/t_%s.s' % name
    old = ['test/old.s'] if os.path.exists(test) and 'testold.inc' in open(test).read() else []
    all_ = [test, 'test/harness.s'] + old + ['src/rt.s'] + [os.path.normpath('src/%s.s' % w) for w in words]
    return list(dict.fromkeys(all_))


def newest(path, seen=None, cache={}):
    """The time of the last change to a file or anything it includes"""
    seen = set() if seen is None else seen
    if path in seen or not os.path.exists(path): return 0
    seen.add(path)
    if path not in cache: cache[path] = os.path.getmtime(path), re.findall(r'\.inc(?:lude|bin)\s+"([^"]+)"', open(path, errors='replace').read())
    t, names = cache[path]
    for n in names:
        for d in ('', 'src/inc/', os.path.dirname(path) + '/', 'build/gen/'):
            if os.path.exists(d + n): t = max(t, newest(os.path.normpath(d + n), seen))
    return t


def obj(path, flags, where):
    """Assembles one file unless its object is newer; returns (object, error)"""
    folder = where + '/o' + re.sub(r'\W+', '_', flags); os.makedirs(folder, exist_ok=True)
    o = '%s/%s.o' % (folder, os.path.basename(path)[:-2])
    if not os.path.exists(path): return None, 'no such file'
    if not os.path.exists(o) or os.path.getmtime(o) < newest(path):
        r = subprocess.run(['clang', '-arch', 'arm64', *shlex.split(flags), '-I', 'src/inc', '-c', path, '-o', o], capture_output=True, text=True)
        if r.returncode: return None, r.stderr.split('\n')[0]
    return o, None


def symbols(o, cache={}):
    """(needed, defined, defined weakly) of an object"""
    if o not in cache:
        need, have, weak = set(), set(), set()
        for line in subprocess.run(['nm', '-gm', o], capture_output=True, text=True).stdout.split('\n'):
            m = re.match(r'\s*(?:[0-9a-f]+)?\s*\((.*?)\)(.*) (_\S+)', line)
            if m: (need if m.group(1) == 'undefined' else weak if 'weak' in m.group(2) or m.group(1) == 'common' else have).add(m.group(3))
        cache[o] = need, have, weak
    return cache[o]


def owners():
    """symbol -> the module of src/ that defines it"""
    own = {}
    for path in glob.glob('src/*.s'):
        o, err = obj(path, '-I build/gen', OUT)
        if o:
            for s in symbols(o)[1] | symbols(o)[2]: own.setdefault(s, os.path.basename(path)[:-2])
    return own


def check():
    todo = {(f, flags) for _, name, flags, words in commands() for f in files(name, words)} | {(f, '-I build/gen') for f in glob.glob('src/*.s')}
    with ThreadPoolExecutor(4) as pool: list(pool.map(lambda j: obj(*j, OUT), sorted(todo)))
    own, bad = owners(), 0
    for where, name, flags, words in commands():
        objs = [(f,) + obj(f, flags, OUT) for f in files(name, words)]
        broken = ['%s: %s' % (f, e) for f, o, e in objs if e]
        need, have, weak, twice = set(), {}, set(), []
        for f, o, e in objs:
            if o:
                need |= symbols(o)[0]; weak |= symbols(o)[2]
                for s in symbols(o)[1]:
                    if s in have: twice.append('%s (%s, %s)' % (s, have[s], f))
                    have[s] = f
        missing = {}
        for s in need - set(have) - weak:
            if s in own: missing.setdefault(own[s], []).append(s)
        if broken or missing or twice:
            bad += 1
            print('BAD   %-18s %s   %s' % (name, where, flags))
            for b in broken: print('        ' + b)
            for m, s in sorted(missing.items()): print('        needs %s: %s' % (m, ' '.join(sorted(s)[:6])))
            for t in twice[:6]: print('        twice: ' + t)
        else: print('ok    %-18s %s   %s' % (name, where, flags))
    names = {c[1] for c in commands()}
    for t in sorted(glob.glob('test/t_*.s')):
        if t[7:-2] not in names and t[7:-2] not in OWN: print('none  %-18s has no command' % t[7:-2])
    return bad


def run(names):
    tree = OUT + '/tree'
    shutil.rmtree(tree, ignore_errors=True); os.makedirs(tree)
    for d in ('src', 'test', 'tools', 'docs'): shutil.copytree(d, tree + '/' + d, copy_function=shutil.copy2)
    for f in ('Makefile', 'README.md', 'PORTING.md'): shutil.copy2(f, tree)
    os.symlink(ROOT + '/build', tree + '/build'); os.symlink(ROOT + '/reference', tree + '/reference')
    os.chdir(tree); bad, t0 = 0, time.time()
    os.makedirs(OUT + '/log', exist_ok=True); os.makedirs(OUT + '/bin', exist_ok=True)
    for i, (where, name, flags, words) in enumerate(commands()):
        if names and name not in names: continue
        label = '%-18s %s' % (name, ' '.join(re.findall(r'(\w+)=1', flags)))
        if name in SKIP and not names: print('skip  %s: %s' % (label, SKIP[name])); continue
        exe, log = '%s/bin/%s_%d' % (OUT, name, i), '%s/log/%s_%d.txt' % (OUT, name, i)
        os.makedirs('build/t_' + name, exist_ok=True)           # before assembling: some of it is included
        ready = subprocess.run(BEFORE[name], shell=True, stdout=subprocess.DEVNULL).returncode if name in BEFORE else 0
        objs = [obj(f, flags, OUT + '/tree_o') for f in files(name, words)]
        err = [e for o, e in objs if e]
        if not err:
            r = subprocess.run(['clang', '-arch', 'arm64', *[o for o, _ in objs], '-o', exe, *LIBS], capture_output=True, text=True)
            err = [l for l in r.stderr.split('\n') if 'rror' in l or 'ld:' in l or '"_' in l or 'duplicate' in l][:4] if r.returncode else []
        if err: bad += 1; print('LINK  %s %s\n        %s' % (label, where, '\n        '.join(err)), flush=True); continue
        t, env = time.time(), dict(os.environ, MCASM_MINECRAFT_DIR=MC) if name.startswith(('ent', 'hand')) else None
        with open(log, 'w') as f:
            try: code = ready or subprocess.run([exe], stdout=f, stderr=f, stdin=subprocess.DEVNULL, env=env, timeout=LIMIT).returncode
            except subprocess.TimeoutExpired: code = 'no end in %d s' % LIMIT
        text = open(log, errors='replace').read()
        fails = [l for l in text.split('\n') if 'FAIL' in l]
        skipped = [l for l in text.split('\n') if 'SKIP' in l]
        good = code == 0 and not fails
        bad += not good
        last = ([l for l in text.split('\n') if 'failures' in l] or ['exit %s' % code])[-1]
        print('%s  %s %5.1f s  %s%s' % ('ok  ' if good else 'FAIL', label, time.time() - t, last.strip(), '' if code == 0 else '  exit %s' % code), flush=True)
        for l in fails[:6] + skipped[:3]: print('        ' + l[:200], flush=True)
        if not good and not fails: print('        ' + '\n        '.join(text.strip().split('\n')[-4:])[:600], flush=True)
        if os.path.exists(exe): os.unlink(exe)
    os.chdir(ROOT)
    for name, line in OWN.items():
        if names and name not in names: continue
        t, log = time.time(), '%s/log/%s_own.txt' % (OUT, name)
        if name in BEFORE: subprocess.run(BEFORE[name], shell=True, stdout=subprocess.DEVNULL)
        with open(log, 'w') as f:
            try: code = subprocess.run(line, shell=True, stdout=f, stderr=f, stdin=subprocess.DEVNULL, timeout=LIMIT).returncode
            except subprocess.TimeoutExpired: code = 'no end in %d s' % LIMIT
        text = open(log, errors='replace').read()
        fails = [l for l in text.split('\n') if re.search(r'FAIL|panic|error:|rror ', l)]
        bad += bool(code or fails)
        print('%s  %-18s %5.1f s  %s' % ('FAIL' if code or fails else 'ok  ', name + ' own', time.time() - t, 'exit %s' % code), flush=True)
        for l in fails[:6] or text.strip().split('\n')[-2:]: print('        ' + l[:200], flush=True)
    print('%s, %d s' % ('all passed' if not bad else '%d not passed' % bad, time.time() - t0))
    return bad


if __name__ == '__main__':
    os.chdir(ROOT); os.makedirs(OUT, exist_ok=True)
    sys.exit(1 if (run(sys.argv[2:]) if sys.argv[1:2] == ['run'] else check()) else 0)
