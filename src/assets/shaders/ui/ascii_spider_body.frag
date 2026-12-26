#version 440
// z=2 Tight-BBox Pure-GPU Deep Saturated Bold 3D ASCII Spider Shader (~4% screen area per spider!).
// Features: dark obsidian occlusion silhouette (body + all 8 legs) + deep saturated palette (ZERO white washout!)
// + glowing dorsal hourglass + 4 sharp eyes + 8 outward-arching articulated IK legs passed directly in registers.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_spider_body.frag.qsb ascii_spider_body.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uBox;       // x: boxX, y: boxY, z: boxW, w: boxH (world screen px)
    vec4 uPose;      // x: spX, y: spY, z: angle, w: sc
    vec4 uGrid;      // x: cellW, y: cellH, z: rampLen (17.0), w: shimmerStep
    vec4 uAnim;      // x: bodyLean, y: fangTwitch, z: glowAmt, w: clock
    vec4 uDeepRgb;   // rgb: deep obsidian-saturated shadow (L=18%)
    vec4 uMidRgb;    // rgb: rich saturated mid body (L=36%)
    vec4 uBoldRgb;   // rgb: intense bold vivid ridge (L=50%)
    vec4 uHotRgb;    // rgb: fiery hourglass & eye core (L=62%)

    // 8 IK legs directly in uniform registers: xy = foot world px, zw = knee world px
    // Even (0,2,4,6) = left (-1), Odd (1,3,5,7) = right (+1)
    vec4 uLeg0;
    vec4 uLeg1;
    vec4 uLeg2;
    vec4 uLeg3;
    vec4 uLeg4;
    vec4 uLeg5;
    vec4 uLeg6;
    vec4 uLeg7;
};

layout(binding = 1) uniform sampler2D uAtlas;

float cellHash(vec2 cell) {
    vec2 p = fract(cell * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float segDist(vec2 p, vec2 a, vec2 b) {
    vec2 ba = b - a;
    float h = clamp(dot(p - a, ba) / max(0.0001, dot(ba, ba)), 0.0, 1.0);
    return length(p - a - ba * h);
}

void stampPlate(vec2 p, vec2 c, float ang, float rx, float ry, float strength, float hollow, bool hourglass,
                inout float val, inout float ridge) {
    float maxR = max(rx, ry) * 1.24;
    vec2 dp = p - c;
    if (abs(dp.x) > maxR || abs(dp.y) > maxR) return;

    float cA = cos(-ang), sA = sin(-ang);
    float lx = (dp.x * cA - dp.y * sA) / max(1.0, rx);
    float ly = (dp.x * sA + dp.y * cA) / max(1.0, ry);
    float d2 = lx * lx + ly * ly;
    if (d2 > 1.24) return;

    if (d2 <= 1.0) {
        float d = sqrt(d2);
        float uRim = (d - 0.85) * 5.8;
        float rim = 1.0 / (1.0 + uRim * uRim);
        float dome = (1.0 - d2) * (1.0 - hollow);
        float uSp = ly * 4.4;
        float spine = max(0.0, 1.0 - lx * lx * 0.72) / (1.0 + uSp * uSp);

        if (hourglass) {
            float runeBoost = 0.0;
            float ax = abs(lx);
            float ay = abs(ly);
            if (ax < 0.58 && ay < 0.44) {
                float pinch = 0.06 + ax * 0.68;
                if (ay <= pinch && ax >= 0.04) {
                    runeBoost = 1.0 - ax * 0.30;
                }
            }
            val = max(val, min(1.26, (dome * 0.48 + rim * 0.68 + runeBoost * 0.88) * strength));
            ridge = max(ridge, min(1.26, (rim * 0.48 + runeBoost * 1.28) * strength));
        } else {
            val = max(val, min(1.26, (dome * 0.66 + rim * 0.70 + spine * 0.42) * strength));
            ridge = max(ridge, min(1.25, (rim * 0.52 + spine * 0.48) * strength));
        }
    } else {
        float fall = max(0.0, 1.0 - (sqrt(d2) - 1.0) * 4.2);
        val = max(val, fall * fall * 0.28 * strength);
    }
}

void stampLimb(vec2 p, vec2 a, vec2 b, float r0, float r1, float strength, float ridgeBoost,
               inout float val, inout float ridge) {
    float maxR = max(r0, r1) * 1.24;
    if (p.x < min(a.x, b.x) - maxR || p.x > max(a.x, b.x) + maxR ||
        p.y < min(a.y, b.y) - maxR || p.y > max(a.y, b.y) + maxR) return;

    vec2 v = b - a;
    vec2 pa = p - a;
    float t = clamp(dot(pa, v) / max(0.001, dot(v, v)), 0.0, 1.0);
    float rad = max(1.4, mix(r0, r1, t));
    vec2 diff = pa - v * t;
    float norm2 = dot(diff, diff) / (rad * rad);
    if (norm2 > 1.38) return;

    if (norm2 < 1.0) {
        float core = 1.0 - norm2;
        val = max(val, (0.44 + 0.64 * sqrt(core) * (0.45 + 0.55 * core)) * strength);
    } else {
        float fall = max(0.0, 1.0 - (sqrt(norm2) - 1.0) * 5.4);
        val = max(val, fall * fall * 0.30 * strength);
    }
    if (norm2 < 0.28) {
        ridge = max(ridge, (1.0 - sqrt(norm2) * 1.88) * strength * ridgeBoost);
    }
}

void evalLeg(vec2 cellCenter, vec2 worldPx, vec2 hip, vec2 knee, vec2 foot, float sc, float archSign,
             inout float val, inout float ridge, inout float occ) {
    vec2 kf = foot - knee;
    float lenKF = max(1.0, length(kf));
    vec2 n = vec2(-kf.y, kf.x) / lenKF * archSign;
    vec2 shinMid = mix(knee, foot, 0.52) + n * (4.8 * sc);

    // Dark obsidian occlusion backing along leg segments so static white web vanishes behind legs!
    float dFem = segDist(worldPx, hip, knee);
    float dTib = segDist(worldPx, knee, foot);
    occ = max(occ, smoothstep(5.8 * sc, 2.8 * sc, dFem) * 0.86);
    occ = max(occ, smoothstep(4.4 * sc, 2.0 * sc, dTib) * 0.84);

    stampLimb(cellCenter, hip, knee, 5.4 * sc, 4.0 * sc, 1.08, 0.86, val, ridge);
    stampLimb(cellCenter, knee, shinMid, 3.9 * sc, 2.7 * sc, 1.04, 0.84, val, ridge);
    stampLimb(cellCenter, shinMid, foot, 2.6 * sc, 1.5 * sc, 1.00, 0.88, val, ridge);
    stampPlate(cellCenter, knee, atan(knee.y - hip.y, knee.x - hip.x), 4.5 * sc, 3.6 * sc, 1.14, 0.12, false, val, ridge);
}

void main() {
    float cellW = max(3.0, uGrid.x);
    float cellH = max(5.0, uGrid.y);
    float rampLen = max(2.0, uGrid.z);

    vec2 worldPx = uBox.xy + qt_TexCoord0 * uBox.zw;
    vec2 cellIdx = floor(worldPx / vec2(cellW, cellH));
    vec2 localUv = fract(worldPx / vec2(cellW, cellH));
    vec2 cellCenter = (cellIdx + 0.5) * vec2(cellW, cellH);

    vec2 spPos = uPose.xy;
    float ang = uPose.z;
    float sc = max(0.3, uPose.w);
    float cA = cos(ang), sA = sin(ang);

    vec2 dWorldCell = cellCenter - spPos;
    vec2 loc = vec2(dWorldCell.x * cA + dWorldCell.y * sA, -dWorldCell.x * sA + dWorldCell.y * cA);
    vec2 dWorldPx = worldPx - spPos;
    vec2 locPx = vec2(dWorldPx.x * cA + dWorldPx.y * sA, -dWorldPx.x * sA + dWorldPx.y * cA);

    float lean = uAnim.x;
    float twitchAmt = uAnim.y;
    float glowAmt = max(0.0, uAnim.z);
    float clock = uAnim.w;

    float val = 0.0;
    float ridge = 0.0;
    float occ = 0.0;

    // 1. 8 Outward-Arching Articulated Arachnid Legs (side-culled: checks only 4 legs per half!)
    // bendDir: +1 for pairs 0,1 (front); -1 for pairs 2,3 (rear) -> archSign = bendDir * side
    if (loc.y <= 44.0 * sc) {
        // Left side (-1): uLeg0, uLeg2, uLeg4, uLeg6
        vec2 h0 = spPos + vec2(cA * 20.0 + sA * 11.0, sA * 20.0 - cA * 11.0) * sc;
        vec2 h1 = spPos + vec2(cA * 15.0 + sA * 14.0, sA * 15.0 - cA * 14.0) * sc;
        vec2 h2 = spPos + vec2(cA *  8.0 + sA * 14.0, sA *  8.0 - cA * 14.0) * sc;
        vec2 h3 = spPos + vec2(cA *  3.0 + sA * 11.0, sA *  3.0 - cA * 11.0) * sc;
        evalLeg(cellCenter, worldPx, h0, uLeg0.zw, uLeg0.xy, sc, -1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h1, uLeg2.zw, uLeg2.xy, sc, -1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h2, uLeg4.zw, uLeg4.xy, sc,  1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h3, uLeg6.zw, uLeg6.xy, sc,  1.0, val, ridge, occ);
    }
    if (loc.y >= -44.0 * sc) {
        // Right side (+1): uLeg1, uLeg3, uLeg5, uLeg7
        vec2 h0 = spPos + vec2(cA * 20.0 - sA * 11.0, sA * 20.0 + cA * 11.0) * sc;
        vec2 h1 = spPos + vec2(cA * 15.0 - sA * 14.0, sA * 15.0 + cA * 14.0) * sc;
        vec2 h2 = spPos + vec2(cA *  8.0 - sA * 14.0, sA *  8.0 + cA * 14.0) * sc;
        vec2 h3 = spPos + vec2(cA *  3.0 - sA * 11.0, sA *  3.0 + cA * 11.0) * sc;
        evalLeg(cellCenter, worldPx, h0, uLeg1.zw, uLeg1.xy, sc,  1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h1, uLeg3.zw, uLeg3.xy, sc,  1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h2, uLeg5.zw, uLeg5.xy, sc, -1.0, val, ridge, occ);
        evalLeg(cellCenter, worldPx, h3, uLeg7.zw, uLeg7.xy, sc, -1.0, val, ridge, occ);
    }

    // 2. Dark obsidian body occlusion backing + Sculpted Abdomen, Waist, Cephalothorax, Pedipalps & 4 Eyes
    vec2 abdC = vec2(-34.0, lean * 12.0) * sc;
    float abdA = lean * 0.18;
    vec2 headC = vec2(14.0, 0.0) * sc;

    // Occlusion ellipses for body
    vec2 qAbd = (locPx - abdC) / (vec2(35.0, 27.0) * sc);
    vec2 qHd  = (locPx - headC) / (vec2(20.0, 17.0) * sc);
    occ = max(occ, smoothstep(1.08, 0.82, dot(qAbd, qAbd)) * 0.90);
    occ = max(occ, smoothstep(1.08, 0.82, dot(qHd, qHd)) * 0.90);

    if (abs(loc.y) < 42.0 * sc && loc.x > -76.0 * sc && loc.x < 62.0 * sc) {
        stampPlate(loc, abdC, abdA, 32.5 * sc, 25.0 * sc, 1.20, 0.28, true, val, ridge);
        stampPlate(loc, vec2(-2.0, lean * 3.0) * sc, 0.0, 6.4 * sc, 5.6 * sc, 1.02, 0.20, false, val, ridge);
        stampPlate(loc, headC, 0.0, 18.0 * sc, 15.5 * sc, 1.18, 0.24, false, val, ridge);

        // Symmetric pedipalps + fangs
        vec2 symP = vec2(loc.x, abs(loc.y));
        float tw = sin(clock * 28.0) * 0.24 * twitchAmt;
        vec2 pBase = vec2(25.0, 7.5) * sc;
        vec2 pMid  = vec2(38.0, 13.5 + tw * 16.0) * sc;
        vec2 pTip  = vec2(47.0, 6.5 - tw * 12.0) * sc;
        stampLimb(symP, pBase, pMid, 3.3 * sc, 2.5 * sc, 1.05, 0.88, val, ridge);
        stampLimb(symP, pMid, pTip, 2.4 * sc, 1.5 * sc, 1.02, 0.94, val, ridge);

        vec2 fBase = vec2(28.0, 3.4) * sc;
        vec2 fTip  = vec2(36.0, 2.0 + tw * 6.0) * sc;
        stampLimb(symP, fBase, fTip, 2.6 * sc, 1.4 * sc, 1.16, 1.20, val, ridge);

        // 4 Crisp Glowing Eyes (symmetric pair 0 + pair 1)
        float dEye0 = length(symP - vec2(28.5, 3.4) * sc);
        float dEye1 = length(symP - vec2(26.0, 7.4) * sc);
        if (dEye0 < 3.6 * sc || dEye1 < 2.8 * sc) {
            val = 1.25;
            ridge = 1.25;
        }
    }

    // 3. Optional subtle deep ambient spider aura (inside tight bbox, zero extra pass!)
    vec3 outCol = vec3(0.0);
    float outA = 0.0;
    if (glowAmt > 0.02) {
        float gR = 140.0 * sc;
        float dG = length(dWorldPx);
        if (dG < gR) {
            float t = dG / gR;
            float ga = (t < 0.5 ? mix(0.32, 0.14, t * 2.0) : mix(0.14, 0.0, (t - 0.5) * 2.0)) * glowAmt;
            outCol = mix(uBoldRgb.rgb, uDeepRgb.rgb, t);
            outA = ga;
        }
    }

    // Composite dark obsidian occlusion silhouette over aura so static white web disappears cleanly behind spider!
    if (occ > 0.01) {
        vec3 darkInk = vec3(2.0, 5.0, 13.0) / 255.0;
        outCol = mix(outCol, darkInk, occ);
        outA = max(outA, occ);
    }

    // 4. Composite Deep Saturated Bold 3D ASCII Spider Glyphs (Option 1A: ZERO white washout!)
    if (val >= 0.13) {
        float h = cellHash(cellIdx + vec2(uGrid.w * 13.0, 0.0));
        float lum = clamp(val + (h - 0.5) * 0.10, 0.0, 1.0);
        float glyphIdx = clamp(floor(lum * (rampLen - 1.0)), 2.0, rampLen - 1.0);

        vec2 atlasUv = vec2((glyphIdx + clamp(localUv.x, 0.02, 0.98)) / rampLen, clamp(localUv.y, 0.02, 0.98));
        float ga = clamp(texture(uAtlas, atlasUv).a * 1.72, 0.0, 1.0);

        vec3 glyphCol;
        if (ridge > 0.34) {
            float wMix = clamp((ridge - 0.34) * 1.40, 0.0, 1.0);
            glyphCol = (wMix > 0.65)
                ? mix(uBoldRgb.rgb, uHotRgb.rgb, (wMix - 0.65) / 0.35)
                : mix(uMidRgb.rgb, uBoldRgb.rgb, wMix / 0.65);
        } else if (val > 0.32) {
            float mMix = clamp((val - 0.32) * 2.10, 0.0, 1.0);
            glyphCol = mix(uDeepRgb.rgb, uMidRgb.rgb, mMix);
        } else {
            glyphCol = uDeepRgb.rgb;
        }

        outCol = mix(outCol, glyphCol, ga);
        outA = max(outA, ga);
    }

    if (outA <= 0.002) {
        fragColor = vec4(0.0);
        return;
    }

    fragColor = vec4(outCol * outA * qt_Opacity, outA * qt_Opacity);
}
