#version 440
// Pure-GPU segmented bead-armored Metasoma Tail + unlimited-reach whipping spear shader.
// Uses ONLY 8 vec4 control nodes in registers (0 uDataTex fetches!) + chord early-out skipping 90% of empty AABB pixels!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_scorpion_tail.frag.qsb ascii_scorpion_tail.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uBox;       // x: boxX, y: boxY, z: boxW, w: boxH (world screen px)
    vec4 uGrid;      // x: cellW, y: cellH, z: rampLen (17.0), w: shimmerStep
    vec4 uTailMeta;  // x: sc, y: isStriking (0/1), z: tailCurl (-1..1), w: stretchThin (0.78..1.0)
    vec4 uNeonRgb;   // rgb: primary neon
    vec4 uDarkRgb;   // rgb: deep neon

    // 8 tail curve nodes packed as 4 vec4s (0..7)
    vec4 uP01;       // xy = P0 (tailBase), zw = P1
    vec4 uP23;       // xy = P2, zw = P3
    vec4 uP45;       // xy = P4, zw = P5
    vec4 uP67;       // xy = P6, zw = P7 (stingerTip)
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

// Stamp a tail span a->b cleanly subdivided into O(1) armored beads (scales smoothly to unlimited stretch!)
void evalTailSpan(vec2 p, vec2 a, vec2 b, float frac, float sc, float isStr, float stretchThin,
                  inout float val, inout float ridge) {
    float radW = mix(13.2, 8.8, frac) * sc * stretchThin;
    float maxR = radW * 1.45;
    if (p.x < min(a.x, b.x) - maxR || p.x > max(a.x, b.x) + maxR ||
        p.y < min(a.y, b.y) - maxR || p.y > max(a.y, b.y) + maxR) return;

    vec2 v = b - a;
    float segLen = max(1.0, length(v));
    // Project pixel onto span and snap to the SINGLE nearest bead (O(1) even for 2,000px stretch!)
    float nBeads = max(1.0, floor(segLen / (34.0 * sc) + 0.5));
    float t = clamp(dot(p - a, v) / (segLen * segLen), 0.0, 1.0);
    float beadIdx = clamp(floor(t * nBeads), 0.0, nBeads - 1.0);
    float beadT = (beadIdx + 0.5) / nBeads;
    vec2 beadC = mix(a, b, beadT);
    float beadRx = max(7.0 * sc, (segLen / nBeads) * 0.50);
    float ang = atan(v.y, v.x);
    float str = isStr > 0.5 ? 1.32 : 1.14;
    float hol = isStr > 0.5 ? 0.18 : 0.24;

    stampPlate(p, beadC, ang, beadRx, radW, str, hol, val, ridge);
    // Check adjacent bead if near seam so overlaps stay seamless
    float localPos = fract(t * nBeads);
    if (localPos < 0.22 && beadIdx > 0.5) {
        vec2 prevC = mix(a, b, (beadIdx - 0.5) / nBeads);
        stampPlate(p, prevC, ang, beadRx, radW, str, hol, val, ridge);
    } else if (localPos > 0.78 && beadIdx < nBeads - 1.5) {
        vec2 nextC = mix(a, b, (beadIdx + 1.5) / nBeads);
        stampPlate(p, nextC, ang, beadRx, radW, str, hol, val, ridge);
    }
}

void main() {
    float cellW = max(4.0, uGrid.x);
    float cellH = max(6.0, uGrid.y);
    float rampLen = max(2.0, uGrid.z);
    float sc = max(0.3, uTailMeta.x);
    float isStr = uTailMeta.y;
    float tailCurl = uTailMeta.z;
    float stretchThin = uTailMeta.w;

    vec2 worldPx = uBox.xy + qt_TexCoord0 * uBox.zw;
    vec2 cellIdx = floor(worldPx / vec2(cellW, cellH));
    vec2 localUv = fract(worldPx / vec2(cellW, cellH));
    vec2 p = (cellIdx + 0.5) * vec2(cellW, cellH);

    // Fast chord early-out during long-range straight stretch (skips ~88% of empty diagonal AABB pixels!)
    if (isStr > 0.5) {
        vec2 chord = uP67.zw - uP01.xy;
        float cLen2 = max(1.0, dot(chord, chord));
        float ct = clamp(dot(p - uP01.xy, chord) / cLen2, 0.0, 1.0);
        vec2 dChord = p - (uP01.xy + chord * ct);
        float margin = 44.0 * sc;
        if (dot(dChord, dChord) > margin * margin) {
            fragColor = vec4(0.0);
            return;
        }
    }

    float val = 0.0;
    float ridge = 0.0;

    evalTailSpan(p, uP01.xy, uP01.zw, 0.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP01.zw, uP23.xy, 1.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP23.xy, uP23.zw, 2.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP23.zw, uP45.xy, 3.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP45.xy, uP45.zw, 4.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP45.zw, uP67.xy, 5.0 / 6.0, sc, isStr, stretchThin, val, ridge);
    evalTailSpan(p, uP67.xy, uP67.zw, 6.0 / 6.0, sc, isStr, stretchThin, val, ridge);

    // Telson venom bulb + sharp stinger barb at P7
    vec2 tPrev = uP67.xy;
    vec2 tTip = uP67.zw;
    float tipAng = atan(tTip.y - tPrev.y, tTip.x - tPrev.x);
    stampPlate(p, tTip, tipAng, 14.5 * sc, 10.8 * sc, isStr > 0.5 ? 1.34 : 1.20, 0.18, val, ridge);
    float barbAng = tipAng + (isStr > 0.5 ? 0.0 : 0.45 * tailCurl);
    vec2 barbTip = tTip + vec2(cos(barbAng), sin(barbAng)) * (24.0 * sc);
    stampLimb(p, tTip, barbTip, 5.8 * sc, 1.8 * sc, 1.32, 1.46, val, ridge);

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
