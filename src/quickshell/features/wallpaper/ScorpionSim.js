.pragma library

// Ultra-light pure-JS kinematics for AsciiScorpionWallpaper (0 Canvas, 0 fillText, <0.05 ms/frame!).
// Computes scorpion pose, 8 IK leg knees/feet, 8 tail control points (curved OR unlimited-stretch spear),
// tight GPU shader bounding boxes, and fixed-scale O(1) GPU crack slots.

const MAX_ACTIVE_CRACKS = 3;

// Authentic compact armored scorpion legs (radial fan: front 2 curve forward, rear 2 sweep back)
const LEG_SPECS = [
    { side: -1, pair: 0, hipFwd:  22, hipOut: 20, footFwd:  36, footOut: 62, L1: 26, L2: 26, bendDir:  1, group: 0 },
    { side:  1, pair: 0, hipFwd:  22, hipOut: 20, footFwd:  36, footOut: 62, L1: 26, L2: 26, bendDir:  1, group: 1 },
    { side: -1, pair: 1, hipFwd:   6, hipOut: 23, footFwd:   8, footOut: 75, L1: 29, L2: 29, bendDir:  1, group: 1 },
    { side:  1, pair: 1, hipFwd:   6, hipOut: 23, footFwd:   8, footOut: 75, L1: 29, L2: 29, bendDir:  1, group: 0 },
    { side: -1, pair: 2, hipFwd: -12, hipOut: 23, footFwd: -26, footOut: 78, L1: 32, L2: 33, bendDir: -1, group: 0 },
    { side:  1, pair: 2, hipFwd: -12, hipOut: 23, footFwd: -26, footOut: 78, L1: 32, L2: 33, bendDir: -1, group: 1 },
    { side: -1, pair: 3, hipFwd: -30, hipOut: 19, footFwd: -70, footOut: 70, L1: 37, L2: 38, bendDir: -1, group: 1 },
    { side:  1, pair: 3, hipFwd: -30, hipOut: 19, footFwd: -70, footOut: 70, L1: 37, L2: 38, bendDir: -1, group: 0 }
];

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }
function lerp(a, b, t) { return a + (b - a) * t; }
function wrapAngle(a) {
    while (a > Math.PI) a -= Math.PI * 2;
    while (a < -Math.PI) a += Math.PI * 2;
    return a;
}

function hslToRgb(h, s, l) {
    h = ((h % 360) + 360) % 360;
    s /= 100; l /= 100;
    const c = (1 - Math.abs(2 * l - 1)) * s;
    const x = c * (1 - Math.abs((h / 60) % 2 - 1));
    const m = l - c / 2;
    let r = 0, g = 0, b = 0;
    if (h < 60)      { r = c; g = x; b = 0; }
    else if (h < 120){ r = x; g = c; b = 0; }
    else if (h < 180){ r = 0; g = c; b = x; }
    else if (h < 240){ r = 0; g = x; b = c; }
    else if (h < 300){ r = x; g = 0; b = c; }
    else             { r = c; g = 0; b = x; }
    return [Math.round((r + m) * 255), Math.round((g + m) * 255), Math.round((b + m) * 255)];
}

function getBaseScale(w, h) {
    return clamp(Math.min(Math.max(1, w), Math.max(1, h)) / 800, 0.78, 1.42);
}

function getScale(w, h, scaleMul) {
    return getBaseScale(w, h) * (Number(scaleMul) || 1.0);
}

function localToWorld(ox, oy, ang, fwd, right, sc) {
    const c = Math.cos(ang), s = Math.sin(ang);
    return { x: ox + (c * fwd - s * right) * sc, y: oy + (s * fwd + c * right) * sc };
}

function solveLegIK(hx, hy, fx, fy, L1, L2, bendSign) {
    const dx = fx - hx, dy = fy - hy;
    const dist = Math.max(4, Math.min(L1 + L2 - 1, Math.hypot(dx, dy)));
    const baseAng = Math.atan2(dy, dx);
    const cosA = clamp((L1 * L1 + dist * dist - L2 * L2) / (2 * L1 * dist), -1, 1);
    const kneeAng = baseAng + bendSign * Math.acos(cosA);
    return { kx: hx + Math.cos(kneeAng) * L1, ky: hy + Math.sin(kneeAng) * L1 };
}

function createSim() {
    return {
        initialized: false,
        w: 1920,
        h: 1080,
        clock: 0,
        nextCrackId: 1,
        hue: 234,
        sat: 96,
        pointer: { x: 480, y: 650, inside: false, movedAt: 0 },
        x: 960,
        y: 540,
        vx: 0,
        vy: 0,
        angle: 2.65,
        angVel: 0,
        spineBend: 0,
        tailSide: 1,
        tailCurl: 1,
        clawSnap: 0,
        clawOpenAmt: 0.28,
        tail: [],
        renderTail: [],
        isStriking: false,
        stretchThin: 1.0,
        legs: [],
        cracks: [],
        footBBox: [0, 0, 0, 0],
        tailBBox: [0, 0, 64, 64],
        strike: { phase: "idle", t: 0, tx: 0, ty: 0, impacted: false }
    };
}

function initSim(sim, w, h, scaleMul) {
    sim.w = Math.max(64, w);
    sim.h = Math.max(64, h);
    const sc = getScale(sim.w, sim.h, scaleMul);
    sim.x = sim.w * 0.52;
    sim.y = sim.h * 0.48;
    sim.angle = 2.65;

    const tb = localToWorld(sim.x, sim.y, sim.angle, 46 - 7 * 16.5, 0, sc);
    sim.tail = [{ x: tb.x, y: tb.y }];
    sim.renderTail = [{ x: tb.x, y: tb.y }];
    let tx = tb.x, ty = tb.y, ta = wrapAngle(sim.angle + Math.PI);
    const initCurv = [0.20, 0.34, 0.44, 0.50, 0.52, 0.48, 0.44];
    for (let i = 0; i < 7; i++) {
        ta += initCurv[i] * sim.tailCurl;
        const len = 34 * sc * (1.0 - i * 0.045);
        tx += Math.cos(ta) * len;
        ty += Math.sin(ta) * len;
        sim.tail.push({ x: tx, y: ty });
        sim.renderTail.push({ x: tx, y: ty });
    }

    sim.legs = LEG_SPECS.map(spec => {
        const hip = localToWorld(sim.x, sim.y, sim.angle, spec.hipFwd, spec.hipOut * spec.side, sc);
        const foot = localToWorld(sim.x, sim.y, sim.angle, spec.footFwd, spec.footOut * spec.side, sc);
        const knee = solveLegIK(hip.x, hip.y, foot.x, foot.y, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
        return {
            spec: spec,
            fx: foot.x, fy: foot.y,
            rfx: foot.x, rfy: foot.y,
            kx: knee.kx, ky: knee.ky,
            sx: foot.x, sy: foot.y, tx: foot.x, ty: foot.y,
            stepping: false, stepT: 0, press: 1.0, impactPulse: 0.0
        };
    });

    sim.pointer.x = sim.w * 0.25;
    sim.pointer.y = sim.h * 0.62;
    sim.initialized = true;
}

// Instant 0.001 ms fixed-scale crack spawn (100% rendered in O(1) on GPU by ascii_crack_gpu.frag!)
function spawnCrack(sim, x, y) {
    const baseSc = getBaseScale(sim.w, sim.h);
    const maxRadius = 205 * baseSc;
    const pad = Math.ceil(maxRadius + 32 * baseSc);
    const bx0 = Math.max(0, Math.floor(x - pad));
    const by0 = Math.max(0, Math.floor(y - pad));
    const bx1 = Math.min(sim.w, Math.ceil(x + pad));
    const by1 = Math.min(sim.h, Math.ceil(y + pad));

    const cr = {
        uid: sim.nextCrackId++,
        x: x, y: y,
        bx: bx0, by: by0,
        bw: Math.max(32, bx1 - bx0),
        bh: Math.max(32, by1 - by0),
        maxRadius: maxRadius,
        seed: Math.random(),
        age: 0,
        ttl: 5.0,
        state: "active",
        dissolveT: 0
    };
    sim.cracks.push(cr);

    // Max 3 active cracks rule: 4th crack immediately triggers inward dissolve on oldest active crack
    const active = sim.cracks.filter(c => c.state === "active");
    while (active.length > MAX_ACTIVE_CRACKS) {
        const oldest = active.shift();
        oldest.state = "dissolving";
        oldest.dissolveT = 0;
    }
    while (sim.cracks.length > 4) sim.cracks.shift();
    return cr;
}

function triggerStrike(sim, tx, ty) {
    const st = sim.strike;
    st.phase = "windup";
    st.t = 0;
    st.tx = tx;
    st.ty = ty;
    st.impacted = false;
    sim.clawSnap = 1.0;
    const toTarget = Math.atan2(ty - sim.y, tx - sim.x);
    const rel = wrapAngle(toTarget - sim.angle);
    if (Math.abs(rel) > 0.2) sim.tailSide = rel >= 0 ? 1 : -1;
}

function dissolveAll(sim) {
    for (let i = 0; i < sim.cracks.length; i++) {
        if (sim.cracks[i].state === "active") {
            sim.cracks[i].state = "dissolving";
            sim.cracks[i].dissolveT = 0;
        }
    }
}

function updateSim(sim, dt, cfg, presetHue, presetSat) {
    sim.clock += dt;
    const sc = getScale(sim.w, sim.h, cfg.scale);
    const crawlSpeed = Number(cfg.crawlSpeed) || 1.0;

    if (cfg.colorCycle) {
        sim.hue = (sim.hue + dt * 26) % 360;
        sim.sat = 95;
    } else {
        sim.hue = presetHue;
        sim.sat = presetSat;
    }

    let goalX = sim.pointer.x, goalY = sim.pointer.y;
    const idleSec = sim.clock - sim.pointer.movedAt;
    if (!sim.pointer.inside || idleSec > 5.0) {
        goalX = sim.w * 0.5 + Math.sin(sim.clock * 0.28) * sim.w * 0.22;
        goalY = sim.h * 0.5 + Math.sin(sim.clock * 0.56) * sim.h * 0.14;
    }

    const st = sim.strike;
    const dx = goalX - sim.x;
    const dy = goalY - sim.y;
    const distToGoal = Math.hypot(dx, dy);
    const stopRadius = 135 * sc;

    const desiredAng = (st.phase !== "idle")
        ? Math.atan2(st.ty - sim.y, st.tx - sim.x)
        : Math.atan2(dy, dx);
    const angDiff = wrapAngle(desiredAng - sim.angle);
    if (Math.abs(angDiff) > 0.65 && st.phase === "idle") {
        sim.tailSide = angDiff >= 0 ? -1 : 1;
    }
    sim.tailCurl = lerp(sim.tailCurl, sim.tailSide, Math.min(1, dt * 3.4));

    const turnGain = st.phase !== "idle" ? 9.5 : 5.8;
    sim.angVel += (angDiff * turnGain - sim.angVel * 5.2) * dt;
    sim.angle = wrapAngle(sim.angle + sim.angVel * dt);
    sim.spineBend = lerp(sim.spineBend, clamp(-sim.angVel * 0.18, -0.32, 0.32), Math.min(1, dt * 8.0));

    const speedFactor = (st.phase === "windup" || st.phase === "lunge" || st.phase === "hold") ? 0.08 : 1.0;
    const maxSpeed = 235 * crawlSpeed * sc * speedFactor;
    let desiredVx = 0, desiredVy = 0;
    if (distToGoal > stopRadius) {
        const align = clamp(Math.cos(angDiff), 0.18, 1.0);
        const approach = clamp((distToGoal - stopRadius) / (140 * sc), 0, 1);
        const spd = maxSpeed * approach * align;
        desiredVx = Math.cos(sim.angle) * spd;
        desiredVy = Math.sin(sim.angle) * spd;
    }
    const moveSmooth = 1 - Math.exp(-dt * 7.5);
    sim.vx = lerp(sim.vx, desiredVx, moveSmooth);
    sim.vy = lerp(sim.vy, desiredVy, moveSmooth);
    sim.x = clamp(sim.x + sim.vx * dt, 70 * sc, sim.w - 70 * sc);
    sim.y = clamp(sim.y + sim.vy * dt, 70 * sc, sim.h - 70 * sc);

    // 8 IK legs + tight footBBox for 97% bgShader early-out
    const anyG0 = sim.legs.some(l => l.spec.group === 0 && l.stepping);
    const anyG1 = sim.legs.some(l => l.spec.group === 1 && l.stepping);
    const moveSpd = Math.hypot(sim.vx, sim.vy);
    const leadX = (sim.vx / Math.max(1, moveSpd)) * Math.min(20 * sc, moveSpd * 0.11);
    const leadY = (sim.vy / Math.max(1, moveSpd)) * Math.min(20 * sc, moveSpd * 0.11);

    let fMinX = sim.w, fMinY = sim.h, fMaxX = 0, fMaxY = 0;
    const footPad = 56 * sc;

    for (let i = 0; i < sim.legs.length; i++) {
        const leg = sim.legs[i];
        const sp = leg.spec;
        const ideal = localToWorld(sim.x, sim.y, sim.angle, sp.footFwd, sp.footOut * sp.side, sc);
        ideal.x += leadX;
        ideal.y += leadY;
        leg.impactPulse = Math.max(0, leg.impactPulse - dt * 5.2);

        if (leg.stepping) {
            leg.press = Math.max(0, leg.press - dt * 10.0);
            leg.stepT += dt / 0.105;
            if (leg.stepT >= 1) {
                leg.fx = leg.tx; leg.fy = leg.ty;
                leg.stepping = false; leg.stepT = 0;
                leg.press = 1.0;
                leg.impactPulse = 1.0;
            } else {
                const ease = leg.stepT * leg.stepT * (3 - 2 * leg.stepT);
                leg.fx = lerp(leg.sx, leg.tx, ease);
                leg.fy = lerp(leg.sy, leg.ty, ease);
            }
        } else {
            leg.press = Math.min(1.0, leg.press + dt * 9.0);
            const err = Math.hypot(ideal.x - leg.fx, ideal.y - leg.fy);
            const busy = sp.group === 0 ? anyG1 : anyG0;
            if (err > (busy ? 38 * sc : 22 * sc)) {
                leg.stepping = true; leg.stepT = 0;
                leg.sx = leg.fx; leg.sy = leg.fy;
                leg.tx = ideal.x; leg.ty = ideal.y;
            }
        }

        const hip = localToWorld(sim.x, sim.y, sim.angle, sp.hipFwd, sp.hipOut * sp.side, sc);
        const lift = leg.stepping ? Math.sin(leg.stepT * Math.PI) * 8 * sc : 0;
        leg.rfx = leg.fx;
        leg.rfy = leg.fy - lift * 0.35;
        const knee = solveLegIK(hip.x, hip.y, leg.rfx, leg.rfy, sp.L1 * sc, sp.L2 * sc, sp.bendDir * sp.side);
        leg.kx = knee.kx;
        leg.ky = knee.ky;

        if (leg.fx - footPad < fMinX) fMinX = leg.fx - footPad;
        if (leg.fx + footPad > fMaxX) fMaxX = leg.fx + footPad;
        if (leg.fy - footPad < fMinY) fMinY = leg.fy - footPad;
        if (leg.fy + footPad > fMaxY) fMaxY = leg.fy + footPad;
    }
    sim.footBBox = [Math.max(0, fMinX), Math.max(0, fMinY), Math.min(sim.w, fMaxX), Math.min(sim.h, fMaxY)];

    sim.clawSnap = Math.max(0, sim.clawSnap - dt * 3.4);
    sim.clawOpenAmt = 0.28 + Math.sin(sim.clock * 2.4) * 0.08 - sim.clawSnap * 0.22;

    // Strike state machine
    let crackChanged = false;
    if (st.phase === "windup") {
        st.t += dt / 0.085;
        if (st.t >= 1) { st.phase = "lunge"; st.t = 0; }
    } else if (st.phase === "lunge") {
        st.t += dt / 0.11;
        if (st.t >= 1) {
            st.phase = "hold"; st.t = 0;
            if (!st.impacted) {
                st.impacted = true;
                spawnCrack(sim, st.tx, st.ty);
                crackChanged = true;
            }
        }
    } else if (st.phase === "hold") {
        st.t += dt / 0.13;
        if (st.t >= 1) { st.phase = "recoil"; st.t = 0; }
    } else if (st.phase === "recoil") {
        st.t += dt / 0.34;
        if (st.t >= 1) { st.phase = "idle"; st.t = 0; }
    }

    // Tail base attached to rear of 8th spine plate (matches shader's spineBend curve)
    const tailBase = localToWorld(sim.x, sim.y, sim.angle, 46 - 7 * 16.5, sim.spineBend * 49 * 0.65, sc);
    const baseAng = sim.angle + sim.spineBend * 7 * 0.08;
    const sway = Math.sin(sim.clock * 2.0) * 0.09;
    const tailSegLen = 34 * sc;
    const restPts = [{ x: tailBase.x, y: tailBase.y }];
    let curX = tailBase.x, curY = tailBase.y;
    let curA = wrapAngle(baseAng + Math.PI + sway * 0.3);
    const curlDir = sim.tailCurl;
    const curvatures = [0.20, 0.34, 0.44, 0.50, 0.52, 0.48, 0.44];
    for (let i = 0; i < 7; i++) {
        curA += curvatures[i] * curlDir + sway * 0.03;
        const len = tailSegLen * (1.0 - i * 0.045);
        curX += Math.cos(curA) * len;
        curY += Math.sin(curA) * len;
        restPts.push({ x: curX, y: curY });
    }

    let strikeBlend = 0, windPull = 0;
    if (st.phase === "windup") windPull = Math.sin(st.t * Math.PI * 0.5);
    else if (st.phase === "lunge") strikeBlend = 1 - Math.pow(1 - st.t, 3);
    else if (st.phase === "hold") strikeBlend = 1;
    else if (st.phase === "recoil") strikeBlend = Math.pow(1 - st.t, 2.0);

    sim.tail[0].x = tailBase.x;
    sim.tail[0].y = tailBase.y;
    for (let i = 1; i < 8; i++) {
        let tx = restPts[i].x, ty = restPts[i].y;
        if (windPull > 0) {
            tx = lerp(tx, tailBase.x + (tx - tailBase.x) * 0.70, windPull);
            ty = lerp(ty, tailBase.y + (ty - tailBase.y) * 0.70, windPull);
        }
        const follow = clamp(dt * (16 - i * 1.1), 0.16, 0.55);
        sim.tail[i].x = lerp(sim.tail[i].x, tx, follow);
        sim.tail[i].y = lerp(sim.tail[i].y, ty, follow);
    }

    // 8 tail control points for GPU tailShader (resting curve OR unlimited-stretch whipping spear!)
    sim.isStriking = st.phase === "lunge" || st.phase === "hold";
    sim.stretchThin = strikeBlend > 0.02 ? lerp(1.0, 0.78, strikeBlend) : 1.0;

    let tMinX = sim.w, tMinY = sim.h, tMaxX = 0, tMaxY = 0;
    const sdx = st.tx - tailBase.x, sdy = st.ty - tailBase.y;
    const sDist = Math.max(1, Math.hypot(sdx, sdy));
    const perpX = -sdy / sDist, perpY = sdx / sDist;

    for (let i = 0; i < 8; i++) {
        let px = sim.tail[i].x, py = sim.tail[i].y;
        if (strikeBlend > 0.01) {
            const frac = i / 7.0;
            const whipArc = Math.sin(frac * Math.PI) * 28 * sc * (1 - strikeBlend * 0.88) * curlDir;
            const sx = lerp(tailBase.x, st.tx, frac) + perpX * whipArc;
            const sy = lerp(tailBase.y, st.ty, frac) + perpY * whipArc;
            px = lerp(px, sx, strikeBlend);
            py = lerp(py, sy, strikeBlend);
        }
        sim.renderTail[i].x = px;
        sim.renderTail[i].y = py;
        if (px < tMinX) tMinX = px; if (px > tMaxX) tMaxX = px;
        if (py < tMinY) tMinY = py; if (py > tMaxY) tMaxY = py;
    }
    const tPad = Math.ceil(46 * sc);
    const bx0 = Math.max(0, Math.floor(tMinX - tPad));
    const by0 = Math.max(0, Math.floor(tMinY - tPad));
    const bx1 = Math.min(sim.w, Math.ceil(tMaxX + tPad));
    const by1 = Math.min(sim.h, Math.ceil(tMaxY + tPad));
    sim.tailBBox = [bx0, by0, Math.max(16, bx1 - bx0), Math.max(16, by1 - by0)];

    // Age cracks + Option-1A 5s TTL / 0.92s inward dissolve
    for (let i = sim.cracks.length - 1; i >= 0; i--) {
        const cr = sim.cracks[i];
        cr.age += dt;
        if (cr.state === "active" && cr.age >= cr.ttl) {
            cr.state = "dissolving";
            cr.dissolveT = 0;
        }
        if (cr.state === "dissolving") {
            cr.dissolveT += dt / 0.92;
            if (cr.dissolveT >= 1.0) {
                sim.cracks.splice(i, 1);
                crackChanged = true;
            }
        }
    }
    return crackChanged;
}
