.pragma library

var MAX_RIPPLES = 6;

function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

function createState() {
    var ripples = [];
    for (var i = 0; i < MAX_RIPPLES; i++) {
        ripples.push({ x: 0, y: 0, age: 99, strength: 0 });
    }
    return {
        autoClock: 0.0,
        staticTick: 0.0,
        nightVal: 0.0,
        winterVal: 0.0,
        lastShowDucks: true,
        curLow:   [0.52, 0.21, 0.40],
        curMid:   [0.95, 0.56, 0.75],
        curHi:    [1.00, 0.94, 0.98],
        curPetal: [1.00, 0.82, 0.91],
        benchDuck: {
            x: -0.172,
            y: 0.822,
            hop: 0.0,
            hopVel: 0.0,
            quackOpen: 0.0,
            blinkTimer: 2.8,
            blinkDur: 0.0
        },
        swimDuck: {
            x: 0.042,
            y: 0.826,
            facing: -1.0,
            t: 0.7,
            hop: 0.0,
            hopVel: 0.0,
            quackOpen: 0.0,
            blinkTimer: 4.1,
            blinkDur: 0.0,
            wakePhase: 0.0
        },
        shootStar: {
            x: 0.24,
            y: 0.03,
            age: 0.0,
            active: false,
            cooldown: 3.2
        },
        ripples: ripples,
        rippleCursor: 0,
        activeRipples: 0
    };
}

function spawnRipple(sim, sx, sy, strength) {
    var r = sim.ripples[sim.rippleCursor];
    sim.rippleCursor = (sim.rippleCursor + 1) % MAX_RIPPLES;
    r.x = sx;
    r.y = sy;
    r.age = 0.0;
    r.strength = clamp(strength === undefined ? 1.0 : strength, 0.2, 1.5);
}

function triggerShootingStar(sim, sx, sy) {
    sim.shootStar.x = (sx !== undefined) ? sx : (0.12 + Math.random() * 0.42);
    sim.shootStar.y = (sy !== undefined) ? sy : (0.015 + Math.random() * 0.055);
    sim.shootStar.age = 0.0;
    sim.shootStar.active = true;
    sim.shootStar.cooldown = 4.5 + Math.random() * 4.5;
}

// Returns "bench" | "swim" | "star" | "ripple" | ""
function handleClick(sim, sx, sy, showDucks, nightFx) {
    if (showDucks) {
        var b = sim.benchDuck;
        if (Math.hypot(sx - b.x, sy - b.y) < 0.072) {
            b.hopVel = 4.6;
            b.quackOpen = 1.0;
            return "bench";
        }
        var sw = sim.swimDuck;
        if (Math.hypot(sx - sw.x, sy - sw.y) < 0.076) {
            sw.hopVel = 4.8;
            sw.quackOpen = 1.0;
            spawnRipple(sim, sw.x, sw.y + 0.012, 1.25);
            return "swim";
        }
    }
    if (sy < 0.22 && sim.nightVal > 0.25 && nightFx) {
        triggerShootingStar(sim, sx + 0.06, Math.max(0.015, sy - 0.02));
        return "star";
    }
    if (sy > 0.72) {
        spawnRipple(sim, sx, sy, 1.05);
        return "ripple";
    }
    return "";
}

// Advances simulation and returns true ONLY when the cached static pass needs a re-bake.
function step(sim, dt, timeSec, timeMode, nightBlend, seasonMode, showDucks, nightFx, palLow, palMid, palHi, palPetal) {
    sim.autoClock += dt;
    sim.staticTick += dt;

    var nightTarget = nightBlend;
    if (timeMode === "day") nightTarget = 0.0;
    else if (timeMode === "night") nightTarget = 1.0;
    else if (timeMode === "auto") nightTarget = 0.5 - 0.5 * Math.cos(sim.autoClock * 0.26);

    var winterTarget = 0.0;
    if (seasonMode === "winter") winterTarget = 1.0;
    else if (seasonMode === "auto") winterTarget = 0.5 - 0.5 * Math.cos(sim.autoClock * 0.196);

    var staticChanged = false;
    var lerpRate = Math.min(1.0, dt * 3.4);
    var dn = nightTarget - sim.nightVal;
    var dw = winterTarget - sim.winterVal;

    if (Math.abs(dn) > 0.0015) {
        sim.nightVal += dn * lerpRate;
        if (Math.abs(nightTarget - sim.nightVal) <= 0.0015) sim.nightVal = nightTarget;
        staticChanged = true;
    } else if (sim.nightVal !== nightTarget) {
        sim.nightVal = nightTarget;
        staticChanged = true;
    }

    if (Math.abs(dw) > 0.0015) {
        sim.winterVal += dw * lerpRate;
        if (Math.abs(winterTarget - sim.winterVal) <= 0.0015) sim.winterVal = winterTarget;
        staticChanged = true;
    } else if (sim.winterVal !== winterTarget) {
        sim.winterVal = winterTarget;
        staticChanged = true;
    }

    var colRate = Math.min(1.0, dt * 5.2);
    for (var k = 0; k < 3; k++) {
        var dl = palLow[k] - sim.curLow[k];
        var dm = palMid[k] - sim.curMid[k];
        var dh = palHi[k]  - sim.curHi[k];
        var dp = palPetal[k] - sim.curPetal[k];
        if (Math.abs(dl) > 0.0015 || Math.abs(dm) > 0.0015 || Math.abs(dh) > 0.0015) {
            sim.curLow[k] += dl * colRate;
            sim.curMid[k] += dm * colRate;
            sim.curHi[k]  += dh * colRate;
            staticChanged = true;
        } else {
            sim.curLow[k] = palLow[k];
            sim.curMid[k] = palMid[k];
            sim.curHi[k]  = palHi[k];
        }
        sim.curPetal[k] = Math.abs(dp) > 0.0015 ? (sim.curPetal[k] + dp * colRate) : palPetal[k];
    }

    if (sim.lastShowDucks !== showDucks) {
        sim.lastShowDucks = showDucks;
        staticChanged = true;
    }

    // Throttle static re-bakes to ~20 Hz during slow Auto cycles (still immediate on manual transitions!)
    var needBake = false;
    if (staticChanged) {
        var isAutoOnly = (timeMode === "auto" || seasonMode === "auto") && Math.abs(dn) < 0.04 && Math.abs(dw) < 0.04;
        if (!isAutoOnly || sim.staticTick >= 0.05) {
            sim.staticTick = 0.0;
            needBake = true;
        }
    }

    // Bench Duck
    var b = sim.benchDuck;
    if (b.hop > 0 || b.hopVel !== 0) {
        b.hop += b.hopVel * dt;
        b.hopVel -= 18.0 * dt;
        if (b.hop <= 0) { b.hop = 0; b.hopVel = 0; }
    }
    if (b.quackOpen > 0) b.quackOpen = Math.max(0.0, b.quackOpen - dt * 3.4);
    b.blinkTimer -= dt;
    if (b.blinkTimer <= 0) {
        b.blinkDur = 0.16;
        b.blinkTimer = 3.2 + Math.random() * 3.4;
    }
    if (b.blinkDur > 0) b.blinkDur -= dt;

    // Swimming Duck
    var sw = sim.swimDuck;
    sw.t += dt * 0.32;
    var prevX = sw.x;
    sw.x = 0.042 + 0.088 * Math.sin(sw.t);
    sw.y = 0.826 + 0.012 * Math.sin(sw.t * 2.0 + 0.4);
    var vx = sw.x - prevX;
    if (Math.abs(vx) > 0.00005) sw.facing = vx > 0 ? 1.0 : -1.0;
    sw.wakePhase += dt * 0.65;

    if (sw.hop > 0 || sw.hopVel !== 0) {
        sw.hop += sw.hopVel * dt;
        sw.hopVel -= 18.0 * dt;
        if (sw.hop <= 0) {
            sw.hop = 0;
            sw.hopVel = 0;
            spawnRipple(sim, sw.x, sw.y + 0.012, 0.85);
        }
    }
    if (sw.quackOpen > 0) sw.quackOpen = Math.max(0.0, sw.quackOpen - dt * 3.2);
    sw.blinkTimer -= dt;
    if (sw.blinkTimer <= 0) {
        sw.blinkDur = 0.15;
        sw.blinkTimer = 2.8 + Math.random() * 3.8;
    }
    if (sw.blinkDur > 0) sw.blinkDur -= dt;

    // Water Ripples
    var activeCount = 0;
    for (var i = 0; i < MAX_RIPPLES; i++) {
        var r = sim.ripples[i];
        if (r.strength > 0.005) {
            r.age += dt;
            if (r.age > 3.2) r.strength = 0.0;
            else activeCount++;
        }
    }
    sim.activeRipples = activeCount;

    // Periodic Night Shooting Star
    if (sim.nightVal > 0.25 && nightFx) {
        if (sim.shootStar.active) {
            sim.shootStar.age += dt * 0.85;
            if (sim.shootStar.age >= 1.0) {
                sim.shootStar.active = false;
                sim.shootStar.age = 0.0;
            }
        } else {
            sim.shootStar.cooldown -= dt;
            if (sim.shootStar.cooldown <= 0) triggerShootingStar(sim);
        }
    } else {
        sim.shootStar.active = false;
    }

    return needBake;
}
