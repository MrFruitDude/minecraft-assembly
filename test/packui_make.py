"""Packs for test/t_packui.s: python3 -I test/packui_make.py FOLDER. Everything in them is made here."""
import json, os, random, shutil, struct, sys, zipfile, zlib
OUT = sys.argv[1]

def png(w, h, f):
    raw = b''.join(b'\0' + b''.join(bytes(f(x, y)) for x in range(w)) for y in range(h))
    part = lambda k, d: struct.pack('>I', len(d)) + k + d + struct.pack('>I', zlib.crc32(k + d))
    return b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + part(b'IDAT', zlib.compress(raw)) + part(b'IEND', b'')

def rings(w, h, r, g, b):
    return png(w, h, lambda x, y: (r, g, b, 255) if (abs(x - w / 2) + abs(y - h / 2)) * 8 // max(w, h) % 2 else (255, 255, 255, 255))

FITS = {'min_format': 80, 'max_format': 200}
OLD, NEW, ODD = {'pack_format': 15}, {'min_format': 300, 'max_format': 301}, {'min_format': 104}

def pack(home, name, desc, formats=FITS, icon=None, raw=None):
    meta = raw if raw is not None else json.dumps({'pack': {'description': desc, **formats}}, ensure_ascii=False)
    files = {'pack.mcmeta': meta.encode()}
    if icon: files['pack.png'] = icon
    at = f'{OUT}/{home}/{name}'
    if name.endswith('.zip'):
        with zipfile.ZipFile(at, 'w', zipfile.ZIP_DEFLATED) as z:
            for k, v in files.items(): z.writestr(k, v)
    else:
        os.makedirs(at)
        for k, v in files.items(): open(f'{at}/{k}', 'wb').write(v)

shutil.rmtree(OUT, ignore_errors=True)
for d in ('few/resourcepacks', 'many/resourcepacks', 'wild/resourcepacks', 'later'): os.makedirs(f'{OUT}/{d}')
few = 'few/resourcepacks'
pack(few, 'a Red rings.zip', 'A red one', icon=rings(64, 64, 220, 30, 30))
pack(few, 'b Colours', {'text': 'Gold ', 'color': 'gold', 'extra': [{'text': 'and bold red', 'color': 'red', 'bold': True}, ' and plain again, over a second line and more that is cut']}, icon=rings(16, 16, 30, 160, 60))
pack(few, 'c Made for an old version.zip', 'Older', OLD, icon=rings(200, 100, 40, 60, 220))
pack(few, 'd New', 'Newer', NEW)
pack(few, 'e Nobody knows', 'Odd', ODD, icon=b'\x89PNG no picture')
pack(few, 'f A name that is far too long for the room beside its picture.zip', 'One\nTwo\nThree\nFour', icon=rings(512, 512, 200, 120, 0))
pack('later', 'g Later', 'Came while the list was open', icon=rings(32, 32, 120, 0, 160))
for i in range(60):
    pack('many/resourcepacks', f'pack {i:02}', f'Number {i}', icon=rings(24, 24, i * 4, 255 - i * 4, 128))
rnd = random.Random(5)
bits = ['\u00a7', '\u00a7k', '\u00a7l', '\u4e2d', '\U0001f600', '\u200b', '\u0301', 'word ', '\n', '\t', 'W' * 40, '%s', '%1$s', '%', '"', '\\', '\u202e', 'i', '\u00c2', '']
def text(depth=0):
    r = rnd.random()
    if depth > 4 or r < .4: return ''.join(rnd.choice(bits) for _ in range(rnd.choice((0, 1, 5, 60))))
    if r < .5: return [text(depth + 1) for _ in range(rnd.randrange(1, 5))]
    if r < .6: return rnd.choice((True, 7, 1.5, -3, None, {}, {'text': 5}, {'text': None}))
    o = {'text': text(9), 'color': rnd.choice(('red', '#12ab9F', 'nonsense', '#zz')), 'bold': rnd.choice((True, False, 'x'))}
    if r < .8: o['extra'] = [text(depth + 1) for _ in range(rnd.randrange(1, 4))]
    if r > .95: o = {'translate': rnd.choice(('gui.done', 'no.such.key', 'pack.nameAndSource')), 'with': [text(depth + 1), text(depth + 1)]}
    return o
for i in range(150):
    pack('wild/resourcepacks', f'w{i:03} ' + ''.join(rnd.choice(('x', '\u4e2d', ' long', '%s', '\u00a7c', '\U0001f600')) for _ in range(rnd.randrange(12))), text())
pack('wild/resourcepacks', 'x long one', 'l' * 300000)
pack('wild/resourcepacks', 'x long words', 'lo ng' * 60000)
pack('wild/resourcepacks', 'x no width', '\u200b' * 60000)
deep = '{"text":"a","extra":[' * 200 + '"x"' + ']}' * 200
pack('wild/resourcepacks', 'x deep', None, raw='{"pack":{"min_format":80,"max_format":200,"description":' + deep + '}}')
