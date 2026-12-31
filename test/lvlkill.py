"""A world with two loaded levels dies in the middle of saving both; after that nothing may be doubled, missing or closed, and the animals of
both levels are of the same moment: one batch. Nor may anybody who goes from one to the other be there twice or not at all. Dies at some time, then at every single step of writing.
usage: lvlkill.py T_LVLLOAD [HOW MANY]     from the folder with build/pack; works in build/t_lvlload. Each try takes about a second"""
import os, re, shutil, subprocess, sys
b = os.path.abspath(sys.argv[1]); n = int(sys.argv[2]) if len(sys.argv) > 2 else 24; W = 'build/t_lvlload/w'; os.makedirs('build/t_lvlload', exist_ok=True)
def run(mode, kill=0, step=0):
    r = subprocess.run([b], env=dict(os.environ, LVLMODE=str(mode), LVLKILL=str(kill), LVLSTEP=str(step)), capture_output=True, text=True); return r.returncode, r.stdout + r.stderr
r = run(1); assert r[0] == 0, r
shutil.rmtree('build/t_lvlload/base', ignore_errors=True); shutil.copytree(W, 'build/t_lvlload/base')
bad = died = 0; seen = {}; k = -1; ended = False
while k < n or not ended:
    k += 1; step = max(0, k - n)
    shutil.rmtree(W); shutil.copytree('build/t_lvlload/base', W)
    t = 0 if k >= n else int(300 * 1.35 ** (k % 16)) + 137 * k          # from 0.3 to 30 ms; the last one lives
    c, o = run(2, t, step); died += c in (-14, -9); ended = step and not c
    if c not in (0, -14, -9): bad += 1; print('try', k, 'ended with', c, o[-300:])
    c, o = run(3); m = re.search(r'pigs (\d+) striders (\d+) blocks (\d+) (\d+)', o)
    if c or not m: bad += 1; print('try', k, 'does not open:', c, o[-300:]); continue
    v = tuple(map(int, m.groups())); seen[v] = seen.get(v, 0) + 1
    if v[:2] not in ((1, 1), (2, 2)) or ((k == n or ended) and (v[:2] != (2, 2) or not v[2] or not v[3])): bad += 1; print('try', k, 'after', t, 'us or', step, 'steps:', v)
# the second part: the two animals change places all the time. Each is always in one dimension or on the way
died2 = 0; seen2 = {}
for k in range(n + n // 2):
    shutil.rmtree(W); shutil.copytree('build/t_lvlload/base', W)
    step = (k - n) * 5 + 1 if k >= n else 0; t = 0 if step else 1500 + 137 * k + int(3000 * (k % 8)) + k // 8 * 911
    c, o = run(4, t, step); died2 += c in (-14, -9)
    if c not in (0, -14, -9): bad += 1; print('way', k, 'ended with', c, o[-300:])
    c, o = run(5); m = re.search(r'home (\d+) nether (\d+) way (\d+)', o)
    if c or not m: bad += 1; print('way', k, 'does not open:', c, o[-300:]); continue
    v = tuple(map(int, m.groups())); seen2[v] = seen2.get(v, 0) + 1
    if sum(v) != 2: bad += 1; print('way', k, 'after', t, 'us or', step, 'steps:', v)
if len(seen2) < 2 or not died2: bad += 1; print('nobody was caught on the way')
print('lvlkill, on the way: %d died; home, nether, way:' % died2, seen2)
print('lvlkill: %d died while saving, %d of them at a step, %d failures; pigs, striders, blocks:' % (died, k - n - 1, bad), seen); sys.exit(bool(bad))
