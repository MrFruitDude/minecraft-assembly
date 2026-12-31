"""A spectator sees through a creeper, a cave spider, an enderman and a cow in the real test build. What the game draws is compared with
what Horizon's formulas (post_chain.wgsl) make of the same frame without the effect, worked out here from the chains of the player's jar.
usage: E2E_BIN=<copy of the test build> e2e_look.py OUTDIR     exit 0 when every check passed"""
import json, math, os, shutil, sys, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../tools/pack'))
from e2e_play import *
import export

W, H = 320, 240
F1, F3, F4, F5, ESC = 122, 99, 118, 96, 53                                  # macOS key codes
bare = lambda n: n.removeprefix('minecraft:')
q = lambda v: 0 if v <= 0 else 255 if v >= 255 else int(v + .5)       # what a picture of eight bits keeps
GREY = (.3, .59, .11)
mix = lambda a, b, t: a + (b - a) * t
dot = lambda a, b: a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def one_pass(p, pics, tie):
    """pics: lists of (r, g, b), the lowest row first, as the chains count. tie: which pixel is read at the edge between two"""
    src = {i['sampler_name']: (pics[bare(i['target'])], bool(i.get('bilinear'))) for i in p['inputs']}
    a, smooth = src['In']; u = [x['value'] for v in p['uniforms'].values() for x in v]; kind = bare(p['fragment_shader'])[5:]
    if kind == 'invert':
        return [tuple(q(mix(c, 255 - c, u[0])) for c in t) for t in a]
    if kind == 'blit':
        return [tuple(q(c * k) for c, k in zip(t, u[0])) for t in a]
    if kind == 'color_convolve':
        def f(t):
            c = [dot(t, m) for m in u]; g = dot(c, GREY)
            return tuple(q((x - g) * 1.8 + g) for x in c)
        return [f(t) for t in a]
    if kind == 'bits':
        res, size = u; size = int(size); out = []
        def f(t):
            c = [math.floor(x * res / 255 + 1e-6) / res * 255 for x in t]; g = dot(c, GREY)
            return tuple(q(g + (x - g) * 1.5) for x in c)
        for y in range(H):
            row = [f(a[y // size * size * W + x]) for x in range(0, W, size)]
            out += [row[x // size] for x in range(W)]
        return out
    if kind == 'box_blur':                                          # half way between two pixels each: a box of 2r + 1
        (dx, dy), r = u; r = int(r); assert smooth and r % 2 and (dx, dy) in ((1, 0), (0, 1)); out = [None] * (W * H); n = W if dx else H
        for line in range(H if dx else W):
            at = [line * W + i if dx else i * W + line for i in range(n)]; s = [a[at[min(max(i, 0), n - 1)]] for i in range(-r, n + r)]
            t = [sum(c[k] for c in s[:2 * r + 1]) for k in range(3)]
            for i in range(n):
                out[at[i]] = tuple(q(v / (2 * r + 1)) for v in t)
                if i + 1 < n: t = [v - o + w for v, o, w in zip(t, s[i], s[i + 2 * r + 1])]
        return out
    assert kind == 'spiderclip' and not smooth
    (sx, sy), (ox, oy), turn = [x['value'] for x in p['uniforms']['RotScaleConfig']]; cut, edge = [x['value'] for x in p['uniforms']['SpiderConfig']]
    b, _ = src['Blur']; co, si = math.cos(turn * .0174532925), math.sin(turn * .0174532925); out = []
    for y in range(H):
        for x in range(W):
            X, Y = (x + .5) / W, (y + .5) / H; s = ((X * co - Y * si) * sx + ox, (Y * co + X * si) * sy + oy); B = b[y * W + x]
            o = B if s[0] < cut[0] or s[1] < cut[1] or s[0] > cut[2] or s[1] > cut[3] else a[min(max(math.floor(s[1] * H + tie), 0), H - 1) * W + min(max(math.floor(s[0] * W + tie), 0), W - 1)]
            for k in (0, 1, 2, 3):
                v = s[k & 1]
                if v < edge[k] if k < 2 else v > edge[k]:
                    t = (cut[k] - v) / (cut[k] - edge[k]); o = tuple(mix(c, d, t) for c, d in zip(B, o))
            out.append(tuple(q(c) for c in o))
    return out


def rows(px):
    """a shot as one_pass has pictures"""
    return [tuple(px[(y * W + x) * 4:(y * W + x) * 4 + 3]) for y in range(H - 1, -1, -1) for x in range(W)]
def expected(chain, plain, tie=1e-3):
    pics = {'main': plain}
    for p in chain['passes']: pics[bare(p['output'])] = one_pass(p, pics, tie)
    return pics['main']
def off(a, *b): return [min(max(abs(c - d) for c, d in zip(s, t)) for t in ts) for s, *ts in zip(a, *b)]
def far(a, b, by): return sum(max(abs(c - d) for c, d in zip(s, t)) > by for s, t in zip(a, b)) / len(a)


bad = []
def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def main():
    out = os.path.abspath(sys.argv[1]); shutil.rmtree(out, ignore_errors=True); os.makedirs(os.path.join(out, 'home'))
    open(os.path.join(out, 'home/options.txt'), 'w').write('vignette:false\n')      # it lies over the effects, with the HUD hidden too (render_tick.rs)
    z = zipfile.ZipFile(export.client_jar()); chain = lambda n: json.loads(z.read('assets/minecraft/post_effect/%s.json' % n))
    G = Game(out, os.path.join(out, 'world'), '--seed', '42', '--radius', '3', '--creative', name='look', size=(W, H))
    def cmd(line): G.send('chat /' + line)
    def shot(n): return rows(G.shot(n)[2])
    def key(k): G.send('tap %d 0' % k)                              # without a tick: the next picture is of the same moment
    def watches(): return int(G.ask('gm').split()[12])
    Y = 200
    try:
        G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 5)); G.ready()
        colours = 'red orange yellow lime green cyan light_blue blue purple magenta pink white black brown gray'.split()
        for c in ['gamerule send_command_feedback false', 'time set noon', 'weather clear', 'fill -12 %d -4 12 %d 12 minecraft:grass_block' % (Y, Y)] + [
                  'fill %d %d 9 %d %d 9 minecraft:%s_concrete' % (x, Y + 1 + y, x + 1, Y + 2 + y, colours[(x // 2 * 4 + y // 2 * 7) % 15]) for x in range(-10, 10, 2) for y in range(0, 6, 2)]: cmd(c)
        mobs = ['creeper', 'cave_spider', 'enderman', 'cow']
        for i, m in enumerate(mobs): cmd('summon minecraft:%s %.1f %d 1.5 {NoAI:1b,Silent:1b,PersistenceRequired:1b,Rotation:[0f,0f]}' % (m, -4.5 + 3 * i, Y + 1))
        G.wait(4); cmd('gamemode spectator'); G.wait(2)
        for i, (m, name) in enumerate(zip(mobs, ('creeper', 'spider', 'invert', None))):
            e = G.ents(m)
            if len(e) != 1: check('%s is there' % m, False, e); continue
            x, y, zz = e[0]['pos']; G.send('tp %.2f %.2f %.2f' % (x, y, zz - 2.2)); G.wait(2); G.aim(x, y + .3, zz); G.wait(1); G.click(); G.wait(2)
            check('a click watches the %s' % m, watches() == e[0]['id'], (watches(), e, G.hit()))
            key(F1); on = shot(m); key(F4); plain = shot(m + '-off'); key(F4); again = shot(m + '-again')
            check('%s: the picture is that of its eyes, in colours' % m, len(set(plain)) > 20 and sum(max(t) - min(t) > 60 for t in plain) > W * H / 10, len(set(plain)))
            if name is None:
                check('a cow\'s eyes change nothing, F4 neither', on == plain == again); key(F1)
            else:
                want = expected(chain(name), plain); d = off(on, want, expected(chain(name), plain, -1e-3)); f = [sum(v > n for v in d) / len(d) for n in (0, 1, 2, 4)]
                # spider's first pass reads exactly between two rows: rounding picks one, in Horizon too
                print('      %s: share of pixels off by more than 0, 1, 2, 4: %s; without the effect %.3f; of the upper row alone %.5f' % (m, ' '.join('%.5f' % v for v in f), far(plain, want, 4), far(on, want, 2)))
                check('%s: every pixel as Horizon\'s chain makes it' % m, f[1] < .001 and far(plain, want, 4) > .5, f)
                check('%s: F4 twice is as before' % m, again == on)
                key(F5); behind = shot(m + '-behind'); key(F5); front = shot(m + '-front'); key(F4); key(F5); back = shot(m + '-back')
                key(F4); check('%s: seen from outside there are no effects' % m, far(front, plain, 4) > .1 and all(sum(max(t) - min(t) > 60 for t in v) > W * H / 20 for v in (behind, front)))
                check('%s: back in first person they are on, whatever F4 said outside' % m, back == on); check('%s: and F4 takes them off' % m, shot(m + '-off2') == plain); key(F4)
                G.send('hold %d 1' % F3); key(F4); sw = G.ask('gm').split()[14]; key(ESC); G.send('hold %d 0' % F3); G.wait(1)
                now = shot(m + '-f3f4'); check('%s: F3+F4 opens the switcher and leaves the effect on' % m, sw == '1' and G.ask('gm').split()[14] == '0' and far(now, want, 40) < .05, sw)
                key(F1)
                if m == 'creeper':                                  # the HUD lies over the effects
                    cmd('say WWWWWWWWWWWWWWWW'); G.wait(2); hud = shot('hud'); key(F4); hudoff = shot('hud-off'); key(F1); none = shot('nohud-off'); key(F4); eff = shot('nohud'); key(F1)
                    white = [k for k in range(W * H) if hudoff[k] == (255, 255, 255) != none[k]]; same = [k for k in range(W * H) if hudoff[k] == none[k]]
                    check('the HUD keeps its white', len(white) > 100 and all(hud[k] == (255, 255, 255) for k in white), len(white))
                    check('where it has nothing the effect is as without it', len(same) > W * H / 2 and all(hud[k] == eff[k] for k in same), len(same))
                    key(ESC); G.wait(2); menu = shot('menu'); check('under a menu they stay and are blurred', G.screen() != 0 and far([(r, r, b) for r, g, b in menu], [(b, b, b) for r, g, b in menu], 4) < .05
                          and sum(g - r > 8 for r, g, b in menu) > W * H / 5 and len({t for t in menu}) > 60, (G.screen(), len(set(menu))))
                    key(ESC); G.wait(2)
            G.input(SNEAK); G.wait(3); G.input(0); G.wait(1); check('sneaking ends it', watches() == 0, watches())
            key(F1); own = shot(m + '-own'); key(F4); check('%s: with one\'s own eyes there is nothing to switch' % m, shot(m + '-own2') == own); key(F1)
        e = G.ents('creeper'); x, y, zz = e[0]['pos']; G.send('tp %.2f %.2f %.2f' % (x, y, zz - 2.2)); G.wait(2); G.aim(x, y + .3, zz); G.wait(1); G.click(); G.wait(2); key(F1); a = shot('last')
        check('watched once more it is on again', all(abs(r - b) < 5 for r, g, b in a))
        cmd('gamemode creative'); G.wait(2); a = shot('creative'); check('another mode takes it away', sum(max(t) - min(t) > 60 for t in a) > W * H / 10)
        code = G.quit(); check('the game ends well', code == 0, code)
    except Dead as e:
        check('the game lives', False, e)
    finally:
        G.kill()
    shutil.rmtree(os.path.join(out, 'world'), ignore_errors=True)
    print('look: %d failures' % len(bad)); sys.exit(bool(bad))


if __name__ == '__main__': main()
