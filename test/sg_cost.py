"""What a new chunk costs, step by step, in our game and in Horizon. Measures only. For docs/OPTIMISE.md.
usage: sg_cost.py asm|horizon time|steps [RUNS=3] [RADIUS=12]     E2E_BIN=... picks our build
The same in both: a new world, seed 1234, creative, off-screen 960x540; wait for the full view; teleport to 3000 150 3000 where nothing
was made yet; wait for the full view again. `time`: wall and CPU time of both halves (proc_pid_rusage), the physical footprint after each,
its peak, and 25 s later (`rest`, last run only). `steps`: the second half under macOS `sample` (1 ms); the stack of every running thread counts for the step whose code is
nearest above it; times are its share of the CPU time of the same half. Horizon: the release in build/bench, driven by its own
perf_bench.py, whose rule for "loaded" is used as it is (it needs 1 s of quiet and gives the moment when the quiet began)."""
import bisect, collections, ctypes, glob, json, os, re, shutil, statistics, subprocess, sys, tempfile, threading, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path[:0] = [os.path.join(ROOT, 'test'), os.path.join(ROOT, 'bench')]
GAME, WHAT = sys.argv[1:3]
RUNS = int(sys.argv[3]) if len(sys.argv) > 3 else 3
RADIUS = int(sys.argv[4]) if len(sys.argv) > 4 else 12
AT = 3000, 150, 3000
libc = ctypes.CDLL(None)
class TB(ctypes.Structure): _fields_ = [('n', ctypes.c_uint32), ('d', ctypes.c_uint32)]
tb = TB(); libc.mach_timebase_info(ctypes.byref(tb))


def usage(pid):
    """CPU seconds, footprint in MB and the highest so far. <sys/resource.h> rusage_info_v4"""
    b = (ctypes.c_uint64 * 64)()
    if libc.proc_pid_rusage(pid, 4, b): raise SystemExit('the game is gone')
    return (b[2] + b[3]) * tb.n / tb.d / 1e9, b[9] / 2**20, b[30] / 2**20


# ---- which code belongs to which step
MODS = {'structures': 'structure template jigsaw pieces', 'carvers': 'carver', 'surface': 'surface', 'features': 'decorate feat_eval feat_surv feat_pset '
        'feat_misc feat_tree feat_tdec feat_leaf feat_cave feat_nether feat_ore feat_end', 'light': 'light', 'meshing': 'mesher',
        'saving': 'save entsave entworld', 'terrain': 'vterrain density climate', 'hand-over': 'stream world'}
def ours(text, exe=None, objs=None):
    """line of `sample` -> (function, step), by address: `sample` names nothing in the game, whose symbol table holds 289,000 constants.
    Every object lies in one piece (no .subsections_via_symbols), so its place follows from any of its global functions."""
    exe = exe or os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/round/game'); objs = objs or os.environ.get('SG_OBJS') or os.path.join(ROOT, 'build/round/good')
    def syms(f, kinds): return [(int(w[0], 16), w[2]) for l in subprocess.run(['nm', f], capture_output=True, text=True, check=True).stdout.split('\n') for w in [l.split()] if len(w) == 3 and w[1] in kinds]
    code = sorted(syms(exe, 'tT')); at = [a for a, _ in code]; glob_ = {n: a for a, n in syms(exe, 'T')}; start = glob_['__mh_execute_header']
    steps = {m: step for step, ms in MODS.items() for m in ms.split()}; mods = []
    for f in glob.glob(os.path.join(objs, '*.o')):
        own = syms(f, 'T'); base = collections.Counter(glob_[n] - a for a, n in own if n in glob_).most_common(1)
        if base and base[0][1] * 2 > len(own): mods.append((base[0][0], os.path.basename(f)[:-2]))      # weak functions may come from elsewhere
    mods.sort(); load, end = (int(x, 16) for x in re.search(r'^ *(0x[0-9a-f]+) - +(0x[0-9a-f]+) +\+?%s ' % re.escape(os.path.basename(exe)), text, re.M).groups())
    def f(name, line):
        a = re.search(r'\[(0x[0-9a-f]+)', line); a = a and int(a[1], 16)
        if not a or not load <= a <= end: return name, None
        a += start - load
        m = bisect.bisect_right(mods, (a, '~')) - 1
        return re.sub('^_', '', code[bisect.bisect_right(at, a) - 1][1]), steps.get(mods[m][1]) if m >= 0 else None
    return f
RUST = [(re.compile(p), s) for p, s in (
    (r'worldgen.*(structure|jigsaw|template)|structure_terrain', 'structures'), (r'worldgen.*(carver|carving|crevasse|\d+cave)', 'carvers'),
    (r'worldgen.*(material_|surface|snow_line)', 'surface'),
    (r'worldgen.*(feature|decorat|placement|tree|vegetation|ore|disk|vines|speleothem|dripstone|spring|bamboo|snow_freeze|state_provider|block_predicate|sculk|fungus|geode|lake|iceberg|column|pile|blob)', 'features'),
    (r'worldgen.*(density|terrain|aquifer|climate|biome|router|noise|generator|chunk_shaper)|horizon_core\d*5noise', 'terrain'),
    (r'\d+light|lighting|sky_light|block_light', 'light'), (r'mesh', 'meshing'), (r'region|chunk_store|chunk_codec|autosave|\d+save', 'saving'))]
def theirs(s, line):
    for p, step in RUST:
        if p.search(s): return s, step
    return s, None
IDLE = re.compile(r'__psynch_cvwait|__psynch_mutexwait|__ulock_wait|semaphore_wait|semaphore_timedwait|mach_msg2?_trap|__workq_kernreturn|__select|^kevent|__semwait|'
                  r'__recvfrom|__accept|^poll$|__poll|swtch_pri|start_wqthread|__sigwait|__read_nocancel|^__fcntl$')      # __fcntl: save.s's write barrier, 0.9 ms of waiting for 0.02 ms of CPU


WITHIN = collections.Counter()      # samples by (step, function), for the largest steps
def shares(text, step_of):
    """sample's call graph -> samples on a CPU by (thread is the main one, step), and the busiest functions without a step"""
    out, other, stack = collections.Counter(), collections.Counter(), []; WITHIN.clear()
    on = False
    def close(depth):
        while stack and stack[-1][0] >= depth:
            d, n, sub, name, step, main = stack.pop()
            if stack: stack[-1][2] += n
            own = n - sub
            if own > 0 and not IDLE.search(name):
                out[(main, step or 'other')] += own
                if not step: other[(main, name)] += own
                else: WITHIN[step, name] += own
    main = False
    for l in text.split('\n'):
        if l.startswith('Call graph:'): on = True; continue
        if l.startswith('Total number in stack'): break
        m = on and re.match(r'^( *[+!:| ]*)(\d+) (.+)$', l)
        if not m: continue
        depth, n, name = len(m[1]), int(m[2]), m[3]
        if name.startswith('Thread_'):
            close(0); main = 'main-thread' in name or 'com.apple.main' in name
            stack.append([depth, n, 0, name, None, main]); continue
        name, own_step = step_of(re.split(r'  \(in | \+ \d', name)[0], l)
        close(depth)
        up = stack[-1][4] if stack else None; step = own_step or up
        if step == 'terrain' and up in ('structures', 'features', 'saving'): step = up      # they ask for heights and biomes
        stack.append([depth, n, 0, name, step, main])
    close(0)
    return out, other


class Sample:
    """`sample` beside the game until stopped"""
    def __init__(self, pid):
        self.f = tempfile.mktemp(suffix='.txt'); self.p = subprocess.Popen(['sample', str(pid), '60', '1', '-mayDie', '-file', self.f], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.p.stdout.readline(); time.sleep(6 if GAME == 'asm' else 25)
        # it says when it begins, but reads the program's symbols first: for Horizon that takes so long that the chunks were done before
    def text(self):
        import signal
        self.p.send_signal(signal.SIGINT); self.p.communicate(timeout=120)
        t = open(self.f, errors='replace').read(); os.unlink(self.f); return t


def full(world):
    """finished chunks in the saved world near the second place"""
    import sg_saves as S
    n = 0
    for f in glob.glob(os.path.join(world, 'dimensions/minecraft/overworld/region/*.mca')):
        x, z = map(int, os.path.basename(f).split('.')[1:3])
        if x * 32 > AT[0] // 16 + 64 or x * 32 + 32 < AT[0] // 16 - 64: continue
        for at in S.places(f):
            c = S.chunk_at(f, at); n += c.get('status', c.get('Status', '')) == 'minecraft:full' and abs(c['xPos'] - AT[0] // 16) < 40
    return n


def run_asm(out):
    from e2e_play import Game
    world = os.path.join(out, 'world'); shutil.rmtree(world, ignore_errors=True)
    t = time.time(); g = Game(out, world, '--seed', '1234', '--creative', '--radius', str(RADIUS), '--no-audio', name='cost')
    g.ready(); r = dict(start_s=time.time() - t); cpu0, r['mb1'], _ = usage(g.p.pid); r['start_cpu'] = cpu0
    s = WHAT == 'steps' and Sample(g.p.pid)
    cpu0 = usage(g.p.pid)[0]; t = time.time()
    g.send('tp %d %d %d' % AT); g.wait(1); g.ready()
    r['view_s'] = time.time() - t; cpu, r['mb2'], r['peak'] = usage(g.p.pid); r['cpu'] = cpu - cpu0
    if s: r['text'] = s.text()
    elif k == RUNS - 1: time.sleep(25); r['rest'] = usage(g.p.pid)[1]
    g.quit(); r['chunks'] = full(world); shutil.rmtree(world); return r


def run_horizon(out):
    import whole
    from pathlib import Path
    pb = whole.perf_bench(); pb.WORK = Path(out); game = Path(out) / 'horizon'; shutil.rmtree(game, ignore_errors=True)
    pb.write_options(game, RADIUS); sock = Path(tempfile.mkdtemp(prefix='sgc')) / 's'
    env = pb.lab.game_env()
    t = time.time(); log = open(os.path.join(out, 'horizon.log'), 'w')
    p = subprocess.Popen([str(whole.RELEASE / 'horizon-client'), '--resources', str(whole.RELEASE / '.local/horizon-client/26.4.1'), '--control-socket', str(sock),
                          '--no-pause', '--weather', 'clear', '--time', '6000', '--width', '480', '--height', '270', '--offscreen'], cwd=game, env=env, stdout=log, stderr=log)
    c = pb.Control(sock)
    try:
        _, at = pb.poll(c, lambda s: s.get('screen') == 'title' and s.get('renderer'), 300)
        r = dict(title_s=at - t); cpu0 = usage(p.pid)[0]; t = time.time(); c('open %s 1234 creative' % pb.WORLD)
        r['start_s'] = pb.wait_loaded(c, lambda q: True, 300, pb.view_chunks(RADIUS)) - t
        cpu, r['mb1'], _ = usage(p.pid); r['start_cpu'] = cpu - cpu0
        time.sleep(1); a, b = usage(p.pid)[0], time.time(); time.sleep(3); idle = (usage(p.pid)[0] - a) / (time.time() - b)     # it renders and ticks all the time
        n = c('status')['generated_chunks']; s = WHAT == 'steps' and Sample(p.pid); cpu0 = usage(p.pid)[0]; t = time.time()
        c('tp %d %d %d' % AT); c('fly {0} {1} {2} {0} {1} {2} 0.1 20'.format(*AT))
        done = pb.wait_loaded(c, lambda q: sum((a - b) ** 2 for a, b in zip(q, AT)) < 4, 300, pb.view_chunks(RADIUS))
        now = time.time(); cpu, r['mb2'], r['peak'] = usage(p.pid)
        r['view_s'] = done - t; r['cpu_all'] = cpu - cpu0; r['idle_cpu_per_s'] = idle; r['cpu'] = cpu - cpu0 - idle * (now - t)
        if s: r['text'] = s.text()
        elif k == RUNS - 1: time.sleep(25); r['rest'] = usage(p.pid)[1]
        r['chunks'] = c('status')['generated_chunks'] - n
        c('quit', timeout=60)
    finally:
        pb.stop(p); log.close(); shutil.rmtree(sock.parent, ignore_errors=True); shutil.rmtree(game, ignore_errors=True)
    return r


OUT = os.path.join(ROOT, 'build/t_sg/cost'); os.makedirs(OUT, exist_ok=True)
rs = []
for k in range(RUNS):
    r = (run_asm if GAME == 'asm' else run_horizon)(OUT); text = r.pop('text', None); rs.append(r)
    print(GAME, json.dumps({a: round(b, 3) for a, b in r.items()}), flush=True)
    if text:
        by, other = shares(text, ours(text) if GAME == 'asm' else theirs); total = sum(by.values()); all_ = r.get('cpu_all', r['cpu'])
        open(os.path.join(OUT, '%s_%d.txt' % (GAME, k)), 'w').write(text)       # to look closer
        print('   %d samples on a CPU for %.0f ms of CPU time' % (total, 1000 * all_))
        if GAME != 'asm': print('   the samples also cover the 25 s before, in which it only draws: shares of the steps against each other, no times')
        for (main, step), n in by.most_common(14):
            print('   %-6s %-26s %5.1f %%' % ('main' if main else 'worker', step, 100 * n / total) + ('  %7.3f ms a chunk' % (1000 * all_ * n / total / r['chunks']) if GAME == 'asm' else ''))
        for step in [k for k, _ in sum((collections.Counter({st: n}) for (_, st), n in by.items() if st != 'other'), collections.Counter()).most_common(3)]:
            print('   in %s:' % step, ', '.join('%s %.1f%%' % (n[-40:], 100 * v / total) for (st, n), v in WITHIN.most_common(400) if st == step and v * 100 > total))
        print('   without a step:', ', '.join('%s%s %.1f%%' % ('main ' if m else '', s[-60:], 100 * n / total) for (m, s), n in other.most_common(12)), flush=True)
if WHAT == 'time' and RUNS > 1:
    print('%s radius %d, median (lowest to highest) of %d: ' % (GAME, RADIUS, RUNS) + ', '.join('%s %.3f (%.3f to %.3f)' % (k, statistics.median(v), min(v), max(v)) for k in rs[-1] for v in [[r[k] for r in rs if k in r]]))
