#!/usr/bin/env python3
"""Builds test/fishing_oracle.rs with Horizon's own functions of fishing.rs cut out of the source, unchanged, and writes
test/fixtures/fishing.bin. Test tooling only; needs the Rust libraries of the benchmark build (build/bench/rust)."""
import re, subprocess, sys, os
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
H = 'reference/horizon/crates/horizon-client/src/'
fishing = open(H + 'game/items/fishing.rs').read()
shots = open(H + 'projectiles.rs').read()

def item(src, head, indent):
    """from the line that starts with head to its closing brace at the same depth"""
    i = src.index('\n' + indent + head) + 1
    line = src[i:src.index('\n', i)]
    if line.endswith(';'): return line + '\n'
    j = src.index('\n' + indent + '}', i)
    return src[i:src.index('\n', j + 1)] + '\n'

out = 'const SIZE: f64 = 0.25;\n'
out += '#[derive(Clone, Copy, Debug, PartialEq)]\n' + item(fishing, 'enum State {', '')
out += '#[derive(Clone, Copy, Debug, PartialEq)]\n' + item(fishing, 'enum EntityCollision {', '')
hook = item(fishing, 'pub(super) struct Hook {', '')
hook = re.sub(r'\n[^\n]*(attachment_lifetime|JoinSeq|HookLerp|EntityBaseState)[^\n]*', '', hook)
out += '#[derive(Clone)]\n' + hook
out += '#[derive(Clone, Debug, Default, PartialEq)]\n' + item(fishing, 'struct HookMedium {', '')
out += item(fishing, 'pub(super) struct HookTarget {', '')
for f in ('fn lure_wait(', 'fn bounds(', 'fn segment_entry(', 'fn entity_hit_margin(', 'fn first_entity_hit(', "fn minecart_hook_targets<'a>(",
          'fn synchronized_random(', 'fn bite_impulse(', 'fn cast_velocity(', 'fn rebound(', 'fn cast_direction(', 'fn pull_hooked('):
    out += item(fishing, f, '')
# retrieve_hook_extracted: how what was caught flies, and its orb
body = item(fishing, 'fn retrieve_hook_extracted(', '    ')
a, b = body.index('let (dx, dy, dz) = ('), body.index('self.spawn_item(')
c, d = body.index('let xp = '), body.index('// Vanilla constructs')
out += 'pub fn caught(owner: Vec3, hook: &mut Hook) -> ([f64; 3], u32) {\n' + body[a:b] + body[c:d] + '(v, xp)\n}\n'
out += 'impl Hook {\n'
for f in ('fn hit_entity(', 'fn border_bounce(', 'pub(super) fn bounds(', 'pub(super) fn trigger_bite('): out += item(fishing, f, '    ')
out += '}\nimpl Game {\n'
for f in ('fn hook_tree_near(', 'fn water_height(', 'fn open_water_type(', 'fn calculate_open_water(', 'fn catching_fish(', 'fn water_block(',
          'fn send_particles(', 'fn fishing_owner(', 'fn tick_fishing_extracted(', 'fn hook_block_hit(', 'fn hook_border_stop(',
          'fn client_hook_step('): out += item(fishing, f, '    ')
out += '}\n'
open('build/gm/oracle/fish.rs', 'w').write(out)
s = '#[derive(Clone, Copy, Debug, PartialEq)]\n' + item(shots, 'pub struct BorderStop {', '')
s += item(shots, 'pub enum Turn {', '') + item(shots, 'impl Turn {', '')
s += item(shots, 'pub fn border_stop(', '') + item(shots, 'pub fn border_bounce(', '')
open('build/gm/oracle/fish_border.rs', 'w').write(s)
D = 'build/bench/rust/release/deps/'
lib = lambda n: next(D + f for f in sorted(os.listdir(D)) if re.fullmatch(r'lib%s-[0-9a-f]+\.rlib' % n, f))
subprocess.run(['rustc', '+1.99.0', '--edition', '2024', '-O', '-C', 'lto=fat', 'test/fishing_oracle.rs', '--extern', 'horizon_core=' + lib('horizon_core'),
                '--extern', 'libm=' + lib('libm'), '-L', 'dependency=' + D, '-o', 'build/gm/oracle/fishing'], check=True)
subprocess.run(['build/gm/oracle/fishing', sys.argv[1] if len(sys.argv) > 1 else 'test/fixtures/fishing.bin'], check=True)
