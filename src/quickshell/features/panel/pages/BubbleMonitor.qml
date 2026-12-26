import QtQuick
import QtQuick.Shapes
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../../"
import "bubble"
import "bubble/BubbleLogic.js" as B

// The System page's Bubble style (panel.styles.system "bubble"), from the Bubble Monitor design (~/Downloads/
// bubble-monitor, Claude Design): this machine as bubbles drifting in space, read once a second by bubble/
// bubble-feed.py (psutil and Hyprland's open windows, read-only) only while the page is shown or full screen.
//   The bubbles: dials for CPU, memory, temperature, network and disk; the busiest processes or the open apps (each
//   app's windows and everything they started, white), picked top left; full screen shows both. They drift on their
//   own, knock with a soft sound (bubble/bloop.wav) and flatten when packed; a held one trails the pointer on the desktop
//   duck's carry spring; drag the empty space to move, the wheel zooms 30–100 % in eased steps of 10 %. Behind them
//   endless space with the black hole (bubble/space/).
//   A tapped bubble's page slides in on the left (60 % of the page, 30 % of the screen full screen) and the camera
//   keeps that bubble in the middle of what is left; another bubble's page, from a tap or the four buttons under the
//   full-screen one (CPU, memory, temperature, disk; the wheel steps through them), takes its place by moving up.
//   (Full screen was removed.)
// The logic (physics, lightning, the charts' lines) is bubble/BubbleLogic.js.
Item {
    id: shell

    property bool active: false             // the page is shown
    property bool preview: false            // the Edit module's live preview: it never goes full screen
    property bool frameless: false
    readonly property bool running: active || full || preview
    readonly property string bump: "bloop"

    // the design's tokens, from the theme
    // the design's tokens, from the theme or as drawn
    readonly property color cBg: ThemeBackend.base
    readonly property color cPanel: ThemeBackend.surface0
    readonly property color cLine: ThemeBackend.surface1
    readonly property color cLine2: ThemeBackend.surface2
    readonly property color cText: ThemeBackend.text
    readonly property color cMuted: ThemeBackend.subtext1
    readonly property color cInk: ThemeBackend.crust
    readonly property color cAccent: lift(ThemeBackend.mauve)
    readonly property color cHot: lift(ThemeBackend.red)
    readonly property color cWarm: lift(ThemeBackend.yellow)
    readonly property color cSky: lift(ThemeBackend.blue)
    readonly property color cMint: lift(ThemeBackend.teal)
    readonly property color cWhite: Qt.lighter(ThemeBackend.text, 1.12)      // the open apps' bubbles
    readonly property color cBolt: Qt.tint(ThemeBackend.text, Qt.alpha(ThemeBackend.blue, 0.35))
    // a data colour bright enough to read on the dark and to carry dark ink: some Matugen palettes make it deep
    function lift(c) {
        const l = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        return l >= 0.5 ? c : Qt.hsla(c.hslHue < 0 ? 0 : c.hslHue, Math.min(1, c.hslSaturation + 0.1), Math.max(c.hslLightness, 0.72), 1);
    }
    readonly property string fMono: ThemeBackend.fontFamily
    readonly property string fDisplay: ThemeBackend.fontFamily

    // full screen was removed (a copy of the old file is in _to_delete/); `full` stays false for the page's layout
    readonly property bool full: false
    readonly property var homeScreen: typeof masterWindow !== "undefined" && masterWindow.screen ? masterWindow.screen : Quickshell.screens[0]
    readonly property real screenW: homeScreen.width
    readonly property real screenH: homeScreen.height

    // the bump sound: four players taken in turn, so knocks close together can overlap
    Item {
        id: monitorBump
        property int next: 0
        readonly property url src: shell.bump !== "" ? Qt.resolvedUrl("bubble/" + shell.bump + ".wav") : ""
        SoundEffect { id: bump0; source: monitorBump.src }
        SoundEffect { id: bump1; source: monitorBump.src }
        SoundEffect { id: bump2; source: monitorBump.src }
        SoundEffect { id: bump3; source: monitorBump.src }
        function play(volume) {
            if (shell.bump === "") return;
            const fx = [bump0, bump1, bump2, bump3][next];
            next = (next + 1) % 4;
            fx.volume = volume;
            fx.play();
        }
    }

    // ---------- the page (in its slot; it moves to the full-screen window and back) ----------
    Item {
        id: pageSlot
        anchors.fill: parent
        Rectangle {
            id: page
            anchors.fill: parent
            clip: true
            radius: (shell.full || shell.frameless) ? 0 : ThemeBackend.clampedBorderRadius
            color: shell.frameless ? "transparent" : shell.cBg
            focus: true

            // ---------- CONFIG (main.js) ----------
            readonly property int tickMs: 1000
            readonly property var worldSize: ({ w: 1265, h: 1080 })    // the design's 1100 × 940, 15 % roomier
            readonly property real zoomMin: 0.3
            readonly property real zoomMax: 1
            readonly property real smoothTau: 0.3
            readonly property real hotCpu: 45
            readonly property int maxProcs: 12
            readonly property int linger: 8000          // ms a process stays after leaving the busiest
            readonly property var kindLabel: ({ app: "App", dev: "Dev", sys: "System" })
            function kindColor(k) { return k === "dev" ? shell.cAccent : k === "sys" ? shell.cMuted : shell.cText; }
            function metricColor(key) { return key === "cpu" ? shell.cAccent : key === "mem" ? shell.cText : key === "temp" ? shell.cWarm : key === "disk" ? shell.cMint : shell.cSky; }
            function procR(cpu) { return 24 + Math.sqrt(Math.max(0, cpu)) * 7.5; }

            // ---------- state ----------
            property var world: new B.World(worldSize.w, worldSize.h, { attract: 0 })     // they drift, nothing pulls
            property real worldW: worldSize.w
            property real worldH: worldSize.h
            onWorldWChanged: world.w = worldW
            onWorldHChanged: world.h = worldH
            property var source: null
            property real bumpAt: 0
            readonly property color fg: shell.cText
            readonly property color fgAccent: ov ? ov.color : shell.cAccent
            property var ms: ({
                snap: null, live: true, pausedAt: 0, lastTick: Date.now(), stressUntil: 0,
                cores: B.fill(16, () => ({ t: 0, v: 0 })),
                hist: B.fill(62, () => 0), tempHist: B.fill(62, () => 50), up: B.fill(44, () => 0), down: B.fill(44, () => 0),
                temp: { t: 50, v: 50 }, apps: { t: 0, v: 0 }, cache: { t: 0, v: 0 }, netU: { t: 0, v: 0 }, netD: { t: 0, v: 0 },
                maxU: 10, maxD: 40, camT: null, press: null, pan: null, open: null, period: 1000,
                dR: { t: 0, v: 0 }, dW: { t: 0, v: 0 }, dRh: B.fill(44, () => 0), dWh: B.fill(44, () => 0), maxDR: 5, maxDW: 5
            })
            property real camX: 0
            property real camY: 0
            property real camZ: 0.7
            property int tick: 0                 // bumped every frame; what the bubbles redraw by
            // what the top bar, the dials and the overlay show (set each frame)
            property real vAvg: 0
            property real vTemp: 50
            property real vMem: 0
            property real vTotal: 8
            property string upTxt: "—"
            // What the field shows besides the dials: in the panel's page either the busiest processes or the open apps
            // (the switch by the full-screen button); full screen, both.
            property string mode: "procs"
            readonly property bool showProcs: mode === "procs" || shell.full
            readonly property bool showApps: mode === "apps" || shell.full
            onShowProcsChanged: refill()
            onShowAppsChanged: refill()
            function refill() { closeNow(); if (ms.snap) { reconcileProcs(ms.snap.procs); reconcileApps(ms.snap.apps || []); } }
            property real vDisk: 0                   // the drives' used share
            property var battery: null               // { pct, plugged } (none without a battery)
            // The open bubble's page (details()), worked out again four times a second or when another bubble opens:
            // building it every frame remade every row of the page each frame (the stutter in full screen). What
            // moves every frame reads `phase` (how far it is to the next sample) instead.
            property var info: null
            property string infoId: ""
            property real infoAt: 0
            property real phase: 0
            // where the scan dot is: it moves on at the samples' real pace, and each sample takes one run off, so it
            // never jumps (a little past 1 while a sample is late, a little below 0 after one came early)
            property real sweep: 0
            property int swapDir: 1                  // which way the next page change moves: 1 up, -1 down
            property var ov: null                // the open bubble's page: header and everything its page draws

            ListModel { id: bubbles }           // { nid } of every bubble on the field, in the world's order
            property var bubbleItems: ({})          // nid → its Bubble (each registers itself)
            function dialFrac(k) {
                return B.clamp(k === "cpu" ? vAvg / 100 : k === "mem" ? vMem / vTotal : k === "temp" ? (vTemp - 30) / 70
                             : k === "disk" ? vDisk : ms.netD.v / 120, 0.01, 1);
            }
            function dialText(k) {
                return k === "cpu" ? Math.round(vAvg) + "%" : k === "mem" ? vMem.toFixed(1) + "G" : k === "temp" ? Math.round(vTemp) + "°"
                     : k === "disk" ? Math.round(vDisk * 100) + "%" : ms.netD.v.toFixed(0) + "M";
            }

            // ---------- data in ----------
            function makeSource() { source = { kind: "live" }; }
            Process {
                id: feed
                running: shell.running
                // stopped on its own while the page is shown: start it again a moment later
                onExited: if (shell.running) feedRestart.restart()
                command: ["python3", decodeURIComponent(Qt.resolvedUrl("bubble/bubble-feed.py").toString().replace("file://", "")), "1"]
                stdout: SplitParser {
                    onRead: (line) => {
                        let snap = null;
                        try { snap = JSON.parse(line); } catch (e) { return; }
                        if (snap && !snap.error && page.source && page.source.kind === "live") page.onSnapshot(snap);
                    }
                }
            }

            Timer { id: feedRestart; interval: 1000; onTriggered: if (shell.running && !feed.running) feed.running = true }

            function onSnapshot(snap) {
                const st = ms;
                if (!st.live) return;
                const n = snap.cpu.cores.length;
                if (st.cores.length !== n) st.cores = B.fill(n, () => ({ t: 0, v: 0 }));
                if (!st.snap) {           // first sample: start graphs and dials at real values instead of zero
                    const a0 = snap.cpu.cores.reduce((a, b) => a + b, 0) / n;
                    st.hist.fill(a0); st.tempHist.fill(snap.tempC); st.up.fill(snap.net.upMBs); st.down.fill(snap.net.downMBs);
                    snap.cpu.cores.forEach((v, i) => { st.cores[i].v = v; });
                    st.temp.v = snap.tempC; st.apps.v = snap.mem.appsGB; st.cache.v = snap.mem.cacheGB;
                }
                st.snap = snap;
                snap.cpu.cores.forEach((v, i) => { st.cores[i].t = v; });
                const avg = snap.cpu.cores.reduce((a, b) => a + b, 0) / n;
                const push = (arr, v) => { arr.push(v); arr.shift(); };
                push(st.hist, avg); push(st.tempHist, snap.tempC); push(st.up, snap.net.upMBs); push(st.down, snap.net.downMBs);
                st.temp.t = snap.tempC; st.apps.t = snap.mem.appsGB; st.cache.t = snap.mem.cacheGB; st.netU.t = snap.net.upMBs; st.netD.t = snap.net.downMBs;
                if (snap.disk) {
                    st.dR.t = snap.disk.readMBs; st.dW.t = snap.disk.writeMBs;
                    push(st.dRh, snap.disk.readMBs); push(st.dWh, snap.disk.writeMBs);
                    const used = snap.disk.drives.reduce((a, d) => a + d.usedGB, 0), total = snap.disk.drives.reduce((a, d) => a + d.totalGB, 0);
                    vDisk = total > 0 ? used / total : 0;
                }
                battery = snap.battery || null;
                reconcileProcs(snap.procs);
                reconcileApps(snap.apps || []);
                sweep = Math.max(-0.3, sweep - 1);
                const gap = Date.now() - st.lastTick;
                if (gap > 300 && gap < 3000) st.period += (gap - st.period) * 0.3;
                st.lastTick = Date.now();
            }

            function addNode(props) {
                const n = world.add(props);
                bubbles.append({ nid: n.id });
                return n;
            }
            function seedMetrics() {
                [{ id: "cpu", name: "CPU", r0: 70 }, { id: "mem", name: "Memory", r0: 60 }, { id: "temp", name: "Thermal", r0: 54 }, { id: "net", name: "Network", r0: 54 },
                 { id: "disk", name: "Disk", r0: 52 }]
                    .forEach((m, i) => {
                        const cell = (i * 7) % 16;
                        addNode({ id: m.id, type: "metric", key: m.id, name: m.name, rT: m.r0,
                                  x: ((cell % 4) + 0.5) * world.w / 4, y: (Math.floor(cell / 4) + 0.5) * world.h / 4 });
                    });
            }
            // keep the process bubbles in step with the latest snapshot (keyed by pid)
            function reconcileProcs(procs) {
                const now = Date.now();
                if (!showProcs) {
                    for (const n of world.nodes) if (n.type === "proc" && !n.dying) n.dying = now;
                    return;
                }
                const top = procs.slice().sort((a, b) => b.cpu - a.cpu).slice(0, maxProcs);
                const seen = {};
                let slot = world.nodes.length;
                for (const p of top) {
                    const id = "p" + p.pid; seen[id] = true;
                    let n = world.find(id);
                    if (!n || n.dying) {
                        if (n) world.nodes = world.nodes.filter(x => x !== n);
                        const cell = (slot++ * 7) % 16;
                        n = addNode({ id: id, type: "proc", pid: p.pid, cpu: p.cpu, rT: procR(p.cpu),
                                      x: ((cell % 4) + 0.5) * world.w / 4 + (Math.random() - 0.5) * 140,
                                      y: (Math.floor(cell / 4) + 0.5) * world.h / 4 + (Math.random() - 0.5) * 120,
                                      vx: (Math.random() - 0.5) * 80, vy: (Math.random() - 0.5) * 80 });
                    }
                    Object.assign(n, { name: p.name, cmd: p.cmd, user: p.user, memMB: p.memMB, state: p.state, kind: B.classify(p.name, p.user),
                                       cpuT: p.cpu, paused: p.state === "T", h: (n.h || B.fill(32, () => p.cpu)), outSince: 0,
                                       threads: p.threads, started: p.started, cpuSec: p.cpuSec, readMB: p.readMB, writeMB: p.writeMB });
                    n.h.push(p.cpu); n.h.shift();
                }
                // Dropped out of the busiest: it stays, easing down, until it has been out for `linger` (a process near
                // the cut would otherwise pop in and out every second); the open bubble stays while its page is open.
                // Still in the snapshot below the top: its numbers keep coming.
                const byPid = {};
                for (const p of procs) byPid["p" + p.pid] = p;
                for (const n of world.nodes) {
                    if (n.type !== "proc" || seen[n.id] || n.dying) continue;
                    const p = byPid[n.id];
                    if (p) { n.cpuT = p.cpu; n.memMB = p.memMB; n.state = p.state; n.paused = p.state === "T";
                             if (p.threads !== undefined) Object.assign(n, { threads: p.threads, cpuSec: p.cpuSec, readMB: p.readMB, writeMB: p.writeMB }); }
                    else n.cpuT *= 0.7;
                    n.h.push(n.cpuT); n.h.shift();
                    if (!n.outSince) n.outSince = now;
                    if (now - n.outSince > linger && !(ms.open && ms.open.id === n.id)) n.dying = now;
                }
                // and the field never holds more than a few over maxProcs: the quietest lingering ones go first
                const procNodes = world.nodes.filter(x => x.type === "proc" && !x.dying);
                const extra = procNodes.length - (maxProcs + 4);
                if (extra > 0) procNodes.filter(x => !seen[x.id] && !(ms.open && ms.open.id === x.id))
                                       .sort((a, b) => a.cpuT - b.cpuT).slice(0, extra).forEach(x => x.dying = now);
            }

            // The world's size: the full screen's is the whole screen at 50 %. Growing, the bubbles keep their places
            // round the middle; shrinking, their places scale down with it (none is cut off at a wall), and a few
            // quick steps part the ones that came too close.
            function resizeWorld(w, h) {
                const w0 = world.w, h0 = world.h, grow = w >= w0;
                for (const n of world.nodes) {
                    if (grow) { n.x += (w - w0) / 2; n.y += (h - h0) / 2; }
                    else { n.x *= w / w0; n.y *= h / h0; }
                }
                worldW = w; worldH = h;
                world.w = w; world.h = h;
                ms.camT = null; ms.camBack = null; ms.press = null; ms.pan = null; world.dragTarget = null;
                if (!grow) for (let i = 0; i < 8; i++) world.step(0.016, Date.now());
            }

            // one bubble per open app (its windows' class), white, sized by all its processes' CPU together
            function reconcileApps(apps) {
                const now = Date.now(), seen = {};
                let slot = world.nodes.length;
                if (showApps) for (const a of apps) {
                    const id = "a" + a.cls; seen[id] = true;
                    let n = world.find(id);
                    if (!n || n.dying) {
                        if (n) world.nodes = world.nodes.filter(x => x !== n);
                        const cell = (slot++ * 7 + 3) % 16;
                        n = addNode({ id: id, type: "group", cpu: a.cpu, rT: procR(a.cpu),
                                      x: ((cell % 4) + 0.5) * world.w / 4 + (Math.random() - 0.5) * 140,
                                      y: (Math.floor(cell / 4) + 0.5) * world.h / 4 + (Math.random() - 0.5) * 120,
                                      vx: (Math.random() - 0.5) * 80, vy: (Math.random() - 0.5) * 80 });
                    }
                    Object.assign(n, { name: a.name, cls: a.cls, cpuT: a.cpu, memMB: a.memMB, windows: a.windows, ws: a.ws, titles: a.titles,
                                       procCount: a.procCount, procs: a.procs, h: (n.h || B.fill(32, () => a.cpu)) });
                    n.h.push(a.cpu); n.h.shift();
                }
                // a closed app goes (its page stays open until closed)
                for (const n of world.nodes)
                    if (n.type === "group" && !seen[n.id] && !n.dying && !(ms.open && ms.open.id === n.id)) n.dying = now;
            }

            // ---------- interaction ----------
            function toWorld(p) { return { x: (p.x - camX) / camZ, y: (p.y - camY) / camZ }; }
            function grab() {
                const p = ms.press; if (!p) return;
                const n = world.find(p.id); p.drag = true;
                if (n) { n.grab = true; n.w = Math.min(0.22, n.w + 0.12); world.dragTarget = { x: p.wx, y: p.wy }; }
            }
            function release() {
                for (const n of world.nodes) if (n.grab) { n.grab = false; n.vx = B.clamp(n.vx, -1400, 1400); n.vy = B.clamp(n.vy, -1400, 1400); }
                ms.press = null; world.dragTarget = null;
            }
            // one step of 10 % in (dir 1) or out (-1) around p, eased toward (steps add up while it moves)
            function zoomStep(p, dir) {
                const base = ms.camT ? ms.camT : { x: camX, y: camY, z: camZ };
                const z1 = B.clamp(Math.round((base.z + dir * 0.1) * 10) / 10, zoomMin, zoomMax);
                if (z1 === base.z) return;
                zoomAt(p, z1 / base.z, true);
            }
            property real wheelAcc: 0
            function zoomAt(p, f, animate) {
                const base = animate && ms.camT ? ms.camT : { x: camX, y: camY, z: camZ };
                const z1 = B.clamp(base.z * f, zoomMin, zoomMax);
                const wx = (p.x - base.x) / base.z, wy = (p.y - base.y) / base.z;
                const t = { x: p.x - wx * z1, y: p.y - wy * z1, z: z1 };
                if (animate) ms.camT = t; else { ms.camT = null; camX = t.x; camY = t.y; camZ = t.z; }
            }
            function fitCam() {
                const z = B.clamp(Math.floor(Math.min(field.width / world.w, field.height / world.h) * 10 + 0.001) / 10, zoomMin, zoomMax);
                return { x: (field.width - world.w * z) / 2, y: (field.height - world.h * z) / 2, z: z };
            }

            // ---------- the overlay ----------
            function openNode(n) {
                release();
                ms.open = { id: n.id, node: n, prog: 0, dir: 1, x: 0, y: 0, r: 30, kind: kindOf(n) };
                page.forceActiveFocus();
            }
            function closeOverlay() { if (ms.open) ms.open.dir = -1; }
            function closeNow() { ms.open = null; ov = null; }
            // the open bubble's own page in place of another's (a moon of RAM is a process)
            // (with the side panel open the panel stays and shows the other bubble; the camera goes over to it)
            function openId(id) {
                const n = world.find(id);
                if (!n || n.dying) return;
                if (ms.open && ms.open.dir > 0) {
                    if (ms.open.id !== id) Object.assign(ms.open, { id: n.id, node: n, kind: kindOf(n) });
                    return;
                }
                ms.open = null;
                openNode(n);
            }
            property real clock: 0
            Keys.onEscapePressed: { if (ms.open) closeOverlay(); }
            // ---------- frame loop ----------
            FrameAnimation {
                running: page.visible && shell.running
                onTriggered: page.frame(Math.min(0.033, frameTime))
            }
            function frame(dt) {
                const st = ms, now = Date.now(), k = B.smoothK(dt, smoothTau);
                if (st.live) {
                    for (const c of st.cores) c.v += (c.t - c.v) * k;
                    for (const o of [st.temp, st.apps, st.cache, st.netU, st.netD, st.dR, st.dW]) o.v += (o.t - o.v) * k;
                    for (const n of world.nodes) if (n.type === "proc" || n.type === "group") n.cpu += ((n.paused ? 0 : n.cpuT) - n.cpu) * k;
                    st.maxDR += (Math.max(5, ...st.dRh) - st.maxDR) * k;
                    st.maxDW += (Math.max(5, ...st.dWh) - st.maxDW) * k;
                    st.maxU += (Math.max(10, ...st.up) - st.maxU) * k;
                    st.maxD += (Math.max(40, ...st.down) - st.maxD) * k;
                }
                if (st.press && !st.press.drag && now - st.press.t0 > 220) grab();
                // Glass + Dive: the camera comes close (100 %) and keeps the open bubble in the middle of the UI (the card
                // covers its lower part); closing, it goes back to where it was
                if (st.open) {
                    if (!st.camBack) st.camBack = { x: camX, y: camY, z: camZ };
                    const n = world.find(st.open.id);
                    if (n && st.open.dir > 0) {
                        // close in (100 %), the bubble in the middle of the whole UI, the card over its lower part
                        const z = zoomMax;
                        const cx = glassCard.width + (field.width - glassCard.width) / 2;     // the middle of what the panel leaves
                        st.camT = { x: cx - n.x * z, y: page.height / 2 - field.y - n.y * z, z: z };
                    } else if (st.camBack) { st.camT = st.camBack; }
                } else if (st.camBack && !st.open) { st.camT = st.camBack; st.camBack = null; }
                if (st.camT) {
                    const kc = B.smoothK(dt, 0.12), t = st.camT;
                    camX += (t.x - camX) * kc; camY += (t.y - camY) * kc; camZ += (t.z - camZ) * kc;
                    if (Math.abs(t.z - camZ) < 0.001 && Math.abs(t.x - camX) < 0.3 && !st.open) st.camT = null;
                }
                if (st.open) {
                    st.open.prog = B.clamp(st.open.prog + st.open.dir * dt / 0.5, 0, 1);
                    if (st.open.dir < 0 && st.open.prog === 0) st.open = null;
                }
                for (const n of world.nodes) if (n.type === "proc" || n.type === "group") n.rT = procR(n.cpu);
                world.step(dt, now);
                // the hardest bump of this step, if it is a real knock and the last sound has had a moment
                if (shell.bump !== "" && world.hits.length) {
                    const hit = Math.max(...world.hits);
                    if (hit > 5 && now - bumpAt > 60) { bumpAt = now; monitorBump.play(B.clamp(0.22 + hit / 420, 0.22, 0.85)); }
                }

                // the field's bubbles follow the world (removed ones shrank out already)
                for (let i = bubbles.count - 1; i >= 0; i--) if (!world.find(bubbles.get(i).nid)) bubbles.remove(i);
                for (const n of world.nodes) { const it = bubbleItems[n.id]; if (it) it.sync(n); }

                // the numbers everything shows
                vAvg = st.cores.reduce((a, x) => a + x.v, 0) / st.cores.length;
                vTemp = st.temp.v;
                vMem = st.apps.v + st.cache.v * 0.25;
                vTotal = st.snap ? (st.snap.mem.totalExactGB || st.snap.mem.totalGB) : 8;
                if (st.snap) upTxt = B.fmtSpan(st.snap.uptimeSec);
                phase = B.clamp((now - st.lastTick) / tickMs, 0, 1);
                sweep = Math.min(1.2, sweep + dt * 1000 / st.period);
                if (st.open) {
                    if (st.open.id !== infoId || now - infoAt > 250) {
                        info = Object.assign(details(world.find(st.open.id) || st.open.node, now), { id: st.open.id });
                        infoId = st.open.id; infoAt = now;
                    }
                } else if (info) { info = null; infoId = ""; }
                ov = st.open ? overlay(now) : null;
                clock = now / 1000;
                tick++;
            }

            // the open page: where its colour spreads from, how far it is open, and all it shows
            function overlay(now) {
                const o = ms.open, n = world.find(o.id) || o.node;
                if (world.nodes.indexOf(n) >= 0) { o.x = camX + n.x * camZ; o.y = field.y + camY + n.y * camZ; o.r = n.ef * camZ; }
                return Object.assign({}, info, {
                    id: o.id, x: o.x, y: o.y, r: o.r, R: B.lerp(o.r, Math.hypot(page.width, page.height) * 1.05, B.easeIO(o.prog)),
                    co: B.clamp((o.prog - 0.5) / 0.35, 0, 1), opening: o.dir > 0, prog: o.prog, e: B.easeIO(o.prog)
                });
            }
            function kindOf(n) { return n.type === "metric" ? n.key : n.type === "group" ? "group" : "app"; }

            // Everything a bubble's page shows, the same order for each: title and a line under it, the number, how it
            // looks (a chart, bars or a gauge), facts in two columns (those marked full only full screen) and lists
            // (`panel`: how many rows fit the panel's page). The rest feeds the other inside styles.
            function details(n, now) {
                const st = ms, kind = kindOf(n);
                const phase = B.clamp((now - st.lastTick) / tickMs, 0, 1);
                const snap = st.snap || { cpu: { threads: st.cores.length, model: "", freqGHz: 0, load: [0, 0, 0], procCount: 0 },
                                          mem: { swapGB: 0, swapTotalGB: 0, freeGB: 0 }, net: { iface: "", sentGB: 0, recvGB: 0 }, sensors: [] };
                const sensors = snap.sensors || [];
                const coreTemps = sensors.filter(x => x.label.startsWith("Core"));
                const hottest = coreTemps.length ? Math.max(...coreTemps.map(x => x.c)) : vTemp;
                const liveProcs = world.nodes.filter(x => x.type === "proc" && !x.dying);
                const disk = snap.disk || { readGB: 0, writtenGB: 0, drives: [] };
                const one = v => v.toFixed(v < 10 ? 1 : 0);
                const mb = v => v.toFixed(v < 10 ? 1 : 0) + " MB/s";
                const known = v => v === undefined || v === null ? "—" : v;
                const color = n.type === "metric" ? metricColor(n.key) : n.type === "group" ? shell.cWhite : kindColor(n.kind);
                const procRow = (p, val, frac) => ({ id: world.find(p.id || ("p" + p.pid)) ? (p.id || "p" + p.pid) : "", name: p.name, val: val, frac: frac });
                const memFree = snap.mem.freeGB !== undefined ? snap.mem.freeGB : Math.max(0, vTotal - st.apps.v - st.cache.v);
                const rank = n.type === "proc" ? liveProcs.slice().sort((a, b) => b.cpuT - a.cpuT).indexOf(n) + 1 : 0;
                const d = {
                    kind: kind, color: color, phase: phase, title: n.name || "", sub: "", num: "", unit: "", note: "",
                    facts: [], list: null, list2: null,
                    // what the kinds' looks draw
                    peak: Math.max(...st.hist), hist: st.hist, cores: st.cores.map(x => x.v),
                    memApps: st.apps.v, memCache: st.cache.v, memFree: memFree,
                    topMem: liveProcs.slice().sort((a, b) => b.memMB - a.memMB).slice(0, 10).map(p => ({ id: p.id, name: p.name, memMB: p.memMB })),
                    tempPeak: Math.max(...st.tempHist), tempAvg: st.tempHist.reduce((a, b) => a + b, 0) / st.tempHist.length,
                    netPeak: Math.max(...st.down)
                };
                if (kind === "cpu") {
                    d.sub = snap.cpu.model.replace(/\(R\)|\(TM\)|CPU |@.*$/g, "").replace(/\s+/g, " ").trim() + ", " + snap.cpu.threads + " threads";
                    d.num = String(Math.round(vAvg)); d.unit = "%";
                    d.facts = [{ lbl: "Clock", val: snap.cpu.freqGHz.toFixed(2) + " GHz" }, { lbl: "Peak (1 min)", val: Math.round(d.peak) + "%" },
                               { lbl: "Processes", val: String(snap.cpu.procCount || 0), full: true },
                               { lbl: "Busy threads", val: st.cores.filter(x => x.v > 50).length + " of " + st.cores.length, full: true }];
                    d.list = { title: "Top processes", panel: 3, rows: liveProcs.slice().sort((a, b) => b.cpu - a.cpu).slice(0, 8)
                                   .map(p => procRow(p, one(p.cpu) + "%", p.cpu / 100)) };
                } else if (kind === "mem") {
                    d.sub = vTotal.toFixed(1) + " GB installed"; d.num = vMem.toFixed(1); d.unit = "GB";
                    d.facts = [{ lbl: "In use", val: Math.round(vMem / vTotal * 100) + "%" },
                               { lbl: "Swap", val: snap.mem.swapGB.toFixed(1) + " / " + (snap.mem.swapTotalGB || 0).toFixed(1) + " GB" }];
                    const top = d.topMem, max = top.length ? Math.max(1, top[0].memMB) : 1;
                    d.list = { title: "Top processes", panel: 5, rows: top.map(p => procRow(p, B.fmtMem(p.memMB), p.memMB / max)) };
                } else if (kind === "temp") {
                    d.sub = vTemp > 80 ? "Hot" : vTemp > 65 ? "Warm" : "Cool"; d.num = String(Math.round(vTemp)); d.unit = "°C";
                    const ssd = sensors.find(x => x.label === "SSD");
                    d.facts = [{ lbl: "Peak (1 min)", val: Math.round(d.tempPeak) + "°C" }, { lbl: "Average (1 min)", val: Math.round(d.tempAvg) + "°C" },
                               { lbl: "Hottest core", val: Math.round(hottest) + "°C" }, { lbl: "SSD", val: ssd ? Math.round(ssd.c) + "°C" : "—" }];
                    d.list = { title: "Sensors", panel: 4, rows: sensors.map(x => ({ name: x.label, val: Math.round(x.c) + "°C", frac: (x.c - 20) / 80 })) };
                } else if (kind === "net") {
                    d.sub = snap.net.iface; d.num = one(st.netD.v); d.unit = "MB/s down";
                    d.legend = ["Up", "Down"]; d.io = { up: st.up, down: st.down, maxUp: st.maxU, maxDown: st.maxD };
                    d.facts = [{ lbl: "Down", val: mb(st.netD.v) }, { lbl: "Up", val: mb(st.netU.v) },
                               { lbl: "Peak down (1 min)", val: mb(d.netPeak) }, { lbl: "Peak up (1 min)", val: mb(Math.max(...st.up)) },
                               { lbl: "Received in all", val: (snap.net.recvGB || 0).toFixed(2) + " GB", full: true },
                               { lbl: "Sent in all", val: (snap.net.sentGB || 0).toFixed(2) + " GB", full: true }];
                } else if (kind === "disk") {
                    const used = disk.drives.reduce((a, x) => a + x.usedGB, 0), total = disk.drives.reduce((a, x) => a + x.totalGB, 0);
                    d.sub = Math.round(used) + " of " + Math.round(total) + " GB"; d.num = String(Math.round(vDisk * 100)); d.unit = "% used";
                    d.legend = ["Read", "Write"]; d.io = { up: st.dRh, down: st.dWh, maxUp: st.maxDR, maxDown: st.maxDW };
                    d.facts = [{ lbl: "Read", val: mb(st.dR.v) }, { lbl: "Write", val: mb(st.dW.v) },
                               { lbl: "Read in all", val: (disk.readGB || 0).toFixed(1) + " GB", full: true },
                               { lbl: "Written in all", val: (disk.writtenGB || 0).toFixed(1) + " GB", full: true }];
                    d.list = { title: "Drives", rows: disk.drives.map(x => ({ name: x.mount, val: Math.round(x.usedGB) + " / " + Math.round(x.totalGB) + " GB",
                                                                              frac: x.usedGB / Math.max(1, x.totalGB) })) };
                } else if (kind === "app") {
                    d.sub = "PID " + n.pid + ", " + kindLabel[n.kind] + ", " + n.user;
                    d.num = n.paused ? "0" : one(n.cpu); d.unit = "% CPU"; d.hist = n.h.slice(-30);
                    d.facts = [{ lbl: "Memory", val: B.fmtMem(n.memMB) }, { lbl: "State", val: n.dying ? "Ended" : n.paused ? "Paused" : n.cpu > 5 ? "Running" : "Sleeping" },
                               { lbl: "Rank by CPU", val: rank + " of " + liveProcs.length }, { lbl: "Threads", val: String(known(n.threads)) },
                               { lbl: "Started", val: n.started ? B.fmtAgo(Date.now() / 1000 - n.started) : "—" },
                               { lbl: "CPU time", val: n.cpuSec === undefined || n.cpuSec === null ? "—" : B.fmtSpan(n.cpuSec, true) },
                               { lbl: "Disk read", val: n.readMB === undefined || n.readMB === null ? "—" : B.fmtMem(n.readMB), full: true },
                               { lbl: "Disk written", val: n.writeMB === undefined || n.writeMB === null ? "—" : B.fmtMem(n.writeMB), full: true }];
                } else if (kind === "group") {
                    d.sub = n.windows + (n.windows === 1 ? " window" : " windows") + (n.ws && n.ws.length ? ", workspace " + n.ws.join(", ") : "");
                    d.num = one(n.cpu); d.unit = "% CPU"; d.hist = (n.h || []).slice(-30);
                    d.facts = [{ lbl: "Memory", val: B.fmtMem(n.memMB) }, { lbl: "Processes", val: String(n.procCount) }];
                    const procs = n.procs || [], max = Math.max(1, ...procs.map(p => p.memMB));
                    d.list2 = { title: "Windows", full: true, rows: (n.titles || []).map(t => ({ name: t || "Untitled" })) };
                    d.list = { title: "Processes", panel: 3, rows: procs.map(p => procRow(p, B.fmtMem(p.memMB) + ", " + one(p.cpu) + "%", p.memMB / max)) };
                }
                return d;
            }

            Component.onCompleted: {
                makeSource();
                const z = 0.7;
                camX = shell.width / 2 - world.w / 2 * z; camY = shell.height / 2 - world.h / 2 * z; camZ = z;
                seedMetrics();
            }

            // ================================================================================================================
            // the field
            // ================================================================================================================
            Item {
                id: field
                y: 0
                width: parent.width; height: parent.height - y
                clip: true

                // Space, endless: a deep ground, far stars, the black hole, near stars. Each layer moves a part of what
                // the camera does (the farther, the less) and grows a little with the zoom, so a drag reads as travel.
                Item {
                    id: space
                    anchors.fill: parent
                    // how far the world's centre is from the view's: the background's centre follows it (a part of it)
                    readonly property real panX: page.camX + page.worldW / 2 * page.camZ - field.width / 2
                    readonly property real panY: page.camY + page.worldH / 2 * page.camZ - field.height / 2
                    readonly property real zoomT: (page.camZ - page.zoomMin) / (page.zoomMax - page.zoomMin)
                    Rectangle { anchors.fill: parent; visible: !shell.frameless; color: Qt.darker(ThemeBackend.base, 1.2) }
                    BubbleStarLayer { spaceRef: space; source: Qt.resolvedUrl("bubble/space/stars-far.png"); depth: 0.1; grow: 0.06 }
                    Image {
                        readonly property real k: 0.85 + 0.15 * space.zoomT
                        width: 1150 * 0.7 * k; height: 640 * 0.7 * k
                        x: (field.width - width) / 2 + space.panX * 0.18
                        y: (field.height - height) / 2 + space.panY * 0.18
                        source: "bubble/space/black-hole.png"
                        asynchronous: true
                        smooth: true
                    }
                    BubbleStarLayer { spaceRef: space; source: Qt.resolvedUrl("bubble/space/stars-near.png"); depth: 0.3; grow: 0.14 }
                }
                // the world, under the camera
                Item {
                    id: worldItem
                    width: page.world.w; height: page.world.h
                    transform: [ Scale { xScale: page.camZ; yScale: page.camZ }, Translate { x: page.camX; y: page.camY } ]

                    // lightning
                    Shape {
                        id: boltShape
                        anchors.fill: parent
                        readonly property var bolts: { page.tick; return page.world.bolts; }
                        ShapePath { strokeColor: Qt.alpha(shell.cSky, 0.22); strokeWidth: 7; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: (boltShape.bolts.mid + boltShape.bolts.strong) || "M0,0" } }
                        ShapePath { strokeColor: Qt.alpha(shell.cBolt, 0.35); strokeWidth: 1; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: boltShape.bolts.weak || "M0,0" } }
                        ShapePath { strokeColor: Qt.alpha(shell.cBolt, 0.7); strokeWidth: 1.4; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: boltShape.bolts.mid || "M0,0" } }
                        ShapePath { strokeColor: Qt.lighter(shell.cBolt, 1.05); strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: boltShape.bolts.strong || "M0,0" } }
                    }

                    Repeater {
                        model: bubbles
                        delegate: BubbleNode { pageRef: page; shellRef: shell }
                    }
                }

                // taps, holds, drags and the wheel
                MouseArea {
                    id: fieldMa
                    anchors.fill: parent
                    z: -1
                    acceptedButtons: Qt.LeftButton
                    cursorShape: { page.tick; return (page.ms.pan || (page.ms.press && page.ms.press.drag)) ? Qt.ClosedHandCursor : Qt.OpenHandCursor; }
                    onPressed: (m) => {
                        const p = { x: m.x, y: m.y }, w = page.toWorld(p), st = page.ms;
                        const n = page.world.hit(w.x, w.y);
                        st.camT = null;
                        if (n) st.press = { id: n.id, sx: p.x, sy: p.y, wx: w.x, wy: w.y, t0: Date.now(), drag: false };
                        else st.pan = { sx: p.x, sy: p.y, cx: page.camX, cy: page.camY };
                        page.forceActiveFocus();
                    }
                    onPositionChanged: (m) => {
                        const p = { x: m.x, y: m.y }, st = page.ms;
                        if (st.press) {
                            const w = page.toWorld(p); st.press.wx = w.x; st.press.wy = w.y;
                            if (!st.press.drag && Math.hypot(p.x - st.press.sx, p.y - st.press.sy) > 6) page.grab();
                            if (st.press && st.press.drag) page.world.dragTarget = { x: w.x, y: w.y };
                        } else if (st.pan) {
                            page.camX = st.pan.cx + p.x - st.pan.sx; page.camY = st.pan.cy + p.y - st.pan.sy;
                        }
                    }
                    onReleased: {
                        const st = page.ms;
                        if (st.press) {
                            if (!st.press.drag) { const n = page.world.find(st.press.id); st.press = null; if (n) page.openNode(n); }
                            else page.release();
                        }
                        st.pan = null;
                    }
                    onCanceled: { page.release(); page.ms.pan = null; }
                    onWheel: (w) => {
                        // a wheel click (or a swipe's worth) is one 10 % step
                        page.wheelAcc += w.angleDelta.y;
                        while (Math.abs(page.wheelAcc) >= 120) {
                            page.zoomStep({ x: w.x, y: w.y }, page.wheelAcc > 0 ? 1 : -1);
                            page.wheelAcc -= page.wheelAcc > 0 ? 120 : -120;
                        }
                    }
                }

            }

            // Processes or open apps, top left (the panel's page only; full screen shows both): the mark slides to the
            // one picked. Out of the way while a page is open on the left.
            Rectangle {
                z: 20
                visible: !shell.full
                x: 12; y: 12
                width: modeRow.implicitWidth + 8; height: 40; radius: 20
                color: Qt.alpha(shell.cBg, 0.82)
                opacity: 1 - glass.e
                Rectangle {
                    readonly property Item on: page.mode === "apps" ? appsSeg : procsSeg
                    x: modeRow.x + on.x; y: modeRow.y
                    width: on.width; height: 32; radius: 16
                    color: Qt.alpha(shell.cText, 0.16)
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }
                Row {
                    id: modeRow
                    anchors.centerIn: parent
                    BubbleModeSeg { id: procsSeg; pageRef: page; shellRef: shell; label: "Processes"; value: "procs" }
                    BubbleModeSeg { id: appsSeg; pageRef: page; shellRef: shell; label: "Apps"; value: "apps" }
                }
            }
            // the top-right corner the battery and what is under it hang from
            Item {
                id: fullBtn
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                width: 0; height: 40
            }
            // the battery beside it, the size of the button: a drawn battery lying down (as on the System page's
            // Graphs), filled to the charge, the percentage under it
            Rectangle {
                z: 40          // above an open page's dimming, so they still work
                visible: !!page.battery
                anchors.right: fullBtn.left; anchors.rightMargin: 0; anchors.verticalCenter: fullBtn.verticalCenter
                width: 40; height: 40; radius: 20
                color: Qt.alpha(shell.cBg, 0.82)
                readonly property real pct: page.battery ? page.battery.pct : 0
                readonly property bool low: pct <= 20 && !(page.battery && page.battery.plugged)
                Item {
                    id: batGlyph
                    x: (parent.width - width) / 2; y: 8
                    width: 24; height: 12
                    Rectangle {
                        width: parent.width - 3; height: parent.height
                        radius: 3.5; color: "transparent"
                        border.width: 1.5; border.color: Qt.alpha(shell.cText, 0.55)
                        Rectangle {
                            x: 2.5; y: 2.5; height: parent.height - 5; radius: 1.5
                            width: Math.max(2, (parent.width - 5) * parent.parent.parent.pct / 100)
                            color: parent.parent.parent.low ? shell.cHot : shell.cAccent
                            Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                        }
                        Text { anchors.centerIn: parent; visible: !!(page.battery && page.battery.plugged); text: "󱐋"; font.family: ThemeBackend.iconFont; font.pixelSize: 9; color: ThemeBackend.crust }
                    }
                    Rectangle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 2; height: 5; radius: 1; color: Qt.alpha(shell.cText, 0.55) }
                }
                BubbleFlowText { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: batGlyph.bottom; anchors.topMargin: 2
                           target: Math.round(parent.pct) + "%"; font.family: shell.fMono; font.pixelSize: 9; color: shell.cText }
            }
            // The special buttons under it: CPU, memory, temperature and disk in a column. A click, or the wheel over
            // them (one step a click, stopping at either end, as the panel's sidebar does), opens that bubble's page;
            // the mark slides to it.
            Rectangle {
                id: quick
                z: 40          // above an open page's dimming, so they still work
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.top: fullBtn.bottom; anchors.topMargin: 8
                width: 40; height: quickCol.implicitHeight + 8; radius: 20
                color: Qt.alpha(shell.cBg, 0.82)
                readonly property var keys: ["cpu", "mem", "temp", "disk"]
                readonly property int at: page.info ? keys.indexOf(page.info.id) : -1
                property int last: 0
                onAtChanged: if (at >= 0) last = at
                function go(i) {
                    i = Math.max(0, Math.min(keys.length - 1, i));
                    // back up the list, the page comes down into place instead of up
                    page.swapDir = at >= 0 && i < at ? -1 : 1;
                    page.openId(keys[i]);
                }
                Rectangle {
                    visible: quick.at >= 0
                    x: 4; y: 4 + quick.last * 32
                    width: 32; height: 32; radius: 16
                    color: Qt.alpha(shell.cText, 0.16)
                    Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }
                Column {
                    id: quickCol
                    x: 4; y: 4
                    Repeater {
                        model: ["󰻠", "󰍛", "󰔏", "󰋊"]
                        Item {
                            required property int index
                            required property string modelData
                            width: 32; height: 32
                            Text { anchors.centerIn: parent; text: parent.modelData; font.family: ThemeBackend.iconFont; font.pixelSize: 15
                                   color: quick.at === parent.index || qMa.containsMouse ? shell.cText : shell.cMuted
                                   Behavior on color { ColorAnimation { duration: 200 } } }
                            MouseArea { id: qMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: quick.go(parent.index) }
                        }
                    }
                }
                // the sidebar's way (BlankPanel's sideWheel): a wheel click is one step; a touchpad swipe counts once
                function step(dir) { go((at >= 0 ? at : last - dir) + dir); }
                property real wheelAcc: 0
                Timer { id: quickSwipe; property bool locked: false; interval: 220; onTriggered: { locked = false; quick.wheelAcc = 0; } }
                WheelHandler {
                    orientation: Qt.Vertical
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: (e) => {
                        const d = e.angleDelta.y;
                        if (d === 0) return;
                        if (!quickSwipe.running && Math.abs(d) % 120 === 0) { quick.step(d < 0 ? 1 : -1); return; }
                        if (Math.abs(d) >= 120) return;
                        const locked = quickSwipe.locked;
                        quickSwipe.restart();
                        if (locked) return;
                        quick.wheelAcc += d;
                        if (Math.abs(quick.wheelAcc) < 120) return;
                        quick.step(quick.wheelAcc < 0 ? 1 : -1);
                        quick.wheelAcc = 0;
                        quickSwipe.locked = true;
                    }
                }
            }

            // ================================================================================================================
            // Glass: the field stays (dimmed, the bubble ringed); the bubble's page slides in from the left
            // ================================================================================================================
            Item {
                id: glass
                anchors.fill: parent
                z: 30
                visible: !!page.ov
                readonly property real e: page.ov ? page.ov.e : 0
                Rectangle {
                    anchors.fill: parent
                    color: shell.cBg
                    opacity: 0.22 * glass.e
                    // a bubble shows its page in the panel; anywhere else closes it
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.AllButtons
                        onClicked: (m) => {
                            const w = page.toWorld({ x: m.x, y: m.y - field.y }), n = page.world.hit(w.x, w.y);
                            if (n && !n.dying) page.openId(n.id); else page.closeOverlay();
                        }
                        onWheel: (w) => w.accepted = true
                    }
                }
                Rectangle {
                    readonly property real rr: page.ov ? page.ov.r + 7 : 0
                    x: (page.ov ? page.ov.x : 0) - rr; y: (page.ov ? page.ov.y : 0) - rr
                    width: 2 * rr; height: 2 * rr; radius: rr
                    color: "transparent"; border.width: 2; border.color: page.ov ? page.ov.color : "transparent"
                    opacity: glass.e
                }
                // one sheet down the whole left side, sliding in: 60 % of the panel's page, 30 % of the screen
                BubbleInfoPanel {
                    id: glassCard
                    pageRef: page
                    shellRef: shell
                    width: Math.round(parent.width * (shell.full ? 0.3 : 0.6))
                    height: parent.height
                    x: -width * (1 - glass.e)
                }
            }
        }
    }
}
