"""Edit World in the real test build, with the mouse: Reset Icon, Open World Folder, Make Backup, Open Backups Folder, and what is
said when one of them fails. The buttons are pressed where Horizon draws them (title/preset_buttons.rs, title/edit_world.rs).
usage: e2e_worldman.py OUTDIR     exit 0 when every check passed (the worlds are deleted then)"""
import fcntl, gzip, os, re, shutil, struct, sys, time, traceback, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); HOME = os.path.join(OUT, 'home'); SAVES = os.path.join(HOME, 'saves'); BACKUPS = os.path.join(HOME, 'backups')
TITLE, WORLDS, PAUSE, EDIT = 1, 2, 19, 25            # SC_* of ui.inc
bad, G = [], None


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (str(seen)[:500],)), flush=True)
    if not ok: bad.append(name)
def gui():
    s = G.gui_scale(); return -(-G.size[0] // s), -(-G.size[1] // s)
def click(x, y):
    s = G.gui_scale(); G.send('mouse %d %d' % (x * s, y * s)); G.wait(1); G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(1)
def row(n): click(gui()[0] // 2 + 20, 49 + 4 + 36 * n + 14)
def foot(what): w, h = gui(); click(w // 2 + dict(edit=-154)[what] + 35, h - 18)
EDITS = dict(icon=64, folder=89, backup=114, backups=139, save=214)
def edit(what):
    w, h = gui(); click(w // 2 - (50 if what == 'save' else 0), (h - 234) // 2 + EDITS[what] + 10)
def back():                                             # the error screen has one button; how low depends on its lines: Escape does the same
    G.tap(ESC); G.wait(1)
def typed(t): G.send('type ' + t); G.wait(1)
def said(): return re.findall(r'^< folder (.*)$', open(os.path.join(OUT, 'worldman.log')).read(), re.M)
def tree(world):
    root = os.path.join(SAVES, world)
    return {world + '/' + os.path.relpath(os.path.join(d, f), root): open(os.path.join(d, f), 'rb').read()
            for d, _, fs in os.walk(root) for f in fs if f != 'session.lock' and not os.path.islink(os.path.join(d, f))}
def zips(): return sorted(os.listdir(BACKUPS)) if os.path.isdir(BACKUPS) else []
def patch_level(world, name, played):
    p = os.path.join(SAVES, world, 'level.dat'); d = gzip.open(p).read()
    k = b'\x04\x00\x0aLastPlayed'; i = d.index(k) + len(k); d = d[:i] + struct.pack('>q', played) + d[i + 8:]
    k = b'\x08\x00\x09LevelName'; i = d.index(k) + len(k); n, = struct.unpack_from('>H', d, i)
    d = d[:i] + struct.pack('>H', len(name)) + name.encode() + d[i + 2 + n:]
    with gzip.open(p, 'wb') as f: f.write(d)
def level_name(world):
    d = gzip.open(os.path.join(SAVES, world, 'level.dat')).read(); k = b'\x08\x00\x09LevelName'; i = d.index(k) + len(k)
    return d[i + 2:i + 2 + struct.unpack_from('>H', d, i)[0]].decode()
def picture(path, rgb): write_png(path, 64, 64, bytes(rgb) * 4096)
def backed_up(limit=600):
    """until the list is there again"""
    for i in range(limit):
        if G.screen() == WORLDS: return i
        G.wait(1); time.sleep(.01)
    return -1


def play():
    global G
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(SAVES)
    G = Game(OUT, os.path.join(SAVES, 'First'), '--seed', '7', name='make'); G.ready(); G.wait(3); check('a world is made', G.quit() == 0)
    shutil.copytree(os.path.join(SAVES, 'First'), os.path.join(SAVES, 'Second'))
    now = int(time.time() * 1000); patch_level('First', 'Alpha', now - 86400000); patch_level('Second', 'Beta', now + 3600000)
    for w, c in (('First', (255, 0, 0)), ('Second', (0, 0, 255))):
        picture(os.path.join(SAVES, w, 'icon.png'), c)
    with open(os.path.join(SAVES, 'First', 'ballast'), 'wb') as f: f.write(os.urandom(24 << 20))       # so that the backup takes a moment
    G = Game(OUT, os.path.join(SAVES, 'Third'), '--seed', '7', name='worldman'); G.ready(); G.wait(3)
    G.tap(ESC); G.wait(1); w, h = gui(); click(w // 2, (h - 166) // 4 + 156); G.wait(3); check('at the title', G.screen() == TITLE, G.screen())
    click(w // 2, h // 4 + 58); check('the worlds', G.screen() == WORLDS, G.screen())
    G.shot('list'); row(2); foot('edit'); check('Edit World opens', G.screen() == EDIT, G.screen()); G.shot('edit')

    print('-- folders')
    edit('folder'); check('Open World Folder', said()[-1:] == [os.path.join(SAVES, 'First')], said()); check('stays there', G.screen() == EDIT, G.screen())
    check('no backups yet', not os.path.exists(BACKUPS)); edit('backups')
    check('Open Backups Folder makes it', said()[-1:] == [BACKUPS] and os.path.isdir(BACKUPS), said()); check('stays there too', G.screen() == EDIT, G.screen())

    print('-- the picture')
    typed('zzz'); before = tree('First'); edit('icon'); after = tree('First')
    check('Reset Icon takes the picture and nothing else', set(before) - set(after) == {'First/icon.png'} and all(before[k] == after[k] for k in after), set(before) ^ set(after))
    check('and stays', G.screen() == EDIT, G.screen()); G.shot('no_icon')
    edit('icon'); check('a second press does nothing: the button is grey', G.screen() == EDIT, G.screen())

    print('-- a backup')
    edit('backup'); wait = G.screen(); check('its screen', wait not in (WORLDS, EDIT, TITLE, 0), wait); G.shot('waiting')
    G.tap(ESC)
    n = backed_up(); check('it ends', n >= 0, n); print('      after %d ticks' % n); G.wait(8); G.shot('done')
    z = zips(); check('one zip', len(z) == 1 and re.fullmatch(r'\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d_First\.zip', z[0]), z)
    if z:
        with zipfile.ZipFile(os.path.join(BACKUPS, z[0])) as f:
            check('it is whole', f.testzip() is None); check('with every file of the world', {i: f.read(i) for i in f.namelist()} == tree('First'), f.namelist())
    check('the name that was not saved is gone', level_name('First') == 'Alpha', level_name('First'))
    os.remove(os.path.join(SAVES, 'First', 'ballast'))
    foot('edit'); check('the world is still chosen', G.screen() == EDIT, G.screen()); edit('folder'); check('and it is that one', said()[-1:] == [os.path.join(SAVES, 'First')], said())

    print('-- what fails')
    os.symlink('/etc/hosts', os.path.join(SAVES, 'First', 'link')); edit('backup'); check('a link ends it', backed_up() >= 0); G.wait(8); G.shot('link')
    check('no zip of it', zips() == z, zips()); os.remove(os.path.join(SAVES, 'First', 'link'))
    os.rename(BACKUPS, BACKUPS + '2'); open(BACKUPS, 'w').write('x'); foot('edit'); edit('backup'); check('a file in its place too', backed_up() >= 0); G.wait(8); G.shot('file')
    check('the file stays', open(BACKUPS).read() == 'x')
    foot('edit'); check('still chosen', G.screen() == EDIT, G.screen())
    edit('backups'); error = G.screen(); check('no folder to open: the error screen', error not in (EDIT, WORLDS, wait, 0), error); G.shot('error')
    back(); check('Back leads to Edit World', G.screen() == EDIT, G.screen())
    typed('two')
    with open(os.path.join(SAVES, 'First', 'session.lock'), 'r+b') as f:
        fcntl.flock(f, fcntl.LOCK_EX); edit('save'); check('a world open elsewhere is not renamed', G.screen() == error, G.screen()); G.shot('locked')
    back(); check('back again', G.screen() == EDIT, G.screen()); G.shot('kept'); check('the old name', level_name('First') == 'Alpha', level_name('First'))
    edit('save'); check('now it is', G.screen() == WORLDS and level_name('First') == 'Alphatwo', (G.screen(), level_name('First'))); G.shot('renamed')
    check('the other world is as it was', level_name('Second') == 'Beta' and os.path.exists(os.path.join(SAVES, 'Second', 'icon.png')))
    check('it quits cleanly', G.quit() == 0)


try: play()
except Exception: traceback.print_exc(); bad.append('the script')
finally:
    if G and G.p.poll() is None: G.kill()
print('worldman: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
shutil.rmtree(HOME, ignore_errors=True) if not bad else [os.remove(os.path.join(d, f)) for d, _, fs in os.walk(HOME) for f in fs if f == 'ballast' or f.endswith('.zip')]
sys.exit(bool(bad))
