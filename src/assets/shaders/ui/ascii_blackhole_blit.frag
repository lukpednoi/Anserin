#version 440
// Pass 2 (Fullscreen Ultra-Fast ASCII Glyph Blit) for ASCII-BlackHole.Anserin.
// Reads the tiny cols x rows cell-field texture (L1-cached!) + 32-glyph PNG atlas.
// Zero noise, zero exp(), zero trig -> ultra-low Intel iGPU utilization at locked 60 FPS!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_blackhole_blit.frag.qsb ascii_blackhole_blit.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSizeCell;   // x: screenW, y: screenH, z: cellW, w: cellH
    vec4 uGridGlow;   // x: cols, y: rows, z: glow, w: rampLen (32.0)
};

layout(binding = 1) uniform sampler2D uCellTex;
layout(binding = 2) uniform sampler2D uAtlas;

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


float hash21(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

void main() {
    vec2 res = max(vec2(1.0), uSizeCell.xy);
    vec2 cellSize = vec2(max(4.0, uSizeCell.z), max(6.0, uSizeCell.w));
    vec2 dims = max(vec2(1.0), uGridGlow.xy);

    vec2 px = qt_TexCoord0 * res;
    vec2 cellIdx   = floor(px / cellSize);
    vec2 cellLocal = fract(px / cellSize);

    vec2 cellUV = (cellIdx + 0.5) / dims;
    vec3 mappedCol = texture(uCellTex, cellUV).rgb;
    float luma = dot(mappedCol, vec3(0.299, 0.587, 0.114));

    // Fast exit for ~70% pure black deep-space cells (zero atlas fetch!)
    if (luma < 0.020) {
        fragColor = vec4(0.0, 0.0, 0.0, qt_Opacity);
        return;
    }

    float rampLen = max(2.0, uGridGlow.w);
    float jitter = (hash21(cellIdx) - 0.5) * 0.016;
    float tone = clamp(spow(clamp(luma + jitter, 0.0, 1.25), 0.80), 0.0, 1.0);
    float glyphIdx = floor(tone * (rampLen - 0.001));

    vec2 atlasUV = vec2((glyphIdx + clamp(cellLocal.x, 0.02, 0.98)) / rampLen, clamp(cellLocal.y, 0.02, 0.98));
    float glyphAlpha = smoothstep(0.10, 0.66, texture(uAtlas, atlasUV).a);

    vec3 normCol = mappedCol / max(luma, 0.001);
    float brightScale = clamp(0.24 + luma * 1.18, 0.0, 1.35);
    vec3 charCol = normCol * brightScale;

    vec3 backGlow = mappedCol * (0.19 * uGridGlow.z) * smoothstep(0.20, 0.92, luma);
    vec3 finalCol = clamp(backGlow + charCol * glyphAlpha, 0.0, 1.0);

    fragColor = vec4(finalCol * qt_Opacity, qt_Opacity);
}
