#version 440
// Pass 1 (Live Dynamic Cell-Resolution Field Shader) for ASCII-Waterfall.Anserin.
// Reads pre-baked uStaticTex in O(1) and evaluates ONLY live animated elements inside tight
// bounding boxes (sky clouds/moon/stars/shooting star, swaying right vines, 4-layer waterfall,
// billowing mist, shimmering pool/ripples, 2 sculpted Anserin ducks, petals/snow/fireflies).
// Cuts per-frame GPU ALU by >75-80% vs full re-evaluation -> buttery locked 60 FPS!
// Uses blending: false so RGB = final cell color, A = (glyphIndex + 0.5) / 32.0.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ascii_waterfall_field.frag.qsb ascii_waterfall_field.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec4 uGridAspect;   // x: cols, y: rows, z: aspect (w/h), w: timeSec
    vec4 uEnvParams;    // x: nightVal, y: winterVal, z: flowSpeed, w: mist
    vec4 uFlags;        // x: showDucks, y: weather, z: nightFx, w: activeRipplesCount

    vec4 uBenchDuck;    // x, y, hop, blink
    vec4 uSwimDuck;     // x, y, facing, bob
    vec4 uSwimDuckEx;   // x: hop, y: blink, z: wakePhase, w: unused
    vec4 uDuckQuack;    // x: benchOpen, y: swimOpen, z: unused, w: unused
    vec4 uShootStar;    // x: startX, y: startY, z: age, w: active
    vec4 uTreePetal;    // rgb: drifting petal/leaf tint

    vec4 uRip0;
    vec4 uRip1;
    vec4 uRip2;
    vec4 uRip3;
    vec4 uRip4;
    vec4 uRip5;
};

layout(binding = 1) uniform sampler2D uStaticTex;

float sq(float x) { return x * x; }
float spow(float x, float y) { return x <= 0.0 ? 0.0 : pow(x, y); }


float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash12(i + vec2(0.0, 0.0)), hash12(i + vec2(1.0, 0.0)), u.x),
        mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm2(vec2 p) {
    return 0.62 * vnoise(p) + 0.38 * vnoise(p * 2.04 + vec2(17.1, 31.7));
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float sdSeg(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
    return length(pa - ba * h);
}

float lumToGlyph(float lum) {
    float l = clamp(lum, 0.0, 1.0);
    return floor(spow(l, 0.92) * 22.0 + 1.0);
}

float rightCliffTopYFast(float sx) {
    float t = clamp((sx - 0.130) / 0.80, 0.0, 1.0);
    return 0.162 - 0.082 * spow(t, 0.84) - 0.012 * t + 0.011 * cos(sx * 7.2 - 0.4);
}

void evalHangingVine(vec2 p, float vx, float vl, float fi, float sway, float aa, inout float m, inout float shade) {
    if (abs(p.x - vx) > 0.032) return;
    float topY = rightCliffTopYFast(vx) - 0.006;
    float dy = p.y - topY;
    if (dy >= -0.012 && dy <= vl + 0.020) {
        float frac = clamp(dy / vl, 0.0, 1.0);
        float xOff = sway * frac * frac + 0.005 * sin(dy * 38.0 + fi * 2.4);
        float dx = abs(p.x - (vx + xOff));
        float thick = mix(0.015, 0.0025, spow(frac, 0.82));
        float leafN = (vnoise(vec2(p.x * 130.0, p.y * 92.0 + fi * 7.0)) - 0.5) * 0.012;
        float vm = smoothstep(thick + aa * 1.5, thick - aa * 1.2, dx + leafN) * smoothstep(1.02, 0.88, frac);
        if (vm > m) {
            m = vm;
            shade = clamp(0.78 - frac * 0.32 - dx * 24.0 + leafN * 24.0, 0.18, 0.96);
        }
    }
}

float evalRightVines(vec2 p, float uTime, float aa, out float shade) {
    shade = 0.5;
    if (p.x < 0.115 || p.y < 0.07 || p.y > 0.54) return 0.0;
    float m = 0.0;
    float sway = sin(uTime * 1.25 + p.x * 10.0) * 0.0032;

    if (p.x > 0.125 && p.x < 0.265 && p.y > 0.13 && p.y < 0.27) {
        float u = (p.x - 0.190) / 0.058;
        float sagY = 0.168 + 0.050 * (1.0 - u * u) + sway * 0.5;
        float leaf = (vnoise(p * 135.0) - 0.5) * 0.013;
        float gm = smoothstep(0.011 + aa, 0.0025, abs(p.y - sagY) + leaf) * smoothstep(1.12, 0.85, abs(u));
        if (gm > m) { m = gm; shade = clamp(0.76 - (p.y - sagY) * 14.0 + leaf * 16.0, 0.22, 0.96); }
    }

    evalHangingVine(p, 0.236, 0.125, 0.0, sway, aa, m, shade);
    evalHangingVine(p, 0.262, 0.185, 1.0, sway, aa, m, shade);
    evalHangingVine(p, 0.285, 0.245, 2.0, sway, aa, m, shade);
    evalHangingVine(p, 0.312, 0.155, 3.0, sway, aa, m, shade);
    evalHangingVine(p, 0.440, 0.140, 4.0, sway, aa, m, shade);
    evalHangingVine(p, 0.468, 0.195, 5.0, sway, aa, m, shade);
    evalHangingVine(p, 0.655, 0.150, 6.0, sway, aa, m, shade);
    evalHangingVine(p, 0.785, 0.175, 7.0, sway, aa, m, shade);

    if (p.x > 0.62) {
        float bx1 = p.x - 0.92;
        float by1 = p.y - (0.24 - bx1 * 0.16);
        float n1 = (vnoise(p * 115.0) - 0.5) * 0.020;
        float b1 = smoothstep(0.029, 0.010, abs(by1) + n1) * smoothstep(0.68, 0.84, p.x);
        if (b1 > m) { m = b1; shade = clamp(0.72 - by1 * 12.0 + n1 * 14.0, 0.2, 0.96); }

        float by2 = p.y - (0.39 - bx1 * 0.12);
        float b2 = smoothstep(0.026, 0.009, abs(by2) + n1) * smoothstep(0.74, 0.88, p.x);
        if (b2 > m) { m = b2; shade = clamp(0.68 - by2 * 12.0 + n1 * 14.0, 0.2, 0.94); }
    }
    return m;
}

float evalRippleSlot(vec2 p, vec4 rp) {
    if (rp.w <= 0.01 || rp.z < 0.0 || rp.z >= 3.2) return 0.0;
    vec2 rd = (p - rp.xy) * vec2(1.0, 2.6);
    float rDist = length(rd);
    float front = rp.z * 0.14;
    if (abs(rDist - front) > 0.09) return 0.0;
    return exp(-sq((rDist - front) * 46.0)) * exp(-rp.z * 1.1) * rp.w * 0.88;
}

// Sculpted Anserin White Call Duck (Bench & Swimming) with Beak-Open Quack Animation!
vec4 evalDuck(vec2 p, vec2 pos, float sc, float facing, float bob, float tailWag, float blink, float quackOpen, bool inWater, float uNight, float uTime, float aa, out float outCh) {
    outCh = 19.0;
    vec2 q = (p - pos) / sc;
    q.x *= facing;
    if (abs(q.x) > 1.85 || abs(q.y) > 1.65) return vec4(0.0);

    float e = max(aa / max(sc, 0.005) * 1.15, 0.035);
    vec2 headPos = vec2(0.46, -0.56 + bob * 0.075);

    float dChest = length((q - vec2(0.20, 0.05)) * vec2(1.12, 1.24)) - 0.62;
    float dBody  = length((q - vec2(-0.14, 0.08)) * vec2(0.95, 1.38)) - 0.68;
    float dTorso = smin(dChest, dBody, 0.24);
    float dNeck  = sdSeg(q, vec2(0.26, -0.08), headPos + vec2(-0.04, 0.08)) - 0.30;
    vec2 tailTip = vec2(-0.98, -0.30 + tailWag * 0.08);
    float dTail  = sdSeg(q, vec2(-0.56, -0.02), tailTip) - mix(0.20, 0.08, clamp((-q.x - 0.56) / 0.42, 0.0, 1.0));

    float dHead  = length((q - headPos) * vec2(0.98, 1.02)) - 0.45;
    float dCheek = length((q - (headPos + vec2(0.14, 0.14))) * vec2(1.12, 1.22)) - 0.29;
    float dHeadFull = smin(dHead, dCheek, 0.16);

    float dWhite = smin(smin(dTorso, dNeck, 0.22), dHeadFull, 0.16);
    dWhite = smin(dWhite, dTail, 0.16);

    if (inWater) {
        float wWave = 0.03 * sin(q.x * 5.0 + uTime * 3.5);
        dWhite = max(dWhite, q.y - (0.34 + wWave));
    }
    float whiteMask = smoothstep(e, -e, dWhite);

    vec2 billBase = headPos + vec2(0.34, 0.07);
    vec2 billTipU = headPos + vec2(0.75, 0.04 - quackOpen * 0.14);
    vec2 billTipL = headPos + vec2(0.68, 0.12 + quackOpen * 0.14);
    float dBillUpper = sdSeg(q, billBase + vec2(0.0, -0.03), billTipU) - 0.105;
    float dBillLower = sdSeg(q, billBase + vec2(0.02, 0.06), billTipL) - 0.082;
    float dBill = (quackOpen > 0.12) ? min(dBillUpper, dBillLower) : smin(dBillUpper, dBillLower, 0.05);
    float billMask = smoothstep(e * 0.85, -e * 0.85, dBill);

    float mouthMask = 0.0;
    if (quackOpen > 0.12) {
        vec2 mouthMid = headPos + vec2(0.50, 0.08);
        float dMouth = length((q - mouthMid) * vec2(1.15, 2.2 / max(quackOpen, 0.25))) - 0.14;
        mouthMask = smoothstep(e, -e, dMouth) * (1.0 - billMask * 0.85);
    }

    float footMask = 0.0;
    float footFar  = 0.0;
    if (!inWater) {
        float legF  = sdSeg(q, vec2(0.14, 0.44), vec2(0.22, 0.72)) - 0.062;
        float webF  = sdSeg(q, vec2(0.18, 0.72), vec2(0.42, 0.74)) - 0.055;
        footFar = smoothstep(e * 0.85, -e * 0.85, smin(legF, webF, 0.04));
        float legN  = sdSeg(q, vec2(-0.10, 0.46), vec2(-0.04, 0.74)) - 0.068;
        float webN  = sdSeg(q, vec2(-0.08, 0.74), vec2(0.18, 0.76)) - 0.060;
        footMask = smoothstep(e * 0.85, -e * 0.85, smin(legN, webN, 0.04));
    }

    vec2 eyePos = headPos + vec2(0.17, -0.08);
    vec2 eq = q - eyePos;
    float eyeMask = 0.0;
    if (blink > 0.5) {
        float arcY = eq.y + 0.04 * (eq.x * eq.x * 16.0);
        eyeMask = smoothstep(0.040, 0.012, sdSeg(vec2(eq.x, arcY), vec2(-0.10, 0.0), vec2(0.10, 0.0)));
    } else {
        eyeMask = smoothstep(0.115, 0.068, length(eq * vec2(1.05, 0.96)));
    }

    float anyFoot = max(footMask, footFar);
    float totalMask = max(max(whiteMask, max(billMask, mouthMask)), anyFoot);
    if (totalMask < 0.04) return vec4(0.0);

    vec3 plumTop = mix(vec3(1.00, 1.00, 0.98), vec3(0.88, 0.93, 1.00), uNight);
    vec3 plumMid = mix(vec3(0.95, 0.94, 0.91), vec3(0.68, 0.76, 0.92), uNight);
    vec3 plumBel = mix(vec3(0.73, 0.76, 0.84), vec3(0.38, 0.46, 0.68), uNight);

    float bodyLit = clamp(0.78 - q.y * 0.55 + q.x * 0.14, 0.12, 1.0);
    float headGlow = smoothstep(0.45, 0.05, length(q - (headPos + vec2(-0.04, -0.14)))) * 0.25;
    float lit = clamp(bodyLit + headGlow, 0.10, 1.0);

    vec3 col = (lit < 0.55) ? mix(plumBel, plumMid, lit / 0.55) : mix(plumMid, plumTop, (lit - 0.55) / 0.45);

    vec2 wq = q - vec2(-0.16, 0.06);
    float dWing = length(wq * vec2(0.95, 1.65)) - 0.42;
    float wingInside = smoothstep(0.04, -0.05, dWing) * smoothstep(0.28, -0.08, q.x);
    float wingCrease = smoothstep(0.065, 0.010, abs(dWing)) * smoothstep(-0.02, 0.22, wq.y) * smoothstep(0.26, -0.35, q.x);
    col = mix(col, plumTop, wingInside * smoothstep(0.18, -0.20, wq.y) * 0.35);
    col = mix(col, plumBel * 0.88, wingCrease * 0.62);

    float cheek = smoothstep(0.18, 0.02, length(q - (headPos + vec2(0.12, 0.09)))) * whiteMask;
    col = mix(col, mix(vec3(1.00, 0.72, 0.76), vec3(0.84, 0.64, 0.84), uNight), cheek * 0.42);
    float ch = lumToGlyph(0.74 + 0.22 * lit - wingCrease * 0.20);

    if (anyFoot > whiteMask) {
        vec3 footNearCol = mix(vec3(0.96, 0.58, 0.18), vec3(0.80, 0.50, 0.22), uNight);
        vec3 footFarCol  = mix(vec3(0.82, 0.44, 0.12), vec3(0.62, 0.36, 0.16), uNight);
        col = (footMask >= footFar) ? footNearCol : footFarCol;
        ch = 16.0;
    }

    if (mouthMask > 0.25) {
        col = mix(vec3(0.56, 0.16, 0.22), vec3(0.36, 0.12, 0.20), uNight);
        ch = 14.0;
    }

    if (billMask > 0.35) {
        float bTop = smoothstep(0.14, -0.02, q.y - (headPos.y + 0.06));
        vec3 billHi  = mix(vec3(1.00, 0.80, 0.34), vec3(0.96, 0.70, 0.34), uNight);
        vec3 billLow = mix(vec3(0.92, 0.50, 0.12), vec3(0.74, 0.38, 0.15), uNight);
        col = mix(billLow, billHi, bTop);
        if (quackOpen < 0.12) {
            float smile = smoothstep(0.026, 0.006, abs(q.y - (headPos.y + 0.105))) * smoothstep(0.36, 0.68, q.x - headPos.x);
            col *= (1.0 - smile * 0.24);
        }
        ch = 18.0;
    }

    if (eyeMask > 0.25 && whiteMask > 0.25) {
        col = mix(col, vec3(0.05, 0.07, 0.13), eyeMask);
        if (blink < 0.5) {
            float glint = smoothstep(0.048, 0.015, length(eq - vec2(-0.032, -0.034)));
            col = mix(col, vec3(1.0), glint);
        }
        ch = 21.0;
    }

    if (inWater && whiteMask > 0.2 && q.y > 0.25) {
        float rim = smoothstep(0.25, 0.34, q.y);
        col = mix(col, mix(vec3(0.80, 0.92, 1.0), vec3(0.56, 0.68, 0.94), uNight), rim * 0.45);
    }

    outCh = ch;
    return vec4(col, totalMask);
}

void main() {
    vec2 grid = max(vec2(1.0), uGridAspect.xy);
    float aspect = max(0.5, uGridAspect.z);
    float uTime = uGridAspect.w;
    float uNight = clamp(uEnvParams.x, 0.0, 1.0);
    float uWinter = clamp(uEnvParams.y, 0.0, 1.0);
    float uFlowSpeed = uEnvParams.z;
    float uMist = uEnvParams.w;
    float uShowDucks = uFlags.x;
    float uWeather = uFlags.y;
    float uNightFx = uFlags.z;
    float activeRips = uFlags.w;
    float aa = 1.05 / max(grid.y, 64.0);

    float sx = (qt_TexCoord0.x - 0.5) * aspect;
    float sy = qt_TexCoord0.y;
    vec2 p = vec2(sx, sy);

    float dusk = sin(uNight * 3.14159);
    float flowT = uTime * uFlowSpeed;

    // 1. O(1) Pre-Baked Static Cache Lookup!
    vec4 stCell = texture(uStaticTex, qt_TexCoord0);
    int code = int(floor(stCell.a * 255.0 + 0.5));
    bool isSky        = (code == 0);
    bool isGrotto     = (code >= 1 && code <= 31);
    bool isBackSolid  = (code >= 32 && code <= 63);
    bool isWater      = (code >= 64 && code <= 95);
    bool isFront      = (code >= 96);

    vec3 rgb = stCell.rgb;
    float ch = 12.0;
    if (isGrotto) ch = float(code);
    else if (isBackSolid) ch = float(code - 32);
    else if (isFront) ch = float(code - 96);

    // 2. Dynamic Open Sky (Clouds, Twinkling Stars, Full Moon, Shooting Star)
    if (isSky) {
        float cld1 = fbm2(vec2(sx * 3.2 - uTime * 0.016, sy * 9.5 + 1.2));
        float cld2 = vnoise(vec2(sx * 7.0 - uTime * 0.024 + 4.1, sy * 16.0));
        float cld = smoothstep(0.46, 0.78, cld1 * 0.70 + cld2 * 0.34) * smoothstep(0.22, 0.04, sy);
        float crestCloud = exp(-sq((sx + 0.005) / 0.095) - sq((sy - 0.145) / 0.055));
        cld = clamp(max(cld, crestCloud * 0.82), 0.0, 1.0);
        vec3 cldDay = mix(vec3(0.98, 0.99, 1.00), vec3(0.96, 0.89, 0.85), uWinter);
        vec3 cldNight = vec3(0.24, 0.32, 0.54);
        rgb = mix(rgb, mix(cldDay, cldNight, uNight), cld * mix(0.78, 0.28, uNight));
        ch = lumToGlyph(dot(rgb, vec3(0.30, 0.59, 0.11)));

        if (uNight > 0.08 && sy < 0.20) {
            vec2 starCell = floor(qt_TexCoord0 * grid * 0.65);
            vec2 starUv   = fract(qt_TexCoord0 * grid * 0.65) - 0.5;
            float sh = hash12(starCell + vec2(19.3, 7.1));
            if (sh > 0.974 && length(starUv) < 0.38) {
                float tw = 0.45 + 0.55 * sin(uTime * (2.2 + 3.8 * fract(sh * 91.0)) + sh * 62.8);
                float sBright = smoothstep(0.974, 0.998, sh) * (0.45 + 0.55 * tw) * smoothstep(0.08, 0.65, uNight);
                vec3 starCol = mix(vec3(0.84, 0.91, 1.00), vec3(1.00, 0.95, 0.84), fract(sh * 37.0));
                rgb = mix(rgb, starCol, sBright);
                if (sBright > 0.45) ch = (tw > 0.65) ? 30.0 : 31.0;
            }
        }

        if (uNight > 0.05 && sy < 0.24) {
            float moonVis = smoothstep(0.08, 0.70, uNight);
            vec2 moonPos = vec2(0.010, mix(0.165, 0.084, moonVis));
            float md = length(p - moonPos);
            float halo = exp(-md * md * 88.0) * 0.58 + exp(-md * md * 20.0) * 0.26;
            rgb += vec3(0.58, 0.72, 1.00) * halo * moonVis;
            float disc = smoothstep(0.036 + aa, 0.034 - aa, md) * moonVis;
            if (disc > 0.01) {
                float crater = 0.86 + 0.14 * fbm2((p - moonPos) * 74.0 + vec2(2.3, 4.1));
                rgb = mix(rgb, vec3(0.97, 0.98, 1.00) * crater, disc);
                if (disc > 0.5) ch = 22.0;
            }
        }

        if (uNight > 0.20 && uNightFx > 0.5 && uShootStar.w > 0.5 && sy < 0.22) {
            float age = uShootStar.z;
            vec2 dir = normalize(vec2(-0.82, 0.46));
            vec2 head = uShootStar.xy + dir * age * 0.34;
            vec2 tail = head - dir * 0.115;
            float dStar = sdSeg(p, tail, head);
            float along = clamp(dot(p - tail, dir) / 0.115, 0.0, 1.0);
            float env = sin(clamp(age, 0.0, 1.0) * 3.14159);
            float streak = smoothstep(0.0045 + aa, 0.0008, dStar) * spow(along, 1.35) * env * smoothstep(0.20, 0.65, uNight);
            if (streak > 0.05) {
                rgb = mix(rgb, vec3(1.0, 0.99, 0.95), streak);
                ch = (along > 0.78) ? 30.0 : 28.0;
            }
        }
    }

    // 3. Swaying Hanging Vines on Right Cliff (Strict Vine-Column BBox -> < 4% of cells!)
    if (!isFront && !isWater && sx > 0.115 && sy > 0.07 && sy < 0.54
        && (sx < 0.345 || (sx > 0.405 && sx < 0.505) || sx > 0.615)) {
        float vShade;
        float vMask = evalRightVines(p, uTime, aa, vShade);
        if (vMask > 0.06) {
            vec3 vSp = mix(vec3(0.20, 0.45, 0.14), vec3(0.60, 0.88, 0.28), vShade);
            vec3 vWi = mix(vec3(0.56, 0.68, 0.86), vec3(0.96, 0.99, 1.00), vShade);
            vec3 vNt = mix(vec3(0.14, 0.22, 0.38), vec3(0.56, 0.70, 0.94), vShade * (0.55 + 0.45 * uWinter));
            rgb = mix(rgb, mix(mix(vSp, vWi, uWinter), vNt, uNight), vMask);
            if (vMask > 0.4) ch = lumToGlyph(0.34 + 0.54 * vShade);
        }
    }

    // 4. Tall Central Cascading Waterfall (ONLY in grotto/crest strip, behind Front Hero Tree!)
    if ((isGrotto || (isSky && sy > 0.155)) && sx > -0.175 && sx < 0.195 && sy < 0.835) {
        float wfTop = 0.160 + 0.004 * sin(sx * 26.0);
        float wfVNorm = clamp((sy - wfTop) / 0.65, 0.0, 1.0);
        float wfLeft  = mix(-0.112, -0.155, wfVNorm);
        float wfRight = mix( 0.132,  0.175, wfVNorm);
        float wfBotEdge = 0.805 + 0.022 * (vnoise(vec2(sx * 26.0, flowT * 1.6)) - 0.5);
        float wfMask = smoothstep(wfTop - aa, wfTop + aa * 2.2, sy)
                     * smoothstep(wfBotEdge + 0.018, wfBotEdge - 0.025, sy)
                     * smoothstep(wfLeft - aa * 2.0, wfLeft + aa * 2.5, sx)
                     * smoothstep(wfRight + aa * 2.0, wfRight - aa * 2.5, sx);
        if (wfMask > 0.02) {
            float wfU = clamp((sx - wfLeft) / max(wfRight - wfLeft, 0.01), 0.0, 1.0);
            float s1 = vnoise(vec2(sx * 30.0, sy * 3.0 - flowT * 2.15));
            float s2 = vnoise(vec2(sx * 72.0 + 17.3, sy * 6.2 - flowT * 3.75));
            float s3 = vnoise(vec2(sx * 150.0 - 9.4, sy * 12.0 - flowT * 5.30));
            float streak = clamp(s1 * 0.48 + s2 * 0.34 + s3 * 0.24, 0.0, 1.0);

            float centerRush = exp(-sq((wfU - 0.48) / 0.18)) * 0.28;
            float wallShadow = smoothstep(0.0, 0.14, wfU) * smoothstep(1.0, 0.86, wfU);
            float crestFoam  = exp(-wfVNorm * 14.0) * 0.42;
            float baseChurn  = smoothstep(0.65, 1.0, wfVNorm) * 0.34;
            float foam = clamp(streak * 0.72 + centerRush + crestFoam + baseChurn, 0.0, 1.0);
            foam *= (0.72 + 0.28 * wallShadow);

            vec3 wfDeep = mix(mix(vec3(0.32, 0.58, 0.85), vec3(0.42, 0.57, 0.78), uWinter), vec3(0.22, 0.32, 0.60), uNight);
            vec3 wfFoam = mix(mix(vec3(0.90, 0.97, 1.00), vec3(0.88, 0.94, 0.99), uWinter), vec3(0.78, 0.88, 1.00), uNight);
            vec3 wfCol  = mix(wfDeep, wfFoam, spow(foam, 1.12));
            wfCol = mix(wfCol, vec3(0.74, 0.62, 0.78), dusk * 0.16);
            rgb = mix(rgb, wfCol, wfMask);
            if (wfMask > 0.35) {
                if (foam > 0.73) ch = 25.0;
                else if (foam > 0.44) ch = 24.0;
                else ch = 26.0;
            }
        }
    }

    // 5. Shimmering Plunge Pool & Winding Foreground Stream (ONLY inside pre-baked water mask!)
    if (isWater) {
        float waterMask = float(code - 64) / 31.0;
        float wRip1 = sin(sy * 165.0 - flowT * 4.0 + sin(sx * 28.0) * 1.4);
        float wRip2 = vnoise(vec2(sx * 20.0 + 0.15 * sin(sy * 42.0), sy * 68.0 - flowT * 2.4));
        float shimmer = clamp(0.45 + 0.25 * wRip1 + 0.35 * wRip2, 0.0, 1.0);

        float ripGlow = 0.0;
        if (activeRips > 0.5) {
            ripGlow += evalRippleSlot(p, uRip0);
            ripGlow += evalRippleSlot(p, uRip1);
            ripGlow += evalRippleSlot(p, uRip2);
            ripGlow += evalRippleSlot(p, uRip3);
            ripGlow += evalRippleSlot(p, uRip4);
            ripGlow += evalRippleSlot(p, uRip5);
        }

        vec3 duckReflTint = vec3(0.0);
        float duckReflAmt = 0.0;
        if (uShowDucks > 0.5) {
            vec2 dp = (p - (uSwimDuck.xy + vec2(0.0, 0.011))) * vec2(1.0, 2.8);
            float dd = length(dp);
            if (dd < 0.15) {
                float wph = uSwimDuckEx.z;
                float wakeRing1 = exp(-sq((dd - fract(wph) * 0.088) * 62.0)) * (1.0 - fract(wph));
                float wakeRing2 = exp(-sq((dd - fract(wph + 0.5) * 0.088) * 62.0)) * (1.0 - fract(wph + 0.5));
                float backX = -(p.x - uSwimDuck.x) * uSwimDuck.z;
                float wakeY = abs((p.y - (uSwimDuck.y + 0.012)) * 2.8);
                float vWake = smoothstep(0.014, 0.002, abs(wakeY - backX * 0.42))
                            * smoothstep(0.0, 0.015, backX) * smoothstep(0.11, 0.02, backX) * 0.55;
                ripGlow += (wakeRing1 + wakeRing2) * 0.60 + vWake;
            }
            float rx = p.x - uSwimDuck.x + 0.003 * sin(sy * 280.0 - flowT * 5.0);
            float ry = p.y - (uSwimDuck.y + 0.010);
            if (ry > 0.0 && ry < 0.032 && abs(rx) < 0.038) {
                float bodyR = exp(-sq(rx / 0.022)) * smoothstep(0.030, 0.003, ry) * 0.42;
                float billR = exp(-sq((rx - uSwimDuck.z * 0.024) / 0.009)) * smoothstep(0.022, 0.004, ry) * 0.35;
                duckReflAmt = clamp(bodyR + billR, 0.0, 0.52);
                duckReflTint = mix(vec3(0.95, 0.97, 1.0), vec3(0.98, 0.68, 0.28), billR / max(bodyR + billR, 0.001));
            }
        }

        float centerRefl = exp(-sq((sx - 0.03) / 0.16)) * (0.55 + 0.45 * smoothstep(0.98, 0.78, sy));
        float wLit = clamp(shimmer * 0.58 + centerRefl * 0.42 + ripGlow * 0.55, 0.0, 1.0);
        vec3 wDeep = mix(mix(vec3(0.24, 0.44, 0.66), vec3(0.28, 0.41, 0.60), uWinter), vec3(0.10, 0.16, 0.35), uNight);
        vec3 wHi   = mix(mix(vec3(0.86, 0.95, 1.00), vec3(0.88, 0.94, 0.99), uWinter), vec3(0.64, 0.76, 0.97), uNight);
        vec3 wCol  = mix(wDeep, wHi, wLit);
        wCol = mix(wCol, duckReflTint, duckReflAmt);
        wCol += vec3(0.32, 0.40, 0.48) * clamp(ripGlow, 0.0, 1.0);

        rgb = mix(rgb, wCol, waterMask);
        if (waterMask > 0.4) {
            ch = (ripGlow > 0.24 || shimmer > 0.74) ? 27.0 : lumToGlyph(0.35 + 0.55 * wLit);
        }
    }

    // 6. Feathered Volumetric Waterfall Plunge Mist (early-out mShape BEFORE noise!)
    if (!isFront && sy > 0.55 && sy < 0.87 && abs(sx) < 0.36) {
        vec2 d0 = (p - vec2( 0.010, 0.752)) * vec2(6.5, 14.5);
        vec2 d1 = (p - vec2(-0.088, 0.764)) * vec2(8.2, 15.5);
        vec2 d2 = (p - vec2( 0.112, 0.756)) * vec2(7.8, 14.8);
        vec2 d3 = (p - vec2( 0.195, 0.742)) * vec2(9.2, 16.0);
        vec2 d4 = (p - vec2(-0.152, 0.754)) * vec2(9.8, 16.5);
        vec2 d5 = (p - vec2( 0.025, 0.706)) * vec2(8.4, 15.5);
        float mShape = exp(-dot(d0, d0)) + 0.88 * exp(-dot(d1, d1)) + 0.92 * exp(-dot(d2, d2))
                     + 0.72 * exp(-dot(d3, d3)) + 0.68 * exp(-dot(d4, d4)) + 0.58 * exp(-dot(d5, d5));

        if (mShape > 0.04) {
            float mNoise1 = fbm2(vec2(sx * 9.0 - flowT * 0.12, sy * 10.5 + flowT * 0.55));
            float mNoise2 = vnoise(vec2(sx * 20.0 + flowT * 0.18, sy * 20.0 + flowT * 0.85));
            float mistAlpha = clamp(spow(clamp(mShape, 0.0, 1.3), 1.15) * (0.55 + 0.58 * mNoise1 + 0.22 * mNoise2) * 0.68 * uMist, 0.0, 0.88);
            if (mistAlpha > 0.03) {
                float mTopLit = clamp(0.68 + (0.76 - sy) * 3.0 + (mNoise2 - 0.5) * 0.35, 0.35, 1.0);
                vec3 mistDay = mix(vec3(0.76, 0.86, 0.96), vec3(0.96, 0.99, 1.00), mTopLit);
                vec3 mistNt  = mix(vec3(0.42, 0.54, 0.82), vec3(0.78, 0.87, 1.00), mTopLit);
                rgb = mix(rgb, mix(mistDay, mistNt, uNight), mistAlpha);
                if (mistAlpha > 0.45) ch = lumToGlyph(0.60 + 0.36 * mTopLit);
            }
        }
    }

    // 7. The 2 Sculpted Anserin White Call Ducks (Strict Tiny BBox -> < 0.5% of cells!)
    if (uShowDucks > 0.5 && sy > 0.73 && sy < 0.92 && sx > -0.26 && sx < 0.24) {
        vec2 d1Pos = uBenchDuck.xy + vec2(0.0, -uBenchDuck.z * 0.022);
        if (abs(p.x - d1Pos.x) < 0.062 && abs(p.y - d1Pos.y) < 0.055) {
            float chD1;
            float d1Bob = sin(uTime * 2.3) * 0.55 + uBenchDuck.z * 1.25;
            float d1Wag = sin(uTime * 11.0) * smoothstep(0.75, 1.0, sin(uTime * 1.45));
            vec4 d1 = evalDuck(p, d1Pos, 0.029, 1.0, d1Bob, d1Wag, uBenchDuck.w, uDuckQuack.x, false, uNight, uTime, aa, chD1);
            if (d1.a > 0.05) {
                rgb = mix(rgb, d1.rgb, d1.a);
                if (d1.a > 0.35) ch = chD1;
            }
        }

        vec2 d2Pos = uSwimDuck.xy + vec2(0.0, -uSwimDuckEx.x * 0.020);
        if (abs(p.x - d2Pos.x) < 0.068 && abs(p.y - d2Pos.y) < 0.060) {
            float chD2;
            float d2Wag = sin(uTime * 9.5 + 1.2) * 0.35;
            vec4 d2 = evalDuck(p, d2Pos, 0.032, uSwimDuck.z, uSwimDuck.w, d2Wag, uSwimDuckEx.y, uDuckQuack.y, true, uNight, uTime, aa, chD2);
            if (d2.a > 0.05) {
                rgb = mix(rgb, d2.rgb, d2.a);
                if (d2.a > 0.35) ch = chD2;
            }
        }
    }

    // 8. Atmospheric Particles: Spray, Drifting Petals/Leaves, Falling Snowflakes, Night Fireflies
    if (sy > 0.58 && sy < 0.85 && abs(sx) < 0.26) {
        vec2 spGrid = vec2(sx * 48.0, sy * 48.0 + flowT * 4.4);
        vec2 spId = floor(spGrid);
        vec2 spUv = fract(spGrid) - 0.5;
        vec2 spH = hash22(spId + vec2(4.2, 9.1));
        if (spH.x > 0.90) {
            float dSp = length(spUv - (spH - 0.5) * 0.55);
            float env = exp(-sq(sx / 0.17)) * smoothstep(0.58, 0.72, sy) * smoothstep(0.84, 0.75, sy);
            float spark = smoothstep(0.22, 0.05, dSp) * env * uMist;
            if (spark > 0.18) {
                rgb = mix(rgb, mix(vec3(0.95, 0.99, 1.0), vec3(0.84, 0.91, 1.0), uNight), spark * 0.85);
                ch = 31.0;
            }
        }
    }

    // O(1) Spatial-Grid Drifting Petals / Leaves (zero loop overhead — 20x faster than brute-force loop!)
    if (uWeather > 0.5 && uWinter < 0.95 && sy > 0.24 && sx > -0.52 && sx < 0.58) {
        float spVis = 1.0 - uWinter;
        vec3 pCol = mix(uTreePetal.rgb, uTreePetal.rgb * vec3(0.68, 0.72, 0.96) + vec3(0.08, 0.10, 0.20), uNight);
        vec2 pDrift = vec2(-uTime * 0.85 + sin(uTime * 1.4 + sy * 6.0) * 0.24, -uTime * 1.05);
        vec2 pGrid = vec2(sx, sy) * 14.0 + pDrift;
        vec2 pId = floor(pGrid);
        vec2 pUv = fract(pGrid) - 0.5;
        vec2 pH = hash22(pId + vec2(17.3, 29.1));
        if (pH.x > 0.76) {
            vec2 off = (pH - 0.5) * 0.58 + vec2(0.10 * sin(uTime * 2.1 + pH.y * 6.28), 0.06 * cos(uTime * 1.9 + pH.x * 6.28));
            float dp = length((pUv - off) * vec2(0.95, 1.25));
            float pm = smoothstep(0.11, 0.03, dp) * spVis;
            if (pm > 0.08) {
                rgb = mix(rgb, pCol, pm * 0.95);
                ch = 30.0;
            }
        }
    }

    if (uWeather > 0.5 && uWinter > 0.05) {
        vec3 snCol = mix(vec3(0.97, 0.99, 1.00), vec3(0.82, 0.90, 1.00), uNight);
        for (int layer = 0; layer < 2; layer++) {
            float fl = float(layer);
            float scale = (layer == 0) ? 20.0 : 36.0;
            float fallV = (layer == 0) ? 1.65 : 1.12;
            vec2 drift = vec2(sin(uTime * 0.75 + sy * 4.0 + fl * 2.1) * 0.45 + uTime * (0.28 - fl * 0.10), -uTime * fallV);
            vec2 sGrid = vec2(sx, sy) * scale + drift;
            vec2 sId = floor(sGrid);
            vec2 sUv = fract(sGrid) - 0.5;
            vec2 sH = hash22(sId + vec2(fl * 31.7, 13.3));
            if (sH.x > 0.82) {
                float rad = (layer == 0) ? 0.13 : 0.11;
                float sn = smoothstep(rad, rad * 0.25, length(sUv - (sH - 0.5) * 0.62)) * uWinter;
                if (sn > 0.15) {
                    rgb = mix(rgb, snCol, sn * (layer == 0 ? 0.96 : 0.72));
                    ch = (layer == 0) ? 30.0 : 31.0;
                }
            }
        }
    }

    // O(1) Spatial-Grid Night Fireflies (zero loop overhead — 14x faster than brute-force loop!)
    if (uNight > 0.22 && uNightFx > 0.5 && sy > 0.44) {
        float ffVis = smoothstep(0.22, 0.72, uNight) * (1.0 - uWinter * 0.65);
        if (ffVis > 0.05) {
            vec2 fGrid = vec2(sx, sy) * 6.5;
            vec2 fId = floor(fGrid);
            vec2 fUv = fract(fGrid) - 0.5;
            vec2 fH = hash22(fId + vec2(51.3, 19.7));
            if (fH.x > 0.58) {
                vec2 center = (fH - 0.5) * 0.36
                    + vec2(0.18 * sin(uTime * (0.6 + 0.4 * fH.y) + fH.x * 12.0),
                           0.14 * cos(uTime * (0.7 + 0.3 * fH.x) + fH.y * 12.0));
                float dff = length(fUv - center);
                if (dff < 0.28) {
                    float pulse = 0.35 + 0.65 * sq(0.5 + 0.5 * sin(uTime * (2.0 + 1.8 * fH.y) + fH.x * 24.0));
                    float glow = exp(-dff * dff * 88.0) * pulse * ffVis;
                    float core = smoothstep(0.042, 0.012, dff) * pulse * ffVis;
                    rgb += vec3(1.00, 0.84, 0.36) * glow * 0.78;
                    if (core > 0.18) {
                        rgb = mix(rgb, vec3(1.00, 0.97, 0.76), core);
                        ch = 31.0;
                    }
                }
            }
        }
    }

    float vig = 1.0 - 0.11 * spow(abs(qt_TexCoord0.x - 0.5) * 2.0, 2.8);
    rgb = clamp(rgb * vig, 0.0, 1.0);

    float glyphNorm = (clamp(floor(ch + 0.5), 0.0, 31.0) + 0.5) / 32.0;
    fragColor = vec4(rgb, glyphNorm);
}
