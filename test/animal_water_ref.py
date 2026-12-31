"""The packs that natural spawning makes of tropical fish, pufferfish and glow squid, worked out from Horizon's
mobs/finalize.rs without looking at animal_water.s. Writes build/t_animal_water/final.bin, read by t_animal_water.s:
48 bytes per animal: u32 kind (0 tropical fish, 1 pufferfish, 2 glow squid); u32 seed; u32 place in the pack;
u32 flags (1 left handed, 2 lone, 4 has a leader); u32 saved variant; i32 age; u64 0; f64 follow bonus; u64 random after
"""
import math
import os
import struct

M = (1 << 48) - 1
COMMON = [(7, 1, 7), (6, 7, 7), (6, 7, 11), (11, 0, 7), (1, 11, 7), (0, 1, 0), (5, 6, 3), (9, 10, 4), (11, 0, 14),
          (5, 0, 4), (8, 0, 7), (11, 0, 1), (3, 9, 6), (4, 5, 3), (10, 14, 0), (2, 7, 14), (9, 14, 0), (6, 0, 4),
          (0, 14, 0), (1, 7, 0), (3, 9, 4), (6, 4, 4)]


class Java:
    """java.util.Random"""

    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & M

    def bits(self, n):
        self.s = (self.s * 0x5DEECE66D + 11) & M
        return self.s >> (48 - n)

    def below(self, n):
        if n & (n - 1) == 0:
            return (n * self.bits(31)) >> 31
        while True:
            b = self.bits(31)
            if b - b % n + n - 1 < 1 << 31:
                return b % n

    def f32(self):
        return self.bits(24) / (1 << 24)

    def f64(self):
        high = self.bits(26) << 27
        return (high + self.bits(27)) / (1 << 53)


def f32(x):
    return struct.unpack('<f', struct.pack('<f', x))[0]


def packed(v):
    p, base, dye = v
    return p // 6 | p % 6 << 8 | base << 16 | dye << 24


out = bytearray()
for kind in range(3):
    for seed in range(1, 65):
        r = Java(seed)
        size, shared = 0, None
        for place in range(4):
            flags = variant = age = 0
            if kind == 2:                           # ageable: from the second on one in twenty is young
                if size > 0 and r.f32() <= f32(0.05):
                    age = -24000
                size += 1
            a = r.f64()
            bonus = 0.11485000000000001 * (a - r.f64())
            if r.f32() < f32(0.05):
                flags |= 1
            if kind == 0:
                if place:
                    flags |= 4
                if shared is None:
                    if r.f32() < 0.9:
                        shared = COMMON[r.below(22)]
                        variant = packed(shared)
                    else:
                        flags |= 2
                        p = r.below(12)
                        b = r.below(16)
                        variant = packed((p, b, r.below(16)))
                else:
                    variant = packed(shared)
            out += struct.pack('<5IiQdQ', kind, seed, place, flags, variant, age, 0, bonus, r.s)
os.makedirs('build/t_animal_water', exist_ok=True)
with open('build/t_animal_water/final.bin', 'wb') as f:
    f.write(out)
print(len(out) // 48, 'animals')

# axolotl: axo.bin, read by t_animal_water_axolotl.s: 256 of a pack, 256 hits, 256 births, 48 bytes each
out = bytearray()
for seed in range(1, 65):                           # finalize.rs S::Axolotl: u32 seed, place, colour, left; i32 age; f64 bonus; u64
    r = Java(seed)
    types = None
    for place in range(4):
        if types is None:
            types = r.below(4), r.below(4)
        colour = types[r.below(2)]
        a = r.f64()
        bonus = 0.11485000000000001 * (a - r.f64())
        left = r.f32() < f32(0.05)
        out += struct.pack('<4IiIdQQ', seed, place, colour, left, -24000 if place >= 2 else 0, 0, bonus, r.s, 0)
for i in range(256):                                # axolotl.rs roll_play_dead: seed, f32 health, damage, u32 water, attacker, noai
    r = Java(1000 + i)
    health, damage = [14.0, 7.0, 6.5, 2.0][i % 4], [0.5, 1.0, 2.0, 3.0][i // 4 % 4]
    water, attacker, noai = i // 16 % 4 != 0, i // 64 != 1, i % 64 == 63
    dead = (not noai and r.below(3) == 0 and (r.below(3) < damage or health / 14 < 0.5) and damage < health and water
            and attacker)
    out += struct.pack('<IffIIIIIQQ', 1000 + i, health, damage, water, attacker, noai, dead, 0, r.s, 0)
births = [n for n in range(1, 200000) if Java(n).below(1200) == 0][:16] + list(range(1, 241))
for n in births:                                    # creatures/mod.rs breed: seed, own, partner, child, orb; u64
    r = Java(n)
    own, other = n % 5, n // 5 % 5
    if r.below(1200) == 0:
        r.below(1)
        child = 4
    else:
        child = own if r.bits(1) else other
    orb = 1 + r.below(7)
    out += struct.pack('<8IQQ', n, own, other, child, orb, 0, 0, 0, r.s, 0)
with open('build/t_animal_water/axo.bin', 'wb') as f:
    f.write(out)
print(len(out) // 48, 'axolotl records')

# dolphin.rs drop_item: 48 bytes: u32 seed, f32 yaw, f32 pitch, u32 0; f64[3] motion; u64 random after
SCALE = 10430.378350470453
SINE = [f32(math.sin(i / SCALE)) for i in range(65536)]
SINE[0], SINE[16384], SINE[32768], SINE[49152] = 0.0, 1.0, 0.0, -1.0


def msin(a):
    return SINE[int(a * SCALE + 0.5) & 65535] if a >= 0 else -SINE[int(-a * SCALE + 0.5) & 65535]


def mcos(a):
    return SINE[int(abs(a) * SCALE + 16384.0 + 0.5) & 65535]


out = bytearray()
for n in range(1, 65):
    r = Java(n)
    yaw, pitch = f32((n * 37.3) % 360 - 180), f32((n * 11.7) % 90 - 45)
    around = f32(r.f32() * f32(f32(math.pi) * 2))
    far = f32(f32(0.02) * r.f32())
    rad = f32(f32(math.pi) / 180)
    y, p = f32(yaw * rad), f32(pitch * rad)
    x = f32(f32(f32(f32(0.3) * -msin(y)) * mcos(p)) + f32(mcos(around) * far))
    u = f32(f32(f32(0.3) * msin(p)) * 1.5)
    z = f32(f32(f32(f32(0.3) * mcos(y)) * mcos(p)) + f32(msin(around) * far))
    out += struct.pack('<IffIdddQ', n, yaw, pitch, 0, x, u, z, r.s)
with open('build/t_animal_water/dol.bin', 'wb') as f:
    f.write(out)
print(len(out) // 48, 'dolphin records')
