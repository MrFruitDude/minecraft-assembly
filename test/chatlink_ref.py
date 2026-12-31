"""Chat packets for test/t_chatlink.s, and what must lie under the mouse at every pixel of them: a second implementation, written from
horizon-client-core/src/text.rs (inheritance) and horizon-client-render/src/chat.rs (line_at, style_at) of reference/horizon.
    uv run --no-project --with pillow python3 test/chatlink_ref.py make      writes build/t_chatlink/packets.bin
    uv run --no-project --with pillow python3 test/chatlink_ref.py           compares build/t_chatlink/hits.bin with it
Texts of the game are read from the player's install at run time. Without it: SKIP."""
import io, json, os, pathlib, random, re, struct, sys, zipfile
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIR = ROOT / 'build/t_chatlink'
MC = pathlib.Path(os.environ.get('MCASM_MINECRAFT_DIR') or pathlib.Path.home() / 'Library/Application Support/minecraft')
jars = [p for p in MC.glob('versions/*/*.jar') if '26.4.1' in p.name]
if not jars: print('SKIP: no Minecraft install'); sys.exit()
jar = zipfile.ZipFile(jars[0])
LANG = json.loads(jar.read('assets/minecraft/lang/en_us.json'))
OLD = json.loads(jar.read('assets/minecraft/lang/deprecated.json'))        # core/src/lang.rs apply_deprecated
for k in OLD['removed']: LANG.pop(k, None)
for k, v in OLD['renamed'].items():
    if k in LANG: LANG[v] = LANG.pop(k)
COLORS = 'black dark_blue dark_green dark_aqua dark_red dark_purple gold gray dark_gray blue green aqua red light_purple yellow white'.split()
FLAGS = [('bold', 'l'), ('italic', 'o'), ('underlined', 'n'), ('strikethrough', 'm'), ('obfuscated', 'k')]


def varint(n):
    out = b''
    while n > 127: out += bytes([n & 127 | 128]); n >>= 7
    return out + bytes([n])
def text(s): b = s.encode(); return varint(len(b)) + b
def string(s): b = s.encode(); return struct.pack('>H', len(b)) + b
def tag(v):
    """payload with its type"""
    if isinstance(v, bool): return 1, bytes([v])
    if isinstance(v, int): return 3, struct.pack('>i', v)
    if isinstance(v, str): return 8, string(v)
    if isinstance(v, list): t = tag(v[0])[0]; return 9, bytes([t]) + struct.pack('>i', len(v)) + b''.join(tag(x)[1] for x in v)
    return 10, b''.join(bytes([tag(x)[0]]) + string(k) + tag(x)[1] for k, x in v.items()) + b'\0'
def net(v): t, b = tag(v); return bytes([t]) + b


SIMPLE = [k for k, v in LANG.items() if v.isascii() and '\n' not in v and 4 < len(v) < 60 and 0 < v.count('%') == len(re.findall(r'%(\d\$)?s', v)) < 4]
class Maker:
    def __init__(s, seed): s.r = random.Random(seed); s.n = 0
    def word(s): return ''.join(s.r.choice('abcdefghij klmnopqrstuvwxyz .,!:/-_ABCDEFGW' + '\n' * (s.r.random() < .3)) for _ in range(s.r.randint(1, 14)))
    def events(s, c, much):
        r = s.r
        if r.random() < much:
            s.n += 1; k = r.randrange(6)
            c['hover_event'] = ({'action': 'show_text', 'value': f'hover {s.n}'} if k < 3 else {'action': 'show_text', 'value': {'text': f'h{s.n} ', 'extra': [{'text': 'more'}]}} if k == 3
                                else {'action': 'show_item', 'id': r.choice(['minecraft:stone', 'minecraft:diamond_sword'])} if k == 4
                                else {'action': 'show_entity', 'id': 'minecraft:pig', 'uuid': f'00000000-0000-0000-0000-{s.n:012d}'})
        if r.random() < much:
            s.n += 1
            c['click_event'] = r.choice([{'action': 'open_url', 'url': f'https://example.com/{s.n}'}, {'action': 'open_url', 'url': f'ftp://example.com/{s.n}'}, {'action': 'run_command', 'command': f'/say {s.n}'},
                                         {'action': 'suggest_command', 'command': f'/tell {s.n}'}, {'action': 'copy_to_clipboard', 'value': f'copy {s.n}'}])
        if r.random() < .4: c['color'] = r.choice(COLORS[1:])
        for f, _ in FLAGS[:4]:
            if r.random() < .12: c[f] = r.random() < .8
        return c
    def comp(s, depth=0, much=.45):
        r = s.r
        if depth < 3 and r.random() < .3:
            k = r.choice(SIMPLE); n = LANG[k].count('%')
            c = {'translate': k, 'with': [s.comp(depth + 1) for _ in range(n)]}
        else: c = {'text': s.word()}
        s.events(c, much)
        if depth < 3 and r.random() < .5: c['extra'] = [s.comp(depth + 1) for _ in range(r.randint(1, 3))]
        return c


def flat(c, style=None):
    """-> [(text, style)], style = (color, flags, hover, click)"""
    style = style or {}
    if isinstance(c, str): return [(c, style)]
    if isinstance(c, list): h = flat(c[0], style); st = {**style, **{k: v for k, v in c[0].items() if k in KEEP}} if isinstance(c[0], dict) else style; return h + [x for e in c[1:] for x in flat(e, st)]
    st = {**style, **{k: v for k, v in c.items() if k in KEEP}}
    if 'text' in c: out = [(c['text'], st)]
    else: out = filled(LANG[c['translate']], [flat(a, st) for a in c['with']], st)
    return out + [x for e in c.get('extra', []) for x in flat(e, st)]
KEEP = {'color', 'hover_event', 'click_event'} | {f for f, _ in FLAGS}
def filled(fmt, args, st):
    out, n, at = [], 0, 0
    for m in re.finditer(r'%(?:(\d)\$)?s', fmt):
        out.append((fmt[at:m.start()], st)); at = m.end()
        i = int(m[1]) - 1 if m[1] else n
        if not m[1]: n += 1
        out += args[i]
    return out + [(fmt[at:], st)]


TYPES = [('chat.type.text', 0x38, 'sc'), ('commands.message.display.incoming', 0x38, 'sc'), ('chat.type.team.text', 0xe1, 'tsc')]
def messages():
    """-> (op, packet id, bytes, what the chat gets or None)"""
    m = Maker(20261229); r = m.r
    yield 0, 51, bytes([0, 0, 0, 7, 0, 0, 20, 10, 8, 0, 1, 0, 0, 3]) + b'a:b' + bytes([0, 0, 0, 0, 0, 63, 0, 0]), None
    yield 0, 72, bytes([0xff, 1]) + struct.pack('>QQ', 1, 2) + text('Bob') + bytes([0, 0, 1, 1, 50, 0, 7, 1]), None
    index = 0
    for i in range(N):
        kind = r.randrange(5)
        c = m.comp()
        if i % 25 == 7: c = [c, m.comp(), m.comp()]
        if i % 25 == 9: c = 'only a string'
        if i % 25 == 11: c = {'text': 'x' * 900 + ' ' + 'word ' * 60, 'extra': [m.comp()], 'click_event': {'action': 'run_command', 'command': '/x'}}
        if kind < 3: yield 1, 125, net(c) + b'\0', flat(c); continue
        key, _, order = TYPES[t := r.randrange(3)]
        name, target = m.comp(2, .9), m.comp(2, .9)
        bound = varint(t + 1) + net(name) + (b'\1' + net(target) if order[0] == 't' else b'\0')
        plain = m.word() if kind == 4 and r.random() < .5 else None
        args = {'s': flat(name), 't': flat(target), 'c': [(plain, {})] if plain else flat(c)}
        want = filled(LANG[key], [args[o] for o in order], {})
        if kind == 3 and isinstance(c, (dict, list, str)): yield 1, 34, net(c) + bound, want
        else:
            yield 1, 67, varint(index) + struct.pack('>QQ', 1, 2) + b'\0\0' + text(plain or 'original') + bytes(16) + b'\0' + (b'\0' if plain else b'\1' + net(c)) + b'\0' + bound, want
            index += 1
    # what the test program clicks by itself
    for c in [{'action': 'open_url', 'url': 'https://example.com/a?b=c'}, {'action': 'run_command', 'command': '/say hi there'}, {'action': 'suggest_command', 'command': '/tp 1 2'},
              {'action': 'copy_to_clipboard', 'value': 'copied text'}, {'action': 'open_url', 'url': 'https://example.com/\n\nharmless'}, {'action': 'run_command', 'command': 'say \u00a7khidden'},
              {'action': 'open_url', 'url': 'https://example.com/\u202emoc.live'}, {'action': 'open_url', 'url': 'https://example.com/' + 'a' * 1100}, {'action': 'open_url', 'url': 'https://example.com/' + 'long' * 240},
              {'action': 'open_url', 'url': 'file:///etc/passwd'}]:
        yield 2, 125, net({'text': 'click here please', 'click_event': c}) + b'\0', None
    yield 2, 125, net({'text': 'red over two lines', 'hover_event': {'action': 'show_text', 'value': {'text': 'the first line\nand the second, which is long enough that it has to be broken somewhere', 'color': 'red'}}}) + b'\0', None
    for i in range(250): yield 2, 125, net({'text': f'number {i}', 'click_event': {'action': 'copy_to_clipboard', 'value': f'{i}'}}) + b'\0', None
N = 160


def advances():
    im = Image.open(io.BytesIO(jar.read('assets/minecraft/textures/font/ascii.png'))).convert('RGBA'); cell = im.width // 16; a = im.getchannel('A').load(); out = {' ': 4}
    for c in range(33, 127):
        x0, y0 = c % 16 * cell, c // 16 * cell
        out[chr(c)] = max(x + 1 for x in range(cell) for y in range(cell) if a[x0 + x, y0 + y]) * 8 // cell + 1
    return out
ADV = advances()
def lines(chars):
    """[([(char, style)], goes on from the line above)] as font.rs split_lines at 320"""
    out, start, wrapped, forced = [], 0, False, False
    while True:
        w, seen, space, split = 0, False, None, None
        for i in range(start, len(chars)):
            c, s = chars[i]
            if c == '\n': split = i; break
            if c == ' ': space = i
            a = ADV[c] + bool(s.get('bold')); w += a
            if not seen or w <= 320: seen = True
            else: split = i if space is None else space; break
        if split is None: break
        forced = chars[split][0] == '\n'
        out.append((chars[start:split], wrapped)); wrapped = not forced
        start = split + (chars[split][0] in ' \n')
    if start < len(chars): out.append((chars[start:], wrapped))
    elif forced: out.append(([], False))
    return out
def expected(s):
    h, c = s.get('hover_event'), s.get('click_event')
    hover, htext, item = 0, None, None
    if h:
        if h['action'] == 'show_text': v = h['value']; hover, htext = 1, v if isinstance(v, str) else ''.join(t for t, _ in flat(v))
        elif h['action'] == 'show_item': hover = 2
        else: hover = 3
    click, ctext = 0, None
    if c:
        click = {'open_url': 1, 'run_command': 2, 'suggest_command': 3, 'copy_to_clipboard': 4}[c['action']]
        ctext = c.get('url') or c.get('command') or c.get('value')
        if ctext.startswith('ftp'): click, ctext = 0, None
    return hover, htext, click, ctext
def styled(b):
    """[(char, color, flags)] of a text with codes"""
    s = b.decode('utf-8', 'replace'); out, color, flags, i = [], None, set(), 0
    while i < len(s):
        if s[i] == '\u00a7':
            k = s[i + 1]; i += 2
            if k in '0123456789abcdef': color, flags = COLORS[int(k, 16)], set()
            elif k == 'r': color, flags = None, set()
            else: flags = flags | {k}
            continue
        out.append((s[i], color, frozenset(flags))); i += 1
    return out


def make():
    DIR.mkdir(parents=True, exist_ok=True)
    with open(DIR / 'packets.bin', 'wb') as f:
        for op, i, b, _ in messages(): f.write(struct.pack('<III', op, i, len(b)) + b)
def compare():
    d = (DIR / 'hits.bin').read_bytes(); at = 0
    def cstr():
        nonlocal at
        e = d.index(b'\0', at); v = d[at:e]; at = e + 1; return v
    got = {}; texts = {}
    while at < len(d):
        kind, msg, row, x, hover, click = struct.unpack_from('<6I', d, at); at += 24
        a, b = cstr(), cstr()
        if kind: texts[msg] = a
        else: got[msg, row, x] = (hover, a, click, b)
    bad = pixels = links = wraps = 0; seen = set()
    for k, (op, _, _, want) in enumerate(p for p in messages() if p[0] == 1):
        chars = [(c, s) for t, s in want for c in t]
        real = styled(texts[k]) if k in texts else None
        if real is not None:
            ref = [(c, s.get('color'), frozenset(l for f, l in FLAGS if s.get(f))) for c, s in chars]
            cut = len(real) if len(texts[k]) > 4090 else len(ref)
            if real[:cut] != ref[:cut] or len(real) != cut:
                bad += 1; j = next((j for j, (p, q) in enumerate(zip(real, ref)) if p != q), min(len(real), len(ref))); bad < 6 and print('text', k, 'differs at', j, real[j:j + 3], ref[j:j + 3])
        ls = lines(chars); wraps += len(ls) > 1; now = None
        for row in range(min(len(ls), 8)):
            line, wrapped = ls[len(ls) - 1 - row]; now = (0, b'', 0, b'')
            for x in range(332):
                now = got.get((k, row, x), now)
                p = x - 4 - 4 * wrapped; s = None
                if 0 <= p and x - 4 < 320:
                    for c, st in line:
                        p -= ADV[c] + bool(st.get('bold'))
                        if p < 0: s = st; break
                h, ht, c, ct = expected(s) if s is not None else (0, None, 0, None)
                pixels += 1; links += bool(h or c); seen.add((h, c))
                g = now
                if (h, c) != (g[0], g[2]) or (h == 1 and re.sub('\u00a7.', '', g[1].decode()) != ht) or (c and g[3].decode() != ct):
                    bad += 1; bad < 12 and print('message', k, 'row', row, 'x', x, 'want', (h, ht, c, ct), 'got', g)
    print(f'chatlink_ref: {len([1 for p in messages() if p[0] == 1])} messages ({wraps} over more lines), {pixels} pixels, {links} with something, {len(seen)} kinds, {bad} wrong')
    sys.exit(bad != 0)
make() if sys.argv[1:] == ['make'] else compare()
