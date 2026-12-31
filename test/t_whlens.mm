// The bent light as src/shaders/wormhole.metal draws it, against a picture made without any of its code: the ray equations of
// https://www.overvieweffekt.com/explore/wormhole-traversal, dl/ds = p, dphi/ds = b / r^2, dp/ds = b^2 r' / r^3, by Runge and Kutta's fourth
// order in doubles, and on every step the chord is tested against the boxes of the scene. So the reference sees the first thing on the bent
// path itself. What the shader gets, the picture without a wormhole and the two cube maps, is cast with straight rays from the same boxes.
// The integrator itself is held against the page's own figures and against the Ellis wormhole, r^2 = l^2 + 1, whose total angle is an elliptic
// integral. Built and run by test/wormhole.sh. --fault plants a mistake, and the program has to fail: 1 a fifth less bend, 2 what is before the
// camera's nearest point turned over, 3 the reference's equation, 4 the far world mirrored, 5 no bend is drawn. t [--throat RADII] [--fault N] [--out FOLDER] [--view NAME] [--size W H] [--rays N]
#import <Metal/Metal.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#include <dispatch/dispatch.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <vector>
extern "C" void whg_face(int f, float *vp, float n, float far_);
struct V { double x, y, z; };
static V operator+(V a, V b) { return {a.x+b.x, a.y+b.y, a.z+b.z}; }
static V operator-(V a, V b) { return {a.x-b.x, a.y-b.y, a.z-b.z}; }
static V operator*(double s, V a) { return {s*a.x, s*a.y, s*a.z}; }
static double dot(V a, V b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
static V cross(V a, V b) { return {a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x}; }
static double len(V a) { return sqrt(dot(a, a)); }
static V unit(V a) { return (1/len(a))*a; }
static int fault, bad, done, centred;       // centred: the cube maps from the centres, as with MCASM_WORMHOLE_EXIT=0
static void check(bool ok, const char *what, double got, double want) { done++; if (!ok) { bad++; printf("FAIL %s: %.9g, expected %.9g\n", what, got, want); } }

// ---------------------------------------------------------------- the paper's metric and the page's equations. Lengths in rho
struct Space {
    double a, M; bool ellis;
    double r(double l) const { if (ellis) return sqrt(1 + l*l); double s = fabs(l) - a; if (s <= 0) return 1; if (!M) return 1 + s; double x = 2*s/(M_PI*M); return 1 + M*(x*atan(x) - 0.5*log1p(x*x)); }
    double dr(double l) const { if (ellis) return l/r(l); double s = fabs(l) - a; if (s <= 0) return 0; double v = M ? 2/M_PI*atan(2*s/(M_PI*M)) : 1; return l < 0 ? -v : v; }
    double l(double R) const { double lo = 0, hi = 2*R + 1; for (int i = 0; i < 100; i++) { double m = (lo+hi)/2; (r(a+m) < R ? lo : hi) = m; } return a + hi; }
};
struct Ray { double l, p, f; };
static void rate(const Space &g, double b, const Ray &y, double *o) { double r = g.r(y.l); o[0] = y.p; o[1] = b/r/r; o[2] = (fault == 3 ? 0.98 : 1)*b*b*g.dr(y.l)/r/r/r; }
static Ray step(const Space &g, double b, Ray y, double h) {
    double k[4][3]; rate(g, b, y, k[0]);
    for (int i = 1; i < 4; i++) { double c = i == 3 ? h : h/2; rate(g, b, {y.l + c*k[i-1][0], y.p + c*k[i-1][2], y.f}, k[i]); }
    auto s = [&](int j) { return h/6*(k[0][j] + 2*k[1][j] + 2*k[2][j] + k[3][j]); };
    return {y.l + s(0), y.p + s(2), y.f + s(1)};
}
static double stride(const Space &g, double l, double q) { return q*(0.02 + 2*fabs(fabs(l) - g.a)); }

// ---------------------------------------------------------------- the integrator against what is known
static double turned(const Space &g, double b, double from, int &side) {        // from r on inwards and out again to infinity
    double L = g.ellis ? 3000 : g.l(3000), l = g.ellis ? sqrt(from*from - 1) : g.l(from); Ray y{l, -sqrt(fmax(0, 1 - b*b/from/from)), 0};
    for (long i = 0; i < 20000000; i++) { Ray z = step(g, b, y, stride(g, y.l, 0.004)); if (fabs(z.l) > L && z.l*z.p > 0) { side = z.l < 0; return z.f + asin(b/g.r(z.l)); } y = z; }
    side = 2; return y.f;
}
static void known() {
    // the page, from 6 radii with W = 0.05: how thick, in degrees, the first, second and third image of the far side are along a radius
    const double page[3][4] = {{0.01, 8.2, 0.26, 0.0003}, {1, 6.5, 1.5, 0.24}, {4, 3.9, 2.3, 1.1}}, half[4] = {0, 0.05, 0.05, 0.05};
    for (auto &P : page) {
        Space g{P[0]/2, 0.05/1.42953, false}; double R = g.r(6 + g.a), was = 0; printf("throat %g, images from 6 radii:", P[0]);
        for (int k = 1; k < 4; k++) {
            double lo = 0, hi = 1; for (int i = 0; i < 46; i++) { double m = (lo+hi)/2; int s; double f = turned(g, m, R, s); (s == 1 && f < k*M_PI ? lo : hi) = m; }
            double t = asin(lo/R)*180/M_PI, wide = t - was; was = t; printf(" %.5f (%g)", wide, P[k]); check(fabs(wide - P[k]) <= (P[k] < 0.001 ? 0.00005 : half[k]), "the page's figure", wide, P[k]);
        }
        puts(" degrees");
    }
    Space e{0, 0, true}; double worst = 0;
    auto K = [](double k) { double a = 1, b = sqrt(1 - k*k); while (fabs(a - b) > 1e-15*a) { double c = (a+b)/2; b = sqrt(a*b); a = c; } return M_PI/2/a; };
    for (double b : {0.1, 0.5, 0.9, 0.99, 0.999, 1.001, 1.01, 1.1, 1.5, 3., 10.}) { int s; double R = 3000, f = turned(e, b, R, s) + asin(b/R), want = b < 1 ? 2*b*K(b) : 2*K(1/b); worst = fmax(worst, fabs(f - want)); check(s == (b < 1), "Ellis: side", s, b < 1); }
    printf("Ellis's wormhole, whole angle against the elliptic integral: worst %.1e radians\n", worst); check(worst < 1e-6, "Ellis", worst, 0);
}

// ---------------------------------------------------------------- two worlds of boxes around their mouths
struct Box { V lo, hi; V colour; };
struct World { std::vector<Box> box; double ground; int kind; };
static V sky(const World &w, V d) {
    double az = atan2(d.x, -d.z), el = asin(fmax(-1, fmin(1, d.y)));
    V c = w.kind ? V{0.45 - 0.25*d.y, 0.10 + 0.05*d.y, 0.08} : V{0.45 - 0.2*d.y, 0.65 - 0.1*d.y, 0.95};
    if (hypot(az - 0.5, el - 0.35) < 0.09) c = {1, 0.95, 0.5};        // one sun each: they are not symmetric
    return c;
}
static bool cast(const World &w, V p, V d, double most, double &t, V &c) {     // d of any length, t in it
    t = most; int hit = -1, axis = 0;
    if (d.y < 0 && p.y > w.ground) { double q = (w.ground - p.y)/d.y; if (q < t) t = q, hit = -2; }
    const double P[3] = {p.x, p.y, p.z}, D[3] = {d.x, d.y, d.z};
    for (size_t i = 0; i < w.box.size(); i++) {
        const Box &b = w.box[i]; const double L[3] = {b.lo.x, b.lo.y, b.lo.z}, H[3] = {b.hi.x, b.hi.y, b.hi.z}; double in = 0, out = t; int ax = -1;
        for (int k = 0; k < 3 && in <= out; k++) {
            if (D[k] == 0) { if (P[k] < L[k] || P[k] > H[k]) out = -1; continue; }
            double u = ((D[k] > 0 ? L[k] : H[k]) - P[k])/D[k], v = ((D[k] > 0 ? H[k] : L[k]) - P[k])/D[k];
            if (u > in) in = u, ax = k; out = fmin(out, v);
        }
        if (ax >= 0 && in <= out && in < t) t = in, hit = (int)i, axis = ax;
    }
    if (hit == -1) return false;
    V q = p + t*d;
    if (hit == -2) { bool o = ((long)floor(q.x) + (long)floor(q.z)) & 1; c = w.kind ? (o ? V{0.5,0.12,0.1} : V{0.28,0.05,0.05}) : (o ? V{0.42,0.62,0.25} : V{0.3,0.48,0.18}); return true; }
    double shade = axis == 1 ? 1 : axis == 0 ? 0.6 : 0.8, e = 1e-6; V s = q - (e/len(d))*d + (2*e/len(d))*d;
    bool o = ((long)floor(s.x*2) + (long)floor(s.y*2) + (long)floor(s.z*2)) & 1;
    c = (shade*(o ? 1 : 0.72))*w.box[hit].colour; return true;
}
static World own() { return {{{{-6,-2,-14},{-4,3,-12},{0.9,0.35,0.25}}, {{3,-2,-10},{4,5,-9},{0.95,0.85,0.3}}, {{-1,-2,-20},{2,1,-17},{0.35,0.5,0.95}}, {{6,-2,-4},{8,0,-2},{0.8,0.4,0.9}},
    {{-9,-2,1},{-7,2,3},{0.3,0.85,0.8}}, {{-3,-2,18},{3,6,20},{0.95,0.6,0.2}}, {{3.5,-2,4},{4.5,-1,5},{0.9,0.9,0.9}}}, -2, 0}; }
static World there() { return {{{{-3,-2,-7},{-1,2,-5},{0.95,0.75,0.2}}, {{2,-2,-5},{3,1,-4},{0.2,0.8,0.95}}, {{-8,-2,-16},{6,0,-15},{0.85,0.85,0.8}}, {{4,-2,3},{6,3,5},{0.9,0.3,0.6}},
    {{-5,-2,5},{-4,4,6},{0.4,0.9,0.35}}, {{0,2.6,-4},{1,3.6,-3},{0.9,0.9,0.3}}}, -2, 1}; }

struct View { const char *name; V eye, look; double rho, tan_, part = 2; };      // part: within the throat, l / a
static const View views[] = {
    {"front", {1.6, 0.9, 13.5}, {0.2, 0, 0}, 2.0, 0.70}, {"side", {11, 1.5, 6}, {0, 0.3, 0}, 2.0, 0.70}, {"near", {0.6, 0.3, 4.4}, {0.1, 0.1, 0}, 2.0, 0.70},
    {"rim", {0.3, 0.5, 5}, {2.6, 0.6, 0}, 2.0, 0.35}, {"far", {-6, 6, 40}, {0, 0, 0}, 2.0, 0.40}, {"back", {1, 0.5, 7}, {-7, 0, 9}, 2.0, 0.70}, {"leaving", {0.5, 0.6, 2.5}, {5, 1.2, 9}, 2.0, 0.70},
    // within the throat, l / a: the camera's place in his world is on the ball. Just in, half way to the middle, in the middle, beyond it; ahead, aside, back
    {"inside", {0.4, 0.3, 1.94}, {0.2, 0.4, -4}, 2.0, 0.70, 0.96}, {"half", {0.4, 0.3, 1.94}, {-0.5, 0.2, -4}, 2.0, 0.70, 0.5}, {"middle", {-0.5, 0.1, 1.93}, {0.3, 0.5, -4}, 2.0, 0.70, 0},
    {"aside", {0.4, 0.3, 1.94}, {5, 0.6, 1.9}, 2.0, 0.70, 0}, {"behind", {0.4, 0.3, 1.94}, {1.5, 0.9, 7}, 2.0, 0.70, 0.5}, {"beyond", {0.4, 0.3, 1.94}, {1.5, 0.9, 7}, 2.0, 0.70, -0.5},
};
struct Frame { V eye, f, r, u; double T, as; int W, H; V way(double x, double y) const { return unit(f + (T*as*(2*x/W - 1))*r + (T*(1 - 2*y/H))*u); } };
static Frame frame(const View &v, int W, int H) { V f = unit(v.look - v.eye), r = unit(cross(f, {0,1,0})); return {v.eye, f, r, cross(r, f), v.tan_, (double)W/H, W, H}; }

// Where the camera is in the wormhole: l and the direction from the centre. Outside r is the distance
static double stand(const Space &g, V p, V &n, double part) { n = unit(p); return part < 2 ? g.a*part : g.l(len(p)); }
// One ray of the reference: the colour at the first thing on its bent path. m turns the shared angles into the far world's
static V trace(const Space &g, double rho, const World *w, const float *m, V eye, double part, V d, double q) {
    V n; double l0 = stand(g, (1/rho)*eye, n, part), D = g.r(l0);
    V k = cross(n, d); double b = D*len(k); k = b > 1e-12 ? unit(k) : V{0,0,0}; V t = cross(k, n);
    Ray y{l0, dot(d, n), 0};
    auto turn = [&](V v, int side) { return side ? V{m[0]*v.x + m[4]*v.y + m[8]*v.z, m[1]*v.x + m[5]*v.y + m[9]*v.z, m[2]*v.x + m[6]*v.y + m[10]*v.z} : v; };
    auto at = [&](const Ray &z) { double r = rho*g.r(z.l); return turn((r*cos(z.f))*n + (r*sin(z.f))*t, z.l < 0); };
    V a = at(y), c;
    for (long i = 0; i < 4000000; i++) {
        Ray z = step(g, b, y, stride(g, y.l, q)); double u;
        if ((y.l < 0) == (z.l < 0) && fabs(y.l) > g.a && fabs(z.l) > g.a) { V e = at(z); if (cast(w[z.l < 0], a, e - a, 1, u, c)) return c; }
        y = z; a = at(y);
        if (g.r(y.l) > 1500 && y.l*y.p > 0) {
            double r = g.r(y.l), pr = fabs(y.p), pt = b/r; V o = turn((pr*cos(y.f) - pt*sin(y.f))*n + (pr*sin(y.f) + pt*cos(y.f))*t, y.l < 0);
            if (cast(w[y.l < 0], a, o, 1e9, u, c)) return c; return sky(w[y.l < 0], o);
        }
    }
    return {1, 0, 1};
}

// ---------------------------------------------------------------- the shader
struct Geo { float rho, a, M, rout, S, pad[3]; };
struct Mouth { float vp[16], centre[4]; Geo g; float m[12], inv[16], far_[4], own[4], at[4], none[4], from[8]; };
static_assert(sizeof(Mouth) == 320, "WM_SIZE");
static id<MTLDevice> dev; static id<MTLCommandQueue> queue; static id<MTLLibrary> lib; static id<MTLBuffer> table; static id<MTLTexture> paths; static id<MTLComputePipelineState> turns; static double gpu_ms;
static id<MTLTexture> tex(MTLTextureType t, MTLPixelFormat f, int w, int h, int mips, bool target) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor new]; d.textureType = t; d.pixelFormat = f; d.width = w; d.height = h; d.mipmapLevelCount = mips;
    d.usage = MTLTextureUsageShaderRead | (target ? MTLTextureUsageRenderTarget : 0); d.storageMode = MTLStorageModeShared; return [dev newTextureWithDescriptor:d];
}
static id<MTLRenderPipelineState> pipe(NSString *v, NSString *f) {
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new]; NSError *e = nil; d.vertexFunction = [lib newFunctionWithName:v]; d.fragmentFunction = [lib newFunctionWithName:f];
    d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm; d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
    id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:d error:&e]; if (!p) { printf("pipeline: %s\n", e.localizedDescription.UTF8String); exit(1); } return p;
}
static void begin(const Space &g) {
    dev = MTLCreateSystemDefaultDevice(); queue = [dev newCommandQueue]; NSError *e = nil;
    NSMutableString *s = [NSMutableString stringWithContentsOfFile:@"src/shaders/wormhole.metal" encoding:NSUTF8StringEncoding error:&e]; if (!s || !dev) { printf("no shader\n"); exit(2); }
    if (fault == 1 && ![s replaceOccurrencesOfString:@"return q / (1 - q) * r * b" withString:@"return 0.8 * q / (1 - q) * r * b" options:0 range:NSMakeRange(0, s.length)]) exit(2);
    if (fault == 2 && ![s replaceOccurrencesOfString:@"h.less = h.out ? 2 * wh_turned(paths, h.row, 0) : 0;" withString:@"h.less = 0;" options:0 range:NSMakeRange(0, s.length)]) exit(2);
    if (fault == 5 && ![s replaceOccurrencesOfString:@"h.w = wh_share(v, turn, h.b);" withString:@"h.w = 0;" options:0 range:NSMakeRange(0, s.length)]) exit(2);
    if (fault == 6 && ![s replaceOccurrencesOfString:@"o.moved = dot(o.at, o.at) > 0;" withString:@"" options:0 range:NSMakeRange(0, s.length)]) exit(2);
    lib = [dev newLibraryWithSource:s options:nil error:&e]; if (!lib) { printf("shader: %s\n", e.localizedDescription.UTF8String); exit(1); }
    turns = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"wormhole_paths"] error:&e]; Geo o{1, (float)g.a, (float)g.M}; table = [dev newBufferWithLength:65*(161 + 201)*4 options:0];
    id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"wormhole_table"] error:&e];
    id<MTLCommandBuffer> c = [queue commandBuffer]; id<MTLComputeCommandEncoder> x = [c computeCommandEncoder]; [x setComputePipelineState:p]; [x setBytes:&o length:32 atIndex:0]; [x setBuffer:table offset:0 atIndex:1];
    [x dispatchThreads:MTLSizeMake(161 + 201, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)]; [x endEncoding]; [c commit]; [c waitUntilCompleted];
}
// E(b, r) by the page's equations, against the table
static void bends(const Space &g) {
    struct Ask { float p[4], d[4]; }; std::vector<Ask> in; std::vector<double> want; const double from[] = {1, 1.02, 1.3, 2.2, 6.8, 40};
    for (double b : {0.05, 0.4, 0.8, 0.97, 0.99, 0.999, 0.9999, 1.0001, 1.001, 1.01, 1.04, 1.1, 1.19, 1.5, 2., 4., 7.9, 15.}) for (double R : from) {
        if (R < b*(1 + 1e-9)) continue;
        double lo = 0; if (b > 1) { double hi = 2*b; for (int i = 0; i < 200; i++) { double m = (lo+hi)/2; (g.r(g.a + m) < b ? lo : hi) = m; } }
        Ray y{g.a + lo + (b < 1 ? 1e-15 : 0), b < 1 ? sqrt(1 - b*b) : 0, 0}; double end = R;      // from the nearest point outwards
        while (g.r(y.l) < end) { double h = stride(g, y.l, 0.0005) * (b > 1 && y.p < 0.01 ? 0.05 : 1); Ray z = step(g, b, y, h);
            if (g.r(z.l) >= end) { double u = 0, v = h; for (int i = 0; i < 60; i++) { double m = (u+v)/2; (g.r(step(g, b, y, m).l) < end ? u : v) = m; } y = step(g, b, y, v); break; } y = z; }
        double flat = acos(fmin(1, b/R)) - (b < 1 ? acos(b) : 0);
        in.push_back({{(float)b, (float)R}, {}}); want.push_back(y.f - flat);
    }
    NSError *e = nil; id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"wormhole_ask"] error:&e];
    id<MTLBuffer> i = [dev newBufferWithBytes:in.data() length:in.size()*32 options:0], o = [dev newBufferWithLength:in.size()*16 options:0]; id<MTLCommandBuffer> c = [queue commandBuffer]; id<MTLComputeCommandEncoder> x = [c computeCommandEncoder];
    [x setComputePipelineState:p]; [x setBuffer:table offset:0 atIndex:0]; [x setBuffer:i offset:0 atIndex:1]; [x setBuffer:o offset:0 atIndex:2]; [x dispatchThreads:MTLSizeMake(in.size(), 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)]; [x endEncoding]; [c commit]; [c waitUntilCompleted];
    float *got = (float *)o.contents; double worst[2] = {}; for (size_t k = 0; k < in.size(); k++) { double q = fabs(got[4*k] - want[k]); int close = fabs(in[k].p[0] - 1) < 5e-4; if (!(q <= worst[close])) worst[close] = q;
        if (getenv("WH_ROWS")) printf("b %-8g r %-6g E %.6f table %.6f\n", in[k].p[0], in[k].p[1], want[k], got[4*k]); }
    printf("the table of bends against the page's equations, %zu places: worst %.1e radians, %.1e with |1 - b| < 0.0005\n", in.size(), worst[0], worst[1]);
    check(worst[0] < 2e-3, "table of bends", worst[0], 0); check(worst[1] < 3e-2, "table of bends at the rim", worst[1], 0);
}
// From at, relative to the mouth's centre: as Lwant of src/wormhole.s chooses it
static id<MTLTexture> cube(const World &w, double rho, V at, float *planes, id<MTLTexture> __strong *z) {
    const int N = 512; float n = fmax(0.05, (1 - len(at)/rho)*rho/sqrt(3)*0.999), F = 2048; planes[0] = n; planes[1] = F; planes[2] = 1;
    id<MTLTexture> c = tex(MTLTextureTypeCube, MTLPixelFormatBGRA8Unorm, N, N, 10, true); *z = tex(MTLTextureTypeCube, MTLPixelFormatDepth32Float, N, N, 1, true);
    std::vector<unsigned char> px(N*N*4); std::vector<float> dz(N*N); unsigned char *P = px.data(); float *Z = dz.data(); const World *pw = &w;
    for (int f = 0; f < 6; f++) {
        float vp[16]; whg_face(f, vp, n, F); V r{vp[0], vp[4], vp[8]}, u{vp[1], vp[5], vp[9]}, a{vp[3], vp[7], vp[11]};
        dispatch_apply(N, dispatch_get_global_queue(0, 0), ^(size_t y) { for (int x = 0; x < N; x++) {
            V d = a + (2*(x + .5)/N - 1)*r + (1 - 2*(y + .5)/N)*u, c; double t; bool hit = cast(*pw, at + (double)n*d, d, 1e9, t, c); t += n; if (!hit || t > F) { c = sky(*pw, unit(d)); t = INFINITY; }
            unsigned char *q = P + 4*(y*N + x); q[0] = lrint(255*c.z); q[1] = lrint(255*c.y); q[2] = lrint(255*c.x); q[3] = 255; Z[y*N + x] = isinf(t) ? 0 : (n*F/t - n)/(F - n); } });
        [c replaceRegion:MTLRegionMake2D(0,0,N,N) mipmapLevel:0 slice:f withBytes:P bytesPerRow:N*4 bytesPerImage:0]; [*z replaceRegion:MTLRegionMake2D(0,0,N,N) mipmapLevel:0 slice:f withBytes:Z bytesPerRow:N*4 bytesPerImage:0];
    }
    id<MTLCommandBuffer> b = [queue commandBuffer]; id<MTLBlitCommandEncoder> x = [b blitCommandEncoder]; [x generateMipmapsForTexture:c]; [x endEncoding]; [b commit]; [b waitUntilCompleted]; return c;
}
static std::vector<unsigned char> shown(const Space &g, const View &v, const Frame &F, const World *w, const float *m, std::vector<unsigned char> *plain) {
    int W = F.W, H = F.H; Mouth u{}; double n = 0.05; V rows[4] = {(1/F.T/F.as)*F.r, (1/F.T)*F.u, {0,0,0}, F.f};
    for (int i = 0; i < 4; i++) { u.vp[i] = rows[i].x; u.vp[4+i] = rows[i].y; u.vp[8+i] = rows[i].z; } u.vp[14] = n;
    V R = (F.T*F.as)*F.r, U = F.T*F.u; float inv[16] = {(float)R.x,(float)R.y,(float)R.z,0, (float)U.x,(float)U.y,(float)U.z,0, 0,0,0,(float)(1/n), (float)F.f.x,(float)F.f.y,(float)F.f.z,0}; memcpy(u.inv, inv, 64);
    u.centre[0] = -F.eye.x; u.centre[1] = -F.eye.y; u.centre[2] = -F.eye.z; u.centre[3] = 1; u.g = {(float)v.rho, (float)g.a, (float)g.M}; memcpy(u.m, m, 48); if (v.part < 2) { V e = unit(F.eye); u.at[0] = e.x; u.at[1] = e.y; u.at[2] = e.z; u.at[3] = v.part*g.a; }
    V near[2] = {{0,0,0}, {0,0,0}};      // of each side from where his rays seem to come out there
    if ((v.part < 2 || len(F.eye) < 1.1*v.rho) && !centred) { V e = unit(F.eye); double l = fmin(v.part, 1)*g.a, d[2] = {g.a - l, g.a + l}; for (int k = 0; k < 2; k++) { double r = fmin(1, fmax(0, (d[k] - 3)/2)); near[k] = v.rho*(1 - r*r*(3 - 2*r))/(1 + d[k])*e; }
        V q = near[1]; near[1] = {m[0]*q.x + m[4]*q.y + m[8]*q.z, m[1]*q.x + m[5]*q.y + m[9]*q.z, m[2]*q.x + m[6]*q.y + m[10]*q.z}; for (int k = 0; k < 3; k++) u.from[k] = (&near[1].x)[k]/v.rho, u.from[4+k] = (&near[0].x)[k]/v.rho; }
    id<MTLTexture> fz, oz, fc = cube(w[1], v.rho, near[1], u.far_, &fz), oc = cube(w[0], v.rho, near[0], u.own, &oz);
    std::vector<unsigned char> px(W*H*4), out(W*H*4); std::vector<float> dz(W*H); unsigned char *P = px.data(); float *Z = dz.data(); const Frame *pf = &F;
    dispatch_apply(H, dispatch_get_global_queue(0, 0), ^(size_t y) { for (int x = 0; x < W; x++) { V d = pf->way(x + .5, y + .5), c; double t; bool hit = cast(w[0], pf->eye, d, 1e9, t, c); if (!hit) c = sky(w[0], d);
        unsigned char *q = P + 4*(y*W + x); q[0] = lrint(255*c.z); q[1] = lrint(255*c.y); q[2] = lrint(255*c.x); q[3] = 255; Z[y*W + x] = hit ? n/(t*dot(d, pf->f)) : 0; } });
    if (plain) *plain = px;
    id<MTLTexture> sc = tex(MTLTextureType2D, MTLPixelFormatBGRA8Unorm, W, H, 1, true), sz = tex(MTLTextureType2D, MTLPixelFormatDepth32Float, W, H, 1, true), to = tex(MTLTextureType2D, MTLPixelFormatBGRA8Unorm, W, H, 1, true), tz = tex(MTLTextureType2D, MTLPixelFormatDepth32Float, W, H, 1, true);
    [sc replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:P bytesPerRow:W*4]; [sz replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:Z bytesPerRow:W*4];
    MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new]; ds.depthCompareFunction = MTLCompareFunctionGreaterEqual; ds.depthWriteEnabled = YES;
    id<MTLRenderPipelineState> p1 = pipe(@"mouth_vs", @"mouth_fs"), p2 = pipe(@"lens_vs", @"lens_fs"); id<MTLCommandBuffer> cb = [queue commandBuffer];
    if (!paths) { MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR16Float width:64 height:161 + 201 mipmapped:NO]; t.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite; t.storageMode = MTLStorageModePrivate; paths = [dev newTextureWithDescriptor:t]; }
    { id<MTLComputeCommandEncoder> x = [cb computeCommandEncoder]; [x setComputePipelineState:turns]; [x setBytes:&u length:sizeof u atIndex:0]; [x setBuffer:table offset:0 atIndex:1]; [x setTexture:paths atIndex:0]; [x dispatchThreads:MTLSizeMake(64, 161 + 201, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)]; [x endEncoding]; }
    bool flat = g.M == 0;       // as in the game: the mouth alone into the frame, or all of it from the world without the mouth
    for (int pass = flat ? 0 : 1; pass < (flat ? 1 : 2); pass++) {
        MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor new]; d.colorAttachments[0].texture = pass ? to : sc; d.colorAttachments[0].loadAction = pass ? MTLLoadActionDontCare : MTLLoadActionLoad; d.colorAttachments[0].storeAction = MTLStoreActionStore;
        d.depthAttachment.texture = pass ? tz : sz; d.depthAttachment.loadAction = pass ? MTLLoadActionClear : MTLLoadActionLoad; d.depthAttachment.storeAction = MTLStoreActionStore; d.depthAttachment.clearDepth = 0;
        id<MTLRenderCommandEncoder> x = [cb renderCommandEncoderWithDescriptor:d]; [x setRenderPipelineState:pass ? p2 : p1]; [x setDepthStencilState:[dev newDepthStencilStateWithDescriptor:ds]];
        [x setFrontFacingWinding:MTLWindingCounterClockwise]; [x setVertexBytes:&u length:sizeof u atIndex:6]; [x setFragmentBytes:&u length:sizeof u atIndex:6]; [x setFragmentTexture:paths atIndex:8];
        if (pass) { [x setFragmentTexture:sz atIndex:9]; [x setFragmentTexture:sc atIndex:10]; [x setFragmentTexture:sz atIndex:11]; } [x setFragmentTexture:fc atIndex:12]; [x setFragmentTexture:fz atIndex:13]; [x setFragmentTexture:oc atIndex:14]; [x setFragmentTexture:oz atIndex:15];
        [x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:pass ? 3 : 36]; [x endEncoding];
    }
    [cb commit]; [cb waitUntilCompleted]; if (cb.error) { printf("GPU: %s\n", cb.error.localizedDescription.UTF8String); exit(1); } gpu_ms = 1000*(cb.GPUEndTime - cb.GPUStartTime);
    [(flat ? sc : to) getBytes:out.data() bytesPerRow:W*4 fromRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0]; return out;
}
static void save(const std::string &p, const std::vector<unsigned char> &b, int W, int H) {
    NSString *f = [NSString stringWithUTF8String:p.c_str()]; CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate((void *)b.data(), W, H, 8, W*4, s, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little); CGImageRef i = CGBitmapContextCreateImage(c);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:f], CFSTR("public.png"), 1, NULL); CGImageDestinationAddImage(d, i, NULL); CGImageDestinationFinalize(d);
    CFRelease(d); CGImageRelease(i); CGContextRelease(c); CGColorSpaceRelease(s);
}
int main(int n, char **v) { @autoreleasepool {
    std::string out, only; int W = 320, H = 180, rays = 2; double T = 0.01, L = 0.05;
    for (int i = 1; i + 1 < n; i += 2) { if (!strcmp(v[i], "--fault")) fault = atoi(v[i+1]); else if (!strcmp(v[i], "--out")) out = v[i+1]; else if (!strcmp(v[i], "--view")) only = v[i+1]; else if (!strcmp(v[i], "--centre")) centred = atoi(v[i+1]);
        else if (!strcmp(v[i], "--size")) W = atoi(v[i+1]), H = atoi(v[i+2]), i++; else if (!strcmp(v[i], "--rays")) rays = atoi(v[i+1]); else if (!strcmp(v[i], "--throat")) T = atof(v[i+1]); else if (!strcmp(v[i], "--lensing")) L = atof(v[i+1]); }
    Space g{T/2, L/1.42953, false}; known(); begin(g); bends(g);
    World w[2] = {own(), there()}; const World *pw = w; float m[12] = {1,0,0,0, 0,1,0,0, 0,0,-1,0}; const float *pm = m; float mm[12]; memcpy(mm, m, 48); if (fault == 4) mm[0] = -1;       // aligned frames along x: only the way through turns round
    for (const View &q : views) {
        if (!only.empty() && only != q.name) continue;
        Frame F = frame(q, W, H); std::vector<unsigned char> plain, got = shown(g, q, F, w, mm, &plain), ref(W*H*4); unsigned char *R = ref.data(); const Frame *pf = &F; const View *pq = &q; const Space *pg = &g;
        dispatch_apply(H, dispatch_get_global_queue(0, 0), ^(size_t y) { for (int x = 0; x < W; x++) { V c{0,0,0}; for (int j = 0; j < rays*rays; j++) c = c + trace(*pg, pq->rho, pw, pm, pf->eye, pq->part, pf->way(x + (j % rays + .5)/rays, y + (j / rays + .5)/rays), 0.01);
            unsigned char *o = R + 4*(y*W + x); double k = 255./(rays*rays); o[0] = lrint(k*c.z); o[1] = lrint(k*c.y); o[2] = lrint(k*c.x); o[3] = 255; } });
        // by the pixel's impact parameter: through, the ring, the rest. And without any bend, to see that the comparison sees one
        double sum[4] = {}, base[4] = {}; long cnt[4] = {}, off[4] = {}; std::vector<unsigned char> diff(W*H*4); double D = len(F.eye)/q.rho; V n; stand(g, (1/q.rho)*F.eye, n, q.part); bool in = q.part < 2;
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { V d = F.way(x + .5, y + .5); double b = len(cross(F.eye, d))/q.rho; bool away = dot(F.eye, d) > 0; int z = in ? 2*(dot(n, d) > 0) : away ? 3 : b < 1 ? 0 : b < 1.2 ? 1 : b < 8 ? 2 : 3; int s = 0, p = 0;
            for (int k = 0; k < 3; k++) { int i = 4*(y*W + x) + k; s += abs(got[i] - ref[i]); p += abs(plain[i] - ref[i]); diff[i] = (unsigned char)fmin(255, 2*abs(got[i] - ref[i])); } diff[4*(y*W + x) + 3] = 255;
            cnt[z]++; sum[z] += s/3.; base[z] += p/3.; off[z] += s > 60; }
        const char *part[] = {"through", "ring", in ? "own" : "bent", "away"};
        printf("%-6s from %.2f radii, %dx%d, GPU %.2f ms:", q.name, D, W, H, gpu_ms);
        for (int z = 0; z < 4; z++) if (cnt[z] > 50) printf("  %s %.2f/255 (%.1f %% far off; unbent %.2f)", part[z], sum[z]/cnt[z], 100.*off[z]/cnt[z], base[z]/cnt[z]);
        puts("");
        // within, the scene is seen from beside the ball's centre but drawn from the maps: what stands close is a little off
        const double wide[4] = {6.5, 14, 6.5, 4.6}, near[4] = {7.5, 14, 8.2, 4.2}, outside[4] = {5.5, 14, 5.2, 4.2}, *most = T > 1 ? wide : in ? near : outside; if (L == 0.05) for (int z = 0; z < 4; z++) if (cnt[z] > 50) check(sum[z]/cnt[z] < most[z], part[z], sum[z]/cnt[z], most[z]);
        if (!out.empty()) { std::string s = out + "/" + q.name; save(s + "-shader.png", got, W, H); save(s + "-reference.png", ref, W, H); save(s + "-plain.png", plain, W, H); save(s + "-difference.png", diff, W, H); }
    }
    // The camera sways: a little out of the throat's end while he is within must look as from that place outside
    for (const View &q : views) if ((only.empty() || only == q.name) && !strcmp(q.name, "aside")) {
        View o = q, i = q; o.eye = 1.02*q.rho*unit(q.eye); o.look = o.eye + (q.look - q.eye); i.eye = o.eye; i.look = o.look; o.part = 2; i.part = 1 + 0.02/g.a; Frame F = frame(o, W, H); auto x = shown(g, o, F, w, mm, nullptr), y = shown(g, i, F, w, mm, nullptr); double off = 0, moved = 0; if (!out.empty()) save(out + "/seam-outside.png", x, W, H), save(out + "/seam-within.png", y, W, H);
        for (size_t k = 4; k < x.size(); k++) off += abs(x[k] - y[k]), moved += abs(x[k] - x[k-4]); check(off < 0.03*moved, "within and outside agree at the throat's end, against what a pixel aside is", off/moved, 0);
    }
    printf("%d checks, %d failed\n", done, bad); return bad != 0;
} }
