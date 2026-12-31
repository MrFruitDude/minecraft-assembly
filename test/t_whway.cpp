// The way through the throat (src/whway.s) against an integrator that knows none of its formulas: Runge and Kutta's fourth order for
//   l'' = 0,   n'' = -|n'|^2 n,   and for whatever is carried along   B' = (B.n) n' - (B.n') n
// Usage: t_whway [--fault N]     1 the turn has the wrong sense, 2 the exchange is a mirror, 3 the view's roll is left out, 4 the way across counts twice
#include "wormhole_ref.hpp"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
struct WS { double l; V3 n; double f[9]; double pad[1]; };
struct WQ { V3 v; double rho, de; unsigned walk, p; V3 up; double pad; };
static_assert(sizeof(WS) == 112 && sizeof(WQ) == 80, "whway.inc");
extern "C" { void whw_move(WS *, const WQ *, double); double whw_rate(const WS *, const WQ *); void whw_swap(WS *, const float *); double whw_enter(const double *, const double *, double);
void whw_look(const double *, const float *, float *); void whw_upright(const double *, double *); void whg_matrix(int, int, float *); }
static int fault, bad, checks; static double worst[16];
static void check(bool ok, const char *what, double by = 0) { checks++; if (!ok && bad++ < 12) printf("failed: %s, off by %g\n", what, by); }
static void near(int k, double by, double most, const char *what) { worst[k] = fmax(worst[k], by); check(by <= most, what, by); }
static double rnd(double a = -1, double b = 1) { return a + (b - a)*drand48(); }
static V3 way() { V3 v; do v = {rnd(), rnd(), rnd()}; while (len(v) > 1 || len(v) < 0.1); return unit(v); }
static V3 on(const double *f, V3 v) { return {f[0]*v.x+f[1]*v.y+f[2]*v.z, f[3]*v.x+f[4]*v.y+f[5]*v.z, f[6]*v.x+f[7]*v.y+f[8]*v.z}; }
static V3 back(const double *f, V3 v) { return {f[0]*v.x+f[3]*v.y+f[6]*v.z, f[1]*v.x+f[4]*v.y+f[7]*v.z, f[2]*v.x+f[5]*v.y+f[8]*v.z}; }
static void turned(double *f, V3 k, double a) {                 // F from an axis and an angle, column by column
    for (int c = 0; c < 3; c++) { V3 e{c == 0 ? 1. : 0., c == 1 ? 1. : 0., c == 2 ? 1. : 0.}, o = cos(a)*e + sin(a)*cross(k, e) + (1 - cos(a))*dot(k, e)*k; f[c] = o.x; f[3+c] = o.y; f[6+c] = o.z; } }
static double apart(const double *a, const double *b) { double m = 0; for (int i = 0; i < 9; i++) m = fmax(m, fabs(a[i] - b[i])); return m; }
static double det(const double *f) { return dot(on(f, {1,0,0}), cross(on(f, {0,1,0}), on(f, {0,0,1}))); }
static V3 by(const float *m, V3 v) { return {m[0]*v.x+m[4]*v.y+m[8]*v.z, m[1]*v.x+m[5]*v.y+m[9]*v.z, m[2]*v.x+m[6]*v.y+m[10]*v.z}; }

struct Go { double l; V3 n, w; V3 b[3]; };                      // by proper length; w = dn/ds
static Go rate(const Go &y, double dl) { Go o; o.l = dl; o.n = y.w; o.w = -dot(y.w, y.w)*y.n; for (int i = 0; i < 3; i++) o.b[i] = dot(y.b[i], y.n)*y.w - dot(y.b[i], y.w)*y.n; return o; }
static Go plus(const Go &a, double h, const Go &k) { Go o; o.l = a.l+h*k.l; o.n = a.n+h*k.n; o.w = a.w+h*k.w; for (int i = 0; i < 3; i++) o.b[i] = a.b[i]+h*k.b[i]; return o; }
static Go integrate(WS s, V3 v, double rho) {
    double S = len(v), dl = dot(v, s.n)/S; Go y{s.l, s.n, (1/(S*rho))*(v - dot(v, s.n)*s.n), {on(s.f, {1,0,0}), on(s.f, {0,1,0}), on(s.f, {0,0,1})}};
    int N = (int)ceil(S/rho*200) + 20; double h = S/N;
    for (int i = 0; i < N; i++) { Go a = rate(y, dl), b = rate(plus(y, h/2, a), dl), c = rate(plus(y, h/2, b), dl), d = rate(plus(y, h, c), dl); y = plus(plus(plus(plus(y, h/6, a), h/3, b), h/3, c), h/6, d); }
    return y;
}
int main(int argc, char **argv) {
    if (argc > 2 && !strcmp(argv[1], "--fault")) fault = atoi(argv[2]);
    srand48(7);
    for (int i = 0; i < 10000; i++) {                           // random ways in, right through
        double rho = rnd(0.8, 8), a = rho*exp(rnd(log(0.005), log(16))); V3 n = way(), d; do d = way(); while (dot(d, n) > -0.05);
        WS s{a, n, {}, {}}; turned(s.f, way(), i % 3 ? 0 : rnd(-3, 3)); WS s0 = s;
        double along = -dot(d, n), S = 2*a/along; WQ q{back(s.f, S*d), rho, 0, 0, 0, {0,0,0}, 0};
        near(0, fabs(whw_rate(&s, &q) + 2*a)/a, 1e-12, "l, evenly");
        int parts = 1 + i % 7; for (int k = 0; k < parts; k++) whw_move(&s, &q, 1.0/parts);     // in however many steps
        if (fault == 1) { V3 w = on(s0.f, q.v); s = s0; turned(s.f, unit(cross(w, n)), 0.1); }
        double b = rho*sqrt(1 - along*along), sweep = 2*a*b/(rho*sqrt((rho-b)*(rho+b))) * (fault == 4 ? 2 : 1);
        near(1, fabs(s.l + a)/a, 1e-11, "he comes to the other end");
        near(2, fabs(remainder(sweep, 2*M_PI)) < 3 ? fabs(angle(n, s.n) - fabs(remainder(sweep, 2*M_PI))) : 0, 1e-8, "the angle swept, 2 a b / (rho sqrt(rho^2 - b^2))");
        near(3, fabs(det(s.f) - 1), 1e-12, "a turn stays a turn");
        if (i < 2000) {
            Go y = integrate(s0, S*d, rho); double g[9]; for (int c = 0; c < 3; c++) g[c] = y.b[c].x, g[3+c] = y.b[c].y, g[6+c] = y.b[c].z;
            near(4, len(y.n - s.n), 3e-6, "place, against the integrator"); near(5, apart(g, s.f), 3e-6, "what he carries, against the integrator");
        }
        near(6, len(back(s.f, s.n) - back(s0.f, n)), 1e-10, "in his own axes the way out never moves");
        V3 u = on(s.f, q.v); near(7, fabs(dot(u, s.n)/len(u) + along), 1e-10, "nor does his speed turn against it");
        for (int k = 0; k < parts; k++) whw_move(&s, &q, -1.0/parts);
        near(8, fmax(fabs(s.l - a)/a, fmax(len(s.n - n), apart(s.f, s0.f))), 1e-9, "there and back is where he was");
    }
    for (int i = 0; i < 4000; i++) {                            // the exchange, anywhere: afterwards on is the same as on and then the exchange
        int x = i & 1, z = i >> 1 & 1; float m[12], w[12]; whg_matrix(x, z, m); whg_matrix(z, x, w);
        double rho = rnd(1, 8); WS s{rnd(-9, 9), way(), {}, {}}; turned(s.f, way(), rnd(-3, 3)); WQ q{rnd(0, 5)*way(), rho, 0, 0, 0, {0,0,0}, 0};
        WS p = s, r = s; whw_move(&p, &q, 1); whw_swap(&p, m); whw_swap(&r, m); if (fault == 2) r.f[0] = -r.f[0], r.f[3] = -r.f[3], r.f[6] = -r.f[6]; whw_move(&r, &q, 1);
        near(9, fmax(fabs(p.l - r.l), fmax(len(p.n - r.n), apart(p.f, r.f))), 1e-9, "exchange, then on, or on, then exchange");
        near(3, fabs(det(r.f) - 1), 1e-9, "no mirror is left"); whw_swap(&p, m); near(9, 0, 1, "");
        WS t = s; whw_swap(&t, m); near(10, len(t.n - by(m, s.n)), 1e-12, "n over there"); whw_swap(&t, w); near(10, fmax(len(t.n - s.n), apart(t.f, s.f)), 1e-12, "and back again");
        // straight through along the portal's normal: the turn of an ordinary portal, no more
        V3 N = x ? V3{0, 0, 1} : V3{1, 0, 0}; WS c{1, N, {1,0,0,0,1,0,0,0,1}, {}}; whw_swap(&c, m); near(10, fabs(c.f[4] - 1), 1e-12, "upright"); if (x == z) { double I[9] = {1,0,0,0,1,0,0,0,1}; near(10, apart(c.f, I), 1e-12, "portals along the same axis turn nothing"); }
    }
    for (int i = 0; i < 4000; i++) {                            // on his feet: upright, level, the elevation as told, and the way as long
        double rho = rnd(1, 8), e = rnd(-0.6, 0.6); V3 h = way(); h.y = 0; if (len(h) < 0.1) continue; h = unit(h);
        WS s{rnd(1, 9), {cos(e)*h.x, sin(e), cos(e)*h.z}, {}, {}}; turned(s.f, {0,1,0}, rnd(-3, 3)); WS s0 = s;
        V3 v = way(); v.y = 0; v = rnd(0.05, 0.5)*unit(v); WQ q{v, rho, rnd(-0.05, 0.05), 1, 0, {0,0,0}, 0}; whw_move(&s, &q, 1);
        near(11, fabs(asin(s.n.y) - e - q.de), 1e-9, "his height"); near(11, len(on(s.f, {0,1,0}) - V3{0,1,0}), 1e-12, "upright");
        double dl = s.l - s0.l, az = remainder(atan2(s.n.x, s.n.z) - atan2(s0.n.x, s0.n.z), 2*M_PI); near(12, fabs(hypot(dl, az*rho*cos(e)) - len(v)), 1e-9, "his way is as long as he goes");
        near(12, fabs(whw_rate(&s, &q) - dl), 1e-9, "and he goes on the same");
    }
    for (int i = 0; i < 20000; i++) {                           // from outside: against bisection
        double rho = rnd(1, 8); V3 p = rho*rnd(1, 3)*way(), v = rnd(0.01, 3)*way(); double t = whw_enter(&p.x, &v.x, rho), first = 2;
        if (dot(p, v) < 0) { double tn = -dot(p, v)/dot(v, v), lo = 0, hi = fmin(tn, 1); if (len(p + hi*v) < rho) { for (int k = 0; k < 80; k++) { double m = (lo+hi)/2; (len(p + m*v) > rho ? lo : hi) = m; } first = hi; } }
        near(13, fabs(t - first), 1e-7, "where he meets the ball");
    }
    { V3 p{0, 0, 2.25}, in{0, 0, -0.2}, out{0, 0, 0.2}, side{0.2, 0, 0}, none{0, 0, 0}; check(whw_enter(&p.x, &in.x, 2.25) == 0, "on it and inwards"); check(whw_enter(&p.x, &out.x, 2.25) == 2, "on it and outwards");
      check(whw_enter(&p.x, &side.x, 2.25) == 2, "along it"); check(whw_enter(&p.x, &none.x, 2.25) == 2, "standing on it"); }
    for (int i = 0; i < 20000; i++) {                           // the view: the rows of _mat_view, rolled, are his axes
        double f[9]; turned(f, way(), rnd(-3.1, 3.1)); float in[2] = {(float)rnd(-180, 180), (float)(i % 50 ? rnd(-90, 90) : i % 100 ? 90 : -90)}, o[3];
        if (i % 25 == 1) turned(f, {0, 1, 0}, rnd(-3, 3)); whw_look(f, in, o); if (fault == 3) o[2] = 0;
        auto rows = [](double y, double p, V3 *r) { y *= M_PI/180; p *= M_PI/180; r[0] = {-cos(y), 0, -sin(y)}; r[1] = {-sin(y)*sin(p), cos(p), cos(y)*sin(p)}; r[2] = {sin(y)*cos(p), sin(p), -cos(y)*cos(p)}; };
        V3 a[3], b[3]; rows(in[0], in[1], a); rows(o[0], o[1], b); double c = cos(o[2]*M_PI/180), sn = sin(o[2]*M_PI/180);
        V3 r = c*b[0] + sn*b[1], u = c*b[1] - sn*b[0]; near(14, fmax(len(on(f, a[0]) - r), fmax(len(on(f, a[1]) - u), len(on(f, a[2]) - b[2]))), 2e-6, "yaw, pitch and roll");
        double up[3]; whw_upright(f, up); double g[9], an = len({up[0], up[1], up[2]}); if (an > 0) { turned(g, (1/an)*V3{up[0], up[1], up[2]}, an); near(15, len(on(g, on(f, {0,1,0})) - V3{0,1,0}), 1e-9, "set upright"); } else near(15, len(on(f, {0,1,0}) - V3{0,1,0}), 1e-9, "is upright");
    }
    printf("largest:"); for (int i = 0; i < 16; i++) printf(" %.1e", worst[i]); printf("\nwhway: %d checks, %d failed\n", checks, bad); return bad != 0;
}
