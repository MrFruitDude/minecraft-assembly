"""Distant terrain must leave the full chunks alone: the ground near the camera looks the same with MCASM_LOD on and off.
usage: E2E_BIN=<test build> e2e_farnear.py OUTDIR [WORLD to copy]     exit 0 when every check passed. About ten seconds
Found 2026-12-29: _stream_meshed read the table of chunks at its old place, saw none, and far tiles covered everything."""
import os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
OUT = os.path.abspath(sys.argv[1]); shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); got = {}; bad = 0
for k in ('MCASM_LOD', 'MCASM_LOD_WAIT', 'MCASM_WORMHOLES'): os.environ.pop(k, None)
for name, env in (('off', {}), ('on', {'MCASM_LOD': '256', 'MCASM_LOD_WAIT': '1'})):
    os.environ.update(env); w = os.path.join(OUT, name + '-world')
    if len(sys.argv) > 2: shutil.copytree(sys.argv[2], w)
    G = Game(OUT, w, '--seed', '1234', '--radius', '8', '--creative', '--no-audio', name=name, size=(640, 360))
    for c in ('spawning 0', 'fly 1', 'time 6000', 'chat /tp @s 1500 250 1500'): G.send(c)
    G.ready(); G.wait(80); shots = []
    for yaw in (0, 90, 180, 270):                               # down at the ground: only full chunks in view
        G.look(yaw, 65); G.wait(2); s = G.shot('p'); shots.append(s); write_png(os.path.join(OUT, '%s-%d.png' % (name, yaw)), *s)
    got[name] = shots
    if G.quit(): bad += 1; print('FAIL  %s does not end well' % name)
for i, (a, b) in enumerate(zip(got['off'], got['on'])):
    w, h, p = a; q = b[2]; n = len(p) // (w * h); far = sum(any(abs(p[k + c] - q[k + c]) > 12 for c in range(3)) for y in range(h // 6, h * 3 // 4) for k in range(y * w * n, y * w * n + w * n, n))
    total = w * (h * 3 // 4 - h // 6); ok = far <= total * .0005; bad += not ok
    print('%s  view %d: %.2f %% of the ground differs' % ('ok  ' if ok else 'FAIL', i, 100 * far / total))
sys.exit(bad > 0)
