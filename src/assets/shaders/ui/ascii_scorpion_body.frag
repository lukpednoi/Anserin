#version 440
// Pure-GPU sculpted 3D ASCII Scorpion body + massive chela claws + 8 compact armored legs shader.
// Lives in a small tight box (~360*sc x 360*sc) following the scorpion -> ONLY ~4% of screen pixels, ZERO uDataTex fetches!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_scorpion_body.frag.qsb ascii_scorpion_body.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uBox;       // x: boxX, y: boxY, z: boxW, w: boxH (world screen px)
    vec4 uPose;      // x: scorpX, y: scorpY, z: angle, w: sc
    vec4 uGrid;      // x: cellW, y: cellH, z: rampLen (17.0), w: shimmerStep
    vec4 uAnim;      // x: clawOpenAmt, y: spineBend, z: 0, w: 0
    vec4 uNeonRgb;   // rgb: primary neon
    vec4 uDarkRgb;   // rgb: deep neon

    // 8 IK legs directly in uniform registers: xy = foot world px, zw = knee world px
    // Even indices (0,2,4,6) = left side (-1); Odd indices (1,3,5,7) = right side (+1)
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

void stampPlate(vec2 p, vec2 c, float ang, float rx, float ry, float strength, float hollow,
                inout float val, inout float ridge) {
    float maxR = max(rx, ry) * 1.22;
    vec2 dp = p - c;
    if (abs(dp.x) > maxR || abs(dp.y) > maxR) return;

    float cA = cos(-ang), sA = sin(-ang);
    float lx = (dp.x * cA - dp.y * sA) / max(1.0, rx);
    float ly = (dp.x * sA + dp.y * cA) / max(1.0, ry);
    float d2 = lx * lx + ly * ly;
    if (d2 > 1.25) return;

    if (d2 <= 1.0) {
        float d = sqrt(d2);
        float uRim = (d - 0.84) * 5.55;
        float rim = 1.0 / (1.0 + uRim * uRim);
        float uSp = ly * 4.16;
        float spine = max(0.0, 1.0 - lx * lx * 0.7) / (1.0 + uSp * uSp);
        float dome = (1.0 - d2) * (1.0 - hollow);
        val = max(val, min(1.25, (dome * 0.58 + rim * 0.72 + spine * 0.65) * strength));
        ridge = max(ridge, min(1.20, (rim * 0.62 + spine * 0.85) * strength));
    } else {
        float fall = max(0.0, 1.0 - (sqrt(d2) - 1.0) * 4.0);
        val = max(val, fall * fall * 0.30 * strength);
    }
}

void stampLimb(vec2 p, vec2 a, vec2 b, float r0, float r1, float strength, float ridgeBoost,
               inout float val, inout float ridge) {
    float maxR = max(r0, r1) * 1.20;
    if (p.x < min(a.x, b.x) - maxR || p.x > max(a.x, b.x) + maxR ||
        p.y < min(a.y, b.y) - maxR || p.y > max(a.y, b.y) + maxR) return;

    vec2 v = b - a;
    vec2 pa = p - a;
    float t = clamp(dot(pa, v) / max(0.001, dot(v, v)), 0.0, 1.0);
    float rad = max(1.2, mix(r0, r1, t));
    vec2 diff = pa - v * t;
    float norm2 = dot(diff, diff) / (rad * rad);
    if (norm2 > 1.3924) return;

    if (norm2 < 1.0) {
        float core = 1.0 - norm2;
        val = max(val, (0.36 + 0.68 * sqrt(core) * (0.4 + 0.6 * core)) * strength);
    } else {
        float fall = max(0.0, 1.0 - (sqrt(norm2) - 1.0) * 5.55);
        val = max(val, fall * fall * 0.30 * strength);
    }
    if (norm2 < 0.2304) {
        ridge = max(ridge, (1.0 - sqrt(norm2) * 2.083) * strength * ridgeBoost);
    }
}

void evalLeg(vec2 worldP, vec2 hip, vec2 knee, vec2 foot, float sc, float pairIdx, float archSign,
             inout float val, inout float ridge) {
    vec2 kf = foot - knee;
    float lenKF = max(1.0, length(kf));
    vec2 n = vec2(-kf.y, kf.x) / lenKF * archSign;
    vec2 shinMid = mix(knee, foot, 0.56) + n * (3.2 * sc);
    float tb = 1.0 + pairIdx * 0.05;

    stampLimb(worldP, hip, knee, 8.2 * sc * tb, 6.4 * sc * tb, 1.04, 0.96, val, ridge);
    stampLimb(worldP, knee, shinMid, 6.2 * sc * tb, 4.6 * sc * tb, 1.00, 0.94, val, ridge);
    stampLimb(worldP, shinMid, foot, 4.2 * sc, 2.3 * sc, 0.96, 0.94, val, ridge);
    stampPlate(worldP, knee, atan(knee.y - hip.y, knee.x - hip.x), 5.8 * sc, 5.0 * sc, 1.08, 0.16, val, ridge);
}

void stampCarapacePlate(vec2 loc, float fi, float bend, float sc, float rx, float ry, float hollow,
                        inout float val, inout float ridge) {
    float px = (46.0 - fi * 16.5) * sc;
    float py = bend * fi * fi * 0.65 * sc;
    float pa = bend * fi * 0.08;
    stampPlate(loc, vec2(px, py), pa, rx * sc, ry * sc, 1.14, hollow, val, ridge);
}

void main() {
    float cellW = max(4.0, uGrid.x);
    float cellH = max(6.0, uGrid.y);
    float rampLen = max(2.0, uGrid.z);

    vec2 worldPx = uBox.xy + qt_TexCoord0 * uBox.zw;
    vec2 cellIdx = floor(worldPx / vec2(cellW, cellH));
    vec2 localUv = fract(worldPx / vec2(cellW, cellH));
    vec2 cellCenter = (cellIdx + 0.5) * vec2(cellW, cellH);

    vec2 scorpPos = uPose.xy;
    float ang = uPose.z;
    float sc = max(0.3, uPose.w);
    float cA = cos(ang), sA = sin(ang);

    // Transform cell center into scorpion local space (fwd = +X, right = +Y)
    vec2 dWorld = cellCenter - scorpPos;
    vec2 loc = vec2(dWorld.x * cA + dWorld.y * sA, -dWorld.x * sA + dWorld.y * cA);

    float val = 0.0;
    float ridge = 0.0;

    // 1. 8 Compact Armored Scorpion Legs (side-culled: only checks 4 legs on this side!)
    if (loc.y <= 32.0 * sc) {
        // Left side (-1): pairs 0,1,2,3 -> uLeg0, uLeg2, uLeg4, uLeg6
        vec2 h0 = scorpPos + vec2(cA * 22.0 + sA * 20.0, sA * 22.0 - cA * 20.0) * sc;
        vec2 h1 = scorpPos + vec2(cA *  6.0 + sA * 23.0, sA *  6.0 - cA * 23.0) * sc;
        vec2 h2 = scorpPos + vec2(cA *-12.0 + sA * 23.0, sA *-12.0 - cA * 23.0) * sc;
        vec2 h3 = scorpPos + vec2(cA *-30.0 + sA * 19.0, sA *-30.0 - cA * 19.0) * sc;
        evalLeg(cellCenter, h0, uLeg0.zw, uLeg0.xy, sc, 0.0,  1.0, val, ridge);
        evalLeg(cellCenter, h1, uLeg2.zw, uLeg2.xy, sc, 1.0,  1.0, val, ridge);
        evalLeg(cellCenter, h2, uLeg4.zw, uLeg4.xy, sc, 2.0, -1.0, val, ridge);
        evalLeg(cellCenter, h3, uLeg6.zw, uLeg6.xy, sc, 3.0, -1.0, val, ridge);
    }
    if (loc.y >= -32.0 * sc) {
        // Right side (+1): pairs 0,1,2,3 -> uLeg1, uLeg3, uLeg5, uLeg7
        vec2 h0 = scorpPos + vec2(cA * 22.0 - sA * 20.0, sA * 22.0 + cA * 20.0) * sc;
        vec2 h1 = scorpPos + vec2(cA *  6.0 - sA * 23.0, sA *  6.0 + cA * 23.0) * sc;
        vec2 h2 = scorpPos + vec2(cA *-12.0 - sA * 23.0, sA *-12.0 + cA * 23.0) * sc;
        vec2 h3 = scorpPos + vec2(cA *-30.0 - sA * 19.0, sA *-30.0 + cA * 19.0) * sc;
        evalLeg(cellCenter, h0, uLeg1.zw, uLeg1.xy, sc, 0.0, -1.0, val, ridge);
        evalLeg(cellCenter, h1, uLeg3.zw, uLeg3.xy, sc, 1.0, -1.0, val, ridge);
        evalLeg(cellCenter, h2, uLeg5.zw, uLeg5.xy, sc, 2.0,  1.0, val, ridge);
        evalLeg(cellCenter, h3, uLeg7.zw, uLeg7.xy, sc, 3.0,  1.0, val, ridge);
    }

    // 2. Massive Rounded Chela Claws (symmetric abs(loc.y) -> 1 claw computes BOTH sides!)
    if (loc.x > 20.0 * sc) {
        vec2 symP = vec2(loc.x, abs(loc.y));
        vec2 sh = vec2(38.0, 18.0) * sc;
        vec2 el = vec2(64.0, 58.0) * sc;
        vec2 wr = vec2(104.0, 68.0) * sc;
        vec2 pm = vec2(134.0, 56.0) * sc;

        stampLimb(symP, sh, el, 9.0 * sc, 8.2 * sc, 1.02, 0.98, val, ridge);
        stampLimb(symP, el, wr, 9.0 * sc, 10.6 * sc, 1.04, 1.00, val, ridge);
        stampPlate(symP, el, 0.0, 11.2 * sc, 9.2 * sc, 1.08, 0.22, val, ridge);

        float palmAng = atan(pm.y - wr.y, pm.x - wr.x) - 0.25;
        stampPlate(symP, pm, palmAng, 26.0 * sc, 18.0 * sc, 1.16, 0.28, val, ridge);

        float openAmt = uAnim.x;
        float outA1 = palmAng + (0.28 + openAmt * 0.45);
        vec2 outMid = pm + vec2(cos(outA1), sin(outA1)) * (28.0 * sc);
        float outTipA = outA1 - 0.95;
        vec2 outTip = outMid + vec2(cos(outTipA), sin(outTipA)) * (25.0 * sc);

        float inA1 = palmAng - (0.42 + openAmt * 0.72);
        vec2 inMid = pm + vec2(cos(inA1), sin(inA1)) * (21.0 * sc);
        float inTipA = inA1 + 0.65;
        vec2 inTip = inMid + vec2(cos(inTipA), sin(inTipA)) * (19.0 * sc);

        stampLimb(symP, pm + vec2(cos(outA1), sin(outA1)) * (10.0 * sc), outMid, 9.4 * sc, 6.4 * sc, 1.08, 1.06, val, ridge);
        stampLimb(symP, outMid, outTip, 6.2 * sc, 2.2 * sc, 1.06, 1.12, val, ridge);
        stampLimb(symP, pm + vec2(cos(inA1), sin(inA1)) * (8.0 * sc), inMid, 7.8 * sc, 5.0 * sc, 1.04, 1.02, val, ridge);
        stampLimb(symP, inMid, inTip, 4.8 * sc, 2.0 * sc, 1.02, 1.08, val, ridge);
    }

    // 3. Sculpted 8-Plate Armored Carapace + Mandibles (in local space with gentle spine curve)
    if (abs(loc.y) < 48.0 * sc && loc.x > -90.0 * sc && loc.x < 82.0 * sc) {
        float bend = uAnim.y;
        stampCarapacePlate(loc, 0.0, bend, sc, 16.5, 23.5, 0.22, val, ridge);
        stampCarapacePlate(loc, 1.0, bend, sc, 13.0, 29.5, 0.28, val, ridge);
        stampCarapacePlate(loc, 2.0, bend, sc, 12.6, 31.5, 0.28, val, ridge);
        stampCarapacePlate(loc, 3.0, bend, sc, 12.6, 30.0, 0.28, val, ridge);
        stampCarapacePlate(loc, 4.0, bend, sc, 12.0, 26.5, 0.28, val, ridge);
        stampCarapacePlate(loc, 5.0, bend, sc, 11.2, 22.0, 0.28, val, ridge);
        stampCarapacePlate(loc, 6.0, bend, sc, 10.4, 17.5, 0.28, val, ridge);
        stampCarapacePlate(loc, 7.0, bend, sc,  9.4, 13.5, 0.28, val, ridge);
        // Mandibles (symmetric)
        vec2 symM = vec2(loc.x, abs(loc.y));
        stampLimb(symM, vec2(46.0, 0.0) * sc, vec2(64.0, 8.0) * sc, 5.8 * sc, 2.4 * sc, 1.02, 1.06, val, ridge);
    }

    if (val < 0.14) {
        fragColor = vec4(0.0);
        return;
    }

    float h = cellHash(cellIdx + vec2(uGrid.w * 13.0, 0.0));
    float lum = clamp(val + (h - 0.5) * 0.12, 0.0, 1.0);
    float glyphIdx = clamp(floor(lum * (rampLen - 1.0)), 1.0, rampLen - 1.0);

    vec2 atlasUv = vec2((glyphIdx + clamp(localUv.x, 0.02, 0.98)) / rampLen, clamp(localUv.y, 0.02, 0.98));
    float ga = clamp(texture(uAtlas, atlasUv).a * 1.65, 0.0, 1.0);

    vec3 neonRgb = uNeonRgb.rgb;
    vec3 darkRgb = uDarkRgb.rgb;
    vec3 glyphCol;
    if (ridge > 0.24) {
        float wMix = clamp((ridge - 0.24) / 0.64, 0.0, 1.0);
        glyphCol = mix(neonRgb, vec3(1.0), wMix * 0.92);
    } else if (val > 0.30) {
        float mMix = clamp((val - 0.30) / 0.45, 0.0, 1.0);
        glyphCol = mix(darkRgb * 0.58, neonRgb, mMix);
    } else {
        glyphCol = darkRgb * 0.58;
    }

    fragColor = vec4(glyphCol * ga * qt_Opacity, ga * qt_Opacity);
}
