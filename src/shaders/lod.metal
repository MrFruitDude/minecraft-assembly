// Distant terrain (lod.s, docs/LOD.md). A library of its own, compiled when it is first switched on.
#include <metal_stdlib>
using namespace metal;

struct Quad { uint at; short y0, y1; uchar4 color; };                   // LQ of lod.inc
struct Tile { packed_float3 origin; float cell; };                      // its first block seen from the camera, blocks a cell
struct Far {                                                            // FC of lod.s
    float4x4 viewproj;
    float4 fog;
    float4 fogk;            // k and o of the air's fog, then of the distance
    float4 water;           // share of the water's colour, sea level, what its surface lies lower, shade of a top
    float2 corner;          // the camera in blocks from the corner of the mask
    float2 eye;             // how high the camera is; 1 = it is the frame's. For rtlod.metal, as the last two
    uchar4 sky[16];         // the light map by sky light, without light of blocks
    int2 base;              // the camera's block x and z, rounded down to a multiple of 128; how far it is from there
    float2 part;
};
struct Out {
    float4 clip [[position]];
    float3 light;
    float2 fogd;
    float2 place;           // blocks from the corner of the mask
    float2 normal [[flat]]; // of a side, a little way
    float deep;             // of a dry side: blocks below the sea
};

// The corners of a face, counter-clockwise from outside: along the ground, up
constant uchar2 flat_corner[4] = { {0, 0}, {0, 1}, {1, 1}, {1, 0} };    // x, z
constant uchar2 rising[4] = { {0, 0}, {1, 0}, {1, 1}, {0, 1} };         // west and south: along first
constant uchar2 falling[4] = { {0, 0}, {0, 1}, {1, 1}, {1, 0} };        // east and north: up first
constant uchar order[6] = { 0, 1, 2, 2, 3, 0 };

vertex Out lod_vs(uint vid [[vertex_id]], uint tile [[instance_id]], const device Quad *quads [[buffer(10)]],
                  const device Tile *tiles [[buffer(11)]], constant Far &f [[buffer(12)]]) {
    const device Quad &q = quads[vid / 6];
    const device Tile &t = tiles[tile];
    uint corner = order[vid % 6], face = q.at >> 20 & 7;
    float2 at = float2(q.at & 31, q.at >> 5 & 31), size = float2(q.at >> 10 & 31, q.at >> 15 & 31);
    float2 xz;
    float y;
    float2 normal = 0;
    if (face == 0) {
        xz = at + float2(flat_corner[corner]) * size;
        y = q.y1;
    } else {
        uchar2 c = face == 1 || face == 4 ? rising[corner] : falling[corner];
        // west and north lie on the cell's first edge, east and south on the last
        xz = face <= 2 ? float2(at.x + float(face == 2), at.y + c.x * size.y) : float2(at.x + c.x * size.x, at.y + float(face == 4));
        y = c.y ? q.y1 : q.y0;
        normal = face == 1 ? float2(-1, 0) : face == 2 ? float2(1, 0) : face == 3 ? float2(0, -1) : float2(0, 1);
    }
    // Water over a floor, as near water is blended over it. The sides of such a cell are only seen through the water of full
    // chunks at their edge, as if the floor went on: so they look like it
    bool wet = q.color.a < 32;
    if (wet && y == q.y1) y -= f.water.z;
    float3 p = float3(t.origin) + float3(xz.x * t.cell, y, xz.y * t.cell);
    Out o;
    o.clip = f.viewproj * float4(p, 1);
    float3 color = float3(q.color.rgb) / 255, day = float3(f.sky[15].rgb) / 255;
    float shade = face == 0 || wet ? f.water.w : face <= 2 ? 0.51 : 0.68;   // 0.6 and 0.8, less what the corners
    // of steps keep off: measured against real slopes
    if (wet) {
        float3 floor_light = float3(f.sky[q.color.a & 15].rgb) / 255;
        ushort c = as_type<ushort>(q.y0);
        color = face ? color * floor_light
                     : mix(float3(c >> 11, c >> 5 & 63, c & 31) / float3(31, 63, 31) * floor_light, color * day, f.water.x);
    } else {
        color *= day;
    }
    o.light = color * shade;
    o.deep = face && !wet ? f.water.y - y : 0;
    o.fogd = float2(length(p), max(length(p.xz), abs(p.y)));
    o.clip.z *= 0.9999;     // behind the same face of a full chunk
    o.place = p.xz + f.corner;
    o.normal = normal * 0.02;
    return o;
}

static float4 lod_color(Out in, constant Far &f) {
    float2 v = saturate(in.fogd * f.fogk.xz + f.fogk.yw);
    if (in.deep > 0) in.light *= float3(f.sky[uint(max(15 - in.deep, 0.0))].rgb) / max(float3(f.sky[15].rgb), 1);
    return float4(mix(in.light, f.fog.rgb, max(v.x, v.y)), 1);
}

fragment float4 lod_fs(Out in [[stage_in]], constant Far &f [[buffer(12)]]) { return lod_color(in, f); }

// Where a full chunk is drawn, this one is not. mask: 64 rows of 64 chunks, a bit each
static bool full(float2 place, constant uint2 *mask) {
    int2 c = int2(floor(place / 16));
    return all(c >= 0) && all(c < 64) && (mask[c.y][c.x >> 5] >> (c.x & 31) & 1);
}
// But a full chunk has no faces towards a chunk that is loaded and not drawn: this one's stand in for them
fragment float4 lod_near_fs(Out in [[stage_in]], bool front [[front_facing]], constant Far &f [[buffer(12)]],
                            constant uint2 *mask [[buffer(13)]]) {
    if (full(in.place - in.normal, mask) && (!front || full(in.place + in.normal, mask))) discard_fragment();
    return lod_color(in, f);
}
