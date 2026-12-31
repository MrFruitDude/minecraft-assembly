// bench/terrain_probe.m: what bench/terrain.py links into its measuring build. Once a view stands still and all of it is there,
// it counts what of the opaque terrain could be left out, then times frames that are alone on the GPU. Never in the game.
#import <Metal/Metal.h>
#import <objc/runtime.h>
#include <math.h>

extern int gfx_frame(void *fp);
extern int stream_ready(void);
#ifdef LISTS
extern void *gfx_lists;                 // stream.s of patch 01: a buffer
#endif
// Offsets of contract.inc: terrain.py stops when they are not these
enum { FP_CAMX = 192, FP_DRAWS = 224, FP_NDRAWS = 232 };
typedef struct { float o[3]; uint32_t quads; void *buf; uint32_t list, unused; } DR;
typedef struct { int16_t p[3]; uint8_t face, ao, u, v; uint16_t layer; uint8_t sky, blk, tint, flags; } MV;
_Static_assert(sizeof(DR) == 32 && sizeof(MV) == 16, "records");
enum { MOST = 16383, OTHER = 64, ALL = 127, CUTOUT = 8, WAVES = 3 };

static id<MTLCommandBuffer> sent;       // the frame's
static id<MTLBuffer> seen;              // one u64 for each draw of the second copy
static int encoders, calls, armed;      // armed = the draws of one copy, 0 when nothing is counted
static double width, height;

#define SWAP(cls, sel, ret, args, block) do { Method m = class_getInstanceMethod(cls, sel_registerName(sel)); \
    if (!m) { fprintf(stderr, "probe: no %s\n", sel); exit(3); } \
    __block ret (*old) args = (void *)method_getImplementation(m); SEL s = sel_registerName(sel); \
    method_setImplementation(m, imp_implementationWithBlock(block)); } while (0)

static void hook_draws(id encoder) {
    static int once; if (once++) return;
    SWAP(object_getClass(encoder), "drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:", void,
         (id, SEL, NSUInteger, NSUInteger, NSUInteger, id, NSUInteger),
         (^(id<MTLRenderCommandEncoder> me, NSUInteger t, NSUInteger n, NSUInteger it, id b, NSUInteger at) {
             if (armed) {
                 int i = calls++ - armed;
                 if (i >= 0 && i < armed) [me setVisibilityResultMode:MTLVisibilityResultModeBoolean offset:8 * i];
                 if (i == armed) [me setVisibilityResultMode:MTLVisibilityResultModeDisabled offset:0];
             }
             old(me, s, t, n, it, b, at); }));
}

__attribute__((constructor)) static void start(void) {
    @autoreleasepool {
        id<MTLCommandBuffer> c = [[MTLCreateSystemDefaultDevice() newCommandQueue] commandBuffer];
        SWAP(object_getClass(c), "renderCommandEncoderWithDescriptor:", id, (id, SEL, MTLRenderPassDescriptor *),
             (^id(id me, MTLRenderPassDescriptor *p) {
                 id<MTLTexture> d = p.depthAttachment.texture;
                 BOOL first = d && !encoders++;
                 if (first) { sent = me; width = d.width; height = d.height; if (armed) p.visibilityResultBuffer = seen; }
                 id e = old(me, s, p);
                 if (first) { p.visibilityResultBuffer = nil; hook_draws(e); }
                 return e; }));
    }
}

static int frame(void *fp) { encoders = calls = 0; return gfx_frame(fp); }

// The rules of patch 01 (stream.s FACING and build_list), written a second time
static int needed(const float *o, double base, double k) {
    double d = 0; int w = OTHER;
    for (int a = 0; a < 3; a++) { double x = fabs(o[a] + 8) + 8; d += x * x; }
    double m = base + d * k;
    for (int a = 0; a < 3; a++) { w |= (o[a] < m) << (2 * a + 1); w |= (o[a] + 16 > -m) << (2 * a); }     // x- x+ y- y+ z- z+
    return w;
}
static void cross(const MV *p, const MV *q, const MV *r, double n[3]) {
    double a[3], b[3];
    for (int i = 0; i < 3; i++) { a[i] = q->p[i] - p->p[i]; b[i] = r->p[i] - p->p[i]; }
    for (int i = 0; i < 3; i++) { int j = (i + 1) % 3, l = (i + 2) % 3; n[i] = a[j] * b[l] - a[l] * b[j]; }
}
static int direction(const MV *v, const double n1[3], const double n2[3]) {
    int axis = -1;
    if ((v[0].flags | v[1].flags | v[2].flags | v[3].flags) & WAVES) return OTHER;
    for (int i = 0; i < 3; i++) {
        int lo = 32767, hi = -32768;
        for (int j = 0; j < 4; j++) { lo = MIN(lo, v[j].p[i]); hi = MAX(hi, v[j].p[i]); }
        if (hi - lo > 256) return OTHER;
        if (n1[i] == 0 && n2[i] == 0) continue;
        if (axis >= 0) return OTHER;
        axis = i;
    }
    if (axis < 0) return OTHER;
    if (n1[axis] >= 32768 && n2[axis] >= 32768 && v->p[axis] >= 0) return 1 << (2 * axis + 1);
    if (n1[axis] <= -32768 && n2[axis] <= -32768 && v->p[axis] <= 4096) return 1 << (2 * axis);
    return OTHER;
}

static void count(char *fp) {
    uint32_t n = *(uint32_t *)(fp + FP_NDRAWS); DR *d = *(DR **)(fp + FP_DRAWS);
    const float *vp = (float *)fp; double *cam = (double *)(fp + FP_CAMX);
    double f = MIN(sqrt(vp[0] * vp[0] + vp[4] * vp[4] + vp[8] * vp[8]) * width, sqrt(vp[1] * vp[1] + vp[5] * vp[5] + vp[9] * vp[9]) * height) / 2, k = 1 / (32 * f);
    long quads = 0, away = 0, other = 0, cutout = 0, kept = 0, empty = 0, listed = 0, drawn = 0, wrong = 0, turn[3] = {0}, turnq[3] = {0};
    uint32_t *keep = calloc(n, 4), *full = calloc(n, 4);
    const uint16_t *lists = 0;
#ifdef LISTS
    if (gfx_lists) lists = ((__bridge id<MTLBuffer>)gfx_lists).contents;
#endif
    for (uint32_t i = 0; i < n; i++) {
        if (!d[i].buf) continue;
        id<MTLBuffer> b = (__bridge id<MTLBuffer>)d[i].buf; const MV *v = b.contents; uint32_t q = (uint32_t)(b.length / 64), left = d[i].quads;
        const uint16_t *at = d[i].list && lists ? lists + (d[i].list - 1) * 8l : 0;
        int want = needed(d[i].o, 2, k);
        full[i] = q; quads += q; drawn += left; listed += at != 0;
        for (int a = 0; a < 3; a++) { float o[3] = {d[i].o[0], d[i].o[1], d[i].o[2]}; o[a] -= 16; if (needed(o, 2, k) != want) turn[a]++, turnq[a] += q; }
        for (uint32_t j = 0; j < q; j++, v += 4) {
            double n1[3], n2[3], s1 = 0, s2 = 0;
            cross(v, v + 1, v + 2, n1); cross(v, v + 2, v + 3, n2);
            for (int a = 0; a < 3; a++) { double p = v->p[a] + 256. * d[i].o[a]; s1 += n1[a] * p; s2 += n2[a] * p; }
            int gone = s1 > 0 && s2 > 0, dir = direction(v, n1, n2);
            away += gone; other += dir == OTHER; cutout += (v->flags & CUTOUT) != 0;
            keep[i] += q > MOST || want == ALL || (dir & want);
            if (!at) continue;
            if (left && at[0] == 4 * j) {
                wrong += at[1] != 4 * j + 1 || at[2] != 4 * j + 2 || at[3] != 4 * j || at[4] != 4 * j + 2 || at[5] != 4 * j + 3;
                at += 6; left--;
            } else wrong += !gone;
        }
        if (at) wrong += left;
        kept += keep[i]; empty += !keep[i];
    }
    printf("terrain at %.1f %.1f %.1f looking %.2f %.2f %.2f in %.0fx%.0f, %.0f pixels a block at 1\n", cam[0], cam[1], cam[2], vp[3], vp[7], vp[11], width, height, f);
    printf("  opaque draws %u quads %ld | turned away %ld (%.1f %%) | patch 01 could leave %ld (%.1f %%), draws without any %ld | cutout %.1f %%, no direction %.1f %%\n",
           n, quads, away, 100. * away / quads, kept, 100. * kept / quads, empty, 100. * cutout / quads, 100. * other / quads);
    printf("  lists for that %.1f MB | sections whose directions change 16 blocks on, x y z: %ld %ld %ld, their quads %ld %ld %ld\n",
           kept * 12 / 1048576., turn[0], turn[1], turn[2], turnq[0], turnq[1], turnq[2]);
#ifdef LISTS
    printf("  patch 01 now: draws with a list %ld, quads drawn %ld (%.1f %%), quads wrong %ld\n", listed, drawn, 100. * drawn / quads, wrong);
#else
    (void)listed; (void)drawn; (void)wrong;
#endif
    // The same draws twice: the first copy fills the depth, a draw of the second shows whether any of its samples is in the picture
    int m = 0; uint32_t *who = calloc(n, 4);
    for (uint32_t i = 0; i < n; i++) if (d[i].quads && d[i].buf && d[i].quads <= MOST) who[m++] = i;
    if (m && m <= 8191) {
        DR *twice = malloc(2 * n * sizeof *d); memcpy(twice, d, n * sizeof *d); memcpy(twice + n, d, n * sizeof *d);
        seen = [sent.device newBufferWithLength:8 * m options:0];
        *(DR **)(fp + FP_DRAWS) = twice; *(uint32_t *)(fp + FP_NDRAWS) = 2 * n; armed = m;
        int skipped = frame(fp);
        armed = 0; *(DR **)(fp + FP_DRAWS) = d; *(uint32_t *)(fp + FP_NDRAWS) = n;
        [sent waitUntilCompleted];
        const uint64_t *r = seen.contents;
        long hid = 0, hidq = 0, both = 0, band[3] = {0}, bandq[3] = {0};
        for (int i = 0; i < m; i++) {
            uint32_t w = who[i]; double y = cam[1] + d[w].o[1]; int b = y < 0 ? 0 : y < 48 ? 1 : 2;
            if (r[i]) continue;
            hid++; hidq += full[w]; both += keep[w]; band[b]++; bandq[b] += full[w];
        }
        printf("  hidden sections%s %ld of %d draws (%.1f %%), %ld quads (%.1f %%) | below 0: %ld draws %ld quads, to 48: %ld, %ld, above: %ld, %ld\n",
               skipped || sent.status != MTLCommandBufferStatusCompleted ? " (FRAME FAILED)" : "", hid, m, 100. * hid / m, hidq, 100. * hidq / quads,
               band[0], bandq[0], band[1], bandq[1], band[2], bandq[2]);
        printf("  directions and hidden sections together could leave %ld quads (%.1f %%)\n", kept - both, 100. * (kept - both) / quads);
        free(twice); seen = nil;
    } else printf("  hidden sections: not counted, %d draws\n", m);
    free(who); free(keep); free(full); fflush(stdout);
}

static int order(const void *a, const void *b) { double x = *(double *)a, y = *(double *)b; return (x > y) - (x < y); }

int tp_gfx_frame(char *fp) {
    enum { STILL = 300, TIMED = 200 };
    static float vp[16]; static double cam[3], ms[TIMED]; static uint64_t what; static int still;
    uint32_t n = *(uint32_t *)(fp + FP_NDRAWS); DR *d = *(DR **)(fp + FP_DRAWS);
    uint64_t now = n; if (d) for (uint32_t i = 0; i < n; i++) now = now * 31 + d[i].quads;
    int same = n && stream_ready();
    for (int i = 0; i < 16; i++) same &= fabsf(vp[i] - ((float *)fp)[i]) < 1e-3f;
    for (int i = 0; i < 3; i++) same &= fabs(cam[i] - ((double *)(fp + FP_CAMX))[i]) < 0.01;
    if (still < STILL) same &= what == now;
    if (!same) { memcpy(vp, fp, sizeof vp); memcpy(cam, fp + FP_CAMX, sizeof cam); what = now; still = 0; return frame(fp); }
    still++;
    if (still == STILL) @autoreleasepool { count(fp); }
    int r = frame(fp);
    if (still > STILL && still <= STILL + TIMED) {
        [sent waitUntilCompleted];
        ms[still - STILL - 1] = (sent.GPUEndTime - sent.GPUStartTime) * 1000;
        if (still == STILL + TIMED) {
            qsort(ms, TIMED, sizeof *ms, order);
            printf("  GPU of a frame alone on it, ms: median %.3f, 10th to 90th of 100 %.3f to %.3f\n", ms[TIMED / 2], ms[TIMED / 10], ms[TIMED * 9 / 10]); fflush(stdout);
        }
    }
    return r;
}
