"""For the tests of dimensions: the test build on a pipe, several commands in one call, and the records of saved chunks."""
import glob, gzip, os, shutil, struct, subprocess, sys, time, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import ROOT, require_game_slot
from nbtfile import read, write

bad = []


def check(ok, what, *seen):
    print('%s  %s' % ('ok  ' if ok else 'FAIL', what), *(() if ok else ('  seen:',) + seen), flush=True)
    if not ok: bad.append(what)


def done(out):
    """The end of a test. Its worlds go when everything has passed"""
    if not bad: shutil.rmtree(out, ignore_errors=True)
    print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))


class Game:
    """g('line', 'line') sends commands of the test build (main.s, "scripts") and returns what they printed. Both dimensions are open"""
    def __init__(self, out, world, seed=None, radius=3, **env):
        require_game_slot()
        args = [os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/minecraft-asm-harness'), '--offscreen', '160x90', '--radius', str(radius),
                '--script', '/dev/stdin', '--world', world, '--no-audio'] + (['--seed', str(seed), '--creative'] if seed else [])
        self.p = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1, cwd=ROOT,
                                  env=dict(os.environ, MCASM_HOME=os.path.join(out, 'home'), DIM_OPEN='1', **env))
        self.log, self.hp = [], ''

    def __call__(self, *lines):
        out = []
        for line in lines:
            try: self.p.stdin.write(line + '\nhealth\n'); self.p.stdin.flush()
            except BrokenPipeError: return out
            while True:
                o = self.p.stdout.readline()
                if not o: self.p.wait(); return out          # it has ended: end() says how
                self.log.append(o); self.hp = o
                if o.startswith('health'): break
                out.append(o.strip())
        return out

    def number(self, line, word): return [float(v) for v in [o for o in self(line) if o.startswith(word)][0].split()[1:4]]
    def pos(self): return self.number('pos', 'pos')
    def at(self, x, y, z): return int([o for o in self('state %d %d %d' % (x, y, z)) if o.startswith('state')][0].split()[1])
    def put(self, x, y, z, what): self('chat /setblock %d %d %d minecraft:%s' % (x, y, z, what)); return self.at(x, y, z)
    def go(self, dim, x, y, z): return self('chat /execute in minecraft:%s run tp @s %s %s %s' % (dim, x, y, z), 'ready')
    def ents(self, kind): return [o for o in self('ents') if 'minecraft:%s ' % kind in o]
    def end(self):
        if self.p.poll() is None: self.p.stdin.close(); self.p.stdout.read(); self.p.wait()
        return self.p.returncode


def records(world, dim):
    """{(x, z): (file, place in it, record)} of the saved chunks"""
    out = {}
    for f in glob.glob(world + '/dimensions/minecraft/%s/region/*.mca' % dim):
        b = open(f, 'rb').read()
        for i in range(1024):
            o, = struct.unpack_from('>I', b, 4 * i)
            if not o: continue
            p = (o >> 8) * 4096; n, kind = struct.unpack_from('>IB', b, p); data = b[p + 5:p + 4 + n]
            c = read(zlib.decompress(data) if kind == 2 else gzip.decompress(data)); out[c['xPos'][1], c['zPos'][1]] = f, i, c
    return out


def put_record(f, i, c):
    """at the end of the file"""
    d = zlib.compress(write(c)); d = struct.pack('>IB', len(d) + 1, 2) + d; n = -(-len(d) // 4096)
    b = bytearray(open(f, 'rb').read()); b += bytes(-len(b) % 4096); struct.pack_into('>I', b, 4 * i, (len(b) // 4096) << 8 | n)
    open(f, 'wb').write(bytes(b) + d + bytes(n * 4096 - len(d)))


def player(world): return read(gzip.open(glob.glob(world + '/players/data/*.dat')[0]).read())
