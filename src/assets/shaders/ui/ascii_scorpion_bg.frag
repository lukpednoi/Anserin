#version 440
// Pure-GPU background shader for ASCII-Scorpion.Anserin:
// Deep navy radial backdrop + 5 independently slow-scrolling monospace code columns +
// sub-pixel concave footstep depression & soft neon under-glow (zero uDataTex fetches, uFootBBox early-out!).
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_scorpion_bg.frag.qsb ascii_scorpion_bg.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSize;       // x: W, y: H, z: sc, w: time
    vec4 uParams;     // x: glow, y: codeBright, z: codeBg (0/1), w: codeScroll (0/1)
    vec4 uScorpPos;   // x: scorpX, y: scorpY, z: footOn (0/1), w: 0
    vec4 uFootBBox;   // x: minX, y: minY, z: maxX, w: maxY (skips ~97% of screen!)
    vec4 uNeonRgb;    // rgb: primary neon
    vec4 uDarkRgb;    // rgb: deep neon

    // 8 planted feet directly in uniform registers: xy = screenPx, z = press (0..1), w = impact (0..1)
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

float sampleCodeMask(vec2 px, float W, float time, float scrollOn) {
    float u = px.x / W;
    float colIdx = floor(clamp(u, 0.0, 0.9999) * 5.0);
    float spd = (6.5 + mod(colIdx, 3.0) * 1.8) * (mod(colIdx, 2.0) < 0.5 ? 1.0 : -0.85);
    float initOff = mod(colIdx * 137.0, 1088.0);
    float yTile = mod(px.y + initOff + spd * time * scrollOn, 1088.0);
    return texture(uCodeTex, vec2(clamp(u, 0.0, 1.0), yTile / 1088.0)).a;
}

void evalFoot(vec4 ft, vec2 fragPx, float pitR, float glowR, float sc, float glowAmt,
              inout vec2 samplePx, inout float footPit, inout float footLit, inout float footGlow) {
    float w = ft.z;
    if (w < 0.05) return;
    vec2 dVec = fragPx - ft.xy;
    float d2 = dot(dVec, dVec);
    if (d2 >= glowR * glowR) return;
    float d = sqrt(d2);
    float imp = ft.w;

    float gT = 1.0 - d / glowR;
    footGlow = max(footGlow, gT * gT * (0.42 + imp * 0.14) * w * glowAmt);

    float outerPit = pitR * 1.35;
    if (d < outerPit) {
        float pT = 1.0 - d / outerPit;
        float smoothP = pT * pT * (3.0 - 2.0 * pT);
        footPit = max(footPit, smoothP * w * 0.65);

        if (d < pitR) {
            float cT = 1.0 - d / pitR;
            float cS = cT * cT * (3.0 - 2.0 * cT);
            float dipY = (4.4 + imp * 2.8) * w * sc;
            samplePx.y -= dipY * cS;
            samplePx.x += dVec.x * (0.08 * w * cS);
            samplePx.y += dVec.y * (0.16 * w * cS);
            footLit = max(footLit, cS * w * (0.85 + imp * 0.25));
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
    float footOn = uScorpPos.z;
    vec3 neonRgb = uNeonRgb.rgb;
    vec3 darkRgb = uDarkRgb.rgb;

    vec2 fragPx = qt_TexCoord0 * vec2(W, H);

    // 1. Deep navy radial backdrop
    float radBg = length(fragPx - vec2(W * 0.5, H * 0.5)) / max(1.0, max(W, H) * 0.72);
    vec3 col = mix(vec3(5.0, 11.0, 24.0) / 255.0, vec3(1.0, 3.0, 8.0) / 255.0, clamp(radBg, 0.0, 1.0));

    // 2. Slow continuous scrolling code + uFootBBox-gated sub-pixel footstep depression
    if (codeBgOn > 0.5) {
        vec2 samplePx = fragPx;
        float footPit = 0.0;
        float footLit = 0.0;
        float footGlow = 0.0;

        if (footOn > 0.5 &&
            fragPx.x >= uFootBBox.x && fragPx.x <= uFootBBox.z &&
            fragPx.y >= uFootBBox.y && fragPx.y <= uFootBBox.w) {
            float pitR = 28.0 * sc;
            float glowR = pitR * 1.9;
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

        float codeMask = sampleCodeMask(samplePx, W, time, codeScrollOn);
        vec3 baseCodeCol = vec3(82.0, 144.0, 242.0) / 255.0;
        vec3 litCodeCol = mix(vec3(132.0, 194.0, 255.0) / 255.0, mix(neonRgb, vec3(1.0), 0.25), 0.62);
        float baseAlpha = clamp(0.32 * codeBright, 0.02, 0.85);
        float litAlpha = clamp(0.92 * codeBright, 0.10, 1.0);
        float fl = clamp(footLit, 0.0, 1.0);
        vec3 textCol = mix(baseCodeCol, litCodeCol, fl);
        float textAlpha = mix(baseAlpha, litAlpha, fl) * codeMask;
        col = mix(col, textCol, clamp(textAlpha, 0.0, 1.0));

        if (footGlow > 0.002) {
            col += mix(neonRgb, vec3(1.0), 0.35) * footGlow;
        }
    }

    // 3. Soft ambient neon bloom under the scorpion body
    if (glowAmt > 0.02) {
        float bodyGlowR = 230.0 * sc * (footOn > 0.5 ? 1.12 : 1.0);
        vec2 dB = fragPx - uScorpPos.xy;
        float dB2 = dot(dB, dB);
        if (dB2 < bodyGlowR * bodyGlowR) {
            float t = sqrt(dB2) / bodyGlowR;
            float fall = t < 0.5 ? mix(0.28, 0.11, t * 2.0) : mix(0.11, 0.0, (t - 0.5) * 2.0);
            col += mix(darkRgb, neonRgb, 1.0 - t) * (fall * glowAmt);
        }
    }

    fragColor = vec4(col * qt_Opacity, qt_Opacity);
}
