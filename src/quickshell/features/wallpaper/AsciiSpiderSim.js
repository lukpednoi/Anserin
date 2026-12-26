.pragma library

// Ultra-light pure-JS kinematics for AsciiSpiderWallpaper (0 Canvas, 0 fillText, <0.06 ms/frame!).
// Computes full-screen orb-web patrol waypoints, 1..3 spiders with outward-arching 8-leg IK,
// Natural Staggered Scurry (1A) gait + turn prediction + 3D radial knee-lift + idle feelers,
// stationary 4-front-leg cocoon wrapping choreography, 5-second code-capture cocoons, and scrolling bitten-out code voids.

const MAX_ACTIVE_COCOONS = 4;
const COCOON_TTL_SEC = 5.0;
const WRAP_DURATION_SEC = 1.25;
const HOLE_HEAL_DELAY_SEC = 3.2;
const WEB_RINGS = 15;
const RING_FRACS = [
    0.062, 0.114, 0.170, 0.230, 0.295,
    0.364, 0.436, 0.512, 0.590, 0.672,
    0.755, 0.840, 0.925, 1.010, 1.095
];

// Anatomically verified outward-arching arachnid knees:
// Pair I & II: bendDir = +1 (outward-forward), Pair III & IV: bendDir = -1 (outward-back framing abdomen)
const LEG_SPECS = [
    { side: -1, pair: 0, hipFwd: 20, hipOut: 11, footFwd:  96, footOut:  56, L1: 48, L2: 53, bendDir:  1, group: 0, ripple: 0.00 },
    { side:  1, pair: 0, hipFwd: 20, hipOut: 11, footFwd:  96, footOut:  56, L1: 48, L2: 53, bendDir:  1, group: 1, ripple: 0.00 },
    { side: -1, pair: 1, hipFwd: 15, hipOut: 14, footFwd:  56, footOut: 100, L1: 49, L2: 54, bendDir:  1, group: 1, ripple: 0.25 },
    { side:  1, pair: 1, hipFwd: 15, hipOut: 14, footFwd:  56, footOut: 100, L1: 49, L2: 54, bendDir:  1, group: 0, ripple: 0.25 },
    { side: -1, pair: 2, hipFwd:  8, hipOut: 14, footFwd: -20, footOut:  94, L1: 44, L2: 49, bendDir: -1, group: 0, ripple: 0.50 },
    { side:  1, pair: 2, hipFwd:  8, hipOut: 14, footFwd: -20, footOut:  94, L1: 44, L2: 49, bendDir: -1, group: 1, ripple: 0.50 },
    { side: -1, pair: 3, hipFwd:  3, hipOut: 11, footFwd: -92, footOut:  64, L1: 54, L2: 66, bendDir: -1, group: 1, ripple: 0.75 },
    { side:  1, pair: 3, hipFwd:  3, hipOut: 11, footFwd: -92, footOut:  64, L1: 54, L2: 66, bendDir: -1, group: 0, ripple: 0.75 }
];

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }
function lerp(a, b, t) { return a + (b - a) * t; }
function wrapAngle(a) {
    while (a > Math.PI) a -= Math.PI * 2;
    while (a < -Math.PI) a += Math.PI * 2;
    return a;
}

function hash12(x, y) {
    let px = (x * 123.34) % 1; if (px < 0) px += 1;
    let py = (y * 456.21) % 1; if (py < 0) py += 1;
    const d = px * (px + 45.32) + py * (py + 45.32);
    px += d; py += d;
    let r = (px * py) % 1;
    return r < 0 ? r + 1 : r;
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
    return [(r + m), (g + m), (b + m)];
}

function getBaseScale(w, h) {
    return clamp(Math.min(Math.max(1, w), Math.max(1, h)) / 820, 0.72, 1.42);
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
    const dist = Math.max(4, Math.min(L1 + L2 - 0.8, Math.hypot(dx, dy)));
    const baseAng = Math.atan2(dy, dx);
    const cosA = clamp((L1 * L1 + dist * dist - L2 * L2) / (2 * L1 * dist), -1, 1);
    const kneeAng = baseAng + bendSign * Math.acos(cosA);
    return { kx: hx + Math.cos(kneeAng) * L1, ky: hy + Math.sin(kneeAng) * L1 };
}

function colSpeedForX(x, w) {
    const u = clamp(x / Math.max(1, w), 0, 0.9999);
    const colIdx = Math.floor(u * 5.0);
    return (6.5 + (colIdx % 3) * 1.8) * ((colIdx % 2) < 0.5 ? 1.0 : -0.85);
}

function createSim() {
    return {
        initialized: false,
        w: 1920,
        h: 1080,
        clock: 0,
        scrollClock: 0,
        hue: 350,
        sat: 100,
        spokes: 16,
        nextBundleId: 1,
        pointer: { x: 960, y: 540, inside: false, movedAt: -10 },
        waypoints: [],
        spiders: [],
        bundles: [],
        holes: [],
        footBBox: [0, 0, 0, 0]
    };
}

function rebuildWaypoints(sim, spokes) {
    sim.spokes = clamp(Math.round(Number(spokes) || 16), 12, 20);
    const cx = sim.w * 0.5;
    const cy = sim.h * 0.5;
    const webR = Math.hypot(cx, cy) * 1.06;
    const stepAng = (Math.PI * 2) / sim.spokes;
    const pad = 54;
    const pts = [{ x: cx, y: cy }];

    for (let s = 0; s < sim.spokes; s++) {
        const jitter = (hash12(s + 17, sim.spokes * 7) - 0.5) * stepAng * 0.14;
        const ang = -Math.PI * 0.5 + s * stepAng + jitter;
        const ca = Math.cos(ang), sa = Math.sin(ang);
        const scS = 0.96 + 0.08 * hash12(s * 3 + 5, 19);
        for (let r = 0; r < WEB_RINGS; r++) {
            const dist = webR * RING_FRACS[r] * scS;
            const x = cx + ca * dist;
            const y = cy + sa * dist;
            if (x >= pad && x <= sim.w - pad && y >= pad && y <= sim.h - pad) {
                pts.push({ x: x, y: y });
            }
        }
    }
    sim.waypoints = pts;
}

function _createSpider(sim, idx, scaleMul) {
    const sizeMul = idx === 0 ? 1.0 : (idx === 1 ? 0.72 : 0.64);
    const sc = getScale(sim.w, sim.h, scaleMul) * sizeMul;
    const pts = sim.waypoints;
    const startIdx = pts.length > 1
        ? Math.floor(((idx * 0.37 + 0.18) % 1) * pts.length)
        : 0;
    const p = pts[startIdx] || { x: sim.w * 0.5, y: sim.h * 0.5 };
    const startAng = Math.atan2(sim.h * 0.5 - p.y, sim.w * 0.5 - p.x) + (idx === 0 ? 0.25 : -0.4);

    const sp = {
        id: idx,
        sizeMul: sizeMul,
        x: p.x,
        y: p.y,
        vx: 0,
        vy: 0,
        angle: startAng,
        angVel: 0,
        bodyLean: 0,
        fangTwitch: 0,
        mode: "patrol",
        targetBundleId: -1,
        wrapAnchorX: 0,
        wrapAnchorY: 0,
        wrapAngle: 0,
        wrapClock: 0,
        patrolWait: 0.30 + idx * 0.55,
        goalX: p.x,
        goalY: p.y,
        legs: []
    };

    sp.legs = LEG_SPECS.map(spec => {
        const hip = localToWorld(sp.x, sp.y, sp.angle, spec.hipFwd, spec.hipOut * spec.side, sc);
        const foot = localToWorld(sp.x, sp.y, sp.angle, spec.footFwd, spec.footOut * spec.side, sc);
        const knee = solveLegIK(hip.x, hip.y, foot.x, foot.y, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
        return {
            spec: spec,
            fx: foot.x, fy: foot.y,
            rfx: foot.x, rfy: foot.y,
            kx: knee.kx, ky: knee.ky,
            sx: foot.x, sy: foot.y,
            tx: foot.x, ty: foot.y,
            stepping: false, stepT: 0,
            stepDur: 0.09,
            cooldown: spec.ripple * 0.04,
            press: 1.0, impactPulse: 0.0
        };
    });
    return sp;
}

function _pickNextPatrol(sim, sp) {
    const pts = sim.waypoints;
    if (!pts || pts.length === 0) return;
    const wantLong = Math.random() < 0.42;
    let best = pts[Math.floor(Math.random() * pts.length)];
    for (let tries = 0; tries < 10; tries++) {
        const cand = pts[Math.floor(Math.random() * pts.length)];
        const d = Math.hypot(cand.x - sp.x, cand.y - sp.y);
        if (wantLong ? (d > 240 && d < Math.max(sim.w, sim.h) * 0.72) : (d > 110 && d < 360)) {
            best = cand;
            break;
        }
    }
    sp.goalX = best.x;
    sp.goalY = best.y;
    sp.patrolWait = Math.random() < 0.36 ? (0.45 + Math.random() * 1.1) : 0.08;
}

function syncSpiderCount(sim, count, scaleMul) {
    const target = clamp(Math.round(Number(count) || 1), 1, 3);
    while (sim.spiders.length < target) {
        const sp = _createSpider(sim, sim.spiders.length, scaleMul);
        _pickNextPatrol(sim, sp);
        sim.spiders.push(sp);
    }
    if (sim.spiders.length > target) {
        for (let i = target; i < sim.spiders.length; i++) {
            const rem = sim.spiders[i];
            if (rem.targetBundleId !== -1) {
                for (let b = 0; b < sim.bundles.length; b++) {
                    const bd = sim.bundles[b];
                    if (bd.id === rem.targetBundleId && bd.claimedBy === rem.id) {
                        bd.claimedBy = -1;
                        if (bd.state === "wrapping") bd.state = "snagged";
                    }
                }
            }
        }
        sim.spiders.length = target;
    }
}

function initSim(sim, w, h, cfg) {
    sim.w = Math.max(64, w);
    sim.h = Math.max(64, h);
    rebuildWaypoints(sim, cfg ? cfg.webSpokes : 16);
    sim.spiders = [];
    syncSpiderCount(sim, cfg ? cfg.spiderCount : 1, cfg ? cfg.scale : 1.0);
    if (sim.spiders.length > 0) {
        sim.spiders[0].patrolWait = 0.05;
        _pickNextPatrol(sim, sim.spiders[0]);
    }
    sim.initialized = true;
}

function spawnCodeCapture(sim, clickX, clickY) {
    if (!sim || !sim.initialized) return;
    const px = clamp(clickX, 46, sim.w - 46);
    const py = clamp(clickY, 46, sim.h - 46);
    const baseSc = getBaseScale(sim.w, sim.h);
    const seed = Math.random() * 50;
    const spd = colSpeedForX(px, sim.w);

    const hole = {
        id: sim.nextBundleId,
        x: px,
        baseY: py,
        y: py,
        colSpeed: spd,
        spawnScrollClock: sim.scrollClock,
        rx: 60 * baseSc,
        ry: 36 * baseSc,
        openT: 0.0,
        cocoonGone: false,
        healTimer: 0.0,
        healT: 0.0,
        seed: seed
    };
    sim.holes.push(hole);
    while (sim.holes.length > 4) sim.holes.shift();

    const bundle = {
        id: sim.nextBundleId++,
        x: px,
        y: py,
        hole: hole,
        seed: seed,
        captureScrollTime: sim.scrollClock,
        state: "snagged", // "snagged" | "wrapping" | "cocoon" | "dissolving"
        age: 0,
        wrapProgress: 0,
        ttl: COCOON_TTL_SEC,
        dissolveT: 0,
        claimedBy: -1,
        wrappingSpiderIdx: -1
    };
    sim.bundles.push(bundle);

    const activeCocoons = sim.bundles.filter(b => b.state === "cocoon");
    while (activeCocoons.length > MAX_ACTIVE_COCOONS) {
        const old = activeCocoons.shift();
        old.state = "dissolving";
        old.dissolveT = 0;
        if (old.hole) old.hole.cocoonGone = true;
    }
    const snagged = sim.bundles.filter(b => b.state === "snagged");
    while (snagged.length > 3) {
        const oldS = snagged.shift();
        oldS.state = "dissolving";
        oldS.dissolveT = 0;
        if (oldS.hole) oldS.hole.cocoonGone = true;
    }
    while (sim.bundles.length > 4) sim.bundles.shift();
}

function clearAllCocoons(sim) {
    if (!sim) return;
    for (let i = 0; i < sim.bundles.length; i++) {
        if (sim.bundles[i].state !== "dissolving") {
            sim.bundles[i].state = "dissolving";
            sim.bundles[i].dissolveT = 0;
        }
        if (sim.bundles[i].hole) sim.bundles[i].hole.cocoonGone = true;
    }
}

function updateSim(sim, dt, cfg, presetHue, presetSat) {
    sim.clock += dt;
    const codeScroll = cfg.codeScroll !== false;
    if (codeScroll) sim.scrollClock += dt;

    if (cfg.colorCycle) {
        sim.hue = (sim.hue + dt * 24) % 360;
        sim.sat = 100;
    } else {
        sim.hue = presetHue;
        sim.sat = presetSat;
    }

    const wantSpokes = clamp(Math.round(Number(cfg.webSpokes) || 16), 12, 20);
    if (wantSpokes !== sim.spokes) rebuildWaypoints(sim, wantSpokes);

    const wantCount = clamp(Math.round(Number(cfg.spiderCount) || 1), 1, 3);
    if (wantCount !== sim.spiders.length) syncSpiderCount(sim, wantCount, cfg.scale);

    // 1. Update bundles & scrolling bitten-out code voids
    for (let i = sim.bundles.length - 1; i >= 0; i--) {
        const b = sim.bundles[i];
        b.age += dt;
        if (b.state === "snagged") {
            if (b.hole) b.hole.openT = Math.min(0.28, b.hole.openT + dt * 0.9);
        } else if (b.state === "wrapping") {
            if (b.hole) b.hole.openT = Math.max(b.hole.openT, clamp(b.wrapProgress * 1.15, 0, 1));
        } else if (b.state === "cocoon") {
            if (b.hole) b.hole.openT = 1.0;
            if (b.age >= b.ttl) {
                b.state = "dissolving";
                b.dissolveT = 0;
                if (b.hole) b.hole.cocoonGone = true;
            }
        } else if (b.state === "dissolving") {
            b.dissolveT += dt * 1.65;
            if (b.dissolveT >= 1.0) {
                if (b.hole) b.hole.cocoonGone = true;
                sim.bundles.splice(i, 1);
            }
        }
    }

    for (let i = sim.holes.length - 1; i >= 0; i--) {
        const h = sim.holes[i];
        // Scroll hole in lockstep with its column in ascii-code-tile.png (tileH = 1088)
        const dScroll = (sim.scrollClock - h.spawnScrollClock) * h.colSpeed;
        let sy = (h.baseY - dScroll) % 1088.0;
        if (sy < -h.ry - 24) sy += 1088.0;
        if (sy > sim.h + h.ry + 24 && sy - 1088.0 > -h.ry - 24) sy -= 1088.0;
        h.y = sy;

        if (h.cocoonGone) {
            h.healTimer += dt;
            if (h.healTimer >= HOLE_HEAL_DELAY_SEC) {
                h.healT += dt * 0.55;
                if (h.healT >= 1.0) sim.holes.splice(i, 1);
            }
        }
    }

    // 2. Assign unclaimed snagged bundles to nearest available spider
    for (let bIdx = 0; bIdx < sim.bundles.length; bIdx++) {
        const bd = sim.bundles[bIdx];
        if (bd.state !== "snagged" || bd.claimedBy !== -1) continue;
        let bestSp = null, bestD = 1e9;
        for (let i = 0; i < sim.spiders.length; i++) {
            const sp = sim.spiders[i];
            if (sp.mode === "hunt" || sp.mode === "wrap") continue;
            const d = Math.hypot(bd.x - sp.x, bd.y - sp.y);
            if (d < bestD) { bestD = d; bestSp = sp; }
        }
        if (bestSp) {
            bd.claimedBy = bestSp.id;
            bestSp.mode = "hunt";
            bestSp.targetBundleId = bd.id;
        }
    }

    // 3. Update spider locomotion + outward-arching IK legs
    const baseSc = getScale(sim.w, sim.h, cfg.scale);
    const crawlMul = Number(cfg.crawlSpeed) || 1.0;
    const idleSec = sim.clock - sim.pointer.movedAt;
    const pointerActive = sim.pointer.inside && idleSec < 4.5;

    for (let sIdx = 0; sIdx < sim.spiders.length; sIdx++) {
        const sp = sim.spiders[sIdx];
        const sc = baseSc * sp.sizeMul;
        sp.fangTwitch = Math.max(0, sp.fangTwitch - dt * 2.5);

        let goalX = sp.goalX;
        let goalY = sp.goalY;
        let speedBoost = 1.0;
        let stopR = 14 * sc;
        let activeBundle = null;

        if (sp.mode === "hunt" || sp.mode === "wrap") {
            let bd = null;
            for (let b = 0; b < sim.bundles.length; b++) {
                if (sim.bundles[b].id === sp.targetBundleId) { bd = sim.bundles[b]; break; }
            }
            if (!bd || bd.state === "cocoon" || bd.state === "dissolving") {
                sp.mode = "patrol";
                sp.targetBundleId = -1;
                _pickNextPatrol(sim, sp);
            } else if (sp.mode === "hunt") {
                goalX = bd.x;
                goalY = bd.y;
                speedBoost = 1.95;
                stopR = 10 * sc;
                sp.fangTwitch = 0.65;
                if (Math.hypot(bd.x - sp.x, bd.y - sp.y) < 88 * sc) {
                    sp.mode = "wrap";
                    bd.state = "wrapping";
                    bd.wrappingSpiderIdx = sIdx;
                    sp.wrapClock = 0;
                    const approachAng = Math.atan2(bd.y - sp.y, bd.x - sp.x);
                    sp.wrapAngle = approachAng;
                    sp.wrapAnchorX = clamp(bd.x - Math.cos(approachAng) * (76 * sc), 52 * sc, sim.w - 52 * sc);
                    sp.wrapAnchorY = clamp(bd.y - Math.sin(approachAng) * (76 * sc), 52 * sc, sim.h - 52 * sc);
                    sp.vx = 0;
                    sp.vy = 0;
                    activeBundle = bd;
                }
            } else if (sp.mode === "wrap") {
                activeBundle = bd;
                bd.wrappingSpiderIdx = sIdx;
                sp.wrapClock += dt;
                bd.wrapProgress = Math.min(1.0, bd.wrapProgress + dt / WRAP_DURATION_SEC);
                sp.fangTwitch = 1.0;

                const pulse = Math.sin(sp.wrapClock * 20) * 1.4 * sc;
                sp.x = lerp(sp.x, sp.wrapAnchorX + Math.cos(sp.wrapAngle) * pulse, Math.min(1, dt * 14));
                sp.y = lerp(sp.y, sp.wrapAnchorY + Math.sin(sp.wrapAngle) * pulse, Math.min(1, dt * 14));
                sp.vx = 0;
                sp.vy = 0;

                const targetAng = Math.atan2(bd.y - sp.y, bd.x - sp.x) + Math.sin(sp.wrapClock * 16) * 0.045;
                sp.angle = wrapAngle(sp.angle + wrapAngle(targetAng - sp.angle) * Math.min(1, dt * 16));
                sp.angVel = 0;
                sp.bodyLean = Math.sin(sp.wrapClock * 16) * 0.09;

                if (bd.wrapProgress >= 1.0) {
                    bd.state = "cocoon";
                    bd.age = 0;
                    bd.claimedBy = -1;
                    bd.wrappingSpiderIdx = -1;
                    const cocoons = sim.bundles.filter(b => b.state === "cocoon");
                    while (cocoons.length > MAX_ACTIVE_COCOONS) {
                        const old = cocoons.shift();
                        old.state = "dissolving";
                        old.dissolveT = 0;
                        if (old.hole) old.hole.cocoonGone = true;
                    }
                    sp.mode = "patrol";
                    sp.targetBundleId = -1;
                    _pickNextPatrol(sim, sp);
                    activeBundle = null;
                }
            }
        } else if (pointerActive && sIdx === 0) {
            sp.mode = "lured";
            goalX = clamp(sim.pointer.x, 54 * sc, sim.w - 54 * sc);
            goalY = clamp(sim.pointer.y, 54 * sc, sim.h - 54 * sc);
            speedBoost = 1.28;
            stopR = 64 * sc;
        } else {
            sp.mode = "patrol";
            goalX = sp.goalX;
            goalY = sp.goalY;
            if (Math.hypot(goalX - sp.x, goalY - sp.y) < 26 * sc) {
                sp.patrolWait -= dt;
                if (sp.patrolWait <= 0) {
                    _pickNextPatrol(sim, sp);
                    goalX = sp.goalX;
                    goalY = sp.goalY;
                }
            }
        }

        if (sp.mode !== "wrap") {
            if (sim.spiders.length > 1) {
                for (let o = 0; o < sim.spiders.length; o++) {
                    if (o === sIdx) continue;
                    const other = sim.spiders[o];
                    const sdx = sp.x - other.x, sdy = sp.y - other.y;
                    const sd = Math.hypot(sdx, sdy);
                    const minSep = 115 * sc;
                    if (sd > 1 && sd < minSep) {
                        const push = (minSep - sd) * 0.85;
                        goalX += (sdx / sd) * push;
                        goalY += (sdy / sd) * push;
                    }
                }
            }

            const dx = goalX - sp.x;
            const dy = goalY - sp.y;
            const dist = Math.hypot(dx, dy);
            let desiredAng = sp.angle;
            if (dist > 6) desiredAng = Math.atan2(dy, dx);

            const angDiff = wrapAngle(desiredAng - sp.angle);
            const turnGain = sp.mode === "hunt" ? 12.0 : 8.0;
            sp.angVel += (angDiff * turnGain - sp.angVel * 6.0) * dt;
            sp.angle = wrapAngle(sp.angle + sp.angVel * dt);
            sp.bodyLean = lerp(sp.bodyLean, clamp(-sp.angVel * 0.14, -0.26, 0.26), Math.min(1, dt * 8.5));

            const maxSpeed = 265 * crawlMul * speedBoost * sc;
            let desiredVx = 0, desiredVy = 0;
            if (dist > stopR) {
                const align = clamp(Math.cos(angDiff), 0.22, 1.0);
                const approach = clamp((dist - stopR) / (95 * sc), 0, 1);
                const spd = maxSpeed * approach * align;
                desiredVx = Math.cos(sp.angle) * spd;
                desiredVy = Math.sin(sp.angle) * spd;
            }

            const moveSmooth = 1 - Math.exp(-dt * 9.0);
            sp.vx = lerp(sp.vx, desiredVx, moveSmooth);
            sp.vy = lerp(sp.vy, desiredVy, moveSmooth);
            sp.x = clamp(sp.x + sp.vx * dt, 48 * sc, sim.w - 48 * sc);
            sp.y = clamp(sp.y + sp.vy * dt, 48 * sc, sim.h - 48 * sc);
        }

        const moveSpd = Math.hypot(sp.vx, sp.vy);

        if (sp.mode === "wrap" && activeBundle) {
            const bx = activeBundle.x;
            const by = activeBundle.y;
            const perpX = -Math.sin(sp.angle);
            const perpY =  Math.cos(sp.angle);
            const fwdX  =  Math.cos(sp.angle);
            const fwdY  =  Math.sin(sp.angle);
            const wT = sp.wrapClock;
            const entryBlend = clamp(wT / 0.16, 0.15, 1.0);
            const followRate = Math.min(1, dt * lerp(12, 22, entryBlend));

            for (let i = 0; i < sp.legs.length; i++) {
                const leg = sp.legs[i];
                const spec = leg.spec;
                const hip = localToWorld(sp.x, sp.y, sp.angle, spec.hipFwd, spec.hipOut * spec.side, sc);
                leg.stepping = false;
                leg.impactPulse = Math.max(0, leg.impactPulse - dt * 5.0);

                if (spec.pair === 0) {
                    const phase = wT * 13.5 + (spec.side < 0 ? 0 : Math.PI);
                    const openS = Math.sin(phase);
                    const reachC = Math.cos(phase);
                    const sideOff = spec.side * (20 + openS * 16) * sc;
                    const fwdOff  = (8 + reachC * 18) * sc;
                    const tx = bx + fwdX * fwdOff + perpX * sideOff;
                    const ty = by + fwdY * fwdOff + perpY * sideOff;
                    leg.fx = lerp(leg.fx, tx, followRate);
                    leg.fy = lerp(leg.fy, ty, followRate);
                    const lift = Math.max(0, -openS) * 5.5 * sc;
                    const rdx = leg.fx - hip.x, rdy = leg.fy - hip.y;
                    const rLen = Math.max(1, Math.hypot(rdx, rdy));
                    leg.rfx = leg.fx - (rdx / rLen) * lift;
                    leg.rfy = leg.fy - (rdy / rLen) * lift;
                    leg.press = 0.20;
                    const knee = solveLegIK(hip.x, hip.y, leg.rfx, leg.rfy, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
                    leg.kx = knee.kx; leg.ky = knee.ky;
                } else if (spec.pair === 1) {
                    const phase = wT * 13.5 + (spec.side < 0 ? Math.PI * 0.5 : Math.PI * 1.5);
                    const cradle = Math.sin(phase);
                    const spinC  = Math.cos(phase);
                    const sideOff = spec.side * (28 + cradle * 12) * sc;
                    const fwdOff  = (-12 + spinC * 13) * sc;
                    const tx = bx + fwdX * fwdOff + perpX * sideOff;
                    const ty = by + fwdY * fwdOff + perpY * sideOff;
                    leg.fx = lerp(leg.fx, tx, followRate * 0.92);
                    leg.fy = lerp(leg.fy, ty, followRate * 0.92);
                    const lift = Math.max(0, -cradle) * 4.0 * sc;
                    const rdx = leg.fx - hip.x, rdy = leg.fy - hip.y;
                    const rLen = Math.max(1, Math.hypot(rdx, rdy));
                    leg.rfx = leg.fx - (rdx / rLen) * lift;
                    leg.rfy = leg.fy - (rdy / rLen) * lift;
                    leg.press = 0.30;
                    const knee = solveLegIK(hip.x, hip.y, leg.rfx, leg.rfy, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
                    leg.kx = knee.kx; leg.ky = knee.ky;
                } else {
                    const braced = localToWorld(sp.x, sp.y, sp.angle, spec.footFwd - 4, spec.footOut * spec.side * 1.05, sc);
                    leg.fx = lerp(leg.fx, braced.x, Math.min(1, dt * 8.5));
                    leg.fy = lerp(leg.fy, braced.y, Math.min(1, dt * 8.5));
                    leg.rfx = leg.fx; leg.rfy = leg.fy;
                    leg.press = 1.0;
                    const knee = solveLegIK(hip.x, hip.y, leg.rfx, leg.rfy, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
                    leg.kx = knee.kx; leg.ky = knee.ky;
                }
            }
        } else {
            let g0Stepping = 0, g1Stepping = 0;
            let g0MinT = 1.0, g1MinT = 1.0;
            for (let i = 0; i < sp.legs.length; i++) {
                const l = sp.legs[i];
                if (l.stepping) {
                    if (l.spec.group === 0) { g0Stepping++; if (l.stepT < g0MinT) g0MinT = l.stepT; }
                    else                    { g1Stepping++; if (l.stepT < g1MinT) g1MinT = l.stepT; }
                }
            }

            const turnMag = Math.abs(sp.angVel);
            const speedNorm = clamp((moveSpd / Math.max(1, 210 * sc)) + turnMag * 0.28, 0, 2.2);
            const baseStepDur = clamp(0.118 / Math.max(0.75, crawlMul * (0.85 + speedNorm * 0.65)), 0.056, 0.142);
            const predT = clamp(baseStepDur * 0.85, 0.045, 0.11);
            const predX = sp.x + sp.vx * predT;
            const predY = sp.y + sp.vy * predT;
            const predAng = wrapAngle(sp.angle + sp.angVel * (predT * 1.15));
            const isIdle = moveSpd < 12 * sc && turnMag < 0.25;

            for (let i = 0; i < sp.legs.length; i++) {
                const leg = sp.legs[i];
                const spec = leg.spec;
                leg.cooldown = Math.max(0, leg.cooldown - dt);
                leg.impactPulse = Math.max(0, leg.impactPulse - dt * 5.2);

                const restIdeal = localToWorld(sp.x, sp.y, sp.angle, spec.footFwd, spec.footOut * spec.side, sc);
                const predIdeal = localToWorld(predX, predY, predAng, spec.footFwd, spec.footOut * spec.side, sc);

                let idleOffX = 0, idleOffY = 0;
                if (isIdle && spec.pair === 0) {
                    const tap = Math.sin(sim.clock * 2.4 + spec.side * 1.5 + sp.id);
                    const fwdTap = Math.cos(sim.clock * 2.4 + spec.side * 1.5 + sp.id);
                    idleOffX = (Math.cos(sp.angle) * fwdTap * 3.8 - Math.sin(sp.angle) * spec.side * tap * 2.8) * sc;
                    idleOffY = (Math.sin(sp.angle) * fwdTap * 3.8 + Math.cos(sp.angle) * spec.side * tap * 2.8) * sc;
                }

                if (leg.stepping) {
                    leg.press = Math.max(0, leg.press - dt * 13.0);
                    leg.stepT += dt / Math.max(0.045, leg.stepDur);
                    if (leg.stepT >= 1.0) {
                        leg.fx = leg.tx; leg.fy = leg.ty;
                        leg.stepping = false; leg.stepT = 0;
                        leg.press = 1.0; leg.impactPulse = 1.0;
                        leg.cooldown = 0.02 + spec.ripple * 0.018;
                    } else {
                        const t = leg.stepT;
                        const sCurve = t * t * (3 - 2 * t);
                        const brisk = 1 - Math.pow(1 - t, 2.2);
                        const ease = lerp(sCurve, brisk, 0.45);
                        leg.fx = lerp(leg.sx, leg.tx, ease);
                        leg.fy = lerp(leg.sy, leg.ty, ease);
                    }
                } else {
                    leg.press = Math.min(1.0, leg.press + dt * 11.0);
                    if (isIdle && spec.pair === 0) {
                        leg.fx = lerp(leg.fx, restIdeal.x + idleOffX, Math.min(1, dt * 4.0));
                        leg.fy = lerp(leg.fy, restIdeal.y + idleOffY, Math.min(1, dt * 4.0));
                    }
                    const err = Math.hypot(restIdeal.x - leg.fx, restIdeal.y - leg.fy);
                    const oppStepping = spec.group === 0 ? g1Stepping : g0Stepping;
                    const oppMinT = spec.group === 0 ? g1MinT : g0MinT;
                    const oppClear = oppStepping === 0 || (oppStepping <= 2 && oppMinT > 0.58);
                    const triggerErr = (19 + spec.ripple * 7) * sc;
                    const urgentErr = 42 * sc;

                    if ((err > urgentErr) || (oppClear && leg.cooldown <= 0 && err > triggerErr)) {
                        leg.stepping = true;
                        leg.stepT = 0;
                        leg.stepDur = baseStepDur * (0.94 + spec.ripple * 0.14);
                        leg.sx = leg.fx; leg.sy = leg.fy;
                        leg.tx = predIdeal.x; leg.ty = predIdeal.y;
                        if (spec.group === 0) { g0Stepping++; g0MinT = 0; }
                        else                  { g1Stepping++; g1MinT = 0; }
                    }
                }

                const hip = localToWorld(sp.x, sp.y, sp.angle, spec.hipFwd, spec.hipOut * spec.side, sc);
                const swingSin = leg.stepping ? Math.sin(leg.stepT * Math.PI) : 0;
                const rdx = leg.fx - hip.x;
                const rdy = leg.fy - hip.y;
                const rLen = Math.max(1, Math.hypot(rdx, rdy));
                const tuckIn = swingSin * 11.5 * sc;
                leg.rfx = leg.fx - (rdx / rLen) * tuckIn;
                leg.rfy = leg.fy - (rdy / rLen) * tuckIn;

                const knee = solveLegIK(hip.x, hip.y, leg.rfx, leg.rfy, spec.L1 * sc, spec.L2 * sc, spec.bendDir * spec.side);
                const outNx = (-rdy / rLen) * (spec.bendDir * spec.side);
                const outNy = ( rdx / rLen) * (spec.bendDir * spec.side);
                leg.kx = knee.kx + outNx * (swingSin * 4.5 * sc);
                leg.ky = knee.ky + outNy * (swingSin * 4.5 * sc);
            }
        }
    }

    // 4. Compute tight hero-spider footstep bbox for 94% bgShader early-out
    if (sim.spiders.length > 0) {
        const L = sim.spiders[0].legs;
        let fMinX = sim.w, fMinY = sim.h, fMaxX = 0, fMaxY = 0;
        const fPad = 52 * baseSc;
        for (let i = 0; i < L.length; i++) {
            if (L[i].fx - fPad < fMinX) fMinX = L[i].fx - fPad;
            if (L[i].fy - fPad < fMinY) fMinY = L[i].fy - fPad;
            if (L[i].fx + fPad > fMaxX) fMaxX = L[i].fx + fPad;
            if (L[i].fy + fPad > fMaxY) fMaxY = L[i].fy + fPad;
        }
        sim.footBBox[0] = fMinX;
        sim.footBBox[1] = fMinY;
        sim.footBBox[2] = fMaxX;
        sim.footBBox[3] = fMaxY;
    }
}
