// Ray traced light (rthw.s, docs/RAYTRACING.md). rthw.s puts this text behind world.metal and compiles both as a library of its own,
// only with MCASM_RT=1: Uniforms, TerrainVertex, the light map, fog and the block pictures are those of world.metal.
// Written from published methods and Apple's documentation of Metal ray tracing: Fresnel after Schlick 1994; the air after Nishita and
// others 1993 with the numbers of Bruneton and Neyret 2008 and the table by direction of Hillaire 2020; phase after Henyey and Greenstein 1941.
//
// Light is linear here: 1 is white in full sun outside the air. The picture is RGBA16F and holds the 1/2.2nd power of what is
// shown before the tone curve, as the game's own shaders have it in 0..1; so both blend with each other. Exposure is in what RtAir holds.
#include <metal_raytracing>
using namespace raytracing;

struct RtLand;
struct RtDistant;
// RU of rthw.s
struct RtUniforms {
    float4 cam;             // the camera from the anchor of the top level, seconds
    float4 light;           // towards sun or moon, how much of its light arrives (0 none)
    float4 world;           // the camera in the world, a multiple of 256 taken away: the waves repeat every 16. 1 = open air, a sky above
    float4 sun;             // towards the sun; what the rain leaves of the sky
    float4 step;            // seconds since the last frame; 1 = the first; 1 = sun, 0 = moon in `light`; frame number
    float4 more;            // 1 = square ripples; 1 = a sky exists; 1 = the eye is in water; what is added to the level of a tile's picture
    const device EntityVertex *beings;      // mobs, things, chests of this frame, from the camera, four corners each
    uint mask, reach;       // which instances there are: terrain and this frame's beings; how far RtLand reaches | chunks with structures << 16
    float4 size;            // of the picture the world is drawn in, then of the one shown
    float4 shift;           // how far this frame's picture is moved, in -1..1 as x and y after the division by w, and the last one's
    float4 land;            // the camera, x and z less a multiple of 1024; how high all land ends
    float4 pane_low, pane_high;             // between these corners, from the anchor, is all glass that rays can meet; w: there is some; where rt_pane_cs begins, x + 4096 y
    const device RtDistant *distant;        // heights of distant terrain, if faron; and RtLand, for what has no buffers of the kernels
    const device RtLand *heights;
    int2 base;              // the camera's block x and z, rounded down to a multiple of 128; how far it is from there
    float2 part;
    float fartop;           // how high all of distant terrain ends
    uint faron;
    float within;           // how far he has come through a wormhole's throat since the last frame, in its radii
    float4 stain_low, stain_high;           // as pane_low, of the meshes with stained or tinted glass: what sun, lamps and bounce ask for
    float4 clear_low, clear_high;           // of clear glass near the eye, for the sun alone; w: there is some; how far from the eye it throws a shadow
};
// How high the columns of the world are, by their place, and the highest of each chunk
struct RtLand { short top[1024 * 1024], most[64 * 64]; };
// The same of distant terrain (LDA_* of lod.inc): by level, a cell being 1 << level blocks wide, 32 x 32 tiles of 16 x 16 cells about the camera.
// key: which tile is there. color: of the top and of a side, 5, 6 and 5 bits. blocks: the highest of each 4 x 4 cells
struct RtDistant { uint key[8][1024]; short most[8][1024], top[8][1024][256]; ushort2 color[8][1024][256]; short blocks[8][1024][16]; };
// What rt_air_cs works out for a frame. Exposed, but for `open`
struct RtAir {
    float4 direct;          // sun or moon on a face turned to it
    float4 up, down;        // what comes to a face that looks up, down ...
    float4 side[4];         // ... east, west, south, north
    float4 glow;            // colour of the haze about the sun, exposure
    float4 grey;            // an overcast sky
    float4 lamp;            // light of a flame, where only the game's light map knows of it; w: exposure times the strength of a lamp
    float4 open;            // share of the sky one sees from the camera, eased in; y: how much of the light that is everywhere
    float4 bare[5];         // `side` and `up` with the sky alone, without a guess at what comes back from all around
    // What does come back: places in the world, 32 x 16 x 32 of them about the camera, 2 blocks apart, and once more 8 apart. By the six
    // sides of a cube (+x -x +y -y +z -z), not exposed; w: how far it is that way to something solid
    struct { half4 light[6]; } probe[2 * 16384];
    uint key[2 * 16384];    // which place of the world it was worked out for, bit 31 = at all, 30 = in a block
    // The camera, for the kernels: from place to picture without the shift, now and in the last frame; back to places; how far the camera
    // has moved since, w: 1 = the last picture is of no use
    float4x4 now, was;
    float3x3 back;
    float4 world, moved;
    float2 depth;           // depth = x + y / w
};
// RS of rthw.s, by user instance id. A list is 0 when triangle n belongs to quad n / 2
struct RtSection { const device TerrainVertex *verts; const device ushort *solid, *cutout; ulong spare; };
struct RtLamp { packed_float3 at; uint what; };         // kind, level << 8, how many blocks << 16
struct RtLamps { uchar many[32768]; RtLamp lamp[16384]; ushort cell[32768][32]; ulong blocks[16384]; };     // blocks: which of its 4x4x4 give light
typedef intersection_query<triangle_data, instancing> RtQuery;
constant float SUN_WIDE = 0.012;
constant float RT_NEAR = 0.001;         // where a ray begins, so that it does not meet what it comes from
constant uint RT_SOLID = 1, RT_BEING = 0xffffff, RT_PANES = 32, RT_STAINS = 64, RT_PANE = 1 << 22;       // the last: in the number of an instance of glass
// What sends a ray needs all of this, and the pictures of what it may meet
struct RtWorld {
    instance_acceleration_structure top;
    const device RtSection *secs;
    const device RtLamps &lamps;
    constant RtUniforms &r;
    constant RtAir &air;
    constant Uniforms &u;
    texture2d<float> sky;
    Tiles tiles;
    texture2d_array<float> atlas, skins;
    texture2d<float> glyphs;
    texture2d_array<float> maps;
    const device RtLand &land;
    uint mask;              // RtUniforms.mask, or less of it
};
#define RT_WORLD constant Uniforms &u [[buffer(1)]], instance_acceleration_structure top [[buffer(3)]], const device RtSection *secs [[buffer(4)]], \
                 constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], const device RtLamps &lamps [[buffer(7)]], const device RtLand &land [[buffer(9)]], \
                 texture2d_array<float> atlas [[texture(0)]], texture2d_array<float> skins [[texture(1)]], Tiles tiles [[texture(2)]], \
                 texture2d<float> glyphs [[texture(5)]], texture2d_array<float> maps [[texture(9)]], texture2d<float> sky [[texture(10)]]
// The same for shaders of the picture, which send no rays: the driver sets 1.2 GB aside as soon as one of them does, and 0.4 for kernels
#define RT_LIT constant Uniforms &u [[buffer(1)]], constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], texture2d<float> sky [[texture(10)]]
#define RT_W RtWorld w = { top, secs, lamps, r, air, u, sky, tiles, atlas, skins, glyphs, maps, land, r.mask }
constant float PI = 3.14159265;
constexpr sampler air_sampler(filter::linear, s_address::repeat, t_address::clamp_to_edge);
constexpr sampler level_sampler(filter::linear, mip_filter::nearest, address::clamp_to_edge);

static float3 rt_dec(float3 c) { return pow(max(c, 0.0), 2.2); }
static float3 rt_enc(float3 c) { return pow(max(c, 0.0), 1.0 / 2.2); }
// To the picture. Alpha marks what is drawn here: its own brightness, which stays when something else covers the colour, as nothing blends
// alpha. So water knows whether what it covers is terrain, which a ray can look for again, or a fish
static float4 rt_out(float3 c) { c = rt_enc(c); return float4(c, dot(c, float3(0.25, 0.5, 0.25))); }
static float rt_lum(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// ---- the air ----

// Kilometres. Scattered and lost a kilometre at sea level; more haze than on a clear day
constant float3 AIR_RAY = float3(5.802, 13.558, 33.1) * 1e-3, AIR_OZONE = float3(0.650, 1.881, 0.085) * 0.3e-3;
constant float AIR_MIE = 8.0e-3, AIR_MIE_LOST = 8.9e-3, AIR_GROUND = 6360.0, AIR_TOP = 6460.0, AIR_EYE = 6360.4;

static float3 air_density(float r) {
    float h = r - AIR_GROUND;
    return float3(exp(-h / 8.0), exp(-h / 1.2), max(0.0, 1.0 - abs(h - 25.0) / 15.0));
}
static float3 air_lost(float3 rho) { return AIR_RAY * rho.x + AIR_MIE_LOST * rho.y + AIR_OZONE * rho.z; }
// How far a ray goes that starts at height r with this cosine to straight up
static float air_way(float r, float up, float sphere) {
    float b = r * up;
    return -b + sqrt(max(b * b - r * r + sphere * sphere, 0.0));
}
// The air a ray upwards goes through, up >= 0
static float3 air_above(float r, float up) {
    float way = air_way(r, up, AIR_TOP), last = 0.0;
    float3 depth = 0.0;
    for (uint i = 0; i < 8; i++) {
        float next = way * float((i + 1) * (i + 1)) / 64.0, t = 0.5 * (last + next);
        depth += air_density(sqrt(r * r + t * t + 2.0 * r * t * up)) * (next - last);
        last = next;
    }
    return depth;
}
// What the air lets through from there to a light, 0 behind the ground. A ray that goes down first: from its lowest point both ways
static float3 air_through(float r, float up) {
    float low = r * sqrt(max(1.0 - up * up, 0.0)), seen = up >= 0.0 ? 1.0 : smoothstep(AIR_GROUND - 12.0, AIR_GROUND + 3.0, low);
    if (seen <= 0.0) return 0.0;
    low = max(low, AIR_GROUND);
    float3 depth = up >= 0.0 ? air_above(r, up) : 2.0 * air_above(low, 0.0) - air_above(r, -up);
    return exp(-air_lost(max(depth, 0.0))) * seen;
}
static float3 air_direction(float2 uv) {
    float a = (uv.x - 0.5) * 2.0 * PI, e = uv.y * uv.y * 0.5 * PI;
    return float3(cos(a) * cos(e), sin(e), sin(a) * cos(e));
}
// Light that has been scattered more than once has gone other ways than the straight one, less through the thick of the air
static float3 air_softer(float3 c) { return mix(c, float3(0.62, 1.0, 0.86) * max3(c.r, c.g, c.b), 0.5); }
constant float3 MOON = float3(0.55, 0.72, 1.0) * 0.016;      // brighter than the real one by far, as everybody expects it

// The table: colour of the clear sky by direction, without the haze's forward glow; in alpha how strong that is
kernel void rt_sky_cs(texture2d<float, access::write> out [[texture(0)]], constant RtUniforms &r [[buffer(5)]], uint2 at [[thread_position_in_grid]]) {
    float3 d = air_direction((float2(at) + 0.5) / float2(out.get_width(), out.get_height())), sun = r.sun.xyz;
    float way = air_way(AIR_EYE, d.y, AIR_TOP), last = 0.0, mie = 0.0;
    float3 depth = 0.0, seen = 0.0;
    float cs = dot(d, sun), ray = 3.0 / 4.0 * (1.0 + cs * cs);
    for (uint i = 0; i < 24; i++) {
        float next = way * float((i + 1) * (i + 1)) / 576.0, t = 0.5 * (last + next), dt = next - last;
        last = next;
        float3 p = float3(0.0, AIR_EYE, 0.0) + d * t;
        float h = length(p), up = dot(p, sun) / h;
        float3 rho = air_density(h), half_way = exp(-air_lost(depth + rho * dt * 0.5));
        depth += rho * dt;
        float3 from_sun = air_through(h, up), from_moon = air_through(h, -up) * MOON;
        // each once: by its phase; again and again: alike to all sides
        float3 scatter = AIR_RAY * rho.x * (from_sun * ray + from_moon * ray) + (AIR_RAY * rho.x + AIR_MIE * rho.y) * (air_softer(from_sun) + from_moon) * 0.55;
        seen += half_way * scatter * dt * 0.25;
        mie += rt_lum(half_way * (r.step.z > 0.5 ? from_sun : from_moon)) * AIR_MIE * rho.y * dt * 0.25;
    }
    out.write(float4(seen + float3(0.5, 0.75, 1.0) * 0.0006, mie), at);
}

kernel void rt_air_cs(device RtAir &air [[buffer(6)]], constant RtUniforms &r [[buffer(5)]], constant Uniforms &u [[buffer(1)]], texture2d<float> sky [[texture(0)]]) {
    float4x4 m = u.viewproj;
    for (uint i = 0; i < 4; i++) m[i].xy -= r.shift.xy * m[i].w;
    air.was = air.now;
    air.now = m;
    float3x3 rows = float3x3(float3(m[0].x, m[1].x, m[2].x), float3(m[0].y, m[1].y, m[2].y), float3(m[0].w, m[1].w, m[2].w));   // columns: x, y, w of a place
    float3 a = cross(rows[1], rows[2]), b = cross(rows[2], rows[0]), c = cross(rows[0], rows[1]);
    air.back = float3x3(a, b, c) * (1.0 / dot(rows[0], a));
    float3 moved = r.world.xyz - air.world.xyz;
    moved -= round(moved / 256.0) * 256.0;
    air.world = r.world;
    float3 z = float3(m[0].z, m[1].z, m[2].z);
    air.depth.x = dot(z, rows[2]) / dot(rows[2], rows[2]);
    air.depth.y = m[3].z - air.depth.x * m[3].w;
    air.moved = float4(moved, r.step.y > 0.5 || dot(moved, moved) > 64.0 ? 1.0 : 0.0);
    float3 up = 0.0, side[4] = { 0.0, 0.0, 0.0, 0.0 };
    for (uint y = 0; y < 8; y++) for (uint x = 0; x < 16; x++) {
        float2 uv = (float2(x, y) + 0.5) / float2(16.0, 8.0);
        float3 d = air_direction(uv), c = sky.sample(air_sampler, uv, level(0.0)).rgb;
        // the table's cell on the sphere: 2 pi / 16 wide, pi v / 8 high; over pi, as a white face sends it back
        c *= PI / 64.0 * uv.y * sqrt(1.0 - d.y * d.y);
        up += c * d.y;
        side[0] += c * max(d.x, 0.0); side[1] += c * max(-d.x, 0.0); side[2] += c * max(d.z, 0.0); side[3] += c * max(-d.z, 0.0);
    }
    bool is_sun = r.step.z > 0.5;
    float3 through = air_through(AIR_EYE, r.light.y);
    float3 direct = through * (is_sun ? float3(1.45) : MOON * 2.0) * r.light.w;
    // rain: the light comes from everywhere, a third of it
    float clear = r.sun.w;
    float3 all = up + through * (is_sun ? float3(1.0) : MOON) * max(r.light.y, 0.0);
    float3 grey = rt_lum(all) * float3(0.92, 0.98, 1.08) * 0.30;
    up = mix(grey, up, clear);
    float3 ground = 0.20 * (up + direct * max(r.light.y, 0.0));                 // sent back by the ground
    // exposure: dusk and night brighter than they are, but still darker than the day
    float key = rt_lum(up) + 0.35 * rt_lum(direct) * max(r.light.y, 0.12), outside = clamp(pow(1.9 / max(key, 1e-5), 0.66), 1.0, 13.0);
    outside *= mix(0.72, 1.0, clear);       // a wet day stays a dull one
    if (r.more.y < 0.5) { up = direct = ground = 0.0; outside = 3.2; }
    float e = mix(max(outside, 4.8), outside, r.more.y < 0.5 ? 1.0 : smoothstep(0.0, 0.5, air.open.x));
    air.open.y = r.more.y < 0.5 && r.more.z < 0.5 ? 2.4 : 1.0;                // the Nether has little else. By eye
    air.direct = float4(direct * e, 0.0);
    // high sun: and what comes back from all around. Low sun: things stand dark before the sky
    float day = is_sun ? max(smoothstep(0.02, 0.35, r.light.y), 0.6 - 0.6 * smoothstep(0.0, 0.2, r.light.y)) : 0.6, fill = mix(0.62, 1.55, day);
    air.up = float4(up * e * fill, 0.0);
    air.down = float4(ground * e, 0.0);
    float low = mix(0.5, 1.0, day);
    air.bare[4] = float4(up * e * low, 0.0);
    for (uint i = 0; i < 4; i++) air.bare[i] = float4(r.more.y < 0.5 ? 0.0 : mix(grey * 0.6, side[i], clear) * e * low, 0.0);
    for (uint i = 0; i < 4; i++) air.side[i] = float4(r.more.y < 0.5 ? 0.0 : (mix(grey * 0.6, side[i] + 0.1 * up, clear) * fill * 1.1 + 0.5 * ground) * e, 0.0);
    air.glow = float4(through / max(max3(through.r, through.g, through.b), 1e-4), e);
    air.grey = float4(grey * e, 0.0);
    air.lamp = float4(float3(1.0, 0.52, 0.21) * 0.30 * e, 0.75 * e);
}

static float air_phase(float cs, float g) { return (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * cs, 1e-3), 1.5); }
// What one sees of the air in that direction. Below the horizon: the horizon
static float3 rt_air(float3 d, texture2d<float> sky, constant RtUniforms &r, constant RtAir &air, float glow = 1.0) {
    float e = asin(saturate(d.y));
    float4 c = sky.sample(air_sampler, float2(atan2(d.z, d.x) / (2.0 * PI) + 0.5, sqrt(e / (0.5 * PI))), level(0.0));
    float cs = dot(d, r.light.xyz);
    float hg = 2.2 * air_phase(cs, 0.90) + 9.0 * air_phase(cs, 0.72);          // a narrow and a wide glow: droplets of several sizes
    // twilight: brighter and greener than the sum above, which leaves out much of what is scattered many times. By eye
    float3 dusk = mix(float3(0.92, 0.98, 1.24), float3(2.5, 2.75, 2.0), 1.0 - smoothstep(0.02, 0.22, abs(r.sun.y)));
    float3 clear = (c.rgb * dusk + c.a * hg * glow * air.glow.rgb) * air.glow.w;
    return mix(air.grey.rgb * (0.62 - 0.17 * saturate(d.y)), clear, r.sun.w);
}
// The same with the disc of the sun, for the sky and for mirrors. The moon has its picture
static float3 rt_sky(float3 d, texture2d<float> sky, constant RtUniforms &r, constant RtAir &air) {
    float disc = smoothstep(0.99925, 0.99955, dot(d, r.light.xyz)) * r.step.z * step(-0.005, d.y);
    return rt_air(d, sky, r, air) + air.direct.rgb * disc * 14.0;
}

// ---- waves ----

// Eight waves about one wind, whole turns in 256 blocks: direction times turns, how steep. Their speed is that of deep water, slowed down
constant float3 water_wave[8] = { { 23, 9, 0.030 }, { 31, -20, 0.032 }, { 58, 17, 0.036 }, { 71, 64, 0.034 },
                                  { 118, -47, 0.034 }, { 149, 98, 0.030 }, { 238, 31, 0.026 }, { 263, -201, 0.022 } };
constant float TURN = 2.0 * PI / 256.0;
// Slope of the water; what is finer than a pixel (`fine`, blocks) is left out
static float2 rt_slope(float2 at, float time, float fine) {
    float2 s = 0.0, bend = 0.0;
    for (uint i = 0; i < 8; i++) {
        float2 k = water_wave[i].xy * TURN;
        float len = length(k), p = dot(at + bend, k) - time * 1.7 * sqrt(len) + float(i) * 1.7, c = cos(p);
        s += k / len * c * water_wave[i].z * saturate(1.6 - fine * len);
        bend += k / len * c * 0.35 / len;                                       // the long ones push the short ones: no pattern
    }
    return s;
}
// Light on the floor under the same waves: each bends the light, and where that draws a patch of the surface together it gets brighter
// by as much as the patch gets smaller, the determinant of how places move
static float rt_caustic(float2 at, float depth, float time) {
    const float e = 0.16, d = min(depth, 6.0) * 1.1;
    float2 a = rt_slope(at - float2(e, 0.0), time, 0.0), b = rt_slope(at + float2(e, 0.0), time, 0.0),
           c = rt_slope(at - float2(0.0, e), time, 0.0), f = rt_slope(at + float2(0.0, e), time, 0.0);
    float2 x = (b - a) * d / (2.0 * e), y = (f - c) * d / (2.0 * e);
    return min(1.0 / max(abs((1.0 + x.x) * (1.0 + y.y) - x.y * y.x), 0.2), 4.0);
}

// Distance: haze that takes the colour of the air behind it, and all of it where the world ends. Water, lava, the Nether: the game's fog
constant float3 WATER_LOST = float3(0.34, 0.105, 0.068);     // a block
// What the water itself sends back where one looks far into it
static float3 rt_deep(constant RtAir &air) { return float3(0.012, 0.11, 0.17) * (air.up.rgb + 0.35 * air.direct.rgb) * 0.55; }
// Light that the waves gather goes on as shafts through the water. How bright a place is, the waves above it say, along the way of the
// light: a sum of sines, and so is its course along the line of sight. The sum of all of it, dimmed by the water, has a closed form:
// the integral of sin(a + b t) exp(-c t). No steps, no noise
constant float4 shaft_wave[6] = { { 23, 9, 1.3, 0.0 }, { 58, 17, 1.9, 1.0 }, { 71, -64, 2.3, 2.0 }, { 118, 47, 2.6, 3.0 }, { -149, 98, 2.9, 4.0 }, { 238, -131, 3.4, 5.0 } };
static float3 rt_shafts(float3 at, constant RtUniforms &r, constant RtAir &air) {
    if (r.light.w <= 0.0 || r.step.z < 0.5) return 0.0;
    const float c = 0.09;
    float far = length(at), end = exp(-c * far), sum = 0.25 * (1.0 - end) / c;
    float3 d = at / max(far, 1e-3);
    float2 lean = r.light.xz / max(r.light.y, 0.3) * 0.7, step = (d.xz - lean * d.y) * TURN;
    for (uint i = 0; i < 6; i++) {
        float a = dot(r.world.xz * TURN, shaft_wave[i].xy) - r.cam.w * shaft_wave[i].z + shaft_wave[i].w, b = dot(step, shaft_wave[i].xy), e = a + b * far;
        sum += 0.42 * (c * sin(a) + b * cos(a) - end * (c * sin(e) + b * cos(e))) / (b * b + c * c);
    }
    float toward = 0.35 + 0.65 * pow(saturate(dot(d, r.light.xyz)), 3.0);
    return float3(0.10, 0.62, 0.72) * air.direct.rgb * max(sum, 0.0) * 0.050 * toward;
}
static float3 rt_fog(float3 c, float3 at, constant Uniforms &u, texture2d<float> sky, constant RtUniforms &r, constant RtAir &air) {
    float2 dist = fog_dist(at);
    if (r.more.z > 0.5) return rt_deep(air) + (c - rt_deep(air)) * exp(-WATER_LOST * dist.x * 0.55) + rt_shafts(at, r, air);
    if (r.world.w < 0.5) {
        float2 f = saturate(dist * u.fogk.xz + u.fogk.yw);
        return mix(c, rt_dec(u.fog.rgb), max(f.x, f.y));
    }
    float end = saturate(dist.y * u.fogk.z + u.fogk.w), haze = exp(-max(dist.x - 24.0, 0.0) * mix(0.0045, 0.0006, r.sun.w));
    return mix(c, rt_air(normalize(float3(at.x, max(at.y, 0.0), at.z) + 1e-5), sky, r, air, 0.35 + 0.65 * end), 1.0 - (1.0 - end) * haze);
}

// How much of a place comes through the haze
static float rt_clear(float3 at, constant Uniforms &u, constant RtUniforms &r) {
    if (r.world.w < 0.5 || r.more.z > 0.5) return 1.0;
    float2 dist = fog_dist(at);
    return (1.0 - saturate(dist.y * u.fogk.z + u.fogk.w)) * exp(-max(dist.x - 24.0, 0.0) * mix(0.0045, 0.0006, r.sun.w));
}

// ---- wind ----

// What sways, with which strength, says a byte in each quad (rtplant.s): kind << 5 | blocks of the same plant between it and what holds it.
// 1 stands on its root, 2 leaves, 3 hangs, 4 stands in water, 5 lies on water. All that draws or asks for a plant asks here where it is, so
// what one sees, its shadow and its mirror image move together. p: the place at rest in the world, a multiple of 256 taken away, as all
// waves here have whole turns in 256 blocks. Gusts travel over the land, about six blocks a second; rain makes them stronger
constant float SWAY_FAR = 112.0;
static uint rt_code(const device TerrainVertex *q) { uint c = q[3].tint; return c >= 192 ? 0 : c; }      // 255: nothing said, 192 stained glass, 208 clear glass, 224 tinted glass
static bool rt_is_glass(uint tint) { return tint >= 192u && tint < 255u; }
static float rt_swell(float2 p, float time) {           // the surface of the water, as the game's
    return 0.02 * (sin(time * 1.7 + TAU / 16.0 * (2.0 * p.x + p.y)) + sin(time * 1.1 + TAU / 16.0 * (3.0 * p.y - p.x)));
}
static float3 rt_sway(float3 p, uint code, float high, constant RtUniforms &r, float time) {
    uint kind = code >> 5;
    if (kind == 5) return float3(0.0, rt_swell(p.xz, time), 0.0);
    float2 from = p.xz - r.world.xz;
    float much = saturate((SWAY_FAR - max(abs(from.x), abs(from.y))) / 32.0), up = float(code & 31u) + (kind == 3 ? 1.0 - high : high);
    if (much <= 0.0) return 0.0;
    if (kind == 4) {                                    // a slow current that turns, and a wave that runs up the stem
        float2 d = float2(sin(TURN * dot(p.xz, float2(9, -6)) - time * 0.55 + up * 0.45) + 0.35 * sin(TURN * dot(p.xz, float2(37, 22)) - time * 1.3 + up * 0.8),
                          cos(TURN * dot(p.xz, float2(7, 11)) - time * 0.43 + up * 0.38) + 0.35 * sin(TURN * dot(p.xz, float2(-29, 41)) + time * 1.1 + up * 0.7));
        d *= 0.55 * (1.0 - exp(-0.17 * up)) * much;
        return float3(d.x, 0.0, d.y);
    }
    const float2 to = float2(0.85, 0.53);
    float storm = 1.0 + 1.2 * (1.0 - r.sun.w);
    float lean = (0.42 + 0.34 * sin(TURN * dot(p.xz, float2(5, 3)) - time * 0.9) + 0.20 * sin(TURN * dot(p.xz, float2(13, -7)) - time * 1.55)) * storm;
    if (kind == 2) {                                    // one field for all leaves: neighbours stay together
        float3 s = float3(sin(TURN * dot(p, float3(31, 47, 22)) - time * 1.7), 0.6 * sin(TURN * dot(p, float3(19, 28, -37)) - time * 1.5),
                          sin(TURN * dot(p, float3(-27, 39, 33)) + time * 1.3)) * 0.035 * (0.5 + 0.7 * lean);
        s.xz += to * lean * 0.05;
        return s * much;
    }
    float flutter = sin(TURN * dot(p.xz, float2(37, 29)) - time * 2.8), aside = sin(TURN * dot(p.xz, float2(-41, 23)) + time * 2.1);
    if (kind == 3) lean = lean * 0.35 + 0.35 * sin(TURN * dot(p.xz, float2(13, 17)) - time * 1.4 + up * 0.35);
    float2 d = (to * (lean + 0.22 * storm * flutter) + float2(-to.y, to.x) * 0.25 * storm * aside) * (kind == 3 ? 0.35 : 0.60) * (1.0 - exp(-0.22 * up)) * much;
    return float3(d.x, 0.0, d.y);
}
// The height in its block, where only the place is known
static float rt_high(float y) { return fract(y - 0.002); }
// From where it is now to where it was in the last frame. p: now
static float3 rt_swayed(float3 p, uint code, constant RtUniforms &r) {
    float high = rt_high(p.y);
    float3 rest = p - rt_sway(p, code, high, r, r.cam.w);
    return rest + rt_sway(rest, code, high, r, r.cam.w - r.step.x) - p;
}

// ---- what a ray meets ----

struct RtPoint { const device TerrainVertex *q; uint3 corner; float3 at; };    // the quad, which corners, their shares
static RtPoint rt_point(const device RtSection *secs, uint inst, uint geom, uint prim, float2 b) {
    const device RtSection &s = secs[inst];
    const device ushort *list = geom ? s.cutout : s.solid;
    RtPoint p;
    p.q = s.verts + (list ? list[(prim >> 1) * 6] & ~3u : (prim >> 1) * 4);
    p.corner = prim & 1 ? uint3(0, 2, 3) : uint3(0, 1, 2);
    p.at = float3(1.0 - b.x - b.y, b);
    return p;
}
static float2 rt_uv(RtPoint p) {
    const device TerrainVertex &a = p.q[p.corner.x], &b = p.q[p.corner.y], &c = p.q[p.corner.z];
    return (float2(a.u, a.v) * p.at.x + float2(b.u, b.v) * p.at.y + float2(c.u, c.v) * p.at.z) / (a.flags & FINE_UV ? 128.0 : 16.0);
}
static bool rt_there(RtPoint p, Tiles tiles) {      // a cutout's texel is no hole
    uint id = p.q[0].layer;
    float2 uv = rt_uv(p);
    return tiles[min(id >> 14, 2u)].sample(pixel_sampler, uv, id & 0x3fffu, level(0.0)).a >= 0.5;
}
// A mob, a thing, a chest: its picture there
struct RtBeing { const device EntityVertex *q; uint3 corner; float3 at; };
static RtBeing rt_being(const thread RtWorld &w, uint prim, float2 b) {
    return { w.r.beings + (prim >> 1) * 4, prim & 1 ? uint3(0, 2, 3) : uint3(0, 1, 2), float3(1.0 - b.x - b.y, b) };
}
static float4 rt_skin(const thread RtWorld &w, float2 uv, uint layer) {
    EntityOut e;
    e.layer = layer; e.uv = uv;
    if (!(layer & (EL_SKIN | EL_TILE | EL_GUI | HL_SOLID))) return w.atlas.sample(pixel_sampler, uv, layer & 0xffffu, level(0.0));   // no pixel's size here
    return entity_texel(e, w.atlas, w.skins, w.tiles, w.glyphs, w.maps);
}
static float2 rt_uv(RtBeing p) {
    float2 uv = float2(p.q[p.corner.x].uv) * p.at.x + float2(p.q[p.corner.y].uv) * p.at.y + float2(p.q[p.corner.z].uv) * p.at.z;
    return p.q[0].layer & (EL_SKIN | EL_TILE | EL_GUI) ? uv : uv / 16.0;
}
// The structures hold plants at rest. A ray that meets a quad there meets it now a little beside: moves p.at to the point of the quad that is
// where the ray goes through it. d: of the ray, at: the place it meets it at rest, from the anchor. -> how much farther along the ray, or
// NOWHERE: past its edge. Leaves go on in the next block's
constant float NOWHERE = 1e6;
static float rt_moved(const thread RtWorld &w, thread RtPoint &p, float3 at, float3 d) {
    uint code = rt_code(p.q);
    if (!code) return 0.0;
    float3 place = at - w.r.cam.xyz + w.r.world.xyz, s = rt_sway(place, code, rt_high(place.y), w.r, w.r.cam.w);
    float3 a = float3(short3(p.q[0].pos)), e = (float3(short3(p.q[p.corner.y].pos)) - a) / 256.0, f = (float3(short3(p.q[p.corner.z].pos)) - a) / 256.0, n = cross(e, f);
    float into = dot(d, n), more = abs(into) > 0.05 * length(n) ? dot(s, n) / into : 0.0, all = 1.0 / dot(n, n);
    float3 by = d * more - s;
    float x = p.at.y + dot(cross(by, f), n) * all, y = p.at.z + dot(cross(e, by), n) * all;
    float2 on = p.corner.y == 1 ? float2(x + y, y) : float2(x, x + y);         // along its sides
    if (code >> 5 == 2) { float2 o = fract(on); on = o; p.corner = on.x >= on.y ? uint3(0, 1, 2) : uint3(0, 2, 3); }
    else if (any(on != saturate(on))) return NOWHERE;
    if (p.corner.y == 1) { x = on.x - on.y; y = on.y; } else { x = on.x; y = on.y - on.x; }
    p.at = float3(1.0 - x - y, x, y);
    return more;
}
static bool rt_candidate(const thread RtWorld &w, thread RtQuery &q) {
    uint inst = q.get_candidate_user_instance_id(), prim = q.get_candidate_primitive_id();
    float2 b = q.get_candidate_triangle_barycentric_coord();
    if (inst != RT_BEING) {
        RtPoint p = rt_point(w.secs, inst, q.get_candidate_geometry_id(), prim, b);
        if (rt_code(p.q)) {
            float3 d = q.get_world_space_ray_direction();
            float t = q.get_candidate_triangle_distance(), more = rt_moved(w, p, q.get_world_space_ray_origin() + d * t, d);
            if (more == NOWHERE || t + more < q.get_ray_min_distance()) return false;
        }
        return rt_there(p, w.tiles);
    }
    RtBeing p = rt_being(w, prim, b);
    return rt_skin(w, rt_uv(p), p.q[0].layer).a * float(p.q[0].color[3]) >= 25.5;
}

static bool rt_blocked(const thread RtWorld &w, float3 from, float3 to, float most, float least = RT_NEAR) {
    intersection_params params;
    params.accept_any_intersection(true);
    RtQuery q(ray(from, to, least, most), w.top, w.mask, params);
    while (q.next()) if (rt_candidate(w, q)) q.commit_triangle_intersection();
    return q.get_committed_intersection_type() != intersection_type::none;
}

// Land by its heights as far as one sees: the loaded chunks' (RtLand), beyond them distant terrain's (lod.s). No structures, so also what is
// drawn may ask. The longer the way the wider the cells, a tile or a chunk at once where the ray is above all of it.
struct RtEye { int2 base; float3 at; float near; };     // whose view: a block, where the eye is from there (y: in the world), how far about it RtLand holds
struct RtFarHit { float t, free; int2 block; float3 n; uint level; };       // free: how much of a light so wide gets past all it only comes near to. level: of the cell
static RtEye rt_eye(constant RtUniforms &r) { return { r.base, float3(r.part.x, r.land.y, r.part.y), float(r.reach & 0xffffu) }; }
static uint rt_level(float3 rest) { float3 a = abs(rest); return uint(clamp(log2(max(max(a.x, a.z), 1.0) / 128.0), 0.0, 7.0)); }    // of what is drawn there
constant uint NO_TILE = 0xffffffffu;
static uint rt_tile_at(const device RtDistant &m, int2 b, uint l) {
    int2 k = b >> int(4 + l);
    uint s = uint((k.x & 31) | (k.y & 31) << 5);
    return m.key[l][s] == ((uint(k.x >> 5) & 0xffffu) | uint(k.y >> 5) << 16) ? s : NO_TILE;
}
// p: from the eye, t: how far along d to begin, level: how fine at first, wide: half of how wide the light is, 0: only what is hit counts.
// seen: for a mirror, the same cells as are drawn there; else they get wider along the way
static bool rt_distant(constant RtUniforms &r, RtEye e, float3 p, float3 d, float t, uint level, float wide, thread RtFarHit &h, bool seen = false) {
    float3 from = p + e.at;
    float2 way = select(d.xz, float2(1e-5), abs(d.xz) < 1e-5), on = step(0.0, way), part = 1.0 / way;
    float begin = t, next = t + 40.0 * float(1u << level), high = max(r.faron ? r.fartop : -64.0, e.near > 0.0 ? r.land.w : -64.0);
    uint first = level, side = 2;
    h.free = 1.0;
    for (uint i = 0; i < (seen ? 144u : 96u); i++) {
        float3 q = from + d * t;
        if ((d.y >= 0.0 && q.y >= high) || t > 40000.0) return false;
        if (seen) level = rt_level(q - e.at);
        else if (t > next && level < 7) { level++; next = begin + 40.0 * float(1u << level); }
        int2 b = e.base + int2(floor(q.xz)), low;
        uint l = level, slot = NO_TILE;
        int size = 16, most = -32768;
        bool near = all(abs(q.xz - e.at.xz) < e.near);
        if (near) { int2 c = b >> 4; most = r.heights->most[(c.x & 63) | (c.y & 63) << 6]; near = most > -32768; }
        if (!near) {
            if (!r.faron) return false;
            uint up = level + 2, over = up < 8 ? rt_tile_at(*r.distant, b, up) : NO_TILE;       // 64 cells at once, if the ray is above all of them:
            if (over != NO_TILE) {                                                              // a coarser tile, which may have lost the tip of a tree
                size = 16 << up;
                float2 o = (float2((b & -size) - e.base) + on * float(size) - q.xz) * part;
                float g = max(min(o.x, o.y), 0.0);
                if (float(r.distant->most[up][over]) + 8.0 < min(q.y, q.y + d.y * g) - wide * t) {
                    side = o.x < o.y ? 0 : 1;
                    t += g + 0.002 + 0.0005 * float(size);
                    continue;
                }
            }
            while (l < 8 && (slot = rt_tile_at(*r.distant, b, l)) == NO_TILE) l++;
            size = 16 << (l < 8 ? l : level);
            if (l < 8) most = r.distant->most[l][slot];
        }
        low = b & -size;
        float2 out = (float2(low - e.base) + on * float(size) - q.xz) * part;
        float go = max(min(out.x, out.y), 0.0), soft = wide * t;
        bool meets = float(most) > min(q.y, q.y + d.y * go) - soft;
        if (meets && !near) {                           // 4 x 4 cells of it
            size = 4 << l;
            low = b & -size;
            out = (float2(low - e.base) + on * float(size) - q.xz) * part;
            go = max(min(out.x, out.y), 0.0);
            int2 c = (b >> int(l + 2)) & 3;
            meets = float(r.distant->blocks[l][slot][c.x | c.y << 2]) > min(q.y, q.y + d.y * go) - soft;
        }
        if (meets) {
            if (near) l = min(level, 3u);
            size = 1 << l;
            low = b & -size;
            int2 c = near ? (low + (size >> 1)) & 1023 : (b >> int(l)) & 15;
            float top = float(near ? r.heights->top[c.x | c.y << 10] : r.distant->top[l][slot][c.x | c.y << 4]);
            out = (float2(low - e.base) + on * float(size) - q.xz) * part;
            go = max(min(out.x, out.y), 0.0);
            float gap = min(q.y, q.y + d.y * go) - top;
            if (gap < soft && !(l > first && t - begin < 2.0 * float(size))) {       // coarser than what the ray starts from: not at once
                if (gap <= -soft) {
                    h.t = t; h.free = 0.0; h.block = b; h.level = near ? 0u : l;
                    h.n = side == 2 || q.y > top ? float3(0.0, 1.0, 0.0) : side == 0 ? float3(-sign(d.x), 0.0, 0.0) : float3(0.0, 0.0, -sign(d.z));
                    return true;
                }
                h.free = min(h.free, 0.5 + 0.5 * gap / soft);
            }
        }
        side = out.x < out.y ? 0 : 1;
        t += go + 0.002 + 0.0005 * float(size);
    }
    return false;
}

// Farther away than the structures go, the land by its heights: chunk by chunk where the ray is above all of it, else column by column.
// from: from the anchor, t: how far along the ray to begin
static bool rt_land(const thread RtWorld &w, float3 from, float3 d, float t) {
    float3 rest = from - w.r.cam.xyz, p = rest + w.r.land.xyz;
    float2 way = select(d.xz, float2(1e-5), abs(d.xz) < 1e-5), on = step(0.0, way);
    float reach = float(w.r.reach & 0xffffu);
    bool first = t <= 0.0;                              // its own column is never in the way
    for (uint i = 0; i < 96; i++) {
        float3 q = p + d * t;
        float2 far = abs(rest.xz + d.xz * t);
        int2 b = int2(floor(q.xz)), c = b >> 4;
        short most = w.land.most[(c.x & 63) | (c.y & 63) << 6];
        if (max(far.x, far.y) > reach || (most == -32768 && w.r.faron)) {       // and on over distant terrain
            RtFarHit h;
            RtEye e = rt_eye(w.r);
            e.near = 0.0;
            return w.r.faron && rt_distant(w.r, e, rest, d, t, 1, 0.0, h);
        }
        if (q.y >= max(w.r.land.w, w.r.faron ? w.r.fartop : -64.0) && d.y >= 0.0) return false;
        float2 out = ((float2(c) + on) * 16.0 - q.xz) / way;
        float go = min(out.x, out.y);
        if (float(most) > min(q.y, q.y + d.y * go)) {
            out = (float2(b) + on - q.xz) / way;
            go = min(out.x, out.y);
            if (!first && float(w.land.top[(b.x & 1023) | (b.y & 1023) << 10]) > min(q.y, q.y + d.y * go)) return true;
        }
        first = false;
        t += max(go, 0.0) + 0.002;
    }
    return false;
}
// How far it is along the ray to where the structures end, 0: not in them
static float rt_edge(const thread RtWorld &w, float3 from, float3 d) {
    float near = float(w.r.reach >> 16) * 16.0;
    float2 low = -near - from.xz, high = near + 16.0 - from.xz, way = select(d.xz, float2(1e-5), abs(d.xz) < 1e-5);
    if (any(low > 0.0) || any(high < 0.0)) return 0.0;
    float2 out = select(low, high, way > 0.0) / way;
    return min(min(out.x, out.y), 512.0);
}
// Whether anything keeps the sun away. seen: through water, which counts as land for the heights. A ray that would begin behind the end of the
// structures is not sent: an end before the beginning is no valid ray (Metal Shading Language Specification, 2.17.2), and nothing is there to meet
static bool rt_shadow(const thread RtWorld &w, float3 from, float3 to, float least, bool seen = false) {
    float edge = rt_edge(w, from, to);
    if (edge > least && rt_blocked(w, from, to, edge, least)) return true;
    return !seen && rt_land(w, from, to, edge);
}

// ---- stained glass ----

// It has structures of its own, with a bit of its own in the mask, and is asked for alone: after a ray has met nothing solid, and only if it
// comes through the box that has all glass in it. So where there is none light costs what it did.
//
// Which part of the light goes through a whole pane at that texel. The picture has the colour of what glass sends back: its hue is that of
// the light, and what is dark in it lets little through. The frame is thicker, clear glass's most of all. Tinted glass lets nothing through
static float3 rt_stain(float4 t) {
    float most = max3(t.r, t.g, t.b);
    return mix(1.0, rt_dec(t.rgb / max(most, 0.01)) * min(1.25 * most, 0.95) * (1.0 - 0.4 * smoothstep(0.45, 0.6, t.a)) * (1.0 - 0.6 * smoothstep(0.8, 1.0, t.a)), smoothstep(0.0, 0.3, t.a));
}
static float4 rt_texel(RtPoint p, Tiles tiles) { uint id = p.q[0].layer; return tiles[min(id >> 14, 2u)].sample(pixel_sampler, rt_uv(p), id & 0x3fffu, level(0.0)); }
static float3 rt_across(RtPoint p) { float3 o = float3(short3(p.q[0].pos)); return cross(float3(short3(p.q[1].pos)) - o, float3(short3(p.q[2].pos)) - o); }     // out of the block
// Kernels are made twice, with and without glass: the mere way to it costs 0.5 ms at 4K, also where it is not taken
constant bool GLASS [[function_constant(0)]];
// Where along the ray such a box is; false: nowhere
static bool rt_pane_near(float4 low, float4 high, float3 from, float3 d, float most, thread float2 &part) {
    if (!GLASS || low.w == 0.0) return false;
    float3 way = 1.0 / select(d, float3(1e-6), abs(d) < 1e-6), a = (low.xyz - 0.01 - from) * way, b = (high.xyz + 0.01 - from) * way, lo = min(a, b), hi = max(a, b);
    part = float2(max(max3(lo.x, lo.y, lo.z), 0.001), min(min3(hi.x, hi.y, hi.z), most));
    return part.x < part.y;
}
// What glass leaves of the light along a ray. One counts once: by the side the light comes in or the one it goes out, whichever takes more, as
// the mesh leaves out sides that touch something solid. Several behind each other multiply; after 24 sides it is dark
static float3 rt_stained(const thread RtWorld &w, float3 from, float3 d, float most, bool clear = false) {
    float2 part, near;
    bool some = rt_pane_near(w.r.stain_low, w.r.stain_high, from, d, most, part);
    if (clear && rt_pane_near(w.r.clear_low, w.r.clear_high, from, d, most, near)) {
        part = some ? float2(min(part.x, near.x), max(part.y, near.y)) : near;
        some = true;
    }
    if (!some) return 1.0;
    RtQuery q(ray(from, d, part.x, part.y), w.top, RT_STAINS, intersection_params());
    float3 in = 1.0, out = 1.0;
    for (uint i = 0; q.next(); i++) {
        RtPoint p = rt_point(w.secs, q.get_candidate_user_instance_id() & ~RT_PANE, 0, q.get_candidate_primitive_id(), q.get_candidate_triangle_barycentric_coord());
        if (p.q[3].tint >= 224 || i >= 24) return 0.0;
        float3 c = 1.0;
        if (p.q[3].tint != 208) c = rt_stain(rt_texel(p, w.tiles));
        else if (!clear) continue;              // clear glass lets all through but for the sun near the eye: there its frame throws a shadow
        else {
            float far = distance(from + d * q.get_candidate_triangle_distance(), w.r.cam.xyz), most = w.r.clear_high.w;
            if (far >= most) continue;
            c = mix(rt_stain(rt_texel(p, w.tiles)), 1.0, smoothstep(most - 8.0, most, far));
        }
        if (dot(rt_across(p), d) > 0.0) out *= c; else in *= c;
    }
    return min(in, out);
}
// Glass as one sees it: what lies behind comes through in its colour, less strong than the light it throws so that a window stays one, and
// some of it is the pane itself. By eye. t: its texel with alpha, lit: the texel in the light there
static float rt_pane_body(float a) { return smoothstep(0.25, 1.0, a); }
static float3 rt_pane(float3 behind, float4 t, float3 lit) { return mix(behind * pow(rt_stain(t), 0.6), lit, rt_pane_body(t.a)); }

// ---- light on a surface ----

struct RtFace { float3 color, n, m; float sky, blk, ao, own; uint flags; };     // n: of the face, m: with its relief. ao 0..1, own: 1 = part of a lamp

// A plant: its leaves are thin, take the sun from both sides and let it through to those next to them
static bool rt_plant(float3 n, uint flags) { return (flags & CUTOUT) && max3(abs(n.x), abs(n.y), abs(n.z)) < 0.95; }
constant float PLANT_FREE = 0.8;        // blocks a plant's shadow does not reach another
static float rt_facing(float3 n, float3 to, uint flags) { return rt_plant(n, flags) ? 0.55 : saturate(dot(n, to)); }
// ---- light that comes back ----

// One bounce and all after it. Rays from places in the world, a few hundred places a frame, always the same directions: nothing flickers
// and nothing has to be smoothed. After Majercik and others 2019; the six sides of a cube are McTaggart's of 2004. A place counts for a
// point if along each axis nothing solid is between them, which in a world of blocks keeps light behind its walls
constant int3 PROBES = int3(32, 16, 32);
static int3 probe_first(float3 cam, float s) { return int3(floor(cam / s)) - PROBES / 2; }
static uint probe_at(int3 g, uint l) { int3 i = g & (PROBES - 1); return uint(i.x | i.z << 5 | i.y << 10) + l * 16384u; }
static uint probe_key(int3 g, int s) { int3 i = g & (256 / s - 1); return 1u << 31 | uint(i.x | i.y << 8 | i.z << 16); }
// at: from the anchor, n: which way the light is wanted from. In w how much is known; the rest stays a guess
static float4 rt_bounce(float3 at, float3 n, constant RtUniforms &r, constant RtAir &air) {
    float3 rest = at - r.cam.xyz, p = rest + r.world.xyz + n * 0.25, n2 = n * n;
    float left = 1.0;
    float4 sum = 0.0;
    for (uint l = 0; l < 2 && left > 0.0; l++) {
        float s = l ? 8.0 : 2.0;
        float3 e = abs(rest) / s, q = (p - 0.5) / s, f = fract(q);
        float in = saturate((14.5 - max(e.x, e.z)) / 3.0) * saturate((6.5 - e.y) / 2.0) * left, all = 0.0;
        if (in <= 0.0) continue;
        int3 g = int3(floor(q));
        float3 c = 0.0;
        for (uint i = 0; i < 8; i++) {
            int3 o = int3(i & 1u, i >> 1 & 1u, i >> 2);
            uint k = probe_at(g + o, l);
            if (air.key[k] != probe_key(g + o, int(s))) continue;
            float3 t = select(1.0 - f, f, o == 1), to = (f - float3(o)) * s;
            half4 x = air.probe[k].light[n.x > 0.0 ? 0 : 1], y = air.probe[k].light[n.y > 0.0 ? 2 : 3], z = air.probe[k].light[n.z > 0.0 ? 4 : 5];
            float3 free = float3(to.x > 0.0 == n.x > 0.0 ? x.w : air.probe[k].light[to.x > 0.0 ? 0 : 1].w, to.y > 0.0 == n.y > 0.0 ? y.w : air.probe[k].light[to.y > 0.0 ? 2 : 3].w,
                                 to.z > 0.0 == n.z > 0.0 ? z.w : air.probe[k].light[to.z > 0.0 ? 4 : 5].w);
            float much = (t.x * t.y * t.z + 1e-3) * (metal::all(abs(to) < free + 0.02) ? 1.0 : 0.02);
            c += (float3(x.rgb) * n2.x + float3(y.rgb) * n2.y + float3(z.rgb) * n2.z) * much;
            all += much;
        }
        in *= saturate(all * 100.0);
        sum += float4(c / max(all, 1e-6), 1.0) * in;
        left -= in;
    }
    return float4(sum.rgb * air.glow.w, sum.a);
}

static float3 rt_lit(RtFace f, float3 direct, float3 lamps, constant Uniforms &u, constant RtAir &air, float4 back = 0.0) {
    float dim = 0.18 + 0.82 * f.ao, sky = f.sky * f.sky * dim;
    float3 n2 = f.m * f.m;                              // by the six sides of a cube
    uint x = f.m.x > 0.0 ? 0 : 1, z = f.m.z > 0.0 ? 2 : 3;
    float3 guess = air.side[x].rgb * n2.x + (f.m.y > 0.0 ? air.up : air.down).rgb * n2.y + air.side[z].rgb * n2.z,
           bare = air.bare[x].rgb * n2.x + (f.m.y > 0.0 ? air.bare[4].rgb : 0.0) * n2.y + air.bare[z].rgb * n2.z;
    float3 light = mix(guess, bare, back.a) * sky + back.rgb * dim + air.direct.rgb * direct + lamps * dim;
    light += rt_dec(light_color(0.0, 0.0, u)) * air.open.y * dim * (0.75 + 0.25 * f.n.y);     // the Nether, the End, night vision, the brightness one has set
    // what gives light itself: lava, and what is bright in its picture where the light is as at a lamp
    float own = f.flags & EMISSIVE ? 1.0 : max(f.own, smoothstep(0.95, 0.99, f.blk)) * smoothstep(0.45, 0.85, max3(f.color.r, f.color.g, f.color.b));
    // light that has gone through dry grass or its like is paler than what comes back from it
    if (rt_plant(f.n, f.flags)) light -= air.direct.rgb * direct * (0.4 * smoothstep(0.45, 0.85, f.color.r / max(f.color.g, 0.01))) * (1.0 - rt_lum(f.color) * float3(1.06, 1.0, 0.82) / max(f.color, 0.02));
    return f.color * light + f.color * own * (f.flags & EMISSIVE ? 1.6 : 2.6);
}

// ---- lamps ----

// a flame, soul fire, redstone, lava, sea lanterns, glowstone, portals, what glows green
constant float3 lamp_color[8] = { { 1.0, 0.50, 0.17 }, { 0.20, 0.72, 1.0 }, { 1.0, 0.10, 0.04 }, { 1.0, 0.33, 0.07 },
                                  { 0.70, 0.95, 1.0 }, { 1.0, 0.62, 0.27 }, { 0.55, 0.20, 1.0 }, { 0.40, 1.0, 0.45 } };
// What the light map alone says
static float3 rt_glimmer(RtFace f, constant RtAir &air) {
    float b = f.blk * f.blk;
    return air.lamp.rgb * (b * b * 0.95 + f.blk * 0.05) * (0.8 + 0.2 * f.n.y);
}
// The lamps about a point, the strongest three by name. The others by the game's light map: light that has come around a corner is weaker
// than the way to the lamp allows
struct RtNear3 { float best[4]; uint which[4]; float3 others, map; float near; };
static void rt_near_lamps(const thread RtWorld &w, float3 at, thread RtFace &f, uint rays, thread RtNear3 &o) {
    const device RtLamps &lamps = w.lamps;
    for (uint j = 0; j < 4; j++) { o.best[j] = 0.0; o.which[j] = 0; }
    o.others = 0.0; o.near = 0.0; o.map = 0.0;
    if (f.blk <= 0.0 || (f.flags & EMISSIVE)) return;
    float3 far = abs(at - w.r.cam.xyz);
    o.near = 1.0 - smoothstep(80.0, 100.0, max3(far.x, far.y, far.z));
    o.map = rt_glimmer(f, w.air);
    if (o.near <= 0.0) return;
    int3 c = int3(floor(at / 8.0)) + 16;                    // 32 each way; rthw.s moves the anchor before the camera is so high or low that what is near lies outside
    if (any((c & ~31) != 0)) { o.near = 0.0; return; }      // all the same: the game's light map, as for what is far
    uint i = uint(c.x | c.y << 5 | c.z << 10), many = lamps.many[i];
    bool leaf = (f.flags & CUTOUT) && max3(abs(f.n.x), abs(f.n.y), abs(f.n.z)) < 0.95;
    int3 in = int3(floor(at - f.n * 0.01));                 // the block the face belongs to
    for (uint k = 0; k < many; k++) {
        uint id = lamps.cell[i][k];
        RtLamp l = lamps.lamp[id];
        float lv = float(l.what >> 8 & 255u), n = float(l.what >> 16), reach = 0.75 * lv + (n > 1.0 ? 2.0 : 0.0);
        float3 to = float3(l.at) - at;
        float d2 = dot(to, to);
        if (d2 >= reach * reach) continue;
        float edge = 1.0 - d2 * d2 / (reach * reach * reach * reach);
        int3 its = int3(floor(float3(l.at)));
        // it is the lamp's own shape
        if (all(its >> 2 == in >> 2) && (all(its == in) || (lamps.blocks[id] >> uint((in.x & 3) | (in.z & 3) << 2 | (in.y & 3) << 4) & 1ul))) f.own = 1.0;
        float much = lv * lv / 225.0 * n / (d2 * (1.0 + 0.018 * d2) + 0.35 + 0.3 * n) * edge * edge * (leaf ? 0.6 : dot(f.n, to) > 0.0 ? saturate(dot(f.m, to) / sqrt(d2 + 1e-4)) : 0.0);
        if (much <= 0.002) continue;
        float3 man = abs(to);
        float seen = smoothstep(-3.5, -1.0, f.blk * 15.0 - lv + man.x + man.y + man.z);
        for (uint j = 0; j < rays; j++) if (much > o.best[j]) { float v = much; much = o.best[j]; o.best[j] = v; uint x = o.which[j]; o.which[j] = id; id = x; }
        if (much > 0.0) o.others += lamp_color[lamps.lamp[id].what & 7u] * much * seen;
    }
}
// How much of the light from that lamp gets there
static float3 rt_lamp_free(const thread RtWorld &w, float3 at, float3 n, uint id) {
    RtLamp l = w.lamps.lamp[id];
    float3 from = at + n * 0.01, to = float3(l.at) - from, box = floor(float3(l.at));
    ulong all = w.lamps.blocks[id];
    if ((l.what >> 16) > 1u && all) {                       // many blocks: to the nearest of them, or they stand in their own light
        float3 part = floor(box / 4.0) * 4.0;
        float least = 1e9;
        for (; all; all &= all - 1ul) {
            uint b = uint(ctz(all));
            float3 o = part + float3(b & 3u, b >> 4, b >> 2 & 3u), v = o + 0.5 - from;
            if (dot(v, v) < least) { least = dot(v, v); box = o; to = v; }
        }
    }
    float d = length(to);
    to /= d;
    // as far as the block of the lamp: its own shape throws no shadow
    float3 a = (box - from) / to, b = (box + 1.0 - from) / to, m = min(a, b);
    float way = (l.what >> 16) > 1u && (l.what & 7u) == 3u ? d - 0.5 : max3(m.x, m.y, m.z);
    if (way < 0.02) return 1.0;
    return rt_blocked(w, from, to, way - 0.01) ? 0.0 : rt_stained(w, from, to, way);
}
static bool rt_lamp_counts(const thread RtNear3 &o, uint j) { return o.best[j] > max(0.004, o.best[0] * 0.03); }

// asked: the light of the three, as far as it arrives
static float3 rt_lamp_sum(const thread RtNear3 &o, float3 asked, constant RtAir &air) { return mix(o.map, (o.others + asked) * air.lamp.w + o.map * 0.13, o.near); }
struct RtHit { uint inst, geom, prim; float2 at; float t; };
static bool rt_find(const thread RtWorld &w, float3 from, float3 d, float most, thread RtHit &h) {
    RtQuery q(ray(from, d, RT_NEAR, most), w.top, w.mask, intersection_params());
    while (q.next()) if (rt_candidate(w, q)) q.commit_triangle_intersection();
    if (q.get_committed_intersection_type() == intersection_type::none) return false;
    h = { q.get_committed_user_instance_id(), q.get_committed_geometry_id(), q.get_committed_primitive_id(),
          q.get_committed_triangle_barycentric_coord(), q.get_committed_distance() };
    return true;
}
// How a being looks: white or red for a moment when it is hurt, its light one for all of it
static RtFace rt_skin_face(float3 texel, float3 n, uint light) {
    RtFace f;
    texel = light >> 8 & 16u ? mix(float3(1.0, 0.0, 0.0), texel, 178.0 / 255.0) : mix(float3(1.0), texel, overlay_white[light >> 8 & 15u] / 255.0);
    f.color = rt_dec(texel); f.n = f.m = n; f.own = 0.0; f.flags = 0; f.ao = 1.0;
    f.sky = float(light >> 4 & 15u) / 15.0; f.blk = min(float(light & 15u) / 15.0, 0.94);       // more would be a lamp to rt_lit
    return f;
}
// The light that comes back from there. from = place from the anchor, d = direction, much = share of the sun's light that arrives,
// dim = of all light
static float3 rt_shade(const thread RtWorld &w, RtHit h, float3 d, float3 from, float much, float3 dim, bool lamps_too = true) {
    RtFace f;
    if (h.inst == RT_BEING) {
        RtBeing p = rt_being(w, h.prim, h.at);
        const device EntityVertex &a = p.q[p.corner.x], &b = p.q[p.corner.y], &c = p.q[p.corner.z];
        float3 texel = rt_skin(w, rt_uv(p), a.layer).rgb * float3(uchar3(a.color[0], a.color[1], a.color[2])) / 255.0;
        if (a.layer & EL_BARE) return rt_dec(texel);
        f = rt_skin_face(texel, normalize(cross(float3(b.pos) - float3(a.pos), float3(c.pos) - float3(a.pos))), a.light);
    } else {
        RtPoint p = rt_point(w.secs, h.inst, h.geom, h.prim, h.at);
        rt_moved(w, p, from + d * h.t, d);
        const device TerrainVertex &a = p.q[p.corner.x], &b = p.q[p.corner.y], &c = p.q[p.corner.z];
        uint id = a.layer;
        f.own = 0.0;
        f.flags = a.flags;
        f.color = rt_dec(w.tiles[min(id >> 14, 2u)].sample(pixel_sampler, rt_uv(p), id & 0x3fffu, level(0.0)).rgb
                         * float3(p.q[0].tint, p.q[1].tint, p.q[2].tint) / 255.0);
        f.sky = dot(float3(a.sky, b.sky, c.sky), p.at) / 255.0;
        f.blk = dot(float3(a.blk, b.blk, c.blk), p.at) / 255.0;
        f.ao = saturate(dot(float3(a.ao, b.ao, c.ao), p.at) / 4.0);
        f.n = normalize(cross(float3(short3(b.pos)) - float3(short3(a.pos)), float3(short3(c.pos)) - float3(short3(a.pos))));
    }
    if (dot(f.n, d) > 0.0) f.n = -f.n;
    f.m = f.n;
    float3 direct = 0.0;
    float3 at = from + d * h.t, sun = w.r.light.xyz;
    if (w.r.light.w > 0.0 && f.sky > 0.0) {
        direct = rt_facing(f.n, sun, f.flags);
        if (direct.x > 0.0) direct = rt_shadow(w, at + f.n * 0.004, sun, rt_plant(f.n, f.flags) ? PLANT_FREE : 0.001, f.sky < 0.99) ? 0.0 : direct * rt_stained(w, at + f.n * 0.004, sun, 512.0);
    }
    RtNear3 near;
    rt_near_lamps(w, at, f, 0, near);
    float3 lamp = rt_lamp_sum(near, 0.0, w.air);
    if (h.inst == RT_BEING) f.own = 0.0;
    f.color *= dim;
    if (!lamps_too) {               // what gives light itself has sent it already, as a lamp
        if (f.flags & EMISSIVE) return 0.0;
        f.own = 0.0; f.blk = min(f.blk, 0.94);
        // the sun shines there and the game's sky light is not whole: it comes through water, a block for each step of 15
        return rt_lit(f, direct * exp(-WATER_LOST * (1.0 - f.sky) * 15.0) * (f.sky < 0.99 ? 0.6 : 1.0), lamp, w.u, w.air, rt_bounce(at, f.n, w.r, w.air));
    }
    return rt_lit(f, direct * much, lamp, w.u, w.air, rt_bounce(at, f.n, w.r, w.air));
}
// Distant land in the light of the frame. rest: from the eye e, much: how much of it one sees in the end. Where that is next to nothing no
// ray goes to the sun, and three quarters of its light stand in
constant float FAR_AO = 0.8;
static float3 rt_far_lit(float3 color, float3 n, float3 rest, RtEye e, uint level, float much, constant Uniforms &u, constant RtUniforms &r, constant RtAir &air) {
    float direct = r.light.w > 0.0 ? saturate(dot(n, r.light.xyz)) : 0.0;
    much = smoothstep(0.03, 0.08, much);
    if (direct > 0.0 && much <= 0.0) direct *= 0.75;
    else if (direct > 0.0) {
        RtFarHit h;
        rt_distant(r, e, rest + n * (0.02 + 0.0002 * length(rest)), r.light.xyz, 0.0, level, SUN_WIDE, h);
        direct *= mix(0.75, h.free, much);
    }
    RtFace f;
    f.color = color; f.n = f.m = n; f.sky = 1.0; f.blk = 0.0; f.ao = FAR_AO; f.own = 0.0; f.flags = 0;
    return rt_lit(f, direct, 0.0, u, air);
}
static float3 rt_565(ushort c) { return float3(c >> 11, c >> 5 & 63, c & 31) / float3(31.0, 63.0, 31.0); }
// What a ray sees of the land whose heights it has met
static float3 rt_far_look(RtFarHit h, float3 rest, RtEye e, float much, constant Uniforms &u, constant RtUniforms &r, constant RtAir &air) {
    uint level = rt_level(rest);
    float3 color = float3(0.10, 0.12, 0.06);
    if (r.faron) for (uint l = max(level, h.level); l < 8; l++) {
        uint s = rt_tile_at(*r.distant, h.block, l);
        if (s == NO_TILE) continue;
        int2 c = (h.block >> int(l)) & 15;
        ushort2 two = r.distant->color[l][s][c.x | c.y << 4];
        color = rt_dec(rt_565(h.n.y > 0.5 ? two.x : two.y));
        break;
    }
    return rt_far_lit(color, h.n, rest, e, level, much * rt_clear(rest, u, r), u, r, air);
}
// What a ray from there sees
static float3 rt_look(const thread RtWorld &w, float3 from, float3 d, thread float &way) {         // way: how far that is
    RtHit h = { };
    way = 512.0;
    float edge = rt_edge(w, from, d);
    if (edge <= RT_NEAR || !rt_find(w, from, d, edge, h)) {
        if (w.r.more.y < 0.5) return rt_dec(w.u.fog.rgb);
        // by the heights of the land. From a little above: water is lower than its block, and the next one's height is no shore
        RtFarHit g;
        RtEye e = rt_eye(w.r);
        float3 rest = from - w.r.cam.xyz + float3(0.0, 0.2, 0.0);
        if (!rt_distant(w.r, e, rest, d, edge, 0, 0.0, g, true)) return rt_sky(d, w.sky, w.r, w.air);
        rest += d * g.t;
        return rt_fog(rt_far_look(g, rest, e, 0.5, w.u, w.r, w.air), rest, w.u, w.sky, w.r, w.air);
    }
    way = h.t;
    float3 c = rt_shade(w, h, d, from, 1.0, 1.0);
    if (w.r.more.z > 0.5) return c;     // out of the water, where its fog ends
    return rt_fog(c, from + d * h.t - w.r.cam.xyz, w.u, w.sky, w.r, w.air);
}

// What a mirror shows of c, which its ray meets after `most`, through the glass on the way: the four panes nearest to the mirror
static float3 rt_glazed(const thread RtWorld &w, float3 from, float3 d, float most, float3 c) {
    float2 part;
    if (!rt_pane_near(w.r.pane_low, w.r.pane_high, from, d, most, part)) return c;
    RtQuery q(ray(from, d, part.x, part.y), w.top, RT_PANES, intersection_params());
    float far[4] = { 1e9, 1e9, 1e9, 1e9 };
    float4 texel[4];
    float2 light[4];
    for (uint i = 0; i < 24 && q.next(); i++) {
        RtPoint p = rt_point(w.secs, q.get_candidate_user_instance_id() & ~RT_PANE, 0, q.get_candidate_primitive_id(), q.get_candidate_triangle_barycentric_coord());
        float t = q.get_candidate_triangle_distance();
        if (t >= far[3] || dot(rt_across(p), d) > 0.0) continue;        // as in the picture: only sides that face the eye
        uint j = 3;
        for (; j > 0 && far[j - 1] > t; j--) { far[j] = far[j - 1]; texel[j] = texel[j - 1]; light[j] = light[j - 1]; }
        far[j] = t; texel[j] = rt_texel(p, w.tiles); light[j] = float2(p.q[0].sky, p.q[0].blk) / 255.0;
    }
    for (int j = 3; j >= 0; j--) if (far[j] < 1e9) {
        RtFace f;
        f.n = -d; f.blk = light[j].y;
        c = rt_pane(c, texel[j], rt_dec(texel[j].rgb) * (w.air.up.rgb * light[j].x * light[j].x + rt_glimmer(f, w.air)));
    }
    return c;
}
static float3 rt_look(const thread RtWorld &w, float3 from, float3 d) { float way; float3 c = rt_look(w, from, d, way); return rt_glazed(w, from, d, way, c); }

// The eye in water: what the sun leaves of its light down there. How deep a place is, the game's sky light knows, one of 15 a block
static float3 rt_drowned(thread RtFace &f, float3 much, float3 rest, constant RtUniforms &r) {
    float deep = (1.0 - f.sky) * 15.0;
    float2 up = rest.xz + r.world.xz + r.light.xz / max(r.light.y, 0.3) * deep * 0.7;
    f.sky = sqrt(f.sky);
    return much * exp(-WATER_LOST * deep) * (0.12 + 0.45 * rt_caustic(up, max(deep, 0.5), r.cam.w));
}

