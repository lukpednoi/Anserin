#version 440
// Pass 1 (Cell-Resolution Field Shader) for ASCII-BlackHole.Anserin.
// Runs ONCE per ASCII cell (~320x100 = 32k fragments instead of 2.07M screen pixels -> ~65x less GPU work!).
// Outputs filmic tone-mapped RGB color per cell into an RGBA8 texture (alpha = 1.0, no premultiply loss).
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_blackhole_field.frag.qsb ascii_blackhole_field.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uSizeCell;     // x: screenW, y: screenH, z: cellW, w: cellH
    vec4 uGridDims;     // x: cols, y: rows, z: unused, w: unused
    vec4 uTimeParams;   // x: time, y: spinPhase, z: scale, w: glow
    vec4 uMouseData;    // x: mouseX, y: mouseY, z: mouseStrength, w: enableDent (0/1)
    vec4 uBhData;       // x: bhShiftX, y: bhShiftY, z: cosTilt, w: sinTilt
    vec4 uSpaceFlags;   // x: dentDepth, y: gridVis, z: enableLens (0/1), w: enableStars (0/1)
    vec4 uChargeData;   // x: chargeX, y: chargeY, z: chargeActive (0..1), w: chargeNorm (0..1)
    vec4 uBurst0;       // x: bx, y: by, z: progress (0..1), w: power (0..1)
    vec4 uBurst1;       // x: bx, y: by, z: progress (0..1), w: power (0..1)

    vec4 uCoreHi;
    vec4 uDiskMid;
    vec4 uDiskOut;
    vec4 uGridCol;
    vec4 uStarCol;
    vec4 uGlowCol;
};

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


const float PI  = 3.14159265359;
const float TAU = 6.28318530718;

float hash21(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
    float n = hash21(p);
    return vec2(n, hash21(p + n + 17.31));
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
    float v = 0.0;
    float amp = 0.54;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 3; i++) {
        v += amp * vnoise(p);
        p = rot * p * 2.04 + vec2(11.3, 7.1);
        amp *= 0.5;
    }
    return v;
}

float burstShockWave(vec2 p, vec4 b) {
    float pw = b.w;
    float t  = b.z;
    if (pw <= 0.001 || t <= 0.0 || t >= 1.0) return 0.0;
    float maxR  = mix(0.46, 2.25, pw);
    float rWave = maxR * (1.0 - spow(1.0 - t, 2.5));
    float r = length(p - b.xy);
    float width = mix(0.055, 0.14, pw) * (0.7 + 0.6 * t);
    float dr = abs(r - rWave);
    if (dr > width * 3.2) return 0.0;
    float fade = 1.0 - smoothstep(0.18, 1.0, t);
    return exp(-(dr * dr) / (width * width)) * fade * pw;
}

float wellDepthCenter(vec2 p, float bhR) {
    vec2 dc = p - uBhData.xy;
    float r2 = dot(dc, dc);
    float rad2 = (bhR * 2.45) * (bhR * 2.45) * 1.50;
    if (r2 > rad2 * 6.5) return 0.0;
    return 0.38 * uTimeParams.z * exp(-r2 / rad2);
}

float wellDepthMouse(vec2 p) {
    float depth = 0.0;
    if (uMouseData.w > 0.5 && uMouseData.z > 0.001) {
        vec2 d = p - uMouseData.xy;
        float r2 = dot(d, d);
        if (r2 < 0.62) {
            depth += uMouseData.z * uSpaceFlags.x * 0.44 * exp(-r2 / (0.285 * 0.285));
        }
    }
    if (uChargeData.z > 0.001) {
        vec2 dc = p - uChargeData.xy;
        float r2 = dot(dc, dc);
        float cRad = mix(0.24, 0.46, uChargeData.w);
        float cRad2 = cRad * cRad;
        if (r2 < cRad2 * 6.5) {
            depth += uChargeData.z * (0.18 + 0.52 * uChargeData.w) * exp(-r2 / cRad2);
        }
    }
    return depth;
}

float totalDepth(vec2 p, float bhR) {
    float z = wellDepthCenter(p, bhR) + wellDepthMouse(p);
    if (uBurst0.w > 0.001) z -= 0.22 * burstShockWave(p, uBurst0);
    if (uBurst1.w > 0.001) z -= 0.22 * burstShockWave(p, uBurst1);
    return z;
}

float starLayer(vec2 uv, float density, float seed, float twinkleSpeed, float fillProb) {
    vec2 g  = uv * density;
    vec2 id = floor(g);
    vec2 f  = fract(g) - 0.5;
    vec2 rnd = hash22(id + seed);
    if (rnd.x < 1.0 - fillProb) return 0.0;
    vec2 off = (rnd - 0.5) * 0.64;
    float d = length(f - off);
    float size = mix(0.11, 0.24, hash21(id * 1.9 + seed * 0.7));
    if (d >= size) return 0.0;
    float core = smoothstep(size, 0.015, d);
    float tw = 0.66 + 0.34 * sin(uTimeParams.x * twinkleSpeed + rnd.y * TAU * 6.0);
    float bright = mix(0.30, 1.0, spow(rnd.y, 1.75));
    return core * tw * bright;
}

vec3 evalSpace(vec2 pLensed, float chargeDrain) {
    if (uSpaceFlags.w < 0.5) return vec3(0.0);

    vec2 drift = vec2(uTimeParams.x * 0.004, -uTimeParams.x * 0.002);
    vec2 pStar = pLensed;

    if (uChargeData.z > 0.001) {
        vec2 dc = pStar - uChargeData.xy;
        float rc = length(dc);
        if (rc > 0.01 && rc < 2.2) {
            float pull = uChargeData.z * (0.04 + 0.22 * uChargeData.w) * exp(-rc * (1.5 - 0.8 * uChargeData.w));
            pStar += (dc / rc) * pull;
        }
    }

    float sHero = starLayer(pStar + drift * 1.1,        4.8, 11.3, 1.6, 0.19) * 1.12;
    float sMid  = starLayer(pStar * 1.30 - drift * 0.6, 8.6, 43.7, 2.2, 0.23) * 0.82;
    float sDeep = starLayer(pStar * 1.95 + drift * 0.3, 14.5, 89.2, 3.0, 0.25) * 0.48;
    float stars = clamp(sHero + sMid + sDeep, 0.0, 1.25);

    vec2 nebP = mat2(0.84, 0.54, -0.54, 0.84) * pStar;
    float band = exp(-nebP.y * nebP.y * 1.85);
    float dust = 0.0;
    if (band > 0.04) {
        float dust1 = fbm3(nebP * 2.2 + vec2(uTimeParams.x * 0.009, 0.0));
        dust = band * smoothstep(0.38, 0.84, dust1) * 0.22;
    }

    float tintHash = hash21(floor(pStar * 6.5));
    vec3 starTint = mix(uStarCol.rgb, uCoreHi.rgb, tintHash * 0.45);

    float dimFactor = 1.0 - 0.58 * chargeDrain;
    return (starTint * stars * 0.94 + uGlowCol.rgb * dust * 0.58) * dimFactor;
}

vec3 evalSpacetimeGrid(vec2 p, float bhR) {
    float gridVis = uSpaceFlags.y;
    if (gridVis <= 0.005) return vec3(0.0);

    float sagScale = 0.64;
    float z1 = totalDepth(p, bhR);
    bool hasAnyBurst = (uBurst0.w > 0.001) || (uBurst1.w > 0.001);

    if (abs(z1) < 0.003 && !hasAnyBurst) {
        vec2 gFrac = abs(fract(p / 0.120 - 0.5) - 0.5);
        float lx = smoothstep(0.105, 0.010, gFrac.x);
        float ly = smoothstep(0.105, 0.010, gFrac.y);
        float lineMask = max(lx, ly);
        if (lineMask <= 0.001) return vec3(0.0);
        return uGridCol.rgb * ((lineMask * 0.56 + (lx * ly) * 0.18) * 0.045 * gridVis);
    }

    vec2 pEst = vec2(p.x, p.y - z1 * sagScale);
    float z2 = totalDepth(pEst, bhR);
    pEst = vec2(p.x, p.y - z2 * sagScale);

    float eps = 0.015;
    float zC = totalDepth(pEst, bhR);
    float zX = totalDepth(pEst + vec2(eps, 0.0), bhR);
    float zY = totalDepth(pEst + vec2(0.0, eps), bhR);
    vec2 grad = vec2(zX - zC, zY - zC) / eps;
    float slope = length(grad);

    vec2 pGrid = pEst;
    vec2 dcBH = pEst - uBhData.xy;
    float rC2 = dot(dcBH, dcBH);
    float radC2 = (bhR * 2.40) * (bhR * 2.40);
    if (rC2 < radC2 * 6.5) {
        pGrid += dcBH * (0.42 * exp(-rC2 / radC2));
    }

    if (uMouseData.w > 0.5 && uMouseData.z > 0.001) {
        vec2 dm = pEst - uMouseData.xy;
        float rM2 = dot(dm, dm);
        if (rM2 < 0.62) {
            pGrid += dm * (0.86 * uMouseData.z * uSpaceFlags.x * exp(-rM2 / (0.285 * 0.285)));
        }
    }
    if (uChargeData.z > 0.001) {
        vec2 dch = pEst - uChargeData.xy;
        float rCh2 = dot(dch, dch);
        float cRad = mix(0.24, 0.48, uChargeData.w);
        float cRad2 = cRad * cRad;
        if (rCh2 < cRad2 * 6.5) {
            pGrid += dch * (uChargeData.z * (0.32 + 0.65 * uChargeData.w) * exp(-rCh2 / cRad2));
        }
    }

    float sw0 = uBurst0.w > 0.001 ? burstShockWave(pEst, uBurst0) : 0.0;
    float sw1 = uBurst1.w > 0.001 ? burstShockWave(pEst, uBurst1) : 0.0;
    if (sw0 > 0.001) {
        vec2 db0 = pEst - uBurst0.xy;
        pGrid -= (db0 / (length(db0) + 0.04)) * sw0 * 0.14;
    }
    if (sw1 > 0.001) {
        vec2 db1 = pEst - uBurst1.xy;
        pGrid -= (db1 / (length(db1) + 0.04)) * sw1 * 0.14;
    }

    vec2 gFrac = abs(fract(pGrid / 0.120 - 0.5) - 0.5);
    float lineW = 0.105 + clamp(slope * 0.015, 0.0, 0.034);
    float lx = smoothstep(lineW, 0.010, gFrac.x);
    float ly = smoothstep(lineW, 0.010, gFrac.y);
    float lineMask = max(lx, ly);
    float crossNode = lx * ly;

    float zM = wellDepthMouse(pEst);
    float mouseWake = smoothstep(0.015, 0.15, zM);
    float shockWake = clamp((sw0 + sw1) * 1.45, 0.0, 1.0);
    float contour = 0.0;
    float pitDark = 1.0;
    float mouseLip = 0.0;

    if (uMouseData.w > 0.5 && uMouseData.z > 0.001 && zM > 0.005) {
        float rM = length(pEst - uMouseData.xy);
        float ringF = abs(fract(zM * 11.5 + uTimeParams.x * 0.28) - 0.5);
        float wallBand = smoothstep(0.042, 0.115, rM) * exp(-rM * rM / 0.10);
        contour = smoothstep(0.090, 0.01, ringF) * wallBand * uMouseData.z * 0.36;
        float darkAmt = 0.82 * (1.0 - uChargeData.z * 0.85);
        pitDark = 1.0 - darkAmt * exp(-rM * rM / 0.011) * uMouseData.z * clamp(uSpaceFlags.x, 0.35, 1.45);
        mouseLip = exp(-sq((rM - 0.175) / 0.072)) * uMouseData.z * clamp(uSpaceFlags.x, 0.35, 1.55) * 0.18;
    }

    vec3 N = normalize(vec3(-grad.x * 0.95, -grad.y * 0.95, 1.0));
    float rimLight = clamp(dot(N, normalize(vec3(-0.35, -0.60, 0.72))), 0.0, 1.0);
    float slopePop = clamp(slope * 0.46, 0.0, 0.88);

    float centerWake = smoothstep(0.035, 0.24, wellDepthCenter(pEst, bhR));
    float wake = clamp(0.045 + centerWake * 0.30 + mouseWake * 1.02 + shockWake * 0.95, 0.0, 1.15);

    float intensity = (lineMask * (0.42 + 0.48 * slopePop + 0.20 * rimLight) + crossNode * 0.18 + contour) * wake;
    intensity = (intensity + mouseLip) * gridVis * pitDark;

    return uGridCol.rgb * intensity;
}

float evalDiskPlasma(float rNorm, float theta, float stirBoost) {
    float spin = uTimeParams.y;
    float omega = 1.15 + 1.45 / (rNorm + 0.22);
    float logR = log(max(rNorm, 0.65));
    float swirl1 = theta - spin * omega + logR * (4.6 + 1.1 * stirBoost);
    float swirl2 = theta - spin * (omega * 1.45) + logR * 7.8;

    float n1 = vnoise(vec2(cos(swirl1) * 1.8 + rNorm * 1.35, sin(swirl1) * 1.8 + rNorm * 1.35));
    float n2 = vnoise(vec2(swirl1 * 3.2, rNorm * 5.2));
    float n3 = vnoise(vec2(swirl2 * 5.5 + 2.7, rNorm * 9.5));

    float tracks1 = 0.56 + 0.44 * sin(rNorm * 11.5 - spin * 2.1 + n1 * 3.0);
    float tracks2 = 0.72 + 0.28 * sin(rNorm * 23.0 + n2 * 2.4);
    float wisps   = smoothstep(0.14, 0.88, n1 * 0.52 + n2 * 0.30 + n3 * 0.18);

    return clamp((0.36 + 0.84 * wisps) * tracks1 * tracks2, 0.0, 1.55);
}

vec3 evalLightCharge(vec2 p) {
    float cAct = uChargeData.z;
    if (cAct <= 0.001) return vec3(0.0);

    float c = uChargeData.w;
    float cCurve = spow(clamp(c, 0.0, 1.0), 0.78);
    float gatherReach = mix(0.28, 1.95, spow(c, 0.85));

    vec2 d = p - uChargeData.xy;
    float r = length(d);
    if (r > gatherReach + 0.12) return vec3(0.0);

    float a = atan(d.y, d.x);
    float time = uTimeParams.x;
    float atMax = smoothstep(0.95, 1.0, c);
    float maxPulse = 1.0 + atMax * 0.16 * sin(time * 22.0);

    float coreR = mix(0.024, 0.155, cCurve) * maxPulse;
    float coreSolid = exp(-spow(r / coreR, 2.2));
    float coreHalo  = exp(-r / mix(0.075, 0.38, cCurve)) * (0.28 + 0.62 * cCurve);

    float ringR = coreR * 1.45;
    float orbRing = exp(-sq((r - ringR) / (0.016 + 0.022 * cCurve)))
                  * (0.45 + 0.55 * sin(a * 4.0 + time * (6.0 + 10.0 * c)))
                  * smoothstep(0.08, 0.65, c);
    float maxRing = atMax * exp(-sq((r - (coreR * 2.15 + 0.015 * sin(time * 16.0))) / 0.016)) * 0.72;

    float reachMask = smoothstep(gatherReach, coreR * 0.7, r) * smoothstep(coreR * 0.25, coreR * 1.1, r);

    float logRc = log(max(r, 0.03));
    float twist1 = a + logRc * (1.2 + 2.2 * c) - time * (1.4 + 2.4 * c);
    float twist2 = a - logRc * (1.6 + 2.6 * c) + time * (1.8 + 2.8 * c);
    float sharpness = mix(7.5, 2.4, cCurve);
    float ray1 = spow(0.5 + 0.5 * sin(twist1 * 12.0 + vnoise(vec2(a * 3.0, r * 4.0 + time * 2.0)) * 1.8), sharpness);
    float ray2 = spow(0.5 + 0.5 * sin(twist2 * 19.0 + 1.7), sharpness + 1.5);

    float speed = 5.5 + 8.5 * c;
    float pkt1 = smoothstep(0.18, 0.92, 0.5 + 0.5 * sin((r * 6.5 + time * speed) * PI + floor(twist1 * 2.0) * 1.9));
    float pkt2 = smoothstep(0.26, 0.95, 0.5 + 0.5 * sin((r * 10.0 + time * (speed * 1.3)) * PI + 2.4));

    float streamInt = (ray1 * (0.40 + 0.85 * pkt1) + ray2 * (0.28 + 0.90 * pkt2))
                    * reachMask * (0.35 + 1.45 * cCurve) * (0.65 + 1.15 * exp(-r / (coreR * 2.8)));

    vec3 streamCol = mix(uDiskMid.rgb, uCoreHi.rgb, clamp(exp(-r / (coreR * 2.5)) * 0.75 + 0.25 * c, 0.0, 1.0));
    vec3 col = uCoreHi.rgb * (coreSolid * (1.05 + 1.25 * cCurve) + maxRing)
             + mix(uGlowCol.rgb, uCoreHi.rgb, 0.55) * coreHalo
             + mix(uDiskMid.rgb, uCoreHi.rgb, 0.75) * orbRing * 0.85
             + streamCol * streamInt;

    return col * cAct;
}

vec3 evalLightBurst(vec2 p, vec4 b) {
    float t  = b.z;
    float pw = b.w;
    if (pw <= 0.001 || t <= 0.0 || t >= 1.0) return vec3(0.0);

    float maxR = mix(0.46, 2.25, pw);
    float ease = 1.0 - spow(1.0 - t, 2.6);
    float rWave1 = maxR * ease;

    vec2 d = p - b.xy;
    float r = length(d);
    if (r > rWave1 + 0.35 && r > 0.55) return vec3(0.0);

    float a = atan(d.y, d.x);

    float flashEnv = exp(-t * mix(11.0, 6.2, pw));
    float flashR = mix(0.11, 0.52, pw);
    float flashCore = exp(-spow(r / flashR, 1.8)) * flashEnv * (1.1 + 1.45 * pw);

    float rWave2 = maxR * max(0.0, ease - 0.14);
    float w1 = mix(0.032, 0.105, pw) * (0.65 + 0.85 * t);
    float w2 = w1 * 0.65;
    float ringFade = 1.0 - smoothstep(0.18, 0.98, t);

    float ringTex = 0.72 + 0.28 * vnoise(vec2(a * 7.0, r * 12.0 - t * 6.0));
    float ring1 = exp(-sq((r - rWave1) / w1)) * ringFade * ringTex * (0.85 + 1.15 * pw);
    float ring2 = exp(-sq((r - rWave2) / w2)) * ringFade * 0.48 * smoothstep(0.08, 0.24, t) * pw;

    float rayEnv = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.28, 0.96, t));
    float rayBand = smoothstep(rWave1 * 1.08, rWave1 * 0.72, r) * smoothstep(max(0.0, rWave1 * 0.06 - 0.02), rWave1 * 0.55, r);
    float radialNoise = vnoise(vec2(a * 6.0, r * 4.5 - t * 8.0));
    float raySpokes1 = spow(0.5 + 0.5 * sin(a * 16.0 + radialNoise * 2.2), mix(5.5, 2.6, pw));
    float raySpokes2 = spow(0.5 + 0.5 * sin(a * 29.0 - 1.3), mix(7.5, 3.8, pw));

    vec2 sparkGrid = vec2(a * 18.0 / TAU, r * 9.5 - ease * 14.0);
    vec2 sId = floor(sparkGrid);
    vec2 sF  = fract(sparkGrid) - 0.5;
    vec2 sRnd = hash22(sId + b.xy * 13.7);
    float spark = step(mix(0.76, 0.48, pw), sRnd.x) * smoothstep(0.26, 0.03, length(sF - (sRnd - 0.5) * 0.5))
                * smoothstep(rWave1 * 1.05, rWave1 * 0.45, r) * (1.0 - smoothstep(0.35, 1.0, t));

    float rays = (raySpokes1 * 0.85 + raySpokes2 * 0.65) * rayBand * rayEnv * (0.55 + 1.35 * pw);

    vec3 waveCol = mix(uDiskMid.rgb, uCoreHi.rgb, clamp(0.45 + 0.55 * (1.0 - t), 0.0, 1.0));
    vec3 rayCol  = mix(uGlowCol.rgb, uCoreHi.rgb, clamp(0.35 + 0.65 * exp(-r / (maxR * 0.55)), 0.0, 1.0));

    return uCoreHi.rgb * (flashCore + spark * (0.75 + 0.85 * pw))
         + waveCol * (ring1 + ring2)
         + rayCol * rays;
}

void main() {
    float W = max(1.0, uSizeCell.x);
    float H = max(1.0, uSizeCell.y);
    vec2 cellSize = vec2(max(4.0, uSizeCell.z), max(6.0, uSizeCell.w));
    vec2 dims = max(vec2(1.0), uGridDims.xy);

    // One fragment = one ASCII cell!
    vec2 cellIdx = floor(qt_TexCoord0 * dims);
    vec2 cellPx  = (cellIdx + 0.5) * cellSize;

    float minDim = min(W, H);
    vec2 p = (cellPx - 0.5 * vec2(W, H)) / (0.5 * minDim);

    float bhScale = uTimeParams.z;
    float glowAmt = uTimeParams.w;
    float bhR = 0.220 * bhScale;

    vec2 pBH = p - uBhData.xy;
    float mouseProx = 0.0;

    if (uMouseData.w > 0.5 && uMouseData.z > 0.001) {
        vec2 dm = p - uMouseData.xy;
        float rM2 = dot(dm, dm);
        if (rM2 < 0.72) {
            float zM = wellDepthMouse(p);
            pBH.y -= zM * 0.36;
            pBH += dm * (0.34 * uMouseData.z * uSpaceFlags.x * exp(-rM2 / (0.34 * 0.34)));
        }
        vec2 mDelta = uMouseData.xy - uBhData.xy;
        float md2 = dot(mDelta, mDelta);
        if (md2 < 3.0) {
            mouseProx = uMouseData.z * exp(-md2 / (0.78 * 0.78));
        }
    }

    if (uChargeData.z > 0.001) {
        vec2 dch = p - uChargeData.xy;
        float dch2 = dot(dch, dch);
        if (dch2 < 1.2) {
            pBH += dch * (uChargeData.z * (0.14 + 0.32 * uChargeData.w) * exp(-dch2 / (0.44 * 0.44)));
        }
    }

    float swBH0 = uBurst0.w > 0.001 ? burstShockWave(p, uBurst0) : 0.0;
    float swBH1 = uBurst1.w > 0.001 ? burstShockWave(p, uBurst1) : 0.0;
    if (swBH0 > 0.001) {
        vec2 db0 = p - uBurst0.xy;
        pBH -= (db0 / (length(db0) + 0.05)) * swBH0 * 0.095;
    }
    if (swBH1 > 0.001) {
        vec2 db1 = p - uBurst1.xy;
        pBH -= (db1 / (length(db1) + 0.05)) * swBH1 * 0.095;
    }

    float ct = uBhData.z;
    float st = uBhData.w;
    vec2 q = mat2(ct, -st, st, ct) * pBH;
    float rBH = length(q);
    float rNorm = rBH / bhR;

    vec2 pLensed = p;
    if (uSpaceFlags.z > 0.5) {
        vec2 dc = p - uBhData.xy;
        float rC = length(dc);
        if (rC > 0.001) {
            float einstein = bhR * 1.34;
            float deflectC = (einstein * einstein) / (rC + 0.055 * bhScale);
            pLensed -= (dc / rC) * deflectC * 0.88;
        }
        if (uMouseData.w > 0.5 && uMouseData.z > 0.001) {
            vec2 dm = p - uMouseData.xy;
            float rM = length(dm);
            if (rM < 0.95) {
                float mLens = uMouseData.z * uSpaceFlags.x * 0.045 * exp(-rM * 2.2) / (rM + 0.12);
                pLensed -= (dm / (rM + 0.001)) * mLens;
            }
        }
        if (swBH0 > 0.001) {
            vec2 db0 = p - uBurst0.xy;
            pLensed -= (db0 / (length(db0) + 0.05)) * swBH0 * 0.08;
        }
        if (swBH1 > 0.001) {
            vec2 db1 = p - uBurst1.xy;
            pLensed -= (db1 / (length(db1) + 0.05)) * swBH1 * 0.08;
        }
    }

    float chargeDrain = uChargeData.z > 0.001
        ? uChargeData.z * uChargeData.w * smoothstep(2.1, 0.25, length(p - uChargeData.xy))
        : 0.0;
    vec3 bgCol   = evalSpace(pLensed, chargeDrain);
    vec3 gridCol = evalSpacetimeGrid(p, bhR);

    float horizonOcc = smoothstep(0.965, 1.035, rNorm);
    vec3 sceneCol = (bgCol + gridCol) * horizonOcc;

    if (abs(q.x) < bhR * 5.25 && abs(q.y) < bhR * 3.15) {
        float aBH = atan(q.y, q.x);
        float xSigned = clamp(-q.x / (rBH + 0.22 * bhR), -1.0, 1.0);
        float doppler = mix(0.74, 1.48, smoothstep(-0.95, 0.95, xSigned));
        float dopplerHot = smoothstep(-0.40, 0.85, xSigned);

        float tidalSide = 0.0;
        if (mouseProx > 0.01) {
            vec2 mDir = normalize(uMouseData.xy - uBhData.xy + vec2(0.0001));
            tidalSide = mouseProx * smoothstep(-0.2, 0.9, dot(normalize(pBH + vec2(0.0001)), mDir)) * 0.28;
        }
        float bhExcite = 1.0 + tidalSide + (swBH0 + swBH1) * 0.45;
        float stirAmt = mouseProx + swBH0 + swBH1;

        if (rNorm < 2.95) {
            float sinA = q.y / (rBH + 0.0001);
            float eqFlare = 1.0 - abs(sinA);
            float upperMask = smoothstep(0.18, -0.20, sinA);
            float lowerMask = smoothstep(-0.08, 0.28, sinA);

            float upperSpan = mix(2.06, 2.85, spow(eqFlare, 1.5));
            float lowerSpan = mix(1.56, 2.15, spow(eqFlare, 1.5));

            float archRadU = smoothstep(0.985, 1.055, rNorm) * (1.0 - smoothstep(1.22, upperSpan, rNorm));
            float archRadL = smoothstep(0.985, 1.050, rNorm) * (1.0 - smoothstep(1.14, lowerSpan, rNorm));

            float archDiskR = 1.0 + (rNorm - 1.0) * mix(1.65, 1.02, eqFlare);
            float archPlasma = evalDiskPlasma(archDiskR, aBH * 0.95, stirAmt);

            float causticU = exp(-sq((rNorm - 1.12) / 0.23)) * 0.72;
            float causticL = exp(-sq((rNorm - 1.07) / 0.15)) * 0.54;

            float archIntU = (archRadU * archPlasma * 1.12 + causticU * smoothstep(0.98, 1.04, rNorm)) * upperMask;
            float archIntL = (archRadL * archPlasma * 0.78 + causticL * smoothstep(0.98, 1.04, rNorm)) * lowerMask;
            float archTotal = (archIntU + archIntL) * doppler * 1.04 * bhExcite;

            float archTemp = clamp((1.58 / max(rNorm, 0.98)) * (0.68 + 0.38 * dopplerHot), 0.0, 1.38);
            vec3 archCol = mix(uDiskOut.rgb, uDiskMid.rgb, smoothstep(0.32, 0.82, archTemp));
            archCol = mix(archCol, uCoreHi.rgb, smoothstep(0.72, 1.22, archTemp));
            sceneCol += archCol * archTotal;

            if (rNorm > 0.92 && rNorm < 1.30) {
                float photonPrimary   = exp(-sq((rNorm - 1.018) / 0.018));
                float photonSecondary = exp(-sq((rNorm - 1.068) / 0.044)) * 0.62;
                float photonShimmer   = 0.92 + 0.08 * sin(aBH * 6.0 - uTimeParams.y * 2.6);
                vec3 photonCol = mix(uDiskMid.rgb, uCoreHi.rgb, 0.76 + 0.24 * dopplerHot);
                sceneCol += photonCol * (photonPrimary * 1.48 + photonSecondary) * doppler * photonShimmer * bhExcite;
            }
        }

        float haloDist = max(rNorm - 1.0, 0.0);
        float outerHalo = exp(-haloDist * 2.15) * 0.36 * glowAmt * horizonOcc * (0.76 + 0.32 * dopplerHot);
        sceneCol += uGlowCol.rgb * outerHalo * bhExcite;

        float diskInt = 0.0;
        vec3 diskCol = uDiskMid.rgb;
        if (abs(q.y) < bhR * 1.05) {
            float diskFlat = 0.175;
            vec2 qd = vec2(q.x, (q.y - 0.030 * bhR) / diskFlat);
            float rDisk = length(qd) / bhR;
            float aDisk = atan(qd.y, qd.x);

            float outerEdge = 5.10;
            float diskRadial = smoothstep(0.95, 1.14, rDisk) * (1.0 - smoothstep(1.65, outerEdge, rDisk));
            float radPower = spow(clamp(1.26 / max(rDisk, 0.96), 0.0, 1.25), 1.15);

            float frontSide = smoothstep(-0.04 * bhR, 0.07 * bhR, q.y);
            float diskVis   = max(horizonOcc, frontSide);

            float diskPlasma = evalDiskPlasma(rDisk, aDisk, stirAmt);

            float xOverR = abs(q.x) / bhR;
            float arcCurve = 0.14 * bhR * exp(-xOverR * xOverR * 0.45);
            float dyFront = q.y - arcCurve;
            float beltWidth = bhR * mix(0.095, 0.145, smoothstep(0.0, 2.4, xOverR));
            float frontBelt = exp(-sq(dyFront / beltWidth))
                            * (1.0 - smoothstep(1.85, outerEdge * 0.96, xOverR));
            float beltFlow = 0.66 + 0.34 * vnoise(vec2(q.x * 5.2 - uTimeParams.y * 2.4, dyFront * 24.0 + rDisk * 2.0));
            float beltCore = exp(-sq(dyFront / (beltWidth * 0.42)))
                           * (1.0 - smoothstep(1.25, outerEdge * 0.72, xOverR)) * 0.72;

            float innerISCO = exp(-sq((rDisk - 1.18) / 0.24)) * 0.78 * smoothstep(0.96, 1.05, rDisk);

            diskInt = (
                diskRadial * radPower * diskPlasma * 1.12
                + innerISCO
                + (frontBelt * beltFlow * 0.96 + beltCore)
            ) * diskVis * doppler * 1.06 * bhExcite;

            float diskTemp = clamp((radPower * 0.88 + beltCore * 0.65 + innerISCO * 0.50) * (0.65 + 0.42 * dopplerHot), 0.0, 1.45);
            diskCol = mix(uDiskOut.rgb, uDiskMid.rgb, smoothstep(0.14, 0.56, diskTemp));
            diskCol = mix(diskCol, uCoreHi.rgb, smoothstep(0.50, 1.08, diskTemp));
        }

        float voidCore = 1.0 - smoothstep(0.92, 0.995, rNorm);
        sceneCol *= (1.0 - voidCore);
        if (diskInt > 0.001) {
            float frontOcclude = clamp(diskInt * 0.48, 0.0, 0.76);
            sceneCol = sceneCol * (1.0 - frontOcclude) + diskCol * diskInt;
        }
    }

    if (uMouseData.w > 0.5 && uMouseData.z > 0.001) {
        vec2 dm = p - uMouseData.xy;
        float rM2 = dot(dm, dm);
        if (rM2 < 0.08) {
            float rM = sqrt(rM2);
            float mRing = exp(-sq((rM - 0.085) / 0.036)) * uMouseData.z * clamp(uSpaceFlags.x, 0.3, 1.6) * 0.16;
            sceneCol += uCoreHi.rgb * mRing * (1.0 - uChargeData.z * 0.6);
        }
    }

    if (uChargeData.z > 0.001) sceneCol += evalLightCharge(p);
    if (uBurst0.w > 0.001)     sceneCol += evalLightBurst(p, uBurst0);
    if (uBurst1.w > 0.001)     sceneCol += evalLightBurst(p, uBurst1);

    // Filmic tone mapping packed cleanly into [0, 1] RGB (alpha = 1.0 avoids premultiply precision loss)
    vec3 mappedCol = clamp(sceneCol / (1.0 + sceneCol * 0.38), 0.0, 1.0);
    fragColor = vec4(mappedCol, 1.0);
}
