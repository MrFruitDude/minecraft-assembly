# Expected numbers for test/t_enttag.s, from the formulas of reference/horizon: names.rs (name_tag_camera_basis,
# styled_name_tag_quads_into, name_tag_at), hud.rs name_tag, shadows.rs shadow. Nothing of the game is read.
#   python3 -I test/tag_ref.py > build/t_enttag/rows.inc
from math import sin, cos, radians, floor
def f(v): return ', '.join('%.6f' % x for x in v)
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def unit(a): n = sum(x*x for x in a)**.5; return [x/n for x in a]
def tag(yaw, pitch, pos, height, sneak, score):
    o = [pos[0], pos[1] + (1.5 if sneak else height) + .5 + (9*1.15*.025 if score else 0), pos[2]]
    v = plate(yaw, pitch, o)
    print('    .float', f([yaw, pitch] + pos + [height])); print('    .long', '%d, %d' % (sneak, score)); print('    .float', f(v))
def plate(yaw, pitch, o):
    y, p = radians(yaw), radians(pitch)
    fw = [-sin(y)*cos(p), -sin(p), cos(y)*cos(p)]
    right = unit(cross(fw, [0, 1, 0])); up = unit(cross(right, fw))
    at = lambda x, y, b=0: [o[i] + right[i]*.025*x - up[i]*.025*y + fw[i]*.002*b for i in range(3)]
    # "Hi" is 8 wide with the gap behind it: x = -4, the plate from -5 to 4 and from -1 to 9
    return at(-5, -1, 1) + at(4, 9, 1) + at(-4, 0) + at(2, 0)
STEP = ((0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0))    # down up north south west east
def frame(yaw, pitch, pos, face):       # names.rs: the plate of an item frame, from the middle of its box
    s = STEP[face]; o = [pos[0] + s[0]*.3, pos[1] + .75, pos[2] + s[2]*.3]
    print('    .float', f([yaw, pitch] + pos)); print('    .long', face); print('    .float', f(plate(yaw, pitch, o)))
print('tag_rows:')
for r in ((0, 0, [0, -1, 6], 1.8, 0, 0), (35, 20, [-4, -3, 5.5], 1.8, 0, 1), (200, -40, [2, 1, -5], .9, 0, 0),
          (-75, 10, [9, -1.5, 2], 1.8, 1, 0), (90, 60, [-2, -6, .25], 1.8, 1, 1)): tag(*r)
print('tag_rows_end:')
print('frame_rows:')
for r in ((0, 0, [0, -1, 6], 2), (180, 20, [1, -.5, -5], 3), (35, -10, [-4, 2, 5.5], 4), (-75, 10, [6, -1.5, 2], 5), (20, 50, [-1, -4, 3], 1), (10, -60, [0, 5, 2], 0)): frame(*r)
print('frame_rows_end:')
def world(x, y, z):   # 1 a full block, 2 a barrier
    if y < 0: return 2 if x == -3 else 1
    return int(y == 0 and x >= 2)
def light(z): return (2, 0) if z < 0 else (3, 9) if z >= 20 else (15, 0)
def shadow(name, pos, radius, strength, baby, d0, darken, ambient):
    cam = (0, 6, 0); out = []
    power = (1 - sum((a - b)**2 for a, b in zip(pos, cam))/256)*strength
    deep = min(power/.5 - 1, radius); px, py, pz = pos
    if power > 0:
        for z in range(floor(pz - radius), floor(pz + radius) + 1):
            for x in range(floor(px - radius), floor(px + radius) + 1):
                for y in range(floor(py - deep), floor(py) + 2):
                    if world(x, y - 1, z) != 1 or y > py + 1e-6: continue
                    sky, block = light(z); raw = max(sky - darken, block)
                    if raw <= 3: continue
                    v = raw/15; b = v/(4 - 3*v); b += (1 - b)*ambient
                    a = int(min(max((power - (py - y)*.5)*.5*b, 0), 1)*255)
                    x0, x1, z0, z1 = max(x, px - radius), min(x + 1, px + radius), max(z, pz - radius), min(z + 1, pz + radius)
                    if a == 0 or x1 <= x0 or z1 <= z0: continue
                    uv = lambda w, m: min(max(-(w - m)/2/radius + .5, 0), .9999)
                    out.append([x0, y - 6, z0, uv(x0, px), uv(z0, pz), x1, y - 6, z1, uv(x1, px), uv(z1, pz), a])
    print('    .p2align 3'); print('    .quad Lsn_%s' % name); print('    .float', f(pos)); print('    .long %d, %d, %d' % (baby, d0, darken))
    print('    .float %.6f' % ambient); print('    .long %d' % len(out))
    for q in out: print('    .float', f(q))
print('shade_rows:')
for r in (('item', (.5, .25, 4.5), .15, .75, 0, 0, 0, 0), ('pig', (.3, 0, 5.2), .7, 1, 0, 0, 0, 0), ('pig', (.3, 0, 5.2), .35, 1, 1, 0, 0, 0),
          ('player', (1.9, 1, 3.5), .5, 1, 0, 0, 4, 0), ('slime', (-2.5, .5, 6.9), 1, 1, 0, 4, 11, .1), ('player', (.5, 0, 20.5), .5, 1, 0, 0, 0, 0),
          ('zombie', (.5, 0, .2), .5, 1, 0, 0, 0, 0), ('pufferfish', (.5, .4, 12.5), .3, 1, 0, 2, 0, 0), ('oak_boat', (4.5, 1, 9.5), .8, 1, 0, 0, 0, 0),
          ('villager', (.5, 0, 9.5), .125, 1, 1, 0, 0, 0), ('arrow', (.5, 0, 4.5), 0, 1, 0, 0, 0, 0)): shadow(*r)
print('shade_rows_end:')
