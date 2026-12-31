"""Rows for test/t_enttrim.s (`make`), and what it must have drawn (`check JAR`): the layers over the body in their order, each
by its picture, colour and shine, and the texels sent for the pictures. Those of trims are worked out here from the player's
own jar: horizon-assets palette.rs, EquipmentLayerRenderer. Layers by hand from the assets' equipment/*.json."""
import io, os, struct, sys, zipfile
D = 'build/t_enttrim/'
UNDYED, WHITE, RED = 0xFF4065A0, 0xFFFFFFFF, 0xFF332211           # ABGR; dyed 0x112233
H, L, B = 'equipment/humanoid/', 'equipment/humanoid_leggings/', 'equipment/humanoid_baby/'
def trim(p, m): return 'minecraft:trim={pattern:"minecraft:%s",material:"minecraft:%s"}' % (p, m)
SHINE = 'minecraft:enchantment_glint_override=true'
CHEST, LEGS, FEET, HEAD, SMALL = 4, 3, 2, 5, 128
ROWS = [  # who, item, components, slot, flags, [(picture, palette or None, colour, shines)]
 ('zombie', 'iron_chestplate', '', CHEST, 0, [(H+'iron', None, WHITE, 0)]),
 ('zombie', 'iron_chestplate', trim('coast', 'gold'), CHEST, 0, [(H+'iron', None, WHITE, 0), ('humanoid/coast', 'gold', WHITE, 0)]),
 ('zombie', 'iron_helmet', trim('coast', 'iron'), HEAD, 0, [(H+'iron', None, WHITE, 0), ('humanoid/coast', 'iron_darker', WHITE, 0)]),
 ('skeleton', 'golden_leggings', trim('silence', 'gold') + ',' + SHINE, LEGS, 0, [(L+'gold', None, WHITE, 0), ('humanoid_leggings/silence', 'gold_darker', WHITE, 1)]),
 ('player', 'netherite_boots', trim('ward', 'netherite'), FEET, 0, [(H+'netherite', None, WHITE, 0), ('humanoid/ward', 'netherite_darker', WHITE, 0)]),
 ('piglin', 'diamond_chestplate', SHINE, CHEST, 0, [(H+'diamond', None, WHITE, 1)]),
 ('armor_stand', 'copper_leggings', trim('bolt', 'copper'), LEGS, 0, [(L+'copper', None, WHITE, 0), ('humanoid_leggings/bolt', 'copper_darker', WHITE, 0)]),
 ('zombie', 'leather_chestplate', '', CHEST, 0, [(H+'leather', None, UNDYED, 0), (H+'leather_overlay', None, WHITE, 0)]),
 ('zombie', 'leather_chestplate', 'minecraft:dyed_color=1122867,' + trim('eye', 'resin') + ',' + SHINE, CHEST, 0,
    [(H+'leather', None, RED, 0), (H+'leather_overlay', None, WHITE, 0), ('humanoid/eye', 'resin', WHITE, 1)]),
 ('zombie', 'iron_chestplate', trim('coast', 'gold') + ',' + SHINE, CHEST, SMALL, [(B+'iron', None, WHITE, 1)]),
 ('zombie', 'turtle_helmet', trim('vex', 'quartz'), HEAD, 0, [(H+'turtle_scute', None, WHITE, 0), ('humanoid/vex', 'quartz', WHITE, 0)]),
 ('zombie', 'iron_chestplate', trim('nothing', 'gold') + ',' + SHINE, CHEST, 0, [(H+'iron', None, WHITE, 1)]),
 ('zombie', 'iron_chestplate', trim('coast', 'nothing'), CHEST, 0, [(H+'iron', None, WHITE, 0)]),
 ('zombie', 'iron_chestplate', 'minecraft:trim={pattern:"other:coast",material:"minecraft:gold"}', CHEST, 0, [(H+'iron', None, WHITE, 0)]),
 ('horse', 'leather_horse_armor', 'minecraft:dyed_color=1122867', CHEST, 0, [('equipment/horse_body/leather', None, RED, 0), ('equipment/horse_body/leather_overlay', None, WHITE, 0)]),
 ('horse', 'leather_horse_armor', '', CHEST, 0, [('equipment/horse_body/leather', None, UNDYED, 0), ('equipment/horse_body/leather_overlay', None, WHITE, 0)]),
]
if sys.argv[1] == 'make':
    os.makedirs(D, exist_ok=True)
    with open(D + 'rows.inc', 'w') as f:
        f.write('rows:\n')
        for who, item, comps, slot, flags, _ in ROWS:
            c = '[' + comps.replace('"', '\\"') + ']'
            f.write(f'    .asciz "minecraft:{who}"\n    .asciz "minecraft:{item}"\n    .asciz "{c}"\n    .p2align 2\n    .long {slot}, {flags}\n')
    sys.exit()
from PIL import Image
z = zipfile.ZipFile(sys.argv[2])
def png(n): return Image.open(io.BytesIO(z.read('assets/minecraft/textures/' + n + '.png'))).convert('RGBA')
def pixels(im): b = im.tobytes(); return [tuple(b[i:i+4]) for i in range(0, len(b), 4)]
def picture(name, pal):
    if pal is None: return png('entity/' + name)
    key, new, im = png('palettes/trim_base'), png('palettes/trim/' + pal), png('trims/entity/' + name)
    table = {k[:3]: n for k, n in zip(pixels(key), pixels(new)) if k[3]}
    assert key.size == new.size
    out = []
    for p in pixels(im):
        n = table.get(p[:3], (*p[:3], 255))
        out.append((*n[:3], p[3]*n[3]//255) if p[3] else p)
    im.putdata(out)
    return im
d = open(D + 'out.bin', 'rb').read(); at = 0; places = []; bad = 0; n = 0; seen = 0
while at < len(d):
    if struct.unpack_from('<I', d, at)[0] == 1:
        page, x, y, w, h = struct.unpack_from('<5I', d, at + 4)
        places.append((page, x, y, w, h, d[at+24:at+24+w*h*4])); at += 24 + w*h*4; continue
    row, quads = struct.unpack_from('<2I', d, at + 4); at += 12
    layers = []
    for q in range(quads):
        vs = [struct.unpack_from('<5f3I', d, at + 128*q + 32*i) for i in range(4)]
        u, v = (sum(c[k] for c in vs)/4*2048 for k in (3, 4))
        k = (vs[0][5], vs[0][6], next((i for i, p in enumerate(places) if vs[0][5] & 0xffff == p[0] and p[1] <= u < p[1]+p[3] and p[2] <= v < p[2]+p[4]), None))
        if not layers or (layers[-1][0], layers[-1][2]) != (k[0], k[2]): layers.append((k[0], [], k[2]))
        layers[-1][1].append(k[1])
    at += quads*128
    want = ROWS[row][5]; got = layers[-len(want):]
    ok = True
    for (name, pal, colour, shine), (lay, col, place) in zip(want, got):
        p = place is not None and places[place][3:]
        # the colour times the shade of the face
        rgb = lambda c: [c >> i & 255 for i in (0, 8, 16)]
        tint = all(max(abs(a*max(rgb(colour)) - b*max(rgb(c))) for a, b in zip(rgb(c), rgb(colour))) <= 510 for c in col)
        if not p or p[2] != picture(name, pal).tobytes() or not tint or bool(lay & 1 << 25) != bool(shine):
            print('FAIL row', row, name, pal, hex(colour), shine, 'got', hex(lay), hex(col[0]), p and p[:2]); ok = False
    # no more layers than those: every one before is the body's
    if any(l[2] is not None and any(places[l[2]][5] == picture(*w[:2]).tobytes() for w in want) for l in layers[:-len(want)]): print('FAIL row', row, 'a layer twice'); ok = False
    if len([l for l in layers if l[0] & 1 << 25]) != sum(w[3] for w in want): print('FAIL row', row, 'what shines'); ok = False
    bad += not ok; n += 1
print(f'trim: {n} of {len(ROWS)} rows, {bad} wrong')
