.pragma library

// Ultra-light pure-JS pond simulation for AsciiKoiPondWallpaper.qml (<0.03 ms/frame).
// Free-roaming lazy koi with 4-node kinematic trail spines (never circles in loops!),
// smooth click-to-ripple water rings, click-to-startle fish darting, and optional rain/dragonfly.

const MAX_FISH = 10;
const MAX_RIPPLES = 6;
const SEG_FRACS = [0.34, 0.38, 0.28];

const FISH_SEEDS = [
    { x: -0.66, y:  0.14, a: -1.95, bend0:  0.22, length: 0.72, pat: 0, speed: 0.132 },
    { x:  0.64, y: -0.22, a:  1.15, bend0: -0.24, length: 0.74, pat: 1, speed: 0.124 },
    { x: -0.06, y:  0.04, a: -2.65, bend0: -0.28, length: 0.66, pat: 2, speed: 0.135 },
    { x: -0.22, y: -0.46, a: -0.18, bend0:  0.25, length: 0.70, pat: 3, speed: 0.128 },
    { x:  0.28, y:  0.44, a:  2.85, bend0: -0.22, length: 0.68, pat: 4, speed: 0.130 },
    { x:  0.84, y:  0.14, a: -2.55, bend0:  0.22, length: 0.67, pat: 5, speed: 0.122 },
    { x: -0.88, y: -0.30, a:  0.42, bend0: -0.20, length: 0.64, pat: 0, speed: 0.130 },
    { x:  0.16, y: -0.58, a:  0.90, bend0:  0.18, length: 0.66, pat: 1, speed: 0.122 },
    { x: -0.34, y:  0.54, a: -0.75, bend0:  0.22, length: 0.63, pat: 2, speed: 0.126 },
    { x:  0.86, y: -0.48, a:  2.45, bend0: -0.20, length: 0.64, pat: 3, speed: 0.124 }
];

function wrapAngle(a) {
    while (a > Math.PI) a -= Math.PI * 2;
    while (a < -Math.PI) a += Math.PI * 2;
    return a;
}

function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

function createState() {
    const fishes = [];
    for (let idx = 0; idx < MAX_FISH; idx++) {
        const s = FISH_SEEDS[idx];
        const pts = [{ x: s.x, y: s.y }];
        let ang = s.a + Math.PI;
        for (let k = 0; k < 3; k++) {
            ang += s.bend0 * (k + 1) * 0.45;
            const segLen = s.length * SEG_FRACS[k];
            pts.push({
                x: pts[k].x + Math.cos(ang) * segLen,
                y: pts[k].y + Math.sin(ang) * segLen
            });
        }
        fishes.push({
            pts: pts,
            angle: s.a,
            length: s.length,
            pattern: s.pat,
            baseSpeed: s.speed,
            speed: s.speed,
            phase: idx * 1.43,
            goalX: s.x + Math.cos(s.a) * 0.85,
            goalY: s.y + Math.sin(s.a) * 0.65,
            goalTimer: 2.5 + idx * 0.85,
            driftBias: (idx % 2 === 0 ? 1 : -1) * 0.14,
            driftTimer: 2.8 + idx * 0.6,
            flee: 0,
            fleeDir: s.a,
            fleeSplashCd: 0
        });
    }

    const ripples = [];
    for (let i = 0; i < MAX_RIPPLES; i++) {
        ripples.push({ x: 0, y: 0, age: 99, strength: 0 });
    }

    return {
        fishes: fishes,
        ripples: ripples,
        rippleCursor: 0,
        activeRipples: 0,
        rainCooldown: 1.1,
        dfly: {
            active: false,
            alpha: 0,
            x: -2.2,
            y: 0.6,
            tx: 0.4,
            ty: 0.3,
            angle: 0,
            wingPhase: 0,
            hoverTimer: 0,
            cooldown: 2.5
        }
    };
}

function pickLazyGoal(fish, aspect) {
    const padX = Math.max(0.50, aspect * 0.72);
    const padY = 0.66;
    const head = fish.pts[0];
    for (let tries = 0; tries < 6; tries++) {
        const gx = (Math.random() * 2 - 1) * padX;
        const gy = (Math.random() * 2 - 1) * padY;
        const dx = gx - head.x;
        const dy = gy - head.y;
        if (dx * dx + dy * dy > 0.36) {
            fish.goalX = gx;
            fish.goalY = gy;
            fish.goalTimer = 4.5 + Math.random() * 5.5;
            return;
        }
    }
    fish.goalX = (Math.random() * 2 - 1) * padX;
    fish.goalY = (Math.random() * 2 - 1) * padY;
    fish.goalTimer = 5.0;
}

function updateSpineChain(f) {
    const pts = f.pts;
    let prevDir = f.angle + Math.PI;
    for (let k = 0; k < 3; k++) {
        const a = pts[k];
        const b = pts[k + 1];
        const segLen = f.length * SEG_FRACS[k];
        let dir = Math.atan2(b.y - a.y, b.x - a.x);
        const maxBend = k === 0 ? 0.58 : (k === 1 ? 0.68 : 0.78);
        const diff = wrapAngle(dir - prevDir);
        dir = wrapAngle(prevDir + clamp(diff, -maxBend, maxBend));
        b.x = a.x + Math.cos(dir) * segLen;
        b.y = a.y + Math.sin(dir) * segLen;
        prevDir = dir;
    }
}

function spawnRipple(sim, x, y, strength) {
    const r = sim.ripples[sim.rippleCursor];
    sim.rippleCursor = (sim.rippleCursor + 1) % MAX_RIPPLES;
    r.x = x;
    r.y = y;
    r.age = 0.0;
    r.strength = clamp(strength, 0.1, 1.5);
}

function distToSegment(px, py, a, b) {
    const abx = b.x - a.x;
    const aby = b.y - a.y;
    const l2 = Math.max(abx * abx + aby * aby, 1e-6);
    const t = clamp(((px - a.x) * abx + (py - a.y) * aby) / l2, 0, 1);
    return Math.hypot(px - (a.x + abx * t), py - (a.y + aby * t));
}

function hitTestFish(px, py, f) {
    const pts = f.pts;
    const dMin = Math.min(
        distToSegment(px, py, pts[0], pts[1]),
        distToSegment(px, py, pts[1], pts[2]),
        distToSegment(px, py, pts[2], pts[3])
    );
    return dMin < f.length * 0.22;
}

function handleClick(sim, px, py, aspect, fishCount) {
    const count = clamp(Math.round(fishCount), 1, MAX_FISH);
    let hitAny = false;

    for (let i = 0; i < count; i++) {
        const f = sim.fishes[i];
        if (!hitTestFish(px, py, f)) continue;
        hitAny = true;

        const mid = f.pts[1];
        const dx = mid.x - px;
        const dy = mid.y - py;
        const dist = Math.hypot(dx, dy);
        let away = dist > 0.02 ? Math.atan2(dy, dx) : (f.angle + (Math.random() < 0.5 ? 0.9 : -0.9));
        away += (Math.random() - 0.5) * 0.45;
        if (Math.abs(mid.x) > aspect * 0.60 || Math.abs(mid.y) > 0.55) {
            const toCenter = Math.atan2(-mid.y, -mid.x);
            away = wrapAngle(away + wrapAngle(toCenter - away) * 0.48);
        }

        f.flee = 1.0;
        f.fleeDir = away;
        f.fleeSplashCd = 0.20;
        f.goalX = clamp(mid.x + Math.cos(away) * 1.05, -aspect * 0.72, aspect * 0.72);
        f.goalY = clamp(mid.y + Math.sin(away) * 0.85, -0.66, 0.66);
        f.goalTimer = 5.5;
    }

    if (hitAny) {
        spawnRipple(sim, px, py, 0.92);
        for (let i = 0; i < count; i++) {
            const f = sim.fishes[i];
            if (f.flee > 0.8) continue;
            const mid = f.pts[1];
            const dx = mid.x - px;
            const dy = mid.y - py;
            const dist = Math.hypot(dx, dy);
            if (dist < 0.52) {
                const away = Math.atan2(dy, dx) + (Math.random() - 0.5) * 0.45;
                f.flee = Math.max(f.flee, 0.62 * (1.0 - dist / 0.55));
                f.fleeDir = away;
                f.goalX = clamp(mid.x + Math.cos(away) * 0.80, -aspect * 0.72, aspect * 0.72);
                f.goalY = clamp(mid.y + Math.sin(away) * 0.68, -0.66, 0.66);
                f.goalTimer = 5.0;
            }
        }
    } else {
        spawnRipple(sim, px, py, 0.76);
    }
    sim.activeRipples = countActiveRipples(sim);
}

function countActiveRipples(sim) {
    let n = 0;
    for (let i = 0; i < MAX_RIPPLES; i++) {
        if (sim.ripples[i].strength > 0.001) n++;
    }
    return n;
}

function updateDragonfly(dfly, dt, aspect, enabled) {
    if (!enabled) {
        dfly.alpha = Math.max(0, dfly.alpha - dt * 2.5);
        return;
    }
    dfly.wingPhase += dt * 42.0;
    if (!dfly.active) {
        dfly.cooldown -= dt;
        if (dfly.cooldown <= 0) {
            dfly.active = true;
            const side = Math.random() < 0.5 ? -1 : 1;
            dfly.x = side * (aspect + 0.35);
            dfly.y = (Math.random() * 2 - 1) * 0.65;
            dfly.tx = -side * aspect * (0.45 + Math.random() * 0.30);
            dfly.ty = (Math.random() < 0.5 ? 1 : -1) * (0.45 + Math.random() * 0.22);
            dfly.hoverTimer = 1.6 + Math.random() * 2.0;
        }
        return;
    }

    const dx = dfly.tx - dfly.x;
    const dy = dfly.ty - dfly.y;
    const dist = Math.hypot(dx, dy);

    if (dist > 0.06) {
        const desired = Math.atan2(dy, dx);
        dfly.angle = wrapAngle(dfly.angle + wrapAngle(desired - dfly.angle) * Math.min(1, dt * 8.0));
        const spd = clamp(dist * 1.45, 0.12, 1.15);
        dfly.x += Math.cos(dfly.angle) * spd * dt;
        dfly.y += Math.sin(dfly.angle) * spd * dt;
        dfly.alpha = Math.min(1, dfly.alpha + dt * 3.0);
    } else {
        dfly.hoverTimer -= dt;
        dfly.x += Math.sin(dfly.wingPhase * 0.11) * 0.0025;
        dfly.y += Math.cos(dfly.wingPhase * 0.09) * 0.0025;
        if (dfly.hoverTimer <= 0) {
            const exitSide = dfly.x >= 0 ? 1 : -1;
            dfly.tx = exitSide * (aspect + 0.65);
            dfly.ty = (Math.random() * 2 - 1) * 0.85;
            dfly.hoverTimer = 99;
        }
    }

    if (Math.abs(dfly.x) > aspect + 0.45 && dfly.hoverTimer > 50) {
        dfly.active = false;
        dfly.alpha = 0;
        dfly.cooldown = 4.5 + Math.random() * 5.0;
    }
}

function step(sim, dt, timeSec, aspect, fishCount, swimSpeed, rainEnabled, dragonflyEnabled) {
    const count = clamp(Math.round(fishCount), 1, MAX_FISH);
    const speedMul = clamp(swimSpeed, 0.3, 2.5);
    const boundX = Math.max(0.55, aspect * 0.78);
    const boundY = 0.74;

    for (let i = 0; i < count; i++) {
        const f = sim.fishes[i];
        const head = f.pts[0];

        if (f.flee > 0.001) {
            f.flee = Math.max(0, f.flee - dt * 0.45);
        }

        f.goalTimer -= dt;
        const gdx = f.goalX - head.x;
        const gdy = f.goalY - head.y;
        const gDist = Math.hypot(gdx, gdy);
        if (f.goalTimer <= 0 || gDist < 0.25) {
            pickLazyGoal(f, aspect);
        }

        f.driftTimer -= dt;
        if (f.driftTimer <= 0) {
            f.driftBias = (Math.random() * 2 - 1) * 0.26;
            f.driftTimer = 2.6 + Math.random() * 3.5;
        }

        let steerX = Math.cos(f.angle) * 0.35;
        let steerY = Math.sin(f.angle) * 0.35;

        if (f.flee > 0.18) {
            steerX = Math.cos(f.fleeDir) * 2.4;
            steerY = Math.sin(f.fleeDir) * 2.4;
        } else {
            const invG = gDist > 0.001 ? 1.0 / gDist : 0;
            steerX += gdx * invG * 0.85;
            steerY += gdy * invG * 0.85;
        }

        if (head.x > boundX) steerX -= (head.x - boundX) * 4.8;
        else if (head.x < -boundX) steerX -= (head.x + boundX) * 4.8;
        if (head.y > boundY) steerY -= (head.y - boundY) * 4.8;
        else if (head.y < -boundY) steerY -= (head.y + boundY) * 4.8;

        for (let j = 0; j < count; j++) {
            if (i === j) continue;
            const oMid = sim.fishes[j].pts[1];
            const sx = head.x - oMid.x;
            const sy = head.y - oMid.y;
            const d2 = sx * sx + sy * sy;
            const minSep = (f.length + sim.fishes[j].length) * 0.36;
            if (d2 > 0.0001 && d2 < minSep * minSep) {
                const d = Math.sqrt(d2);
                const push = (minSep - d) / minSep;
                steerX += (sx / d) * push * 1.55;
                steerY += (sy / d) * push * 1.55;
            }
        }

        const desiredAngle = Math.atan2(steerY, steerX) + (f.flee < 0.15 ? f.driftBias * 0.42 : 0);
        const angDiff = wrapAngle(desiredAngle - f.angle);
        const maxTurnRate = (0.76 + 3.8 * f.flee) * Math.max(0.65, speedMul);
        f.angle = wrapAngle(f.angle + clamp(angDiff, -maxTurnRate * dt, maxTurnRate * dt));

        const lazyPulse = 0.82 + 0.25 * Math.sin(timeSec * 0.40 + i * 2.1);
        const targetSpd = f.baseSpeed * speedMul * (lazyPulse + 3.10 * f.flee * f.flee);
        f.speed += (targetSpd - f.speed) * Math.min(1, dt * (f.flee > 0.2 ? 9.5 : 3.2));

        head.x += Math.cos(f.angle) * f.speed * dt;
        head.y += Math.sin(f.angle) * f.speed * dt;

        const maxX = aspect * 0.90;
        const maxY = 0.86;
        if (head.x > maxX)  { head.x = maxX;  f.fleeDir = Math.PI - f.fleeDir; }
        if (head.x < -maxX) { head.x = -maxX; f.fleeDir = Math.PI - f.fleeDir; }
        if (head.y > maxY)  { head.y = maxY;  f.fleeDir = -f.fleeDir; }
        if (head.y < -maxY) { head.y = -maxY; f.fleeDir = -f.fleeDir; }

        updateSpineChain(f);

        const tailRate = (3.4 + 11.5 * f.flee) * (0.45 + 0.55 * (f.speed / Math.max(0.05, f.baseSpeed)));
        f.phase += tailRate * dt;

        if (f.flee > 0.42) {
            f.fleeSplashCd -= dt;
            if (f.fleeSplashCd <= 0) {
                const tail = f.pts[2];
                spawnRipple(sim, tail.x, tail.y, 0.52 * f.flee);
                f.fleeSplashCd = 0.34;
            }
        } else {
            f.fleeSplashCd = 0;
        }
    }

    let activeRips = 0;
    for (let i = 0; i < MAX_RIPPLES; i++) {
        const r = sim.ripples[i];
        if (r.strength > 0.001) {
            r.age += dt;
            if (r.age > 3.7) {
                r.strength = 0;
            } else {
                activeRips++;
            }
        }
    }

    if (rainEnabled) {
        sim.rainCooldown -= dt;
        if (sim.rainCooldown <= 0) {
            const rx = (Math.random() * 2 - 1) * aspect * 0.82;
            const ry = (Math.random() * 2 - 1) * 0.78;
            spawnRipple(sim, rx, ry, 0.55 + Math.random() * 0.35);
            sim.rainCooldown = 0.95 + Math.random() * 1.45;
            activeRips++;
        }
    }
    sim.activeRipples = activeRips;

    updateDragonfly(sim.dfly, dt, aspect, dragonflyEnabled);
}
