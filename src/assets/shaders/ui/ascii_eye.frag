#version 440
// Interactive 3D ASCII Eye wallpaper shader for Anserin (.Anserin special wallpaper).
// 1-to-1 GPU port of dev/previews/web/ascii-eye/index.html sampling an 17-glyph monochrome atlas.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_eye.frag.qsb ascii_eye.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSizeCell;    // x: width, y: height, z: cellW, w: cellH
    vec4 uGaze;        // x: yaw, y: pitch, z: blink (0..1), w: pupilAngle
    vec4 uParams;      // x: time, y: scale, z: glow, w: rampLen (17.0)

    // Color preset uniforms (rgb in 0..1)
    vec4 uScleraHi;
    vec4 uScleraMid;
    vec4 uScleraLo;
    vec4 uScleraRim;
    vec4 uIrisInner;
    vec4 uIrisMid;
    vec4 uIrisOuter;
    vec4 uLimbal;
    vec4 uSpecTint;
    vec4 uGlowRgb;
};

layout(binding = 1) uniform sampler2D uAtlas;

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


float cellHash(vec2 cell) {
    vec2 p = fract(cell * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Procedural multi-octave radial iris fibers (returns vec2(fibers, collarette))
vec2 sampleIrisPattern(float phi, float t, float time) {
    float p1 = phi + 0.045 * sin(t * 7.5 + time * 0.65);
    float f1 = sin(p1 * 17.0 + 0.4 * sin(phi * 5.0));
    float f2 = sin(p1 * 31.0 - t * 4.2 + 0.7 * cos(phi * 9.0));
    float f3 = sin(phi * 53.0 + t * 6.0);
    float f4 = cos(phi * 11.0 + 1.3 * sin(t * 5.0));

    float fibers = 0.5 + 0.24 * f1 + 0.16 * f2 + 0.10 * f3 + 0.08 * f4;
    float collarette = exp(-sq((t - 0.18) / 0.14));
    float shimmer = 0.04 * sin(time * 2.1 + phi * 6.0 - t * 8.0);
    return vec2(clamp(fibers + shimmer, 0.0, 1.0), collarette);
}

void main() {
    float W = max(1.0, uSizeCell.x);
    float H = max(1.0, uSizeCell.y);
    float cellW = max(4.0, uSizeCell.z);
    float cellH = max(6.0, uSizeCell.w);

    vec2 fragPx = qt_TexCoord0 * vec2(W, H);
    float cx = W * 0.5;
    float cy = H * 0.5;

    float minDim = min(W, H);
    float eyeRx = minDim * 0.39 * uParams.y;
    float eyeRyTopBase = eyeRx * 0.54;
    float eyeRyBotBase = eyeRx * 0.44;

    float yaw = uGaze.x;
    float pitch = uGaze.y;
    float blink = clamp(uGaze.z, 0.0, 1.0);
    float pupilAngle = uGaze.w;
    float time = uParams.x;
    float glowAmt = uParams.z;
    float rampLen = max(2.0, uParams.w);

    float openFrac = 1.0 - blink * 0.985;
    float gazeLidShiftY = pitch * eyeRx * 0.12;

    // 1. Soft radial ambient glow behind the ASCII eye on pure black
    vec3 outCol = vec3(0.0);
    if (glowAmt > 0.01) {
        float distC = length(fragPx - vec2(cx, cy));
        float gT = clamp((distC - eyeRx * 0.10) / max(1.0, eyeRx * 1.28), 0.0, 1.0);
        float a0 = 0.28 * glowAmt * (0.25 + 0.75 * openFrac);
        float falloff = gT < 0.50
            ? mix(1.0, 0.34, gT / 0.50)
            : mix(0.34, 0.0, (gT - 0.50) / 0.50);
        outCol += uGlowRgb.rgb * (a0 * falloff);
    }

    // 2. Snap to ASCII cell center
    vec2 cellIdx = floor(fragPx / vec2(cellW, cellH));
    vec2 localUv = fract(fragPx / vec2(cellW, cellH));
    vec2 cellCenter = (cellIdx + 0.5) * vec2(cellW, cellH);

    float dx = cellCenter.x - cx;
    float dy = cellCenter.y - cy;

    float u = dx / max(1.0, eyeRx);
    float absU = abs(u);
    if (absU > 1.04) {
        fragColor = vec4(outCol * qt_Opacity, qt_Opacity);
        return;
    }

    float upperOpen = max(0.0, (eyeRyTopBase - gazeLidShiftY * 0.75) * openFrac - blink * eyeRyBotBase * 0.12);
    float lowerOpen = max(0.0, (eyeRyBotBase + gazeLidShiftY * 0.45) * (1.0 - blink * 0.65));

    float cornerTaper = max(0.0, 1.0 - absU * absU);
    float cornerTilt = -u * eyeRx * 0.038;
    float archTop = spow(cornerTaper, 0.78) * upperOpen;
    float archBot = spow(cornerTaper, 0.88) * lowerOpen;

    float yTop = cornerTilt - archTop + gazeLidShiftY * 0.28 * cornerTaper;
    float yBot = cornerTilt + archBot + gazeLidShiftY * 0.18 * cornerTaper;

    float dTop = dy - yTop;
    float dBot = yBot - dy;
    float dLid = min(dTop, dBot);

    float outerMargin = cellH * 0.92;
    if (dLid < -outerMargin) {
        fragColor = vec4(outCol * qt_Opacity, qt_Opacity);
        return;
    }

    float lidAlpha = smoothstep(-outerMargin * 0.85, cellH * 0.55, dLid);
    if (lidAlpha < 0.03) {
        fragColor = vec4(outCol * qt_Opacity, qt_Opacity);
        return;
    }

    // 3. Project cell center onto 3D eyeball sphere
    float sphereR = eyeRx * 0.86;
    float sx = dx / max(1.0, sphereR);
    float sy = dy / max(1.0, sphereR);
    float clampedR2 = min(0.985, sx * sx + sy * sy);
    float sz = sqrt(1.0 - clampedR2);

    float nx = sx;
    float ny = sy;
    float nz = sz;

    // Screen +X right, +Y down: yaw uses -yaw, pitch uses +pitch
    float cosY = cos(-yaw), sinY = sin(-yaw);
    float cosP = cos(pitch), sinP = sin(pitch);

    float rx1 = nx * cosY + nz * sinY;
    float rz1 = -nx * sinY + nz * cosY;
    float ry2 = ny * cosP - rz1 * sinP;
    float rz2 = ny * sinP + rz1 * cosP;

    float theta = acos(clamp(rz2, -1.0, 1.0));
    float phi = atan(ry2, rx1);

    float topShadow = smoothstep(-cellH * 0.25, eyeRyTopBase * 0.30, dTop);
    float botShadow = smoothstep(-cellH * 0.30, eyeRyBotBase * 0.18, dBot);
    float cornerAO = smoothstep(1.03, 0.55, absU);

    vec3 lightDir = vec3(-0.26, -0.28, 0.92);
    float ndl = clamp(dot(vec3(nx, ny, nz), lightDir), 0.0, 1.0);
    float sphereShade = 0.56 + 0.44 * spow(ndl, 0.72);

    const float irisAngle = 0.56;
    vec3 col = vec3(0.0);
    float lum = 0.0;
    bool skipCell = false;

    if (dLid < 0.0) {
        float f = smoothstep(-outerMargin * 0.85, 0.0, dLid);
        col = uScleraRim.rgb;
        lum = f * 0.32 * (0.5 + 0.5 * cornerAO);
    } else if (theta < pupilAngle) {
        float pupilEdge = smoothstep(pupilAngle - 0.025, pupilAngle, theta);
        if (pupilEdge > 0.12) {
            col = uIrisInner.rgb * 0.48;
            lum = pupilEdge * 0.24 * (0.45 + 0.55 * topShadow);
        } else {
            skipCell = true;
        }
    } else if (theta < irisAngle) {
        float t = (theta - pupilAngle) / max(0.001, irisAngle - pupilAngle);
        vec2 pat = sampleIrisPattern(phi, t, time);
        float fibers = pat.x;
        float collarette = pat.y;

        vec3 baseCol;
        if (t < 0.30) {
            baseCol = mix(uIrisInner.rgb, uIrisMid.rgb, smoothstep(0.0, 0.30, t));
        } else if (t < 0.78) {
            baseCol = mix(uIrisMid.rgb, uIrisOuter.rgb, smoothstep(0.30, 0.78, t));
        } else {
            baseCol = mix(uIrisOuter.rgb, uLimbal.rgb, smoothstep(0.78, 1.0, t));
        }

        float fRich = 0.28 + 0.72 * fibers;
        float fiberBoost = 0.80 + 0.36 * fRich + 0.20 * collarette;
        float warmLight = smoothstep(0.42, 0.96, ndl) * (1.0 - t * 0.55) * 0.36;
        col = vec3(
            mix(baseCol.r, uScleraHi.r, warmLight),
            mix(baseCol.g, uScleraHi.g, warmLight),
            mix(baseCol.b, uScleraHi.b, warmLight * 0.55)
        ) * fiberBoost;

        float limbalDark = 1.0 - 0.36 * smoothstep(0.78, 1.0, t);
        lum = (0.66 + 0.30 * fRich + 0.16 * collarette) * limbalDark * (0.78 + 0.22 * sphereShade);

        float specDot = clamp(dot(vec3(nx, ny, nz), vec3(-0.34, -0.38, 0.86)), 0.0, 1.0);
        float spec = spow(specDot, 20.0);
        if (spec > 0.04) {
            col = mix(col, uSpecTint.rgb, spec * 0.88);
            lum = min(1.0, lum + spec * 0.35);
        }

        float lidShade = (0.42 + 0.58 * topShadow) * (0.58 + 0.42 * botShadow);
        lum = clamp(lum * lidShade * lidAlpha, 0.0, 1.0);
        col *= vec3(0.58 + 0.42 * lidShade, 0.62 + 0.38 * lidShade, 0.72 + 0.28 * lidShade);
    } else {
        float limbalFeather = smoothstep(irisAngle, irisAngle + 0.045, theta);
        float lidShade = (0.34 + 0.66 * topShadow) * (0.48 + 0.52 * botShadow) * (0.36 + 0.64 * cornerAO);
        float shade = sphereShade * lidShade;

        vec3 sCol;
        if (shade > 0.58) {
            sCol = mix(uScleraMid.rgb, uScleraHi.rgb, smoothstep(0.58, 0.88, shade));
        } else if (shade > 0.26) {
            sCol = mix(uScleraLo.rgb, uScleraMid.rgb, smoothstep(0.26, 0.58, shade));
        } else {
            sCol = mix(uScleraRim.rgb, uScleraLo.rgb, smoothstep(0.0, 0.26, shade));
        }

        col = mix(uLimbal.rgb, sCol, limbalFeather);
        lum = clamp((0.36 + 0.68 * shade) * (0.52 + 0.48 * limbalFeather) * lidAlpha, 0.0, 1.0);
    }

    if (!skipCell && lum >= 0.05) {
        float h = cellHash(cellIdx);
        float jitter = (h - 0.5) * 0.08;
        float glyphIdx = clamp(floor((lum + jitter) * (rampLen - 1.0)), 1.0, rampLen - 1.0);

        // Directional '\' (slot 4) and '/' (slot 5) along the dim eyelid contour
        if (dLid < cellH * 0.95 && glyphIdx <= 6.0 && h > 0.45 && absU > 0.24) {
            float isTop = dTop < dBot ? 1.0 : -1.0;
            float uSign = u >= 0.0 ? 1.0 : -1.0;
            glyphIdx = (isTop * uSign > 0.0) ? 4.0 : 5.0;
        }

        // Sample crisp glyph alpha from 1-row atlas (rampLen slots wide)
        vec2 atlasUv = vec2((glyphIdx + clamp(localUv.x, 0.04, 0.96)) / rampLen, clamp(localUv.y, 0.04, 0.96));
        float glyphMask = texture(uAtlas, atlasUv).a;
        vec3 glyphCol = clamp(col, 0.0, 1.0);
        outCol = mix(outCol, glyphCol, glyphMask);
    }

    fragColor = vec4(outCol * qt_Opacity, qt_Opacity);
}
