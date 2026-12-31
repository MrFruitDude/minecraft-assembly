// The frame with rays (rthw.s, docs/RAYTRACING.md), behind rtworld.metal in the same library.
//
// 1. What one sees is drawn once at the inner size: colour, light of the game, normals, motion, depth, and how near the water is before it.
// 2. Kernels send the rays and work out the light. 3. What one can see through, the sky, particles and clouds are drawn onto that, without rays.
// 4. A kernel brings it to the full size, out of this and all the frames before: each is moved by a part of a pixel. After Karis 2014 and
// Salvi 2016 (the last picture is held within what the new one has about the place) with the filter of Catmull and Rom 1974.

// ---- places and pictures ----

constant float FAR_AWAY = 1e5;
// Where a point of the picture is from the camera. ndc: without the shift; w: along the view
static float3 rt_place(float2 ndc, float w, constant RtAir &air) {
    return air.back * float3(ndc.x * w - air.now[3].x, ndc.y * w - air.now[3].y, w - air.now[3].w);
}
static float2 rt_ndc(float2 px, constant RtUniforms &r) { return px / r.size.xy * float2(2.0, -2.0) + float2(-1.0, 1.0) - r.shift.xy; }
static float rt_far(float z, constant RtAir &air) { return z > 0.0 ? air.depth.y / (z - air.depth.x) : FAR_AWAY; }
static float2 rt_uv_of(float4 clip) { return clip.xy / clip.w * float2(0.5, -0.5) + 0.5; }
static float2 rt_fold(float3 n) {           // into a square: Cigolle and others 2014
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    return n.y >= 0.0 ? n.xz : (1.0 - abs(n.zx)) * select(float2(-1.0), float2(1.0), n.xz >= 0.0);
}
static float3 rt_unfold(float2 f) {
    float3 n = float3(f.x, 1.0 - abs(f.x) - abs(f.y), f.y);
    if (n.y < 0.0) n.xz = (1.0 - abs(f.yx)) * select(float2(-1.0), float2(1.0), f >= 0.0);
    return normalize(n);
}
// 0..1, evenly spread over neighbours (Jimenez 2014) and over the frames of one pixel (steps of the golden ratio)
static float rt_noise(uint2 at, float frame) { return fract(52.9829189 * fract(dot(float2(at), float2(0.06711056, 0.00583715))) + fmod(frame, 1024.0) * 0.61803399); }

constant uint IS_BEING = 64, IS_GLASS = 64, IS_BARE = 128;             // beside the MVF_ bits: a mob, a thing; neither light nor fog
struct RtG { float4 color [[color(0)]], light [[color(1)]], normal [[color(2)]]; float2 motion [[color(3)]]; };
constant float2 STILL = float2(100.0, 0.0);             // motion: only the camera's
#define RT_G texture2d<float> g_color [[texture(11)]], texture2d<float> g_light [[texture(12)]], texture2d<float> g_normal [[texture(13)]], \
             texture2d<float> g_motion [[texture(14)]], texture2d<float> g_water [[texture(15)]], depth2d<float> g_depth [[texture(16)]]

// ---- terrain ----

// What goes from corners to pixels is kept small: the GPU stores it for all that is in view before it draws the first pixel
struct RtOut {
    float4 clip [[position]];
    float2 uv;
    float3 rest;            // the place from the camera
    half3 light;            // of the sky, of lamps, share the corners leave: 0..1
    uint2 what [[flat]];    // tint, flags << 24; layer, normal << 16
    ushort sway [[flat]];   // as in rt_sway
};
struct RtSeen { float2 uv; float3 rest, light, normal, tint; ushort layer, flags; };        // RtOut taken apart

static float3 quad_normal(const device TerrainVertex *q) {
    return normalize(cross(float3(short3(q[1].pos) - short3(q[0].pos)), float3(short3(q[2].pos) - short3(q[0].pos))));
}
// A corner of the quad q where it is now, from the camera
static float3 rt_corner(const device TerrainVertex &v, const device TerrainVertex *q, float3 origin, constant RtUniforms &r) {
    float3 p = float3(short3(v.pos)) / 256.0;
    uint code = rt_code(q);
    if (!code && !(v.flags & WAVE_WATER)) return p + origin;
    float high = p.y - floor(float(int(q[0].pos[1]) + int(q[1].pos[1]) + int(q[2].pos[1]) + int(q[3].pos[1])) / 1024.0);
    return p + origin + (code ? rt_sway(p + origin + r.world.xyz, code, high, r, r.cam.w) : float3(0.0, rt_swell(p.xz + origin.xz + r.world.xz, r.cam.w) - 0.04, 0.0));
}
vertex RtOut terrain_rt_vs(uint id [[vertex_id]], const device TerrainVertex *verts [[buffer(0)]], constant Uniforms &u [[buffer(1)]],
                           constant float4 &origin [[buffer(2)]], constant RtUniforms &r [[buffer(5)]]) {
    const device TerrainVertex &v = verts[id], *q = verts + (id & ~3u);
    RtOut o;
    o.rest = rt_corner(v, q, origin.xyz, r);
    o.clip = u.viewproj * float4(o.rest, 1.0);
    o.sway = rt_code(q);
    o.uv = float2(v.u, v.v) / (v.flags & FINE_UV ? 128.0 : 16.0);
    o.light = half3(half2(v.sky, v.blk) / 255.0h, half(min(uint(v.ao), 4u)) / 4.0h);
    o.what = uint2(uint(q[0].tint) | uint(q[1].tint) << 8 | uint(q[2].tint) << 16 | (uint(v.flags) | (rt_is_glass(q[3].tint) ? IS_GLASS : 0u)) << 24,
                   uint(v.layer) | pack_float_to_snorm4x8(float4(rt_fold(quad_normal(q)), 0.0, 0.0)) << 16);
    return o;
}
static RtSeen rt_seen(RtOut o) {
    RtSeen s;
    s.uv = o.uv; s.rest = o.rest; s.light = float3(o.light);
    s.tint = unpack_unorm4x8_to_float(o.what.x).rgb;
    s.flags = o.what.x >> 24; s.layer = o.what.y & 0xffffu;
    s.normal = rt_unfold(unpack_snorm4x8_to_float(o.what.y >> 16).xy);
    return s;
}
// Relief from the block's own picture: what is bright in it stands out. The normal of a texel leans by how its neighbours differ
static float3 rt_relief(RtSeen in, float3 n, float2 du, float2 dv, float3 px, float3 py, Tiles tiles) {
    float much = 1.0 - smoothstep(14.0, 44.0, length(in.rest)), det = du.x * dv.y - du.y * dv.x;
    if (much <= 0.0 || abs(det) < 1e-12) return n;
    texture2d_array<float> tile = tiles[min(uint(in.layer) >> 14, 2u)];
    uint id = in.layer & 0x3fffu;
    float e = 1.0 / float(tile.get_width());
    float2 at = (floor(in.uv / e) + 0.5) * e;
    const float3 grey = float3(0.3, 0.5, 0.2);
    float4 l = tile.sample(pixel_sampler, at - float2(e, 0.0), id, level(0.0)), g = tile.sample(pixel_sampler, at + float2(e, 0.0), id, level(0.0)),
           o = tile.sample(pixel_sampler, at - float2(0.0, e), id, level(0.0)), b = tile.sample(pixel_sampler, at + float2(0.0, e), id, level(0.0));
    float2 slope = float2(dot(g.rgb, grey) - dot(l.rgb, grey), dot(b.rgb, grey) - dot(o.rgb, grey));
    // which ways u and v grow, on the face
    float3 along = normalize(px * dv.y - py * du.y) * sign(det), down = normalize(py * du.x - px * dv.x) * sign(det);
    return normalize(n - (along * slope.x + down * slope.y) * (1.9 * much));
}
static float rt_finer(constant RtUniforms &r) { return log2(r.size.x / r.size.z); }
static float4 rt_tile(Tiles tiles, sampler s, float2 uv, ushort id, float level) {
    uint n = min(uint(id) >> 14, 2u), layer = id & 0x3fffu;
    return tiles[n].sample(s, uv, layer, bias(level));
}
// The picture is smaller than what is shown, and all frames together have its detail: so finer levels
fragment RtG terrain_g_fs(RtOut o [[stage_in]], constant RtUniforms &r [[buffer(5)]], Tiles tiles [[texture(2)]], Cuts cuts [[sampler(0)]]) {
    RtSeen in = rt_seen(o);
    float2 du = dfdx(in.uv), dv = dfdy(in.uv);
    float3 px = dfdx(in.rest), py = dfdy(in.rest);
    float4 t = in.flags & CUTOUT ? rt_tile(tiles, cuts[min(uint(in.layer) >> 14, 2u)], in.uv, in.layer, rt_finer(r)) : rt_tile(tiles, tile_sampler, in.uv, in.layer, rt_finer(r));
    if ((in.flags & CUTOUT) && t.a < 0.5) discard_fragment();
    float3 n = dot(in.normal, in.rest) > 0.0 ? -in.normal : in.normal, m = in.flags & EMISSIVE ? n : rt_relief(in, n, du, dv, px, py, tiles);
    return { float4(t.rgb * in.tint, float(in.flags & 63u) / 255.0), float4(in.light, float(o.sway) / 255.0), float4(rt_fold(n), rt_fold(m)), STILL };
}
// How near water is, before all that is solid: into a picture of its own that keeps the nearest. Not its sides
struct RtSurface { float4 clip [[position]]; };
vertex RtSurface water_g_vs(uint id [[vertex_id]], const device TerrainVertex *verts [[buffer(0)]], constant Uniforms &u [[buffer(1)]], constant float4 &origin [[buffer(2)]],
                           constant RtUniforms &r [[buffer(5)]]) {
    const device TerrainVertex &v = verts[id], *q = verts + (id & ~3u);
    if ((v.flags & (FLUID | EMISSIVE)) != FLUID || abs(quad_normal(q).y) < 0.7) return { float4(0.0, 0.0, -1.0, 1.0) };
    return { u.viewproj * float4(rt_corner(v, q, origin.xyz, r), 1.0) };
}
struct RtNear { float z [[color(4)]]; };
fragment RtNear water_g_fs(RtSurface in [[stage_in]]) { return { in.clip.z }; }

// ---- mobs, things, chests ----

struct RtSkin { float4 clip [[position]]; float2 uv; float3 rest; float3 now, was; float4 color [[flat]]; float3 normal [[flat]]; uint layer [[flat]], light [[flat]]; };
// before: the quads of the last frame. The same quad has mostly the same number then; if its picture is another, it has not
vertex RtSkin being_rt_vs(uint id [[vertex_id]], const device EntityVertex *verts [[buffer(0)]], constant Uniforms &u [[buffer(1)]],
                          constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], const device EntityVertex *before [[buffer(7)]]) {
    const device EntityVertex &v = verts[id], *q = verts + (id & ~3u);
    RtSkin o;
    o.clip = u.viewproj * float4(float3(v.pos), 1.0);
    o.clip.z *= 1.0004;     // as entity_vs
    o.now = (air.now * float4(float3(v.pos), 1.0)).xyw;
    float3 last = float3(v.pos) + air.moved.xyz;
    if (id < uint(r.shift.z)) {
        const device EntityVertex &b = before[id];
        if (b.layer == v.layer && all(float2(b.uv) == float2(v.uv)) && distance(float3(b.pos), last) < 2.0) last = b.pos;
    }
    o.was = (air.was * float4(last, 1.0)).xyw;
    o.uv = v.layer & (EL_SKIN | EL_TILE | EL_GUI) ? float2(v.uv) : float2(v.uv) / 16.0;
    o.rest = v.pos;
    float3 n = cross(float3(q[1].pos) - float3(q[0].pos), float3(q[2].pos) - float3(q[0].pos));
    if (dot(n, n) < 1e-12) n = cross(float3(q[2].pos) - float3(q[0].pos), float3(q[3].pos) - float3(q[0].pos));
    o.normal = dot(n, n) < 1e-14 ? float3(0.0, 1.0, 0.0) : normalize(n);
    o.color = float4(uchar4(v.color)) / 255.0;
    o.light = v.light; o.layer = v.layer;
    return o;
}
fragment RtG being_g_fs(RtSkin in [[stage_in]], constant Uniforms &u [[buffer(1)]], constant RtUniforms &r [[buffer(5)]], texture2d_array<float> atlas [[texture(0)]],
                        texture2d_array<float> skins [[texture(1)]], Tiles tiles [[texture(2)]], texture2d<float> glyphs [[texture(5)]], texture2d_array<float> maps [[texture(9)]]) {
    EntityOut e;
    e.layer = in.layer; e.uv = in.uv; e.overlay = in.light >> 8;
    float4 t = entity_texel(e, atlas, skins, tiles, glyphs, maps);
    bool gone = t.a < 0.1 && !(in.layer & EL_SOFT);
    if ((in.layer & (EL_SKIN | EL_DISSOLVE)) == (EL_SKIN | EL_DISSOLVE)) {      // as entity_fs
        uint k = e.overlay >> 8;
        float2 at = in.uv + (float2(k & 63u, (k >> 6) & 63u) - 32.0) / 32.0;
        gone = gone || in.color.a < skins.sample(pixel_sampler, at, k >> 12, level(0.0)).a;
        in.color.a = 1.0;
    }
    t *= in.color;
    // half seen through: so many of its pixels, others in each frame
    if (gone || t.a < 0.98 && t.a <= rt_noise(uint2(in.clip.xy), r.step.w)) discard_fragment();
    RtFace f = rt_skin_face(t.rgb, dot(in.normal, in.rest) > 0.0 ? -in.normal : in.normal, in.light);
    bool bare = in.layer & EL_BARE;
    if (bare) f.color = rt_dec(t.rgb);
    else if (in.layer & (EL_GLINT | EL_GLINT_WORN)) f.color = min(f.color + rt_dec(glint(e, u, skins)) * 2.0, 1.0);
    float2 fold = rt_fold(f.n), motion = (in.was.xy / in.was.z - in.now.xy / in.now.z) * float2(0.5, -0.5);
    return { float4(rt_enc(f.color), float(bare ? IS_BEING | IS_BARE : IS_BEING) / 255.0), float4(f.sky, f.blk, 1.0, 0.0), float4(fold, fold), in.was.z > 0.01 ? motion : STILL };
}

// ---- light ----

struct RtSpot { RtFace f; float3 rest; float w; uint flags; };      // what a pixel shows
static RtSpot rt_spot(uint2 at, float z, constant Uniforms &u, constant RtUniforms &r, constant RtAir &air, texture2d<float> g_color, texture2d<float> g_light, texture2d<float> g_normal) {
    RtSpot s;
    float4 c = g_color.read(at), l = g_light.read(at), n = g_normal.read(at);
    s.flags = uint(c.a * 255.0 + 0.5);
    s.w = rt_far(z, air);
    s.rest = rt_place(rt_ndc(float2(at) + 0.5, r), s.w, air);
    s.f.color = rt_dec(c.rgb);
    s.f.n = rt_unfold(n.xy); s.f.m = rt_unfold(n.zw);
    s.f.sky = l.x; s.f.blk = l.y; s.f.ao = l.z; s.f.own = 0.0;
    s.f.flags = s.flags & 63u;
    return s;
}
// How the sun's light arrives: a ray to somewhere in its disc, so that shadows get softer the farther away is what throws them
static float rt_faces_sun(RtFace f, constant RtUniforms &r) {
    if (r.light.w <= 0.0 || f.sky <= 0.0) return 0.0;
    return rt_facing(f.n, r.light.xyz, f.flags) > 0.0 ? rt_facing(f.m, r.light.xyz, f.flags) : 0.0;
}
static float3 rt_sun(const thread RtWorld &w, RtFace f, float3 rest, uint2 at, bool seen) {       // seen: through water
    constant RtUniforms &r = w.r;
    float a = rt_noise(at, r.step.w) * 6.2831853, q = sqrt(rt_noise(at.yx + 17u, r.step.w + 31.0)) * SUN_WIDE;
    float3 l = r.light.xyz, x = normalize(cross(l, abs(l.y) < 0.9 ? float3(0.0, 1.0, 0.0) : float3(1.0, 0.0, 0.0))), y = cross(l, x);
    float3 to = normalize(l + (x * cos(a) + y * sin(a)) * q);
    // the farther, the less exact is the place: a pixel's own size keeps a face out of its own shadow
    float3 from = rest + r.cam.xyz + f.n * (0.006 + 0.0006 * length(rest));
    return rt_shadow(w, from, to, rt_plant(f.n, f.flags) ? PLANT_FREE : 0.001, seen) ? 0.0 : rt_stained(w, from, to, 512.0, true);
}
// Which pixel of four a kernel of half the size looks at, another one in each frame
static uint2 rt_one_of(uint frame) { uint j = frame & 3u; return uint2((j ^ j >> 1) & 1u, j >> 1); }
#define RT_AT uint2 at [[thread_position_in_grid]]
// One pixel of four first. sun: x how much of it gets there, below 0 where nobody has asked, y how far the place is. lamps: the numbers of
// the three strongest, + 32768 where their light gets there. Only with glass about: tints, the colours glass gives them, of the sun and of the lamps
constant uint NO_LAMP = 0x7fff;
#define RT_FOUND(how) texture2d<float, access::how> suns [[texture(19)]], texture2d<ushort, access::how> named [[texture(20)]], \
    texture2d<ushort, access::how> tints [[texture(21), function_constant(GLASS)]]
static ushort rt_pack_tint(float3 c) { uint3 v = uint3(sqrt(saturate(c)) * float3(31.0, 63.0, 31.0) + 0.5); return ushort(v.r | v.g << 5 | v.b << 11); }
static float3 rt_tint(uint v) { float3 c = float3(v & 31u, v >> 5 & 63u, v >> 11) / float3(31.0, 63.0, 31.0); return c * c; }
kernel void rt_first_cs(RT_AT, RT_WORLD, RT_G, RT_FOUND(write)) {
    RT_W;
    uint2 px = min(at * 2u + rt_one_of(uint(r.step.w)), uint2(r.size.xy) - 1u);
    float z = g_depth.read(px);
    float sun = -1.0, far = FAR_AWAY;
    ushort4 names = NO_LAMP, tint = 0xffff;
    if (z > 0.0) {
        RtSpot s = rt_spot(px, z, u, r, air, g_color, g_light, g_normal);
        far = s.w;
        if (!(s.flags & IS_BARE)) {
            if (rt_faces_sun(s.f, r) > 0.0) {
                float3 c = rt_sun(w, s.f, s.rest, at, g_water.read(px).r > 0.0 || r.more.z > 0.5);
                sun = GLASS ? max3(c.r, c.g, c.b) : c.r;
                if (GLASS && sun > 0.0) tint.x = rt_pack_tint(c / sun);
            }
            RtNear3 o;
            float3 place = s.rest + r.cam.xyz;
            rt_near_lamps(w, place, s.f, 3, o);
            for (uint j = 0; j < 3 && rt_lamp_counts(o, j); j++) {
                float3 c = rt_lamp_free(w, place, s.f.n, o.which[j]);
                names[j] = o.which[j] | (c.r + c.g + c.b > 0.0 ? 0x8000u : 0u);
                if (GLASS) tint[j + 1] = rt_pack_tint(c);
            }
        }
    }
    suns.write(float4(sun, far, 0.0, 0.0), at);
    named.write(names, at);
    if (GLASS) tints.write(tint, at);
}
// The other pixels: what those about them on the same ground have found, by how near they are. A ray of their own where there are none:
// at edges, among leaves and grass
struct RtKnown { float2 sun[4]; ushort4 lamp[4], tint[4]; uint many; };
static RtKnown rt_known(uint2 at, float far, texture2d<float> suns, texture2d<ushort> named, texture2d<ushort> tints, constant RtUniforms &r) {
    uint2 one = rt_one_of(uint(r.step.w));
    int2 most = int2(suns.get_width(), suns.get_height()) - 1, off = int2(at) - int2(one), b = off >> 1;
    RtKnown k;
    k.many = 0;
    for (int i = 0; i < 4; i++) {
        int2 o = int2(i & 1, i >> 1);
        if (any(o > (off & 1))) continue;               // exactly between, or none of its business
        uint2 q = uint2(clamp(b + o, 0, most));
        float2 v = suns.read(q).xy;
        if (abs(v.y - far) > 0.1 + 0.02 * far) continue;
        if (GLASS) k.tint[k.many] = tints.read(q);
        k.sun[k.many] = v; k.lamp[k.many++] = named.read(q);
    }
    return k;
}
// 0..1, or -1: unknown
static float3 rt_known_sun(const thread RtKnown &k) {
    float sum = 0.0, all = 0.0;
    float3 c = 0.0;
    for (uint i = 0; i < k.many; i++) if (k.sun[i].x >= 0.0) { sum += k.sun[i].x; all += 1.0; if (GLASS) c += k.sun[i].x * rt_tint(k.tint[i].x); }
    return all > 0.0 ? (GLASS ? c : float3(sum)) / all : -1.0;
}
// Under leaves one ray of many gets through, here in this frame, there in the next: sparks. One is only as bright as those about it allow
static float3 rt_calm(float3 sun, uint2 at, texture2d<float> suns) {
    int2 most = int2(suns.get_width(), suns.get_height()) - 1, b = int2(at) / 2;
    float sum = 0.0, all = 0.001;
    for (int i = 0; i < 9; i++) { float v = suns.read(uint2(clamp(b + int2(i % 3 - 1, i / 3 - 1), 0, most))).x; if (v >= 0.0) { sum += v; all += 1.0; } }
    float much = 0.05 + 2.5 * sum / all;
    return GLASS ? sun * min(1.0, much / max(max3(sun.r, sun.g, sun.b), 1e-3)) : float3(min(sun.r, much));
}
static float3 rt_known_lamp(const thread RtKnown &k, uint id) {
    float sum = 0.0, all = 0.0;
    float3 c = 0.0;
    for (uint i = 0; i < k.many; i++) for (uint j = 0; j < 3; j++) if ((k.lamp[i][j] & 0x7fffu) == id) {
        sum += float(k.lamp[i][j] >> 15); all += 1.0;
        if (GLASS) c += rt_tint(k.tint[i][j + 1]);
    }
    return all > 0.0 ? (GLASS ? c : float3(sum)) / all : -1.0;
}
// Alpha: how far, along the view
kernel void rt_light_cs(RT_AT, RT_WORLD, RT_G, RT_FOUND(sample), texture2d<float, access::write> out [[texture(17)]]) {
    RT_W;
    float z = g_depth.read(at);
    if (z <= 0.0) {         // nothing there. Where no sky is drawn over it: the colour in which all ends
        float3 end = r.more.z > 0.5 ? rt_deep(air) : r.more.y > 0.5 ? float3(0.0) : rt_dec(u.fog.rgb);
        out.write(float4(rt_enc(end), FAR_AWAY), at);
        return;
    }
    RtSpot s = rt_spot(at, z, u, r, air, g_color, g_light, g_normal);
    if (s.flags & IS_BARE) { out.write(float4(rt_enc(s.f.color), s.w), at); return; }
    RtFace f = s.f;
    float3 place = s.rest + r.cam.xyz, asked = 0.0;
    RtKnown k = rt_known(at, s.w, suns, named, tints, r);
    RtNear3 o;
    rt_near_lamps(w, place, f, 3, o);
    for (uint j = 0; j < 3 && rt_lamp_counts(o, j); j++) {
        float3 free = rt_known_lamp(k, o.which[j]);
        if (free.x < 0.0) free = rt_lamp_free(w, place, f.n, o.which[j]);
        asked += lamp_color[lamps.lamp[o.which[j]].what & 7u] * o.best[j] * free;
    }
    if (s.flags & IS_BEING) f.own = 0.0;
    float faces = rt_faces_sun(f, r);
    float3 sun = 0.0;
    if (faces > 0.0) { sun = rt_known_sun(k); if (sun.x < 0.0) sun = rt_sun(w, f, s.rest, at, g_water.read(at).r > 0.0 || r.more.z > 0.5); if (sun.r + sun.g + sun.b > 0.0) sun = rt_calm(sun, at, suns); }
    float3 much = faces * sun;
    if (r.more.z > 0.5) much = rt_drowned(f, much, s.rest, r);
    float3 c = rt_lit(f, much, rt_lamp_sum(o, asked, air), u, air, rt_bounce(place, f.m, r, air));
    out.write(float4(rt_enc(rt_fog(c, s.rest, u, sky, r, air)), s.w), at);
}

// ---- water ----

static float2 rt_small(float4 a) { a = sin(a); return float2(dot(a, float4(0.030, -0.016, 0.028, 0.006)), dot(a, float4(0.010, 0.034, -0.014, 0.030))); }
// The slope of the water there; d: from the camera
static float2 rt_ripples(float3 rest, float3 d, constant RtUniforms &r) {
    float far = length(rest);
    float2 place = rest.xz + r.world.xz;
    if (d.y > 0.0) return rt_slope(place, r.cam.w, far * 0.0014 / max(d.y, 0.08));
    if (r.more.x > 0.5) place = (floor(place * 16.0) + 0.5) / 16.0;             // ripples as square as the blocks
    float2 s = rt_slope(place, r.cam.w, far * 0.0014 / max(-d.y, 0.08));
    if (r.more.x > 0.5) {       // and small ones between them, so that neighbours differ
        float4 a = float4(dot(place, float2(17.3, 6.1)), dot(place, float2(-9.7, 21.9)), dot(place, float2(26.3, -13.7)), dot(place, float2(5.9, 31.1)));
        s = s * 0.45 + rt_small(a + r.cam.w * float4(2.1, 2.6, 3.1, 3.4)) * saturate(2.0 - far * 0.02);
    }
    return s;
}
// Along a ray over the picture: what it shows there, if the ray goes behind it and not far behind
static bool rt_picture(float3 from, float3 d, float start, constant RtUniforms &r, constant RtAir &air, texture2d<float> lit, texture2d<float> g_water, thread float3 &c, thread float &way) {
    float4 a = air.now * float4(from, 1.0), b = air.now * float4(d, 0.0);
    float t = 0.1 + 0.25 * start, was = 0.0;
    for (uint i = 0; i < 28; i++) {
        float4 s = a + b * t;
        if (s.w <= 0.05) return false;
        float2 uv = rt_uv_of(s) + r.shift.xy * float2(0.5, -0.5);
        if (any(uv != saturate(uv))) return false;
        uint2 p = uint2(uv * r.size.xy);
        float gap = s.w - lit.read(p).a;
        if (gap > 0.0 && g_water.read(p).r <= 0.0 && gap < (t - was) * abs(b.w) + 0.35) {       // between the last step and this one: halved four times
            float lo = was, hi = t;
            for (uint k = 0; k < 4; k++) {
                float mid = 0.5 * (lo + hi);
                float4 q = a + b * mid;
                float2 v = rt_uv_of(q) + r.shift.xy * float2(0.5, -0.5);
                if (q.w - lit.read(uint2(v * r.size.xy)).a > 0.0) hi = mid; else lo = mid;
            }
            float4 q = a + b * hi;
            p = uint2((rt_uv_of(q) + r.shift.xy * float2(0.5, -0.5)) * r.size.xy);
            float4 l = lit.read(p);
            if (abs(q.w - l.a) > 0.3 + 0.02 * l.a || g_water.read(p).r > 0.0) return false;       // what lies under water is no mirror image
            c = rt_dec(l.rgb); way = hi;
            return true;
        }
        was = t;
        t = t * 1.22 + 0.06;
    }
    return false;
}
// What the surface shows, at half the size: from above its mirror, from below all of it. Alpha 1 where there is water
kernel void rt_water_cs(RT_AT, RT_WORLD, RT_G, texture2d<float> lit [[texture(17)]], texture2d<float, access::write> out [[texture(18)]]) {
    RT_W;
    uint k = uint(r.step.w);
    // a thread has two places beside each other and works out one of them, by turns. The other says nothing: it is read from those about it
    at = uint2(at.x * 2u + ((at.y + (k >> 2)) & 1u), at.y);
    out.write(0.0, uint2(at.x ^ 1u, at.y));
    uint2 most = uint2(r.size.xy) - 1u, px = 0;
    float z = 0.0;
    for (uint i = 0; i < 4 && z <= 0.0; i++) {      // another of the four pixels in each frame, if there is water
        uint j = (i + k) & 3u;
        px = min(at * 2u + uint2((j ^ j >> 1) & 1u, j >> 1), most);
        z = g_water.read(px).r;
    }
    if (z <= 0.0) { out.write(0.0, at); return; }
    float3 rest = rt_place(rt_ndc(float2(px) + 0.5, r), rt_far(z, air), air), d = normalize(rest), from = rest + r.cam.xyz;
    float2 s = rt_ripples(rest, d, r);
    float3 c = 0.0;
    if (abs(rest.y) < 0.3 && dot(rest.xz, rest.xz) < 0.8) w.mask &= 1u;     // the surface goes through his own head: rays would begin inside it. No bodies here
    if (r.more.z > 0.5) {               // the surface from below: a window to the sky straight above, a mirror about it
        float3 n = -normalize(float3(-s.x, 1.0, -s.y)), through = refract(d, n, 1.33), seen = rt_deep(air);
        float mirror = dot(through, through) > 0.5 ? 0.02 + 0.98 * pow(1.0 - saturate(through.y), 5.0) : 1.0;
        if (mirror > 0.05) {            // the ground and what swims, seen in the water's surface
            float3 back = reflect(d, n);
            back.y = min(back.y, -0.004);
            back = normalize(back);
            RtHit h = { };
            if (rt_find(w, from - float3(0.0, 0.01, 0.0), back, 40.0, h)) seen += (rt_shade(w, h, back, from, 0.3, exp(-WATER_LOST * 2.0)) - seen) * exp(-WATER_LOST * h.t * 0.55);
        }
        if (mirror < 1.0) seen = mix(rt_look(w, from + float3(0.0, 0.01, 0.0), through), seen, mirror);
        c = seen;
    } else {
        float3 n = normalize(float3(-s.x, 1.0, -s.y));
        if (dot(n, d) > -0.02) n = normalize(n - d * (dot(n, d) + 0.02));
        float3 away = reflect(d, n);
        away.y = max(away.y, 0.004);
        away = normalize(away);
        float way;
        if (rt_picture(rest, away, rt_noise(at, r.step.w), r, air, lit, g_water, c, way)) c = rt_glazed(w, from, away, way, c);
        else c = rt_look(w, from + float3(0.0, 0.004, 0.0), away);
    }
    out.write(float4(min(c, 60.0), 1.0), at);
}

// What the nearest pane mirrors, at half the size, and how far away the pane is: 0 where there is none. Only with glass about. As bits of half4: into
// the picture that had the tints, which nobody needs any more
kernel void rt_pane_cs(RT_AT, RT_WORLD, RT_G, texture2d<float> lit [[texture(17)]], texture2d<ushort, access::write> out [[texture(21)]]) {
    RT_W;
    uint k = uint(r.step.w), first = uint(r.pane_high.w);           // only where the box of all glass is
    at += uint2(first & 4095u, first >> 12);
    at = uint2(at.x * 2u + ((at.y + k) & 1u), at.y);                // one of two by turns, as the water
    out.write(ushort4(0), uint2(at.x ^ 1u, at.y));
    uint2 px = min(at * 2u + rt_one_of(k >> 1), uint2(r.size.xy) - 1u);
    float z = g_depth.read(px);
    float3 rest = rt_place(rt_ndc(float2(px) + 0.5, r), z > 0.0 ? rt_far(z, air) : 512.0, air);
    float most = length(rest);
    float3 d = rest / most, from = r.cam.xyz;
    float2 part;
    float t = 0.0;
    float3 n = 0.0;
    if (rt_pane_near(r.pane_low, r.pane_high, from, d, most, part)) {
        RtQuery q(ray(from, d, part.x, part.y), top, RT_PANES, intersection_params());
        for (uint i = 0; i < 24 && q.next(); i++) {
            RtPoint p = rt_point(secs, q.get_candidate_user_instance_id() & ~RT_PANE, 0, q.get_candidate_primitive_id(), q.get_candidate_triangle_barycentric_coord());
            float3 side = rt_across(p);
            if (dot(side, d) < 0.0 && rt_is_glass(p.q[3].tint)) { t = q.get_candidate_triangle_distance(); n = side; q.commit_triangle_intersection(); }
        }
    }
    if (t <= 0.0) { out.write(ushort4(0), at); return; }
    n = normalize(n);
    float3 away = normalize(reflect(d, n)), c;
    float way;
    from += d * t + n * 0.004;
    if (rt_picture(d * t, away, rt_noise(at, r.step.w), r, air, lit, g_water, c, way)) c = rt_glazed(w, from, away, way, c);
    else c = rt_look(w, from, away);
    out.write(as_type<ushort4>(half4(float4(min(c, 60.0), t))), at);
}
// The mirror image of the pane at that pixel; false: only panes at another distance have one there
static bool rt_pane_mirror(float2 px, float far, float flat, texture2d<ushort> panes, thread float3 &c) {
    float2 p = px * 0.5 - 0.5, part = fract(p);
    int2 low = int2(floor(p)), most = int2(panes.get_width(), panes.get_height()) - 1;
    float4 sum = 0.0;
    for (int i = 0; i < 4; i++) {
        int2 o = int2(i & 1, i >> 1);
        float4 m = float4(as_type<half4>(panes.read(uint2(clamp(low + o, 0, most)))));
        float2 near = select(1.0 - part, part, o == 1) + 0.05;
        if (m.a > 0.0 && abs(m.a - far) < 0.05 + 0.01 * far / max(flat, 0.05)) sum += float4(m.rgb, 1.0) * near.x * near.y;
    }
    c = sum.rgb / max(sum.a, 1e-4);
    return sum.a > 0.0;
}

// All that one can see through. The pipeline does not blend: what lies behind is read here, so that it can be done with linear light
fragment float4 translucent_rt_fs(RtOut o [[stage_in]], float4 behind [[color(0)]], RT_LIT, Tiles tiles [[texture(2)]],
                                  texture2d<float> lit [[texture(17)]], texture2d<float> mirrors [[texture(18)]], texture2d<ushort> panes [[texture(19)]]) {
    RtSeen in = rt_seen(o);
    float3 back = rt_dec(behind.rgb);
    bool water = (in.flags & FLUID) && !(in.flags & EMISSIVE) && abs(in.normal.y) > 0.7, below = r.more.z > 0.5;
    float far = length(in.rest);
    float3 d = in.rest / far;
    if (water && (below || (in.normal.y > 0.0 && in.rest.y < 0.0))) {
        float2 half_one = float2(1.0 / r.size.x, 0.0), there = o.clip.xy / r.size.xy;       // half a texel of the mirrors: only every other one says something
        float4 m = 0.5 * (mirrors.sample(level_sampler, there - half_one, level(0.0)) + mirrors.sample(level_sampler, there + half_one, level(0.0)));
        float3 seen = m.a > 0.02 ? m.rgb / m.a : below ? rt_deep(air) : rt_sky(normalize(float3(d.x, abs(d.y), d.z)), sky, r, air);
        if (below) return rt_out(rt_fog(seen, in.rest, u, sky, r, air));
        float2 s = rt_ripples(in.rest, d, r);
        float3 n = normalize(float3(-s.x, 1.0, -s.y));
        if (dot(n, d) > -0.02) n = normalize(n - d * (dot(n, d) + 0.02));
        // through it: where the bent ray meets the ground, found twice from how deep the picture is there. Straight on where that is not under water
        float3 bent = refract(d, n, 1.0 / 1.33), look = d;
        float here = (air.now * float4(in.rest, 1.0)).w, first = lit.read(uint2(o.clip.xy)).a, way = min((first - here) * far / here, 48.0), deeper = -d.y * way;
        for (uint i = 0; i < 2; i++) {
            float along = min(deeper / max(-bent.y, 0.2), 48.0);
            float4 clip = air.now * float4(in.rest + bent * along, 1.0);
            float2 uv = rt_uv_of(clip) + r.shift.xy * float2(0.5, -0.5);
            if (clip.w <= 0.05 || any(uv != saturate(uv))) { if (i == 0 && deeper > 0.02) { way = along; look = bent; } break; }     // below the picture: the ground straight on, by the light of the bent way
            float4 l = lit.read(uint2(uv * r.size.xy));
            float3 floor_at = rt_place(uv * float2(2.0, -2.0) + float2(-1.0, 1.0) - r.shift.xy, min(l.a, 500.0), air);
            deeper = in.rest.y - floor_at.y;
            if (l.a < here || deeper < 0.02) break;
            way = min(deeper / max(-bent.y, 0.2), 48.0); look = bent; back = rt_dec(l.rgb);
        }
        way = max(way, 0.0);
        float sky_light = in.light.x, deep = -look.y * way, caustic = 1.0;
        if (r.light.w > 0.0 && r.step.z > 0.5 && way < 48.0) {
            float2 down = in.rest.xz + r.world.xz + look.xz * way + r.light.xz / max(r.light.y, 0.3) * deep * 0.7;       // where the light came in
            caustic = mix(1.0, 0.03 + 0.27 * rt_caustic(down, deep, r.cam.w), saturate(deep * 1.5) * exp(-far * 0.012) * saturate(r.light.y * 4.0));
        }
        // under a high sun a lake takes more of the light on its way down, or it looks like a pool. By eye
        float noon = r.step.z > 0.5 ? smoothstep(0.15, 0.5, r.light.y) * r.light.w : 0.0;
        back *= exp(-mix(WATER_LOST * 1.6, float3(0.62, 0.25, 0.14), noon) * deep) * mix(1.0, mix(0.5, 0.34, noon), saturate(deep * 2.0)) * mix(1.0, caustic, sky_light * 0.7);
        // the tint of the place (a swamp's, a warm sea's) colours what the water itself sends back
        RtFace f;
        f.n = float3(0.0, 1.0, 0.0); f.blk = in.light.y;
        float3 body = mix(float3(0.01, 0.07, 0.16), rt_dec(in.tint), 0.35) * 0.35;
        float3 light = (air.up.rgb + air.direct.rgb * 0.35) * sky_light * sky_light + rt_glimmer(f, air) + rt_dec(light_color(0.0, 0.0, u));
        float3 under = back * exp(-WATER_LOST * way) + body * light * (1.0 - exp(-WATER_LOST.g * way * 1.5));
        float mirror = 0.07 + 0.93 * pow(1.0 - saturate(-dot(n, d)), 3.4);        // more than water has: by eye
        return rt_out(rt_fog(mix(under, seen, mirror), in.rest, u, sky, r, air));
    }
    float4 t = rt_tile(tiles, tile_sampler, in.uv, in.layer, rt_finer(r));
    RtFace f;
    f.color = rt_dec(t.rgb * in.tint);
    if ((in.flags & (FLUID | EMISSIVE)) == FLUID) f.color *= 0.3;           // the side of water: as dark as water, not a wall
    f.n = f.m = dot(in.normal, in.rest) > 0.0 ? -in.normal : in.normal;
    f.sky = in.light.x; f.blk = in.light.y; f.ao = in.light.z; f.own = 0.0; f.flags = in.flags & 63u;
    // whether the sun arrives, only the game's light can tell here
    float direct = r.light.w > 0.0 ? saturate(dot(f.n, r.light.xyz)) * smoothstep(0.86, 1.0, f.sky) : 0.0;
    float3 own = rt_fog(rt_lit(f, direct, rt_glimmer(f, air), u, air, rt_bounce(in.rest + r.cam.xyz, f.m, r, air)), in.rest, u, sky, r, air);
    if (!(in.flags & IS_GLASS) || r.pane_low.w == 0.0) return float4(rt_enc(mix(back, own, t.a)), 1.0);
    float3 c = rt_pane(back, float4(t.rgb * in.tint, t.a), own), seen;
    float flat = saturate(-dot(f.n, d));
    float3 place = in.rest + r.cam.xyz;     // farther away nobody has looked, and there is something old in the picture
    if (all(place > r.pane_low.xyz - 0.1) && all(place < r.pane_high.xyz + 0.1) && rt_pane_mirror(o.clip.xy, far, flat, panes, seen)) c = mix(c, rt_fog(seen, in.rest, u, sky, r, air), 0.04 + 0.96 * pow(1.0 - flat, 5.0));
    return float4(rt_enc(c), 1.0);
}
// Terrain in the pictures a wormhole's mouth is made of (_hr_side): in the same light, but nothing is asked of rays or of the picture
fragment float4 mouth_rt_fs(RtOut o [[stage_in]], RT_LIT, Tiles tiles [[texture(2)]], Cuts cuts [[sampler(0)]]) {
    RtSeen in = rt_seen(o);
    float2 du = dfdx(in.uv), dv = dfdy(in.uv);
    float3 px = dfdx(in.rest), py = dfdy(in.rest);
    float4 t = in.flags & CUTOUT ? tiles[min(uint(in.layer) >> 14, 2u)].sample(cuts[min(uint(in.layer) >> 14, 2u)], in.uv, in.layer & 0x3fffu)
                                 : tiles[min(uint(in.layer) >> 14, 2u)].sample(tile_sampler, in.uv, in.layer & 0x3fffu);
    if ((in.flags & CUTOUT) && t.a < 0.5) discard_fragment();
    RtFace f;
    f.color = rt_dec(t.rgb * in.tint);
    f.n = f.m = dot(in.normal, in.rest) > 0.0 ? -in.normal : in.normal;
    if (!(in.flags & (FLUID | EMISSIVE))) f.m = rt_relief(in, f.n, du, dv, px, py, tiles);
    f.sky = in.light.x; f.blk = in.light.y; f.ao = in.light.z; f.own = 0.0; f.flags = in.flags;
    if ((in.flags & (FLUID | EMISSIVE)) == FLUID) {         // water: what lies under it stays a little
        if (f.n.y < 0.7) return float4(rt_enc(rt_fog(rt_lit(f, 0.0, rt_glimmer(f, air), u, air), in.rest, u, sky, r, air)), t.a);
        float3 d = normalize(in.rest);
        float2 s = rt_ripples(in.rest, d, r);
        float3 n = normalize(float3(-s.x, 1.0, -s.y)), away = reflect(d, n), body = mix(float3(0.01, 0.07, 0.16), rt_dec(in.tint), 0.35) * 0.35;
        away.y = abs(away.y) + 0.004;
        body *= (air.up.rgb + air.direct.rgb * 0.35) * f.sky * f.sky + rt_glimmer(f, air) + rt_dec(light_color(0.0, 0.0, u));
        float mirror = 0.07 + 0.93 * pow(1.0 - saturate(-dot(n, d)), 3.4);
        float3 c = mix(body, rt_sky(normalize(away), sky, r, air) * f.sky, mirror);
        return float4(rt_enc(rt_fog(c, in.rest, u, sky, r, air)), mix(0.8, 1.0, mirror));
    }
    // the sun as in rt_faces_sun. What keeps it away is told by the land's heights, of his own side only (_hr_side), and by the game's light
    float direct = rt_faces_sun(f, r) * smoothstep(0.86, 1.0, f.sky);
    if (direct > 0.0) {
        RtFarHit h;
        direct = rt_distant(r, rt_eye(r), in.rest + f.n * (0.02 + 0.001 * length(in.rest)), r.light.xyz, rt_plant(f.n, f.flags) ? PLANT_FREE : 0.01, 0, SUN_WIDE, h) ? 0.0 : direct * h.free;
    }
    return float4(rt_enc(rt_fog(rt_lit(f, direct, rt_glimmer(f, air), u, air, rt_bounce(in.rest + r.cam.xyz, f.m, r, air)), in.rest, u, sky, r, air)), t.a);
}
// The light of 2. as what the third step begins with
fragment float4 rt_begin_fs(float4 at [[position]], texture2d<float> lit [[texture(17)]]) { return float4(lit.read(uint2(at.xy)).rgb, 1.0); }

// ---- the sky behind everything ----

struct SkyOut { float4 clip [[position]]; float3 d; };
// One triangle over all of it. The direction through a point (x, y) of the screen is the one with r0.d = x r3.d and r1.d = y r3.d, r being
// the rows of the matrix: the cross product below, and that is linear in x and y. (Uniforms.invvp is not filled in)
vertex SkyOut sky_rt_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
    float2 p = float2(id == 1u ? 3.0 : -1.0, id == 2u ? 3.0 : -1.0);
    float4x4 m = transpose(u.viewproj);
    float3 d = cross(m[0].xyz - p.x * m[3].xyz, m[1].xyz - p.y * m[3].xyz);
    return { float4(p, 0.0, 1.0), dot(cross(m[0].xyz, m[1].xyz), m[3].xyz) < 0.0 ? -d : d };
}
fragment float4 sky_rt_fs(SkyOut in [[stage_in]], constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]],
                          texture2d<float> sky [[texture(10)]]) {
    float3 d = normalize(in.d);
    if (r.more.z > 0.5) {               // the eye in water: more water, as rt_fog ends
        float3 deep = rt_deep(air) + rt_shafts(d * 64.0, r, air), through = refract(d, float3(0.0, -1.0, 0.0), 1.33);
        // upwards there is a surface, and it is so near that it is cut away: its window to the sky, as rt_water_cs has it
        if (d.y > 0.0 && dot(through, through) > 0.5) deep = mix(min(rt_sky(through, sky, r, air), 60.0), deep, 0.02 + 0.98 * pow(1.0 - saturate(through.y), 5.0));
        return float4(rt_enc(deep), 1.0);
    }
    return float4(rt_enc(rt_sky(d, sky, r, air)), 1.0);
}

// ---- light that comes back, and how open the sky is ----

// A place in the world for each group, a direction for each of its threads
constant uint PROBE_RAYS = 48;
kernel void rt_probe_cs(uint group [[threadgroup_position_in_grid]], uint groups [[threadgroups_per_grid]], uint k [[thread_index_in_threadgroup]],
                        threadgroup float4 *seen [[threadgroup(0)]], threadgroup float *free [[threadgroup(1)]], device RtAir &to [[buffer(8)]], RT_WORLD) {
    RT_W;
    uint i = (uint(r.step.w) * groups + group) & 32767u, l = i >> 14;
    int s = l ? 8 : 2;
    int3 first = probe_first(r.world.xyz, float(s)), g = first + ((int3(i & 31u, i >> 10 & 15u, i >> 5 & 31u) - first) & (PROBES - 1));
    float3 from = float3(g * s) + 0.5 - r.world.xyz + r.cam.xyz;
    float y = 1.0 - (2.0 * float(k) + 1.0) / float(PROBE_RAYS), a = float(k) * 2.3999632, x = sqrt(1.0 - y * y);
    float3 d = float3(x * cos(a), y, x * sin(a));
    float4 c = 0.0;                 // w: 1 = from inside
    RtHit h = { };
    {
        RtQuery q(ray(from, d, 0.001, 64.0), top, RT_SOLID, intersection_params());
        while (q.next()) if (rt_candidate(w, q)) q.commit_triangle_intersection();
        if (q.get_committed_intersection_type() != intersection_type::none) {
            h = { q.get_committed_user_instance_id(), q.get_committed_geometry_id(), q.get_committed_primitive_id(),
                  q.get_committed_triangle_barycentric_coord(), q.get_committed_distance() };
            if (h.geom == 0) {
                RtPoint p = rt_point(secs, h.inst, h.geom, h.prim, h.at);
                float3 o = float3(short3(p.q[0].pos));
                if (dot(cross(float3(short3(p.q[1].pos)) - o, float3(short3(p.q[2].pos)) - o), d) > 0.0) c.w = 1.0;
            }
            if (c.w == 0.0) c.rgb = rt_shade(w, h, d, from, 1.0, 1.0, false) * rt_stained(w, from, d, h.t) * 4.0 / float(PROBE_RAYS);
        }
    }
    seen[k] = c;
    if (k < 6) {
        float3 e = 0.0;
        e[k >> 1] = k & 1 ? -1.0 : 1.0;
        RtQuery q(ray(from, e, 0.001, 16.0), top, RT_SOLID, intersection_params());
        while (q.next()) {}
        free[k] = q.get_committed_intersection_type() == intersection_type::none ? 16.0 : q.get_committed_distance();
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);
    float back = 0.0;
    uint key = probe_key(g, s);
    if (k < 6) {                    // a side of the cube each
        float3 sum = 0.0;
        for (uint j = 0; j < PROBE_RAYS; j++) {
            float y = 1.0 - (2.0 * float(j) + 1.0) / float(PROBE_RAYS), a = float(j) * 2.3999632, x = sqrt(1.0 - y * y);
            float3 d = float3(x * cos(a), y, x * sin(a));
            sum += seen[j].rgb * max(k & 1 ? -d[k >> 1] : d[k >> 1], 0.0);
            back += seen[j].w;
        }
        float ease = (to.key[i] & ~(1u << 30)) == key && r.step.y < 0.5 ? 1.0 - exp(-r.step.x * 32768.0 / float(groups) * 2.0) : 1.0;
        half3 now = half3(min(sum / air.glow.w, 1000.0));
        to.probe[i].light[k] = half4(mix(ease < 1.0 ? to.probe[i].light[k].rgb : now, now, half(ease)), half(free[k]));
    }
    threadgroup_barrier(mem_flags::mem_device);
    if (k == 0) to.key[i] = key | (back > float(PROBE_RAYS / 8) ? 1u << 30 : 0u);
}
// How much of the sky the camera sees, for the next frame: rays upwards, eased in, so that eyes get used to a cave
kernel void rt_open_cs(device RtAir &to [[buffer(8)]], RT_WORLD) {
    float open = 0.0;
    for (uint k = 0; k < 4; k++) {              // of 16, by turns
        uint i = k * 4u + (uint(r.step.w) & 3u);
        float y = 0.25 + 0.7 * (float(i) + 0.5) / 16.0, a = float(i) * 2.3999632, s = sqrt(1.0 - y * y);
        RtQuery q(ray(r.cam.xyz, float3(s * cos(a), y, s * sin(a)), 0.1, 96.0), top, RT_SOLID, intersection_params());
        while (q.next()) {}
        open += q.get_committed_intersection_type() == intersection_type::none ? 0.25 : q.get_committed_distance() / 96.0 / 4.0;
    }
    float ease = r.step.y > 0.5 ? 1.0 : 1.0 - exp(-r.step.x * 2.5);
    to.open.x = mix(to.open.x, saturate(open * 2.0), ease);
}

// ---- to the full size ----

// The full picture is kept with ten bits a colour: 0.. as 0..1. Rounded up or down by chance, so that small steps add up as well
static float3 rt_pack(float3 c, uint2 at, float frame) { c = max(c, 0.0); return c / (1.0 + c) + (rt_noise(at, frame) - 0.5) / 1023.0; }
static float3 rt_unpack(float3 c) { return c / (1.0 - min(c, 0.98)); }
static float3 to_ycc(float3 c) { return float3(dot(c, float3(0.25, 0.5, 0.25)), 0.5 * (c.r - c.b), 0.5 * c.g - 0.25 * (c.r + c.b)); }
static float3 from_ycc(float3 c) { float t = c.x - c.z; return float3(t + c.y, c.x + c.z, t - c.y); }
#define RT_NOW constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], texture2d<float> now [[texture(0)]]
static half3 rt_unpack(half3 c) { return c / (1.0h - min(c, 0.98h)); }
static half3 to_ycc(half3 c) { return half3(dot(c, half3(0.25h, 0.5h, 0.25h)), 0.5h * (c.r - c.b), 0.5h * c.g - 0.25h * (c.r + c.b)); }
static half3 from_ycc(half3 c) { half t = c.x - c.z; return half3(t + c.y, c.x + c.z, t - c.y); }
// About each pixel of the inner size: which colours there are, and how the nearest of what is there has moved since the last frame
kernel void rt_around_cs(RT_AT, constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], texture2d<half> now [[texture(0)]], texture2d<float> g_light [[texture(12)]],
                         texture2d<float> g_motion [[texture(14)]], texture2d<float> g_water [[texture(15)]], depth2d<float> g_depth [[texture(16)]],
                         texture2d<half, access::write> to_mean [[texture(2)]], texture2d<half, access::write> to_wide [[texture(3)]]) {
    int2 most = int2(r.size.xy) - 1, spot = int2(at);
    half3 mean = 0.0h, square = 0.0h;
    for (int i = 0; i < 9; i++) {
        half3 c = to_ycc(now.read(uint2(clamp(int2(at) + int2(i % 3 - 1, i / 3 - 1), 0, most))).rgb);
        mean += c; square += c * c;
    }
    mean /= 9.0h;
    // the nearest: itself and its four corners
    float near = max(g_depth.read(at), g_water.read(at).r);
    for (int i = 0; i < 4; i++) {
        int2 q = clamp(int2(at) + int2(i & 1, i >> 1) * 2 - 1, 0, most);
        float z = max(g_depth.read(uint2(q)), g_water.read(uint2(q)).r);
        if (z > near) { near = z; spot = q; }
    }
    float2 way = g_motion.read(uint2(spot)).xy;
    if (way.x > 50.0) {
        float2 ndc = (float2(at) + 0.5) / r.size.xy * float2(2.0, -2.0) + float2(-1.0, 1.0);
        float3 rest = rt_place(ndc, rt_far(near, air), air);
        uint code = uint(g_light.read(uint2(spot)).a * 255.0 + 0.5);
        if (code && !(g_water.read(uint2(spot)).r >= near)) rest += rt_swayed(rest + r.world.xyz, code, r);
        float4 c = air.was * float4(rest + air.moved.xyz, 1.0);
        way = c.w > 0.01 ? (c.xy / c.w - ndc) * float2(0.5, -0.5) : STILL;
    }
    to_mean.write(half4(mean, half(way.x)), at);
    to_wide.write(half4(sqrt(max(square / 9.0h - mean * mean, 0.0h)) * 1.25h + 0.002h, half(way.y)), at);
}
kernel void rt_up_cs(RT_AT, constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], texture2d<half> now [[texture(0)]], texture2d<half> old [[texture(1)]],
                     texture2d<half> g_mean [[texture(3)]], texture2d<half> g_wide [[texture(4)]], texture2d<float, access::write> out [[texture(2)]]) {
    float2 uv = (float2(at) + 0.5) / r.size.zw, p = (uv + r.shift.xy * float2(0.5, -0.5)) * r.size.xy - 0.5;
    int2 b = int2(floor(p)), most = int2(r.size.xy) - 1;
    half2 g = half2(p - float2(b));
    half narrow = r.size.z > r.size.x * 1.2 ? 7.0h : 2.2h;
    half2 a0 = exp(-narrow * g * g), a1 = exp(-narrow * (1.0h - g) * (1.0h - g));
    half4 much = half4(a0.x * a0.y, a1.x * a0.y, a0.x * a1.y, a1.x * a1.y);
    half3 sum = 0.0h;
    for (int i = 0; i < 4; i++) sum += now.read(uint2(clamp(b + int2(i & 1, i >> 1), 0, most))).rgb * much[i];
    sum = to_ycc(sum / (much.x + much.y + much.z + much.w));
    half best = max(max(much.x, much.y), max(much.z, much.w));
    uint2 spot = uint2(clamp(int2(floor(p + 0.5)), 0, most));
    half4 mean = g_mean.read(spot), wide = g_wide.read(spot);
    float2 from = uv + float2(mean.w, wide.w);
    // how fast it goes over the picture, in pixels a frame, and kept for the next one in the two bits beside the colour: in four steps
    float fast = length((from - uv) * r.size.zw), pace = fast < 0.75 ? 0.0 : fast < 2.0 ? 1.0 : fast < 5.0 ? 2.0 : 3.0;
    if (air.moved.w > 0.5 || any(from != saturate(from))) { out.write(float4(rt_pack(float3(from_ycc(sum)), at, r.step.w), pace / 3.0), at); return; }
    // What stands still has time: each look at another part of a pixel changes it only a little. A gap finer than a pixel is not seen in every
    // look, so what the pixels about it show is no reason to forget it at once, unless something faster has just been here and is gone
    half still = half(saturate(1.0 - fast * 0.2));
    float before = round(float(old.read(uint2(min(from * r.size.zw, r.size.zw - 1.0))).a) * 3.0);
    bool bare = before > pace + 1.5;        // it has just come out from behind something: what is left of that goes at once
    if (before > pace) still = 0.0h;
    pace = max(pace, before - 1.0);         // for a few frames, until nothing of it is left
    // light that a wormhole has bent (its alpha, wormhole.metal) goes other ways than the ground it comes from, as soon as the eye moves
    if (now.read(spot).a > 500.0h) still *= half(saturate(1.0 - length(air.moved.xyz) * 80.0));
    // the last picture there, sharp: 16 texels by five samples
    float2 size = r.size.zw, t = from * size, tc = floor(t - 0.5) + 0.5;
    half2 f = half2(t - tc), w0 = f * (-0.5h + f * (1.0h - 0.5h * f)), w1 = 1.0h + f * f * (-2.5h + 1.5h * f), w2 = f * (0.5h + f * (2.0h - 1.5h * f)), w3 = f * f * (-0.5h + 0.5h * f), w12 = w1 + w2;
    float2 t0 = (tc - 1.0) / size, t3 = (tc + 2.0) / size, t12 = (tc + float2(w2 / w12)) / size;
    half m0 = w12.x * w0.y, m1 = w0.x * w12.y, m2 = w12.x * w12.y, m3 = w3.x * w12.y, m4 = w12.x * w3.y;
    half3 was = old.sample(level_sampler, float2(t12.x, t0.y)).rgb * m0 + old.sample(level_sampler, float2(t0.x, t12.y)).rgb * m1 + old.sample(level_sampler, t12).rgb * m2
              + old.sample(level_sampler, float2(t3.x, t12.y)).rgb * m3 + old.sample(level_sampler, float2(t12.x, t3.y)).rgb * m4;
    was = to_ycc(rt_unpack(max(was / (m0 + m1 + m2 + m3 + m4), 0.0h)));
    half3 off = abs(was - mean.xyz) / (wide.xyz * mix(1.0h, 1.0h, still));
    half out_of = max3(off.x, off.y, off.z);
    if (out_of > 1.0h) was = mix(was, mean.xyz + (was - mean.xyz) / out_of, mix(1.0h, 0.12h, still));
    half part = bare ? 0.15h + 0.5h * best : 0.003h + mix(0.2h, 0.06h, still) * best;
    // in a wormhole's throat everything is bent, and by `was` nothing has moved: what the last picture has there is of another place
    part = mix(part, 0.55h + 0.45h * best, half(saturate(r.within * 200.0)));
    out.write(float4(rt_pack(float3(from_ycc(mix(was, sum, part))), at, r.step.w), pace / 3.0), at);
}

// ---- to the screen: glow and tone ----

// Rain and snow: lit by the overcast sky. Drops have hardly a colour of their own, and one sees through them
fragment float4 weather_rt_fs(WeatherOut in [[stage_in]], float4 behind [[color(0)]], RT_LIT, texture2d<float> rain [[texture(6)]], texture2d<float> snow [[texture(7)]]) {
    float4 t = (in.snow ? snow : rain).sample(weather_sampler, in.uv, level(0.0)) * in.color;
    if (t.a < 0.1) discard_fragment();
    float grey = dot(t.rgb, float3(0.3, 0.5, 0.2));
    float3 own = in.snow ? t.rgb : mix(float3(grey), t.rgb, 0.18) * 1.5;
    float3 c = own * (air.up.rgb * 0.75 + rt_dec(in.light) * 0.15);
    return float4(rt_enc(mix(rt_dec(behind.rgb), c, in.snow ? t.a : t.a * 0.55)), 1.0);
}

// Four pixels to one; what is brighter than white, and a little of everything
kernel void rt_bright_cs(texture2d<float> from [[texture(0)]], texture2d<float, access::write> to [[texture(1)]], uint2 at [[thread_position_in_grid]]) {
    float3 sum = 0.0;
    float all = 0.0;
    float2 much = float2(from.get_width(), from.get_height()) / float2(to.get_width(), to.get_height());
    for (uint i = 0; i < 4; i++) {
        float3 c = min(rt_dec(rt_unpack(from.sample(level_sampler, (float2(at) + 0.25 + 0.5 * float2(i & 1, i >> 1)) * much / float2(from.get_width(), from.get_height())).rgb)), 24.0);
        float w = 1.0 / (1.0 + rt_lum(c));              // a single bright point must not flicker
        sum += c * w; all += w;
    }
    to.write(float4(sum / all, 1.0), at);
}
// A level of the glow, smooth: the B-spline of third order by four samples between texels
static float3 glow_level(texture2d<float> glow, float2 uv, float lod) {
    float2 size = float2(glow.get_width(uint(lod)), glow.get_height(uint(lod))), p = uv * size - 0.5, f = fract(p);
    p -= f;
    float2 g = 1.0 - f, w0 = g * g * g / 6.0, w3 = f * f * f / 6.0, w1 = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f), w2 = 1.0 - w0 - w1 - w3;
    float2 a = w0 + w1, b = w2 + w3, pa = (p - 0.5 + w1 / a) / size, pb = (p + 1.5 + w3 / b) / size;
    return (glow.sample(level_sampler, pa, level(lod)).rgb * a.x + glow.sample(level_sampler, float2(pb.x, pa.y), level(lod)).rgb * b.x) * a.y
         + (glow.sample(level_sampler, float2(pa.x, pb.y), level(lod)).rgb * a.x + glow.sample(level_sampler, pb, level(lod)).rgb * b.x) * b.y;
}
kernel void rt_halo_cs(RT_AT, constant RtAir &air [[buffer(6)]], texture2d<float> glow [[texture(0)]], texture2d<float, access::write> to [[texture(2)]]) {
    float2 uv = (float2(at) + 0.5) / float2(to.get_width(), to.get_height());
    float3 g = 0.0;
    float most = float(glow.get_num_mip_levels() - 1);
    for (uint i = 0; i < 6; i++) g += glow_level(glow, uv, min(float(i), most)) * (i < 3 ? 0.2 : 0.1333);
    to.write(float4(air.moved.w > 0.5 ? 0.0 : g, 1.0), at);
}
// Up to 0.5 as it is; from there on towards white and never quite there
static float3 rt_tone(float3 c) {
    float3 over = max(c - 0.5, 0.0);
    return min(c, 0.5) + 0.5 * (1.0 - exp(-over * 2.0));
}
fragment float4 rt_final_fs(float4 at [[position]], texture2d<float> from [[texture(0)]], texture2d<float> halo [[texture(1)]]) {
    float2 uv = at.xy / float2(from.get_width(), from.get_height());
    float3 c = mix(rt_dec(rt_unpack(from.read(uint2(at.xy)).rgb)), glow_level(halo, uv, 0.0), 0.055);
    c = rt_tone(c);
    float l = rt_lum(c);
    c = max(mix(float3(l), c, 1.08), 0.0);              // the curve takes some colour
    return float4(rt_enc(c), 1.0);
}
// What is drawn after that, at the full size: names, hands, the outline of what glows. The same curve, so that hands fit to the rest
fragment float4 after_fs(EntityOut in [[stage_in]], constant Uniforms &u [[buffer(1)]], texture2d_array<float> atlas [[texture(0)]], texture2d_array<float> skins [[texture(1)]],
                         array<texture2d_array<float>, 3> tiles [[texture(2)]], texture2d<float> glyphs [[texture(5)]], texture2d_array<float> maps [[texture(9)]]) {
    float4 t = entity_texel(in, atlas, skins, tiles, glyphs, maps);         // from here on as entity_fs
    if (t.a < 0.1 && !(in.layer & EL_SOFT)) discard_fragment();
    t *= in.color;
    if (!(in.layer & EL_BARE)) {
        t.rgb = in.overlay & 16u ? mix(float3(1.0, 0.0, 0.0), t.rgb, 178.0 / 255.0) : mix(float3(1.0), t.rgb, overlay_white[in.overlay & 15u] / 255.0);
        t.rgb *= in.light;
        if (in.layer & (EL_GLINT | EL_GLINT_WORN)) t.rgb += glint(in, u, skins);
        t.rgb = apply_fog(t.rgb, in.fogd, u);
    }
    return float4(rt_enc(rt_tone(rt_dec(t.rgb))), t.a);
}
