#version 440
// Interactive multi-depth starfield + nearest-star cursor beams for Anserin Default panels.
// Deterministic O(1) 3x3 grid star lookup matches StarFieldBackdrop.qml JS positions exactly.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o star_constellation.frag.qsb star_constellation.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSizeEdge;    // x: width, y: height, z: cornerRadius, w: edge (0=left, 1=right)
    vec4 uParams;      // x: time, y: starCount, z: gridCols, w: gridRows
    vec4 uStyle;       // x: glow, y: drift, z: cometOn, w: webOn
    vec4 uFlags;       // x: isLight, y: isGlass, z: maxRadius, w: beamCount
    vec4 uMouse;       // x: mx, y: my, z: presence, w: primaryConn

    vec4 uBgTop;       // theme top backdrop tint
    vec4 uBgBot;       // theme bottom backdrop tint
    vec4 uAccent;      // mauve / primary beam accent
    vec4 uAccent2;     // peach / secondary beam accent

    // Up to 6 simultaneous active beams:
    //   bPosN  = (starX, starY, endX, endY)
    //   bMetaN = (strength, isPrimaryWeight, sparkPhase, ringLife)
    vec4 bPos0;
    vec4 bPos1;
    vec4 bPos2;
    vec4 bPos3;
    vec4 bPos4;
    vec4 bPos5;

    vec4 bMeta0;
    vec4 bMeta1;
    vec4 bMeta2;
    vec4 bMeta3;
    vec4 bMeta4;
    vec4 bMeta5;
};

float h21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Exact 12-bit modular arithmetic in float32/float64 (all intermediates are exact integers < 2^24;
// power-of-two scaling 2^-12 and 2^-6 avoids rcp/FMA divergence between GLSL and JS).
float mod4096(float x) {
    return x - 4096.0 * floor(x * 0.000244140625);
}

float starHashInt(float c, float r, float salt) {
    float h = mod4096(c * 197.0 + r * 733.0 + salt * 1361.0 + 577.0);
    h = mod4096(mod4096(h * h) + h * 1721.0 + 1373.0);
    float hi = floor(h * 0.015625);
    float lo = h - hi * 64.0;
    h = mod4096(lo * 1993.0 + hi * 541.0 + c * 31.0 + r * 67.0 + salt * 113.0 + 919.0);
    h = mod4096(mod4096(h * h) + h * 1181.0 + 2749.0);
    return h;
}

float starHash(float c, float r, float salt) {
    return starHashInt(c, r, salt) * 0.000244140625;
}

// Signed distance to a rounded box whose screen-touching edge stays flat (0 radius)
float edgePanelSdf(vec2 p, vec2 sz, float r, float isRight) {
    float rr = clamp(r, 0.0, min(sz.x, sz.y) * 0.5);
    vec2 center = sz * 0.5;
    vec2 q = p - center;
    // Extend slightly beyond the flat screen edge so that side stays sharp 0 px
    float rad = rr;
    if (isRight < 0.5) {
        if (q.x < 0.0) rad = 0.0;
    } else {
        if (q.x > 0.0) rad = 0.0;
    }
    vec2 b = abs(q) - center + rad;
    return length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - rad;
}

vec2 segInfo(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float len2 = dot(ab, ab);
    float h = len2 > 0.0001 ? clamp(dot(p - a, ab) / len2, 0.0, 1.0) : 0.0;
    return vec2(length(p - (a + ab * h)), h);
}

float starGlint(vec2 d, float len, float thick) {
    float gx = exp(-abs(d.y) / thick) * smoothstep(len, 0.0, abs(d.x));
    float gy = exp(-abs(d.x) / thick) * smoothstep(len, 0.0, abs(d.y));
    return max(gx, gy);
}

// Accumulate one beam (aura + colored mid + bright core + ignition ring + comet spark + tip flash)
void accumBeam(vec2 p, vec4 bp, vec4 bm, vec2 mouseXY, float mouseOn, float glow, float cometOn, float isLight,
               vec3 acc, vec3 acc2, vec3 coreCol, inout vec3 addCol, inout float addAlpha) {
    float str = bm.x;
    if (str <= 0.004) return;
    float rankW = bm.y;
    float sparkP = bm.z;
    float ringL = bm.w;

    vec2 a = bp.xy;
    vec2 b = bp.zw;
    vec2 si = segInfo(p, a, b);
    float d = si.x;
    float h = si.y;

    float gClamped = min(1.3, glow);
    vec3 beamTint = mix(acc, acc2, clamp(h * 1.05, 0.0, 1.0));

    // Pass 1: soft luminous outer aura
    float auraW = mix(2.4, 4.2, rankW) * gClamped;
    float aura = exp(-(d * d) / max(0.5, auraW * auraW * 1.4)) * (0.24 * str);

    // Pass 2: crisp colored mid beam
    float midW = mix(0.75, 1.25, rankW);
    float mid = smoothstep(midW + 0.9, max(0.05, midW - 0.55), d) * (0.80 * str);

    // Pass 3: razor-thin bright core
    float coreW = mix(0.32, 0.55, rankW);
    float coreA = (isLight > 0.5 ? 0.38 : 0.88) * str * mix(0.62, 1.0, rankW);
    float core = smoothstep(coreW + 0.65, 0.0, d) * coreA;

    vec3 c = beamTint * (aura + mid) + coreCol * core;
    float aSum = aura * 0.72 + mid * 0.88 + core;

    // Origin ignition ring on fresh star lock
    if (ringL > 0.001 && ringL < 0.999) {
        float rk = 1.0 - pow(1.0 - ringL, 3.0);
        float rRad = 3.0 + rk * 15.0;
        float dOrigin = length(p - a);
        float ring = smoothstep(1.35, 0.0, abs(dOrigin - rRad)) * (1.0 - rk) * 0.58 * str;
        c += acc * ring;
        aSum += ring * 0.85;
    }

    // Mid-flight leading bolt tip flash while shooting toward cursor
    float tipDistToMouse = length(b - mouseXY);
    if (mouseOn > 0.2 && tipDistToMouse > 3.0) {
        float dTip = length(p - b);
        float tipGlow = exp(-dTip / max(1.0, 4.0 * gClamped)) * 0.65 * str;
        float tipCore = smoothstep(2.4, 0.3, dTip) * 0.95 * str;
        c += mix(acc2, coreCol, 0.65) * tipGlow + coreCol * tipCore;
        aSum += tipGlow * 0.6 + tipCore;
    }

    // Traveling comet pulse spark (Preset 2C)
    if (cometOn > 0.5 && length(b - a) > 12.0 && tipDistToMouse < 18.0) {
        vec2 sp = mix(a, b, sparkP);
        float tailStart = max(0.0, sparkP - 0.18);
        vec2 tp = mix(a, b, tailStart);
        vec2 ti = segInfo(p, tp, sp);
        float sFade = sin(clamp(sparkP, 0.0, 1.0) * 3.14159265) * str;
        float tail = smoothstep(1.6, 0.0, ti.x) * ti.y * 0.78 * sFade;
        float dSp = length(p - sp);
        float head = exp(-dSp / 2.9) * 0.95 * sFade + smoothstep(1.8, 0.2, dSp) * 0.8 * sFade;
        c += mix(acc2, coreCol, 0.75) * (tail + head);
        aSum += (tail + head) * 0.85;
    }

    addCol += c;
    addAlpha += aSum;
}

float starLockBoost(vec2 starPos, vec4 bp, vec4 bm) {
    if (bm.x <= 0.01) return 0.0;
    float d = length(starPos - bp.xy);
    return d < 2.2 ? bm.x * (0.65 + 0.35 * bm.y) : 0.0;
}

float dustLayer(vec2 p, float cell, float keep, float t, float seed) {
    vec2 g = floor(p / cell);
    float r = h21(g + vec2(seed * 3.1, seed * 1.7));
    if (r < keep) return 0.0;
    vec2 c = (g + 0.16 + 0.68 * vec2(h21(g + vec2(7.1, 2.3)), h21(g + vec2(3.7, 9.1)))) * cell;
    float d = length(p - c);
    float rad = 0.55 + r * 0.65;
    float tw = 0.65 + 0.35 * sin(t * (0.7 + r * 1.5) + r * 29.0);
    return smoothstep(rad + 0.85, 0.1, d) * (0.14 + 0.26 * r) * tw;
}

void main() {
    vec2 sz = max(vec2(1.0), uSizeEdge.xy);
    vec2 p = qt_TexCoord0 * sz;
    float sd = edgePanelSdf(p, sz, uSizeEdge.z, uSizeEdge.w);
    float mask = smoothstep(0.75, -0.75, sd);
    if (mask <= 0.002) {
        fragColor = vec4(0.0);
        return;
    }

    float t = uParams.x;
    float cols = max(1.0, uParams.z);
    float rows = max(1.0, uParams.w);
    float cw = sz.x / cols;
    float ch = sz.y / rows;

    float glow = uStyle.x;
    float drift = uStyle.y;
    float cometOn = uStyle.z;
    float webOn = uStyle.w;

    float isLight = uFlags.x;
    float isGlass = uFlags.y;
    float maxRadius = max(40.0, uFlags.z);

    vec3 acc = uAccent.rgb;
    vec3 acc2 = uAccent2.rgb;
    vec3 coreCol = vec3(1.0);
    vec3 starWarm = isLight > 0.5 ? vec3(0.34, 0.27, 0.61) : vec3(1.0, 0.96, 0.88);
    vec3 starCool = isLight > 0.5 ? vec3(0.24, 0.32, 0.53) : vec3(0.84, 0.89, 1.0);
    float starScale = isLight > 0.5 ? 0.86 : 1.0;
    float beamScale = isLight > 0.5 ? 0.88 : (isGlass > 0.5 ? 1.08 : 1.0);

    // 1. Ambient theme backdrop + gentle cosmic nebula sheen
    vec2 uv = p / sz;
    float bgMix = clamp(uv.y * 0.85 + uv.x * 0.15, 0.0, 1.0);
    vec3 bgCol = mix(uBgTop.rgb, uBgBot.rgb, bgMix);

    vec2 n1p = uv - vec2(0.24 + sin(t * 0.08) * 0.04, 0.24 + cos(t * 0.07) * 0.04);
    float n1 = exp(-dot(n1p, n1p) * 3.4) * (isGlass > 0.5 ? 0.18 : 0.085);
    vec2 n2p = uv - vec2(0.78 + cos(t * 0.06) * 0.04, 0.76 + sin(t * 0.09) * 0.04);
    float n2 = exp(-dot(n2p, n2p) * 3.8) * (isGlass > 0.5 ? 0.14 : 0.060);
    bgCol += acc * n1 + acc2 * n2;

    float bgAlpha = isGlass > 0.5 ? 0.28 : (isLight > 0.5 ? 0.94 : 0.96);

    // 2. Fine background dust stars (two subtle layers)
    float dVal = dustLayer(p, 38.0, 0.62, t, 1.3) + dustLayer(p + vec2(19.0, 11.0), 54.0, 0.70, t * 0.85, 4.7);
    vec3 dustCol = mix(starCool, starWarm, 0.5) * dVal * starScale;
    float dustA = clamp(dVal * starScale, 0.0, 1.0);

    // 3. Optional Constellation Web links between currently locked stars (Preset 1C)
    vec3 fxCol = vec3(0.0);
    float fxAlpha = 0.0;
    if (webOn > 0.5) {
        vec4 pArr[6]; pArr[0] = bPos0; pArr[1] = bPos1; pArr[2] = bPos2; pArr[3] = bPos3; pArr[4] = bPos4; pArr[5] = bPos5;
        vec4 mArr[6]; mArr[0] = bMeta0; mArr[1] = bMeta1; mArr[2] = bMeta2; mArr[3] = bMeta3; mArr[4] = bMeta4; mArr[5] = bMeta5;
        float webLim = maxRadius * 0.92;
        for (int i = 0; i < 6; i++) {
            if (mArr[i].x <= 0.03) continue;
            for (int j = i + 1; j < 6; j++) {
                if (mArr[j].x <= 0.03) continue;
                float sdPair = length(pArr[i].xy - pArr[j].xy);
                if (sdPair < webLim && sdPair > 4.0) {
                    vec2 wi = segInfo(p, pArr[i].xy, pArr[j].xy);
                    float wf = (1.0 - sdPair / webLim) * min(mArr[i].x, mArr[j].x);
                    float line = smoothstep(1.15, 0.0, wi.x) * wf * 0.24 * glow * beamScale;
                    fxCol += acc * line;
                    fxAlpha += line * 0.85;
                }
            }
        }
    }

    // 4. Shooting beams (up to 6 active slots)
    vec2 mXY = uMouse.xy;
    float mPres = uMouse.z;
    float mConn = uMouse.w;
    accumBeam(p, bPos0, bMeta0, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);
    accumBeam(p, bPos1, bMeta1, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);
    accumBeam(p, bPos2, bMeta2, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);
    accumBeam(p, bPos3, bMeta3, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);
    accumBeam(p, bPos4, bMeta4, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);
    accumBeam(p, bPos5, bMeta5, mXY, mPres, glow * beamScale, cometOn, isLight, acc, acc2, coreCol, fxCol, fxAlpha);

    // 5. Cursor impact halo & delicate 4-point glint
    if (mPres > 0.01) {
        float cStr = mPres * (0.30 + 0.70 * mConn) * min(1.35, glow) * beamScale;
        float dM = length(p - mXY);
        float haloR = 13.0 + mConn * 10.0;
        float halo = exp(-(dM * dM) / max(1.0, haloR * haloR * 0.28)) * 0.36 * cStr;
        float cCore = smoothstep(2.6, 0.2, dM) * 0.55 * cStr;
        vec3 cTint = mix(acc2, coreCol, 0.55);
        fxCol += cTint * halo + coreCol * cCore;
        fxAlpha += halo * 0.6 + cCore;
        if (mConn > 0.15) {
            float gLen = 5.5 + mConn * 4.5;
            float gAmt = starGlint(p - mXY, gLen, 0.62) * mConn * 0.68 * mPres;
            vec3 gCol = isLight > 0.5 ? acc : coreCol;
            fxCol += gCol * gAmt;
            fxAlpha += gAmt * 0.9;
        }
    }

    // 6. Interactive Stars (O(1) 3x3 cell neighborhood matching JS exact coordinates)
    vec3 starCol = vec3(0.0);
    float starA = 0.0;
    float baseC = floor(p.x / cw);
    float baseR = floor(p.y / ch);
    for (int dy = -1; dy <= 1; dy++) {
        float r = baseR + float(dy);
        if (r < 0.0 || r >= rows) continue;
        for (int dx = -1; dx <= 1; dx++) {
            float c = baseC + float(dx);
            if (c < 0.0 || c >= cols) continue;
            float keepInt = starHashInt(c, r, 0.0);
            // Exact integer keep test matching JS (avoids float32/float64 division boundary mismatches)
            if (keepInt * (cols * rows) >= uParams.y * 4096.0) continue;

            float keepRoll = keepInt * 0.000244140625;
            float jx = starHash(c, r, 1.0);
            float jy = starHash(c, r, 2.0);
            float tierRoll = starHash(c, r, 3.0);
            float dPhase = starHash(c, r, 4.0) * 6.283185;
            float dSx = 0.22 + starHash(c, r, 5.0) * 0.30;
            float dSy = 0.20 + starHash(c, r, 6.0) * 0.30;
            float dAx = 3.0 + starHash(c, r, 7.0) * 7.5;
            float dAy = 3.0 + starHash(c, r, 8.0) * 7.5;
            float phase = starHash(c, r, 9.0) * 6.283185;
            float tintMix = starHash(c, r, 10.0);

            float ax = (c + 0.16 + jx * 0.68) * cw;
            float ay = (r + 0.16 + jy * 0.68) * ch;
            vec2 sPos = vec2(
                ax + sin(t * dSx + dPhase) * dAx * drift,
                ay + cos(t * dSy + dPhase * 1.3) * dAy * drift
            );

            float d = length(p - sPos);
            if (d > 26.0) continue;

            float boost = 0.0;
            boost = max(boost, starLockBoost(sPos, bPos0, bMeta0));
            boost = max(boost, starLockBoost(sPos, bPos1, bMeta1));
            boost = max(boost, starLockBoost(sPos, bPos2, bMeta2));
            boost = max(boost, starLockBoost(sPos, bPos3, bMeta3));
            boost = max(boost, starLockBoost(sPos, bPos4, bMeta4));
            boost = max(boost, starLockBoost(sPos, bPos5, bMeta5));

            float isFocal = tierRoll > 0.74 ? 1.0 : 0.0;
            float rad = isFocal > 0.5 ? (1.7 + tierRoll * 0.8) : (1.0 + keepRoll * 0.65);
            float baseAl = isFocal > 0.5 ? 0.78 : 0.52;
            float tw = 0.72 + 0.28 * sin(t * (1.0 + tierRoll * 1.9) + phase);
            float al = clamp((baseAl * tw + boost * 0.55) * starScale, 0.0, 1.0);

            vec3 sRgb = mix(starCool, starWarm, step(0.5, tintMix));
            sRgb = mix(sRgb, acc, boost * 0.52);

            float haloR = rad * (2.6 + boost * 3.4);
            float sHalo = exp(-(d * d) / max(0.5, haloR * haloR * 0.30)) * al * (0.48 + boost * 0.34);
            float sCore = smoothstep(rad * (0.95 + boost * 0.42) + 0.55, 0.0, d) * clamp(al + 0.24, 0.0, 1.0);

            vec3 sc = mix(sRgb, acc, 0.32 * boost) * sHalo + (isLight > 0.5 && boost < 0.3 ? sRgb : coreCol) * sCore;
            float sa = sHalo * 0.72 + sCore;

            if (isFocal > 0.5 || boost > 0.22) {
                float gLen = rad * (2.9 + boost * 3.2);
                float gAmt = starGlint(p - sPos, gLen, 0.55) * (al * (isFocal > 0.5 ? 0.42 : 0.16) + boost * 0.48);
                sc += (isLight > 0.5 ? acc : coreCol) * gAmt;
                sa += gAmt * 0.85;
            }

            starCol += sc;
            starA += sa;
        }
    }

    // Composite cleanly in premultiplied alpha
    vec3 outRgb;
    float outA;
    if (isLight > 0.5) {
        outRgb = bgCol * bgAlpha;
        outA = bgAlpha;
        // Blend dust, beams, stars cleanly without dark halo edges
        float dA = clamp(dustA, 0.0, 1.0);
        outRgb = mix(outRgb, dustCol * 0.6, dA);
        outA = max(outA, dA);

        float fA = clamp(fxAlpha * 0.82, 0.0, 1.0);
        outRgb = outRgb * (1.0 - fA) + clamp(fxCol, 0.0, 1.0) * fA;
        outA = max(outA, fA);

        float sA = clamp(starA * 0.90, 0.0, 1.0);
        outRgb = outRgb * (1.0 - sA) + clamp(starCol, 0.0, 1.0) * sA;
        outA = max(outA, sA);
    } else {
        outRgb = bgCol * bgAlpha + dustCol + fxCol + starCol;
        outA = clamp(bgAlpha + dustA * 0.5 + fxAlpha * 0.75 + starA * 0.85, 0.0, 1.0);
        outRgb = clamp(outRgb, 0.0, outA + 0.001);
        // Slightly allow bright cores in opaque mode to glow crisply
        if (bgAlpha > 0.8) outRgb = min(vec3(1.0), bgCol * bgAlpha + dustCol + fxCol + starCol);
    }

    float finalM = mask * qt_Opacity;
    fragColor = vec4(outRgb * finalM, outA * finalM);
}
