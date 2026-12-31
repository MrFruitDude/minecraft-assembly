// All shaders of the game. Compiled at run time by gfx.s, which also fills these structs.
// World space is relative to the camera. Depth is reversed: 1 near, 0 far.
#include <metal_stdlib>
using namespace metal;

// The first 192 bytes are FP_VIEWPROJ..FP_FOGEND as they are; gfx.s appends the rest.
struct Uniforms {
    float4x4 viewproj;
    float4x4 invvp;
    float4 fog;
    float4 skytop;
    float4 sundir;
    float day, time, fogstart, fogend;
    float2 viewport;        // HUD size in pixels
    float unused[6];
    float2 fontsize;        // font texture size in pixels
    uint glint;             // FP_GLINT
    float pad;
    // From here on SK of sky.inc
    packed_float3 skycolor;
    float phase;            // the moon's layer of the sky pictures
    float4 fogk;            // k and o of the air's fog, then of the render distance
    float4 sunrise;
    float4 cloud;           // the clouds' colour before their shades
    float skyend, cloudend; // where the sky and the clouds are all fog
    float starlight;        // brightness of the stars
    float bodylight;        // what the rain leaves of sun and moon
    float4x4 sunvp, moonvp, starvp;
    float4 fan[17];         // the sunrise: apex and rim, .w its share
    uchar4 lightmap[256];   // sky light * 16 + block light
    float4 faces;           // shade of faces that look down, up; two spare
};

// MV, EV, LV and HV of contract.inc
struct TerrainVertex {
    packed_short3 pos;
    uchar face, ao, u, v;
    ushort layer;
    uchar sky, blk, tint, flags;
};
struct EntityVertex { packed_float3 pos; packed_float2 uv; uint layer; packed_uchar4 color; uint light; };
struct LineVertex { packed_float3 pos; packed_uchar4 color; };
struct HudVertex { packed_float2 pos; packed_float2 uv; packed_uchar4 color; uint layer; };

constant uint WAVE_WATER = 1, WAVE_PLANT = 2, EMISSIVE = 4, CUTOUT = 8, FINE_UV = 16, FLUID = 32;
constant uint HL_FONT = 0x10000, HL_SOLID = 0x20000, HL_GUI = 0x40000, HL_INVERT = 0x80000,
              HL_GLINT = 0x100000;
constant float TAU = 6.2831853;

constant float face_light[6] = { 0.5, 1.0, 0.8, 0.8, 0.6, 0.6 };
// Sharp texels up close, mipmaps far away. Cutout tiles stop at 4x4 texels, where their holes still show.
constexpr sampler tile_sampler(mag_filter::nearest, min_filter::linear, mip_filter::linear,
                               address::clamp_to_edge, max_anisotropy(4));
constexpr sampler cutout_sampler(mag_filter::nearest, min_filter::linear, mip_filter::linear,
                                 address::clamp_to_edge, lod_clamp(0.0, 2.0));
constexpr sampler pixel_sampler(filter::nearest, address::clamp_to_edge);

// ---- light and fog ----

// The light map, 0..1 each, between its entries as a texture would be
static float3 light_color(float sky, float blk, constant Uniforms &u) {
    float2 p = float2(blk, sky) * 15.0;
    uint2 a = uint2(p), b = min(a + 1u, 15u);
    float2 f = p - float2(a);
    float3 dark = mix(float3(u.lightmap[a.y * 16u + a.x].rgb), float3(u.lightmap[a.y * 16u + b.x].rgb), f.x);
    float3 lit = mix(float3(u.lightmap[b.y * 16u + a.x].rgb), float3(u.lightmap[b.y * 16u + b.x].rgb), f.x);
    return mix(dark, lit, f.y) / 255.0;
}

// The two distances fog goes by, for the vertex shader: straight, and as a cylinder
static float2 fog_dist(float3 world) { return float2(length(world), max(length(world.xz), abs(world.y))); }
static float3 apply_fog(float3 c, float2 dist, constant Uniforms &u) {
    float2 f = saturate(dist * u.fogk.xz + u.fogk.yw);
    return mix(c, u.fog.rgb, max(f.x, f.y));
}
static float3 apply_fog(float3 c, float3 world, constant Uniforms &u) { return apply_fog(c, fog_dist(world), u); }

// ---- sky ----

// All of it lies at depth 0, behind everything, and is made here from the vertex number; only the stars have a
// buffer. FP_FOG is there already: the frame is cleared to it.
static float4 far_away(float4x4 m, float3 p) {
    float4 c = m * float4(p, 0.0);
    c.z = 0.0;
    return c;
}

struct DiscOut { float4 clip [[position]]; float fog; float3 color [[flat]]; };

// Vertices 0..23: the sky 16 above the eye, 24..47: the dark 4 below it. Eight triangles of radius 512, only as far
// as the fog lets them be seen.
vertex DiscOut disc_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
    bool dark = id >= 24u;
    float y = dark ? -4.0 : 16.0;
    uint k = id % 3u, i = id % 24u / 3u + (k == 2u ? 1u : 0u);
    float rim = length(float2(512.0, y));
    float s = k == 0u ? 0.0 : saturate((u.skyend - abs(y)) / (rim - abs(y)));
    float a = float(i) * (TAU / 8.0);
    DiscOut o;
    o.clip = far_away(u.viewproj, float3(512.0 * s * cos(a), y, 512.0 * s * sin(a)));
    o.fog = (abs(y) + s * (rim - abs(y))) / u.skyend;
    o.color = dark ? float3(0.0) : float3(u.skycolor);
    return o;
}
fragment float4 disc_fs(DiscOut in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    return float4(mix(in.color, u.fog.rgb, saturate(in.fog)), 1.0);
}

struct GlowOut { float4 clip [[position]]; float4 color; };

// The sunrise's fan: 16 triangles
vertex GlowOut fan_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
    uint k = id % 3u;
    float4 v = u.fan[k == 0u ? 0u : 1u + ((id / 3u + k - 1u) & 15u)];
    return { far_away(u.viewproj, v.xyz), float4(u.sunrise.rgb, v.w * u.sunrise.a) };
}
fragment float4 glow_fs(GlowOut in [[stage_in]]) { return in.color; }

// The stars, added: brightness as colour and as alpha
vertex GlowOut star_vs(uint id [[vertex_id]], const device packed_float3 *at [[buffer(0)]],
                       constant Uniforms &u [[buffer(1)]]) {
    return { far_away(u.starvp, float3(at[id])), float4(u.starlight) };
}

struct BodyOut { float4 clip [[position]]; float2 uv; float4 color [[flat]]; uint layer [[flat]]; };
constant uint quad_corner[6] = { 0, 1, 2, 0, 2, 3 };
constexpr sampler sky_sampler(filter::nearest, address::repeat);

// Sun, moon, the End flash: 6 vertices each. Their pictures are added to the sky. The flash has the sun's turn, and
// its brightness in the colour as well as in the alpha.
vertex BodyOut body_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
    bool moon = id / 6u == 1u, flash = id >= 12u;
    uint c = quad_corner[id % 6u];
    float2 q = float2(c == 1u || c == 2u, c >= 2u);
    float2 p = (q * 2.0 - 1.0) * (flash ? 60.0 : moon ? 20.0 : 30.0);
    BodyOut o;
    o.clip = far_away(moon ? u.moonvp : u.sunvp, float3(p.x, 100.0, p.y));
    o.uv = moon ? 1.0 - q : q;
    o.color = float4(float3(flash ? u.bodylight : 1.0), u.bodylight);
    o.layer = flash ? 10u : moon ? uint(u.phase) : 0u;
    return o;
}
// The End's sky: six faces of 16 by 16 pictures, 6 vertices each
vertex BodyOut endsky_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
    uint c = quad_corner[id % 6u];
    float2 q = float2(c >= 2u, c == 1u || c == 2u);
    float3 p = float3(q.x * 200.0 - 100.0, -100.0, q.y * 200.0 - 100.0);
    switch (id / 6u) {
    case 0: break;
    case 1: p = float3(p.x, -p.z, p.y); break;      // turned about x by 90, -90, 180 degrees
    case 2: p = float3(p.x, p.z, -p.y); break;
    case 3: p = float3(p.x, -p.y, -p.z); break;
    case 4: p = float3(-p.y, p.x, p.z); break;      // about z by 90, -90
    default: p = float3(p.y, -p.x, p.z);
    }
    return { far_away(u.viewproj, p), q * 16.0, float4(float3(40.0 / 255.0), 1.0), 9u };
}
fragment float4 body_fs(BodyOut in [[stage_in]], texture2d_array<float> pictures [[texture(7)]]) {
    return pictures.sample(sky_sampler, in.uv, in.layer, level(0.0)) * in.color;
}

// ---- terrain ----

struct TerrainOut {
    float4 clip [[position]];
    float2 uv;
    float3 light;
    float2 fogd;
    ushort layer [[flat]];
    ushort flags [[flat]];
};

vertex TerrainOut terrain_vs(uint id [[vertex_id]],
                             const device TerrainVertex *verts [[buffer(0)]],
                             constant Uniforms &u [[buffer(1)]],
                             constant float4 &origin [[buffer(2)]]) {
    const device TerrainVertex &v = verts[id];
    float3 p = float3(short3(v.pos)) / 256.0;
    uint flags = v.flags;
    // Waves repeat every 16 blocks, so neighbouring sections agree on their shared edges
    // without knowing where they are.
    if (flags & WAVE_WATER) {
        float a = sin(u.time * 1.7 + TAU / 16.0 * (2.0 * p.x + p.z));
        float b = sin(u.time * 1.1 + TAU / 16.0 * (3.0 * p.z - p.x));
        p.y += 0.02 * (a + b) - 0.04;
    }
    if (flags & WAVE_PLANT) {
        float phase = TAU / 16.0 * (2.0 * p.x + 3.0 * p.z + 2.0 * p.y);
        p.x += 0.04 * sin(u.time * 1.9 + phase);
        p.z += 0.03 * sin(u.time * 1.4 + phase + 1.3);
    }
    TerrainOut o;
    float3 world = p + origin.xyz;
    o.fogd = fog_dist(world);
    o.clip = u.viewproj * float4(world, 1.0);
    o.uv = float2(v.u, v.v) / (flags & FINE_UV ? 128.0 : 16.0);
    uint face = min(uint(v.face), 5u);
    float shade = (face < 2u ? u.faces[face] : face_light[face]) * (0.2 + 0.2 * float(min(uint(v.ao), 4u)));
    float blk = float(v.blk) / 255.0;
    if (flags & EMISSIVE) blk = 1.0;                    // lava
    if (flags & FLUID) {                                // mesher/fluid.rs fluid_shade: sides take the top's shade as well, in bytes
        if (face >= 2u) shade *= u.faces.y;
        shade = floor(shade * 255.0 + 0.5) / 255.0;
    }
    float3 light = light_color(float(v.sky) / 255.0, blk, u) * shade;
    // One tint per quad, in the tint bytes of its first three vertices
    const device TerrainVertex *q = verts + (id & ~3u);
    o.light = light * float3(q[0].tint, q[1].tint, q[2].tint) / 255.0;
    o.layer = v.layer;
    o.flags = flags;
    return o;
}

// MV_LAYER: bits 14 and 15 choose one of model.s's tile arrays. Without models all three are the old atlas.
typedef array<texture2d_array<float>, 3> Tiles;
static float4 tile_sample(Tiles tiles, sampler s, float2 uv, ushort id) {
    uint layer = id & 0x3fffu;
    switch (id >> 14) {
    case 0: return tiles[0].sample(s, uv, layer);
    case 1: return tiles[1].sample(s, uv, layer);
    default: return tiles[2].sample(s, uv, layer);
    }
}
// The same for cutout tiles: each array has a sampler of its own (Lcuts in gfx.s), for larger tiles of resource packs have
// more levels
typedef array<sampler, 3> Cuts;
static float4 cutout_sample(Tiles tiles, Cuts cuts, float2 uv, ushort id) {
    uint layer = id & 0x3fffu;
    switch (id >> 14) {
    case 0: return tiles[0].sample(cuts[0], uv, layer);
    case 1: return tiles[1].sample(cuts[1], uv, layer);
    default: return tiles[2].sample(cuts[2], uv, layer);
    }
}

fragment float4 terrain_fs(TerrainOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                           Tiles tiles [[texture(2)]], Cuts cuts [[sampler(0)]]) {
    float4 t;
    if (in.flags & CUTOUT) {
        t = cutout_sample(tiles, cuts, in.uv, in.layer);
        if (t.a < 0.5) discard_fragment();
    } else {
        t = tile_sample(tiles, tile_sampler, in.uv, in.layer);
    }
    return float4(apply_fog(t.rgb * in.light, in.fogd, u), 1.0);
}

fragment float4 translucent_fs(TerrainOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                               Tiles tiles [[texture(2)]]) {
    float4 t = tile_sample(tiles, tile_sampler, in.uv, in.layer);
    return float4(apply_fog(t.rgb * in.light, in.fogd, u), t.a);
}

// The depth of what one can see through, for what comes behind it.
fragment void veil_fs(TerrainOut in [[stage_in]], Tiles tiles [[texture(2)]]) {
    if (tile_sample(tiles, tile_sampler, in.uv, in.layer).a < 0.01) discard_fragment();
}

// ---- lightning ----

// One colour, fading with the fog in colour and in strength, added to what is there
struct BoltOut { float4 clip [[position]]; float2 fogd; };
vertex BoltOut bolt_vs(uint id [[vertex_id]], const device packed_float3 *verts [[buffer(0)]], constant Uniforms &u [[buffer(1)]]) {
    BoltOut o;
    float3 p = verts[id];
    o.fogd = fog_dist(p);
    o.clip = u.viewproj * float4(p, 1.0);
    o.clip.z *= 1.0004;     // as entities
    return o;
}
fragment float4 bolt_fs(BoltOut in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    float2 f = saturate(in.fogd * u.fogk.xz + u.fogk.yw);
    return float4(114.0, 114.0, 127.0, 76.0) / 255.0 * (1.0 - max(f.x, f.y));
}

// ---- beams and portals ----

// Beam of beams.inc: eight walls, the turning core's four and the glow's (Horizon's block_entity_render.rs beam_at, renderPart)
struct Beam { packed_float3 at; float vscale; float low, high; uint color; float time; float core, glow; };
struct BeamOut { float4 clip [[position]]; float2 uv; float2 fogd; float4 color [[flat]]; uint gate [[flat]]; };
vertex BeamOut beam_vs(uint id [[vertex_id]], uint n [[instance_id]], const device Beam *beams [[buffer(0)]],
                       constant Uniforms &u [[buffer(1)]]) {
    const int2 core[4] = { {0, 1}, {1, 0}, {-1, 0}, {0, -1} };          // wn, en, ws, es: x, z
    const int2 glow[4] = { {-1, -1}, {1, -1}, {-1, 1}, {1, 1} };
    const uint from[4] = { 0, 3, 1, 2 }, to[4] = { 1, 2, 3, 0 };
    Beam b = beams[n];
    uint wall = (id >> 2) & 3, corner = id & 3;
    bool outer = id >= 16, end = corner >= 2, top = corner == 0 || corner == 3;
    uint k = end ? to[wall] : from[wall];
    float2 at = float2(outer ? glow[k] : core[k]) * (outer ? b.glow : b.core);
    if (!outer) {
        float a = (b.time * 2.25 - 45.0) * (M_PI_F / 180.0), c = cos(a), s = sin(a);
        at = float2(at.x * c + at.y * s, at.y * c - at.x * s);
    }
    float3 p = float3(b.at) + float3(0.5 + at.x, top ? b.high : b.low, 0.5 + at.y);
    float v = fract(-b.time * 0.2 - floor(-b.time * 0.1)) - 1.0;
    if (top) v += (b.high - b.low) * b.vscale * (outer ? 1.0 : 0.5 / b.core);
    BeamOut o;
    o.uv = float2(end ? 0.0 : 1.0, v);
    o.color = float4(float3(b.color >> 16 & 255, b.color >> 8 & 255, b.color & 255), outer ? 32.0 : 255.0) / 255.0;
    o.gate = b.color >> 24;
    o.fogd = fog_dist(p);
    o.clip = u.viewproj * float4(p, 1.0);
    o.clip.z *= 1.0004;     // as entities
    return o;
}
fragment float4 beam_fs(BeamOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                        texture2d<float> beacon [[texture(8)]], texture2d<float> gate [[texture(9)]]) {
    float4 t = in.gate ? gate.sample(sky_sampler, in.uv, level(0)) : beacon.sample(sky_sampler, in.uv, level(0));
    if (t.a < 0.1) discard_fragment();
    t *= in.color;
    return float4(apply_fog(t.rgb, in.fogd, u), t.a);
}

// Portal of beams.inc: a box whose faces show the End's sky and layers of stars that lie still on the screen (Horizon's
// entity.wgsl, overlays 9 and 10; PORTAL_FACES of block_entity_render.rs, a bit each for x, y, z)
struct Portal { packed_float3 at; float time; float low, high; uint faces, layers; };
struct PortalOut { float4 clip [[position]]; float3 proj; float2 fogd; float time [[flat]]; uint layers [[flat]]; };
vertex PortalOut portal_vs(uint id [[vertex_id]], uint n [[instance_id]], const device Portal *portals [[buffer(0)]],
                           constant Uniforms &u [[buffer(1)]]) {
    const uchar corners[24] = { 4, 0, 1, 5,  2, 6, 7, 3,  3, 1, 0, 2,  6, 4, 5, 7,  2, 0, 4, 6,  7, 5, 1, 3 };
    Portal b = portals[n];
    PortalOut o;
    uint c = corners[id];
    float3 p = float3(b.at) + float3(c & 1, c & 2 ? b.high : b.low, c >> 2);
    o.clip = u.viewproj * float4(p, 1.0);
    o.proj = float3(o.clip.xy * 0.5 + o.clip.w * 0.5, o.clip.w);
    o.clip.z *= 1.0004;     // as entities
    o.fogd = fog_dist(p);
    o.time = b.time;
    o.layers = b.layers;
    if (!(b.faces >> (id >> 2) & 1)) o.clip = float4(0.0, 0.0, 0.0, 1.0);
    return o;
}
// rendertype_end_portal.fsh
constant float3 portal_colors[16] = {
    { 0.022087, 0.098399, 0.110818 }, { 0.011892, 0.095924, 0.089485 }, { 0.027636, 0.101689, 0.100326 },
    { 0.046564, 0.109883, 0.114838 }, { 0.064901, 0.117696, 0.097189 }, { 0.063761, 0.086895, 0.123646 },
    { 0.084817, 0.111994, 0.166380 }, { 0.097489, 0.154120, 0.091064 }, { 0.106152, 0.131144, 0.195191 },
    { 0.097721, 0.110188, 0.187229 }, { 0.133516, 0.138278, 0.148582 }, { 0.070006, 0.243332, 0.235792 },
    { 0.196766, 0.142899, 0.214696 }, { 0.047281, 0.315338, 0.321970 }, { 0.204675, 0.390010, 0.302066 },
    { 0.080955, 0.314821, 0.661491 } };
fragment float4 portal_fs(PortalOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                          texture2d<float> sky [[texture(8)]], texture2d<float> stars [[texture(9)]]) {
    float2 p = in.proj.xy / in.proj.z;
    float3 c = sky.sample(sky_sampler, p, level(0)).rgb * portal_colors[0];
    for (uint i = 0; i < in.layers; i++) {
        float n = float(i + 1), a = (n * n * 4321.0 + n * 9.0) * 2.0 * (M_PI_F / 180.0);
        float co = precise::cos(a), si = precise::sin(a), k = (4.5 - n / 4.0) * 2.0;
        float2 v = k * float2(co * p.x - si * p.y, si * p.x + co * p.y);
        v += float2(17.0 / n, (2.0 + n / 1.5) * (in.time * 1.5));
        c += stars.sample(sky_sampler, 0.5 * v + 0.25, level(0)).rgb * portal_colors[i];
    }
    return float4(apply_fog(c, in.fogd, u), 1.0);
}

// ---- entities ----

struct EntityOut {
    float4 clip [[position]];
    float2 uv;
    float4 color;
    float2 fogd;
    float3 light;
    uint layer [[flat]];
    uint overlay [[flat]];
};
// EV_LAYER: a page of the entity skins, or a tile id of model.s (array << 14 | layer). Else as before
// EL_SOFT: no alpha test. EL_BARE: neither light nor fog
constant uint EL_SOFT = 0x08000000, EL_BARE = 0x04000000;
constant uint EL_SKIN = 0x40000000, EL_TILE = 0x20000000, EL_GUI = 0x10000000;   // EL_GUI: the GUI atlas
// OverlayTexture: what stays of the texture's colour in the white columns; the hurt red leaves 178 of 255
constant float overlay_white[16] = { 255, 242, 229, 216, 203, 191, 178, 165, 152, 140, 127, 114, 101, 89, 76, 63 };

// An enchanted item, enchanted armour. Its two pictures, 128 by 128, are at 0, 0 and 128, 0 of the first page.
// Of a skin EV_LIGHT says from bit 16 on where it lies: cell of 64 texels (5 + 5 bits), log2 of its size - 4 (3 + 3)
constant uint EL_GLINT = 0x01000000, EL_GLINT_WORN = 0x02000000;
// Only with EL_SKIN: a dying dragon, gone where its alpha is below that of a second picture. EV_LIGHT from bit 16 on: how
// many cells of 64 texels that lies to the right and below, each and 32 (6 + 6 bits), then its page
constant uint EL_DISSOLVE = 0x00000100;

static float3 glint(EntityOut in, constant Uniforms &u, texture2d_array<float> skins) {
    bool worn = in.layer & EL_GLINT_WORN;
    float2 m = in.uv;                                       // 0..1 over the picture
    if (in.layer & EL_SKIN) {
        uint k = in.overlay >> 8;
        m = (m * 32.0 - float2(k & 31u, (k >> 5) & 31u)) * 64.0 / float2(16u << ((k >> 10) & 7u), 16u << ((k >> 13) & 7u));
    }
    m *= worn ? 0.16 : 0.5;
    float ticks = float(u.glint & 0xffffffu);
    float2 t = float2(m.x * 0.98480775 - m.y * 0.17364818, m.x * 0.17364818 + m.y * 0.98480775)
             + float2(-fmod(ticks, 110000.0) / 110000.0, fmod(ticks, 30000.0) / 30000.0);
    t = t * 128.0 - 0.5;
    uint2 a = uint2(int2(floor(t)) & 127), b = (a + 1u) & 127u;
    float2 f = fract(t);
    if (worn) { a.x += 128u; b.x += 128u; }
    float3 g = mix(mix(skins.read(a, 0u).rgb, skins.read(uint2(b.x, a.y), 0u).rgb, f.x),
                   mix(skins.read(uint2(a.x, b.y), 0u).rgb, skins.read(b, 0u).rgb, f.x), f.y) * (float(u.glint >> 24) / 255.0);
    return g * g;
}

vertex EntityOut entity_vs(uint id [[vertex_id]], const device EntityVertex *verts [[buffer(0)]],
                           constant Uniforms &u [[buffer(1)]]) {
    const device EntityVertex &v = verts[id];
    EntityOut o;
    o.fogd = fog_dist(v.pos);
    o.clip = u.viewproj * float4(float3(v.pos), 1.0);
    o.clip.z *= 1.0004;     // a hair closer, so overlays on block faces win
    o.uv = v.layer & (EL_SKIN | EL_TILE | EL_GUI) ? float2(v.uv) : float2(v.uv) / 16.0;
    o.light = light_color(float((v.light >> 4) & 15u) / 15.0, float(v.light & 15u) / 15.0, u);
    o.color = float4(uchar4(v.color)) / 255.0;
    o.overlay = v.light >> 8;
    o.layer = v.layer;
    return o;
}

static float4 entity_texel(EntityOut in, texture2d_array<float> atlas, texture2d_array<float> skins,
                           array<texture2d_array<float>, 3> tiles, texture2d<float> glyphs,
                           texture2d_array<float> maps) {
    float4 t = 1.0;
    if (in.layer & EL_GUI) t = glyphs.sample(pixel_sampler, in.uv, level(0.0));
    else if (in.layer & EL_SKIN) {
        uint page = in.layer & 0xffu;                       // page 2: filled maps
        t = page == 2u ? maps.sample(pixel_sampler, in.uv, 0u, level(0.0)) : skins.sample(pixel_sampler, in.uv, page, level(0.0));
    }
    else if (in.layer & EL_TILE) t = tiles[min((in.layer >> 14) & 3u, 2u)].sample(pixel_sampler, in.uv, in.layer & 0x3fffu, level(0.0));
    else if (!(in.layer & HL_SOLID)) t = atlas.sample(cutout_sampler, in.uv, in.layer & 0xffffu);
    return t;
}

fragment float4 entity_fs(EntityOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                          texture2d_array<float> atlas [[texture(0)]],
                          texture2d_array<float> skins [[texture(1)]],
                          array<texture2d_array<float>, 3> tiles [[texture(2)]],
                          texture2d<float> glyphs [[texture(5)]],
                          texture2d_array<float> maps [[texture(9)]]) {
    float4 t = entity_texel(in, atlas, skins, tiles, glyphs, maps);
    if (t.a < 0.1 && !(in.layer & EL_SOFT)) discard_fragment();
    if ((in.layer & (EL_SKIN | EL_DISSOLVE)) == (EL_SKIN | EL_DISSOLVE)) {
        uint k = in.overlay >> 8;
        float2 at = in.uv + (float2(k & 63u, (k >> 6) & 63u) - 32.0) / 32.0;
        if (in.color.a < skins.sample(pixel_sampler, at, k >> 12, level(0.0)).a) discard_fragment();
        in.color.a = 1.0;
    }
    t *= in.color;
    if (in.layer & EL_BARE) return t;
    if (in.overlay & 16u) t.rgb = mix(float3(1.0, 0.0, 0.0), t.rgb, 178.0 / 255.0);
    else t.rgb = mix(float3(1.0), t.rgb, overlay_white[in.overlay & 15u] / 255.0);
    t.rgb *= in.light;
    if (in.layer & (EL_GLINT | EL_GLINT_WORN)) t.rgb += glint(in, u, skins);
    return float4(apply_fog(t.rgb, in.fogd, u), t.a);
}

// The opening of a boat's hull: depth alone, the pipeline writes no colour (Horizon's entity.wgsl fs_water_mask)
fragment void mask_fs() {}

// The shell of a charged creeper and of a weak wither: its picture, moved along and repeated within itself, half as
// bright, without light, added to what is there (Horizon's entity.wgsl fs_energy_swirl). EV_COLOR: how far it has moved,
// two times 16 bits of a whole picture. EV_LIGHT from bit 16 on: where the picture lies, as in glint()
fragment float4 swirl_fs(EntityOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                         texture2d_array<float> skins [[texture(1)]]) {
    uint k = in.overlay >> 8;
    float2 at = float2(k & 31u, (k >> 5) & 31u) * 64.0, size = float2(16u << ((k >> 10) & 7u), 16u << ((k >> 13) & 7u));
    float4 b = round(in.color * 255.0);
    float2 uv = (in.uv * 2048.0 - at) / size + float2(b.x + b.y * 256.0, b.z + b.w * 256.0) / 65536.0;
    float4 t = skins.read(uint2(at + min(floor(fract(uv) * size), size - 1.0)), in.layer & 0xffu);
    if (t.a < 0.1) discard_fragment();
    return float4(apply_fog(t.rgb * (128.0 / 255.0), in.fogd, u), 1.0);
}

// The rays of a dying dragon: colour alone, added, gone in the fog (Horizon's entity.wgsl, overlay 6)
fragment float4 rays_fs(EntityOut in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    float2 f = saturate(in.fogd * u.fogk.xz + u.fogk.yw);
    return in.color * (1.0 - max(f.x, f.y));
}

// ---- the outline of what glows ----
// Horizon's entity.wgsl fs_outline and gfx/entity_outline.wgsl: silhouettes without depth, their edge, a blur along
// x and one along y, then onto the frame

fragment float4 outline_fs(EntityOut in [[stage_in]],
                           texture2d_array<float> atlas [[texture(0)]],
                           texture2d_array<float> skins [[texture(1)]],
                           array<texture2d_array<float>, 3> tiles [[texture(2)]],
                           texture2d<float> glyphs [[texture(5)]],
                           texture2d_array<float> maps [[texture(9)]]) {
    if (entity_texel(in, atlas, skins, tiles, glyphs, maps).a == 0.0) discard_fragment();
    return float4(in.color.rgb, 1.0);
}

struct PostOut { float4 clip [[position]]; float2 uv; };
constexpr sampler smooth_sampler(filter::linear, address::clamp_to_edge);

vertex PostOut post_vs(uint id [[vertex_id]]) {
    float2 p = float2(float((id << 1) & 2u), float(id & 2u));
    return { float4(p * 2.0 - 1.0, 0.0, 1.0), float2(p.x, 1.0 - p.y) };
}

fragment float4 sobel_fs(PostOut in [[stage_in]], texture2d<float> from [[texture(6)]]) {
    float2 texel = 1.0 / float2(from.get_width(), from.get_height());
    float4 center = from.sample(pixel_sampler, in.uv);
    float4 left = from.sample(pixel_sampler, in.uv - float2(texel.x, 0.0));
    float4 right = from.sample(pixel_sampler, in.uv + float2(texel.x, 0.0));
    float4 up = from.sample(pixel_sampler, in.uv - float2(0.0, texel.y));
    float4 down = from.sample(pixel_sampler, in.uv + float2(0.0, texel.y));
    float total = saturate(abs(center.a - left.a) + abs(center.a - right.a) + abs(center.a - up.a) + abs(center.a - down.a));
    float3 color = center.rgb * center.a + left.rgb * left.a + right.rgb * right.a + up.rgb * up.a + down.rgb * down.a;
    return float4(color * 0.2, total);
}

// Radius 2: taps at -1.5 and 0.5 and half of one at 2. The colour is their average, the alpha their sum
static float4 outline_blur(texture2d<float> from, float2 uv, float2 along) {
    float4 sum = from.sample(smooth_sampler, uv - along * 1.5) + from.sample(smooth_sampler, uv + along * 0.5)
               + from.sample(smooth_sampler, uv + along * 2.0) / 2.0;
    return float4(sum.rgb / 2.5, sum.a);
}
fragment float4 blurx_fs(PostOut in [[stage_in]], texture2d<float> from [[texture(6)]]) {
    return outline_blur(from, in.uv, float2(1.0 / float(from.get_width()), 0.0));
}
fragment float4 blury_fs(PostOut in [[stage_in]], texture2d<float> from [[texture(6)]]) {
    return outline_blur(from, in.uv, float2(0.0, -1.0 / float(from.get_height())));
}
fragment float4 blit_fs(PostOut in [[stage_in]], texture2d<float> from [[texture(6)]]) {
    return from.sample(pixel_sampler, in.uv);
}

// ---- particles ----

// PQ of particle.s: a quad with the corners center + d0, center + d1, center - d0, center - d1
struct ParticleQuad {
    packed_float3 center; uint tex;             // a tile id, or PT_ATLAS; PT_GLASS: drawn after the water
    packed_float3 d0; packed_uchar4 color;
    packed_float3 d1; uint light;               // sky | block << 8, 0..240
    packed_float4 uv;
};
constant uint PT_ATLAS = 0x80000000, PT_GLASS = 0x40000000;
struct ParticleOut {
    float4 clip [[position]];
    float2 uv;
    float3 world;
    float4 color [[flat]];
    float3 light [[flat]];
    uint tex [[flat]];
};

vertex ParticleOut particle_vs(uint id [[vertex_id]], const device ParticleQuad *quads [[buffer(0)]],
                               constant Uniforms &u [[buffer(1)]]) {
    const device ParticleQuad &q = quads[id >> 2];
    uint k = id & 3u;
    float3 d = (k & 1u) ? float3(q.d1) : float3(q.d0);
    ParticleOut o;
    o.world = float3(q.center) + (k & 2u ? -d : d);
    o.clip = u.viewproj * float4(o.world, 1.0);
    float4 r = q.uv;
    o.uv = float2(k < 2u ? r.z : r.x, k == 0u || k == 3u ? r.w : r.y);
    o.color = float4(uchar4(q.color)) / 255.0;
    o.light = light_color(float(q.light & 255u) / 240.0, min(float(q.light >> 8), 240.0) / 240.0, u);
    o.tex = q.tex;
    return o;
}

fragment float4 particle_fs(ParticleOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                            Tiles tiles [[texture(2)]], texture2d<float> parts [[texture(6)]]) {
    float4 t;
    if (in.tex & PT_ATLAS) {
        t = parts.sample(pixel_sampler, in.uv, level(0.0));
    } else {
        uint n = in.tex >> 14 & 3u;
        t = tiles[min(n, 2u)].sample(pixel_sampler, in.uv, in.tex & 0x3fffu, level(0.0));
    }
    float cut = t.a;
    t *= in.color;
    if ((in.tex & PT_GLASS ? t.a : cut) < 0.1) discard_fragment();
    return float4(apply_fog(t.rgb * in.light, in.world, u), t.a);
}

// ---- rain and snow ----

// WQ of weather.s: the lower v belongs to the upper edge
struct WeatherQuad { packed_float4 xz; packed_float2 y; packed_float2 uv; float v1; packed_uchar4 color; uint light; uint snow; };
struct WeatherOut {
    float4 clip [[position]];
    float2 uv;
    float2 fogd;
    float4 color [[flat]];
    float3 light [[flat]];
    uint snow [[flat]];
};
constexpr sampler weather_sampler(filter::nearest, address::repeat);

vertex WeatherOut weather_vs(uint id [[vertex_id]], const device WeatherQuad *quads [[buffer(0)]],
                             constant Uniforms &u [[buffer(1)]]) {
    const device WeatherQuad &q = quads[id >> 2];
    uint k = id & 3u;
    bool right = k == 1u || k == 2u, low = k >= 2u;
    float4 xz = q.xz;
    float3 world = float3(right ? xz.z : xz.x, low ? q.y.x : q.y.y, right ? xz.w : xz.y);
    WeatherOut o;
    o.clip = u.viewproj * float4(world, 1.0);
    o.uv = float2(q.uv.x + (right ? 1.0 : 0.0), low ? q.v1 : q.uv.y);
    o.fogd = fog_dist(world);
    o.color = float4(uchar4(q.color)) / 255.0;
    o.light = light_color(float(q.light & 255u) / 240.0, float(q.light >> 8) / 240.0, u);
    o.snow = q.snow;
    return o;
}

fragment float4 weather_fs(WeatherOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                           texture2d<float> rain [[texture(6)]], texture2d<float> snow [[texture(7)]]) {
    float4 t = in.snow ? snow.sample(weather_sampler, in.uv, level(0.0)) : rain.sample(weather_sampler, in.uv, level(0.0));
    t *= in.color;
    if (t.a < 0.1) discard_fragment();
    return float4(apply_fog(t.rgb * in.light, in.fogd, u), t.a);
}

// ---- the world border ----

// _gfx_border of gfx.s: rendertype_world_border, without fog
struct BorderWalls { uint quads; float scroll; float2 unused; float4 color; float v[80]; };
struct BorderOut { float4 clip [[position]]; float2 uv; float4 color [[flat]]; };
constexpr sampler border_sampler(address::repeat, mag_filter::nearest, min_filter::linear);
vertex BorderOut border_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]],
                           constant BorderWalls &walls [[buffer(2)]]) {
    constant float *v = walls.v + id * 5u;
    return { u.viewproj * float4(v[0], v[1], v[2], 1.0), float2(v[3], v[4]) + walls.scroll, walls.color };
}
fragment float4 border_fs(BorderOut in [[stage_in]], texture2d<float> wall [[texture(8)]]) {
    float4 t = wall.sample(border_sampler, in.uv, level(0.0));
    if (t.a == 0.0) discard_fragment();
    return t * in.color;
}

// ---- block outline ----

struct LineOut { float4 clip [[position]]; float4 color; };

// Each line becomes a quad of constant width on screen: 6 vertices per pair of LV.
vertex LineOut line_vs(uint id [[vertex_id]], const device LineVertex *verts [[buffer(0)]],
                       constant Uniforms &u [[buffer(1)]]) {
    const device LineVertex &va = verts[id / 6 * 2];
    const device LineVertex &vb = verts[id / 6 * 2 + 1];
    float4 a = u.viewproj * float4(float3(va.pos), 1.0);
    float4 b = u.viewproj * float4(float3(vb.pos), 1.0);
    // Cut off what is behind the camera before dividing by w.
    const float w = 0.01;
    if (a.w < w && b.w < w) return { float4(0, 0, -1, 1), 0.0 };
    if (a.w < w) a = mix(b, a, (b.w - w) / (b.w - a.w));
    else if (b.w < w) b = mix(a, b, (a.w - w) / (a.w - b.w));
    float2 along = (b.xy / b.w - a.xy / a.w) * u.viewport;
    float len = length(along);
    along = len > 1e-4 ? along / len : float2(1, 0);
    float width = max(2.0, u.viewport.y / 480.0);
    const uint corner = (0x312210u >> (id % 6 * 4)) & 3u;
    float2 px = float2(-along.y, along.x) * ((corner & 1) ? 1.0 : -1.0) + along * ((corner & 2) ? 1.0 : -1.0);
    float4 p = (corner & 2) ? b : a;
    p.xy += px * width / u.viewport * p.w;
    p.z *= 1.0008;
    return { p, float4(uchar4((corner & 2) ? vb.color : va.color)) / 255.0 };
}

fragment float4 line_fs(LineOut in [[stage_in]]) { return in.color; }

// ---- clouds ----

// CD of sky.inc: where cell 0, 0 is from the eye; top, bottom, north and south, west and east
struct Clouds { float4 at; float4 colors[4]; };
struct CloudOut { float4 clip [[position]]; float4 color [[flat]]; float dist; };

// The faces: 3 bits a corner, set where it is the far one in x, y, z; from bit 12 on its colour.
// Top, bottom, north, south, west, east; the insides of bottom, top and the four sides; flat from below and above.
constant ushort cloud_faces[14] = { 0x07f2, 0x1129, 0x22d0, 0x29bd, 0x30b4, 0x3bd9,
                                    0x1360, 0x05bb, 0x2099, 0x2bf4, 0x3990, 0x32fd, 0x0129, 0x0360 };

vertex CloudOut cloud_vs(uint id [[vertex_id]], const device uint *quads [[buffer(0)]],
                         constant Uniforms &u [[buffer(1)]], constant Clouds &c [[buffer(2)]]) {
    uint q = quads[id >> 2];
    uint bits = cloud_faces[q & 15u];
    uint far = bits >> ((id & 3u) * 3u);
    float3 at = float3(float(int(q) >> 18), 0.0, float(int(q << 14) >> 18)) * 12.0
              + float3(uint3(far, far >> 1, far >> 2) & 1u) * float3(12.0, 4.0, 12.0) + c.at.xyz;
    CloudOut o;
    o.clip = u.viewproj * float4(at, 1.0);
    o.color = c.colors[bits >> 12];
    o.dist = length(at);
    return o;
}

fragment float4 cloud_fs(CloudOut in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    return float4(in.color.rgb, in.color.a * (1.0 - saturate(in.dist / u.cloudend)));
}

// ---- behind the menus ----

// The title's cube of six pictures, seen from its middle. CubeMap.render, gfx/panorama.wgsl
struct PanoOut { float4 clip [[position]]; float3 dir [[center_no_perspective]]; };
constexpr sampler linear_sampler(filter::linear, address::clamp_to_edge);

vertex PanoOut pano_vs(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]], constant float4 &turn [[buffer(2)]]) {
    float2 p = float2((id << 1) & 2, id & 2) * 2.0 - 1.0;
    float t = 0.9163312;                                   // tan of half of 85 degrees
    float3 v = float3(p.x * t * u.viewport.x / u.viewport.y, -p.y * t, 1.0);
    float s, c;
    s = sincos(turn.y, c);
    v = float3(v.x, c * v.y + s * v.z, c * v.z - s * v.y);
    s = sincos(turn.x, c);
    PanoOut o;
    o.clip = float4(p, 0.0, 1.0);
    o.dir = float3(c * v.x - s * v.z, v.y, s * v.x + c * v.z);
    return o;
}

fragment float4 pano_fs(PanoOut in [[stage_in]], texturecube<float> cube [[texture(8)]]) {
    return float4(cube.sample(linear_sampler, in.dir, level(0.0)).rgb, 1.0);
}

// One direction of the box blur behind menus: post/box_blur.fsh, menu_blur.wgsl. blur: step, radius
struct BlurOut { float4 clip [[position]]; float2 uv [[center_no_perspective]]; };

vertex BlurOut blur_vs(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2.0 - 1.0, 0.0, 1.0), float2(p.x, 1.0 - p.y) };
}

fragment float4 blur_fs(BlurOut in [[stage_in]], texture2d<float> src [[texture(8)]], constant float4 &blur [[buffer(2)]]) {
    float4 sum = 0.0;
    for (float a = -blur.z + 0.5; a <= blur.z; a += 2.0)   // two pixels a sample
        sum += src.sample(linear_sampler, in.uv + blur.xy * a, level(0.0));
    sum += src.sample(linear_sampler, in.uv + blur.xy * blur.z, level(0.0)) / 2.0;
    return sum / (blur.z + 0.5);
}

// ---- HUD ----

struct HudOut {
    float4 clip [[position]];
    float2 uv [[center_no_perspective]];
    float4 color [[center_no_perspective]];
    uint layer [[flat]];
};

vertex HudOut hud_vs(uint id [[vertex_id]], const device HudVertex *verts [[buffer(0)]],
                     constant Uniforms &u [[buffer(1)]]) {
    const device HudVertex &v = verts[id];
    HudOut o;
    float2 p = float2(v.pos) / u.viewport * 2.0 - 1.0;
    o.clip = float4(p.x, -p.y, 0.0, 1.0);
    o.uv = v.uv;
    if (v.layer & HL_FONT) o.uv /= u.fontsize;
    else if (!(v.layer & HL_GUI)) o.uv /= 16.0;
    o.color = float4(uchar4(v.color)) / 255.0;
    o.layer = v.layer;
    return o;
}

// A picture of the GUI atlas that goes on beyond its edges, smoothed or not: what lies over the whole screen (overlay.s).
// Bits 0-7 x / 8, 8-9 how it is mixed, 10-13 log2 of its side, 14 not smoothed, 21-31 y
static float4 cover(texture2d<float> gui, float2 uv, float4 color, uint bits, float4 under) {
    uint2 at = uint2((bits & 255) * 8, bits >> 21);
    int m = (1 << (bits >> 10 & 15)) - 1;
    float4 c;
    if (bits & 0x4000) {
        c = gui.read(at + uint2(int2(floor(uv)) & m));
    } else {
        float2 t = uv - 0.5, f = fract(t);
        uint2 a = uint2(int2(floor(t)) & m), b = (a + 1) & uint(m);
        a += at;
        b += at;
        c = mix(mix(gui.read(a), gui.read(uint2(b.x, a.y)), f.x), mix(gui.read(uint2(a.x, b.y)), gui.read(b), f.x), f.y);
    }
    c *= color;
    switch (bits >> 8 & 3) {
        case 1: return float4(under.rgb * (1.0 - c.rgb), 1.0);
        case 2: return float4(under.rgb + c.rgb, 1.0);
        default: return c;
    }
}

fragment float4 hud_fs(HudOut in [[stage_in]], texture2d_array<float> atlas [[texture(0)]],
                       texture2d<float> font [[texture(1)]], texture2d<float> gui [[texture(2)]],
                       float4 under [[color(0)]]) {
    if ((in.layer & (HL_GUI | HL_SOLID)) == (HL_GUI | HL_SOLID)) return cover(gui, in.uv, in.color, in.layer, under);
    if ((in.layer & HL_INVERT) && (in.layer & HL_SOLID))   // selected text: inverted, then blue added
        return float4(1.0 - under.rg, 1.0, 1.0);
    if (in.layer & HL_SOLID) return in.color;
    if (in.layer & HL_GUI) {
        float4 c = gui.read(uint2(max(in.uv, 0.0)));
        if (in.layer & HL_GLINT) {                         // color: offsets, 12 bits each, and strength
            if (c.a < 0.1) return under;
            uint4 k = uint4(in.color * 255.0 + 0.5);
            float2 t = in.uv * float2(8.0 / 1024.0, 8.0 / 512.0);
            t = float2(t.x * 0.98480775 - t.y * 0.17364818, t.x * 0.17364818 + t.y * 0.98480775)
              + float2(-float(k.r | (k.g & 15) << 8), float(k.g >> 4 | k.b << 4)) / 4096.0;
            t = t * 128.0 - 0.5;                           // glint texture: 128 by 128 at 0, 0
            uint2 a = uint2(int2(floor(t)) & 127), b = (a + 1) & 127;
            float2 f = fract(t);
            float3 g = mix(mix(gui.read(a).rgb, gui.read(uint2(b.x, a.y)).rgb, f.x),
                           mix(gui.read(uint2(a.x, b.y)).rgb, gui.read(b).rgb, f.x), f.y) * in.color.a;
            return float4(under.rgb + g * g, 1.0);
        }
        c *= in.color;
        if (in.layer & HL_INVERT)                          // crosshair
            return float4(c.rgb * (1.0 - under.rgb) + under.rgb * (1.0 - c.rgb), 1.0);
        return c;
    }
    if (in.layer & HL_FONT)
        return float4(in.color.rgb, in.color.a * font.sample(pixel_sampler, in.uv, level(0.0)).r);
    return in.color * atlas.sample(pixel_sampler, in.uv, in.layer & 0xffffu, level(0.0));
}
