#version 440
// Pure-GPU O(1) Neon pure-ASCII shattered-glass crack shader (ZERO Canvas, ZERO fillText, 0 ms CPU on click!).
// Fixed size (baseScale only), steady Neon glow (NO white breathing/strobe), Option-1A radial-iris appear & dissolve.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_crack_gpu.frag.qsb ascii_crack_gpu.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uBox;      // x: boxX, y: boxY, z: boxW, w: boxH (world screen px)
    vec4 uCenter;   // x: centerX, y: centerY, z: maxRadius, w: keepR (Option-1A radial iris)
    vec4 uGrid;     // x: cellW, y: cellH, z: baseScale, w: seed (random per crack)
    vec4 uState;    // x: overallAlpha, y: glowAmt, z: isDissolving (0/1), w: dissolveT (0..1)
    vec4 uNeonRgb;  // rgb: primary neon
    vec4 uDarkRgb;  // rgb: deep neon
};

layout(binding = 1) uniform sampler2D uCrackAtlas; // 12 glyphs: "@#=-|!\/+*:."

const float PI = 3.14159265;
const float TAU = 6.28318530;
const float RAYS = 9.0;

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float sdSegment(vec2 p, vec2 a, vec2 b, out vec2 segDir) {
    vec2 ba = b - a;
    vec2 pa = p - a;
    float h = clamp(dot(pa, ba) / max(0.0001, dot(ba, ba)), 0.0, 1.0);
    segDir = ba;
    return length(pa - ba * h);
}

// Compute 2-kink jagged radial ray points for sector index idx in [0..RAYS-1]
void rayPoints(float idx, float seed, float maxR, out vec2 p1, out vec2 p2, out vec2 p3, out float rayLen) {
    float sectorStep = TAU / RAYS;
    float h0 = hash11(idx * 17.3 + seed * 31.7);
    float h1 = hash11(idx * 29.1 + seed * 53.3);
    float h2 = hash11(idx * 41.9 + seed * 71.9);
    float h3 = hash11(idx * 61.3 + seed * 19.1);

    float baseA = seed * TAU + idx * sectorStep + (h0 - 0.5) * sectorStep * 0.44;
    rayLen = maxR * (0.68 + h1 * 0.32);

    float a1 = baseA + (h2 - 0.5) * 0.24;
    float a2 = a1 + (h3 - 0.5) * 0.30;
    float a3 = a2 + (h0 - 0.5) * 0.26;

    p1 = vec2(cos(a1), sin(a1)) * (rayLen * 0.34);
    p2 = p1 + vec2(cos(a2), sin(a2)) * (rayLen * 0.34);
    p3 = p2 + vec2(cos(a3), sin(a3)) * (rayLen * 0.32);
}

// Evaluate O(1) distance to nearest shattered-glass fracture branch + direction
void evalCrackField(vec2 rel, float seed, float maxR, float sc,
                    out float bestDist, out float bestStr, out vec2 bestDir) {
    bestDist = 1e5;
    bestStr = 0.0;
    bestDir = vec2(1.0, 0.0);

    float ang = atan(rel.y, rel.x);
    float sectorStep = TAU / RAYS;
    float relAng = mod(ang - seed * TAU + TAU * 2.0, TAU);
    float baseIdx = floor(relAng / sectorStep);

    // Check only the 2 sectors bracketing this pixel (O(1)!)
    vec2 prevP1 = vec2(0.0), prevP2 = vec2(0.0);
    for (int k = 0; k < 2; k++) {
        float idx = mod(baseIdx + float(k), RAYS);
        vec2 p1, p2, p3;
        float rLen;
        rayPoints(idx, seed, maxR, p1, p2, p3, rLen);

        vec2 sd;
        float d0 = sdSegment(rel, vec2(0.0), p1, sd);
        if (d0 < bestDist) { bestDist = d0; bestStr = 1.00; bestDir = sd; }
        float d1 = sdSegment(rel, p1, p2, sd);
        if (d1 < bestDist) { bestDist = d1; bestStr = 0.88; bestDir = sd; }
        float d2 = sdSegment(rel, p2, p3, sd);
        if (d2 < bestDist) { bestDist = d2; bestStr = 0.72; bestDir = sd; }

        // Forked offshoot from mid-ray kink
        float fh = hash11(idx * 91.7 + seed * 13.3);
        if (fh > 0.28) {
            float fSign = fh > 0.64 ? 1.0 : -1.0;
            vec2 segV = p2 - p1;
            float fa = atan(segV.y, segV.x) + fSign * (0.48 + fract(fh * 7.3) * 0.38);
            vec2 fp = p1 + vec2(cos(fa), sin(fa)) * (34.0 + fract(fh * 13.1) * 28.0) * sc;
            float df = sdSegment(rel, p1, fp, sd);
            if (df < bestDist) { bestDist = df; bestStr = 0.72; bestDir = sd; }
        }

        // Irregular cross-fracture glass shards linking adjacent rays
        if (k == 1) {
            float wh1 = hash11(baseIdx * 37.1 + seed * 83.9);
            if (wh1 > 0.22) {
                vec2 mid1 = 0.5 * (prevP1 + p1) + (vec2(hash11(wh1 * 11.0), hash11(wh1 * 23.0)) - 0.5) * 18.0 * sc;
                float dw1a = sdSegment(rel, prevP1, mid1, sd);
                if (dw1a < bestDist) { bestDist = dw1a; bestStr = 0.84; bestDir = sd; }
                float dw1b = sdSegment(rel, mid1, p1, sd);
                if (dw1b < bestDist) { bestDist = dw1b; bestStr = 0.84; bestDir = sd; }
            }
            float wh2 = hash11(baseIdx * 59.3 + seed * 47.1);
            if (wh2 > 0.30) {
                vec2 mid2 = 0.5 * (prevP2 + p2) + (vec2(hash11(wh2 * 17.0), hash11(wh2 * 29.0)) - 0.5) * 22.0 * sc;
                float dw2a = sdSegment(rel, prevP2, mid2, sd);
                if (dw2a < bestDist) { bestDist = dw2a; bestStr = 0.76; bestDir = sd; }
                float dw2b = sdSegment(rel, mid2, p2, sd);
                if (dw2b < bestDist) { bestDist = dw2b; bestStr = 0.76; bestDir = sd; }
            }
        }
        prevP1 = p1;
        prevP2 = p2;
    }
}

// Pick directional ASCII glyph index from 12-char atlas "@#=-|!\/+*:."
float pickCrackGlyph(vec2 dir, float intensity, float h) {
    if (intensity > 0.94) return h > 0.5 ? 0.0 : 1.0; // @ or #
    float deg = mod(degrees(atan(dir.y, dir.x)) + 180.0, 180.0);
    if (intensity > 0.64) {
        if (deg < 22.0 || deg >= 158.0) return h > 0.45 ? 2.0 : 3.0; // = or -
        if (deg >= 68.0 && deg < 112.0) return h > 0.45 ? 4.0 : 5.0; // | or !
        if (deg >= 22.0 && deg < 68.0)  return 6.0;                  // \
        return 7.0;                                                  // /
    }
    if (intensity > 0.38) return h > 0.5 ? 8.0 : 9.0;                // + or *
    return h > 0.5 ? 10.0 : 11.0;                                    // : or .
}

void main() {
    float overallAlpha = uState.x * qt_Opacity;
    if (overallAlpha < 0.004) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 worldPx = uBox.xy + qt_TexCoord0 * uBox.zw;
    vec2 relPx = worldPx - uCenter.xy;
    float distPx = length(relPx);
    float maxR = max(1.0, uCenter.z);
    float keepR = uCenter.w;
    float sc = max(0.3, uGrid.z);
    float glowAmt = max(0.0, uState.y);

    // Option-1A radial-iris soft boundary
    float irisMask = 1.0 - smoothstep(max(0.0, keepR - 8.0), keepR + 4.0, distPx);
    if (irisMask < 0.003) {
        fragColor = vec4(0.0);
        return;
    }

    vec3 neonRgb = uNeonRgb.rgb;
    vec3 darkRgb = uDarkRgb.rgb;
    vec3 col = vec3(0.0);
    float alpha = 0.0;

    // 1. Soft radial ambient neon bloom around crack center
    if (glowAmt > 0.02) {
        float gRad = 155.0 * sc;
        if (distPx < gRad) {
            float t = distPx / gRad;
            float fall = t < 0.5 ? mix(0.24, 0.09, t * 2.0) : mix(0.09, 0.0, (t - 0.5) * 2.0);
            float ga = fall * glowAmt;
            col += mix(darkRgb, neonRgb, 1.0 - t) * ga;
            alpha = max(alpha, ga);
        }
    }

    // 2. Snap to screen-aligned ASCII cell
    float cellW = max(4.0, uGrid.x);
    float cellH = max(6.0, uGrid.y);
    vec2 cellIdx = floor(worldPx / vec2(cellW, cellH));
    vec2 localUv = fract(worldPx / vec2(cellW, cellH));
    vec2 cellCenterRel = (cellIdx + 0.5) * vec2(cellW, cellH) - uCenter.xy;

    float dCell, strCell;
    vec2 dirCell;
    evalCrackField(cellCenterRel, uGrid.w, maxR, sc, dCell, strCell, dirCell);

    // Steady 2-layer Neon fracture aura along every branch (NO white strobe!)
    float pxDist, pxStr;
    vec2 pxDir;
    evalCrackField(relPx, uGrid.w, maxR, sc, pxDist, pxStr, pxDir);
    if (glowAmt > 0.02 && pxDist < 12.0 * sc) {
        float outerAura = exp(-pxDist * pxDist / max(1.0, 34.0 * sc * sc)) * 0.24 * glowAmt;
        float innerAura = exp(-pxDist * pxDist / max(1.0, 7.0 * sc * sc)) * 0.34 * glowAmt;
        float aura = outerAura + innerAura;
        col += neonRgb * aura;
        alpha = max(alpha, clamp(aura, 0.0, 0.85));
    }

    // 3. Recessed dark chasm backing + crisp Neon ASCII glyph on fracture cells
    float hitThresh = max(cellW, cellH) * 0.62;
    float radialTaper = 1.0 - clamp(length(cellCenterRel) / maxR, 0.0, 1.0) * 0.32;
    bool isCenter = length(cellCenterRel) < max(cellW, cellH) * 0.72;

    if (dCell < hitThresh || isCenter) {
        // Dark carved chasm backing
        vec3 chasmCol = vec3(1.0, 3.0, 10.0) / 255.0;
        col = mix(col, chasmCol, 0.82);
        alpha = max(alpha, 0.86);

        float val = isCenter ? 1.0 : clamp(strCell * radialTaper * (1.0 - (dCell / hitThresh) * 0.32), 0.2, 1.0);
        float h = hash21(cellIdx);
        float glyphIdx = isCenter ? (uState.z > 0.5 && uState.w > 0.65 ? 9.0 : 0.0) : pickCrackGlyph(dirCell, val, h);

        vec2 atlasUv = vec2((glyphIdx + clamp(localUv.x, 0.04, 0.96)) / 12.0, clamp(localUv.y, 0.04, 0.96));
        float ga = clamp(texture(uCrackAtlas, atlasUv).a * 1.55, 0.0, 1.0);

        vec3 glyphCol;
        if (val > 0.82 || isCenter) {
            glyphCol = mix(neonRgb, vec3(1.0), 0.78);
        } else if (val > 0.52) {
            glyphCol = mix(neonRgb, vec3(1.0), 0.30);
        } else {
            glyphCol = mix(darkRgb, neonRgb, 0.60);
        }

        col = mix(col, glyphCol, ga);
        alpha = max(alpha, ga);
    } else if (uState.z > 0.5 && abs(distPx - keepR) < 22.0 * sc) {
        // Sparse crisp ASCII sparks along the retracting dissolve perimeter
        float spH = hash21(cellIdx + vec2(17.0, 31.0));
        if (spH > 0.935 && pxDist < 26.0 * sc) {
            float glyphIdx = spH > 0.968 ? 9.0 : 8.0; // '*' or '+'
            vec2 atlasUv = vec2((glyphIdx + clamp(localUv.x, 0.04, 0.96)) / 12.0, clamp(localUv.y, 0.04, 0.96));
            float ga = clamp(texture(uCrackAtlas, atlasUv).a * 1.5, 0.0, 1.0);
            vec3 spCol = mix(neonRgb, vec3(1.0), 0.68);
            col = mix(col, spCol, ga);
            alpha = max(alpha, ga);
        }
    }

    float finalA = clamp(alpha, 0.0, 1.0) * irisMask * overallAlpha;
    fragColor = vec4(col * irisMask * overallAlpha, finalA);
}
