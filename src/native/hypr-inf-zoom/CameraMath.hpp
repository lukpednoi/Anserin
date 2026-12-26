#pragma once

#include <algorithm>
#include <cmath>

namespace AnserinInfZoom {

constexpr double ZOOM_MIN        = 0.08;
constexpr double ZOOM_MAX        = 1.0;
constexpr double ZOOM_ENTER      = 0.70; // 30% zoom-out when enabling inf desktop
constexpr double ZOOM_STEP       = 1.15;
constexpr double DUR_ZOOM_MS     = 320.0;
constexpr double DUR_CAMERA_MS   = 750.0;
constexpr double PAN_FRICTION    = 3.5;

inline double bezAxis(double a, double b, double t) {
    const double u = 1.0 - t;
    return 3.0 * u * u * t * a + 3.0 * u * t * t * b + t * t * t;
}

// Exact cubic-bezier(0.46, 1.0, 0.29, 0.99) evaluator (ported from nszmak35/progressive/src/core/vec.h)
inline double curveEval(double x) {
    if (x <= 0.0)
        return 0.0;
    if (x >= 1.0)
        return 1.0;
    constexpr double x1 = 0.46, y1 = 1.0, x2 = 0.29, y2 = 0.99;
    double           t = x;
    for (int i = 0; i < 6; ++i) {
        const double u  = 1.0 - t;
        const double cx = bezAxis(x1, x2, t) - x;
        const double dx = 3.0 * u * u * x1 + 6.0 * u * t * (x2 - x1) + 3.0 * t * t * (1.0 - x2);
        if (std::abs(cx) < 1e-6)
            return bezAxis(y1, y2, t);
        if (std::abs(dx) < 1e-6)
            break;
        t -= cx / dx;
        if (t < 0.0 || t > 1.0)
            break;
    }
    double lo = 0.0, hi = 1.0;
    t = x;
    for (int i = 0; i < 32; ++i) {
        const double cx = bezAxis(x1, x2, t);
        if (std::abs(cx - x) < 1e-6)
            break;
        if (cx < x)
            lo = t;
        else
            hi = t;
        t = 0.5 * (lo + hi);
    }
    return bezAxis(y1, y2, t);
}

// Log-space zoom interpolation (uniform visual zoom speed from 8% to 100%)
inline double zoomLerp(double a, double b, double t) {
    if (a <= 0.0 || b <= 0.0)
        return a + (b - a) * t;
    return std::exp(std::log(a) + (std::log(b) - std::log(a)) * t);
}

} // namespace AnserinInfZoom
