import QtQuick

// 60 FPS Celestial Canvas Layer for Sigil SDDM:
// - 190 3D depth-layered parting stardust motes (near bokeh / mid / far)
// - Curved energy tether beams firing from clicked buttons into Binary Star core
// - 3 breathing astrolabe rings + rotating outer ticks
// - Orbiting password orbs with curved orbital comet trails, breathing Bézier silk filaments,
//   character-inside-orb reveal on Eye toggle, and animated delete implosion + stardust sparks.
Canvas {
    id: canvas
    renderTarget: Canvas.FramebufferObject
    renderStrategy: Canvas.Cooperative

    property real uiScale: 1.0
    property real time: 0.0
    property real mouseX: width * 0.5
    property real mouseY: height * 0.5
    property real mouseVx: 0.0
    property real mouseVy: 0.0
    property real parallaxX: 0.0
    property real parallaxY: 0.0
    property bool anserinOn: true
    property bool showPassword: false
    property real errorMix: 0.0
    property real unlockMix: 0.0
    property string monoFont: "monospace"

    property var _dust: []
    property var _nodes: []
    property var _dying: []
    property var _sparks: []
    property var _beams: []

    function _makeSpring(initial, k, d) {
        return {
            x: initial, target: initial, v: 0, k: k, d: d,
            step: function(dt) {
                const f = -this.k * (this.x - this.target) - this.d * this.v;
                this.v += f * dt;
                this.x += this.v * dt;
                return this.x;
            },
            impulse: function(dv) { this.v += dv; }
        };
    }

    function initDust() {
        const list = [];
        for (let i = 0; i < 190; i++) {
            const tier = Math.random();
            const z = tier < 0.44 ? (0.22 + Math.random() * 0.25)
                    : tier < 0.80 ? (0.50 + Math.random() * 0.25)
                    : (0.78 + Math.random() * 0.24);
            list.push({
                nx: Math.random(), ny: Math.random(), z: z,
                ox: 0, oy: 0, vx: 0, vy: 0,
                driftX: (Math.random() - 0.5) * 0.006 * z,
                driftY: (Math.random() - 0.5) * 0.005 * z,
                phase: Math.random() * Math.PI * 2,
                tint: Math.random()
            });
        }
        _dust = list;
    }

    Component.onCompleted: initDust()

    function pushChar(ch) {
        const idx = _nodes.length;
        const rings = [98, 136, 170];
        const targetR = rings[idx % rings.length];
        const rSp = _makeSpring(10, 175, 13);
        rSp.target = targetR;
        rSp.impulse(330);

        const expSp = _makeSpring(showPassword ? 0.25 : 0, 210, 15);
        expSp.target = showPassword ? 1 : 0;

        _nodes.push({
            ch: ch,
            angle: (idx * 2.39996) % (Math.PI * 2),
            rSpring: rSp,
            expandSpring: expSp,
            baseR: targetR,
            dir: idx % 2 === 0 ? 0.24 : -0.19,
            wobblePhase: Math.random() * Math.PI * 2
        });
    }

    function _spawnDelete(node) {
        const cx = width * 0.5 + parallaxX;
        const cy = height * 0.5 + parallaxY;
        const rNow = Math.max(8, node.rSpring.x) * uiScale;
        const nx = cx + Math.cos(node.angle) * rNow;
        const ny = cy + Math.sin(node.angle) * rNow;

        _dying.push({
            angle: node.angle,
            r: rNow,
            expand: node.expandSpring.x,
            life: 1.0,
            spin: node.dir * 3.8
        });

        for (let i = 0; i < 11; i++) {
            const a = (Math.PI * 2 * i) / 11 + (Math.random() - 0.5) * 0.45;
            const spd = (48 + Math.random() * 110) * uiScale;
            _sparks.push({
                x: nx, y: ny,
                vx: Math.cos(a) * spd, vy: Math.sin(a) * spd,
                size: (1.2 + Math.random() * 2.0) * uiScale,
                life: 1.0, color: ""
            });
        }
    }

    function popChar() {
        if (_nodes.length === 0) return;
        _spawnDelete(_nodes.pop());
    }

    function clearAnimated() {
        while (_nodes.length > 0) _spawnDelete(_nodes.pop());
    }

    function clearImmediate() {
        _nodes = [];
        _dying = [];
        _sparks = [];
        _beams = [];
    }

    function syncReveal(show) {
        for (let i = 0; i < _nodes.length; i++) {
            _nodes[i].expandSpring.target = show ? 1 : 0;
            if (show) _nodes[i].expandSpring.impulse(1.8 + (i % 4) * 0.45);
        }
    }

    function triggerFailBurst() {
        for (let i = 0; i < _nodes.length; i++) {
            _nodes[i].rSpring.impulse(460);
        }
    }

    function spawnSparks(x, y, count, colorStr) {
        for (let i = 0; i < count; i++) {
            const a = (Math.PI * 2 * i) / count + (Math.random() - 0.5) * 0.55;
            const spd = (32 + Math.random() * 78) * uiScale;
            _sparks.push({
                x: x, y: y,
                vx: Math.cos(a) * spd, vy: Math.sin(a) * spd - 18 * uiScale,
                size: (1.1 + Math.random() * 1.7) * uiScale,
                life: 1.0, color: colorStr || ""
            });
        }
    }

    function spawnBeam(x0, y0, colorStr) {
        _beams.push({
            x0: x0, y0: y0,
            curveSign: x0 < width * 0.5 ? -1 : 1,
            progress: 0.0, life: 1.0, color: colorStr || ""
        });
    }

    function stepPhysics(dt) {
        const w = width;
        const h = height;
        if (w <= 1 || h <= 1) return;
        const cx = w * 0.5 + parallaxX;
        const cy = h * 0.5 + parallaxY;
        const mNx = mouseX / w;
        const mNy = mouseY / h;

        // 1. 3D Parting Stardust physics
        const drag = Math.exp(-3.3 * dt);
        for (let i = 0; i < _dust.length; i++) {
            const p = _dust[i];
            p.nx = (p.nx + p.driftX * dt + 1.0) % 1.0;
            p.ny = (p.ny + p.driftY * dt + 1.0) % 1.0;

            const bx = p.nx * w + (mNx - 0.5) * -44 * p.z * uiScale;
            const by = p.ny * h + (mNy - 0.5) * -44 * p.z * uiScale;
            const x = bx + p.ox;
            const y = by + p.oy;

            const dx = x - mouseX;
            const dy = y - mouseY;
            const d2 = dx * dx + dy * dy;
            const influence = (96 + p.z * 118) * uiScale;
            if (d2 < influence * influence && d2 > 0.5) {
                const d = Math.sqrt(d2);
                const f = Math.pow(1.0 - d / influence, 1.7);
                const push = (430 + p.z * 700) * f * uiScale;
                p.vx += ((dx / d) * push + mouseVx * 0.22 * f * p.z) * dt;
                p.vy += ((dy / d) * push + mouseVy * 0.22 * f * p.z) * dt;
            }

            if (unlockMix > 0.02) {
                p.vx += (cx - x) * unlockMix * 3.6 * dt;
                p.vy += (cy - y) * unlockMix * 3.6 * dt;
            }

            p.vx = (p.vx - p.ox * 2.3 * dt) * drag;
            p.vy = (p.vy - p.oy * 2.3 * dt) * drag;
            p.ox += p.vx * dt;
            p.oy += p.vy * dt;
        }

        // 2. Curved energy beams
        for (let i = _beams.length - 1; i >= 0; i--) {
            const b = _beams[i];
            b.progress = Math.min(1.0, b.progress + dt * 2.6);
            b.life -= dt * 1.25;
            if (b.life <= 0) _beams.splice(i, 1);
        }

        // 3. Dying orbs
        const shrink = Math.exp(-5.2 * dt);
        for (let i = _dying.length - 1; i >= 0; i--) {
            const d = _dying[i];
            d.life -= dt * 2.4;
            if (d.life <= 0) { _dying.splice(i, 1); continue; }
            d.angle += d.spin * dt;
            d.r *= shrink;
        }

        // 4. Sparks
        const sDrag = Math.exp(-3.4 * dt);
        for (let i = _sparks.length - 1; i >= 0; i--) {
            const sp = _sparks[i];
            sp.life -= dt * 2.0;
            if (sp.life <= 0) { _sparks.splice(i, 1); continue; }
            sp.vx *= sDrag;
            sp.vy *= sDrag;
            sp.x += sp.vx * dt;
            sp.y += sp.vy * dt;
        }

        // 5. Live password orbs
        for (let i = 0; i < _nodes.length; i++) {
            const n = _nodes[i];
            const speedMod = 1.0 + 0.16 * Math.sin(time * 0.9 + n.wobblePhase);
            n.angle += n.dir * speedMod * dt * (1.0 + unlockMix * 12.0);
            const organicBreath = Math.sin(time * 1.5 + n.wobblePhase) * 5.2;
            n.rSpring.target = (n.baseR + organicBreath) * (1.0 - unlockMix * 0.86) + errorMix * 84.0;
            n.rSpring.step(dt);
            n.expandSpring.step(dt);
        }

        requestPaint();
    }

    onPaint: {
        const ctx = getContext("2d");
        const w = width;
        const h = height;
        ctx.clearRect(0, 0, w, h);
        if (w <= 1 || h <= 1) return;

        const s = uiScale;
        const cx = w * 0.5 + parallaxX;
        const cy = h * 0.5 + parallaxY;
        const mNx = mouseX / w;
        const mNy = mouseY / h;

        const primary = errorMix > 0.2 ? "243,139,168" : (anserinOn ? "203,166,247" : "141,199,247");
        const secondary = errorMix > 0.2 ? "250,179,135" : (anserinOn ? "148,226,213" : "200,222,250");

        // 1. 3D Stardust
        for (let i = 0; i < _dust.length; i++) {
            const p = _dust[i];
            const x = p.nx * w + (mNx - 0.5) * -44 * p.z * s + p.ox;
            const y = p.ny * h + (mNy - 0.5) * -44 * p.z * s + p.oy;
            const twinkle = 0.72 + 0.28 * Math.sin(time * (1.2 + p.z * 1.6) + p.phase);
            const dispBoost = Math.min(0.45, Math.sqrt(p.ox * p.ox + p.oy * p.oy) / (90 * s));
            const alpha = (0.14 + p.z * 0.52 + dispBoost) * twinkle * (1.0 - unlockMix * 0.6);
            const radius = (0.75 + p.z * p.z * 2.45) * s;
            const rgb = p.tint > 0.55 ? secondary : (p.tint > 0.2 ? primary : "236,240,255");

            if (p.z > 0.72) {
                const gr = radius * 3.2;
                const g = ctx.createRadialGradient(x, y, 0, x, y, gr);
                g.addColorStop(0, "rgba(" + rgb + "," + (alpha * 0.85).toFixed(3) + ")");
                g.addColorStop(0.45, "rgba(" + rgb + "," + (alpha * 0.24).toFixed(3) + ")");
                g.addColorStop(1, "rgba(" + rgb + ",0)");
                ctx.fillStyle = g;
                ctx.beginPath();
                ctx.arc(x, y, gr, 0, Math.PI * 2);
                ctx.fill();
            } else {
                ctx.fillStyle = "rgba(" + rgb + "," + alpha.toFixed(3) + ")";
                ctx.beginPath();
                ctx.arc(x, y, radius, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        // 2. Curved Energy Beams
        for (let i = 0; i < _beams.length; i++) {
            const b = _beams[i];
            const cpx = (b.x0 + cx) * 0.5 + b.curveSign * 75 * s;
            const cpy = (b.y0 + cy) * 0.5 + 20 * s;
            const col = b.color !== "" ? b.color : primary;

            ctx.beginPath();
            ctx.moveTo(b.x0, b.y0);
            ctx.quadraticCurveTo(cpx, cpy, cx, cy);
            ctx.strokeStyle = "rgba(" + col + "," + (b.life * 0.34).toFixed(3) + ")";
            ctx.lineWidth = 1.4 * s;
            ctx.stroke();

            const t = b.progress;
            const mt = 1.0 - t;
            const bx = mt * mt * b.x0 + 2 * mt * t * cpx + t * t * cx;
            const by = mt * mt * b.y0 + 2 * mt * t * cpy + t * t * cy;
            const br = 14 * s;
            const bg = ctx.createRadialGradient(bx, by, 0, bx, by, br);
            bg.addColorStop(0, "rgba(255,255,255," + (b.life * 0.95).toFixed(3) + ")");
            bg.addColorStop(0.4, "rgba(" + col + "," + (b.life * 0.55).toFixed(3) + ")");
            bg.addColorStop(1, "rgba(" + col + ",0)");
            ctx.fillStyle = bg;
            ctx.beginPath();
            ctx.arc(bx, by, br, 0, Math.PI * 2);
            ctx.fill();
        }

        // 3. Breathing Astrolabe Rings + 36 Outer Ticks
        const scaleR = Math.max(0.05, 1.0 - unlockMix * 0.74) * s;
        ctx.strokeStyle = "rgba(" + primary + ",0.11)";
        ctx.lineWidth = Math.max(1, 1.0 * s);
        const baseRings = [98, 136, 178];
        for (let i = 0; i < 3; i++) {
            const br = baseRings[i] * scaleR * (1.0 + 0.008 * Math.sin(time * 1.1 + i));
            ctx.beginPath();
            ctx.arc(cx, cy, br, 0, Math.PI * 2);
            ctx.stroke();
        }
        const outerR = 178 * scaleR * (1.0 + 0.008 * Math.sin(time * 1.1));
        ctx.strokeStyle = "rgba(" + primary + ",0.2)";
        for (let i = 0; i < 36; i++) {
            const a = (i * Math.PI * 2) / 36 + time * 0.032;
            const tick = (i % 3 === 0 ? 7 : 3.5) * s;
            ctx.beginPath();
            ctx.moveTo(cx + Math.cos(a) * (outerR - tick), cy + Math.sin(a) * (outerR - tick));
            ctx.lineTo(cx + Math.cos(a) * outerR, cy + Math.sin(a) * outerR);
            ctx.stroke();
        }

        // 4. Dying Imploding Orbs
        for (let i = 0; i < _dying.length; i++) {
            const d = _dying[i];
            const dx = cx + Math.cos(d.angle) * d.r;
            const dy = cy + Math.sin(d.angle) * d.r;
            const a = d.life * d.life;
            const cpx = (cx + dx) * 0.5 + Math.cos(d.angle + 1.4) * 24 * d.life * s;
            const cpy = (cy + dy) * 0.5 + Math.sin(d.angle + 1.4) * 24 * d.life * s;

            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.quadraticCurveTo(cpx, cpy, dx, dy);
            ctx.strokeStyle = "rgba(" + secondary + "," + (a * 0.42).toFixed(3) + ")";
            ctx.lineWidth = 1.1 * s;
            ctx.stroke();

            const orbR = Math.max(0.8, (4.5 + d.expand * 10) * d.life * s);
            ctx.beginPath();
            ctx.arc(dx, dy, orbR, 0, Math.PI * 2);
            ctx.fillStyle = "rgba(" + primary + "," + (a * 0.85).toFixed(3) + ")";
            ctx.fill();
        }

        // 5. Sparks
        for (let i = 0; i < _sparks.length; i++) {
            const sp = _sparks[i];
            ctx.beginPath();
            ctx.arc(sp.x, sp.y, Math.max(0.5, sp.size * sp.life), 0, Math.PI * 2);
            ctx.fillStyle = "rgba(" + (sp.color !== "" ? sp.color : secondary) + "," + (sp.life * 0.9).toFixed(3) + ")";
            ctx.fill();
        }

        // 6. Live Password Orbs + Curved Orbital Comet Trails + Curved Silk Filaments
        const pos = [];
        for (let i = 0; i < _nodes.length; i++) {
            const n = _nodes[i];
            const r = Math.max(4, n.rSpring.x) * s;
            const exp = Math.max(0, Math.min(1.2, n.expandSpring.x));
            pos.push({
                x: cx + Math.cos(n.angle) * r,
                y: cy + Math.sin(n.angle) * r,
                angle: n.angle, r: r, dir: n.dir, ch: n.ch, exp: exp, phase: n.wobblePhase
            });
        }

        // Pure orbital comet trails
        const arcSpan = 0.24 * (1.0 + unlockMix * 2.5);
        for (let i = 0; i < pos.length; i++) {
            const p = pos[i];
            const sgn = p.dir >= 0 ? 1 : -1;
            for (let k = 0; k < 10; k++) {
                const f0 = k / 10;
                const f1 = (k + 1) / 10;
                const a0 = p.angle - sgn * f0 * arcSpan;
                const a1 = p.angle - sgn * f1 * arcSpan;
                const fade = (1.0 - f1) * (1.0 - f1);
                ctx.beginPath();
                ctx.moveTo(cx + Math.cos(a0) * p.r, cy + Math.sin(a0) * p.r);
                ctx.lineTo(cx + Math.cos(a1) * p.r, cy + Math.sin(a1) * p.r);
                ctx.strokeStyle = "rgba(" + primary + "," + (fade * 0.34).toFixed(3) + ")";
                ctx.lineWidth = (0.5 + fade * 1.9) * s;
                ctx.stroke();
            }
        }

        // Breathing Curved Bézier Filaments
        if (pos.length > 1) {
            ctx.lineWidth = 1.15 * s;
            for (let i = 0; i < pos.length; i++) {
                const a = pos[i];
                const b = pos[(i + 1) % pos.length];
                const mx = (a.x + b.x) * 0.5;
                const my = (a.y + b.y) * 0.5;
                const bow = 0.22 + 0.08 * Math.sin(time * 1.4 + a.phase);
                const cpx = mx + (cx - mx) * bow;
                const cpy = my + (cy - my) * bow;
                ctx.beginPath();
                ctx.moveTo(a.x, a.y);
                ctx.quadraticCurveTo(cpx, cpy, b.x, b.y);
                ctx.strokeStyle = "rgba(" + secondary + ",0.36)";
                ctx.stroke();
            }
        }

        // Curved Spokes & Spheres (with Character Inside Orb!)
        for (let i = 0; i < pos.length; i++) {
            const p = pos[i];
            const smx = (cx + p.x) * 0.5 + Math.cos(time + p.phase) * 10 * s;
            const smy = (cy + p.y) * 0.5 + Math.sin(time + p.phase) * 10 * s;
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.quadraticCurveTo(smx, smy, p.x, p.y);
            ctx.strokeStyle = "rgba(" + primary + ",0.13)";
            ctx.lineWidth = 0.85 * s;
            ctx.stroke();

            const orbR = (4.4 + p.exp * 10.6) * s;
            const ringR = (9.5 + p.exp * 9.5) * s;

            const og = ctx.createRadialGradient(p.x, p.y, 1, p.x, p.y, ringR * 1.5);
            og.addColorStop(0, "rgba(" + primary + "," + (0.22 + p.exp * 0.12).toFixed(3) + ")");
            og.addColorStop(1, "rgba(" + primary + ",0)");
            ctx.fillStyle = og;
            ctx.beginPath();
            ctx.arc(p.x, p.y, ringR * 1.5, 0, Math.PI * 2);
            ctx.fill();

            ctx.beginPath();
            ctx.arc(p.x, p.y, ringR, 0, Math.PI * 2);
            ctx.strokeStyle = "rgba(" + primary + "," + (0.48 + p.exp * 0.25).toFixed(3) + ")";
            ctx.lineWidth = 1.15 * s;
            ctx.stroke();

            if (p.exp > 0.12) {
                ctx.beginPath();
                ctx.arc(p.x, p.y, orbR, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(13,16,28," + (0.88 * Math.min(1.0, p.exp)).toFixed(3) + ")";
                ctx.fill();
                ctx.strokeStyle = errorMix > 0.2
                    ? "rgba(243,139,168," + Math.min(1.0, p.exp).toFixed(3) + ")"
                    : "rgba(" + primary + "," + (0.86 * Math.min(1.0, p.exp)).toFixed(3) + ")";
                ctx.lineWidth = 1.35 * s;
                ctx.stroke();

                ctx.fillStyle = "rgba(246,248,255," + Math.min(1.0, (p.exp - 0.1) * 1.3).toFixed(3) + ")";
                ctx.font = "600 " + Math.max(10, Math.round(13 * s)) + "px \"" + monoFont + "\"";
                ctx.textAlign = "center";
                ctx.textBaseline = "middle";
                ctx.fillText(p.ch, p.x, p.y + 0.5);
            } else {
                ctx.beginPath();
                ctx.arc(p.x, p.y, orbR, 0, Math.PI * 2);
                ctx.fillStyle = errorMix > 0.2 ? "#f38ba8" : "#f6f8ff";
                ctx.fill();
            }
        }
    }
}
