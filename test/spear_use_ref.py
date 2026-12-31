#!/usr/bin/env python3
"""The numbers test/t_spear.s expects: the table of spears read out of Horizon's spear.rs and enchant_effects.rs look_impulse
written down a second time. usage: python3 -I test/spear_use_ref.py OUT.inc; exit 3 without Horizon's source"""
import math, os, re, struct, sys
f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]
b32 = lambda x: struct.unpack('<I', struct.pack('<f', x))[0]
d64 = lambda x: struct.unpack('<Q', struct.pack('<d', x))[0]
src = 'reference/horizon/crates/horizon-client/src/spear.rs'
if not os.path.exists(src): sys.exit(3)
out = ['R_kinds:']
rows = re.findall(r'"minecraft:(\w+)_spear" => \(([^=]*)\),\n', open(src).read())
assert [r[0] for r in rows] == ['wooden', 'stone', 'copper', 'iron', 'golden', 'diamond', 'netherite']
ticks = lambda s: int(f32(f32(s) * f32(20.0)))
for _, r in rows:                           # KN's order: delay, multiplier, then time and speed of each condition
    v = [float(x) for x in re.findall(r'[\d.]+', r)]
    k = [ticks(v[2]), b32(v[1])]
    for t, s in zip(v[3::2], v[4::2]): k += [ticks(t), b32(s)]
    out.append('.long ' + ', '.join(map(str, k)))
def cos_from_sin(s, angle):
    c = f32(math.sqrt(f32(1.0 - f32(s * s)))); pi = f32(math.pi); tau = f32(2 * math.pi)
    a = f32(angle + f32(math.pi / 2)); b = f32(a - f32(int(f32(a / tau)) * tau))
    if b < 0: b = f32(b + tau)
    return -c if b >= pi else c
def impulse(yaw, pitch, d, scale, mag):
    rad = f32(f32(math.pi) / f32(180.0)); m = lambda a, b: f32(a * b)
    hy = m(m(-yaw, rad), .5); hx = m(m(pitch, rad), .5)
    sy, sx = f32(math.sin(hy)), f32(math.sin(hx)); cy, cx = cos_from_sin(sy, hy), cos_from_sin(sx, hx)
    x, y, z, w = m(cy, sx), m(sy, cx), m(-sy, sx), m(cy, cx)
    two = lambda v: f32(2.0 * v); a = lambda p, q: f32(p + q); s = lambda p, q: f32(p - q)
    M = [[s(1, two(a(m(y,y), m(z,z)))), two(s(m(x,y), m(z,w))), two(a(m(x,z), m(y,w)))],
         [two(a(m(x,y), m(z,w))), s(1, two(a(m(x,x), m(z,z)))), two(s(m(y,z), m(x,w)))],
         [two(s(m(x,z), m(y,w))), two(a(m(y,z), m(x,w))), s(1, two(a(m(x,x), m(y,y))))]]
    return [(r[0] * d[0] + r[1] * d[1] + r[2] * d[2]) * k * mag for r, k in zip(M, scale)]
looks = [(37.5, -12.25), (0.0, 0.0), (-170.0, 80.0), (300.0, 33.0)]
out += ['.p2align 3', '.set R_looks_N, %d' % len(looks), 'R_looks:']
for yaw, pitch in looks:                    # any direction and scale: the function takes them
    v = impulse(yaw, pitch, (.25, -.5, 1.0), (1.0, .5, 2.0), .75)
    out += ['.long %d, %d' % (b32(yaw), b32(pitch)), '.quad ' + ', '.join('0x%x' % d64(x) for x in v)]
open(sys.argv[1], 'w').write('\n'.join(out) + '\n')
