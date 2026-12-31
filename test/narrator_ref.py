"""The narrator worked out a second time from Horizon's horizon-narrator (lib.rs, speech.rs, screen.rs) and screen_narrator.rs,
for test/t_narrator.s.
  python3 test/narrator_ref.py make    writes build/t_narrator/cases.bin and what is to be said
  python3 test/narrator_ref.py         compares build/t_narrator/out.txt; deletes all three when it is right
The sentences of real screens are written down here by hand, from screen_info.rs and widgets.rs."""
import json, os, random, struct, sys, zipfile
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
sys.path.insert(0, 'tools/pack')
B = 'build/t_narrator/'
import export
EN = json.loads(zipfile.ZipFile(export.client_jar()).read('assets/minecraft/lang/en_us.json'))
with zipfile.ZipFile(export.client_jar()) as z:
    TYPES = {'minecraft:' + n.split('/')[-1][:-5]: json.loads(z.read(n))['narration'] for n in z.namelist()
             if n.startswith('data/minecraft/chat_type/') and n.endswith('.json')}
def nbt(d):                         # a compound as a file has it, its name empty
    def s(t): b = t.encode(); return struct.pack('>H', len(b)) + b
    def body(v):
        if isinstance(v, str): return 8, s(v)
        if isinstance(v, list): return 9, struct.pack('>bi', 8, len(v)) + b''.join(s(x) for x in v)
        return 10, b''.join(bytes([body(x)[0]]) + s(k) + body(x)[1] for k, x in v.items()) + b'\0'
    return b'\x0a\0\0' + body(d)[1]
f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]

def fmt(t, args):
    o, i, n = '', 0, 0
    while i < len(t):
        if t[i] != '%': o += t[i]; i += 1; continue
        i += 1
        if t[i:i+1] == '%': o += '%'; i += 1; continue
        if t[i:i+1].isdigit() and t[i+1:i+2] == '$': k = int(t[i]) - 1; i += 2
        else: k = n; n += 1
        assert t[i] in 'sd', t
        i += 1
        o += str(args[k]) if k < len(args) and args[k] is not None else ''
    return o
def tr(key, *args): return fmt(EN.get(key, key), args)
def plain(s):                       # Text.plain: without the codes of colors
    o, i = '', 0
    while i < len(s):
        if s[i] == '\xa7': i += 2
        else: o += s[i]; i += 1
    return o

# ---- GameNarrator and its thread
OFF, ALL, CHAT, SYSTEM = range(4)
class Narrator:
    def __init__(s):
        s.opt = dict(narrator=0, narratorHotkey=1, chatVisibility=0, soundCategory_master=1.0, soundCategory_voice=1.0)
        s.log, s.voice, s.pending, s.calls, s.held = [], False, [], [], 0
        s.types, s.line = {}, None
    def send(s, c):
        if not s.voice: return
        if c[0] != 0: s.pending = []
        elif len(s.pending) == 32: del s.pending[1 if s.pending[0][0] != 0 else 0]
        s.pending.append(c)
        s.pump()
    def pump(s):
        while s.pending and (s.held < 2 or s.pending[0][0] != 0):
            s.calls.append(s.pending.pop(0))
            if s.held: s.held = 2
    def hold(s, on): s.held = on; s.pump()     # from the next sentence on the voice goes on speaking
    def vol(s): return f32(f32(s.opt['soundCategory_master']) * f32(s.opt['soundCategory_voice']))
    def write(s, m, now):
        s.log.append(m)
        s.send((1 if now else 0, '%.3f' % s.vol(), m))
    def queued(s, m, wants):
        m = plain(m)
        if s.opt['narrator'] in wants and m: s.write(m, False)
    def chat(s, m): s.queued(m, (ALL, CHAT))
    def system_chat(s, m): s.queued(m, (ALL, CHAT, SYSTEM))
    def system(s, m): s.queued(m, (ALL, SYSTEM))
    def now(s, m):
        m = plain(m)
        if s.opt['narrator'] in (ALL, SYSTEM) and m: s.write(m, True)
    def clear(s):
        if s.opt['narrator'] != OFF: s.send((2, '0.000', ''))
    def update(s):
        s.write(tr('options.narrator') + ' : ' + tr('options.narrator.' + ('off', 'all', 'chat', 'system')[s.opt['narrator']]), True)
    # what play.s and the screens hand over
    def decorate(s, id, *who):      # sender, target, content
        key, params = s.types.get(id, ('chat.type.text.narrate', 0b111000))
        s.line = tr(key, *[(who + (None,))[params >> 2 * i & 3] for i in range(3)])
    def said(s, m, flags, next):
        line, s.line = s.line, None
        if next == 2: return
        if next == 1: return s.now(m)
        hidden = s.opt['chatVisibility']
        if hidden == 2 or hidden == 1 and not flags & 1: return
        if line is not None: return s.chat(line)
        if flags & 1: return s.system_chat(m)
        p = plain(m)
        if p[:1] == '<' and '> ' in p:
            a, b = p[1:].split('> ', 1)
            return s.chat(tr('chat.type.text.narrate', a, b))
        s.chat(m)

# ---- ScreenNarrationCollector, Screen, ScreenNarrator
MAX, MIN = 1 << 62, -(1 << 62)
TITLE, POSITION, HINT, USAGE = range(4)
MOUSE, KEYBOARD, SYS = range(3)
NONE, IMOUSE, ARROW, TAB = range(4)
BUTTON, NAMED, SLIDER, CYCLE, NAMEDCYCLE, EDIT, TEXT, LIST, TABS, ROWS = range(10)
def find(entries, last):
    best = low = None
    for i, (key, p) in enumerate(entries):
        if p == 2:
            if key != last: return i, p
            low = i, p
        elif p > (best[1] if best else 0): best = i, p
    return best or low
class Open:
    def __init__(s, id, gui, now):
        s.id, s.gui, s.repeat, s.rowlast = id, gui, now, {}
        s.gen, s.entries = 0, {}
        s.suppress, s.next, s.trigger, s.last = MIN, MAX, SYS, None
    def schedule(s, now, delay, lift, trigger):
        s.next, s.trigger = now + delay, trigger
        if lift: s.suppress = MIN
class Screens:
    def __init__(s): s.open, s.frame, s.input, s.click, s.cursor, s.join = None, None, NONE, None, None, None
    # events
    def moved(s, now):
        if s.open: s.open.schedule(now, 750, False, MOUSE)
    def action(s, now):
        if s.open: s.open.schedule(now, 200, True, MOUSE)
    def key(s, now, vk):
        if vk == 48 or 123 <= vk <= 126: s.input, s.click = TAB if vk == 48 else ARROW, None
        if s.open: s.open.schedule(now, 200, True, KEYBOARD)
    def inside(s, n):
        x, y, w, h = n['rect']
        return x <= s.at[0] < x + w and y <= s.at[1] < y + h
    def button(s, now, b, down):
        s.input = IMOUSE
        if not down or not s.open: return
        if b == 0:
            top = next((n for n in s.frame['items'] if not n['parent'] and n['active'] and s.inside(n)), None)
            if top:
                s.click = top['key']
                if top['what'] == ROWS:
                    c = next((n for n in s.kids(top) if n['active'] and s.inside(n)), None)
                    if c: s.click = c['key']
        s.action(now)
    # what a widget is
    def kids(s, l): return [n for n in s.frame['items'] if n['parent'] and n['parent'][0] == l['key']]
    def focused(s, n):
        return n['focused'] or s.click == n['key'] or n['what'] == ROWS and any(s.focused(c) for c in s.kids(n))
    def hovered(s, n):
        if s.init: return False
        if n['what'] >= LIST: return n['hrow'] >= 0
        return s.inside(n) if n['hovered'] is None else n['hovered']
    def priority(s, n): return 2 if s.focused(n) else 1 if s.hovered(n) else 0
    # the narration
    def add(s, kind, depth, text):
        e = s.open.entries.setdefault((kind, depth), [None, -1, False])
        if e[0] != text: e[0], e[2] = text, False
        elif e[1] + 1 != s.open.gen: e[2] = False
        e[1] = s.open.gen
    def run(s, everything, trigger, init):
        o, f = s.open, s.frame
        s.init, s.trigger = init, trigger
        o.gen += 1
        s.add(TITLE, 0, f['title'])
        if f['usage'] is not None: s.add(USAGE, 0, f['usage'])
        if f['message'] is not None: s.add(TITLE, 1, f['message'])
        if f['widgets']: s.widget()
        said = []
        for k in sorted(o.entries):
            e = o.entries[k]
            if e[1] == o.gen and (everything or not e[2]): said.append(e[0]); e[2] = True
        return '. '.join(said)
    def widget(s):
        o = s.open
        act = sorted((n for n in s.frame['items'] if not n['parent'] and n['active']), key=lambda n: n['order'])
        got = find([(n['key'], s.priority(n)) for n in act], o.last)
        if got:
            i, p = got
            if p == 2: o.last = act[i]['key']
            if len(act) > 1:
                s.add(POSITION, 0, tr('narrator.position.screen', i + 1, len(act)))
                if p == 2: s.add(USAGE, 0, tr('narration.component_list.usage'))
            s.narrate(act[i], 1)
        elif s.frame['navigation']: s.add(USAGE, 0, tr('narrator.screen.usage'))
    def narrate(s, n, d):
        w, focus = n['what'], s.focused(n)
        how = 'focused' if focus else 'hovered'
        if w in (LIST, TABS):
            row = (n['hrow'], n['a'], n['hint']) if n['hrow'] >= 0 and not s.init else (n['srow'], n['b'], n['hint2']) if n['srow'] >= 0 else None
            if row:
                if n['total'] > 1: s.add(POSITION, d + 1, tr('narrator.position.' + ('list' if w == LIST else 'tab'), row[0] + 1, n['total']))
                s.add(TITLE, d, row[1] if w == LIST else tr('gui.narrate.tab', row[1]))
                if w == TABS and row[2] is not None: s.add(HINT, d, row[2])
            if focus: s.add(USAGE, d, tr('narration.selection.usage' if w == LIST else 'narration.tab_navigation.usage'))
            return
        if w == ROWS:
            row = n['hrow'] if n['hrow'] >= 0 and not s.init and s.trigger != KEYBOARD else None
            if row is None: row = next((c['parent'][1] for c in s.kids(n) if s.focused(c)), None)
            if row is None: return
            kids = [c for c in s.kids(n) if c['parent'][1] == row]
            got = find([(c['key'], s.priority(c)) for c in kids], s.open.rowlast.get((n['key'], row)))
            if got:
                i, p = got
                if p == 2: s.open.rowlast[n['key'], row] = kids[i]['key']
                if len(kids) > 1: s.add(POSITION, d + 1, tr('narrator.position.object_list', i + 1, len(kids)))
                s.narrate(kids[i], d + 2)
            if n['total'] > 1: s.add(POSITION, d, tr('narrator.position.list', row + 1, n['total']))
            return
        s.add(TITLE, d, tr('gui.narrate.button', n['a']) if w in (BUTTON, CYCLE) else tr('gui.narrate.slider', n['a']) if w == SLIDER
              else tr('gui.narrate.editBox', n['a'], n['b']) if w == EDIT else n['a'])
        if n['active']:
            if w in (BUTTON, NAMED): s.add(USAGE, d, tr('narration.button.usage.' + how))
            if w in (CYCLE, NAMEDCYCLE): s.add(USAGE, d, tr('narration.cycle_button.usage.' + how, n['b']))
            if w == SLIDER: s.add(USAGE, d, tr('narration.slider.usage.' + (how if not focus or s.input in (IMOUSE, TAB) else 'focused.keyboard_cannot_change_value')))
        if n['hint'] and (not n['tip'] or s.hovered(n)): s.add(HINT, d, n['hint'])
    # a frame
    def step(s, now, gui, cursor, frame, say):
        was, s.frame = s.frame, frame
        s.at = cursor
        if frame is None:
            if s.open and s.open.id >> 56 == 24: say(tr('narrator.ready_to_play'))
            s.open, s.join = None, None
            return
        id = frame['id']
        if id >> 56 != 7: s.join = None
        elif s.join is None or now - s.join > 2000: s.join = now; say(tr('narrator.joining'))
        if s.open and s.open.id == id and s.cursor != cursor: s.moved(now)
        s.cursor = cursor
        opened = not s.open or s.open.id != id
        resized = not opened and s.open.gui != gui
        if opened:
            if not s.open: s.input = NONE
            s.click, s.open = None, Open(id, gui, now)
        elif resized: s.open.gui, s.open.last, s.open.rowlast, s.click = gui, None, {}, None
        o = s.open
        if opened or resized:
            say(s.run(True, SYS, True))
            o.suppress = MAX if s.input in (ARROW, TAB) else now + 2000
        if frame['repeat'] and now - o.repeat > frame['repeat']:
            o.repeat = now
            say(s.run(False, SYS, False))
        if now > o.next and now > o.suppress:
            o.next = MAX
            say(s.run(False, o.trigger, False))

# ---- the file of the cases
class File:
    def __init__(s): s.ops, s.texts, s.at, s.want = b'', b'\0' * 8, {}, []
    def text(s, t):                 # its place, once the operations are known to start behind the texts
        if t is None: return 0
        if t not in s.at: s.at[t] = len(s.texts); s.texts += t.encode() + b'\0'
        return s.at[t]
    def blob(s, b): s.texts += b; return len(s.texts) - len(b)
    def op(s, what, data=b''):
        data += b'\0' * (-len(data) % 8)
        s.ops += struct.pack('<2I', what, len(data)) + data
    def save(s, name):
        s.texts += b'\0' * (-len(s.texts) % 16)
        open(name, 'wb').write(struct.pack('<2I', len(s.texts), len(s.texts) + len(s.ops)) + s.texts[8:] + s.ops)
class Play:
    """does everything in the file and here"""
    def __init__(s): s.last = None; s.f, s.n, s.s, s.now, s.gui, s.mouse, s.seen, s.drained, s.want, s.frame = File(), Narrator(), Screens(), 5000, (427, 240), (0, 0), 0, 0, [], None
    def end(s, name):               # what this operation has to say
        s.want.append((name, s.n.log[s.seen:])); s.seen = len(s.n.log)
    def op(s, what, *u, name=''): s.f.op(what, struct.pack('<%dI' % len(u), *[v & 0xffffffff for v in u])); s.end(name)
    def where(s): return (s.now,) + s.mouse + s.gui
    def drain(s):
        s.op(9, len(s.n.calls)); s.want[-1] = ('voice', [], s.n.calls[s.drained:]); s.drained = len(s.n.calls)
    def opt(s, k, v, tell=False):
        s.n.opt[k] = v
        d = isinstance(v, float)
        if tell and k == 'narrator': s.n.update()
        s.f.op(4, struct.pack('<2I8sI', s.f.text(k), d, struct.pack('<d' if d else '<q', v), tell)); s.end('option %s %s' % (k, v))
    def say(s, i, t=''):
        (s.n.chat, s.n.system_chat, s.n.system, s.n.now, lambda _: s.n.clear())[i](t)
        s.op(5, i, s.f.text(t), name='say %d %r' % (i, t))
    def line(s, action, t, flags=0, next=0):
        if action: (s.n.system, s.n.now, lambda _: 0)[next](t)
        else: s.n.said(t, flags, next)
        s.op(6, action, s.f.text(t), flags, next, name='line %r %d %d' % (t, flags, next))
    def dec(s, id, a, b, c): s.n.decorate(id, a, b, c); s.op(7, id, s.f.text(a), s.f.text(b), s.f.text(c))
    def forget(s): s.n.line = None; s.op(7, -1, 0, 0, 0)
    def type(s, id, key, p): s.n.types[id] = key, p; s.op(8, id, s.f.text(key), p)
    def entry(s, id, name, half=None):          # a chat type of a server; without its own words, of the game's data pack
        b = b''
        if half is not None:
            b = nbt({'chat': {'translation_key': 'wrong', 'parameters': ['target']}, 'narration': half})
        elif name in TYPES: half = TYPES[name]
        if half and 'translation_key' in half:
            k = [('sender', 'target', 'content').index(x) for x in half.get('parameters', [])] + [3] * 3
            s.n.types[id] = half['translation_key'], k[0] | k[1] << 2 | k[2] << 4
        else: s.n.types.pop(id, None)           # what is not known is read as a line of the chat
        s.op(19, id, s.f.text(name), s.f.blob(b), len(b))
    def hold(s, on): s.n.hold(on); s.op(10, on)
    def scene(s, f):
        s.frame = f
        if f is None: return s.op(1, 0, 0)
        d = struct.pack('<Q2I3Q2I', f['id'], f['repeat'], len(f['items']), s.f.text(f['title']), s.f.text(f['usage']), s.f.text(f['message']), f['widgets'] | f['navigation'] << 1, 0)
        for n in f['items']:
            fl = n['active'] | n['focused'] << 1 | (n['hovered'] is not None) << 2 | bool(n['hovered']) << 3 | n['tip'] << 4
            p = n['parent'] or (0, 0)
            d += struct.pack('<Q2I4i2iQ4QI2iI', n['key'], n['what'], fl, *n['rect'], n['order'], p[1], p[0], *[s.f.text(n[k]) for k in ('a', 'b', 'hint', 'hint2')], n['total'], n['hrow'], n['srow'], 0)
        s.f.op(1, d); s.end('scene')
    def draw(s, name=''): s.s.step(s.now, s.gui, s.mouse, s.frame, s.n.now); s.op(2, *s.where(), name=name or 'frame at %d' % s.now)
    def tell(s, *a, name='event'): s.op(3, *s.where(), *a, name=name)
    def key(s, vk):
        if vk == 'cmd b':
            if s.n.opt['narratorHotkey']:
                was = s.n.opt['narrator']
                s.n.opt['narrator'] = (was + 1) % 4
                s.n.update()
            s.s.key(s.now, 11)
            return s.tell(2, 11, 2)
        s.s.key(s.now, vk); s.tell(2, vk, 0)
    def click(s, b=0, down=1): s.s.at = s.mouse; s.s.button(s.now, b, down); s.tell(3, b, down)
    def scroll(s): s.s.action(s.now); s.tell(4, 0, 0)

def item(what, key, rect, a='', b=None, active=True, focused=False, hovered=None, order=0, parent=None, hint=None, hint2=None, tip=False, total=0, hrow=-1, srow=-1):
    return dict(what=what, key=key, rect=rect, a=a, b=b, active=active, focused=focused, hovered=hovered, order=order, parent=parent,
                hint=hint, hint2=hint2, tip=tip, total=total, hrow=hrow, srow=srow)
def screen(id, title, items=(), usage=None, message=None, widgets=True, navigation=True, repeat=0):
    return dict(id=id, title=title, items=list(items), usage=usage, message=message, widgets=widgets, navigation=navigation, repeat=repeat)

def random_screen(r, id):
    word = lambda: r.choice(('Done', 'Cancel', 'FOV: 70', 'Übersicht', 'a "b"', 'Seed', '\xa7cRed\xa7r one', 'Page %s', 'x' * r.randrange(1, 40), 'é→'))
    items, key = [], 1
    rect = lambda: (r.randrange(0, 300), r.randrange(0, 200), r.randrange(1, 200), r.randrange(1, 60))
    maybe = lambda t, p=.3: t if r.random() < p else None
    def plain_one(**k):
        nonlocal key
        key += 1
        return item(r.randrange(7), key, rect(), word(), word(), r.random() < .8, r.random() < .1, r.choice((None, None, None, True, False)),
                    hint=maybe(r.choice(('', 'A hint', 'Another'))), tip=r.random() < .5, **k)
    for _ in range(r.randrange(0, 6)):
        k = r.random()
        if k < .7 or k >= .85 and any(i['what'] == ROWS for i in items): items.append(plain_one(order=r.randrange(-2, 3)))
        elif k < .85:
            key += 1
            n = r.randrange(0, 5)
            items.append(item(r.choice((LIST, TABS)), key, rect(), word(), word(), focused=r.random() < .2, order=r.randrange(-2, 3), total=n, hint=maybe('h'), hint2=maybe(''),
                              hrow=r.randrange(-1, max(n, 1)), srow=r.randrange(-1, max(n, 1))))
        else:
            key += 1
            n = r.randrange(0, 5)
            l = 5000                # a screen has one such list
            items.append(item(ROWS, l, rect(), order=r.randrange(-2, 3), total=n, hrow=r.randrange(-1, max(n, 1))))
            kids = [plain_one(parent=(l, row)) for row in range(n) for _ in range(r.randrange(0, 4))]
            items += kids
    r.random() < .3 and r.shuffle(items)
    return screen(id, r.choice(('', 'Options', word())), items, maybe('How to'), maybe('Message to send: hi', .2), r.random() < .9, r.random() < .8, r.choice((0, 0, 0, 2000, 500)))

def make():
    r = random.Random(2614)
    p = Play()
    # --- what is said at all, and when it interrupts: lib.rs
    for v in range(4):
        p.opt('narrator', v, True)
        for i in range(5): p.say(i, 'one \xa76two %d' % i); p.say(i, '')
    p.opt('narrator', ALL)
    for t in ('a' * 300, '\xa7', '\xa7c', 'x\xa7', 'Ünï → ✓ 😀', ' '): p.say(1, t)
    # --- the lines of the chat
    p.type(3, 'chat.type.team.sent', 0b100001)
    p.type(5, 'chat.type.announcement', 0b111000)
    p.type(6, 'no.such.key %s', 0b100000)
    for v in (0, 1, 2):
        p.opt('chatVisibility', v)
        for next in (0, 1, 2):
            for flags in (0, 1, 2, 3):
                for t in ('<Steve> hello', '<Steve> a> b', '<a>b', '<', 'Steve joined the game', '\xa7e<Al\xa7rex> \xa7lhi', '', '> x', '<> y'): p.line(0, t, flags, next)
            p.line(1, 'You mounted', 0, next)
            for id in (0, 3, 5, 6, 300):
                p.dec(id, 'Steve', 'Team', 'hi %s'); p.line(0, '<Steve> hi', 0, next)
                p.dec(id, 'Steve', None, 'hi'); p.line(0, 'x', 1, next)
                p.dec(id, 'Steve', None, 'hi'); p.forget(); p.line(0, 'shown another way', 0, next)
    p.opt('chatVisibility', 0)
    assert len(TYPES) >= 7
    N = list(TYPES) + ['minecraft:none', 'other:chat']
    HALVES = [{}, {'translation_key': 'chat.type.team.sent', 'parameters': ['target', 'sender', 'content']}, {'parameters': ['content'], 'translation_key': 'chat.type.emote'},
              {'translation_key': 'chat.type.announcement'}, {'translation_key': '%s to %s: %s', 'parameters': ['content', 'content', 'target']}]
    for i, (name, half) in enumerate([(n, None) for n in N] + [(n, h) for n in N[-3:] for h in HALVES]):
        p.entry(i % 9, name, half)
        p.dec(i % 9, 'Steve', 'Team', 'hi there'); p.line(0, '<Steve> hi there')
    # --- Horizon's own tests of screens
    but = lambda key, m, y, **k: item(BUTTON, key, (100, y, 200, 20), m, **k)
    title = screen(1 << 56, 'Title Screen', [but(1, 'Singleplayer', 100), but(2, 'Multiplayer', 124), but(3, 'Options...', 148)])
    p.scene(title); p.draw('title')
    assert p.want[-1][1] == ['Title Screen. Use mouse cursor or Tab button to select element'], p.want[-1]
    p.now += 100; p.mouse = (150, 110); p.draw()
    p.now += 2100; p.draw('hover')
    assert p.want[-1][1] == ['Singleplayer button. Screen element 1 out of 3. Left-click to activate'], p.want[-1]
    # --- at random
    for case in range(700):
        p.opt('narrator', r.choice((ALL, ALL, ALL, ALL, SYSTEM, CHAT, OFF)))
        ids = [r.choice((1, 1, 7, 10, 15, 24)) << 56 | r.randrange(1, 9) for _ in range(3)]
        for _ in range(r.randrange(10, 45)):
            k = r.random()
            p.now += r.choice((1, 16, 16, 50, 199, 200, 201, 749, 750, 751, 1999, 2000, 2001, 5000))
            if k < .22: p.scene(random_screen(r, r.choice(ids)))
            elif k < .26: p.scene(None)
            elif k < .28: p.gui = r.choice(((427, 240), (640, 360)))
            elif k < .5: p.mouse = r.randrange(0, 420), r.randrange(0, 240)
            if .5 < k < .6 and p.frame is p.last: p.click(r.choice((0, 0, 0, 1)), r.choice((1, 1, 0)))
            elif .6 < k < .72: p.key(r.choice((48, 48, 123, 124, 125, 126, 36, 11)))
            elif .72 < k < .75: p.scroll()
            p.draw(); p.last = p.frame
        p.scene(None); p.draw(); p.last = None
    # --- the hotkey: over a screen that was open while the narrator was off, two seconds later
    p.opt('narrator', OFF); p.op(12)
    p.mouse, p.gui = (0, 0), (427, 240)
    # --- the screens of screens.s
    screens(p)
    # --- the voice and its queue: speech.rs
    p.n.voice = True
    p.opt('narrator', OFF)
    p.op(11, 2, 1)
    p.opt('narrator', ALL, True); p.drain()
    for case in range(60):
        p.opt('soundCategory_master', r.choice((1.0, .5, 0.0))); p.opt('soundCategory_voice', r.choice((1.0, .25)))
        p.opt('narrator', r.choice((ALL, ALL, ALL, CHAT, SYSTEM)))
        p.hold(1); p.say(1, 'playing'); p.drain()
        for i in range(r.choice((3, 31, 32, 33, 60))): p.say(r.choice((0, 1, 1, 2)), 'message %d.%d' % (case, i))
        k = r.randrange(5)
        if k == 0: p.say(4)
        if k == 1: p.say(3, 'now')
        if k == 2: p.opt('narrator', OFF, True)
        p.drain()
        if k < 3: p.say(1, 'after'); p.drain()
        p.hold(0); p.drain()
    p.f.save(B + 'cases.bin')
    json.dump(p.want, open(B + 'want.json', 'w'))

SC = dict(title=1, worlds=2, create=3, servers=4, svedit=5, connect=7, options=10, video=11, sound=12, controls=13, keys=15, access=17,
          pause=19, death=20, chat=21, loading=24, read=30, bookedit=35)
UI = dict(worlds=40, servers=48, nworlds=56, nservers=60, flags=64, progress=148)
def screens(p):
    f, t = p.f, tr
    def on(what, *u, say=()):       # one operation with the sentences it has to bring
        for x in say: p.n.log.append(x)
        p.op(what, *u, name='screens %d %r' % (what, u))
    def draw(ms, *say, mouse=None):
        p.now += ms
        if mouse: p.mouse = mouse
        on(14, *p.where(), say=say)
    def at(x, y, *say): draw(2500, mouse=(x, y)); draw(800, *say)
    def key(vk, *say, mods=0): on(15, vk, mods, say=say)
    def click(x, y, *say): p.mouse = x, y; on(16, 0, 1, x, y, say=say); on(16, 0, 0, x, y)
    def show(name, *say): on(13, SC[name], 1); draw(50, *say)
    def poke(where, n, v, *more): on(17, UI[where], n, v & 0xffffffff, 0, *more)
    def blob(b): f.texts += b'\0' * (-len(f.texts) % 8); a = len(f.texts); f.texts += b; return a
    join = lambda *a: '. '.join(a)
    n = lambda i, of: t('narrator.position.screen', i, of)
    row = lambda i, of: t('narrator.position.list', i, of)
    col = lambda i, of: t('narrator.position.object_list', i, of)
    button = lambda k, *a: t('gui.narrate.button', t(k, *a))
    of = lambda k, v: t('options.generic_value', t(k), t(v))
    PRESS, DRAG, HOW, NEXT = t('narration.button.usage.hovered'), t('narration.slider.usage.hovered'), t('narrator.screen.usage'), t('narration.component_list.usage')
    to = lambda k: t('narration.cycle_button.usage.hovered', t(k))
    # Command and B: all, chat, system, off. Over a screen that was open all along it tells the screen two seconds later
    draw(10)
    says = lambda k: t('options.narrator') + ' : ' + t('options.narrator.' + k)
    key(11, says('all'), mods=2); key(11, says('chat'), mods=2); key(11, says('system'), mods=2); key(11, says('off'), mods=2); key(11)
    show('title'); key(11, says('all'), mods=2)
    draw(1999); draw(2)
    at(150, 113, join(button('menu.singleplayer'), n(1, 5), PRESS))
    show('title', join(t('narrator.screen.title'), HOW))
    at(150, 137, join(button('menu.multiplayer'), n(2, 5), PRESS))
    at(150, 233, HOW)
    # words: a field has the focus, so it is told again and again; what is typed is told
    show('create', join(t('selectWorld.create'), t('gui.narrate.editBox', t('selectWorld.enterName'), ''), n(2, 7), NEXT))
    key(11, mods=2)                 # not while there is a field to type in
    draw(300)
    at(150, 5, join(t('gui.narrate.tab', t('createWorld.tab.game.title')), n(1, 7), t('narrator.position.tab', 1, 3), ''))
    at(150, 77, join(t('gui.narrate.button', of('selectWorld.gameMode', 'selectWorld.gameMode.survival')), n(3, 7), t('selectWorld.gameMode.survival.info'), to('selectWorld.gameMode.hardcore')))
    at(150, 137, join(t('gui.narrate.button', of('selectWorld.allowCommands.new', 'options.off')), n(5, 7), t('selectWorld.allowCommands.info'), to('options.on')))
    # a world and two servers
    import time
    played = 1766998800123
    day = time.strftime('%a %b %d %H:%M:%S %Z %Y', time.localtime(played // 1000))
    w = [('Skyblock', 0, 2), ('Hard one', 0, 1), ('Museum', 1, 0)]
    base = len(f.texts)
    names = [f.text(x[0]) for x in w]; ver = f.text('26.4.1')
    a = blob(b''.join(struct.pack('<QQqIIQQQQ', nm, nm, played, m, fl, ver, 0, 0, 0) for nm, (_, m, fl) in zip(names, w)))
    poke('worlds', 9, a, 9, 0, *[a + 64 * i + o for i in range(3) for o in (0, 8, 32)]); poke('nworlds', 4, 3)
    entry = lambda name, *what: t('narrator.select', t('narrator.select.world_info', name, day, ', '.join(what + (t('selectWorld.version') + ' 26.4.1',))))
    show('worlds', join(t('selectWorld.title'), t('gui.narrate.editBox', t('selectWorld.search'), ''), n(1, 4), NEXT))
    at(150, 60, join(entry('Skyblock', t('gameMode.survival'), t('selectWorld.commands')), n(2, 4), row(1, 3)))
    at(150, 95, join(entry('Hard one', t('gameMode.hardcore')), row(2, 3)))
    at(150, 131, join(entry('Museum', t('gameMode.creative')), row(3, 3)))
    names = [f.text(x) for x in ('Home', 'Far away')]
    motd = f.text('A Server')
    a = blob(struct.pack('<QQQQIIiiQQ', names[0], names[0], motd, ver, 1, 23, 4, 20, 0, 0) + struct.pack('<QQQQIIiiQQ', names[1], names[1], 0, 0, 0, 0, 0, 0, 0, 0))
    poke('servers', 9, a, 8, 0, *[a + 64 * i + o for i in range(2) for o in (0, 8, 16, 24)]); poke('nservers', 4, 2)
    show('servers', join(t('multiplayer.title'), HOW))
    at(150, 45, join(t('narrator.select', 'Home'), t('multiplayer.status.online'), t('multiplayer.status.ping.narration', 23), t('multiplayer.status.motd.narration', 'A Server'),
                     t('multiplayer.status.player_count.narration', 4, 20), n(1, 5), row(1, 2)))
    at(150, 81, join(t('narrator.select', 'Far away'), t('multiplayer.status.pinging'), row(2, 2)))
    # the options: rows with widgets, and what a click changes
    show('options', join(t('options.title'), HOW))
    at(150, 29, join(t('gui.narrate.slider', of('options.fov', 'options.fov.min')), n(1, 8), DRAG))
    show('controls', join(t('controls.title'), HOW))
    at(300, 50, join(button('controls.keybinds'), n(2, 3), row(1, 6), col(2, 2), PRESS))
    show('access', join(t('options.accessibility.title'), HOW))
    at(150, 65, join(t('gui.narrate.button', of('options.showSubtitles', 'options.off')), n(1, 2), row(2, 12), col(1, 2), t('options.showSubtitles.tooltip') if 'options.showSubtitles.tooltip' in EN else '', to('options.on')))
    # keys: Tab and the arrows
    show('pause', join(t('menu.game'), HOW))
    key(48); draw(201, join(button('menu.returnToGame'), n(1, 3), NEXT, t('narration.button.usage.focused')))
    key(48); draw(201, join(button('menu.options'), n(2, 3)))
    # loading, joining, dying
    poke('progress', 4, struct.unpack('<I', struct.pack('<f', .259))[0])
    show('loading', t('loading.progress', 25)); draw(1999); draw(2)
    poke('progress', 4, struct.unpack('<I', struct.pack('<f', .5))[0]); draw(1990); draw(20, t('loading.progress', 50))
    on(13, 0, 1); draw(16, t('narrator.ready_to_play'))
    show('connect', t('narrator.joining'), join('', HOW)); draw(1999); draw(2, t('narrator.joining'))
    show('death', join(t('deathScreen.title'), HOW))
    show('chat', join(t('chat_screen.title'), t('chat_screen.usage')))
    # a book and quill: its page has the focus
    page = lambda i, of: join(t('book.edit.title'), t('book.pageIndicator', i, of))
    on(13, 0, 1); draw(16); on(18)
    draw(50, join(page(1, 1), t('gui.narrate.editBox', '', ''), n(1, 4), NEXT))
    at(240, 165, join(button('book.page_button.next'), n(2, 4), PRESS))
    on(13, 0, 1); draw(16)

def compare():
    want = json.load(open(B + 'want.json'))
    got = []
    for l in open(B + 'out.txt', encoding='utf-8', newline='\n').read().split('\n'):
        if l[:1] == '@': got.append(([], []))
        elif l[:1] == 'S': got[-1][0].append(l[1:])
        elif l[:1] == 'V': got[-1][1].append(l[1:])
        elif l: (got[-1][0] or [''])[-1] += '\n' + l
    bad = 0
    def fail(*a):
        nonlocal bad
        bad += 1
        if bad <= 12: print(*a, sep='\n  ')
    if len(got) != len(want): fail('operations', len(got), len(want))
    voice, said = [], 0
    for i, (g, w) in enumerate(zip(got, want)):
        said += len(g[0])
        if g[0] != w[1]: fail('%d %s' % (i + 1, w[0]), 'said %r' % g[0], 'want %r' % w[1])
        voice += g[1]
        if len(w) > 2:
            v = ['%d %s %s' % tuple(c) for c in w[2]]
            if voice != v: fail('%d the voice' % (i + 1), 'heard %r' % voice[-6:], 'want %r' % v[-6:])
            voice = []
    print('narrator: %d operations, %d sentences, %d wrong' % (len(want), said, bad))
    if bad: sys.exit(1)
    for f in 'cases.bin', 'out.txt', 'want.json': os.remove(B + f)
make() if sys.argv[1:] == ['make'] else compare()
