#version 440
// Pass 0 (Static Cached live: false) Pure-White Full-Screen ASCII Orb-Web Baker for ASCII-Spider.Anserin.
// Runs ONCE on startup / resize / webSpokes / cellSize change -> 0.0% steady-state GPU!
// Encodes per-cell (glyphIdx / 16.0, alphaMul, 0.0, 1.0) into a tiny cols x rows texture.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_spider_web.frag.qsb ascii_spider_web.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uScreen; // x: W, y: H, z: cellW, w: cellH
    vec4 uWeb;    // x: cols, y: rows, z: spokes (12..20), w: 0
};

const float PI = 3.14159265359;
const float TWO_PI = 6.28318530718;

float hash12(vec2 p) {
    vec2 q = fract(p * vec2(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}

float ringFrac(int r) {
    if (r == 0) return 0.062;
    if (r == 1) return 0.114;
    if (r == 2) return 0.170;
    if (r == 3) return 0.230;
    if (r == 4) return 0.295;
    if (r == 5) return 0.364;
    if (r == 6) return 0.436;
    if (r == 7) return 0.512;
    if (r == 8) return 0.590;
    if (r == 9) return 0.672;
    if (r == 10) return 0.755;
    if (r == 11) return 0.840;
    if (r == 12) return 0.925;
    if (r == 13) return 1.010;
    return 1.095;
}

float spokeAngle(float s, float spokes) {
    float stepAng = TWO_PI / spokes;
    float jitter = (hash12(vec2(s + 17.0, spokes * 7.0)) - 0.5) * stepAng * 0.14;
    return -PI * 0.5 + s * stepAng + jitter;
}

float spokeScale(float s) {
    return 0.96 + 0.08 * hash12(vec2(s * 3.0 + 5.0, 19.0));
}

// 1: '-', 2: '/', 3: '|', 4: '\'
float dirGlyph(vec2 v) {
    float a = atan(v.y, v.x);
    if (a < 0.0) a += PI;
    if (a < 0.39 || a > 2.75) return 1.0;
    if (a < 1.18) return 4.0;
    if (a < 1.96) return 3.0;
    return 2.0;
}

float segDist(vec2 p, vec2 a, vec2 b, out vec2 tanDir) {
    vec2 ba = b - a;
    float h = clamp(dot(p - a, ba) / max(0.0001, dot(ba, ba)), 0.0, 1.0);
    tanDir = ba;
    return length(p - a - ba * h);
}

void main() {
    float W = max(1.0, uScreen.x);
    float H = max(1.0, uScreen.y);
    float cellW = max(3.0, uScreen.z);
    float cellH = max(5.0, uScreen.w);
    vec2 grid = max(vec2(1.0), uWeb.xy);
    float spokes = clamp(floor(uWeb.z + 0.5), 10.0, 22.0);

    vec2 cellIdx = floor(qt_TexCoord0 * grid);
    vec2 p = (cellIdx + 0.5) * vec2(cellW, cellH);

    vec2 hub = vec2(W * 0.5, H * 0.5);
    float webR = length(hub) * 1.06;
    vec2 dp = p - hub;
    float distHub = length(dp);

    float glyph = 0.0;
    float alphaMul = 0.0;
    float hitThresh = min(cellW * 0.56, cellH * 0.44);

    // 1. Center hub knot '*'
    if (distHub < cellH * 0.78) {
        fragColor = vec4((8.0 + 0.5) / 16.0, 1.0, 0.0, 1.0);
        return;
    }

    // Determine exact sector [s0, s1] containing this cell (check sIdx-1, sIdx, sIdx+1 for jitter safety)
    float stepAng = TWO_PI / spokes;
    float rel = mod(atan(dp.y, dp.x) + PI * 0.5 + TWO_PI, TWO_PI);
    float sBase = floor(rel / stepAng);

    // 2. Check nearby radial spokes
    float bestD = 1e6;
    float bestGlyph = 0.0;
    float bestAlpha = 0.0;

    for (int ds = -1; ds <= 1; ds++) {
        float s = mod(sBase + float(ds) + spokes, spokes);
        float a = spokeAngle(s, spokes);
        float scS = spokeScale(s);
        vec2 dir = vec2(cos(a), sin(a));
        vec2 endPt = hub + dir * (webR * 1.095 * scS);
        vec2 td;
        float d = segDist(p, hub, endPt, td);
        if (d < bestD && d <= hitThresh) {
            bestD = d;
            bestGlyph = dirGlyph(dir);
            bestAlpha = (distHub > webR * 0.94 * scS) ? 0.72 : 1.0;
        }
    }

    // 3. Find exact enclosing sector (s0, s1) and test 3 nearest concentric catenary rings
    float s0 = mod(sBase, spokes);
    float a0 = spokeAngle(s0, spokes);
    float s1 = mod(s0 + 1.0, spokes);
    float a1 = spokeAngle(s1, spokes);
    // Adjust if jitter shifted boundary across p's angle
    float angP = atan(dp.y, dp.x);
    float dA0 = mod(angP - a0 + PI * 3.0, TWO_PI) - PI;
    if (dA0 < 0.0) {
        s1 = s0;
        a1 = a0;
        s0 = mod(s0 - 1.0 + spokes, spokes);
        a0 = spokeAngle(s0, spokes);
    } else {
        float dA1 = mod(angP - a1 + PI * 3.0, TWO_PI) - PI;
        if (dA1 > 0.0) {
            s0 = s1;
            a0 = a1;
            s1 = mod(s1 + 1.0, spokes);
            a1 = spokeAngle(s1, spokes);
        }
    }

    vec2 dir0 = vec2(cos(a0), sin(a0));
    vec2 dir1 = vec2(cos(a1), sin(a1));
    float sc0 = spokeScale(s0);
    float sc1 = spokeScale(s1);

    float normR = distHub / max(1.0, webR);
    int approxRing = int(clamp(floor(normR * 13.5), 0.0, 14.0));

    for (int dr = -2; dr <= 2; dr++) {
        int r = approxRing + dr;
        if (r < 0 || r > 14) continue;
        float rf = ringFrac(r);
        vec2 nA = hub + dir0 * (webR * rf * sc0);
        vec2 nB = hub + dir1 * (webR * rf * sc1);
        float rAlpha = (r >= 13) ? 0.72 : 1.0;

        // Intersection knot '+'
        if (length(p - nA) < hitThresh * 1.15 || length(p - nB) < hitThresh * 1.15) {
            bestD = 0.0;
            bestGlyph = 7.0;
            bestAlpha = rAlpha * 0.95;
            break;
        }

        // Catenary sag control point (identical to ws7 design)
        float sagAmt = 0.075 + (float(r) / 15.0) * 0.045;
        vec2 mid = 0.5 * (nA + nB);
        float span = length(nB - nA);
        vec2 ctrl = mid + (hub - mid) * sagAmt + vec2(0.0, span * 0.028);

        // 4-segment quadratic Bezier evaluation -> sub-pixel accurate catenary!
        vec2 qPrev = nA;
        for (int k = 1; k <= 4; k++) {
            float t = float(k) * 0.25;
            float u = 1.0 - t;
            vec2 qCur = u * u * nA + 2.0 * u * t * ctrl + t * t * nB;
            vec2 td;
            float d = segDist(p, qPrev, qCur, td);
            if (d < bestD && d <= hitThresh) {
                bestD = d;
                bestGlyph = dirGlyph(td);
                bestAlpha = rAlpha;
            }
            qPrev = qCur;
        }
    }

    if (bestGlyph > 0.5) {
        glyph = (bestGlyph + 0.5) / 16.0;
        alphaMul = bestAlpha;
    }

    fragColor = vec4(glyph, alphaMul, 0.0, 1.0);
}
