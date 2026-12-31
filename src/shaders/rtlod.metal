// Distant terrain in the light of rtworld.metal, behind lod.metal in the library of rthw.s. Its shadows and what its water mirrors come from
// heights (rt_distant), not from structures: a pipeline that sends real rays costs the driver 0.8 GB
struct RtFar { float4 clip [[position]]; float3 at; float2 place; float3 color [[flat]], floor [[flat]], normal [[flat]]; float deep [[flat]]; uint level [[flat]]; };   // deep: of water, else 0
vertex RtFar lod_rt_vs(uint vid [[vertex_id]], uint tile [[instance_id]], const device Quad *quads [[buffer(10)]],
                       const device Tile *tiles [[buffer(11)]], constant Far &f [[buffer(12)]]) {
    // the place as in lod_vs
    const device Quad &q = quads[vid / 6];
    const device Tile &t = tiles[tile];
    uint corner = order[vid % 6], face = q.at >> 20 & 7;
    float2 at = float2(q.at & 31, q.at >> 5 & 31), size = float2(q.at >> 10 & 31, q.at >> 15 & 31), xz;
    float y;
    RtFar o;
    o.normal = float3(0, 1, 0);
    if (face == 0) {
        xz = at + float2(flat_corner[corner]) * size;
        y = q.y1;
    } else {
        uchar2 c = face == 1 || face == 4 ? rising[corner] : falling[corner];
        xz = face <= 2 ? float2(at.x + float(face == 2), at.y + c.x * size.y) : float2(at.x + c.x * size.x, at.y + float(face == 4));
        y = c.y ? q.y1 : q.y0;
        o.normal = face == 1 ? float3(-1, 0, 0) : face == 2 ? float3(1, 0, 0) : face == 3 ? float3(0, 0, -1) : float3(0, 0, 1);
    }
    bool wet = q.color.a < 32;
    if (wet && y == q.y1) y -= f.water.z;
    o.at = float3(t.origin) + float3(xz.x * t.cell, y, xz.y * t.cell);
    o.clip = f.viewproj * float4(o.at, 1);
    o.clip.z *= 0.9999;
    o.place = o.at.xz + f.corner;
    o.color = rt_dec(float3(q.color.rgb) / 255);
    o.deep = wet && face == 0 ? max(15.5 - float(q.color.a & 15), 0.5) : 0;
    o.floor = rt_dec(rt_565(as_type<ushort>(q.y0)));
    o.level = uint(log2(t.cell) + 0.5);
    return o;
}
#define RT_FAR constant Uniforms &u [[buffer(1)]], constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], constant Far &f [[buffer(12)]], texture2d<float> sky [[texture(10)]], texture2d<float> mirrors [[texture(18)]]
// What a tile has lost of the land's detail, so that wide faces are not smooth: each block, and each group of 2, 4, 8 .. of them, is a little
// lighter or darker, as far as a pixel can show it. pixel: its size there, blocks
static float far_hash(int3 c) {
    uint h = uint(c.x) * 73856093u ^ uint(c.y) * 19349663u ^ uint(c.z) * 83492791u;
    h = (h ^ h >> 13) * 1274126177u;
    return float((h ^ h >> 16) & 0xffffu) / 65535.0 - 0.5;
}
static float far_grain(int3 b, float pixel, uint level) {
    float s = 0.0;
    for (int k = 0; k <= int(min(level + 1u, 6u)); k++) {
        float much = smoothstep(1.0, 3.0, float(1 << k) / pixel);
        if (much > 0.0) s += far_hash((b >> k) + k * 57) * much;
    }
    return 1.0 + 0.24 * s;
}
// The way a ray goes on from the water, and how much of what it meets one sees
static float3 far_away(float3 at, float3 d, constant RtUniforms &r, thread float3 &n) {
    float2 s = rt_ripples(at, d, r);
    n = normalize(float3(-s.x, 1.0, -s.y));
    if (dot(n, d) > -0.02) n = normalize(n - d * (dot(n, d) + 0.02));
    float3 away = reflect(d, n);
    away.y = max(away.y, 0.004);
    return normalize(away);
}
static float far_mirror(float3 n, float3 d) { return 0.07 + 0.93 * pow(1.0 - saturate(-dot(n, d)), 3.4); }
constant float2 FAR_LAND = float2(0.01, 0.03);      // so little of the mirror is seen that the sky does; from here on it is all there
// What the water there shows, by the heights of the land
static float3 far_seen(float3 at, float3 away, RtEye e, uint level, float much, constant Uniforms &u, constant RtUniforms &r, constant RtAir &air, texture2d<float> sky) {
    RtFarHit h;
    float3 from = at + float3(0.0, 0.25, 0.0);
    if (r.more.y < 0.5 || !rt_distant(r, e, from, away, 0.0, level, 0.0, h, true)) return min(rt_sky(away, sky, r, air), 60.0);
    from += away * h.t;
    return min(rt_fog(rt_far_look(h, from, e, much, u, r, air), from, u, sky, r, air), 60.0);
}
// The same ahead of the picture, at half the size, beside what rt_water_cs has found: where the eye meets the level of the sea and nothing near
// is before it. What of it is land or behind a hill nobody asks for
constant float FAR_SEA = 62.8;                      // FC_WATER of lod.s. Where a world has its sea elsewhere each pixel walks for itself
kernel void rt_far_water_cs(RT_AT, constant Uniforms &u [[buffer(1)]], constant RtUniforms &r [[buffer(5)]], constant RtAir &air [[buffer(6)]], texture2d<float> sky [[texture(10)]],
                            texture2d<float> g_water [[texture(15)]], depth2d<float> g_depth [[texture(16)]], texture2d<float, access::write> out [[texture(18)]]) {
    uint k = uint(r.step.w);
    if (at.x >= (uint(r.size.x) >> 2) * 2u) out.write(0.0, at);         // a last column that rt_water_cs does not reach
    uint2 most = uint2(r.size.xy) - 1u, px = 0;
    bool free = false, wet = false;
    for (uint i = 0; i < 4; i++) {                  // another of the four pixels in each frame, as there
        uint j = (3u - i + k) & 3u;
        uint2 q = min(at * 2u + uint2((j ^ j >> 1) & 1u, j >> 1), most);
        if (g_water.read(q).r > 0.0) wet = true;
        if (g_depth.read(q) <= 0.0) { px = q; free = true; }
    }
    if (wet || !free || r.more.z > 0.5) return;     // near water says it, or something is before it
    float3 d = normalize(rt_place(rt_ndc(float2(px) + 0.5, r), FAR_AWAY, air));
    float down = FAR_SEA - r.land.y;
    if (down > -0.05 || d.y > -1e-5) return;
    float3 rest = d * (down / d.y), n;
    uint level = rt_level(rest);
    RtEye e = rt_eye(r);
    int2 b = e.base + int2(floor(rest.xz + e.at.xz));
    for (uint l = level; l < 8; l++) {              // land there, not water
        uint s = rt_tile_at(*r.distant, b, l);
        if (s == NO_TILE) continue;
        int2 c = (b >> int(l)) & 15;
        if (r.distant->top[l][s][c.x | c.y << 4] > 63) return;
        break;
    }
    float3 away = far_away(rest, d, r, n);
    float much = far_mirror(n, d) * rt_clear(rest, u, r);
    if (much > FAR_LAND.x) out.write(float4(far_seen(rest, away, e, level, much, u, r, air, sky), 1.0), at);
}
static float4 lod_rt_color(RtFar in, constant Uniforms &u, constant RtUniforms &r, constant RtAir &air, constant Far &f, texture2d<float> sky, texture2d<float> mirrors) {
    RtEye e = { f.base, float3(f.part.x, f.eye.x, f.part.y), f.eye.y > 0.5 ? float(r.reach & 0xffffu) : 0.0 };
    float3 right = dfdx(in.at), down = dfdy(in.at);
    if (in.deep <= 0.0) {
        float3 in_block = e.at + in.at - in.normal * 0.02;
        int3 b = int3(floor(in_block)) + int3(e.base.x, 0, e.base.y);
        float3 c = in.color * far_grain(b, sqrt(max(dot(right, right), dot(down, down))), in.level);
        return rt_out(rt_fog(rt_far_lit(c, in.normal, in.at, e, in.level, rt_clear(in.at, u, r), u, r, air), in.at, u, sky, r, air));
    }
    // Water: all as translucent_rt_fs has it, with a floor of one colour, and the mirror image from the heights of the land
    float far = length(in.at);
    float3 d = in.at / far;
    float3 n, away = far_away(in.at, d, r, n), bent = refract(d, n, 1.0 / 1.33);
    float way = min(in.deep / max(-bent.y, 0.2), 48.0), deep = -bent.y * way, light = saturate(1.0 - in.deep / 15.0);
    float noon = r.step.z > 0.5 ? smoothstep(0.15, 0.5, r.light.y) * r.light.w : 0.0;
    float3 back = in.floor * (air.up.rgb * light * light + air.direct.rgb * saturate(r.light.y));
    back *= exp(-mix(WATER_LOST * 1.6, float3(0.62, 0.25, 0.14), noon) * deep) * mix(1.0, mix(0.5, 0.34, noon), saturate(deep * 2.0));
    float3 body = mix(float3(0.01, 0.07, 0.16), min(in.color * 2.0, 1.0), 0.35) * 0.35;
    float3 under = back * exp(-WATER_LOST * way) + body * (air.up.rgb + air.direct.rgb * 0.35) * (1.0 - exp(-WATER_LOST.g * way * 1.5));
    float mirror = far_mirror(n, d), much = mirror * rt_clear(in.at, u, r), land = smoothstep(FAR_LAND.x, FAR_LAND.y, much);
    float3 seen = land < 1.0 ? rt_sky(away, sky, r, air) : float3(0.0);
    if (land > 0.0) {
        // each of its texels is one pixel of four, another in each frame: read by where that lies, or all frames together blur the image
        float2 there = ((in.clip.xy - float2(rt_one_of(uint(r.step.w))) - 0.5) * 0.5 + 0.5) / float2(mirrors.get_width(), mirrors.get_height());
        float4 m = abs(in.at.y + e.at.y - FAR_SEA) < 0.1 ? mirrors.sample(level_sampler, there, level(0.0)) : float4(0.0);
        seen = mix(seen, m.a > 0.02 ? m.rgb / m.a : far_seen(in.at, away, e, in.level, much, u, r, air, sky), land);      // at its edges a ray of its own
    }
    return rt_out(rt_fog(mix(under, min(seen, 60.0), mirror), in.at, u, sky, r, air));
}
fragment float4 lod_rt_fs(RtFar in [[stage_in]], RT_FAR) { return lod_rt_color(in, u, r, air, f, sky, mirrors); }
fragment float4 lod_rt_near_fs(RtFar in [[stage_in]], bool front [[front_facing]], RT_FAR, constant uint2 *mask [[buffer(13)]]) {
    float2 out = in.normal.xz * 0.02;           // as lod_near_fs
    if (full(in.place - out, mask) && (!front || full(in.place + out, mask))) discard_fragment();
    return lod_rt_color(in, u, r, air, f, sky, mirrors);
}
