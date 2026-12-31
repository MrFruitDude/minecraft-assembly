// src/wormhole.s itself between stand-ins for the game: a portal along x at 100 160 100 in the Overworld, its exit along z at 12 70 14 in the
// Nether, one quad in each section below the exit. The stand-ins keep count of who loads, looks and draws, and _gfx_terrain draws the coloured box of
// cube() instead of blocks, so the mouth that _wh_draw makes can be held against the solver. Offsets: contract.inc, parity.inc, portal.inc
extern "C" {
unsigned dim_player, dim_place; unsigned *st_fast; alignas(16) unsigned char lvl_main[256];
void *player_pass_fn; int wh_unseen(int, int, int, int);
struct Veil { unsigned dim, n, step, soft; struct { int x, y, z; unsigned short is, drawn; } c[23*24]; } **mesh_veil;      // VE of wormhole.inc
struct Pair { unsigned home, dest, axis, axis2; float rho; int gap[3]; double at[3], far_[3]; int exit[3], gap2; const Veil *there, *here; int floor, floor2, block[3], gap4[3]; };      // WP of whcross.inc
int wh_pair(Pair *); float wh_length(void); void wh_set_length(float); void wh_exchange(void);
int wh_hides(double, double, double), wh_shown(void); extern unsigned wh_in; extern float wh_at[4];       // of whcross.s: he is within, n and l
void wh_update(const void *pl); void wh_prepass(void *cmd, const void *fp); void *wh_draw(void *enc, const void *fp, void *cmd); void *wh_compose(void *enc, const void *fp, void *cmd);
}
struct Draw { float x, y, z; unsigned quads; void *buf; long pad; };
static struct { int calls, load, area, areaR, areaSlot, look, lookR, reach, ready, find, terrain, wrong, most, clouds, off, swaps; bool there, broken; int hole, marks, late; double away; } mk;
static std::vector<unsigned char> chunk_portal(296576), chunk_empty(296576), chunk_far(296576);
static const int OWN = 9;                       // the radius he plays with
enum { GRASS = 8, OBS = 49, DIRT = 50 };
static const int PORT[3] = {101, 161, 100}, EXIT[3] = {12, 71, 14};
extern "C" {
int st_find(const char *s) { mk.calls++; return strstr(s, "=x]") ? 5001 : strstr(s, "portal") ? 5002 : strstr(s, "obsidian") ? OBS : strstr(s, ":dirt") && !strstr(s, "path") ? DIRT : 60; }
void *st_rec(int s) { static unsigned short r[16]; r[0] = s; return r; }
int stream_touch(int x, int y, int z, int again) { if (dim_place != 0 || z != 100 || x < 98 || x > 103 || y < 158 || y > 163) mk.wrong++; if (again == 1) { mk.marks++; mk.late = 2*19 + 1; } return again == 2 ? 0 : mk.late > 0 && mk.late--; }    // two frames until the meshes are there
int world_get_block(int x, int y, int z) {      // here the lowest row is in the ground, one corner is missing and somebody's obsidian is beside it
    if (dim_place) { if (x != 12 || z < 12 || z > 15 || y < 69 || y > 73) return 0; return z > 12 && z < 15 && y > 69 && y < 73 ? 5002 : OBS; }
    if (z == 100 && x >= 100 && x < 102 && y >= 160 && y < 163) return mk.broken ? 0 : 5001;
    if (z == 100 && x >= 99 && x < 103 && y >= 159 && y < 164 && (x != 99 || y != 163)) return OBS;
    if (z == 100 && x == 98 && y == 160) return OBS;
    return y > 159 ? 0 : y == 159 ? GRASS : DIRT; }
void *world_get_chunk(int cx, int cz) { mk.calls++; return dim_place ? chunk_far.data() : cx == 6 && cz == 6 ? chunk_portal.data() : chunk_empty.data(); }
int world_neighbors(int cx, int cz, void **o) { for (int i = 0; i < 9; i++) o[i] = chunk_empty.data(); return 1; }
int stream_lit(int, int) { return 1; }
int port_rect(void *, const int *at, int *rc) {
    if (dim_place == 0) { const int r[6] = {100, 160, 100, 2, 3, 1}; memcpy(rc, r, 24); }
    else { if (at[0] != EXIT[0] || at[1] != EXIT[1] || at[2] != EXIT[2]) mk.wrong++; const int r[6] = {12, 70, 13, 2, 3, wh_fault == 5}; memcpy(rc, r, 24); }
    return 1; }
void port_plan(void *, const int *, const double *at, int *pt, int w4, float w, float h) {
    if (at[0] != 101 || at[1] != 161.5 || at[2] != 100.5 || w4 || w != 0.6f || h != 1.8f) mk.wrong++; pt[0] = 1; pt[1] = 1; pt[2] = 12; pt[3] = 161; pt[4] = 12; pt[5] = 0; }
static int as_ = -1; int dim_as(int d) { int o = as_; as_ = d; return o; }
int save_find(const char *, int cx, int cz, int r, long *, int room) { mk.find++; if (as_ != 1 || cx != 0 || cz != 0 || r != 2 || room != 65536) mk.wrong++; return 1; }
int port_near(const int *pt, const long *, int n, int *out) { if (pt[0] != 1) mk.wrong++; if (!n) return 0; memcpy(out, EXIT, 12); return 1; }
int save_absent(int cx, int cz) { if (as_ != 1) mk.wrong++; mk.off = std::max(mk.off, cx); return mk.hole && cx == mk.hole && cz == 0; }
int dim_enter(int d) { if (d == (int)dim_place) return dim_place; if (!mk.there) return -1; int o = dim_place; dim_place = d; *(int *)(lvl_main + 8) = d; *(int *)(lvl_main + 16) = d ? 8 : 1; return o; }
int dim_load(int d) { mk.load++; if (dim_place != 0 || d != 1) mk.wrong++; mk.there = true; return 0; }
int dim_area(int d, int slot, int cx, int cz, int r) { mk.area++; if (r) mk.areaR = r, mk.areaSlot = slot; if (dim_place != 0 || d != 1) mk.wrong++; if (r && (cx != 0 || cz != 0)) mk.wrong++; return 0; }
int dim_look(int d, int cx, int cz, int r) {    // as if he stood there: it is loaded, and its meshes are made by the ordinary jobs
    if (dim_place != dim_player || d == (int)dim_player || !mk.there || (r && !mk.swaps && (cx != 0 || cz != 0))) mk.wrong++;
    if (!mk.look++ && (!mesh_veil || mesh_veil[0] || !mesh_veil[1] || mesh_veil[1]->dim != 1 || mesh_veil[1]->n != 20 || mesh_veil[1]->step != 1)) mk.wrong++;
    mk.lookR = r; if (!r) mk.there = false; return 0; }
unsigned stream_ahead;
int stream_ready(void) { if (dim_place != 1) mk.wrong++; return ++mk.ready > 3; }
struct Reach { long reach, radius; }; Reach stream_reach(void) { if (dim_place == dim_player) return {OWN, OWN}; mk.reach = mk.swaps ? OWN : mk.lookR; return {mk.reach, mk.reach}; }
void bc_camera(const double *eye, float *out) { if (!mk.swaps && (dim_place != 1 || eye[0] != 12.5 || eye[1] != 71.5 || eye[2] != 14)) mk.wrong++; for (int i = 0; i < 12; i++) out[i] = 0.01f*i; }
double cl_opt_d(const char *) { return 0.5; }
int cl_opt_i(const char *s) { return !strcmp(s, "renderClouds") ? 2 : !strcmp(s, "cloudRange") ? 128 : !strcmp(s, "horizonWormholeThroat") ? 800 : (mk.wrong++, 0); }
static double place_[3];                         // from where the far side is drawn, from its exit's centre: the clouds are asked for first
static int resting; static long cloud_[14];     // the clouds over there: drawn from the list that rests, and put back
void clouds_other(void) { resting ^= 1; }
void *clouds_frame(const unsigned char *fp, const unsigned char *sk, int fast, int range, long, float) { mk.clouds++; if (!resting || fast || range != 128 || sk[544] != 77) mk.wrong++;
    const double *c = (const double *)(fp + 192), e[3] = {12.5, 71.5, 14}; for (int i = 0; i < 3; i++) place_[i] = c[i] - e[i]; double r = sqrt(place_[0]*place_[0] + place_[1]*place_[1] + place_[2]*place_[2]); mk.away = std::max(mk.away, r); if (r > (film ? 2.2501 : 0)) mk.wrong++; return cloud_; }
void sky_eval(const unsigned char *si, unsigned char *sk) { if (!mk.swaps && (*(int *)(si + 64) != 1 || *(int *)(si + 68) != mk.reach || *(int *)(si + 72) != 128 || *(int *)(si + 100) != -2 || *(int *)(si + 164) || *(int *)(si + 184) != 1)) mk.wrong++; memset(sk, 0, 1952); sk[544] = 77; *(int *)(sk + 1616) = 64; }
void gfx_handles(void **o) {
    static id<MTLDepthStencilState> z; if (!z) { MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new]; d.depthCompareFunction = MTLCompareFunctionGreaterEqual; d.depthWriteEnabled = YES; z = [dev newDepthStencilStateWithDescriptor:d]; }
    o[0] = (__bridge void *)dev; o[1] = (__bridge void *)z; }
void gfx_terrain(void *enc, const unsigned char *uni, const Draw *d, int n, const unsigned char *sk, const Draw *wet, int nwet, const void *cd);
struct Two { unsigned long w, h; }; Two gfx_pass(void **o);
void *gfx_more_fn; void lod_face(void *, const void *) {}
int (*lod_beside_fn)(double *, unsigned long *); int lod_beside(unsigned char *) { mk.wrong++; return 0; }      // the far side here is the Nether, which has none
void stream_meshed(unsigned long *, int, int) { mk.wrong++; }
void hr_side(void) { mk.wrong++; } void hr_airs(void) { mk.wrong++; } void hr_exchange(void) { mk.wrong++; }        // no rays here
void rt_panic(const char *s) { printf("%s\n", s); exit(1); }
}
static MTLRenderPassDescriptor *pass_; static id<MTLTexture> depth_; static unsigned char hisky[1952]; static int nown;
Two gfx_pass(void **o) { o[0] = (__bridge void *)pass_; o[1] = (__bridge void *)pass_.colorAttachments[0]; o[2] = (__bridge void *)pass_.depthAttachment; o[3] = (__bridge void *)depth_; return {320, 200}; }
static std::vector<float> box_;                 // cube()'s triangles
static id<MTLRenderPipelineState> box_pipe;
void gfx_terrain(void *enc, const unsigned char *uni, const Draw *d, int n, const unsigned char *sk, const Draw *, int nwet, const void *cd) {
    id<MTLRenderCommandEncoder> x = (__bridge id<MTLRenderCommandEncoder>)enc; bool own = sk == hisky;
    if (nwet || sk[544] != uni[240 + 544] || resting) mk.wrong++;
    if (own) { nown++; if (n || cd || !film) mk.wrong++; } else {
    mk.terrain++; mk.most = std::max(mk.most, n); if (uni[240 + 544] != 77 || !cd || cd == (void *)cloud_) mk.wrong++;
    if ((n < 1) != (((const float *)uni)[7] > 0.5f)) mk.wrong++;     // all sections are below the exit: the face upwards has none
    for (int i = 0; i < n; i++) {               // sections of 16 around 12.5 71.5 14, none farther than two rings around what was asked for
        double a = (d[i].x + place_[0] + 12.5)/16, b = (d[i].y + place_[1] + 71.5 + 64)/16, c = (d[i].z + place_[2] + 14)/16, q = place_[0] ? 1e-5 : 0;
        for (double *v : {&a, &b, &c}) { if (fabs(*v - round(*v)) > q) mk.wrong++; *v = round(*v); }
        if ( a*a + c*c > (mk.lookR + 2)*(mk.lookR + 2) || b < 0 || b > 7 || d[i].quads != 1) mk.wrong++;
    } }
    void *o[2]; gfx_handles(o); [x setDepthStencilState:(__bridge id<MTLDepthStencilState>)o[1]];
    float at[16]; memcpy(at, uni, 64); if (!own) for (int k = 0; k < 4; k++) at[12+k] -= at[k]*place_[0] + at[4+k]*place_[1] + at[8+k]*place_[2];      // the box stands around the exit, wherever it is seen from
    [x setRenderPipelineState:box_pipe]; [x setVertexBytes:box_.data() length:box_.size()*4 atIndex:0]; [x setVertexBytes:at length:64 atIndex:1];
    [x setFrontFacingWinding:MTLWindingClockwise]; [x setCullMode:MTLCullModeBack]; [x drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:36];
}
static int off_child() {                        // without the variable: not one call into the game, nothing drawn
    unsetenv("MCASM_WORMHOLES"); double pl[64] = {101, 160, 104}; char fp[544] = {};
    for (int i = 0; i < 1000; i++) { wh_update(pl); wh_prepass(nullptr, fp); if (wh_draw(nullptr, fp, nullptr) || wh_compose(nullptr, fp, nullptr)) return 1; }
    return mk.calls + mk.load + mk.find + mk.look ? 1 : 0;
}
static void module_() {
    setenv("MCASM_WORMHOLES", "1", 1); static unsigned fast[6000]; st_fast = fast; for (int s : {GRASS, OBS, DIRT}) fast[s] = 0x10000;
    *(int *)(lvl_main + 0) = -64; *(int *)(lvl_main + 12) = 1; *(int *)(lvl_main + 16) = 1; *(int *)(lvl_main + 112) = -64;
    for (auto *c : {&chunk_portal, &chunk_empty, &chunk_far}) *(int *)(c->data() + 8) = 4;
    ((int *)chunk_portal.data())[0] = 6; ((int *)chunk_portal.data())[1] = 6;
    unsigned short *cells = (unsigned short *)(chunk_portal.data() + 1664);
    for (int y = 160; y < 163; y++) for (int x = 100; x < 102; x++) cells[(y + 64) << 8 | (100 & 15) << 4 | (x & 15)] = 5001;
    for (int s = 0; s < 8; s++) { struct { void *buf; unsigned quads; } m{&mk, 1}; memcpy(chunk_far.data() + 800 + 32*s, &m, 12); }     // CH_MESH
    double pl[64] = {101.3, 160, 120}; int frames = 0;
    auto run = [&](int n) { for (int i = 0; i < n; i++) { @autoreleasepool { wh_update(pl); } if (dim_place != 0) mk.wrong++; } frames += n; };
    mk.hole = 4; run(400); check(!mk.load && mk.find > 0, "a chunk 4 away is not saved: no look", mk.load, 0);
    mk.hole = 0; while (!mk.load && frames < 2000) run(1);
    check(mk.load == 1 && mk.areaR == 7 && mk.areaSlot == 0, "all are saved: radius 7, a slot that does not tick", mk.areaR, 7);
    while (!mk.look && frames < 9000) run(1);
    check(mk.look == 1 && mk.lookR == 5 && mk.area == 2, "its meshes are asked for as far as they get light, and that holds the level instead of the area", mk.lookR, 5);
    while (mk.ready < 4 && frames < 9000) run(1);
    mk.hole = 8; run(40); check(mk.look == 2 && mk.lookR == 6 && mk.off == OWN + 2, "from 19 blocks as far as all is saved with two rings around it", mk.lookR, 6);
    pl[2] = 106; run(1); check(mk.look == 3 && mk.lookR == OWN, "from 5 blocks as far as he sees, whatever it takes", mk.lookR, OWN); mk.hole = 0;
    // the picture, with the game's formats
    float q[6][2] = {{-1,-1},{1,-1},{1,1},{-1,-1},{1,1},{-1,1}};
    for (int s = -1; s < 2; s += 2) for (int k = 0; k < 3; k++) for (int i = 0; i < 6; i++) {
        int a = (k+1)%3, b = (k+2)%3, j = s < 0 ? i : (i % 3 == 1 ? i + 1 : i % 3 == 2 ? i - 1 : i); float p[3]; p[k] = 7*s; p[a] = 7*q[j][0]; p[b] = 7*q[j][1]; box_.insert(box_.end(), p, p+3); }
    box_pipe = pipe(@"t_vs", @"t_half", MTLPixelFormatBGRA8Unorm, MTLPixelFormatDepth32Float);
    const int W = 320, H = 200; char fp[544] = {}; const double R = 2.25; V3 mid{101, 161.5, 100.5}, eye = mid + R*V3{0.6, 0.4, 2.6}, f = unit(mid - eye), r = unit(cross(f, {0,1,0})), u = cross(r, f);
    float *vp = (float *)fp; double T = tan(0.6), as = (double)W/H; V3 rows[4] = {(1/T/as)*r, (1/T)*u, {0,0,0}, f};
    for (int i = 0; i < 4; i++) { vp[i] = rows[i].x; vp[4+i] = rows[i].y; vp[8+i] = rows[i].z; } vp[14] = 0.05;
    double cam[3] = {eye.x, eye.y, eye.z}; memcpy(fp + 192, cam, 24); long some = 1; memcpy(fp + 224, &some, 8); fp[232] = 1;
    hisky[544] = 78; void *hs = hisky; memcpy(fp + 448, &hs, 8);
    id<MTLTexture> c = texture(MTLTextureType2D, MTLPixelFormatBGRA8Unorm, W, H, false), z = texture(MTLTextureType2D, MTLPixelFormatDepth32Float, W, H, false);
    depth_ = z;
    auto frame = [&]() -> bool { @autoreleasepool {
        id<MTLCommandBuffer> cb = [queue commandBuffer];
        MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor new]; d.colorAttachments[0].texture = c; d.colorAttachments[0].loadAction = MTLLoadActionClear; d.colorAttachments[0].storeAction = MTLStoreActionStore;
        d.depthAttachment.texture = z; d.depthAttachment.loadAction = MTLLoadActionClear; d.depthAttachment.clearDepth = 0; d.depthAttachment.storeAction = MTLStoreActionStore;
        pass_ = d; wh_prepass((__bridge void *)cb, fp); bool split = d.colorAttachments[0].texture != c; check(!split || film, "flat space: into the frame itself", split, 0);
        id<MTLRenderCommandEncoder> x = [cb renderCommandEncoderWithDescriptor:d]; [x setFrontFacingWinding:MTLWindingCounterClockwise];
        void *e = wh_draw((__bridge void *)x, fp, (__bridge void *)cb); check(!e || !split, "bent space: nothing before the end of the world", 1, 0);
        void *f = wh_compose((__bridge void *)x, fp, (__bridge void *)cb); check(!!f == split, "but after it", !!f, split); if (f) x = (__bridge id<MTLRenderCommandEncoder>)f;
        check(d.colorAttachments[0].texture == c && d.depthAttachment.texture == z && d.colorAttachments[0].loadAction == MTLLoadActionClear && d.depthAttachment.loadAction == MTLLoadActionClear, "the frame's pass is as it was", 0, 1);
        [x endEncoding]; [cb commit]; [cb waitUntilCompleted]; if (cb.error) check(false, "GPU", 1, 0);
        return e || f;
    } };
    int veiled = 0;
    for (int i = 0; i < (film ? 86 : 14); i++) { run(1); bool drew = frame(); veiled += !!mesh_veil[0];
        check(drew == (veiled > 3) && !veiled == (i < 6) && drew == wh_shown() && (nown == 0) == !(film && drew) && (!nown || nown >= 6), "drawn once all six faces and the meshes without the portal are there, and only then the own side", drew, veiled); }
    std::vector<unsigned char> px(W*H*4); [c getBytes:px.data() bytesPerRow:W*4 fromRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0];
    Hole h = film ? Hole::make(R, 0.005*R, 0.05*R, 300*R) : Hole::make(R, 0.5*R, 0, R); float m[12]; whg_matrix(1, 0, m); int in = 0, round = 0, wrong = 0; double worst = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        V3 dir = unit(f + (T*as*(2*(x + .5)/W - 1))*r + (T*(1 - 2*(y + .5)/H))*u), p = eye - mid; double b = len(cross(p, dir)); unsigned char *P = &px[4*(y*W + x)];
        if (film && b > 1.4*R && dot(p, dir) < 0) { round++; wrong += P[0] || P[1] || P[2]; if (getenv("WH_ROWS") && (P[0]||P[1]||P[2])) printf("%d %d b %.3f  %d %d %d\n", x, y, b, P[0], P[1], P[2]); }     // the frame's own picture, where nothing has been drawn
        if (b > 0.7*R) continue; in++;
        double lo = 0, hi = 9*R; for (int i = 0; i < 60; i++) { double q = (lo+hi)/2; (h.r(h.a + q) < len(p) ? lo : hi) = q; }     // with bent space he is in it already
        Exit e = film ? solve(h, h.a + hi, p, dir, h.a + h.S, 1e4) : from_outside(h, p, dir, 1e4);
        V3 at = h.rout*apply(m, e.n), w = apply(m, e.way); double t = 1e9;      // the box the far side's picture is of is 7 blocks from the exit
        for (int k = 0; k < 3; k++) { double A = (&at.x)[k], D = (&w.x)[k]; if (D != 0) t = fmin(t, ((D > 0 ? 7 : -7) - A)/D); }
        V3 hit = at + t*w; int edge = 0; for (int k = 0; k < 3; k++) edge += fabs((&hit.x)[k]) > 6.9; if (edge > 1) continue;     // on an edge of the box a texel mixes two distances
        worst = fmax(worst, angle({P[2]/127.5 - 1, P[1]/127.5 - 1, P[0]/127.5 - 1}, hit));
    }
    printf("wormhole.s between stand-ins: up to %d meshes a face, %d frames, %d faces, %d pixels, way worst %.4f\n", mk.most, frames, mk.terrain, in, worst);
    check(mk.clouds == mk.terrain, "each of them with the clouds over there", mk.clouds, mk.terrain);
    check(in > 1000 && worst < 0.03, "the module's own mouth", worst, 0); check(film ? nown >= 6 : !nown, "faces of the own side", nown, film ? 6 : 0);
    if (film) check(round > 1000 && !wrong, "round it: the frame's picture", wrong, 0);
    fp[232] = 0; check(frame(), "no terrain before the camera: the mouth alone", 0, 1); fp[232] = 1;
    // in the throat, before its middle and beyond it: he came from +z, so ahead, towards -z, is the far side in both
    for (double off : {0.6, -0.4}) {
        V3 n = unit({0.25, 0.3, 1}), e2 = mid + R*n; double part = off, at_[3] = {e2.x, e2.y, e2.z}; memcpy(fp + 192, at_, 24); wh_in = 1; wh_at[0] = n.x; wh_at[1] = n.y; wh_at[2] = n.z; wh_at[3] = part*h.a/R; check(frame(), "within the mouth it is drawn", 0, 1);
        mk.away = 0; for (int i = 0; i < 16; i++) frame(); check(film ? mk.away > 0.98*R : !mk.away, "close to the exit it is drawn from where his eyes are there", mk.away, film ? R : 0);
        [c getBytes:px.data() bytesPerRow:W*4 fromRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0];
        double far = 0; int seen = 0; wh_in = 0;
        for (int y = 0; y < H; y += 5) for (int x = 0; x < W; x += 5) {
            V3 dir = unit(f + (T*as*(2*(x + .5)/W - 1))*r + (T*(1 - 2*(y + .5)/H))*u); if (dot(n, dir) > 0 || len(cross(n, dir)) > 0.7) continue;
            unsigned char *P = &px[4*(y*W + x)]; Exit e = solve(h, h.a*part, n, dir, h.a + h.S, 1e4); V3 at = h.rout*apply(m, e.n), w = apply(m, e.way); double t = 1e9; seen++; if (e.side != 1) far = 9;
            for (int k = 0; k < 3; k++) { double A = (&at.x)[k], D = (&w.x)[k]; if (D != 0) t = fmin(t, ((D > 0 ? 7 : -7) - A)/D); }
            far = fmax(far, angle({P[2]/127.5 - 1, P[1]/127.5 - 1, P[0]/127.5 - 1}, at + t*w)); }
        printf("within the throat, %.1f of the way from its middle: %d pixels, way worst %.4f\n", off, seen, far); check(seen > 1000 && far < 0.03, "within the mouth: the far side ahead", far, 0);
    }
    // Nothing of it on the screen: the frame is drawn as without it, and never while one pixel is bent (wh_share of the shader, or through the ball)
    if (film) {
        int none = 0, must = 0, bad = 0, late = 0; unsigned seed = 7; auto rnd = [&] { seed = seed*1664525 + 1013904223; return (seed >> 8)/16777216.0; };
        float keep[16]; memcpy(keep, vp, 64); double fade = wh_fault == 6 ? 24 : 16, behind = wh_fault == 7 ? 2.2 : 1.95;
        for (int k = 0; k < 600; k++) {
            double D = k % 3 ? 1.2 + 6*rnd() : 16 + 12*rnd(), a = 2*M_PI*rnd(), y = 2*rnd() - 1, tn = tan(0.3 + 0.4*rnd()); V3 n = unit({cos(a), 0.7*y, sin(a)}), e2 = mid + (R*D)*n;
            a = 2*M_PI*rnd(); V3 look = unit({cos(a), 1.6*rnd() - 0.8, sin(a)}); if (k & 1) look = unit(look + 1.5*n);      // half of them more or less away from it
            V3 si = unit(cross(look, {0,1,0})), up = cross(si, look), sway = 0.1*V3{rnd() - .5, rnd() - .5, rnd() - .5}, row[4] = {(1/tn/as)*si, (1/tn)*up, {0,0,0}, look};
            for (int i = 0; i < 4; i++) { vp[i] = row[i].x; vp[4+i] = row[i].y; vp[8+i] = row[i].z; vp[12+i] = -dot(row[i], sway); } vp[14] = 0.05;
            double at_[3] = {e2.x, e2.y, e2.z}; memcpy(fp + 192, at_, 24); bool drew = frame(), bent = false, close = false; V3 to = mid - (e2 + sway); double d = len(to)/R;
            for (int j = 0; j <= 50; j++) for (int i = 0; i <= 80; i++) {
                V3 w = unit(look + (tn*as*(i/40.0 - 1))*si + (tn*(1 - j/25.0))*up); double t = atan2(len(cross(w, to)), dot(w, to)), b = d*sin(t);
                bent |= (t < M_PI/2 && b < 1) || (b < fade && !(d >= 3 && t >= behind)); close |= t < 2 || d < 3.05; }
            none += !drew; bad += bent && !drew; must += !close; late += !close && drew; }
        printf("not on the screen: %d of 600 frames without it\n", none);
        check(none > 60 && must > 40 && !bad && !late, "bent pixels in a frame without the mouth, or the other way round", bad, late); memcpy(vp, keep, 64);
    }
    // what is hidden
    Veil &v = *mesh_veil[0]; int grass = 0, port = 0, rest = 0;
    for (unsigned i = 0; i < v.n; i++) { auto &c = v.c[i]; if (c.z != 100 || c.x < 99 || c.x > 102 || c.is != world_get_block(c.x, c.y, c.z)) mk.wrong++; (c.is == 5001 && !c.drawn ? port : c.y == 159 && c.is == OBS && c.drawn == GRASS ? grass : c.is == OBS && !c.drawn ? rest : mk.wrong)++; }
    check(port == 6 && grass == 4 && rest == 9 && v.n == 19 && v.dim == 0 && v.step == 0, "the portal, 13 blocks of its frame, the lowest row as grass", v.n, 19);
    check(mk.marks == 19 && wh_hides(101, 161, 100.5) && wh_hides(101, 161, 101.4) && !wh_hides(101, 161, 104) && !wh_hides(101, 166, 100.5), "their meshes are asked for, particles near them hidden", mk.marks, 19);
    // what he walks through. The function keeps x0-x5 and answers in w9
    auto pass = [&](int st, int x, int y, int zz, double feet, const double *who) { register long r1 asm("x1") = st, r2 asm("x2") = x, r3 asm("x3") = y, r4 asm("x4") = zz, r5 asm("x5") = (long)who, r9 asm("x9") = (long)player_pass_fn;
        double old = who[1]; ((double *)who)[1] = feet; asm volatile("blr x9" : "+r"(r9), "+r"(r1), "+r"(r2), "+r"(r3), "+r"(r4), "+r"(r5) :: "x0", "x6", "x7", "x8", "x10", "x11", "x12", "x13", "x14", "x15", "x16", "x17", "x30", "d0", "d1", "memory", "cc");
        ((double *)who)[1] = old; if (r1 != st || r2 != x || r3 != y || r4 != zz || r5 != (long)who) mk.wrong++; return (int)r9; };
    double other[64]; memcpy(other, pl, sizeof other);
    check(player_pass_fn && pass(OBS, 99, 161, 100, 160, pl) && pass(OBS, 102, 160, 100, 163, pl), "he goes through the sides", 0, 1);
    check(pass(OBS, 100, 163, 100, 160, pl) && pass(OBS, 100, 163, 100, 163.9, pl) && pass(OBS, 100, 163, 100, 164, pl), "the top lets him through, from above too", 0, 1);
    check(!pass(OBS, 100, 159, 100, 158, pl) && !pass(OBS, 98, 160, 100, 160, pl) && !pass(OBS, 99, 161, 100, 160, other) && !pass(1, 99, 161, 100, 160, pl), "not through what is seen, nor does anybody else", 0, 1);
    check(wh_unseen(99, 161, 100, OBS) && !wh_unseen(99, 159, 100, OBS) && !wh_unseen(99, 161, 101, OBS) && !wh_unseen(99, 161, 100, 1), "what is not seen", 0, 1);
    memcpy(fp + 192, cam, 24); long none = 0; memcpy(fp + 224, &none, 8); check(!frame(), "the title: no mouth", 1, 0); memcpy(fp + 224, &some, 8);
    // what whcross.s asks of it: both places, and that they change places
    Pair a{}, b{}, c2{}; check(wh_pair(&a) && a.home == 0 && a.dest == 1 && a.axis == 1 && a.axis2 == 0 && a.rho == 2.25f && a.at[0] == 101 && a.at[1] == 161.5 && a.at[2] == 100.5 && a.far_[0] == 12.5 && a.far_[1] == 71.5 && a.far_[2] == 14
          && !memcmp(a.exit, EXIT, 12) && a.here == mesh_veil[0] && a.there == mesh_veil[1], "both sides of the pair", a.rho, 2.25);
    check(sizeof(Pair) == 144 && a.floor == 160 && a.floor2 == 70 && a.block[1] >= 160 && a.block[1] < 163 && a.block[2] == 100, "the floors, and a block of the portal here", a.floor, 160);
    { float h = wh_length(); wh_set_length(3); check(wh_length() == 3, "another length at once", wh_length(), 3); wh_set_length(h); }
    mk.swaps = 1; dim_player = dim_place = 1; *(int *)(lvl_main + 8) = 1; wh_exchange();
    check(wh_pair(&b) && b.home == 1 && b.dest == 0 && b.axis == 0 && b.axis2 == 1 && !memcmp(b.at, a.far_, 24) && !memcmp(b.far_, a.at, 24) && b.here == a.there && b.there == a.here && wh_shown() && dim_place == 1, "gone through: there is here, and the mouth is drawn", b.home, 1);
    dim_player = dim_place = 0; *(int *)(lvl_main + 8) = 0; wh_exchange();
    check(wh_pair(&c2) && !memcmp(c2.at, a.at, 48) && c2.home == 0 && c2.dest == 1 && c2.here == a.here && c2.there == a.there && !memcmp(c2.exit, a.exit, 12) && !resting, "and back: all as before", c2.home, 0);
    check(wh_hides(101, 161, 100.5) && !wh_hides(101, 161, 104), "with what is hidden", 0, 1); mk.swaps = 0;
    mk.broken = true; run(1); check(!mesh_veil[0] && mk.marks == 38 && mk.there && frame(), "a broken portal: shown again, the mouth stays until the meshes are there", mk.marks, 38);
    check(!wh_pair(&a), "and nobody goes through any more", 1, 0);
    int k = 0; while (mk.there && k < 100) run(1), k++;
    check(k > 1 && k < 10 && !mk.lookR && !wh_shown() && !player_pass_fn && !wh_unseen(99, 161, 100, OBS) && !frame() && !wh_hides(101, 161, 100.5), "then all goes with it", mk.lookR, 0);
    check(!mk.wrong, "arguments and places the module gave", mk.wrong, 0);
}
