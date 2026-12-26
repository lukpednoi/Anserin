#version 440
// z=0 Fullscreen O(1) Background Shader for ASCII-Spider.Anserin:
// Deep navy radial backdrop + 5 scrolling code columns + 4 scrolling bitten-out code voids +
// uFootBBox-gated footstep depression + O(1) static cached pure-white full-screen ASCII web composite!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_spider_bg.frag.qsb ascii_spider_bg.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSize;       // x: W, y: H, z: sc, w: time
    vec4 uParams;     // x: glow, y: codeBright, z: codeBg (0/1), w: codeScroll (0/1)
    vec4 uWebParams;  // x: cellW, y: cellH, z: webOpacity, w: footOn (0/1)
    vec4 uWebGrid;    // x: cols, y: rows, z: 0, w: 0
    vec4 uFootBBox;   // x: minX, y: minY, z: maxX, w: maxY (skips ~94% of screen!)
    vec4 uBoldRgb;    // rgb: deep bold spider color for lit code

    // Up to 4 scrolling bitten-out code voids: xy = screen center, z = rx, w = ry
    vec4 uHole0;
    vec4 uHole1;
    vec4 uHole2;
    vec4 uHole3;
    // Hole strength & seed: x = strength (0..1), y = seed
    vec4 uHoleMeta0;
    vec4 uHoleMeta1;
    vec4 uHoleMeta2;
    vec4 uHoleMeta3;

    // 8 hero spider feet for code depression: xy = screen px, z = press (0..1), w = impact (0..1)
    vec4 uFoot0;
    vec4 uFoot1;
    vec4 uFoot2;
    vec4 uFoot3;
    vec4 uFoot4;
    vec4 uFoot5;
    vec4 uFoot6;
    vec4 uFoot7;
};

layout(binding = 1) uniform sampler2D uCodeTex;
layout(binding = 2) uniform sampler2D uWebCellTex;
layout(binding = 3) uniform sampler2D uSilkAtlas;

float sampleCodeMask(vec2 px, float W, float time, float scrollOn) {
    float u = px.x / W;
    float colIdx = floor(clamp(u, 0.0, 0.9999) * 5.0);
    float spd = (6.5 + mod(colIdx, 3.0) * 1.8) * (mod(colIdx, 2.0) < 0.5 ? 1.0 : -0.85);
    float initOff = mod(colIdx * 137.0, 1088.0);
    float yTile = mod(px.y + initOff + spd * time * scrollOn, 1088.0);
    return texture(uCodeTex, vec2(clamp(u, 0.0, 1.0), yTile / 1088.0)).a;
}

float evalHole(vec2 fragPx, vec4 h, vec4 meta) {
    float str = meta.x;
    if (str < 0.02 || h.z < 1.0 || h.w < 1.0) return 0.0;
    vec2 dp = fragPx - h.xy;
    if (abs(dp.x) > h.z * 1.25 || abs(dp.y) > h.w * 1.25) return 0.0;
    float a = atan(dp.y, dp.x);
    float seed = meta.y;
    float jag = 0.86 + 0.24 * sin(a * 3.0 + seed) * cos(a * 2.0 - seed * 0.7);
    vec2 q = dp / max(vec2(1.0), h.zw * jag);
    float d2 = dot(q, q);
    if (d2 >= 1.08) return 0.0;
    return smoothstep(1.08, 0.76, d2) * str;
}

void evalFoot(vec4 ft, vec2 fragPx, float pitR, float glowR, float sc, float glowAmt,
              inout vec2 samplePx, inout float footPit, inout float footLit, inout float footGlow) {
    float w = ft.z;
    if (w < 0.06) return;
    vec2 dVec = fragPx - ft.xy;
    float d2 = dot(dVec, dVec);
    if (d2 >= glowR * glowR) return;
    float d = sqrt(d2);
    float imp = ft.w;

    float gT = 1.0 - d / glowR;
    footGlow = max(footGlow, gT * gT * (0.30 + imp * 0.14) * w * glowAmt);

    float outerPit = pitR * 1.35;
    if (d < outerPit) {
        float pT = 1.0 - d / outerPit;
        float smoothP = pT * pT * (3.0 - 2.0 * pT);
        footPit = max(footPit, smoothP * w * 0.60);
        if (d < pitR) {
            float cT = 1.0 - d / pitR;
            float cS = cT * cT * (3.0 - 2.0 * cT);
            float dipY = (3.8 + imp * 2.4) * w * sc;
            samplePx.y -= dipY * cS;
            samplePx.x += dVec.x * (0.07 * w * cS);
            samplePx.y += dVec.y * (0.14 * w * cS);
            footLit = max(footLit, cS * w * (0.82 + imp * 0.22));
        }
    }
}

void main() {
    float W = max(1.0, uSize.x);
    float H = max(1.0, uSize.y);
    float sc = max(0.3, uSize.z);
    float time = uSize.w;
    float glowAmt = max(0.0, uParams.x);
    float codeBright = max(0.0, uParams.y);
    float codeBgOn = uParams.z;
    float codeScrollOn = uParams.w;
    float footOn = uWebParams.w;
    vec3 boldRgb = uBoldRgb.rgb;

    vec2 fragPx = qt_TexCoord0 * vec2(W, H);

    // 1. Deep navy radial backdrop
    float radBg = length(fragPx - vec2(W * 0.5, H * 0.5)) / max(1.0, max(W, H) * 0.74);
    vec3 bgCol = mix(vec3(5.0, 11.0, 24.0) / 255.0, vec3(1.0, 3.0, 8.0) / 255.0, clamp(radBg, 0.0, 1.0));
    vec3 col = bgCol;

    // 2. Slow scrolling monospace code + scrolling bitten-out voids + uFootBBox-gated footstep depression
    if (codeBgOn > 0.5) {
        float holeMask = 0.0;
        holeMask = max(holeMask, evalHole(fragPx, uHole0, uHoleMeta0));
        holeMask = max(holeMask, evalHole(fragPx, uHole1, uHoleMeta1));
        holeMask = max(holeMask, evalHole(fragPx, uHole2, uHoleMeta2));
        holeMask = max(holeMask, evalHole(fragPx, uHole3, uHoleMeta3));

        vec2 samplePx = fragPx;
        float footPit = 0.0;
        float footLit = 0.0;
        float footGlow = 0.0;

        if (footOn > 0.5 &&
            fragPx.x >= uFootBBox.x && fragPx.x <= uFootBBox.z &&
            fragPx.y >= uFootBBox.y && fragPx.y <= uFootBBox.w) {
            float pitR = 24.0 * sc;
            float glowR = pitR * 1.85;
            evalFoot(uFoot0, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot1, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot2, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot3, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot4, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot5, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot6, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
            evalFoot(uFoot7, fragPx, pitR, glowR, sc, glowAmt, samplePx, footPit, footLit, footGlow);
        }

        if (footPit > 0.001) {
            col = mix(col, vec3(1.0, 4.0, 11.0) / 255.0, footPit);
        }

        float codeMask = sampleCodeMask(samplePx, W, time, codeScrollOn) * (1.0 - clamp(holeMask * 0.98, 0.0, 1.0));
        vec3 baseCodeCol = vec3(82.0, 144.0, 242.0) / 255.0;
        vec3 litCodeCol = mix(vec3(132.0, 194.0, 255.0) / 255.0, boldRgb, 0.58);
        float baseAlpha = clamp(0.36 * codeBright, 0.02, 0.88);
        float litAlpha = clamp(0.92 * codeBright, 0.10, 1.0);
        float fl = clamp(footLit, 0.0, 1.0);
        vec3 textCol = mix(baseCodeCol, litCodeCol, fl);
        float textAlpha = mix(baseAlpha, litAlpha, fl) * codeMask;
        col = mix(col, textCol, clamp(textAlpha, 0.0, 1.0));

        if (footGlow > 0.002) {
            col += boldRgb * footGlow;
        }
    }

    // 3. O(1) Static Cached Pure-White Full-Screen ASCII Spiderweb Composite (ZERO glow/bloom!)
    float webOp = clamp(uWebParams.z, 0.0, 1.0);
    if (webOp > 0.01) {
        vec2 cellSz = max(vec2(3.0, 5.0), uWebParams.xy);
        vec2 grid = max(vec2(1.0), uWebGrid.xy);
        vec2 cellPos = fragPx / cellSz;
        vec2 cellIdx = floor(cellPos);
        vec2 localUv = fract(cellPos);

        vec4 wc = texture(uWebCellTex, (cellIdx + 0.5) / grid);
        float gIdx = floor(wc.r * 16.0);
        if (gIdx >= 0.5 && wc.g > 0.01) {
            vec2 atlasUv = vec2((gIdx + clamp(localUv.x, 0.02, 0.98)) / 16.0, clamp(localUv.y, 0.02, 0.98));
            float ga = clamp(texture(uSilkAtlas, atlasUv).a * 1.42, 0.0, 1.0);
            float webA = ga * webOp * wc.g;
            col = mix(col, vec3(1.0), clamp(webA, 0.0, 1.0));
        }
    }

    fragColor = vec4(col * qt_Opacity, qt_Opacity);
}
