#!/usr/bin/env python3
"""Dialogs made up at random, and what dialog.s has to make of them, worked out apart from it after dialog.rs and dialog_screen.rs of
reference/horizon. Widths of letters come from the player's jar (test/t_gui_widths.py writes build/t_gui/widths.bin).
  uv run --no-project --with numpy python3 test/dialog_ref.py make     before t_dialog: build/t_dialog/cases.bin
  uv run --no-project --with numpy python3 test/dialog_ref.py          after it: compares build/t_dialog/out.txt"""
import os, random, struct, sys
import numpy as np
sys.path.insert(0, 'test'); import nbtfile
D = 'build/t_dialog/'
f32 = np.float32
W = {k: v for k, v in struct.iter_unpack('<II', open('build/t_gui/widths.bin', 'rb').read())}

# ---------------------------------------------------------------- made up
R = random.Random(20260)
def s(v): return ('s', v)
def b(v): return ('b', int(v))
def num(v):
    k = R.choice('bhildf'); v = int(v) if k in 'bhil' else float(v)
    if k == 'b' and not -128 <= v < 128: k = 'i'
    if k == 'h' and not -32768 <= v < 32768: k = 'i'
    return (k, v)
WORDS = 'a list of words that stand in a dialog Password Register, now. wwwwwwwwwwwwwwwwwwww iiii é ü % %s $ (x)'.split()
def words(n):
    t = ''
    for _ in range(R.randrange(n) + 1): t += R.choice(WORDS) + R.choice([' ', ' ', ' ', ' ', '  ', '\n', ''])
    return t if R.random() < .3 else t.strip()
def comp(n=4):
    k = R.random()
    if k < .5: return s(words(n))
    c = {'text': s(words(n))}
    if R.random() < .4: c['bold'] = b(1)
    if R.random() < .4: c['color'] = s(R.choice(['red', '#12ab9f', 'dark_blue']))
    if R.random() < .3: c['extra'] = ('L', [('C', {'text': s(words(n)), 'bold': b(R.random() < .5)}) for _ in range(R.randrange(3) + 1)])
    return ('C', c)
def pre(v): return s(('minecraft:' if R.random() < .5 else '') + v)
def maybe(d, k, p, f):
    if R.random() < p: d[k] = f()
def button():
    d = {'label': comp(2)}
    maybe(d, 'tooltip', .2, comp); maybe(d, 'width', .6, lambda: num(R.randrange(20, 300))); maybe(d, 'action', .8, action)
    if R.random() < .01: del d['label']
    return ('C', d)
def action():
    k = R.choice(['open_url', 'run_command', 'suggest_command', 'copy_to_clipboard', 'change_page', 'show_dialog', 'custom',
                  'dynamic/run_command', 'dynamic/custom', 'dynamic/run_command', 'dynamic/custom', 'open_file'])
    d = {'type': pre(k)}
    pay = lambda: R.choice([s('x'), ('i', 5), ('C', {'k0': ('i', 1), 'zz': ('L', [s('a'), s('b')])}), ('L', [('i', 1), ('i', 2)]), ('I', [1, -2]), ('C', {})])
    if k == 'open_url': d['url'] = s(R.choice(['https://example.com/a', 'HTTP://example.com', 'file:///x', 'javascript:alert(1)', '\\\\a\\b']))
    if k in ('run_command', 'suggest_command'): d['command'] = s('/say ' + words(3))
    if k == 'copy_to_clipboard': d['value'] = s(words(3))
    if k == 'change_page': maybe(d, 'page', .8, lambda: num(R.randrange(1, 20)))
    if k == 'show_dialog': d['dialog'] = R.choice([s('minecraft:x'), ('C', {'type': s('notice'), 'title': s('In')})])
    if k == 'custom': d['id'] = s('a:b/c'); maybe(d, 'payload', .7, pay)
    if k == 'dynamic/run_command': d['template'] = s(R.choice(['say $(k0) $(k1)$(k2)!', '$(k0', 'a $(missing) $(k3)', 'none', '$(k1))$(', '$$(k0)()']))
    if k == 'dynamic/custom': d['id'] = s('a:all'); maybe(d, 'additions', .6, pay)
    if R.random() < .1 and len(d) > 1: del d[list(d)[1]]
    return ('C', d)
def body():
    if R.random() < .7:
        d = {'type': pre('plain_message'), 'contents': comp(25)}
        maybe(d, 'width', .6, lambda: num(R.choice([0, 5, 9, 40, 101, 200, 333, 1024])))
        if R.random() < .1: d['contents'] = s(R.choice(['', '\n', 'a\n', 'a \n\nb', ' ']))
    else:
        d = {'type': pre('item'), 'item': ('C', {'id': s('minecraft:stone')})}
        maybe(d, 'description', .6, lambda: R.choice([comp(9), ('C', {'contents': comp(9), 'width': num(R.randrange(60, 200))})]))
        maybe(d, 'width', .4, lambda: num(R.randrange(1, 257))); maybe(d, 'height', .4, lambda: num(R.randrange(1, 257)))
        maybe(d, 'show_decorations', .3, lambda: b(0)); maybe(d, 'show_tooltip', .3, lambda: b(0))
    if R.random() < .01: d['type'] = s('nothing')
    return ('C', d)
def control(i):
    k = R.choice(['text', 'boolean', 'single_option', 'number_range'])
    d = {'type': pre(k), 'key': s('k%d' % (i if R.random() < .9 else 0)), 'label': comp(3)}
    maybe(d, 'width', .5, lambda: num(R.randrange(20, 400))); maybe(d, 'label_visible', .4, lambda: b(R.random() < .5))
    if k == 'text':
        maybe(d, 'initial', .4, lambda: s(R.choice(['abc', 'p"w', '𝄞' * 9, 'x' * 30, '']))); maybe(d, 'max_length', .4, lambda: num(R.choice([18, 40, 17, 100, 30])))
        if R.random() < .4:
            m = d['multiline'] = ('C', {}); maybe(m[1], 'max_lines', .5, lambda: num(R.choice([1, 2, 10, 56, 57, 100]))); maybe(m[1], 'height', .4, lambda: num(R.randrange(1, 512)))
    if k == 'boolean':
        maybe(d, 'initial', .5, lambda: b(R.random() < .5)); maybe(d, 'on_true', .4, lambda: s('yes "q"')); maybe(d, 'on_false', .4, lambda: s(''))
    if k == 'single_option':
        def opt(j):
            if R.random() < .3: return s('id%d' % j)
            o = {'id': s('id%d' % j)}; maybe(o, 'display', .6, lambda: comp(2)); maybe(o, 'initial', .15, lambda: b(1)); return ('C', o)
        o = [opt(j) for j in range(R.randrange(5) + (R.random() < .97))]
        if any(x[0] == 'C' for x in o): o = [x if x[0] == 'C' else ('C', {'': x}) for x in o]     # as a list of mixed types is sent
        d['options'] = ('L', o)
    if k == 'number_range':
        a, z = R.choice([(0, 10), (-5, 5), (0, 1), (10, -10), (3, 3), (.25, 1e8), (0, 1e-3)])
        d['start'] = ('f', a); d['end'] = ('d', z) if R.random() < .5 else ('f', z)
        maybe(d, 'initial', .5, lambda: ('f', a + (z - a) * R.random())); maybe(d, 'step', .5, lambda: ('f', R.choice([1, 3, 4, .3, .125])))
        maybe(d, 'label_format', .2, lambda: s('%2$s of %s'))
    if R.random() < .01: del d['label']
    return ('C', d)
def dialog():
    k = R.choice(['notice', 'confirmation', 'multi_action', 'multi_action', 'multi_action', 'server_links', 'dialog_list'])
    d = {'type': pre(k), 'title': comp(R.choice([2, 2, 2, 40]))}
    maybe(d, 'external_title', .2, comp); maybe(d, 'can_close_with_escape', .3, lambda: b(R.random() < .5)); maybe(d, 'pause', .3, lambda: num(R.random() < .5))
    maybe(d, 'after_action', .5, lambda: s(R.choice(['none', 'close', 'wait_for_response', 'other'])))
    if R.random() < .7: d['body'] = body() if R.random() < .5 else ('L', [body() for _ in range(R.randrange(5))])
    if R.random() < .7: d['inputs'] = ('L', [control(i) for i in range(R.randrange(6))])
    if k == 'notice': maybe(d, 'action', .6, button)
    if k == 'confirmation': d['yes'] = button(); d['no'] = button()
    if k == 'multi_action': d['actions'] = ('L', [button() for _ in range(R.randrange(14) + (R.random() < .97))])
    if k in ('multi_action', 'server_links', 'dialog_list'):
        maybe(d, 'exit_action', .5, button); maybe(d, 'columns', .6, lambda: num(R.choice([1, 2, 3, 4, 5, 7, 100000, 0 if R.random() < .1 else 6])))
    if k == 'dialog_list':
        ins = lambda j: ('C', {'type': s('notice') if j % 5 else s('bad'), 'title': s('Sub %d' % j), **({'external_title': comp(2)} if j % 2 else {})})
        d['dialogs'] = R.choice([lambda: s('#reg'), lambda: s('minecraft:two'), lambda: s('gone'), lambda: ins(1),
            lambda: ('L', [s('one'), s('gone'), s('minecraft:two')]), lambda: ('L', [ins(j) for j in range(8)])])()
        maybe(d, 'button_width', .5, lambda: num(R.randrange(20, 300)))
    if R.random() < .02: del d[R.choice(list(d))]
    return ('C', d)
REG = {'minecraft:one': ('C', {'type': s('notice'), 'title': s('First')}), 'minecraft:two': ('C', {'type': s('notice'), 'title': s('Second'), 'external_title': s('2nd')})}
TEXTS = ['', 'p"w', "a\\b'c", '\t\n\x01\x0b\x1f\x0c\r\x08', 'é𝄞 $(k1)', 'plain text']
def make():
    os.makedirs(D, exist_ok=True)
    def tag(v): return bytes([nbtfile.TAGS[v[0]]]) + nbtfile.write({'': v})[6:-1]
    def case(v):
        t = tag(v); w, h = R.choice([(320, 240), (427, 240), (640, 360), (853, 480), (30, 20)])
        vals = b''.join(struct.pack('<If32s', R.randrange(2), R.choice([0, 1, .5, .62, R.random(), R.random()]), R.choice(TEXTS).encode()) for _ in range(6))
        return struct.pack('<III', w, h, len(t)) + vals + t
    cs = [case(dialog()) for _ in range(4000)]
    with open(D + 'cases.bin', 'wb') as f:
        for r in REG.values(): t = tag(r); f.write(struct.pack('<I', len(t)) + t)
        f.write(struct.pack('<I', len(cs)) + b''.join(cs))
    print(len(cs), 'dialogs')

# ---------------------------------------------------------------- what they come to
class Bad(Exception): pass
def chars(v, bold=0):
    t, c = v
    if t == 's': return [(x, bold) for x in c]
    if t == 'L': return sum((chars(x, bold) for x in c), [])
    if t != 'C': return []
    bold = c['bold'][1] if 'bold' in c else bold
    r = [(x, bold) for x in c['text'][1]] if 'text' in c else []
    return r + sum((chars(x, bold) for x in c['extra'][1]), []) if 'extra' in c else r
def adv(x): return 9 + x[1] / 2 if x[0] == '\n' else W[ord(x[0])] + x[1]       # a line feed that is drawn is a glyph of Unifont
def width(t): return int(np.ceil(sum(map(adv, t))))
def plain(t): return ''.join(x[0] for x in t)
def wrap(t, w):
    w = max(w, 1); out = []; start = 0; force = False
    while True:
        wd = 0; vis = False; sp = None; at = None
        for i in range(start, len(t)):
            c = t[i][0]
            if c == '\n': at = i; break
            if c == ' ': sp = i
            a = adv(t[i]); wd += a
            if not vis or wd <= w: vis |= a != 0
            else: at = i if sp is None else sp; break
        if at is None: break
        force = t[at][0] == '\n'; out.append(t[start:at]); start = at + (t[at][0] in '\n ')
    if start < len(t): out.append(t[start:])
    elif force: out.append([])
    return out
NUM = 'bhilfd'
def get(d, k, dflt=None): return d[1].get(k, dflt) if d[0] == 'C' else dflt
def number(d, k, dflt):
    v = get(d, k)
    if v is None or v[0] not in NUM: return dflt
    return float(f32(v[1])) if v[0] == 'f' else v[1]
def integer(d, k, dflt): return int(number(d, k, dflt))
def boolean(d, k, dflt): return int(number(d, k, dflt) != 0)
def string(d, k):
    v = get(d, k); return v[1] if v and v[0] == 's' else None
def need(v):
    if v is None: raise Bad
    return v
def kind(d, names, k='type'):
    v = need(string(d, k)).removeprefix('minecraft:')
    if v not in names: raise Bad
    return v
def trunc2(v): return int(v / 2)
class Button:
    def __init__(q, d):
        q.label = chars(need(get(d, 'label'))); q.width = integer(d, 'width', 150); q.act = None
        a = get(d, 'action')
        if a: 
            try: q.act = q.action(a)
            except Bad: pass
    def action(q, a):
        k = kind(a, ('open_url', 'run_command', 'suggest_command', 'copy_to_clipboard', 'change_page', 'show_dialog', 'custom', 'dynamic/run_command', 'dynamic/custom'))
        if k == 'open_url':
            u = need(string(a, 'url'))
            if not u.lower().startswith(('http://', 'https://')): raise Bad
            return (1, u)
        if k == 'run_command': return (2, need(string(a, 'command')))
        if k == 'suggest_command': return (3, need(string(a, 'command')))
        if k == 'copy_to_clipboard': return (4, need(string(a, 'value')))
        if k == 'change_page': return (5, str(integer(a, 'page', 1)))
        if k == 'show_dialog': return (6, '', need(get(a, 'dialog')))
        if k == 'custom': return (7, need(string(a, 'id')), get(a, 'payload'))
        if k == 'dynamic/run_command': return (8, need(string(a, 'template')))
        return (9, need(string(a, 'id')), get(a, 'additions'))
def plainbutton(label, w, act=None):
    q = Button(('C', {'label': label})); q.width = w; q.act = act; return q
def tojava(v):
    v = f32(v)
    with np.errstate(all='ignore'):
        i = int(min(max(float(v), -2**31), 2**31 - 1)) if v == v else 0
    if f32(i) == v: return str(i)
    a = abs(float(v))
    if 1e-3 <= a < 1e7: return np.format_float_positional(v, unique=True, trim='0')
    m, e = np.format_float_scientific(v, unique=True, trim='0').split('e'); return m + 'E' + str(int(e))
class Input:
    def __init__(q, d):
        q.key = need(string(d, 'key')); q.k = kind(d, ('text', 'boolean', 'single_option', 'number_range')); q.label = chars(need(get(d, 'label')))
        q.w = integer(d, 'width', 200); q.shown = boolean(d, 'label_visible', 1)
        if q.k == 'text':
            q.v = string(d, 'initial') or ''; m = max(integer(d, 'max_length', 32), 0)
            if len(q.v.encode('utf-16-le')) // 2 > m: raise Bad
            q.max = min(max(m, 1), 8192); q.h = 20
            if (l := get(d, 'multiline')): q.h = integer(l, 'height', min(9 * integer(l, 'max_lines', 4) + 8, 512))
        elif q.k == 'boolean': q.v = boolean(d, 'initial', 0); q.on = string(d, 'on_true'); q.off = string(d, 'on_false') or 'false' if string(d, 'on_false') is None else string(d, 'on_false'); q.on = 'true' if q.on is None else q.on
        elif q.k == 'single_option':
            o = get(d, 'options'); q.o = []; n = 0; q.v = 0
            if not o or o[0] != 'L' or not o[1]: raise Bad
            for j, x in enumerate(o[1]):
                if x[0] == 'C' and list(x[1]) == ['']: x = x[1]['']
                if x[0] == 's': q.o.append((x[1], chars(x))); continue
                i = need(string(x, 'id')); q.o.append((i, chars(get(x, 'display', s(i)))))
                if boolean(x, 'initial', 0): q.v = j; n += 1
            if n > 1: raise Bad
        else:
            q.fmt = string(d, 'label_format'); q.a = f32(need(number(d, 'start', None))); q.z = f32(need(number(d, 'end', None)))
            i = number(d, 'initial', None); q.first = (q.a + q.z) / f32(2) if i is None else f32(i)
            st = number(d, 'step', None); q.step = None if st is None else f32(st); q.v = q.place(q.first)
    def place(q, v): return f32(.5) if q.a == q.z else (v - q.a) / (q.z - q.a)
    def scaled(q):
        r = q.a + q.v * (q.z - q.a)
        if q.step is None: return r
        n = int(np.floor((r - q.first) / q.step + f32(.5))); x = q.first + f32(n) * q.step
        return x if 0 <= q.place(x) <= 1 else q.first + f32(n - (n > 0) + (n < 0)) * q.step
    def message(q):
        if q.k == 'single_option':
            t = plain(q.o[q.v][1]); return plain(q.label) + ': ' + t if q.shown else t
        n = tojava(q.scaled()); return n + ' of ' + plain(q.label) if q.fmt else plain(q.label) + ': ' + n
    def subst(q):
        if q.k == 'text':
            e = {'"': '\\"', "'": "\\'", '\\': '\\\\', '\b': '\\b', '\t': '\\t', '\n': '\\n', '\f': '\\f', '\r': '\\r'}
            return ''.join(e.get(c, '\\x%02X' % ord(c) if c < ' ' else c) for c in q.v)
        if q.k == 'boolean': return q.on if q.v else q.off
        return q.o[q.v][0] if q.k == 'single_option' else tojava(q.scaled())
    def tag(q):
        if q.k == 'boolean': return ('b', q.v)
        if q.k == 'number_range': return ('f', float(q.scaled()))
        return s(q.v if q.k == 'text' else q.o[q.v][0])
KINDS = ('notice', 'confirmation', 'multi_action', 'server_links', 'dialog_list')
class Dialog:
    def __init__(q, d):
        q.k = KINDS.index(kind(d, KINDS)); q.title = chars(need(get(d, 'title')))
        q.ext = get(d, 'external_title') and chars(d[1]['external_title'])
        q.esc = boolean(d, 'can_close_with_escape', 1); q.pause = boolean(d, 'pause', 1)
        q.after = {'none': 1, 'wait_for_response': 2}.get(string(d, 'after_action'), 0); q.cols = integer(d, 'columns', 2)
        if q.k >= 2 and q.cols < 1: raise Bad
        def one(k):
            try: return Button(need(get(d, k)))
            except Bad: return None
        q.list = []; q.foot = []
        if q.k == 0: q.foot = [Button(d[1]['action']) if 'action' in d[1] else plainbutton(s('Ok'), 150)]
        elif q.k == 1: q.foot = [need(one('yes')), need(one('no'))]
        else:
            if q.k == 2:
                a = get(d, 'actions')
                if not a or not a[1]: raise Bad
                q.list = [Button(x) for x in a[1]]
            e = one('exit_action'); q.foot = [e] if e else []
        if q.k == 4:
            l = need(get(d, 'dialogs')); reg = lambda n: REG.get(n if ':' in n else 'minecraft:' + n)
            if l == s('#reg'): l = [REG['minecraft:two'], REG['minecraft:one']]
            else: l = [reg(x[1]) if x[0] == 's' else x for x in (l[1] if l[0] == 'L' else [l])]
            for x in l:
                try: t = x and Dialog(x)
                except Bad: t = None
                if t: q.list.append(plainbutton(get(x, 'external_title', get(x, 'title')), integer(d, 'button_width', 150), (6, '', x)))
        y = get(d, 'body'); q.body = [] if y is None else [q.piece(x) for x in (y[1] if y[0] == 'L' else [y])]
        y = get(d, 'inputs'); q.inputs = [Input(x) for x in y[1]] if y else []
    def piece(q, d):
        def msg(t): return (chars(t[1]['contents']), integer(t, 'width', 200)) if get(t, 'contents') else (chars(t), 200)
        if kind(d, ('plain_message', 'item')) == 'plain_message': return msg(d)
        need(get(d, 'item')); t = get(d, 'description')
        return (msg(t) if t else None, integer(d, 'width', 16), integer(d, 'height', 16))
    def message(q, t, w, dx):
        l = wrap(t, w - 8); return w, 9 * len(l) + 8, [(0, 0, dx + trunc2(w) - width(x) // 2, 4 + 9 * i, width(x), 9, plain(x)) for i, x in enumerate(l)]
    def grid(q):
        ws = [x.width for x in q.list]; n = min(q.cols, max(len(ws), 1)); full = len(ws) // n * n; last = ws[full:]
        col = [max([0] + ws[c:full:n]) for c in range(n)]; row = sum(last) + 2 * (max(len(last), 1) - 1)
        if last:
            sp = row - 2 * (n - 1); each = sp // n; ex = int(np.fmod(sp, n)); col = [max(w, each + (c < ex)) for c, w in enumerate(col)]
        x = lambda c: sum(col[:c]) + 2 * c
        p = [(3, i, x(i % n) + trunc2(col[i % n] - w), 22 * (i // n), w, 20) for i, w in enumerate(ws[:full])]
        tw = x(n - 1) + col[-1]; at = trunc2(tw - row)
        for i, w in enumerate(last): p.append((3, full + i, at, 22 * (full // n), w, 20)); at += w + 2
        return tw, max(22 * (full // n + bool(last)) - 2, 0), p
    def layout(q, w, h):
        up = lambda p, x, y: [(a, i, px + x, py + y, *r) for a, i, px, py, *r in p]
        tw = width(q.title); x = trunc2(w - tw - 30); r = (x + tw + 10, 6)
        if r[0] < 0 or r[0] > w - 20 or r[1] > h - 20: r = (max(w - 40, 0), min(5, h))
        e = []
        for i, y in enumerate(q.body):
            if len(y) == 2: e.append(q.message(*y, 0)); continue
            t, iw, ih = y
            if not t: e.append((iw, ih, [(6, i, 0, 0, iw, ih)])); continue
            mw, mh, mp = q.message(*t, 0); hh = max(ih, mh); e.append((iw + 2 + mw, hh, [(6, i, 0, trunc2(hh - ih), iw, ih)] + up(mp, iw + 2, trunc2(hh - mh))))
        for i, y in enumerate(q.inputs):
            if y.k == 'text':
                if y.shown: lw = width(y.label); e.append((max(y.w, lw), 13 + y.h, [(0, 1, 0, 0, lw, 9, plain(y.label)), (1, i, 0, 13, y.w, y.h)]))
                else: e.append((y.w, y.h, [(1, i, 0, 0, y.w, y.h)]))
            elif y.k == 'boolean': cw = 21 + width(y.label); e.append((cw, 17, [(2, i, 0, 0, cw, 17)]))
            else: e.append((y.w, 20, [(4 if y.k == 'single_option' else 5, i, 0, 0, y.w, 20)]))
        if q.k in (2, 4): e.append(q.grid())
        foot = 33 if q.k < 2 or q.foot else 5; bw = max([0] + [x[0] for x in e]); cont = sum(x[1] for x in e) + 10 * max(len(e) - 1, 0)
        ah = max(min(cont, h - 33 - foot), 0); ax = trunc2(w - bw - 20); parts = []; y = 0
        for ew, eh, p in e: parts += up(p, ax + 10 + trunc2(bw - ew), y); y += eh + 10
        nb = len(parts); at = trunc2(w - sum(x.width for x in q.foot) - 8 * max(len(q.foot) - 1, 0))
        for i, x2 in enumerate(q.foot): parts.append((3, len(q.list) + i, at, h - foot + trunc2(foot - 20), x2.width, 20)); at += x2.width + 8
        return (x, 11, *r, ax, min(63, h - foot - ah), bw + 20, ah, cont, nb), parts
    def click(q, a):
        if not a: return None
        if a[0] < 8: return (a[0], a[1], a[2] if len(a) > 2 else None)
        if a[0] == 8:
            out = ''; t = a[1]
            while (i := t.find('$(')) >= 0 and (j := t.find(')', i)) >= 0:
                out += t[:i] + next((x.subst() for x in q.inputs if x.key == t[i+2:j]), ''); t = t[j+1:]
            return (2, out + t, None)
        d = dict(a[2][1]) if a[2] and a[2][0] == 'C' else {}
        for x in q.inputs: d[x.key] = x.tag()
        return (7, a[1], ('C', d))
def codes(b): 
    t = b.decode(); r = ''; i = 0
    while i < len(t):
        if t[i] == '§': i += 2; continue
        r += t[i]; i += 1
    return r
def unhex(h): return bytes.fromhex(h)
def untag(h):
    v = unhex(h); return nbtfile.read(b'\n\0\0' + v[:1] + b'\0\0' + v[1:] + b'\0')[''] if v else None
def norm(v):                # the wrapper of lists of mixed types, and floats as they come back
    if v is None: return None
    if v[0] == 'f': return ('f', struct.pack('>f', v[1]))
    if v[0] == 'C': return ('C', {k: norm(x) for k, x in v[1].items()})
    return ('L', [norm(x) for x in v[1]]) if v[0] == 'L' else (v[0], list(v[1]) if v[0] in 'BIJ' else v[1])
def check():
    f = open(D + 'cases.bin', 'rb'); u = lambda: struct.unpack('<I', f.read(4))[0]
    rd = lambda t: nbtfile.read(b'\n\0\0' + t[:1] + b'\0\0' + t[1:] + b'\0')['']
    for _ in REG: f.read(u())
    n = u(); got = open(D + 'out.txt').read().split('case\n')[1:]; assert len(got) == n, (len(got), n)
    bad = none = parts = clicks = 0
    np.seterr(all='ignore')
    for i in range(n):
        w, h, ln = u(), u(), u(); vals = [struct.unpack('<If32s', f.read(40)) for _ in range(6)]; d = rd(f.read(ln)); err = []
        try: q = Dialog(d)
        except Bad: q = None
        lines = got[i].splitlines()
        if q is None or lines == ['none']:
            none += q is None
            if (q is None) != (lines == ['none']): bad += 1; print(i, 'model', q, 'got', lines[:2], d)
            continue
        want = ['D %d %d %d %d' % (q.k, q.esc, q.pause, q.after)]; lay, ps = q.layout(w, h); want.append('L ' + ' '.join(map(str, lay)))
        def text(l): a = l.split(' '); return ' '.join(a[:-1]) + ' ' + codes(unhex(a[-1][1:]))
        for p in ps: want.append('P ' + ' '.join(map(str, p[:6])) + ' ' + (p[6] if len(p) > 6 else '')); parts += 1
        def vs(): return ['V ' + x.message() for x in q.inputs if x.k in ('single_option', 'number_range')]
        want += vs()
        for x, (o, sl, t) in zip(q.inputs, vals):
            if x.k == 'text' and x.max >= 32: x.v = t.split(b'\0')[0].decode()
            elif x.k == 'boolean': x.v = o
            elif x.k == 'single_option': x.v = o % len(x.o)
            elif x.k == 'number_range': x.v = f32(sl)
        want += vs()
        cancel = {0: 0, 1: 1}.get(q.k, len(q.list) if q.foot else -1); want.append('E %d' % cancel)
        have = [l if l[0] in 'DLE' else text(l) if l[0] in 'PV' else None for l in lines if l[0] != 'C']
        cl = [l for l in lines if l[0] == 'C']; bs = q.list + q.foot
        # texts may hold line feeds in the model only where they are printed as they are
        if have != want:
            k = next((k for k in range(max(len(have), len(want))) if have[k:k+1] != want[k:k+1]), 0); err.append(('have', have[k:k+2], 'want', want[k:k+2]))
        if len(cl) != len(bs): err.append(('buttons', len(cl), len(bs)))
        for l, x in zip(cl, bs):
            _, wd, lb, a, t, g = l.split(' '); c = q.click(x.act); clicks += c is not None
            have = (int(wd), codes(unhex(lb[1:])), int(a), unhex(t[1:]).decode(), norm(untag(g[1:])))
            ww = (x.width, plain(x.label), *((0, '', None) if c is None else (c[0], c[1], norm(c[2]))))
            if have != ww: err.append(('button have', have, 'want', ww))
        if err:
            bad += 1
            if bad < 6: print(i, (w, h), err[:3])
    print(f'{n} dialogs, {none} that cannot be read, {parts} parts, {clicks} clicks: {bad} differ'); return bad != 0
if __name__ == '__main__':
    if sys.argv[1:] == ['make']: make()
    else: sys.exit(check())
