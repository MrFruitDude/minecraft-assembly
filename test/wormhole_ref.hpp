// The wormhole's reference solver: doubles, the geodesic as a second order equation for l and a unit vector n in space, so without poles,
// without the turning point's root and without a word of what src/shaders/wormhole.metal knows about quadrature:
//   l'' = r r' |n'|^2,   n'' = -|n'|^2 n - 2 (r'/r) l' n'
// from ds^2 = dl^2 + r(l)^2 dOmega^2 (arXiv 1502.03809, eq. 1, 5, 7). Dormand and Prince's 5(4) with step control. l'^2 + r^2 |n'|^2 = 1 and
// r |n x r n'| = b are not used by it: they are checks.
#pragma once
#include <math.h>
struct V3 { double x, y, z; };
static inline V3 operator+(V3 a, V3 b) { return {a.x+b.x, a.y+b.y, a.z+b.z}; }
static inline V3 operator-(V3 a, V3 b) { return {a.x-b.x, a.y-b.y, a.z-b.z}; }
static inline V3 operator*(double s, V3 a) { return {s*a.x, s*a.y, s*a.z}; }
static inline double dot(V3 a, V3 b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
static inline V3 cross(V3 a, V3 b) { return {a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x}; }
static inline double len(V3 a) { return sqrt(dot(a, a)); }
static inline V3 unit(V3 a) { return (1/len(a))*a; }
static inline double angle(V3 a, V3 b) { return atan2(len(cross(a, b)), dot(a, b)); }

static int wh_fault;                    // planted: 1 the equation has -1 for -2, 2 the far world is turned but not turned inside out
struct Hole {
    double rho, a, M, S, rout;          // S: |l| - a where flat space begins
    double r(double l) const {
        double s = fabs(l) - a; if (s <= 0) return rho;
        if (M == 0) return rho + s;
        double x = 2*s/(M_PI*M); return rho + M*(x*atan(x) - 0.5*log1p(x*x));
    }
    double dr(double l) const {
        double s = fabs(l) - a; if (s <= 0) return 0;
        return copysign(M == 0 ? 1 : 2/M_PI*atan(2*s/(M_PI*M)), l);
    }
    static Hole make(double rho, double a, double W, double rout) {
        Hole h{rho, a, W/1.42953, 0, rout};
        if (W == 0) h.S = rout - rho;
        else { double lo = 0, hi = 1; while (h.r(a + hi) < rout) hi *= 2;
               for (int i = 0; i < 200; i++) { double m = (lo+hi)/2; (h.r(a+m) < rout ? lo : hi) = m; } h.S = hi; }
        return h;
    }
};
struct State { double l, p; V3 n, w; };
static State rate(const Hole &h, const State &y) {
    double r = h.r(y.l), d = h.dr(y.l), q = dot(y.w, y.w);
    return { y.p, r*d*q, y.w, -q*y.n - ((wh_fault == 1 ? 1 : 2)*d/r*y.p)*y.w };
}
static State mix(const State &y, double h, const State *k, const double *c, int n) {
    State o = y;
    for (int i = 0; i < n; i++) if (c[i] != 0) { o.l += h*c[i]*k[i].l; o.p += h*c[i]*k[i].p; o.n = o.n + (h*c[i])*k[i].n; o.w = o.w + (h*c[i])*k[i].w; }
    return o;
}
struct Exit {
    int side;                           // 0 l > 0, 1 l < 0, 2 still there after `most`
    V3 n, d;                            // d.n = dl/ds
    V3 way;                             // d as the world it has come out in sees it: outwards, on the far side too. Both share the angles still
    double turned, throat, path, drift; // the angle gone round, that part of it with |l| <= a, the worst of the two invariants
};
// From l in the direction n, moving along d. `L`: it has left when |l| = L outwards
static Exit solve(const Hole &h, double l, V3 n, V3 d, double L, double most, double tol = 1e-12) {
    static const double A[7][6] = {{0},{1./5},{3./40,9./40},{44./45,-56./15,32./9},{19372./6561,-25360./2187,64448./6561,-212./729},
        {9017./3168,-355./33,46732./5247,49./176,-5103./18656},{35./384,0,500./1113,125./192,-2187./6784,11./84}};
    static const double E[7] = {71./57600,0,-71./16695,71./1920,-17253./339200,22./525,-1./40};
    n = unit(n); d = unit(d);
    double p = dot(d, n);
    State y{l, p, n, (1/h.r(l))*(d - p*n)};
    double b = h.r(l)*len(d - p*n), step = 1e-3, s = 0;
    Exit x{2, n, d, d, 0, 0, 0, 0};
    // the places where r's derivatives jump, and the ends: a step stops there
    const double wall[4] = {-L, -h.a, h.a, L};
    while (s < most) {
        if (fabs(y.l) >= L*(1 - 1e-14) && y.l*y.p > 0) { x.side = y.l > 0 ? 0 : 1; break; }
        if (step > most - s) step = most - s + 1e-15;
        State k[7]; State z;
        for (int i = 0; i < 7; i++) { State q = mix(y, step, k, A[i], i); k[i] = rate(h, q); if (i == 6) z = q; }
        State e{0,0,{0,0,0},{0,0,0}}; e = mix(e, step, k, E, 7);
        double err = fmax(fmax(fabs(e.l), fabs(e.p)), fmax(len(e.n), len(e.w)));
        if (err > tol) { step *= fmax(0.2, 0.9*pow(tol/err, 0.2)); continue; }
        int hit = -1;
        for (int i = 0; i < 4; i++) if ((y.l - wall[i])*(z.l - wall[i]) < 0 && fabs(y.l - wall[i]) > 1e-13) hit = i;
        if (hit >= 0 && step > 1e-13) {         // shorten it until it ends on the wall
            double lo = 0, hi = step;
            for (int j = 0; j < 60; j++) {
                double m = (lo + hi)/2; State q; k[0] = rate(h, y);
                for (int i = 1; i < 7; i++) { q = mix(y, m, k, A[i], i); k[i] = rate(h, q); }
                if ((y.l - wall[hit])*(q.l - wall[hit]) < 0) hi = m; else lo = m;
                z = q;
            }
            step = hi; z.l = wall[hit];
        }
        double turn = angle(y.n, z.n);
        x.turned += turn;
        if (fabs(y.l) <= h.a*(1 + 1e-12) && fabs(z.l) <= h.a*(1 + 1e-12)) x.throat += turn;
        y = z; s += step;
        double r = h.r(y.l), w = len(y.w);
        x.drift = fmax(x.drift, fmax(fabs(y.p*y.p + r*r*w*w - 1), fabs(r*r*len(cross(y.n, y.w)) - b)));
        step = fmin(step*fmin(4, fmax(1, 0.9*pow(tol/fmax(err, 1e-30), 0.2))), 0.05*h.rho);
        if (step < 1e-9) step = 1e-9;
    }
    x.path = s; x.n = unit(y.n); x.d = unit(y.p*y.n + h.r(y.l)*y.w);
    x.way = unit((y.l < 0 ? -y.p : y.p)*y.n + h.r(y.l)*y.w);
    return x;
}
// From p in flat space around the mouth with l > 0. side 3: it never comes to rout
static Exit from_outside(const Hole &h, V3 p, V3 d, double most) {
    d = unit(d);
    double b = len(cross(p, d)), along = dot(p, d);
    if (b >= h.rout || along >= 0) return {3, {0,0,0}, d, d, 0, 0, 0, 0};
    V3 at = p + (-along - sqrt(h.rout*h.rout - b*b))*d;
    return solve(h, h.a + h.S, at, d, h.a + h.S, most);
}
