#version 440
// Pass 1 (Cell-Resolution Scene Field Shader) for ASCII-KoiPond.Anserin.
// Runs ONCE per ASCII cell (~274x137 = ~37k fragments instead of 2.07M screen pixels -> ~55x less GPU work!).
// Uses blending: false on ShaderEffect so RGB = cell color and A = (glyphIndex + 0.5) / 32.0 cleanly.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_koipond_field.frag.qsb ascii_koipond_field.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uGridAspect;   // x: cols, y: rows, z: aspect (w/h), w: timeSec
    vec4 uPondParams;   // x: fishCount, y: rippleStrength, z: clarity, w: glow
    vec4 uFlags;        // x: enableLilies, y: enablePetals, z: activeRipplesCount, w: unused

    // 10 koi fish: 4-point real swimming trail spine (snout->shoulder->peduncle->tailTip)
    // uSpA* = (p0.x, p0.y, p1.x, p1.y), uSpB* = (p2.x, p2.y, p3.x, p3.y)
    // uMt*  = (length, swimPhase, patIdx + fleeFrac, unused)
    vec4 uSpA0; vec4 uSpB0; vec4 uMt0;
    vec4 uSpA1; vec4 uSpB1; vec4 uMt1;
    vec4 uSpA2; vec4 uSpB2; vec4 uMt2;
    vec4 uSpA3; vec4 uSpB3; vec4 uMt3;
    vec4 uSpA4; vec4 uSpB4; vec4 uMt4;
    vec4 uSpA5; vec4 uSpB5; vec4 uMt5;
    vec4 uSpA6; vec4 uSpB6; vec4 uMt6;
    vec4 uSpA7; vec4 uSpB7; vec4 uMt7;
    vec4 uSpA8; vec4 uSpB8; vec4 uMt8;
    vec4 uSpA9; vec4 uSpB9; vec4 uMt9;

    // 6 concurrent water ripple slots: (x, y, ageSec, strength)
    vec4 uRip0;
    vec4 uRip1;
    vec4 uRip2;
    vec4 uRip3;
    vec4 uRip4;
    vec4 uRip5;

    // Optional dragonfly: (x, y, angle, alpha) + (wingPhase, 0, 0, 0)
    vec4 uDragonfly;
    vec4 uDragonflyAnim;

    // Palette colors (rgb in .xyz)
    vec4 uDeepCol;
    vec4 uShallowCol;
    vec4 uPebbleCol;
    vec4 uStoneCol;
    vec4 uLilyDark;
    vec4 uLilyBright;
    vec4 uLotusCol;
    vec4 uRippleCol;
};

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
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

// Voronoi rounded river stones / boulders: returns (d1, edgeDist, cellId)
vec3 voronoiCells(vec2 q) {
    vec2 g = floor(q);
    float d1 = 9.0;
    float d2 = 9.0;
    float cid = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 c = g + vec2(float(i), float(j));
            vec2 h = hash22(c);
            vec2 pt = c + 0.16 + 0.68 * h;
            float d = length(q - pt);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                cid = h.x * 0.65 + h.y * 0.35;
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return vec3(d1, d2 - d1, cid);
}

float lumToGlyph(float lum) {
    float l = clamp(lum, 0.0, 1.0);
    return floor(spow(l, 0.90) * 24.5 + 0.5);
}

void fetchFish(int i, out vec4 spA, out vec4 spB, out vec4 mt) {
    if      (i == 0) { spA = uSpA0; spB = uSpB0; mt = uMt0; }
    else if (i == 1) { spA = uSpA1; spB = uSpB1; mt = uMt1; }
    else if (i == 2) { spA = uSpA2; spB = uSpB2; mt = uMt2; }
    else if (i == 3) { spA = uSpA3; spB = uSpB3; mt = uMt3; }
    else if (i == 4) { spA = uSpA4; spB = uSpB4; mt = uMt4; }
    else if (i == 5) { spA = uSpA5; spB = uSpB5; mt = uMt5; }
    else if (i == 6) { spA = uSpA6; spB = uSpB6; mt = uMt6; }
    else if (i == 7) { spA = uSpA7; spB = uSpB7; mt = uMt7; }
    else if (i == 8) { spA = uSpA8; spB = uSpB8; mt = uMt8; }
    else             { spA = uSpA9; spB = uSpB9; mt = uMt9; }
}

vec4 fetchRipple(int i) {
    if (i == 0) return uRip0;
    if (i == 1) return uRip1;
    if (i == 2) return uRip2;
    if (i == 3) return uRip3;
    if (i == 4) return uRip4;
    return uRip5;
}

// Ethereal delicate water ripples (0 ALU when calm!)
vec3 evalRipples(vec2 p) {
    if (uFlags.z < 0.5) return vec3(0.0);
    vec2 disp = vec2(0.0);
    float hi = 0.0;
    float ripMul = uPondParams.y;
    for (int i = 0; i < 6; i++) {
        vec4 rp = fetchRipple(i);
        float str = rp.w;
        if (str <= 0.001) continue;
        float age = rp.z;
        if (age < 0.0 || age > 3.6) continue;

        vec2 d = p - rp.xy;
        float front = age * 0.48;
        float maxDist = front + 0.22;
        float d2 = dot(d, d);
        if (d2 > maxDist * maxDist) continue;

        float dist = sqrt(d2);
        float del1 = dist - front;
        float e1 = exp(-del1 * del1 * 135.0) * exp(-age * 0.92) * smoothstep(0.0, 0.07, age);
        float del2 = dist - max(0.0, front - 0.11);
        float e2 = 0.48 * exp(-del2 * del2 * 165.0) * exp(-age * 1.15) * smoothstep(0.05, 0.18, age);
        float mist = 0.14 * exp(-del1 * del1 * 22.0) * exp(-age * 1.10) * smoothstep(0.0, 0.10, age);

        float wave = cos(del1 * 56.0) * e1 + cos(del2 * 60.0) * e2;
        vec2 dir = dist > 0.0005 ? (d / dist) : vec2(0.0);
        float amp = str * ripMul;

        disp += dir * wave * 0.036 * amp;
        float lightBias = 0.62 + 0.38 * clamp(dot(dir, normalize(vec2(-0.6, 0.8))), -1.0, 1.0);
        hi += (e1 * 0.92 + e2 * 0.55 + mist) * amp * lightBias;
    }
    return vec3(disp, clamp(hi, 0.0, 1.15));
}

// Single-pass optimized river pebble floorbed + deep emerald water + subtle caustics
void renderFloorbed(vec2 p, float aspect, float t, out vec3 rgb, out float ch) {
    vec2 np = vec2(p.x / max(aspect, 0.5), p.y);
    float radial = length(np * vec2(0.84, 0.98));
    float shallow = smoothstep(0.14, 1.10, radial);

    vec3 c1 = voronoiCells(p * 4.35 + vec2(3.7, -2.1));
    float crevice = smoothstep(0.028, 0.155, c1.y);
    float dome = crevice * smoothstep(0.68, 0.06, c1.x);

    vec3 stoneCol = mix(
        uPebbleCol.rgb * vec3(0.76, 0.96, 1.12),
        uPebbleCol.rgb * vec3(1.12, 1.05, 0.86),
        c1.z
    );

    float w1 = vnoise(p * 3.1 + vec2(t * 0.11, -t * 0.08));
    float w2 = vnoise(p * 5.4 - vec2(t * 0.09, t * 0.13));
    float caustic = spow(clamp(w1 * w2 * 2.25, 0.0, 1.0), 2.6) * (0.30 + 0.45 * shallow);

    vec3 waterBase = mix(uDeepCol.rgb, uShallowCol.rgb, shallow * 0.72);
    float clarity = uPondParams.z;
    float vis = clamp((0.30 + 0.62 * shallow) * clarity, 0.12, 1.0);
    vec3 pebbleLit = stoneCol * (0.30 + 0.94 * dome);

    rgb = mix(waterBase, pebbleLit, vis * (0.20 + 0.80 * crevice));
    rgb += mix(uShallowCol.rgb, uRippleCol.rgb, 0.45) * caustic * 0.26 * clarity;

    float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
    ch = lumToGlyph(lum * 1.45 + 0.06 * dome);
}

vec3 projSeg(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float len2 = max(dot(ab, ab), 0.00001);
    float t = clamp(dot(p - a, ab) / len2, 0.0, 1.0);
    vec2 diff = p - (a + ab * t);
    float invL = inversesqrt(len2);
    vec2 nrm = vec2(-ab.y, ab.x) * invL;
    return vec3(length(diff), dot(diff, nrm), t);
}

// Realistic Top-Down Sculpted Koi along smooth Chaikin 5-segment trail spine
vec4 evalKoi(vec2 p, vec4 spA, vec4 spB, vec4 meta, bool shadowOnly, out float outCh) {
    outCh = 0.0;
    vec2 p0 = spA.xy;
    vec2 p1 = spA.zw;
    vec2 p2 = spB.xy;
    vec2 p3 = spB.zw;
    float L = meta.x;

    // Fast bounding sphere reject (~92% of cells skip immediately!)
    vec2 mid = 0.5 * (p1 + p2);
    vec2 toMid = p - mid;
    float maxR = L * 0.82;
    if (dot(toMid, toMid) > maxR * maxR) return vec4(0.0);

    vec2 m01 = mix(p0, p1, 0.55);
    vec2 q1  = 0.25 * p0 + 0.50 * p1 + 0.25 * p2;
    vec2 m12 = mix(p1, p2, 0.50);
    vec2 q2  = 0.25 * p1 + 0.50 * p2 + 0.25 * p3;

    vec3 r0 = projSeg(p, p0,  m01);
    vec3 r1 = projSeg(p, m01, q1);
    vec3 r2 = projSeg(p, q1,  m12);
    vec3 r3 = projSeg(p, m12, q2);
    vec3 r4 = projSeg(p, q2,  p3);

    float bestD = r0.x; float lat = r0.y; float s = r0.z * 0.19;
    if (r1.x < bestD) { bestD = r1.x; lat = r1.y; s = 0.19 + r1.z * 0.16; }
    if (r2.x < bestD) { bestD = r2.x; lat = r2.y; s = 0.35 + r2.z * 0.18; }
    if (r3.x < bestD) { bestD = r3.x; lat = r3.y; s = 0.53 + r3.z * 0.18; }
    if (r4.x < bestD) { bestD = r4.x; lat = r4.y; s = 0.71 + r4.z * 0.29; }

    vec2 headDir = normalize(p0 - m01 + vec2(0.0001, 0.0));
    vec2 headNrm = vec2(-headDir.y, headDir.x);
    vec2 relHead = p - p0;
    float ahead = dot(relHead, headDir);
    if (ahead > 0.0 && r0.z <= 0.001) {
        s = -ahead / max(L, 0.001);
        lat = dot(relHead, headNrm);
    }

    float d = lat / max(L, 0.001);
    if (abs(d) > 0.24) return vec4(0.0);

    float phase = meta.y;
    float patPack = meta.z;
    float patId = floor(patPack);
    float flee = fract(patPack);

    float swT = clamp((s - 0.08) / 0.92, 0.0, 1.0);
    float rippleAmp = (0.006 + 0.030 * swT * swT) * (1.0 + 0.55 * flee);
    d -= sin(phase - s * 7.2) * rippleAmp;
    float ad = abs(d);

    // 1. Sleek Top-Down Koi Body Profile (5.2:1)
    float bodyW = 0.0;
    if (s > -0.025 && s < 0.75) {
        if (s < 0.20) {
            float u = clamp((0.20 - s) / 0.225, 0.0, 1.0);
            bodyW = 0.098 * sqrt(max(0.0, 1.0 - spow(u, 1.75)));
        } else {
            float u = clamp((s - 0.20) / 0.55, 0.0, 1.0);
            bodyW = 0.098 * spow(max(0.0, 1.0 - 0.79 * u), 1.28) + 0.014 * (1.0 - 0.35 * u);
        }
    }
    float bodyMask = bodyW > 0.002 ? smoothstep(bodyW + 0.009, bodyW - 0.009, ad) : 0.0;

    // 2. Flowing V-Forked Translucent Caudal Tail
    float tailMask = 0.0;
    float tailRay = 0.0;
    if (s > 0.68 && s < 1.03) {
        float tu = clamp((s - 0.70) / 0.31, 0.0, 1.0);
        float tD = d - sin(phase - 5.2 - tu * 2.4) * (0.022 * tu * (1.0 + 0.5 * flee));
        float atD = abs(tD);
        float fanW = mix(0.022, 0.148, spow(tu, 0.82));
        float vNotch = 0.30 * exp(-sq(atD / 0.048));
        float endT = 1.0 - vNotch;
        if (tu < endT) {
            float yFade = smoothstep(fanW + 0.012, fanW - 0.012, atD);
            float xFade = smoothstep(endT, endT - 0.15, tu);
            tailMask = yFade * xFade * mix(0.84, 0.46, tu);
            tailRay = 0.5 + 0.5 * sin(tD * 92.0 / (0.28 + tu));
        }
    }

    // 3. Translucent Tucked Pectoral Fins
    float pecMask = 0.0;
    if (s > 0.14 && s < 0.40) {
        float side = sign(d);
        float row = 0.014 * sin(phase + side * 1.3);
        float fs = (s - (0.245 + row)) / 0.115;
        float idealOut = 0.078 + 0.072 * clamp(1.0 - abs(fs - 0.15), 0.0, 1.0);
        float fd = length(vec2(fs, (ad - idealOut * 0.74) / 0.058));
        if (ad > bodyW * 0.65) {
            pecMask = smoothstep(1.02, 0.55, fd) * 0.48;
        }
    }

    // 4. Delicate Pelvic Fins
    float pelvMask = 0.0;
    if (s > 0.43 && s < 0.58) {
        float fs = (s - 0.505) / 0.065;
        float fd = length(vec2(fs, (ad - 0.058) / 0.032));
        if (ad > bodyW * 0.72) {
            pelvMask = smoothstep(1.0, 0.55, fd) * 0.34;
        }
    }

    float finMask = max(tailMask, max(pecMask, pelvMask));
    float totalMask = max(bodyMask, finMask);
    if (totalMask <= 0.01) return vec4(0.0);

    if (shadowOnly) return vec4(0.0, 0.0, 0.0, totalMask);

    // Classic Nishikigoi Color Patterns (6 varieties)
    vec2 sp = vec2(s * 6.2, d * 12.5);
    float n1 = vnoise(sp + vec2(patId * 7.3, patId * 3.1));
    float n2 = vnoise(sp * 1.85 + vec2(patId * 3.7 + 11.2, -patId * 5.3));
    float nInk = vnoise(sp * 2.6 + vec2(patId * 5.9 + 19.0, patId * 4.1));

    vec3 baseCol = vec3(0.96, 0.95, 0.92);
    vec3 finCol  = vec3(0.86, 0.88, 0.86);

    if (patId < 0.5) {
        // 0: Yamabuki Ogon (Gold)
        vec3 goldHi   = vec3(1.00, 0.89, 0.34);
        vec3 goldMid  = vec3(0.96, 0.67, 0.14);
        vec3 goldEdge = vec3(0.76, 0.40, 0.08);
        float ridge = exp(-sq(d / max(bodyW, 0.01)) * 2.2);
        baseCol = mix(goldEdge, mix(goldMid, goldHi, ridge), 0.55 + 0.45 * ridge);
        baseCol = mix(baseCol, vec3(1.00, 0.94, 0.52), smoothstep(0.24, 0.02, s) * 0.35);
        finCol = vec3(0.78, 0.58, 0.34);
    } else if (patId < 1.5) {
        // 1: Kohaku (White + Orange-Red Cape)
        vec3 white  = vec3(0.98, 0.97, 0.95);
        vec3 orange = vec3(0.98, 0.42, 0.12);
        vec3 deepOr = vec3(0.88, 0.24, 0.08);
        float cape = smoothstep(0.46, 0.34, s + (n1 - 0.5) * 0.14);
        float saddle = smoothstep(0.55, 0.62, n1 * 0.65 + n2 * 0.45) * smoothstep(0.70, 0.52, s);
        float hi = clamp(max(cape, saddle), 0.0, 1.0);
        baseCol = mix(white, mix(orange, deepOr, n2 * 0.45), hi);
        finCol = mix(vec3(0.84, 0.83, 0.80), vec3(0.86, 0.56, 0.34), 0.38);
    } else if (patId < 2.5) {
        // 2: Tancho Kohaku (Snow White + Ruby Crown)
        vec3 pearl  = vec3(0.98, 0.99, 1.00);
        vec3 silver = vec3(0.76, 0.83, 0.87);
        vec3 ruby   = vec3(0.95, 0.15, 0.15);
        float crown = smoothstep(0.068, 0.042, length(vec2((s - 0.125) * 1.15, d * 1.15)));
        baseCol = mix(silver, pearl, 0.58 + 0.42 * smoothstep(0.70, 0.10, s));
        baseCol = mix(baseCol, ruby, crown);
        finCol = vec3(0.84, 0.90, 0.93);
    } else if (patId < 3.5) {
        // 3: Hi-Showa (Scarlet + Sumi Black + White)
        vec3 scarlet = vec3(0.94, 0.19, 0.13);
        vec3 ink     = vec3(0.10, 0.12, 0.15);
        vec3 snow    = vec3(0.96, 0.95, 0.93);
        float wh = smoothstep(0.54, 0.62, n2 * 0.7 + n1 * 0.3);
        float bk = smoothstep(0.58, 0.66, nInk);
        baseCol = mix(scarlet, snow, wh * 0.88);
        baseCol = mix(baseCol, ink, bk * 0.86);
        finCol = mix(vec3(0.76, 0.36, 0.32), vec3(0.86, 0.84, 0.82), 0.32);
    } else if (patId < 4.5) {
        // 4: Taisho Sanke (White + Coral + Sumi Spots)
        vec3 white = vec3(0.97, 0.97, 0.96);
        vec3 coral = vec3(0.97, 0.36, 0.14);
        vec3 sumi  = vec3(0.11, 0.13, 0.16);
        float hi = smoothstep(0.46, 0.54, n1 * 0.72 + n2 * 0.38);
        float bk = smoothstep(0.65, 0.72, nInk);
        baseCol = mix(white, coral, hi);
        baseCol = mix(baseCol, sumi, bk);
        finCol = vec3(0.85, 0.87, 0.88);
    } else {
        // 5: Platinum Sunset (Pearl-Cream + Apricot Dorsal)
        vec3 cream = vec3(0.97, 0.94, 0.88);
        vec3 apric = vec3(0.99, 0.54, 0.22);
        float dorsalGlow = exp(-sq(d / max(bodyW, 0.01)) * 2.5) * smoothstep(0.72, 0.08, s);
        float m = smoothstep(0.42, 0.58, n1 * 0.65 + n2 * 0.45);
        baseCol = mix(cream, apric, clamp(m * 0.75 + dorsalGlow * 0.35, 0.0, 1.0));
        finCol = vec3(0.92, 0.78, 0.64);
    }

    // 3D Cylindrical Back Lighting & Wet Specular Sheen
    float normD = bodyW > 0.003 ? clamp(d / bodyW, -1.0, 1.0) : 0.0;
    float nz = sqrt(max(0.0, 1.0 - normD * normD));
    float keyLight = 0.44 + 0.58 * spow(nz, 0.72) + 0.14 * (-normD * nz);
    float spec = spow(max(0.0, nz * 0.94 - normD * 0.26), 10.0) * smoothstep(0.66, 0.04, s);
    float dorsal = exp(-sq(normD * 5.2)) * smoothstep(0.24, 0.36, s) * smoothstep(0.68, 0.50, s);

    baseCol = baseCol * keyLight + vec3(0.22, 0.24, 0.24) * spec + vec3(0.10) * dorsal;
    baseCol *= (0.96 + 0.05 * sin(s * 78.0) * cos(d * 88.0));

    // Tiny crisp black bead eyes near cheek edges
    float eyeDist = length(vec2((s - 0.092) / 0.022, (ad - bodyW * 0.74) / 0.020));
    float eyeMask = smoothstep(1.05, 0.42, eyeDist) * step(0.02, s) * step(s, 0.16);
    baseCol = mix(baseCol, vec3(0.03, 0.04, 0.05), eyeMask);

    vec3 finLit = finCol * (0.68 + 0.30 * tailRay);
    vec3 finalCol = mix(finLit, baseCol, smoothstep(0.15, 0.68, bodyMask));

    float lum = dot(finalCol, vec3(0.299, 0.587, 0.114));
    if (bodyMask > 0.42) {
        outCh = eyeMask > 0.50 ? 12.0 : lumToGlyph(lum * 0.98 + spec * 0.25);
    } else {
        if (tailMask > 0.18 && tailRay > 0.58) {
            outCh = (d >= 0.0) ? 28.0 : 29.0; // '/' or '\\'
        } else {
            outCh = clamp(floor(finMask * 11.0 + 3.0), 2.0, 12.0);
        }
    }

    return vec4(finalCol, totalMask);
}

// Weathered Mossy River Boulders lining the pond perimeter (fast interior early-out!)
void renderStoneBank(vec2 p, float aspect, inout vec3 rgb, inout float ch) {
    vec2 np = vec2(p.x / max(aspect, 0.5), p.y);
    // Skip ~65% open center immediately before any Voronoi ALU
    if (max(abs(np.x) * 0.96, abs(np.y)) < 0.72) return;

    float edgeWobble = (vnoise(p * 2.2 + vec2(1.4, -3.2)) - 0.5) * 0.14;
    float borderDist = max(abs(np.x) * 0.96, abs(np.y)) + edgeWobble;
    float cornerPull = length(max(abs(np) - vec2(0.74, 0.66), 0.0)) * 0.85;
    float bankMask = smoothstep(0.84, 0.97, max(borderDist, 0.74 + cornerPull));
    if (bankMask <= 0.04) return;

    vec3 st = voronoiCells(p * 3.10 + vec2(-2.4, 5.1));
    float mortar = smoothstep(0.03, 0.15, st.y);
    float stoneDome = mortar * smoothstep(0.72, 0.08, st.x);
    float moss = smoothstep(0.52, 0.76, vnoise(p * 6.5 + vec2(st.z * 9.0, 2.3)));

    vec3 rock = uStoneCol.rgb * (0.48 + 0.88 * stoneDome) * (0.82 + 0.36 * st.z);
    rock = mix(rock, uLilyDark.rgb * 1.35, moss * 0.58 * mortar);
    rock *= (0.32 + 0.68 * mortar);

    rgb = mix(rgb, rock, bankMask * 0.94);
    if (bankMask > 0.40) {
        float lum = dot(rock, vec3(0.299, 0.587, 0.114));
        ch = lumToGlyph(lum * 1.55 + 0.05);
    }
}

vec4 getPadSpec(int idx, float ax) {
    if (idx == 0)  return vec4(-ax * 0.76,  0.60, 0.27, -0.60);
    if (idx == 1)  return vec4(-ax * 0.57,  0.76, 0.18,  0.95);
    if (idx == 2)  return vec4(-ax * 0.88,  0.24, 0.17,  0.20);
    if (idx == 3)  return vec4( ax * 0.77,  0.62, 0.25, -2.40);
    if (idx == 4)  return vec4( ax * 0.57,  0.80, 0.17, -1.35);
    if (idx == 5)  return vec4( ax * 0.88, -0.04, 0.19,  2.85);
    if (idx == 6)  return vec4(-ax * 0.75, -0.64, 0.26,  0.80);
    if (idx == 7)  return vec4(-ax * 0.54, -0.79, 0.18,  1.85);
    if (idx == 8)  return vec4(-ax * 0.87, -0.26, 0.16, -0.25);
    if (idx == 9)  return vec4( ax * 0.74, -0.60, 0.28,  2.35);
    if (idx == 10) return vec4( ax * 0.53, -0.78, 0.18,  1.10);
    if (idx == 11) return vec4( ax * 0.89, -0.34, 0.17,  2.00);
    if (idx == 12) return vec4(-ax * 0.14,  0.87, 0.16, -1.60);
    return                vec4( ax * 0.16, -0.87, 0.16,  1.65);
}

bool padHasLotus(int idx) {
    return (idx == 0 || idx == 3 || idx == 6 || idx == 9);
}

// Floating Lily Pads & 10-Petal Lotus Blooms (fast center early-out!)
void renderLilies(vec2 p, float aspect, float t, vec2 ripDisp, inout vec3 rgb, inout float ch) {
    vec2 np = vec2(p.x / max(aspect, 0.5), p.y);
    // Skip wide open central swimming basin immediately!
    if (abs(np.x) < 0.40 && abs(np.y) < 0.62) return;

    for (int i = 0; i < 14; i++) {
        vec4 pd = getPadSpec(i, aspect);
        float fi = float(i);
        vec2 bob = vec2(sin(t * 0.48 + fi * 1.7), cos(t * 0.42 + fi * 2.3)) * 0.008 + ripDisp * 0.35;
        vec2 c = pd.xy + bob;
        float rad = pd.z;
        vec2 d = p - c;
        float maxD = rad * 1.25;
        if (dot(d, d) > maxD * maxD) continue;

        float dist = length(d);
        float ang = atan(d.y, d.x);
        float edgeR = rad * (1.0 + 0.025 * sin(ang * 5.0 + fi) + 0.014 * cos(ang * 8.0 - fi));
        float relAng = mod(ang - pd.w + 3.14159265, 6.2831853) - 3.14159265;
        float notchHalf = 0.22 * smoothstep(0.0, edgeR * 0.28, dist);
        float inNotch = smoothstep(notchHalf, notchHalf - 0.07, abs(relAng));

        vec2 sd = p - (c + vec2(0.024, -0.026));
        float sdist = length(sd);
        if (sdist < edgeR * 1.08 && dist >= edgeR * 0.94) {
            float sh = smoothstep(edgeR * 1.08, edgeR * 0.84, sdist) * (1.0 - inNotch * 0.8);
            rgb *= (1.0 - 0.62 * sh);
        }

        float padMask = smoothstep(edgeR + 0.010, edgeR - 0.010, dist) * (1.0 - inNotch);
        if (padMask > 0.05) {
            float rn = dist / max(edgeR, 0.001);
            float veins = spow(0.5 + 0.5 * cos(relAng * 12.0), 6.0) * smoothstep(0.10, 0.86, rn);
            float rim = smoothstep(0.82, 0.98, rn);
            float padTint = 0.76 + 0.36 * fract(fi * 0.37 + 0.15);
            vec3 padCol = mix(uLilyDark.rgb, uLilyBright.rgb, 0.32 + 0.44 * rn + 0.16 * rim + 0.32 * veins) * padTint;
            float sun = clamp(dot(normalize(d + vec2(0.0001)), vec2(-0.55, 0.83)), 0.0, 1.0);
            padCol *= (0.78 + 0.32 * sun);

            rgb = mix(rgb, padCol, padMask);
            if (padMask > 0.45) {
                float lum = dot(padCol, vec3(0.299, 0.587, 0.114));
                ch = veins > 0.48 ? 11.0 : lumToGlyph(lum * 1.45);
            }
        }

        if (padHasLotus(i)) {
            vec2 lc = c + vec2(cos(pd.w + 2.3), sin(pd.w + 2.3)) * (rad * 0.16);
            vec2 ld = p - lc;
            float lrad = rad * 0.54;
            if (dot(ld, ld) < lrad * lrad * 1.32) {
                float ldist = length(ld);
                float lang = atan(ld.y, ld.x) + sin(t * 0.35 + fi) * 0.025;
                float pOuter = abs(cos(lang * 5.0));
                float rOuter = lrad * (0.44 + 0.56 * spow(pOuter, 0.58));
                float outerMask = smoothstep(rOuter + 0.009, rOuter - 0.009, ldist);
                float pInner = abs(cos((lang + 0.31416) * 5.0));
                float rInner = lrad * (0.28 + 0.44 * spow(pInner, 0.65));
                float innerMask = smoothstep(rInner + 0.009, rInner - 0.009, ldist);
                float centerMask = smoothstep(lrad * 0.26, lrad * 0.13, ldist);

                vec3 petalOuter = (i == 6) ? mix(uLotusCol.rgb, vec3(1.0, 0.92, 0.96), 0.40) : uLotusCol.rgb;
                vec3 petalInner = mix(petalOuter, vec3(1.0, 0.94, 0.97), 0.45);
                vec3 goldCenter = vec3(1.00, 0.84, 0.24);

                if (outerMask > 0.05) {
                    float tip = smoothstep(0.25 * lrad, rOuter, ldist);
                    vec3 lCol = mix(petalInner * 0.92, petalOuter * (0.85 + 0.25 * tip), 0.72);
                    rgb = mix(rgb, lCol, outerMask);
                    if (outerMask > 0.45) ch = lumToGlyph(dot(lCol, vec3(0.3, 0.58, 0.12)) * 1.15);
                }
                if (innerMask > 0.05) {
                    rgb = mix(rgb, petalInner, innerMask);
                    if (innerMask > 0.45) ch = lumToGlyph(dot(petalInner, vec3(0.3, 0.58, 0.12)) * 1.20);
                }
                if (centerMask > 0.10) {
                    rgb = mix(rgb, goldCenter, centerMask);
                    if (centerMask > 0.45) ch = 25.0; // '@'
                }
            }
        }
    }
}

void renderPetals(vec2 p, float aspect, float t, vec2 ripDisp, inout vec3 rgb, inout float ch) {
    for (int i = 0; i < 10; i++) {
        float fi = float(i);
        vec2 seed = hash22(vec2(fi * 13.7 + 1.1, fi * 7.3 + 4.9));
        float px = (fract(seed.x + t * (0.007 + seed.y * 0.005)) * 2.0 - 1.0) * aspect * 0.88;
        float py = (fract(seed.y - t * (0.004 + seed.x * 0.004)) * 2.0 - 1.0) * 0.84;
        px += sin(t * 0.65 + fi * 2.1) * 0.025 + ripDisp.x * 0.5;
        py += cos(t * 0.55 + fi * 1.8) * 0.020 + ripDisp.y * 0.5;

        vec2 d = p - vec2(px, py);
        if (dot(d, d) > 0.0014) continue;
        float a = fi * 1.9 + t * 0.30;
        float ca = cos(a), sa = sin(a);
        vec2 rd = vec2(d.x * ca - d.y * sa, d.x * sa + d.y * ca);
        float pd = length(vec2(rd.x / 0.022, rd.y / 0.013));
        if (pd < 1.0) {
            vec3 pCol = mix(uLotusCol.rgb, vec3(1.0, 0.92, 0.96), 0.35 + 0.35 * seed.x);
            rgb = mix(rgb, pCol, smoothstep(1.0, 0.3, pd));
            ch = 11.0; // '*'
        }
    }
}

void renderDragonfly(vec2 p, inout vec3 rgb, inout float ch) {
    float alpha = uDragonfly.w;
    if (alpha <= 0.01) return;
    vec2 rel = p - uDragonfly.xy;
    if (dot(rel, rel) > 0.045) return;

    float ca = cos(uDragonfly.z);
    float sa = sin(uDragonfly.z);
    vec2 loc = vec2(rel.x * ca + rel.y * sa, -rel.x * sa + rel.y * ca);

    float body = smoothstep(0.010, 0.004, abs(loc.y)) * smoothstep(-0.11, -0.09, loc.x) * smoothstep(0.06, 0.04, loc.x);
    float flutter = 0.65 + 0.35 * sin(uDragonflyAnim.x);
    vec2 w1 = vec2((loc.x - 0.012) / 0.022, (abs(loc.y) - 0.055 * flutter) / (0.058 * flutter));
    vec2 w2 = vec2((loc.x + 0.014) / 0.018, (abs(loc.y) - 0.045 * flutter) / (0.048 * flutter));
    float wings = max(smoothstep(1.0, 0.45, length(w1)), smoothstep(1.0, 0.45, length(w2))) * 0.68;

    if (wings > 0.1) {
        rgb = mix(rgb, vec3(0.76, 0.97, 1.0), wings * alpha);
        ch = 30.0; // '~'
    }
    if (body > 0.1) {
        rgb = mix(rgb, vec3(0.24, 0.94, 0.96), body * alpha);
        ch = 18.0; // '#'
    }
}

void main() {
    vec2 grid = max(vec2(1.0), uGridAspect.xy);
    float aspect = max(0.5, uGridAspect.z);
    float t = uGridAspect.w;
    float fishCount = uPondParams.x;

    // Qt Quick qt_TexCoord0.y = 0 at TOP, 1 at BOTTOM -> p.y = +1 at TOP, -1 at BOTTOM
    vec2 cellId = floor(qt_TexCoord0 * grid);
    vec2 uv = (cellId + 0.5) / grid;
    vec2 p = vec2((uv.x * 2.0 - 1.0) * aspect, 1.0 - uv.y * 2.0);

    // 1. Water ripples
    vec3 ring = evalRipples(p);

    // 2. Pond bottom river pebbles & deep water
    vec3 rgb = vec3(0.0);
    float ch = 0.0;
    renderFloorbed(p + ring.xy, aspect, t, rgb, ch);

    // 3. Soft dark cast shadows underneath all koi
    float totalShadow = 0.0;
    vec2 pShadow = p + ring.xy + vec2(-0.048, 0.056);
    for (int i = 0; i < 10; i++) {
        if (float(i) >= fishCount - 0.5) break;
        vec4 spA, spB, mt;
        fetchFish(i, spA, spB, mt);
        float dummyCh;
        vec4 sh = evalKoi(pShadow, spA, spB, mt, true, dummyCh);
        totalShadow = max(totalShadow, sh.a);
    }
    rgb *= (1.0 - 0.68 * totalShadow);

    // 4. All koi in bright sunlit upper layer
    vec2 pFish = p + ring.xy * 0.50;
    for (int i = 0; i < 10; i++) {
        if (float(i) >= fishCount - 0.5) break;
        vec4 spA, spB, mt;
        fetchFish(i, spA, spB, mt);
        float fCh;
        vec4 koi = evalKoi(pFish, spA, spB, mt, false, fCh);
        if (koi.a > 0.02) {
            vec3 submerged = mix(koi.rgb, mix(koi.rgb, uShallowCol.rgb * 1.5, 0.14), 1.0 - koi.a);
            rgb = mix(rgb, submerged, koi.a);
            if (koi.a > 0.30) ch = fCh;
        }
    }

    // 5. Ethereal additive sunlit water ripple gleam (never dulls koi!)
    if (ring.z > 0.035) {
        float gleam = clamp(ring.z * 0.56, 0.0, 0.62);
        rgb = rgb + uRippleCol.rgb * gleam * (1.0 - rgb * 0.45);
        if (ch < 10.0) {
            if (ring.z > 0.42) ch = 31.0;
            else if (ring.z > 0.18) ch = 30.0;
            else ch = 2.0;
        }
    }

    // 6. Mossy river boulders lining perimeter
    renderStoneBank(p, aspect, rgb, ch);

    // 7. Floating lily pads & lotus blooms
    if (uFlags.x > 0.5) {
        renderLilies(p, aspect, t, ring.xy, rgb, ch);
    }

    // 8. Drifting fallen petals
    if (uFlags.y > 0.5) {
        renderPetals(p, aspect, t, ring.xy, rgb, ch);
    }

    // 9. Optional dragonfly
    renderDragonfly(p, rgb, ch);

    // Luminance + gentle filmic roll-off
    rgb *= uPondParams.w;
    rgb = rgb / (vec3(1.0) + rgb * 0.16);
    rgb = clamp(rgb, 0.0, 1.0);

    // Encode glyph index (0..31) in alpha; ShaderEffect uses blending: false so raw RGBA is preserved!
    float glyphNorm = (clamp(floor(ch + 0.5), 0.0, 31.0) + 0.5) / 32.0;
    fragColor = vec4(rgb, glyphNorm);
}
