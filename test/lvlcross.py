#!/usr/bin/env python3
"""The player goes from one level to the other without a loading screen, a hundred times there and back (_dim_look and _dim_swap in dimension.s).
usage: lvlcross.py T_LVLLOAD     the program of `test/lvljobs.sh OBJECTS lvlload`, from the folder with build/pack. Works in build/t_lvlload; seconds
From the same explored world one run stays and one goes, and both change the same blocks in both levels and save meanwhile. Then what is in
both levels has to be equal, blocks, light, meshes and all that lives there, in memory, read again from the disk, and in the files."""
import hashlib, os, re, shutil, subprocess, sys
b = os.path.abspath(sys.argv[1]); d = 'build/t_lvlload'; w = d + '/w'; bad = 0

def run(mode):
    r = subprocess.run([b], env={**os.environ, 'LVLMODE': str(mode)}, capture_output=True, text=True, timeout=120)
    ok = r.returncode == 0 and ': 0 failures' in r.stdout
    if not ok: print('mode', mode, 'FAILS', r.returncode, r.stdout[-1500:], r.stderr[-500:])
    return ok, [l for l in r.stdout.splitlines() if re.match('level|player|slowest|second', l)]

def files():
    """what the disk has: all of it but for the free space of region files and when their chunks were written"""
    import zlib, struct
    out = {}
    for p, _, fs in os.walk(w):
        for f in fs:
            n = os.path.join(p, f); a = open(n, 'rb').read()
            if f.endswith('.mca'):
                h = {}
                for i in range(1024):
                    o = struct.unpack('>I', a[4*i:4*i+4])[0]
                    if o:
                        q = (o >> 8) * 4096; k = struct.unpack('>I', a[q:q+4])[0]; z = a[q+5:q+4+k]
                        h[i] = hashlib.md5(zlib.decompress(z) if a[q+4] == 2 else z).hexdigest()
                out[os.path.relpath(n, w)] = h
            else: out[os.path.relpath(n, w)] = hashlib.md5(a).hexdigest()
    return out

shutil.rmtree(d + '/base', ignore_errors=True)
for m in (1, 6): bad += not run(m)[0]
shutil.copytree(w, d + '/base')
got = {}
for m in (7, 8, 9):
    shutil.rmtree(w); shutil.copytree(d + '/base', w)
    ok, lines = run(m); bad += not ok; got[m] = (lines, files())
for l in got[8][0]: print(' ', l)
strip = lambda ls: [re.sub(' in [01]$', '', l) for l in ls if l[0] in 'lp']
if len(strip(got[7][0])) != 6 or strip(got[7][0]) != strip(got[8][0]):
    bad += 1; print('the levels differ\n  stayed ' + '\n         '.join(got[7][0]) + '\n  went   ' + '\n         '.join(got[8][0]))
f, g = got[7][1], got[8][1]
for n in sorted(f.keys() | g.keys()):
    if f.get(n) != g.get(n):
        k = [i for i in range(1024) if f.get(n, {}).get(i) != g.get(n, {}).get(i)] if n.endswith('.mca') else ''
        print('file differs:', n, k[:20])
        bad += not n.endswith(('level.dat', 'session.lock'))
shutil.rmtree(d + '/base')
print('lvlcross:', bad, 'failures'); sys.exit(bad > 0)
