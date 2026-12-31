// The Nether wormhole (src/wormhole.s). The metric is the one of James, von Tunzelmann, Franklin and Thorne, arXiv 1502.03809,
// equations 1, 5 and 7:  ds^2 = dl^2 + r(l)^2 dOmega^2,  r = rho for |l| <= a,  outside
// r = rho + M (x atan x - ln(1 + x^2) / 2) with x = 2 (|l| - a) / (pi M);  lensing width W = 1.42953 M.
// At r = rout it is joined to flat space: a mouth's surroundings are at r = their distance from its centre, so b = r sin(angle to the
// radius) is the same on both sides of the seam, and a ray that only touches the seam is not bent. M = 0: a cylinder on two flat spaces.
//
// Both worlds share the angles. n is a point's direction from the centre in the world where l > 0. Within the wormhole a ray's direction d has
// d.n = dl/ds. One that has left goes outwards on either side: WhHit.d has d.n > 0. The matrix of _whg_matrix, which has determinant -1, makes
// both n and that d into the far world's.
// test/t_wormhole.mm compares whg_outside and whg_trace with a solver of its own.
#include <metal_stdlib>
using namespace metal;

struct WhGeo {
    float rho, a, M, rout;      // throat radius, half its length, M, where flat space begins
    float S;                    // |l| - a at rout
    float pad0, pad1, pad2;
};
struct WhHit {
    float4 n;                   // where it leaves; w: 0 on the side with l > 0, 1 on the other, 2 unresolved, 3 never came near
    float4 d;                   // which way, outwards; w: the angle it has gone round the centre
};

static float whg_log1p(float z) {
    if (abs(z) > 0.5) return log(1 + z);
    float t = z / (2 + z), q = t * t;
    return 2 * t * (1 + q * (1.0 / 3 + q * (1.0 / 5 + q * (1.0 / 7 + q * (1.0 / 9 + q * (1.0 / 11))))));
}
// g = x atan x - ln(1 + x^2) / 2, whose derivative is atan x
static float whg_g(float x) {
    float q = x * x;
    if (x < 0.5)
        return q * (1.0 / 2 - q * (1.0 / 12 - q * (1.0 / 30 - q * (1.0 / 56 - q * (1.0 / 90 - q * (1.0 / 132 - q * (1.0 / 182)))))));
    return x * atan(x) - 0.5 * log(1 + q);
}
// g(t + e) - g(t) without the difference of two nearly equal numbers
static float whg_dg(float t, float e) {
    float x = t + e;
    return e * atan(x) + t * atan(e / (1 + x * t)) - 0.5 * whg_log1p(e * (x + t) / (1 + t * t));
}
constant float whg_x[8] = { 0.0950125098, 0.2816035508, 0.4580167777, 0.6178762444, 0.7554044084, 0.8656312024, 0.9445750231, 0.9894009350 };
constant float whg_w[8] = { 0.1894506105, 0.1826034150, 0.1691565194, 0.1495959888, 0.1246289713, 0.0951585117, 0.0622535239, 0.0271524594 };

// The angle between |l| - a = 0 and s for a ray that crosses the throat, e = rho - b > 0. sinh takes the peak at the throat away
static float whg_cross(constant WhGeo &g, float b, float e, float s) {
    if (s <= 0) return 0;
    float c = 2 / (M_PI_F * g.M), x1 = c * s, w = sqrt(2 * e / g.M);
    float U = asinh(x1 / w), sum = 0;
    for (int part = 0; part < 2; part++)
        for (int i = 0; i < 16; i++) {
            float q = i < 8 ? whg_x[i] : -whg_x[i - 8], k = whg_w[i & 7];
            float u = U * 0.25 * (1 + q + 2 * part), x = w * sinh(u);
            float h = g.M * whg_g(x), r = g.rho + h;
            sum += k * b * w * cosh(u) / (r * sqrt((e + h) * (r + b)));
        }
    return sum * U * 0.25 / c;
}
// The angle between the turning point x = t, where r = b, and s >= the turning point. cosh takes the root there away
static float whg_turn(constant WhGeo &g, float b, float t, float s) {
    float c = 2 / (M_PI_F * g.M), x1 = c * s;
    if (x1 <= t) return 0;
    float v = (x1 - t) / t, U = whg_log1p(v + sqrt(v * (v + 2))), sum = 0;     // acosh(1 + v)
    for (int part = 0; part < 2; part++)
        for (int i = 0; i < 16; i++) {
            float q = i < 8 ? whg_x[i] : -whg_x[i - 8], k = whg_w[i & 7];
            float u = U * 0.25 * (1 + q + 2 * part), sh = sinh(0.5 * u), e = 2 * t * sh * sh;
            float h = g.M * whg_dg(t, e), r = b + h;
            sum += k * b * t * sinh(u) / (r * sqrt(h * (r + b)));
        }
    return sum * U * 0.25 / c;
}
// From l with dl/ds of the sign of dl and impact parameter b until it leaves: x the angle, y where to as WhHit.n.w
static float2 whg_core(constant WhGeo &g, float l, float dl, float b) {
    float e = g.rho - b;
    if (abs(e) < 4e-7 * g.rho) return float2(0, 2);             // the orbit that never leaves, as near as a float knows
    float s = max(abs(l) - g.a, 0.0), side = l < 0 ? 1 : 0;
    if (e > 0) {
        float to = dl < 0 ? -g.a : g.a;                         // through the throat's part ahead, analytic
        float in = clamp(l, -g.a, g.a);
        float phi = abs(to - in) * b / (g.rho * sqrt(e * (g.rho + b)));
        if (g.M > 0) {
            float far = whg_cross(g, b, e, g.S), here = s > 0 ? whg_cross(g, b, e, s) : 0;
            phi += (l * dl > 0) ? far - here : far + here;
        }
        return float2(phi, dl < 0 ? 1 : 0);
    }
    if (g.M <= 0) return float2(0, side);
    float want = -e / g.M, t = want < 1 ? sqrt(2 * want) : want;        // g(t) = want
    for (int i = 0; i < 6; i++) t = max(t - (whg_g(t) - want) / atan(t), 1e-12);
    float far = whg_turn(g, b, t, g.S), here = whg_turn(g, b, t, s);
    return float2(l * dl > 0 ? far - here : far + here, side);
}
static WhHit whg_out(constant WhGeo &g, float2 c, float3 n, float3 t, float b) {
    WhHit h;
    float cs = cos(c.x), sn = sin(c.x), q = min(b / g.rout, 1.0);
    float3 n1 = cs * n + sn * t, t1 = cs * t - sn * n;
    h.n = float4(n1, c.y);
    h.d = float4(sqrt((1 - q) * (1 + q)) * n1 + q * t1, c.x);
    return h;
}
// From within the wormhole: l, the direction n, the way d with d.n = dl/ds
WhHit whg_trace(constant WhGeo &g, float l, float3 n, float3 d) {
    float dl = dot(d, n), s = max(abs(l) - g.a, 0.0);
    float3 t = d - dl * n;
    float q = length(t), r = g.M > 0 ? g.rho + g.M * whg_g(2 * s / (M_PI_F * g.M)) : g.rho;
    return whg_out(g, whg_core(g, l, dl, r * q), n, q > 0 ? t / q : float3(0), r * q);
}
// From p, relative to the mouth's centre and at least rout away, in the world where l > 0
WhHit whg_outside(constant WhGeo &g, float3 p, float3 d) {
    WhHit h;
    float3 m = cross(p, d);
    float b = length(m), along = dot(p, d);
    if (b >= g.rout || along >= 0) { h.n = float4(0, 0, 0, 3); h.d = float4(d, 0); return h; }
    float root = sqrt((g.rout - b) * (g.rout + b));
    float3 foot = p - along * d;                                // the point nearest to the centre
    float3 n = (foot - root * d) / g.rout;
    float3 t = b > 0 ? (d * b + foot * (root / b)) / g.rout : float3(0);
    return whg_out(g, whg_core(g, g.a + g.S, -1, b), n, t, b);
}

// ---------------------------------------------------------------- the picture
// From here on lengths are in throat radii and the space is the whole metric, without rout. A ray stays in one plane through the centre, so
// it is an angle over r. With b its impact parameter, on either side of its point nearest to the centre (b > 1) or of the throat (b < 1),
//   angle = A(r) + E(b, r),   A = acos(b / r) the straight line's,   E = integral of (dl/dr - 1) b / (r sqrt(r^2 - b^2)) dr from max(b, 1).
// E depends on nothing but M: a table of it, made once, gives the bent ray itself at every r and not only where it goes in the end.
// Rows: log2 |b - 1| from -20 up, WHT_OCT an octave, first those with b < 1. Columns: asinh(x / s) / asinh(1 / s), x = sqrt(1 - m^2 / r^2),
// s = sqrt|b^2 - 1| / m, m = max(b, 1): in both E is nearly straight, also where it grows without end at b = 1.
constant int WHT_OCT = 8, WHT_COLS = 65, WHT_IN = 20 * 8 + 1, WHT_OUT = 25 * 8 + 1;       // WT_FLOATS in wormhole.inc: 65 * (161 + 201)
constant float WH_END = 1e9;                    // as good as infinity, which the compiler takes for impossible
constant float WH_FADE0 = 8, WH_FADE1 = 16;     // from here to there in b the bend goes over into none

struct WhLight { float face[18], now[2]; };     // WL_*: with rays what is drawn is exposed, as bright or dark as it is about him, and the faces are not all of one time
struct WhMouth {                // WM_* in src/inc/wormhole.inc
    float4x4 viewproj;          // of the camera, which is at 0
    float4 centre;              // of the mouth from the camera, blocks; w: how much of the bend is drawn, 0 to 1
    WhGeo g;                    // rho in blocks, a and M in rho
    float4 m[3];                // columns: shared angles to the far world
    float4x4 invvp;
    float4 far, own;            // the cube maps: near plane, far plane, 1 there is one
    float4 at;                  // who is within the throat: the camera's n, and in w its l in radii, a at this end. 0 for one outside
    const device WhLight *light;        // 0 without rays
    uint half_, other;          // which six faces are those of the own side, and which those over there
    float4 farat, ownat;        // from where the cube maps are drawn, in radii from the centres: close to an end from where his eyes are (Lmove)
};

// dE/dx, x as above
static float whe_rate(float M, float b, float x) {
    float m = max(b, 1.0), c = sqrt(max((1 - x) * (1 + x), 1e-14)), r = m / c;
    float want = ((m - 1) + m * x * x / (c * (1 + c))) / M;     // g(X) = (r - 1) / M
    float X = want < 1 ? sqrt(2 * want) : 2 / M_PI_F * (want + 1 + log(want + 1));
    for (int i = 0; i < 5; i++) X = max(X - (whg_g(X) - want) / atan(X), 1e-12);
    float q = X < 1 ? 1 - 2 / M_PI_F * atan(X) : 2 / M_PI_F * atan(1 / X);
    float t = m * x / c, side = b < 1 ? t / sqrt(t * t + (1 - b) * (1 + b)) : 1;
    return q / (1 - q) * r * b / (m * m) * side;
}
kernel void wormhole_table(constant WhGeo &g [[buffer(0)]], device float *out [[buffer(1)]], uint row [[thread_position_in_grid]]) {
    bool in = int(row) < WHT_IN;
    float e = exp2(float(in ? row : row - WHT_IN) / WHT_OCT - 20), b = in ? 1 - e : 1 + e, m = max(b, 1.0);
    float s = sqrt(e * (1 + b)) / m, U = asinh(1 / s), sum = 0;
    out[row * WHT_COLS] = 0;
    for (int c = 1; c < WHT_COLS; c++) {
        if (g.M > 0) for (int i = 0; i < 16; i++) {
            float q = i < 8 ? whg_x[i] : -whg_x[i - 8], u = U * (c - 0.5 + 0.5 * q) / (WHT_COLS - 1);
            sum += whg_w[i & 7] * 0.5 * U / (WHT_COLS - 1) * s * cosh(u) * whe_rate(g.M, b, min(s * sinh(u), 1.0));
        }
        out[row * WHT_COLS + c] = sum;
    }
}
// E(b, r); r WH_END for the end
static float whe(const device float *tab, float b, float r) {
    float e = max(abs(b - 1), 1e-6), m = max(b, 1.0), x = sqrt(max((1 - m / r) * (1 + m / r), 0.0)), s = sqrt(e * (1 + b)) / m;
    float v = clamp(asinh(x / s) / asinh(1 / s), 0.0, 1.0) * (WHT_COLS - 1), y = clamp((log2(e) + 20) * WHT_OCT, 0.0, float((b < 1 ? WHT_IN : WHT_OUT) - 1));
    int c = min(int(v), WHT_COLS - 2), w = min(int(y), (b < 1 ? WHT_IN : WHT_OUT) - 2);
    const device float *p = tab + (w + (b < 1 ? 0 : WHT_IN)) * WHT_COLS + c;
    return mix(mix(p[0], p[1], v - c), mix(p[WHT_COLS], p[WHT_COLS + 1], v - c), y - w);
}
// The straight line's angle from where a leg begins
static float whe_line(float b, float r) {
    float A = atan2(sqrt(max((r - b) * (r + b), 0.0)), b);
    return b < 1 ? A - atan2(sqrt((1 - b) * (1 + b)), b) : A;
}

static float3 wh_eye(constant WhMouth &u) { return u.invvp[2].xyz / u.invvp[2].w; }     // the point with w 0
static bool wh_is_in(constant WhMouth &u) { return dot(u.at.xyz, u.at.xyz) > 0.5; }
// The camera's distance from the centre, 1 within. Walking may sway it out of the throat's end before he himself is out: then its l is more than a
static float wh_dist(constant WhMouth &u) { return wh_is_in(u) ? 1 + max(u.at.w - u.g.a, 0.0) : max(length(wh_eye(u) - u.centre.xyz) / u.g.rho, 1.0); }

// ---- the bent path of a pixel. The straight ray, seen from the mouth's centre, is foot b + d x: nearest at x = 0, the camera at x = -mid. The
// bent one is at the same r at the same x, but turned about the centre by an angle of its own, T = E(b, D) + E(b, r), minus instead of plus for
// x < 0. That depends on b and x only as long as the camera is at the distance D: a picture of T, made for each frame, makes a step cheap.
// Rows as in the table. Columns: x / (|x| + 1) from -1 to 1
constant int WHT_PATH = 64;
kernel void wormhole_paths(constant WhMouth &u [[buffer(0)]], const device float *tab [[buffer(1)]], texture2d<float, access::write> out [[texture(0)]],
                           uint2 at [[thread_position_in_grid]]) {
    bool in = int(at.y) < WHT_IN;
    float e = exp2(float(in ? at.y : at.y - WHT_IN) / WHT_OCT - 20), b = in ? 1 - e : 1 + e, m = max(b, 1.0);
    float D = wh_dist(u), y = 2 * float(at.x) / (WHT_PATH - 1) - 1;
    float r = abs(y) > 0.9999 ? WH_END : max(length(float2(b, y / (1 - abs(y)))), m);
    out.write(whe(tab, b, max(D, m)) + (y < 0 ? -1 : 1) * whe(tab, b, r), at);
}
static float wh_row(float b) { return ((b < 1 ? 0 : WHT_IN) + 0.5 + clamp((log2(max(abs(b - 1), 1e-6)) + 20) * WHT_OCT, 0.0, float((b < 1 ? WHT_IN : WHT_OUT) - 1))) / (WHT_IN + WHT_OUT); }
static float wh_turned(texture2d<float> paths, float row, float y) {            // y the column's -1 to 1
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    return paths.sample(s, float2((y * 0.5 + 0.5) * (1 - 1.0 / WHT_PATH) + 0.5 / WHT_PATH, row), level(0)).r;
}

// What of a ray is the same for all of a pixel's: its plane. A pixel's rays differ in the angle to the axis only
struct WhView {
    float3 eye;                 // the camera is not quite at 0 while he walks: the view sways
    float3 n, t;                // towards the camera from the centre, across. Angles count from n to t
    float D;                    // the camera's distance, 1 within the ball
    float l;                    // where he is in the throat: a at its end here and everywhere outside, -a at the other. Then the camera's
                                // place in the world is on the ball, at n: src/whway.s moves him
    float turn;                 // the angle between the way to the centre and the pixel's
    float part;                 // centre.w
};
struct WhPath {
    float b, w, mid, row;       // w: how much of the bend is drawn
    float less;                 // out: 2 E(b, D), the way from the nearest point to the camera is not gone
    float3 foot, d;             // through: of the leg on the far side
    float more;                 // what the throat turns
    bool out, through;          // out: it only goes away. through: to the far side
};
static WhView whv(constant WhMouth &u, float3 d) {
    WhView v;
    v.eye = wh_eye(u);
    float3 p = (v.eye - u.centre.xyz) / u.g.rho;
    v.D = wh_dist(u); v.n = normalize(p); v.l = u.g.a;
    if (wh_is_in(u)) { v.n = u.at.xyz; v.l = min(u.at.w, u.g.a); }
    float3 m = cross(v.n, d);
    float b = length(m);
    float3 k = b > 1e-6 ? m / b : normalize(cross(v.n, abs(v.n.y) < 0.9 ? float3(0, 1, 0) : float3(1, 0, 0)));
    v.t = cross(k, v.n);
    v.turn = atan2(b, -dot(v.n, d)); v.part = u.centre.w;
    return v;
}
// How much of the bend is drawn: all of it near the mouth, none beyond WH_FADE1 radii, and none for one who turns his back to it
static float wh_share(WhView v, float turn, float b) {
    float back = v.D < 2 ? 1 : 1 - smoothstep(M_PI_2_F, 1.95, turn) * saturate(v.D - 2);
    return (1 - smoothstep(WH_FADE0, WH_FADE1, b)) * back * v.part;
}
// What the part of the throat turns that the ray has before it. From outside that is all of it, or nothing for one that stays on this side
static float wh_throat(constant WhMouth &u, WhView v, float b, bool through) {
    return (through ? u.g.a + v.l : u.g.a - v.l) * b / sqrt(max((1 - b) * (1 + b), 1e-12));
}
// The angles, to either side of the ball's edge, at which a ray still knows where it goes
static float wh_in(WhView v) { return asin(min(1 / v.D, 1.0) * (1 - 1e-6)); }
static float wh_out(WhView v) { return v.D > 1 ? asin(min(1 / v.D * (1 + 1e-6), 1.0)) : M_PI_F - wh_in(v); }
static WhPath whp(constant WhMouth &u, texture2d<float> paths, WhView v, float turn) {
    WhPath h;
    float c, s = sincos(turn, c);
    h.b = v.D * s; h.mid = v.D * c; h.out = c <= 0; h.through = !h.out && h.b < 1;
    h.w = wh_share(v, turn, h.b); h.row = wh_row(h.b);
    h.less = h.out ? 2 * wh_turned(paths, h.row, 0) : 0;
    h.foot = s * v.n + c * v.t; h.d = s * v.t - c * v.n; h.more = h.out ? wh_throat(u, v, h.b, false) : 0;
    if (h.through) {            // it leaves where it has come in, but outwards: its new foot is the old one turned back by 2 acos b
        float q = 2 * h.b * h.b - 1, z = 2 * h.b * sqrt((1 - h.b) * (1 + h.b));
        float3 f = q * h.foot - z * h.d; h.d = q * h.d + z * h.foot; h.foot = f;
        h.more = wh_throat(u, v, h.b, true);
    }
    return h;
}
// The way it goes in the end, as an angle. Only differences count, and only between rays of one kind
static float wh_end(constant WhMouth &u, texture2d<float> paths, WhView v, float turn) {
    float b = v.D * sin(turn), row = wh_row(b), T = wh_turned(paths, row, 1);
    bool out = turn >= M_PI_2_F;
    if (out) T -= 2 * wh_turned(paths, row, 0);
    return wh_share(v, turn, b) * T - turn + (out ? wh_throat(u, v, b, false) : b < 1 ? wh_throat(u, v, b, true) - 2 * acos(b) : 0);
}

// ---- a cube map around a mouth with the distance of what it shows, and a ray that comes out of that mouth
static float wh_far(depthcube<float> z, float4 planes, float3 d, bool fine) {  // 1 / blocks from the centre along d, which has length 1. 0: the sky
    constexpr sampler s(filter::nearest);
    float3 a = abs(d);
    float top = max(max(a.x, a.y), a.z), q = 0, least = 0, most = 1;
    if (fine) {
        // Depth is straight across a flat face of a block, so between texels it may be interpolated, but not over an edge
        float2 c = top == a.x ? float2(d.x > 0 ? -d.z : d.z, -d.y) : top == a.y ? float2(d.x, d.y > 0 ? d.z : -d.z) : float2(d.z > 0 ? d.x : -d.x, -d.y);
        float2 p = (c / top * 0.5 + 0.5) * z.get_width() - 0.5, low = floor(p), f = p - low;
        if (all(low >= 0) && all(low < z.get_width() - 1)) {
            float2 k = (low + 1) / z.get_width() * 2 - 1;   // their common corner: the hardware's own rounding might take others
            float4 g = z.gather(s, top == a.x ? float3(sign(d.x), -k.y, d.x > 0 ? -k.x : k.x) : top == a.y ? float3(k.x, sign(d.y), d.y > 0 ? k.y : -k.y)
                                                                                             : float3(d.z > 0 ? k.x : -k.x, -k.y, sign(d.z)));
            least = min(min(g.x, g.y), min(g.z, g.w)); most = max(max(g.x, g.y), max(g.z, g.w));
            q = mix(mix(g.w, g.z, f.x), mix(g.x, g.y, f.x), f.y);
        }
    }
    if (most - least >= 0.3 * most) q = z.sample(s, d, level(0));
    return q <= 0 ? 0 : (q * (planes.y - planes.x) + planes.x) / (planes.x * planes.y) * top;
}
// The direction from the centre at r = near / v, v from 1 to 0
static float3 wh_leg(texture2d<float> paths, WhPath h, float near, float v) {
    float c = h.b * v / near, x = sqrt(max(near * near - h.b * h.b * v * v, 0.0));
    float cs, sn = sincos(h.more + h.w * (wh_turned(paths, h.row, x / (x + v)) - h.less), cs), s = sqrt(max(1 - c * c, 0.0));
    return (cs * c - sn * s) * h.foot + (sn * c + cs * s) * h.d;
}
// The same from where the map is drawn, in the map's own directions. In w how near that place is to it, 1 / blocks
struct WhFrom { float3x3 m; float3 at; float near, rho; bool moved; };
static float4 wh_seen(texture2d<float> paths, WhPath h, thread const WhFrom &f, float v) {
    float3 a = f.m * wh_leg(paths, h, f.near, v);
    if (!f.moved) return float4(a, v / (f.near * f.rho));
    float3 p = a * f.near - f.at * v;
    float L = max(length(p), 1e-6);
    return float4(p / L, v / (L * f.rho));
}
// m: from the shared angles to that world. step: the angle between this ray and the next, both ways, for the mip level
// The colour there with today's exposure
constant float WH_CODE = 1 / 2.2;       // rt_enc of rtworld.metal
static float3 wh_look(constant WhMouth &u, texturecube<float> c, sampler s, float3 d, gradientcube g, bool own) {
    float3 seen = c.sample(s, d, g).rgb;
    if (!u.light) return seen;
    float3 a = abs(d);
    uint f = a.x >= max(a.y, a.z) ? (d.x > 0 ? 0 : 1) : a.y >= a.z ? (d.y > 0 ? 2 : 3) : (d.z > 0 ? 4 : 5), k = own ? u.half_ : u.other;
    float then = u.light->face[k * 6 + f], now = u.light->now[own ? 0 : 1];
    return then > 0 && now > 0 ? seen * pow(now / then, WH_CODE) : seen;
}
// The colour, and in w 1 unless the mouth's centre does not see that place
static float4 wh_cube(constant WhMouth &u, texture2d<float> paths, WhView w, WhPath h, float3x3 m, texturecube<float> c, depthcube<float> z,
                      float4 planes, float2 step, bool mine) {
    constexpr sampler s(filter::linear, mip_filter::linear, max_anisotropy(8));
    // Where the bent ray itself meets what the map shows: a plain direction would be right for the sky only. In 1 / r a flat face is about
    // straight, so the regula falsi finds it at once
    float near = h.out ? w.D : max(h.b, 1.0), per = 1 / (near * u.g.rho);
    float3 end = wh_leg(paths, h, near, 0), d = m * end;
    // A long throat turns its outermost rays by whole circles from one pixel to the next. They show the mean of all that lies on that circle,
    // whichever way the pixel's own middle happens to point: else it would sparkle as soon as he moves
    float all = smoothstep(0.8, 2.4, step.x);
    float3 ring = 0;
    if (all > 0) {
        float3 q = cross(h.foot, h.d);
        for (int i = 0; i < 8; i++) {
            float cs, sn = sincos(i * M_PI_F / 4, cs);
            float3 a = cs * h.foot + sn * h.d;
            ring += wh_look(u, c, s, m * a, gradientcube(m * cross(q, a) * (M_PI_F / 4), m * q * clamp(step.y, 0.1, 1.0)), mine) / 8;
        }
        if (all >= 1) return float4(ring, 1);
    }
    bool behind = false;
    float wide = 1;             // how much larger what he sees is from there than from the centre
    if (planes.z > 0) {
        WhFrom o{ m, (mine ? u.ownat : u.farat).xyz, near, u.g.rho, false };
        o.moved = dot(o.at, o.at) > 0;
        float3 from = wh_leg(paths, h, near, 1);
        // What is thinner than a step may be missed. The nearer he is to the ball, the larger is what stands close to it over there
        // Where a ray stands for several degrees, in the thin rings of a long throat, a coarse search is as good
        float fine = (h.through ? 1 + saturate(2 - w.D) : 0.6) * (1 - 0.7 * smoothstep(0.03, 0.12, step.x)), exact = max(1.5e-3, 0.1 * min(step.x, 0.4));
        int N = int(clamp(ceil(length(end - from) * 7 * fine), 1.0, 12 * fine));
        float4 p = wh_seen(paths, h, o, 1);
        float lo = 1, plo = p.w, glo = wh_far(z, planes, p.xyz, false) - p.w;
        int i = 1;
        while (i <= N) {
            // First the next place that is behind something, then what is done there: as in wh_scene
            float hi = 0, ghi = 0, zhi = 0; bool met = false;
            for (; i <= N && !met; i++) {
                float v = i == N ? 0 : 1 - float(i) / N;
                p = wh_seen(paths, h, o, v);
                float f = wh_far(z, planes, p.xyz, false), g = f - p.w;
                if (g <= 0) {
                    if (behind) d = m * end, behind = false, wide = 1;      // out again on the other side of it
                    lo = v; glo = g; plo = p.w;
                } else if (!behind) hi = v, ghi = g, zhi = f, met = true;
            }
            if (!met) break;
            float g = ghi;
            for (int j = 0; j < 4; j++) {
                float at = j == 2 ? 0.5 * (lo + hi) : lo + (hi - lo) * clamp(glo / (glo - ghi), 0.02, 0.98);
                p = wh_seen(paths, h, o, at);
                float f = wh_far(z, planes, p.xyz, true); g = f - p.w;
                if (g <= 0) lo = at, glo = g, plo = p.w; else hi = at, ghi = g, zhi = f;
                if (abs(g) < exact * p.w) break;
            }
            // Met between lo and hi, or it only hides the ray?
            if (abs(g) < exact * p.w || zhi <= plo * 1.004 + 0.03 * plo * plo) { d = p.xyz; if (o.moved) wide = p.w / (per * 0.5 * (lo + hi)); break; }
            for (int j = 0; j < 4; j++) {
                float at = 0.5 * (lo + hi);
                p = wh_seen(paths, h, o, at);
                if (wh_far(z, planes, p.xyz, true) <= p.w) lo = at; else hi = at;
            }
            // It went behind something, as seen from there. If nothing else is met, what is seen beside that thing stands in
            float3 a = wh_seen(paths, h, o, lo).xyz, way = a - wh_seen(paths, h, o, hi).xyz;
            behind = true; d = normalize(a + way / max(length(way), 1e-6) * (0.005 + min(step.x, 0.1)));
        }
    }
    float3 k = m * cross(h.foot, h.d);
    step = min(step * clamp(wide, 0.25, 8.0), 1.0);
    return float4(mix(wh_look(u, c, s, d, gradientcube(cross(k, d) * step.x, k * step.y), mine), ring, all), !behind);
}

// ---- the own side: what the camera has drawn already
struct WhScene { float3 colour; bool hit, beside; };      // hit: it is on the screen, and not hidden there. beside: hidden, this is next to it
// Clip space has w = the distance ahead and z = y - x w: from a depth z / w that distance is y / (depth + x)
static float2 wh_lens(constant WhMouth &u, float3 eye) {
    float3 z = float3(u.viewproj[0].z, u.viewproj[1].z, u.viewproj[2].z), w = float3(u.viewproj[0].w, u.viewproj[1].w, u.viewproj[2].w);
    return float2(length(z) / length(w), dot(z, eye) + u.viewproj[3].z);
}
static float3 wh_sharp(texture2d<float> t, float2 at, bool even) {                // Catmull and Rom's, so that a shift by half a pixel does not blur
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    if (!even) return t.read(uint2(at)).rgb;                            // nothing of what is beside the edge
    float2 size = float2(t.get_width(), t.get_height()), c = floor(at - 0.5) + 0.5, f = at - c;
    float2 w0 = f * (-0.5 + f * (1 - 0.5 * f)), w1 = 1 + f * f * (-2.5 + 1.5 * f), w2 = f * (0.5 + f * (2 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
    float2 w = w1 + w2, p0 = (c - 1) / size, p1 = (c + w2 / w) / size, p3 = (c + 2) / size;
    float3 o = t.sample(s, float2(p1.x, p0.y), level(0)).rgb * (w.x * w0.y) + t.sample(s, float2(p0.x, p1.y), level(0)).rgb * (w0.x * w.y)
             + t.sample(s, p1, level(0)).rgb * (w.x * w.y) + t.sample(s, float2(p3.x, p1.y), level(0)).rgb * (w3.x * w.y)
             + t.sample(s, float2(p1.x, p3.y), level(0)).rgb * (w.x * w3.y);
    // Within what the four pixels around it are: a dark thing two pixels away would else leave a bright line in the sky
    uint2 a = uint2(max(c - 0.5, 0.0)), z = min(a + 1, uint2(size) - 1);
    float3 p = t.read(a).rgb, q = t.read(uint2(z.x, a.y)).rgb, r = t.read(uint2(a.x, z.y)).rgb, y = t.read(z).rgb;
    return clamp(o / (w.x * w0.y + w0.x * w.y + w.x * w.y + w3.x * w.y + w.x * w3.y), min(min(p, q), min(r, y)), max(max(p, q), max(r, y)));
}
struct WhTrack { float4 c0, cs, sn, inf, tinf; };       // the bent ray in clip space, times v = 1 / the way gone on the straight one
struct WhSpot { float2 at; float z, want; bool on, near, even; };       // pixels; depth there and of the ray; on the screen, no edge there
static WhTrack wh_track(constant WhMouth &u, WhPath h) {
    float4x4 m = u.viewproj;
    float4 F = m * float4(h.foot, 0) * u.g.rho, S = m * float4(h.d, 0) * u.g.rho;
    return { m * float4(u.centre.xyz, 1), h.b * F - h.mid * S, h.b * S + h.mid * F, S, -F };
}
static WhSpot wh_spot(texture2d<float> paths, WhPath h, thread const WhTrack &k, depth2d<float> z, float v, bool fine) {
    float x = 1 - h.mid * v, cs, sn = sincos(h.more + h.w * (wh_turned(paths, h.row, x / (abs(x) + v)) - h.less), cs);
    float4 c = v * (k.c0 + cs * k.cs + sn * k.sn) + cs * k.inf + sn * k.tinf;
    float2 size = float2(z.get_width(), z.get_height());
    WhSpot o;
    o.at = (c.xy / c.w * float2(0.5, -0.5) + 0.5) * size;
    // A ray of the picture's edge starts a little outside: the angle he sees is not the one these places have for the camera, whose space is
    // bent. What the edge shows stands in, for the way, and for the end if that is as good as there
    float2 in = clamp(o.at, 0.5, size - 0.5);
    float off = max(abs(o.at.x - in.x), abs(o.at.y - in.y)) / size.x;
    o.on = c.w > 0 && off < 0.03; o.near = off < 0.005;
    o.at = in; o.z = 0; o.even = false; o.want = max(c.z / c.w, 0.0);
    if (!o.on) return o;
    if (fine) {                 // straight across a flat face here too, and not to be mixed over an edge
        constexpr sampler s(filter::nearest, address::clamp_to_edge);
        float2 low = floor(o.at - 0.5), f = o.at - 0.5 - low;
        float4 g = z.gather(s, (low + 1) / size);           // at their common corner: the hardware's own rounding might take others
        float least = min(min(g.x, g.y), min(g.z, g.w)), most = max(max(g.x, g.y), max(g.z, g.w));
        o.even = most - least <= 0.3 * most;
        if (o.even) { o.z = mix(mix(g.w, g.z, f.x), mix(g.x, g.y, f.x), f.y); return o; }
    }
    o.z = z.read(uint2(o.at));
    return o;
}
static WhScene wh_scene(constant WhMouth &u, texture2d<float> paths, WhPath h, float2 lens, texture2d<float> t, depth2d<float> z) {
    WhScene o{ float3(0), false, false };
    WhTrack k = wh_track(u, h);
    // 1 / way is straight on the screen, and beyond the mouth so is the bend: even steps. Before it there is little bend and two are enough
    float one = 1 / max(h.mid, 0.5), lo = 4 * one, glo;
    WhSpot last = wh_spot(paths, h, k, z, 0, true), a = wh_spot(paths, h, k, z, lo, false);
    if (!a.on) return o;
    // What is thinner than a step may be missed
    int n = last.on ? int(clamp(length(last.at - a.at) / 8, 1.0, 20.0)) : 20;
    glo = a.z - a.want;
    if (glo > 0) { lo = 40 * one; a = wh_spot(paths, h, k, z, lo, false); glo = min(a.z - a.want, 0.0); }
    // First the place, then what is done there: the GPU does the rays of 32 pixels at once, and one that is busy within a loop holds up the rest
    float hi = 0; int i = 0;
    for (; i < n; i++) {
        float v = one * float(n - i) / n;
        a = wh_spot(paths, h, k, z, v, false);
        if (!a.on || a.z > a.want) { hi = v; break; }
        lo = v; glo = a.z - a.want;
    }
    if (i == n) a = last;
    if (!a.on) return o;
    float2 at = a.at;                                           // what is taken in the end, and whether it lies on one face
    bool even = a.even, got = i == n && a.z <= 0;               // the sky
    if (!got) {
        float ghi = a.z - a.want, zhi = a.z;
        for (int j = 0; j < 4; j++) {
            float m = j == 2 ? 0.5 * (lo + hi) : lo + (hi - lo) * clamp(glo / (glo - ghi), 0.02, 0.98);
            a = wh_spot(paths, h, k, z, m, true);
            got = a.even && abs(a.z - a.want) < 6e-4 * a.want;
            if (!a.on || got) break;
            if (a.z > a.want) hi = m, ghi = a.z - a.want, zhi = a.z; else lo = m, glo = a.z - a.want;
        }
        if (!a.on) return o;
        at = a.at; even = a.even;
        // Met between lo and hi? Else that thing only hides the ray
        if (!got && a.near) {
            float wlo = wh_spot(paths, h, k, z, lo, false).want;
            got = zhi <= wlo * 1.004 + 0.03 * zhi * zhi / lens.y;
            if (!got) {
                for (int j = 0; j < 4; j++) {
                    float m = 0.5 * (lo + hi);
                    WhSpot c = wh_spot(paths, h, k, z, m, false);
                    if (c.z > c.want) hi = m; else lo = m;
                }
                float2 b = wh_spot(paths, h, k, z, lo, false).at, way = b - wh_spot(paths, h, k, z, hi, false).at;
                at = clamp(b + way / max(length(way), 1e-3), 0.5, float2(z.get_width(), z.get_height()) - 0.5);
                even = false; o.beside = true;
            }
        }
    }
    o.hit = got && a.near;
    if (o.hit || o.beside) o.colour = wh_sharp(t, at, even);
    return o;
}

struct WhV { float4 at [[position]]; float3 way; };
vertex WhV mouth_vs(uint i [[vertex_id]], constant WhMouth &u [[buffer(6)]]) {
    const uint3 f[6] = { uint3(0,1,2), uint3(1,2,0), uint3(2,0,1), uint3(1,0,2), uint3(2,1,0), uint3(0,2,1) };
    const float2 q[6] = { float2(-1,-1), float2(1,-1), float2(1,1), float2(-1,-1), float2(1,1), float2(-1,1) };
    uint k = i / 6;
    float3 p;                   // a box around it. All faces are drawn, the fragments pick the far ones
    p[f[k].x] = q[i % 6].x; p[f[k].y] = q[i % 6].y; p[f[k].z] = k < 3 ? 1 : -1;
    WhV o;
    float3 eye = wh_eye(u);
    o.way = length(eye - u.centre.xyz) < u.g.rho * 1.001 ? eye + p : u.centre.xyz + p * u.g.rho * 1.001;       // within it one around the camera
    o.at = u.viewproj * float4(o.way, 1);
    return o;
}
constant float BENT = 1000;      // alpha of what is bent: 1 in the frame's own 8 bits, and rtframe.metal's upscaling knows it by it
struct WhF { float4 colour [[color(0)]]; float depth [[depth(any)]]; };
// The sine of the angle between the axis and where it goes: the pixel's neighbour to the side is turned about the axis
static float wh_off(texture2d<float> paths, WhView w, WhPath h) { return length(cross(w.n, wh_leg(paths, h, max(h.b, 1.0), 0))); }
static float3x3 wh_there(constant WhMouth &u) { return float3x3(u.m[0].xyz, u.m[1].xyz, u.m[2].xyz); }

// What a pixel with b < 1 sees, w its view and px how wide it is, as an angle
static float3 wh_through(constant WhMouth &u, texture2d<float> paths, WhView w, float px, texturecube<float> far, depthcube<float> farz) {
    float2 e = clamp(w.turn + float2(-0.5, 0.5) * px, 0.0, wh_in(w));
    float wide = abs(wh_end(u, paths, w, e.y) - wh_end(u, paths, w, e.x)), round = px / max(sin(w.turn), 1e-4);
    int n = wide > 5 ? 1 : int(clamp(ceil(wide / 0.1), 1.0, 6.0));     // about a whole circle: the mean of it, once
    float3 c = 0;
    for (int i = 0; i < n; i++) {
        WhPath h = whp(u, paths, w, mix(e.x, e.y, (i + 0.5) / n));
        c += wh_cube(u, paths, w, h, wh_there(u), far, farz, u.far, float2(wide / n, round * wh_off(paths, w, h)), false).rgb;
    }
    return c / n;
}
static float wh_entry(WhView w, float b) { return w.D * cos(w.turn) - sqrt(max((1 - b) * (1 + b), 0.0)); }     // radii to the sphere
static float wh_depth(constant WhMouth &u, float3 p) {
    float4 z = u.viewproj * float4(p, 1);
    return min(z.z / max(z.w, 1e-6), 0.9);                      // nearer is only the hand (Lhandview of gfx.s)
}

// The mouth alone, into the frame itself: where space around it is flat. Before the water, which covers it where it is nearer
fragment WhF mouth_fs(WhV v [[stage_in]], bool front [[front_facing]], constant WhMouth &u [[buffer(6)]], texture2d<float> paths [[texture(8)]],
                      texturecube<float> far [[texture(12)]], depthcube<float> farz [[texture(13)]]) {
    float3 eye = wh_eye(u), d = normalize(v.way - eye);
    float px = 0.5 * (length(dfdx(d)) + length(dfdy(d)));       // before any discard
    WhView w = whv(u, d);
    float b = w.D * sin(w.turn);
    if (front || b >= 1 || w.turn >= M_PI_2_F) discard_fragment();      // the box's far side, one fragment a pixel, also from close by
    return { float4(wh_through(u, paths, w, px, far, farz), BENT), wh_depth(u, eye + d * u.g.rho * wh_entry(w, b)) };
}

// Bent space: all of the frame once the world is drawn, water, clouds and rain too, but without the mouth, so that what is behind it is there
// for the rays that come round it. Depth: the mouth's where it is seen, elsewhere so near that nothing of the world is drawn after it. gfx.s
// draws the water and the rain once more, for those that are before the mouth
struct WhT { float4 at [[position]]; float2 ndc; };
vertex WhT lens_vs(uint i [[vertex_id]]) {
    WhT o;
    o.ndc = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1);
    o.at = float4(o.ndc, 0, 1);
    return o;
}
fragment WhF lens_fs(WhT v [[stage_in]], constant WhMouth &u [[buffer(6)]], texture2d<float> paths [[texture(8)]],
                     depth2d<float> solid [[texture(9)]], texture2d<float> scene [[texture(10)]], depth2d<float> z [[texture(11)]],
                     texturecube<float> far [[texture(12)]], depthcube<float> farz [[texture(13)]],
                     texturecube<float> own [[texture(14)]], depthcube<float> ownz [[texture(15)]]) {
    float3 eye = wh_eye(u);
    float4 end = u.invvp * float4(v.ndc, 0, 1);
    float3 d = normalize(end.xyz - eye * end.w);
    float px = 0.5 * (length(dfdx(d)) + length(dfdy(d)));
    uint2 at = uint2(v.at.xy);
    WhF plain{ scene.read(at), 0.9 };
    WhView w = whv(u, d);
    float b = w.D * sin(w.turn), rim = asin(min(1 / w.D, 1.0));
    bool out = w.turn >= M_PI_2_F, through = !out && b < 1;
    if (!through && wh_share(w, w.turn, b) <= 0) return plain;          // unbent
    float2 lens = wh_lens(u, eye);
    float seen = solid.read(at);                                // water has written its depth into z, but it does not hide the mouth
    float3 ahead = float3(u.viewproj[0].w, u.viewproj[1].w, u.viewproj[2].w);
    float dist = seen > 0 ? lens.y / (seen + lens.x) / dot(d, ahead) / u.g.rho : WH_END;            // to the pixel's own thing, in radii
    float2 e = w.turn + float2(-0.5, 0.5) * px;
    bool edge = e.x < rim && e.y > rim;
    float entry = through ? wh_entry(w, b) : w.D * cos(w.turn);
    bool before = !out && dist < entry - (through ? 0 : 0.01 * entry + 0.05);   // something in front of the mouth
    if (before && (edge || through)) return plain;               // never from within the ball
    float depth = through ? wh_depth(u, eye + d * u.g.rho * entry) : 0.9;
    if (through && !edge) return { float4(wh_through(u, paths, w, px, far, farz), BENT), depth };
    // How much wider the pixel is where the light comes from. Far from the rim that is about nothing: 1 + 2 M D / b^2
    bool calm = !edge && b > 1.5 && 2 * u.g.M * w.D < 0.4 * b * b;
    float wide = edge ? 1e9 : calm ? px : abs(wh_end(u, paths, w, e.y) - wh_end(u, paths, w, e.x));
    float round = px / max(sin(w.turn), 1e-4);
    int n = edge ? 8 : wide > 5 ? 1 : int(clamp(ceil(wide > 5 * px ? wide / 0.1 : wide / px / 2.5), 1.0, 6.0));      // beyond 5 the cube map's smaller copies do it
    float3 c = 0;
    for (int i = 0; i < n; i++) {
        float a = mix(e.x, e.y, (i + 0.5) / n);
        WhPath h = whp(u, paths, w, a);
        float half_ = 0.5 * px / n;
        float2 f = clamp(a + float2(-half_, half_), 0.0, h.through ? wh_in(w) : M_PI_F);
        if (!h.through) f.x = max(f.x, wh_out(w));
        float2 step = float2(n > 1 ? abs(wh_end(u, paths, w, f.y) - wh_end(u, paths, w, f.x)) : wide, calm ? px : round * wh_off(paths, w, h));
        if (h.through) { c += wh_cube(u, paths, w, h, wh_there(u), far, farz, u.far, step, false).rgb; continue; }
        // the screen's picture has no smaller copies, the cube map has
        float rough = before ? 0 : smoothstep(3.0, 5.0, max(step.x, step.y) / px);
        // The scene's picture has the water before the mouth in it, a cube map's has not
        if (rough > 0.5) depth = min(depth, wh_depth(u, eye + d * u.g.rho * entry));
        WhScene s{ float3(0), false, false };
        if (rough < 1) s = wh_scene(u, paths, h, lens, scene, z);
        if (rough > 0 || !(s.hit || (calm && s.beside))) {
            float4 o = wh_cube(u, paths, w, h, float3x3(1), own, ownz, u.own, step, true);
            s.colour = mix(s.colour, o.rgb, s.hit ? rough : s.beside && o.w == 0 ? 0 : 1);
        }
        c += s.colour;
    }
    return { float4(c / n, BENT), depth };
}

// ---------------------------------------------------------------- for test/t_wormhole.mm
struct WhAsk { float4 p, d; };  // p.w: 0 whg_outside from p, 1 whg_trace from l = d.w in the direction p
kernel void wormhole_rays(constant WhGeo &g [[buffer(0)]], const device WhAsk *in [[buffer(1)]], device WhHit *out [[buffer(2)]],
                          uint i [[thread_position_in_grid]]) {
    out[i] = in[i].p.w == 0 ? whg_outside(g, in[i].p.xyz, in[i].d.xyz) : whg_trace(g, in[i].d.w, in[i].p.xyz, in[i].d.xyz);
}
// E(b, r) of the table against its definition. p.x b, p.y r
kernel void wormhole_ask(const device float *tab [[buffer(0)]], const device WhAsk *in [[buffer(1)]], device float4 *out [[buffer(2)]],
                         uint i [[thread_position_in_grid]]) {
    out[i] = float4(whe(tab, in[i].p.x, in[i].p.y), whe_line(in[i].p.x, in[i].p.y), 0, 0);
}
