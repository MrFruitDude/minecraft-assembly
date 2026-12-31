"""Data packs of a new world in the real test build, with the mouse: files are dropped into the folder while the list shows, two of
them are chosen and ordered; only their functions run, the upper one wins; level.dat names all of them; the same after opening the
world again; Re-Create takes them along; Cancel removes the folder; the resource packs stay as they were.
usage: e2e_datapacks.py OUTDIR     exit 0 when every check passed (the worlds are deleted then)"""
import glob, gzip, json, os, shutil, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); HOME = os.path.join(OUT, 'home'); SAVES = os.path.join(HOME, 'saves'); TMP = os.path.join(OUT, 'tmp')
TITLE, WORLDS, CREATE, PAUSE, PACKS = 1, 2, 3, 19, 32      # SC_* of ui.inc
EXPS = ['minecart_improvements', 'redstone_experiments', 'trade_rebalance']
W, H = 480, 270                                     # 960 x 540 at scale 2
bad, G = [], None


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (str(seen)[:500],)), flush=True)
    if not ok: bad.append(name)
def click(x, y): G.send('mouse %d %d' % (x * 2, y * 2)); G.wait(1); G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(2)
def screen(name, want): s = G.screen(); check(name, s == want, s)
def tab(n): click(W // 2 + (n - 1) * 124, 12)
def leave():
    G.tap(ESC); G.wait(1); screen('the pause menu', PAUSE); click(W // 2, (H - 166) // 4 + 156); G.wait(3)
def worlds(): screen('at the title', TITLE); click(W // 2, H // 4 + 58); screen('the worlds', WORLDS)
def new(): click(W // 2 + 4 + 75, H - 42); G.wait(3); screen('Create New World', CREATE)
def create(): click((W - 308) // 2 + 75, H - 17); G.ready(); G.wait(25); screen('the world opens', 0); G.send('save'); G.wait(3)
def packs(): tab(2); click(W // 2, 112); screen('Data Packs opens', PACKS)
def done(): click(W // 2 + 4 + 75, H - 16); screen('Done leads back', CREATE)
def card(side, n, x, y): click((W // 2 - 215, W // 2 + 15)[side] + 4 + x, 66 + 36 * n + y)     # packui.s: 32 x 32 at the left of each row
def choose(n): card(0, n, 16, 16)
def up(n): card(1, n, 24, 8)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) for x in v] if isinstance(v, list) else v
def level(world):
    d = plain(nbtfile.read(gzip.open(os.path.join(SAVES, world, 'level.dat')).read()))['Data'].get('DataPacks', {}); return d.get('Enabled'), d.get('Disabled')
def marks(world):
    b = b''.join(gzip.open(f).read() for f in glob.glob(os.path.join(SAVES, world, '**/scoreboard.dat'), recursive=True))
    return [m for m in ('uno_ran', 'due_ran', 'tre_ran', 'by_uno', 'by_due', 'by_tre') if m.encode() in b]
def resource():
    p = os.path.join(HOME, 'options.txt'); return [l for l in open(p) if 'esourcePacks' in l] if os.path.exists(p) else []
def pack(folder, name, meta):
    f = {'pack.mcmeta': {'pack': dict(meta, description='The pack ' + name)}, 'data/minecraft/tags/function/load.json': {'values': [name + ':load', 'shared:who']}}
    t = {'data/%s/function/load.mcfunction' % name: 'scoreboard objectives add %s_ran dummy\n' % name, 'data/shared/function/who.mcfunction': 'scoreboard objectives add by_%s dummy\n' % name}
    for n, v in list(f.items()) + list(t.items()):
        p = os.path.join(folder, name, n); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'w').write(v if isinstance(v, str) else json.dumps(v))


def play():
    global G
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(SAVES); os.makedirs(TMP); os.environ['TMPDIR'] = TMP
    G = Game(OUT, os.path.join(SAVES, 'Start'), '--seed', '7', name='datapacks'); G.ready(); G.wait(3); G.send('save'); G.wait(3); was = resource(); leave(); worlds()

    print('-- chosen')
    new(); check('no folder yet', os.listdir(TMP) == [], os.listdir(TMP)); packs(); G.shot('empty'); tmp = os.listdir(TMP); check('its folder', len(tmp) == 1, tmp); d = os.path.join(TMP, tmp[0])
    now = {'min_format': 129, 'max_format': 129}
    for n, m in (('uno', now), ('due', now), ('tre', now), ('vecchio', {'pack_format': 48})): pack(d, n, m)
    G.wait(65)    # 50 ms each: the folder is looked at once a second, and read when two looks in a row see the same
    G.shot('found'); choose(3); check('a pack for an older version asks first', G.screen() != PACKS, G.screen()); G.shot('asks'); G.tap(ESC); G.wait(1); screen('and Escape is a No', PACKS)
    choose(0); choose(1); G.shot('two'); up(1); G.shot('chosen'); done(); packs(); G.shot('again'); done()
    create(); check('the folder has gone', os.listdir(TMP) == [], os.listdir(TMP))
    check('level.dat names them', level('New World') == (['vanilla', 'file/uno', 'file/due'], EXPS + ['file/tre', 'file/vecchio']), level('New World'))
    check('all of them are in the world', sorted(os.listdir(os.path.join(SAVES, 'New World', 'datapacks'))) == ['due', 'tre', 'uno', 'vecchio'])
    check('the chosen ones ran, the upper one wins', marks('New World') == ['uno_ran', 'due_ran', 'by_due'], marks('New World'))

    print('-- opened again')
    leave(); worlds(); click(W // 2 + 20, 67); click(W // 2 - 4 - 75, H - 42); G.ready(); G.wait(25); screen('the world opens again', 0); G.send('save'); G.wait(3)
    check('nothing has changed', level('New World') == (['vanilla', 'file/uno', 'file/due'], EXPS + ['file/tre', 'file/vecchio']) and marks('New World') == ['uno_ran', 'due_ran', 'by_due'], (level('New World'), marks('New World')))

    print('-- re-created')
    leave(); worlds(); click(W // 2 + 20, 67); click(W // 2 + 4 + 35, H - 18); screen('Re-Create', CREATE); packs(); G.shot('recreated'); done(); create()
    new_ = [x for x in os.listdir(SAVES) if x not in ('Start', 'New World')]; check('one new folder', len(new_) == 1, new_)
    check('with the same packs', level(new_[0]) == level('New World') and marks(new_[0]) == ['uno_ran', 'due_ran', 'by_due'], (level(new_[0]), marks(new_[0]))); check('no folder is left', os.listdir(TMP) == [], os.listdir(TMP))

    print('-- cancelled')
    leave(); worlds(); new(); packs(); G.shot('fresh'); pack(os.path.join(TMP, os.listdir(TMP)[0]), 'uno', now); done(); click((W - 308) // 2 + 158 + 75, H - 17); screen('Cancel leads to the list', WORLDS); check('the folder goes', os.listdir(TMP) == [], os.listdir(TMP))
    new(); packs(); G.tap(ESC); G.wait(1); screen('Escape leads back', CREATE); G.tap(ESC); G.wait(1); screen('and to the list', WORLDS); check('it goes with Escape too', os.listdir(TMP) == [], os.listdir(TMP))
    new(); create(); new_ = [x for x in os.listdir(SAVES) if x not in ('Start', 'New World', *new_)]; check('a world without packs', len(new_) == 1 and level(new_[0]) == (['vanilla'], EXPS) and marks(new_[0]) == [], new_ and level(new_[0]))
    check('the resource packs are as they were', resource() == was, (was, resource())); check('it quits cleanly', G.quit() == 0)


try: play()
except Exception: traceback.print_exc(); bad.append('the script')
finally:
    if G and G.p.poll() is None: G.kill()
print('datapacks: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad: shutil.rmtree(HOME, ignore_errors=True); shutil.rmtree(TMP, ignore_errors=True)
sys.exit(bool(bad))
