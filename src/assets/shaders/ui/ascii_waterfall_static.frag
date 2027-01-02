#version 440
// Pass 0 (Cached Static Backdrop Shader) for ASCII-Waterfall.Anserin.
// Runs ONLY when night/winter/treeColor/showDucks/gridSize changes (0.0% steady-state GPU!).
// Encodes RGB = baked cell color, A = layerCode / 255.0 (with blending: false, NEAREST sampling):
//   0        : Open Sky (fieldPass draws drifting clouds, stars, moon, shooting star)
//   1..31    : Canyon Grotto behind waterfall (glyph = code)
//   32..63   : Cliffs, Cliff-Top Forest, Grass/Snow Hillsides, Framing Bushes (glyph = code - 32)
//   64..95   : Plunge Pool & Winding Stream Basin (waterCoverage = (code - 64) / 31.0, RGB = shore/bank color)
//   96..127  : Front Static — Grand Hero Tree & Wooden Park Bench (glyph = code - 96; in front of waterfall/mist)
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_waterfall_static.frag.qsb ascii_waterfall_static.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uGridAspect;  // x: cols, y: rows, z: aspect (w/h), w: showDucks
    vec4 uEnv;         // x: nightVal (0..1), y: winterVal (0..1), z: benchDuckX, w: benchDuckY
    vec4 uTreeLow;     // rgb: tree shadow foliage color
    vec4 uTreeMid;     // rgb: tree mid foliage color
    vec4 uTreeHi;      // rgb: tree highlight foliage color
};

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash12(i + vec2(0.0, 0.0)), hash12(i + vec2(1.0, 0.0)), u.x),
        mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm3(vec2 p) {
    float v = 0.0;
    float a = 0.54;
    v += a * vnoise(p); p = p * 2.03 + vec2(17.1, 31.7); a *= 0.50;
    v += a * vnoise(p); p = p * 2.01 + vec2(43.3, 12.9); a *= 0.50;
    v += a * vnoise(p);
    return v;
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float sdSeg(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
    return length(pa - ba * h);
}

float sdBox(vec2 p, vec2 b) {
    vec2 d = abs(p) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float lumToGlyph(float lum) {
    float l = clamp(lum, 0.0, 1.0);
    return floor(spow(l, 0.92) * 22.0 + 1.0);
}

float leftCliffTopY(float sx) {
    float t = clamp((-0.110 - sx) / 0.80, 0.0, 1.0);
    float base = 0.168 - 0.088 * spow(t, 0.82) - 0.015 * t;
    float ridge = 0.013 * sin(sx * 7.8 + 0.8)
                + 0.007 * (vnoise(vec2(sx * 16.0, 2.3)) - 0.5)
                + 0.003 * (vnoise(vec2(sx * 48.0, 6.1)) - 0.5);
    return base + ridge;
}

float rightCliffTopY(float sx) {
    float t = clamp((sx - 0.130) / 0.80, 0.0, 1.0);
    float base = 0.162 - 0.082 * spow(t, 0.84) - 0.012 * t;
    float ridge = 0.011 * cos(sx * 7.2 - 0.4)
                + 0.007 * (vnoise(vec2(sx * 15.0, 5.1)) - 0.5)
                + 0.003 * (vnoise(vec2(sx * 45.0, 9.2)) - 0.5);
    return base + ridge;
}

float leftCliffEdgeX(float sy) {
    float t = clamp((sy - 0.168) / 0.62, 0.0, 1.0);
    float curve = -0.110 - 0.115 * spow(t, 1.15);
    float crag = 0.009 * (vnoise(vec2(sy * 20.0, 1.7)) - 0.5)
               + 0.004 * (vnoise(vec2(sy * 56.0, 4.3)) - 0.5);
    return curve + crag;
}

float rightCliffEdgeX(float sy) {
    float t = clamp((sy - 0.162) / 0.62, 0.0, 1.0);
    float grotto = 0.095 * smoothstep(0.64, 0.96, t);
    float base = 0.130 + 0.014 * t + grotto;
    float crag = 0.009 * (vnoise(vec2(sy * 22.0, 8.4)) - 0.5)
               + 0.004 * (vnoise(vec2(sy * 58.0, 2.9)) - 0.5);
    return base + crag;
}

float groundHorizonY(float sx) {
    float leftSlope  = smoothstep(-0.08, -0.52, sx) * 0.092 + smoothstep(-0.46, -0.92, sx) * 0.048;
    float rightSlope = smoothstep( 0.16,  0.54, sx) * 0.082 + smoothstep( 0.48,  0.92, sx) * 0.045;
    float undul = 0.008 * sin(sx * 6.5 + 1.0) + 0.004 * cos(sx * 14.0)
                + 0.002 * (vnoise(vec2(sx * 45.0, 3.3)) - 0.5);
    return 0.785 - leftSlope - rightSlope + undul;
}

float streamSdf(float sx, float sy) {
    vec2 poolD = vec2((sx - 0.048) / 0.235, (sy - 0.808) / 0.068);
    float dPool = (length(poolD) - 1.0) * 0.125;

    float st = clamp((sy - 0.820) / 0.185, 0.0, 1.0);
    float center = 0.048 - 0.052 * sin(st * 3.40) + 0.068 * spow(st, 1.40);
    float halfW = mix(0.056, 0.132, spow(st, 1.08))
                + 0.009 * sin(sy * 32.0)
                + 0.003 * (vnoise(vec2(sx * 40.0, sy * 65.0)) - 0.5);
    float dStream = abs(sx - center) - halfW;
    dStream = max(dStream, 0.800 - sy);

    return smin(dStream, dPool, 0.044);
}

float evalPine(vec2 p, vec2 base, float h, float w, float seed, float aa, out float sh) {
    sh = 0.5;
    vec2 q = p - base;
    if (q.y > 0.015 || q.y < -h - 0.018 || abs(q.x) > w + 0.025) return 0.0;
    float u = clamp(-q.y / h, 0.0, 1.0);
    float tier = fract(u * (4.2 + 1.6 * hash11(seed * 3.1)));
    float needle = (vnoise(p * 115.0 + vec2(seed * 9.0, 0.0)) - 0.5) * 0.014
                 + (vnoise(p * 220.0 + vec2(0.0, seed * 5.0)) - 0.5) * 0.006;
    float boughW = w * (1.0 - u * 0.90) * (0.64 + 0.46 * (1.0 - tier));
    float m = smoothstep(boughW + aa * 1.4, boughW - aa * 1.2, abs(q.x) + needle)
            * smoothstep(-0.004, 0.008, -q.y);
    sh = clamp(0.58 - q.x / max(w, 0.01) * 0.38 + u * 0.28 + needle * 14.0, 0.10, 0.96);
    return m;
}

float evalLeafyTree(vec2 p, vec2 base, float h, float w, float seed, float aa, out float sh) {
    sh = 0.5;
    vec2 q = p - base;
    if (q.y > 0.016 || q.y < -h - 0.03 || abs(q.x) > w + 0.03) return 0.0;
    float trunk = smoothstep(0.0052 + aa, 0.0020, sdSeg(q, vec2(0.0, 0.008), vec2(0.004 * sin(seed), -h * 0.56)));
    float n = (vnoise(p * 105.0 + vec2(seed * 7.3, 3.1)) - 0.5) * 0.016
            + (vnoise(p * 210.0) - 0.5) * 0.007;
    float c1 = smoothstep(w * 0.70, w * 0.52, length((q - vec2(-w * 0.30, -h * 0.62)) * vec2(0.95, 1.15)) + n);
    float c2 = smoothstep(w * 0.68, w * 0.50, length((q - vec2( w * 0.32, -h * 0.58)) * vec2(0.92, 1.15)) + n);
    float c3 = smoothstep(w * 0.62, w * 0.44, length((q - vec2( 0.00,     -h * 0.82)) * vec2(1.00, 1.12)) + n);
    float cm = max(trunk, max(c1, max(c2, c3)));
    sh = clamp(0.60 - (q.y + h * 0.65) * 6.5 - q.x * 3.8 + n * 15.0, 0.12, 0.96);
    return cm;
}

float evalCliffTopTrees(vec2 p, float aa, out float shade) {
    shade = 0.5;
    if (p.y > 0.215) return 0.0;
    float m = 0.0;
    float sh = 0.5;

    if (p.x < -0.08) {
        float t0 = evalLeafyTree(p, vec2(-0.195, leftCliffTopY(-0.195) + 0.008), 0.056, 0.044, 1.1, aa, sh);
        if (t0 > m) { m = t0; shade = sh; }
        float lp0 = evalPine(p, vec2(-0.268, leftCliffTopY(-0.268) + 0.010), 0.052, 0.052 * 0.44,  2.3, aa, sh); if (lp0 > m) { m = lp0; shade = sh; }
        float lp1 = evalPine(p, vec2(-0.325, leftCliffTopY(-0.325) + 0.010), 0.095, 0.095 * 0.44,  3.3, aa, sh); if (lp1 > m) { m = lp1; shade = sh; }
        float lp2 = evalPine(p, vec2(-0.372, leftCliffTopY(-0.372) + 0.010), 0.074, 0.074 * 0.44,  4.3, aa, sh); if (lp2 > m) { m = lp2; shade = sh; }
        float lp3 = evalPine(p, vec2(-0.455, leftCliffTopY(-0.455) + 0.010), 0.088, 0.088 * 0.44,  5.3, aa, sh); if (lp3 > m) { m = lp3; shade = sh; }
        float lp4 = evalPine(p, vec2(-0.505, leftCliffTopY(-0.505) + 0.010), 0.112, 0.112 * 0.44,  6.3, aa, sh); if (lp4 > m) { m = lp4; shade = sh; }
        float lp5 = evalPine(p, vec2(-0.585, leftCliffTopY(-0.585) + 0.010), 0.068, 0.068 * 0.44,  7.3, aa, sh); if (lp5 > m) { m = lp5; shade = sh; }
        float lp6 = evalPine(p, vec2(-0.660, leftCliffTopY(-0.660) + 0.010), 0.096, 0.096 * 0.44,  8.3, aa, sh); if (lp6 > m) { m = lp6; shade = sh; }
        float lp7 = evalPine(p, vec2(-0.742, leftCliffTopY(-0.742) + 0.010), 0.078, 0.078 * 0.44,  9.3, aa, sh); if (lp7 > m) { m = lp7; shade = sh; }
        float lp8 = evalPine(p, vec2(-0.828, leftCliffTopY(-0.828) + 0.010), 0.105, 0.105 * 0.44, 10.3, aa, sh); if (lp8 > m) { m = lp8; shade = sh; }
    }

    if (p.x > 0.12) {
        float rt0 = evalLeafyTree(p, vec2(0.242, rightCliffTopY(0.242) + 0.009), 0.098, 0.068, 4.7, aa, sh);
        if (rt0 > m) { m = rt0; shade = sh; }
        float rt1 = evalPine(p, vec2(0.345, rightCliffTopY(0.345) + 0.010), 0.092, 0.040, 6.2, aa, sh);
        if (rt1 > m) { m = rt1; shade = sh; }
        float rt2 = evalLeafyTree(p, vec2(0.455, rightCliffTopY(0.455) + 0.010), 0.086, 0.062, 8.1, aa, sh);
        if (rt2 > m) { m = rt2; shade = sh; }
        float rt3 = evalPine(p, vec2(0.555, rightCliffTopY(0.555) + 0.010), 0.108, 0.046, 9.4, aa, sh);
        if (rt3 > m) { m = rt3; shade = sh; }
        float rt4 = evalPine(p, vec2(0.628, rightCliffTopY(0.628) + 0.010), 0.074, 0.036, 11.0, aa, sh);
        if (rt4 > m) { m = rt4; shade = sh; }
        float rt5 = evalLeafyTree(p, vec2(0.735, rightCliffTopY(0.735) + 0.010), 0.094, 0.068, 12.5, aa, sh);
        if (rt5 > m) { m = rt5; shade = sh; }
        float rt6 = evalPine(p, vec2(0.840, rightCliffTopY(0.840) + 0.010), 0.102, 0.046, 14.1, aa, sh);
        if (rt6 > m) { m = rt6; shade = sh; }
    }
    return m;
}

float evalFramingBushes(vec2 p, out float shade) {
    shade = 0.5;
    float m = 0.0;
    float n = (vnoise(p * 105.0) - 0.5) * 0.015 + (vnoise(p * 215.0) - 0.5) * 0.007;

    vec2 br = p - vec2(0.365, 0.752);
    if (abs(br.x) < 0.095 && abs(br.y) < 0.085) {
        float c1 = smoothstep(0.050, 0.036, length(br * vec2(0.84, 1.14)) + n);
        float c2 = smoothstep(0.040, 0.027, length((br - vec2(0.034, 0.012)) * vec2(0.90, 1.12)) + n);
        float bm = max(c1, c2);
        if (bm > m) { m = bm; shade = clamp(0.68 - br.y * 8.0 - br.x * 2.5 + n * 16.0, 0.14, 0.95); }
    }

    vec2 bl = p - vec2(-0.445, 0.742);
    if (abs(bl.x) < 0.11 && abs(bl.y) < 0.08) {
        float c1 = smoothstep(0.052, 0.038, length(bl * vec2(0.82, 1.18)) + n);
        float c2 = smoothstep(0.044, 0.030, length((bl - vec2(-0.046, 0.018)) * vec2(0.85, 1.15)) + n);
        float bm = max(c1, c2);
        if (bm > m) { m = bm; shade = clamp(0.66 - bl.y * 7.5 - bl.x * 3.0 + n * 16.0, 0.14, 0.94); }
    }

    vec2 fl = p - vec2(-0.740, 0.720);
    if (abs(fl.x) < 0.22 && abs(fl.y) < 0.13) {
        float c1 = smoothstep(0.086, 0.066, length(fl * vec2(0.76, 1.18)) + n);
        float c2 = smoothstep(0.072, 0.054, length((fl - vec2(-0.085, 0.018)) * vec2(0.84, 1.15)) + n);
        float c3 = smoothstep(0.058, 0.042, length((fl - vec2(0.078, 0.026)) * vec2(0.88, 1.18)) + n);
        float bm = max(c1, max(c2, c3));
        if (bm > m) { m = bm; shade = clamp(0.66 - fl.y * 6.5 - fl.x * 1.8 + n * 16.0, 0.14, 0.94); }
    }

    vec2 fr = p - vec2(0.680, 0.735);
    if (abs(fr.x) < 0.25 && abs(fr.y) < 0.12) {
        float c1 = smoothstep(0.078, 0.060, length(fr * vec2(0.74, 1.24)) + n);
        float c2 = smoothstep(0.072, 0.054, length((fr - vec2(0.118, 0.008)) * vec2(0.80, 1.18)) + n);
        float c3 = smoothstep(0.056, 0.040, length((fr - vec2(-0.090, 0.026)) * vec2(0.84, 1.24)) + n);
        float bm = max(c1, max(c2, c3));
        if (bm > m) { m = bm; shade = clamp(0.64 - fr.y * 7.5 - fr.x * 1.5 + n * 16.0, 0.14, 0.92); }
    }

    return m;
}

void evalCanopyPuff(vec2 ps, vec4 pf, vec2 lightDir, float nBlossom, float microDapple, float aa,
                    inout float bestCover, inout float bestLight) {
    vec2 dp = ps - pf.xy;
    float dist = length(dp * vec2(0.80, 1.18)) + nBlossom;
    float mask = smoothstep(pf.z + aa * 1.9, pf.z - aa * 2.2, dist);
    if (mask > 0.02) {
        float ndl = clamp(dot(normalize(dp / max(pf.z, 0.001) + vec2(0.0001)), lightDir) * 0.58 + 0.55, 0.0, 1.0);
        float rim = smoothstep(pf.z, pf.z * 0.22, dist);
        float puffL = clamp(pf.w * (0.42 + 0.58 * ndl) * (0.72 + 0.28 * rim) + microDapple, 0.05, 1.0);
        if (mask * (0.36 + puffL) > bestCover * (0.36 + bestLight)) {
            bestCover = max(bestCover, mask);
            bestLight = mix(bestLight, puffL, mask);
        } else {
            bestCover = max(bestCover, mask);
        }
    }
}

// Grand Japanese Spreading Hero Tree (1A: 26 layered blossom/leaf clusters + 14 sculpted boughs)
vec3 evalHeroTree(vec2 ps, float uNight, float aa) {
    vec3 res = vec3(0.0);
    if (ps.x < -0.66 || ps.x > -0.02 || ps.y < 0.19 || ps.y > 0.87) return res;

    float dT = 9.0;
    vec2 b0 = vec2(-0.338, 0.840);
    vec2 b1 = vec2(-0.326, 0.722);
    vec2 b2 = vec2(-0.306, 0.608);
    vec2 b3 = vec2(-0.292, 0.508);

    float t1 = clamp((b0.y - ps.y) / max(b0.y - b1.y, 0.001), 0.0, 1.0);
    float r1 = mix(0.0205, 0.0145, t1) + 0.0095 * sq(max(0.0, 1.0 - t1 * 3.4));
    dT = min(dT, sdSeg(ps, b0, b1) - r1);

    float t2 = clamp((b1.y - ps.y) / max(b1.y - b2.y, 0.001), 0.0, 1.0);
    dT = min(dT, sdSeg(ps, b1, b2) - mix(0.0145, 0.0112, t2));

    float t3 = clamp((b2.y - ps.y) / max(b2.y - b3.y, 0.001), 0.0, 1.0);
    dT = min(dT, sdSeg(ps, b2, b3) - mix(0.0112, 0.0082, t3));

    dT = min(dT, sdSeg(ps, vec2(-0.340, 0.822), vec2(-0.382, 0.846)) - 0.0072);
    dT = min(dT, sdSeg(ps, vec2(-0.335, 0.824), vec2(-0.300, 0.844)) - 0.0068);
    dT = min(dT, sdSeg(ps, vec2(-0.345, 0.832), vec2(-0.362, 0.850)) - 0.0046);

    vec2 bl1 = vec2(-0.422, 0.562); vec2 bl2 = vec2(-0.525, 0.532);
    dT = min(dT, sdSeg(ps, b2, bl1) - 0.0078);
    dT = min(dT, sdSeg(ps, bl1, bl2) - 0.0046);
    dT = min(dT, sdSeg(ps, bl1, vec2(-0.468, 0.488)) - 0.0036);

    vec2 ul1 = vec2(-0.402, 0.436); vec2 ul2 = vec2(-0.486, 0.385);
    dT = min(dT, sdSeg(ps, b3, ul1) - 0.0066);
    dT = min(dT, sdSeg(ps, ul1, ul2) - 0.0038);
    dT = min(dT, sdSeg(ps, ul1, vec2(-0.376, 0.342)) - 0.0035);

    vec2 cr1 = vec2(-0.308, 0.395); vec2 cr2 = vec2(-0.285, 0.295);
    dT = min(dT, sdSeg(ps, b3, cr1) - 0.0064);
    dT = min(dT, sdSeg(ps, cr1, cr2) - 0.0036);
    dT = min(dT, sdSeg(ps, cr1, vec2(-0.355, 0.312)) - 0.0030);
    dT = min(dT, sdSeg(ps, cr1, vec2(-0.232, 0.335)) - 0.0032);

    vec2 ur1 = vec2(-0.210, 0.428); vec2 ur2 = vec2(-0.132, 0.392);
    dT = min(dT, sdSeg(ps, b3, ur1) - 0.0064);
    dT = min(dT, sdSeg(ps, ur1, ur2) - 0.0036);
    dT = min(dT, sdSeg(ps, ur1, vec2(-0.185, 0.360)) - 0.0028);

    vec2 br1 = vec2(-0.212, 0.568); vec2 br2 = vec2(-0.118, 0.548);
    dT = min(dT, sdSeg(ps, b2, br1) - 0.0070);
    dT = min(dT, sdSeg(ps, br1, br2) - 0.0040);
    dT = min(dT, sdSeg(ps, br1, vec2(-0.160, 0.512)) - 0.0030);

    float barkN = (vnoise(ps * 145.0) - 0.5) * 0.0024;
    float trunkMask = smoothstep(aa * 1.15, -aa * 0.9, dT + barkN);

    float nBlossom = (vnoise(ps * 78.0) - 0.5) * 0.020
                   + (vnoise(ps * 168.0) - 0.5) * 0.010;
    float microDapple = (vnoise(ps * 220.0) - 0.5) * 0.16;
    float bestCover = 0.0;
    float bestLight = 0.0;

    vec2 lightDir = normalize(mix(vec2(-0.52, -0.85), vec2(0.42, -0.90), uNight));
    evalCanopyPuff(ps, vec4(-0.295, 0.268, 0.058, 0.98), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.362, 0.292, 0.056, 0.94), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.226, 0.304, 0.056, 0.92), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.422, 0.338, 0.058, 0.88), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.312, 0.336, 0.062, 0.92), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.172, 0.352, 0.054, 0.88), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.488, 0.390, 0.062, 0.84), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.398, 0.402, 0.066, 0.86), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.280, 0.408, 0.064, 0.90), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.195, 0.415, 0.060, 0.86), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.118, 0.418, 0.050, 0.84), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.558, 0.462, 0.060, 0.76), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.478, 0.478, 0.068, 0.78), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.382, 0.476, 0.064, 0.82), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.585, 0.534, 0.052, 0.66), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.508, 0.556, 0.060, 0.64), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.424, 0.564, 0.056, 0.60), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.228, 0.496, 0.058, 0.86), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.142, 0.506, 0.058, 0.84), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.088, 0.542, 0.048, 0.80), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.176, 0.564, 0.052, 0.72), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.122, 0.588, 0.042, 0.62), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.456, 0.612, 0.044, 0.48), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.258, 0.582, 0.044, 0.54), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.342, 0.364, 0.048, 0.99), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);
    evalCanopyPuff(ps, vec4(-0.238, 0.460, 0.046, 0.96), lightDir, nBlossom, microDapple, aa, bestCover, bestLight);

    float gapMain  = smoothstep(0.042, 0.012, length((ps - vec2(-0.312, 0.562)) * vec2(0.85, 1.15)));
    float gapLeft  = smoothstep(0.032, 0.010, length((ps - vec2(-0.428, 0.525)) * vec2(0.80, 1.25)));
    float gapRight = smoothstep(0.030, 0.010, length((ps - vec2(-0.224, 0.548)) * vec2(0.82, 1.25)));
    bestCover *= (1.0 - max(gapMain * 0.80, max(gapLeft * 0.65, gapRight * 0.65)));

    float outerTuck = smoothstep(0.085, 0.165, abs(ps.x + 0.308));
    float upperTuck = smoothstep(0.58, 0.45, ps.y);
    float trunkVis = trunkMask * (1.0 - bestCover * max(upperTuck, outerTuck * 0.85));
    return vec3(trunkVis, bestCover, bestLight);
}

vec3 evalWoodenBench(vec2 p, float uWinter, float showDucks, vec2 benchDuckPos, float aa) {
    vec2 center = vec2(-0.186, 0.844);
    vec2 q = p - center;
    if (abs(q.x) > 0.064 || abs(q.y) > 0.046) return vec3(0.0);

    vec2 bp = vec2(q.x, q.y - q.x * 0.11);
    float e = max(aa * 0.85, 0.0010);

    float back1 = smoothstep(e, -e, sdBox(bp - vec2(-0.002, -0.022), vec2(0.040, 0.0042)));
    float back2 = smoothstep(e, -e, sdBox(bp - vec2(-0.002, -0.011), vec2(0.040, 0.0040)));
    float seat1 = smoothstep(e, -e, sdBox(bp - vec2(0.003, 0.002), vec2(0.043, 0.0044)));
    float seat2 = smoothstep(e, -e, sdBox(bp - vec2(0.006, 0.0085), vec2(0.041, 0.0028)));

    float postL = smoothstep(e, -e, sdBox(bp - vec2(-0.032, -0.001), vec2(0.0032, 0.025)));
    float postR = smoothstep(e, -e, sdBox(bp - vec2(0.030, -0.001), vec2(0.0032, 0.025)));
    float fLegL = smoothstep(e, -e, sdBox(bp - vec2(-0.024, 0.016), vec2(0.0030, 0.013)));
    float fLegR = smoothstep(e, -e, sdBox(bp - vec2(0.037, 0.016), vec2(0.0030, 0.013)));
    float armL  = smoothstep(e, -e, sdBox(bp - vec2(-0.028, -0.006), vec2(0.007, 0.0024)));
    float armR  = smoothstep(e, -e, sdBox(bp - vec2(0.034, -0.006), vec2(0.007, 0.0024)));

    float planks = max(max(back1, back2), max(seat1, seat2));
    float legs = max(max(postL, postR), max(max(fLegL, fLegR), max(armL, armR)));
    float mask = max(planks, legs);
    if (mask < 0.02) return vec3(0.0);

    float grain = 0.11 * (vnoise(vec2(bp.x * 260.0, bp.y * 90.0)) - 0.5);
    float shade = 0.34;
    if (planks > 0.3) {
        shade = 0.64 + 0.26 * smoothstep(0.010, -0.024, bp.y) + grain;
        if (seat2 > 0.3 && seat1 < 0.3) shade *= 0.65;
    } else {
        shade = 0.28 + 0.16 * smoothstep(0.020, -0.020, bp.y) + grain * 0.5;
    }

    if (showDucks > 0.5) {
        float dShad = smoothstep(0.026, 0.006, length((p - vec2(benchDuckPos.x, benchDuckPos.y + 0.018)) * vec2(1.0, 3.0)));
        shade *= (1.0 - dShad * 0.32);
    }

    float snowBack = smoothstep(e, -e, sdBox(bp - vec2(-0.002, -0.0262), vec2(0.039, 0.0022)));
    float snowSeat = smoothstep(e, -e, sdBox(bp - vec2(0.003, -0.0020), vec2(0.041, 0.0020)));
    float snowMask = max(snowBack, snowSeat) * uWinter;

    return vec3(mask, clamp(shade, 0.10, 0.98), snowMask);
}

void main() {
    float aspect = max(0.5, uGridAspect.z);
    float showDucks = uGridAspect.w;
    float uNight = clamp(uEnv.x, 0.0, 1.0);
    float uWinter = clamp(uEnv.y, 0.0, 1.0);
    float aa = 1.05 / max(uGridAspect.y, 64.0);

    // Qt6 qt_TexCoord0 is top-down (y = 0 at top, 1 at bottom)
    float sx = (qt_TexCoord0.x - 0.5) * aspect;
    float sy = qt_TexCoord0.y;
    vec2 p = vec2(sx, sy);

    float dusk = sin(uNight * 3.14159);

    // 1. Base Sky Gradient (layerCode = 0)
    float skyGrad = clamp(sy / 0.22, 0.0, 1.0);
    vec3 skySpDay = mix(vec3(0.24, 0.54, 0.86), vec3(0.76, 0.91, 0.99), spow(skyGrad, 0.76));
    vec3 skyWiDay = mix(vec3(0.36, 0.45, 0.63), vec3(0.95, 0.83, 0.76), spow(skyGrad, 0.70));
    vec3 skyNight = mix(vec3(0.032, 0.052, 0.140), vec3(0.14, 0.20, 0.38), spow(skyGrad, 0.84));
    vec3 rgb = mix(mix(skySpDay, skyWiDay, uWinter), skyNight, uNight);
    rgb = mix(rgb, vec3(0.70, 0.42, 0.56), dusk * 0.36 * skyGrad);
    float code = 0.0; // Open Sky

    // 2. Cliff-Top Forest Silhouette (layerCode = 32..63)
    if (sy < 0.215) {
        float tShade;
        float treeM = evalCliffTopTrees(p, aa, tShade);
        if (treeM > 0.05) {
            vec3 trSpDay = mix(vec3(0.16, 0.34, 0.15), vec3(0.50, 0.76, 0.28), tShade);
            vec3 trWiDay = mix(vec3(0.15, 0.21, 0.34), vec3(0.80, 0.88, 0.97), smoothstep(0.32, 0.88, tShade));
            vec3 trNight = mix(vec3(0.07, 0.10, 0.22), vec3(0.34, 0.45, 0.70), tShade);
            rgb = mix(rgb, mix(mix(trSpDay, trWiDay, uWinter), trNight, uNight), treeM);
            if (treeM > 0.35) code = 32.0 + lumToGlyph(0.24 + 0.56 * tShade);
        }
    }

    float lTop  = leftCliffTopY(sx);
    float lEdge = leftCliffEdgeX(sy);
    float rTop  = rightCliffTopY(sx);
    float rEdge = rightCliffEdgeX(sy);

    // 3. Deep Canyon Grotto behind Waterfall (layerCode = 1..31)
    if (sy >= 0.170 && sy < 0.84 && sx >= lEdge - 0.01 && sx <= rEdge + 0.01) {
        float gDepth = clamp((sy - 0.170) / 0.63, 0.0, 1.0);
        float gRock = fbm3(vec2(sx * 16.0, sy * 20.0));
        vec3 grSp = mix(vec3(0.19, 0.18, 0.34), vec3(0.38, 0.48, 0.68), smoothstep(0.45, 0.98, gDepth));
        vec3 grWi = mix(vec3(0.20, 0.20, 0.36), vec3(0.46, 0.54, 0.72), smoothstep(0.45, 0.98, gDepth));
        vec3 grNt = mix(vec3(0.07, 0.09, 0.22), vec3(0.22, 0.29, 0.52), smoothstep(0.45, 0.98, gDepth));
        rgb = mix(mix(grSp, grWi, uWinter), grNt, uNight) * (0.85 + 0.22 * gRock);
        code = clamp(lumToGlyph(dot(rgb, vec3(0.30, 0.59, 0.11))), 1.0, 31.0);
    }

    // 4. Sculpted Left & Right Canyon Cliffs (layerCode = 32..63)
    if (sx < lEdge && sy >= lTop && sy < 0.83) {
        float colWave = sin(sx * 19.5 + 1.2 * vnoise(vec2(sx * 4.5, sy * 5.0)));
        float pillarLit = smoothstep(-0.35, 0.65, colWave);
        float deepCleft = smoothstep(0.76, 0.95, -colWave + 0.35 * vnoise(vec2(sx * 11.0, sy * 6.0)));

        float ledgeCoord = sy * 11.5 + 0.45 * sin(sx * 6.5) + 0.65 * vnoise(vec2(sx * 5.0, sy * 5.5));
        float ledgeF = fract(ledgeCoord);
        float shelfTop = smoothstep(0.18, 0.015, ledgeF);
        float shelfUnder = smoothstep(0.89, 0.99, ledgeF);

        float rockTex = fbm3(vec2(sx * 13.0, sy * 15.0));
        float rockGrain = (vnoise(vec2(sx * 68.0, sy * 82.0)) - 0.5) * 0.14;
        float facet = clamp(0.36 + 0.38 * pillarLit + 0.22 * rockTex + rockGrain + 0.26 * shelfTop - 0.36 * deepCleft - 0.24 * shelfUnder, 0.05, 1.0);

        float diagVal = (sx + 0.110) + (sy - 0.168) * 0.66;
        float gorgeShadow = smoothstep(-0.036, 0.012, diagVal + 0.022 * (rockTex - 0.5));

        vec3 spLit  = mix(vec3(0.68, 0.35, 0.22), vec3(0.98, 0.75, 0.52), spow(facet, 0.92));
        vec3 spShad = mix(vec3(0.18, 0.11, 0.22), vec3(0.40, 0.24, 0.34), facet);
        vec3 spCliff = mix(spLit, spShad, gorgeShadow);

        vec3 wiLit  = mix(vec3(0.56, 0.26, 0.22), vec3(0.86, 0.52, 0.42), spow(facet, 0.95));
        vec3 wiShad = mix(vec3(0.18, 0.11, 0.24), vec3(0.36, 0.22, 0.35), facet);
        vec3 wiCliff = mix(wiLit, wiShad, gorgeShadow);
        float snowShelf = shelfTop * smoothstep(0.28, 0.64, pillarLit * 0.6 + rockTex * 0.5) * (1.0 - gorgeShadow * 0.55);
        wiCliff = mix(wiCliff, mix(vec3(0.84, 0.90, 0.98), vec3(0.99, 0.99, 1.00), facet), snowShelf * 0.92);

        vec3 ntLit  = mix(vec3(0.10, 0.12, 0.26), vec3(0.36, 0.44, 0.70), facet);
        vec3 ntShad = mix(vec3(0.05, 0.06, 0.14), vec3(0.16, 0.20, 0.36), facet);
        vec3 ntCliff = mix(ntLit, ntShad, gorgeShadow * 0.85);
        ntCliff = mix(ntCliff, vec3(0.68, 0.80, 0.98), snowShelf * uWinter * 0.82);

        rgb = mix(mix(spCliff, wiCliff, uWinter), ntCliff, uNight);

        float topRim = smoothstep(0.028, 0.003, sy - lTop);
        vec3 rimSp = mix(vec3(0.28, 0.56, 0.18), vec3(0.66, 0.88, 0.34), facet);
        vec3 rimWi = mix(vec3(0.76, 0.85, 0.97), vec3(0.98, 0.99, 1.00), facet);
        vec3 rimNt = mix(vec3(0.16, 0.24, 0.44), vec3(0.58, 0.70, 0.94), uWinter * 0.6 + facet * 0.4);
        rgb = mix(rgb, mix(mix(rimSp, rimWi, uWinter), rimNt, uNight), topRim * 0.92);

        code = 32.0 + lumToGlyph(dot(rgb, vec3(0.30, 0.59, 0.11)) * 1.08 + 0.06 * shelfTop);
    }

    if (sx > rEdge && sy >= rTop && sy < 0.83) {
        float colBlock = sin(sx * 14.0 + 0.8 * vnoise(vec2(sx * 5.0, sy * 4.0)));
        float vertSlab = smoothstep(-0.2, 0.7, colBlock);
        float vertCrack = smoothstep(0.78, 0.95, -colBlock + 0.25 * vnoise(vec2(sx * 9.0, sy * 8.0)));

        float ledgeCoord = sy * 9.5 - 0.35 * sin(sx * 5.5) + 0.55 * vnoise(vec2(sx * 4.5, sy * 5.0));
        float ledgeF = fract(ledgeCoord);
        float shelfTop = smoothstep(0.15, 0.015, ledgeF);
        float shelfCrack = smoothstep(0.90, 0.99, ledgeF);

        float rockTex = fbm3(vec2(sx * 14.0 + 9.2, sy * 15.0));
        float rockGrain = (vnoise(vec2(sx * 64.0, sy * 78.0)) - 0.5) * 0.12;
        float wfRim = smoothstep(0.065, 0.0, sx - rEdge) * smoothstep(0.20, 0.72, sy);
        float facet = clamp(0.34 + 0.34 * vertSlab + 0.24 * rockTex + rockGrain + 0.26 * shelfTop - 0.34 * vertCrack - 0.22 * shelfCrack, 0.05, 1.0);

        vec3 rSpDay = mix(vec3(0.14, 0.11, 0.25), vec3(0.36, 0.30, 0.52), facet);
        vec3 rWiDay = mix(vec3(0.15, 0.11, 0.25), vec3(0.38, 0.31, 0.50), facet);
        vec3 rNight = mix(vec3(0.05, 0.07, 0.17), vec3(0.21, 0.28, 0.48), facet);

        float rSnow = shelfTop * smoothstep(0.45, 0.78, vertSlab * 0.5 + rockTex * 0.6) * uWinter;
        rWiDay = mix(rWiDay, vec3(0.84, 0.90, 0.98), rSnow * 0.78);
        rNight = mix(rNight, vec3(0.60, 0.72, 0.94), rSnow * 0.68);

        rgb = mix(mix(rSpDay, rWiDay, uWinter), rNight, uNight);
        rgb += mix(vec3(0.10, 0.14, 0.25), vec3(0.12, 0.18, 0.36), uNight) * wfRim * 0.45;

        float topRim = smoothstep(0.025, 0.003, sy - rTop);
        vec3 rRimSp = mix(vec3(0.24, 0.46, 0.18), vec3(0.50, 0.76, 0.28), facet);
        vec3 rRimWi = mix(vec3(0.70, 0.80, 0.94), vec3(0.95, 0.98, 1.00), facet);
        vec3 rRimNt = mix(vec3(0.14, 0.20, 0.38), vec3(0.52, 0.66, 0.90), uWinter * 0.6 + facet * 0.4);
        rgb = mix(rgb, mix(mix(rRimSp, rRimWi, uWinter), rRimNt, uNight), topRim * 0.88);

        code = 32.0 + lumToGlyph(dot(rgb, vec3(0.30, 0.59, 0.11)) * 1.15 + 0.06 * shelfTop);
    }

    // 5. Sloping Foreground Grass/Snow Banks & Water Basin Mask (layerCode = 32..63 or 64..95)
    float gHoriz = groundHorizonY(sx);
    if (sy >= gHoriz) {
        float dWater = streamSdf(sx, sy);
        float gTex = fbm3(vec2(sx * 15.0, sy * 25.0));
        float gTuft = (vnoise(vec2(sx * 95.0, sy * 125.0)) - 0.5) * 0.15;
        float treeCastShadow = smoothstep(0.27, 0.04, length((p - vec2(-0.365, 0.848)) * vec2(0.68, 2.2)));
        float benchShadow    = smoothstep(0.056, 0.014, length((p - vec2(-0.184, 0.865)) * vec2(0.85, 3.2)));
        float sunPatch = smoothstep(0.34, 0.02, length((p - vec2(-0.165, 0.850)) * vec2(0.78, 1.6)));
        float gLit = clamp(0.46 + 0.34 * sunPatch + 0.22 * gTex + gTuft - 0.38 * treeCastShadow - 0.26 * benchShadow - 0.16 * smoothstep(0.22, 0.80, sx), 0.08, 1.0);

        vec3 grSp = mix(vec3(0.20, 0.40, 0.15), vec3(0.68, 0.86, 0.30), gLit);
        vec3 grWi = mix(vec3(0.56, 0.65, 0.81), vec3(0.96, 0.98, 1.00), gLit);
        vec3 grNt = mix(vec3(0.08, 0.12, 0.24), vec3(0.34, 0.44, 0.68), gLit * (0.65 + 0.35 * uWinter));
        vec3 groundCol = mix(mix(grSp, grWi, uWinter), grNt, uNight);

        float bankRim = smoothstep(0.022, 0.001, dWater) * smoothstep(-0.004, 0.003, dWater);
        vec3 bankSp = mix(vec3(0.35, 0.21, 0.15), vec3(0.58, 0.38, 0.26), clamp(gTex + gTuft, 0.0, 1.0));
        vec3 bankWi = mix(vec3(0.28, 0.20, 0.24), vec3(0.52, 0.42, 0.44), gTex);
        vec3 bankNt = mix(vec3(0.10, 0.09, 0.18), vec3(0.22, 0.22, 0.34), gTex);
        rgb = mix(groundCol, mix(mix(bankSp, bankWi, uWinter), bankNt, uNight), bankRim * 0.92);

        if (dWater < aa * 1.5) {
            float wCov = smoothstep(aa * 1.5, -aa * 1.5, dWater);
            code = 64.0 + floor(clamp(wCov, 0.04, 1.0) * 31.0 + 0.5);
        } else {
            code = 32.0 + lumToGlyph(dot(rgb, vec3(0.30, 0.59, 0.11)) * 1.08);
        }
    }

    // 6. Framing Hillside Bushes (layerCode = 32..63)
    {
        float bShade;
        float bMask = evalFramingBushes(p, bShade);
        if (bMask > 0.06) {
            vec3 bSp  = mix(vec3(0.18, 0.38, 0.14), vec3(0.58, 0.84, 0.28), bShade);
            vec3 bWi  = mix(vec3(0.46, 0.56, 0.74), vec3(0.96, 0.98, 1.00), bShade);
            vec3 bNt  = mix(vec3(0.10, 0.14, 0.28), vec3(0.42, 0.52, 0.78), bShade);
            rgb = mix(rgb, mix(mix(bSp, bWi, uWinter), bNt, uNight), bMask);
            if (bMask > 0.4) code = 32.0 + lumToGlyph(0.32 + 0.58 * bShade);
        }
    }

    // 7. Front Static: Grand Hero Tree (layerCode = 96..127 -> renders IN FRONT of waterfall/mist!)
    {
        vec3 ht = evalHeroTree(p, uNight, aa);
        float trunkVis = ht.x;
        float folMask  = ht.y;
        float folLit   = ht.z;

        if (folMask > 0.05) {
            vec3 fCustom = (folLit < 0.50)
                ? mix(uTreeLow.rgb, uTreeMid.rgb, folLit / 0.50)
                : mix(uTreeMid.rgb, uTreeHi.rgb, (folLit - 0.50) / 0.50);

            vec3 fWiLow = mix(vec3(0.35, 0.44, 0.65), uTreeLow.rgb * 0.65 + vec3(0.18, 0.22, 0.32), 0.22);
            vec3 fWiMid = mix(vec3(0.78, 0.86, 0.97), uTreeMid.rgb * 0.35 + vec3(0.58, 0.64, 0.74), 0.16);
            vec3 fWiHi  = vec3(0.99, 1.00, 1.00);
            vec3 fWi = (folLit < 0.48)
                ? mix(fWiLow, fWiMid, folLit / 0.48)
                : mix(fWiMid, fWiHi, (folLit - 0.48) / 0.52);

            vec3 ntLow = mix(uTreeLow.rgb * vec3(0.32, 0.36, 0.62) + vec3(0.05, 0.07, 0.16), vec3(0.14, 0.19, 0.37), uWinter);
            vec3 ntMid = mix(uTreeMid.rgb * vec3(0.46, 0.52, 0.76) + vec3(0.07, 0.10, 0.22), vec3(0.38, 0.48, 0.74), uWinter);
            vec3 ntHi  = mix(uTreeHi.rgb  * vec3(0.66, 0.72, 0.92) + vec3(0.12, 0.14, 0.22), vec3(0.74, 0.84, 0.99), uWinter);
            vec3 fNt = (folLit < 0.50)
                ? mix(ntLow, ntMid, folLit / 0.50)
                : mix(ntMid, ntHi, (folLit - 0.50) / 0.50);

            rgb = mix(rgb, mix(mix(fCustom, fWi, uWinter), fNt, uNight), folMask);
            if (folMask > 0.38) code = 96.0 + lumToGlyph(0.30 + 0.66 * folLit);
        }

        if (trunkVis > 0.05) {
            float barkLit = clamp(0.55 - (p.x + 0.330) * 12.0 + 0.28 * vnoise(p * 135.0), 0.10, 0.96);
            vec3 bDay = mix(vec3(0.14, 0.08, 0.08), vec3(0.36, 0.22, 0.17), barkLit);
            vec3 bNt  = mix(vec3(0.05, 0.06, 0.12), vec3(0.18, 0.20, 0.32), barkLit);
            rgb = mix(rgb, mix(bDay, bNt, uNight), trunkVis);
            if (trunkVis > 0.40) code = 96.0 + lumToGlyph(0.18 + 0.36 * barkLit);
        }
    }

    // 8. Front Static: Rustic Wooden Park Bench (layerCode = 96..127)
    {
        vec3 bn = evalWoodenBench(p, uWinter, showDucks, uEnv.zw, aa);
        if (bn.x > 0.05) {
            vec3 wDay = mix(vec3(0.25, 0.15, 0.11), vec3(0.78, 0.58, 0.42), bn.y);
            vec3 wNt  = mix(vec3(0.09, 0.10, 0.18), vec3(0.38, 0.42, 0.58), bn.y);
            vec3 bCol = mix(wDay, wNt, uNight);
            if (bn.z > 0.1) {
                vec3 snCol = mix(vec3(0.96, 0.98, 1.00), vec3(0.68, 0.78, 0.95), uNight);
                bCol = mix(bCol, snCol, bn.z * 0.92);
            }
            rgb = mix(rgb, bCol, bn.x);
            if (bn.x > 0.4) code = 96.0 + lumToGlyph(0.28 + 0.58 * bn.y + 0.25 * bn.z);
        }
    }

    fragColor = vec4(clamp(rgb, 0.0, 1.0), clamp(code / 255.0, 0.0, 1.0));
}
