#!/usr/bin/env python3
"""Do two builds save the same? Every file of a world is compared by what is in it: NBT for .mca and .dat, else its bytes. Time and chance are the same
for both (test/fixed.s), and so is what happens. usage: set_same.py OLD NEW FIXED WORK     from the folder with build/pack; programs of test/setjobs.sh
Chance on other threads and the number of frames until everything is loaded are not the same, so these are left out (LOOSE): what the
generator's animals are like, how long he has not slept, which chunks it has begun, where within a block's length a thing that
was thrown lies, and which save before the last one the .dat_old are of (that they are there is compared). Blocks, chests, things on the ground, the player and level.dat are all compared.
Old and old have to be the same too, or the test says nothing; and a world with one thing changed must not be."""
import gzip, os, re, shutil, struct, subprocess, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nbtfile
def region(b):
    r = {}
    for i in range(min(1024, len(b) // 4)):
        o, = struct.unpack_from('>I', b, 4 * i)
        if o: p = (o >> 8) * 4096; k, kind = struct.unpack_from('>IB', b, p); q = b[p + 5:p + 4 + k]; r['chunk %d %d' % (i % 32, i // 32)] = nbtfile.read({1: bytes, 2: zlib.decompress, 3: bytes}.get(kind, gzip.decompress)(q))
    return r
def content(p):
    b = open(p, 'rb').read()
    if p.endswith('.mca'): return region(b)
    if b[:2] == b'\x1f\x8b': return nbtfile.read(gzip.decompress(b))
    return b
def world(w): return {os.path.relpath(os.path.join(d, f), w): content(os.path.join(d, f)) for d, _, fs in os.walk(w) for f in fs}
LOOSE = re.compile(r'/entities/.*/Entities\[\d+\]/(LeftHanded|equipment|attributes\[\d+\]/(base|modifiers))|/horizon_asm:time_since_rest:|/horizon_asm_unfinished\.bin:|\.dat_old/|\(near\)$')
def near(a, b, at): return '/entities/' in at and '/Pos[' in at and type(a) is tuple and type(b) is tuple and a[0] == b[0] == 'd' and abs(a[1] - b[1]) < 1
def differ(a, b, at=''):
    """-> places that are not the same"""
    if type(a) is tuple and type(b) is tuple and a[0] == b[0] and a[0] in 'LC': a, b = a[1], b[1]
    if type(a) is dict and type(b) is dict:
        for k in sorted(a.keys() | b.keys()):
            if k not in a or k not in b: yield '%s/%s only in the %s' % (at, k, 'first' if k in a else 'second')
            else: yield from differ(a[k], b[k], at + '/' + k)
    elif type(a) is list and type(b) is list and len(a) == len(b) and a != b:
        if sorted(map(repr, a)) == sorted(map(repr, b)): yield at + ': another order'
        else:
            for i, (x, y) in enumerate(zip(a, b)): yield from differ(x, y, '%s[%d]' % (at, i))
    elif a != b: yield '%s: %.60r and %.60r%s' % (at, a, b, ' (near)' if near(a, b, at) else '')
def files(w): return sorted(os.path.relpath(os.path.join(d, f), w) for d, _, fs in os.walk(w) for f in fs)
def change(w):
    """One thing in one chest is another number"""
    for d, _, fs in os.walk(w):
        for f in fs:
            if f == 'level.dat': p = os.path.join(d, f); r = nbtfile.read(gzip.decompress(open(p, 'rb').read())); r['Data'][1]['Time'] = ('l', r['Data'][1]['Time'][1] + 1); open(p, 'wb').write(gzip.compress(nbtfile.write(r))); return
if __name__ == '__main__':
    OLD, NEW, FIXED, WORK = map(os.path.abspath, sys.argv[1:5]); bad = 0
    def make(prog, name, seed):
        w = os.path.join(WORK, name); shutil.rmtree(w, ignore_errors=True); e = {k: v for k, v in os.environ.items() if not k.startswith(('MCASM', 'SET', 'DIM'))}
        e.update(SETDIR=w, MCASM_HOME=WORK + '/home', SETSEED=str(seed), SETMOVES='600', SETSETS='1000000', DYLD_INSERT_LIBRARIES=FIXED)
        for mode in '12':
            r = subprocess.run([prog], env=dict(e, SETMODE=mode), capture_output=True, timeout=200)
            if r.returncode: print('FAIL %s mode %s: exit %d' % (name, mode, r.returncode), r.stdout[-300:], r.stderr[-300:]); return None
        return w
    for seed in (1, 2, 3):
        a, b, c, d = make(OLD, 'old1', seed), make(OLD, 'old2', seed), make(NEW, 'new1', seed), make(NEW, 'new2', seed)
        if None in (a, b, c, d): bad += 1; continue
        A, B, X, Y = map(world, (a, b, c, d))
        for what, p, q in (('old and old', A, B), ('new and new', X, Y), ('old and new', A, X), ('old and new, the others', B, Y)):
            v = list(differ(p, q)); loose = [x for x in v if LOOSE.search(x)]; v = [x for x in v if x not in loose]; print('%s  seed %d, %s: %d files, %d chunks, %d places differ; %d of those left out' % ('FAIL' if v else 'ok  ', seed, what, len(p), sum(len(x) for k, x in p.items() if k.endswith('.mca')), len(v), len(loose))); bad += bool(v)
            for x in v[:12]: print('        ' + x)
        change(c); v = [x for x in differ(A, world(c)) if '/level.dat/' in x]; print('%s  seed %d, one number changed is noticed' % ('ok  ' if v else 'FAIL', seed)); bad += not v
    print('%d failures' % bad); sys.exit(bool(bad))
