// Anserin Sigil SDDM Background Shader (Qt6 RHI)
// Velvety domain-warped nebula, pinpoint Binary Star (Anserin), breathing Einstein ring,
// subtle spacetime keystroke ripple, error fracture & unlock singularity swirl.
// (Zero cursor glow glint — pointer parts the 3D stardust on the Canvas layer.)
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o sigil_bg.frag.qsb sigil_bg.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uRes;
    float uTime;
    vec2 uMouse;
    float uAnserin;
    float uEnergy;
    float uPulse;
    float uError;
    float uUnlock;
};

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = rot * p * 2.02 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = uRes.x / max(1.0, uRes.y);
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
    vec2 m = (uMouse - 0.5) * vec2(aspect, 1.0);

    vec2 center = m * 0.032;
    vec2 q = p - center;
    float r = length(q);

    // Gravitational vortex swirl on unlock
    if (uUnlock > 0.001) {
        float swirl = uUnlock * 4.6 * exp(-r * 2.2);
        float cs = cos(swirl);
        float sn = sin(swirl);
        q = mat2(cs, -sn, sn, cs) * q;
    }

    // Subtle gravitational dimple around pointer (no light glow)
    vec2 dm = p - m;
    float mr = length(dm);
    q -= dm * (0.024 * exp(-mr * 4.4));

    // Soft keystroke spacetime ripple
    if (uPulse > 0.001 && uPulse < 1.0) {
        float sr = 0.04 + uPulse * 0.68;
        float w = exp(-abs(r - sr) * 38.0) * (1.0 - uPulse);
        q -= normalize(q + vec2(1e-4)) * w * 0.018;
    }

    // Calm velvety domain-warped nebula
    vec2 nc = q * 2.1;
    vec2 w1 = vec2(
        fbm(nc + vec2(uTime * 0.04, -uTime * 0.028)),
        fbm(nc + vec2(-uTime * 0.032, uTime * 0.045) + vec2(4.1, 2.3))
    );
    float neb = fbm(nc + w1 * 1.38 + vec2(uTime * 0.022));

    vec3 palA = mix(vec3(0.45, 0.68, 0.96), vec3(0.76, 0.60, 0.96), uAnserin);
    vec3 palB = mix(vec3(0.58, 0.78, 0.92), vec3(0.54, 0.86, 0.82), uAnserin);
    vec3 errC = vec3(0.95, 0.34, 0.46);
    palA = mix(palA, errC, uError);
    palB = mix(palB, vec3(0.95, 0.54, 0.42), uError);

    vec3 col = vec3(0.019, 0.021, 0.036);
    float cloud = smoothstep(0.34, 0.86, neb) * exp(-r * 1.18);
    col += mix(palA, palB, w1.x) * cloud * (0.165 + uEnergy * 0.075);

    // Delicate breathing Einstein ring
    float breath = 0.003 * sin(uTime * 1.4);
    float halo = exp(-abs(r - (0.148 + breath - uUnlock * 0.06)) * 48.0);
    col += mix(palA, vec3(0.95), 0.3) * halo * (0.13 + uEnergy * 0.14);

    // Pinpoint Binary Star (Anserin ON) vs Single Star (OFF)
    float sep = 0.036 * uAnserin * (1.0 - uUnlock * 0.85);
    float ba = uTime * 0.92 + uUnlock * 6.0;
    vec2 s1 = vec2(cos(ba), sin(ba)) * sep;
    vec2 s2 = -s1;

    float d1 = length(q - s1);
    float d2 = length(q - s2);
    float c1 = 0.0046 / (d1 * d1 + 0.00045);
    float c2 = 0.0040 / (d2 * d2 + 0.00045);
    col += mix(palA, vec3(1.0), 0.6) * c1 * 0.08;
    col += mix(palB, vec3(1.0), 0.6) * c2 * 0.072 * (0.25 + 0.75 * uAnserin);

    if (uPulse > 0.001 && uPulse < 1.0) {
        float sr = 0.04 + uPulse * 0.68;
        float crest = exp(-abs(r - sr) * 44.0) * (1.0 - uPulse);
        col += palB * crest * 0.22;
    }

    if (uUnlock > 0.01) {
        float burst = exp(-r * r * (18.0 - uUnlock * 14.0)) * uUnlock;
        col += mix(palA, vec3(0.95), 0.5) * burst * 0.58;
    }

    col = col / (1.0 + col * 0.35);
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
