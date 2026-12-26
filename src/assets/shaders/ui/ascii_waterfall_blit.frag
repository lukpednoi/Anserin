#version 440
// Pass 2 (Fullscreen O(1) Ultra-Fast ASCII Glyph Blit) for ASCII-Waterfall.Anserin.
// Reads the tiny cols x rows cell-field texture (L1-cached!) + static 32-glyph PNG atlas (1024x64).
// Zero noise, zero trig, zero loops -> locked 60 FPS on iGPU!
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_waterfall_blit.frag.qsb ascii_waterfall_blit.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uGridParams; // x: cols, y: rows, z: rampLen (32.0), w: contrast
};

layout(binding = 1) uniform sampler2D uCellTex;
layout(binding = 2) uniform sampler2D uAtlas;

void main() {
    vec2 grid = max(vec2(1.0), uGridParams.xy);
    float rampLen = max(2.0, uGridParams.z);
    float contrast = uGridParams.w;

    vec2 gridPos = qt_TexCoord0 * grid;
    vec2 cellId = floor(gridPos);
    vec2 cellUv = fract(gridPos);

    vec2 sampleUv = (cellId + 0.5) / grid;
    vec4 cell = texture(uCellTex, sampleUv);

    float glyphIdx = clamp(floor(cell.a * rampLen), 0.0, rampLen - 1.0);
    // Both qt_TexCoord0 and PNG atlas are top-down (y = 0 at top)
    vec2 atlasUv = vec2((glyphIdx + clamp(cellUv.x, 0.02, 0.98)) / rampLen, clamp(cellUv.y, 0.02, 0.98));
    float rawMask = texture(uAtlas, atlasUv).a;
    float mask = smoothstep(0.16, 0.72, rawMask);

    float bgMul  = clamp(0.84 - 0.34 * contrast, 0.16, 0.84);
    float inkMul = 1.08 + 0.18 * contrast;
    vec3 bgTint  = cell.rgb * bgMul;
    vec3 inkCol  = min(cell.rgb * inkMul + vec3(0.028 * contrast), vec3(1.0));
    vec3 finalCol = clamp(mix(bgTint, inkCol, mask), 0.0, 1.0);

    fragColor = vec4(finalCol * qt_Opacity, qt_Opacity);
}
