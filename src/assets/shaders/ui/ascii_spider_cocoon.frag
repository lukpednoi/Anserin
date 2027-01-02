#version 440
// z=1 Tight-BBox Pure-GPU Code-Capture & 5-Second Pure-White ASCII Silk Cocoon Shader.
// Lives ONLY inside small ~160x160 boxes around active code captures (0% GPU when idle!).
// Renders snagged trembling code -> growing non-glowing pure-white ASCII cocoon -> active front-leg silk strands!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_spider_cocoon.frag.qsb ascii_spider_cocoon.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uBox;       // x: boxX, y: boxY, z: boxW, w: boxH (world px)
    vec4 uInfo;      // x: cx, y: cy, z: state (0:snag, 1:wrap, 2:cocoon, 3:dissolve), w: progress (wrapProg or fade)
    vec4 uExtra;     // x: baseSc, y: seed, z: clock, w: captureScrollTime
    vec4 uGrid;      // x: cellW, y: cellH, z: screenW, w: screenH
    vec4 uWrapFlag;  // x: isWrapping (0/1), y: wrapClock, z: lifeFade (0..1), w: dissolveScale
    vec4 uLegTips01; // xy: frontLeg0 world px, zw: frontLeg1 world px
    vec4 uLegTips23; // xy: frontLeg2 world px, zw: frontLeg3 world px
};

layout(binding = 1) uniform sampler2D uSilkAtlas;
layout(binding = 2) uniform sampler2D uCodeTex;

const float PI = 3.14159265359;

float dirGlyph(vec2 v) {
    float a = atan(v.y, v.x);
    if (a < 0.0) a += PI;
    if (a < 0.39 || a > 2.75) return 1.0;
    if (a < 1.18) return 4.0;
    if (a < 1.96) return 3.0;
    return 2.0;
}

float segDist(vec2 p, vec2 a, vec2 b) {
    vec2 ba = b - a;
    float h = clamp(dot(p - a, ba) / max(0.0001, dot(ba, ba)), 0.0, 1.0);
    return length(p - a - ba * h);
}

float sampleCapturedCode(vec2 px, float W, float capTime) {
    float u = clamp(px.x / max(1.0, W), 0.0, 0.9999);
    float colIdx = floor(u * 5.0);
    float spd = (6.5 + mod(colIdx, 3.0) * 1.8) * (mod(colIdx, 2.0) < 0.5 ? 1.0 : -0.85);
    float initOff = mod(colIdx * 137.0, 1088.0);
    float yTile = mod(px.y + initOff + spd * capTime, 1088.0);
    return texture(uCodeTex, vec2(u, yTile / 1088.0)).a;
}

void evalWrapThread(vec2 cellCenter, vec2 center, vec2 tip, float a, float baseSc, float hitR, inout float sGlyph) {
    vec2 tgt = center + vec2(cos(a), sin(a)) * (14.0 * baseSc);
    if (segDist(cellCenter, tip, tgt) <= hitR) {
        sGlyph = dirGlyph(tgt - tip);
    }
}

void main() {
    vec2 worldPx = uBox.xy + qt_TexCoord0 * uBox.zw;
    vec2 cellSz = max(vec2(3.0, 5.0), uGrid.xy);
    vec2 cellIdx = floor(worldPx / cellSz);
    vec2 localUv = fract(worldPx / cellSz);
    vec2 cellCenter = (cellIdx + 0.5) * cellSz;

    vec2 center = uInfo.xy;
    float st = uInfo.z;
    float wProg = clamp(uInfo.w, 0.0, 1.0);
    float baseSc = max(0.4, uExtra.x);
    float seed = uExtra.y;
    float clock = uExtra.z;
    float capTime = uExtra.w;
    float W = max(1.0, uGrid.z);
    float lifeFade = clamp(uWrapFlag.z, 0.0, 1.0);
    float dissolveScale = max(0.15, uWrapFlag.w);

    if (lifeFade <= 0.01) {
        fragColor = vec4(0.0);
        return;
    }

    vec3 outCol = vec3(0.0);
    float outA = 0.0;

    // 1. Snagged state: vibrating captured code patch + 5 radiating pure-white snag silk strands
    if (st < 0.5) {
        vec2 jit = vec2(sin(clock * 32.0 + seed), cos(clock * 38.0 + seed * 1.4)) * (2.2 * baseSc);
        vec2 dp = worldPx - (center + jit);
        vec2 q = dp / vec2(40.0 * baseSc, 26.0 * baseSc);
        if (dot(q, q) < 1.0) {
            float cm = sampleCapturedCode(worldPx - jit, W, capTime);
            if (cm > 0.08) {
                float a = clamp(cm * 0.95, 0.0, 1.0) * lifeFade;
                outCol = vec3(155.0, 210.0, 255.0) / 255.0;
                outA = a;
            }
        }

        // 5 radiating pure-white snag strands
        float bestGlyph = 0.0;
        float hitR = max(cellSz.x * 0.72, cellSz.y * 0.50);
        for (int k = 0; k < 5; k++) {
            float a = seed + float(k) * (2.0 * PI / 5.0);
            vec2 endPt = center + vec2(cos(a) * 32.0 * baseSc, sin(a) * 24.0 * baseSc);
            float d = segDist(cellCenter, center + jit, endPt);
            if (d <= hitR) {
                bestGlyph = dirGlyph(endPt - (center + jit));
            }
        }
        if (bestGlyph > 0.5) {
            vec2 auv = vec2((bestGlyph + clamp(localUv.x, 0.02, 0.98)) / 16.0, clamp(localUv.y, 0.02, 0.98));
            float ga = clamp(texture(uSilkAtlas, auv).a * 1.42, 0.0, 1.0) * 0.80 * lifeFade;
            outCol = mix(outCol, vec3(1.0), ga);
            outA = max(outA, ga);
        }

        fragColor = vec4(outCol * outA * qt_Opacity, outA * qt_Opacity);
        return;
    }

    // 2. Wrapping / Finished 5-Second Pure-White Cocoon / Dissolving
    float rx = (15.0 + 15.0 * wProg) * baseSc * dissolveScale;
    float ry = (18.0 + 18.0 * wProg) * baseSc * dissolveScale;
    vec2 dpPx = worldPx - center;
    vec2 qPx = dpPx / max(vec2(1.0), vec2(rx, ry));
    float d2Px = dot(qPx, qPx);

    // Subtle dark backing oval so woven white silk reads crisply over web/code
    if (d2Px < 1.08) {
        float backA = smoothstep(1.08, 0.82, d2Px) * 0.72 * lifeFade;
        outCol = vec3(3.0, 6.0, 14.0) / 255.0;
        outA = backA;
    }

    // Trapped real blue code characters visibly pulled inward into the cocoon
    float codeVis = (st < 1.5) ? (1.0 - wProg * 0.50) : (0.45 * lifeFade);
    if (codeVis > 0.04 && d2Px < 1.35) {
        float pull = 1.0 + wProg * wProg * 1.35;
        vec2 srcPx = center + dpPx * pull;
        float cm = sampleCapturedCode(srcPx, W, capTime);
        float edgeMask = smoothstep(1.30, 0.65, d2Px);
        float ca = clamp(cm * codeVis * edgeMask, 0.0, 1.0);
        if (ca > 0.02) {
            vec3 codeCol = vec3(128.0, 198.0, 255.0) / 255.0;
            outCol = mix(outCol, codeCol, ca);
            outA = max(outA, ca);
        }
    }

    // Crisp non-glowing pure-white woven ASCII silk shell
    vec2 dpCell = (cellCenter - center) / max(vec2(1.0), vec2(rx, ry));
    float d2Cell = dot(dpCell, dpCell);
    if (d2Cell <= 1.04) {
        float ws1 = sin((dpCell.x * 2.6 + dpCell.y * 4.2) * 3.0 + seed);
        float ws2 = sin((-dpCell.x * 3.1 + dpCell.y * 2.8) * 2.6 + seed * 1.7);
        float weave = max(ws1, ws2);
        if (st >= 1.5 || weave >= (1.0 - wProg * 2.15)) {
            float glyph = 12.0; // '#'
            if (d2Cell > 0.72) glyph = (dpCell.x * dpCell.y > 0.0) ? 4.0 : 2.0; // '\' or '/'
            else if (weave > 0.52) glyph = 14.0; // '@'
            else if (weave > 0.05) glyph = 13.0; // '%'
            else if (weave > -0.35) glyph = 6.0; // '='
            else glyph = 5.0;                    // '~'

            float bandAlpha = (d2Cell < 0.55 && weave > 0.25) ? 1.0 : (d2Cell < 0.88 ? 0.84 : 0.56);
            vec2 auv = vec2((glyph + clamp(localUv.x, 0.02, 0.98)) / 16.0, clamp(localUv.y, 0.02, 0.98));
            float ga = clamp(texture(uSilkAtlas, auv).a * 1.48, 0.0, 1.0) * bandAlpha * lifeFade;
            if (ga > 0.01) {
                outCol = mix(outCol, vec3(1.0), ga);
                outA = max(outA, ga);
            }
        }
    }

    // 3. Active crisp pure-white silk threads connecting spider's 4 front wrapping leg tips onto cocoon
    if (uWrapFlag.x > 0.5) {
        float wClk = uWrapFlag.y;
        float hitR = max(cellSz.x * 0.70, cellSz.y * 0.48);
        float sGlyph = 0.0;
        evalWrapThread(cellCenter, center, uLegTips01.xy, wClk * 15.0 + 0.0, baseSc, hitR, sGlyph);
        evalWrapThread(cellCenter, center, uLegTips01.zw, wClk * 15.0 + 1.6, baseSc, hitR, sGlyph);
        evalWrapThread(cellCenter, center, uLegTips23.xy, wClk * 15.0 + 3.2, baseSc, hitR, sGlyph);
        evalWrapThread(cellCenter, center, uLegTips23.zw, wClk * 15.0 + 4.8, baseSc, hitR, sGlyph);
        if (sGlyph > 0.5) {
            vec2 auv = vec2((sGlyph + clamp(localUv.x, 0.02, 0.98)) / 16.0, clamp(localUv.y, 0.02, 0.98));
            float ga = clamp(texture(uSilkAtlas, auv).a * 1.45, 0.0, 1.0) * 0.92 * lifeFade;
            outCol = mix(outCol, vec3(1.0), ga);
            outA = max(outA, ga);
        }
    }

    fragColor = vec4(outCol * outA * qt_Opacity, outA * qt_Opacity);
}
