// The wormhole's geometry: the reference solver against what is known in closed form, src/shaders/wormhole.metal on the GPU against the solver,
// src/whgeo.s against both, the drawn mouth pixel by pixel, and src/wormhole.s between stand-ins for the game (wormhole_mock.hpp). No game, no
// world. The figures are the old ones, a throat as long as its radius in flat space, for which there are closed forms: MCASM_WORMHOLE_THROAT=1,
// MCASM_WORMHOLE_LENSING=0. With --film 1 only the module runs, with the film's figures; test/t_whlens.mm checks how it bends light.
// test/wormhole.sh builds and runs it, a few seconds. t [--fault N] [--picture P.ppm] [--film 1]
// --fault plants a mistake, and the program has to fail: 1 the solver's equation, 2 the far world mirrored, 3 the shader's throat, 4 two faces
// of the cube map swapped, 5 the exit's portal along the other axis
#import <Metal/Metal.h>
#include "wormhole_ref.hpp"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vector>
#include <string>
#include <unistd.h>
#include <sys/wait.h>
extern "C" { float whg_mouth(const int *rc, double *c); void whg_matrix(int here, int there, float *m); void whg_face(int f, float *vp, float n, float far_); }

static int bad, done;
static void check(bool ok, const char *what, double got, double want) {
    done++; if (!ok) { bad++; printf("FAIL %s: %.12g, expected %.12g\n", what, got, want); }
}
static void near_(const char *what, double got, double want, double tol) { check(fabs(got - want) <= tol, what, got, want); }

struct Geo { float rho, a, M, rout, S, pad[3]; };
struct Ask { float p[4], d[4]; };
struct Hit { float n[4], d[4]; };
struct Mouth { float vp[16], centre[4]; Geo g; float m[12], inv[16], far_[4], own[4], in[4], none[4], from[8]; };
static_assert(sizeof(Mouth) == 320, "as WM_SIZE");
static Geo geo(const Hole &h) { return {(float)h.rho, (float)h.a, (float)h.M, (float)h.rout, (float)h.S, {0,0,0}}; }
static Hole back(const Geo &g) { Hole h{g.rho, g.a, g.M, g.S, g.rout}; if (h.M) h.S = Hole::make(h.rho, h.a, h.M*1.42953, h.rout).S; else h.S = h.rout - h.rho; return h; }
static V3 v3(const float *f) { return {f[0], f[1], f[2]}; }
static V3 apply(const float *m, V3 v) { return v.x*v3(m) + v.y*v3(m+4) + v.z*v3(m+8); }

static void mirror(float *m, int here) { for (int i = 0; i < 3; i++) m[(here ? 8 : 0) + i] *= -1; }     // a proper rotation: right and left change places

static void solver() {
    Hole c{1, 1, 0.3, 0, 0};                                    // whatever is outside: only the throat is looked at
    double b = 0.6;
    Exit x = solve(c, 1, {0,0,1}, {b, 0, -0.8}, 1, 100);
    near_("throat, b 0.6: turned", x.turned, 1.5, 1e-9); check(x.side == 1, "throat, b 0.6: side", x.side, 1);
    near_("throat, b 0.6: length of the way", x.path, 2/0.8, 1e-9);
    x = solve(c, 1, {0,0,1}, {0,0,-1}, 1, 100);
    near_("throat, radial: turned", x.turned, 0, 1e-12); check(x.side == 1, "throat, radial: side", x.side, 1);
    printf("throat: b 0.6 turns %.10f, radial %.1e\n", solve(c, 1, {0,0,1}, {b,0,-0.8}, 1, 100).turned, x.turned);
    Hole h = Hole::make(1, 1, 0.4, 5);
    near_("rout", h.r(h.a + h.S), 5, 1e-12);
    for (double q : {0.0, 0.3, 0.9, 0.999, 1.001, 1.1, 2.0, 4.0}) {
        V3 p{0.3, -0.2, 0.9}; p = 8*unit(p); V3 e = unit(cross(p, {0.2, 1, 0.1}));
        V3 d = unit(-sqrt(1 - q*q/64)*unit(p) + (q/8)*e);
        x = from_outside(h, p, d, 400);
        check(x.side == (q < 1 ? 1 : 0), q < 1 ? "below the critical b: crosses" : "above it: comes back", x.side, q < 1);
        check(x.drift < 1e-9, "invariants", x.drift, 0);
        // the angle by midpoints in l, with the root at the turning point taken away by l = lt + v^2
        double lt = 0; if (q > 1) { double lo = 0, hi = h.S; for (int i = 0; i < 200; i++) { double m = (lo+hi)/2; (h.r(h.a+m) < q ? lo : hi) = m; } lt = hi; }
        double V = sqrt(h.S - lt), sum = 0; const int N = 400000;
        for (int i = 0; i < N; i++) { double v = V*(i + 0.5)/N, r = h.r(h.a + lt + v*v); if (r > q) sum += q/(r*sqrt((r - q)*(r + q)))*2*v; }
        double want = 2*sum*V/N + (q < 1 ? 2*h.a*q/sqrt(1 - q*q) : 0);
        near_("angle against quadrature", x.turned, want, 1e-6);
        if (q > 0 && q < 1) near_("its part in the throat", x.throat, 2*h.a*q/sqrt(1 - q*q), 1e-7);
        // the way back is the way there
        Exit y = solve(h, x.side ? -(h.a + h.S) : h.a + h.S, x.n, -1*x.d, h.a + h.S, 400);
        V3 at = unit(p + (-dot(p, d) - sqrt(25 - q*q))*d);
        check(y.side == 0, "reversed: side", y.side, 0); near_("reversed: place", angle(y.n, at), 0, 1e-7); near_("reversed: way", angle(y.d, -1*d), 0, 1e-7);
    }
    x = solve(h, 0.5, {0,0,1}, {1,0,0}, h.a + h.S, 50);         // b = rho in the throat: round and round
    check(x.side == 2, "critical b in the throat: never leaves", x.side, 2); near_("critical b: turns with its way", x.turned, 50, 1e-8);
    double p1 = sqrt(1 - 1/h.r(2.0)/h.r(2.0));
    x = solve(h, 2, {0,0,1}, {1/h.r(2.0), 0, -p1}, h.a + h.S, 12);
    check(x.side == 2, "critical b from outside: comes to the throat's end and stays", x.side, 2);
}

static void frames() {
    int rc[6] = {-17, 70, 33, 2, 3, 1}; double c[3]; float r = whg_mouth(rc, c);
    near_("mouth along x: radius", r, 2.25, 0); near_("x", c[0], -16, 0); near_("y", c[1], 71.5, 0); near_("z", c[2], 33.5, 0);
    int rz[6] = {5, 10, -8, 4, 5, 0}; r = whg_mouth(rz, c);
    near_("mouth along z: radius", r, 3.25, 0); near_("x", c[0], 5.5, 0); near_("y", c[1], 12.5, 0); near_("z", c[2], -6, 0);
    int rl[6] = {0, 0, 0, 21, 21, 1}; near_("the largest portal's mouth has a limit", whg_mouth(rl, c), 8, 0);
    for (int here = 0; here < 2; here++) for (int there = 0; there < 2; there++) {
        float m[12], w[12]; whg_matrix(here, there, m); whg_matrix(there, here, w);
        if (wh_fault == 2) mirror(m, here);
        V3 X = v3(m), Y = v3(m+4), Z = v3(m+8);
        near_("determinant", dot(cross(X, Y), Z), -1, 1e-7);
        for (int sign = -1; sign < 2; sign += 2) {
            V3 fwd = here ? V3{0,0,(double)sign} : V3{(double)sign,0,0}, up{0,1,0}, right = cross(fwd, up);
            // he comes with `fwd`, so he meets the mouth at n = -fwd and a radial ray leaves outwards, along n
            V3 f2 = apply(m, -1*fwd), u2 = apply(m, up), r2 = apply(m, right);
            near_("up stays up", dot(u2, up), 1, 1e-7);
            near_("forward goes through the other portal", fabs(there ? f2.z : f2.x), 1, 1e-7);
            near_("right stays right", dot(cross(f2, u2), r2), 1, 1e-7);
            if (here == there) near_("aligned: forward stays forward", dot(f2, fwd), 1, 1e-7);
            // and without the shared angles: through a short throat he sees about what is in front of him, a little to the right on the right
            Hole tiny = Hole::make(1, 0.05, 0, 1); V3 eye = -4*fwd;
            for (int k = 0; k < 3; k++) {
                V3 look = unit(fwd + (k == 1 ? 0.01 : 0)*right + (k == 2 ? 0.01 : 0)*up), o = apply(m, from_outside(tiny, eye, look, 100).way);
                near_("looking in is looking out", dot(o, f2), 1, 0.01);
                if (k == 1) check(dot(o, r2) > 0.01, "what is right is seen right", dot(o, r2), 0.1);
                if (k == 2) check(dot(o, up) > 0.01, "what is above is seen above", dot(o, up), 0.1);
            }
            // out there, turned round and back again: he is where he was
            V3 g = apply(w, -1*(-1*f2)); near_("back again: the way home", dot(g, -1*fwd), 1, 1e-7);
        }
    }
}

static id<MTLDevice> dev; static id<MTLCommandQueue> queue; static id<MTLLibrary> lib;
static void begin() {
    dev = MTLCreateSystemDefaultDevice(); queue = [dev newCommandQueue];
    NSError *e = nil;
    NSMutableString *src = [NSMutableString stringWithContentsOfFile:@"src/shaders/wormhole.metal" encoding:NSUTF8StringEncoding error:&e];
    if (!src || !dev) { printf("no Metal or no shader; run it from the project's folder\n"); exit(2); }
    if (wh_fault == 3 && ![src replaceOccurrencesOfString:@"abs(to - in) *" withString:@"0.98 * abs(to - in) *" options:0 range:NSMakeRange(0, src.length)]) exit(2);
    [src appendString:@"\nstruct TV { float4 at [[position]]; float3 p; };\n"
      "vertex TV t_vs(uint i [[vertex_id]], constant packed_float3 *v [[buffer(0)]], constant float4x4 &m [[buffer(1)]]) { TV o; o.p = v[i]; o.at = m * float4(o.p, 1); return o; }\n"
      "fragment float4 t_fs(TV v [[stage_in]]) { return float4(normalize(v.p), 1); }\n"
      "fragment float4 t_half(TV v [[stage_in]]) { return float4(normalize(v.p) * 0.5 + 0.5, 1); }\n"
      "fragment float4 t_land(TV v [[stage_in]]) { float3 d = normalize(v.p); float az = atan2(d.x, -d.z), el = asin(d.y);\n"
      "  float2 q = fract(float2(az, el) * 12 / M_PI_F); float line = (q.x < 0.06 || q.y < 0.06) ? 0.55 : 1;\n"
      "  float3 c = d.y > 0 ? mix(float3(0.55, 0.12, 0.08), float3(0.2, 0.02, 0.02), d.y) : mix(float3(0.45, 0.2, 0.1), float3(1, 0.5, 0.1), -d.y);\n"
      "  if (length(float2(az - 0.25, el - 0.15)) < 0.07) c = float3(1, 1, 0.3); if (length(float2(az + 0.35, el)) < 0.05) c = float3(0.2, 0.9, 1);\n"
      "  if (dot(d, float3(0, 0, 1)) > 0.97) c = float3(0.3, 1, 0.3); return float4(c * line, 1); }\n"
      "struct SQ { float4 d; }; kernel void t_look(texturecube<float> t [[texture(0)]], const device SQ *in [[buffer(0)]], device SQ *out [[buffer(1)]], uint i [[thread_position_in_grid]]) {\n"
      "  constexpr sampler s(filter::nearest); out[i].d = t.sample(s, in[i].d.xyz, level(0)); }\n"];
    lib = [dev newLibraryWithSource:src options:nil error:&e];
    if (!lib) { printf("shader: %s\n", e.localizedDescription.UTF8String); exit(1); }
}
template<class O> static std::vector<O> compute(NSString *name, const void *u, size_t usize, id<MTLTexture> t, const void *in, size_t n, size_t each) {
    NSError *e = nil; id<MTLComputePipelineState> p = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:name] error:&e];
    id<MTLBuffer> i = [dev newBufferWithBytes:in length:n*each options:0], o = [dev newBufferWithLength:n*sizeof(O) options:0];
    id<MTLCommandBuffer> c = [queue commandBuffer]; id<MTLComputeCommandEncoder> x = [c computeCommandEncoder];
    [x setComputePipelineState:p]; int at = 0;
    if (u) [x setBytes:u length:usize atIndex:at++];
    if (t) [x setTexture:t atIndex:0];
    [x setBuffer:i offset:0 atIndex:at]; [x setBuffer:o offset:0 atIndex:at+1];
    [x dispatchThreads:MTLSizeMake(n,1,1) threadsPerThreadgroup:MTLSizeMake(p.maxTotalThreadsPerThreadgroup < n ? p.maxTotalThreadsPerThreadgroup : n,1,1)];
    [x endEncoding]; [c commit]; [c waitUntilCompleted];
    if (c.error) { printf("GPU: %s\n", c.error.localizedDescription.UTF8String); exit(1); }
    O *r = (O *)o.contents; return std::vector<O>(r, r + n);
}

static const double edge[] = {1e-1, 1e-2, 1e-3, 1e-4, 1e-5, 0}, allow[] = {3e-5, 3e-4, 1e-2, 0.3, 1e9, 1e9};
struct Bin { int n, wrong, open; double worst, sum; };
static void rays() {
    Hole hs[] = { Hole::make(1, 0.5, 0, 1), Hole::make(1, 1, 0.4, 5), Hole::make(1.5, 0.3, 0.05, 4), Hole::make(1, 0.005, 0.05, 3) };
    const char *way[] = {"from outside", "from the far side", "from the throat's middle", "from its near end", "from its far end"};
    Bin all[5][6] = {}; int missed = 0;
    for (auto &h0 : hs) {
        Geo g = geo(h0); Hole h = back(g);
        std::vector<Ask> ask; std::vector<int> kind; std::vector<double> bs;
        V3 eye{2.3*g.rout, 0.7*g.rout, 3.1*g.rout}, f = unit(-1*eye), r = unit(cross(f, {0.1,1,0})), u = cross(r, f);
        auto put = [&](int k, V3 p, V3 d, float w0, float w1) {
            Ask a{{(float)p.x,(float)p.y,(float)p.z,w0},{(float)d.x,(float)d.y,(float)d.z,w1}}; ask.push_back(a); kind.push_back(k); };
        double tan_ = g.rout/sqrt(dot(eye, eye) - g.rout*g.rout);
        for (int y = 0; y < 23; y++) for (int x = 0; x < 37; x++)   // an asymmetric grid: not centred, not square
            put(0, eye, unit(f + (tan_*((x - 16.3)/17))*r + (tan_*((y - 12.7)/11))*u), 0, 0);
        for (int i = 0; i < 160; i++) {                             // along the rim, both sides of it
            double e = (i & 1 ? 1 : -1)*pow(10, -1 - 4.5*(i/160.)), b = h.rho*(1 + e), t = 0.37*i, D = len(eye);
            if (b >= h.rout) continue;
            put(0, eye, sqrt(1 - b*b/D/D)*f + (b/D)*(cos(t)*r + sin(t)*u), 0, 0);
        }
        double ls[] = {0, -(h.a + h.S), 0, h.a, -h.a};
        for (int k = 1; k < 5; k++) for (int i = 0; i < 300; i++) {
            double l = ls[k], z = 1 - 2*(i + 0.31)/300, a = 2.39996*i, q = sqrt(1 - z*z); V3 n = unit({0.3, -0.5, 0.7}), d{q*cos(a), q*sin(a), z};
            if (k == 1) { V3 e = unit(cross(n, {1,0,0})), e2 = cross(n, e); double s = h.rho*1.5/h.rout*(i + 0.5)/300; if (s > 0.999) s = 0.999*(i + .5)/300; d = sqrt(1 - s*s)*n + (s*cos(a))*e + (s*sin(a))*e2; }
            put(k, n, d, 1, (float)l);
        }
        for (auto &a : ask) { double s = 0; for (int i = 0; i < 3; i++) s += a.d[i]*a.d[i]; s = sqrt(s); for (int i = 0; i < 3; i++) a.d[i] = a.d[i]/s; }
        auto out = compute<Hit>(@"wormhole_rays", &g, sizeof g, nil, ask.data(), ask.size(), sizeof(Ask));
        for (size_t i = 0; i < ask.size(); i++) {
            Ask &a = ask[i]; Hit &o = out[i]; Exit x; double b;     // the solver gets the very floats the GPU got
            if (kind[i] == 0) { b = len(cross(v3(a.p), unit(v3(a.d)))); x = from_outside(h, v3(a.p), v3(a.d), 5000); }
            else { V3 n = unit(v3(a.p)), d = unit(v3(a.d)); double l = a.d[3]; b = h.r(l)*len(cross(n, d)); if (fabs(l) > h.a + h.S) l = copysign(h.a + h.S, l); x = solve(h, l, n, d, h.a + h.S, 5000); }
            if (x.side == 3) { missed++; check(o.n[3] == 3, "missed by the solver", o.n[3], 3); continue; }
            double e = fabs(1 - b/h.rho); int c = 0; while (e < edge[c]) c++;
            Bin &B = all[kind[i]][c]; B.n++;
            if (o.n[3] == 2 || x.side == 2) { B.open++; continue; }
            if (o.n[3] != x.side) { B.wrong++; continue; }
            double w = fmax(angle(v3(o.n), x.n), angle(v3(o.d), x.way));
            B.sum += w; if (!(w <= B.worst)) B.worst = w;
        }
    }
    printf("the shader against the solver, radians; %d rays pass by\n%-26s%-12s%6s%12s%12s%8s%12s\n", missed, "", "|1 - b/rho|", "rays", "mean", "worst", "wrong", "unresolved");
    for (int k = 0; k < 5; k++) for (int c = 0; c < 6; c++) { Bin &B = all[k][c]; if (!B.n) continue;
        printf("%-26s>= %-9g%6d%12.2e%12.2e%8d%12d\n", way[k], edge[c], B.n, B.sum/fmax(1, B.n - B.wrong - B.open), B.worst, B.wrong, B.open);
        check(B.worst <= allow[c], "angular error", B.worst, allow[c]); if (c < 5) check(!B.wrong, "rays to the wrong side", B.wrong, 0); if (c < 5) check(!B.open, "unresolved away from the rim", B.open, 0);
    }
}

static id<MTLRenderPipelineState> pipe(NSString *v, NSString *f, MTLPixelFormat c, MTLPixelFormat z) {
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new]; NSError *e = nil;
    d.vertexFunction = [lib newFunctionWithName:v]; d.fragmentFunction = [lib newFunctionWithName:f];
    d.colorAttachments[0].pixelFormat = c; d.depthAttachmentPixelFormat = z;
    id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:d error:&e];
    if (!p) { printf("pipeline: %s\n", e.localizedDescription.UTF8String); exit(1); } return p;
}
static id<MTLTexture> texture(MTLTextureType t, MTLPixelFormat f, int w, int h, bool mips) {
    MTLTextureDescriptor *d = [MTLTextureDescriptor new]; d.textureType = t; d.pixelFormat = f; d.width = w; d.height = h; d.mipmapLevelCount = mips ? 9 : 1;
    d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead; d.storageMode = MTLStorageModeShared; return [dev newTextureWithDescriptor:d];
}
// a box around the camera whose triangles are counter-clockwise from within, as a block's face towards him is; drawn with whg_face
static id<MTLTexture> cube(NSString *fs) {
    std::vector<float> v;
    for (int s = -1; s < 2; s += 2) for (int k = 0; k < 3; k++) {
        int a = (k+1)%3, b = (k+2)%3; float q[6][2] = {{-1,-1},{1,-1},{1,1},{-1,-1},{1,1},{-1,1}};
        for (int i = 0; i < 6; i++) { float p[3]; int j = s < 0 ? i : (i % 3 == 1 ? i + 1 : i % 3 == 2 ? i - 1 : i); p[k] = 7*s; p[a] = 7*q[j][0]; p[b] = 7*q[j][1]; v.insert(v.end(), p, p+3); }
    }
    id<MTLTexture> t = texture(MTLTextureTypeCube, MTLPixelFormatRGBA16Float, 256, 256, true);
    id<MTLRenderPipelineState> p = pipe(@"t_vs", fs, MTLPixelFormatRGBA16Float, MTLPixelFormatInvalid);
    id<MTLCommandBuffer> c = [queue commandBuffer];
    for (int f = 0; f < 6; f++) {
        MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor new]; d.colorAttachments[0].texture = t; d.colorAttachments[0].slice = wh_fault == 4 && f < 2 ? 1 - f : f;
        d.colorAttachments[0].loadAction = MTLLoadActionClear; d.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> x = [c renderCommandEncoderWithDescriptor:d]; float vp[16]; whg_face(f, vp, 0.3, 200);
        [x setRenderPipelineState:p]; [x setVertexBytes:v.data() length:v.size()*4 atIndex:0]; [x setVertexBytes:vp length:64 atIndex:1];
        [x setFrontFacingWinding:MTLWindingClockwise]; [x setCullMode:MTLCullModeBack];
        [x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:36]; [x endEncoding];
    }
    id<MTLBlitCommandEncoder> m = [c blitCommandEncoder]; [m generateMipmapsForTexture:t]; [m endEncoding]; [c commit]; [c waitUntilCompleted];
    return t;
}
static void faces() {
    float vp[16]; whg_face(3, vp, 0.5, 100);                    // depth is 1 at near, 0 at far
    auto z = [&](double w) { V3 p{0.1, -w, 0.2}; double c[4]; for (int i = 0; i < 4; i++) c[i] = vp[i]*p.x + vp[4+i]*p.y + vp[8+i]*p.z + vp[12+i]; return c[2]/c[3]; };
    near_("depth at near", z(0.5), 1, 1e-6); near_("depth at far", z(100), 0, 1e-6);
    id<MTLTexture> t = cube(@"t_fs"); std::vector<float> in;
    for (int i = 0; i < 2000; i++) { double y = 1 - 2*(i + .5)/2000, a = 2.39996*i, q = sqrt(1 - y*y); in.insert(in.end(), {(float)(q*cos(a)), (float)y, (float)(q*sin(a)), 0}); }
    struct F4 { float f[4]; }; auto o = compute<F4>(@"t_look", nullptr, 0, t, in.data(), 2000, 16); double worst = 0;
    for (int i = 0; i < 2000; i++) worst = fmax(worst, angle(v3(o[i].f), v3(&in[4*i])));
    printf("cube map drawn with whg_face and looked up again: worst %.4f, a texel is %.4f\n", worst, 2/256.);
    check(worst < 0.012, "cube faces", worst, 0);
}
// the mouth, drawn by mouth_vs and mouth_fs, each pixel against the solver
static void drawn(const char *picture) {
    const int W = picture ? 960 : 160, H = picture ? 640 : 100;
    for (int run = 0; run < (picture ? 1 : 4); run++) {
        int here = run != 1, there = run != 2; Hole h = Hole::make(1, 0.5, 0, 1);
        Mouth u{}; whg_matrix(here, there, u.m); if (wh_fault == 2) mirror(u.m, here);
        u.g = geo(h);
        V3 eye = picture ? V3{0.6, 0.3, 3} : run == 3 ? V3{0, 0, 2.6} : here ? V3{0.8, 0.35, run ? -2.6 : 2.6} : V3{3.2, -0.4, 0.9}, f = unit(V3{0.13, -0.08, 0.05} - eye), r = unit(cross(f, {0,1,0})), q = cross(r, f);
        if (picture || run == 3) f = unit(-1*eye), r = unit(cross(f, {0,1,0})), q = cross(r, f);
        double T = tan(0.5), as = (double)W/H, n = 0.05;        // reversed depth without a far plane, columns first
        V3 rows[4] = {(1/T/as)*r, (1/T)*q, {0,0,0}, f};
        for (int i = 0; i < 4; i++) { u.vp[i] = rows[i].x; u.vp[4+i] = rows[i].y; u.vp[8+i] = rows[i].z; } u.vp[14] = n;
        V3 R = (T*as)*r, Q = T*q; float inv[16] = {(float)R.x,(float)R.y,(float)R.z,0, (float)Q.x,(float)Q.y,(float)Q.z,0, 0,0,0,(float)(1/n), (float)f.x,(float)f.y,(float)f.z,0}; memcpy(u.inv, inv, 64); u.centre[3] = 1;
        u.centre[0] = -eye.x; u.centre[1] = -eye.y; u.centre[2] = -eye.z;
        id<MTLTexture> t = cube(picture ? @"t_land" : @"t_fs"), c = texture(MTLTextureType2D, MTLPixelFormatRGBA32Float, W, H, false), z = texture(MTLTextureType2D, MTLPixelFormatDepth32Float, W, H, false);
        MTLDepthStencilDescriptor *ds = [MTLDepthStencilDescriptor new]; ds.depthCompareFunction = MTLCompareFunctionGreaterEqual; ds.depthWriteEnabled = YES;
        MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor new]; d.colorAttachments[0].texture = c; d.colorAttachments[0].loadAction = MTLLoadActionClear;
        d.colorAttachments[0].clearColor = picture ? MTLClearColorMake(0.45, 0.65, 0.95, 0) : MTLClearColorMake(0,0,0,0); d.colorAttachments[0].storeAction = MTLStoreActionStore;
        d.depthAttachment.texture = z; d.depthAttachment.loadAction = MTLLoadActionClear; d.depthAttachment.clearDepth = 0; d.depthAttachment.storeAction = MTLStoreActionStore;
        id<MTLCommandBuffer> cb = [queue commandBuffer]; id<MTLRenderCommandEncoder> x = [cb renderCommandEncoderWithDescriptor:d];
        [x setRenderPipelineState:pipe(@"mouth_vs", @"mouth_fs", MTLPixelFormatRGBA32Float, MTLPixelFormatDepth32Float)]; [x setDepthStencilState:[dev newDepthStencilStateWithDescriptor:ds]];
        [x setFrontFacingWinding:MTLWindingCounterClockwise]; [x setCullMode:MTLCullModeNone];
        [x setVertexBytes:&u length:sizeof u atIndex:6]; [x setFragmentBytes:&u length:sizeof u atIndex:6]; [x setFragmentTexture:t atIndex:12];     // no distances: the far side is at infinity
        [x setFragmentTexture:texture(MTLTextureType2D, MTLPixelFormatR16Float, 64, 161 + 201, false) atIndex:8]; [x setFragmentTexture:texture(MTLTextureTypeCube, MTLPixelFormatDepth32Float, 4, 4, false) atIndex:13];
        [x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:36]; [x endEncoding]; [cb commit]; [cb waitUntilCompleted];
        std::vector<float> px(W*H*4), dz(W*H); [c getBytes:px.data() bytesPerRow:W*16 fromRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0]; [z getBytes:dz.data() bytesPerRow:W*4 fromRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0];
        if (picture) {
            FILE *o = fopen(picture, "wb"); fprintf(o, "P6\n%d %d\n255\n", W, H);
            for (int i = 0; i < W*H; i++) for (int k = 0; k < 3; k++) fputc((int)(255*fmin(1, fmax(0, px[4*i+k]))), o); fclose(o); return;
        }
        if (run == 3) {                                         // head on, without solver or matrix: what lies ahead, upright, right on the right
            auto P = [&](int x, int y) { return v3(&px[4*(y*W + x)]); };
            near_("the middle of the mouth shows what lies ahead", angle(P(W/2, H/2), {0,0,-1}), 0, 0.1);
            check(P(W/2 + 6, H/2).x > 0.1, "right of it: what is on the right", P(W/2 + 6, H/2).x, 0.4);
            check(P(W/2, H/2 - 6).y > 0.1, "above it: what is above", P(W/2, H/2 - 6).y, 0.4);
        }
        int in = 0, edgeoff = 0; double worst = 0, deep = 0;
        for (int y = 0; y < H; y++) for (int xx = 0; xx < W; xx++) {
            V3 dir = unit(f + (T*as*(2*(xx + .5)/W - 1))*r + (T*(1 - 2*(y + .5)/H))*q); double b = len(cross(eye, dir)); const float *P = &px[4*(y*W + xx)];
            if (fabs(b - 1) < 0.004) { edgeoff++; continue; }
            check((b < 1) == (P[3] >= 1), "covered pixel", P[3], b < 1);
            if (b >= 1) continue;
            Exit e = from_outside(h, eye, dir, 1e4); in++; float m[12]; whg_matrix(here, there, m);
            double at = -dot(eye, dir) - sqrt(1 - b*b); deep = fmax(deep, fabs(n/dz[y*W + xx] - at*dot(dir, f)));
            if (b < 0.7) worst = fmax(worst, angle(v3(P), apply(m, e.way)));      // nearer to the rim the colours are averages
        }
        printf("drawn, portals along %s and %s: %d pixels, way worst %.4f with b < 0.7 (texel 0.0078), distance worst %.1e, %d on the rim left out\n", here ? "x" : "z", there ? "x" : "z", in, worst, deep, edgeoff);
        check(in > 1000, "pixels of the mouth", in, 1000); check(worst < 0.03, "way of a pixel", worst, 0); check(deep < 1e-3, "distance of a pixel", deep, 0);
    }
}
static bool film;
#include "wormhole_mock.hpp"

int main(int n, char **v) {
    const char *pic = nullptr;
    for (int i = 1; i + 1 < n; i += 2) if (!strcmp(v[i], "--fault")) wh_fault = atoi(v[i+1]); else if (!strcmp(v[i], "--picture")) pic = v[i+1]; else if (!strcmp(v[i], "--film")) film = atoi(v[i+1]);
    if (!film) setenv("MCASM_WORMHOLE_THROAT", "1", 1), setenv("MCASM_WORMHOLE_LENSING", "0", 1); else setenv("MCASM_WORMHOLE_THROAT", "0.01", 1);
    pid_t kid = fork(); int off = 1; if (!kid) _exit(off_child()); waitpid(kid, &off, 0); check(!off, "switched off: no call into the game", off, 0);
    @autoreleasepool { begin(); if (pic) { drawn(pic); return 0; } if (!film) solver(), frames(), rays(), faces(), drawn(nullptr); module_(); }
    printf("%d checks, %d failed\n", done, bad); return bad != 0;
}
