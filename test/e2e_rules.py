"""Game rules that other modules ask, in the real test build, each switched on and off: universal_anger, forgive_dead_players,
projectiles_can_break_blocks, ender_pearls_vanish_on_death, global_sound_events, respawn_radius.
usage: e2e_rules.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build. The last line says how long it took"""
import os, re, shutil, sys, time
sys.path.insert(0, os.environ.get('E2E_LIB') or os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
BEGIN = time.time()
shutil.rmtree(OUT, ignore_errors=True)
B, Y, bad = Blocks(), 200, []                              # the floor
os.environ['SPAWN_RADIUS'] = '1'                           # test builds begin in the spawn's own column without it


def check(name, ok, seen=''):
    print('%s  %5.1f s  %s%s' % ('ok  ' if ok else 'FAIL', time.time() - BEGIN, name, '' if ok else '   seen %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def say(text, n=1): G.send('chat /' + text); G.wait(n)
def rule(name, on): say('gamerule %s %s' % (name, on if type(on) is int else str(on).lower()))
def die(): G.send('hurt 1000'); G.wait(5); return G.vit()['dead']
def live(): G.send('respawn'); G.ready(); G.wait(5)
def back(): G.send('tp 0.5 %d 0.5' % (Y + 1)); G.ready(); G.wait(3)
def true(test):
    """/execute if|unless TEST gives a paper"""
    say('clear'); say('execute %s run give @s paper' % test, 2); return any(v[0] == 'paper' for v in G.inv().values())
def clear():
    say('gamemode creative'); say('kill @e[type=!player]', 2); say('kill @e[type=!player]')
    say('fill -8 %d -8 8 %d 8 air' % (Y + 1, Y + 6)); say('fill -8 %d -8 8 %d 8 stone' % (Y, Y)); say('clear'); back()
def angry(kind):
    """is there an end of its anger that lies ahead?"""
    say('scoreboard players set a n 0'); say('execute store result score a n run time query gametime')
    say('scoreboard players set b n 0'); say('execute store result score b n run data get entity @e[type=%s,limit=1] anger_end_time' % kind)
    return true('if score b n > a n')


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '3', '--creative', '--no-audio', size=(854, 480), name='rules')
try:
    G.ready(); G.wait(5)
    print('-- respawn_radius')
    say('gamemode survival'); first = G.pos(); rule('respawn_radius', 0); check('dead', die()); live(); home = G.pos()
    far = lambda p: max(abs(p[0] - home[0]), abs(p[2] - home[2]))
    check('a new world begins no more than 10 blocks from the spawn', far(first) <= 10, (first, home))
    die(); live(); check('0: always the same column', far(G.pos()) == 0, (G.pos(), home))
    rule('respawn_radius', 10); seen = []
    for _ in range(4): die(); live(); seen.append(G.pos())
    check('10: within 10 blocks', all(far(p) <= 10 for p in seen), (seen, home))
    check('and not always the same', len({(p[0], p[2]) for p in seen}) > 1, seen)
    rule('respawn_radius', 2); seen = []
    for _ in range(4): die(); live(); seen.append(G.pos())
    check('2: within 2', all(far(p) <= 2 for p in seen), (seen, home))

    rule('spawn_mobs', False); say('scoreboard objectives add n dummy'); say('time set noon'); G.send('fly 1'); back(); clear()
    say('spawnpoint @s 0 %d 0' % (Y + 1))
    print('-- projectiles_can_break_blocks')
    for on in (False, True):
        rule('projectiles_can_break_blocks', on); say('setblock 3 %d 3 decorated_pot' % (Y + 1))
        say('summon arrow 3.5 %d 3.5 {Motion:[0.0,-1.5,0.0]}' % (Y + 4), 12)
        s = B.name(G.state(3, Y + 1, 3)); check('%s: an arrow %s a pot' % (on, 'breaks' if on else 'does not break'), (s == 'air') == on, s); say('kill @e[type=arrow]')

    print('-- global_sound_events')
    G.send('sounds')
    ring = [(x, 3, 'south') for x in (-1, 0, 1)] + [(x, 7, 'north') for x in (-1, 0, 1)] + [(-2, z, 'east') for z in (4, 5, 6)] + [(2, z, 'west') for z in (4, 5, 6)]
    for on in (False, True):
        clear(); rule('global_sound_events', on)
        for x, z, f in ring: say('setblock %d %d %d end_portal_frame[facing=%s,eye=%s]' % (x, Y + 1, z, f, 'false' if (x, z) == (0, 3) else 'true'), 0)
        say('give @s ender_eye'); G.tap(DIGITS[0]); n = os.path.getsize(G.log.name); G.aim(.5, Y + 1.8, 3.2); G.click(RIGHT); G.wait(4); G.log.flush()
        s = B.name(G.state(0, Y + 1, 5)); check('%s: the portal opens' % on, s == 'end_portal', s)
        h = re.findall(r'^< heard (\S+)', open(G.log.name, errors='replace').read()[n:], re.M)
        check('and is %s' % ('heard' if on else 'not heard'), any('end_portal.spawn' in k for k in h) == on, h)

    print('-- ender_pearls_vanish_on_death')
    for on in (False, True):
        clear(); rule('ender_pearls_vanish_on_death', on); say('gamemode survival'); say('give @s ender_pearl'); G.tap(DIGITS[0])
        G.look(0, -90); G.click(RIGHT); G.wait(3); n = len(G.ents('ender_pearl')); die(); m = len(G.ents('ender_pearl'))
        check('%s: the pearl in the air %s' % (on, 'is gone' if on else 'flies on'), (n, m) == (1, 0 if on else 1), (n, m)); live()

    print('-- forgive_dead_players')
    for kind in ('wolf', 'enderman', 'zombified_piglin', 'bee', 'polar_bear'):
        for on in (False, True):
            clear(); rule('forgive_dead_players', on); say('gamemode survival')
            say('summon %s 5.5 %d 5.5' % (kind, Y + 1), 2); say('damage @e[type=%s,limit=1] 1 player_attack by @s' % kind, 3)
            a = angry(kind); die(); G.wait(3); live(); b = angry(kind)                     # still in survival: anger at a player in creative ends by itself
            check('%s: a hurt %s is %s after a death' % (on, kind, 'calm' if on else 'still angry'), (a, b) == (True, not on), (a, b))

    print('-- universal_anger')                               # still angry with nobody left it is angry at: tame.rs universal_anger_tests
    for kind in ('wolf', 'zombified_piglin'):
        for on in (False, True):
            clear(); rule('universal_anger', on); say('gamemode survival'); G.send('fly 0')
            say('summon %s 4.5 %d 4.5 {anger_end_time:999999L}' % (kind, Y + 1), 2); a = angry(kind); was = G.vit()['health']; hit = False
            for _ in range(20):
                G.wait(6); now = G.vit()['health']; hit = now < was; was = now       # what the last one bit off heals meanwhile
                if hit: break
            check('%s: an angry %s %s the player' % (on, kind, 'attacks' if on else 'leaves alone'), a and hit == on, (a, hit, was))
            if G.vit()['dead']: live()
    check('the script ends cleanly', G.quit() == 0)
finally:
    if G.p.poll() is None: G.kill()
if not bad: shutil.rmtree(os.path.join(OUT, 'world'), ignore_errors=True)
print('%d failed, %.1f s' % (len(bad), time.time() - BEGIN))
sys.exit(1 if bad else 0)
