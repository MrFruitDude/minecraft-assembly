"""The languages of the player's own install worked out again, after available, load_with and apply_deprecated of
crates/horizon-client-core/src/lang.rs, against what test/t_language.s wrote. Nothing of a text is printed.
    python3 -I test/language_ref.py keys      before the test: the names of all texts
    python3 -I test/language_ref.py           after it: compares"""
import json, os, pathlib, re, struct, sys, zipfile

OUT = pathlib.Path(__file__).resolve().parent.parent / 'build/t_language'
MC = pathlib.Path.home() / 'Library/Application Support/minecraft'
index = MC / 'assets/indexes/36.json'
jars = [p for p in (MC / 'versions').glob('*26.4.1*/*.jar') if 'assets/minecraft/lang/deprecated.json' in zipfile.ZipFile(p).namelist()] if index.exists() else []
if not jars:
    print('SKIP: no Minecraft install'); sys.exit(0)
objects = json.loads(index.read_bytes())['objects']


def asset(name):
    h = objects[name]['hash']
    return json.loads((MC / 'assets/objects' / h[:2] / h).read_bytes())


with zipfile.ZipFile(jars[0]) as z:
    en = json.loads(z.read('assets/minecraft/lang/en_us.json')); old = json.loads(z.read('assets/minecraft/lang/deprecated.json'))
form = lambda t: re.sub(r'%(\d+\$)?[\d.]*[df]', lambda m: '%' + (m[1] or '') + 's', t, flags=re.A)


def load(code):
    m = {k: form(v) for k, v in en.items()}
    if code != 'en_us': m.update({k: form(v) for k, v in asset(f'minecraft/lang/{code}.json').items()})
    for k in old['removed']: m.pop(k, None)
    for a, b in old['renamed'].items():
        v = m.pop(a, None)
        if v is None: m.pop(b, None)
        else: m[b] = v
    return m


def fnv(b):
    h = 0xcbf29ce484222325
    for c in b: h = (h ^ c) * 0x100000001b3 & 0xffffffffffffffff
    return h


langs = asset('pack.mcmeta')['language']
langs = [(c, langs[c]) for c in sorted(langs) if c == 'en_us' or f'minecraft/lang/{c}.json' in objects]
if sys.argv[1:] == ['keys']:
    OUT.mkdir(parents=True, exist_ok=True)
    keys = sorted(set(en) | set(old['removed']) | set(old['renamed']) | set(old['renamed'].values()) | {'no.such.key'})
    (OUT / 'keys.txt').write_text('\n'.join(keys) + '\n'); print(len(keys), 'keys'); sys.exit(0)
bad = 0
want = [f"{c}\t{i['name']} ({i['region']})\t{int(bool(i.get('bidirectional')))}" for c, i in langs]
seen = (OUT / 'list.txt').read_text().splitlines()
print('languages', len(seen), 'of', len(want), 'the same' if seen == want else 'DIFFERENT'); bad += seen != want
keys = (OUT / 'keys.txt').read_text().splitlines()
data = (OUT / 'hash.bin').read_bytes(); at = n = 0; memo = {}
for i, (c, info) in enumerate(langs):
    if i & 3 and not info.get('bidirectional'): continue
    m = load(c)
    for k in keys:
        h, = struct.unpack_from('<Q', data, at); at += 8; n += 1
        v = m.get(k)
        if v is not None and v not in memo: memo[v] = fnv(v.encode())
        if h != (0 if v is None else memo[v]):
            bad += 1
            if bad < 10: print('FAIL', c, k, 'missing' if not h else 'there' if v is None else 'another')
print(n, 'texts compared,', bad, 'wrong,', 'all read' if at == len(data) else f'{len(data) - at} bytes left'); sys.exit(bool(bad) or at != len(data))
